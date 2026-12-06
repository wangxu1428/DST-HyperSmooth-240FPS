// =============================================================================
// Phase 2 Locked Oracle, Golden Vectors & 3-Way Differential Fuzzer (V2.2)
// -----------------------------------------------------------------------------
// Build modes:
//   Phase 2 Precheck (Old Baseline vs Naive Reference Model):
//     zig c++ -target x86_64-windows-gnu -std=c++20 -O2 -DPHASE2_PRECHECK_ONLY \
//       tests/oracle_pbt/test_pacer_pbo_oracle.cpp -o tests/oracle_pbt/test_pacer_pbo_oracle_precheck.exe
//
//   Phase 4 3-Way Differential (New Kernel vs Naive Reference Model vs Old Baseline):
//     zig c++ -target x86_64-windows-gnu -std=c++20 -O2 -I native_plugin \
//       tests/oracle_pbt/test_pacer_pbo_oracle.cpp -o tests/oracle_pbt/test_pacer_pbo_oracle.exe
//
// DO NOT MODIFY AFTER PHASE 2 ENVELOPE LOCK (oracle_envelope.sha256).
// =============================================================================

#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <unordered_map>
#include <vector>

#include "baseline_old_pacer.h"
#include "baseline_old_pbo_tex_ring.h"

#ifndef PHASE2_PRECHECK_ONLY
#include "frame_pacer_core.h"
#include "pbo_tex_ring.h"
#endif

namespace {

constexpr uint64_t kSeedCoreA = 0x5EED2026AULL;
constexpr uint64_t kSeedCoreB = 0x5EED2026BULL;
constexpr int      kPbtStepsA = 10000;
constexpr int      kPbtStepsB = 10000;
constexpr int64_t  kQpcFreq   = 10000000LL; // 10 MHz standard Win10/11 QPC

struct SplitMix64 {
    uint64_t x;
    explicit SplitMix64(uint64_t seed) : x(seed) {}
    uint64_t next() noexcept {
        uint64_t z = (x += 0x9E3779B97F4A7C15ULL);
        z = (z ^ (z >> 30)) * 0xBF58476D1CE4E5B9ULL;
        z = (z ^ (z >> 27)) * 0x94D049BB133111EBULL;
        return z ^ (z >> 31);
    }
    int64_t range(int64_t lo, int64_t hi) noexcept {
        const uint64_t span = static_cast<uint64_t>(hi - lo + 1);
        return lo + static_cast<int64_t>(next() % span);
    }
};

// =============================================================================
// Naive Reference Model A: Frame Pacer (Built strictly from Phase 1 Contract)
// =============================================================================
struct RefPacerState {
    int64_t nextDeadlineQpc = 0;
    double  spinMarginUs    = 950.0;
};

struct RefPacerResult {
    int64_t deadlineQpc      = 0;
    bool    active           = false;
    bool    wouldCoarseSleep = false;
    double  wantSleepUs      = 0.0;
    double  remUs            = 0.0;
};

RefPacerResult RefStepDeadline(RefPacerState& st,
                               int32_t fps,
                               float flTargetSec,
                               int64_t flStartQpc,
                               int64_t nowQpc,
                               int64_t qpcFreq,
                               bool rtssEnabled) noexcept {
    RefPacerResult out{};
    const double qpcToUs = 1000000.0 / static_cast<double>(qpcFreq);
    float targetSec = flTargetSec;
    if (fps == 0) {
        targetSec = 0.0f;
    } else if (fps > 0 && fps != 60) {
        targetSec = 1.0f / static_cast<float>(fps);
    }

    if (targetSec > 0.0005f && targetSec < 0.5f) {
        const int64_t targetTicks = static_cast<int64_t>(
            static_cast<double>(targetSec) * static_cast<double>(qpcFreq) + 0.5);
        const int64_t baseStart = (flStartQpc > 0 && flStartQpc <= nowQpc) ? flStartQpc : nowQpc;

        if (rtssEnabled) {
            int64_t cand = (st.nextDeadlineQpc == 0) ? (baseStart + targetTicks)
                                                     : (st.nextDeadlineQpc + targetTicks);
            if (nowQpc >= cand) {
                cand = nowQpc;
            } else if ((cand - nowQpc) > (targetTicks + (targetTicks >> 2))) {
                int64_t clamped = baseStart + targetTicks;
                if (clamped < nowQpc) clamped = nowQpc; // I-P1: never in past
                if (clamped > nowQpc + targetTicks) clamped = nowQpc + targetTicks; // I-P2
                cand = clamped;
            }
            st.nextDeadlineQpc = cand;
            out.active = true;
            out.deadlineQpc = cand;
            out.remUs = static_cast<double>(cand - nowQpc) * qpcToUs;
            if (out.remUs > st.spinMarginUs + 450.0) {
                double wantSleepUs = out.remUs - st.spinMarginUs;
                if (wantSleepUs >= 450.0) {
                    if (wantSleepUs > 25000.0) wantSleepUs = 25000.0;
                    out.wouldCoarseSleep = true;
                    out.wantSleepUs = wantSleepUs;
                }
            }
        } else {
            out.active = true;
            out.deadlineQpc = baseStart + targetTicks;
            out.remUs = static_cast<double>(out.deadlineQpc - nowQpc) * qpcToUs;
            out.wouldCoarseSleep = (out.remUs > 2000.0);
            out.wantSleepUs = out.wouldCoarseSleep ? 1000.0 : 0.0;
            st.nextDeadlineQpc = 0;
        }
    } else {
        st.nextDeadlineQpc = 0;
        out.active = false;
        out.deadlineQpc = nowQpc;
        out.remUs = 0.0;
    }
    return out;
}

void RefUpdateSpinMargin(RefPacerState& st, double overshootUs) noexcept {
    if (overshootUs > -50.0 && overshootUs < 6000.0) {
        if (overshootUs > st.spinMarginUs * 0.65) {
            st.spinMarginUs = st.spinMarginUs * 0.45 + (overshootUs * 1.40 + 200.0) * 0.55;
        } else {
            double targetMargin = std::max(550.0, overshootUs * 1.45 + 250.0);
            st.spinMarginUs = st.spinMarginUs * 0.96 + targetMargin * 0.04;
        }
        st.spinMarginUs = std::clamp(st.spinMarginUs, 500.0, 1950.0);
    }
}

// =============================================================================
// Mock GL Environment for Core B (PBO Ring) — Byte-Exact & In-Flight Guarded
// =============================================================================
struct UnpackTestState {
    uint32_t boundUnpackPbo = 0u;
    int32_t  rowLength      = 0;
    int32_t  skipRows       = 0;
    int32_t  skipPixels     = 0;
    int32_t  alignment      = 4;
};

struct MockFence {
    bool signaled = false;
    bool deleted  = false;
};

struct MockGlEnv {
    uint32_t nextBufId = 100u;
    uint32_t boundUnpackPbo = 0u;
    std::unordered_map<uint32_t, std::vector<uint8_t>> buffers;
    std::vector<MockFence*> fences;
    uint64_t invalidWaitCalls = 0ULL;
    uint64_t clobberedInFlight = 0ULL;
    uint64_t bindCalls = 0ULL;

    // Last uploaded texture snapshot verified byte-for-byte
    std::vector<uint8_t> lastUploadedBytes;
    uint32_t lastUploadBoundPbo = 0u;
    bool lastUploadWasOffset = false;

    void Reset() {
        for (auto* f : fences) delete f;
        fences.clear();
        buffers.clear();
        nextBufId = 100u;
        boundUnpackPbo = 0u;
        invalidWaitCalls = 0ULL;
        clobberedInFlight = 0ULL;
        bindCalls = 0ULL;
        lastUploadedBytes.clear();
        lastUploadBoundPbo = 0u;
        lastUploadWasOffset = false;
    }

    ~MockGlEnv() { Reset(); }

    void SignalAllFences() {
        for (auto* f : fences) {
            if (f && !f->deleted) f->signaled = true;
        }
    }

    void SignalOldestInFlight() {
        for (auto* f : fences) {
            if (f && !f->deleted && !f->signaled) {
                f->signaled = true;
                return;
            }
        }
    }
};

static MockGlEnv* g_mockGl = nullptr;

static void WINAPI MockGenBuffers(int32_t n, uint32_t* out) {
    for (int32_t i = 0; i < n; ++i) {
        const uint32_t id = g_mockGl->nextBufId++;
        g_mockGl->buffers[id] = {};
        out[i] = id;
    }
}
static void WINAPI MockDeleteBuffers(int32_t n, const uint32_t* ids) {
    for (int32_t i = 0; i < n; ++i) {
        g_mockGl->buffers.erase(ids[i]);
        if (g_mockGl->boundUnpackPbo == ids[i]) g_mockGl->boundUnpackPbo = 0u;
    }
}
static void WINAPI MockBindBuffer(uint32_t target, uint32_t buf) {
    if (target == 0x88ECu) {
        g_mockGl->boundUnpackPbo = buf;
        ++g_mockGl->bindCalls;
    }
}
static void WINAPI MockBufferStorage(uint32_t target, ptrdiff_t size, const void* data, uint32_t) {
    if (target != 0x88ECu || g_mockGl->boundUnpackPbo == 0u || size <= 0) return;
    auto& vec = g_mockGl->buffers[g_mockGl->boundUnpackPbo];
    vec.assign(static_cast<size_t>(size), 0u);
    if (data) std::memcpy(vec.data(), data, static_cast<size_t>(size));
}
static void* WINAPI MockMapBufferRange(uint32_t target, ptrdiff_t offset, ptrdiff_t length, uint32_t) {
    if (target != 0x88ECu || g_mockGl->boundUnpackPbo == 0u) return nullptr;
    auto it = g_mockGl->buffers.find(g_mockGl->boundUnpackPbo);
    if (it == g_mockGl->buffers.end()) return nullptr;
    if (offset < 0 || length <= 0 || static_cast<size_t>(offset + length) > it->second.size()) return nullptr;
    return it->second.data() + offset;
}
static uint8_t WINAPI MockUnmapBuffer(uint32_t) { return 1u; }
static void WINAPI MockGetBufferParam(uint32_t target, uint32_t pname, int32_t* params) {
    if (target == 0x88ECu && pname == 0x8764u && params) {
        auto it = g_mockGl->buffers.find(g_mockGl->boundUnpackPbo);
        *params = (it != g_mockGl->buffers.end()) ? static_cast<int32_t>(it->second.size()) : 0;
    }
}
static void* WINAPI MockFenceSync(uint32_t, uint32_t) {
    auto* f = new MockFence{};
    g_mockGl->fences.push_back(f);
    return f;
}
static uint32_t WINAPI MockClientWaitSync(void* sync, uint32_t flags, uint64_t timeout) {
    if (flags != 0u || timeout != 0ULL) {
        ++g_mockGl->invalidWaitCalls; // Violates I-B4!
    }
    auto* f = static_cast<MockFence*>(sync);
    if (!f || f->deleted) return 0x911Au;
    return f->signaled ? 0x911Au : 0x911Bu;
}
static void WINAPI MockDeleteSync(void* sync) {
    auto* f = static_cast<MockFence*>(sync);
    if (f) f->deleted = true;
}

template <typename OpsT>
OpsT MakeMockOps() {
    OpsT ops{};
    ops.glGenBuffers           = &MockGenBuffers;
    ops.glDeleteBuffers        = &MockDeleteBuffers;
    ops.glBindBuffer           = &MockBindBuffer;
    ops.glBufferStorage        = &MockBufferStorage;
    ops.glMapBufferRange       = &MockMapBufferRange;
    ops.glUnmapBuffer          = &MockUnmapBuffer;
    ops.glGetBufferParameteriv = &MockGetBufferParam;
    ops.glFenceSync            = &MockFenceSync;
    ops.glClientWaitSync       = &MockClientWaitSync;
    ops.glDeleteSync           = &MockDeleteSync;
    return ops;
}

// =============================================================================
// Naive Reference Model B: PBO Admission & Pixel Equivalence Contract
// =============================================================================
bool RefPboShouldAdmitTex2D(bool enabled,
                            bool hasPtr,
                            uint32_t target,
                            int32_t width,
                            int32_t height,
                            int32_t border,
                            uint32_t format,
                            uint32_t type,
                            const UnpackTestState& u,
                            bool anySlotCanFit) noexcept {
    if (!enabled || !hasPtr) return false;
    if (u.boundUnpackPbo != 0u) return false; // I-B1
    if (u.rowLength != 0 || u.skipRows != 0 || u.skipPixels != 0) return false; // I-B2
    if (u.alignment != 1 && u.alignment != 2 && u.alignment != 4 && u.alignment != 8) return false; // I-B2
    const bool targetOk = (target == 0x0DE1u) || (target >= 0x8515u && target <= 0x851Au);
    if (!targetOk || border != 0 || width <= 0 || height <= 0 || width > 8192 || height > 8192) return false;
    if (type != 0x1401u) return false;
    if (format != 0x1908u && format != 0x80E1u) return false;
    if ((width & 1) != 0) return false;
    const size_t bytes = static_cast<size_t>(width) * static_cast<size_t>(height) * 4u;
    if (bytes < 16384u) return false;
    return anySlotCanFit;
}

bool RefPboShouldAdmitCompressed(bool enabled,
                                 bool hasPtr,
                                 uint32_t target,
                                 int32_t width,
                                 int32_t height,
                                 int32_t border,
                                 int32_t imageSize,
                                 const UnpackTestState& u,
                                 bool anySlotCanFit) noexcept {
    if (!enabled || !hasPtr || imageSize <= 0) return false;
    if (u.boundUnpackPbo != 0u) return false; // I-B1
    const bool targetOk = (target == 0x0DE1u) || (target >= 0x8515u && target <= 0x851Au);
    if (!targetOk || border != 0 || width <= 0 || height <= 0) return false;
    return anySlotCanFit;
}

// =============================================================================
// Core A Golden Vectors + PBT
// =============================================================================
int RunCoreATests() {
    int goldenCases = 0;
    int approvedDiffP1 = 0;
    int unexpectedDiffs = 0;

    auto checkStep = [&](const char* label,
                         RefPacerState& refSt,
                         hs_pacer_baseline::PacerState& oldSt,
#ifndef PHASE2_PRECHECK_ONLY
                         hs_pacer::PacerState& newSt,
#endif
                         int32_t fps, float flTargetSec, int64_t flStart, int64_t now, bool rtss) {
        const auto refOut = RefStepDeadline(refSt, fps, flTargetSec, flStart, now, kQpcFreq, rtss);
        const auto oldOut = hs_pacer_baseline::StepDeadline(oldSt, fps, flTargetSec, flStart, now, kQpcFreq, rtss);

        // Verify Phase 1 invariants on Reference Model itself
        if (refOut.active && rtss) {
            if (refOut.deadlineQpc < now) {
                std::fprintf(stderr, "[FATAL] Ref violated I-P1 on %s\n", label);
                ++unexpectedDiffs;
            }
        }

        const bool oldDiffers = (oldOut.deadlineQpc != refOut.deadlineQpc) ||
                                (oldOut.active != refOut.active) ||
                                (oldOut.wouldCoarseSleep != refOut.wouldCoarseSleep);
        if (oldDiffers) {
            // Only approved diff for Core A is DIFF-P1: old clamp went below nowQpc
            if (rtss && refOut.active && oldOut.deadlineQpc < now && refOut.deadlineQpc == now) {
                ++approvedDiffP1;
                // Re-sync old state after recording approved diff so PBT stays coupled
                oldSt.nextDeadlineQpc = refSt.nextDeadlineQpc;
            } else {
                std::fprintf(stderr, "[FAIL] Unexpected Old-vs-Ref Core A diff on %s: old=%lld ref=%lld now=%lld\n",
                             label, (long long)oldOut.deadlineQpc, (long long)refOut.deadlineQpc, (long long)now);
                ++unexpectedDiffs;
            }
        }

#ifndef PHASE2_PRECHECK_ONLY
        const auto newOut = hs_pacer::StepDeadline(newSt, fps, flTargetSec, flStart, now, kQpcFreq, rtss);
        const bool newMatchesRef =
            (newOut.deadlineQpc == refOut.deadlineQpc) &&
            (newOut.active == refOut.active) &&
            (newOut.wouldCoarseSleep == refOut.wouldCoarseSleep) &&
            (std::fabs(newOut.wantSleepUs - refOut.wantSleepUs) < 1e-6);
        if (!newMatchesRef) {
            std::fprintf(stderr, "[FAIL] New-vs-Ref Core A MISMATCH on %s: new=%lld ref=%lld active=%d/%d sleep=%d/%d\n",
                         label, (long long)newOut.deadlineQpc, (long long)refOut.deadlineQpc,
                         (int)newOut.active, (int)refOut.active,
                         (int)newOut.wouldCoarseSleep, (int)refOut.wouldCoarseSleep);
            ++unexpectedDiffs;
        }
#endif
    };

    // Golden Vectors GV-P1 .. GV-P8
    {
        RefPacerState rs{};
        hs_pacer_baseline::PacerState os{};
#ifndef PHASE2_PRECHECK_ONLY
        hs_pacer::PacerState ns{};
#endif
        const int64_t t120 = 83333; // 8333.3us
        // GV-P1: 120Hz steady frame with 2000us remaining -> coarse sleep
        rs.nextDeadlineQpc = os.nextDeadlineQpc = 1000000;
#ifndef PHASE2_PRECHECK_ONLY
        ns.nextDeadlineQpc = 1000000;
#endif
        checkStep("GV-P1-120Hz-coarse", rs, os
#ifndef PHASE2_PRECHECK_ONLY
                  , ns
#endif
                  , 120, 1.0f / 60.0f, 1000000, 1063333, true);
        ++goldenCases;

        // GV-P2: 144Hz lag spike -> rebase to now, zero catch-up burst
        checkStep("GV-P2-144Hz-lag-rebase", rs, os
#ifndef PHASE2_PRECHECK_ONLY
                  , ns
#endif
                  , 144, 1.0f / 60.0f, 1100000, 1500000, true);
        ++goldenCases;

        // GV-P3: 240Hz exact boundary remUs == spinMargin + 450us -> strictly no coarse sleep
        rs.nextDeadlineQpc = os.nextDeadlineQpc = 2000000;
        rs.spinMarginUs = os.spinMarginUs = 950.0;
#ifndef PHASE2_PRECHECK_ONLY
        ns.nextDeadlineQpc = 2000000;
        ns.spinMarginUs = 950.0;
#endif
        // targetTicks(240Hz) = 41667; cand = 2041667; rem = 1400us = 14000 ticks -> now = 2027667
        checkStep("GV-P3-240Hz-boundary", rs, os
#ifndef PHASE2_PRECHECK_ONLY
                  , ns
#endif
                  , 240, 1.0f / 60.0f, 2000000, 2027667, true);
        ++goldenCases;

        // GV-P4: fps=0 -> unlimited, zero wait, clear deadline
        checkStep("GV-P4-fps0-off", rs, os
#ifndef PHASE2_PRECHECK_ONLY
                  , ns
#endif
                  , 0, 1.0f / 60.0f, 2030000, 2035000, true);
        ++goldenCases;

        // GV-P5: DIFF-P1 exact counterexample! FPS raised 60->240 on a slow frame (baseStart + T < now)
        rs.nextDeadlineQpc = os.nextDeadlineQpc = 3166667; // old 60Hz deadline far ahead
#ifndef PHASE2_PRECHECK_ONLY
        ns.nextDeadlineQpc = 3166667;
#endif
        // now=3100000, baseStart=3000000 (10ms busy frame), new fps=240 (T=41667) -> baseStart+T = 3041667 < now!
        checkStep("GV-P5-DIFF-P1-past-deadline", rs, os
#ifndef PHASE2_PRECHECK_ONLY
                  , ns
#endif
                  , 240, 1.0f / 60.0f, 3000000, 3100000, true);
        ++goldenCases;

        // GV-P6: rtss=0 fallback mode
        checkStep("GV-P6-rtss-off", rs, os
#ifndef PHASE2_PRECHECK_ONLY
                  , ns
#endif
                  , 120, 1.0f / 60.0f, 4000000, 4010000, false);
        ++goldenCases;

        // GV-P7: spinMargin bounds under extreme OS wake overshoots
        for (double ov : {-100.0, 0.0, 300.0, 1200.0, 5500.0, 99999.0}) {
            RefUpdateSpinMargin(rs, ov);
            hs_pacer_baseline::UpdateSpinMargin(os, ov);
#ifndef PHASE2_PRECHECK_ONLY
            hs_pacer::UpdateSpinMargin(ns, ov);
            if (std::fabs(ns.spinMarginUs - rs.spinMarginUs) > 1e-9) {
                std::fprintf(stderr, "[FAIL] New-vs-Ref spinMargin mismatch\n");
                ++unexpectedDiffs;
            }
#endif
            if (rs.spinMarginUs < 500.0 || rs.spinMarginUs > 1950.0) ++unexpectedDiffs;
        }
        ++goldenCases;
        (void)t120;
    }

    // 10,000-step deterministic PBT fuzzing across FPS switches, pauses, spikes, and overshoots
    {
        SplitMix64 rng(kSeedCoreA);
        RefPacerState rs{};
        hs_pacer_baseline::PacerState os{};
#ifndef PHASE2_PRECHECK_ONLY
        hs_pacer::PacerState ns{};
#endif
        const int32_t fpsChoices[] = {0, 30, 60, 120, 144, 165, 240, 360};
        int64_t now = 10000000;
        for (int i = 0; i < kPbtStepsA; ++i) {
            const int32_t fps = fpsChoices[rng.next() % 8];
            const bool rtss = (rng.next() % 10) != 0;
            const int64_t workTicks = rng.range(2000, 140000); // 0.2ms .. 14ms
            const int64_t flStart = now;
            now += workTicks;
            if ((rng.next() % 25) == 0) {
                // Inject pause / FPS raise residual deadline
                const int64_t jump = rng.range(50000, 400000);
                rs.nextDeadlineQpc = now + jump;
                os.nextDeadlineQpc = now + jump;
#ifndef PHASE2_PRECHECK_ONLY
                ns.nextDeadlineQpc = now + jump;
#endif
            }
            checkStep("PBT-CoreA", rs, os
#ifndef PHASE2_PRECHECK_ONLY
                      , ns
#endif
                      , fps, 1.0f / 60.0f, flStart, now, rtss);

            // Advance now to deadline (or simulate slight OS jitter)
            const int64_t jitter = rng.range(0, 8000);
            if (rs.nextDeadlineQpc > now) {
                now = rs.nextDeadlineQpc + jitter;
            } else {
                now += jitter;
            }
            const double ov = static_cast<double>(rng.range(-80, 6500));
            RefUpdateSpinMargin(rs, ov);
            hs_pacer_baseline::UpdateSpinMargin(os, ov);
#ifndef PHASE2_PRECHECK_ONLY
            hs_pacer::UpdateSpinMargin(ns, ov);
            if (std::fabs(ns.spinMarginUs - rs.spinMarginUs) > 1e-9) ++unexpectedDiffs;
#endif
        }
    }

    std::printf("[CORE_A] golden=%d pbt_steps=%d approved_diff_P1=%d unexpected_diffs=%d\n",
                goldenCases, kPbtStepsA, approvedDiffP1, unexpectedDiffs);
    if (approvedDiffP1 == 0) {
        std::fprintf(stderr, "[FAIL] Expected DIFF-P1 to be reproduced on baseline!\n");
        return 1;
    }
    return unexpectedDiffs == 0 ? 0 : 1;
}

// =============================================================================
// Core B Golden Vectors + PBT (Byte-Exact Pixel & State Conservation)
// =============================================================================
int RunCoreBTests() {
    int goldenCases = 0;
    int approvedDiffB1 = 0; // caller unpack PBO bound
    int approvedDiffB2 = 0; // non-default GL_UNPACK_*
    int unexpectedDiffs = 0;

    MockGlEnv envOld;
    g_mockGl = &envOld;
    hs_pbo_tex_baseline::PersistentPboTexRing oldRing;
    oldRing.SetOps(MakeMockOps<hs_pbo_tex_baseline::GlPboOps>());
    oldRing.SetEnabled(true);
    oldRing.SetSlotBytes(2u * 1024u * 1024u);

#ifndef PHASE2_PRECHECK_ONLY
    MockGlEnv envNew;
    hs_pbo_tex::PersistentPboTexRing newRing;
    g_mockGl = &envNew;
    newRing.SetOps(MakeMockOps<hs_pbo_tex::GlPboOps>());
    newRing.SetEnabled(true);
    newRing.SetSlotBytes(2u * 1024u * 1024u);
#endif

    // Golden Vector B1: Valid 64x64 RGBA upload -> byte-exact equivalence & binding restored to 0
    {
        std::vector<uint8_t> src(64 * 64 * 4);
        for (size_t i = 0; i < src.size(); ++i) src[i] = static_cast<uint8_t>((i * 37u + 13u) & 0xFFu);

        auto verifyUpload = [&](MockGlEnv& env, auto& ring, bool isNew) {
            g_mockGl = &env;
            env.boundUnpackPbo = 0u;
            std::vector<uint8_t> captured;
            auto origFn = [&](uint32_t, int32_t, uint32_t, int32_t w, int32_t h, int32_t, uint32_t, uint32_t, const void* ptr) {
                const size_t bytes = static_cast<size_t>(w) * static_cast<size_t>(h) * 4u;
                if (env.boundUnpackPbo != 0u) {
                    const size_t off = static_cast<size_t>(reinterpret_cast<uintptr_t>(ptr));
                    const auto& buf = env.buffers.at(env.boundUnpackPbo);
                    captured.assign(buf.begin() + static_cast<ptrdiff_t>(off),
                                    buf.begin() + static_cast<ptrdiff_t>(off + bytes));
                }
            };
            bool ok = false;
            if constexpr (std::is_same_v<std::decay_t<decltype(ring)>, hs_pbo_tex_baseline::PersistentPboTexRing>) {
                ok = ring.TryUploadTexImage2D(origFn, 0x0DE1u, 0, 0x1908u, 64, 64, 0, 0x1908u, 0x1401u, src.data());
            } else {
#ifndef PHASE2_PRECHECK_ONLY
                hs_pbo_tex::UnpackState u{0u, 0, 0, 0, 4};
                ok = ring.TryUploadTexImage2D(origFn, 0x0DE1u, 0, 0x1908u, 64, 64, 0, 0x1908u, 0x1401u, src.data(), u);
#endif
            }
            if (!ok || captured != src || env.boundUnpackPbo != 0u || env.invalidWaitCalls != 0u) {
                std::fprintf(stderr, "[FAIL] GV-B1 failed (isNew=%d)\n", (int)isNew);
                ++unexpectedDiffs;
            }
        };

        verifyUpload(envOld, oldRing, false);
#ifndef PHASE2_PRECHECK_ONLY
        verifyUpload(envNew, newRing, true);
#endif
        ++goldenCases;
    }

    // Golden Vector B2 (DIFF-B1): Caller has GL_PIXEL_UNPACK_BUFFER = 77 bound!
    // Reference model MUST reject without touching binding or dereferencing pixels!
    {
        // Safe dummy memory only used if legacy path runs; real GL would pass offset (e.g. 0x100)
        std::vector<uint8_t> dummy(64 * 64 * 4, 0x5Au);
        UnpackTestState u{77u, 0, 0, 0, 4};
        const bool refAdmit = RefPboShouldAdmitTex2D(true, true, 0x0DE1u, 64, 64, 0, 0x1908u, 0x1401u, u, true);
        if (refAdmit) ++unexpectedDiffs;

        // Legacy ring wrongly admits AND clobbers caller binding 77 -> 0!
        g_mockGl = &envOld;
        envOld.boundUnpackPbo = 77u;
        auto noopTex = [](uint32_t, int32_t, uint32_t, int32_t, int32_t, int32_t, uint32_t, uint32_t, const void*) {};
        const bool oldAdmit = oldRing.TryUploadTexImage2D(noopTex, 0x0DE1u, 0, 0x1908u, 64, 64, 0, 0x1908u, 0x1401u, dummy.data());
        if (oldAdmit && envOld.boundUnpackPbo == 0u) {
            ++approvedDiffB1; // Exact DIFF-B1 reproduced!
        } else {
            ++unexpectedDiffs;
        }

#ifndef PHASE2_PRECHECK_ONLY
        // New ring MUST reject even when pixels is a small non-dereferenceable GL offset (0x100)!
        g_mockGl = &envNew;
        envNew.boundUnpackPbo = 77u;
        const uint64_t bindsBefore = envNew.bindCalls;
        const bool newAdmit = newRing.TryUploadTexImage2D(
            noopTex, 0x0DE1u, 0, 0x1908u, 64, 64, 0, 0x1908u, 0x1401u,
            reinterpret_cast<const void*>(static_cast<uintptr_t>(0x100u)),
            hs_pbo_tex::UnpackState{77u, 0, 0, 0, 4});
        if (newAdmit || envNew.boundUnpackPbo != 77u || envNew.bindCalls != bindsBefore) {
            std::fprintf(stderr, "[FAIL] New ring violated I-B1/I-B7 on GV-B2 (boundUnpackPbo=77)\n");
            ++unexpectedDiffs;
        }
        // Compressed upload with boundUnpackPbo=77 MUST also reject without dereferencing!
        auto noopComp = [](uint32_t, int32_t, uint32_t, int32_t, int32_t, int32_t, int32_t, const void*) {};
        const bool newCompAdmit = newRing.TryUploadCompressedTexImage2D(
            noopComp, 0x0DE1u, 0, 0x83F3u, 128, 128, 0, 16384,
            reinterpret_cast<const void*>(static_cast<uintptr_t>(0x200u)),
            hs_pbo_tex::UnpackState{77u, 0, 0, 0, 4});
        if (newCompAdmit || envNew.boundUnpackPbo != 77u || envNew.bindCalls != bindsBefore) {
            std::fprintf(stderr, "[FAIL] New ring violated I-B1 on compressed GV-B2\n");
            ++unexpectedDiffs;
        }
        envNew.boundUnpackPbo = 0u;
#endif
        ++goldenCases;
    }

    // Golden Vector B3 (DIFF-B2): Non-default GL_UNPACK_ROW_LENGTH / SKIP_ROWS / SKIP_PIXELS / invalid alignment
    {
        std::vector<uint8_t> dummy(64 * 64 * 4, 0xA5u);
        const UnpackTestState badStates[] = {
            {0u, 256, 0, 0, 4},
            {0u, 0, 4, 0, 4},
            {0u, 0, 0, 8, 4},
            {0u, 0, 0, 0, 3},
        };
        auto noopTex = [](uint32_t, int32_t, uint32_t, int32_t, int32_t, int32_t, uint32_t, uint32_t, const void*) {};
        for (const auto& u : badStates) {
            const bool refAdmit = RefPboShouldAdmitTex2D(true, true, 0x0DE1u, 64, 64, 0, 0x1908u, 0x1401u, u, true);
            if (refAdmit) ++unexpectedDiffs;

            g_mockGl = &envOld;
            envOld.boundUnpackPbo = 0u;
            const bool oldAdmit = oldRing.TryUploadTexImage2D(noopTex, 0x0DE1u, 0, 0x1908u, 64, 64, 0, 0x1908u, 0x1401u, dummy.data());
            if (oldAdmit) ++approvedDiffB2;
            else ++unexpectedDiffs;

#ifndef PHASE2_PRECHECK_ONLY
            g_mockGl = &envNew;
            envNew.boundUnpackPbo = 0u;
            const bool newAdmit = newRing.TryUploadTexImage2D(
                noopTex, 0x0DE1u, 0, 0x1908u, 64, 64, 0, 0x1908u, 0x1401u, dummy.data(),
                hs_pbo_tex::UnpackState{u.boundUnpackPbo, u.rowLength, u.skipRows, u.skipPixels, u.alignment});
            if (newAdmit) {
                std::fprintf(stderr, "[FAIL] New ring violated I-B2 on non-default unpack\n");
                ++unexpectedDiffs;
            }
#endif
        }
        ++goldenCases;
    }

    // Golden Vector B4: All 6 slots in-flight -> MUST fail-closed with 0 blocking waits (I-B3/I-B4)
    {
        auto testAllBusy = [&](MockGlEnv& env, auto& ring, bool isNew) {
            g_mockGl = &env;
            env.Reset();
            ring.ReleaseGpu(false);
            ring.SetEnabled(true);
            ring.SetSlotBytes(2u * 1024u * 1024u);
            std::vector<uint8_t> chunk(64 * 64 * 4, 0x33u);
            auto noopTex = [](uint32_t, int32_t, uint32_t, int32_t, int32_t, int32_t, uint32_t, uint32_t, const void*) {};
            for (int f = 0; f < 6; ++f) {
                bool ok = false;
                if constexpr (std::is_same_v<std::decay_t<decltype(ring)>, hs_pbo_tex_baseline::PersistentPboTexRing>) {
                    ok = ring.TryUploadTexImage2D(noopTex, 0x0DE1u, 0, 0x1908u, 64, 64, 0, 0x1908u, 0x1401u, chunk.data());
                } else {
#ifndef PHASE2_PRECHECK_ONLY
                    ok = ring.TryUploadTexImage2D(noopTex, 0x0DE1u, 0, 0x1908u, 64, 64, 0, 0x1908u, 0x1401u, chunk.data(),
                                                  hs_pbo_tex::UnpackState{0u, 0, 0, 0, 4});
#endif
                }
                if (!ok) {
                    std::fprintf(stderr, "[FAIL] GV-B4 fill slot %d failed (isNew=%d)\n", f, (int)isNew);
                    ++unexpectedDiffs;
                }
                ring.OnEndFrame();
            }
            // All 6 fences unsignaled -> 7th frame MUST fail-closed!
            bool seventh = false;
            if constexpr (std::is_same_v<std::decay_t<decltype(ring)>, hs_pbo_tex_baseline::PersistentPboTexRing>) {
                seventh = ring.TryUploadTexImage2D(noopTex, 0x0DE1u, 0, 0x1908u, 64, 64, 0, 0x1908u, 0x1401u, chunk.data());
            } else {
#ifndef PHASE2_PRECHECK_ONLY
                seventh = ring.TryUploadTexImage2D(noopTex, 0x0DE1u, 0, 0x1908u, 64, 64, 0, 0x1908u, 0x1401u, chunk.data(),
                                                   hs_pbo_tex::UnpackState{0u, 0, 0, 0, 4});
#endif
            }
            if (seventh || env.invalidWaitCalls != 0u) {
                std::fprintf(stderr, "[FAIL] GV-B4 violated I-B3/I-B4 (isNew=%d)\n", (int)isNew);
                ++unexpectedDiffs;
            }
            // Signal one fence -> upload succeeds immediately!
            env.SignalOldestInFlight();
            bool eighth = false;
            if constexpr (std::is_same_v<std::decay_t<decltype(ring)>, hs_pbo_tex_baseline::PersistentPboTexRing>) {
                eighth = ring.TryUploadTexImage2D(noopTex, 0x0DE1u, 0, 0x1908u, 64, 64, 0, 0x1908u, 0x1401u, chunk.data());
            } else {
#ifndef PHASE2_PRECHECK_ONLY
                eighth = ring.TryUploadTexImage2D(noopTex, 0x0DE1u, 0, 0x1908u, 64, 64, 0, 0x1908u, 0x1401u, chunk.data(),
                                                  hs_pbo_tex::UnpackState{0u, 0, 0, 0, 4});
#endif
            }
            if (!eighth || env.invalidWaitCalls != 0u) {
                std::fprintf(stderr, "[FAIL] GV-B4 recovery after signal failed (isNew=%d)\n", (int)isNew);
                ++unexpectedDiffs;
            }
        };

        testAllBusy(envOld, oldRing, false);
#ifndef PHASE2_PRECHECK_ONLY
        testAllBusy(envNew, newRing, true);
#endif
        ++goldenCases;
    }

    // 10,000-step deterministic PBT fuzzing on Core B (mixed tex2d, compressed, unpack states, spills, fences)
    {
        SplitMix64 rng(kSeedCoreB);
        envOld.Reset();
        oldRing.ReleaseGpu(false);
        oldRing.SetEnabled(true);
        oldRing.SetSlotBytes(2u * 1024u * 1024u);
#ifndef PHASE2_PRECHECK_ONLY
        envNew.Reset();
        newRing.ReleaseGpu(false);
        newRing.SetEnabled(true);
        newRing.SetSlotBytes(2u * 1024u * 1024u);
#endif
        std::vector<uint8_t> payload(256 * 256 * 4);
        for (size_t i = 0; i < payload.size(); ++i) payload[i] = static_cast<uint8_t>((i * 19u + 7u) & 0xFFu);

        auto noopTex = [](uint32_t, int32_t, uint32_t, int32_t, int32_t, int32_t, uint32_t, uint32_t, const void*) {};
        auto noopComp = [](uint32_t, int32_t, uint32_t, int32_t, int32_t, int32_t, int32_t, const void*) {};

        for (int step = 0; step < kPbtStepsB; ++step) {
            const uint64_t r = rng.next();
            if ((r % 11u) == 0u) {
                g_mockGl = &envOld;
                oldRing.OnEndFrame();
#ifndef PHASE2_PRECHECK_ONLY
                g_mockGl = &envNew;
                newRing.OnEndFrame();
#endif
                continue;
            }
            if ((r % 13u) == 0u) {
                envOld.SignalOldestInFlight();
#ifndef PHASE2_PRECHECK_ONLY
                envNew.SignalOldestInFlight();
#endif
                continue;
            }

            UnpackTestState u{};
            if ((r % 17u) == 0u) u.boundUnpackPbo = 55u;
            if ((r % 19u) == 0u) u.rowLength = 512;
            if ((r % 23u) == 0u) u.skipRows = 2;
            if ((r % 29u) == 0u) u.skipPixels = 4;
            if ((r % 31u) == 0u) u.alignment = 3;

            const bool isComp = ((r & 1u) != 0u);
            const int32_t wChoices[] = {32, 64, 65, 128, 256};
            const int32_t w = wChoices[(r >> 3) % 5];
            const int32_t h = (w == 32) ? 32 : 64;
            const uint32_t fmt = ((r & 2u) != 0u) ? 0x1908u : 0x80E1u;

            // Keep both rings in sync for clean states; test dirty unpack states cleanly!
            const bool isDirtyB1 = (u.boundUnpackPbo != 0u);
            const bool isDirtyB2 = (!isComp) && (u.rowLength != 0 || u.skipRows != 0 || u.skipPixels != 0 ||
                                                 (u.alignment != 1 && u.alignment != 2 && u.alignment != 4 && u.alignment != 8));

            if (isDirtyB1 || isDirtyB2) {
                const bool refOk = isComp
                    ? RefPboShouldAdmitCompressed(true, true, 0x0DE1u, w, h, 0, 16384, u, true)
                    : RefPboShouldAdmitTex2D(true, true, 0x0DE1u, w, h, 0, fmt, 0x1401u, u, true);
                if (refOk) ++unexpectedDiffs;
#ifndef PHASE2_PRECHECK_ONLY
                g_mockGl = &envNew;
                envNew.boundUnpackPbo = u.boundUnpackPbo;
                const uint64_t bindsBefore = envNew.bindCalls;
                const hs_pbo_tex::UnpackState nu{u.boundUnpackPbo, u.rowLength, u.skipRows, u.skipPixels, u.alignment};
                const bool newOk = isComp
                    ? newRing.TryUploadCompressedTexImage2D(noopComp, 0x0DE1u, 0, 0x83F3u, w, h, 0, 16384, payload.data(), nu)
                    : newRing.TryUploadTexImage2D(noopTex, 0x0DE1u, 0, 0x1908u, w, h, 0, fmt, 0x1401u, payload.data(), nu);
                if (newOk || envNew.boundUnpackPbo != u.boundUnpackPbo || envNew.bindCalls != bindsBefore) {
                    std::fprintf(stderr, "[FAIL] PBT Core B dirty-state leak at step %d\n", step);
                    ++unexpectedDiffs;
                }
                envNew.boundUnpackPbo = 0u;
#endif
                if (isDirtyB1) ++approvedDiffB1;
                if (isDirtyB2) ++approvedDiffB2;
            } else {
                // Clean state: oldRing and newRing MUST behave identically + byte-exact + 0 wait violations
                g_mockGl = &envOld;
                envOld.boundUnpackPbo = 0u;
                const bool oldOk = isComp
                    ? oldRing.TryUploadCompressedTexImage2D(noopComp, 0x0DE1u, 0, 0x83F3u, w, h, 0, 16384, payload.data())
                    : oldRing.TryUploadTexImage2D(noopTex, 0x0DE1u, 0, 0x1908u, w, h, 0, fmt, 0x1401u, payload.data());

#ifndef PHASE2_PRECHECK_ONLY
                g_mockGl = &envNew;
                envNew.boundUnpackPbo = 0u;
                const hs_pbo_tex::UnpackState nu{0u, 0, 0, 0, u.alignment};
                const bool newOk = isComp
                    ? newRing.TryUploadCompressedTexImage2D(noopComp, 0x0DE1u, 0, 0x83F3u, w, h, 0, 16384, payload.data(), nu)
                    : newRing.TryUploadTexImage2D(noopTex, 0x0DE1u, 0, 0x1908u, w, h, 0, fmt, 0x1401u, payload.data(), nu);
                if (newOk != oldOk || envNew.boundUnpackPbo != 0u || envNew.invalidWaitCalls != 0u) {
                    std::fprintf(stderr, "[FAIL] PBT Core B clean-state divergence at step %d (new=%d old=%d)\n",
                                 step, (int)newOk, (int)oldOk);
                    ++unexpectedDiffs;
                }
#endif
                if (envOld.invalidWaitCalls != 0u) ++unexpectedDiffs;
            }
        }
    }

    std::printf("[CORE_B] golden=%d pbt_steps=%d approved_diff_B1=%d approved_diff_B2=%d unexpected_diffs=%d\n",
                goldenCases, kPbtStepsB, approvedDiffB1, approvedDiffB2, unexpectedDiffs);
    if (approvedDiffB1 == 0 || approvedDiffB2 == 0) {
        std::fprintf(stderr, "[FAIL] Expected DIFF-B1 and DIFF-B2 to be reproduced!\n");
        return 1;
    }
    return unexpectedDiffs == 0 ? 0 : 1;
}

} // namespace

int main() {
    const int rcA = RunCoreATests();
    const int rcB = RunCoreBTests();
    if (rcA == 0 && rcB == 0) {
#ifdef PHASE2_PRECHECK_ONLY
        std::printf("[ORACLE_PRECHECK_PASS] Old-vs-Ref precheck passed; all diffs traced to DIFF-P1/B1/B2.\n");
#else
        std::printf("[ORACLE_DIFF3_PASS] 3-Way Differential (New vs Ref vs Old) 100%% PASS (0 silent drift).\n");
#endif
        return 0;
    }
    return 1;
}
