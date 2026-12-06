#pragma once
#include <algorithm>
#include <cstdint>

namespace hs_pacer {

struct PacerState {
    int64_t nextDeadlineQpc = 0;
    double spinMarginUs = 950.0;
};

struct PacerStepResult {
    int64_t deadlineQpc = 0;
    bool active = false;
    bool wouldCoarseSleep = false;
    double wantSleepUs = 0.0;
    double remUs = 0.0;
};

inline PacerStepResult StepDeadline(PacerState& st, int32_t fps, float flTargetSec,
                                    int64_t flStartQpc, int64_t nowQpc,
                                    int64_t qpcFreq, bool rtssEnabled) noexcept {
    PacerStepResult out{};
    const double qpcToUs = 1000000.0 / static_cast<double>(qpcFreq);
    float targetSec = flTargetSec;
    if (fps == 0) targetSec = 0.0f;
    else if (fps > 0 && fps != 60) targetSec = 1.0f / static_cast<float>(fps);

    if (!(targetSec > 0.0005f && targetSec < 0.5f)) {
        st.nextDeadlineQpc = 0;
        out.deadlineQpc = nowQpc;
        return out;
    }

    const int64_t targetTicks = static_cast<int64_t>(
        static_cast<double>(targetSec) * static_cast<double>(qpcFreq) + 0.5);
    const int64_t baseStart = (flStartQpc > 0 && flStartQpc <= nowQpc) ? flStartQpc : nowQpc;
    out.active = true;
    if (rtssEnabled) {
        int64_t cand = st.nextDeadlineQpc == 0 ? baseStart + targetTicks
                                               : st.nextDeadlineQpc + targetTicks;
        if (nowQpc >= cand) cand = nowQpc;
        else if ((cand - nowQpc) > (targetTicks + (targetTicks >> 2))) {
            int64_t clamped = baseStart + targetTicks;
            if (clamped < nowQpc) clamped = nowQpc;
            if (clamped > nowQpc + targetTicks) clamped = nowQpc + targetTicks;
            cand = clamped;
        }
        st.nextDeadlineQpc = cand;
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
        out.deadlineQpc = baseStart + targetTicks;
        out.remUs = static_cast<double>(out.deadlineQpc - nowQpc) * qpcToUs;
        out.wouldCoarseSleep = out.remUs > 2000.0;
        out.wantSleepUs = out.wouldCoarseSleep ? 1000.0 : 0.0;
        st.nextDeadlineQpc = 0;
    }
    return out;
}

inline void UpdateSpinMargin(PacerState& st, double overshootUs) noexcept {
    if (overshootUs > -50.0 && overshootUs < 6000.0) {
        if (overshootUs > st.spinMarginUs * 0.65) {
            st.spinMarginUs = st.spinMarginUs * 0.45 + (overshootUs * 1.40 + 200.0) * 0.55;
        } else {
            const double targetMargin = std::max(550.0, overshootUs * 1.45 + 250.0);
            st.spinMarginUs = st.spinMarginUs * 0.96 + targetMargin * 0.04;
        }
        st.spinMarginUs = std::clamp(st.spinMarginUs, 500.0, 1950.0);
    }
}

} // namespace hs_pacer
