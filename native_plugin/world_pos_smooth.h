#pragma once

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstring>
#include <vector>

namespace hs_world_pos {

struct SnapPoint {
    double t = 0.0;
    float  x = 0.0f;
    float  y = 0.0f;
    float  z = 0.0f;
};

struct SmoothStats {
    enum class Outcome : uint8_t { none, eligible, intentional_local_bypass, unclassified_bypass, reset, interpolated };
    Outcome  outcome       = Outcome::none;
    bool     interpolated = false;
    bool     bypassed     = false;
    bool     deJittered   = false;
    bool     leaderLocked = false;
    bool     extrapolated = false;
    bool     playerPred   = false;
    bool     wallVetoed   = false;
    bool     didHardSnap  = false;
    uint32_t jitterUs     = 0u;
    uint32_t lastDSeq     = 0u;
    float    periodMs     = 0.0f;
    float    delayMs      = 0.0f;
    float    playOverMs   = 0.0f;
    float    leadDistWu   = 0.0f;
};

struct PlayerMoveHint {
    uint64_t frameSeq         = 0u;
    float    rawX             = 0.0f;
    float    rawY             = 0.0f;
    float    rawZ             = 0.0f;
    float    wantDirX         = 0.0f;
    float    wantDirZ         = 0.0f;
    float    walkDampStrength = 1.0f;  // [0.0 .. 1.8]: 0=off, 1.0=silky C1 damping
    float    predLeadScale    = 1.0f;  // [0.0 .. 1.5]: 0ms bounded visual lead for Lag Comp OFF
    bool     lagCompOff       = false; // Explicit Lua flag: remote client & locomotor == nil
    bool     isMovingInput    = false; // Live WASD / analog walk input active & not busy
    bool     active           = false;
};

// Unified Main-Thread Snapshot-Timeline World-Position Smoother:
//   - Used identically by AnimRenderCmd (Main-Thread ctor), DynamicShadow, LightMap, and FollowCamera!
//   - Reconstructs uniform virtual server timestamps via a symmetric-bound Phase-Locked Loop (PLL),
//     eliminating 200Hz/60Hz (15/15/20ms) frame-quantization ripples & UDP burst jumps.
//   - Strict same-frame lockstep keyed by monotonic frameSeq (immune to mid-frame clock drift).
//   - Auto-bypasses continuous local Bullet physics (Lag Comp ON) with 0.0ms added latency
//     only after >=5 consecutive single-frame updates (frameSeq delta == 1), with >=3 discrete
//     updates required to exit bypass (immune to 60/75/90/120/144/165/240 FPS jitter!).
class SmoothTimelineTable {
public:
    static constexpr size_t kSlots    = 4096u; // power-of-2 open addressing
    static constexpr uint8_t kMaxSnaps = 32u;
    static constexpr uintptr_t kCamTargetKey = 0xCAFE000000000007ULL;

    struct Track {
        uintptr_t   key                 = 0u;
        const void* lastAnimPtr         = nullptr;
        uint64_t    lastSeenSeq         = 0u;
        uint64_t    lastChangeSeq       = 0u;
        double      lastSeenSec         = 0.0;
        double      lastArrSec          = 0.0;
        double      lastPlaySec         = 0.0;
        double      period              = 1.0 / 30.0;
        double      jitter              = 0.0;
        double      curDelay            = (1.0 / 30.0) * 1.38;
        double      stutterHoldUntil    = 0.0;
        double      stutterMaxGap       = 0.014;
        double      lastStallCatchupSec = 0.0;
        float       lastRawX            = 0.0f;
        float       lastRawY            = 0.0f;
        float       lastRawZ            = 0.0f;
        float       rendX               = 0.0f;
        float       rendY               = 0.0f;
        float       rendZ               = 0.0f;
        float       bypassOffX          = 0.0f;
        float       bypassOffY          = 0.0f;
        float       bypassOffZ          = 0.0f;
        float       avgStep             = 0.0f;
        float       bypassAvgStep       = 0.0f;
        uint32_t    simGen              = 0u;
        uint8_t     fastStreak          = 0u;
        uint8_t     discreteStreak      = 0u;
        uint8_t     stallCatchupStreak  = 0u;
        uint8_t     continuousBypass    = 0u;
        uint8_t     warmupTicks         = 0u;
        uint8_t     settled             = 1u;
        uint8_t     valid               = 0u;
        uint8_t     count               = 0u;
        uint8_t     head                = 0u;
        SnapPoint   snaps[kMaxSnaps]{};

        const SnapPoint& At(uint8_t idx) const noexcept {
            return snaps[(head + idx) & (kMaxSnaps - 1u)];
        }
        const SnapPoint& Front() const noexcept { return At(0u); }
        const SnapPoint& Back()  const noexcept { return At(static_cast<uint8_t>(count - 1u)); }

        void ResetSnaps(double t, float x, float y, float z) noexcept {
            head = 0u;
            count = 1u;
            snaps[0] = { t, x, y, z };
        }

        void PushSnap(double t, float x, float y, float z) noexcept {
            if (count < kMaxSnaps) {
                snaps[(head + count) & (kMaxSnaps - 1u)] = { t, x, y, z };
                ++count;
            } else {
                snaps[head] = { t, x, y, z };
                head = static_cast<uint8_t>((head + 1u) & (kMaxSnaps - 1u));
            }
        }
    };

    struct OutcomeCounters { uint64_t eligible = 0, intentionalLocalBypass = 0, unclassifiedBypass = 0, reset = 0, interpolated = 0; };

    SmoothTimelineTable() : tracks_(kSlots) {}
    const OutcomeCounters& Counters() const noexcept { return counters_; }

    void Clear() noexcept {
        for (auto& t : tracks_) {
            t.valid = 0u;
            t.key   = 0u;
        }
        leaderHint_   = {};
        playerHint_   = {};
        playerMotion_ = {};
    }

    void ResetKey(uintptr_t key) noexcept {
        if (key == 0u) return;
        if (key == kCamTargetKey) {
            leaderHint_   = {};
            playerMotion_ = {};
        }
        const size_t base = HashKey(key);
        for (size_t p = 0; p < 4u; ++p) {
            Track& cand = tracks_[(base + p) & (kSlots - 1u)];
            if (cand.valid == 1u && cand.key == key) {
                cand.valid = 2u; // tombstone: lookups must continue through this slot
                cand.key   = 0u;
                ++counters_.reset;
                return;
            }
        }
    }

    void SetPlayerMoveHint(const PlayerMoveHint& hint) noexcept {
        playerHint_ = hint;
    }

    void ResetPlayerMotion() noexcept {
        leaderHint_   = {};
        playerHint_   = {};
        playerMotion_ = {};
    }

    // Evaluates the unified PLL snapshot timeline for `key` at exact `(frameSeq, nowSec, frameDt)`.
    // Returns true if output differs from raw (or is actively interpolated), false on raw pass-through / static.
    bool Evaluate(uintptr_t key,
                  float rawX, float rawY, float rawZ,
                  uint64_t frameSeq, double nowSec, double frameDt,
                  int curSimHz, uint32_t curSimGen,
                  const void* animPtr, bool optDeJitter,
                  float& outX, float& outY, float& outZ,
                  SmoothStats* outStats = nullptr) noexcept {
        outX = rawX;
        outY = rawY;
        outZ = rawZ;
        if (outStats) *outStats = {};
        if (key == 0u || !std::isfinite(rawX) || !std::isfinite(rawY) || !std::isfinite(rawZ)) {
            if (outStats) outStats->outcome = SmoothStats::Outcome::unclassified_bypass;
            ++counters_.unclassifiedBypass;
            return false;
        }
        if (outStats) outStats->outcome = SmoothStats::Outcome::eligible;
        ++counters_.eligible;

        const size_t baseSlot = HashKey(key);
        Track* trPtr = nullptr;
        Track* firstTombstone = nullptr;
        Track* lruPtr = &tracks_[baseSlot];
        for (size_t p = 0; p < 4u; ++p) {
            Track& cand = tracks_[(baseSlot + p) & (kSlots - 1u)];
            if (cand.valid == 1u && cand.key == key) { trPtr = &cand; break; }
            if (cand.valid == 0u) { trPtr = firstTombstone ? firstTombstone : &cand; break; }
            if (cand.valid == 2u) { if (!firstTombstone) firstTombstone = &cand; continue; }
            if (cand.lastSeenSec < lruPtr->lastSeenSec) lruPtr = &cand;
        }
        if (!trPtr) trPtr = firstTombstone ? firstTombstone : lruPtr;
        Track& tr = *trPtr;

        // Same-frame multi-pass lockstep guard (exact frameSeq match — zero mid-frame drift!)
        if (tr.valid && tr.key == key && frameSeq != 0u && tr.lastSeenSeq == frameSeq) {
            outX = tr.rendX;
            outY = tr.rendY;
            outZ = tr.rendZ;
            if (outStats && tr.continuousBypass != 0u) outStats->bypassed = true;
            const bool hasOffset = (!tr.settled ||
                                    tr.rendX != tr.lastRawX ||
                                    tr.rendY != tr.lastRawY ||
                                    tr.rendZ != tr.lastRawZ);
            if (hasOffset) {
                if (outStats) { outStats->interpolated = (tr.continuousBypass == 0u || key == kCamTargetKey); outStats->outcome = SmoothStats::Outcome::interpolated; }
                return true;
            }
            return false;
        }

        const double prevSeenSec = tr.lastSeenSec;
        const double unseenSec   = (tr.valid && tr.key == key) ? (nowSec - prevSeenSec) : 999.0;
        tr.lastSeenSeq = frameSeq;
        tr.lastSeenSec = nowSec;

        const double nomPeriod = (curSimHz == 60) ? (1.0 / 60.0) : (1.0 / 30.0);
        const double dt = std::clamp((frameDt > 0.0 && frameDt <= 0.10) ? frameDt : 0.005, 0.0005, 0.050);
        const bool isLeader = (key == kCamTargetKey);

        // Explicit Local-Player Controller for Lag Comp OFF only:
        //   - Lag Comp OFF: Constant-velocity stall-bridged chord anchor + 0ms wall-vetoed micro-lead
        //     + monotonic C1 critically-damped character spring -> 0 stutter, silky weight.
        //   - Lag Comp ON / Singleplayer / Local Host: runs the full 240Hz PLL snapshot-timeline FIRST
        //     (so 30Hz/60Hz sim ticks stay 100% constant-velocity silky, and continuous 240Hz physics
        //     auto-bypasses at 0ms!), then applies optional C1 walkDamp on top!
        if (isLeader && playerHint_.active && playerHint_.lagCompOff &&
            frameSeq != 0u && playerHint_.frameSeq == frameSeq) {
            const bool active = EvaluateExplicitPlayerMotion(
                rawX, rawY, rawZ, frameSeq, nowSec, dt, curSimGen,
                tr, outX, outY, outZ, outStats);
            return active;
        }

        const bool applyPostPllWalkDamp = (isLeader && playerHint_.active && !playerHint_.lagCompOff &&
                                           frameSeq != 0u && playerHint_.frameSeq == frameSeq);
        auto finishLeaderOutput = [&](bool pllChanged, bool hardSnapped) noexcept -> bool {
            if (!applyPostPllWalkDamp) {
                return pllChanged;
            }
            return ApplyLeaderPostPllWalkDamp(
                rawX, rawY, rawZ, outX, outY, outZ, hardSnapped,
                frameSeq, nowSec, dt, curSimGen, tr, outStats);
        };

        // Exact 0.00px lockstep for Player Sprite, DynamicShadow & DynamicLight against explicit player motion:
        if (!isLeader && leaderHint_.active && leaderHint_.useExactOut &&
            leaderHint_.frameSeq == frameSeq && frameSeq != 0u) {
            const float ldx = rawX - leaderHint_.rawX;
            const float ldy = rawY - leaderHint_.rawY;
            const float ldz = rawZ - leaderHint_.rawZ;
            if ((ldx * ldx + ldy * ldy + ldz * ldz) < 1e-4f) {
                tr.key      = key;
                tr.valid    = 1u;
                tr.lastRawX = rawX;
                tr.lastRawY = rawY;
                tr.lastRawZ = rawZ;
                tr.rendX    = leaderHint_.outX;
                tr.rendY    = leaderHint_.outY;
                tr.rendZ    = leaderHint_.outZ;
                tr.continuousBypass = leaderHint_.continuousBypass ? 1u : 0u;
                const float diffSq = (tr.rendX - rawX) * (tr.rendX - rawX) +
                                     (tr.rendY - rawY) * (tr.rendY - rawY) +
                                     (tr.rendZ - rawZ) * (tr.rendZ - rawZ);
                const bool changed = (diffSq > 1e-10f);
                tr.settled = changed ? 0u : 1u;
                outX = tr.rendX;
                outY = tr.rendY;
                outZ = tr.rendZ;
                if (outStats) {
                    outStats->interpolated = changed;
                    outStats->leaderLocked = true;
                    outStats->bypassed     = !changed && leaderHint_.continuousBypass;
                    outStats->playerPred   = leaderHint_.lagCompOff;
                }
                return changed;
            }
        }

        auto publishLeaderBypass = [&](float offX, float offY, float offZ) noexcept {
            if (!isLeader || frameSeq == 0u) return;
            leaderHint_.frameSeq         = frameSeq;
            leaderHint_.rawX             = rawX;
            leaderHint_.rawY             = rawY;
            leaderHint_.rawZ             = rawZ;
            leaderHint_.outX             = rawX + offX;
            leaderHint_.outY             = rawY + offY;
            leaderHint_.outZ             = rawZ + offZ;
            leaderHint_.period           = tr.period;
            leaderHint_.curDelay         = 0.0;
            leaderHint_.lastPlaySec      = nowSec;
            leaderHint_.stutterHoldUntil = 0.0;
            leaderHint_.stutterMaxGap    = tr.stutterMaxGap;
            leaderHint_.bypassOffX       = offX;
            leaderHint_.bypassOffY       = offY;
            leaderHint_.bypassOffZ       = offZ;
            leaderHint_.continuousBypass = true;
            leaderHint_.useExactOut      = false;
            leaderHint_.lagCompOff       = false;
            leaderHint_.active           = true;
        };

        auto snapToRaw = [&]() {
            tr.key         = key;
            tr.lastAnimPtr = animPtr;
            tr.lastRawX    = tr.rendX = rawX;
            tr.lastRawY    = tr.rendY = rawY;
            tr.lastRawZ    = tr.rendZ = rawZ;
            tr.bypassOffX  = tr.bypassOffY = tr.bypassOffZ = 0.0f;
            tr.lastArrSec  = nowSec;
            tr.lastPlaySec = nowSec - tr.curDelay;
            tr.jitter      = 0.0;
            tr.avgStep     = 0.0f;
            tr.settled     = 1u;
            tr.valid       = 1u;
            tr.ResetSnaps(nowSec, rawX, rawY, rawZ);
        };

        if (tr.valid != 1u || tr.key != key || unseenSec > 0.16 || unseenSec < -0.05) {
            tr.period              = nomPeriod;
            tr.curDelay            = nomPeriod * 1.38;
            tr.stutterHoldUntil    = 0.0;
            tr.stutterMaxGap       = 0.014;
            tr.lastStallCatchupSec = 0.0;
            tr.simGen              = curSimGen;
            tr.lastChangeSeq       = 0u;
            tr.fastStreak          = 0u;
            tr.discreteStreak      = 0u;
            tr.stallCatchupStreak  = 0u;
            tr.continuousBypass    = 0u;
            tr.warmupTicks         = 0u;
            tr.bypassAvgStep       = 0.0f;
            snapToRaw();
            if (outStats) outStats->outcome = SmoothStats::Outcome::reset;
            ++counters_.reset;
            return finishLeaderOutput(false, true);
        }

        if (tr.simGen != curSimGen) {
            tr.period              = nomPeriod;
            tr.curDelay            = nomPeriod * 1.38;
            tr.stutterHoldUntil    = 0.0;
            tr.stutterMaxGap       = 0.014;
            tr.lastStallCatchupSec = 0.0;
            tr.simGen              = curSimGen;
            tr.lastChangeSeq       = frameSeq;
            tr.fastStreak          = 0u;
            tr.discreteStreak      = 0u;
            tr.stallCatchupStreak  = 0u;
            tr.continuousBypass    = 0u;
            tr.warmupTicks         = 0u;
            tr.bypassAvgStep       = 0.0f;
            tr.bypassOffX = tr.bypassOffY = tr.bypassOffZ = 0.0f;
            tr.avgStep = 0.0f;
            tr.jitter = 0.0;
            tr.lastRawX = tr.rendX = rawX;
            tr.lastRawY = tr.rendY = rawY;
            tr.lastRawZ = tr.rendZ = rawZ;
            tr.lastArrSec = nowSec;
            tr.lastPlaySec = nowSec;
            tr.settled = 1u;
            tr.ResetSnaps(nowSec, rawX, rawY, rawZ);
            if (isLeader) { leaderHint_ = {}; playerMotion_ = {}; }
            if (outStats) outStats->outcome = SmoothStats::Outcome::reset;
            ++counters_.reset;
            return false;
        }

        const bool animChanged = (animPtr != nullptr && tr.lastAnimPtr != nullptr && animPtr != tr.lastAnimPtr);
        if (animPtr != nullptr) {
            tr.lastAnimPtr = animPtr;
        }

        const bool rawChanged = (rawX != tr.lastRawX || rawY != tr.lastRawY || rawZ != tr.lastRawZ);
        if (!rawChanged && tr.settled) {
            if (isLeader && tr.continuousBypass != 0u) {
                publishLeaderBypass(0.0f, 0.0f, 0.0f);
            }
            if (!isLeader && leaderHint_.active && leaderHint_.frameSeq == frameSeq && frameSeq != 0u &&
                !leaderHint_.continuousBypass) {
                const float ldx = rawX - leaderHint_.rawX;
                const float ldy = rawY - leaderHint_.rawY;
                const float ldz = rawZ - leaderHint_.rawZ;
                if ((ldx * ldx + ldy * ldy + ldz * ldz) < 1e-4f) {
                    goto eval_timeline;
                }
            }
            if (outStats && tr.continuousBypass != 0u) outStats->bypassed = true;
            return finishLeaderOutput(false, false); // Ultra-fast O(1) static entity path
        }

        if (rawChanged) {
            const float dx = rawX - tr.lastRawX;
            const float dy = rawY - tr.lastRawY;
            const float dz = rawZ - tr.lastRawZ;
            const float distSq = dx * dx + dy * dy + dz * dz;
            const double prevArrSec = tr.lastArrSec;
            const double elapsed = nowSec - prevArrSec;
            tr.lastArrSec = nowSec;

            const uint64_t dSeq = (frameSeq > tr.lastChangeSeq && tr.lastChangeSeq != 0u)
                ? (frameSeq - tr.lastChangeSeq)
                : 999u;
            tr.lastChangeSeq = frameSeq;

            // Teleport / discrete-hop guards (wormhole, Lazy Explorer, lunarthrall vine hops, blink/emerge)
            const bool stationaryTeleport = ((tr.settled != 0u || elapsed >= 0.095) && distSq > 1.8225f);
            const bool animSwitchTeleport = (animChanged && distSq > 1.0f);
            if (!std::isfinite(distSq) || distSq > 25.0f || distSq < 1e-10f ||
                stationaryTeleport || animSwitchTeleport) {
                tr.fastStreak = 0u;
                tr.discreteStreak = 0u;
                tr.stallCatchupStreak = 0u;
                tr.lastStallCatchupSec = 0.0;
                if (isLeader && tr.continuousBypass != 0u) {
                    publishLeaderBypass(0.0f, 0.0f, 0.0f);
                }
                if (outStats && tr.continuousBypass != 0u) {
                    outStats->bypassed = true;
                }
                snapToRaw();
                if (outStats) outStats->outcome = SmoothStats::Outcome::reset;
                ++counters_.reset;
                return finishLeaderOutput(false, true);
            }

            const float stepDist = std::sqrt(distSq);
            if (dSeq == 1u) {
                tr.bypassAvgStep = (tr.bypassAvgStep <= 1e-4f)
                    ? stepDist
                    : (tr.bypassAvgStep * 0.85f + stepDist * 0.15f);
                if (tr.stallCatchupStreak > 0u && (nowSec - tr.lastStallCatchupSec) > 0.25) {
                    tr.stallCatchupStreak = 0u;
                }
            }

            // Detect DST's native C++ network-interp stall+catchup stutter (Movement Prediction OFF):
            // 6-10 frames of dSeq==1 (~45mm/frame), then 1-4 frozen frames (0mm), then 1 catch-up jump (2x-5x step).
            // Require >=2 catch-up bursts within 0.22s before kicking an active continuousBypass (Lag Comp ON)
            // entity into stutter de-jitter mode so a single GPU/GC micro-hitch NEVER causes 3s rubber-banding!
            const bool isStallCatchup = (dSeq >= 2u && elapsed >= 0.007 && elapsed <= 0.045 &&
                                         tr.bypassAvgStep > 1e-3f && stepDist >= tr.bypassAvgStep * 1.55f);
            if (isStallCatchup) {
                if (tr.continuousBypass != 0u) {
                    if (tr.lastStallCatchupSec > 0.0 && (nowSec - tr.lastStallCatchupSec) <= 0.22) {
                        if (tr.stallCatchupStreak < 8u) ++tr.stallCatchupStreak;
                    } else {
                        tr.stallCatchupStreak = 1u;
                    }
                    tr.lastStallCatchupSec = nowSec;
                    if (tr.stallCatchupStreak >= 2u) {
                        tr.stutterHoldUntil = nowSec + 3.0;
                        if (elapsed <= 0.028) {
                            tr.stutterMaxGap = std::clamp(std::max(tr.stutterMaxGap * 0.96, elapsed), 0.012, 0.018);
                        }
                        tr.continuousBypass = 0u;
                        tr.fastStreak = 0u;
                        tr.discreteStreak = 0u;
                        tr.stallCatchupStreak = 0u;
                        tr.bypassOffX = tr.bypassOffY = tr.bypassOffZ = 0.0f;
                        const double t0 = (prevArrSec > 0.0 && (nowSec - prevArrSec) <= 0.15) ? prevArrSec : (nowSec - elapsed);
                        tr.ResetSnaps(t0, tr.lastRawX, tr.lastRawY, tr.lastRawZ);
                        tr.PushSnap(nowSec, rawX, rawY, rawZ);
                        tr.curDelay = std::clamp(elapsed * 0.5, 0.006, 0.020);
                        tr.lastPlaySec = nowSec - tr.curDelay;
                        tr.lastRawX = rawX;
                        tr.lastRawY = rawY;
                        tr.lastRawZ = rawZ;
                        tr.settled = 0u;
                        goto eval_timeline;
                    }
                } else {
                    tr.stutterHoldUntil = nowSec + 3.0;
                    if (elapsed <= 0.028) {
                        tr.stutterMaxGap = std::clamp(std::max(tr.stutterMaxGap * 0.96, elapsed), 0.012, 0.018);
                    }
                }
            }

            const bool inStutterMode = (nowSec < tr.stutterHoldUntil);

            // Continuous local physics detection (Lag Comp ON):
            // Refresh-rate-invariant frame-step ratio check with hysteresis exit.
            // Locked out while inStutterMode so DST's stall+catchup interpolator never re-enters bypass!
            if (dSeq == 1u && !inStutterMode) {
                if (tr.fastStreak < 16u) ++tr.fastStreak;
                tr.discreteStreak = 0u;
                if (tr.continuousBypass == 0u && tr.fastStreak >= 5u) {
                    tr.continuousBypass = 1u;
                    if (!tr.settled) {
                        const float ox = tr.rendX - rawX;
                        const float oy = tr.rendY - rawY;
                        const float oz = tr.rendZ - rawZ;
                        if ((ox * ox + oy * oy + oz * oz) <= 4.0f) {
                            tr.bypassOffX = ox;
                            tr.bypassOffY = oy;
                            tr.bypassOffZ = oz;
                        } else {
                            tr.bypassOffX = tr.bypassOffY = tr.bypassOffZ = 0.0f;
                        }
                    } else {
                        tr.bypassOffX = tr.bypassOffY = tr.bypassOffZ = 0.0f;
                    }
                }
            } else if (dSeq != 1u) {
                tr.fastStreak = 0u;
                if (tr.continuousBypass != 0u) {
                    if (elapsed >= 0.011 && elapsed <= 0.16) {
                        if (tr.discreteStreak < 16u) ++tr.discreteStreak;
                    }
                    if (tr.discreteStreak >= 3u) {
                        // Exiting continuous bypass back to discrete PLL interpolation cleanly
                        tr.continuousBypass = 0u;
                        tr.discreteStreak = 0u;
                        tr.bypassOffX = tr.bypassOffY = tr.bypassOffZ = 0.0f;
                        tr.period = nomPeriod;
                        tr.curDelay = nomPeriod * 1.38;
                        tr.warmupTicks = 0u;
                        tr.settled = 1u;
                    }
                }
            }

            if (tr.continuousBypass != 0u) {
                tr.lastRawX = rawX;
                tr.lastRawY = rawY;
                tr.lastRawZ = rawZ;
            } else if (inStutterMode) {
                // Real-time ring-buffer de-stutter mode: record exact wall-clock arrival timestamps
                // so the chord across any 1-4 frame freeze (e.g. 231mm / 20.8ms) replays at exact constant velocity!
                if (tr.settled || tr.count == 0u) {
                    const double tPrev = nowSec - std::clamp(elapsed, dt, 0.045);
                    tr.ResetSnaps(tPrev, tr.lastRawX, tr.lastRawY, tr.lastRawZ);
                    tr.PushSnap(nowSec, rawX, rawY, rawZ);
                    tr.curDelay = std::clamp(tr.curDelay, 0.012, 0.035);
                    tr.lastPlaySec = tPrev;
                } else {
                    const double lastT = tr.Back().t;
                    const double tSnap = (nowSec > lastT + 0.0005) ? nowSec : (lastT + 0.0005);
                    tr.PushSnap(tSnap, rawX, rawY, rawZ);
                }
                tr.lastRawX = rawX;
                tr.lastRawY = rawY;
                tr.lastRawZ = rawZ;
                tr.settled  = 0u;
            } else {
                int coalescedK = 1;
                if (!tr.settled && tr.avgStep > 1e-3f &&
                    stepDist > tr.avgStep * 1.65f && stepDist < tr.avgStep * 3.60f &&
                    elapsed >= tr.period * 1.30) {
                    coalescedK = std::clamp(static_cast<int>(std::lround(stepDist / tr.avgStep)), 2, 3);
                } else {
                    tr.avgStep = (tr.avgStep <= 1e-3f) ? stepDist : (tr.avgStep * 0.85f + stepDist * 0.15f);
                }

                // Symmetric bounds [4ms .. 95ms] so sub-15ms updates never bias period above arrival rate!
                const double normElapsed = elapsed / static_cast<double>(coalescedK);
                if (normElapsed >= 0.003 && normElapsed <= 0.120) {
                    const bool inWarmup = (tr.warmupTicks < 6u);
                    if (inWarmup) {
                        ++tr.warmupTicks;
                        tr.period = std::clamp(tr.period * 0.50 + normElapsed * 0.50, 0.004, 0.095);
                        if (tr.warmupTicks >= 2u) {
                            const double dev = std::min(std::fabs(normElapsed - tr.period), 0.050);
                            tr.jitter = tr.jitter * 0.80 + dev * 0.20;
                        }
                    } else {
                        const double dev = std::min(std::fabs(normElapsed - tr.period), 0.050);
                        tr.jitter = tr.jitter * 0.88 + dev * 0.12;
                        tr.period = std::clamp(tr.period * 0.92 + normElapsed * 0.08, 0.004, 0.095);
                    }
                }

                if (tr.settled || tr.count == 0u) {
                    // Smooth immediate start from rest: anchor synthetic depart sample 1 tick back
                    const double tPrev = nowSec - tr.period * static_cast<double>(coalescedK);
                    tr.ResetSnaps(tPrev, tr.lastRawX, tr.lastRawY, tr.lastRawZ);
                    tr.PushSnap(nowSec, rawX, rawY, rawZ);
                    tr.lastPlaySec = tPrev;
                } else {
                    const double lastT = tr.Back().t;
                    const double tPred = lastT + tr.period * static_cast<double>(coalescedK);
                    const double err   = nowSec - tPred;
                    double tSnap = nowSec;
                    if (std::fabs(err) <= tr.period * 1.40) {
                        // Normal cadence / 200Hz quantization / UDP jitter -> gentle 5% PLL pull!
                        tSnap = tPred + 0.05 * err;
                    } else if (err > tr.period * 1.40 && err <= tr.period * 4.0) {
                        // Brief packet gap (1..4 dropped ticks) -> preserve phase cleanly
                        const int k = std::max(coalescedK, static_cast<int>(std::lround((nowSec - lastT) / tr.period)));
                        tSnap = lastT + static_cast<double>(k) * tr.period +
                                0.08 * ((nowSec - lastT) - static_cast<double>(k) * tr.period);
                    } else {
                        tSnap = nowSec;
                    }
                    // Prevent PLL timestamp runaway into the future when updates arrive faster than tr.period
                    const double maxFutureT = nowSec + tr.period * 0.65;
                    if (tSnap > maxFutureT) {
                        tSnap = maxFutureT;
                    }
                    if (tSnap <= lastT + 0.001) {
                        tSnap = lastT + 0.001;
                    }
                    tr.PushSnap(tSnap, rawX, rawY, rawZ);
                }

                tr.lastRawX = rawX;
                tr.lastRawY = rawY;
                tr.lastRawZ = rawZ;
                tr.settled  = 0u;
            }
        }

    eval_timeline:

        // Bidirectional Camera-Player 0.00px lockstep BEFORE continuousBypass early-return:
        // guarantees FollowCamera (kCamTargetKey) and Player sprite/shadow NEVER diverge into
        // mismatched bypass (0ms) vs stutter/PLL (25ms) modes on a single hitch or mode switch!
        bool didBypassLeaderLock = false;
        if (!isLeader && leaderHint_.active && leaderHint_.frameSeq == frameSeq && frameSeq != 0u) {
            const float ldx = rawX - leaderHint_.rawX;
            const float ldy = rawY - leaderHint_.rawY;
            const float ldz = rawZ - leaderHint_.rawZ;
            if ((ldx * ldx + ldy * ldy + ldz * ldz) < 1e-4f) {
                if (leaderHint_.continuousBypass) {
                    tr.continuousBypass   = 1u;
                    tr.stutterHoldUntil   = 0.0;
                    tr.stallCatchupStreak = 0u;
                    tr.discreteStreak     = 0u;
                    tr.bypassOffX         = leaderHint_.bypassOffX;
                    tr.bypassOffY         = leaderHint_.bypassOffY;
                    tr.bypassOffZ         = leaderHint_.bypassOffZ;
                    tr.lastRawX           = rawX;
                    tr.lastRawY           = rawY;
                    tr.lastRawZ           = rawZ;
                    didBypassLeaderLock   = true;
                } else if (tr.continuousBypass != 0u || tr.settled != 0u || tr.count < 2u) {
                    tr.continuousBypass   = 0u;
                    tr.fastStreak         = 0u;
                    tr.discreteStreak     = 0u;
                    tr.stallCatchupStreak = 0u;
                    tr.bypassOffX = tr.bypassOffY = tr.bypassOffZ = 0.0f;
                    tr.period             = leaderHint_.period;
                    tr.curDelay           = leaderHint_.curDelay;
                    tr.stutterHoldUntil   = leaderHint_.stutterHoldUntil;
                    tr.stutterMaxGap      = leaderHint_.stutterMaxGap;
                    tr.lastPlaySec        = leaderHint_.lastPlaySec;
                    if (tr.count < 2u || tr.settled != 0u) {
                        const double t0 = std::min(leaderHint_.lastPlaySec, nowSec - 0.001);
                        tr.ResetSnaps(t0, tr.lastRawX, tr.lastRawY, tr.lastRawZ);
                        tr.PushSnap(nowSec, rawX, rawY, rawZ);
                        tr.settled = 0u;
                    }
                }
            }
        }

        if (tr.continuousBypass != 0u) {
            if (outStats) {
                outStats->bypassed = true;
                outStats->outcome = SmoothStats::Outcome::unclassified_bypass;
                outStats->leaderLocked = didBypassLeaderLock;
            }
            ++counters_.unclassifiedBypass;
            const float offSq = tr.bypassOffX * tr.bypassOffX +
                                tr.bypassOffY * tr.bypassOffY +
                                tr.bypassOffZ * tr.bypassOffZ;
            if (offSq > 1e-10f) {
                if (!didBypassLeaderLock) {
                    const float decay = static_cast<float>(std::exp(-dt * 95.0));
                    tr.bypassOffX *= decay;
                    tr.bypassOffY *= decay;
                    tr.bypassOffZ *= decay;
                }
                const float remSq = tr.bypassOffX * tr.bypassOffX +
                                    tr.bypassOffY * tr.bypassOffY +
                                    tr.bypassOffZ * tr.bypassOffZ;
                if (remSq <= 1e-10f) {
                    if (isLeader) publishLeaderBypass(0.0f, 0.0f, 0.0f);
                    snapToRaw();
                    return finishLeaderOutput(false, false);
                }
                if (isLeader) publishLeaderBypass(tr.bypassOffX, tr.bypassOffY, tr.bypassOffZ);
                tr.rendX = rawX + tr.bypassOffX;
                tr.rendY = rawY + tr.bypassOffY;
                tr.rendZ = rawZ + tr.bypassOffZ;
                tr.settled = 0u;
                outX = tr.rendX;
                outY = tr.rendY;
                outZ = tr.rendZ;
                return finishLeaderOutput(true, false);
            }
            if (isLeader) publishLeaderBypass(0.0f, 0.0f, 0.0f);
            snapToRaw();
            return finishLeaderOutput(false, false);
        }

        if (tr.settled || tr.count == 0u) {
            return finishLeaderOutput(false, false);
        }

        // Smoothly slewed interpolation delay:
        //   - Stutter de-jitter mode (Lag Comp OFF): targetDelay = stutterMaxGap + 8.33ms (~22-26ms)
        //   - Classic discrete tick mode: 1.38x tick + online jitter cushion + half-frame quant margin
        const bool activeStutter = (nowSec < tr.stutterHoldUntil);
        static constexpr double kStutterKernelR = 0.008333; // +/-8.33ms (16.67ms full Hann window, low latency)
        double targetDelay = 0.023;
        if (activeStutter) {
            targetDelay = std::clamp(tr.stutterMaxGap + kStutterKernelR + 0.001 + dt * 0.5, 0.020, 0.028);
        } else {
            double jitPad = 0.0;
            if (optDeJitter && tr.jitter > 0.0008) {
                jitPad = std::min((tr.jitter - 0.0008) * 2.6, tr.period * 1.15);
                if (outStats) {
                    outStats->deJittered = true;
                    outStats->jitterUs   = static_cast<uint32_t>(tr.jitter * 1000000.0);
                }
            }
            targetDelay = std::clamp(tr.period * 1.38 + jitPad + dt * 0.5, std::max(0.006, dt * 1.15), 0.170);
        }
        const double maxSlew = dt * (activeStutter ? 0.25 : ((tr.warmupTicks < 6u) ? 0.35 : 0.08));
        tr.curDelay += std::clamp(targetDelay - tr.curDelay, -maxSlew, maxSlew);

        // Camera-Player same-frame phase lockstep (prevents 1-tick camera/player oscillation when Lag Comp is OFF)
        bool didLeaderLock = false;
        if (!isLeader && leaderHint_.active && leaderHint_.frameSeq == frameSeq && frameSeq != 0u) {
            const float ldx = rawX - leaderHint_.rawX;
            const float ldy = rawY - leaderHint_.rawY;
            const float ldz = rawZ - leaderHint_.rawZ;
            if ((ldx * ldx + ldy * ldy + ldz * ldz) < 1e-4f) {
                tr.period   = leaderHint_.period;
                tr.curDelay = leaderHint_.curDelay;
                if (leaderHint_.stutterHoldUntil > tr.stutterHoldUntil) {
                    tr.stutterHoldUntil = leaderHint_.stutterHoldUntil;
                    tr.stutterMaxGap    = leaderHint_.stutterMaxGap;
                }
                didLeaderLock = true;
            }
        }

        // Strictly monotonic virtual playback clock (immune to backward steps)
        const double desiredPlay = nowSec - tr.curDelay;
        double playT = tr.lastPlaySec + dt;
        const double playErr = desiredPlay - playT;
        const double snapThresh = activeStutter ? 0.080 : (tr.period * 2.5);
        if (std::fabs(playErr) > snapThresh) {
            playT = desiredPlay;
        } else {
            playT += playErr * (activeStutter ? 0.08 : 0.05);
        }
        if (!isLeader && leaderHint_.active && leaderHint_.frameSeq == frameSeq && frameSeq != 0u) {
            const float ldx = rawX - leaderHint_.rawX;
            const float ldy = rawY - leaderHint_.rawY;
            const float ldz = rawZ - leaderHint_.rawZ;
            if ((ldx * ldx + ldy * ldy + ldz * ldz) < 1e-4f &&
                std::fabs(leaderHint_.lastPlaySec - playT) <= std::max(tr.period * 1.5, 0.050)) {
                playT = leaderHint_.lastPlaySec;
            }
        }
        if (playT < tr.lastPlaySec) {
            playT = tr.lastPlaySec;
        }
        tr.lastPlaySec = playT;

        if (isLeader) {
            leaderHint_.frameSeq         = frameSeq;
            leaderHint_.rawX             = rawX;
            leaderHint_.rawY             = rawY;
            leaderHint_.rawZ             = rawZ;
            leaderHint_.outX             = tr.rendX;
            leaderHint_.outY             = tr.rendY;
            leaderHint_.outZ             = tr.rendZ;
            leaderHint_.period           = tr.period;
            leaderHint_.curDelay         = tr.curDelay;
            leaderHint_.lastPlaySec      = playT;
            leaderHint_.stutterHoldUntil = tr.stutterHoldUntil;
            leaderHint_.stutterMaxGap    = tr.stutterMaxGap;
            leaderHint_.bypassOffX       = 0.0f;
            leaderHint_.bypassOffY       = 0.0f;
            leaderHint_.bypassOffZ       = 0.0f;
            leaderHint_.continuousBypass = false;
            leaderHint_.useExactOut      = false;
            leaderHint_.lagCompOff       = false;
            leaderHint_.active           = true;
        }

        const SnapPoint& front = tr.Front();
        const SnapPoint& back  = tr.Back();
        if (playT <= front.t) {
            tr.rendX = front.x;
            tr.rendY = front.y;
            tr.rendZ = front.z;
        } else if (playT >= back.t) {
            const double settleGap = activeStutter ? std::max(tr.curDelay + 0.015, 0.045) : (tr.period * 1.8);
            if ((nowSec - tr.lastArrSec) > settleGap) {
                tr.rendX = back.x;
                tr.rendY = back.y;
                tr.rendZ = back.z;
                tr.settled = 1u;
                outX = tr.rendX;
                outY = tr.rendY;
                outZ = tr.rendZ;
                return finishLeaderOutput(false, false); // Exact resting coordinate reached -> zero drift!
            }
            // Bounded exponentially-damped velocity hold: eliminates hard-freeze stutter when a
            // discrete server snapshot arrives 5-25ms late (Movement Prediction OFF), with zero overshoot.
            if (tr.count >= 2u) {
                const SnapPoint& sPrev = tr.At(static_cast<uint8_t>(tr.count - 2u));
                const double span = back.t - sPrev.t;
                const double over = playT - back.t;
                if (span >= 0.005 && span <= 0.120 && over > 0.0) {
                    const double maxExtrap = std::min(over, tr.period * 0.70);
                    const double dampT = maxExtrap * std::exp(-maxExtrap / std::max(tr.period * 1.15, 0.010));
                    const float ratio = static_cast<float>(std::clamp(dampT / span, 0.0, 0.65));
                    tr.rendX = back.x + (back.x - sPrev.x) * ratio;
                    tr.rendY = back.y + (back.y - sPrev.y) * ratio;
                    tr.rendZ = back.z + (back.z - sPrev.z) * ratio;
                } else {
                    tr.rendX = back.x;
                    tr.rendY = back.y;
                    tr.rendZ = back.z;
                }
            } else {
                tr.rendX = back.x;
                tr.rendY = back.y;
                tr.rendZ = back.z;
            }
        } else {
            auto sampleAt = [&](double qT, float& sxOut, float& syOut, float& szOut) noexcept {
                if (qT <= front.t) {
                    sxOut = front.x; syOut = front.y; szOut = front.z;
                    return;
                }
                if (qT >= back.t) {
                    sxOut = back.x; syOut = back.y; szOut = back.z;
                    return;
                }
                for (uint8_t i = 0u; i + 1u < tr.count; ++i) {
                    const SnapPoint& s0 = tr.At(i);
                    const SnapPoint& s1 = tr.At(static_cast<uint8_t>(i + 1u));
                    if (qT >= s0.t && qT <= s1.t) {
                        const double span = s1.t - s0.t;
                        const float u = (span > 1e-6)
                            ? static_cast<float>(std::clamp((qT - s0.t) / span, 0.0, 1.0))
                            : 1.0f;
                        sxOut = s0.x + (s1.x - s0.x) * u;
                        syOut = s0.y + (s1.y - s0.y) * u;
                        szOut = s0.z + (s1.z - s0.z) * u;
                        return;
                    }
                }
                sxOut = back.x; syOut = back.y; szOut = back.z;
            };

            if (activeStutter && tr.count >= 3u) {
                // Symmetric 9-tap Hann low-pass kernel (+/-16.67ms = 33.33ms = 1 server tick):
                // Zero-bias on constant velocity, eliminates BOTH DST's +/-25% per-frame interp ripple
                // AND micro-stall/catch-up bursts (e.g. 9,0,0,143 or 0,0,0,0,231).
                const double effR = std::min(kStutterKernelR, std::min(playT - front.t, back.t - playT));
                if (effR >= 0.002) {
                    static constexpr float kW[9] = { 1.0f, 3.0f, 6.0f, 8.0f, 9.0f, 8.0f, 6.0f, 3.0f, 1.0f };
                    static constexpr float kInvSum = 1.0f / 45.0f;
                    const double stepT = effR * 0.25;
                    float ax = 0.0f, ay = 0.0f, az = 0.0f;
                    for (int k = -4; k <= 4; ++k) {
                        float tx = 0.0f, ty = 0.0f, tz = 0.0f;
                        sampleAt(playT + static_cast<double>(k) * stepT, tx, ty, tz);
                        const float w = kW[k + 4];
                        ax += tx * w;
                        ay += ty * w;
                        az += tz * w;
                    }
                    tr.rendX = ax * kInvSum;
                    tr.rendY = ay * kInvSum;
                    tr.rendZ = az * kInvSum;
                } else {
                    sampleAt(playT, tr.rendX, tr.rendY, tr.rendZ);
                }
            } else {
                sampleAt(playT, tr.rendX, tr.rendY, tr.rendZ);
            }
        }

        outX = tr.rendX;
        outY = tr.rendY;
        outZ = tr.rendZ;
        if (outStats) {
            outStats->interpolated = true;
            outStats->outcome = SmoothStats::Outcome::interpolated;
            outStats->leaderLocked = didLeaderLock;
            outStats->extrapolated = (playT > back.t);
            outStats->periodMs     = static_cast<float>(tr.period * 1000.0);
            outStats->delayMs      = static_cast<float>(tr.curDelay * 1000.0);
            outStats->playOverMs   = static_cast<float>((playT - back.t) * 1000.0);
            outStats->lastDSeq     = static_cast<uint32_t>(frameSeq > tr.lastChangeSeq ? (frameSeq - tr.lastChangeSeq) : 0u);
        }
        ++counters_.interpolated;
        return finishLeaderOutput(true, false);
    }

private:
    // Optional post-PLL C1 walk damping for Lag Comp ON / Singleplayer / Local Host:
    // Applies damping ON TOP OF already-240Hz-smooth PLL/continuous output (NEVER chasing a raw
    // 30Hz staircase!) and publishes bit-exact output to leaderHint_ for 0.00px 4-channel lockstep.
    bool ApplyLeaderPostPllWalkDamp(float rawX, float rawY, float rawZ,
                                    float& outX, float& outY, float& outZ,
                                    bool hardSnapped, uint64_t frameSeq,
                                    double nowSec, double dt, uint32_t curSimGen,
                                    Track& tr, SmoothStats* outStats) noexcept {
        PlayerMotionState& pm = playerMotion_;
        const PlayerMoveHint& h = playerHint_;
        const float walkDamp = std::clamp(h.walkDampStrength, 0.0f, 1.80f);

        auto publishExact = [&](float sx, float sy, float sz, bool isBypass) noexcept {
            tr.rendX = sx;
            tr.rendY = sy;
            tr.rendZ = sz;
            leaderHint_.frameSeq         = frameSeq;
            leaderHint_.rawX             = rawX;
            leaderHint_.rawY             = rawY;
            leaderHint_.rawZ             = rawZ;
            leaderHint_.outX             = sx;
            leaderHint_.outY             = sy;
            leaderHint_.outZ             = sz;
            leaderHint_.continuousBypass = isBypass;
            leaderHint_.useExactOut      = true;
            leaderHint_.lagCompOff       = false;
            leaderHint_.active           = true;
            outX = sx;
            outY = sy;
            outZ = sz;
        };

        if (walkDamp <= 0.01f) {
            pm.valid = false;
            pm.lastLagCompOff = false;
            pm.leadX = pm.leadVx = pm.leadZ = pm.leadVz = 0.0f;
            const float dsq = (outX - rawX) * (outX - rawX) +
                              (outY - rawY) * (outY - rawY) +
                              (outZ - rawZ) * (outZ - rawZ);
            const bool moved = (dsq > 1e-10f);
            publishExact(outX, outY, outZ, !moved && tr.continuousBypass != 0u);
            if (outStats) {
                outStats->interpolated = moved;
                outStats->bypassed     = !moved && (tr.continuousBypass != 0u);
                if (hardSnapped) outStats->outcome = SmoothStats::Outcome::reset;
                else if (moved)  outStats->outcome = SmoothStats::Outcome::interpolated;
            }
            return moved;
        }

        const double unseenSec = pm.valid ? (nowSec - pm.lastSeenSec) : 999.0;
        const float jumpDx = outX - pm.rendX;
        const float jumpDz = outZ - pm.rendZ;
        const float jumpSq = jumpDx * jumpDx + jumpDz * jumpDz;
        if (hardSnapped || !pm.valid || pm.lastLagCompOff || unseenSec > 0.16 || unseenSec < -0.05 ||
            pm.simGen != curSimGen || !std::isfinite(jumpSq) || jumpSq > 2.25f) {
            pm.valid          = true;
            pm.lastLagCompOff = false;
            pm.simGen         = curSimGen;
            pm.lastSeenSec    = nowSec;
            pm.lastRawArrSec  = nowSec;
            pm.lastRawX       = rawX;
            pm.lastRawY       = rawY;
            pm.lastRawZ       = rawZ;
            pm.leadX = pm.leadVx = pm.leadZ = pm.leadVz = 0.0f;
            pm.rendX = outX; pm.rendVx = 0.0f;
            pm.rendY = outY; pm.rendVy = 0.0f;
            pm.rendZ = outZ; pm.rendVz = 0.0f;
            const float dsq = (outX - rawX) * (outX - rawX) +
                              (outY - rawY) * (outY - rawY) +
                              (outZ - rawZ) * (outZ - rawZ);
            const bool moved = (dsq > 1e-10f);
            publishExact(outX, outY, outZ, !moved && tr.continuousBypass != 0u);
            if (outStats) {
                outStats->interpolated = moved;
                outStats->bypassed     = !moved && (tr.continuousBypass != 0u);
                if (hardSnapped) outStats->outcome = SmoothStats::Outcome::reset;
                else if (moved)  outStats->outcome = SmoothStats::Outcome::interpolated;
            }
            return moved;
        }

        pm.lastSeenSec = nowSec;
        pm.lastRawX    = rawX;
        pm.lastRawY    = rawY;
        pm.lastRawZ    = rawZ;
        const float dtF  = static_cast<float>(dt);
        const float hlOn = std::clamp(0.014f * walkDamp, 0.004f, 0.028f);
        StepCriticalSpring1D(pm.rendX, pm.rendVx, outX, hlOn, dtF);
        StepCriticalSpring1D(pm.rendY, pm.rendVy, outY, 0.012f, dtF);
        StepCriticalSpring1D(pm.rendZ, pm.rendVz, outZ, hlOn, dtF);

        const float ox = pm.rendX - outX;
        const float oz = pm.rendZ - outZ;
        const float od2 = ox * ox + oz * oz;
        if (od2 > 0.35f * 0.35f) {
            const float sc = 0.35f / std::sqrt(od2);
            pm.rendX = outX + ox * sc;
            pm.rendZ = outZ + oz * sc;
        }
        if (std::fabs(pm.rendX - outX) < 1e-4f && std::fabs(pm.rendZ - outZ) < 1e-4f &&
            (pm.rendVx * pm.rendVx + pm.rendVz * pm.rendVz) < 2.5e-5f) {
            pm.rendX = outX; pm.rendVx = 0.0f;
            pm.rendY = outY; pm.rendVy = 0.0f;
            pm.rendZ = outZ; pm.rendVz = 0.0f;
        }

        const float diffSq = (pm.rendX - rawX) * (pm.rendX - rawX) +
                             (pm.rendY - rawY) * (pm.rendY - rawY) +
                             (pm.rendZ - rawZ) * (pm.rendZ - rawZ);
        const bool moved = (diffSq > 1e-10f);
        publishExact(pm.rendX, pm.rendY, pm.rendZ, !moved && tr.continuousBypass != 0u);
        if (outStats) {
            outStats->interpolated = moved;
            outStats->bypassed     = !moved && (tr.continuousBypass != 0u);
            if (moved) outStats->outcome = SmoothStats::Outcome::interpolated;
        }
        return moved;
    }
    static inline void StepCriticalSpring1D(float& x, float& v, float target, float halfLife, float dt) noexcept {
        if (dt <= 0.0f) return;
        const float hl = std::max(halfLife, 0.004f);
        const float y  = (2.0f * 0.69314718056f) / hl;
        const float ex = x - target;
        const float j1 = v + ex * y;
        const float eydt = std::exp(-y * dt);
        x = target + eydt * (ex + j1 * dt);
        v = eydt * (v - j1 * y * dt);
        if (std::fabs(x - target) < 1e-4f && std::fabs(v) < 1e-3f) {
            x = target;
            v = 0.0f;
        }
    }

    struct PlayerMotionState {
        static constexpr uint8_t kArrCap = 16u;
        bool      valid           = false;
        bool      lastLagCompOff  = false;
        bool      wasMovingInput  = false;
        bool      wallVeto        = false;
        uint32_t  simGen          = 0u;
        double    lastSeenSec     = 0.0;
        double    lastRawArrSec   = 0.0;
        double    inputStartSec   = 0.0;
        float     lastRawX        = 0.0f;
        float     lastRawY        = 0.0f;
        float     lastRawZ        = 0.0f;
        float     inputStartRawX  = 0.0f;
        float     inputStartRawZ  = 0.0f;
        float     lastWantDirX    = 0.0f;
        float     lastWantDirZ    = 0.0f;
        float     estVx           = 0.0f;
        float     estVz           = 0.0f;
        float     measuredSpeed   = 6.0f; // Self-calibrates to Cane / Cobble / Beefalo / Heavy Marble!
        float     leadX           = 0.0f;
        float     leadVx          = 0.0f;
        float     leadZ           = 0.0f;
        float     leadVz          = 0.0f;
        float     rendX           = 0.0f;
        float     rendVx          = 0.0f;
        float     rendY           = 0.0f;
        float     rendVy          = 0.0f;
        float     rendZ           = 0.0f;
        float     rendVz          = 0.0f;
        uint8_t   arrHead         = 0u;
        uint8_t   arrCount        = 0u;
        SnapPoint arrSnaps[kArrCap]{};

        void ResetArr(double t, float x, float y, float z) noexcept {
            arrHead = 0u;
            arrCount = 1u;
            arrSnaps[0] = { t, x, y, z };
        }
        void PushArr(double t, float x, float y, float z) noexcept {
            if (arrCount < kArrCap) {
                arrSnaps[(arrHead + arrCount) & (kArrCap - 1u)] = { t, x, y, z };
                ++arrCount;
            } else {
                arrSnaps[arrHead] = { t, x, y, z };
                arrHead = static_cast<uint8_t>((arrHead + 1u) & (kArrCap - 1u));
            }
        }
        const SnapPoint& ArrAt(uint8_t i) const noexcept {
            return arrSnaps[(arrHead + i) & (kArrCap - 1u)];
        }
    };

    bool EvaluateExplicitPlayerMotion(float rawX, float rawY, float rawZ,
                                      uint64_t frameSeq, double nowSec, double dt,
                                      uint32_t curSimGen, Track& tr,
                                      float& outX, float& outY, float& outZ,
                                      SmoothStats* outStats) noexcept {
        PlayerMotionState& pm = playerMotion_;
        const PlayerMoveHint& h = playerHint_;
        const float dtF = static_cast<float>(dt);
        const float walkDamp = std::clamp(h.walkDampStrength, 0.0f, 1.80f);
        const float predScale = std::clamp(h.predLeadScale, 0.0f, 1.50f);

        auto publishExact = [&](float sx, float sy, float sz, bool isBypass) noexcept {
            tr.key              = kCamTargetKey;
            tr.valid            = 1u;
            tr.lastSeenSeq      = frameSeq;
            tr.lastSeenSec      = nowSec;
            tr.lastRawX         = rawX;
            tr.lastRawY         = rawY;
            tr.lastRawZ         = rawZ;
            tr.rendX            = sx;
            tr.rendY            = sy;
            tr.rendZ            = sz;
            tr.continuousBypass = isBypass ? 1u : 0u;
            const float dsq = (sx - rawX) * (sx - rawX) +
                              (sy - rawY) * (sy - rawY) +
                              (sz - rawZ) * (sz - rawZ);
            tr.settled = (dsq <= 1e-10f) ? 1u : 0u;

            leaderHint_.frameSeq         = frameSeq;
            leaderHint_.rawX             = rawX;
            leaderHint_.rawY             = rawY;
            leaderHint_.rawZ             = rawZ;
            leaderHint_.outX             = sx;
            leaderHint_.outY             = sy;
            leaderHint_.outZ             = sz;
            leaderHint_.continuousBypass = isBypass;
            leaderHint_.useExactOut      = true;
            leaderHint_.lagCompOff       = h.lagCompOff;
            leaderHint_.active           = true;

            outX = sx;
            outY = sy;
            outZ = sz;
        };

        auto hardSnap = [&]() noexcept {
            pm.valid          = true;
            pm.lastLagCompOff = h.lagCompOff;
            pm.wasMovingInput = h.isMovingInput;
            pm.wallVeto       = false;
            pm.simGen         = curSimGen;
            pm.lastSeenSec    = nowSec;
            pm.lastRawArrSec  = nowSec;
            pm.inputStartSec  = nowSec;
            pm.lastRawX       = rawX;
            pm.lastRawY       = rawY;
            pm.lastRawZ       = rawZ;
            pm.inputStartRawX = rawX;
            pm.inputStartRawZ = rawZ;
            pm.lastWantDirX   = h.wantDirX;
            pm.lastWantDirZ   = h.wantDirZ;
            pm.estVx          = 0.0f;
            pm.estVz          = 0.0f;
            pm.leadX = pm.leadVx = pm.leadZ = pm.leadVz = 0.0f;
            pm.rendX = rawX; pm.rendVx = 0.0f;
            pm.rendY = rawY; pm.rendVy = 0.0f;
            pm.rendZ = rawZ; pm.rendVz = 0.0f;
            pm.ResetArr(nowSec, rawX, rawY, rawZ);
            publishExact(rawX, rawY, rawZ, !h.lagCompOff && walkDamp <= 0.01f);
            if (outStats) {
                outStats->outcome = SmoothStats::Outcome::reset;
                outStats->bypassed = (!h.lagCompOff && walkDamp <= 0.01f);
                outStats->playerPred = h.lagCompOff;
            }
            ++counters_.reset;
        };

        const double unseenSec = pm.valid ? (nowSec - pm.lastSeenSec) : 999.0;
        if (!pm.valid || unseenSec > 0.16 || unseenSec < -0.05 || pm.simGen != curSimGen) {
            hardSnap();
            return false;
        }
        pm.lastSeenSec = nowSec;

        const float rawDx = rawX - pm.lastRawX;
        const float rawDy = rawY - pm.lastRawY;
        const float rawDz = rawZ - pm.lastRawZ;
        const float rawDistSq = rawDx * rawDx + rawDy * rawDy + rawDz * rawDz;
        const bool rawChanged = (rawDistSq > 1e-10f);

        // Teleport / wormhole / short blink / cave snap guard (>3 wu, or >1.35 wu jump from rest)
        const double rawIdleSec = nowSec - pm.lastRawArrSec;
        if (!std::isfinite(rawDistSq) || rawDistSq > 9.0f ||
            (rawIdleSec >= 0.095 && rawDistSq > 1.8225f)) {
            if (outStats) outStats->didHardSnap = true;
            hardSnap();
            return false;
        }

        // Clean mode transition if player toggles Movement Prediction in settings mid-session
        if (pm.lastLagCompOff != h.lagCompOff) {
            pm.lastLagCompOff = h.lagCompOff;
            pm.leadX = pm.leadVx = pm.leadZ = pm.leadVz = 0.0f;
            pm.wallVeto = false;
            pm.ResetArr(nowSec, rawX, rawY, rawZ);
        }

        // ---------------------------------------------------------------------
        // Mode B: Lag Comp ON / Local Host / Singleplayer (continuous physics)
        // ---------------------------------------------------------------------
        if (!h.lagCompOff) {
            pm.lastRawX = rawX;
            pm.lastRawY = rawY;
            pm.lastRawZ = rawZ;
            if (rawChanged) pm.lastRawArrSec = nowSec;
            pm.leadX = pm.leadVx = pm.leadZ = pm.leadVz = 0.0f;
            pm.wallVeto = false;

            if (walkDamp <= 0.01f) {
                pm.rendX = rawX; pm.rendVx = 0.0f;
                pm.rendY = rawY; pm.rendVy = 0.0f;
                pm.rendZ = rawZ; pm.rendVz = 0.0f;
                publishExact(rawX, rawY, rawZ, true);
                if (outStats) { outStats->bypassed = true; outStats->outcome = SmoothStats::Outcome::intentional_local_bypass; }
                ++counters_.intentionalLocalBypass;
                return false;
            }

            // Pure monotonic critically-damped character inertia (0 overshoot, silky start/stop/turn!)
            const float hlOn = std::clamp(0.016f * walkDamp, 0.005f, 0.032f);
            StepCriticalSpring1D(pm.rendX, pm.rendVx, rawX, hlOn, dtF);
            StepCriticalSpring1D(pm.rendY, pm.rendVy, rawY, 0.012f, dtF);
            StepCriticalSpring1D(pm.rendZ, pm.rendVz, rawZ, hlOn, dtF);

            // Hard safety leash (<= 0.35 wu)
            const float ox = pm.rendX - rawX;
            const float oz = pm.rendZ - rawZ;
            const float od2 = ox * ox + oz * oz;
            if (od2 > 0.35f * 0.35f) {
                const float sc = 0.35f / std::sqrt(od2);
                pm.rendX = rawX + ox * sc;
                pm.rendZ = rawZ + oz * sc;
            }

            const bool moved = (std::fabs(pm.rendX - rawX) > 1e-4f ||
                                std::fabs(pm.rendY - rawY) > 1e-4f ||
                                std::fabs(pm.rendZ - rawZ) > 1e-4f);
            publishExact(pm.rendX, pm.rendY, pm.rendZ, !moved);
            if (outStats) {
                outStats->interpolated = moved;
                outStats->bypassed     = !moved;
            }
            return moved;
        }

        // ---------------------------------------------------------------------
        // Mode A: Remote Client with Lag Compensation OFF (Movement Pred OFF)
        // ---------------------------------------------------------------------
        // 1. Record real-time server arrivals & estimate ripple-free chord velocity over ~65ms window
        if (rawChanged) {
            pm.lastRawArrSec = nowSec;
            pm.lastRawX = rawX;
            pm.lastRawY = rawY;
            pm.lastRawZ = rawZ;
            pm.PushArr(nowSec, rawX, rawY, rawZ);

            // Pick oldest sample within [45ms .. 110ms] to average across Klei 1-4f stall + 4x catchup bursts!
            int bestIdx = -1;
            for (uint8_t i = 0u; i + 1u < pm.arrCount; ++i) {
                const double age = nowSec - pm.ArrAt(i).t;
                if (age >= 0.045 && age <= 0.130) {
                    bestIdx = static_cast<int>(i);
                    break;
                }
            }
            if (bestIdx < 0 && pm.arrCount >= 2u) {
                bestIdx = static_cast<int>(pm.arrCount) - 2;
            }
            if (bestIdx >= 0) {
                const SnapPoint& sOld = pm.ArrAt(static_cast<uint8_t>(bestIdx));
                const double span = nowSec - sOld.t;
                if (span >= 0.008 && span <= 0.160) {
                    const float cdx = rawX - sOld.x;
                    const float cdz = rawZ - sOld.z;
                    const float chordDist = std::sqrt(cdx * cdx + cdz * cdz);
                    float cvx = cdx / static_cast<float>(span);
                    float cvz = cdz / static_cast<float>(span);
                    const float cSpd = std::sqrt(cvx * cvx + cvz * cvz);
                    if (cSpd > 16.0f) {
                        const float sc = 16.0f / cSpd;
                        cvx *= sc;
                        cvz *= sc;
                    }
                    pm.estVx = pm.estVx * 0.35f + cvx * 0.65f;
                    pm.estVz = pm.estVz * 0.35f + cvz * 0.65f;
                    // Self-calibrate walk speed (Cane/Cobble/Beefalo/Marble) once player moves >=0.18 wu
                    if (chordDist >= 0.18f && cSpd >= 1.2f && cSpd <= 14.0f) {
                        pm.measuredSpeed = pm.measuredSpeed * 0.82f + cSpd * 0.18f;
                    }
                }
            }
        } else {
            // Decay estimated server velocity cleanly when server stops sending movement updates
            const double stallAge = nowSec - pm.lastRawArrSec;
            if (stallAge > 0.075) {
                const float decay = std::exp(-dtF * 32.0f);
                pm.estVx *= decay;
                pm.estVz *= decay;
                if (pm.estVx * pm.estVx + pm.estVz * pm.estVz < 1e-4f) {
                    pm.estVx = 0.0f;
                    pm.estVz = 0.0f;
                }
            }
        }

        // 2. Constant-velocity stall-bridged anchor:
        //    Exact derivative=1.0 across a full 30Hz server tick (0..flatWin) eliminates the
        //    30Hz decelerate-then-surge sawtooth on BOTH WASD and mouse-click walking, then
        //    saturates C1-smoothly beyond flatWin so stops never overshoot or snap back.
        const double stallAge = std::max(0.0, nowSec - pm.lastRawArrSec);
        const float estSpdSq = pm.estVx * pm.estVx + pm.estVz * pm.estVz;
        float coastX = 0.0f;
        float coastZ = 0.0f;
        if (estSpdSq > 0.12f && stallAge > 0.0 && stallAge < 0.110) {
            const double flatWin = h.isMovingInput ? 0.044 : 0.036;
            const double tailCap = h.isMovingInput ? 0.024 : 0.012;
            double cTime = stallAge;
            if (stallAge > flatWin) {
                const double over = stallAge - flatWin;
                cTime = flatWin + tailCap * (1.0 - std::exp(-over / tailCap));
            }
            coastX = pm.estVx * static_cast<float>(cTime);
            coastZ = pm.estVz * static_cast<float>(cTime);
            const float cDistSq = coastX * coastX + coastZ * coastZ;
            if (cDistSq > 0.42f * 0.42f) {
                const float sc = 0.42f / std::sqrt(cDistSq);
                coastX *= sc;
                coastZ *= sc;
            }
        }
        const float anchorX = rawX + coastX;
        const float anchorZ = rawZ + coastZ;

        // 3. 0ms Visual-Only Bounded Micro-Lead with Wall-Block / Stun Safety Veto
        float dirX = h.wantDirX;
        float dirZ = h.wantDirZ;
        const float dirLenSq = dirX * dirX + dirZ * dirZ;
        const bool hasDir = h.isMovingInput && (dirLenSq > 1e-4f);
        if (hasDir) {
            const float invL = 1.0f / std::sqrt(dirLenSq);
            dirX *= invL;
            dirZ *= invL;
        }

        const bool dirChangedSharp = hasDir && pm.wasMovingInput &&
            ((dirX * pm.lastWantDirX + dirZ * pm.lastWantDirZ) < 0.35f);
        if (hasDir && (!pm.wasMovingInput || dirChangedSharp)) {
            pm.inputStartSec  = nowSec;
            pm.inputStartRawX = rawX;
            pm.inputStartRawZ = rawZ;
            pm.wallVeto       = false;
        }
        if (!hasDir) {
            pm.wallVeto = false;
        }
        pm.wasMovingInput = hasDir;
        if (hasDir) {
            pm.lastWantDirX = dirX;
            pm.lastWantDirZ = dirZ;
        }

        float targetLeadX = 0.0f;
        float targetLeadZ = 0.0f;
        if (hasDir && predScale > 0.01f) {
            const float movedSinceStartSq = (rawX - pm.inputStartRawX) * (rawX - pm.inputStartRawX) +
                                            (rawZ - pm.inputStartRawZ) * (rawZ - pm.inputStartRawZ);
            if (movedSinceStartSq >= 0.0025f) { // >= 0.05 wu server movement confirmed -> clear wall veto
                pm.wallVeto = false;
            } else if ((nowSec - pm.inputStartSec) > 0.165) {
                // Server did not move after 165ms of holding WASD -> wall/fence/ocean/stunned!
                pm.wallVeto = true;
            }

            if (!pm.wallVeto) {
                float alignScale = 1.0f;
                if (estSpdSq > 0.36f) { // Server is moving (> 0.6 wu/s) -> verify direction alignment
                    const float estSpd = std::sqrt(estSpdSq);
                    const float align = (pm.estVx * dirX + pm.estVz * dirZ) / estSpd;
                    alignScale = std::clamp((align - 0.20f) / 0.55f, 0.0f, 1.0f);
                }
                const float capDist = 0.42f * std::clamp(predScale, 0.0f, 1.25f);
                const float leadDist = std::clamp(pm.measuredSpeed * 0.055f * predScale, 0.0f, capDist) * alignScale;
                targetLeadX = dirX * leadDist;
                targetLeadZ = dirZ * leadDist;
            }
        }
        StepCriticalSpring1D(pm.leadX, pm.leadVx, targetLeadX, 0.028f, dtF);
        StepCriticalSpring1D(pm.leadZ, pm.leadVz, targetLeadZ, 0.028f, dtF);

        // 4. Monotonic C1 Critically-Damped Character Spring -> absorbs 15/30Hz jitter + velvety start/stop/turn!
        const float hlOff = std::clamp(0.026f * std::clamp(walkDamp, 0.55f, 1.65f), 0.014f, 0.048f);
        const float goalX = anchorX + pm.leadX;
        const float goalZ = anchorZ + pm.leadZ;
        StepCriticalSpring1D(pm.rendX, pm.rendVx, goalX, hlOff, dtF);
        StepCriticalSpring1D(pm.rendY, pm.rendVy, rawY,  0.018f, dtF);
        StepCriticalSpring1D(pm.rendZ, pm.rendVz, goalZ, hlOff, dtF);

        // Hard safety leash: visual position NEVER detaches >0.72 wu from authoritative server coord
        const float offX = pm.rendX - rawX;
        const float offZ = pm.rendZ - rawZ;
        const float offSq = offX * offX + offZ * offZ;
        if (offSq > 0.72f * 0.72f) {
            const float sc = 0.72f / std::sqrt(offSq);
            pm.rendX = rawX + offX * sc;
            pm.rendZ = rawZ + offZ * sc;
        }

        const bool atRest = (!hasDir && stallAge > 0.12 &&
                             std::fabs(pm.rendX - rawX) < 5e-4f &&
                             std::fabs(pm.rendY - rawY) < 5e-4f &&
                             std::fabs(pm.rendZ - rawZ) < 5e-4f &&
                             (pm.rendVx * pm.rendVx + pm.rendVz * pm.rendVz) < 2.5e-5f);
        if (atRest) {
            pm.rendX = rawX; pm.rendVx = 0.0f;
            pm.rendY = rawY; pm.rendVy = 0.0f;
            pm.rendZ = rawZ; pm.rendVz = 0.0f;
            pm.leadX = pm.leadVx = pm.leadZ = pm.leadVz = 0.0f;
        }

        publishExact(pm.rendX, pm.rendY, pm.rendZ, false);
        const bool activeOut = !atRest;
        if (outStats) {
            outStats->interpolated = activeOut;
            outStats->bypassed     = false;
            outStats->playerPred   = true;
            outStats->wallVetoed   = pm.wallVeto;
            outStats->leadDistWu   = std::sqrt(pm.leadX * pm.leadX + pm.leadZ * pm.leadZ);
        }
        return activeOut;
    }

    struct LeaderHint {
        uint64_t frameSeq         = 0u;
        float    rawX             = 0.0f;
        float    rawY             = 0.0f;
        float    rawZ             = 0.0f;
        float    outX             = 0.0f;
        float    outY             = 0.0f;
        float    outZ             = 0.0f;
        double   period           = 1.0 / 30.0;
        double   curDelay         = (1.0 / 30.0) * 1.38;
        double   lastPlaySec      = 0.0;
        double   stutterHoldUntil = 0.0;
        double   stutterMaxGap    = 0.020;
        float    bypassOffX       = 0.0f;
        float    bypassOffY       = 0.0f;
        float    bypassOffZ       = 0.0f;
        bool     continuousBypass = false;
        bool     useExactOut      = false;
        bool     lagCompOff       = false;
        bool     active           = false;
    };

    static inline size_t HashKey(uintptr_t key) noexcept {
        return ((key >> 4) ^ (key >> 15) ^ (key >> 27)) & (kSlots - 1u);
    }

    std::vector<Track> tracks_;
    LeaderHint         leaderHint_{};
    PlayerMoveHint     playerHint_{};
    PlayerMotionState  playerMotion_{};
    OutcomeCounters   counters_{};
};

} // namespace hs_world_pos
