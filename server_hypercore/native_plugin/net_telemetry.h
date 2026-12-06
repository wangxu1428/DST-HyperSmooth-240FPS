#pragma once
// =============================================================================
// HyperCore Server MSPT Rolling-Window Telemetry (header-only, deterministic)
// =============================================================================
// Pure POD math: NO windows.h, NO allocation, NO logging, NO atomics ->
// standalone unit-testable (tools/test_redteam_server.cpp) and safe under an
// external SRWLOCK (writer = sim thread, readers = HTTP/Lua/RCON threads).
// =============================================================================

#include <cstdint>
#include <algorithm>

namespace hc_telemetry {

enum OverloadLevel : int { kGreen = 0, kYellow = 1, kRed = 2 };

struct Thresholds {
    float ema_warn_ms;
    float p95_warn_ms;
    float ema_red_ms;
    float p95_red_ms;
};

// Budget = 1000 / sim_hz ms (33.333ms @30Hz, 16.667ms @60Hz).
inline Thresholds MakeThresholds(float budget_ms) noexcept {
    Thresholds t;
    t.ema_warn_ms = 0.87f * budget_ms;
    t.p95_warn_ms = 0.96f * budget_ms;
    t.ema_red_ms  = 1.20f * budget_ms;
    t.p95_red_ms  = 1.44f * budget_ms;
    return t;
}

class TickWindow {
public:
    static constexpr int   kCapacity = 64;
    static constexpr float kEmaAlpha = 0.2f;

    // Ring buffer of the newest kCapacity tick durations + seeded EMA.
    void Push(float tick_ms) noexcept {
        if (!(tick_ms >= 0.0f)) tick_ms = 0.0f; // NaN / negative -> 0 (fail-safe)
        ring_[pos_] = tick_ms;
        pos_ = (pos_ + 1) % kCapacity;
        if (filled_ < kCapacity) ++filled_;
        ema_ = (filled_ == 1) ? tick_ms : (ema_ + kEmaAlpha * (tick_ms - ema_));
    }

    void Reset() noexcept {
        for (int i = 0; i < kCapacity; ++i) ring_[i] = 0.0f;
        pos_ = 0;
        filled_ = 0;
        ema_ = 0.0f;
    }

    int Count() const noexcept { return filled_; }

    float EmaMs() const noexcept { return (filled_ > 0) ? ema_ : 0.0f; }

    // Nearest-rank P95 over the newest samples; 0 when empty.
    float P95Ms() const noexcept {
        if (filled_ <= 0) return 0.0f;
        float tmp[kCapacity];
        for (int i = 0; i < filled_; ++i) tmp[i] = ring_[i];
        std::sort(tmp, tmp + filled_);
        const int rank = (95 * filled_ + 99) / 100; // ceil(0.95 * n) without <cmath>
        const int idx = (rank < 1) ? 0 : ((rank > filled_) ? (filled_ - 1) : (rank - 1));
        return tmp[idx];
    }

    // Mean-based effective tick rate over the window; 0 when empty or mean <= 0.
    float EffectiveHz() const noexcept {
        if (filled_ <= 0) return 0.0f;
        float sum = 0.0f;
        for (int i = 0; i < filled_; ++i) sum += ring_[i];
        const float mean = sum / static_cast<float>(filled_);
        if (!(mean > 0.0f)) return 0.0f;
        return 1000.0f / mean;
    }

    int Classify(const Thresholds& t) const noexcept {
        const float ema = EmaMs();
        const float p95 = P95Ms();
        if (ema > t.ema_red_ms || p95 > t.p95_red_ms) return kRed;
        if (ema > t.ema_warn_ms || p95 > t.p95_warn_ms) return kYellow;
        return kGreen;
    }

private:
    float ring_[kCapacity]{};
    int   pos_    = 0;
    int   filled_ = 0;
    float ema_    = 0.0f;
};

} // namespace hc_telemetry