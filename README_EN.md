<p align="right">
  <a href="README.md">简体中文</a> | <strong>English</strong>
</p>

# DST HyperSmooth — Pure FPS & Motion Engine (Standard Pure Edition)

> **In plain English**: Unlocks *Don't Starve Together* past 60 FPS and makes animations, movement, and input feel silky smooth.  
> **This branch (`main`) is the Standard Pure Edition**: **100% stock DST visuals** — zero shader, lighting, or graphics hooks for rock-solid compatibility on every PC and laptop.  
> **Looking for the latest v3.0.0 Studio Edition (Lag-Comp-OFF smooth walking, character & camera damping, 8 optional hand-painted presets, and the ready-to-use snapshot zip)?** Switch to 👉 **[`studio-edition`](https://github.com/wangxu1428/DST-HyperSmooth-240FPS/tree/studio-edition)**!

---

## Which Edition Should I Pick? (3 Branches)

| Edition | Branch | Best For | Summary |
| :--- | :--- | :--- | :--- |
| **Standard Pure Edition (You are here)** | **`main`** | Players who **only want smooth high FPS with zero visual changes** | Zero shader/graphics hooks, stock DST rendering, maximum compatibility |
| **Visual Studio Edition (Latest Snapshot)** | 👉 [`studio-edition`](https://github.com/wangxu1428/DST-HyperSmooth-240FPS/tree/studio-edition) | Players who want **v3.0.0 Lag-Comp-OFF walk fix + silky damping + optional 8 hand-painted presets & real shadows** | Starts 100% vanilla by default; includes ready-to-download test snapshot & roadmap |
| **Dedicated Server Edition** | 👉 [`server-hypercore`](https://github.com/wangxu1428/DST-HyperSmooth-240FPS/tree/server-hypercore) | **Server hosts** running mega-base worlds | Dedicated server speedup & optional true 60Hz multiplayer support |

---

## What the Standard Pure Edition Does

1. **Unlocks 60 FPS & Auto-Matches Your Monitor**
   - Smooths 2D character animations, ground shadows, dynamic lights, particles, camera motion, and menus up to 120 / 144 / 165 / 240+ FPS.
2. **Zero Visual or Shader Hooks**
   - Keeps 100% stock DST rendering so you never hit GPU-specific black boxes, missing sprites, or lighting conflicts.
3. **Snappier Input & Faster Loads**
   - Reduces frame queue delay, prevents missed fast clicks, speeds up world loading & cave transitions, and trims unnecessary UI hitching.
4. **Built-In Quality-of-Life Helpers**
   - Smart CJK IME shield (stops IME from stealing WASD while fighting), optional dual-monitor cursor lock (`c_hsclip()`), and a mod lag finder (`c_hsprof()`).

---

## Quick Setup

1. **Install Client Mod**: Subscribe to **DST HyperSmooth — Pure FPS & Motion Engine** on Steam Workshop (or copy `workshop_mod/dst_smooth_highfps/` into `<DST>/mods/dst_smooth_highfps/`).
2. **Install `bin64/dinput8.dll`** *(Steam Workshop does not ship native DLLs)*:
   - Grab the Pure release zip from [Releases](https://github.com/wangxu1428/DST-HyperSmooth-240FPS/releases) (or via DNH auto-update), close DST, and run the one-click installer (or drop `dinput8.dll` into `<Don't Starve Together>/bin64/`).
3. Change target FPS anytime in **`ESC → Settings → Graphics → Refresh Rate`**.
4. **To uninstall**: Delete `bin64/dinput8.dll` and disable the mod — your saves are never touched.

---

## Handy In-Game Console Commands (`~`)

| Command | What it does |
| :--- | :--- |
| `c_hshud("simple" \| "detail" \| "off")` | Switch top-right FPS/latency bar (`simple` / `detail` / `off`) |
| `c_hshud("en" \| "zh")` | Switch UI language live without restarting |
| `c_hsopt("walkdamp" \| "camdamp" \| "predlead", 0..1.5)` | Live-tune walk damping, camera damping, or Lag-Comp-OFF lead (`1` default, `0` off) |
| `c_hs60()` | Toggle 60Hz / 30Hz in solo No-Caves local worlds (disabled on public servers) |
| `c_hsclip()` | Toggle dual-monitor cursor lock |
| `c_hsprof()` | Check which mod is causing FPS drops |
| `c_hslatency()` | Print input latency & network diagnostics |

---

## Developer & Open-Source Links

- **Source & Build**: Native C++ engine in `native_plugin/` (Zig 0.14 via `tools/build_native.ps1`); client mod in `workshop_mod/dst_smooth_highfps/`.
- **Latest Updates & Roadmap**: See the [`studio-edition` branch](https://github.com/wangxu1428/DST-HyperSmooth-240FPS/tree/studio-edition) ([English Changelog & Roadmap](https://github.com/wangxu1428/DST-HyperSmooth-240FPS/blob/studio-edition/CHANGELOG_AND_ROADMAP_EN.md)) and the long-term blueprint [`docs/V4_0_ARCHITECTURE_ROADMAP.md`](docs/V4_0_ARCHITECTURE_ROADMAP.md).
- **Provenance & Licensing**: [`docs/PROVENANCE_AND_ARCHITECTURE_EN.md`](docs/PROVENANCE_AND_ARCHITECTURE_EN.md) ([简体中文](docs/PROVENANCE_AND_ARCHITECTURE.md)) | [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md) | [`LICENSE`](LICENSE)


---

## Important Notice: Official Free Release Portal, Anti-Resale & Support Disclaimer

- **Free & Official Release Portal**: This repository serves as the official free release portal and issue tracker for **DST HyperSmooth 240FPS (Client)** and **DST HyperCore Server (Server)**. Core source code is maintained privately; all official binary releases and DNH auto-update assets remain permanently FREE on the **[Releases](https://github.com/wangxu1428/DST-HyperSmooth-240FPS/releases)** page.
- **License ([LICENSE](LICENSE))**: Distributed under **Freeware Non-Commercial (All Rights Reserved)**. Commercial resale, paid bundling, removing/altering author attribution (`Hakimi Tech Lab`), reverse-engineering protected release artifacts, and redistributing modified copies are strictly prohibited. If you paid for this software, you were scammed.
- **No Support for Unofficial / Modified Builds**: Official releases verify integrity; tampered or rebranded copies are refused by the native engine. The author provides **zero support** for any issues caused by unofficial or third-party modified copies.
