#pragma once
// =============================================================================
// HyperScheduler (M0+M1) — Unified C++ Task Contract & 6-Stage Telemetry Layer
// =============================================================================
// Architecture principles (mapped from Factorio FFF & i7-12700KF 6-stage bench):
//   - Orchestration & contract layer only: never touches Klei lua_State or
//     mutates host C++ Entity memory layout on worker threads.
//   - 4-phase separation: Preparation -> Partitioning -> Execution -> Commit.
//   - Mandatory 6-stage microsecond breakdown:
//       Prep -> Disp -> Exec -> Wait -> Merge -> Commit
//   - Zero extra link dependencies: Windows power-plan probe loads powrprof.dll
//     dynamically (Factorio FFF #261 balanced-plan stutter diagnostics).
// =============================================================================

#include <windows.h>

#include <algorithm>
#include <cstdint>
#include <cstring>

namespace hs_scheduler {

// Soft admission limit shared by optional frame work. Once started, a job
// still owns its normal completion path even if it overruns the budget.
inline double FrameWorkDeadlineUs(uint32_t targetFps) noexcept {
    constexpr uint32_t kUnlimitedFallbackFps = 165;
    const uint32_t fps = targetFps > 0 ? targetFps : kUnlimitedFallbackFps;
    return 800000.0 / static_cast<double>(fps); // Reserve 20% for remaining frame work.
}

struct UsefulWorkEstimate {
    uint32_t usefulJobs = 0u;
    uint32_t nonEmptyBuckets = 0u;
    uint32_t maxBucketJobs = 0u;
    uint32_t totalJobs = 0u;
};

// Conservatively discount duplicate entity jobs: dispatch overhead is rarely
// repaid when a small number of entities fan out into many staged commands.
inline UsefulWorkEstimate EstimateUsefulWork(const uint32_t* bucketJobs, uint32_t bucketCount) noexcept {
    UsefulWorkEstimate e{};
    if (!bucketJobs) return e;
    for (uint32_t i = 0u; i < bucketCount; ++i) {
        const uint32_t n = bucketJobs[i];
        e.totalJobs += n;
        if (n != 0u) ++e.nonEmptyBuckets;
        e.maxBucketJobs = std::max(e.maxBucketJobs, n);
        // Up to four useful units per bucket job; cap skew's contribution so a
        // single long bucket cannot make an otherwise tiny batch look parallel.
        e.usefulJobs += std::min(n, 4u);
    }
    return e;
}

inline bool ShouldDispatchMt(const UsefulWorkEstimate& e, uint32_t workers) noexcept {
    if (workers <= 1u || e.totalJobs < 32u || e.usefulJobs < 32u || e.nonEmptyBuckets < 2u) return false;
    return e.maxBucketJobs * 4u <= e.totalJobs * 3u;
}

class ShadowUpdateCadence {
public:
    uint32_t Stride() const noexcept { return stride_; }

    void Observe(double renderUs, double deadlineUs) noexcept {
        // Respond to sustained load and recover slowly enough to avoid toggling
        // as the renderer alternates between fresh and reused shadow maps.
        const bool switchFrame = stride_ == 1u
            ? renderUs >= deadlineUs
            : renderUs <= deadlineUs * 0.75;
        samples_ = switchFrame ? samples_ + 1u : 0u;
        if (samples_ >= (stride_ == 1u ? 12u : 120u)) {
            stride_ = 3u - stride_;
            samples_ = 0u;
        }
    }

private:
    uint32_t stride_ = 1u;
    uint32_t samples_ = 0u;
};

struct TextureUploadBudget {
    struct Queue {
        uint32_t pendingSince = 0;
        bool pending = false;
    };

    uint32_t frame = 0;
    uint32_t world = 0;
    double usedUs = 0.0;
    bool forced = false;
    Queue queues[2]{};

    void BeginFrame(uint32_t frameSeq, uint32_t worldGen) noexcept {
        if (world != worldGen) {
            *this = {};
            world = worldGen;
        }
        if (frame != frameSeq) {
            frame = frameSeq;
            usedUs = 0.0;
            forced = false;
        }
    }

    bool Admit(Queue& queue, double elapsedUs, double deadlineUs, double sliceUs) noexcept {
        if (!queue.pending) {
            queue.pendingSince = frame;
            queue.pending = true;
        }
        if (elapsedUs < deadlineUs && usedUs < sliceUs) return true;

        // Keep both FIFO heads moving even when few frames have spare time.
        // At most one job can borrow time in any client frame.
        if (forced || frame - queue.pendingSince < 4u) return false;
        forced = true;
        return true;
    }

    void Finish(Queue& queue, double elapsedUs, bool remains) noexcept {
        usedUs += elapsedUs;
        queue.pendingSince = frame;
        queue.pending = remains;
    }
};

enum class TaskId : uint16_t {
    Unknown           = 0u,
    SkeletalEval      = 1u,
    RenderPrepare     = 2u,
    ShadowPrepare     = 3u,
    StaticRenderCache = 4u,
};

enum class CommitPhase : uint8_t {
    MainThreadPreRender  = 0u,
    RenderThreadPreDraw  = 1u,
    RenderThreadPostDraw = 2u,
};

struct StageBreakdownUs {
    double   prepUs        = 0.0;
    double   dispUs        = 0.0;
    double   execUs        = 0.0;
    double   waitUs        = 0.0;
    double   mergeUs       = 0.0;
    double   commitUs      = 0.0;
    uint32_t jobCount      = 0u;
    uint32_t activeWorkers = 0u;
    uint32_t epoch         = 0u;
    double   maxBucketUs   = 0.0;
    uint32_t stageDropCount = 0u;
    bool     affinityOk    = true;

    double TotalUs() const noexcept {
        return prepUs + dispUs + execUs + waitUs + mergeUs + commitUs;
    }
};

struct TaskContract {
    TaskId      taskId         = TaskId::Unknown;
    const char* owner          = "unknown";
    uint32_t    epoch          = 0u;
    uint32_t    determinismKey = 0u;
    CommitPhase commitPhase    = CommitPhase::RenderThreadPreDraw;
    bool        fallbackActive = false;
};

enum class PowerPlanKind : uint8_t {
    Unknown         = 0u,
    PowerSaver      = 1u,
    Balanced        = 2u,
    HighPerformance = 3u,
    UltimatePerf    = 4u,
    Custom          = 5u,
};

inline const char* PowerPlanName(PowerPlanKind k) noexcept {
    switch (k) {
        case PowerPlanKind::PowerSaver:      return "PowerSaver";
        case PowerPlanKind::Balanced:        return "Balanced";
        case PowerPlanKind::HighPerformance: return "HighPerformance";
        case PowerPlanKind::UltimatePerf:    return "UltimatePerformance";
        case PowerPlanKind::Custom:          return "Custom";
        default:                             return "Unknown";
    }
}

inline PowerPlanKind DetectActivePowerPlan() noexcept {
    using PowerGetActiveScheme_t = DWORD (WINAPI*)(HKEY, GUID**);
    HMODULE hPowr = GetModuleHandleW(L"powrprof.dll");
    bool loadedHere = false;
    if (!hPowr) {
        hPowr = LoadLibraryW(L"powrprof.dll");
        loadedHere = (hPowr != nullptr);
    }
    if (!hPowr) return PowerPlanKind::Unknown;

    auto fn = reinterpret_cast<PowerGetActiveScheme_t>(GetProcAddress(hPowr, "PowerGetActiveScheme"));
    PowerPlanKind kind = PowerPlanKind::Unknown;
    if (fn) {
        GUID* activeGuid = nullptr;
        if (fn(nullptr, &activeGuid) == ERROR_SUCCESS && activeGuid != nullptr) {
            static constexpr GUID kGuidPowerSaver = { 0xa1841308, 0x3541, 0x4fab, { 0xbc,0x81,0xf7,0x15,0x56,0xf2,0x0b,0x4a } };
            static constexpr GUID kGuidBalanced   = { 0x381b4222, 0xf694, 0x41f0, { 0x96,0x85,0xff,0x5b,0xb2,0x60,0xdf,0x2e } };
            static constexpr GUID kGuidHighPerf   = { 0x8c5e7fda, 0xe8bf, 0x4a96, { 0x9a,0x85,0xa6,0xe2,0x3a,0x8c,0x63,0x5c } };
            static constexpr GUID kGuidUltimate   = { 0xe9a42b02, 0xd5df, 0x448d, { 0xaa,0x00,0x03,0xf1,0x47,0x49,0xeb,0x61 } };
            if (std::memcmp(activeGuid, &kGuidPowerSaver, sizeof(GUID)) == 0)      kind = PowerPlanKind::PowerSaver;
            else if (std::memcmp(activeGuid, &kGuidBalanced, sizeof(GUID)) == 0)   kind = PowerPlanKind::Balanced;
            else if (std::memcmp(activeGuid, &kGuidHighPerf, sizeof(GUID)) == 0)   kind = PowerPlanKind::HighPerformance;
            else if (std::memcmp(activeGuid, &kGuidUltimate, sizeof(GUID)) == 0)   kind = PowerPlanKind::UltimatePerf;
            else                                                                   kind = PowerPlanKind::Custom;
            LocalFree(activeGuid);
        }
    }
    if (loadedHere) {
        FreeLibrary(hPowr);
    }
    return kind;
}

// =============================================================================
// M2: JIT-Style Runtime Adaptive Tier Controller (Zero Ping-Pong Hysteresis)
// =============================================================================
// Calibrated from i7-12700KF 6-stage breakdown crossover measurements:
//   - Light/small batches stay on Tier0_Inline (1T, 0 wakeup/barrier tax).
//   - Medium workloads run Tier1_Compact (4T/8T P-core sweet spot).
//   - Heavy/mega-base workloads immediately promote to Tier2_Full (maxWorkers).
//   - Downgrades require kDowngradeHoldFrames consecutive light frames.
enum class ExecTier : uint8_t {
    Inline  = 0u,
    Compact = 1u,
    Full    = 2u,
};

inline const char* ExecTierName(ExecTier t) noexcept {
    switch (t) {
        case ExecTier::Inline:  return "T0_Inline";
        case ExecTier::Compact: return "T1_Compact";
        case ExecTier::Full:    return "T2_Full";
        default:                return "?";
    }
}

class AdaptiveTierController {
public:
    static constexpr uint32_t kWarmupFrames        = 8u;
    static constexpr uint32_t kDowngradeHoldFrames = 30u;

    void Reset() noexcept {
        tier_          = ExecTier::Compact;
        samples_       = 0u;
        holdFrames_    = 0u;
        tierChanges_   = 0u;
        emaJobNs_      = 120.0;
        emaDispOverUs_ = 22.0;
    }

    uint32_t SelectWorkers(uint32_t totalJobs, uint32_t maxWorkers, uint32_t baselineWorkers) noexcept {
        if (maxWorkers <= 1u || totalJobs < 32u) {
            SetTier(ExecTier::Inline);
            holdFrames_ = 0u;
            return 1u;
        }
        if (samples_ < kWarmupFrames) {
            if (baselineWorkers <= 1u)      tier_ = ExecTier::Inline;
            else if (baselineWorkers < maxWorkers) tier_ = ExecTier::Compact;
            else                            tier_ = ExecTier::Full;
            return baselineWorkers;
        }

        const double estSerialUs       = (static_cast<double>(totalJobs) * emaJobNs_) * 0.001;
        // Keep light/medium exploration scenes (<=~75 ents, ~0.07-0.12ms inline) on Render Thread
        // with 0.0us OS wakeup jitter; promote to Compact/Full only when parallel speedup clearly wins!
        const double inlineToCompactUs = std::max(185.0, emaDispOverUs_ * 3.2);
        const double compactToInlineUs = inlineToCompactUs * 0.65;
        const double compactToFullUs   = std::max(340.0, emaDispOverUs_ * 6.0);
        const double fullToCompactUs   = compactToFullUs * 0.65;

        // Fast-path immediate promotion on sudden mega-base / boss arrival
        if (estSerialUs >= compactToFullUs && totalJobs >= 256u) {
            SetTier(ExecTier::Full);
            holdFrames_ = 0u;
        } else if (tier_ == ExecTier::Inline && estSerialUs >= inlineToCompactUs) {
            SetTier(ExecTier::Compact);
            holdFrames_ = 0u;
        } else if (tier_ == ExecTier::Full && (estSerialUs < fullToCompactUs || totalJobs < 200u)) {
            if (++holdFrames_ >= kDowngradeHoldFrames) {
                SetTier(ExecTier::Compact);
                holdFrames_ = 0u;
            }
        } else if (tier_ == ExecTier::Compact && estSerialUs < compactToInlineUs) {
            if (++holdFrames_ >= kDowngradeHoldFrames) {
                SetTier(ExecTier::Inline);
                holdFrames_ = 0u;
            }
        } else {
            holdFrames_ = 0u;
        }

        switch (tier_) {
            case ExecTier::Inline:
                return 1u;
            case ExecTier::Compact:
                return std::min<uint32_t>(maxWorkers, (totalJobs < 200u) ? 4u : 8u);
            case ExecTier::Full:
            default:
                return maxWorkers;
        }
    }

    void RecordSample(const StageBreakdownUs& bd) noexcept {
        if (bd.jobCount == 0u) return;
        double sampleJobNs = 0.0;
        if (bd.activeWorkers <= 1u) {
            sampleJobNs = (bd.execUs * 1000.0) / static_cast<double>(bd.jobCount);
        } else {
            const double effPar = std::max(1.0, static_cast<double>(bd.activeWorkers) * 0.65);
            sampleJobNs = ((bd.execUs + bd.waitUs) * effPar * 1000.0) / static_cast<double>(bd.jobCount);
        }
        // Reject single-frame OS preemption outliers so one 18ms context switch never poisons emaJobNs_!
        const double outlierCap = (samples_ >= kWarmupFrames)
            ? std::min(50000.0, std::max(4500.0, emaJobNs_ * 4.0))
            : 12000.0;
        sampleJobNs = std::clamp(sampleJobNs, 5.0, outlierCap);

        const double alphaJ = (samples_ < kWarmupFrames) ? 0.35 : 0.12;
        if (samples_ == 0u) {
            emaJobNs_ = sampleJobNs;
        } else {
            emaJobNs_ += alphaJ * (sampleJobNs - emaJobNs_);
        }

        if (bd.activeWorkers > 1u) {
            const double overUs = std::clamp(bd.dispUs + bd.waitUs + bd.mergeUs, 5.0, 250.0);
            const double alphaO = (samples_ < kWarmupFrames) ? 0.35 : 0.10;
            emaDispOverUs_ += alphaO * (overUs - emaDispOverUs_);
        }
        ++samples_;
    }

    ExecTier CurrentTier() const noexcept    { return tier_; }
    double   EmaJobNs() const noexcept       { return emaJobNs_; }
    double   EmaDispOverUs() const noexcept  { return emaDispOverUs_; }
    uint32_t TierChanges() const noexcept    { return tierChanges_; }
    uint32_t SampleCount() const noexcept    { return samples_; }

private:
    void SetTier(ExecTier next) noexcept {
        if (tier_ != next) {
            tier_ = next;
            ++tierChanges_;
        }
    }

    ExecTier tier_          = ExecTier::Compact;
    uint32_t samples_       = 0u;
    uint32_t holdFrames_    = 0u;
    uint32_t tierChanges_   = 0u;
    double   emaJobNs_      = 120.0;
    double   emaDispOverUs_ = 22.0;
};

// =============================================================================
// M3: Sleep / Wakeup Telemetry Summary (Factorio FFF #67 / #148 / #364)
// =============================================================================
struct SleepStats {
    uint32_t lastSleepHits  = 0u;
    uint32_t lastWakeups    = 0u;
    uint64_t totalSleepHits = 0u;
    uint64_t totalWakeups   = 0u;
};

// =============================================================================
// M4: Unified Frame Orchestrator & Epoch ABA Contract Validator (Section 5.1-5.2)
// =============================================================================
class FrameOrchestrator {
public:
    static constexpr size_t kMaxTasks = 8u;

    struct TaskSlot {
        bool             registered = false;
        TaskContract     contract{};
        StageBreakdownUs lastBreakdown{};
        uint64_t         commitOk       = 0u;
        uint64_t         commitRejected = 0u;
    };

    void RegisterTask(TaskId id, const char* owner, CommitPhase phase) noexcept {
        const size_t idx = static_cast<size_t>(id);
        if (idx >= kMaxTasks) return;
        TaskSlot& sl = slots_[idx];
        sl.registered             = true;
        sl.contract.taskId        = id;
        sl.contract.owner         = owner ? owner : "unknown";
        sl.contract.commitPhase   = phase;
        sl.contract.epoch         = frameEpoch_;
        sl.contract.fallbackActive = false;
    }

    uint32_t BeginFrame() noexcept {
        ++frameEpoch_;
        if (frameEpoch_ == 0u) ++frameEpoch_;
        for (size_t i = 0u; i < kMaxTasks; ++i) {
            if (slots_[i].registered) {
                slots_[i].contract.epoch = frameEpoch_;
                slots_[i].contract.fallbackActive = false;
            }
        }
        return frameEpoch_;
    }

    void RecordTaskBreakdown(TaskId id, const StageBreakdownUs& bd) noexcept {
        const size_t idx = static_cast<size_t>(id);
        if (idx >= kMaxTasks || !slots_[idx].registered) return;
        slots_[idx].lastBreakdown = bd;
    }

    // Validates CommitPhase and Frame Epoch (ABA guard: rejects stale worker results!)
    bool ValidateCommit(TaskId id, uint32_t resultEpoch, CommitPhase currentPhase) noexcept {
        const size_t idx = static_cast<size_t>(id);
        if (idx >= kMaxTasks || !slots_[idx].registered) return false;
        TaskSlot& sl = slots_[idx];
        if (sl.contract.commitPhase != currentPhase || resultEpoch != frameEpoch_) {
            sl.contract.fallbackActive = true;
            ++sl.commitRejected;
            return false;
        }
        sl.contract.fallbackActive = false;
        ++sl.commitOk;
        return true;
    }

    StageBreakdownUs AggregateFrameBreakdown() const noexcept {
        StageBreakdownUs sum{};
        sum.epoch = frameEpoch_;
        for (size_t i = 0u; i < kMaxTasks; ++i) {
            if (!slots_[i].registered) continue;
            const auto& b = slots_[i].lastBreakdown;
            if (b.epoch != frameEpoch_) continue;
            sum.prepUs        += b.prepUs;
            sum.dispUs        += b.dispUs;
            sum.execUs        += b.execUs;
            sum.waitUs        += b.waitUs;
            sum.mergeUs       += b.mergeUs;
            sum.commitUs      += b.commitUs;
            sum.jobCount      += b.jobCount;
            if (b.activeWorkers > sum.activeWorkers) sum.activeWorkers = b.activeWorkers;
        }
        return sum;
    }

    const TaskSlot& GetSlot(TaskId id) const noexcept {
        const size_t idx = static_cast<size_t>(id);
        return slots_[(idx < kMaxTasks) ? idx : 0u];
    }

    uint32_t CurrentEpoch() const noexcept { return frameEpoch_; }

private:
    uint32_t frameEpoch_ = 0u;
    TaskSlot slots_[kMaxTasks]{};
};

} // namespace hs_scheduler
