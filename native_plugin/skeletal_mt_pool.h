#pragma once
// =============================================================================
// HyperSmooth v3.5 — Lock-Free 16-Bucket Elastic Work-Stealing Skeletal Pool
// =============================================================================
// Eliminates single-core CPU bottlenecks in 1,000+ entity mega-bases with ZERO
// visual, animation, or stability compromise:
//   - 16 deterministic virtual state buckets (`SplitMix(entityKey) & 15u`) ensure
//     every entity's EntityAnimTrack + PoseCrossfadePool history stays strictly
//     single-owner and never migrates across threads even as active workers
//     scale elastically with scene entity load (1 / 4 / 8 / 12 workers).
//   - Atomic work-stealing queue across non-empty buckets balances heterogeneous
//     skeleton workloads across up to 12 hardware threads on 16+ core CPUs.
//   - Quadruple-field lookup verification `(cmdPtr, animPtr, playMode, time)`
//     guarantees 100% fail-closed fallback to single-thread inline path if any
//     exotic mod mutates a command after construction.
// =============================================================================

#include <windows.h>
#include <immintrin.h>

#include <algorithm>
#include <atomic>
#include <cstdint>
#include <cstring>
#include <memory>
#include <vector>

#include "hyper_scheduler.h"

namespace hs_skeletal_mt {

inline constexpr uint32_t kMaxWorkers     = 12u;
inline constexpr uint32_t kMaxShards      = kMaxWorkers; // Legacy alias
inline constexpr uint32_t kVirtualBuckets = 16u;
inline constexpr uint32_t kResultBanks    = 2u;
inline constexpr uint32_t kMaxStagedJobs  = 8192u;
inline constexpr uint32_t kStageRingCap   = 16384u; // Power-of-2 lock-free SPSC staging ring
inline constexpr uint32_t kStageRingMask  = kStageRingCap - 1u;
inline constexpr uint32_t kMinMtJobs      = 32u;

struct MtAnimJob {
    const void* cmdPtr    = nullptr; // Opaque lookup key ONLY (workers NEVER dereference!)
    uintptr_t   entityKey = 0;
    const void* animPtr   = nullptr; // Immutable Animation* asset
    int32_t     playMode  = 0;
    float       time      = 0.0f;
    float       axisX[3]  = { 1.0f, 0.0f, 0.0f };
    uint32_t    estimatedCost = 1u;
    uint32_t    boneCountHint = 1u;
    uint32_t    resultIdx = 0u;
};

struct MtAnimResult {
    const void* cmdPtr     = nullptr;
    uintptr_t   entityKey  = 0u;
    const void* animPtr    = nullptr;
    int32_t     playMode   = 0;
    float       time       = 0.0f;
    const void* outFrame   = nullptr;
    uint32_t    lastHitGen = 0u;
};

template <typename StateT, typename SlotT>
class SkeletalMtPool {
public:
    using WorkerEvalFn      = const void* (*)(StateT& state, const MtAnimJob& job,
                                              int64_t nowQpc, SlotT& outSlot, void* userCtx);
    using StateResetFn      = void (*)(StateT& state);
    using IsReadOnlyFrameFn = bool (*)(const void* animPtr, const void* outFrame);

    SkeletalMtPool()
        : stageRing_(std::make_unique<MtAnimJob[]>(kStageRingCap)) {
        InitializeSRWLock(&wakeLock_);
        InitializeConditionVariable(&wakeCv_);
        for (uint32_t w = 0u; w < kMaxWorkers; ++w) {
            InitializeSRWLock(&workerLock_[w]);
            InitializeConditionVariable(&workerCv_[w]);
            workerTargetGen_[w].val.store(0u, std::memory_order_relaxed);
        }
        LARGE_INTEGER freq{};
        if (QueryPerformanceFrequency(&freq) && freq.QuadPart > 0) {
            qpcToUs_ = 1000000.0 / static_cast<double>(freq.QuadPart);
        }
    }

    ~SkeletalMtPool() {
        Shutdown(false);
    }

    SkeletalMtPool(const SkeletalMtPool&) = delete;
    SkeletalMtPool& operator=(const SkeletalMtPool&) = delete;

    static uint32_t ComputeOptimalShards(uint32_t logicalCores) noexcept {
        if (logicalCores >= 16u) return 12u;
        if (logicalCores >= 12u) return 8u;
        if (logicalCores >= 6u)  return 6u;
        if (logicalCores >= 4u)  return 2u;
        return 1u;
    }

    static uint32_t ComputeElasticActiveWorkers(uint32_t totalJobs, uint32_t maxWorkers) noexcept {
        if (maxWorkers <= 1u || totalJobs < kMinMtJobs) return 1u;
        if (totalJobs < 200u) return std::min<uint32_t>(maxWorkers, 4u);
        if (totalJobs < 450u) return std::min<uint32_t>(maxWorkers, 8u);
        return maxWorkers;
    }

    bool EnsureStarted(uint32_t logicalCores, WorkerEvalFn evalFn, StateResetFn resetFn,
                       void* userCtx = nullptr, uint32_t maxWorkersOverride = 0u,
                       uintptr_t workerAffinityMask = 0u) {
        if (started_.load(std::memory_order_acquire)) {
            SetMaxActiveWorkers(maxWorkersOverride > 0u ? maxWorkersOverride : numShards_);
            return numShards_ > 1u && maxActiveWorkers_.load(std::memory_order_acquire) > 1u;
        }
        AcquireSRWLockExclusive(&wakeLock_);
        if (started_.load(std::memory_order_relaxed)) {
            ReleaseSRWLockExclusive(&wakeLock_);
            SetMaxActiveWorkers(maxWorkersOverride > 0u ? maxWorkersOverride : numShards_);
            return numShards_ > 1u && maxActiveWorkers_.load(std::memory_order_acquire) > 1u;
        }
        evalFn_  = evalFn;
        resetFn_ = resetFn;
        userCtx_ = userCtx;

        uint32_t target = ComputeOptimalShards(logicalCores);
        if (target > kMaxWorkers) target = kMaxWorkers;
        numShards_ = target;
        maxActiveWorkers_.store(maxWorkersOverride > 0u
            ? std::min(maxWorkersOverride, numShards_) : numShards_, std::memory_order_release);

        if (numShards_ <= 1u || !evalFn_) {
            numShards_ = 1u;
            maxActiveWorkers_.store(1u, std::memory_order_release);
            started_.store(true, std::memory_order_release);
            ReleaseSRWLockExclusive(&wakeLock_);
            return false;
        }

        for (uint32_t b = 0u; b < kVirtualBuckets; ++b) {
            buckets_[b].state = std::make_unique<StateT>();
            buckets_[b].bucketIndex = b;
            buckets_[b].jobs.reserve(256u);
            buckets_[b].outFrames.reserve(256u);
            buckets_[b].wakeupOrder.reserve(64u);
            buckets_[b].sleepTable.assign(kSleepTableCap, SleepSlot{});
            buckets_[b].sleepGen = 1u;
            for (uint32_t bk = 0u; bk < kResultBanks; ++bk) {
                buckets_[b].slotArena[bk].reserve(128u);
            }
        }

        bool allThreadsOk = true;
        for (uint32_t w = 1u; w < numShards_; ++w) {
            workerParams_[w].pool      = this;
            workerParams_[w].workerIdx = w;
            HANDLE h = CreateThread(nullptr, 0, &WorkerThreadProc, &workerParams_[w], 0, nullptr);
            if (!h) {
                allThreadsOk = false;
                break;
            }
            SetThreadPriority(h, THREAD_PRIORITY_ABOVE_NORMAL);
            workerAffinityOk_[w] = workerAffinityMask == 0u ||
                SetThreadAffinityMask(h, static_cast<DWORD_PTR>(workerAffinityMask)) != 0u;
            workerThreads_[w] = h;
        }
        if (!allThreadsOk) {
            stop_.store(true, std::memory_order_release);
            ReleaseSRWLockExclusive(&wakeLock_);
            for (uint32_t w = 1u; w < numShards_; ++w) {
                AcquireSRWLockExclusive(&workerLock_[w]);
                ReleaseSRWLockExclusive(&workerLock_[w]);
                WakeConditionVariable(&workerCv_[w]);
            }
            for (uint32_t w = 1u; w < numShards_; ++w) {
                if (workerThreads_[w]) {
                    const DWORD waitResult = WaitForSingleObject(workerThreads_[w], INFINITE);
                    if (waitResult == WAIT_OBJECT_0) {
                        CloseHandle(workerThreads_[w]);
                        workerThreads_[w] = nullptr;
                    }
                }
            }
            for (uint32_t b = 0u; b < kVirtualBuckets; ++b) {
                buckets_[b].state.reset();
                buckets_[b].jobs.clear();
                for (uint32_t bk = 0u; bk < kResultBanks; ++bk) {
                    buckets_[b].slotArena[bk].clear();
                }
            }
            numShards_ = 1u;
            maxActiveWorkers_.store(1u, std::memory_order_release);
            started_.store(true, std::memory_order_release);
            return false;
        }

        started_.store(true, std::memory_order_release);
        ReleaseSRWLockExclusive(&wakeLock_);
        return true;
    }

    void Shutdown(bool processExiting) noexcept {
        if (!started_.load(std::memory_order_acquire)) return;
        AcquireSRWLockExclusive(&wakeLock_);
        stop_.store(true, std::memory_order_release);
        ReleaseSRWLockExclusive(&wakeLock_);
        for (uint32_t w = 1u; w < numShards_; ++w) {
            AcquireSRWLockExclusive(&workerLock_[w]);
            ReleaseSRWLockExclusive(&workerLock_[w]);
            WakeConditionVariable(&workerCv_[w]);
        }
        (void)processExiting; // Destruction always forms a worker-exit barrier.
        for (uint32_t w = 1u; w < numShards_; ++w) {
            if (workerThreads_[w]) {
                const DWORD waitResult = WaitForSingleObject(workerThreads_[w], INFINITE);
                if (waitResult == WAIT_OBJECT_0) {
                    CloseHandle(workerThreads_[w]);
                    workerThreads_[w] = nullptr;
                }
            }
        }
        numShards_         = 1u;
        maxActiveWorkers_.store(1u, std::memory_order_release);
        lastActiveWorkers_ = 0u;
        inFrame_           = false;
        for (uint32_t bk = 0u; bk < kResultBanks; ++bk) {
            banks_[bk].active = false;
        }
    }

    void SetMaxActiveWorkers(uint32_t workers) noexcept {
        const uint32_t cap = std::max<uint32_t>(1u, std::min(workers, numShards_));
        maxActiveWorkers_.store(cap, std::memory_order_release);
    }
    uint32_t MaxActiveWorkers() const noexcept { return maxActiveWorkers_.load(std::memory_order_acquire); }
    uint64_t StageDropCount() const noexcept { return stageDropCount_.load(std::memory_order_relaxed); }
    bool LastAffinityOk() const noexcept { return lastBreakdown_.affinityOk; }

    uint32_t NumShards() const noexcept         { return MaxActiveWorkers(); }
    uint32_t NumBuckets() const noexcept        { return kVirtualBuckets; }
    uint32_t LastActiveWorkers() const noexcept { return lastActiveWorkers_; }
    bool     IsActive() const noexcept          { return started_.load(std::memory_order_acquire) && numShards_ > 1u && maxActiveWorkers_.load(std::memory_order_acquire) > 1u; }
    bool     HasActiveResults() const noexcept  { return inFrame_; }
    uint64_t TotalHits() const noexcept         { return totalHits_.load(std::memory_order_relaxed); }
    uint64_t PrevBankHits() const noexcept      { return prevBankHits_.load(std::memory_order_relaxed); }

    hs_scheduler::StageBreakdownUs LastStageBreakdown() const noexcept { return lastBreakdown_; }
    const double* LastBucketUs() const noexcept { return lastBucketUs_; }
    double LastMaxBucketUs() const noexcept { return lastMaxBucketUs_; }
    hs_scheduler::UsefulWorkEstimate LastUsefulWork() const noexcept { return lastUsefulWork_; }
    void SetAdaptiveTieringEnabled(bool en) noexcept {
        if (adaptiveTieringEnabled_ != en) {
            adaptiveTieringEnabled_ = en;
            tierCtrl_.Reset();
        }
    }
    bool IsAdaptiveTieringEnabled() const noexcept { return adaptiveTieringEnabled_; }
    hs_scheduler::ExecTier CurrentExecTier() const noexcept { return tierCtrl_.CurrentTier(); }
    double EmaJobNs() const noexcept { return tierCtrl_.EmaJobNs(); }
    uint32_t AdaptiveTierChanges() const noexcept { return tierCtrl_.TierChanges(); }

    // M3: Static Entity Sleep/Wakeup Cache (Factorio FFF #67 / #148 / #364)
    void SetSleepCacheEnabled(bool en, IsReadOnlyFrameFn roFn = nullptr) noexcept {
        sleepCacheEnabled_ = en && (roFn != nullptr);
        isReadOnlyFn_      = roFn;
        if (!sleepCacheEnabled_) {
            for (uint32_t b = 0u; b < kVirtualBuckets; ++b) {
                ++buckets_[b].sleepGen;
                if (buckets_[b].sleepGen == 0u) buckets_[b].sleepGen = 1u;
            }
        }
    }
    bool IsSleepCacheEnabled() const noexcept { return sleepCacheEnabled_; }
    hs_scheduler::SleepStats GetSleepStats() const noexcept { return sleepStats_; }
    const std::vector<uint32_t>& LastWakeupOrder() const noexcept { return lastWakeupOrder_; }

    // Lock-free SPSC staging (MainThread producer -> RenderThread consumer, 0 SRWLOCKs/entity!)
    void StageJob(const MtAnimJob& job) noexcept {
        const uint32_t tail = stageTail_.load(std::memory_order_relaxed);
        const uint32_t head = stageHead_.load(std::memory_order_acquire);
        if (static_cast<uint32_t>(tail - head) >= kMaxStagedJobs) {
            stageDropCount_.fetch_add(1u, std::memory_order_relaxed);
            return;
        }
        stageRing_[tail & kStageRingMask] = job;
        stageTail_.store(tail + 1u, std::memory_order_release);
    }

    void ClearStaged() noexcept {
        const uint32_t tail = stageTail_.load(std::memory_order_acquire);
        stageHead_.store(tail, std::memory_order_release);
        inFrame_ = false;
        for (uint32_t bk = 0u; bk < kResultBanks; ++bk) {
            banks_[bk].active = false;
        }
    }

    uint32_t DispatchAndJoin(int64_t nowQpc, uint32_t worldResetGen,
                             uint32_t& outEnts, uint32_t& outBones, uint32_t& outShed) {
        outEnts = 0u; outBones = 0u; outShed = 0u;
        inFrame_ = false;
        ++dispatchGen_;
        if (dispatchGen_ == 0u) ++dispatchGen_;
        const int64_t tPrep0 = NowQpcLocal();
        localBatch_.clear();

        const uint32_t head = stageHead_.load(std::memory_order_relaxed);
        const uint32_t tail = stageTail_.load(std::memory_order_acquire);
        const uint32_t avail = static_cast<uint32_t>(tail - head);
        if (avail > 0u) {
            const uint32_t take = (avail <= kMaxStagedJobs) ? avail : kMaxStagedJobs;
            localBatch_.resize(take);
            const uint32_t startIdx = head & kStageRingMask;
            const uint32_t firstChunk = std::min<uint32_t>(take, kStageRingCap - startIdx);
            std::memcpy(localBatch_.data(), &stageRing_[startIdx], static_cast<size_t>(firstChunk) * sizeof(MtAnimJob));
            if (take > firstChunk) {
                std::memcpy(localBatch_.data() + firstChunk, &stageRing_[0], static_cast<size_t>(take - firstChunk) * sizeof(MtAnimJob));
            }
            stageHead_.store(head + avail, std::memory_order_release);
        }

        const bool needReset = (worldResetGen != lastWorldResetGen_);
        if (needReset) {
            lastWorldResetGen_ = worldResetGen;
            for (uint32_t bk = 0u; bk < kResultBanks; ++bk) {
                banks_[bk].active = false;
            }
            for (uint32_t b = 0u; b < kVirtualBuckets; ++b) {
                buckets_[b].needReset = true;
            }
        }

        if (numShards_ <= 1u || maxActiveWorkers_.load(std::memory_order_acquire) <= 1u || !evalFn_ || localBatch_.size() < kMinMtJobs) {
            lastActiveWorkers_ = localBatch_.empty() ? 0u : 1u;
            lastMaxBucketUs_ = 0.0;
            const int64_t tDone = NowQpcLocal();
            lastBreakdown_ = {};
            lastBreakdown_.prepUs = static_cast<double>(tDone - tPrep0) * qpcToUs_;
            lastBreakdown_.jobCount = static_cast<uint32_t>(localBatch_.size());
            lastBreakdown_.activeWorkers = lastActiveWorkers_;
            lastBreakdown_.epoch = dispatchGen_;
            lastBreakdown_.stageDropCount = static_cast<uint32_t>(std::min<uint64_t>(StageDropCount(), UINT32_MAX));
            lastBreakdown_.maxBucketUs = 0.0;
            lastBreakdown_.affinityOk = true;
            // Keep unconsumed 1-frame carry-over bank reachable when MainThread already
            // pre-staged Frame N+1 during Frame N and RenderThread entered Frame N+1 with
            // an empty/tiny staging queue (eliminates full-scene single-thread fallback!).
            if (!needReset && banks_[curBank_].active &&
                (dispatchGen_ - banks_[curBank_].dispatchGen) <= 1u) {
                inFrame_ = true;
            }
            return 0u;
        }

        // Flip ping-pong bank so previous frame's unconsumed slotArena & resultTable remain
        // untouched for 1 frame while this dispatch populates the opposite bank.
        curBank_ ^= 1u;
        ResultBank& dstBank = banks_[curBank_];
        dstBank.active      = false;
        dstBank.dispatchGen = dispatchGen_;

        const uint32_t totalJobs = static_cast<uint32_t>(localBatch_.size());
        dstBank.results.resize(totalJobs);
        for (uint32_t b = 0u; b < kVirtualBuckets; ++b) {
            buckets_[b].jobs.clear();
            buckets_[b].wakeupOrder.clear();
            buckets_[b].entsOut      = 0u;
            buckets_[b].bonesOut     = 0u;
            buckets_[b].shedOut      = 0u;
            buckets_[b].sleepHitsOut = 0u;
            buckets_[b].wakeupsOut   = 0u;
            buckets_[b].estimatedCost = 0u;
        }
        for (uint32_t i = 0u; i < totalJobs; ++i) {
            MtAnimJob job = localBatch_[i];
            job.resultIdx = i;
            dstBank.results[i] = MtAnimResult{
                job.cmdPtr, job.entityKey, job.animPtr, job.playMode, job.time, nullptr, 0u
            };
            const uint32_t bIdx = BucketForKey(job.entityKey);
            buckets_[bIdx].estimatedCost += std::max<uint32_t>(1u,
                std::max(job.estimatedCost, job.boneCountHint));
            buckets_[bIdx].jobs.push_back(job);
        }

        activeBucketCount_ = 0u;
        for (uint32_t b = 0u; b < kVirtualBuckets; ++b) {
            if (!buckets_[b].jobs.empty()) {
                activeBuckets_[activeBucketCount_++] = b;
            }
        }
        if (activeBucketCount_ == 0u) {
            lastActiveWorkers_ = 0u;
            if (!needReset && banks_[curBank_ ^ 1u].active &&
                (dispatchGen_ - banks_[curBank_ ^ 1u].dispatchGen) <= 1u) {
                inFrame_ = true;
            }
            return 0u;
        }

        // Longest-Processing-Time-First (LPT) ordering over <=16 buckets cuts 2nd-wave
        // makespan tail when 12 workers steal across 16 uneven entity buckets.
        for (uint32_t i = 1u; i < activeBucketCount_; ++i) {
            const uint32_t keyB = activeBuckets_[i];
            const uint64_t keyCost = buckets_[keyB].estimatedCost;
            uint32_t j = i;
            while (j > 0u && buckets_[activeBuckets_[j - 1u]].estimatedCost < keyCost) {
                activeBuckets_[j] = activeBuckets_[j - 1u];
                --j;
            }
            activeBuckets_[j] = keyB;
        }

        const uint32_t estActiveJobs = (sleepCacheEnabled_ && totalJobs > sleepStats_.lastSleepHits)
            ? (totalJobs - sleepStats_.lastSleepHits) : totalJobs;
        uint32_t bucketJobCounts[kVirtualBuckets]{};
        for (uint32_t b = 0u; b < kVirtualBuckets; ++b) bucketJobCounts[b] = static_cast<uint32_t>(buckets_[b].jobs.size());
        lastUsefulWork_ = hs_scheduler::EstimateUsefulWork(bucketJobCounts, kVirtualBuckets);
        const uint32_t baselineWorkers = ComputeElasticActiveWorkers(totalJobs, maxActiveWorkers_.load(std::memory_order_acquire));
        const bool mtAdmitted = hs_scheduler::ShouldDispatchMt(lastUsefulWork_, maxActiveWorkers_.load(std::memory_order_acquire));
        const uint32_t chosenWorkers = !mtAdmitted ? 1u : (adaptiveTieringEnabled_
            ? tierCtrl_.SelectWorkers(estActiveJobs, maxActiveWorkers_.load(std::memory_order_acquire), baselineWorkers)
            : baselineWorkers);
        const uint32_t wantWorkers = std::min(chosenWorkers, activeBucketCount_);
        lastActiveWorkers_ = wantWorkers;
        bool frameAffinityOk = true;
        for (uint32_t w = 1u; w < wantWorkers; ++w) {
            frameAffinityOk = frameAffinityOk && workerAffinityOk_[w];
        }
        batchNowQpc_       = nowQpc;
        sampleBucketTiming_ = true;
        std::fill(std::begin(lastBucketUs_), std::end(lastBucketUs_), 0.0);
        lastMaxBucketUs_ = 0.0;

        const int64_t tDisp0 = NowQpcLocal();
        int64_t tExec0 = tDisp0;
        int64_t tWait0 = tDisp0;
        int64_t tMerge0 = tDisp0;
        if (wantWorkers <= 1u) {
            tExec0 = NowQpcLocal();
            for (uint32_t i = 0u; i < activeBucketCount_; ++i) {
                RunBucket(buckets_[activeBuckets_[i]]);
            }
            tWait0 = NowQpcLocal();
            tMerge0 = tWait0;
        } else {
            nextBucketIdx_.val.store(0u, std::memory_order_relaxed);
            activeWorkersWanted_.store(wantWorkers, std::memory_order_release);
            pendingWorkers_.val.store(wantWorkers - 1u, std::memory_order_release);

            // Selective per-worker wakeup (w = 1..wantWorkers-1): zero thundering herd on idle workers!
            const uint32_t nextGen = batchGen_.val.fetch_add(1u, std::memory_order_acq_rel) + 1u;
            for (uint32_t w = 1u; w < wantWorkers; ++w) {
                AcquireSRWLockExclusive(&workerLock_[w]);
                workerTargetGen_[w].val.store(nextGen, std::memory_order_release);
                ReleaseSRWLockExclusive(&workerLock_[w]);
                WakeConditionVariable(&workerCv_[w]);
            }

            tExec0 = NowQpcLocal();
            RunWorkStealing();

            tWait0 = NowQpcLocal();
            uint32_t spinIter = 0u;
            while (pendingWorkers_.val.load(std::memory_order_acquire) != 0u) {
                if (spinIter < 1024u) {
                    _mm_pause();
                    ++spinIter;
                } else {
                    // Yield CPU slice if a worker was OS-preempted (prevents 15-30ms spin-starvation stalls!)
                    SwitchToThread();
                    spinIter = 768u;
                }
            }
            tMerge0 = NowQpcLocal();
        }

        // O(1) generation-stamped flat hash table (0 bytes cleared per frame!)
        uint32_t cap = 128u;
        while (cap < totalJobs * 2u && cap < 32768u) cap <<= 1u;
        ++dstBank.tableGen;
        if (dstBank.resultTable.size() != cap || dstBank.tableGen == 0u) {
            dstBank.tableGen = 1u;
            dstBank.resultTable.assign(cap, HashSlot{ 0u, 0u });
        }
        dstBank.resultMask = cap - 1u;
        const uint32_t curTGen = dstBank.tableGen;

        // Deterministic merge from bucket-private outFrames -> dstBank.results & flat hash table
        uint32_t inserted = 0u;
        uint32_t frameSleepHits = 0u;
        uint32_t frameWakeups   = 0u;
        lastWakeupOrder_.clear();
        for (uint32_t bi = 0u; bi < activeBucketCount_; ++bi) {
            const Bucket& bk = buckets_[activeBuckets_[bi]];
            const size_t n = bk.jobs.size();
            for (size_t i = 0u; i < n; ++i) {
                const void* outF = bk.outFrames[i];
                if (!outF) continue;
                const uint32_t rIdx = bk.jobs[i].resultIdx;
                MtAnimResult& dstR = dstBank.results[rIdx];
                dstR.outFrame = outF;
                if (!dstR.cmdPtr) continue;
                uint32_t h = HashPtr(dstR.cmdPtr) & dstBank.resultMask;
                for (uint32_t p = 0u; p < 16u; ++p) {
                    const uint32_t slotIdx = (h + p) & dstBank.resultMask;
                    HashSlot& sl = dstBank.resultTable[slotIdx];
                    if (sl.gen != curTGen) {
                        sl.gen = curTGen;
                        sl.idx = rIdx;
                        ++inserted;
                        break;
                    }
                    if (dstBank.results[sl.idx].cmdPtr == dstR.cmdPtr) {
                        sl.idx = rIdx;
                        break;
                    }
                }
            }
            outEnts  += bk.entsOut;
            outBones += bk.bonesOut;
            outShed  += bk.shedOut;
            frameSleepHits += bk.sleepHitsOut;
            frameWakeups   += bk.wakeupsOut;
            if (!bk.wakeupOrder.empty()) {
                lastWakeupOrder_.insert(lastWakeupOrder_.end(), bk.wakeupOrder.begin(), bk.wakeupOrder.end());
            }
        }
        if (lastWakeupOrder_.size() > 1u) {
            std::sort(lastWakeupOrder_.begin(), lastWakeupOrder_.end());
        }
        sleepStats_.lastSleepHits   = frameSleepHits;
        sleepStats_.lastWakeups     = frameWakeups;
        sleepStats_.totalSleepHits += frameSleepHits;
        sleepStats_.totalWakeups   += frameWakeups;
        const int64_t tDone = NowQpcLocal();
        if (sampleBucketTiming_) {
            lastMaxBucketUs_ = 0.0;
            for (double bucketUs : lastBucketUs_) lastMaxBucketUs_ = std::max(lastMaxBucketUs_, bucketUs);
        }
        lastBreakdown_.prepUs        = static_cast<double>(tDisp0 - tPrep0) * qpcToUs_;
        lastBreakdown_.dispUs        = static_cast<double>(tExec0 - tDisp0) * qpcToUs_;
        lastBreakdown_.execUs        = static_cast<double>(tWait0 - tExec0) * qpcToUs_;
        lastBreakdown_.waitUs        = static_cast<double>(tMerge0 - tWait0) * qpcToUs_;
        lastBreakdown_.mergeUs       = static_cast<double>(tDone - tMerge0) * qpcToUs_;
        lastBreakdown_.commitUs      = 0.0;
        lastBreakdown_.jobCount      = totalJobs;
        lastBreakdown_.activeWorkers = wantWorkers;
        lastBreakdown_.epoch         = dispatchGen_;
        lastBreakdown_.maxBucketUs   = lastMaxBucketUs_;
        lastBreakdown_.stageDropCount = static_cast<uint32_t>(std::min<uint64_t>(StageDropCount(), UINT32_MAX));
        lastBreakdown_.affinityOk    = frameAffinityOk;
        if (adaptiveTieringEnabled_) {
            hs_scheduler::StageBreakdownUs sampleBd = lastBreakdown_;
            if (sleepCacheEnabled_ && sampleBd.jobCount > frameSleepHits) {
                sampleBd.jobCount -= frameSleepHits;
            }
            tierCtrl_.RecordSample(sampleBd);
        }

        dstBank.active = (inserted > 0u);
        const ResultBank& prevBank = banks_[curBank_ ^ 1u];
        inFrame_ = dstBank.active ||
                   (prevBank.active && (dispatchGen_ - prevBank.dispatchGen) == 1u);
        return totalJobs;
    }

    const void* LookupResult(const void* cmdPtr, const void* animPtr,
                             int32_t playMode, float time, uintptr_t entityKey = 0u) noexcept {
        if (!inFrame_ || !cmdPtr) return nullptr;
        ResultBank& primary = banks_[curBank_];
        const uint32_t primAge = dispatchGen_ - primary.dispatchGen;
        if (primary.active && primAge <= 1u) {
            if (const void* hit = LookupInBank(primary, primAge != 0u, cmdPtr, animPtr, playMode, time, entityKey)) {
                return hit;
            }
        }
        ResultBank& prev = banks_[curBank_ ^ 1u];
        if (prev.active && (dispatchGen_ - prev.dispatchGen) == 1u) {
            if (const void* hit = LookupInBank(prev, true, cmdPtr, animPtr, playMode, time, entityKey)) {
                return hit;
            }
        }
        return nullptr;
    }

    void EndFrame() noexcept {
        inFrame_ = false;
    }

    template <typename Fn>
    void ForEachShardState(Fn&& fn) {
        for (uint32_t b = 0u; b < kVirtualBuckets; ++b) {
            if (buckets_[b].state) fn(*buckets_[b].state);
        }
    }

private:
    struct alignas(64) CacheLineAtomicU32 {
        std::atomic<uint32_t> val{0u};
    };

    struct HashSlot {
        uint32_t gen = 0u;
        uint32_t idx = 0u;
    };

    struct ResultBank {
        std::vector<MtAnimResult> results;
        std::vector<HashSlot>     resultTable;
        uint32_t                  resultMask  = 0u;
        uint32_t                  tableGen    = 0u;
        uint32_t                  dispatchGen = 0u;
        bool                      active      = false;
    };

    static constexpr uint32_t kSleepTableCap         = 1024u;
    static constexpr uint32_t kSleepTableMask        = kSleepTableCap - 1u;
    static constexpr uint8_t  kSleepConfirmOneShot   = 4u;
    static constexpr uint8_t  kSleepConfirmLoop      = 16u;

    struct SleepSlot {
        uintptr_t   entityKey     = 0u;
        const void* animPtr       = nullptr;
        const void* cachedFrame   = nullptr;
        float       lastTime      = 0.0f;
        int32_t     playMode      = 0;
        uint32_t    gen           = 0u;
        uint8_t     settledStreak = 0u;
    };

    // FFF #215 cache-line isolation: each virtual bucket sits on its own 64B line
    // and writes worker outputs strictly into bucket-private `outFrames` (0 false sharing!).
    struct alignas(64) Bucket {
        bool                      needReset    = false;
        std::unique_ptr<StateT>   state;
        std::vector<MtAnimJob>    jobs;
        std::vector<const void*>  outFrames;
        std::vector<uint32_t>     wakeupOrder;
        std::vector<SleepSlot>    sleepTable;
        uint32_t                  sleepGen     = 1u;
        std::vector<SlotT>        slotArena[kResultBanks];
        uint32_t                  entsOut      = 0u;
        uint32_t                  bonesOut     = 0u;
        uint32_t                  shedOut      = 0u;
        uint32_t                  sleepHitsOut = 0u;
        uint32_t                  wakeupsOut   = 0u;
        uint32_t                  bucketIndex  = 0u;
        uint64_t                  estimatedCost = 0u;
        double                    lastRunUs    = 0.0;
    };

    struct WorkerParam {
        SkeletalMtPool* pool      = nullptr;
        uint32_t        workerIdx = 0u;
    };

    static inline int64_t NowQpcLocal() noexcept {
        LARGE_INTEGER li{};
        QueryPerformanceCounter(&li);
        return li.QuadPart;
    }

    static uint32_t BucketForKey(uintptr_t key) noexcept {
        uint64_t x = static_cast<uint64_t>(key);
        x ^= x >> 30;
        x *= 0xbf58476d1ce4e5b9ULL;
        x ^= x >> 27;
        x *= 0x94d049bb133111ebULL;
        x ^= x >> 31;
        return static_cast<uint32_t>(x & (kVirtualBuckets - 1u));
    }

    static uint32_t HashPtr(const void* p) noexcept {
        const uint64_t v = reinterpret_cast<uintptr_t>(p);
        return static_cast<uint32_t>((v >> 5) ^ (v >> 16) ^ (v >> 27));
    }

    const void* LookupInBank(ResultBank& bank, bool requireUnconsumed,
                             const void* cmdPtr, const void* animPtr,
                             int32_t playMode, float time, uintptr_t entityKey) noexcept {
        if (!bank.active) return nullptr;
        const uint32_t h = HashPtr(cmdPtr) & bank.resultMask;
        const uint32_t curTGen = bank.tableGen;
        for (uint32_t p = 0u; p < 16u; ++p) {
            const HashSlot& sl = bank.resultTable[(h + p) & bank.resultMask];
            if (sl.gen != curTGen) return nullptr;
            MtAnimResult& r = bank.results[sl.idx];
            if (p + 1u < 16u) {
                const HashSlot& nxt = bank.resultTable[(h + p + 1u) & bank.resultMask];
                if (nxt.gen == curTGen) {
                    _mm_prefetch(reinterpret_cast<const char*>(&bank.results[nxt.idx]), _MM_HINT_T0);
                }
            }
            if (r.cmdPtr == cmdPtr) {
                if (r.animPtr == animPtr && r.playMode == playMode && r.time == time &&
                    r.outFrame != nullptr && (entityKey == 0u || r.entityKey == entityKey)) {
                    if (requireUnconsumed && r.lastHitGen != 0u && r.lastHitGen != dispatchGen_) {
                        return nullptr;
                    }
                    r.lastHitGen = dispatchGen_;
                    totalHits_.fetch_add(1u, std::memory_order_relaxed);
                    if (requireUnconsumed) {
                        prevBankHits_.fetch_add(1u, std::memory_order_relaxed);
                    }
                    return r.outFrame;
                }
                return nullptr;
            }
        }
        return nullptr;
    }

    void RunBucket(Bucket& bk) {
        const int64_t bucketT0 = sampleBucketTiming_ ? NowQpcLocal() : 0;
        StateT& st = *bk.state;
        if (bk.needReset) {
            if (resetFn_) resetFn_(st);
            ++bk.sleepGen;
            if (bk.sleepGen == 0u) {
                bk.sleepGen = 1u;
                for (auto& sl : bk.sleepTable) sl.gen = 0u;
            }
            bk.needReset = false;
        }
        const size_t n = bk.jobs.size();
        auto& arena = bk.slotArena[curBank_];
        if (arena.size() < n) {
            arena.resize(n);
        }
        if (bk.outFrames.size() < n) {
            bk.outFrames.resize(n);
        }
        st.frameTweenEnts  = 0u;
        st.frameTweenBones = 0u;
        st.frameShedCount  = 0u;
        st.frameShedLevel  = 0u;
        const bool useSleep = sleepCacheEnabled_ && (isReadOnlyFn_ != nullptr) && !bk.sleepTable.empty();
        const uint32_t curSGen = bk.sleepGen;
        uint32_t sleepHits = 0u;
        uint32_t wakeups   = 0u;
        for (size_t i = 0; i < n; ++i) {
            // FFF #204 software prefetch for next job & output slot (cuts DRAM stalls)
            if (i + 1u < n) {
                _mm_prefetch(reinterpret_cast<const char*>(&bk.jobs[i + 1u]), _MM_HINT_T0);
                _mm_prefetch(reinterpret_cast<const char*>(&arena[i + 1u]), _MM_HINT_T0);
            }
            const MtAnimJob& job = bk.jobs[i];
            SleepSlot* sSlot = nullptr;
            uint8_t confirmThresh = (job.playMode == 0) ? kSleepConfirmOneShot : kSleepConfirmLoop;
            if (useSleep && job.entityKey != 0u) {
                uint64_t sh = static_cast<uint64_t>(job.entityKey);
                sh ^= sh >> 30;
                sh *= 0xbf58476d1ce4e5b9ULL;
                sh ^= sh >> 27;
                sh *= 0x94d049bb133111ebULL;
                sh ^= sh >> 31;
                const uint32_t base = static_cast<uint32_t>((sh >> 4) & kSleepTableMask);
                SleepSlot* emptyCand = nullptr;
                for (uint32_t p = 0u; p < 4u; ++p) {
                    SleepSlot& cand = bk.sleepTable[(base + p) & kSleepTableMask];
                    if (cand.gen == curSGen && cand.entityKey == job.entityKey) {
                        sSlot = &cand;
                        break;
                    }
                    if (!emptyCand && cand.gen != curSGen) {
                        emptyCand = &cand;
                    }
                }
                if (!sSlot) {
                    sSlot = emptyCand ? emptyCand : &bk.sleepTable[base];
                }
                if (sSlot->gen == curSGen && sSlot->entityKey == job.entityKey) {
                    const uint8_t prevThresh = (sSlot->playMode == 0) ? kSleepConfirmOneShot : kSleepConfirmLoop;
                    const bool wasSleeping = (sSlot->settledStreak >= prevThresh && sSlot->cachedFrame != nullptr);
                    const bool exactMatch  = (sSlot->animPtr == job.animPtr &&
                                              sSlot->playMode == job.playMode &&
                                              sSlot->lastTime == job.time);
                    if (wasSleeping && exactMatch) {
                        bk.outFrames[i] = sSlot->cachedFrame;
                        ++sleepHits;
                        continue;
                    }
                    if (wasSleeping && !exactMatch) {
                        sSlot->settledStreak = 0u;
                        bk.wakeupOrder.push_back(job.resultIdx);
                        ++wakeups;
                    }
                }
            }

            const void* outF = evalFn_(st, job, batchNowQpc_, arena[i], userCtx_);
            bk.outFrames[i] = outF;

            if (sSlot) {
                if (outF != nullptr && isReadOnlyFn_(job.animPtr, outF)) {
                    if (sSlot->gen == curSGen &&
                        sSlot->entityKey == job.entityKey &&
                        sSlot->animPtr == job.animPtr &&
                        sSlot->playMode == job.playMode &&
                        sSlot->lastTime == job.time &&
                        sSlot->cachedFrame == outF) {
                        if (sSlot->settledStreak < 255u) ++sSlot->settledStreak;
                    } else {
                        sSlot->entityKey     = job.entityKey;
                        sSlot->animPtr       = job.animPtr;
                        sSlot->cachedFrame   = outF;
                        sSlot->lastTime      = job.time;
                        sSlot->playMode      = job.playMode;
                        sSlot->gen           = curSGen;
                        sSlot->settledStreak = (confirmThresh > 0u) ? 1u : 0u;
                    }
                } else {
                    // Active writable interpolation / crossfade / hitstop: NEVER sleep!
                    sSlot->entityKey     = job.entityKey;
                    sSlot->gen           = curSGen;
                    sSlot->settledStreak = 0u;
                    sSlot->cachedFrame   = nullptr;
                }
            }
        }
        bk.entsOut      = st.frameTweenEnts;
        bk.bonesOut     = st.frameTweenBones;
        bk.shedOut      = st.frameShedCount;
        bk.sleepHitsOut = sleepHits;
        bk.wakeupsOut   = wakeups;
        if (sampleBucketTiming_) {
            bk.lastRunUs = static_cast<double>(NowQpcLocal() - bucketT0) * qpcToUs_;
            lastBucketUs_[bk.bucketIndex] = bk.lastRunUs;
        }
    }

    void RunWorkStealing() {
        const uint32_t totalActive = activeBucketCount_;
        for (;;) {
            const uint32_t idx = nextBucketIdx_.val.fetch_add(1u, std::memory_order_acq_rel);
            if (idx >= totalActive) break;
            RunBucket(buckets_[activeBuckets_[idx]]);
        }
    }

    static DWORD WINAPI WorkerThreadProc(LPVOID param) {
        WorkerParam* wp    = static_cast<WorkerParam*>(param);
        SkeletalMtPool* self = wp->pool;
        const uint32_t wIdx  = wp->workerIdx;
        uint32_t seenGen     = 0u;
        for (;;) {
            uint32_t curGen = self->workerTargetGen_[wIdx].val.load(std::memory_order_acquire);
            if (curGen == seenGen && !self->stop_.load(std::memory_order_acquire)) {
                for (int sp = 0; sp < 400; ++sp) {
                    _mm_pause();
                    curGen = self->workerTargetGen_[wIdx].val.load(std::memory_order_acquire);
                    if (curGen != seenGen || self->stop_.load(std::memory_order_acquire)) break;
                }
            }
            if (curGen == seenGen) {
                AcquireSRWLockExclusive(&self->workerLock_[wIdx]);
                while (!self->stop_.load(std::memory_order_acquire) &&
                       (curGen = self->workerTargetGen_[wIdx].val.load(std::memory_order_acquire)) == seenGen) {
                    SleepConditionVariableSRW(&self->workerCv_[wIdx], &self->workerLock_[wIdx], INFINITE, 0);
                }
                ReleaseSRWLockExclusive(&self->workerLock_[wIdx]);
            }
            if (self->stop_.load(std::memory_order_acquire)) break;
            seenGen = curGen;
            self->RunWorkStealing();
            self->pendingWorkers_.val.fetch_sub(1u, std::memory_order_release);
        }
        return 0;
    }

    SRWLOCK                 wakeLock_{};
    CONDITION_VARIABLE      wakeCv_{};
    SRWLOCK                 workerLock_[kMaxWorkers]{};
    CONDITION_VARIABLE      workerCv_[kMaxWorkers]{};
    CacheLineAtomicU32      workerTargetGen_[kMaxWorkers]{};
    std::atomic<bool>       started_{false};
    std::atomic<bool>       stop_{false};
    std::atomic<uint32_t>   activeWorkersWanted_{0u};
    std::atomic<uint64_t>   totalHits_{0u};
    std::atomic<uint64_t>   prevBankHits_{0u};
    std::atomic<uint64_t>   stageDropCount_{0u};

    // Cache-line isolated hot synchronization counters (0 false sharing!)
    CacheLineAtomicU32      batchGen_{};
    CacheLineAtomicU32      nextBucketIdx_{};
    CacheLineAtomicU32      pendingWorkers_{};

    // Lock-free SPSC staging ring (MainThread producer -> RenderThread consumer, heap-backed for tiny stack footprint)
    alignas(64) std::atomic<uint32_t> stageHead_{0u};
    alignas(64) std::atomic<uint32_t> stageTail_{0u};
    std::unique_ptr<MtAnimJob[]>      stageRing_;

    uint32_t                numShards_         = 1u;
    std::atomic<uint32_t>   maxActiveWorkers_{1u};
    bool                    workerAffinityOk_[kMaxWorkers]{};
    uint32_t                lastActiveWorkers_ = 0u;
    uint32_t                activeBucketCount_ = 0u;
    uint32_t                activeBuckets_[kVirtualBuckets]{};
    int64_t                 batchNowQpc_       = 0;
    uint32_t                lastWorldResetGen_ = 0u;
    uint32_t                curBank_           = 0u;
    uint32_t                dispatchGen_       = 0u;
    bool                    inFrame_                = false;
    bool                    adaptiveTieringEnabled_ = false;
    bool                    sleepCacheEnabled_      = false;
    bool                    sampleBucketTiming_     = false;
    double                  lastBucketUs_[kVirtualBuckets]{};
    double                  lastMaxBucketUs_        = 0.0;
    hs_scheduler::UsefulWorkEstimate lastUsefulWork_{};
    double                  qpcToUs_                = 0.1;
    hs_scheduler::StageBreakdownUs       lastBreakdown_{};
    hs_scheduler::AdaptiveTierController tierCtrl_{};
    hs_scheduler::SleepStats             sleepStats_{};
    std::vector<uint32_t>                lastWakeupOrder_;
    WorkerEvalFn            evalFn_            = nullptr;
    StateResetFn            resetFn_           = nullptr;
    IsReadOnlyFrameFn       isReadOnlyFn_      = nullptr;
    void*                   userCtx_           = nullptr;

    std::vector<MtAnimJob>    localBatch_;
    ResultBank                banks_[kResultBanks]{};
    Bucket                    buckets_[kVirtualBuckets]{};
    WorkerParam               workerParams_[kMaxWorkers]{};
    HANDLE                    workerThreads_[kMaxWorkers]{};
};

} // namespace hs_skeletal_mt
