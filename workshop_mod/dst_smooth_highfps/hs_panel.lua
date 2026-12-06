-- HyperSmooth Pure Performance Edition: Obsidian & Warm Brass Atelier Sidebar Panel
-- Zero visual/shader/grading clutter; focused purely on FPS, smoothness, input latency, and diagnostics.

local G = GLOBAL
local pcall = G.pcall
local rawget = G.rawget
local type = G.type
local pairs = G.pairs
local math = G.math
local string = G.string
local table = G.table
local tonumber = G.tonumber
local tostring = G.tostring
local Widget = G.require "widgets/widget"
local Image = G.require "widgets/image"
local Text = G.require "widgets/text"
local ImageButton = G.require "widgets/imagebutton"
local WHITE = "images/global.xml"
local WHITE_TEX = "square.tex"
local HS_UI_ATLAS = "images/hs_ui_atlas.xml"
local FONT_UI = G.BODYTEXTFONT or G.UIFONT or G.BODYFONT or G.BUTTONFONT
local FONT_NUM = G.NUMBERFONT or FONT_UI

local panel_root = nil
local panel_visible = false
local panel_refresh_fn = nil
local panel_telemetry_fn = nil

local function IsChineseLocale()
    local api = rawget(G, "HS_PanelApi") or HS_PanelApi
    if type(api) == "table" and type(api.GetSnapshot) == "function" then
        local ok, snap = pcall(api.GetSnapshot)
        if ok and type(snap) == "table" and snap.ui_zh ~= nil then
            return snap.ui_zh == true
        end
    end
    local loc = rawget(G, "LanguageTranslator")
    local dl = (type(loc) == "table" and type(loc.defaultlang) == "string") and loc.defaultlang or nil
    if dl == "zh" or dl == "zhr" or dl == "zht" then return true end
    if dl and #dl > 0 then return false end
    local fnLoc = rawget(G, "GetCurrentLocale")
    local l = (type(fnLoc) == "function") and fnLoc() or rawget(G, "locale")
    return (l == "zh" or l == "zhr" or l == "zht")
end

local function CreatePurePanel(parent_hud)
    local api = rawget(G, "HS_PanelApi") or HS_PanelApi
    if type(api) ~= "table" then return nil end
    local is_zh = IsChineseLocale()

    -- Outer anchor uses SCALEMODE_PROPORTIONAL (720p virtual space) so 1080p/2K/4K stay crisp and legible.
    local root = parent_hud:AddChild(Widget("HyperSmooth_PurePanel"))
    root:SetHAnchor(G.ANCHOR_RIGHT)
    root:SetVAnchor(G.ANCHOR_MIDDLE)
    if G.SCALEMODE_PROPORTIONAL and root.SetScaleMode then
        root:SetScaleMode(G.SCALEMODE_PROPORTIONAL)
    end
    root:Hide()

    local W, H = 466, 640
    local BASE_SCALE = 0.84
    local panel = root:AddChild(Widget("HyperSmooth_PurePanelBody"))

    local function ApplyPanelScale(user_scale)
        local u = tonumber(user_scale) or 1.0
        if u < 0.75 then u = 0.75 end
        if u > 1.50 then u = 1.50 end
        local sc = BASE_SCALE * u
        panel:SetScale(sc, sc, 1)
        panel:SetPosition(-((W * 0.5 + 16) * sc), 0, 0)
    end
    ApplyPanelScale(api.GetPanelScale and api.GetPanelScale() or 1.0)

    -- Obsidian & Warm Brass Atelier UI Primitives (Fail-Closed to global square.tex)
    local function NewAtlasImg(p, tex, x, y, w, h, r, g, b, a, block)
        local ok, img = pcall(Image, HS_UI_ATLAS, tex)
        if not (ok and img) then
            img = Image(WHITE, WHITE_TEX)
        end
        img = p:AddChild(img)
        if w and h then img:ScaleToSize(w, h) end
        img:SetPosition(x, y, 0)
        if r then img:SetTint(r, g, b, a or 1.0) end
        if not block and img.SetClickable then img:SetClickable(false) end
        return img
    end

    local function NewImage(p, x, y, w, h, r, g, b, a, block)
        local img = p:AddChild(Image(WHITE, WHITE_TEX))
        img:ScaleToSize(w, h)
        img:SetPosition(x, y, 0)
        img:SetTint(r, g, b, a)
        if not block and img.SetClickable then img:SetClickable(false) end
        return img
    end

    local function NewNineSlice(p, prefix, c, x, y, w, h, r, g, b, a, block)
        local rn = p:AddChild(Widget("HS_9S_" .. prefix))
        rn:SetPosition(x, y, 0)
        local mw = math.max(1, w - 2 * c)
        local mh = math.max(1, h - 2 * c)
        local hw, hh = w * 0.5, h * 0.5
        local parts = {
            NewAtlasImg(rn, prefix .. "_tl.tex", -hw + c * 0.5,  hh - c * 0.5, c,  c,  r, g, b, a, block),
            NewAtlasImg(rn, prefix .. "_t.tex",  0,              hh - c * 0.5, mw, c,  r, g, b, a, block),
            NewAtlasImg(rn, prefix .. "_tr.tex",  hw - c * 0.5,  hh - c * 0.5, c,  c,  r, g, b, a, block),
            NewAtlasImg(rn, prefix .. "_l.tex",  -hw + c * 0.5,  0,            c,  mh, r, g, b, a, block),
            NewAtlasImg(rn, prefix .. "_c.tex",  0,              0,            mw, mh, r, g, b, a, block),
            NewAtlasImg(rn, prefix .. "_r.tex",   hw - c * 0.5,  0,            c,  mh, r, g, b, a, block),
            NewAtlasImg(rn, prefix .. "_bl.tex", -hw + c * 0.5, -hh + c * 0.5, c,  c,  r, g, b, a, block),
            NewAtlasImg(rn, prefix .. "_b.tex",  0,             -hh + c * 0.5, mw, c,  r, g, b, a, block),
            NewAtlasImg(rn, prefix .. "_br.tex",  hw - c * 0.5, -hh + c * 0.5, c,  c,  r, g, b, a, block),
        }
        return {
            root = rn, parts = parts,
            SetTint = function(self, tr, tg, tb, ta)
                for i = 1, 9 do self.parts[i]:SetTint(tr, tg, tb, ta) end
            end,
        }
    end

    local function NewPill(p, x, y, w, h, r, g, b, a, block, small)
        local rp = p:AddChild(Widget("HS_Pill"))
        rp:SetPosition(x, y, 0)
        local prefix = small and "pill_sm" or "pill"
        local cap = math.min(w * 0.45, math.max(5, h * (small and 0.36 or 0.38)))
        local cw = math.max(1, w - 2 * cap)
        local lx = -(cw * 0.5 + cap * 0.5)
        local rx =  (cw * 0.5 + cap * 0.5)
        local pl = NewAtlasImg(rp, prefix .. "_l.tex", lx, 0, cap, h, r, g, b, a, block)
        local pc = NewAtlasImg(rp, prefix .. "_c.tex", 0,  0, cw,  h, r, g, b, a, block)
        local pr = NewAtlasImg(rp, prefix .. "_r.tex", rx, 0, cap, h, r, g, b, a, block)
        return {
            root = rp, l = pl, c = pc, r = pr,
            SetTint = function(self, tr, tg, tb, ta)
                self.l:SetTint(tr, tg, tb, ta)
                self.c:SetTint(tr, tg, tb, ta)
                self.r:SetTint(tr, tg, tb, ta)
            end,
        }
    end

    local function NewText(p, sz, str, x, y, w, h, align, r, g, b, a, font)
        local t = p:AddChild(Text(font or FONT_UI, sz))
        t:SetPosition(x, y, 0)
        if w and h and t.SetRegionSize then t:SetRegionSize(w, h) end
        if align and t.SetHAlign then t:SetHAlign(align) end
        t:SetColour(r or 1, g or 1, b or 1, a or 1)
        t:SetString(str or "")
        if t.SetClickable then t:SetClickable(false) end
        return t
    end

    local function NewButton(p, x, y, w, h, label, sz, onclick, font)
        local btn = p:AddChild(ImageButton(WHITE, WHITE_TEX, WHITE_TEX, WHITE_TEX, WHITE_TEX, WHITE_TEX))
        btn:SetPosition(x, y, 0)
        btn:ForceImageSize(w, h)
        if btn.SetImageNormalColour then btn:SetImageNormalColour(0, 0, 0, 0) end
        if btn.SetImageFocusColour then btn:SetImageFocusColour(0.98, 0.88, 0.62, 0.10) end
        if btn.SetImageSelectedColour then btn:SetImageSelectedColour(0.98, 0.88, 0.62, 0.16) end
        if btn.SetImageDownColour then btn:SetImageDownColour(0.98, 0.88, 0.62, 0.06) end
        if label then
            btn:SetFont(font or FONT_UI)
            btn:SetTextSize(sz or 16)
            btn:SetText(label)
            btn:SetTextColour(0.94, 0.96, 1.0, 1.0)
            btn:SetTextFocusColour(1.0, 0.96, 0.74, 1.0)
        end
        if onclick then btn:SetOnClick(onclick) end
        return btn
    end

    -- 240Hz Animated Capsule Switch
    local sw_anim = {}
    local function MakeSwitch(p, x, y)
        local sw_obj = { x = x, y = y, cur = 0, target = 0, init = false }
        sw_obj.track = NewAtlasImg(p, "pill_track.tex", x, y, 36, 18, 0.22, 0.25, 0.33, 0.96)
        sw_obj.knob = NewAtlasImg(p, "pill_knob.tex", x - 9, y, 14, 14, 0.70, 0.74, 0.82, 1.0)
        sw_anim[#sw_anim + 1] = sw_obj
        return sw_obj
    end

    local function ApplySwitchVisual(sw_obj, t)
        local kx = sw_obj.x - 9 + 18 * t
        sw_obj.knob:SetPosition(kx, sw_obj.y, 0)
        local tr = 0.22 + (0.14 - 0.22) * t
        local tg = 0.25 + (0.68 - 0.25) * t
        local tb = 0.33 + (0.58 - 0.33) * t
        sw_obj.track:SetTint(tr, tg, tb, 0.98)
        local kr = 0.70 + (1.00 - 0.70) * t
        local kg = 0.74 + (0.99 - 0.74) * t
        local kb = 0.82 + (0.96 - 0.82) * t
        sw_obj.knob:SetTint(kr, kg, kb, 1.0)
    end

    local function SetSwitch(sw_obj, on)
        if not sw_obj then return end
        local tgt = on and 1 or 0
        sw_obj.target = tgt
        if not sw_obj.init then
            sw_obj.cur = tgt
            sw_obj.init = true
            ApplySwitchVisual(sw_obj, tgt)
        end
    end

    local prev_OnUpdate = root.OnUpdate
    root.OnUpdate = function(self, dt)
        if prev_OnUpdate then prev_OnUpdate(self, dt) end
        if not panel_visible then return end
        local step = math.min(1.0, (dt or 0.016) * 18.0)
        for i = 1, #sw_anim do
            local sw = sw_anim[i]
            local diff = sw.target - sw.cur
            if math.abs(diff) > 0.004 then
                sw.cur = sw.cur + diff * step
                ApplySwitchVisual(sw, sw.cur)
            elseif sw.cur ~= sw.target then
                sw.cur = sw.target
                ApplySwitchVisual(sw, sw.cur)
            end
        end
    end
    if root.StartUpdating then root:StartUpdating() end

    -- Outer Obsidian & Warm Brass Frame
    NewNineSlice(panel, "sh9", 18, 0, -4, W + 30, H + 30, 0.0, 0.0, 0.0, 0.65)
    NewNineSlice(panel, "r12", 12, 0, 0, W, H, 0.055, 0.062, 0.088, 0.97, true)
    NewAtlasImg(panel, "grad_v.tex", 0, H * 0.5 - 28, W - 4, 52, 0.14, 0.16, 0.22, 0.68)
    NewNineSlice(panel, "rim12", 12, 0, 0, W + 2, H + 2, 0.90, 0.72, 0.38, 0.78)
    NewAtlasImg(panel, "divider_fade.tex", 0, H * 0.5 - 56, W - 18, 2, 0.95, 0.74, 0.36, 0.80)

    -- Header Brand + Fixed Non-Overlapping Subtitle + QQ Pill + Vector Close
    NewAtlasImg(panel, "ico_spark.tex", -W * 0.5 + 21, H * 0.5 - 21, 14, 14, 0.98, 0.80, 0.40, 1.0)
    local title_t = NewText(panel, 20, is_zh and "HyperSmooth 纯净版" or "HyperSmooth Pure",
        -W * 0.5 + 141, H * 0.5 - 21, 216, 26, G.ANCHOR_LEFT, 0.98, 0.84, 0.48, 1.0)
    local sub_t = NewText(panel, 12, is_zh and "纯血超帧丝滑 · 零画质接管" or "Pure 240FPS · Zero Visual Hooks",
        -W * 0.5 + 131, H * 0.5 - 41, 218, 18, G.ANCHOR_LEFT, 0.66, 0.76, 0.88, 0.96)

    local QQ_GROUP = "978808336"
    local qq_flash, qq_flash_t = 0, 0
    local DoRefresh

    local qq_bg = NewPill(panel, 116, H * 0.5 - 31, 138, 22, 0.11, 0.15, 0.22, 0.94, false, true)
    NewAtlasImg(panel, "ico_copy.tex", 58, H * 0.5 - 31, 10, 10, 0.74, 0.88, 1.0, 0.92)
    local qq_btn = NewButton(panel, 122, H * 0.5 - 31, 126, 22, "QQ: " .. QQ_GROUP, 13, function()
        local fnClip = rawget(G, "HyperSmooth_SetClipboard")
        local copied = false
        if type(fnClip) == "function" then
            local okc, res = pcall(fnClip, QQ_GROUP)
            copied = okc and (res ~= false)
        end
        qq_flash = copied and 1 or 2
        local fnNow = rawget(G, "GetTimeRealSeconds")
        qq_flash_t = (type(fnNow) == "function") and fnNow() or 0
        if DoRefresh then DoRefresh() end
    end, FONT_NUM)
    qq_btn:SetTextColour(0.80, 0.90, 1.0, 0.98)

    NewPill(panel, W * 0.5 - 22, H * 0.5 - 31, 26, 22, 0.22, 0.10, 0.12, 0.92, false, true)
    NewAtlasImg(panel, "ico_close.tex", W * 0.5 - 22, H * 0.5 - 31, 11, 11, 0.98, 0.62, 0.62, 1.0)
    local close_btn = NewButton(panel, W * 0.5 - 22, H * 0.5 - 31, 28, 22, nil, nil, function()
        if type(HS_TogglePanel) == "function" then HS_TogglePanel(false) end
    end)

    -- Live Telemetry Status Strip
    local st_bg = NewPill(panel, 0, 236, W - 24, 40, 0.04, 0.11, 0.09, 0.90, false, false)
    local st1 = NewText(panel, 15, "", 0, 245, W - 36, 20, nil, 0.58, 1.0, 0.76, 0.98, FONT_NUM)
    local st2 = NewText(panel, 13, "", 0, 227, W - 36, 18, nil, 0.76, 0.88, 0.96, 0.95)

    -- Helper: Minimalist Atelier Section Header
    local sec_hdrs = {}
    local function AddSectionLabel(y, zh, en)
        local t = NewText(panel, 12, is_zh and zh or en, -W * 0.5 + 126, y, 226, 18, G.ANCHOR_LEFT, 0.92, 0.76, 0.42, 0.96)
        NewAtlasImg(panel, "divider_fade.tex", 112, y, 206, 1, 0.88, 0.72, 0.38, 0.38)
        sec_hdrs[#sec_hdrs + 1] = { t = t, zh = zh, en = en }
    end

    -- Section 1: Core Engine Toggles & Performance HUD
    AddSectionLabel(204, "核心超帧与低延迟引擎", "CORE ENGINE & LATENCY")

    local toggle_rows = {}
    local function AddToggle(y, zh, en, get_fn, click_fn)
        NewPill(panel, 0, y, W - 24, 29, 0.085, 0.100, 0.142, 0.92, false, true)
        local lbl = NewText(panel, 16, is_zh and zh or en, -W * 0.5 + 148, y, 266, 22, G.ANCHOR_LEFT, 0.92, 0.95, 0.99, 1.0)
        local sw_obj = MakeSwitch(panel, W * 0.5 - 40, y)
        NewButton(panel, 0, y, W - 24, 29, nil, nil, function()
            click_fn()
            if DoRefresh then DoRefresh() end
        end)
        toggle_rows[#toggle_rows + 1] = { lbl = lbl, zh = zh, en = en, sw = sw_obj, get = get_fn }
    end

    AddToggle(180, "240Hz 全场景骨骼/镜头补帧", "240Hz Full-Scene Interpolation",
        function(s) return s.skeletal == true end,
        function() if api.ToggleSkeletal then api.ToggleSkeletal() end end)

    AddToggle(147, "硬件 1 帧低延迟 & 急甩防漏", "1-Frame Reflex & Click Rescue",
        function(s) return s.low_latency == true end,
        function() if api.ToggleLowLatency then api.ToggleLowLatency() end end)

    AddToggle(114, "双屏防甩出鼠标锁", "Dual-Monitor Cursor Lock",
        function(s) return s.clip_cursor == true end,
        function() if api.ToggleClipCursor then api.ToggleClipCursor() end end)

    -- Performance HUD Cycle Row
    NewPill(panel, 0, 81, W - 24, 29, 0.085, 0.100, 0.142, 0.92, false, true)
    local hud_lbl = NewText(panel, 16, is_zh and "右上角性能显示" or "Performance HUD", -W * 0.5 + 148, 81, 266, 22, G.ANCHOR_LEFT, 0.92, 0.95, 0.99, 1.0)
    NewPill(panel, W * 0.5 - 58, 81, 86, 21, 0.10, 0.18, 0.24, 0.94, false, true)
    local hud_val = NewText(panel, 14, "", W * 0.5 - 58, 81, 82, 20, nil, 0.64, 0.94, 1.0, 1.0)
    NewButton(panel, 0, 81, W - 24, 29, nil, nil, function()
        if api.CycleHudMode then api.CycleHudMode() end
        if DoRefresh then DoRefresh() end
    end)

    -- Section 2: Motion Feel Steppers + Live Damping + Panel Scale
    AddSectionLabel(54, "丝滑手感与缩放（点数值重置）", "MOTION FEEL & SCALE")

    local step_rows = {}
    local function AddStepper(y, key, zh, en, step_v, fmt, mult, min_v, max_v)
        NewPill(panel, 0, y, W - 24, 27, 0.085, 0.100, 0.142, 0.92, false, true)
        local lbl = NewText(panel, 15, is_zh and zh or en, -W * 0.5 + 114, y, 198, 22, G.ANCHOR_LEFT, 0.90, 0.94, 0.98, 1.0)

        -- Mini progress bar rail between label and -/val/+
        local bar_x0, bar_w = -10, 74
        local bar_cx = bar_x0 + bar_w * 0.5
        NewAtlasImg(panel, "rail_l.tex", bar_x0 + 2, y, 4, 4, 0.04, 0.05, 0.08, 1.0)
        NewAtlasImg(panel, "rail_c.tex", bar_cx, y, bar_w - 8, 4, 0.04, 0.05, 0.08, 1.0)
        NewAtlasImg(panel, "rail_r.tex", bar_x0 + bar_w - 2, y, 4, 4, 0.04, 0.05, 0.08, 1.0)
        local fill = NewImage(panel, bar_x0 + 0.5, y, 1, 3, 0.16, 0.72, 0.60, 0.96)
        local knob = NewAtlasImg(panel, "slider_knob.tex", bar_x0, y, 10, 10, 0.98, 0.88, 0.62, 1.0)

        NewPill(panel, 92, y, 24, 21, 0.15, 0.18, 0.25, 0.96, false, true)
        local mb = NewButton(panel, 92, y, 24, 21, "-", 16, function()
            if api.StepTune then api.StepTune(key, -step_v) end
            if DoRefresh then DoRefresh() end
        end, FONT_NUM)
        mb:SetTextColour(1.0, 0.88, 0.62, 1.0)

        NewPill(panel, 141, y, 64, 21, 0.055, 0.075, 0.11, 0.95, false, true)
        local val_t = NewText(panel, 14, "", 141, y, 60, 20, nil, 0.98, 0.86, 0.48, 1.0, FONT_NUM)
        NewButton(panel, 141, y, 64, 21, nil, nil, function()
            if api.ResetTuneField then api.ResetTuneField(key) end
            if DoRefresh then DoRefresh() end
        end)

        NewPill(panel, 190, y, 24, 21, 0.15, 0.18, 0.25, 0.96, false, true)
        local pb = NewButton(panel, 190, y, 24, 21, "+", 16, function()
            if api.StepTune then api.StepTune(key, step_v) end
            if DoRefresh then DoRefresh() end
        end, FONT_NUM)
        pb:SetTextColour(1.0, 0.88, 0.62, 1.0)

        step_rows[#step_rows + 1] = {
            y = y, key = key, lbl = lbl, zh = zh, en = en, val = val_t, fmt = fmt, mult = mult,
            min_v = min_v, max_v = max_v, bar_x0 = bar_x0, bar_w = bar_w, fill = fill, knob = knob,
        }
    end

    AddStepper(30,  "anim_spline",    "骨骼样条曲线平滑度", "Skeleton Spline Smooth",  0.05, "%.0f%%",  100, 0.00, 1.00)
    AddStepper(-1,  "anim_crossfade", "动作切换过渡时长",   "Clip Crossfade Time",     5.0,  "%.0fms",  1,   0.0,  150.0)
    AddStepper(-32, "walk_damping",   "走路微抖阻尼",       "Walk Micro-Jitter Damp",  0.05, "%.0f%%",  100, 0.00, 1.50)
    AddStepper(-63, "camera_damping", "镜头平滑阻尼",       "Camera Follow Smooth",    0.05, "%.0f%%",  100, 0.00, 1.50)

    -- Panel Size Custom Scale Row
    NewPill(panel, 0, -94, W - 24, 27, 0.085, 0.100, 0.142, 0.92, false, true)
    local scale_lbl = NewText(panel, 15, is_zh and "面板显示大小" or "Panel Display Scale", -W * 0.5 + 114, -94, 198, 22, G.ANCHOR_LEFT, 0.90, 0.94, 0.98, 1.0)
    local sc_x0, sc_w = -10, 74
    NewAtlasImg(panel, "rail_l.tex", sc_x0 + 2, -94, 4, 4, 0.04, 0.05, 0.08, 1.0)
    NewAtlasImg(panel, "rail_c.tex", sc_x0 + sc_w * 0.5, -94, sc_w - 8, 4, 0.04, 0.05, 0.08, 1.0)
    NewAtlasImg(panel, "rail_r.tex", sc_x0 + sc_w - 2, -94, 4, 4, 0.04, 0.05, 0.08, 1.0)
    local sc_fill = NewImage(panel, sc_x0 + 0.5, -94, 1, 3, 0.24, 0.78, 0.92, 0.96)
    local sc_knob = NewAtlasImg(panel, "slider_knob.tex", sc_x0, -94, 10, 10, 0.80, 0.96, 1.0, 1.0)
    NewPill(panel, 92, -94, 24, 21, 0.15, 0.18, 0.25, 0.96, false, true)
    local smb = NewButton(panel, 92, -94, 24, 21, "-", 16, function()
        if api.StepPanelScale then api.StepPanelScale(-0.05) end
        if DoRefresh then DoRefresh() end
    end, FONT_NUM)
    smb:SetTextColour(1.0, 0.88, 0.62, 1.0)
    NewPill(panel, 141, -94, 64, 21, 0.055, 0.075, 0.11, 0.95, false, true)
    local scale_val = NewText(panel, 14, "100%", 141, -94, 60, 20, nil, 0.62, 0.94, 1.0, 1.0, FONT_NUM)
    NewButton(panel, 141, -94, 64, 21, nil, nil, function()
        if api.ResetPanelScale then api.ResetPanelScale() end
        if DoRefresh then DoRefresh() end
    end)
    NewPill(panel, 190, -94, 24, 21, 0.15, 0.18, 0.25, 0.96, false, true)
    local spb = NewButton(panel, 190, -94, 24, 21, "+", 16, function()
        if api.StepPanelScale then api.StepPanelScale(0.05) end
        if DoRefresh then DoRefresh() end
    end, FONT_NUM)
    spb:SetTextColour(1.0, 0.88, 0.62, 1.0)

    -- Section 3: Hardware Tier Segmented Selector
    local hw_lbl = NewText(panel, 15, is_zh and "硬件调度档位" or "Hardware Tier", -W * 0.5 + 68, -132, 112, 22, G.ANCHOR_LEFT, 0.90, 0.82, 0.62, 0.98)
    NewPill(panel, 63, -132, 316, 30, 0.04, 0.05, 0.075, 0.94, false, false)
    local hw_defs = {
        { id = 0, zh = "省电低配", en = "Low Spec" },
        { id = 1, zh = "均衡标准", en = "Balanced" },
        { id = 2, zh = "高端解放", en = "Unleashed" },
    }
    local hw_btns = {}
    for i = 1, 3 do
        local d = hw_defs[i]
        local bx = -40 + (i - 1) * 103
        local bg = NewPill(panel, bx, -132, 98, 24, 0.11, 0.13, 0.18, 0.95, false, true)
        local btn = NewButton(panel, bx, -132, 98, 24, is_zh and d.zh or d.en, 14, function()
            if api.SetHardwareTier then api.SetHardwareTier(d.id) end
            if DoRefresh then DoRefresh() end
        end)
        hw_btns[d.id] = { bg = bg, btn = btn, zh = d.zh, en = d.en }
    end

    -- Section 4: Mod Culprit Profiler Card
    NewNineSlice(panel, "r12", 10, 0, -232, W - 24, 152, 0.042, 0.052, 0.074, 0.94)
    NewNineSlice(panel, "rim12", 10, 0, -232, W - 24, 152, 0.42, 0.54, 0.70, 0.26)
    local prof_title = NewText(panel, 15, is_zh and "模组卡顿定位诊断 (c_hsprof)" or "Mod Lag Profiler (c_hsprof)",
        -W * 0.5 + 144, -172, 256, 22, G.ANCHOR_LEFT, 0.74, 0.92, 1.0, 1.0)
    local prof_bg = NewPill(panel, W * 0.5 - 76, -172, 114, 24, 0.12, 0.28, 0.36, 0.96, false, true)
    local prof_btn = NewButton(panel, W * 0.5 - 76, -172, 114, 24, is_zh and "采样 3 秒" or "Scan 3s", 14, function()
        if api.StartModProfiler then api.StartModProfiler(3) end
        if DoRefresh then DoRefresh() end
    end)
    NewAtlasImg(panel, "divider_fade.tex", 0, -188, W - 44, 1, 0.45, 0.68, 0.84, 0.34)
    local prof_body = NewText(panel, 14, "", 0, -248, W - 46, 108, G.ANCHOR_LEFT, 0.86, 0.91, 0.97, 0.96)
    if prof_body.SetVAlign then prof_body:SetVAlign(G.ANCHOR_TOP) end

    local function RefreshTelemetry()
        local snap = api.GetSnapshot and api.GetSnapshot() or {}
        local zh_now = (snap.ui_zh ~= nil) and (snap.ui_zh == true) or IsChineseLocale()
        local fps_str = (snap.avg_fps and snap.avg_fps > 0) and string.format("%.0f FPS  ·  1%% Low %.0f", snap.avg_fps, snap.low1_fps or snap.avg_fps) or "FPS: --"
        local ping_str = (snap.net_connected and (snap.ping_avg or -1) >= 0) and string.format("  |  Ping %dms", math.floor(snap.ping_avg + 0.5)) or ""
        st1:SetString(fps_str .. ping_str)

        local ver = tostring(snap.dll_ver or snap.expected_dll_ver or "2.9.10")
        if snap.dll_status == "ok" then
            st_bg:SetTint(0.04, 0.13, 0.10, 0.90)
            st2:SetColour(0.52, 1.0, 0.72, 0.98)
            st2:SetString(zh_now and ("● 纯净原生引擎已连接 v" .. ver) or ("● Pure Native Engine v" .. ver))
        else
            st_bg:SetTint(0.20, 0.12, 0.04, 0.90)
            st2:SetColour(1.0, 0.84, 0.48, 1.0)
            st2:SetString(zh_now and "● 未检测到 bin64/dinput8.dll（纯 Lua 减负运行中）" or "● bin64/dinput8.dll not found (Lua-only mode)")
        end

        if qq_flash > 0 then
            local fnNow = rawget(G, "GetTimeRealSeconds")
            local now_t = (type(fnNow) == "function") and fnNow() or 0
            if (now_t - qq_flash_t) > 2.2 then qq_flash = 0 end
        end
        if qq_flash == 1 then
            qq_bg:SetTint(0.11, 0.30, 0.22, 0.96)
            qq_btn:SetText(zh_now and "已复制群号!" or "Copied QQ!")
            qq_btn:SetTextColour(0.56, 1.0, 0.76, 1.0)
        else
            qq_bg:SetTint(0.11, 0.15, 0.22, 0.94)
            qq_btn:SetText("QQ: " .. QQ_GROUP)
            qq_btn:SetTextColour(0.80, 0.90, 1.0, 0.98)
        end

        local pst = api.GetModProfilerState and api.GetModProfilerState() or nil
        if type(pst) == "table" and pst.running then
            prof_bg:SetTint(0.32, 0.24, 0.10, 0.96)
            prof_btn:SetText(zh_now and "采样中..." or "Scanning...")
            prof_body:SetString(zh_now and "正在采样 Lua 热点，请正常操作游戏..." or "Sampling Lua hotspots...")
        elseif type(pst) == "table" and type(pst.top_mods) == "table" and (#pst.top_mods > 0 or (tonumber(pst.total) or 0) > 0) then
            prof_bg:SetTint(0.12, 0.28, 0.36, 0.96)
            prof_btn:SetText(zh_now and "再次采样 3 秒" or "Scan Again")
            local lines = {}
            lines[#lines + 1] = zh_now
                and string.format("采样 %.1fs (%d样本) 耗时 Top:", tonumber(pst.elapsed) or 0, tonumber(pst.total) or 0)
                or string.format("Scan %.1fs (%d samples) Top Mods:", tonumber(pst.elapsed) or 0, tonumber(pst.total) or 0)
            local n_mods = math.min(4, #pst.top_mods)
            for i = 1, n_mods do
                local m = pst.top_mods[i]
                if type(m) == "table" then
                    lines[#lines + 1] = string.format("%d. %5.1f%% (%d) %s", i, tonumber(m.pct) or 0, tonumber(m.count) or 0, tostring(m.name or "?"))
                end
            end
            if #pst.top_mods == 0 then
                lines[#lines + 1] = zh_now and "暂无模组耗时热点" or "No mod hotspots captured"
            end
            prof_body:SetString(table.concat(lines, "\n"))
        else
            prof_bg:SetTint(0.12, 0.28, 0.36, 0.96)
            prof_btn:SetText(zh_now and "采样 3 秒" or "Scan 3s")
            prof_body:SetString(zh_now and "遇到掉帧卡顿时点击右侧按钮采样 3 秒，可找出耗时最高的模组。" or "Click Scan 3s to pinpoint which mod is causing Lua frame drops.")
        end
    end

    DoRefresh = function()
        local snap = api.GetSnapshot and api.GetSnapshot() or {}
        local zh_now = (snap.ui_zh ~= nil) and (snap.ui_zh == true) or IsChineseLocale()
        local cur_scale = tonumber(snap.panel_scale) or (api.GetPanelScale and api.GetPanelScale()) or 1.0
        ApplyPanelScale(cur_scale)
        scale_lbl:SetString(zh_now and "面板显示大小" or "Panel Display Scale")
        scale_val:SetString(string.format("%.0f%%", cur_scale * 100))
        local sf = (cur_scale - 0.75) / 0.75
        if sf < 0 then sf = 0 elseif sf > 1 then sf = 1 end
        local sfw = math.max(1, sf * sc_w)
        sc_fill:ScaleToSize(sfw, 3)
        sc_fill:SetPosition(sc_x0 + sfw * 0.5, -94, 0)
        sc_knob:SetPosition(sc_x0 + sfw, -94, 0)

        title_t:SetString(zh_now and "HyperSmooth 纯净版" or "HyperSmooth Pure")
        sub_t:SetString(zh_now and "纯血超帧丝滑 · 零画质接管" or "Pure 240FPS · Zero Visual Hooks")
        hw_lbl:SetString(zh_now and "硬件调度档位" or "Hardware Tier")
        prof_title:SetString(zh_now and "模组卡顿定位诊断 (c_hsprof)" or "Mod Lag Profiler (c_hsprof)")
        for i = 1, #sec_hdrs do
            sec_hdrs[i].t:SetString(zh_now and sec_hdrs[i].zh or sec_hdrs[i].en)
        end

        for i = 1, #toggle_rows do
            local tr = toggle_rows[i]
            tr.lbl:SetString(zh_now and tr.zh or tr.en)
            SetSwitch(tr.sw, tr.get(snap))
        end

        hud_lbl:SetString(zh_now and "右上角性能显示" or "Performance HUD")
        local hm = snap.hud_mode or "simple"
        local hstr = (snap.hud_show == false) and (zh_now and "隐藏" or "Hidden")
            or (hm == "detail" and (zh_now and "详细" or "Detailed") or (zh_now and "简洁" or "Compact"))
        hud_val:SetString(hstr)

        local tune = snap.tune or {}
        for i = 1, #step_rows do
            local sr = step_rows[i]
            sr.lbl:SetString(zh_now and sr.zh or sr.en)
            local v = tonumber(tune[sr.key]) or 0
            sr.val:SetString(string.format(sr.fmt, v * sr.mult))
            local span = (sr.max_v - sr.min_v)
            local frac = (span > 0) and ((v - sr.min_v) / span) or 0
            if frac < 0 then frac = 0 elseif frac > 1 then frac = 1 end
            local fw = math.max(1, frac * sr.bar_w)
            sr.fill:ScaleToSize(fw, 3)
            sr.fill:SetPosition(sr.bar_x0 + fw * 0.5, sr.y, 0)
            sr.knob:SetPosition(sr.bar_x0 + fw, sr.y, 0)
        end

        local cur_tier = tonumber(snap.hardware_tier) or 1
        for tid, hb in pairs(hw_btns) do
            hb.btn:SetText(zh_now and hb.zh or hb.en)
            if tid == cur_tier then
                hb.bg:SetTint(0.16, 0.44, 0.36, 0.98)
                hb.btn:SetTextColour(0.96, 1.0, 0.92, 1.0)
            else
                hb.bg:SetTint(0.11, 0.13, 0.18, 0.95)
                hb.btn:SetTextColour(0.76, 0.82, 0.90, 0.96)
            end
        end

        RefreshTelemetry()
    end

    panel_refresh_fn = DoRefresh
    panel_telemetry_fn = RefreshTelemetry
    DoRefresh()
    return root
end

function HS_TogglePanel(force_state)
    local hud = nil
    if G.ThePlayer and G.ThePlayer.HUD then
        hud = G.ThePlayer.HUD
    elseif G.TheFrontEnd and G.TheFrontEnd.GetActiveScreen then
        local scr = G.TheFrontEnd:GetActiveScreen()
        if scr and scr.name == "HUD" then hud = scr end
    end
    if not hud then
        if G.print then
            G.print("[HyperSmooth] Live panel can only be opened in-game (enter a world first).")
        end
        return false
    end
    if not (panel_root and panel_root.inst and panel_root.inst:IsValid()) then
        local ok, built = pcall(CreatePurePanel, hud)
        if not (ok and built) then
            if G.print then G.print("[HyperSmooth] ERROR: Panel build failed: " .. tostring(built)) end
            return false
        end
        panel_root = built
        panel_visible = false
    end
    if force_state == nil then
        panel_visible = not panel_visible
    else
        panel_visible = force_state and true or false
    end
    if panel_visible then
        if panel_refresh_fn then pcall(panel_refresh_fn) end
        panel_root:Show()
        panel_root:MoveToFront()
    else
        panel_root:Hide()
    end
    return panel_visible
end

function HS_PanelTickTelemetry()
    if panel_visible and panel_root and panel_root.inst and panel_root.inst:IsValid() and panel_telemetry_fn then
        pcall(panel_telemetry_fn)
    end
end

function HS_PanelNotifySync()
    if panel_visible and panel_root and panel_root.inst and panel_root.inst:IsValid() and panel_refresh_fn then
        pcall(panel_refresh_fn)
    end
end

G.rawset(G, "c_hsmenu", function(on)
    local vis = HS_TogglePanel(on)
    if G.print then
        local ui_zh = IsChineseLocale()
        G.print(ui_zh
            and ("[HyperSmooth] 纯净性能设置面板 -> " .. (vis and "已打开" or "已关闭"))
            or ("[HyperSmooth] Pure Performance Panel -> " .. (vis and "OPEN" or "CLOSED")))
    end
end)
