#pragma once
// =============================================================================
// HyperSmooth v3.5 — Global Elastic Hardware Resource Pool
// =============================================================================
// Dynamically scales CPU worker parallelism, host RAM geometry/shadow caches,
// Lua GC headroom, and persistent GPU ring buffers (VRAM + Bindless/SSBO)
// according to live system RAM headroom, DXGI VRAM pressure, core count,
// OpenGL 4.6 capabilities, and selected hardware tier.
// =============================================================================

#include <windows.h>

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <limits>

#include "hardware_tier.h"

namespace hs_elastic_pool {

inline constexpr uint8_t kPressureAbundant = 0u;
inline constexpr uint8_t kPressureModerate = 1u;
inline constexpr uint8_t kPressureTight    = 2u;

inline bool SafeComputeAllocationBytes(size_t count, size_t stride, size_t& outBytes) noexcept {
    outBytes = 0u;
    if (count != 0u && stride > std::numeric_limits<size_t>::max() / count) return false;
    outBytes = count * stride;
    return true;
}

struct ElasticHostSnapshot {
    hs_hw_tier::HardwareTier tier               = hs_hw_tier::HardwareTier::Unleashed;
    uint32_t                 logicalCores       = 1u;
    uint64_t                 totalRamMb         = 0ULL;
    uint64_t                 availRamMb         = 0ULL;
    float                    vramUsedMb         = 0.0f;
    float                    vramBudgetMb       = 0.0f;
    bool                     isNativeGl         = false;
    bool                     hasBufferStorage   = false;
    bool                     hasSsbo            = false;
    bool                     hasBindlessTexture = false;
    bool                     hasBaseVertex      = false;
    uint32_t                 lastAnimEnts       = 0u;
};

struct ElasticPoolPlan {
    uint8_t  pressureLevel             = kPressureAbundant;
    uint32_t maxSkeletalWorkers        = 1u;
    size_t   vbPoolMaxBytes            = 64u * 1024u * 1024u;
    size_t   vbPoolMaxCount            = 1024u;
    uint64_t vbPoolIdleEvictFrames     = 1800u;
    size_t   spriteShadowCacheBytes    = 64u * 1024u * 1024u;
    int      gcHeadroomMinKb           = 262144;
    int      gcHeadroomMaxKb           = 0x320000;
    uint32_t gpuRingMaxVertsPerFrame   = 65536u;
    uint32_t gpuRingMaxIndicesPerFrame = 131072u;
    uint32_t gpuRingMaxInstsPerFrame   = 8192u;
    bool     enableGpuDrivenBindless   = false;
};

// POD snapshot for logs/telemetry. Caps are policy limits; the other fields are
// independently measured quantities and must not be inferred from a cap.
struct ElasticPoolTelemetry {
    uint64_t capBytes               = 0u;
    uint64_t requestedBytes         = 0u;
    uint64_t allocatedBytes         = 0u;
    uint64_t activeBytes            = 0u;
    uint64_t retainedBytes          = 0u;
    uint64_t driverCurrentUsageBytes= 0u;
    uint64_t highWaterBytes         = 0u;
    uint64_t capObjects             = 0u;
    uint64_t requestedObjects       = 0u;
    uint64_t allocatedObjects      = 0u;
    uint64_t activeObjects         = 0u;
    uint64_t retainedObjects       = 0u;
    uint64_t highWaterObjects      = 0u;
};

enum class ElasticControllerPhase : uint8_t {
    Stable = 0u,
    GrowPending,
    ShrinkPending,
    SafeTrim,
};

struct ElasticControllerConfig {
    uint8_t  shrinkConfirmWindows = 3u;
    uint8_t  cooldownWindows      = 8u;
};

struct ElasticControllerState {
    uint8_t                pressureLevel = kPressureAbundant;
    uint8_t                candidateLevel = kPressureAbundant;
    uint8_t                candidateWindows = 0u;
    uint8_t                cooldownRemaining = 0u;
    ElasticControllerPhase phase = ElasticControllerPhase::Stable;
    uint64_t               transitions = 0u;
    ElasticPoolTelemetry   telemetry{};
};

inline void SetElasticTelemetry(ElasticControllerState& state,
                                const ElasticPoolTelemetry& telemetry) noexcept {
    state.telemetry = telemetry;
}

// Samples pressure with separate entry/exit thresholds. `state.pressureLevel`
// selects the hysteresis band; callers can pass the result to AdvanceElasticController.
inline uint8_t SampleElasticPressure(const ElasticControllerState& state,
                                     const ElasticHostSnapshot& snap) noexcept {
    const uint8_t current = std::min<uint8_t>(state.pressureLevel, kPressureTight);
    uint8_t ramLevel = kPressureAbundant;
    if (snap.availRamMb > 0u) {
        if (current == kPressureTight) {
            if (snap.availRamMb < 5120u) ramLevel = kPressureTight;
            else if (snap.availRamMb < 9216u) ramLevel = kPressureModerate;
        } else if (current == kPressureModerate) {
            if (snap.availRamMb < 4096u) ramLevel = kPressureTight;
            else if (snap.availRamMb < 9216u) ramLevel = kPressureModerate;
        } else {
            if (snap.availRamMb < 4096u) ramLevel = kPressureTight;
            else if (snap.availRamMb < 8192u) ramLevel = kPressureModerate;
        }
    }

    uint8_t vramLevel = kPressureAbundant;
    const bool validVram = std::isfinite(snap.vramBudgetMb) && std::isfinite(snap.vramUsedMb) &&
                           snap.vramBudgetMb > 256.0f && snap.vramUsedMb >= 0.0f;
    if (validVram) {
        const float ratio = snap.vramUsedMb / snap.vramBudgetMb;
        if (current == kPressureTight) {
            if (ratio > 0.72f) vramLevel = kPressureTight;
            else if (ratio > 0.58f) vramLevel = kPressureModerate;
        } else if (current == kPressureModerate) {
            if (ratio > 0.78f) vramLevel = kPressureTight;
            else if (ratio > 0.58f) vramLevel = kPressureModerate;
        } else {
            if (ratio > 0.78f) vramLevel = kPressureTight;
            else if (ratio > 0.62f) vramLevel = kPressureModerate;
        }
    }
    return std::max(ramLevel, vramLevel);
}

// Pressure increases take effect immediately. Pressure decreases need multiple
// consecutive windows plus a cooldown, and return true only at a safe trim point.
inline bool AdvanceElasticController(ElasticControllerState& state,
                                     uint8_t sampledPressure,
                                     bool safeToTrim,
                                     const ElasticControllerConfig& config = {}) noexcept {
    sampledPressure = std::min<uint8_t>(sampledPressure, kPressureTight);
    if (state.cooldownRemaining > 0u) --state.cooldownRemaining;

    if (sampledPressure > state.pressureLevel) {
        state.pressureLevel = sampledPressure;
        state.candidateLevel = sampledPressure;
        state.candidateWindows = 0u;
        state.cooldownRemaining = config.cooldownWindows;
        state.phase = ElasticControllerPhase::GrowPending;
        if (state.transitions != UINT64_MAX) ++state.transitions;
        return false;
    }

    if (sampledPressure >= state.pressureLevel) {
        state.candidateLevel = state.pressureLevel;
        state.candidateWindows = 0u;
        state.phase = ElasticControllerPhase::Stable;
        return false;
    }

    if (state.candidateLevel != sampledPressure) {
        state.candidateLevel = sampledPressure;
        state.candidateWindows = 1u;
    } else if (state.candidateWindows < UINT8_MAX) {
        ++state.candidateWindows;
    }
    state.phase = ElasticControllerPhase::ShrinkPending;
    const uint8_t needed = std::max<uint8_t>(1u, config.shrinkConfirmWindows);
    if (state.candidateWindows < needed || state.cooldownRemaining > 0u || !safeToTrim) {
        return false;
    }

    state.pressureLevel = state.candidateLevel;
    state.candidateWindows = 0u;
    state.cooldownRemaining = config.cooldownWindows;
    state.phase = ElasticControllerPhase::SafeTrim;
    if (state.transitions != UINT64_MAX) ++state.transitions;
    return true;
}

inline uint64_t QueryLiveAvailRamMb() noexcept {
    MEMORYSTATUSEX ms{};
    ms.dwLength = sizeof(ms);
    if (!GlobalMemoryStatusEx(&ms)) return 0ULL;
    return static_cast<uint64_t>(ms.ullAvailPhys / (1024ULL * 1024ULL));
}

inline ElasticPoolPlan ComputeElasticPlan(const ElasticHostSnapshot& snap,
                                          uint8_t pressureOverride = UINT8_MAX) noexcept {
    ElasticPoolPlan p{};

    const bool validVram = std::isfinite(snap.vramBudgetMb) && std::isfinite(snap.vramUsedMb) &&
                           snap.vramBudgetMb > 256.0f && snap.vramUsedMb >= 0.0f;
    const float vramUseRatio = validVram ? (snap.vramUsedMb / snap.vramBudgetMb) : 0.0f;
    const bool ramTight    = (snap.availRamMb > 0ULL && snap.availRamMb < 4096ULL);
    const bool vramTight   = validVram && vramUseRatio > 0.78f;
    const bool ramMod      = (snap.availRamMb > 0ULL && snap.availRamMb < 8192ULL);
    const bool vramMod     = validVram && vramUseRatio > 0.62f;

    if (ramTight || vramTight) {
        p.pressureLevel = kPressureTight;
    } else if (ramMod || vramMod) {
        p.pressureLevel = kPressureModerate;
    } else {
        p.pressureLevel = kPressureAbundant;
    }

    if (pressureOverride <= kPressureTight) {
        p.pressureLevel = pressureOverride;
    }

    // CPU elastic worker ceiling
    uint32_t w = 1u;
    if      (snap.logicalCores >= 16u) w = 12u;
    else if (snap.logicalCores >= 12u) w = 8u;
    else if (snap.logicalCores >= 6u)  w = 6u;
    else if (snap.logicalCores >= 4u)  w = 2u;
    if (snap.tier == hs_hw_tier::HardwareTier::Low && w > 4u) {
        w = 4u;
    }
    p.maxSkeletalWorkers = w;

    // Host RAM geometry / shadow caches + Lua GC elastic headroom
    const bool highRam16 = (snap.totalRamMb == 0ULL || snap.totalRamMb >= 16384ULL) &&
                           (snap.availRamMb == 0ULL || snap.availRamMb >= 8192ULL);
    const bool highRam24 = (snap.totalRamMb >= 24576ULL) &&
                           (snap.availRamMb == 0ULL || snap.availRamMb >= 12288ULL);

    switch (snap.tier) {
        case hs_hw_tier::HardwareTier::Low:
            p.vbPoolMaxBytes         = 32u * 1024u * 1024u;
            p.vbPoolMaxCount         = 512u;
            p.vbPoolIdleEvictFrames  = 600u;
            p.spriteShadowCacheBytes = 32u * 1024u * 1024u;
            p.gcHeadroomMinKb        = 131072;
            p.gcHeadroomMaxKb        = 1048576;
            break;

        case hs_hw_tier::HardwareTier::Unleashed:
            if (p.pressureLevel == kPressureAbundant && highRam16) {
                p.vbPoolMaxBytes         = 512u * 1024u * 1024u;
                p.vbPoolMaxCount         = 8192u;
                p.vbPoolIdleEvictFrames  = 14400u;
                p.spriteShadowCacheBytes = 512u * 1024u * 1024u;
            } else if (p.pressureLevel <= kPressureModerate) {
                p.vbPoolMaxBytes         = 256u * 1024u * 1024u;
                p.vbPoolMaxCount         = 4096u;
                p.vbPoolIdleEvictFrames  = 7200u;
                p.spriteShadowCacheBytes = 256u * 1024u * 1024u;
            } else {
                p.vbPoolMaxBytes         = 64u * 1024u * 1024u;
                p.vbPoolMaxCount         = 1024u;
                p.vbPoolIdleEvictFrames  = 1800u;
                p.spriteShadowCacheBytes = 64u * 1024u * 1024u;
            }
            if (p.pressureLevel == kPressureAbundant && highRam24) {
                p.gcHeadroomMinKb = 786432;   // 768 MB
                p.gcHeadroomMaxKb = 6291456;  // 6144 MB
            } else if (p.pressureLevel <= kPressureModerate) {
                p.gcHeadroomMinKb = 524288;   // 512 MB
                p.gcHeadroomMaxKb = 4194304;  // 4096 MB
            } else {
                p.gcHeadroomMinKb = 262144;   // 256 MB
                p.gcHeadroomMaxKb = 2097152;  // 2048 MB
            }
            break;

        case hs_hw_tier::HardwareTier::Balanced:
        default:
            p.vbPoolMaxBytes         = 64u * 1024u * 1024u;
            p.vbPoolMaxCount         = 1024u;
            p.vbPoolIdleEvictFrames  = 1800u;
            p.spriteShadowCacheBytes = 64u * 1024u * 1024u;
            if (p.pressureLevel == kPressureTight) {
                p.gcHeadroomMinKb = 131072;
                p.gcHeadroomMaxKb = 1572864;
            } else {
                p.gcHeadroomMinKb = 262144;
                p.gcHeadroomMaxKb = 0x320000;
            }
            break;
    }

    // Low-RAM host safety clamp (<10 GB total physical RAM)
    if (snap.totalRamMb > 0ULL && snap.totalRamMb < 10240ULL) {
        p.vbPoolMaxBytes         = std::min<size_t>(p.vbPoolMaxBytes, 64u * 1024u * 1024u);
        p.vbPoolMaxCount         = std::min<size_t>(p.vbPoolMaxCount, 1024u);
        p.vbPoolIdleEvictFrames  = std::min<uint64_t>(p.vbPoolIdleEvictFrames, 1800u);
        p.spriteShadowCacheBytes = std::min<size_t>(p.spriteShadowCacheBytes, 64u * 1024u * 1024u);
        p.gcHeadroomMinKb        = std::min<int>(p.gcHeadroomMinKb, 262144);
        p.gcHeadroomMaxKb        = std::min<int>(p.gcHeadroomMaxKb, 0x320000);
    }

    // GPU Persistent Ring Budgets (triple-buffered AZDO VBO/IBO/SSBO per-frame capacities)
    // Mega-bases with 1,400+ entities / 20,000+ bones emit 400K-900K+ sprite vertices/frame;
    // on Unleashed (8GB+ GPU, Abundant VRAM) allocate 1M verts / 2M indices / 64K insts (~100MB VRAM)
    // so GPU-Driven Bindless+SSBO NEVER overflows into slow UploadRingSlice fallback!
    if (snap.tier == hs_hw_tier::HardwareTier::Low || p.pressureLevel == kPressureTight) {
        p.gpuRingMaxVertsPerFrame   = 65536u;
        p.gpuRingMaxIndicesPerFrame = 131072u;
        p.gpuRingMaxInstsPerFrame   = 8192u;
    } else if (snap.tier == hs_hw_tier::HardwareTier::Unleashed && p.pressureLevel == kPressureAbundant) {
        p.gpuRingMaxVertsPerFrame   = 1048576u;
        p.gpuRingMaxIndicesPerFrame = 2097152u;
        p.gpuRingMaxInstsPerFrame   = 65536u;
    } else {
        p.gpuRingMaxVertsPerFrame   = 262144u;
        p.gpuRingMaxIndicesPerFrame = 524288u;
        p.gpuRingMaxInstsPerFrame   = 32768u;
    }

    // GPU-Driven Bindless Texture + Persistent SSBO gating (NVIDIA / Desktop GL 4.6)
    p.enableGpuDrivenBindless = snap.isNativeGl &&
                                snap.hasBufferStorage &&
                                snap.hasSsbo &&
                                snap.hasBindlessTexture &&
                                snap.hasBaseVertex &&
                                (snap.tier != hs_hw_tier::HardwareTier::Low);

    return p;
}

} // namespace hs_elastic_pool
