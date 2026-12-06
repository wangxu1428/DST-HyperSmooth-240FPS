# 阶段 1：领域不变量提炼与形式化猎杀（`phase1_invariants.md`）

> 协议版本：Speed-of-Light Refactoring Protocol V2.2
> 目标仓库：`C:\Users\Administrator\.gemini\antigravity\scratch\dst_fps_unlocker`（分支 `studio-edition`，HEAD `d621ffbb1df30a34a8b322633c0893d566173fdb` + 工作区未提交阴影/GI 基线）
> 作用域防火墙：严格锁定两个独立 `≤ 500 SLOC` 核心状态机（Core A + Core B）；外围零损外科手术（`modmain.lua` 240Hz 点光池化、`dxgi_flip_present.h` 减少每帧同步 `glGetIntegerv`）跳过阶段 1 与三方对拍。

---

## 1. 任务边界与四变量锁定

| 变量 | 核心 A：RTSS 级帧 Pacer 内核 | 核心 B：6 槽零等待 PBO 纹理上传环 |
|---|---|---|
| `TARGET_MODULE_PATH` | `native_plugin/frame_pacer_core.h`（从 `native_plugin/dinput8.cpp:L4951-L5097` 抽离的纯粹可测核心，~150 SLOC） | `native_plugin/pbo_tex_ring.h`（`hs_pbo_tex::PersistentPboTexRing`，~390 SLOC）及 `dinput8.cpp:L14091-L14136` 接入点 |
| `PUBLIC_API_ENTRY` | `HookFrameLimiterWait(FrameLimiterObj*, uint8_t)` / `HookSetTargetFrameTime(void*, float)` + 抽离后的纯状态机入口 `hs_pacer::StepDeadline` / `hs_pacer::UpdateSpinMargin` | `PersistentPboTexRing::TryUploadTexImage2D`、`TryUploadCompressedTexImage2D`、`OnEndFrame`、`ResetContext`（携带显式 `UnpackState` 契约） |
| `BENCHMARK_CMD` | `tests/oracle_pbt/test_pacer_pbo_oracle.exe --mode diff3` + `tools/test_redteam_client.exe`（含 240Hz Pacer 1% Low/P99 断言） | `tests/oracle_pbt/test_pacer_pbo_oracle.exe --mode diff3` + `tools/test_world_shadow_gpu.exe`（真机 RTX 4060 GL/ANGLE 回归） |
| `INCIDENT_SOURCES` | 本仓库 `git log`（`d621ffb`, `35ac55f`, `7da6a96`, `1ff9e60`, `b735760`）+ `docs/V4_0_ARCHITECTURE_ROADMAP.md`；外部 Issue/PR 记为 `UNAVAILABLE` | 本仓库 `git log`（`35ac55f`, `d647189`, `a67d47c`, `0d666c1`, `18d6cb6`）+ `docs/V4_0_ARCHITECTURE_ROADMAP.md`；外部 Issue/PR 记为 `UNAVAILABLE` |

---

## 2. 显式契约假设（已获方案 1 门禁授权）

1. **A1（周期与关闭态）**：当有效目标帧率 `fps > 0`（对应 `0.0005s < targetSec < 0.5s`）时，周期 `T = round(targetSec * qpcFreq) >= 1`；当 `fps == 0` 或 `targetSec` 越界时，Pacer 零等待并清空 `nextDeadlineQpc = 0`。
2. **A2（单死线与无赶帧突发）**：每逻辑帧有且仅有一个目标 `deadline`；当 `now >= candidate`（慢帧/掉帧/VSync 阻塞）时，直接 rebase 至 `now`，严禁连续零间隔赶帧突发。
3. **A3（零新增输入延迟）**：Pacer 仅在当前帧工作结束后消耗空闲裕量，不新增渲染队列缓冲帧，不延迟输入读取。
4. **A4（ANGLE GPU 排空保守保留）**：`g_optLowLatencyGpuSync` 的 ANGLE `glFinish` 路径默认保持现有语义，仅在实机黑盒证据证实导致越界后再作专项评估，本轮不盲删。
5. **B1（GL Unpack 准入契约）**：`PersistentPboTexRing` 仅当 `boundUnpackPbo == 0`（确认源指针为 CPU 内存地址而非显存偏移）、`rowLength == 0 && skipRows == 0 && skipPixels == 0`（对非压缩上传）且 `alignment ∈ {1, 2, 4, 8}` 时允许接管；其余任何不确定状态必须零副作用返回 `false` 透传原 GL 调用。
6. **B2（宿主 GL 状态守恒）**：无论快路径成功或失败，返回后调用方可见的 `GL_PIXEL_UNPACK_BUFFER` 绑定与原路径 100% 等价，纹理像素字节 100% 逐字节一致。
7. **B3（零等待与在途内存安全）**：fence 轮询严格非阻塞（`flags = 0, timeout = 0`）；6 个槽全部未 signaled 时立即 fail-closed 返回 `false`，严禁覆盖在途 DMA 内存或阻塞 CPU。

---

## 3. 形式化不变量清单

### 核心 A：Frame Pacer (`I-P1` ~ `I-P6`)
- **`I-P1`（死线下界 / 非回溯性）**：对任意合法输入（`period >= 1`, `base <= now`, `previous >= 0`），更新后的 `deadline` 恒满足 `deadline >= now`（严禁夹取落入过去时间）。
- **`I-P2`（死线上界 / 防旧周期挂死）**：更新后的 `deadline` 恒满足 `deadline <= now + period`（切换更高帧率或暂停恢复时，最多等待 1 个新周期）。
- **`I-P3`（稳态零漂移）**：当 `previous > 0` 且 `now < previous + period <= now + period + (period >> 2)` 时，严格保持 `deadline == previous + period`（RTSS 绝对网格零累积误差）。
- **`I-P4`（慢帧单次重锚）**：当 `now >= candidate` 时，精确输出 `deadline == now`，`rem == 0`，不累积欠债帧。
- **`I-P5`（睡眠门限与自校准有界）**：粗睡眠仅在 `remUs > spinMarginUs + 450.0` 且 `wantSleepUs >= 450.0` 时触发；`spinMarginUs` 恒被约束在 `[500.0, 1950.0]`。
- **`I-P6`（关闭态幂等复位）**：`fps == 0` 或非法 `targetSec` 恒输出 `wait = false, nextDeadlineQpc = 0`。

### 核心 B：PersistentPboTexRing (`I-B1` ~ `I-B7`)
- **`I-B1`（Unpack PBO 安全边界）**：若 `unpack.boundUnpackPbo != 0`，`TryUploadTexImage2D` 与 `TryUploadCompressedTexImage2D` 恒返回 `false`，零 `memcpy`、零 `glBindBuffer` 写入，宿主绑定保持原值。
- **`I-B2`（非默认像素存储安全边界）**：对非压缩 `TryUploadTexImage2D`，若 `rowLength != 0 || skipRows != 0 || skipPixels != 0` 或 `alignment ∉ {1,2,4,8}`，恒返回 `false` 透传原调用。
- **`I-B3`（槽位互斥守恒）**：任意时刻对 `s ∈ [0, 5]`，若 `fence[s]` 处于 `IN_FLIGHT`（未 signaled），绝不向槽 `s` 对应映射区间 `[s*slotBytes, (s+1)*slotBytes)` 写入 1 字节。
- **`I-B4`（非阻塞零等待）**：任意上传调用最多轮询 `glClientWaitSync(..., 0, 0)`，绝不传入 `GL_SYNC_FLUSH_COMMANDS_BIT` 或 `timeout > 0`；全部 6 槽在途时必返回 `false`。
- **`I-B5`（帧内溢出先插栅栏再切换）**：当当前槽剩余空间不足且 `frameTouched == true` 发生 mid-frame spill 时，必先对旧槽插入非空 fence，再切换至已 free 的候选槽；若 fence 创建失败或无空闲槽，必返回 `false`。
- **`I-B6`（对齐与越界安全）**：写入区间 `[baseOff, baseOff + bytes)` 必满足 `baseOff % 256 == 0` 且 `(baseOff % slotBytes) + bytes <= slotBytes`，且最终送入 GL 的偏移与映射区拷贝字节逐字节一致。
- **`I-B7`（宿主绑定守恒）**：快路径返回 `true` 时，完成上传后 `GL_PIXEL_UNPACK_BUFFER` 必恢复为 `0`（进入前已由 `I-B1` 保证为 `0`）；返回 `false` 时绝不篡改调用方原有绑定。

---

## 4. 阶段 1 有界穷举验证脚本与已捕获反例

本机无重型外部求解器（Z3/Alloy/TLA+），按协议自动降级为原生 Python 3 零依赖有界状态空间穷举脚本：
- 验证脚本：[verify_phase1_invariants.py](file:///C:/Users/Administrator/.gemini/antigravity/scratch/dst_fps_unlocker/tests/oracle_pbt/verify_phase1_invariants.py)

已形式化捕获的旧实现最小反例（将纳入阶段 2 `phase2_approved_diffs.md` 裁决清单）：
1. **`CE-P1 (PAST_DEADLINE)`**：输入 `period=100, now=10000, base=5000, previous=20000`（慢帧叠加高帧率切换）→ 旧公式 `min(base+period, now+period) = 5100 < now(10000)`，违反 **`I-P1`**；参考模型夹取至 `max(now, min(base+period, now+period)) = 10000`，全部满足 `I-P1..I-P4`。
2. **`CE-B1 (UNPACK_PBO_DEREF)`**：输入 `boundUnpackPbo=7, pixels=0x0000000000000100`（合法 GL offset）→ 旧实现直接 `memcpy` 把 offset 当 CPU 指针解引用且覆盖解包绑定为 `0`，违反 **`I-B1` / `I-B7`**。
3. **`CE-B2 (NONDEFAULT_UNPACK_LAYOUT)`**：输入 `boundUnpackPbo=0, rowLength=512, width=128, height=128` → 旧实现按紧密 `128*128*4` 拷贝，错读行步长导致花屏/越界读，违反 **`I-B2`**。
