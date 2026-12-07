local lang = "en"
if locale == "zh" or locale == "zhr" or locale == "zht" then
    lang = "zh"
elseif locale == "ja" or locale == "jp" then
    lang = "ja"
elseif locale == "ko" or locale == "kr" then
    lang = "ko"
end
local function L(zh, en, ja, ko)
    if lang == "zh" then return zh end
    if lang == "ja" then return ja or en end
    if lang == "ko" then return ko or en end
    return en
end

name = L(
    "HyperSmooth Pro · 饥荒超帧与光影专业版",
    "HyperSmooth Pro — 240FPS & Lighting Edition",
    "HyperSmooth Pro · 240FPS＆ライティングPro版",
    "HyperSmooth Pro · 240FPS & 라이팅 프로 에디션"
)

description = L([[
纯客户端 240 帧高刷顺滑体验 + 可选 8 套手绘光影预设与真实光照（开箱默认 100% 原版画质，零视觉负担；点击右上角「[画质工坊]」按钮或控制台输入 c_hsmenu() 即可随时一键开启与微调）。

【v3.0.0 专业版核心亮点】
1. 极速丝滑走位：关行为预测零卡顿微预测与角色走位阻尼，走 A、拉扯、起步与转向行云流水。
2. 电影级云台镜头：二阶临界阻尼云台跟随 + Q/E 丝滑转向与缩放惯性，同步修复传送/跳虫洞镜头瞬移与拖影。
3. 全后端解锁高刷 & 背包掉帧修复：全渲染后端解除垂直同步 60 帧上限，同步修复悬停背包掉帧，大基地与日常跑图更稳。
4. 8 套手绘画质预设：一键切换多种原创手绘光影风格，也可按需逐项开关画质增强，随时一键恢复 100% 原版。
5. 真实光影与倒影：2048px 柔和多光源投影 + 沿岸实景平面水面倒影 + GI 2.0 真实墙体遮挡火光，夜晚建家氛围拉满。
6. 黑曜暖铜工坊面板 & 四语自动适配：全新黑曜暖铜质感局内侧栏，自动识别中 / 英 / 日 / 韩四语并支持局内热切。

【配套 Pro 版 DLL 安装说明】
完整体验 240 帧突破与原生光影需安装专业版配套 bin64/dinput8.dll：
- GitHub Releases：github.com/wangxu1428/DST-HyperSmooth-240FPS（studio-edition 分支 / 版本快照/DST_HyperSmooth_Pro_v3.0.0.zip）
- 交流群获取：QQ 群 978808336

【重要提醒 · 切勿混用】
- 请勿与「标准纯净版 (workshop-3843218492)」同时启用，二选一即可。
- 请勿将专业版与标准纯净版的 dinput8.dll 混用，切换版本时请同步替换对应版本的 bin64/dinput8.dll。
]], [[
Pure client-side 240FPS high-refresh smooth motion + optional 8 hand-painted visual presets & real lighting (100% untouched vanilla visuals out of the box — click top-right [Studio] or run c_hsmenu() anytime for 1-click toggles and live tuning).

[v3.0.0 Pro Highlights]
1. Silky Walk & Lag-Comp-OFF Zero-Stutter: 0ms wall-safe micro-lead and responsive walk damping for smooth kiting, starts, stops, and turns.
2. 2nd-Order Camera Gimbal & Teleport Fix: Critically-damped camera follow, Q/E rotation, and zoom inertia, plus instant teleport/wormhole camera snap fix.
3. Full-Backend VSync Unlock & Backpack Hover Fix: Removes the 60 FPS VSync cap across all rendering backends and fixes backpack hover FPS drops.
4. 8 Hand-Painted Visual Presets: Switch curated original looks in 1 click or toggle individual visual effects, with instant 1-click return to 100% vanilla.
5. Real Lighting & Reflections: 2048px soft multi-light shadows, coastal planar water reflections, and GI 2.0 wall-blocked firelight.
6. Obsidian & Warm Brass Panel + 4-Language UI: Redesigned live studio sidebar with automatic ZH / EN / JA / KO language detection and hot-switching.

[Companion Pro DLL Installation]
To unlock >60 FPS and native lighting/shadow pipelines, install the Pro edition bin64/dinput8.dll:
- GitHub Releases: github.com/wangxu1428/DST-HyperSmooth-240FPS (studio-edition branch / 版本快照/DST_HyperSmooth_Pro_v3.0.0.zip)
- Community QQ Group: 978808336

[Important Compatibility Warning]
- Do NOT enable alongside Standard Pure Edition (workshop-3843218492). Choose one edition only.
- Do NOT mix Pro Edition with Pure Edition's dinput8.dll; always match the mod and bin64/dinput8.dll from the same edition.
]], [[
純クライアント側の 240FPS 高リフレッシュ滑らか動作に加え、8 種類の手描きビジュアルプリセットとリアルライティングを搭載（初期状態は 100% バニラ画質で負荷ゼロ。右上の「[画質工房]」またはコンソールで c_hsmenu() を実行するだけですぐにワンクリック切替・調整できます）。

【v3.0.0 Pro 版の主な特長】
1. 滑らかな移動＆ラグ補正オフ時のカクつき解消：遅延予測オフでも引っかかりのない微予測と歩行ダンピングで、引き撃ちや切り返しが快適。
2. 2 次臨界減衰ジンバルカメラ：追従・Q/E 回転・ズーム慣性を滑らかにし、ワープやワームホール移動時のカメラ瞬時スナップも修正。
3. 全バックエンド VSync 解除＆バックパックホバー FPS 修正：全描画バックエンドで 60FPS 上限を解放し、バックパック上のカーソルホバー時のフレーム低下を解消。
4. 8 種類の手描き画質プリセット：オリジナル調色スタイルをワンクリック切替。個別エフェクトのオン／オフや 100% バニラ復帰も即座に可能。
5. リアルな影と水面反射：2048px ソフトマルチ光源シャドウ、沿岸の平面水面反射、壁で遮蔽される GI 2.0 焚き火グローバルイルミネーションを搭載。
6. 黒曜石＆ウォームブラス調パネル＋4 言語自動対応：洗練されたゲーム内サイドバーを備え、中・英・日・韓の 4 言語を自動認識＆即時切替。

【Pro 版専用 DLL の導入方法】
60FPS 超の解放とネイティブ光影機能を利用するには、Pro 版の bin64/dinput8.dll を配置してください：
- GitHub Releases：github.com/wangxu1428/DST-HyperSmooth-240FPS（studio-edition ブランチ / 版本快照/DST_HyperSmooth_Pro_v3.0.0.zip）
- コミュニティ QQ グループ：978808336

【重要・混用厳禁】
- 標準ピュア版（workshop-3843218492）と同時に有効化しないでください（どちらか一方のみ有効）。
- 標準ピュア版の dinput8.dll と Pro 版を混用しないでください。必ず同じエディションの bin64/dinput8.dll を使用してください。
]], [[
순수 클라이언트 240FPS 고주사율 부드러운 모션 + 선택형 손그림 비주얼 프리셋 8종 및 리얼 라이팅(기본값은 100% 바닐라 화질로 부담 제로 — 우측 상단 「[화질공방]」 버튼 또는 콘솔 c_hsmenu()로 언제든 원클릭 전환 및 실시간 미세 조정).

【v3.0.0 프로 에디션 핵심 기능】
1. 매끄러운 이동 & 지연 보정 OFF 끊김 해소: 지연 보정 해제 상태에서도 걸림 없는 미세 예측과 이동 댐핑으로 카이팅과 방향 전환이 부드럽습니다.
2. 2차 짐벌 카메라 댐핑: 부드러운 추적·Q/E 회전·줌 관성을 적용하고, 순간이동/웜홀 이동 시 카메라 즉시 스냅 오류를 수정했습니다.
3. 전 백엔드 VSync 60FPS 제한 해제 & 가방 호버 드랍 수정: 모든 렌더링 백엔드에서 60FPS 상한을 풀고, 가방에 마우스를 올릴 때 프레임이 떨어지던 문제를 해결했습니다.
4. 손그림 화질 프리셋 8종: 오리지널 색감 프리셋을 원클릭으로 전환하거나 개별 효과만 선택 활성화할 수 있으며, 언제든 100% 바닐라로 복원됩니다.
5. 리얼 라이팅 & 수면 반사: 2048px 소프트 다중 광원 그림자, 해안 평면 수면 반사, 벽에 가려지는 GI 2.0 모닥불 간접광을 지원합니다.
6. 옵시디언 & 웜 브라스 패널 + 4개국어 자동 UI: 고급스러운 인게임 사이드바와 중/영/일/한 4개국어 자동 감지 및 실시간 전환을 제공합니다.

【프로 전용 DLL 설치 안내】
60FPS 초과 해제 및 네이티브 광원/그림자 기능을 사용하려면 프로 에디션 전용 bin64/dinput8.dll 을 설치하세요:
- GitHub Releases: github.com/wangxu1428/DST-HyperSmooth-240FPS (studio-edition 브랜치 / 版本快照/DST_HyperSmooth_Pro_v3.0.0.zip)
- 커뮤니티 QQ 그룹: 978808336

【중요 주의사항 · 혼용 금지】
- 스탠다드 퓨어 에디션(workshop-3843218492)과 절대 동시에 활성화하지 마세요(둘 중 하나만 사용).
- 퓨어 에디션용 dinput8.dll 과 프로 에디션을 섞어 쓰지 마세요. 에디션 변경 시 반드시 해당 버전의 bin64/dinput8.dll 로 함께 교체해야 합니다.
]])

author = "Hakimi Tech Lab"
version = "3.0.0"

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
        description = L(
            "请先启用模组并应用",
            "Enable & Apply Mod First",
            "先にMODを有効化して適用",
            "먼저 모드를 활성화하고 적용하세요"
        ),
        hover = L(
            "请先勾选启用本模组并点击「应用」，之后即可在配置页或「设置 -> 控制」底部直接点击录制任意按键",
            "Enable this mod and click Apply first, then click any hotkey here or in Settings -> Controls to record any key or mouse button",
            "まず本MODを有効にして「適用」を押すと、ここまたは「設定 -> 操作」下部からクリックで任意のキーやマウスボタンを割り当てられます",
            "먼저 이 모드를 활성화하고 「적용」을 누른 뒤, 여기 또는 「설정 -> 조작」 하단에서 클릭해 원하는 키나 마우스 버튼을 바인딩할 수 있습니다"
        ),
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
local key_disabled = { description = L("禁用", "Disabled", "無効", "비활성화"), data = "KEY_DISABLED" }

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
    keys[#keys + 1] = { description = L("小键盘 ", "Numpad ", "テンキー ", "숫자패드 ") .. k, data = "KEY_KP_" .. k:upper() }
end

configuration_options = {
    {
        name = "target_fps",
        label = L("默认目标帧率", "Default Target FPS", "デフォルト目標FPS", "기본 목표 FPS"),
        hover = L(
            "需配合 bin64/dinput8.dll 突破官方 60 帧上限；进游戏后也可直接在 ESC -> 设置 -> 画面 -> 刷新率 随时调整",
            "Requires bin64/dinput8.dll to unlock >60 FPS; can also be adjusted live in ESC -> Settings -> Graphics -> Refresh Rate",
            "60FPS上限を解放するには bin64/dinput8.dll が必要です。ゲーム内でも ESC -> 設定 -> グラフィック -> リフレッシュレート から随時変更できます",
            "공식 60FPS 상한 해제를 위해 bin64/dinput8.dll 이 필요합니다. 인게임 ESC -> 설정 -> 그래픽 -> 주사율에서도 언제든 변경 가능합니다"
        ),
        options = {
            { description = L("智能匹配显示器 (推荐)", "Auto Match Display Hz (Recommended)", "モニター周波数に自動調整 (推奨)", "모니터 주사율 자동 맞춤 (권장)"), data = -1 },
            { description = L("60 FPS (原版)", "60 FPS (Vanilla)", "60 FPS (バニラ)", "60 FPS (바닐라)"), data = 60 },
            { description = "120 FPS", data = 120 },
            { description = "144 FPS", data = 144 },
            { description = "165 FPS", data = 165 },
            { description = "240 FPS", data = 240 },
            { description = "360 FPS", data = 360 },
            { description = L("无限制", "Unlimited", "無制限", "무제한"), data = 0 },
        },
        default = -1,
    },
    {
        name = "visual_preset",
        label = L("[画质增强] 总方案 (默认原版纯净)", "[Visual] Overall Preset (Vanilla Default)", "[画質強化] プリセット (初期値バニラ)", "[화질 강화] 전체 프리셋 (기본 바닐라)"),
        hover = L(
            "玩家优先原则：默认完全原版纯净，不增加任何视觉负担、不强迫开启后处理；可选择快捷档位，或直接保持原版并在下方逐项独立开关。关闭后完整恢复原版表现",
            "Player-First: 100% vanilla pure by default with zero forced post-processing. Choose a preset or keep Vanilla and toggle individual effects below",
            "プレイヤー優先設計：初期状態は 100% バニラ画質でポストプロセス強制なし。プリセットを選ぶか、バニラのまま下の個別項目を自由にオン／オフできます",
            "플레이어 우선 원칙: 기본값은 100% 바닐라 화질로 후처리를 강제하지 않습니다. 프리셋을 선택하거나 바닐라 상태에서 아래 항목을 개별적으로 켜고 끌 수 있습니다"
        ),
        options = {
            { description = L("原版纯净 (默认)", "Vanilla Pure (Default)", "バニラ純正 (デフォルト)", "바닐라 순정 (기본값)"), data = 0 },
            { description = L("护眼高清 (关泛光全效)", "Eye-Care HD (Works w/ Bloom Off)", "目に優しいHD (ブルームOFF対応)", "눈 보호 HD (블룸 OFF 완벽 지원)"), data = 1 },
            { description = L("官方手绘重制 (明亮透彻 · 推荐)", "Official Hand-Painted Remaster Pro (Recommended)", "公式手描きリマスターPro (明瞭・推奨)", "공식 손그림 리마스터 프로 (선명 · 권장)"), data = 2 },
            { description = L("自定义 (按下方独立开关)", "Custom (Use Toggles Below)", "カスタム (下の個別設定を使用)", "사용자 지정 (아래 개별 스위치 사용)"), data = 3 },
        },
        default = 0,
    },
    {
        name = "visual_af16",
        label = L("[画质分项] 16× 各向异性过滤", "[Visual] 16x Anisotropic Filtering", "[画質項目] 16× 異方性フィルタリング", "[화질 항목] 16× 이방성 필터링"),
        hover = L(
            "独立开关（需 bin64/dinput8.dll）：仅消除斜视角地皮/建筑发糊与闪烁，零偏色零后处理负担（默认关闭）",
            "Requires bin64/dinput8.dll: Sharpens oblique turf/structures with zero tint or post-process overhead (Default OFF)",
            "個別スイッチ（bin64/dinput8.dll 必須）：斜め視点の地面・建造物のにじみやちらつきを除去。色変化・後処理負荷ゼロ（初期OFF）",
            "개별 스위치(bin64/dinput8.dll 필요): 비스듬한 시야의 바닥/건물 흐림과 깜빡임만 제거하며 색 변화·후처리 부담이 없습니다(기본 OFF)"
        ),
        options = {
            { description = L("关闭 (原版默认)", "Off (Vanilla Default)", "オフ (バニラ初期値)", "끄기 (바닐라 기본값)"), data = false },
            { description = L("启用 16× AF", "Enable 16x AF", "16× AF を有効化", "16× AF 활성화"), data = true },
        },
        default = false,
    },
    {
        name = "visual_full_lightmap",
        label = L("[画质分项] 全分辨率 1.0× 光照图", "[Visual] Full-Resolution 1.0x LightMap", "[画質項目] フル解像度 1.0× ライトマップ", "[화질 항목] 풀 해상도 1.0× 라이트맵"),
        hover = L(
            "独立开关（需 bin64/dinput8.dll）：支持局内 0ms 无重载热切 0.5× <-> 1.0× 光照图并启用篝火/火把 8-bit 抖动防色带，消除黄昏/夜火锯齿与同心环（默认关闭）",
            "Requires bin64/dinput8.dll: 0ms live toggle between 0.5x and 1.0x LightMap resolution + 8-bit firelight dithering to eliminate banding (Default OFF)",
            "個別スイッチ（bin64/dinput8.dll 必須）：ゲーム内で 0.5× <-> 1.0× ライトマップを 0ms 即時切替し、焚き火の 8-bit ディザリングでバンディングと輪郭ジャギーを解消（初期OFF）",
            "개별 스위치(bin64/dinput8.dll 필요): 인게임 0ms 무재로딩 0.5× <-> 1.0× 라이트맵 전환 및 모닥불/횃불 8-bit 디더링으로 계단 현상과 색띠를 제거합니다(기본 OFF)"
        ),
        options = {
            { description = L("关闭 (原版默认)", "Off (Vanilla Default)", "オフ (バニラ初期値)", "끄기 (바닐라 기본값)"), data = false },
            { description = L("启用 1.0× 光照", "Enable 1.0x LightMap", "1.0× ライトマップを有効化", "1.0× 라이트맵 활성화"), data = true },
        },
        default = false,
    },
    {
        name = "visual_cas",
        label = L("[画质分项] BCAS 双边锐化与墨线修复", "[Visual] BCAS Bilateral Sharpen & Ink Restore", "[画質項目] BCAS バイラテラル鮮鋭化＆墨線修復", "[화질 항목] BCAS 양방향 샤프닝 & 먹선 복원"),
        hover = L(
            "独立开关：单 Pass YCoCg 色亮分离双边锐化 + 反卷积墨线收敛 + AURA 零白边保护 + TPDF 暗夜防色带（关泛光全效，支持侧栏实时调强度，默认关闭）",
            "Single-pass YCoCg bilateral sharpening + asymmetric ink deconvolution + AURA anti-ringing + TPDF de-banding; works with Bloom OFF (Default OFF)",
            "個別スイッチ：単一パス YCoCg バイラテラル鮮鋭化＋墨線デコンボリューション＋白フチ防止 AURA＋暗部 TPDF バンディング軽減（ブルームOFF対応・初期OFF）",
            "개별 스위치: 단일 패스 YCoCg 양방향 샤프닝 + 먹선 복원 + 흰 테두리 방지 AURA + 야간 TPDF 색띠 제거(블룸 OFF 지원 · 사이드바 실시간 조절 · 기본 OFF)"
        ),
        options = {
            { description = L("关闭 (原版默认)", "Off (Vanilla Default)", "オフ (バニラ初期値)", "끄기 (바닐라 기본값)"), data = false },
            { description = L("启用", "Enabled", "有効", "활성화"), data = true },
        },
        default = false,
    },
    {
        name = "visual_contact_ao",
        label = L("[画质分项] 实体温和接地阴影与防爆白", "[Visual] Soft Contact Shadow & Highlight Guard", "[画質項目] マイルド接地影＆白飛び防止", "[화질 항목] 부드러운 접지 그림자 & 하이라이트 보호"),
        hover = L(
            "独立开关（需 bin64/dinput8.dll）：类似原版树荫理念，仅在树干/双脚贴地处增加温和落地阴影并压制白面过曝，零轮廓白光（默认关闭）",
            "Requires bin64/dinput8.dll: Subtle grounding shadow around feet/trunks + highlight clip protection with zero bright halos (Default OFF)",
            "個別スイッチ（bin64/dinput8.dll 必須）：足元や幹の接地部に自然なソフト影を添え、白飛びを抑制。輪郭の白ハローなし（初期OFF）",
            "개별 스위치(bin64/dinput8.dll 필요): 발밑과 나무 기둥 접지부에 은은한 그림자를 더하고 과노출 백화를 억제하며 윤곽 흰 번짐이 없습니다(기본 OFF)"
        ),
        options = {
            { description = L("关闭 (原版默认)", "Off (Vanilla Default)", "オフ (バニラ初期値)", "끄기 (바닐라 기본값)"), data = false },
            { description = L("启用", "Enabled", "有効", "활성화"), data = true },
        },
        default = false,
    },
    {
        name = "visual_calm_env",
        label = L("[画质分项] 柔和近岸与雨天湿土微调", "[Visual] Calm Shorelines & Rain Soil", "[画質項目] 穏やかな沿岸＆雨天湿り地面", "[화질 항목] 부드러운 해안선 & 우천 습토 효과"),
        hover = L(
            "独立开关（需 bin64/dinput8.dll）：保留原版沉静水色与干爽草地，仅加极微弱近岸过渡与雨天哑光湿土感（默认关闭）",
            "Requires bin64/dinput8.dll: Gentle coastal transition and subtle matte damp soil during rain while keeping vanilla palette (Default OFF)",
            "個別スイッチ（bin64/dinput8.dll 必須）：バニラの色調を保ちつつ、控えめな水際グラデーションと雨天時のマットな湿り土表現を追加（初期OFF）",
            "개별 스위치(bin64/dinput8.dll 필요): 바닐라 색감을 유지하면서 은은한 해안 경계 전환과 비 올 때의 무광 젖은 흙 질감을 더합니다(기본 OFF)"
        ),
        options = {
            { description = L("关闭 (原版默认)", "Off (Vanilla Default)", "オフ (バニラ初期値)", "끄기 (바닐라 기본값)"), data = false },
            { description = L("启用", "Enabled", "有効", "활성화"), data = true },
        },
        default = false,
    },
    {
        name = "visual_soft_bloom",
        label = L("[画质分项] 护眼防过曝柔光 Bloom", "[Visual] Eye-Care Soft Bloom", "[画質項目] 目に優しいソフトブルーム", "[화질 항목] 눈 보호 소프트 블룸"),
        hover = L(
            "独立开关：仅在游戏画面设置手动开启「泛光」时替代原版刺眼泛光，强高光保护避免人物白脸过曝；关闭游戏泛光时零开销（默认关闭）",
            "Only active when in-game Bloom setting is enabled; replaces harsh vanilla bloom with highlight-safe glow (Default OFF)",
            "個別スイッチ：ゲームのグラフィック設定で「ブルーム」を有効にした時のみ、眩しい純正ブルームを白飛びしにくい柔光へ置換。ブルームOFF時は負荷ゼロ（初期OFF）",
            "개별 스위치: 게임 그래픽 설정에서 「블룸」을 켠 경우에만 눈부신 바닐라 블룸을 과노출 방지 부드러운 광채로 대체합니다. 블룸 OFF 시 부담 제로(기본 OFF)"
        ),
        options = {
            { description = L("关闭 (原版默认)", "Off (Vanilla Default)", "オフ (バニラ初期値)", "끄기 (바닐라 기본값)"), data = false },
            { description = L("启用", "Enabled", "有効", "활성화"), data = true },
        },
        default = false,
    },
    {
        name = "visual_storybook_tone",
        label = L("[画质分项] 电影绘本调色与 ACES 胶片", "[Visual] Cinematic Storybook Grading & ACES", "[画質項目] シネマ絵本調色＆ACESフィルム", "[화질 항목] 시네마 동화 색보정 & ACES 필름"),
        hover = L(
            "独立开关：单 Pass 集成暖阳色温、ACES 胶片高光保护、自然饱和与轻暗角，可在 c_hsmenu() 侧栏实时微调曝光/色温/饱和/胶片/官方滤镜（默认关闭）",
            "Single-pass warm white-balance, ACES filmic curve, highlight protection & subtle vignette; live-tunable in c_hsmenu() sidebar (Default OFF)",
            "個別スイッチ：暖色ホワイトバランス・ACES フィルムカーブ・自然な彩度・軽ビネットを単一パスで適用。c_hsmenu() パネルからリアルタイム微調整可能（初期OFF）",
            "개별 스위치: 따뜻한 색온도, ACES 필름 곡선, 자연 채도, 은은한 비네팅을 단일 패스로 적용하며 c_hsmenu() 사이드바에서 실시간 미세 조정 가능(기본 OFF)"
        ),
        options = {
            { description = L("关闭 (原版默认)", "Off (Vanilla Default)", "オフ (バニラ初期値)", "끄기 (바닐라 기본값)"), data = false },
            { description = L("启用", "Enabled", "有効", "활성화"), data = true },
        },
        default = false,
    },
    {
        name = "visual_mip_sharp",
        label = L("[画质分项] 原生纹理防虚化", "[Visual] Native Texture Mip-Bias Sharpness", "[画質項目] ネイティブテクスチャ鮮明化 (Mip-Bias)", "[화질 항목] 네이티브 텍스처 선명화 (Mip-Bias)"),
        hover = L(
            "独立开关（需 bin64/dinput8.dll）：仅对世界/地形/角色 Mipmap 贴图施加硬件原生 -0.45 偏移，拉远视角线条依然清晰，UI/字体零影响、零后处理零显存开销（默认关闭）",
            "Requires bin64/dinput8.dll: Applies hardware -0.45 Mip LOD bias ONLY to world textures; zero effect on UI/fonts and zero extra VRAM cost (Default OFF)",
            "個別スイッチ（bin64/dinput8.dll 必須）：ワールド・地形・キャラの Mipmap のみにハードウェア -0.45 LOD バイアスを適用。遠景もくっきり、UI/フォント影響ゼロ・追加VRAMゼロ（初期OFF）",
            "개별 스위치(bin64/dinput8.dll 필요): 월드/지형/캐릭터 밉맵 텍스처에만 하드웨어 -0.45 LOD 바이어스를 적용해 원거리 윤곽을 선명하게 유지하며 UI/폰트 영향과 추가 VRAM 소모가 없습니다(기본 OFF)"
        ),
        options = {
            { description = L("关闭 (原版默认)", "Off (Vanilla Default)", "オフ (バニラ初期値)", "끄기 (바닐라 기본값)"), data = false },
            { description = L("启用", "Enabled", "有効", "활성화"), data = true },
        },
        default = false,
    },
    {
        name = "visual_dark_clarity",
        label = L("[画质分项] 暗夜/洞穴护眼层次", "[Visual] Dusk/Cave/Night Dark Clarity", "[画質項目] 夕方・洞窟・夜間の暗部視認性", "[화질 항목] 황혼/동굴/야간 암부 시인성"),
        hover = L(
            "独立开关（需 bin64/dinput8.dll）：仅在洞穴/黄昏/夜晚极暗区域做保色暗部层次提亮并修复原版 ColourCube 31.0 偏移，战争迷雾纯黑不变、白天亮部 0% 改动，关泛光全效（默认关闭）",
            "Requires bin64/dinput8.dll: Hue-preserving shadow lift in dark caves/dusk/night + ColourCube 31.0 LUT fix; fog-of-war black and daytime untouched (Default OFF)",
            "個別スイッチ（bin64/dinput8.dll 必須）：洞窟・夕方・夜間の極暗部のみ色味を保って階調を持ち上げ、純正 ColourCube 31.0 LUT のズレを補正。未探索の黒や昼間は完全不変（初期OFF）",
            "개별 스위치(bin64/dinput8.dll 필요): 동굴/황혼/야간의 어두운 영역만 색감을 유지하며 계조를 살리고 바닐라 ColourCube 31.0 오프셋을 보정합니다. 전장의 안개와 낮 밝기는 0% 불변(기본 OFF)"
        ),
        options = {
            { description = L("关闭 (原版默认)", "Off (Vanilla Default)", "オフ (バニラ初期値)", "끄기 (바닐라 기본값)"), data = false },
            { description = L("启用", "Enabled", "有効", "활성화"), data = true },
        },
        default = false,
    },
    {
        name = "visual_clean_filter",
        label = L("[画质分项] 低理智保色去晃动与柔雪", "[Visual] Clean Sanity/Distortion & Soft Snow", "[画質項目] 低正気度歪み軽減＆ソフト積雪", "[화질 항목] 저정신력 왜곡 완화 & 부드러운 설원"),
        hover = L(
            "独立开关（纯 Lua 可逆）：屏蔽低理智偏暗偏灰与屏幕扭曲晃动，并将冬季地面刺眼积雪封顶柔化，关闭后即刻还原原版（默认关闭）",
            "Pure Lua reversible filter: removes low-sanity desaturation & screen wobble distortion, and caps harsh winter snow glare; disabling restores 100% vanilla (Default OFF)",
            "個別スイッチ（純Lua可逆）：低正気度時の彩度低下・画面歪み揺れを抑え、冬の眩しい雪面反射も柔らかく制限。オフにすると即座に純正へ復帰（初期OFF）",
            "개별 스위치(순수 Lua 가역): 낮은 정신력 시 화면 어두워짐·채도 저하·흔들림 왜곡을 제거하고 겨울 설원의 눈부심을 부드럽게 제한하며, 끄면 즉시 바닐라로 복구됩니다(기본 OFF)"
        ),
        options = {
            { description = L("关闭 (原版默认)", "Off (Vanilla Default)", "オフ (バニラ初期値)", "끄기 (바닐라 기본값)"), data = false },
            { description = L("启用", "Enabled", "有効", "활성화"), data = true },
        },
        default = false,
    },
    {
        name = "skeletal_tween",
        label = L("真 240 帧全场景补帧 (骨骼/影子/粒子/光源/镜头)", "True 240Hz Full-Scene Interpolation", "真240Hz全シーン補間 (骨格/影/粒子/光源/カメラ)", "리얼 240Hz 전 구간 보간 (뼈대/그림자/입자/광원/카메라)"),
        hover = L(
            "需配合 bin64/dinput8.dll：对主世界/特效/UI 全部 2D 骨骼、接地影、关延迟补偿位移与跟拍镜头、动态光源及粒子执行 240Hz 连续插值，也可在画面设置或 c_hsmenu() 面板随时开关",
            "Requires bin64/dinput8.dll: Co-phase 240Hz interpolation for skeletal anims, DynamicShadows, world positions, FollowText, dynamic lights, and particles",
            "bin64/dinput8.dll 必須：ワールド・エフェクト・UI の2D骨格アニメ、接地影、ラグ補正OFF時の位置・カメラ追従、動的ライトとパーティクルを 240Hz で連続補間します",
            "bin64/dinput8.dll 필요: 월드/이펙트/UI의 모든 2D 뼈대 애니메이션, 그림자, 지연 보정 OFF 위치 및 추적 카메라, 동적 광원, 파티클을 240Hz로 연속 보간합니다"
        ),
        options = {
            { description = L("启用 (推荐)", "Enabled (Recommended)", "有効 (推奨)", "활성화 (권장)"), data = true },
            { description = L("禁用 (原版 30Hz)", "Disabled (Vanilla 30Hz)", "無効 (バニラ 30Hz)", "비활성화 (바닐라 30Hz)"), data = false },
        },
        default = true,
    },
    {
        name = "low_latency_input",
        label = L("硬件 1 帧低延迟与 240Hz 急甩点击防漏", "D3D9Ex 1-Frame Reflex & 240Hz Click Rescue", "1フレーム低遅延＆240Hz高速クリック抜け防止", "하드웨어 1프레임 저지연 & 240Hz 빠른 클릭 보정"),
        hover = L(
            "启用 D3D9Ex 硬件 1 帧渲染队列上限 + 240Hz 急甩鼠标点击前即时刷新动作目标（消除 0~33ms 过时点击落空），100% 公共服安全兼容",
            "Sets D3D9Ex max frame latency to 1 + refreshes hover action target at 240Hz before clicks & force-attacks (100% public-server safe)",
            "D3D9Ex 描画キュー上限を 1 フレームに制限し、クリック・強制攻撃直前に 240Hz で対象を再判定して空振りを防止（公開サーバー100%安全）",
            "D3D9Ex 최대 프레임 큐를 1로 제한하고 클릭·강제 공격 직전 240Hz로 대상 호버를 즉시 갱신해 헛클릭을 방지합니다(공개 서버 100% 안전)"
        ),
        options = {
            { description = L("启用 (推荐)", "Enabled (Recommended)", "有効 (推奨)", "활성화 (권장)"), data = true },
            { description = L("禁用 (原版)", "Disabled (Vanilla)", "無効 (バニラ)", "비활성화 (바닐라)"), data = false },
        },
        default = true,
    },
    {
        name = "smooth_camera",
        label = L("高刷镜头阻尼修复", "High-Refresh Camera Damping Fix", "高リフレッシュカメラ減衰補正", "고주사율 카메라 댐핑 보정"),
        hover = L(
            "将 FollowCamera 线性插值升级为 60Hz 等效精确指数阻尼，消除高刷手感偏移",
            "Upgrades FollowCamera linear step to exact frame-rate-independent exponential damping",
            "FollowCamera の線形補間をフレームレート非依存の正確な指数減衰へアップグレードし、高リフレッシュ時の違和感を取り除きます",
            "FollowCamera의 선형 보간을 프레임률 독립적인 정밀 지수 댐핑으로 업그레이드해 고주사율 조작감 왜곡을 제거합니다"
        ),
        options = {
            { description = L("启用 (推荐)", "Enabled (Recommended)", "有効 (推奨)", "활성화 (권장)"), data = true },
            { description = L("禁用 (原版)", "Disabled (Vanilla)", "無効 (バニラ)", "비활성화 (바닐라)"), data = false },
        },
        default = true,
    },
    {
        name = "walk_damping",
        label = L("[手感] 关预测零卡顿微预测 & 角色走位阻尼", "[Feel] Lag-Comp-OFF Zero-Stutter & Walk Damping", "[操作感] ラグ補正OFF無カクつき微予測＆歩行ダンピング", "[조작감] 지연 보정 OFF 무끊김 미세 예측 & 이동 댐핑"),
        hover = L(
            "需 bin64/dinput8.dll：关闭行为预测时启用 0ms 撞墙安全微预测 + 二阶临界阻尼消除一卡一卡与输入粘滞；开启行为预测时提供丝滑起步/急停/转向阻尼且零过冲（局内可用 c_hsopt('walkdamp', 0~1.5) 实时微调）",
            "Requires bin64/dinput8.dll: Eliminates Lag-Comp-OFF walk stutter with 0ms wall-safe visual micro-lead + C1 critically-damped walk start/stop/turn feel (live tune via c_hsopt('walkdamp', 0..1.5))",
            "bin64/dinput8.dll 必須：ラグ補正OFF時の歩行カクつきを壁安全マイクロ予測＋2次臨界減衰で解消し、発進・停止・旋回をオーバーシュートなしで滑らかにします（c_hsopt('walkdamp', 0..1.5) で調整可）",
            "bin64/dinput8.dll 필요: 지연 보정 OFF 시 벽 충돌 안전 미세 예측과 2차 임계 댐핑으로 끊김을 제거하고 출발·정지·방향 전환을 오버슈트 없이 부드럽게 합니다(c_hsopt('walkdamp', 0..1.5) 실시간 조절)"
        ),
        options = {
            { description = L("关闭 (纯原版无阻尼)", "Off (Raw Vanilla)", "オフ (純正・減衰なし)", "끄기 (순정 무댐핑)"), data = 0 },
            { description = L("轻盈竞技 (0.75× 灵敏)", "Crisp Competitive (0.75x)", "軽快・競技向け (0.75×)", "경쾌한 경기용 (0.75× 민첩)"), data = 0.75 },
            { description = L("丝滑阻尼 (1.0× 推荐)", "Silky Damping (1.0x Recommended)", "滑らかダンピング (1.0× 推奨)", "부드러운 댐핑 (1.0× 권장)"), data = 1.0 },
            { description = L("电影质感 (1.35× 厚重)", "Cinematic Weight (1.35x)", "シネマ重量感 (1.35×)", "시네마틱 무게감 (1.35×)"), data = 1.35 },
        },
        default = 1.0,
    },
    {
        name = "camera_damping",
        label = L("[手感] 镜头二阶云台阻尼 (跟随/Q·E/缩放)", "[Feel] 2nd-Order Camera Gimbal Damping", "[操作感] 2次ジンバルカメラ減衰 (追従/Q・E/ズーム)", "[조작감] 2차 짐벌 카메라 댐핑 (추적/Q·E/줌)"),
        hover = L(
            "将原版一阶硬折线镜头升级为二阶临界阻尼云台弹簧，恢复平滑启停、Q/E 丝滑转向与滚轮阻尼惯性，严格零过冲（局内可用 c_hsopt('camdamp', 0~1.5) 实时微调）",
            "Upgrades 1st-order FollowCamera to exact 2nd-order critically-damped springs for velvety pan, Q/E rotation, and zoom inertia with zero overshoot (live tune via c_hsopt('camdamp', 0..1.5))",
            "純正の1次カメラ追従を厳密な2次臨界減衰ジンバルへ強化し、追従・Q/E回転・ズーム慣性をオーバーシュートなしで滑らかにします（c_hsopt('camdamp', 0..1.5) で調整可）",
            "바닐라 1차 추적 카메라를 정밀 2차 임계 댐핑 짐벌 스프링으로 업그레이드해 부드러운 추적·Q/E 회전·휠 줌 관성을 오버슈트 없이 제공합니다(c_hsopt('camdamp', 0..1.5) 실시간 조절)"
        ),
        options = {
            { description = L("原版一阶跟随", "Vanilla 1st-Order", "バニラ1次追従", "바닐라 1차 추적"), data = 0 },
            { description = L("灵敏云台 (0.75×)", "Snappy Gimbal (0.75x)", "クイックジンバル (0.75×)", "민첩 짐벌 (0.75×)"), data = 0.75 },
            { description = L("丝滑云台阻尼 (1.0× 推荐)", "Silky Gimbal (1.0x Recommended)", "滑らかジンバル (1.0× 推奨)", "부드러운 짐벌 (1.0× 권장)"), data = 1.0 },
            { description = L("柔和电影云台 (1.35×)", "Soft Cinema Gimbal (1.35x)", "ソフトシネマジンバル (1.35×)", "부드러운 시네마 짐벌 (1.35×)"), data = 1.35 },
        },
        default = 1.0,
    },
    {
        name = "smooth_ui_240hz",
        label = L("高刷列表/地图/放置圈修复", "High-Refresh UI/Scroll/Placer Fix", "高リフレッシュUI・スクロール・設置範囲修正", "고주사율 UI/스크롤/배치 범위 수정"),
        hover = L(
            "修复高刷下制作栏/聊天滚轮 4 倍过快、小地图缩放 4 倍过快、以及灭火器/避雷针等放置圈闪烁 Bug",
            "Fixes 4x overly fast scrolling, minimap zoom speed, and placer circle flicker at 240Hz",
            "240Hz 環境でのクラフト欄・チャットスクロールやミニマップ拡大縮小の 4 倍速化、および雪玉投げ機等の設置円ちらつきを修正します",
            "240Hz 환경에서 제작창/채팅 스크롤과 미니맵 줌이 4배 빨라지는 문제와 투척기·피뢰침 배치 원 깜빡임 버그를 수정합니다"
        ),
        options = {
            { description = L("启用 (推荐)", "Enabled (Recommended)", "有効 (推奨)", "활성화 (권장)"), data = true },
            { description = L("禁用 (原版)", "Disabled (Vanilla)", "無効 (バニラ)", "비활성화 (바닐라)"), data = false },
        },
        default = true,
    },
    {
        name = "reduce_240hz_churn",
        label = L("高刷零冗余 CPU/GC 减负", "240Hz Zero-Churn CPU/GC Guard", "240Hz 低負荷 CPU/GC ガード", "240Hz 무낭비 CPU/GC 부하 경감"),
        hover = L(
            "消除树冠 DistanceFade 每秒数千次临时表分配与静止帧冗余鼠标拾取(0延迟)，100% 兼容 ShowMe / Insight",
            "Eliminates canopy DistanceFade table churn and redundant stationary mouse hover picks at 240Hz (100% ShowMe/Insight compatible)",
            "240Hz 時の樹冠 DistanceFade による大量一時テーブル生成と静止カーソル時の冗長判定を削減（0遅延・ShowMe / Insight 完全互換）",
            "240Hz에서 나무 수관 DistanceFade의 대량 임시 테이블 할당과 정지 마우스 중복 호버 판정을 제거합니다(0지연 · ShowMe/Insight 100% 호환)"
        ),
        options = {
            { description = L("启用 (推荐)", "Enabled (Recommended)", "有効 (推奨)", "활성화 (권장)"), data = true },
            { description = L("禁用", "Disabled", "無効", "비활성화"), data = false },
        },
        default = true,
    },
    {
        name = "keep_shard_assets",
        label = L("上下洞穴免重加载加速", "Cave Shard Asset Retention", "洞窟移動アセット保持・高速化", "동굴 이동 에셋 유지 고속화"),
        hover = L(
            "跨 SimReset 保活已加载的地面/洞穴地形与角色资产，联机往返地面与洞穴跳过重复解压与重载（需 >=8GB 内存，退回主菜单自动释放）",
            "Retains loaded world/character textures across shard hops so Forest<->Caves skips redundant reloads (requires >=8GB RAM; freed on main menu)",
            "地上と洞窟のシャード移動時に読み込み済みワールド・キャラ資産を保持し、再展開をスキップしてロードを短縮（8GB以上RAM推奨・タイトル画面で自動解放）",
            "지상과 동굴 샤드 이동 시 이미 불러온 지형·캐릭터 에셋을 유지해 중복 재로딩을 생략합니다(RAM 8GB 이상 권장 · 메인 메뉴 복귀 시 자동 해제)"
        ),
        options = {
            { description = L("启用 (推荐)", "Enabled (Recommended)", "有効 (推奨)", "활성화 (권장)"), data = true },
            { description = L("禁用", "Disabled", "無効", "비활성화"), data = false },
        },
        default = true,
    },
    {
        name = "fast_mod_scan",
        label = L("未启用模组缓存免重扫", "Fast Disabled-Mod Index Cache", "無効MOD情報の高速キャッシュ", "비활성 모드 정보 고속 캐시"),
        hover = L(
            "切界面时直接复用内存中已解析的未启用模组信息，跳过重复读盘，仍保留全部模组可见可开关",
            "Caches metadata of disabled mods in memory across screen switches instead of re-reading modinfo files from disk",
            "画面切替時に無効MODの modinfo 再読み込みを省きメモリキャッシュを再利用します（全MODの表示・切替には影響なし）",
            "화면 전환 시 비활성 모드의 modinfo를 디스크에서 반복 읽기 대신 메모리 캐시로 재사용합니다(모든 모드 표시·설정 유지)"
        ),
        options = {
            { description = L("启用 (推荐)", "Enabled (Recommended)", "有効 (推奨)", "활성화 (권장)"), data = true },
            { description = L("禁用", "Disabled", "無効", "비활성화"), data = false },
        },
        default = true,
    },
    {
        name = "skip_top_mods_query",
        label = L("跳过热门模组榜请求", "Skip Top-Mods Network Wait", "人気MOD一覧の通信待ちを省略", "인기 모드 목록 네트워크 대기 생략"),
        hover = L(
            "打开模组/建房界面时不再向 Steam 拉取热门模组推荐列表，省去 3~13 秒网络等待",
            "Skips Steam Featured/Top Mods Workshop query when opening Mods/Host screen (saves 3-13s menu stall)",
            "MOD画面・ワールド作成画面を開く際の Steam 人気MOD取得通信を省き、3〜13秒のメニュー固まりを解消します",
            "모드/방 생성 화면을 열 때 Steam 인기 모드 추천 목록 요청을 건너뛰어 3~13초 지연을 줄입니다"
        ),
        options = {
            { description = L("启用 (推荐)", "Enabled (Recommended)", "有効 (推奨)", "활성화 (권장)"), data = true },
            { description = L("禁用", "Disabled", "無効", "비활성화"), data = false },
        },
        default = true,
    },
    {
        name = "skip_motd_delay",
        label = L("跳过公告网络等待", "Skip MOTD Poster Wait", "タイトルお知らせ通信待ちを省略", "공지 배너 네트워크 대기 생략"),
        hover = L(
            "主界面直接从本地缓存完成 MOTD 加载，不再白等远程海报请求（不影响联机登录）",
            "Loads MOTD directly from local cache on title screen instead of stalling on remote banner fetches",
            "タイトル画面の MOTD バナーをローカルキャッシュから即読み込み、通信待ちを省略します（オンラインログインには影響なし）",
            "메인 화면 공지 배너를 원격 요청 대기 없이 로컬 캐시에서 즉시 불러옵니다(멀티플레이 로그인에 영향 없음)"
        ),
        options = {
            { description = L("启用 (推荐)", "Enabled (Recommended)", "有効 (推奨)", "활성화 (권장)"), data = true },
            { description = L("禁用", "Disabled", "無効", "비활성화"), data = false },
        },
        default = true,
    },
    {
        name = "show_fps_hud",
        label = L("实时帧率 HUD", "Real-Time FPS HUD", "リアルタイム FPS HUD", "실시간 FPS HUD"),
        hover = L(
            "在屏幕右上角显示实时性能与联机信息，也可在 ESC -> 设置 -> 画面 随时开关与切换模式",
            "Displays compact top-right performance and network telemetry; toggleable in ESC -> Settings -> Graphics",
            "画面右上にリアルタイム性能・回線情報を表示します（ESC -> 設定 -> グラフィック からも随時切替可能）",
            "화면 우측 상단에 실시간 성능 및 네트워크 정보를 표시합니다(ESC -> 설정 -> 그래픽에서도 언제든 전환 가능)"
        ),
        options = {
            { description = L("显示", "Show", "表示", "표시"), data = true },
            { description = L("隐藏", "Hide", "非表示", "숨김"), data = false },
        },
        default = true,
    },
    {
        name = "hud_mode",
        label = L("右上角 HUD 显示模式", "Top-Right HUD Mode", "右上 HUD 表示モード", "우측 상단 HUD 표시 모드"),
        hover = L(
            "简洁模式(默认)：仅显示帧率与联机延迟/丢包，一目了然；详细模式：显示帧率、1% Low 最低帧、单帧耗时、渲染后端与网络延迟/丢包（局内可用热键、侧栏面板或 c_hshud() 随时切换）",
            "Compact (Default): shows FPS + Ping/Loss cleanly at a glance. Detailed: adds 1% Low FPS, P99 frame time, backend badges, and Ping/Loss (switch live via hotkey, sidebar, or c_hshud())",
            "簡易モード(初期値)：FPSとPing/パケットロスをすっきり表示。詳細モード：1% Low FPS・P99フレーム時間・描画バックエンド等を追加表示（ホットキー・パネル・c_hshud()で即時切替）",
            "간편 모드(기본): FPS와 핑/패킷 손실만 깔끔하게 표시. 상세 모드: 1% Low FPS, P99 프레임 시간, 렌더링 백엔드까지 표시(단축키·사이드바·c_hshud()로 실시간 전환)"
        ),
        options = {
            { description = L("简洁模式 (默认)", "Compact (Default)", "簡易モード (デフォルト)", "간편 모드 (기본값)"), data = "simple" },
            { description = L("详细模式", "Detailed", "詳細モード", "상세 모드"), data = "detail" },
        },
        default = "simple",
    },
    {
        name = "show_1pct_low",
        label = L("HUD 详细模式包含 1% Low", "Include 1% Low / P99 in Detailed HUD", "詳細 HUD に 1% Low / P99 を表示", "상세 HUD에 1% Low / P99 포함"),
        hover = L(
            "需配合 bin64/dinput8.dll v2.4.0+：开启 HUD 详细模式时，一并展示 C++ 底层实测的 1% Low 最低帧与单帧耗时 (ms)",
            "Requires bin64/dinput8.dll v2.4.0+: includes native C++ 1% Low FPS and P99 frame time when Detailed HUD mode is active",
            "bin64/dinput8.dll v2.4.0+ 必須：詳細 HUD 有効時、ネイティブ計測の 1% Low 最低フレームレートと P99 フレーム時間(ms)を併せて表示します",
            "bin64/dinput8.dll v2.4.0+ 필요: 상세 HUD 모드 활성화 시 네이티브 C++ 실측 1% Low 최저 프레임과 P99 프레임 시간(ms)을 함께 표시합니다"
        ),
        options = {
            { description = L("显示 (推荐)", "Show (Recommended)", "表示 (推奨)", "표시 (권장)"), data = true },
            { description = L("仅显示平均帧率", "Average FPS Only", "平均FPSのみ表示", "평균 FPS만 표시"), data = false },
        },
        default = true,
    },
    {
        name = "panel_scale",
        label = L("局内面板显示大小", "In-Game Panel Scale", "ゲーム内パネル表示倍率", "인게임 패널 표시 크기"),
        hover = L(
            "自由缩放局内控制面板（高分屏 2K/4K 可调大至 115%-150%，小屏可缩至 80%-90%；局内也可在「系统」页实时微调）",
            "Resize the in-game control panel (scale up to 115%-150% on 2K/4K monitors or down to 80%-90% on compact displays; also adjustable live in the System tab)",
            "ゲーム内コントロールパネルの表示サイズを調整します（2K/4K画面では 115%-150% に拡大、小型画面では 75%-90% に縮小可。システムタブでも即時調整可能）",
            "인게임 제어 패널 크기를 자유롭게 조절합니다(2K/4K 모니터는 115%-150% 확대, 소형 화면은 75%-90% 축소 가능 · 시스템 탭에서도 실시간 조절)"
        ),
        options = {
            { description = "75%",  data = 0.75 },
            { description = "85%",  data = 0.85 },
            { description = "90%",  data = 0.90 },
            { description = L("100% (默认)", "100% (Default)", "100% (デフォルト)", "100% (기본값)"), data = 1.00 },
            { description = "115%", data = 1.15 },
            { description = "130%", data = 1.30 },
            { description = "150%", data = 1.50 },
        },
        default = 1.00,
    },
    {
        name = "auto_60hz_sim",
        label = L("[双端高刷] 自动协商 60Hz 逻辑刻", "[Synced] Auto-Negotiate 60Hz SimTick", "[同期高Tick] 60Hz 論理ティック自動ネゴシエーション", "[양단 고주사] 60Hz 로직 틱 자동 협상"),
        hover = L(
            "纯被动安全开关：连接官方/公共服时 100% 保持原版 30Hz 零改动；仅在连接开启 60Hz 的 HyperCore 服务端时自动切换双端 60Hz",
            "100% passive safety switch: stays strictly vanilla 30Hz on official/public servers; switches to 60Hz only when connected to a 60Hz HyperCore server",
            "完全受動の安全スイッチ：公式・公開サーバーでは100%純正30Hzのまま動作し、60Hz対応 HyperCore サーバー接続時のみ自動で双方向60Hzへ切り替わります",
            "100% 수동 안전 스위치: 공식/공개 서버에서는 바닐라 30Hz를 그대로 유지하며, 60Hz HyperCore 서버에 접속할 때만 자동으로 양단 60Hz로 전환됩니다"
        ),
        options = {
            { description = L("自动协商 (推荐)", "Auto-Negotiate (Recommended)", "自動ネゴシエーション (推奨)", "자동 협상 (권장)"), data = true },
            { description = L("始终锁定 30Hz 原版", "Force 30Hz Vanilla", "常にバニラ 30Hz に固定", "항상 바닐라 30Hz 고정"), data = false },
        },
        default = true,
    },
    {
        name = "local_host_60hz",
        label = L("[真60Hz] 本地无洞穴自建档真 60Hz 逻辑刻", "[True 60Hz] Local No-Caves Host SimTick", "[真60Hz] ローカル洞窟なしホスト 60Hz 論理ティック", "[리얼 60Hz] 로컬 동굴 없음 호스트 60Hz 로직 틱"),
        hover = L(
            "仅对本机单进程无洞穴自建档生效（公共服与带洞穴独立服 100% 不受影响）：将逻辑刻从 30Hz 翻倍至真 60Hz 并拉升快照至 60Hz，彻底消除 30Hz 根源延迟。局内也可用 c_hs60() 实时热切",
            "Applies strictly to in-process No-Caves local hosts (0 impact on public/dedicated/caves servers): doubles simulation & snapshot rate from 30Hz/15Hz to true 60Hz/60Hz. Toggle live via c_hs60()",
            "ローカル単一プロセス（洞窟なし）の自前ワールド専用（公開・専用・洞窟ありサーバーには一切影響なし）：論理ティックとスナップショットを真60Hzへ倍増し根本遅延を解消。c_hs60() で即時切替可",
            "로컬 단일 프로세스(동굴 없음) 자체 생성 월드에만 적용(공개/전용/동굴 서버 영향 0%): 시뮬레이션과 스냅샷을 리얼 60Hz로 2배 올려 근본 지연을 해소합니다. c_hs60()으로 실시간 전환 가능"
        ),
        options = {
            { description = L("关闭 (保持原版 30Hz)", "Off (Stay 30Hz Vanilla)", "オフ (純正 30Hz を維持)", "끄기 (바닐라 30Hz 유지)"), data = "off" },
            { description = L("单人/离线本地档自动真 60Hz (推荐)", "Solo Local Host Auto 60Hz (Recommended)", "ソロローカル自動で真 60Hz (推奨)", "솔로 로컬 자동 리얼 60Hz (권장)"), data = "solo" },
            { description = L("本地无洞穴房主全员真 60Hz (含群测广播)", "Local Host + Broadcast 60Hz to Group", "ローカルホスト全員真 60Hz (ブロードキャスト)", "로컬 호스트 전원 리얼 60Hz (브로드캐스트 포함)"), data = "host" },
        },
        default = "solo",
    },
    {
        name = "hotkey_cycle",
        label = L("循环切换帧率热键", "Cycle Target FPS Hotkey", "目標FPS切替ホットキー", "목표 FPS 순환 단축키"),
        hover = L(
            "点击后按任意键盘按键或鼠标中键/侧键即可自由绑定（也可在 ESC -> 设置 -> 控制 底部实时改绑，默认禁用零冲突）",
            "Click to bind any key or mouse button (also rebindable in ESC -> Settings -> Controls; disabled by default)",
            "クリック後、任意のキーまたはマウス中/サイドボタンで自由に割り当て可能（ESC -> 設定 -> 操作 の下部からもリアルタイム変更可・初期設定は無効）",
            "클릭 후 원하는 키보드 키 또는 마우스 휠/측면 버튼으로 자유롭게 바인딩(ESC -> 설정 -> 조작 하단에서도 실시간 변경 가능 · 기본 비활성화)"
        ),
        options = keys_placeholder,
        default = "KEY_DISABLED",
    },
    {
        name = "hotkey_skeletal",
        label = L("开关 240 帧骨骼补帧热键", "Toggle 240Hz Interpolation Hotkey", "240Hz補間オン/オフ ホットキー", "240Hz 보간 켜기/끄기 단축키"),
        hover = L(
            "点击后按任意键盘按键或鼠标中键/侧键即可自由绑定（局内一键 A/B 盲测对比，默认禁用零冲突）",
            "Click to bind any key or mouse button for instant in-game 240Hz vs 30Hz A/B comparison (disabled by default)",
            "クリック後、任意のキーまたはマウスボタンで割り当て（ゲーム内で 240Hz と 30Hz をワンキーA/B比較・初期設定は無効）",
            "클릭 후 원하는 키 또는 마우스 버튼으로 바인딩(인게임에서 240Hz와 30Hz를 원키로 즉시 A/B 비교 · 기본 비활성화)"
        ),
        options = keys_placeholder,
        default = "KEY_DISABLED",
    },
    {
        name = "hotkey_hud",
        label = L("切换帧率 HUD 热键", "Cycle FPS HUD Mode Hotkey", "FPS HUD切替ホットキー", "FPS HUD 모드 전환 단축키"),
        hover = L(
            "点击后按任意键盘按键或鼠标中键/侧键即可自由绑定（局内按键循环切换：简洁 -> 详细 -> 隐藏，默认禁用零冲突）",
            "Click to bind any key or mouse button to cycle top-right HUD in-game: Compact -> Detailed -> Hidden (disabled by default)",
            "クリック後、任意のキーまたはマウスボタンで割り当て（ゲーム内で右上HUDを 簡易 -> 詳細 -> 非表示 に循環切替・初期設定は無効）",
            "클릭 후 원하는 키 또는 마우스 버튼으로 바인딩(인게임에서 우측 상단 HUD를 간편 -> 상세 -> 숨김 순으로 순환 · 기본 비활성화)"
        ),
        options = keys_placeholder,
        default = "KEY_DISABLED",
    },
    {
        name = "hotkey_visual",
        label = L("循环切换画质方案热键", "Cycle Visual Preset Hotkey", "画質プリセット切替ホットキー", "화질 프리셋 순환 단축키"),
        hover = L(
            "点击后按任意键盘按键或鼠标中键/侧键即可自由绑定（局内一键在原版纯净 / 护眼高清 / 官方手绘重制间 0ms 同屏对比，关闭即完整恢复原版，默认禁用零冲突）",
            "Click to bind any key or mouse button for 0ms visual preset A/B comparison (disabled by default)",
            "クリック後、任意のキーまたはマウスボタンで割り当て（ゲーム内で画質プリセットを 0ms 即時比較切替・オフで純正復帰・初期設定は無効）",
            "클릭 후 원하는 키 또는 마우스 버튼으로 바인딩(인게임에서 화질 프리셋을 0ms로 즉시 비교 전환 · 끄면 바닐라 복원 · 기본 비활성화)"
        ),
        options = keys_placeholder,
        default = "KEY_DISABLED",
    },
    {
        name = "hotkey_panel",
        label = L("开关局内实时微调面板热键", "Toggle In-Game Tuning Sidebar Hotkey", "画質工房サイドバー開閉ホットキー", "화질공방 사이드바 열기/닫기 단축키"),
        hover = L(
            "点击后按任意键盘按键或鼠标中键/侧键即可自由绑定（局内不暂停呼出右侧半透明微调面板，随时单开/单关全部画质与高刷功能；亦可控制台输入 c_hsmenu()，默认禁用零冲突）",
            "Click to bind any key or mouse button to open the non-pausing live sidebar panel (or run c_hsmenu() in console; disabled by default)",
            "クリック後、任意のキーまたはマウスボタンで割り当て（一時停止なしで右側の調整パネルを開閉・コンソール c_hsmenu() でも実行可・初期設定は無効）",
            "클릭 후 원하는 키 또는 마우스 버튼으로 바인딩(일시정지 없이 우측 실시간 조정 패널을 호출 · 콘솔 c_hsmenu()로도 가능 · 기본 비활성화)"
        ),
        options = keys_placeholder,
        default = "KEY_DISABLED",
    },
}
