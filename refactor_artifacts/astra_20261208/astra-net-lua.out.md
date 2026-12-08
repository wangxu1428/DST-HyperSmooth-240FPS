**结论：RM3 接收耗时是当前最大卡顿来源；源码只测量 RM3 收包，没有安全的分包或延迟处理实现。**以下是只读审查结果；没有找到用户提到的 `client_log.txt`，垃圾 Mod 噪音部分依据给出的遥测提出施工建议，不代表已核验日志样本。

### P0：RM3 卡死与协议边界

- [dinput8.cpp:16952](/C:/Users/Administrator/.gemini/antigravity/scratch/dst_fps_unlocker/native_plugin/dinput8.cpp:16952) 的 `HookRm3Rx` 计时后立即调用原始接收函数；[dinput8.cpp:17030](/C:/Users/Administrator/.gemini/antigravity/scratch/dst_fps_unlocker/native_plugin/dinput8.cpp:17030)–[17067](/C:/Users/Administrator/.gemini/antigravity/scratch/dst_fps_unlocker/native_plugin/dinput8.cpp:17067) 只替换 vtable 槽以观测耗时；源码没有 RM3 延迟、分片或实体创建限流。日志显示约 **1486ms 落在单次 RM3 Rx**，而 `rmUp`、RPC 接近零，说明瓶颈在接收处理链。450KB 可能触发同步解包、实体状态应用和关联回调；但 `0x87` 的协议含义、具体耗时函数，需要 Klei 协议符号或逐层采样才能确认。
- **可做：**P0 加 RM3 Rx 内部只读分段计时，按解码、实体创建/查找、组件状态应用、Lua 回调统计耗时与对象数；客户端预热已知 prefab/资源可试验，需确认确实命中加载路径。
- **禁止直接做：**把单个 RM3 包拆帧处理、跨帧延迟应用，可能破坏可靠有序数据、实体引用依赖及同步时序；按 packet ID 或 payload 去重会误删合法状态更新。现有 QoS 是发送侧 RPC4 调优，[dinput8.cpp:17331](/C:/Users/Administrator/.gemini/antigravity/scratch/dst_fps_unlocker/native_plugin/dinput8.cpp:17331)–[17348](/C:/Users/Administrator/.gemini/antigravity/scratch/dst_fps_unlocker/native_plugin/dinput8.cpp:17348)，不能削减 RM3 收包耗时。

### P1：Lua/UI 热点，追求 5–10 倍降耗

- [modmain.lua:9148](/C:/Users/Administrator/.gemini/antigravity/scratch/dst_fps_unlocker/workshop_mod/dst_smooth_highfps/modmain.lua:9148)–[9229](/C:/Users/Administrator/.gemini/antigravity/scratch/dst_fps_unlocker/workshop_mod/dst_smooth_highfps/modmain.lua:9229) 是配方评估；[9169](/C:/Users/Administrator/.gemini/antigravity/scratch/dst_fps_unlocker/workshop_mod/dst_smooth_highfps/modmain.lua:9169) 每个配方调用 `builder:KnowsRecipe`，已知配方还可能在 [9204](/C:/Users/Administrator/.gemini/antigravity/scratch/dst_fps_unlocker/workshop_mod/dst_smooth_highfps/modmain.lua:9204) 再查一次，并在 [9203](/C:/Users/Administrator/.gemini/antigravity/scratch/dst_fps_unlocker/workshop_mod/dst_smooth_highfps/modmain.lua:9203) 做材料检查。它是遥测指向的高成本链路，但不能据采样行号断言单个调用本身是唯一根因。
- 现有关闭菜单分片在 [modmain.lua:9262](/C:/Users/Administrator/.gemini/antigravity/scratch/dst_fps_unlocker/workshop_mod/dst_smooth_highfps/modmain.lua:9262)–[9345](/C:/Users/Administrator/.gemini/antigravity/scratch/dst_fps_unlocker/workshop_mod/dst_smooth_highfps/modmain.lua:9345)，每帧预算约 0.8ms、上限 24 配方（[9431](/C:/Users/Administrator/.gemini/antigravity/scratch/dst_fps_unlocker/workshop_mod/dst_smooth_highfps/modmain.lua:9431)–[9435](/C:/Users/Administrator/.gemini/antigravity/scratch/dst_fps_unlocker/workshop_mod/dst_smooth_highfps/modmain.lua:9435)）；但单配方可能超预算，打开菜单仍会同步全量重建（[9484](/C:/Users/Administrator/.gemini/antigravity/scratch/dst_fps_unlocker/workshop_mod/dst_smooth_highfps/modmain.lua:9484)–[9516](/C:/Users/Administrator/.gemini/antigravity/scratch/dst_fps_unlocker/workshop_mod/dst_smooth_highfps/modmain.lua:9516)）。
- SOL 施工：按 rebuild generation 缓存纯 recipe/tech 判定及 pinned 列表；在物品/科技变化时失效。将打开菜单也改为渐进准备视图，优先可见配方，保留按需 `HsEnsureSingleRecipeFresh`（[9354](/C:/Users/Administrator/.gemini/antigravity/scratch/dst_fps_unlocker/workshop_mod/dst_smooth_highfps/modmain.lua:9354)）。背包材料数只在单次切片内缓存，避免跨帧陈旧。5–10x 是目标，需实测配方量、事件频率与命中率。
- `ui=3.1ms`、`wLua=3.96ms` 的遥测不能直接归因到某个 Mod。源码已延迟隐藏制作 UI 刷新（[9521](/C:/Users/Administrator/.gemini/antigravity/scratch/dst_fps_unlocker/workshop_mod/dst_smooth_highfps/modmain.lua:9521)–[9548](/C:/Users/Administrator/.gemini/antigravity/scratch/dst_fps_unlocker/workshop_mod/dst_smooth_highfps/modmain.lua:9548)）。若 `c_hsprof` 正在运行，其每 2000 指令调用 `getinfo`、拼接键并分类计数（[10967](/C:/Users/Administrator/.gemini/antigravity/scratch/dst_fps_unlocker/workshop_mod/dst_smooth_highfps/modmain.lua:10967)–[10983](/C:/Users/Administrator/.gemini/antigravity/scratch/dst_fps_unlocker/workshop_mod/dst_smooth_highfps/modmain.lua:10983)），先关闭 profiler 重测基线；UI 成本需用 CacheRenderUI/Widget 刷新计数定位，不能靠全局跳过 OnUpdate 降频。

### P1：GC 尖峰与垃圾 Mod 防护

- GC 钩子在 [dinput8.cpp:4306](/C:/Users/Administrator/.gemini/antigravity/scratch/dst_fps_unlocker/native_plugin/dinput8.cpp:4306)–[4410](/C:/Users/Administrator/.gemini/antigravity/scratch/dst_fps_unlocker/native_plugin/dinput8.cpp:4410)：阈值超限才执行全量 GC（[4344](/C:/Users/Administrator/.gemini/antigravity/scratch/dst_fps_unlocker/native_plugin/dinput8.cpp:4344)–[4354](/C:/Users/Administrator/.gemini/antigravity/scratch/dst_fps_unlocker/native_plugin/dinput8.cpp:4354)），否则运行限时 `LUA_GCSTEP`。本次 `422196KB < 1287163KB` 且 `full=0`，**不是紧急全量 GC 分支**；12ms 是增量 step 超预算，预算是软限制，单个不可中断阶段/终结器也可能越时。988MB 堆是堆规模信号，不能单凭该值证明泄漏。
- 施工：统计 `GCSTEP` 与全量回收各自耗时、回收量、连续 step 进度及 finalizer；取消“阈值超限立即全量回收”的单一急救路径，改为持续增量步进、按回收债务调整小步预算，并设低频硬上限；不可越过 Lua VM 线程边界执行 GC。
- 防护罩分三层：针对 `Could not find anim build idle` 按 Mod ID/资源键做诊断聚合与冷却显示；针对 `CURL 127.0.0.1:28910` 对已识别的固定无效目标做网络策略拦截并限速告警；针对 UI 高频重建用刷新合并/脏标记、每帧预算与计数器。FMOD 错误来自引擎音频日志，Lua `print` 限流不能可靠拦截；不要静默丢弃所有引擎错误。优先提供客户端按 Mod ID 隔离/禁用建议与统计，不要全局吞日志或拦截任意 Mod 网络调用。

=== SUMMARY_START ===
1. P0：RM3 Rx 单次耗时 1486ms；现有 C++ Hook 只测量并调用原函数。
2. `0x87` 语义和耗时子阶段未由本源码证明，需协议符号/分段采样。
3. RM3 拆包跨帧、去重有可靠有序协议和实体依赖风险；QoS 不作用于 RM3 接收。
4. P1：配方热链为 `KnowsRecipe`、`CanLearn`、`HasIngredients` 重复查询。
5. generation 缓存纯 recipe/tech 结果；背包缓存限定单切片；打开 UI 改渐进呈现。
6. 当前 UI 已有隐藏刷新延迟；profiler 开启时自身采样也有开销。
7. P1：本次 GC 未触发 full；增量 step 超预算，查不可中断阶段/终结器及回收债务。
8. 把 GC 急救改为连续小步、按债务调度，并分别观测 full/step。
9. 日志按 Mod/资源聚合冷却；固定无效 CURL 目标限速，保留错误可见性。
10. 高频 UI 重建合并请求并计数；FMOD 需引擎层定位，不能靠 Lua print 消音。
11. 验收：RM3 分段耗时/对象数、recipe 菜单开关 P95、GC 最大步耗时和回收量。
=== SUMMARY_END ===
