-- HyperSmooth Pure Performance Edition: Clean In-Game Sidebar Panel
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

    local W, H = 456, 568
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

    local function NewImage(p, x, y, w, h, r, g, b, a, block)
        local img = p:AddChild(Image(WHITE, WHITE_TEX))
        img:SetSize(w, h)
        img:SetPosition(x, y, 0)
        img:SetTint(r, g, b, a)
        if not block and img.SetClickable then img:SetClickable(false) end
        return img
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
        if btn.SetImageFocusColour then btn:SetImageFocusColour(1, 1, 1, 0.12) end
        if btn.SetImageSelectedColour then btn:SetImageSelectedColour(1, 1, 1, 0.18) end
        if btn.SetImageDownColour then btn:SetImageDownColour(1, 1, 1, 0.08) end
        if label then
            btn:SetFont(font or FONT_UI)
            btn:SetTextSize(sz or 17)
            btn:SetText(label)
            btn:SetTextColour(0.94, 0.96, 1.0, 1.0)
            btn:SetTextFocusColour(1.0, 0.96, 0.74, 1.0)
        end
        if onclick then btn:SetOnClick(onclick) end
        return btn
    end

    local function MakeSwitch(p, x, y)
        local sw_obj = { x = x, y = y }
        sw_obj.track = NewImage(p, x, y, 38, 18, 0.22, 0.24, 0.30, 0.95)
        sw_obj.knob = NewImage(p, x - 9, y, 13, 13, 0.66, 0.69, 0.75, 1.0)
        return sw_obj
    end

    local function SetSwitch(sw_obj, on)
        if not sw_obj then return end
        if on then
            sw_obj.track:SetTint(0.14, 0.64, 0.56, 0.98)
            sw_obj.knob:SetTint(1.0, 1.0, 1.0, 1.0)
            sw_obj.knob:SetPosition(sw_obj.x + 9, sw_obj.y, 0)
        else
            sw_obj.track:SetTint(0.22, 0.24, 0.30, 0.95)
            sw_obj.knob:SetTint(0.66, 0.69, 0.75, 1.0)
            sw_obj.knob:SetPosition(sw_obj.x - 9, sw_obj.y, 0)
        end
    end

    -- Frame
    NewImage(panel, 0, 0, W + 4, H + 4, 0.95, 0.74, 0.36, 0.55)
    NewImage(panel, 0, 0, W, H, 0.046, 0.054, 0.074, 0.96, true)
    NewImage(panel, 0, H * 0.5 - 24, W, 48, 0.078, 0.092, 0.130, 0.99)
    NewImage(panel, 0, H * 0.5 - 48, W, 2, 0.95, 0.74, 0.36, 0.85)

    local title_t = NewText(panel, 23, is_zh and "HyperSmooth 纯净版" or "HyperSmooth Pure", -W * 0.5 + 122, H * 0.5 - 16, 224, 28, G.ANCHOR_LEFT, 0.98, 0.82, 0.44, 1.0)
    local sub_t = NewText(panel, 15, is_zh and "纯血超帧丝滑 · 零画质接管" or "Pure FPS & Motion · Zero Visual Hooks", -W * 0.5 + 122, H * 0.5 - 36, 224, 20, G.ANCHOR_LEFT, 0.68, 0.76, 0.86, 0.96)

    local QQ_GROUP = "978808336"
    local qq_flash, qq_flash_t = 0, 0
    local DoRefresh

    local qq_btn = NewButton(panel, W * 0.5 - 110, H * 0.5 - 36, 196, 20, "QQ: " .. QQ_GROUP, 15, function()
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
    end)

    local close_btn = NewButton(panel, W * 0.5 - 22, H * 0.5 - 17, 34, 24, "X", 20, function()
        if type(HS_TogglePanel) == "function" then HS_TogglePanel(false) end
    end, FONT_NUM)
    close_btn:SetTextColour(0.95, 0.55, 0.55, 1.0)
    close_btn:SetTextFocusColour(1.0, 0.78, 0.78, 1.0)

    -- Status strip
    local st_bg = NewImage(panel, 0, 210, W - 24, 38, 0.035, 0.045, 0.065, 0.84)
    local st1 = NewText(panel, 16, "", 0, 219, W - 32, 20, nil, 0.52, 1.0, 0.70, 0.98)
    local st2 = NewText(panel, 15, "", 0, 200, W - 32, 18, nil, 0.74, 0.86, 0.96, 0.95)

    -- Toggles
    local toggle_rows = {}
    local function AddToggle(y, zh, en, get_fn, click_fn)
        NewImage(panel, 0, y, W - 24, 32, 0.08, 0.095, 0.13, 0.92)
        local lbl = NewText(panel, 18, is_zh and zh or en, -W * 0.5 + 144, y, 260, 24, G.ANCHOR_LEFT, 0.92, 0.95, 0.99, 1.0)
        local sw_obj = MakeSwitch(panel, W * 0.5 - 42, y)
        NewButton(panel, 0, y, W - 24, 32, nil, nil, function()
            click_fn()
            if DoRefresh then DoRefresh() end
        end)
        toggle_rows[#toggle_rows + 1] = { lbl = lbl, zh = zh, en = en, sw = sw_obj, get = get_fn }
    end

    AddToggle(169, "240Hz 全场景骨骼/镜头补帧", "240Hz Full-Scene Interpolation",
        function(s) return s.skeletal == true end,
        function() if api.ToggleSkeletal then api.ToggleSkeletal() end end)

    AddToggle(133, "硬件 1 帧低延迟 & 急甩防漏", "1-Frame Reflex & Click Rescue",
        function(s) return s.low_latency == true end,
        function() if api.ToggleLowLatency then api.ToggleLowLatency() end end)

    AddToggle(97, "双屏防甩出鼠标锁", "Dual-Monitor Cursor Lock",
        function(s) return s.clip_cursor == true end,
        function() if api.ToggleClipCursor then api.ToggleClipCursor() end end)

    -- HUD mode row
    NewImage(panel, 0, 61, W - 24, 32, 0.08, 0.095, 0.13, 0.92)
    local hud_lbl = NewText(panel, 18, is_zh and "右上角性能显示" or "Performance HUD", -W * 0.5 + 144, 61, 240, 24, G.ANCHOR_LEFT, 0.92, 0.95, 0.99, 1.0)
    local hud_val = NewText(panel, 16, "", W * 0.5 - 80, 61, 128, 24, G.ANCHOR_RIGHT, 0.62, 0.92, 1.0, 1.0)
    NewButton(panel, 0, 61, W - 24, 32, nil, nil, function()
        if api.CycleHudMode then api.CycleHudMode() end
        if DoRefresh then DoRefresh() end
    end)

    -- Animation Feel Steppers (anim_spline, anim_crossfade)
    local step_rows = {}
    local function AddStepper(y, key, zh, en, step_v, fmt, mult)
        NewImage(panel, 0, y, W - 24, 32, 0.08, 0.095, 0.13, 0.92)
        local lbl = NewText(panel, 17, is_zh and zh or en, -W * 0.5 + 128, y, 224, 24, G.ANCHOR_LEFT, 0.90, 0.94, 0.98, 1.0)
        NewImage(panel, 88, y, 28, 24, 0.14, 0.16, 0.22, 0.95)
        NewButton(panel, 88, y, 28, 24, "-", 18, function()
            if api.StepTune then api.StepTune(key, -step_v) end
            if DoRefresh then DoRefresh() end
        end, FONT_NUM)
        local val_t = NewText(panel, 16, "", 138, y, 68, 24, nil, 0.98, 0.86, 0.48, 1.0, FONT_NUM)
        NewButton(panel, 138, y, 68, 24, nil, nil, function()
            if api.ResetTuneField then api.ResetTuneField(key) end
            if DoRefresh then DoRefresh() end
        end)
        NewImage(panel, 188, y, 28, 24, 0.14, 0.16, 0.22, 0.95)
        NewButton(panel, 188, y, 28, 24, "+", 18, function()
            if api.StepTune then api.StepTune(key, step_v) end
            if DoRefresh then DoRefresh() end
        end, FONT_NUM)
        step_rows[#step_rows + 1] = { key = key, lbl = lbl, zh = zh, en = en, val = val_t, fmt = fmt, mult = mult }
    end

    AddStepper(25, "anim_spline", "骨骼样条曲线平滑度", "Skeleton Spline Smoothness", 0.05, "%.0f%%", 100)
    AddStepper(-11, "anim_crossfade", "动作切换过渡时长", "Clip Crossfade Duration", 5.0, "%.0fms", 1)

    -- Panel Size Custom Scale Row
    NewImage(panel, 0, -47, W - 24, 32, 0.08, 0.095, 0.13, 0.92)
    local scale_lbl = NewText(panel, 17, is_zh and "面板显示大小 (点数值重置)" or "Panel Size (Click to Reset)", -W * 0.5 + 128, -47, 224, 24, G.ANCHOR_LEFT, 0.90, 0.94, 0.98, 1.0)
    NewImage(panel, 88, -47, 28, 24, 0.14, 0.16, 0.22, 0.95)
    NewButton(panel, 88, -47, 28, 24, "-", 18, function()
        if api.StepPanelScale then api.StepPanelScale(-0.05) end
        if DoRefresh then DoRefresh() end
    end, FONT_NUM)
    local scale_val = NewText(panel, 16, "100%", 138, -47, 68, 24, nil, 0.62, 0.94, 1.0, 1.0, FONT_NUM)
    NewButton(panel, 138, -47, 68, 24, nil, nil, function()
        if api.ResetPanelScale then api.ResetPanelScale() end
        if DoRefresh then DoRefresh() end
    end)
    NewImage(panel, 188, -47, 28, 24, 0.14, 0.16, 0.22, 0.95)
    NewButton(panel, 188, -47, 28, 24, "+", 18, function()
        if api.StepPanelScale then api.StepPanelScale(0.05) end
        if DoRefresh then DoRefresh() end
    end, FONT_NUM)

    -- Hardware Tier Strip
    local hw_lbl = NewText(panel, 16, is_zh and "硬件调度档位" or "Hardware Tier", -W * 0.5 + 64, -85, 108, 22, G.ANCHOR_LEFT, 0.86, 0.91, 0.98, 0.98)
    local hw_defs = {
        { id = 0, zh = "省电低配", en = "Low Spec" },
        { id = 1, zh = "均衡标准", en = "Balanced" },
        { id = 2, zh = "高端解放", en = "Unleashed" },
    }
    local hw_btns = {}
    for i = 1, 3 do
        local d = hw_defs[i]
        local bx = -44 + (i - 1) * 104
        local bg = NewImage(panel, bx, -85, 98, 26, 0.12, 0.14, 0.19, 0.95)
        local btn = NewButton(panel, bx, -85, 98, 26, is_zh and d.zh or d.en, 15, function()
            if api.SetHardwareTier then api.SetHardwareTier(d.id) end
            if DoRefresh then DoRefresh() end
        end)
        hw_btns[d.id] = { bg = bg, btn = btn, zh = d.zh, en = d.en }
    end

    -- Mod Culprit Profiler Box
    NewImage(panel, 0, -190, W - 24, 168, 0.055, 0.068, 0.092, 0.94)
    local prof_title = NewText(panel, 16, is_zh and "模组卡顿定位诊断 (c_hsprof)" or "Mod Lag Profiler (c_hsprof)", -W * 0.5 + 132, -122, 240, 22, G.ANCHOR_LEFT, 0.72, 0.92, 1.0, 1.0)
    local prof_bg = NewImage(panel, W * 0.5 - 78, -122, 124, 24, 0.14, 0.28, 0.36, 0.95)
    local prof_btn = NewButton(panel, W * 0.5 - 78, -122, 124, 24, is_zh and "采样 3 秒" or "Scan 3s", 15, function()
        if api.StartModProfiler then api.StartModProfiler(3) end
        if DoRefresh then DoRefresh() end
    end)
    local prof_body = NewText(panel, 15, "", 0, -202, W - 40, 126, G.ANCHOR_LEFT, 0.88, 0.92, 0.97, 0.96)
    if prof_body.SetVAlign then prof_body:SetVAlign(G.ANCHOR_TOP) end

    local function RefreshTelemetry()
        local snap = api.GetSnapshot and api.GetSnapshot() or {}
        local zh_now = (snap.ui_zh ~= nil) and (snap.ui_zh == true) or IsChineseLocale()
        local fps_str = (snap.avg_fps and snap.avg_fps > 0) and string.format("%.0f FPS (1%% Low %.0f)", snap.avg_fps, snap.low1_fps or snap.avg_fps) or "FPS: --"
        local ping_str = (snap.net_connected and (snap.ping_avg or -1) >= 0) and string.format("  |  Ping %dms", math.floor(snap.ping_avg + 0.5)) or ""
        st1:SetString(fps_str .. ping_str)

        local ver = tostring(snap.dll_ver or snap.expected_dll_ver or "2.9.7")
        if snap.dll_status == "ok" then
            st_bg:SetTint(0.04, 0.12, 0.09, 0.86)
            st2:SetColour(0.50, 1.0, 0.68, 0.96)
            st2:SetString(zh_now and ("● 纯净原生引擎已连接 v" .. ver) or ("● Pure Native Engine v" .. ver))
        else
            st_bg:SetTint(0.20, 0.11, 0.04, 0.88)
            st2:SetColour(1.0, 0.82, 0.48, 1.0)
            st2:SetString(zh_now and "● 未检测到 bin64/dinput8.dll（纯 Lua 减负运行中）" or "● bin64/dinput8.dll not found (Lua-only mode)")
        end

        if qq_flash > 0 then
            local fnNow = rawget(G, "GetTimeRealSeconds")
            local now_t = (type(fnNow) == "function") and fnNow() or 0
            if (now_t - qq_flash_t) > 2.2 then qq_flash = 0 end
        end
        if qq_flash == 1 then
            qq_btn:SetText(zh_now and ("已复制 QQ 群: " .. QQ_GROUP) or ("Copied QQ: " .. QQ_GROUP))
        else
            qq_btn:SetText((zh_now and "反馈QQ群: " or "QQ Group: ") .. QQ_GROUP)
        end

        local pst = api.GetModProfilerState and api.GetModProfilerState() or nil
        if type(pst) == "table" and pst.running then
            prof_bg:SetTint(0.32, 0.24, 0.10, 0.95)
            prof_btn:SetText(zh_now and "采样中..." or "Scanning...")
            prof_body:SetString(zh_now and "正在采样 Lua 热点，请正常操作游戏..." or "Sampling Lua hotspots...")
        elseif type(pst) == "table" and type(pst.top_mods) == "table" and (#pst.top_mods > 0 or (tonumber(pst.total) or 0) > 0) then
            prof_bg:SetTint(0.14, 0.28, 0.36, 0.95)
            prof_btn:SetText(zh_now and "再次采样 3 秒" or "Scan 3s Again")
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
            prof_bg:SetTint(0.14, 0.28, 0.36, 0.95)
            prof_btn:SetText(zh_now and "采样 3 秒" or "Scan 3s")
            prof_body:SetString(zh_now and "遇到掉帧卡顿时点击右侧按钮采样 3 秒，可找出耗时最高的模组。" or "Click Scan 3s to pinpoint which mod is causing Lua frame drops.")
        end
    end

    DoRefresh = function()
        local snap = api.GetSnapshot and api.GetSnapshot() or {}
        local zh_now = (snap.ui_zh ~= nil) and (snap.ui_zh == true) or IsChineseLocale()
        local cur_scale = tonumber(snap.panel_scale) or (api.GetPanelScale and api.GetPanelScale()) or 1.0
        ApplyPanelScale(cur_scale)
        scale_lbl:SetString(zh_now and "面板显示大小 (点数值重置)" or "Panel Size (Click to Reset)")
        scale_val:SetString(string.format("%.0f%%", cur_scale * 100))

        title_t:SetString(zh_now and "HyperSmooth 纯净版" or "HyperSmooth Pure")
        sub_t:SetString(zh_now and "纯血超帧丝滑 · 零画质接管" or "Pure FPS & Motion · Zero Visual Hooks")
        hw_lbl:SetString(zh_now and "硬件调度档位" or "Hardware Tier")
        prof_title:SetString(zh_now and "模组卡顿定位诊断 (c_hsprof)" or "Mod Lag Profiler (c_hsprof)")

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
        end

        local cur_tier = tonumber(snap.hardware_tier) or 1
        for tid, hb in pairs(hw_btns) do
            hb.btn:SetText(zh_now and hb.zh or hb.en)
            if tid == cur_tier then
                hb.bg:SetTint(0.18, 0.42, 0.34, 0.98)
            else
                hb.bg:SetTint(0.12, 0.14, 0.19, 0.95)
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
