<p align="right">
  <a href="更新日志与路线.md">简体中文</a> | <strong>English</strong>
</p>

# HyperSmooth Pro v3.0.0 Updates & Roadmap (Plain-Language Guide)

> Plain-English summary of **what's new in HyperSmooth Pro (High-FPS & Lighting Pro Edition), where to download and pair it with Steam Workshop, and what's coming next**.  
> For deep engine internals and developer specs, see [`docs/V4_0_ARCHITECTURE_ROADMAP.md`](docs/V4_0_ARCHITECTURE_ROADMAP.md).

---

## 1. Latest Pro Package & Steam Workshop Pairing

- **Edition & Branch**: **HyperSmooth Pro** v3.0.0 (`studio-edition` branch; if you only want pure high-FPS with zero visual changes, switch to [`main` — Standard Pure Edition](https://github.com/wangxu1428/DST-HyperSmooth-240FPS/tree/main), Steam Workshop ID `3843218492`)
- **Latest Update Date**: `2026-12-07`
- **Where to Download**:
  - Repository Snapshot: [`版本快照/DST_HyperSmooth_Pro_v3.0.0.zip`](版本快照/DST_HyperSmooth_Pro_v3.0.0.zip) (`1,202,970` bytes, SHA-256: `6D7550A10833F2BFE8B9D919050FC2F07E697F60F1AC86F6AA42A3DD7EBC15BA`)
  - [GitHub Releases](https://github.com/wangxu1428/DST-HyperSmooth-240FPS/releases)
  - QQ Community Group: **`978808336`**
- **What's Inside**:
  - Dedicated all-in-one Pro native engine `bin64/dinput8.dll` (`2,131,456` bytes, SHA-256: `E048C695DE68C37862E100EC5003AC03611C2161E64412AB7B15F293DCADA7F2`)
  - Matching client mod `mods/dst_smooth_highfps/` (Obsidian & Warm Brass Atelier panel, 8 hand-painted presets, 4-language UI)
  - One-click installer, preflight check & uninstaller (`一键安装与更新.bat` / `OneClick_Install_Update.bat`)
  - **No HD texture pack bundled** — lightweight download.
- **Steam Workshop Pairing & Conflict Safety**:
  - Recommended setup: subscribe to **HyperSmooth Pro** on Steam Workshop, and pair it with the standalone Pro `bin64/dinput8.dll` from `DST_HyperSmooth_Pro_v3.0.0.zip`.
  - **No shared-repo DNH auto-fetch by design**: HyperSmooth Pro intentionally does **not** auto-fetch `dinput8.dll` from the shared repo, so it will never overwrite or clash with Standard Pure Edition's DLL.
  - ⚠️ **Never enable Standard Pure (`3843218492`) and HyperSmooth Pro at the same time!**

---

## 2. 2026-12-07 Latest Updates (Pure v2.9.10 Port + Workshop Pro Launch Prep)

In commit `4409431` and the v3.0.0 Steam Workshop Pro launch upgrades, we shipped four major polish areas:

1. **Ported Pure v2.9.10 Core Smoothness Fixes (`4409431`)**
   - **Instant Teleport Camera Snap**: Wortox Soul Hop, Lazy Explorer, and wormhole teleports now snap the camera instantly instead of dragging or trailing behind.
   - **Full-Backend Live VSync Unlock**: Unlocked VSync across all graphics backends so DST no longer gets stuck at a stubborn 60 FPS cap.
   - **Restored Silky Walk Smoothness**: Tightened movement pacing to remove walk micro-stutters.
   - **Backpack Hover Cursor-Move FPS Drop Fix**: Moving your mouse cursor across inventory and backpack slots no longer causes sudden frame-rate drops.
2. **New Obsidian & Warm Brass Atelier Panel + Exclusive Pro Icon & Cover**
   - Redesigned the in-game control panel in a refined **Obsidian & Warm Brass Atelier** theme with clearer visual hierarchy, paired with HyperSmooth Pro's dedicated icon and Workshop cover art.
3. **In-Game 4-Language Auto-Detection & Live Hot-Switching**
   - Automatically detects your game locale and supports **Simplified/Traditional Chinese, English, Japanese, and Korean** out of the box. Switch anytime without restarting via `c_hshud('zh'|'en'|'ja'|'ko'|'auto')`.
4. **Dual-Edition Conflict Guard & DLL Flavor Self-Check**
   - Automatically detects if Standard Pure (`3843218492`) is enabled alongside Pro or if the wrong Pure/Pro `bin64/dinput8.dll` is loaded, giving a clear warning so mixed setups never silently break.

---

## 3. v3.0.0 Foundation Highlights (2026-12-05)

1. **Smooth Walking Even With Lag Compensation Turned OFF**
   - Smoothed movement cleanly across network hiccups, instant WASD start, safe wall pullback without clipping, and frame-locked character, shadow, light, and camera alignment.
2. **Silky Character & Camera Damping**
   - Natural inertia for walking, camera follow, Q/E rotation, and mouse-wheel zoom while preserving vanilla screen-shake (`c_hsopt('walkdamp'|'camdamp'|'predlead', 0..1.5)`).
3. **Steadier FPS, Farm Crop Alignment, Daylight Shadows & 8 Hand-Painted Looks**
   - Removed background thread contention and GPU stalls; fixed multi-leaf farm crops detaching from soil; restored clear daylight shadows (including integrated/laptop GPUs); shipped 8 hand-painted presets while staying **100% Vanilla Pure by default**.
4. **True 60Hz Feel in Solo No-Caves Local Worlds**
   - Runs at a snappier true 60Hz in solo No-Caves worlds (toggle anytime with `c_hs60()`), while **public servers & worlds with caves always stay 100% stock 30Hz**.

---

## 4. Roadmap

- **Near Term (v3.0.x Workshop Polish)**
  - Add in-game sliders for Walk Damping, Camera Damping, and Movement Lead directly into the Obsidian & Warm Brass Atelier panel based on community feedback.
  - Investigate and fix the rare ultrawide + Eagle-Eye camera split-line report once tester logs arrive.
  - Collect more laptop / integrated-GPU logs to confirm rock-solid VSync unlock, shadows, and pacing across all hardware.
- **Mid Term (v3.1 Multiplayer 60Hz & Mega-Base Smoothness)**
  - Pair with [`server-hypercore`](https://github.com/wangxu1428/DST-HyperSmooth-240FPS/tree/server-hypercore) for tested multiplayer 60Hz servers.
  - Keep hunting down mega-base frame spikes (1,500+ entities).
- **Long Term (v4.0 Next-Gen Engine)**
  - Deeper rendering and lighting upgrades aimed at keeping 3,000–5,000 entity mega-bases silky smooth with lightweight multi-light shadows (technical blueprint: [`docs/V4_0_ARCHITECTURE_ROADMAP.md`](docs/V4_0_ARCHITECTURE_ROADMAP.md)).
