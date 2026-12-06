# DST HyperCore Server — Plan-A v2 独立隔离试炼总结（Windows 优先）

工作区：`C:\Users\Administrator\.gemini\antigravity\scratch\dst_hypercore_server_dsh_trial`（分支 `dsh-trial/plan-a`）
基线提交：`1403c3d release(server-v1.6.0-beta4)`
结论：底座 1（默认 30Hz 极速发包）、底座 2（弹性 60Hz + 路人混装护盾）、底座 3（输入微冲刷）、底座 4（MSPT 滑动窗口遥测）**全部实现并在本工作区实跑编译 + 全部测试套件通过**。

> 隔离纪律：本次所有写入仅发生在该 worktree 内（`native_plugin/`、`server_mod/`、`tools/`、`docs/`、gitignored 的 `bench_runtime/` 与 `tmp/`）。
> 未修改主仓库 `dst_hypercore_server`（含其 `third_party/` junction 目标）、客户端仓 `dst_fps_unlocker`（只读查阅）、`D:\steam\...`（仅由测试脚本以只读方式读取游戏 `data/`）、Colab / `dst_hd_texture_pack`；无 `git push`、无远程修改。

---

## 1. 集群分工与任务板

| 工位 | 智能体 | 任务 | 写入范围 | 状态 |
|---|---|---|---|---|
| WS1 只读侦探 | `diag-12-4` | task-1：12.4 慢动作/输入延迟根因 + 双端协议契约 | `docs/DIAGNOSIS_12_4_SLOWMO.md`、`docs/DUAL_PROTOCOL_V2.md` | ✅ completed |
| WS2 C++20 原生引擎 | `cpp-core` | task-2：30Hz 发包 / 输入微冲刷 / MSPT 遥测 | `native_plugin/{iphlpapi.cpp,rpc_qos.h,net_tick_policy.h,net_telemetry.h,dst_hypercore.ini}` | ✅ completed |
| WS3 Lua 5.1 服务端 Mod | `lua-mod` | task-3：弹性 60Hz / 混装护盾 / 遥测 RPC / DNH 配置 | `server_mod/{modmain.lua,modinfo.lua}` | ✅ completed |
| WS4 工具 & QA | `tools-qa` | task-4：红队单测 24–29 / 双端共存安装器 / Python 套件 | `tools/` | ⚠️ 智能体外中断（完成代码，未完成验证）→ **Lead 接管并完成全部验证** |

- 接口契约在开工前冻结：`tmp/contract_v2.md`（§1 ini、§2 `hc_net_tick`、§3 `hc_telemetry`、§4 `hs_rpc_qos` 微冲刷、§5 iphlpapi 接线、§6 Lua、§7 tools），四个工位按其实现，Lead 负责集成与最终验收（该临时契约文件已随 `tmp/` 清理）。
- 协调中修正两处真实接口分歧：① `modinfo.lua` 实际只有 **9** 个既有选项（+3 新 = **12**，不是 13）；② `HyperCore_SetInputFlushMasks` 的 8 参数必须按「每类 `lo32 | argHi<<32` 合成一个 64 位 `lo` 掩码字」打包（否则 id 32..63 会被写进仅代表 id 64..127 的 `hi`，导致 `StopWalking(53)`/`StopControl(52)` 一类紧急 RPC 静默失效）。二者均已修正并加入防回归断言。

---

## 2. 改动文件清单与核心改动点

`git diff --stat`：12 个跟踪文件 +2396/−110；另有 5 个新文件：`docs/{DIAGNOSIS_12_4_SLOWMO,DUAL_PROTOCOL_V2,PLAN_A_TRIAL_SUMMARY}.md`、`native_plugin/net_tick_policy.h`、`native_plugin/net_telemetry.h`。

### 2.1 底座 1｜默认 30Hz 极速发包（`native_plugin/`）
- `dst_hypercore.ini`：新增 `net_tick_rate_30hz = 30`（30 极速 / 15 原版 / 0 不接管，中英注释）与 `enable_input_micro_flush = 1`；既有 28 个键值一字未改。
- **新增 `net_tick_policy.h`**（header-only、仅 `<cstdint>`）：`hc_net_tick::{Mode,ParseMode,IsVanillaDefaultRate,State,Decision,Decide}`。语义：60Hz 时 vanilla 默认（0/15）升 60、显式自定义（20/30/60）永不覆盖；回到 30Hz 时 Fast30 模式恢复到 **30Hz（不再退回卡顿的 15Hz）**；Disabled 模式永不改写；同状态重复调用幂等。
- `iphlpapi.cpp`：
  - `Config` 解析两个新键；`SyncServerNetworkTickRateForSimHz` 改为委托 `hc_net_tick::Decide`，并保留**冻结日志格式** `[SIMTICK] Synced Server NetworkTickRate -> U=%u(%u) for %dHz SimTick`（live 套件 grep 该行）。
  - 新增独立 `g_netTickPolicyLock`（SRWLOCK 不可重入：`ApplySimTickRate` 持 `g_simTickLock` 调用 Sync，Sync 不可再取同一锁，否则自死锁）。
  - `MaybeUpgradeDefaultNetTickRateOnce()`：在 `HookSimUpdate`（模拟线程、非 DllMain）一次性把 vanilla 15Hz 提到 30Hz（`U=30(1)`，发包间隔 66.7ms→33.3ms），netMgr 未就绪则下 tick 重试。
  - 集成期补充的真实修正（由 live 60Hz 套件暴露）：
    - `State::fast30Applied` 追踪「由我方升级出来的 30Hz」，使 30→60 时仍能升级到 `U=60(1)`；管理员 `cluster.ini tick_rate=30` 的显式 30 依旧严格保留（`U=30(2)`）。否则 60Hz 客户端只会收到 30Hz 快照（慢动作复发）。
    - Fast30 模式下即使速率未变也重放 `SetNetworkTickRate`，让引擎按当前 SimTick 重算 `ticks_per_snapshot`（否则管理员 tick_rate=30 在 60Hz 会残留 `U=30(1)` 错误步长）。
  - `ApplySimTickRate` 的 SRWLOCK 加锁、事务性回滚、幂等语义保持不变（回归由既有 1–23 与新增 27 覆盖）。

### 2.2 底座 1+3｜输入当帧微冲刷（Input Micro-Flush）
- `rpc_qos.h`：新增 `UrgentKind`、`InputFlushMasks`、`Classifier::{SetInputFlushEnabled,InputFlushEnabled,SetInputFlushMasks,ClassifyUrgentInput,NoteUrgentInput,MicroFlushCount,MicroFlushInputs,MicroFlushCoalesced}`（全 atomic；同 tick 合并，最多 1 次唤醒/tick；既有 `Classify`/`SetMasks` 语义零改动）。
- `iphlpapi.cpp`：`HookRpc4Call` 在 QoS 分类前做紧急输入分类；`enable_rpc_qos || enable_input_micro_flush` 时安装 hook，但通道改写仍只由 `enable_rpc_qos` 门控。
  - **真实零等待唤醒**：不改写任何被调函数指令，只把已验证 `kAobRakNetSendBufWake` 处那条 `call <SetEvent wrapper>` 的 rel32 重定向到 **对齐原子 52 字节 relay**（`rcx==nullptr` 时跳过句柄解引用，随后尾跳原 wrapper；对象和句柄捕获使用 `xchg` 原子写），`RequestRakNetFlush()` = `SetEvent(捕获句柄)`：永不空指针解引用、永不阻塞；句柄失效只返回 FALSE 并计入 `micro_flush_wake_failures`；AOB/relay 不可用时一次性日志 + no-op（fail-closed），计数器照常。
- `server_mod/modmain.lua`：从 `GLOBAL.RPC` **按名字**（绝不硬编码 id）构建 movement/attack/cancel/equip 四类掩码，`type(id)=="number" and id>=1 and id<64` 全量守卫，打包成 8 个 32 位半字调用 `HyperCore_SetInputFlushMasks`；无原生插件时零报错；`AddSimPostInit` 重放。

### 2.3 底座 2+4｜实时 MSPT 滑动窗口 & 过载遥测
- **新增 `net_telemetry.h`**（header-only）：`hc_telemetry::TickWindow`（64 样本环形 + EMA α=0.2 + nearest-rank P95 + `EffectiveHz` + `Classify`）、`MakeThresholds(budget)`（warn 0.87×budget，P95 warn 0.96×，red 1.20×，P95 red 1.44×；60Hz 预算下即 14.5/16.0/20.0/24.0ms）。纯 POD、无 windows.h、可独立单测。
- `iphlpapi.cpp`：`HookSimUpdate` 每 tick 写入「本 tick 工作耗时 ms」到 `TickWindow`（SRWLOCK 独占写、快照共享读），预算 = 1000/sim_hz。
  - 新 Lua API（全部指针空守卫）：`HyperCore_GetTelemetry()` → 7 个数字 `(sim_hz, net_tick_rate, tick_ema_ms, tick_p95_recent_ms, effective_hz, overload_level, micro_flush_count)`（紧凑多返回值，避免高频建表）；`HyperCore_SetNetTickRateMode(0|15|30)`；`HyperCore_SetInputFlushMasks(8 参)`。
  - `HyperCore_GetStats()` 新增 9 个键：`tick_ema_ms, tick_p95_recent_ms, effective_hz, net_tick_rate, net_tick_mode, overload_level, micro_flush_count, micro_flush_inputs, micro_flush_coalesced`。
  - HTTP `/metrics` JSON 新增 `tick_ema_ms, tick_p95_recent_ms, effective_hz, net_tick_rate, overload_level, micro_flush_count`。

### 2.4 底座 2/4｜Lua 弹性 60Hz + 路人护盾 + 协议（`server_mod/`）
- `modmain.lua`（+788 行）：
  - **弹性 60Hz 状态机**（仅 `opt_sim_60hz=true` 且原生在位；1.0s 周期，世界切换自动 teardown）：过载 60→30 = EMA>14.5ms 或 P95>16.0ms 或 overload≥2 **连续 3 采样**（reason 1，10s 冷却）；混装 60→30 = **立即**（reason 2，绕过冷却）；回升 30→60 = 连续 **20** 采样 EMA<10.5 且 P95<12.5 + 无 unacked/mixed + 冷却结束（reason 3）→ 杜绝 30/60 反复横跳。`force` 策略完全禁止自动切换，`overload` 策略关闭护盾。
  - **纯函数 `G.HyperCore_Sim60Step(state, sample) → decision, next_state`**：生产路径与测试调用同一份实现；nil/NaN/恶形输入零报错、无副作用。
  - **路人混装护盾**：`AddModRPCHandler("HyperCoreProto","ClientHello"/"ClientAck")` 握手；join 与 60Hz 激活只发送既有 `SimTickRate`，服务端不发送 capability_query 遥测包；只有合法 proto v2 Hello 且正 Ack 才可收 `ServerTelemetry`；8s 宽限；明确拒绝或非法握手立即计为 mixed，未确认客户端 grace 后触发 30Hz；玩家离服自动移除。join 的逻辑刻广播与世界标签继续以实时 `active_sim_hz` 为准，避免降档后使用过期启动值。
  - **ServerTelemetry**：`AddClientModRPCHandler("HyperCoreProto","ServerTelemetry")`；≤1Hz + 状态变化立即推送，参数 `(sim_hz, net_hz, mspt_x10, p95_x10, overload_state, reason_code)`，**仅发给已 ack 玩家**（旧客户端零报错）。
  - `c_hyper60()`：无参打印弹性/护盾/遥测状态；`c_hyper60(true|false)` 手动强制 60/30。`c_hyperstats()` 增加 `[ELASTIC60]` / `[NET30]` / `[MICROFLUSH]` 三段。
  - 每次切换均：原生 `HyperCore_SetSimTickRate(hz)` + `SimTickRate` 广播 + world/world.net 的 `hypercore_sim60` 标签增删 + 动态 `GetTime/GetStaticTime` 包装。
- `modinfo.lua`：`dnh_github = "wangxu1428/DST-HyperCore-Server"`（保留 `dnh_github_asset = "iphlpapi.dll"`），版本 `1.6.0-beta5`，9 个既有选项逐字节保留 + 新增 3 项（`opt_net30=true`、`opt_sim60_policy="auto"`、`opt_telemetry_broadcast=true`）= **12 项**；严格裸沙箱（仅 `locale` 可用，零 `pairs/ipairs/string/table/tostring/math/type`）。

### 2.5 底座工具链（`tools/`）
- `test_redteam_server.cpp`：23 → **29** 项硬核单测（24 网络刻策略矩阵/幂等、25 输入微冲刷分类+同 tick 合并+QoS 回归、26 TickWindow EMA/P95/有效Hz/过载分级、27 ApplySimTickRate 幂等源码契约、28 ini 默认契约、29 全量源码契约 + 掩码打包防漂移断言）。
- `test_server_lua_v14.py`：改为 worktree 相对路径（隔离关键修复），版本升 1.6.0，新增第 11/12 阶段（原生遥测/NetTick 模式/微冲刷 API；`Sim60Step` 全矩阵 + 混装护盾 + `c_hyper60`/`c_hyperstats` pcall-clean + `HyperCoreProto` 协议槽）。
- `test_perish_savesafety.py` / `test_sim60_live.py` / `run_benchmark.py`：同样改为 worktree 相对路径（原硬编码指向主仓库，会违反写入隔离）；`test_sim60_live.py` 的 60→30 期望更新为 **`U=30(n)`（Fast30 恢复）并显式断言不得回落 `U=15(2)`**。
- 安装器 `一键安装与更新.bat` / `OneClick_Install_Update.bat`：同目录双端共存检测（`dinput8.dll` 客户端 + `iphlpapi.dll` 服务端）、逐文件独立 SHA256、更新前备份、卸载按侧回滚（`uninstall_client`/`uninstall_server` 互不误删）、双语输出、`HS_DRY_RUN=1` 演练模式、`HS_TEST_DST_DIR`/`HS_TEST_ACTION` 非交互自测钩子。

---

## 3. 12.4 慢动作 / 输入延迟排查核心结论

完整证据链（带 `file:line`）见 `docs/DIAGNOSIS_12_4_SLOWMO.md`，协议契约见 `docs/DUAL_PROTOCOL_V2.md`。Top-5 根因（均已核对源码行）：

| 编号 | 根因 | 关键证据 | 归属 |
|---|---|---|---|
| RC-1 | 默认 30Hz 服**从不**把 NetworkTickRate 15→30，远程快照仍 66.7ms 一发，输入与位置更新被网络刻量化 | `iphlpapi.cpp:2024-2054`（旧 Sync 只在 60 路径调用）、调用点 `2080/2141/2821-2824/4398-4400`、ini 默认 `sim_tick_rate=30` | 底座 1 |
| RC-2 | 60Hz **一次性开启、零自动降级**：大型基地单刻 >16.67ms 掉帧后全场不可恢复慢动作 | `modmain.lua:74/130-134/137-165`（无 MSPT 监控/无回落）、`ApplySimTickRate` 无自动降级、超预算只计数 | 底座 2 |
| RC-3 | **混装客户端盲区**：vanilla 或关闭 `AUTO_60HZ_SIM` 的客户端在 60Hz 服仍按 1/30 解释移动/dt → 2× 慢动作；服务端单向广播 `SimTickRate` 且**从不校验 ack** | 客户端 `dst_smooth_highfps/modmain.lua:9400`（AUTO 门控）、`dinput8.cpp:5370+`；服务端 `modmain.lua:158-162`；客户端仓全库检索 `ClientHello/ClientAck/SendModRPCToServer` = 0 命中 | 底座 2 + 4 |
| RC-4 | 客户端换洞/新 Lua VM 强制回落 30Hz（`dinput8.cpp`），服务端仅 join 时发一次 `SimTickRate`，无重发/重握手 → 换洞后 30 vs 服务端 60 | `dinput8.cpp:20811-20825`、客户端 SimPostInit 仅在已有 tag 时激活 | 底座 2 + 4 |
| RC-5 | 输入 RPC 无 urgent micro-flush / RakNet 即时唤醒，移动/攻击只能等下一次周期 NetTick | 旧 `rpc_qos.h` 仅 `SetMasks/Classify`；旧 `HookRpc4Call` 仅改 priority/channel；RakNet 零停顿补丁只作用于服务端出站快照 | 底座 3 |

RC-6（无任何遥测出口，慢动作对运维/客户端完全不可见）= 底座 4。RC-7（Replica 分帧构造）经排查 **RULED-OUT**（仅表现为“实体渐显”，非物理延迟，且 v1.6.0 既有行为）。
注：文档中明确区分 VERIFIED / SUSPECTED / RULED-OUT，未编造任何 AOB/偏移；“换洞是否触发 ms_playerjoined 重发”等列为 SUSPECTED 未验证。

---

## 4. 实跑验证矩阵（全部在本工作区实际执行）

环境：Windows，Zig `0.17.1`（`D:\环境\C++ 编译器\ziglang\zig.exe`），Python 3.12.7 + `pefile 2024.8.26`；live 测试使用本工作区 gitignored `bench_runtime/`（bin64 可执行 + 只读 `data` junction + `base_world_backup`），**未指向主仓库**。

| # | 命令 | 退出码 | 结果摘要 |
|---|---|---|---|
| 1 | `powershell -ExecutionPolicy Bypass -File tools/build_native.ps1` | **0** | `SUCCESS: Built ...\native_plugin\iphlpapi.dll (813568 bytes)`；`-Wall -Wextra` 下 **0 warnings / 0 errors** |
| 2 | C++ 红队编译（Zig c++，`tools/` 内） | **0** | `../tmp/test_redteam_server.exe` 生成 |
| 3 | 运行 `test_redteam_server.exe`（cwd=`tools/`） | **0** | `[PASS] 1..29` 全绿，末行 `ALL 29 SERVER RED-TEAM REGRESSION TESTS PASSED!` |
| 4 | `python tools/test_proxy_passthrough.py` | **0** | 297 导出、`.pdata` SEH、纯 UCRT 导入、非服务端宿主零挂钩 `[PASS]` |
| 5 | `python tools/test_server_lua_v14.py`（真实 headless DS） | **0** | `[SERVER_V14_TEST] 1..12` + `ALL_PASS`；含 modinfo 裸沙箱/12 选项/DNH、`HyperCore_Version()=1.6.0`、FastJson/PushEvent/HasTags、c_hyperstats/c_hyperprof、Blackbox、HW Tier、Replica Pacing、Wagstaff 60Hz 边界、**新增**遥测(sim=30Hz / net=30Hz / EMA≈6ms / P95≈8ms / overload=0)、`Sim60Step` 全矩阵/混装护盾/协议槽 |
| 6 | `python tools/test_perish_savesafety.py`（真实 headless DS） | **0** | `[PERISH_SAFETY_TEST] 1..11` + `ALL_PASS` |
| 7 | `python tools/test_sim60_live.py`（真实 headless DS，3 阶段 30↔60↔30 + 自定义 tick_rate 保留 + 纯原版重载） | **0** | 三阶段全 PASS（详见 §4.1） |
| 8 | 安装器双端共存自测（隔离假目录 `tmp/dryrun_target`，**未对 Steam 执行任何安装**） | **0** | dry-run：只打印计划、磁盘零改动；真实安装：备份旧 DLL + SHA256 校验 + `dinput8.dll` 原样保留、仅更新 `iphlpapi.dll`；`uninstall_server`：回滚成功且客户端 DLL 幸存 |
| 9 | 基线对照（改造前，同一 worktree） | 0/0/1 | build 0；红队 23/23 PASS；`test_server_lua_v14.py` 因**既有版本断言过期**（期望 beta3，实际 beta4）失败 → 属预存在缺陷，已在新套件中修正 |

### 4.1 `test_sim60_live.py`（真实 headless DS，3 阶段）最终结果：**PASS，exit 0**
```
[PHASE1] Stage1A 30Hz boot: GetTickTime=0.033333 native_rate=30 / 1s window real_hz=30.00
[PHASE1] Stage1B 60Hz 2s window: d_ticks=120 sim_dt=2.000s wall_dt=1.971s real_hz=60.87
[PHASE1] Stage1C Restored 30Hz 1s window: d_ticks=30 wall_dt=1.017s real_hz=29.51  -> PHASE1_PASS
[PHASE2] 纯原版 30Hz 重载 Phase1 存档：markers VERIFIED (homesign text / carrot stack=5 pct=0.75 / meat pct=0.4875) -> PHASE2_PASS
[PHASE3] 管理员 cluster.ini tick_rate=30 保留：60Hz 时 U=30(2)，回 30Hz 时 U=30(1) -> PHASE3_PASS
[ALL PASS] R3.1 Live 30->60->30Hz, outsideLoaderLock, lua_close, custom tick_rate=30,
           FastDataDumper safety & pure 30Hz vanilla reload VERIFIED!
```
该套件在本轮集成中先后暴露并推动修复了 4 个真实问题（详见 §4.3），修复后全绿。

### 4.2 额外静态/契约验证
- `HyperCore_SetInputFlushMasks` 8 参 → 64 位掩码打包：红队 test 29 新增**防漂移**源码断言；集成期真实修复了「id 32..63 被写进 `hi`」的传参 bug。
- `modinfo.lua` 裸沙箱：零 `pairs/ipairs/string/table/tostring/math/type` 引用（红队 test 29 + live 阶段 1 双重验证），Lua 5.1 真实解析通过。
- `modmain.lua`：真实 Lua 5.1 解析（`luaL_loadbuffer`）+ 60 断言 mock-DST 功能 harness 全通过（WS3 执行），并由 live 阶段 11/12 在真实 DS Lua VM 中复验。
- 隔离复核：主仓库 `dst_hypercore_server` 工作区**干净**；客户端仓 `dst_fps_unlocker` 仅有本会话开始前（mtime 21:22，早于本试炼 22:01 启动）就已存在的未提交改动，本次未对其做任何写入/git 操作。

### 4.3 集成阶段发现并修复的真实缺陷（均为实跑暴露，不是推测）
1. **弹性 60Hz 会把我们自己的 30Hz 误判为管理员自定义值**（live `test_sim60_live.py` 暴露）：默认 `net_tick_rate_30hz=30` 时开局把 15→30（U=30），随后切 60Hz SimTick 时 `Decide()` 看到 curRate=30 ≠ vanilla 默认，误认为管理员显式配置而**拒绝升级到 U=60** → 60Hz 客户端只能收到 30Hz 快照（慢动作复发）。修复：`net_tick_policy.h` 增加 `State::fast30Applied`「我方管理的 30」标记，只有我方升级出来的 30 才可继续升 60；管理员 `cluster.ini tick_rate=30` 仍严格保留（phase 3 验证 `U=30(2)`）。
2. **同值改写被跳过导致 `ticks_per_snapshot` 陈旧**（phase 3 暴露）：`desiredRate == curRate` 时跳过 `SetNetworkTickRate` 会让引擎快照步长停留在旧 SimTick 的值（管理员 tick_rate=30 + 60Hz 应为 `U=30(2)` 却记录 `U=30(1)`）。修复：Fast30 模式下始终重放 `SetNetworkTickRate`，由引擎按当前 SimTick 重算步长。
3. **测试驱动自身过期**：`test_sim60_live.py` 驱动断言 `HyperCore_Version()=="1.5.0"`（实际 1.6.0）与 60→30 期望 `U=15(2)`（新默认应为快速 `U=30(n)`）均为基线遗留，已更新。
4. **`HyperCore_SetInputFlushMasks` 8 参打包**：初版把 id 32..63 写进 `hi`（仅代表 64..127），`StopWalking(53)`/`StopControl(52)` 一类紧急 RPC 会静默失效；已修正为「每类 `lo32 | argHi<<32` 合成单一 64 位 `lo`」，并加入红队源码防漂移断言。

> 说明：以上 4 项均为本轮**实跑**暴露的真实缺陷（非推测），修复后 `test_sim60_live.py` 三阶段全 PASS、红队 29/29 PASS。
- `git status` 隔离复核：主仓库 `dst_hypercore_server` 工作区 **干净**；客户端仓 `dst_fps_unlocker` 仅有本会话开始前（21:22，早于本试炼 22:01 启动）就已存在的未提交改动，本次未对其做任何写入/git 操作。


---

## 5. 尚未实机游戏内验证的项目（如实清单）

1. **真实玩家客户端联机**：未用 HyperSmooth v2.9 客户端 / 原版客户端 / 混合玩家实际进服验证 60Hz 慢动作消失、护盾降档、`ServerTelemetry` HUD 显示 —— 需要客户端 v2.9 实现 `ClientHello/ClientAck`（客户端仓为只读参考，本次未改动客户端）。
2. **Input Micro-Flush 的端到端体感**：relay 抓取仅在真实 DS PE 上做了静态取证 + 独立机器码编码实测；`SetEvent` 即时唤醒的实际 RTT 改善未做客户端侧网络抓包/延迟基准。
3. **巨型基地/高负载真实压测**：弹性 60Hz 的 3 采样降档、20 采样回升在真实 MSPT 曲线下的表现未做 1000+ 实体基地长跑（live 验证用的是合成样本 + 短时真实遥测）。
4. **长期（>10 分钟）真实负载稳定性**：`test_sim60_live.py` 每阶段约 15~20s，未做数小时长跑；弹性 60Hz 的长期抖动/内存增长与真实 MSPT 曲线未测。
5. **Linux `libhypercore.so`**：按任务要求（Windows 优先）未编译/未改造，Linux 侧仍为原 30Hz 行为。
6. **安装器对真实 Steam 目录的执行**：仅以隔离假目录做了真实写入/回滚验证，未对 `D:\steam\...` 执行安装（红线禁止）。
7. **多洞穴 shard / 跨 shard 迁移**下的 60/30 切换与 RPC 重握手（依赖真实双 shard 环境）。

---

## 6. 回滚 / 隔离说明
- 原生侧：删除 `bin64/iphlpapi.dll` + `dst_hypercore.ini` 即回到纯原版 30Hz；新 ini 键默认值（30/1）可用 `net_tick_rate_30hz=0`、`enable_input_micro_flush=0` 单独关闭。
- Lua 侧：关闭 `opt_sim_60hz` 即完全禁用弹性 60Hz/护盾/遥测广播；9 个既有选项行为不变；卸载 DLL 后所有新原生调用被 `type()==function` 守卫静默跳过（live 阶段 12 的 `c_hyper60/c_hyperstats` pcall 验证覆盖原生缺失路径）。
- 测试 runtime、临时构建产物、临时契约文件均位于 gitignored `bench_runtime/` 或已清理的 `tmp/`；交付 `git status` 仅包含预期源码/文档改动。
