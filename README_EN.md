<p align="right">
  <a href="README.md">简体中文</a> | <strong>English</strong>
</p>

# DST HyperShade — High-FPS Smoothness & Visual Studio Edition

> **In plain English**: Unlocks *Don't Starve Together* past 60 FPS, fixes stuttery walking (even with Lag Compensation OFF), restores silky character & camera damping, and adds **8 optional hand-painted visual looks & real shadows**.  
> **100% client-side & public-server safe** — starts in **100% stock vanilla visuals by default**, and you can toggle looks or revert to vanilla in one click!

---

## Which Edition Should I Pick? (3 Branches)

| Edition | Branch | Best For | Summary |
| :--- | :--- | :--- | :--- |
| **Standard Pure Edition** | 👉 [`main`](https://github.com/wangxu1428/DST-HyperSmooth-240FPS/tree/main) | Players who **only want smooth high FPS with zero visual changes** | Zero shader/graphics hooks, stock DST rendering, maximum compatibility |
| **Visual Studio Edition (You are here)** | **`studio-edition`** | Players who want **high FPS + Lag-Comp-OFF walk fix + silky damping + optional lighting/presets** | Latest v3.0.0 fixes, 8 hand-painted presets, real shadows & water reflections |
| **Dedicated Server Edition** | 👉 [`server-hypercore`](https://github.com/wangxu1428/DST-HyperSmooth-240FPS/tree/server-hypercore) | **Server hosts** running mega-base worlds | Dedicated server speedup & optional true 60Hz multiplayer support |

---

## Quick Links

- **Download Latest Snapshot**: 👉 [`版本快照/DST_HyperShade_v3.0.0_群内测试包.zip`](版本快照/DST_HyperShade_v3.0.0_群内测试包.zip) (`1.01 MB`, includes one-click installer/uninstaller; **no HD texture pack bundled**)
- **What's New & Roadmap**: 👉 [`CHANGELOG_AND_ROADMAP_EN.md`](CHANGELOG_AND_ROADMAP_EN.md) ([中文版](更新日志与路线.md))

---

## What You Actually Feel In-Game

1. **Silky High Refresh Rate & Steadier FPS**
   - Unlocks DST past 60 FPS and auto-matches your monitor (120 / 144 / 165 / 240Hz), smoothing animations, shadows, lights, particles, and menus together with fewer random stutters.
2. **Smooth Walking Even With Lag Compensation OFF + Silky Damping**
   - Turning off Lag Compensation for boss kiting no longer feels choppy or sluggish; walking starts immediately, won't clip through walls, and keeps your character, shadow, light, and camera perfectly aligned.
   - Smooth, natural inertia for character movement and camera pan/Q·E rotation/zoom.
   - Solo No-Caves local worlds automatically feel snappier at true 60Hz (public servers and worlds with caves always stay 100% stock 30Hz).
3. **8 Optional Hand-Painted Presets (100% Stock Vanilla by Default)**
   - Click **`[Studio]`** in the top-right corner (or run `c_hsmenu()` in console) to switch live with 1-click Undo:
     - `1. Vanilla Pure` (default, untouched) | `2. Eye-Care HD` (crisp stock colors)
     - `3. Hand-Painted Pro` (brighter remaster + long shadows) | `4. Crisp Morning` (fresh dawn light)
     - `5. Bright Minimal` (**Recommended daily driver**: bright, clean, zero fog/vignette) | `6. Sunlit Watercolor` (storybook greens & water reflections)
     - `7. Gothic Woodcut` (bold ink & parchment) | `8. Moonlit Hearth` (walls truly block firelight; great for night & caves)
4. **Shareable Presets & Quality-of-Life Extras**
   - Share your look with `HS1-` codes, match color vibes from a clipboard screenshot, prevent IME stealing WASD keys, optional dual-monitor cursor lock, and automatic bilingual crash reports.

---

## 30-Second Install & Uninstall

1. Download [`版本快照/DST_HyperShade_v3.0.0_群内测试包.zip`](版本快照/DST_HyperShade_v3.0.0_群内测试包.zip) and **extract the entire zip** to a normal folder first.
2. Close *Don't Starve Together*.
3. Double-click **`一键安装与更新.bat`** → type **`1`** and press Enter.
4. Launch DST → **Mods → Client Mods** → enable the local mod (uncheck any older Steam Workshop copy so they don't conflict).
5. **Want to uninstall?** Run the same `.bat` → type **`2`** and press Enter to cleanly restore vanilla DST (never touches saves or other mods).

---

## Handy In-Game Console Commands (`~`)

| Command | What it does |
| :--- | :--- |
| `c_hsmenu()` | Open / close the Visual Studio side panel |
| `c_hspreset(1)` .. `c_hspreset(8)` | Switch presets (`1` = instant Vanilla Pure, `5` = Bright Minimal) |
| `c_hsopt('walkdamp', 0..1.5)` | Adjust walking damping smoothness (`1` = default, `0` = off) |
| `c_hsopt('camdamp', 0..1.5)` | Adjust camera pan/rotate/zoom damping (`1` = default, `0` = off) |
| `c_hsopt('predlead', 0..1.5)` | Adjust Lag-Comp-OFF movement responsiveness (`1` = default, `0` = off) |
| `c_hs60()` | Toggle 60Hz / 30Hz in solo No-Caves local worlds (disabled on public servers) |
| `c_hshud('en' \| 'zh')` | Switch UI language live without restarting |

---

## Folder Guide & Developer Docs

- **`版本快照/`**: Ready-to-use snapshot zip archive for players.
- **`CHANGELOG_AND_ROADMAP_EN.md` / `更新日志与路线.md`**: Plain-language updates & roadmap.
- **`native_plugin/`**: C++ native engine (`dinput8.dll`, build via `tools/build_native.ps1` with Zig 0.14).
- **`workshop_mod/dst_smooth_highfps/`**: Client mod & shaders (`tools/build_shaders.py`).
- **`sdk/` & `docs/`**:
  - v4.0 Architecture Blueprint: [`docs/V4_0_ARCHITECTURE_ROADMAP.md`](docs/V4_0_ARCHITECTURE_ROADMAP.md)
  - Shader Extension Spec (`HS_EXT_V1`): [`docs/HS_EXT_V1_SPEC.md`](docs/HS_EXT_V1_SPEC.md) & [`sdk/example_hs_crt_vintage/`](sdk/example_hs_crt_vintage/)
  - Technical Provenance & ADRs: [`docs/PROVENANCE_AND_ARCHITECTURE_EN.md`](docs/PROVENANCE_AND_ARCHITECTURE_EN.md) ([简体中文](docs/PROVENANCE_AND_ARCHITECTURE.md))
  - Third-Party Notices & License: [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md) & [`LICENSE`](LICENSE)
