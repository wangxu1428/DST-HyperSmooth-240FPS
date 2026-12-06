local is_zh = (locale == "zh" or locale == "zhr" or locale == "zht")
local function L(zh, en)
    if is_zh then
        return zh
    end
    return en
end

name = L("HyperSmooth · 饥荒超帧丝滑纯净引擎", "DST HyperSmooth — Pure FPS & Motion Engine")
description = L([[
让《饥荒联机版》真正顺滑起来的纯客户端高帧加速模组（标准纯净版 · 100% 不改原版画面）。

【v2.9.10-pure 玩家反馈专项修复】
1. 修复传送后镜头缓慢移动/龟速追踪：修复开启镜头阻尼时沃托克斯灵魂跳跃、懒人魔杖等无 Snap() 瞬移每帧清零弹簧速度的 Bug，144/240Hz 下瞬移追踪恢复丝滑顺手。
2. 彻底根治设 240 FPS 仍被锁 60 帧：纯净版新增渲染线程轻量 Swap 透传与实时 VSync 解锁，覆盖启动竞态、局内热切帧率、高刷屏/双屏/切换全屏重建窗口等全部场景。
3. 找回初版丝滑走路手感：修复纯净版多线程渲染 1–2 帧骨骼停顿、单人/开行为预测下 30Hz 步态速度脉动，以及关行为预测时左键点击移动的锯齿感。
4. 优化悬停背包物品并移动光标时的掉帧：新增防拖拽悬停高频鼠标消息合并与 ShowMe/Insight 100% 兼容的悬停文本叶级缓存，大幅削减 240Hz 冗余文本重排开销。

【v2.9.9-pure 暗夜工坊新版面板 & 局内实时阻尼微调】
1. 全新重绘「暗夜工坊 · 曜石暖金」局内面板：自研 4× 超采抗锯齿圆角图集、柔和阴影、240Hz 缓动胶囊开关与机械圆形进度滑块，告别旧版直角菜单。
2. 新增局内实时微调条：面板直接实时调节「走路微抖阻尼」「镜头平滑阻尼」与「面板显示大小（75%~150%）」，点数值一键重置，同时修复英文副标题排版溢出。
3. 100% 保持纯血零画质接管：完全不碰任何着色器或画面滤镜。

【v2.9.8-pure 手感与稳帧大更新】
1. 关掉「行为预测」走路不再一顿一顿的：打 Boss 关预测走位更跟手，撞墙不穿模回弹，人物、影子、光源和镜头完全同步不劈叉。
2. 走路和转镜头的「丝滑阻尼感」回来了：起步/急停/转向、镜头跟随、按 Q/E 旋转和滚轮缩放都更柔和顺手，不会生硬也不会晃过头（模组配置可自由选档，或局内按 ~ 用 c_hsopt('walkdamp', 1) / c_hsopt('camdamp', 1) 实时微调）。
3. 帧率更稳、农田作物不再错位：减少跑图时的突发掉帧，同时修好了胡萝卜/番茄等农田作物叶子错开的小毛病。
4. 自己开单人无洞穴档默认真 60Hz 更跟手：进联机公共服或带洞穴房间完全保持原版 30Hz 不乱改，单人无洞穴档随时可用 c_hs60() 切换对比。

【为什么很多人喜欢标准纯净版？】
• 不碰任何光影、滤镜和着色器，100% 保持游戏原版画面，核显/老笔记本也能放心用，不花屏不闪屏。
• 突破 60 帧上限并自动匹配显示器刷新率，进档加载、上下洞穴更省时间，还自带中文输入法防抢键（打怪不再按不出 WASD）和掉帧模组排查（c_hsprof()）。
• 提醒：请顺手把 bin64/dinput8.dll 更新到配套 v2.9.10-pure（支持 DNH 伴侣一键更新，或在 GitHub / 群文件下载）。

━━━━━━━━━━━━━━━━━━━━━━
★ 想要 8 套手绘画风、真实软阴影、水面反光、石墙挡火光？
欢迎体验我们的全新「光影专业版（HyperShade v3.0.0）」！默认进图仍是原版画面，点右上角随时秒切 8 套原创手绘画风。
▶ QQ 交流 / 反馈 / 专业版群测免费领包群：978808336
▶ 开源仓库与新版下载：github.com/wangxu1428/DST-HyperSmooth-240FPS
]], [[
Pure client-side high-FPS & smooth-motion engine for Don't Starve Together (Standard Pure Edition — 100% stock visuals, zero shader or lighting overrides).

[What's New in v2.9.10-pure]
1. Fixed Slow Camera Crawl After Teleports: Removed the per-frame spring velocity reset on non-Snap() teleports (Wortox Soul Hop, Lazy Explorer, etc.) when Camera Damping is on, restoring snappy smooth tracking at 144/240Hz.
2. Fixed 60 FPS Cap When Set to 240 FPS: Added a zero-GL-state Render-Thread swap passthrough and live VSync unlock covering startup races, live FPS switches, high-Hz/dual-monitor setups, and fullscreen/window rebuilds.
3. Restored Initial-Release Walking Smoothness: Fixed Pure Edition threaded-renderer 1-2f skeletal freezes, eliminated 30Hz velocity pulsing in solo/Lag-Comp-ON walk damping, and smoothed click-to-walk & Lag-Comp-OFF coasting.
4. Fixed Backpack Hover + Cursor Move FPS Drops: Added drag-safe hover WM_MOUSEMOVE coalescing for high-polling-rate mice and ShowMe/Insight-compatible leaf HoverText & region-size caching.

[What's New in v2.9.9-pure]
1. Redesigned Obsidian & Warm Brass Atelier Panel: Custom 4x-supersampled anti-aliased rounded UI atlas, soft drop shadows, 240Hz animated capsule switches, and machined slider knobs.
2. Live In-Game Damping & Scale Controls: Adjust Walk Micro-Jitter Damping, Camera Follow Smoothing, and Panel Display Scale (75%-150%) live in-game (click any value to reset), plus fixed EN header spacing.
3. Still 100% Pure Zero-Visual-Hooks: Zero shader overrides.

[What's New in v2.9.8-pure]
1. Smooth Walking Even With Lag Compensation OFF: No more choppy stutter or sticky starts during boss kiting; wall-safe responsiveness keeps character, shadow, light, and camera perfectly aligned.
2. Silky Character & Camera Damping: Naturally damped walk start/stop/turn, smooth camera follow, Q/E rotation, and mouse-wheel zoom with zero overshoot (configurable in Mod Config or live via c_hsopt('walkdamp', 1) / c_hsopt('camdamp', 1)).
3. Steadier Framerates & Crop Fix: Trimmed random exploration frame spikes and fixed multi-leaf farm crop alignment.
4. Snappier Solo No-Caves Local Worlds (True 60Hz): Runs local solo No-Caves worlds at 60Hz by default (toggle anytime with c_hs60()); public servers & worlds with caves always stay 100% stock 30Hz.

[Why Standard Pure Edition?]
- Zero shader or graphics hooks: 100% vanilla DST rendering for rock-solid stability on all GPUs and laptops.
- Unlocks past 60 FPS, matches your monitor refresh rate, speeds up loading & cave hops, prevents CJK IME stealing WASD, and includes c_hsprof() to spot laggy mods.
- Tip: Sync bin64/dinput8.dll to v2.9.10-pure (via DNH auto-update or GitHub Releases) for full effect.

---
Want 8 optional hand-painted visual presets, real soft shadows, water reflections, and wall-blocked firelight (still 100% vanilla by default)?
Check out our brand-new HyperShade v3.0.0 Studio Edition on GitHub (studio-edition branch) or join QQ Group 978808336!
GitHub: github.com/wangxu1428/DST-HyperSmooth-240FPS
]])
author = "Hakimi Tech Lab"
version = "2.9.10-pure"
dnh_github = "wangxu1428/DST-HyperSmooth-240FPS"
dnh_github_asset = "dinput8.dll"

api_version = 10
dst_compatible = true
dont_starve_compatible = false
reign_of_giants_compatible = false
shipwrecked_compatible = false

client_only_mod = true
all_clients_require_mod = false

icon_atlas = "modicon.xml"
icon = "modicon.tex"

-- NOTE: Klei executes modinfo.lua in a bare sandbox (no ipairs/pairs/string/table/tostring globals).
-- Use pure numeric `for i = 1, #t` loops and literal tables only!
keys_placeholder = {
    {
        description = L("请先启用模组并应用", "Enable & Apply Mod First"),
        hover = L("请先勾选启用本模组并点击「应用」，之后即可在配置页或「设置 -> 控制」底部直接点击录制任意按键",
                  "Enable this mod and click Apply first, then click any hotkey here or in Settings -> Controls to record any key or mouse button"),
        data = "KEY_DISABLED",
    },
}

local keyboard_rows = {
    { "F1", "F2", "F3", "F4", "F5", "F6", "F7", "F8", "F9", "F10", "F11", "F12", "Print", "ScrolLock", "Pause" },
    { "1", "2", "3", "4", "5", "6", "7", "8", "9", "0" },
    { "A", "B", "C", "D", "E", "F", "G", "H", "I", "J", "K", "L", "M" },
    { "N", "O", "P", "Q", "R", "S", "T", "U", "V", "W", "X", "Y", "Z" },
    { "Tab", "CapsLock", "LShift", "LCtrl", "LAlt", "Space", "RAlt", "RCtrl", "RShift", "Enter", "Backspace" },
    { "BackQuote", "Minus", "Equals", "LeftBracket", "RightBracket", "Backslash", "Semicolon", "Quote", "Period", "Slash" },
    { "Up", "Down", "Left", "Right", "Insert", "Delete", "Home", "End", "PageUp", "PageDown" },
}
local numpad_keys = { "0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "Period", "Divide", "Multiply", "Minus", "Plus" }
local mouse_keys = { "\238\132\130", "\238\132\131", "\238\132\132" } -- Middle, Mouse4, Mouse5
local key_disabled = { description = L("禁用", "Disabled"), data = "KEY_DISABLED" }

keys = { key_disabled }
for i = 1, #mouse_keys do
    keys[#keys + 1] = { description = mouse_keys[i], data = mouse_keys[i] }
end
for i = 1, #keyboard_rows do
    local row = keyboard_rows[i]
    for j = 1, #row do
        local k = row[j]
        keys[#keys + 1] = { description = k, data = "KEY_" .. k:upper() }
    end
end
for i = 1, #numpad_keys do
    local k = numpad_keys[i]
    keys[#keys + 1] = { description = L("小键盘 ", "Numpad ") .. k, data = "KEY_KP_" .. k:upper() }
end

configuration_options = {
    {
        name = "target_fps",
        label = L("默认目标帧率", "Default Target FPS"),
        hover = L("需配合 bin64/dinput8.dll 突破官方 60 帧上限；进游戏后也可直接在 ESC -> 设置 -> 画面 -> 刷新率 随时调整",
                  "Requires bin64/dinput8.dll to unlock >60 FPS; can also be adjusted live in ESC -> Settings -> Graphics -> Refresh Rate"),
        options = {
            { description = L("智能匹配显示器 (推荐)", "Auto Match Display Hz (Recommended)"), data = -1 },
            { description = L("60 FPS (原版)", "60 FPS (Vanilla)"), data = 60 },
            { description = "120 FPS", data = 120 },
            { description = "144 FPS", data = 144 },
            { description = "165 FPS", data = 165 },
            { description = "240 FPS", data = 240 },
            { description = "360 FPS", data = 360 },
            { description = L("无限制", "Unlimited"), data = 0 },
        },
        default = -1,
    },
    {
        name = "skeletal_tween",
        label = L("真 240 帧全场景补帧 (骨骼/影子/粒子/光源/镜头)", "True 240Hz Full-Scene Interpolation"),
        hover = L("需配合 bin64/dinput8.dll：对主世界/特效/UI 全部 2D 骨骼、接地影、关延迟补偿位移与跟拍镜头、动态光源及粒子执行 240Hz 连续插值，也可在画面设置或 c_hsmenu() 面板随时开关",
                  "Requires bin64/dinput8.dll: Co-phase 240Hz interpolation for skeletal anims, DynamicShadows, world positions, FollowText, dynamic lights, and particles"),
        options = {
            { description = L("启用 (推荐)", "Enabled (Recommended)"), data = true },
            { description = L("禁用 (原版 30Hz)", "Disabled (Vanilla 30Hz)"), data = false },
        },
        default = true,
    },
    {
        name = "low_latency_input",
        label = L("硬件 1 帧低延迟与 240Hz 急甩点击防漏", "D3D9Ex 1-Frame Reflex & 240Hz Click Rescue"),
        hover = L("启用 D3D9Ex 硬件 1 帧渲染队列上限 + 240Hz 急甩鼠标点击前即时刷新动作目标（消除 0~33ms 过时点击落空），100% 公共服安全兼容",
                  "Sets D3D9Ex max frame latency to 1 + refreshes hover action target at 240Hz before clicks & force-attacks (100% public-server safe)"),
        options = {
            { description = L("启用 (推荐)", "Enabled (Recommended)"), data = true },
            { description = L("禁用 (原版)", "Disabled (Vanilla)"), data = false },
        },
        default = true,
    },
    {
        name = "smooth_camera",
        label = L("高刷镜头阻尼修复", "High-Refresh Camera Damping Fix"),
        hover = L("将 FollowCamera 线性插值升级为 60Hz 等效精确指数阻尼，消除高刷手感偏移",
                  "Upgrades FollowCamera linear step to exact frame-rate-independent exponential damping"),
        options = {
            { description = L("启用 (推荐)", "Enabled (Recommended)"), data = true },
            { description = L("禁用 (原版)", "Disabled (Vanilla)"), data = false },
        },
        default = true,
    },
    {
        name = "walk_damping",
        label = L("[手感] 关预测防卡顿 & 走路阻尼", "[Feel] Lag-Comp-OFF Smooth & Walk Damping"),
        hover = L("需新版 dinput8.dll：关掉行为预测走路不再一卡一卡，起步/急停/转向更有丝滑阻尼感且不穿墙（局内也可用 c_hsopt('walkdamp', 0~1.5) 实时微调）",
                  "Requires updated dinput8.dll: Eliminates Lag-Comp-OFF walk stutter and adds silky start/stop/turn damping without wall clipping (live tune via c_hsopt('walkdamp', 0..1.5))"),
        options = {
            { description = L("关闭 (纯原版无阻尼)", "Off (Raw Vanilla)"), data = 0 },
            { description = L("轻盈灵敏 (0.75×)", "Crisp Snappy (0.75x)"), data = 0.75 },
            { description = L("丝滑阻尼 (1.0× 推荐)", "Silky Damping (1.0x Recommended)"), data = 1.0 },
            { description = L("柔和厚重 (1.35×)", "Soft Weight (1.35x)"), data = 1.35 },
        },
        default = 1.0,
    },
    {
        name = "camera_damping",
        label = L("[手感] 镜头柔和云台阻尼 (跟随/Q·E/缩放)", "[Feel] Smooth Camera Gimbal Damping"),
        hover = L("让镜头跟随、按 Q/E 旋转视角和鼠标滚轮缩放都更有柔和顺滑的阻尼手感，不会晃过头（局内也可用 c_hsopt('camdamp', 0~1.5) 实时微调）",
                  "Smoothly damps camera follow, Q/E rotation, and mouse-wheel zoom with zero overshoot (live tune via c_hsopt('camdamp', 0..1.5))"),
        options = {
            { description = L("关闭 (原版跟随)", "Off (Vanilla Follow)"), data = 0 },
            { description = L("灵敏云台 (0.75×)", "Snappy Gimbal (0.75x)"), data = 0.75 },
            { description = L("丝滑云台阻尼 (1.0× 推荐)", "Silky Gimbal (1.0x Recommended)"), data = 1.0 },
            { description = L("柔和电影云台 (1.35×)", "Soft Cinema Gimbal (1.35x)"), data = 1.35 },
        },
        default = 1.0,
    },
    {
        name = "smooth_ui_240hz",
        label = L("高刷列表/地图/放置圈修复", "High-Refresh UI/Scroll/Placer Fix"),
        hover = L("修复高刷下制作栏/聊天滚轮 4 倍过快、小地图缩放 4 倍过快、以及灭火器/避雷针等放置圈闪烁 Bug",
                  "Fixes 4x overly fast scrolling, minimap zoom speed, and placer circle flicker at 240Hz"),
        options = {
            { description = L("启用 (推荐)", "Enabled (Recommended)"), data = true },
            { description = L("禁用 (原版)", "Disabled (Vanilla)"), data = false },
        },
        default = true,
    },
    {
        name = "reduce_240hz_churn",
        label = L("高刷零冗余 CPU/GC 减负", "240Hz Zero-Churn CPU/GC Guard"),
        hover = L("消除树冠 DistanceFade 每秒数千次临时表分配与静止帧冗余鼠标拾取(0延迟)，100% 兼容 ShowMe / Insight",
                  "Eliminates canopy DistanceFade table churn and redundant stationary mouse hover picks at 240Hz (100% ShowMe/Insight compatible)"),
        options = {
            { description = L("启用 (推荐)", "Enabled (Recommended)"), data = true },
            { description = L("禁用", "Disabled"), data = false },
        },
        default = true,
    },
    {
        name = "keep_shard_assets",
        label = L("上下洞穴免重加载加速", "Cave Shard Asset Retention"),
        hover = L("跨 SimReset 保活已加载的地面/洞穴地形与角色资产，联机往返地面与洞穴跳过重复解压与重载（需 >=8GB 内存，退回主菜单自动释放）",
                  "Retains loaded world/character textures across shard hops so Forest<->Caves skips redundant reloads (requires >=8GB RAM; freed on main menu)"),
        options = {
            { description = L("启用 (推荐)", "Enabled (Recommended)"), data = true },
            { description = L("禁用", "Disabled"), data = false },
        },
        default = true,
    },
    {
        name = "fast_mod_scan",
        label = L("未启用模组缓存免重扫", "Fast Disabled-Mod Index Cache"),
        hover = L("切界面时直接复用内存中已解析的未启用模组信息，跳过重复读盘，仍保留全部模组可见可开关",
                  "Caches metadata of disabled mods in memory across screen switches instead of re-reading modinfo files from disk"),
        options = {
            { description = L("启用 (推荐)", "Enabled (Recommended)"), data = true },
            { description = L("禁用", "Disabled"), data = false },
        },
        default = true,
    },
    {
        name = "skip_top_mods_query",
        label = L("跳过热门模组榜请求", "Skip Top-Mods Network Wait"),
        hover = L("打开模组/建房界面时不再向 Steam 拉取热门模组推荐列表，省去 3~13 秒网络等待",
                  "Skips Steam Featured/Top Mods Workshop query when opening Mods/Host screen (saves 3-13s menu stall)"),
        options = {
            { description = L("启用 (推荐)", "Enabled (Recommended)"), data = true },
            { description = L("禁用", "Disabled"), data = false },
        },
        default = true,
    },
    {
        name = "skip_motd_delay",
        label = L("跳过公告网络等待", "Skip MOTD Poster Wait"),
        hover = L("主界面直接从本地缓存完成 MOTD 加载，不再白等远程海报请求（不影响联机登录）",
                  "Loads MOTD directly from local cache on title screen instead of stalling on remote banner fetches"),
        options = {
            { description = L("启用 (推荐)", "Enabled (Recommended)"), data = true },
            { description = L("禁用", "Disabled"), data = false },
        },
        default = true,
    },
    {
        name = "show_fps_hud",
        label = L("实时帧率 HUD", "Real-Time FPS HUD"),
        hover = L("在屏幕右上角显示实时性能与联机信息，也可在 ESC -> 设置 -> 画面 随时开关与切换模式",
                  "Displays compact top-right performance and network telemetry; toggleable in ESC -> Settings -> Graphics"),
        options = {
            { description = L("显示", "Show"), data = true },
            { description = L("隐藏", "Hide"), data = false },
        },
        default = true,
    },
    {
        name = "hud_mode",
        label = L("右上角 HUD 显示模式", "Top-Right HUD Mode"),
        hover = L("简洁模式(默认)：仅显示帧率与联机延迟/丢包，一目了然；详细模式：显示帧率、1% Low 最低帧、单帧耗时、渲染后端与网络延迟/丢包（局内可用热键、侧栏面板或 c_hshud() 随时切换）",
                  "Compact (Default): shows FPS + Ping/Loss cleanly at a glance. Detailed: adds 1% Low FPS, P99 frame time, backend badges, and Ping/Loss (switch live via hotkey, sidebar, or c_hshud())"),
        options = {
            { description = L("简洁模式 (默认)", "Compact (Default)"), data = "simple" },
            { description = L("详细模式", "Detailed"), data = "detail" },
        },
        default = "simple",
    },
    {
        name = "show_1pct_low",
        label = L("HUD 详细模式包含 1% Low", "Include 1% Low / P99 in Detailed HUD"),
        hover = L("需配合 bin64/dinput8.dll v2.4.0+：开启 HUD 详细模式时，一并展示 C++ 底层实测的 1% Low 最低帧与单帧耗时 (ms)",
                  "Requires bin64/dinput8.dll v2.4.0+: includes native C++ 1% Low FPS and P99 frame time when Detailed HUD mode is active"),
        options = {
            { description = L("显示 (推荐)", "Show (Recommended)"), data = true },
            { description = L("仅显示平均帧率", "Average FPS Only"), data = false },
        },
        default = true,
    },
    {
        name = "panel_scale",
        label = L("纯净性能面板大小", "Pure Performance Panel Size"),
        hover = L("自定义局内右侧性能面板的显示缩放倍率（已自动适配 1080p/2K/4K 分辨率，也可在面板内点击 -/+ 实时微调并自动保存）",
                  "Custom scale for the in-game Pure Performance sidebar panel (auto-scales for 1080p/2K/4K; also adjustable live via -/+ inside the panel)"),
        options = {
            { description = "80%", data = 0.80 },
            { description = "90%", data = 0.90 },
            { description = L("100% (默认)", "100% (Default)"), data = 1.00 },
            { description = "110%", data = 1.10 },
            { description = "120%", data = 1.20 },
            { description = "135%", data = 1.35 },
            { description = "150%", data = 1.50 },
        },
        default = 1.00,
    },
    {
        name = "auto_60hz_sim",
        label = L("[双端高刷] 自动协商 60Hz 逻辑刻", "[Synced] Auto-Negotiate 60Hz SimTick"),
        hover = L("纯被动安全开关：连接官方/公共服时 100% 保持原版 30Hz 零改动；仅在连接开启 60Hz 的 HyperCore 服务端时自动切换双端 60Hz",
                  "100% passive safety switch: stays strictly vanilla 30Hz on official/public servers; switches to 60Hz only when connected to a 60Hz HyperCore server"),
        options = {
            { description = L("自动协商 (推荐)", "Auto-Negotiate (Recommended)"), data = true },
            { description = L("始终锁定 30Hz 原版", "Force 30Hz Vanilla"), data = false },
        },
        default = true,
    },
    {
        name = "local_host_60hz",
        label = L("[真60Hz] 单人无洞穴本地档自动 60Hz", "[True 60Hz] Local No-Caves Host 60Hz"),
        hover = L("只对自己开的单人无洞穴本地档生效（去联机公共服或带洞穴房间 100% 保持原版 30Hz 不受影响），操作走位更跟手；局内可用 c_hs60() 随时切换对比",
                  "Applies strictly to local in-process No-Caves hosts (public servers & caves worlds stay 100% stock 30Hz). Toggle live anytime with c_hs60()"),
        options = {
            { description = L("关闭 (保持原版 30Hz)", "Off (Stay 30Hz Vanilla)"), data = "off" },
            { description = L("单人无洞穴档自动 60Hz (推荐)", "Solo Local Host Auto 60Hz (Recommended)"), data = "solo" },
            { description = L("本地无洞穴房主全员 60Hz (含广播)", "Local Host + Broadcast 60Hz to Group"), data = "host" },
        },
        default = "solo",
    },
    {
        name = "hotkey_cycle",
        label = L("循环切换帧率热键", "Cycle Target FPS Hotkey"),
        hover = L("点击后按任意键盘按键或鼠标中键/侧键即可自由绑定（也可在 ESC -> 设置 -> 控制 底部实时改绑，默认禁用零冲突）",
                  "Click to bind any key or mouse button (also rebindable in ESC -> Settings -> Controls; disabled by default)"),
        options = keys_placeholder,
        default = "KEY_DISABLED",
    },
    {
        name = "hotkey_skeletal",
        label = L("开关 240 帧骨骼补帧热键", "Toggle 240Hz Interpolation Hotkey"),
        hover = L("点击后按任意键盘按键或鼠标中键/侧键即可自由绑定（局内一键 A/B 盲测对比，默认禁用零冲突）",
                  "Click to bind any key or mouse button for instant in-game 240Hz vs 30Hz A/B comparison (disabled by default)"),
        options = keys_placeholder,
        default = "KEY_DISABLED",
    },
    {
        name = "hotkey_hud",
        label = L("切换帧率 HUD 热键", "Cycle FPS HUD Mode Hotkey"),
        hover = L("点击后按任意键盘按键或鼠标中键/侧键即可自由绑定（局内按键循环切换：简洁 -> 详细 -> 隐藏，默认禁用零冲突）",
                  "Click to bind any key or mouse button to cycle top-right HUD in-game: Compact -> Detailed -> Hidden (disabled by default)"),
        options = keys_placeholder,
        default = "KEY_DISABLED",
    },
    {
        name = "hotkey_panel",
        label = L("开关纯净性能面板热键", "Toggle Pure Performance Panel Hotkey"),
        hover = L("点击后按任意键盘按键或鼠标中键/侧键即可自由绑定（局内不暂停呼出右侧纯净性能面板：240Hz 补帧/低延迟/硬件档位/卡顿模组采样；亦可控制台输入 c_hsmenu()，默认禁用）",
                  "Click to bind any key or mouse button to toggle the Pure Performance sidebar (240Hz interpolation, low latency, tier, mod lag profiler; or run c_hsmenu(); disabled by default)"),
        options = keys_placeholder,
        default = "KEY_DISABLED",
    },
}
