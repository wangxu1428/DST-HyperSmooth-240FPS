#pragma once
// =============================================================================
// FROZEN READ-ONLY BASELINE SNAPSHOT (Phase 2) — Core A: Frame Pacer
// Extracted verbatim from native_plugin/dinput8.cpp:L4959-L5087
// HEAD: d621ffbb1df30a34a8b322633c0893d566173fdb (working tree pre-refactor)
// DO NOT MODIFY AFTER ENVELOPE LOCK.
// =============================================================================

#include <algorithm>
#include <cstdint>

namespace hs_pacer_baseline {

struct PacerState {
    int64_t nextDeadlineQpc = 0;
    double  spinMarginUs    = 950.0;
};

struct PacerStepResult {
    int64_t deadlineQpc   = 0;
    bool    active        = false;
    bool    wouldCoarseSleep = false;
    double  wantSleepUs   = 0.0;
    double  remUs         = 0.0;
};

inline PacerStepResult StepDeadline(PacerState& st,
                                    int32_t fps,
                                    float flTargetSec,
                                    int64_t flStartQpc,
                                    int64_t nowQpc,
                                    int64_t qpcFreq,
                                    bool rtssEnabled) noexcept {
    PacerStepResult out{};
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
            if (st.nextDeadlineQpc == 0) {
                st.nextDeadlineQpc = baseStart + targetTicks;
            } else {
                st.nextDeadlineQpc += targetTicks;
            }
            if (nowQpc >= st.nextDeadlineQpc) {
                st.nextDeadlineQpc = nowQpc;
            } else if ((st.nextDeadlineQpc - nowQpc) > (targetTicks + (targetTicks >> 2))) {
                // Legacy clamp from dinput8.cpp:L4983-L4984
                int64_t clamped = baseStart + targetTicks;
                st.nextDeadlineQpc = (clamped > nowQpc + targetTicks) ? (nowQpc + targetTicks) : clamped;
            }
            out.active = true;
            out.deadlineQpc = st.nextDeadlineQpc;
            out.remUs = static_cast<double>(st.nextDeadlineQpc - nowQpc) * qpcToUs;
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

inline void UpdateSpinMargin(PacerState& st, double overshootUs) noexcept {
    if (overshootUs > -50.0 && overshootUs < 6000.0) {
        if (overshootUs > st.spinMarginUs * 0.65) {
            st.spinMarginUs = st.spinMarginUs * 0.45 + (overshootUs * 1.40 + 200.0) * 0.55;
        } else {
            double targetMargin = std::max(550.0, overshootUs * 1.45 + 250.0);
            st.spinMarginUs = st.spinMarginUs * 0.96 + targetMargin * 0.04;
        }
        if (st.spinMarginUs < 500.0) st.spinMarginUs = 500.0;
        if (st.spinMarginUs > 1950.0) st.spinMarginUs = 1950.0;
    }
}

} // namespace hs_pacer_baseline
