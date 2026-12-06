#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <atomic>
#include <cstdio>
#include <cstdlib>
#include <new>
#include <vector>
#include <cmath>
#include <cstdint>
#include <limits>
#include <algorithm>

#include "../native_plugin/hardware_tier.h"
#include "../native_plugin/elastic_pool.h"
#include "../native_plugin/vb_pool.h"
#include "../native_plugin/ui_batcher.h"
#include "../native_plugin/world_shadow_engine.h"
#include "../native_plugin/look_matcher.h"

// Expose only resource cleanup/geometry internals to assert exact lifecycle effects.
#define private public
#include "../native_plugin/water_reflection_engine.h"
#include "../native_plugin/combat_impact.h"
#undef private
#include "../native_plugin/fast_astar.h"

namespace {
std::atomic<uint64_t> g_allocations{0};
struct MockGl { uint32_t next = 1; uint32_t deletes = 0; };
MockGl* g_gl = nullptr;
void WINAPI GenBuffers(int32_t n, uint32_t* ids) { for (int32_t i=0;i<n;++i) ids[i]=g_gl->next++; }
void WINAPI BindBuffer(uint32_t, uint32_t) {}
void WINAPI BufferData(uint32_t, ptrdiff_t, const void*, uint32_t) {}
void WINAPI BufferSubData(uint32_t, ptrdiff_t, ptrdiff_t, const void*) {}
void WINAPI DeleteBuffers(int32_t n, const uint32_t*) { g_gl->deletes += static_cast<uint32_t>(n); }
void* WINAPI MapBufferRange(uint32_t, ptrdiff_t, ptrdiff_t, uint32_t) { return nullptr; }
uint8_t WINAPI UnmapBuffer(uint32_t) { return 0; }
void OnDelete(uint32_t, void*) {}
void WINAPI DeleteTextures(int32_t, const uint32_t*) {}

#define CHECK(c, msg) do { if (!(c)) { std::printf("[FAIL] %s\n", msg); return false; } } while (0)

bool TestElasticPbt() {
    using namespace hs_elastic_pool;
    size_t bytes = 1u;
    CHECK(SafeComputeAllocationBytes(42u, 16u, bytes) && bytes == 672u, "safe allocation size arithmetic");
    bytes = 9u;
    CHECK(!SafeComputeAllocationBytes((std::numeric_limits<size_t>::max() / 2u) + 1u, 2u, bytes) && bytes == 0u, "allocation size overflow rejected");
    CHECK(SafeComputeAllocationBytes(0u, std::numeric_limits<size_t>::max(), bytes) && bytes == 0u, "zero allocation size safe");
    ElasticControllerState s{};
    ElasticControllerConfig cfg{3u, 5u};
    uint32_t rng = 0x91e10da5u;
    for (uint32_t i=0;i<100000u;++i) {
        rng ^= rng << 13; rng ^= rng >> 17; rng ^= rng << 5;
        const uint8_t pressure = static_cast<uint8_t>((rng >> 8) % 3u);
        const uint8_t old = s.pressureLevel;
        const bool trim = AdvanceElasticController(s, pressure, (rng & 3u) == 0u, cfg);
        CHECK(s.pressureLevel <= kPressureTight, "pressure bounded");
        CHECK(s.telemetry.allocatedBytes <= UINT64_MAX, "telemetry remains representable");
        if (pressure > old) CHECK(s.pressureLevel == pressure && !trim, "pressure escalation is immediate");
        if (trim) CHECK(s.phase == ElasticControllerPhase::SafeTrim && pressure < old, "trim only after safe hysteresis");
    }
    ElasticControllerState deterministic{};
    CHECK(!AdvanceElasticController(deterministic, kPressureTight, true, cfg), "grow pending doesn't trim");
    CHECK(deterministic.phase == ElasticControllerPhase::GrowPending, "grow pending state");
    ElasticHostSnapshot snap{};
    deterministic.pressureLevel = kPressureAbundant;
    snap.availRamMb = 16000u; snap.vramBudgetMb = 1000.0f; snap.vramUsedMb = 600.0f;
    CHECK(SampleElasticPressure(deterministic, snap) == kPressureAbundant, "abundant entry threshold is separated");
    deterministic.pressureLevel = kPressureModerate;
    CHECK(SampleElasticPressure(deterministic, snap) == kPressureModerate, "moderate exit hysteresis band holds");
    deterministic.pressureLevel = kPressureTight;
    snap.vramUsedMb = 750.0f;
    CHECK(SampleElasticPressure(deterministic, snap) == kPressureTight, "tight hysteresis band holds under pressure");
    snap.vramUsedMb = 700.0f;
    CHECK(SampleElasticPressure(deterministic, snap) == kPressureModerate, "tight pressure exits below its lower threshold");
    snap.vramUsedMb = 810.0f;
    CHECK(SampleElasticPressure(deterministic, snap) == kPressureTight, "tight enter threshold escalates");
    return true;
}

bool TestVbTrim() {
    using namespace hs_vb_pool;
    MockGl mock{}; g_gl = &mock;
    VbPool p;
    GlBufferOps ops{};
    ops.glGenBuffers = GenBuffers; ops.glBindBuffer = BindBuffer;
    ops.glBufferData = BufferData; ops.glBufferSubData = BufferSubData;
    ops.glDeleteBuffers = DeleteBuffers; ops.glMapBufferRange = MapBufferRange;
    ops.glUnmapBuffer = UnmapBuffer; ops.onInvalidateBuffer = OnDelete;
    p.SetOps(ops);
    p.SetLimits(1u << 20, 16u, 1000u);
    uint32_t id = 0;
    CHECK(p.AcquireAndUpload(kGlArrayBuffer, kGlStreamDraw, 1024u, nullptr, false, id) && id, "pool allocate");
    CHECK(p.TryRecycle(id), "pool recycle");
    for (int i=0;i<6;++i) p.OnEndFrame();
    auto before = p.GetStats();
    CHECK(before.pooledCount == 1u && before.activeCount == 0u, "recycled entry becomes ready");
    uint32_t activeId = 0;
    CHECK(p.AcquireAndUpload(kGlArrayBuffer, kGlStreamDraw, 2048u, nullptr, false, activeId) && activeId, "second buffer remains active");
    p.SetLimits(0u, 0u, 1000u);
    CHECK(p.TrimExcessReady(0u) == 0u, "zero drop budget");
    CHECK(p.TrimExcessReady(1u) == 1u, "bounded trim removes ready entry");
    auto after = p.GetStats();
    CHECK(after.pooledCount == 0u && after.pooledBytes == 0u && after.activeCount == 1u && mock.deletes == 1u, "trim deletes Ready while preserving active buffer");
    return true;
}

bool TestUiLazyStorage() {
    const uint64_t beforeCtor = g_allocations.load(std::memory_order_relaxed);
    hs_ui_batch::UiBatcher b;
    CHECK(g_allocations.load(std::memory_order_relaxed) == beforeCtor, "UiBatcher construction is allocation-free");
    CHECK(b.EnsureStorage(), "UiBatcher storage prewarm");
    const uint64_t before = g_allocations.load(std::memory_order_relaxed);
    for (int i=0;i<10000;++i) CHECK(b.EnsureStorage(), "idempotent EnsureStorage");
    CHECK(g_allocations.load(std::memory_order_relaxed) == before, "steady EnsureStorage does not allocate");
    return true;
}

bool TestWaterTextureCacheInvalidation() {
    hs_water_refl::WaterReflectionEngine water;
    hs_gl_cache::ThreadState cache{};
    water.ops_.glDeleteTextures = DeleteTextures;
    water.cacheState_ = &cache;
    water.tex_[0] = 77u;
    water.ready_ = true;
    cache.boundTex2D[hs_water_refl::kReflTexUnit] = 77u;
    water.DestroyFboResources();
    CHECK(cache.boundTex2D[hs_water_refl::kReflTexUnit] == hs_gl_cache::kInvalidId, "deleted reflection texture invalidates unit-12 mirror");
    CHECK(!water.ready_ && water.tex_[0] == 0u, "reflection storage released");
    return true;
}

bool TestCombatGeometry() {
    hs_combat::CombatVfxRenderer r;
    r.verts_.reserve(hs_combat::kVfxVertexCapacity);
    const hs_combat::VfxVertex v{};
    for (uint32_t i=0;i<848u;++i) r.PushQuad(v,v,v,v);
    CHECK(r.verts_.size() == 5088u, "all fixed-pool max vertices fit");
    CHECK(r.GeometryOverflowCount() == 0u, "no overflow at geometric upper bound");
    r.verts_.clear();
    r.verts_.resize(r.verts_.capacity() - 4u);
    const size_t old = r.verts_.size();
    r.PushQuad(v,v,v,v);
    CHECK(r.verts_.size() == old, "quad is atomic when fewer than six slots remain");
    CHECK(r.GeometryOverflowCount() == 1u, "atomic rejection observable");
    return true;
}

struct Graph { std::vector<fast_astar::NeighborEntry> edges[5]; };
void ReserveNeighbors(fast_astar::MsvcNeighborVec* v, uint64_t n) {
    auto* p = static_cast<fast_astar::NeighborEntry*>(std::malloc(sizeof(fast_astar::NeighborEntry) * n));
    v->begin=p; v->end=p; v->cap=p+n;
}
void Neighbors(void* ctx, const fast_astar::TileCoord* pos, fast_astar::MsvcNeighborVec* out) {
    auto& g=*static_cast<Graph*>(ctx); const auto& src=g.edges[pos->x];
    for (const auto& e:src) { *out->end++=e; }
}
float Heuristic(void*, const fast_astar::TileCoord* p) { return 0.5f * static_cast<float>(4-p->x); }
void ClearPath(void* p) { static_cast<std::vector<fast_astar::TileCoord>*>(p)->clear(); }
void PushPath(void* p, const fast_astar::TileCoord* c) { static_cast<std::vector<fast_astar::TileCoord>*>(p)->push_back(*c); }
void FreeMem(void* p) { std::free(p); }

bool TestAStar() {
    using namespace fast_astar;
    SearchState zero;
    zero.Init({0,0,0}, 0.0f);
    int32_t status=7; uint32_t expanded=9;
    EngineCallbacks cb{};
    CHECK(zero.Step(nullptr,{0,0,0},0u,cb,nullptr,status,&expanded)==0u && expanded==0u && status==0, "maxSteps zero output");
    Graph g{};
    auto add=[&](int a,int b,float c){ g.edges[a].push_back({c,{0,b,0}}); };
    add(0,1,1); add(0,2,2); add(1,3,1); add(2,3,3); add(3,4,1);
    cb.reserveNeighbors=ReserveNeighbors; cb.getNeighborsNormal=Neighbors; cb.getNeighborsType2=Neighbors;
    cb.heuristic=Heuristic; cb.clearPath=ClearPath; cb.pushPathNode=PushPath; cb.freeMem=FreeMem;
    const TileCoord start{0,0,0};
    SearchState astar; astar.Init(start,Heuristic(nullptr,&start));
    std::vector<TileCoord> path; uint32_t steps=0;
    for (int i=0;i<8 && status!=1;++i) astar.Step(&g,{0,4,0},1u,cb,&path,status,&steps);
    CHECK(status==1 && !path.empty() && path.front().x==4 && path.back().x==0, "A* returns complete goal-to-start path");
    CHECK(path.size()==4u && path[1].x==3 && path[2].x==1, "deterministic optimal graph route");
    float dist[5] = {0.0f, INFINITY, INFINITY, INFINITY, INFINITY};
    int parent[5] = {-1,-1,-1,-1,-1};
    bool done[5] = {};
    for (int iter=0;iter<5;++iter) {
        int u=-1;
        for (int i=0;i<5;++i) if (!done[i] && (u<0 || dist[i]<dist[u])) u=i;
        if (u<0 || !std::isfinite(dist[u])) break;
        done[u]=true;
        for (const auto& e:g.edges[u]) if (dist[e.pos.x] > dist[u]+e.cost) {
            dist[e.pos.x]=dist[u]+e.cost; parent[e.pos.x]=u;
        }
    }
    std::vector<int> dijkstraPath;
    for (int at=4;at>=0;at=parent[at]) { dijkstraPath.push_back(at); if (at==0) break; }
    CHECK(dijkstraPath.size()==path.size(), "Dijkstra path length matches");
    for (size_t i=0;i<path.size();++i) CHECK(path[i].x==dijkstraPath[i], "A* full path matches Dijkstra reference");
    return true;
}

bool TestCdl() {
    using namespace hs_look_match;
    uint32_t rng=0x9e3779b9u;
    for (uint32_t i=0;i<10000u;++i) {
        ParamVector p{};
        for (int j=0;j<kParamCount;++j) {
            rng ^= rng << 13; rng ^= rng >> 17; rng ^= rng << 5;
            const auto& spec=kCapabilityWhitelist[j];
            const float t=static_cast<float>(rng & 0xffffu)/65535.0f;
            p.v[j]=spec.minVal+t*(spec.maxVal-spec.minVal);
        }
        EnforceZeroMeanCdl(p);
        for (int j=0;j<kParamCount;++j) CHECK(std::isfinite(p.v[j]) && p.v[j]>=kCapabilityWhitelist[j].minVal-1e-6f && p.v[j]<=kCapabilityWhitelist[j].maxVal+1e-6f, "CDL result bounded");
        CHECK(std::fabs(p.v[kP_SlopeR]+p.v[kP_SlopeG]+p.v[kP_SlopeB]-3.0f)<2e-5f, "slope sum target");
        CHECK(std::fabs(p.v[kP_OffsetR]+p.v[kP_OffsetG]+p.v[kP_OffsetB])<2e-5f, "offset sum target");
        CHECK(std::fabs(p.v[kP_PowerR]+p.v[kP_PowerG]+p.v[kP_PowerB]-3.0f)<2e-5f, "power sum target");
    }
    return true;
}
}

void* operator new(std::size_t n) { g_allocations.fetch_add(1, std::memory_order_relaxed); if (void* p=std::malloc(n?n:1)) return p; throw std::bad_alloc(); }
void* operator new[](std::size_t n) { g_allocations.fetch_add(1, std::memory_order_relaxed); if (void* p=std::malloc(n?n:1)) return p; throw std::bad_alloc(); }
void operator delete(void* p) noexcept { std::free(p); }
void operator delete[](void* p) noexcept { std::free(p); }
void operator delete(void* p, std::size_t) noexcept { std::free(p); }
void operator delete[](void* p, std::size_t) noexcept { std::free(p); }

int main() {
    const bool ok = TestElasticPbt() && TestVbTrim() && TestUiLazyStorage() &&
                    TestWaterTextureCacheInvalidation() && TestCombatGeometry() && TestAStar() && TestCdl();
    std::printf("%s W4 pool/VFX/AStar/CDL unit tests\n", ok ? "[PASS]" : "[FAIL]");
    return ok ? 0 : 1;
}
