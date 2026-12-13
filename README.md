<p align="right">
  <strong>简体中文</strong> | <a href="README_EN.md">English</a>
</p>

# DST HyperSmooth — 《饥荒联机版》高帧丝滑引擎（标准纯净版）

> **一句话看懂**：让《饥荒联机版》突破官方 60 帧上限、告别拖泥带水和操作慢半拍。  
> **本分支（`main`）是「标准纯净版」**：**100% 不改游戏画面**，不碰光影、不碰着色器，只专心做高帧流畅与低延迟，最稳最省心！  
> **想要最新版光影工坊 / 8 套手绘画风 / 关预测走路防卡顿 / 双阻尼手感 / 最新版本快照压缩包？** 请直接切换 👉 **[`studio-edition` 光影工坊版分支](https://github.com/wangxu1428/DST-HyperSmooth-240FPS/tree/studio-edition)**  
> **QQ 交流与反馈群**：`978808336`

---

## 仓库有 3 个版本，选哪个？（别下错分支）

| 版本 | 对应分支 | 适合谁？ | 简单特点 |
| :--- | :--- | :--- | :--- |
| **标准纯净版（你当前在这里）** | **`main`** | **只想要高帧流畅、完全不想改任何画面**的玩家 | 0 光影改动、不碰游戏渲染管线、全显卡兼容性最好 |
| **光影工坊版（最新测试快照在此）** | 👉 [`studio-edition`](https://github.com/wangxu1428/DST-HyperSmooth-240FPS/tree/studio-edition) | **想要最新 v3.0.0 关预测走路防卡顿 + 走路/镜头双阻尼 + 可选 8 套手绘画风与真实阴影**的玩家 | 进图默认仍是原版画面，随时点右上角切画风；内置最新版测试压缩包和更新路线 |
| **专服加速版** | 👉 [`server-hypercore`](https://github.com/wangxu1428/DST-HyperSmooth-240FPS/tree/server-hypercore) | **自己租服务器/开联机专服的服主** | 大基地服务端防卡顿，支持和客户端联动真 60Hz |

---

## 「标准纯净版」能帮你解决什么？

1. **彻底突破 60 帧，画面变丝滑**
   - 默认自动匹配你的显示器刷新率（60/75Hz 屏幕翻倍更顺手，120/144/165/240Hz 高刷屏直接跑满），人物动作、脚底影子、火光、粒子特效、镜头和背包界面一起丝滑补帧。
2. **完全不改画面，拒绝贴图异常**
   - 彻底剥离所有画质/光影/着色器修改，100% 走游戏原版渲染路径，从根源上避开各种显卡驱动引起的黑块、贴图消失或屏闪问题。
3. **打怪走位更跟手，少卡顿加载快**
   - 降低画面输入延迟，快速甩鼠标点地板或强攻不再漏点击；WASD 响应更干脆，进档加载与上下洞穴更快，顺带减掉原版界面的一些无用卡顿。
4. **自带几个超省心的实用小功能**
   - **中文输入法防抢键**：打怪走位时自动屏蔽中文输入法（不再按不出 WASD），打开聊天框或控制台立刻自动恢复打字。
   - **双屏防甩出鼠标锁**：可选开启，防止玩着玩着鼠标飞到副屏误点；按 ESC / 开控制台 / 切屏时自动解锁。
   - **掉帧元凶排查**：觉得装了太多模组变卡？局内输入 `c_hsprof()` 就能看出是哪个模组在拖后腿。

---

## 怎么安装与使用？

### 标准纯净版（`v2.9.8-pure`）
1. **安装客户端模组**：在 Steam 创意工坊订阅并启用 **HyperSmooth · 饥荒超帧丝滑纯净引擎**（或将仓库内 `workshop_mod/dst_smooth_highfps` 复制到游戏 `mods/dst_smooth_highfps`）。
2. **放入加速引擎 `dinput8.dll`**（创意工坊不会自动带 DLL 文件）：
   - 前往 [Releases 页面](https://github.com/wangxu1428/DST-HyperSmooth-240FPS/releases) 下载对应纯净版压缩包（也支持用 DNH 伴侣自动拉取），完全关闭游戏后双击 `一键安装与更新.bat` 一键装好；
   - 或手动把 `dinput8.dll` 放进游戏目录 `<Don't Starve Together>/bin64/`（和 `dontstarve_steam_x64.exe` 在一起）。
3. 进游戏后可在 **`ESC → 设置 → 画面 → 刷新率`** 里随时改目标帧率；`v2.9.8-pure` 新增**关「行为预测」防卡顿、走路与镜头阻尼手感、农田作物防错位、以及单人无洞穴档默认真 60Hz**（依然 100% 不改原版画面），可在模组设置里直接选档或局内微调。

> 💡 **想体验最新 v3.0.0（修好了关「行为预测」走路一卡一卡 + 走路/镜头阻尼感回归 + 单人无洞穴真 60Hz + 8 套手绘画风）？**  
> 直接点这里去 [`studio-edition` 分支](https://github.com/wangxu1428/DST-HyperSmooth-240FPS/tree/studio-edition)，打开 **`版本快照/`** 文件夹下载压缩包，解压双击一键安装即可！

---

## 几个顺手的局内命令（按 `~` 打开控制台）

| 命令 | 作用 |
| :--- | :--- |
| `c_hshud("simple" \| "detail" \| "off")` | 切换右上角帧率/延迟提示条显示（简洁 / 详细 / 隐藏） |
| `c_hshud("zh" \| "en")` | 局内零重启切换中文 / 英文提示 |
| `c_hsopt("walkdamp" \| "camdamp" \| "predlead", 0..1.5)` | 实时微调走路阻尼、镜头阻尼或关预测跟手提前量（`1` 默认，`0` 关闭） |
| `c_hs60()` | 仅单人无洞穴本地档可用：手动切换真 60Hz / 30Hz（进公服自动禁用） |
| `c_hsclip()` | 开关双屏防甩出鼠标锁 |
| `c_hsprof()` | 扫描一下当前到底是哪个模组在让你掉帧 |
| `c_hslatency()` | 查看当前操作延迟和网络状态 |

---

## 常见问题（FAQ）

- **问：这是外挂吗？进公共服安全吗？**  
  不是外挂。纯客户端流畅度优化，不改游戏规则和数值，进任何官方服和公共服都安全。
- **问：和 `LuaJIT2`（工坊 3444078585）冲突吗？**  
  不冲突，已做自动兼容避让。
- **问：以后想卸载恢复原版怎么办？**  
  删掉游戏 `bin64/dinput8.dll`（或运行安装脚本选 `2` 一键卸载）并取消勾选模组，立刻 100% 变回原版，绝不动你的存档。

---

## 给开发者看的技术与开源信息

- **源码构建**：原生 `dinput8.dll` 位于 `native_plugin/`（使用 Zig 0.14 通过 `tools/build_native.ps1` 构建）；客户端模组位于 `workshop_mod/dst_smooth_highfps/`。
- **最新演进路线**：请查看 [`studio-edition` 分支的更新日志与路线](https://github.com/wangxu1428/DST-HyperSmooth-240FPS/tree/studio-edition) 以及远期架构蓝图 [`docs/V4_0_ARCHITECTURE_ROADMAP.md`](docs/V4_0_ARCHITECTURE_ROADMAP.md)。
- **技术溯源与开源授权**：[`docs/PROVENANCE_AND_ARCHITECTURE.md`](docs/PROVENANCE_AND_ARCHITECTURE.md)（[English](docs/PROVENANCE_AND_ARCHITECTURE_EN.md)）｜[`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md)｜[`LICENSE`](LICENSE)


---

## 重要声明：官方免费发行门户、禁止商用与反甩锅免责声明

- **官方永久免费 · 严禁商用**：本仓库现为 **DST HyperSmooth 240FPS（客户端）** 与 **DST HyperCore Server（服务端）** 的**官方免费发行门户与反馈仓库**，核心源码已迁入作者私有仓维护；全部正式发行包仍在 **[Releases](https://github.com/wangxu1428/DST-HyperSmooth-240FPS/releases)** 页面永久免费提供下载与 DNH 自动更新。
- **许可证条款（[LICENSE](LICENSE)）**：遵循 **Freeware Non-Commercial（免费非商用 · 保留所有权利）**，**严禁任何形式的商业售卖、付费打包、去署名换皮、逆向提取受保护发行产物及二次分发魔改版**。如果你是付费购买的本工具或“魔改加速版”，说明你被骗了。
- **反甩锅免责声明**：官方发行包内置正版校验，非官方篡改/换皮版会被原生引擎拒载或标记；**原作者仅对本仓库官方 Releases 的原版包负责，对第三方魔改/换皮版造成的任何崩溃、坏档或掉帧概不受理售后。**
