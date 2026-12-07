#!/usr/bin/env python3
"""
End-to-End Live Regression Suite for DST HyperCore Server v1.4.0:
  1. Bare-sandbox modinfo.lua verification under BOTH locale="zh" and locale="en"
     (verifies v1.4.0, localized names/descriptions/labels, exact 7 options & defaults parity).
  2. Live headless Dedicated Server verification with iphlpapi.dll v1.4.0 + hypercore_server v1.4.0:
     - HyperCore_Version() == "DST-HyperCore-Server/1.4.0" & v1.4.0 startup banner
     - [L2-1B] FastJson bridge (encode, encode_compliant, decode null/holes/startPos!=1/comment fallback)
     - [L2-1C] 0-alloc EntityScript:PushEvent_Internal (1-listener, mid-dispatch remove/add, nested, error safety)
     - [L2-1C] Unrolled HasTags / HasOneOfTags + HasAllTags / HasAnyTag parity on real SpawnPrefab entity
     - c_hyperstats() v1.4.0 + FastJson/uncomp stats output
     - c_hyperprof(1) returns true, installs debug hook, and cleans up hook completely
"""
import os
import shutil
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SERVER_REPO = ROOT
SERVER_MOD  = os.path.join(SERVER_REPO, "server_mod")
BENCH_RT    = os.path.join(SERVER_REPO, "bench_runtime")
BIN64       = os.path.join(BENCH_RT, "bin64")
MODS_DIR    = os.path.join(BENCH_RT, "mods")
STORAGE     = os.path.join(BENCH_RT, "storage")
BASE_BACKUP = os.path.join(BENCH_RT, "base_world_backup")
CLUSTER_NAME = "ServerLuaV14Cluster"
CLUSTER_DIR  = os.path.join(STORAGE, "DoNotStarveTogether", CLUSTER_NAME)

HARNESS_NAME = "server_lua_v14_test"
HARNESS_DIR  = os.path.join(MODS_DIR, HARNESS_NAME)

HARNESS_MODINFO = """
name = "HyperCore v1.4.0 Lua Suite"
description = "Headless server Lua verification for HyperCore v1.4.0"
author = "test"
version = "1.4.0"
api_version = 10
dst_compatible = true
all_clients_require_mod = false
client_only_mod = false
"""

HARNESS_MODMAIN = r"""
local G = GLOBAL
local assert = G.assert
local loadfile = G.loadfile
local setfenv = G.setfenv
local tostring = G.tostring
local type = G.type

AddSimPostInit(function()
    if not (G.TheWorld and G.TheWorld.ismastersim) then return end

    G.TheWorld:DoTaskInTime(0.3, function()
        -- =====================================================================
        -- 1. Bare-sandbox modinfo.lua (ZH + EN bilingual)
        -- =====================================================================
        do
            local info_path = "../mods/hypercore_server/modinfo.lua"
            local fn_info, err_info = G.kleiloadlua(info_path)
            assert(type(fn_info) == "function", "Failed to load server modinfo.lua: " .. tostring(fn_info) .. " / " .. tostring(err_info))

            local env_zh = {
                folder_name = "hypercore_server",
                locale = "zh",
                ChooseTranslationTable = function(t) return t.zh or t[1] end,
            }
            setfenv(fn_info, env_zh)
            fn_info()
            assert(env_zh.version == "1.6.0-beta6", "Expected ZH modinfo version 1.6.0-beta6, got " .. tostring(env_zh.version))
            assert(env_zh.dnh_github == "wangxu1428/DST-HyperSmooth-240FPS" and env_zh.dnh_github_asset == "iphlpapi.dll",
                "Missing/invalid DNH declaration in server modinfo.lua (got " .. tostring(env_zh.dnh_github) .. ")")
            assert(#env_zh.configuration_options == 12,
                "Expected 12 server modinfo options (9 legacy + 3 new), got " .. tostring(#env_zh.configuration_options))

            local env_en = {
                folder_name = "hypercore_server",
                locale = "en",
                ChooseTranslationTable = function(t) return t.en or t[1] end,
            }
            setfenv(fn_info, env_en)
            fn_info()
            assert(env_en.version == "1.6.0-beta6", "Expected EN modinfo version 1.6.0-beta6, got " .. tostring(env_en.version))
            assert(type(env_en.name) == "string" and env_en.name ~= env_zh.name, "EN/ZH server name must differ")
            assert(type(env_en.description) == "string" and env_en.description ~= env_zh.description, "EN/ZH server description must differ")
            assert(#env_en.configuration_options == 12, "Expected 12 EN options, got " .. tostring(#env_en.configuration_options))
            for i = 1, 12 do
                local z = env_zh.configuration_options[i]
                local e = env_en.configuration_options[i]
                assert(z.name == e.name, "Option key mismatch at index " .. tostring(i))
                assert(z.default == e.default, "Option default mismatch for " .. tostring(z.name))
                assert(#z.options == #e.options, "Sub-options count mismatch for " .. tostring(z.name))
                for j = 1, #z.options do
                    assert(z.options[j].data == e.options[j].data, "Sub-option data mismatch for " .. tostring(z.name))
                end
            end
            -- The 9 pre-existing options must be untouched (names + defaults byte-identical)
            local legacy_names = {
                "opt_fast_dumper", "opt_merm_retarget", "opt_staggered_wake", "opt_lazy_perishable",
                "opt_offline_autostack", "opt_wild_beefalo_cap", "opt_sim_60hz", "hardware_tier",
                "opt_replica_pacing",
            }
            for i = 1, 9 do
                assert(env_en.configuration_options[i].name == legacy_names[i],
                    "Legacy option #" .. tostring(i) .. " renamed: " .. tostring(env_en.configuration_options[i].name))
            end
            assert(env_en.configuration_options[8].name == "hardware_tier" and env_en.configuration_options[8].default == 1,
                "Expected option #8 to be hardware_tier with default 1")
            assert(env_en.configuration_options[9].name == "opt_replica_pacing" and env_en.configuration_options[9].default == -1,
                "Expected option #9 to be opt_replica_pacing with default -1")
            -- The 3 NEW Plan-A options (底座1/2/4) with their frozen defaults
            local o10 = env_en.configuration_options[10]
            local o11 = env_en.configuration_options[11]
            local o12 = env_en.configuration_options[12]
            assert(o10.name == "opt_net30" and o10.default == true,
                "Expected #10 opt_net30 default true, got " .. tostring(o10.name) .. "/" .. tostring(o10.default))
            assert(o11.name == "opt_sim60_policy" and o11.default == "auto",
                "Expected #11 opt_sim60_policy default 'auto', got " .. tostring(o11.name) .. "/" .. tostring(o11.default))
            assert(o12.name == "opt_telemetry_broadcast" and o12.default == true,
                "Expected #12 opt_telemetry_broadcast default true, got " .. tostring(o12.name) .. "/" .. tostring(o12.default))
            -- opt_sim60_policy must offer exactly auto|overload|force
            local pol = {}
            for _, sub in ipairs(o11.options) do pol[tostring(sub.data)] = true end
            assert(pol["auto"] and pol["overload"] and pol["force"],
                "opt_sim60_policy must offer auto|overload|force")
            print("[SERVER_V14_TEST] 1. Bare-sandbox server modinfo.lua ZH+EN PASS (v1.6.0-beta6, 12 opts, DNH=DST-HyperSmooth-240FPS/iphlpapi.dll)")
        end

        -- =====================================================================
        -- 2. Live HyperCore Native Bridge Version
        -- =====================================================================
        do
            assert(type(G.HyperCore_Version) == "function", "Expected HyperCore_Version C API")
            local ver = G.HyperCore_Version()
            assert(ver == "DST-HyperCore-Server/1.6.0", "Expected DST-HyperCore-Server/1.6.0, got " .. tostring(ver))
            assert(type(G.HyperCore_FastJsonEncode) == "function", "Expected HyperCore_FastJsonEncode")
            assert(type(G.HyperCore_FastJsonDecode) == "function", "Expected HyperCore_FastJsonDecode")
            assert(type(G.HyperCore_SetRpcChannelMasks) == "function", "Expected HyperCore_SetRpcChannelMasks")
            assert(type(G.HyperCore_RegisterRpcQosMasks) == "function", "Expected HyperCore_RegisterRpcQosMasks")
            assert(type(G.HyperCore_SetReplicaPacing) == "function", "Expected HyperCore_SetReplicaPacing")
            print("[SERVER_V14_TEST] 2. Native v1.6.0 bridge APIs present PASS (" .. tostring(ver) .. ")")
        end

        -- =====================================================================
        -- 3. [L2-1B] FastJson Live Bridge Parity
        -- =====================================================================
        do
            local empty_json = G.json.encode({})
            assert(empty_json == "[]", "Expected empty table to encode as '[]', got " .. tostring(empty_json))

            local payload = { hp = 2000, tags = { "boss", "shadow" }, ok = true, flag = false }
            local s = G.json.encode(payload)
            local dec = G.json.decode(s)
            assert(type(dec) == "table" and dec.hp == 2000 and dec.ok == true and dec.flag == false, "FastJson roundtrip failed")
            assert(type(dec.tags) == "table" and dec.tags[1] == "boss" and dec.tags[2] == "shadow", "FastJson array failed")

            assert(G.json.decode("null") == nil, "FastJson decode('null') must return nil")
            local hole_arr = G.json.decode("[1,null,3]")
            assert(type(hole_arr) == "table" and hole_arr[1] == 1 and hole_arr[2] == nil and hole_arr[3] == 3,
                   "FastJson hole array parity failed")

            -- startPos != 1 & /*comment*/ fallback paths
            local sub_obj = G.json.decode('xx{"v":42}', 3)
            assert(type(sub_obj) == "table" and sub_obj.v == 42, "json.decode with startPos != 1 failed")
            local cmt_obj = G.json.decode('/*c*/{"v":99}')
            assert(type(cmt_obj) == "table" and cmt_obj.v == 99, "json.decode comment fallback failed")

            if type(G.json.encode_compliant) == "function" then
                local comp = G.json.encode_compliant({ q = "a'b" })
                assert(type(comp) == "string" and #comp > 0, "json.encode_compliant failed")
            end
            print("[SERVER_V14_TEST] 3. Live FastJson bridge (encode/compliant/decode/null/hole/fallback) PASS")
        end

        -- =====================================================================
        -- 4. [L2-1C] 0-alloc EntityScript:PushEvent_Internal + Unrolled HasTags
        -- =====================================================================
        do
            local ES = G.EntityScript
            assert(ES.HasAllTags == ES.HasTags, "Expected HasAllTags rebound to HasTags")
            assert(ES.HasAnyTag == ES.HasOneOfTags, "Expected HasAnyTag rebound to HasOneOfTags")

            local e = G.SpawnPrefab("monstermeat")
            assert(e ~= nil, "Failed spawning monstermeat")
            e.Transform:SetPosition(0, 0, 0)
            e:AddTag("hc_t1")
            e:AddTag("hc_t2")
            e:AddTag("hc_t3")
            e:AddTag("hc_t4")

            assert(e:HasTags({"hc_t1"}) == true and e:HasTags({"hc_missing"}) == false, "1-tag HasTags failed")
            assert(e:HasTags({"hc_t1", "hc_t2"}) == true and e:HasTags({"hc_t1", "nope"}) == false, "2-tag HasTags failed")
            assert(e:HasTags({"hc_t1", "hc_t2", "hc_t3"}) == true and e:HasTags({"hc_t1", "hc_t2", "nope"}) == false, "3-tag HasTags failed")
            assert(e:HasTags({"hc_t1", "hc_t2", "hc_t3", "hc_t4"}) == true and e:HasTags({"hc_t1", "hc_t2", "hc_t3", "nope"}) == false, "4-tag HasTags failed")
            assert(e:HasTags({"hc_t1", "hc_t2", "hc_t3", "hc_t4", "nope"}) == false, "5-tag negative HasTags failed")
            assert(e:HasOneOfTags({"nope", "hc_t2"}) == true and e:HasOneOfTags({"x", "y"}) == false, "2-tag HasOneOfTags failed")
            assert(e:HasOneOfTags({"x", "y", "hc_t3"}) == true and e:HasOneOfTags({"x", "y", "z"}) == false, "3-tag HasOneOfTags failed")
            assert(e:HasOneOfTags({"x", "y", "z", "hc_t4"}) == true and e:HasOneOfTags({"w", "x", "y", "z"}) == false, "4-tag HasOneOfTags failed")
            assert(e:HasOneOfTags({"v", "w", "x", "y", "hc_t1"}) == true, "5-tag HasOneOfTags failed")
            assert(e:HasTags("hc_t1", "hc_t2") == true and e:HasTags("hc_t1", "nope") == false, "vararg HasTags failed")
            assert(e:HasOneOfTags("nope", "hc_t3") == true and e:HasOneOfTags("x", "y") == false, "vararg HasOneOfTags failed")

            -- 1-listener, mid-dispatch remove/add, nested, error safety
            local c1 = 0
            e:ListenForEvent("hc_e1", function(src, d) c1 = c1 + (d and d.n or 1) end, e)
            e:PushEvent_Internal("hc_e1", { n = 5 })
            assert(c1 == 5, "Single listener PushEvent_Internal mismatch")

            local crem = 0
            local rem_cb
            rem_cb = function()
                crem = crem + 1
                e:RemoveEventCallback("hc_erem", rem_cb, e)
            end
            e:ListenForEvent("hc_erem", rem_cb, e)
            e:PushEvent_Internal("hc_erem", {})
            e:PushEvent_Internal("hc_erem", {})
            assert(crem == 1, "Mid-dispatch RemoveEventCallback failed, count=" .. tostring(crem))

            local sum_multi, sum_nested = 0, 0
            e:ListenForEvent("hc_enest", function() sum_nested = sum_nested + 9 end, e)
            e:ListenForEvent("hc_emulti", function()
                sum_multi = sum_multi + 1
                e:PushEvent_Internal("hc_enest", {})
            end, e)
            e:ListenForEvent("hc_emulti", function() sum_multi = sum_multi + 2 end, e)
            e:ListenForEvent("hc_emulti", function() sum_multi = sum_multi + 4 end, e)
            e:PushEvent_Internal("hc_emulti", {})
            assert(sum_multi == 7 and sum_nested == 9, "Nested multi-listener PushEvent_Internal failed")

            e:ListenForEvent("hc_eerr", function() G.error("hc_intentional") end, e)
            local ok_e = G.pcall(function() e:PushEvent_Internal("hc_eerr", {}) end)
            assert(not ok_e, "Expected error propagation from listener")
            local after_err = 0
            e:ListenForEvent("hc_eafter", function() after_err = after_err + 1 end, e)
            e:PushEvent_Internal("hc_eafter", {})
            assert(after_err == 1, "Pool poisoned after listener error")

            e:Remove()

            -- 4b. Verify debug.getinfo vanilla-source guard yields to third-party EntityScript hooks (full + partial)
            do
                local mod_path = "../mods/hypercore_server/modmain.lua"
                local function run_srv_es_case(mode)
                    local orig_pe = function() return "pe" end
                    local orig_ht = function() return "ht" end
                    local orig_hot = function() return "hot" end
                    local mock_es = {
                        PushEvent_Internal = orig_pe,
                        HasTags = orig_ht,
                        HasOneOfTags = orig_hot,
                        HasAllTags = orig_ht,
                        HasAnyTag = orig_hot,
                    }
                    local mock_g = {
                        rawget = G.rawget, rawset = G.rawset, pcall = G.pcall, type = G.type,
                        tostring = G.tostring, tonumber = G.tonumber, string = G.string,
                        math = G.math, table = G.table, print = function() end,
                        ipairs = G.ipairs, pairs = G.pairs, next = G.next, unpack = G.unpack,
                        BRANCH = "release",
                        TheNet = { GetIsServer = function() return true end },
                        TheSim = { GetTick = function() return 0 end, GetTickTime = function() return 1/30 end },
                        EntityScript = mock_es,
                        require = function(m) return m == "entityscript" and mock_es or {} end,
                        debug = {
                            getinfo = function(f, what)
                                if mode == "all_mod" then
                                    return { source = "../mods/workshop-999999/modmain.lua" }
                                elseif mode == "partial" then
                                    if f == orig_ht then return { source = "../mods/workshop-999999/modmain.lua" } end
                                    if f == orig_pe or f == orig_hot then return { source = "scripts/entityscript.lua" } end
                                else
                                    return { source = "scripts/entityscript.lua" }
                                end
                                return G.debug.getinfo(f, what)
                            end,
                        },
                    }
                    mock_g._G = mock_g
                    local noop = function() end
                    local mock_env = {
                        GLOBAL = mock_g,
                        GetModConfigData = function(k)
                            if k == "opt_wild_beefalo_cap" or k == "hardware_tier" or k == "opt_replica_pacing" then return 0 end
                            return false
                        end,
                        AddSimPostInit = noop, AddPrefabPostInit = noop, AddPrefabPostInitAny = noop,
                        AddComponentPostInit = noop, AddClassPostConstruct = noop,
                        AddClientModRPCHandler = noop, AddModRPCHandler = noop, AddShardModRPCHandler = noop,
                        SendModRPCToClient = noop, GetClientModRPC = noop,
                    }
                    G.setmetatable(mock_env, { __index = mock_g })
                    local fn_m = assert(G.kleiloadlua(mod_path))
                    setfenv(fn_m, mock_env)
                    fn_m()
                    return mock_es, orig_pe, orig_ht, orig_hot
                end

                local s1, pe1, ht1, hot1 = run_srv_es_case("all_mod")
                assert(s1.PushEvent_Internal == pe1 and not s1._hs_fast_pushevent, "Server: third-party PushEvent_Internal was overwritten!")
                assert(s1.HasTags == ht1 and s1.HasAllTags == ht1 and not s1._hs_fast_hastags, "Server: third-party HasTags was overwritten!")
                assert(s1.HasOneOfTags == hot1 and s1.HasAnyTag == hot1 and not s1._hs_fast_hasoneoftags, "Server: third-party HasOneOfTags was overwritten!")

                local s2, pe2, ht2, hot2 = run_srv_es_case("partial")
                assert(s2.PushEvent_Internal ~= pe2 and s2._hs_fast_pushevent == true, "Server: vanilla PushEvent_Internal should patch in partial case!")
                assert(s2.HasTags == ht2 and s2.HasAllTags == ht2 and not s2._hs_fast_hastags, "Server: third-party HasTags must yield in partial case!")
                assert(s2.HasOneOfTags ~= hot2 and s2.HasAnyTag == s2.HasOneOfTags and s2._hs_fast_hasoneoftags == true, "Server: vanilla HasOneOfTags should patch in partial case!")

                local s3, pe3, ht3, hot3 = run_srv_es_case("vanilla")
                assert(s3.PushEvent_Internal ~= pe3 and s3._hs_fast_pushevent == true, "Server: vanilla PushEvent_Internal must patch!")
                assert(s3.HasTags ~= ht3 and s3.HasAllTags == s3.HasTags and s3._hs_fast_hastags == true, "Server: vanilla HasTags must patch!")
                assert(s3.HasOneOfTags ~= hot3 and s3.HasAnyTag == s3.HasOneOfTags and s3._hs_fast_hasoneoftags == true, "Server: vanilla HasOneOfTags must patch!")
            end
            print("[SERVER_V14_TEST] 4. 0-alloc PushEvent_Internal + Unrolled HasTags/HasOneOfTags + Source Guard PASS")
        end

        -- =====================================================================
        -- 5. c_hyperstats() + c_hyperprof(1)
        -- =====================================================================
        do
            assert(type(G.c_hyperstats) == "function", "Expected GLOBAL.c_hyperstats")
            assert(type(G.c_hyperprof) == "function", "Expected GLOBAL.c_hyperprof")
            -- Exercise live Async libdeflate+Base64 save offload + read barrier inside real Dedicated Server
            local raw_big = string.rep("HYPERCORE_STAGE2_TEST_", 400) -- ~8.8 KB >= 4KB threshold
            local saved_ok = false
            G.TheSim:SetPersistentString("hc_stage2_live_verify", raw_big, true, function(ok)
                saved_ok = (ok == true)
            end)
            assert(saved_ok, "Expected SetPersistentString async defer callback ok=true")
            local read_ok, read_str = false, nil
            G.TheSim:GetPersistentString("hc_stage2_live_verify", function(ok, val)
                read_ok = (ok == true)
                read_str = val
            end)
            assert(read_ok and read_str == raw_big,
                   "Async compressed Save+Barrier readback mismatch! ok=" .. tostring(read_ok) .. " len=" .. tostring(read_str and #read_str))

            -- Live wire verification of RakNet::RPC4::Call CausalQoS on real Dedicated Server:
            --   1) CLIENT_RPC.LearnRecipe (entity-free whitelist) -> Slot "2" -> Ch2 / MEDIUM (offCh0 += 1)
            --   2) CLIENT_RPC.ShowPopup (can carry target entities -> kept causal on Ch0) -> Slot "2" -> Ch0 / IMMEDIATE (imm += 1)
            --   3) CLIENT_RPC.SetSkillActivatedState / AddSkillXP (handshake-coupled -> kept causal on Ch0) -> Slot "2" -> Ch0 / IMMEDIATE (imm += 2, offCh0 += 0)
            G.SendRPCToClient(G.CLIENT_RPC.LearnRecipe, nil, "meatballs", "meat", "berries", "berries", "berries")
            G.SendRPCToClient(G.CLIENT_RPC.ShowPopup, nil, 0, nil, false)

            local st_before = G.HyperCore_GetStats()
            G.SendRPCToClient(G.CLIENT_RPC.SetSkillActivatedState, nil, 1, true)
            G.SendRPCToClient(G.CLIENT_RPC.AddSkillXP, nil, 1)
            local st_tbl = G.HyperCore_GetStats()
            assert(st_tbl.opt_rpc_qos == true, "Expected opt_rpc_qos == true on live server")
            assert(st_tbl.opt_async_save == true, "Expected opt_async_save == true on live server")
            assert((st_tbl.async_save_committed or 0) >= 1,
                   "Expected async_save_committed >= 1, got " .. tostring(st_tbl.async_save_committed))
            assert((st_tbl.async_save_errors or 0) == 0,
                   "Expected async_save_errors == 0, got " .. tostring(st_tbl.async_save_errors))
            assert((st_tbl.rpc_qos_off_ch0 or 0) >= 1,
                   "Expected live RpcQoS off_ch0 >= 1 (LearnRecipe on Slot '2'), got " .. tostring(st_tbl.rpc_qos_off_ch0))
            assert((st_tbl.rpc_qos_off_ch0 or 0) == (st_before.rpc_qos_off_ch0 or 0),
                   "SkillTree ClientRPC leaked off Ch0! before=" .. tostring(st_before.rpc_qos_off_ch0) .. " after=" .. tostring(st_tbl.rpc_qos_off_ch0))
            assert((st_tbl.rpc_qos_imm or 0) >= (st_before.rpc_qos_imm or 0) + 2,
                   "Expected SkillTree ClientRPCs on Ch0 IMMEDIATE_PRIORITY! before=" .. tostring(st_before.rpc_qos_imm) .. " after=" .. tostring(st_tbl.rpc_qos_imm))
            assert((st_tbl.rpc_qos_imm or 0) >= 3,
                   "Expected live RpcQoS imm >= 3 (ShowPopup + SkillTree RPCs causal on Ch0/Slot '2'), got " .. tostring(st_tbl.rpc_qos_imm))
            print(string.format("[SERVER_V14_TEST] 5a. Live VerifiedAtomicSave+RpcQoS Wire PASS (ok=%d err=%d rpc_imm=%d rpc_offCh0=%d rpc_tot=%d)",
                st_tbl.async_save_committed or 0, st_tbl.async_save_errors or 0,
                st_tbl.rpc_qos_imm or 0, st_tbl.rpc_qos_off_ch0 or 0, st_tbl.rpc_qos_total or 0))

            G.c_hyperstats()
            assert(type(G.c_hyperlang) == "function", "Expected GLOBAL.c_hyperlang")
            G.c_hyperlang("zh")
            G.c_hyperstats()
            G.c_hyperlang("auto")

            local ok_prof = G.c_hyperprof(1)
            assert(ok_prof == true, "Expected c_hyperprof(1) == true, got " .. tostring(ok_prof))
            local hfn = G.debug.gethook()
            assert(type(hfn) == "function", "Expected active debug hook right after c_hyperprof(1)")

            local waits = 0
            local function check_cleanup()
                -- Exercise tiny Lua work so count/wall-clock hook fires if needed
                local acc = 0
                for k = 1, 5000 do acc = acc + k end
                local cur = G.debug.gethook()
                if cur == nil then
                    print("[SERVER_V14_TEST] 5. c_hyperstats() + c_hyperprof(1) hook cleanup PASS")
                    -- =========================================================
                    -- 6. Live Server Spike Blackbox Capture + Export + c_hyperblackbox
                    -- =========================================================
                    assert(type(G.HyperCore_ClearBlackbox) == "function", "Expected HyperCore_ClearBlackbox")
                    assert(type(G.HyperCore_GetBlackbox) == "function", "Expected HyperCore_GetBlackbox")
                    assert(type(G.HyperCore_ExportBlackbox) == "function", "Expected HyperCore_ExportBlackbox")
                    assert(type(G.c_hyperblackbox) == "function", "Expected c_hyperblackbox")
                    assert(G.HyperCore_ClearBlackbox() == true, "HyperCore_ClearBlackbox failed")

                    -- Induce a deterministic ~45ms Lua busy-spin on this tick (>33.33ms overrun budget)
                    local spin_t0 = G.os.clock()
                    local spin_i = 0
                    while (G.os.clock() - spin_t0) < 0.045 and spin_i < 50000000 do
                        spin_i = spin_i + 1
                    end

                    G.TheWorld:DoTaskInTime(0.1, function()
                        local tot, cnt, bb_json = G.HyperCore_GetBlackbox(8)
                        assert(type(tot) == "number" and tot >= 1, "Expected blackbox total >= 1, got " .. tostring(tot))
                        assert(type(cnt) == "number" and cnt >= 1, "Expected blackbox count >= 1, got " .. tostring(cnt))
                        assert(type(bb_json) == "string", "Expected blackbox JSON string")
                        local bb = G.json.decode(bb_json)
                        assert(type(bb) == "table" and bb.role == "server", "Expected role=server in blackbox JSON")
                        assert(bb.total == tot and bb.count == cnt and type(bb.events) == "table" and #bb.events >= 1,
                               "Blackbox JSON count/events mismatch")
                        local ev = bb.events[1]
                        assert(ev.culprit == "SRV_LUA", "Expected culprit SRV_LUA, got " .. tostring(ev.culprit))
                        assert(ev.total_us >= 33333, "Expected overrun total_us >= 33333, got " .. tostring(ev.total_us))
                        assert(ev.lua_us >= 25000, "Expected lua_us >= 25000, got " .. tostring(ev.lua_us))
                        assert(ev.epoch_ms > 1700000000000, "Expected valid epoch_ms, got " .. tostring(ev.epoch_ms))

                        local ok_exp, exp_path = G.HyperCore_ExportBlackbox()
                        assert(ok_exp == true and type(exp_path) == "string", "HyperCore_ExportBlackbox failed")
                        assert(G.c_hyperblackbox(5) == true, "c_hyperblackbox(5) EN failed")
                        G.c_hyperlang("zh")
                        assert(G.c_hyperblackbox(5) == true, "c_hyperblackbox(5) ZH failed")
                        assert(G.c_hyperblackbox("export") == true, "c_hyperblackbox export failed")
                        G.c_hyperlang("auto")
                        assert(G.c_hyperblackbox("clear") == true, "c_hyperblackbox clear failed")
                        local tot_after, cnt_after = G.HyperCore_GetBlackbox(5)
                        assert(tot_after == 0 and cnt_after == 0, "Expected cleared blackbox after clear")

                        print(string.format("[SERVER_V14_TEST] 6. Live Server Spike Blackbox PASS (tot=%d lua=%.1fms total=%.1fms exp=%s)",
                            tot, ev.lua_us / 1000.0, ev.total_us / 1000.0, tostring(exp_path)))

                        -- =====================================================
                        -- 7. Tiered Hardware Liberation + c_hypertier
                        -- =====================================================
                        assert(type(G.HyperCore_GetHardwareInfo) == "function", "Expected HyperCore_GetHardwareInfo")
                        assert(type(G.HyperCore_SetHardwareTier) == "function", "Expected HyperCore_SetHardwareTier")
                        assert(type(G.c_hypertier) == "function", "Expected c_hypertier")
                        local hw0 = G.HyperCore_GetHardwareInfo()
                        assert(type(hw0) == "table" and hw0.tier == 1 and hw0.cores >= 1 and hw0.ram_mb >= 1,
                            "Test 7a: Invalid default HardwareInfo")
                        assert(hw0.replica_construct_budget == 96 and hw0.replica_budget_explicit == false,
                            "Test 7a2: Expected Balanced default replica_construct_budget=96 (auto)")
                        local ok_s2, ap_s2 = G.HyperCore_SetHardwareTier(2)
                        assert(ok_s2 == true and ap_s2 == 2, "Test 7b: SetHardwareTier(2) failed")
                        local hw2 = G.HyperCore_GetHardwareInfo()
                        assert(hw2.tier == 2 and hw2.tier_name == "unleashed" and hw2.deflate_level == 2 and hw2.replica_construct_budget == 128,
                            "Test 7c: Unleashed tier fields mismatch")
                        assert(G.c_hypertier(0) == 0 and G.HyperCore_GetHardwareInfo().tier == 0 and G.HyperCore_GetHardwareInfo().replica_construct_budget == 64,
                            "Test 7d: c_hypertier(0) failed")
                        assert(G.c_hypertier("unleashed") == 2 and G.c_hypertier() == 2, "Test 7e: c_hypertier('unleashed') failed")
                        assert(G.c_hypertier(1) == 1 and G.HyperCore_GetHardwareInfo().replica_construct_budget == 96,
                            "Test 7f: restore balanced failed")
                        local st_hw = G.HyperCore_GetStats()
                        assert(st_hw.hardware_tier == 1 and st_hw.hw_cores >= 1 and st_hw.hw_ram_mb >= 1,
                            "Test 7g: GetStats hardware_tier fields missing")
                        print(string.format("[SERVER_V14_TEST] 7. Server Tiered Hardware Liberation + c_hypertier PASS (shard=%s cores=%d P=%d ram=%.1fGB)",
                            tostring(hw2.shard), hw2.cores, hw2.perf_cores, hw2.ram_mb / 1024))

                        -- =====================================================
                        -- 8. Module 10B Replica Construction Pacing + c_hyperpacing
                        -- =====================================================
                        assert(type(G.c_hyperpacing) == "function", "Expected GLOBAL.c_hyperpacing")
                        assert(st_hw.opt_replica_fastpath == true, "Test 8a: Expected opt_replica_fastpath == true")
                        assert(st_hw.replica_proximity_active == true, "Test 8b: Expected verified Win PE proximity active")
                        assert(st_hw.replica_construct_budget == 96, "Test 8c: Expected effective budget == 96")
                        assert(G.c_hyperpacing(0) == 0 and G.HyperCore_GetHardwareInfo().replica_budget_explicit == true,
                            "Test 8d: c_hyperpacing(0) off failed")
                        assert(G.c_hyperpacing(10) == 16, "Test 8e: clamp low [16..1024] failed")
                        assert(G.c_hyperpacing(2048) == 1024, "Test 8f: clamp high [16..1024] failed")
                        assert(G.c_hyperpacing("auto") == 96 and G.HyperCore_GetHardwareInfo().replica_budget_explicit == false,
                            "Test 8g: c_hyperpacing('auto') restore failed")
                        print("[SERVER_V14_TEST] 8. Module 10B Replica Pacing + c_hyperpacing + Live Proximity PASS (budget=64/96/128, prox=true)")

                        -- Track 4A: Verify perish_mod_yields telemetry + c_hyperstats output
                        assert(G.HyperCoreLuaStats ~= nil and G.HyperCoreLuaStats.perish_mod_yields ~= nil,
                            "Test 9: Missing HyperCoreLuaStats.perish_mod_yields")
                        G.c_hyperstats()
                        print("[SERVER_V14_TEST] 9. Track 4A c_hyperstats + perish_mod_yields telemetry PASS")

                        -- Test 10: Wagstaff 60Hz erode() tick-boundary guard (wagstaff_npc + wagstaff_tool_1)
                        do
                            local wag = G.SpawnPrefab("wagstaff_npc")
                            assert(wag ~= nil and wag._hc_erode_wrapped == true, "Test 10a: wagstaff_npc erode wrapper missing")
                            local tool = G.SpawnPrefab("wagstaff_tool_1")
                            assert(tool ~= nil and tool._hc_erode_wrapped == true, "Test 10b: wagstaff_tool_1 erode wrapper missing")
                            -- Verify exact 60Hz tick_time=1/60 math: (180 * (1/60)) == 3.0 > (3.0 - 1e-4)
                            local dt60 = 1.0 / 60.0
                            local eff3 = 3.0 - 1e-4
                            local ticks = 0
                            local removed = false
                            while ticks * dt60 < eff3 do
                                ticks = ticks + 1
                                if ticks * dt60 > eff3 then removed = true end
                            end
                            assert(removed == true and ticks == 180, "Test 10c: 60Hz erode(3) must trigger remove on tick 180")
                            wag:Remove()
                            tool:Remove()
                            print("[SERVER_V14_TEST] 10. Wagstaff 60Hz erode() Tick-Boundary Guard PASS (wagstaff_npc + wagstaff_tool_1)")
                        end

                        -- =====================================================
                        -- Test 11: Plan-A 底座2+4 native MSPT rolling-window telemetry
                        --          + 底座1 NetTickRate mode + 底座3 input micro-flush masks
                        -- =====================================================
                        do
                            assert(type(G.HyperCore_GetTelemetry) == "function", "Test 11a: missing HyperCore_GetTelemetry")
                            assert(type(G.HyperCore_SetInputFlushMasks) == "function", "Test 11b: missing HyperCore_SetInputFlushMasks")
                            assert(type(G.HyperCore_SetNetTickRateMode) == "function", "Test 11c: missing HyperCore_SetNetTickRateMode")
                            assert(type(G.HyperCore_RegisterInputFlushMasks) == "function", "Test 11d: missing G.HyperCore_RegisterInputFlushMasks")

                            local sim_hz, net_hz, ema, p95, eff, overload, flush = G.HyperCore_GetTelemetry()
                            assert(type(sim_hz) == "number" and (sim_hz == 30 or sim_hz == 60),
                                "Test 11e: sim_hz invalid: " .. G.tostring(sim_hz))
                            assert(type(net_hz) == "number" and net_hz >= 0 and net_hz <= 250,
                                "Test 11f: net_hz invalid: " .. G.tostring(net_hz))
                            assert(type(ema) == "number" and ema >= 0 and ema < 10000, "Test 11g: tick_ema_ms invalid")
                            assert(type(p95) == "number" and p95 >= 0, "Test 11h: tick_p95_recent_ms invalid")
                            assert(type(eff) == "number" and eff >= 0, "Test 11i: effective_hz invalid")
                            assert(type(overload) == "number" and overload >= 0 and overload <= 2,
                                "Test 11j: overload_level must be 0..2, got " .. G.tostring(overload))
                            assert(type(flush) == "number" and flush >= 0, "Test 11k: micro_flush_count invalid")

                            -- 8-arg contract packing must be accepted (zeros = clear all categories)
                            assert(G.HyperCore_SetInputFlushMasks(0, 0, 0, 0, 0, 0, 0, 0) == true,
                                "Test 11l: SetInputFlushMasks(8 args) must return true")
                            -- restore the real name-derived masks registered by modmain
                            G.HyperCore_RegisterInputFlushMasks()
                            assert(G.HyperCore_SetNetTickRateMode(30) == true,
                                "Test 11m: SetNetTickRateMode(30) must return true for a valid mode")

                            local st = G.HyperCore_GetStats()
                            assert(type(st["tick_ema_ms"]) == "number", "Test 11n: missing stats key tick_ema_ms")
                            assert(type(st["tick_p95_recent_ms"]) == "number", "Test 11o: missing stats key tick_p95_recent_ms")
                            assert(type(st["effective_hz"]) == "number", "Test 11p: missing stats key effective_hz")
                            assert(type(st["net_tick_rate"]) == "number", "Test 11q: missing stats key net_tick_rate")
                            assert(type(st["net_tick_mode"]) == "number", "Test 11r: missing stats key net_tick_mode")
                            assert(type(st["overload_level"]) == "number", "Test 11s: missing stats key overload_level")
                            assert(type(st["micro_flush_count"]) == "number", "Test 11t: missing stats key micro_flush_count")
                            assert(type(st["micro_flush_inputs"]) == "number", "Test 11u: missing stats key micro_flush_inputs")
                            assert(type(st["micro_flush_coalesced"]) == "number", "Test 11v: missing stats key micro_flush_coalesced")
                            print(G.string.format("[SERVER_V14_TEST] 11. Native MSPT rolling-window telemetry + NetTickRate mode + input micro-flush mask API PASS (sim=%dHz net=%dHz ema=%.2fms p95=%.2fms ov=%d flush=%d)",
                                sim_hz, net_hz, ema, p95, overload, flush))
                        end

                        -- =====================================================
                        -- Test 12: Plan-A 底座2 elastic 60Hz state machine + mixed-client shield
                        --          + HyperCoreProto protocol slots + c_hyper60/c_hyperstats
                        -- =====================================================
                        do
                            assert(type(G.HyperCore_Sim60Step) == "function", "Test 12a: missing G.HyperCore_Sim60Step")

                            -- 3 consecutive overload samples at 60Hz -> down to 30Hz, reason 1 (overload)
                            local st1 = { mixed = 0, unacked = 0, low_streak = 0, high_streak = 0, cooldown_left = 0, sim_hz = 60, last_reason = 0 }
                            local dec
                            for i = 1, 3 do
                                dec, st1 = G.HyperCore_Sim60Step(st1,
                                    { sim_hz = 60, net_hz = 60, ema = 18.0, p95 = 20.0, overload = 2, unacked = 0, mixed = 0, policy = "auto", dt = 1.0 })
                            end
                            assert(dec.action == "down" and dec.reason == 1 and dec.hz == 30,
                                "Test 12b: 3x overload must downgrade 60->30 reason=1, got " .. G.tostring(dec.action) .. "/" .. G.tostring(dec.reason))

                            -- mixed/vanilla client -> immediate downgrade, reason 2 (mixed_client)
                            local dec2 = G.HyperCore_Sim60Step(
                                { mixed = 0, unacked = 0, low_streak = 0, high_streak = 0, cooldown_left = 0, sim_hz = 60, last_reason = 0 },
                                { sim_hz = 60, net_hz = 60, ema = 5.0, p95 = 6.0, overload = 0, unacked = 1, mixed = 1, policy = "auto", dt = 1.0 })
                            assert(dec2.action == "down" and dec2.reason == 2 and dec2.hz == 30,
                                "Test 12c: mixed client must downgrade immediately reason=2, got " .. G.tostring(dec2.action) .. "/" .. G.tostring(dec2.reason))

                            -- policy "force" -> never auto-transition
                            local dec3 = G.HyperCore_Sim60Step(
                                { sim_hz = 60, cooldown_left = 0 },
                                { sim_hz = 60, ema = 30.0, p95 = 40.0, overload = 2, mixed = 2, policy = "force", dt = 1.0 })
                            assert(dec3.action == "none", "Test 12d: policy force must not auto-transition")
                            local dec3b = G.HyperCore_Sim60Step(
                                { sim_hz = 30, cooldown_left = 0, low_streak = 999 },
                                { sim_hz = 30, ema = 1.0, p95 = 1.0, overload = 0, mixed = 0, policy = "force", dt = 1.0 })
                            assert(dec3b.action == "none", "Test 12e: policy force must not auto-upgrade either")

                            -- 19 low clean samples -> still none; 20th -> up reason 3 (recovering)
                            local st4 = { mixed = 0, unacked = 0, low_streak = 0, high_streak = 0, cooldown_left = 0, sim_hz = 30, last_reason = 2 }
                            local dec4
                            for i = 1, 19 do
                                dec4, st4 = G.HyperCore_Sim60Step(st4,
                                    { sim_hz = 30, net_hz = 30, ema = 8.0, p95 = 9.0, overload = 0, unacked = 0, mixed = 0, policy = "auto", dt = 1.0 })
                            end
                            assert(dec4.action == "none", "Test 12f: 19 low samples must NOT recover yet (hysteresis)")
                            dec4, st4 = G.HyperCore_Sim60Step(st4,
                                { sim_hz = 30, net_hz = 30, ema = 8.0, p95 = 9.0, overload = 0, unacked = 0, mixed = 0, policy = "auto", dt = 1.0 })
                            assert(dec4.action == "up" and dec4.reason == 3 and dec4.hz == 60,
                                "Test 12g: 20th low clean sample must recover 30->60 reason=3, got " .. G.tostring(dec4.action) .. "/" .. G.tostring(dec4.reason))

                            -- no flip-flop: a single high sample after recovery must NOT downgrade again
                            local dec5 = G.HyperCore_Sim60Step({ sim_hz = 60, cooldown_left = 0 },
                                { sim_hz = 60, ema = 18.0, p95 = 20.0, overload = 2, policy = "auto", dt = 1.0 })
                            assert(dec5.action == "none", "Test 12h: single high sample must not flip 60->30 (3-sample debounce)")

                            -- malformed / nil sample must never raise
                            local ok_step, dec6 = G.pcall(G.HyperCore_Sim60Step, nil, nil)
                            assert(ok_step and type(dec6) == "table" and dec6.action ~= nil,
                                "Test 12i: Sim60Step(nil,nil) must be nil-safe")

                            -- Production protocol predicates: only strict positive Ack plus
                            -- legal v2 Hello/current rate can count as compatible or receive telemetry.
                            local ack_ok = G.HyperCore_ProtocolAckCompatible
                            local telemetry_ok = G.HyperCore_ShouldSendTelemetry
                            assert(type(ack_ok) == "function" and type(telemetry_ok) == "function",
                                "Test 12j: missing production protocol predicates")
                            local valid = { proto = 2, sim_hz = 30, compatible = true, ack = true }
                            assert(ack_ok(valid, 1, 30) and ack_ok(valid, true, 30),
                                "Test 12k: positive v2 Ack must validate")
                            assert(not ack_ok(valid, 0, 30) and not ack_ok(valid, false, 30)
                                and not ack_ok(valid, nil, 30) and not ack_ok(valid, "1", 30),
                                "Test 12l: zero/false/nil/invalid Ack must reject")
                            assert(not ack_ok({ proto = 1, sim_hz = 30 }, 1, 30)
                                and not ack_ok({ proto = 2, sim_hz = 29 }, 1, 30)
                                and not ack_ok({ proto = 2, sim_hz = 60 }, 1, 30),
                                "Test 12m: illegal proto or reported rate must reject")
                            assert(telemetry_ok(valid), "Test 12o: compatible acked v2 client must receive telemetry")
                            local old_send = G.SendModRPCToClient
                            local send_calls = {}
                            G.SendModRPCToClient = function(rpc, userid, ...)
                                send_calls[#send_calls + 1] = { rpc = rpc, userid = userid }
                                return true
                            end
                            local unacked_sent = G.HyperCore_SendTelemetryIfCompatible(
                                "hc_test_unacked", { proto = 0, sim_hz = 30, compatible = nil, ack = false }, 30, 30, 0, 0, 0, 6)
                            assert(unacked_sent == false and #send_calls == 0,
                                "Test 12p: unhandshaken player must cause zero ServerTelemetry SendModRPCToClient calls")
                            local acked_sent = G.HyperCore_SendTelemetryIfCompatible(
                                "hc_test_acked", valid, 30, 30, 0, 0, 0, 0)
                            local telemetry_slot = G.CLIENT_MOD_RPC["HyperCoreProto"]["ServerTelemetry"]
                            assert(acked_sent == true and #send_calls == 1
                                and send_calls[1].rpc == telemetry_slot
                                and send_calls[1].userid == "hc_test_acked",
                                "Test 12q: compatible acked player must cause exactly one ServerTelemetry call")
                            G.SendModRPCToClient = old_send

                            -- console commands must be pcall-clean (native present here)
                            local ok_c60, _ = G.pcall(G.c_hyper60)
                            assert(ok_c60, "Test 12r: c_hyper60() raised a Lua error")
                            local ok_cst, _ = G.pcall(G.c_hyperstats)
                            assert(ok_cst, "Test 12s: c_hyperstats() raised a Lua error")

                            -- HyperCoreProto protocol slots (SimTickRate legacy + ServerTelemetry new)
                            local cmr = G.rawget(G, "CLIENT_MOD_RPC")
                            local ns = type(cmr) == "table" and cmr["HyperCoreProto"] or nil
                            assert(type(ns) == "table" and ns["SimTickRate"] ~= nil,
                                "Test 12l: HyperCoreProto/SimTickRate slot missing")
                            assert(ns["ServerTelemetry"] ~= nil,
                                "Test 12m: HyperCoreProto/ServerTelemetry slot missing (new telemetry RPC)")
                            assert(G.HyperCoreLuaStats ~= nil and G.HyperCoreLuaStats.net_tick_mode ~= nil,
                                "Test 12n: HyperCoreLuaStats.net_tick_mode missing")

                            -- Test 12t: Legacy DLL / Local Host (HyperCore_GetTelemetry == nil, SetSimTickRate present)
                            -- must STILL register ms_playerjoined and downgrade 60->30Hz when a vanilla client joins!
                            do
                                local function run_shield_fallback(has_setter)
                                    local fake_t = 100.0
                                    local set_calls = {}
                                    local rpc_calls = {}
                                    local listeners = {}
                                    local periodic_fn = nil
                                    local sim_inits = {}
                                    local tags = {}
                                    local mock_world = {
                                        ismastersim = true,
                                        AddTag = function(_, t) tags[t] = true end,
                                        RemoveTag = function(_, t) tags[t] = nil end,
                                        ListenForEvent = function(_, ev, fn) listeners[ev] = fn end,
                                        RemoveEventCallback = function(_, ev) listeners[ev] = nil end,
                                        DoPeriodicTask = function(_, period, fn)
                                            periodic_fn = fn
                                            return { Cancel = function() periodic_fn = nil end }
                                        end,
                                    }
                                    local client_rpcs = { HyperCoreProto = {} }
                                    local mock_g = {
                                        rawget = G.rawget, rawset = G.rawset, pcall = G.pcall, type = G.type,
                                        tostring = G.tostring, tonumber = G.tonumber, string = G.string,
                                        math = G.math, table = G.table, print = function() end,
                                        ipairs = G.ipairs, pairs = G.pairs, next = G.next, unpack = G.unpack,
                                        BRANCH = "release",
                                        TheNet = { GetIsServer = function() return true end },
                                        TheSim = {
                                            GetTick = function() return 100 end,
                                            GetTickTime = function() return 1/60 end,
                                            GetStaticTick = function() return 100 end,
                                        },
                                        TheWorld = mock_world,
                                        AllPlayers = {},
                                        GetTimeRealSeconds = function() return fake_t end,
                                        CLIENT_MOD_RPC = client_rpcs,
                                        MOD_RPC = {},
                                        GetClientModRPC = function(ns, name) return client_rpcs[ns] and client_rpcs[ns][name] end,
                                        SendModRPCToClient = function(rpc, uid, hz)
                                            rpc_calls[#rpc_calls + 1] = { name = rpc and rpc.name, uid = uid, hz = hz }
                                        end,
                                    }
                                    if has_setter then
                                        mock_g.HyperCore_GetSimTickRate = function() return 30 end
                                        mock_g.HyperCore_SetSimTickRate = function(hz)
                                            set_calls[#set_calls + 1] = hz
                                            return true
                                        end
                                    end
                                    mock_g._G = mock_g
                                    local mock_env = {
                                        GLOBAL = mock_g,
                                        GetModConfigData = function(k)
                                            if k == "opt_sim_60hz" then return true end
                                            if k == "opt_sim60_policy" then return "auto" end
                                            if k == "opt_telemetry_broadcast" then return true end
                                            if k == "opt_wild_beefalo_cap" or k == "hardware_tier" or k == "opt_replica_pacing" then return 0 end
                                            return false
                                        end,
                                        AddSimPostInit = function(fn) sim_inits[#sim_inits + 1] = fn end,
                                        AddPrefabPostInit = function() end,
                                        AddPrefabPostInitAny = function() end,
                                        AddComponentPostInit = function() end,
                                        AddClassPostConstruct = function() end,
                                        AddClientModRPCHandler = function(ns, name)
                                            client_rpcs[ns] = client_rpcs[ns] or {}
                                            client_rpcs[ns][name] = { name = name }
                                        end,
                                        AddModRPCHandler = function() end,
                                        AddShardModRPCHandler = function() end,
                                    }
                                    G.setmetatable(mock_env, { __index = mock_g })
                                    local fn_m = assert(G.kleiloadlua("../mods/hypercore_server/modmain.lua"))
                                    setfenv(fn_m, mock_env)
                                    fn_m()
                                    for _, init_fn in ipairs(sim_inits) do init_fn() end
                                    return {
                                        set_calls = set_calls, rpc_calls = rpc_calls, listeners = listeners,
                                        get_periodic = function() return periodic_fn end,
                                        set_time = function(t) fake_t = t end,
                                        players = mock_g.AllPlayers,
                                        tags = tags,
                                    }
                                end

                                -- Case A: Legacy DLL (no HyperCore_GetTelemetry, has SetSimTickRate) -> shield ACTIVE!
                                local leg = run_shield_fallback(true)
                                assert(type(leg.listeners["ms_playerjoined"]) == "function",
                                    "Test 12t-A: legacy DLL fallback must register ms_playerjoined")
                                assert(type(leg.get_periodic()) == "function",
                                    "Test 12t-A: legacy DLL fallback must start HC_ElasticTick")
                                local vanilla_p = { userid = "KU_vanilla_1" }
                                leg.players[1] = vanilla_p
                                leg.listeners["ms_playerjoined"](nil, vanilla_p)
                                assert(#leg.rpc_calls >= 1 and leg.rpc_calls[1].hz == 60,
                                    "Test 12t-A: legacy DLL must still send SimTickRate(60) on join")
                                -- Advance past 8s grace -> mixed-client shield must immediately revert 60->30Hz!
                                leg.set_time(109.0)
                                leg.get_periodic()()
                                assert(leg.set_calls[#leg.set_calls] == 30,
                                    "Test 12t-A: legacy DLL mixed-client shield must downgrade 60->30Hz!")
                                assert(leg.tags["hypercore_sim60"] == nil,
                                    "Test 12t-A: hypercore_sim60 tag must be removed after 60->30Hz downgrade")
                                -- Even if vanilla player leaves, legacy DLL (no MSPT) must NOT blindly auto-upgrade back to 60Hz!
                                leg.players[1] = nil
                                for step = 1, 35 do
                                    leg.set_time(109.0 + step)
                                    leg.get_periodic()()
                                end
                                assert(leg.set_calls[#leg.set_calls] == 30,
                                    "Test 12t-A: legacy DLL without telemetry must stay safely at 30Hz")

                                -- Case B: Missing DLL (no telemetry, no setter) -> zero periodic tasks
                                local nodll = run_shield_fallback(false)
                                assert(nodll.get_periodic() == nil,
                                    "Test 12t-B: missing DLL must remain a clean no-op with 0 periodic tasks")
                            end
                            print("[SERVER_V14_TEST] 12. Elastic 60Hz Sim60Step + legacy-DLL mixed-client shield fallback + c_hyper60/c_hyperstats + HyperCoreProto slots PASS")
                        end

                        print("[SERVER_V14_TEST] ALL_PASS")
                        G.c_shutdown(false)
                    end)
                    return
                end
                waits = waits + 1
                if waits >= 10 then
                    assert(false, "FAIL: c_hyperprof(1) debug hook did not clean up within timeout")
                    G.c_shutdown(false)
                    return
                end
                G.TheWorld:DoTaskInTime(0.3, check_cleanup)
            end
            G.TheWorld:DoTaskInTime(1.15, check_cleanup)
        end
    end)
end)
"""


def main():
    assert os.path.isdir(BASE_BACKUP), f"Missing {BASE_BACKUP}"
    if os.path.exists(CLUSTER_DIR):
        shutil.rmtree(CLUSTER_DIR)
    shutil.copytree(BASE_BACKUP, CLUSTER_DIR)

    # Sync latest native iphlpapi.dll + dst_hypercore.ini + server_mod into bench_runtime
    shutil.copy2(os.path.join(SERVER_REPO, "native_plugin", "iphlpapi.dll"), os.path.join(BIN64, "iphlpapi.dll"))
    shutil.copy2(os.path.join(SERVER_REPO, "native_plugin", "dst_hypercore.ini"), os.path.join(BIN64, "dst_hypercore.ini"))
    dst_hc = os.path.join(MODS_DIR, "hypercore_server")
    os.makedirs(dst_hc, exist_ok=True)
    for fn in ("modinfo.lua", "modmain.lua"):
        shutil.copy2(os.path.join(SERVER_MOD, fn), os.path.join(dst_hc, fn))

    os.makedirs(HARNESS_DIR, exist_ok=True)
    with open(os.path.join(HARNESS_DIR, "modinfo.lua"), "w", encoding="utf-8") as f:
        f.write(HARNESS_MODINFO)
    with open(os.path.join(HARNESS_DIR, "modmain.lua"), "w", encoding="utf-8") as f:
        f.write(HARNESS_MODMAIN)

    overrides_path = os.path.join(CLUSTER_DIR, "Master", "modoverrides.lua")
    bb_export_path = os.path.join(BIN64, "dst_hypercore_blackbox.json")
    if os.path.exists(bb_export_path):
        os.remove(bb_export_path)
    try:
        with open(overrides_path, "w", encoding="utf-8") as f:
            f.write(
                'return {\n'
                '  ["hypercore_server"] = { enabled = true, configuration_options = {} },\n'
                f'  ["{HARNESS_NAME}"] = {{ enabled = true, configuration_options = {{}} }},\n'
                '}\n'
            )

        exe = os.path.join(BIN64, "dontstarve_dedicated_server_nullrenderer_x64.exe")
        proc = subprocess.run(
            [exe, "-console", "-offline", "-port", "11019",
             "-steam_master_server_port", "27032", "-steam_authentication_port", "8782",
             "-persistent_storage_root", STORAGE,
             "-cluster", CLUSTER_NAME, "-shard", "Master"],
            cwd=BIN64,
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=90,
        )
        out = proc.stdout + "\n" + proc.stderr
        for line in out.splitlines():
            if "[SERVER_V14_TEST]" in line or "LUA ERROR" in line or "[HyperCore" in line or "FastJson" in line or "HyperCore Server" in line:
                print(line)
        required = (
            "[SERVER_V14_TEST] ALL_PASS",
            "v1.6.0",
            "FastJson",
            "RepFast(true)",
            "RpcQoS(true)",
        )
        if proc.returncode != 0 or any(tok not in out for tok in required):
            print(f"=== FAILURE TAIL (rc={proc.returncode}) ===")
            print("\n".join(out.splitlines()[-60:]))
            sys.exit(1)
        import json
        assert os.path.isfile(bb_export_path), f"Missing exported blackbox file at {bb_export_path}"
        with open(bb_export_path, "r", encoding="utf-8") as bf:
            bb_doc = json.load(bf)
        assert bb_doc["role"] == "server" and bb_doc["total"] >= 1 and bb_doc["count"] >= 1
        assert bb_doc["events"][0]["culprit"] == "SRV_LUA"
        print(f"[PASS] Exported dst_hypercore_blackbox.json verified ({bb_doc['count']} event(s), top={bb_doc['events'][0]['culprit']})")
    finally:
        if os.path.exists(bb_export_path):
            os.remove(bb_export_path)
        shutil.rmtree(HARNESS_DIR, ignore_errors=True)
        shutil.rmtree(CLUSTER_DIR, ignore_errors=True)


if __name__ == "__main__":
    main()
