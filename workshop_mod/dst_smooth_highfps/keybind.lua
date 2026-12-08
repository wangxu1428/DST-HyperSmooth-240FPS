-- =============================================================================
-- HyperSmooth Interactive Any-Key Binding UI (Mod Config + ESC->Settings->Controls)
-- Inspired by MIT-licensed DST-KeyBind-UI (rtk0c / liolok), cleanly namespaced
-- for 100% conflict-free coexistence alongside other keybind mods.
-- =============================================================================

local G = GLOBAL
local pcall = G.pcall
local C = G.UICOLOURS
local S = G.STRINGS and G.STRINGS.UI and G.STRINGS.UI.CONTROLSSCREEN
if not (C and S and S.INPUTS and modinfo and modinfo.keys and modinfo.configuration_options) then
    return
end

local Widget            = require("widgets/widget")
local Image             = require("widgets/image")
local ImageButton       = require("widgets/imagebutton")
local PopupDialogScreen = require("screens/redux/popupdialog")
local Text              = require("widgets/text")
local TEMPLATES         = require("widgets/redux/templates")

local EXTRA_KEYBOARD = {
    KEY_QUOTE     = 39,
    KEY_BACKQUOTE = 96,
}

-- DST Control Screen mouse button glyphs (Middle, Mouse 4, Mouse 5) -> keycode
local MOUSE_MAP = {
    ["\238\132\130"] = 1002,
    ["\238\132\131"] = 1005,
    ["\238\132\132"] = 1006,
}

local function NormalizeKey(key)
    if key == nil or key == false or key == "" or key == "KEY_DISABLED" then
        return "KEY_DISABLED"
    end
    return key
end

local function RawKeyCode(key)
    key = NormalizeKey(key)
    if key == "KEY_DISABLED" then return nil end
    return EXTRA_KEYBOARD[key] or MOUSE_MAP[key] or G.rawget(G, key)
end

-- Reverse map: numeric keycode -> canonical option data string
local code_to_str = {}
for i = 1, #modinfo.keys do
    local k = modinfo.keys[i].data
    local num = RawKeyCode(k)
    if num ~= nil and code_to_str[num] == nil then
        code_to_str[num] = k
    end
end

local function StringifyKeyCode(keycode)
    return code_to_str[keycode]
end

local function NormalizeLang(v)
    if type(v) ~= "string" then return nil end
    local s = v:lower()
    if s == "zh" or s == "zhr" or s == "zht" then return "zh" end
    if s == "ja" or s == "jp" then return "ja" end
    if s == "ko" or s == "kr" then return "ko" end
    if s == "en" then return "en" end
    return nil
end

local function GetUiLang()
    local ok_fn, fn_lang = pcall(function() return HS_GetUiLang end)
    if not ok_fn or type(fn_lang) ~= "function" then fn_lang = G.rawget(G, "HS_GetUiLang") end
    if type(fn_lang) == "function" then
        local ok, lang = pcall(fn_lang)
        local norm = ok and NormalizeLang(lang) or nil
        if norm then return norm end
    end
    local ok_loc, loc_tbl = pcall(function() return HS_Locale end)
    if not ok_loc or type(loc_tbl) ~= "table" then loc_tbl = G.rawget(G, "HS_Locale") end
    if type(loc_tbl) == "table" and type(loc_tbl.DetectGameLang) == "function" then
        local ok, lang = pcall(loc_tbl.DetectGameLang)
        local norm = ok and NormalizeLang(lang) or nil
        if norm then return norm end
    end
    local lt = G.rawget(G, "LanguageTranslator")
    if type(lt) == "table" and type(lt.defaultlang) == "string" and #lt.defaultlang > 0 then
        local dl = lt.defaultlang:lower()
        if dl == "zh" or dl == "zhr" or dl == "zht" then
            return "zh"
        elseif dl == "ja" or dl == "jp" then
            return "ja"
        elseif dl == "ko" or dl == "kr" then
            return "ko"
        end
    end
    local prof = G.rawget(G, "Profile")
    if (type(prof) == "table" or type(prof) == "userdata") and type(prof.GetLanguageID) == "function" then
        local ok, lid = pcall(prof.GetLanguageID, prof)
        if ok then
            if lid == 21 or lid == 22 or lid == 23 then
                return "zh"
            elseif lid == 20 then
                return "ja"
            elseif lid == 19 then
                return "ko"
            end
        end
    end
    local strings = G.rawget(G, "STRINGS")
    local opt_str = type(strings) == "table" and type(strings.UI) == "table" and strings.UI.OPTIONS or nil
    if type(opt_str) == "table" and type(opt_str.ENABLED) == "string" then
        local enb = opt_str.ENABLED
        if enb == "启用" or enb == "啟用" then
            return "zh"
        elseif enb == "オン" or enb == "有効" then
            return "ja"
        elseif enb == "켜짐" or enb == "사용" then
            return "ko"
        end
    end
    if type(S.CANCEL) == "string" then
        if S.CANCEL == "取消" then
            return "zh"
        elseif S.CANCEL == "キャンセル" then
            return "ja"
        elseif S.CANCEL == "취소" then
            return "ko"
        end
    end
    return "en"
end

local function L4(zh, en, ja, ko)
    local lang = GetUiLang()
    if lang == "zh" then return zh end
    if lang == "ja" then return ja or en end
    if lang == "ko" then return ko or en end
    return en
end

local KB_ZH = {
    hotkey_cycle = {
        label = "循环切换帧率热键",
        hover = "点击按任意键盘按键或鼠标中键/侧键自由绑定（也可在 设置 -> 控制 实时改绑，默认禁用零冲突）",
    },
    hotkey_skeletal = {
        label = "开关 240 帧补帧热键",
        hover = "点击绑定按键或鼠标侧键，局内一键开关 240Hz 全场景补帧（默认禁用零冲突）",
    },
    hotkey_hud = {
        label = "切换帧率 HUD 热键",
        hover = "点击绑定按键或鼠标侧键，局内按键循环切换右上角 HUD：简洁 -> 详细 -> 隐藏（默认禁用）",
    },
    hotkey_visual = {
        label = "循环切换画质热键",
        hover = "点击绑定按键或鼠标侧键，局内一键在原版纯净 / 护眼高清 / 官方手绘重制间对比（默认禁用）",
    },
    hotkey_panel = {
        label = "开关微调侧栏热键",
        hover = "点击绑定按键或鼠标侧键，局内不暂停呼出右侧微调面板（也可输入 c_hsmenu()，默认禁用）",
    },
}

local KB_EN = {
    hotkey_cycle = {
        label = "Cycle Target FPS Hotkey",
        hover = "Click to bind any key or mouse button (also rebindable in Settings -> Controls; disabled by default)",
    },
    hotkey_skeletal = {
        label = "Toggle 240Hz Interpolation Hotkey",
        hover = "Click to bind any key or mouse button for instant 240Hz vs 30Hz A/B comparison (disabled by default)",
    },
    hotkey_hud = {
        label = "Cycle FPS HUD Mode Hotkey",
        hover = "Click to bind any key or mouse button to cycle top-right HUD: Compact -> Detailed -> Hidden (disabled by default)",
    },
    hotkey_visual = {
        label = "Cycle Visual Preset Hotkey",
        hover = "Click to bind any key or mouse button for 0ms visual preset A/B comparison (disabled by default)",
    },
    hotkey_panel = {
        label = "Toggle In-Game Sidebar Hotkey",
        hover = "Click to bind any key or mouse button to open the live tuning sidebar (or run c_hsmenu(); disabled by default)",
    },
}

local KB_JA = {
    hotkey_cycle = {
        label = "目標FPS切替ホットキー",
        hover = "クリック後、任意のキーまたはマウス中/サイドボタンで割り当て（「設定 -> 操作」からも変更可・初期設定は無効）",
    },
    hotkey_skeletal = {
        label = "240Hz補間オン/オフ ホットキー",
        hover = "クリックでキーまたはマウスボタンを割り当て、ゲーム内で 240Hz 全シーン補間を即座に切替（初期設定は無効）",
    },
    hotkey_hud = {
        label = "FPS HUD切替ホットキー",
        hover = "クリックでキーまたはマウスボタンを割り当て、右上 HUD を簡易 -> 詳細 -> 非表示で循環切替（初期設定は無効）",
    },
    hotkey_visual = {
        label = "画質プリセット切替ホットキー",
        hover = "クリックでキーまたはマウスボタンを割り当て、ゲーム内で画質プリセットを 0ms で瞬時比較切替（初期設定は無効）",
    },
    hotkey_panel = {
        label = "画質工房サイドバー開閉ホットキー",
        hover = "クリックでキーまたはマウスボタンを割り当て、一時停止なしで調整パネルを開閉（c_hsmenu() でも実行可・初期設定は無効）",
    },
}

local KB_KO = {
    hotkey_cycle = {
        label = "목표 FPS 순환 단축키",
        hover = "클릭 후 원하는 키보드 키 또는 마우스 휠/측면 버튼으로 바인딩(「설정 -> 조작」에서도 실시간 변경 가능 · 기본 비활성화)",
    },
    hotkey_skeletal = {
        label = "240Hz 보간 켜기/끄기 단축키",
        hover = "클릭해 키 또는 마우스 버튼을 바인딩하여 인게임에서 240Hz 전 구간 보간을 즉시 전환(기본 비활성화)",
    },
    hotkey_hud = {
        label = "FPS HUD 모드 전환 단축키",
        hover = "클릭해 키 또는 마우스 버튼을 바인딩하여 우측 상단 HUD를 간편 -> 상세 -> 숨김 순으로 전환(기본 비활성화)",
    },
    hotkey_visual = {
        label = "화질 프리셋 순환 단축키",
        hover = "클릭해 키 또는 마우스 버튼을 바인딩하여 인게임에서 화질 프리셋을 0ms로 즉시 비교 전환(기본 비활성화)",
    },
    hotkey_panel = {
        label = "화질공방 사이드바 열기/닫기 단축키",
        hover = "클릭해 키 또는 마우스 버튼을 바인딩하여 일시정지 없이 실시간 조정 패널을 호출(c_hsmenu()로도 가능 · 기본 비활성화)",
    },
}

local KB_BY_LANG = {
    zh = KB_ZH,
    en = KB_EN,
    ja = KB_JA,
    ko = KB_KO,
}

local function GetKeyLabel(cfg)
    local dict = KB_BY_LANG[GetUiLang()] or KB_EN
    local entry = cfg and dict[cfg.name]
    return (entry and entry.label) or (cfg and cfg.label) or ""
end

local function GetKeyHover(cfg)
    local dict = KB_BY_LANG[GetUiLang()] or KB_EN
    local entry = cfg and dict[cfg.name]
    return (entry and entry.hover) or (cfg and cfg.hover) or ""
end

local function LocalizeKey(key)
    local num = RawKeyCode(key)
    if num ~= nil and S.INPUTS[1] and S.INPUTS[1][num] then
        return S.INPUTS[1][num]
    end
    if S.INPUTS[9] and S.INPUTS[9][2] then
        return S.INPUTS[9][2]
    end
    return L4("- 无 -", "- None -", "- なし -", "- 없음 -")
end

-- Identify our keybind config entries and hydrate placeholder options
local kb_configs = {}
local is_kb_opt = {}
for i = 1, #modinfo.configuration_options do
    local cfg = modinfo.configuration_options[i]
    if cfg.options == modinfo.keys_placeholder then
        cfg.options = modinfo.keys
    end
    if cfg.options == modinfo.keys then
        kb_configs[#kb_configs + 1] = cfg
        is_kb_opt[cfg.name] = true
    end
end

local function ApplyAllBindings()
    if type(HS_ApplyKeyBind) ~= "function" then return end
    for i = 1, #kb_configs do
        local cfg = kb_configs[i]
        local saved = NormalizeKey(GetModConfigData(cfg.name, true))
        HS_ApplyKeyBind(cfg.name, RawKeyCode(saved))
    end
end

if type(AddGamePostInit) == "function" then
    AddGamePostInit(ApplyAllBindings)
end

--------------------------------------------------------------------------------
-- Interactive Click-to-Record KeyBind Button Widget
--------------------------------------------------------------------------------
local BUTTON_NAME = "hs_keybind_btn@" .. tostring(modname)

local BindButton = Class(Widget, function(self, param)
    Widget._ctor(self, tostring(modname) .. ":HSKeyBindButton")
    self.title     = param.title
    self.default   = NormalizeKey(param.default)
    self.initial   = NormalizeKey(param.initial)
    self.OnSet     = param.OnSet
    self.OnChanged = param.OnChanged

    self.changed_image = self:AddChild(Image("images/global_redux.xml", "wardrobe_spinner_bg.tex"))
    self.changed_image:ScaleToSize(param.width, param.height)
    self.changed_image:SetTint(1, 1, 1, 0.3)
    self.changed_image:Hide()

    self.binding_btn = self:AddChild(ImageButton("images/global_redux.xml", "blank.tex", "spinner_focus.tex"))
    self.binding_btn:SetOnClick(function() self:PopupKeyBindDialog() end)
    self.binding_btn:ForceImageSize(param.width, param.height)
    self.binding_btn:SetText(LocalizeKey(self.initial))
    self.binding_btn:SetTextSize(param.text_size or 30)
    self.binding_btn:SetTextColour(param.text_color or C.GOLD_CLICKABLE)
    self.binding_btn:SetTextFocusColour(C.GOLD_FOCUS)
    self.binding_btn:SetFont(G.CHATFONT)

    self.unbinding_btn = self:AddChild(ImageButton("images/global_redux.xml", "close.tex", "close.tex"))
    self.unbinding_btn:SetPosition(param.width / 2 + (param.offset or 10), 0)
    self.unbinding_btn:SetOnClick(function() self:Set("KEY_DISABLED") end)
    self.unbinding_btn:SetHoverText(S.UNBIND or L4("解绑", "Unbind", "解除", "해제"))
    self.unbinding_btn:SetScale(0.4, 0.4)

    self.focus_forward = self.binding_btn
end)

function BindButton:Set(key)
    key = NormalizeKey(key)
    self.binding_btn:SetText(LocalizeKey(key))
    if self.OnSet then self.OnSet(key) end
    if key == self.initial then
        self.changed_image:Hide()
    else
        if self.OnChanged then self.OnChanged() end
        self.changed_image:Show()
    end
end

function BindButton:PopupKeyBindDialog()
    local fe = G.TheFrontEnd
    if not fe then return end

    local function Setup(key)
        self:Set(key)
        fe:PopScreen()
        local snd = fe.GetSound and fe:GetSound()
        if snd then snd:PlaySound("dontstarve/HUD/click_move") end
    end

    local buttons = {}
    for _, key in ipairs({ "\238\132\130", "\238\132\131", "\238\132\132" }) do
        buttons[#buttons + 1] = { text = key, cb = function() Setup(key) end }
    end
    buttons[#buttons + 1] = { text = S.CANCEL or L4("取消", "Cancel", "キャンセル", "취소"), cb = function() fe:PopScreen() end }

    local prompt = (S.CONTROL_SELECT or L4("请按任意键绑定", "Press any key to bind", "任意のキーを押して割り当て", "바인딩할 키를 누르세요"))
        .. "\n\n" .. string.format(S.DEFAULT_CONTROL_TEXT or L4("默认：%s", "Default: %s", "デフォルト：%s", "기본값: %s"), LocalizeKey(self.default))
    local dialog = PopupDialogScreen(self.title, prompt, buttons)

    dialog.OnRawKey = function(_, keycode, down)
        if down then return end -- wait for key release so keypress doesn't immediately trigger
        local key = StringifyKeyCode(keycode)
        if not key then return end
        Setup(key)
        return true
    end

    fe:PushScreen(dialog)
end

--------------------------------------------------------------------------------
-- 1. Mod Configuration Screen: replace dropdown spinner with click-to-record button
--------------------------------------------------------------------------------
AddClassPostConstruct("screens/redux/modconfigurationscreen", function(self)
    if self.modname ~= modname then return end
    local list = self.options_scroll_list
    if not (list and list.update_fn) then return end

    local old_update_fn = list.update_fn
    list.update_fn = function(context, widget, data, ...)
        old_update_fn(context, widget, data, ...)
        local opt = widget and widget.opt
        if not opt then return end
        local spinner = opt.spinner
        opt.focus_forward = spinner
        if opt[BUTTON_NAME] then
            opt[BUTTON_NAME]:Kill()
            opt[BUTTON_NAME] = nil
        end

        local cfg = data and data.option
        if not (cfg and is_kb_opt[cfg.name]) then return end
        if spinner then spinner:Hide() end

        local button = BindButton({
            width      = 225,
            height     = 40,
            text_size  = 25,
            text_color = C.GOLD,
            offset     = 0,
            title      = GetKeyLabel(cfg),
            default    = cfg.default,
            initial    = NormalizeKey(data.initial_value),
            OnSet = function(key)
                if self.options and self.options[widget.real_index] then
                    self.options[widget.real_index].value = key
                end
                data.selected_value = key
            end,
            OnChanged = function()
                if self.MakeDirty then self:MakeDirty() end
            end,
        })
        if spinner then button:SetPosition(spinner:GetPosition()) end
        button:Set(NormalizeKey(data.selected_value))
        button:Show()
        opt[BUTTON_NAME] = opt:AddChild(button)
        opt.focus_forward = button
    end
    if list.RefreshView then list:RefreshView() end
end)

--------------------------------------------------------------------------------
-- 2. ESC -> Settings -> Controls: append live keybind entries at bottom of list
--------------------------------------------------------------------------------
local pending_keys = {}

local BindEntry = Class(Widget, function(self, parent, cfg)
    Widget._ctor(self, tostring(modname) .. ":HSKeyBindEntry")
    local x = -371
    local button_width = 250
    local button_height = 48
    local label_width = 375

    self:SetHoverText(GetKeyHover(cfg), { offset_x = -60, offset_y = 60, wordwrap = true })
    self:SetScale(1, 1, 0.75)

    self.bg = self:AddChild(TEMPLATES.ListItemBackground(700, button_height))
    self.bg:SetPosition(-60, 0)
    self.bg:SetScale(1.025, 1)

    self.label = self:AddChild(Text(G.CHATFONT, 28, GetKeyLabel(cfg), C.GOLD_UNIMPORTANT))
    self.label:SetHAlign(G.ANCHOR_LEFT)
    self.label:SetRegionSize(label_width, 50)
    self.label:SetPosition(x + label_width / 2, 0)
    self.label:SetClickable(false)

    self[BUTTON_NAME] = self:AddChild(BindButton({
        width     = button_width,
        height    = button_height,
        title     = GetKeyLabel(cfg),
        default   = cfg.default,
        initial   = pending_keys[cfg],
        OnSet     = function(key) pending_keys[cfg] = key end,
        OnChanged = function()
            if parent.MakeDirty then parent:MakeDirty() end
        end,
    }))
    self[BUTTON_NAME]:SetPosition(x + label_width + 15 + button_width / 2, 0)

    -- Fields expected by Klei's OptionsScreen:RefreshControls() / OnControlMapped()
    self.controlId, self.control = 0, {}
    self.changed_image = { Show = function() end, Hide = function() end }
    self.binding_btn = { SetText = function() end }

    self.focus_forward = self[BUTTON_NAME]
end)

local SectionHeader = Class(Widget, function(self, title)
    Widget._ctor(self, tostring(modname) .. ":HSKeyBindHeader")
    self.txt = self:AddChild(Text(G.HEADERFONT, 32, title, C.GOLD_SELECTED))
    self.txt:SetPosition(-60, 0)

    self.bg = self:AddChild(TEMPLATES.ListItemBackground(700, 48))
    self.bg:SetImageNormalColour(0, 0, 0, 0)
    self.bg:SetImageFocusColour(0, 0, 0, 0)
    self.bg:SetPosition(-60, 0)
    self.bg:SetScale(1.025, 1)

    self.controlId, self.control = 0, {}
    self.changed_image = { Show = function() end, Hide = function() end }
    self.binding_btn = { SetText = function() end }
end)

AddClassPostConstruct("screens/redux/optionsscreen", function(self)
    local list = self.kb_controllist
    if not (list and list.items and #kb_configs > 0) then return end

    local items = list.items
    local header_title = L4(
        "HyperSmooth Pro 高刷与光影",
        "HyperSmooth Pro 240FPS",
        "HyperSmooth Pro 240FPS・光影",
        "HyperSmooth Pro 240FPS · 라이팅"
    )
    items[#items + 1] = list:AddChild(SectionHeader(header_title))
    for i = 1, #kb_configs do
        local cfg = kb_configs[i]
        pending_keys[cfg] = NormalizeKey(GetModConfigData(cfg.name, true))
        items[#items + 1] = list:AddChild(BindEntry(self, cfg))
    end
    list:SetList(items, true)

    -- Chain instance-level Reset Controls cleanly (coexists safely with liolok & other mods!)
    local orig_LoadDefaultControls = self.LoadDefaultControls
    if type(orig_LoadDefaultControls) == "function" then
        self.LoadDefaultControls = function(scr, ...)
            if scr.kb_controllist and scr.kb_controllist.items then
                for _, widget in ipairs(scr.kb_controllist.items) do
                    local btn = widget and widget[BUTTON_NAME]
                    if btn then btn:Set(btn.default) end
                end
            end
            return orig_LoadDefaultControls(scr, ...)
        end
    end

    -- Chain instance-level Save cleanly -> applies live & persists to KnownModIndex!
    local orig_Save = self.Save
    if type(orig_Save) == "function" then
        self.Save = function(scr, ...)
            for cfg, key in pairs(pending_keys) do
                local norm = NormalizeKey(key)
                if type(HS_ApplyKeyBind) == "function" then
                    HS_ApplyKeyBind(cfg.name, RawKeyCode(norm))
                end
                if G.KnownModIndex and G.KnownModIndex.SetConfigurationOption then
                    G.KnownModIndex:SetConfigurationOption(modname, cfg.name, norm)
                end
            end
            if G.KnownModIndex and G.KnownModIndex.SaveConfigurationOptions then
                G.KnownModIndex:SaveConfigurationOptions(function() end, modname, modinfo.configuration_options, true)
            end
            return orig_Save(scr, ...)
        end
    end
end)
