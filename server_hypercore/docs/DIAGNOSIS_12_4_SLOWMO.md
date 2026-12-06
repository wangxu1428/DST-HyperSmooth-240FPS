# 12.4 慢动作 / 严重输入延迟 —— 深度根因报告（WS1 / diag-12-4）

> 场景：DST HyperCore Server Plan-A 升级试验。症状＝“上周联机丝滑，近期变成慢动作（人物/世界像 0.5x 播放）+ 严重输入延迟”，且**外来玩家（远程客户端）**尤其明显。
> 本文所有结论均带 `file:line` 锚点，标注 **VERIFIED（已核对源码行）/ SUSPECTED（推断，需运行期验证）/ RULED-OUT（已排除）**。绝不编造 AOB/偏移/测试结果。
> 参考基线：本试验工作区 `native_plugin/iphlpapi.cpp`、`server_mod/modmain.lua`、`server_mod/modinfo.lua` 为 **v1.6.0“改造前”** 版本；客户端仓 `dst_fps_unlocker` 为 **只读参考**。

---

## 0. 结论先行（TL;DR）

1. **慢动作的物理主因是“服务端 60Hz / 客户端 30Hz”的双端逻辑刻不一致**：服务端 `GetTickTime()=1/60`，而未升级或关掉 `AUTO_60HZ_SIM` 的客户端仍按 `1/30` 解释移动与 `dt`，二者差 2×，观感即“世界慢放”。证据链见 **RC-3 / RC-4**。
2. **慢动作的恶化主因是“60Hz 一次性开启 + 零自动降级”**：`opt_sim_60hz` 只在开局 `SetSimTickRate(60)` 一次，之后**没有任何基于 MSPT/overload 的自动回落**；大型基地单刻 >16.67ms 时逻辑刻直接掉帧，全场进入不可恢复的慢动作。证据链见 **RC-2**。
3. **输入延迟有两层**：(a) 默认 30Hz 服**从不**把 NetworkTickRate 由 15 升到 30，远程快照仍是 66.7ms 一发（**RC-1**）；(b) 输入 RPC **没有** urgent micro-flush / RakNet 即时唤醒，移动输入只能等下一次周期 NetTick 才发（**RC-5**）。
4. **以上四种症状目前对运维完全不可见**：既无 `ServerTelemetry` 广播、也无 `HyperCore_GetTelemetry()`，`c_hyperstats` 只能本地打印（**RC-6**）。
5. 症状时间线（“上周丝滑→近期慢”）＝某次配置/成员结构变化恰好同时激活了 **RC-2 + RC-3 + RC-4**（开启 60Hz、或新加入 vanilla/关 `AUTO_60HZ_SIM` 客户端、或基地增长使 MSPT 超预算）。见 §2 时间线模型。

---

## 1. 症状复现模型（failure model）

定义双端时钟：
- 服务端逻辑刻 `sim_hz ∈ {30,60}`，`TheSim:GetTickTime() = 1/sim_hz`。
- 客户端逻辑刻 `g_clientSimTickRate ∈ {30,60}`，由客户端 `dinput8.dll` 的 `SetClientSimTickRate`（`dst_fps_unlocker/native_plugin/dinput8.cpp:5370`）改写引擎常量。

DST 的运动/插值/物理 `dt` 取自各自进程的 `GetTickTime()`。因此：

| 组合 | 服务端 | 客户端 | 结果 |
|---|---|---|---|
| 一致 30/30 | 1/30 | 1/30 | 正常（原版） |
| 一致 60/60 | 1/60 | 1/60 | 正常（双端 60Hz） |
| **60 / 30（混合）** | 1/60 | 1/30 | **服务端每刻推进 1/60 秒，客户端按 1/30 秒解释/推进 → 移动与动画“慢 2×”**；输入 RTT 未变 → 相对变慢的世界表现为“严重输入滞后” |
| 30 / 60 | 1/30 | 1/60 | 客户端偏快（本报告非目标，但也属错误组合） |

**关键点**：DST 的“慢动作”不是网络丢包，而是**逻辑刻步长不一致**导致的“时间缩放”。只要 60Hz 服上挂着 30Hz 客户端，慢动作必然发生，且服务端不会自动纠正（无 shield、无降级）。

---

## 2. 时间线模型（“上周丝滑，近期慢”）

**VERIFIED 事实**（服务端 v1.6.0 行为）：
- 60Hz 只在开局激活一次：`server_mod/modmain.lua:130-134`（`if OPT_SIM_60HZ ... _hcSetSimTick(60)`），或 INI `sim_tick_rate=60` 触发 `iphlpapi.cpp:4398-4400`。
- 激活后无任何降级路径：`modmain.lua` 全文无 MSPT/overload 周期检查、无 `SetSimTickRate(30)` 回落（grep `Telemetry|MSPT|overrun|downgrade|DoPeriodicTask` 仅命中环境积分/惰性腐烂等无关任务，见 `modmain.lua:758-759`）。
- 60Hz 时仅广播一次 `SimTickRate`：`modmain.lua:158-162`（`ms_playerjoined` 回调里 `SendModRPCToClient(..., 60)`）。

**推理（SUSPECTED）——近期变慢的三个触发器（任一即可能从“上周丝滑”翻转为“近期慢”）**：
1. 管理员打开了 `opt_sim_60hz`（或 INI 改 `sim_tick_rate=60`）——直接进入 RC-2/RC-3 风险区。
2. 新加入 1 名 **vanilla（无 Mod）** 或 **关掉 `AUTO_60HZ_SIM`** 的玩家——混合客户端，该玩家个人慢动作，且因服务端无 shield，`ServerTelemetry` 也不会提示（RC-6），运维看不出根因。
3. 基地/人数增长使单刻 `totalUs > 16667µs`——60Hz 掉帧，全场慢动作（RC-2）。

> 结论：症状既非“随机网络抖动”，也非“性能预热”。它是**确定的架构缺口**在特定成员/负载结构下必然暴露。修复必须同时补齐 **底座1（默认升 30）+ 底座2（弹性 60 + 混合客户端 shield）+ 底座3（输入 micro-flush）+ 底座4（遥测）**，单点修复无法根治。

---

## 3. 根因总表（Root-Cause Table）

| 编号 | 根因（root cause） | 证据（file:line） | 影响面 | 严重度 | 修复归属 |
|---|---|---|---|---|---|
| **RC-1** | 默认 30Hz 模式**从不**把 NetworkTickRate 15→30：`SyncServerNetworkTickRateForSimHz` 只在 60Hz 路径被调用，默认 30Hz 服网络快照仍为 vanilla 15Hz（66.7ms/发） | `iphlpapi.cpp:2024-2054`（函数）；仅在 `2080`（60 重同步）、`2141`（ApplySimTickRate 末尾）、`2821-2824`（active==60 重同步）、`4398-4400`（sim_tick_rate==60）被调用；ini 默认 `sim_tick_rate=30`：`dst_hypercore.ini:55`、`iphlpapi.cpp:134` | 所有默认 30Hz 服；远程玩家快照/上行仍 66.7ms，输入与位置更新延迟 | 高 | 底座1 |
| **RC-2** | 60Hz **一次性开启、零自动降级**：`opt_sim_60hz` 只在 load 时 `SetSimTickRate(60)`；之后无任何 `MSPT/P95/overload → 回落 30Hz` 的状态机 | `modmain.lua:74`（读配置）、`130-134`（一次性 60）、`137-165`（60 分支，无降级）；`iphlpapi.cpp:2056-2143`（`ApplySimTickRate` 无自动降级）；`modmain.lua` 无周期 MSPT 监控（grep 结果仅 `758-759` 环境任务、`1648-1720` 本地打印） | 60Hz 服 + 大型基地/高人数 `MSPT>16.67ms` → 逻辑刻掉帧 → 全场不可恢复慢动作 | **严重** | 底座2 |
| **RC-3** | **混合客户端盲区 / 无 capability ack**：vanilla 或 `AUTO_60HZ_SIM=off` 客户端在 60Hz 服仍停在 30Hz，服务端仍广播 60 且不做 shield → 客户端 `1/30` vs 服务端 `1/60` → 移动/dt 减半＝慢动作；输入 RTT 未变＝输入滞后 | 客户端激活被 `HS_CFG.AUTO_60HZ_SIM` 门控：`dst_smooth_highfps/modmain.lua:9400`（`if not HS_CFG.AUTO_60HZ_SIM ... return`），默认 true：`modmain.lua:109-110`、`modinfo.lua:473-482`；服务端广播无 ack：`server_mod/modmain.lua:158-162`；**客户端从不回送能力 ack**（`ClientHello/ClientAck` 在客户端仓 grep 零命中）；客户端 tick 改写：`dinput8.cpp:5370-5498` | 混合客户端服，尤其新加入非 Modded 玩家；外来玩家“personalized 慢动作” | **严重** | 底座2 + 底座4 |
| **RC-4** | 客户端每个新 Lua VM / 换洞**强制回落 30Hz**，但服务端仅在 `ms_playerjoined` 发一次 `SimTickRate`，没有重发/重协商 → 换洞/重连后客户端停在 30Hz 而服务端仍 60 → 慢动作 | `dinput8.cpp:20811-20825`（`HookLuaOpenLibs` 无条件 `SetClientSimTickRate(30)`）；客户端 SimPostInit 仅在“已有 `hypercore_sim60` tag”时才 `TryActivate`：`modmain.lua:9585-9594`；服务端只在 join 发：`server_mod/modmain.lua:158-162` | 60Hz 服中换洞/切分片/重连的玩家 | 高 | 底座2 + 底座4 |
| **RC-5** | 输入 RPC **无 urgent micro-flush / 无 RakNet 即时唤醒**：移动/攻击 RPC 只等下一次周期 NetTick 发送，`rpc_qos.h` 只有优先级/通道改写；RakNet 零停顿 AOB 补丁只作用于服务端出站快照，**不**负责 C→S 输入即时 flush | `rpc_qos.h` 全文（仅 `SetMasks/Classify`，无 `ClassifyUrgentInput/NoteUrgentInput/MicroFlush*`）；`iphlpapi.cpp:3084-3102`（`HookRpc4Call` 只改 `priority/orderingChannel`，无 flush）；`iphlpapi.cpp:4406-4433`（NOP 条件跳转 `4415/4419`，仅服务端出站 `WaitOnEvent` 快照路径） | 全部远程玩家：移动/攻击输入被 NetTick 量化，0–66ms 附加延迟 | 高 | 底座3 |
| **RC-6** | **无遥测出口**：无 `ServerTelemetry` 广播、无 `HyperCore_GetTelemetry()`，`c_hyperstats` 只能本地打印原始计数 → 慢动作/overload 对运维和客户端均不可见，无法驱动弹性策略或用户提示 | `modmain.lua` 无 `ServerTelemetry/GetTelemetry`（grep 零命中，仅 `SimTickRate` stub `121-123`）；`iphlpapi.cpp` 无 `GetTelemetry` 注册（仅 `GetStats` `1876`、`Get/SetSimTickRate` `2236/2242`，注册表 `2644-2649`）；`GetStats` 字段 `1891-1896`；HTTP 指标 `3560-3580` | 运维排障、底座2 状态机输入、客户端 HUD | 中 | 底座4 |
| RC-7 | （次要）Replica 分帧构造（Tier-1 pacing）在进大基地/跳洞时把远端静态建筑延后多帧下发 | `replica_fastpath.h:114-127`（budget/半径配置）、`801-882`（延迟/父提升/近距直达）；ini 默认 `replica_construct_budget=auto`：`dst_hypercore.ini:77-84` | 进基地“实体渐显”，**非**物理迟缓/输入延迟 | 低 | 非本症状（v1.6.0 既有），**RULED-OUT for slowmo** |

> 严重度口径：**严重**＝必然导致“慢动作”且不可自愈；**高**＝显著放大延迟/在特定组合下致慢；**中**＝可观测性/闭环缺失；**低**＝体验瑕疵、与慢动作无因果。

---

## 4. 逐条证据链（每条带精确 file:line + 代码摘录）

### RC-1 · 默认 30Hz 从不升级 NetworkTickRate（VERIFIED）

`native_plugin/iphlpapi.cpp:2024-2054`：
```cpp
void SyncServerNetworkTickRateForSimHz(int hz) {
    if (!g_netMgrGlobalPtr || !g_fnSetNetTickRate) return;
    ...
    const uint32_t curRate = *reinterpret_cast<uint32_t*>(netMgr + 0xD8);
    uint32_t desiredRate = curRate;
    if (hz == 60) {
        if (!g_hasSavedPre60NetRate) { g_savedPre60NetRate = (curRate != 0) ? curRate : 15u; ... }
        desiredRate = (curRate == 0 || curRate == 15) ? 60u : curRate;   // 仅 60 升档
        g_netTickSynced60.store(true, ...);
    } else {
        desiredRate = g_hasSavedPre60NetRate ? g_savedPre60NetRate : ((curRate != 0) ? curRate : 15u);
        ...
    }
    g_fnSetNetTickRate(netMgr, desiredRate);                              // L2050
    LogMsg("[SIMTICK] Synced Server NetworkTickRate -> U=%u(%u) for %dHz SimTick", ...);  // L2052-2053
}
```
调用点穷举（grep）：`2080`（60 重同步）、`2141`（`ApplySimTickRate` 末尾）、`2821-2824`（`HookSimUpdate` 中 `active==60` 重同步）、`4398-4400`（`sim_tick_rate==60` 启动时）。**没有任何 `Sync...(30)` 的启动路径**。
ini 默认：`dst_hypercore.ini:55` `sim_tick_rate = 30`；结构体默认 `iphlpapi.cpp:134` `int sim_tick_rate = 30;`。
**影响**：默认服网络层 NetworkTickRate 维持 vanilla 15Hz，`ticksPerSnapshot` 使快照间隔 ≈66.7ms；即便逻辑 30Hz，远程观感仍“发涩”，是输入延迟的地板值。修复＝底座1（默认 30Hz 启动一次性把 15→30，见 `tmp/contract_v2.md §5` “One-shot default-30Hz startup upgrade”）。

### RC-2 · 60Hz 一次性开启 + 零自动降级（VERIFIED）

`server_mod/modmain.lua:74` / `130-134` / `137-165`：
```lua
local OPT_SIM_60HZ = GetModConfigData("opt_sim_60hz") == true          -- L74
...
if OPT_SIM_60HZ and type(_hcSetSimTick) == "function" then              -- L130
    if _hcSetSimTick(60) then active_sim_hz = 60 end                    -- L131-133
end
...
if active_sim_hz == 60 then                                             -- L137
    rawset(G, "GetTime", ...)  -- 60Hz 时间源
    ... AddSimPostInit(... SendModRPCToClient(... "SimTickRate"), player.userid, 60)  -- L158-162
end
```
`iphlpapi.cpp:2056-2143` 的 `ApplySimTickRate` 只做“切 60/切 30 + 事务回滚 + 幂等”，**没有任何基于负载的自动回落**；`g_activeSimTickRate` 仅在显式调用时改写（`2137`）。
全仓无 `MSPT/overload → 回落` 逻辑（`modmain.lua` grep `Telemetry|MSPT|overrun|downgrade|DoPeriodicTask` 只命中 `758-759` 环境积分与 `1648-1720` 本地打印）。
单刻预算口径见 `iphlpapi.cpp:2843`：`budgetLimitUs = (simHz==60) ? 16667 : 33333`，超预算仅计数 `tick_overrun_count`（`2844-2846`），**不触发任何动作**。
**影响**：60Hz 服一旦某刻 >16.67ms（巨基/多 AI/大量实体），逻辑刻实际降速，但标签仍 60，客户端仍 60 → 稳定“慢放”。修复＝底座2 弹性 60Hz 状态机（`tmp/contract_v2.md §6.2` 的 `G.HyperCore_Sim60Step`）。

### RC-3 · 混合客户端盲区 / 无 capability ack（VERIFIED 现状 + 推断后果）

客户端激活门控 `dst_fps_unlocker/workshop_mod/dst_smooth_highfps/modmain.lua:9399-9421`：
```lua
local function TryActivate60HzSim(source_label)
    if not HS_CFG.AUTO_60HZ_SIM or active_sim_tick_hz == 60 then        -- L9400
        return
    end
    local fnSetSim = rawget(GLOBAL, "HyperSmooth_SetSimTickRate")
    ...
    local ok, applied = pcall(fnSetSim, 60)
    if ok and applied then active_sim_tick_hz = 60 ... end
end
```
`HS_CFG.AUTO_60HZ_SIM` 默认 true：`modmain.lua:109-110`、`modinfo.lua:473-482`（选项 `auto_60hz_sim` default true）。
客户端 tick 改写与网络协同：`dinput8.cpp:5370-5498`（60Hz 时专用服客户端 `U=10(6) D=0` 见 `5469-5479`；回 30 恢复 vanilla 见 `5481-5492`）。
服务端广播**不带 ack 语义**：`server_mod/modmain.lua:158-162` 单向 `SendModRPCToClient(..., 60)`。
**客户端从不回送能力 ack**：在客户端仓 grep `ClientHello|ClientAck|SendModRPCToServer|AddModRPCHandler` **零命中**（见调查记录）。
**推断后果（SUSPECTED，基于时钟不一致的确定性）**：vanilla / `AUTO_60HZ_SIM=off` 的客户端收到 60 广播也**不会**（或按设计拒绝）切 60，服务端亦不回落到 30 → 时钟 60/30 混合 → 2× 慢动作 + 输入滞后。修复＝底座2 mixed-client shield + 底座4 capability 握手（`ClientHello/ClientAck`）。

### RC-4 · 客户端换洞回落 30、服务端不重发（VERIFIED 回落 + SUSPECTED 重发缺失）

`dst_fps_unlocker/native_plugin/dinput8.cpp:20811-20825`：
```cpp
void HookLuaOpenLibs(void* L) {
    // ... every fresh Lua VM (Main Menu, Public Server, Shard Switch)
    //     unconditionally resets Client SimTick back to vanilla 30Hz ...
    ...
    if (g_clientSimTickRate.load(...) != 30) {
        if (!SetClientSimTickRate(30)) { LogMsg("[ERROR][SIMTICK] Failed restoring ..."); }
    }
}
```
客户端 SimPostInit 只在“进图时已带 `hypercore_sim60` tag”才重新激活：`modmain.lua:9585-9594`；tag 依赖服务端 `world_network` prefab 的 PostInit（`server_mod/modmain.lua:146-150`）或一次性 RPC。
服务端 `SimTickRate` 只在 `ms_playerjoined`（`server_mod/modmain.lua:158-162`）发一次，无“进洞/切分片后重发”、无重试。
**推断（SUSPECTED）**：换洞后客户端若未及时看到 tag 且错过那一次 RPC，则停在 30Hz 而服务端 60 → 慢动作，直到重连。需运行期验证“洞穴迁移是否重发 `ms_playerjoined`”。修复＝底座4 握手 + 底座2 周期性/事件式 `SimTickRate` 重发。

### RC-5 · 输入 RPC 无 micro-flush / RakNet 即时唤醒（VERIFIED）

`native_plugin/rpc_qos.h` 全文只有 `RpcBitmask / Classifier::SetMasks/Classify/ImmCount/OffCh0Count/TotalCalls`（`rpc_qos.h:21-204`），**不含** `ClassifyUrgentInput / NoteUrgentInput / MicroFlushCount/Inputs/Coalesced`——即当前**没有任何“紧急输入零等待 flush”能力**。
`iphlpapi.cpp:3084-3102`：
```cpp
static void HookRpc4Call(...) {
    if (!g_origRpc4Call) return;
    if (g_cfg.enable_rpc_qos && g_rpcQosActive.load(...) && bitStream != nullptr) {
        ... Classify(...); priority = cls.priority; orderingChannel = cls.orderingChannel;  // 只改优先级/通道
    }
    g_origRpc4Call(thisPtr, uniqueID, bitStream, priority, reliability, orderingChannel, ...);  // 无 flush / 无 SetEvent
}
```
RakNet 零停顿补丁 `iphlpapi.cpp:4406-4433`：`kAobRakNetSendBufWake`（`3888`）/`kAobRakNetSendBufListWake`（`3891`）→ NOP 掉 `0x75,0x0C` 条件跳转（`4413-4419`），注释明确其目的是消除**服务端出站快照**在 `WaitOnEvent(10)` 的 0–10ms 停顿（`3885-3887` 注释），**与 C→S 输入 RPC 的发送时机无关**。
**影响**：客户端移动/攻击 RPC 只能随下一次周期 NetTick 打包发出，量化到 0–66.7ms，是“输入延迟”的独立来源。修复＝底座3 输入 micro-flush（`tmp/contract_v2.md §4/§5`：`ClassifyUrgentInput→NoteUrgentInput→RequestRakNetFlush()`）。

### RC-6 · 无遥测出口（VERIFIED）

服务端 `modmain.lua` 无 `ServerTelemetry` / `GetTelemetry`（grep 零命中；仅 `AddClientModRPCHandler("HyperCoreProto","SimTickRate",...)` stub `121-123`）。
`iphlpapi.cpp` 未注册 `HyperCore_GetTelemetry`：注册表仅 `HyperCore_GetStats`（`2644`）、`HyperCore_GetSimTickRate`（`2647`）、`HyperCore_SetSimTickRate`（`2649`）。`GetStats` 返回 `tick_avg_us/p95/p99/max/overruns`（`1891-1896`）；HTTP `/metrics` JSON 字段见 `3560-3580`（含 `sim_tick_rate`，但**无** `net_tick_rate / effective_hz / overload_level / reason_code`）。
**影响**：底座2 的弹性状态机缺少输入（`HyperCore_GetTelemetry()` 7 值），客户端 HUD 无数据源，运维无法在慢动作发生时定位是“overload 还是 mixed_client”。修复＝底座4。

### RC-7 · Replica 分帧构造（次要，RULED-OUT for slowmo）

`replica_fastpath.h:114-127`（`maxConstructPerTick=0` 默认关闭＝v1.5.0 行为；`nearRadiusWu=14` Tier-0 直达）；`801-882`（Budget 内正常全发；Burst 时 Tier-0/近距直达、其余按近到远延后，`paced_deferred_total`）。ini 默认 `replica_construct_budget=auto`（`dst_hypercore.ini:77-84`）。
**判定**：该机制只影响**进基地/跳洞时远端静态实体下行节奏**（视觉渐显），不改变 `GetTickTime` 与输入 RTT，**不构成慢动作/输入延迟根因**。标记 RULED-OUT（就本症状而言）。

---

## 5. 其它已检查并排除的项（RULED-OUT）

| 候选嫌疑 | 结论 | 依据 |
|---|---|---|
| QoS Classifier 把战斗/移动 RPC 移出 Ch0 导致乱序/丢输入 | **RULED-OUT**：Classifier 对 `ServerRpc`(slot "0") 非白名单默认 `kImmediatePriority/Ch0`，仅把白名单社交类移 Ch1；`ServerModRpc` 小包升 `Immediate` 也留 Ch0 | `rpc_qos.h:126-146`（`movedOffCh0` 仅作用于白名单 `serverNonCombatMask_`） |
| RakNet 零停顿补丁引入死锁/空指针 | **RULED-OUT**：`4406-4433` 有配对回滚 + 交叉校验 `setEv1==setEv2`，失败 `Fail-Closed` 回滚 | `iphlpapi.cpp:4412-4432` |
| `ApplySimTickRate` 60Hz 半写导致部分子系统错步长 | **RULED-OUT**：事务快照 + 逆序回滚 + fail-closed 6 指针校验 | `iphlpapi.cpp:2067-2075, 2089-2135` |
| 异步存盘 / FastDump 卡顿造成定时慢动作 | **RULED-OUT**（就本题）：存盘为周期性事件，非持续 2× 慢放；且 `enable_async_save` 有回退路径 | `iphlpapi.cpp:3104-3130`（异步捕获）；症状描述为持续慢动作 |
| GC 尖峰导致周期性卡顿 | **RULED-OUT**（就本题）：GC 峰值是毫秒级单刻尖峰，非持续 2× 时间缩放 | `iphlpapi.cpp:2837-2846`（EMA/超时计数口径） |

---

## 6. 明确“未验证 / 不可验证”清单（禁止编造）

1. **未能实测**：无运行中的 Dedicated Server，本报告**未**采集真实 `MSPT / P95 / overrun / 客户端 HUD 数值**；所有“2× 慢动作”为**时钟不一致的模型推断**，非运行捕获。
2. **AOB 运行期匹配数**：`kAobSetNetTickRate`（`3863`）、`kAobRakNetSendBufWake/ListWake`（`3888/3891`）等仅为源码内数组，**未在本会话执行运行时 Hook 验证其 1-match**；本报告只引用其存在与用途，不对匹配结果做任何“已验证”声明。
3. **换洞是否重发 `ms_playerjoined`**：RC-4 的“重发缺失”为 SUSPECTED，需运行期抓 `SendModRPCToClient` 日志确认；本会话无运行环境。
4. **失败服务器的实际 `cluster.ini` NetworkTickRate 覆盖值**：未知（是否被管理员显式设为 20/30/60 影响 RC-1 观感），需现场 `cluster.ini` 核对。
5. **在线客户端版本分布**（vanilla / v2.4 / v2.8 / v2.9+ 各占比）：未知，直接决定 RC-3 触发概率。
6. **客户端 HUD 面板渲染的具体行号**：`dinput8.cpp:20346/21815` 仅确认 `g_clientSimTickRate` 被相机平滑/HUD 数据流读取；**未逐行审计屏幕文字绘制函数**，故不宣称“HUD 已显示 60Hz”。
7. **`TheSim:GetTickTime()` 在混合刻下客户端的精确运动换算系数**：`dt` 缩放 = `sim_server/sim_client` 为框架性推断，未做逐帧实体位移采样。

---

## 7. 修复验收标准（映射 底座1/2/3/4）

> 下列验收项与 `tmp/contract_v2.md` 对应章节一一对齐，供 C++（native_plugin）与 Lua（server_mod）工作站实现与自测。

### 底座1 —— 默认 30Hz 极速发包（RC-1）
- [ ] 启动时（sim 线程、非 DllMain/loader lock）一次性把 vanilla `NetworkTickRate 15 → 30`；`net_tick_rate_30hz=30` 默认。
- [ ] `hc_net_tick::Decide` 满足契约 5 条断言：`Disabled` 不动；`30→60→30` 在 vanilla 默认下回到 **30 而非 15**；幂等 `shouldWrite==false`。（`tmp/contract_v2.md §2/§5`；测试 #24）
- [ ] 日志仍打印 `[SIMTICK] Synced Server NetworkTickRate -> U=%u(%u) for %dHz SimTick`。
- 验收：默认服 `/metrics` 或日志显示 `U=30`；远程快照间隔 ≈33.3ms。

### 底座2 —— 弹性 60Hz（RC-2 / RC-3 / RC-4）
- [ ] `G.HyperCore_Sim60Step(state, sample) -> decision, next_state` 纯函数：overload 连续 3 采（EMA>14.5 或 P95>16.0）→ `down reason 1`；mixed 立即 → `down reason 2`；20 连低采（EMA<10.5 且 P95<12.5）+ 无 unacked/mixed + cooldown → `up`；`policy="force"` → `none`；hysteresis 不抖。（`tmp/contract_v2.md §6.2`；Lua 测试矩阵）
- [ ] 生产路径必须调用同一纯函数；`opt_sim60_policy ∈ {auto, overload, force}` 默认 `auto`。
- [ ] 60Hz 激活/回落时广播 `HyperCoreProto/SimTickRate` 并更新 `hypercore_sim60` tag。
- [ ] 混合客户端 shield：注册 `ClientHello/ClientAck` handler；有任一 unacked 在线玩家（8s grace 超时）→ 30Hz `reason mixed_client`；vanilla 永不 ack → 保持 30Hz。
- 验收：合成矩阵全绿；60Hz→大型负载场景下 `HyperCore_Sim60Step` 在 ≤3s 内 `down reason 1`；混合客户端场景立即 `down reason 2`。

### 底座3 —— 输入 micro-flush（RC-5）
- [ ] `rpc_qos.h` 新增 `UrgentKind / InputFlushMasks / ClassifyUrgentInput / NoteUrgentInput / MicroFlush{Count,Inputs,Coalesced}`，语义与 `tmp/contract_v2.md §4` 一致（`rpcId=bsData[0]&0x7F`，顺序 movement→attack→actionCancel→equip；同 tick 合并）。
- [ ] `HookRpc4Call`：`ClassifyUrgentInput→NoteUrgentInput→true 时 RequestRakNetFlush()`；QoS 改写仍受 `enable_rpc_qos` 门控，micro-flush 受 `enable_input_micro_flush`。
- [ ] `RequestRakNetFlush()` = 在捕获的 RakNet send-buffer wake 事件句柄上真实 `SetEvent`；句柄缺失 → fail-closed no-op + 一次性日志；零空指针/零死锁。（`tmp/contract_v2.md §5`；测试 #25）
- 验收：分类/计数/同 tick 合并测试通过；移动 RPC 后下一帧观测到 flush 计数递增；无 handle 时不崩溃。

### 底座4 —— HUD 遥测广播（RC-3 / RC-6）
- [ ] `ServerTelemetry(sim_hz, net_hz, mspt_x10, p95_x10, overload_state, reason_code)` ClientModRPC，≤1Hz + 状态变化立即，仅发给 acked 玩家（`opt_telemetry_broadcast` 默认 true）。
- [ ] `HyperCore_GetTelemetry()` 返回 7 数：`sim_hz, net_tick_rate, tick_ema_ms, tick_p95_recent_ms, effective_hz, overload_level, micro_flush_count`。
- [ ] `HyperCore_GetStats()` 增键：`tick_ema_ms, tick_p95_recent_ms, effective_hz, net_tick_rate, net_tick_mode, overload_level, micro_flush_count, micro_flush_inputs, micro_flush_coalesced`。
- [ ] `c_hyper60()` / `c_hyperstats()` 增 `[ELASTIC60]/[NET30]/[MICROFLUSH]` 行，无原生插件时 pcall 不报错。
- 验收：`ServerTelemetry` 只在 acked 客户端渲染；`reason_code` 按表（0 steady/1 overload/2 mixed_client/3 recovering/4 force/5 disabled/6 capability_query）；Lua 测试打印 `ALL_PASS`。

---

## 8. 双端协议修复与本报告的接口衔接

修复所需的确切 RPC 名、参数顺序、`reason_code`、握手与向后兼容规则见配套文档 **`docs/DUAL_PROTOCOL_V2.md`**（与 `tmp/contract_v2.md` 逐字对齐）。二者共同构成底座1–4 的实现契约。
