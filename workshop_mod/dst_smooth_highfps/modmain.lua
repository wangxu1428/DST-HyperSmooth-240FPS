local GLOBAL = GLOBAL
local TheSim = GLOBAL.TheSim
local TheInput = GLOBAL.TheInput
local KnownModIndex = GLOBAL.KnownModIndex
local Text = GLOBAL.require("widgets/text")
local TEMPLATES = nil
local function GetOptionsTemplates()
    if TEMPLATES == nil then
        TEMPLATES = GLOBAL.require("widgets/redux/templates")
    end
    return TEMPLATES
end
local pcall = GLOBAL.pcall
local rawget = GLOBAL.rawget
local rawset = GLOBAL.rawset
local getmetatable = GLOBAL.getmetatable or rawget(_G or GLOBAL, "getmetatable")
local setmetatable = GLOBAL.setmetatable or rawget(_G or GLOBAL, "setmetatable")
local type = GLOBAL.type
local pairs = GLOBAL.pairs
local ipairs = GLOBAL.ipairs
local next = GLOBAL.next
local math = GLOBAL.math
local string = GLOBAL.string
local table = GLOBAL.table
local tonumber = GLOBAL.tonumber
local tostring = GLOBAL.tostring
local _select = rawget(GLOBAL, "select")
local _os_tbl = rawget(GLOBAL, "os")
local _os_clock = (type(_os_tbl) == "table" and type(_os_tbl.clock) == "function") and _os_tbl.clock or nil
local _ok_ib, ImageButton = pcall(GLOBAL.require, "widgets/imagebutton")
if not _ok_ib then ImageButton = nil end

if type(modimport) == "function" then
    pcall(modimport, "hs_locale")
end

local function NormalizeLangCode(code)
    if type(HS_Locale) == "table" and type(HS_Locale.NormalizeLang) == "function" then
        return HS_Locale.NormalizeLang(code)
    end
    if type(code) ~= "string" then return nil end
    local s = code:lower():gsub("^%s+", ""):gsub("%s+$", "")
    if s == "zh" or s == "zhr" or s == "zht" or s == "cn" or s == "chs" or s == "cht" or s == "chinese" then
        return "zh"
    elseif s == "en" or s == "eng" or s == "english" then
        return "en"
    elseif s == "ja" or s == "jp" or s == "jpn" or s == "japanese" then
        return "ja"
    elseif s == "ko" or s == "kr" or s == "kor" or s == "korean" then
        return "ko"
    elseif s == "auto" then
        return "auto"
    end
    return nil
end

local current_mod_lang = "auto"
do
    local cfg_lang = (type(GetModConfigData) == "function") and GetModConfigData("mod_lang") or nil
    local norm = NormalizeLangCode(cfg_lang)
    if norm ~= nil then
        current_mod_lang = norm
    end
end

local function DetectGameLocale()
    if type(HS_Locale) == "table" and type(HS_Locale.DetectGameLang) == "function" then
        local ok_l, res_l = pcall(HS_Locale.DetectGameLang, GLOBAL)
        if ok_l and (res_l == "zh" or res_l == "en" or res_l == "ja" or res_l == "ko") then
            return res_l
        end
    end
    local lt = rawget(GLOBAL, "LanguageTranslator")
    if type(lt) == "table" and type(lt.defaultlang) == "string" and #lt.defaultlang > 0 then
        local dl = lt.defaultlang:lower()
        if dl == "zh" or dl == "zhr" or dl == "zht" or dl:sub(1, 2) == "zh" then
            return "zh"
        elseif dl == "ja" or dl == "jp" or dl == "jpn" or dl:sub(1, 2) == "ja" then
            return "ja"
        elseif dl == "ko" or dl == "kr" or dl == "kor" or dl:sub(1, 2) == "ko" then
            return "ko"
        elseif dl ~= "en" then
            return "en"
        end
    end
    local prof = rawget(GLOBAL, "Profile")
    if type(prof) == "table" and type(prof.GetLanguageID) == "function" then
        local ok_id, lid = pcall(prof.GetLanguageID, prof)
        if ok_id and type(lid) == "number" then
            if lid == 21 or lid == 22 or lid == 23 then return "zh" end
            if lid == 20 then return "ja" end
            if lid == 19 then return "ko" end
        end
    end
    local strings = rawget(GLOBAL, "STRINGS")
    local opt_str = type(strings) == "table" and type(strings.UI) == "table" and strings.UI.OPTIONS or nil
    if type(opt_str) == "table" and type(opt_str.ENABLED) == "string" then
        local ev = opt_str.ENABLED
        if ev == "启用" or ev == "啟用" then return "zh" end
        if ev == "オン" or ev == "有効" then return "ja" end
        if ev == "켜짐" or ev == "사용" then return "ko" end
    end
    return "en"
end

local function IsGameChineseLocale()
    return DetectGameLocale() == "zh"
end

local function ResolveUiLang()
    if current_mod_lang == "zh" or current_mod_lang == "en"
        or current_mod_lang == "ja" or current_mod_lang == "ko" then
        return current_mod_lang
    end
    return DetectGameLocale()
end

local function ResolveUiIsZh()
    return ResolveUiLang() == "zh"
end

local function L(zh, en, ja, ko)
    local lang = ResolveUiLang()
    if type(HS_Locale) == "table" and type(HS_Locale.Tr) == "function" then
        return HS_Locale.Tr(lang, zh, en, ja, ko)
    end
    if lang == "zh" then return zh end
    if lang == "ja" and ja ~= nil then return ja end
    if lang == "ko" and ko ~= nil then return ko end
    return en
end

local function GetDualModConflictMsg()
    return L(
        "[冲突提醒] 请勿同时启用标准纯净版与专业版！请仅保留一个并重进游戏",
        "[Conflict] Do not enable Pure & Pro editions together! Keep only one enabled.",
        "[競合警告] 純粋版とPro版を同時に有効にしないでください！どちらか1つのみ有効にしてください",
        "[충돌 경고] 순수 버전과 프로 버전을 동시에 활성화하지 마세요! 하나만 켜 주세요"
    )
end

-- Dual-Mod Mutual Exclusion Shield (Pure workshop-3843218492 vs Pro)
if rawget(GLOBAL, "__HYPERSMOOTH_MOD_ACTIVE") ~= nil then
    local cmsg = GetDualModConflictMsg()
    if type(GLOBAL.print) == "function" then
        GLOBAL.print("[HyperSmooth] WARNING: " .. cmsg .. " (active=" .. tostring(rawget(GLOBAL, "__HYPERSMOOTH_MOD_ACTIVE")) .. ")")
    end
    if type(AddClassPostConstruct) == "function" then
        local conflict_banner_shown = false
        AddClassPostConstruct("screens/playerhud", function(self)
            if conflict_banner_shown then return end
            conflict_banner_shown = true
            if Text ~= nil and type(self) == "table" and type(self.AddChild) == "function" then
                pcall(function()
                    local wtxt = self:AddChild(Text(rawget(GLOBAL, "NUMBERFONT") or rawget(GLOBAL, "BODYTEXTFONT"), 22, GetDualModConflictMsg()))
                    if wtxt.SetHAnchor and rawget(GLOBAL, "ANCHOR_RIGHT") ~= nil then wtxt:SetHAnchor(rawget(GLOBAL, "ANCHOR_RIGHT")) end
                    if wtxt.SetVAnchor and rawget(GLOBAL, "ANCHOR_TOP") ~= nil then wtxt:SetVAnchor(rawget(GLOBAL, "ANCHOR_TOP")) end
                    if wtxt.SetRegionSize then wtxt:SetRegionSize(1280, 30) end
                    if wtxt.SetHAlign and rawget(GLOBAL, "ANCHOR_RIGHT") ~= nil then wtxt:SetHAlign(rawget(GLOBAL, "ANCHOR_RIGHT")) end
                    if wtxt.SetPosition then wtxt:SetPosition(-795, -48, 0) end
                    if wtxt.SetColour then wtxt:SetColour(1.0, 0.85, 0.32, 0.98) end
                    if wtxt.SetClickable then wtxt:SetClickable(false) end
                    if self.inst and type(self.inst.DoTaskInTime) == "function" then
                        self.inst:DoTaskInTime(12.0, function()
                            if wtxt and wtxt.inst and wtxt.inst:IsValid() then
                                if wtxt.Kill then wtxt:Kill() elseif wtxt.Hide then wtxt:Hide() end
                            end
                        end)
                    end
                end)
            end
        end)
    end
    return
end
rawset(GLOBAL, "__HYPERSMOOTH_MOD_ACTIVE", "pro-3.0.0")

local dual_mod_conflict_detected = false
local dual_mod_conflict_toast_shown = false
if type(KnownModIndex) == "table" then
    local ok_c, has_pure = pcall(function()
        if type(KnownModIndex.IsModEnabledAny) == "function" then
            return KnownModIndex:IsModEnabledAny("workshop-3843218492")
        elseif type(KnownModIndex.IsModEnabled) == "function" then
            return KnownModIndex:IsModEnabled("workshop-3843218492")
        end
        return false
    end)
    if ok_c and has_pure == true then
        dual_mod_conflict_detected = true
        if type(GLOBAL.print) == "function" then
            GLOBAL.print("[HyperSmooth] WARNING: " .. GetDualModConflictMsg())
        end
    end
end

HS_GetUiLang = ResolveUiLang
HS_IsUiZh = function() return ResolveUiLang() == "zh" end

local function CompareKeptPointSlots(a, b)
    if a.weight ~= b.weight then return a.weight > b.weight end
    return (a.score or 0) > (b.score or 0)
end

local function ComparePointLights(a, b)
    if (a.is_flash == true) ~= (b.is_flash == true) then return a.is_flash == true end
    return (a.strength or 0) > (b.strength or 0)
end

if Asset ~= nil then
    Assets = {
        Asset("SHADER", "shaders/hs_kawase_down.ksh"),
        Asset("SHADER", "shaders/hs_kawase_up.ksh"),
        Asset("SHADER", "shaders/hs_postprocess_bloom.ksh"),
        Asset("SHADER", "shaders/hs_visual_final.ksh"),
        Asset("SHADER", "shaders/vfx_particle.ksh"),
        Asset("SHADER", "shaders/vfx_particle_add.ksh"),
        Asset("IMAGE", "fx/snow.tex"),
        Asset("IMAGE", "fx/smoke.tex"),
        Asset("IMAGE", "fx/spark.tex"),
        Asset("IMAGE", "fx/sparkle.tex"),
        Asset("IMAGE", "fx/petal.tex"),
        Asset("IMAGE", "fx/debris_rock.tex"),
        Asset("ANIM",  "anim/lightrays.zip"),
        Asset("IMAGE", "images/tree.tex"),
        Asset("IMAGE", "images/hs_cloud_shade.tex"),
        Asset("ATLAS", "images/hs_ui_atlas.xml"),
        Asset("IMAGE", "images/hs_ui_atlas.tex"),
        Asset("IMAGE", "levels/textures/ds_fog1.tex"),
    }
end

local HS_CFG = {}
HS_CFG.TARGET_FPS = GetModConfigData("target_fps")
if type(HS_CFG.TARGET_FPS) ~= "number" then HS_CFG.TARGET_FPS = 240 end
HS_CFG.VISUAL_PRESET = GetModConfigData("visual_preset")
if type(HS_CFG.VISUAL_PRESET) ~= "number" then HS_CFG.VISUAL_PRESET = 0 end
if HS_CFG.VISUAL_PRESET < 0 or HS_CFG.VISUAL_PRESET > 3 then HS_CFG.VISUAL_PRESET = 0 end

-- Player-First: 10 independent per-effect toggles (ALL default OFF -> 100% Vanilla Pure out of the box!)
HS_CFG.CFG_VIS_AF16         = GetModConfigData("visual_af16") == true
HS_CFG.CFG_VIS_LIGHTMAP     = GetModConfigData("visual_full_lightmap") == true
HS_CFG.CFG_VIS_CAS          = GetModConfigData("visual_cas") == true
HS_CFG.CFG_VIS_AO           = GetModConfigData("visual_contact_ao") == true
HS_CFG.CFG_VIS_ENV          = GetModConfigData("visual_calm_env") == true
HS_CFG.CFG_VIS_SOFT_BLOOM   = GetModConfigData("visual_soft_bloom") == true
HS_CFG.CFG_VIS_TONE         = GetModConfigData("visual_storybook_tone") == true
HS_CFG.CFG_VIS_MIP_SHARP    = GetModConfigData("visual_mip_sharp") == true
HS_CFG.CFG_VIS_DARK         = GetModConfigData("visual_dark_clarity") == true
HS_CFG.CFG_VIS_CLEAN_FILTER = GetModConfigData("visual_clean_filter") == true
HS_CFG.CFG_VIS_MASK = (HS_CFG.CFG_VIS_AF16 and 1 or 0)
    + (HS_CFG.CFG_VIS_LIGHTMAP and 2 or 0)
    + (HS_CFG.CFG_VIS_CAS and 4 or 0)
    + (HS_CFG.CFG_VIS_AO and 8 or 0)
    + (HS_CFG.CFG_VIS_ENV and 16 or 0)
    + (HS_CFG.CFG_VIS_SOFT_BLOOM and 32 or 0)
    + (HS_CFG.CFG_VIS_TONE and 64 or 0)
    + (HS_CFG.CFG_VIS_MIP_SHARP and 128 or 0)
    + (HS_CFG.CFG_VIS_DARK and 256 or 0)
    + (HS_CFG.CFG_VIS_CLEAN_FILTER and 512 or 0)
if HS_CFG.VISUAL_PRESET == 0 and HS_CFG.CFG_VIS_MASK > 0 then
    HS_CFG.VISUAL_PRESET = 3 -- User enabled individual switches in Mod Config -> honor Custom mode directly!
end

HS_CFG.SKELETAL_TWEEN = GetModConfigData("skeletal_tween")
if HS_CFG.SKELETAL_TWEEN == nil then HS_CFG.SKELETAL_TWEEN = true end
HS_CFG.LOW_LATENCY_INPUT = GetModConfigData("low_latency_input")
if HS_CFG.LOW_LATENCY_INPUT == nil then HS_CFG.LOW_LATENCY_INPUT = true end
HS_CFG.SMOOTH_CAMERA = GetModConfigData("smooth_camera")
if HS_CFG.SMOOTH_CAMERA == nil then HS_CFG.SMOOTH_CAMERA = true end
HS_CFG.WALK_DAMPING = GetModConfigData("walk_damping")
if type(HS_CFG.WALK_DAMPING) ~= "number" then HS_CFG.WALK_DAMPING = 1.0 end
HS_CFG.CAMERA_DAMPING = GetModConfigData("camera_damping")
if type(HS_CFG.CAMERA_DAMPING) ~= "number" then HS_CFG.CAMERA_DAMPING = 1.0 end
HS_CFG.PRED_LEAD_SCALE = 1.0
HS_CFG.SMOOTH_UI_240HZ = GetModConfigData("smooth_ui_240hz")
if HS_CFG.SMOOTH_UI_240HZ == nil then HS_CFG.SMOOTH_UI_240HZ = true end
HS_CFG.REDUCE_240HZ_CHURN = GetModConfigData("reduce_240hz_churn")
if HS_CFG.REDUCE_240HZ_CHURN == nil then HS_CFG.REDUCE_240HZ_CHURN = true end
HS_CFG.KEEP_SHARD_ASSETS = GetModConfigData("keep_shard_assets")
if HS_CFG.KEEP_SHARD_ASSETS == nil then HS_CFG.KEEP_SHARD_ASSETS = true end
HS_CFG.FAST_MOD_SCAN = GetModConfigData("fast_mod_scan")
if HS_CFG.FAST_MOD_SCAN == nil then HS_CFG.FAST_MOD_SCAN = true end
HS_CFG.SKIP_TOP_MODS_QUERY = GetModConfigData("skip_top_mods_query")
if HS_CFG.SKIP_TOP_MODS_QUERY == nil then HS_CFG.SKIP_TOP_MODS_QUERY = true end
HS_CFG.SKIP_MOTD_DELAY = GetModConfigData("skip_motd_delay")
if HS_CFG.SKIP_MOTD_DELAY == nil then HS_CFG.SKIP_MOTD_DELAY = true end
HS_CFG.SHOW_FPS_HUD = GetModConfigData("show_fps_hud")
if HS_CFG.SHOW_FPS_HUD == nil then HS_CFG.SHOW_FPS_HUD = true end
HS_CFG.HUD_MODE = GetModConfigData("hud_mode")
if HS_CFG.HUD_MODE ~= "detail" then HS_CFG.HUD_MODE = "simple" end
HS_CFG.SHOW_1PCT_LOW = GetModConfigData("show_1pct_low")
if HS_CFG.SHOW_1PCT_LOW == nil then HS_CFG.SHOW_1PCT_LOW = true end
HS_CFG.AUTO_60HZ_SIM = GetModConfigData("auto_60hz_sim")
if HS_CFG.AUTO_60HZ_SIM == nil then HS_CFG.AUTO_60HZ_SIM = true end
HS_CFG.LOCAL_HOST_60HZ = GetModConfigData("local_host_60hz")
if HS_CFG.LOCAL_HOST_60HZ ~= "off" and HS_CFG.LOCAL_HOST_60HZ ~= "solo" and HS_CFG.LOCAL_HOST_60HZ ~= "host" then
    HS_CFG.LOCAL_HOST_60HZ = "solo"
end
HS_CFG.clip_cursor = false
HS_CFG.hardware_tier = 1 -- 0=low, 1=balanced, 2=unleashed
HS_CFG.clarity_grade = 0 -- 0=vanilla, 1=clarity(1080p), 2=ultra_hd(1x compute), 3=blu_ray(2x virtual-4K compute)
HS_CFG.clarity_strength = 1.00 -- [0.20, 1.50] compute clarity engine intensity multiplier
HS_CFG.foliage_cache = { accum = 999.0, last_cnt = 0, args_staging = {} }
HS_CFG.FOLIAGE_CANT_TAGS = {
    "FX", "DECOR", "INLIMBO", "NOCLICK", "structure", "wall",
    "player", "character", "chest", "heavy", "locomotor",
    "monster", "animal", "bird", "insect", "epic", "boat",
}
HS_CFG.FOLIAGE_ONEOF_TAGS = {
    "plant", "tree", "flower", "bush", "sapling", "reeds", "grass", "lichen",
}
HS_CFG.canopy_cache = {
    accum = 999.0, last_cnt = 0, last_px = nil, last_pz = nil,
    args_buf = {}, cand_x = {}, cand_z = {}, cand_r = {}, cand_t = {}, cand_score = {},
}
HS_CFG.CANOPY_CANT_TAGS = {
    "FX", "DECOR", "INLIMBO", "NOCLICK", "stump", "burnt",
    "player", "character", "locomotor", "monster", "animal", "bird", "insect", "inventoryitem",
}
HS_CFG.CANOPY_ONEOF_TAGS = {
    "shelter", "canopy", "shadecanopy", "tree", "tent", "structure",
}
HS_CFG.gi_cache = {
    light_accum = 999.0, light_cnt = 0, light_args = {},
    l_x = {}, l_z = {}, l_r = {}, l_cr = {}, l_cg = {}, l_cb = {}, l_int = {}, l_score = {},
    wall_accum = 999.0, wall_cnt = 0, wall_px = nil, wall_pz = nil, wall_args = {},
    w_x = {}, w_z = {}, w_r = {}, w_d2 = {},
}
HS_CFG.GI_LIGHT_CANT_TAGS = {
    "INLIMBO", "shadowcreature", "playerghost",
}
HS_CFG.GI_WALL_CANT_TAGS = {
    "INLIMBO", "FX", "DECOR", "NOCLICK", "broken", "burnt",
}
HS_CFG.GI_WALL_ONEOF_TAGS = {
    "wall",
}

-- M2 Crash Detective: transparent zero-interference Lua error -> Mod attribution bridge
if not HS_CFG._crash_tb_hooked and type(GLOBAL.debug) == "table" and type(GLOBAL.debug.traceback) == "function" then
    HS_CFG._crash_tb_hooked = true
    local orig_tb = GLOBAL.debug.traceback
    local last_rep_t = -999
    GLOBAL.debug.traceback = function(thread_or_msg, msg_or_lvl, lvl)
        local res = orig_tb(thread_or_msg, msg_or_lvl, lvl)
        local fnRep = rawget(GLOBAL, "HyperSmooth_ReportLuaCrash")
        if type(fnRep) == "function" then
            local raw_msg = (type(thread_or_msg) == "string") and thread_or_msg or ((type(msg_or_lvl) == "string") and msg_or_lvl or "")
            local hay = (type(res) == "string" and #res > 0) and res or raw_msg
            if #hay > 0 then
                local os_mod = rawget(GLOBAL, "os")
                local now_t = (type(os_mod) == "table" and type(os_mod.clock) == "function") and os_mod.clock() or 0
                if (now_t - last_rep_t) >= 0.25 or raw_msg ~= "" then
                    last_rep_t = now_t
                    local moddir = hay:match("mods[/\\](workshop%-%d+)[/\\]") or hay:match("mods[/\\]([^/\\\r\n]+)[/\\]") or ""
                    local modname = ""
                    if #moddir > 0 then
                        local kmi = rawget(GLOBAL, "KnownModIndex")
                        if type(kmi) == "table" and type(kmi.GetModFancyName) == "function" then
                            local ok_n, fn = pcall(kmi.GetModFancyName, kmi, moddir)
                            if ok_n and type(fn) == "string" and #fn > 0 then
                                modname = fn
                            end
                        end
                    end
                    local summary = (#raw_msg > 0) and raw_msg or hay
                    if #summary > 300 then summary = summary:sub(1, 300) end
                    pcall(fnRep, moddir, modname, summary)
                end
            end
        end
        return res
    end
end

local CFG_FILENAME = "dst_smooth_highfps_cfg"
local FPS_PRESETS = { -1, 60, 120, 144, 165, 240, 360, 0 }
local current_target_fps = HS_CFG.TARGET_FPS
local current_visual_preset = HS_CFG.VISUAL_PRESET
local custom_vis_flags = {
    af16         = HS_CFG.CFG_VIS_AF16,
    full_lm      = HS_CFG.CFG_VIS_LIGHTMAP,
    cas          = HS_CFG.CFG_VIS_CAS,
    ao           = HS_CFG.CFG_VIS_AO,
    env          = HS_CFG.CFG_VIS_ENV,
    soft_bloom   = HS_CFG.CFG_VIS_SOFT_BLOOM,
    tone         = HS_CFG.CFG_VIS_TONE,
    mip_sharp    = HS_CFG.CFG_VIS_MIP_SHARP,
    dark_clarity = HS_CFG.CFG_VIS_DARK,
    clean_filter = HS_CFG.CFG_VIS_CLEAN_FILTER,
}

-- Full 80-knob parameter-driven visual studio registry (ZERO hardcoded runtime overrides!)
-- Presets 0/1/2 are purely curated starting snapshots; Preset 3 (Custom) + 3 User Save Slots hand 100% control to the player.
local TUNE_KEYS = {
    -- Sharpen / Ink Deconv / Bilateral / AURA / Texture (16)
    "sharp", "ink", "deconv_gate", "deconv_penetr",
    "anti_ring", "dark_prot", "chroma_prot", "noise_reduce",
    "range_sigma", "spatial_sigma", "noise_floor",
    "ar_thresh", "ar_l_over", "ar_d_over", "dither", "mip_bias",
    -- Multi-Level Glow Pyramid & Atmospheric FX (12)
    "bloom_str", "bloom_thresh", "bloom_knee", "bloom_chr", "bloom_prot",
    "bloom_warmth", "bloom_spread", "bloom_compress",
    "glow_tail", "light_wrap", "glow_rim", "god_rays",
    -- World AO / Env / Dark + Native 3D Surface Light + Fluid Ground Shadows v2 + Ocean Caustics (24)
    "ao_str", "env_str", "dark_str",
    "surface_light", "shade_warm", "shade_contrast", "shade_cool", "shade_dark",
    "shadow_density", "shadow_length", "shadow_soft", "shadow_fade", "shadow_sway", "shadow_smooth",
    "shadow_tint_r", "shadow_tint_g", "shadow_tint_b", "shadow_night", "shadow_hd", "shadow_skip_nightmare",
    "glint_str", "glint_density", "glint_grain", "glint_soft",
    -- Cinematic Color Grading + ASC CDL + Film Atmo (23)
    "exposure", "temp", "tint", "contrast", "lightness", "gamma",
    "sat", "vibrance", "filmic", "hl_desat", "sun_fill", "original_mix",
    "slope_r", "slope_g", "slope_b", "offset_r", "offset_g", "offset_b",
    "power_r", "power_g", "power_b", "vignette", "grain",
    -- Independent Reversible Vanilla Filters (5)
    "vanilla_cc", "snow_cap", "sanity_color", "distort_free", "sand_filter",
    -- v2.9.0 Phase 1 World Shadow Controls (appended at tail to preserve HS1 ShareCode IDs 1..80!)
    "shadow_entity_recv", "shadow_oval_keep",
    -- v2.9.5 Multi-Light Near-Field Point Shadows (appended at tail to preserve HS1 ShareCode IDs 1..82!)
    "shadow_point_lights", "shadow_point_strength",
    -- v2.9.5 M3 Planar Water Reflections + M4 Whitelist Foliage Wind-Sway & Wake (tail #85..#89!)
    "water_refl_str", "water_refl_ripple",
    "wind_sway_enabled", "wind_sway_strength", "wind_wake_strength",
    -- v2.9.5-A Fluid Skeletal Animation (A1 Crossfade + A2 PCHIP Spline) & High-DPI Detail (A3-1) (tail #90..#93!)
    "anim_spline", "anim_crossfade", "sprite_detail", "ground_detail",
    -- v2.9.5-B Pure Client-Side Combat Hit-Feel & Impact Presentation (tail #94..#99!)
    "hitfeel_enabled", "hitfeel_hitstop", "hitfeel_recoil", "hitfeel_flash", "hitfeel_campunch", "hitfeel_vfx",
    -- v2.9.5-C Native DST VFX Atmosphere & Turf Motion Particles (tail #100..#102!)
    "vfx_fire_embers", "vfx_ambient_motes", "vfx_footsteps",
    -- v2.9.5-D World-Space Volumetric Lighting: 3D Light Rays + ShadeRenderer Cloud/Canopy Shades (tail #103..#105!)
    "vol_lightrays", "vol_cloud_shade", "vol_canopy_shade",
    -- v2.9.5-E Shadow Pipeline Parity: Weather/Season, Moon Blue, Dusk Fire Gate, Low-Height Filter, Flash Lights (#106..#110!)
    "shadow_weather", "shadow_moon_blue", "shadow_dusk_point", "shadow_min_height", "shadow_flash_lights",
    -- v2.9.5-F PBR Ocean Optics + Horizontal Volumetric Fog (World-Edge Void Mist & Lit Ground Fog) (#111..#116!)
    "ocean_pbr", "ocean_sky_refl", "ocean_sun_glow", "ocean_hide_waves", "vol_edge_fog", "vol_ground_fog",
    -- v2.9.5-G All-Turf / Base Waterlogged-Style Sunbeams (#117!)
    "vol_lightrays_everywhere",
    -- v2.9.7-beta2 Reversible Enlightenment/Lunacy Filter (#118!)
    "lunacy_filter",
    -- Studio M1 Tonemap Mode (0 = Khronos PBR Neutral, 1 = Mild AgX) (#119!)
    "tonemap_mode",
    -- Studio M4 2.5D Global Illumination (0 = Off, 1 = L1 Warm Bounce, 2 = L2 2D Radiance Cascades) (#120..#121!)
    "gi_mode", "gi_strength",
}
local TUNE_BOUNDS = {
    -- Sharpen / Ink / Bilateral / AURA / Texture
    sharp          = { min = 0.00,  max = 1.60,  default = 0.60 },
    ink            = { min = 0.00,  max = 1.60,  default = 0.55 },
    deconv_gate    = { min = 0.010, max = 0.080, default = 0.025, prec = 3 },
    deconv_penetr  = { min = 0.00,  max = 1.00,  default = 0.80 },
    anti_ring      = { min = 0.00,  max = 1.00,  default = 0.92 },
    dark_prot      = { min = 0.00,  max = 1.00,  default = 0.25 },
    chroma_prot    = { min = 0.00,  max = 1.00,  default = 1.00 },
    noise_reduce   = { min = 0.00,  max = 1.00,  default = 0.65 },
    range_sigma    = { min = 0.05,  max = 1.50,  default = 0.26 },
    spatial_sigma  = { min = 0.40,  max = 3.00,  default = 1.10 },
    noise_floor    = { min = 0.002, max = 0.050, default = 0.030, prec = 3 },
    ar_thresh      = { min = 0.000, max = 0.030, default = 0.000, prec = 3 },
    ar_l_over      = { min = 0.000, max = 0.080, default = 0.001, prec = 3 },
    ar_d_over      = { min = 0.000, max = 0.080, default = 0.001, prec = 3 },
    dither         = { min = 0.00,  max = 2.00,  default = 1.00 },
    mip_bias       = { min = -1.20, max = 0.00,  default = 0.00 },
    -- Glow Pyramid & Atmospheric FX
    bloom_str      = { min = 0.00,  max = 2.50,  default = 0.30 },
    bloom_thresh   = { min = 0.00,  max = 0.95,  default = 0.72 },
    bloom_knee     = { min = 0.00,  max = 1.00,  default = 0.30 },
    bloom_chr      = { min = -0.50, max = 0.60,  default = 0.12 },
    bloom_prot     = { min = 0.00,  max = 0.92,  default = 0.92 },
    bloom_warmth   = { min = -1.00, max = 1.00,  default = 0.25 },
    bloom_spread   = { min = 0.00,  max = 1.00,  default = 0.55 },
    bloom_compress = { min = 0.00,  max = 0.80,  default = 0.35 },
    glow_tail      = { min = 0.00,  max = 1.00,  default = 0.30 },
    light_wrap     = { min = 0.00,  max = 1.00,  default = 0.00 },
    glow_rim       = { min = 0.00,  max = 1.00,  default = 0.00 },
    god_rays       = { min = 0.00,  max = 2.00,  default = 0.00 },
    -- World AO / Env / Dark / 3D Relief Surface Light / Ground Shadows / Ocean Caustics
    ao_str         = { min = 0.00,  max = 1.50,  default = 1.00 },
    env_str        = { min = 0.00,  max = 1.50,  default = 1.00 },
    dark_str       = { min = 0.00,  max = 1.50,  default = 1.00 },
    surface_light  = { min = 0.00,  max = 1.50,  default = 0.00 },
    shade_warm     = { min = 0.00,  max = 1.00,  default = 0.50 },
    shade_contrast = { min = 0.00,  max = 1.00,  default = 0.50 },
    shade_cool     = { min = 0.00,  max = 1.00,  default = 0.50 },
    shade_dark     = { min = 0.00,  max = 1.00,  default = 0.50 },
    shadow_density = { min = 0.00,  max = 1.00,  default = 0.00 },
    shadow_length  = { min = 0.50,  max = 1.80,  default = 1.00 },
    shadow_soft    = { min = 0.00,  max = 2.00,  default = 1.20 },
    shadow_fade    = { min = 0.00,  max = 1.00,  default = 0.55 },
    shadow_sway    = { min = 0.00,  max = 1.20,  default = 0.45 },
    shadow_smooth  = { min = 0.00,  max = 1.00,  default = 0.65 },
    shadow_tint_r  = { min = 0.00,  max = 1.00,  default = 0.10 },
    shadow_tint_g  = { min = 0.00,  max = 1.00,  default = 0.12 },
    shadow_tint_b  = { min = 0.00,  max = 1.00,  default = 0.28 },
    shadow_night   = { min = 0,     max = 1,     default = 1, is_bool = true },
    shadow_hd      = { min = 0,     max = 1,     default = 1, is_bool = true },
    shadow_skip_nightmare = { min = 0, max = 1,  default = 1, is_bool = true },
    shadow_entity_recv    = { min = 0.00, max = 1.00, default = 0.68 },
    shadow_oval_keep      = { min = 0.00, max = 1.00, default = 0.30 },
    shadow_point_lights   = { min = 0, max = 1,  default = 1, is_bool = true },
    shadow_point_strength = { min = 0.00, max = 1.00, default = 0.85 },
    water_refl_str        = { min = 0.00, max = 1.20, default = 0.00 },
    water_refl_ripple     = { min = 0.00, max = 1.50, default = 0.55 },
    wind_sway_enabled     = { min = 0, max = 1, default = 0, is_bool = true },
    wind_sway_strength    = { min = 0.00, max = 1.50, default = 0.50 },
    wind_wake_strength    = { min = 0.00, max = 1.50, default = 0.65 },
    -- v2.9.5-A Fluid Skeletal Animation & High-DPI Visual Detail
    anim_spline           = { min = 0.00, max = 1.00,   default = 0.75 },
    anim_crossfade        = { min = 0.00, max = 100.00, default = 55.00 },
    walk_damping          = { min = 0.00, max = 1.80,   default = 1.00 },
    camera_damping        = { min = 0.00, max = 1.80,   default = 1.00 },
    sprite_detail         = { min = 0.00, max = 1.50,   default = 0.00 },
    ground_detail         = { min = 0.00, max = 1.50,   default = 0.00 },
    -- v2.9.5-B Pure Client-Side Combat Hit-Feel & Impact Presentation (slot hitfeel_campunch = Attacker Lunge, 0 camera shake!)
    hitfeel_enabled       = { min = 0,    max = 1,      default = 0,    is_bool = true },
    hitfeel_hitstop       = { min = 0.00, max = 1.50,   default = 1.00 },
    hitfeel_recoil        = { min = 0.00, max = 1.50,   default = 1.00 },
    hitfeel_flash         = { min = 0.00, max = 1.50,   default = 1.00 },
    hitfeel_campunch      = { min = 0.00, max = 1.50,   default = 0.85 },
    hitfeel_vfx           = { min = 0.00, max = 1.50,   default = 1.00 },
    -- v2.9.5-C Native DST VFX Atmosphere & Turf Motion Particles
    vfx_fire_embers       = { min = 0.00, max = 1.50,   default = 0.00 },
    vfx_ambient_motes     = { min = 0.00, max = 1.50,   default = 0.00 },
    vfx_footsteps         = { min = 0.00, max = 1.50,   default = 0.00 },
    -- v2.9.5-D World-Space Volumetric Lighting (Phase 1: 3D Light Rays + Cloud/Canopy Shades)
    vol_lightrays         = { min = 0.00, max = 1.50,   default = 0.00 },
    vol_cloud_shade       = { min = 0.00, max = 1.50,   default = 0.00 },
    vol_canopy_shade      = { min = 0.00, max = 1.50,   default = 0.00 },
    -- v2.9.5-E Shadow Pipeline Parity (Weather/Season Fade, Full-Moon Blue Tint, Dusk Fire Gate, Low-Height Filter, Flash Shadows)
    shadow_weather        = { min = 0.00, max = 1.50,   default = 0.00 },
    shadow_moon_blue      = { min = 0.00, max = 1.00,   default = 0.00 },
    shadow_dusk_point     = { min = 0.00, max = 1.50,   default = 1.00 },
    shadow_min_height     = { min = 0.00, max = 1.50,   default = 0.00 },
    shadow_flash_lights   = { min = 0,    max = 1,      default = 0,    is_bool = true },
    -- v2.9.5-F PBR Ocean Optics + Horizontal Volumetric Fog (World-Edge Mist & Lightmap-Lit Ground Fog)
    ocean_pbr             = { min = 0.00, max = 1.50,   default = 0.00 },
    ocean_sky_refl        = { min = 0.00, max = 1.50,   default = 0.00 },
    ocean_sun_glow        = { min = 0.00, max = 1.50,   default = 0.00 },
    ocean_hide_waves      = { min = 0,    max = 1,      default = 0,    is_bool = true },
    vol_edge_fog          = { min = 0.00, max = 1.50,   default = 0.00 },
    vol_ground_fog        = { min = 0.00, max = 1.50,   default = 0.00 },
    vol_lightrays_everywhere = { min = 0, max = 1,      default = 0,    is_bool = true },
    glint_str      = { min = 0.00,  max = 1.50,  default = 0.00 },
    glint_density  = { min = 0.50,  max = 0.99,  default = 0.92 },
    glint_grain    = { min = 0.40,  max = 2.20,  default = 0.85 },
    glint_soft     = { min = 0.00,  max = 1.00,  default = 0.85 },
    -- Cinematic Color Grading + ASC CDL + Film Atmo
    exposure       = { min = -0.80, max = 0.80,  default = 0.00 },
    temp           = { min = -1.00, max = 1.00,  default = 0.00 },
    tint           = { min = -1.00, max = 1.00,  default = 0.00 },
    contrast       = { min = -0.40, max = 0.60,  default = 0.00 },
    lightness      = { min = -0.30, max = 0.30,  default = 0.00 },
    gamma          = { min = 0.60,  max = 1.60,  default = 1.00 },
    sat            = { min = 0.30,  max = 1.80,  default = 1.00 },
    vibrance       = { min = -0.60, max = 0.80,  default = 0.00 },
    filmic         = { min = 0.00,  max = 1.00,  default = 0.00 },
    hl_desat       = { min = 0.00,  max = 1.00,  default = 0.00 },
    sun_fill       = { min = 0.00,  max = 1.00,  default = 0.00 },
    tonemap_mode   = { min = 0,     max = 1,     default = 0, is_bool = true },
    gi_mode        = { min = 0,     max = 2,     default = 0, is_int = true },
    gi_strength    = { min = 0.00,  max = 1.50,  default = 0.75 },
    original_mix   = { min = 0.00,  max = 1.00,  default = 0.00 },
    slope_r        = { min = 0.50,  max = 1.60,  default = 1.00 },
    slope_g        = { min = 0.50,  max = 1.60,  default = 1.00 },
    slope_b        = { min = 0.50,  max = 1.60,  default = 1.00 },
    offset_r       = { min = -0.25, max = 0.25,  default = 0.00 },
    offset_g       = { min = -0.25, max = 0.25,  default = 0.00 },
    offset_b       = { min = -0.25, max = 0.25,  default = 0.00 },
    power_r        = { min = 0.50,  max = 1.60,  default = 1.00 },
    power_g        = { min = 0.50,  max = 1.60,  default = 1.00 },
    power_b        = { min = 0.50,  max = 1.60,  default = 1.00 },
    vignette       = { min = 0.00,  max = 0.50,  default = 0.00 },
    grain          = { min = 0.00,  max = 0.60,  default = 0.00 },
    -- Reversible Vanilla Filters
    vanilla_cc     = { min = 0.00,  max = 1.00,  default = 1.00 },
    snow_cap       = { min = 0.00,  max = 1.00,  default = 1.00 },
    sanity_color   = { min = 0,     max = 1,     default = 0, is_bool = true },
    distort_free   = { min = 0,     max = 1,     default = 0, is_bool = true },
    lunacy_filter  = { min = 0,     max = 1,     default = 0, is_bool = true },
    sand_filter    = { min = 0,     max = 1,     default = 0, is_bool = true },
}
local vis_tune = {}
for i = 1, #TUNE_KEYS do
    local k = TUNE_KEYS[i]
    vis_tune[k] = TUNE_BOUNDS[k].default
end
if HS_CFG.CFG_VIS_CLEAN_FILTER then
    vis_tune.sanity_color  = 1
    vis_tune.distort_free  = 1
    vis_tune.lunacy_filter = 1
    vis_tune.snow_cap      = 0.65
    vis_tune.sand_filter   = 1
end

local function MakePresetTune(overrides)
    local t = {}
    for i = 1, #TUNE_KEYS do
        local k = TUNE_KEYS[i]
        t[k] = TUNE_BOUNDS[k].default
    end
    if type(overrides) == "table" then
        for k, v in pairs(overrides) do
            t[k] = v
        end
    end
    return t
end

local PRESET_TUNE = {
    -- Preset 0: 100% Vanilla Pure (zero shaders, zero shadows, zero GI, zero caustics, zero filters)
    [0] = MakePresetTune({
        sharp = 0.00, ink = 0.00, dither = 0.00, mip_bias = 0.00,
        ao_str = 0.00, env_str = 0.00, dark_str = 0.00,
        surface_light = 0.00, shadow_density = 0.00, shadow_point_lights = 0, glint_str = 0.00,
        water_refl_str = 0.00, wind_sway_enabled = 0, wind_sway_strength = 0.00, wind_wake_strength = 0.00,
        anim_spline = 0.75, anim_crossfade = 55.00, sprite_detail = 0.00, ground_detail = 0.00,
        hitfeel_enabled = 0, hitfeel_hitstop = 1.00, hitfeel_recoil = 1.00, hitfeel_flash = 1.00, hitfeel_campunch = 0.85, hitfeel_vfx = 1.00,
        vfx_fire_embers = 0.00, vfx_ambient_motes = 0.00, vfx_footsteps = 0.00,
        vol_lightrays = 0.00, vol_cloud_shade = 0.00, vol_canopy_shade = 0.00,
        shadow_weather = 0.00, shadow_moon_blue = 0.00, shadow_night = 0, shadow_dusk_point = 1.00, shadow_min_height = 0.00, shadow_flash_lights = 0,
        ocean_pbr = 0.00, ocean_sky_refl = 0.00, ocean_sun_glow = 0.00, ocean_hide_waves = 0, vol_edge_fog = 0.00, vol_ground_fog = 0.00, vol_lightrays_everywhere = 0,
        exposure = 0.00, temp = 0.00, tint = 0.00, contrast = 0.00, lightness = 0.00, gamma = 1.00,
        sat = 1.00, vibrance = 0.00, filmic = 0.00, hl_desat = 0.00, sun_fill = 0.00, tonemap_mode = 0, gi_mode = 0, gi_strength = 0.00, original_mix = 0.00,
        vignette = 0.00, grain = 0.00,
        vanilla_cc = 1.00, snow_cap = 1.00, sanity_color = 0, distort_free = 0, lunacy_filter = 0, sand_filter = 0,
    }),
    -- Preset 1: Eye-Care HD (clean native 2K anti-ringing CAS + 1.0x LM + physical linear bloom + Khronos PBR Neutral + GI Off)
    [1] = MakePresetTune({
        sharp = 0.55, ink = 0.35, anti_ring = 0.92, dither = 1.00, mip_bias = 0.00, noise_floor = 0.030,
        bloom_str = 0.25, bloom_thresh = 0.72, bloom_knee = 0.28, bloom_chr = 0.06, bloom_prot = 0.92,
        bloom_warmth = 0.10, bloom_spread = 0.38, bloom_compress = 0.35, glow_tail = 0.12,
        ao_str = 1.00, env_str = 0.00, dark_str = 0.00,
        surface_light = 0.00, shadow_density = 0.00, shadow_point_lights = 0, glint_str = 0.00,
        water_refl_str = 0.00, wind_sway_enabled = 0,
        anim_spline = 0.75, anim_crossfade = 55.00, sprite_detail = 0.30, ground_detail = 0.25,
        hitfeel_enabled = 1, hitfeel_hitstop = 0.85, hitfeel_recoil = 0.90, hitfeel_flash = 0.85, hitfeel_campunch = 0.75, hitfeel_vfx = 0.85,
        vfx_fire_embers = 0.85, vfx_ambient_motes = 0.70, vfx_footsteps = 0.80,
        vol_lightrays = 0.00, vol_cloud_shade = 0.45, vol_canopy_shade = 0.45,
        exposure = 0.00, temp = 0.00, tint = 0.00, contrast = 0.00, lightness = 0.00, gamma = 1.00,
        sat = 1.00, vibrance = 0.00, filmic = 0.40, hl_desat = 0.00, sun_fill = 0.00, tonemap_mode = 0, gi_mode = 0, gi_strength = 0.00, original_mix = 0.00,
        vignette = 0.00, grain = 0.00,
        vanilla_cc = 1.00, snow_cap = 1.00, sanity_color = 0, distort_free = 0, lunacy_filter = 0, sand_filter = 0,
    }),
    -- Preset 2: Official Hand-Painted Remaster Pro (Luminous Mild-AgX + Zero-Halo Charcoal Ink + Crisp 2K Strokes + Airy Sky Shadows + L1 GI)
    [2] = MakePresetTune({
        sharp = 0.62, ink = 0.55, anti_ring = 0.92, dither = 1.00, mip_bias = -0.22, noise_floor = 0.030,
        bloom_str = 0.28, bloom_thresh = 0.72, bloom_knee = 0.30, bloom_chr = 0.08, bloom_prot = 0.92,
        bloom_warmth = 0.16, bloom_spread = 0.42, bloom_compress = 0.32, glow_tail = 0.18, god_rays = 0.16,
        ao_str = 0.85, env_str = 1.00, dark_str = 0.00,
        surface_light = 0.76, shade_warm = 0.62, shade_contrast = 0.48, shade_cool = 0.60, shade_dark = 0.28,
        shadow_density = 0.52, shadow_length = 1.05, shadow_soft = 1.18, shadow_fade = 0.40, shadow_sway = 0.50, shadow_smooth = 0.65,
        shadow_tint_r = 0.14, shadow_tint_g = 0.20, shadow_tint_b = 0.42, shadow_night = 1, shadow_hd = 1, shadow_skip_nightmare = 1,
        shadow_point_lights = 1, shadow_point_strength = 0.85, shadow_oval_keep = 0.38,
        shadow_weather = 0.75, shadow_moon_blue = 0.50, shadow_dusk_point = 1.00, shadow_min_height = 0.00, shadow_flash_lights = 1,
        water_refl_str = 0.78, water_refl_ripple = 0.55,
        wind_sway_enabled = 1, wind_sway_strength = 0.52, wind_wake_strength = 0.68,
        anim_spline = 0.80, anim_crossfade = 55.00, sprite_detail = 0.46, ground_detail = 0.40,
        hitfeel_enabled = 1, hitfeel_hitstop = 1.00, hitfeel_recoil = 1.00, hitfeel_flash = 1.00, hitfeel_campunch = 0.95, hitfeel_vfx = 1.05,
        vfx_fire_embers = 0.95, vfx_ambient_motes = 0.75, vfx_footsteps = 0.95,
        vol_lightrays = 0.80, vol_cloud_shade = 0.45, vol_canopy_shade = 0.68,
        ocean_pbr = 0.75, ocean_sky_refl = 0.52, ocean_sun_glow = 0.16, ocean_hide_waves = 0, vol_edge_fog = 0.55, vol_ground_fog = 0.25,
        glint_str = 0.45, glint_density = 0.92, glint_grain = 0.85, glint_soft = 0.88,
        exposure = 0.08, temp = 0.02, tint = 0.00, contrast = 0.01, lightness = 0.005, gamma = 1.05,
        sat = 1.02, vibrance = 0.12, filmic = 0.32, hl_desat = 0.14, sun_fill = 0.00, tonemap_mode = 1, gi_mode = 1, gi_strength = 0.72, original_mix = 0.00,
        slope_r = 1.01, slope_g = 1.02, slope_b = 1.03,
        offset_r = 0.002, offset_g = 0.004, offset_b = 0.006,
        power_r = 0.98, power_g = 0.98, power_b = 0.97,
        vignette = 0.00, grain = 0.00,
        vanilla_cc = 0.80, snow_cap = 0.95, sanity_color = 0, distort_free = 0, lunacy_filter = 0, sand_filter = 0,
    }),
}

-- 3 Player Self-Save Custom Preset Slots (persisted independently as hypersmooth_slot_1..3.cfg)
local custom_slots = { [1] = nil, [2] = nil, [3] = nil }

local function ClampTuneValue(key, v)
    local b = TUNE_BOUNDS[key]
    if not b then return 0 end
    if b.is_bool then
        if v == true or (type(v) == "number" and v > 0.5) then return 1 end
        return 0
    end
    if b.is_int then
        if type(v) ~= "number" then return b.default end
        v = math.floor(v + 0.5)
        if v < b.min then v = b.min elseif v > b.max then v = b.max end
        return v
    end
    if type(v) ~= "number" then return b.default end
    if v < b.min then v = b.min end
    if v > b.max then v = b.max end
    if b.prec == 3 then
        return math.floor(v * 1000 + 0.5) * 0.001
    end
    return math.floor(v * 100 + 0.5) * 0.01
end

local function GetActiveVisTune()
    local t = (current_visual_preset == 3) and vis_tune or (PRESET_TUNE[current_visual_preset] or PRESET_TUNE[0])
    t.walk_damping = (type(HS_CFG.WALK_DAMPING) == "number") and HS_CFG.WALK_DAMPING or 1.0
    t.camera_damping = (type(HS_CFG.CAMERA_DAMPING) == "number") and HS_CFG.CAMERA_DAMPING or 1.0
    return t
end
local current_skeletal_tween = HS_CFG.SKELETAL_TWEEN and true or false
local current_low_latency = HS_CFG.LOW_LATENCY_INPUT and true or false
local current_show_fps_hud = HS_CFG.SHOW_FPS_HUD and true or false
local current_hud_mode = HS_CFG.HUD_MODE
local fps_hud_text = nil
local hud_dirty_now = false
local visual_bench_timer = 0
local visual_bench_pinned = false

local function EncodeHudMode(m)
    return (m == "detail") and 1 or 0
end
local function DecodeHudMode(v)
    return (v == 1) and "detail" or "simple"
end

local function IsRenderBackendOpenGL(val)
    return val == true or val == "opengl"
end

local latency_stats = {
    wasd_instant_rpcs = 0,
    walk_cancels      = 0,
    flick_refreshes   = 0,
    flick_rescues     = 0,
    mod_click_rescues = 0,
    cam240_frames     = 0,
    craft_rebuilds    = 0,
    craft_has_saved   = 0,
    craft_ui_deferred = 0,
    craft_eval_cache_hits = 0,
    craft_eval_cache_misses = 0,
    craft_widget_refreshes = 0,
    craft_anim_diag = 0,
    craft_curl_blocked = 0,
    craft_curl_allowed = 0,
    followtext_240    = 0,
    host_fastdumps    = 0,
    map_skip          = 0,
    placer_skip       = 0,
    deploy_skip       = 0,
}
local last_hud_avg_fps  = 0
local last_hud_low1_fps = 0

local visual_shaders_ready = false
local user_bloom_enabled = false
local orig_SetBloomEnabled = nil
local hd2d_smooth_wetness = 0.0

-- Reversible vanilla filter hook state (ColourCube strength via identity LUT swap, Sanity/Distortion, Snow Cap)
local HS_VF = {}
HS_VF.vanilla_filter_hooked = false
HS_VF.orig_SetColourCubeData = nil
HS_VF.orig_SetColourCubeLerp = nil
HS_VF.orig_SetDistortionFactor = nil
HS_VF.orig_SetOverlayBlend = nil
HS_VF.orig_SetLunacyEnabled = nil
HS_VF.orig_SetLunacyIntensity = nil
HS_VF.orig_MapSetOverlayLerp = nil
HS_VF.vf_cc_src0 = nil
HS_VF.vf_cc_dst0 = nil
HS_VF.vf_cc0_is_special = false
HS_VF.vf_cc_lerp0 = nil
HS_VF.vf_cc_lerp1 = nil
HS_VF.vf_cc_lerp2 = nil
HS_VF.vf_distort_last = nil
HS_VF.vf_overlay_blend_last = nil
HS_VF.vf_lunacy_enabled_last = nil
HS_VF.vf_lunacy_intensity_last = nil
HS_VF.vf_snow_map = nil
HS_VF.vf_snow_last = nil
HS_VF.vf_sandover_widgets = (type(setmetatable) == "function") and setmetatable({}, { __mode = "k" }) or {}
HS_VF.vf_moonstormover_widgets = (type(setmetatable) == "function") and setmetatable({}, { __mode = "k" }) or {}
HS_VF.vf_miasmaover_widgets = (type(setmetatable) == "function") and setmetatable({}, { __mode = "k" }) or {}
HS_VF.IDENTITY_CC_TEX = "images/colour_cubes/identity_colourcube.tex"

local function IsSpecialVisionCc(tex)
    if type(tex) ~= "string" then return false end
    local lo = string.lower(tex)
    return string.find(lo, "mole_vision", 1, true) ~= nil
        or string.find(lo, "nightvision", 1, true) ~= nil
        or string.find(lo, "beaver_vision", 1, true) ~= nil
        or string.find(lo, "ghost_cc", 1, true) ~= nil
        or string.find(lo, "blackout_cc", 1, true) ~= nil
        or string.find(lo, "ruins_", 1, true) ~= nil
end

-- Detect standalone DST-BCAS-Studio OR any external Lua mod hooking PostProcessor ColourCube
-- so HyperSmooth yields post-process/ColourCube adjustments cleanly without fighting filters.
local function IsExternalLuaCcHookFn(fn)
    if type(fn) ~= "function" then return false end
    local dbg = rawget(GLOBAL, "debug")
    if type(dbg) ~= "table" or type(dbg.getinfo) ~= "function" then return false end
    local ok, info = pcall(dbg.getinfo, fn, "S")
    if not ok or type(info) ~= "table" then return false end
    if info.what == "C" then return false end
    local src = info.source or ""
    if src:find("scripts/", 1, true) and not src:find("mods/", 1, true) then
        return false
    end
    return true
end

local function IsExternalBcasActive()
    if HS_VF and HS_VF.external_cc_mod_detected then return true end
    if rawget(GLOBAL, "BCAS_State") ~= nil then return true end
    local ppe = rawget(GLOBAL, "PostProcessorEffects")
    if type(ppe) == "table" and (ppe.BCAS_Merged ~= nil or ppe.BCAS_Studio ~= nil or ppe.BCAS_Cinema ~= nil) then
        return true
    end
    local pp = rawget(GLOBAL, "PostProcessor")
    if pp and type(getmetatable) == "function" then
        local mt = getmetatable(pp)
        local idx = mt and mt.__index
        if type(idx) == "table" then
            if (not idx._hs_ccdata_hooked) and IsExternalLuaCcHookFn(idx.SetColourCubeData) then
                if HS_VF then HS_VF.external_cc_mod_detected = true end
                return true
            end
            if (not idx._hs_cclerp_hooked) and IsExternalLuaCcHookFn(idx.SetColourCubeLerp) then
                if HS_VF then HS_VF.external_cc_mod_detected = true end
                return true
            end
        end
    end
    return false
end

-- Player-First Presets (0 = 100% Vanilla Pure default; 1 = Eye-Care HD; 2 = Cinematic Storybook; 3 = Custom)
-- Note: dark_clarity & clean_filter stay false in ALL presets unless explicitly opted in by the player!
local VISUAL_PRESET_FLAGS = {
    [0] = { af16 = false, full_lm = false, cas = false, ao = false, env = false, soft_bloom = false, tone = false, mip_sharp = false, dark_clarity = false, clean_filter = false },
    [1] = { af16 = true,  full_lm = true,  cas = true,  ao = true,  env = false, soft_bloom = true,  tone = true,  mip_sharp = true,  dark_clarity = false, clean_filter = false },
    [2] = { af16 = true,  full_lm = true,  cas = true,  ao = true,  env = true,  soft_bloom = true,  tone = true,  mip_sharp = true,  dark_clarity = false, clean_filter = false },
}

local function GetActiveVisualFlags()
    if current_visual_preset == 3 then
        return custom_vis_flags
    end
    return VISUAL_PRESET_FLAGS[current_visual_preset] or VISUAL_PRESET_FLAGS[0]
end

local function EncodeCustomVisMask(fl)
    return (fl.af16 and 1 or 0)
        + (fl.full_lm and 2 or 0)
        + (fl.cas and 4 or 0)
        + (fl.ao and 8 or 0)
        + (fl.env and 16 or 0)
        + (fl.soft_bloom and 32 or 0)
        + (fl.tone and 64 or 0)
        + (fl.mip_sharp and 128 or 0)
        + (fl.dark_clarity and 256 or 0)
        + (fl.clean_filter and 512 or 0)
end

local function DecodeCustomVisMask(m)
    if type(m) ~= "number" then return end
    local function has_bit(val, b)
        return math.floor(val / b) % 2 == 1
    end
    custom_vis_flags.af16         = has_bit(m, 1)
    custom_vis_flags.full_lm      = has_bit(m, 2)
    custom_vis_flags.cas          = has_bit(m, 4)
    custom_vis_flags.ao           = has_bit(m, 8)
    custom_vis_flags.env          = has_bit(m, 16)
    custom_vis_flags.soft_bloom   = has_bit(m, 32)
    custom_vis_flags.tone         = has_bit(m, 64)
    custom_vis_flags.mip_sharp    = has_bit(m, 128)
    custom_vis_flags.dark_clarity = has_bit(m, 256)
    custom_vis_flags.clean_filter = has_bit(m, 512)
end

function HS_VF.GetEffectiveVanillaCc()
    if IsExternalBcasActive() or current_visual_preset == 0 then return 1.0 end
    local tn = GetActiveVisTune()
    return ClampTuneValue("vanilla_cc", tn.vanilla_cc)
end

function HS_VF.GetEffectiveSnowCap()
    if IsExternalBcasActive() or current_visual_preset == 0 then return 1.0 end
    local tn = GetActiveVisTune()
    return ClampTuneValue("snow_cap", tn.snow_cap)
end

function HS_VF.IsSanityColorClean()
    if IsExternalBcasActive() or current_visual_preset == 0 then return false end
    local tn = GetActiveVisTune()
    return (tn.sanity_color or 0) > 0.5
end

function HS_VF.IsDistortFreeActive()
    if IsExternalBcasActive() or current_visual_preset == 0 then return false end
    local tn = GetActiveVisTune()
    return (tn.distort_free or 0) > 0.5
end

function HS_VF.IsLunacyFilterActive()
    if IsExternalBcasActive() or current_visual_preset == 0 then return false end
    local tn = GetActiveVisTune()
    return (tn.lunacy_filter or 0) > 0.5
end

function HS_VF.IsSandFilterActive()
    if IsExternalBcasActive() or current_visual_preset == 0 then return false end
    local tn = GetActiveVisTune()
    return (tn.sand_filter or 0) > 0.5
end

function HS_VF.HookWorldSnowMap(world_inst)
    local mp = world_inst and world_inst.Map
    if not mp then return end
    HS_VF.vf_snow_map = mp
    local mt = getmetatable(mp)
    local idx = mt and mt.__index
    if type(idx) == "table" and type(idx.SetOverlayLerp) == "function" and not idx._hs_snow_hooked then
        idx._hs_snow_hooked = true
        HS_VF.orig_MapSetOverlayLerp = idx.SetOverlayLerp
        idx.SetOverlayLerp = function(self, level, ...)
            HS_VF.vf_snow_map = self
            HS_VF.vf_snow_last = level
            local cap = HS_VF.GetEffectiveSnowCap()
            if type(level) == "number" and cap < 0.999 and level > cap then
                level = cap
            end
            return HS_VF.orig_MapSetOverlayLerp(self, level, ...)
        end
    end
end

function HS_VF.InstallVanillaFilterHooks()
    if IsExternalBcasActive() then return false end
    if HS_VF.vanilla_filter_hooked then return true end
    local pp = rawget(GLOBAL, "PostProcessor")
    if not pp or type(getmetatable) ~= "function" then return false end
    local mt = getmetatable(pp)
    local idx = mt and mt.__index
    if type(idx) ~= "table" then return false end

    if type(idx.SetColourCubeData) == "function" and not idx._hs_ccdata_hooked then
        idx._hs_ccdata_hooked = true
        HS_VF.orig_SetColourCubeData = idx.SetColourCubeData
        idx.SetColourCubeData = function(self, index, src, dest, ...)
            if index == 0 then
                HS_VF.vf_cc_src0 = src
                HS_VF.vf_cc_dst0 = dest
                HS_VF.vf_cc0_is_special = IsSpecialVisionCc(src) or IsSpecialVisionCc(dest)
                if (not HS_VF.vf_cc0_is_special) and HS_VF.GetEffectiveVanillaCc() < 0.999 then
                    -- Swap src to identity LUT so scaling lerp blends Neutral <-> Current LUT
                    -- instead of resurrecting last season's stale LUT! (BCAS-Studio MIT insight)
                    src = HS_VF.IDENTITY_CC_TEX
                end
            end
            return HS_VF.orig_SetColourCubeData(self, index, src, dest, ...)
        end
    end

    if type(idx.SetColourCubeLerp) == "function" and not idx._hs_cclerp_hooked then
        idx._hs_cclerp_hooked = true
        HS_VF.orig_SetColourCubeLerp = idx.SetColourCubeLerp
        idx.SetColourCubeLerp = function(self, index, lerp, ...)
            if index == 0 then
                HS_VF.vf_cc_lerp0 = lerp
                local vcc = HS_VF.GetEffectiveVanillaCc()
                if (not HS_VF.vf_cc0_is_special) and vcc < 0.999 and type(lerp) == "number" then
                    local uv = rawget(GLOBAL, "UniformVariables")
                    if uv and uv.CC_LERP_PARAMS and type(self.SetUniformVariable) == "function" then
                        -- Scale ONLY CC0 (ambient/season) while preserving CC1 (insanity) & CC2 (lunacy/Enlightened Crown)
                        return self:SetUniformVariable(uv.CC_LERP_PARAMS, lerp * vcc, lerp, lerp)
                    end
                    lerp = lerp * vcc
                end
            elseif index == 1 then
                HS_VF.vf_cc_lerp1 = lerp
                if HS_VF.IsSanityColorClean() then
                    lerp = 0
                end
            elseif index == 2 then
                HS_VF.vf_cc_lerp2 = lerp
                if HS_VF.IsLunacyFilterActive() then
                    lerp = 0
                end
            end
            return HS_VF.orig_SetColourCubeLerp(self, index, lerp, ...)
        end
    end

    if type(idx.SetDistortionFactor) == "function" and not idx._hs_distort_hooked then
        idx._hs_distort_hooked = true
        HS_VF.orig_SetDistortionFactor = idx.SetDistortionFactor
        idx.SetDistortionFactor = function(self, factor, ...)
            HS_VF.vf_distort_last = factor
            if HS_VF.IsDistortFreeActive() then
                factor = 1.0
            end
            return HS_VF.orig_SetDistortionFactor(self, factor, ...)
        end
    end

    if type(idx.SetOverlayBlend) == "function" and not idx._hs_overlayblend_hooked then
        idx._hs_overlayblend_hooked = true
        HS_VF.orig_SetOverlayBlend = idx.SetOverlayBlend
        idx.SetOverlayBlend = function(self, blend, ...)
            HS_VF.vf_overlay_blend_last = blend
            if HS_VF.IsLunacyFilterActive() then
                blend = 0
            end
            return HS_VF.orig_SetOverlayBlend(self, blend, ...)
        end
    end

    if type(idx.SetLunacyEnabled) == "function" and not idx._hs_lunacyen_hooked then
        idx._hs_lunacyen_hooked = true
        HS_VF.orig_SetLunacyEnabled = idx.SetLunacyEnabled
        idx.SetLunacyEnabled = function(self, enabled, ...)
            HS_VF.vf_lunacy_enabled_last = enabled
            if HS_VF.IsLunacyFilterActive() then
                enabled = false
            end
            return HS_VF.orig_SetLunacyEnabled(self, enabled, ...)
        end
    end

    if type(idx.SetLunacyIntensity) == "function" and not idx._hs_lunacyint_hooked then
        idx._hs_lunacyint_hooked = true
        HS_VF.orig_SetLunacyIntensity = idx.SetLunacyIntensity
        idx.SetLunacyIntensity = function(self, intensity, ...)
            HS_VF.vf_lunacy_intensity_last = intensity
            if HS_VF.IsLunacyFilterActive() then
                intensity = 0
            end
            return HS_VF.orig_SetLunacyIntensity(self, intensity, ...)
        end
    end

    local tw = rawget(GLOBAL, "TheWorld")
    if tw then HS_VF.HookWorldSnowMap(tw) end
    HS_VF.vanilla_filter_hooked = true
    return true
end

function HS_VF.ApplyVanillaFilters()
    if IsExternalBcasActive() then return end
    local pp = rawget(GLOBAL, "PostProcessor")
    if pp and HS_VF.vanilla_filter_hooked then
        if HS_VF.orig_SetColourCubeData and HS_VF.vf_cc_src0 ~= nil and HS_VF.vf_cc_dst0 ~= nil then
            local src0 = ((not HS_VF.vf_cc0_is_special) and HS_VF.GetEffectiveVanillaCc() < 0.999) and HS_VF.IDENTITY_CC_TEX or HS_VF.vf_cc_src0
            pcall(HS_VF.orig_SetColourCubeData, pp, 0, src0, HS_VF.vf_cc_dst0)
        end
        if HS_VF.orig_SetColourCubeLerp then
            if HS_VF.vf_cc_lerp0 ~= nil then
                local vcc = HS_VF.GetEffectiveVanillaCc()
                local l0 = HS_VF.vf_cc_lerp0
                if (not HS_VF.vf_cc0_is_special) and vcc < 0.999 and type(l0) == "number" then
                    local uv = rawget(GLOBAL, "UniformVariables")
                    if uv and uv.CC_LERP_PARAMS and type(pp.SetUniformVariable) == "function" then
                        pcall(pp.SetUniformVariable, pp, uv.CC_LERP_PARAMS, l0 * vcc, l0, l0)
                    else
                        pcall(HS_VF.orig_SetColourCubeLerp, pp, 0, l0 * vcc)
                    end
                else
                    pcall(HS_VF.orig_SetColourCubeLerp, pp, 0, l0)
                end
            end
            if HS_VF.vf_cc_lerp1 ~= nil then
                pcall(HS_VF.orig_SetColourCubeLerp, pp, 1, HS_VF.IsSanityColorClean() and 0 or HS_VF.vf_cc_lerp1)
            end
            if HS_VF.vf_cc_lerp2 ~= nil then
                pcall(HS_VF.orig_SetColourCubeLerp, pp, 2, HS_VF.IsLunacyFilterActive() and 0 or HS_VF.vf_cc_lerp2)
            end
        end
        if HS_VF.orig_SetDistortionFactor and HS_VF.vf_distort_last ~= nil then
            pcall(HS_VF.orig_SetDistortionFactor, pp, HS_VF.IsDistortFreeActive() and 1.0 or HS_VF.vf_distort_last)
        end
        local hide_lunacy = HS_VF.IsLunacyFilterActive()
        if HS_VF.orig_SetOverlayBlend and HS_VF.vf_overlay_blend_last ~= nil then
            pcall(HS_VF.orig_SetOverlayBlend, pp, hide_lunacy and 0 or HS_VF.vf_overlay_blend_last)
        end
        if HS_VF.orig_SetLunacyEnabled and HS_VF.vf_lunacy_enabled_last ~= nil then
            pcall(HS_VF.orig_SetLunacyEnabled, pp, hide_lunacy and false or HS_VF.vf_lunacy_enabled_last)
        end
        if HS_VF.orig_SetLunacyIntensity and HS_VF.vf_lunacy_intensity_last ~= nil then
            pcall(HS_VF.orig_SetLunacyIntensity, pp, hide_lunacy and 0 or HS_VF.vf_lunacy_intensity_last)
        end
    end
    local tw = rawget(GLOBAL, "TheWorld")
    if tw and tw.Map and HS_VF.vf_snow_map ~= tw.Map then
        HS_VF.HookWorldSnowMap(tw)
    end
    if HS_VF.orig_MapSetOverlayLerp and HS_VF.vf_snow_map ~= nil and HS_VF.vf_snow_last ~= nil then
        local cap = HS_VF.GetEffectiveSnowCap()
        local lvl = (type(HS_VF.vf_snow_last) == "number" and cap < 0.999 and HS_VF.vf_snow_last > cap) and cap or HS_VF.vf_snow_last
        pcall(HS_VF.orig_MapSetOverlayLerp, HS_VF.vf_snow_map, lvl)
    end
    local hide_sand = HS_VF.IsSandFilterActive()
    local function ApplyStormOverlayHide(tbl, child_key)
        for w in pairs(tbl) do
            if w and w.inst and w.inst.entity then
                local ch = child_key and w[child_key] or nil
                if hide_sand then
                    if w.shown then pcall(w.inst.entity.Hide, w.inst.entity, false) end
                    if ch and ch.shown and ch.inst and ch.inst.entity then
                        pcall(ch.inst.entity.Hide, ch.inst.entity, false)
                    end
                else
                    if w.shown then pcall(w.inst.entity.Show, w.inst.entity, false) end
                    if ch and ch.shown and ch.inst and ch.inst.entity then
                        pcall(ch.inst.entity.Show, ch.inst.entity, false)
                    end
                end
            end
        end
    end
    ApplyStormOverlayHide(HS_VF.vf_sandover_widgets, "dust")
    ApplyStormOverlayHide(HS_VF.vf_moonstormover_widgets, "dust")
    ApplyStormOverlayHide(HS_VF.vf_miasmaover_widgets, "clouds")
end

-- Fluid Shadow & Lighting Engine v2:
-- Continuous WallUpdate dt-driven Sun/Dusk/Moon arc + Multi-Light Energy-Weighted Night Solver
-- + Frame-Rate-Independent Exponential Damping + Shadow-Creature Ethereal Exclusion (preloaded anim_bloom_ghost.ksh)
local studio_grain_clock = 0.0
local studio_wind_clock = 0.0
local studio_engine_bloom_rt = nil
local studio_bloom_sampler_scale = 0.25
local shadow_excluded_ents = (type(setmetatable) == "function") and setmetatable({}, { __mode = "k" }) or {}
local shadow_exclusion_last_state = nil

local studio_clock_interp = {
    phase = nil,
    last_raw = nil,
    smooth_prog = 0.5,
    rate = 1.0 / 240.0,
    since_tick = 0.0,
}
local studio_nl_cache = {
    accum = 999.0,
    ents = nil,
    wx = 0.707, wz = 0.707,
    presence = 0.0,
    stretch = 1.75,
    flash_slots = {},
    flash_enabled = false,
    point_send_slots = { {}, {}, {} },
    point_send_array = {},
}
do
    local function IsFiniteNum(v)
        return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
    end
    function studio_nl_cache.PushFlashLight(wx, wz, radius, peak_str, duration)
        if not studio_nl_cache.flash_enabled then return false end
        if not (IsFiniteNum(wx) and IsFiniteNum(wz) and IsFiniteNum(radius) and IsFiniteNum(peak_str)) then
            return false
        end
        if radius <= 0.5 or peak_str <= 0.05 then return false end
        local player = rawget(GLOBAL, "ThePlayer")
        if player and player.Transform then
            local ok_p, px, _, pz = pcall(player.Transform.GetWorldPosition, player.Transform)
            if ok_p and IsFiniteNum(px) and IsFiniteNum(pz) then
                local dx, dz = wx - px, wz - pz
                if (dx * dx + dz * dz) > 1600.0 then return false end
            end
        end
        local dur = (IsFiniteNum(duration) and duration >= 0.15 and duration <= 3.0) and duration or 1.0
        local rad = math.max(3.0, math.min(32.0, radius))
        local pk  = math.max(0.10, math.min(1.0, peak_str))
        local slots = studio_nl_cache.flash_slots
        if type(slots) ~= "table" then slots = {}; studio_nl_cache.flash_slots = slots end
        for i = 1, #slots do
            local s = slots[i]
            local dx, dz = s.wx - wx, s.wz - wz
            if (dx * dx + dz * dz) < 2.25 and (s.elapsed or 0) < 0.12 then
                s.wx = wx; s.wz = wz; s.radius = math.max(s.radius, rad)
                s.peak_str = math.max(s.peak_str, pk); s.elapsed = 0.0; s.duration = dur
                return true
            end
        end
        if #slots >= 4 then table.remove(slots, 1) end
        slots[#slots + 1] = { wx = wx, wz = wz, radius = rad, peak_str = pk, elapsed = 0.0, duration = dur }
        return true
    end
    if type(AddPrefabPostInit) == "function" then
        AddPrefabPostInit("lightning", function(inst)
            if not studio_nl_cache.flash_enabled or not inst or not inst.Transform then return end
            local function emit_bolt(e)
                if not studio_nl_cache.flash_enabled or not e or not e.Transform then return end
                if e.IsValid and not e:IsValid() then return end
                local ok_p, wx, _, wz = pcall(e.Transform.GetWorldPosition, e.Transform)
                if ok_p and IsFiniteNum(wx) and IsFiniteNum(wz) then
                    studio_nl_cache.PushFlashLight(wx, wz, 28.0, 0.95, 1.0)
                end
            end
            if type(inst.DoTaskInTime) == "function" then
                inst:DoTaskInTime(0, emit_bolt)
            else
                emit_bolt(inst)
            end
        end)
    end
    if type(AddPrefabPostInitAny) == "function" then
        AddPrefabPostInitAny(function(inst)
            if not studio_nl_cache.flash_enabled then return end
            if not inst or not inst.Light or not inst.Transform then return end
            local is_fx = false
            if type(inst.HasTag) == "function" then
                is_fx = inst:HasTag("FX") or inst:HasTag("projectile") or inst:HasTag("NOCLICK")
            end
            if not is_fx then return end
            local function emit_fx_light(e)
                if not studio_nl_cache.flash_enabled or not e or not e.Light or not e.Transform then return end
                if e.IsValid and not e:IsValid() then return end
                local ok_e, en = pcall(e.Light.IsEnabled, e.Light)
                if not (ok_e and en) then return end
                local ok_r, rad = pcall(e.Light.GetCalculatedRadius, e.Light)
                if not (ok_r and IsFiniteNum(rad)) then
                    ok_r, rad = pcall(e.Light.GetRadius, e.Light)
                end
                if not (ok_r and IsFiniteNum(rad) and rad >= 1.8) then return end
                local inten = 0.85
                if type(e.Light.GetIntensity) == "function" then
                    local ok_i, iv = pcall(e.Light.GetIntensity, e.Light)
                    if ok_i and IsFiniteNum(iv) then inten = math.max(0.0, math.min(1.0, iv)) end
                end
                if inten < 0.20 then return end
                local ok_p, wx, _, wz = pcall(e.Transform.GetWorldPosition, e.Transform)
                if ok_p and IsFiniteNum(wx) and IsFiniteNum(wz) then
                    studio_nl_cache.PushFlashLight(wx, wz, math.min(math.max(rad * 1.5, 4.0), 28.0), math.min(1.0, math.max(0.35, inten * 1.1)), 1.0)
                end
            end
            if type(inst.DoTaskInTime) == "function" then
                inst:DoTaskInTime(0, emit_fx_light)
            else
                emit_fx_light(inst)
            end
        end)
    end
end
local studio_light_init = false
local studio_light_state = {
    sun_wx = 0.0, sun_wz = -1.0,
    shad_wx = 0.0, shad_wz = 1.0,
    stretch = 0.69, elev_rad = 0.942,
    theta_cam = 0.785,
    day_factor = 1.0,
    eff_presence = 1.0,
    soft_mult = 1.0,
    weather_mult = 1.0,
    season_mult = 1.0,
    env_shadow_mult = 1.0,
    moon_blend = 0.0,
    dusk_blend = 0.0,
    sun_r = 1.00, sun_g = 0.97, sun_b = 0.92,
    sun_energy = 0.682,
    amb_r = 0.26, amb_g = 0.36, amb_b = 0.56,
    dir_gate = 1.0,
    sun_factor = 1.0,
    canopy_time_mult = 1.0,
    d_eff_ratio = 0.73,
    sin_theta = 0.809,
    last_dir_phase = nil,
    sun_u = 0.22, sun_v = 0.14,
    sun_sx = 0.22, sun_sy = 0.14, sun_elev = 0.942,
    world_shadow_v2_active = nil,
    world_shadow_v2_changed = false,
}

local function Smoothstep01(x)
    if x <= 0.0 then return 0.0 end
    if x >= 1.0 then return 1.0 end
    return x * x * (3.0 - 2.0 * x)
end

-- Studio M2: True Astronomical Sundial Ephemeris + Physical Point-Light Metadata + 48m Canopy Occluder Bus
-- Kept inside a single table to preserve Lua 5.1's 200-local file-scope budget.
local HS_M2 = {}
do
    local PHI_RAD = math.rad(36.0)
    local SIN_PHI = math.sin(PHI_RAD)
    local COS_PHI = math.cos(PHI_RAD)
    local TAN_PHI = SIN_PHI / COS_PHI
    local L_MAX   = 2.05

    local MOON_DELTA_RAD = math.rad(4.0) -- phi=36 deg, delta=+4 deg -> zenith altitude 58 deg
    local SIN_MOON_D     = math.sin(MOON_DELTA_RAD)
    local COS_MOON_D     = math.cos(MOON_DELTA_RAD)
    local MOON_H0_RAD    = math.rad(52.0) -- stretch spans 0.60..1.22x across night arc

    local SEASON_BASE = {
        spring = 0.0,
        summer = 1.0,
        autumn = 2.0,
        winter = 3.0,
    }

    -- Preallocated physical point-light catalog: { H_L (m), S_L (m), tintR, tintG, tintB, useLiveColor }
    local PT_META = {
        campfire               = { 1.35, 0.55, 1.00, 0.62, 0.28, false },
        campfirefire           = { 1.35, 0.55, 1.00, 0.62, 0.28, false },
        firepit                = { 1.35, 0.55, 1.00, 0.62, 0.28, false },
        firepitfire            = { 1.35, 0.55, 1.00, 0.62, 0.28, false },
        chiminea               = { 1.35, 0.55, 1.00, 0.64, 0.30, false },
        chimineafire           = { 1.35, 0.55, 1.00, 0.64, 0.30, false },
        dragonflyfurnace       = { 1.45, 0.60, 1.00, 0.56, 0.24, false },
        cotl_tabernacle_level1 = { 1.35, 0.55, 1.00, 0.62, 0.28, false },
        cotl_tabernacle_level2 = { 1.35, 0.55, 1.00, 0.62, 0.28, false },
        cotl_tabernacle_level3 = { 1.35, 0.55, 1.00, 0.62, 0.28, false },
        coldfire               = { 1.35, 0.55, 0.42, 0.86, 1.00, false },
        coldfirefire           = { 1.35, 0.55, 0.42, 0.86, 1.00, false },
        coldfirepit            = { 1.35, 0.55, 0.42, 0.86, 1.00, false },
        coldfirepitfire        = { 1.35, 0.55, 0.42, 0.86, 1.00, false },
        lantern                = { 1.20, 0.28, 1.00, 0.86, 0.56, false },
        lanternlight           = { 1.20, 0.28, 1.00, 0.86, 0.56, false },
        minerhat               = { 1.80, 0.28, 1.00, 0.88, 0.60, false },
        minerhatlight          = { 1.80, 0.28, 1.00, 0.88, 0.60, false },
        molehat                = { 1.80, 0.28, 1.00, 0.88, 0.60, false },
        alterguardianhat       = { 1.80, 0.28, 1.00, 0.88, 0.60, false },
        alterguardianhatlight  = { 1.80, 0.28, 1.00, 0.88, 0.60, false },
        eyemaskhat             = { 1.80, 0.28, 1.00, 0.88, 0.60, false },
        pumpkin_lantern        = { 1.20, 0.28, 1.00, 0.66, 0.28, false },
        redlantern             = { 1.20, 0.28, 1.00, 0.56, 0.36, false },
        bottlelantern          = { 1.20, 0.28, 0.96, 0.92, 0.64, false },
        yellowamulet           = { 1.15, 0.28, 1.00, 0.84, 0.46, false },
        yellowamuletlight      = { 1.15, 0.28, 1.00, 0.84, 0.46, false },
        mushlight              = { 1.10, 0.32, 0.88, 0.94, 0.80, true  },
        mushroom_light         = { 1.10, 0.32, 0.88, 0.94, 0.80, true  },
        mushroom_light2        = { 1.10, 0.32, 0.88, 0.94, 0.80, true  },
        glowcap                = { 1.10, 0.32, 0.88, 0.94, 0.80, true  },
        torch                  = { 1.25, 0.18, 1.00, 0.68, 0.32, false },
        torchfire              = { 1.25, 0.18, 1.00, 0.68, 0.32, false },
        lighter                = { 1.25, 0.18, 1.00, 0.66, 0.30, false },
        lighterfire            = { 1.25, 0.18, 1.00, 0.66, 0.30, false },
        stafflight             = { 4.50, 0.65, 1.00, 0.84, 0.48, false },
        dwarfstar              = { 4.50, 0.65, 1.00, 0.84, 0.48, false },
        staffcoldlight         = { 4.50, 0.65, 0.54, 0.86, 1.00, false },
        morningstar            = { 4.50, 0.65, 0.58, 0.84, 1.00, false },
        nightstick             = { 4.50, 0.65, 0.58, 0.84, 1.00, false },
        opalstaff              = { 4.50, 0.65, 0.54, 0.86, 1.00, false },
        moonbase               = { 4.50, 0.65, 0.56, 0.86, 1.00, false },
    }

    HS_M2.AMBIENT_TINY_LIGHTS = {
        fireflies = true, spore_tall = true, spore_medium = true,
        spore_small = true, lightflier = true,
    }

    local handheld_angle_cache = (type(setmetatable) == "function") and setmetatable({}, { __mode = "k" }) or {}
    local handheld_cache_tick = 0
    function HS_M2.TickHandheldCache()
        handheld_cache_tick = handheld_cache_tick + 1
        if handheld_cache_tick % 60 == 0 then
            for owner, rec in pairs(handheld_angle_cache) do
                if handheld_cache_tick - rec.seen > 600 then handheld_angle_cache[owner] = nil end
            end
        end
    end
    local function SafeLightPrefabName(name)
        if type(name) ~= "string" then return nil end
        if name == "lantern" or name == "lanternlight" or name == "pumpkin_lantern"
            or name == "redlantern" or name == "bottlelantern" or name == "torch"
            or name == "torchfire" or name == "lighter" or name == "lighterfire"
            or name == "morningstar" or name == "nightstick"
            or name == "yellowstaff" or name == "opalstaff" then
            return "hand", 0.32, 1.20
        end
        if name == "minerhat" or name == "minerhatlight" or name == "molehat"
            or name == "alterguardianhat" or name == "alterguardianhatlight" or name == "eyemaskhat" then
            return "head", 0.22, 1.80
        end
        if name == "yellowamulet" or name == "yellowamuletlight" then
            return "body", 0.20, 1.15
        end
        return nil
    end

    -- Ownership only follows real entity parenting; proximity never makes a world light handheld.
    function HS_M2.ResolveLightOwner(e)
        if not e then return nil, "world", 0.0, nil end
        local cur = e
        local attach, offset_fwd, h_l = SafeLightPrefabName(e.prefab)
        for depth = 0, 4 do
            if not cur then break end
            local valid = true
            if type(cur.IsValid) == "function" then
                local ok_v, is_valid = pcall(cur.IsValid, cur)
                valid = ok_v and is_valid ~= false
            end
            if not valid then break end
            local is_player = cur == rawget(GLOBAL, "ThePlayer")
            if not is_player and type(cur.HasTag) == "function" then
                local ok_tag, tagged = pcall(cur.HasTag, cur, "player")
                is_player = ok_tag and tagged == true
            end
            if is_player then
                return cur, attach or "world", offset_fwd or 0.0, h_l
            end
            if depth == 4 or not cur.entity or type(cur.entity.GetParent) ~= "function" then break end
            local ok_parent, parent = pcall(cur.entity.GetParent, cur.entity)
            if not ok_parent or not parent then break end
            cur = parent
            if not attach then
                attach, offset_fwd, h_l = SafeLightPrefabName(cur.prefab)
            end
        end
        return nil, "world", 0.0, nil
    end

    local function SafeAtan2(y, x)
        if x > 0.0 then return math.atan(y / x) end
        if x < 0.0 then return math.atan(y / x) + (y >= 0.0 and math.pi or -math.pi) end
        if y > 0.0 then return math.pi * 0.5 end
        if y < 0.0 then return -math.pi * 0.5 end
        return 0.0
    end

    function HS_M2.ApplyHandheldOffset(owner, attach, offset_fwd, h_l, ex, ez, dt)
        if not owner or attach == "world" or not owner.Transform then return ex, ez, h_l end
        local ok_o, ox, _, oz = pcall(owner.Transform.GetWorldPosition, owner.Transform)
        if not (ok_o and type(ox) == "number" and type(oz) == "number") then return ex, ez, h_l end
        local dx, dz = ex - ox, ez - oz
        if dx * dx + dz * dz >= 0.0025 then return ex, ez, h_l end
        local anim = owner.AnimState
        if not anim or type(anim.GetCurrentFacing) ~= "function" then return ex, ez, h_l end
        local ok_f, facing = pcall(anim.GetCurrentFacing, anim)
        if not (ok_f and type(facing) == "number") then return ex, ez, h_l end
        local rx, rz, bx, bz = HS_M2.ResolveCameraAxes(rawget(GLOBAL, "TheCamera"))
        if not (type(rx) == "number" and type(rz) == "number" and type(bx) == "number" and type(bz) == "number") then
            return ex, ez, h_l
        end
        local tx, tz
        if facing == 0 then tx, tz = rx, rz
        elseif facing == 1 then tx, tz = -bx, -bz
        elseif facing == 2 then tx, tz = -rx, -rz
        elseif facing == 3 then tx, tz = bx, bz
        elseif facing == 4 then tx, tz = rx - bx, rz - bz
        elseif facing == 5 then tx, tz = -rx - bx, -rz - bz
        elseif facing == 6 then tx, tz = rx + bx, rz + bz
        elseif facing == 7 then tx, tz = -rx + bx, -rz + bz
        else return ex, ez, h_l end
        local len = math.sqrt(tx * tx + tz * tz)
        if len <= 1e-5 then return ex, ez, h_l end
        tx, tz = tx / len, tz / len
        local target = SafeAtan2(tz, tx)
        local rec = handheld_angle_cache[owner]
        if not rec then
            rec = { angle = target, seen = handheld_cache_tick }
            handheld_angle_cache[owner] = rec
        else
            local delta = (target - rec.angle + math.pi) % (2.0 * math.pi) - math.pi
            if math.abs(math.abs(delta) - math.pi) < 1e-7 then delta = math.pi end
            local step_dt = (type(dt) == "number" and dt > 0.0 and dt < 0.5) and dt or 0.0
            rec.angle = rec.angle + delta * (1.0 - math.exp(-step_dt * 14.0))
        end
        rec.seen = handheld_cache_tick
        return ox + math.cos(rec.angle) * offset_fwd, oz + math.sin(rec.angle) * offset_fwd, h_l
    end

    -- Solid roof shelters (isTree = 0.0) & special giant canopies (isTree = 1.0)
    -- { radius (m), isTree (0/1), priority }
    local CANOPY_PREFAB = {
        siestahut         = { 3.8,  0.0, 4 },
        tent              = { 3.2,  0.0, 4 },
        portabletent      = { 3.0,  0.0, 4 },
        pighouse          = { 2.8,  0.0, 3 },
        rabbithouse       = { 2.8,  0.0, 3 },
        mermhouse         = { 2.8,  0.0, 3 },
        mermhouse_crafted = { 2.8,  0.0, 3 },
        hermithouse       = { 3.2,  0.0, 3 },
        monkeyhut         = { 2.8,  0.0, 3 },
        oceantree_pillar  = { 12.0, 1.0, 4 },
        oceantree         = { 5.2,  1.0, 3 },
        oceantree_tall    = { 5.8,  1.0, 3 },
        oceantree_normal  = { 4.8,  1.0, 3 },
    }

    -- Lua 5.1 safe hyperbolic tangent (clamped for |x| > 10 to prevent exp overflow)
    function HS_M2.Tanh(x)
        if type(x) ~= "number" or x ~= x then return 0.0 end
        if x > 10.0 then return 1.0 end
        if x < -10.0 then return -1.0 end
        local e = math.exp(2.0 * x)
        return (e - 1.0) / (e + 1.0)
    end

    -- C-infinity smooth seasonal solar declination: Summer +22 deg, Spring/Autumn 0 deg, Winter -18 deg
    function HS_M2.ComputeSolarDeclination(wstate)
        if not wstate then return 0.0 end
        local base = SEASON_BASE[wstate.season]
        if base == nil then return 0.0 end
        local sp = (type(wstate.seasonprogress) == "number") and wstate.seasonprogress or 0.5
        if sp < 0.0 then sp = 0.0 elseif sp > 1.0 then sp = 1.0 end
        local psi = (base + sp - 0.5) * (math.pi * 0.5)
        local s = math.sin(psi)
        return math.rad(20.0 * s + 2.0 * s * s)
    end

    -- Moon phase brightness factor [0..1] (full/gibbous active; new/crescent = 0.0)
    function HS_M2.GetMoonPhaseFactor(wstate)
        if not wstate then return 0.0 end
        if wstate.isnewmoon then return 0.0 end
        if wstate.isfullmoon then return 1.0 end
        local mp = wstate.moonphase
        if mp == "full" then return 1.0 end
        if mp == "threequarter" then return 0.65 end
        if mp == "half" then return 0.22 end
        return 0.0
    end

    -- Spherical astronomical sun evaluation for continuous Day+Dusk u in [0, 1]
    function HS_M2.EvalSunEphemeris(u, delta)
        local sin_d = math.sin(delta)
        local cos_d = math.cos(delta)
        local cos_h0 = -TAN_PHI * (sin_d / math.max(cos_d, 1e-4))
        if cos_h0 < -0.85 then cos_h0 = -0.85 elseif cos_h0 > 0.85 then cos_h0 = 0.85 end
        local h0 = math.acos(cos_h0)
        local H = (u * 2.0 - 1.0) * h0
        local sin_h = math.sin(H)
        local cos_h = math.cos(H)

        local sin_theta = SIN_PHI * sin_d + COS_PHI * cos_d * cos_h
        local sin_pos = (sin_theta > 0.0) and sin_theta or 0.0
        local cos_theta = math.sqrt(math.max(0.0, 1.0 - sin_pos * sin_pos))

        -- Unit sun direction in DST world XZ (East=+X, West=-X, South=-Z so noon shadows cast +Z)
        local dx = -cos_d * sin_h
        local dz = -(SIN_PHI * cos_d * cos_h - COS_PHI * sin_d)
        local dlen = math.sqrt(dx * dx + dz * dz)
        local wx, wz = 0.0, -1.0
        if dlen > 1e-4 then
            wx, wz = dx / dlen, dz / dlen
        end

        -- Soft-saturated sundial shadow length (L_max = 1.65)
        local cot_theta = cos_theta / math.max(sin_pos, 0.01)
        local stretch = L_MAX * HS_M2.Tanh(cot_theta / L_MAX)
        if stretch < 0.20 then stretch = 0.20 elseif stretch > L_MAX then stretch = L_MAX end

        -- Elevation 3-Way Physical Coupling:
        --   1. Optical air mass m & direct energy E_sun -> natural dusk shadow dissolve
        local air_mass = 1.0 / (sin_pos + 0.08)
        local e_sun = (sin_pos > 1e-5) and ((sin_pos ^ 0.85) * math.exp(-0.18 * air_mass)) or 0.0
        --   2. Elevation-driven penumbra width multiplier normalized to equinox noon (sin 54 deg ~ 0.81)
        local penumbra_scale = 0.81 / math.max(sin_pos, 0.28)
        if penumbra_scale > 2.95 then penumbra_scale = 2.95 end
        --   3. Rayleigh color temp (noon warm-white <-> dusk amber; crisp blue <-> twilight indigo)
        local elev_t = Smoothstep01((sin_pos - 0.08) / 0.58)
        local sr = 1.00
        local sg = 0.68 + 0.29 * elev_t
        local sb = 0.36 + 0.56 * elev_t
        local ar = 0.28 - 0.02 * elev_t
        local ag = 0.26 + 0.10 * elev_t
        local ab = 0.48 + 0.08 * elev_t
        return wx, wz, stretch, sin_pos, e_sun, penumbra_scale, sr, sg, sb, ar, ag, ab
    end

    -- Independent high-elevation Night Moon-Dial track (zenith ~58 deg, stretch 0.60..1.25x)
    function HS_M2.EvalMoonEphemeris(prog, moon_phase)
        local H = (prog * 2.0 - 1.0) * MOON_H0_RAD
        local sin_h = math.sin(H)
        local cos_h = math.cos(H)
        local sin_tm = SIN_PHI * SIN_MOON_D + COS_PHI * COS_MOON_D * cos_h
        if sin_tm < 0.05 then sin_tm = 0.05 elseif sin_tm > 1.0 then sin_tm = 1.0 end
        local cos_tm = math.sqrt(math.max(0.0, 1.0 - sin_tm * sin_tm))

        local dx = -COS_MOON_D * sin_h
        local dz = -(SIN_PHI * COS_MOON_D * cos_h - COS_PHI * SIN_MOON_D)
        local dlen = math.sqrt(dx * dx + dz * dz)
        local wx, wz = 0.0, -1.0
        if dlen > 1e-4 then
            wx, wz = dx / dlen, dz / dlen
        end

        local stretch = L_MAX * HS_M2.Tanh((cos_tm / sin_tm) / L_MAX)
        if stretch < 0.60 then stretch = 0.60 elseif stretch > 1.25 then stretch = 1.25 end

        local moon_arc = Smoothstep01(prog / 0.08) * Smoothstep01((1.0 - prog) / 0.08)
            * (0.78 + 0.22 * math.sin(prog * math.pi))
        -- Cap moon radiance so max shadow contrast <= 40% of daytime and recedes cleanly behind campfires
        local e_moon = 0.155 * moon_phase * moon_arc
        local penumbra_scale = 1.20 / math.max(sin_tm, 0.45)
        if penumbra_scale > 2.40 then penumbra_scale = 2.40 end
        return wx, wz, stretch, sin_tm, e_moon, penumbra_scale, moon_arc
    end

    -- Zero-allocation physical point-light classifier: returns H_L, S_L, tintR, tintG, tintB
    function HS_M2.ClassifyPointLight(e)
        local h_l, s_l = 1.40, 0.35
        local cr, cg, cb = 1.00, 0.76, 0.44
        local use_live = true
        local pref = e and e.prefab
        if type(pref) == "string" then
            local m = PT_META[pref]
            if m then
                h_l, s_l, cr, cg, cb, use_live = m[1], m[2], m[3], m[4], m[5], m[6]
            elseif pref:find("torchfire", 1, true) or pref:find("lighterfire", 1, true) then
                h_l, s_l, cr, cg, cb, use_live = 1.25, 0.18, 1.00, 0.68, 0.32, false
            elseif pref:find("coldfire", 1, true) then
                h_l, s_l, cr, cg, cb, use_live = 1.35, 0.55, 0.42, 0.86, 1.00, false
            elseif pref:find("campfire", 1, true) or pref:find("firepit", 1, true) then
                h_l, s_l, cr, cg, cb, use_live = 1.35, 0.55, 1.00, 0.62, 0.28, false
            elseif pref:find("minerhat", 1, true) or pref:find("molehat", 1, true) or pref:find("alterguardianhat", 1, true) then
                h_l, s_l, cr, cg, cb, use_live = 1.80, 0.28, 1.00, 0.86, 0.56, false
            elseif pref:find("lantern", 1, true) or pref:find("pumpkin_lantern", 1, true) then
                h_l, s_l, cr, cg, cb, use_live = 1.20, 0.28, 1.00, 0.86, 0.56, false
            elseif pref:find("yellowamulet", 1, true) then
                h_l, s_l, cr, cg, cb, use_live = 1.15, 0.28, 1.00, 0.84, 0.46, false
            elseif pref:find("staffcoldlight", 1, true) then
                h_l, s_l, cr, cg, cb, use_live = 4.50, 0.65, 0.54, 0.86, 1.00, false
            elseif pref:find("stafflight", 1, true) or pref:find("dwarfstar", 1, true) then
                h_l, s_l, cr, cg, cb, use_live = 4.50, 0.65, 1.00, 0.84, 0.48, false
            end
        end
        if use_live and e and e.Light and type(e.Light.GetColour) == "function" then
            local ok_c, lr, lg, lb = pcall(e.Light.GetColour, e.Light)
            if ok_c and type(lr) == "number" and type(lg) == "number" and type(lb) == "number" then
                local peak = math.max(lr, lg, lb)
                if peak > 0.08 then
                    cr = math.max(0.0, math.min(1.5, lr / peak))
                    cg = math.max(0.0, math.min(1.5, lg / peak))
                    cb = math.max(0.0, math.min(1.5, lb / peak))
                end
            end
        end
        local is_flame = false
        if type(pref) == "string" then
            if pref:find("torch", 1, true) or pref:find("lighter", 1, true)
                or pref:find("campfire", 1, true) or pref:find("firepit", 1, true)
                or pref:find("chiminea", 1, true) or pref:find("coldfire", 1, true)
                or pref:find("furnace", 1, true) or pref:find("tabernacle", 1, true) then
                is_flame = true
            end
        end
        return h_l, s_l, cr, cg, cb, is_flame
    end

    -- Push Top-3 near-field point lights via M2 HyperSmooth_SetPointLightsEx (9 floats/light) or legacy fallback
    function HS_M2.PushPointLights(fnPlEx, fnPl, dir_str, sh_len, send_pts)
        local c = (type(send_pts) == "table") and math.min(#send_pts, 3) or 0
        if type(fnPlEx) == "function" then
            if c == 1 then
                local p1 = send_pts[1]
                pcall(fnPlEx, dir_str, sh_len, 1,
                    p1.wx, p1.wz, p1.radius, p1.strength, p1.h_l, p1.s_l, p1.cr, p1.cg, p1.cb)
            elseif c == 2 then
                local p1, p2 = send_pts[1], send_pts[2]
                pcall(fnPlEx, dir_str, sh_len, 2,
                    p1.wx, p1.wz, p1.radius, p1.strength, p1.h_l, p1.s_l, p1.cr, p1.cg, p1.cb,
                    p2.wx, p2.wz, p2.radius, p2.strength, p2.h_l, p2.s_l, p2.cr, p2.cg, p2.cb)
            elseif c >= 3 then
                local p1, p2, p3 = send_pts[1], send_pts[2], send_pts[3]
                pcall(fnPlEx, dir_str, sh_len, 3,
                    p1.wx, p1.wz, p1.radius, p1.strength, p1.h_l, p1.s_l, p1.cr, p1.cg, p1.cb,
                    p2.wx, p2.wz, p2.radius, p2.strength, p2.h_l, p2.s_l, p2.cr, p2.cg, p2.cb,
                    p3.wx, p3.wz, p3.radius, p3.strength, p3.h_l, p3.s_l, p3.cr, p3.cg, p3.cb)
            else
                pcall(fnPlEx, dir_str, sh_len, 0)
            end
        elseif type(fnPl) == "function" then
            if c == 1 then
                local p1 = send_pts[1]
                pcall(fnPl, dir_str, sh_len, 1, p1.wx, p1.wz, p1.radius, p1.strength)
            elseif c == 2 then
                local p1, p2 = send_pts[1], send_pts[2]
                pcall(fnPl, dir_str, sh_len, 2,
                    p1.wx, p1.wz, p1.radius, p1.strength,
                    p2.wx, p2.wz, p2.radius, p2.strength)
            elseif c >= 3 then
                local p1, p2, p3 = send_pts[1], send_pts[2], send_pts[3]
                pcall(fnPl, dir_str, sh_len, 3,
                    p1.wx, p1.wz, p1.radius, p1.strength,
                    p2.wx, p2.wz, p2.radius, p2.strength,
                    p3.wx, p3.wz, p3.radius, p3.strength)
            else
                pcall(fnPl, dir_str, sh_len, 0)
            end
        end
    end

    -- Resolve camera right/down ground axes from live interpolated heading when available (smooth Q/E sync!),
    -- falling back to GetRightVec/GetDownVec on mocks or cameras without headingtarget.
    function HS_M2.ResolveCameraAxes(cam)
        if not cam then return nil, nil, nil, nil end
        if type(cam.heading) == "number" and type(cam.headingtarget) == "number" then
            local deg2rad = math.pi / 180.0
            local rr = (cam.heading + 90.0) * deg2rad
            local dr = cam.heading * deg2rad
            return math.cos(rr), math.sin(rr), math.cos(dr), math.sin(dr)
        end
        local rx, rz, bx, bz = nil, nil, nil, nil
        if cam.GetRightVec then
            local ok_r, rv = pcall(cam.GetRightVec, cam)
            if ok_r and rv and type(rv.x) == "number" then
                rx, rz = rv.x, rv.z or 0.0
                local rlen = math.sqrt(rx * rx + rz * rz)
                if rlen > 1e-4 then rx, rz = rx / rlen, rz / rlen end
            end
        end
        if cam.GetDownVec then
            local ok_d, dv = pcall(cam.GetDownVec, cam)
            if ok_d and dv and type(dv.x) == "number" then
                bx, bz = dv.x, dv.z or 0.0
                local blen = math.sqrt(bx * bx + bz * bz)
                if blen > 1e-4 then bx, bz = bx / blen, bz / blen end
            end
        end
        return rx, rz, bx, bz
    end

    -- Classify a nearby canopy/shelter entity -> radius, isTree (1.0 tree / 0.0 solid shelter), priority (or nil)
    function HS_M2.ClassifyCanopyOccluder(e)
        if not (e and e.Transform and e.HasTag) then return nil end
        if e.IsValid and not e:IsValid() then return nil end
        if e:HasTag("INLIMBO") or e:HasTag("stump") or e:HasTag("burnt") or e:HasTag("NOCLICK") then
            return nil
        end
        local pref = e.prefab
        if type(pref) == "string" then
            local cm = CANOPY_PREFAB[pref]
            if cm then
                return cm[1], cm[2], cm[3]
            end
        end
        local is_struct = e:HasTag("structure") or e:HasTag("tent")
        local is_canopy = e:HasTag("canopy") or e:HasTag("shadecanopy")
        local is_shelter = e:HasTag("shelter")
        local is_tree = e:HasTag("tree")
        if is_struct and (is_shelter or is_canopy or e:HasTag("tent")) then
            return is_canopy and 4.2 or 3.4, 0.0, 4
        end
        if is_canopy then
            return 6.5, 1.0, 3
        end
        if is_tree then
            if e:HasTag("sapling") then return nil end
            if type(pref) == "string" and (pref:find("_short", 1, true) or pref:find("_stump", 1, true)) then
                return nil
            end
            if is_shelter then
                local r = (type(pref) == "string" and pref:find("_tall", 1, true)) and 3.8 or 3.2
                return r, 1.0, 2
            end
            return 2.3, 1.0, 1
        end
        if is_shelter then
            return 3.2, 0.0, 3
        end
        return nil
    end

    -- 48m throttled (5Hz / 10Hz on move >= 2m) zero-GC Top-64 Canopy/Shelter Occluder sync
    function HS_M2.SyncCanopyOccluders(dt_step, enabled)
        local fnCan = rawget(GLOBAL, "HyperSmooth_SetCanopyOccluders")
        if type(fnCan) ~= "function" then return end
        local cc = HS_CFG.canopy_cache
        if not enabled then
            if cc.last_cnt > 0 or cc.last_px ~= nil then
                cc.last_cnt = 0
                cc.last_px = nil
                cc.last_pz = nil
                cc.accum = 999.0
                pcall(fnCan, 0)
            end
            return
        end
        local player = rawget(GLOBAL, "ThePlayer")
        if not (player and player.Transform) then
            if cc.last_cnt > 0 or cc.last_px ~= nil then
                cc.last_cnt, cc.last_px, cc.last_pz, cc.accum = 0, nil, nil, 999.0
                pcall(fnCan, 0)
            end
            return
        end
        local ok_p, px, _, pz = pcall(player.Transform.GetWorldPosition, player.Transform)
        if not (ok_p and type(px) == "number" and type(pz) == "number") then
            if cc.last_cnt > 0 or cc.last_px ~= nil then
                cc.last_cnt, cc.last_px, cc.last_pz, cc.accum = 0, nil, nil, 999.0
                pcall(fnCan, 0)
            end
            return
        end

        local dt_num = (type(dt_step) == "number" and dt_step > 0.0 and dt_step < 0.5) and dt_step or 999.0
        cc.accum = (cc.accum or 999.0) + dt_num
        local moved = (cc.last_px == nil)
            or (((px - cc.last_px) * (px - cc.last_px) + (pz - cc.last_pz) * (pz - cc.last_pz)) >= 9.0)
        if cc.accum < 0.40 and not (moved and cc.accum >= 0.22) then
            return
        end
        cc.accum = 0.0
        cc.last_px = px
        cc.last_pz = pz

        local sim = rawget(GLOBAL, "TheSim")
        local cx, cz, cr, ct, csc = cc.cand_x, cc.cand_z, cc.cand_r, cc.cand_t, cc.cand_score
        local cnt = 0
        local MAX_OCC = 64
        if sim and sim.FindEntities then
            local ok_f, ents = pcall(sim.FindEntities, sim, px, 0, pz, 48, nil, HS_CFG.CANOPY_CANT_TAGS, HS_CFG.CANOPY_ONEOF_TAGS)
            if ok_f and type(ents) == "table" then
                for i = 1, #ents do
                    local e = ents[i]
                    if e and e ~= player then
                        local rad, is_tree, prio = HS_M2.ClassifyCanopyOccluder(e)
                        if rad ~= nil then
                            local ok_ep, ex, _, ez = pcall(e.Transform.GetWorldPosition, e.Transform)
                            if ok_ep and type(ex) == "number" and type(ez) == "number" then
                                local dx, dz = ex - px, ez - pz
                                local sc = prio * 10000.0 - (dx * dx + dz * dz)
                                if cnt < MAX_OCC then
                                    cnt = cnt + 1
                                    local pos = cnt
                                    while pos > 1 and sc > csc[pos - 1] do
                                        cx[pos]  = cx[pos - 1]
                                        cz[pos]  = cz[pos - 1]
                                        cr[pos]  = cr[pos - 1]
                                        ct[pos]  = ct[pos - 1]
                                        csc[pos] = csc[pos - 1]
                                        pos = pos - 1
                                    end
                                    cx[pos], cz[pos], cr[pos], ct[pos], csc[pos] = ex, ez, rad, is_tree, sc
                                elseif sc > csc[MAX_OCC] then
                                    local pos = MAX_OCC
                                    while pos > 1 and sc > csc[pos - 1] do
                                        cx[pos]  = cx[pos - 1]
                                        cz[pos]  = cz[pos - 1]
                                        cr[pos]  = cr[pos - 1]
                                        ct[pos]  = ct[pos - 1]
                                        csc[pos] = csc[pos - 1]
                                        pos = pos - 1
                                    end
                                    cx[pos], cz[pos], cr[pos], ct[pos], csc[pos] = ex, ez, rad, is_tree, sc
                                end
                            end
                        end
                    end
                end
            end
        end
        cc.last_cnt = cnt
        local unpack_fn = rawget(GLOBAL, "unpack")
        if cnt > 0 and type(unpack_fn) == "function" then
            local args = cc.args_buf
            for i = 1, cnt do
                local b = (i - 1) * 4
                args[b + 1] = cx[i]
                args[b + 2] = cz[i]
                args[b + 3] = cr[i]
                args[b + 4] = ct[i]
            end
            pcall(fnCan, cnt, unpack_fn(args, 1, cnt * 4))
        else
            pcall(fnCan, 0)
        end
    end

    -- =========================================================================
    -- Studio M4: 2.5D Real-Time GI (L1 Warm Bounce + L2 2D Radiance Cascades)
    --   - Zero top-level locals, zero per-frame table allocations
    --   - Throttled 10Hz emissive light scan (±32m, Top-32, 7 floats/light)
    --   - Throttled 4Hz / 8Hz-on-move solid wall occluder scan (±32m, Top-128, 3 floats/wall)
    -- =========================================================================
    local GI_WALL_PREFAB = {
        wall_stone      = 0.68,
        wall_ruins      = 0.68,
        wall_moonrock   = 0.70,
        wall_dreadstone = 0.70,
        wall_scrap      = 0.66,
        wall_wood       = 0.62,
        wall_hay        = 0.58,
        fence           = 0.45,
        fence_gate      = 0.50,
    }

    function HS_M2.ClassifyGiLight(e)
        if not (e and e.Transform and e.Light) then return nil end
        if e.IsValid and not e:IsValid() then return nil end
        if e.HasTag and (e:HasTag("INLIMBO") or e:HasTag("shadowcreature")) then
            return nil
        end
        local ok_en, is_on = pcall(e.Light.IsEnabled, e.Light)
        if not (ok_en and is_on == true) then return nil end
        local ok_r, lrad = pcall(e.Light.GetCalculatedRadius, e.Light)
        if not (ok_r and type(lrad) == "number") then
            ok_r, lrad = pcall(e.Light.GetRadius, e.Light)
        end
        if not (ok_r and type(lrad) == "number" and lrad > 0.35) then return nil end

        local lint = 0.75
        if type(e.Light.GetIntensity) == "function" then
            local ok_i, iv = pcall(e.Light.GetIntensity, e.Light)
            if ok_i and type(iv) == "number" and iv > 0.01 then lint = iv end
        end

        local pref = (type(e.prefab) == "string") and e.prefab or ""
        local emit_r = math.max(0.45, math.min(1.40, lrad * 0.22))
        local prio = 1.0
        local boost = 1.0
        if pref:find("firepit", 1, true) or pref:find("cotl_tabernacle", 1, true) then
            emit_r = 1.10; prio = 4.0; boost = 1.25
        elseif pref:find("coldfire", 1, true) then
            emit_r = 1.05; prio = 4.0; boost = 1.20
        elseif pref:find("campfire", 1, true) then
            emit_r = 0.95; prio = 3.8; boost = 1.20
        elseif pref:find("dragonflyfurnace", 1, true) or pref:find("furnace", 1, true) then
            emit_r = 1.20; prio = 4.0; boost = 1.30
        elseif pref:find("stafflight", 1, true) or pref:find("dwarfstar", 1, true) or pref:find("staffcoldlight", 1, true) then
            emit_r = 1.50; prio = 4.5; boost = 1.35
        elseif pref:find("lantern", 1, true) or pref:find("minerhat", 1, true) or pref:find("nightlight", 1, true) or pref:find("mushroom_light", 1, true) then
            emit_r = 0.70; prio = 3.0; boost = 1.10
        elseif pref:find("torchfire", 1, true) or pref:find("lighterfire", 1, true) or pref:find("torch", 1, true) then
            emit_r = 0.55; prio = 2.8; boost = 1.05
        elseif pref:find("fireflies", 1, true) or pref:find("wormlight", 1, true) or pref:find("lightbulb", 1, true) or pref:find("mushtree", 1, true) or pref:find("glow", 1, true) then
            emit_r = 0.45; prio = 2.2; boost = 1.00
        elseif lrad < 1.20 then
            return nil
        end

        local _, _, cr, cg, cb = HS_M2.ClassifyPointLight(e)
        local intensity = math.max(0.45, math.min(3.00, (lrad / 3.2) * lint * 1.45 * boost))
        return emit_r, cr, cg, cb, intensity, prio
    end

    function HS_M2.SyncGiLights(dt_step, enabled)
        local fnGiL = rawget(GLOBAL, "HyperSmooth_SetGiLights")
        if type(fnGiL) ~= "function" then return end
        local gc = HS_CFG.gi_cache
        if not enabled then
            if gc.light_cnt > 0 then
                gc.light_cnt = 0
                gc.light_accum = 999.0
                pcall(fnGiL, 0)
            end
            return
        end
        local player = rawget(GLOBAL, "ThePlayer")
        if not (player and player.Transform) then return end
        local ok_p, px, _, pz = pcall(player.Transform.GetWorldPosition, player.Transform)
        if not (ok_p and type(px) == "number" and type(pz) == "number") then return end

        local dt_num = (type(dt_step) == "number" and dt_step > 0.0 and dt_step < 0.5) and dt_step or 999.0
        gc.light_accum = (gc.light_accum or 999.0) + dt_num
        if gc.light_accum < 0.10 then
            return
        end
        gc.light_accum = 0.0

        local sim = rawget(GLOBAL, "TheSim")
        local lx, lz, lr, lcr, lcg, lcb, lint, lsc =
            gc.l_x, gc.l_z, gc.l_r, gc.l_cr, gc.l_cg, gc.l_cb, gc.l_int, gc.l_score
        local cnt = 0
        local MAX_L = 32
        if sim and sim.FindEntities then
            local ok_f, ents = pcall(sim.FindEntities, sim, px, 0, pz, 32, nil, HS_CFG.GI_LIGHT_CANT_TAGS)
            if ok_f and type(ents) == "table" then
                for i = 1, #ents do
                    local e = ents[i]
                    if e and e.Light then
                        local er, cr, cg, cb, iv, prio = HS_M2.ClassifyGiLight(e)
                        if er ~= nil then
                            local ok_ep, ex, _, ez = pcall(e.Transform.GetWorldPosition, e.Transform)
                            if ok_ep and type(ex) == "number" and type(ez) == "number" then
                                local dx, dz = ex - px, ez - pz
                                local sc = prio * 10000.0 + iv * 250.0 - (dx * dx + dz * dz)
                                if cnt < MAX_L then
                                    cnt = cnt + 1
                                    local pos = cnt
                                    while pos > 1 and sc > lsc[pos - 1] do
                                        lx[pos]   = lx[pos - 1]
                                        lz[pos]   = lz[pos - 1]
                                        lr[pos]   = lr[pos - 1]
                                        lcr[pos]  = lcr[pos - 1]
                                        lcg[pos]  = lcg[pos - 1]
                                        lcb[pos]  = lcb[pos - 1]
                                        lint[pos] = lint[pos - 1]
                                        lsc[pos]  = lsc[pos - 1]
                                        pos = pos - 1
                                    end
                                    lx[pos], lz[pos], lr[pos] = ex, ez, er
                                    lcr[pos], lcg[pos], lcb[pos] = cr, cg, cb
                                    lint[pos], lsc[pos] = iv, sc
                                elseif sc > lsc[MAX_L] then
                                    local pos = MAX_L
                                    while pos > 1 and sc > lsc[pos - 1] do
                                        lx[pos]   = lx[pos - 1]
                                        lz[pos]   = lz[pos - 1]
                                        lr[pos]   = lr[pos - 1]
                                        lcr[pos]  = lcr[pos - 1]
                                        lcg[pos]  = lcg[pos - 1]
                                        lcb[pos]  = lcb[pos - 1]
                                        lint[pos] = lint[pos - 1]
                                        lsc[pos]  = lsc[pos - 1]
                                        pos = pos - 1
                                    end
                                    lx[pos], lz[pos], lr[pos] = ex, ez, er
                                    lcr[pos], lcg[pos], lcb[pos] = cr, cg, cb
                                    lint[pos], lsc[pos] = iv, sc
                                end
                            end
                        end
                    end
                end
            end
        end
        gc.light_cnt = cnt
        local unpack_fn = rawget(GLOBAL, "unpack")
        if cnt > 0 and type(unpack_fn) == "function" then
            local args = gc.light_args
            for i = 1, cnt do
                local b = (i - 1) * 7
                args[b + 1] = lx[i]
                args[b + 2] = lz[i]
                args[b + 3] = lr[i]
                args[b + 4] = lcr[i]
                args[b + 5] = lcg[i]
                args[b + 6] = lcb[i]
                args[b + 7] = lint[i]
            end
            pcall(fnGiL, cnt, unpack_fn(args, 1, cnt * 7))
        else
            pcall(fnGiL, 0)
        end
    end

    function HS_M2.ClassifyGiWall(e)
        if not (e and e.Transform) then return nil end
        if e.IsValid and not e:IsValid() then return nil end
        if e.HasTag and (e:HasTag("INLIMBO") or e:HasTag("broken") or e:HasTag("burnt") or e:HasTag("NOCLICK") or e:HasTag("opened")) then
            return nil
        end
        if e.is_open == true then return nil end
        local pref = (type(e.prefab) == "string") and e.prefab or ""
        local rad = GI_WALL_PREFAB[pref]
        if rad == nil then
            if pref:sub(1, 5) == "wall_" then
                rad = 0.65
            else
                return nil
            end
        end
        -- Skip destroyed/collapsed walls (server component or client replica health == 0)
        if e.components and e.components.health then
            local h = e.components.health
            if (type(h.currenthealth) == "number" and h.currenthealth <= 0.001)
                or (type(h.IsDead) == "function" and h:IsDead()) then
                return nil
            end
        end
        if e.replica and e.replica.health then
            local rh = e.replica.health
            if type(rh.GetCurrent) == "function" then
                local ok_h, hv = pcall(rh.GetCurrent, rh)
                if ok_h and type(hv) == "number" and hv <= 0.001 then return nil end
            elseif type(rh.GetPercent) == "function" then
                local ok_h, hp = pcall(rh.GetPercent, rh)
                if ok_h and type(hp) == "number" and hp <= 0.001 then return nil end
            end
        end
        -- Client-side collapsed wall / open gate animation guard
        if e.AnimState and type(e.AnimState.IsCurrentAnimation) == "function" then
            local ok_b, is_b = pcall(e.AnimState.IsCurrentAnimation, e.AnimState, "broken")
            if ok_b and is_b == true then return nil end
            if pref:find("gate", 1, true) then
                local ok_o, is_o = pcall(e.AnimState.IsCurrentAnimation, e.AnimState, "open")
                if ok_o and is_o == true then return nil end
                local ok_io, is_io = pcall(e.AnimState.IsCurrentAnimation, e.AnimState, "idle_open")
                if ok_io and is_io == true then return nil end
            end
        end
        return rad
    end

    function HS_M2.SyncGiWalls(dt_step, enabled)
        local fnGiW = rawget(GLOBAL, "HyperSmooth_SetGiWalls")
        if type(fnGiW) ~= "function" then return end
        local gc = HS_CFG.gi_cache
        if not enabled then
            if gc.wall_cnt > 0 or gc.wall_px ~= nil then
                gc.wall_cnt = 0
                gc.wall_px = nil
                gc.wall_pz = nil
                gc.wall_accum = 999.0
                pcall(fnGiW, 0)
            end
            return
        end
        local player = rawget(GLOBAL, "ThePlayer")
        if not (player and player.Transform) then return end
        local ok_p, px, _, pz = pcall(player.Transform.GetWorldPosition, player.Transform)
        if not (ok_p and type(px) == "number" and type(pz) == "number") then return end

        local dt_num = (type(dt_step) == "number" and dt_step > 0.0 and dt_step < 0.5) and dt_step or 999.0
        gc.wall_accum = (gc.wall_accum or 999.0) + dt_num
        local moved = (gc.wall_px == nil)
            or (((px - gc.wall_px) * (px - gc.wall_px) + (pz - gc.wall_pz) * (pz - gc.wall_pz)) >= 2.25)
        -- 4Hz steady (0.25s), 8Hz on player move >= 1.5m (0.125s)
        if gc.wall_accum < 0.25 and not (moved and gc.wall_accum >= 0.125) then
            return
        end
        gc.wall_accum = 0.0
        gc.wall_px = px
        gc.wall_pz = pz

        local sim = rawget(GLOBAL, "TheSim")
        local fnGiWEx = rawget(GLOBAL, "HyperSmooth_SetGiWallsEx")
        local has_ex = (type(fnGiWEx) == "function")
        local wx, wz, wr, wd2 = gc.w_x, gc.w_z, gc.w_r, gc.w_d2
        local cnt = 0
        local MAX_W = has_ex and 2048 or 128
        if sim and sim.FindEntities then
            local ok_f, ents = pcall(sim.FindEntities, sim, px, 0, pz, 32, nil, HS_CFG.GI_WALL_CANT_TAGS, HS_CFG.GI_WALL_ONEOF_TAGS)
            if ok_f and type(ents) == "table" then
                for i = 1, #ents do
                    local e = ents[i]
                    local rad = HS_M2.ClassifyGiWall(e)
                    if rad ~= nil then
                        local ok_ep, ex, _, ez = pcall(e.Transform.GetWorldPosition, e.Transform)
                        if ok_ep and type(ex) == "number" and type(ez) == "number" then
                            local dx, dz = ex - px, ez - pz
                            local d2 = dx * dx + dz * dz
                            if cnt < MAX_W then
                                cnt = cnt + 1
                                local pos = cnt
                                while pos > 1 and d2 < wd2[pos - 1] do
                                    wx[pos]  = wx[pos - 1]
                                    wz[pos]  = wz[pos - 1]
                                    wr[pos]  = wr[pos - 1]
                                    wd2[pos] = wd2[pos - 1]
                                    pos = pos - 1
                                end
                                wx[pos], wz[pos], wr[pos], wd2[pos] = ex, ez, rad, d2
                            elseif d2 < wd2[MAX_W] then
                                local pos = MAX_W
                                while pos > 1 and d2 < wd2[pos - 1] do
                                    wx[pos]  = wx[pos - 1]
                                    wz[pos]  = wz[pos - 1]
                                    wr[pos]  = wr[pos - 1]
                                    wd2[pos] = wd2[pos - 1]
                                    pos = pos - 1
                                end
                                wx[pos], wz[pos], wr[pos], wd2[pos] = ex, ez, rad, d2
                            end
                        end
                    end
                end
            end
        end
        gc.wall_cnt = cnt
        local unpack_fn = rawget(GLOBAL, "unpack")
        if cnt > 0 and type(unpack_fn) == "function" then
            local base_cnt = (cnt > 128) and 128 or cnt
            local args = gc.wall_args
            for i = 1, base_cnt do
                local b = (i - 1) * 3
                args[b + 1] = wx[i]
                args[b + 2] = wz[i]
                args[b + 3] = wr[i]
            end
            pcall(fnGiW, base_cnt, unpack_fn(args, 1, base_cnt * 3))
            if has_ex then
                if cnt > 128 then
                    local extra_total = cnt - 128
                    local page_sz = 128
                    local off = 0
                    while off < extra_total do
                        local n_this = extra_total - off
                        if n_this > page_sz then n_this = page_sz end
                        for j = 1, n_this do
                            local src_i = 128 + off + j
                            local b = (j - 1) * 3
                            args[b + 1] = wx[src_i]
                            args[b + 2] = wz[src_i]
                            args[b + 3] = wr[src_i]
                        end
                        pcall(fnGiWEx, off, extra_total, unpack_fn(args, 1, n_this * 3))
                        off = off + n_this
                    end
                else
                    pcall(fnGiWEx, 0, 0)
                end
            end
        else
            pcall(fnGiW, 0)
            if has_ex then pcall(fnGiWEx, 0, 0) end
        end
    end

    function HS_M2.SyncGiPipeline(dt_step, is_van, tn)
        local fnGiCfg = rawget(GLOBAL, "HyperSmooth_SetGiConfig")
        if type(fnGiCfg) ~= "function" then return end
        if is_van or IsExternalBcasActive() or type(tn) ~= "table" then
            pcall(fnGiCfg, 0, 0.0, 0.35, 0.85)
            HS_M2.SyncGiLights(dt_step, false)
            HS_M2.SyncGiWalls(dt_step, false)
            return
        end
        local g_mode = ClampTuneValue("gi_mode", tn.gi_mode)
        local g_str  = ClampTuneValue("gi_strength", tn.gi_strength)
        if g_mode <= 0 or g_str <= 0.001 then
            pcall(fnGiCfg, 0, 0.0, 0.35, 0.85)
            HS_M2.SyncGiLights(dt_step, false)
            HS_M2.SyncGiWalls(dt_step, false)
            return
        end
        pcall(fnGiCfg, g_mode, g_str, 0.35, 0.85)
        local need_l2 = (g_mode >= 2)
        HS_M2.SyncGiLights(dt_step, need_l2)
        HS_M2.SyncGiWalls(dt_step, need_l2)
    end
end

local function IsGamePausedSafe()
    local fn = rawget(GLOBAL, "IsPaused")
    if type(fn) == "function" then
        local ok, p = pcall(fn)
        if ok and p then return true end
    end
    return false
end

local function IsShadowExclusionActive()
    local v2_on = (studio_light_state.world_shadow_v2_active == true)
        or (studio_light_state.world_shadow_v2_active == nil and type(rawget(GLOBAL, "HyperSmooth_SetShadowConfig")) == "function")
    if current_visual_preset == 0 or IsExternalBcasActive() or v2_on then
        return false
    end
    local tn = GetActiveVisTune()
    return ClampTuneValue("shadow_density", tn.shadow_density) > 0.001
        and ClampTuneValue("shadow_skip_nightmare", tn.shadow_skip_nightmare) > 0.5
end

-- Stock engine shader preloaded unconditionally in scripts/prefabs/global.lua:L233 (zero INVALID_RESOURCE_HANDLE risk!).
-- Routes ethereal shadow beings out of anim_bloom shadow projection while dark shadow sprites emit ~0 bloom (bm.b - max(r,g) <= 0).
local function GetNoShadowShaderPath()
    return "shaders/anim_bloom_ghost.ksh"
end

local function ApplyShadowCreatureExclusionOne(inst, active)
    if not (inst and inst.AnimState) then return end
    if inst.IsValid and not inst:IsValid() then return end
    if inst.components and inst.components.bloomer then return end
    local cur = shadow_excluded_ents[inst]
    if active then
        local sh = GetNoShadowShaderPath()
        if sh and cur ~= true then
            pcall(inst.AnimState.SetBloomEffectHandle, inst.AnimState, sh)
            shadow_excluded_ents[inst] = true
        elseif cur == nil then
            shadow_excluded_ents[inst] = false
        end
    else
        if cur == true then
            pcall(inst.AnimState.ClearBloomEffectHandle, inst.AnimState)
        end
        shadow_excluded_ents[inst] = false
    end
end

local function RefreshAllShadowCreatureExclusions()
    local active = IsShadowExclusionActive()
    if shadow_exclusion_last_state == active then
        return
    end
    shadow_exclusion_last_state = active
    for inst in pairs(shadow_excluded_ents) do
        ApplyShadowCreatureExclusionOne(inst, active)
    end
end

local function ComputeWorldLightingState(allow_night_light, dt_step, smooth_lvl, tune_override)
    local st = studio_light_state
    local world = rawget(GLOBAL, "TheWorld")
    local wstate = world and world.state or nil
    local is_cave = world ~= nil and world.HasTag ~= nil and world:HasTag("cave") or false
    local has_dt = (type(dt_step) == "number" and dt_step > 0.0 and dt_step < 2.0)
    local paused = has_dt and IsGamePausedSafe() or false

    local tgt_day = 0.0
    local tgt_stretch = 0.69
    local tgt_sun_wx, tgt_sun_wz = 0.0, -1.0
    local tgt_soft_mult = 1.0
    local tgt_sun_r, tgt_sun_g, tgt_sun_b = 1.00, 0.97, 0.92
    local tgt_amb_r, tgt_amb_g, tgt_amb_b = 0.26, 0.36, 0.56
    local tgt_sun_energy = 0.0
    local tgt_dir_gate = 0.0
    local tgt_sun_factor = 0.0
    local tgt_canopy_time = 0.0
    local tgt_d_eff_ratio = 0.0
    local tgt_sin_theta = 0.809
    local cur_phase = "day"

    if not is_cave and wstate then
        local phase = wstate.phase or "day"
        cur_phase = phase
        local raw_prog = type(wstate.timeinphase) == "number" and wstate.timeinphase or 0.5
        if raw_prog < 0.0 then raw_prog = 0.0 elseif raw_prog > 1.0 then raw_prog = 1.0 end

        -- Continuous sub-tick clock extrapolation between 30Hz/60Hz SimTicks for silky 240Hz sun drift!
        local ci = studio_clock_interp
        local prog = raw_prog
        if has_dt then
            if ci.phase ~= phase or ci.last_raw == nil or math.abs(raw_prog - ci.last_raw) > 0.08 then
                ci.phase = phase
                ci.last_raw = raw_prog
                ci.smooth_prog = raw_prog
                ci.rate = 1.0 / 240.0
                ci.since_tick = 0.0
            else
                if not paused then
                    ci.since_tick = ci.since_tick + dt_step
                end
                if raw_prog ~= ci.last_raw then
                    local dp = raw_prog - ci.last_raw
                    if dp > 0.0 and ci.since_tick > 1e-4 then
                        local obs = dp / ci.since_tick
                        if obs > 0.05 then obs = 0.05 end
                        ci.rate = ci.rate * 0.75 + obs * 0.25
                    end
                    ci.last_raw = raw_prog
                    ci.since_tick = 0.0
                end
                if not paused then
                    ci.smooth_prog = ci.smooth_prog + ci.rate * dt_step
                    local pull = 1.0 - math.exp(-dt_step * 7.5)
                    ci.smooth_prog = ci.smooth_prog + (raw_prog - ci.smooth_prog) * pull
                    if ci.smooth_prog < 0.0 then ci.smooth_prog = 0.0 elseif ci.smooth_prog > 1.0 then ci.smooth_prog = 1.0 end
                end
            end
            prog = ci.smooth_prog
        else
            ci.phase = phase
            ci.last_raw = raw_prog
            ci.smooth_prog = raw_prog
            ci.since_tick = 0.0
        end

        if phase == "day" or phase == "dusk" then
            -- True Astronomical Sundial Ephemeris (Blueprint 3.1):
            -- Continuous Day [0..0.78] + Dusk [0.78..1.00] -> H in [-H0, +H0], zero dusk plateau!
            local u = (phase == "day") and (prog * 0.78) or (0.78 + prog * 0.22)
            local delta = HS_M2.ComputeSolarDeclination(wstate)
            local wx, wz, str, sin_t, e_sun, pen_sc, sr, sg, sb, ar, ag, ab = HS_M2.EvalSunEphemeris(u, delta)
            tgt_sun_wx, tgt_sun_wz = wx, wz
            tgt_stretch = str
            tgt_sin_theta = sin_t
            tgt_sun_energy = e_sun
            tgt_soft_mult = pen_sc
            tgt_sun_r, tgt_sun_g, tgt_sun_b = sr, sg, sb
            tgt_amb_r, tgt_amb_g, tgt_amb_b = ar, ag, ab
            tgt_d_eff_ratio = (e_sun > 1e-5) and (e_sun / (e_sun + 0.25)) or 0.0
            tgt_day = math.min(1.0, tgt_d_eff_ratio / 0.76)
            tgt_dir_gate = Smoothstep01(sin_t / 0.05)
            tgt_sun_factor = Smoothstep01(e_sun / 0.45)
            tgt_canopy_time = (phase == "dusk") and (1.0 - 0.28 * prog) or 1.0
        elseif phase == "night" then
            -- Independent Night Moon-Dial Track (Blueprint 3.1 / 1.4):
            -- Full/gibbous moon walks high ~58 deg arc (stretch 0.60..1.25x, max <=40% daytime);
            -- New moon / crescent -> directional weight 0.0 (100% point-light mode).
            local moon_phase = HS_M2.GetMoonPhaseFactor(wstate)
            if moon_phase > 0.01 then
                local wx, wz, str, sin_tm, e_moon, pen_sc, moon_arc = HS_M2.EvalMoonEphemeris(prog, moon_phase)
                tgt_sun_wx, tgt_sun_wz = wx, wz
                tgt_stretch = str
                tgt_sin_theta = sin_tm
                tgt_sun_energy = e_moon
                tgt_soft_mult = pen_sc
                tgt_sun_r, tgt_sun_g, tgt_sun_b = 0.62, 0.74, 0.96
                tgt_amb_r, tgt_amb_g, tgt_amb_b = 0.22, 0.30, 0.48
                tgt_d_eff_ratio = (e_moon > 1e-5) and (e_moon / (e_moon + 0.30)) or 0.0
                tgt_day = 0.40 * moon_phase * moon_arc
                tgt_dir_gate = Smoothstep01(moon_arc / 0.15)
                tgt_sun_factor = 0.0
                tgt_canopy_time = 0.45 * moon_phase * moon_arc
            else
                tgt_sun_energy = 0.0
                tgt_dir_gate = 0.0
                tgt_day = 0.0
                tgt_d_eff_ratio = 0.0
                tgt_stretch = 1.15
                tgt_sin_theta = 0.55
                tgt_soft_mult = 1.45
                tgt_sun_r, tgt_sun_g, tgt_sun_b = 0.62, 0.74, 0.96
                tgt_amb_r, tgt_amb_g, tgt_amb_b = 0.24, 0.28, 0.38
                tgt_sun_factor = 0.0
                tgt_canopy_time = 0.0
            end
        else
            tgt_sun_energy = 0.0
            tgt_dir_gate = 0.0
            tgt_day = 0.0
            tgt_d_eff_ratio = 0.0
            tgt_stretch = 1.15
            tgt_sin_theta = 0.55
            tgt_soft_mult = 1.45
            tgt_amb_r, tgt_amb_g, tgt_amb_b = 0.24, 0.28, 0.38
        end
    elseif not wstate then
        -- Pre-world fallback: equinox noon baseline
        local wx, wz, str, sin_t, e_sun, pen_sc, sr, sg, sb, ar, ag, ab = HS_M2.EvalSunEphemeris(0.5, 0.0)
        tgt_sun_wx, tgt_sun_wz = wx, wz
        tgt_stretch = str
        tgt_sin_theta = sin_t
        tgt_sun_energy = e_sun
        tgt_soft_mult = pen_sc
        tgt_sun_r, tgt_sun_g, tgt_sun_b = sr, sg, sb
        tgt_amb_r, tgt_amb_g, tgt_amb_b = ar, ag, ab
        tgt_d_eff_ratio = e_sun / (e_sun + 0.25)
        tgt_day = 1.0
        tgt_dir_gate = 1.0
        tgt_sun_factor = 1.0
        tgt_canopy_time = 1.0
    else
        -- Cave: directional weight = 0.0 (100% point-light mode!)
        cur_phase = "cave"
        tgt_sun_energy = 0.0
        tgt_dir_gate = 0.0
        tgt_day = 0.0
        tgt_d_eff_ratio = 0.0
        tgt_stretch = 1.15
        tgt_sin_theta = 0.55
        tgt_soft_mult = 1.45
        tgt_sun_r, tgt_sun_g, tgt_sun_b = 0.62, 0.74, 0.96
        tgt_amb_r, tgt_amb_g, tgt_amb_b = 0.24, 0.28, 0.38
        tgt_sun_factor = 0.0
        tgt_canopy_time = 0.0
    end

    -- Multi-Light Energy-Weighted Near-Field Point-Light Solver (4Hz FindEntities cache + 240Hz live eval!)
    -- M2/M3: Tracks Top-3 near-field point lights with physical height H_L, source size S_L, RGB tint & smooth fade.
    -- Also feeds M3 ANIM multi-light warm fire side-lighting/rim and rainy GROUND GGX campfire streaks even if shadow_density == 0.
    local tn_cur = tune_override or GetActiveVisTune()
    local fl_cur = GetActiveVisualFlags()
    local has_pl_ex = (type(rawget(GLOBAL, "HyperSmooth_SetPointLightsEx")) == "function")
    local sl_cur = ClampTuneValue("surface_light", tn_cur.surface_light)
    local env_cur = fl_cur.env and ClampTuneValue("env_str", tn_cur.env_str) or 0.0
    local pt_shading_need = has_pl_ex and ((sl_cur > 0.001) or (env_cur > 0.001 and hd2d_smooth_wetness > 0.005))
    local pt_shadow_need = allow_night_light
        and (ClampTuneValue("shadow_density", tn_cur.shadow_density) > 0.001)
        and (has_pl_ex or tgt_day < 0.90)
    local pt_scan_needed = (current_visual_preset ~= 0) and (not IsExternalBcasActive())
        and (pt_shadow_need or pt_shading_need)
    local nlc = studio_nl_cache
    if type(nlc.pt_slots) ~= "table" then nlc.pt_slots = {} end
    if type(nlc._cand_pool) ~= "table" then nlc._cand_pool = {} end
    if type(nlc._pt_cand) ~= "table" then nlc._pt_cand = {} end
    if type(nlc._pt_out) ~= "table" then nlc._pt_out = {} end
    if type(nlc._pt_out_pool) ~= "table" then nlc._pt_out_pool = {} end
    if type(nlc._kept_slots) ~= "table" then nlc._kept_slots = {} end
    local cand_pool, pt_cand, pt_out, pt_out_pool = nlc._cand_pool, nlc._pt_cand, nlc._pt_out, nlc._pt_out_pool
    local pt_out_count = 0
    for i = #pt_cand, 1, -1 do pt_cand[i] = nil end
    local cand_used = 0
    if pt_scan_needed then
        HS_M2.TickHandheldCache()
        local player = rawget(GLOBAL, "ThePlayer")
        local sim = rawget(GLOBAL, "TheSim")
        local px, pz = nil, nil
        if player and player.Transform then
            local ok_p, x, _, z = pcall(player.Transform.GetWorldPosition, player.Transform)
            if ok_p and type(x) == "number" and type(z) == "number" then
                px, pz = x, z
            end
        end
        nlc.accum = has_dt and (nlc.accum + dt_step) or 999.0
        if px and pz and sim and sim.FindEntities and (nlc.accum >= 0.25 or type(nlc.ents) ~= "table") then
            nlc.accum = 0.0
            local ok_f, ents = pcall(sim.FindEntities, sim, px, 0, pz, 32, nil, HS_CFG.GI_LIGHT_CANT_TAGS)
            if ok_f and type(ents) == "table" then
                local cached = nlc.ents
                if type(cached) ~= "table" then
                    cached = {}
                    nlc.ents = cached
                else
                    for i = #cached, 1, -1 do cached[i] = nil end
                end
                local cached_count = 0
                for i = 1, #ents do
                    local e = ents[i]
                    if e and e.Light and e.Transform then
                        cached_count = cached_count + 1
                        cached[cached_count] = e
                    end
                end
            end
        end
        local sum_wx, sum_wz, sum_w, sum_dist_w = 0.0, 0.0, 0.0, 0.0
        if px and pz and type(nlc.ents) == "table" then
            for i = 1, #nlc.ents do
                local e = nlc.ents[i]
                if e and e.Light and e.Transform and (not e.IsValid or e:IsValid()) then
                    local ok_e, en = pcall(e.Light.IsEnabled, e.Light)
                    if ok_e and en then
                        local ok_r, rad = pcall(e.Light.GetCalculatedRadius, e.Light)
                        if not (ok_r and type(rad) == "number") then
                            ok_r, rad = pcall(e.Light.GetRadius, e.Light)
                        end
                        rad = (ok_r and type(rad) == "number" and rad > 0.5) and rad or 0.0
                        if rad > 0.5 then
                            local inten = 0.80
                            if type(e.Light.GetIntensity) == "function" then
                                local ok_in, iv = pcall(e.Light.GetIntensity, e.Light)
                                if ok_in and type(iv) == "number" then
                                    inten = math.max(0.0, math.min(1.0, iv))
                                end
                            end
                            local ok_ep, ex, _, ez = pcall(e.Transform.GetWorldPosition, e.Transform)
                            if ok_ep and type(ex) == "number" and type(ez) == "number" then
                                local dx, dz = ex - px, ez - pz
                                local d2 = dx * dx + dz * dz
                                local owner, attach, offset_fwd, attach_h = HS_M2.ResolveLightOwner(e)
                                if owner then
                                    ex, ez = HS_M2.ApplyHandheldOffset(owner, attach, offset_fwd, attach_h, ex, ez, dt_step)
                                    dx, dz = ex - px, ez - pz
                                    d2 = dx * dx + dz * dz
                                end
                                if d2 > 0.04 and d2 <= 400.0 then
                                    local dl = math.sqrt(d2)
                                    local w = (rad * rad) / (d2 + 4.0)
                                    sum_wx = sum_wx + (dx / dl) * w
                                    sum_wz = sum_wz + (dz / dl) * w
                                    sum_w  = sum_w + w
                                    sum_dist_w = sum_dist_w + math.min(dl / math.max(rad, 1.0), 2.2) * w
                                end
                                local pref = e.prefab
                                local ambient_tiny = type(pref) == "string" and HS_M2.AMBIENT_TINY_LIGHTS[pref] == true
                                if rad > 1.8 and inten > 0.15 and d2 <= 1024.0 and (not ambient_tiny or rad > 3.2) then
                                    local score = (rad * rad * inten) / (d2 + 4.0)
                                    local h_l, s_l, cr, cg, cb, is_flame = HS_M2.ClassifyPointLight(e)
                                    if attach_h then h_l = attach_h end
                                    local y_lum = math.max(0.10, 0.299 * cr + 0.587 * cg + 0.114 * cb)
                                    local r_norm = Smoothstep01((rad - 1.8) / 2.2)
                                    local raw_str = math.min(1.25, math.max(0.28, inten * (0.50 + 0.60 * r_norm)))
                                    local eff_rad = math.min(math.max(rad * 1.45, 3.0), 32.0)
                                    local w_rad = math.max(1e-4, inten * y_lum * ((h_l * h_l) / (d2 + h_l * h_l)))
                                    -- Cluster nearly coincident point lights (<0.6m, e.g. miner hat + held torch / pet)
                                    -- using radiance-weighted centroid, color, height & source size so co-located lights
                                    -- never cast competing jittered shadows.
                                    local merged_idx = nil
                                    for k = 1, #pt_cand do
                                        local ek = pt_cand[k]
                                        local ddx, ddz = ex - ek.wx, ez - ek.wz
                                        if (ddx * ddx + ddz * ddz) < 0.36 then
                                            merged_idx = k
                                            break
                                        end
                                    end
                                    if merged_idx then
                                        local ek = pt_cand[merged_idx]
                                        ek.sum_w = ek.sum_w + w_rad
                                        ek.sum_wx = ek.sum_wx + ex * w_rad
                                        ek.sum_wz = ek.sum_wz + ez * w_rad
                                        ek.sum_cr = ek.sum_cr + cr * w_rad
                                        ek.sum_cg = ek.sum_cg + cg * w_rad
                                        ek.sum_cb = ek.sum_cb + cb * w_rad
                                        ek.sum_hl = ek.sum_hl + h_l * w_rad
                                        ek.sum_sl = ek.sum_sl + s_l * w_rad
                                        local inv_w = 1.0 / ek.sum_w
                                        ek.wx = ek.sum_wx * inv_w
                                        ek.wz = ek.sum_wz * inv_w
                                        ek.cr = ek.sum_cr * inv_w
                                        ek.cg = ek.sum_cg * inv_w
                                        ek.cb = ek.sum_cb * inv_w
                                        ek.h_l = ek.sum_hl * inv_w
                                        ek.s_l = ek.sum_sl * inv_w
                                        if eff_rad > ek.radius then ek.radius = eff_rad end
                                        ek.raw_str = math.min(1.25, math.sqrt(ek.raw_str * ek.raw_str + raw_str * raw_str * 0.55))
                                        local prev_score = ek.score
                                        ek.score = math.max(ek.score, score) + math.min(score, ek.score) * 0.15
                                        if is_flame then ek.is_flame = true end
                                        if score > prev_score then ek.ent = e end
                                        while merged_idx > 1 and pt_cand[merged_idx].score > pt_cand[merged_idx - 1].score do
                                            pt_cand[merged_idx], pt_cand[merged_idx - 1] = pt_cand[merged_idx - 1], pt_cand[merged_idx]
                                            merged_idx = merged_idx - 1
                                        end
                                    else
                                        local ins = #pt_cand + 1
                                        for k = 1, #pt_cand do
                                            if score > pt_cand[k].score then ins = k; break end
                                        end
                                        if ins <= 3 then
                                            cand_used = cand_used + 1
                                            local c = cand_pool[cand_used]
                                            if c == nil then c = {}; cand_pool[cand_used] = c end
                                            c.ent, c.wx, c.wz = e, ex, ez
                                            c.radius, c.raw_str = eff_rad, raw_str
                                            c.h_l, c.s_l, c.cr, c.cg, c.cb, c.is_flame, c.score = h_l, s_l, cr, cg, cb, is_flame, score
                                            c.sum_w = w_rad
                                            c.sum_wx, c.sum_wz = ex * w_rad, ez * w_rad
                                            c.sum_cr, c.sum_cg, c.sum_cb = cr * w_rad, cg * w_rad, cb * w_rad
                                            c.sum_hl, c.sum_sl = h_l * w_rad, s_l * w_rad
                                            for k = math.min(#pt_cand, 2), ins, -1 do pt_cand[k + 1] = pt_cand[k] end
                                            pt_cand[ins] = c
                                            if #pt_cand > 3 then pt_cand[4] = nil end
                                        end
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
        local vlen = math.sqrt(sum_wx * sum_wx + sum_wz * sum_wz)
        if sum_w > 0.06 and vlen > 0.02 then
            local coh = math.min(1.0, vlen / math.max(sum_w, 1e-4))
            nlc.wx = sum_wx / vlen
            nlc.wz = sum_wz / vlen
            nlc.presence = math.min(1.0, sum_w * 0.45) * (0.25 + 0.75 * coh)
            local avg_d = sum_dist_w / math.max(sum_w, 1e-4)
            nlc.stretch = 1.05 + math.min(avg_d, 1.5) * 0.35
        else
            nlc.presence = 0.0
        end
    else
        nlc.presence = 0.0
        nlc.ents = nil
        nlc.accum = 999.0
    end

    for i = cand_used + 1, #cand_pool do
        cand_pool[i].ent = nil
    end
    -- Temporal fade-in / fade-out slot tracking for Top-3 near-field point lights (zero pop on rank swap or extinguish!)
    local pt_slots = nlc.pt_slots
    for i = #pt_out, 1, -1 do pt_out[i] = nil end
    if #pt_cand > 0 or #pt_slots > 0 then
        local pt_damp = studio_light_init and has_dt and (not paused)
        local pt_alpha = pt_damp and (1.0 - math.exp(-dt_step * 6.5)) or 1.0
        local pos_alpha = pt_damp and (1.0 - math.exp(-dt_step * 28.0)) or 1.0
        for i = 1, #pt_slots do
            pt_slots[i].target = 0.0
        end
        for i = 1, #pt_cand do
            local c = pt_cand[i]
            local matched = nil
            for j = 1, #pt_slots do
                if pt_slots[j].ent == c.ent then
                    matched = pt_slots[j]
                    break
                end
            end
            if matched then
                local dxp, dzp = c.wx - matched.wx, c.wz - matched.wz
                if pt_damp and (dxp * dxp + dzp * dzp) < 16.0 then
                    matched.wx = matched.wx + dxp * pos_alpha
                    matched.wz = matched.wz + dzp * pos_alpha
                else
                    matched.wx = c.wx
                    matched.wz = c.wz
                end
                matched.radius   = matched.radius + (c.radius - matched.radius) * pt_alpha
                matched.target   = c.raw_str
                matched.h_l      = c.h_l
                matched.s_l      = c.s_l
                matched.cr       = c.cr
                matched.cg       = c.cg
                matched.cb       = c.cb
                matched.is_flame = c.is_flame
                matched.score    = c.score
            elseif #pt_slots < 6 then
                pt_slots[#pt_slots + 1] = {
                    ent      = c.ent,
                    wx       = c.wx,
                    wz       = c.wz,
                    radius   = c.radius,
                    weight   = pt_damp and 0.0 or c.raw_str,
                    target   = c.raw_str,
                    h_l      = c.h_l,
                    s_l      = c.s_l,
                    cr       = c.cr,
                    cg       = c.cg,
                    cb       = c.cb,
                    is_flame = c.is_flame,
                    seed     = ((c.wx * 1.37 + c.wz * 2.13) % 6.28318),
                    score    = c.score,
                }
            end
        end
        local kept_slots = nlc._kept_slots
        for i = #kept_slots, 1, -1 do kept_slots[i] = nil end
        for i = 1, #pt_slots do
            local sl = pt_slots[i]
            if pt_damp then
                sl.weight = sl.weight + (sl.target - sl.weight) * pt_alpha
            else
                sl.weight = sl.target
            end
            if sl.target > 0.001 or sl.weight > 0.01 then
                kept_slots[#kept_slots + 1] = sl
            end
        end
        if #kept_slots > 1 then
            table.sort(kept_slots, CompareKeptPointSlots)
        end
        for i = 1, math.min(#kept_slots, 3) do
            local sl = kept_slots[i]
            if sl.weight > 0.008 then
                local out_wx, out_wz = sl.wx, sl.wz
                local out_rad, out_str = sl.radius, sl.weight
                if sl.is_flame and (not paused) then
                    local ph = (sl.seed or 0.0) + studio_wind_clock
                    local f1 = math.sin(ph * 5.3) * 0.62 + math.sin(ph * 8.9 + 1.37) * 0.38
                    local f2 = math.cos(ph * 4.7 + 0.82) * 0.60 + math.sin(ph * 7.6 + 2.15) * 0.40
                    out_wx  = out_wx + f1 * 0.022
                    out_wz  = out_wz + f2 * 0.022
                    out_str = out_str * (1.0 + f1 * 0.035)
                    out_rad = out_rad * (1.0 + f2 * 0.015)
                end
                pt_out_count = pt_out_count + 1
                local oi = pt_out_count
                local out = pt_out_pool[oi]
                if out == nil then out = {}; pt_out_pool[oi] = out end
                pt_out[oi] = out
                out.wx, out.wz, out.radius, out.strength = out_wx, out_wz, out_rad, out_str
                out.h_l, out.s_l, out.cr, out.cg, out.cb = sl.h_l or 1.40, sl.s_l or 0.35, sl.cr or 1.00, sl.cg or 0.76, sl.cb or 0.44
                out.is_flash = nil
            end
        end
        for i = 1, #kept_slots do pt_slots[i] = kept_slots[i] end
        for i = #pt_slots, #kept_slots + 1, -1 do pt_slots[i] = nil end
    end
    -- v2.9.5-E Transient Flash-Light Shadows (lightning / explosions / spell bursts: instant attack, smooth 1s decay!)
    do
        local fl_on = (current_visual_preset ~= 0) and (not IsExternalBcasActive())
            and (ClampTuneValue("shadow_flash_lights", tn_cur.shadow_flash_lights) > 0.5)
        nlc.flash_enabled = fl_on
        local fslots = nlc.flash_slots
        if type(fslots) == "table" and #fslots > 0 then
            if not fl_on then
                nlc.flash_slots = {}
            else
                local kept_count = 0
                for i = 1, #fslots do
                    local fs = fslots[i]
                    if has_dt and not paused then
                        fs.elapsed = (fs.elapsed or 0.0) + dt_step
                    end
                    local dur = (fs.duration and fs.duration > 0.05) and fs.duration or 1.0
                    local t = (fs.elapsed or 0.0) / dur
                    if t < 1.0 then
                        kept_count = kept_count + 1
                        fslots[kept_count] = fs
                        local inv = 1.0 - t
                        local fstr = (fs.peak_str or 0.85) * inv * inv
                        if fstr > 0.015 then
                            pt_out_count = pt_out_count + 1
                            local oi = pt_out_count
                            local out = pt_out_pool[oi]
                            if out == nil then out = {}; pt_out_pool[oi] = out end
                            pt_out[oi] = out
                            out.wx, out.wz, out.radius, out.strength = fs.wx, fs.wz, fs.radius, fstr
                            out.h_l, out.s_l, out.cr, out.cg, out.cb = 6.00, 0.85, 0.86, 0.94, 1.00
                            out.is_flash = true
                        end
                    end
                end
                for i = #fslots, kept_count + 1, -1 do fslots[i] = nil end
                nlc.flash_slots = fslots
                if #pt_out > 3 then
                    table.sort(pt_out, ComparePointLights)
                    while #pt_out > 3 do pt_out[#pt_out] = nil end
                end
            end
        end
    end
    nlc.point_lights = pt_out

    -- Weather/Season Dynamic Attenuation + Moon / Dusk Blends
    -- Note: astronomical declination already drives seasonal altitude; season_mult stays subtle (+-10%).
    local tgt_weather_mult = 1.0
    local tgt_season_mult  = 1.0
    local tgt_moon_blend   = 0.0
    local tgt_dusk_blend   = 0.0
    do
        local sw_lvl = (current_visual_preset ~= 0 and not IsExternalBcasActive())
            and ClampTuneValue("shadow_weather", tn_cur.shadow_weather) or 0.0
        if not is_cave and wstate then
            local ph = wstate.phase or "day"
            if ph == "night" then
                tgt_moon_blend = HS_M2.GetMoonPhaseFactor(wstate)
            elseif ph == "dusk" then
                tgt_dusk_blend = 1.0
            end
            if sw_lvl > 0.001 then
                local precip = wstate.precipitation
                if precip == "rain" or precip == "snow" then
                    tgt_weather_mult = math.max(0.15, 1.0 - 0.45 * sw_lvl)
                end
                local seas = wstate.season
                if seas == "winter" then
                    tgt_season_mult = math.max(0.75, 1.0 - 0.10 * sw_lvl)
                elseif seas == "summer" then
                    tgt_season_mult = math.min(1.20, 1.0 + 0.10 * sw_lvl)
                end
            end
        end
    end

    -- Decoupled directional track in M2 4-channel mode: campfires NEVER twist Sun or Moon direction!
    local pt_decoupled = has_pl_ex and allow_night_light
        and (ClampTuneValue("shadow_point_lights", tn_cur.shadow_point_lights) > 0.5)
    local lx, lz = tgt_sun_wx, tgt_sun_wz
    local tgt_eff_stretch = tgt_stretch
    local tgt_eff_soft = tgt_soft_mult
    local mix_w = Smoothstep01(tgt_day)
    local nl_w = (1.0 - mix_w) * (nlc.presence > 0.01 and 1.0 or 0.0)
    if pt_decoupled then
        if tgt_dir_gate <= 0.005 and nlc.presence > 0.01 then
            -- New moon / cave (dir channel OFF): steer theta_cam toward firelight for 3D sprite relief
            lx, lz = nlc.wx, nlc.wz
            tgt_eff_stretch = nlc.stretch
        end
    else
        lx = tgt_sun_wx * mix_w + nlc.wx * nl_w
        lz = tgt_sun_wz * mix_w + nlc.wz * nl_w
        local llen = math.sqrt(lx * lx + lz * lz)
        if llen > 1e-4 then
            lx, lz = lx / llen, lz / llen
        else
            lx, lz = tgt_sun_wx, tgt_sun_wz
        end
        if nl_w > 0.001 then
            tgt_eff_stretch = tgt_stretch * mix_w + nlc.stretch * (1.0 - mix_w)
        end
        tgt_eff_soft = tgt_soft_mult * mix_w + 1.40 * (1.0 - mix_w)
    end
    local tgt_eff_presence = math.max(tgt_day, nlc.presence)

    -- Frame-rate-independent exponential damping across ALL geometric & photometric sundial attributes!
    local sm = (type(smooth_lvl) == "number") and smooth_lvl or 0.65
    if sm < 0.0 then sm = 0.0 elseif sm > 1.0 then sm = 1.0 end
    local use_damp = studio_light_init and has_dt and (not paused)
    local dark_phase_flip = (st.last_dir_phase ~= nil and st.last_dir_phase ~= cur_phase)
        and ((st.sun_energy or 0.0) < 0.005) and (tgt_sun_energy < 0.02)
    st.last_dir_phase = cur_phase

    if use_damp then
        local night_boost = (tgt_dir_gate < 0.25 and nlc.presence > 0.01) and 2.2 or 0.0
        local rate = 2.2 + night_boost + (1.0 - sm) * (1.0 - sm) * 20.0
        local a = 1.0 - math.exp(-dt_step * rate)
        if dark_phase_flip then
            -- Sunrise / moonrise across dark horizon: snap direction to East while energy is ~0 (no 180 deg sweep!)
            st.sun_wx  = lx
            st.sun_wz  = lz
            st.stretch = tgt_eff_stretch
        else
            local cur_ang = math.atan2(st.sun_wz, st.sun_wx)
            local tgt_ang = math.atan2(lz, lx)
            local dang = math.atan2(math.sin(tgt_ang - cur_ang), math.cos(tgt_ang - cur_ang))
            local new_ang = cur_ang + dang * a
            st.sun_wx  = math.cos(new_ang)
            st.sun_wz  = math.sin(new_ang)
            st.stretch = st.stretch + (tgt_eff_stretch - st.stretch) * a
        end
        st.day_factor       = st.day_factor + (tgt_day - st.day_factor) * a
        st.eff_presence     = st.eff_presence + (tgt_eff_presence - st.eff_presence) * a
        st.soft_mult        = st.soft_mult + (tgt_eff_soft - st.soft_mult) * a
        st.sun_energy       = (st.sun_energy or 0.0) + (tgt_sun_energy - (st.sun_energy or 0.0)) * a
        st.dir_gate         = (st.dir_gate or 0.0) + (tgt_dir_gate - (st.dir_gate or 0.0)) * a
        st.sun_factor       = (st.sun_factor or 0.0) + (tgt_sun_factor - (st.sun_factor or 0.0)) * a
        st.d_eff_ratio      = (st.d_eff_ratio or 0.0) + (tgt_d_eff_ratio - (st.d_eff_ratio or 0.0)) * a
        st.sin_theta        = (st.sin_theta or 0.809) + (tgt_sin_theta - (st.sin_theta or 0.809)) * a
        local wa = 1.0 - math.exp(-dt_step * 3.0)
        st.sun_r            = (st.sun_r or 1.00) + (tgt_sun_r - (st.sun_r or 1.00)) * wa
        st.sun_g            = (st.sun_g or 0.97) + (tgt_sun_g - (st.sun_g or 0.97)) * wa
        st.sun_b            = (st.sun_b or 0.92) + (tgt_sun_b - (st.sun_b or 0.92)) * wa
        st.amb_r            = (st.amb_r or 0.26) + (tgt_amb_r - (st.amb_r or 0.26)) * wa
        st.amb_g            = (st.amb_g or 0.36) + (tgt_amb_g - (st.amb_g or 0.36)) * wa
        st.amb_b            = (st.amb_b or 0.56) + (tgt_amb_b - (st.amb_b or 0.56)) * wa
        st.canopy_time_mult = (st.canopy_time_mult or 1.0) + (tgt_canopy_time - (st.canopy_time_mult or 1.0)) * wa
        st.weather_mult     = (st.weather_mult or 1.0) + (tgt_weather_mult - (st.weather_mult or 1.0)) * wa
        st.season_mult      = (st.season_mult or 1.0) + (tgt_season_mult - (st.season_mult or 1.0)) * wa
        st.moon_blend       = (st.moon_blend or 0.0) + (tgt_moon_blend - (st.moon_blend or 0.0)) * wa
        st.dusk_blend       = (st.dusk_blend or 0.0) + (tgt_dusk_blend - (st.dusk_blend or 0.0)) * wa
    else
        st.sun_wx           = lx
        st.sun_wz           = lz
        st.stretch          = tgt_eff_stretch
        st.day_factor       = tgt_day
        st.eff_presence     = tgt_eff_presence
        st.soft_mult        = tgt_eff_soft
        st.sun_r            = tgt_sun_r
        st.sun_g            = tgt_sun_g
        st.sun_b            = tgt_sun_b
        st.amb_r            = tgt_amb_r
        st.amb_g            = tgt_amb_g
        st.amb_b            = tgt_amb_b
        st.sun_energy       = tgt_sun_energy
        st.dir_gate         = tgt_dir_gate
        st.sun_factor       = tgt_sun_factor
        st.canopy_time_mult = tgt_canopy_time
        st.d_eff_ratio      = tgt_d_eff_ratio
        st.sin_theta        = tgt_sin_theta
        st.weather_mult     = tgt_weather_mult
        st.season_mult      = tgt_season_mult
        st.moon_blend       = tgt_moon_blend
        st.dusk_blend       = tgt_dusk_blend
        studio_light_init   = true
    end
    st.env_shadow_mult = (st.weather_mult or 1.0) * (st.season_mult or 1.0)

    -- Project damped light vector into camera-space azimuth theta_cam (shortest-arc damped for silky Q/E rotation!)
    local tgt_theta = 0.785
    local cam = rawget(GLOBAL, "TheCamera")
    if cam then
        local rx, rz, bx, bz = HS_M2.ResolveCameraAxes(cam)
        if rx and rz and bx and bz then
            local cx = st.sun_wx * rx + st.sun_wz * rz
            local cf = st.sun_wx * bx + st.sun_wz * bz
            tgt_theta = math.atan2(cf, cx)
        end
    end
    if use_damp then
        local cam_rate = (2.2 + (1.0 - sm) * (1.0 - sm) * 20.0) * 1.65
        local ac = 1.0 - math.exp(-dt_step * cam_rate)
        local dth = math.atan2(math.sin(tgt_theta - st.theta_cam), math.cos(tgt_theta - st.theta_cam))
        st.theta_cam = st.theta_cam + dth * ac
    else
        st.theta_cam = tgt_theta
    end

    st.shad_wx  = -st.sun_wx
    st.shad_wz  = -st.sun_wz
    local st_clamped = math.max(0.0, math.min(1.0, st.sin_theta or 0.6))
    st.elev_rad = math.asin(st_clamped)
    st.sun_u    = math.max(0.05, math.min(0.95, 0.5 + math.cos(st.theta_cam) * 0.36))
    st.sun_v    = math.max(0.05, math.min(0.65, 0.20 + math.sin(st.theta_cam) * 0.14))
    st.sun_sx   = st.sun_u
    st.sun_sy   = st.sun_v
    st.sun_elev = st.elev_rad
    return st
end

local function HasNativeWorldStudio()
    return type(rawget(GLOBAL, "HyperSmooth_SetWorldStudio")) == "function"
end

local function SyncBloomSamplerResolution(pp)
    if not (pp and type(pp.SetBloomSamplerParams) == "function") then return end
    local SS = rawget(GLOBAL, "SamplerSizes")
    local SCM = rawget(GLOBAL, "SamplerColourMode")
    if not (SS and SCM) then return end
    -- Klei's BuildBloomShader allocates BloomSampler at 0.25x to match BlurH/BlurV (0.25x),
    -- and PostProcessor::SetBloomSamplerParams only takes effect during AddModShadersInit.
    -- Keep exact 0.25x for Preset 0 (Vanilla Pure), pure-Lua mode, and v2.9.0+ WorldShadowEngine FBO
    -- so vanilla Magiluminescence/torches/fireflies stay 100% bit-for-bit stock even after live preset switches!
    -- Only legacy v1 non-FBO DLL shadows (pre-v2.9.0) ever resize BloomSampler above 0.25x.
    local want_scale = 0.25
    if current_visual_preset ~= 0 and (not IsExternalBcasActive()) and HasNativeWorldStudio() then
        local v2_on = (studio_light_state.world_shadow_v2_active == true)
            or (studio_light_state.world_shadow_v2_active == nil and type(rawget(GLOBAL, "HyperSmooth_SetShadowConfig")) == "function")
        if not v2_on then
            local tn = GetActiveVisTune()
            if ClampTuneValue("shadow_density", tn.shadow_density) > 0.001 then
                want_scale = (ClampTuneValue("shadow_hd", tn.shadow_hd) > 0.5) and 1.0 or 0.5
            end
        end
    end
    if studio_bloom_sampler_scale ~= want_scale then
        studio_bloom_sampler_scale = want_scale
        pcall(pp.SetBloomSamplerParams, pp, SS.Relative, want_scale, want_scale, SCM.RGB)
    end
end

-- Zero-allocation independent World/ColourCube/Lighting/3D-Relief/Ocean/Shadow Shader uniform sync:
-- When all strengths are 0.0 -> bit-for-bit identical vanilla fragment output!
local hs_native_van_synced = false
local hs_last_clip_en = nil
local hs_last_clip_safe = nil
local static_bridge_gen = 1
local static_setter_pushed = 0
local static_setter_skipped = 0
local static_anim_cache = {}
local static_detail_cache = {}
local static_combat_cache = {}
local static_ocean_cache = {}
local static_water_refl_cache = {}
local function InvalidateStaticBridgeCache()
    static_bridge_gen = static_bridge_gen + 1
end
local function PushStaticBridgeTuple(cache, fn, argc, a1, a2, a3, a4, a5, a6)
    if type(fn) ~= "function" then return end
    local same = cache.valid
        and cache.gen == static_bridge_gen
        and cache.preset == current_visual_preset
        and cache.fn == fn
        and cache.argc == argc
        and cache.a1 == a1 and cache.a2 == a2 and cache.a3 == a3
        and cache.a4 == a4 and cache.a5 == a5 and cache.a6 == a6
    if same then
        static_setter_skipped = static_setter_skipped + 1
        return
    end
    local ok
    if argc == 2 then
        ok = pcall(fn, a1, a2)
    elseif argc == 3 then
        ok = pcall(fn, a1, a2, a3)
    elseif argc == 4 then
        ok = pcall(fn, a1, a2, a3, a4)
    else
        ok = pcall(fn, a1, a2, a3, a4, a5, a6)
    end
    if not ok then
        cache.valid = false
        return
    end
    cache.valid = true
    cache.gen = static_bridge_gen
    cache.preset = current_visual_preset
    cache.fn = fn
    cache.argc = argc
    cache.a1, cache.a2, cache.a3 = a1, a2, a3
    cache.a4, cache.a5, cache.a6 = a4, a5, a6
    static_setter_pushed = static_setter_pushed + 1
end
rawset(GLOBAL, "HyperSmooth_InvalidateStaticBridgeCache", InvalidateStaticBridgeCache)
rawset(GLOBAL, "HyperSmooth_GetStaticSetterStats", function()
    return static_setter_pushed, static_setter_skipped, static_bridge_gen
end)
local function PushHd2dEnvToNative(dt_step, precomputed_lst, tune_override)
    local fl = GetActiveVisualFlags()
    local tn = tune_override or GetActiveVisTune()
    local is_van = (current_visual_preset == 0)
    local skip_van_visual_sync = is_van and (dt_step ~= nil) and hs_native_van_synced
    if (not is_van) or dt_step == nil then
        hs_native_van_synced = false
    end

    local env_str_active = fl.env and ClampTuneValue("env_str", tn.env_str) or 0.0
    if not skip_van_visual_sync then
    local fnHd2d = rawget(GLOBAL, "HyperSmooth_SetHd2d")
    if type(fnHd2d) == "function" then
        local ao_str       = fl.ao and ClampTuneValue("ao_str", tn.ao_str) or 0.0
        local env_str      = env_str_active
        local dark_str     = fl.dark_clarity and ClampTuneValue("dark_str", tn.dark_str) or 0.0
        local light_dither = (fl.full_lm or (fl.cas and ClampTuneValue("dither", tn.dither) > 0.001)) and 1.0 or 0.0
        if ao_str <= 0.001 and env_str <= 0.001 and dark_str <= 0.001 and light_dither <= 0.001 then
            hd2d_smooth_wetness = 0.0
            pcall(fnHd2d, 0.0, 0.0, 0.0, 0.70, 0.707, 0.707, 0.0, -1.0, 1.0, 0.94, 0.82, 0.0)
        else
            local target_wet = 0.0
            if env_str > 0.001 then
                local world = rawget(GLOBAL, "TheWorld")
                local state = world and world.state or nil
                local is_cave = world ~= nil and world.HasTag ~= nil and world:HasTag("cave") or false
                if not is_cave and state then
                    local raw_wet = type(state.wetness) == "number" and state.wetness or 0.0
                    local wet_from_moist = (raw_wet > 2.0) and math.min(1.0, (raw_wet - 2.0) / 58.0) or 0.0
                    if state.israining then
                        local rate = type(state.precipitationrate) == "number" and state.precipitationrate or 0.6
                        target_wet = math.min(1.0, math.max(0.35, rate, wet_from_moist))
                    else
                        target_wet = wet_from_moist
                    end
                end
            end
            if env_str <= 0.001 then
                hd2d_smooth_wetness = 0.0
            else
                local rate_k = (target_wet > hd2d_smooth_wetness) and 1.15 or 0.75
                local step = (type(dt_step) == "number" and dt_step > 0) and (1.0 - math.exp(-dt_step * rate_k)) or 1.0
                hd2d_smooth_wetness = hd2d_smooth_wetness + (target_wet - hd2d_smooth_wetness) * step
                if target_wet <= 0.001 and hd2d_smooth_wetness < 0.004 then
                    hd2d_smooth_wetness = 0.0
                end
            end
            pcall(fnHd2d, ao_str, env_str, dark_str, 0.70, 0.707, 0.707, light_dither, -1.0, 1.0, 0.94, 0.82, hd2d_smooth_wetness)
        end
    end

    -- v2.9.5-A Fluid Skeletal Animation (A1 Crossfade + A2 PCHIP Spline) & High-DPI Visual Detail (A3-1)
    do
        local fnAnimFluid = rawget(GLOBAL, "HyperSmooth_SetAnimFluid")
        if type(fnAnimFluid) == "function" then
            local sp_val = ClampTuneValue("anim_spline", tn.anim_spline)
            local xf_val = ClampTuneValue("anim_crossfade", tn.anim_crossfade)
            PushStaticBridgeTuple(static_anim_cache, fnAnimFluid, 2, sp_val, xf_val)
        end
        local fnDet = rawget(GLOBAL, "HyperSmooth_SetDetailParams")
        if type(fnDet) == "function" then
            if is_van or IsExternalBcasActive() then
                PushStaticBridgeTuple(static_detail_cache, fnDet, 4, 0.0, 0.0, 0.0, 0.0)
            else
                local gd = math.min(0.85, ClampTuneValue("ground_detail", tn.ground_detail))
                local sd = math.min(0.85, ClampTuneValue("sprite_detail", tn.sprite_detail))
                PushStaticBridgeTuple(static_detail_cache, fnDet, 4, gd, sd * 0.65, sd * 0.75, 0.0)
            end
        end
        local hf_on = (not is_van) and (ClampTuneValue("hitfeel_enabled", tn.hitfeel_enabled) > 0.5)
        local fnCombat = rawget(GLOBAL, "HyperSmooth_SetCombatConfig")
        if type(fnCombat) == "function" then
            PushStaticBridgeTuple(static_combat_cache, fnCombat, 6,
                hf_on,
                ClampTuneValue("hitfeel_hitstop", tn.hitfeel_hitstop),
                ClampTuneValue("hitfeel_recoil", tn.hitfeel_recoil),
                ClampTuneValue("hitfeel_flash", tn.hitfeel_flash),
                ClampTuneValue("hitfeel_vfx", tn.hitfeel_vfx),
                ClampTuneValue("hitfeel_campunch", tn.hitfeel_campunch))
        end
        if type(HS_VFX) == "table" and type(HS_VFX.ApplyConfig) == "function" then
            pcall(HS_VFX.ApplyConfig,
                is_van and 0.0 or ClampTuneValue("vfx_fire_embers", tn.vfx_fire_embers),
                is_van and 0.0 or ClampTuneValue("vfx_ambient_motes", tn.vfx_ambient_motes),
                is_van and 0.0 or ClampTuneValue("vfx_footsteps", tn.vfx_footsteps),
                hf_on,
                ClampTuneValue("hitfeel_vfx", tn.hitfeel_vfx))
        end
        local fnOcPbr = rawget(GLOBAL, "HyperSmooth_SetOceanPbr")
        if type(fnOcPbr) == "function" then
            if is_van or IsExternalBcasActive() then
                PushStaticBridgeTuple(static_ocean_cache, fnOcPbr, 4, 0.0, 0.0, 0.0, 0.0)
            else
                PushStaticBridgeTuple(static_ocean_cache, fnOcPbr, 4,
                    ClampTuneValue("ocean_pbr", tn.ocean_pbr),
                    ClampTuneValue("ocean_sky_refl", tn.ocean_sky_refl),
                    ClampTuneValue("ocean_sun_glow", tn.ocean_sun_glow),
                    ClampTuneValue("ocean_hide_waves", tn.ocean_hide_waves))
            end
        end
    end

    -- Native C++ World Studio Bus: 3D Entity Surface Lighting + Ocean Caustics + M2 4-Channel Physical ShadowMask FBO
    local fnWs   = rawget(GLOBAL, "HyperSmooth_SetWorldStudio")
    local fnSd   = rawget(GLOBAL, "HyperSmooth_SetShadowDyn")
    local fnSc   = rawget(GLOBAL, "HyperSmooth_SetShadowConfig")
    local fnPl   = rawget(GLOBAL, "HyperSmooth_SetPointLights")
    local fnPlEx = rawget(GLOBAL, "HyperSmooth_SetPointLightsEx")
    local fnSun  = rawget(GLOBAL, "HyperSmooth_SetSundialLighting")
    local fnWr   = rawget(GLOBAL, "HyperSmooth_SetWaterRefl")
    local gpu_canopy_active = false
    if type(fnWs) == "function" then
        if is_van or IsExternalBcasActive() then
            pcall(fnWs, 0.0, 0.5, 0.5, 0.5, 0.5, 0.785, 0.75, 0.0, 0.0, 0.92, 0.85, 0.85, -0.707, -0.707, 1.35, 0.0)
            if type(fnSd) == "function" then
                pcall(fnSd, studio_wind_clock, 0.0, 0.0, 1.0)
            end
            HS_M2.PushPointLights(fnPlEx, fnPl, 0.0, 1.0, nil)
            if type(fnSun) == "function" then
                pcall(fnSun, 1.00, 0.97, 0.92, 0.0, 0.26, 0.36, 0.56, 0.0, 0.0, 0.0)
            end
            if type(fnWr) == "function" then
                PushStaticBridgeTuple(static_water_refl_cache, fnWr, 3, 0.0, 0.55, 1.00)
            end
            local prev_v2 = studio_light_state.world_shadow_v2_active
            if type(fnSc) == "function" then
                local ok_sc, ws_ready, ws_failed = pcall(fnSc, 0.0, 1.15, 0.10, 0.14, 0.38, 1.0, 1.0, 0.0, 0.0, 0.0, 0.0, 0.68, 1.0, 0.0)
                studio_light_state.world_shadow_v2_active = ok_sc and (ws_ready == true) and (ws_failed ~= true)
            else
                studio_light_state.world_shadow_v2_active = false
            end
            HS_M2.SyncCanopyOccluders(dt_step, false)
            HS_M2.SyncGiPipeline(dt_step, true, nil)
            if prev_v2 ~= nil and prev_v2 ~= studio_light_state.world_shadow_v2_active then
                studio_light_state.world_shadow_v2_changed = true
            end
        else
            local sl_str = ClampTuneValue("surface_light", tn.surface_light)
            local sh_den = ClampTuneValue("shadow_density", tn.shadow_density)
            local sh_len = ClampTuneValue("shadow_length", tn.shadow_length)
            local gl_str = ClampTuneValue("glint_str", tn.glint_str)
            local allow_nl = (tn.shadow_night or 0) > 0.5
            local lst = precomputed_lst or ComputeWorldLightingState(allow_nl, dt_step, ClampTuneValue("shadow_smooth", tn.shadow_smooth))
            local has_pl_ex = (type(fnPlEx) == "function")
            local has_fn_pl = has_pl_ex or (type(fnPl) == "function")
            local has_sundial = (type(fnSun) == "function")
            local pt_on = has_fn_pl and allow_nl and (ClampTuneValue("shadow_point_lights", tn.shadow_point_lights) > 0.5)
            local pt_user_str = ClampTuneValue("shadow_point_strength", tn.shadow_point_strength)
            local sun_w = Smoothstep01(lst.day_factor or 0.0)
            local night_w = 1.0 - sun_w
            local dusk_pt = ClampTuneValue("shadow_dusk_point", tn.shadow_dusk_point)
            local dusk_scale = math.max(0.0, 1.0 + (dusk_pt - 1.0) * (lst.dusk_blend or 0.0))
            local eff_pt_scale
            if has_pl_ex then
                -- M2 4-channel physical radiance: campfires operate naturally across day/dusk/night!
                eff_pt_scale = pt_on and math.min(2.0, pt_user_str * dusk_scale) or 0.0
            else
                eff_pt_scale = pt_on and math.min(1.5, pt_user_str * night_w * dusk_scale) or 0.0
            end

            local pts = studio_nl_cache.point_lights
            local send_pts = studio_nl_cache.point_send_array
            local send_slots = studio_nl_cache.point_send_slots
            local send_count = 0
            local max_pt_str = 0.0
            local pt_cap = has_pl_ex and 2.0 or 1.0
            local pt_wet_need = (env_str_active > 0.001) and (hd2d_smooth_wetness > 0.005)
            local pt_send_needed = (sh_den > 0.001) or (sl_str > 0.001) or pt_wet_need
            if has_fn_pl and pt_send_needed and type(pts) == "table" then
                local shade_only_scale = (sh_den <= 0.001) and math.max(pt_user_str, 0.85) or 0.0
                for i = 1, math.min(#pts, 3) do
                    local p = pts[i]
                    local s
                    if p.is_flash then
                        s = (p.strength or 0.0) * math.max(pt_user_str, 0.75)
                    elseif pt_on and eff_pt_scale > 0.008 then
                        s = (p.strength or 0.0) * eff_pt_scale
                    elseif has_pl_ex and shade_only_scale > 0.008 then
                        s = (p.strength or 0.0) * shade_only_scale
                    else
                        s = 0.0
                    end
                    if s > 0.008 and (p.radius or 0.0) > 0.5 then
                        local clamped_s = math.min(pt_cap, s)
                        send_count = send_count + 1
                        local send_pt = send_slots[send_count]
                        send_pt.wx = p.wx
                        send_pt.wz = p.wz
                        send_pt.radius = p.radius
                        send_pt.strength = clamped_s
                        send_pt.h_l = p.h_l or 1.40
                        send_pt.s_l = p.s_l or 0.35
                        send_pt.cr = p.cr or 1.00
                        send_pt.cg = p.cg or 0.76
                        send_pt.cb = p.cb or 0.44
                        send_pts[send_count] = send_pt
                        if clamped_s > max_pt_str then max_pt_str = clamped_s end
                    end
                end
            end
            for i = send_count + 1, 3 do send_pts[i] = nil end

            -- M2 Sundial Radiance vs Legacy Single-Channel Handoff:
            -- When HyperSmooth_SetSundialLighting is active, pass base user shadow_density (d0) and horizon-gated
            -- dirStrength (1.0 when sun/moon up, 0.0 at new moon/cave) so M_ground applies E_sun/(E_sun+E_amb) ONCE
            -- without double-fading dusk shadows or starving night campfire shadows!
            local env_mult = lst.env_shadow_mult or 1.0
            local sun_energy_eff = (lst.sun_energy or 0.0) * env_mult
            local dir_str, dir_active, eff_den
            if has_sundial then
                dir_str = math.max(0.0, math.min(1.0, lst.dir_gate or 0.0))
                dir_active = (dir_str > 0.005) and (sun_energy_eff > 0.001)
                eff_den = (sh_den > 0.001) and sh_den or 0.0
            else
                local sun_eff = sun_w * env_mult
                dir_str = pt_on and math.min(1.0, sun_eff) or math.min(1.0, env_mult)
                local shad_presence = pt_on and math.max(sun_eff, max_pt_str) or ((lst.eff_presence or 0.0) * env_mult)
                if pt_on then
                    dir_active = (dir_str > 0.005)
                else
                    dir_active = (((lst.eff_presence or 0.0) * env_mult) > 0.005)
                end
                eff_den = (sh_den > 0.001) and math.min(1.0, sh_den * shad_presence) or 0.0
            end
            local proj_on = (sh_den > 0.001 and dir_active) and 1.0 or 0.0
            local eff_stretch = math.max(0.20, math.min(2.97, (lst.stretch or 0.69) * sh_len))
            local eff_soft = math.max(0.00, math.min(2.00, ClampTuneValue("shadow_soft", tn.shadow_soft)))
            pcall(fnWs,
                sl_str,
                ClampTuneValue("shade_warm", tn.shade_warm),
                ClampTuneValue("shade_contrast", tn.shade_contrast),
                ClampTuneValue("shade_cool", tn.shade_cool),
                ClampTuneValue("shade_dark", tn.shade_dark),
                lst.theta_cam,
                lst.elev_rad,
                lst.eff_presence,
                gl_str,
                ClampTuneValue("glint_density", tn.glint_density),
                ClampTuneValue("glint_grain", tn.glint_grain),
                ClampTuneValue("glint_soft", tn.glint_soft),
                lst.shad_wx,
                lst.shad_wz,
                eff_stretch,
                proj_on)
            if type(fnSd) == "function" then
                pcall(fnSd,
                    studio_wind_clock,
                    ClampTuneValue("shadow_sway", tn.shadow_sway),
                    ClampTuneValue("shadow_fade", tn.shadow_fade),
                    lst.soft_mult or 1.0)
            end
            local prev_v2 = studio_light_state.world_shadow_v2_active
            if type(fnSc) == "function" then
                local cam_x, cam_z, cam_rx, cam_rz = 0.0, 0.0, 0.0, 0.0
                local cam = rawget(GLOBAL, "TheCamera")
                if cam then
                    local cp = cam.currentpos
                    if cp and type(cp.x) == "number" and type(cp.z) == "number" then
                        cam_x, cam_z = cp.x, cp.z
                    end
                    local rx, rz = HS_M2.ResolveCameraAxes(cam)
                    if rx and rz then
                        cam_rx, cam_rz = rx, rz
                    end
                end
                local sh_tr = ClampTuneValue("shadow_tint_r", tn.shadow_tint_r)
                local sh_tg = ClampTuneValue("shadow_tint_g", tn.shadow_tint_g)
                local sh_tb = ClampTuneValue("shadow_tint_b", tn.shadow_tint_b)
                local moon_b = ClampTuneValue("shadow_moon_blue", tn.shadow_moon_blue) * (lst.moon_blend or 0.0)
                if moon_b > 0.001 then
                    sh_tr = sh_tr + (0.10 - sh_tr) * moon_b
                    sh_tg = sh_tg + (0.15 - sh_tg) * moon_b
                    sh_tb = sh_tb + (0.30 - sh_tb) * moon_b
                end
                local ok_sc, ws_ready, ws_failed = pcall(fnSc,
                    eff_den,
                    eff_soft,
                    sh_tr,
                    sh_tg,
                    sh_tb,
                    ClampTuneValue("shadow_hd", tn.shadow_hd),
                    ClampTuneValue("shadow_skip_nightmare", tn.shadow_skip_nightmare),
                    cam_x, cam_z, cam_rx, cam_rz,
                    ClampTuneValue("shadow_entity_recv", tn.shadow_entity_recv),
                    ClampTuneValue("shadow_oval_keep", tn.shadow_oval_keep),
                    ClampTuneValue("shadow_min_height", tn.shadow_min_height))
                studio_light_state.world_shadow_v2_active = ok_sc and (ws_ready == true) and (ws_failed ~= true)
            else
                studio_light_state.world_shadow_v2_active = false
            end
            if has_fn_pl then
                HS_M2.PushPointLights(fnPlEx, fnPl, dir_str, sh_len, send_pts)
            end
            local canopy_val = ClampTuneValue("vol_canopy_shade", tn.vol_canopy_shade)
            local canopy_eff = (sh_den > 0.001) and (canopy_val * (lst.canopy_time_mult or 0.0)) or 0.0
            if has_sundial then
                local sun_factor_eff = math.max(0.0, math.min(1.0, (lst.sun_factor or 0.0) * (lst.weather_mult or 1.0)))
                local dapple_str = (canopy_eff > 0.001 and sun_factor_eff > 0.001) and 0.55 or 0.0
                pcall(fnSun,
                    lst.sun_r or 1.00, lst.sun_g or 0.97, lst.sun_b or 0.92,
                    sun_energy_eff,
                    lst.amb_r or 0.26, lst.amb_g or 0.36, lst.amb_b or 0.56,
                    canopy_eff,
                    dapple_str,
                    sun_factor_eff)
            end
            -- Exact double-darkening gate matching native CompositeGroundQuad:
            -- GPU Canopy Soft Occlusion runs iff world_shadow_v2_active && shadow_density > 0.001 && canopyStrength > 0.001
            gpu_canopy_active = has_sundial
                and (studio_light_state.world_shadow_v2_active == true)
                and (sh_den > 0.001)
                and (canopy_val > 0.001)
            HS_M2.SyncCanopyOccluders(dt_step, gpu_canopy_active and (canopy_eff > 0.001))
            HS_M2.SyncGiPipeline(dt_step, false, tn)
            if type(fnWr) == "function" then
                PushStaticBridgeTuple(static_water_refl_cache, fnWr, 3,
                    ClampTuneValue("water_refl_str", tn.water_refl_str),
                    ClampTuneValue("water_refl_ripple", tn.water_refl_ripple),
                    1.00)
            end
            if prev_v2 ~= nil and prev_v2 ~= studio_light_state.world_shadow_v2_active then
                studio_light_state.world_shadow_v2_changed = true
            end
        end
    end

    if type(HS_VOLLIGHT) == "table" and type(HS_VOLLIGHT.ApplyConfig) == "function" then
        pcall(HS_VOLLIGHT.ApplyConfig,
            is_van and 0.0 or ClampTuneValue("vol_lightrays", tn.vol_lightrays),
            is_van and 0.0 or ClampTuneValue("vol_cloud_shade", tn.vol_cloud_shade),
            is_van and 0.0 or ClampTuneValue("vol_canopy_shade", tn.vol_canopy_shade),
            is_van and 0.0 or ClampTuneValue("vol_edge_fog", tn.vol_edge_fog),
            is_van and 0.0 or ClampTuneValue("vol_ground_fog", tn.vol_ground_fog),
            is_van and 0 or ClampTuneValue("vol_lightrays_everywhere", tn.vol_lightrays_everywhere),
            gpu_canopy_active)
    end

    -- M4 True Tag-Whitelisted Foliage Wind-Sway & Player-Walk Wake (48m radius / 512 anchors aligned w/ kShadowHalfExtent!)
    local fnWf = rawget(GLOBAL, "HyperSmooth_SetWindField")
    local fnFa = rawget(GLOBAL, "HyperSmooth_SetFoliageAnchors")
    if type(fnWf) == "function" then
        local wind_on = (not is_van) and (not IsExternalBcasActive()) and (ClampTuneValue("wind_sway_enabled", tn.wind_sway_enabled) > 0.5)
        local sway_amp = wind_on and ClampTuneValue("wind_sway_strength", tn.wind_sway_strength) or 0.0
        local wake_amp = wind_on and ClampTuneValue("wind_wake_strength", tn.wind_wake_strength) or 0.0
        if sway_amp <= 0.001 and wake_amp <= 0.001 then
            pcall(fnWf, studio_wind_clock, 0.0, 0.0, 0.0, 0.0, false)
            if type(fnFa) == "function" and HS_CFG.foliage_cache.last_cnt > 0 then
                HS_CFG.foliage_cache.last_cnt = 0
                HS_CFG.foliage_cache.accum = 999.0
                pcall(fnFa, 0)
            end
        else
            local player = rawget(GLOBAL, "ThePlayer")
            local px, pz, has_p = 0.0, 0.0, false
            if player and player.Transform then
                local ok_p, x, _, z = pcall(player.Transform.GetWorldPosition, player.Transform)
                if ok_p and type(x) == "number" and type(z) == "number" then
                    px, pz, has_p = x, z, true
                end
            end
            pcall(fnWf, studio_wind_clock, sway_amp, wake_amp, px, pz, has_p)
            if type(fnFa) == "function" and not has_p and HS_CFG.foliage_cache.last_cnt > 0 then
                HS_CFG.foliage_cache.last_cnt = 0
                HS_CFG.foliage_cache.accum = 999.0
                pcall(fnFa, 0)
            end
            if type(fnFa) == "function" and has_p then
                local fc = HS_CFG.foliage_cache
                local dt_num = (type(dt_step) == "number" and dt_step > 0 and dt_step < 0.5) and dt_step or 999.0
                fc.accum = (fc.accum or 999.0) + dt_num
                if fc.accum >= 0.40 then
                    fc.accum = 0.08 -- Stagger phase off canopy & point-light scans so FindEntities never stack!
                    local sim = rawget(GLOBAL, "TheSim")
                    local args = fc.args_staging or {}
                    local cnt = 0
                    local ok_f, ents = false, nil
                    if sim and sim.FindEntities then
                        ok_f, ents = pcall(sim.FindEntities, sim, px, 0, pz, 48, nil, HS_CFG.FOLIAGE_CANT_TAGS, HS_CFG.FOLIAGE_ONEOF_TAGS)
                    end
                    if ok_f and type(ents) == "table" then
                        for i = 1, #ents do
                            local e = ents[i]
                            if e and e ~= player and e.Transform and e.HasTag and (not e.IsValid or e:IsValid()) then
                                -- Farm plants bake a grounded soil01 mound and must keep their native breeze clip.
                                local rigid = e:HasTag("farm_plant") or e:HasTag("plantedsoil")
                                if not rigid then
                                    local cls = 0
                                    if e:HasTag("tree") and not e:HasTag("stump") and not e:HasTag("burnt") then
                                        cls = 2
                                    elseif e:HasTag("sapling") or e:HasTag("bush") then
                                        cls = 3
                                    elseif e:HasTag("plant") or e:HasTag("flower")
                                        or e:HasTag("reeds") or e:HasTag("grass") or e:HasTag("lichen") then
                                        cls = 1
                                    end
                                    if cls > 0 then
                                        -- Defensive check for wrapped FindEntities implementations that ignore cant-tags.
                                        local cant_match = e:HasTag("FX") or e:HasTag("DECOR") or e:HasTag("INLIMBO") or e:HasTag("NOCLICK")
                                            or e:HasTag("structure") or e:HasTag("wall") or e:HasTag("player") or e:HasTag("character")
                                            or e:HasTag("chest") or e:HasTag("heavy") or e:HasTag("locomotor") or e:HasTag("monster")
                                            or e:HasTag("animal") or e:HasTag("bird") or e:HasTag("insect") or e:HasTag("epic") or e:HasTag("boat")
                                        if not cant_match then
                                            local ok_ep, ex, _, ez = pcall(e.Transform.GetWorldPosition, e.Transform)
                                            if ok_ep and type(ex) == "number" and type(ez) == "number" then
                                                cnt = cnt + 1
                                                local base = (cnt - 1) * 3
                                                args[base + 1], args[base + 2], args[base + 3] = ex, ez, cls
                                                if cnt >= 512 then break end
                                            end
                                        end
                                    end
                                end
                            end
                        end
                        local old_args = fc.args_buf or {}
                        fc.args_buf, fc.args_staging = args, old_args
                        fc.last_cnt = cnt
                        local unpack_fn = rawget(GLOBAL, "unpack")
                        if cnt > 0 and type(unpack_fn) == "function" then
                            pcall(fnFa, cnt, unpack_fn(args, 1, cnt * 3))
                        else
                            pcall(fnFa, 0)
                        end
                    end
                end
            end
        end
    end
    if is_van then
        hs_native_van_synced = true
    end
    end -- if not skip_van_visual_sync

    -- M2 Safe Dual-Monitor Cursor Lock sync (auto-unlocks on Pause / Console / Chat / Modal Menus!)
    local fnClip = rawget(GLOBAL, "HyperSmooth_SetClipCursor")
    if type(fnClip) == "function" then
        local clip_en = (HS_CFG.clip_cursor == true)
        local safe_clip = false
        if clip_en then
            local player = rawget(GLOBAL, "ThePlayer")
            local hud = player and player.HUD or nil
            local fe = rawget(GLOBAL, "TheFrontEnd")
            local paused_now = IsGamePausedSafe()
            local console_open = false
            local modal_open = false
            if fe then
                if type(fe.IsConsoleOpen) == "function" then
                    local ok_c, co = pcall(fe.IsConsoleOpen, fe)
                    if ok_c and co then console_open = true end
                end
                if type(fe.GetActiveScreen) == "function" then
                    local ok_s, scr = pcall(fe.GetActiveScreen, fe)
                    if ok_s and scr then
                        local sn = type(scr.name) == "string" and scr.name or ""
                        if sn ~= "HUD" and sn ~= "PlayerHud" and sn ~= "" then
                            modal_open = true
                        end
                    end
                end
            end
            if hud and type(hud.IsChatInputScreenOpen) == "function" then
                local ok_ch, ch = pcall(hud.IsChatInputScreenOpen, hud)
                if ok_ch and ch then modal_open = true end
            end
            safe_clip = (player ~= nil) and (hud ~= nil) and (not paused_now) and (not console_open) and (not modal_open)
        end
        if dt_step == nil or hs_last_clip_en ~= clip_en or hs_last_clip_safe ~= safe_clip then
            hs_last_clip_en = clip_en
            hs_last_clip_safe = safe_clip
            pcall(fnClip, clip_en, safe_clip)
        end
    end
end

local last_gpu_clarity_on = nil

local function IsGpuClarityActive()
    local fnClarSt = rawget(GLOBAL, "HyperSmooth_GetClarityStats")
    if type(fnClarSt) == "function" then
        local okC, cg, csup, cact = pcall(fnClarSt)
        if okC and (cact == true or (csup == true and type(cg) == "number" and cg >= 2)) then
            return true
        end
    end
    return false
end

local function ApplyVisualPostProcess(precomputed_lst)
    local pp = rawget(GLOBAL, "PostProcessor")
    local ppe = rawget(GLOBAL, "PostProcessorEffects")
    local uv = rawget(GLOBAL, "UniformVariables")
    HS_VF.ApplyVanillaFilters()
    if not (visual_shaders_ready and pp and ppe and uv) then
        return
    end
    -- Auto-yield post-processing when standalone DST-BCAS-Studio is co-loaded (prevents double-sharpen/bloom!)
    if IsExternalBcasActive() then
        RefreshAllShadowCreatureExclusions()
        if ppe.HS_VisualFinal ~= nil then
            pcall(pp.EnablePostProcessEffect, pp, ppe.HS_VisualFinal, false)
        end
        if ppe.HS_Bloom ~= nil then
            pcall(pp.EnablePostProcessEffect, pp, ppe.HS_Bloom, false)
        end
        return
    end

    local fl = GetActiveVisualFlags()
    local tn = GetActiveVisTune()
    local is_van = (current_visual_preset == 0)

    local allow_nl = (tn.shadow_night or 0) > 0.5
    local lst = precomputed_lst or ComputeWorldLightingState(allow_nl, nil, ClampTuneValue("shadow_smooth", tn.shadow_smooth))
    SyncBloomSamplerResolution(pp)
    RefreshAllShadowCreatureExclusions()

    -- 1. 100% parameter-driven Multi-Level Glow Pyramid & Atmospheric FX (zero hardcodes!)
    local bloom_str      = ClampTuneValue("bloom_str", tn.bloom_str)
    local bloom_knee     = ClampTuneValue("bloom_knee", tn.bloom_knee)
    local bloom_chr      = ClampTuneValue("bloom_chr", tn.bloom_chr)
    local bloom_prot     = ClampTuneValue("bloom_prot", tn.bloom_prot)
    local bloom_thresh   = ClampTuneValue("bloom_thresh", tn.bloom_thresh)
    local bloom_warmth   = ClampTuneValue("bloom_warmth", tn.bloom_warmth)
    local bloom_spread   = ClampTuneValue("bloom_spread", tn.bloom_spread)
    local glow_tail      = ClampTuneValue("glow_tail", tn.glow_tail)
    local light_wrap     = ClampTuneValue("light_wrap", tn.light_wrap)
    local glow_rim       = ClampTuneValue("glow_rim", tn.glow_rim)
    local god_rays       = ClampTuneValue("god_rays", tn.god_rays)
    local bloom_compress = ClampTuneValue("bloom_compress", tn.bloom_compress)

    -- 2. Single anti-ringing FidelityFX-style CAS Clarity (never stacks with GpuClarity!)
    local sharp_t = ClampTuneValue("sharp", tn.sharp)
    local gpu_clarity_on = (not is_van) and IsGpuClarityActive()
    last_gpu_clarity_on = gpu_clarity_on
    local bcas_val      = (fl.cas and not gpu_clarity_on) and math.min(1.80, sharp_t) or 0.0
    local deconv_val    = fl.cas and ClampTuneValue("ink", tn.ink) or 0.0
    local dither_val    = (fl.cas and not gpu_clarity_on) and ClampTuneValue("dither", tn.dither) or 0.0
    local anti_ring     = ClampTuneValue("anti_ring", tn.anti_ring)
    local dark_prot     = ClampTuneValue("dark_prot", tn.dark_prot)
    local chroma_prot   = ClampTuneValue("chroma_prot", tn.chroma_prot)
    local noise_reduce  = ClampTuneValue("noise_reduce", tn.noise_reduce)
    local deconv_gate   = ClampTuneValue("deconv_gate", tn.deconv_gate)
    local deconv_penetr = ClampTuneValue("deconv_penetr", tn.deconv_penetr)
    local range_sigma   = ClampTuneValue("range_sigma", tn.range_sigma)
    local noise_floor   = math.max(0.030, ClampTuneValue("noise_floor", tn.noise_floor))
    local ar_thresh     = ClampTuneValue("ar_thresh", tn.ar_thresh)
    local ar_l_over     = ClampTuneValue("ar_l_over", tn.ar_l_over)
    local ar_d_over     = ClampTuneValue("ar_d_over", tn.ar_d_over)
    local spatial_sigma = ClampTuneValue("spatial_sigma", tn.spatial_sigma)

    -- 3. 100% parameter-driven Single-Pass Cinematic Grading + ASC CDL + Film Atmo
    local exp_ev     = fl.tone and ClampTuneValue("exposure", tn.exposure) or 0.0
    local wb_temp    = fl.tone and ClampTuneValue("temp", tn.temp) or 0.0
    local wb_tint    = fl.tone and ClampTuneValue("tint", tn.tint) or 0.0
    local sat_val    = fl.tone and ClampTuneValue("sat", tn.sat) or 1.0
    local vib_val    = fl.tone and ClampTuneValue("vibrance", tn.vibrance) or 0.0
    local con_val    = fl.tone and ClampTuneValue("contrast", tn.contrast) or 0.0
    local film_val   = fl.tone and ClampTuneValue("filmic", tn.filmic) or 0.0
    local hl_desat   = fl.tone and ClampTuneValue("hl_desat", tn.hl_desat) or 0.0
    local light_o    = fl.tone and ClampTuneValue("lightness", tn.lightness) or 0.0
    local gam_val    = fl.tone and ClampTuneValue("gamma", tn.gamma) or 1.0
    local tm_mode    = fl.tone and ClampTuneValue("tonemap_mode", tn.tonemap_mode) or 0.0
    local orig_mix   = fl.tone and ClampTuneValue("original_mix", tn.original_mix) or 0.0
    local slope_r    = fl.tone and ClampTuneValue("slope_r", tn.slope_r) or 1.0
    local slope_g    = fl.tone and ClampTuneValue("slope_g", tn.slope_g) or 1.0
    local slope_b    = fl.tone and ClampTuneValue("slope_b", tn.slope_b) or 1.0
    local offset_r   = fl.tone and ClampTuneValue("offset_r", tn.offset_r) or 0.0
    local offset_g   = fl.tone and ClampTuneValue("offset_g", tn.offset_g) or 0.0
    local offset_b   = fl.tone and ClampTuneValue("offset_b", tn.offset_b) or 0.0
    local power_r    = fl.tone and ClampTuneValue("power_r", tn.power_r) or 1.0
    local power_g    = fl.tone and ClampTuneValue("power_g", tn.power_g) or 1.0
    local power_b    = fl.tone and ClampTuneValue("power_b", tn.power_b) or 1.0
    local vig_val    = fl.tone and ClampTuneValue("vignette", tn.vignette) or 0.0
    local grain_val  = fl.tone and ClampTuneValue("grain", tn.grain) or 0.0

    -- 4. Ground Shadow Composite: v2.9.0 World-Space ShadowMask FBO runs directly in PrimaryRT
    --    BEFORE standing entities (zero BloomSampler pass, zero face clipping, native ColourCube LUT!).
    --    Only falls back to legacy PS_VISUAL_FINAL BloomSampler composite if v2.9.0 FBO is unavailable.
    local has_native_ws = HasNativeWorldStudio()
    local shadow_v2 = (studio_light_state.world_shadow_v2_active == true)
        or (studio_light_state.world_shadow_v2_active == nil and type(rawget(GLOBAL, "HyperSmooth_SetShadowConfig")) == "function")
    local shadow_raw = (not is_van) and ClampTuneValue("shadow_density", tn.shadow_density) or 0.0
    local shadow_eff = (has_native_ws and (not shadow_v2) and shadow_raw > 0.001) and (shadow_raw * lst.eff_presence) or 0.0
    local shadow_soft = math.max(0.00, math.min(2.00, ClampTuneValue("shadow_soft", tn.shadow_soft) * (lst.soft_mult or 1.0)))
    local shad_r = ClampTuneValue("shadow_tint_r", tn.shadow_tint_r)
    local shad_g = ClampTuneValue("shadow_tint_g", tn.shadow_tint_g)
    local shad_b = ClampTuneValue("shadow_tint_b", tn.shadow_tint_b)
    local shad_mb = ClampTuneValue("shadow_moon_blue", tn.shadow_moon_blue) * (lst.moon_blend or 0.0)
    if shad_mb > 0.001 then
        shad_r = shad_r + (0.10 - shad_r) * shad_mb
        shad_g = shad_g + (0.15 - shad_g) * shad_mb
        shad_b = shad_b + (0.30 - shad_b) * shad_mb
    end

    local cdl_act = math.abs(slope_r - 1.0) + math.abs(slope_g - 1.0) + math.abs(slope_b - 1.0)
        + math.abs(offset_r) + math.abs(offset_g) + math.abs(offset_b)
        + math.abs(power_r - 1.0) + math.abs(power_g - 1.0) + math.abs(power_b - 1.0)
    local has_sharp = (bcas_val > 0.001) or (deconv_val > 0.001) or (dither_val > 0.001)
    local has_grade = (math.abs(exp_ev) + math.abs(wb_temp) + math.abs(wb_tint)
        + math.abs(sat_val - 1.0) + math.abs(vib_val) + math.abs(con_val)
        + film_val + hl_desat + math.abs(light_o) + math.abs(gam_val - 1.0)
        + vig_val + grain_val + cdl_act) > 0.001
    local use_final = has_sharp or has_grade or (shadow_eff > 0.001)

    if uv.HS_BLOOM_PARAMS then pcall(pp.SetUniformVariable, pp, uv.HS_BLOOM_PARAMS, bloom_str, bloom_knee, bloom_chr, bloom_prot) end
    if uv.HS_BLOOM_EX     then pcall(pp.SetUniformVariable, pp, uv.HS_BLOOM_EX, bloom_thresh, bloom_warmth, bloom_spread, glow_tail) end
    if uv.HS_BLOOM_FX     then pcall(pp.SetUniformVariable, pp, uv.HS_BLOOM_FX, light_wrap, glow_rim, god_rays, bloom_compress) end
    if uv.HS_BLOOM_SUN    then pcall(pp.SetUniformVariable, pp, uv.HS_BLOOM_SUN, lst.sun_u, lst.sun_v, lst.day_factor, 0.0) end

    if uv.HS_VISUAL_PARAMS then pcall(pp.SetUniformVariable, pp, uv.HS_VISUAL_PARAMS, bcas_val, deconv_val, dither_val, vig_val) end
    if uv.HS_SHARP_EX      then pcall(pp.SetUniformVariable, pp, uv.HS_SHARP_EX, anti_ring, dark_prot, chroma_prot, noise_reduce) end
    if uv.HS_SHARP_PRO     then pcall(pp.SetUniformVariable, pp, uv.HS_SHARP_PRO, deconv_gate, deconv_penetr, range_sigma, noise_floor) end
    if uv.HS_AURA_EX       then pcall(pp.SetUniformVariable, pp, uv.HS_AURA_EX, ar_thresh, ar_l_over, ar_d_over, spatial_sigma) end
    if uv.HS_GRADE_A       then pcall(pp.SetUniformVariable, pp, uv.HS_GRADE_A, exp_ev, wb_temp, wb_tint, sat_val) end
    if uv.HS_GRADE_B       then pcall(pp.SetUniformVariable, pp, uv.HS_GRADE_B, vib_val, con_val, film_val, hl_desat) end
    if uv.HS_GRADE_C       then pcall(pp.SetUniformVariable, pp, uv.HS_GRADE_C, light_o, gam_val, tm_mode, orig_mix) end
    if uv.HS_CDL_S         then pcall(pp.SetUniformVariable, pp, uv.HS_CDL_S, slope_r, slope_g, slope_b, studio_grain_clock) end
    if uv.HS_CDL_O         then pcall(pp.SetUniformVariable, pp, uv.HS_CDL_O, offset_r, offset_g, offset_b, shadow_soft) end
    if uv.HS_CDL_P         then pcall(pp.SetUniformVariable, pp, uv.HS_CDL_P, power_r, power_g, power_b, grain_val) end
    if uv.HS_SHADOW_CFG    then pcall(pp.SetUniformVariable, pp, uv.HS_SHADOW_CFG, shad_r, shad_g, shad_b, shadow_eff) end

    -- Populate BloomSampler silently when projected shadows are active even if player turned game Bloom OFF
    -- (keeps BOTH ppe.Bloom and ppe.HS_Bloom OFF so zero unwanted bloom appears, and restores exact vanilla state when OFF!)
    local want_shadow_rt = (shadow_eff > 0.001)
    local need_engine_rt = user_bloom_enabled or want_shadow_rt
    if orig_SetBloomEnabled and studio_engine_bloom_rt ~= need_engine_rt then
        studio_engine_bloom_rt = need_engine_rt
        pcall(orig_SetBloomEnabled, pp, need_engine_rt)
    end

    -- Mutual exclusion: never forces Bloom ON if player disabled game Bloom; restores vanilla Bloom when OFF!
    if ppe.Bloom ~= nil and ppe.HS_Bloom ~= nil then
        local use_hs_bloom = fl.soft_bloom and user_bloom_enabled
        local use_vanilla_bloom = (not fl.soft_bloom) and user_bloom_enabled
        pcall(pp.EnablePostProcessEffect, pp, ppe.Bloom, use_vanilla_bloom)
        pcall(pp.EnablePostProcessEffect, pp, ppe.HS_Bloom, use_hs_bloom)
    end
    if ppe.HS_VisualFinal ~= nil then
        pcall(pp.EnablePostProcessEffect, pp, ppe.HS_VisualFinal, use_final)
    end
    if type(HS_ExtRuntime) == "table" and type(HS_ExtRuntime.SetVanillaSuspend) == "function" then
        pcall(HS_ExtRuntime.SetVanillaSuspend, is_van)
    end
end

-- Zero-allocation 240Hz per-frame PostProcess dynamic uniform sync (sun, soft penumbra, shadow presence, film grain)
local function PushDynamicPostUniforms(lst)
    local pp = rawget(GLOBAL, "PostProcessor")
    local ppe = rawget(GLOBAL, "PostProcessorEffects")
    local uv = rawget(GLOBAL, "UniformVariables")
    if not (visual_shaders_ready and pp and ppe and uv) then
        return
    end
    local fl = GetActiveVisualFlags()
    local tn = GetActiveVisTune()
    local is_van = (current_visual_preset == 0)
    local has_native_ws = HasNativeWorldStudio()
    local shadow_v2 = (studio_light_state.world_shadow_v2_active == true)
        or (studio_light_state.world_shadow_v2_active == nil and type(rawget(GLOBAL, "HyperSmooth_SetShadowConfig")) == "function")
    local shadow_raw = (not is_van) and ClampTuneValue("shadow_density", tn.shadow_density) or 0.0
    local shadow_eff = (has_native_ws and (not shadow_v2) and shadow_raw > 0.001) and (shadow_raw * (lst.eff_presence or 0.0)) or 0.0
    local shadow_soft = math.max(0.00, math.min(2.00, ClampTuneValue("shadow_soft", tn.shadow_soft) * (lst.soft_mult or 1.0)))
    local shad_r = ClampTuneValue("shadow_tint_r", tn.shadow_tint_r)
    local shad_g = ClampTuneValue("shadow_tint_g", tn.shadow_tint_g)
    local shad_b = ClampTuneValue("shadow_tint_b", tn.shadow_tint_b)
    local shad_mb = ClampTuneValue("shadow_moon_blue", tn.shadow_moon_blue) * (lst.moon_blend or 0.0)
    if shad_mb > 0.001 then
        shad_r = shad_r + (0.10 - shad_r) * shad_mb
        shad_g = shad_g + (0.15 - shad_g) * shad_mb
        shad_b = shad_b + (0.30 - shad_b) * shad_mb
    end
    local offset_r = fl.tone and ClampTuneValue("offset_r", tn.offset_r) or 0.0
    local offset_g = fl.tone and ClampTuneValue("offset_g", tn.offset_g) or 0.0
    local offset_b = fl.tone and ClampTuneValue("offset_b", tn.offset_b) or 0.0

    if uv.HS_BLOOM_SUN  then pcall(pp.SetUniformVariable, pp, uv.HS_BLOOM_SUN, lst.sun_u, lst.sun_v, lst.day_factor, 0.0) end
    if uv.HS_CDL_O      then pcall(pp.SetUniformVariable, pp, uv.HS_CDL_O, offset_r, offset_g, offset_b, shadow_soft) end
    if uv.HS_SHADOW_CFG then pcall(pp.SetUniformVariable, pp, uv.HS_SHADOW_CFG, shad_r, shad_g, shad_b, shadow_eff) end

    if fl.tone and ClampTuneValue("grain", tn.grain) > 0.001 then
        local slope_r = ClampTuneValue("slope_r", tn.slope_r)
        local slope_g = ClampTuneValue("slope_g", tn.slope_g)
        local slope_b = ClampTuneValue("slope_b", tn.slope_b)
        if uv.HS_CDL_S then pcall(pp.SetUniformVariable, pp, uv.HS_CDL_S, slope_r, slope_g, slope_b, studio_grain_clock) end
    end

    -- Silently toggle BloomSampler RT only when shadow visibility actually crosses 0 <-> active
    -- (also re-apply full PostProcess state whenever v2 shadow transitions ready <-> fallback!)
    local v2_flipped = (studio_light_state.world_shadow_v2_changed == true)
    if v2_flipped then
        studio_light_state.world_shadow_v2_changed = false
    end
    local want_shadow_rt = (shadow_eff > 0.001)
    local need_engine_rt = user_bloom_enabled or want_shadow_rt
    if orig_SetBloomEnabled and studio_engine_bloom_rt ~= need_engine_rt then
        studio_engine_bloom_rt = need_engine_rt
        pcall(orig_SetBloomEnabled, pp, need_engine_rt)
        ApplyVisualPostProcess()
    elseif v2_flipped then
        ApplyVisualPostProcess()
    end
end

local function TickVisualStudioDynamic(dt_step)
    local has_dt = (type(dt_step) == "number" and dt_step > 0.0 and dt_step < 0.5)
    local paused = has_dt and IsGamePausedSafe() or false
    if has_dt and not paused then
        studio_wind_clock = (studio_wind_clock + dt_step) % 6283.18530718
    end

    local tn = GetActiveVisTune()
    local allow_nl = (tn.shadow_night or 0) > 0.5
    local smooth_lvl = ClampTuneValue("shadow_smooth", tn.shadow_smooth)
    -- Single continuous 240Hz dt-driven lighting update shared by C++ shaders, PostFX, and HS_EXT_V1 plugins
    local lst = ComputeWorldLightingState(allow_nl, has_dt and dt_step or nil, smooth_lvl, tn)

    PushHd2dEnvToNative(dt_step, lst, tn)
    if type(HS_ExtRuntime) == "table" and type(HS_ExtRuntime.Tick) == "function" then
        HS_ExtRuntime.Tick(dt_step, lst)
    end
    if current_visual_preset == 0 or IsExternalBcasActive() then
        return
    end
    local gpu_clarity_on = IsGpuClarityActive()
    if last_gpu_clarity_on ~= gpu_clarity_on then
        ApplyVisualPostProcess()
    end
    local fl = GetActiveVisualFlags()
    if fl.tone and ClampTuneValue("grain", tn.grain) > 0.001 and not paused then
        studio_grain_clock = (studio_grain_clock + (has_dt and (dt_step * 60.0) or 1.0)) % 256.0
    end
    if ClampTuneValue("shadow_density", tn.shadow_density) > 0.001
        or (fl.soft_bloom and ClampTuneValue("god_rays", tn.god_rays) > 0.001)
        or (fl.tone and ClampTuneValue("grain", tn.grain) > 0.001) then
        PushDynamicPostUniforms(lst)
    end
end

local function HasNativePlugin()
    return type(rawget(GLOBAL, "HyperSmooth_SetFps")) == "function"
end

-- Minimum required native bin64/dinput8.dll semantic version (decoupled from beta/hotfix suffix e.g. 2.9.7-beta1)
local EXPECTED_DLL_VERSION = "3.0.0"

local function ParseSemVer(str)
    if type(str) ~= "string" then return nil, nil end
    local maj, min, pat = str:match("(%d+)%.(%d+)%.(%d+)")
    if not maj then return nil, nil end
    return tonumber(maj) * 10000 + tonumber(min) * 100 + tonumber(pat),
           string.format("%s.%s.%s", maj, min, pat)
end

local function GetDllVersionStatus()
    if not HasNativePlugin() then
        return "missing", nil, EXPECTED_DLL_VERSION
    end
    local fnVer = rawget(GLOBAL, "HyperSmooth_Version")
    if type(fnVer) ~= "function" then
        -- v2.2.1 ~ v2.5.x (has Lua bridge, predates HyperSmooth_Version export)
        return "outdated", "<2.8.0", EXPECTED_DLL_VERSION
    end
    local ok, raw_ver = pcall(fnVer)
    if ok and type(raw_ver) == "string" and raw_ver:lower():find("pure", 1, true) then
        return "wrong_flavor", raw_ver, EXPECTED_DLL_VERSION
    end
    local dll_num, dll_clean = ParseSemVer(ok and raw_ver or nil)
    local exp_num = ParseSemVer(EXPECTED_DLL_VERSION) or 20900
    if not dll_num then
        return "outdated", "unknown", EXPECTED_DLL_VERSION
    end
    if dll_num < exp_num then
        return "outdated", dll_clean, EXPECTED_DLL_VERSION
    end
    return "ok", dll_clean, EXPECTED_DLL_VERSION
end

rawset(GLOBAL, "HyperSmooth_GetDllStatus", GetDllVersionStatus)

-- Dynamic Lua 5.1 32-bit unsigned bitmask builder for causal 3-channel RPC QoS
local function RegisterDynamicRpcQosMasks()
    local fnSetMasks = rawget(GLOBAL, "HyperSmooth_SetRpcChannelMasks")
    if type(fnSetMasks) ~= "function" then return end

    -- Strictly causal-safe, entity-free, handshake-independent Client->Server RPC whitelist:
    --   * AddSkillXP, SetSkillActivatedState, SetClientAuthoritativeSetting MUST stay on Ch0
    --     because PostActivateHandshake(CTS_LOADED) requires strict FIFO delivery after them
    --     (otherwise ValidateCharacterData sees skillxp=0 on cave migration and resets skill tree to 0).
    --   * ClosePopup, RecievePopupMessage, OpenGift, SetWriteableText, OnScrapbookDataTaught
    --     stay on Ch0 because they mutate live player StateGraphs or pass live entity references.
    local srv_non_combat_names = {
        "ToggleController", "GetChatHistory",
    }
    -- Strictly entity-free, handshake-independent Server->Client broadcast whitelist
    -- (ShowPopup/RecievePopupMessage carry live entities; SetSkillActivatedState/AddSkillXP
    --  must stay strictly FIFO-ordered with CLIENT_RPC.PostActivateHandshake on Ch0!)
    local cli_non_entity_names = {
        "LearnRecipe", "LearnFoodStats",
        "LearnPlantStage", "LearnFertilizerStage", "TakeOversizedPicture",
        "RecieveChatHistory", "LearnBuilderRecipe", "UpdateAccomplishment",
        "UpdateCountAccomplishment",
    }

    local srv_tbl = rawget(GLOBAL, "RPC")
    local cli_tbl = rawget(GLOBAL, "CLIENT_RPC")
    local srv0, srv1, srv2, cli0, cli1 = 0, 0, 0, 0, 0

    if type(srv_tbl) == "table" then
        local seen = {}
        for _, name in ipairs(srv_non_combat_names) do
            local id = srv_tbl[name]
            if type(id) == "number" and id >= 1 and id < 96 and math.floor(id) == id and not seen[id] then
                seen[id] = true
                if id < 32 then
                    srv0 = srv0 + (2 ^ id)
                elseif id < 64 then
                    srv1 = srv1 + (2 ^ (id - 32))
                else
                    srv2 = srv2 + (2 ^ (id - 64))
                end
            end
        end
    end
    if type(cli_tbl) == "table" then
        local seen = {}
        for _, name in ipairs(cli_non_entity_names) do
            local id = cli_tbl[name]
            if type(id) == "number" and id >= 1 and id < 64 and math.floor(id) == id and not seen[id] then
                seen[id] = true
                if id < 32 then
                    cli0 = cli0 + (2 ^ id)
                else
                    cli1 = cli1 + (2 ^ (id - 32))
                end
            end
        end
    end
    pcall(fnSetMasks, srv0, srv1, srv2, cli0, cli1)
end

rawset(GLOBAL, "HyperSmooth_RegisterDynamicRpcQosMasks", RegisterDynamicRpcQosMasks)
RegisterDynamicRpcQosMasks()
AddSimPostInit(RegisterDynamicRpcQosMasks)

local dll_outdated_toast_shown = false
local toast_is_warning = false

local function ApplyHudVisibility()
    if fps_hud_text and fps_hud_text.inst and fps_hud_text.inst:IsValid() then
        if current_show_fps_hud then
            fps_hud_text:Show()
            hud_dirty_now = true
        else
            fps_hud_text:Hide()
        end
    end
end

local function SerializeTuneEntries(parts, tn)
    for i = 1, #TUNE_KEYS do
        local tk = TUNE_KEYS[i]
        local b = TUNE_BOUNDS[tk]
        if b and b.is_bool then
            parts[#parts + 1] = string.format("t_%s=%d", tk, (tn[tk] or 0) > 0.5 and 1 or 0)
        elseif b and b.prec == 3 then
            parts[#parts + 1] = string.format("t_%s=%.3f", tk, ClampTuneValue(tk, tn[tk]))
        else
            parts[#parts + 1] = string.format("t_%s=%.2f", tk, ClampTuneValue(tk, tn[tk]))
        end
    end
end

local function ParseTuneEntries(str, dst_tn)
    for i = 1, #TUNE_KEYS do
        local tk = TUNE_KEYS[i]
        local nv = tonumber(str:match(";t_" .. tk .. "=([%-%d%.]+)"))
        if nv ~= nil then
            dst_tn[tk] = ClampTuneValue(tk, nv)
        end
    end
end

local SyncToNativePlugin

local function SaveUserCustomSlot(slot_idx)
    if type(slot_idx) ~= "number" or slot_idx < 1 or slot_idx > 3 then return false end
    local fl = GetActiveVisualFlags()
    local tn = GetActiveVisTune()
    local copy_tn = {}
    for i = 1, #TUNE_KEYS do
        local tk = TUNE_KEYS[i]
        copy_tn[tk] = ClampTuneValue(tk, tn[tk])
    end
    local mask = EncodeCustomVisMask(fl)
    custom_slots[slot_idx] = { mask = mask, tune = copy_tn }
    if TheSim and TheSim.SetPersistentString then
        local parts = { string.format("vm=%d", mask) }
        SerializeTuneEntries(parts, copy_tn)
        TheSim:SetPersistentString(string.format("hypersmooth_slot_%d.cfg", slot_idx), table.concat(parts, ";"), false)
    end
    return true
end

local function LoadUserCustomSlot(slot_idx)
    if type(slot_idx) ~= "number" or slot_idx < 1 or slot_idx > 3 then return false end
    local sl = custom_slots[slot_idx]
    if type(sl) ~= "table" or type(sl.tune) ~= "table" then return false end
    DecodeCustomVisMask(sl.mask or 0)
    for i = 1, #TUNE_KEYS do
        local tk = TUNE_KEYS[i]
        vis_tune[tk] = ClampTuneValue(tk, sl.tune[tk])
    end
    current_visual_preset = 3
    HS_CFG.active_builtin_id = nil
    visual_bench_timer = 12.0
    SyncToNativePlugin(true)
    hud_dirty_now = true
    return true
end

SyncToNativePlugin = function(save_persist)
    -- Primary path (v2.2.1+): 0ms direct C++ <-> Lua VM memory bridge (immune to
    -- Documents/OneDrive/WeGame/Steam Cloud path mismatches!)
    local fnFps = rawget(GLOBAL, "HyperSmooth_SetFps")
    if type(fnFps) == "function" then
        pcall(fnFps, current_target_fps)
    end
    local fnSkel = rawget(GLOBAL, "HyperSmooth_SetSkeletal")
    if type(fnSkel) == "function" then
        pcall(fnSkel, current_skeletal_tween)
    end
    local fnVfx = rawget(GLOBAL, "HyperSmooth_SetVfxSmooth")
    if type(fnVfx) == "function" then
        pcall(fnVfx, current_skeletal_tween)
    end
    local fnLowLat = rawget(GLOBAL, "HyperSmooth_SetLowLatency")
    if type(fnLowLat) == "function" then
        pcall(fnLowLat, current_low_latency)
    end
    local fnTier = rawget(GLOBAL, "HyperSmooth_SetHardwareTier")
    if type(fnTier) == "function" then
        pcall(fnTier, HS_CFG.hardware_tier)
    end
    local fnVis = rawget(GLOBAL, "HyperSmooth_SetVisual")
    local eff_cg = (current_visual_preset == 0) and 0 or (HS_CFG.clarity_grade or 0)
    local eff_cs = math.max(0.20, math.min(1.50, tonumber(HS_CFG.clarity_strength) or 1.00))
    if type(fnVis) == "function" then
        local fl = GetActiveVisualFlags()
        local tn = GetActiveVisTune()
        local eff_mip = 0.0
        if fl.mip_sharp then
            eff_mip = ClampTuneValue("mip_bias", tn.mip_bias)
        end
        pcall(fnVis, fl.af16 and 16 or 1, fl.full_lm, eff_mip)
    end
    local fnClar = rawget(GLOBAL, "HyperSmooth_SetClarityGrade")
    if type(fnClar) == "function" then
        pcall(fnClar, eff_cg, eff_cg >= 2, eff_cs)
    end
    local sync_tune = GetActiveVisTune()
    local sync_lst = ComputeWorldLightingState((sync_tune.shadow_night or 0) > 0.5, nil,
        ClampTuneValue("shadow_smooth", sync_tune.shadow_smooth))
    PushHd2dEnvToNative(0, sync_lst)
    ApplyVisualPostProcess(sync_lst)
    ApplyHudVisibility()
    if type(HS_PanelNotifySync) == "function" then
        HS_PanelNotifySync()
    end
    -- Persist user choices (and modinfo fingerprints mf/ms/mh/mvp/mvm/mll/mhm so explicit modinfo changes win cleanly)
    if save_persist ~= false and TheSim and TheSim.SetPersistentString then
        local parts = {
            string.format(
                "fps=%d;skeletal=%d;hud=%d;vp=%d;vm=%d;ll=%d;hm=%d;cc=%d;ht=%d;cg=%d;cs=%.2f;mf=%d;ms=%d;mh=%d;mvp=%d;mvm=%d;mll=%d;mhm=%d;cfgv=2",
                current_target_fps,
                current_skeletal_tween and 1 or 0,
                current_show_fps_hud and 1 or 0,
                current_visual_preset,
                EncodeCustomVisMask(custom_vis_flags),
                current_low_latency and 1 or 0,
                EncodeHudMode(current_hud_mode),
                HS_CFG.clip_cursor and 1 or 0,
                HS_CFG.hardware_tier,
                HS_CFG.clarity_grade or 0,
                eff_cs,
                HS_CFG.TARGET_FPS,
                HS_CFG.SKELETAL_TWEEN and 1 or 0,
                HS_CFG.SHOW_FPS_HUD and 1 or 0,
                HS_CFG.VISUAL_PRESET,
                HS_CFG.CFG_VIS_MASK,
                HS_CFG.LOW_LATENCY_INPUT and 1 or 0,
                EncodeHudMode(HS_CFG.HUD_MODE))
        }
        SerializeTuneEntries(parts, vis_tune)
        TheSim:SetPersistentString(CFG_FILENAME, table.concat(parts, ";"), false)
    end
end

-- Restore last in-game OptionsScreen choices & 3 player custom slots unless user explicitly changed modinfo.lua config
if TheSim and TheSim.GetPersistentString then
    for sidx = 1, 3 do
        local idx_cap = sidx
        TheSim:GetPersistentString(string.format("hypersmooth_slot_%d.cfg", idx_cap), function(ok_s, sstr)
            if ok_s and type(sstr) == "string" and #sstr > 0 then
                local smask = tonumber(sstr:match("vm=(%d+)"))
                if smask ~= nil then
                    local stn = MakePresetTune()
                    ParseTuneEntries(sstr, stn)
                    custom_slots[idx_cap] = { mask = smask, tune = stn }
                end
            end
        end)
    end
    TheSim:GetPersistentString(CFG_FILENAME, function(load_success, str)
        if load_success and type(str) == "string" and #str > 0 then
            local sf = tonumber(str:match("fps=([%-%d]+)"))
            local ss = tonumber(str:match("skeletal=(%d+)"))
            local sh = tonumber(str:match("hud=(%d+)"))
            local svp = tonumber(str:match("vp=(%d+)"))
            local svm = tonumber(str:match("vm=(%d+)"))
            local sll = tonumber(str:match("ll=(%d+)"))
            local shm = tonumber(str:match("hm=(%d+)"))
            local scc = tonumber(str:match(";cc=(%d+)"))
            local sht = tonumber(str:match(";ht=(%d+)"))
            local scg = tonumber(str:match(";cg=(%d+)"))
            local scs = tonumber(str:match(";cs=([%d%.]+)"))
            local mf = tonumber(str:match("mf=([%-%d]+)"))
            local ms = tonumber(str:match("ms=(%d+)"))
            local mh = tonumber(str:match("mh=(%d+)"))
            local mvp = tonumber(str:match("mvp=(%d+)"))
            local mvm = tonumber(str:match("mvm=(%d+)"))
            local mll = tonumber(str:match("mll=(%d+)"))
            local mhm = tonumber(str:match("mhm=(%d+)"))
            if sf ~= nil and mf == HS_CFG.TARGET_FPS then
                current_target_fps = sf
            end
            if ss ~= nil and ms == (HS_CFG.SKELETAL_TWEEN and 1 or 0) then
                current_skeletal_tween = (ss ~= 0)
            end
            if sh ~= nil and mh == (HS_CFG.SHOW_FPS_HUD and 1 or 0) then
                current_show_fps_hud = (sh ~= 0)
            end
            if sll ~= nil and mll == (HS_CFG.LOW_LATENCY_INPUT and 1 or 0) then
                current_low_latency = (sll ~= 0)
            end
            if shm ~= nil and mhm == EncodeHudMode(HS_CFG.HUD_MODE) then
                current_hud_mode = DecodeHudMode(shm)
            end
            if scc ~= nil then
                HS_CFG.clip_cursor = (scc ~= 0)
            end
            if sht ~= nil and sht >= 0 and sht <= 2 then
                HS_CFG.hardware_tier = math.floor(sht)
            end
            if svp ~= nil and svp >= 0 and svp <= 3 and mvp == HS_CFG.VISUAL_PRESET and mvm == HS_CFG.CFG_VIS_MASK then
                current_visual_preset = svp
                if svm ~= nil then
                    DecodeCustomVisMask(svm)
                end
            end
            if scg ~= nil and scg >= 0 and scg <= 3 and (mvp == nil or mvp == HS_CFG.VISUAL_PRESET) then
                HS_CFG.clarity_grade = (current_visual_preset == 0) and 0 or math.floor(scg)
            end
            if scs ~= nil then
                HS_CFG.clarity_strength = math.max(0.20, math.min(1.50, scs))
            end
            -- Backward-compatible migration for legacy 7-key short format (ts/ti/te/tt/tsa/tf/tv)
            local legacy_map = {
                ts = "sharp", ti = "ink", te = "exposure", tt = "temp",
                tsa = "sat", tf = "filmic", tv = "vanilla_cc",
            }
            for lk, tk in pairs(legacy_map) do
                local lv = tonumber(str:match(";" .. lk .. "=([%-%d%.]+)"))
                if lv ~= nil then
                    vis_tune[tk] = ClampTuneValue(tk, lv)
                end
            end
            -- Full 74-key parameter persistence
            ParseTuneEntries(str, vis_tune)
            -- Config schema v2 migration: clear legacy mip_bias=-0.30 & over-aggressive bloom defaults
            local scfgv = tonumber(str:match(";cfgv=(%d+)")) or 1
            if scfgv < 2 then
                if vis_tune.mip_bias ~= nil and math.abs(vis_tune.mip_bias + 0.30) < 0.015 then
                    vis_tune.mip_bias = 0.00
                end
                if vis_tune.bloom_thresh ~= nil and vis_tune.bloom_thresh <= 0.665 then
                    vis_tune.bloom_thresh = 0.72
                end
                if vis_tune.bloom_compress ~= nil and vis_tune.bloom_compress <= 0.255 then
                    vis_tune.bloom_compress = 0.35
                end
            end
        end
        SyncToNativePlugin(true)
    end)
else
    SyncToNativePlugin(true)
end

--------------------------------------------------------------------------------
-- 0. Player-First Opt-In Visual Fidelity Pipeline (v2.8.0) + HS_EXT_V1 Core
--    - Default state is 100% Vanilla Pure (ZERO forced post-processing, ZERO visual burden!)
--    - Every effect is independently toggleable (Mod Config or live c_hsopt)
--    - Disabling restores 100% vanilla rendering cleanly
--------------------------------------------------------------------------------
if type(modimport) == "function" then
    pcall(modimport, "hs_ext")
    pcall(modimport, "hs_vfx")
    pcall(modimport, "hs_vollight")
end

local function ResolveModShaderPath(rel)
    local rfp = rawget(GLOBAL, "resolvefilepath")
    if type(rfp) == "function" then
        local ok, resolved = pcall(rfp, rel)
        if ok and type(resolved) == "string" and #resolved > 0 then
            return resolved
        end
    end
    return (MODROOT or "") .. rel
end

if type(AddModShadersInit) == "function" and type(AddModShadersSortAndEnable) == "function" then
    AddModShadersInit(function()
        local net = rawget(GLOBAL, "TheNet")
        if net and net.IsDedicated and net:IsDedicated() then return end
        local pp = rawget(GLOBAL, "PostProcessor")
        local ppe = rawget(GLOBAL, "PostProcessorEffects")
        local se = rawget(GLOBAL, "SamplerEffects")
        local uv = rawget(GLOBAL, "UniformVariables")
        local SS = rawget(GLOBAL, "SamplerSizes")
        local SCM = rawget(GLOBAL, "SamplerColourMode")
        local SEB = rawget(GLOBAL, "SamplerEffectBase")
        local FM = rawget(GLOBAL, "FILTER_MODE")
        local MFM = rawget(GLOBAL, "MIP_FILTER_MODE")
        local WM = rawget(GLOBAL, "WRAP_MODE")
        if not (pp and ppe and se and uv and SS and SCM and SEB and FM and MFM and WM) then
            return
        end

        local ok_build = pcall(function()
            local sh_down  = ResolveModShaderPath("shaders/hs_kawase_down.ksh")
            local sh_up    = ResolveModShaderPath("shaders/hs_kawase_up.ksh")
            local sh_bloom = ResolveModShaderPath("shaders/hs_postprocess_bloom.ksh")
            local sh_final = ResolveModShaderPath("shaders/hs_visual_final.ksh")

            -- Fluid Shadow Engine v2: upgrade BloomSampler from Klei's coarse 0.25x (480x270 = 4x4 texel stepping)
            -- to crisp 1.0x (16x pixel density) or 0.5x so sun drift & foliage sway slide smoothly with zero stutter!
            -- Costs 0.00ms when Preset 0 + Bloom OFF (BloomSampler pass is skipped by engine).
            SyncBloomSamplerResolution(pp)

            uv.HS_BLOOM_PARAMS  = pp:AddUniformVariable("HS_BLOOM_PARAMS", 4)
            uv.HS_BLOOM_EX      = pp:AddUniformVariable("HS_BLOOM_EX", 4)
            uv.HS_BLOOM_FX      = pp:AddUniformVariable("HS_BLOOM_FX", 4)
            uv.HS_BLOOM_SUN     = pp:AddUniformVariable("HS_BLOOM_SUN", 4)
            uv.HS_VISUAL_PARAMS = pp:AddUniformVariable("HS_VISUAL_PARAMS", 4)
            uv.HS_SHARP_EX      = pp:AddUniformVariable("HS_SHARP_EX", 4)
            uv.HS_SHARP_PRO     = pp:AddUniformVariable("HS_SHARP_PRO", 4)
            uv.HS_AURA_EX       = pp:AddUniformVariable("HS_AURA_EX", 4)
            uv.HS_GRADE_A       = pp:AddUniformVariable("HS_GRADE_A", 4)
            uv.HS_GRADE_B       = pp:AddUniformVariable("HS_GRADE_B", 4)
            uv.HS_GRADE_C       = pp:AddUniformVariable("HS_GRADE_C", 4)
            uv.HS_CDL_S         = pp:AddUniformVariable("HS_CDL_S", 4)
            uv.HS_CDL_O         = pp:AddUniformVariable("HS_CDL_O", 4)
            uv.HS_CDL_P         = pp:AddUniformVariable("HS_CDL_P", 4)
            uv.HS_SHADOW_CFG    = pp:AddUniformVariable("HS_SHADOW_CFG", 4)

            se.HS_KawaseDown1 = pp:AddSamplerEffect(sh_down, SS.Relative, 0.5, 0.5, SCM.RGB, SEB.BloomSampler)
            pp:SetEffectUniformVariables(se.HS_KawaseDown1, uv.SAMPLER_PARAMS)
            pp:SetSamplerEffectState(se.HS_KawaseDown1, WM.CLAMP_TO_EDGE)
            pp:SetSamplerEffectFilter(se.HS_KawaseDown1, FM.LINEAR, FM.LINEAR, MFM.NONE)

            se.HS_KawaseDown2 = pp:AddSamplerEffect(sh_down, SS.Relative, 0.25, 0.25, SCM.RGB, SEB.Shader, se.HS_KawaseDown1)
            pp:SetEffectUniformVariables(se.HS_KawaseDown2, uv.SAMPLER_PARAMS)
            pp:SetSamplerEffectState(se.HS_KawaseDown2, WM.CLAMP_TO_EDGE)
            pp:SetSamplerEffectFilter(se.HS_KawaseDown2, FM.LINEAR, FM.LINEAR, MFM.NONE)

            se.HS_KawaseDown3 = pp:AddSamplerEffect(sh_down, SS.Relative, 0.125, 0.125, SCM.RGB, SEB.Shader, se.HS_KawaseDown2)
            pp:SetEffectUniformVariables(se.HS_KawaseDown3, uv.SAMPLER_PARAMS)
            pp:SetSamplerEffectState(se.HS_KawaseDown3, WM.CLAMP_TO_EDGE)
            pp:SetSamplerEffectFilter(se.HS_KawaseDown3, FM.LINEAR, FM.LINEAR, MFM.NONE)

            se.HS_KawaseUp = pp:AddSamplerEffect(sh_up, SS.Relative, 0.5, 0.5, SCM.RGB, SEB.Shader, se.HS_KawaseDown1)
            pp:AddSampler(se.HS_KawaseUp, SEB.Shader, se.HS_KawaseDown2)
            pp:AddSampler(se.HS_KawaseUp, SEB.Shader, se.HS_KawaseDown3)
            pp:SetEffectUniformVariables(se.HS_KawaseUp, uv.SAMPLER_PARAMS)
            pp:SetSamplerEffectState(se.HS_KawaseUp, WM.CLAMP_TO_EDGE)
            pp:SetSamplerEffectFilter(se.HS_KawaseUp, FM.LINEAR, FM.LINEAR, MFM.NONE)

            ppe.HS_Bloom = pp:AddPostProcessEffect(sh_bloom)
            pp:AddSampler(ppe.HS_Bloom, SEB.Shader, se.HS_KawaseDown1)
            pp:AddSampler(ppe.HS_Bloom, SEB.Shader, se.HS_KawaseDown2)
            pp:AddSampler(ppe.HS_Bloom, SEB.Shader, se.HS_KawaseUp)
            pp:SetEffectUniformVariables(ppe.HS_Bloom, uv.HS_BLOOM_PARAMS, uv.HS_BLOOM_EX, uv.HS_BLOOM_FX, uv.HS_BLOOM_SUN)

            ppe.HS_VisualFinal = pp:AddPostProcessEffect(sh_final)
            pp:AddSampler(ppe.HS_VisualFinal, SEB.BloomSampler)
            pp:SetEffectUniformVariables(ppe.HS_VisualFinal,
                uv.HS_VISUAL_PARAMS, uv.HS_SHARP_EX, uv.HS_SHARP_PRO, uv.HS_AURA_EX,
                uv.HS_GRADE_A, uv.HS_GRADE_B, uv.HS_GRADE_C,
                uv.HS_CDL_S, uv.HS_CDL_O, uv.HS_CDL_P, uv.HS_SHADOW_CFG)

            visual_shaders_ready = true
        end)

        if not ok_build then
            visual_shaders_ready = false
        end
        if type(HS_ExtRuntime) == "table" and type(HS_ExtRuntime.BuildShaders) == "function" then
            HS_ExtRuntime.BuildShaders()
        end
    end)

    AddModShadersSortAndEnable(function()
        if not visual_shaders_ready then return end
        local pp = rawget(GLOBAL, "PostProcessor")
        local ppe = rawget(GLOBAL, "PostProcessorEffects")
        if not (pp and ppe) then return end

        pcall(function()
            if ppe.HS_Bloom and ppe.Bloom then
                pp:SetPostProcessEffectAfter(ppe.HS_Bloom, ppe.Bloom)
            end
            local tail_anchor = ppe.MoonPulseGrading or ppe.MoonPulse or ppe.Lunacy or ppe.ColourCube
            if ppe.HS_VisualFinal and tail_anchor then
                pp:SetPostProcessEffectAfter(ppe.HS_VisualFinal, tail_anchor)
            end

            HS_VF.InstallVanillaFilterHooks()

            -- Sync with vanilla Graphics -> Bloom toggle so both stay strictly mutually exclusive
            local mt = getmetatable(pp)
            local idx = mt and mt.__index
            if type(idx) == "table" and type(idx.SetBloomEnabled) == "function" and not idx._hs_bloom_hooked then
                idx._hs_bloom_hooked = true
                orig_SetBloomEnabled = idx.SetBloomEnabled
                if type(idx.IsBloomEnabled) == "function" then
                    local ok_b, cur_b = pcall(idx.IsBloomEnabled, pp)
                    if ok_b and cur_b ~= nil then
                        user_bloom_enabled = cur_b and true or false
                        studio_engine_bloom_rt = user_bloom_enabled
                    end
                end
                idx.SetBloomEnabled = function(self, enabled)
                    user_bloom_enabled = enabled and true or false
                    studio_engine_bloom_rt = nil
                    if IsExternalBcasActive() and orig_SetBloomEnabled then
                        studio_engine_bloom_rt = user_bloom_enabled
                        pcall(orig_SetBloomEnabled, self, user_bloom_enabled)
                    end
                    ApplyVisualPostProcess()
                end
            end

            ApplyVisualPostProcess()
            if type(HS_ExtRuntime) == "table" and type(HS_ExtRuntime.SortAndEnable) == "function" then
                HS_ExtRuntime.SortAndEnable()
            end
        end)
    end)
end

if type(AddPrefabPostInit) == "function" then
    AddPrefabPostInit("world", function(inst)
        HS_VF.HookWorldSnowMap(inst)
    end)

    -- Pure Ethereal Exclusion: shadow creatures / nightmare beings ARE shadows in DST lore
    -- and carry no DynamicShadow in vanilla -> bind zero-overdraw hs_no_shadow.ksh (100% reversible!)
    local SHADOW_BEING_PREFABS = {
        "crawlinghorror", "terrorbeak", "crawlingnightmare", "nightmarebeak",
        "oceanhorror", "ruinsnightmare", "ruinsnightmare_horn_attack",
        "shadow_rook", "shadow_knight", "shadow_bishop", "shadow_bishop_fx",
        "shadowwaxwell", "shadowlumber", "shadowminer", "shadowdigger",
        "shadowduelist", "shadowworker", "shadowprotector",
        "waxwell_shadowstriker", "quagmire_shadowwaxwell",
        "shadowtentacle", "bigshadowtentacle", "shadowchanneler",
        "shadowhand", "shadowhand_arm", "shadowwatcher", "shadowskittish",
        "shadow_leech", "shadow_pillar", "shadow_pillar_base_fx",
        "shadow_trap", "shadow_glob_fx", "stalker_bulb", "tophat_shadow_fx",
        "fused_shadeling", "fused_shadeling_bomb", "nightmarefuel",
        "shadow_despawn", "shadow_teleport_in",
    }
    local function OnShadowBeingSpawn(inst)
        ApplyShadowCreatureExclusionOne(inst, IsShadowExclusionActive())
    end
    for i = 1, #SHADOW_BEING_PREFABS do
        AddPrefabPostInit(SHADOW_BEING_PREFABS[i], OnShadowBeingSpawn)
    end
end

if type(AddPrefabPostInitAny) == "function" then
    AddPrefabPostInitAny(function(inst)
        if inst and inst.AnimState and not inst.DynamicShadow and inst.HasTag
            and shadow_excluded_ents[inst] == nil then
            if inst:HasTag("shadowcreature") or inst:HasTag("nightmarecreature")
                or inst:HasTag("shadowminion") or inst:HasTag("shadowchesspiece") then
                ApplyShadowCreatureExclusionOne(inst, IsShadowExclusionActive())
            end
        end
    end)
end

-- v2.9.5-B Dual-Mode Client Hit-Feel Detectors (Host exact events + Public-Server FX & anim observer)
do
    local function SafePos(ent)
        if ent ~= nil and ent.Transform ~= nil and type(ent.Transform.GetWorldPosition) == "function" then
            local ok, x, y, z = pcall(ent.Transform.GetWorldPosition, ent.Transform)
            if ok and type(x) == "number" and type(z) == "number" then
                return x, (type(y) == "number" and y or 0.0), z
            end
        end
        return nil, nil, nil
    end

    if type(AddPlayerPostInit) == "function" then
        AddPlayerPostInit(function(inst)
            if inst == nil or type(inst.DoTaskInTime) ~= "function" then
                return
            end
            inst:DoTaskInTime(0, function()
                if inst ~= GLOBAL.ThePlayer or (inst.IsValid and not inst:IsValid()) then
                    return
                end
                if inst._hs_hitfeel_hooked then
                    return
                end
                inst._hs_hitfeel_hooked = true

                -- Suppress Klei's vanilla yellowamulet full-character PushBloom ("giant white lightbulb" face blowout)
                -- while keeping 100% of yellowamuletlight ground lighting & speed bonus intact!
                if type(inst.DoPeriodicTask) == "function" then
                    inst:DoPeriodicTask(0.20, function(player)
                        if not (player and player.AnimState and player.replica and player.replica.inventory) then
                            return
                        end
                        local slots = rawget(GLOBAL, "EQUIPSLOTS")
                        local body_slot = (type(slots) == "table" and slots.BODY) or "body"
                        local body_item = player.replica.inventory:GetEquippedItem(body_slot)
                        if body_item ~= nil and body_item.prefab == "yellowamulet" then
                            pcall(player.AnimState.ClearBloomEffectHandle, player.AnimState)
                        end
                    end)
                end

                -- 1) Host / Solo Exact Combat & Work Events
                if type(inst.ListenForEvent) == "function" then
                    inst:ListenForEvent("onhitother", function(player, data)
                        if not HS_HITFEEL or not HS_HITFEEL.IsActive() then return end
                        if type(data) ~= "table" or data.target == nil then return end
                        local tx, ty, tz = SafePos(data.target)
                        if tx == nil then return end
                        local px, py, pz = SafePos(player)
                        local dmg = (type(data.damage) == "number") and data.damage or 34.0
                        local is_epic = (type(data.target.HasTag) == "function") and data.target:HasTag("epic")
                        local heavy = (dmg >= 60.0) or is_epic
                        local inten = math.max(0.65, math.min(1.55, 0.70 + dmg / 85.0))
                        if is_epic then inten = math.min(1.60, inten + 0.15) end
                        local style = HS_HITFEEL.ClassifyStyle(player, data.stimuli, heavy)
                        HS_HITFEEL.EmitImpact(tx, ty, tz, px, py, pz, inten, style, false, false, data.target)
                    end)

                    local function OnWorkHit(player, data)
                        if not HS_HITFEEL or not HS_HITFEEL.IsActive() then return end
                        if type(data) ~= "table" or data.target == nil then return end
                        local tx, ty, tz = SafePos(data.target)
                        if tx == nil then return end
                        local px, py, pz = SafePos(player)
                        local work_hint = "CHOP"
                        if type(data.target.HasTag) == "function" then
                            if data.target:HasTag("MINE_workable") or data.target:HasTag("boulder") then
                                work_hint = "MINE"
                            elseif data.target:HasTag("HAMMER_workable") then
                                work_hint = "MINE"
                            end
                        end
                        local style = HS_HITFEEL.ClassifyStyle(player, work_hint, false)
                        HS_HITFEEL.EmitImpact(tx, ty, tz, px, py, pz, 0.90, style, false, true, data.target)
                    end
                    inst:ListenForEvent("working", OnWorkHit)
                    inst:ListenForEvent("finishedwork", OnWorkHit)

                    inst:ListenForEvent("attacked", function(player, data)
                        if not HS_HITFEEL or not HS_HITFEEL.IsActive() then return end
                        local px, py, pz = SafePos(player)
                        if px == nil then return end
                        local ax, ay, az = px + 1.0, py, pz
                        local dmg = 25.0
                        if type(data) == "table" then
                            if data.attacker ~= nil then
                                local x, y, z = SafePos(data.attacker)
                                if x ~= nil then ax, ay, az = x, y, z end
                            end
                            if type(data.damage) == "number" then
                                dmg = data.damage
                            end
                        end
                        local inten = math.max(0.75, math.min(1.50, 0.72 + dmg / 80.0))
                        local style = (dmg >= 55.0) and 1 or 0
                        HS_HITFEEL.EmitImpact(px, py, pz, ax, ay, az, inten, style, true, false, player)
                    end)
                end

                -- 2) Public-Server Remote Client Melee / Work Fallback Observer
                if type(inst.DoPeriodicTask) == "function" then
                    inst:DoPeriodicTask(0.05, function()
                        if not HS_HITFEEL or not HS_HITFEEL.IsActive() then return end
                        if inst ~= GLOBAL.ThePlayer or (inst.IsValid and not inst:IsValid()) then return end
                        if inst.components ~= nil and inst.components.combat ~= nil then return end
                        local as = inst.AnimState
                        if as == nil or type(as.IsCurrentAnimation) ~= "function" then return end
                        local is_atk = as:IsCurrentAnimation("atk") or as:IsCurrentAnimation("atk_pre")
                            or as:IsCurrentAnimation("spearjab") or as:IsCurrentAnimation("whip")
                            or as:IsCurrentAnimation("slingshot_shoot")
                        if not is_atk then return end
                        local px, py, pz = SafePos(inst)
                        local sim = rawget(GLOBAL, "TheSim")
                        if px == nil or sim == nil or type(sim.FindEntities) ~= "function" then return end
                        local ok, ents = pcall(sim.FindEntities, sim, px, 0, pz, 4.5, { "_combat" }, { "INLIMBO", "FX", "DECOR", "player" })
                        if not ok or type(ents) ~= "table" then return end
                        for j = 1, #ents do
                            local e = ents[j]
                            if e ~= nil and e.AnimState ~= nil and type(e.AnimState.IsCurrentAnimation) == "function" and e.AnimState:IsCurrentAnimation("hit") then
                                local tx, ty, tz = SafePos(e)
                                if tx ~= nil then
                                    local is_epic = (type(e.HasTag) == "function") and e:HasTag("epic")
                                    local style = HS_HITFEEL.ClassifyStyle(inst, nil, is_epic)
                                    HS_HITFEEL.EmitImpact(tx, ty, tz, px, py, pz, is_epic and 1.15 or 0.95, style, false, false, e)
                                end
                            end
                        end
                    end)
                end
            end)
        end)
    end

    -- 3) Public-Server & Client-Only FX Prefab Impact Hooks (0-desync, deduplicated against Host events)
    if type(AddPrefabPostInit) == "function" then
        local FX_WORK_HINT = {
            impact               = false,
            hitsparks_fx         = false,
            hitsparks_piercing_fx = false,
            hitsparks_reflect_fx = false,
            planar_hit_fx        = false,
            pine_needles_chop    = "CHOP",
            mining_fx            = "MINE",
            mining_ice_fx        = "MINE",
            mining_moonglass_fx  = "MINE",
        }
        for fx_prefab, work_hint in pairs(FX_WORK_HINT) do
            AddPrefabPostInit(fx_prefab, function(inst)
                if inst == nil or type(inst.DoTaskInTime) ~= "function" then return end
                inst:DoTaskInTime(0, function()
                    if not HS_HITFEEL or not HS_HITFEEL.IsActive() then return end
                    if inst.IsValid and not inst:IsValid() then return end
                    local player = rawget(GLOBAL, "ThePlayer")
                    local px, py, pz = SafePos(player)
                    local fx, fy, fz = SafePos(inst)
                    if fx == nil then return end
                    if px ~= nil then
                        local ddx = fx - px
                        local ddz = fz - pz
                        if (ddx * ddx + ddz * ddz) > 42.25 then return end -- ignore far-away background FX (>6.5 tiles)
                    end
                    local is_work = (work_hint == "CHOP" or work_hint == "MINE")
                    local tx, ty, tz = fx, fy, fz
                    local dedup_key = nil
                    local sim = rawget(GLOBAL, "TheSim")
                    if sim ~= nil and type(sim.FindEntities) == "function" then
                        local must = is_work and { "CHOP_workable" } or { "_combat" }
                        if work_hint == "MINE" then must = { "MINE_workable" } end
                        local ok, ents = pcall(sim.FindEntities, sim, fx, 0, fz, 1.8, must, { "INLIMBO", "FX", "DECOR" })
                        if ok and type(ents) == "table" then
                            local best_d2 = 9.0
                            for j = 1, #ents do
                                local e = ents[j]
                                if e ~= nil and e ~= player then
                                    local ex, ey, ez = SafePos(e)
                                    if ex ~= nil then
                                        local d2 = (ex - fx) * (ex - fx) + (ez - fz) * (ez - fz)
                                        if d2 < best_d2 then
                                            best_d2 = d2
                                            tx, ty, tz = ex, ey, ez
                                            dedup_key = e
                                        end
                                    end
                                end
                            end
                        end
                    end
                    if dedup_key == nil then
                        dedup_key = fx_prefab .. ":" .. tostring(math.floor(fx * 2.0 + 0.5)) .. ":" .. tostring(math.floor(fz * 2.0 + 0.5))
                    end
                    local style = HS_HITFEEL.ClassifyStyle(player, is_work and work_hint or nil, fx_prefab == "planar_hit_fx")
                    local inten = is_work and 0.88 or ((fx_prefab == "planar_hit_fx" or fx_prefab == "hitsparks_piercing_fx") and 1.12 or 0.95)
                    HS_HITFEEL.EmitImpact(tx, ty, tz, px, py, pz, inten, style, false, is_work, dedup_key)
                end)
            end)
        end
    end
end

if type(AddClassPostConstruct) == "function" then
    local function HookStormOverlayWidget(widget_path, reg_tbl, child_key, hook_flag)
        AddClassPostConstruct(widget_path, function(w)
            reg_tbl[w] = true
            local function HideNow(self)
                if self.inst and self.inst.entity then
                    pcall(self.inst.entity.Hide, self.inst.entity, false)
                end
                local ch = child_key and self[child_key] or nil
                if ch and ch.inst and ch.inst.entity then
                    pcall(ch.inst.entity.Hide, ch.inst.entity, false)
                end
            end
            if type(w.OnUpdate) == "function" and not w[hook_flag] then
                w[hook_flag] = true
                local orig_onupdate = w.OnUpdate
                w.OnUpdate = function(self, ...)
                    local r = orig_onupdate(self, ...)
                    if HS_VF.IsSandFilterActive() then
                        HideNow(self)
                    end
                    return r
                end
            end
            if HS_VF.IsSandFilterActive() then
                HideNow(w)
            end
        end)
    end
    HookStormOverlayWidget("widgets/sandover", HS_VF.vf_sandover_widgets, "dust", "_hs_sand_hooked")
    HookStormOverlayWidget("widgets/moonstormover", HS_VF.vf_moonstormover_widgets, "dust", "_hs_moonstorm_hooked")
    HookStormOverlayWidget("widgets/miasmaover", HS_VF.vf_miasmaover_widgets, "clouds", "_hs_miasma_hooked")
end

-- Diagnostic & live per-effect console helpers:
--   c_hsvisual()                  - print active toggles + live GPU/VRAM telemetry
--   c_hslatency()                 - print D3D9Ex queue latency + 240Hz VFX + flick-click rescue stats
--   c_hsopt("af16"|...| "off", [true|false])
--   c_hsbench([true|false])       - pin/unpin compact HUD benchmark strip
--   c_hshud([mode|lang])          - switch HUD compact/detail/on/off & auto/zh/en live
local function PrintVisualReport()
    local ui_zh = ResolveUiIsZh()
    local names = ui_zh
        and { [0] = "原版纯净(0)", [1] = "护眼高清(1)", [2] = "官方手绘重制(2)", [3] = "自定义(3)" }
        or { [0] = "Vanilla(0)", [1] = "EyeCareHD(1)", [2] = "HandPaintedRemaster(2)", [3] = "Custom(3)" }
    local fl = GetActiveVisualFlags()
    local fnV = rawget(GLOBAL, "HyperSmooth_GetVisualStats")
    local fnP = rawget(GLOBAL, "HyperSmooth_GetVisualPerf")
    local line1 = ui_zh
        and string.format(
            "[HyperSmooth 画质] 方案=%s | 开关(AF16=%s 光照=%s 防虚=%s 锐化=%s 接地影=%s 近岸=%s 柔光=%s 色调=%s 暗夜=%s) | 游戏泛光=%s",
            names[current_visual_preset] or tostring(current_visual_preset),
            tostring(fl.af16), tostring(fl.full_lm), tostring(fl.mip_sharp), tostring(fl.cas), tostring(fl.ao),
            tostring(fl.env), tostring(fl.soft_bloom), tostring(fl.tone), tostring(fl.dark_clarity), tostring(user_bloom_enabled))
        or string.format(
            "[HyperSmooth Visual] mode=%s | flags(af16=%s lm=%s mip=%s cas=%s ao=%s env=%s softBloom=%s tone=%s dark=%s) | gameBloom=%s",
            names[current_visual_preset] or tostring(current_visual_preset),
            tostring(fl.af16), tostring(fl.full_lm), tostring(fl.mip_sharp), tostring(fl.cas), tostring(fl.ao),
            tostring(fl.env), tostring(fl.soft_bloom), tostring(fl.tone), tostring(fl.dark_clarity), tostring(user_bloom_enabled))
    if type(fnV) == "function" then
        local ok, af, hw, hits, lmp, lms, mipOk, mipVal, mipHits = pcall(fnV)
        if ok then
            line1 = line1 .. (ui_zh
                and string.format(" | 过滤=%dx(硬件上限%.0fx 命中=%d) 光照=%.1fx 纹理偏移=%.2f(生效=%s 命中=%d)",
                    af or 1, hw or 1, hits or 0, lms or 0.5, mipVal or 0.0, tostring(mipOk == true), mipHits or 0)
                or string.format(" | AF=%dx (hw=%.0fx hits=%d) LM=%.1fx MipBias=%.2f(ok=%s hits=%d)",
                    af or 1, hw or 1, hits or 0, lms or 0.5, mipVal or 0.0, tostring(mipOk == true), mipHits or 0))
        end
    end
    if type(fnP) == "function" then
        local ok, hdAct, progs, mStr, wMs, pMs, bMs, gMs, vCur, vPk, vBud = pcall(fnP)
        if ok then
            GLOBAL.print(line1)
            GLOBAL.print(ui_zh
                and string.format(
                    "[HyperSmooth 性能] 世界着色器=%d (强度=%.2f) | 总忙时=%.2fms (世界=%.2fms 后处理=%.2fms GPU排空=%.2fms) | 显存=%.0fMB (峰值=%.0fMB / 预算=%.0fMB)",
                    progs or 0, mStr or 0,
                    bMs or 0, wMs or 0, pMs or 0, gMs or 0, vCur or 0, vPk or 0, vBud or 0)
                or string.format(
                    "[HyperSmooth Perf] world_progs=%d (active_str=%.2f) | Busy=%.2fms (World=%.2fms Post=%.2fms GpuDrain=%.2fms) | VRAM=%.0fMB (Peak=%.0fMB / Budget=%.0fMB)",
                    progs or 0, mStr or 0,
                    bMs or 0, wMs or 0, pMs or 0, gMs or 0, vCur or 0, vPk or 0, vBud or 0))
            return
        end
    end
    GLOBAL.print(line1 .. (ui_zh and " (未加载 dinput8.dll 桥接)" or " (no dinput8.dll bridge)"))
end

local function PrintLatencyReport()
    local ui_zh = ResolveUiIsZh()
    local fnL = rawget(GLOBAL, "HyperSmooth_GetLatencyStats")
    local fnH = rawget(GLOBAL, "HyperSmooth_GetHostPerf")
    local luaLine = ui_zh
        and string.format(
            "[HyperSmooth 延迟/输入] 低延迟=%s | 操作(瞬时走位=%d 走位停顿=%d 急甩刷新=%d 急甩防漏=%d 改键点击=%d 240镜头=%d 飘字=%d) | 制作缓存(重建=%d 省Has=%d 延后UI=%d) | 跳过冗余(地图=%d 放置=%d 部署=%d)",
            tostring(current_low_latency),
            latency_stats.wasd_instant_rpcs,
            latency_stats.walk_cancels,
            latency_stats.flick_refreshes,
            latency_stats.flick_rescues,
            latency_stats.mod_click_rescues,
            latency_stats.cam240_frames,
            latency_stats.followtext_240,
            latency_stats.craft_rebuilds,
            latency_stats.craft_has_saved,
            latency_stats.craft_ui_deferred,
            latency_stats.map_skip,
            latency_stats.placer_skip,
            latency_stats.deploy_skip)
        or string.format(
            "[HyperSmooth Latency] LowLat=%s | Lua(WASD_instant=%d, WalkCancel=%d, FlickRefresh=%d, FlickRescued=%d, ModClickRescued=%d, Cam240=%d, FollowText240=%d) | CraftZeroStall(rebuilds=%d hasSaved=%d uiDeferred=%d) | UiSkip(map=%d placer=%d deploy=%d)",
            tostring(current_low_latency),
            latency_stats.wasd_instant_rpcs,
            latency_stats.walk_cancels,
            latency_stats.flick_refreshes,
            latency_stats.flick_rescues,
            latency_stats.mod_click_rescues,
            latency_stats.cam240_frames,
            latency_stats.followtext_240,
            latency_stats.craft_rebuilds,
            latency_stats.craft_has_saved,
            latency_stats.craft_ui_deferred,
            latency_stats.map_skip,
            latency_stats.placer_skip,
            latency_stats.deploy_skip)
    if type(fnL) == "function" then
        local ok, exAct, curLat, origLat, gpuMs, gpuDrains, vfxOk, vfxCmds, vfxPts, mipOk, mipVal, lightOk, lightPts, lmSwapOk = pcall(fnL)
        if ok then
            GLOBAL.print(luaLine)
            GLOBAL.print(ui_zh
                and string.format(
                    "[HyperSmooth 原生队列] D3D9Ex低延迟=%s (帧队列=%d/%d) | GPU排空=%.2fms (%d次) | 240Hz粒子=%s (%d命令/%d点) | 240Hz光源=%s (%d个) | 光照图热切=%s | Mip偏移=%s (%.2f)",
                    tostring(exAct == true), curLat or 0, origLat or 0,
                    gpuMs or 0, gpuDrains or 0,
                    tostring(vfxOk == true), vfxCmds or 0, vfxPts or 0,
                    tostring(lightOk == true), lightPts or 0,
                    tostring(lmSwapOk == true),
                    tostring(mipOk == true), mipVal or 0.0)
                or string.format(
                    "[HyperSmooth Native] D3D9ExReflex=%s (MaxFrameLat=%d/%d) | GpuDrain=%.2fms (cnt=%d) | VFX240=%s (cmds=%d pts=%d) | Light240=%s (cnt=%d) | LMHotSwap=%s | MipHook=%s (bias=%.2f)",
                    tostring(exAct == true), curLat or 0, origLat or 0,
                    gpuMs or 0, gpuDrains or 0,
                    tostring(vfxOk == true), vfxCmds or 0, vfxPts or 0,
                    tostring(lightOk == true), lightPts or 0,
                    tostring(lmSwapOk == true),
                    tostring(mipOk == true), mipVal or 0.0))
            if type(fnH) == "function" then
                local okH, fdOk, fdCalls, fdMs, fdMB, fdFb, c2Ok, c2Calls, c2MB, c2Ms, asOk, asInits, asSteps, asMs, asFb = pcall(fnH)
                if okH then
                    GLOBAL.print(ui_zh
                        and string.format(
                            "[HyperSmooth 宿主加速] 极速存档(%s)=%d次(%.1fMB %.2fms 回退=%d) | 解压(%s)=%d次(%.1fMB %.2fms) | 极速寻路(%s)=%d次/%d步(%.2fms 回退=%d)",
                            tostring(fdOk == true), fdCalls or 0, fdMB or 0, fdMs or 0, fdFb or 0,
                            tostring(c2Ok == true), c2Calls or 0, c2MB or 0, c2Ms or 0,
                            tostring(asOk == true), asInits or 0, asSteps or 0, asMs or 0, asFb or 0)
                        or string.format(
                            "[HyperSmooth Host] FastDump(%s): calls=%d (%.1fMB %.2fms fb=%d) | Compress2(%s): calls=%d (%.1fMB %.2fms) | FastAStar(%s): inits=%d steps=%d (%.2fms fb=%d)",
                            tostring(fdOk == true), fdCalls or 0, fdMB or 0, fdMs or 0, fdFb or 0,
                            tostring(c2Ok == true), c2Calls or 0, c2MB or 0, c2Ms or 0,
                            tostring(asOk == true), asInits or 0, asSteps or 0, asMs or 0, asFb or 0))
                end
            end
            local fnR = rawget(GLOBAL, "HyperSmooth_GetRenderOptStats")
            if type(fnR) == "function" then
                local okR, glC, glH, uC, uH, fsQ, fsH, djH, djPk = pcall(fnR)
                if okR then
                    local glPct = (glC and glC > 0) and (100.0 * (glH or 0) / glC) or 0.0
                    local uPct = (uC and uC > 0) and (100.0 * (uH or 0) / uC) or 0.0
                    GLOBAL.print(ui_zh
                        and string.format(
                            "[HyperSmooth 渲染优化] GL状态缓存=%.1f%%(%d/%d) | Uniform缓存=%.1f%%(%d/%d) | 负缓存=%d/%d | 去抖动=%d(峰值=%.2fms)",
                            glPct, glH or 0, glC or 0, uPct, uH or 0, uC or 0, fsH or 0, fsQ or 0, djH or 0, djPk or 0.0)
                        or string.format(
                            "[HyperSmooth RenderOpt] GLState=%.1f%% (%d/%d) | GLUniform=%.1f%% (%d/%d) | FsNeg=%d/%d | DeJitter=%d (peak=%.2fms)",
                            glPct, glH or 0, glC or 0, uPct, uH or 0, uC or 0, fsH or 0, fsQ or 0, djH or 0, djPk or 0.0))
                end
            end
            local fnB = rawget(GLOBAL, "HyperSmooth_GetRenderBackend")
            local backendStr = "D3D9"
            if type(fnB) == "function" then
                local okB, rawBe, renderer = pcall(fnB)
                if okB then
                    local isGl = IsRenderBackendOpenGL(rawBe)
                    if ui_zh then
                        backendStr = (isGl and "原生 OpenGL ES2" or "ANGLE D3D9") .. (type(renderer) == "string" and (" (" .. renderer .. ")") or "")
                    else
                        backendStr = (isGl and "OpenGL ES2" or "ANGLE D3D9") .. (type(renderer) == "string" and (" (" .. renderer .. ")") or "")
                    end
                end
            end
            local fnVb = rawget(GLOBAL, "HyperSmooth_GetVbPoolStats")
            if type(fnVb) == "function" then
                local okV, vh, vm, vrec, vact, vcnt, vkb = pcall(fnVb)
                if okV then
                    local vtot = (vh or 0) + (vm or 0)
                    local vpct = (vtot > 0) and (100.0 * (vh or 0) / vtot) or 0.0
                    GLOBAL.print(ui_zh
                        and string.format(
                            "[HyperSmooth 渲染/缓冲池] 后端=%s | VBPool命中=%.1f%% (%d/%d 回收=%d 活跃=%d 池=%d个 %.0fKB)",
                            backendStr, vpct, vh or 0, vtot, vrec or 0, vact or 0, vcnt or 0, vkb or 0.0)
                        or string.format(
                            "[HyperSmooth Render/VBPool] Backend=%s | VBPool=%.1f%% (%d/%d rec=%d act=%d pool=%d %.0fKB)",
                            backendStr, vpct, vh or 0, vtot, vrec or 0, vact or 0, vcnt or 0, vkb or 0.0))
                end
            else
                GLOBAL.print((ui_zh and "[HyperSmooth 渲染] 后端=" or "[HyperSmooth Render] Backend=") .. backendStr)
            end
            local fnSb = rawget(GLOBAL, "HyperSmooth_GetSpriteBatchStats")
            if type(fnSb) == "function" then
                local okSb, sbAct, sbIn, sbBat, sbFlu, sbVerts, sbByp, sbProgs = pcall(fnSb)
                if okSb then
                    local sbRed = (sbBat and sbBat > 0 and sbBat >= (sbFlu or 0))
                        and (100.0 * (sbBat - (sbFlu or 0)) / sbBat) or 0.0
                    local avgPerFlush = (sbFlu and sbFlu > 0) and ((sbBat or 0) / sbFlu) or 0.0
                    GLOBAL.print(ui_zh
                        and string.format(
                            "[HyperSmooth 2D合批] 启用=%s (着色器=%d) | 合并=%d -> %d次DrawCall (削减=%.1f%%, 均=%.1f精灵/批) | 顶点=%d 旁路=%d",
                            tostring(sbAct == true), sbProgs or 0, sbBat or 0, sbFlu or 0, sbRed, avgPerFlush, sbVerts or 0, sbByp or 0)
                        or string.format(
                            "[HyperSmooth SpriteBatch] Active=%s (progs=%d) | Coalesced=%d -> %d draws (-%.1f%%, avg=%.1f/batch) | verts=%d bypass=%d",
                            tostring(sbAct == true), sbProgs or 0, sbBat or 0, sbFlu or 0, sbRed, avgPerFlush, sbVerts or 0, sbByp or 0))
                end
            end
            local fnNet = rawget(GLOBAL, "HyperSmooth_GetNetStats")
            if type(fnNet) == "function" then
                local okN, nConn, pAvg, pLast, lCur, lAvg, resend, txBps, rxBps, rImm, rOff = pcall(fnNet)
                if okN then
                    GLOBAL.print(ui_zh
                        and string.format(
                            "[HyperSmooth 网络/QoS] 已连接=%s | 延迟(均=%dms 瞬=%dms) | 丢包(当前=%.1f%% 平均=%.1f%%) | 重传=%d 上行=%.1fKB/s 下行=%.1fKB/s | 优先RPC(直达Ch0=%d 分流=%d)",
                            tostring(nConn == true), pAvg or -1, pLast or -1, lCur or 0.0, lAvg or 0.0,
                            resend or 0, (txBps or 0) / 1024.0, (rxBps or 0) / 1024.0, rImm or 0, rOff or 0)
                        or string.format(
                            "[HyperSmooth Net/QoS] Connected=%s | Ping(avg=%dms last=%dms) | Loss(cur=%.1f%% avg=%.1f%%) | Resend=%d Tx=%.1fKB/s Rx=%.1fKB/s | RpcQoS(imm=%d offCh0=%d)",
                            tostring(nConn == true), pAvg or -1, pLast or -1, lCur or 0.0, lAvg or 0.0,
                            resend or 0, (txBps or 0) / 1024.0, (rxBps or 0) / 1024.0, rImm or 0, rOff or 0))
                end
            end
            local fnSav = rawget(GLOBAL, "HyperSmooth_GetAsyncSaveStats")
            if type(fnSav) == "function" then
                local okS, sAct, sEnq, sCom, sBytes, sComp, sCompMs, sFlu, sFb, sErr, sIoMs = pcall(fnSav)
                if okS then
                    GLOBAL.print(ui_zh
                        and string.format(
                            "[HyperSmooth 异步存盘] 启用=%s | 入队=%d 完成=%d (%.2fMB) | 后台压缩=%d (%.1fms) | 刷盘=%d 回退=%d 错误=%d IO耗时=%.1fms",
                            tostring(sAct == true), sEnq or 0, sCom or 0, (sBytes or 0) / (1024.0 * 1024.0),
                            sComp or 0, sCompMs or 0.0, sFlu or 0, sFb or 0, sErr or 0, sIoMs or 0.0)
                        or string.format(
                            "[HyperSmooth AsyncSave] Active=%s | enq=%d ok=%d (%.2fMB) | comp=%d (%.1fms) | flush=%d fb=%d err=%d io=%.1fms",
                            tostring(sAct == true), sEnq or 0, sCom or 0, (sBytes or 0) / (1024.0 * 1024.0),
                            sComp or 0, sCompMs or 0.0, sFlu or 0, sFb or 0, sErr or 0, sIoMs or 0.0))
                end
            end
            return
        end
    end
    GLOBAL.print(luaLine .. (ui_zh and " (未加载 dinput8.dll 桥接)" or " (no dinput8.dll bridge)"))
end

rawset(GLOBAL, "c_hsvisual", PrintVisualReport)
rawset(GLOBAL, "c_hslatency", PrintLatencyReport)
rawset(GLOBAL, "c_hsbatch", function(enabled)
    local fnSet = rawget(GLOBAL, "HyperSmooth_SetSpriteBatch")
    if type(fnSet) ~= "function" then
        GLOBAL.print("[HyperSmooth] dinput8.dll SpriteBatch bridge not loaded.")
        return false
    end
    if enabled == nil then
        local fnGet = rawget(GLOBAL, "HyperSmooth_GetSpriteBatchStats")
        local ok, cur = pcall(fnGet)
        enabled = not (ok and cur == true)
    end
    local ok, res = pcall(fnSet, enabled and true or false)
    GLOBAL.print(string.format("[HyperSmooth] 2D SpriteBatch -> %s", (ok and res == true) and "ON" or "OFF"))
    return ok and res == true
end)

local OPT_ALIASES = {
    af16 = "af16", af = "af16",
    lightmap = "full_lm", lm = "full_lm", full_lm = "full_lm",
    mip = "mip_sharp", mip_sharp = "mip_sharp", lod = "mip_sharp",
    cas = "cas", sharpen = "cas", bcas = "cas",
    ao = "ao", contact_ao = "ao",
    env = "env", calm_env = "env",
    bloom = "soft_bloom", soft_bloom = "soft_bloom",
    tone = "tone", storybook = "tone", grade = "tone",
    dark = "dark_clarity", dark_clarity = "dark_clarity", night = "dark_clarity",
    filter = "clean_filter", clean = "clean_filter", clean_filter = "clean_filter", sanity = "clean_filter",
}

local function HasAnyCleanFilterTune(tn)
    return (tn.sanity_color or 0) > 0.5
        or (tn.distort_free or 0) > 0.5
        or (tn.lunacy_filter or 0) > 0.5
        or (tn.sand_filter or 0) > 0.5
        or ClampTuneValue("snow_cap", tn.snow_cap) < 0.999
end

local function HasAnyGradingTune(tn)
    return math.abs(ClampTuneValue("exposure", tn.exposure)) > 0.001
        or math.abs(ClampTuneValue("temp", tn.temp)) > 0.001
        or math.abs(ClampTuneValue("tint", tn.tint)) > 0.001
        or math.abs(ClampTuneValue("contrast", tn.contrast)) > 0.001
        or math.abs(ClampTuneValue("lightness", tn.lightness)) > 0.001
        or math.abs(ClampTuneValue("gamma", tn.gamma) - 1.0) > 0.001
        or math.abs(ClampTuneValue("sat", tn.sat) - 1.0) > 0.001
        or math.abs(ClampTuneValue("vibrance", tn.vibrance)) > 0.001
        or ClampTuneValue("filmic", tn.filmic) > 0.001
        or ClampTuneValue("hl_desat", tn.hl_desat) > 0.001
        or ClampTuneValue("vignette", tn.vignette) > 0.001
        or ClampTuneValue("grain", tn.grain) > 0.001
        or math.abs(ClampTuneValue("slope_r", tn.slope_r) - 1.0) > 0.001
        or math.abs(ClampTuneValue("slope_g", tn.slope_g) - 1.0) > 0.001
        or math.abs(ClampTuneValue("slope_b", tn.slope_b) - 1.0) > 0.001
        or math.abs(ClampTuneValue("offset_r", tn.offset_r)) > 0.001
        or math.abs(ClampTuneValue("offset_g", tn.offset_g)) > 0.001
        or math.abs(ClampTuneValue("offset_b", tn.offset_b)) > 0.001
        or math.abs(ClampTuneValue("power_r", tn.power_r) - 1.0) > 0.001
        or math.abs(ClampTuneValue("power_g", tn.power_g) - 1.0) > 0.001
        or math.abs(ClampTuneValue("power_b", tn.power_b) - 1.0) > 0.001
end

local function HasAnyWorldStudioTune(tn)
    return ClampTuneValue("surface_light", tn.surface_light) > 0.001
        or ClampTuneValue("shadow_density", tn.shadow_density) > 0.001
        or ClampTuneValue("glint_str", tn.glint_str) > 0.001
end

local function HasAnyCustomActive()
    return EncodeCustomVisMask(custom_vis_flags) > 0
        or ClampTuneValue("vanilla_cc", vis_tune.vanilla_cc) < 0.999
        or HasAnyCleanFilterTune(vis_tune)
        or HasAnyWorldStudioTune(vis_tune)
        or ClampTuneValue("sprite_detail", vis_tune.sprite_detail) > 0.001
        or ClampTuneValue("ground_detail", vis_tune.ground_detail) > 0.001
        or math.abs(ClampTuneValue("anim_spline", vis_tune.anim_spline) - TUNE_BOUNDS.anim_spline.default) > 0.001
        or math.abs(ClampTuneValue("anim_crossfade", vis_tune.anim_crossfade) - TUNE_BOUNDS.anim_crossfade.default) > 0.1
        or ClampTuneValue("hitfeel_enabled", vis_tune.hitfeel_enabled) > 0.5
        or ClampTuneValue("vfx_fire_embers", vis_tune.vfx_fire_embers) > 0.001
        or ClampTuneValue("vfx_ambient_motes", vis_tune.vfx_ambient_motes) > 0.001
        or ClampTuneValue("vfx_footsteps", vis_tune.vfx_footsteps) > 0.001
        or ClampTuneValue("vol_lightrays", vis_tune.vol_lightrays) > 0.001
        or ClampTuneValue("vol_cloud_shade", vis_tune.vol_cloud_shade) > 0.001
        or ClampTuneValue("vol_canopy_shade", vis_tune.vol_canopy_shade) > 0.001
        or ClampTuneValue("ocean_pbr", vis_tune.ocean_pbr) > 0.001
        or ClampTuneValue("ocean_sky_refl", vis_tune.ocean_sky_refl) > 0.001
        or ClampTuneValue("ocean_sun_glow", vis_tune.ocean_sun_glow) > 0.001
        or ClampTuneValue("ocean_hide_waves", vis_tune.ocean_hide_waves) > 0.5
        or ClampTuneValue("vol_edge_fog", vis_tune.vol_edge_fog) > 0.001
        or ClampTuneValue("vol_ground_fog", vis_tune.vol_ground_fog) > 0.001
        or ClampTuneValue("vol_lightrays_everywhere", vis_tune.vol_lightrays_everywhere) > 0.5
        or (ClampTuneValue("gi_mode", vis_tune.gi_mode) > 0 and ClampTuneValue("gi_strength", vis_tune.gi_strength) > 0.001)
end

local function SnapshotFlagsToCustom()
    if current_visual_preset ~= 3 then
        local cur = GetActiveVisualFlags()
        local cur_tn = GetActiveVisTune()
        custom_vis_flags.af16         = cur.af16
        custom_vis_flags.full_lm      = cur.full_lm
        custom_vis_flags.cas          = cur.cas
        custom_vis_flags.ao           = cur.ao
        custom_vis_flags.env          = cur.env
        custom_vis_flags.soft_bloom   = cur.soft_bloom
        custom_vis_flags.tone         = cur.tone
        custom_vis_flags.mip_sharp    = cur.mip_sharp
        custom_vis_flags.dark_clarity = cur.dark_clarity
        custom_vis_flags.clean_filter = cur.clean_filter
        for i = 1, #TUNE_KEYS do
            local tk = TUNE_KEYS[i]
            vis_tune[tk] = cur_tn[tk]
        end
    end
end

local function EnsureFlagTuneOnToggle(field, enabled)
    if field == "clean_filter" then
        if enabled then
            vis_tune.sanity_color  = 1
            vis_tune.distort_free  = 1
            vis_tune.lunacy_filter = 1
            vis_tune.sand_filter   = 1
            if ClampTuneValue("snow_cap", vis_tune.snow_cap) >= 0.999 then
                vis_tune.snow_cap = 0.65
            end
        else
            vis_tune.sanity_color  = 0
            vis_tune.distort_free  = 0
            vis_tune.lunacy_filter = 0
            vis_tune.sand_filter   = 0
            vis_tune.snow_cap      = 1.00
        end
        return
    end
    if not enabled then return end
    if field == "cas" then
        if ClampTuneValue("sharp", vis_tune.sharp) <= 0.001
            and ClampTuneValue("ink", vis_tune.ink) <= 0.001
            and ClampTuneValue("dither", vis_tune.dither) <= 0.001 then
            vis_tune.sharp  = TUNE_BOUNDS.sharp.default
            vis_tune.ink    = TUNE_BOUNDS.ink.default
            vis_tune.dither = TUNE_BOUNDS.dither.default
        end
    elseif field == "mip_sharp" then
        if ClampTuneValue("mip_bias", vis_tune.mip_bias) > -0.01 then
            vis_tune.mip_bias = TUNE_BOUNDS.mip_bias.default
        end
    elseif field == "ao" then
        if ClampTuneValue("ao_str", vis_tune.ao_str) <= 0.001 then
            vis_tune.ao_str = TUNE_BOUNDS.ao_str.default
        end
    elseif field == "env" then
        if ClampTuneValue("env_str", vis_tune.env_str) <= 0.001 then
            vis_tune.env_str = TUNE_BOUNDS.env_str.default
        end
    elseif field == "dark_clarity" then
        if ClampTuneValue("dark_str", vis_tune.dark_str) <= 0.001 then
            vis_tune.dark_str = TUNE_BOUNDS.dark_str.default
        end
    elseif field == "soft_bloom" then
        if ClampTuneValue("bloom_str", vis_tune.bloom_str) <= 0.001 then
            vis_tune.bloom_str = TUNE_BOUNDS.bloom_str.default
        end
    elseif field == "tone" then
        if not HasAnyGradingTune(vis_tune) then
            local p2 = PRESET_TUNE[2]
            vis_tune.exposure = p2.exposure
            vis_tune.temp     = p2.temp
            vis_tune.tint     = p2.tint
            vis_tune.contrast = p2.contrast
            vis_tune.sat      = p2.sat
            vis_tune.vibrance = p2.vibrance
            vis_tune.filmic       = p2.filmic
            vis_tune.hl_desat     = p2.hl_desat
            vis_tune.tonemap_mode = p2.tonemap_mode
            vis_tune.sun_fill     = 0.00
            vis_tune.vignette     = p2.vignette
        end
    end
end

local GRADE_KEY_SET = {
    exposure = true, temp = true, tint = true, contrast = true, lightness = true, gamma = true,
    sat = true, vibrance = true, filmic = true, hl_desat = true, tonemap_mode = true, original_mix = true,
    slope_r = true, slope_g = true, slope_b = true, offset_r = true, offset_g = true, offset_b = true,
    power_r = true, power_g = true, power_b = true, vignette = true, grain = true,
}
local BLOOM_KEY_SET = {
    bloom_str = true, bloom_thresh = true, bloom_knee = true, bloom_chr = true, bloom_prot = true,
    bloom_warmth = true, bloom_spread = true, bloom_compress = true,
    glow_tail = true, light_wrap = true, glow_rim = true, god_rays = true,
}
local FILTER_KEY_SET = {
    snow_cap = true, sanity_color = true, distort_free = true, lunacy_filter = true, sand_filter = true,
}

local function ApplyTuneValue(field, val, defer_sync)
    if type(field) ~= "string" or TUNE_BOUNDS[field] == nil then return false end
    local clamped = ClampTuneValue(field, val)
    if field == "walk_damping" then
        HS_CFG.WALK_DAMPING = clamped
        vis_tune.walk_damping = clamped
        return true
    elseif field == "camera_damping" then
        HS_CFG.CAMERA_DAMPING = clamped
        vis_tune.camera_damping = clamped
        return true
    end
    SnapshotFlagsToCustom()
    vis_tune[field] = clamped
    if (field == "sharp" or field == "ink" or field == "dither") and clamped > 0.001 then
        custom_vis_flags.cas = true
    elseif field == "mip_bias" then
        custom_vis_flags.mip_sharp = (clamped < -0.001)
    elseif BLOOM_KEY_SET[field] then
        custom_vis_flags.soft_bloom = true
    elseif field == "ao_str" then
        custom_vis_flags.ao = (clamped > 0.001)
    elseif field == "env_str" then
        custom_vis_flags.env = (clamped > 0.001)
    elseif field == "dark_str" then
        custom_vis_flags.dark_clarity = (clamped > 0.001)
    elseif GRADE_KEY_SET[field] then
        custom_vis_flags.tone = HasAnyGradingTune(vis_tune)
    elseif FILTER_KEY_SET[field] then
        custom_vis_flags.clean_filter = HasAnyCleanFilterTune(vis_tune)
    end
    current_visual_preset = HasAnyCustomActive() and 3 or 0
    HS_CFG.active_builtin_id = nil
    visual_bench_timer = 12.0
    if not defer_sync then
        SyncToNativePlugin(true)
    end
    hud_dirty_now = true
    return true
end

rawset(GLOBAL, "c_hsopt", function(key, val)
    local ui_zh = ResolveUiIsZh()
    if type(key) ~= "string" then
        GLOBAL.print(ui_zh
            and "[HyperSmooth] 用法: c_hsopt('af16'|'lightmap'|'mip'|'cas'|'ao'|'env'|'bloom'|'tone'|'dark'|'filter'|'off', true|false)"
            or "[HyperSmooth] Usage: c_hsopt('af16'|'lightmap'|'mip'|'cas'|'ao'|'env'|'bloom'|'tone'|'dark'|'filter'|'off', true|false)")
        PrintVisualReport()
        return
    end
    local k = key:lower()
    if k == "walkdamp" or k == "walk_damp" or k == "walk_damping" then
        local nv = (type(val) == "number") and math.max(0.0, math.min(1.8, val))
            or ((val == false) and 0.0 or ((HS_CFG.WALK_DAMPING > 0.01) and 0.0 or 1.0))
        HS_CFG.WALK_DAMPING = nv
        GLOBAL.print(string.format("[HyperSmooth] walk_damping = %.2f", nv))
        return
    elseif k == "camdamp" or k == "cam_damp" or k == "camera_damping" then
        local nv = (type(val) == "number") and math.max(0.0, math.min(1.8, val))
            or ((val == false) and 0.0 or ((HS_CFG.CAMERA_DAMPING > 0.01) and 0.0 or 1.0))
        HS_CFG.CAMERA_DAMPING = nv
        GLOBAL.print(string.format("[HyperSmooth] camera_damping = %.2f", nv))
        return
    elseif k == "predlead" or k == "pred_lead" then
        local nv = (type(val) == "number") and math.max(0.0, math.min(1.5, val))
            or ((val == false) and 0.0 or ((HS_CFG.PRED_LEAD_SCALE > 0.01) and 0.0 or 1.0))
        HS_CFG.PRED_LEAD_SCALE = nv
        GLOBAL.print(string.format("[HyperSmooth] pred_lead_scale = %.2f", nv))
        return
    end
    if k == "off" or k == "vanilla" or k == "reset" then
        current_visual_preset = 0
        visual_bench_timer = 12.0
        SyncToNativePlugin(true)
        hud_dirty_now = true
        PrintVisualReport()
        return
    end
    local field = OPT_ALIASES[k]
    if not field then
        GLOBAL.print(ui_zh
            and ("[HyperSmooth] 未知选项 '" .. tostring(key) .. "'。可选: af16, lightmap, mip, cas, ao, env, bloom, tone, dark, filter, walkdamp, camdamp, predlead, off")
            or ("[HyperSmooth] Unknown option '" .. tostring(key) .. "'. Valid: af16, lightmap, mip, cas, ao, env, bloom, tone, dark, filter, walkdamp, camdamp, predlead, off"))
        return
    end
    SnapshotFlagsToCustom()
    if val == nil then
        custom_vis_flags[field] = not custom_vis_flags[field]
    else
        custom_vis_flags[field] = (val == true or val == 1)
    end
    EnsureFlagTuneOnToggle(field, custom_vis_flags[field])
    current_visual_preset = HasAnyCustomActive() and 3 or 0
    visual_bench_timer = 12.0
    SyncToNativePlugin(true)
    hud_dirty_now = true
    PrintVisualReport()
end)

local TUNE_ALIASES = {
    -- Sharpen / Ink / Bilateral / AURA / Texture
    sharp = "sharp", bcas = "sharp",
    ink = "ink", deconv = "ink",
    deconv_gate = "deconv_gate", gate = "deconv_gate",
    deconv_penetr = "deconv_penetr", penetr = "deconv_penetr",
    anti_ring = "anti_ring", ring = "anti_ring",
    dark_prot = "dark_prot", darkprot = "dark_prot",
    chroma_prot = "chroma_prot", chromaprot = "chroma_prot",
    noise_reduce = "noise_reduce", noise = "noise_reduce",
    range_sigma = "range_sigma", rsigma = "range_sigma",
    spatial_sigma = "spatial_sigma", ssigma = "spatial_sigma",
    noise_floor = "noise_floor", nfloor = "noise_floor",
    ar_thresh = "ar_thresh",
    ar_l_over = "ar_l_over", ar_l = "ar_l_over",
    ar_d_over = "ar_d_over", ar_d = "ar_d_over",
    dither = "dither",
    mip_bias = "mip_bias", mip = "mip_bias", lod = "mip_bias",
    -- Glow Pyramid & Air FX
    bloom_str = "bloom_str", bloom = "bloom_str",
    bloom_thresh = "bloom_thresh", thresh = "bloom_thresh",
    bloom_knee = "bloom_knee", knee = "bloom_knee",
    bloom_chr = "bloom_chr", bloom_chroma = "bloom_chr",
    bloom_prot = "bloom_prot",
    bloom_warmth = "bloom_warmth", warmth = "bloom_warmth",
    bloom_spread = "bloom_spread", spread = "bloom_spread",
    bloom_compress = "bloom_compress", compress = "bloom_compress",
    glow_tail = "glow_tail", tail = "glow_tail",
    light_wrap = "light_wrap", wrap = "light_wrap",
    glow_rim = "glow_rim", rim = "glow_rim",
    god_rays = "god_rays", rays = "god_rays",
    -- World Studio: AO/Env/Dark + 3D Surface Light + Ground Shadows + Ocean Caustics
    ao_str = "ao_str", ao = "ao_str",
    env_str = "env_str", env = "env_str",
    dark_str = "dark_str", dark = "dark_str",
    surface_light = "surface_light", sl = "surface_light",
    shade_warm = "shade_warm", swarm = "shade_warm",
    shade_contrast = "shade_contrast", scon = "shade_contrast",
    shade_cool = "shade_cool", scool = "shade_cool",
    shade_dark = "shade_dark", sdark = "shade_dark",
    shadow_density = "shadow_density", shadow = "shadow_density",
    shadow_length = "shadow_length", slen = "shadow_length",
    shadow_soft = "shadow_soft", ssoft = "shadow_soft",
    shadow_fade = "shadow_fade", sfade = "shadow_fade",
    shadow_sway = "shadow_sway", sway = "shadow_sway",
    shadow_smooth = "shadow_smooth", ssmooth = "shadow_smooth",
    shadow_tint_r = "shadow_tint_r", sh_r = "shadow_tint_r",
    shadow_tint_g = "shadow_tint_g", sh_g = "shadow_tint_g",
    shadow_tint_b = "shadow_tint_b", sh_b = "shadow_tint_b",
    shadow_night = "shadow_night", sh_night = "shadow_night",
    shadow_hd = "shadow_hd", shd = "shadow_hd",
    shadow_skip_nightmare = "shadow_skip_nightmare", snightmare = "shadow_skip_nightmare",
    shadow_entity_recv = "shadow_entity_recv", srecv = "shadow_entity_recv", entity_recv = "shadow_entity_recv",
    shadow_oval_keep = "shadow_oval_keep", soval = "shadow_oval_keep", oval_keep = "shadow_oval_keep",
    shadow_point_lights = "shadow_point_lights", spoint = "shadow_point_lights", sh_pt = "shadow_point_lights",
    shadow_point_strength = "shadow_point_strength", spstr = "shadow_point_strength", sh_pt_str = "shadow_point_strength",
    water_refl_str = "water_refl_str", water_refl = "water_refl_str", refl = "water_refl_str",
    water_refl_ripple = "water_refl_ripple", refl_ripple = "water_refl_ripple",
    wind_sway_enabled = "wind_sway_enabled", wind_sway = "wind_sway_enabled", foliage_sway = "wind_sway_enabled",
    wind_sway_strength = "wind_sway_strength", wind_amp = "wind_sway_strength",
    wind_wake_strength = "wind_wake_strength", wind_wake = "wind_wake_strength",
    glint_str = "glint_str", glint = "glint_str",
    glint_density = "glint_density",
    glint_grain = "glint_grain",
    glint_soft = "glint_soft",
    -- Cinematic Color Grading + ASC CDL + Film Atmo
    exp = "exposure", exposure = "exposure", ev = "exposure",
    temp = "temp", wb = "temp",
    tint = "tint",
    contrast = "contrast", con = "contrast",
    lightness = "lightness", light = "lightness",
    gamma = "gamma", gam = "gamma",
    sat = "sat", saturation = "sat",
    vibrance = "vibrance", vib = "vibrance",
    filmic = "filmic", aces = "filmic",
    hl_desat = "hl_desat", hldesat = "hl_desat",
    tonemap_mode = "tonemap_mode", tonemap = "tonemap_mode",
    sun_fill = "sun_fill", sunfill = "sun_fill",
    original_mix = "original_mix", origmix = "original_mix",
    slope_r = "slope_r", slope_g = "slope_g", slope_b = "slope_b",
    offset_r = "offset_r", offset_g = "offset_g", offset_b = "offset_b",
    power_r = "power_r", power_g = "power_g", power_b = "power_b",
    vignette = "vignette", vig = "vignette",
    grain = "grain",
    -- Reversible Vanilla Filters
    cc = "vanilla_cc", vanilla_cc = "vanilla_cc", lut = "vanilla_cc",
    snow = "snow_cap", snow_cap = "snow_cap",
    sanity = "sanity_color", sanity_color = "sanity_color",
    distort = "distort_free", distort_free = "distort_free",
    lunacy = "lunacy_filter", enlighten = "lunacy_filter", lunacy_filter = "lunacy_filter",
    sand = "sand_filter", sand_filter = "sand_filter",
    -- v2.9.5-B Pure Client-Side Combat Hit-Feel & Impact Presentation (Zero Screen Shake!)
    hitfeel = "hitfeel_enabled", hitfeel_enabled = "hitfeel_enabled",
    hitstop = "hitfeel_hitstop", hitfeel_hitstop = "hitfeel_hitstop",
    recoil = "hitfeel_recoil", hitfeel_recoil = "hitfeel_recoil",
    hitflash = "hitfeel_flash", hitfeel_flash = "hitfeel_flash",
    lunge = "hitfeel_campunch", hitfeel_lunge = "hitfeel_campunch",
    campunch = "hitfeel_campunch", hitfeel_campunch = "hitfeel_campunch",
    hitvfx = "hitfeel_vfx", hitfeel_vfx = "hitfeel_vfx",
    embers = "vfx_fire_embers", vfx_fire_embers = "vfx_fire_embers",
    motes = "vfx_ambient_motes", vfx_ambient_motes = "vfx_ambient_motes",
    footsteps = "vfx_footsteps", vfx_footsteps = "vfx_footsteps",
    lightrays = "vol_lightrays", vol_lightrays = "vol_lightrays",
    clouds = "vol_cloud_shade", vol_cloud_shade = "vol_cloud_shade",
    canopy = "vol_canopy_shade", vol_canopy_shade = "vol_canopy_shade",
}

rawset(GLOBAL, "c_hstune", function(key, val)
    if type(key) ~= "string" then
        local tn = GetActiveVisTune()
        GLOBAL.print(string.format(
            "[HyperSmooth Studio] sharp=%.2f ink=%.2f ring=%.2f mip=%.2f | bloom=%.2f warm=%+.2f rays=%.2f | 3d=%.2f shad=%.2f glint=%.2f | ev=%+.2f temp=%+.2f tint=%+.2f gam=%.2f sat=%.2f aces=%.2f | cc=%.2f snow=%.2f (coexist=%s)",
            tn.sharp, tn.ink, tn.anti_ring, tn.mip_bias, tn.bloom_str, tn.bloom_warmth, tn.god_rays,
            tn.surface_light, tn.shadow_density, tn.glint_str,
            tn.exposure, tn.temp, tn.tint, tn.gamma, tn.sat, tn.filmic,
            tn.vanilla_cc, tn.snow_cap, tostring(IsExternalBcasActive())))
        return
    end
    local k = key:lower()
    if k == "reset" then
        for tk, b in pairs(TUNE_BOUNDS) do vis_tune[tk] = b.default end
        SyncToNativePlugin(true)
        GLOBAL.print(L(
            "[HyperSmooth] 全部 80 项画质/光影/调色参数已重置为默认",
            "[HyperSmooth] All 80 studio parameters reset to defaults",
            "[HyperSmooth] 全80項目の画質/光影/調色パラメータを初期値にリセットしました",
            "[HyperSmooth] 80개 화질/조명/색감 파라미터가 기본값으로 초기화되었습니다"
        ))
        return
    end
    local field = TUNE_ALIASES[k] or (TUNE_BOUNDS[k] and k or nil)
    if not field then
        GLOBAL.print(L(
            "[HyperSmooth] 未知参数。支持全部 80 项，例如: sharp/ink/exposure/temp/tint/gamma/sun_fill/slope_r/bloom_warmth/god_rays/surface_light/shade_cool/shadow_density/shadow_length/shadow_sway/shadow_fade/shadow_smooth/glint_str/vanilla_cc/snow_cap/reset",
            "[HyperSmooth] Unknown param. Supports all 80 knobs e.g. sharp, ink, exposure, temp, tint, gamma, sun_fill, slope_r, bloom_warmth, god_rays, surface_light, shade_cool, shadow_density, shadow_length, shadow_sway, shadow_fade, shadow_smooth, glint_str, vanilla_cc, snow_cap, reset"
        ))
        return
    end
    local b = TUNE_BOUNDS[field]
    if b.is_bool then
        if type(val) == "boolean" then
            val = val and 1 or 0
        elseif val == nil then
            val = ((GetActiveVisTune()[field] or 0) > 0.5) and 0 or 1
        end
    end
    if type(val) ~= "number" then
        GLOBAL.print(string.format("[HyperSmooth Studio] %s = %.3f (range %.3f .. %.3f)", field, GetActiveVisTune()[field] or 0, b.min, b.max))
        return
    end
    ApplyTuneValue(field, val)
    GLOBAL.print(string.format("[HyperSmooth Studio] %s -> %.3f", field, vis_tune[field]))
end)

rawset(GLOBAL, "c_hsslot", function(action, idx)
    local n = tonumber(idx)
    if type(action) == "string" and (action:lower() == "save" or action:lower() == "s") and n then
        local ok = SaveUserCustomSlot(n)
        GLOBAL.print(ok
            and (L("[HyperSmooth] 已保存当前方案到自定义槽位 ", "[HyperSmooth] Saved current look to Custom Slot ", "[HyperSmooth] 現在の設定をカスタムスロットに保存: ", "[HyperSmooth] 현재 설정을 사용자 슬롯에 저장됨: ") .. n)
            or "[HyperSmooth] Invalid slot (1..3)")
        return
    elseif type(action) == "string" and (action:lower() == "load" or action:lower() == "l") and n then
        local ok = LoadUserCustomSlot(n)
        GLOBAL.print(ok
            and (L("[HyperSmooth] 已载入自定义槽位 ", "[HyperSmooth] Loaded Custom Slot ", "[HyperSmooth] カスタムスロットを読込: ", "[HyperSmooth] 사용자 슬롯 불러옴: ") .. n)
            or string.format(L("[HyperSmooth] 槽位 %s 为空", "[HyperSmooth] Custom Slot %s is empty", "[HyperSmooth] スロット %s は空です", "[HyperSmooth] 슬롯 %s 이(가) 비어 있습니다"), tostring(n)))
        return
    end
    GLOBAL.print(L(
        "[HyperSmooth] 用法: c_hsslot('save'|'load', 1|2|3)",
        "[HyperSmooth] Usage: c_hsslot('save'|'load', 1|2|3)",
        "[HyperSmooth] 用法: c_hsslot('save'|'load', 1|2|3)",
        "[HyperSmooth] 사용법: c_hsslot('save'|'load', 1|2|3)"
    ))
end)

--------------------------------------------------------------------------------
-- Transactional HS1 Share Code (Sparse-Delta Binary + Optional UTF-8 Title +
-- CRC-16/CCITT) & Human-Readable JSON Preset Library (hypersmooth_presets.json)
-- Strict 3-Phase Import: (1) Pure Validate -> (2) Atomic Apply -> (3) Persist
-- A corrupted/truncated/out-of-range code NEVER modifies live config or disk!
--------------------------------------------------------------------------------
local HS_SHARE = {}
HS_SHARE.JSON_LIB_FILENAME = "hypersmooth_presets.json"
HS_SHARE.FLAG_KEYS_ORDER = {
    "af16", "full_lm", "cas", "ao", "env",
    "soft_bloom", "tone", "mip_sharp", "dark_clarity", "clean_filter",
}
HS_SHARE.SHARE_KEY_TO_ID = {}
for i = 1, #TUNE_KEYS do
    HS_SHARE.SHARE_KEY_TO_ID[TUNE_KEYS[i]] = i
end

HS_SHARE.current_scheme_name = ""
HS_SHARE.last_import_undo = nil
HS_SHARE.json_named_library = {} -- ordered array of { name, mask, tune }

HS_SHARE.B64_ENC = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
HS_SHARE.B64_DEC = {}
for i = 1, 64 do
    HS_SHARE.B64_DEC[HS_SHARE.B64_ENC:byte(i)] = i - 1
end

function HS_SHARE.Base64UrlEncode(bytes)
    local out = {}
    local n = #bytes
    local i = 1
    while i <= n do
        local b1 = bytes[i] or 0
        local b2 = bytes[i + 1]
        local b3 = bytes[i + 2]
        local v1 = math.floor(b1 / 4)
        local v2 = (b1 % 4) * 16 + (b2 and math.floor(b2 / 16) or 0)
        out[#out + 1] = HS_SHARE.B64_ENC:sub(v1 + 1, v1 + 1)
        out[#out + 1] = HS_SHARE.B64_ENC:sub(v2 + 1, v2 + 1)
        if b2 ~= nil then
            local v3 = (b2 % 16) * 4 + (b3 and math.floor(b3 / 64) or 0)
            out[#out + 1] = HS_SHARE.B64_ENC:sub(v3 + 1, v3 + 1)
            if b3 ~= nil then
                local v4 = b3 % 64
                out[#out + 1] = HS_SHARE.B64_ENC:sub(v4 + 1, v4 + 1)
            end
        end
        i = i + 3
    end
    return table.concat(out)
end

function HS_SHARE.Base64UrlDecode(str)
    local n = #str
    if n < 2 or (n % 4) == 1 then return nil end
    local out = {}
    local i = 1
    while i <= n do
        local c1 = HS_SHARE.B64_DEC[str:byte(i)]
        local c2 = HS_SHARE.B64_DEC[str:byte(i + 1)]
        if c1 == nil or c2 == nil then return nil end
        out[#out + 1] = c1 * 4 + math.floor(c2 / 16)
        if i + 2 <= n then
            local c3 = HS_SHARE.B64_DEC[str:byte(i + 2)]
            if c3 == nil then return nil end
            out[#out + 1] = (c2 % 16) * 16 + math.floor(c3 / 4)
            if i + 3 <= n then
                local c4 = HS_SHARE.B64_DEC[str:byte(i + 3)]
                if c4 == nil then return nil end
                out[#out + 1] = (c3 % 4) * 64 + c4
            elseif (c3 % 4) ~= 0 then
                return nil -- non-zero trailing pad bits -> corrupted
            end
        elseif (c2 % 16) ~= 0 then
            return nil -- non-zero trailing pad bits -> corrupted
        end
        i = i + 4
    end
    return out
end

function HS_SHARE.BitXor16(a, b)
    local res, p = 0, 1
    for _ = 1, 16 do
        local ba, bb = a % 2, b % 2
        if ba ~= bb then res = res + p end
        a = math.floor(a * 0.5)
        b = math.floor(b * 0.5)
        p = p * 2
    end
    return res
end

function HS_SHARE.Crc16Ccitt(bytes, n)
    local crc = 0xFFFF
    for i = 1, n do
        crc = HS_SHARE.BitXor16(crc, bytes[i] * 256)
        for _ = 1, 8 do
            if crc >= 0x8000 then
                crc = HS_SHARE.BitXor16((crc * 2) % 65536, 0x1021)
            else
                crc = (crc * 2) % 65536
            end
        end
    end
    return crc
end

function HS_SHARE.SanitizeSchemeName(name)
    if type(name) ~= "string" then return "" end
    local s = name:gsub("[%c]", ""):match("^%s*(.-)%s*$") or ""
    if #s <= 36 then return s end
    -- Truncate on valid UTF-8 character boundary (never slice mid-multibyte char!)
    local cut = 36
    while cut > 0 do
        local b = s:byte(cut + 1)
        if b == nil or b < 128 or b >= 192 then
            break
        end
        cut = cut - 1
    end
    return s:sub(1, cut)
end

function HS_SHARE.DecodeFlagsMaskToTable(m)
    local function has_bit(val, b)
        return math.floor(val / b) % 2 == 1
    end
    return {
        af16         = has_bit(m, 1),
        full_lm      = has_bit(m, 2),
        cas          = has_bit(m, 4),
        ao           = has_bit(m, 8),
        env          = has_bit(m, 16),
        soft_bloom   = has_bit(m, 32),
        tone         = has_bit(m, 64),
        mip_sharp    = has_bit(m, 128),
        dark_clarity = has_bit(m, 256),
        clean_filter = has_bit(m, 512),
    }
end

function HS_SHARE.EncodeShareCodeFromState(fl, tn, scheme_name)
    local clean_name = HS_SHARE.SanitizeSchemeName(scheme_name)
    local mask = EncodeCustomVisMask(fl)

    -- Pick whichever curated preset (0/1/2) produces the FEWEST delta entries -> ultra-short code!
    local best_base = 0
    local best_diffs = nil
    for b_id = 0, 2 do
        local base_tn = PRESET_TUNE[b_id]
        local diffs = {}
        for i = 1, #TUNE_KEYS do
            local tk = TUNE_KEYS[i]
            local cur_v = ClampTuneValue(tk, tn[tk])
            local ref_v = ClampTuneValue(tk, base_tn[tk])
            if math.abs(cur_v - ref_v) > 0.0004 then
                diffs[#diffs + 1] = { id = i, key = tk, val = cur_v }
            end
        end
        if best_diffs == nil or #diffs < #best_diffs then
            best_base = b_id
            best_diffs = diffs
        end
    end

    local has_name = (#clean_name > 0) and 1 or 0
    local bytes = {}
    bytes[#bytes + 1] = 1 + best_base * 32 + has_name * 128
    bytes[#bytes + 1] = math.floor(mask / 256) % 256
    bytes[#bytes + 1] = mask % 256
    if has_name == 1 then
        bytes[#bytes + 1] = #clean_name
        for i = 1, #clean_name do
            bytes[#bytes + 1] = clean_name:byte(i)
        end
    end
    bytes[#bytes + 1] = #best_diffs
    for i = 1, #best_diffs do
        local d = best_diffs[i]
        local b = TUNE_BOUNDS[d.key]
        local q16
        if b.is_bool then
            q16 = (d.val > 0.5) and 65535 or 0
        else
            local span = math.max(b.max - b.min, 1e-6)
            local frac = math.max(0.0, math.min(1.0, (d.val - b.min) / span))
            q16 = math.floor(frac * 65535.0 + 0.5)
        end
        bytes[#bytes + 1] = d.id
        bytes[#bytes + 1] = math.floor(q16 / 256) % 256
        bytes[#bytes + 1] = q16 % 256
    end
    local crc = HS_SHARE.Crc16Ccitt(bytes, #bytes)
    bytes[#bytes + 1] = math.floor(crc / 256) % 256
    bytes[#bytes + 1] = crc % 256

    return "HS1-" .. HS_SHARE.Base64UrlEncode(bytes), #best_diffs, clean_name, best_base
end

function HS_SHARE.EncodeCurrentShareCode(optional_name)
    local name = (optional_name ~= nil) and optional_name or HS_SHARE.current_scheme_name
    return HS_SHARE.EncodeShareCodeFromState(GetActiveVisualFlags(), GetActiveVisTune(), name)
end

function HS_SHARE.TryDecodeJsonText(raw)
    local fnFast = rawget(GLOBAL, "HyperSmooth_FastJsonDecode")
    if type(fnFast) == "function" then
        local ok_f, ok_dec, tbl = pcall(fnFast, raw)
        if ok_f and ok_dec and type(tbl) == "table" then
            return true, tbl
        end
    end
    local gjson = rawget(GLOBAL, "json")
    if type(gjson) == "table" and type(gjson.decode) == "function" then
        local ok_j, tbl = pcall(gjson.decode, raw)
        if ok_j and type(tbl) == "table" then
            return true, tbl
        end
    end
    return false, nil
end

function HS_SHARE.IsFiniteNumber(v)
    return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

-- Phase 1 (PURE READ-ONLY): Validates either an HS1-... share code OR a JSON scheme object.
-- Mutates ZERO live state. Returns (ok, err_zh_or_en, staged_result).
function HS_SHARE.ValidateSharePayload(raw_input)
    local ui_zh = ResolveUiIsZh()
    if type(raw_input) ~= "string" then
        return false, ui_zh and "校验失败：分享内容为空" or "Validation failed: empty input", nil
    end
    local trimmed = raw_input:match("^%s*(.-)%s*$") or ""
    if #trimmed == 0 then
        return false, ui_zh and "校验失败：分享内容为空" or "Validation failed: empty input", nil
    end

    -- Branch A: Raw JSON preset object ({ "flags": {...}, "tune": {...} } or { "active": {...} })
    if trimmed:sub(1, 1) == "{" then
        local ok_j, obj = HS_SHARE.TryDecodeJsonText(trimmed)
        if not ok_j or type(obj) ~= "table" then
            return false, ui_zh and "校验失败：JSON 语法损坏（未修改当前配置）" or "Validation failed: malformed JSON (config unchanged)", nil
        end
        local src = (type(obj.active) == "table") and obj.active or obj
        if type(src.tune) ~= "table" and type(src.flags) ~= "table" then
            return false, ui_zh and "校验失败：JSON 缺少 tune/flags 字段" or "Validation failed: JSON missing tune/flags", nil
        end
        local staged_flags = HS_SHARE.DecodeFlagsMaskToTable(0)
        if type(src.flags) == "table" then
            for k, v in pairs(src.flags) do
                if staged_flags[k] == nil then
                    return false, (ui_zh and "校验失败：未知开关字段 " or "Validation failed: unknown flag ") .. tostring(k), nil
                end
                if type(v) ~= "boolean" then
                    return false, (ui_zh and "校验失败：开关类型非法 " or "Validation failed: non-boolean flag ") .. tostring(k), nil
                end
                staged_flags[k] = v
            end
        end
        local staged_tune = MakePresetTune()
        local diff_count = 0
        if type(src.tune) == "table" then
            for k, v in pairs(src.tune) do
                local b = TUNE_BOUNDS[k]
                if not b then
                    return false, (ui_zh and "校验失败：未知参数 " or "Validation failed: unknown param ") .. tostring(k), nil
                end
                if b.is_bool then
                    if type(v) == "boolean" then v = v and 1 or 0 end
                    if not HS_SHARE.IsFiniteNumber(v) or (v ~= 0 and v ~= 1) then
                        return false, (ui_zh and "校验失败：布尔参数越界 " or "Validation failed: invalid bool ") .. tostring(k), nil
                    end
                    staged_tune[k] = v
                else
                    if not HS_SHARE.IsFiniteNumber(v) or v < (b.min - 1e-4) or v > (b.max + 1e-4) then
                        return false, string.format(ui_zh and "校验失败：参数 %s 越界 (%.3f..%.3f)" or "Validation failed: %s out of range (%.3f..%.3f)", k, b.min, b.max), nil
                    end
                    staged_tune[k] = ClampTuneValue(k, v)
                end
                diff_count = diff_count + 1
            end
        end
        return true, nil, {
            format     = "json",
            base_id    = 0,
            flags_mask = EncodeCustomVisMask(staged_flags),
            flags      = staged_flags,
            tune       = staged_tune,
            name       = HS_SHARE.SanitizeSchemeName(src.name or ""),
            diff_count = diff_count,
        }
    end

    -- Branch B: Compact HS1-<base64url> share code
    local prefix, body = trimmed:match("^(HS%d+)%-([A-Za-z0-9_%-]+)$")
    if not prefix or not body then
        return false, ui_zh and "校验失败：格式非法（应以 HS1- 开头且不含乱码）" or "Validation failed: invalid format (expected HS1-...)", nil
    end
    if prefix ~= "HS1" then
        return false, (ui_zh and "校验失败：不支持的分享码版本 " or "Validation failed: unsupported version ") .. prefix, nil
    end
    local bytes = HS_SHARE.Base64UrlDecode(body)
    if not bytes or #bytes < 6 then
        return false, ui_zh and "校验失败：编码损坏或被截断（未修改当前配置）" or "Validation failed: truncated/corrupt Base64 (config unchanged)", nil
    end
    local n = #bytes
    local expected_crc = bytes[n - 1] * 256 + bytes[n]
    local actual_crc = HS_SHARE.Crc16Ccitt(bytes, n - 2)
    if actual_crc ~= expected_crc then
        return false, ui_zh and "校验失败：CRC16 校验不匹配（复制不完整或字符被改）" or "Validation failed: CRC16 checksum mismatch (corrupted code)", nil
    end

    local hdr = bytes[1]
    local ver = hdr % 32
    local base_id = math.floor(hdr / 32) % 4
    local has_name = math.floor(hdr / 128) % 2
    if ver ~= 1 or base_id > 2 then
        return false, ui_zh and "校验失败：头部版本或基底预设非法" or "Validation failed: invalid header version or base preset", nil
    end
    local mask = bytes[2] * 256 + bytes[3]
    if mask > 1023 then
        return false, ui_zh and "校验失败：开关掩码超出合法范围" or "Validation failed: flag mask out of range", nil
    end

    local pos = 4
    local scheme_name = ""
    if has_name == 1 then
        if pos > n - 2 then
            return false, ui_zh and "校验失败：标题字段截断" or "Validation failed: truncated title header", nil
        end
        local name_len = bytes[pos]
        pos = pos + 1
        if name_len < 1 or name_len > 36 or (pos + name_len - 1) > (n - 3) then
            return false, ui_zh and "校验失败：标题长度越界" or "Validation failed: invalid title length", nil
        end
        local chars = {}
        for i = 0, name_len - 1 do
            chars[#chars + 1] = string.char(bytes[pos + i])
        end
        scheme_name = HS_SHARE.SanitizeSchemeName(table.concat(chars))
        pos = pos + name_len
    end

    if pos > n - 2 then
        return false, ui_zh and "校验失败：参数计数缺失" or "Validation failed: missing param count", nil
    end
    local count = bytes[pos]
    pos = pos + 1
    if count > #TUNE_KEYS or (pos + count * 3 - 1) ~= (n - 2) then
        return false, ui_zh and "校验失败：参数长度与校验尾不符" or "Validation failed: payload length mismatch", nil
    end

    -- Build brand-new isolated staging tables (live config 100% untouched!)
    local staged_flags = HS_SHARE.DecodeFlagsMaskToTable(mask)
    local staged_tune = MakePresetTune(PRESET_TUNE[base_id])
    local seen_ids = {}
    for _ = 1, count do
        local pid = bytes[pos]
        local q16 = bytes[pos + 1] * 256 + bytes[pos + 2]
        pos = pos + 3
        local tk = TUNE_KEYS[pid]
        if not tk or seen_ids[pid] then
            return false, ui_zh and "校验失败：参数 ID 重复或未知" or "Validation failed: duplicate or unknown param ID", nil
        end
        seen_ids[pid] = true
        local b = TUNE_BOUNDS[tk]
        local val
        if b.is_bool then
            val = (q16 >= 32768) and 1 or 0
        else
            val = ClampTuneValue(tk, b.min + (q16 / 65535.0) * (b.max - b.min))
        end
        if not HS_SHARE.IsFiniteNumber(val) then
            return false, ui_zh and "校验失败：解码数值异常" or "Validation failed: non-finite decoded value", nil
        end
        staged_tune[tk] = val
    end

    return true, nil, {
        format     = "hs1",
        base_id    = base_id,
        flags_mask = mask,
        flags      = staged_flags,
        tune       = staged_tune,
        name       = scheme_name,
        diff_count = count,
    }
end

-- Pretty human-readable JSON serializer (2-space indented, deterministic key order, editable in Notepad/VSCode!)
function HS_SHARE.JsonEscapeStr(s)
    return (tostring(s or "")
        :gsub("\\", "\\\\")
        :gsub('"', '\\"')
        :gsub("\n", "\\n")
        :gsub("\r", "\\r")
        :gsub("\t", "\\t"))
end

function HS_SHARE.FormatSchemeJsonBlock(indent, name, fl, tn, preset_id, include_code)
    local sp = indent .. "  "
    local sp2 = sp .. "  "
    local lines = { indent .. "{" }
    lines[#lines + 1] = string.format('%s"name": "%s",', sp, HS_SHARE.JsonEscapeStr(name or ""))
    if preset_id ~= nil then
        lines[#lines + 1] = string.format('%s"preset": %d,', sp, preset_id)
    end
    if include_code then
        local code = HS_SHARE.EncodeShareCodeFromState(fl, tn, name)
        lines[#lines + 1] = string.format('%s"code": "%s",', sp, HS_SHARE.JsonEscapeStr(code))
    end
    lines[#lines + 1] = sp .. '"flags": {'
    for i = 1, #HS_SHARE.FLAG_KEYS_ORDER do
        local fk = HS_SHARE.FLAG_KEYS_ORDER[i]
        local comma = (i < #HS_SHARE.FLAG_KEYS_ORDER) and "," or ""
        lines[#lines + 1] = string.format('%s"%s": %s%s', sp2, fk, fl[fk] and "true" or "false", comma)
    end
    lines[#lines + 1] = sp .. "},"
    lines[#lines + 1] = sp .. '"tune": {'
    for i = 1, #TUNE_KEYS do
        local tk = TUNE_KEYS[i]
        local b = TUNE_BOUNDS[tk]
        local comma = (i < #TUNE_KEYS) and "," or ""
        if b.is_bool then
            lines[#lines + 1] = string.format('%s"%s": %d%s', sp2, tk, (tn[tk] or 0) > 0.5 and 1 or 0, comma)
        elseif b.prec == 3 then
            lines[#lines + 1] = string.format('%s"%s": %.3f%s', sp2, tk, ClampTuneValue(tk, tn[tk]), comma)
        else
            lines[#lines + 1] = string.format('%s"%s": %.2f%s', sp2, tk, ClampTuneValue(tk, tn[tk]), comma)
        end
    end
    lines[#lines + 1] = sp .. "}"
    lines[#lines + 1] = indent .. "}"
    return table.concat(lines, "\n")
end

function HS_SHARE.ExportJsonPresetLibrary()
    local lines = {
        "{",
        '  "schema": "hypersmooth_visual_library_v1",',
        '  "active": ' .. HS_SHARE.FormatSchemeJsonBlock("  ", HS_SHARE.current_scheme_name, GetActiveVisualFlags(), GetActiveVisTune(), current_visual_preset, true):gsub("^  ", "") .. ",",
        '  "library": [',
    }
    local entries = {}
    for sidx = 1, 3 do
        local sl = custom_slots[sidx]
        if type(sl) == "table" and type(sl.tune) == "table" then
            entries[#entries + 1] = {
                name = sl.name or ("Slot_" .. sidx),
                flags = HS_SHARE.DecodeFlagsMaskToTable(sl.mask or 0),
                tune = sl.tune,
            }
        end
    end
    for i = 1, #HS_SHARE.json_named_library do
        local item = HS_SHARE.json_named_library[i]
        if type(item) == "table" and type(item.tune) == "table" then
            entries[#entries + 1] = {
                name = item.name or ("Preset_" .. i),
                flags = HS_SHARE.DecodeFlagsMaskToTable(item.mask or 0),
                tune = item.tune,
            }
        end
    end
    for i = 1, #entries do
        local blk = HS_SHARE.FormatSchemeJsonBlock("    ", entries[i].name, entries[i].flags, entries[i].tune, nil, true)
        if i < #entries then blk = blk .. "," end
        lines[#lines + 1] = blk
    end
    lines[#lines + 1] = "  ],"
    -- HS_EXT_V1: Persist third-party shader plugin states & parameters cleanly in the same JSON library
    local ext_map = (type(HS_ExtRuntime) == "table" and type(HS_ExtRuntime.ExportPersistedMap) == "function")
        and HS_ExtRuntime.ExportPersistedMap() or {}
    local ext_ids = {}
    for pid in pairs(ext_map) do ext_ids[#ext_ids + 1] = pid end
    table.sort(ext_ids)
    if #ext_ids == 0 then
        lines[#lines + 1] = '  "plugins": {}'
    else
        lines[#lines + 1] = '  "plugins": {'
        for pi = 1, #ext_ids do
            local pid = ext_ids[pi]
            local pcfg = ext_map[pid]
            local pcomma = (pi < #ext_ids) and "," or ""
            local pkeys = {}
            if type(pcfg.params) == "table" then
                for pk in pairs(pcfg.params) do pkeys[#pkeys + 1] = pk end
                table.sort(pkeys)
            end
            lines[#lines + 1] = string.format('    "%s": {', HS_SHARE.JsonEscapeStr(pid))
            lines[#lines + 1] = string.format('      "enabled": %s,', (pcfg.enabled == true) and "true" or "false")
            if #pkeys == 0 then
                lines[#lines + 1] = '      "params": {}'
            else
                lines[#lines + 1] = '      "params": {'
                for ki = 1, #pkeys do
                    local pk = pkeys[ki]
                    local pv = pcfg.params[pk]
                    local kcomma = (ki < #pkeys) and "," or ""
                    local vstr = (type(pv) == "boolean") and (pv and "true" or "false") or string.format("%.4f", tonumber(pv) or 0)
                    lines[#lines + 1] = string.format('        "%s": %s%s', HS_SHARE.JsonEscapeStr(pk), vstr, kcomma)
                end
                lines[#lines + 1] = '      }'
            end
            lines[#lines + 1] = '    }' .. pcomma
        end
        lines[#lines + 1] = "  }"
    end
    lines[#lines + 1] = "}"
    local payload = table.concat(lines, "\n")
    if TheSim and TheSim.SetPersistentString then
        TheSim:SetPersistentString(HS_SHARE.JSON_LIB_FILENAME, payload, false)
    end
    return payload, #entries
end

function HS_SHARE.ParseAndLoadJsonLibraryString(raw_json)
    local ok_j, doc = HS_SHARE.TryDecodeJsonText(raw_json)
    if not ok_j or type(doc) ~= "table" or type(doc.library) ~= "table" then
        return false, 0
    end
    local loaded_extra = {}
    local loaded_count = 0
    for i = 1, #doc.library do
        local item = doc.library[i]
        if type(item) == "table" then
            local valid, _, staged = false, nil, nil
            if type(item.code) == "string" and #item.code > 4 then
                valid, _, staged = HS_SHARE.ValidateSharePayload(item.code)
            end
            if not valid and (type(item.tune) == "table" or type(item.flags) == "table") then
                -- Validate inline JSON fields strictly
                local fl_ok = true
                local st_fl = HS_SHARE.DecodeFlagsMaskToTable(0)
                if type(item.flags) == "table" then
                    for fk, fv in pairs(item.flags) do
                        if st_fl[fk] == nil or type(fv) ~= "boolean" then fl_ok = false; break end
                        st_fl[fk] = fv
                    end
                end
                local st_tn = MakePresetTune()
                if fl_ok and type(item.tune) == "table" then
                    for tk, tv in pairs(item.tune) do
                        local b = TUNE_BOUNDS[tk]
                        if not b then fl_ok = false; break end
                        if b.is_bool and type(tv) == "boolean" then tv = tv and 1 or 0 end
                        if not HS_SHARE.IsFiniteNumber(tv) or tv < (b.min - 1e-4) or tv > (b.max + 1e-4) then fl_ok = false; break end
                        st_tn[tk] = ClampTuneValue(tk, tv)
                    end
                end
                if fl_ok then
                    valid = true
                    staged = { flags_mask = EncodeCustomVisMask(st_fl), tune = st_tn, name = HS_SHARE.SanitizeSchemeName(item.name or "") }
                end
            end
            if valid and staged then
                loaded_count = loaded_count + 1
                local sname = HS_SHARE.SanitizeSchemeName(item.name or staged.name or ("Preset_" .. i))
                local slot_num = tonumber(sname:match("^Slot_(%d+)$"))
                if slot_num and slot_num >= 1 and slot_num <= 3 then
                    if custom_slots[slot_num] == nil then
                        custom_slots[slot_num] = { mask = staged.flags_mask, tune = staged.tune, name = sname }
                    end
                else
                    loaded_extra[#loaded_extra + 1] = { name = sname, mask = staged.flags_mask, tune = staged.tune }
                end
            end
        end
    end
    HS_SHARE.json_named_library = loaded_extra
    if type(doc.plugins) == "table" and type(HS_ExtRuntime) == "table" and type(HS_ExtRuntime.ApplyPersistedMap) == "function" then
        HS_ExtRuntime.ApplyPersistedMap(doc.plugins)
    end
    return true, loaded_count
end

if type(HS_ExtRuntime) == "table" and type(HS_ExtRuntime.SetHooks) == "function" then
    HS_ExtRuntime.SetHooks(function()
        HS_SHARE.ExportJsonPresetLibrary()
        if type(HS_PanelNotifySync) == "function" then HS_PanelNotifySync() end
    end, ResolveUiLang)
end

function HS_SHARE.ReloadJsonPresetLibrary(cb)
    if not (TheSim and TheSim.GetPersistentString) then
        if type(cb) == "function" then cb(false, 0) end
        return false
    end
    TheSim:GetPersistentString(HS_SHARE.JSON_LIB_FILENAME, function(ok_r, raw_json)
        if ok_r and type(raw_json) == "string" and #raw_json > 2 then
            local ok_p, cnt = HS_SHARE.ParseAndLoadJsonLibraryString(raw_json)
            if type(cb) == "function" then cb(ok_p, cnt) end
        else
            if type(cb) == "function" then cb(false, 0) end
        end
    end)
    return true
end

-- Auto-load JSON preset library on startup (non-destructive: validates every entry!)
HS_SHARE.ReloadJsonPresetLibrary()

-- Phase 2 + Phase 3: Strict 3-Phase Transactional Import (Validate -> Atomic Apply -> Persist)
function HS_SHARE.ImportSharePayloadTransactional(raw_input)
    local ui_zh = ResolveUiIsZh()
    -- PHASE 1: Pure read-only validation (zero mutation on failure!)
    local ok_val, err_msg, staged = HS_SHARE.ValidateSharePayload(raw_input)
    if not ok_val or not staged then
        return false, err_msg or (ui_zh and "校验失败" or "Validation failed"), nil
    end

    -- Snapshot previous live state for 1-click Undo AND atomic rollback on any apply error
    local prev_flags = HS_SHARE.DecodeFlagsMaskToTable(EncodeCustomVisMask(custom_vis_flags))
    local prev_tune = {}
    for i = 1, #TUNE_KEYS do
        prev_tune[TUNE_KEYS[i]] = vis_tune[TUNE_KEYS[i]]
    end
    local prev_preset = current_visual_preset
    local prev_name = HS_SHARE.current_scheme_name
    local prev_builtin = HS_CFG.active_builtin_id

    -- PHASE 2: Atomic in-memory apply (save_persist = false until GPU sync succeeds!)
    for i = 1, #HS_SHARE.FLAG_KEYS_ORDER do
        local fk = HS_SHARE.FLAG_KEYS_ORDER[i]
        custom_vis_flags[fk] = staged.flags[fk] == true
    end
    for i = 1, #TUNE_KEYS do
        local tk = TUNE_KEYS[i]
        vis_tune[tk] = ClampTuneValue(tk, staged.tune[tk])
    end
    HS_SHARE.current_scheme_name = staged.name or ""
    HS_CFG.active_builtin_id = nil
    current_visual_preset = HasAnyCustomActive() and 3 or 0
    visual_bench_timer = 12.0

    local ok_apply = pcall(SyncToNativePlugin, false)
    if not ok_apply then
        -- Roll back atomically -> corrupted/failed apply leaves prior config 100% intact!
        for i = 1, #HS_SHARE.FLAG_KEYS_ORDER do
            local fk = HS_SHARE.FLAG_KEYS_ORDER[i]
            custom_vis_flags[fk] = prev_flags[fk]
        end
        for i = 1, #TUNE_KEYS do
            local tk = TUNE_KEYS[i]
            vis_tune[tk] = prev_tune[tk]
        end
        current_visual_preset = prev_preset
        HS_SHARE.current_scheme_name = prev_name
        HS_CFG.active_builtin_id = prev_builtin
        pcall(SyncToNativePlugin, false)
        return false, ui_zh and "应用失败：已自动回滚原配置" or "Apply failed: rolled back to previous config", nil
    end

    -- Commit undo record & PHASE 3: Persist to both .cfg and hypersmooth_presets.json!
    HS_SHARE.last_import_undo = {
        flags = prev_flags,
        tune = prev_tune,
        preset = prev_preset,
        name = prev_name,
        builtin_id = prev_builtin,
    }
    SyncToNativePlugin(true)
    HS_SHARE.ExportJsonPresetLibrary()
    hud_dirty_now = true
    return true, nil, staged
end

function HS_SHARE.UndoLastShareImport()
    if type(HS_SHARE.last_import_undo) ~= "table" then return false end
    local u = HS_SHARE.last_import_undo
    HS_SHARE.last_import_undo = nil
    for i = 1, #HS_SHARE.FLAG_KEYS_ORDER do
        local fk = HS_SHARE.FLAG_KEYS_ORDER[i]
        custom_vis_flags[fk] = u.flags[fk] == true
    end
    for i = 1, #TUNE_KEYS do
        local tk = TUNE_KEYS[i]
        vis_tune[tk] = ClampTuneValue(tk, u.tune[tk])
    end
    current_visual_preset = u.preset or 0
    HS_SHARE.current_scheme_name = u.name or ""
    HS_CFG.active_builtin_id = u.builtin_id
    visual_bench_timer = 12.0
    SyncToNativePlugin(true)
    HS_SHARE.ExportJsonPresetLibrary()
    hud_dirty_now = true
    return true
end

function HS_SHARE.TryWriteClipboard(str)
    local fnCb = rawget(GLOBAL, "HyperSmooth_SetClipboard")
    if type(fnCb) == "function" then
        local ok, res = pcall(fnCb, str)
        if ok and res == true then return true end
    end
    return false
end

function HS_SHARE.TryReadClipboard()
    if TheSim and type(TheSim.GetClipboardData) == "function" then
        local ok, txt = pcall(TheSim.GetClipboardData, TheSim)
        if ok and type(txt) == "string" then
            return txt
        end
    end
    return ""
end

rawset(GLOBAL, "c_hsshare", function(arg1, arg2)
    local ui_zh = ResolveUiIsZh()
    if type(arg1) == "string" then
        local a1_trim = arg1:match("^%s*(.-)%s*$") or ""
        local a1_lo = a1_trim:lower()
        if a1_lo == "undo" then
            local ok = HS_SHARE.UndoLastShareImport()
            GLOBAL.print(ok
                and (ui_zh and "[HyperSmooth 分享码] 已撤销上次导入，恢复原配置" or "[HyperSmooth Share] Undid last import")
                or (ui_zh and "[HyperSmooth 分享码] 没有可撤销的导入记录" or "[HyperSmooth Share] Nothing to undo"))
            return ok
        elseif a1_lo == "check" and type(arg2) == "string" then
            local ok, err, st = HS_SHARE.ValidateSharePayload(arg2)
            if ok and st then
                local title_s = (#st.name > 0) and (" [" .. st.name .. "]") or ""
                GLOBAL.print(ui_zh
                    and string.format("[HyperSmooth 校验通过]%s 基底=预设%d 改动=%d项（未覆盖当前配置）", title_s, st.base_id, st.diff_count)
                    or string.format("[HyperSmooth VALID]%s base=preset%d diffs=%d (dry-run)", title_s, st.base_id, st.diff_count))
            else
                GLOBAL.print("[HyperSmooth] " .. tostring(err))
            end
            return ok
        elseif a1_trim:sub(1, 3) == "HS1" or a1_trim:sub(1, 2) == "HS" or a1_trim:sub(1, 1) == "{" then
            local ok, err, st = HS_SHARE.ImportSharePayloadTransactional(a1_trim)
            if ok and st then
                local title_s = (#st.name > 0) and (" [" .. st.name .. "]") or ""
                GLOBAL.print(ui_zh
                    and string.format("[HyperSmooth 分享码] 已校验并导入%s（应用 %d 项参数并保存；可 c_hsshare('undo') 撤销）", title_s, st.diff_count)
                    or string.format("[HyperSmooth Share] Validated & imported%s (%d params saved; c_hsshare('undo') to revert)", title_s, st.diff_count))
            else
                GLOBAL.print("[HyperSmooth] " .. tostring(err))
            end
            return ok
        end
    end
    -- Export current look (optional arg1 = scheme title e.g. c_hsshare("暗黑童话"))
    local code, diffs, cname = HS_SHARE.EncodeCurrentShareCode(type(arg1) == "string" and arg1 or nil)
    if #cname > 0 then HS_SHARE.current_scheme_name = cname end
    local copied = HS_SHARE.TryWriteClipboard(code)
    GLOBAL.print(string.format("[HyperSmooth Share] %s (%d chars, %d diffs%s)",
        code, #code, diffs, copied and ", COPIED TO CLIPBOARD" or ""))
    return code
end)

rawset(GLOBAL, "c_hsjson", function(action, name_arg)
    local ui_zh = ResolveUiIsZh()
    local act = type(action) == "string" and action:lower() or "export"
    if act == "export" or act == "save" then
        if act == "save" and type(name_arg) == "string" and #HS_SHARE.SanitizeSchemeName(name_arg) > 0 then
            local cname = HS_SHARE.SanitizeSchemeName(name_arg)
            HS_SHARE.current_scheme_name = cname
            local fl = GetActiveVisualFlags()
            local tn = GetActiveVisTune()
            local copy_tn = {}
            for i = 1, #TUNE_KEYS do copy_tn[TUNE_KEYS[i]] = ClampTuneValue(TUNE_KEYS[i], tn[TUNE_KEYS[i]]) end
            local entry = { name = cname, mask = EncodeCustomVisMask(fl), tune = copy_tn }
            local replaced = false
            for i = 1, #HS_SHARE.json_named_library do
                if HS_SHARE.json_named_library[i].name == cname then
                    HS_SHARE.json_named_library[i] = entry
                    replaced = true
                    break
                end
            end
            if not replaced then HS_SHARE.json_named_library[#HS_SHARE.json_named_library + 1] = entry end
        end
        local _, cnt = HS_SHARE.ExportJsonPresetLibrary()
        GLOBAL.print(ui_zh
            and string.format("[HyperSmooth JSON] 已写入 %s（共 %d 套方案）", HS_SHARE.JSON_LIB_FILENAME, cnt)
            or string.format("[HyperSmooth JSON] Exported %s (%d presets)", HS_SHARE.JSON_LIB_FILENAME, cnt))
        return true
    elseif act == "reload" then
        HS_SHARE.ReloadJsonPresetLibrary(function(ok, cnt)
            GLOBAL.print(ok
                and (ui_zh and string.format("[HyperSmooth JSON] 已热重载 %s（校验载入 %d 套方案）", HS_SHARE.JSON_LIB_FILENAME, cnt)
                          or string.format("[HyperSmooth JSON] Reloaded %s (%d valid presets)", HS_SHARE.JSON_LIB_FILENAME, cnt))
                or (ui_zh and ("[HyperSmooth JSON] 未找到或格式损坏：" .. HS_SHARE.JSON_LIB_FILENAME)
                          or ("[HyperSmooth JSON] Missing or invalid: " .. HS_SHARE.JSON_LIB_FILENAME)))
        end)
        return true
    elseif act == "list" then
        local names = {}
        for sidx = 1, 3 do
            if custom_slots[sidx] then names[#names + 1] = custom_slots[sidx].name or ("Slot_" .. sidx) end
        end
        for i = 1, #HS_SHARE.json_named_library do
            names[#names + 1] = HS_SHARE.json_named_library[i].name
        end
        GLOBAL.print("[HyperSmooth JSON Library] " .. (#names > 0 and table.concat(names, ", ") or "(empty)"))
        return names
    elseif act == "load" and type(name_arg) == "string" then
        local target = HS_SHARE.SanitizeSchemeName(name_arg)
        local found = nil
        for sidx = 1, 3 do
            local sl = custom_slots[sidx]
            if sl and ((sl.name or ("Slot_" .. sidx)) == target) then found = sl; break end
        end
        if not found then
            for i = 1, #HS_SHARE.json_named_library do
                if HS_SHARE.json_named_library[i].name == target then found = HS_SHARE.json_named_library[i]; break end
            end
        end
        if not found then
            GLOBAL.print((ui_zh and "[HyperSmooth JSON] 未找到方案: " or "[HyperSmooth JSON] Preset not found: ") .. target)
            return false
        end
        local code = HS_SHARE.EncodeShareCodeFromState(HS_SHARE.DecodeFlagsMaskToTable(found.mask or 0), found.tune, target)
        local ok, err = HS_SHARE.ImportSharePayloadTransactional(code)
        GLOBAL.print(ok
            and ((ui_zh and "[HyperSmooth JSON] 已载入方案: " or "[HyperSmooth JSON] Loaded preset: ") .. target)
            or ("[HyperSmooth JSON] " .. tostring(err)))
        return ok
    end
    GLOBAL.print(ui_zh
        and "[HyperSmooth JSON] 用法: c_hsjson('export'|'reload'|'list'|'save'|'load', [方案名])"
        or "[HyperSmooth JSON] Usage: c_hsjson('export'|'reload'|'list'|'save'|'load', [name])")
end)

-- =============================================================================
-- HyperShade Built-In Curated Preset Gallery (6 Original Studio-Tuned Presets)
--   - 100% original HyperShade tuning (zero third-party presets/assets)
--   - Transactional apply with 1-click Undo + immediate HS1- ShareCode export
-- =============================================================================
do
    local function BuildGalleryTune(base_preset_idx, overrides)
        local src = PRESET_TUNE[base_preset_idx] or PRESET_TUNE[0]
        local out = {}
        for i = 1, #TUNE_KEYS do
            local tk = TUNE_KEYS[i]
            out[tk] = src[tk]
        end
        if type(overrides) == "table" then
            for k, v in pairs(overrides) do
                if TUNE_BOUNDS[k] ~= nil then
                    out[k] = ClampTuneValue(k, v)
                end
            end
        end
        return out
    end

    local function CopyFlags(base_idx, overrides)
        local src = VISUAL_PRESET_FLAGS[base_idx] or VISUAL_PRESET_FLAGS[0]
        local out = {}
        for i = 1, #HS_SHARE.FLAG_KEYS_ORDER do
            local fk = HS_SHARE.FLAG_KEYS_ORDER[i]
            out[fk] = (src[fk] == true)
        end
        if type(overrides) == "table" then
            for k, v in pairs(overrides) do
                if out[k] ~= nil then
                    out[k] = (v == true)
                end
            end
        end
        return out
    end

    HS_SHARE.BUILTIN_GALLERY = {
        {
            id        = "vanilla",
            preset_id = 0,
            zh        = "原版纯净",
            en        = "Vanilla Pure",
            tag_zh    = "0改动 · 原生泛光",
            tag_en    = "Stock · Pure Bloom",
            desc_zh   = "100% 原版画面与原生火光泛光，保留 240 帧与极低延迟。",
            desc_en   = "100% untouched stock visuals & bloom; keeps 240Hz.",
            accent    = { 0.68, 0.76, 0.86 },
            flags     = CopyFlags(0),
            tune      = BuildGalleryTune(0),
        },
        {
            id        = "eyecare_hd",
            preset_id = 1,
            zh        = "护眼高清",
            en        = "Eye-Care HD",
            tag_zh    = "清晰锐利 · 原版配色",
            tag_en    = "Crisp · True Color",
            desc_zh   = "墨线清晰 + 16×AF + 1.0×光照 + 柔光，原汁原味久玩护眼。",
            desc_en   = "Crisp ink + 16x AF + 1.0x LightMap; true stock colors.",
            accent    = { 0.42, 0.88, 0.72 },
            flags     = CopyFlags(1),
            tune      = BuildGalleryTune(1),
        },
        {
            id        = "handpainted_remaster",
            preset_id = 2,
            zh        = "官方手绘重制",
            en        = "Hand-Painted Pro",
            tag_zh    = "明亮透彻 · 炭笔2K",
            tag_en    = "Luminous · 2K Ink",
            desc_zh   = "去暗提亮精修版！零白边炭笔墨线 + 2K 笔触 + 透亮长影与 L1 反弹。",
            desc_en   = "De-darkened remaster: crisp charcoal ink, 2K strokes & airy shadows.",
            accent    = { 0.98, 0.78, 0.36 },
            flags     = CopyFlags(2),
            tune      = BuildGalleryTune(2),
        },
        {
            id        = "morning_fresh",
            preset_id = 3,
            zh        = "清爽晨光",
            en        = "Crisp Morning",
            tag_zh    = "清冽晨露 · 天蓝影",
            tag_en    = "Fresh Dawn · Airy",
            desc_zh   = "7点清晨微风感！清冽冷暖光照 + 浅天蓝透明长影 + 柔亮晨曦光束。",
            desc_en   = "Crisp 7AM daylight, dew-blue airy shadows & clean morning shafts.",
            accent    = { 0.42, 0.90, 1.00 },
            flags     = CopyFlags(2, { dark_clarity = false, clean_filter = false }),
            tune      = BuildGalleryTune(2, {
                sharp = 0.60, ink = 0.48, mip_bias = -0.25, sprite_detail = 0.45, ground_detail = 0.42, dark_str = 0.00,
                bloom_str = 0.28, bloom_thresh = 0.72, bloom_knee = 0.28, bloom_chr = 0.06, bloom_prot = 0.92,
                bloom_warmth = 0.04, bloom_spread = 0.42, bloom_compress = 0.30, glow_tail = 0.16, god_rays = 0.22,
                ao_str = 0.75, env_str = 1.00, surface_light = 0.74, shade_warm = 0.56, shade_contrast = 0.44, shade_cool = 0.68, shade_dark = 0.22,
                shadow_density = 0.46, shadow_length = 1.15, shadow_soft = 1.24, shadow_fade = 0.40, shadow_oval_keep = 0.36,
                shadow_tint_r = 0.18, shadow_tint_g = 0.28, shadow_tint_b = 0.50,
                shadow_point_lights = 1, shadow_point_strength = 0.78, shadow_weather = 0.75, shadow_moon_blue = 0.58, shadow_flash_lights = 1,
                vol_lightrays = 0.90, vol_lightrays_everywhere = 1, vol_cloud_shade = 0.30, vol_canopy_shade = 0.55,
                vol_ground_fog = 0.28, vol_edge_fog = 0.45,
                ocean_pbr = 0.80, ocean_sky_refl = 0.62, ocean_sun_glow = 0.20, ocean_hide_waves = 0, water_refl_str = 0.82, water_refl_ripple = 0.55,
                wind_sway_enabled = 1, wind_sway_strength = 0.60, wind_wake_strength = 0.75, glint_str = 0.55,
                vfx_fire_embers = 0.85, vfx_ambient_motes = 0.85, vfx_footsteps = 0.90, hitfeel_enabled = 1,
                exposure = 0.12, temp = -0.05, tint = 0.02, contrast = 0.01, lightness = 0.010, gamma = 1.07,
                sat = 1.03, vibrance = 0.15, filmic = 0.28, hl_desat = 0.10, sun_fill = 0.00, tonemap_mode = 1,
                slope_r = 1.00, slope_g = 1.03, slope_b = 1.07,
                offset_r = 0.004, offset_g = 0.009, offset_b = 0.014,
                power_r = 0.97, power_g = 0.96, power_b = 0.94,
                gi_mode = 1, gi_strength = 0.62,
                vignette = 0.00, grain = 0.00, vanilla_cc = 0.66, snow_cap = 0.92,
            }),
        },
        {
            id        = "bright_minimal",
            preset_id = 3,
            zh        = "明快简雅",
            en        = "Bright Minimal",
            tag_zh    = "简易明亮 · 零雾零暗角",
            tag_en    = "Clean · Zero Clutter",
            desc_zh   = "极简清爽明亮手绘！去雾去暗角去云影，高通透色阶+利落墨线。",
            desc_en   = "Ultra-clean bright hand-painted look: zero fog/vignette & crisp ink.",
            accent    = { 0.96, 0.92, 0.52 },
            flags     = CopyFlags(2, { dark_clarity = false, clean_filter = false }),
            tune      = BuildGalleryTune(2, {
                sharp = 0.62, ink = 0.55, mip_bias = -0.25, sprite_detail = 0.48, ground_detail = 0.42, dark_str = 0.00,
                bloom_str = 0.20, bloom_thresh = 0.76, bloom_knee = 0.25, bloom_chr = 0.05, bloom_prot = 0.92,
                bloom_warmth = 0.08, bloom_spread = 0.35, bloom_compress = 0.35, glow_tail = 0.10, god_rays = 0.00,
                ao_str = 0.70, env_str = 0.85, surface_light = 0.55, shade_warm = 0.52, shade_contrast = 0.38, shade_cool = 0.54, shade_dark = 0.18,
                shadow_density = 0.44, shadow_length = 0.95, shadow_soft = 1.15, shadow_fade = 0.38, shadow_oval_keep = 0.38,
                shadow_tint_r = 0.18, shadow_tint_g = 0.24, shadow_tint_b = 0.42,
                shadow_point_lights = 1, shadow_point_strength = 0.65, shadow_weather = 0.60, shadow_moon_blue = 0.45, shadow_flash_lights = 1,
                vol_lightrays = 0.00, vol_lightrays_everywhere = 0, vol_cloud_shade = 0.00, vol_canopy_shade = 0.32,
                vol_ground_fog = 0.00, vol_edge_fog = 0.15,
                ocean_pbr = 0.68, ocean_sky_refl = 0.50, ocean_sun_glow = 0.12, ocean_hide_waves = 0, water_refl_str = 0.70, water_refl_ripple = 0.50,
                wind_sway_enabled = 1, wind_sway_strength = 0.40, wind_wake_strength = 0.60, glint_str = 0.35,
                vfx_fire_embers = 0.80, vfx_ambient_motes = 0.35, vfx_footsteps = 0.85, hitfeel_enabled = 1,
                exposure = 0.14, temp = 0.01, tint = 0.01, contrast = 0.00, lightness = 0.015, gamma = 1.09,
                sat = 1.04, vibrance = 0.16, filmic = 0.22, hl_desat = 0.08, sun_fill = 0.00, tonemap_mode = 1,
                slope_r = 1.02, slope_g = 1.03, slope_b = 1.04,
                offset_r = 0.006, offset_g = 0.008, offset_b = 0.010,
                power_r = 0.95, power_g = 0.95, power_b = 0.95,
                gi_mode = 1, gi_strength = 0.52,
                vignette = 0.00, grain = 0.00, vanilla_cc = 0.60, snow_cap = 0.90,
            }),
        },
        {
            id        = "ghibli_watercolor",
            preset_id = 3,
            zh        = "吉卜力水彩",
            en        = "Sunlit Watercolor",
            tag_zh    = "晴日绘本 · 斑驳树影",
            tag_en    = "Pastoral · Komorebi",
            desc_zh   = "鲜活青绿草木 + 暖阳冷蓝水彩阴影 + 树冠斑驳光影与镜面水波。",
            desc_en   = "Vibrant pastoral greens, sunlit watercolor shadows & mirror ocean.",
            accent    = { 0.46, 0.92, 0.62 },
            flags     = CopyFlags(2, { dark_clarity = false, clean_filter = false }),
            tune      = BuildGalleryTune(2, {
                sharp = 0.58, ink = 0.45, mip_bias = -0.20, sprite_detail = 0.42, ground_detail = 0.38, dark_str = 0.00,
                bloom_str = 0.36, bloom_thresh = 0.68, bloom_knee = 0.30, bloom_warmth = 0.24, bloom_spread = 0.50, glow_tail = 0.24, light_wrap = 0.10, god_rays = 0.28,
                ao_str = 0.90, env_str = 1.05, surface_light = 0.78, shade_warm = 0.64, shade_contrast = 0.48, shade_cool = 0.66, shade_dark = 0.30,
                shadow_density = 0.52, shadow_length = 1.08, shadow_soft = 1.25, shadow_fade = 0.40, shadow_oval_keep = 0.36,
                shadow_tint_r = 0.14, shadow_tint_g = 0.24, shadow_tint_b = 0.46,
                shadow_point_lights = 1, shadow_point_strength = 0.85, shadow_weather = 0.85, shadow_moon_blue = 0.58, shadow_flash_lights = 1,
                vol_lightrays = 1.05, vol_lightrays_everywhere = 1, vol_cloud_shade = 0.75, vol_canopy_shade = 0.95,
                vol_ground_fog = 0.55, vol_edge_fog = 0.70,
                ocean_pbr = 0.82, ocean_sky_refl = 0.60, ocean_sun_glow = 0.22, ocean_hide_waves = 0, water_refl_str = 0.85, water_refl_ripple = 0.60,
                wind_sway_enabled = 1, wind_sway_strength = 0.68, wind_wake_strength = 0.80, glint_str = 0.58,
                vfx_fire_embers = 0.95, vfx_ambient_motes = 0.95, vfx_footsteps = 0.95, hitfeel_enabled = 1,
                exposure = 0.09, temp = 0.10, tint = 0.03, contrast = 0.02, lightness = 0.005, gamma = 1.05,
                sat = 1.07, vibrance = 0.22, filmic = 0.40, hl_desat = 0.18, sun_fill = 0.00, tonemap_mode = 1,
                slope_r = 1.03, slope_g = 1.04, slope_b = 1.01,
                offset_r = 0.002, offset_g = 0.006, offset_b = 0.011,
                power_r = 0.98, power_g = 0.96, power_b = 0.98,
                gi_mode = 1, gi_strength = 0.75,
                vignette = 0.03, grain = 0.00, vanilla_cc = 0.70, snow_cap = 0.95,
            }),
        },
        {
            id        = "gothic_etching",
            preset_id = 3,
            zh        = "哥特版画",
            en        = "Gothic Woodcut",
            tag_zh    = "暗黑童话 · 浓墨纸纹",
            tag_en    = "Bold Ink · Print Grain",
            desc_zh   = "饥荒本味哥特钢笔插画！深邃炭墨勾边 + 暖羊皮纸高光与微纸纹。",
            desc_en   = "Tim Burton gothic ink: bold charcoal outlines & parchment grain.",
            accent    = { 0.82, 0.68, 0.98 },
            flags     = CopyFlags(2, { dark_clarity = false, clean_filter = false }),
            tune      = BuildGalleryTune(2, {
                sharp = 0.68, ink = 0.95, mip_bias = -0.25, sprite_detail = 0.55, ground_detail = 0.45, dark_str = 0.00,
                bloom_str = 0.34, bloom_thresh = 0.66, bloom_knee = 0.30, bloom_warmth = 0.32, bloom_spread = 0.46, glow_tail = 0.26, god_rays = 0.18,
                ao_str = 1.12, env_str = 1.00, surface_light = 0.84, shade_warm = 0.64, shade_contrast = 0.60, shade_cool = 0.64, shade_dark = 0.46,
                shadow_density = 0.60, shadow_length = 1.18, shadow_soft = 1.10, shadow_fade = 0.36, shadow_oval_keep = 0.40,
                shadow_tint_r = 0.08, shadow_tint_g = 0.12, shadow_tint_b = 0.26,
                shadow_point_lights = 1, shadow_point_strength = 0.95, shadow_weather = 0.80, shadow_moon_blue = 0.60, shadow_flash_lights = 1,
                vol_lightrays = 0.80, vol_lightrays_everywhere = 0, vol_cloud_shade = 0.75, vol_canopy_shade = 0.80,
                vol_ground_fog = 0.55, vol_edge_fog = 0.80,
                ocean_pbr = 0.70, ocean_sky_refl = 0.45, ocean_sun_glow = 0.14, ocean_hide_waves = 0, water_refl_str = 0.76,
                wind_sway_enabled = 1, wind_sway_strength = 0.52, wind_wake_strength = 0.68, glint_str = 0.40,
                vfx_fire_embers = 1.10, vfx_ambient_motes = 0.75, vfx_footsteps = 0.95, hitfeel_enabled = 1,
                exposure = 0.02, temp = -0.04, tint = -0.02, contrast = 0.08, lightness = 0.00, gamma = 1.01,
                sat = 0.92, vibrance = 0.08, filmic = 0.52, hl_desat = 0.24, sun_fill = 0.00, tonemap_mode = 1,
                slope_r = 1.04, slope_g = 1.01, slope_b = 0.98,
                offset_r = -0.004, offset_g = -0.001, offset_b = 0.006,
                power_r = 1.02, power_g = 1.02, power_b = 1.00,
                gi_mode = 1, gi_strength = 0.78,
                vignette = 0.10, grain = 0.09, vanilla_cc = 0.86, snow_cap = 0.95,
            }),
        },
        {
            id        = "moonlit_fire",
            preset_id = 3,
            zh        = "幻月暖夜",
            en        = "Moonlit Hearth",
            tag_zh    = "L2挡火 · 洞穴夜战",
            tag_en    = "L2 GI · Cave & Night",
            desc_zh   = "L2 石墙真实挡火光 + 清冷银蓝月影 + 暖琥珀火堆 + 暗部通透护眼。",
            desc_en   = "L2 wall-blocked firelight, silver moonlight & clear readable caves.",
            accent    = { 1.00, 0.58, 0.30 },
            flags     = CopyFlags(2, { dark_clarity = true, clean_filter = false }),
            tune      = BuildGalleryTune(2, {
                sharp = 0.62, ink = 0.65, mip_bias = -0.22, sprite_detail = 0.48, ground_detail = 0.40, dark_str = 0.40,
                bloom_str = 0.44, bloom_thresh = 0.64, bloom_knee = 0.30, bloom_warmth = 0.42, bloom_spread = 0.52, bloom_prot = 0.88, glow_tail = 0.32, light_wrap = 0.16, god_rays = 0.20,
                ao_str = 1.00, env_str = 1.00, surface_light = 0.84, shade_warm = 0.66, shade_contrast = 0.56, shade_cool = 0.64, shade_dark = 0.36,
                shadow_density = 0.56, shadow_length = 1.12, shadow_soft = 1.18, shadow_fade = 0.40, shadow_oval_keep = 0.36,
                shadow_tint_r = 0.10, shadow_tint_g = 0.16, shadow_tint_b = 0.36,
                shadow_point_lights = 1, shadow_point_strength = 0.96, shadow_dusk_point = 1.15, shadow_weather = 0.75, shadow_moon_blue = 0.72, shadow_flash_lights = 1,
                vol_lightrays = 0.85, vol_lightrays_everywhere = 0, vol_cloud_shade = 0.60, vol_canopy_shade = 0.70,
                vol_ground_fog = 0.50, vol_edge_fog = 0.70,
                ocean_pbr = 0.68, ocean_sky_refl = 0.46, ocean_sun_glow = 0.14, ocean_hide_waves = 0, water_refl_str = 0.75,
                wind_sway_enabled = 1, wind_sway_strength = 0.50, wind_wake_strength = 0.65, glint_str = 0.42,
                vfx_fire_embers = 1.20, vfx_ambient_motes = 0.85, vfx_footsteps = 0.90, hitfeel_enabled = 1,
                exposure = 0.06, temp = 0.10, tint = -0.02, contrast = 0.05, lightness = 0.005, gamma = 1.04,
                sat = 1.02, vibrance = 0.18, filmic = 0.46, hl_desat = 0.26, sun_fill = 0.00, tonemap_mode = 1,
                slope_r = 1.04, slope_g = 1.01, slope_b = 1.02,
                offset_r = 0.000, offset_g = 0.004, offset_b = 0.011,
                power_r = 0.98, power_g = 0.99, power_b = 0.97,
                gi_mode = 2, gi_strength = 0.88,
                vignette = 0.06, grain = 0.00, vanilla_cc = 0.74, snow_cap = 0.95,
            }),
        },
    }
end

function HS_SHARE.GetActiveBuiltinId()
    if current_visual_preset == 0 then return "vanilla" end
    if current_visual_preset == 1 then return "eyecare_hd" end
    if current_visual_preset == 2 then return "handpainted_remaster" end
    return HS_CFG.active_builtin_id
end

local LEGACY_GALLERY_ALIAS = {
    storybook      = "ghibli_watercolor",
    cozy_firelight = "moonlit_fire",
    misty_canopy   = "morning_fresh",
}

function HS_SHARE.FindBuiltinPreset(id_or_idx)
    local list = HS_SHARE.BUILTIN_GALLERY or {}
    if type(id_or_idx) == "number" then
        return list[id_or_idx]
    end
    if type(id_or_idx) == "string" then
        local key = id_or_idx:lower()
        key = LEGACY_GALLERY_ALIAS[key] or key
        for i = 1, #list do
            if list[i].id == key then
                return list[i]
            end
        end
    end
    return nil
end

function HS_SHARE.ApplyBuiltinPreset(id_or_idx)
    local ui_zh = ResolveUiIsZh()
    local entry = HS_SHARE.FindBuiltinPreset(id_or_idx)
    if not entry then
        return false, ui_zh and "未找到内置预设" or "Builtin preset not found", nil
    end

    -- Snapshot previous live state for 1-click Undo!
    local prev_flags = HS_SHARE.DecodeFlagsMaskToTable(EncodeCustomVisMask(custom_vis_flags))
    local prev_tune = {}
    for i = 1, #TUNE_KEYS do
        prev_tune[TUNE_KEYS[i]] = vis_tune[TUNE_KEYS[i]]
    end
    local prev_preset = current_visual_preset
    local prev_name = HS_SHARE.current_scheme_name
    local prev_builtin = HS_CFG.active_builtin_id

    if entry.preset_id ~= nil and entry.preset_id >= 0 and entry.preset_id <= 2 then
        current_visual_preset = entry.preset_id
        HS_SHARE.current_scheme_name = ui_zh and entry.zh or entry.en
        HS_CFG.active_builtin_id = entry.id
        if entry.preset_id == 0 then
            HS_CFG.clarity_grade = 0
        elseif entry.preset_id == 1 then
            if (HS_CFG.clarity_grade or 0) == 0 then HS_CFG.clarity_grade = 1 end
        else
            if (HS_CFG.clarity_grade or 0) < 2 then HS_CFG.clarity_grade = 2 end
        end
    else
        for i = 1, #HS_SHARE.FLAG_KEYS_ORDER do
            local fk = HS_SHARE.FLAG_KEYS_ORDER[i]
            custom_vis_flags[fk] = (entry.flags[fk] == true)
        end
        for i = 1, #TUNE_KEYS do
            local tk = TUNE_KEYS[i]
            vis_tune[tk] = ClampTuneValue(tk, entry.tune[tk])
        end
        current_visual_preset = 3
        HS_SHARE.current_scheme_name = ui_zh and entry.zh or entry.en
        HS_CFG.active_builtin_id = entry.id
        if (HS_CFG.clarity_grade or 0) < 2 then
            HS_CFG.clarity_grade = 2
        end
    end

    visual_bench_timer = 12.0
    HS_SHARE.last_import_undo = {
        flags      = prev_flags,
        tune       = prev_tune,
        preset     = prev_preset,
        name       = prev_name,
        builtin_id = prev_builtin,
    }
    SyncToNativePlugin(true)
    if current_visual_preset == 3 then
        HS_SHARE.ExportJsonPresetLibrary()
    end
    hud_dirty_now = true
    return true, nil, entry
end

rawset(GLOBAL, "c_hspreset", function(arg1)
    local ui_zh = ResolveUiIsZh()
    local list = HS_SHARE.BUILTIN_GALLERY or {}
    if arg1 == nil or arg1 == "list" then
        local active = HS_SHARE.GetActiveBuiltinId()
        GLOBAL.print(ui_zh
            and string.format("[HyperShade 预设面板] 内置 %d 套原创手绘美学档位（输入 c_hspreset(编号或id) 一键切换）：", #list)
            or string.format("[HyperShade Presets] %d built-in curated looks (run c_hspreset(index_or_id) to apply):", #list))
        for i = 1, #list do
            local p = list[i]
            local mark = (active == p.id) and "*" or " "
            GLOBAL.print(string.format("  %s [%d] %-15s %s — %s",
                mark, i, p.id, ui_zh and p.zh or p.en, ui_zh and p.desc_zh or p.desc_en))
        end
        return true
    end
    local ok, err, entry = HS_SHARE.ApplyBuiltinPreset(arg1)
    if ok and entry then
        GLOBAL.print(ui_zh
            and string.format("[HyperShade 预设] 已切换至「%s」（可 c_hsshare('undo') 一键撤销）", entry.zh)
            or string.format("[HyperShade Preset] Applied '%s' (run c_hsshare('undo') to revert)", entry.en))
        return true
    end
    GLOBAL.print("[HyperShade Preset] " .. tostring(err or "unknown preset"))
    return false
end)

-- =============================================================================
-- HyperShade Visual Closed-Loop (Reference Image / Live Frame -> Capability
-- Whitelist Optimization -> Transactional HS1- Share Code)
-- Note: HS1- guarantees parameter-state reproduction (final rendered pixels
-- vary with GPU driver, resolution, scene & backend). Only owned controllable
-- pipeline parameters are mapped; zero third-party shaders/assets are read.
-- =============================================================================
HS_SHARE.Look = {
    pending     = false,
    pending_opt = nil,
    last_result = nil,
    last_code   = "",
    -- Owned grading whitelist keys reset before applying newly fitted look
    whitelist_reset_keys = {
        "exposure", "temp", "tint", "contrast", "lightness", "gamma",
        "sat", "vibrance", "filmic", "hl_desat", "sun_fill", "original_mix",
        "slope_r", "slope_g", "slope_b",
        "offset_r", "offset_g", "offset_b",
        "power_r", "power_g", "power_b",
        "vignette",
    },
}

function HS_SHARE.Look.FormatError(err_code, ui_zh)
    local e = tostring(err_code or "unknown_error")
    local map_zh = {
        native_dll_missing            = "需要安装新版 dinput8.dll 原生引擎才能启用视觉特征分析",
        clipboard_has_text_not_image  = "剪贴板里当前是文字而非图片：请先 Win+Shift+S 截图或右键复制图片/图片文件",
        clipboard_no_image            = "剪贴板为空或不含图片：请先 Win+Shift+S 截图或复制图片后再试",
        clipboard_hdrop_not_image     = "剪贴板复制的文件不是常见图片格式（支持 PNG/JPG/BMP/WebP）",
        clipboard_open_failed         = "暂时无法读取系统剪贴板（可能正被其他程序占用），请重试",
        dib_truncated_pixels          = "剪贴板位图数据不完整，请重新截图或复制原图",
        dib_invalid_dimensions        = "参考图尺寸异常，无法分析",
        reference_image_too_dark      = "参考图几乎全黑，缺少有效色彩与影调信息",
        no_world_frame_for_same_frame = "未捕获到游戏世界画面（请进入游戏世界后再使用同帧捕获）",
        wic_decode_stream_failed      = "系统图片解码失败，请换用 PNG/JPG/BMP 或重新截图",
        wic_decode_file_failed        = "无法打开或解码目标图片文件，请检查路径与格式",
    }
    local map_en = {
        native_dll_missing            = "Updated dinput8.dll native engine is required for visual look matching",
        clipboard_has_text_not_image  = "Clipboard contains text, not an image: press Win+Shift+S or copy an image first",
        clipboard_no_image            = "No image found in clipboard: take a screenshot or copy an image file first",
        clipboard_hdrop_not_image     = "Copied file is not a supported image format (PNG/JPG/BMP/WebP)",
        clipboard_open_failed         = "Could not open system clipboard right now, please retry",
        dib_truncated_pixels          = "Clipboard DIB image data is truncated, please re-copy",
        dib_invalid_dimensions        = "Reference image dimensions are invalid",
        reference_image_too_dark      = "Reference image is nearly pitch-black (insufficient tonal data)",
        no_world_frame_for_same_frame = "No world frame captured (enter gameplay before using Same-Frame capture)",
        wic_decode_stream_failed      = "Windows WIC failed to decode clipboard image",
        wic_decode_file_failed        = "Failed to open or decode image file path",
    }
    if ui_zh and map_zh[e] then return map_zh[e] end
    if (not ui_zh) and map_en[e] then return map_en[e] end
    return (ui_zh and "视觉分析失败：" or "Look match failed: ") .. e
end

local toast_timer = 0
local toast_msg = nil

function HS_SHARE.Look.ApplyFittedResult(res, opts)
    local ui_zh = ResolveUiIsZh()
    if type(res) ~= "table" or type(res.params) ~= "table" then
        return false, HS_SHARE.Look.FormatError("invalid_result", ui_zh), nil
    end

    if res.warning == "no_post_colourcube_delta" then
        local msg = ui_zh
            and "未检测到 ColourCube 之后的外置后处理变化；若目标效果在滤镜/世界阶段，请截图后点「吸取剪贴板截图」"
            or "No post-ColourCube shader delta detected; take a screenshot and use Match Clipboard instead"
        return false, msg, nil
    end

    -- Clone current player flags & tune so all non-grading settings (shadows/wind/water/combat/FPS) stay untouched!
    local cur_fl = GetActiveVisualFlags()
    local cur_tn = GetActiveVisTune()
    local fl = {}
    for k, v in pairs(cur_fl) do fl[k] = v end
    local tn = {}
    for i = 1, #TUNE_KEYS do
        local tk = TUNE_KEYS[i]
        tn[tk] = ClampTuneValue(tk, cur_tn[tk])
    end

    -- Reset ONLY owned grading whitelist knobs before writing newly fitted values
    local reset_list = HS_SHARE.Look.whitelist_reset_keys
    for i = 1, #reset_list do
        local rk = reset_list[i]
        if TUNE_BOUNDS[rk] then tn[rk] = TUNE_BOUNDS[rk].default end
    end

    for k, v in pairs(res.params) do
        if TUNE_BOUNDS[k] and type(v) == "number" and v == v then
            tn[k] = ClampTuneValue(k, v)
        end
    end
    fl.tone = true
    if res.sharp_fitted == true and type(res.params.sharp) == "number" then
        fl.sharp_bcas = true
    end

    local mode_tag = (res.mode == "same_frame") and (ui_zh and "同帧捕获" or "FrameMatch")
        or ((res.mode == "same_scene") and (ui_zh and "同场景匹配" or "ExactMatch")
            or (ui_zh and "截图风格" or "LookMatch"))
    local scheme_name = (type(opts) == "table" and type(opts.name) == "string" and #opts.name > 0)
        and opts.name or mode_tag

    local code = HS_SHARE.EncodeShareCodeFromState(fl, tn, scheme_name)
    local ok_imp, err_imp = HS_SHARE.ImportSharePayloadTransactional(code)
    if not ok_imp then
        return false, tostring(err_imp or "import_failed"), nil
    end

    if type(opts) == "table" and opts.copy_code == true then
        HS_SHARE.TryWriteClipboard(code)
    end

    HS_SHARE.Look.last_result = res
    HS_SHARE.Look.last_code   = code

    local c_pct = math.floor((tonumber(res.color_confidence) or 0) * 100 + 0.5)
    local s_pct = math.floor((tonumber(res.spatial_confidence) or 0) * 100 + 0.5)
    local de_a  = tonumber(res.delta_e_after) or 0
    local ms_v  = tonumber(res.elapsed_ms) or 0
    local mode_lbl = (res.mode == "same_frame")
        and (ui_zh and "同帧后处理匹配" or "Same-Frame")
        or ((res.mode == "same_scene")
            and (ui_zh and "同场景精确匹配" or "Same-Scene")
            or (ui_zh and "通用风格迁移" or "General Look"))
    local spatial_note
    if res.mode == "general" then
        spatial_note = ui_zh and "暗角/泛光建议微调" or "tweak bloom/vig manually"
    else
        spatial_note = ui_zh and string.format("空间置信度%d%%", s_pct) or string.format("spatial %d%%", s_pct)
    end
    local warn_note = ""
    if res.warning == "misaligned_fallback_general" then
        warn_note = ui_zh and "（视角未对齐，已自动转通用迁移）" or " (misaligned -> general)"
    end
    local summary = ui_zh
        and string.format("%s%s · 色彩置信度%d%% · %s · ΔE=%.1f · %.0fms（已生成HS1码，可微调/撤销）",
            mode_lbl, warn_note, c_pct, spatial_note, de_a, ms_v)
        or string.format("%s%s · color %d%% · %s · dE=%.1f · %.0fms (HS1 applied, tweak/undo ready)",
            mode_lbl, warn_note, c_pct, spatial_note, de_a, ms_v)

    toast_msg = ui_zh
        and string.format("HyperShade %s完成（色彩置信度%d%% · ΔE=%.1f）", mode_lbl, c_pct, de_a)
        or string.format("HyperShade %s done (color %d%%, dE=%.1f)", mode_lbl, c_pct, de_a)
    toast_timer = 3.5
    hud_dirty_now = true
    return true, summary, code
end

function HS_SHARE.Look.Start(mode_str, opts)
    local ui_zh = ResolveUiIsZh()
    local fnStart = rawget(GLOBAL, "HyperSmooth_StartLookMatch")
    local fnPoll  = rawget(GLOBAL, "HyperSmooth_PollLookMatch")
    if type(fnStart) ~= "function" or type(fnPoll) ~= "function" then
        return false, HS_SHARE.Look.FormatError("native_dll_missing", ui_zh)
    end
    local m = (type(mode_str) == "string" and #mode_str > 0) and mode_str or "clipboard"
    local fp = (type(opts) == "table" and type(opts.file_path) == "string") and opts.file_path or nil
    local ok_pcall, ok_start, detail
    if fp then
        ok_pcall, ok_start, detail = pcall(fnStart, m, fp)
    else
        ok_pcall, ok_start, detail = pcall(fnStart, m)
    end
    if not ok_pcall then
        return false, HS_SHARE.Look.FormatError(tostring(ok_start), ui_zh)
    end
    if not ok_start then
        return false, HS_SHARE.Look.FormatError(detail, ui_zh)
    end
    HS_SHARE.Look.pending = true
    HS_SHARE.Look.pending_opt = (type(opts) == "table") and opts or {}
    return true, detail
end

function HS_SHARE.Look.TickPoll()
    if not HS_SHARE.Look.pending then return end
    local fnPoll = rawget(GLOBAL, "HyperSmooth_PollLookMatch")
    if type(fnPoll) ~= "function" then
        HS_SHARE.Look.pending = false
        return
    end
    local ok_p, st, payload = pcall(fnPoll)
    if not ok_p then
        HS_SHARE.Look.pending = false
        return
    end
    if st == "capturing" or st == "solving" then
        return
    end
    HS_SHARE.Look.pending = false
    local opts = HS_SHARE.Look.pending_opt or {}
    HS_SHARE.Look.pending_opt = nil
    local cb = opts.on_complete

    if st == "done" and type(payload) == "table" then
        local ok, msg, code = HS_SHARE.Look.ApplyFittedResult(payload, opts)
        if type(cb) == "function" then
            pcall(cb, ok, msg, code, payload)
        elseif GLOBAL.print then
            GLOBAL.print("[HyperShade Look] " .. tostring(msg))
            if code then GLOBAL.print("[HyperShade HS1] " .. tostring(code)) end
        end
    elseif st == "error" then
        local msg = HS_SHARE.Look.FormatError(payload, ResolveUiIsZh())
        if type(cb) == "function" then
            pcall(cb, false, msg, nil, nil)
        elseif GLOBAL.print then
            GLOBAL.print("[HyperShade Look] " .. msg)
        end
    end
end

HS_SHARE.Look.ConsoleCmd = function(arg1, arg2)
    local ui_zh = ResolveUiIsZh()
    local a1 = type(arg1) == "string" and (arg1:match("^%s*(.-)%s*$") or ""):lower() or "clipboard"
    if a1 == "undo" then
        local ok = HS_SHARE.UndoLastShareImport()
        GLOBAL.print(ok
            and (ui_zh and "[HyperShade 视觉闭环] 已撤销上次风格匹配，恢复原配置" or "[HyperShade Look] Reverted to previous config")
            or (ui_zh and "[HyperShade 视觉闭环] 没有可撤销记录" or "[HyperShade Look] Nothing to undo"))
        return ok
    elseif a1 == "caps" or a1 == "whitelist" then
        local fnCaps = rawget(GLOBAL, "HyperSmooth_GetLookCapabilities")
        if type(fnCaps) ~= "function" then
            GLOBAL.print(HS_SHARE.Look.FormatError("native_dll_missing", ui_zh))
            return false
        end
        local caps = fnCaps() or {}
        local keys = {}
        for i = 1, #caps do
            keys[#keys + 1] = string.format("%s[%.2f..%.2f]", tostring(caps[i].key), caps[i].min or 0, caps[i].max or 0)
        end
        GLOBAL.print(string.format("[HyperShade Capability Whitelist (%d)] %s", #caps, table.concat(keys, ", ")))
        return caps
    end

    local opts = { copy_code = false }
    local mode = "clipboard"
    if a1 == "general" or a1 == "exact" or a1 == "same_scene" or a1 == "same_frame" or a1 == "frame" then
        mode = a1
    elseif a1 == "file" and type(arg2) == "string" and #arg2 > 0 then
        mode = "file"
        opts.file_path = arg2
    end

    local ok, err = HS_SHARE.Look.Start(mode, opts)
    if ok then
        GLOBAL.print(ui_zh
            and "[HyperShade 视觉闭环] 已在后台线程启动特征分析与参数拟合（完成后自动应用并输出 HS1- 分享码）..."
            or "[HyperShade Look] Started background visual analysis & fitting (will auto-apply & print HS1- code)...")
    else
        GLOBAL.print("[HyperShade Look] " .. tostring(err))
    end
    return ok
end
rawset(GLOBAL, "c_hslook", HS_SHARE.Look.ConsoleCmd)
rawset(GLOBAL, "c_hsmatch", HS_SHARE.Look.ConsoleCmd)

rawset(GLOBAL, "c_hsclip", function(on)
    if type(on) == "boolean" then
        HS_CFG.clip_cursor = on
    elseif type(on) == "number" then
        HS_CFG.clip_cursor = (on ~= 0)
    else
        HS_CFG.clip_cursor = not (HS_CFG.clip_cursor == true)
    end
    SyncToNativePlugin(true)
    GLOBAL.print(L(
        "[HyperSmooth] 双屏防甩出鼠标锁: ",
        "[HyperSmooth] Dual-Monitor Cursor Lock: ",
        "[HyperSmooth] マルチモニタカーソルロック: ",
        "[HyperSmooth] 듀얼모니터 커서 잠금: "
    ) .. (HS_CFG.clip_cursor
        and L("开 (ESC/控制台/切屏自动解锁)", "ON (auto-unlocks on Pause/Console/Alt+Tab)", "オン (ポーズ/コンソール/Alt+Tabで自動解除)", "켜짐 (일시정지/콘솔/Alt+Tab 자동해제)")
        or L("关", "OFF", "オフ", "꺼짐")))
end)

rawset(GLOBAL, "c_hscrashreport", function()
    local fnPath = rawget(GLOBAL, "HyperSmooth_GetCrashReportPath")
    local p = ""
    if type(fnPath) == "function" then
        local ok_p, res_p = pcall(fnPath)
        if ok_p and type(res_p) == "string" then p = res_p end
    end
    if #p > 0 then
        GLOBAL.print(L(
            "[HyperSmooth 崩溃侦探] 已就绪! 崩溃后将自动生成归因报告 -> ",
            "[HyperSmooth Crash Detective] Armed! Auto-writes blame report on crash -> ",
            "[HyperSmooth クラッシュ探偵] 待機中! クラッシュ時にレポートを自動生成 -> ",
            "[HyperSmooth 크래시 분석] 대기 중! 크래시 발생 시 자동 리포트 생성 -> "
        ) .. p)
    else
        GLOBAL.print(L(
            "[HyperSmooth 崩溃侦探] 需要原生 bin64/dinput8.dll v2.9.5+ 支持",
            "[HyperSmooth Crash Detective] Requires native bin64/dinput8.dll v2.9.5+",
            "[HyperSmooth クラッシュ探偵] ネイティブ bin64/dinput8.dll v2.9.5+ が必要です",
            "[HyperSmooth 크래시 분석] 네이티브 bin64/dinput8.dll v2.9.5+ 이 필요합니다"
        ))
    end
end)

rawset(GLOBAL, "c_hsbench", function(on)
    if on == nil then
        visual_bench_pinned = not visual_bench_pinned
    else
        visual_bench_pinned = on and true or false
    end
    hud_dirty_now = true
    GLOBAL.print(L(
        "[HyperSmooth] HUD 显卡/显存测试条 -> ",
        "[HyperSmooth] HUD GPU/VRAM benchmark strip -> ",
        "[HyperSmooth] HUD GPU/VRAM ベンチマーク表示 -> ",
        "[HyperSmooth] HUD GPU/VRAM 벤치마크 바 -> "
    ) .. (visual_bench_pinned
        and L("常驻开启", "PINNED ON", "常時表示", "항상 켜짐")
        or L("仅切画质时显示", "AUTO", "自動表示", "자동 표시")))
end)

--------------------------------------------------------------------------------
-- 1. Fast Mod Scan: cache parsed modinfo for disabled mods so switching menus
--    doesn't re-read & re-compile 70+ unused modinfo.lua files from disk.
--    v2.2.1: preserves savedata.known_mods[modname].modinfo write-back and
--    bypasses cache on ServerCreationScreen / game_modes mods (100% DSA safe).
--    v2.6.0.2: NEVER intercept UpdateSingleModInfo / DoesModExist / server-join
--    verification (networking.lua:L413,L440,L443) where disabled server mods
--    are refreshed from disk after Workshop download -> fixes false
--    SERVER_MODS_WORKSHOP_VERSION_MISMATCH ("服务器正在运行旧版本模组")!
--------------------------------------------------------------------------------
if HS_CFG.FAST_MOD_SCAN and KnownModIndex and KnownModIndex.LoadModInfo then
    local fast_scan_bypass = 0
    local function WrapBypass(fn_name)
        local orig = KnownModIndex[fn_name]
        if type(orig) ~= "function" then return end
        KnownModIndex[fn_name] = function(self, ...)
            fast_scan_bypass = fast_scan_bypass + 1
            local ok, r1, r2, r3, r4 = pcall(orig, self, ...)
            fast_scan_bypass = fast_scan_bypass - 1
            if not ok then
                GLOBAL.error(r1)
            end
            return r1, r2, r3, r4
        end
    end
    WrapBypass("UpdateSingleModInfo")
    WrapBypass("DoesModExist")

    local old_LoadModInfo = KnownModIndex.LoadModInfo
    KnownModIndex.LoadModInfo = function(self, modname, prev_info)
        if fast_scan_bypass == 0 and prev_info ~= nil and modname ~= nil
            and prev_info.version ~= nil and prev_info.game_modes == nil then
            local fe = GLOBAL.TheFrontEnd
            local scr = fe and fe:GetActiveScreen()
            local sname = scr ~= nil and scr.name or nil
            -- Only use cached modinfo on idle menu screens (MainScreen / ModsScreen).
            -- Always read fresh modinfo.lua on ServerListingScreen, ServerCreationScreen,
            -- ConnectingToGamePopup, PopupDialogScreen ("Downloading Mods"), or in-game!
            local allow_menu_cache = (sname == "MainScreen" or sname == "ModsScreen")
            if allow_menu_cache and modname ~= "workshop-2657513551" then
                local enabled = (self.IsModEnabledAny and self:IsModEnabledAny(modname))
                    or (self.IsModTempEnabled and self:IsModTempEnabled(modname))
                    or (self.IsModForceEnabled and self:IsModForceEnabled(modname))
                if not enabled then
                    if self.savedata and self.savedata.known_mods and self.savedata.known_mods[modname] then
                        self.savedata.known_mods[modname].modinfo = prev_info
                    end
                    return prev_info
                end
            end
        end
        return old_LoadModInfo(self, modname, prev_info)
    end
end

--------------------------------------------------------------------------------
-- 2. Skip Top Popular Mods Steam Query ("Getting top mod details...", 3-13s)
--------------------------------------------------------------------------------
if HS_CFG.SKIP_TOP_MODS_QUERY and TheSim and getmetatable then
    pcall(function()
        local mt = getmetatable(TheSim)
        local idx = mt and mt.__index
        if type(idx) == "table" and type(idx.QueryTopMods) == "function" then
            idx.QueryTopMods = function(_, cb)
                if type(cb) == "function" then
                    pcall(cb, {}, false, 0)
                end
            end
        end
    end)
end

--------------------------------------------------------------------------------
-- 2B. Unconditional SimReset / DoRestart / Shutdown Teardown & ShadeType Reuse
--     Ensures VolLight (ShadeRenderer texHandles) and VFX hosts cleanly disarm
--     before UnloadPrefabs tears down mod assets (prevents C++ dangling-tex AV).
--------------------------------------------------------------------------------
pcall(function()
    local function RunPreResetTeardown(instanceparameters)
        InvalidateStaticBridgeCache()
        local ok_vl, vl = pcall(function() return HS_VOLLIGHT end)
        if ok_vl and type(vl) == "table" then
            if type(vl.GetPersistentShadeIds) == "function" then
                local ok_ids, sids = pcall(vl.GetPersistentShadeIds)
                if ok_ids and type(sids) == "table" then
                    if instanceparameters == nil then
                        instanceparameters = {}
                    end
                    instanceparameters._hakimi_shade_types = sids
                    local s = rawget(GLOBAL, "Settings")
                    if type(s) == "table" then
                        s._hakimi_shade_types = sids
                    end
                end
            end
            if type(vl.Shutdown) == "function" then
                pcall(vl.Shutdown)
            end
        end
        local ok_vfx, vfx = pcall(function() return HS_VFX end)
        if ok_vfx and type(vfx) == "table" and type(vfx.Shutdown) == "function" then
            pcall(vfx.Shutdown)
        end
        return instanceparameters
    end

    local orig_SimReset = rawget(GLOBAL, "SimReset")
    if type(orig_SimReset) == "function" then
        rawset(GLOBAL, "SimReset", function(instanceparameters, ...)
            local ip = RunPreResetTeardown(instanceparameters)
            return orig_SimReset(ip, ...)
        end)
    end
    local orig_DoRestart = rawget(GLOBAL, "DoRestart")
    if type(orig_DoRestart) == "function" then
        rawset(GLOBAL, "DoRestart", function(...)
            RunPreResetTeardown(nil)
            return orig_DoRestart(...)
        end)
    end
    local orig_Shutdown = rawget(GLOBAL, "Shutdown")
    if type(orig_Shutdown) == "function" then
        rawset(GLOBAL, "Shutdown", function(...)
            RunPreResetTeardown(nil)
            return orig_Shutdown(...)
        end)
    end
end)

--------------------------------------------------------------------------------
-- 3. Pure-Client Zero-Reload Cave <-> Surface Acceleration (Cross-SimReset!)
--    v2.4.1 FIX: Hook SimReset() to persist _hakimi_kept_worlds AND
--    _hakimi_kept_chars inside instanceparameters across TheSim:Reset()!
--    Keeps vanilla "forest"/"cave" AND active character prefabs hot in client
--    RAM across BACKEND shard migrations; cleanly unloads ALL on FRONTEND.
--------------------------------------------------------------------------------
if HS_CFG.KEEP_SHARD_ASSETS and TheSim and getmetatable then
    pcall(function()
        local mt = getmetatable(TheSim)
        local idx = mt and mt.__index
        if type(idx) ~= "table" or type(idx.LoadPrefabs) ~= "function" or type(idx.UnloadPrefabs) ~= "function" then
            return
        end

        local VANILLA_WORLDS = { forest = true, cave = true }
        local Settings = GLOBAL.Settings
        if Settings then
            if type(Settings._hakimi_kept_worlds) ~= "table" then Settings._hakimi_kept_worlds = {} end
            if type(Settings._hakimi_kept_chars)  ~= "table" then Settings._hakimi_kept_chars  = {} end
        end

        -- CRITICAL: Forward kept asset maps through SimReset(instanceparameters) so
        -- TheSim:Reset() VM rebuild NEVER wipes them!
        local orig_SimReset = rawget(GLOBAL, "SimReset")
        if type(orig_SimReset) == "function" then
            rawset(GLOBAL, "SimReset", function(instanceparameters, ...)
                if instanceparameters == nil then
                    instanceparameters = {}
                end
                local s = GLOBAL.Settings
                if s and s.current_asset_set ~= "FORCERESET" then
                    if type(s._hakimi_kept_worlds) == "table" then
                        instanceparameters._hakimi_kept_worlds = s._hakimi_kept_worlds
                    end
                    if type(s._hakimi_kept_chars) == "table" then
                        instanceparameters._hakimi_kept_chars = s._hakimi_kept_chars
                    end
                end
                return orig_SimReset(instanceparameters, ...)
            end)
        end

        local old_LoadPrefabs = idx.LoadPrefabs
        local old_UnloadPrefabs = idx.UnloadPrefabs
        local shard_prefab_telemetry = { Load = { hits = 0, skips = 0, calls = 0, seconds = 0, last_log = nil },
            Unload = { hits = 0, skips = 0, calls = 0, seconds = 0, last_log = nil } }
        local function ShardPrefabNow()
            local fn = rawget(GLOBAL, "GetTimeRealSeconds")
            if type(fn) == "function" then
                local ok, value = pcall(fn)
                if ok and type(value) == "number" then return value end
            end
            return type(_os_clock) == "function" and _os_clock() or nil
        end
        local function RecordShardPrefabTelemetry(kind, hit_count, skip_count, started)
            local stats = shard_prefab_telemetry[kind]
            local finished = ShardPrefabNow()
            stats.hits = stats.hits + hit_count
            stats.skips = stats.skips + skip_count
            stats.calls = stats.calls + 1
            if started ~= nil and finished ~= nil and finished >= started then
                stats.seconds = stats.seconds + finished - started
            end
            if finished ~= nil and (stats.last_log == nil or finished - stats.last_log >= 2) then
                stats.last_log = finished
                local printer = rawget(GLOBAL, "print")
                if type(printer) == "function" then
                    printer(string.format("[HyperSmooth ShardPrefabs] %s hitCount=%d skipCount=%d calls=%d elapsed=%.4fs",
                        kind, stats.hits, stats.skips, stats.calls, stats.seconds))
                end
                stats.hits, stats.skips, stats.calls, stats.seconds = 0, 0, 0, 0
            end
        end

        local function IsPureMultiplayerClient(s)
            if not s or s.one_player_mode then
                return false
            end
            local net = GLOBAL.TheNet
            if net and net.GetIsServer and net:GetIsServer() then
                return false
            end
            return true
        end

        local function UnloadKeptChars(sim, s, exclude_list)
            if type(s._hakimi_kept_chars) ~= "table" then return end
            local seen = {}
            if type(exclude_list) == "table" then
                for i = 1, #exclude_list do seen[exclude_list[i]] = true end
            end
            local extras = {}
            for kc in pairs(s._hakimi_kept_chars) do
                if not seen[kc] then
                    seen[kc] = true
                    extras[#extras + 1] = kc
                end
            end
            s._hakimi_kept_chars = {}
            if #extras > 0 then
                pcall(old_UnloadPrefabs, sim, extras)
            end
        end

        local function UnloadAllKeptWorldsAndChars(sim, s, exclude_world)
            local extras = {}
            local seen = {}
            if exclude_world then seen[exclude_world] = true end
            if type(s._hakimi_kept_worlds) == "table" then
                for kw in pairs(s._hakimi_kept_worlds) do
                    if not seen[kw] then
                        seen[kw] = true
                        extras[#extras + 1] = kw
                    end
                end
                s._hakimi_kept_worlds = {}
            end
            if type(s._hakimi_kept_chars) == "table" then
                for kc in pairs(s._hakimi_kept_chars) do
                    if not seen[kc] then
                        seen[kc] = true
                        extras[#extras + 1] = kc
                    end
                end
                s._hakimi_kept_chars = {}
            end
            if #extras > 0 then
                pcall(old_UnloadPrefabs, sim, extras)
            end
        end

        idx.LoadPrefabs = function(sim, prefabs, ...)
            local s = GLOBAL.Settings
            if IsPureMultiplayerClient(s) and s.current_asset_set == "BACKEND" and type(prefabs) == "table" then
                local started = ShardPrefabNow()
                local hit_count = 0
                local skip_count = 0
                -- 1) World layer (forest / cave): skip completely if already hot in RAM!
                if #prefabs == 1 and VANILLA_WORLDS[prefabs[1]] then
                    local w = prefabs[1]
                    s._hakimi_kept_worlds = (type(s._hakimi_kept_worlds) == "table") and s._hakimi_kept_worlds or {}
                    if s._hakimi_kept_worlds[w] then
                        hit_count = 1
                        RecordShardPrefabTelemetry("Load", hit_count, skip_count, started)
                        return
                    end
                    s._hakimi_kept_worlds[w] = true
                    skip_count = #prefabs
                    local ret = old_LoadPrefabs(sim, prefabs, ...)
                    RecordShardPrefabTelemetry("Load", hit_count, skip_count, started)
                    return ret
                end
                -- 2) Active character prefabs (gamelogic.lua:L426): filter out already-kept chars!
                if type(s._hakimi_kept_chars) == "table" and next(s._hakimi_kept_chars) ~= nil and #prefabs > 0 then
                    local any_kept = false
                    for i = 1, #prefabs do
                        if s._hakimi_kept_chars[prefabs[i]] then
                            any_kept = true
                            hit_count = hit_count + 1
                        end
                    end
                    if any_kept then
                        local remaining = {}
                        for i = 1, #prefabs do
                            local p = prefabs[i]
                            if not s._hakimi_kept_chars[p] then
                                remaining[#remaining + 1] = p
                            end
                        end
                        skip_count = #remaining
                        if #remaining == 0 then
                            RecordShardPrefabTelemetry("Load", hit_count, skip_count, started)
                            return
                        end
                        local ret = old_LoadPrefabs(sim, remaining, ...)
                        if type(s.loaded_characters) == "table" then
                            local is_char = {}
                            for i = 1, #s.loaded_characters do is_char[s.loaded_characters[i]] = true end
                            for i = 1, #remaining do
                                if is_char[remaining[i]] then
                                    s._hakimi_kept_chars[remaining[i]] = true
                                end
                            end
                        end
                        RecordShardPrefabTelemetry("Load", hit_count, skip_count, started)
                        return ret
                    end
                end
                skip_count = #prefabs
                local ret = old_LoadPrefabs(sim, prefabs, ...)
                RecordShardPrefabTelemetry("Load", hit_count, skip_count, started)
                return ret
            end
            return old_LoadPrefabs(sim, prefabs, ...)
        end

        idx.UnloadPrefabs = function(sim, prefabs, ...)
            local s = GLOBAL.Settings
            if s and type(prefabs) == "table" then
                -- A) Returning to FRONTEND / FORCERESET: cleanly unload all kept worlds & chars (zero double-unload!)
                if s.current_asset_set == "FRONTEND" or s.current_asset_set == "FORCERESET" then
                    local excl = (#prefabs == 1 and VANILLA_WORLDS[prefabs[1]]) and prefabs[1] or nil
                    local ret = old_UnloadPrefabs(sim, prefabs, ...)
                    if excl then
                        UnloadAllKeptWorldsAndChars(sim, s, excl)
                    elseif s.loaded_characters ~= nil and prefabs == s.loaded_characters then
                        UnloadKeptChars(sim, s, prefabs)
                    end
                    return ret
                end
                -- B) BACKEND -> BACKEND shard migration (Forest <-> Caves):
                if IsPureMultiplayerClient(s) and s.current_asset_set == "BACKEND" and s.last_asset_set == "BACKEND" then
                    local started = ShardPrefabNow()
                    if #prefabs == 1 and VANILLA_WORLDS[prefabs[1]] then
                        s._hakimi_kept_worlds = (type(s._hakimi_kept_worlds) == "table") and s._hakimi_kept_worlds or {}
                        s._hakimi_kept_worlds[prefabs[1]] = true
                        RecordShardPrefabTelemetry("Unload", 1, 0, started)
                        return
                    end
                    if s.loaded_characters ~= nil and prefabs == s.loaded_characters then
                        s._hakimi_kept_chars = (type(s._hakimi_kept_chars) == "table") and s._hakimi_kept_chars or {}
                        for i = 1, #prefabs do
                            s._hakimi_kept_chars[prefabs[i]] = true
                        end
                        RecordShardPrefabTelemetry("Unload", #prefabs, 0, started)
                        return
                    end
                    local ret = old_UnloadPrefabs(sim, prefabs, ...)
                    RecordShardPrefabTelemetry("Unload", 0, #prefabs, started)
                    return ret
                end
            end
            return old_UnloadPrefabs(sim, prefabs, ...)
        end
    end)
end

--------------------------------------------------------------------------------
-- 4. Skip Blocking MOTD Network Wait: mark MOTD ready from local cache immediately.
--    Does NOT affect Steam/Klei online login, skins, or multiplayer.
--------------------------------------------------------------------------------
if HS_CFG.SKIP_MOTD_DELAY then
    AddClassPostConstruct("motdmanager", function(self)
        local old_DownloadMotdInfo = self.DownloadMotdInfo
        if old_DownloadMotdInfo then
            self.DownloadMotdInfo = function(mgr, remaining_retries)
                if mgr.LoadCachedImages then
                    pcall(mgr.LoadCachedImages, mgr)
                end
                if mgr.SetLoadingDone and not mgr.is_loading_done then
                    pcall(mgr.SetLoadingDone, mgr)
                end
                return
            end
        end
    end)
end

--------------------------------------------------------------------------------
-- 5. Frame-Rate-Independent Exponential Damping + 240Hz Phase-Locked FollowCamera
--    a) Exponential Damping: calibrated to 60Hz reference so 120/144/240Hz have
--       identical pan/zoom/rotate feel.
--    b) [v2.6.0 Pillar 1] 240Hz Phase-Locked Lag-Comp-OFF Camera Target Smoothing:
--       When Lag Compensation is OFF (target == ThePlayer & locomotor == nil) and
--       240Hz interpolation is active, Klei's FollowCamera:Update still reads raw
--       30Hz Transform:GetWorldPosition(), causing subtle 30Hz background judder.
--       Phase-locking camera tracking to the exact C0 segment curve (auto-bypassing
--       >111Hz continuous physics, snapping on teleports / Snap() / target change,
--       and preserving 100% of focalpoint, screenoffset & shake) syncs Sprite +
--       Dynamic Light + Camera onto one single 240Hz curve!
--------------------------------------------------------------------------------
-- v2.9.5-B Pure Client-Side Combat Hit-Feel State, Directional Camera Punch (B4) & Live Preview
HS_HITFEEL = {
    punch_t      = 99.0,
    punch_dur    = 0.135,
    punch_dx     = 0.0,
    punch_dz     = 0.0,
    punch_amp    = 0.0,
    preview_idx  = 0,
    recent_hits  = {},
    last_sweep_t = 0.0,
}

function HS_HITFEEL.NowSec()
    local fnReal = rawget(GLOBAL, "GetTimeRealSeconds")
    if type(fnReal) == "function" then
        local v = fnReal()
        if type(v) == "number" then return v end
    end
    local fnClk = _os_clock
    return (type(fnClk) == "function") and (fnClk() or 0.0) or 0.0
end

function HS_HITFEEL.IsActive()
    if current_visual_preset == 0 then return false end
    local tn = GetActiveVisTune()
    return ClampTuneValue("hitfeel_enabled", tn.hitfeel_enabled) > 0.5
end

function HS_HITFEEL.DedupAllow(key, cooldown_sec)
    if key == nil then return true end
    local now = HS_HITFEEL.NowSec()
    local prev = HS_HITFEEL.recent_hits[key]
    if prev ~= nil and (now - prev) >= 0.0 and (now - prev) < (cooldown_sec or 0.12) then
        return false
    end
    HS_HITFEEL.recent_hits[key] = now
    if (now - HS_HITFEEL.last_sweep_t) > 1.5 then
        HS_HITFEEL.last_sweep_t = now
        local cnt = 0
        for _ in pairs(HS_HITFEEL.recent_hits) do cnt = cnt + 1 end
        if cnt > 64 then
            for k, ts in pairs(HS_HITFEEL.recent_hits) do
                if (now - ts) > 0.8 or (now - ts) < 0.0 then
                    HS_HITFEEL.recent_hits[k] = nil
                end
            end
        end
    end
    return true
end

function HS_HITFEEL.ClassifyStyle(player, work_hint, is_heavy_hit)
    if work_hint == "CHOP" then return 5 end
    if work_hint == "MINE" then return 6 end
    local inv = player and player.replica and player.replica.inventory or nil
    local hand = nil
    if inv and type(inv.GetEquippedItem) == "function" then
        local slots = rawget(GLOBAL, "EQUIPSLOTS")
        local hand_slot = (type(slots) == "table" and slots.HANDS) or "hands"
        local ok, item = pcall(inv.GetEquippedItem, inv, hand_slot)
        if ok then hand = item end
    end
    local p = (hand and type(hand.prefab) == "string") and hand.prefab:lower() or ""
    if p ~= "" then
        if p:find("nightsword") or p:find("voidcloth") or p:find("shadow") or p:find("nightmare") or p:find("ruins_bat") or p:find("dread") or p:find("dark") then
            return 2
        elseif p:find("lunar") or p:find("glasscutter") or p:find("moonglass") or p:find("brightshade") or p:find("ice") or p:find("frost") then
            return 3
        elseif p:find("fire") or p:find("torch") or p:find("lighter") or p:find("ember") or p:find("magma") or p:find("flame") or p:find("willow") then
            return 4
        elseif p:find("hammer") or p:find("trident") or p:find("morningstar") or p:find("whip") or p:find("club") or p:find("mace") or p:find("greatsword") or p:find("hambat") then
            return 1
        end
    end
    if work_hint == "electric" then return 3 end
    if work_hint == "fire" then return 4 end
    if work_hint == "dark" or work_hint == "shadow" then return 2 end
    return is_heavy_hit and 1 or 0
end

-- Screen shake intentionally removed (0.00px camera offset): replaced by B4 C++ Attacker Follow-Through Lunge
-- + Localized Hit-Point Ground Glow + Native DST VFXEffect ground-physics debris & sparks!
function HS_HITFEEL.AddCameraPunch()
    HS_HITFEEL.punch_amp = 0.0
    HS_HITFEEL.punch_t   = 99.0
end

function HS_HITFEEL.StepCameraPunch()
    return 0.0, 0.0
end

function HS_HITFEEL.EmitImpact(tx, ty, tz, px, py, pz, intensity, style, is_self_hit, is_work, dedup_key)
    if not HS_HITFEEL.IsActive() then return false end
    if not HS_HITFEEL.DedupAllow(dedup_key, is_work and 0.11 or 0.12) then return false end
    local dx, dz = 1.0, 0.0
    if type(px) == "number" and type(pz) == "number" then
        local vx, vz = (tx - px), (tz - pz)
        local dlen = math.sqrt(vx * vx + vz * vz)
        if dlen > 1e-4 then
            dx, dz = vx / dlen, vz / dlen
        else
            local player = rawget(GLOBAL, "ThePlayer")
            local tf = player and player.Transform or nil
            if tf and type(tf.GetRotation) == "function" then
                local ok, rot = pcall(tf.GetRotation, tf)
                if ok and type(rot) == "number" then
                    local rad = rot * (math.pi / 180.0)
                    dx, dz = math.cos(rad), -math.sin(rad)
                end
            end
        end
    end
    local inten = math.max(0.25, math.min(1.60, type(intensity) == "number" and intensity or 1.0))
    local sty = (type(style) == "number") and math.floor(style + 0.5) or 0
    local fnTrig = rawget(GLOBAL, "HyperSmooth_TriggerImpact")
    if type(fnTrig) == "function" then
        pcall(fnTrig, tx, ty or 0.0, tz, dx, dz, inten, sty, false, true)
        if not is_self_hit and type(px) == "number" and type(pz) == "number" then
            pcall(fnTrig, px, py or 0.0, pz, dx, dz, inten * 0.85, sty, true, false)
        end
    end
    if type(HS_VFX) == "table" and type(HS_VFX.OnImpact) == "function" then
        pcall(HS_VFX.OnImpact, tx, ty or 0.0, tz, px, py or 0.0, pz, inten, sty, is_work == true)
    end
    return true
end

function HS_HITFEEL.PreviewImpact()
    if current_visual_preset == 0 or ClampTuneValue("hitfeel_enabled", GetActiveVisTune().hitfeel_enabled) <= 0.5 then
        ApplyTuneValue("hitfeel_enabled", 1)
    else
        local fnCombat = rawget(GLOBAL, "HyperSmooth_SetCombatConfig")
        if type(fnCombat) == "function" then
            local tn = GetActiveVisTune()
            pcall(fnCombat, true,
                ClampTuneValue("hitfeel_hitstop", tn.hitfeel_hitstop),
                ClampTuneValue("hitfeel_recoil", tn.hitfeel_recoil),
                ClampTuneValue("hitfeel_flash", tn.hitfeel_flash),
                ClampTuneValue("hitfeel_vfx", tn.hitfeel_vfx),
                ClampTuneValue("hitfeel_campunch", tn.hitfeel_campunch))
        end
    end
    local styles = { 0, 2, 3, 4, 1 }
    HS_HITFEEL.preview_idx = (HS_HITFEEL.preview_idx % #styles) + 1
    local style = styles[HS_HITFEEL.preview_idx]
    local px, py, pz = 0.0, 0.0, 0.0
    local dirX, dirZ = 1.0, 0.0
    local player = rawget(GLOBAL, "ThePlayer")
    if player ~= nil and player.Transform ~= nil then
        if type(player.Transform.GetWorldPosition) == "function" then
            local ok, x, y, z = pcall(player.Transform.GetWorldPosition, player.Transform)
            if ok and type(x) == "number" and type(z) == "number" then
                px, py, pz = x, (type(y) == "number" and y or 0.0), z
            end
        end
        if type(player.Transform.GetRotation) == "function" then
            local ok, rot = pcall(player.Transform.GetRotation, player.Transform)
            if ok and type(rot) == "number" then
                local rad = rot * (math.pi / 180.0)
                dirX, dirZ = math.cos(rad), -math.sin(rad)
            end
        end
    end
    local tx = px + dirX * 1.8
    local tz = pz + dirZ * 1.8
    return HS_HITFEEL.EmitImpact(tx, py, tz, px, py, pz, (style == 1) and 1.25 or 1.05, style, false, false, nil)
end

do
    local REF_FPS = 60.0
    local REF_DT = 1.0 / REF_FPS

    local function EffectiveGain(gain, dt)
        if gain == nil or gain <= 0 or dt <= 0 then
            return gain
        end
        local alpha60 = gain * REF_DT
        if alpha60 >= 0.995 then
            return gain
        end
        local alpha_dt = 1.0 - math.pow(1.0 - alpha60, dt * REF_FPS)
        return alpha_dt / dt
    end

    -- Exact analytical 2nd-order critically-damped springs (C1 velvety inertia, 0 overshoot, 100% Hz-invariant!)
    local function StepCriticalSpring(x, v, target, half_life, dt)
        if dt <= 0.0 then
            return x, v
        end
        local hl = (half_life > 0.004) and half_life or 0.004
        local y = 1.38629436111989 / hl
        local ex = x - target
        local j1 = v + ex * y
        local eydt = math.exp(-y * dt)
        local nx = target + eydt * (ex + j1 * dt)
        local nv = eydt * (v - j1 * y * dt)
        if math.abs(nx - target) < 1e-4 and math.abs(nv) < 1e-3 then
            return target, 0.0
        end
        return nx, nv
    end

    local function NormalizeAngle360(a)
        a = a % 360.0
        if a < 0.0 then a = a + 360.0 end
        return a
    end

    local function ShortestAngleDiff(from_deg, to_deg)
        local d = (to_deg - from_deg) % 360.0
        if d > 180.0 then d = d - 360.0 end
        return d
    end

    local function StepCriticalAngleSpring(cur_deg, vel_deg, target_deg, half_life, dt)
        local rel_x = -ShortestAngleDiff(cur_deg, target_deg)
        local nx, nv = StepCriticalSpring(rel_x, vel_deg, 0.0, half_life, dt)
        return NormalizeAngle360(target_deg + nx), nv
    end

    local function HookFollowCamera(self)
        if type(self) ~= "table" or self._hs_cam240_hooked then
            return
        end
        local old_Update = self.Update
        if not old_Update then
            return
        end
        self._hs_cam240_hooked = true

        local ct_target = nil
        local ct_need_reset = true
        local ct_clock = 0.0
        local ct_frame_idx = 0
        local ct_last_move_frame = 0
        local ct_last_t = 0.0
        local ct_snap_t = 0.0
        local ct_period = 1.0 / 30.0
        local ct_fast_streak = 0
        local ct_discrete_streak = 0
        local ct_continuous_bypass = false
        local ct_prev_x, ct_prev_y, ct_prev_z = 0.0, 0.0, 0.0
        local ct_raw_x, ct_raw_y, ct_raw_z = 0.0, 0.0, 0.0

        -- 2nd-order camera gimbal spring state (Pan 3D + Heading angular + Zoom distance)
        local sp_pos_init = false
        local sp_cx, sp_cy, sp_cz = 0.0, 0.0, 0.0
        local sp_out_x, sp_out_y, sp_out_z = 0.0, 0.0, 0.0
        local sp_vx, sp_vy, sp_vz = 0.0, 0.0, 0.0
        local sp_prev_tx, sp_prev_tz = nil, nil
        local sp_head_init = false
        local sp_head, sp_head_v = 0.0, 0.0
        local sp_dist_init = false
        local sp_dist, sp_dist_v = 0.0, 0.0
        local sp_force_snap = false
        local sp_snap_grace_until = 0.0
        local last_tgt_x, last_tgt_z = nil, nil
        local last_tgt_move_t = 0.0

        local function ResetCameraSprings()
            sp_pos_init = false
            sp_out_x, sp_out_y, sp_out_z = 0.0, 0.0, 0.0
            sp_vx, sp_vy, sp_vz = 0.0, 0.0, 0.0
            sp_prev_tx, sp_prev_tz = nil, nil
            sp_head_init = false
            sp_head_v = 0.0
            sp_dist_init = false
            sp_dist_v = 0.0
        end

        local old_Snap = self.Snap
        if type(old_Snap) == "function" then
            self.Snap = function(cam, ...)
                ct_target = nil
                ct_need_reset = true
                ct_last_move_frame = 0
                ct_fast_streak = 0
                ct_discrete_streak = 0
                ct_continuous_bypass = false
                ResetCameraSprings()
                sp_force_snap = true
                sp_snap_grace_until = ct_clock + 0.15
                local fnSetMove = rawget(GLOBAL, "HyperSmooth_SetPlayerMoveState")
                if type(fnSetMove) == "function" then
                    fnSetMove(false, false, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, true)
                end
                if HS_HITFEEL ~= nil then
                    HS_HITFEEL.punch_t = 99.0
                end
                return old_Snap(cam, ...)
            end
        end

        local MOVE_UP    = rawget(GLOBAL, "CONTROL_MOVE_UP")
        local MOVE_DOWN  = rawget(GLOBAL, "CONTROL_MOVE_DOWN")
        local MOVE_LEFT  = rawget(GLOBAL, "CONTROL_MOVE_LEFT")
        local MOVE_RIGHT = rawget(GLOBAL, "CONTROL_MOVE_RIGHT")

        self.Update = function(cam, dt, dontupdatepos)
            if dt == nil or dt <= 0 or dt > 0.25 or cam.paused then
                ct_target = nil
                ct_need_reset = true
                ct_last_move_frame = 0
                ct_fast_streak = 0
                ct_discrete_streak = 0
                ct_continuous_bypass = false
                ResetCameraSprings()
                return old_Update(cam, dt, dontupdatepos)
            end

            ct_clock = ct_clock + dt
            ct_frame_idx = ct_frame_idx + 1
            local dx, dy, dz = 0.0, 0.0, 0.0
            local native_did_snap = false
            local lua_c0_snapped = false
            local fnCamSmooth = rawget(GLOBAL, "HyperSmooth_SmoothCameraTarget")
            local fnSetMove   = rawget(GLOBAL, "HyperSmooth_SetPlayerMoveState")
            local has_native_cam_smooth = (type(fnCamSmooth) == "function")
            local has_native_move_state = (type(fnSetMove) == "function")
            local player = rawget(GLOBAL, "ThePlayer")
            local focal = rawget(GLOBAL, "TheFocalPoint")
            local target_is_player = false
            if player ~= nil and cam.target ~= nil then
                if cam.target == player then
                    target_is_player = true
                elseif focal ~= nil and cam.target == focal
                    and cam.target.entity ~= nil
                    and type(cam.target.entity.GetParent) == "function"
                    and cam.target.entity:GetParent() == player then
                    target_is_player = true
                end
            end
            local cam240_active = current_skeletal_tween
                and not dontupdatepos
                and not cam.cutscene
                and target_is_player
                and player.Transform ~= nil
                and cam.target.Transform ~= nil
                and (has_native_cam_smooth or (player.components ~= nil and player.components.locomotor == nil))

            if cam240_active then
                -- Always track ThePlayer's exact Transform position so Camera, Sprite, Shadow & Light share 0.00px lockstep
                -- even when TheFocalPoint applies a temporary camera focal offset!
                local rx, ry, rz = player.Transform:GetWorldPosition()
                if rx == nil then
                    ct_target = nil
                    ct_need_reset = true
                    cam240_active = false
                elseif has_native_cam_smooth then
                    local need_reset = ct_need_reset or ct_target ~= player or (ct_clock - ct_last_t) > 0.16
                    if has_native_move_state then
                        if MOVE_UP == nil then
                            MOVE_UP    = rawget(GLOBAL, "CONTROL_MOVE_UP")
                            MOVE_DOWN  = rawget(GLOBAL, "CONTROL_MOVE_DOWN")
                            MOVE_LEFT  = rawget(GLOBAL, "CONTROL_MOVE_LEFT")
                            MOVE_RIGHT = rawget(GLOBAL, "CONTROL_MOVE_RIGHT")
                        end
                        local w_inst = rawget(GLOBAL, "TheWorld")
                        local is_master = (w_inst ~= nil and w_inst.ismastersim == true)
                        local lag_comp_off = (not is_master) and (player.components == nil or player.components.locomotor == nil)
                        local is_moving_input = false
                        local want_dx, want_dz = 0.0, 0.0
                        local pc = player.components and player.components.playercontroller or nil
                        if pc ~= nil and not (GLOBAL.IsPaused and GLOBAL.IsPaused()) and pc.handler ~= nil then
                            local is_en, is_hud = true, false
                            if type(pc.IsEnabled) == "function" then
                                is_en, is_hud = pc:IsEnabled()
                            end
                            local busy = (type(pc.IsBusy) == "function") and pc:IsBusy() or false
                            local hopping = (type(pc.IsLocalOrRemoteHopping) == "function") and pc:IsLocalOrRemoteHopping() or false
                            local bcu = player.components and player.components.boatcannonuser or nil
                            local boat_locked = (bcu ~= nil and bcu.GetCannon and bcu:GetCannon() ~= nil)
                                or (player.HasTag and (player:HasTag("steeringboat") or player:HasTag("rotatingboat")))
                            local atk_locked = (player.sg ~= nil and type(player.sg.HasStateTag) == "function"
                                and (player.sg:HasStateTag("attack") or player.sg:HasStateTag("busy")))
                            if (is_en or is_hud) and not busy and not hopping and not boat_locked and not atk_locked then
                                local vR = (MOVE_RIGHT and TheInput and TheInput.GetAnalogControlValue and TheInput:GetAnalogControlValue(MOVE_RIGHT)) or 0
                                local vL = (MOVE_LEFT  and TheInput and TheInput.GetAnalogControlValue and TheInput:GetAnalogControlValue(MOVE_LEFT))  or 0
                                local vU = (MOVE_UP    and TheInput and TheInput.GetAnalogControlValue and TheInput:GetAnalogControlValue(MOVE_UP))    or 0
                                local vD = (MOVE_DOWN  and TheInput and TheInput.GetAnalogControlValue and TheInput:GetAnalogControlValue(MOVE_DOWN))  or 0
                                local xdir = vR - vL
                                local ydir = vU - vD
                                local dz_rad = (GLOBAL.TUNING and GLOBAL.TUNING.CONTROLLER_DEADZONE_RADIUS) or 0.3
                                if math.abs(xdir) >= dz_rad or math.abs(ydir) >= dz_rad then
                                    if type(cam.GetRightVec) == "function" and type(cam.GetDownVec) == "function" then
                                        local rv = cam:GetRightVec()
                                        local dv = cam:GetDownVec()
                                        if rv ~= nil and dv ~= nil then
                                            local wx = rv.x * xdir - dv.x * ydir
                                            local wz = rv.z * xdir - dv.z * ydir
                                            local wl = math.sqrt(wx * wx + wz * wz)
                                            if wl > 1e-4 then
                                                want_dx = wx / wl
                                                want_dz = wz / wl
                                                is_moving_input = true
                                            end
                                        end
                                    end
                                end
                            end
                        end
                        if not is_moving_input and lag_comp_off then
                            local sg_mov = (player.sg ~= nil and type(player.sg.HasStateTag) == "function"
                                and player.sg:HasStateTag("moving"))
                            local tag_mov = (type(player.HasTag) == "function" and player:HasTag("moving"))
                            if sg_mov or tag_mov then
                                is_moving_input = true
                            end
                        end
                        local walk_damp = (type(HS_CFG.WALK_DAMPING) == "number") and HS_CFG.WALK_DAMPING or 1.0
                        local pred_lead = (walk_damp > 0.01 and current_low_latency) and (HS_CFG.PRED_LEAD_SCALE or 1.0) or 0.0
                        if need_reset then
                            fnSetMove(lag_comp_off, false, 0.0, 0.0, rx, ry, rz, walk_damp, pred_lead, true)
                        end
                        fnSetMove(lag_comp_off, is_moving_input, want_dx, want_dz, rx, ry, rz, walk_damp, pred_lead, false)
                    end
                    -- Unified Main-Thread C++ Explicit Player Motion + 0.00px Lockstep (Camera == Sprite == Shadow == Light!)
                    if need_reset then
                        fnCamSmooth(rx, ry, rz, 1)
                        fnCamSmooth(rx, ry, rz, 0)
                        ct_target = player
                        ct_need_reset = false
                        ct_last_t = ct_clock
                    else
                        local sx, sy, sz, _, did_snap = fnCamSmooth(rx, ry, rz, 0)
                        native_did_snap = (did_snap == true)
                        if sx ~= nil and sy ~= nil and sz ~= nil then
                            dx = sx - rx
                            dy = sy - ry
                            dz = sz - rz
                        end
                        ct_last_t = ct_clock
                    end
                elseif ct_target ~= player or (ct_clock - ct_last_t) > 0.16 then
                    ct_target = player
                    ct_need_reset = false
                    ct_prev_x, ct_prev_y, ct_prev_z = rx, ry, rz
                    ct_raw_x, ct_raw_y, ct_raw_z = rx, ry, rz
                    ct_snap_t = ct_clock
                    ct_last_t = ct_clock
                    ct_last_move_frame = 0
                    ct_period = 1.0 / 30.0
                    ct_fast_streak = 0
                    ct_discrete_streak = 0
                    ct_continuous_bypass = false
                else
                    local mx = rx - ct_raw_x
                    local my = ry - ct_raw_y
                    local mz = rz - ct_raw_z
                    local move_sq = mx * mx + my * my + mz * mz
                    if move_sq > 9.0 then
                        lua_c0_snapped = true
                        ct_prev_x, ct_prev_y, ct_prev_z = rx, ry, rz
                        ct_raw_x, ct_raw_y, ct_raw_z = rx, ry, rz
                        ct_snap_t = ct_clock
                        ct_last_move_frame = ct_frame_idx
                        ct_fast_streak = 0
                        ct_discrete_streak = 0
                    elseif move_sq > 1e-6 then
                        local gap = ct_clock - ct_snap_t
                        local prev_a = (ct_period > 1e-4) and math.min(1.0, math.max(0.0, gap / ct_period)) or 1.0
                        local disp_x = ct_prev_x + (ct_raw_x - ct_prev_x) * prev_a
                        local disp_y = ct_prev_y + (ct_raw_y - ct_prev_y) * prev_a
                        local disp_z = ct_prev_z + (ct_raw_z - ct_prev_z) * prev_a
                        local d_frames = (ct_last_move_frame > 0) and (ct_frame_idx - ct_last_move_frame) or 999
                        ct_last_move_frame = ct_frame_idx
                        if d_frames == 1 then
                            ct_fast_streak = math.min(16, ct_fast_streak + 1)
                            ct_discrete_streak = 0
                            if ct_fast_streak >= 5 then
                                ct_continuous_bypass = true
                            end
                        else
                            ct_fast_streak = 0
                            if ct_continuous_bypass then
                                if gap >= 0.011 and gap <= 0.16 then
                                    ct_discrete_streak = ct_discrete_streak + 1
                                end
                                if ct_discrete_streak >= 3 then
                                    ct_continuous_bypass = false
                                    ct_discrete_streak = 0
                                end
                            elseif gap >= 0.014 and gap <= 0.12 then
                                local clamped_gap = math.min(0.095, math.max(0.015, gap))
                                ct_period = ct_period * 0.70 + clamped_gap * 0.30
                            end
                        end
                        ct_prev_x, ct_prev_y, ct_prev_z = disp_x, disp_y, disp_z
                        ct_raw_x, ct_raw_y, ct_raw_z = rx, ry, rz
                        ct_snap_t = ct_clock
                    end

                    if not ct_continuous_bypass then
                        local elapsed = ct_clock - ct_snap_t
                        local alpha = (ct_period > 1e-4) and math.min(1.0, math.max(0.0, elapsed / ct_period)) or 1.0
                        local sx = ct_prev_x + (ct_raw_x - ct_prev_x) * alpha
                        local sy = ct_prev_y + (ct_raw_y - ct_prev_y) * alpha
                        local sz = ct_prev_z + (ct_raw_z - ct_prev_z) * alpha
                        dx = sx - rx
                        dy = sy - ry
                        dz = sz - rz
                    end
                    ct_last_t = ct_clock
                end
            else
                ct_target = nil
                ct_need_reset = true
                ct_last_move_frame = 0
                ct_fast_streak = 0
                ct_discrete_streak = 0
                ct_continuous_bypass = false
            end

            local orig_pan = cam.pangain
            local orig_heading = cam.headinggain
            local orig_dist = cam.distancegain
            local orig_cdist = cam.continuousdistancegain
            local eff_pan = orig_pan

            local cam_damp = (HS_CFG.SMOOTH_CAMERA and type(HS_CFG.CAMERA_DAMPING) == "number") and HS_CFG.CAMERA_DAMPING or 0.0
            local use_gimbal = (cam_damp > 0.01) and (not cam.cutscene) and (not dontupdatepos) and (cam.currentpos ~= nil)
            local pre_cx, pre_cy, pre_cz = 0.0, 0.0, 0.0
            local pre_head = cam.heading
            local pre_dist = cam.distance
            local had_shake = (cam.shake ~= nil)
            if use_gimbal then
                pre_cx, pre_cy, pre_cz = cam.currentpos.x, cam.currentpos.y, cam.currentpos.z
            end

            if HS_CFG.SMOOTH_CAMERA then
                eff_pan = EffectiveGain(orig_pan, dt)
                cam.pangain = eff_pan
                cam.headinggain = EffectiveGain(orig_heading, dt)
                cam.distancegain = EffectiveGain(orig_dist, dt)
                cam.continuousdistancegain = EffectiveGain(orig_cdist, dt)
            end

            -- Suppress redundant intermediate Apply() during old_Update when we immediately apply our damped state
            local orig_Apply = cam.Apply
            local defer_apply = (type(orig_Apply) == "function") and (use_gimbal or (cam240_active and (dx ~= 0.0 or dy ~= 0.0 or dz ~= 0.0)))
            if defer_apply then
                cam.Apply = function() end
            end

            local ok_upd, upd_err = pcall(old_Update, cam, dt, dontupdatepos)

            if defer_apply then
                cam.Apply = orig_Apply
            end
            if HS_CFG.SMOOTH_CAMERA then
                cam.pangain = orig_pan
                cam.headinggain = orig_heading
                cam.distancegain = orig_dist
                cam.continuousdistancegain = orig_cdist
            end
            if not ok_upd then
                GLOBAL.error(upd_err)
            end

            local tgt_step_sq = 0.0
            if cam.targetpos ~= nil and last_tgt_x ~= nil then
                local tdx = cam.targetpos.x - last_tgt_x
                local tdz = cam.targetpos.z - last_tgt_z
                tgt_step_sq = tdx * tdx + tdz * tdz
            end
            local lag_x, lag_z = nil, nil
            if cam.targetpos ~= nil then
                if use_gimbal then
                    lag_x, lag_z = sp_cx, sp_cz
                elseif cam.currentpos ~= nil then
                    lag_x, lag_z = cam.currentpos.x, cam.currentpos.z
                end
            end
            local cur_lag_sq = 0.0
            if lag_x ~= nil then
                local ldx = cam.targetpos.x - lag_x
                local ldz = cam.targetpos.z - lag_z
                cur_lag_sq = ldx * ldx + ldz * ldz
            end
            local teleport_snap = sp_force_snap
                or (ct_clock <= sp_snap_grace_until and tgt_step_sq > 1.0)
                or native_did_snap or lua_c0_snapped
                or tgt_step_sq > 9.0
                or (last_tgt_move_t > 0 and (ct_clock - last_tgt_move_t) >= 0.095 and tgt_step_sq > 1.8225)
                or cur_lag_sq > 144.0
            if teleport_snap then
                dx, dy, dz = 0.0, 0.0, 0.0
                ct_need_reset = true
                if has_native_cam_smooth then pcall(fnCamSmooth, rx, ry, rz, 1) end
                if has_native_move_state then
                    pcall(fnSetMove, false, false, 0.0, 0.0, rx, ry, rz, 1.0, 0.0, true)
                end
            end
            if cam.targetpos ~= nil then
                if tgt_step_sq > 1e-6 then last_tgt_move_t = ct_clock end
                last_tgt_x, last_tgt_z = cam.targetpos.x, cam.targetpos.z
            end

            if teleport_snap and cam.targetpos ~= nil then
                sp_cx, sp_cy, sp_cz = cam.targetpos.x, cam.targetpos.y, cam.targetpos.z
                sp_vx, sp_vy, sp_vz = 0.0, 0.0, 0.0
                sp_pos_init = true
                if cam.currentpos ~= nil then
                    cam.currentpos.x = cam.targetpos.x
                    cam.currentpos.y = cam.targetpos.y
                    cam.currentpos.z = cam.targetpos.z
                end
            end

            if use_gimbal and cam.targetpos ~= nil then
                -- Recover exact vanilla camera shake offset computed inside old_Update
                -- (Never run during teleport_snap, where cam.currentpos was already snapped to targetpos!)
                local shk_x, shk_y, shk_z = 0.0, 0.0, 0.0
                if (not teleport_snap) and (had_shake or cam.shake ~= nil) then
                    local alpha_old = (type(eff_pan) == "number" and eff_pan > 0) and math.min(1.0, dt * eff_pan) or 0.0
                    local exp_cx = pre_cx + (cam.targetpos.x - pre_cx) * alpha_old
                    local exp_cy = pre_cy + (cam.targetpos.y - pre_cy) * alpha_old
                    local exp_cz = pre_cz + (cam.targetpos.z - pre_cz) * alpha_old
                    shk_x = cam.currentpos.x - exp_cx
                    shk_y = cam.currentpos.y - exp_cy
                    shk_z = cam.currentpos.z - exp_cz
                end

                if cam240_active and (dx ~= 0.0 or dy ~= 0.0 or dz ~= 0.0) then
                    cam.targetpos.x = cam.targetpos.x + dx
                    cam.targetpos.y = cam.targetpos.y + dy
                    cam.targetpos.z = cam.targetpos.z + dz
                    latency_stats.cam240_frames = latency_stats.cam240_frames + 1
                end

                -- 1) 2nd-order critically-damped Pan Gimbal Spring (silky start/stop inertia, 0 overshoot!)
                -- Snap immediately on explicit Snap(), single-frame target teleport (>4 wu/frame),
                -- external currentpos jump (>4 wu), or extreme leash (>12 wu), while never false-snapping
                -- on fast cane/road/beefalo sprinting!
                local ext_jump_sq = (pre_cx - sp_out_x) * (pre_cx - sp_out_x) + (pre_cz - sp_out_z) * (pre_cz - sp_out_z)
                local tgt_lag_sq = (cam.targetpos.x - sp_cx) * (cam.targetpos.x - sp_cx) + (cam.targetpos.z - sp_cz) * (cam.targetpos.z - sp_cz)
                local snap_gimbal = teleport_snap or (sp_pos_init and (ext_jump_sq > 16.0 or tgt_lag_sq > 144.0))
                if not sp_pos_init or snap_gimbal then
                    sp_cx, sp_cy, sp_cz = cam.targetpos.x, cam.targetpos.y, cam.targetpos.z
                    sp_vx, sp_vy, sp_vz = 0.0, 0.0, 0.0
                    sp_pos_init = true
                end
                sp_force_snap = false
                sp_prev_tx, sp_prev_tz = cam.targetpos.x, cam.targetpos.z
                local g_pan = (type(orig_pan) == "number" and orig_pan > 0.1) and orig_pan or 4.0
                local hl_pan = math.max(0.035, math.min(0.45, (0.75 / g_pan) * cam_damp))
                if not snap_gimbal then
                    sp_cx, sp_vx = StepCriticalSpring(sp_cx, sp_vx, cam.targetpos.x, hl_pan, dt)
                    sp_cy, sp_vy = StepCriticalSpring(sp_cy, sp_vy, cam.targetpos.y, hl_pan, dt)
                    sp_cz, sp_vz = StepCriticalSpring(sp_cz, sp_vz, cam.targetpos.z, hl_pan, dt)
                end
                cam.currentpos.x = sp_cx + shk_x
                cam.currentpos.y = sp_cy + shk_y
                cam.currentpos.z = sp_cz + shk_z
                sp_out_x, sp_out_y, sp_out_z = cam.currentpos.x, cam.currentpos.y, cam.currentpos.z

                -- 2) 2nd-order critically-damped Q/E Heading Angular Spring (shortest-arc wraparound-safe!)
                if cam.headingdelta == nil and cam.lastheadingdelta == nil
                    and type(cam.heading) == "number" and type(cam.headingtarget) == "number" then
                    if not sp_head_init or (type(pre_head) == "number" and math.abs(ShortestAngleDiff(sp_head, pre_head)) > 15.0) then
                        sp_head = (type(pre_head) == "number") and pre_head or cam.heading
                        sp_head_v = 0.0
                        sp_head_init = true
                    end
                    local g_head = (type(orig_heading) == "number" and orig_heading > 0.5) and orig_heading or 20.0
                    local hl_head = math.max(0.018, math.min(0.14, (0.90 / g_head) * cam_damp))
                    sp_head, sp_head_v = StepCriticalAngleSpring(sp_head, sp_head_v, cam.headingtarget, hl_head, dt)
                    cam.heading = sp_head
                else
                    sp_head = (type(cam.heading) == "number") and cam.heading or sp_head
                    sp_head_v = 0.0
                    sp_head_init = (type(cam.heading) == "number")
                end

                -- 3) 2nd-order critically-damped Scroll Zoom Spring (velvety scroll wheel weight!)
                if type(cam.distance) == "number" and type(cam.distancetarget) == "number" then
                    if not sp_dist_init or (type(pre_dist) == "number" and math.abs(sp_dist - pre_dist) > 2.5) then
                        sp_dist = (type(pre_dist) == "number") and pre_dist or cam.distance
                        sp_dist_v = 0.0
                        sp_dist_init = true
                    end
                    local g_dist = (cam.lastzoomdelta and orig_cdist or orig_dist)
                    g_dist = (type(g_dist) == "number" and g_dist > 0.2) and g_dist or 1.0
                    local hl_dist = math.max(0.035, math.min(0.32, (0.52 / math.max(g_dist, 1.0)) * cam_damp))
                    sp_dist, sp_dist_v = StepCriticalSpring(sp_dist, sp_dist_v, cam.distancetarget, hl_dist, dt)
                    cam.distance = sp_dist
                end

                if defer_apply and type(cam.Apply) == "function" then
                    cam:Apply()
                end
            else
                ResetCameraSprings()
                sp_force_snap = false
                if cam.targetpos ~= nil then
                    sp_prev_tx, sp_prev_tz = cam.targetpos.x, cam.targetpos.z
                    if teleport_snap and cam.currentpos ~= nil then
                        cam.currentpos.x = cam.targetpos.x
                        cam.currentpos.y = cam.targetpos.y
                        cam.currentpos.z = cam.targetpos.z
                        if type(cam.Apply) == "function" then
                            cam:Apply()
                        end
                    end
                end
                if (not teleport_snap) and cam240_active and (dx ~= 0.0 or dy ~= 0.0 or dz ~= 0.0) and cam.currentpos ~= nil then
                    local alpha_p = (type(eff_pan) == "number" and eff_pan > 0) and math.min(1.0, dt * eff_pan) or 0.0
                    if alpha_p > 0.0 then
                        cam.currentpos.x = cam.currentpos.x + dx * alpha_p
                        cam.currentpos.y = cam.currentpos.y + dy * alpha_p
                        cam.currentpos.z = cam.currentpos.z + dz * alpha_p
                        if cam.targetpos ~= nil then
                            cam.targetpos.x = cam.targetpos.x + dx
                            cam.targetpos.y = cam.targetpos.y + dy
                            cam.targetpos.z = cam.targetpos.z + dz
                        end
                        latency_stats.cam240_frames = latency_stats.cam240_frames + 1
                    end
                end
                if defer_apply and (not teleport_snap) and type(cam.Apply) == "function" then
                    cam:Apply()
                end
            end

            if HS_HITFEEL ~= nil and HS_HITFEEL.punch_t < HS_HITFEEL.punch_dur and cam.currentpos ~= nil and type(cam.Apply) == "function" then
                local pox, poz = HS_HITFEEL.StepCameraPunch(dt)
                if pox ~= 0.0 or poz ~= 0.0 then
                    local spx, spy, spz = cam.currentpos.x, cam.currentpos.y, cam.currentpos.z
                    cam.currentpos.x = spx + pox
                    cam.currentpos.z = spz + poz
                    cam:Apply()
                    cam.currentpos.x = spx
                    cam.currentpos.y = spy
                    cam.currentpos.z = spz
                end
            end
        end
    end

    AddClassPostConstruct("cameras/followcamera", HookFollowCamera)
    local existing_cam = rawget(GLOBAL, "TheCamera")
    if existing_cam ~= nil then
        HookFollowCamera(existing_cam)
    end
    if type(AddSimPostInit) == "function" then
        AddSimPostInit(function()
            local c = rawget(GLOBAL, "TheCamera")
            if c ~= nil then
                HookFollowCamera(c)
            end
        end)
    end
end

--------------------------------------------------------------------------------
-- 6. High-Refresh-Rate (120~360Hz) Vanilla DST Bug Fixes:
--    a) TrueScrollList & ChatScrollList: replace hardcoded 0.25 Lerp (4x too fast @ 240Hz)
--       with exact 60Hz-calibrated exponential damping (silky smooth crafting/mods/chat scroll).
--    b) MapScreen: fix hardcoded 1/60 zoom step (4x too fast @ 240Hz).
--    c) DeployHelper: fix frame-counted delay=2 decay (eliminates placement ring flicker @ 240Hz).
--------------------------------------------------------------------------------
if HS_CFG.SMOOTH_UI_240HZ then
    local function WrapSmoothScrollList(self)
        local old_OnUpdate = self.OnUpdate
        if not old_OnUpdate then
            return
        end
        self.OnUpdate = function(list, dt)
            if dt and dt > 0 and dt < 0.05 and list.current_scroll_pos and list.target_scroll_pos then
                local diff = list.target_scroll_pos - list.current_scroll_pos
                if math.abs(diff) > 0.01 then
                    local alpha_dt = 1.0 - math.pow(0.75, dt * 60.0)
                    local scale = alpha_dt * 4.0 -- alpha_dt / 0.25
                    if scale < 0.98 then
                        local orig_target = list.target_scroll_pos
                        local fake_target = list.current_scroll_pos + diff * scale
                        if math.abs(fake_target - list.current_scroll_pos) > 0.011 then
                            list.target_scroll_pos = fake_target
                            old_OnUpdate(list, dt)
                            local delta = list.target_scroll_pos - fake_target
                            list.target_scroll_pos = orig_target + delta
                            return
                        end
                    end
                end
            end
            return old_OnUpdate(list, dt)
        end
    end

    AddClassPostConstruct("widgets/truescrolllist", WrapSmoothScrollList)
    AddClassPostConstruct("widgets/redux/chatscrolllist", WrapSmoothScrollList)

    -- TrueScrollArea (Cookbook / Scrapbook / Mod Settings / Skins / Lore panels):
    -- Vanilla hardcodes blend_weight = 0.7 (alpha = 0.30/frame -> 4x too abrupt @ 240Hz!).
    AddClassPostConstruct("widgets/truescrollarea", function(self)
        local old_OnUpdate = self.OnUpdate
        if not old_OnUpdate then
            return
        end
        self.OnUpdate = function(area, dt)
            if dt and dt > 0 and dt < 0.05 and area.current_scroll_pos and area.target_scroll_pos then
                local diff = area.target_scroll_pos - area.current_scroll_pos
                if math.abs(diff) > 0.01 then
                    local alpha_dt = 1.0 - math.pow(0.70, dt * 60.0)
                    local scale = alpha_dt / 0.30
                    if scale < 0.98 then
                        local orig_target = area.target_scroll_pos
                        local fake_target = area.current_scroll_pos + diff * scale
                        if math.abs(fake_target - area.current_scroll_pos) > 0.035 then
                            area.target_scroll_pos = fake_target
                            old_OnUpdate(area, dt)
                            local delta = area.target_scroll_pos - fake_target
                            area.target_scroll_pos = orig_target + delta
                            return
                        end
                    end
                end
            end
            return old_OnUpdate(area, dt)
        end
    end)

    -- FollowText (Speech Bubbles & Floating Character/Mob Labels):
    -- Vanilla queries raw 30Hz GetSymbolPosition / GetWorldPosition every frame,
    -- making speech bubbles judder at 30Hz above smoothly gliding 240Hz characters!
    AddClassPostConstruct("widgets/followtext", function(self)
        local old_OnUpdate = self.OnUpdate
        if not old_OnUpdate then
            return
        end
        local ft_target = nil
        local ft_clock = 0.0
        local ft_last_t = 0.0
        local ft_sample_t = 0.0
        local ft_snap_t = 0.0
        local ft_period = 1.0 / 30.0
        local ft_fast_streak = 0
        local ft_prev_x, ft_prev_y, ft_prev_z = 0.0, 0.0, 0.0
        local ft_raw_x, ft_raw_y, ft_raw_z = 0.0, 0.0, 0.0

        local old_SetTarget = self.SetTarget
        if type(old_SetTarget) == "function" then
            self.SetTarget = function(ft, target, ...)
                ft_target = nil
                return old_SetTarget(ft, target, ...)
            end
        end

        self.OnUpdate = function(ft, dt)
            if not current_skeletal_tween or not HasNativePlugin()
                or dt == nil or dt <= 0 or dt > 0.25
                or ft.target == nil or not ft.target:IsValid()
                or (ft.target.components ~= nil and ft.target.components.locomotor ~= nil) then
                ft_target = nil
                return old_OnUpdate(ft, dt)
            end

            if not ft.hashud and GLOBAL.TheFrontEnd ~= nil then
                ft.text:SetScale(GLOBAL.TheFrontEnd:GetHUDScale())
            end

            local rx, ry, rz
            if ft.target.AnimState ~= nil then
                rx, ry, rz = ft.target.AnimState:GetSymbolPosition(
                    ft.symbol or "", ft.offset.x, ft.offset.y, ft.offset.z)
            elseif ft.target.Transform ~= nil then
                rx, ry, rz = ft.target.Transform:GetWorldPosition()
            end
            if rx == nil then
                ft_target = nil
                return old_OnUpdate(ft, dt)
            end

            ft_clock = ft_clock + dt
            local sx, sy, sz = rx, ry, rz
            if ft_target ~= ft.target or (ft_clock - ft_last_t) > 0.16 then
                ft_target = ft.target
                ft_prev_x, ft_prev_y, ft_prev_z = rx, ry, rz
                ft_raw_x, ft_raw_y, ft_raw_z = rx, ry, rz
                ft_sample_t = ft_clock
                ft_snap_t = ft_clock
                ft_last_t = ft_clock
                ft_period = 1.0 / 30.0
                ft_fast_streak = 0
            else
                local mx = rx - ft_raw_x
                local my = ry - ft_raw_y
                local mz = rz - ft_raw_z
                local move_sq = mx * mx + my * my + mz * mz
                if move_sq > 25.0 then
                    ft_prev_x, ft_prev_y, ft_prev_z = rx, ry, rz
                    ft_raw_x, ft_raw_y, ft_raw_z = rx, ry, rz
                    ft_sample_t = ft_clock
                    ft_snap_t = ft_clock
                    ft_fast_streak = 0
                elseif move_sq > 1e-6 then
                    -- Separate true raw-sample interval (ft_sample_t) from back-anchored segment
                    -- start (ft_snap_t) so 115/120Hz continuous motion never doubles gap or lags!
                    local sample_gap = ft_clock - ft_sample_t
                    local seg_elapsed = ft_clock - ft_snap_t
                    local prev_a = (ft_fast_streak >= 2) and 1.0
                        or ((ft_period > 1e-4) and math.min(1.0, math.max(0.0, seg_elapsed / ft_period)) or 1.0)
                    local disp_x = ft_prev_x + (ft_raw_x - ft_prev_x) * prev_a
                    local disp_y = ft_prev_y + (ft_raw_y - ft_prev_y) * prev_a
                    local disp_z = ft_prev_z + (ft_raw_z - ft_prev_z) * prev_a
                    if sample_gap < 0.012 then
                        ft_fast_streak = math.min(8, ft_fast_streak + 1)
                    elseif sample_gap > 0.015 then
                        ft_fast_streak = 0
                        if sample_gap <= 0.12 then
                            local clamped_gap = math.min(0.095, math.max(0.015, sample_gap))
                            ft_period = ft_period * 0.70 + clamped_gap * 0.30
                        end
                    end
                    ft_prev_x, ft_prev_y, ft_prev_z = disp_x, disp_y, disp_z
                    ft_raw_x, ft_raw_y, ft_raw_z = rx, ry, rz
                    ft_sample_t = ft_clock
                    -- Anchor segment start one render frame back (clamped to 0.5*period) so the
                    -- arrival frame advances smoothly (alpha > 0) instead of repeating a frozen pose!
                    ft_snap_t = ft_clock - math.min(dt, ft_period * 0.50)
                end

                if ft_fast_streak < 2 then
                    local elapsed = ft_clock - ft_snap_t
                    local alpha = (ft_period > 1e-4) and math.min(1.0, math.max(0.0, elapsed / ft_period)) or 1.0
                    if alpha < 1.0 then
                        sx = ft_prev_x + (ft_raw_x - ft_prev_x) * alpha
                        sy = ft_prev_y + (ft_raw_y - ft_prev_y) * alpha
                        sz = ft_prev_z + (ft_raw_z - ft_prev_z) * alpha
                        latency_stats.followtext_240 = latency_stats.followtext_240 + 1
                    end
                end
                ft_last_t = ft_clock
            end

            local x, y = TheSim:GetScreenPos(sx, sy, sz)
            ft:SetPosition(x + ft.screen_offset.x, y + ft.screen_offset.y, 0)
        end
    end)

    AddClassPostConstruct("screens/mapscreen", function(self)
        local old_OnUpdate = self.OnUpdate
        if not old_OnUpdate then
            return
        end

        local in_onupdate = false
        local frame_skip = false
        local hs_ctrl_gen = 0
        local hs_moved_gen = 0
        local hs_clock = 0.0
        local last_eval_t = -1.0
        local last_mx, last_my = nil, nil
        local last_zoom = nil
        local last_moved_gen = -1
        local last_ctrl_gen = -1
        local last_wx, last_wy, last_wz = nil, nil, nil
        local last_aax, last_aay, last_aaz = nil, nil, nil
        local last_lmb, last_rmb = nil, nil
        local has_cached_actions = false

        local old_OnControl = self.OnControl
        if type(old_OnControl) == "function" then
            self.OnControl = function(scr, control, down, ...)
                hs_ctrl_gen = hs_ctrl_gen + 1
                frame_skip = false
                return old_OnControl(scr, control, down, ...)
            end
        end

        local old_OnMinimapMoved = self.OnMinimapMoved
        if type(old_OnMinimapMoved) == "function" then
            self.OnMinimapMoved = function(scr, ...)
                hs_moved_gen = hs_moved_gen + 1
                return old_OnMinimapMoved(scr, ...)
            end
        end

        local old_OnBecomeActive = self.OnBecomeActive
        if type(old_OnBecomeActive) == "function" then
            self.OnBecomeActive = function(scr, ...)
                last_eval_t = -1.0
                has_cached_actions = false
                hs_ctrl_gen = hs_ctrl_gen + 1
                return old_OnBecomeActive(scr, ...)
            end
        end

        local old_AutoAim = self.AutoAimToStaticDecorations
        if type(old_AutoAim) == "function" then
            self.AutoAimToStaticDecorations = function(scr, x, y, z, ...)
                local dd = scr.decorationdata
                local zoom = (scr.minimap and scr.minimap.GetZoom) and scr.minimap:GetZoom() or nil
                if in_onupdate and frame_skip
                    and (dd == nil or (not dd.dirty and not dd.alwaysdirty))
                    and zoom == last_zoom
                    and x == last_wx and y == last_wy and z == last_wz
                    and last_aax ~= nil then
                    return last_aax, last_aay, last_aaz
                end
                local aax, aay, aaz = old_AutoAim(scr, x, y, z, ...)
                last_wx, last_wy, last_wz = x, y, z
                last_aax, last_aay, last_aaz = aax, aay, aaz
                return aax, aay, aaz
            end
        end

        local old_UpdateMapActions = self.UpdateMapActions
        if type(old_UpdateMapActions) == "function" then
            self.UpdateMapActions = function(scr, aax, aay, aaz, ...)
                local dd = scr.decorationdata
                local zoom = (scr.minimap and scr.minimap.GetZoom) and scr.minimap:GetZoom() or nil
                if in_onupdate and frame_skip and has_cached_actions
                    and (dd == nil or (not dd.dirty and not dd.alwaysdirty))
                    and zoom == last_zoom
                    and aax == last_aax and aaz == last_aaz then
                    return last_lmb, last_rmb
                end
                local lmb, rmb = old_UpdateMapActions(scr, aax, aay, aaz, ...)
                last_lmb, last_rmb = lmb, rmb
                has_cached_actions = true
                last_eval_t = hs_clock
                last_zoom = zoom
                last_moved_gen = hs_moved_gen
                last_ctrl_gen = hs_ctrl_gen
                return lmb, rmb
            end
        end

        self.OnUpdate = function(scr, dt)
            local step_dt = (type(dt) == "number" and dt >= 0 and dt < 1.0) and dt or 0.0
            hs_clock = hs_clock + step_dt
            local GetTimeRealSeconds = rawget(GLOBAL, "GetTimeRealSeconds")
            if type(GetTimeRealSeconds) == "function" then
                local real_t = GetTimeRealSeconds()
                if type(real_t) == "number" and real_t > 0 then
                    hs_clock = real_t
                end
            end

            local sim = rawget(GLOBAL, "TheSim")
            local mx, my = nil, nil
            if sim and type(sim.GetPosition) == "function" then
                mx, my = sim:GetPosition()
            end
            local zoom = (scr.minimap and scr.minimap.GetZoom) and scr.minimap:GetZoom() or nil
            local dd = scr.decorationdata
            local stationary = (not scr.zoom_target_time or scr.zoom_target_time <= 0)
                and (dd == nil or (not dd.dirty and not dd.alwaysdirty))
                and mx == last_mx and my == last_my
                and zoom == last_zoom
                and hs_moved_gen == last_moved_gen
                and hs_ctrl_gen == last_ctrl_gen
                and has_cached_actions
                and last_eval_t >= 0.0
                and (hs_clock - last_eval_t) >= 0.0
                and (hs_clock - last_eval_t) < 0.0333
                and last_wx ~= nil

            in_onupdate = true
            frame_skip = stationary
            if stationary then
                latency_stats.map_skip = latency_stats.map_skip + 1
                rawset(GLOBAL, "HS_MAP_SKIP_COUNT", latency_stats.map_skip)
            else
                last_mx, last_my = mx, my
            end

            local orig_sens = scr.zoomsensitivity
            local ok, err
            if type(orig_sens) == "number" and type(dt) == "number" and dt > 0 and dt < 0.25 then
                local factor = dt * 60.0
                if factor > 2.0 then factor = 2.0 end
                scr.zoomsensitivity = orig_sens * factor
                ok, err = pcall(old_OnUpdate, scr, dt)
                scr.zoomsensitivity = orig_sens
            else
                ok, err = pcall(old_OnUpdate, scr, dt)
            end

            in_onupdate = false
            frame_skip = false
            if not ok then
                GLOBAL.error(err)
            end
        end
    end)

    AddComponentPostInit("placer", function(self)
        local old_UpdateAxisAlignedHelpers = self.UpdateAxisAlignedHelpers
        if type(old_UpdateAxisAlignedHelpers) == "function" then
            self.UpdateAxisAlignedHelpers = function(cmp, ...)
                cmp._hs_in_axis_helpers = true
                local ok, err = pcall(old_UpdateAxisAlignedHelpers, cmp, ...)
                cmp._hs_in_axis_helpers = false
                if not ok then
                    GLOBAL.error(err)
                end
            end
        end
        local old_TestCanBuild = self.TestCanBuild
        if type(old_TestCanBuild) ~= "function" then
            return
        end
        self.TestCanBuild = function(cmp, ...)
            if cmp._hs_in_axis_helpers then
                return old_TestCanBuild(cmp, ...)
            end
            local sim = rawget(GLOBAL, "TheSim")
            local tick = (sim and type(sim.GetTick) == "function") and sim:GetTick() or nil
            local inst = cmp.inst
            local tf = inst and inst.Transform or nil
            if tick ~= nil and tf and type(tf.GetWorldPosition) == "function" then
                local x, y, z = tf:GetWorldPosition()
                if type(x) == "number" and type(z) == "number" then
                    local rot = (type(tf.GetRotation) == "function") and tf:GetRotation() or 0
                    local qx = math.floor(x * 1000 + 0.5)
                    local qy = math.floor((type(y) == "number" and y or 0) * 1000 + 0.5)
                    local qz = math.floor(z * 1000 + 0.5)
                    local qrot = math.floor((type(rot) == "number" and rot or 0) * 100 + 0.5)
                    local inp = rawget(GLOBAL, "TheInput")
                    local hud_ent = (inp and type(inp.GetHUDEntityUnderMouse) == "function") and inp:GetHUDEntityUnderMouse() or nil
                    local world_ent = (inp and type(inp.GetWorldEntityUnderMouse) == "function") and inp:GetWorldEntityUnderMouse() or nil
                    local builder = cmp.builder
                    local inv_rep = builder and builder.inst and builder.inst.replica and builder.inst.replica.inventory or nil
                    local active_item = (inv_rep and type(inv_rep.GetActiveItem) == "function") and inv_rep:GetActiveItem() or nil
                    local mode_toggle = cmp.axisalignedplacementtoggle and true or false
                    if cmp._hs_tcb_tick == tick
                        and cmp._hs_tcb_qx == qx and cmp._hs_tcb_qy == qy and cmp._hs_tcb_qz == qz
                        and cmp._hs_tcb_qrot == qrot
                        and cmp._hs_tcb_hud == hud_ent and cmp._hs_tcb_went == world_ent
                        and cmp._hs_tcb_act == active_item and cmp._hs_tcb_tog == mode_toggle then
                        latency_stats.placer_skip = latency_stats.placer_skip + 1
                        rawset(GLOBAL, "HS_PLACER_SKIP_COUNT", latency_stats.placer_skip)
                        return cmp._hs_tcb_can, cmp._hs_tcb_blocked
                    end
                    local can_build, mouse_blocked = old_TestCanBuild(cmp, ...)
                    cmp._hs_tcb_tick = tick
                    cmp._hs_tcb_qx = qx
                    cmp._hs_tcb_qy = qy
                    cmp._hs_tcb_qz = qz
                    cmp._hs_tcb_qrot = qrot
                    cmp._hs_tcb_hud = hud_ent
                    cmp._hs_tcb_went = world_ent
                    cmp._hs_tcb_act = active_item
                    cmp._hs_tcb_tog = mode_toggle
                    cmp._hs_tcb_can = can_build
                    cmp._hs_tcb_blocked = mouse_blocked
                    return can_build, mouse_blocked
                end
            end
            return old_TestCanBuild(cmp, ...)
        end
    end)

    local _dbg_tbl = rawget(GLOBAL, "debug")
    local _dbg_getinfo = (type(_dbg_tbl) == "table" and type(_dbg_tbl.getinfo) == "function") and _dbg_tbl.getinfo or nil
    local function IsVanillaComponentFn(fn, file_pat)
        if fn == nil or _dbg_getinfo == nil then
            return true
        end
        local info = _dbg_getinfo(fn, "S")
        local src = info ~= nil and info.source or nil
        if type(src) ~= "string" then
            return true
        end
        return src:find(file_pat) ~= nil
    end

    local deployhelper_custom_mod_detected = false

    local function ProbeDeployHelperClass()
        local ok_dh, DeployHelper = pcall(GLOBAL.require, "components/deployhelper")
        if ok_dh and type(DeployHelper) == "table" and type(DeployHelper.OnWallUpdate) == "function" then
            if not IsVanillaComponentFn(DeployHelper.OnWallUpdate, "components[/\\]deployhelper%.lua") then
                deployhelper_custom_mod_detected = true
            end
        end
    end

    local function InstallDeployHelperDedup()
        local orig_fn = rawget(GLOBAL, "TriggerDeployHelpers")
        if type(orig_fn) ~= "function" or rawget(GLOBAL, "_HS_DEPLOY_WRAPPED") then
            return
        end
        rawset(GLOBAL, "_HS_DEPLOY_WRAPPED", true)
        local last_tick = -1
        local last_x, last_z, last_range = 0, 0, -1
        local last_recipe, last_placer, last_key, last_active_item = nil, nil, nil, nil
        local last_t = -1.0
        rawset(GLOBAL, "TriggerDeployHelpers", function(x, y, z, range, recipe, placerinst, ...)
            if deployhelper_custom_mod_detected then
                return orig_fn(x, y, z, range, recipe, placerinst, ...)
            end
            local sim = rawget(GLOBAL, "TheSim")
            local tick = (sim and type(sim.GetTick) == "function") and sim:GetTick() or nil
            if tick ~= nil and type(x) == "number" and type(z) == "number" then
                local GetTimeRealSeconds = rawget(GLOBAL, "GetTimeRealSeconds")
                local now = (type(GetTimeRealSeconds) == "function") and (GetTimeRealSeconds() or 0.0) or 0.0
                local dkey = (placerinst ~= nil) and placerinst.deployhelper_key or nil
                local player = rawget(GLOBAL, "ThePlayer")
                local inv_rep = player and player.replica and player.replica.inventory or nil
                local active_item = (inv_rep and type(inv_rep.GetActiveItem) == "function") and inv_rep:GetActiveItem() or nil
                if tick == last_tick
                    and range == last_range and recipe == last_recipe and placerinst == last_placer
                    and dkey == last_key and active_item == last_active_item
                    and ((x - last_x) * (x - last_x) + (z - last_z) * (z - last_z)) < 0.0625
                    and (now - last_t) >= 0.0 and (now - last_t) < 0.012 then
                    latency_stats.deploy_skip = latency_stats.deploy_skip + 1
                    rawset(GLOBAL, "HS_DEPLOY_SKIP_COUNT", latency_stats.deploy_skip)
                    return
                end
                last_tick = tick
                last_x, last_z, last_range = x, z, range
                last_recipe, last_placer, last_key, last_active_item = recipe, placerinst, dkey, active_item
                last_t = now
            end
            return orig_fn(x, y, z, range, recipe, placerinst, ...)
        end)
    end
    InstallDeployHelperDedup()
    AddSimPostInit(function()
        InstallDeployHelperDedup()
        ProbeDeployHelperClass()
    end)

    -- Geometric Placement (workshop-351325790) High-FPS Adaptive Optimizer:
    -- Keeps main placer cursor at true 240Hz 0ms response while throttling background grid refresh
    -- to high-FPS budgets (~0.4-1.2ms/frame) and adding a ~8Hz stationary cooldown to avoid 240Hz thrashing.
    AddSimPostInit(function()
        local ok_pl, Placer = pcall(GLOBAL.require, "components/placer")
        if not ok_pl or type(Placer) ~= "table"
            or type(Placer.RefreshBuildGrid) ~= "function"
            or type(Placer.RefreshGridPoint) ~= "function"
            or type(Placer.TestPoint) ~= "function"
            or Placer._hs_geo_opt then
            return
        end
        Placer._hs_geo_opt = true

        local GEO_IDLE_SENTINEL = { false, false }
        local fnRealSec = rawget(GLOBAL, "GetTimeRealSeconds")
        local fnClock = _os_clock
        local function GeoNow()
            if type(fnRealSec) == "function" then
                local v = fnRealSec()
                if type(v) == "number" then return v end
            end
            return (type(fnClock) == "function") and (fnClock() or 0.0) or 0.0
        end
        local function StripSentinels(q)
            if type(q) ~= "table" then return false end
            local stripped = false
            for idx = #q, 1, -1 do
                if q[idx] == GEO_IDLE_SENTINEL then
                    local last_i = #q
                    q[idx] = q[last_i]
                    q[last_i] = nil
                    stripped = true
                end
            end
            return stripped
        end

        local orig_TestPoint = Placer.TestPoint
        Placer.TestPoint = function(cmp, inst, pt, ...)
            local sim = rawget(GLOBAL, "TheSim")
            local tick = (sim and type(sim.GetTick) == "function") and sim:GetTick() or nil
            if cmp ~= nil and inst ~= nil and inst == cmp.inst
                and pt ~= nil and type(pt.x) == "number" and type(pt.z) == "number" and tick ~= nil then
                local rot = cmp._rot
                if type(rot) ~= "number" and inst.Transform ~= nil and type(inst.Transform.GetRotation) == "function" then
                    rot = inst.Transform:GetRotation() or 0
                end
                local qx = math.floor(pt.x * 1000 + 0.5)
                local qz = math.floor(pt.z * 1000 + 0.5)
                local qrot = math.floor((type(rot) == "number" and rot or 0) * 100 + 0.5)
                local builder = cmp.builder
                local inv_rep = builder and builder.inst and builder.inst.replica and builder.inst.replica.inventory or nil
                local active_item = (inv_rep and type(inv_rep.GetActiveItem) == "function") and inv_rep:GetActiveItem() or nil
                if cmp._hs_gtp_tick == tick
                    and cmp._hs_gtp_inst == inst
                    and cmp._hs_gtp_qx == qx and cmp._hs_gtp_qz == qz and cmp._hs_gtp_qrot == qrot
                    and cmp._hs_gtp_act == active_item
                    and cmp._hs_gtp_inv == cmp.invobject and cmp._hs_gtp_rec == cmp.recipe
                    and cmp._hs_gtp_tfn == cmp.testfn and cmp._hs_gtp_ptfn == cmp.placeTestFn then
                    latency_stats.placer_skip = latency_stats.placer_skip + 1
                    rawset(GLOBAL, "HS_PLACER_SKIP_COUNT", latency_stats.placer_skip)
                    return cmp._hs_gtp_res
                end
                local res = orig_TestPoint(cmp, inst, pt, ...)
                cmp._hs_gtp_tick = tick
                cmp._hs_gtp_inst = inst
                cmp._hs_gtp_qx   = qx
                cmp._hs_gtp_qz   = qz
                cmp._hs_gtp_qrot = qrot
                cmp._hs_gtp_act  = active_item
                cmp._hs_gtp_inv  = cmp.invobject
                cmp._hs_gtp_rec  = cmp.recipe
                cmp._hs_gtp_tfn  = cmp.testfn
                cmp._hs_gtp_ptfn = cmp.placeTestFn
                cmp._hs_gtp_res  = res
                return res
            end
            return orig_TestPoint(cmp, inst, pt, ...)
        end

        if type(Placer.BuildGridPoint) == "function" then
            local orig_BuildGridPoint = Placer.BuildGridPoint
            Placer.BuildGridPoint = function(cmp, ...)
                if cmp ~= nil then
                    cmp._hs_geo_urgent = true
                    cmp._hs_geo_idle_until = 0.0
                end
                return orig_BuildGridPoint(cmp, ...)
            end
        end

        if type(Placer.RemoveBuildGrid) == "function" then
            local orig_RemoveBuildGrid = Placer.RemoveBuildGrid
            Placer.RemoveBuildGrid = function(cmp, ...)
                if cmp ~= nil then
                    cmp._hs_geo_urgent = false
                    cmp._hs_geo_idle_until = 0.0
                end
                return orig_RemoveBuildGrid(cmp, ...)
            end
        end

        if type(Placer.OnUpdate) == "function" then
            local orig_PlacerOnUpdate = Placer.OnUpdate
            Placer.OnUpdate = function(cmp, dt, ...)
                if cmp == nil then
                    return orig_PlacerOnUpdate(cmp, dt, ...)
                end
                local now = GeoNow()
                local q = cmp.refresh_queue
                if cmp.build_grid ~= nil and type(q) == "table" and #q == 0
                    and now < (cmp._hs_geo_idle_until or 0.0) and not cmp._hs_geo_urgent then
                    q[1] = GEO_IDLE_SENTINEL
                end
                local ok, r1, r2 = pcall(orig_PlacerOnUpdate, cmp, dt, ...)
                StripSentinels(cmp.refresh_queue)
                if not ok then
                    GLOBAL.error(r1)
                end
                return r1, r2
            end
        end

        Placer.RefreshBuildGrid = function(cmp, time_remaining)
            local q = cmp and cmp.refresh_queue or nil
            if type(q) ~= "table" then
                if cmp ~= nil then cmp._hs_geo_urgent = false end
                return
            end
            if #q == 1 and q[1] == GEO_IDLE_SENTINEL then
                q[1] = nil
                cmp._hs_geo_urgent = false
                return
            end
            if StripSentinels(q) then
                cmp._hs_geo_urgent = true
                cmp._hs_geo_idle_until = 0.0
            end
            if #q == 0 then
                cmp._hs_geo_urgent = false
                cmp._hs_geo_idle_until = GeoNow() + 0.12
                return
            end

            local budget = nil
            local tfps = current_target_fps
            if tfps == 0 or tfps > 60 then
                local frame_sec = (tfps > 0) and (1.0 / tfps) or (1.0 / 240.0)
                local cap = cmp._hs_geo_urgent
                    and math.max(0.0006, frame_sec * 0.22)
                    or  math.max(0.00035, frame_sec * 0.10)
                if type(time_remaining) == "number" then
                    if time_remaining <= 0 then
                        return
                    end
                    budget = math.min(time_remaining, cap)
                else
                    budget = cmp._hs_geo_urgent
                        and math.max(0.0012, frame_sec * 0.30)
                        or  math.max(0.0005, frame_sec * 0.14)
                end
            else
                if type(time_remaining) == "number" then
                    if time_remaining <= 0 then
                        return
                    end
                    budget = math.max(0.0004, time_remaining - 0.0005)
                end
            end

            local t0 = (budget ~= nil) and GeoNow() or 0.0
            local done = 0
            while #q > 0 do
                local idx = #q
                local item = q[idx]
                q[idx] = nil
                if type(item) == "table" and item[1] ~= false then
                    cmp:RefreshGridPoint(item[1], item[2])
                    done = done + 1
                    if budget ~= nil and done % 4 == 0 and #q > 0 then
                        if (GeoNow() - t0) >= budget then
                            return
                        end
                    end
                end
            end
            cmp._hs_geo_urgent = false
            cmp._hs_geo_idle_until = GeoNow() + 0.12
        end
    end)

    AddComponentPostInit("deployhelper", function(self)
        if not IsVanillaComponentFn(self.OnWallUpdate, "components[/\\]deployhelper%.lua") then
            -- Preserve third-party mod custom deployhelper:OnWallUpdate untouched and disable dedup
            deployhelper_custom_mod_detected = true
            return
        end
        self.OnWallUpdate = function(cmp, dt)
            local step
            if type(dt) == "number" then
                if dt <= 0 then
                    step = 0.0
                else
                    -- Cap per-frame decay at 1.0 (vanilla's exact 1-per-frame decrement) so a single
                    -- container/chest pickup frame hitch (e.g. dt = 67ms..250ms) can NEVER drain
                    -- delay=2 in a single frame and flicker the range circle off!
                    step = math.min(dt * 30.0, 1.0)
                end
            else
                step = 1.0
            end
            if cmp.delay ~= nil and cmp.delay > step then
                cmp.delay = cmp.delay - step
            else
                cmp:StopHelper()
            end
        end
    end)
end

--------------------------------------------------------------------------------
-- 7. 240Hz Zero-Churn CPU & GC Optimizations:
--    a) DistanceFade: inline scalar dot product (eliminates 240 Vector3 allocs/sec per tree/canopy).
--    b) Input:OnUpdate: lossless stationary hit-test cache (0ms latency on mouse/camera move
--       or UI screens; skips ~75% redundant 240Hz C++ GetEntitiesAtScreenPoint scans).
--    c) HoverText leaf TextWidget dirty-guard + UpdatePosition region-size cache:
--       Sits BELOW ShowMe / Insight instance SetString overrides (100% RPC compatible!) while
--       eliminating redundant 240Hz C++ TextWidget glyph rebuilds & per-pixel GetRegionSize stalls
--       when moving the cursor over backpack / inventory items.
--------------------------------------------------------------------------------
if HS_CFG.REDUCE_240HZ_CHURN then
    if type(Text) == "table" and not Text._hs_hover_leaf_patched then
        Text._hs_hover_leaf_patched = true
        local orig_TextSetString = Text.SetString
        if type(orig_TextSetString) == "function" then
            Text.SetString = function(tw, str, ...)
                if tw._hs_hover_guard then
                    local norm = (str ~= nil) and str or ""
                    if tw._hs_tw_str == norm and tw.string == str then
                        return
                    end
                    tw._hs_tw_str = norm
                    tw._hs_tw_ver = (tw._hs_tw_ver or 0) + 1
                end
                return orig_TextSetString(tw, str, ...)
            end
        end
        local orig_TextSetColour = Text.SetColour
        if type(orig_TextSetColour) == "function" then
            Text.SetColour = function(tw, r, g, b, a, ...)
                if tw._hs_hover_guard then
                    local cr, cg, cb, ca = r, g, b, a
                    if type(r) == "table" then
                        cr, cg, cb, ca = r[1], r[2], r[3], r[4]
                    end
                    if type(cr) == "number" and tw._hs_tw_r == cr and tw._hs_tw_g == cg
                        and tw._hs_tw_b == cb and tw._hs_tw_a == ca then
                        return
                    end
                    tw._hs_tw_r, tw._hs_tw_g, tw._hs_tw_b, tw._hs_tw_a = cr, cg, cb, ca
                end
                return orig_TextSetColour(tw, r, g, b, a, ...)
            end
        end
        for _, inv_m in ipairs({
            "SetFont", "SetSize", "SetRegionSize", "ResetRegionSize",
            "EnableWordWrap", "EnableWhitespaceWrap", "SetAutoSizingString",
            "SetHAlign", "SetVAlign", "SetMaxLines",
            "SetTruncatedString", "SetMultilineTruncatedString",
        }) do
            local orig_m = Text[inv_m]
            if type(orig_m) == "function" then
                Text[inv_m] = function(tw, ...)
                    if tw._hs_hover_guard then
                        tw._hs_tw_str = nil
                        tw._hs_tw_ver = (tw._hs_tw_ver or 0) + 1
                    end
                    return orig_m(tw, ...)
                end
            end
        end
    end

    AddClassPostConstruct("widgets/hoverer", function(self)
        if type(self) ~= "table" or self._hs_hover_opt then return end
        self._hs_hover_opt = true
        if type(self.text) == "table" then
            self.text._hs_hover_guard = true
            self.text._hs_tw_ver = 1
        end
        if type(self.secondarytext) == "table" then
            self.secondarytext._hs_hover_guard = true
            self.secondarytext._hs_tw_ver = 1
        end
        local orig_UpdatePosition = self.UpdatePosition
        if type(orig_UpdatePosition) == "function" then
            local c_v0, c_w0, c_h0 = -1, 0, 0
            local c_v1, c_w1, c_h1 = -1, 0, 0
            local last_x, last_y, last_v0, last_v1, last_sx, last_sy = nil, nil, nil, nil, nil, nil
            local last_sw, last_sh = 0, 0
            local XOFFSET = 10
            local YOFFSETUP = -80
            local YOFFSETDOWN = -50
            self.UpdatePosition = function(ht, x, y)
                if type(x) ~= "number" or type(y) ~= "number" then
                    return orig_UpdatePosition(ht, x, y)
                end
                local t0 = ht.text
                local t1 = ht.secondarytext
                local has0 = (t0 ~= nil and ht.str ~= nil)
                local has1 = (t1 ~= nil and ht.secondarystr ~= nil)
                local v0 = has0 and (t0._hs_tw_ver or 0) or 0
                local v1 = has1 and (t1._hs_tw_ver or 0) or 0
                local scale = ht:GetScale()
                local sx = scale and scale.x or 1
                local sy = scale and scale.y or 1
                local scr_w, scr_h = TheSim:GetScreenSize()
                if x == last_x and y == last_y and v0 == last_v0 and v1 == last_v1
                    and sx == last_sx and sy == last_sy
                    and scr_w == last_sw and scr_h == last_sh
                    and not ht.force_settle_text then
                    return
                end
                local w, h = 0, 0
                if has0 then
                    if v0 ~= c_v0 or v0 == 0 then
                        local w0, h0 = t0:GetRegionSize()
                        c_w0, c_h0, c_v0 = w0 or 0, h0 or 0, v0
                    end
                    if c_w0 > w then w = c_w0 end
                    if c_h0 > h then h = c_h0 end
                end
                if has1 then
                    if v1 ~= c_v1 or v1 == 0 then
                        local w1, h1 = t1:GetRegionSize()
                        c_w1, c_h1, c_v1 = w1 or 0, h1 or 0, v1
                    end
                    if c_w1 > w then w = c_w1 end
                    if c_h1 > h then h = c_h1 end
                end
                w = w * sx * 0.5
                h = h * sy * 0.5
                local cx = math.max(w + XOFFSET, math.min(scr_w - w - XOFFSET, x))
                local cy = math.max(h + YOFFSETDOWN * sy, math.min(scr_h - h - YOFFSETUP * sy, y))
                ht:SetPosition(cx, cy, 0)
                if ht.force_settle_text and type(ht.SettleTextPosition) == "function" then
                    ht:SettleTextPosition()
                end
                last_x, last_y, last_v0, last_v1 = x, y, v0, v1
                last_sx, last_sy, last_sw, last_sh = sx, sy, scr_w, scr_h
            end
        end
    end)

    local _dbg_getinfo_df = (type(GLOBAL.debug) == "table" and type(GLOBAL.debug.getinfo) == "function") and GLOBAL.debug.getinfo or nil
    local _df_cam_epoch = 0
    local _df_last_t = -1.0
    local _df_cx, _df_cy, _df_cz = 0.0, 0.0, 0.0
    local _df_dx, _df_dy, _df_dz = 0.0, 0.0, 0.0
    local _df_now_fn = rawget(GLOBAL, "GetTimeRealSeconds")
    AddComponentPostInit("distancefade", function(self)
        if self.OnWallUpdate ~= nil and _dbg_getinfo_df ~= nil then
            local info = _dbg_getinfo_df(self.OnWallUpdate, "S")
            local src = info ~= nil and info.source or nil
            if type(src) == "string" and src:find("components[/\\]distancefade%.lua") == nil then
                -- Preserve third-party mod custom distancefade:OnWallUpdate untouched
                return
            end
        end
        self.OnWallUpdate = function(cmp, dt)
            local player = GLOBAL.ThePlayer
            if not player then
                if cmp._hs_last_df_a ~= 1.0 then
                    cmp.inst.AnimState:OverrideMultColour(1, 1, 1, 1)
                    cmp._hs_last_df_a = 1.0
                end
                return
            end
            local cam = GLOBAL.TheCamera
            local now = (_df_now_fn ~= nil) and (_df_now_fn() or 0.0) or -1.0
            if now ~= _df_last_t or now < 0.0 then
                _df_last_t = now
                local cx, cy, cz = cam.currentpos:Get()
                local down = cam:GetDownVec()
                local dx, dy, dz = down.x, down.y, down.z
                if cx ~= _df_cx or cy ~= _df_cy or cz ~= _df_cz or dx ~= _df_dx or dy ~= _df_dy or dz ~= _df_dz then
                    _df_cx, _df_cy, _df_cz = cx, cy, cz
                    _df_dx, _df_dy, _df_dz = dx, dy, dz
                    _df_cam_epoch = _df_cam_epoch + 1
                end
            end
            -- Lossless Stationary Short-Circuit: static trees/structures with no extrafn & unchanged camera skip C++ GetWorldPosition!
            if cmp.extrafn == nil and cmp._hs_df_ep == _df_cam_epoch and cmp.inst.Physics == nil and cmp.inst.HasTag ~= nil and (cmp.inst:HasTag("tree") or cmp.inst:HasTag("structure")) then
                return
            end
            local x, y, z = cmp.inst.Transform:GetWorldPosition()
            local mody = (x - _df_cx) * _df_dx + (y - _df_cy) * _df_dy + (z - _df_cz) * _df_dz
            local extrapercent = cmp.extrafn and cmp.extrafn(cmp.inst, dt) or 1
            local alpha = extrapercent
            if mody > cmp.range then
                mody = mody - cmp.range
                mody = math.min(mody, cmp.fadedist) * 1.7
                alpha = (1 - (mody / cmp.fadedist)) * extrapercent
            end
            if alpha >= 0.996 then alpha = 1.0 end
            cmp._hs_df_ep = _df_cam_epoch
            local prev = cmp._hs_last_df_a
            if prev ~= nil and ((alpha == 1.0 and prev == 1.0) or (alpha < 1.0 and prev < 1.0 and math.abs(alpha - prev) < 0.004)) then
                return
            end
            cmp.inst.AnimState:OverrideMultColour(1, 1, 1, alpha)
            cmp._hs_last_df_a = alpha
        end
    end)

    if TheInput and TheInput.OnUpdate then
        local old_InputOnUpdate = TheInput.OnUpdate
        local last_mx, last_my = nil, nil
        local last_hov = nil
        local last_was_hud = false
        local last_tick = -1
        local last_cx, last_cy, last_cz = nil, nil, nil
        local last_heading, last_dist = nil, nil
        local last_scan_t = 0
        local GetTick = GLOBAL.GetTick
        local GetTimeRealSeconds = GLOBAL.GetTimeRealSeconds
        local force_next_fresh = false
        local function RunInputUpdateTracked(inp, invalidate_cache)
            if invalidate_cache then
                last_mx = nil
            end
            local result = old_InputOnUpdate(inp)
            last_hov = inp.hoverinst
            last_was_hud = (inp.hoverinst ~= nil and inp.hoverinst.Transform == nil)
                or (inp.GetHUDEntityUnderMouse and inp:GetHUDEntityUnderMouse() ~= nil) or false
            return result
        end
        local function HS_ForceFreshInputUpdate(inp)
            force_next_fresh = true
            last_mx = nil
            if type(inp.OnUpdate) == "function" then
                return inp:OnUpdate()
            end
            force_next_fresh = false
            return RunInputUpdateTracked(inp, true)
        end
        TheInput._hs_ForceFreshInputUpdate = HS_ForceFreshInputUpdate

        TheInput.OnUpdate = function(inp)
            local forced = force_next_fresh
            force_next_fresh = false
            if forced or not inp.mouse_enabled then
                return RunInputUpdateTracked(inp, true)
            end
            local fe = GLOBAL.TheFrontEnd
            local screen = (fe and type(fe.GetActiveScreen) == "function") and fe:GetActiveScreen() or nil
            local world = GLOBAL.TheWorld
            local cam = GLOBAL.TheCamera
            if world and cam and cam.currentpos and screen and screen.name == "HUD" and GetTick and GetTimeRealSeconds then
                local mx, my = TheSim:GetPosition()
                local tick = GetTick()
                local cx, cy, cz = cam.currentpos:Get()
                local hd = cam.heading
                local ds = cam.distance
                local now = GetTimeRealSeconds()
                local hov = inp.hoverinst
                local hov_ok = hov ~= nil and (not hov.IsValid or hov:IsValid())
                local hud_hover = last_was_hud
                    or (inp.GetHUDEntityUnderMouse and inp:GetHUDEntityUnderMouse() ~= nil)
                if not hud_hover and not (hov == nil and last_hov ~= nil)
                    and not (hov ~= nil and not hov_ok)
                    and inp.entitiesundermouse ~= nil
                    and mx == last_mx and my == last_my
                    and tick == last_tick
                    and cx == last_cx and cy == last_cy and cz == last_cz
                    and hd == last_heading and ds == last_dist
                    and (now - last_scan_t) < 0.016 then
                    return
                end
                last_mx, last_my = mx, my
                last_tick = tick
                last_cx, last_cy, last_cz = cx, cy, cz
                last_heading, last_dist = hd, ds
                last_scan_t = now
                return RunInputUpdateTracked(inp, false)
            else
                return RunInputUpdateTracked(inp, true)
            end
        end
        if type(TheInput.OnMouseButton) == "function" and not TheInput._hs_mousebtn_fresh_hooked then
            local orig_OnMouseButton = TheInput.OnMouseButton
            TheInput._hs_mousebtn_fresh_hooked = true
            TheInput.OnMouseButton = function(inp, button, down, x, y)
                if down == true and inp.mouse_enabled then
                    HS_ForceFreshInputUpdate(inp)
                end
                return orig_OnMouseButton(inp, button, down, x, y)
            end
        end
    end

    ----------------------------------------------------------------------------
    -- 7b. CraftingMenu Zero-Stall Overhaul (Eliminates Pickup/Chest/Combat Micro-Stutters)
    --     Vanilla CraftingMenuHUD:RebuildRecipes() invokes inventory:Has(prefab, amt, true)
    --     ~1,500-3,000 times on EVERY itemget / itemlose / stacksizechange / healthdelta /
    --     sanitydelta / open-chest event (even with the crafting menu CLOSED!), scanning
    --     ~38+ C++ net_entity slots per call (~57,000 C++ boundary crossings in 1 frame!),
    --     and then rebuilds hidden CraftingMenuWidget grids & details panels!
    --     Fix:
    --       1) Single-pass O(slots) crafting count snapshot when vanilla Has() is intact,
    --          auto-falling back to mathematically exact per-rebuild memoization if ANY
    --          third-party mod (e.g. Craft From Chests) hooks Inventory/Container:Has().
    --       2) Defer hidden CraftingMenuWidget grid/filter/detail rebuilds while closed,
    --          keeping valid_recipes + PinBar + lightbulb/ding sounds 100% vanilla-live,
    --          and flushing cleanly on CraftingMenuHUD:Open().
    ----------------------------------------------------------------------------
    local function IsVanillaSrc(fn, pat)
        if type(fn) ~= "function" or _dbg_getinfo_df == nil then
            return false
        end
        local info = _dbg_getinfo_df(fn, "S")
        local src = info ~= nil and info.source or nil
        return type(src) == "string" and src:find(pat) ~= nil
    end

    local function TallyHostItem(item, counts)
        if item ~= nil and item.prefab ~= nil and (item.HasTag == nil or not item:HasTag("nocrafting")) then
            local st = item.components ~= nil and item.components.stackable or nil
            local n = st ~= nil and st:StackSize() or 1
            counts[item.prefab] = (counts[item.prefab] or 0) + n
        end
    end

    local function TallyClientItem(item, counts)
        if item ~= nil and item.prefab ~= nil and (item.HasTag == nil or not item:HasTag("nocrafting")) then
            local st = item.replica ~= nil and item.replica.stackable or nil
            local n = st ~= nil and st:StackSize() or 1
            counts[item.prefab] = (counts[item.prefab] or 0) + n
        end
    end

    local function TallyClientContainer(container, counts)
        if not IsVanillaSrc(container.Has, "components[/\\]container_replica%.lua") then
            return false
        end
        local ccl = container.classified
        if ccl == nil or not IsVanillaSrc(ccl.Has, "prefabs[/\\]container_classified%.lua") then
            return false
        end
        local citems = ccl._items
        if type(citems) ~= "table" then
            return false
        end
        local cprev = ccl._itemspreview
        if cprev ~= nil then
            for i = 1, #citems do
                TallyClientItem(cprev[i], counts)
            end
        else
            for i = 1, #citems do
                local nv = citems[i]
                if nv ~= nil and nv.value ~= nil then
                    TallyClientItem(nv:value(), counts)
                end
            end
        end
        return true
    end

    local function TryBuildCraftingSnapshot(owner, inv_rep)
        if owner == nil or inv_rep == nil then
            return nil
        end
        if not IsVanillaSrc(inv_rep.Has, "components[/\\]inventory_replica%.lua") then
            return nil
        end
        local counts = {}
        local inv_cmp = owner.components ~= nil and owner.components.inventory or nil
        if inv_cmp ~= nil then
            -- Local Host / Solo path
            if not IsVanillaSrc(inv_cmp.Has, "components[/\\]inventory%.lua") then
                return nil
            end
            if type(inv_cmp.itemslots) ~= "table" then
                return nil
            end
            for _, v in pairs(inv_cmp.itemslots) do
                TallyHostItem(v, counts)
            end
            TallyHostItem(inv_cmp.activeitem, counts)

            local overflow = inv_cmp:GetOverflowContainer()
            if overflow ~= nil then
                if not IsVanillaSrc(overflow.Has, "components[/\\]container%.lua")
                    and not IsVanillaSrc(overflow.Has, "components[/\\]inventory%.lua") then
                    return nil
                end
                local oslots = overflow.slots or overflow.itemslots
                if type(oslots) ~= "table" then
                    return nil
                end
                for _, v in pairs(oslots) do
                    TallyHostItem(v, counts)
                end
            end

            if type(inv_cmp.opencontainers) == "table" then
                for container_inst in pairs(inv_cmp.opencontainers) do
                    local c = container_inst.components ~= nil
                        and (container_inst.components.container or container_inst.components.inventory) or nil
                    if c ~= nil and c ~= overflow and not c.excludefromcrafting and not c.readonlycontainer then
                        if not IsVanillaSrc(c.Has, "components[/\\]container%.lua")
                            and not IsVanillaSrc(c.Has, "components[/\\]inventory%.lua") then
                            return nil
                        end
                        local cslots = c.slots or c.itemslots
                        if type(cslots) ~= "table" then
                            return nil
                        end
                        for _, v in pairs(cslots) do
                            TallyHostItem(v, counts)
                        end
                    end
                end
            end
            return counts
        end

        -- Multiplayer Remote Client path (inventory_classified)
        local cl = inv_rep.classified
        if cl == nil or not IsVanillaSrc(cl.Has, "prefabs[/\\]inventory_classified%.lua") then
            return nil
        end
        local items = cl._items
        if type(items) ~= "table" then
            return nil
        end
        local active = cl._activeitem
        TallyClientItem(active, counts)
        local prev = cl._itemspreview
        if prev ~= nil then
            for i = 1, #items do
                TallyClientItem(prev[i], counts)
            end
        else
            for i = 1, #items do
                local nv = items[i]
                if nv ~= nil and nv.value ~= nil then
                    local it = nv:value()
                    if it ~= active then
                        TallyClientItem(it, counts)
                    end
                end
            end
        end

        local overflow = inv_rep.GetOverflowContainer ~= nil and inv_rep:GetOverflowContainer() or nil
        if overflow ~= nil then
            if not TallyClientContainer(overflow, counts) then
                return nil
            end
        end

        local open_c = inv_rep.GetOpenContainers ~= nil and inv_rep:GetOpenContainers() or nil
        if type(open_c) == "table" then
            for container_inst in pairs(open_c) do
                local c = container_inst.replica ~= nil
                    and (container_inst.replica.container or container_inst.replica.inventory) or nil
                if c ~= nil and c ~= overflow and not c.excludefromcrafting
                    and (c.IsReadOnlyContainer == nil or not c:IsReadOnlyContainer()) then
                    if not TallyClientContainer(c, counts) then
                        return nil
                    end
                end
            end
        end
        return counts
    end

    local function HsInstallCraftHasFastPath(owner, inv_rep, fast_memo)
        local inv_cmp = owner.components ~= nil and owner.components.inventory or nil
        local orig_rep_has = inv_rep.Has
        local orig_cmp_has = inv_cmp ~= nil and inv_cmp.Has or nil

        local counts = fast_memo ~= nil and fast_memo.snapshot or nil
        if counts == nil then
            counts = TryBuildCraftingSnapshot(owner, inv_rep)
            if fast_memo ~= nil then fast_memo.snapshot = counts or false end
        elseif counts == false then
            counts = nil
        end
        if counts ~= nil then
            local fast_has = function(self_inv, prefab, amount, checkallcontainers)
                if checkallcontainers then
                    latency_stats.craft_has_saved = latency_stats.craft_has_saved + 1
                    local c = counts[prefab] or 0
                    return c >= amount, c
                end
                if self_inv == inv_cmp and orig_cmp_has ~= nil then
                    return orig_cmp_has(self_inv, prefab, amount, checkallcontainers)
                end
                return orig_rep_has(self_inv, prefab, amount, checkallcontainers)
            end
            inv_rep.Has = fast_has
            if inv_cmp ~= nil and orig_cmp_has ~= nil then
                inv_cmp.Has = fast_has
            end
        else
            -- Third-party mod wrapped Has() (e.g. Craft From Nearby Chests):
            -- use mathematically exact per-rebuild memoization calling the mod's own Has()!
            local memo = fast_memo ~= nil and fast_memo.has_memo or {}
            if fast_memo ~= nil then fast_memo.has_memo = memo end
            local function make_memo(orig_fn)
                return function(self_inv, prefab, amount, checkallcontainers)
                    if checkallcontainers and prefab ~= nil and type(amount) == "number" then
                        local e = memo[prefab]
                        if e ~= nil then
                            if amount <= e.min then
                                latency_stats.craft_has_saved = latency_stats.craft_has_saved + 1
                                return true, e.min
                            elseif e.exact then
                                latency_stats.craft_has_saved = latency_stats.craft_has_saved + 1
                                return false, e.min
                            end
                        end
                        local enough, found = orig_fn(self_inv, prefab, amount, checkallcontainers)
                        local cnt = type(found) == "number" and found or (enough and amount or 0)
                        if e == nil then
                            memo[prefab] = { min = cnt, exact = not enough }
                        else
                            if cnt > e.min then e.min = cnt end
                            if not enough then e.exact = true end
                        end
                        return enough, found
                    end
                    return orig_fn(self_inv, prefab, amount, checkallcontainers)
                end
            end
            inv_rep.Has = make_memo(orig_rep_has)
            if inv_cmp ~= nil and orig_cmp_has ~= nil then
                inv_cmp.Has = make_memo(orig_cmp_has)
            end
        end

        -- M5 Epoch Memoization (Factorio FFF #421): scoped O(1) read-only query cache
        -- Eliminates repeated HasTag / EquipHasTag / HasItemWithTag / IsActivated scans across 300-800 recipes.
        local orig_owner_hastag = owner.HasTag
        local orig_equip_hastag = inv_rep.EquipHasTag
        local orig_has_item_tag = inv_rep.HasItemWithTag
        local orig_medal_isact = nil
        local medal_holder = nil
        if owner.replica ~= nil and type(owner.replica.medal_infosave) == "table"
            and type(owner.replica.medal_infosave.IsActivated) == "function" then
            medal_holder = owner.replica.medal_infosave
            orig_medal_isact = medal_holder.IsActivated
        elseif owner.components ~= nil and type(owner.components.medal_infosave) == "table"
            and type(owner.components.medal_infosave.IsActivated) == "function" then
            medal_holder = owner.components.medal_infosave
            orig_medal_isact = medal_holder.IsActivated
        end

        if type(orig_owner_hastag) == "function" then
            local tag_memo = {}
            owner.HasTag = function(self_ent, tag)
                if self_ent == owner and type(tag) == "string" then
                    local cached = tag_memo[tag]
                    if cached ~= nil then
                        latency_stats.craft_has_saved = latency_stats.craft_has_saved + 1
                        return cached
                    end
                    local v = orig_owner_hastag(self_ent, tag) and true or false
                    tag_memo[tag] = v
                    return v
                end
                return orig_owner_hastag(self_ent, tag)
            end
        end

        if type(orig_equip_hastag) == "function" then
            local eq_memo = {}
            inv_rep.EquipHasTag = function(self_inv, tag)
                if self_inv == inv_rep and type(tag) == "string" then
                    local cached = eq_memo[tag]
                    if cached ~= nil then
                        latency_stats.craft_has_saved = latency_stats.craft_has_saved + 1
                        return cached
                    end
                    local v = orig_equip_hastag(self_inv, tag) and true or false
                    eq_memo[tag] = v
                    return v
                end
                return orig_equip_hastag(self_inv, tag)
            end
        end

        if type(orig_has_item_tag) == "function" then
            local itag_memo = {}
            inv_rep.HasItemWithTag = function(self_inv, tag, amount)
                if self_inv == inv_rep and type(tag) == "string" and type(amount) == "number" then
                    local e = itag_memo[tag]
                    if e ~= nil then
                        if amount <= e.min then
                            latency_stats.craft_has_saved = latency_stats.craft_has_saved + 1
                            return true, e.min
                        elseif e.exact then
                            latency_stats.craft_has_saved = latency_stats.craft_has_saved + 1
                            return false, e.min
                        end
                    end
                    local enough, found = orig_has_item_tag(self_inv, tag, amount)
                    local cnt = type(found) == "number" and found or (enough and amount or 0)
                    if e == nil then
                        itag_memo[tag] = { min = cnt, exact = not enough }
                    else
                        if cnt > e.min then e.min = cnt end
                        if not enough then e.exact = true end
                    end
                    return enough, found
                end
                return orig_has_item_tag(self_inv, tag, amount)
            end
        end

        if medal_holder ~= nil and type(orig_medal_isact) == "function" then
            local medal_memo = {}
            local NIL_MARK = {}
            medal_holder.IsActivated = function(self_m, key, ...)
                if self_m == medal_holder and (_select ~= nil and _select("#", ...) == 0 or (...) == nil) and (type(key) == "string" or type(key) == "number") then
                    local cached = medal_memo[key]
                    if cached ~= nil then
                        latency_stats.craft_has_saved = latency_stats.craft_has_saved + 1
                        if cached == NIL_MARK then return nil end
                        return cached
                    end
                    local v = orig_medal_isact(self_m, key)
                    medal_memo[key] = (v == nil) and NIL_MARK or v
                    return v
                end
                return orig_medal_isact(self_m, key, ...)
            end
        end

        return function()
            inv_rep.Has = orig_rep_has
            if inv_cmp ~= nil and orig_cmp_has ~= nil then
                inv_cmp.Has = orig_cmp_has
            end
            if type(orig_owner_hastag) == "function" then
                owner.HasTag = orig_owner_hastag
            end
            if type(orig_equip_hastag) == "function" then
                inv_rep.EquipHasTag = orig_equip_hastag
            end
            if type(orig_has_item_tag) == "function" then
                inv_rep.HasItemWithTag = orig_has_item_tag
            end
            if medal_holder ~= nil and type(orig_medal_isact) == "function" then
                medal_holder.IsActivated = orig_medal_isact
            end
        end
    end

    rawset(GLOBAL, "HS_CRAFT_STATS", latency_stats)

    -- Anim build failures emitted by the engine are aggregated only when a caller
    -- reports a concrete missing build; FMOD errors originate below Lua and cannot
    -- be reliably rate-limited by print hooks.
    local anim_diag = { rows = {}, last_notice = {} }
    rawset(GLOBAL, "HS_RecordAnimBuildIssue", function(mod_id, build, source)
        local mod = type(mod_id) == "string" and mod_id or "unknown"
        local key = mod .. "|" .. tostring(build)
        local row = anim_diag.rows[key]
        if row == nil then
            row = { mod_id = mod, build = tostring(build), source = tostring(source or "unknown"), count = 0 }
            anim_diag.rows[key] = row
        end
        row.count = row.count + 1
        latency_stats.craft_anim_diag = latency_stats.craft_anim_diag + 1
        local now = _os_clock ~= nil and _os_clock() or 0
        if now - (anim_diag.last_notice[key] or -60) >= 60 then
            anim_diag.last_notice[key] = now
            if type(GLOBAL.print) == "function" then
                GLOBAL.print(string.format("[HyperSmooth AnimBuild] mod=%s build=%s count=%d source=%s",
                    row.mod_id, row.build, row.count, row.source))
            end
        end
        return row.count
    end)
    rawset(GLOBAL, "HS_ANIM_BUILD_DIAGNOSTICS", anim_diag.rows)
    do
        local original_print = rawget(GLOBAL, "print")
        local dbg = rawget(GLOBAL, "debug")
        if type(original_print) == "function" and type(dbg) == "table" and type(dbg.getinfo) == "function"
            and not rawget(GLOBAL, "_HS_ANIM_PRINT_GUARDED") then
            rawset(GLOBAL, "_HS_ANIM_PRINT_GUARDED", true)
            rawset(GLOBAL, "print", function(...)
                local first = _select ~= nil and _select(1, ...) or nil
                if type(first) == "string" and string.find(first, "Could not find anim build", 1, true) then
                    local build = string.match(first, "Could not find anim build%s+['\"]?([^'\"%s]+)") or "unknown"
                    local ok_info, info = pcall(dbg.getinfo, 2, "S")
                    local source = ok_info and type(info) == "table" and info.source or "unknown"
                    local mod_id = type(source) == "string" and string.match(source, "(workshop%-%d+)") or "unknown"
                    rawget(GLOBAL, "HS_RecordAnimBuildIssue")(mod_id, build, source)
                    return
                end
                return original_print(...)
            end)
        end
    end

    -- Block only the known dead local endpoint; legal remote QueryServer calls pass through.
    do
        local sim = rawget(GLOBAL, "TheSim")
        if sim ~= nil and type(sim.QueryServer) == "function" and not sim._hs_queryserver_guarded then
            local original_query = sim.QueryServer
            local function is_known_dead_target(...)
                local argc = _select ~= nil and _select("#", ...) or 0
                for i = 1, argc do
                    local arg = tostring(_select(i, ...))
                    if string.find(arg, "127.0.0.1:28910", 1, true) then return true end
                    if arg == "127.0.0.1" and (tostring(_select(i + 1, ...)) == "28910") then return true end
                end
                return false
            end
            local ok_wrap = pcall(function()
                sim.QueryServer = function(self, ...)
                    if is_known_dead_target(...) then
                        latency_stats.craft_curl_blocked = latency_stats.craft_curl_blocked + 1
                        if type(GLOBAL.print) == "function" and latency_stats.craft_curl_blocked % 20 == 1 then
                            GLOBAL.print("[HyperSmooth QueryGuard] blocked known dead endpoint 127.0.0.1:28910")
                        end
                        return nil
                    end
                    latency_stats.craft_curl_allowed = latency_stats.craft_curl_allowed + 1
                    return original_query(self, ...)
                end
                sim._hs_queryserver_guarded = true
            end)
            if not ok_wrap then
                -- Engine userdata can reject instance replacement; do not patch metatables globally.
            end
        end
    end

    local function HsBindRecipeInvalidation(hud)
        local owner = hud ~= nil and hud.owner or nil
        if owner == nil or type(owner.ListenForEvent) ~= "function" then
            return
        end
        if hud._hs_recipe_invalidation_owner == owner then
            return
        elseif hud._hs_recipe_invalidation_owner ~= nil then
            hud._hs_tech_version = (hud._hs_tech_version or 0) + 1
            hud._hs_skin_version = (hud._hs_skin_version or 0) + 1
            hud._hs_rebuild_gen = (hud._hs_rebuild_gen or 0) + 1
            hud._hs_recipe_eval_memo = nil
            hud._hs_recipe_job = nil
            hud._hs_sweep_keys = nil
            hud._hs_sweep_idx = 1
            if hud._hs_recipes_initialized then
                hud._hs_deferred_full_rebuild = true
            end
        end
        hud._hs_recipe_invalidation_owner = owner
        local function invalidate_recipe_cache(kind)
            if kind == "tech" then
                hud._hs_tech_version = (hud._hs_tech_version or 0) + 1
            else
                hud._hs_skin_version = (hud._hs_skin_version or 0) + 1
            end
            hud._hs_rebuild_gen = (hud._hs_rebuild_gen or 0) + 1
            hud._hs_recipe_job = nil
            hud._hs_sweep_keys = nil
            hud._hs_sweep_idx = 1
            if hud._hs_recipes_initialized and type(hud.valid_recipes) == "table" then
                hud._hs_deferred_full_rebuild = true
            end
        end
        local function invalidate_tech() invalidate_recipe_cache("tech") end
        local function invalidate_skin() invalidate_recipe_cache("skin") end
        for _, event in ipairs({ "techtreechange", "onactivateskill", "onrespecskill", "prototyperactivated", "prototyperdeactivated" }) do
            pcall(owner.ListenForEvent, owner, event, invalidate_tech)
        end
        for _, event in ipairs({ "skinchange", "setskin", "onloadskin", "ms_playerjoined", "ms_playerleft", "equip", "unequip",
            "itemget", "itemlose", "stacksizechange", "inventorydirty" }) do
            pcall(owner.ListenForEvent, owner, event, invalidate_skin)
        end
    end

    local function HsCreateRebuildContext(owner)
        local builder = owner ~= nil and owner.replica ~= nil and owner.replica.builder or nil
        if builder == nil or type(builder.GetTechTrees) ~= "function" then
            return nil
        end
        return {
            builder = builder,
            freecrafting = builder:IsFreeBuildMode(),
            tech_trees = builder:GetTechTrees(),
            tech_trees_no_temp = builder:GetTechTreesNoTemp(),
            cached_tech_trees = {},
            cached_tech_trees_temp = {},
            cached_should_hint_trees = {},
            craftinglimits = builder:GetAllRecipeCraftingLimits(),
        }
    end

    local function HsEvalSingleRecipe(hud, recipe, ctx, gen)
        local fn_valid = rawget(GLOBAL, "IsRecipeValid")
        if type(recipe) ~= "table" or recipe.name == nil or (type(fn_valid) == "function" and not fn_valid(recipe.name)) then
            return
        end
        local builder = ctx.builder
        HsBindRecipeInvalidation(hud)
        hud._hs_recipe_eval_memo = hud._hs_recipe_eval_memo or {}
        local memo = hud._hs_recipe_eval_memo[recipe.name]
        local tech_version = hud._hs_tech_version or 0
        local skin_version = hud._hs_skin_version or 0
        local gen_key = gen or hud._hs_rebuild_gen or 0
        if memo ~= nil and memo.gen == gen_key and memo.tech == tech_version and memo.skin == skin_version then
            latency_stats.craft_eval_cache_hits = latency_stats.craft_eval_cache_hits + 1
        else
            latency_stats.craft_eval_cache_misses = latency_stats.craft_eval_cache_misses + 1
            memo = { gen = gen_key, tech = tech_version, skin = skin_version }
            local has_unlocked_skin = false
            local needs_unlocked_skin = recipe.unlocks_from_skin ~= nil
            if needs_unlocked_skin and hud.owner ~= nil and hud.owner.isplayer then
                local prefab_skins_tbl = rawget(GLOBAL, "PREFAB_SKINS")
                local prefabskins = prefab_skins_tbl ~= nil and prefab_skins_tbl[recipe.product] or nil
                local the_inv = rawget(GLOBAL, "TheInventory")
                if prefabskins ~= nil and the_inv ~= nil then
                    for _, skin in ipairs(prefabskins) do
                        if the_inv:CheckOwnership(skin) then
                            has_unlocked_skin = true
                            break
                        end
                    end
                end
            end
            memo.needs_unlocked_skin = needs_unlocked_skin
            memo.has_unlocked_skin = has_unlocked_skin
            memo.knows_recipe = builder:KnowsRecipe(recipe, nil, ctx.cached_tech_trees)
            memo.knows_recipe_temp = builder:KnowsRecipe(recipe, true, ctx.cached_tech_trees_temp)
            memo.can_learn = builder:CanLearn(recipe.name)
            memo.should_hint_recipe = ctx.cached_should_hint_trees[recipe.level]
            if memo.should_hint_recipe == nil then
                local fn_hint = rawget(GLOBAL, "ShouldHintRecipe")
                memo.should_hint_recipe = type(fn_hint) == "function" and fn_hint(recipe.level, ctx.tech_trees) or false
                ctx.cached_should_hint_trees[recipe.level] = memo.should_hint_recipe
            end
            local fn_proto = rawget(GLOBAL, "CanPrototypeRecipe")
            memo.can_prototype = type(fn_proto) == "function" and fn_proto(recipe.level, ctx.tech_trees) or false
            memo.can_prototype_no_temp = type(fn_proto) == "function" and fn_proto(recipe.level, ctx.tech_trees_no_temp) or false
            hud._hs_recipe_eval_memo[recipe.name] = memo
        end
        local has_unlocked_skin = memo.has_unlocked_skin
        local needs_unlocked_skin = memo.needs_unlocked_skin
        local knows_recipe = memo.knows_recipe
        local should_hint_recipe = memo.should_hint_recipe
        local fn_proto = rawget(GLOBAL, "CanPrototypeRecipe")

        if hud.valid_recipes[recipe.name] == nil then
            hud.valid_recipes[recipe.name] = { recipe = recipe, meta = {} }
        end
        local entry = hud.valid_recipes[recipe.name]
        entry._hs_gen = gen
        local meta = entry.meta
        meta.limitedamount = ctx.craftinglimits ~= nil and ctx.craftinglimits[recipe.name] or nil
        meta.hide_due_to_missing_skin = nil

        if needs_unlocked_skin and not has_unlocked_skin then
            meta.hide_due_to_missing_skin = true
            meta.can_build = false
            meta.build_state = "hide"
        elseif knows_recipe or should_hint_recipe or recipe.force_hint or recipe.always_allow_buffered_placer or ctx.freecrafting then
            local is_build_tag_restricted = not memo.can_learn
            if builder:IsBuildBuffered(recipe.name) and not is_build_tag_restricted then
                meta.can_build = true
                meta.build_state = "buffered"
            elseif ctx.freecrafting then
                meta.can_build = true
                meta.build_state = "freecrafting"
            elseif is_build_tag_restricted then
                meta.can_build = false
                meta.build_state = "hide"
            elseif knows_recipe then
                meta.can_build = builder:HasIngredients(recipe)
                if not recipe.nounlock and not memo.knows_recipe_temp
                    and memo.can_prototype_no_temp then
                    meta.build_state = "prototype"
                else
                    meta.build_state = meta.can_build and "has_ingredients" or "no_ingredients"
                end
            elseif memo.can_prototype then
                meta.can_build = builder:HasIngredients(recipe)
                meta.build_state = recipe.nounlock and (meta.can_build and "has_ingredients" or "no_ingredients") or "prototype"
            elseif recipe.force_hint then
                meta.can_build = false
                meta.build_state = "hint"
            elseif recipe.nounlock then
                meta.can_build = false
                meta.build_state = "hide"
            elseif should_hint_recipe then
                meta.can_build = false
                meta.build_state = "hint"
            else
                meta.can_build = false
                meta.build_state = "hide"
            end
        else
            meta.can_build = false
            meta.build_state = "hide"
        end
    end

    local function HsCollectPinnedRecipeNames(hud)
        local seen = {}
        local list = {}
        local pb = hud.pinbar
        if type(pb) == "table" and type(pb.pin_slots) == "table" then
            for _, pin in ipairs(pb.pin_slots) do
                local rname = type(pin) == "table" and pin.recipe_name or nil
                if rname ~= nil and not seen[rname] then
                    seen[rname] = true
                    list[#list + 1] = rname
                end
            end
        end
        local prof = rawget(GLOBAL, "TheCraftingMenuProfile")
        if type(prof) == "table" and type(prof.GetPinnedRecipes) == "function" then
            local ok_p, pinned = pcall(prof.GetPinnedRecipes, prof)
            if ok_p and type(pinned) == "table" then
                for _, pin_entry in pairs(pinned) do
                    local rname = type(pin_entry) == "table" and pin_entry.recipe_name
                        or (type(pin_entry) == "string" and pin_entry or nil)
                    if rname ~= nil and not seen[rname] then
                        seen[rname] = true
                        list[#list + 1] = rname
                    end
                end
            end
        end
        return list
    end

    local function HsGetRecipeJob(hud, owner, all_recipes, gen)
        local job = hud._hs_recipe_job
        if job == nil or job.gen ~= gen then
            local ctx = HsCreateRebuildContext(owner)
            if ctx == nil then return nil end
            local keys = {}
            job = { gen = gen, ctx = ctx, pinned = HsCollectPinnedRecipeNames(hud), keys = keys,
                fast_memo = {}, recipe_iter = next, recipe_state = all_recipes, recipe_key = nil, keys_ready = false }
            hud._hs_recipe_job = job
            hud._hs_sweep_keys = keys
        end
        return job
    end

    local function HsEvalPinnedAndSlice(hud, budget_sec, max_fallback_cnt)
        local owner = hud.owner
        local inv_rep = owner ~= nil and owner.replica ~= nil and owner.replica.inventory or nil
        local all_recipes = rawget(GLOBAL, "AllRecipes")
        if inv_rep == nil or type(inv_rep.Has) ~= "function" or type(all_recipes) ~= "table" then
            return false, true
        end
        HsBindRecipeInvalidation(hud)
        local gen = hud._hs_rebuild_gen or 1
        local job = HsGetRecipeJob(hud, owner, all_recipes, gen)
        if job == nil then
            return false, true
        end
        local ctx = job.ctx
        local fn_clock = rawget(GLOBAL, "GetTimeRealSeconds")
        local clock_scale = 1.0
        if type(fn_clock) ~= "function" then
            fn_clock = rawget(GLOBAL, "GetTimeReal")
            clock_scale = 0.001
        end
        if type(fn_clock) ~= "function" then
            local os_lib = rawget(GLOBAL, "os")
            fn_clock = (type(os_lib) == "table" and type(os_lib.clock) == "function") and os_lib.clock or nil
            clock_scale = 1.0
        end
        local start_t = fn_clock ~= nil and fn_clock() or nil
        if not job.keys_ready then
            local scanned = 0
            while scanned < 64 do
                if start_t ~= nil and ((fn_clock() - start_t) * clock_scale) >= budget_sec then
                    break
                end
                local key, recipe = job.recipe_iter(job.recipe_state, job.recipe_key)
                if key == nil then
                    job.keys_ready = true
                    job.recipe_iter, job.recipe_state, job.recipe_key = nil, nil, nil
                    break
                end
                job.recipe_key = key
                scanned = scanned + 1
                if type(recipe) == "table" and recipe.name ~= nil then
                    job.keys[#job.keys + 1] = recipe.name
                end
            end
            if not job.keys_ready then
                return true, false
            end
        end
        local max_cnt = math.min(max_fallback_cnt or 8, 8)
        local restore_has = HsInstallCraftHasFastPath(owner, inv_rep, job.fast_memo)
        local done = false
        local ok, err = pcall(function()
            local gen = job.gen
            local cnt = 0
            local pinned = job.pinned
            for i = 1, #pinned do
                if cnt >= max_cnt then
                    break
                end
                if start_t ~= nil and ((fn_clock() - start_t) * clock_scale) >= budget_sec then
                    break
                end
                local rname = pinned[i]
                local entry = hud.valid_recipes and hud.valid_recipes[rname] or nil
                if entry == nil or entry._hs_gen ~= gen then
                    local r = all_recipes[rname]
                    if r ~= nil then
                        HsEvalSingleRecipe(hud, r, ctx, gen)
                        cnt = cnt + 1
                    end
                end
            end
            local keys = job.keys
            local idx = hud._hs_sweep_idx or 1
            local n_keys = #keys
            while idx <= n_keys do
                if cnt >= max_cnt then
                    break
                end
                if start_t ~= nil and ((fn_clock() - start_t) * clock_scale) >= budget_sec then
                    break
                end
                local rname = keys[idx]
                local entry = hud.valid_recipes and hud.valid_recipes[rname] or nil
                if entry == nil or entry._hs_gen ~= gen then
                    local r = all_recipes[rname]
                    if r ~= nil then
                        HsEvalSingleRecipe(hud, r, ctx, gen)
                        cnt = cnt + 1
                    end
                end
                idx = idx + 1
            end
            if idx > n_keys then
                hud._hs_sweep_idx = nil
                hud._hs_deferred_full_rebuild = false
                done = true
            else
                hud._hs_sweep_idx = idx
            end
        end)
        restore_has()
        if not ok then
            return false, true
        end
        return true, done
    end

    local function HsEnsureSingleRecipeFresh(hud, recipe_name)
        if recipe_name == nil then
            return
        end
        local is_open = type(hud.IsCraftingOpen) == "function" and hud:IsCraftingOpen()
        if not hud._hs_deferred_full_rebuild and not is_open then
            return
        end
        HsBindRecipeInvalidation(hud)
        local gen = hud._hs_rebuild_gen or 0
        local entry = hud.valid_recipes and hud.valid_recipes[recipe_name] or nil
        if entry ~= nil and entry._hs_gen == gen then
            latency_stats.craft_eval_cache_hits = latency_stats.craft_eval_cache_hits + 1
            local meta = entry.meta
            local builder = hud.owner ~= nil and hud.owner.replica ~= nil and hud.owner.replica.builder or nil
            local recipe = rawget(GLOBAL, "AllRecipes")
            recipe = type(recipe) == "table" and recipe[recipe_name] or nil
            if meta ~= nil and builder ~= nil and recipe ~= nil
                and (meta.build_state == "has_ingredients" or meta.build_state == "no_ingredients" or meta.build_state == "prototype") then
                meta.can_build = builder:HasIngredients(recipe)
                if meta.build_state ~= "prototype" then
                    meta.build_state = meta.can_build and "has_ingredients" or "no_ingredients"
                end
            end
            return
        end
        local all_recipes = rawget(GLOBAL, "AllRecipes")
        local r = type(all_recipes) == "table" and all_recipes[recipe_name] or nil
        local owner = hud.owner
        local inv_rep = owner ~= nil and owner.replica ~= nil and owner.replica.inventory or nil
        local job = type(all_recipes) == "table" and HsGetRecipeJob(hud, owner, all_recipes, gen) or nil
        local ctx = job ~= nil and job.ctx or nil
        if r == nil or inv_rep == nil or type(inv_rep.Has) ~= "function" or ctx == nil then
            return
        end
        local restore_has = HsInstallCraftHasFastPath(owner, inv_rep, job.fast_memo)
        pcall(HsEvalSingleRecipe, hud, r, ctx, gen)
        restore_has()
    end

    AddClassPostConstruct("widgets/redux/craftingmenu_hud", function(hud)
        if type(hud) ~= "table" or type(hud.RebuildRecipes) ~= "function" then
            return
        end
        local orig_RebuildRecipes = hud.RebuildRecipes
        hud.RebuildRecipes = function(self, ...)
            local owner = self.owner
            local inv_rep = owner ~= nil and owner.replica ~= nil and owner.replica.inventory or nil
            if inv_rep == nil or type(inv_rep.Has) ~= "function" then
                return orig_RebuildRecipes(self, ...)
            end

            latency_stats.craft_rebuilds = latency_stats.craft_rebuilds + 1

            local is_closed = (type(self.IsCraftingOpen) == "function") and (not self:IsCraftingOpen())
            if self._hs_recipes_initialized and not self._hs_force_full_rebuild and is_closed
                and type(self.valid_recipes) == "table" and type(rawget(GLOBAL, "AllRecipes")) == "table" then
                self._hs_rebuild_gen = (self._hs_rebuild_gen or 0) + 1
                self._hs_sweep_idx = 1
                self._hs_deferred_full_rebuild = true
                local ok_s, done = HsEvalPinnedAndSlice(self, 0.0005, 1)
                if ok_s then
                    if not done then
                        latency_stats.craft_ui_deferred = latency_stats.craft_ui_deferred + 1
                    end
                    return
                end
                self._hs_deferred_full_rebuild = false
                self._hs_sweep_idx = nil
            end

            self._hs_deferred_full_rebuild = false
            self._hs_sweep_idx = nil
            self._hs_sweep_keys = nil
            local restore_has = HsInstallCraftHasFastPath(owner, inv_rep)
            local ok, r1, r2, r3 = pcall(orig_RebuildRecipes, self, ...)
            restore_has()
            if not ok then
                GLOBAL.error(r1, 0)
            end
            self._hs_recipes_initialized = true
            local gen = (self._hs_rebuild_gen or 0) + 1
            self._hs_rebuild_gen = gen
            if type(self.valid_recipes) == "table" then
                for _, entry in pairs(self.valid_recipes) do
                    if type(entry) == "table" then
                        entry._hs_gen = gen
                    end
                end
            end
            return r1, r2, r3
        end

        if type(hud.OnUpdate) == "function" then
            local orig_OnUpdate = hud.OnUpdate
            hud.OnUpdate = function(self, dt, ...)
                orig_OnUpdate(self, dt, ...)
                if self._hs_deferred_full_rebuild and self._hs_sweep_idx ~= nil
                    and type(self.IsCraftingOpen) == "function" and not self:IsCraftingOpen() then
                    local ok_s, done = HsEvalPinnedAndSlice(self, 0.0005, 1)
                    if not ok_s then
                        self._hs_deferred_full_rebuild = false
                        self._hs_sweep_idx = nil
                        self._hs_force_full_rebuild = true
                        pcall(self.RebuildRecipes, self)
                        self._hs_force_full_rebuild = false
                    elseif done then
                        if self.pinbar ~= nil and type(self.pinbar.Refresh) == "function" then
                            pcall(self.pinbar.Refresh, self.pinbar)
                            latency_stats.craft_widget_refreshes = latency_stats.craft_widget_refreshes + 1
                        end
                        if self.craftingmenu ~= nil then
                            self.craftingmenu._hs_deferred_refresh = true
                            self.craftingmenu._hs_deferred_rebuild = true
                        end
                    end
                end
            end
        end

        if type(hud.GetRecipeState) == "function" then
            local orig_GetRecipeState = hud.GetRecipeState
            hud.GetRecipeState = function(self, recipe_name, ...)
                HsEnsureSingleRecipeFresh(self, recipe_name)
                return orig_GetRecipeState(self, recipe_name, ...)
            end
        end

        if type(hud.PopulateRecipeDetailPanel) == "function" then
            local orig_Populate = hud.PopulateRecipeDetailPanel
            hud.PopulateRecipeDetailPanel = function(self, recipe_name, skin_name, ...)
                HsEnsureSingleRecipeFresh(self, recipe_name)
                return orig_Populate(self, recipe_name, skin_name, ...)
            end
        end

        if type(hud.pinbar) == "table" and type(hud.pinbar.RefreshPinnedRecipes) == "function" then
            local pb = hud.pinbar
            local orig_RefreshPinned = pb.RefreshPinnedRecipes
            pb.RefreshPinnedRecipes = function(pb_self, ...)
                local job = hud._hs_recipe_job
                if job ~= nil then
                    job.pinned = HsCollectPinnedRecipeNames(hud)
                end
                if hud._hs_deferred_full_rebuild then
                    HsEvalPinnedAndSlice(hud, 0.0005, 16)
                end
                return orig_RefreshPinned(pb_self, ...)
            end
        end

        if type(hud.Open) == "function" then
            local orig_Open = hud.Open
            hud.Open = function(self, search, ...)
                local cm = self.craftingmenu
                if self._hs_deferred_full_rebuild then
                    if cm ~= nil then
                        cm._hs_deferred_refresh = true
                        cm._hs_deferred_rebuild = false
                        local grid = cm.recipe_grid
                        if grid ~= nil and type(grid.RefreshView) == "function" then
                            local ok_view = pcall(grid.RefreshView, grid)
                            if ok_view then
                                latency_stats.craft_widget_refreshes = latency_stats.craft_widget_refreshes + 1
                            end
                        end
                    end
                    return orig_Open(self, search, ...)
                end
                if cm ~= nil and cm._hs_deferred_refresh then
                    local need_rebuild = cm._hs_deferred_rebuild
                    local ok_ref = pcall(function()
                        if cm.sort_class == nil or cm.sort_class.Refresh == nil or not cm.sort_class:Refresh() then
                            if need_rebuild and type(cm.ApplyFilters) == "function" then
                                cm:ApplyFilters()
                            elseif cm.recipe_grid ~= nil and type(cm.recipe_grid.RefreshView) == "function" then
                                cm.recipe_grid:RefreshView()
                            end
                        end
                        if cm.details_root ~= nil and type(cm.details_root.Refresh) == "function" then
                            cm.details_root:Refresh()
                        end
                    end)
                    if ok_ref then
                        cm._hs_deferred_refresh = false
                        cm._hs_deferred_rebuild = false
                    end
                end
                return orig_Open(self, search, ...)
            end
        end
    end)

    AddClassPostConstruct("widgets/redux/craftingmenu_widget", function(cm)
        if type(cm) ~= "table" or type(cm.Refresh) ~= "function" then
            return
        end
        local orig_Refresh = cm.Refresh
        cm.Refresh = function(self, tech_tree_changed, ...)
            local is_open = self.crafting_hud ~= nil
                and type(self.crafting_hud.IsCraftingOpen) == "function"
                and self.crafting_hud:IsCraftingOpen()
            local sim = rawget(GLOBAL, "TheSim")
            local tick = is_open and sim ~= nil and type(sim.GetTick) == "function" and sim:GetTick() or nil
            if is_open and not tech_tree_changed and tick ~= nil then
                if self._hs_last_refresh_tick == tick then
                    self._hs_refresh_dirty = true
                    latency_stats.craft_ui_deferred = latency_stats.craft_ui_deferred + 1
                    return
                end
                self._hs_last_refresh_tick = tick
                self._hs_refresh_dirty = false
            end
            if self.crafting_hud ~= nil
                and type(self.crafting_hud.IsCraftingOpen) == "function"
                and not self.crafting_hud:IsCraftingOpen()
                and type(self.UpdateFilterButtons) == "function" then
                -- Keep open_menu_button prototype lightbulb & ding sound 100% live,
                -- but defer hidden ApplyFilters / recipe_grid / details_root until Open()!
                if not self.crafting_hud._hs_deferred_full_rebuild then
                    local rebuild_details_list = self:UpdateFilterButtons()
                    if rebuild_details_list then
                        self._hs_deferred_rebuild = true
                    end
                else
                    self._hs_deferred_rebuild = true
                end
                self._hs_deferred_refresh = true
                latency_stats.craft_ui_deferred = latency_stats.craft_ui_deferred + 1
                return
            end
            self._hs_deferred_refresh = false
            self._hs_deferred_rebuild = false
            latency_stats.craft_widget_refreshes = latency_stats.craft_widget_refreshes + 1
            return orig_Refresh(self, tech_tree_changed, ...)
        end
    end)
end

--------------------------------------------------------------------------------
-- 8. Native ESC -> Settings -> Graphics Integration (v2.3.0)
--    Directly revives & powers Klei's official "Refresh Rate" (刷新率) spinner
--    in BOTH Windowed and Fullscreen modes (ZERO duplicate FPS UI!), safely maps
--    Fullscreen hardware display Hz, fixes Klei's IsGraphicsDirty() refreshrate bug,
--    and adds only the 2 truly new visual toggles (Skeletal 240fps + FPS HUD)
--    into the empty right-column rows 6 & 7 below Dynamic Tree Shadows.
--------------------------------------------------------------------------------
AddClassPostConstruct("screens/redux/optionsscreen", function(self)
    if not self or not self.refreshRateSpinner or not self.options or not self.working then
        return
    end

    local opt_str = GLOBAL.STRINGS and GLOBAL.STRINGS.UI and GLOBAL.STRINGS.UI.OPTIONS
    local enabled_str = (opt_str and opt_str.ENABLED) or "Enabled"
    local disabled_str = (opt_str and opt_str.DISABLED) or "Disabled"
    local unlimited_label = L("无限制", "Unlimited", "無制限", "무제한")
    local has_dll = HasNativePlugin()

    -- Helper: read real hardware monitor refresh rates for current display/resolution
    local function GetHardwareRefreshRates(scr)
        local rates = {}
        local fe = GLOBAL.TheFrontEnd
        local gOpts = fe and fe:GetGraphicsOptions()
        if not gOpts then return rates end
        local disp = scr.working.display or 0
        local mode_idx = scr.working.mode_idx or 0
        local ok, w, h = pcall(gOpts.GetDisplayMode, gOpts, disp, mode_idx)
        if not ok or not w or not h then return rates end
        local ok_n, num = pcall(gOpts.GetNumRefreshRates, gOpts, disp, w, h)
        if not ok_n or not num then return rates end
        local seen = {}
        for i = 0, num - 1 do
            local ok_r, hz = pcall(gOpts.GetRefreshRate, gOpts, disp, w, h, i)
            if ok_r and hz and hz > 0 and not seen[hz] then
                seen[hz] = true
                rates[#rates + 1] = hz
            end
        end
        table.sort(rates)
        return rates
    end

    -- Helper: map logical target FPS (including 0=Unlimited or >panel Hz) to a guaranteed valid
    -- Windows hardware display Hz so ChangeGraphicsMode NEVER falls back to 640x480 mode 0!
    local function PickSafeHardwareHz(scr, target_fps)
        local hw = GetHardwareRefreshRates(scr)
        if #hw == 0 then
            return scr._hc_hw_refreshrate or 60
        end
        if not target_fps or target_fps <= 0 then
            return hw[#hw] -- Unlimited -> highest native monitor refresh rate
        end
        for _, hz in ipairs(hw) do
            if hz == target_fps then return hz end
        end
        for _, hz in ipairs(hw) do
            if hz >= target_fps then return hz end
        end
        return hw[#hw]
    end

    -- Helper: build unified refresh/FPS option list (real monitor Hz + standard presets + Unlimited)
    local function BuildMergedRefreshOptions(scr, active_fps)
        local set = {}
        local nums = {}
        local function add_num(v)
            if type(v) == "number" and v > 0 and not set[v] then
                set[v] = true
                nums[#nums + 1] = v
            end
        end
        for _, hz in ipairs(GetHardwareRefreshRates(scr)) do add_num(hz) end
        for _, p in ipairs({ 60, 120, 144, 165, 240, 360 }) do add_num(p) end
        if type(active_fps) == "number" and active_fps > 0 then add_num(active_fps) end
        table.sort(nums)

        local opts = {}
        for _, v in ipairs(nums) do
            opts[#opts + 1] = { text = string.format("%d", v), data = v }
        end
        opts[#opts + 1] = { text = unlimited_label, data = 0 }
        return opts
    end

    self._hc_hw_refreshrate = self.options.refreshrate or 60
    self.options.refreshrate = current_target_fps
    self.working.refreshrate = current_target_fps
    self.options.hc_skeletal = current_skeletal_tween
    self.working.hc_skeletal = current_skeletal_tween
    local init_hud_state = current_show_fps_hud and ((current_hud_mode == "detail") and 2 or 1) or 0
    self.options.hc_show_hud = init_hud_state
    self.working.hc_show_hud = init_hud_state
    self.options.hc_visual = current_visual_preset
    self.working.hc_visual = current_visual_preset

    -- Update official Refresh Rate tooltip to reflect live HyperSmooth v2.8.0 RTSS control
    if self.refreshRateSpinner.parent then
        if is_zh then
            self.refreshRateSpinner.parent.tooltip_text = has_dll
                and "由 HyperSmooth v2.8.0 零争抢 RTSS + D3D9Ex 1帧低延迟引擎实时接管：支持全屏/窗口自由切帧（60~360/无限制）"
                or "需安装配套 bin64/dinput8.dll 原生插件方可突破官方 60 帧上限与启用 RTSS 稳帧（当前仅控制全屏显示器模式）"
        else
            self.refreshRateSpinner.parent.tooltip_text = has_dll
                and "Powered live by HyperSmooth v2.8.0 RTSS Pacer + D3D9Ex 1-Frame Reflex Queue: 60-360 FPS or Unlimited."
                or "Install bin64/dinput8.dll companion plugin to unlock frame rate above 60 FPS & RTSS pacing."
        end
    end

    -- 1. Keep official refreshRateSpinner ALWAYS enabled (even in Windowed / Borderless mode!)
    local orig_UpdateResolutionsSpinner = self.UpdateResolutionsSpinner
    self.UpdateResolutionsSpinner = function(scr, ...)
        local r = orig_UpdateResolutionsSpinner(scr, ...)
        if scr.refreshRateSpinner then
            scr.refreshRateSpinner:Enable()
        end
        return r
    end

    -- 2. Populate official refreshRateSpinner with merged monitor Hz + high-FPS presets + Unlimited
    self.UpdateRefreshRatesSpinner = function(scr)
        local target = scr.working.refreshrate
        if target == nil then target = current_target_fps end
        local opts = BuildMergedRefreshOptions(scr, target)
        scr.refreshRateSpinner:SetOptions(opts)
        local selected = 1
        for idx, item in ipairs(opts) do
            if item.data == target then
                selected = idx
                break
            end
        end
        scr.refreshRateSpinner:SetSelectedIndex(selected)
        scr.working.refreshrate = opts[selected].data
    end

    -- 3. Fix Klei's IsGraphicsDirty() refreshrate bug while avoiding monitor flicker in Windowed mode
    local orig_IsGraphicsDirty = self.IsGraphicsDirty
    self.IsGraphicsDirty = function(scr, ...)
        if orig_IsGraphicsDirty(scr, ...) then
            return true
        end
        if scr.working.fullscreen then
            return PickSafeHardwareHz(scr, scr.working.refreshrate) ~= PickSafeHardwareHz(scr, scr.options.refreshrate)
        end
        return false
    end

    -- 4. Guard ChangeGraphicsMode() so 0 (Unlimited) or >panel Hz safely selects highest valid monitor Hz
    local orig_ChangeGraphicsMode = self.ChangeGraphicsMode
    self.ChangeGraphicsMode = function(scr, ...)
        local saved_fps = scr.working.refreshrate
        scr.working.refreshrate = PickSafeHardwareHz(scr, saved_fps)
        local r = orig_ChangeGraphicsMode(scr, ...)
        scr.working.refreshrate = saved_fps
        return r
    end

    -- 5. Add only the 2 truly new visual toggles into right-column empty rows 6 & 7 (below Dynamic Tree Shadows)
    local function CreateNativeGraphicsSpinner(labeltext, spinnerdata, tooltip_text)
        local templates = GetOptionsTemplates()
        local w = templates.LabelSpinner(labeltext, spinnerdata, 200, 220, 36, 5, nil, nil, -50, nil, nil, tooltip_text)
        w.bg = w:AddChild(templates.ListItemBackground(200 + 220 + 5 + 15, 36 + 5))
        w.bg:SetPosition(-40, 0)
        w.bg:MoveToBack()
        return w.spinner
    end

    local function FindGraphicsTooltipWidgets(scr)
        local root = scr.grid_graphics and scr.grid_graphics.parent
        if not root or not root.children then return nil, nil end
        local tip_txt, tip_div = nil, nil
        for child in pairs(root.children) do
            if child ~= scr.grid_graphics then
                if child.SetString and child.EnableWordWrap then
                    tip_txt = child
                elseif child.SetTexture then
                    tip_div = child
                end
            end
        end
        return tip_txt, tip_div
    end

    local function AttachTooltip(widget, tooltip, divider)
        if not widget or not tooltip then return end
        local function ongain()
            if widget.tooltip_text ~= nil then
                tooltip:SetString(widget.tooltip_text)
                if divider then divider:Show() end
            end
        end
        local function onlose()
            if widget.parent and not widget.parent.focus then
                tooltip:SetString("")
                if divider then divider:Hide() end
            end
        end
        if widget.bg then
            widget.bg.ongainfocus = ongain
            widget.bg.onlosefocus = onlose
        end
        if widget.spinner then
            widget.spinner.ongainfocusfn = ongain
            widget.spinner.onlosefocusfn = onlose
        end
    end

    local function BindPendingHighlight(spinner)
        if not spinner or not spinner.GetSelectedIndex then return end
        spinner.default_index = spinner:GetSelectedIndex()
        spinner:EnablePendingModificationBackground()
        local orig_cb = spinner.OnChanged
        spinner.OnChanged = function(sp, data)
            if orig_cb then orig_cb(sp, data) end
            spinner:SetHasModification(spinner:GetSelectedIndex() ~= spinner.default_index)
        end
    end

    local function HudValToIdx(v)
        if v == false or v == 0 or v == nil then return 1 end
        if v == 2 then return 3 end
        return 2
    end

    -- Real Klei Grid uses `.rows` (not `.num_rows`, which only FillGrid sets!).
    -- Right column has 5 stock items + 3 HyperSmooth spinners = exact 8 rows (zero overflow!).
    local grid = self.grid_graphics
    local grid_rows = grid and (grid.rows or grid.num_rows) or 0
    if grid and self.right_spinners_graphics and grid_rows > 0
        and (#self.right_spinners_graphics + 2) <= grid_rows then
        local toggle_opts = {
            { text = disabled_str, data = false },
            { text = enabled_str, data = true },
        }
        local tip_txt, tip_div = FindGraphicsTooltipWidgets(self)

        local skel_label = L("240帧骨骼/粒子补帧", "240fps Anim & VFX", "240fps 骨格/粒子補間", "240fps 애니메이션/VFX")
        local skel_tip = has_dll
            and L(
                "开启全实体骨骼、位移以及雨雪/火星/法术粒子的真 240 帧连续插值（dinput8.dll 已直连，实时生效）",
                "True 240fps interpolation across Skeletal Anims, World Positions & VFX Particles (dinput8.dll active).",
                "全エンティティ骨格・移動・雨雪/火花/魔法パーティクルの真240fps補間を有効化（dinput8.dll接続済）",
                "모든 엔티티 골격, 이동 및 비/눈/불꽃/마법 파티클의 진정한 240fps 보간 활성화 (dinput8.dll 연결됨)"
            )
            or L(
                "需安装 bin64/dinput8.dll 原生插件方可生效",
                "Requires bin64/dinput8.dll native companion plugin.",
                "bin64/dinput8.dll ネイティブプラグインの導入が必要です。",
                "bin64/dinput8.dll 네이티브 플러그인 설치가 필요합니다."
            )
        self.hcSkeletalSpinner = CreateNativeGraphicsSpinner(skel_label, toggle_opts, skel_tip)
        self.hcSkeletalSpinner.OnChanged = function(_, data)
            self.working.hc_skeletal = data
            self:UpdateMenu()
        end

        local hud_opts = {
            { text = disabled_str, data = 0 },
            { text = L("简洁模式", "Compact", "シンプル", "간단 모드"), data = 1 },
            { text = L("详细模式", "Detailed", "詳細", "상세 모드"), data = 2 },
        }
        local hud_label = L("右上角 HUD 模式", "FPS Overlay HUD", "FPS HUD 表示", "FPS 오버레이 HUD")
        local hud_tip = L(
            "在画面右上角显示简洁（帧率+延迟/丢包）或详细（含 1% Low/帧时/GL）实时状态",
            "Show compact (FPS + Ping/Loss) or detailed (1% Low / Frame ms / GL) top-right telemetry.",
            "右上にシンプル（FPS+Ping/ロス）または詳細（1% Low/フレーム時間/GL）を表示します。",
            "우측 상단에 간단(FPS+핑/손실) 또는 상세(1% Low/프레임시간/GL) 상태를 표시합니다."
        )
        self.hcHudSpinner = CreateNativeGraphicsSpinner(hud_label, hud_opts, hud_tip)
        self.hcHudSpinner.OnChanged = function(_, data)
            self.working.hc_show_hud = data
            self:UpdateMenu()
        end

        local r1 = #self.right_spinners_graphics + 1
        table.insert(self.right_spinners_graphics, self.hcSkeletalSpinner)
        grid:AddItem(self.hcSkeletalSpinner.parent, 2, r1)
        AttachTooltip(self.hcSkeletalSpinner.parent, tip_txt, tip_div)

        local r2 = #self.right_spinners_graphics + 1
        table.insert(self.right_spinners_graphics, self.hcHudSpinner)
        grid:AddItem(self.hcHudSpinner.parent, 2, r2)
        AttachTooltip(self.hcHudSpinner.parent, tip_txt, tip_div)

        self.hcSkeletalSpinner:SetSelectedIndex(self.working.hc_skeletal and 2 or 1)
        self.hcHudSpinner:SetSelectedIndex(HudValToIdx(self.working.hc_show_hud))
        BindPendingHighlight(self.hcSkeletalSpinner)
        BindPendingHighlight(self.hcHudSpinner)

        -- Right-column row 8: Player-First Visual Fidelity Preset (Default: Vanilla Pure)
        if (#self.right_spinners_graphics + 1) <= grid_rows then
            local vis_opts = is_zh and {
                { text = "原版纯净", data = 0 },
                { text = "护眼高清", data = 1 },
                { text = "官方手绘重制", data = 2 },
            } or {
                { text = "Vanilla", data = 0 },
                { text = "Eye-Care HD", data = 1 },
                { text = "Hand-Painted", data = 2 },
            }
            if EncodeCustomVisMask(custom_vis_flags) > 0 or self.working.hc_visual == 3 then
                vis_opts[#vis_opts + 1] = is_zh and { text = "自定义", data = 3 } or { text = "Custom", data = 3 }
            end
            local vis_label = is_zh and "画质增强" or "Visual Fidelity"
            local vis_tip = is_zh
                and (has_dll and "玩家优先原则：默认原版纯净，不强迫后处理；关闭后完整恢复原版。护眼高清（16×AF + 1.0×光照 + 轻度保真锐化 + 温和接地阴影，关泛光全效）；亦可在模组配置页或控制台 c_hsopt 逐项独立开关"
                             or "默认原版纯净，关闭即完整恢复原版；启用后提供轻度保真微锐化与暗夜防色带（搭配 bin64/dinput8.dll 解锁 16×AF、全分辨率光照与温和接地阴影）")
                or (has_dll and "Player-First: Vanilla Pure by default; disabling restores 100% stock visuals. Eye-Care HD works with Bloom OFF; individual toggles available in Mod Config or c_hsopt()."
                            or "Vanilla Pure by default. Eye-Care CAS + anti-banding (install bin64/dinput8.dll for 16x AF, 1.0x LightMap & Contact AO).")
            self.hcVisualSpinner = CreateNativeGraphicsSpinner(vis_label, vis_opts, vis_tip)
            self.hcVisualSpinner.OnChanged = function(_, data)
                self.working.hc_visual = data
                self:UpdateMenu()
            end
            local r3 = #self.right_spinners_graphics + 1
            table.insert(self.right_spinners_graphics, self.hcVisualSpinner)
            grid:AddItem(self.hcVisualSpinner.parent, 2, r3)
            AttachTooltip(self.hcVisualSpinner.parent, tip_txt, tip_div)
            local vidx = (self.working.hc_visual or 0) + 1
            if vidx < 1 or vidx > #vis_opts then vidx = 1 end
            self.hcVisualSpinner:SetSelectedIndex(vidx)
            BindPendingHighlight(self.hcVisualSpinner)
        end
    end

    -- 6. Sync on InitializeSpinners (handles RevertChanges cleanly)
    local orig_InitializeSpinners = self.InitializeSpinners
    self.InitializeSpinners = function(scr, first, ...)
        local r = orig_InitializeSpinners(scr, first, ...)
        if scr.refreshRateSpinner then
            scr.refreshRateSpinner:SetHasModification(false)
        end
        if scr.hcSkeletalSpinner then
            scr.hcSkeletalSpinner:SetSelectedIndex(scr.working.hc_skeletal and 2 or 1)
            scr.hcSkeletalSpinner:SetHasModification(false)
        end
        if scr.hcHudSpinner then
            scr.hcHudSpinner:SetSelectedIndex(HudValToIdx(scr.working.hc_show_hud))
            scr.hcHudSpinner:SetHasModification(false)
        end
        if scr.hcVisualSpinner then
            local opts = scr.hcVisualSpinner.options
            local max_i = (type(opts) == "table" and #opts) or 3
            local vidx = (scr.working.hc_visual or 0) + 1
            if vidx < 1 or vidx > max_i then vidx = 1 end
            scr.hcVisualSpinner:SetSelectedIndex(vidx)
            scr.hcVisualSpinner:SetHasModification(false)
        end
        return r
    end

    -- 7. Sync live engine & persist on Apply / Save
    local orig_Apply = self.Apply
    self.Apply = function(scr, ...)
        local r = orig_Apply(scr, ...)
        if scr.working.refreshrate ~= nil then
            current_target_fps = scr.working.refreshrate
        end
        if scr.working.hc_skeletal ~= nil then
            current_skeletal_tween = scr.working.hc_skeletal and true or false
        end
        if scr.working.hc_show_hud ~= nil then
            local hv = scr.working.hc_show_hud
            if type(hv) == "number" then
                current_show_fps_hud = (hv > 0)
                if hv == 2 then
                    current_hud_mode = "detail"
                elseif hv == 1 then
                    current_hud_mode = "simple"
                end
            else
                current_show_fps_hud = hv and true or false
            end
        end
        if scr.working.hc_visual ~= nil then
            if scr.working.hc_visual ~= current_visual_preset then
                visual_bench_timer = 15.0
            end
            current_visual_preset = scr.working.hc_visual
        end
        SyncToNativePlugin(true)
        return r
    end

    local orig_Save = self.Save
    self.Save = function(scr, cb, ...)
        return orig_Save(scr, function(...)
            if scr.refreshRateSpinner then
                scr.refreshRateSpinner.default_index = scr.refreshRateSpinner:GetSelectedIndex()
                scr.refreshRateSpinner:SetHasModification(false)
            end
            if scr.hcSkeletalSpinner then
                scr.hcSkeletalSpinner.default_index = scr.hcSkeletalSpinner:GetSelectedIndex()
                scr.hcSkeletalSpinner:SetHasModification(false)
            end
            if scr.hcHudSpinner then
                scr.hcHudSpinner.default_index = scr.hcHudSpinner:GetSelectedIndex()
                scr.hcHudSpinner:SetHasModification(false)
            end
            if scr.hcVisualSpinner then
                scr.hcVisualSpinner.default_index = scr.hcVisualSpinner:GetSelectedIndex()
                scr.hcVisualSpinner:SetHasModification(false)
            end
            if cb then cb(...) end
        end, ...)
    end

    -- Initialize official Refresh Rate spinner state right now (no false yellow highlight on open!)
    self:UpdateResolutionsSpinner()
    self:UpdateRefreshRatesSpinner()
    self.refreshRateSpinner.default_index = self.refreshRateSpinner:GetSelectedIndex()
    self.refreshRateSpinner:SetHasModification(false)
    self:UpdateMenu()
end)

--------------------------------------------------------------------------------
-- 9. Route B: Auto-Negotiated Opt-In 60Hz SimTick Handshake (v2.4.0)
--    100% passive on ALL vanilla/public servers (dinput8.dll unconditionally
--    resets Client SimTick to 30Hz on every VM/menu/server transition!).
--    Activates 60Hz ONLY when connected to a DST HyperCore Server v1.2.0+
--    with opt_sim_60hz enabled AND user has auto_60hz_sim = true.
--------------------------------------------------------------------------------
local active_sim_tick_hz = 30
local monotonic_clock_installed = false
local monotonic_last_dt = nil
local monotonic_base_time = 0
local monotonic_base_tick = 0
local monotonic_static_base_time = 0
local monotonic_static_base_tick = 0

local function SyncMonotonicClock(new_dt)
    if not (TheSim and TheSim.GetTick and TheSim.GetStaticTick) then
        return
    end
    local cur_tick = TheSim:GetTick()
    local cur_static_tick = TheSim:GetStaticTick()
    local prev_dt = monotonic_last_dt or new_dt
    if cur_tick >= monotonic_base_tick then
        monotonic_base_time = monotonic_base_time + (cur_tick - monotonic_base_tick) * prev_dt
    end
    monotonic_base_tick = cur_tick
    if cur_static_tick >= monotonic_static_base_tick then
        monotonic_static_base_time = monotonic_static_base_time + (cur_static_tick - monotonic_static_base_tick) * prev_dt
    end
    monotonic_static_base_tick = cur_static_tick
    monotonic_last_dt = new_dt
end

local function PrepareMonotonicClockForRateSwitch()
    if not (TheSim and TheSim.GetTick and TheSim.GetStaticTick and TheSim.GetTickTime) then
        return
    end
    local cur_dt = TheSim:GetTickTime()
    if not monotonic_clock_installed then
        local cur_tick = TheSim:GetTick()
        local cur_static_tick = TheSim:GetStaticTick()
        local orig_get_time = rawget(GLOBAL, "GetTime")
        local orig_get_static_time = rawget(GLOBAL, "GetStaticTime")
        local ok_t, cur_t = false, nil
        if type(orig_get_time) == "function" then
            ok_t, cur_t = pcall(orig_get_time)
        end
        local ok_st, cur_st = false, nil
        if type(orig_get_static_time) == "function" then
            ok_st, cur_st = pcall(orig_get_static_time)
        end
        monotonic_base_time = (ok_t and type(cur_t) == "number") and cur_t or (cur_tick * cur_dt)
        monotonic_base_tick = cur_tick
        monotonic_static_base_time = (ok_st and type(cur_st) == "number") and cur_st or (cur_static_tick * cur_dt)
        monotonic_static_base_tick = cur_static_tick
        monotonic_last_dt = cur_dt
    else
        SyncMonotonicClock(cur_dt)
    end
end

local function MonotonicGetTime()
    local dt = TheSim:GetTickTime()
    if monotonic_last_dt == nil or math.abs(dt - monotonic_last_dt) > 1e-6 then
        SyncMonotonicClock(dt)
    end
    local cur_tick = TheSim:GetTick()
    if cur_tick < monotonic_base_tick then
        monotonic_base_tick = cur_tick
        return monotonic_base_time
    end
    return monotonic_base_time + (cur_tick - monotonic_base_tick) * dt
end

local function MonotonicGetStaticTime()
    local dt = TheSim:GetTickTime()
    if monotonic_last_dt == nil or math.abs(dt - monotonic_last_dt) > 1e-6 then
        SyncMonotonicClock(dt)
    end
    local cur_static_tick = TheSim:GetStaticTick()
    if cur_static_tick < monotonic_static_base_tick then
        monotonic_static_base_tick = cur_static_tick
        return monotonic_static_base_time
    end
    return monotonic_static_base_time + (cur_static_tick - monotonic_static_base_tick) * dt
end

local function InstallMonotonicClockAfterRateSwitch()
    if not (TheSim and TheSim.GetTick and TheSim.GetStaticTick and TheSim.GetTickTime) then
        return
    end
    SyncMonotonicClock(TheSim:GetTickTime())
    if not monotonic_clock_installed then
        monotonic_clock_installed = true
        -- Override GetTime / GetStaticTime piecewise-monotonically so 30Hz <-> 60Hz switches never jump backward
        rawset(GLOBAL, "GetTime", MonotonicGetTime)
        rawset(GLOBAL, "GetStaticTime", MonotonicGetStaticTime)
    end
end

local function ResetPlayerCameraTimers()
    local player = rawget(GLOBAL, "ThePlayer")
    local comps = player and player.components or nil
    local pc = comps and comps.playercontroller or nil
    if pc ~= nil then
        pc.lastrottime = nil
        pc.lastzoomtime = nil
    end
end

local function TryActivate60HzSim(source_label)
    if not HS_CFG.AUTO_60HZ_SIM or active_sim_tick_hz == 60 then
        return
    end
    local fnSetSim = rawget(GLOBAL, "HyperSmooth_SetSimTickRate")
    if type(fnSetSim) ~= "function" then
        return
    end
    PrepareMonotonicClockForRateSwitch()
    local ok, applied = pcall(fnSetSim, 60)
    if ok and applied then
        active_sim_tick_hz = 60
        InstallMonotonicClockAfterRateSwitch()
        ResetPlayerCameraTimers()
        toast_msg = L(
            "HyperCore 60Hz 逻辑刻已开启",
            "HyperCore 60Hz SimTick ACTIVE",
            "HyperCore 60Hz ロジック刻 有効",
            "HyperCore 60Hz 틱레이트 활성화"
        )
        toast_timer = 4.0
        hud_dirty_now = true
        if GLOBAL.print then
            GLOBAL.print(string.format("[HyperSmooth v2.8.0] Auto-negotiated 60Hz SimTick via %s (GetTickTime=%.6f)",
                tostring(source_label), TheSim:GetTickTime()))
        end
    end
end

local function TryRestore30HzSim(source_label)
    local fnSetSim = rawget(GLOBAL, "HyperSmooth_SetSimTickRate")
    if type(fnSetSim) ~= "function" then
        return false
    end
    PrepareMonotonicClockForRateSwitch()
    local ok, applied = pcall(fnSetSim, 30)
    if ok and applied then
        active_sim_tick_hz = 30
        if monotonic_clock_installed then
            SyncMonotonicClock(TheSim:GetTickTime())
        end
        ResetPlayerCameraTimers()
        toast_msg = L(
            "已恢复 30Hz 原版逻辑刻",
            "HyperCore 30Hz Vanilla SimTick RESTORED",
            "30Hz バニラロジック刻に復元",
            "30Hz 바닐라 틱레이트 복원됨"
        )
        toast_timer = 3.0
        hud_dirty_now = true
        if GLOBAL.print then
            GLOBAL.print(string.format("[HyperSmooth v2.8.0] Restored 30Hz SimTick via %s (GetTickTime=%.6f)",
                tostring(source_label), TheSim:GetTickTime()))
        end
        return true
    end
    if GLOBAL.print then
        GLOBAL.print(string.format("[HyperSmooth v2.4.0] WARNING: Failed restoring 30Hz SimTick via %s (ok=%s applied=%s)",
            tostring(source_label), tostring(ok), tostring(applied)))
    end
    return false
end

-- Channel 1: ClientModRPC("HyperCoreProto", "SimTickRate") without duplicating slot id if co-loaded
local function OnSimTickRateRpc(hz)
    if hz == 60 then
        TryActivate60HzSim("ClientModRPC")
    elseif hz == 30 then
        TryRestore30HzSim("ClientModRPC")
    end
end
if type(AddClientModRPCHandler) == "function" then
    -- NOTE: Klei's GetClientModRPC(ns, name) does NOT nil-check CLIENT_MOD_RPC[ns]!
    -- Always inspect GLOBAL.CLIENT_MOD_RPC directly before registering.
    local rpc_tbl = rawget(GLOBAL, "CLIENT_MOD_RPC")
    local rpc_ns = type(rpc_tbl) == "table" and rpc_tbl["HyperCoreProto"] or nil
    local existing_rpc = type(rpc_ns) == "table" and rpc_ns["SimTickRate"] or nil
    if existing_rpc == nil then
        AddClientModRPCHandler("HyperCoreProto", "SimTickRate", OnSimTickRateRpc)
    else
        local handlers_tbl = rawget(GLOBAL, "CLIENT_MOD_RPC_HANDLERS")
        local handlers_ns = type(handlers_tbl) == "table" and handlers_tbl["HyperCoreProto"] or nil
        if type(handlers_ns) == "table" and existing_rpc.id ~= nil then
            local prev_fn = handlers_ns[existing_rpc.id]
            handlers_ns[existing_rpc.id] = function(hz, ...)
                if type(prev_fn) == "function" then pcall(prev_fn, hz, ...) end
                OnSimTickRateRpc(hz)
            end
        end
    end
end

-- Channel 2: Replicated "hypercore_sim60" tag on world_network prefabs (zero RPC dependency!)
for _, net_prefab in ipairs({ "forest_network", "cave_network", "lavaarena_network", "quagmire_network" }) do
    AddPrefabPostInit(net_prefab, function(inst)
        if not HS_CFG.AUTO_60HZ_SIM then return end
        if inst and inst.HasTag and inst:HasTag("hypercore_sim60") then
            TryActivate60HzSim("WorldNetTag")
        elseif inst and inst.DoTaskInTime then
            inst:DoTaskInTime(0.25, function(net_inst)
                if net_inst and net_inst:IsValid() and net_inst:HasTag("hypercore_sim60") then
                    TryActivate60HzSim("WorldNetTag")
                end
            end)
        end
    end)
end

local function BroadcastLocalHost60Hz(w, hz)
    if w == nil or not w.ismastersim then return end
    if hz == 60 then
        if w.AddTag then w:AddTag("hypercore_sim60") end
        if w.net ~= nil and w.net.AddTag then w.net:AddTag("hypercore_sim60") end
    else
        if w.RemoveTag then w:RemoveTag("hypercore_sim60") end
        if w.net ~= nil and w.net.RemoveTag then w.net:RemoveTag("hypercore_sim60") end
    end
    local fnSend = rawget(GLOBAL, "SendModRPCToClient")
    local fnGetRpc = rawget(GLOBAL, "GetClientModRPC")
    local rpc_tbl = rawget(GLOBAL, "CLIENT_MOD_RPC")
    local rpc_ns = type(rpc_tbl) == "table" and rpc_tbl["HyperCoreProto"] or nil
    if type(fnSend) == "function" and type(fnGetRpc) == "function" and type(rpc_ns) == "table" and rpc_ns["SimTickRate"] ~= nil then
        local rpc = fnGetRpc("HyperCoreProto", "SimTickRate")
        local players = rawget(GLOBAL, "AllPlayers")
        if type(players) == "table" then
            for i = 1, #players do
                local pl = players[i]
                if pl ~= nil and pl.userid ~= nil then
                    pcall(fnSend, rpc, pl.userid, hz)
                end
            end
        end
    end
end

local function IsInProcessLocalHostWorld()
    local w = GLOBAL.TheWorld
    if w == nil or w.ismastersim ~= true then
        return false
    end
    local fnIsLocal = rawget(GLOBAL, "HyperSmooth_IsInProcessLocalHost")
    if type(fnIsLocal) ~= "function" then
        return false
    end
    local ok, is_local = pcall(fnIsLocal)
    return ok and (is_local == true)
end

local function TryActivateLocalHost60Hz(mode_override)
    local mode = mode_override or HS_CFG.LOCAL_HOST_60HZ
    if mode == "off" or active_sim_tick_hz == 60 then
        return false
    end
    if not IsInProcessLocalHostWorld() then
        return false
    end
    local net = rawget(GLOBAL, "TheNet")
    local max_players = 1
    if net ~= nil and type(net.GetServerMaxPlayers) == "function" then
        local ok_mp, mp = pcall(net.GetServerMaxPlayers, net)
        if ok_mp and type(mp) == "number" and mp > 0 then
            max_players = mp
        end
    end
    if mode == "solo" and max_players > 1 then
        -- Safety invariant: in 'solo' mode, never flip multi-player local hosts unless user picked 'host'
        return false
    end
    local prev_auto = HS_CFG.AUTO_60HZ_SIM
    HS_CFG.AUTO_60HZ_SIM = true
    TryActivate60HzSim("LocalHost60Hz:" .. tostring(mode))
    HS_CFG.AUTO_60HZ_SIM = prev_auto
    if active_sim_tick_hz == 60 then
        local w = GLOBAL.TheWorld
        if mode == "host" and w ~= nil then
            BroadcastLocalHost60Hz(w, 60)
            if not w._hs_local60_listener and type(w.ListenForEvent) == "function" then
                w._hs_local60_listener = true
                w:ListenForEvent("ms_playerjoined", function(_, pl)
                    if active_sim_tick_hz == 60 and pl ~= nil and pl.userid ~= nil then
                        local fnSend = rawget(GLOBAL, "SendModRPCToClient")
                        local fnGetRpc = rawget(GLOBAL, "GetClientModRPC")
                        local rpc_tbl = rawget(GLOBAL, "CLIENT_MOD_RPC")
                        local rpc_ns = type(rpc_tbl) == "table" and rpc_tbl["HyperCoreProto"] or nil
                        if type(fnSend) == "function" and type(fnGetRpc) == "function" and type(rpc_ns) == "table" and rpc_ns["SimTickRate"] ~= nil then
                            pcall(fnSend, fnGetRpc("HyperCoreProto", "SimTickRate"), pl.userid, 60)
                        end
                    end
                end)
            end
        end
        return true
    end
    return false
end

AddSimPostInit(function()
    local w = GLOBAL.TheWorld
    if w ~= nil then
        if HS_CFG.AUTO_60HZ_SIM and ((w.HasTag and w:HasTag("hypercore_sim60")) or (w.net and w.net.HasTag and w.net:HasTag("hypercore_sim60"))) then
            TryActivate60HzSim("SimPostInit")
        elseif HS_CFG.LOCAL_HOST_60HZ == "solo" or HS_CFG.LOCAL_HOST_60HZ == "host" then
            TryActivateLocalHost60Hz(HS_CFG.LOCAL_HOST_60HZ)
        end
    end
end)

-- Live console toggle for in-process No-Caves Local Host true 60Hz <-> 30Hz testing
rawset(GLOBAL, "c_hs60", function(enable_flag)
    local ui_zh = ResolveUiIsZh()
    if not IsInProcessLocalHostWorld() then
        GLOBAL.print(ui_zh
            and "[HyperSmooth] c_hs60() 仅限本机单进程无洞穴自建档使用；联机公共服/独立服由服务端自动安全协商（防与服务端不同步）。"
            or "[HyperSmooth] c_hs60() only applies to in-process No-Caves local hosts; dedicated/public servers stay strictly server-negotiated.")
        return false
    end
    local want60 = (enable_flag == nil) and (active_sim_tick_hz ~= 60) or (enable_flag == true or enable_flag == 60 or enable_flag == 1)
    if want60 then
        local ok = TryActivateLocalHost60Hz("host")
        GLOBAL.print(string.format("[HyperSmooth] LocalHost SimTick -> %dHz (ok=%s)", active_sim_tick_hz, tostring(ok)))
        return ok
    else
        local ok = TryRestore30HzSim("Console:c_hs60")
        if ok and GLOBAL.TheWorld ~= nil then
            BroadcastLocalHost60Hz(GLOBAL.TheWorld, 30)
        end
        GLOBAL.print(string.format("[HyperSmooth] LocalHost SimTick -> %dHz (ok=%s)", active_sim_tick_hz, tostring(ok)))
        return ok
    end
end)

--------------------------------------------------------------------------------
-- 9b. 240Hz Immediate WASD RPC Dispatch (Lag Compensation OFF Zero-Wait Input)
--     Vanilla PlayerController:DoDirectWalking only polls WASD inside OnUpdate
--     (once per SimTick: 0-33.3ms stall on 30Hz servers, 0-16.7ms on 60Hz).
--     When Lag Comp is OFF (self.locomotor == nil on remote client), dispatching
--     RemoteDirectWalking / RemoteStopWalking directly on the 240Hz OnControl
--     edge cuts 8-33ms of input wait with ZERO duplicate RPCs (self.remote_vector
--     deduplicates) and 100% vanilla-server compatibility.
--------------------------------------------------------------------------------
if type(AddComponentPostInit) == "function" then
    AddComponentPostInit("playercontroller", function(pc)
        if type(pc) ~= "table" or type(pc.OnControl) ~= "function" then
            return
        end
        local MOVE_UP    = rawget(GLOBAL, "CONTROL_MOVE_UP")
        local MOVE_DOWN  = rawget(GLOBAL, "CONTROL_MOVE_DOWN")
        local MOVE_LEFT  = rawget(GLOBAL, "CONTROL_MOVE_LEFT")
        local MOVE_RIGHT = rawget(GLOBAL, "CONTROL_MOVE_RIGHT")
        local CTRL_ATK   = rawget(GLOBAL, "CONTROL_CONTROLLER_ATTACK")
        if not (MOVE_UP and MOVE_DOWN and MOVE_LEFT and MOVE_RIGHT) then
            return
        end

        local orig_OnControl = pc.OnControl
        pc.OnControl = function(self, control, down, analog, ...)
            local ret
            -- Guard against vanilla playercontroller.lua:677 crash (`self.inst.replica.inventory` nil during shard hop / mod transforms)
            if self ~= nil and self.inst ~= nil and self.inst.replica ~= nil and self.inst.replica.inventory ~= nil then
                ret = orig_OnControl(self, control, down, analog, ...)
            elseif self ~= nil and self.inst ~= nil then
                local ok, r = GLOBAL.pcall(orig_OnControl, self, control, down, analog, ...)
                if ok then ret = r end
            end
            if ret == true or not current_low_latency then
                return ret
            end
            if control ~= MOVE_UP and control ~= MOVE_DOWN and control ~= MOVE_LEFT and control ~= MOVE_RIGHT then
                return ret
            end
            -- Strictly remote client with Lag Compensation OFF (locomotor == nil)
            if self.ismastersim or self.locomotor ~= nil then
                return ret
            end
            if (GLOBAL.IsPaused and GLOBAL.IsPaused()) or self.handler == nil then
                return ret
            end
            local inst = self.inst
            if inst == nil or inst ~= GLOBAL.ThePlayer or (inst.IsValid and not inst:IsValid()) then
                return ret
            end
            -- Preserve full analog stick precision for gamepads (handled natively in OnUpdate)
            if TheInput.ControllerAttached and TheInput:ControllerAttached() then
                return ret
            end
            local isenabled, ishudblocking = false, false
            if self.IsEnabled then
                isenabled, ishudblocking = self:IsEnabled()
            end
            if not isenabled and not ishudblocking then
                return ret
            end
            if self.dragwalking or self.draggingonground then
                return ret
            end
            if self.IsLocalOrRemoteHopping and self:IsLocalOrRemoteHopping() then
                return ret
            end
            local bcu = inst.components and inst.components.boatcannonuser or nil
            if (bcu ~= nil and bcu.GetCannon and bcu:GetCannon() ~= nil)
                or (inst.HasTag and (inst:HasTag("steeringboat") or inst:HasTag("rotatingboat"))) then
                return ret
            end

            local trigVal = (type(analog) == "number" and analog) or (down and 1 or 0)
            local vR = (control == MOVE_RIGHT) and trigVal or (TheInput:GetAnalogControlValue(MOVE_RIGHT) or 0)
            local vL = (control == MOVE_LEFT)  and trigVal or (TheInput:GetAnalogControlValue(MOVE_LEFT) or 0)
            local vU = (control == MOVE_UP)    and trigVal or (TheInput:GetAnalogControlValue(MOVE_UP) or 0)
            local vD = (control == MOVE_DOWN)  and trigVal or (TheInput:GetAnalogControlValue(MOVE_DOWN) or 0)
            local xdir = vR - vL
            local ydir = vU - vD
            local deadzone = (GLOBAL.TUNING and GLOBAL.TUNING.CONTROLLER_DEADZONE_RADIUS) or 0.3

            if math.abs(xdir) >= deadzone or math.abs(ydir) >= deadzone then
                if self.IsBusy and self:IsBusy() then
                    return ret
                end
                if self.controller_attack_override ~= nil then
                    return ret
                end
                if CTRL_ATK and inst.sg ~= nil and inst.sg:HasStateTag("attack") and self:IsControlPressed(CTRL_ATK) then
                    return ret
                end
                local cam = GLOBAL.TheCamera
                if cam and cam.GetRightVec and cam.GetDownVec and type(self.RemoteDirectWalking) == "function" then
                    local dir = (cam:GetRightVec() * xdir - cam:GetDownVec() * ydir):GetNormalized()
                    if dir.x == dir.x and dir.z == dir.z then
                        -- Exact vanilla DoDirectWalking directional check (playercontroller.lua:L4325-L4343):
                        -- protect late key-release on SAME direction, but NEVER stall a NEW walk-cancel dodge direction!
                        local recent = self.recent_bufferedaction
                        if recent ~= nil and recent.act ~= nil then
                            local cur_ba = inst.GetBufferedAction and inst:GetBufferedAction() or nil
                            if cur_ba ~= nil and recent.act == cur_ba
                                and type(recent.x) == "number" and type(recent.z) == "number"
                                and math.abs(recent.x - dir.x) < 1e-4 and math.abs(recent.z - dir.z) < 1e-4 then
                                return ret
                            end
                            recent.act = nil
                            latency_stats.walk_cancels = latency_stats.walk_cancels + 1
                        end
                        if inst.ClearBufferedAction then inst:ClearBufferedAction() end
                        if self.CooldownRemoteController then self:CooldownRemoteController() end
                        if not self.directwalking then
                            self.time_direct_walking = 0
                            self.directwalking = true
                            self.dragwalking = false
                            self.predictwalking = false
                        end
                        self:RemoteDirectWalking(dir.x, dir.z)
                        latency_stats.wasd_instant_rpcs = latency_stats.wasd_instant_rpcs + 1
                    end
                end
            elseif self.directwalking and type(self.RemoteStopWalking) == "function" then
                if self.recent_bufferedaction ~= nil then
                    self.recent_bufferedaction.act = nil
                end
                self.directwalking = false
                self.dragwalking = false
                self.predictwalking = false
                if self.CooldownRemoteController then self:CooldownRemoteController() end
                self:RemoteStopWalking()
                latency_stats.wasd_instant_rpcs = latency_stats.wasd_instant_rpcs + 1
            end
            return ret
        end

        -- 9c. [v2.6.0 Pillar 2] 240Hz Fresh Flick-Click & Modifier-Click Action Resolution (0-33.3ms Stale Fix)
        --     Vanilla PlayerController:OnUpdate refreshes self.LMBaction / self.RMBaction ONLY at 30Hz.
        --     When a player flicks the mouse onto a target OR presses Ctrl/Shift/Alt (e.g. Ctrl+LMB Force Attack)
        --     and clicks within <33ms, OnLeftClick / OnRightClick reads stale LMBaction/RMBaction -> missed
        --     attack/pickup or accidental WALKTO into boss!
        --     Refreshing DoGetMouseActions() right on click-down ONLY when cursor, hover, or control modifiers
        --     changed since last OnUpdate eliminates up to 33.3ms of flick/modifier misses with zero duplicate
        --     RPCs and 100% compatibility with public servers, ActionQueue, Geometric Placement & ShowMe/Insight.
        if type(pc.OnLeftClick) == "function" and type(pc.OnRightClick) == "function" then
            local last_upd_mx, last_upd_my, last_upd_hover, last_upd_mods, last_upd_active_item = nil, nil, nil, nil, nil

            if type(pc.OnUpdate) == "function" then
                local orig_OnUpdate = pc.OnUpdate
                pc.OnUpdate = function(self, dt, ...)
                    local r = orig_OnUpdate(self, dt, ...)
                    if current_low_latency and self.inst == GLOBAL.ThePlayer and TheSim and TheSim.GetPosition then
                        last_upd_mx, last_upd_my = TheSim:GetPosition()
                        last_upd_hover = TheInput and TheInput.GetWorldEntityUnderMouse and TheInput:GetWorldEntityUnderMouse() or nil
                        last_upd_mods = type(self.EncodeControlMods) == "function" and self:EncodeControlMods() or nil
                        local inv_rep = self.inst.replica and self.inst.replica.inventory or nil
                        last_upd_active_item = inv_rep and type(inv_rep.GetActiveItem) == "function" and inv_rep:GetActiveItem() or nil
                    end
                    return r
                end
            end

            local refresh_click_guard = false
            local function RefreshFreshClickActions(self, is_left)
                if refresh_click_guard then return end
                if not current_low_latency then return end
                if not (self.UsingMouse and self:UsingMouse()) then return end
                if (GLOBAL.IsPaused and GLOBAL.IsPaused()) or self.handler == nil then return end
                local inst = self.inst
                if inst == nil or inst ~= GLOBAL.ThePlayer or (inst.IsValid and not inst:IsValid()) then return end
                local aq = inst.components and inst.components.actionqueuer or nil
                if aq ~= nil and aq.selection_thread ~= nil then return end
                if not (self.IsEnabled and self:IsEnabled()) then return end
                if inst.IsActionsVisible and not inst:IsActionsVisible() then return end
                if self.placer_recipe ~= nil then return end
                if not is_left and self.deployplacer ~= nil then return end
                if self.IsAOETargeting and self:IsAOETargeting() then return end
                if TheInput.ControllerAttached and TheInput:ControllerAttached() then return end
                if TheInput.GetHUDEntityUnderMouse and TheInput:GetHUDEntityUnderMouse() ~= nil then return end
                local picker = inst.components and inst.components.playeractionpicker or nil
                if picker == nil or type(picker.DoGetMouseActions) ~= "function" then return end

                local mx, my = nil, nil
                if TheSim and TheSim.GetPosition then
                    mx, my = TheSim:GetPosition()
                end
                local need_input_scan = (mx ~= nil and (mx ~= last_upd_mx or my ~= last_upd_my))
                    or (TheInput.hoverinst == nil and last_upd_hover ~= nil)
                if need_input_scan then
                    refresh_click_guard = true
                    if TheInput._hs_ForceFreshInputUpdate then
                        pcall(TheInput._hs_ForceFreshInputUpdate, TheInput)
                    elseif TheInput.OnUpdate then
                        pcall(TheInput.OnUpdate, TheInput)
                    end
                    refresh_click_guard = false
                    if TheInput.GetHUDEntityUnderMouse and TheInput:GetHUDEntityUnderMouse() ~= nil then
                        return
                    end
                end
                local cur_hover = TheInput.GetWorldEntityUnderMouse and TheInput:GetWorldEntityUnderMouse() or nil
                local cur_mods = type(self.EncodeControlMods) == "function" and self:EncodeControlMods() or nil
                local inv_rep = inst.replica and inst.replica.inventory or nil
                local cur_active_item = inv_rep and type(inv_rep.GetActiveItem) == "function" and inv_rep:GetActiveItem() or nil
                local mods_changed = (cur_mods ~= last_upd_mods)
                if mx ~= last_upd_mx or my ~= last_upd_my or cur_hover ~= last_upd_hover or mods_changed or cur_active_item ~= last_upd_active_item then
                    local prev_act = is_left and self.LMBaction or self.RMBaction
                    local new_lmb, new_rmb = picker:DoGetMouseActions()
                    self.LMBaction, self.RMBaction = new_lmb, new_rmb
                    last_upd_mx, last_upd_my, last_upd_hover, last_upd_mods, last_upd_active_item = mx, my, cur_hover, cur_mods, cur_active_item
                    latency_stats.flick_refreshes = latency_stats.flick_refreshes + 1
                    local next_act = is_left and new_lmb or new_rmb
                    local prev_code = prev_act and prev_act.action
                    local next_code = next_act and next_act.action
                    local prev_tgt  = prev_act and prev_act.target
                    local next_tgt  = next_act and next_act.target
                    if prev_code ~= next_code or prev_tgt ~= next_tgt then
                        latency_stats.flick_rescues = latency_stats.flick_rescues + 1
                        if mods_changed then
                            latency_stats.mod_click_rescues = latency_stats.mod_click_rescues + 1
                        end
                    end
                end
            end

            local orig_OnLeftClick = pc.OnLeftClick
            pc.OnLeftClick = function(self, down, ...)
                if down then
                    RefreshFreshClickActions(self, true)
                end
                return orig_OnLeftClick(self, down, ...)
            end

            local orig_OnRightClick = pc.OnRightClick
            pc.OnRightClick = function(self, down, ...)
                if down then
                    RefreshFreshClickActions(self, false)
                end
                return orig_OnRightClick(self, down, ...)
            end
        end
    end)
end

--------------------------------------------------------------------------------
-- 9d. Client & Local Host Auto-Save Freeze Killer (C++ FastDataDumper Bridge)
--     Activates on BOTH solo hosts and dedicated-server clients whenever
--     HyperCore Server's HyperCore_FastDump is not present (zero double-hooking!).
--     100% vanilla save format with automatic fallback on any edge case.
--------------------------------------------------------------------------------
AddSimPostInit(function()
    if type(rawget(GLOBAL, "HyperCore_FastDump")) == "function" then
        return
    end
    local native_dump = rawget(GLOBAL, "HyperSmooth_FastDump")
    local orig_dumper = rawget(GLOBAL, "DataDumper")
    if type(native_dump) ~= "function" or type(orig_dumper) ~= "function" then
        return
    end
    if rawget(GLOBAL, "_HS_FastDumperBridged") then
        return
    end
    rawset(GLOBAL, "_HS_FastDumperBridged", true)
    rawset(GLOBAL, "DataDumper", function(value, varname, fastmode, ident)
        if fastmode and ident == nil then
            local dumped, err = native_dump(value, varname)
            if dumped ~= nil then
                latency_stats.host_fastdumps = latency_stats.host_fastdumps + 1
                return dumped
            end
            if err == "buffer_limit_exceeded" or err == "corrupt_number" then
                if GLOBAL.print then
                    GLOBAL.print("[HyperSmooth FastDataDumper] Refusing unsafe vanilla fallback: " .. tostring(err))
                end
                GLOBAL.error("[HyperSmooth FastDataDumper] Aborted unsafe serialization (" .. tostring(err) .. ")", 2)
            elseif err == "cycle_detected" or err == "node_limit_exceeded" or err == "depth_limit" or err == "stack_limit" then
                if GLOBAL.print then
                    GLOBAL.print("[HyperSmooth FastDataDumper] Safety limit (" .. tostring(err) .. "); downgrading to cycle-safe slow DataDumper")
                end
                return orig_dumper(value, varname, false, ident)
            end
        end
        return orig_dumper(value, varname, fastmode, ident)
    end)
end)

--------------------------------------------------------------------------------
-- 9e. C++ FastJson Bridge (json.encode / json.encode_compliant / json.decode)
--------------------------------------------------------------------------------
do
    local json_mod = rawget(GLOBAL, "json")
    if type(json_mod) ~= "table" and type(GLOBAL.require) == "function" then
        local ok_j, m_j = pcall(GLOBAL.require, "json")
        if ok_j and type(m_j) == "table" then
            json_mod = m_j
        end
    end
    local fnEnc = rawget(GLOBAL, "HyperCore_FastJsonEncode") or rawget(GLOBAL, "HyperSmooth_FastJsonEncode")
    local fnDec = rawget(GLOBAL, "HyperCore_FastJsonDecode") or rawget(GLOBAL, "HyperSmooth_FastJsonDecode")
    if type(json_mod) == "table" and not json_mod._hs_fastjson_bridged and
       type(fnEnc) == "function" and type(fnDec) == "function" then
        json_mod._hs_fastjson_bridged = true
        local orig_encode = json_mod.encode
        local orig_encode_comp = json_mod.encode_compliant
        local orig_decode = json_mod.decode
        if type(orig_encode) == "function" then
            json_mod.encode = function(v)
                local res = fnEnc(v, false)
                if res ~= nil then
                    return res
                end
                return orig_encode(v)
            end
        end
        if type(orig_encode_comp) == "function" then
            json_mod.encode_compliant = function(v)
                local res = fnEnc(v, true)
                if res ~= nil then
                    return res
                end
                return orig_encode_comp(v)
            end
        end
        if type(orig_decode) == "function" then
            json_mod.decode = function(s, startPos)
                if (startPos == nil or startPos == 1) and type(s) == "string" then
                    local ok, val, nextPos = fnDec(s)
                    if ok then
                        return val, nextPos
                    end
                end
                return orig_decode(s, startPos)
            end
        end
    end
end

-- SpawnPrefabFromSim collects the global post-init callbacks for every entity.
-- Keep Klei's callback collection and error handling, but resolve mod names in one pass.
AddSimPostInit(function()
    local manager = rawget(GLOBAL, "ModManager")
    local dbg = rawget(GLOBAL, "debug")
    if not manager or not dbg or type(dbg.getinfo) ~= "function" then return end
    local collect, get_mod = manager.GetPostInitFns, manager.GetMod
    local function from_mods_lua(fn)
        if type(fn) ~= "function" then return false end
        local src = dbg.getinfo(fn, "S").source
        if type(src) ~= "string" then return false end
        local path = src:gsub("\\", "/")
        return path == "scripts/mods.lua" or path == "@scripts/mods.lua"
    end
    if not from_mods_lua(collect) or not from_mods_lua(get_mod) then return end

    local function indexed_get_mod(view, name)
        return view.by_name[name]
    end
    local inherit_manager = { __index = manager }
    manager.GetPostInitFns = function(self, kind, id, ...)
        if self ~= manager or kind ~= "PrefabPostInitAny" or id ~= nil or self.GetMod ~= get_mod
            or #self.enabledmods < 12 then
            return collect(self, kind, id, ...)
        end
        local by_name = {}
        for _, mod in ipairs(self.mods) do
            local name = mod.modname
            if name ~= nil and by_name[name] == nil then by_name[name] = mod end
        end
        local view = setmetatable({ by_name = by_name, GetMod = indexed_get_mod }, inherit_manager)
        return collect(view, kind, id, ...)
    end
end)

--------------------------------------------------------------------------------
-- 9f. Zero-Alloc EntityScript:PushEvent_Internal & Unrolled HasTags / HasOneOfTags
--------------------------------------------------------------------------------
do
    local EntityScript = rawget(GLOBAL, "EntityScript")
    if type(EntityScript) ~= "table" and type(GLOBAL.require) == "function" then
        local ok_es, es_mod = pcall(GLOBAL.require, "entityscript")
        if ok_es and type(es_mod) == "table" then
            EntityScript = es_mod
        end
    end
    if type(EntityScript) == "table" then
        local _dbg_getinfo_es = (type(GLOBAL.debug) == "table" and type(GLOBAL.debug.getinfo) == "function") and GLOBAL.debug.getinfo or nil
        local function CanReplaceEntityScriptFn(fn)
            if fn == nil then
                return true
            end
            if type(fn) ~= "function" then
                return false
            end
            if _dbg_getinfo_es == nil then
                return true
            end
            local info = _dbg_getinfo_es(fn, "S")
            local src = info ~= nil and info.source or nil
            return type(src) ~= "string" or src:find("entityscript%.lua") ~= nil
        end

        if not EntityScript._hs_fast_pushevent and type(EntityScript.PushEvent_Internal) == "function" and
           CanReplaceEntityScriptFn(EntityScript.PushEvent_Internal) then
            EntityScript._hs_fast_pushevent = true
            local pe_pool = {}
            local pe_pool_n = 0
            local function AcquireScratch()
                if pe_pool_n > 0 then
                    local t = pe_pool[pe_pool_n]
                    pe_pool[pe_pool_n] = nil
                    pe_pool_n = pe_pool_n - 1
                    return t
                end
                return {}
            end
            local function ReleaseScratch(t, n)
                for i = n, 1, -1 do
                    t[i] = nil
                end
                if pe_pool_n < 16 then
                    pe_pool_n = pe_pool_n + 1
                    pe_pool[pe_pool_n] = t
                end
            end

            function EntityScript:PushEvent_Internal(event, data, immediate)
                if self.event_listeners then
                    local listeners = self.event_listeners[event]
                    if listeners then
                        local first_ent, first_fns = next(listeners)
                        if first_ent ~= nil then
                            if next(listeners, first_ent) == nil then
                                local n1 = #first_fns
                                if n1 == 1 then
                                    first_fns[1](self, data)
                                elseif n1 > 1 then
                                    local tocall = AcquireScratch()
                                    for i = 1, n1 do
                                        tocall[i] = first_fns[i]
                                    end
                                    for i = 1, n1 do
                                        tocall[i](self, data)
                                    end
                                    ReleaseScratch(tocall, n1)
                                end
                            else
                                local tocall = AcquireScratch()
                                local n = 0
                                for _, fns in pairs(listeners) do
                                    for i = 1, #fns do
                                        n = n + 1
                                        tocall[n] = fns[i]
                                    end
                                end
                                for i = 1, n do
                                    tocall[i](self, data)
                                end
                                ReleaseScratch(tocall, n)
                            end
                        end
                    end
                end

                if self.sg then
                    if immediate then
                        self.sg:HandleEvent(event, data)
                    else
                        local sgm = rawget(GLOBAL, "SGManager")
                        if self.sg:IsListeningForEvent(event) and sgm and sgm:OnPushEvent(self.sg) then
                            self.sg:PushEvent(event, data)
                        end
                    end
                end

                if self.brain then
                    self.brain:PushEvent(event, data)
                end
            end
        end

        if rawget(GLOBAL, "BRANCH") ~= "dev" then
            local _unpack = rawget(GLOBAL, "unpack") or unpack

            if not EntityScript._hs_fast_hastags and CanReplaceEntityScriptFn(EntityScript.HasTags) then
                EntityScript._hs_fast_hastags = true
                function EntityScript:HasTags(t1, ...)
                    if t1 == nil then
                        return self.entity:HasAllTags(...)
                    elseif type(t1) == "table" then
                        local a, b, c = t1[1], t1[2], t1[3]
                        if a == nil then
                            return self.entity:HasAllTags()
                        elseif b == nil then
                            return self.entity:HasTag(a)
                        elseif c == nil then
                            return self.entity:HasAllTags(a, b)
                        elseif t1[4] == nil then
                            return self.entity:HasAllTags(a, b, c)
                        else
                            return self.entity:HasAllTags(_unpack(t1))
                        end
                    end
                    return self.entity:HasAllTags(t1, ...)
                end
                EntityScript.HasAllTags = EntityScript.HasTags
            end

            if not EntityScript._hs_fast_hasoneoftags and CanReplaceEntityScriptFn(EntityScript.HasOneOfTags) then
                EntityScript._hs_fast_hasoneoftags = true
                function EntityScript:HasOneOfTags(t1, ...)
                    if t1 == nil then
                        return self.entity:HasAnyTag(...)
                    elseif type(t1) == "table" then
                        local a, b, c = t1[1], t1[2], t1[3]
                        if a == nil then
                            return self.entity:HasAnyTag()
                        elseif b == nil then
                            return self.entity:HasTag(a)
                        elseif c == nil then
                            return self.entity:HasAnyTag(a, b)
                        elseif t1[4] == nil then
                            return self.entity:HasAnyTag(a, b, c)
                        else
                            return self.entity:HasAnyTag(_unpack(t1))
                        end
                    end
                    return self.entity:HasAnyTag(t1, ...)
                end
                EntityScript.HasAnyTag = EntityScript.HasOneOfTags
            end
        end
    end
end

--------------------------------------------------------------------------------
-- 9g. On-Demand Lua Instruction Hotspot Profiler: c_hsprof(sec) + Live Culprit State
--------------------------------------------------------------------------------
local HS_PROF_STATE = { running = false, elapsed = 0, total = 0, top_mods = {}, top_lines = {} }

do
    local prof_active = false
    local function ClassifyProfSource(src)
        if type(src) ~= "string" then return "Vanilla/Core" end
        local wid = string.match(src, "workshop%-(%d+)")
        if wid then
            local key = "workshop-" .. wid
            local kmi = rawget(GLOBAL, "KnownModIndex")
            if type(kmi) == "table" and type(kmi.GetModInfo) == "function" then
                local ok_i, info = pcall(kmi.GetModInfo, kmi, key)
                if ok_i and type(info) == "table" and type(info.name) == "string" and #info.name > 0 then
                    local nm = info.name
                    if #nm > 24 then nm = string.sub(nm, 1, 24) .. ".." end
                    return nm .. " (" .. wid .. ")"
                end
            end
            return key
        end
        if string.find(src, "dst_smooth_highfps", 1, true) or string.find(src, "hs_panel", 1, true) then
            return "HyperShade"
        end
        return "Vanilla/Core"
    end

    rawset(GLOBAL, "c_hsprof", function(seconds)
        local dbg = rawget(GLOBAL, "debug")
        if type(dbg) ~= "table" or type(dbg.sethook) ~= "function" or type(dbg.getinfo) ~= "function" then
            if GLOBAL.print then
                GLOBAL.print(L(
                    "[HyperSmooth 采样] 当前环境不支持 debug.sethook。",
                    "[HyperSmooth Prof] debug.sethook unavailable in this environment.",
                    "[HyperSmooth 計測] この環境では debug.sethook を利用できません。",
                    "[HyperSmooth 프로파일] 이 환경에서는 debug.sethook을 사용할 수 없습니다."
                ))
            end
            return false
        end
        if prof_active then
            if GLOBAL.print then
                GLOBAL.print(L(
                    "[HyperSmooth 采样] 正在采样中，请稍候。",
                    "[HyperSmooth Prof] Profiling already in progress.",
                    "[HyperSmooth 計測] 計測中です。しばらくお待ちください。",
                    "[HyperSmooth 프로파일] 이미 샘플링이 진행 중입니다."
                ))
            end
            return false
        end
        local dur = tonumber(seconds) or 5
        if dur < 1 then dur = 1 end
        if dur > 30 then dur = 30 end

        local os_mod = rawget(GLOBAL, "os")
        local get_time = (type(os_mod) == "table" and type(os_mod.clock) == "function")
            and os_mod.clock or (rawget(GLOBAL, "GetTime") or function() return 0 end)
        local start_t = get_time()
        local stop_t = start_t + dur
        local counts = {}
        local mod_counts = {}
        local total = 0
        prof_active = true
        HS_PROF_STATE.running = true
        HS_PROF_STATE.elapsed = 0
        HS_PROF_STATE.total = 0
        HS_PROF_STATE.top_mods = {}
        HS_PROF_STATE.top_lines = {}
        if type(HS_PanelNotifySync) == "function" then HS_PanelNotifySync() end

        local function FinishProf()
            if not prof_active then return end
            prof_active = false
            dbg.sethook()
            local elapsed_s = math.max(0.01, get_time() - start_t)
            local rows = {}
            for k, v in pairs(counts) do
                rows[#rows + 1] = { k = k, v = v }
            end
            table.sort(rows, function(a, b) return a.v > b.v end)

            local mrows = {}
            for mk, mv in pairs(mod_counts) do
                mrows[#mrows + 1] = { name = mk, count = mv, pct = total > 0 and (100.0 * mv / total) or 0.0 }
            end
            table.sort(mrows, function(a, b) return a.count > b.count end)
            local top_m = {}
            for i = 1, math.min(5, #mrows) do
                top_m[i] = mrows[i]
            end
            local top_l = {}
            for i = 1, math.min(5, #rows) do
                top_l[i] = {
                    line = rows[i].k,
                    count = rows[i].v,
                    pct = total > 0 and (100.0 * rows[i].v / total) or 0.0,
                }
            end
            HS_PROF_STATE.running = false
            HS_PROF_STATE.elapsed = elapsed_s
            HS_PROF_STATE.total = total
            HS_PROF_STATE.top_mods = top_m
            HS_PROF_STATE.top_lines = top_l
            if type(HS_PanelNotifySync) == "function" then HS_PanelNotifySync() end

            if GLOBAL.print then
                GLOBAL.print(string.format(L(
                    "=== HyperSmooth Lua 热点采样 (耗时%.1fs, 样本=%d) ===",
                    "=== HyperSmooth Lua Hotspot Profile (%.1fs, samples=%d) ===",
                    "=== HyperSmooth Lua ホットスポット計測 (%.1fs, サンプル=%d) ===",
                    "=== HyperSmooth Lua 핫스팟 프로파일 (%.1fs, 샘플=%d) ==="
                ), elapsed_s, total))
                local mlimit = math.min(5, #mrows)
                for i = 1, mlimit do
                    GLOBAL.print(string.format("  [Mod #%d] %5.1f%% (%5d) %s", i, mrows[i].pct, mrows[i].count, mrows[i].name))
                end
                local limit = math.min(15, #rows)
                for i = 1, limit do
                    local pct = total > 0 and (100.0 * rows[i].v / total) or 0.0
                    GLOBAL.print(string.format("  #%02d %5.1f%% (%5d) %s", i, pct, rows[i].v, rows[i].k))
                end
            end
        end

        dbg.sethook(function()
            if get_time() >= stop_t then
                FinishProf()
                return
            end
            local info = dbg.getinfo(2, "nSl")
            if info then
                local src = info.short_src or info.source or "?"
                local line = info.linedefined or info.currentline or 0
                local name = info.name or "?"
                local key = string.format("%s:%d (%s)", src, line, name)
                counts[key] = (counts[key] or 0) + 1
                local mlabel = ClassifyProfSource(src)
                mod_counts[mlabel] = (mod_counts[mlabel] or 0) + 1
                total = total + 1
            end
        end, "", 2000)

        local world = rawget(GLOBAL, "TheWorld")
        if world and type(world.DoTaskInTime) == "function" then
            world:DoTaskInTime(dur, FinishProf)
        elseif type(rawget(GLOBAL, "scheduler")) == "table" and type(GLOBAL.scheduler.ExecuteInTime) == "function" then
            GLOBAL.scheduler:ExecuteInTime(dur, FinishProf)
        end
        if GLOBAL.print then
            GLOBAL.print(string.format(L(
                "[HyperSmooth 采样] 正在采样 Lua 调用热点（%.0f秒，每 2000 条指令一次）...",
                "[HyperSmooth Prof] Sampling Lua callsites for %.0fs (every 2000 instructions)...",
                "[HyperSmooth 計測] Lua ホットスポットを %.0f秒間サンプリング中 (2000命令毎)...",
                "[HyperSmooth 프로파일] %.0f초 동안 Lua 호출 핫스팟 샘플링 중 (2000명령마다)..."
            ), dur))
        end
        return true
    end)
end

--------------------------------------------------------------------------------
-- 9h. Low-Overhead Spike Black Box Console X-Ray: c_hsblackbox(arg)
--------------------------------------------------------------------------------
do
    local CLIENT_CULPRIT_ZH = {
        CLIENT_LUA           = "客户端Lua逻辑",
        CLIENT_GC            = "客户端GC回收",
        CLIENT_RENDER_SUBMIT = "渲染提交CPU",
        GPU_WAIT_OR_SWAP     = "GPU/Swap阻塞",
        CLIENT_IO_HOST       = "纹理/加载/宿主IO",
        CLIENT_NET_CPU       = "客户端网络处理",
        CLIENT_CPU_OTHER     = "客户端其他CPU",
        NET_SPIKE            = "网络延迟/丢包突刺",
        MIXED                = "混合因素",
    }

    local function FormatEpochMsShort(epochMs)
        local em = tonumber(epochMs) or 0
        if em <= 0 then return "--:--:--.000" end
        local sec = math.floor(em / 1000)
        local ms = math.floor(em - sec * 1000)
        local os_mod = rawget(GLOBAL, "os")
        if type(os_mod) == "table" and type(os_mod.date) == "function" then
            local okD, s = pcall(os_mod.date, "%H:%M:%S", sec)
            if okD and type(s) == "string" then
                return string.format("%s.%03d", s, ms)
            end
        end
        return string.format("%ds.%03d", sec % 86400, ms)
    end

    rawset(GLOBAL, "c_hsblackbox", function(arg)
        local ui_zh = ResolveUiIsZh()
        local p = GLOBAL.print
        if type(p) ~= "function" then return false end

        if type(arg) == "string" then
            local cmd = arg:lower()
            if cmd == "clear" then
                local fnClr = rawget(GLOBAL, "HyperSmooth_ClearBlackbox")
                if type(fnClr) ~= "function" then
                    p(ui_zh and "[HyperSmooth 黑匣子] 未检测到 dinput8.dll 原生黑匣子接口。"
                             or "[HyperSmooth Blackbox] dinput8.dll blackbox API unavailable.")
                    return false
                end
                local ok = pcall(fnClr)
                p(ui_zh and ("[HyperSmooth 黑匣子] 已清空客户端突刺缓存 -> " .. tostring(ok))
                         or ("[HyperSmooth Blackbox] Cleared client spike ring -> " .. tostring(ok)))
                return ok == true
            elseif cmd == "export" then
                local fnExp = rawget(GLOBAL, "HyperSmooth_ExportBlackbox")
                if type(fnExp) ~= "function" then
                    p(ui_zh and "[HyperSmooth 黑匣子] 未检测到 dinput8.dll 原生黑匣子接口。"
                             or "[HyperSmooth Blackbox] dinput8.dll blackbox API unavailable.")
                    return false
                end
                local okCall, okExp, outPath = pcall(fnExp)
                if okCall and okExp then
                    p(ui_zh and string.format("[HyperSmooth 黑匣子] 已导出 JSON 快照 -> %s", tostring(outPath))
                             or string.format("[HyperSmooth Blackbox] Exported JSON snapshot -> %s", tostring(outPath)))
                    return true
                else
                    p(ui_zh and string.format("[HyperSmooth 黑匣子] 导出失败 -> %s", tostring(outPath or ""))
                             or string.format("[HyperSmooth Blackbox] Export failed -> %s", tostring(outPath or "")))
                    return false
                end
            end
        end

        local fnGet = rawget(GLOBAL, "HyperSmooth_GetBlackbox")
        if type(fnGet) ~= "function" then
            p(ui_zh and "[HyperSmooth 黑匣子] 未检测到 dinput8.dll 原生黑匣子接口。"
                     or "[HyperSmooth Blackbox] dinput8.dll blackbox API unavailable.")
            return false
        end

        local limit = tonumber(arg) or 10
        limit = math.max(1, math.min(64, math.floor(limit)))
        local okGet, total, _, jsonStr = pcall(fnGet, limit)
        if not okGet or type(jsonStr) ~= "string" then
            p(ui_zh and "[HyperSmooth 黑匣子] 读取原生缓存失败。"
                     or "[HyperSmooth Blackbox] Failed reading native ring.")
            return false
        end

        local json_mod = rawget(GLOBAL, "json")
        if type(json_mod) ~= "table" and type(GLOBAL.require) == "function" then
            local okJ, mJ = pcall(GLOBAL.require, "json")
            if okJ and type(mJ) == "table" then json_mod = mJ end
        end
        if type(json_mod) ~= "table" or type(json_mod.decode) ~= "function" then
            p(jsonStr)
            return true
        end

        local okDec, tbl = pcall(json_mod.decode, jsonStr)
        if not okDec or type(tbl) ~= "table" then
            p(jsonStr)
            return true
        end

        local evs = type(tbl.events) == "table" and tbl.events or {}
        local threshMs = tonumber(tbl.threshold_ms) or 25
        local totCount = tonumber(tbl.total) or tonumber(total) or #evs
        p(ui_zh
            and string.format("=== HyperSmooth 掉帧黑匣子 (累计=%d, 阈值=%dms, 显示=%d条) ===",
                totCount, threshMs, #evs)
            or string.format("=== HyperSmooth Spike Blackbox (total=%d, thresh=%dms, showing=%d) ===",
                totCount, threshMs, #evs))
        if #evs == 0 then
            p(ui_zh and "  (暂无掉帧或网络突刺记录)" or "  (no frame/GPU/net spike events recorded yet)")
            return true
        end

        for i = 1, #evs do
            local e = evs[i]
            local ts = FormatEpochMsShort(e.epoch_ms)
            local tag = tostring(e.culprit or "MIXED")
            local culpritLbl = ui_zh and ((CLIENT_CULPRIT_ZH[tag] or tag) .. "(" .. tag .. ")") or tag
            local gcTag = ((e.gc_full or 0) ~= 0) and (ui_zh and " [全量GC]" or " [FULL_GC]") or ""
            p(ui_zh
                and string.format(
                    "  #%02d [%s] 帧#%d [%s]%s | 帧时=%.2fms (CPU=%.2f Lua=%.2f GC=%.2f 世界=%.2f 后处=%.2f Swap=%.2f 排空=%.2f 动画=%.2f/%d体 纹理=%.2f 解压=%.2f 着色=%.2f 宿主=%.2f 其他=%.2f) | Ping=%d/%dms 丢包=%.1f%% 重传=%d",
                    i, ts, tonumber(e.frame_seq) or 0, culpritLbl, gcTag,
                    (tonumber(e.frame_us) or 0) * 0.001,
                    (tonumber(e.cpu_busy_us) or 0) * 0.001,
                    (tonumber(e.lua_us) or 0) * 0.001,
                    (tonumber(e.gc_us) or 0) * 0.001,
                    (tonumber(e.world_us) or 0) * 0.001,
                    (tonumber(e.post_us) or 0) * 0.001,
                    (tonumber(e.swap_us) or 0) * 0.001,
                    (tonumber(e.gpu_drain_us) or 0) * 0.001,
                    (tonumber(e.anim_us) or 0) * 0.001, tonumber(e.anim_ents) or 0,
                    (tonumber(e.tex_us) or 0) * 0.001,
                    (tonumber(e.unz_us) or 0) * 0.001,
                    (tonumber(e.shader_us) or 0) * 0.001,
                    (tonumber(e.host_us) or 0) * 0.001,
                    (tonumber(e.other_us) or 0) * 0.001,
                    tonumber(e.ping_avg_ms) or -1, tonumber(e.ping_last_ms) or -1,
                    tonumber(e.loss_pct) or 0.0, tonumber(e.resend) or 0)
                or string.format(
                    "  #%02d [%s] F#%d [%s]%s | Frame=%.2fms (CPU=%.2f Lua=%.2f GC=%.2f World=%.2f Post=%.2f Swap=%.2f Drain=%.2f Anim=%.2f/%de Tex=%.2f Zip=%.2f Shdr=%.2f Host=%.2f Other=%.2f) | Ping=%d/%dms Loss=%.1f%% Resend=%d",
                    i, ts, tonumber(e.frame_seq) or 0, culpritLbl, gcTag,
                    (tonumber(e.frame_us) or 0) * 0.001,
                    (tonumber(e.cpu_busy_us) or 0) * 0.001,
                    (tonumber(e.lua_us) or 0) * 0.001,
                    (tonumber(e.gc_us) or 0) * 0.001,
                    (tonumber(e.world_us) or 0) * 0.001,
                    (tonumber(e.post_us) or 0) * 0.001,
                    (tonumber(e.swap_us) or 0) * 0.001,
                    (tonumber(e.gpu_drain_us) or 0) * 0.001,
                    (tonumber(e.anim_us) or 0) * 0.001, tonumber(e.anim_ents) or 0,
                    (tonumber(e.tex_us) or 0) * 0.001,
                    (tonumber(e.unz_us) or 0) * 0.001,
                    (tonumber(e.shader_us) or 0) * 0.001,
                    (tonumber(e.host_us) or 0) * 0.001,
                    (tonumber(e.other_us) or 0) * 0.001,
                    tonumber(e.ping_avg_ms) or -1, tonumber(e.ping_last_ms) or -1,
                    tonumber(e.loss_pct) or 0.0, tonumber(e.resend) or 0))
        end
        return true
    end)
end

--------------------------------------------------------------------------------
-- 10. Lightweight Zero-Churn FPS + 1% Low + P99 HUD & Optional Custom Hotkeys
--------------------------------------------------------------------------------
local function FormatTargetLabel(fps, _ui_zh)
    if fps == 0 then
        return L("无限制", "Unlimited", "無制限", "무제한")
    end
    return tostring(fps) .. " FPS"
end

local function CanTriggerInGameHotkey()
    local player = GLOBAL.ThePlayer
    local fe = GLOBAL.TheFrontEnd
    if not player or not fe then
        return false
    end
    local screen = fe:GetActiveScreen()
    if not screen or (screen.name ~= "HUD" and screen.name ~= "MapScreen") then
        return false
    end
    local hud = player.HUD
    if hud then
        if hud.IsChatInputScreenOpen and hud:IsChatInputScreenOpen() then return false end
        if hud.IsConsoleScreenOpen and hud:IsConsoleScreenOpen() then return false end
    end
    return true
end


-- =============================================================================
-- HyperShade v3.0.0 Studio Edition Diagnostics: c_hsleap()
-- =============================================================================
rawset(GLOBAL, "c_hsleap", function()
    local fnLeap = rawget(GLOBAL, "HyperSmooth_GetLeapStats")
    local fnVer  = rawget(GLOBAL, "HyperSmooth_Version") or rawget(GLOBAL, "HyperSmooth_GetVersion")
    local core_v = (type(fnVer) == "function" and fnVer()) or "missing"
    if type(fnLeap) ~= "function" then
        local msg = string.format("[HyperShade v3] Native Leap stats NOT detected (core=%s). Please update bin64\\dinput8.dll!", tostring(core_v))
        GLOBAL.print(msg)
        return nil
    end
    local ok, st = pcall(fnLeap)
    if not ok or type(st) ~= "table" then
        GLOBAL.print("[HyperShade v3] Failed to query HyperSmooth_GetLeapStats().")
        return nil
    end
    local line = string.format(
        "[HyperShade v3.0.0] Layer=%s | Core=%s | GI2_JFA_SDF=%s (dispatches=%d, ssbo_walls=%d) | HDR_R11F_FBOs=%d | Grade1Pass=%s | AZDO_MDI=%s",
        tostring(st.version), tostring(core_v),
        tostring(st.gi2_jfa_ready), tonumber(st.gi2_dispatches) or 0, tonumber(st.ssbo_walls) or 0,
        tonumber(st.hdr_fbos_promoted) or 0,
        tostring(st.grade_single_pass),
        tostring(st.persistent_mdi_capable)
    )
    GLOBAL.print(line)
    toast_msg = string.format("v3.0.0 OK | GI2=%s HDR=%d Grade1P=%s",
        st.gi2_jfa_ready and "ON" or "WAIT",
        tonumber(st.hdr_fbos_promoted) or 0,
        st.grade_single_pass and "ON" or "OFF")
    toast_timer = 4.0
    hud_dirty_now = true
    return st
end)


AddClassPostConstruct("screens/playerhud", function(self)
    -- Re-sync on entering world so any session reload matches active config immediately
    SyncToNativePlugin(false)

    -- One-time per-session dual-mod conflict warning (Pure + Pro enabled simultaneously)
    local conflict_toast_active = false
    if dual_mod_conflict_detected and not dual_mod_conflict_toast_shown then
        dual_mod_conflict_toast_shown = true
        conflict_toast_active = true
        toast_msg = GetDualModConflictMsg()
        toast_timer = 12.0
        toast_is_warning = true
        hud_dirty_now = true
        if type(GLOBAL.print) == "function" then
            GLOBAL.print("[HyperSmooth] WARNING: " .. toast_msg)
        end
    end

    -- One-time per-session update/edition prompt when bin64/dinput8.dll is Pure flavor or outdated
    if not dll_outdated_toast_shown then
        local d_st, d_ver, d_exp = GetDllVersionStatus()
        if d_st == "wrong_flavor" then
            dll_outdated_toast_shown = true
            local wf_msg = L(
                "[版本不匹配] 当前是纯净版 dinput8.dll，光影专业版请替换为专业版配套 DLL（GitHub 压缩包 / 群 978808336）",
                "[Wrong DLL] Pure Edition dinput8.dll detected. Please install Pro Edition dinput8.dll (GitHub Release zip / QQ 978808336)",
                "[DLL不一致] 純粋版 dinput8.dll を検出。Pro版用 dinput8.dll に入れ替えてください (GitHub Release)",
                "[DLL 불일치] 순수 버전 dinput8.dll 감지됨. Pro 전용 dinput8.dll로 교체하세요 (GitHub Release)"
            )
            if not conflict_toast_active then
                toast_msg = wf_msg
                toast_timer = 12.0
                toast_is_warning = true
                hud_dirty_now = true
            end
            if type(GLOBAL.print) == "function" then
                GLOBAL.print(string.format("[HyperSmooth] WARNING: Pure Edition bin64/dinput8.dll (%s) detected under Pro Edition Mod v%s! %s",
                    tostring(d_ver or "pure"), tostring(d_exp), wf_msg))
            end
        elseif d_st == "outdated" then
            dll_outdated_toast_shown = true
            local ver_tag = tostring(d_ver or "old")
            local upd_msg = string.format(L(
                "[请更新] 检测到旧版 dinput8.dll (%s)，请手动替换为 v%s",
                "[Update] Outdated bin64/dinput8.dll (%s) -> please update to v%s",
                "[更新通知] 古い dinput8.dll (%s) を検出しました。v%s へ更新してください",
                "[업데이트] 구버전 dinput8.dll (%s) 감지됨 -> v%s(으)로 교체해 주세요"
            ), ver_tag, tostring(d_exp))
            if not conflict_toast_active then
                toast_msg = upd_msg
                toast_timer = 10.0
                toast_is_warning = true
                hud_dirty_now = true
            end
            if type(GLOBAL.print) == "function" then
                GLOBAL.print(string.format("[HyperSmooth] WARNING: Outdated bin64/dinput8.dll (%s) vs Workshop Mod v%s — please manually update bin64/dinput8.dll!", ver_tag, tostring(d_exp)))
            end
        end
    end

    local txt = self:AddChild(Text(GLOBAL.NUMBERFONT, 22, ""))
    txt:SetHAnchor(GLOBAL.ANCHOR_RIGHT)
    txt:SetVAnchor(GLOBAL.ANCHOR_TOP)
    txt:SetRegionSize(1280, 30)
    txt:SetHAlign(GLOBAL.ANCHOR_RIGHT)
    txt:SetPosition(-795, -18, 0) -- right edge @ -155px: completely clear of the Day Clock!
    txt:SetColour(0.55, 1.0, 0.65, 0.92)
    txt:SetClickable(false)
    if not current_show_fps_hud then
        txt:Hide()
    end
    fps_hud_text = txt

    -- 1B Zero-Hotkey Conflict Studio Pill: sleek clickable micro-button right below FPS HUD
    local studio_pill = nil
    local studio_pill_last_lang = nil
    if type(ImageButton) == "function" then
        local ui_lang_init = ResolveUiLang()
        studio_pill_last_lang = ui_lang_init
        studio_pill = self:AddChild(ImageButton("images/global_redux.xml", "blank.tex", "spinner_focus.tex"))
        studio_pill.scale_on_focus = false
        studio_pill.move_on_click = false
        studio_pill:ForceImageSize(96, 22)
        studio_pill:SetHAnchor(GLOBAL.ANCHOR_RIGHT)
        studio_pill:SetVAnchor(GLOBAL.ANCHOR_TOP)
        studio_pill:SetPosition(-203, -43, 0)
        studio_pill:SetFont(GLOBAL.BODYTEXTFONT or GLOBAL.NEWFONT_OUTLINE or GLOBAL.NUMBERFONT)
        studio_pill:SetTextSize(16)
        studio_pill:SetText(L("[画质工坊]", "[Studio]", "[画質工房]", "[화질공방]"))
        studio_pill:SetTextColour(0.76, 0.93, 1.0, 0.88)
        studio_pill:SetTextFocusColour(1.0, 0.95, 0.68, 1.0)
        studio_pill:SetOnClick(function()
            if type(HS_TogglePanel) == "function" then
                HS_TogglePanel()
            elseif type(GLOBAL.HS_TogglePanel) == "function" then
                GLOBAL.HS_TogglePanel()
            end
        end)
        if not current_show_fps_hud then
            studio_pill:Hide()
        end
    end

    local accum_time = 0
    local accum_frames = 0
    local hd2d_accum = 0
    local last_real_fps = 0
    local last_ms = 0
    local old_OnUpdate = self.OnUpdate

    self.OnUpdate = function(hud, dt)
        if old_OnUpdate then
            old_OnUpdate(hud, dt)
        end
        if dt and dt > 0 and dt < 0.5 then
            TickVisualStudioDynamic(dt)
        end
        if not (fps_hud_text and fps_hud_text.inst and fps_hud_text.inst:IsValid()) then
            return
        end
        if studio_pill and studio_pill.inst and studio_pill.inst:IsValid() then
            if current_show_fps_hud then
                local cur_lang = ResolveUiLang()
                if cur_lang ~= studio_pill_last_lang then
                    studio_pill_last_lang = cur_lang
                    studio_pill:SetText(L("[画质工坊]", "[Studio]", "[画質工房]", "[화질공방]"))
                end
                studio_pill:Show()
            else
                studio_pill:Hide()
            end
        end
        if dt and dt > 0 and dt < 1.0 then
            accum_time = accum_time + dt
            accum_frames = accum_frames + 1
        end
        if toast_timer > 0 then
            toast_timer = toast_timer - (dt or 0)
            if toast_timer <= 0 then
                toast_is_warning = false
                if not current_show_fps_hud then
                    fps_hud_text:Hide()
                end
            end
        end
        if HS_SHARE.Look and HS_SHARE.Look.pending then
            HS_SHARE.Look.TickPoll()
        end
        if visual_bench_timer > 0 then
            visual_bench_timer = visual_bench_timer - (dt or 0)
        end
        if hud_dirty_now or accum_time >= 0.25 then
            if accum_time > 0 and accum_frames > 0 then
                last_real_fps = accum_frames / accum_time
                last_ms = (accum_time / accum_frames) * 1000.0
                accum_time = 0
                accum_frames = 0
            end
            hud_dirty_now = false

            -- Prefer zero-allocation C++ 512-frame RTSS ring telemetry when available
            local fnStats = rawget(GLOBAL, "HyperSmooth_GetFrameStats")
            local disp_fps = last_real_fps
            local color_metric = last_real_fps
            local has_native_stats = false
            local avg_val, low1_val, p99_val, eff_simhz = last_real_fps, last_real_fps, last_ms, active_sim_tick_hz

            if type(fnStats) == "function" then
                local ok, avg, low1, p99, _, _, simhz = pcall(fnStats)
                if ok and type(avg) == "number" and avg > 1.0 and type(low1) == "number" and low1 > 1.0 then
                    has_native_stats = true
                    avg_val = avg
                    low1_val = low1
                    p99_val = p99 or last_ms
                    eff_simhz = simhz or active_sim_tick_hz
                    disp_fps = avg
                    color_metric = low1
                    last_hud_avg_fps = avg
                    last_hud_low1_fps = low1
                end
            end
            if not has_native_stats then
                last_hud_avg_fps = disp_fps
                last_hud_low1_fps = disp_fps
            end
            if type(HS_PanelTickTelemetry) == "function" then
                HS_PanelTickTelemetry()
            end

            local is_detail = (current_hud_mode == "detail")
            local sim_badge = (eff_simhz == 60) and " [60Hz]" or ""
            local isGl = false
            local fnBackend = rawget(GLOBAL, "HyperSmooth_GetRenderBackend")
            if type(fnBackend) == "function" then
                local okB, rawBe = pcall(fnBackend)
                if okB and IsRenderBackendOpenGL(rawBe) then
                    isGl = true
                end
            end
            local gl_badge = isGl and " [GL]" or ""

            local metric_str
            if is_detail then
                if HS_CFG.SHOW_1PCT_LOW and has_native_stats then
                    metric_str = string.format(L(
                        "帧率 %.0f · 最低帧 %.0f · 帧时 %.1fms%s%s",
                        "FPS %.0f · 1%%L %.0f · Frame %.1fms%s%s",
                        "FPS %.0f · 1%%L %.0f · フレーム %.1fms%s%s",
                        "FPS %.0f · 1%%L %.0f · 프레임 %.1fms%s%s"
                    ), avg_val, low1_val, p99_val, sim_badge, gl_badge)
                else
                    metric_str = string.format(L(
                        "帧率 %.0f · 帧时 %.1fms%s%s",
                        "FPS %.0f · Frame %.1fms%s%s",
                        "FPS %.0f · フレーム %.1fms%s%s",
                        "FPS %.0f · 프레임 %.1fms%s%s"
                    ), disp_fps, last_ms, sim_badge, gl_badge)
                end
            else
                metric_str = string.format(L(
                    "帧率 %.0f%s",
                    "FPS %.0f%s",
                    "FPS %.0f%s",
                    "FPS %.0f%s"
                ), disp_fps, sim_badge)
            end

            local fnNet = rawget(GLOBAL, "HyperSmooth_GetNetStats")
            if type(fnNet) == "function" then
                local okN, nConn, pAvg, _, lCur = pcall(fnNet)
                if okN and nConn == true and type(pAvg) == "number" and pAvg >= 0 then
                    if type(lCur) == "number" and lCur >= 0.5 then
                        metric_str = metric_str .. string.format(L(
                            " | 延迟 %dms · 丢包 %.0f%%",
                            " | Ping %dms · Loss %.0f%%",
                            " | 遅延 %dms · ロス %.0f%%",
                            " | 핑 %dms · 손실 %.0f%%"
                        ), pAvg, lCur)
                    else
                        metric_str = metric_str .. string.format(L(
                            " | 延迟 %dms",
                            " | Ping %dms",
                            " | 遅延 %dms",
                            " | 핑 %dms"
                        ), pAvg)
                    end
                end
            end

            -- Append compact GPU/Busy/VRAM telemetry for 12s after visual switch or when pinned via c_hsbench()
            if visual_bench_timer > 0 or visual_bench_pinned then
                local fnPerf = rawget(GLOBAL, "HyperSmooth_GetVisualPerf")
                if type(fnPerf) == "function" then
                    local okP, _, _, _, wMs, _, bMs, _, vCur = pcall(fnPerf)
                    if okP then
                        local mode_tags = {
                            [0] = L("原版", "Vanilla", "バニラ", "바닐라"),
                            [1] = L("护眼高清", "EyeHD", "アイケアHD", "아이케어HD"),
                            [2] = L("手绘重制", "Storybook", "手描きリマスター", "수채화 리마스터"),
                            [3] = L("自定义", "Custom", "カスタム", "사용자 지정"),
                        }
                        local tag = mode_tags[current_visual_preset] or mode_tags[0]
                        local vram_part = (type(vCur) == "number" and vCur > 0.5)
                            and string.format(" %.0fMB", vCur) or ""
                        metric_str = metric_str .. string.format(L(
                            " | %s 耗时%.1fms(世界%.1f)%s",
                            " | %s %.1fms(W%.1f)%s",
                            " | %s %.1fms(世界%.1f)%s",
                            " | %s %.1fms(월드%.1f)%s"
                        ), tag, bMs or 0, wMs or 0, vram_part)
                    end
                end
            end

            if toast_timer > 0 and toast_msg then
                if not current_show_fps_hud then
                    fps_hud_text:Show()
                    fps_hud_text:SetString(toast_msg)
                else
                    fps_hud_text:SetString(metric_str .. " | " .. toast_msg)
                end
            elseif current_show_fps_hud then
                fps_hud_text:Show()
                fps_hud_text:SetString(metric_str)
            end

            if toast_timer > 0 and toast_is_warning then
                fps_hud_text:SetColour(1.0, 0.85, 0.32, 0.98)
            elseif color_metric >= 95 or (disp_fps >= 110 and color_metric >= disp_fps * 0.72) then
                fps_hud_text:SetColour(0.45, 1.0, 0.65, 0.92)
            elseif color_metric >= 52 then
                fps_hud_text:SetColour(1.0, 0.92, 0.45, 0.92)
            else
                fps_hud_text:SetColour(1.0, 0.45, 0.45, 0.92)
            end
        end
    end
end)

-- Live Any-Key & Mouse-Button Rebind Engine (wired by keybind.lua in Mod Config & ESC->Settings->Controls)
local function CycleHudStateWithToast()
    if not current_show_fps_hud then
        current_show_fps_hud = true
        current_hud_mode = "simple"
        toast_msg = L("HUD -> 简洁模式", "HUD -> Compact", "HUD -> シンプル", "HUD -> 간단 모드")
    elseif current_hud_mode ~= "detail" then
        current_hud_mode = "detail"
        toast_msg = L("HUD -> 详细模式", "HUD -> Detailed", "HUD -> 詳細", "HUD -> 상세 모드")
    else
        current_show_fps_hud = false
        toast_msg = L("HUD -> 已隐藏", "HUD -> Hidden", "HUD -> 非表示", "HUD -> 숨김")
    end
    SyncToNativePlugin(true)
    toast_timer = 2.2
    hud_dirty_now = true
end

local HOTKEY_ACTIONS = {
    hotkey_cycle = function()
        local next_idx = 1
        for i, v in ipairs(FPS_PRESETS) do
            if v == current_target_fps then
                next_idx = (i % #FPS_PRESETS) + 1
                break
            end
        end
        current_target_fps = FPS_PRESETS[next_idx]
        SyncToNativePlugin(true)
        local lbl = FormatTargetLabel(current_target_fps)
        local prefix = L("目标帧率 -> ", "Target FPS -> ", "目標FPS -> ", "목표 FPS -> ")
        if HasNativePlugin() then
            toast_msg = prefix .. lbl
        else
            toast_msg = prefix .. lbl .. L(" (需装 bin64/dinput8.dll)", " (Need bin64/dinput8.dll)", " (bin64/dinput8.dll が必要)", " (bin64/dinput8.dll 필요)")
        end
        toast_timer = 3.0
        hud_dirty_now = true
    end,
    hotkey_skeletal = function()
        current_skeletal_tween = not current_skeletal_tween
        SyncToNativePlugin(true)
        local st_lbl = current_skeletal_tween
            and L("开", "ON", "オン", "켜짐")
            or L("关", "OFF", "オフ", "꺼짐")
        local prefix = L("240帧补帧 -> ", "240Hz Smooth -> ", "240Hz補間 -> ", "240Hz 보간 -> ")
        if HasNativePlugin() then
            toast_msg = prefix .. st_lbl
        else
            toast_msg = prefix .. st_lbl .. L(" (需装 bin64/dinput8.dll)", " (Need bin64/dinput8.dll)", " (bin64/dinput8.dll が必要)", " (bin64/dinput8.dll 필요)")
        end
        toast_timer = 3.0
        hud_dirty_now = true
    end,
    hotkey_hud = CycleHudStateWithToast,
    hotkey_visual = function()
        local has_custom = HasAnyCustomActive()
        local cycle_n = has_custom and 4 or 3
        current_visual_preset = (current_visual_preset + 1) % cycle_n
        visual_bench_timer = 12.0
        SyncToNativePlugin(true)
        local labels = {
            [0] = L("画质 -> 原版纯净", "Visual -> Vanilla", "画質 -> バニラ", "화질 -> 바닐라"),
            [1] = L("画质 -> 护眼高清", "Visual -> Eye-Care HD", "画質 -> アイケアHD", "화질 -> 아이케어 HD"),
            [2] = L("画质 -> 官方手绘重制", "Visual -> Hand-Painted Remaster", "画質 -> 手描きリマスター", "화질 -> 수채화 리마스터"),
            [3] = L("画质 -> 自定义", "Visual -> Custom", "画質 -> カスタム", "화질 -> 사용자 지정"),
        }
        toast_msg = labels[current_visual_preset] or (L("画质 -> ", "Visual -> ", "画質 -> ", "화질 -> ") .. tostring(current_visual_preset))
        toast_timer = 2.5
        hud_dirty_now = true
    end,
    hotkey_panel = function()
        if type(HS_TogglePanel) == "function" then
            HS_TogglePanel()
        end
    end,
}

local function SyncHyperTexInkTier(grade)
    -- 100% decoupled optional linkage: only touches DST_HyperTex's HS_EXT_V1 plugin if installed
    if type(HS_ExtRuntime) ~= "table" then return false end
    if type(HS_ExtRuntime.SetPluginEnabled) ~= "function" or type(HS_ExtRuntime.SetPluginParam) ~= "function" then
        return false
    end
    local pid = "hypertex.ink_subtle"
    if grade <= 0 then
        local ok = HS_ExtRuntime.SetPluginEnabled(pid, false)
        if ok then HS_ExtRuntime.SetPluginParam(pid, "tier", 0.0) end
        return ok == true
    end
    local ok = HS_ExtRuntime.SetPluginEnabled(pid, true)
    if ok then
        HS_ExtRuntime.SetPluginParam(pid, "tier", tonumber(grade) or 1.0)
    end
    return ok == true
end

local function ApplyClarityGrade(grade, save_persist)
    local g = tonumber(grade)
    if type(grade) == "string" then
        local lo = string.lower(grade)
        if lo == "vanilla" or lo == "off" or lo == "0" then g = 0
        elseif lo == "hd" or lo == "clarity" or lo == "1" then g = 1
        elseif lo == "uhd" or lo == "ultrahd" or lo == "2k" or lo == "2" then g = 2
        elseif lo == "bluray" or lo == "bd" or lo == "4k" or lo == "3" then g = 3 end
    end
    if type(g) ~= "number" then return false end
    g = math.floor(g)
    if g < 0 then g = 0 elseif g > 3 then g = 3 end
    HS_CFG.clarity_grade = g
    if g == 0 then
        if current_visual_preset == 1 or current_visual_preset == 2 then
            SnapshotFlagsToCustom()
        end
        if current_visual_preset ~= 0 then
            custom_vis_flags.af16 = false
            custom_vis_flags.full_lm = false
            custom_vis_flags.mip_sharp = false
            custom_vis_flags.cas = false
            vis_tune.mip_bias = 0.00
            vis_tune.sharp = 0.00
            vis_tune.ink = 0.00
            vis_tune.sprite_detail = 0.00
            vis_tune.ground_detail = 0.00
            current_visual_preset = HasAnyCustomActive() and 3 or 0
        end
    else
        if current_visual_preset == 0 then
            current_visual_preset = 1
            HS_CFG.active_builtin_id = "eyecare_hd"
            HS_SHARE.current_scheme_name = ""
        end
        if current_visual_preset == 1 or current_visual_preset == 2 then
            SnapshotFlagsToCustom()
            current_visual_preset = 3
        end
        custom_vis_flags.af16 = true
        custom_vis_flags.full_lm = true
        custom_vis_flags.mip_sharp = true
        custom_vis_flags.cas = true
        EnsureFlagTuneOnToggle("cas", true)
        if g == 1 then
            vis_tune.mip_bias = -0.15
            vis_tune.sharp = 0.48
            vis_tune.ink = 0.42
            vis_tune.sprite_detail = 0.30
            vis_tune.ground_detail = 0.25
        elseif g == 2 then
            vis_tune.mip_bias = -0.25
            vis_tune.sharp = 0.78
            vis_tune.ink = 0.65
            vis_tune.sprite_detail = 0.55
            vis_tune.ground_detail = 0.50
        else
            vis_tune.mip_bias = -0.35
            vis_tune.sharp = 1.05
            vis_tune.ink = 0.88
            vis_tune.sprite_detail = 0.80
            vis_tune.ground_detail = 0.72
        end
    end
    -- Keep hypertex.ink_subtle opt-in (Tab 8) to avoid stacking a redundant 3rd full-screen 2K FBO pass
    -- on top of __core.visual_final (which already runs single-pass sharp + ink).
    SyncHyperTexInkTier(0)
    visual_bench_timer = 12.0
    SyncToNativePlugin(save_persist ~= false)
    hud_dirty_now = true
    return true
end

-- Mod-environment API bridge consumed by hs_panel.lua (Sleek In-Game Live Customizer Side-Panel)
HS_PanelApi = {
    SetPreset = function(preset_id)
        if type(preset_id) ~= "number" or preset_id < 0 or preset_id > 3 then return end
        current_visual_preset = preset_id
        if preset_id == 0 then
            HS_CFG.clarity_grade = 0
            HS_CFG.active_builtin_id = "vanilla"
            HS_SHARE.current_scheme_name = ""
        elseif preset_id == 1 then
            if (HS_CFG.clarity_grade or 0) == 0 then HS_CFG.clarity_grade = 1 end
            HS_CFG.active_builtin_id = "eyecare_hd"
            HS_SHARE.current_scheme_name = ""
        elseif preset_id == 2 then
            if (HS_CFG.clarity_grade or 0) < 2 then HS_CFG.clarity_grade = 2 end
            HS_CFG.active_builtin_id = "handpainted_remaster"
            HS_SHARE.current_scheme_name = ""
        end
        visual_bench_timer = 12.0
        SyncToNativePlugin(true)
        hud_dirty_now = true
    end,
    SetGiMode = function(mode)
        local m = tonumber(mode)
        if type(m) ~= "number" then return false end
        m = math.floor(m + 0.5)
        if m < 0 then m = 0 elseif m > 2 then m = 2 end
        if m > 0 and ClampTuneValue("gi_strength", GetActiveVisTune().gi_strength) <= 0.01 then
            ApplyTuneValue("gi_strength", 0.75)
        end
        ApplyTuneValue("gi_mode", m)
        local gi_names = {
            [0] = L("关闭", "Off", "オフ", "꺼짐"),
            [1] = L("L1 暖光反弹", "L1 Warm Bounce", "L1 暖色バウンス", "L1 웜 바운스"),
            [2] = L("L2 实时全局光 (Radiance Cascades)", "L2 Radiance Cascades", "L2 リアルタイムGI (Radiance Cascades)", "L2 실시간 GI (Radiance Cascades)"),
        }
        toast_msg = L("全局光照 GI -> ", "Global Illumination -> ", "グローバル照明 GI -> ", "글로벌 일루미네이션 GI -> ") .. (gi_names[m] or tostring(m))
        toast_timer = 2.8
        hud_dirty_now = true
        return true
    end,
    SetClarityGrade = function(grade)
        if not ApplyClarityGrade(grade, true) then return false end
        local g = HS_CFG.clarity_grade or 0
        local labels = {
            [0] = L("原版", "Vanilla", "バニラ", "바닐라"),
            [1] = L("清晰 (1080p精修)", "HD Clarity", "クリア (1080p精細)", "선명 (1080p 보정)"),
            [2] = L("超清 (2K GPU重构)", "UltraHD Compute", "ウルトラHD (2K GPU再構成)", "초고화질 (2K GPU 재구성)"),
            [3] = L("蓝光 (4K母带超采)", "BluRay 4K", "ブルーレイ (4Kスーパーサンプリング)", "블루레이 (4K 초고해상도)"),
        }
        local ht_tag = ""
        if type(HS_ExtRuntime) == "table" and type(HS_ExtRuntime.GetPlugin) == "function" then
            local ok_p, p = pcall(HS_ExtRuntime.GetPlugin, "hypertex.ink_subtle")
            if ok_p and p then
                ht_tag = (g > 0) and (L(" + 材质手绘T", " + HyperTex T", " + HyperTex T", " + HyperTex T") .. tostring(g)) or ""
            end
        end
        toast_msg = L("画质清晰度 -> ", "Clarity Grade -> ", "解像感 -> ", "선명도 등급 -> ") .. (labels[g] or tostring(g)) .. ht_tag
        toast_timer = 2.8
        return true
    end,
    SetClarityStrength = function(val)
        local v = tonumber(val)
        if type(v) ~= "number" then return false end
        if v < 0.20 then v = 0.20 elseif v > 1.50 then v = 1.50 end
        HS_CFG.clarity_strength = math.floor(v * 100 + 0.5) / 100
        visual_bench_timer = 12.0
        SyncToNativePlugin(true)
        hud_dirty_now = true
        return true
    end,
    GetBuiltinPresets = function()
        return HS_SHARE.BUILTIN_GALLERY or {}
    end,
    ApplyBuiltinPreset = function(id_or_idx)
        local ok, err, entry = HS_SHARE.ApplyBuiltinPreset(id_or_idx)
        if ok and entry then
            local pname = L(entry.zh, entry.en, entry.ja, entry.ko)
            toast_msg = L("画质预设 -> ", "Visual Preset -> ", "画質プリセット -> ", "화질 프리셋 -> ") .. tostring(pname)
            toast_timer = 2.8
            hud_dirty_now = true
        end
        return ok, err, entry
    end,
    ToggleVisualFlag = function(field)
        if type(field) ~= "string" or custom_vis_flags[field] == nil then return end
        SnapshotFlagsToCustom()
        custom_vis_flags[field] = not custom_vis_flags[field]
        EnsureFlagTuneOnToggle(field, custom_vis_flags[field])
        current_visual_preset = HasAnyCustomActive() and 3 or 0
        HS_CFG.active_builtin_id = nil
        visual_bench_timer = 12.0
        SyncToNativePlugin(true)
        hud_dirty_now = true
    end,
    StepTune = function(field, delta)
        if type(field) ~= "string" or TUNE_BOUNDS[field] == nil or type(delta) ~= "number" then return end
        local cur_val = GetActiveVisTune()[field]
        if type(cur_val) ~= "number" then cur_val = TUNE_BOUNDS[field].default end
        ApplyTuneValue(field, cur_val + delta)
    end,
    SetTune = function(field, val)
        ApplyTuneValue(field, val)
    end,
    ToggleTuneBool = function(field)
        local b = TUNE_BOUNDS[field]
        if not (b and b.is_bool) then return end
        local cur_on = (GetActiveVisTune()[field] or 0) > 0.5
        if field == "vol_lightrays_everywhere" and (not cur_on) then
            if ClampTuneValue("vol_lightrays", GetActiveVisTune().vol_lightrays) <= 0.001 then
                ApplyTuneValue("vol_lightrays", 0.85)
            end
        end
        ApplyTuneValue(field, cur_on and 0 or 1)
    end,
    ResetTuneField = function(field)
        local b = TUNE_BOUNDS[field]
        if not b then return end
        ApplyTuneValue(field, b.default)
    end,
    ResetTuneGroup = function(keys)
        if type(keys) ~= "table" then return end
        SnapshotFlagsToCustom()
        local touched_grade, touched_filter = false, false
        for i = 1, #keys do
            local k = keys[i]
            local b = TUNE_BOUNDS[k]
            if b then
                if k == "walk_damping" then
                    HS_CFG.WALK_DAMPING = b.default
                    vis_tune.walk_damping = b.default
                elseif k == "camera_damping" then
                    HS_CFG.CAMERA_DAMPING = b.default
                    vis_tune.camera_damping = b.default
                else
                    vis_tune[k] = b.default
                    if GRADE_KEY_SET[k] then touched_grade = true end
                    if FILTER_KEY_SET[k] then touched_filter = true end
                end
            end
        end
        if touched_grade then
            custom_vis_flags.tone = HasAnyGradingTune(vis_tune)
        end
        if touched_filter then
            custom_vis_flags.clean_filter = HasAnyCleanFilterTune(vis_tune)
        end
        current_visual_preset = HasAnyCustomActive() and 3 or 0
        HS_CFG.active_builtin_id = nil
        visual_bench_timer = 12.0
        SyncToNativePlugin(true)
        hud_dirty_now = true
    end,
    ApplyColorMood = function(mood)
        SnapshotFlagsToCustom()
        -- Always start mood cleanly with neutral CDL so prior mood channels don't bleed!
        vis_tune.slope_r = 1.00; vis_tune.slope_g = 1.00; vis_tune.slope_b = 1.00
        vis_tune.offset_r = 0.00; vis_tune.offset_g = 0.00; vis_tune.offset_b = 0.00
        vis_tune.power_r = 1.00; vis_tune.power_g = 1.00; vis_tune.power_b = 1.00
        vis_tune.lightness = 0.00; vis_tune.gamma = 1.00; vis_tune.original_mix = 0.00
        if mood == "warm" then
            vis_tune.exposure   = 0.06
            vis_tune.temp       = 0.32
            vis_tune.tint       = -0.03
            vis_tune.contrast   = 0.03
            vis_tune.sat        = 1.02
            vis_tune.vibrance   = 0.22
            vis_tune.filmic       = 0.50
            vis_tune.hl_desat     = 0.25
            vis_tune.sun_fill     = 0.00
            vis_tune.tonemap_mode = 1
            vis_tune.vignette     = 0.06
            vis_tune.grain        = 0.00
            vis_tune.vanilla_cc   = 0.80
            custom_vis_flags.tone = true
        elseif mood == "cool" then
            vis_tune.exposure     = 0.02
            vis_tune.temp         = -0.18
            vis_tune.tint         = 0.02
            vis_tune.contrast     = 0.04
            vis_tune.sat          = 0.96
            vis_tune.vibrance     = 0.12
            vis_tune.filmic       = 0.35
            vis_tune.hl_desat     = 0.20
            vis_tune.sun_fill     = 0.00
            vis_tune.tonemap_mode = 0
            vis_tune.vignette     = 0.04
            vis_tune.grain        = 0.00
            vis_tune.vanilla_cc   = 0.88
            custom_vis_flags.tone = true
        elseif mood == "film" then
            vis_tune.exposure     = 0.02
            vis_tune.temp         = 0.18
            vis_tune.tint         = -0.04
            vis_tune.contrast     = 0.08
            vis_tune.gamma        = 0.96
            vis_tune.sat          = 0.94
            vis_tune.vibrance     = 0.22
            vis_tune.filmic       = 0.70
            vis_tune.hl_desat     = 0.35
            vis_tune.sun_fill     = 0.00
            vis_tune.tonemap_mode = 1
            vis_tune.slope_r      = 1.03
            vis_tune.slope_b      = 0.96
            vis_tune.offset_b     = 0.01
            vis_tune.vignette     = 0.12
            vis_tune.grain        = 0.08
            vis_tune.vanilla_cc   = 0.75
            custom_vis_flags.tone = true
        else
            vis_tune.exposure     = 0.00
            vis_tune.temp         = 0.00
            vis_tune.tint         = 0.00
            vis_tune.contrast     = 0.00
            vis_tune.sat          = 1.00
            vis_tune.vibrance     = 0.00
            vis_tune.filmic       = 0.00
            vis_tune.hl_desat     = 0.00
            vis_tune.sun_fill     = 0.00
            vis_tune.tonemap_mode = 0
            vis_tune.vignette     = 0.00
            vis_tune.grain        = 0.00
            vis_tune.vanilla_cc   = 1.00
            custom_vis_flags.tone = false
        end
        current_visual_preset = HasAnyCustomActive() and 3 or 0
        HS_CFG.active_builtin_id = nil
        visual_bench_timer = 12.0
        SyncToNativePlugin(true)
        hud_dirty_now = true
    end,
    SaveCustomSlot = function(slot_idx)
        local ok = SaveUserCustomSlot(slot_idx)
        if ok then
            HS_SHARE.ExportJsonPresetLibrary()
            toast_msg = L("已保存方案至自存槽 ", "Saved Look to Slot ", "カスタムスロットに保存: ", "사용자 슬롯에 저장됨: ") .. tostring(slot_idx)
            toast_timer = 2.5
            hud_dirty_now = true
            if type(HS_PanelNotifySync) == "function" then HS_PanelNotifySync() end
        end
        return ok
    end,
    LoadCustomSlot = function(slot_idx)
        local ok = LoadUserCustomSlot(slot_idx)
        if ok then
            toast_msg = L("已载入自存槽 ", "Loaded Custom Slot ", "カスタムスロットを読込: ", "사용자 슬롯 불러옴: ") .. tostring(slot_idx)
            toast_timer = 2.5
            hud_dirty_now = true
        end
        return ok
    end,
    PreviewShareCode = function(scheme_name)
        return HS_SHARE.EncodeCurrentShareCode(scheme_name)
    end,
    ExportShareCode = function(scheme_name)
        local code, diffs, cname, base_id = HS_SHARE.EncodeCurrentShareCode(scheme_name)
        if #cname > 0 then HS_SHARE.current_scheme_name = cname end
        local copied = HS_SHARE.TryWriteClipboard(code)
        return code, copied, diffs, cname, base_id
    end,
    ValidateShareCode = function(raw_str)
        return HS_SHARE.ValidateSharePayload(raw_str)
    end,
    ImportShareCode = function(raw_str)
        local ok, err, staged = HS_SHARE.ImportSharePayloadTransactional(raw_str)
        if ok then
            local lbl = (staged and #staged.name > 0) and (": " .. staged.name) or ""
            toast_msg = L("已校验并导入方案", "Imported visual preset", "プリセットを検証・インポートしました", "프리셋 검증 및 가져오기 완료") .. lbl
            toast_timer = 3.0
        end
        return ok, err, staged
    end,
    UndoLastImport = function()
        local ok = HS_SHARE.UndoLastShareImport()
        if ok then
            toast_msg = L("已撤销导入，恢复原配置", "Reverted to previous config", "インポートを取り消し元の設定に復元しました", "가져오기를 취소하고 이전 설정으로 복원했습니다")
            toast_timer = 2.5
        end
        return ok
    end,
    ExportJsonLibrary = function()
        local payload, cnt = HS_SHARE.ExportJsonPresetLibrary()
        toast_msg = string.format(L(
            "已导出 JSON 方案库 (%s套)",
            "Exported JSON library (%s)",
            "JSON プリセットを書き出しました (%s件)",
            "JSON 프리셋 라이브러리 내보냄 (%s개)"
        ), tostring(cnt))
        toast_timer = 2.5
        hud_dirty_now = true
        return payload, cnt
    end,
    ReloadJsonLibrary = function(cb)
        return HS_SHARE.ReloadJsonPresetLibrary(cb)
    end,
    ReadClipboard = HS_SHARE.TryReadClipboard,
    SetClipboard = HS_SHARE.TryWriteClipboard,
    StartLookMatch = function(mode_str, on_complete)
        return HS_SHARE.Look.Start(mode_str, { copy_code = false, on_complete = on_complete })
    end,
    GetLookCapabilities = function()
        local fnCaps = rawget(GLOBAL, "HyperSmooth_GetLookCapabilities")
        if type(fnCaps) == "function" then
            local ok, caps = pcall(fnCaps)
            if ok and type(caps) == "table" then return caps end
        end
        return {}
    end,
    GetExtSnapshot = function()
        if type(HS_ExtRuntime) == "table" and type(HS_ExtRuntime.GetSnapshot) == "function" then
            return HS_ExtRuntime.GetSnapshot()
        end
        return { abi_version = 1, master_bypass = false, total_count = 0, active_count = 0, fault_count = 0, total_gpu_ms = 0, plugins = {} }
    end,
    SetExtPluginEnabled = function(id, enabled)
        if type(HS_ExtRuntime) == "table" then
            return HS_ExtRuntime.SetPluginEnabled(id, enabled)
        end
        return false, "ext runtime unavailable"
    end,
    SetExtPluginParam = function(id, key, val)
        if type(HS_ExtRuntime) == "table" then
            return HS_ExtRuntime.SetPluginParam(id, key, val)
        end
        return false, "ext runtime unavailable"
    end,
    ResetExtPlugin = function(id)
        if type(HS_ExtRuntime) == "table" then
            return HS_ExtRuntime.ResetPlugin(id)
        end
        return false, "ext runtime unavailable"
    end,
    SetExtMasterBypass = function(bypass)
        if type(HS_ExtRuntime) == "table" then
            return HS_ExtRuntime.SetMasterBypass(bypass)
        end
        return false
    end,
    ResetTune = function()
        SnapshotFlagsToCustom()
        for tk, b in pairs(TUNE_BOUNDS) do
            vis_tune[tk] = b.default
        end
        custom_vis_flags.tone = HasAnyGradingTune(vis_tune)
        custom_vis_flags.clean_filter = HasAnyCleanFilterTune(vis_tune)
        current_visual_preset = HasAnyCustomActive() and 3 or 0
        HS_CFG.active_builtin_id = nil
        SyncToNativePlugin(true)
        hud_dirty_now = true
    end,
    PreviewHitFeel = function()
        if HS_HITFEEL ~= nil then
            return HS_HITFEEL.PreviewImpact()
        end
        return false
    end,
    ToggleSkeletal = function()
        current_skeletal_tween = not current_skeletal_tween
        SyncToNativePlugin(true)
        toast_msg = L("240帧补帧 -> ", "240Hz Smooth -> ", "240Hz補間 -> ", "240Hz 보간 -> ")
            .. (current_skeletal_tween and L("开", "ON", "オン", "켜짐") or L("关", "OFF", "オフ", "꺼짐"))
        toast_timer = 2.5
        hud_dirty_now = true
    end,
    ToggleLowLatency = function()
        current_low_latency = not current_low_latency
        SyncToNativePlugin(true)
        toast_msg = L("低延迟模式 -> ", "Low Latency -> ", "低遅延モード -> ", "저지연 모드 -> ")
            .. (current_low_latency and L("开", "ON", "オン", "켜짐") or L("关", "OFF", "オフ", "꺼짐"))
        toast_timer = 2.5
        hud_dirty_now = true
    end,
    ToggleClipCursor = function()
        HS_CFG.clip_cursor = not (HS_CFG.clip_cursor == true)
        SyncToNativePlugin(true)
        toast_msg = L("双屏防甩出鼠标锁 -> ", "Dual-Monitor Cursor Lock -> ", "マルチモニタカーソルロック -> ", "듀얼모니터 커서 잠금 -> ")
            .. (HS_CFG.clip_cursor
                and L("开 (ESC/切屏自动解锁)", "ON (Auto-unlocks on Pause/Alt+Tab)", "オン (ポーズ/Alt+Tabで自動解除)", "켜짐 (일시정지/Alt+Tab 자동해제)")
                or L("关", "OFF", "オフ", "꺼짐"))
        toast_timer = 2.8
        hud_dirty_now = true
    end,
    CycleHudMode = CycleHudStateWithToast,
    SetModLang = function(code)
        local norm = NormalizeLangCode(code)
        if norm ~= nil then
            current_mod_lang = norm
            hud_dirty_now = true
            SyncToNativePlugin(true)
            if type(HS_PanelNotifySync) == "function" then
                HS_PanelNotifySync()
            end
        end
        return current_mod_lang, ResolveUiLang()
    end,
    SetHardwareTier = function(tier)
        local t = tonumber(tier)
        if type(tier) == "string" then
            local lo = string.lower(tier)
            if lo == "low" or lo == "0" then t = 0
            elseif lo == "unleashed" or lo == "high" or lo == "2" then t = 2
            elseif lo == "balanced" or lo == "1" then t = 1 end
        end
        if type(t) ~= "number" then return false end
        t = math.floor(t)
        if t < 0 then t = 0 elseif t > 2 then t = 2 end
        HS_CFG.hardware_tier = t
        SyncToNativePlugin(true)
        local hw_labels = {
            [0] = L("省电低配", "Low Spec", "省電力・低スペック", "저사양 절전"),
            [1] = L("均衡标准", "Balanced", "バランス標準", "균형 표준"),
            [2] = L("高端全解放", "Unleashed", "ハイエンド解放", "하이엔드 최대"),
        }
        toast_msg = L("硬件性能档位 -> ", "Hardware Tier -> ", "ハードウェア帯 -> ", "하드웨어 등급 -> ") .. (hw_labels[t] or tostring(t))
        toast_timer = 2.8
        hud_dirty_now = true
        return true
    end,
    StartModProfiler = function(sec)
        local fnProf = rawget(GLOBAL, "c_hsprof")
        if type(fnProf) == "function" then
            return fnProf(tonumber(sec) or 3)
        end
        return false
    end,
    GetModProfilerState = function()
        return HS_PROF_STATE
    end,
    GetSnapshot = function()
        local has_dll = HasNativePlugin()
        local avg_fps, low1_fps = last_hud_avg_fps, last_hud_low1_fps
        local busy_ms, vram_mb = 0, 0
        local ex_act, cur_lat, orig_lat = false, 3, 3
        local vfx_ok, light_ok, lm_scale = false, false, 0.5
        local render_backend = "D3D9"
        local vb_hit_pct, vb_kb = 0.0, 0.0
        local net_connected, ping_avg, ping_last, loss_cur, rpc_imm, rpc_off_ch0 = false, -1, -1, 0.0, 0, 0
        local async_save_active, async_save_ok, async_save_comp = false, 0, 0

        local fnStats = rawget(GLOBAL, "HyperSmooth_GetFrameStats")
        if type(fnStats) == "function" then
            local ok, a, l1 = pcall(fnStats)
            if ok and type(a) == "number" and a > 0 then
                avg_fps = a
                low1_fps = (type(l1) == "number" and l1 > 0) and l1 or a
            end
        end
        local fnPerf = rawget(GLOBAL, "HyperSmooth_GetVisualPerf")
        if type(fnPerf) == "function" then
            local ok, _, _, _, _, _, bMs, _, vCur = pcall(fnPerf)
            if ok then
                busy_ms = type(bMs) == "number" and bMs or 0
                vram_mb = type(vCur) == "number" and vCur or 0
            end
        end
        local fnVis = rawget(GLOBAL, "HyperSmooth_GetVisualStats")
        if type(fnVis) == "function" then
            local ok, _, _, _, _, lms = pcall(fnVis)
            if ok and type(lms) == "number" then
                lm_scale = lms
            end
        end
        local fnLat = rawget(GLOBAL, "HyperSmooth_GetLatencyStats")
        if type(fnLat) == "function" then
            local ok, ea, cl, ol, _, _, vo, _, _, _, _, lo = pcall(fnLat)
            if ok then
                ex_act   = ea == true
                cur_lat  = type(cl) == "number" and cl or 3
                orig_lat = type(ol) == "number" and ol or 3
                vfx_ok   = vo == true
                light_ok = lo == true
            end
        end
        local fnBe = rawget(GLOBAL, "HyperSmooth_GetRenderBackend")
        if type(fnBe) == "function" then
            local okB, rawBe = pcall(fnBe)
            if okB then
                render_backend = IsRenderBackendOpenGL(rawBe) and "GL" or "D3D9"
            end
        end
        local fnVb = rawget(GLOBAL, "HyperSmooth_GetVbPoolStats")
        if type(fnVb) == "function" then
            local okV, vh, vm, _, _, _, vkb = pcall(fnVb)
            if okV then
                local tot = (vh or 0) + (vm or 0)
                vb_hit_pct = (tot > 0) and (100.0 * (vh or 0) / tot) or 0.0
                vb_kb = type(vkb) == "number" and vkb or 0.0
            end
        end
        local fnNet = rawget(GLOBAL, "HyperSmooth_GetNetStats")
        if type(fnNet) == "function" then
            local okN, nConn, pAvg, pLast, lCur, _, _, _, _, rImm, rOff = pcall(fnNet)
            if okN then
                net_connected = nConn == true
                ping_avg      = type(pAvg) == "number" and pAvg or -1
                ping_last     = type(pLast) == "number" and pLast or -1
                loss_cur      = type(lCur) == "number" and lCur or 0.0
                rpc_imm       = type(rImm) == "number" and rImm or 0
                rpc_off_ch0   = type(rOff) == "number" and rOff or 0
            end
        end
        local fnSav = rawget(GLOBAL, "HyperSmooth_GetAsyncSaveStats")
        if type(fnSav) == "function" then
            local okS, sAct, _, sOk, _, sComp = pcall(fnSav)
            if okS then
                async_save_active = sAct == true
                async_save_ok     = type(sOk) == "number" and sOk or 0
                async_save_comp   = type(sComp) == "number" and sComp or 0
            end
        end

        local dll_status, dll_ver, expected_dll_ver = GetDllVersionStatus()
        local hw_info = {
            tier            = HS_CFG.hardware_tier,
            cores           = 0,
            ram_mb          = 0,
            gl_major        = 0,
            gl_minor        = 0,
            persistent_ring = false,
            vb_max_mb       = 0,
            sc_max_mb       = 0,
            vb_used_kb      = 0,
            sc_used_kb      = 0,
            anim_shed       = 0,
        }
        local fnHw = rawget(GLOBAL, "HyperSmooth_GetHardwareInfo")
        if type(fnHw) == "function" then
            local okH, ht, hc, hram, hmaj, hmin, hpr, hvb, hsc, hvbu, hscu, hshed = pcall(fnHw)
            if okH then
                hw_info.tier            = type(ht) == "number" and ht or HS_CFG.hardware_tier
                hw_info.cores           = type(hc) == "number" and hc or 0
                hw_info.ram_mb          = type(hram) == "number" and hram or 0
                hw_info.gl_major        = type(hmaj) == "number" and hmaj or 0
                hw_info.gl_minor        = type(hmin) == "number" and hmin or 0
                hw_info.persistent_ring = hpr == true
                hw_info.vb_max_mb       = type(hvb) == "number" and hvb or 0
                hw_info.sc_max_mb       = type(hsc) == "number" and hsc or 0
                hw_info.vb_used_kb      = type(hvbu) == "number" and hvbu or 0
                hw_info.sc_used_kb      = type(hscu) == "number" and hscu or 0
                hw_info.anim_shed       = type(hshed) == "number" and hshed or 0
            end
        end

        local clarity_stats = {
            grade      = (current_visual_preset == 0) and 0 or (HS_CFG.clarity_grade or 0),
            supported  = false,
            active     = false,
            gpu_ms     = 0.0,
            hdr_lm     = false,
            shadow_res = 0,
            vram_mb    = 0.0,
        }
        local fnClarSt = rawget(GLOBAL, "HyperSmooth_GetClarityStats")
        if type(fnClarSt) == "function" then
            local okC, cg, csup, cact, cgms, chdr, csh, cvram = pcall(fnClarSt)
            if okC then
                clarity_stats.grade      = type(cg) == "number" and cg or clarity_stats.grade
                clarity_stats.supported  = csup == true
                clarity_stats.active     = cact == true
                clarity_stats.gpu_ms     = type(cgms) == "number" and cgms or 0.0
                clarity_stats.hdr_lm     = chdr == true
                clarity_stats.shadow_res = type(csh) == "number" and csh or 0
                clarity_stats.vram_mb    = type(cvram) == "number" and cvram or 0.0
            end
        end

        local gi_stats = {
            available = type(rawget(GLOBAL, "HyperSmooth_SetGiConfig")) == "function",
            mode      = (current_visual_preset == 0) and 0 or ClampTuneValue("gi_mode", GetActiveVisTune().gi_mode),
            active    = false,
            l2_ready  = false,
            gpu_ms    = 0.0,
            lights    = 0,
            walls     = 0,
        }
        local fnGiSt = rawget(GLOBAL, "HyperSmooth_GetGiStats")
        if type(fnGiSt) == "function" then
            local okG, gm, gact, gl2, ggms, glc, gwc = pcall(fnGiSt)
            if okG then
                gi_stats.mode     = type(gm) == "number" and gm or gi_stats.mode
                gi_stats.active   = (gact == true or gact == 1)
                gi_stats.l2_ready = (gl2 == true or gl2 == 1)
                gi_stats.gpu_ms   = type(ggms) == "number" and ggms or 0.0
                gi_stats.lights   = type(glc) == "number" and glc or 0
                gi_stats.walls    = type(gwc) == "number" and gwc or 0
            end
        end

        return {
            preset            = current_visual_preset,
            flags             = GetActiveVisualFlags(),
            tune              = GetActiveVisTune(),
            bounds            = TUNE_BOUNDS,
            bundles           = (type(HS_PanelApi.GetBundles) == "function") and HS_PanelApi.GetBundles() or {},
            ui_mode           = (type(HS_UI) == "table" and HS_UI.mode) or "simple",
            panel_scale       = (type(HS_PanelApi.GetPanelScale) == "function") and HS_PanelApi.GetPanelScale() or 1.0,
            bcas_coexist      = IsExternalBcasActive(),
            has_world_studio  = HasNativeWorldStudio(),
            slot_saved        = {
                [1] = custom_slots[1] ~= nil,
                [2] = custom_slots[2] ~= nil,
                [3] = custom_slots[3] ~= nil,
            },
            scheme_name       = HS_SHARE.current_scheme_name,
            active_builtin_id = HS_SHARE.GetActiveBuiltinId(),
            has_undo          = HS_SHARE.last_import_undo ~= nil,
            has_clip_write    = type(rawget(GLOBAL, "HyperSmooth_SetClipboard")) == "function",
            json_lib_count    = #HS_SHARE.json_named_library,
            skeletal          = current_skeletal_tween,
            low_latency       = current_low_latency,
            clip_cursor       = HS_CFG.clip_cursor == true,
            hud_show          = current_show_fps_hud,
            hud_mode          = current_hud_mode,
            mod_lang          = current_mod_lang,
            ui_lang           = ResolveUiLang(),
            ui_zh             = ResolveUiIsZh(),
            has_dll           = has_dll,
            dll_status        = dll_status,
            dll_ver           = dll_ver,
            expected_dll_ver  = expected_dll_ver,
            avg_fps           = avg_fps,
            low1_fps          = low1_fps,
            busy_ms           = busy_ms,
            vram_mb           = vram_mb,
            d3d9ex_active     = ex_act,
            cur_lat           = cur_lat,
            orig_lat          = orig_lat,
            vfx_ok            = vfx_ok,
            light_ok          = light_ok,
            lm_scale          = lm_scale,
            render_backend    = render_backend,
            vb_hit_pct        = vb_hit_pct,
            vb_kb             = vb_kb,
            net_connected     = net_connected,
            ping_avg          = ping_avg,
            ping_last         = ping_last,
            loss_cur          = loss_cur,
            rpc_imm           = rpc_imm,
            rpc_off_ch0       = rpc_off_ch0,
            async_save_active = async_save_active,
            async_save_ok     = async_save_ok,
            async_save_comp   = async_save_comp,
            flick_rescues     = latency_stats.flick_rescues,
            map_skip          = latency_stats.map_skip,
            placer_skip       = latency_stats.placer_skip,
            deploy_skip       = latency_stats.deploy_skip,
            hardware_tier     = HS_CFG.hardware_tier,
            hw_info           = hw_info,
            clarity_grade     = (current_visual_preset == 0) and 0 or (HS_CFG.clarity_grade or 0),
            clarity_strength  = HS_CFG.clarity_strength or 1.00,
            clarity_stats     = clarity_stats,
            gi_stats          = gi_stats,
            prof_state        = HS_PROF_STATE,
        }
    end,
}

rawset(GLOBAL, "c_hsgi", function(mode, strength)
    if mode == nil and strength == nil then
        local snap = HS_PanelApi.GetSnapshot()
        local gs = snap.gi_stats or {}
        local tn = snap.tune or {}
        local m = ClampTuneValue("gi_mode", tn.gi_mode)
        local s = ClampTuneValue("gi_strength", tn.gi_strength)
        local gi_names = {
            [0] = L("关闭 (0)", "Off (0)", "オフ (0)", "꺼짐 (0)"),
            [1] = L("L1 暖光反弹 (1)", "L1 Warm Bounce (1)", "L1 暖色バウンス (1)", "L1 웜 바운스 (1)"),
            [2] = L("L2 实时全局光 (2)", "L2 Radiance Cascades (2)", "L2 リアルタイムGI (2)", "L2 실시간 GI (2)"),
        }
        GLOBAL.print(string.format(L(
            "[HyperShade GI] 模式=%s | 强度=%.0f%% | 运行=%s | L2就绪=%s | 耗时=%.2fms | 光源=%d | 墙体=%d | 用法: c_hsgi(0|1|2, [0.0..1.5])",
            "[HyperShade GI] mode=%s | Str=%.0f%% | active=%s | L2Ready=%s | GPU=%.2fms | Lights=%d | Walls=%d | usage: c_hsgi(0|1|2, [0.0..1.5])",
            "[HyperShade GI] モード=%s | 強度=%.0f%% | 稼働=%s | L2準備=%s | GPU=%.2fms | 光源=%d | 壁=%d | 用法: c_hsgi(0|1|2, [0.0..1.5])",
            "[HyperShade GI] 모드=%s | 강도=%.0f%% | 활성=%s | L2준비=%s | GPU=%.2fms | 광원=%d | 벽=%d | 사용법: c_hsgi(0|1|2, [0.0..1.5])"
        ),
            gi_names[m] or tostring(m),
            s * 100.0,
            (gs.active == true) and "ON" or "OFF",
            (gs.l2_ready == true) and "YES" or "NO",
            gs.gpu_ms or 0.0,
            gs.lights or 0,
            gs.walls or 0))
        return m
    end
    if type(strength) == "number" then
        HS_PanelApi.SetTune("gi_strength", strength)
    end
    if mode ~= nil then
        HS_PanelApi.SetGiMode(mode)
    end
    return ClampTuneValue("gi_mode", GetActiveVisTune().gi_mode)
end)

rawset(GLOBAL, "c_hsclarity", function(grade, strength)
    if grade == nil and strength == nil then
        local snap = HS_PanelApi.GetSnapshot()
        local cs = snap.clarity_stats or {}
        local g = snap.clarity_grade or 0
        local cl_names = {
            [0] = L("原版 (0)", "Vanilla (0)", "バニラ (0)", "바닐라 (0)"),
            [1] = L("清晰 (1)", "HD Clarity (1)", "クリア (1)", "선명 (1)"),
            [2] = L("超清 (2)", "UltraHD (2)", "ウルトラHD (2)", "초고화질 (2)"),
            [3] = L("蓝光 (3)", "BluRay 4K (3)", "ブルーレイ4K (3)", "블루레이 4K (3)"),
        }
        GLOBAL.print(string.format(L(
            "[HyperSmooth 清晰度] 当前=%s | 强度=%.0f%% | GPU计算=%s(就绪=%s) %.2fms | 16F HDR光照=%s | 阴影=%d | 额外显存=%.1fMB | 用法: c_hsclarity(0|1|2|3, [0.20..1.50])",
            "[HyperSmooth Clarity] current=%s | Str=%.0f%% | GPU Compute=%s(ready=%s) %.2fms | 16F HDR LM=%s | Shadow=%d | ExtraVRAM=%.1fMB | usage: c_hsclarity(0|1|2|3, [0.20..1.50])",
            "[HyperSmooth 解像感] 現在=%s | 強度=%.0f%% | GPU計算=%s(準備=%s) %.2fms | 16F HDR照明=%s | 影=%d | 追加VRAM=%.1fMB | 用法: c_hsclarity(0|1|2|3, [0.20..1.50])",
            "[HyperSmooth 선명도] 현재=%s | 강도=%.0f%% | GPU연산=%s(준비=%s) %.2fms | 16F HDR조명=%s | 그림자=%d | 추가VRAM=%.1fMB | 사용법: c_hsclarity(0|1|2|3, [0.20..1.50])"
        ),
            cl_names[g] or tostring(g),
            (snap.clarity_strength or 1.00) * 100.0,
            (cs.active == true) and "ON" or "OFF",
            (cs.supported == true) and "YES" or "NO",
            cs.gpu_ms or 0.0,
            (cs.hdr_lm == true) and "RGBA16" or "RGBA8",
            cs.shadow_res or 0,
            cs.vram_mb or 0.0))
        return g
    end
    if type(strength) == "number" then
        HS_PanelApi.SetClarityStrength(strength)
    end
    if grade == nil then
        return HS_CFG.clarity_grade or 0
    end
    local ok = HS_PanelApi.SetClarityGrade(grade)
    if ok then
        local g = HS_CFG.clarity_grade or 0
        local cl_names = {
            [0] = L("原版 (0)", "Vanilla (0)", "バニラ (0)", "바닐라 (0)"),
            [1] = L("清晰 (1·1080p精修)", "HD Clarity (1)", "クリア (1·1080p)", "선명 (1·1080p)"),
            [2] = L("超清 (2·2K GPU重构)", "UltraHD Compute (2)", "ウルトラHD (2·2K GPU)", "초고화질 (2·2K GPU)"),
            [3] = L("蓝光 (3·4K母带超采)", "BluRay 4K (3)", "ブルーレイ4K (3)", "블루레이 4K (3)"),
        }
        GLOBAL.print(string.format(L(
            "[HyperSmooth 清晰度] 已切换为 -> %s (重构强度 %.0f%%)",
            "[HyperSmooth Clarity] Switched to -> %s (Strength %.0f%%)",
            "[HyperSmooth 解像感] 切替完了 -> %s (強度 %.0f%%)",
            "[HyperSmooth 선명도] 전환 완료 -> %s (강도 %.0f%%)"
        ),
            cl_names[g] or tostring(g),
            (HS_CFG.clarity_strength or 1.00) * 100.0))
    else
        GLOBAL.print(L(
            "[HyperSmooth 清晰度] 无效参数，请传 0(原版) / 1(清晰) / 2(超清) / 3(蓝光)",
            "[HyperSmooth Clarity] Invalid argument; use 0 (vanilla), 1 (hd), 2 (ultrahd), or 3 (bluray)",
            "[HyperSmooth 解像感] 無効な引数です。0(バニラ) / 1(クリア) / 2(ウルトラHD) / 3(ブルーレイ) を指定してください",
            "[HyperSmooth 선명도] 잘못된 인수입니다. 0(바닐라) / 1(선명) / 2(초고화질) / 3(블루레이) 중 하나를 입력하세요"
        ))
    end
    return ok
end)

rawset(GLOBAL, "c_hstier", function(tier)
    local tier_names = {
        [0] = L("省电低配 (0)", "Low (0)", "低スペック (0)", "저사양 (0)"),
        [1] = L("均衡标准 (1)", "Balanced (1)", "バランス (1)", "균형 (1)"),
        [2] = L("高端全解放 (2)", "Unleashed (2)", "ハイエンド解放 (2)", "최대 성능 (2)"),
    }
    if tier == nil then
        local snap = HS_PanelApi.GetSnapshot()
        local hw = snap.hw_info or {}
        local t = snap.hardware_tier or 1
        GLOBAL.print(string.format(L(
            "[HyperSmooth 硬件档位] 当前=%s | CPU=%d核 | 内存=%.1fGB | OpenGL=%d.%d | AZDO持久环形缓冲=%s | VBPool=%dMB ShadowCache=%dMB | 用法: c_hstier(0|1|2)",
            "[HyperSmooth HW Tier] current=%s | CPU=%d cores | RAM=%.1fGB | GL=%d.%d | AZDO=%s | VBPool=%dMB ShadowCache=%dMB | usage: c_hstier(0|1|2)",
            "[HyperSmooth HW帯] 現在=%s | CPU=%dコア | RAM=%.1fGB | GL=%d.%d | AZDO=%s | VBPool=%dMB ShadowCache=%dMB | 用法: c_hstier(0|1|2)",
            "[HyperSmooth HW 등급] 현재=%s | CPU=%d코어 | RAM=%.1fGB | GL=%d.%d | AZDO=%s | VBPool=%dMB ShadowCache=%dMB | 사용법: c_hstier(0|1|2)"
        ),
            tier_names[t] or tostring(t),
            hw.cores or 0, (hw.ram_mb or 0) / 1024.0, hw.gl_major or 0, hw.gl_minor or 0,
            (hw.persistent_ring == true) and "ON" or "OFF",
            hw.vb_max_mb or 0, hw.sc_max_mb or 0))
        return t
    end
    local ok = HS_PanelApi.SetHardwareTier(tier)
    if ok then
        local t = HS_CFG.hardware_tier
        GLOBAL.print(L(
            "[HyperSmooth 硬件档位] 已切换为 -> ",
            "[HyperSmooth HW Tier] Switched to -> ",
            "[HyperSmooth HW帯] 切替完了 -> ",
            "[HyperSmooth HW 등급] 전환 완료 -> "
        ) .. (tier_names[t] or tostring(t)))
    else
        GLOBAL.print(L(
            "[HyperSmooth 硬件档位] 无效参数，请传 0(低配) / 1(均衡) / 2(高端解放)",
            "[HyperSmooth HW Tier] Invalid argument; use 0 (low), 1 (balanced), or 2 (unleashed)",
            "[HyperSmooth HW帯] 無効な引数です。0(低) / 1(標準) / 2(最大) を指定してください",
            "[HyperSmooth HW 등급] 잘못된 인수입니다. 0(저사양) / 1(균형) / 2(최대) 중 하나를 입력하세요"
        ))
    end
    return ok
end)

-- v2.9.5 Panel redesign: plain-language "bundle" switches for Simple mode + persisted UI mode & panel scale
HS_UI = { mode = "simple", scale = tonumber(GetModConfigData("panel_scale")) or 1.00 }
if HS_UI.scale < 0.75 or HS_UI.scale > 1.50 then HS_UI.scale = 1.00 end
if TheSim and type(TheSim.GetPersistentString) == "function" then
    TheSim:GetPersistentString("hypersmooth_ui.cfg", function(ok_u, str_u)
        if ok_u and (str_u == "pro" or str_u == "simple") then
            HS_UI.mode = str_u
        end
    end)
    TheSim:GetPersistentString("hypersmooth_panel_scale.cfg", function(ok_s, str_s)
        local sv = ok_s and tonumber(str_s) or nil
        if sv and sv >= 0.75 and sv <= 1.50 then
            HS_UI.scale = math.floor(sv * 20 + 0.5) / 20
        end
    end)
end

function HS_PanelApi.GetPanelScale()
    local sv = tonumber(HS_UI.scale) or 1.00
    if sv < 0.75 then sv = 0.75 elseif sv > 1.50 then sv = 1.50 end
    return sv
end

function HS_PanelApi.StepPanelScale(delta)
    local sv = HS_PanelApi.GetPanelScale() + (tonumber(delta) or 0)
    sv = math.floor(sv * 20 + 0.5) / 20
    if sv < 0.75 then sv = 0.75 elseif sv > 1.50 then sv = 1.50 end
    HS_UI.scale = sv
    if TheSim and type(TheSim.SetPersistentString) == "function" then
        TheSim:SetPersistentString("hypersmooth_panel_scale.cfg", string.format("%.2f", sv), false)
    end
    return sv
end

function HS_PanelApi.ResetPanelScale()
    HS_UI.scale = 1.00
    if TheSim and type(TheSim.SetPersistentString) == "function" then
        TheSim:SetPersistentString("hypersmooth_panel_scale.cfg", "1.00", false)
    end
    return 1.00
end

function HS_PanelApi.GetUiMode()
    return HS_UI.mode
end

function HS_PanelApi.SetUiMode(m)
    if m ~= "pro" and m ~= "simple" then return false end
    HS_UI.mode = m
    if TheSim and type(TheSim.SetPersistentString) == "function" then
        TheSim:SetPersistentString("hypersmooth_ui.cfg", m, false)
    end
    return true
end

function HS_PanelApi.GetBundles()
    local fl = GetActiveVisualFlags()
    local tn = GetActiveVisTune()
    return {
        smooth  = current_skeletal_tween == true,
        lowlat  = current_low_latency == true,
        clarity = fl.cas == true,
        glow    = fl.soft_bloom == true,
        world3d = ClampTuneValue("shadow_density", tn.shadow_density) > 0.001
            or ClampTuneValue("surface_light", tn.surface_light) > 0.001
            or ClampTuneValue("water_refl_str", tn.water_refl_str) > 0.001,
        hitfeel = current_visual_preset ~= 0 and ClampTuneValue("hitfeel_enabled", tn.hitfeel_enabled) > 0.5,
    }
end

function HS_PanelApi.ToggleBundle(id)
    local b = HS_PanelApi.GetBundles()
    if id == "smooth" then
        HS_PanelApi.ToggleSkeletal()
    elseif id == "lowlat" then
        HS_PanelApi.ToggleLowLatency()
    elseif id == "clarity" or id == "glow" then
        local keys = (id == "clarity") and { "cas", "af16", "mip_sharp" } or { "soft_bloom", "ao" }
        local target = not b[id]
        local fl = GetActiveVisualFlags()
        for i = 1, #keys do
            if (fl[keys[i]] == true) ~= target then
                HS_PanelApi.ToggleVisualFlag(keys[i])
                fl = GetActiveVisualFlags()
            end
        end
    elseif id == "world3d" then
        local on = not b.world3d
        ApplyTuneValue("surface_light", on and 0.75 or 0.0, true)
        ApplyTuneValue("shadow_density", on and 0.45 or 0.0, true)
        ApplyTuneValue("water_refl_str", on and 0.48 or 0.0, true)
        ApplyTuneValue("wind_sway_enabled", on and 1 or 0, true)
        ApplyTuneValue("vfx_fire_embers", on and 0.85 or 0.0, true)
        ApplyTuneValue("vfx_ambient_motes", on and 0.75 or 0.0, true)
        ApplyTuneValue("vol_lightrays", on and 0.85 or 0.0, true)
        ApplyTuneValue("vol_cloud_shade", on and 0.85 or 0.0, true)
        ApplyTuneValue("vol_canopy_shade", on and 0.75 or 0.0, true)
        ApplyTuneValue("ocean_pbr", on and 0.80 or 0.0, true)
        ApplyTuneValue("ocean_sky_refl", on and 0.70 or 0.0, true)
        ApplyTuneValue("ocean_sun_glow", on and 0.75 or 0.0, true)
        ApplyTuneValue("vol_edge_fog", on and 0.85 or 0.0, true)
        ApplyTuneValue("vol_ground_fog", on and 0.70 or 0.0, true)
        if on then ApplyTuneValue("shadow_point_lights", 1, true) end
        SyncToNativePlugin(true)
    elseif id == "hitfeel" then
        local on = not b.hitfeel
        HS_PanelApi.ToggleTuneBool("hitfeel_enabled")
        ApplyTuneValue("vfx_footsteps", on and 0.80 or 0.0)
    else
        return false
    end
    return true
end

rawset(GLOBAL, "c_hshud", function(arg1, arg2)
    for _, a in ipairs({ arg1, arg2 }) do
        if type(a) == "string" then
            local s = a:lower()
            local norm = NormalizeLangCode(s)
            if norm ~= nil then
                current_mod_lang = norm
            elseif s == "simple" or s == "compact" or s == "min" then
                current_hud_mode = "simple"
                current_show_fps_hud = true
            elseif s == "detail" or s == "detailed" or s == "full" then
                current_hud_mode = "detail"
                current_show_fps_hud = true
            elseif s == "on" or s == "show" then
                current_show_fps_hud = true
            elseif s == "off" or s == "hide" then
                current_show_fps_hud = false
            end
        elseif type(a) == "boolean" then
            current_show_fps_hud = a
        end
    end
    if arg1 == nil and arg2 == nil then
        current_show_fps_hud = true
        current_hud_mode = (current_hud_mode == "detail") and "simple" or "detail"
    end
    SyncToNativePlugin(true)
    hud_dirty_now = true
    local ui_lang = ResolveUiLang()
    local mode_lbl = not current_show_fps_hud
        and L("已隐藏", "Hidden", "非表示", "숨김")
        or (current_hud_mode == "detail"
            and L("详细模式", "Detailed", "詳細", "상세 모드")
            or L("简洁模式", "Compact", "シンプル", "간단 모드"))
    local lang_lbl
    if type(HS_Locale) == "table" and type(HS_Locale.LangDisplayName) == "function" then
        lang_lbl = HS_Locale.LangDisplayName(current_mod_lang, ui_lang)
    elseif current_mod_lang == "zh" then
        lang_lbl = "简体中文"
    elseif current_mod_lang == "en" then
        lang_lbl = "English"
    elseif current_mod_lang == "ja" then
        lang_lbl = "日本語"
    elseif current_mod_lang == "ko" then
        lang_lbl = "한국어"
    else
        local auto_map = { zh = "跟随游戏(中文)", en = "Auto(EN)", ja = "自動(日本語)", ko = "자동(한국어)" }
        lang_lbl = auto_map[ui_lang] or "Auto(EN)"
    end
    if GLOBAL.print then
        GLOBAL.print(string.format(L(
            "[HyperSmooth] HUD=%s | 语言=%s",
            "[HyperSmooth] HUD=%s | Lang=%s",
            "[HyperSmooth] HUD=%s | 言語=%s",
            "[HyperSmooth] HUD=%s | 언어=%s"
        ), mode_lbl, lang_lbl))
    end
end)

local active_key_handlers = {}

function HS_ApplyKeyBind(action_name, keycode)
    local prev = active_key_handlers[action_name]
    if prev and prev.Remove then
        prev:Remove()
    end
    active_key_handlers[action_name] = nil

    local action_fn = HOTKEY_ACTIONS[action_name]
    if type(action_fn) ~= "function" or type(keycode) ~= "number" or not TheInput then
        return
    end
    if keycode >= 1000 then
        if TheInput.AddMouseButtonHandler then
            active_key_handlers[action_name] = TheInput:AddMouseButtonHandler(function(btn, down)
                if btn == keycode and down and CanTriggerInGameHotkey() then
                    action_fn()
                end
            end)
        end
    else
        if TheInput.AddKeyUpHandler then
            active_key_handlers[action_name] = TheInput:AddKeyUpHandler(keycode, function()
                if CanTriggerInGameHotkey() then
                    action_fn()
                end
            end)
        end
    end
end

--------------------------------------------------------------------------------
-- OptionsScreen Lazy Controls (cuts ~1,240 C++ UI Entities from open/close!)
-- & Honest 1% Low Transition Guard (holds ring only on Pause/Fade/Modal Menu;
-- 100% raw & unfiltered during live HUD gameplay including T-key & combat!)
--------------------------------------------------------------------------------
local function InstallOptionsScreenLazyControls()
    local ok_opt, OptionsScreen = pcall(GLOBAL.require, "screens/redux/optionsscreen")
    if not (ok_opt and type(OptionsScreen) == "table") or OptionsScreen._hs_lazy_ctrl_patched then
        return
    end
    if type(OptionsScreen._CollectKeyboardControlWidgets) ~= "function" or
       type(OptionsScreen._CollectControllerControlWidgets) ~= "function" then
        return
    end
    OptionsScreen._hs_lazy_ctrl_patched = true

    local orig_collect_kb     = OptionsScreen._CollectKeyboardControlWidgets
    local orig_collect_ctrl   = OptionsScreen._CollectControllerControlWidgets
    local orig_update_menu    = OptionsScreen.UpdateMenu
    local orig_refresh_ctrl   = OptionsScreen.RefreshControls
    local orig_load_default   = OptionsScreen.LoadDefaultControls
    local orig_on_mapped      = OptionsScreen.OnControlMapped
    local orig_rebuild_ctrl   = OptionsScreen._RebuildControllerControls
    local orig_become_active  = OptionsScreen.OnBecomeActive

    local function EnsureKbControls(scr)
        if not scr or not scr._hs_kb_lazy or not scr.kb_controllist then
            return false
        end
        scr._hs_kb_lazy = false
        local list = scr.kb_controllist
        local mod_items = {}
        if type(list.items) == "table" then
            for i = 1, #list.items do
                mod_items[i] = list.items[i]
            end
        end
        scr._hs_force_kb = true
        local ok_b = pcall(orig_collect_kb, scr)
        scr._hs_force_kb = false
        if not ok_b or type(scr.kb_controlwidgets) ~= "table" then
            scr.kb_controlwidgets = scr.kb_controlwidgets or {}
            return false
        end
        local merged = {}
        for i = 1, #scr.kb_controlwidgets do
            local w = scr.kb_controlwidgets[i]
            if w then
                list:AddChild(w)
                merged[#merged + 1] = w
            end
        end
        for i = 1, #mod_items do
            merged[#merged + 1] = mod_items[i]
        end
        if list.scroll_bar_container and list.scroll_bar_container.MoveToFront then
            list.scroll_bar_container:MoveToFront()
        end
        list:SetList(merged, true)
        return true
    end

    local function EnsureControllerControls(scr)
        if not scr or not scr._hs_ctrl_lazy or not scr.controller_controllist then
            return false
        end
        scr._hs_ctrl_lazy = false
        local list = scr.controller_controllist
        local mod_items = {}
        if type(list.items) == "table" then
            for i = 1, #list.items do
                mod_items[i] = list.items[i]
            end
        end
        scr._hs_force_ctrl = true
        local ok_b = pcall(orig_collect_ctrl, scr)
        scr._hs_force_ctrl = false
        if not ok_b or type(scr.controller_controlwidgets) ~= "table" then
            scr.controller_controlwidgets = scr.controller_controlwidgets or {}
            return false
        end
        local merged = {}
        for i = 1, #scr.controller_controlwidgets do
            local w = scr.controller_controlwidgets[i]
            if w then
                list:AddChild(w)
                merged[#merged + 1] = w
            end
        end
        for i = 1, #mod_items do
            merged[#merged + 1] = mod_items[i]
        end
        if list.scroll_bar_container and list.scroll_bar_container.MoveToFront then
            list.scroll_bar_container:MoveToFront()
        end
        list:SetList(merged, true)
        return true
    end

    local function EnsureActiveControls(scr)
        if not scr then return false end
        local dev_id = (scr.deviceSpinner and scr.deviceSpinner.GetSelectedData)
            and scr.deviceSpinner:GetSelectedData() or 0
        if dev_id ~= nil and dev_id ~= 0 then
            return EnsureControllerControls(scr)
        end
        return EnsureKbControls(scr)
    end

    OptionsScreen._CollectKeyboardControlWidgets = function(scr, ...)
        if not scr._hs_force_kb then
            scr.kb_controlwidgets = {}
            scr._hs_kb_lazy = true
            return
        end
        return orig_collect_kb(scr, ...)
    end

    OptionsScreen._CollectControllerControlWidgets = function(scr, ...)
        if not scr._hs_force_ctrl then
            scr.controller_controlwidgets = {}
            scr._hs_ctrl_lazy = true
            return
        end
        return orig_collect_ctrl(scr, ...)
    end

    if type(orig_update_menu) == "function" then
        OptionsScreen.UpdateMenu = function(scr, ...)
            if scr and scr.selected_tab == "controls" and EnsureActiveControls(scr) then
                if type(scr.RefreshControls) == "function" then
                    scr:RefreshControls()
                    return
                end
            end
            return orig_update_menu(scr, ...)
        end
    end

    if type(orig_refresh_ctrl) == "function" then
        OptionsScreen.RefreshControls = function(scr, ...)
            if scr and scr.selected_tab == "controls" then
                EnsureActiveControls(scr)
            end
            local r1, r2 = orig_refresh_ctrl(scr, ...)
            if scr and (scr._hs_kb_lazy or scr._hs_ctrl_lazy) and
               scr.integratedbackpackSpinner and scr.deviceSpinner and
               scr.deviceSpinner.GetSelectedData then
                local dev_id = scr.deviceSpinner:GetSelectedData()
                if dev_id == 0 then
                    scr.integratedbackpackSpinner:Enable()
                    if scr.integratedbackpackSpinner.selectedIndex then
                        scr.integratedbackpackSpinner:SetSelectedIndex(scr.integratedbackpackSpinner.selectedIndex)
                    end
                else
                    scr.integratedbackpackSpinner:Disable()
                    local opt_s = GLOBAL.STRINGS and GLOBAL.STRINGS.UI and GLOBAL.STRINGS.UI.OPTIONS
                    if opt_s and opt_s.INTEGRATEDBACKPACK_ENABLED then
                        scr.integratedbackpackSpinner:UpdateText(opt_s.INTEGRATEDBACKPACK_ENABLED)
                    end
                end
            end
            return r1, r2
        end
    end

    if type(orig_load_default) == "function" then
        OptionsScreen.LoadDefaultControls = function(scr, ...)
            EnsureKbControls(scr)
            EnsureActiveControls(scr)
            return orig_load_default(scr, ...)
        end
    end

    if type(orig_on_mapped) == "function" then
        OptionsScreen.OnControlMapped = function(scr, ...)
            EnsureActiveControls(scr)
            return orig_on_mapped(scr, ...)
        end
    end

    if type(orig_rebuild_ctrl) == "function" then
        OptionsScreen._RebuildControllerControls = function(scr, ...)
            scr._hs_ctrl_lazy = false
            scr._hs_force_ctrl = true
            local ok_r, r1, r2 = pcall(orig_rebuild_ctrl, scr, ...)
            scr._hs_force_ctrl = false
            if not ok_r then GLOBAL.error(r1, 0) end
            return r1, r2
        end
    end

    if type(orig_become_active) == "function" then
        OptionsScreen.OnBecomeActive = function(scr, ...)
            if scr and scr.default_section == "CONTROLSCHEME" then
                EnsureControllerControls(scr)
            end
            return orig_become_active(scr, ...)
        end
    end
end

if type(AddGamePostInit) == "function" then
    AddGamePostInit(function()
        pcall(InstallOptionsScreenLazyControls)
    end)
else
    pcall(InstallOptionsScreenLazyControls)
end

-- Track 2C: Smart IME Shield + Focus Modifier Self-Heal
-- Tracks active TextEdit widgets & HUD gameplay state so C++ detaches IME during WASD gameplay
-- (preventing fullscreen CJK IME key swallowing) and restores IME cleanly in chat/console/menus.
local hs_active_textedits = (type(setmetatable) == "function") and setmetatable({}, { __mode = "k" }) or {}

local function ComputeTextEditActive(fe)
    if type(pairs) == "function" then
        for w, _ in pairs(hs_active_textedits) do
            local valid = true
            if type(w.IsValid) == "function" then
                local ok, v = pcall(w.IsValid, w)
                if ok and not v then valid = false end
            end
            if not valid or w.editing ~= true then
                hs_active_textedits[w] = nil
            else
                return true
            end
        end
    end
    if fe and type(fe.GetFocusWidget) == "function" then
        local ok, fw = pcall(fe.GetFocusWidget, fe)
        if ok and type(fw) == "table" and fw.editing == true then
            return true
        end
    end
    return false
end

local function SyncImeTextInputState(opt_fe)
    local fnIme = rawget(GLOBAL, "HyperSmooth_SetTextInputActive")
    if type(fnIme) ~= "function" then return end
    local fe = opt_fe or rawget(GLOBAL, "TheFrontEnd")
    local scr = (fe and fe.GetActiveScreen) and fe:GetActiveScreen() or nil
    local is_hud = (scr ~= nil and scr.name == "HUD")
    local is_fading = (fe ~= nil and fe.fadedir ~= nil)
    local fnPaused = rawget(GLOBAL, "IsPaused")
    local is_paused = (type(fnPaused) == "function" and fnPaused() == true)
    local fnInGame = rawget(GLOBAL, "InGamePlay")
    local in_world = (type(fnInGame) == "function" and fnInGame() == true) or is_hud
    local in_gameplay = (in_world and is_hud and not is_fading and not is_paused) and true or false
    local text_active = ComputeTextEditActive(fe)
    local ok, need_flush = pcall(fnIme, text_active, in_gameplay)
    if ok and need_flush then
        local ip = rawget(GLOBAL, "TheInputProxy")
        if ip and type(ip.FlushInput) == "function" then
            pcall(ip.FlushInput, ip)
        end
    end
end

if type(AddClassPostConstruct) == "function" then
    AddClassPostConstruct("widgets/textedit", function(self)
        if type(self) ~= "table" then return end
        local function UpdateWidgetEditing(w, fallback)
            local is_ed
            if type(w.editing) == "boolean" then
                is_ed = w.editing
            else
                is_ed = (fallback == true)
            end
            hs_active_textedits[w] = is_ed and true or nil
            SyncImeTextInputState()
        end
        if type(self.SetEditing) == "function" and not self._hs_ime_setedit_hooked then
            self._hs_ime_setedit_hooked = true
            local orig_set = self.SetEditing
            self.SetEditing = function(w, editing, ...)
                local r1, r2, r3 = orig_set(w, editing, ...)
                UpdateWidgetEditing(w, editing)
                return r1, r2, r3
            end
        end
        if type(self.OnBeginEditing) == "function" and not self._hs_ime_begin_hooked then
            self._hs_ime_begin_hooked = true
            local orig_begin = self.OnBeginEditing
            self.OnBeginEditing = function(w, ...)
                local r1, r2, r3 = orig_begin(w, ...)
                UpdateWidgetEditing(w, true)
                return r1, r2, r3
            end
        end
        if type(self.OnStopEditing) == "function" and not self._hs_ime_stop_hooked then
            self._hs_ime_stop_hooked = true
            local orig_stop = self.OnStopEditing
            self.OnStopEditing = function(w, ...)
                local r1, r2, r3 = orig_stop(w, ...)
                UpdateWidgetEditing(w, false)
                return r1, r2, r3
            end
        end
        if type(self.Kill) == "function" and not self._hs_ime_kill_hooked then
            self._hs_ime_kill_hooked = true
            local orig_kill = self.Kill
            self.Kill = function(w, ...)
                hs_active_textedits[w] = nil
                SyncImeTextInputState()
                return orig_kill(w, ...)
            end
        end
    end)
end

local function InstallStatsTransitionGuard()
    local fe = rawget(GLOBAL, "TheFrontEnd")
    if not (fe and type(fe.Update) == "function") or fe._hs_stats_hold_hooked then
        return
    end
    fe._hs_stats_hold_hooked = true
    local last_hold = nil
    local function SyncHold(self_fe)
        local fnHold = rawget(GLOBAL, "HyperSmooth_SetStatsHold")
        local scr = self_fe.GetActiveScreen and self_fe:GetActiveScreen() or nil
        if scr and type(fnHold) == "function" then
            local is_hud = (scr.name == "HUD")
            local is_fading = (self_fe.fadedir ~= nil)
            local fnPaused = rawget(GLOBAL, "IsPaused")
            local is_paused = (type(fnPaused) == "function" and fnPaused() == true)
            local want_hold = not (is_hud and not is_fading and not is_paused)
            if want_hold ~= last_hold then
                last_hold = want_hold
                pcall(fnHold, want_hold)
            end
        end
        SyncImeTextInputState(self_fe)
    end

    local orig_update = fe.Update
    fe.Update = function(self_fe, dt, ...)
        SyncHold(self_fe)
        local r1, r2, r3 = orig_update(self_fe, dt, ...)
        SyncHold(self_fe)
        return r1, r2, r3
    end
    if type(fe.Fade) == "function" then
        local orig_fade = fe.Fade
        fe.Fade = function(self_fe, ...)
            local r1, r2, r3 = orig_fade(self_fe, ...)
            SyncHold(self_fe)
            return r1, r2, r3
        end
    end
    if type(fe.PushScreen) == "function" then
        local orig_push = fe.PushScreen
        fe.PushScreen = function(self_fe, ...)
            local r1, r2, r3 = orig_push(self_fe, ...)
            SyncHold(self_fe)
            return r1, r2, r3
        end
    end
    if type(fe.PopScreen) == "function" then
        local orig_pop = fe.PopScreen
        fe.PopScreen = function(self_fe, ...)
            local r1, r2, r3 = orig_pop(self_fe, ...)
            SyncHold(self_fe)
            return r1, r2, r3
        end
    end
end

if type(AddGamePostInit) == "function" then
    AddGamePostInit(function()
        pcall(InstallStatsTransitionGuard)
    end)
end

if type(modimport) == "function" then
    pcall(modimport, "keybind")
    pcall(modimport, "hs_panel")
end
