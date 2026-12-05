<p align="right">
  <a href="更新日志与路线.md">简体中文</a> | <strong>English</strong>
</p>

# DST HyperShade v3.0.0 Updates & Roadmap (Plain-Language Guide)

> Plain-English summary of **what's new in the latest snapshot, where to download it, and what's coming next**.  
> For deep engine internals and developer specs, see [`docs/V4_0_ARCHITECTURE_ROADMAP.md`](docs/V4_0_ARCHITECTURE_ROADMAP.md).

---

## 1. Latest Test Snapshot (Ready to Download)

- **Branch**: `studio-edition` (Visual & Lighting Studio Edition; if you want pure high-FPS with zero visual changes, switch to [`main` — Standard Pure Edition](https://github.com/wangxu1428/DST-HyperSmooth-240FPS/tree/main))
- **Snapshot Date**: `2026-12-05`
- **Direct Download**: [`版本快照/DST_HyperShade_v3.0.0_群内测试包.zip`](版本快照/DST_HyperShade_v3.0.0_群内测试包.zip)
- **What's inside**:
  - Single all-in-one engine file `bin64/dinput8.dll` (`2,059,776 bytes`)
  - Matching client mod `mods/dst_smooth_highfps/` (with 8 built-in hand-painted visual presets)
  - One-click installer & uninstaller (`一键安装与更新.bat`)
  - Plain-language setup guide (`安装与群测说明.txt`)
- **Note**: **No HD texture pack is bundled** (`1.01 MB` / `1,061,643 bytes`, `SHA256: 56A21143EEDA0C6986B4ED7558008670AA1EA17686271141318F2FB142A3B9A3`).

---

## 2. What's Fixed & Improved in This Snapshot

1. **Smooth Walking Even With Lag Compensation Turned OFF**
   - Turning off Lag Compensation for boss fights used to make walking stuttery and delayed. Movement is now smoothed cleanly across network hiccups, starts instantly when you press WASD, safely pulls back if you hit a wall (never clips through walls), and keeps your character, shadow, light, and camera locked together frame-for-frame.
2. **Silky Character & Camera Damping Is Back**
   - Starting, stopping, turning, camera following, Q/E rotation, and mouse-wheel zooming all feel naturally damped with zero overshoot or awkward jolt, while keeping vanilla screen-shake and instant teleport snaps intact.
   - Live tweaks in console (`~`): `c_hsopt('walkdamp', 0..1.5)`, `c_hsopt('camdamp', 0..1.5)`, `c_hsopt('predlead', 0..1.5)`.
3. **Steadier Framerates & Fewer Random Stutters**
   - Removed background thread contention and unnecessary GPU stalls during normal exploration so framerates stay much steadier, without reducing shadow or visual quality.
4. **Farm Crop Alignment & Visible Shadows All Day**
   - Fixed farm crops (carrots, tomatoes, garlic, weeds, etc.) splitting leaves or detaching from soil piles.
   - Restored clear daylight shadows without darkening lit grass, and fixed missing shadows on integrated/laptop GPUs.
   - Upgraded to **8 Hand-Painted Visual Presets** (including the brand-new *Crisp Morning*, *Bright Minimal*, *Sunlit Watercolor*, *Gothic Woodcut*, and upgraded *Moonlit Hearth* where stone walls block firelight). Still **100% Vanilla Pure by default** until you choose a look!
5. **True 60Hz Feel in Solo No-Caves Local Worlds**
   - When playing a solo No-Caves world hosted on your own PC, the game runs at a snappier true 60Hz by default (toggle anytime with `c_hs60()`).
   - **Public servers & worlds with caves always stay 100% stock 30Hz** for complete multiplayer safety.

---

## 3. Roadmap

- **Near Term (v3.0.x Polish)**
  - Add in-game sliders for Walk Damping, Camera Damping, and Movement Lead directly into the side panel based on community feedback.
  - Investigate and fix the rare ultrawide + Eagle-Eye camera split-line report once tester logs arrive.
  - Collect more laptop / integrated-GPU logs to confirm rock-solid shadows and pacing across all hardware.
- **Mid Term (v3.1 Multiplayer 60Hz & Mega-Base Smoothness)**
  - Pair with [`server-hypercore`](https://github.com/wangxu1428/DST-HyperSmooth-240FPS/tree/server-hypercore) for tested multiplayer 60Hz servers.
  - Keep hunting down mega-base frame spikes (1,500+ entities).
- **Long Term (v4.0 Next-Gen Engine)**
  - Deeper rendering and lighting upgrades aimed at keeping 3,000–5,000 entity mega-bases silky smooth with lightweight multi-light shadows (technical blueprint: [`docs/V4_0_ARCHITECTURE_ROADMAP.md`](docs/V4_0_ARCHITECTURE_ROADMAP.md)).
