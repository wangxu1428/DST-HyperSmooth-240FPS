# Phase 3 Conflict & Thin-Shim Report

## Decision summary

No shader source, lighting algorithm, water reflection algorithm, or `g_optLowLatencyGpuSync` behavior was changed. Uncertain GL state continues to use driver queries. All fast paths are gated by known state and otherwise fail over to the original path.

## Preserved shims and isolation evidence

| Path | Location / evidence | Decision and reason | Failure radius if removed or trusted incorrectly |
|---|---|---|---|
| ANGLE GPU queue drain | `native_plugin/dinput8.cpp`, `FramePacerTls::HasGlSync` and `HookFrameLimiterWait`; active only when the low-latency option is enabled, native WGL is not active, an EGL context is current, and idle slack exceeds 1.1 ms. A 60-frame cooldown follows a drain that consumes the remaining slack. | Retained the `glFinish` call and all existing counters. The phase 1/2 contract explicitly requires preserving the ANGLE render-ahead drain unless real black-box evidence justifies a separate change. | Removing it can restore ANGLE's 2–3 frame render-ahead queue and increase input-to-display latency. Calling it on native WGL or while GPU-bound can instead stall the pipeline and lower 1% lows; existing mode and cooldown gates constrain that risk. |
| DXGI Present framebuffer restoration fallback | `native_plugin/dxgi_flip_present.h`, `DxgiFlipPresenter::Present`: when `KnownPresentGlState::fboValid` is false, retain both `glGetIntegerv(GL_READ_FRAMEBUFFER_BINDING)` and `glGetIntegerv(GL_DRAW_FRAMEBUFFER_BINDING)`. The sole production call in `dinput8.cpp` supplies tracked values only while the GL state cache, native IAT hooks, and current context are active. | Retain the original query shim whenever those preconditions do not establish usable per-thread tracked state. The presenter restores the exact incoming read/draw bindings after the blit. | Guessing or restoring stale FBO IDs can redirect subsequent game or overlay rendering, break Steam Overlay/RTSS/plugin composition, or leave rendering bound to the private DXGI interop target. |
| DXGI Present scissor restoration fallback | Same `Present` call: when `KnownPresentGlState::scissorValid` is false, retain `glIsEnabled(GL_SCISSOR_TEST)`. Production passes a cached value only when the cache is operational and the scissor capability entry is known. | Keep the driver query for unknown state; restore scissor enablement exactly after the blit. | Incorrectly enabling/disabling scissor can clip game frames, UI, or overlay composition. |
| Original GL texture upload | `HookGlTexImage2D` and `HookGlCompressedTexImage2D` call the original GL entry whenever the PBO ring rejects admission. The PBO checks caller unpack state before initialization, buffer binding, or copy; on a context change, the plugin queries the new context's unpack PBO binding and pixel-store values before marking the TLS snapshot valid. If that synchronization function is unavailable, ring use stays disabled for the current TLS snapshot. | Retained as fail-closed fallback for unsupported formats, caller-owned unpack PBOs, non-default non-compressed pixel layout, capacity/fence exhaustion, unavailable persistent mapping, and unsynchronized context state. | Removing fallback would drop texture uploads; admitting unsupported layouts or stale context state can dereference a PBO offset as CPU memory or upload incorrect pixels. |

## Trust boundary

`KnownPresentGlState` fields are independent. Each query is skipped only when its corresponding validity bit is true; default state causes both framebuffer queries and the scissor query to run. The production call supplies cached FBO IDs only when both tracked read and draw bindings are explicit nonzero FBOs. Default framebuffer bindings can be redirected by the DXGI hook, and read/draw targets can differ, so either zero binding keeps `fboValid` false and preserves both driver queries. Scissor state is independently passed only when the GL cache capability entry is known. The cache is used only while operational, native IAT interception is active, and a current context exists.

The query shim is intentionally the safety boundary around state changes made by hooks or external GL code that the local cache cannot prove. This change does not remove the shim or alter overlay execution order.

## Scope audit

The modified production sections are limited to the Pacer state-machine call, PBO unpack admission plumbing, and DXGI Present cache argument. The existing `WaitableTimer`, `_mm_pause()` precision tail, low-latency ANGLE drain, frame telemetry atomics, and PBO failure fallback remain in place. No edit was made to `world_shadow_engine.h`, `world_gi_engine.h`, or shader/lighting code.
