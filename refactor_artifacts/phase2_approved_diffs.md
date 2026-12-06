# 阶段 2：已核准旧缺陷差异与只读基线门禁单（`phase2_approved_diffs.md`）

> **审批状态**：已由人类（老大）在 2026-12-06 选择方案 1 正式核准。
> **阶段 3–4 交接铁律**：以下 3 项为**唯一允许**新内核与旧基线产生行为分歧的清单；其余所有路径须 100% 等价，零静默漂移、零画质降级、零新增输入延迟。

---

## 1. 冻结基线与硬件探针基线

- **Git HEAD**：`d621ffbb1df30a34a8b322633c0893d566173fdb`（分支 `studio-edition`，含工作区已验收的阴影算法重写与 GI/批处理改动）
- **旧实现只读快照**：
  - `tests/oracle_pbt/baseline_old_pacer.h`（取自 `native_plugin/dinput8.cpp:L4959-L5087`）
  - `tests/oracle_pbt/baseline_old_pbo_tex_ring.h`（取自 `native_plugin/pbo_tex_ring.h:L1-L388`）
- **实测本机硬件探针（`refactor_artifacts/hw_probe.py`）**：
  - OS：`Windows-10-10.0.19045-SP0`
  - QPC：`10,000,000 Hz`（`0.1 μs/tick`）
  - CPU：`12th Gen Intel(R) Core(TM) i7-12700KF`（12C / 20T，L2 2MB/core-cluster，L3 25MB）
  - RAM：`32 GB DDR4-3200`（2×16 GB 双通道，理论带宽 ~51.2 GB/s）
  - GPU：`NVIDIA GeForce RTX 4060`（驱动 `32.0.16.1088` / 610.88，主屏 `2560×1440 @ 240 Hz`，单帧硬预算 `4.167 ms`）
- **历史伤疤（本仓库真实 `git log`）**：
  - `d621ffb`：Option C 走位/镜头阻尼与 1% Low 修复、本地 60Hz
  - `649def6` / `7bca0f7` / `a67d47c` / `d647189` / `35ac55f`：PBO 纹理环、状态缓存与 ID 池因边界/驱动兼容性多次默认关闭与加固
  - `1ff9e60` / `b735760`：RTSS 帧 Pacer 与反卡顿 GC Pacer 演进
  - 外部 Issue/PR 源：`UNAVAILABLE`
- **基线测试实测下限（阶段 4 防空跑门限）**：
  - `tests/oracle_pbt/verify_phase1_invariants.py`：`Core A = 15,606` 态、`Core B = 6,144 + 3,456 = 9,600` 态（总 `25,206` 态）
  - `tests/oracle_pbt/test_pacer_pbo_oracle_precheck.exe`：`Core A` 7 个 Golden Vectors + `10,000` PBT 步（旧实现复现 `145` 次 `DIFF-P1`、`0` 意外分歧）；`Core B` 4 个 Golden Vectors + `10,000` PBT 步（旧实现复现 `470` 次 `DIFF-B1`、`578` 次 `DIFF-B2`、`0` 意外分歧）
  - `tools/test_redteam_client.exe`（单跑无并发编译抢核）：`49/49 PASS`（`RTSS 240Hz Pacer: avg=240.0 FPS, 1%Low=201.2 FPS, P99=4.45ms, jitter=0.051ms, cpu=21.9%`）

---

## 2. 已核准行为差异清单（Approved Diffs）

| ID | 所属核心 | 旧实现行为（暗病） | 核准新内核行为（匹配参考模型） | 玩家体验影响 |
|---|---|---|---|---|
| **`DIFF-P1`** | Core A (`Frame Pacer`) | 当 `nextDeadlineQpc - nowQpc > 1.25 * T` 且当帧偏慢（`baseStart + T < nowQpc`）时，`min(baseStart+T, nowQpc+T)` 将 deadline 夹取至 `< nowQpc`（过去时间） | 夹取至 `std::clamp(baseStart + T, nowQpc, nowQpc + T)`，保证 `deadline >= nowQpc`（满足 `I-P1` 与 `I-P2`） | 消除切帧率/恢复暂停瞬间的异常零等待抖动；零额外延迟 |
| **`DIFF-B1`** | Core B (`PersistentPboTexRing`) | 未检查调用方是否已绑定 `GL_PIXEL_UNPACK_BUFFER`；直接把可能为显存 offset 的指针 `memcpy` 并在结束后强制绑 `0` 破坏宿主绑定 | 显式传入 `UnpackState`；若 `boundUnpackPbo != 0`，零副作用返回 `false` 透传原 GL 调用并保留原绑定（满足 `I-B1` 与 `I-B7`） | 彻底消除第三方/扩展使用 unpack PBO 时的崩溃与状态泄漏；零画质差异 |
| **`DIFF-B2`** | Core B (`PersistentPboTexRing`) | 非压缩上传未检查 `GL_UNPACK_ROW_LENGTH / SKIP_ROWS / SKIP_PIXELS` 及合法 `ALIGNMENT ∈ {1,2,4,8}`，按紧密块盲拷贝 | 若任意子矩形解包参数非 0 或对齐非法，零副作用返回 `false` 透传原 GL 调用（满足 `I-B2`） | 消除非默认像素布局上传花屏/越界读风险；零画质差异 |

---

## 3. 明确禁止改动 / 外围零损外科手术边界

1. **禁止盲删 `ANGLE glFinish`**：`HookFrameLimiterWait` 中 `g_optLowLatencyGpuSync` 的 ANGLE 排空逻辑默认保持现状（不列入 Approved Diffs）。
2. **严禁触碰刚重写的阴影与 GI 视觉算法**：`world_shadow_engine.h` / `world_gi_engine.h` / `dinput8.cpp` 中阴影投影着色器与 dapple 逻辑不得退化，`tools/test_world_shadow_gpu.exe` 须 15/15 全过。
3. **外围零损外科手术范围（跳过三方对拍，须跑全套现有回归）**：
   - `workshop_mod/dst_smooth_highfps/modmain.lua`：`PushHd2dEnvToNative`（`L2775-L2860`）中的 `send_pts` 与点光条目表改为文件级固定预分配 3 槽复用池，消除 240Hz 下每秒最高 960 次临时表分配，保持点光数量、顺序、半径、能量与原生传参 100% 比特等价。
   - `native_plugin/dxgi_flip_present.h`：在调用方已明确提供可信 FBO/Scissor 缓存状态时允许走零 `glGetIntegerv` 快路径（默认回退保留原 `glGetIntegerv` 查询薄 Shim 以防 Steam Overlay/外部插件篡改，符合隐式依赖熔断规则）。
4. **隔离运行注意**：`tools/test_redteam_client.py:L22-L24` 会删除 `native_plugin/dst_fps_plugin.log` 与 `native_plugin/dst_fps.ini`，执行前务必确认无未备份配置。
