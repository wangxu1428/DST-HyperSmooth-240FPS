# DUAL_PROTOCOL_V2 —— HyperCore 双端协议契约（Plan-A v2 冻结版）

> 本文是 **12.4 慢动作根因修复所依赖的双端协议契约**，与 `tmp/contract_v2.md` **逐字对齐**。所有 RPC 名、参数顺序、`reason_code`、选项名、原生 Lua API 都以该冻结契约为准；C++（`native_plugin/`）与 Lua（`server_mod/`）工作站按本文实现，禁止各自改名或改动参数顺序。
> 记号：**ClientModRPC** = DST `SendModRPCToClient / AddClientModRPCHandler`（Server→Client 槽 "3"）；**ModRPC** = DST `SendModRPCToServer / AddModRPCHandler`（Client→Server 槽 "1"）。命名空间统一为 `"HyperCoreProto"`。

---

## 0. 设计目标（对应 12.4 根因 RC-2/RC-3/RC-4/RC-6）

1. **能力可协商**：服务端能知道“对面客户端是否具备/已启用 60Hz 能力”，从而避免 60Hz 服误配 30Hz 客户端造成的 2× 慢动作（RC-3）。
2. **状态可观测**：服务端把 `sim_hz / net_hz / MSPT / P95 / overload / reason_code` 广播给“已握手”的客户端，供 HUD 与运维看到（RC-6）。
3. **新旧共存零破坏**：**绝不**向未握手的旧客户端/原版客户端发送新 RPC；旧客户端只听 `SimTickRate`，行为与 v2.4–v2.8 完全一致。
4. **弹性可降级**：握手 + 8s grace 让服务端在“有 unacked/mixed 客户端”时保持 30Hz（`reason_code=2 mixed_client`），消除慢动作（RC-2/RC-4）。

---

## 1. 协议总表（Protocol Table）

| 方向 | RPC 名 | 通道（namespace） | 参数布局（顺序固定） | 频率 | 兼容行为 |
|---|---|---|---|---|---|
| **Server→Client** | `SimTickRate` | ClientModRPC / `"HyperCoreProto"` | `(hz)` — `hz: number` ∈ {30, 60} | 玩家 join 时一次 + **每次状态切换**时；握手确认时可补发 | **既有**（v2.4–v2.8）。客户端发送合法 `ClientHello(proto=2)` 即证明支持该通道；服务端仍以守卫检查本地 RPC 槽位。纯原版无握手时不主动发。 |
| **Server→Client** | `ServerTelemetry` | ClientModRPC / `"HyperCoreProto"` | `(sim_hz, net_hz, mspt_x10, p95_x10, overload_state, reason_code)` 共 6 个 `number` | ≤1Hz，且**状态变化立即**发；**仅发给合法 `ClientHello(proto=2, sim_hz∈{30,60})` 且 `ClientAck(true|1)` 的玩家**；`opt_telemetry_broadcast` 为 true 时启用 | **NEW**。旧客户端/原版客户端未完成合法握手时绝不发送。 |
| **Client→Server** | `ClientHello` | ModRPC / `"HyperCoreProto"` | `(protoVersion, simHz, features)` — 三个 `number`（`simHz` = 客户端**当前**逻辑刻，`features` = 能力位掩码） **新版本客户端**收到既有 `SimTickRate` 后发送 `ClientHello`；只有完成合法 v2 Hello 和正 Ack 后，服务端才向其发送 `ServerTelemetry`。
| **Client→Server** | `ClientAck` | ModRPC / `"HyperCoreProto"` | `(ok)` — `ok: boolean/number`（1=已成功切到协商的 sim_hz 并满足 60Hz 契约，0=拒绝/失败） | `ClientHello` 后一次；或每次收到 capability_query 后确认 | **NEW**。服务端 `userid → ack` 映射；vanilla/关 `AUTO_60HZ_SIM` 客户端**不发**或发 `ok=0` → 计为 unacked。 |

### 1.1 `ServerTelemetry` 参数语义（逐字段）

| 参数 | 类型 | 含义 | 取值 |
|---|---|---|---|
| `sim_hz` | number | 服务端当前逻辑刻 | 30 / 60 |
| `net_hz` | number | 服务端当前 NetworkTickRate（`g_fnSetNetTickRate` 实际写入值 / `netMgr+0xD8`） | 15 / 30 / 60 / 自定义 |
| `mspt_x10` | number | 单刻耗时 EMA，**毫秒×10** 取整 | `round(tick_ema_ms*10)` |
| `p95_x10` | number | 近期单刻耗时 P95，**毫秒×10** 取整 | `round(tick_p95_recent_ms*10)` |
| `overload_state` | number | 过载等级（`hc_telemetry::OverloadLevel`） | 0=green / 1=yellow / 2=red |
| `reason_code` | number | 本次广播原因（见 §2 表） | 0..6 |

> `mspt_x10/p95_x10` 用整数×10 传送，避免 Lua number 浮点比较/序列化抖动；客户端 HUD 显示时再 /10。

---

## 2. `reason_code` 表（冻结）

| code | 名称 | 语义 | 触发场景 |
|---|---|---|---|
| 0 | `steady` | 稳定 | 常规 ≤1Hz 心跳广播；无状态变化 |
| 1 | `overload` | 过载降级 | EMA>14.5ms 或 P95>16.0ms 连续 ≥3 采 → 60→30（底座2） |
| 2 | `mixed_client` | 混合客户端 | 存在 unacked/mixed 在线玩家 → 强制保持/回落 30Hz（shield） |
| 3 | `recovering` | 恢复中 | 已满足升档条件正在 30→60 恢复，或 cooldown 计时中 |
| 4 | `force` | 强制 | `opt_sim60_policy="force"` 或 `c_hyper60(true/false)` 手动强制，禁用自动切换 |
| 5 | `disabled` | 已禁用 | `opt_net30`/60Hz 功能关闭，或原生插件缺失（`net_tick_mode=disabled`） |
| 6 | `capability_query` | 能力查询 | **非状态广播**：join 与 60Hz 激活时只发送既有 `SimTickRate`，客户端据此开始 `ClientHello`；未完成合法握手前不发送 `ServerTelemetry`。 |

> 注意：`G.HyperCore_Sim60Step` 的 `decision.reason` 取值范围是 **0..5**（不含 6）；`6=capability_query` 是服务端对 join/60Hz 激活时发送既有 `SimTickRate` 的内部原因，不通过 `ServerTelemetry` 显式发送，也不参与状态机决策。

---

## 3. 能力握手时序图（Handshake Sequence）

```
 Client (HyperSmooth v2.9+ / 支持 HyperCoreProto)          Server (HyperCore Server v1.6.0 / server_mod)
        │                                                          │
        │  ── join (RakNet connect, Lua VM init) ───────────────▶ │  ms_playerjoined
        │                                                          │  map[userid] = {acked=false, grace=8s}
        │  ◀── ClientModRPC SimTickRate(60|30) ─────────────────  │  (既有行为, 唯一通用探测/刻率信号)
        │                                                          │
        │  收到 SimTickRate:                                       │
        │   若本端具备 60Hz 能力且 AUTO_60HZ_SIM=on:               │
        │     · GetTickTime()==1/60 校验通过 →                      │
        │  ── ModRPC ClientHello(protoVersion, simHz, features) ─▶ │  记录能力 (features/ simHz)
        │     · 依赖 dt 缩放、快照/上传契约满足 →                    │
        │  ── ModRPC ClientAck(ok=1) ──────────────────────────▶ │  map[userid].acked = true
        │                                                          │
        │        ┌────────────── 8s grace (每玩家) ──────────────┐ │
        │        │ grace 内：服务端暂不因该玩家强判 mixed，等待 ack │ │
        │        │ grace 到期仍无 ack → 视为 unacked/mixed          │ │
        │        └──────────────────────────────────────────────┘ │
        │                                                          │  决策 (底座2 state machine):
        │                                                          │   若任一在线 unacked/mixed →
        │  ◀── SimTickRate(30) + ServerTelemetry(reason=2 mixed_client) ──  │     保持 30Hz
        │                                                          │   否则(全部 acked 且负载达标) →
        │  ◀── SimTickRate(60) + ServerTelemetry(reason=0 steady) ──  │     升 60Hz
        │                                                          │
        │  ── 周期/状态变化 ──▶ ServerTelemetry(sim_hz,net_hz,mspt_x10,p95_x10,overload,reason) ─▶  (≤1Hz, 仅 acked)
```

**时序要点**
- join、升档、换洞与重连时服务端只发送既有 `SimTickRate`；它触发支持 v2 的客户端发 `ClientHello`，不会发送 `ServerTelemetry(reason=6)`。
- `ServerTelemetry` **仅**发给通过 `ClientHello(proto=2, sim_hz∈{30,60})` 且 `ClientAck(true|1)` 的玩家；Ack 前、拒绝或非法协议状态一律不发。
- 客户端只有在“确实切到并被验证为 60Hz 契约合规”时才 `ClientAck(ok=1)`；否则 `ok=0` 或不发（vanilla/关 AUTO）。
- 服务端对每个玩家维护 `{proto, sim_hz, compatible, ack, graceDeadline: t+8s}`；任一玩家明确拒绝或非法状态立即计为 mixed，未 Ack 玩家 grace 到期后计入 unacked。

---

## 4. 8 秒 grace 语义（per-player）

- 玩家 join（含换洞/重连）时设置该玩家 `grace = now + 8.0s`，`acked=false`。
- **grace 期间**：`Sim60Step` 的 `unacked/mixed` 计数**暂不**因该玩家强制降档（避免刚进服瞬断误降）。
- **grace 到期仍 `acked==false`**：计入 `unacked`；若策略非 `force`，则触发/维持 `30Hz reason=2 mixed_client`。
- 玩家断开：立即从映射移除，并**重新评估**（可能因此允许升 60Hz，`reason=3 recovering` → `0 steady`）。
- vanilla 客户端永不 ack → grace 过后恒为 unacked → 服务端**永久 30Hz**（这是期望的安全默认）。

> 契约实现：`capability_query` 的 grace 起点记录在 join/重探测时；`AddModRPCHandler` 收到的 `ClientHello/ClientAck` 必须先校验 `protoVersion` 与刻率，满足后才能置 `acked`。

---

## 5. 向后兼容矩阵（Backward-Compatibility Matrix）

| 客户端类型 | 是否注册 `SimTickRate` | 是否注册 `ServerTelemetry` | 是否发 `ClientHello/ClientAck` | 服务端处置 | 结果 |
|---|---|---|---|---|---|
| **v2.4 / v2.8**（旧 HyperSmooth） | ✅ 有 | ❌ 无 | ❌ 不发 | 只发 `SimTickRate`；**不发** `ServerTelemetry`；因无 ack → 按 mixed/unacked 处置（保持 30Hz） | 安全；旧端只做刻率切换，无报错 |
| **v2.9+**（支持 HyperCoreProto v2） | ✅ 有 | ✅ 有 | ✅ 发 | 正常握手；acked 后收 `ServerTelemetry`；参与 60Hz 协商 | 60Hz 双端协同 |
| **vanilla / 无 Mod** | ❌ 无 | ❌ 无 | ❌ 不发 | 服务端只尝试发送既有 `SimTickRate`，绝不发送新 `ServerTelemetry`；视为 mixed → 30Hz | vanilla 没有 v2 握手，因此不接收新 RPC |
| **原生插件缺失（无 iphlpapi.dll）** | — | — | — | `net_tick_mode=disabled`；`SetSimTickRate` 静默 no-op；`reason=5 disabled` | 只跑 Lua 逻辑，不崩 |
| **`AUTO_60HZ_SIM=off` 的 v2.9+ 客户端** | ✅ 有 | ✅ 有 | ❌/`ok=0` | 视为 unacked/mixed → 30Hz | 不会 60/30 混合，避免慢动作 |

**兼容铁律**
1. **握手前只允许既有 RPC**：join/状态变化时仅发送旧协议 `SimTickRate`；`ServerTelemetry` 只向合法 proto v2 Hello 且正 Ack 的客户端发送。
2. **原版兼容边界**：原版客户端不会发 `ClientHello`，因此永远不会收到 `ServerTelemetry`；服务端依赖 8 秒 grace 将其计为 mixed。`SimTickRate` 是既有通用协议 RPC，不携带新协议参数。
3. **新 RPC 全部 guarded**：`AddClientModRPCHandler` / `AddModRPCHandler` / `SendModRPCToClient` 在裸 sandbox 中缺失时静默跳过，不得 nil 调用。
4. **参数顺序冻结**：`ServerTelemetry(sim_hz, net_hz, mspt_x10, p95_x10, overload_state, reason_code)` 与 `ClientHello(protoVersion, simHz, features)` / `ClientAck(ok)` 顺序不可调换。

---

## 6. 超时 / 丢包 / 重连语义（Timeout / Loss / Reconnect）

| 事件 | 语义 |
|---|---|
| **握手超时** | 每玩家 `grace = 8.0s`；到期未 ack → unacked。 |
| **ServerTelemetry 丢失** | ClientModRPC 走可靠有序（RakNet），丢失由传输层重传；≤1Hz 冗余广播，客户端以最新一条为准。 |
| **ClientHello/Ack 丢失** | ClientHello 与 ClientAck 丢失时，服务端在 join、60Hz 激活或换洞后的每次 `SimTickRate` 重发时重新探测；客户端可据此幂等重发握手。 |
| **换洞 / 分片切换** | 客户端新 Lua VM 会重置刻率（见 §7）；必须**重新走握手**：服务端在换洞后重发 `SimTickRate + capability_query`，客户端重新 `ClientHello/Ack`。 |
| **重连** | 视为新 join：清空旧 ack，重置 `grace=8s`，重新探测。 |
| **客户端中途升级为 60Hz** | 发送 `ClientAck(ok=1)` + 新 `simHz`；服务端在下次 `Sim60Step` 评估。 |
| **降级为 30Hz** | 服务端广播 `SimTickRate(30)` + `ServerTelemetry(reason=1/2/4)`；客户端收到后 `TryRestore30HzSim`。 |
| **原生插件崩溃/句柄缺失** | `RequestRakNetFlush()` fail-closed no-op + 一次性日志；`HyperCore_SetNetTickRateMode` 返回 false，不阻断 Lua。 |

---

## 7. 60Hz 客户端需满足的契约（Client Obligations）

> 供客户端（`dst_fps_unlocker` dinput8 + workshop_mod）在 `ClientAck(ok=1)` 前**自检**；任一不满足 → `ok=0` 或不 ack。

1. **`GetTickTime() == 1/60`**：`SetClientSimTickRate(60)` 成功后 `TheSim:GetTickTime()` 必须为 `0.0166667`（客户端常量改写见 `D:\...\dst_fps_unlocker\native_plugin\dinput8.cpp:5370-5498`，tick double/float 及 4 子系统常量）。校验失败不得 ack。
2. **输入 `dt` 缩放**：客户端 `PlayerController/OnControl` 的输入位移、动画、插值必须按 `GetTickTime()` 缩放，保证 60Hz 下移动速度与原版一致（避免“快/慢 2×”）。
3. **上游/下载契约**：专用服客户端切 60Hz 时应按 `SetClientSimTickRate` 既有逻辑设置 `ticksPerSnapshot / downloadMs`（`dinput8.cpp:5469-5479` 的 `U=10(6) D=0`），保证快照与上传匹配服务端 `net_hz=60`。
4. **`AUTO_60HZ_SIM=off` 时不得 ack**：客户端用户显式“锁定 30Hz”时必须回 `ok=0` 或不发，使服务端走 mixed-client shield（`ok=0` 后服务端保持 30Hz）。门控见 `workshop_mod/dst_smooth_highfps/modmain.lua:9400`、选项 `auto_60hz_sim`：`modinfo.lua:473-482`。
5. **换洞后重新握手**：新 Lua VM 会强制回落 30Hz（`dinput8.cpp:20811-20825`）；客户端必须在收到新 `capability_query` 后重新 `ClientHello/Ack`，不得假设服务端“记得”自己。
6. **不主动伪造**：客户端不主动请求切刻（只由服务端 `SimTickRate` 驱动），避免与服务端不同步。

---

## 8. 原生 / Lua 实现契约映射（供 C++ 与 Lua 工作站）

> 以下为**接口级**约束，细节语义以 `tmp/contract_v2.md` 为准；本文汇总“协议文档必须让实现方一眼可做”的关键点。

### 8.1 原生插件（`native_plugin/`，WS2）
- `net_tick_policy.h`（NEW，header-only，仅 `<cstdint>`）：`hc_net_tick::{Mode, ParseMode, ModeName, IsVanillaDefaultRate, State, Decision, Decide}`；`Decide` 5 条断言（Disabled 不动 / 60 升档且保存 pre60 / 30 恢复 Fast30 而非 15 / 幂等 / 30→60→30=30）。（`tmp/contract_v2.md §2`）
- `net_telemetry.h`（NEW，header-only，仅 `<cstdint> <algorithm>`）：`hc_telemetry::{OverloadLevel, Thresholds, MakeThresholds, TickWindow}`；`MakeThresholds(16.666667f)=={14.5,16.0,20.0,24.0}`（±0.05）；空→0/green；33.333ms≈30Hz、16.667ms≈60Hz（±1%）。（§3）
- `rpc_qos.h` 扩展（既有行为字节不变）：`UrgentKind / InputFlushMasks / SetInputFlushEnabled / ClassifyUrgentInput / NoteUrgentInput / MicroFlush{Count,Inputs,Coalesced}`；`rpcId=bsData[0]&0x7F`；同 tick 合并。（§4）
- `iphlpapi.cpp`：`SyncServerNetworkTickRateForSimHz` 委托 `hc_net_tick::Decide`（保留日志格式 `[SIMTICK] Synced Server NetworkTickRate -> U=%u(%u) for %dHz SimTick`）；30Hz 启动一次性升级；`HookRpc4Call` 内输入 micro-flush；`RequestRakNetFlush()` 真实 `SetEvent`；Lua API：
  - `HyperCore_GetTelemetry()` → 7 数：`sim_hz, net_tick_rate, tick_ema_ms, tick_p95_recent_ms, effective_hz, overload_level, micro_flush_count`
  - `HyperCore_SetInputFlushMasks(mLo,mHi,aLo,aHi,cLo,cHi,eLo,eHi)` → true
  - `HyperCore_SetNetTickRateMode(0|15|30)` → true
  - `HyperCore_GetStats()` 增键：`tick_ema_ms, tick_p95_recent_ms, effective_hz, net_tick_rate, net_tick_mode, overload_level, micro_flush_count, micro_flush_inputs, micro_flush_coalesced`
  - HTTP `/metrics` JSON 增 6 遥测字段。（§5）
- INI（`dst_hypercore.ini`）：`net_tick_rate_30hz = 30`（30 默认/15 legacy/0 不管理）、`enable_input_micro_flush = 1`；既有键默认语义不变。（§1）

### 8.2 服务端 Lua（`server_mod/`，WS3）
- `modinfo.lua`：BARE SANDBOX（仅 `locale` 全局 + local 表/函数；禁 `pairs/ipairs/string/table/tostring/math`）；保留 10 既有选项；新增 **3** 项：`opt_net30`(bool,true)、`opt_sim60_policy`(`auto|overload|force`,auto)、`opt_telemetry_broadcast`(bool,true)。`dnh_github="wangxu1428/DST-HyperCore-Server"`、`dnh_github_asset="iphlpapi.dll"`。（§6.1）
- `modmain.lua`：
  - `opt_net30` → `HyperCore_SetNetTickRateMode(30/15)`；缺原生 → 静默 no-op。
  - 紧急输入掩码按 `GLOBAL.RPC` **按名**构建（`type(id)=="number"` 守卫，不臆造 ID）→ `HyperCore_SetInputFlushMasks(mLo,mHi,aLo,aHi,cLo,cHi,eLo,eHi)`；`AddSimPostInit` 重跑。
  - 弹性 60Hz：1.0s 周期读 `HyperCore_GetTelemetry()`；**down**：EMA>14.5ms 或 P95>16.0ms 连续≥3 采（reason 1），或 mixed 立即（reason 2）；cooldown≥10s。**up**：连续 20 采低（EMA<10.5 且 P95<12.5）+ 无 unacked/mixed + cooldown 到期。每次切换广播 `SimTickRate` + 更新 tag。`policy=force`→不自动；`policy=overload`→无 mixed shield。
  - mixed shield：`AddModRPCHandler("HyperCoreProto","ClientHello",fn)` / `"ClientAck",fn`（guarded）；`userid→ack`；join 与 60Hz 激活只发送既有 `SimTickRate`；只有合法 v2 Hello + 正 Ack 后才向该玩家发遥测；每玩家 8s grace；任一在线 unacked → `30Hz reason=mixed_client`。
  - 纯函数 `G.HyperCore_Sim60Step(state, sample) -> decision, next_state`：
    - `state = {mixed, unacked, low_streak, high_streak, cooldown_left, sim_hz, last_reason}`
    - `sample = {sim_hz, net_hz, ema, p95, overload, unacked, mixed, policy, dt}`
    - `decision = {action="up"|"down"|"none", reason=0..5, hz=30|60}`
    - 纯/确定性/畸形输入不 nil 报错；**生产路径必须调用同一函数**。
  - `ServerTelemetry` ClientModRPC（缺槽则注册）≤1Hz + 状态变化立即，仅在 `opt_telemetry_broadcast` 对已 ack 玩家发：`(sim_hz, net_hz, mspt_x10, p95_x10, overload_state, reason_code)`。
  - `c_hyper60()`：无参打印弹性/shield/遥测状态（无原生不报错）；`c_hyper60(true|false)` 手动强制 60/30。
  - `c_hyperstats()`：增 `[ELASTIC60]/[NET30]/[MICROFLUSH]` 行（pcall 保护）。
  - Lua 5.1 / api_version 10；world 切换时清理周期任务/监听。

---

## 9. 版本与常量（冻结）

| 项 | 值 |
|---|---|
| 原生版本字符串 | `DST-HyperCore-Server/1.6.0`（`iphlpapi.cpp:2270`） |
| ClientModRPC 命名空间 | `"HyperCoreProto"` |
| ClientModRPC 名 | `SimTickRate`, `ServerTelemetry` |
| ModRPC 名 | `ClientHello`, `ClientAck` |
| `protoVersion`（ClientHello 第 1 参） | `2`（本 v2 协议） |
| `reason_code` | 0 steady / 1 overload / 2 mixed_client / 3 recovering / 4 force / 5 disabled / 6 capability_query |
| `overload_state` | 0 green / 1 yellow / 2 red |
| telemetry 广播上限 | ≤1Hz + 状态变化立即 |
| 每玩家 grace | 8.0s |
| down cooldown | ≥10s |
| up 判定 | 连续 20 采 EMA<10.5 且 P95<12.5 + 无 unacked/mixed |

---

## 10. 与 12.4 根因的闭环对照

| 12.4 根因（见 `docs/DIAGNOSIS_12_4_SLOWMO.md`） | 本协议如何闭环 |
|---|---|
| RC-2 60Hz 一次性无降级 | 底座2 `HyperCore_Sim60Step` + `reason 1 overload` 自动 down |
| RC-3 混合客户端盲区 | §3 握手 + §4 8s grace + `ClientHello/ClientAck` + `reason 2 mixed_client` |
| RC-4 换洞回落不重发 | §6 换洞/重连重新握手 + 服务端重发 `SimTickRate + capability_query` |
| RC-6 无遥测 | `ServerTelemetry(sim_hz,net_hz,mspt_x10,p95_x10,overload_state,reason_code)` + `HyperCore_GetTelemetry()` 7 值 |

> 本协议不直接修复 RC-1（默认升 30）/RC-5（输入 micro-flush），二者由底座1/底座3 在原生层完成；但 `ServerTelemetry.net_hz` 会暴露 RC-1 是否已修（`net_hz` 是否从 15 升到 30），`HyperCore_GetTelemetry().micro_flush_count` 会暴露 RC-5 是否生效。
