#pragma once
// =============================================================================
// FROZEN READ-ONLY BASELINE SNAPSHOT (Phase 2) — Core B: PersistentPboTexRing
// Extracted verbatim from native_plugin/pbo_tex_ring.h:L1-L388
// HEAD: d621ffbb1df30a34a8b322633c0893d566173fdb (working tree pre-refactor)
// DO NOT MODIFY AFTER ENVELOPE LOCK.
// =============================================================================

#include <algorithm>
#include <cstddef>
#include <cstdint>
#include <cstring>
#include <type_traits>

#ifndef WINAPI
#define WINAPI __stdcall
#endif

namespace hs_pbo_tex_baseline {

inline constexpr uint32_t kGlPixelUnpackBuffer         = 0x88ECu;
inline constexpr uint32_t kGlBufferSize                = 0x8764u;
inline constexpr uint32_t kMapWriteBit                 = 0x0002u;
inline constexpr uint32_t kMapPersistentBit            = 0x0040u;
inline constexpr uint32_t kMapCoherentBit              = 0x0080u;
inline constexpr uint32_t kMapWritePersistentCoherent  = kMapWriteBit | kMapPersistentBit | kMapCoherentBit;
inline constexpr uint32_t kGlSyncGpuCommandsComplete   = 0x9117u;
inline constexpr uint32_t kGlSyncFlushCommandsBit      = 0x00000001u;
inline constexpr uint32_t kGlAlreadySignaled           = 0x911Au;
inline constexpr uint32_t kGlTimeoutExpired            = 0x911Bu;
inline constexpr uint32_t kGlConditionSatisfied        = 0x911Cu;
inline constexpr uint32_t kGlRgba                      = 0x1908u;
inline constexpr uint32_t kGlBgraExt                   = 0x80E1u;
inline constexpr uint32_t kGlUnsignedByte              = 0x1401u;

inline constexpr uint32_t kFramesInFlight              = 6u;
inline constexpr size_t   kDefaultSlotBytes            = 8u * 1024u * 1024u;
inline constexpr size_t   kMinSlotBytes                = 4u * 1024u * 1024u;
inline constexpr size_t   kTightSlotBytes              = 2u * 1024u * 1024u;
inline constexpr size_t   kMaxSlotBytes                = 16u * 1024u * 1024u;
inline constexpr size_t   kMinUncompressedPboBytes     = 16384u;
inline constexpr size_t   kUploadAlignBytes            = 256u;

struct GlPboOps {
    using GenBuffers_t           = void (WINAPI*)(int32_t n, uint32_t* buffers);
    using DeleteBuffers_t        = void (WINAPI*)(int32_t n, const uint32_t* buffers);
    using BindBuffer_t           = void (WINAPI*)(uint32_t target, uint32_t buffer);
    using BufferStorage_t        = void (WINAPI*)(uint32_t target, ptrdiff_t size, const void* data, uint32_t flags);
    using MapBufferRange_t       = void* (WINAPI*)(uint32_t target, ptrdiff_t offset, ptrdiff_t length, uint32_t access);
    using UnmapBuffer_t          = uint8_t (WINAPI*)(uint32_t target);
    using GetBufferParameteriv_t = void (WINAPI*)(uint32_t target, uint32_t pname, int32_t* params);
    using FenceSync_t            = void* (WINAPI*)(uint32_t condition, uint32_t flags);
    using ClientWaitSync_t       = uint32_t (WINAPI*)(void* sync, uint32_t flags, uint64_t timeout);
    using DeleteSync_t           = void (WINAPI*)(void* sync);

    GenBuffers_t           glGenBuffers           = nullptr;
    DeleteBuffers_t        glDeleteBuffers        = nullptr;
    BindBuffer_t           glBindBuffer           = nullptr;
    BufferStorage_t        glBufferStorage        = nullptr;
    MapBufferRange_t       glMapBufferRange       = nullptr;
    UnmapBuffer_t          glUnmapBuffer          = nullptr;
    GetBufferParameteriv_t glGetBufferParameteriv = nullptr;
    FenceSync_t            glFenceSync            = nullptr;
    ClientWaitSync_t       glClientWaitSync       = nullptr;
    DeleteSync_t           glDeleteSync           = nullptr;

    bool IsComplete() const noexcept {
        return glGenBuffers && glDeleteBuffers && glBindBuffer &&
               glBufferStorage && glMapBufferRange && glUnmapBuffer &&
               glGetBufferParameteriv && glFenceSync && glClientWaitSync && glDeleteSync;
    }
};

class PersistentPboTexRing {
public:
    PersistentPboTexRing() = default;
    ~PersistentPboTexRing() = default;
    PersistentPboTexRing(const PersistentPboTexRing&) = delete;
    PersistentPboTexRing& operator=(const PersistentPboTexRing&) = delete;

    void SetOps(const GlPboOps& ops) noexcept { ops_ = ops; }
    void SetEnabled(bool en) noexcept { enabled_ = en; }
    void SetSlotBytes(size_t bytes) noexcept {
        wantSlotBytes_ = std::clamp<size_t>(bytes, kTightSlotBytes, kMaxSlotBytes);
    }
    bool IsActive() const noexcept {
        return enabled_ && ready_ && !failed_ && pboId_ != 0u && mapped_ != nullptr;
    }
    size_t ActiveSlotBytes() const noexcept { return slotBytes_; }
    uint64_t UploadCount() const noexcept { return uploads_; }
    uint64_t UploadBytes() const noexcept { return totalBytes_; }
    uint64_t OverflowFallbacks() const noexcept { return overflows_; }
    uint64_t WaitTimeouts() const noexcept { return waitTimeouts_; }
    uint64_t SlotSkips() const noexcept { return slotSkips_; }

    void ReleaseGpu(bool deleteOnCurrentCtx) noexcept {
        if (deleteOnCurrentCtx) {
            if (ops_.glDeleteSync) {
                for (uint32_t i = 0; i < kFramesInFlight; ++i) {
                    if (fences_[i]) {
                        ops_.glDeleteSync(fences_[i]);
                        fences_[i] = nullptr;
                    }
                }
            }
            if (pboId_ != 0u) {
                if (mapped_ != nullptr && ops_.glBindBuffer && ops_.glUnmapBuffer) {
                    ops_.glBindBuffer(kGlPixelUnpackBuffer, pboId_);
                    ops_.glUnmapBuffer(kGlPixelUnpackBuffer);
                    ops_.glBindBuffer(kGlPixelUnpackBuffer, 0u);
                }
                if (ops_.glDeleteBuffers) {
                    ops_.glDeleteBuffers(1, &pboId_);
                }
            }
        }
        for (uint32_t i = 0; i < kFramesInFlight; ++i) fences_[i] = nullptr;
        pboId_ = 0u;
        mapped_ = nullptr;
        slotBytes_ = 0u;
        ready_ = false;
        failed_ = false;
        frameIdx_ = 0u;
        cursor_ = 0u;
        frameWaited_ = true;
        frameTouched_ = false;
    }

    void ResetContext(void* newCtx, bool deleteOnCurrentCtx) noexcept {
        if (deleteOnCurrentCtx) {
            ReleaseGpu(true);
        } else if (newCtx != curCtx_ || newCtx == nullptr) {
            ReleaseGpu(false);
        }
        curCtx_ = newCtx;
    }

    void OnEndFrame() noexcept {
        if (!ready_ || !frameTouched_) return;
        if (ops_.glFenceSync) {
            if (fences_[frameIdx_] && ops_.glDeleteSync) {
                ops_.glDeleteSync(fences_[frameIdx_]);
            }
            fences_[frameIdx_] = ops_.glFenceSync(kGlSyncGpuCommandsComplete, 0u);
        }
        frameIdx_ = (frameIdx_ + 1u) % kFramesInFlight;
        cursor_ = 0u;
        frameWaited_ = (fences_[frameIdx_] == nullptr);
        frameTouched_ = false;
    }

    static bool IsValidUploadTarget(uint32_t target) noexcept {
        return target == 0x0DE1u || (target >= 0x8515u && target <= 0x851Au);
    }

    template <typename OrigCompFn>
    bool TryUploadCompressedTexImage2D(OrigCompFn&& origFn,
                                       uint32_t target, int32_t level, uint32_t internalformat,
                                       int32_t width, int32_t height, int32_t border,
                                       int32_t imageSize, const void* data) noexcept {
        if constexpr (std::is_pointer_v<std::decay_t<OrigCompFn>>) {
            if (!origFn) return false;
        }
        if (!enabled_ || failed_ || !data || imageSize <= 0) return false;
        if (!IsValidUploadTarget(target) || border != 0 || width <= 0 || height <= 0) return false;
        const size_t bytes = static_cast<size_t>(imageSize);
        size_t baseOff = 0u;
        if (!ReserveAndCopy(data, bytes, baseOff)) {
            return false;
        }
        ops_.glBindBuffer(kGlPixelUnpackBuffer, pboId_);
        origFn(target, level, internalformat, width, height, border, imageSize,
               reinterpret_cast<const void*>(static_cast<uintptr_t>(baseOff)));
        ops_.glBindBuffer(kGlPixelUnpackBuffer, 0u);
        ++uploads_;
        totalBytes_ += bytes;
        return true;
    }

    template <typename OrigTexFn>
    bool TryUploadTexImage2D(OrigTexFn&& origFn,
                             uint32_t target, int32_t level, uint32_t internalformat,
                             int32_t width, int32_t height, int32_t border,
                             uint32_t format, uint32_t type, const void* pixels) noexcept {
        if constexpr (std::is_pointer_v<std::decay_t<OrigTexFn>>) {
            if (!origFn) return false;
        }
        if (!enabled_ || failed_ || !pixels) return false;
        if (!IsValidUploadTarget(target) || border != 0 || width <= 0 || height <= 0 || width > 8192 || height > 8192) return false;
        if (type != kGlUnsignedByte) return false;
        if (format != kGlRgba && format != kGlBgraExt) return false;
        if ((width & 1) != 0) return false;
        const size_t bytes = static_cast<size_t>(width) * static_cast<size_t>(height) * 4u;
        if (bytes < kMinUncompressedPboBytes) return false;
        size_t baseOff = 0u;
        if (!ReserveAndCopy(pixels, bytes, baseOff)) {
            return false;
        }
        ops_.glBindBuffer(kGlPixelUnpackBuffer, pboId_);
        origFn(target, level, internalformat, width, height, border, format, type,
               reinterpret_cast<const void*>(static_cast<uintptr_t>(baseOff)));
        ops_.glBindBuffer(kGlPixelUnpackBuffer, 0u);
        ++uploads_;
        totalBytes_ += bytes;
        return true;
    }

private:
    bool IsSlotFreeAndClearFence(uint32_t idx) noexcept {
        void* f = fences_[idx];
        if (!f) return true;
        const uint32_t w = ops_.glClientWaitSync(f, 0u, 0ULL);
        if (w == kGlAlreadySignaled || w == kGlConditionSatisfied) {
            ops_.glDeleteSync(f);
            fences_[idx] = nullptr;
            return true;
        }
        return false;
    }

    bool EnsureReady() noexcept {
        if (ready_) return true;
        if (failed_) return false;
        if (!ops_.IsComplete()) {
            failed_ = true;
            return false;
        }
        size_t trySizes[3]{};
        int numTries = 0;
        auto pushTry = [&](size_t sz) noexcept {
            for (int i = 0; i < numTries; ++i) {
                if (trySizes[i] == sz) return;
            }
            if (numTries < 3) trySizes[numTries++] = sz;
        };
        pushTry(wantSlotBytes_);
        if (kMinSlotBytes < wantSlotBytes_) pushTry(kMinSlotBytes);
        if (kTightSlotBytes < wantSlotBytes_) pushTry(kTightSlotBytes);
        for (int attempt = 0; attempt < numTries; ++attempt) {
            const size_t slotSz = trySizes[attempt];
            const size_t totalSz = slotSz * static_cast<size_t>(kFramesInFlight);
            uint32_t id = 0u;
            ops_.glGenBuffers(1, &id);
            if (id == 0u) continue;
            ops_.glBindBuffer(kGlPixelUnpackBuffer, id);
            ops_.glBufferStorage(kGlPixelUnpackBuffer, static_cast<ptrdiff_t>(totalSz),
                                 nullptr, kMapWritePersistentCoherent);
            int32_t allocBytes = 0;
            ops_.glGetBufferParameteriv(kGlPixelUnpackBuffer, kGlBufferSize, &allocBytes);
            uint8_t* ptr = nullptr;
            if (allocBytes >= static_cast<int32_t>(totalSz)) {
                ptr = static_cast<uint8_t*>(
                    ops_.glMapBufferRange(kGlPixelUnpackBuffer, 0, static_cast<ptrdiff_t>(totalSz),
                                          kMapWritePersistentCoherent));
            }
            ops_.glBindBuffer(kGlPixelUnpackBuffer, 0u);
            if (ptr != nullptr && allocBytes >= static_cast<int32_t>(totalSz)) {
                pboId_ = id;
                mapped_ = ptr;
                slotBytes_ = slotSz;
                frameIdx_ = 0u;
                cursor_ = 0u;
                frameWaited_ = true;
                frameTouched_ = false;
                ready_ = true;
                return true;
            }
            ops_.glDeleteBuffers(1, &id);
        }
        failed_ = true;
        return false;
    }

    bool ReserveAndCopy(const void* srcData, size_t bytes, size_t& outBaseOff) noexcept {
        if (!EnsureReady()) return false;
        const size_t aligned = (bytes + (kUploadAlignBytes - 1u)) & ~(kUploadAlignBytes - 1u);
        if (aligned > slotBytes_) {
            ++overflows_;
            return false;
        }
        if (!frameWaited_) {
            if (IsSlotFreeAndClearFence(frameIdx_)) {
                frameWaited_ = true;
            } else {
                bool found = false;
                for (uint32_t s = 1u; s < kFramesInFlight; ++s) {
                    const uint32_t cand = (frameIdx_ + s) % kFramesInFlight;
                    if (IsSlotFreeAndClearFence(cand)) {
                        frameIdx_ = cand;
                        cursor_ = 0u;
                        frameWaited_ = true;
                        ++slotSkips_;
                        found = true;
                        break;
                    }
                }
                if (!found) {
                    ++waitTimeouts_;
                    return false;
                }
            }
        }
        if ((cursor_ + aligned) > slotBytes_) {
            bool spilled = false;
            if (frameTouched_) {
                for (uint32_t s = 1u; s < kFramesInFlight; ++s) {
                    const uint32_t cand = (frameIdx_ + s) % kFramesInFlight;
                    if (IsSlotFreeAndClearFence(cand)) {
                        void* oldFence = ops_.glFenceSync(kGlSyncGpuCommandsComplete, 0u);
                        if (oldFence != nullptr) {
                            if (fences_[frameIdx_]) {
                                ops_.glDeleteSync(fences_[frameIdx_]);
                            }
                            fences_[frameIdx_] = oldFence;
                            frameIdx_ = cand;
                            cursor_ = 0u;
                            frameWaited_ = true;
                            frameTouched_ = false;
                            ++slotSkips_;
                            spilled = true;
                        }
                        break;
                    }
                }
            }
            if (!spilled) {
                ++overflows_;
                return false;
            }
        }
        const size_t baseOff = static_cast<size_t>(frameIdx_) * slotBytes_ + cursor_;
        std::memcpy(mapped_ + baseOff, srcData, bytes);
        cursor_ += aligned;
        frameTouched_ = true;
        outBaseOff = baseOff;
        return true;
    }

    GlPboOps ops_{};
    void*    curCtx_ = nullptr;
    bool     enabled_ = false;
    bool     ready_ = false;
    bool     failed_ = false;
    size_t   wantSlotBytes_ = kDefaultSlotBytes;
    size_t   slotBytes_ = 0u;
    uint32_t pboId_ = 0u;
    uint8_t* mapped_ = nullptr;
    void*    fences_[kFramesInFlight]{};
    uint32_t frameIdx_ = 0u;
    size_t   cursor_ = 0u;
    bool     frameWaited_ = true;
    bool     frameTouched_ = false;
    uint64_t uploads_ = 0ULL;
    uint64_t totalBytes_ = 0ULL;
    uint64_t overflows_ = 0ULL;
    uint64_t waitTimeouts_ = 0ULL;
    uint64_t slotSkips_ = 0ULL;
};

} // namespace hs_pbo_tex_baseline
