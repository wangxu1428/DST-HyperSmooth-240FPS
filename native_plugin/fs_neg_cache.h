#pragma once

#include <atomic>
#include <cstdint>
#include <cstdlib>
#include <cstring>
#include <cwchar>

#ifdef _WIN32
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <windows.h>
#endif

namespace hs_fs_neg {

static constexpr size_t kTableCap  = 16384; // must be power of 2
static constexpr size_t kMaxPathLen = 512;

struct Entry {
    uint64_t h1 = 0;
    uint64_t h2 = 0;
    uint64_t expireQpc = 0;
    uint64_t epoch = 0;
    wchar_t path[kMaxPathLen + 1]{};
};

static inline wchar_t ToLowerNorm(wchar_t c) {
    if (c == L'/') return L'\\';
    if (c >= L'A' && c <= L'Z') return static_cast<wchar_t>(c + (L'a' - L'A'));
    return c;
}

static inline bool ContainsSubstr(const wchar_t* hay, size_t hayLen, const wchar_t* needle, size_t nLen) {
    if (!hay || !needle || nLen == 0 || hayLen < nLen) return false;
    const size_t limit = hayLen - nLen;
    for (size_t i = 0; i <= limit; ++i) {
        if (hay[i] == needle[0] && std::wmemcmp(hay + i, needle, nLen) == 0) {
            return true;
        }
    }
    return false;
}

static inline bool EndsWithExt(const wchar_t* s, size_t len, const wchar_t* ext, size_t extLen) {
    return len >= extLen && std::wmemcmp(s + (len - extLen), ext, extLen) == 0;
}

// Strict Fail-Closed Read-Only Mod/Data Asset Path Allowlist:
//   - Rejects null, empty, >512 chars, UNC/device oddities without mod/data anchor.
//   - REQUIRES \mods\, \data\, mods\, or data\ prefix/segment.
//   - REJECTS ANY mutable/config/user/binary path segment (klei, save, backup, modoverrides,
//     modsettings, cluster, profile, .tmp, bin64, log).
//   - REQUIRES an immutable read-only game/mod asset extension.
inline bool IsCacheableReadOnlyAssetPath(const wchar_t* rawPath, uint64_t* outH1 = nullptr, uint64_t* outH2 = nullptr) {
    if (!rawPath || rawPath[0] == L'\0') return false;

    wchar_t buf[kMaxPathLen + 1];
    size_t len = 0;
    for (; rawPath[len] != L'\0'; ++len) {
        if (len >= kMaxPathLen) return false;
        buf[len] = ToLowerNorm(rawPath[len]);
    }
    if (len < 6) return false;
    buf[len] = L'\0';

    // Path traversal guard: allow at most a single leading "..\\mods\\" or "..\\data\\" segment.
    size_t scanFrom = 0;
    bool hasRelParentAnchor = false;
    if (len >= 8 && std::wmemcmp(buf, L"..\\mods\\", 8) == 0) {
        hasRelParentAnchor = true;
        scanFrom = 3;
    } else if (len >= 8 && std::wmemcmp(buf, L"..\\data\\", 8) == 0) {
        hasRelParentAnchor = true;
        scanFrom = 3;
    }
    if (ContainsSubstr(buf + scanFrom, len - scanFrom, L"..", 2)) return false;

    struct RelPrefix { const wchar_t* pfx; size_t len; };
    static constexpr RelPrefix kRelAssetRoots[] = {
        { L"mods\\",         5 },
        { L"data\\",         5 },
        { L"scripts\\",      8 },
        { L"anim\\",         5 },
        { L"images\\",       7 },
        { L"shaders\\",      8 },
        { L"sound\\",        6 },
        { L"fonts\\",        6 },
        { L"bigportraits\\", 13 },
        { L"minimap\\",      8 },
        { L"levels\\",       7 },
        { L"databundles\\",  12 },
    };
    bool hasRelAssetRoot = false;
    for (const auto& r : kRelAssetRoots) {
        if (len >= r.len && std::wmemcmp(buf, r.pfx, r.len) == 0) {
            hasRelAssetRoot = true;
            break;
        }
    }
    const bool hasRootAnchor =
        hasRelParentAnchor ||
        hasRelAssetRoot ||
        ContainsSubstr(buf, len, L"\\mods\\", 6) ||
        ContainsSubstr(buf, len, L"\\data\\", 6);
    if (!hasRootAnchor) return false;

    struct Forbidden { const wchar_t* tok; size_t len; };
    static constexpr Forbidden kForbidden[] = {
        { L"klei",         4 },
        { L"save",         4 },
        { L"backup",       6 },
        { L"modoverrides", 12 },
        { L"modsettings",  11 },
        { L"cluster",      7 },
        { L"profile",      7 },
        { L".tmp",         4 },
        { L"bin64",        5 },
        { L".log",         4 },
        { L"\\log\\",       5 },
        { L"_log.",        5 },
        { L"persistent",   10 },
    };
    for (const auto& f : kForbidden) {
        if (ContainsSubstr(buf, len, f.tok, f.len)) return false;
    }

    struct AllowedExt { const wchar_t* ext; size_t len; };
    static constexpr AllowedExt kExts[] = {
        { L".tex",   4 },
        { L".xml",   4 },
        { L".zip",   4 },
        { L".bin",   4 },
        { L".ksh",   4 },
        { L".fsb",   4 },
        { L".fev",   4 },
        { L".dyn",   4 },
        { L".png",   4 },
        { L".lua",   4 },
        { L".scml",  5 },
        { L".anim",  5 },
        { L".build", 6 },
    };
    bool extOk = false;
    for (const auto& e : kExts) {
        if (EndsWithExt(buf, len, e.ext, e.len)) {
            extOk = true;
            break;
        }
    }
    if (!extOk) return false;

    if (outH1 || outH2) {
        uint64_t h1 = 14695981039346656037ULL;
        uint64_t h2 = 0x9E3779B97F4A7C15ULL;
        for (size_t i = 0; i < len; ++i) {
            const uint64_t ch = static_cast<uint16_t>(buf[i]);
            h1 ^= ch;
            h1 *= 1099511628211ULL;
            h2 ^= ch + 0x9E3779B97F4A7C15ULL + (h2 << 6) + (h2 >> 2);
            h2 *= 0xBF58476D1CE4E5B9ULL;
        }
        h1 ^= (h1 >> 33);
        h1 *= 0xFF51AFD7ED558CCDULL;
        h1 ^= (h1 >> 33);
        h1 |= 1ULL; // reserve 0 as empty sentinel
        h2 ^= (h2 >> 30);
        h2 *= 0x94D049BB133111EBULL;
        h2 ^= (h2 >> 31);
        if (outH1) *outH1 = h1;
        if (outH2) *outH2 = h2;
    }
    return true;
}

inline bool IsCacheableReadOnlyAssetPathA(const char* rawPath,
                                          uint64_t* outH1 = nullptr,
                                          uint64_t* outH2 = nullptr) noexcept {
    if (!rawPath || !rawPath[0]) return false;
    wchar_t wbuf[520];
    size_t i = 0;
    for (; rawPath[i] != '\0'; ++i) {
        if (i >= 519) return false;
        const unsigned char c = static_cast<unsigned char>(rawPath[i]);
        if (c < 0x20 || c >= 0x80) return false; // non-ASCII / control chars bypass fail-closed
        wbuf[i] = static_cast<wchar_t>(c);
    }
    wbuf[i] = L'\0';
    return IsCacheableReadOnlyAssetPath(wbuf, outH1, outH2);
}

inline bool NormalizeCachePath(const wchar_t* rawPath, wchar_t out[kMaxPathLen + 1], uint64_t* outH1 = nullptr, uint64_t* outH2 = nullptr) noexcept {
    uint64_t ignored1 = 0, ignored2 = 0;
    if (!IsCacheableReadOnlyAssetPath(rawPath, &ignored1, &ignored2)) return false;
    wchar_t full[kMaxPathLen + 1]{};
#ifdef _WIN32
    const DWORD n = GetFullPathNameW(rawPath, static_cast<DWORD>(kMaxPathLen + 1), full, nullptr);
    if (n == 0 || n > kMaxPathLen) return false;
#else
    size_t n = 0;
    while (rawPath[n] && n < kMaxPathLen) { full[n] = rawPath[n]; ++n; }
    if (rawPath[n]) return false;
#endif
    size_t len = 0;
    for (; full[len]; ++len) {
        if (len >= kMaxPathLen) return false;
        out[len] = ToLowerNorm(full[len]);
    }
    if (len == 0) return false;
    out[len] = L'\0';
    uint64_t h1 = 14695981039346656037ULL, h2 = 0x9E3779B97F4A7C15ULL;
    for (size_t i = 0; i < len; ++i) {
        const uint64_t ch = static_cast<uint16_t>(out[i]);
        h1 = (h1 ^ ch) * 1099511628211ULL;
        h2 ^= ch + 0x9E3779B97F4A7C15ULL + (h2 << 6) + (h2 >> 2);
        h2 *= 0xBF58476D1CE4E5B9ULL;
    }
    h1 |= 1ULL;
    if (outH1) *outH1 = h1;
    if (outH2) *outH2 = h2;
    return true;
}

class NegativeStatCache {
public:
#ifdef _WIN32
    SRWLOCK lock = SRWLOCK_INIT;
#endif
    std::atomic<uint64_t> epoch{1};
    Entry* slots = nullptr;
    NegativeStatCache() = default;
    ~NegativeStatCache() { std::free(slots); }
    NegativeStatCache(const NegativeStatCache&) = delete;
    NegativeStatCache& operator=(const NegativeStatCache&) = delete;
    struct MutationGuard {
        NegativeStatCache* owner;
        explicit MutationGuard(NegativeStatCache& c) noexcept : owner(&c) { owner->InvalidateAll(); }
        MutationGuard(const MutationGuard&) = delete;
        MutationGuard& operator=(const MutationGuard&) = delete;
        ~MutationGuard() { if (owner) owner->InvalidateAll(); }
    };
    MutationGuard BeginMutation() noexcept { return MutationGuard(*this); }
    uint64_t CaptureEpoch() const noexcept { return epoch.load(std::memory_order_acquire); }
    void InvalidateAll() noexcept {
#ifdef _WIN32
        AcquireSRWLockExclusive(&lock);
#endif
        epoch.fetch_add(1, std::memory_order_release);
#ifdef _WIN32
        ReleaseSRWLockExclusive(&lock);
#endif
    }
    bool Lookup(const wchar_t* path, uint64_t nowTick) noexcept {
        wchar_t normalized[kMaxPathLen + 1]{}; uint64_t h1 = 0, h2 = 0;
        if (!NormalizeCachePath(path, normalized, &h1, &h2)) return false;
#ifdef _WIN32
        AcquireSRWLockShared(&lock);
#endif
        const uint64_t ep = epoch.load(std::memory_order_acquire);
        const size_t base = static_cast<size_t>(h1) & (kTableCap - 1);
        bool hit = false;
        if (slots) for (size_t p = 0; p < 4; ++p) {
            const Entry& e = slots[(base + p) & (kTableCap - 1)];
            if (!e.h1) break;
            if (e.h1 == h1 && e.h2 == h2 && e.epoch == ep && nowTick < e.expireQpc &&
                std::wcscmp(e.path, normalized) == 0) { hit = true; break; }
        }
#ifdef _WIN32
        ReleaseSRWLockShared(&lock);
#endif
        return hit;
    }
    bool InsertIfEpoch(const wchar_t* path, uint64_t capturedEpoch, uint64_t nowTick,
                       uint64_t ttlTicks = 15000, uint32_t observedError = 2) noexcept {
        if (observedError != 2 && observedError != 3) return false; // ERROR_FILE_NOT_FOUND / ERROR_PATH_NOT_FOUND
        wchar_t normalized[kMaxPathLen + 1]{}; uint64_t h1 = 0, h2 = 0;
        if (!NormalizeCachePath(path, normalized, &h1, &h2)) return false;
        const size_t base = static_cast<size_t>(h1) & (kTableCap - 1);
#ifdef _WIN32
        AcquireSRWLockExclusive(&lock);
#endif
        bool inserted = false;
        if (capturedEpoch == epoch.load(std::memory_order_acquire)) {
            if (!slots) slots = static_cast<Entry*>(std::calloc(kTableCap, sizeof(Entry)));
            if (slots) {
                Entry* target = nullptr;
                for (size_t p = 0; p < 4; ++p) {
                    Entry& e = slots[(base + p) & (kTableCap - 1)];
                    if (!e.h1 || e.epoch != capturedEpoch || e.expireQpc <= nowTick ||
                        (e.h1 == h1 && e.h2 == h2 && std::wcscmp(e.path, normalized) == 0)) { target = &e; break; }
                }
                if (target) {
                    target->h1 = h1; target->h2 = h2;
                    target->expireQpc = (UINT64_MAX - nowTick < ttlTicks) ? UINT64_MAX : nowTick + ttlTicks;
                    target->epoch = capturedEpoch;
                    std::wmemcpy(target->path, normalized, std::wcslen(normalized) + 1);
                    inserted = true;
                }
            }
        }
#ifdef _WIN32
        ReleaseSRWLockExclusive(&lock);
#endif
        return inserted;
    }
    // Legacy hash-only API remains source-compatible but intentionally cannot hit/write
    // because it cannot prove path identity or reject a stale observation.
    bool Lookup(uint64_t, uint64_t, uint64_t) const noexcept { return false; }
    void Insert(uint64_t, uint64_t, uint64_t, uint64_t) noexcept {}
};

} // namespace hs_fs_neg
