<p align="right">
  <strong>简体中文</strong> | <a href="README_EN.md">English</a>
</p>

<h1 align="center">DST HyperSmooth &amp; HyperCore · 官方免费发布门户</h1>

> [!IMPORTANT]
> **禁止使用 Claude / Claude Code 处理本项目受保护的内容。** 个人使用、第三方 API、自动路由和零留存模式也在限制范围内。违规者立即失去本许可授予的权利。详见 [LICENSE](./LICENSE)。

<p align="center">
  <strong>《饥荒联机版》240 帧丝滑客户端（HyperSmooth）与大基地专服原生加速引擎（HyperCore Server）唯一官方发布页</strong>
</p>

<p align="center">
  <a href="https://github.com/wangxu1428/DST-HyperSmooth-240FPS/releases"><img src="https://img.shields.io/badge/Releases-官方永久免费下载-2ea44f?style=flat-square" alt="Releases" /></a>
  <a href="https://steamcommunity.com/sharedfiles/filedetails/?id=3843218492"><img src="https://img.shields.io/badge/纯净版工坊-3843218492-1b2838?style=flat-square" alt="Pure Workshop" /></a>
  <a href="https://steamcommunity.com/sharedfiles/filedetails/?id=3852303403"><img src="https://img.shields.io/badge/Pro工坊-3852303403-6f42c1?style=flat-square" alt="Pro Workshop" /></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-Freeware%20Non--Commercial-orange?style=flat-square" alt="License" /></a>
  <img src="https://img.shields.io/badge/QQ交流群-978808336-12b7f5?style=flat-square" alt="QQ Group" />
</p>

<p align="center">
  <a href="#产品线与官方下载">版本选择与下载</a> ·
  <a href="#快速安装与卸载">快速安装</a> ·
  <a href="#常用局内命令">局内命令</a> ·
  <a href="#常见问题">常见问题</a> ·
  <a href="THIRD_PARTY_NOTICES.md">第三方开源致谢</a> ·
  <a href="LICENSE">免费非商用协议</a> ·
  <a href="https://github.com/wangxu1428/DST-HyperSmooth-240FPS/issues">问题反馈</a>
</p>

<p align="center">
  <img src="workshop_preview.png" width="640" alt="DST HyperSmooth 240FPS Preview" />
</p>

> [!IMPORTANT]
> - **官方永久免费发布门户**：本仓库仅作为 **DST HyperSmooth 240FPS（客户端）**、**DST HyperCore Server（专服）** 与 **DNH 原生补丁管理器** 的唯一官方免费发行门户与反馈仓库；核心源码均保存在作者私有仓，全部正式包与 DNH 自动更新都在 **[Releases](https://github.com/wangxu1428/DST-HyperSmooth-240FPS/releases)** 页面永久免费提供。
> - **禁止商用与反甩锅声明**：遵循 [Freeware Non-Commercial（免费非商用 · 保留所有权利）](LICENSE)，**严禁任何形式的商业售卖、付费整合包捆绑、去署名换皮、逆向提取受保护发行产物或分发魔改版**。如果你是花钱买的本工具或“魔改加速版”，说明你被骗了；原作者**仅对本仓库官方 Releases 原版包负责，对第三方魔改/换皮版引发的任何崩溃、坏档或掉帧概不受理售后**。

---

## 产品线与官方下载

全系列产品统一通过 **[GitHub Releases](https://github.com/wangxu1428/DST-HyperSmooth-240FPS/releases)** 免费下载（本仓库仅有 `main` 门户分支，所有历史发行包与 DNH 更新源均保留在 Releases 资产中）：

| 产品线 | 适用人群 | 核心特点 | 官方下载入口 |
| :--- | :--- | :--- | :--- |
| **HyperSmooth 标准纯净版（客户端）** | 只想要 120/144/240Hz 高帧流畅、**100% 不改任何游戏画面**的玩家 | 零光影/着色器钩子、全显卡最稳兼容、2.5× 极速加载、关预测防卡顿与双阻尼手感 | 👉 [`v2.9.11-pure` 下载](https://github.com/wangxu1428/DST-HyperSmooth-240FPS/releases/tag/v2.9.11-pure) · [工坊 `3843218492`](https://steamcommunity.com/sharedfiles/filedetails/?id=3843218492) |
| **HyperSmooth Pro 光影专业版（客户端，公测 / Pre-release）** | 想要高帧丝滑 + **可选 8 套手绘画风与真实阴影**的玩家 | 进图默认原版画风可随时热切、4 语言自动识别、双版本冲突自检 | 👉 [`v3.1.2-pro` 下载](https://github.com/wangxu1428/DST-HyperSmooth-240FPS/releases/tag/v3.1.2-pro) · [工坊 `3852303403`](https://steamcommunity.com/sharedfiles/filedetails/?id=3852303403) |
| **DST HyperCore Server v2.0 JIT（专服封印版，公测 / Pre-release）** | 自己开联机专服 / 租服务器跑千人大基地的服主 | Windows x64 原生 C++ + 内嵌 LuaJIT 2.1 加速引擎（4,662 实体实测 3.8×–4.4× 提速）、零存档锁死、内嵌加密核心正版校验 | 👉 [`server-v2.0.0-beta1` 下载](https://github.com/wangxu1428/DST-HyperSmooth-240FPS/releases/tag/server-v2.0.0-beta1) · [工坊 `3843479810`](https://steamcommunity.com/sharedfiles/filedetails/?id=3843479810) |
| **DNH 原生补丁管理器（伴侣工具）** | 希望自动同步更新客户端/服务端原生 DLL 的玩家与服主 | 配合工坊伴侣自动拉取本仓库 Releases 的官方原生 DLL，带备份回滚 | 👉 [`dnh-v1.2.2` 下载](https://github.com/wangxu1428/DST-HyperSmooth-240FPS/releases/tag/dnh-v1.2.2) · [工坊 `3846096084`](https://steamcommunity.com/sharedfiles/filedetails/?id=3846096084) |

> Releases 页的 Latest 指标准纯净版。使用旧版专服 v1.6.0-beta6 的 Windows 服主请从 [v2.9.11-pure](https://github.com/wangxu1428/DST-HyperSmooth-240FPS/releases/tag/v2.9.11-pure) 单独下载 `iphlpapi.dll`，配合工坊模组 `3843479810` 使用。请勿与 v2.0 专服包混用。
> [!WARNING]
> **防冲突提醒**：客户端 **「标准纯净版（`3843218492`）」** 与 **「HyperSmooth Pro 专业版（`3852303403`）」** 二选一启用，**切勿同时勾选**；放入 `bin64/dinput8.dll` 时请确保与所选版本配套。

---

## 核心特性一览

### 客户端 · DST HyperSmooth 240FPS
1. **突破 60 帧上限，全实体丝滑补帧**：自动匹配显示器刷新率（120 / 144 / 165 / 240Hz+），覆盖人物骨骼动画、脚底阴影、火光、粒子特效、镜头与背包界面。
2. **输入跟手与 2.5× 极速加载**：降低帧队列延迟，优化关「行为预测」下的步态平滑与走路/镜头双阻尼手感，修复瞬移镜头拖影与背包悬停掉帧，加速进档与上下洞穴。
3. **内置防坑实用工具**：打怪自动屏蔽中文输入法防抢 WASD、可选双屏防甩出鼠标锁（`c_hsclip()`）、掉帧模组一键排查（`c_hsprof()`）。

### 服务端 · DST HyperCore Server
1. **默认纯服务端、零存档锁死**：标准 `30Hz` 模式下原版玩家零下载直连；随时卸载 100% 回归原版专服读档。
2. **大基地全栈原生加速**：集成无锁 `mimalloc`、反 STW 增量 GC 护盾、空间查询加速、`O(N log N)` `FastAStar`、SIMD `libdeflate` 极速加载、异步原子存档队列与分层副本构造限流；最新 `v2.0.0-beta1` 已正式集成内嵌 LuaJIT 2.1 JIT 引擎与反篡改正版封印校验（4,662 实体极限压测提速 3.8×–4.4×）。

---

## 快速安装与卸载

### 客户端安装（标准纯净版 / Pro 专业版）
1. 前往 **[Releases](https://github.com/wangxu1428/DST-HyperSmooth-240FPS/releases)** 下载对应版本的压缩包并**完整解压**（也可订阅对应 Steam 创意工坊模组，再通过 Releases 或 DNH 补齐原生 `bin64/dinput8.dll`）。
2. **完全关闭游戏**，双击解压目录内的 `一键安装与更新.bat`（或手动将 `dinput8.dll` 放入 `<Don't Starve Together>/bin64/`，与 `dontstarve_steam_x64.exe` 同级）。
3. 启动游戏，在「客户端模组」中仅启用所选的**一个**版本；进图后可在 **`ESC → 设置 → 画面 → 刷新率`** 随时修改目标帧率。

### 服务端安装（DST HyperCore Server）
1. 从 **[Releases](https://github.com/wangxu1428/DST-HyperSmooth-240FPS/releases)** 下载 Windows 或 Linux x86_64 对应专服压缩包。
2. 将压缩包内的服务端模组放入专服 `mods/` 并启用（或订阅工坊 `3843479810`），将 `bin64/iphlpapi.dll`（Windows）或 `bin64/libhypercore.so`（Linux）及 `dst_hypercore.ini` 放入专服 `bin64/` 目录启动即可。

### 无痕卸载
- **客户端**：删除 `<Don't Starve Together>/bin64/dinput8.dll`（或运行安装脚本选择卸载）并取消勾选模组，100% 恢复原版，绝不触碰存档。
- **服务端**：删除专服 `bin64/iphlpapi.dll`（或移除 `LD_PRELOAD` 与 `libhypercore.so`）并停用服务端模组，原版专服照常读档。

---

## 常用局内命令

> 游戏内按 `~` 打开控制台输入：

| 命令 | 作用 |
| :--- | :--- |
| `c_hshud("simple" \| "detail" \| "off")` | 切换右上角帧率/延迟提示条（简洁 / 详细 / 隐藏） |
| `c_hshud("zh" \| "en")` | 局内免重启切换中文 / 英文提示（Pro 版额外支持 `ja` / `ko` / `auto`） |
| `c_hsopt("walkdamp" \| "camdamp" \| "predlead", 0..1.5)` | 实时微调走路阻尼、镜头阻尼或关预测提前量（`1` 默认，`0` 关闭） |
| `c_hs60()` | 仅单人无洞穴本地档可用：切换真 60Hz / 30Hz（进公服自动禁用） |
| `c_hsclip()` | 开关双屏防甩出鼠标锁 |
| `c_hsprof()` | 扫描排查当前拖慢帧率的模组 |
| `c_hslatency()` | 查看当前操作延迟与网络状态 |

---

## 常见问题

- **问：这是外挂吗？进官方服/公共服安全吗？**  
  不是外挂。纯客户端流畅度与输入体验优化，不修改游戏规则与数值，进任何官方服与公共服均安全。
- **问：和 `DontStarveLuaJIT2`（工坊 `3444078585`）冲突吗？**  
  不冲突，已内置外源 LuaJIT 自动检测与兼容退让。
- **问：为什么公开仓库里不放源码和历史分支了？**  
  为防止盗用源码、借商业 AI 换皮魔改收费以及把魔改故障甩锅给原作者，核心源码已全部迁入作者私有仓维护。本仓库保持纯净门户形态，**全部官方正式包与 DNH 自动更新永久免费提供**。
- **问：遇到 Bug 去哪反馈？**  
  请直接在本仓库提交 **[Issues](https://github.com/wangxu1428/DST-HyperSmooth-240FPS/issues)** 或加入 QQ 交流群 **`978808336`**（反馈请附带官方版本号与日志文件）。

---

## 许可协议与第三方开源致谢

- **项目许可**：[LICENSE](LICENSE)（Freeware Non-Commercial · All Rights Reserved · Copyright © 2026 Hakimi Tech Lab）
- **第三方开源组件声明**：[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)（合规声明 `libdeflate v1.23`、`mimalloc v2.1.7`、`LuaJIT 2.1`、`StarveJIT`、`DST-BCAS-Studio` 与 `DST-KeyBind-UI` 等 MIT 开源组件）

