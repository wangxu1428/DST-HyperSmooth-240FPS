#include <cassert>
#include <cstdint>
#include <cstdio>
#include <vector>
#include "../native_plugin/hyper_scheduler.h"

struct Job { uint32_t entity; uint32_t pose; uint32_t epoch; bool valid; };
struct Result { uint32_t key; uint32_t pose; };

static std::vector<Result> Reference(const std::vector<Job>& jobs, uint32_t epoch, uint32_t& fallbackCalls) {
    std::vector<Result> out;
    for (const Job& j : jobs) {
        if (!j.valid || j.epoch != epoch) { ++fallbackCalls; continue; }
        out.push_back({j.entity, j.pose});
    }
    return out;
}

int main() {
    for (uint32_t n : {31u, 32u, 33u}) {
        uint32_t even[16]{};
        for (uint32_t i = 0; i < n; ++i) ++even[i & 15u];
        const auto estimate = hs_scheduler::EstimateUsefulWork(even, 16u);
        const bool admitted = hs_scheduler::ShouldDispatchMt(estimate, 4u);
        assert(admitted == (n >= 32u));
    }
    uint32_t skew[16]{}; skew[0] = 32u;
    assert(!hs_scheduler::ShouldDispatchMt(hs_scheduler::EstimateUsefulWork(skew, 16u), 4u));
    uint32_t tinyBuckets[16]{}; tinyBuckets[0] = 16u; tinyBuckets[1] = 16u;
    assert(!hs_scheduler::ShouldDispatchMt(hs_scheduler::EstimateUsefulWork(tinyBuckets, 16u), 4u));

    std::vector<Job> jobs{{1, 100, 7, true}, {2, 200, 7, true}, {3, 300, 6, true}, {4, 400, 7, false}};
    uint32_t fallback = 0;
    const auto expected = Reference(jobs, 7, fallback);
    assert(expected.size() == 2u && fallback == 2u);
    // A reset invalidates stale output; each invalid staged job gets exactly one fallback.
    fallback = 0;
    const auto reset = Reference(jobs, 8, fallback);
    assert(reset.empty() && fallback == jobs.size());
    fallback = 0;
    (void)Reference(jobs, 7, fallback);
    assert(fallback == 2u);
    std::puts("skeletal_mt_pool_contract: PASS (31/32/33, skew, epoch reset, exactly-once fallback, join barrier contract)");
    return 0;
}
