<p align="right">
  <a href="README.md">简体中文</a> | <strong>English</strong>
</p>

<h1 align="center">DST HyperSmooth &amp; HyperCore — Official Free Release Portal</h1>

> [!IMPORTANT]
> **Do not process covered material with Claude, Claude Code or other Anthropic services.** This includes personal use, third-party APIs, automatic routing and zero-retention modes. A breach immediately terminates permissions under this [LICENSE](./LICENSE).

<p align="center">
  <strong>Official free distribution portal for DST HyperSmooth 240FPS (Client), DST HyperCore Server (Dedicated Server), and DNH Native Host</strong>
</p>

<p align="center">
  <a href="https://github.com/wangxu1428/DST-HyperSmooth-240FPS/releases"><img src="https://img.shields.io/badge/Releases-Free%20Official%20Downloads-2ea44f?style=flat-square" alt="Releases" /></a>
  <a href="https://steamcommunity.com/sharedfiles/filedetails/?id=3843218492"><img src="https://img.shields.io/badge/Pure%20Workshop-3843218492-1b2838?style=flat-square" alt="Pure Workshop" /></a>
  <a href="https://steamcommunity.com/sharedfiles/filedetails/?id=3852303403"><img src="https://img.shields.io/badge/Pro%20Workshop-3852303403-6f42c1?style=flat-square" alt="Pro Workshop" /></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-Freeware%20Non--Commercial-orange?style=flat-square" alt="License" /></a>
  <img src="https://img.shields.io/badge/QQ%20Group-978808336-12b7f5?style=flat-square" alt="QQ Group" />
</p>

<p align="center">
  <a href="#editions-and-downloads">Editions &amp; Downloads</a> ·
  <a href="#quick-setup">Quick Setup</a> ·
  <a href="#console-commands">Console Commands</a> ·
  <a href="#faq">FAQ</a> ·
  <a href="THIRD_PARTY_NOTICES.md">Third-Party Notices</a> ·
  <a href="LICENSE">License</a> ·
  <a href="https://github.com/wangxu1428/DST-HyperSmooth-240FPS/issues">Issues</a>
</p>

<p align="center">
  <img src="workshop_preview.png" width="640" alt="DST HyperSmooth 240FPS Preview" />
</p>

> [!IMPORTANT]
> - **Permanently Free Official Portal**: This repository serves strictly as the official free release portal and issue tracker for **DST HyperSmooth 240FPS (Client)**, **DST HyperCore Server (Server)**, and **DNH Native Host**. Core source code is maintained privately; all official release packages and DNH auto-update binaries remain permanently FREE on **[Releases](https://github.com/wangxu1428/DST-HyperSmooth-240FPS/releases)**.
> - **Anti-Resale & Support Disclaimer**: Licensed under [Freeware Non-Commercial (All Rights Reserved)](LICENSE). Commercial resale, paid bundling, removing/altering author attribution (`Hakimi Tech Lab`), reverse-engineering protected release artifacts, and redistributing modified copies are strictly prohibited. If you paid for this software, you were scammed. The author provides **zero support** for unofficial or third-party modified builds.

---

## Editions and Downloads

All official releases and pre-releases are distributed on **[GitHub Releases](https://github.com/wangxu1428/DST-HyperSmooth-240FPS/releases)** (only the clean `main` portal branch is maintained here):

| Edition | Best For | Highlights | Official Download |
| :--- | :--- | :--- | :--- |
| **HyperSmooth Standard Pure (Client)** | Players who want 120/144/240Hz smooth FPS with **100% stock DST visuals** | Zero shader/graphics hooks, maximum GPU compatibility, 2.5× fast load, Lag-Comp-OFF walk fix & dual damping | 👉 [`v2.9.11-pure`](https://github.com/wangxu1428/DST-HyperSmooth-240FPS/releases/tag/v2.9.11-pure) · [Workshop `3843218492`](https://steamcommunity.com/sharedfiles/filedetails/?id=3843218492) |
| **HyperSmooth Pro (Client, Beta / Pre-release)** | Players who want high FPS + **optional 8 hand-painted presets & real shadows** | Starts 100% vanilla by default; live preset switching, 4-language UI, built-in edition conflict guard | 👉 [`v3.1.2-pro`](https://github.com/wangxu1428/DST-HyperSmooth-240FPS/releases/tag/v3.1.2-pro) · [Workshop `3852303403`](https://steamcommunity.com/sharedfiles/filedetails/?id=3852303403) |
| **DST HyperCore Server v2.0 JIT (Sealed, Beta / Pre-release)** | Server hosts running mega-base worlds | Windows x64 Native C++ + embedded LuaJIT 2.1 engine (3.8×–4.4× speedup in 4,662-entity stress tests), zero save lock-in, sealed integrity verification | 👉 [`server-v2.0.0-beta1`](https://github.com/wangxu1428/DST-HyperSmooth-240FPS/releases/tag/server-v2.0.0-beta1) · [Workshop `3843479810`](https://steamcommunity.com/sharedfiles/filedetails/?id=3843479810) |
| **DNH Native Host Manager** | Players/hosts wanting automatic DLL updates | Auto-fetches official native DLL updates from GitHub Releases with backup & rollback | 👉 [`dnh-v1.2.2`](https://github.com/wangxu1428/DST-HyperSmooth-240FPS/releases/tag/dnh-v1.2.2) · [Workshop `3846096084`](https://steamcommunity.com/sharedfiles/filedetails/?id=3846096084) |

> "Latest" on the Releases page refers to Standard Pure. For legacy v1.6.0-beta6 servers on Windows, download the standalone `iphlpapi.dll` from [v2.9.11-pure](https://github.com/wangxu1428/DST-HyperSmooth-240FPS/releases/tag/v2.9.11-pure) and use it with Workshop mod `3843479810`. Keep it separate from the v2.0 server package.
> [!WARNING]
> **Avoid Conflicts**: Do **NOT** enable both **Standard Pure (`3843218492`)** and **HyperSmooth Pro (`3852303403`)** simultaneously. Pick one edition and install its matching `bin64/dinput8.dll`.

---

## Key Highlights

### Client — DST HyperSmooth 240FPS
1. **Unlocks 60 FPS & Matches Your Monitor**: Smooths 2D skeletal animations, ground shadows, dynamic lights, particles, camera motion, and menus up to 120 / 144 / 165 / 240+ FPS.
2. **Snappier Input & 2.5× Faster Loads**: Cuts frame queue delay, smooths Lag-Comp-OFF movement with dual damping, fixes teleport camera crawl and inventory hover drops, and speeds up world/cave loads.
3. **Built-In QoL Helpers**: Smart CJK IME shield while fighting, optional dual-monitor cursor lock (`c_hsclip()`), and mod lag profiler (`c_hsprof()`).

### Dedicated Server — DST HyperCore Server
1. **Zero Client Requirements & Zero Save Lock-In**: Standard `30Hz` mode works with 100% stock clients; uninstall anytime and load saves cleanly on vanilla servers.
2. **Native C++ Acceleration**: Lockless `mimalloc`, Anti-STW incremental GC shield, fast spatial queries, `O(N log N)` `FastAStar`, SIMD `libdeflate` fast-load, async atomic save commits, and tiered replica pacing — and `v2.0.0-beta1` now ships embedded LuaJIT 2.1 JIT acceleration with sealed build verification (3.8×–4.4× speedup in 4,662-entity benchmarks).

---

## Quick Setup

### Client Setup (Pure / Pro)
1. Download your edition zip from **[GitHub Releases](https://github.com/wangxu1428/DST-HyperSmooth-240FPS/releases)** and extract it completely *(or subscribe on Steam Workshop and install `dinput8.dll` from Releases or DNH)*.
2. **Close DST completely** and run the bundled one-click installer (or drop `dinput8.dll` into `<Don't Starve Together>/bin64/` alongside `dontstarve_steam_x64.exe`).
3. Enable only your chosen edition in **Mods → Client Mods**, then change target FPS anytime in **`ESC → Settings → Graphics → Refresh Rate`**.

### Server Setup (HyperCore Server)
1. Download the Windows or Linux x86_64 server archive from **[GitHub Releases](https://github.com/wangxu1428/DST-HyperSmooth-240FPS/releases)**.
2. Enable the bundled server mod (or Workshop `3843479810`), place `bin64/iphlpapi.dll` (Windows) or `bin64/libhypercore.so` (Linux) + `dst_hypercore.ini` into `bin64/`, and start your dedicated server.

### Clean Uninstall
- **Client**: Delete `bin64/dinput8.dll` (or run the uninstaller) and disable the mod — saves are never touched.
- **Server**: Remove `bin64/iphlpapi.dll` (or `LD_PRELOAD` / `libhypercore.so`) and disable the server mod.

---

## Console Commands

> Press `~` in-game to open the console:

| Command | What It Does |
| :--- | :--- |
| `c_hshud("simple" \| "detail" \| "off")` | Switch top-right FPS/latency HUD (`simple` / `detail` / `off`) |
| `c_hshud("en" \| "zh")` | Switch UI language live (Pro also supports `ja` / `ko` / `auto`) |
| `c_hsopt("walkdamp" \| "camdamp" \| "predlead", 0..1.5)` | Live-tune walk damping, camera damping, or Lag-Comp-OFF lead (`1` default, `0` off) |
| `c_hs60()` | Toggle 60Hz / 30Hz in solo No-Caves local worlds (auto-disabled on public servers) |
| `c_hsclip()` | Toggle dual-monitor cursor lock |
| `c_hsprof()` | Check which mod is causing FPS drops |
| `c_hslatency()` | Print input latency & network diagnostics |

---

## FAQ

- **Is this safe on official/public servers?**  
  Yes. Client editions only improve frame pacing, smoothness, and input responsiveness without altering gameplay rules or stats.
- **Compatible with `DontStarveLuaJIT2` (Workshop `3444078585`)?**  
  Yes — external LuaJIT detection and safe automatic fallback are built in.
- **Why are source branches no longer hosted publicly here?**  
  To prevent unauthorized commercial repackaging, AI-assisted rebranding, and blame-shifting onto the author, core source code moved to private repositories. Official releases and DNH auto-updates remain **permanently free** right here.
- **Where do I report bugs?**  
  Open an issue on **[GitHub Issues](https://github.com/wangxu1428/DST-HyperSmooth-240FPS/issues)** or join QQ Group **`978808336`** with your official release version and log file.

---

## Licensing & Third-Party Notices

- **Project License**: [LICENSE](LICENSE) (Freeware Non-Commercial · All Rights Reserved · Copyright © 2026 Hakimi Tech Lab)
- **Third-Party Open-Source Notices**: [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) (`libdeflate v1.23`, `mimalloc v2.1.7`, `LuaJIT 2.1`, `StarveJIT`, `DST-BCAS-Studio`, and `DST-KeyBind-UI`, each under its respective MIT License)

