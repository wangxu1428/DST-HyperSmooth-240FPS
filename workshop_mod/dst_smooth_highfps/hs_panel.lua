-- =============================================================================
-- HyperSmooth v2.8.0 Complete 7-Tab In-Game Live Visual & Lighting Studio Panel
--   - Right-docked translucent overlay inside PlayerHUD (never pauses world or
--     blocks center viewport: walk, zoom & preview 0ms live changes on the fly!)
--   - 7-Tab 100% Parameter-Driven Studio: 10 Master Toggles + 3 Engine Switches
--     + 3 Player Self-Save Custom Slots (A/B/C) + All 73 Live Studio Controls
--   - Pure core DST widgets (images/global.xml + images/global_redux.xml)
-- =============================================================================

local G = GLOBAL
local pcall = G.pcall
local rawget = G.rawget
local type = G.type
local tonumber = G.tonumber
local tostring = G.tostring
local pairs = G.pairs
local ipairs = G.ipairs
local string = G.string
local math = G.math
local table = G.table

local ok_req, Widget, Image, ImageButton, Text = pcall(function()
    return G.require("widgets/widget"),
           G.require("widgets/image"),
           G.require("widgets/imagebutton"),
           G.require("widgets/text")
end)
if not (ok_req and Widget and Image and ImageButton and Text) then
    return
end
local ok_te, TextEdit = pcall(function()
    return G.require("widgets/textedit")
end)
if not ok_te then TextEdit = nil end

local panel_root = nil
local panel_visible = false
local panel_refresh_fn = nil
local panel_release_focus_fn = nil
local panel_telemetry_fn = nil
local panel_ui_mode = "simple"

local function GetUiLang()
    if type(HS_GetUiLang) == "function" then
        local ok, l = pcall(HS_GetUiLang)
        if ok and (l == "zh" or l == "en" or l == "ja" or l == "ko") then
            return l
        end
    end
    if type(HS_Locale) == "table" and type(HS_Locale.DetectGameLang) == "function" then
        local ok, l = pcall(HS_Locale.DetectGameLang, G)
        if ok and (l == "zh" or l == "en" or l == "ja" or l == "ko") then
            return l
        end
    end
    if type(HS_IsUiZh) == "function" then
        return (HS_IsUiZh() == true) and "zh" or "en"
    end
    local lt = G.LanguageTranslator
    if type(lt) == "table" and type(lt.defaultlang) == "string" and #lt.defaultlang > 0 then
        local dl = lt.defaultlang
        if dl == "zh" or dl == "zhr" or dl == "zht" then
            return "zh"
        elseif dl == "ja" or dl == "jp" then
            return "ja"
        elseif dl == "ko" or dl == "kr" then
            return "ko"
        elseif dl ~= "en" then
            return "en"
        end
    end
    local opt_str = G.STRINGS and G.STRINGS.UI and G.STRINGS.UI.OPTIONS
    if type(opt_str) == "table" and type(opt_str.ENABLED) == "string" then
        if opt_str.ENABLED == "启用" or opt_str.ENABLED == "啟用" then
            return "zh"
        end
    end
    return "en"
end

local function ResolveSnapLang(snap)
    local l = (type(snap) == "table") and snap.ui_lang or nil
    if l == "zh" or l == "en" or l == "ja" or l == "ko" then
        return l
    end
    return GetUiLang()
end

local function TrLang(lang, zh, en, ja, ko)
    if type(HS_Locale) == "table" and type(HS_Locale.Tr) == "function" then
        return HS_Locale.Tr(lang, zh, en, ja, ko)
    end
    return (lang == "zh") and (zh or en or "") or (en or zh or "")
end

local function TrFmtLang(lang, zh_fmt, en_fmt, ...)
    if type(HS_Locale) == "table" and type(HS_Locale.TrFmt) == "function" then
        return HS_Locale.TrFmt(lang, zh_fmt, en_fmt, ...)
    end
    local fmt = (lang == "zh") and (zh_fmt or en_fmt or "") or (en_fmt or zh_fmt or "")
    local ok, res = pcall(string.format, fmt, ...)
    return ok and res or tostring(fmt)
end

local function CreateLiveCustomizerPanel(hud)
    local api = HS_PanelApi
    if type(api) ~= "table" or not hud or not hud.AddChild then
        return nil
    end
    local FONT_BODY = G.BODYTEXTFONT or G.UIFONT or G.NUMBERFONT
    local FONT_NUM  = G.NUMBERFONT or FONT_BODY

    local root = hud:AddChild(Widget("HyperSmoothLivePanel"))
    root:SetHAnchor(G.ANCHOR_RIGHT)
    root:SetVAnchor(G.ANCHOR_MIDDLE)
    if G.SCALEMODE_PROPORTIONAL and root.SetScaleMode then
        root:SetScaleMode(G.SCALEMODE_PROPORTIONAL)
    end
    root:Hide()

    local W, H = 436, 684
    -- Position inner child container inside SCALEMODE_PROPORTIONAL anchor so offsets use
    -- resolution-independent virtual 720p units instead of unscaled raw screen pixels.
    local panel = root:AddChild(Widget("HyperSmoothLivePanelBody"))
    local function ApplyPanelScale(user_scale)
        local sc = tonumber(user_scale) or 1.00
        if sc < 0.75 then sc = 0.75 elseif sc > 1.50 then sc = 1.50 end
        if panel.SetScale then panel:SetScale(sc, sc, 1) end
        panel:SetPosition(-((W * 0.5 + 26) * sc), -4, 0)
    end
    ApplyPanelScale(type(api.GetPanelScale) == "function" and api.GetPanelScale() or 1.00)

    -- All shared widget registries live in tables to stay far below Lua 5.1's 200-local / 60-upvalue limits.
    local UI = { lang_now = GetUiLang(), info = nil, pro_chrome = {}, sw_anim = {} }
    UI.zh_now = (UI.lang_now == "zh")
    local function T(zh, en, ja, ko)
        return TrLang(UI.lang_now, zh, en, ja, ko)
    end
    UI.ApplyPanelScale = ApplyPanelScale
    local pages = {}
    local ApplyMode = nil
    UI.panel = panel
    UI.pages = pages
    UI.text_edits = {}
    UI.hw_groups = {}
    UI.clarity_groups = {}
    UI.clarity_meta = nil
    UI.gi_groups = {}
    UI.gi_meta = nil
    UI.clarity_str_lbl = nil
    UI.clarity_str_val = nil
    UI.clarity_str_fill = nil
    UI.clarity_str_minus = nil
    UI.clarity_str_plus = nil
    UI.clarity_str_track_x0 = nil
    UI.slot_lbls = {}
    UI.L = {
        W = W, H = H,
        full_w = W - 24,            -- 412 ([-206, +206])
        pro_cx = -6,                -- Pro viewport row/header center X
        pro_w = W - 38,             -- 398 ([-205, +193], leaves room for right scrollbar)
        sb_x = 202,                 -- Right-edge scrollbar center X ([+195, +209])
        pro_view_top = 176,         -- 5px below category tabs bottom (+181)
        pro_view_bot = -246,        -- 422px viewport; 5px above Reset Button top (-251)
        pro_view_bot_no_rst = -269, -- Used on tabs without a page reset button (System)
        reset_y = -261, reset_h = 20, -- [-271, -251]
        desc_y = -306, desc_h = 58,   -- [-335, -277] (6px below reset, 7px above bottom)
    }

    -- ------------------------------------------------------------------------
    -- ------------------------------------------------------------------------
    -- Obsidian & Warm Brass Atelier UI Primitive Engine (100% Fail-Closed!)
    --   * Loads 4x-supersampled custom sprites from images/hs_ui_atlas.xml
    --   * Gracefully falls back to images/global.xml square.tex if unavailable
    -- ------------------------------------------------------------------------
    local HS_UI_ATLAS = "images/hs_ui_atlas.xml"
    local function NewAtlasImg(parent, tex, x, y, w, h, r, g, b, a, clickable)
        local ok, im = pcall(Image, HS_UI_ATLAS, tex)
        if not (ok and im) then
            im = Image("images/global.xml", "square.tex")
        end
        im = parent:AddChild(im)
        if w and h then im:ScaleToSize(w, h) end
        im:SetPosition(x, y, 0)
        if r then im:SetTint(r, g, b, a or 1.0) end
        if not clickable and type(im.SetClickable) == "function" then
            im:SetClickable(false)
        end
        return im
    end

    local function NewImage(parent, x, y, w, h, r, g, b, a, clickable)
        local im = parent:AddChild(Image("images/global.xml", "square.tex"))
        im:ScaleToSize(w, h)
        im:SetPosition(x, y, 0)
        im:SetTint(r, g, b, a)
        -- Decorative images must never swallow clicks or focus unless explicitly requested (panel backdrop).
        if not clickable and type(im.SetClickable) == "function" then
            im:SetClickable(false)
        end
        return im
    end

    local function NewNineSlice(parent, prefix, c, x, y, w, h, r, g, b, a, clickable)
        local root_n = parent:AddChild(Widget("HS_9S_" .. prefix))
        root_n:SetPosition(x, y, 0)
        if not clickable and type(root_n.SetClickable) == "function" then
            root_n:SetClickable(false)
        end
        local mw = math.max(1, w - 2 * c)
        local mh = math.max(1, h - 2 * c)
        local hw, hh = w * 0.5, h * 0.5
        local parts = {
            NewAtlasImg(root_n, prefix .. "_tl.tex", -hw + c * 0.5,  hh - c * 0.5, c,  c,  r, g, b, a, clickable),
            NewAtlasImg(root_n, prefix .. "_t.tex",  0,              hh - c * 0.5, mw, c,  r, g, b, a, clickable),
            NewAtlasImg(root_n, prefix .. "_tr.tex",  hw - c * 0.5,  hh - c * 0.5, c,  c,  r, g, b, a, clickable),
            NewAtlasImg(root_n, prefix .. "_l.tex",  -hw + c * 0.5,  0,            c,  mh, r, g, b, a, clickable),
            NewAtlasImg(root_n, prefix .. "_c.tex",  0,              0,            mw, mh, r, g, b, a, clickable),
            NewAtlasImg(root_n, prefix .. "_r.tex",   hw - c * 0.5,  0,            c,  mh, r, g, b, a, clickable),
            NewAtlasImg(root_n, prefix .. "_bl.tex", -hw + c * 0.5, -hh + c * 0.5, c,  c,  r, g, b, a, clickable),
            NewAtlasImg(root_n, prefix .. "_b.tex",  0,             -hh + c * 0.5, mw, c,  r, g, b, a, clickable),
            NewAtlasImg(root_n, prefix .. "_br.tex",  hw - c * 0.5, -hh + c * 0.5, c,  c,  r, g, b, a, clickable),
        }
        return {
            root = root_n, parts = parts, _clickable = (clickable == true),
            SetClickable = function(self, v)
                self._clickable = (v ~= false)
                if type(self.root.SetClickable) == "function" then self.root:SetClickable(self._clickable) end
                for i = 1, 9 do
                    if type(self.parts[i].SetClickable) == "function" then self.parts[i]:SetClickable(self._clickable) end
                end
            end,
            SetTint = function(self, tr, tg, tb, ta)
                for i = 1, 9 do self.parts[i]:SetTint(tr, tg, tb, ta) end
            end,
            Show = function(self) self.root:Show() end,
            Hide = function(self) self.root:Hide() end,
            SetPosition = function(self, px, py, pz) self.root:SetPosition(px, py, pz or 0) end,
        }
    end

    local function NewPill(parent, x, y, w, h, r, g, b, a, clickable, small)
        local root_p = parent:AddChild(Widget("HS_Pill"))
        root_p:SetPosition(x, y, 0)
        if not clickable and type(root_p.SetClickable) == "function" then
            root_p:SetClickable(false)
        end
        local prefix = small and "pill_sm" or "pill"
        local cap = math.min(w * 0.45, math.max(5, h * (small and 0.36 or 0.38)))
        local cw = math.max(1, w - 2 * cap)
        local lx = -(cw * 0.5 + cap * 0.5)
        local rx =  (cw * 0.5 + cap * 0.5)
        local pl = NewAtlasImg(root_p, prefix .. "_l.tex", lx, 0, cap, h, r, g, b, a, clickable)
        local pc = NewAtlasImg(root_p, prefix .. "_c.tex", 0,  0, cw,  h, r, g, b, a, clickable)
        local pr = NewAtlasImg(root_p, prefix .. "_r.tex", rx, 0, cap, h, r, g, b, a, clickable)
        return {
            root = root_p, l = pl, c = pc, r = pr, _clickable = (clickable == true),
            SetClickable = function(self, v)
                self._clickable = (v ~= false)
                if type(self.root.SetClickable) == "function" then self.root:SetClickable(self._clickable) end
                if type(self.l.SetClickable) == "function" then self.l:SetClickable(self._clickable) end
                if type(self.c.SetClickable) == "function" then self.c:SetClickable(self._clickable) end
                if type(self.r.SetClickable) == "function" then self.r:SetClickable(self._clickable) end
            end,
            SetTint = function(self, tr, tg, tb, ta)
                self.l:SetTint(tr, tg, tb, ta)
                self.c:SetTint(tr, tg, tb, ta)
                self.r:SetTint(tr, tg, tb, ta)
            end,
            Show = function(self) self.root:Show() end,
            Hide = function(self) self.root:Hide() end,
            SetPosition = function(self, px, py, pz) self.root:SetPosition(px, py, pz or 0) end,
        }
    end

    local function NewPillRim(parent, x, y, w, h, r, g, b, a)
        local root_p = parent:AddChild(Widget("HS_PillRim"))
        root_p:SetPosition(x, y, 0)
        if type(root_p.SetClickable) == "function" then
            root_p:SetClickable(false)
        end
        local cap = math.min(w * 0.45, math.max(6, h * 0.38))
        local cw = math.max(1, w - 2 * cap)
        local lx = -(cw * 0.5 + cap * 0.5)
        local rx =  (cw * 0.5 + cap * 0.5)
        local pl = NewAtlasImg(root_p, "pill_rim_l.tex", lx, 0, cap, h, r, g, b, a, false)
        local pc = NewAtlasImg(root_p, "pill_rim_c.tex", 0,  0, cw,  h, r, g, b, a, false)
        local pr = NewAtlasImg(root_p, "pill_rim_r.tex", rx, 0, cap, h, r, g, b, a, false)
        return {
            root = root_p, l = pl, c = pc, r = pr, _clickable = false,
            SetTint = function(self, tr, tg, tb, ta)
                self.l:SetTint(tr, tg, tb, ta)
                self.c:SetTint(tr, tg, tb, ta)
                self.r:SetTint(tr, tg, tb, ta)
            end,
            Show = function(self) self.root:Show() end,
            Hide = function(self) self.root:Hide() end,
        }
    end

    local function NewText(parent, size, str, x, y, w, h, align, r, g, b, a, font)
        local t = parent:AddChild(Text(font or FONT_BODY, size, str or ""))
        if w then t:SetRegionSize(w, h or (size + 6)) end
        if align then t:SetHAlign(align) end
        t:SetPosition(x, y, 0)
        if r then t:SetColour(r, g, b, a or 1.0) end
        t:SetClickable(false)
        return t
    end

    -- Chained focus handlers (a widget can have several listeners: hover glow + description bar ...)
    local function OnFocus(w, gainfn, losefn)
        if w == nil or type(w.SetOnGainFocus) ~= "function" then return end
        local lst = rawget(w, "_hs_focus")
        if lst == nil then
            lst = { gain = {}, lose = {} }
            G.rawset(w, "_hs_focus", lst)
            w:SetOnGainFocus(function()
                for i = 1, #lst.gain do lst.gain[i]() end
            end)
            if type(w.SetOnLoseFocus) == "function" then
                w:SetOnLoseFocus(function()
                    for i = 1, #lst.lose do lst.lose[i]() end
                end)
            end
        end
        if gainfn then lst.gain[#lst.gain + 1] = gainfn end
        if losefn then lst.lose[#lst.lose + 1] = losefn end
    end

    -- Hover glow + press flash overlay (animated by the root OnUpdate; never touched by state refresh)
    UI.fx_active = {}
    local function FxKick(fx) UI.fx_active[fx] = true end
    local function PressFX(btn)
        local fx = rawget(btn, "_hs_fx")
        if fx then
            fx.press = 1.0
            FxKick(fx)
        end
    end

    local function NewButton(parent, x, y, w, h, str, size, onclick, font, nofx)
        local fx = nil
        if not nofx then
            fx = { hover = 0.0, hover_t = 0.0, press = 0.0 }
            fx.img = NewPill(parent, x, y, w, h, 0.96, 0.86, 0.62, 0.0, false, h <= 22)
        end
        local btn = parent:AddChild(ImageButton("images/global_redux.xml", "blank.tex", "spinner_focus.tex"))
        btn.scale_on_focus = false
        btn.move_on_click = false
        btn:ForceImageSize(w, h)
        btn:SetPosition(x, y, 0)
        if str ~= nil then
            btn:SetText(str)
            btn:SetTextSize(size or 14)
            btn:SetFont(font or FONT_BODY)
        end
        if fx then
            G.rawset(btn, "_hs_fx", fx)
            OnFocus(btn,
                function() fx.hover_t = 1.0; FxKick(fx) end,
                function() fx.hover_t = 0.0; FxKick(fx) end)
        end
        if onclick then
            btn:SetOnClick(function()
                if UI.ReleaseTextFocus then UI.ReleaseTextFocus(false) end
                if fx then fx.press = 1.0; FxKick(fx) end
                onclick()
            end)
        end
        return btn
    end

    local function DoRefresh()
        if panel_refresh_fn then panel_refresh_fn() end
    end

    -- Plain-language text wrapper (CJK = 1 unit, ASCII = 0.52 unit; breaks EN at spaces)
    local function WrapText(s, max_units, max_lines)
        if type(s) ~= "string" or s == "" then return "" end
        local lines, cur, cur_u, last_sp = {}, {}, 0.0, nil
        local function Flush()
            lines[#lines + 1] = table.concat(cur)
            cur, cur_u, last_sp = {}, 0.0, nil
        end
        for ch in string.gmatch(s, "[%z\1-\127\194-\244][\128-\191]*") do
            local u = (#ch == 1) and 0.52 or 1.0
            if ch == "\n" then
                Flush()
            else
                if cur_u + u > max_units then
                    if ch ~= " " and last_sp ~= nil then
                        local carry = {}
                        for j = last_sp + 1, #cur do carry[#carry + 1] = cur[j] end
                        for j = #cur, last_sp, -1 do cur[j] = nil end
                        Flush()
                        cur = carry
                        for j = 1, #cur do cur_u = cur_u + ((#cur[j] == 1) and 0.52 or 1.0) end
                    else
                        Flush()
                    end
                end
                if not (ch == " " and #cur == 0) then
                    cur[#cur + 1] = ch
                    cur_u = cur_u + u
                    if ch == " " then last_sp = #cur end
                end
            end
        end
        if #cur > 0 then Flush() end
        if max_lines and #lines > max_lines then
            lines[max_lines] = lines[max_lines] .. "..."
            for j = #lines, max_lines + 1, -1 do lines[j] = nil end
        end
        return table.concat(lines, "\n")
    end
    UI.WrapText = WrapText

    -- True rounded capsule switch with 240Hz smooth ease-out sliding & Slate<->Jade color blend
    local function PaintSwitchVisual(sw, p)
        local tr = 0.18 + (0.12 - 0.18) * p
        local tg = 0.21 + (0.68 - 0.21) * p
        local tb = 0.28 + (0.56 - 0.28) * p
        sw.track:SetTint(tr, tg, tb, 0.96)
        local kr = 0.72 + (1.00 - 0.72) * p
        local kg = 0.76 + (1.00 - 0.76) * p
        local kb = 0.82 + (1.00 - 0.82) * p
        sw.knob:SetTint(kr, kg, kb, 1.0)
        sw.knob:SetPosition(sw.x - 9 + 18 * p, sw.y, 0)
    end
    local function MakeSwitch(parent, x, y)
        local sw = { x = x, y = y, pos = 0.0, target = 0.0, inited = false }
        sw.track = NewAtlasImg(parent, "pill_track.tex", x, y, 38, 18, 0.18, 0.21, 0.28, 0.96)
        sw.knob  = NewAtlasImg(parent, "pill_knob.tex",  x - 9, y, 16, 16, 0.74, 0.78, 0.84, 1.0)
        return sw
    end
    local function SetSwitch(sw, on)
        if not sw then return end
        local tgt = on and 1.0 or 0.0
        sw.target = tgt
        if not sw.inited then
            sw.inited = true
            sw.pos = tgt
            PaintSwitchVisual(sw, tgt)
            return
        end
        if math.abs(sw.pos - tgt) > 0.005 then
            UI.sw_anim[sw] = true
        else
            sw.pos = tgt
            PaintSwitchVisual(sw, tgt)
        end
    end

    -- ------------------------------------------------------------------------
    -- Frame: Obsidian & Warm Brass Atelier shell (soft 9-slice shadow, 12px rounded obsidian glass,
    --        subtle top header sheen, crisp 1px warm-brass rim, tapered gold hairline)
    -- ------------------------------------------------------------------------
    NewNineSlice(panel, "sh9", 18, 0, -2, W + 30, H + 30, 0.0, 0.0, 0.0, 0.62, false)
    UI.panel_bg = NewNineSlice(panel, "r12", 12, 0, 0, W, H, 0.052, 0.064, 0.088, 0.96, true)
    NewAtlasImg(panel, "grad_v.tex", 0, H * 0.5 - 28, W - 12, 54, 0.26, 0.34, 0.48, 0.14, false)
    NewNineSlice(panel, "rim12", 12, 0, 0, W, H, 0.90, 0.72, 0.36, 0.42, false)
    NewAtlasImg(panel, "divider_fade.tex", 0, H * 0.5 - 46, W - 20, 2, 0.92, 0.74, 0.38, 0.78, false)

    NewAtlasImg(panel, "ico_spark.tex", -W * 0.5 + 22, H * 0.5 - 17, 16, 16, 0.95, 0.76, 0.38, 0.96, false)
    UI.title = NewText(panel, 21, T("HyperSmooth 专业版", "HyperSmooth Pro"), -W * 0.5 + 144, H * 0.5 - 16, 220, 28, G.ANCHOR_LEFT, 0.97, 0.82, 0.48, 1.0)
    UI.subtitle = NewText(panel, 13, "", -W * 0.5 + 122, H * 0.5 - 35, 214, 18, G.ANCHOR_LEFT, 0.62, 0.70, 0.82, 0.94)

    -- Feedback QQ group pill (always visible in both modes); click = copy group number to clipboard
    UI.QQ_GROUP = "978808336"
    NewPill(panel, W * 0.5 - 104, H * 0.5 - 35, 186, 18, 0.10, 0.13, 0.18, 0.78, false, true)
    NewAtlasImg(panel, "ico_copy.tex", W * 0.5 - 187, H * 0.5 - 35, 11, 11, 0.78, 0.84, 0.92, 0.85, false)
    UI.qq_btn = NewButton(panel, W * 0.5 - 97, H * 0.5 - 35, 174, 18, "", 13, function()
        local fnClip = rawget(G, "HyperSmooth_SetClipboard")
        local copied = false
        if type(fnClip) == "function" then
            local okc, res = pcall(fnClip, UI.QQ_GROUP)
            copied = okc and (res ~= false)
        end
        UI.qq_flash = copied and 1 or 2
        local fnNow = rawget(G, "GetTimeRealSeconds")
        UI.qq_flash_t = (type(fnNow) == "function") and fnNow() or 0
        DoRefresh()
    end)
    UI.qq_btn:SetTextFocusColour(1.0, 0.96, 0.74, 1.0)

    NewPill(panel, W * 0.5 - 24, H * 0.5 - 17, 26, 24, 0.14, 0.12, 0.16, 0.85, false, true)
    NewAtlasImg(panel, "ico_close.tex", W * 0.5 - 24, H * 0.5 - 17, 13, 13, 0.92, 0.56, 0.56, 0.96, false)
    local close_btn = NewButton(panel, W * 0.5 - 24, H * 0.5 - 17, 26, 24, nil, 16, function()
        if type(HS_TogglePanel) == "function" then
            HS_TogglePanel(false)
        end
    end, FONT_NUM)

    -- ------------------------------------------------------------------------
    -- Segmented Mode Switcher Tray: [Simple] [Pro] [Presets]
    -- ------------------------------------------------------------------------
    NewPill(panel, 0, H * 0.5 - 61, UI.L.full_w, 26, 0.032, 0.040, 0.058, 0.94, false, true)
    local mode_defs = {
        { id = "simple", x = -136, zh = "简易模式", en = "Simple" },
        { id = "pro",    x =    0, zh = "专业模式", en = "Pro" },
    }
    UI.mode_btns = {}
    for i = 1, #mode_defs do
        local md = mode_defs[i]
        local mbg = NewPill(panel, md.x, H * 0.5 - 61, 132, 22, 0.12, 0.14, 0.19, 0.95, false, true)
        local mbtn = NewButton(panel, md.x, H * 0.5 - 61, 132, 22, T(md.zh, md.en), 14, function()
            if panel_ui_mode ~= md.id then
                panel_ui_mode = md.id
                if type(api.SetUiMode) == "function" then pcall(api.SetUiMode, md.id) end
                if ApplyMode then ApplyMode() end
                DoRefresh()
            end
        end)
        mbtn:SetTextFocusColour(1.0, 0.96, 0.74, 1.0)
        UI.mode_btns[i] = { id = md.id, zh = md.zh, en = md.en, bg = mbg, btn = mbtn }
    end
    UI.preset_card = { visible = false, cards = {} }
    do
        local pc = UI.preset_card
        pc.top_bg = NewPill(panel, 136, H * 0.5 - 61, 132, 22, 0.12, 0.18, 0.24, 0.92, false, true)
        pc.top_btn = NewButton(panel, 136, H * 0.5 - 61, 132, 22, T("预设面板", "Presets"), 14, function()
            if UI.TogglePresetCard then UI.TogglePresetCard() end
        end)
        pc.top_btn:SetTextColour(0.76, 0.94, 1.0, 1.0)
        pc.top_btn:SetTextFocusColour(1.0, 0.96, 0.74, 1.0)
    end

    -- ------------------------------------------------------------------------
    -- Status strip (2 short lines): live FPS / ping + native engine connection
    -- ------------------------------------------------------------------------
    UI.st_bg = NewPill(panel, 0, H * 0.5 - 92, UI.L.full_w, 32, 0.036, 0.048, 0.068, 0.88, false, false)
    UI.st1 = NewText(panel, 14, "", 0, H * 0.5 - 84, UI.L.full_w - 12, 18, nil, 0.52, 1.0, 0.74, 0.98)
    UI.st2 = NewText(panel, 13, "", 0, H * 0.5 - 100, UI.L.full_w - 12, 16, nil, 0.72, 0.84, 0.95, 0.94)

    -- ------------------------------------------------------------------------
    -- Pro-only chrome: compact rounded preset pills + 7 sleek category tabs
    -- ------------------------------------------------------------------------
    local preset_labels_zh = { [0] = "原版纯净", [1] = "护眼高清", [2] = "手绘重制", [3] = "自定义" }
    local preset_labels_en = { [0] = "Vanilla",  [1] = "EyeHD",    [2] = "Remaster", [3] = "Custom" }
    local preset_desc_zh = { [0] = "不改动画面", [1] = "清晰·不变色", [2] = "明亮透彻·2K", [3] = "我的参数" }
    local preset_desc_en = { [0] = "No changes", [1] = "Crisp, true", [2] = "Bright · 2K", [3] = "My tuning" }
    local preset_btns = {}
    local pp_w, pp_gap = 98, 6
    local preset_y = 221
    for pid = 0, 3 do
        local px = -156 + pid * (pp_w + pp_gap)
        local pbg = NewPill(panel, px, preset_y, pp_w, 22, 0.11, 0.13, 0.18, 0.92, false, true)
        local pb = NewButton(panel, px, preset_y, pp_w, 22, T(preset_labels_zh[pid], preset_labels_en[pid]), 14, function()
            api.SetPreset(pid)
            DoRefresh()
        end)
        pb:SetTextFocusColour(1.0, 0.96, 0.74, 1.0)
        preset_btns[#preset_btns + 1] = { id = pid, bg = pbg, btn = pb }
        UI.pro_chrome[#UI.pro_chrome + 1] = pbg
        UI.pro_chrome[#UI.pro_chrome + 1] = pb
    end

    local active_tab = 2
    local tab_roots = {}
    for tid = 1, 8 do
        tab_roots[tid] = panel:AddChild(Widget("HS_Tab_" .. tid))
        if tid ~= 1 then tab_roots[tid]:Hide() end
    end
    local tab_defs = {
        { id = 2, zh = "清晰", en = "Clarity" },
        { id = 3, zh = "色彩", en = "Color" },
        { id = 4, zh = "光影", en = "Light" },
        { id = 5, zh = "水景", en = "Water" },
        { id = 6, zh = "动作", en = "Motion" },
        { id = 7, zh = "系统", en = "System" },
        { id = 8, zh = "扩展", en = "Ext" },
    }
    local tab_btns = {}
    local tw_w, tw_gap = 56, 3
    for i = 1, #tab_defs do
        local td = tab_defs[i]
        local tx = -205 + tw_w * 0.5 + (i - 1) * (tw_w + tw_gap)
        local tbg = NewPill(panel, tx, 193, tw_w, 24, 0.10, 0.12, 0.16, 0.86, false, true)
        local tbar = NewAtlasImg(panel, "divider_fade.tex", tx, 182, tw_w - 6, 2, 0.95, 0.74, 0.36, 0.0, false)
        local tbtn = NewButton(panel, tx, 193, tw_w, 24, T(td.zh, td.en), 14, function()
            active_tab = td.id
            if ApplyMode then ApplyMode() end
            DoRefresh()
        end)
        tbtn:SetTextFocusColour(1.0, 0.96, 0.74, 1.0)
        tab_btns[i] = { id = td.id, zh = td.zh, en = td.en, bg = tbg, bar = tbar, btn = tbtn }
        UI.pro_chrome[#UI.pro_chrome + 1] = tbg
        UI.pro_chrome[#UI.pro_chrome + 1] = tbar
        UI.pro_chrome[#UI.pro_chrome + 1] = tbtn
    end

    -- ------------------------------------------------------------------------
    -- Description bar (Pro): plain-language explanation of the hovered/clicked option
    -- ------------------------------------------------------------------------
    local function ShowInfo(info)
        UI.info = info
        if not UI.desc_title then return end
        local head = T(info.zh, info.en)
        local body = T(info.dzh, info.den)
        UI.desc_title:SetString(head or "")
        UI.desc_body:SetString(WrapText(body or "", 32.5, 3))
    end
    local function BindInfo(w, info)
        if w ~= nil and info ~= nil then
            OnFocus(w, function() ShowInfo(info) end, nil)
        end
    end
    UI.ShowInfo = ShowInfo

    -- ------------------------------------------------------------------------
    -- Section banner + stepper row + toggle row + group reset
    -- ------------------------------------------------------------------------
    local section_banners = {}
    local function AddSectionBanner(parent, ry, zh_s, en_s, tint)
        local sbg = NewAtlasImg(parent, "divider_fade.tex", 0, ry - 9, UI.L.full_w - 8, 2, 0.90, 0.72, 0.36, 0.42, false)
        local stxt = NewText(parent, 13, T(zh_s, en_s), -UI.L.full_w * 0.5 + 150, ry + 1, 296, 18, G.ANCHOR_LEFT, 0.92, 0.80, 0.52, 0.96)
        section_banners[#section_banners + 1] = { txt = stxt, zh = zh_s, en = en_s }
        return sbg, stxt
    end

    -- ------------------------------------------------------------------------
    -- Slider stepper: label | [-] ---o------ [+] | value
    --   * drag the knob / click the rail to set a value (mouse position calibrated through widget world positions)
    --   * [-]/[+] press once = 1 step, hold = auto-repeat (accelerating)
    --   * amber tick on the rail marks the default value; knob magnets to it
    --   * click the value to reset to default
    -- ------------------------------------------------------------------------
    local TRACK_X0, TRACK_W = 4, 104
    local function NowSec()
        local fn = rawget(G, "GetTimeRealSeconds")
        if type(fn) == "function" then
            local v = fn()
            if type(v) == "number" then return v end
        end
        return 0
    end

    local function PaintKnob(sw)
        if sw.active then
            if sw.hot then
                sw.knob_edge:SetTint(0.98, 0.78, 0.38, 0.42)
                sw.knob:SetTint(1.0, 0.94, 0.76, 1.0)
            else
                sw.knob_edge:SetTint(0.18, 0.74, 0.62, 0.28)
                sw.knob:SetTint(0.95, 0.98, 1.0, 1.0)
            end
        else
            sw.knob_edge:SetTint(0.28, 0.32, 0.40, 0.16)
            sw.knob:SetTint(0.62, 0.66, 0.72, 0.90)
        end
    end

    local function MouseFrac(sw)
        local TI = rawget(G, "TheInput")
        if not (TI and type(TI.GetScreenPosition) == "function"
                and type(sw.hit.GetWorldPosition) == "function"
                and type(sw.ref.GetWorldPosition) == "function") then
            return nil
        end
        local mp = TI:GetScreenPosition()
        local c = sw.hit:GetWorldPosition()
        local r = sw.ref:GetWorldPosition()
        if not (mp and c and r and mp.x and c.x and r.x) then return nil end
        local half = r.x - c.x
        if half < 2 then return nil end
        return (mp.x - c.x) / (2 * half) + 0.5
    end

    local function DragApply(sw, force)
        local frac = MouseFrac(sw)
        if frac == nil then return false end
        if frac < 0 then frac = 0 elseif frac > 1 then frac = 1 end
        local b = UI.bounds and UI.bounds[sw.key] or nil
        if not b then return false end
        local span = b.max - b.min
        if span <= 0 then return false end
        local q = span / 200
        local v = b.min + math.floor(frac * span / q + 0.5) * q
        if math.abs(v - (b.default or v)) <= span * 0.02 then v = b.default end
        local t = NowSec()
        if force or ((t - (sw.drag_t or 0)) >= 0.05 and math.abs(v - (sw.drag_v or -1e9)) > q * 0.5) then
            sw.drag_t = t
            sw.drag_v = v
            api.SetTune(sw.key, v)
            DoRefresh()
        end
        return true
    end

    local function DragBegin(sw)
        if UI.slider_bad then return end
        if not UI.bounds then
            local sn = api.GetSnapshot()
            UI.bounds = sn and sn.bounds or nil
        end
        local f = MouseFrac(sw)
        if f == nil then return end
        if f < -0.25 or f > 1.25 then
            UI.slider_bad = true
            if G.print then G.print("[HyperSmooth] slider drag disabled: mouse/widget coordinate mismatch (use -/+ buttons)") end
            return
        end
        UI.drag = sw
        sw.drag_v = nil
        sw.hot = true
        PaintKnob(sw)
        DragApply(sw, true)
    end

    local all_steppers = {}
    UI.steppers = all_steppers
    local function AddStepperRow(parent, ry, row_h, def, cx, rw)
        cx = cx or 0
        rw = rw or UI.L.full_w
        local left = cx - rw * 0.5
        local right = cx + rw * 0.5
        local val_x = right - 29
        local plus_x = right - 70
        local track_x1 = right - 88
        local track_x0 = track_x1 - TRACK_W
        local tc = track_x0 + TRACK_W * 0.5
        local minus_x = track_x0 - 18
        local lbl_x0 = left + 6
        local lbl_w = (minus_x - 15) - lbl_x0
        local lbl_x = lbl_x0 + lbl_w * 0.5
        local bh = row_h - 4

        local rbg = NewPill(parent, cx, ry, rw, row_h, 0.088, 0.104, 0.142, 0.84, false, true)
        local mark = NewAtlasImg(parent, "badge_dot.tex", left + 5, ry, 5, 5, 0.95, 0.74, 0.36, 0.0, false)
        local rlbl = NewText(parent, 14, T(def.zh, def.en), lbl_x + 3, ry, lbl_w - 3, row_h - 2, G.ANCHOR_LEFT, 0.90, 0.93, 0.96, 1.0)
        local info_btn = NewButton(parent, lbl_x, ry, lbl_w, row_h, nil, nil, function() ShowInfo(def) end)

        -- [-] (press = step, hold = auto-repeat)
        NewPill(parent, minus_x, ry, 22, bh, 0.15, 0.18, 0.25, 0.94, false, true)
        local minus_btn = NewButton(parent, minus_x, ry, 22, bh, "-", 17, nil, FONT_NUM)
        minus_btn:SetTextColour(0.96, 0.84, 0.58, 1.0)

        -- rounded capsule rail + jade fill + default tick + machined circular knob
        NewPill(parent, tc, ry, TRACK_W + 6, 6, 0.032, 0.042, 0.064, 0.98, false, true)
        local fill = NewImage(parent, track_x0 + 0.5, ry, 1, 4, 0.16, 0.72, 0.60, 0.96)
        local tick = NewImage(parent, track_x0, ry, 2, 10, 0.95, 0.74, 0.36, 0.0)
        local knob_edge = NewAtlasImg(parent, "badge_dot.tex", track_x0, ry, 20, 20, 0.18, 0.74, 0.62, 0.28, false)
        local knob = NewAtlasImg(parent, "slider_knob.tex", track_x0, ry, 16, 16, 0.95, 0.98, 1.0, 1.0, false)
        local ref = NewImage(parent, tc + TRACK_W * 0.5, ry, 1, 1, 0.0, 0.0, 0.0, 0.0)
        local hit = NewButton(parent, tc, ry, TRACK_W + 14, row_h, nil, nil, nil, nil, true)

        -- [+]
        NewPill(parent, plus_x, ry, 22, bh, 0.15, 0.18, 0.25, 0.94, false, true)
        local plus_btn = NewButton(parent, plus_x, ry, 22, bh, "+", 17, nil, FONT_NUM)
        plus_btn:SetTextColour(0.96, 0.84, 0.58, 1.0)

        -- rounded value pill (click = reset to default)
        NewPill(parent, val_x, ry, 54, bh, 0.045, 0.060, 0.088, 0.86, false, true)
        local val_btn = NewButton(parent, val_x, ry, 54, bh, "", 13, function()
            if type(api.ResetTuneField) == "function" then
                api.ResetTuneField(def.key)
                DoRefresh()
            end
            ShowInfo(def)
        end, FONT_NUM)
        val_btn:SetTextColour(0.45, 1.0, 0.72, 1.0)
        val_btn:SetTextFocusColour(1.0, 0.96, 0.68, 1.0)

        local entry = {
            key = def.key, flag = def.flag, native_ws = def.native_ws, skeletal_only = def.skeletal_only,
            hitfeel_only = def.hitfeel_only, fmt = def.fmt, scale = def.scale, zh = def.zh, en = def.en,
            bg = rbg, lbl = rlbl, val_btn = val_btn, fill = fill, mark = mark, tick = tick,
            knob = knob, knob_edge = knob_edge, hit = hit, ref = ref, ry = ry, bh = bh, track_x0 = track_x0,
            minus = minus_btn, plus = plus_btn,
            active = true, hot = false,
        }

        local function StepOnce(sign)
            if type(api.StepTune) == "function" then
                api.StepTune(def.key, sign * def.step)
                DoRefresh()
            end
            ShowInfo(def)
        end
        local function BindStep(btn, sign)
            if type(btn.SetOnDown) == "function" then
                btn:SetOnDown(function()
                    if UI.ReleaseTextFocus then UI.ReleaseTextFocus(false) end
                    PressFX(btn)
                    StepOnce(sign)
                    UI.hold = { fn = function() StepOnce(sign) end, t = 0.0, nxt = 0.40 }
                end)
            else
                btn:SetOnClick(function()
                    if UI.ReleaseTextFocus then UI.ReleaseTextFocus(false) end
                    PressFX(btn)
                    StepOnce(sign)
                end)
            end
        end
        BindStep(minus_btn, -1)
        BindStep(plus_btn, 1)

        if type(hit.SetOnDown) == "function" then
            hit:SetOnDown(function()
                if UI.ReleaseTextFocus then UI.ReleaseTextFocus(false) end
                DragBegin(entry)
            end)
        end
        hit:SetOnClick(function()
            if UI.ReleaseTextFocus then UI.ReleaseTextFocus(false) end
            if not UI.drag then
                if not UI.bounds then
                    local sn = api.GetSnapshot()
                    UI.bounds = sn and sn.bounds or nil
                end
                if not UI.slider_bad then DragApply(entry, true) end
            end
            ShowInfo(def)
        end)
        OnFocus(hit,
            function() entry.hot = true; PaintKnob(entry) end,
            function() if UI.drag ~= entry then entry.hot = false; PaintKnob(entry) end end)

        BindInfo(info_btn, def)
        BindInfo(minus_btn, def)
        BindInfo(hit, def)
        BindInfo(plus_btn, def)
        BindInfo(val_btn, def)

        all_steppers[#all_steppers + 1] = entry
        return entry
    end

    -- Toggle row: label (+ optional short description) | sliding switch
    local toggle_widgets = {}
    UI.toggle_widgets = toggle_widgets
    local function DoToggle(def)
        local s = def.src
        if s == "tune" then
            if type(api.ToggleTuneBool) == "function" then api.ToggleTuneBool(def.key) end
        elseif s == "flag" then
            api.ToggleVisualFlag(def.key)
        elseif s == "skeletal" then
            api.ToggleSkeletal()
        elseif s == "lowlat" then
            api.ToggleLowLatency()
        elseif s == "clip" then
            if type(api.ToggleClipCursor) == "function" then api.ToggleClipCursor() end
        elseif s == "hud" then
            if type(api.CycleHudMode) == "function" then api.CycleHudMode() end
        elseif s == "lang" then
            local snap_l = api.GetSnapshot()
            local cur_m = (snap_l and snap_l.mod_lang) or "auto"
            local next_map = { auto = "zh", zh = "en", en = "ja", ja = "ko", ko = "auto" }
            local nxt = next_map[cur_m] or "auto"
            if type(api.SetModLang) == "function" then
                api.SetModLang(nxt)
            else
                local fnHud = rawget(G, "c_hshud")
                if type(fnHud) == "function" then pcall(fnHud, nxt) end
            end
        elseif s == "bundle" then
            if type(api.ToggleBundle) == "function" then api.ToggleBundle(def.key) end
        end
        DoRefresh()
        ShowInfo(def)
    end
    local function AddToggleRow(parent, ry, row_h, def, cx, rw)
        cx = cx or 0
        rw = rw or UI.L.full_w
        local left = cx - rw * 0.5
        local right = cx + rw * 0.5
        local big = (def.big == true)
        local lbl_w = rw - (def.src == "lang" and 142 or (def.src == "hud" and 94 or 58))
        local lbl_x = left + 10 + lbl_w * 0.5

        local rbg = NewPill(parent, cx, ry, rw, row_h, 0.088, 0.104, 0.142, 0.84, false, not big)
        local rbtn = NewButton(parent, cx, ry, rw, row_h, nil, nil, function() DoToggle(def) end)
        local rlbl = NewText(parent, big and 15 or 14, T(def.zh, def.en), lbl_x + 2, ry + (big and 8 or 0), lbl_w - 2, big and 20 or (row_h - 2), G.ANCHOR_LEFT, 0.92, 0.95, 0.98, 1.0)
        local dlbl = nil
        if big then
            dlbl = NewText(parent, 13, T(def.hzh, def.hen), lbl_x + 2, ry - 9, lbl_w - 2, 16, G.ANCHOR_LEFT, 0.60, 0.68, 0.79, 0.95)
        end
        local entry = { def = def, bg = rbg, lbl = rlbl, dlbl = dlbl }
        if def.src == "hud" then
            entry.val = NewText(parent, 14, "", right - 48, ry, 80, 20, G.ANCHOR_RIGHT, 0.55, 0.58, 0.64, 0.88)
        elseif def.src == "lang" then
            entry.val = NewText(parent, 13, "", right - 72, ry, 132, 20, G.ANCHOR_RIGHT, 0.98, 0.84, 0.48, 1.0)
        else
            entry.sw = MakeSwitch(parent, right - 27, ry)
        end
        BindInfo(rbtn, def)
        toggle_widgets[#toggle_widgets + 1] = entry
        return entry
    end

    local tab_reset_btns = {}
    local function AddGroupResetButton(parent, ry, zh_lbl, en_lbl, keys)
        NewPill(parent, 0, ry, UI.L.full_w, UI.L.reset_h + 2, 0.20, 0.15, 0.10, 0.92, false, true)
        NewAtlasImg(parent, "ico_reset.tex", -UI.L.full_w * 0.5 + 18, ry, 12, 12, 0.96, 0.82, 0.54, 0.90, false)
        local rbtn = NewButton(parent, 0, ry, UI.L.full_w, UI.L.reset_h + 2, T(zh_lbl, en_lbl), 13, function()
            if type(api.ResetTuneGroup) == "function" then
                api.ResetTuneGroup(keys)
                DoRefresh()
            end
        end)
        rbtn:SetTextColour(0.96, 0.86, 0.62, 1.0)
        rbtn:SetTextFocusColour(1.0, 0.96, 0.78, 1.0)
        tab_reset_btns[#tab_reset_btns + 1] = { btn = rbtn, zh = zh_lbl, en = en_lbl }
    end

    -- Slot row: "我的方案" + 3 x [Save][Load]
    local slot_widgets = {}
    local function MakeSlotRow(parent, ry, cx, rw)
        cx = cx or 0
        rw = rw or UI.L.full_w
        local left = cx - rw * 0.5
        local right = cx + rw * 0.5
        local sb_w = (rw >= 406) and 48 or 46
        local sb_gap = 3
        local grp_w = 2 * sb_w + sb_gap
        local grp_gap = (rw >= 406) and 14 or 10
        local gx0 = right - (3 * grp_w + 2 * grp_gap)
        local lbl_w = math.max(58, gx0 - left - 6)
        local slbl = NewText(parent, 13, T("我的方案", "My Looks"), left + lbl_w * 0.5 + 2, ry, lbl_w, 20, G.ANCHOR_LEFT, 0.80, 0.86, 0.94, 0.95)
        UI.slot_lbls[#UI.slot_lbls + 1] = slbl
        UI.slot_lbl_cnt = (UI.slot_lbl_cnt or 0) + 1
        for sidx = 1, 3 do
            local idx_c = sidx
            local gx = gx0 + (sidx - 1) * (grp_w + grp_gap)
            local sx_save = gx + sb_w * 0.5
            local sx_load = sx_save + sb_w + sb_gap
            NewPill(parent, sx_save, ry, sb_w, 24, 0.24, 0.19, 0.12, 0.94, false, true)
            local sbtn = NewButton(parent, sx_save, ry, sb_w, 24, TrFmtLang(UI.lang_now, "存%d", "S%d", idx_c), 14, function()
                if type(api.SaveCustomSlot) == "function" then
                    api.SaveCustomSlot(idx_c)
                    DoRefresh()
                end
            end)
            sbtn:SetTextColour(1.0, 0.88, 0.58, 1.0)
            local lbg = NewPill(parent, sx_load, ry, sb_w, 24, 0.12, 0.22, 0.28, 0.94, false, true)
            local lbtn = NewButton(parent, sx_load, ry, sb_w, 24, TrFmtLang(UI.lang_now, "读%d", "L%d", idx_c), 14, function()
                if type(api.LoadCustomSlot) == "function" then
                    api.LoadCustomSlot(idx_c)
                    DoRefresh()
                end
            end)
            lbtn:SetTextColour(0.68, 0.92, 1.0, 1.0)
            slot_widgets[#slot_widgets + 1] = { idx = idx_c, sbtn = sbtn, lbg = lbg, lbtn = lbtn }
        end
    end

    -- ------------------------------------------------------------------------
    -- Accordion pages (Pro): bounded viewport + smooth virtual scroll + auto-hide overflow
    -- ------------------------------------------------------------------------
    local ROWS = {}
    local function S(key, step, fmt, scale, gate, zh, en, dzh, den)
        local r = { kind = "step", key = key, step = step, fmt = fmt, scale = scale, zh = zh, en = en, dzh = dzh, den = den }
        if gate == "native" then r.native_ws = true
        elseif gate == "skel" then r.skeletal_only = true
        elseif gate == "hit" then r.hitfeel_only = true
        elseif gate then r.flag = gate end
        ROWS[key] = r
    end
    local function Tg(key, zh, en, dzh, den)
        ROWS[key] = { kind = "toggle", src = "tune", key = key, zh = zh, en = en, dzh = dzh, den = den }
    end
    local function F(key, zh, en, dzh, den)
        ROWS["flag_" .. key] = { kind = "toggle", src = "flag", key = key, zh = zh, en = en, dzh = dzh, den = den }
    end
    local function E(id, src, zh, en, dzh, den)
        ROWS["eng_" .. id] = { kind = "toggle", src = src, key = id, zh = zh, en = en, dzh = dzh, den = den }
    end

    local function MakeSectionHeader(parent, sd, onclick)
        local cx = UI.L.pro_cx
        local rw = UI.L.pro_w
        local left = cx - rw * 0.5
        local right = cx + rw * 0.5
        local hroot = parent:AddChild(Widget("HS_SecHdr"))
        local hdr = { root = hroot }
        hdr.bg = NewPill(hroot, cx, 0, rw, 24, 0.11, 0.14, 0.20, 0.94, false, true)
        hdr.accent = NewAtlasImg(hroot, "badge_dot.tex", left + 10, 0, 5, 5, 0.95, 0.74, 0.36, 0.95, false)
        hdr.chev_d = NewAtlasImg(hroot, "ico_chev_d.tex", left + 23, 0, 12, 12, 0.95, 0.78, 0.44, 0.95, false)
        hdr.chev_r = NewAtlasImg(hroot, "ico_chev_r.tex", left + 23, 0, 12, 12, 0.64, 0.72, 0.82, 0.88, false)
        hdr.chev_d:Hide()
        hdr.lbl = NewText(hroot, 14, "", left + 34 + (rw - 94) * 0.5, 0, rw - 94, 22, G.ANCHOR_LEFT, 0.96, 0.92, 0.82, 1.0)
        hdr.badge = NewText(hroot, 13, "", right - 34, 0, 52, 20, G.ANCHOR_RIGHT, 0.62, 0.70, 0.82, 0.95)
        hdr.btn = NewButton(hroot, cx, 0, rw, 24, nil, nil, onclick)
        BindInfo(hdr.btn, {
            zh = sd.zh, en = sd.en,
            dzh = "点击展开或收起该分组；超过一屏时可上下滚动右侧滚轮/滚动条。",
            den = "Click to expand/collapse; scroll wheel or right scrollbar when a section exceeds view height.",
        })
        return hdr
    end

    UI.MakeScrollbar = function(parent, view_top, view_bot, on_step)
        local sb_x = UI.L.sb_x
        local sb_root = parent:AddChild(Widget("HS_Scrollbar"))
        sb_root:Hide()
        local track_top = view_top - 18
        local track_bot = view_bot + 18
        local track_h = math.max(24, track_top - track_bot)
        NewImage(sb_root, sb_x, (track_top + track_bot) * 0.5, 4, track_h, 0.08, 0.10, 0.15, 0.88)
        local thumb = NewImage(sb_root, sb_x, track_top - 20, 5, 40, 0.92, 0.74, 0.38, 0.88)

        NewPill(sb_root, sb_x, view_top - 8, 14, 16, 0.14, 0.17, 0.24, 0.94, false, true)
        local up_btn = NewButton(sb_root, sb_x, view_top - 8, 14, 16, "^", 12, function()
            if on_step then on_step(-52) end
        end, FONT_NUM)
        up_btn:SetTextColour(0.95, 0.84, 0.58, 1.0)

        NewPill(sb_root, sb_x, view_bot + 8, 14, 16, 0.14, 0.17, 0.24, 0.94, false, true)
        local dn_btn = NewButton(sb_root, sb_x, view_bot + 8, 14, 16, "v", 12, function()
            if on_step then on_step(52) end
        end, FONT_NUM)
        dn_btn:SetTextColour(0.95, 0.84, 0.58, 1.0)

        return {
            root = sb_root, thumb = thumb, up_btn = up_btn, dn_btn = dn_btn,
            track_top = track_top, track_bot = track_bot, track_h = track_h, sb_x = sb_x,
        }
    end

    local function LayoutPage(page)
        local view_top = page.view_top or UI.L.pro_view_top
        local view_bot = page.view_bot or UI.L.pro_view_bot
        local view_h = math.max(40, view_top - view_bot)

        -- Pass 1: measure total virtual height downward from 0
        local cur_y = 0
        for si = 1, #page.secs do
            local sec = page.secs[si]
            local open = (page.open == si)
            sec.hdr._v_top = cur_y
            cur_y = cur_y + 26
            if open and #sec.rows > 0 then
                for ri = 1, #sec.rows do
                    local r = sec.rows[ri]
                    r._v_top = cur_y
                    cur_y = cur_y + r.h + 2
                end
                if si < #page.secs then
                    cur_y = cur_y + 4
                end
            end
        end

        local total_h = cur_y
        page.content_h = total_h
        page.max_scroll = math.max(0, total_h - view_h)
        local scroll = tonumber(page.scroll) or 0
        if scroll < 0 then scroll = 0 elseif scroll > page.max_scroll then scroll = page.max_scroll end
        page.scroll = scroll

        -- Pass 2: position & strictly cull anything outside [view_bot, view_top]
        for si = 1, #page.secs do
            local sec = page.secs[si]
            local open = (page.open == si)
            local h_top = view_top - sec.hdr._v_top + scroll
            local h_bot = h_top - 24
            sec.hdr._y_top = h_top
            sec.hdr._y_bot = h_bot
            if h_top <= view_top + 1.0 and h_bot >= view_bot - 1.0 then
                sec.hdr.root:SetPosition(0, (h_top + h_bot) * 0.5, 0)
                sec.hdr.root:Show()
            else
                sec.hdr.root:Hide()
            end
            for ri = 1, #sec.rows do
                local r = sec.rows[ri]
                if open then
                    local r_top = view_top - r._v_top + scroll
                    local r_bot = r_top - r.h
                    r._y_top = r_top
                    r._y_bot = r_bot
                    if r_top <= view_top + 1.0 and r_bot >= view_bot - 1.0 then
                        r.root:SetPosition(0, (r_top + r_bot) * 0.5, 0)
                        r.root:Show()
                    else
                        r.root:Hide()
                    end
                else
                    r._y_top = nil
                    r._y_bot = nil
                    r.root:Hide()
                end
            end
        end

        if page.sb then
            if page.max_scroll > 0.5 then
                local sb = page.sb
                sb.root:Show()
                local th = math.max(24, math.min(sb.track_h, sb.track_h * (view_h / math.max(view_h, total_h))))
                local frac = scroll / page.max_scroll
                local ty = (sb.track_top - th * 0.5) - frac * (sb.track_h - th)
                sb.thumb:ScaleToSize(6, th)
                sb.thumb:SetPosition(sb.sb_x, ty, 0)
                if scroll <= 0.5 then
                    sb.up_btn:SetTextColour(0.45, 0.48, 0.55, 0.65)
                else
                    sb.up_btn:SetTextColour(0.95, 0.84, 0.58, 1.0)
                end
                if scroll >= page.max_scroll - 0.5 then
                    sb.dn_btn:SetTextColour(0.45, 0.48, 0.55, 0.65)
                else
                    sb.dn_btn:SetTextColour(0.95, 0.84, 0.58, 1.0)
                end
            else
                page.sb.root:Hide()
            end
        end
    end
    UI.LayoutPage = LayoutPage

    UI.ScrollPage = function(page, delta)
        if not page or (page.max_scroll or 0) <= 0.5 then return false end
        local old_s = page.scroll or 0
        local new_s = old_s + (delta or 0)
        if new_s < 0 then new_s = 0 elseif new_s > page.max_scroll then new_s = page.max_scroll end
        if math.abs(new_s - old_s) < 0.5 then return false end
        page.scroll = new_s
        LayoutPage(page)
        return true
    end

    local function BuildRow(rc, rs)
        if rs.custom then
            rs.build(rc)
            return rs.h or 24
        end
        local def = ROWS[rs.id]
        if def == nil then
            return 24
        end
        if def.kind == "step" then
            AddStepperRow(rc, 0, 24, def, UI.L.pro_cx, UI.L.pro_w)
        else
            AddToggleRow(rc, 0, 24, def, UI.L.pro_cx, UI.L.pro_w)
        end
        return 24
    end

    local function BuildProPage(tid, secs, reset_zh, reset_en)
        local root_t = tab_roots[tid]
        if root_t == nil then
            root_t = panel:AddChild(Widget("HS_Tab_" .. tostring(tid)))
            root_t:Hide()
            tab_roots[tid] = root_t
        end
        local view_bot = (reset_zh ~= nil) and UI.L.pro_view_bot or UI.L.pro_view_bot_no_rst
        local page = {
            secs = {}, open = 1, scroll = 0, max_scroll = 0,
            view_top = UI.L.pro_view_top, view_bot = view_bot,
            reset_y = (reset_zh ~= nil) and UI.L.reset_y or nil,
            reset_h = (reset_zh ~= nil) and UI.L.reset_h or nil,
        }
        local reset_keys = {}
        for si = 1, #secs do
            local sd = secs[si]
            local sec = { zh = sd.zh, en = sd.en, rows = {}, count = 0 }
            for ri = 1, #sd.rows do
                local rs0 = sd.rows[ri]
                local def0 = (not rs0.custom) and ROWS[rs0.id] or nil
                if def0 then
                    sec.count = sec.count + 1
                    if def0.kind == "step" or def0.src == "tune" then
                        reset_keys[#reset_keys + 1] = def0.key
                    end
                end
            end
            sec.hdr = MakeSectionHeader(root_t, sd, function()
                page.open = (page.open == si) and 0 or si
                page.scroll = 0
                LayoutPage(page)
                DoRefresh()
            end)
            for ri = 1, #sd.rows do
                local rc = root_t:AddChild(Widget("HS_Row"))
                local h = BuildRow(rc, sd.rows[ri])
                rc:Hide()
                sec.rows[#sec.rows + 1] = { root = rc, h = h }
            end
            page.secs[si] = sec
        end
        page.sb = UI.MakeScrollbar(root_t, page.view_top, page.view_bot, function(d)
            if UI.ScrollPage(page, d) then DoRefresh() end
        end)
        LayoutPage(page)
        if reset_zh then
            AddGroupResetButton(root_t, UI.L.reset_y, reset_zh, reset_en, reset_keys)
        end
        pages[tid] = page
        return page
    end
    UI.BuildProPage = BuildProPage

    -- Route mouse-wheel events when hovering/focused on a scrollable Pro tab
    do
        -- Resolve inherited Widget:OnControl via metatable (__index), NOT rawget(), so child button clicks forward properly.
        local orig_oc = panel.OnControl
        if type(orig_oc) ~= "function" and type(Widget) == "table" then
            orig_oc = Widget.OnControl
        end
        panel.OnControl = function(self, control, down, ...)
            if not panel_visible then return false end
            if type(orig_oc) == "function" and orig_oc(self, control, down, ...) then
                return true
            end
            if down and panel_visible and panel_ui_mode == "pro" and (self.focus or root.focus) then
                local cur_page = pages[active_tab]
                if cur_page and (cur_page.max_scroll or 0) > 0.5 then
                    local c_up = rawget(G, "CONTROL_SCROLLBACK")
                    local c_dn = rawget(G, "CONTROL_SCROLLFWD")
                    if c_up ~= nil and control == c_up then
                        UI.ScrollPage(cur_page, -52)
                        return true
                    elseif c_dn ~= nil and control == c_dn then
                        UI.ScrollPage(cur_page, 52)
                        return true
                    end
                end
            end
            return false
        end
    end

    -- ------------------------------------------------------------------------
    -- Plain-language option catalogue (name + one-sentence explanation, ZH/EN)
    -- Gate: flag name = needs that master flag; "native" = needs dinput8.dll world studio;
    --       "skel" = needs 240Hz engine; "hit" = needs Hit-Feel master switch.
    -- ------------------------------------------------------------------------
    -- Clarity
    F("cas", "边缘锐化（总开关）", "Edge Sharpening (master)", "让画面线条与边缘更清晰锐利，手绘风格效果最明显。", "Crisper outlines and edges; most visible on hand-drawn art.")
    S("sharp", 0.15, "%.0f%%", 100, "cas", "锐化强度", "Sharpen Strength", "边缘越利越清晰，过高会出现白边。推荐 80%~100%。", "Higher = crisper edges; too high causes halos. Try 80-100%.")
    S("ink", 0.15, "%.0f%%", 100, "cas", "墨线加深", "Ink Line Boost", "加深角色和物体的黑色描边，让线条更有力。", "Darkens the black outlines on characters and objects.")
    F("af16", "斜视角贴图清晰", "Sharp Angled Textures", "地面和斜着看的贴图更清楚，几乎不耗性能（16× 各向异性）。", "Ground and angled textures stay clear. Nearly free (16x anisotropic).")
    F("mip_sharp", "贴图防发糊", "Anti-Blur Textures", "缩小或远处的贴图保持清晰，不再糊成一团。", "Keeps distant or shrunk textures sharp instead of blurry.")
    S("mip_bias", 0.05, "%+.2f", 1, "mip_sharp", "贴图清晰度偏移", "Texture Bias", "数值越负越清晰，太负可能闪烁。推荐 -0.45。", "More negative = sharper, but may shimmer. Recommended -0.45.")
    F("full_lm", "高清光照图", "HD Light Map", "光照与黑暗的边缘更细腻，夜晚火光更精致（1.0× 分辨率）。", "Finer light/dark edges and nicer firelight at night (1.0x resolution).")
    S("deconv_gate", 0.005, "%.3f", 1, "cas", "墨线识别门限", "Ink Edge Threshold", "多强的边缘才算墨线。调低会处理更多细线。", "How strong an edge must be to count as ink. Lower = more thin lines.")
    S("deconv_penetr", 0.10, "%.0f%%", 100, "cas", "暗部墨线穿透", "Ink in Dark Areas", "让深色区域里的墨线也被加强。", "Also boosts ink lines that sit inside dark areas.")
    S("anti_ring", 0.10, "%.0f%%", 100, "cas", "防白边光晕", "Anti-Halo", "抑制锐化产生的亮边/暗边，越高越干净。", "Suppresses bright/dark halos from sharpening. Higher = cleaner.")
    S("dark_prot", 0.05, "%.0f%%", 100, "cas", "暗部保护", "Shadow Protection", "避免暗处被锐化压成死黑。", "Stops dark areas from being crushed to pure black.")
    S("chroma_prot", 0.10, "%.0f%%", 100, "cas", "色边保护", "Color Edge Guard", "避免彩色边缘出现偏色杂边。", "Avoids color fringes along colored edges.")
    S("noise_reduce", 0.10, "%.0f%%", 100, "cas", "平坦区去噪", "Flat-Area Denoise", "纯色区域不放大噪点，让画面更干净。", "Keeps flat areas clean instead of amplifying noise.")
    S("range_sigma", 0.04, "%.2f", 1, "cas", "边缘判断宽容度", "Edge Tolerance", "高级参数：越大越多像素参与平滑，一般不用动。", "Advanced: larger = more pixels get smoothed. Usually leave as is.")
    S("spatial_sigma", 0.15, "%.2f", 1, "cas", "平滑范围", "Smoothing Radius", "高级参数：平滑时参考的像素半径，一般不用动。", "Advanced: pixel radius used when smoothing. Usually leave as is.")
    S("noise_floor", 0.004, "%.3f", 1, "cas", "噪声底线", "Noise Floor", "高级参数：低于此强度的细节视为噪点。", "Advanced: details weaker than this are treated as noise.")
    S("ar_l_over", 0.005, "%.3f", 1, "cas", "亮边过冲上限", "Light Overshoot Cap", "高级参数：限制亮边最多亮出多少，防止白边。", "Advanced: caps how bright an edge can overshoot.")
    S("ar_d_over", 0.005, "%.3f", 1, "cas", "暗边过冲上限", "Dark Overshoot Cap", "高级参数：限制暗边最多暗出多少，防止黑边。", "Advanced: caps how dark an edge can overshoot.")
    S("dither", 0.25, "%.0f%%", 100, "cas", "防色带抖动", "Anti-Banding Dither", "渐变的天空、阴影不再出现一条条色带。", "Removes visible bands in gradients such as sky and shadows.")
    S("sprite_detail", 0.10, "%.0f%%", 100, "native", "角色边缘精修", "Sprite Edge Polish", "高分辨率屏幕上让角色边缘更干净、墨线更实。需 DLL。", "Cleaner sprite edges and bolder ink on hi-res screens. Needs DLL.")
    S("ground_detail", 0.10, "%.0f%%", 100, "native", "地面细腻纹理", "Ground Micro-Texture", "给地皮增加细小的颗粒质感，近看更有层次。需 DLL。", "Adds fine grain to the ground so it looks richer up close. Needs DLL.")

    -- Color
    F("tone", "电影调色（总开关）", "Cinematic Grading (master)", "开启后，下面的调色参数才会生效。", "The grading values below only take effect when this is on.")
    S("exposure", 0.05, "%+.2f", 1, "tone", "曝光", "Exposure", "整体变亮或变暗。", "Makes the whole picture brighter or darker.")
    S("temp", 0.08, "%+.2f", 1, "tone", "色温（冷↔暖）", "Temperature", "往右偏暖黄，往左偏冷蓝。", "Right = warmer/yellow, left = cooler/blue.")
    S("contrast", 0.03, "%+.0f%%", 100, "tone", "对比度", "Contrast", "明暗反差，越高越浓烈。", "Light/dark difference. Higher = punchier.")
    S("sat", 0.05, "%.0f%%", 100, "tone", "饱和度", "Saturation", "颜色鲜艳程度，100% 为原样。", "How vivid colors are. 100% = unchanged.")
    S("vibrance", 0.05, "%+.0f%%", 100, "tone", "智能鲜艳度", "Smart Vibrance", "只提升偏灰的颜色，不会让本来鲜艳的颜色过艳。", "Boosts dull colors only; vivid ones are left alone.")
    S("tint", 0.05, "%+.2f", 1, "tone", "色调（绿↔品红）", "Tint (green/magenta)", "微调画面偏绿或偏紫红。", "Nudges the picture toward green or magenta.")
    S("lightness", 0.02, "%+.2f", 1, "tone", "整体明度", "Lightness Offset", "整体加亮或压暗，不改变对比。", "Brightens or darkens everything without changing contrast.")
    S("gamma", 0.04, "%.2f", 1, "tone", "中间调亮度", "Midtone Gamma", "调整中间调亮度，最暗和最亮基本不变。", "Adjusts midtones; deepest shadows and highlights stay similar.")
    S("filmic", 0.10, "%.0f%%", 100, "tone", "高光色调映射", "Filmic Tonemap", "高光更柔和不过曝（PBR Neutral / Mild AgX）。", "Softer, non-clipping highlights (PBR Neutral / Mild AgX).")
    S("hl_desat", 0.10, "%.0f%%", 100, "tone", "高光去饱和", "Highlight Desat.", "最亮处略微发白，防止颜色溢出。", "Very bright areas turn slightly white to avoid color blowout.")
    Tg("tonemap_mode", "AgX 绘本曲线 (关=PBR中性)", "Mild AgX Mode (Off=PBR Neutral)", "关闭时使用 Khronos PBR Neutral 精准保真高光；开启时使用 Mild AgX 电影绘本曲线。", "Off = Khronos PBR Neutral (true-color highlight guard); On = Mild AgX storybook curve.")
    S("original_mix", 0.10, "%.0f%%", 100, "tone", "回退原画比例", "Original Mix", "与原版画面混合的比例，100% 等于没调色。", "Blend with the original picture; 100% = no grading.")
    S("slope_r", 0.04, "%.2f", 1, "tone", "亮部 · 红", "Highlights · Red", "专业调色(Slope)：亮部红色倍率。", "Pro grading (Slope): red gain in highlights.")
    S("slope_g", 0.04, "%.2f", 1, "tone", "亮部 · 绿", "Highlights · Green", "专业调色(Slope)：亮部绿色倍率。", "Pro grading (Slope): green gain in highlights.")
    S("slope_b", 0.04, "%.2f", 1, "tone", "亮部 · 蓝", "Highlights · Blue", "专业调色(Slope)：亮部蓝色倍率。", "Pro grading (Slope): blue gain in highlights.")
    S("offset_r", 0.02, "%+.2f", 1, "tone", "暗部 · 红", "Shadows · Red", "专业调色(Offset)：给暗部整体加/减红色。", "Pro grading (Offset): adds/removes red in shadows.")
    S("offset_g", 0.02, "%+.2f", 1, "tone", "暗部 · 绿", "Shadows · Green", "专业调色(Offset)：给暗部整体加/减绿色。", "Pro grading (Offset): adds/removes green in shadows.")
    S("offset_b", 0.02, "%+.2f", 1, "tone", "暗部 · 蓝", "Shadows · Blue", "专业调色(Offset)：给暗部整体加/减蓝色。", "Pro grading (Offset): adds/removes blue in shadows.")
    S("power_r", 0.04, "%.2f", 1, "tone", "中间调 · 红", "Midtones · Red", "专业调色(Power)：中间调红色曲线。", "Pro grading (Power): red curve in midtones.")
    S("power_g", 0.04, "%.2f", 1, "tone", "中间调 · 绿", "Midtones · Green", "专业调色(Power)：中间调绿色曲线。", "Pro grading (Power): green curve in midtones.")
    S("power_b", 0.04, "%.2f", 1, "tone", "中间调 · 蓝", "Midtones · Blue", "专业调色(Power)：中间调蓝色曲线。", "Pro grading (Power): blue curve in midtones.")
    S("vignette", 0.03, "%.0f%%", 100, "tone", "边缘暗角", "Edge Vignette", "画面四周压暗，视线更集中在中心。", "Darkens the screen edges to focus attention on the center.")
    S("grain", 0.04, "%.0f%%", 100, "tone", "胶片颗粒", "Film Grain", "加入细微的动态颗粒，有胶片质感。", "Adds subtle animated grain for a film look.")
    S("vanilla_cc", 0.10, "%.0f%%", 100, nil, "官方季节滤镜", "Official Season Filter", "游戏自带的四季/昼夜色调强度，100% 为原版。", "Strength of the game's own season/day colors; 100% = vanilla.")
    S("snow_cap", 0.10, "%.0f%%", 100, nil, "冬季积雪遮挡", "Winter Snow Overlay", "冬天屏幕边缘的积雪遮挡程度，调低看得更清。", "How much snow covers the screen in winter; lower to see more.")
    Tg("sanity_color", "低理智保持原色", "Keep Color at Low Sanity", "理智很低时画面不再变灰暗。", "The screen no longer turns grey when sanity is low.")
    Tg("distort_free", "低理智去晃动", "No Sanity Wobble", "理智很低时画面不再扭曲波动。", "The screen no longer warps when sanity is low.")
    Tg("sand_filter", "沙尘暴护眼", "Hide Sandstorm Dust", "夏季沙尘暴时隐藏遮挡视野的风沙层。", "Hides the view-blocking dust layer during summer sandstorms.")
    F("clean_filter", "一键滤镜净化（理智/风暴/积雪）", "Clean Filters (Sanity/Storm/Snow)", "一键去除低理智变灰晃动、启蒙泛白冷霜、沙尘暴/月亮风暴/瘴气遮挡，并减弱冬季积雪覆盖，随时可一键还原。", "One-click toggle to remove low-sanity grey/wobble, enlightenment/lunacy tint & frost, sandstorm/moonstorm/miasma overlays, and cap winter snow. Fully reversible.")

    -- Light & Glow & Shadow
    S("gi_strength", 0.10, "%.0f%%", 100, "native", "全局光照强度", "GI Bounce Strength", "控制 L1 暖光反弹与 L2 2D Radiance Cascades 实时全局光的漫射强度（默认 75%）。需 DLL。", "Master intensity for L1 warm-bounce and L2 2D Radiance Cascades GI (default 75%). Needs DLL.")
    F("soft_bloom", "柔光泛光（总开关）", "Soft Bloom (master)", "灯光、火焰周围有柔和光晕。需在游戏设置里开启泛光。", "Soft halos around lights and fire. Turn on Bloom in game settings.")
    S("bloom_str", 0.10, "%.0f%%", 100, "soft_bloom", "光晕强度", "Bloom Strength", "光晕有多明显。", "How visible the glow is.")
    S("bloom_warmth", 0.15, "%+.0f%%", 100, "soft_bloom", "光晕冷暖", "Glow Warmth", "往右偏暖橙，往左偏冷蓝。", "Right = warm orange, left = cool blue.")
    S("bloom_spread", 0.10, "%.0f%%", 100, "soft_bloom", "光晕扩散范围", "Glow Spread", "越大越柔越宽，越小越紧凑。", "Larger = softer and wider; smaller = tighter.")
    S("god_rays", 0.15, "%.0f%%", 100, "soft_bloom", "屏幕日光束", "Screen Sun Rays", "太阳方向的屏幕斜向光晕，白天氛围感。", "Screen-space light shafts from the sun for daytime atmosphere.")
    S("vol_lightrays", 0.15, "%.0f%%", 100, nil, "林间 3D 体积光柱", "3D Forest Light Rays", "在森林/桦树林/洞穴生成真·世界空间斜射光柱（白天暖金/黄昏橙红/满月银白），走近自动柔隐不挡脸。0 为关闭。", "True 3D world-space light shafts in forests & caves (gold by day, amber at dusk, silver at full moon). Auto-fades up close. 0 = off.")
    Tg("vol_lightrays_everywhere", "全域/基地晒太阳光柱", "Sunbeams Everywhere (Base)", "开启后不仅限森林，连基地草地、地砖和任意地上树旁也会自然洒下水中木斜射阳光柱（纯客户端公服可用）。默认关闭。", "Spawns Waterlogged-style 3D sunbeams across bases, planted trees & all walkable surface turfs—not just forests (client-only, public-server safe). Default off.")
    S("vol_ground_fog", 0.15, "%.0f%%", 100, nil, "林间/沼泽/洞穴受光地雾", "Lit Ground Mist", "在森林/沼泽/洞穴地面浮起轻薄水平迷雾，吃真实世界光照图（篝火旁泛暖金、暗处泛幽蓝），角色脚下留空不挡视野。0 为关闭。", "Subtle horizontal mist over forest, marsh & cave floors lit by the true world lightmap (warm near campfires, cool in shade). 0 = off.")
    S("vfx_fire_embers", 0.15, "%.0f%%", 100, nil, "篝火升腾火星", "Fire Embers", "火堆/火炉上方飘起细碎火星（吸热火堆为冰蓝星火），配柔光氛围极佳。0 为关闭。", "Rising warm embers above fires (icy sparks on endo fires). Pairs with Soft Bloom. 0 = off.")
    S("vfx_ambient_motes", 0.15, "%.0f%%", 100, nil, "空气光尘与孢子", "Ambient Motes", "白昼微光尘、秋冬落叶、洞穴荧光孢子，轻度点缀不挡视野。0 为关闭。", "Subtle sun motes, seasonal leaves, and glowing cave spores. 0 = off.")
    S("bloom_thresh", 0.04, "%.2f", 1, "soft_bloom", "起晕亮度门槛", "Glow Threshold", "多亮的东西才会发光，调低则更多物体发光。", "How bright something must be to glow. Lower = more glowing things.")
    S("bloom_knee", 0.10, "%.0f%%", 100, "soft_bloom", "过渡柔和度", "Glow Softness", "光晕出现得更平滑，防止突然炸白。", "Makes the glow ramp in smoothly instead of popping.")
    S("bloom_chr", 0.05, "%+.0f%%", 100, "soft_bloom", "光晕饱和度", "Glow Saturation", "光晕颜色的浓淡。", "How colorful the glow is.")
    S("bloom_prot", 0.05, "%.0f%%", 100, "soft_bloom", "防洗白保护", "Anti-Washout", "高亮区域不会被光晕冲成一片白。", "Stops bright areas from washing out to white.")
    S("bloom_compress", 0.05, "%.0f%%", 100, "soft_bloom", "高光保色", "Highlight Color Keep", "亮部压一压，保留颜色不发白。", "Compresses highlights so they keep their color.")
    S("glow_tail", 0.10, "%.0f%%", 100, "soft_bloom", "夜晚光晕长尾", "Night Glow Tail", "夜里光晕边缘更自然地渐隐。", "Glow edges fade out more naturally at night.")
    S("light_wrap", 0.10, "%.0f%%", 100, "soft_bloom", "暗部空气光", "Dark Air Light", "暗处也有一层薄薄的光雾包裹。", "A thin haze of light wraps around dark areas.")
    S("glow_rim", 0.10, "%.0f%%", 100, "soft_bloom", "光源轮廓光", "Light Rim", "光源附近一圈细亮边。", "A thin bright rim near light sources.")
    F("ao", "接地阴影（总开关）", "Contact Shadow (master)", "人物、生物脚下有柔和的接地阴影，更有立体感。", "Soft shadows under characters and creatures for more depth.")
    S("ao_str", 0.15, "%.0f%%", 100, "ao", "接地阴影强度", "Contact Shadow", "脚下阴影的深浅。", "How dark the shadow under feet is.")
    S("surface_light", 0.15, "%.0f%%", 100, "native", "多光源手绘受光", "Painterly Multi-Light", "宽度自适应绘本半兰伯特受光 + 3 盏篝火/提灯实时暖光侧光与轮廓光。需 DLL。", "Width-adaptive Half-Lambert relief plus real-time warm side-lighting & rim from up to 3 fires/lanterns. Needs DLL.")
    S("shade_warm", 0.10, "%.0f%%", 100, "native", "受光面冷暖", "Lit Side Warmth", "朝光的一面偏冷或偏暖。", "Whether the lit side looks cool or warm.")
    S("shade_contrast", 0.10, "%.0f%%", 100, "native", "明暗反差", "Light/Dark Contrast", "立体明暗面的反差大小。", "Contrast between lit and shaded sides.")
    S("shade_cool", 0.10, "%.0f%%", 100, "native", "背光面偏蓝", "Backlit Cool Tint", "背光的一面带点冷蓝，更有空气感。", "Backlit side gets a cool-blue tint for atmosphere.")
    S("shade_dark", 0.10, "%.0f%%", 100, "native", "背光面压暗", "Backlit Darkening", "背光的一面压暗多少。", "How dark the backlit side becomes.")
    F("dark_clarity", "夜晚/洞穴提亮（总开关）", "Night/Cave Clarity (master)", "夜里和洞穴的暗部更容易看清细节。", "Dark areas at night and in caves show more detail.")
    S("dark_str", 0.15, "%.0f%%", 100, "dark_clarity", "提亮强度", "Clarity Strength", "暗部提亮多少。", "How much dark areas are lifted.")
    S("shadow_density", 0.10, "%.0f%%", 100, "native", "长影浓度", "Long Shadow Density", "树木、建筑投出的斜长阴影有多浓。0 为关闭。需 DLL。", "How dark long shadows from trees and buildings are. 0 = off. Needs DLL.")
    S("vol_cloud_shade", 0.15, "%.0f%%", 100, nil, "动态流动云影", "Drifting Cloud Shadows", "利用官方原生阴影器让大尺度柔和云影缓慢掠过草原与海面，打破白天死平均匀亮度。0 为关闭。", "Native C++ ShadeRenderer drifting soft cloud shadows across plains & oceans by day. 0 = off.")
    S("vol_canopy_shade", 0.15, "%.0f%%", 100, nil, "棚影与树冠柔化", "Canopy & Shelter Shade", "高大树冠与帐篷/凉棚下方投出丝绒般柔和的天光遮蔽与微风斑驳漏光（开启长影时由 GPU 接管，零双重压黑）。0 为关闭。", "Velvety hemisphere sky occlusion under tall trees, tents & shelters with dappled breeze sunlight (GPU-accelerated when long shadows are on, zero double-darkening). 0 = off.")
    Tg("shadow_point_lights", "篝火/提灯真实投影", "Firelight Shadows", "火光和提灯周围的物体向四周投影。", "Objects near fire and lanterns cast shadows in all directions.")
    Tg("shadow_night", "夜间火光反向投影", "Night Light Shadows", "夜晚阴影方向跟着火光走。", "At night shadows follow the direction of firelight.")
    S("shadow_length", 0.10, "%.2fx", 1, "native", "影子长度", "Shadow Length", "影子拉得多长。", "How long shadows are stretched.")
    S("shadow_soft", 0.10, "%.2f", 1, "native", "阴影边缘柔和度", "Shadow Softness", "0 为像素级锐利剪影，越大阴影边缘越柔虚。", "0 = pixel-crisp silhouette; larger = softer, blurrier edges.")
    S("shadow_point_strength", 0.10, "%.0f%%", 100, "native", "火光投影强度", "Firelight Shadows", "篝火/提灯投影有多明显。", "How visible firelight shadows are.")
    S("shadow_entity_recv", 0.08, "%.0f%%", 100, "native", "树荫遮挡人物", "Shade on Characters", "走进树荫时角色会变暗。", "Characters get darker when walking into shade.")
    S("shadow_oval_keep", 0.08, "%.0f%%", 100, "native", "保留原版脚底圆影", "Vanilla Foot Shadow", "推荐 30% 保留柔和脚底接地影防人物发飘；0 = 隐藏原版圆影，100% = 全量保留。", "30% recommended for subtle grounded contact so characters never float; 0 = hide oval under shadows, 100% = full vanilla.")
    S("shadow_fade", 0.10, "%.0f%%", 100, "native", "阴影渐隐", "Shadow Fade", "影子远端渐渐变淡，更自然。", "Shadows fade toward their far end for a natural look.")
    S("shadow_sway", 0.10, "%.0f%%", 100, "native", "树冠摇曳", "Canopy Sway", "阴影随风轻轻晃动的幅度。", "How much shadows sway gently in the wind.")
    S("shadow_smooth", 0.10, "%.0f%%", 100, "native", "光影平滑", "Light Smoothing", "太阳与阴影移动更平滑，避免跳变。", "Smoother sun/shadow motion without jumps.")
    S("shadow_weather", 0.15, "%.0f%%", 100, "native", "雨雪与四季衰减", "Weather & Season Fade", "雨雪天阴影平滑变淡、冬天柔和、夏天更浓（100% = 雨雪×0.6 / 冬×0.8 / 夏×1.2）。0 为关闭。", "Smoothly dims sun shadows in rain/snow & winter and boosts in summer (100% = rain 0.6x / winter 0.8x / summer 1.2x). 0 = off.")
    S("shadow_moon_blue", 0.15, "%.0f%%", 100, "native", "满月自动冷蓝影", "Full-Moon Blue Tint", "白天保持自定义影色（如纯黑），仅满月自动切换幽蓝月影。0 为关闭。", "Keeps your tint by day/dusk (e.g. pure black) and automatically shifts to moonlit blue on full moons. 0 = off.")
    S("shadow_dusk_point", 0.15, "%.0f%%", 100, "native", "黄昏火影强度", "Dusk Firelight Shadows", "独立控制黄昏时段火堆/提灯是否投影。0 = 黄昏仅留太阳影，入夜再出火影。", "Controls firelight shadows independently at dusk. 0 = solar shadows only at dusk, fire shadows at night.")
    S("shadow_min_height", 0.10, "%.2f", 1, "native", "过滤低矮小物影", "Filter Low Clutter", "隐藏低于此高度的地面掉落物与矮花杂物投影（0.85 可净空地物，保留树木角色建筑）。0 为全部投影。", "Skips shadows for low ground drops & tiny flowers below this world height (0.85 cleans clutter while keeping trees/mobs/structures). 0 = cast all.")
    Tg("shadow_flash_lights", "闪电/瞬光动态影", "Lightning & Flash Shadows", "闪电、爆炸等瞬态强光打出 1 秒淡出瞬影。", "Lightning strikes and explosive flashes cast brief 1s decaying dynamic shadows.")
    S("shadow_tint_r", 0.08, "%.2f", 1, "native", "阴影颜色 · 红", "Shadow Color · Red", "阴影的颜色偏向（默认偏蓝紫）。", "Color cast of shadows (default leans blue-purple).")
    S("shadow_tint_g", 0.08, "%.2f", 1, "native", "阴影颜色 · 绿", "Shadow Color · Green", "阴影的颜色偏向（默认偏蓝紫）。", "Color cast of shadows (default leans blue-purple).")
    S("shadow_tint_b", 0.08, "%.2f", 1, "native", "阴影颜色 · 蓝", "Shadow Color · Blue", "阴影的颜色偏向（默认偏蓝紫）。", "Color cast of shadows (default leans blue-purple).")
    Tg("shadow_hd", "超清阴影画布", "Ultra-HD Shadow Canvas", "阴影更精细（2048 超清分辨率，锐影轮廓极清晰），略增显存。", "Ultra-crisp shadows (2048 resolution for razor-sharp silhouettes) at a modest VRAM cost.")
    Tg("shadow_skip_nightmare", "暗影生物不投影", "No Shadow on Shadow Creatures", "影怪本来就是影子，不再多投一个。", "Shadow creatures are shadows already, so they cast none.")

    -- Water & Nature
    S("ocean_pbr", 0.15, "%.0f%%", 100, "native", "PBR 立体海浪与水色", "PBR Ocean Waves & Tint", "实时 3 层解析法线海浪、视差立体水纹、菲涅尔立体受光与浅滩/深海色差。0 为原版海水。需 DLL。", "Real-time 3-octave analytic PBR waves, parallax heightfield, Fresnel diffuse & shallow/deep tint. 0 = vanilla. Needs DLL.")
    S("ocean_sky_refl", 0.15, "%.0f%%", 100, "native", "海面天空流云倒影", "Sky & Cloud Reflection", "在海面上实时映射缓慢飘动的镜面天穹云影，随菲涅尔视角自然渐变。0 为关闭。需 DLL。", "Procedural drifting sky & cloud reflections across the ocean modulated by Fresnel angle. 0 = off. Needs DLL.")
    S("ocean_sun_glow", 0.15, "%.0f%%", 100, "native", "海面日月克制粼光", "Sun/Moon Specular Glint", "能量守恒海面微纹粼光（已去除刺眼数字大光斑）。0 为关闭。需 DLL。", "Restrained energy-conserving sun/moon micro-ripple glint (no harsh digital Mie glare). 0 = off. Needs DLL.")
    Tg("ocean_hide_waves", "隐藏原版 2D 纸片浪", "Hide Vanilla 2D Waves", "开启后在 GPU 端瞬间隐藏原版 2D 纸片海浪，搭配 PBR 海洋呈现极净丝滑镜面海（随时可切回）。", "Instantly hides vanilla 2D paper sea wave sprites on the GPU for an ultra-clean PBR mirror ocean (reversible anytime).")
    S("vol_edge_fog", 0.15, "%.0f%%", 100, nil, "世界海界边缘体积雾", "World-Edge Ocean Mist", "在世界深海/虚空边缘自动平铺缓慢飘动的大尺度受光海雾，柔化地图尽头锯齿边界。0 为关闭。", "Drifting horizontal lightmap-lit mist blanketing ocean & abyss world edges to soften the void boundary. 0 = off.")
    S("glint_str", 0.10, "%.0f%%", 100, "native", "浅滩波光焦散", "Shallow Sea Caustics", "仅在浅滩水底出现的清澈焦散光纹，深海保持沉静不脏。需 DLL。", "Crisp sunlit caustics restricted to shallow water so deep ocean stays calm. Needs DLL.")
    S("glint_density", 0.04, "%.2f", 1, "native", "光纹锐利度", "Sparkle Sharpness", "光纹线条的清晰程度。", "How crisp the light patterns are.")
    S("glint_grain", 0.15, "%.2f", 1, "native", "光纹颗粒大小", "Sparkle Grain", "光纹是细碎还是粗大。", "Whether sparkles are fine or coarse.")
    S("glint_soft", 0.10, "%.0f%%", 100, "native", "浅滩与海色融合", "Shallows Blend", "浅水沙底与海水颜色融合程度。", "How the sandy bottom blends into the sea color.")
    S("water_refl_str", 0.10, "%.0f%%", 100, "native", "1024 水面与水洼倒影", "Water & Puddle Refl", "1024 高清预乘倒影（无黑边），海边与雨天水洼按需开启，晴天内陆/洞穴 0 消耗。", "Crisp 1024 premultiplied reflections (zero dark halo) for ocean & rain puddles; 0.00ms dry inland or caves.")
    S("water_refl_ripple", 0.10, "%.0f%%", 100, "native", "倒影波动", "Reflection Ripple", "倒影随海浪晃动扭曲的程度。", "How much reflections wobble with the waves.")
    Tg("wind_sway_enabled", "植被风动（开关）", "Foliage Sway (switch)", "草和树微风摇曳，走过草丛会被拨开。", "Grass and trees sway in the breeze and part when you walk through.")
    S("wind_sway_strength", 0.10, "%.0f%%", 100, "native", "微风摇曳幅度", "Breeze Strength", "草木摇摆幅度。", "How much plants sway.")
    S("wind_wake_strength", 0.10, "%.0f%%", 100, "native", "穿行拨草幅度", "Walk-Through Parting", "走过草丛时被拨开的幅度。", "How much grass parts as you walk through.")
    F("env", "雨天物理湿面（总开关）", "Physical Rain Wetness (master)", "4 类地皮物理湿润暗化、水洼真实倒影、雨滴涟漪与篝火拉丝高光（晴天/洞穴 0 消耗）。", "4-turf physical wet BRDF, real puddle reflections, rain ripples & campfire specular streaks (0.00ms dry/caves).")
    S("env_str", 0.15, "%.0f%%", 100, "env", "雨天湿面强度", "Wet Surface Strength", "雨天湿润暗化、水洼倒影与火光拉丝高光的强度。", "Strength of rainy wet darkening, puddle reflections & firelight streaks.")

    -- Motion & Combat
    E("skeletal", "skeletal", "240Hz 超顺滑补帧", "240Hz Ultra-Smooth", "让角色、怪物、粒子、镜头从 30 帧变丝滑，不影响联机判定。", "Characters, mobs, particles and camera glide smoothly. Gameplay unaffected.")
    S("anim_crossfade", 5.0, "%.0fms", 1, "skel", "动作切换融合", "Action Blend Time", "跑→停、跑→砍之间平滑过渡，单位毫秒。", "Smooth transitions between run, stop and attack (milliseconds).")
    S("anim_spline", 0.10, "%.0f%%", 100, "skel", "曲线平滑", "Curve Smoothing", "让肢体摆动更圆润不生硬，100% 最平滑。", "Rounder, less stiff limb motion. 100% = smoothest.")
    S("walk_damping", 0.10, "%.0f%%", 100, nil, "角色走位阻尼", "Walk Damping", "关闭延迟补偿时的角色平滑微预测阻尼（0% 极速直通，100% 推荐平衡，不改画质预设）。", "Character movement smoothing damping when Lag Compensation is off (0% crisp raw, 100% balanced; does not alter visual preset).")
    S("camera_damping", 0.10, "%.0f%%", 100, nil, "镜头云台阻尼", "Camera Damping", "高刷镜头跟随、Q/E 旋转与缩放的柔和二阶云台阻尼（0% 直通，100% 丝滑，不改画质预设）。", "High-refresh 2nd-order gimbal damping for camera follow, Q/E rotate & zoom (0% raw, 100% silky; does not alter visual preset).")
    S("vfx_footsteps", 0.15, "%.0f%%", 100, nil, "角色地皮微尘", "Footstep Particles", "跑动/骑牛时按地皮带起脚步尘、冬日雪沫、雨天水花和草叶（站立 0 消耗）。0 为关闭。", "Velocity-driven dust, snow puffs, rain splashes & grass rustle when moving. 0 = off.")
    Tg("hitfeel_enabled", "打击感表演（总开关）", "Hit-Feel (master)", "开启后，挥砍与受击会有顿帧、前冲、闪光与落地物理碎屑（零屏幕晃动）。只改显示，不改判定。", "Adds hit-stop, strike lunge, flash & ground-physics impact sparks (zero screen shake). Visual only.")
    S("hitfeel_hitstop", 0.15, "%.0f%%", 100, "hit", "卡肉顿帧", "Hit Stop", "命中时画面微微定格，手感更扎实。", "A tiny freeze on impact for a heavier feel.")
    S("hitfeel_recoil", 0.15, "%.0f%%", 100, "hit", "受击震颤与弹性", "Recoil & Squash", "被打的一方会震一下、被压扁再弹回。", "The target shakes, squashes and bounces back.")
    S("hitfeel_flash", 0.15, "%.0f%%", 100, "hit", "受击闪光", "Hit Flash", "被打的瞬间闪一下亮光。", "A bright flash the instant something is hit.")
    S("hitfeel_campunch", 0.15, "%.0f%%", 100, "hit", "出招前冲回弹", "Strike Lunge", "出刀命中时角色沿出招方向轻微前冲再回弹，零镜头晃动不晕屏。", "Character leans slightly into each strike and settles back. Zero screen shake.")
    S("hitfeel_vfx", 0.15, "%.0f%%", 100, "hit", "刀光火花与碎屑", "Slash & Impact FX", "挥砍月牙刀光、刀尖流光、命中局部地光，以及真落地物理的木屑/碎石/火星。", "Slash arcs, weapon-tip glints, localized hit glow, plus ground-physics wood chips, rocks & sparks.")

    -- System
    E("lowlat", "lowlat", "低延迟操作", "Low-Latency Input", "减少操作到画面反馈的延迟，急甩鼠标也不丢点击。", "Less delay from input to screen, and fast mouse flicks never drop clicks.")
    E("clipcursor", "clip", "双屏防甩出鼠标", "Dual-Monitor Cursor Lock", "多显示器时鼠标不会被甩出游戏窗口（暂停/切屏自动解除）。", "Keeps the mouse inside the game on multi-monitor setups (auto-unlocks on pause/Alt-Tab).")
    E("hudmode", "hud", "右上角性能显示", "Performance Overlay", "点击切换：简洁 / 详细 / 隐藏。", "Click to cycle: Compact / Detailed / Hidden.")
    E("modlang", "lang", "界面语言（点击切换）", "Interface Language (Click)", "切换面板、HUD 与设置语言：自动(跟随游戏) -> 简体中文 -> English -> 日本語 -> 한국어（控制台 c_hshud('ja') 可用）。", "Cycle panel, HUD & options language: Auto (Game) -> ZH -> EN -> JA -> KO (or console: c_hshud('ja')).")

    -- ========================================================================
    -- HOME (Simple mode): style cards, 6 feature toggles, 4 sliders, HW tier strip
    -- ========================================================================
    local tab1 = tab_roots[1]
    do
        local _, btxt = AddSectionBanner(tab1, 221, "画面风格方案", "Visual Style", { 0.16, 0.14, 0.10, 0.88 })
        if btxt then
            btxt:SetRegionSize(296, 18)
            btxt:SetHAlign(G.ANCHOR_LEFT)
            btxt:SetPosition(-56, 222, 0)
        end
        local pc = UI.preset_card
        pc.home_open_bg = NewPill(tab1, 158, 222, 94, 20, 0.16, 0.21, 0.28, 0.94, false, true)
        pc.home_open_btn = NewButton(tab1, 158, 222, 94, 20, T("8 套预设 →", "8 Presets →"), 13, function()
            if UI.TogglePresetCard then UI.TogglePresetCard() end
        end)
        pc.home_open_btn:SetTextColour(0.98, 0.86, 0.56, 1.0)
        pc.home_open_btn:SetTextFocusColour(1.0, 0.98, 0.82, 1.0)
    end
    local home_cards = {}
    for pid = 0, 3 do
        local cx = -156 + pid * 104
        local cbg = NewPill(tab1, cx, 183, 98, 46, 0.088, 0.104, 0.142, 0.92, false, false)
        local cborder = NewPillRim(tab1, cx, 183, 98, 46, 0.95, 0.74, 0.36, 0.0)
        local cname = NewText(tab1, 15, "", cx, 192, 92, 20, nil, 0.92, 0.94, 0.98, 1.0)
        local cdesc = NewText(tab1, 13, "", cx, 174, 92, 16, nil, 0.60, 0.68, 0.78, 0.95)
        NewButton(tab1, cx, 183, 98, 46, nil, nil, function()
            api.SetPreset(pid)
            DoRefresh()
        end)
        home_cards[#home_cards + 1] = { id = pid, border = cborder, bg = cbg, name = cname, desc = cdesc }
    end

    AddSectionBanner(tab1, 144, "核心体验开关", "Core Features", { 0.10, 0.18, 0.20, 0.88 })
    local home_defs = {
        { src = "bundle", key = "smooth", zh = "240 帧超顺滑", en = "Ultra-Smooth 240 FPS",
          hzh = "角色、怪物、镜头动作从 30 帧变丝滑", hen = "Characters, mobs & camera glide smoothly",
          dzh = "让角色、怪物、粒子、镜头从 30 帧变丝滑，不影响联机判定。", den = "Characters, mobs, particles and camera glide smoothly. Gameplay unaffected." },
        { src = "bundle", key = "lowlat", zh = "低延迟操作", en = "Low-Latency Input",
          hzh = "走位、攻击响应更快，急甩鼠标不丢点击", hen = "Faster response; fast mouse flicks never miss",
          dzh = "减少操作到画面反馈的延迟，急甩鼠标也不丢点击。", den = "Less delay from input to screen, and fast flicks never drop clicks." },
        { src = "bundle", key = "clarity", zh = "画面更清晰", en = "Sharper Picture",
          hzh = "线条锐利、斜视角贴图不糊", hen = "Crisp lines; angled textures stay clear",
          dzh = "同时开启边缘锐化、16× 各向异性与贴图防发糊。", den = "Turns on edge sharpening, 16x anisotropic filtering and anti-blur textures together." },
        { src = "bundle", key = "glow", zh = "柔光与接地阴影", en = "Soft Glow & Contact Shadow",
          hzh = "火光有柔和光晕，脚下有接地阴影", hen = "Soft halos around fire; shadows under feet",
          dzh = "同时开启柔光泛光与脚下接地阴影。泛光需在游戏设置里打开。", den = "Turns on soft bloom and contact shadows. Bloom must be enabled in game settings." },
        { src = "bundle", key = "world3d", zh = "立体光影与氛围微粒", en = "3D Light, Shadows & Atmosphere",
          hzh = "长影、立体受光、倒影、篝火火星与光尘", hen = "Long shadows, 3D lighting, reflections, embers & motes",
          dzh = "开启长影、3D 立体受光、水面倒影、植被风动，以及篝火火星与环境光尘。", den = "Long shadows, 3D surface light, reflections, foliage sway, fire embers & ambient motes." },
        { src = "bundle", key = "hitfeel", zh = "无震动打击感与脚步尘", en = "Zero-Shake Hit-Feel & Footsteps",
          hzh = "卡肉前冲、手绘落地碎屑火星与地皮脚步尘", hen = "Hit-stop, lunge, ground-physics sparks & footsteps",
          dzh = "挥砍与受击的顿帧、出招前冲、落地木屑/碎石/火星及角色地皮微尘（零屏幕晃动）。", den = "Hit-stop, strike lunge, ground-physics wood chips/rocks/sparks & footstep dust (zero screen shake)." },
    }
    for i = 1, #home_defs do
        home_defs[i].big = true
        AddToggleRow(tab1, 116 - (i - 1) * 33, 31, home_defs[i], 0, UI.L.full_w)
    end

    AddSectionBanner(tab1, -79, "常用快速微调（点数值复位）", "Quick Tuning (Click Value to Reset)", { 0.14, 0.14, 0.20, 0.88 })
    local home_slider_keys = { "sharp", "bloom_str", "shadow_density", "temp" }
    for i = 1, #home_slider_keys do
        AddStepperRow(tab1, -104 - (i - 1) * 26, 24, ROWS[home_slider_keys[i]], 0, UI.L.full_w)
    end

    -- GPU Compute Clarity Grade Quick Strip (synced with Pro Tab 2)
    do
        local cl = NewText(tab1, 13, T("画质清晰", "Clarity"), -172, -211, 66, 20, G.ANCHOR_LEFT, 0.82, 0.88, 0.95, 0.96)
        local cdefs = {
            { id = 0, zh = "原版", en = "Vanilla",
              dzh = "原版纯净分辨率与过滤，GPU 计算开销 0.00ms。",
              den = "Stock filtering and resolution; 0.00ms GPU compute." },
            { id = 1, zh = "清晰", en = "HD",
              dzh = "16×AF + 全分辨率光照 + 负LOD防糊 + BCAS 锐化（核显也能稳）。",
              den = "16x AF + 1.0x LightMap + negative LOD + BCAS (runs fast on any GPU)." },
            { id = 2, zh = "超清", en = "UltraHD",
              dzh = "开启 16位半浮点 HDR 光照 + OpenGL 计算着色器 2D 定向抗锯齿与墨线精修。",
              den = "16F HDR LightMap + OpenGL Compute 2D edge-directed AA & ink polish." },
            { id = 3, zh = "蓝光", en = "BluRay",
              dzh = "虚拟 4K 2× 超分重建 + 4×4 Lanczos 超采样回屏 + 4096 超清阴影（释放 RTX 算力）。",
              den = "Virtual-4K 2x reconstruction + 4x4 Lanczos resolve + 4096 ShadowMask." },
        }
        local cbgs, cbtns = {}, {}
        for i = 1, 4 do
            local d = cdefs[i]
            local bx = -94 + (i - 1) * 86
            local bg = NewPill(tab1, bx, -211, 82, 22, 0.10, 0.12, 0.17, 0.92, false, true)
            local btn = NewButton(tab1, bx, -211, 82, 22, T(d.zh, d.en), 13, function()
                if type(api.SetClarityGrade) == "function" then
                    api.SetClarityGrade(d.id)
                    DoRefresh()
                end
            end)
            btn:SetTextColour(0.84, 0.88, 0.94, 1.0)
            btn:SetTextFocusColour(1.0, 0.98, 0.78, 1.0)
            cbgs[d.id] = bg
            cbtns[d.id] = { btn = btn, zh = d.zh, en = d.en }
        end
        UI.clarity_groups[#UI.clarity_groups + 1] = { lbl = cl, lbl_zh = "画质清晰", lbl_en = "Clarity", bgs = cbgs, btns = cbtns }
    end

    -- Hardware Performance Tier Quick Strip (synced with Pro Tab 7)
    do
        local hl = NewText(tab1, 13, T("硬件档位", "PC Tier"), -172, -242, 66, 20, G.ANCHOR_LEFT, 0.82, 0.88, 0.95, 0.96)
        local defs = {
            { id = 0, zh = "省电低配", en = "Low Spec" },
            { id = 1, zh = "均衡标准", en = "Balanced" },
            { id = 2, zh = "高端解放", en = "Unleashed" },
        }
        local bgs, btns = {}, {}
        for i = 1, 3 do
            local d = defs[i]
            local bx = -82 + (i - 1) * 114
            local bg = NewPill(tab1, bx, -242, 108, 22, 0.10, 0.12, 0.17, 0.92, false, true)
            local btn = NewButton(tab1, bx, -242, 108, 22, T(d.zh, d.en), 13, function()
                if type(api.SetHardwareTier) == "function" then
                    api.SetHardwareTier(d.id)
                    DoRefresh()
                end
            end)
            btn:SetTextColour(0.84, 0.88, 0.94, 1.0)
            btn:SetTextFocusColour(1.0, 0.98, 0.78, 1.0)
            bgs[d.id] = bg
            btns[d.id] = { btn = btn, zh = d.zh, en = d.en }
        end
        UI.hw_groups[#UI.hw_groups + 1] = { lbl = hl, lbl_zh = "硬件档位", lbl_en = "PC Tier", bgs = bgs, btns = btns }
    end

    MakeSlotRow(tab1, -275, 0, UI.L.full_w)

    -- Bottom bar: restore vanilla | share | go Pro
    local function HomeBottomButton(x, w, tint)
        local bgw = NewPill(tab1, x, -312, w, 30, tint[1], tint[2], tint[3], tint[4], false, false)
        return bgw
    end
    HomeBottomButton(-140, 132, { 0.24, 0.17, 0.10, 0.94 })
    local home_reset_btn = NewButton(tab1, -140, -312, 132, 30, T("恢复原版纯净", "Restore Vanilla"), 14, function()
        api.SetPreset(0)
        DoRefresh()
    end)
    home_reset_btn:SetTextColour(0.98, 0.86, 0.56, 1.0)
    home_reset_btn:SetTextFocusColour(1.0, 0.96, 0.78, 1.0)

    HomeBottomButton(0, 132, { 0.24, 0.20, 0.11, 0.94 })
    local share_open_btn = NewButton(tab1, 0, -312, 132, 30, T("分享 / 导入方案码", "Share / Import"), 15)
    share_open_btn:SetTextColour(1.0, 0.90, 0.62, 1.0)
    share_open_btn:SetTextFocusColour(1.0, 0.98, 0.80, 1.0)

    HomeBottomButton(140, 132, { 0.12, 0.24, 0.30, 0.94 })
    local home_pro_btn = NewButton(tab1, 140, -312, 132, 30, T("专业调参 >>", "Pro Tuning >>"), 15, function()
        panel_ui_mode = "pro"
        if type(api.SetUiMode) == "function" then pcall(api.SetUiMode, "pro") end
        if ApplyMode then ApplyMode() end
        DoRefresh()
    end)
    home_pro_btn:SetTextColour(0.68, 0.92, 1.0, 1.0)
    home_pro_btn:SetTextFocusColour(0.88, 0.98, 1.0, 1.0)


    -- =========================================================================
    -- Floating Share & JSON Library Card (docked left of Studio Panel, zero pause!)
    -- Strict 3-Phase Transactional Import: Validate -> Atomic Apply -> Persist
    -- =========================================================================
    local SW, SH = 356, 480
    local share_card = panel:AddChild(Widget("HS_ShareCodeCard"))
    share_card:SetPosition(-(W * 0.5 + SW * 0.5 + 10), -10, 0)
    share_card:Hide()
    local share_card_visible = false
    do
        local orig_sc_oc = share_card.OnControl or (type(Widget) == "table" and Widget.OnControl)
        share_card.OnControl = function(self, control, down, ...)
            if not panel_visible or not share_card_visible then return false end
            if type(orig_sc_oc) == "function" then
                return orig_sc_oc(self, control, down, ...)
            end
            return false
        end
    end
    UI.ReleaseTextFocus = function(clear_panel_focus)
        local had_text_focus = false
        local fe = rawget(G, "TheFrontEnd")
        if type(UI.text_edits) == "table" then
            for i = 1, #UI.text_edits do
                local ed = UI.text_edits[i]
                if ed then
                    local is_ed_focused = ed.editing or ed.focus or (fe and fe.textProcessorWidget == ed)
                    if is_ed_focused then
                        had_text_focus = true
                    end
                    if ed.SetEditing then pcall(ed.SetEditing, ed, false) end
                    if fe and fe.textProcessorWidget == ed and fe.SetForceProcessTextInput then
                        pcall(fe.SetForceProcessTextInput, fe, false, ed)
                    end
                    if is_ed_focused and ed.ClearFocus then
                        pcall(ed.ClearFocus, ed)
                    end
                end
            end
        end
        if clear_panel_focus == false then
            if had_text_focus and fe and fe.ClearFocus then
                pcall(fe.ClearFocus, fe)
            end
            return
        end
        local had_focus = had_text_focus
        if (root and root.focus) or (share_card and share_card.focus) or (panel and panel.focus) then
            had_focus = true
        end
        if root and root.ClearFocus then
            pcall(root.ClearFocus, root)
        end
        if had_focus and fe and fe.ClearFocus then
            pcall(fe.ClearFocus, fe)
        end
    end

    NewNineSlice(share_card, "sh9", 18, 0, -4, SW + 30, SH + 30, 0.0, 0.0, 0.0, 0.62)
    local sc_bg = NewNineSlice(share_card, "r12", 12, 0, 0, SW, SH, 0.055, 0.062, 0.088, 0.98, true)
    NewAtlasImg(share_card, "grad_v.tex", 0, SH * 0.5 - 22, SW - 4, 42, 0.14, 0.16, 0.22, 0.65)
    local sc_border = NewNineSlice(share_card, "rim12", 12, 0, 0, SW + 2, SH + 2, 0.88, 0.70, 0.36, 0.76)

    local sc_title = share_card:AddChild(Text(FONT_BODY, 18, T("HyperShade · 方案分享与视觉闭环", "HyperShade · Share & Look Match")))
    sc_title:SetPosition(-16, SH * 0.5 - 22, 0)
    sc_title:SetColour(0.96, 0.86, 0.58, 1.0)

    NewPill(share_card, SW * 0.5 - 20, SH * 0.5 - 22, 26, 22, 0.20, 0.10, 0.12, 0.90, false, true)
    NewAtlasImg(share_card, "ico_close.tex", SW * 0.5 - 20, SH * 0.5 - 22, 11, 11, 0.98, 0.62, 0.62, 1.0)
    local sc_close = share_card:AddChild(ImageButton("images/global_redux.xml", "blank.tex", "spinner_focus.tex"))
    sc_close.scale_on_focus = false
    sc_close.move_on_click = false
    sc_close:ForceImageSize(28, 22)
    sc_close:SetPosition(SW * 0.5 - 20, SH * 0.5 - 22, 0)
    sc_close:SetText("")
    sc_close:SetOnClick(function()
        share_card_visible = false
        if UI.ReleaseTextFocus then UI.ReleaseTextFocus() end
        share_card:Hide()
    end)

    local sc_top_div = NewAtlasImg(share_card, "divider_fade.tex", 0, SH * 0.5 - 39, SW - 18, 2, 0.90, 0.72, 0.38, 0.58)

    -- Current scheme summary row ("当前方案：xxx" + green "已保存" badge + subtitle)
    local sc_cur_lbl = share_card:AddChild(Text(FONT_BODY, 15, T("当前方案：原版纯净", "Active: Vanilla Pure")))
    sc_cur_lbl:SetRegionSize(SW - 96, 20)
    sc_cur_lbl:SetHAlign(G.ANCHOR_LEFT)
    sc_cur_lbl:SetPosition(-36, 184, 0)
    sc_cur_lbl:SetColour(0.96, 0.96, 0.98, 1.0)

    local sc_saved_bg = NewPill(share_card, SW * 0.5 - 41, 184, 58, 20, 0.11, 0.32, 0.19, 0.96, false, true)

    local sc_saved_txt = share_card:AddChild(Text(FONT_BODY, 12, T("已保存", "Saved")))
    sc_saved_txt:SetPosition(SW * 0.5 - 41, 184, 0)
    sc_saved_txt:SetColour(0.56, 1.0, 0.72, 1.0)

    local sc_sub_lbl = share_card:AddChild(Text(FONT_BODY, 12, T("自定义着色器参数 · 留空标题可生成极致短码", "Custom shader params · blank title = shortest code")))
    sc_sub_lbl:SetRegionSize(SW - 24, 16)
    sc_sub_lbl:SetHAlign(G.ANCHOR_LEFT)
    sc_sub_lbl:SetPosition(0, 165, 0)
    sc_sub_lbl:SetColour(0.66, 0.72, 0.80, 0.92)

    local function MakeOptionalTextEdit(parent, px, py, ew, eh, limit, prompt_s)
        local bg_i = NewPill(parent, px, py, ew, eh, 0.03, 0.04, 0.06, 0.94, false, true)
        if TextEdit ~= nil then
            local ok_e, ed = pcall(function()
                return TextEdit(FONT_BODY, 14, "")
            end)
            if ok_e and ed then
                parent:AddChild(ed)
                if ed.SetForceEdit then ed:SetForceEdit(true) end
                UI.text_edits[#UI.text_edits + 1] = ed
                ed:SetPosition(px, py, 0)
                if ed.SetRegionSize then ed:SetRegionSize(ew - 10, eh - 2) end
                if ed.SetHAlign then ed:SetHAlign(G.ANCHOR_LEFT) end
                if ed.SetTextLengthLimit then ed:SetTextLengthLimit(limit) end
                if ed.EnableScrollEditWindow then ed:EnableScrollEditWindow(true) end
                if ed.SetIdleTextColour then ed:SetIdleTextColour(0.92, 0.95, 0.98, 1.0) end
                if ed.SetEditTextColour then ed:SetEditTextColour(1.0, 0.96, 0.78, 1.0) end
                if ed.SetEditCursorColour then ed:SetEditCursorColour(1.0, 0.85, 0.45, 1.0) end
                if ed.SetTextPrompt then ed:SetTextPrompt(prompt_s, { 0.52, 0.56, 0.64, 0.85 }) end
                return ed, true
            end
        end
        local fb = parent:AddChild(Text(FONT_BODY, 13, prompt_s))
        fb:SetRegionSize(ew - 10, eh - 2)
        fb:SetHAlign(G.ANCHOR_LEFT)
        fb:SetPosition(px, py, 0)
        fb:SetColour(0.75, 0.82, 0.90, 0.92)
        return fb, false
    end

    local function ReadEditString(w, is_edit)
        if not w then return "" end
        if is_edit and type(w.GetLineEditString) == "function" then
            local ok_g, s = pcall(w.GetLineEditString, w)
            if ok_g and type(s) == "string" then return s end
        end
        if type(w.GetString) == "function" then
            local ok_g, s = pcall(w.GetString, w)
            if ok_g and type(s) == "string" then return s end
        end
        return ""
    end

    local sc_name_ed, sc_name_is_ed = MakeOptionalTextEdit(share_card, 0, 140, SW - 24, 24, 36, T("方案标题（可选，如：暗黑童话）", "Preset title (optional)"))

    -- Share code preview strip + integrated Copy button on the right
    local sc_code_bg = NewPill(share_card, 0, 106, SW - 24, 32, 0.05, 0.08, 0.11, 0.95, false, true)

    local sc_code_txt = share_card:AddChild(Text(FONT_NUM, 13, ""))
    sc_code_txt:SetRegionSize(SW - 120, 24)
    sc_code_txt:SetHAlign(G.ANCHOR_LEFT)
    sc_code_txt:SetPosition(-44, 106, 0)
    sc_code_txt:SetColour(0.54, 1.0, 0.74, 0.98)

    local sc_status_bg = NewNineSlice(share_card, "r12", 10, 0, -196, SW - 24, 54, 0.10, 0.13, 0.17, 0.90)

    local sc_status_txt = share_card:AddChild(Text(FONT_BODY, 12, ""))
    sc_status_txt:SetRegionSize(SW - 32, 48)
    sc_status_txt:SetPosition(0, -196, 0)
    sc_status_txt:SetColour(0.80, 0.88, 0.96, 0.95)

    local function SetShareStatus(kind, msg)
        if kind == "ok" then
            sc_status_bg:SetTint(0.09, 0.24, 0.15, 0.94)
            sc_status_txt:SetColour(0.52, 1.0, 0.70, 1.0)
        elseif kind == "err" then
            sc_status_bg:SetTint(0.32, 0.10, 0.10, 0.94)
            sc_status_txt:SetColour(1.0, 0.68, 0.68, 1.0)
        else
            sc_status_bg:SetTint(0.10, 0.14, 0.20, 0.90)
            sc_status_txt:SetColour(0.82, 0.90, 1.0, 0.96)
        end
        sc_status_txt:SetString(msg)
    end

    local sc_copy_bg = NewPill(share_card, SW * 0.5 - 57, 106, 82, 24, 0.16, 0.32, 0.22, 0.96, false, true)

    local sc_copy_btn = share_card:AddChild(ImageButton("images/global_redux.xml", "blank.tex", "spinner_focus.tex"))
    sc_copy_btn.scale_on_focus = false
    sc_copy_btn.move_on_click = false
    sc_copy_btn:ForceImageSize(82, 24)
    sc_copy_btn:SetPosition(SW * 0.5 - 57, 106, 0)
    sc_copy_btn:SetText(T("复制分享码", "Copy Code"))
    sc_copy_btn:SetTextSize(13)
    sc_copy_btn:SetFont(FONT_BODY)
    sc_copy_btn:SetTextColour(0.70, 1.0, 0.80, 1.0)
    sc_copy_btn:SetOnClick(function()
        if type(api.ExportShareCode) ~= "function" then
            if UI.ReleaseTextFocus then UI.ReleaseTextFocus(false) end
            return
        end
        UI.lang_now = GetUiLang()
        UI.zh_now = (UI.lang_now == "zh")
        local title_in = ReadEditString(sc_name_ed, sc_name_is_ed)
        if UI.ReleaseTextFocus then UI.ReleaseTextFocus(false) end
        local code, copied, diffs = api.ExportShareCode(title_in)
        sc_code_txt:SetString(code)
        if copied then
            SetShareStatus("ok", TrFmtLang(UI.lang_now,
                "已复制到剪贴板！（%d 字符 · 含 %d 项参数差异）",
                "Copied to clipboard! (%d chars, %d diffs)",
                #code, diffs or 0))
        else
            if G.print then G.print("[HyperSmooth Share] " .. tostring(code)) end
            SetShareStatus("info", TrFmtLang(UI.lang_now,
                "已生成分享码（%d 字，已输出控制台；装新版DLL可一键复制）",
                "Generated (%d chars, printed to console; DLL enables 1-click copy)",
                #code))
        end
        if panel_refresh_fn then panel_refresh_fn() end
    end)

    local sc_json_bg = NewPill(share_card, 0, 73, SW - 24, 24, 0.13, 0.19, 0.27, 0.94, false, true)

    local sc_json_btn = share_card:AddChild(ImageButton("images/global_redux.xml", "blank.tex", "spinner_focus.tex"))
    sc_json_btn.scale_on_focus = false
    sc_json_btn.move_on_click = false
    sc_json_btn:ForceImageSize(SW - 24, 24)
    sc_json_btn:SetPosition(0, 73, 0)
    sc_json_btn:SetText(T("导出全部方案至 hypersmooth_presets.json", "Export All to hypersmooth_presets.json"))
    sc_json_btn:SetTextSize(13)
    sc_json_btn:SetFont(FONT_BODY)
    sc_json_btn:SetTextColour(0.76, 0.92, 1.0, 1.0)
    sc_json_btn:SetOnClick(function()
        if UI.ReleaseTextFocus then UI.ReleaseTextFocus(false) end
        if type(api.ExportJsonLibrary) == "function" then
            UI.lang_now = GetUiLang()
            UI.zh_now = (UI.lang_now == "zh")
            local _, cnt = api.ExportJsonLibrary()
            SetShareStatus("ok", TrFmtLang(UI.lang_now,
                "已导出 hypersmooth_presets.json（共 %d 套方案）",
                "Exported hypersmooth_presets.json (%d presets)",
                cnt or 0))
        end
    end)

    local sc_div = NewAtlasImg(share_card, "divider_fade.tex", 0, 52, SW - 18, 2, 0.88, 0.70, 0.36, 0.48)

    local sc_imp_lbl = share_card:AddChild(Text(FONT_BODY, 14, T("导入其他玩家的方案（先校验、再应用、最后保存）", "Import Player Preset (Validate -> Apply -> Save)")))
    sc_imp_lbl:SetRegionSize(SW - 24, 20)
    sc_imp_lbl:SetHAlign(G.ANCHOR_LEFT)
    sc_imp_lbl:SetPosition(0, 34, 0)
    sc_imp_lbl:SetColour(0.92, 0.94, 0.98, 0.96)

    local sc_imp_ed, sc_imp_is_ed = MakeOptionalTextEdit(share_card, 0, 6, SW - 24, 26, 384, T("粘贴 HS1- 分享码（留空则读剪贴板）", "Paste HS1-... share code (blank = read clipboard)"))

    local function GetImportCandidateText()
        local s = ReadEditString(sc_imp_ed, sc_imp_is_ed)
        if type(s) == "string" and #(s:match("^%s*(.-)%s*$") or "") > 0 then
            return s
        end
        if type(api.ReadClipboard) == "function" then
            local cb = api.ReadClipboard()
            if type(cb) == "string" and #cb > 0 then
                if sc_imp_is_ed and sc_imp_ed.SetString then pcall(sc_imp_ed.SetString, sc_imp_ed, cb) end
                return cb
            end
        end
        return ""
    end

    -- Button 1: Dry-Run Validate ONLY (touches ZERO live settings!)
    local sc_chk_bg = NewPill(share_card, -118, -30, 96, 26, 0.16, 0.20, 0.28, 0.94, false, true)

    local sc_chk_btn = share_card:AddChild(ImageButton("images/global_redux.xml", "blank.tex", "spinner_focus.tex"))
    sc_chk_btn.scale_on_focus = false
    sc_chk_btn.move_on_click = false
    sc_chk_btn:ForceImageSize(96, 26)
    sc_chk_btn:SetPosition(-118, -30, 0)
    sc_chk_btn:SetText(T("导入前校验", "Validate"))
    sc_chk_btn:SetTextSize(14)
    sc_chk_btn:SetFont(FONT_BODY)
    sc_chk_btn:SetTextColour(0.78, 0.92, 1.0, 1.0)
    sc_chk_btn:SetOnClick(function()
        if type(api.ValidateShareCode) ~= "function" then
            if UI.ReleaseTextFocus then UI.ReleaseTextFocus(false) end
            return
        end
        UI.lang_now = GetUiLang()
        UI.zh_now = (UI.lang_now == "zh")
        local raw = GetImportCandidateText()
        if UI.ReleaseTextFocus then UI.ReleaseTextFocus(false) end
        local ok, err, st = api.ValidateShareCode(raw)
        if ok and st then
            local nm = (#st.name > 0) and ("[" .. st.name .. "] ") or ""
            SetShareStatus("ok", TrFmtLang(UI.lang_now,
                "校验通过：%s基底=预设%d · 改动%d项（尚未覆盖）",
                "Valid: %sbase=%d, %d diffs (not applied yet)",
                nm, st.base_id or 0, st.diff_count or 0))
        else
            SetShareStatus("err", tostring(err or T("校验失败（原配置未改动）", "Invalid code (config unchanged)")))
        end
    end)

    -- Button 2: Transactional Paste & Safe Import (Validate -> Atomic Apply -> Persist!)
    local sc_go_bg = NewPill(share_card, 4, -30, 140, 26, 0.28, 0.22, 0.11, 0.96, false, true)

    local sc_go_btn = share_card:AddChild(ImageButton("images/global_redux.xml", "blank.tex", "spinner_focus.tex"))
    sc_go_btn.scale_on_focus = false
    sc_go_btn.move_on_click = false
    sc_go_btn:ForceImageSize(140, 26)
    sc_go_btn:SetPosition(4, -30, 0)
    sc_go_btn:SetText(T("安全导入并应用", "Safe Import"))
    sc_go_btn:SetTextSize(14)
    sc_go_btn:SetFont(FONT_BODY)
    sc_go_btn:SetTextColour(1.0, 0.90, 0.60, 1.0)
    sc_go_btn:SetOnClick(function()
        if type(api.ImportShareCode) ~= "function" then
            if UI.ReleaseTextFocus then UI.ReleaseTextFocus(false) end
            return
        end
        UI.lang_now = GetUiLang()
        UI.zh_now = (UI.lang_now == "zh")
        local raw = GetImportCandidateText()
        if UI.ReleaseTextFocus then UI.ReleaseTextFocus(false) end
        local ok, err, st = api.ImportShareCode(raw)
        if ok and st then
            local nm = (#st.name > 0) and ("[" .. st.name .. "] ") or ""
            SetShareStatus("ok", TrFmtLang(UI.lang_now,
                "校验并导入成功：%s已应用 %d 项并保存",
                "Imported %s(%d params applied & saved)",
                nm, st.diff_count or 0))
            if panel_refresh_fn then panel_refresh_fn() end
        else
            SetShareStatus("err", tostring(err or T("导入中止：原配置未被覆盖", "Import aborted: config untouched")))
        end
    end)

    -- Button 3: 1-Click Undo Last Import
    local sc_undo_bg = NewPill(share_card, 124, -30, 80, 26, 0.22, 0.15, 0.18, 0.94, false, true)

    local sc_undo_btn = share_card:AddChild(ImageButton("images/global_redux.xml", "blank.tex", "spinner_focus.tex"))
    sc_undo_btn.scale_on_focus = false
    sc_undo_btn.move_on_click = false
    sc_undo_btn:ForceImageSize(80, 26)
    sc_undo_btn:SetPosition(124, -30, 0)
    sc_undo_btn:SetText(T("撤销导入", "Undo"))
    sc_undo_btn:SetTextSize(14)
    sc_undo_btn:SetFont(FONT_BODY)
    sc_undo_btn:SetTextColour(0.95, 0.78, 0.82, 1.0)
    sc_undo_btn:SetOnClick(function()
        if UI.ReleaseTextFocus then UI.ReleaseTextFocus(false) end
        if type(api.UndoLastImport) == "function" and api.UndoLastImport() then
            UI.lang_now = GetUiLang()
            UI.zh_now = (UI.lang_now == "zh")
            SetShareStatus("info", T("已撤销上次导入，恢复原配置", "Reverted to previous config"))
            if panel_refresh_fn then panel_refresh_fn() end
        end
    end)

    local sc_hint = share_card:AddChild(Text(FONT_BODY, 11, T("坏码拦截 · 控制台: c_hsshare / c_hslook / c_hsjson", "Corrupt codes blocked · Console: c_hsshare / c_hslook")))
    sc_hint:SetRegionSize(SW - 24, 16)
    sc_hint:SetPosition(0, -56, 0)
    sc_hint:SetColour(0.64, 0.70, 0.78, 0.90)

    -- Visual Closed-Loop Section (stored in UI.look_card to consume 0 extra locals!)
    UI.look_card = {}
    do
        local lc = UI.look_card
        lc.div = NewAtlasImg(share_card, "divider_fade.tex", 0, -72, SW - 18, 2, 0.32, 0.66, 0.72, 0.50)

        lc.title = share_card:AddChild(Text(FONT_BODY, 14, T("视觉闭环 · 从任意截图拟合 HS1- 分享码", "Visual Closed-Loop · Match Image -> HS1-")))
        lc.title:SetRegionSize(SW - 24, 18)
        lc.title:SetHAlign(G.ANCHOR_LEFT)
        lc.title:SetPosition(0, -89, 0)
        lc.title:SetColour(0.58, 0.92, 1.0, 0.98)

        lc.sub = share_card:AddChild(Text(FONT_BODY, 11, T("Win+Shift+S/复制图片即可 · 仅映射自有可控管线（参数状态复现）", "Copy any screenshot/image · Owned pipeline knobs only (param state)")))
        lc.sub:SetRegionSize(SW - 24, 16)
        lc.sub:SetHAlign(G.ANCHOR_LEFT)
        lc.sub:SetPosition(0, -106, 0)
        lc.sub:SetColour(0.66, 0.74, 0.82, 0.92)

        local function TriggerLookMatch(mode_str)
            if UI.ReleaseTextFocus then UI.ReleaseTextFocus(false) end
            UI.lang_now = GetUiLang()
            UI.zh_now = (UI.lang_now == "zh")
            if type(api.StartLookMatch) ~= "function" then
                SetShareStatus("err", T("当前未加载视觉分析接口", "Look Match API unavailable"))
                return
            end
            SetShareStatus("info", T(
                "正在后台线程解码并拟合视觉特征（主线程 0 阻塞）...",
                "Decoding & fitting visual features on worker thread..."))
            local ok_s, detail = api.StartLookMatch(mode_str, function(ok_r, msg_r, code_r)
                if ok_r then
                    if type(code_r) == "string" and #code_r > 0 then
                        sc_code_txt:SetString(code_r)
                    end
                    SetShareStatus("ok", tostring(msg_r or ""))
                    if panel_refresh_fn then panel_refresh_fn() end
                else
                    SetShareStatus("err", tostring(msg_r or ""))
                end
            end)
            if not ok_s then
                SetShareStatus("err", tostring(detail or T("启动失败", "Start failed")))
            end
        end

        lc.cb_bg = NewPill(share_card, -84, -135, 160, 28, 0.11, 0.28, 0.34, 0.96, false, true)

        lc.cb_btn = share_card:AddChild(ImageButton("images/global_redux.xml", "blank.tex", "spinner_focus.tex"))
        lc.cb_btn.scale_on_focus = false
        lc.cb_btn.move_on_click = false
        lc.cb_btn:ForceImageSize(160, 28)
        lc.cb_btn:SetPosition(-84, -135, 0)
        lc.cb_btn:SetText(T("吸取剪贴板截图", "Match Clipboard"))
        lc.cb_btn:SetTextSize(14)
        lc.cb_btn:SetFont(FONT_BODY)
        lc.cb_btn:SetTextColour(0.68, 0.96, 1.0, 1.0)
        lc.cb_btn:SetOnClick(function() TriggerLookMatch("clipboard") end)

        lc.fr_bg = NewPill(share_card, 84, -135, 160, 28, 0.15, 0.22, 0.29, 0.94, false, true)

        lc.fr_btn = share_card:AddChild(ImageButton("images/global_redux.xml", "blank.tex", "spinner_focus.tex"))
        lc.fr_btn.scale_on_focus = false
        lc.fr_btn.move_on_click = false
        lc.fr_btn:ForceImageSize(160, 28)
        lc.fr_btn:SetPosition(84, -135, 0)
        lc.fr_btn:SetText(T("同帧捕获滤镜", "Capture Frame"))
        lc.fr_btn:SetTextSize(14)
        lc.fr_btn:SetFont(FONT_BODY)
        lc.fr_btn:SetTextColour(0.84, 0.92, 1.0, 1.0)
        lc.fr_btn:SetOnClick(function() TriggerLookMatch("same_frame") end)

        -- Prevent non-interactive share-card backdrops/labels from eating clicks or TextEdit focus.
        for _, dw in ipairs({
            sc_border, sc_top_div, sc_title, sc_cur_lbl, sc_saved_bg, sc_saved_txt, sc_sub_lbl,
            sc_code_bg, sc_code_txt, sc_status_bg, sc_status_txt, sc_copy_bg, sc_json_bg,
            sc_div, sc_imp_lbl, sc_chk_bg, sc_go_bg, sc_undo_bg, sc_hint,
            lc.div, lc.title, lc.sub, lc.cb_bg, lc.fr_bg,
        }) do
            if dw and type(dw.SetClickable) == "function" then dw:SetClickable(false) end
        end
    end

    local function RefreshShareCardHeader(snap)
        local p_zh = preset_labels_zh[snap.preset]
        local p_en = preset_labels_en[snap.preset]
        local cur_nm = (type(snap.scheme_name) == "string" and #snap.scheme_name > 0)
            and snap.scheme_name
            or ((p_zh or p_en) and T(p_zh, p_en) or T("自定义", "Custom"))
        sc_title:SetString(T("HyperShade · 方案分享与视觉闭环", "HyperShade · Share & Look Match"))
        sc_cur_lbl:SetString(T("当前方案：", "Active: ") .. cur_nm)
        sc_saved_txt:SetString(T("已保存", "Saved"))
        sc_sub_lbl:SetString(T(
            "自定义着色器参数 · 留空标题可生成极致短码",
            "Custom shader params · blank title = shortest code"))
        sc_imp_lbl:SetString(T(
            "导入其他玩家的方案（先校验、再应用、最后保存）",
            "Import Player Preset (Validate -> Apply -> Save)"))
        sc_hint:SetString(T(
            "坏码拦截 · 控制台: c_hsshare / c_hslook / c_hsjson",
            "Corrupt codes blocked · Console: c_hsshare / c_hslook"))
        if UI.look_card then
            UI.look_card.title:SetString(T("视觉闭环 · 从任意截图拟合 HS1- 分享码", "Visual Closed-Loop · Match Image -> HS1-"))
            UI.look_card.sub:SetString(T(
                "Win+Shift+S/复制图片即可 · 仅映射自有可控管线（参数状态复现）",
                "Copy any screenshot/image · Owned pipeline knobs only (param state)"))
            UI.look_card.cb_btn:SetText(T("吸取剪贴板截图", "Match Clipboard"))
            UI.look_card.fr_btn:SetText(T("同帧捕获滤镜", "Capture Frame"))
        end
        if sc_name_is_ed and sc_name_ed and sc_name_ed.SetTextPrompt then
            pcall(sc_name_ed.SetTextPrompt, sc_name_ed, T("方案标题（可选，如：暗黑童话）", "Preset title (optional)"), { 0.52, 0.56, 0.64, 0.85 })
        end
        if sc_imp_is_ed and sc_imp_ed and sc_imp_ed.SetTextPrompt then
            pcall(sc_imp_ed.SetTextPrompt, sc_imp_ed, T("粘贴 HS1- 分享码（留空则读剪贴板）", "Paste HS1-... share code (blank = read clipboard)"), { 0.52, 0.56, 0.64, 0.85 })
        end
        if share_card_visible and type(api.PreviewShareCode) == "function" then
            local preview = api.PreviewShareCode()
            if type(preview) == "string" then
                sc_code_txt:SetString(preview)
            end
        end
    end

    local function ToggleShareCard()
        share_card_visible = not share_card_visible
        if share_card_visible then
            if UI.preset_card and UI.preset_card.visible then
                UI.preset_card.visible = false
                if UI.preset_card.root then UI.preset_card.root:Hide() end
            end
            if panel_refresh_fn then panel_refresh_fn() end
            UI.lang_now = GetUiLang()
            UI.zh_now = (UI.lang_now == "zh")
            SetShareStatus("info", T(
                "已就绪：点击“复制分享码”分享当前画面，或粘贴他人分享码先校验后导入",
                "Ready: click Copy Code to share, or paste a code to validate & import"))
            share_card:Show()
            share_card:MoveToFront()
        else
            if UI.ReleaseTextFocus then UI.ReleaseTextFocus() end
            share_card:Hide()
        end
    end
    UI.ToggleShareCard = ToggleShareCard
    share_open_btn:SetOnClick(ToggleShareCard)

    -- =========================================================================
    -- Floating Curated Preset Gallery Card (8 Original Hand-Painted Looks · 2x4 Grid)
    --   - Docked left of main panel (mutually exclusive with Share Card)
    --   - Built inside UI.preset_card to consume 0 extra locals!
    -- =========================================================================
    do
        local pc = UI.preset_card
        local PW, PH = 486, 516
        pc.root = panel:AddChild(Widget("HS_PresetGalleryCard"))
        pc.root:SetPosition(-(W * 0.5 + PW * 0.5 + 10), -10, 0)
        pc.root:Hide()

        NewNineSlice(pc.root, "sh9", 18, 0, -4, PW + 30, PH + 30, 0.0, 0.0, 0.0, 0.64)
        NewNineSlice(pc.root, "r12", 12, 0, 0, PW, PH, 0.055, 0.062, 0.088, 0.98, true)
        NewAtlasImg(pc.root, "grad_v.tex", 0, PH * 0.5 - 24, PW - 4, 46, 0.14, 0.16, 0.22, 0.68)
        NewNineSlice(pc.root, "rim12", 12, 0, 0, PW + 2, PH + 2, 0.88, 0.70, 0.36, 0.78)
        NewAtlasImg(pc.root, "divider_fade.tex", 0, PH * 0.5 - 44, PW - 18, 2, 0.95, 0.74, 0.36, 0.72)

        pc.title = NewText(pc.root, 18, T("HyperShade · 手绘预设画廊", "HyperShade · Preset Gallery"),
            -16, PH * 0.5 - 17, PW - 56, 22, G.ANCHOR_LEFT, 0.98, 0.84, 0.48, 1.0)
        pc.sub = NewText(pc.root, 11, T("8 套原创手绘美学预设（含清爽晨光 & 明快简雅）· 点选即生效可随时撤销", "8 curated hand-painted looks (incl. Crisp Morning & Bright Minimal) · 1-click & undoable"),
            -6, PH * 0.5 - 35, PW - 36, 16, G.ANCHOR_LEFT, 0.68, 0.76, 0.86, 0.94)

        NewPill(pc.root, PW * 0.5 - 20, PH * 0.5 - 18, 26, 22, 0.20, 0.10, 0.12, 0.90, false, true)
        NewAtlasImg(pc.root, "ico_close.tex", PW * 0.5 - 20, PH * 0.5 - 18, 11, 11, 0.98, 0.62, 0.62, 1.0)
        pc.close_btn = NewButton(pc.root, PW * 0.5 - 20, PH * 0.5 - 18, 28, 22, nil, nil, function()
            pc.visible = false
            pc.root:Hide()
            DoRefresh()
        end)

        pc.status_bg = NewPill(pc.root, 0, -234, PW - 24, 32, 0.09, 0.13, 0.19, 0.92, false, true)
        pc.status_txt = NewText(pc.root, 12, "", 0, -234, PW - 34, 30, nil, 0.82, 0.90, 0.98, 0.96)
        pc.SetStatus = function(kind, msg)
            if kind == "ok" then
                pc.status_bg:SetTint(0.09, 0.24, 0.15, 0.94)
                pc.status_txt:SetColour(0.54, 1.0, 0.72, 1.0)
            elseif kind == "err" then
                pc.status_bg:SetTint(0.30, 0.10, 0.10, 0.94)
                pc.status_txt:SetColour(1.0, 0.68, 0.68, 1.0)
            else
                pc.status_bg:SetTint(0.09, 0.13, 0.19, 0.90)
                pc.status_txt:SetColour(0.82, 0.90, 0.98, 0.96)
            end
            pc.status_txt:SetString(msg or "")
        end

        local list = (type(api.GetBuiltinPresets) == "function") and api.GetBuiltinPresets() or {}
        pc.cards = {}
        local card_w, card_h, row_stride = 226, 82, 90
        local start_y = 160
        for idx = 1, math.min(#list, 8) do
            local item = list[idx]
            local col = (idx - 1) % 2
            local row = math.floor((idx - 1) / 2)
            local cx = (col == 0) and -118 or 118
            local cy = start_y - row * row_stride
            local acc = item.accent or { 0.95, 0.74, 0.36 }

            local cbg = NewNineSlice(pc.root, "r12", 10, cx, cy, card_w, card_h, 0.088, 0.100, 0.135, 0.95)
            local cborder = NewNineSlice(pc.root, "rim12", 10, cx, cy, card_w + 2, card_h + 2, 0.95, 0.74, 0.36, 0.0)
            local cbar = NewAtlasImg(pc.root, "badge_dot.tex", cx - card_w * 0.5 + 11, cy + 25, 6, 6, acc[1], acc[2], acc[3], 0.98)
            local cname = NewText(pc.root, 15, T(item.zh, item.en), cx + 10, cy + 25, card_w - 26, 20, G.ANCHOR_LEFT, 0.94, 0.96, 0.98, 1.0)
            local ctag_bg = NewPill(pc.root, cx + 2, cy + 6, card_w - 16, 16, 0.13, 0.17, 0.24, 0.92, false, true)
            local ctag = NewText(pc.root, 11, T(item.tag_zh, item.tag_en), cx + 6, cy + 6, card_w - 22, 15, G.ANCHOR_LEFT, acc[1], acc[2], acc[3], 1.0)
            local cdesc = NewText(pc.root, 11, WrapText(T(item.desc_zh, item.desc_en), 17.5, 2),
                cx + 6, cy - 18, card_w - 18, 30, G.ANCHOR_LEFT, 0.68, 0.76, 0.85, 0.95)
            local cbtn = NewButton(pc.root, cx, cy, card_w, card_h, nil, nil, function()
                if type(api.ApplyBuiltinPreset) == "function" then
                    local ok_p, err_p, applied = api.ApplyBuiltinPreset(item.id)
                    UI.lang_now = GetUiLang()
                    UI.zh_now = (UI.lang_now == "zh")
                    if ok_p and applied then
                        pc.SetStatus("ok", TrFmtLang(UI.lang_now,
                            "已切换「%s」· 可在右侧自由微调或点下方撤销",
                            "Applied '%s' · tweak on right or click Undo",
                            T(applied.zh, applied.en)))
                    else
                        pc.SetStatus("err", tostring(err_p or T("切换失败", "Apply failed")))
                    end
                    DoRefresh()
                end
            end)

            pc.cards[#pc.cards + 1] = {
                item = item, border = cborder, bg = cbg, bar = cbar,
                name = cname, tag_bg = ctag_bg, tag = ctag, desc = cdesc, btn = cbtn,
            }
        end

        NewAtlasImg(pc.root, "divider_fade.tex", 0, -172, PW - 18, 2, 0.88, 0.70, 0.36, 0.45)

        pc.undo_bg = NewPill(pc.root, -152, -195, 140, 26, 0.22, 0.15, 0.18, 0.94, false, true)
        pc.undo_btn = NewButton(pc.root, -152, -195, 140, 26, T("撤销切换", "Undo"), 14, function()
            UI.lang_now = GetUiLang()
            UI.zh_now = (UI.lang_now == "zh")
            if type(api.UndoLastImport) == "function" and api.UndoLastImport() then
                pc.SetStatus("info", T("已撤销切换，恢复至上一步配置", "Reverted to previous configuration"))
                DoRefresh()
            else
                pc.SetStatus("info", T("当前没有可撤销的切换记录", "Nothing to undo yet"))
            end
        end)
        pc.undo_btn:SetTextColour(0.95, 0.78, 0.82, 1.0)
        pc.undo_btn:SetTextFocusColour(1.0, 0.92, 0.94, 1.0)

        pc.share_bg = NewPill(pc.root, 0, -195, 146, 26, 0.14, 0.24, 0.30, 0.95, false, true)
        pc.share_btn = NewButton(pc.root, 0, -195, 146, 26, T("分享 / 吸色码", "Share / Match"), 13, function()
            ToggleShareCard()
        end)
        pc.share_btn:SetTextColour(0.72, 0.94, 1.0, 1.0)
        pc.share_btn:SetTextFocusColour(0.92, 0.98, 1.0, 1.0)

        pc.van_bg = NewPill(pc.root, 152, -195, 140, 26, 0.28, 0.21, 0.11, 0.95, false, true)
        pc.van_btn = NewButton(pc.root, 152, -195, 140, 26, T("原版纯净", "Vanilla Pure"), 14, function()
            if type(api.ApplyBuiltinPreset) == "function" then
                api.ApplyBuiltinPreset("vanilla")
                UI.lang_now = GetUiLang()
                UI.zh_now = (UI.lang_now == "zh")
                pc.SetStatus("ok", T(
                    "已恢复 100% 原版纯净画质（原生泛光 · 不影响 240 帧）",
                    "Restored 100% Vanilla Pure visuals (stock bloom · keeps 240Hz)"))
                DoRefresh()
            end
        end)
        pc.van_btn:SetTextColour(1.0, 0.88, 0.58, 1.0)
        pc.van_btn:SetTextFocusColour(1.0, 0.96, 0.78, 1.0)

        pc.Refresh = function(snap)
            if pc.top_btn then
                pc.top_btn:SetText(pc.visible and T("预设面板 ●", "Presets ●") or T("预设面板", "Presets"))
                if pc.visible then
                    pc.top_bg:SetTint(0.18, 0.38, 0.44, 0.98)
                    pc.top_btn:SetTextColour(0.98, 0.96, 0.74, 1.0)
                else
                    pc.top_bg:SetTint(0.14, 0.20, 0.26, 0.94)
                    pc.top_btn:SetTextColour(0.76, 0.94, 1.0, 1.0)
                end
            end
            if pc.home_open_btn then
                pc.home_open_btn:SetText(T("8套预设 >>", "8 Presets >>"))
            end
            pc.title:SetString(T("HyperShade · 手绘预设画廊", "HyperShade · Preset Gallery"))
            pc.sub:SetString(T(
                "8 套原创手绘美学预设（含清爽晨光 & 明快简雅）· 点选即生效可随时撤销",
                "8 curated hand-painted looks (incl. Crisp Morning & Bright Minimal) · 1-click & undoable"))
            pc.undo_btn:SetText(T("撤销切换", "Undo"))
            pc.share_btn:SetText(T("分享 / 吸色码", "Share / Match"))
            pc.van_btn:SetText(T("原版纯净", "Vanilla Pure"))
            if snap.has_undo then
                pc.undo_bg:SetTint(0.28, 0.16, 0.20, 0.95)
                pc.undo_btn:SetTextColour(1.0, 0.82, 0.86, 1.0)
            else
                pc.undo_bg:SetTint(0.14, 0.13, 0.16, 0.78)
                pc.undo_btn:SetTextColour(0.56, 0.58, 0.64, 0.85)
            end

            local active_id = snap.active_builtin_id
            for i = 1, #pc.cards do
                local c = pc.cards[i]
                local it = c.item
                local is_act = (active_id ~= nil and active_id == it.id)
                local acc = it.accent or { 0.95, 0.74, 0.36 }
                c.name:SetString(T(it.zh, it.en))
                c.tag:SetString(T(it.tag_zh, it.tag_en))
                c.desc:SetString(WrapText(T(it.desc_zh, it.desc_en), 17.5, 2))
                if is_act then
                    c.border:SetTint(0.95, 0.74, 0.36, 0.96)
                    c.bg:SetTint(0.20, 0.16, 0.09, 0.98)
                    c.name:SetColour(1.0, 0.92, 0.62, 1.0)
                    c.tag_bg:SetTint(0.32, 0.25, 0.12, 0.96)
                    c.tag:SetColour(1.0, 0.94, 0.72, 1.0)
                    c.desc:SetColour(0.88, 0.84, 0.72, 1.0)
                else
                    c.border:SetTint(0.95, 0.74, 0.36, 0.0)
                    c.bg:SetTint(0.095, 0.108, 0.145, 0.95)
                    c.name:SetColour(0.90, 0.93, 0.97, 1.0)
                    c.tag_bg:SetTint(0.13, 0.17, 0.24, 0.92)
                    c.tag:SetColour(acc[1], acc[2], acc[3], 0.98)
                    c.desc:SetColour(0.66, 0.74, 0.84, 0.95)
                end
            end
        end

        UI.TogglePresetCard = function(force_vis)
            if force_vis == nil then
                pc.visible = not pc.visible
            else
                pc.visible = (force_vis == true)
            end
            if pc.visible then
                if share_card_visible then
                    share_card_visible = false
                    if UI.ReleaseTextFocus then UI.ReleaseTextFocus() end
                    share_card:Hide()
                end
                UI.lang_now = GetUiLang()
                UI.zh_now = (UI.lang_now == "zh")
                pc.SetStatus("info", T(
                    "点选任意预设立即生效 · 控制台 c_hspreset() 也可快速切换",
                    "Click any preset to apply live · console: c_hspreset()"))
                pc.root:Show()
                pc.root:MoveToFront()
            else
                pc.root:Hide()
            end
            DoRefresh()
        end
    end

    -- ========================================================================
    -- PRO PAGES (7 categories x accordion sections). Rows reference the option catalogue above.
    -- ========================================================================
    UI.texts = {}
    local function RegText(btn, zh, en)
        UI.texts[#UI.texts + 1] = { btn = btn, zh = zh, en = en }
    end

    local mood_defs = {
        { id = "neutral", zh = "中性原色", en = "Neutral" },
        { id = "warm",    zh = "暖阳特调", en = "Warm"    },
        { id = "cool",    zh = "清冷护眼", en = "Cool"    },
        { id = "film",    zh = "胶片电影", en = "Filmic"  },
    }
    local mood_btns = {}
    local function BuildMoodRow(rc)
        local cx = UI.L.pro_cx
        local rw = UI.L.pro_w
        local bw, gap = 95, 6
        local x0 = cx - rw * 0.5 + bw * 0.5
        for i = 1, #mood_defs do
            local md = mood_defs[i]
            local mx = x0 + (i - 1) * (bw + gap)
            NewPill(rc, mx, 0, bw, 26, 0.16, 0.15, 0.21, 0.94, false, true)
            local mbtn = NewButton(rc, mx, 0, bw, 26, T(md.zh, md.en), 14, function()
                if type(api.ApplyColorMood) == "function" then
                    api.ApplyColorMood(md.id)
                    DoRefresh()
                end
            end)
            mbtn:SetTextColour(0.95, 0.92, 0.82, 1.0)
            mbtn:SetTextFocusColour(1.0, 0.98, 0.72, 1.0)
            mood_btns[i] = { id = md.id, zh = md.zh, en = md.en, btn = mbtn }
        end
    end

    local function BuildHitTestRow(rc)
        NewPill(rc, UI.L.pro_cx, 0, UI.L.pro_w, 26, 0.24, 0.15, 0.10, 0.94, false, true)
        local b = NewButton(rc, UI.L.pro_cx, 0, UI.L.pro_w, 26,
            T("原地演示打击效果（点一次换一种）", "Test Hit-Feel (click to cycle styles)"), 14, function()
            if type(api.PreviewHitFeel) == "function" then
                api.PreviewHitFeel()
                DoRefresh()
            end
        end)
        b:SetTextColour(1.0, 0.90, 0.62, 1.0)
        b:SetTextFocusColour(1.0, 0.98, 0.80, 1.0)
        RegText(b, "原地演示打击效果（点一次换一种）", "Test Hit-Feel (click to cycle styles)")
    end

    local function BuildSlotsRow(rc)
        MakeSlotRow(rc, 0, UI.L.pro_cx, UI.L.pro_w)
    end

    local function BuildPanelScaleRow(rc)
        local cx = UI.L.pro_cx
        local rw = UI.L.pro_w
        local left = cx - rw * 0.5
        local right = cx + rw * 0.5
        NewPill(rc, cx, 0, rw, 26, 0.088, 0.104, 0.142, 0.86, false, true)
        UI.scale_lbl = NewText(rc, 14, T("面板显示大小（点数值重置）", "Panel Scale (Click to Reset)"), left + 124, 0, 224, 22, G.ANCHOR_LEFT, 0.90, 0.94, 0.98, 1.0)
        NewPill(rc, right - 102, 0, 24, 20, 0.15, 0.18, 0.25, 0.94, false, true)
        local sm = NewButton(rc, right - 102, 0, 24, 20, "-", 17, function()
            if type(api.StepPanelScale) == "function" then
                ApplyPanelScale(api.StepPanelScale(-0.05))
                DoRefresh()
            end
        end, FONT_NUM)
        sm:SetTextColour(0.96, 0.84, 0.58, 1.0)
        NewPill(rc, right - 60, 0, 54, 20, 0.045, 0.060, 0.088, 0.88, false, true)
        UI.scale_val = NewButton(rc, right - 60, 0, 54, 20, "100%", 13, function()
            if type(api.ResetPanelScale) == "function" then
                ApplyPanelScale(api.ResetPanelScale())
                DoRefresh()
            end
        end, FONT_NUM)
        UI.scale_val:SetTextColour(0.56, 0.94, 0.98, 1.0)
        NewPill(rc, right - 18, 0, 24, 20, 0.15, 0.18, 0.25, 0.94, false, true)
        local sp = NewButton(rc, right - 18, 0, 24, 20, "+", 17, function()
            if type(api.StepPanelScale) == "function" then
                ApplyPanelScale(api.StepPanelScale(0.05))
                DoRefresh()
            end
        end, FONT_NUM)
        sp:SetTextColour(0.96, 0.84, 0.58, 1.0)
    end

    local function BuildShareRow(rc)
        NewPill(rc, UI.L.pro_cx, 0, UI.L.pro_w, 26, 0.20, 0.16, 0.09, 0.94, false, true)
        local b = NewButton(rc, UI.L.pro_cx, 0, UI.L.pro_w, 26,
            T("分享 / 导入方案码 (HS1 / JSON)", "Share / Import Preset Code (HS1 / JSON)"), 14, function()
            if UI.ToggleShareCard then UI.ToggleShareCard() end
        end)
        b:SetTextColour(1.0, 0.90, 0.62, 1.0)
        b:SetTextFocusColour(1.0, 0.98, 0.80, 1.0)
        RegText(b, "分享 / 导入方案码 (HS1 / JSON)", "Share / Import Preset Code (HS1 / JSON)")
    end

    local function BuildRestoreRow(rc)
        NewPill(rc, UI.L.pro_cx, 0, UI.L.pro_w, 26, 0.24, 0.17, 0.10, 0.94, false, true)
        local b = NewButton(rc, UI.L.pro_cx, 0, UI.L.pro_w, 26,
            T("一键恢复原版纯净（不影响 240 帧与低延迟）", "Restore Vanilla Look (keeps 240Hz & low-latency)"), 14, function()
            api.SetPreset(0)
            DoRefresh()
        end)
        b:SetTextColour(1.0, 0.88, 0.58, 1.0)
        b:SetTextFocusColour(1.0, 0.96, 0.78, 1.0)
        RegText(b, "一键恢复原版纯净（不影响 240 帧与低延迟）", "Restore Vanilla Look (keeps 240Hz & low-latency)")
    end

    local function BuildDiagRow(rc)
        NewPill(rc, UI.L.pro_cx, 0, UI.L.pro_w, 50, 0.036, 0.046, 0.070, 0.92, false, false)
        UI.diag1 = NewText(rc, 13, "", UI.L.pro_cx, 15, UI.L.pro_w - 16, 16, G.ANCHOR_LEFT, 0.60, 0.92, 0.76, 0.96)
        UI.diag2 = NewText(rc, 13, "", UI.L.pro_cx, 0, UI.L.pro_w - 16, 16, G.ANCHOR_LEFT, 0.72, 0.82, 0.94, 0.92)
        UI.diag3 = NewText(rc, 13, "", UI.L.pro_cx, -15, UI.L.pro_w - 16, 16, G.ANCHOR_LEFT, 0.62, 0.70, 0.80, 0.90)
    end

    UI.BuildHwTierRow = function(rc)
        UI.hw_bgs = {}
        UI.hw_btns = {}
        local defs = {
            { id = 0, zh = "省电低配", en = "Low Spec",
              dzh = "适合核显或笔记本省电模式：使用紧凑缓冲区与温和帧率节电策略。",
              den = "Best for integrated GPU or laptop battery mode: compact buffers & power saving." },
            { id = 1, zh = "均衡标准", en = "Balanced",
              dzh = "默认推荐档位：兼顾 240Hz 流畅度、低延迟操作与主流硬件显存/CPU 占用。",
              den = "Default balanced tier: smooth 240Hz & low latency with moderate VRAM/CPU usage." },
            { id = 2, zh = "高端解放", en = "Unleashed",
              dzh = "独显/多核台式机全力解放：绕过 Win11 节能节流、启用 AZDO 持久环与超大缓冲池。",
              den = "Full hardware liberation for desktop/dGPU: bypasses Win11 EcoQoS + AZDO persistent ring + large pools." },
        }
        local cx = UI.L.pro_cx
        local rw = UI.L.pro_w
        local bw, gap = 128, 7
        local x0 = cx - rw * 0.5 + bw * 0.5
        for i = 1, 3 do
            local d = defs[i]
            local bx = x0 + (i - 1) * (bw + gap)
            local bg = NewPill(rc, bx, 10, bw, 24, 0.10, 0.12, 0.17, 0.92, false, true)
            local btn = NewButton(rc, bx, 10, bw, 24, T(d.zh, d.en), 13, function()
                if type(api.SetHardwareTier) == "function" then
                    api.SetHardwareTier(d.id)
                    DoRefresh()
                end
            end)
            btn:SetTextColour(0.84, 0.88, 0.94, 1.0)
            btn:SetTextFocusColour(1.0, 0.98, 0.78, 1.0)
            BindInfo(btn, { zh = d.zh, en = d.en, dzh = d.dzh, den = d.den })
            UI.hw_bgs[d.id] = bg
            UI.hw_btns[d.id] = { btn = btn, zh = d.zh, en = d.en }
        end
        UI.hw_groups[#UI.hw_groups + 1] = { bgs = UI.hw_bgs, btns = UI.hw_btns }
        NewPill(rc, cx, -13, rw, 18, 0.045, 0.058, 0.088, 0.88, false, true)
        UI.hw_meta = NewText(rc, 12, "", cx, -13, rw - 14, 16, G.ANCHOR_LEFT, 0.72, 0.86, 0.96, 0.95)
    end

    UI.BuildModProfRow = function(rc)
        local cx = UI.L.pro_cx
        local rw = UI.L.pro_w
        UI.prof_bg = NewPill(rc, cx, 13, rw, 24, 0.13, 0.21, 0.28, 0.95, false, true)
        UI.prof_btn = NewButton(rc, cx, 13, rw, 24,
            T("3秒定位卡顿 Mod (谁在吃帧率)", "3s FPS Culprit Scan"), 13, function()
            if type(api.StartModProfiler) == "function" then
                api.StartModProfiler(3)
                DoRefresh()
            end
        end)
        UI.prof_btn:SetTextColour(0.76, 0.96, 1.0, 1.0)
        UI.prof_btn:SetTextFocusColour(1.0, 1.0, 0.85, 1.0)
        BindInfo(UI.prof_btn, {
            zh = "3秒定位卡顿 Mod", en = "3s FPS Culprit Scan",
            dzh = "点击后统计 3 秒内各个 Mod 的 Lua 指令开销，直观列出最吃帧率的模组与代码行。",
            den = "Samples 3 seconds of Lua instruction hotspots and ranks which Mod slows FPS most.",
        })
        NewPill(rc, cx, -13, rw, 26, 0.038, 0.048, 0.074, 0.90, false, true)
        UI.prof_txt = NewText(rc, 12, "", cx, -13, rw - 14, 24, G.ANCHOR_LEFT, 0.78, 0.86, 0.94, 0.94)
    end

    local function BuildClarityGradeRow(rc)
        local defs = {
            { id = 0, zh = "原版", en = "Vanilla",
              dzh = "原版纯净分辨率与过滤，GPU 计算开销 0.00ms。",
              den = "Stock filtering and resolution; 0.00ms GPU compute." },
            { id = 1, zh = "清晰", en = "HD",
              dzh = "16×AF + 1.0×全分辨率光照 + 负LOD防糊 + BCAS 锐化（全显卡通用）。",
              den = "16x AF + 1.0x LightMap + negative LOD + BCAS (runs fast on all GPUs)." },
            { id = 2, zh = "超清", en = "UltraHD",
              dzh = "开启 16位半浮点 HDR 光照 + OpenGL 4.3 计算着色器 2D 定向抗锯齿与墨线精修。",
              den = "16F HDR LightMap + OpenGL 4.3 Compute 2D edge-directed AA & ink polish." },
            { id = 3, zh = "蓝光", en = "BluRay",
              dzh = "虚拟 4K 2× 超分重建 + 4×4 Lanczos 超采样回屏 + 4096 阴影（吃独显算力）。",
              den = "Virtual-4K 2x reconstruction + 4x4 Lanczos resolve + 4096 ShadowMask." },
        }
        local cx = UI.L.pro_cx
        local bgs, btns = {}, {}
        for i = 1, 4 do
            local d = defs[i]
            local bx = cx - 150 + (i - 1) * 100
            local bg = NewPill(rc, bx, 0, 96, 26, 0.11, 0.13, 0.18, 0.94, false, true)
            local btn = NewButton(rc, bx, 0, 96, 26, T(d.zh, d.en), 13, function()
                if type(api.SetClarityGrade) == "function" then
                    api.SetClarityGrade(d.id)
                    DoRefresh()
                end
            end)
            btn:SetTextColour(0.84, 0.88, 0.94, 1.0)
            btn:SetTextFocusColour(1.0, 0.98, 0.78, 1.0)
            BindInfo(btn, { zh = d.zh, en = d.en, dzh = d.dzh, den = d.den })
            bgs[d.id] = bg
            btns[d.id] = { btn = btn, zh = d.zh, en = d.en }
        end
        UI.clarity_groups[#UI.clarity_groups + 1] = { bgs = bgs, btns = btns }
    end
    local function BuildClarityTelemetryRow(rc)
        NewPill(rc, UI.L.pro_cx, 0, UI.L.pro_w, 20, 0.05, 0.075, 0.11, 0.92, false, true)
        UI.clarity_meta = NewText(rc, 11, "", UI.L.pro_cx, 0, UI.L.pro_w - 10, 18, nil, 0.70, 0.88, 0.96, 0.95, FONT_NUM)
    end
    local function BuildClarityStrengthRow(rc)
        local cx = UI.L.pro_cx
        local rw = UI.L.pro_w
        local left = cx - rw * 0.5
        local right = cx + rw * 0.5
        local row_h = 24
        local bh = row_h - 4
        local val_x = right - 29
        local plus_x = right - 70
        local track_x1 = right - 88
        local track_x0 = track_x1 - TRACK_W
        local tc = track_x0 + TRACK_W * 0.5
        local minus_x = track_x0 - 18
        local lbl_x0 = left + 6
        local lbl_w = (minus_x - 15) - lbl_x0
        local lbl_x = lbl_x0 + lbl_w * 0.5
        local str_def = {
            zh = "计算重构强度",
            en = "Compute Strength",
            dzh = "控制超清/蓝光 GPU 计算管线的矢量推线、局部微反差与锐化强度（20%~150%，默认 100%）。",
            den = "Master intensity for UltraHD/BluRay GPU compute ink tightening, local clarity & CAS (20%-150%).",
        }
        NewPill(rc, cx, 0, rw, row_h, 0.085, 0.105, 0.145, 0.92, false, true)
        UI.clarity_str_lbl = NewText(rc, 13, T(str_def.zh, str_def.en), lbl_x, 0, lbl_w, row_h - 2, G.ANCHOR_LEFT, 0.88, 0.94, 0.98, 1.0)
        local info_btn = NewButton(rc, lbl_x, 0, lbl_w, row_h, nil, nil, function() ShowInfo(str_def) end)
        BindInfo(info_btn, str_def)

        local function StepStr(delta)
            local sn = api.GetSnapshot()
            local cur = (sn and tonumber(sn.clarity_strength)) or 1.00
            if type(api.SetClarityStrength) == "function" then
                api.SetClarityStrength(cur + delta)
                DoRefresh()
            end
            ShowInfo(str_def)
        end

        NewPill(rc, minus_x, 0, 22, bh, 0.16, 0.19, 0.26, 0.95, false, true)
        UI.clarity_str_minus = NewButton(rc, minus_x, 0, 22, bh, "-", 18, function()
            PressFX(UI.clarity_str_minus)
            StepStr(-0.10)
        end, FONT_NUM)
        UI.clarity_str_minus:SetTextColour(1.0, 0.88, 0.65, 1.0)
        BindInfo(UI.clarity_str_minus, str_def)

        NewAtlasImg(rc, "rail_l.tex", track_x0 + 2, 0, 4, 5, 0.04, 0.05, 0.08, 1.0)
        NewAtlasImg(rc, "rail_c.tex", tc, 0, math.max(1, TRACK_W - 8), 5, 0.04, 0.05, 0.08, 1.0)
        NewAtlasImg(rc, "rail_r.tex", track_x1 - 2, 0, 4, 5, 0.04, 0.05, 0.08, 1.0)
        UI.clarity_str_fill = NewImage(rc, track_x0 + 0.5, 0, 1, 4, 0.24, 0.78, 0.92, 0.96)
        UI.clarity_str_knob = NewAtlasImg(rc, "slider_knob.tex", track_x0, 0, 12, 12, 0.84, 0.96, 1.0, 1.0)
        UI.clarity_str_track_x0 = track_x0

        NewPill(rc, plus_x, 0, 22, bh, 0.16, 0.19, 0.26, 0.95, false, true)
        UI.clarity_str_plus = NewButton(rc, plus_x, 0, 22, bh, "+", 18, function()
            PressFX(UI.clarity_str_plus)
            StepStr(0.10)
        end, FONT_NUM)
        UI.clarity_str_plus:SetTextColour(1.0, 0.88, 0.65, 1.0)
        BindInfo(UI.clarity_str_plus, str_def)

        NewPill(rc, val_x, 0, 54, bh, 0.08, 0.11, 0.16, 0.92, false, true)
        UI.clarity_str_val = NewButton(rc, val_x, 0, 54, bh, "100%", 13, function()
            if type(api.SetClarityStrength) == "function" then
                api.SetClarityStrength(1.00)
                DoRefresh()
            end
            ShowInfo(str_def)
        end, FONT_NUM)
        UI.clarity_str_val:SetTextColour(0.45, 1.0, 0.72, 1.0)
        UI.clarity_str_val:SetTextFocusColour(1.0, 0.96, 0.68, 1.0)
        BindInfo(UI.clarity_str_val, str_def)
    end

    UI.BuildGiModeRow = function(rc)
        local defs = {
            { id = 0, zh = "关闭 (Off)", en = "Off (0)",
              dzh = "关闭实时全局光照（0.00ms 零开销）。",
              den = "Disable real-time GI (0.00ms overhead)." },
            { id = 1, zh = "L1 暖光反弹", en = "L1 Warm Bounce",
              dzh = "256×144 屏幕空间反照率调制暖光反弹（约 0.35ms），篝火/萤火虫/阳光自然漫射，不抬黑位、2K 稳跑 200+ 帧。",
              den = "256x144 screen-space albedo-modulated warm bounce (~0.35ms); zero black lift, rock-solid 200+ FPS." },
            { id = 2, zh = "L2 实时全局光", en = "L2 Radiance",
              dzh = "世界空间 4 级 Compute Shader 2D Radiance Cascades（约 1.0ms）：石墙真实挡火光、门洞漏光、32 盏光源 O(1) 零噪点漫射（不支持 GL 4.3 时自动回退 L1）。",
              den = "World-space 4-level Compute 2D Radiance Cascades (~1.0ms): walls block firelight, doorways leak warm glow, 32 lights at O(1) cost (auto-falls back to L1)." },
        }
        local cx = UI.L.pro_cx
        local bw, gap = 128, 6
        local bgs, btns = {}, {}
        for i = 1, 3 do
            local d = defs[i]
            local bx = cx - (bw + gap) + (i - 1) * (bw + gap)
            local bg = NewPill(rc, bx, 0, bw, 26, 0.11, 0.13, 0.18, 0.94, false, true)
            local btn = NewButton(rc, bx, 0, bw, 26, T(d.zh, d.en), 13, function()
                if type(api.SetGiMode) == "function" then
                    api.SetGiMode(d.id)
                    DoRefresh()
                end
            end)
            btn:SetTextColour(0.84, 0.88, 0.94, 1.0)
            btn:SetTextFocusColour(1.0, 0.98, 0.78, 1.0)
            BindInfo(btn, { zh = d.zh, en = d.en, dzh = d.dzh, den = d.den })
            bgs[d.id] = bg
            btns[d.id] = { btn = btn, zh = d.zh, en = d.en }
        end
        UI.gi_groups[#UI.gi_groups + 1] = { bgs = bgs, btns = btns }
    end
    UI.BuildGiTelemetryRow = function(rc)
        NewPill(rc, UI.L.pro_cx, 0, UI.L.pro_w, 20, 0.05, 0.075, 0.11, 0.92, false, true)
        UI.gi_meta = NewText(rc, 11, "", UI.L.pro_cx, 0, UI.L.pro_w - 10, 18, nil, 0.70, 0.88, 0.96, 0.95, FONT_NUM)
    end

    -- 清晰 (Clarity)
    BuildProPage(2, {
        { zh = "GPU 算力清晰度阶梯（原版 / 清晰 / 超清 / 蓝光）", en = "GPU Clarity Tiers (Vanilla / HD / UltraHD / BluRay)", rows = {
            { custom = true, h = 28, build = BuildClarityGradeRow },
            { custom = true, h = 22, build = BuildClarityTelemetryRow },
            { custom = true, h = 24, build = BuildClarityStrengthRow } } },
        { zh = "常用：锐化与贴图", en = "Essentials: Sharpness & Textures", rows = {
            { id = "flag_cas" }, { id = "sharp" }, { id = "ink" }, { id = "flag_af16" },
            { id = "flag_mip_sharp" }, { id = "mip_bias" }, { id = "flag_full_lm" } } },
        { zh = "锐化高级参数（一般不用动）", en = "Advanced Sharpening (usually leave)", rows = {
            { id = "deconv_gate" }, { id = "deconv_penetr" }, { id = "anti_ring" }, { id = "dark_prot" },
            { id = "chroma_prot" }, { id = "noise_reduce" }, { id = "range_sigma" }, { id = "spatial_sigma" },
            { id = "noise_floor" }, { id = "ar_l_over" }, { id = "ar_d_over" }, { id = "dither" } } },
        { zh = "高清细节补强", en = "High-DPI Detail", rows = { { id = "sprite_detail" }, { id = "ground_detail" } } },
    }, "重置本页「清晰」为默认", "Reset Clarity Defaults")

    -- 色彩 (Color)
    BuildProPage(3, {
        { zh = "常用：一键风格与基础色调", en = "Essentials: Looks & Basic Tone", rows = {
            { custom = true, h = 26, build = BuildMoodRow },
            { id = "flag_tone" }, { id = "exposure" }, { id = "temp" }, { id = "contrast" },
            { id = "sat" }, { id = "vibrance" } } },
        { zh = "高级调色", en = "Advanced Grading", rows = {
            { id = "tint" }, { id = "lightness" }, { id = "gamma" }, { id = "filmic" },
            { id = "tonemap_mode" }, { id = "hl_desat" }, { id = "original_mix" } } },
        { zh = "专业 CDL 三段调色 + 胶片", en = "Pro CDL Grading + Film", rows = {
            { id = "slope_r" }, { id = "slope_g" }, { id = "slope_b" },
            { id = "offset_r" }, { id = "offset_g" }, { id = "offset_b" },
            { id = "power_r" }, { id = "power_g" }, { id = "power_b" },
            { id = "vignette" }, { id = "grain" } } },
        { zh = "原版滤镜接管（随时可逆）", en = "Vanilla Filters (always reversible)", rows = {
            { id = "flag_clean_filter" } } },
    }, "重置本页「色彩」为默认", "Reset Color Defaults")

    -- 光影 (Light & Shadow)
    BuildProPage(4, {
        { zh = "2.5D 实时全局光照 (GI · Radiance Cascades)", en = "2.5D Global Illumination (GI · Radiance Cascades)", rows = {
            { custom = true, h = 28, build = UI.BuildGiModeRow },
            { custom = true, h = 22, build = UI.BuildGiTelemetryRow },
            { id = "gi_strength" } } },
        { zh = "柔光辉光与体积光雾（常用）", en = "Soft Glow, Light Rays & Mist", rows = {
            { id = "flag_soft_bloom" }, { id = "bloom_str" }, { id = "bloom_warmth" },
            { id = "bloom_spread" }, { id = "god_rays" }, { id = "vol_lightrays" },
            { id = "vol_lightrays_everywhere" }, { id = "vol_ground_fog" },
            { id = "vfx_fire_embers" }, { id = "vfx_ambient_motes" } } },
        { zh = "柔光辉光（高级）", en = "Soft Glow (Advanced)", rows = {
            { id = "bloom_thresh" }, { id = "bloom_knee" }, { id = "bloom_chr" }, { id = "bloom_prot" },
            { id = "bloom_compress" }, { id = "glow_tail" }, { id = "light_wrap" }, { id = "glow_rim" } } },
        { zh = "立体受光与接地阴影", en = "3D Light & Contact Shadow", rows = {
            { id = "flag_ao" }, { id = "ao_str" }, { id = "surface_light" }, { id = "shade_warm" },
            { id = "shade_contrast" }, { id = "shade_cool" }, { id = "shade_dark" },
            { id = "flag_dark_clarity" }, { id = "dark_str" } } },
        { zh = "动态长影与自然投影（常用）", en = "Long, Cloud & Canopy Shadows", rows = {
            { id = "shadow_density" }, { id = "vol_cloud_shade" }, { id = "vol_canopy_shade" },
            { id = "shadow_point_lights" }, { id = "shadow_night" },
            { id = "shadow_length" }, { id = "shadow_soft" }, { id = "shadow_hd" } } },
        { zh = "动态长影 · 光源与天气", en = "Long Shadows · Lights & Weather", rows = {
            { id = "shadow_point_strength" }, { id = "shadow_dusk_point" }, { id = "shadow_flash_lights" },
            { id = "shadow_weather" }, { id = "shadow_moon_blue" }, { id = "shadow_min_height" },
            { id = "shadow_entity_recv" }, { id = "shadow_oval_keep" } } },
        { zh = "动态长影 · 色彩与动态", en = "Long Shadows · Tint & Motion", rows = {
            { id = "shadow_fade" }, { id = "shadow_sway" }, { id = "shadow_smooth" },
            { id = "shadow_tint_r" }, { id = "shadow_tint_g" }, { id = "shadow_tint_b" },
            { id = "shadow_skip_nightmare" } } },
    }, "重置本页「光影」为默认", "Reset Light Defaults")

    -- 水景 (Water & Nature)
    BuildProPage(5, {
        { zh = "PBR 镜面海洋与海界迷雾", en = "PBR Mirror Ocean & Edge Mist", rows = {
            { id = "ocean_pbr" }, { id = "ocean_sky_refl" }, { id = "ocean_sun_glow" },
            { id = "ocean_hide_waves" }, { id = "vol_edge_fog" } } },
        { zh = "海面焦散与近岸倒影", en = "Sea Caustics & Coastal Refl.", rows = {
            { id = "glint_str" }, { id = "glint_density" }, { id = "glint_grain" },
            { id = "glint_soft" }, { id = "water_refl_str" }, { id = "water_refl_ripple" } } },
        { zh = "植被风动", en = "Foliage Sway", rows = {
            { id = "wind_sway_enabled" }, { id = "wind_sway_strength" }, { id = "wind_wake_strength" } } },
        { zh = "近岸与雨天湿润", en = "Shore & Rain Wetness", rows = { { id = "flag_env" }, { id = "env_str" } } },
    }, "重置本页「水景」为默认", "Reset Water Defaults")

    -- 动作 (Motion & Combat)
    BuildProPage(6, {
        { zh = "动作流畅、手感阻尼与地皮微尘", en = "Smooth Motion, Damping & Footsteps", rows = {
            { id = "eng_skeletal" }, { id = "anim_crossfade" }, { id = "anim_spline" },
            { id = "walk_damping" }, { id = "camera_damping" },
            { id = "vfx_footsteps" } } },
        { zh = "无震动打击感表演", en = "Zero-Shake Combat Hit-Feel", rows = {
            { id = "hitfeel_enabled" }, { id = "hitfeel_hitstop" }, { id = "hitfeel_recoil" },
            { id = "hitfeel_flash" }, { id = "hitfeel_campunch" }, { id = "hitfeel_vfx" },
            { custom = true, h = 26, build = BuildHitTestRow } } },
    }, "重置本页「动作」为默认", "Reset Motion Defaults")

    -- 系统 (System)
    BuildProPage(7, {
        { zh = "硬件性能档位（按电脑配置自选）", en = "Hardware Tier (By PC Specs)", rows = {
            { custom = true, h = 48, build = UI.BuildHwTierRow } } },
        { zh = "输入、显示、面板缩放与语言", en = "Input, Display & Panel Scale", rows = {
            { id = "eng_lowlat" }, { id = "eng_clipcursor" }, { id = "eng_hudmode" }, { id = "eng_modlang" },
            { custom = true, h = 26, build = BuildPanelScaleRow } } },
        { zh = "我的方案与分享", en = "My Looks & Sharing", rows = {
            { custom = true, h = 28, build = BuildSlotsRow },
            { custom = true, h = 26, build = BuildShareRow },
            { custom = true, h = 26, build = BuildRestoreRow } } },
        { zh = "运行诊断与卡顿定位", en = "Diagnostics & FPS Culprit Scan", rows = {
            { custom = true, h = 54, build = UI.BuildModProfRow },
            { custom = true, h = 50, build = BuildDiagRow } } },
    }, nil, nil)


    -- =========================================================================
    -- TAB 8: Extensions — HS_EXT_V1 Standard Shader Plugin Manager & GPU Profiler
    --        Zero-boilerplate auto-UI generated from third-party plugin metadata!
    -- =========================================================================
    local tab8 = tab_roots[8]
    local ext_selected_idx = 1
    local ext_param_page = 1
    local EXT_ROWS_PER_PAGE = 8

    -- Top summary + Master Bypass toggle
    local ext_sum_bg = NewPill(tab8, -61, 161, 290, 24, 0.10, 0.16, 0.24, 0.92, false, true)
    local ext_sum_txt = NewText(tab8, 13, "", -61, 161, 280, 20, G.ANCHOR_LEFT, 0.76, 0.92, 1.0, 0.98)

    local ext_byp_bg = NewPill(tab8, 148, 161, 116, 24, 0.14, 0.30, 0.20, 0.95, false, true)
    local ext_byp_btn = NewButton(tab8, 148, 161, 116, 24, T("扩展:运行中", "Ext: Active"), 13, function()
        if type(api.GetExtSnapshot) ~= "function" or type(api.SetExtMasterBypass) ~= "function" then return end
        local cur = api.GetExtSnapshot()
        api.SetExtMasterBypass(not (cur.master_bypass == true))
        if panel_refresh_fn then panel_refresh_fn() end
    end)
    ext_byp_btn:SetTextColour(0.68, 1.0, 0.80, 1.0)

    -- Core baseline GPU comparison line
    local ext_core_bg = NewPill(tab8, 0, 136, UI.L.full_w, 18, 0.08, 0.10, 0.14, 0.88, false, true)
    local ext_core_txt = NewText(tab8, 12, "", 0, 136, UI.L.full_w - 10, 16, nil, 0.68, 0.78, 0.88, 0.94, FONT_NUM)

    -- Empty-state friendly card (shown when 0 third-party plugins registered)
    local ext_empty_root = tab8:AddChild(Widget("HS_ExtEmpty"))
    local ext_empty_bg = NewNineSlice(ext_empty_root, "r12", 10, 0, 10, UI.L.full_w, 156, 0.09, 0.11, 0.16, 0.90)
    local ext_empty_txt = NewText(ext_empty_root, 14, "", 0, 10, UI.L.full_w - 22, 138, nil, 0.80, 0.86, 0.94, 0.94)

    -- Active Plugin Browser & Controls container
    local ext_body_root = tab8:AddChild(Widget("HS_ExtBody"))

    -- Selector strip: [<]  [1/N] Name v1.0  [>]
    local ext_prev_bg = NewPill(ext_body_root, -190, 109, 32, 24, 0.15, 0.18, 0.25, 0.95, false, true)
    local ext_prev_btn = NewButton(ext_body_root, -190, 109, 32, 24, "<", 16, function()
        if type(api.GetExtSnapshot) ~= "function" then return end
        local n = #(api.GetExtSnapshot().plugins or {})
        if n > 0 then
            ext_selected_idx = ((ext_selected_idx - 2) % n) + 1
            ext_param_page = 1
            if panel_refresh_fn then panel_refresh_fn() end
        end
    end, FONT_NUM)
    ext_prev_btn:SetTextColour(0.92, 0.94, 1.0, 1.0)

    local ext_sel_bg = NewPill(ext_body_root, 0, 109, 340, 24, 0.13, 0.15, 0.22, 0.94, false, true)
    local ext_sel_txt = NewText(ext_body_root, 14, "", 0, 109, 330, 20, nil, 1.0, 0.92, 0.66, 1.0)

    local ext_next_bg = NewPill(ext_body_root, 190, 109, 32, 24, 0.15, 0.18, 0.25, 0.95, false, true)
    local ext_next_btn = NewButton(ext_body_root, 190, 109, 32, 24, ">", 16, function()
        if type(api.GetExtSnapshot) ~= "function" then return end
        local n = #(api.GetExtSnapshot().plugins or {})
        if n > 0 then
            ext_selected_idx = (ext_selected_idx % n) + 1
            ext_param_page = 1
            if panel_refresh_fn then panel_refresh_fn() end
        end
    end, FONT_NUM)
    ext_next_btn:SetTextColour(0.92, 0.94, 1.0, 1.0)

    -- Plugin Action Row: [Enable/Disable]  [Stage + Live GPU ms]  [Reset]
    local ext_en_bg = NewPill(ext_body_root, -157, 79, 98, 24, 0.14, 0.28, 0.20, 0.95, false, true)
    local ext_en_btn = NewButton(ext_body_root, -157, 79, 98, 24, "", 13, function()
        if type(api.GetExtSnapshot) ~= "function" or type(api.SetExtPluginEnabled) ~= "function" then return end
        local list = api.GetExtSnapshot().plugins or {}
        local p = list[ext_selected_idx]
        if p and not p.faulted then
            api.SetExtPluginEnabled(p.id, not p.enabled)
            if panel_refresh_fn then panel_refresh_fn() end
        end
    end)

    local ext_gpu_bg = NewPill(ext_body_root, 0, 79, 210, 24, 0.08, 0.13, 0.19, 0.92, false, true)
    local ext_gpu_txt = NewText(ext_body_root, 12, "", 0, 79, 202, 20, nil, 0.60, 0.96, 0.84, 0.98, FONT_NUM)

    local ext_rst_bg = NewPill(ext_body_root, 160, 79, 92, 24, 0.24, 0.18, 0.12, 0.94, false, true)
    local ext_rst_btn = NewButton(ext_body_root, 160, 79, 92, 24, T("重置参数", "Reset"), 13, function()
        if type(api.GetExtSnapshot) ~= "function" or type(api.ResetExtPlugin) ~= "function" then return end
        local list = api.GetExtSnapshot().plugins or {}
        local p = list[ext_selected_idx]
        if p then
            api.ResetExtPlugin(p.id)
            if panel_refresh_fn then panel_refresh_fn() end
        end
    end)
    ext_rst_btn:SetTextColour(1.0, 0.88, 0.62, 1.0)

    -- Meta / Author / Fault line
    local ext_meta_bg = NewPill(ext_body_root, 0, 49, UI.L.full_w, 24, 0.09, 0.11, 0.15, 0.88, false, true)
    local ext_meta_txt = NewText(ext_body_root, 12, "", 0, 49, UI.L.full_w - 12, 22, nil, 0.76, 0.82, 0.90, 0.94)

    -- 8-row reusable dynamic parameter pool (float steppers + bool toggles)
    local ext_param_rows = {}
    for r = 1, EXT_ROWS_PER_PAGE do
        local row_idx = r
        local ry = 17 - (r - 1) * 32
        local rroot = ext_body_root:AddChild(Widget("HS_ExtParamRow_" .. r))

        local rbg = NewPill(rroot, 0, ry, UI.L.full_w, 28, 0.10, 0.12, 0.16, 0.86, false, true)
        local rlbl = NewText(rroot, 14, "", -79, ry, 242, 24, G.ANCHOR_LEFT, 0.90, 0.92, 0.96, 1.0)

        local mbg = NewPill(rroot, 72, ry, 28, 22, 0.16, 0.19, 0.26, 0.95, false, true)
        local mbtn = NewButton(rroot, 72, ry, 28, 22, "-", 16, nil, FONT_NUM)
        mbtn:SetTextColour(0.92, 0.92, 0.95, 1.0)

        local vbtn = NewButton(rroot, 126, ry, 72, 22, "", 13, nil, FONT_NUM)
        vbtn:SetTextColour(1.0, 0.90, 0.60, 1.0)

        local pbg = NewPill(rroot, 180, ry, 28, 22, 0.16, 0.19, 0.26, 0.95, false, true)
        local pbtn = NewButton(rroot, 180, ry, 28, 22, "+", 16, nil, FONT_NUM)
        pbtn:SetTextColour(0.92, 0.92, 0.95, 1.0)

        local function GetBoundParam()
            if type(api.GetExtSnapshot) ~= "function" then return nil, nil end
            local list = api.GetExtSnapshot().plugins or {}
            local p = list[ext_selected_idx]
            if not p then return nil, nil end
            local idx = (ext_param_page - 1) * EXT_ROWS_PER_PAGE + row_idx
            return p, p.params[idx]
        end

        mbtn:SetOnClick(function()
            if UI.ReleaseTextFocus then UI.ReleaseTextFocus(false) end
            local p, pd = GetBoundParam()
            if not (p and pd and type(api.SetExtPluginParam) == "function") then return end
            local cur = p.values[pd.key] or pd.default
            api.SetExtPluginParam(p.id, pd.key, cur - pd.step)
            if panel_refresh_fn then panel_refresh_fn() end
        end)
        pbtn:SetOnClick(function()
            if UI.ReleaseTextFocus then UI.ReleaseTextFocus(false) end
            local p, pd = GetBoundParam()
            if not (p and pd and type(api.SetExtPluginParam) == "function") then return end
            local cur = p.values[pd.key] or pd.default
            api.SetExtPluginParam(p.id, pd.key, cur + pd.step)
            if panel_refresh_fn then panel_refresh_fn() end
        end)
        vbtn:SetOnClick(function()
            if UI.ReleaseTextFocus then UI.ReleaseTextFocus(false) end
            local p, pd = GetBoundParam()
            if not (p and pd and type(api.SetExtPluginParam) == "function") then return end
            if pd.type == "bool" then
                local cur = (p.values[pd.key] or 0) > 0.5
                api.SetExtPluginParam(p.id, pd.key, not cur)
            else
                api.SetExtPluginParam(p.id, pd.key, pd.default)
            end
            if panel_refresh_fn then panel_refresh_fn() end
        end)

        rroot:Hide()
        ext_param_rows[r] = { root = rroot, lbl = rlbl, mbg = mbg, mbtn = mbtn, vbtn = vbtn, pbg = pbg, pbtn = pbtn }
    end

    -- Pager strip (only visible if plugin has >8 params)
    local ext_pager_root = ext_body_root:AddChild(Widget("HS_ExtPager"))
    local ext_pg_prev = NewButton(ext_pager_root, -120, -244, 76, 22, "<", 13, function()
        if ext_param_page > 1 then
            ext_param_page = ext_param_page - 1
            if panel_refresh_fn then panel_refresh_fn() end
        end
    end)

    local ext_pg_txt = NewText(ext_pager_root, 12, "1 / 1", 0, -244, 80, 18, nil, 0.78, 0.84, 0.92, 0.94, FONT_NUM)

    local ext_pg_next = NewButton(ext_pager_root, 120, -244, 76, 22, ">", 13, function()
        if type(api.GetExtSnapshot) ~= "function" then return end
        local list = api.GetExtSnapshot().plugins or {}
        local p = list[ext_selected_idx]
        if p then
            local pages_cnt = math.max(1, math.ceil(#p.params / EXT_ROWS_PER_PAGE))
            if ext_param_page < pages_cnt then
                ext_param_page = ext_param_page + 1
                if panel_refresh_fn then panel_refresh_fn() end
            end
        end
    end)
    ext_pager_root:Hide()

    local function RefreshExtTab()
        if type(api.GetExtSnapshot) ~= "function" then return end
        local es = api.GetExtSnapshot()
        local list = es.plugins or {}
        local n = #list

        ext_sum_txt:SetString(TrFmtLang(UI.lang_now,
            "HS_EXT_V%d 扩展：已装 %d · 运行 %d · %.2fms",
            "HS_EXT_V%d: %d inst · %d on · %.2fms",
            es.abi_version or 1, n, es.active_count or 0, es.total_gpu_ms or 0))

        if es.master_bypass then
            ext_byp_bg:SetTint(0.42, 0.16, 0.12, 0.96)
            ext_byp_btn:SetText(T("已全部旁路", "BYPASSED"))
            ext_byp_btn:SetTextColour(1.0, 0.72, 0.62, 1.0)
        else
            ext_byp_bg:SetTint(0.12, 0.28, 0.18, 0.94)
            ext_byp_btn:SetText(T("总开关:运行", "Ext: Active"))
            ext_byp_btn:SetTextColour(0.64, 1.0, 0.78, 1.0)
        end

        local cb = es.core_bloom or {}
        local cf = es.core_final or {}
        if cb.has_dll or cf.has_dll then
            local mode_s = (cf.is_hw or cb.is_hw) and "GPU" or "CPU"
            ext_core_txt:SetString(TrFmtLang(UI.lang_now,
                "核心基准(%s)：柔光 %.2fms · 终合 %.2fms · 扩展合计 %.2fms",
                "Core(%s): Bloom %.2fms · Final %.2fms · Ext %.2fms",
                mode_s, cb.ema_ms or 0, cf.ema_ms or 0, es.total_gpu_ms or 0))
        else
            ext_core_txt:SetString(T(
                "未加载新版 dinput8.dll：插件纯 Lua 正常运行（装 DLL 可看硬件 GPU 耗时）",
                "No dinput8.dll: Plugins run in pure Lua (install DLL for HW GPU ms)"))
        end

        if n == 0 then
            ext_empty_root:Show()
            ext_body_root:Hide()
            ext_empty_txt:SetString(T(
                "当前未检测到第三方 HS_EXT_V1 扩展模组\n\n第三方开发者只需通过 GLOBAL.HyperSmooth.RegisterPlugin\n注册算法 .ksh 与参数表，即可自动生成本页实时滑块、\n接入标准昼夜/雨雪上下文总线并获得异常熔断保护。\n\n控制台输入 c_hsext() 可查看管线与拒绝日志",
                "No third-party HS_EXT_V1 shader plugins detected.\n\nAuthors register a .ksh + param schema via\nGLOBAL.HyperSmooth.RegisterPlugin() to get automatic\nlive sliders, shared world context uniforms, fault\nisolation, and per-pass GPU timing.\n\nConsole: c_hsext()"))
            return
        end

        ext_empty_root:Hide()
        ext_body_root:Show()
        if ext_selected_idx > n then ext_selected_idx = n end
        if ext_selected_idx < 1 then ext_selected_idx = 1 end
        local p = list[ext_selected_idx]

        local pname = T(p.name_zh, p.name_en)
        ext_sel_txt:SetString(string.format("[%d/%d] %s  v%s", ext_selected_idx, n, pname, p.version or "1.0"))
        ext_rst_btn:SetText(T("重置参数", "Reset"))

        if p.faulted then
            ext_en_bg:SetTint(0.44, 0.10, 0.10, 0.96)
            ext_en_btn:SetText(T("已熔断隔离", "ISOLATED"))
            ext_en_btn:SetTextColour(1.0, 0.65, 0.65, 1.0)
        elseif p.enabled and not es.master_bypass then
            ext_en_bg:SetTint(0.12, 0.34, 0.20, 0.96)
            ext_en_btn:SetText(T("已启用", "ENABLED"))
            ext_en_btn:SetTextColour(0.54, 1.0, 0.72, 1.0)
        elseif p.enabled and es.master_bypass then
            ext_en_bg:SetTint(0.32, 0.24, 0.10, 0.92)
            ext_en_btn:SetText(T("旁路暂停", "BYPASSED"))
            ext_en_btn:SetTextColour(1.0, 0.86, 0.50, 1.0)
        else
            ext_en_bg:SetTint(0.16, 0.16, 0.20, 0.90)
            ext_en_btn:SetText(T("未启用", "DISABLED"))
            ext_en_btn:SetTextColour(0.72, 0.76, 0.82, 0.92)
        end

        local gpu = p.gpu or {}
        local g_label
        if gpu.has_dll then
            g_label = string.format("%s · %.2fms %s", p.stage, gpu.ema_ms or 0, gpu.is_hw and "GPU" or "CPU")
        else
            g_label = string.format("%s · Lua", p.stage)
        end
        ext_gpu_txt:SetString(g_label)

        if p.faulted then
            ext_meta_bg:SetTint(0.30, 0.09, 0.09, 0.92)
            ext_meta_txt:SetColour(1.0, 0.72, 0.72, 1.0)
            ext_meta_txt:SetString(T("熔断原因：", "Fault: ") .. tostring(p.fault_msg or "error"))
        else
            ext_meta_bg:SetTint(0.09, 0.11, 0.15, 0.84)
            ext_meta_txt:SetColour(0.76, 0.82, 0.90, 0.94)
            local desc = T(p.desc_zh, p.desc_en) or ""
            local excl = p.exclusive_group and (T(" · 互斥:", " · grp:") .. p.exclusive_group) or ""
            ext_meta_txt:SetString(string.format("%s · by %s%s%s", p.id, p.author or "?", excl, (#desc > 0) and (" — " .. desc) or ""))
        end

        local params = p.params or {}
        local total_pages = math.max(1, math.ceil(#params / EXT_ROWS_PER_PAGE))
        if ext_param_page > total_pages then ext_param_page = total_pages end
        local start_i = (ext_param_page - 1) * EXT_ROWS_PER_PAGE
        for r = 1, EXT_ROWS_PER_PAGE do
            local rw = ext_param_rows[r]
            local pd = params[start_i + r]
            if pd then
                rw.root:Show()
                rw.lbl:SetString(T(pd.zh, pd.en))
                local v = p.values[pd.key]
                if v == nil then v = pd.default end
                if pd.type == "bool" then
                    rw.mbg:Hide(); rw.mbtn:Hide(); rw.pbg:Hide(); rw.pbtn:Hide()
                    local on = v > 0.5
                    rw.vbtn:SetText(on and T("开", "ON") or T("关", "OFF"))
                    rw.vbtn:SetTextColour(on and 0.48 or 0.70, on and 1.0 or 0.74, on and 0.68 or 0.80, 1.0)
                else
                    rw.mbg:Show(); rw.mbtn:Show(); rw.pbg:Show(); rw.pbtn:Show()
                    rw.vbtn:SetText(string.format(pd.fmt or "%.2f", v * (pd.scale or 1)))
                    rw.vbtn:SetTextColour(1.0, 0.90, 0.60, 1.0)
                end
            else
                rw.root:Hide()
            end
        end

        if total_pages > 1 then
            ext_pager_root:Show()
            ext_pg_prev:SetText(T("< 上页", "< Prev"))
            ext_pg_next:SetText(T("下页 >", "Next >"))
            ext_pg_txt:SetString(string.format("%d / %d", ext_param_page, total_pages))
        else
            ext_pager_root:Hide()
        end
    end

    -- =========================================================================
    -- Description bar (Pro only) + mode application
    -- =========================================================================
    UI.default_info = {
        zh = "说明栏", en = "Help",
        dzh = "把鼠标移到任意选项上（或点一下名称），这里会用大白话告诉你它是干什么的。",
        den = "Hover over (or click) any option and a plain-language explanation shows up here.",
    }
    UI.desc_bg = NewPill(panel, 0, UI.L.desc_y, UI.L.full_w, UI.L.desc_h, 0.032, 0.042, 0.062, 0.94, false, false)
    UI.desc_accent = NewAtlasImg(panel, "divider_fade.tex", 0, UI.L.desc_y + UI.L.desc_h * 0.5 - 1, UI.L.full_w - 28, 2, 0.92, 0.74, 0.36, 0.65, false)
    UI.desc_title = NewText(panel, 14, "", 0, UI.L.desc_y + 18, UI.L.full_w - 22, 18, G.ANCHOR_LEFT, 0.97, 0.82, 0.48, 1.0)
    UI.desc_body = NewText(panel, 13, "", 0, UI.L.desc_y - 9, UI.L.full_w - 22, 38, G.ANCHOR_LEFT, 0.78, 0.85, 0.94, 0.96)
    UI.pro_chrome[#UI.pro_chrome + 1] = UI.desc_bg
    UI.pro_chrome[#UI.pro_chrome + 1] = UI.desc_accent
    UI.pro_chrome[#UI.pro_chrome + 1] = UI.desc_title
    UI.pro_chrome[#UI.pro_chrome + 1] = UI.desc_body

    ApplyMode = function()
        local pro = (panel_ui_mode == "pro")
        if pro then tab_roots[1]:Hide() else tab_roots[1]:Show() end
        for tid = 2, 8 do
            if pro and tid == active_tab then tab_roots[tid]:Show() else tab_roots[tid]:Hide() end
        end
        for i = 1, #UI.pro_chrome do
            local cw = UI.pro_chrome[i]
            if pro then cw:Show() else cw:Hide() end
        end
    end

    local function RefreshTelemetry()
        local snap = api.GetSnapshot()
        local lang_now = ResolveSnapLang(snap)
        if lang_now ~= UI.lang_now then
            UI.lang_now = lang_now
            UI.zh_now = (lang_now == "zh")
            if panel_refresh_fn then
                panel_refresh_fn()
                return
            end
        end
        local exp_ver = tostring(snap.expected_dll_ver or "2.9.7")
        local ver = tostring(snap.dll_ver or exp_ver)
        if snap.dll_status == "ok" then
            UI.st_bg:SetTint(0.04, 0.12, 0.09, 0.84)
            UI.st2:SetColour(0.50, 1.0, 0.68, 0.96)
            local ws_s = snap.has_world_studio and T("（3D 光影可用）", " (3D lighting ready)") or T("（基础功能）", " (basic)")
            UI.st2:SetString(TrFmtLang(UI.lang_now,
                "● 原生引擎已连接 v%s%s",
                "● Native engine connected v%s%s",
                ver, ws_s))
        elseif snap.dll_status == "wrong_flavor" then
            UI.st_bg:SetTint(0.26, 0.14, 0.03, 0.94)
            UI.st2:SetColour(1.0, 0.84, 0.36, 1.0)
            UI.st2:SetString(T(
                "● 检测到标准纯净版 DLL：请安装专业版 dinput8.dll（GitHub/群 978808336）",
                "● Standard DLL detected: install Pro dinput8.dll (GitHub/QQ 978808336)"))
        elseif snap.dll_status == "outdated" then
            UI.st_bg:SetTint(0.22, 0.12, 0.03, 0.92)
            UI.st2:SetColour(1.0, 0.90, 0.42, 1.0)
            UI.st2:SetString(TrFmtLang(UI.lang_now,
                "● dinput8.dll 版本过旧 (%s)，请更新到 v%s",
                "● Outdated dinput8.dll (%s) - please update to v%s",
                ver, exp_ver))
        else
            UI.st_bg:SetTint(0.20, 0.11, 0.04, 0.88)
            UI.st2:SetColour(1.0, 0.82, 0.48, 1.0)
            UI.st2:SetString(TrFmtLang(UI.lang_now,
                "● 未检测到新版 dinput8.dll（基础功能可用，3D 光影需 v%s）",
                "● New dinput8.dll not found (basics OK; 3D lighting needs v%s)",
                exp_ver))
        end

        local net_s = ""
        if snap.net_connected and (snap.ping_avg or -1) >= 0 then
            net_s = ((snap.loss_cur or 0) >= 0.5)
                and TrFmtLang(UI.lang_now, " | 延迟%dms(丢包%.0f%%)", " | %dms(%.0f%%)", snap.ping_avg, snap.loss_cur)
                or TrFmtLang(UI.lang_now, " | 延迟%dms", " | %dms", snap.ping_avg)
        end
        local t1 = TrFmtLang(UI.lang_now,
            "帧率 %.0f · 低帧 %.0f%s",
            "FPS %.0f · 1%%Low %.0f%s",
            snap.avg_fps or 0, snap.low1_fps or 0, net_s)
        UI.st1:SetString(string.format("[%s] ", tostring(snap.render_backend or "D3D9")) .. t1)

        if UI.diag1 then
            UI.diag1:SetString(TrFmtLang(UI.lang_now,
                "后端 %s · 峰值忙时 %.1fms · 显存 %.0fMB · DLL %s",
                "Backend %s · busy %.1fms · VRAM %.0fMB · DLL %s",
                tostring(snap.render_backend or "D3D9"), snap.busy_ms or 0, snap.vram_mb or 0, tostring(snap.dll_status or "none")))
            local lat_s = snap.d3d9ex_active
                and string.format("%d/%d", snap.cur_lat or 1, snap.orig_lat or 3)
                or (snap.has_dll and tostring(snap.cur_lat or 3) or "-")
            UI.diag2:SetString(TrFmtLang(UI.lang_now,
                "渲染队列 %s · 缓冲池 %.0f%% · 优先包 %d · 异步存档 %d · 防漏点击 %d",
                "Queue %s · VB %.0f%% · QoS %d · AsyncSave %d · FlickRescue %d",
                lat_s, snap.vb_hit_pct or 0, snap.rpc_imm or 0, snap.async_save_ok or 0, snap.flick_rescues or 0))
            UI.diag3:SetString(TrFmtLang(UI.lang_now,
                "反馈/交流 QQ 群：%s（截图本区 + dst_fps_plugin.log）",
                "Feedback QQ group: %s (screenshot + dst_fps_plugin.log)",
                UI.QQ_GROUP))
        end
        if #UI.clarity_groups > 0 then
            local cur_g = snap.clarity_grade or 0
            for gi = 1, #UI.clarity_groups do
                local grp = UI.clarity_groups[gi]
                if grp.lbl then
                    grp.lbl:SetString(T(grp.lbl_zh, grp.lbl_en))
                end
                for gid = 0, 3 do
                    local info = grp.btns[gid]
                    local bg = grp.bgs[gid]
                    if info and bg then
                        info.btn:SetText(T(info.zh, info.en))
                        if cur_g == gid then
                            if gid == 3 then
                                bg:SetTint(0.38, 0.24, 0.08, 0.98)
                                info.btn:SetTextColour(1.0, 0.92, 0.58, 1.0)
                            elseif gid == 2 then
                                bg:SetTint(0.14, 0.28, 0.46, 0.98)
                                info.btn:SetTextColour(0.68, 0.94, 1.0, 1.0)
                            elseif gid == 1 then
                                bg:SetTint(0.10, 0.32, 0.30, 0.96)
                                info.btn:SetTextColour(0.58, 1.0, 0.86, 1.0)
                            else
                                bg:SetTint(0.16, 0.22, 0.30, 0.96)
                                info.btn:SetTextColour(0.78, 0.92, 1.0, 1.0)
                            end
                        else
                            bg:SetTint(0.12, 0.13, 0.18, 0.90)
                            info.btn:SetTextColour(0.72, 0.76, 0.84, 0.95)
                        end
                    end
                end
            end
        end
        if UI.clarity_meta then
            local cs = snap.clarity_stats or {}
            local cur_g = snap.clarity_grade or 0
            local be = tostring(snap.render_backend or "D3D9")
            if cur_g == 0 then
                UI.clarity_meta:SetColour(0.68, 0.76, 0.86, 0.92)
                UI.clarity_meta:SetString(T(
                    "原版纯净：GPU 重建 0.00ms · 原生像素零改动",
                    "Vanilla Pure: 0.00ms GPU Compute · untouched stock image"))
            elseif cur_g >= 2 and cs.supported ~= true then
                UI.clarity_meta:SetColour(0.98, 0.80, 0.45, 0.96)
                UI.clarity_meta:SetString(TrFmtLang(UI.lang_now,
                    "当前 %s 后端：16×AF 与清晰管线生效；切至 Native OpenGL 解锁超清/蓝光 GPU 计算",
                    "Current %s backend: AF/BCAS active; Native OpenGL required for Compute UHD/BluRay",
                    be))
            elseif cur_g >= 2 then
                local g_ms = cs.gpu_ms or 0.0
                if g_ms > 8.0 then
                    UI.clarity_meta:SetColour(1.0, 0.82, 0.44, 0.98)
                else
                    UI.clarity_meta:SetColour(0.56, 0.98, 0.84, 0.98)
                end
                local hdr_s = (cs.hdr_lm == true) and T("16F HDR光照", "16F HDR LM") or T("1.0x光照", "1.0x LM")
                UI.clarity_meta:SetString(TrFmtLang(UI.lang_now,
                    "GPU重建 %.2fms · %s · 阴影 %d · 额外显存 %.0fMB",
                    "GPU Compute %.2fms · %s · Shadow %d · +VRAM %.0fMB",
                    g_ms, hdr_s, cs.shadow_res or 0, cs.vram_mb or 0))
            else
                UI.clarity_meta:SetColour(0.58, 0.96, 0.84, 0.96)
                UI.clarity_meta:SetString(T(
                    "清晰档已启用：16×AF · 1.0×全分辨率光照 · -0.60 LOD · 0.00ms 计算开销",
                    "HD Clarity active: 16x AF · 1.0x LightMap · -0.60 LOD · 0.00ms compute"))
            end
        end
        if UI.clarity_str_val and UI.clarity_str_fill then
            local cs_val = tonumber(snap.clarity_strength) or 1.00
            if cs_val < 0.20 then cs_val = 0.20 elseif cs_val > 1.50 then cs_val = 1.50 end
            local active_comp = ((snap.clarity_grade or 0) >= 2)
            if UI.clarity_str_lbl then
                UI.clarity_str_lbl:SetString(T("计算重构强度", "Compute Strength"))
                if active_comp then
                    UI.clarity_str_lbl:SetColour(0.92, 0.96, 1.0, 1.0)
                else
                    UI.clarity_str_lbl:SetColour(0.58, 0.64, 0.72, 0.85)
                end
            end
            UI.clarity_str_val:SetText(string.format("%.0f%%", cs_val * 100.0))
            if active_comp then
                UI.clarity_str_val:SetTextColour(0.45, 1.0, 0.72, 1.0)
            else
                UI.clarity_str_val:SetTextColour(0.58, 0.64, 0.72, 0.85)
            end
            local frac = (cs_val - 0.20) / 1.30
            if frac < 0 then frac = 0 elseif frac > 1 then frac = 1 end
            local fw = math.max(1.0, frac * TRACK_W)
            local tx0 = UI.clarity_str_track_x0 or TRACK_X0
            UI.clarity_str_fill:ScaleToSize(fw, 4)
            UI.clarity_str_fill:SetPosition(tx0 + fw * 0.5, 0, 0)
            if UI.clarity_str_knob then
                UI.clarity_str_knob:SetPosition(tx0 + fw, 0, 0)
            end
            if active_comp then
                UI.clarity_str_fill:SetTint(0.24, 0.78, 0.92, 0.96)
                if UI.clarity_str_knob then UI.clarity_str_knob:SetTint(0.84, 0.96, 1.0, 1.0) end
            else
                UI.clarity_str_fill:SetTint(0.32, 0.36, 0.42, 0.72)
                if UI.clarity_str_knob then UI.clarity_str_knob:SetTint(0.48, 0.52, 0.58, 0.80) end
            end
        end
        if #UI.gi_groups > 0 then
            local cur_gm = (snap.preset == 0) and 0 or math.floor(((snap.tune and snap.tune.gi_mode) or 0) + 0.5)
            for gi = 1, #UI.gi_groups do
                local grp = UI.gi_groups[gi]
                for mid = 0, 2 do
                    local info = grp.btns[mid]
                    local bg = grp.bgs[mid]
                    if info and bg then
                        info.btn:SetText(T(info.zh, info.en))
                        if cur_gm == mid then
                            if mid == 2 then
                                bg:SetTint(0.38, 0.24, 0.08, 0.98)
                                info.btn:SetTextColour(1.0, 0.92, 0.58, 1.0)
                            elseif mid == 1 then
                                bg:SetTint(0.10, 0.32, 0.30, 0.96)
                                info.btn:SetTextColour(0.58, 1.0, 0.86, 1.0)
                            else
                                bg:SetTint(0.16, 0.22, 0.30, 0.96)
                                info.btn:SetTextColour(0.78, 0.92, 1.0, 1.0)
                            end
                        else
                            bg:SetTint(0.12, 0.13, 0.18, 0.90)
                            info.btn:SetTextColour(0.72, 0.76, 0.84, 0.95)
                        end
                    end
                end
            end
        end
        if UI.gi_meta then
            local gs = snap.gi_stats or {}
            local cur_gm = (snap.preset == 0) and 0 or math.floor(((snap.tune and snap.tune.gi_mode) or 0) + 0.5)
            if gs.available ~= true then
                UI.gi_meta:SetColour(0.98, 0.80, 0.45, 0.95)
                UI.gi_meta:SetString(T(
                    "需要新版 dinput8.dll (HyperShade v3 M4) 解锁实时全局光照",
                    "Requires updated dinput8.dll (HyperShade v3 M4) for real-time GI"))
            elseif cur_gm <= 0 then
                UI.gi_meta:SetColour(0.68, 0.76, 0.86, 0.92)
                UI.gi_meta:SetString(T(
                    "GI 已关闭 · 0.00ms 开销",
                    "GI Off · 0.00ms overhead"))
            elseif cur_gm == 1 then
                UI.gi_meta:SetColour(0.56, 0.98, 0.84, 0.98)
                UI.gi_meta:SetString(TrFmtLang(UI.lang_now,
                    "L1 暖光反弹运行中 · %.2fms · 256×144 零发灰漫射",
                    "L1 Warm Bounce active · %.2fms · 256x144 albedo bounce",
                    gs.gpu_ms or 0.0))
            else
                if gs.l2_ready == true then
                    UI.gi_meta:SetColour(1.0, 0.86, 0.52, 0.98)
                    UI.gi_meta:SetString(TrFmtLang(UI.lang_now,
                        "L2 Radiance Cascades · %.2fms · 光源 %d · 墙体 %d",
                        "L2 Radiance Cascades · %.2fms · Lights %d · Walls %d",
                        gs.gpu_ms or 0.0, gs.lights or 0, gs.walls or 0))
                else
                    UI.gi_meta:SetColour(0.98, 0.80, 0.45, 0.96)
                    UI.gi_meta:SetString(TrFmtLang(UI.lang_now,
                        "L2 已自动回退 L1（需 GL 4.3 Compute）· %.2fms",
                        "L2 auto-fallback to L1 (needs GL 4.3 Compute) · %.2fms",
                        gs.gpu_ms or 0.0))
                end
            end
        end
        if #UI.hw_groups > 0 then
            local cur_t = snap.hardware_tier or 1
            for gi = 1, #UI.hw_groups do
                local grp = UI.hw_groups[gi]
                if grp.lbl then
                    grp.lbl:SetString(T(grp.lbl_zh, grp.lbl_en))
                end
                for tid = 0, 2 do
                    local info = grp.btns[tid]
                    local bg = grp.bgs[tid]
                    if info and bg then
                        info.btn:SetText(T(info.zh, info.en))
                        if cur_t == tid then
                            if tid == 2 then
                                bg:SetTint(0.42, 0.28, 0.10, 0.97)
                                info.btn:SetTextColour(1.0, 0.92, 0.62, 1.0)
                            else
                                bg:SetTint(0.14, 0.30, 0.38, 0.96)
                                info.btn:SetTextColour(0.72, 0.96, 1.0, 1.0)
                            end
                        else
                            bg:SetTint(0.12, 0.13, 0.18, 0.90)
                            info.btn:SetTextColour(0.72, 0.76, 0.84, 0.95)
                        end
                    end
                end
            end
        end
        if UI.hw_meta then
            local hw = snap.hw_info or {}
            local pr_str = (hw.persistent_ring == true) and T("开", "ON") or T("关", "OFF")
            UI.hw_meta:SetString(TrFmtLang(UI.lang_now,
                "CPU %d核 · RAM %.0fGB · GL %d.%d · 持久环:%s · VB:%dMB 影:%dMB",
                "CPU %dc · RAM %.0fGB · GL %d.%d · AZDO:%s · VB:%dMB SC:%dMB",
                hw.cores or 0, (hw.ram_mb or 0) / 1024.0, hw.gl_major or 0, hw.gl_minor or 0,
                pr_str, hw.vb_max_mb or 0, hw.sc_max_mb or 0))
        end
        if UI.prof_btn and UI.prof_txt then
            local ps = snap.prof_state or {}
            if ps.running == true then
                UI.prof_bg:SetTint(0.32, 0.24, 0.10, 0.96)
                UI.prof_btn:SetText(T("采样中... 请正常操作3秒", "Scanning... keep playing 3s"))
                UI.prof_btn:SetTextColour(1.0, 0.92, 0.60, 1.0)
                UI.prof_txt:SetString(T("正在统计各 Mod Lua 指令耗时占比...", "Sampling Lua instruction hotspots across active Mods..."))
            elseif type(ps.top_mods) == "table" and #(ps.top_mods) > 0 then
                UI.prof_bg:SetTint(0.14, 0.28, 0.22, 0.95)
                UI.prof_btn:SetText(T("重新 3秒定位卡顿 Mod", "Re-scan FPS Culprits (3s)"))
                UI.prof_btn:SetTextColour(0.68, 1.0, 0.82, 1.0)
                local parts = {}
                for i = 1, math.min(3, #(ps.top_mods)) do
                    local m = ps.top_mods[i]
                    parts[i] = string.format("%d.%s(%.0f%%)", i, tostring(m.name or "?"), m.pct or 0)
                end
                local l2 = (type(ps.top_lines) == "table" and ps.top_lines[1])
                    and string.format("Top1: %s (%.0f%%)", tostring(ps.top_lines[1].line or "?"), ps.top_lines[1].pct or 0)
                    or ""
                UI.prof_txt:SetString(table.concat(parts, "  ") .. ((#l2 > 0) and ("\n" .. l2) or ""))
            else
                UI.prof_bg:SetTint(0.16, 0.24, 0.30, 0.95)
                UI.prof_btn:SetText(T("3秒定位卡顿 Mod (谁在吃帧率)", "3s FPS Culprit Scan"))
                UI.prof_btn:SetTextColour(0.76, 0.96, 1.0, 1.0)
                UI.prof_txt:SetString(T(
                    "点上方按钮采样3秒，直接点名最吃帧率的 Mod 与函数",
                    "Click above to sample 3s and pinpoint laggy Mods & functions"))
            end
        end
        -- QQ group header button (copy feedback flash auto-expires after ~2.5s)
        local fnNow = rawget(G, "GetTimeRealSeconds")
        local now_t = (type(fnNow) == "function") and fnNow() or 0
        if UI.qq_flash and (now_t - (UI.qq_flash_t or 0)) > 2.5 then
            UI.qq_flash = nil
        end
        if UI.qq_flash == 1 then
            UI.qq_btn:SetText(T("已复制群号，去 QQ 粘贴搜索", "Copied! Paste in QQ search"))
            UI.qq_btn:SetTextColour(0.50, 1.0, 0.70, 1.0)
        elseif UI.qq_flash == 2 then
            UI.qq_btn:SetText(TrFmtLang(UI.lang_now, "QQ群 %s（请手动输入）", "QQ group %s (type manually)", UI.QQ_GROUP))
            UI.qq_btn:SetTextColour(1.0, 0.85, 0.50, 1.0)
        else
            UI.qq_btn:SetText(TrFmtLang(UI.lang_now, "反馈交流群 %s（点击复制）", "QQ %s (click to copy)", UI.QQ_GROUP))
            UI.qq_btn:SetTextColour(0.98, 0.80, 0.42, 1.0)
        end
        if panel_ui_mode == "pro" and active_tab == 8 then
            RefreshExtTab()
        end
    end

    local function ToggleIsOn(d, snap, fl, tn)
        local s = d.src
        if s == "tune" then return (tonumber(tn[d.key]) or 0) > 0.5 end
        if s == "flag" then return fl[d.key] == true end
        if s == "skeletal" then return snap.skeletal == true end
        if s == "lowlat" then return snap.low_latency == true end
        if s == "clip" then return snap.clip_cursor == true end
        if s == "hud" then return snap.hud_show ~= false end
        if s == "bundle" then
            local b = snap.bundles
            return type(b) == "table" and b[d.key] == true
        end
        return false
    end

    local function RefreshStepper(sw, snap, fl, tn)
        sw.lbl:SetString(T(sw.zh, sw.en))
        local rawv = tonumber(tn[sw.key]) or 0
        sw.val_btn:SetText(string.format(sw.fmt, rawv * sw.scale))
        local active = true
        if sw.flag ~= nil then
            active = (fl[sw.flag] == true)
        elseif sw.skeletal_only then
            active = (snap.skeletal == true) and (snap.has_dll == true)
        elseif sw.native_ws then
            active = (snap.has_world_studio == true) and (snap.preset ~= 0)
        elseif sw.hitfeel_only then
            active = (tonumber(tn.hitfeel_enabled) or 0) > 0.5 and (snap.preset ~= 0)
        end
        sw.active = active
        local b = (type(snap.bounds) == "table") and snap.bounds[sw.key] or nil
        if b and b.max > b.min then
            local tx0 = sw.track_x0 or TRACK_X0
            local span = b.max - b.min
            local frac = (rawv - b.min) / span
            if frac < 0 then frac = 0 elseif frac > 1 then frac = 1 end
            local kx = tx0 + frac * TRACK_W
            sw.knob:SetPosition(kx, sw.ry, 0)
            sw.knob_edge:SetPosition(kx, sw.ry, 0)
            local fw = frac * TRACK_W
            if fw < 0.5 then fw = 0.5 end
            sw.fill:ScaleToSize(fw, 4)
            sw.fill:SetPosition(tx0 + fw * 0.5, sw.ry, 0)
            if active then
                sw.fill:SetTint(0.20, 0.72, 0.64, 0.95)
            else
                sw.fill:SetTint(0.30, 0.34, 0.40, 0.70)
            end
            local dfrac = ((b.default or b.min) - b.min) / span
            if dfrac < 0 then dfrac = 0 elseif dfrac > 1 then dfrac = 1 end
            sw.tick:SetPosition(tx0 + dfrac * TRACK_W, sw.ry, 0)
            sw.tick:SetTint(0.95, 0.74, 0.36, active and 0.80 or 0.40)
            local changed = math.abs(rawv - (b.default or rawv)) > 1e-4
            sw.mark:SetTint(0.95, 0.74, 0.36, changed and 0.95 or 0.0)
        end
        PaintKnob(sw)
        if active then
            sw.bg:SetTint(0.095, 0.108, 0.145, 0.90)
            sw.lbl:SetColour(0.92, 0.95, 0.98, 1.0)
            sw.val_btn:SetTextColour(0.45, 1.0, 0.72, 1.0)
        else
            sw.bg:SetTint(0.08, 0.085, 0.11, 0.70)
            sw.lbl:SetColour(0.58, 0.62, 0.68, 0.88)
            sw.val_btn:SetTextColour(0.56, 0.60, 0.66, 0.85)
        end
    end

    local function RefreshStates()
        local snap = api.GetSnapshot()
        local lang_now = ResolveSnapLang(snap)
        local fl = snap.flags or {}
        local tn = snap.tune or {}
        local slots = snap.slot_saved or {}
        UI.lang_now = lang_now
        UI.zh_now = (lang_now == "zh")
        if type(snap.bounds) == "table" then UI.bounds = snap.bounds end

        UI.title:SetString(T("HyperSmooth 专业版", "HyperSmooth Pro"))
        UI.subtitle:SetString(T("超帧与硬件解放引擎 v3.0", "240FPS & Hardware Engine v3.0"))
        share_open_btn:SetText(T("分享 / 导入方案码", "Share / Import"))
        home_reset_btn:SetText(T("恢复原版纯净", "Restore Vanilla"))
        home_pro_btn:SetText(T("专业调参 >>", "Pro Tuning >>"))
        sc_title:SetString(T("HyperShade · 方案分享与视觉闭环", "HyperShade · Share & Look Match"))
        sc_copy_btn:SetText(T("复制分享码", "Copy Code"))
        sc_json_btn:SetText(T("导出全部方案至 hypersmooth_presets.json", "Export All to hypersmooth_presets.json"))
        sc_chk_btn:SetText(T("导入前校验", "Validate"))
        sc_go_btn:SetText(T("安全导入并应用", "Safe Import"))
        sc_undo_btn:SetText(T("撤销导入", "Undo"))
        RefreshShareCardHeader(snap)
        if UI.preset_card and UI.preset_card.Refresh then
            UI.preset_card.Refresh(snap)
        end
        RefreshExtTab()

        for i = 1, #section_banners do
            local sb = section_banners[i]
            sb.txt:SetString(T(sb.zh, sb.en))
        end
        for i = 1, #UI.texts do
            local tx = UI.texts[i]
            tx.btn:SetText(T(tx.zh, tx.en))
        end

        for i = 1, #UI.mode_btns do
            local mb = UI.mode_btns[i]
            mb.btn:SetText(T(mb.zh, mb.en))
            if panel_ui_mode == mb.id then
                mb.bg:SetTint(0.42, 0.31, 0.12, 0.97)
                mb.btn:SetTextColour(1.0, 0.92, 0.62, 1.0)
            else
                mb.bg:SetTint(0.12, 0.14, 0.19, 0.92)
                mb.btn:SetTextColour(0.70, 0.75, 0.82, 0.95)
            end
        end

        for i = 1, #home_cards do
            local hc = home_cards[i]
            hc.name:SetString(T(preset_labels_zh[hc.id], preset_labels_en[hc.id]))
            hc.desc:SetString(T(preset_desc_zh[hc.id], preset_desc_en[hc.id]))
            if snap.preset == hc.id then
                hc.border:SetTint(0.95, 0.74, 0.36, 0.95)
                hc.bg:SetTint(0.22, 0.17, 0.08, 0.98)
                hc.name:SetColour(1.0, 0.92, 0.62, 1.0)
                hc.desc:SetColour(0.86, 0.78, 0.60, 1.0)
            else
                hc.border:SetTint(0.95, 0.74, 0.36, 0.0)
                hc.bg:SetTint(0.10, 0.115, 0.15, 0.96)
                hc.name:SetColour(0.86, 0.89, 0.94, 1.0)
                hc.desc:SetColour(0.58, 0.66, 0.76, 0.95)
            end
        end

        for i = 1, #preset_btns do
            local pb = preset_btns[i]
            pb.btn:SetText(T(preset_labels_zh[pb.id], preset_labels_en[pb.id]))
            if snap.preset == pb.id then
                pb.bg:SetTint(0.45, 0.34, 0.14, 0.95)
                pb.btn:SetTextColour(1.0, 0.92, 0.62, 1.0)
            else
                pb.bg:SetTint(0.14, 0.14, 0.18, 0.88)
                pb.btn:SetTextColour(0.74, 0.77, 0.82, 0.95)
            end
        end

        for i = 1, #tab_btns do
            local tb = tab_btns[i]
            tb.btn:SetText(T(tb.zh, tb.en))
            if active_tab == tb.id then
                tb.bg:SetTint(0.24, 0.36, 0.48, 0.96)
                tb.btn:SetTextColour(0.98, 0.96, 0.78, 1.0)
                if tb.bar then tb.bar:SetTint(0.95, 0.74, 0.36, 0.95) end
            else
                tb.bg:SetTint(0.12, 0.13, 0.17, 0.86)
                tb.btn:SetTextColour(0.72, 0.76, 0.82, 0.92)
                if tb.bar then tb.bar:SetTint(0.95, 0.74, 0.36, 0.0) end
            end
        end

        for i = 1, #UI.slot_lbls do
            UI.slot_lbls[i]:SetString(T("我的方案", "My Looks"))
        end

        for i = 1, #slot_widgets do
            local sw = slot_widgets[i]
            local has_s = slots[sw.idx] == true
            sw.sbtn:SetText(TrFmtLang(UI.lang_now, "存%d", "S%d", sw.idx))
            sw.lbtn:SetText(has_s
                and TrFmtLang(UI.lang_now, "读%d", "L%d", sw.idx)
                or TrFmtLang(UI.lang_now, "空%d", "-%d", sw.idx))
            if has_s then
                sw.lbg:SetTint(0.12, 0.26, 0.32, 0.94)
                sw.lbtn:SetTextColour(0.56, 0.96, 1.0, 1.0)
            else
                sw.lbg:SetTint(0.12, 0.13, 0.16, 0.76)
                sw.lbtn:SetTextColour(0.52, 0.56, 0.62, 0.84)
            end
        end

        for i = 1, #mood_btns do
            local mb = mood_btns[i]
            mb.btn:SetText(T(mb.zh, mb.en))
        end
        for i = 1, #tab_reset_btns do
            local rb = tab_reset_btns[i]
            rb.btn:SetText(T(rb.zh, rb.en))
        end

        for i = 1, #all_steppers do
            RefreshStepper(all_steppers[i], snap, fl, tn)
        end

        local hud_show = (snap.hud_show ~= false)
        for i = 1, #toggle_widgets do
            local tw = toggle_widgets[i]
            local d = tw.def
            tw.lbl:SetString(T(d.zh, d.en))
            if tw.dlbl then tw.dlbl:SetString(T(d.hzh, d.hen)) end
            if d.src == "hud" then
                local detail = (snap.hud_mode == "detail")
                tw.val:SetString(not hud_show
                    and T("[隐藏]", "[Off]")
                    or (detail and T("[详细]", "[Detail]") or T("[简洁]", "[Compact]")))
                if hud_show then
                    tw.val:SetColour(0.42, 0.92, 1.0, 1.0)
                    tw.lbl:SetColour(0.92, 0.95, 0.98, 1.0)
                else
                    tw.val:SetColour(0.55, 0.58, 0.64, 0.88)
                    tw.lbl:SetColour(0.78, 0.82, 0.88, 0.95)
                end
            elseif d.src == "lang" then
                local ml = snap.mod_lang or "auto"
                local disp = (type(HS_Locale) == "table" and type(HS_Locale.LangDisplayName) == "function")
                    and HS_Locale.LangDisplayName(ml, lang_now)
                    or tostring(ml)
                tw.val:SetString("[" .. disp .. "]")
                tw.val:SetColour(0.98, 0.84, 0.48, 1.0)
                tw.lbl:SetColour(0.92, 0.95, 0.98, 1.0)
            else
                local on = ToggleIsOn(d, snap, fl, tn)
                SetSwitch(tw.sw, on)
                if on then
                    tw.bg:SetTint(0.09, 0.19, 0.18, 0.93)
                    tw.lbl:SetColour(0.92, 0.99, 0.96, 1.0)
                else
                    tw.bg:SetTint(0.095, 0.108, 0.145, 0.90)
                    tw.lbl:SetColour(0.78, 0.82, 0.88, 0.95)
                end
            end
        end

        if UI.scale_lbl then
            UI.scale_lbl:SetString(T("面板显示大小（点数值重置）", "Panel Scale (Click to Reset)"))
        end
        if UI.scale_val then
            local sc = tonumber(snap.panel_scale) or (type(api.GetPanelScale) == "function" and api.GetPanelScale() or 1.0)
            UI.scale_val:SetText(string.format("%.0f%%", sc * 100))
        end

        for tid = 2, 7 do
            local page = pages[tid]
            if page then
                for si = 1, #page.secs do
                    local sec = page.secs[si]
                    local open = (page.open == si)
                    sec.hdr.lbl:SetString(T(sec.zh, sec.en))
                    sec.hdr.badge:SetString(sec.count > 0 and tostring(sec.count) or "")
                    if sec.hdr.chev_d and sec.hdr.chev_r then
                        if open then
                            sec.hdr.chev_d:Show()
                            sec.hdr.chev_r:Hide()
                        else
                            sec.hdr.chev_d:Hide()
                            sec.hdr.chev_r:Show()
                        end
                    end
                    if open then
                        sec.hdr.bg:SetTint(0.16, 0.21, 0.30, 0.98)
                        sec.hdr.accent:SetTint(0.96, 0.78, 0.40, 1.0)
                    else
                        sec.hdr.bg:SetTint(0.10, 0.13, 0.18, 0.92)
                        sec.hdr.accent:SetTint(0.55, 0.62, 0.74, 0.55)
                    end
                end
            end
        end

        if UI.info then
            ShowInfo(UI.info)
        else
            ShowInfo(UI.default_info)
        end
        RefreshTelemetry()
    end


    -- Per-frame UI animation: hover glow / press flash, [-]/[+] hold-repeat, slider drag
    root.OnUpdate = function(self, dt)
        if not panel_visible then
            if UI.hold then UI.hold = nil end
            if UI.drag then
                UI.drag.hot = false
                PaintKnob(UI.drag)
                UI.drag = nil
            end
            return
        end
        if type(dt) ~= "number" or dt <= 0 then return end
        if dt > 0.1 then dt = 0.1 end
        for fx in pairs(UI.fx_active) do
            fx.hover = fx.hover + (fx.hover_t - fx.hover) * math.min(1.0, dt * 16.0)
            fx.press = fx.press * math.max(0.0, 1.0 - dt * 7.0)
            local a = fx.hover * 0.11 + fx.press * 0.26
            if math.abs(fx.hover - fx.hover_t) < 0.01 and fx.press < 0.01 then
                fx.hover = fx.hover_t
                fx.press = 0.0
                a = fx.hover * 0.11
                UI.fx_active[fx] = nil
            end
            fx.img:SetTint(0.98, 0.86, 0.58, a)
        end
        for sw in pairs(UI.sw_anim) do
            local diff = sw.target - sw.pos
            if math.abs(diff) < 0.012 then
                sw.pos = sw.target
                PaintSwitchVisual(sw, sw.pos)
                UI.sw_anim[sw] = nil
            else
                sw.pos = sw.pos + diff * math.min(1.0, dt * 18.0)
                PaintSwitchVisual(sw, sw.pos)
            end
        end
        local TI = rawget(G, "TheInput")
        local down = false
        if TI ~= nil and type(TI.IsMouseDown) == "function" then
            down = TI:IsMouseDown(rawget(G, "MOUSEBUTTON_LEFT") or 1000) and true or false
        end
        if UI.hold then
            if down then
                local h = UI.hold
                h.t = h.t + dt
                local guard = 0
                while h.t >= h.nxt and guard < 4 do
                    h.fn()
                    h.nxt = h.nxt + ((h.t > 1.6) and 0.03 or 0.07)
                    guard = guard + 1
                end
            else
                UI.hold = nil
            end
        end
        if UI.drag then
            local sw = UI.drag
            if down then
                DragApply(sw, false)
            else
                DragApply(sw, true)
                sw.hot = false
                PaintKnob(sw)
                UI.drag = nil
            end
        end
    end
    if type(root.StartUpdating) == "function" then root:StartUpdating() end
    G.rawset(G, "HS_PanelDebug", UI)

    if type(api.GetUiMode) == "function" then
        local okm, m = pcall(api.GetUiMode)
        if okm and (m == "pro" or m == "simple") then panel_ui_mode = m end
    end
    ApplyMode()

    panel_refresh_fn = RefreshStates
    panel_release_focus_fn = UI.ReleaseTextFocus
    panel_telemetry_fn = RefreshTelemetry
    RefreshStates()
    return root
end

function HS_TogglePanel(force_state)
    local player = G.ThePlayer
    local hud = player and player.HUD
    if not hud then
        if G.print then
            G.print("[HyperSmooth] Live panel can only be opened in-game (enter a world first).")
        end
        return false
    end
    if not (panel_root and panel_root.inst and panel_root.inst:IsValid()) then
        local ok, built = pcall(CreateLiveCustomizerPanel, hud)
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
        if panel_release_focus_fn then pcall(panel_release_focus_fn) end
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
        local ui_lang = GetUiLang()
        local st_s = vis and TrLang(ui_lang, "已打开", "OPEN") or TrLang(ui_lang, "已关闭", "CLOSED")
        G.print(TrFmtLang(ui_lang,
            "[HyperSmooth] 专业版实时设置面板 -> %s",
            "[HyperSmooth] Live Pro Panel -> %s",
            st_s))
    end
    return vis
end)
