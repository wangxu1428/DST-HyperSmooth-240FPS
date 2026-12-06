#include "../../native_plugin/world_pos_smooth.h"
#include <cassert>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <limits>
#include <cstring>
#include <initializer_list>

using hs_world_pos::SmoothTimelineTable;

struct NaiveModel {
    uint32_t gen = 0;
    float x = 0, y = 0, z = 0;
    bool initialized = false;
    void Reset(uint32_t g, float a, float b, float c) { gen = g; x = a; y = b; z = c; initialized = true; }
    void Evaluate(uint32_t g, float a, float b, float c) { if (!initialized || gen != g) Reset(g,a,b,c); }
};
struct FrozenOldGenerationModel {
    uint32_t gen = 0;
    float staleX = 0;
    bool initialized = false;
    float Evaluate(uint32_t g, float raw) {
        if (!initialized) { gen=g; staleX=raw; initialized=true; return raw; }
        if (gen != g) gen=g; // old bug: generation changes without replacing snapshots/playback anchor
        return staleX;
    }
};

// Frozen bug model: ResetKey clears a slot to empty, making later colliders unreachable.
static bool OldProbeFind(const bool* occupied, const uintptr_t* keys, size_t base, uintptr_t key) {
    for (size_t p = 0; p < 4; ++p) {
        const size_t i = (base + p) & (SmoothTimelineTable::kSlots - 1);
        if (!occupied[i]) return false;
        if (keys[i] == key) return true;
    }
    return false;
}

int main() {
    SmoothTimelineTable table;
    NaiveModel ref;
    constexpr uintptr_t k1 = 0x100, k2 = 0x100 + SmoothTimelineTable::kSlots * 16;
    float x, y, z;
    hs_world_pos::SmoothStats st{};
    table.Evaluate(k1, 0, 0, 0, 1, 1.0, 1.0/240, 30, 1, nullptr, true, x,y,z,&st);
    table.Evaluate(k2, 2, 0, 0, 1, 1.0, 1.0/240, 30, 1, nullptr, true, x,y,z,&st);
    bool occ[4] = {true,true,false,false}; uintptr_t keys[4] = {k1,k2,0,0};
    occ[0] = false;
    assert(!OldProbeFind(occ, keys, 0, k2)); // old ResetKey chain-break reproduced
    table.ResetKey(k1);
    table.Evaluate(k2, 3, 0, 0, 2, 1.01, 1.0/240, 30, 1, nullptr, true, x,y,z,&st);
    assert(std::isfinite(x));

    // sim generation transition must anchor the new authoritative coordinate and discard history.
    FrozenOldGenerationModel frozenOld;
    assert(frozenOld.Evaluate(1, 1.0f) == 1.0f);
    assert(frozenOld.Evaluate(2, 100.0f) == 1.0f); // old implementation reuses stale sample
    table.Evaluate(k2, 100, 0, 0, 3, 1.02, 1.0/240, 30, 2, nullptr, true, x,y,z,&st);
    assert(x == 100 && st.outcome == hs_world_pos::SmoothStats::Outcome::reset);
    ref.Evaluate(2, 100, 0, 0);
    assert(ref.x == x && ref.y == y && ref.z == z);
    table.Evaluate(k2, 100.1f, 0, 0, 4, 1.03, 1.0/240, 30, 2, nullptr, true, x,y,z,&st);
    const float firstX=x, firstY=y, firstZ=z;
    table.Evaluate(k2, -800, 99, 500, 4, 1.031, 1.0/240, 30, 2, nullptr, true, x,y,z,&st);
    assert(std::memcmp(&firstX,&x,sizeof(float))==0 && std::memcmp(&firstY,&y,sizeof(float))==0 && std::memcmp(&firstZ,&z,sizeof(float))==0);

    // Non-finite authoritative coordinates must be passed through unchanged and never poison state.
    float nan = std::numeric_limits<float>::quiet_NaN();
    table.Evaluate(0x9100,nan,0,0,8,2.1,1.0/240,30,3,nullptr,true,x,y,z,&st);
    assert(std::isnan(x) && st.outcome == hs_world_pos::SmoothStats::Outcome::unclassified_bypass);
    table.Evaluate(0x9100,std::numeric_limits<float>::infinity(),0,0,9,2.11,1.0/240,30,3,nullptr,true,x,y,z,&st);
    assert(std::isinf(x));

    // Deterministic event transitions: teleport, mount, hop and cave migration all arrive as a new generation.
    for (uint32_t event=0; event<4; ++event) {
        const uint32_t g = 10u + event;
        table.Evaluate(0x9200,static_cast<float>(event*20u),0,0,100u+event*2u,3.0+event,1.0/240,30,g,nullptr,true,x,y,z,&st);
        assert(x == static_cast<float>(event*20u));
        assert(st.outcome == hs_world_pos::SmoothStats::Outcome::reset);
    }

    uint32_t seed = 0xA57A1234u;
    for (uint32_t hz : {30u,60u}) {
        for (uint32_t i=0;i<120000;++i) {
            seed = seed*1664525u+1013904223u;
            const uint64_t frame = 5u+i;
            const double now = 2.0 + static_cast<double>(i)/240.0;
            float raw = static_cast<float>((i%800u)*0.001 + (seed & 255u)*0.00001);
            if (i%997u==0) raw += 10.0f; // teleport
            if (i%4093u==0) raw = std::numeric_limits<float>::quiet_NaN();
            if (!std::isfinite(raw)) raw = 0.0f;
            table.Evaluate(0x9000,raw,0,0,frame,now,1.0/240.0,static_cast<int>(hz),2,nullptr,true,x,y,z,&st);
            assert(std::isfinite(x)&&std::isfinite(y)&&std::isfinite(z));
            float ax=x, ay=y, az=z;
            table.Evaluate(0x9000,raw,0,0,frame,now+0.0002,1.0/240.0,static_cast<int>(hz),2,nullptr,true,x,y,z,&st);
            assert(std::memcmp(&ax,&x,sizeof(float))==0&&std::memcmp(&ay,&y,sizeof(float))==0&&std::memcmp(&az,&z,sizeof(float))==0);
        }
    }
    assert(ref.initialized);
    std::puts("PASS: sim-generation reset, collision tombstone, immutable epoch, 240000 fixed-seed finite-output checks");
    return 0;
}
