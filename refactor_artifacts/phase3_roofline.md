# Phase 3 Roofline & Compile Guard Baseline

## Hardware baseline

The accepted local probe in `phase2_approved_diffs.md` records Windows 10 build 19045, QPC at 10 MHz (0.1 μs/tick), an i7-12700KF (12 cores / 20 threads, 25 MB L3), 32 GB dual-channel DDR4-3200, and an RTX 4060 driver 610.88 at 2560×1440 / 240 Hz. Host-memory peak bandwidth is approximately 51.2 GB/s. These are the supplied probe results; this document adds no unmeasured clocks, GPU bandwidth, or benchmark results.

## Frame-time envelopes

| Target | Wall-clock frame budget | Main-thread planning ceiling (50%) | Render-thread planning ceiling (50%) | Shared-memory traffic at the host Roofline ceiling |
|---|---:|---:|---:|---:|
| 120 Hz | 8.333 ms | 4.167 ms | 4.167 ms | 426.7 MB/frame |
| 144 Hz | 6.944 ms | 3.472 ms | 3.472 ms | 355.6 MB/frame |
| 240 Hz | 4.167 ms | 2.083 ms | 2.083 ms | 213.3 MB/frame |

The main/render ceilings are planning budgets for the critical path, not measured utilization. They may overlap on separate cores; background workers, audio, and OS work compete for the remaining execution capacity. The GPU has its own frame deadline, while CPU submission and GPU execution can overlap. The 51.2 GB/s values are the theoretical host DRAM traffic ceiling (`bandwidth × frame budget`), not an expected game workload. For a memory-bound task, the host Roofline time lower bound is `bytes / 51.2 GB/s`; real traffic is slower due to cache misses, access patterns, contention, and memory-controller efficiency. A per-frame 2560×1440 RGBA8 image is 14.75 MB, or about 0.288 ms at the ideal host DRAM ceiling for one read or write pass.

The supplied probe does not include sustained CPU frequency, instruction mix, arithmetic intensity, or RTX 4060 VRAM bandwidth. A numeric CPU FLOP/s ceiling or GPU Roofline cannot be calculated honestly from the available measurements. The 12C/20T count is not a linear multiplier for a game's serial main-thread critical path.

### Uncontrolled time

Storage and asset I/O, driver work, shader compilation, Windows timer wake-up latency, context switches, DPC/ISR activity, antivirus/filter drivers, and external overlays are outside the plugin's scheduling control. The Pacer can consume idle time and preserve its measured scheduling semantics; it cannot promise that these sources fit a hard per-frame allotment. The high-resolution timer, `_mm_pause()` tail, and existing per-frame telemetry remain in the path. The ANGLE-only `glFinish` queue drain remains opt-in and retains its GPU-saturation cooldown.

## Compile-time and fan-out guard

`frame_pacer_core.h` is 82 SLOC, includes only `<algorithm>` and `<cstdint>`, and uses POD state plus inline functions. It adds no TMP, Concepts, templates, heap state, or additional third-party include. Its direct consumers are `dinput8.cpp` and the locked oracle translation unit. `pbo_tex_ring.h` remains one header and adds a five-field POD admission argument without a new dependency; its existing test and production call sites are retained with default arguments. The changed `dxgi_flip_present.h` remains a single-header helper. No new abstraction layer was added around the existing wait timer, GL upload calls, or DXGI presenter.

| Measurement | Before | After |
|---|---:|---:|
| Full `tools/build_native.ps1` wall time | Not recorded in Phase 2 handoff; no trustworthy pre-change timer is available | 18.934 s initial, 18.723 s after FBO review, and 18.265 s final after unpack-state fix; all success with 0 warnings (serial runs) |
| `dinput8.cpp` compile wall time | Not recorded; no exact pre-change worktree source snapshot exists to compile without reconstructing unrelated visual/GI changes | Included in the final 18.265 s full build; not separately timed |
| Pacer core header | inline in `dinput8.cpp` | 82 SLOC, 2 standard headers, no template/concept machinery |

The standalone `tools/test_redteam_client.exe` benchmark ran serially after the final build. Its final run passed all 49 checks and reported average 240.0 FPS, 1% Low 214.2 FPS, P99 4.22 ms, jitter 0.031 ms, CPU 28.1%, and spin margin 1536 μs. Four earlier one-second real-time samples missed only the `low1Fps >= 200.0` assertion (1% Low 168.6–196.1 FPS); the final sample passed. This executable's Pacer benchmark runs a local loop instead of calling the DLL's `HookFrameLimiterWait`, so these numbers are OS scheduling samples and are not a direct benchmark of the extracted DLL core.

The full build-after wall time was measured with PowerShell `Stopwatch`. The Phase 2 handoff contains no pre-change `build_native.ps1` timing, and the exact pre-change worktree source was not preserved independently from the accepted uncommitted visual/GI baseline. Therefore the full-build percentage and seconds delta cannot be calculated from reliable matching inputs. Header shape shows no TMP/Concepts expansion, but the protocol's timing-growth threshold remains unverified until a comparable pre-change build time is available.

