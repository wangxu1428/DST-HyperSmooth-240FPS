-- =============================================================================
-- DST HyperCore Server v1.6.0 — Layer 2 (Zero-Divergence), Layer 3 & 60Hz SimTick
-- =============================================================================
-- Runs strictly on server master simulation (TheNet:GetIsServer() / IsMasterSim).
-- Safe to install or uninstall at any time: zero save-format lock-in.
-- =============================================================================

local G = GLOBAL
local rawget = G.rawget
local rawset = G.rawset
local pcall = G.pcall
local type = G.type
local tostring = G.tostring
local string = G.string
local math = G.math
local print = G.print
local ipairs = G.ipairs
local pairs = G.pairs
if not (G.TheNet and G.TheNet:GetIsServer()) then
    return
end

local current_server_lang = "auto"

local function IsServerHostChinese()
    local lt = rawget(G, "LanguageTranslator")
    if type(lt) == "table" and type(lt.defaultlang) == "string" and #lt.defaultlang > 0 then
        local dl = lt.defaultlang
        if dl == "zh" or dl == "zhr" or dl == "zht" then
            return true
        end
        if dl ~= "en" then
            return false
        end
    end
    local strings = rawget(G, "STRINGS")
    local opt_str = type(strings) == "table" and type(strings.UI) == "table" and strings.UI.OPTIONS or nil
    if type(opt_str) == "table" and type(opt_str.ENABLED) == "string" then
        return opt_str.ENABLED == "启用" or opt_str.ENABLED == "啟用"
    end
    return false
end

local function ResolveServerIsZh()
    if current_server_lang == "zh" then return true end
    if current_server_lang == "en" then return false end
    return IsServerHostChinese()
end

rawset(G, "c_hyperlang", function(lang)
    if type(lang) == "string" then
        local s = lang:lower()
        if s == "zh" or s == "cn" then
            current_server_lang = "zh"
        elseif s == "en" or s == "eng" then
            current_server_lang = "en"
        elseif s == "auto" then
            current_server_lang = "auto"
        end
    end
    local zh = ResolveServerIsZh()
    local tag = current_server_lang == "zh" and "简体中文"
        or (current_server_lang == "en" and "English" or (zh and "自动检测(中文)" or "Auto(English)"))
    print(zh and ("[HyperCore 服务端] 控制台输出语言 -> " .. tag)
             or ("[HyperCore Server] Console output language -> " .. tag))
end)

local OPT_FAST_DUMPER       = GetModConfigData("opt_fast_dumper")
local OPT_MERM_RETARGET     = GetModConfigData("opt_merm_retarget")
local OPT_STAGGERED_WAKE    = GetModConfigData("opt_staggered_wake")
local OPT_LAZY_PERISHABLE   = GetModConfigData("opt_lazy_perishable")
local OPT_OFFLINE_AUTOSTACK = GetModConfigData("opt_offline_autostack")
local OPT_WILD_BEEFALO_CAP  = GetModConfigData("opt_wild_beefalo_cap") or 0
local OPT_SIM_60HZ          = GetModConfigData("opt_sim_60hz") == true
local OPT_HARDWARE_TIER     = GetModConfigData("hardware_tier")
if OPT_HARDWARE_TIER == nil then OPT_HARDWARE_TIER = 1 end
local OPT_REPLICA_PACING    = GetModConfigData("opt_replica_pacing")
if OPT_REPLICA_PACING == nil then OPT_REPLICA_PACING = -1 end
-- [Base-1] Default 30Hz fast packet dispatch
local OPT_NET30 = GetModConfigData("opt_net30")
if OPT_NET30 == nil then OPT_NET30 = true end
-- [Base-2] Elastic 60Hz policy: "auto" | "overload" | "force"
local OPT_SIM60_POLICY = GetModConfigData("opt_sim60_policy")
if type(OPT_SIM60_POLICY) ~= "string" or (OPT_SIM60_POLICY ~= "auto" and OPT_SIM60_POLICY ~= "overload" and OPT_SIM60_POLICY ~= "force") then
    OPT_SIM60_POLICY = "auto"
end
-- [Base-4] HUD telemetry broadcast (HyperCoreProto/ServerTelemetry)
local OPT_TELEMETRY_BROADCAST = GetModConfigData("opt_telemetry_broadcast")
if OPT_TELEMETRY_BROADCAST == nil then OPT_TELEMETRY_BROADCAST = true end

-- Internal Lua telemetry counters
local HC_LUA_STATS = {
    merm_retarget_shortcircuits = 0,
    merm_retarget_filtered_calls = 0,
    merm_retarget_mod_preserved = 0,
    staggered_wakes = 0,
    perish_paused_now = 0,
    perish_syncs = 0,
    perish_mod_yields = 0,
    autostack_merges = 0,
    beefalo_cap_blocks = 0,
    fastdump_hits = 0,
    fastdump_fallbacks = 0,
    sim_tick_rate = 30,
    hardware_tier = 1,
    replica_pacing_budget = -1,
    builder_memo_hits = 0,
    builder_memo_misses = 0,
    -- [Base-1/2/4] Net-30Hz + elastic 60Hz + mixed-client shield + telemetry
    net_tick_mode = 30,
    sim60_reason = 0,
    sim60_ups = 0,
    sim60_downs = 0,
    sim60_mixed_downgrades = 0,
    sim60_client_acks = 0,
    sim60_unacked_snapshot = 0,
    sim60_mixed_snapshot = 0,
    telemetry_sends = 0,
}
rawset(G, "HyperCoreLuaStats", HC_LUA_STATS)

local _hcSetHwTier = rawget(G, "HyperCore_SetHardwareTier")
if type(_hcSetHwTier) == "function" then
    local ok_ht, _, applied_ht = pcall(_hcSetHwTier, OPT_HARDWARE_TIER)
    if ok_ht and type(applied_ht) == "number" then
        HC_LUA_STATS.hardware_tier = applied_ht
    end
end

local _hcSetRepPace = rawget(G, "HyperCore_SetReplicaPacing")
if type(_hcSetRepPace) == "function" and type(OPT_REPLICA_PACING) == "number" and OPT_REPLICA_PACING >= 0 then
    local ok_rp, _, applied_rp = pcall(_hcSetRepPace, OPT_REPLICA_PACING)
    if ok_rp and type(applied_rp) == "number" then
        HC_LUA_STATS.replica_pacing_budget = applied_rp
    end
end

-- Register shared RPC namespace (id=1) without duplicating slot if client mod co-loaded in same VM
-- NOTE: Klei's GetClientModRPC(ns, name) does NOT nil-check CLIENT_MOD_RPC[ns]; inspect table directly!
local _hc_rpc_tbl = rawget(G, "CLIENT_MOD_RPC")
local _hc_rpc_ns = type(_hc_rpc_tbl) == "table" and _hc_rpc_tbl["HyperCoreProto"] or nil
if type(_hc_rpc_ns) ~= "table" or _hc_rpc_ns["SimTickRate"] == nil then
    AddClientModRPCHandler("HyperCoreProto", "SimTickRate", function() end)
end

-- Dynamic GetTime / GetStaticTime wrapper so 60Hz SimTick never reads a stale boot-time upvalue.
-- Supports BOTH Dedicated Server (iphlpapi.dll -> HyperCore_*) AND No-Caves Local Host (dinput8.dll -> HyperSmooth_*).
local _hcGetSimTick = rawget(G, "HyperCore_GetSimTickRate") or rawget(G, "HyperSmooth_GetSimTickRate")
local _hcSetSimTick = rawget(G, "HyperCore_SetSimTickRate") or rawget(G, "HyperSmooth_SetSimTickRate")
local active_sim_hz = (type(_hcGetSimTick) == "function") and _hcGetSimTick() or 30
if OPT_SIM_60HZ and type(_hcSetSimTick) == "function" then
    if _hcSetSimTick(60) then
        active_sim_hz = 60
    end
end
HC_LUA_STATS.sim_tick_rate = active_sim_hz

if active_sim_hz == 60 then
    rawset(G, "GetTime", function()
        return G.TheSim:GetTick() * G.TheSim:GetTickTime()
    end)
    rawset(G, "GetStaticTime", function()
        return G.TheSim:GetStaticTick() * G.TheSim:GetTickTime()
    end)
    -- Replicate "hypercore_sim60" tag on ALL world_network prefabs (surface/caves/events)
    -- AND send ClientModRPC on player join for 100% reliable client auto-negotiation!
    -- NOTE: tags and the join SimTickRate use the LIVE active_sim_hz so an elastic
    -- 60->30 downgrade is never contradicted by a stale boot-time literal.
    for _, net_prefab in ipairs({ "forest_network", "cave_network", "lavaarena_network", "quagmire_network", "world" }) do
        AddPrefabPostInit(net_prefab, function(inst)
            if active_sim_hz == 60 then
                inst:AddTag("hypercore_sim60")
            end
        end)
    end
    AddSimPostInit(function()
        local w = G.TheWorld
        if w ~= nil and w.ismastersim then
            if active_sim_hz == 60 then
                w:AddTag("hypercore_sim60")
                if w.net ~= nil then
                    w.net:AddTag("hypercore_sim60")
                end
            end
            -- The guarded protocol listener below owns join RPC delivery so a
            -- duplicate raw SendModRPCToClient path cannot bypass handshake policy.
        end
    end)
end

-- =============================================================================
-- [Base-1] Default 30Hz Fast Packet Dispatch mode (native plugin; silent no-op)
-- =============================================================================
-- Raises the server RakNet network snapshot tick rate from vanilla 15Hz to 30Hz
-- at 30Hz sim (U=30(1)); at 60Hz the native side auto-syncs U=60(1) and restores
-- FAST 30Hz (never 15Hz) on rollback. Missing DLL => pure no-op, zero errors.
local _hcSetNetTickMode = rawget(G, "HyperCore_SetNetTickRateMode")
local function ApplyNetTickRateMode()
    local fn = _hcSetNetTickMode
    if type(fn) ~= "function" then return false end
    local want = OPT_NET30 and 30 or 15
    local ok, applied = pcall(fn, want)
    if ok and applied == true then
        HC_LUA_STATS.net_tick_mode = want
        return true
    end
    return false
end
ApplyNetTickRateMode()
AddSimPostInit(ApplyNetTickRateMode)

local _hcVersion = rawget(G, "HyperCore_Version")
local has_native = (type(_hcVersion) == "function")
if ResolveServerIsZh() then
    print(string.format("[HyperCore 服务端] 已加载 v1.6.0 | 原生插件=%s | 逻辑刻=%dHz 硬件档位=%d | 极速存档=%s 鱼人修复=%s 错峰苏醒=%s 惰性腐烂=%s 自动堆叠=%s 野牛上限=%d",
        has_native and _hcVersion() or "未安装",
        active_sim_hz, HC_LUA_STATS.hardware_tier,
        tostring(OPT_FAST_DUMPER), tostring(OPT_MERM_RETARGET), tostring(OPT_STAGGERED_WAKE),
        tostring(OPT_LAZY_PERISHABLE), tostring(OPT_OFFLINE_AUTOSTACK), OPT_WILD_BEEFALO_CAP))
else
    print(string.format("[HyperCore Server] Loaded v1.6.0 | NativeDLL=%s | SimTick=%dHz HWTier=%d | FastDump=%s MermFix=%s StaggerWake=%s LazyPerish=%s AutoStack=%s WildBeefaloCap=%d",
        has_native and _hcVersion() or "none",
        active_sim_hz, HC_LUA_STATS.hardware_tier,
        tostring(OPT_FAST_DUMPER), tostring(OPT_MERM_RETARGET), tostring(OPT_STAGGERED_WAKE),
        tostring(OPT_LAZY_PERISHABLE), tostring(OPT_OFFLINE_AUTOSTACK), OPT_WILD_BEEFALO_CAP))
end

-- Dynamic Lua 5.1 32-bit unsigned bitmask builder for causal 3-channel RPC QoS
local function RegisterServerRpcQosMasks()
    local fnSetMasks = rawget(G, "HyperCore_SetRpcChannelMasks")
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

    local srv_tbl = rawget(G, "RPC")
    local cli_tbl = rawget(G, "CLIENT_RPC")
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

G.HyperCore_RegisterRpcQosMasks = RegisterServerRpcQosMasks
RegisterServerRpcQosMasks()
AddSimPostInit(RegisterServerRpcQosMasks)

-- =============================================================================
-- [Base-3] Urgent-Input Micro-Flush Masks (built ONLY from GLOBAL.RPC NAMES)
-- =============================================================================
-- Categories (contract §4): Movement -> Attack -> ActionCancel -> Equip.
-- Every lookup is guarded by type(id)=="number" and 1 <= id < 64; no invented ids.
-- 32-bit halves are packed exactly like RegisterServerRpcQosMasks above.
local HC_MOVEMENT_RPC_NAMES = {
    "DirectWalking", "DragWalking", "StopWalking", "StartHop", "SteerBoat",
    "ControllerAltActionButtonPoint",
}
local HC_ATTACK_RPC_NAMES = {
    "LeftClick", "RightClick", "ActionButton", "ControllerAttackButton",
    "RepeatHeldAction",
}
local HC_CANCEL_RPC_NAMES = {
    "StopControl", "StopAllControls", "ClearActionHold", "ReturnActiveItem",
}
local HC_EQUIP_RPC_NAMES = {
    "EquipActiveItem", "EquipActionItem", "SwapEquipWithActiveItem",
    "TakeActiveItemFromEquipSlot",
}

local function PackRpcNameHalves(names, rpc_tbl)
    local lo, hi = 0, 0
    if type(rpc_tbl) ~= "table" then return lo, hi end
    local seen = {}
    for _, name in ipairs(names) do
        local id = rpc_tbl[name]
        if type(id) == "number" and id >= 1 and id < 64 and math.floor(id) == id and not seen[id] then
            seen[id] = true
            if id < 32 then
                lo = lo + (2 ^ id)
            else
                hi = hi + (2 ^ (id - 32))
            end
        end
    end
    return lo, hi
end

local function RegisterServerInputFlushMasks()
    local fnSetFlush = rawget(G, "HyperCore_SetInputFlushMasks")
    if type(fnSetFlush) ~= "function" then return end
    local rpc_tbl = rawget(G, "RPC")
    if type(rpc_tbl) ~= "table" then return end
    local mLo, mHi = PackRpcNameHalves(HC_MOVEMENT_RPC_NAMES, rpc_tbl)
    local aLo, aHi = PackRpcNameHalves(HC_ATTACK_RPC_NAMES, rpc_tbl)
    local cLo, cHi = PackRpcNameHalves(HC_CANCEL_RPC_NAMES, rpc_tbl)
    local eLo, eHi = PackRpcNameHalves(HC_EQUIP_RPC_NAMES, rpc_tbl)
    pcall(fnSetFlush, mLo, mHi, aLo, aHi, cLo, cHi, eLo, eHi)
end

G.HyperCore_RegisterInputFlushMasks = RegisterServerInputFlushMasks
RegisterServerInputFlushMasks()
AddSimPostInit(RegisterServerInputFlushMasks)

-- =============================================================================
-- [Base-2 / Base-4] Elastic 60Hz State Machine + Mixed-Client Shield + Telemetry
-- =============================================================================
-- Reason codes: 0=steady 1=overload 2=mixed_client 3=recovering 4=force 5=disabled 6=capability_query
local HC_REASON_NAMES = {
    [0] = "steady", [1] = "overload", [2] = "mixed_client",
    [3] = "recovering", [4] = "force", [5] = "disabled", [6] = "capability_query",
}
local HC_SIM60_HIGH_EMA      = 14.5
local HC_SIM60_HIGH_P95      = 16.0
local HC_SIM60_LOW_EMA       = 10.5
local HC_SIM60_LOW_P95       = 12.5
local HC_SIM60_HIGH_SAMPLES  = 3
local HC_SIM60_LOW_SAMPLES   = 20
local HC_SIM60_COOLDOWN_SEC  = 10.0
local HC_SHIELD_GRACE_SEC    = 8.0

-- Pure/deterministic transition function (REQUIRED GLOBAL API for tests; production
-- calls this exact closure below, so tested behaviour == shipped behaviour).
-- state  = { mixed, unacked, low_streak, high_streak, cooldown_left, sim_hz, last_reason }
-- sample = { sim_hz, net_hz, ema, p95, overload, unacked, mixed, policy, dt }
-- decision = { action = "up"|"down"|"none", reason = 0..5, hz = 30|60 }
local function HyperCore_Sim60Step(state, sample)
    local st = (type(state) == "table") and state or {}
    local sp = (type(sample) == "table") and sample or {}
    -- Local numeric sanitizer; NaN-safe (x ~= x) and never mutates inputs/globals.
    local function Num(v, default)
        if type(v) == "number" and v == v then return v end
        return default
    end
    local cur_hz = Num(sp.sim_hz, Num(st.sim_hz, 30))
    if cur_hz >= 60 then cur_hz = 60 else cur_hz = 30 end
    local ema = Num(sp.ema, 0)
    local p95 = Num(sp.p95, 0)
    local overload = Num(sp.overload, 0)
    local mixed = Num(sp.mixed, Num(st.mixed, 0))
    local unacked = Num(sp.unacked, Num(st.unacked, 0))
    local policy = (type(sp.policy) == "string") and sp.policy or "auto"
    local dt = Num(sp.dt, 1.0)
    if dt <= 0 or dt > 60 then dt = 1.0 end
    local low_streak = Num(st.low_streak, 0)
    local high_streak = Num(st.high_streak, 0)
    local cooldown_left = Num(st.cooldown_left, 0)
    local last_reason = Num(st.last_reason, 0)
    if low_streak < 0 then low_streak = 0 end
    if high_streak < 0 then high_streak = 0 end
    if cooldown_left > 0 then
        cooldown_left = cooldown_left - dt
        if cooldown_left < 0 then cooldown_left = 0 end
    end

    local decision = { action = "none", reason = 0, hz = cur_hz }
    local next_state = {
        mixed = mixed,
        unacked = unacked,
        low_streak = low_streak,
        high_streak = high_streak,
        cooldown_left = cooldown_left,
        sim_hz = cur_hz,
        last_reason = last_reason,
    }

    local function Commit(new_hz, new_reason)
        decision.action = (new_hz == 60) and "up" or "down"
        decision.reason = new_reason
        decision.hz = new_hz
        next_state.sim_hz = new_hz
        next_state.cooldown_left = HC_SIM60_COOLDOWN_SEC
        next_state.low_streak = 0
        next_state.high_streak = 0
        next_state.last_reason = new_reason
        return decision, next_state
    end

    -- policy "force": never auto-transition (manual c_hyper60 only).
    if policy == "force" then
        decision.reason = 4
        next_state.last_reason = 4
        return decision, next_state
    end

    if cur_hz >= 60 then
        -- Mixed/vanilla client conflict downgrades immediately (no 3-sample streak needed).
        -- policy "overload" disables the shield (operator accepts the risk).
        if policy ~= "overload" and mixed > 0 then
            return Commit(30, 2)
        end
        local high_now = (ema > HC_SIM60_HIGH_EMA) or (p95 > HC_SIM60_HIGH_P95) or (overload >= 2)
        if high_now then
            high_streak = high_streak + 1
        else
            high_streak = 0
        end
        next_state.high_streak = high_streak
        next_state.low_streak = 0
        if high_streak >= HC_SIM60_HIGH_SAMPLES and cooldown_left <= 0 then
            return Commit(30, 1)
        end
        return decision, next_state
    end

    -- 30Hz: upgrade only after N consecutive low samples, clean clients and cooldown expiry.
    local low_now = (ema < HC_SIM60_LOW_EMA) and (p95 < HC_SIM60_LOW_P95) and (overload <= 0)
    if low_now then
        low_streak = low_streak + 1
    else
        low_streak = 0
    end
    next_state.low_streak = low_streak
    next_state.high_streak = 0
    local clean = (mixed <= 0) and (unacked <= 0)
    if policy == "overload" then clean = true end
    if low_streak >= HC_SIM60_LOW_SAMPLES and clean and cooldown_left <= 0 then
        return Commit(60, 3)
    end
    return decision, next_state
end

rawset(G, "HyperCore_Sim60Step", HyperCore_Sim60Step)

local HC_SIM60_STATE = {
    mixed = 0, unacked = 0, low_streak = 0, high_streak = 0,
    cooldown_left = 0, sim_hz = active_sim_hz, last_reason = 0,
}
local HC_CLIENTS = {}          -- userid -> { ack, proto, sim_hz, compatible, join_t, warned }
local HC_SIM60_RUNTIME = { task = nil, world = nil, dynamic_time = false }

local function HC_Now()
    local fn = rawget(G, "GetTimeRealSeconds")
    if type(fn) == "function" then
        local ok, t = pcall(fn)
        if ok and type(t) == "number" then return t end
    end
    local fn2 = rawget(G, "GetTime")
    if type(fn2) == "function" then
        local ok, t = pcall(fn2)
        if ok and type(t) == "number" then return t end
    end
    return 0
end

-- Dynamic GetTime/GetStaticTime so a runtime 30 -> 60 transition never reads the
-- stale boot-time tick_time upvalue (identical to the boot-time 60Hz wrapper).
local function HC_EnsureDynamicTime(force)
    if HC_SIM60_RUNTIME.dynamic_time and not force then return end
    local sim = G.TheSim
    if sim == nil then return end
    -- TheSim is a bound engine object (userdata/table) — probe methods defensively.
    local ok_probe = pcall(function() return sim:GetTick(), sim:GetTickTime(), sim:GetStaticTick() end)
    if not ok_probe then return end
    HC_SIM60_RUNTIME.dynamic_time = true
    rawset(G, "GetTime", function()
        return G.TheSim:GetTick() * G.TheSim:GetTickTime()
    end)
    rawset(G, "GetStaticTime", function()
        return G.TheSim:GetStaticTick() * G.TheSim:GetTickTime()
    end)
end

local function HC_SetSim60Tags(on)
    local w = G.TheWorld
    if w == nil or not w.ismastersim then return end
    local has_add = type(w.AddTag) == "function"
    local has_rm = type(w.RemoveTag) == "function"
    if has_add and has_rm then
        if on then w:AddTag("hypercore_sim60") else w:RemoveTag("hypercore_sim60") end
    end
    local net = w.net
    if net ~= nil and type(net.AddTag) == "function" and type(net.RemoveTag) == "function" then
        if on then net:AddTag("hypercore_sim60") else net:RemoveTag("hypercore_sim60") end
    end
end

local function HC_GetClientRpcSlot(name)
    local rpc_tbl = rawget(G, "CLIENT_MOD_RPC")
    local ns = type(rpc_tbl) == "table" and rpc_tbl["HyperCoreProto"] or nil
    if type(ns) ~= "table" or ns[name] == nil then return nil end
    local fn = rawget(G, "GetClientModRPC")
    if type(fn) ~= "function" then return nil end
    local ok, rpc = pcall(fn, "HyperCoreProto", name)
    if ok and type(rpc) == "table" then return rpc end
    return nil
end

local function HC_SendClientRpc(name, userid, ...)
    local rpc = HC_GetClientRpcSlot(name)
    if rpc == nil then return false end
    local fn = rawget(G, "SendModRPCToClient")
    if type(fn) ~= "function" then return false end
    local ok = pcall(fn, rpc, userid, ...)
    return ok
end

local function HC_ReadTelemetry()
    local fn = rawget(G, "HyperCore_GetTelemetry")
    if type(fn) ~= "function" then return nil end
    local ok, a, b, c, d, e, f, g = pcall(fn)
    if not ok then return nil end
    local function N(v)
        if type(v) == "number" and v == v then return v end
        return 0
    end
    return {
        sim_hz = N(a), net_hz = N(b), ema = N(c), p95 = N(d),
        effective_hz = N(e), overload = N(f), micro_flush = N(g),
    }
end

local function HC_ProtocolAckCompatible(rec, ok, expected_hz)
    return rec ~= nil and (ok == true or ok == 1)
        and rec.proto == 2 and (rec.sim_hz == 30 or rec.sim_hz == 60)
        and rec.sim_hz == expected_hz
end
rawset(G, "HyperCore_ProtocolAckCompatible", HC_ProtocolAckCompatible)

local function HC_ShouldSendTelemetry(rec)
    return rec ~= nil and rec.ack == true and rec.compatible == true
        and rec.proto == 2 and (rec.sim_hz == 30 or rec.sim_hz == 60)
end
rawset(G, "HyperCore_ShouldSendTelemetry", HC_ShouldSendTelemetry)

local function HC_SendTelemetryIfCompatible(userid, rec, sim_hz, net_hz, mspt_x10, p95_x10, overload_state, reason_code)
    if not OPT_TELEMETRY_BROADCAST or not HC_ShouldSendTelemetry(rec) then return false end
    return HC_SendClientRpc("ServerTelemetry", userid,
        sim_hz, net_hz, mspt_x10, p95_x10, overload_state, reason_code or 0)
end
rawset(G, "HyperCore_SendTelemetryIfCompatible", HC_SendTelemetryIfCompatible)

local function HC_ClientCompatible(userid)
    local rec = HC_CLIENTS[userid]
    return rec ~= nil and HC_ShouldSendTelemetry(rec)
end

-- Count shielded clients: "mixed" = grace expired without ack (or explicit reject),
-- "unacked" = still inside the 8s handshake grace.
local function HC_CollectClientCounts()
    local now = HC_Now()
    local mixed, unacked = 0, 0
    local players = G.AllPlayers
    if type(players) ~= "table" then return 0, 0 end
    for i = 1, #players do
        local p = players[i]
        if p ~= nil and p.userid ~= nil then
            local rec = HC_CLIENTS[p.userid]
            if rec == nil then
                rec = { ack = false, proto = 0, sim_hz = 0, compatible = nil, join_t = now }
                HC_CLIENTS[p.userid] = rec
                if active_sim_hz == 60 then
                    HC_SendCapabilityQuery(p.userid)
                end
            end
            if HC_ClientCompatible(p.userid) then
                -- Fully validated protocol v2 client: no shield penalty.
            elseif rec.compatible == false then
                mixed = mixed + 1
            elseif (now - rec.join_t) >= HC_SHIELD_GRACE_SEC then
                mixed = mixed + 1
            else
                unacked = unacked + 1
            end
        end
    end
    return mixed, unacked
end

local function HC_BroadcastTelemetry(reason_code)
    if not OPT_TELEMETRY_BROADCAST then return end
    local tel = HC_ReadTelemetry()
    if tel == nil then return end
    local players = G.AllPlayers
    if type(players) ~= "table" then return end
    local sim_hz = math.floor(tel.sim_hz + 0.5)
    if sim_hz ~= 60 then sim_hz = 30 end
    local net_hz = math.floor(tel.net_hz + 0.5)
    local mspt_x10 = math.floor(tel.ema * 10 + 0.5)
    local p95_x10 = math.floor(tel.p95 * 10 + 0.5)
    local overload_state = math.floor(tel.overload + 0.5)
    if overload_state < 0 then overload_state = 0 end
    if overload_state > 2 then overload_state = 2 end
    local sent = 0
    for i = 1, #players do
        local p = players[i]
        if p ~= nil and p.userid ~= nil then
            local rec = HC_CLIENTS[p.userid]
            if HC_SendTelemetryIfCompatible(p.userid, rec,
                    sim_hz, net_hz, mspt_x10, p95_x10, overload_state, reason_code or 0) then
                sent = sent + 1
            end
        end
    end
    if sent > 0 then
        HC_LUA_STATS.telemetry_sends = HC_LUA_STATS.telemetry_sends + sent
    end
end

local function HC_SendCapabilityQuery(userid)
    if userid == nil then return end
    -- SimTickRate is the sole legacy-compatible capability signal. The client
    -- starts its ClientHello after receiving it; no ServerTelemetry is sent here.
    HC_SendClientRpc("SimTickRate", userid, active_sim_hz)
end

local function HC_BroadcastSimTickRate(hz, only_userid)
    local players = G.AllPlayers
    if type(players) ~= "table" then return end
    if only_userid ~= nil then
        HC_SendClientRpc("SimTickRate", only_userid, hz)
        return
    end
    for i = 1, #players do
        local p = players[i]
        if p ~= nil and p.userid ~= nil then
            HC_SendClientRpc("SimTickRate", p.userid, hz)
        end
    end
end

-- Apply a SimTickRate transition: native setter + tags + dynamic time + broadcast.
local function HC_ApplySimHz(hz, reason_code)
    hz = (hz == 60) and 60 or 30
    local fnSet = _hcSetSimTick
    if type(fnSet) ~= "function" then return false end
    if hz == active_sim_hz then
        HC_SetSim60Tags(hz == 60)
        return true
    end
    local ok, applied = pcall(fnSet, hz)
    if not ok or applied == false then return false end
    active_sim_hz = hz
    HC_LUA_STATS.sim_tick_rate = hz
    HC_LUA_STATS.sim60_reason = reason_code or 0
    if hz == 60 then
        HC_EnsureDynamicTime(false)
        HC_LUA_STATS.sim60_ups = HC_LUA_STATS.sim60_ups + 1
    else
        HC_LUA_STATS.sim60_downs = HC_LUA_STATS.sim60_downs + 1
        if (reason_code or 0) == 2 then
            HC_LUA_STATS.sim60_mixed_downgrades = HC_LUA_STATS.sim60_mixed_downgrades + 1
        end
    end
    HC_SetSim60Tags(hz == 60)
    HC_BroadcastSimTickRate(hz, nil)
    if hz == 60 then
        -- Capability query to every online player right after 60Hz activation.
        local players = G.AllPlayers
        if type(players) == "table" then
            for i = 1, #players do
                local p = players[i]
                if p ~= nil and p.userid ~= nil then
                    HC_SendCapabilityQuery(p.userid)
                end
            end
        end
    end
    local zh = ResolveServerIsZh()
    local rname = HC_REASON_NAMES[reason_code or 0] or tostring(reason_code or 0)
    if hz == 30 and (reason_code or 0) == 2 then
        -- Contract-mandated bilingual marker line.
        print(zh and string.format("[HyperCore] 60Hz->30Hz reason=mixed_client（检测到原版/未确认客户端，已自动回退 30Hz）")
                 or string.format("[HyperCore] 60Hz->30Hz reason=mixed_client (vanilla/un-acked client detected, auto reverted to 30Hz)"))
    else
        print(zh and string.format("[HyperCore] 弹性逻辑刻 %dHz -> %dHz reason=%s", (hz == 60 and 30 or 60), hz, rname)
                 or string.format("[HyperCore] Elastic SimTick %dHz -> %dHz reason=%s", (hz == 60 and 30 or 60), hz, rname))
    end
    return true
end

local function HC_OnPlayerJoined(_, player)
    if player == nil or player.userid == nil then return end
    local uid = player.userid
    HC_CLIENTS[uid] = {
        ack = false, proto = 0, sim_hz = 0, compatible = nil,
        join_t = HC_Now(),
    }
    -- Capability query on join (8s grace starts now); harmless for vanilla clients.
    HC_SendCapabilityQuery(uid)
end

local function HC_OnPlayerLeft(_, player)
    if player ~= nil and player.userid ~= nil then
        HC_CLIENTS[player.userid] = nil
    end
end

-- ModRPC (Client -> Server) handlers: guarded registration, no duplicate slots.
local function HC_OnClientHello(sender, proto_version, sim_hz, features)
    local player = (type(sender) == "table" and sender.userid ~= nil) and sender or nil
    local uid = player ~= nil and player.userid or (type(sender) == "string" and sender or nil)
    if uid == nil then return end
    local rec = HC_CLIENTS[uid]
    if rec == nil then
        rec = { join_t = HC_Now() }
        HC_CLIENTS[uid] = rec
    end
    rec.proto = (type(proto_version) == "number") and proto_version or 0
    rec.sim_hz = (type(sim_hz) == "number") and sim_hz or 0
    rec.ack = false
    rec.compatible = (rec.proto == 2) and (rec.sim_hz == 30 or rec.sim_hz == 60)
    if rec.compatible then
        -- A legal ClientHello proves the peer knows protocol v2, but only its
        -- subsequent positive Ack makes it eligible for telemetry/60Hz.
        HC_SendClientRpc("SimTickRate", uid, active_sim_hz)
    end
    HC_LUA_STATS.sim60_client_acks = HC_LUA_STATS.sim60_client_acks + 1
end

local function HC_OnClientAck(sender, ok)
    local player = (type(sender) == "table" and sender.userid ~= nil) and sender or nil
    local uid = player ~= nil and player.userid or (type(sender) == "string" and sender or nil)
    if uid == nil then return end
    local rec = HC_CLIENTS[uid]
    if rec == nil then
        rec = { join_t = HC_Now() }
        HC_CLIENTS[uid] = rec
    end
    rec.ack = (ok == true or ok == 1)
    rec.compatible = HC_ProtocolAckCompatible(rec, ok, active_sim_hz)
    if not rec.compatible then rec.ack = false end
    HC_LUA_STATS.sim60_client_acks = HC_LUA_STATS.sim60_client_acks + 1
end

local function HC_RegisterProtoHandlers()
    local add_mod_rpc = AddModRPCHandler
    if type(add_mod_rpc) == "function" then
        local mod_rpc_tbl = rawget(G, "MOD_RPC")
        local ns = type(mod_rpc_tbl) == "table" and mod_rpc_tbl["HyperCoreProto"] or nil
        if type(ns) ~= "table" or ns["ClientHello"] == nil then
            pcall(add_mod_rpc, "HyperCoreProto", "ClientHello", HC_OnClientHello)
        end
        mod_rpc_tbl = rawget(G, "MOD_RPC")
        ns = type(mod_rpc_tbl) == "table" and mod_rpc_tbl["HyperCoreProto"] or nil
        if type(ns) ~= "table" or ns["ClientAck"] == nil then
            pcall(add_mod_rpc, "HyperCoreProto", "ClientAck", HC_OnClientAck)
        end
    end
    local add_cli_rpc = AddClientModRPCHandler
    if type(add_cli_rpc) == "function" then
        local rpc_tbl = rawget(G, "CLIENT_MOD_RPC")
        local ns = type(rpc_tbl) == "table" and rpc_tbl["HyperCoreProto"] or nil
        if type(ns) ~= "table" or ns["ServerTelemetry"] == nil then
            pcall(add_cli_rpc, "HyperCoreProto", "ServerTelemetry", function() end)
        end
    end
end
HC_RegisterProtoHandlers()

local function HC_ElasticTick()
    local w = G.TheWorld
    if w == nil or not w.ismastersim then return end
    if HC_SIM60_RUNTIME.world ~= nil and HC_SIM60_RUNTIME.world ~= w then
        -- World changed without a clean AddSimPostInit cycle: stop and never leak.
        if HC_SIM60_RUNTIME.task ~= nil then pcall(function() HC_SIM60_RUNTIME.task:Cancel() end) end
        HC_SIM60_RUNTIME.task = nil
        HC_SIM60_RUNTIME.world = nil
        return
    end
    local has_tel = type(rawget(G, "HyperCore_GetTelemetry")) == "function"
    local has_sim_setter = type(_hcSetSimTick) == "function"
    if not has_tel and not (OPT_SIM_60HZ and (has_sim_setter or active_sim_hz == 60)) then
        return
    end

    local mixed, unacked = HC_CollectClientCounts()
    HC_LUA_STATS.sim60_mixed_snapshot = mixed
    HC_LUA_STATS.sim60_unacked_snapshot = unacked

    if OPT_SIM_60HZ then
        local tel = has_tel and HC_ReadTelemetry() or nil
        if tel == nil and (has_sim_setter or active_sim_hz == 60) then
            -- Legacy DLL (beta1..beta4 iphlpapi.dll) or No-Caves Local Host (dinput8.dll)
            -- fallback: neutral MSPT band so mixed-client shield still downgrades 60->30Hz
            -- immediately without blindly auto-upgrading 30->60Hz in the absence of MSPT data.
            tel = {
                sim_hz = active_sim_hz,
                net_hz = (active_sim_hz == 60) and 60 or 15,
                ema = 11.0,
                p95 = 13.0,
                overload = 0,
            }
        end
        if tel ~= nil then
            HC_SIM60_STATE.sim_hz = active_sim_hz
            local sample = {
                sim_hz = active_sim_hz,
                net_hz = tel.net_hz,
                ema = tel.ema,
                p95 = tel.p95,
                overload = tel.overload,
                unacked = unacked,
                mixed = mixed,
                policy = OPT_SIM60_POLICY,
                dt = 1.0,
            }
            local decision, next_state = HyperCore_Sim60Step(HC_SIM60_STATE, sample)
            HC_SIM60_STATE = next_state
            if decision.action ~= "none" then
                if HC_ApplySimHz(decision.hz, decision.reason) then
                    HC_SIM60_STATE.sim_hz = active_sim_hz
                    HC_SIM60_STATE.cooldown_left = HC_SIM60_COOLDOWN_SEC
                    if has_tel then HC_BroadcastTelemetry(decision.reason) end
                else
                    -- Native refused (e.g. missing DLL): keep the state honest.
                    HC_SIM60_STATE.sim_hz = active_sim_hz
                    HC_SIM60_STATE.cooldown_left = HC_SIM60_COOLDOWN_SEC
                end
            end
        end
    end

    if has_tel and OPT_TELEMETRY_BROADCAST then
        local reason = 0
        if not OPT_SIM_60HZ then
            reason = 5
        elseif OPT_SIM60_POLICY == "force" then
            reason = 4
        elseif mixed > 0 then
            reason = 2
        else
            local tel2 = HC_ReadTelemetry()
            if tel2 ~= nil and tel2.overload >= 1 then reason = 1 end
        end
        HC_BroadcastTelemetry(reason)
    end
end

local function HC_StopElasticTask()
    if HC_SIM60_RUNTIME.task ~= nil then
        pcall(function() HC_SIM60_RUNTIME.task:Cancel() end)
        HC_SIM60_RUNTIME.task = nil
    end
    local w = HC_SIM60_RUNTIME.world
    if w ~= nil then
        pcall(function() w:RemoveEventCallback("ms_playerjoined", HC_OnPlayerJoined, w) end)
        pcall(function() w:RemoveEventCallback("ms_playerleft", HC_OnPlayerLeft, w) end)
        pcall(function() w:RemoveEventCallback("ms_worldreset", HC_StopElasticTask, w) end)
    end
    HC_SIM60_RUNTIME.world = nil
    HC_CLIENTS = {}
end

local function HC_StartElasticTask()
    local w = G.TheWorld
    if w == nil or not w.ismastersim then return end
    local has_tel = type(rawget(G, "HyperCore_GetTelemetry")) == "function"
    local has_sim_setter = type(_hcSetSimTick) == "function"
    local need_shield = OPT_SIM_60HZ and (has_sim_setter or active_sim_hz == 60)
    local need_tel = OPT_TELEMETRY_BROADCAST and has_tel
    if not (need_shield or need_tel) then return end
    HC_StopElasticTask()
    HC_SIM60_RUNTIME.world = w
    HC_SIM60_STATE = {
        mixed = 0, unacked = 0, low_streak = 0, high_streak = 0,
        cooldown_left = 0, sim_hz = active_sim_hz, last_reason = 0,
    }
    HC_CLIENTS = {}
    if w.ismastersim then
        w:ListenForEvent("ms_playerjoined", HC_OnPlayerJoined, w)
        w:ListenForEvent("ms_playerleft", HC_OnPlayerLeft, w)
        w:ListenForEvent("ms_worldreset", HC_StopElasticTask, w)
    end
    HC_SIM60_RUNTIME.task = w:DoPeriodicTask(1.0, HC_ElasticTick)
    if active_sim_hz == 60 then
        HC_EnsureDynamicTime(false)
        HC_SetSim60Tags(true)
        HC_RegisterProtoHandlers()
        -- Capability query on 60Hz activation for players already online (e.g. rollback reload).
        local players = G.AllPlayers
        if type(players) == "table" then
            local now = HC_Now()
            for i = 1, #players do
                local p = players[i]
                if p ~= nil and p.userid ~= nil then
                    if HC_CLIENTS[p.userid] == nil then
                        HC_CLIENTS[p.userid] = {
                            ack = false, proto = 0, sim_hz = 0, compatible = nil, join_t = now,
                        }
                    end
                    HC_SendCapabilityQuery(p.userid)
                end
            end
        end
    end
end
AddSimPostInit(HC_StartElasticTask)

-- =============================================================================
-- Console helper: c_hyper60() / c_hyper60(true|false)
-- =============================================================================
rawset(G, "c_hyper60", function(force)
    local zh = ResolveServerIsZh()
    if force ~= nil then
        local target = force and 60 or 30
        local fnSet = _hcSetSimTick
        if type(fnSet) ~= "function" then
            print(zh and "[HyperCore 弹性60Hz] 原生引擎未安装，无法切换逻辑刻。"
                     or "[HyperCore Elastic60] Native engine not installed; cannot switch SimTick.")
            return false
        end
        local ok, applied = pcall(fnSet, target)
        if not ok or applied == false then
            print(zh and string.format("[HyperCore 弹性60Hz] 手动切换 %dHz 失败（原生引擎拒绝）。", target)
                     or string.format("[HyperCore Elastic60] Manual switch to %dHz failed (native engine refused).", target))
            return false
        end
        active_sim_hz = target
        HC_LUA_STATS.sim_tick_rate = target
        HC_LUA_STATS.sim60_reason = 4
        if target == 60 then
            HC_EnsureDynamicTime(false)
            HC_LUA_STATS.sim60_ups = HC_LUA_STATS.sim60_ups + 1
        else
            HC_LUA_STATS.sim60_downs = HC_LUA_STATS.sim60_downs + 1
        end
        HC_SetSim60Tags(target == 60)
        HC_BroadcastSimTickRate(target, nil)
        HC_SIM60_STATE.sim_hz = active_sim_hz
        HC_SIM60_STATE.low_streak = 0
        HC_SIM60_STATE.high_streak = 0
        HC_SIM60_STATE.cooldown_left = HC_SIM60_COOLDOWN_SEC
        HC_SIM60_STATE.last_reason = 4
        if target == 60 then
            local players = G.AllPlayers
            if type(players) == "table" then
                for i = 1, #players do
                    local p = players[i]
                    if p ~= nil and p.userid ~= nil then HC_SendCapabilityQuery(p.userid) end
                end
            end
        end
        print(zh and string.format("[HyperCore 弹性60Hz] 已手动强制逻辑刻为 %dHz（reason=force）。", target)
                 or string.format("[HyperCore Elastic60] Manually forced SimTick to %dHz (reason=force).", target))
        return true
    end

    local tel = HC_ReadTelemetry()
    local zh2 = ResolveServerIsZh()
    local sim_hz = tel ~= nil and math.floor(tel.sim_hz + 0.5) or active_sim_hz
    local net_hz = tel ~= nil and math.floor(tel.net_hz + 0.5) or 0
    local ema = tel ~= nil and tel.ema or 0
    local p95 = tel ~= nil and tel.p95 or 0
    local overload = tel ~= nil and math.floor(tel.overload + 0.5) or 0
    local micro = tel ~= nil and tel.micro_flush or 0
    local mixed, unacked = HC_CollectClientCounts()
    local reason = HC_SIM60_STATE.last_reason or 0
    local rname = HC_REASON_NAMES[reason] or tostring(reason)
    if zh2 then
        print(string.format("=== HyperCore 弹性60Hz 状态 (逻辑刻=%dHz 策略=%s) ===", sim_hz, OPT_SIM60_POLICY))
        print(string.format("  [运行] 弹性启用=%s | 网络快照=%dHz | 混装护盾=%s (%d秒宽限)",
            tostring(OPT_SIM_60HZ), net_hz, tostring(OPT_SIM60_POLICY ~= "overload"), HC_SHIELD_GRACE_SEC))
        print(string.format("  [遥测] EMA=%.2fms P95=%.2fms 过载=%d 微冲刷=%d | 最后原因=%d(%s)",
            ema, p95, overload, micro, reason, rname))
        print(string.format("  [客户端] 已确认=%d 未确认(宽限中)=%d 混装冲突=%d | 低载连续=%d/%d 过载连续=%d/%d 冷却=%.1fs",
            HC_LUA_STATS.sim60_client_acks, unacked, mixed,
            HC_SIM60_STATE.low_streak, HC_SIM60_LOW_SAMPLES,
            HC_SIM60_STATE.high_streak, HC_SIM60_HIGH_SAMPLES,
            HC_SIM60_STATE.cooldown_left))
        print("  用法: c_hyper60() 查看状态 | c_hyper60(true) 强制 60Hz | c_hyper60(false) 强制 30Hz")
    else
        print(string.format("=== HyperCore Elastic60 Status (SimTick=%dHz policy=%s) ===", sim_hz, OPT_SIM60_POLICY))
        print(string.format("  [Runtime] elastic=%s | net_snapshot=%dHz | mixed_shield=%s (%ds grace)",
            tostring(OPT_SIM_60HZ), net_hz, tostring(OPT_SIM60_POLICY ~= "overload"), HC_SHIELD_GRACE_SEC))
        print(string.format("  [Telemetry] EMA=%.2fms P95=%.2fms overload=%d micro_flush=%d | last_reason=%d(%s)",
            ema, p95, overload, micro, reason, rname))
        print(string.format("  [Clients] acked=%d unacked(grace)=%d mixed_conflict=%d | low_streak=%d/%d high_streak=%d/%d cooldown=%.1fs",
            HC_LUA_STATS.sim60_client_acks, unacked, mixed,
            HC_SIM60_STATE.low_streak, HC_SIM60_LOW_SAMPLES,
            HC_SIM60_STATE.high_streak, HC_SIM60_HIGH_SAMPLES,
            HC_SIM60_STATE.cooldown_left))
        print("  Usage: c_hyper60() status | c_hyper60(true) force 60Hz | c_hyper60(false) force 30Hz")
    end
    return sim_hz
end)

-- =============================================================================
-- [L2-1] C++ FastDataDumper Bridge (100% Byte-Compatible Vanilla Save Format)
-- =============================================================================
local _nativeFastDumpFn = rawget(G, "HyperCore_FastDump")
if OPT_FAST_DUMPER and type(_nativeFastDumpFn) == "function" then
    local _origDataDumper = G.DataDumper
    local _nativeFastDump = _nativeFastDumpFn

    G.DataDumper = function(value, varname, fastmode, ident)
        if fastmode and ident == nil then
            local dumped, err = _nativeFastDump(value, varname)
            if dumped ~= nil then
                HC_LUA_STATS.fastdump_hits = HC_LUA_STATS.fastdump_hits + 1
                return dumped
            end
            HC_LUA_STATS.fastdump_fallbacks = HC_LUA_STATS.fastdump_fallbacks + 1
            if err == "buffer_limit_exceeded" or err == "corrupt_number" then
                if ResolveServerIsZh() then
                    print("[HyperCore 极速存档] 拒绝不安全的原版回退：" .. tostring(err))
                    G.error("[HyperCore 极速存档] 已中止异常序列化（" .. tostring(err) .. "）", 2)
                else
                    print("[HyperCore FastDataDumper] Refusing unsafe vanilla fallback: " .. tostring(err))
                    G.error("[HyperCore FastDataDumper] Aborted unsafe serialization (" .. tostring(err) .. ")", 2)
                end
            elseif err == "cycle_detected" or err == "node_limit_exceeded" or err == "depth_limit" or err == "stack_limit" then
                if ResolveServerIsZh() then
                    print("[HyperCore 极速存档] 触发安全阈值（" .. tostring(err) .. "），自动降级为原版防环序列化")
                else
                    print("[HyperCore FastDataDumper] Safety limit (" .. tostring(err) .. "); downgrading to cycle-safe slow DataDumper")
                end
                return _origDataDumper(value, varname, false, ident)
            end
        end
        return _origDataDumper(value, varname, fastmode, ident)
    end
end

-- =============================================================================
-- [L2-1B] C++ FastJson Bridge (json.encode / json.encode_compliant / json.decode)
-- =============================================================================
do
    local json_mod = rawget(G, "json")
    if type(json_mod) ~= "table" and type(G.require) == "function" then
        local ok_j, m_j = G.pcall(G.require, "json")
        if ok_j and type(m_j) == "table" then
            json_mod = m_j
        end
    end
    local fnEnc = rawget(G, "HyperCore_FastJsonEncode") or rawget(G, "HyperSmooth_FastJsonEncode")
    local fnDec = rawget(G, "HyperCore_FastJsonDecode") or rawget(G, "HyperSmooth_FastJsonDecode")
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

-- =============================================================================
-- [L2-1C] Zero-Alloc EntityScript:PushEvent_Internal & Unrolled HasTags/HasOneOfTags
-- =============================================================================
do
    local EntityScript = rawget(G, "EntityScript")
    if type(EntityScript) ~= "table" and type(G.require) == "function" then
        local ok_es, es_mod = G.pcall(G.require, "entityscript")
        if ok_es and type(es_mod) == "table" then
            EntityScript = es_mod
        end
    end
    if type(EntityScript) == "table" then
        local _dbg_getinfo_es = (type(G.debug) == "table" and type(G.debug.getinfo) == "function") and G.debug.getinfo or nil
        local function CanReplaceEntityScriptFn(fn)
            if fn == nil then
                return true
            end
            if G.type(fn) ~= "function" then
                return false
            end
            if _dbg_getinfo_es == nil then
                return true
            end
            local info = _dbg_getinfo_es(fn, "S")
            local src = info ~= nil and info.source or nil
            return G.type(src) ~= "string" or src:find("entityscript%.lua") ~= nil
        end

        if not EntityScript._hs_fast_pushevent and G.type(EntityScript.PushEvent_Internal) == "function" and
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
                        local first_ent, first_fns = G.next(listeners)
                        if first_ent ~= nil then
                            if G.next(listeners, first_ent) == nil then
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
                                for _, fns in G.pairs(listeners) do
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
                        local sgm = rawget(G, "SGManager")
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

        if rawget(G, "BRANCH") ~= "dev" then
            local _unpack = rawget(G, "unpack") or G.unpack

            if not EntityScript._hs_fast_hastags and CanReplaceEntityScriptFn(EntityScript.HasTags) then
                EntityScript._hs_fast_hastags = true
                function EntityScript:HasTags(t1, ...)
                    if t1 == nil then
                        return self.entity:HasAllTags(...)
                    elseif G.type(t1) == "table" then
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
                    elseif G.type(t1) == "table" then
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

-- =============================================================================
-- [L2-2] Surgical Fix for scripts/prefabs/merm.lua:L134-L147 RetargetFn Storm
-- =============================================================================
-- Vanilla bug: RetargetFn calls FindEntity(defenseTarget, radius, FindInvaderFn)
-- with ZERO musttags/canttags, AND only checks HasKingAnywhere() / leader.isplayer
-- INSIDE the per-entity Lua predicate callback! With 80 merms + Merm King or Wurt,
-- vanilla scans every tree/wall/chest/candy in range 80x/sec only to return nil.
if OPT_MERM_RETARGET then
    local MERM_PREFABS = {
        "merm",
        "mermguard",
        "merm_shadow",
        "mermguard_shadow",
        "merm_lunar",
        "mermguard_lunar",
    }
    local MERM_INVADER_MUST_TAGS = { "character" }
    local MERM_INVADER_CANT_TAGS = { "merm", "NPC_contestant", "INLIMBO" }

    local function FastFindInvaderFn(guy, inst)
        local leader_guy = guy.components.follower ~= nil and guy.components.follower:GetLeader() or nil
        if leader_guy ~= nil and leader_guy.components.inventoryitem ~= nil then
            leader_guy = leader_guy.components.inventoryitem:GetGrandOwner()
        end
        return not (leader_guy ~= nil and leader_guy:HasTag("merm") and not guy:HasAnyTag("pig", "wonkey"))
    end

    local function MakeFastMermRetarget(orig_fn)
        return function(inst)
            -- Preserve Mummy Merm or modded non-standard states untouched
            if inst.mummy then
                return orig_fn ~= nil and orig_fn(inst) or nil
            end
            if inst:HasTag("NPC_contestant") then
                HC_LUA_STATS.merm_retarget_shortcircuits = HC_LUA_STATS.merm_retarget_shortcircuits + 1
                return nil
            end
            local world = G.TheWorld
            local mkm = world ~= nil and world.components.mermkingmanager or nil
            if mkm ~= nil and mkm:HasKingAnywhere() then
                HC_LUA_STATS.merm_retarget_shortcircuits = HC_LUA_STATS.merm_retarget_shortcircuits + 1
                return nil
            end
            local leader = inst.components.follower ~= nil and inst.components.follower:GetLeader() or nil
            if leader ~= nil and leader.isplayer then
                HC_LUA_STATS.merm_retarget_shortcircuits = HC_LUA_STATS.merm_retarget_shortcircuits + 1
                return nil
            end

            local defend_dist = (inst:HasTag("mermguard") and G.TUNING.MERM_GUARD_DEFEND_DIST) or G.TUNING.MERM_DEFEND_DIST
            defend_dist = defend_dist * defend_dist
            local home = inst.components.homeseeker ~= nil and inst.components.homeseeker.home or nil
            local defenseTarget = (home ~= nil and home:IsValid() and inst:GetDistanceSqToInst(home) < defend_dist and home) or inst

            HC_LUA_STATS.merm_retarget_filtered_calls = HC_LUA_STATS.merm_retarget_filtered_calls + 1
            return G.FindEntity(defenseTarget, G.SpringCombatMod(G.TUNING.MERM_TARGET_DIST), FastFindInvaderFn, MERM_INVADER_MUST_TAGS, MERM_INVADER_CANT_TAGS)
        end
    end

    local _dbg_getinfo = (type(G.debug) == "table" and type(G.debug.getinfo) == "function") and G.debug.getinfo or nil
    local function IsVanillaMermRetarget(fn)
        if _dbg_getinfo == nil then
            return true
        end
        local info = _dbg_getinfo(fn, "S")
        local src = info ~= nil and info.source or nil
        if type(src) ~= "string" then
            return true
        end
        -- Match vanilla scripts/prefabs/merm.lua (forward or backslash)
        return src:find("prefabs[/\\]merm%.lua") ~= nil
    end

    for _, prefab in ipairs(MERM_PREFABS) do
        AddPrefabPostInit(prefab, function(inst)
            if not (G.TheWorld and G.TheWorld.ismastersim) then return end
            local combat = inst.components.combat
            if combat ~= nil and combat.targetfn ~= nil and not inst.mummy then
                if IsVanillaMermRetarget(combat.targetfn) then
                    combat.targetfn = MakeFastMermRetarget(combat.targetfn)
                else
                    -- Preserve third-party mod custom targetfn untouched
                    HC_LUA_STATS.merm_retarget_mod_preserved = HC_LUA_STATS.merm_retarget_mod_preserved + 1
                end
            end
        end)
    end
end

-- =============================================================================
-- [L2-3] Staggered Mob Group Wakeup (Eliminates 80-Mob Single-Frame Wake Storm)
-- =============================================================================
if OPT_STAGGERED_WAKE then
    local STAGGER_PREFABS = {
        merm = true, mermguard = true, merm_shadow = true, mermguard_shadow = true,
        merm_lunar = true, mermguard_lunar = true,
        pigman = true, pigguard = true, bunnyman = true, beefalo = true,
    }
    local wake_tick = -1
    local wake_count_this_tick = 0

    for prefab in pairs(STAGGER_PREFABS) do
        AddPrefabPostInit(prefab, function(inst)
            if not (G.TheWorld and G.TheWorld.ismastersim) then return end
            local orig_wake = inst.OnEntityWake
            inst.OnEntityWake = function(self, ...)
                if orig_wake ~= nil then
                    orig_wake(self, ...)
                end
                if G.POPULATING then
                    return
                end
                -- Never delay mobs already in active combat
                if self.components.combat ~= nil and self.components.combat.target ~= nil then
                    return
                end
                local cur_tick = G.GetTick()
                if cur_tick ~= wake_tick then
                    wake_tick = cur_tick
                    wake_count_this_tick = 0
                end
                wake_count_this_tick = wake_count_this_tick + 1
                -- First 6 mobs wake immediately; excess spread smoothly over 1..15 ticks (0.03s..0.50s)
                if wake_count_this_tick > 6 and self.brain ~= nil and G.BrainManager ~= nil then
                    local slot = ((wake_count_this_tick - 7) % 15) + 1
                    G.BrainManager:Sleep(self.brain, slot * G.FRAMES)
                    HC_LUA_STATS.staggered_wakes = HC_LUA_STATS.staggered_wakes + 1
                end
            end
        end)
    end
end

-- =============================================================================
-- [L2-4] Safe-Whitelist Lazy Perishable Integral System
-- =============================================================================
-- Eliminates 10-second DoPeriodicTask churn across thousands of sleeping ground
-- items (Winter's Feast candies!) and closed containers (megabase iceboxes),
-- while preserving 100% vanilla accuracy via continuous world integrals and
-- exact sync on Wake / Open / Drop / Save / GetPercent / Modify.
if OPT_LAZY_PERISHABLE then
    -- Global 4-channel environmental decay integrals updated once every 5s (O(1) total!)
    local EnvIntegral = {
        initialized = false,
        last_t = 0,
        -- Integrated effective decay time (seconds) for each baseline regime:
        normal_ground = 0,     -- dry ground (temperature curve only, * PERISH_GROUND_MULT applied per item)
        wet_ground_extra = 0,  -- extra wet multiplier contribution during rain
        acid_extra_pct = 0,    -- integrated acid-rain percent decay (when caves & acid raining)
        normal_indoor = 0,     -- inside container (temperature curve only, container mult applied per item)
        frozen_mult_int = 0,   -- for items with "frozen" tag (winter_cold = PERISH_COLD_FROZEN_MULT)
    }

    local function StepEnvIntegral()
        local world = G.TheWorld
        if world == nil or world.state == nil then return end
        local now = G.GetTime()
        if not EnvIntegral.initialized then
            EnvIntegral.initialized = true
            EnvIntegral.last_t = now
            return
        end
        local dt = now - EnvIntegral.last_t
        if dt <= 0 then return end
        EnvIntegral.last_t = now

        local st = world.state
        local temp = st.temperature or 20
        local T = G.TUNING

        local temp_mult = 1.0
        local frozen_temp_mult = 1.0
        if temp < 0 then
            temp_mult = T.PERISH_WINTER_MULT or 0.75
            frozen_temp_mult = T.PERISH_COLD_FROZEN_MULT or 0.0
        elseif temp > (T.OVERHEAT_TEMP or 70) then
            temp_mult = T.PERISH_SUMMER_MULT or 1.25
            frozen_temp_mult = temp_mult
        end

        local global_mult = T.PERISH_GLOBAL_MULT or 1.0
        local base_step = dt * temp_mult * global_mult
        local frozen_step = dt * frozen_temp_mult * global_mult

        EnvIntegral.normal_indoor = EnvIntegral.normal_indoor + base_step
        EnvIntegral.frozen_mult_int = EnvIntegral.frozen_mult_int + frozen_step

        -- Ground wetness factor (when raining, ground items get PERISH_WET_MULT)
        local wet_mult = (st.israining and (T.PERISH_WET_MULT or 1.3)) or 1.0
        EnvIntegral.normal_ground = EnvIntegral.normal_ground + base_step * wet_mult

        if st.isacidraining then
            local rate = st.precipitationrate or 0
            EnvIntegral.acid_extra_pct = EnvIntegral.acid_extra_pct + rate * (T.ACIDRAIN_PERISHABLE_ROT_PERCENT or 0) * dt
        end
    end

    -- Pure read-only environmental integral snapshot (ZERO state mutation; safe inside GetPercent / OnSave)
    local function PeekEnvIntegral()
        local ng = EnvIntegral.normal_ground
        local ni = EnvIntegral.normal_indoor
        local nf = EnvIntegral.frozen_mult_int
        local na = EnvIntegral.acid_extra_pct
        local world = G.TheWorld
        if world == nil or world.state == nil or not EnvIntegral.initialized then
            return ng, ni, nf, na
        end
        local dt = G.GetTime() - EnvIntegral.last_t
        if dt <= 0 then
            return ng, ni, nf, na
        end
        local st = world.state
        local temp = st.temperature or 20
        local T = G.TUNING
        local temp_mult = 1.0
        local frozen_temp_mult = 1.0
        if temp < 0 then
            temp_mult = T.PERISH_WINTER_MULT or 0.75
            frozen_temp_mult = T.PERISH_COLD_FROZEN_MULT or 0.0
        elseif temp > (T.OVERHEAT_TEMP or 70) then
            temp_mult = T.PERISH_SUMMER_MULT or 1.25
            frozen_temp_mult = temp_mult
        end
        local global_mult = T.PERISH_GLOBAL_MULT or 1.0
        local base_step = dt * temp_mult * global_mult
        local frozen_step = dt * frozen_temp_mult * global_mult
        local wet_mult = (st.israining and (T.PERISH_WET_MULT or 1.3)) or 1.0
        ni = ni + base_step
        nf = nf + frozen_step
        ng = ng + base_step * wet_mult
        if st.isacidraining then
            local rate = st.precipitationrate or 0
            na = na + rate * (T.ACIDRAIN_PERISHABLE_ROT_PERCENT or 0) * dt
        end
        return ng, ni, nf, na
    end

    -- Deduplicated weak-key queue of expired lazy items observed during OnSave();
    -- drained outside OnSave() so OnSave() has ZERO scheduler/entity side effects!
    local PendingExpiredLazy = G.setmetatable({}, { __mode = "k" })

    local function DrainPendingExpiredLazy()
        if G.next(PendingExpiredLazy) == nil then return end
        local snapshot = {}
        local n = 0
        for ent, comp in G.pairs(PendingExpiredLazy) do
            PendingExpiredLazy[ent] = nil
            n = n + 1
            snapshot[n] = { ent = ent, comp = comp }
        end
        for i = 1, n do
            local item = snapshot[i]
            if item.ent ~= nil and item.ent:IsValid() and item.comp ~= nil and item.comp._hc_lazy_active then
                item.comp._HC_SyncLazy(true)
            end
        end
    end

    AddSimPostInit(function()
        if G.TheWorld ~= nil and G.TheWorld.ismastersim then
            StepEnvIntegral()
            G.TheWorld:DoPeriodicTask(5, StepEnvIntegral)
            G.TheWorld:DoPeriodicTask(1, DrainPendingExpiredLazy)
        end
    end)

    -- Generic compatibility yield helpers for custom perishable & anti-spoil container mods
    local VANILLA_STATIC_CONTAINERS = {
        icebox = true,
        saltbox = true,
        siestahut = true,
        portableblender = true,
        fish_box = true,
        chester = true,
        hutch = true,
        wobybig = true,
        wobysmall = true,
        krampus_sack = true,
        icepack = true,
        spicepack = true,
        seedpouch = true,
        tacklestation = true,
        beargerfur_sack = true,
        battlesong_container = true,
        bookstation = true,
        elixir_container = true,
    }

    local function IsVanillaComponentFn(fn, comp_name)
        if type(fn) ~= "function" then return false end
        local dbg = rawget(G, "debug")
        if type(dbg) ~= "table" or type(dbg.getinfo) ~= "function" then return false end
        local ok, info = pcall(dbg.getinfo, fn, "S")
        if not ok or type(info) ~= "table" then return false end
        if info.what == "C" or type(info.source) ~= "string" then return false end
        local src = string.gsub(info.source, "\\", "/")
        if src:find("mods/", 1, true) or src:find("workshop-", 1, true) then return false end
        return src:find("scripts/components/" .. tostring(comp_name), 1, true) ~= nil
    end

    local function RecordPerishModYield(self)
        if not self._hc_perish_yield_counted then
            self._hc_perish_yield_counted = true
            HC_LUA_STATS.perish_mod_yields = HC_LUA_STATS.perish_mod_yields + 1
        end
    end

    -- Strict safety whitelist: returns false for ANY special or modded perishable item
    local function IsEligibleForLazyPerish(self, inst)
        if inst == nil or not inst:IsValid() then return false end
        local orig_start = self._hc_orig_start or self.StartPerishing
        local orig_long  = self._hc_orig_long or self.LongUpdate
        if not IsVanillaComponentFn(orig_start, "perishable") or
           not IsVanillaComponentFn(orig_long, "perishable") or
           (self._hc_wrap_start ~= nil and self.StartPerishing ~= self._hc_wrap_start) or
           (self._hc_wrap_long ~= nil and self.LongUpdate ~= self._hc_wrap_long) or
           (self.updatetask ~= nil and type(self.updatetask.fn) == "function" and
            not IsVanillaComponentFn(self.updatetask.fn, "perishable")) then
            RecordPerishModYield(self)
            return false
        end
        -- Skip ALL 17+ special prefabs with custom perishfn or onreplacedfn!
        if self.perishfn ~= nil or self.onreplacedfn ~= nil then return false end
        -- Skip items with frozenfiremult or custom temperature cooling (hot cooked dishes)
        if self.frozenfiremult then return false end
        local edible = inst.components.edible
        if edible ~= nil and edible.temperaturedelta ~= nil and edible.temperaturedelta > 0 then
            return false
        end
        -- Skip light-emitting items (lightbulb, pumpkin_lantern, spore) & living creatures
        if inst.Light ~= nil or inst.components.health ~= nil or inst.components.locomotor ~= nil then
            return false
        end
        -- Skip anything with moisture immunity/custom wetness edge cases if acid rain active
        if inst.components.rainimmunity ~= nil then return false end
        return true
    end

    local function ComputeOwnerMult(inst, owner)
        local T = G.TUNING
        local mult = 1.0
        if owner == nil then
            return T.PERISH_GROUND_MULT or 1.5
        end
        if owner.components.preserver ~= nil then
            mult = owner.components.preserver:GetPerishRateMultiplier(inst) or mult
        elseif owner:HasTag("fridge") then
            if inst:HasTag("frozen") and not owner:HasAnyTag("nocool", "lowcool") then
                mult = T.PERISH_COLD_FROZEN_MULT or 0
            else
                mult = T.PERISH_FRIDGE_MULT or 0.5
            end
        elseif owner:HasTag("foodpreserver") then
            mult = T.PERISH_FOOD_PRESERVER_MULT or 0.75
        elseif owner:HasTag("cage") and inst:HasTag("small_livestock") then
            mult = T.PERISH_CAGE_MULT or 0.5
        end
        if owner:HasTag("spoiler") then
            mult = mult * (T.PERISH_GROUND_MULT or 1.5)
        end
        return mult
    end

    AddComponentPostInit("perishable", function(self, inst)
        if not (G.TheWorld and G.TheWorld.ismastersim) then return end

        -- Decay estimator: read_only=true uses pure PeekEnvIntegral() with ZERO global mutation!
        local function ComputeLazyDelta(read_only)
            local ng, ni, nf, na
            if read_only then
                ng, ni, nf, na = PeekEnvIntegral()
            else
                StepEnvIntegral()
                ng = EnvIntegral.normal_ground
                ni = EnvIntegral.normal_indoor
                nf = EnvIntegral.frozen_mult_int
                na = EnvIntegral.acid_extra_pct
            end
            local local_mult = self.localPerishMultiplyer or 1.0
            local owner_mult = self._hc_lazy_owner_mult or 1.0
            local delta_decay = 0
            if not self._hc_lazy_is_indoor then
                local dg = self._hc_lazy_is_frozen
                    and (nf - (self._hc_lazy_snap_frozen or nf))
                    or  (ng - (self._hc_lazy_snap_ground or ng))
                delta_decay = dg * owner_mult * local_mult
                local dacid = na - (self._hc_lazy_snap_acid or na)
                if dacid > 0 and self.perishtime ~= nil and self.perishtime > 0 then
                    delta_decay = delta_decay + self.perishtime * dacid
                end
            else
                local di = self._hc_lazy_is_frozen
                    and (nf - (self._hc_lazy_snap_frozen or nf))
                    or  (ni - (self._hc_lazy_snap_indoor or ni))
                delta_decay = di * owner_mult * local_mult
            end
            return delta_decay
        end

        local function ComputeLazyRemaining()
            if self.perishremainingtime == nil then return nil end
            local delta_decay = ComputeLazyDelta(true)
            local max_t = self.perishtime or self.perishremainingtime
            return math.min(max_t, self.perishremainingtime - delta_decay)
        end

        local function EnterLazyMode()
            -- CRITICAL SAVE-SAFETY INVARIANT:
            -- NEVER enter lazy mode during PopulateWorld (G.POPULATING == true), because
            -- SpawnSaveRecord calls Transform:SetPosition() -> OnEntitySleep() BEFORE SetPersistData()!
            if G.POPULATING or self._hc_lazy_active or self.updatetask == nil then return end
            if not IsEligibleForLazyPerish(self, inst) then return end
            local owner = inst.components.inventoryitem ~= nil and inst.components.inventoryitem.owner or nil
            -- Never lazy-pause items held by players or inside open containers or custom/modded/dynamic containers
            if owner ~= nil then
                if owner:HasTag("player") or owner.components.inventory ~= nil then return end
                if owner.components.container ~= nil and owner.components.container:IsOpen() then return end
                if not VANILLA_STATIC_CONTAINERS[owner.prefab] then
                    RecordPerishModYield(self)
                    return
                end
                if owner.components.fueled ~= nil then
                    RecordPerishModYield(self)
                    return
                end
                if owner.components.preserver ~= nil and
                   not IsVanillaComponentFn(owner.components.preserver.GetPerishRateMultiplier, "preserver") then
                    RecordPerishModYield(self)
                    return
                end
            end
            local owner_mult = ComputeOwnerMult(inst, owner)
            -- Anti-spoil / reverse-perish / zero-perish multipliers (owner_mult <= 0): yield to vanilla/mod task
            if owner_mult <= 0 then
                RecordPerishModYield(self)
                return
            end
            -- Never lazy-pause items sitting inside a local temperatureoverrider bubble (e.g. scaled furnace / polar light)
            if G.GetTemperatureAtXZ ~= nil and G.TheWorld ~= nil and G.TheWorld.state ~= nil then
                local pos_ent = owner ~= nil and owner or inst
                local px, _, pz = pos_ent.Transform:GetWorldPosition()
                local local_temp = G.GetTemperatureAtXZ(px, pz)
                local world_temp = G.TheWorld.state.temperature or 20
                if local_temp ~= nil and math.abs(local_temp - world_temp) > 0.5 then
                    return
                end
            end

            StepEnvIntegral()
            self.updatetask:Cancel()
            self.updatetask = nil
            self._hc_lazy_active = true
            self._hc_lazy_is_indoor = (owner ~= nil)
            self._hc_lazy_owner_mult = owner_mult
            self._hc_lazy_is_frozen = inst:HasTag("frozen")
            self._hc_lazy_snap_ground = EnvIntegral.normal_ground
            self._hc_lazy_snap_indoor = EnvIntegral.normal_indoor
            self._hc_lazy_snap_frozen = EnvIntegral.frozen_mult_int
            self._hc_lazy_snap_acid   = EnvIntegral.acid_extra_pct
            HC_LUA_STATS.perish_paused_now = HC_LUA_STATS.perish_paused_now + 1
        end

        local function SyncLazyMode(resume_task)
            if not self._hc_lazy_active then return end
            local delta_decay = ComputeLazyDelta()
            self._hc_lazy_active = nil
            HC_LUA_STATS.perish_paused_now = math.max(0, HC_LUA_STATS.perish_paused_now - 1)
            HC_LUA_STATS.perish_syncs = HC_LUA_STATS.perish_syncs + 1

            local expired = false
            if self.perishremainingtime ~= nil and delta_decay ~= 0 then
                local old_val = self.perishremainingtime
                local raw_rem = math.min(self.perishtime or old_val, old_val - delta_decay)
                if raw_rem <= 0 then
                    expired = true
                    self.perishremainingtime = 0
                else
                    self.perishremainingtime = raw_rem
                end
                if math.floor(old_val * 100) ~= math.floor(self.perishremainingtime * 100) then
                    inst:PushEvent("perishchange", { percent = self:GetPercent() })
                end
            elseif self.perishremainingtime ~= nil and self.perishremainingtime <= 0 then
                expired = true
                self.perishremainingtime = 0
            end

            if expired then
                if G.POPULATING then
                    -- Never remove an entity synchronously during PopulateWorld; spoil 1 tick after load
                    self.perishremainingtime = 0.01
                    inst:DoTaskInTime(0, function()
                        if inst:IsValid() and self.perishremainingtime ~= nil and self.perishremainingtime <= 0.01 then
                            self:Perish()
                        end
                    end)
                else
                    self:Perish()
                end
                return
            end

            if resume_task and inst:IsValid() then
                self:StartPerishing()
            end
        end

        self._HC_EnterLazy = EnterLazyMode
        self._HC_SyncLazy  = SyncLazyMode

        -- Patch ALL critical Perishable API entrypoints for 100% behavioral invariance
        local _origIsPerishing = self.IsPerishing
        function self:IsPerishing()
            return self._hc_lazy_active == true or _origIsPerishing(self)
        end

        local _origStartPerishing = self.StartPerishing
        self._hc_orig_start = _origStartPerishing
        function self:StartPerishing()
            if self._hc_lazy_active then
                -- Settle accumulated lazy decay FIRST so StartPerishing never drops elapsed decay!
                SyncLazyMode(false)
                if not inst:IsValid() then return end
            end
            return _origStartPerishing(self)
        end
        self._hc_wrap_start = self.StartPerishing

        local _origStopPerishing = self.StopPerishing
        function self:StopPerishing()
            if self._hc_lazy_active then
                -- Settle accumulated lazy decay FIRST so StopPerishing never jumps freshness backward!
                SyncLazyMode(false)
                if not inst:IsValid() then return end
            end
            return _origStopPerishing(self)
        end

        -- 100% PURE READ-ONLY GetPercent(): ZERO state mutation, ZERO Perish(), ZERO inst:Remove()!
        -- Prevents crash when Perishable's `onpercent` setter calls GetPercent() inside OnLoad/SetPersistData,
        -- and keeps ShowMe/Insight/UI queries O(1) & side-effect-free.
        local _origGetPercent = self.GetPercent
        function self:GetPercent()
            if self._hc_lazy_active and self.perishremainingtime ~= nil and self.perishtime ~= nil and self.perishtime > 0 then
                local rem = ComputeLazyRemaining()
                if rem ~= nil then
                    return math.min(1, math.max(0, rem / self.perishtime))
                end
            end
            return _origGetPercent(self)
        end

        for _, mname in ipairs({ "AddTime", "SetPercent", "ReducePercent", "Dilute", "SetLocalMultiplier" }) do
            local _orig = self[mname]
            if _orig ~= nil then
                self[mname] = function(s, ...)
                    if s._hc_lazy_active then
                        SyncLazyMode(true)
                        if not inst:IsValid() then return end
                    end
                    return _orig(s, ...)
                end
            end
        end

        local _origLongUpdate = self.LongUpdate
        self._hc_orig_long = _origLongUpdate
        function self:LongUpdate(dt)
            if self._hc_lazy_active then
                SyncLazyMode(true)
                if not inst:IsValid() then return end
            end
            return _origLongUpdate(self, dt)
        end
        self._hc_wrap_long = self.LongUpdate

        -- 100% SIDE-EFFECT-FREE OnSave():
        -- NEVER calls Perish() / inst:Remove() / SpawnPrefab() / DoTaskInTime() during serialization,
        -- NEVER writes negative `time`, and NEVER writes `paused=true` for lazy-paused items!
        local _origOnSave = self.OnSave
        function self:OnSave()
            local data = _origOnSave(self)
            if self._hc_lazy_active then
                local rem = ComputeLazyRemaining()
                if data == nil then data = {} end
                data.paused = nil -- ZERO LOCK-IN: never persist lazy pause as vanilla paused=true
                if rem ~= nil and rem <= 0 then
                    data.time = 0.01
                    -- Deduplicated weak-key mark; drained outside OnSave() by DrainPendingExpiredLazy()
                    PendingExpiredLazy[inst] = self
                elseif rem ~= nil then
                    data.time = rem
                end
            elseif data ~= nil and data.time ~= nil and data.time < 0 then
                data.time = 0.01
            end
            return data
        end

        -- Defensive OnLoad(): clears any lazy flag and rescues legacy saves containing negative `data.time`
        -- so Perishable:OnLoad -> stackable:OnLoad NEVER crashes on world startup!
        local _origOnLoad = self.OnLoad
        function self:OnLoad(data, ...)
            PendingExpiredLazy[inst] = nil
            if self._hc_lazy_active then
                self._hc_lazy_active = nil
                HC_LUA_STATS.perish_paused_now = math.max(0, HC_LUA_STATS.perish_paused_now - 1)
            end
            if data ~= nil and data.time ~= nil and data.time <= 0 then
                data.time = 0.01
            end
            return _origOnLoad(self, data, ...)
        end

        local _origOnRemove = self.OnRemoveEntity
        function self:OnRemoveEntity()
            PendingExpiredLazy[inst] = nil
            if self._hc_lazy_active then
                self._hc_lazy_active = nil
                HC_LUA_STATS.perish_paused_now = math.max(0, HC_LUA_STATS.perish_paused_now - 1)
            end
            if _origOnRemove ~= nil then return _origOnRemove(self) end
        end

        -- Hook ground sleep / wake transitions (strictly skipped during PopulateWorld)
        local orig_sleep = inst.OnEntitySleep
        inst.OnEntitySleep = function(ent, ...)
            if orig_sleep ~= nil then orig_sleep(ent, ...) end
            if not G.POPULATING then
                EnterLazyMode()
            end
        end
        local orig_wake = inst.OnEntityWake
        inst.OnEntityWake = function(ent, ...)
            if orig_wake ~= nil then orig_wake(ent, ...) end
            if not G.POPULATING then
                SyncLazyMode(true)
            end
        end

        -- Hook inventory put-in / drop transitions (strictly skipped during PopulateWorld)
        inst:ListenForEvent("ondropped", function()
            if not G.POPULATING then SyncLazyMode(true) end
        end)
        inst:ListenForEvent("onputininventory", function(_, owner)
            if G.POPULATING then return end
            SyncLazyMode(true)
            if not inst:IsValid() then return end
            if owner ~= nil and not owner:HasTag("player") and owner.components.container ~= nil and not owner.components.container:IsOpen() then
                inst:DoTaskInTime(0, function()
                    if inst:IsValid() and owner:IsValid() and owner.components.container ~= nil and not owner.components.container:IsOpen() then
                        EnterLazyMode()
                    end
                end)
            end
        end)

        -- Also pause existing sleeping/closed-container items shortly after spawn/load
        inst:DoTaskInTime(0.5 + math.random() * 0.5, function()
            if G.POPULATING or not inst:IsValid() then return end
            local owner = inst.components.inventoryitem ~= nil and inst.components.inventoryitem.owner or nil
            if (owner == nil and inst:IsAsleep()) or
               (owner ~= nil and not owner:HasTag("player") and owner.components.container ~= nil and not owner.components.container:IsOpen()) then
                EnterLazyMode()
            end
        end)
    end)

    -- Hook Container Open / Close / RemoveItem to keep closed-container items synced seamlessly
    AddComponentPostInit("container", function(self, inst)
        if not (G.TheWorld and G.TheWorld.ismastersim) then return end
        if inst:HasTag("player") then return end

        local _origOpen = self.Open
        function self:Open(doer, ...)
            -- Snapshot slots BEFORE syncing because Perish() -> GiveItem(goop, slot) may mutate self.slots!
            local to_sync = {}
            for _, item in pairs(self.slots) do
                if item ~= nil and item.components.perishable ~= nil and item.components.perishable._HC_SyncLazy ~= nil then
                    to_sync[#to_sync + 1] = item
                end
            end
            for i = 1, #to_sync do
                local item = to_sync[i]
                if item:IsValid() and item.components.perishable ~= nil and item.components.perishable._HC_SyncLazy ~= nil then
                    item.components.perishable._HC_SyncLazy(true)
                end
            end
            return _origOpen(self, doer, ...)
        end

        local _origClose = self.Close
        function self:Close(doer, ...)
            local r = _origClose(self, doer, ...)
            if not self:IsOpen() then
                for _, item in pairs(self.slots) do
                    if item ~= nil and item.components.perishable ~= nil and item.components.perishable._HC_EnterLazy ~= nil then
                        item.components.perishable._HC_EnterLazy()
                    end
                end
            end
            return r
        end

        local _origRemoveSlot = self.RemoveItemBySlot
        function self:RemoveItemBySlot(slot, ...)
            local item = self.slots[slot]
            if item ~= nil and item.components.perishable ~= nil and item.components.perishable._HC_SyncLazy ~= nil then
                item.components.perishable._HC_SyncLazy(true)
            end
            return _origRemoveSlot(self, slot, ...)
        end
    end)
end

-- =============================================================================
-- [L3-OptIn-1] Safe Sleeping Ground Clutter Auto-Stack (NEVER deletes items!)
-- =============================================================================
if OPT_OFFLINE_AUTOSTACK then
    local MERGE_WHITELIST = {
        log = true, rocks = true, twigs = true, cutgrass = true, flint = true,
        nitre = true, goldnugget = true, charcoal = true, ash = true,
        spoiled_food = true, poop = true, guano = true, hounds_tooth = true,
        silk = true, spidergland = true, monstermeat = true, stinger = true,
        pinecone = true, acorn = true, twiggy_nut = true, seeds = true,
    }
    local function TryAutoStackOnSleep(inst)
        if G.POPULATING or not (inst:IsValid() and inst:IsAsleep()) then return end
        local inv = inst.components.inventoryitem
        local stk = inst.components.stackable
        if inv == nil or inv.owner ~= nil or stk == nil or stk:IsFull() then return end
        local x, y, z = inst.Transform:GetWorldPosition()
        -- Strict player distance guard (> 90 units from all players)
        for _, p in ipairs(G.AllPlayers) do
            if p:IsValid() and p:GetDistanceSqToPoint(x, y, z) < 8100 then
                return
            end
        end
        local ents = G.TheSim:FindEntities(x, 0, z, 6, { "_stackable" }, { "INLIMBO", "NOCLICK", "fire" })
        for _, other in ipairs(ents) do
            if other ~= inst and other:IsValid() and other.prefab == inst.prefab and other:IsAsleep() then
                local oinv = other.components.inventoryitem
                local ostk = other.components.stackable
                if oinv ~= nil and oinv.owner == nil and ostk ~= nil and not ostk:IsFull() then
                    local put_res = stk:Put(other)
                    HC_LUA_STATS.autostack_merges = HC_LUA_STATS.autostack_merges + 1
                    if stk:IsFull() then break end
                end
            end
        end
    end

    for prefab in pairs(MERGE_WHITELIST) do
        AddPrefabPostInit(prefab, function(inst)
            if not (G.TheWorld and G.TheWorld.ismastersim) then return end
            local orig_sleep = inst.OnEntitySleep
            inst.OnEntitySleep = function(ent, ...)
                if orig_sleep ~= nil then orig_sleep(ent, ...) end
                if G.POPULATING then return end
                if ent._hc_stack_task ~= nil then ent._hc_stack_task:Cancel() end
                ent._hc_stack_task = ent:DoTaskInTime(180 + math.random() * 20, TryAutoStackOnSleep)
            end
            local orig_wake = inst.OnEntityWake
            inst.OnEntityWake = function(ent, ...)
                if orig_wake ~= nil then orig_wake(ent, ...) end
                if ent._hc_stack_task ~= nil then
                    ent._hc_stack_task:Cancel()
                    ent._hc_stack_task = nil
                end
            end
        end)
    end
end

-- =============================================================================
-- [L3-OptIn-2] Wild Beefalo Soft Carrying-Capacity (NEVER deletes any beefalo!)
-- =============================================================================
if OPT_WILD_BEEFALO_CAP > 0 then
    local tracked_beefalos = {}
    AddPrefabPostInit("beefalo", function(inst)
        if not (G.TheWorld and G.TheWorld.ismastersim) then return end
        tracked_beefalos[inst] = true
        inst:ListenForEvent("onremove", function()
            tracked_beefalos[inst] = nil
        end)
    end)

    local function CountWildBeefalo()
        local count = 0
        for b in pairs(tracked_beefalos) do
            if b:IsValid() then
                local dom = b.components.domesticatable
                local ride = b.components.rideable
                local is_player_managed =
                    (dom ~= nil and dom.IsDomesticated ~= nil and dom:IsDomesticated()) or
                    (dom ~= nil and dom.GetDomestication ~= nil and dom:GetDomestication() > 0.1) or
                    (ride ~= nil and ride.IsSaddled ~= nil and ride:IsSaddled())
                if not is_player_managed then
                    count = count + 1
                end
            else
                tracked_beefalos[b] = nil
            end
        end
        return count
    end

    AddPrefabPostInit("beefaloherd", function(inst)
        if not (G.TheWorld and G.TheWorld.ismastersim) then return end
        local ps = inst.components.periodicspawner
        if ps ~= nil and ps.spawntest ~= nil then
            local orig_test = ps.spawntest
            ps:SetSpawnTestFn(function(herd_inst)
                if CountWildBeefalo() >= OPT_WILD_BEEFALO_CAP then
                    HC_LUA_STATS.beefalo_cap_blocks = HC_LUA_STATS.beefalo_cap_blocks + 1
                    return false
                end
                return orig_test(herd_inst)
            end)
        end
    end)
end

-- =============================================================================
-- 60Hz Tick-Boundary Erosion Guard for Wagstaff NPCs & Moonstorm Tools
-- Klei's wagstaff_npc.lua & wagstaff_tools.lua `erode()` loop checks:
--   `while ticks * tick_time < time_to_erode` followed by `if ticks * tick_time > time_to_erode`
-- (strict `>` instead of `>=`). At 60Hz (tick_time = 1/60), integer durations
-- like 2s (120/60 == 2.0) or 3s (180/60 == 3.0) land on exact equality, so
-- neither `<` nor `>` triggers: Wagstaff turns invisible without ever calling
-- `inst:Remove()`, permanently blocking `onremovewagstaff` & future respawns.
-- Subtracting a tiny epsilon (1e-4) from `time` guarantees the final tick
-- strictly exceeds `time_to_erode` at any tick rate (30/60/120Hz), with a
-- belt-and-suspenders `DoTaskInTime` removal fallback when `removewhendone` is true.
-- =============================================================================
if type(AddPrefabPostInit) == "function" then
    local WAGSTAFF_ERODE_PREFABS = {
        "wagstaff_npc",
        "wagstaff_npc_pstboss",
        "wagstaff_npc_mutations",
        "wagstaff_npc_wagpunk",
        "wagstaff_npc_wagpunk_arena",
        "wagstaff_tool_1",
        "wagstaff_tool_2",
        "wagstaff_tool_3",
        "wagstaff_tool_4",
        "wagstaff_tool_5",
    }
    for _, prefab in ipairs(WAGSTAFF_ERODE_PREFABS) do
        AddPrefabPostInit(prefab, function(inst)
            if not (G.TheWorld and G.TheWorld.ismastersim) then return end
            if type(inst.erode) ~= "function" or inst._hc_erode_wrapped then return end
            inst._hc_erode_wrapped = true
            inst._hc_erode_seq = 0
            local function EnsureVisible(e, expected_seq)
                if e == nil or e.IsValid == nil or not e:IsValid() then return end
                if expected_seq ~= nil and e._hc_erode_seq ~= expected_seq then return end
                if e.AnimState ~= nil and type(e.AnimState.SetErosionParams) == "function" then
                    local cutoff = (type(e.erodeparam) == "number") and e.erodeparam or -0.125
                    e.AnimState:SetErosionParams(0, cutoff, -1.0)
                end
                if e.DynamicShadow ~= nil and type(e.DynamicShadow.Enable) == "function" then
                    e.DynamicShadow:Enable(true)
                end
                e.shadow = true
                if e.Light ~= nil and type(e.Light.Enable) == "function" then
                    e.Light:Enable(true)
                end
            end
            local orig_erode = inst.erode
            inst.erode = function(self, time, erodein, removewhendone, ...)
                self._hc_erode_seq = (self._hc_erode_seq or 0) + 1
                local seq = self._hc_erode_seq
                local eff_time = time or 1
                if type(eff_time) == "number" and eff_time > 0.05 then
                    eff_time = eff_time - 1e-4
                end
                local r = orig_erode(self, eff_time, erodein, removewhendone, ...)
                if type(self.DoTaskInTime) == "function" then
                    local fallback_delay = (type(time) == "number" and time > 0) and (time + 0.25) or 1.25
                    if removewhendone then
                        self:DoTaskInTime(fallback_delay, function(e)
                            if e ~= nil and e._hc_erode_seq == seq and e.IsValid ~= nil and e:IsValid() then
                                e:Remove()
                            end
                        end)
                    elseif erodein then
                        self:DoTaskInTime(fallback_delay, function(e)
                            EnsureVisible(e, seq)
                        end)
                    end
                end
                return r
            end
            -- wagstaff_tool_1..5 call inst:erode(2, true) inside their constructor BEFORE AddPrefabPostInit runs!
            -- Schedule a spawn-time visibility fallback so initial 60Hz fade-in never stalls invisible.
            if prefab:sub(1, 14) == "wagstaff_tool_" and type(inst.DoTaskInTime) == "function" then
                local spawn_seq = inst._hc_erode_seq
                inst:DoTaskInTime(2.35, function(e)
                    EnsureVisible(e, spawn_seq)
                end)
            end
        end)
    end
end

-- =============================================================================
-- Server-Side Zero-Divergence Builder Scoped Epoch Memoization
-- Eliminates redundant HasTag / EquipHasTag / HasItemWithTag / medal_infosave
-- queries during heavy-mod EvaluateTechTrees / HasIngredients / CanBuild scans.
-- Strictly scoped to a single synchronous call (depth 0->1->0, guaranteed restore).
-- =============================================================================
if type(AddComponentPostInit) == "function" then
    local _HC_NIL_MARK = {}
    local function RunWithBuilderMemo(builder, fn, ...)
        local inst = builder ~= nil and builder.inst or nil
        if inst == nil then
            return fn(builder, ...)
        end
        local depth = (builder._hc_memo_depth or 0) + 1
        builder._hc_memo_depth = depth
        if depth > 1 then
            local ok, r1, r2, r3, r4 = pcall(fn, builder, ...)
            builder._hc_memo_depth = depth - 1
            if not ok then G.error(r1, 0) end
            return r1, r2, r3, r4
        end

        local orig_has_tag = inst.HasTag
        local tag_cache = nil
        if type(orig_has_tag) == "function" then
            tag_cache = {}
            inst.HasTag = function(self_inst, tag)
                if self_inst == inst and type(tag) == "string" then
                    local cached = tag_cache[tag]
                    if cached ~= nil then
                        HC_LUA_STATS.builder_memo_hits = HC_LUA_STATS.builder_memo_hits + 1
                        return cached
                    end
                    HC_LUA_STATS.builder_memo_misses = HC_LUA_STATS.builder_memo_misses + 1
                    local res = orig_has_tag(self_inst, tag) and true or false
                    tag_cache[tag] = res
                    return res
                end
                return orig_has_tag(self_inst, tag)
            end
        end

        local inv = inst.components ~= nil and inst.components.inventory or nil
        local orig_equip_has_tag = inv ~= nil and inv.EquipHasTag or nil
        local orig_has_item_tag = inv ~= nil and inv.HasItemWithTag or nil
        local equip_cache = nil
        local item_min_true = nil
        local item_max_false = nil
        if type(orig_equip_has_tag) == "function" then
            equip_cache = {}
            inv.EquipHasTag = function(self_inv, tag)
                if self_inv == inv and type(tag) == "string" then
                    local cached = equip_cache[tag]
                    if cached ~= nil then
                        HC_LUA_STATS.builder_memo_hits = HC_LUA_STATS.builder_memo_hits + 1
                        return cached
                    end
                    HC_LUA_STATS.builder_memo_misses = HC_LUA_STATS.builder_memo_misses + 1
                    local res = orig_equip_has_tag(self_inv, tag) and true or false
                    equip_cache[tag] = res
                    return res
                end
                return orig_equip_has_tag(self_inv, tag)
            end
        end
        if type(orig_has_item_tag) == "function" then
            item_min_true = {}
            item_max_false = {}
            inv.HasItemWithTag = function(self_inv, tag, amount)
                if self_inv == inv and type(tag) == "string" and (amount == nil or type(amount) == "number") then
                    local req = amount or 1
                    local mt = item_min_true[tag]
                    if mt ~= nil and req <= mt then
                        HC_LUA_STATS.builder_memo_hits = HC_LUA_STATS.builder_memo_hits + 1
                        return true
                    end
                    local mf = item_max_false[tag]
                    if mf ~= nil and req >= mf then
                        HC_LUA_STATS.builder_memo_hits = HC_LUA_STATS.builder_memo_hits + 1
                        return false
                    end
                    HC_LUA_STATS.builder_memo_misses = HC_LUA_STATS.builder_memo_misses + 1
                    local res = orig_has_item_tag(self_inv, tag, amount) and true or false
                    if res then
                        if mt == nil or req > mt then item_min_true[tag] = req end
                    else
                        if mf == nil or req < mf then item_max_false[tag] = req end
                    end
                    return res
                end
                return orig_has_item_tag(self_inv, tag, amount)
            end
        end

        local medal = inst.components ~= nil and inst.components.medal_infosave or nil
        local orig_medal_act = medal ~= nil and medal.IsActivated or nil
        local medal_cache = nil
        if type(orig_medal_act) == "function" then
            medal_cache = {}
            medal.IsActivated = function(self_m, key, ...)
                if self_m == medal and select("#", ...) == 0 and key ~= nil then
                    local cached = medal_cache[key]
                    if cached ~= nil then
                        HC_LUA_STATS.builder_memo_hits = HC_LUA_STATS.builder_memo_hits + 1
                        if cached == _HC_NIL_MARK then return nil end
                        return cached
                    end
                    HC_LUA_STATS.builder_memo_misses = HC_LUA_STATS.builder_memo_misses + 1
                    local res = orig_medal_act(self_m, key)
                    medal_cache[key] = (res == nil) and _HC_NIL_MARK or res
                    return res
                end
                return orig_medal_act(self_m, key, ...)
            end
        end

        local ok, r1, r2, r3, r4 = pcall(fn, builder, ...)

        if tag_cache ~= nil then inst.HasTag = orig_has_tag end
        if equip_cache ~= nil then inv.EquipHasTag = orig_equip_has_tag end
        if item_min_true ~= nil then inv.HasItemWithTag = orig_has_item_tag end
        if medal_cache ~= nil then medal.IsActivated = orig_medal_act end
        builder._hc_memo_depth = 0

        if not ok then G.error(r1, 0) end
        return r1, r2, r3, r4
    end

    AddComponentPostInit("builder", function(self)
        if type(self) ~= "table" or self._hc_builder_memo_hooked then return end
        self._hc_builder_memo_hooked = true
        for _, mname in ipairs({ "EvaluateTechTrees", "HasIngredients", "CanBuild" }) do
            local orig_m = self[mname]
            if type(orig_m) == "function" then
                self[mname] = function(b, ...)
                    return RunWithBuilderMemo(b, orig_m, ...)
                end
            end
        end
    end)
end

-- =============================================================================
-- Console X-Ray Readout: c_hyperstats() & c_hypertier(tier)
-- =============================================================================
local function FormatHwTierLine(info, zh)
    if type(info) ~= "table" then return nil end
    local tnames_zh = { [0] = "省电低配(0)", [1] = "均衡标准(1)", [2] = "高端解放(2)" }
    local tnames_en = { [0] = "Low(0)", [1] = "Balanced(1)", [2] = "Unleashed(2)" }
    local t = info.tier or 1
    local tname = (zh and tnames_zh[t] or tnames_en[t]) or tostring(info.tier_name or t)
    local core_str = (info.ideal_core ~= nil and info.ideal_core >= 0) and ("CPU" .. tostring(info.ideal_core)) or (zh and "自由调度" or "auto")
    if zh then
        return string.format("  [硬件档位] 分片=%s 档位=%s | 线程=%d(P核=%d, 亲和=%s) 内存=%.1fGB | EcoQoS关闭=%s mimalloc延迟=%dms | 压缩=L%d 队列=%dMB 寻路池=%d 副本限流=%d | GC应急=%dMB(斜坡%.0fMB 忙=%.2fms)",
            tostring(info.shard or "?"), tname,
            info.cores or 0, info.perf_cores or 0, core_str, (info.ram_mb or 0) / 1024,
            tostring(info.eco_qos_disabled == true), info.mi_purge_ms or 0,
            info.deflate_level or 5, info.async_queue_mb or 64, info.astar_pool or 64,
            info.replica_construct_budget or 0,
            info.gc_emerg_mb or 256, info.gc_ramp_mb or 32, info.gc_busy_ms or 0.35)
    else
        return string.format("  [HWTier] shard=%s tier=%s | cores=%d(P=%d, ideal=%s) ram=%.1fGB | ecoOff=%s miPurge=%dms | deflate=L%d asyncQ=%dMB astarPool=%d repPace=%d | gcEmerg=%dMB(ramp=%.0fMB busy=%.2fms)",
            tostring(info.shard or "?"), tname,
            info.cores or 0, info.perf_cores or 0, core_str, (info.ram_mb or 0) / 1024,
            tostring(info.eco_qos_disabled == true), info.mi_purge_ms or 0,
            info.deflate_level or 5, info.async_queue_mb or 64, info.astar_pool or 64,
            info.replica_construct_budget or 0,
            info.gc_emerg_mb or 256, info.gc_ramp_mb or 32, info.gc_busy_ms or 0.35)
    end
end

rawset(G, "c_hyperpacing", function(budget)
    local zh = ResolveServerIsZh()
    local fnSet = rawget(G, "HyperCore_SetReplicaPacing")
    local fnGet = rawget(G, "HyperCore_GetHardwareInfo")
    if budget ~= nil then
        if type(fnSet) ~= "function" then
            print(zh and "[HyperCore 副本限流] 原生引擎未安装，无法调节副本构造分帧限流。"
                     or "[HyperCore RepPacing] Native engine not installed.")
            return false
        end
        local ok, applied = fnSet(budget)
        if ok and type(applied) == "number" then
            HC_LUA_STATS.replica_pacing_budget = applied
        end
        print(zh
            and string.format("[HyperCore 副本限流] 当前 Tier-1 每刻构造上限 -> %d (0=关闭, auto=跟随硬件档位)", applied or 0)
            or string.format("[HyperCore RepPacing] Effective Tier-1 construct budget -> %d/tick (0=off, 'auto'=tier-managed)", applied or 0))
        return applied
    end
    local info = (type(fnGet) == "function") and fnGet() or nil
    if type(info) == "table" then
        local cur = info.replica_construct_budget or 0
        print(zh
            and string.format("[HyperCore 副本限流] 当前=%d/刻 (手动覆盖=%s) | 用法: c_hyperpacing('auto'|0|16..1024)",
                cur, tostring(info.replica_budget_explicit == true))
            or string.format("[HyperCore RepPacing] current=%d/tick (explicit=%s) | Usage: c_hyperpacing('auto'|0|16..1024)",
                cur, tostring(info.replica_budget_explicit == true)))
        return cur
    end
    print(zh and "[HyperCore 副本限流] 原生引擎未安装。" or "[HyperCore RepPacing] Native engine not installed.")
    return -1
end)

rawset(G, "c_hypertier", function(tier)
    local zh = ResolveServerIsZh()
    local fnSet = rawget(G, "HyperCore_SetHardwareTier")
    local fnGet = rawget(G, "HyperCore_GetHardwareInfo")
    if tier ~= nil then
        if type(fnSet) ~= "function" then
            print(zh and "[HyperCore 硬件档位] 原生引擎未安装，无法切换底层硬件档位。"
                     or "[HyperCore HWTier] Native engine not installed.")
            return false
        end
        local ok, applied = fnSet(tier)
        if ok and type(applied) == "number" then
            HC_LUA_STATS.hardware_tier = applied
        end
        local info = (type(fnGet) == "function") and fnGet() or nil
        local line = FormatHwTierLine(info, zh)
        if line then print(line) end
        return applied or HC_LUA_STATS.hardware_tier
    end
    local info = (type(fnGet) == "function") and fnGet() or nil
    local line = FormatHwTierLine(info, zh)
    if line then
        print(line)
        print(zh and "  用法: c_hypertier(0|1|2) 或 c_hypertier('low'|'balanced'|'unleashed')"
                 or "  Usage: c_hypertier(0|1|2) or c_hypertier('low'|'balanced'|'unleashed')")
        return info.tier or HC_LUA_STATS.hardware_tier
    end
    print(zh and "[HyperCore 硬件档位] 原生引擎未安装。" or "[HyperCore HWTier] Native engine not installed.")
    return HC_LUA_STATS.hardware_tier
end)

rawset(G, "c_hyperstats", function()
    local zh = ResolveServerIsZh()
    print(zh
        and string.format("=== DST HyperCore 服务端 v1.6.0 性能体检 (逻辑刻=%dHz) ===", HC_LUA_STATS.sim_tick_rate)
        or string.format("=== DST HyperCore Server v1.6.0 X-Ray Stats (SimTick=%dHz) ===", HC_LUA_STATS.sim_tick_rate))
    local _getHw = rawget(G, "HyperCore_GetHardwareInfo")
    if type(_getHw) == "function" then
        local hw_line = FormatHwTierLine(_getHw(), zh)
        if hw_line then print(hw_line) end
    end
    local _getStats = rawget(G, "HyperCore_GetStats")
    if type(_getStats) == "function" then
        local s = _getStats()
        local ticks = math.max(1, s.ticks_total or 1)
        if zh then
            print(string.format("  [原生刻] 总刻数=%d | 单刻耗时(均=%.0f P95=%.0f P99=%.0f 峰值=%.0f 超时=%d)",
                s.ticks_total, s.tick_avg_us, s.tick_p95_us, s.tick_p99_us, s.tick_max_us, s.tick_overruns))
            print(string.format("  [垃圾回收] 均=%.0fus/刻 峰值=%.0fus 全量=%d 内存=%dKB 预算=%dus",
                s.gc_us_sum / ticks, s.gc_max_us, s.gc_full_count, s.gc_last_kb, s.gc_last_budget_us))
            print(string.format("  [空间网格] 实体查询=%d (均=%.0fus/刻) | 零拷贝=%d 光照=%d 遍历格=%d",
                s.find_entities_calls, s.find_entities_us_sum / ticks, s.spatial_zerocopy_hits, s.light_spatial_queries or 0, s.spatial_cells_visited))
            print(string.format("  [极速寻路(%s)] 初始化=%d 步数=%d 总计=%.2fms 成功=%d 失败=%d 回退=%d",
                tostring(s.opt_fast_astar == true), s.astar_inits or 0, s.astar_steps or 0, (s.astar_us_sum or 0) / 1000,
                s.astar_completed or 0, s.astar_failed or 0, s.astar_fallbacks or 0))
            print(string.format("  [极速序列] FastDump=%d次 %.2fms (%.2fMB 回退=%d) | FastJson(编=%d 解=%d 回退=%d)",
                s.fastdump_calls, s.fastdump_us_sum / 1000, s.fastdump_bytes_sum / (1024*1024), s.fastdump_fallbacks,
                s.fastjson_enc_calls or 0, s.fastjson_dec_calls or 0, s.fastjson_fallbacks or 0))
            print(string.format("  [异步压缩] deflate=%d次 %.2fms (入=%.2fMB 出=%.2fMB) | 解压=%d次 (出=%.2fMB)",
                s.deflate_calls, s.deflate_us_sum / 1000, s.deflate_in_bytes / (1024*1024), s.deflate_out_bytes / (1024*1024),
                s.uncomp_calls or 0, (s.uncomp_out_bytes or 0) / (1024*1024)))
            local luaC = math.max(1, s.prof_lua_update_calls or 1)
            local netC = math.max(1, s.prof_net_update_calls or 1)
            local repC = math.max(1, s.prof_replica_update_calls or 1)
            print(string.format("  [分阶段] Lua更新=%.0fus(峰=%d) 网络=%.0fus(峰=%d) 副本同步=%.0fus(峰=%d)",
                (s.prof_lua_update_us_sum or 0) / luaC, s.prof_lua_update_us_max or 0,
                (s.prof_net_update_us_sum or 0) / netC, s.prof_net_update_us_max or 0,
                (s.prof_replica_update_us_sum or 0) / repC, s.prof_replica_update_us_max or 0))
            print(string.format("  [副本加速(%s)] 预算=%d/刻 近距感知=%s | QRL=%d 构造=%d 销毁=%d | 延后=%d 洪峰刻=%d 父提升=%d 近距直达=%d",
                tostring(s.opt_replica_fastpath == true), s.replica_construct_budget or 0,
                tostring(s.replica_proximity_active == true),
                s.replica_qrl_calls or 0, s.replica_constructed_total or 0, s.replica_destroyed_total or 0,
                s.replica_paced_deferred_total or 0, s.replica_paced_burst_ticks or 0,
                s.replica_paced_parent_promotes or 0, s.replica_paced_near_bypasses or 0))
            print(string.format("  [IO与网桥] 负缓存(%s)=%d/%d | 异步存盘(%s)=入队%d 完成%d 压缩%d(%.2fMB %.1fms) 刷盘%d 回退%d 错%d IO=%.2fms | 优先RPC(%s)=直达%d 分流%d/%d",
                tostring(s.opt_fs_neg_cache == true), s.fs_neg_hits or 0, s.fs_neg_misses or 0,
                tostring(s.opt_async_save == true), s.async_save_enqueued or 0, s.async_save_committed or 0,
                s.async_save_compressed or 0, (s.async_save_bytes or 0) / (1024*1024), (s.async_save_compress_us_sum or 0) / 1000,
                s.async_save_flushes or 0, s.async_save_fallbacks or 0, s.async_save_errors or 0,
                (s.async_save_io_us_sum or 0) / 1000,
                tostring(s.opt_rpc_qos == true), s.rpc_qos_imm or 0, s.rpc_qos_off_ch0 or 0, s.rpc_qos_total or 0))
        else
            print(string.format("  [Native] ticks=%d | tick_us(avg=%.0f p95=%.0f p99=%.0f max=%.0f overruns=%d)",
                s.ticks_total, s.tick_avg_us, s.tick_p95_us, s.tick_p99_us, s.tick_max_us, s.tick_overruns))
            print(string.format("  [Native] GC: avg=%.0fus/t max=%.0fus full=%d kb=%d budget=%dus",
                s.gc_us_sum / ticks, s.gc_max_us, s.gc_full_count, s.gc_last_kb, s.gc_last_budget_us))
            print(string.format("  [Native] SpatialZC: FindEnts=%d (avg=%.0fus/t) | TotalZC=%d LightZC=%d cells=%d",
                s.find_entities_calls, s.find_entities_us_sum / ticks, s.spatial_zerocopy_hits, s.light_spatial_queries or 0, s.spatial_cells_visited))
            print(string.format("  [Native] FastAStar(%s): inits=%d steps=%d total=%.2fms ok=%d fail=%d fb=%d",
                tostring(s.opt_fast_astar == true), s.astar_inits or 0, s.astar_steps or 0, (s.astar_us_sum or 0) / 1000,
                s.astar_completed or 0, s.astar_failed or 0, s.astar_fallbacks or 0))
            print(string.format("  [Native] FastDump: calls=%d total=%.2fms MB=%.2f fb=%d | FastJson: enc=%d dec=%d fb=%d",
                s.fastdump_calls, s.fastdump_us_sum / 1000, s.fastdump_bytes_sum / (1024*1024), s.fastdump_fallbacks,
                s.fastjson_enc_calls or 0, s.fastjson_dec_calls or 0, s.fastjson_fallbacks or 0))
            print(string.format("  [Native] libdeflate: calls=%d total=%.2fms in=%.2fMB out=%.2fMB | uncomp=%d out=%.2fMB",
                s.deflate_calls, s.deflate_us_sum / 1000, s.deflate_in_bytes / (1024*1024), s.deflate_out_bytes / (1024*1024),
                s.uncomp_calls or 0, (s.uncomp_out_bytes or 0) / (1024*1024)))
            local luaC = math.max(1, s.prof_lua_update_calls or 1)
            local netC = math.max(1, s.prof_net_update_calls or 1)
            local repC = math.max(1, s.prof_replica_update_calls or 1)
            print(string.format("  [Native] SubPhase: luaUpd=%.0fus(max=%d) netUpd=%.0fus(max=%d) repUpd=%.0fus(max=%d)",
                (s.prof_lua_update_us_sum or 0) / luaC, s.prof_lua_update_us_max or 0,
                (s.prof_net_update_us_sum or 0) / netC, s.prof_net_update_us_max or 0,
                (s.prof_replica_update_us_sum or 0) / repC, s.prof_replica_update_us_max or 0))
            print(string.format("  [Native] RepFast(%s): budget=%d/t prox=%s | qrl=%d con=%d dst=%d | def=%d bursts=%d parentPro=%d nearByp=%d",
                tostring(s.opt_replica_fastpath == true), s.replica_construct_budget or 0,
                tostring(s.replica_proximity_active == true),
                s.replica_qrl_calls or 0, s.replica_constructed_total or 0, s.replica_destroyed_total or 0,
                s.replica_paced_deferred_total or 0, s.replica_paced_burst_ticks or 0,
                s.replica_paced_parent_promotes or 0, s.replica_paced_near_bypasses or 0))
            print(string.format("  [Native] FSNeg(%s): hits=%d misses=%d | AsyncSave(%s): enq=%d ok=%d comp=%d MB=%.2f flush=%d fb=%d err=%d comp=%.1fms io=%.2fms | RpcQoS(%s): imm=%d offCh0=%d tot=%d",
                tostring(s.opt_fs_neg_cache == true), s.fs_neg_hits or 0, s.fs_neg_misses or 0,
                tostring(s.opt_async_save == true), s.async_save_enqueued or 0, s.async_save_committed or 0,
                s.async_save_compressed or 0, (s.async_save_bytes or 0) / (1024*1024), s.async_save_flushes or 0,
                s.async_save_fallbacks or 0, s.async_save_errors or 0,
                (s.async_save_compress_us_sum or 0) / 1000, (s.async_save_io_us_sum or 0) / 1000,
                tostring(s.opt_rpc_qos == true), s.rpc_qos_imm or 0, s.rpc_qos_off_ch0 or 0, s.rpc_qos_total or 0))
        end
    else
        print(zh
            and "  [原生] 未安装原生插件 (当前以纯 Lua 优化模式运行)"
            or "  [Native] iphlpapi.dll / libhypercore.so not installed (running pure-Lua Layer 2/3 mode)")
    end
    -- [Base-1/2/4] Elastic 60Hz + Net-30Hz + Input Micro-Flush telemetry (pcall-guarded)
    do
        local tel = HC_ReadTelemetry()
        local net_stats = nil
        do
            local fnS = rawget(G, "HyperCore_GetStats")
            if type(fnS) == "function" then
                local okS, sS = pcall(fnS)
                if okS and type(sS) == "table" then net_stats = sS end
            end
        end
        local tel_sim = (tel ~= nil) and tel.sim_hz or 0
        local tel_net = (tel ~= nil) and tel.net_hz or ((net_stats ~= nil and type(net_stats.net_tick_rate) == "number") and net_stats.net_tick_rate or 0)
        local tel_ema = (tel ~= nil) and tel.ema or 0
        local tel_p95 = (tel ~= nil) and tel.p95 or 0
        local tel_eff = (tel ~= nil) and tel.effective_hz or 0
        local tel_ovl = (tel ~= nil) and math.floor(tel.overload + 0.5) or 0
        local tel_mf = (tel ~= nil) and tel.micro_flush or 0
        local net_mode = (net_stats ~= nil and type(net_stats.net_tick_mode) == "number") and net_stats.net_tick_mode or HC_LUA_STATS.net_tick_mode
        local ovl_name = (tel_ovl >= 2) and (zh and "红" or "RED") or ((tel_ovl == 1) and (zh and "黄" or "YELLOW") or (zh and "绿" or "GREEN"))
        local streak_txt = string.format("%d/%d", HC_SIM60_STATE.low_streak or 0, HC_SIM60_LOW_SAMPLES)
        local down_txt = string.format("%d/%d", HC_SIM60_STATE.high_streak or 0, HC_SIM60_HIGH_SAMPLES)
        local rname = HC_REASON_NAMES[HC_SIM60_STATE.last_reason or 0] or tostring(HC_SIM60_STATE.last_reason or 0)
        if zh then
            print(string.format("  [ELASTIC60] 策略=%s 启用=%s | 逻辑刻=%dHz 有效=%.1fHz | MSPT=%.2fms P95=%.2fms 过载=%d(%s) | 低载连续=%s 过载连续=%s 冷却=%.1fs | 最后原因=%s | 混装冲突=%d 宽限=%d",
                OPT_SIM60_POLICY, tostring(OPT_SIM_60HZ), math.floor(tel_sim + 0.5), tel_eff,
                tel_ema, tel_p95, tel_ovl, ovl_name, streak_txt, down_txt,
                HC_SIM60_STATE.cooldown_left or 0, rname,
                HC_LUA_STATS.sim60_mixed_snapshot, HC_LUA_STATS.sim60_unacked_snapshot))
            print(string.format("  [NET30] 模式=%s 网络快照=%dHz 配置=%s | 升降档=%d/%d (混装降档=%d)",
                tostring(net_mode), math.floor(tel_net + 0.5),
                tostring(OPT_NET30 and 30 or 15),
                HC_LUA_STATS.sim60_ups, HC_LUA_STATS.sim60_downs, HC_LUA_STATS.sim60_mixed_downgrades))
            local mf_in = (net_stats ~= nil and type(net_stats.micro_flush_inputs) == "number") and net_stats.micro_flush_inputs or 0
            local mf_co = (net_stats ~= nil and type(net_stats.micro_flush_coalesced) == "number") and net_stats.micro_flush_coalesced or 0
            print(string.format("  [MICROFLUSH] 实际唤醒=%d 归类输入=%d 同刻合并=%d | 握手确认=%d 遥测发送=%d",
                tel_mf, mf_in, mf_co, HC_LUA_STATS.sim60_client_acks, HC_LUA_STATS.telemetry_sends))
        else
            print(string.format("  [ELASTIC60] policy=%s enabled=%s | sim=%dHz eff=%.1fHz | MSPT=%.2fms P95=%.2fms overload=%d(%s) | low_streak=%s high_streak=%s cooldown=%.1fs | last_reason=%s | mixed=%d grace=%d",
                OPT_SIM60_POLICY, tostring(OPT_SIM_60HZ), math.floor(tel_sim + 0.5), tel_eff,
                tel_ema, tel_p95, tel_ovl, ovl_name, streak_txt, down_txt,
                HC_SIM60_STATE.cooldown_left or 0, rname,
                HC_LUA_STATS.sim60_mixed_snapshot, HC_LUA_STATS.sim60_unacked_snapshot))
            print(string.format("  [NET30] mode=%s net_tick_rate=%dHz cfg=%s | transitions up/down=%d/%d (mixed_downs=%d)",
                tostring(net_mode), math.floor(tel_net + 0.5),
                tostring(OPT_NET30 and 30 or 15),
                HC_LUA_STATS.sim60_ups, HC_LUA_STATS.sim60_downs, HC_LUA_STATS.sim60_mixed_downgrades))
            local mf_in = (net_stats ~= nil and type(net_stats.micro_flush_inputs) == "number") and net_stats.micro_flush_inputs or 0
            local mf_co = (net_stats ~= nil and type(net_stats.micro_flush_coalesced) == "number") and net_stats.micro_flush_coalesced or 0
            print(string.format("  [MICROFLUSH] flushes=%d inputs=%d coalesced=%d | client_acks=%d telemetry_sends=%d",
                tel_mf, mf_in, mf_co, HC_LUA_STATS.sim60_client_acks, HC_LUA_STATS.telemetry_sends))
        end
    end

    print(zh
        and string.format("  [Lua优化] 鱼人短路=%d 过滤=%d 错峰苏醒=%d 惰性腐烂(暂停=%d 同步=%d 退让=%d) 极速存档=%d/%d 自动堆叠=%d 野牛拦截=%d",
            HC_LUA_STATS.merm_retarget_shortcircuits,
            HC_LUA_STATS.merm_retarget_filtered_calls,
            HC_LUA_STATS.staggered_wakes,
            HC_LUA_STATS.perish_paused_now,
            HC_LUA_STATS.perish_syncs,
            HC_LUA_STATS.perish_mod_yields,
            HC_LUA_STATS.fastdump_hits,
            HC_LUA_STATS.fastdump_fallbacks,
            HC_LUA_STATS.autostack_merges,
            HC_LUA_STATS.beefalo_cap_blocks)
        or string.format("  [Lua] MermShortCircuit=%d MermFiltered=%d StaggerWake=%d Perish(Paused=%d Syncs=%d Yields=%d) FastDumpHits=%d/%d AutoStack=%d BeefaloCapBlocks=%d",
            HC_LUA_STATS.merm_retarget_shortcircuits,
            HC_LUA_STATS.merm_retarget_filtered_calls,
            HC_LUA_STATS.staggered_wakes,
            HC_LUA_STATS.perish_paused_now,
            HC_LUA_STATS.perish_syncs,
            HC_LUA_STATS.perish_mod_yields,
            HC_LUA_STATS.fastdump_hits,
            HC_LUA_STATS.fastdump_fallbacks,
            HC_LUA_STATS.autostack_merges,
            HC_LUA_STATS.beefalo_cap_blocks))
end)

do
    local prof_active = false
    local _tonumber = G.tonumber
    local _type = G.type
    local _pairs = G.pairs
    local _print = G.print
    local _string = G.string
    local _table = G.table
    local _math = G.math
    local function ClassifyServerProfSource(src, zh)
        if type(src) ~= "string" then
            return zh and "[其他脚本]" or "[Other]"
        end
        local norm = _string.gsub(src, "\\", "/")
        local wdir = _string.match(norm, "(workshop%-%d+)/")
        if not wdir then
            wdir = _string.match(norm, "mods/([^/]+)/")
        end
        if wdir then
            if wdir == "hypercore_server" then
                return zh and "[HyperCore服务端]" or "[HyperCoreServer]"
            end
            local kmi = rawget(G, "KnownModIndex")
            if type(kmi) == "table" and type(kmi.GetModFancyName) == "function" then
                local ok_n, fname = pcall(kmi.GetModFancyName, kmi, wdir)
                if ok_n and type(fname) == "string" and #fname > 0 then
                    return fname .. " (" .. wdir .. ")"
                end
            end
            return wdir
        end
        if _string.find(norm, "^scripts/") or _string.find(norm, "/scripts/") then
            return zh and "[原版脚本]" or "[Vanilla]"
        end
        return zh and "[其他脚本]" or "[Other]"
    end

    rawset(G, "c_hyperprof", function(seconds)
        local zh = ResolveServerIsZh()
        local dbg = rawget(G, "debug")
        if _type(dbg) ~= "table" or _type(dbg.sethook) ~= "function" or _type(dbg.getinfo) ~= "function" then
            _print(zh and "[HyperCore 采样] 当前环境不支持 debug.sethook。" or "[HyperCore Prof] debug.sethook unavailable.")
            return false
        end
        if prof_active then
            _print(zh and "[HyperCore 采样] 正在采样中，请稍候。" or "[HyperCore Prof] Profiling already in progress.")
            return false
        end
        local dur = _tonumber(seconds) or 5
        if dur < 1 then dur = 1 end
        if dur > 30 then dur = 30 end

        local os_mod = rawget(G, "os")
        local get_time = (_type(os_mod) == "table" and _type(os_mod.clock) == "function")
            and os_mod.clock or (rawget(G, "GetTime") or function() return 0 end)
        local start_t = get_time()
        local stop_t = start_t + dur
        local counts = {}
        local mod_counts = {}
        local src_mod_cache = {}
        local total = 0
        prof_active = true

        local function FinishProf()
            if not prof_active then return end
            prof_active = false
            dbg.sethook()
            local fin_zh = ResolveServerIsZh()

            local mod_rows = {}
            for k, v in _pairs(mod_counts) do
                mod_rows[#mod_rows + 1] = { k = k, v = v }
            end
            _table.sort(mod_rows, function(a, b) return a.v > b.v end)

            local rows = {}
            for k, v in _pairs(counts) do
                rows[#rows + 1] = { k = k, v = v }
            end
            _table.sort(rows, function(a, b) return a.v > b.v end)

            _print(fin_zh
                and _string.format("=== HyperCore 服务端 Lua 热点与卡顿 Mod 归因 (耗时%.1fs, 样本=%d) ===",
                    _math.max(0.01, get_time() - start_t), total)
                or _string.format("=== HyperCore Server Lua Hotspot & Mod Culprit Profile (%.1fs, samples=%d) ===",
                    _math.max(0.01, get_time() - start_t), total))
            _print(fin_zh and "  --- Mod 占用排行 (Top Mods) ---" or "  --- Top Mods by Sample Share ---")
            local mod_limit = _math.min(10, #mod_rows)
            for i = 1, mod_limit do
                local pct = total > 0 and (100.0 * mod_rows[i].v / total) or 0.0
                _print(_string.format("  [M#%02d] %5.1f%% (%5d) %s", i, pct, mod_rows[i].v, mod_rows[i].k))
            end
            _print(fin_zh and "  --- 具体函数热点 Top 15 ---" or "  --- Top 15 Function Hotspots ---")
            local limit = _math.min(15, #rows)
            for i = 1, limit do
                local pct = total > 0 and (100.0 * rows[i].v / total) or 0.0
                _print(_string.format("  #%02d %5.1f%% (%5d) %s", i, pct, rows[i].v, rows[i].k))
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
                local raw_src = info.source or src
                local mlabel = src_mod_cache[raw_src]
                if not mlabel then
                    mlabel = ClassifyServerProfSource(raw_src, zh)
                    src_mod_cache[raw_src] = mlabel
                end
                mod_counts[mlabel] = (mod_counts[mlabel] or 0) + 1
                local line = info.linedefined or info.currentline or 0
                local name = info.name or "?"
                local key = _string.format("%s %s:%d (%s)", mlabel, src, line, name)
                counts[key] = (counts[key] or 0) + 1
                total = total + 1
            end
        end, "", 2000)

        local world = rawget(G, "TheWorld")
        if world and _type(world.DoTaskInTime) == "function" then
            world:DoTaskInTime(dur, FinishProf)
        elseif _type(rawget(G, "scheduler")) == "table" and _type(G.scheduler.ExecuteInTime) == "function" then
            G.scheduler:ExecuteInTime(dur, FinishProf)
        end
        _print(zh
            and _string.format("[HyperCore 采样] 正在采样 Lua 调用热点（%.0f秒，每 2000 条指令一次）...", dur)
            or _string.format("[HyperCore Prof] Sampling Lua callsites for %.0fs (every 2000 instructions)...", dur))
        return true
    end)
end

do
    local SRV_CULPRIT_ZH = {
        SRV_LUA         = "服务端Lua脚本",
        SRV_GC          = "服务端GC回收",
        SRV_NET         = "服务端网络更新",
        SRV_REPLICA     = "实体副本同步",
        SRV_SPATIAL     = "空间网格查询",
        SRV_ASTAR       = "寻路计算",
        SRV_SAVE_IO     = "存档序列化/IO",
        SRV_OTHER_OR_OS = "其他CPU或系统阻塞",
        SRV_MIXED       = "混合因素",
    }

    local function FormatEpochMsShort(epochMs)
        local em = G.tonumber(epochMs) or 0
        if em <= 0 then return "--:--:--.000" end
        local sec = math.floor(em / 1000)
        local ms = math.floor(em - sec * 1000)
        local os_mod = rawget(G, "os")
        if type(os_mod) == "table" and type(os_mod.date) == "function" then
            local okD, s = pcall(os_mod.date, "%H:%M:%S", sec)
            if okD and type(s) == "string" then
                return string.format("%s.%03d", s, ms)
            end
        end
        return string.format("%ds.%03d", sec % 86400, ms)
    end

    rawset(G, "c_hyperblackbox", function(arg)
        local zh = ResolveServerIsZh()
        if type(arg) == "string" then
            local cmd = arg:lower()
            if cmd == "clear" then
                local fnClr = rawget(G, "HyperCore_ClearBlackbox")
                if type(fnClr) ~= "function" then
                    print(zh and "[HyperCore 黑匣子] 未检测到原生黑匣子接口。"
                             or "[HyperCore Blackbox] Native blackbox API unavailable.")
                    return false
                end
                local ok = pcall(fnClr)
                print(zh and ("[HyperCore 黑匣子] 已清空服务端超刻缓存 -> " .. tostring(ok))
                         or ("[HyperCore Blackbox] Cleared server spike ring -> " .. tostring(ok)))
                return ok == true
            elseif cmd == "export" then
                local fnExp = rawget(G, "HyperCore_ExportBlackbox")
                if type(fnExp) ~= "function" then
                    print(zh and "[HyperCore 黑匣子] 未检测到原生黑匣子接口。"
                             or "[HyperCore Blackbox] Native blackbox API unavailable.")
                    return false
                end
                local okCall, okExp, outPath = pcall(fnExp)
                if okCall and okExp then
                    print(zh and string.format("[HyperCore 黑匣子] 已导出 JSON 快照 -> %s", tostring(outPath))
                             or string.format("[HyperCore Blackbox] Exported JSON snapshot -> %s", tostring(outPath)))
                    return true
                else
                    print(zh and string.format("[HyperCore 黑匣子] 导出失败 -> %s", tostring(outPath or ""))
                             or string.format("[HyperCore Blackbox] Export failed -> %s", tostring(outPath or "")))
                    return false
                end
            end
        end

        local fnGet = rawget(G, "HyperCore_GetBlackbox")
        if type(fnGet) ~= "function" then
            print(zh and "[HyperCore 黑匣子] 未检测到原生黑匣子接口。"
                     or "[HyperCore Blackbox] Native blackbox API unavailable.")
            return false
        end

        local limit = G.tonumber(arg) or 10
        limit = math.max(1, math.min(64, math.floor(limit)))
        local okGet, total, _, jsonStr = pcall(fnGet, limit)
        if not okGet or type(jsonStr) ~= "string" then
            print(zh and "[HyperCore 黑匣子] 读取原生缓存失败。"
                     or "[HyperCore Blackbox] Failed reading native ring.")
            return false
        end

        local json_mod = rawget(G, "json")
        if type(json_mod) ~= "table" and type(G.require) == "function" then
            local okJ, mJ = pcall(G.require, "json")
            if okJ and type(mJ) == "table" then json_mod = mJ end
        end
        if type(json_mod) ~= "table" or type(json_mod.decode) ~= "function" then
            print(jsonStr)
            return true
        end

        local okDec, tbl = pcall(json_mod.decode, jsonStr)
        if not okDec or type(tbl) ~= "table" then
            print(jsonStr)
            return true
        end

        local evs = type(tbl.events) == "table" and tbl.events or {}
        local threshMs = G.tonumber(tbl.threshold_ms) or 33
        local totCount = G.tonumber(tbl.total) or G.tonumber(total) or #evs
        print(zh
            and string.format("=== HyperCore 服务端超刻黑匣子 (累计=%d, 阈值=%dms, 显示=%d条) ===",
                totCount, threshMs, #evs)
            or string.format("=== HyperCore Server Spike Blackbox (total=%d, thresh=%dms, showing=%d) ===",
                totCount, threshMs, #evs))
        if #evs == 0 then
            print(zh and "  (暂无服务端超刻记录)" or "  (no server tick overrun events recorded yet)")
            return true
        end

        for i = 1, #evs do
            local e = evs[i]
            local ts = FormatEpochMsShort(e.epoch_ms)
            local tag = tostring(e.culprit or "SRV_MIXED")
            local culpritLbl = zh and ((SRV_CULPRIT_ZH[tag] or tag) .. "(" .. tag .. ")") or tag
            local gcTag = ((e.gc_full or 0) ~= 0) and (zh and " [全量GC]" or " [FULL_GC]") or ""
            print(zh
                and string.format(
                    "  #%02d [%s] 刻#%d (%dHz) [%s]%s | 总刻=%.2fms (预算=%.2f) | Lua=%.2f GC=%.2f(%dKB) 网络=%.2f 副本=%.2f 查询=%.2f 寻路=%.2f 存档=%.2f 其他=%.2f",
                    i, ts, G.tonumber(e.tick_seq) or 0, G.tonumber(e.sim_hz) or 30, culpritLbl, gcTag,
                    (G.tonumber(e.total_us) or 0) * 0.001,
                    (G.tonumber(e.budget_us) or 0) * 0.001,
                    (G.tonumber(e.lua_us) or 0) * 0.001,
                    (G.tonumber(e.gc_us) or 0) * 0.001, G.tonumber(e.gc_kb) or 0,
                    (G.tonumber(e.net_us) or 0) * 0.001,
                    (G.tonumber(e.replica_us) or 0) * 0.001,
                    (G.tonumber(e.find_ent_us) or 0) * 0.001,
                    (G.tonumber(e.astar_us) or 0) * 0.001,
                    (G.tonumber(e.save_us) or 0) * 0.001,
                    (G.tonumber(e.other_us) or 0) * 0.001)
                or string.format(
                    "  #%02d [%s] Tick#%d (%dHz) [%s]%s | Total=%.2fms (Budget=%.2f) | Lua=%.2f GC=%.2f(%dKB) Net=%.2f Rep=%.2f Find=%.2f AStar=%.2f Save=%.2f Other=%.2f",
                    i, ts, G.tonumber(e.tick_seq) or 0, G.tonumber(e.sim_hz) or 30, culpritLbl, gcTag,
                    (G.tonumber(e.total_us) or 0) * 0.001,
                    (G.tonumber(e.budget_us) or 0) * 0.001,
                    (G.tonumber(e.lua_us) or 0) * 0.001,
                    (G.tonumber(e.gc_us) or 0) * 0.001, G.tonumber(e.gc_kb) or 0,
                    (G.tonumber(e.net_us) or 0) * 0.001,
                    (G.tonumber(e.replica_us) or 0) * 0.001,
                    (G.tonumber(e.find_ent_us) or 0) * 0.001,
                    (G.tonumber(e.astar_us) or 0) * 0.001,
                    (G.tonumber(e.save_us) or 0) * 0.001,
                    (G.tonumber(e.other_us) or 0) * 0.001))
        end
        return true
    end)
end
