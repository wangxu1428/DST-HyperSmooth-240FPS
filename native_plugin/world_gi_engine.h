#pragma once
// =============================================================================
// HyperSmooth World Global Illumination Engine (M4 — L1 + L2 Radiance Cascades)
// =============================================================================
// Implements a two-tier real-time 2.5D GI system:
//   - Level 1 (gi_mode >= 1, 256x144 Screen-Space Albedo-Modulated Warm Bounce):
//       * Pure GL2/GLES2 fragment pipeline -> works on 100% of GPUs (no compute req).
//       * Runs strictly Pre-UI on finished world output (HUD/fonts never touched).
//       * Karis anti-flicker 5-tap emissive extraction -> 256x144 RGBA16F (RGBA8 fallback).
//       * 3-level Dual-Kawase wide diffusion (256x144 -> 128x72 -> 64x36 -> 128x72 -> 256x144).
//       * Exact albedo-modulated composite:
//           C_out = C_in + kappa_l1 * B_indirect * C_in
//                   * smoothstep(0.02, 0.18, Y) * (1.0 - smoothstep(0.65, 0.95, Y))
//         (zero flat additive grey wash, zero lift on pitch-black fog-of-war, zero highlight blowout).
//   - Level 2 (gi_mode >= 2, World-Space 4-Level Compute Shader 2D Radiance Cascades):
//       * OpenGL 4.3+ Compute Shaders; falls back cleanly to L1 with 0 errors if unavailable.
//       * 64x64m top-down grid (+/-32m) centered on camera, 1.0m-snapped to eliminate crawl.
//       * Input Pass (256x256): EmissiveGrid (RGBA16F, up to 32 Lua lights, O(1) raymarch)
//         + OccluderGrid (R8, WorldShadowEngine ShadowHeight > 1.2m + up to 128 Lua walls).
//       * 4-Level Alexander Sannikov / PoE2 Cascades packed in 512x512 RGBA16F ping-pong:
//           c=3: 32x32 probes x 256 dirs (16x16), 16..38m
//           c=2: 64x64 probes x  64 dirs ( 8x8 ),  6..16m
//           c=1: 128x128 probes x 16 dirs ( 4x4 ),  2..6m
//           c=0: 256x256 probes x  4 dirs ( 2x2 ),  0..2m
//       * Resolve Pass (256x256 RGBA16F): occluder-aware micro-smooth + wall-leak suppression.
//       * World-Space Ground Composite onto PrimaryRT (via curPV_, right after shadows and
//         strictly BEFORE standing entities): blocks DST native light-leak behind stone walls
//         and spills warm albedo-modulated golden firelight through open doorways!
//   - Hard Invariants:
//       * gi_mode == 0 or strength <= 0.001: 0 allocations, 0.00ms GPU.
//       * gl_state_cache=0 safe: resolves live GL_CURRENT_PROGRAM before mutating state and
//         restores exact host FBOs, viewport, colorMask, blend, depth, stencil, scissor,
//         cullFace, activeTexture, texture bindings, VBO/attrib0, and program.
// =============================================================================

#include <windows.h>

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <string>
#include <vector>

#include "gl_state_cache.h"

namespace hs_world_gi {

inline constexpr uint32_t kMaxGiLights     = 32u;
inline constexpr uint32_t kMaxGiWalls      = 128u;
inline constexpr uint32_t kMaxGiExtraWalls = 4096u;
inline constexpr float    kL2HalfExtent    = 32.0f; // 64x64m world grid
inline constexpr int32_t  kL2GridRes       = 256;   // 0.25m per texel (4x4 texels per 1m DST wall)
inline constexpr int32_t  kL2CascadeAtlas  = 512;   // 256*2 == 128*4 == 64*8 == 32*16 == 512

struct GiWallBins {
    std::vector<uint32_t> ranges;  // 256 (start,count) pairs
    std::vector<uint32_t> indices;
};

inline bool BuildGiWallBins(const float* walls, uint32_t wallCount,
                            float centerX, float centerZ, GiWallBins& out) {
    out.ranges.assign(512u, 0u);
    out.indices.clear();
    if (!walls || wallCount == 0u) return true;
    std::vector<std::vector<uint32_t>> bins(256u);
    constexpr float kGridMinOffset = -kL2HalfExtent;
    constexpr float kCell = (2.0f * kL2HalfExtent) / 16.0f;
    for (uint32_t wi = 0u; wi < wallCount; ++wi) {
        const float wx = walls[wi * 4u + 0u], wz = walls[wi * 4u + 1u];
        const float r = (std::max)(walls[wi * 4u + 2u], 0.35f);
        const float pad = r * 0.94f + 0.60f;
        const float loX = wx - pad, hiX = wx + pad, loZ = wz - pad, hiZ = wz + pad;
        const float gridLoX = centerX + kGridMinOffset, gridLoZ = centerZ + kGridMinOffset;
        const float gridHiX = gridLoX + 2.0f * kL2HalfExtent, gridHiZ = gridLoZ + 2.0f * kL2HalfExtent;
        if (hiX < gridLoX || loX > gridHiX || hiZ < gridLoZ || loZ > gridHiZ) continue;
        const int x0 = std::clamp(static_cast<int>(std::floor((loX - gridLoX) / kCell)), 0, 15);
        const int x1 = std::clamp(static_cast<int>(std::floor((hiX - gridLoX) / kCell)), 0, 15);
        const int z0 = std::clamp(static_cast<int>(std::floor((loZ - gridLoZ) / kCell)), 0, 15);
        const int z1 = std::clamp(static_cast<int>(std::floor((hiZ - gridLoZ) / kCell)), 0, 15);
        for (int z = z0; z <= z1; ++z) for (int x = x0; x <= x1; ++x)
            bins[static_cast<size_t>(z * 16 + x)].push_back(wi);
    }
    for (size_t b = 0u; b < bins.size(); ++b) {
        out.ranges[b * 2u] = static_cast<uint32_t>(out.indices.size());
        out.ranges[b * 2u + 1u] = static_cast<uint32_t>(bins[b].size());
        out.indices.insert(out.indices.end(), bins[b].begin(), bins[b].end());
    }
    return true;
}

// OpenGL constants (self-contained, no GL header dependency)
inline constexpr uint32_t kGlComputeShader            = 0x91B9u;
inline constexpr uint32_t kGlVertexShader             = 0x8B31u;
inline constexpr uint32_t kGlFragmentShader           = 0x8B30u;
inline constexpr uint32_t kGlCompileStatus            = 0x8B81u;
inline constexpr uint32_t kGlLinkStatus               = 0x8B82u;
inline constexpr uint32_t kGlFramebuffer              = 0x8D40u;
inline constexpr uint32_t kGlReadFramebuffer          = 0x8CA8u;
inline constexpr uint32_t kGlDrawFramebuffer          = 0x8CA9u;
inline constexpr uint32_t kGlDrawFramebufferBinding   = 0x8CA6u;
inline constexpr uint32_t kGlReadFramebufferBinding   = 0x8CAAu;
inline constexpr uint32_t kGlColorAttachment0         = 0x8CE0u;
inline constexpr uint32_t kGlFramebufferComplete      = 0x8CD5u;
inline constexpr uint32_t kGlTexture2D                = 0x0DE1u;
inline constexpr uint32_t kGlTexture0                 = 0x84C0u;
inline constexpr uint32_t kGlRgba                     = 0x1908u;
inline constexpr uint32_t kGlRgba8                    = 0x8058u;
inline constexpr uint32_t kGlRgba16f                  = 0x881Au;
inline constexpr uint32_t kGlR16f                     = 0x822Du;
inline constexpr uint32_t kGlRg16f                    = 0x822Fu;
inline constexpr uint32_t kGlR8                       = 0x8229u;
inline constexpr uint32_t kGlUnsignedByte             = 0x1401u;
inline constexpr uint32_t kGlHalfFloat                = 0x140Bu;
inline constexpr uint32_t kGlFloat                    = 0x1406u;
inline constexpr uint32_t kGlNearest                  = 0x2600u;
inline constexpr uint32_t kGlLinear                   = 0x2601u;
inline constexpr uint32_t kGlClampToEdge              = 0x812Fu;
inline constexpr uint32_t kGlTextureMinFilter         = 0x2801u;
inline constexpr uint32_t kGlTextureMagFilter         = 0x2800u;
inline constexpr uint32_t kGlTextureWrapS             = 0x2802u;
inline constexpr uint32_t kGlTextureWrapT             = 0x2803u;
inline constexpr uint32_t kGlArrayBuffer              = 0x8892u;
inline constexpr uint32_t kGlArrayBufferBinding       = 0x8894u;
inline constexpr uint32_t kGlShaderStorageBuffer       = 0x90D2u;
inline constexpr uint32_t kGlShaderStorageBufferBinding = 0x90D3u;
inline constexpr uint32_t kGlShaderStorageBufferStart   = 0x90D4u;
inline constexpr uint32_t kGlShaderStorageBufferSize    = 0x90D5u;
inline constexpr uint32_t kGlStaticDraw               = 0x88E4u;
inline constexpr uint32_t kGlDynamicDraw              = 0x88E8u;
inline constexpr uint32_t kGlTriangleStrip            = 0x0005u;
inline constexpr uint32_t kGlColorBufferBit           = 0x00004000u;
inline constexpr uint32_t kGlBlend                    = 0x0BE2u;
inline constexpr uint32_t kGlDepthTest                = 0x0B71u;
inline constexpr uint32_t kGlCullFace                 = 0x0B44u;
inline constexpr uint32_t kGlScissorTest              = 0x0C11u;
inline constexpr uint32_t kGlStencilTest              = 0x0B90u;
inline constexpr uint32_t kGlZero                     = 0x0000u;
inline constexpr uint32_t kGlOne                      = 0x0001u;
inline constexpr uint32_t kGlSrcColor                 = 0x0300u;
inline constexpr uint32_t kGlDstColor                 = 0x0306u;
inline constexpr uint32_t kGlFuncAdd                  = 0x8006u;
inline constexpr uint32_t kGlCurrentProgram           = 0x8B8Du;
inline constexpr uint32_t kGlActiveTexture            = 0x84E0u;
inline constexpr uint32_t kGlTextureBinding2D         = 0x8069u;
inline constexpr uint32_t kGlViewport                 = 0x0BA2u;
inline constexpr uint32_t kGlDepthWritemask           = 0x0B72u;
inline constexpr uint32_t kGlColorWritemask           = 0x0C23u;
inline constexpr uint32_t kGlBlendEquationRgb         = 0x8009u;
inline constexpr uint32_t kGlBlendEquationAlpha       = 0x883Du;
inline constexpr uint32_t kGlBlendSrcRgb              = 0x80C9u;
inline constexpr uint32_t kGlBlendDstRgb              = 0x80C8u;
inline constexpr uint32_t kGlBlendSrcAlpha            = 0x80CBu;
inline constexpr uint32_t kGlBlendDstAlpha            = 0x80CAu;
inline constexpr uint32_t kGlWriteOnly                = 0x88B9u;
inline constexpr uint32_t kGlShaderImageAccessBarrier = 0x00000020u;
inline constexpr uint32_t kGlTextureFetchBarrier      = 0x00000008u;
inline constexpr uint32_t kGlTextureUpdateBarrier     = 0x00000100u;
inline constexpr uint32_t kGlTimeElapsed              = 0x88BFu;
inline constexpr uint32_t kGlQueryResult              = 0x8866u;
inline constexpr uint32_t kGlQueryResultAvailable     = 0x8867u;

struct GiLight {
    float wx        = 0.0f;
    float wz        = 0.0f;
    float radius    = 0.8f;
    float r         = 1.0f;
    float g         = 0.72f;
    float b         = 0.38f;
    float intensity = 1.0f;
};

struct GiWall {
    float wx     = 0.0f;
    float wz     = 0.0f;
    float radius = 0.65f;
};

struct GiConfig {
    int      mode       = 0;     // 0=Off, 1=L1, 2=L2 Radiance Cascades
    float    strength   = 0.0f;  // Master strength [0..2.0]
    float    l1Bounce   = 0.35f; // L1 bounce multiplier [0..2.0]
    float    l2Bounce   = 0.85f; // L2 bounce multiplier [0..2.0]
    uint32_t lightCount = 0u;
    GiLight  lights[kMaxGiLights]{};
    uint32_t wallCount  = 0u;
    GiWall   walls[kMaxGiWalls]{};
};

struct GlGiOps {
    using GenFramebuffers_t          = void (WINAPI*)(int32_t, uint32_t*);
    using DeleteFramebuffers_t       = void (WINAPI*)(int32_t, const uint32_t*);
    using BindFramebuffer_t          = void (WINAPI*)(uint32_t, uint32_t);
    using FramebufferTexture2D_t     = void (WINAPI*)(uint32_t, uint32_t, uint32_t, uint32_t, int32_t);
    using CheckFramebufferStatus_t   = uint32_t (WINAPI*)(uint32_t);
    using BlitFramebuffer_t          = void (WINAPI*)(int32_t, int32_t, int32_t, int32_t, int32_t, int32_t, int32_t, int32_t, uint32_t, uint32_t);
    using GenTextures_t              = void (WINAPI*)(int32_t, uint32_t*);
    using DeleteTextures_t           = void (WINAPI*)(int32_t, const uint32_t*);
    using ActiveTexture_t            = void (WINAPI*)(uint32_t);
    using BindTexture_t              = void (WINAPI*)(uint32_t, uint32_t);
    using TexImage2D_t               = void (WINAPI*)(uint32_t, int32_t, int32_t, int32_t, int32_t, int32_t, uint32_t, uint32_t, const void*);
    using TexStorage2D_t             = void (WINAPI*)(uint32_t, int32_t, uint32_t, int32_t, int32_t);
    using TexParameteri_t            = void (WINAPI*)(uint32_t, uint32_t, int32_t);
    using CreateShader_t             = uint32_t (WINAPI*)(uint32_t);
    using ShaderSource_t             = void (WINAPI*)(uint32_t, int32_t, const char* const*, const int32_t*);
    using CompileShader_t            = void (WINAPI*)(uint32_t);
    using GetShaderiv_t              = void (WINAPI*)(uint32_t, uint32_t, int32_t*);
    using GetShaderInfoLog_t         = void (WINAPI*)(uint32_t, int32_t, int32_t*, char*);
    using DeleteShader_t             = void (WINAPI*)(uint32_t);
    using CreateProgram_t            = uint32_t (WINAPI*)();
    using AttachShader_t             = void (WINAPI*)(uint32_t, uint32_t);
    using BindAttribLocation_t       = void (WINAPI*)(uint32_t, uint32_t, const char*);
    using LinkProgram_t              = void (WINAPI*)(uint32_t);
    using GetProgramiv_t             = void (WINAPI*)(uint32_t, uint32_t, int32_t*);
    using GetProgramInfoLog_t        = void (WINAPI*)(uint32_t, int32_t, int32_t*, char*);
    using DeleteProgram_t            = void (WINAPI*)(uint32_t);
    using UseProgram_t               = void (WINAPI*)(uint32_t);
    using GetUniformLocation_t       = int32_t (WINAPI*)(uint32_t, const char*);
    using Uniform1i_t                = void (WINAPI*)(int32_t, int32_t);
    using Uniform1f_t                = void (WINAPI*)(int32_t, float);
    using Uniform4f_t                = void (WINAPI*)(int32_t, float, float, float, float);
    using Uniform4fv_t               = void (WINAPI*)(int32_t, int32_t, const float*);
    using UniformMatrix4fv_t         = void (WINAPI*)(int32_t, int32_t, uint8_t, const float*);
    using GenBuffers_t               = void (WINAPI*)(int32_t, uint32_t*);
    using DeleteBuffers_t            = void (WINAPI*)(int32_t, const uint32_t*);
    using BindBuffer_t               = void (WINAPI*)(uint32_t, uint32_t);
    using BufferData_t               = void (WINAPI*)(uint32_t, intptr_t, const void*, uint32_t);
    using BindBufferBase_t           = void (WINAPI*)(uint32_t, uint32_t, uint32_t);
    using CopyImageSubData_t         = void (WINAPI*)(uint32_t, uint32_t, int32_t, int32_t, int32_t, int32_t,
                                                      uint32_t, uint32_t, int32_t, int32_t, int32_t, int32_t,
                                                      int32_t, int32_t, int32_t);
    using EnableVertexAttribArray_t  = void (WINAPI*)(uint32_t);
    using DisableVertexAttribArray_t = void (WINAPI*)(uint32_t);
    using VertexAttribPointer_t      = void (WINAPI*)(uint32_t, int32_t, uint32_t, uint8_t, int32_t, const void*);
    using DrawArrays_t               = void (WINAPI*)(uint32_t, int32_t, int32_t);
    using Viewport_t                 = void (WINAPI*)(int32_t, int32_t, int32_t, int32_t);
    using Enable_t                   = void (WINAPI*)(uint32_t);
    using Disable_t                  = void (WINAPI*)(uint32_t);
    using IsEnabled_t                = uint8_t (WINAPI*)(uint32_t);
    using BlendFunc_t                = void (WINAPI*)(uint32_t, uint32_t);
    using BlendFuncSeparate_t        = void (WINAPI*)(uint32_t, uint32_t, uint32_t, uint32_t);
    using BlendEquation_t            = void (WINAPI*)(uint32_t);
    using BlendEquationSeparate_t    = void (WINAPI*)(uint32_t, uint32_t);
    using DepthMask_t                = void (WINAPI*)(uint8_t);
    using ColorMask_t                = void (WINAPI*)(uint8_t, uint8_t, uint8_t, uint8_t);
    using GetIntegerv_t              = void (WINAPI*)(uint32_t, int32_t*);
    using GetIntegeriV_t             = void (WINAPI*)(uint32_t, uint32_t, int32_t*);
    using GetInteger64iV_t            = void (WINAPI*)(uint32_t, uint32_t, int64_t*);
    using BindBufferRange_t            = void (WINAPI*)(uint32_t, uint32_t, uint32_t, intptr_t, intptr_t);
    using DispatchCompute_t          = void (WINAPI*)(uint32_t, uint32_t, uint32_t);
    using MemoryBarrier_t            = void (WINAPI*)(uint32_t);
    using BindImageTexture_t         = void (WINAPI*)(uint32_t, uint32_t, int32_t, uint8_t, int32_t, uint32_t, uint32_t);
    using GenQueries_t               = void (WINAPI*)(int32_t, uint32_t*);
    using DeleteQueries_t            = void (WINAPI*)(int32_t, const uint32_t*);
    using BeginQuery_t               = void (WINAPI*)(uint32_t, uint32_t);
    using EndQuery_t                 = void (WINAPI*)(uint32_t);
    using GetQueryObjectiv_t         = void (WINAPI*)(uint32_t, uint32_t, int32_t*);
    using GetQueryObjectui64v_t      = void (WINAPI*)(uint32_t, uint32_t, uint64_t*);
    using LogFn_t                    = void (*)(const char*);

    GenFramebuffers_t          glGenFramebuffers          = nullptr;
    DeleteFramebuffers_t       glDeleteFramebuffers       = nullptr;
    BindFramebuffer_t          glBindFramebuffer          = nullptr;
    FramebufferTexture2D_t     glFramebufferTexture2D     = nullptr;
    CheckFramebufferStatus_t   glCheckFramebufferStatus   = nullptr;
    BlitFramebuffer_t          glBlitFramebuffer          = nullptr;
    GenTextures_t              glGenTextures              = nullptr;
    DeleteTextures_t           glDeleteTextures           = nullptr;
    ActiveTexture_t            glActiveTexture            = nullptr;
    BindTexture_t              glBindTexture              = nullptr;
    TexImage2D_t               glTexImage2D               = nullptr;
    TexStorage2D_t             glTexStorage2D             = nullptr;
    TexParameteri_t            glTexParameteri            = nullptr;
    CreateShader_t             glCreateShader             = nullptr;
    ShaderSource_t             glShaderSource             = nullptr;
    CompileShader_t            glCompileShader            = nullptr;
    GetShaderiv_t              glGetShaderiv              = nullptr;
    GetShaderInfoLog_t         glGetShaderInfoLog         = nullptr;
    DeleteShader_t             glDeleteShader             = nullptr;
    CreateProgram_t            glCreateProgram            = nullptr;
    AttachShader_t             glAttachShader             = nullptr;
    BindAttribLocation_t       glBindAttribLocation       = nullptr;
    LinkProgram_t              glLinkProgram              = nullptr;
    GetProgramiv_t             glGetProgramiv             = nullptr;
    GetProgramInfoLog_t        glGetProgramInfoLog        = nullptr;
    DeleteProgram_t            glDeleteProgram            = nullptr;
    UseProgram_t               glUseProgram               = nullptr;
    GetUniformLocation_t       glGetUniformLocation       = nullptr;
    Uniform1i_t                glUniform1i                = nullptr;
    Uniform1f_t                glUniform1f                = nullptr;
    Uniform4f_t                glUniform4f                = nullptr;
    Uniform4fv_t               glUniform4fv               = nullptr;
    UniformMatrix4fv_t         glUniformMatrix4fv         = nullptr;
    GenBuffers_t               glGenBuffers               = nullptr;
    DeleteBuffers_t            glDeleteBuffers            = nullptr;
    BindBuffer_t               glBindBuffer               = nullptr;
    BufferData_t               glBufferData               = nullptr;
    BindBufferBase_t           glBindBufferBase           = nullptr;
    CopyImageSubData_t         glCopyImageSubData         = nullptr;
    EnableVertexAttribArray_t  glEnableVertexAttribArray  = nullptr;
    DisableVertexAttribArray_t glDisableVertexAttribArray = nullptr;
    VertexAttribPointer_t      glVertexAttribPointer      = nullptr;
    DrawArrays_t               glDrawArrays               = nullptr;
    Viewport_t                 glViewport                 = nullptr;
    Enable_t                   glEnable                   = nullptr;
    Disable_t                  glDisable                  = nullptr;
    IsEnabled_t                glIsEnabled                = nullptr;
    BlendFunc_t                glBlendFunc                = nullptr;
    BlendFuncSeparate_t        glBlendFuncSeparate        = nullptr;
    BlendEquation_t            glBlendEquation            = nullptr;
    BlendEquationSeparate_t    glBlendEquationSeparate    = nullptr;
    DepthMask_t                glDepthMask                = nullptr;
    ColorMask_t                glColorMask                = nullptr;
    GetIntegerv_t              glGetIntegerv              = nullptr;
    GetIntegeriV_t             glGetIntegeri_v            = nullptr;
    GetInteger64iV_t           glGetInteger64i_v          = nullptr;
    BindBufferRange_t          glBindBufferRange          = nullptr;
    DispatchCompute_t          glDispatchCompute          = nullptr;
    MemoryBarrier_t            glMemoryBarrier            = nullptr;
    BindImageTexture_t         glBindImageTexture         = nullptr;
    GenQueries_t               glGenQueries               = nullptr;
    DeleteQueries_t            glDeleteQueries            = nullptr;
    BeginQuery_t               glBeginQuery               = nullptr;
    EndQuery_t                 glEndQuery                 = nullptr;
    GetQueryObjectiv_t         glGetQueryObjectiv         = nullptr;
    GetQueryObjectui64v_t      glGetQueryObjectui64v      = nullptr;
    LogFn_t                    logFn                      = nullptr;

    bool IsL1Complete() const noexcept {
        return glGenFramebuffers && glDeleteFramebuffers && glBindFramebuffer &&
               glFramebufferTexture2D && glCheckFramebufferStatus && glBlitFramebuffer &&
               glGenTextures && glDeleteTextures && glActiveTexture && glBindTexture &&
               glTexImage2D && glTexParameteri &&
               glCreateShader && glShaderSource && glCompileShader && glGetShaderiv && glDeleteShader &&
               glCreateProgram && glAttachShader && glBindAttribLocation && glLinkProgram &&
               glGetProgramiv && glDeleteProgram && glUseProgram && glGetUniformLocation &&
               glUniform1i && glUniform4f &&
               glGenBuffers && glDeleteBuffers && glBindBuffer && glBufferData &&
               glEnableVertexAttribArray && glDisableVertexAttribArray && glVertexAttribPointer &&
               glDrawArrays && glViewport && glEnable && glDisable &&
               glBlendFunc && glBlendEquation && glDepthMask && glColorMask && glGetIntegerv;
    }

    bool IsL2Complete() const noexcept {
        return IsL1Complete() && glTexStorage2D && glUniform4fv && glUniformMatrix4fv &&
               glDispatchCompute && glMemoryBarrier && glBindImageTexture;
    }

    bool HasGi2Jfa() const noexcept {
        return IsL2Complete() && glUniform1f && glBindBufferBase && glCopyImageSubData;
    }

    bool HasTimerQuery() const noexcept {
        return glGenQueries && glDeleteQueries && glBeginQuery && glEndQuery &&
               glGetQueryObjectiv && glGetQueryObjectui64v;
    }
};

// Host vertex attrib 0 descriptor passed by caller (from sprite batcher / shadow pass state)
struct SavedAttrib0 {
    bool        enabled    = false;
    bool        valid      = false;
    int32_t     size       = 0;
    uint32_t    type       = kGlFloat;
    uint8_t     normalized = 0u;
    int32_t     stride     = 0;
    const void* pointer    = nullptr;
    uint32_t    buffer     = 0u;
};

// =============================================================================
// Level 1 Shaders (GLSL 1.00 compatible on Native GL & GLES2)
// =============================================================================
inline constexpr const char* kL1QuadVs =
    "attribute vec2 a_pos;\n"
    "varying vec2 v_uv;\n"
    "void main() {\n"
    "\tv_uv = a_pos * 0.5 + 0.5;\n"
    "\tgl_Position = vec4(a_pos, 0.0, 1.0);\n"
    "}\n";

// Karis-weighted 5-tap emissive/warm bounce extractor -> 256x144 RGBA16F
inline constexpr const char* kL1ExtractFs =
    "#if defined(GL_ES)\n"
    "precision highp float;\n"
    "#endif\n"
    "uniform sampler2D u_src;\n"
    "uniform vec4 u_texel;\n" // (invSrcW, invSrcH, threshold, warmBoost)
    "varying vec2 v_uv;\n"
    "vec3 ExtractSample(vec2 uv, out float wOut) {\n"
    "\tvec3 s = clamp(texture2D(u_src, uv).rgb, vec3(0.0), vec3(1.0));\n"
    "\tvec3 lin = s * s;\n"
    "\tfloat y = dot(lin, vec3(0.2126, 0.7152, 0.0722));\n"
    "\tfloat mx = max(lin.r, max(lin.g, lin.b));\n"
    "\tfloat mn = min(lin.r, min(lin.g, lin.b));\n"
    "\tfloat sat = mx - mn;\n"
    "\t// Extract bright fires/lanterns/fireflies/sunlit surfaces while rejecting dark fog/shadows\n"
    "\tfloat emMask = smoothstep(u_texel.z, u_texel.z + 0.52, y + sat * 0.55);\n"
    "\t// Subtle warm chroma retention (campfires/sunlight carry rich color into indirect bounce)\n"
    "\tvec3 col = lin * emMask;\n"
    "\twOut = 1.0 / (1.0 + y);\n" // Karis anti-flicker weight
    "\treturn col * wOut;\n"
    "}\n"
    "void main() {\n"
    "\tvec2 d = u_texel.xy * 1.5;\n"
    "\tfloat w0, w1, w2, w3, w4;\n"
    "\tvec3 c = ExtractSample(v_uv, w0);\n"
    "\tc += ExtractSample(v_uv + vec2(-d.x, -d.y), w1);\n"
    "\tc += ExtractSample(v_uv + vec2( d.x, -d.y), w2);\n"
    "\tc += ExtractSample(v_uv + vec2(-d.x,  d.y), w3);\n"
    "\tc += ExtractSample(v_uv + vec2( d.x,  d.y), w4);\n"
    "\tfloat wSum = max(w0 + w1 + w2 + w3 + w4, 1e-4);\n"
    "\tgl_FragColor = vec4(c / wSum, 1.0);\n"
    "}\n";

// Dual-Kawase Downsample (5-tap)
inline constexpr const char* kL1KawaseDownFs =
    "#if defined(GL_ES)\n"
    "precision highp float;\n"
    "#endif\n"
    "uniform sampler2D u_src;\n"
    "uniform vec4 u_halfPixel;\n" // (0.5/dstW, 0.5/dstH, offsetScale, 0)
    "varying vec2 v_uv;\n"
    "void main() {\n"
    "\tvec2 hp = u_halfPixel.xy * u_halfPixel.z;\n"
    "\tvec3 sum = texture2D(u_src, v_uv).rgb * 4.0;\n"
    "\tsum += texture2D(u_src, v_uv - hp).rgb;\n"
    "\tsum += texture2D(u_src, v_uv + hp).rgb;\n"
    "\tsum += texture2D(u_src, v_uv + vec2(hp.x, -hp.y)).rgb;\n"
    "\tsum += texture2D(u_src, v_uv - vec2(hp.x, -hp.y)).rgb;\n"
    "\tgl_FragColor = vec4(sum * 0.125, 1.0);\n"
    "}\n";

// Dual-Kawase Upsample (8-tap wide diffusion)
inline constexpr const char* kL1KawaseUpFs =
    "#if defined(GL_ES)\n"
    "precision highp float;\n"
    "#endif\n"
    "uniform sampler2D u_src;\n"
    "uniform vec4 u_halfPixel;\n" // (0.5/dstW, 0.5/dstH, offsetScale, 0)
    "varying vec2 v_uv;\n"
    "void main() {\n"
    "\tvec2 hp = u_halfPixel.xy * u_halfPixel.z;\n"
    "\tvec3 sum = texture2D(u_src, v_uv + vec2(-hp.x * 2.0, 0.0)).rgb;\n"
    "\tsum += texture2D(u_src, v_uv + vec2(-hp.x,  hp.y)).rgb * 2.0;\n"
    "\tsum += texture2D(u_src, v_uv + vec2(0.0,    hp.y * 2.0)).rgb;\n"
    "\tsum += texture2D(u_src, v_uv + vec2( hp.x,  hp.y)).rgb * 2.0;\n"
    "\tsum += texture2D(u_src, v_uv + vec2( hp.x * 2.0, 0.0)).rgb;\n"
    "\tsum += texture2D(u_src, v_uv + vec2( hp.x, -hp.y)).rgb * 2.0;\n"
    "\tsum += texture2D(u_src, v_uv + vec2(0.0,   -hp.y * 2.0)).rgb;\n"
    "\tsum += texture2D(u_src, v_uv + vec2(-hp.x, -hp.y)).rgb * 2.0;\n"
    "\tgl_FragColor = vec4(sum * (1.0 / 12.0), 1.0);\n"
    "}\n";

// Exact Albedo-Modulated L1 GI Composite:
//   C_out = C_in + kappa_l1 * B_indirect * C_in * smoothstep(0.02, 0.18, Y) * (1.0 - smoothstep(0.65, 0.95, Y))
inline constexpr const char* kL1CompositeFs =
    "#if defined(GL_ES)\n"
    "precision highp float;\n"
    "#endif\n"
    "uniform sampler2D u_scene;\n"
    "uniform sampler2D u_bounce;\n"
    "uniform vec4 u_params;\n" // (kappa_l1, 0, 0, 0)
    "varying vec2 v_uv;\n"
    "void main() {\n"
    "\tvec4 src = texture2D(u_scene, v_uv);\n"
    "\tvec3 cIn = src.rgb;\n"
    "\tvec3 bInd = max(texture2D(u_bounce, v_uv).rgb, vec3(0.0));\n"
    "\t// Soft tone knee on indirect field so stacked fires stay rich and warm\n"
    "\tbInd = bInd / (vec3(1.0) + bInd * 0.65);\n"
    "\tfloat Y = dot(cIn, vec3(0.2126, 0.7152, 0.0722));\n"
    "\tfloat mask = smoothstep(0.02, 0.18, Y) * (1.0 - smoothstep(0.65, 0.95, Y));\n"
    "\tvec3 cOut = cIn + u_params.x * bInd * cIn * mask;\n"
    "\tgl_FragColor = vec4(clamp(cOut, 0.0, 1.0), src.a);\n"
    "}\n";

// =============================================================================
// Level 2 Compute Shaders (OpenGL 4.30 Core — 2D Radiance Cascades)
// =============================================================================

// Compute Pass 1 (GI 2.0): Build 256x256 EmissiveGrid (RGBA16F) + OccluderGrid (R8)
//   - 4,096-wall std430 SSBO (binding = 6) + 128 legacy uniform walls
//   - 1-Frame World-Reprojected Albedo Multi-Bounce (uPrevIrradiance binding = 6)
//   - Preserves WorldShadowEngine ShadowHeight `.g * 7.5` height channel!
inline constexpr const char* kCsGiBuildGrid = R"GLSL(#version 430 core
layout(local_size_x = 16, local_size_y = 16) in;

layout(rgba16f, binding = 0) writeonly uniform image2D uEmissiveGrid;
layout(r8,      binding = 1) writeonly uniform image2D uOccluderGrid;
layout(binding = 0) uniform sampler2D uShadowHeight;
layout(binding = 6) uniform sampler2D uPrevIrradiance;

layout(std430, binding = 6) readonly buffer HsWallSsbo {
    uint bWallData[];
};

uniform vec4 uGridBounds;     // (centerX, centerZ, invWorldSpan, halfExtent)
uniform vec4 uShadowBounds;   // (shCenterX, shCenterZ, shInvWorldSpan, hasShadowHeight)
uniform vec4 uCounts;         // (lightCount, wallCount, extraWallCount, bounceGain)
uniform vec4 uPrevGridBounds; // (prevCenterX, prevCenterZ, prevInvSpan, hasPrevIrr)
uniform int uBinIndexOffset;
uniform int uWallDataOffset;
uniform vec4 uLightPos[32];   // (wx, wz, radius, intensity)
uniform vec4 uLightCol[32];   // (r, g, b, 0)

void main() {
    ivec2 gid = ivec2(gl_GlobalInvocationID.xy);
    if (gid.x >= 256 || gid.y >= 256) return;

    vec2 uv = (vec2(gid) + 0.5) / 256.0;
    vec2 worldXZ = uGridBounds.xy + (uv - 0.5) * (2.0 * uGridBounds.w);

    // 1. Splat world emissive lights (O(1) raymarch cost regardless of light count)
    int lCount = clamp(int(uCounts.x + 0.5), 0, 32);
    vec3 emissive = vec3(0.0);
    float emitAlpha = 0.0;
    float minLightCoreDist = 100.0;
    for (int i = 0; i < 32; ++i) {
        if (i >= lCount) break;
        vec4 lp = uLightPos[i];
        float d = length(worldXZ - lp.xy);
        minLightCoreDist = min(minLightCoreDist, d);
        float rad = max(lp.z, 0.45);
        if (d < rad * 1.25) {
            float w = 1.0 - smoothstep(rad * 0.25, rad * 1.15, d);
            emissive += uLightCol[i].rgb * (lp.w * w);
            emitAlpha = max(emitAlpha, w);
        }
    }

    // 2. Conservative 16x16 spatial wall bins (one 4m cell per 16x16 workgroup)
    int binIdx = clamp(gid.y >> 4, 0, 15) * 16 + clamp(gid.x >> 4, 0, 15);
    uint rangeBase = uint(binIdx) * 2u;
    uint binStart = bWallData[rangeBase];
    uint binCount = bWallData[rangeBase + 1u];
    float occ = 0.0;
    float minWallBoxDist = 100.0;
    for (uint j = 0u; j < binCount; ++j) {
        uint wi = bWallData[uint(uBinIndexOffset) + binStart + j];
        uint wpBase = uint(uWallDataOffset) + wi * 4u;
        vec2 wp = vec2(uintBitsToFloat(bWallData[wpBase]), uintBitsToFloat(bWallData[wpBase + 1u]));
        float r = max(uintBitsToFloat(bWallData[wpBase + 2u]), 0.35);
        vec2 dd = abs(worldXZ - wp) - vec2(r * 0.94);
        float boxDist = length(max(dd, 0.0)) + min(max(dd.x, dd.y), 0.0);
        minWallBoxDist = min(minWallBoxDist, boxDist);
        float wallOcc = 1.0 - smoothstep(-0.06, 0.08, boxDist);
        occ = max(occ, wallOcc);
    }

    // 3. Merge WorldShadowEngine ShadowHeight solid trunks/boulders/structures (.g * 7.5)
    //    Suppressed inside emitters so firepits/campfires never self-occlude!
    if (uShadowBounds.w > 0.5 && emitAlpha < 0.05 && minLightCoreDist > 0.85) {
        vec2 shUv = (worldXZ - uShadowBounds.xy) * uShadowBounds.z + 0.5;
        if (shUv.x >= 0.0 && shUv.x <= 1.0 && shUv.y >= 0.0 && shUv.y <= 1.0) {
            float hMax = texture(uShadowHeight, shUv).g * 7.5;
            float shOcc = smoothstep(1.2, 2.5, hMax) * 0.72;
            occ = max(occ, shOcc);
        }
    }

    // 4. 1-Frame World-Reprojected Albedo Multi-Bounce along lit wall faces
    float bounceGain = (uCounts.w > 0.001) ? clamp(uCounts.w, 0.0, 0.65) : 0.0;
    if (bounceGain > 0.001 && uPrevGridBounds.w > 0.5 && minWallBoxDist > 0.06 && minWallBoxDist < 0.54) {
        vec2 prevUv = (worldXZ - uPrevGridBounds.xy) * uPrevGridBounds.z + 0.5;
        if (prevUv.x > 0.02 && prevUv.x < 0.98 && prevUv.y > 0.02 && prevUv.y < 0.98) {
            vec3 prevIrr = texture(uPrevIrradiance, prevUv).rgb;
            vec3 stoneWarmAlbedo = vec3(0.76, 0.71, 0.63);
            float rimMask = 1.0 - smoothstep(0.06, 0.54, minWallBoxDist);
            emissive += min(prevIrr, vec3(4.0)) * stoneWarmAlbedo * (bounceGain * rimMask);
        }
    }

    imageStore(uEmissiveGrid, gid, vec4(emissive, clamp(emitAlpha, 0.0, 1.0)));
    imageStore(uOccluderGrid, gid, vec4(clamp(occ, 0.0, 1.0), 0.0, 0.0, 1.0));
}
)GLSL";

// Compute Pass 1B: 8-Pass Jump Flooding Algorithm (256x256 Voronoi -> Exact Euclidean SDF)
inline constexpr const char* kCsGiJfaSeed = R"GLSL(#version 430 core
layout(local_size_x = 16, local_size_y = 16) in;

layout(binding = 1) uniform sampler2D uOccluderGrid;
layout(rg16f, binding = 5) writeonly uniform image2D uJfaOut;

void main() {
    ivec2 gid = ivec2(gl_GlobalInvocationID.xy);
    if (gid.x >= 256 || gid.y >= 256) return;
    float occ = texelFetch(uOccluderGrid, gid, 0).r;
    if (occ >= 0.35) {
        vec2 uv = (vec2(gid) + 0.5) / 256.0;
        imageStore(uJfaOut, gid, vec4(uv, 0.0, 0.0));
    } else {
        imageStore(uJfaOut, gid, vec4(-1.0, -1.0, 0.0, 0.0));
    }
}
)GLSL";

inline constexpr const char* kCsGiJfaStep = R"GLSL(#version 430 core
layout(local_size_x = 16, local_size_y = 16) in;

layout(binding = 5) uniform sampler2D uJfaIn;
layout(rg16f, binding = 5) writeonly uniform image2D uJfaOut;
uniform int uJumpStep;

void main() {
    ivec2 gid = ivec2(gl_GlobalInvocationID.xy);
    if (gid.x >= 256 || gid.y >= 256) return;

    vec2 selfUv = (vec2(gid) + 0.5) / 256.0;
    vec2 bestSeed = vec2(-1.0);
    float bestDistSq = 1e10;

    for (int dy = -1; dy <= 1; ++dy) {
        for (int dx = -1; dx <= 1; ++dx) {
            ivec2 np = gid + ivec2(dx, dy) * uJumpStep;
            if (np.x < 0 || np.x >= 256 || np.y < 0 || np.y >= 256) continue;
            vec2 cand = texelFetch(uJfaIn, np, 0).rg;
            if (cand.x >= 0.0) {
                vec2 diff = cand - selfUv;
                float d2 = dot(diff, diff);
                if (d2 < bestDistSq) {
                    bestDistSq = d2;
                    bestSeed = cand;
                }
            }
        }
    }
    imageStore(uJfaOut, gid, vec4(bestSeed, 0.0, 0.0));
}
)GLSL";

inline constexpr const char* kCsGiJfaSdf = R"GLSL(#version 430 core
layout(local_size_x = 16, local_size_y = 16) in;

layout(binding = 5) uniform sampler2D uJfaIn;
layout(binding = 1) uniform sampler2D uOccluderGrid;
layout(r16f, binding = 5) writeonly uniform image2D uSdfOut;
uniform float uWorldSpan;

void main() {
    ivec2 gid = ivec2(gl_GlobalInvocationID.xy);
    if (gid.x >= 256 || gid.y >= 256) return;

    float occ = texelFetch(uOccluderGrid, gid, 0).r;
    if (occ >= 0.35) {
        imageStore(uSdfOut, gid, vec4(0.0));
        return;
    }
    vec2 selfUv = (vec2(gid) + 0.5) / 256.0;
    vec2 seed = texelFetch(uJfaIn, gid, 0).rg;
    float distMeters = (seed.x >= 0.0)
        ? max(0.0, length(seed - selfUv) * uWorldSpan - 0.14)
        : uWorldSpan;
    imageStore(uSdfOut, gid, vec4(distMeters, 0.0, 0.0, 0.0));
}
)GLSL";

// Compute Pass 2 (GI 2.0): JFA-SDF Adaptive Sphere-Tracing + Direction-First 4-Tap Hardware Bilinear Merge
inline constexpr const char* kCsGiCascade = R"GLSL(#version 430 core
layout(local_size_x = 16, local_size_y = 16) in;

layout(binding = 0) uniform sampler2D uEmissiveGrid;
layout(binding = 1) uniform sampler2D uOccluderGrid;
layout(binding = 2) uniform sampler2D uUpperCascade;
layout(binding = 5) uniform sampler2D uSdfGrid;
layout(rgba16f, binding = 0) writeonly uniform image2D uOutCascade;

uniform vec4 uCascParams; // (cascadeIdx, probeCount, angDim, hasUpper)
uniform vec4 uRayParams;  // (tStart, tEnd, steps, invWorldSpan)

void main() {
    ivec2 gid = ivec2(gl_GlobalInvocationID.xy);
    if (gid.x >= 512 || gid.y >= 512) return;

    int probeCount = int(uCascParams.y + 0.5);
    int angDim     = int(uCascParams.z + 0.5);
    bool hasUpper  = (uCascParams.w > 0.5);

    // Direction-First Memory Layout: each directional tile is (probeCount x probeCount) contiguous probes!
    ivec2 angCoord = gid / probeCount;
    ivec2 probe    = gid - angCoord * probeCount;
    int   dirIdx   = angCoord.y * angDim + angCoord.x;
    int   numDirs  = angDim * angDim;

    float angle   = (float(dirIdx) + 0.5) * (6.28318530718 / float(numDirs));
    vec2  dir     = vec2(cos(angle), sin(angle));
    vec2  probeUv = (vec2(probe) + 0.5) / float(probeCount);

    float tStart       = uRayParams.x;
    float tEnd         = uRayParams.y;
    float invWorldSpan = uRayParams.w;
    float worldSpan    = 1.0 / max(invWorldSpan, 1e-5);
    float texelMeters  = worldSpan / 256.0;

    float upperProbeSpacing = worldSpan / float(max(probeCount / 2, 1));
    float tEndEff = hasUpper ? (tEnd + 0.35 * upperProbeSpacing) : tEnd;

    vec3  rad   = vec3(0.0);
    float trans = 1.0;

    // Adaptive JFA-SDF Sphere-Tracing (0% thin-wall 0.25m skipping across 64m!)
    float t = tStart;
    for (int iter = 0; iter < 20; ++iter) {
        if (t >= tEndEff) break;
        vec2 sampleUv = probeUv + dir * (t * invWorldSpan);
        if (sampleUv.x < 0.0 || sampleUv.x > 1.0 || sampleUv.y < 0.0 || sampleUv.y > 1.0) {
            break;
        }
        float occ = texture(uOccluderGrid, sampleUv).r;
        if (occ >= 0.40) {
            trans = 0.0;
            break;
        }
        float sdfDist = texture(uSdfGrid, sampleUv).r;
        vec4  em      = texture(uEmissiveGrid, sampleUv);

        float maxSafe = (sdfDist > texelMeters * 1.2) ? (sdfDist * 0.88) : (texelMeters * 0.65);
        if (em.a > 0.02) {
            maxSafe = min(maxSafe, texelMeters * 1.15);
        }
        float dt = clamp(min(maxSafe, tEndEff - t), texelMeters * 0.55, 2.5);

        vec2 midUv = probeUv + dir * ((t + 0.5 * dt) * invWorldSpan);
        vec3 emMid = texture(uEmissiveGrid, clamp(midUv, vec2(0.0), vec2(1.0))).rgb;
        float atten = 1.0 / (1.0 + 0.018 * (t + 0.5 * dt));
        rad += trans * emMid * (dt * 0.90) * atten;

        float softOcc = texture(uOccluderGrid, clamp(midUv, vec2(0.0), vec2(1.0))).r;
        if (softOcc > 0.05) {
            trans *= clamp(1.0 - softOcc * (dt * 5.2), 0.0, 1.0);
            if (trans < 0.01) {
                trans = 0.0;
                break;
            }
        }
        t += dt;
    }

    // Coarse-to-fine Direction-First 4-Tap Hardware Bilinear Merge (GL_LINEAR)
    if (hasUpper && trans > 0.01) {
        int upperProbeCount = probeCount / 2;
        int upperAngDim     = angDim * 2;
        int baseUpperDir    = dirIdx * 4;

        vec2 upperPos = clamp((vec2(probe) + 0.5) * 0.5 - 0.5,
                              vec2(0.0), vec2(float(upperProbeCount - 1)));

        vec4 mergedUpper = vec4(0.0);
        for (int k = 0; k < 4; ++k) {
            int ud = baseUpperDir + k;
            ivec2 tileOrigin = ivec2(ud % upperAngDim, ud / upperAngDim) * upperProbeCount;
            vec2 uvUpper = (vec2(tileOrigin) + upperPos + 0.5) / 512.0;
            mergedUpper += texture(uUpperCascade, uvUpper);
        }
        mergedUpper *= 0.25;

        rad   += trans * mergedUpper.rgb;
        trans *= mergedUpper.a;
    }

    imageStore(uOutCascade, gid, vec4(rad, trans));
}
)GLSL";

// Compute Pass 3 (GI 2.0): Resolve Direction-First Cascade 0 -> 256x256 RGBA16F IrradianceTex
inline constexpr const char* kCsGiResolve = R"GLSL(#version 430 core
layout(local_size_x = 16, local_size_y = 16) in;

layout(binding = 0) uniform sampler2D uCascade0;
layout(binding = 1) uniform sampler2D uOccluderGrid;
layout(rgba16f, binding = 0) writeonly uniform image2D uIrradiance;

uniform vec4 uGridBounds;   // (centerX, centerZ, invWorldSpan, halfExtent)
uniform vec4 uCounts;       // (lightCount, wallCount, extraWallCount, 0)
uniform vec4 uLightPos[32]; // (wx, wz, radius, intensity)

vec3 FetchProbeIrr(ivec2 p) {
    ivec2 cp = clamp(p, ivec2(0), ivec2(255));
    return 0.25 * (
        texelFetch(uCascade0, cp + ivec2(  0,   0), 0).rgb +
        texelFetch(uCascade0, cp + ivec2(256,   0), 0).rgb +
        texelFetch(uCascade0, cp + ivec2(  0, 256), 0).rgb +
        texelFetch(uCascade0, cp + ivec2(256, 256), 0).rgb
    );
}

void main() {
    ivec2 gid = ivec2(gl_GlobalInvocationID.xy);
    if (gid.x >= 256 || gid.y >= 256) return;

    float occC = texelFetch(uOccluderGrid, gid, 0).r;
    vec3  irr  = FetchProbeIrr(gid) * 0.50;
    float wSum = 0.50;

    const ivec2 offs[4] = ivec2[4](ivec2(-1, 0), ivec2(1, 0), ivec2(0, -1), ivec2(0, 1));
    for (int k = 0; k < 4; ++k) {
        ivec2 np = clamp(gid + offs[k], ivec2(0), ivec2(255));
        float occN = texelFetch(uOccluderGrid, np, 0).r;
        float w = 0.125 * (1.0 - smoothstep(0.15, 0.55, abs(occN - occC)));
        irr  += FetchProbeIrr(np) * w;
        wSum += w;
    }
    irr /= max(wSum, 1e-4);

    vec2 uv = (vec2(gid) + 0.5) / 256.0;
    vec2 edgeD = min(uv, 1.0 - uv);
    float edgeFade = smoothstep(0.0, 0.065, min(edgeD.x, edgeD.y));

    float wallShadow = 1.0;
    int lCount = clamp(int(uCounts.x + 0.5), 0, 32);
    int wCount = int(uCounts.y + uCounts.z + 0.5);
    if (lCount > 0 && wCount > 0) {
        vec2 worldXZ = uGridBounds.xy + (uv - 0.5) * (2.0 * uGridBounds.w);
        float freeLight = 0.0;
        for (int i = 0; i < 32; ++i) {
            if (i >= lCount) break;
            vec4 lp = uLightPos[i];
            vec2 dv = worldXZ - lp.xy;
            float d2 = dot(dv, dv);
            if (d2 < 324.0) {
                freeLight += lp.w / (1.0 + 0.085 * d2);
            }
        }
        if (freeLight > 0.04) {
            float irrLuma = dot(irr, vec3(0.2126, 0.7152, 0.0722));
            float vis = clamp(irrLuma / max(freeLight * 0.30, 0.04), 0.0, 1.0);
            vis = max(vis, occC * 0.70);
            float rawShadow = mix(0.42, 1.0, smoothstep(0.04, 0.52, vis));
            wallShadow = mix(1.0, rawShadow, smoothstep(0.04, 0.22, freeLight) * edgeFade);
        }
    }

    // Soft tone-knee so overlapping fires remain rich golden-orange
    irr = (irr / (vec3(1.0) + irr * 0.42)) * edgeFade;
    imageStore(uIrradiance, gid, vec4(irr, wallShadow));
}
)GLSL";

// =============================================================================
// Level 2 World-Space Ground Composite Shaders (projected via curPV_)
// =============================================================================
inline constexpr const char* kL2GroundVs =
    "attribute vec2 a_pos;\n"
    "uniform mat4 u_pv;\n"
    "uniform vec4 u_bounds;\n" // (centerX, centerZ, halfExtent, yOffset)
    "varying vec2 v_uv;\n"
    "void main() {\n"
    "\tv_uv = a_pos * 0.5 + 0.5;\n"
    "\tvec2 wxz = u_bounds.xy + a_pos * u_bounds.z;\n"
    "\tgl_Position = u_pv * vec4(wxz.x, u_bounds.w, wxz.y, 1.0);\n"
    "}\n";

inline constexpr const char* kL2GroundFs =
    "#if defined(GL_ES)\n"
    "precision highp float;\n"
    "#endif\n"
    "uniform sampler2D u_irradiance;\n"
    "uniform vec4 u_params;\n" // (l2Gain, passMode: 0=wallShadow mul, 1=bounce albedo-mod, 0, 0)
    "varying vec2 v_uv;\n"
    "void main() {\n"
    "\tvec4 irr = texture2D(u_irradiance, v_uv);\n"
    "\tif (u_params.y < 0.5) {\n"
    "\t\tfloat s = mix(1.0, clamp(irr.a, 0.35, 1.0), clamp(u_params.x, 0.0, 1.0));\n"
    "\t\tgl_FragColor = vec4(s, s, s, 1.0);\n"
    "\t} else {\n"
    "\t\tvec3 bounce = clamp(max(irr.rgb, vec3(0.0)) * u_params.x, 0.0, 1.0);\n"
    "\t\tgl_FragColor = vec4(bounce, 1.0);\n"
    "\t}\n"
    "}\n";

// =============================================================================
// WorldGiEngine
// =============================================================================
class WorldGiEngine {
public:
    WorldGiEngine() = default;

    void SetOps(const GlGiOps& ops, bool nativeGl, bool computeSupported) noexcept {
        ops_              = ops;
        isNativeGl_       = nativeGl;
        computeSupported_ = nativeGl && computeSupported && ops_.HasGi2Jfa();
    }

    void SetExtraWalls(const float* xyzw, uint32_t wallCount, uint32_t gen) noexcept {
        if (gen == extraWallsGen_) return;
        extraWallsGen_ = gen;
        const uint32_t clamped = std::min(wallCount, kMaxGiExtraWalls);
        extraWallsCount_ = clamped;
        if (clamped > 0u && xyzw) {
            extraWallsCpu_.assign(xyzw, xyzw + static_cast<size_t>(clamped) * 4u);
        } else {
            extraWallsCpu_.clear();
        }
    }

    void OnContextReset(bool hasAliveCtx) noexcept {
        if (hasAliveCtx && ops_.IsL1Complete()) {
            DestroyAllResources();
        } else {
            ZeroHandles();
        }
        l1SceneW_  = 0;
        l1SceneH_  = 0;
        l1Ready_   = false;
        l1Failed_  = false;
        l2Ready_   = false;
        l2Failed_  = false;
        l1Active_  = false;
        l2Active_  = false;
        hasPrevIrr_ = false;
        extraWallsUploadedGen_ = 0u;
        lastGpuMs_ = 0.0f;
        l1GpuMs_   = 0.0f;
        l2GpuMs_   = 0.0f;
        querySlot_ = 0u;
    }

    void ReleaseIfIdle() noexcept {
        l1Active_  = false;
        l2Active_  = false;
        hasPrevIrr_ = false;
        lastGpuMs_ = 0.0f;
        l1GpuMs_   = 0.0f;
        l2GpuMs_   = 0.0f;
        if (!l1Ready_ && !l2Ready_ && texL1Scene_ == 0u && texEmissive_ == 0u) return;
        if (ops_.IsL1Complete()) {
            DestroyL1Targets();
            DestroyL2Targets();
        } else {
            ZeroTargetHandles();
        }
        l1Ready_ = false;
        l2Ready_ = false;
    }

    bool     IsActive() const noexcept { return l1Active_ || l2Active_; }
    bool     IsL2Ready() const noexcept { return l2Ready_ && !l2Failed_ && computeSupported_; }
    uint64_t L2DispatchCount() const noexcept { return l2Dispatches_; }
    float    LastGpuMs() const noexcept { return lastGpuMs_; }

    // -------------------------------------------------------------------------
    // Level 1: 256x144 Screen-Space Albedo-Modulated Warm Bounce (Pre-UI)
    // -------------------------------------------------------------------------
    bool RunL1PreUi(uint32_t targetFbo,
                    int32_t vpW,
                    int32_t vpH,
                    const GiConfig& cfg,
                    const SavedAttrib0& hostAttr0,
                    bool allowTimerQuery,
                    const hs_gl_cache::ThreadState* glCache = nullptr,
                    bool glCacheTrusted = false,
                    bool blendCacheTrusted = false) noexcept {
        if (cfg.mode < 1 || !std::isfinite(cfg.strength) || cfg.strength <= 0.001f) {
            ReleaseIfIdle();
            return false;
        }
        const float l1Str = std::clamp(cfg.strength, 0.0f, 2.0f) *
                            std::clamp(std::isfinite(cfg.l1Bounce) ? cfg.l1Bounce : 0.35f, 0.0f, 2.0f);
        if (l1Str <= 0.001f) {
            l1Active_ = false;
            l1GpuMs_  = 0.0f;
            lastGpuMs_ = l2Active_ ? l2GpuMs_ : 0.0f;
            return false;
        }
        if (l1Failed_ || !ops_.IsL1Complete() || vpW < 64 || vpH < 64) {
            l1Active_ = false;
            return false;
        }

        // Capture exact host GL state BEFORE any GL mutation (gl_state_cache=0 invariant!)
        const SavedHostState host = CaptureHostState(glCache, glCacheTrusted, blendCacheTrusted);

        if (!EnsureL1Resources(vpW, vpH)) {
            RestoreHostState(host, &hostAttr0);
            l1Failed_ = true;
            l1Active_ = false;
            return false;
        }

        // Non-blocking GPU timer query
        if (allowTimerQuery) {
            HarvestTimerQueries();
        }
        const bool canQuery = allowTimerQuery && ops_.HasTimerQuery() && EnsureQueries();
        uint32_t curQuery = 0u;
        if (canQuery) {
            curQuery = queries_[querySlot_];
            ops_.glBeginQuery(kGlTimeElapsed, curQuery);
        }

        // 1. Copy finished world scene from targetFbo -> fboL1Scene_ (1:1 nearest)
        ops_.glDisable(kGlScissorTest);
        ops_.glDisable(kGlStencilTest);
        ops_.glDisable(kGlDepthTest);
        ops_.glDisable(kGlCullFace);
        ops_.glDisable(kGlBlend);
        ops_.glDepthMask(0);
        ops_.glColorMask(1, 1, 1, 1);

        ops_.glBindFramebuffer(kGlReadFramebuffer, targetFbo);
        ops_.glBindFramebuffer(kGlDrawFramebuffer, fboL1Scene_);
        ops_.glBlitFramebuffer(0, 0, vpW, vpH, 0, 0, vpW, vpH, kGlColorBufferBit, kGlNearest);

        // Bind shared fullscreen quad VBO
        ops_.glBindBuffer(kGlArrayBuffer, quadVbo_);
        ops_.glEnableVertexAttribArray(0u);
        ops_.glVertexAttribPointer(0u, 2, kGlFloat, 0, 8, nullptr);

        // 2. Karis anti-flicker extract -> 256x144
        ops_.glBindFramebuffer(kGlFramebuffer, fboL1_256A_);
        ops_.glViewport(0, 0, 256, 144);
        ops_.glUseProgram(progL1Extract_);
        ops_.glActiveTexture(kGlTexture0);
        ops_.glBindTexture(kGlTexture2D, texL1Scene_);
        if (locL1ExtTexel_ >= 0) {
            ops_.glUniform4f(locL1ExtTexel_,
                             1.0f / static_cast<float>(vpW),
                             1.0f / static_cast<float>(vpH),
                             0.16f, 1.0f);
        }
        ops_.glDrawArrays(kGlTriangleStrip, 0, 4);

        // 3. 3-level Dual-Kawase wide diffusion: 256x144 -> 128x72 -> 64x36 -> 128x72 -> 256x144
        DrawKawase(progL1Down_, locL1DownHp_, fboL1_128_,   texL1_256A_, 128,  72, 1.25f);
        DrawKawase(progL1Down_, locL1DownHp_, fboL1_64_,    texL1_128_,   64,  36, 1.50f);
        DrawKawase(progL1Up_,   locL1UpHp_,   fboL1_128Up_, texL1_64_,   128,  72, 1.50f);
        DrawKawase(progL1Up_,   locL1UpHp_,   fboL1_256Up_, texL1_128Up_, 256, 144, 1.25f);

        // 4. Albedo-modulated composite back onto targetFbo (strictly pre-UI!)
        ops_.glBindFramebuffer(kGlFramebuffer, targetFbo);
        ops_.glViewport(0, 0, vpW, vpH);
        ops_.glUseProgram(progL1Comp_);
        ops_.glActiveTexture(kGlTexture0);
        ops_.glBindTexture(kGlTexture2D, texL1Scene_);
        ops_.glActiveTexture(kGlTexture0 + 1u);
        ops_.glBindTexture(kGlTexture2D, texL1_256Up_);
        if (locL1CompParams_ >= 0) {
            // kappa_l1: scaled cleanly so default l1Bounce=0.35 * strength=1.0 produces rich, non-washed bounce
            ops_.glUniform4f(locL1CompParams_, l1Str * 1.15f, 0.0f, 0.0f, 0.0f);
        }
        ops_.glDrawArrays(kGlTriangleStrip, 0, 4);

        if (canQuery) {
            ops_.glEndQuery(kGlTimeElapsed);
            queryArmed_[querySlot_] = true;
            queryIsL2_[querySlot_]  = false;
            querySlot_ = (querySlot_ + 1u) & 3u;
        }

        RestoreHostState(host, &hostAttr0);
        l1Active_  = true;
        lastGpuMs_ = l1GpuMs_ + (l2Active_ ? l2GpuMs_ : 0.0f);
        return true;
    }

    // -------------------------------------------------------------------------
    // Level 2: World-Space 4-Level Compute Shader 2D Radiance Cascades
    //   Runs on PrimaryRT right after CompositeGroundQuad, BEFORE standing entities.
    // -------------------------------------------------------------------------
    bool RunL2WorldGround(uint32_t primaryFbo,
                          const int32_t vp[4],
                          const float curPV[16],
                          float camX,
                          float camZ,
                          uint32_t shadowHeightTex,
                          const float shadowBounds[4],
                           uint32_t shadowContentGen,
                          const GiConfig& cfg,
                          const SavedAttrib0& hostAttr0,
                          bool allowTimerQuery,
                           const hs_gl_cache::ThreadState* glCache = nullptr,
                           bool glCacheTrusted = false,
                           bool blendCacheTrusted = false) noexcept {
        if (cfg.mode < 2 || !std::isfinite(cfg.strength) || cfg.strength <= 0.001f) {
            l2Active_ = false;
            l2GpuMs_  = 0.0f;
            if (cfg.mode < 1 || cfg.strength <= 0.001f) {
                ReleaseIfIdle();
            }
            return false;
        }
        const float l2Str = std::clamp(cfg.strength, 0.0f, 2.0f) *
                            std::clamp(std::isfinite(cfg.l2Bounce) ? cfg.l2Bounce : 0.85f, 0.0f, 2.0f);
        if (l2Str <= 0.001f || cfg.lightCount == 0u || !curPV || vp[2] < 64 || vp[3] < 64) {
            l2Active_ = false;
            l2GpuMs_  = 0.0f;
            return false;
        }
        if (!computeSupported_ || l2Failed_) {
            l2Active_ = false;
            return false;
        }

        // Capture exact host GL state BEFORE any GL mutation (gl_state_cache=0 invariant!)
        const SavedHostState host = CaptureHostState(glCache, glCacheTrusted, blendCacheTrusted);

        if (!EnsureL2Resources()) {
            RestoreHostState(host, &hostAttr0);
            l2Failed_ = true;
            l2Ready_  = false;
            l2Active_ = false;
            if (ops_.logFn) {
                ops_.logFn("[VISUAL][GI_L2] Compute Radiance Cascades init failed; falling back cleanly to L1.");
            }
            return false;
        }

        // Snap grid center to 1.0m (4 base texels = 1 Cascade-1 probe) -> zero camera pan shimmer
        const float safeCx = std::isfinite(camX) ? camX : 0.0f;
        const float safeCz = std::isfinite(camZ) ? camZ : 0.0f;
        const float snapCx = std::floor(safeCx + 0.5f);
        const float snapCz = std::floor(safeCz + 0.5f);
        const float invWorldSpan = 1.0f / (2.0f * kL2HalfExtent);

        // Pack uniform arrays for lights (max 32) and walls (max 128)
        const uint32_t lCnt = std::min(cfg.lightCount, kMaxGiLights);
        const uint32_t wCnt = std::min(cfg.wallCount, kMaxGiWalls);
        float lightPos[kMaxGiLights * 4u]{};
        float lightCol[kMaxGiLights * 4u]{};
        for (uint32_t i = 0u; i < lCnt; ++i) {
            const auto& l = cfg.lights[i];
            lightPos[i * 4u + 0u] = l.wx;
            lightPos[i * 4u + 1u] = l.wz;
            lightPos[i * 4u + 2u] = std::clamp(l.radius, 0.35f, 4.0f);
            lightPos[i * 4u + 3u] = std::clamp(l.intensity, 0.0f, 6.0f);
            lightCol[i * 4u + 0u] = std::clamp(l.r, 0.0f, 3.0f);
            lightCol[i * 4u + 1u] = std::clamp(l.g, 0.0f, 3.0f);
            lightCol[i * 4u + 2u] = std::clamp(l.b, 0.0f, 3.0f);
            lightCol[i * 4u + 3u] = 0.0f;
        }
        const uint32_t exCnt = std::min(extraWallsCount_, kMaxGiExtraWalls);
        const uint32_t totalWallCount = wCnt + exCnt;
        wallInputCpu_.clear();
        wallInputCpu_.reserve(static_cast<size_t>(totalWallCount) * 4u);
        uint32_t wallSig = 2166136261u;
        auto appendWall = [&](float wx, float wz, float radius, float extra) {
            const float row[4] = { wx, wz, radius, extra };
            const uint8_t* bytes = reinterpret_cast<const uint8_t*>(row);
            for (size_t bi = 0u; bi < sizeof(row); ++bi) wallSig = (wallSig ^ bytes[bi]) * 16777619u;
            wallInputCpu_.insert(wallInputCpu_.end(), row, row + 4u);
        };
        for (uint32_t i = 0u; i < wCnt; ++i) {
            const auto& w = cfg.walls[i];
            appendWall(w.wx, w.wz, std::clamp(w.radius, 0.25f, 3.0f), 0.0f);
        }
        for (uint32_t i = 0u; i < exCnt; ++i) {
            const float* w = extraWallsCpu_.data() + static_cast<size_t>(i) * 4u;
            appendWall(w[0], w[1], w[2], w[3]);
        }
        wallSig ^= extraWallsGen_ + 0x9e3779b9u + (wallSig << 6) + (wallSig >> 2);
        const bool rebuildWallBins = cachedWallSnapX_ != snapCx || cachedWallSnapZ_ != snapCz ||
                                     cachedWallSig_ != wallSig || cachedExtraWallsGen_ != extraWallsGen_;
        if (rebuildWallBins) {
            BuildGiWallBins(wallInputCpu_.data(), totalWallCount, snapCx, snapCz, wallBins_);
            wallSsboCpu_.assign(512u + wallBins_.indices.size() + wallInputCpu_.size(), 0u);
            std::copy(wallBins_.ranges.begin(), wallBins_.ranges.end(), wallSsboCpu_.begin());
            const size_t indexOffset = 512u;
            std::copy(wallBins_.indices.begin(), wallBins_.indices.end(), wallSsboCpu_.begin() + indexOffset);
            const size_t wallOffset = indexOffset + wallBins_.indices.size();
            if (!wallInputCpu_.empty()) {
                std::memcpy(wallSsboCpu_.data() + wallOffset, wallInputCpu_.data(), wallInputCpu_.size() * sizeof(float));
            }
            cachedWallSnapX_ = snapCx; cachedWallSnapZ_ = snapCz;
            cachedWallSig_ = wallSig; cachedExtraWallsGen_ = extraWallsGen_;
            wallSsboDirty_ = true;
        }
        LARGE_INTEGER nowQpc{};
        QueryPerformanceCounter(&nowQpc);
        LARGE_INTEGER qpcFreq{};
        QueryPerformanceFrequency(&qpcFreq);
        const double qpcFrequency = (qpcFreq.QuadPart > 0) ? static_cast<double>(qpcFreq.QuadPart) : 1.0;
        const double elapsedMs = lastComputeQpc_ > 0 ?
            (static_cast<double>(nowQpc.QuadPart - lastComputeQpc_) * 1000.0 / qpcFrequency) : 1.0e9;
        bool lightStateMatches = (lastLightCount_ == lCnt);
        for (uint32_t i = 0u; i < lCnt && lightStateMatches; ++i) {
            for (uint32_t k = 0u; k < 4u; ++k) {
                if (std::fabs(lightPos[i * 4u + k] - lastLightPos_[i * 4u + k]) >= 0.02f ||
                    std::fabs(lightCol[i * 4u + k] - lastLightCol_[i * 4u + k]) >= 0.02f) lightStateMatches = false;
            }
        }
        bool shadowStateMatches = (shadowHeightTex == lastShadowHeightTex_);
        if (shadowStateMatches && shadowBounds) {
            for (uint32_t i = 0u; i < 4u; ++i) if (std::fabs(shadowBounds[i] - lastShadowBounds_[i]) >= 0.02f) shadowStateMatches = false;
        }
        const bool skipCompute = hasPrevIrr_ && texIrradiance_ != 0u &&
            snapCx == lastSnapCx_ && snapCz == lastSnapCz_ && wallSig == lastWallSig_ &&
            lightStateMatches && shadowStateMatches && shadowContentGen == lastShadowContentGen_ && cfg.mode == lastMode_ &&
            cfg.strength == lastConfigStrength_ && l2Str == lastStrength_ && elapsedMs < 16.5;
        if (allowTimerQuery && !skipCompute) HarvestTimerQueries();
        const bool canQuery = !skipCompute && allowTimerQuery && ops_.HasTimerQuery() && EnsureQueries();
        uint32_t curQuery = 0u;
        if (canQuery) {
            curQuery = queries_[querySlot_];
            ops_.glBeginQuery(kGlTimeElapsed, curQuery);
        }

        // ---- Compute Pass 1 (GI 2.0): Build EmissiveGrid + OccluderGrid (conservative 16x16 wall bins) ----

        if (!skipCompute) {
        ops_.glBindBuffer(kGlShaderStorageBuffer, ssboWalls_);
        if (wallSsboDirty_) {
            ops_.glBufferData(kGlShaderStorageBuffer,
                              static_cast<intptr_t>(wallSsboCpu_.size() * sizeof(uint32_t)),
                              wallSsboCpu_.data(), kGlDynamicDraw);
            wallSsboDirty_ = false;
        }
        ops_.glBindBuffer(kGlShaderStorageBuffer, 0u);
        ops_.glBindBufferBase(kGlShaderStorageBuffer, 6u, ssboWalls_);

        ops_.glUseProgram(progCsBuildGrid_);
        if (locBuildGridBounds_ >= 0) {
            ops_.glUniform4f(locBuildGridBounds_, snapCx, snapCz, invWorldSpan, kL2HalfExtent);
        }
        if (locBuildBinIndexOffset_ >= 0) ops_.glUniform1i(locBuildBinIndexOffset_, 512);
        if (locBuildWallDataOffset_ >= 0) ops_.glUniform1i(locBuildWallDataOffset_, static_cast<int32_t>(512u + wallBins_.indices.size()));
        if (locBuildShadowBounds_ >= 0) {
            if (shadowHeightTex != 0u && shadowBounds) {
                ops_.glUniform4f(locBuildShadowBounds_, shadowBounds[0], shadowBounds[1], shadowBounds[2], 1.0f);
            } else {
                ops_.glUniform4f(locBuildShadowBounds_, 0.0f, 0.0f, 0.0f, 0.0f);
            }
        }
        if (locBuildCounts_ >= 0) {
            ops_.glUniform4f(locBuildCounts_,
                             static_cast<float>(lCnt),
                             static_cast<float>(totalWallCount),
                             0.0f,
                             0.38f);
        }
        if (locBuildPrevBounds_ >= 0) {
            ops_.glUniform4f(locBuildPrevBounds_,
                             prevGridBounds_[0], prevGridBounds_[1],
                             prevGridBounds_[2], hasPrevIrr_ ? 1.0f : 0.0f);
        }
        if (lCnt > 0u) {
            if (locBuildLightPos_ >= 0) ops_.glUniform4fv(locBuildLightPos_, static_cast<int32_t>(lCnt), lightPos);
            if (locBuildLightCol_ >= 0) ops_.glUniform4fv(locBuildLightCol_, static_cast<int32_t>(lCnt), lightCol);
        }
        ops_.glActiveTexture(kGlTexture0);
        ops_.glBindTexture(kGlTexture2D, shadowHeightTex);
        ops_.glActiveTexture(kGlTexture0 + 6u);
        ops_.glBindTexture(kGlTexture2D, texPrevIrr_);
        ops_.glBindImageTexture(0u, texEmissive_, 0, 0, 0, kGlWriteOnly, kGlRgba16f);
        ops_.glBindImageTexture(1u, texOccluder_, 0, 0, 0, kGlWriteOnly, kGlR8);
        ops_.glDispatchCompute(16u, 16u, 1u); // 256 / 16 = 16
        ops_.glMemoryBarrier(kGlTextureFetchBarrier | kGlShaderImageAccessBarrier);

        // ---- Compute Pass 1B (GI 2.0): 8-Pass Jump Flooding Algorithm -> Exact Euclidean SDF ----
        ops_.glUseProgram(progJfaSeed_);
        ops_.glActiveTexture(kGlTexture0 + 1u);
        ops_.glBindTexture(kGlTexture2D, texOccluder_);
        ops_.glBindImageTexture(5u, texJfaA_, 0, 0, 0, kGlWriteOnly, kGlRg16f);
        ops_.glDispatchCompute(16u, 16u, 1u);
        ops_.glMemoryBarrier(kGlTextureFetchBarrier | kGlShaderImageAccessBarrier);

        ops_.glUseProgram(progJfaStep_);
        uint32_t jIn = texJfaA_, jOut = texJfaB_;
        for (int step = 128; step >= 1; step >>= 1) {
            ops_.glActiveTexture(kGlTexture0 + 5u);
            ops_.glBindTexture(kGlTexture2D, jIn);
            ops_.glBindImageTexture(5u, jOut, 0, 0, 0, kGlWriteOnly, kGlRg16f);
            if (locJfaStep_ >= 0) ops_.glUniform1i(locJfaStep_, step);
            ops_.glDispatchCompute(16u, 16u, 1u);
            ops_.glMemoryBarrier(kGlTextureFetchBarrier | kGlShaderImageAccessBarrier);
            const uint32_t tmp = jIn; jIn = jOut; jOut = tmp;
        }

        ops_.glUseProgram(progJfaSdf_);
        ops_.glActiveTexture(kGlTexture0 + 5u);
        ops_.glBindTexture(kGlTexture2D, jIn);
        ops_.glActiveTexture(kGlTexture0 + 1u);
        ops_.glBindTexture(kGlTexture2D, texOccluder_);
        ops_.glBindImageTexture(5u, texSdf_, 0, 0, 0, kGlWriteOnly, kGlR16f);
        if (locJfaWorldSpan_ >= 0) ops_.glUniform1f(locJfaWorldSpan_, 2.0f * kL2HalfExtent);
        ops_.glDispatchCompute(16u, 16u, 1u);
        ops_.glMemoryBarrier(kGlTextureFetchBarrier | kGlShaderImageAccessBarrier);

        // ---- Compute Pass 2 (GI 2.0): 4-Level Direction-First JFA-SDF 2D Radiance Cascades ----
        ops_.glUseProgram(progCsCascade_);
        ops_.glActiveTexture(kGlTexture0);
        ops_.glBindTexture(kGlTexture2D, texEmissive_);
        ops_.glActiveTexture(kGlTexture0 + 1u);
        ops_.glBindTexture(kGlTexture2D, texOccluder_);
        ops_.glActiveTexture(kGlTexture0 + 5u);
        ops_.glBindTexture(kGlTexture2D, texSdf_);

        struct CascadeDesc {
            float probeCount;
            float angDim;
            float tStart;
            float tEnd;
            float steps;
        };
        static constexpr CascadeDesc kCascades[4] = {
            { 256.0f,  2.0f,  0.0f,  2.0f,  6.0f }, // c=0
            { 128.0f,  4.0f,  2.0f,  6.0f,  8.0f }, // c=1
            {  64.0f,  8.0f,  6.0f, 16.0f, 12.0f }, // c=2
            {  32.0f, 16.0f, 16.0f, 38.0f, 14.0f }, // c=3
        };
        uint32_t upperTex = 0u;
        uint32_t outTex   = texCascA_;
        for (int c = 3; c >= 0; --c) {
            const auto& cd = kCascades[c];
            const bool hasUpper = (c < 3);
            ops_.glActiveTexture(kGlTexture0 + 2u);
            ops_.glBindTexture(kGlTexture2D, hasUpper ? upperTex : texCascB_);
            ops_.glBindImageTexture(0u, outTex, 0, 0, 0, kGlWriteOnly, kGlRgba16f);
            if (locCascParams_ >= 0) {
                ops_.glUniform4f(locCascParams_, static_cast<float>(c), cd.probeCount, cd.angDim, hasUpper ? 1.0f : 0.0f);
            }
            if (locCascRayParams_ >= 0) {
                ops_.glUniform4f(locCascRayParams_, cd.tStart, cd.tEnd, cd.steps, invWorldSpan);
            }
            ops_.glDispatchCompute(32u, 32u, 1u);
            ops_.glMemoryBarrier(kGlTextureFetchBarrier | kGlShaderImageAccessBarrier);
            upperTex = outTex;
            outTex   = (outTex == texCascA_) ? texCascB_ : texCascA_;
        }

        // ---- Compute Pass 3 (GI 2.0): Resolve Direction-First Cascade 0 -> IrradianceTex ----
        ops_.glUseProgram(progCsResolve_);
        ops_.glActiveTexture(kGlTexture0);
        ops_.glBindTexture(kGlTexture2D, upperTex);
        ops_.glActiveTexture(kGlTexture0 + 1u);
        ops_.glBindTexture(kGlTexture2D, texOccluder_);
        ops_.glBindImageTexture(0u, texIrradiance_, 0, 0, 0, kGlWriteOnly, kGlRgba16f);
        if (locResGridBounds_ >= 0) {
            ops_.glUniform4f(locResGridBounds_, snapCx, snapCz, invWorldSpan, kL2HalfExtent);
        }
        if (locResCounts_ >= 0) {
            ops_.glUniform4f(locResCounts_, static_cast<float>(lCnt), static_cast<float>(totalWallCount), 0.0f, 0.0f);
        }
        if (lCnt > 0u && locResLightPos_ >= 0) {
            ops_.glUniform4fv(locResLightPos_, static_cast<int32_t>(lCnt), lightPos);
        }
        ops_.glDispatchCompute(16u, 16u, 1u);
        ops_.glMemoryBarrier(kGlTextureFetchBarrier | kGlShaderImageAccessBarrier | kGlTextureUpdateBarrier);

        // Save current irradiance for next frame's world-reprojected multi-bounce
        if (texPrevIrr_ != 0u && ops_.glCopyImageSubData) {
            ops_.glCopyImageSubData(texIrradiance_, kGlTexture2D, 0, 0, 0, 0,
                                    texPrevIrr_,    kGlTexture2D, 0, 0, 0, 0,
                                    kL2GridRes, kL2GridRes, 1);
            prevGridBounds_[0] = snapCx;
            prevGridBounds_[1] = snapCz;
            prevGridBounds_[2] = invWorldSpan;
            prevGridBounds_[3] = kL2HalfExtent;
            hasPrevIrr_ = true;
        }
        ++l2Dispatches_;
        lastSnapCx_ = snapCx; lastSnapCz_ = snapCz;
        lastWallSig_ = wallSig; lastMode_ = cfg.mode; lastStrength_ = l2Str; lastConfigStrength_ = cfg.strength;
        lastLightCount_ = lCnt;
        std::memcpy(lastLightPos_, lightPos, sizeof(lightPos));
        std::memcpy(lastLightCol_, lightCol, sizeof(lightCol));
        lastShadowHeightTex_ = shadowHeightTex;
        lastShadowContentGen_ = shadowContentGen;
        if (shadowBounds) std::memcpy(lastShadowBounds_, shadowBounds, sizeof(lastShadowBounds_));
        else std::memset(lastShadowBounds_, 0, sizeof(lastShadowBounds_));
        lastComputeQpc_ = nowQpc.QuadPart;
        }

        // ---- World-Space Ground Composite onto PrimaryRT (via curPV_, strictly BEFORE standing entities) ----
        ops_.glBindFramebuffer(kGlFramebuffer, primaryFbo);
        ops_.glViewport(vp[0], vp[1], vp[2], vp[3]);
        ops_.glDisable(kGlDepthTest);
        ops_.glDepthMask(0);
        ops_.glDisable(kGlCullFace);
        ops_.glDisable(kGlScissorTest);
        ops_.glDisable(kGlStencilTest);
        ops_.glColorMask(1, 1, 1, 0); // Preserve PrimaryRT alpha!
        ops_.glEnable(kGlBlend);
        ops_.glBlendEquation(kGlFuncAdd);

        ops_.glUseProgram(progL2Ground_);
        ops_.glActiveTexture(kGlTexture0);
        ops_.glBindTexture(kGlTexture2D, texIrradiance_);
        if (locL2GroundPV_ >= 0) {
            ops_.glUniformMatrix4fv(locL2GroundPV_, 1, 0, curPV);
        }
        if (locL2GroundBounds_ >= 0) {
            ops_.glUniform4f(locL2GroundBounds_, snapCx, snapCz, kL2HalfExtent, 0.05f);
        }

        ops_.glBindBuffer(kGlArrayBuffer, quadVbo_);
        ops_.glEnableVertexAttribArray(0u);
        ops_.glVertexAttribPointer(0u, 2, kGlFloat, 0, 8, nullptr);

        // Draw 1: Wall-occlusion shadow suppression (GL_ZERO, GL_SRC_COLOR) when walls are present
        if (wCnt > 0u || exCnt > 0u) {
            ops_.glBlendFunc(kGlZero, kGlSrcColor);
            if (locL2GroundParams_ >= 0) {
                ops_.glUniform4f(locL2GroundParams_, std::clamp(l2Str, 0.0f, 1.0f), 0.0f, 0.0f, 0.0f);
            }
            ops_.glDrawArrays(kGlTriangleStrip, 0, 4);
        }

        // Draw 2: Albedo-modulated warm Radiance Cascades irradiance bounce (GL_DST_COLOR, GL_ONE)
        ops_.glBlendFunc(kGlDstColor, kGlOne);
        if (locL2GroundParams_ >= 0) {
            ops_.glUniform4f(locL2GroundParams_, l2Str * 1.15f, 1.0f, 0.0f, 0.0f);
        }
        ops_.glDrawArrays(kGlTriangleStrip, 0, 4);

        if (canQuery) {
            ops_.glEndQuery(kGlTimeElapsed);
            queryArmed_[querySlot_] = true;
            queryIsL2_[querySlot_]  = true;
            querySlot_ = (querySlot_ + 1u) & 3u;
        }

        RestoreHostState(host, &hostAttr0);
        l2Active_  = true;
        lastGpuMs_ = l2GpuMs_ + (l1Active_ ? l1GpuMs_ : 0.0f);
        return true;
    }

private:
    struct SavedHostState {
        int32_t drawFbo        = 0;
        int32_t readFbo        = 0;
        int32_t program        = 0;
        int32_t vp[4]          = { 0, 0, 1280, 720 };
        int32_t activeTex      = static_cast<int32_t>(kGlTexture0);
        int32_t tex0           = 0;
        int32_t tex1           = 0;
        int32_t tex2           = 0;
        int32_t tex3           = 0;
        int32_t tex4           = 0;
        int32_t tex5           = 0;
        int32_t tex6           = 0;
        int32_t arrayBuf       = 0;
        int32_t ssbo6          = 0;
        int32_t ssboGeneric    = 0;
        int64_t ssbo6Start     = 0;
        int64_t ssbo6Size      = 0;
        int32_t colorMask[4]   = { 1, 1, 1, 1 };
        int32_t depthMask      = 1;
        int32_t blendEqRgb     = static_cast<int32_t>(kGlFuncAdd);
        int32_t blendEqAlpha   = static_cast<int32_t>(kGlFuncAdd);
        int32_t blendSrcRgb    = static_cast<int32_t>(kGlOne);
        int32_t blendDstRgb    = static_cast<int32_t>(kGlZero);
        int32_t blendSrcAlpha  = static_cast<int32_t>(kGlOne);
        int32_t blendDstAlpha  = static_cast<int32_t>(kGlZero);
        bool    blend          = false;
        bool    depthTest      = false;
        bool    cullFace       = false;
        bool    scissorTest    = false;
        bool    stencilTest    = false;
    };

    SavedHostState CaptureHostState(const hs_gl_cache::ThreadState* glCache,
                                    bool glCacheTrusted, bool blendCacheTrusted) noexcept {
        SavedHostState s{};
        const bool trust = glCache && glCacheTrusted;
        ops_.glGetIntegerv(kGlDrawFramebufferBinding, &s.drawFbo);
        ops_.glGetIntegerv(kGlReadFramebufferBinding, &s.readFbo);
        if (trust && glCache->curProgram != hs_gl_cache::kInvalidId) s.program = static_cast<int32_t>(glCache->curProgram);
        else ops_.glGetIntegerv(kGlCurrentProgram, &s.program);
        if (trust && glCache->vpValid) std::memcpy(s.vp, glCache->vp, sizeof(s.vp));
        else ops_.glGetIntegerv(kGlViewport, s.vp);
        if (trust && glCache->activeUnit >= 0) s.activeTex = static_cast<int32_t>(kGlTexture0) + glCache->activeUnit;
        else ops_.glGetIntegerv(kGlActiveTexture, &s.activeTex);
        if (trust && glCache->boundArrayBuf != hs_gl_cache::kInvalidId) s.arrayBuf = static_cast<int32_t>(glCache->boundArrayBuf);
        else ops_.glGetIntegerv(kGlArrayBufferBinding, &s.arrayBuf);
        if (computeSupported_ && ops_.glGetIntegeri_v) {
            ops_.glGetIntegerv(kGlShaderStorageBufferBinding, &s.ssboGeneric);
            ops_.glGetIntegeri_v(kGlShaderStorageBufferBinding, 6u, &s.ssbo6);
            if (s.ssbo6 != 0 && ops_.glGetInteger64i_v) {
                ops_.glGetInteger64i_v(kGlShaderStorageBufferStart, 6u, &s.ssbo6Start);
                ops_.glGetInteger64i_v(kGlShaderStorageBufferSize, 6u, &s.ssbo6Size);
            }
        }
        if (trust && glCache->colorMask >= 0) {
            const int32_t mask = glCache->colorMask;
            for (int i = 0; i < 4; ++i) s.colorMask[i] = (mask >> i) & 1;
        } else ops_.glGetIntegerv(kGlColorWritemask, s.colorMask);
        if (trust && glCache->depthMask >= 0) s.depthMask = glCache->depthMask;
        else ops_.glGetIntegerv(kGlDepthWritemask, &s.depthMask);
        if (trust && blendCacheTrusted && glCache->blendEq != hs_gl_cache::kInvalidId) {
            s.blendEqRgb = s.blendEqAlpha = static_cast<int32_t>(glCache->blendEq);
        } else {
            ops_.glGetIntegerv(kGlBlendEquationRgb, &s.blendEqRgb);
            ops_.glGetIntegerv(kGlBlendEquationAlpha, &s.blendEqAlpha);
        }
        if (trust && blendCacheTrusted && glCache->blendSrc != hs_gl_cache::kInvalidId && glCache->blendDst != hs_gl_cache::kInvalidId) {
            s.blendSrcRgb = s.blendSrcAlpha = static_cast<int32_t>(glCache->blendSrc);
            s.blendDstRgb = s.blendDstAlpha = static_cast<int32_t>(glCache->blendDst);
        } else {
            ops_.glGetIntegerv(kGlBlendSrcRgb, &s.blendSrcRgb);
            ops_.glGetIntegerv(kGlBlendDstRgb, &s.blendDstRgb);
            ops_.glGetIntegerv(kGlBlendSrcAlpha, &s.blendSrcAlpha);
            ops_.glGetIntegerv(kGlBlendDstAlpha, &s.blendDstAlpha);
        }
        auto cap = [&](uint32_t glCap, size_t cacheIdx) noexcept {
            if (trust && cacheIdx < hs_gl_cache::kNumCaps && glCache->caps[cacheIdx] >= 0) return glCache->caps[cacheIdx] != 0;
            return ops_.glIsEnabled && ops_.glIsEnabled(glCap) != 0;
        };
        s.blend = cap(kGlBlend, 0u);
        s.depthTest = cap(kGlDepthTest, 1u);
        s.cullFace = cap(kGlCullFace, 2u);
        s.scissorTest = cap(kGlScissorTest, 3u);
        s.stencilTest = cap(kGlStencilTest, 4u);
        auto getTex = [&](uint32_t unit, int32_t& dst) noexcept {
            if (trust && unit < hs_gl_cache::kMaxTexUnits && glCache->boundTex2D[unit] != hs_gl_cache::kInvalidId) {
                dst = static_cast<int32_t>(glCache->boundTex2D[unit]);
            } else {
                ops_.glActiveTexture(kGlTexture0 + unit);
                ops_.glGetIntegerv(kGlTextureBinding2D, &dst);
            }
        };
        getTex(0u, s.tex0); getTex(1u, s.tex1); getTex(2u, s.tex2);
        getTex(3u, s.tex3); getTex(4u, s.tex4); getTex(5u, s.tex5); getTex(6u, s.tex6);
        return s;
    }

    void RestoreHostState(const SavedHostState& s, const SavedAttrib0* attr0) noexcept {
        ops_.glBindFramebuffer(kGlDrawFramebuffer, static_cast<uint32_t>(s.drawFbo));
        ops_.glBindFramebuffer(kGlReadFramebuffer, static_cast<uint32_t>(s.readFbo));
        ops_.glViewport(s.vp[0], s.vp[1], s.vp[2], s.vp[3]);
        ops_.glColorMask(static_cast<uint8_t>(s.colorMask[0] != 0),
                         static_cast<uint8_t>(s.colorMask[1] != 0),
                         static_cast<uint8_t>(s.colorMask[2] != 0),
                         static_cast<uint8_t>(s.colorMask[3] != 0));
        ops_.glDepthMask(static_cast<uint8_t>(s.depthMask != 0));
        if (s.blend)       ops_.glEnable(kGlBlend);       else ops_.glDisable(kGlBlend);
        if (s.depthTest)   ops_.glEnable(kGlDepthTest);   else ops_.glDisable(kGlDepthTest);
        if (s.cullFace)    ops_.glEnable(kGlCullFace);    else ops_.glDisable(kGlCullFace);
        if (s.scissorTest) ops_.glEnable(kGlScissorTest); else ops_.glDisable(kGlScissorTest);
        if (s.stencilTest) ops_.glEnable(kGlStencilTest); else ops_.glDisable(kGlStencilTest);
        if (ops_.glBlendEquationSeparate) {
            ops_.glBlendEquationSeparate(static_cast<uint32_t>(s.blendEqRgb),
                                         static_cast<uint32_t>(s.blendEqAlpha));
        } else {
            ops_.glBlendEquation(static_cast<uint32_t>(s.blendEqRgb));
        }
        if (ops_.glBlendFuncSeparate) {
            ops_.glBlendFuncSeparate(static_cast<uint32_t>(s.blendSrcRgb),
                                     static_cast<uint32_t>(s.blendDstRgb),
                                     static_cast<uint32_t>(s.blendSrcAlpha),
                                     static_cast<uint32_t>(s.blendDstAlpha));
        } else {
            ops_.glBlendFunc(static_cast<uint32_t>(s.blendSrcRgb),
                             static_cast<uint32_t>(s.blendDstRgb));
        }
        if (attr0) {
            if (!attr0->enabled) {
                ops_.glDisableVertexAttribArray(0u);
            }
            ops_.glBindBuffer(kGlArrayBuffer, static_cast<uint32_t>(s.arrayBuf));
            if (attr0->valid) {
                if (attr0->buffer != static_cast<uint32_t>(s.arrayBuf)) {
                    ops_.glBindBuffer(kGlArrayBuffer, attr0->buffer);
                    ops_.glVertexAttribPointer(0u, attr0->size, attr0->type,
                                               attr0->normalized, attr0->stride, attr0->pointer);
                    ops_.glBindBuffer(kGlArrayBuffer, static_cast<uint32_t>(s.arrayBuf));
                } else {
                    ops_.glVertexAttribPointer(0u, attr0->size, attr0->type,
                                               attr0->normalized, attr0->stride, attr0->pointer);
                }
            }
        } else {
            ops_.glDisableVertexAttribArray(0u);
            ops_.glBindBuffer(kGlArrayBuffer, static_cast<uint32_t>(s.arrayBuf));
        }
        if (computeSupported_ && ops_.glGetIntegeri_v && ops_.glBindBufferBase && ops_.glBindBuffer) {
            if (s.ssbo6 != 0 && s.ssbo6Start >= 0 && s.ssbo6Size > 0 && ops_.glGetInteger64i_v && ops_.glBindBufferRange) {
                ops_.glBindBufferRange(kGlShaderStorageBuffer, 6u, static_cast<uint32_t>(s.ssbo6),
                                       static_cast<intptr_t>(s.ssbo6Start), static_cast<intptr_t>(s.ssbo6Size));
            } else {
                ops_.glBindBufferBase(kGlShaderStorageBuffer, 6u, static_cast<uint32_t>(s.ssbo6));
            }
            ops_.glBindBuffer(kGlShaderStorageBuffer, static_cast<uint32_t>(s.ssboGeneric));
        }
        ops_.glActiveTexture(kGlTexture0 + 6u);
        ops_.glBindTexture(kGlTexture2D, static_cast<uint32_t>(s.tex6));
        ops_.glActiveTexture(kGlTexture0 + 5u);
        ops_.glBindTexture(kGlTexture2D, static_cast<uint32_t>(s.tex5));
        ops_.glActiveTexture(kGlTexture0 + 4u);
        ops_.glBindTexture(kGlTexture2D, static_cast<uint32_t>(s.tex4));
        ops_.glActiveTexture(kGlTexture0 + 3u);
        ops_.glBindTexture(kGlTexture2D, static_cast<uint32_t>(s.tex3));
        ops_.glActiveTexture(kGlTexture0 + 2u);
        ops_.glBindTexture(kGlTexture2D, static_cast<uint32_t>(s.tex2));
        ops_.glActiveTexture(kGlTexture0 + 1u);
        ops_.glBindTexture(kGlTexture2D, static_cast<uint32_t>(s.tex1));
        ops_.glActiveTexture(kGlTexture0);
        ops_.glBindTexture(kGlTexture2D, static_cast<uint32_t>(s.tex0));
        ops_.glActiveTexture(static_cast<uint32_t>(s.activeTex));
        ops_.glUseProgram(static_cast<uint32_t>(s.program));
    }

    void DrawKawase(uint32_t prog, int32_t locHp, uint32_t dstFbo, uint32_t srcTex,
                    int32_t dstW, int32_t dstH, float offsetScale) noexcept {
        ops_.glBindFramebuffer(kGlFramebuffer, dstFbo);
        ops_.glViewport(0, 0, dstW, dstH);
        ops_.glUseProgram(prog);
        ops_.glActiveTexture(kGlTexture0);
        ops_.glBindTexture(kGlTexture2D, srcTex);
        if (locHp >= 0) {
            ops_.glUniform4f(locHp,
                             0.5f / static_cast<float>(dstW),
                             0.5f / static_cast<float>(dstH),
                             offsetScale, 0.0f);
        }
        ops_.glDrawArrays(kGlTriangleStrip, 0, 4);
    }

    bool EnsureQuadVbo() noexcept {
        if (quadVbo_ != 0u) return true;
        static constexpr float kQuadVerts[8] = {
            -1.0f, -1.0f,
             1.0f, -1.0f,
            -1.0f,  1.0f,
             1.0f,  1.0f
        };
        ops_.glGenBuffers(1, &quadVbo_);
        if (quadVbo_ == 0u) return false;
        ops_.glBindBuffer(kGlArrayBuffer, quadVbo_);
        ops_.glBufferData(kGlArrayBuffer, static_cast<intptr_t>(sizeof(kQuadVerts)), kQuadVerts, kGlStaticDraw);
        return true;
    }

    bool CreateFboTex(uint32_t& outFbo, uint32_t& outTex, int32_t w, int32_t h, bool try16f) noexcept {
        ops_.glGenTextures(1, &outTex);
        if (outTex == 0u) return false;
        ops_.glActiveTexture(kGlTexture0);
        ops_.glBindTexture(kGlTexture2D, outTex);
        ops_.glTexParameteri(kGlTexture2D, kGlTextureMinFilter, static_cast<int32_t>(kGlLinear));
        ops_.glTexParameteri(kGlTexture2D, kGlTextureMagFilter, static_cast<int32_t>(kGlLinear));
        ops_.glTexParameteri(kGlTexture2D, kGlTextureWrapS, static_cast<int32_t>(kGlClampToEdge));
        ops_.glTexParameteri(kGlTexture2D, kGlTextureWrapT, static_cast<int32_t>(kGlClampToEdge));

        ops_.glGenFramebuffers(1, &outFbo);
        if (outFbo == 0u) return false;

        if (try16f && isNativeGl_) {
            ops_.glTexImage2D(kGlTexture2D, 0, static_cast<int32_t>(kGlRgba16f), w, h, 0, kGlRgba, kGlHalfFloat, nullptr);
            ops_.glBindFramebuffer(kGlFramebuffer, outFbo);
            ops_.glFramebufferTexture2D(kGlFramebuffer, kGlColorAttachment0, kGlTexture2D, outTex, 0);
            if (ops_.glCheckFramebufferStatus(kGlFramebuffer) == kGlFramebufferComplete) {
                return true;
            }
        }
        ops_.glTexImage2D(kGlTexture2D, 0, static_cast<int32_t>(kGlRgba8), w, h, 0, kGlRgba, kGlUnsignedByte, nullptr);
        ops_.glBindFramebuffer(kGlFramebuffer, outFbo);
        ops_.glFramebufferTexture2D(kGlFramebuffer, kGlColorAttachment0, kGlTexture2D, outTex, 0);
        return ops_.glCheckFramebufferStatus(kGlFramebuffer) == kGlFramebufferComplete;
    }

    uint32_t CompileShader(uint32_t type, const char* rawSrc, const char* tag) noexcept {
        std::string src;
        if (type != kGlComputeShader && isNativeGl_ && std::strncmp(rawSrc, "#version", 8) != 0) {
            src = "#version 100\n";
            src += rawSrc;
        } else {
            src = rawSrc;
        }
        const uint32_t sh = ops_.glCreateShader(type);
        if (sh == 0u) return 0u;
        const char* ptr = src.c_str();
        ops_.glShaderSource(sh, 1, &ptr, nullptr);
        ops_.glCompileShader(sh);
        int32_t ok = 0;
        ops_.glGetShaderiv(sh, kGlCompileStatus, &ok);
        if (!ok) {
            if (ops_.logFn && ops_.glGetShaderInfoLog) {
                char logBuf[512]{};
                int32_t len = 0;
                ops_.glGetShaderInfoLog(sh, static_cast<int32_t>(sizeof(logBuf) - 1), &len, logBuf);
                char msg[640]{};
                std::snprintf(msg, sizeof(msg), "[GI][ERR] Shader '%s' compile failed: %s", tag, logBuf);
                ops_.logFn(msg);
            }
            ops_.glDeleteShader(sh);
            return 0u;
        }
        return sh;
    }

    uint32_t LinkGraphicsProgram(const char* vsSrc, const char* fsSrc, const char* tag) noexcept {
        const uint32_t vs = CompileShader(kGlVertexShader, vsSrc, tag);
        if (vs == 0u) return 0u;
        const uint32_t fs = CompileShader(kGlFragmentShader, fsSrc, tag);
        if (fs == 0u) {
            ops_.glDeleteShader(vs);
            return 0u;
        }
        const uint32_t prog = ops_.glCreateProgram();
        if (prog == 0u) {
            ops_.glDeleteShader(vs);
            ops_.glDeleteShader(fs);
            return 0u;
        }
        ops_.glAttachShader(prog, vs);
        ops_.glAttachShader(prog, fs);
        ops_.glBindAttribLocation(prog, 0u, "a_pos");
        ops_.glLinkProgram(prog);
        ops_.glDeleteShader(vs);
        ops_.glDeleteShader(fs);
        int32_t ok = 0;
        ops_.glGetProgramiv(prog, kGlLinkStatus, &ok);
        if (!ok) {
            if (ops_.logFn && ops_.glGetProgramInfoLog) {
                char logBuf[512]{};
                int32_t len = 0;
                ops_.glGetProgramInfoLog(prog, static_cast<int32_t>(sizeof(logBuf) - 1), &len, logBuf);
                char msg[640]{};
                std::snprintf(msg, sizeof(msg), "[GI][ERR] Program '%s' link failed: %s", tag, logBuf);
                ops_.logFn(msg);
            }
            ops_.glDeleteProgram(prog);
            return 0u;
        }
        return prog;
    }

    uint32_t LinkComputeProgram(const char* csSrc, const char* tag) noexcept {
        const uint32_t cs = CompileShader(kGlComputeShader, csSrc, tag);
        if (cs == 0u) return 0u;
        const uint32_t prog = ops_.glCreateProgram();
        if (prog == 0u) {
            ops_.glDeleteShader(cs);
            return 0u;
        }
        ops_.glAttachShader(prog, cs);
        ops_.glLinkProgram(prog);
        ops_.glDeleteShader(cs);
        int32_t ok = 0;
        ops_.glGetProgramiv(prog, kGlLinkStatus, &ok);
        if (!ok) {
            if (ops_.logFn && ops_.glGetProgramInfoLog) {
                char logBuf[512]{};
                int32_t len = 0;
                ops_.glGetProgramInfoLog(prog, static_cast<int32_t>(sizeof(logBuf) - 1), &len, logBuf);
                char msg[640]{};
                std::snprintf(msg, sizeof(msg), "[GI][ERR] Compute '%s' link failed: %s", tag, logBuf);
                ops_.logFn(msg);
            }
            ops_.glDeleteProgram(prog);
            return 0u;
        }
        return prog;
    }

    bool EnsureL1Resources(int32_t vpW, int32_t vpH) noexcept {
        if (!EnsureQuadVbo()) return false;
        if (progL1Extract_ == 0u) {
            progL1Extract_ = LinkGraphicsProgram(kL1QuadVs, kL1ExtractFs, "GI_L1_Extract");
            progL1Down_    = LinkGraphicsProgram(kL1QuadVs, kL1KawaseDownFs, "GI_L1_Down");
            progL1Up_      = LinkGraphicsProgram(kL1QuadVs, kL1KawaseUpFs, "GI_L1_Up");
            progL1Comp_    = LinkGraphicsProgram(kL1QuadVs, kL1CompositeFs, "GI_L1_Comp");
            if (!progL1Extract_ || !progL1Down_ || !progL1Up_ || !progL1Comp_) return false;

            ops_.glUseProgram(progL1Extract_);
            int32_t loc = ops_.glGetUniformLocation(progL1Extract_, "u_src");
            if (loc >= 0) ops_.glUniform1i(loc, 0);
            locL1ExtTexel_ = ops_.glGetUniformLocation(progL1Extract_, "u_texel");

            ops_.glUseProgram(progL1Down_);
            loc = ops_.glGetUniformLocation(progL1Down_, "u_src");
            if (loc >= 0) ops_.glUniform1i(loc, 0);
            locL1DownHp_ = ops_.glGetUniformLocation(progL1Down_, "u_halfPixel");

            ops_.glUseProgram(progL1Up_);
            loc = ops_.glGetUniformLocation(progL1Up_, "u_src");
            if (loc >= 0) ops_.glUniform1i(loc, 0);
            locL1UpHp_ = ops_.glGetUniformLocation(progL1Up_, "u_halfPixel");

            ops_.glUseProgram(progL1Comp_);
            loc = ops_.glGetUniformLocation(progL1Comp_, "u_scene");
            if (loc >= 0) ops_.glUniform1i(loc, 0);
            loc = ops_.glGetUniformLocation(progL1Comp_, "u_bounce");
            if (loc >= 0) ops_.glUniform1i(loc, 1);
            locL1CompParams_ = ops_.glGetUniformLocation(progL1Comp_, "u_params");
        }

        if (texL1Scene_ == 0u || l1SceneW_ != vpW || l1SceneH_ != vpH) {
            if (fboL1Scene_) { ops_.glDeleteFramebuffers(1, &fboL1Scene_); fboL1Scene_ = 0u; }
            if (texL1Scene_) { ops_.glDeleteTextures(1, &texL1Scene_); texL1Scene_ = 0u; }
            if (!CreateFboTex(fboL1Scene_, texL1Scene_, vpW, vpH, false)) return false;
            l1SceneW_ = vpW;
            l1SceneH_ = vpH;
        }

        if (texL1_256A_ == 0u) {
            if (!CreateFboTex(fboL1_256A_,  texL1_256A_,  256, 144, true)) return false;
            if (!CreateFboTex(fboL1_128_,   texL1_128_,   128,  72, true)) return false;
            if (!CreateFboTex(fboL1_64_,    texL1_64_,     64,  36, true)) return false;
            if (!CreateFboTex(fboL1_128Up_, texL1_128Up_, 128,  72, true)) return false;
            if (!CreateFboTex(fboL1_256Up_, texL1_256Up_, 256, 144, true)) return false;
            if (ops_.logFn) {
                char msg[192]{};
                std::snprintf(msg, sizeof(msg),
                              "[VISUAL][GI_L1] Screen-Space Albedo-Modulated Warm Bounce ready (256x144->64x36 Dual-Kawase, scene=%dx%d)",
                              vpW, vpH);
                ops_.logFn(msg);
            }
        }
        l1Ready_ = true;
        return true;
    }

    uint32_t CreateStorageTex(int32_t w, int32_t h, uint32_t internalFmt, uint32_t filter) noexcept {
        uint32_t tex = 0u;
        ops_.glGenTextures(1, &tex);
        if (tex == 0u) return 0u;
        ops_.glActiveTexture(kGlTexture0);
        ops_.glBindTexture(kGlTexture2D, tex);
        ops_.glTexStorage2D(kGlTexture2D, 1, internalFmt, w, h);
        ops_.glTexParameteri(kGlTexture2D, kGlTextureMinFilter, static_cast<int32_t>(filter));
        ops_.glTexParameteri(kGlTexture2D, kGlTextureMagFilter, static_cast<int32_t>(filter));
        ops_.glTexParameteri(kGlTexture2D, kGlTextureWrapS, static_cast<int32_t>(kGlClampToEdge));
        ops_.glTexParameteri(kGlTexture2D, kGlTextureWrapT, static_cast<int32_t>(kGlClampToEdge));
        return tex;
    }

    bool EnsureL2Resources() noexcept {
        if (l2Ready_) return true;
        if (!EnsureQuadVbo()) return false;

        if (progCsBuildGrid_ == 0u) {
            progCsBuildGrid_ = LinkComputeProgram(kCsGiBuildGrid, "GI_L2_BuildGrid_v2");
            progJfaSeed_     = LinkComputeProgram(kCsGiJfaSeed,   "GI_L2_JfaSeed");
            progJfaStep_     = LinkComputeProgram(kCsGiJfaStep,   "GI_L2_JfaStep");
            progJfaSdf_      = LinkComputeProgram(kCsGiJfaSdf,    "GI_L2_JfaSdf");
            progCsCascade_   = LinkComputeProgram(kCsGiCascade,   "GI_L2_Cascade_v2");
            progCsResolve_   = LinkComputeProgram(kCsGiResolve,   "GI_L2_Resolve_v2");
            progL2Ground_    = LinkGraphicsProgram(kL2GroundVs, kL2GroundFs, "GI_L2_Ground");
            if (!progCsBuildGrid_ || !progJfaSeed_ || !progJfaStep_ || !progJfaSdf_ ||
                !progCsCascade_ || !progCsResolve_ || !progL2Ground_) return false;

            locBuildGridBounds_   = ops_.glGetUniformLocation(progCsBuildGrid_, "uGridBounds");
            locBuildShadowBounds_ = ops_.glGetUniformLocation(progCsBuildGrid_, "uShadowBounds");
            locBuildCounts_       = ops_.glGetUniformLocation(progCsBuildGrid_, "uCounts");
            locBuildBinIndexOffset_ = ops_.glGetUniformLocation(progCsBuildGrid_, "uBinIndexOffset");
            locBuildWallDataOffset_ = ops_.glGetUniformLocation(progCsBuildGrid_, "uWallDataOffset");
            locBuildPrevBounds_   = ops_.glGetUniformLocation(progCsBuildGrid_, "uPrevGridBounds");
            locBuildLightPos_     = ops_.glGetUniformLocation(progCsBuildGrid_, "uLightPos");
            locBuildLightCol_     = ops_.glGetUniformLocation(progCsBuildGrid_, "uLightCol");

            locJfaStep_           = ops_.glGetUniformLocation(progJfaStep_, "uJumpStep");
            locJfaWorldSpan_      = ops_.glGetUniformLocation(progJfaSdf_,  "uWorldSpan");

            locCascParams_        = ops_.glGetUniformLocation(progCsCascade_, "uCascParams");
            locCascRayParams_     = ops_.glGetUniformLocation(progCsCascade_, "uRayParams");

            locResGridBounds_     = ops_.glGetUniformLocation(progCsResolve_, "uGridBounds");
            locResCounts_         = ops_.glGetUniformLocation(progCsResolve_, "uCounts");
            locResLightPos_       = ops_.glGetUniformLocation(progCsResolve_, "uLightPos");

            ops_.glUseProgram(progL2Ground_);
            int32_t loc = ops_.glGetUniformLocation(progL2Ground_, "u_irradiance");
            if (loc >= 0) ops_.glUniform1i(loc, 0);
            locL2GroundPV_     = ops_.glGetUniformLocation(progL2Ground_, "u_pv");
            locL2GroundBounds_ = ops_.glGetUniformLocation(progL2Ground_, "u_bounds");
            locL2GroundParams_ = ops_.glGetUniformLocation(progL2Ground_, "u_params");
        }

        if (texEmissive_ == 0u) {
            texEmissive_   = CreateStorageTex(kL2GridRes, kL2GridRes, kGlRgba16f, kGlLinear);
            texOccluder_   = CreateStorageTex(kL2GridRes, kL2GridRes, kGlR8,      kGlLinear);
            texJfaA_       = CreateStorageTex(kL2GridRes, kL2GridRes, kGlRg16f,   kGlNearest);
            texJfaB_       = CreateStorageTex(kL2GridRes, kL2GridRes, kGlRg16f,   kGlNearest);
            texSdf_        = CreateStorageTex(kL2GridRes, kL2GridRes, kGlR16f,    kGlLinear);
            texCascA_      = CreateStorageTex(kL2CascadeAtlas, kL2CascadeAtlas, kGlRgba16f, kGlLinear);
            texCascB_      = CreateStorageTex(kL2CascadeAtlas, kL2CascadeAtlas, kGlRgba16f, kGlLinear);
            texIrradiance_ = CreateStorageTex(kL2GridRes, kL2GridRes, kGlRgba16f, kGlLinear);
            texPrevIrr_    = CreateStorageTex(kL2GridRes, kL2GridRes, kGlRgba16f, kGlLinear);
            if (!texEmissive_ || !texOccluder_ || !texJfaA_ || !texJfaB_ || !texSdf_ ||
                !texCascA_ || !texCascB_ || !texIrradiance_ || !texPrevIrr_) return false;
            if (ssboWalls_ == 0u) {
                ops_.glGenBuffers(1, &ssboWalls_);
                if (ssboWalls_ == 0u) return false;
                float zeroWalls[16]{};
                ops_.glBindBuffer(kGlShaderStorageBuffer, ssboWalls_);
                ops_.glBufferData(kGlShaderStorageBuffer, static_cast<intptr_t>(sizeof(zeroWalls)), zeroWalls, kGlDynamicDraw);
                ops_.glBindBuffer(kGlShaderStorageBuffer, 0u);
                extraWallsUploadedGen_ = 0u;
                wallSsboDirty_ = true;
            }
            if (ops_.logFn) {
                ops_.logFn("[VISUAL][GI_L2] GI 2.0 Ready (8-Pass JFA Euclidean SDF + Direction-First 4-Tap Bilinear RC + 4096-Wall SSBO + 1-Frame Multi-Bounce)");
            }
        }
        l2Ready_ = true;
        return true;
    }

    bool EnsureQueries() noexcept {
        if (queries_[0] != 0u) return true;
        ops_.glGenQueries(4, queries_);
        return queries_[0] != 0u;
    }

    void HarvestTimerQueries() noexcept {
        if (!ops_.HasTimerQuery() || queries_[0] == 0u) return;
        for (uint32_t i = 0u; i < 4u; ++i) {
            if (!queryArmed_[i]) continue;
            int32_t avail = 0;
            ops_.glGetQueryObjectiv(queries_[i], kGlQueryResultAvailable, &avail);
            if (avail) {
                uint64_t ns = 0ULL;
                ops_.glGetQueryObjectui64v(queries_[i], kGlQueryResult, &ns);
                queryArmed_[i] = false;
                const float ms = static_cast<float>(ns) * 1e-6f;
                if (ms >= 0.0f && ms < 50.0f) {
                    if (queryIsL2_[i]) {
                        l2GpuMs_ = (l2GpuMs_ > 0.0f) ? (l2GpuMs_ * 0.85f + ms * 0.15f) : ms;
                    } else {
                        l1GpuMs_ = (l1GpuMs_ > 0.0f) ? (l1GpuMs_ * 0.85f + ms * 0.15f) : ms;
                    }
                    lastGpuMs_ = (l1Active_ ? l1GpuMs_ : 0.0f) + (l2Active_ ? l2GpuMs_ : 0.0f);
                }
            }
        }
    }

    void DestroyL1Targets() noexcept {
        auto delFbo = [&](uint32_t& id) { if (id) { ops_.glDeleteFramebuffers(1, &id); id = 0u; } };
        auto delTex = [&](uint32_t& id) { if (id) { ops_.glDeleteTextures(1, &id); id = 0u; } };
        delFbo(fboL1Scene_);  delTex(texL1Scene_);
        delFbo(fboL1_256A_);  delTex(texL1_256A_);
        delFbo(fboL1_128_);   delTex(texL1_128_);
        delFbo(fboL1_64_);    delTex(texL1_64_);
        delFbo(fboL1_128Up_); delTex(texL1_128Up_);
        delFbo(fboL1_256Up_); delTex(texL1_256Up_);
        l1SceneW_ = 0;
        l1SceneH_ = 0;
    }

    void DestroyL2Targets() noexcept {
        auto delTex = [&](uint32_t& id) { if (id) { ops_.glDeleteTextures(1, &id); id = 0u; } };
        delTex(texEmissive_);
        delTex(texOccluder_);
        delTex(texJfaA_);
        delTex(texJfaB_);
        delTex(texSdf_);
        delTex(texCascA_);
        delTex(texCascB_);
        delTex(texIrradiance_);
        delTex(texPrevIrr_);
        if (ssboWalls_) { ops_.glDeleteBuffers(1, &ssboWalls_); ssboWalls_ = 0u; }
        hasPrevIrr_ = false;
        lastComputeQpc_ = 0;
        lastSnapCx_ = lastSnapCz_ = 1.0e30f;
        lastWallSig_ = 0u;
        cachedWallSnapX_ = cachedWallSnapZ_ = 1.0e30f;
        cachedWallSig_ = 0u;
        cachedExtraWallsGen_ = 0xFFFFFFFFu;
        wallSsboDirty_ = true;
        extraWallsUploadedGen_ = 0u;
    }

    void DestroyAllResources() noexcept {
        DestroyL1Targets();
        DestroyL2Targets();
        auto delProg = [&](uint32_t& id) { if (id) { ops_.glDeleteProgram(id); id = 0u; } };
        delProg(progL1Extract_);
        delProg(progL1Down_);
        delProg(progL1Up_);
        delProg(progL1Comp_);
        delProg(progCsBuildGrid_);
        delProg(progJfaSeed_);
        delProg(progJfaStep_);
        delProg(progJfaSdf_);
        delProg(progCsCascade_);
        delProg(progCsResolve_);
        delProg(progL2Ground_);
        if (quadVbo_) { ops_.glDeleteBuffers(1, &quadVbo_); quadVbo_ = 0u; }
        if (queries_[0] && ops_.glDeleteQueries) {
            ops_.glDeleteQueries(4, queries_);
        }
        for (int i = 0; i < 4; ++i) { queries_[i] = 0u; queryArmed_[i] = false; queryIsL2_[i] = false; }
    }

    void ZeroTargetHandles() noexcept {
        fboL1Scene_ = fboL1_256A_ = fboL1_128_ = fboL1_64_ = fboL1_128Up_ = fboL1_256Up_ = 0u;
        texL1Scene_ = texL1_256A_ = texL1_128_ = texL1_64_ = texL1_128Up_ = texL1_256Up_ = 0u;
        texEmissive_ = texOccluder_ = texJfaA_ = texJfaB_ = texSdf_ = 0u;
        texCascA_ = texCascB_ = texIrradiance_ = texPrevIrr_ = 0u;
        ssboWalls_ = 0u;
        hasPrevIrr_ = false;
        lastComputeQpc_ = 0;
        lastSnapCx_ = lastSnapCz_ = 1.0e30f;
        lastWallSig_ = 0u;
        lastLightCount_ = 0u;
        lastShadowHeightTex_ = 0u;
        lastShadowContentGen_ = 0u;
        lastConfigStrength_ = -1.0f;
        std::memset(lastShadowBounds_, 0, sizeof(lastShadowBounds_));
        cachedWallSnapX_ = cachedWallSnapZ_ = 1.0e30f;
        cachedWallSig_ = 0u;
        cachedExtraWallsGen_ = 0xFFFFFFFFu;
        wallSsboDirty_ = true;
        extraWallsUploadedGen_ = 0u;
        l1SceneW_ = l1SceneH_ = 0;
    }

    void ZeroHandles() noexcept {
        ZeroTargetHandles();
        progL1Extract_ = progL1Down_ = progL1Up_ = progL1Comp_ = 0u;
        progCsBuildGrid_ = progJfaSeed_ = progJfaStep_ = progJfaSdf_ = 0u;
        progCsCascade_ = progCsResolve_ = progL2Ground_ = 0u;
        quadVbo_ = 0u;
        for (int i = 0; i < 4; ++i) { queries_[i] = 0u; queryArmed_[i] = false; queryIsL2_[i] = false; }
    }

    GlGiOps ops_{};
    bool    isNativeGl_       = false;
    bool    computeSupported_ = false;
    bool    l1Ready_          = false;
    bool    l1Failed_         = false;
    bool    l2Ready_          = false;
    bool    l2Failed_         = false;
    bool    l1Active_         = false;
    bool    l2Active_         = false;

    int32_t l1SceneW_ = 0;
    int32_t l1SceneH_ = 0;

    uint32_t quadVbo_ = 0u;

    // L1 FBOs & textures
    uint32_t fboL1Scene_  = 0u, texL1Scene_  = 0u;
    uint32_t fboL1_256A_  = 0u, texL1_256A_  = 0u;
    uint32_t fboL1_128_   = 0u, texL1_128_   = 0u;
    uint32_t fboL1_64_    = 0u, texL1_64_    = 0u;
    uint32_t fboL1_128Up_ = 0u, texL1_128Up_ = 0u;
    uint32_t fboL1_256Up_ = 0u, texL1_256Up_ = 0u;

    uint32_t progL1Extract_   = 0u;
    int32_t  locL1ExtTexel_   = -1;
    uint32_t progL1Down_      = 0u;
    int32_t  locL1DownHp_     = -1;
    uint32_t progL1Up_        = 0u;
    int32_t  locL1UpHp_       = -1;
    uint32_t progL1Comp_      = 0u;
    int32_t  locL1CompParams_ = -1;

    // L2 textures & programs (GI 2.0 JFA-SDF + SSBO + Multi-Bounce)
    uint32_t texEmissive_   = 0u;
    uint32_t texOccluder_   = 0u;
    uint32_t texJfaA_       = 0u;
    uint32_t texJfaB_       = 0u;
    uint32_t texSdf_        = 0u;
    uint32_t texCascA_      = 0u;
    uint32_t texCascB_      = 0u;
    uint32_t texIrradiance_ = 0u;
    uint32_t texPrevIrr_    = 0u;
    uint32_t ssboWalls_     = 0u;
    int32_t  locBuildBinIndexOffset_ = -1;
    int32_t  locBuildWallDataOffset_ = -1;
    std::vector<float> wallInputCpu_;
    std::vector<uint32_t> wallSsboCpu_;
    GiWallBins wallBins_;
    float cachedWallSnapX_ = 1.0e30f;
    float cachedWallSnapZ_ = 1.0e30f;
    uint32_t cachedWallSig_ = 0u;
    uint32_t cachedExtraWallsGen_ = 0xFFFFFFFFu;
    bool     wallSsboDirty_ = true;

    uint32_t progCsBuildGrid_      = 0u;
    int32_t  locBuildGridBounds_   = -1;
    int32_t  locBuildShadowBounds_ = -1;
    int32_t  locBuildCounts_       = -1;
    int32_t  locBuildPrevBounds_   = -1;
    int32_t  locBuildLightPos_     = -1;
    int32_t  locBuildLightCol_     = -1;

    uint32_t progJfaSeed_     = 0u;
    uint32_t progJfaStep_     = 0u;
    uint32_t progJfaSdf_      = 0u;
    int32_t  locJfaStep_      = -1;
    int32_t  locJfaWorldSpan_ = -1;

    uint32_t progCsCascade_    = 0u;
    int32_t  locCascParams_    = -1;
    int32_t  locCascRayParams_ = -1;

    uint32_t progCsResolve_    = 0u;
    int32_t  locResGridBounds_ = -1;
    int32_t  locResCounts_     = -1;
    int32_t  locResLightPos_   = -1;

    uint32_t progL2Ground_      = 0u;
    int32_t  locL2GroundPV_     = -1;
    int32_t  locL2GroundBounds_ = -1;
    int32_t  locL2GroundParams_ = -1;

    float              prevGridBounds_[4]     = { 0.0f, 0.0f, 1.0f / 64.0f, kL2HalfExtent };
    bool               hasPrevIrr_            = false;
    std::vector<float> extraWallsCpu_;
    uint32_t           extraWallsCount_       = 0u;
    uint32_t           extraWallsGen_         = 0u;
    uint32_t           extraWallsUploadedGen_ = 0u;
    int64_t            lastComputeQpc_ = 0;
    float              lastSnapCx_ = 1.0e30f, lastSnapCz_ = 1.0e30f;
    uint32_t           lastWallSig_ = 0u;
    uint32_t           lastLightCount_ = 0u;
    float              lastLightPos_[kMaxGiLights * 4u]{};
    float              lastLightCol_[kMaxGiLights * 4u]{};
    uint32_t           lastShadowHeightTex_ = 0u;
    uint32_t           lastShadowContentGen_ = 0u;
    float              lastShadowBounds_[4]{};
    int                lastMode_ = -1;
    float              lastStrength_ = -1.0f;
    float              lastConfigStrength_ = -1.0f;
    uint64_t           l2Dispatches_          = 0ULL;

    uint32_t queries_[4]    = { 0u, 0u, 0u, 0u };
    bool     queryArmed_[4] = { false, false, false, false };
    bool     queryIsL2_[4]  = { false, false, false, false };
    uint32_t querySlot_     = 0u;
    float    l1GpuMs_       = 0.0f;
    float    l2GpuMs_       = 0.0f;
    float    lastGpuMs_     = 0.0f;
};

} // namespace hs_world_gi
