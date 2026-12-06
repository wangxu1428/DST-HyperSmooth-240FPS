#pragma once
// =============================================================================
// HyperCore Server Network-Tick Policy (header-only, deterministic, NO windows.h)
// =============================================================================
// Pure decision table for Server NetworkTickRate management:
//   Disabled : never touch the engine rate (admin owns cluster.ini)
//   Legacy15 : restore vanilla 15Hz whenever the SimTick drops back to 30
//   Fast30   : 30Hz fast-dispatch (U=30(1)) instead of vanilla 15Hz
//
// 60Hz SimTick always upgrades a VANILLA default rate (0/15) to 60Hz, but must
// never overwrite an explicit admin value (20/30/60 in cluster.ini) and must
// restore the pre-60 rate exactly when leaving 60Hz mode.
// =============================================================================

#include <cstdint>

namespace hc_net_tick {

enum class Mode : int { Disabled = 0, Legacy15 = 15, Fast30 = 30 };

inline Mode ParseMode(int iniValue) noexcept {
    if (iniValue <= 0) return Mode::Disabled;
    if (iniValue <= 15) return Mode::Legacy15;
    return Mode::Fast30;
}

inline const char* ModeName(Mode m) noexcept {
    switch (m) {
        case Mode::Disabled: return "disabled";
        case Mode::Legacy15: return "legacy15";
        case Mode::Fast30:   return "fast30";
    }
    return "fast30";
}

// Vanilla DST ships tick_rate 15 (or 0 = "engine default"). Both are
// "unconfigured by the admin" and therefore safe for us to upgrade.
inline bool IsVanillaDefaultRate(uint32_t rate) noexcept {
    return rate == 0u || rate == 15u;
}

struct State {
    uint32_t savedPre60Rate = 0;
    bool     hasSavedPre60  = false;
    bool     synced60       = false;
    // True when the CURRENT 30Hz rate was written by us (the Fast30 15Hz->30Hz
    // upgrade), as opposed to an explicit admin cluster.ini tick_rate=30. Only our
    // own managed 30 may be upgraded to 60 when the SimTick switches to 60Hz;
    // an admin-chosen 30 is always preserved.
    bool     fast30Applied  = false;
};

struct Decision {
    uint32_t desiredRate = 0;
    bool     shouldWrite = false;
    bool     synced60    = false;
    State    next{};
};

inline Decision Decide(uint32_t curRate, int simHz, Mode mode, const State& state) noexcept {
    // 1) Admin disabled management -> never touch the engine rate.
    if (mode == Mode::Disabled) {
        return Decision{ curRate, false, state.synced60, state };
    }

    // 2) 60Hz SimTick: snapshot the pre-60 rate once, upgrade vanilla default -> 60.
    //    A 30Hz rate that WE upgraded from a vanilla default (fast30Applied) counts as
    //    "not admin-configured", so 30->60 still upgrades to U=60; an explicit admin
    //    cluster.ini tick_rate=30 is preserved.
    if (simHz == 60) {
        State next = state;
        const bool managed30 = state.fast30Applied && curRate == 30u;
        const bool upgradable = IsVanillaDefaultRate(curRate) || managed30;
        if (!next.hasSavedPre60) {
            next.savedPre60Rate = IsVanillaDefaultRate(curRate) ? 15u : curRate;
            next.hasSavedPre60  = true;
        }
        const uint32_t desired = upgradable ? 60u : curRate;
        next.synced60 = true;
        return Decision{ desired, desired != curRate, true, next };
    }

    // 3) Any other SimTick (30): restore the exact pre-60 rate. In Fast30 mode a
    //    vanilla default must become 30Hz (never fall back to vanilla 15Hz).
    uint32_t base = state.hasSavedPre60 ? state.savedPre60Rate : curRate;
    bool upgraded = false;
    if (mode == Mode::Fast30 && IsVanillaDefaultRate(base)) {
        base = 30u;
        upgraded = true;
    }
    State next = state;
    next.hasSavedPre60  = false;
    next.savedPre60Rate = 0;
    next.synced60       = false;
    // Remember that the current 30Hz rate is ours (upgradeable to 60 later); an
    // admin-chosen 30 is never marked managed and therefore never overwritten.
    next.fast30Applied = (mode == Mode::Fast30) && (upgraded || (base == 30u && state.fast30Applied));
    return Decision{ base, base != curRate, false, next };
}

} // namespace hc_net_tick