# Third-Party Notices, Licensing & Asset Provenance Ledger
# 第三方依赖、开源适配与资源授权台账

This document records the licensing, copyright holders, integration scope, and origin of every third-party open-source library, algorithm reference, generated asset, and runtime game resource referenced by official releases of **DST HyperSmooth 240FPS (Client)** and **DST HyperCore Server (Server)** (distributed under **Freeware Non-Commercial · All Rights Reserved**; see [LICENSE](LICENSE)).

本文档记录 **DST HyperSmooth 240FPS（客户端）** 与 **DST HyperCore Server（服务端）** 官方发行版（本项目遵循 **Freeware Non-Commercial · 免费非商用 · 保留所有权利**，详见 [LICENSE](LICENSE)）所涉及的全部第三方开源依赖库、开源算法参考、工程生成资产与游戏运行时资源的精确许可证、版权方、引用范围与隔离边界。

---

## 1. Statically Linked C/C++ Third-Party Libraries / 静态链接 C/C++ 第三方依赖库

| Library / 库名 | Version / 版本 | Copyright Holder / 版权方 | License / 许可证 | Upstream License / 上游协议 | Usage Scope / 使用范围 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **libdeflate** | v1.23 | Copyright 2016 Eric Biggers; Copyright 2024 Google LLC | **MIT License** | [Upstream `COPYING`](https://github.com/ebiggers/libdeflate/blob/master/COPYING) | Statically compiled into client `dinput8.dll` and server `iphlpapi.dll` / `libhypercore.so` for SIMD-accelerated ZIP/zlib decompression and save compression. |
| **mimalloc** | v2.1.7 | Copyright (c) 2018-2024 Microsoft Corporation, Daan Leijen | **MIT License** | [Upstream `LICENSE`](https://github.com/microsoft/mimalloc/blob/master/LICENSE) | Statically compiled as an opt-in lockless heap allocator for the DST Lua VM; automatically yields when external `DontStarveLuaJIT2` is detected. |
| **LuaJIT** | 2.1 | Copyright (C) 2005-2025 Mike Pall | **MIT License** | [Upstream `COPYRIGHT`](https://github.com/LuaJIT/LuaJIT/blob/v2.1/COPYRIGHT) | Statically linked inside HyperCore Server v2.0+ native engine for high-performance Lua 5.1 JIT execution. |
| **StarveJIT** | — | StarveJIT Contributors | **MIT License** | MIT License (preserved in upstream distribution) | LuaJIT-based DST VM adaptation layer used by HyperCore Server v2.0+. |

---

## 2. Third-Party Open-Source Design & Algorithm Adaptations / 第三方开源设计与算法适配

| Upstream Project / 上游项目 | Copyright Holder / 版权方 | License / 许可证 | Upstream URL / 上游地址 | Exact Scope & Boundary / 精确引用范围与边界 |
| :--- | :--- | :--- | :--- | :--- |
| **DST-BCAS-Studio** | Copyright 2026 Nanmianyi (楠眠已) | **MIT License** | [Nanmianyi/DST-BCAS-Studio](https://github.com/Nanmianyi/DST-BCAS-Studio) | 1. **Post-process shader formulas** (HyperSmooth Pro): YCoCg Bilateral Adaptive Sharpening (BCAS), asymmetric ink deconvolution, AURA anti-overshoot envelope, cinematic ACES grading layout, and identity-LUT ColourCube scaling.<br>2. **Legacy v2.8.0 Bloom blue-channel shadow separation**: retained strictly as a fail-closed fallback behind the native C++ World-Space Orthographic ShadowMask FBO.<br>3. **Runtime Coexistence**: automatically detects standalone `DST-BCAS-Studio` and yields post-processing to avoid conflicts. |
| **DST-KeyBind-UI** | rtk0c / liolok | **MIT License** | [liolok/DST-KeyBind-UI](https://github.com/liolok/DST-KeyBind-UI) · [KeybindMagic](https://github.com/rtk0c/dont-starve-mods/tree/master/KeybindMagic) | Interaction design inspiration for the click-to-record hotkey widgets in client Mod Config and `ESC -> Settings -> Controls`, independently re-implemented and uniquely namespaced for conflict-free coexistence. |

---

## 3. Project-Generated Assets & Shaders / 原创工程生成的资产与着色器

All packaged `.tex`, `.xml`, `.ksh`, and noise lookup-table assets distributed in official releases are **100% deterministically generated from the author's private build pipeline** — zero third-party textures, sprites, or unattributed binaries are copied or redistributed:

官方发行包内的全部 `.tex`、`.xml`、`.ksh` 及噪声查找表均由作者私有构建管线 **100% 确定性生成**，不包含任何第三方贴图、美术素材或来源不明的二进制文件：

| Artifact / 产物 | Origin / 来源说明 | License / 许可归属 |
| :--- | :--- | :--- |
| `hs_kawase_down.ksh` / `hs_kawase_up.ksh`<br>`hs_postprocess_bloom.ksh` / `hs_visual_final.ksh` | Deterministically compiled by the project shader build pipeline | Freeware Non-Commercial ([LICENSE](LICENSE)) + MIT shader notices in Section 2 |
| `hs_cloud_shade.tex` | Procedural multi-octave noise in Klei KTEX DXT5 format | Freeware Non-Commercial ([LICENSE](LICENSE), 100% original procedural asset) |
| `modicon.tex` / `modicon.xml` / `workshop_preview.png` | Original generated mod icon and cover art | Freeware Non-Commercial ([LICENSE](LICENSE), original cover asset) |
| 64×64 Blue Noise LUT | Precomputed Toroidal Void-and-Cluster Blue Noise table (Ulichney 1993) | Freeware Non-Commercial ([LICENSE](LICENSE), mathematical lookup table) |

---

## 4. Don't Starve Together Runtime Game Assets / 《饥荒联机版》官方运行时资源边界

Client-side Lua modules reference built-in Klei game asset paths (e.g., `anim/lightrays.zip`, `images/tree.tex`, `images/global.xml`, `images/global_redux.xml`, `fx/*.tex`) strictly at runtime inside the player's own local copy of *Don't Starve Together*.

- **Zero redistribution**: No Klei Entertainment copyrighted textures, animations, audio, or script archives are bundled inside this repository or its releases.
- All Klei asset paths remain the property of Klei Entertainment Inc. and are invoked solely through official *Don't Starve Together* modding APIs.

---

## 5. Official Portal Links / 官方门户链接

- Project License / 项目许可协议：[`LICENSE`](LICENSE)
- Chinese Portal Guide / 中文主页：[`README.md`](README.md)
- English Portal Guide / 英文主页：[`README_EN.md`](README_EN.md)
- Official Free Downloads / 官方免费下载：[GitHub Releases](https://github.com/wangxu1428/DST-HyperSmooth-240FPS/releases)
