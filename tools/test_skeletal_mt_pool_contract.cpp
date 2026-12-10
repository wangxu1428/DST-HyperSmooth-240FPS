#ifdef NDEBUG
#undef NDEBUG
#endif
#include <array>
#include <atomic>
#include <cassert>
#include <cstdint>
#include <cstdio>
#include <vector>
#include "../native_plugin/skeletal_mt_pool.h"

struct Job { uint32_t entity; uint32_t pose; uint32_t epoch; bool valid; };
struct Result { uint32_t key; uint32_t pose; };

static std::vector<Result> Reference(const std::vector<Job>& jobs, uint32_t epoch, uint32_t& fallbackCalls) {
    std::vector<Result> out;
    for (const Job& j : jobs) {
        if (!j.valid || j.epoch != epoch) { ++fallbackCalls; continue; }
        out.push_back({j.entity, j.pose});
    }
    return out;
}

namespace {
struct MockState {
    uint32_t frameTweenEnts = 0u;
    uint32_t frameTweenBones = 0u;
    uint32_t frameShedCount = 0u;
    uint8_t frameShedLevel = 0u;
};
struct MockSlot { uintptr_t entity = 0u; uint32_t value = 0u; };
using Pool = hs_skeletal_mt::SkeletalMtPool<MockState, MockSlot>;
std::array<std::atomic<uint32_t>, 2048> g_entityInFlight{};
std::atomic<uint32_t> g_sameEntityConcurrent{0u};
std::atomic<uint32_t> g_evalCount{0u};

const void* Eval(MockState& state, const hs_skeletal_mt::MtAnimJob& job,
                 int64_t, MockSlot& slot, void*) {
    const uint32_t idx = static_cast<uint32_t>(job.entityKey % g_entityInFlight.size());
    if (g_entityInFlight[idx].fetch_add(1u, std::memory_order_acq_rel) != 0u) {
        g_sameEntityConcurrent.fetch_add(1u, std::memory_order_relaxed);
    }
    if (job.estimatedCost >= 1000u || job.boneCountHint >= 1000u) Sleep(2u);
    slot.entity = job.entityKey;
    slot.value = static_cast<uint32_t>(job.entityKey) ^ static_cast<uint32_t>(job.time);
    ++state.frameTweenEnts;
    state.frameTweenBones += std::max<uint32_t>(1u, job.boneCountHint);
    g_evalCount.fetch_add(1u, std::memory_order_relaxed);
    g_entityInFlight[idx].fetch_sub(1u, std::memory_order_release);
    return &slot;
}
void Reset(MockState& state) { state.frameTweenEnts = state.frameTweenBones = state.frameShedCount = 0u; }

uint32_t TestBucket(uintptr_t key) {
    uint64_t x = static_cast<uint64_t>(key);
    x ^= x >> 30; x *= 0xbf58476d1ce4e5b9ULL;
    x ^= x >> 27; x *= 0x94d049bb133111ebULL;
    x ^= x >> 31;
    return static_cast<uint32_t>(x & 15u);
}

void StageFrame(Pool& pool, std::vector<uint8_t>& cmdMem, uint32_t jobs, uint32_t frame, size_t cmdOffset) {
    uint32_t perBucket[16]{};
    uintptr_t key = 1u;
    uintptr_t entityKey = 0u;
    for (uint32_t i = 0u; i < jobs; ++i) {
        if ((i & 1u) == 0u) {
            while (perBucket[TestBucket(key)] >= 3u) ++key;
            entityKey = key++;
            ++perBucket[TestBucket(entityKey)];
        }
        hs_skeletal_mt::MtAnimJob job{};
        job.cmdPtr = &cmdMem[cmdOffset + i * 64u];
        job.entityKey = entityKey;
        job.animPtr = reinterpret_cast<const void*>(0x600000u);
        job.time = static_cast<float>(frame * 10000u + i);
        job.boneCountHint = 1u;
        if (i == 0u) { job.estimatedCost = 2000u; job.boneCountHint = 2000u; }
        pool.StageJob(job);
        ++key;
    }
}
}

int main() {
    for (uint32_t n : {31u, 32u, 33u}) {
        uint32_t even[16]{};
        for (uint32_t i = 0; i < n; ++i) ++even[i & 15u];
        const auto estimate = hs_scheduler::EstimateUsefulWork(even, 16u);
        const bool admitted = hs_scheduler::ShouldDispatchMt(estimate, 4u);
        assert(admitted == (n >= 32u));
    }
    uint32_t skew[16]{}; skew[0] = 32u;
    assert(!hs_scheduler::ShouldDispatchMt(hs_scheduler::EstimateUsefulWork(skew, 16u), 4u));
    uint32_t tinyBuckets[16]{}; tinyBuckets[0] = 16u; tinyBuckets[1] = 16u;
    assert(!hs_scheduler::ShouldDispatchMt(hs_scheduler::EstimateUsefulWork(tinyBuckets, 16u), 4u));

    std::vector<Job> jobs{{1, 100, 7, true}, {2, 200, 7, true}, {3, 300, 6, true}, {4, 400, 7, false}};
    uint32_t fallback = 0;
    const auto expected = Reference(jobs, 7, fallback);
    assert(expected.size() == 2u && fallback == 2u);
    fallback = 0;
    const auto reset = Reference(jobs, 8, fallback);
    assert(reset.empty() && fallback == jobs.size());
    fallback = 0;
    (void)Reference(jobs, 7, fallback);
    assert(fallback == 2u);

    // Runtime maxActiveWorkers changes apply without rebuilding the pre-created pool.
    Pool pool;
    assert(pool.EnsureStarted(20u, &Eval, &Reset, nullptr, 12u));
    assert(pool.NumShards() == 12u);
    constexpr uint32_t kJobs = 96u;
    std::vector<uint8_t> cmdMem(kJobs * 64u * 2u, 0u);
    uint32_t ents = 0u, bones = 0u, shed = 0u;
    pool.SetMaxActiveWorkers(2u);
    assert(pool.MaxActiveWorkers() == 2u);
    StageFrame(pool, cmdMem, kJobs, 1u, 0u);
    assert(pool.DispatchAndJoin(10000, 1u, ents, bones, shed) == kJobs);
    assert(pool.LastActiveWorkers() <= 2u && pool.LastActiveWorkers() >= 1u);
    assert(shed == 0u);
    const auto first = pool.LastStageBreakdown();
    assert(first.epoch != 0u && first.jobCount == kJobs && first.stageDropCount == 0u);
    assert(first.prepUs >= 0.0 && first.dispUs >= 0.0 && first.execUs >= 0.0);
    assert(first.waitUs >= 0.0 && first.mergeUs >= 0.0 && first.maxBucketUs >= 0.0);
    assert(first.activeWorkers == pool.LastActiveWorkers());
    pool.EndFrame();

    assert(pool.EnsureStarted(20u, &Eval, &Reset, nullptr, 8u));
    assert(pool.MaxActiveWorkers() == 8u && pool.NumShards() == 8u);
    StageFrame(pool, cmdMem, kJobs, 2u, kJobs * 64u);
    ents = bones = shed = 0u;
    assert(pool.DispatchAndJoin(20000, 1u, ents, bones, shed) == kJobs);
    assert(pool.LastActiveWorkers() > 2u && pool.LastActiveWorkers() <= 8u);
    assert(ents == kJobs && shed == 0u);
    const auto second = pool.LastStageBreakdown();
    const auto sameFrame = pool.LastStageBreakdown();
    assert(second.epoch == first.epoch + 1u);
    assert(second.epoch == sameFrame.epoch && second.jobCount == sameFrame.jobCount);
    assert(second.stageDropCount == sameFrame.stageDropCount && second.activeWorkers == sameFrame.activeWorkers);
    assert(second.stageDropCount == 0u && second.maxBucketUs >= 0.0);
    for (uint32_t i = 0u; i < kJobs; ++i) {
        const auto* result = static_cast<const MockSlot*>(pool.LookupResult(
            &cmdMem[kJobs * 64u + i * 64u], reinterpret_cast<const void*>(0x600000u), 0,
            static_cast<float>(20000u + i)));
        if (!result) std::fprintf(stderr, "lookup miss i=%u epoch=%u jobs=%u active=%u\n", i, second.epoch, second.jobCount, second.activeWorkers);
        assert(result != nullptr);
        assert(result->value == (static_cast<uint32_t>(result->entity) ^ (20000u + i)));
    }
    assert(g_sameEntityConcurrent.load(std::memory_order_relaxed) == 0u);
    assert(g_evalCount.load(std::memory_order_relaxed) == kJobs * 2u);
    pool.EndFrame();
    pool.Shutdown(false);

    // Full stage queue increments an atomic, observable drop counter.
    Pool saturated;
    hs_skeletal_mt::MtAnimJob staged{};
    for (uint32_t i = 0u; i < hs_skeletal_mt::kMaxStagedJobs + 3u; ++i) saturated.StageJob(staged);
    assert(saturated.StageDropCount() == 3u);

    std::puts("skeletal_mt_pool_contract: PASS (dynamic cap, cost-aware entity isolation, stage drops, frame snapshots, zero shed/drop)");
    return 0;
}
