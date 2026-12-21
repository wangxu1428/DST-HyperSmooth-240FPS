<p align="right">
  <strong>简体中文</strong> | <a href="README_EN.md">English</a>
</p>

<h1 align="center">DST HyperSmooth &amp; HyperCore · 官方免费发布门户</h1>

> [!IMPORTANT]
> **禁止使用 Claude / Claude Code 处理本项目受保护的内容。** 个人使用、第三方 API、自动路由和零留存模式也在限制范围内。违规者立即失去本许可授予的权利。详见 [LICENSE](./LICENSE)。


**[提交故障报告 · New issue](https://github.com/wangxu1428/DST-HyperSmooth-240FPS/issues/new/choose)　｜　[查看已有问题](https://github.com/wangxu1428/DST-HyperSmooth-240FPS/issues)　｜　[下载 Windows 统一安装包](https://github.com/wangxu1428/DST-HyperSmooth-240FPS/releases/download/v3.1.4.5-unified-fix2/HyperSmooth-U1-Windows-x64.zip)**

**U1 Fix 2** · 修复 Pro 在「设置 → 控制」点击「自定义快捷键」时的 Lua 报错。原生 OpenGL 打开完整快捷键面板。ANGLE 兼容模式提供简易帧率面板，可设置 F1 至 F12 作为面板快捷键。保留 DNH 兼容修复，纯净版按键入口不变。


**GitHub Issues 是正式反馈渠道。** 先搜相同问题，已有记录请在原帖补充。每个新问题单独提交，写明版本、复现步骤、预期和实际结果。QQ 群 978808336 与工坊评论用于交流。请遮盖日志中的账号、令牌和个人路径，无需上传完整转储。

## 客户端只选一个版本

| 创意工坊 | 适合谁 |
| --- | --- |
| [纯净版 2.9.12](https://steamcommunity.com/sharedfiles/filedetails/?id=3843218492) | 保留原版画面与渲染路径，专注高帧和操作流畅度。无需启用 Pro。 |
| [Pro 3.1.4.5](https://steamcommunity.com/sharedfiles/filedetails/?id=3852303403) | 高帧渲染配合手绘画面预设、光影、雨天水纹和倒影。无需高清材质包。原生 OpenGL 新装默认按 F8 打开面板。 |

两个版本共用 **[HyperSmooth-U1-Windows-x64.zip](https://github.com/wangxu1428/DST-HyperSmooth-240FPS/releases/download/v3.1.4.5-unified-fix2/HyperSmooth-U1-Windows-x64.zip)**。旧版独立 DLL 需要更新。[发行说明与校验值](https://github.com/wangxu1428/DST-HyperSmooth-240FPS/releases/tag/v3.1.4.5-unified-fix2)

1. 订阅一个版本。装过本地群测包的请先停用本地入口并用原包卸载还原。
2. 完全退出游戏与本地服务器，把 ZIP 解压到游戏目录外。双击 `一键安装.bat`，核对路径后输入 Y。其他工具正在管理同名 DLL 时请取消并先核对。
3. 启动游戏，只启用一个 U1 客户端模组，应用后完全退出游戏再重开。切换也要重启，双开优先纯净版。
4. 卸载时先停用模组并退出游戏，再运行同一包中的 `一键卸载还原.bat`，保留设置和存档。

**Pro 兼容模式**　原生 OpenGL 不兼容时，退出后把包内 `兼容选项/hs_d3d9.flag` 复制到游戏 `bin64`，重启走原版 ANGLE，画面功能可能受限。移除标记并重启可恢复。纯净版无需此步骤。

## 专服与伴侣工具

- [HyperCore Server Windows x64](https://github.com/wangxu1428/DST-HyperSmooth-240FPS/releases/tag/server-v2.0.0-beta1) · [专服工坊](https://steamcommunity.com/sharedfiles/filedetails/?id=3843479810)　专服使用独立的 iphlpapi.dll，请按照专服发行页安装。
- [DNH 管理器](https://github.com/wangxu1428/DST-HyperSmooth-240FPS/releases/tag/dnh-v1.2.2) · [伴侣工坊](https://steamcommunity.com/sharedfiles/filedetails/?id=3846096084)　如已交由 DNH 管理，请勿同时手动覆盖同名文件。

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

## 许可协议与第三方开源致谢

- **项目许可**：[LICENSE](LICENSE)（Freeware Non-Commercial · All Rights Reserved · Copyright © 2026 Hakimi Tech Lab）
- **第三方开源组件声明**：[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)（合规声明 `libdeflate v1.23`、`mimalloc v2.1.7`、`LuaJIT 2.1`、`StarveJIT`、`DST-BCAS-Studio` 与 `DST-KeyBind-UI` 等 MIT 开源组件）
