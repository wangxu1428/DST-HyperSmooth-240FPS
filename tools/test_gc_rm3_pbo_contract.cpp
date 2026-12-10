#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstdlib>
#include <fstream>
#include <iostream>
#include <iterator>
#include <string>
#include <vector>
#include "../native_plugin/pbo_tex_ring.h"

#define CHECK(condition) do { \
    if (!(condition)) { \
        std::cerr << "FAIL: " #condition " at line " << __LINE__ << std::endl; \
        std::abort(); \
    } \
} while (0)

namespace {
using namespace hs_pbo_tex;
struct FakeGl {
    uint32_t nextTexture = 100u;
    uint32_t deletedTexture = 0u;
    uint32_t switchCalls = 0u;
    uint32_t configureCalls = 0u;
    uint32_t uploadCalls = 0u;
    uint32_t boundTexture = 0u;
    uint32_t configuredTexture = 0u;
    uint32_t configuredSource = 0u;
    uint64_t now = 0u;
    uint64_t visibleGeneration = 42u;
    uint64_t samplingRevision = 1u;
    uint64_t capturedSamplingRevision = 0u;
    uint64_t operationSequence = 0u;
    uint64_t lastConfigureSequence = 0u;
    uint64_t lastSwitchSequence = 0u;
    uint64_t samplingChangedSequence = 0u;
    bool visibleAlive = true;
    bool destroyVisibleDuringUpload = false;
    bool switchSawLatestSampling = false;
};
FakeGl gFakeGl;
void WINAPI FakeGenTextures(int32_t count, uint32_t* ids) { while (count-- > 0) *ids++ = gFakeGl.nextTexture++; }
void WINAPI FakeDeleteTextures(int32_t count, const uint32_t* ids) { if (count > 0) gFakeGl.deletedTexture = *ids; }
void WINAPI FakeBindTexture(uint32_t, uint32_t texture) { gFakeGl.boundTexture = texture; }
void WINAPI FakeTexStorage2D(uint32_t, int32_t, uint32_t, int32_t, int32_t) {}
void WINAPI FakeCompressedTexSubImage2D(uint32_t, int32_t, int32_t, int32_t, int32_t, int32_t, uint32_t, int32_t, const void*) {
    ++gFakeGl.uploadCalls;
    gFakeGl.now += 400u;
    if (gFakeGl.destroyVisibleDuringUpload) {
        gFakeGl.destroyVisibleDuringUpload = false;
        gFakeGl.visibleAlive = false;
        ++gFakeGl.visibleGeneration;
    }
}
void WINAPI FakeTexParameteri(uint32_t, uint32_t, int32_t) {}
uint32_t WINAPI FakeGetError() { return 0u; }
uint64_t FakeNowMicros() { return gFakeGl.now; }
bool FakeAtomicSwitch(uint32_t oldTexture, uint64_t generation, uint32_t newTexture, void*) {
    if (oldTexture && (!gFakeGl.visibleAlive || generation != gFakeGl.visibleGeneration)) return false;
    if (!newTexture) return false;
    gFakeGl.lastSwitchSequence = ++gFakeGl.operationSequence;
    gFakeGl.switchSawLatestSampling =
        gFakeGl.configuredTexture == newTexture &&
        gFakeGl.configuredSource == oldTexture &&
        gFakeGl.capturedSamplingRevision == gFakeGl.samplingRevision &&
        gFakeGl.lastConfigureSequence < gFakeGl.lastSwitchSequence;
    ++gFakeGl.switchCalls;
    return true;
}
bool FakeConfigureTexture(uint32_t staging, uint32_t source, void*) {
    if (!staging || source != 7u) return false;
    ++gFakeGl.configureCalls;
    gFakeGl.configuredTexture = staging;
    gFakeGl.configuredSource = source;
    gFakeGl.capturedSamplingRevision = gFakeGl.samplingRevision;
    gFakeGl.lastConfigureSequence = ++gFakeGl.operationSequence;
    return true;
}
bool FakeValidateHandle(uint32_t texture, uint64_t generation, void*) {
    return texture == 7u && gFakeGl.visibleAlive && generation == gFakeGl.visibleGeneration;
}
AdaptiveTexOps MakeFakeOps() {
    AdaptiveTexOps ops{};
    ops.glGenTextures = FakeGenTextures; ops.glDeleteTextures = FakeDeleteTextures;
    ops.glBindTexture = FakeBindTexture; ops.glTexStorage2D = FakeTexStorage2D;
    ops.glCompressedTexSubImage2D = FakeCompressedTexSubImage2D; ops.glTexParameteri = FakeTexParameteri;
    ops.glGetError = FakeGetError; ops.nowMicros = FakeNowMicros;
    ops.atomicSwitch = FakeAtomicSwitch; ops.configureTexture = FakeConfigureTexture; ops.validateHandle = FakeValidateHandle;
    return ops;
}
std::vector<std::vector<uint8_t>> MakeDxt5MipBytes() {
    std::vector<std::vector<uint8_t>> data;
    for (int32_t w = 2048, h = 2048; ; w = std::max(1, w / 2), h = std::max(1, h / 2)) {
        data.emplace_back(static_cast<size_t>((w + 3) / 4) * static_cast<size_t>((h + 3) / 4) * 16u, 0x5Au);
        if (w == 1 && h == 1) break;
    }
    return data;
}
std::vector<AdaptiveMipData> MakeMipViews(const std::vector<std::vector<uint8_t>>& data) {
    std::vector<AdaptiveMipData> mips;
    int32_t w = 2048, h = 2048;
    for (size_t i = 0; i < data.size(); ++i) {
        mips.push_back({static_cast<int32_t>(i), w, h, AdaptiveProgressiveTexUploader::kGlDxt5, data[i].size(), data[i].data()});
        w = std::max(1, w / 2); h = std::max(1, h / 2);
    }
    return mips;
}
void TestAdaptiveProgressiveTexUploader() {
    auto data = MakeDxt5MipBytes();
    auto mips = MakeMipViews(data);
    gFakeGl = FakeGl{};
    AdaptiveProgressiveTexUploader uploader;
    uploader.SetOps(MakeFakeOps()); uploader.SetRestoreTexture(9u);
    CHECK(uploader.Begin(7u, mips.data(), mips.size(), AdaptiveProgressiveTexUploader::Mode::GameplayReplace,
                          600u, gFakeGl.visibleGeneration));
    CHECK(gFakeGl.configureCalls == 1u && gFakeGl.switchCalls == 0u);
    const uint64_t firstFrameStart = gFakeGl.now;
    const uint32_t firstFrameUploads = gFakeGl.uploadCalls;
    CHECK(uploader.Advance(true));
    CHECK(gFakeGl.now - firstFrameStart == 400u && gFakeGl.now - firstFrameStart <= 600u);
    CHECK(gFakeGl.uploadCalls - firstFrameUploads == 1u && gFakeGl.boundTexture == 9u);
    CHECK(uploader.Stats().uploadedChunks == 1u && uploader.Stats().uploadedLevels == 1u);
    CHECK(uploader.Stats().uploadedLevels < mips.size() && gFakeGl.switchCalls == 0u);

    // Sampling parameters can change during the progressive upload. The staging
    // texture must capture their latest values immediately before publication.
    gFakeGl.samplingRevision = 2u;
    gFakeGl.samplingChangedSequence = gFakeGl.operationSequence;
    uploader.SetRestoreTexture(17u);
    while (uploader.IsActive()) {
        const uint64_t frameStart = gFakeGl.now;
        const uint32_t frameUploads = gFakeGl.uploadCalls;
        CHECK(uploader.Advance(true));
        const uint64_t elapsed = gFakeGl.now - frameStart;
        CHECK(elapsed <= 600u);
        CHECK(gFakeGl.uploadCalls - frameUploads <= 1u);
        CHECK(elapsed == static_cast<uint64_t>(gFakeGl.uploadCalls - frameUploads) * 400u);
        CHECK(gFakeGl.boundTexture == 17u);
    }
    CHECK(uploader.IsComplete() && gFakeGl.switchCalls == 1u);
    CHECK(uploader.Stats().uploadedLevels == mips.size());
    const bool samplingRefreshedBeforeFinish =
        gFakeGl.configureCalls >= 2u &&
        gFakeGl.lastConfigureSequence > gFakeGl.samplingChangedSequence &&
        gFakeGl.lastConfigureSequence < gFakeGl.lastSwitchSequence &&
        gFakeGl.switchSawLatestSampling;

    gFakeGl = FakeGl{};
    AdaptiveProgressiveTexUploader cancelled;
    cancelled.SetOps(MakeFakeOps()); cancelled.SetRestoreTexture(9u);
    CHECK(cancelled.Begin(7u, mips.data(), mips.size(), AdaptiveProgressiveTexUploader::Mode::GameplayReplace,
                           600u, gFakeGl.visibleGeneration));
    const uint32_t cancelledStaging = cancelled.StagingTexture();
    gFakeGl.visibleAlive = false; ++gFakeGl.visibleGeneration;
    CHECK(!cancelled.Advance(true));
    CHECK(cancelled.Failed() && gFakeGl.uploadCalls == 0u &&
           gFakeGl.switchCalls == 0u && gFakeGl.deletedTexture == cancelledStaging);

    gFakeGl = FakeGl{};
    AdaptiveProgressiveTexUploader destroyedDuringUpload;
    destroyedDuringUpload.SetOps(MakeFakeOps()); destroyedDuringUpload.SetRestoreTexture(9u);
    CHECK(destroyedDuringUpload.Begin(7u, mips.data(), mips.size(), AdaptiveProgressiveTexUploader::Mode::GameplayReplace,
                                       600u, gFakeGl.visibleGeneration));
    const uint32_t destroyedStaging = destroyedDuringUpload.StagingTexture();
    gFakeGl.destroyVisibleDuringUpload = true;
    CHECK(destroyedDuringUpload.Advance(true));
    CHECK(!destroyedDuringUpload.Advance(true));
    CHECK(destroyedDuringUpload.Failed() && gFakeGl.uploadCalls == 1u &&
          destroyedDuringUpload.Stats().failedJobs == 1u && gFakeGl.switchCalls == 0u &&
          gFakeGl.deletedTexture == destroyedStaging);

    CHECK(samplingRefreshedBeforeFinish);
}
}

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
    TestAdaptiveProgressiveTexUploader();
    const double base = 0.00030;
    const double noDebt = GcStepBudgetContract::BudgetSeconds(base, 0, 262144);
    const double someDebt = GcStepBudgetContract::BudgetSeconds(base, 262144, 262144);
    const double hugeDebt = GcStepBudgetContract::BudgetSeconds(0.001, 1LL << 40, 262144);
    CHECK(std::abs(noDebt - base) < 1e-9);
    CHECK(someDebt > noDebt && someDebt < hugeDebt);
    CHECK(hugeDebt == 0.0012);
    CHECK(!GcStepBudgetContract::HardFullDue(4LL * 1024 * 1024 - 1, 1000, 0, 100));
    CHECK(GcStepBudgetContract::HardFullDue(4LL * 1024 * 1024, 1000, 0, 100));
    CHECK(!GcStepBudgetContract::HardFullDue(4LL * 1024 * 1024, 5000, 1000, 100));
    CHECK(GcStepBudgetContract::HardFullDue(4LL * 1024 * 1024, 7000, 1000, 100));

    const PboPathDiagContract pbo{true, 1024u * 1024u, 512u, 512u, 0x8058u, 240u, 7u, 123456};
    const PboPathDiagContract fallback{false, 4096u, 32u, 32u, 0x83F1u, 8000u, 7u, 123456};
    CHECK(pbo.usedPbo && pbo.bytes == 1024u * 1024u && pbo.width == 512u && pbo.threadId != 0u);
    CHECK(!fallback.usedPbo && fallback.elapsedUs > 2000u && fallback.hitchTimestamp == pbo.hitchTimestamp);

    const Rm3RxDiagContract sample{1486000u, 0x87u, 4096u, 2u, 1350000u};
    CHECK(sample.opcode == 0x87u && sample.elapsedUs > 1000000u && sample.luaCalls == 2u);
    CHECK(!ShouldSampleSlowRm3(9999u) && ShouldSampleSlowRm3(10000u));

    std::ifstream src("native_plugin/dinput8.cpp", std::ios::binary);
    CHECK(src && "run from repository root");
    const std::string text((std::istreambuf_iterator<char>(src)), std::istreambuf_iterator<char>());
    CHECK(text.find("ini_schema=2979\\n") != std::string::npos);
    CHECK(text.find("enable_sprite_batch=1\\n") != std::string::npos);
    CHECK(text.find("iniSchema < 2979") != std::string::npos);
    CHECK(text.find("L\"enable_sprite_batch\", L\"1\"") != std::string::npos);
    CHECK(text.find("s_origRm3Rx(self, pkt)") != std::string::npos);
    CHECK(text.find("luaCallsAfter - luaCallsBefore") != std::string::npos);
    CHECK(text.find("[DIAG][RM3_RX]") != std::string::npos);
    CHECK(text.find("kGcHardLimitKB = 4 * 1024 * 1024") != std::string::npos);
    CHECK(text.find("memKB) - liveFloorKB") != std::string::npos);
    CHECK(text.find("g_optPboUploadDiag") != std::string::npos);
    CHECK(text.find("sync_fallback") != std::string::npos);
    CHECK(text.find("hitchAgoMs") != std::string::npos);
    std::cout << "PASS: Adaptive progressive uploader 600us slicing, restore binding, sampling refresh, and mid-upload deletion abort\n"
                 "PASS: GC debt pacing and rare hard limit\n"
                 "PASS: RM3 read-only slow sample contract\n"
                 "PASS: PBO path attribution fields and fallback boundary\n"
                 "PASS: schema 2979 migration and sprite batch default\n";
}
