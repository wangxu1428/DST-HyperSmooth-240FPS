<p align="right">
  <a href="README.md">简体中文</a> | <strong>English</strong>
</p>

<h1 align="center">DST HyperSmooth &amp; HyperCore — Official Free Release Portal</h1>

> [!IMPORTANT]
> **Do not process covered material with Claude, Claude Code or other Anthropic services.** This includes personal use, third-party APIs, automatic routing and zero-retention modes. A breach immediately terminates permissions under this [LICENSE](./LICENSE).


**[Report a bug](https://github.com/wangxu1428/DST-HyperSmooth-240FPS/issues/new/choose) · [Search existing issues](https://github.com/wangxu1428/DST-HyperSmooth-240FPS/issues) · [Download the Windows installer](https://github.com/wangxu1428/DST-HyperSmooth-240FPS/releases/download/v3.1.4.5-unified-fix2/HyperSmooth-U1-Windows-x64.zip)**

**U1 Fix 2** · Fixes a Lua error when opening Pro hotkeys from Controls. Native OpenGL keeps the full editor. ANGLE offers a compact FPS panel with a selectable F1–F12 shortcut. Includes the DNH fix.


GitHub Issues is the official bug tracker. Add details to an existing issue when possible. Include versions, steps and observed behavior. Remove account IDs, tokens and personal paths from logs. Workshop comments and QQ are for discussion.

## Choose one client edition

- [Pure 2.9.12](https://steamcommunity.com/sharedfiles/filedetails/?id=3843218492) keeps stock rendering and focuses on frame pacing.
- [Pro 3.1.4.5](https://steamcommunity.com/sharedfiles/filedetails/?id=3852303403) adds lighting, reflections, a sun-only shadow option and visual presets. F8 opens the panel on a fresh native OpenGL setup.

Both use [HyperSmooth-U1-Windows-x64.zip](https://github.com/wangxu1428/DST-HyperSmooth-240FPS/releases/download/v3.1.4.5-unified-fix2/HyperSmooth-U1-Windows-x64.zip). [Release notes and checksums](https://github.com/wangxu1428/DST-HyperSmooth-240FPS/releases/tag/v3.1.4.5-unified-fix2)

1. Subscribe to one edition. Disable and uninstall local test builds using their original restore script.
2. Close DST and local servers. Extract outside the game folder and run `一键安装.bat`. Verify the path and confirm with Y. Cancel if another tool manages the same DLL.
3. Enable one edition, apply, quit completely and restart. Repeat after switching. Pure takes priority when both are enabled.
4. To restore, disable the mod, exit and run `一键卸载还原.bat`.

If native OpenGL fails, copy `兼容选项/hs_d3d9.flag` into `bin64` and restart Pro. ANGLE may limit visual features. Remove the flag to revert.

## Server and tools

[HyperCore Server](https://github.com/wangxu1428/DST-HyperSmooth-240FPS/releases/tag/server-v2.0.0-beta1) · [Server Workshop](https://steamcommunity.com/sharedfiles/filedetails/?id=3843479810) · [DNH](https://github.com/wangxu1428/DST-HyperSmooth-240FPS/releases/tag/dnh-v1.2.2) · [DNH Workshop](https://steamcommunity.com/sharedfiles/filedetails/?id=3846096084)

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

## Licensing & Third-Party Notices

- **Project License**: [LICENSE](LICENSE) (Freeware Non-Commercial · All Rights Reserved · Copyright © 2026 Hakimi Tech Lab)
- **Third-Party Open-Source Notices**: [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) (`libdeflate v1.23`, `mimalloc v2.1.7`, `LuaJIT 2.1`, `StarveJIT`, `DST-BCAS-Studio`, and `DST-KeyBind-UI`, each under its respective MIT License)
