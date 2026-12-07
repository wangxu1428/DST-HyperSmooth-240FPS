<p align="right">
  <a href="README.md">简体中文</a> | <strong>English</strong>
</p>

# HyperSmooth Pro — High-FPS Smoothness & Lighting Pro Edition (v3.0.0)

> **In plain English**: Unlocks *Don't Starve Together* past 60 FPS across all graphics backends, fixes stuttery walking and backpack hover FPS drops, restores silky damping with instant teleport camera snaps, and adds **8 optional hand-painted visual looks & real shadows**.  
> **100% client-side & public-server safe** — starts in **100% stock vanilla visuals by default**, and you can toggle looks or revert to vanilla in one click!  
> **Community & Feedback (QQ Group)**: `978808336`

---

## Which Edition Should I Pick? (3 Branches — Pick One Only!)

| Edition | Branch | Best For | Summary |
| :--- | :--- | :--- | :--- |
| **Standard Pure Edition** (Workshop `3843218492`) | 👉 [`main`](https://github.com/wangxu1428/DST-HyperSmooth-240FPS/tree/main) | Players who **only want smooth high FPS with zero visual changes** | Zero shader/graphics hooks, stock DST rendering, maximum compatibility |
| **HyperSmooth Pro (You are here)** | **`studio-edition`** | Players who want **high FPS + silky walking + instant teleport snaps + optional lighting & presets** | Latest v3.0.0 fixes, Obsidian & Warm Brass Atelier panel, 8 hand-painted looks, 4-language in-game UI |
| **Dedicated Server Edition** | 👉 [`server-hypercore`](https://github.com/wangxu1428/DST-HyperSmooth-240FPS/tree/server-hypercore) | **Server hosts** running mega-base worlds | Dedicated server speedup & optional true 60Hz multiplayer support |

> ⚠️ **Important**: **Do NOT enable both Standard Pure Edition (`3843218492`) and HyperSmooth Pro at the same time!** Pro includes a built-in **dual-edition conflict guard & DLL flavor self-check** that alerts you immediately if both mods are enabled or if the wrong Pure/Pro DLL is installed.

---

## Quick Links (v3.0.0 Release & Distribution)

- **Download Latest Pro Snapshot**: 👉 [`版本快照/DST_HyperSmooth_Pro_v3.0.0.zip`](版本快照/DST_HyperSmooth_Pro_v3.0.0.zip) (also available on 👉 [GitHub Releases](https://github.com/wangxu1428/DST-HyperSmooth-240FPS/releases) & QQ Group **`978808336`**; includes one-click installer/uninstaller; **no HD texture pack bundled**)
- **What's New & Roadmap**: 👉 [`CHANGELOG_AND_ROADMAP_EN.md`](CHANGELOG_AND_ROADMAP_EN.md) ([简体中文](更新日志与路线.md))

---

## What You Actually Feel In-Game

1. **Full-Backend High Refresh Rate & Zero Backpack-Hover FPS Drops**
   - Unlocks VSync live across all graphics backends (no more stubborn 60 FPS cap), auto-matching 120 / 144 / 165 / 240Hz monitors so animations, shadows, lights, particles, and menus all run silky smooth.
   - Fixes the FPS drop when moving your cursor across backpack and inventory slots, keeping exploration and mega-base pacing steadier.
2. **Restored Silky Walking + Instant Teleport Camera Snaps**
   - Ports the latest Pure v2.9.10 movement fixes: walking feels genuinely smooth with Lag Compensation ON or OFF, starts immediately, won't clip through walls, and keeps character, shadow, light, and camera locked frame-for-frame.
   - Teleporting (Wortox Soul Hop, Lazy Explorer, wormholes) snaps the camera immediately instead of lagging behind.
   - Natural inertia damping for walking and camera pan/Q·E rotation/zoom; solo No-Caves local worlds run at true 60Hz by default (public servers and worlds with caves always stay 100% stock 30Hz).
3. **New Obsidian & Warm Brass Atelier Panel + 8 Hand-Painted Looks (100% Stock Vanilla by Default)**
   - Brand-new **Obsidian & Warm Brass Atelier** in-game control panel paired with Pro's dedicated icon and Workshop cover art.
   - Click the top-right Atelier button (or run `c_hsmenu()` in console) to switch live with 1-click Undo:
     - `1. Vanilla Pure` (default, untouched) | `2. Eye-Care HD` (crisp stock colors)
     - `3. Hand-Painted Pro` (brighter remaster + long shadows) | `4. Crisp Morning` (fresh dawn light)
     - `5. Bright Minimal` (**Recommended daily driver**: bright, clean, zero fog/vignette) | `6. Sunlit Watercolor` (storybook greens & water reflections)
     - `7. Gothic Woodcut` (bold ink & parchment) | `8. Moonlit Hearth` (walls truly block firelight; great for night & caves)
4. **In-Game 4-Language Auto-Detection & Safety Guards**
   - Automatically matches your game language and lets you hot-switch between **Chinese (Simplified/Traditional), English, Japanese, and Korean** without restarting (`c_hshud('zh'|'en'|'ja'|'ko'|'auto')`).
   - Includes shareable `HS1-` preset codes, clipboard screenshot color matching, IME anti-steal for WASD keys, optional dual-monitor cursor lock, and automatic dual-edition conflict & DLL flavor checks.

---

## 30-Second Install & Uninstall

> 💡 **Why does Pro pair with a standalone `bin64/dinput8.dll`?**  
> **HyperSmooth Pro intentionally does NOT use DNH auto-fetch from the shared repository**, so it will never silently overwrite or clash with Standard Pure Edition's `bin64/dinput8.dll`. Each edition stays cleanly isolated.

### Option A: Steam Workshop Pro Edition + Standalone `bin64/dinput8.dll` (Recommended)
1. Subscribe to and enable **HyperSmooth Pro** on Steam Workshop (the client mod updates automatically through Steam).
2. Download [`版本快照/DST_HyperSmooth_Pro_v3.0.0.zip`](版本快照/DST_HyperSmooth_Pro_v3.0.0.zip) from this repo, [GitHub Releases](https://github.com/wangxu1428/DST-HyperSmooth-240FPS/releases), or QQ Group `978808336`, and **extract the full zip**.
3. Close *Don't Starve Together*, then install the matching Pro `bin64/dinput8.dll` into `Don't Starve Together/bin64/` (or run `一键安装与更新.bat` to install it cleanly).
4. ⚠️ Launch DST → **Mods → Client Mods** → make sure **only HyperSmooth Pro is enabled** (**do NOT enable Standard Pure `3843218492` at the same time**).

### Option B: All-in-One Local Snapshot Zip
1. Download [`版本快照/DST_HyperSmooth_Pro_v3.0.0.zip`](版本快照/DST_HyperSmooth_Pro_v3.0.0.zip) and **extract the entire zip** to a normal folder first.
2. Close *Don't Starve Together*.
3. Double-click **`一键安装与更新.bat`** → type **`1`** and press Enter.
4. Launch DST → **Mods → Client Mods** → enable local HyperSmooth Pro (uncheck any Workshop copy or Standard Pure `3843218492` so they don't conflict).
5. **Want to uninstall?** Run the same `.bat` → type **`2`** and press Enter to cleanly restore vanilla DST (never touches saves or other mods).

---

## Handy In-Game Console Commands (`~`)

| Command | What it does |
| :--- | :--- |
| `c_hsmenu()` | Open / close the Obsidian & Warm Brass Atelier panel |
| `c_hspreset(1)` .. `c_hspreset(8)` | Switch presets (`1` = instant Vanilla Pure, `5` = Bright Minimal) |
| `c_hsopt('walkdamp', 0..1.5)` | Adjust walking damping smoothness (`1` = default, `0` = off) |
| `c_hsopt('camdamp', 0..1.5)` | Adjust camera pan/rotate/zoom damping (`1` = default, `0` = off) |
| `c_hsopt('predlead', 0..1.5)` | Adjust Lag-Comp-OFF movement responsiveness (`1` = default, `0` = off) |
| `c_hs60()` | Toggle 60Hz / 30Hz in solo No-Caves local worlds (disabled on public servers) |
| `c_hshud('zh' \| 'en' \| 'ja' \| 'ko' \| 'auto')` | Hot-switch in-game UI between Chinese, English, Japanese, Korean, or Auto without restarting |

---

## Folder Guide & Developer Docs

- **`版本快照/`**: Ready-to-use release zip archive for players (`DST_HyperSmooth_Pro_v3.0.0.zip`).
- **`CHANGELOG_AND_ROADMAP_EN.md` / `更新日志与路线.md`**: Plain-language updates & roadmap.
- **`native_plugin/`**: C++ native engine (`dinput8.dll`, build via `tools/build_native.ps1` with Zig 0.14).
- **`workshop_mod/dst_smooth_highfps/`**: Client mod & shaders (`tools/build_shaders.py`).
- **`sdk/` & `docs/`**:
  - v4.0 Architecture Blueprint: [`docs/V4_0_ARCHITECTURE_ROADMAP.md`](docs/V4_0_ARCHITECTURE_ROADMAP.md)
  - Shader Extension Spec (`HS_EXT_V1`): [`docs/HS_EXT_V1_SPEC.md`](docs/HS_EXT_V1_SPEC.md) & [`sdk/example_hs_crt_vintage/`](sdk/example_hs_crt_vintage/)
  - Technical Provenance & ADRs: [`docs/PROVENANCE_AND_ARCHITECTURE_EN.md`](docs/PROVENANCE_AND_ARCHITECTURE_EN.md) ([简体中文](docs/PROVENANCE_AND_ARCHITECTURE.md))
  - Third-Party Notices & License: [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md) & [`LICENSE`](LICENSE)
