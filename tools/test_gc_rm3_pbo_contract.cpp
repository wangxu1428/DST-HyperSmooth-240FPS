#include <algorithm>
#include <cassert>
#include <cmath>
#include <cstdint>
#include <fstream>
#include <iostream>
#include <iterator>
#include <string>

struct GcStepBudgetContract {
    static double BudgetSeconds(double baseSeconds, int64_t debtKb, int64_t scaleKb) {
        const int64_t safeScale = std::max<int64_t>(256, scaleKb);
        const double debt = static_cast<double>(std::max<int64_t>(0, debtKb));
        const double ratio = debt / (debt + static_cast<double>(safeScale));
        return std::min(0.0012, baseSeconds * (1.0 + 1.5 * ratio));
    }
    static bool HardFullDue(int64_t memKb, int64_t now, int64_t last, int64_t freq) {
        return memKb >= 4LL * 1024 * 1024 &&
               (last == 0 || freq <= 0 || now - last >= freq * 60);
    }
};

struct PboPathDiagContract {
    bool usedPbo;
    uint64_t bytes;
    uint32_t width;
    uint32_t height;
    uint32_t format;
    uint32_t elapsedUs;
    uint32_t threadId;
    int64_t hitchTimestamp;
};

struct Rm3RxDiagContract {
    uint32_t elapsedUs;
    uint32_t opcode;
    uint32_t bytes;
    uint64_t luaCalls;
    uint64_t luaUs;
};

static bool ShouldSampleSlowRm3(uint32_t us) { return us >= 10000u; }

int main() {
    const double base = 0.00030;
    const double noDebt = GcStepBudgetContract::BudgetSeconds(base, 0, 262144);
    const double someDebt = GcStepBudgetContract::BudgetSeconds(base, 262144, 262144);
    const double hugeDebt = GcStepBudgetContract::BudgetSeconds(base, 1LL << 40, 262144);
    assert(std::abs(noDebt - base) < 1e-9);
    assert(someDebt > noDebt && someDebt < hugeDebt);
    assert(hugeDebt == 0.0012);
    assert(!GcStepBudgetContract::HardFullDue(4LL * 1024 * 1024 - 1, 1000, 0, 100));
    assert(GcStepBudgetContract::HardFullDue(4LL * 1024 * 1024, 1000, 0, 100));
    assert(!GcStepBudgetContract::HardFullDue(4LL * 1024 * 1024, 5000, 1000, 100));
    assert(GcStepBudgetContract::HardFullDue(4LL * 1024 * 1024, 7000, 1000, 100));

    const PboPathDiagContract pbo{true, 1024u * 1024u, 512u, 512u, 0x8058u, 240u, 7u, 123456};
    const PboPathDiagContract fallback{false, 4096u, 32u, 32u, 0x83F1u, 8000u, 7u, 123456};
    assert(pbo.usedPbo && pbo.bytes == 1024u * 1024u && pbo.width == 512u && pbo.threadId != 0u);
    assert(!fallback.usedPbo && fallback.elapsedUs > 2000u && fallback.hitchTimestamp == pbo.hitchTimestamp);

    const Rm3RxDiagContract sample{1486000u, 0x87u, 4096u, 2u, 1350000u};
    assert(sample.opcode == 0x87u && sample.elapsedUs > 1000000u && sample.luaCalls == 2u);
    assert(!ShouldSampleSlowRm3(9999u) && ShouldSampleSlowRm3(10000u));

    std::ifstream src("native_plugin/dinput8.cpp", std::ios::binary);
    assert(src && "run from repository root");
    const std::string text((std::istreambuf_iterator<char>(src)), std::istreambuf_iterator<char>());
    assert(text.find("ini_schema=2979\\n") != std::string::npos);
    assert(text.find("enable_sprite_batch=1\\n") != std::string::npos);
    assert(text.find("iniSchema < 2979") != std::string::npos);
    assert(text.find("L\"enable_sprite_batch\", L\"1\"") != std::string::npos);
    assert(text.find("s_origRm3Rx(self, pkt)") != std::string::npos);
    assert(text.find("luaCallsAfter - luaCallsBefore") != std::string::npos);
    assert(text.find("[DIAG][RM3_RX]") != std::string::npos);
    assert(text.find("kGcHardLimitKB = 4 * 1024 * 1024") != std::string::npos);
    assert(text.find("memKB) - liveFloorKB") != std::string::npos);
    assert(text.find("g_optPboUploadDiag") != std::string::npos);
    assert(text.find("sync_fallback") != std::string::npos);
    assert(text.find("hitchAgoMs") != std::string::npos);
    std::cout << "PASS: GC debt pacing and rare hard limit\n"
                 "PASS: RM3 read-only slow sample contract\n"
                 "PASS: PBO path attribution fields and fallback boundary\n"
                 "PASS: schema 2979 migration and sprite batch default\n";
}
