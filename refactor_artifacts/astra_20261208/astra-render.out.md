## 结论先行

源码可证实：阴影复用被配置门槛和逐帧 `windTime` 精确比较挡住；sprite/UI 合批当前由 `enable_sprite_batch=0` 直接关闭。4GB 上传、shader 回退和 512ms hitch **不能据现有遥测认定为同一根因**；DINPUT8 偏移尚未映射到具体函数。

### P0｜阴影重建：修复缓存复用门槛

- `shReb=100%` 的计数是每帧 `BeganWriteThisFrame()` 都记为 rebuild，见 [dinput8.cpp:12265-12271](C:\Users\Administrator\.gemini\antigravity\scratch\dst_fps_unlocker\native_plugin\dinput8.cpp:12265)；该日志格式在 [dinput8.cpp:22671-22686](C:\Users\Administrator\.gemini\antigravity\scratch\dst_fps_unlocker\native_plugin\dinput8.cpp:22671)。每帧 16,702 draws 与 `shUnb(draws=16702,def=16702)` 表明重建时阴影镜像仍大量走 unbatched 路径。
- **第一处确定性门槛：**虽然 240Hz 且合批关闭时调度器把最小 stride 提到 2，见 [dinput8.cpp:15928-15942](C:\Users\Administrator\.gemini\antigravity\scratch\dst_fps_unlocker\native_plugin\dinput8.cpp:15928)，但 [world_shadow_engine.h:2518-2523](C:\Users\Administrator\.gemini\antigravity\scratch\dst_fps_unlocker\native_plugin\world_shadow_engine.h:2518) 只在 `allowSilentQualityDegrade=true` 时接受 `temporalStride`；该字段默认 false，且未见配置赋值（声明见 [world_shadow_engine.h:177-182](C:\Users\Administrator\.gemini\antigravity\scratch\dst_fps_unlocker\native_plugin\world_shadow_engine.h:177)）。因此调度给出的 stride 在缓存比较处被强制成 1。
- **第二处高概率逐帧失效：**快照记录 `windTime`，见 [world_shadow_engine.h:2478-2505](C:\Users\Administrator\.gemini\antigravity\scratch\dst_fps_unlocker\native_plugin\world_shadow_engine.h:2478)；比较使用精确 `!=`，见 [world_shadow_engine.h:2566-2567](C:\Users\Administrator\.gemini\antigravity\scratch\dst_fps_unlocker\native_plugin\world_shadow_engine.h:2566)。动画时间逐帧变化时，即使其余场景稳定，缓存也会失效。具体服务器上该值是否逐帧变化，需对照运行时值确认。
- **SOL 施工：**将“允许时间复用”与 `allowSilentQualityDegrade`（降分辨率/降采样的质量策略）解耦；保留相机、分辨率、太阳、点光源等失效条件，另将风动画失效改为受控量化步长/风场版本号，避免比较逐帧时钟。**收益预期：**缓存稳定的帧可跳过阴影 FBO 清空和镜像绘制；stride=2/3 理想情况下阴影重建频率约降至 1/2 或 1/3。仅当缓存通过条件的帧占比高，才能接近 5–10×减少阴影绘制；这是目标，不是日志可保证的收益。

### P0｜合批：先解除总开关，再按拒绝原因扩覆盖

- 现场 `enable_sprite_batch=0` 与源码默认一致：schema 迁移写入 0、首次读取默认也是 0，见 [dinput8.cpp:22037-22050](C:\Users\Administrator\.gemini\antigravity\scratch\dst_fps_unlocker\native_plugin\dinput8.cpp:22037) 和 [dinput8.cpp:22062-22067](C:\Users\Administrator\.gemini\antigravity\scratch\dst_fps_unlocker\native_plugin\dinput8.cpp:22062)。因此 `sbatch=0` 首因是配置关闭，不能归因于 Mod 服自动禁用。
- Sprite 与 UI 共用此开关；启用还要求 hook 前置条件、IAT hook 全成功，否则 fail-closed 并清除 active，见 [dinput8.cpp:18080-18113](C:\Users\Administrator\.gemini\antigravity\scratch\dst_fps_unlocker\native_plugin\dinput8.cpp:18080)。UI `want` 也直接依赖相同 active/配置值，见 [dinput8.cpp:11431-11438](C:\Users\Administrator\.gemini\antigravity\scratch\dst_fps_unlocker\native_plugin\dinput8.cpp:11431)。
- **施工顺序：**配置 `enable_sprite_batch=1`；核对启动 `[PERF][SBATCH] ... active=1`，再用已有的 reject/flush 分类定位未合批原因。动画批处理资格受 shader、attrib、矩阵、纹理等条件约束（[sprite_batcher.h:3255-3298](C:\Users\Administrator\.gemini\antigravity\scratch\dst_fps_unlocker\native_plugin\sprite_batcher.h:3255)）；UI 对不支持的 shader/state 会安全回退 vanilla（[ui_batcher.h:17-20](C:\Users\Administrator\.gemini\antigravity\scratch\dst_fps_unlocker\native_plugin\ui_batcher.h:17)）。先为现场占比最高的 Mod shader variant 增补匹配模板/分类，不要普遍放宽 fail-closed。目标 5–10× draw reduction 必须按 eligible draws 占比验收，不能保证覆盖任意 Mod shader。
- `klei_render_fastpath` 优化 uniform 检查和资源池锁，但 draw 仍经原 GL dispatch；它不合并 draw，见 [klei_render_fastpath.h:9-26](C:\Users\Administrator\.gemini\antigravity\scratch\dst_fps_unlocker\native_plugin\klei_render_fastpath.h:9) 与 [klei_render_fastpath.h:34-37](C:\Users\Administrator\.gemini\antigravity\scratch\dst_fps_unlocker\native_plugin\klei_render_fastpath.h:34)。

### P1｜PBO、shader revert、512ms hitch：补因果证据再改路径

- `pbo=(act=1 up=15725 4011.3MB …)` 的 4GB 是累计上传字节计数，不是显存驻留量，字段见 [pbo_tex_ring.h:114-123](C:\Users\Administrator\.gemini\antigravity\scratch\dst_fps_unlocker\native_plugin\pbo_tex_ring.h:114)。若来自 `[PBO_TOP]`，它统计的是 10 秒窗口的成功上传（[dinput8.cpp:14315-14322](C:\Users\Administrator\.gemini\antigravity\scratch\dst_fps_unlocker\native_plugin\dinput8.cpp:14315)、[dinput8.cpp:14344-14359](C:\Users\Administrator\.gemini\antigravity\scratch\dst_fps_unlocker\native_plugin\dinput8.cpp:14344)）。Ring 对成功上传同步 `memcpy` 全 payload（[pbo_tex_ring.h:377-380](C:\Users\Administrator\.gemini\antigravity\scratch\dst_fps_unlocker\native_plugin\pbo_tex_ring.h:377)）；溢出/满槽则零等待回退原上传（[pbo_tex_ring.h:315-375](C:\Users\Administrator\.gemini\antigravity\scratch\dst_fps_unlocker\native_plugin\pbo_tex_ring.h:315)）。先以同场景关闭 `enable_pbo_tex_ring` 做 A/B 归因；P1 给成功和回退都记录字节、尺寸/格式、耗时、线程与 hitch 时间戳，再做大上传阈值/预算门控。不要把 4GB 直接当作 512ms 根因。
- `prelink_pair_or_version_mismatch` 是保护性回退条件：注入 shader 对缺少 VS/FS 配对，或附着 shader 版本号不一致都会触发，见 [dinput8.cpp:14715-14753](C:\Users\Administrator\.gemini\antigravity\scratch\dst_fps_unlocker\native_plugin\dinput8.cpp:14715)。它不等同于 link 失败；回退日志说明使用 `baseSafe` 或 `rawOriginal`，见 [dinput8.cpp:14709-14710](C:\Users\Administrator\.gemini\antigravity\scratch\dst_fps_unlocker\native_plugin\dinput8.cpp:14709)。46/10 不能说明触发分支。加 reason bitmask、attached stage/role/version、注入状态和 baseSafe 编译结果，再修实际不配对来源或误判。
- `HITCH_STACK` 采样主线程与 RenderThread 的 RIP，并记录当时 elapsed/phase，见 [dinput8.cpp:4935-4997](C:\Users\Administrator\.gemini\antigravity\scratch\dst_fps_unlocker\native_plugin\dinput8.cpp:4935)。512ms 是取样时已过去的卡顿时长，不是 `DINPUT8.dll+0xFE4EC` 函数自身耗时；返回地址扫描也不是可靠 unwind。需用与该次运行完全匹配的 DLL/PDB 符号化 RIP，并按时间戳关联 PBO/GL/shader 区间。当前证据不足以断言 DINPUT8 地址命中某个源码函数，或与 4GB 上传、shader 回退存在因果关系。

=== SUMMARY_START ===
1. 阴影复用被 `allowSilentQualityDegrade=false` 门槛禁止；逐帧 `windTime !=` 又可能持续使缓存失效。
2. SOL：拆分 temporal reuse 与质量降级开关；风失效改量化/版本；保留相机与光照失效条件。
3. stride=2/3 的理想重建频率降至 1/2、1/3；接近 5–10×需稳定场景实测。
4. `sbatch/uibatch=0` 首因是 ini 配置为 0；合批 hook 失败也会 fail-closed。
5. 先设 `enable_sprite_batch=1` 并核对 `active=1`，按 Mod shader 拒绝和 flush 原因扩模板。
6. Klei fastpath 省 CPU 锁/查找，不合并 draw。
7. 4GB PBO 是累计或 10 秒成功上传统计，不等于显存占用，也不能证明 hitch 因果。
8. PBO 增加上传耗时/回退归因；同场景关闭开关 A/B 后再做大小/预算门控。
9. shader 10 revert 可能来自 stage 配对/版本保护；增加 reason/stage/version 诊断后修源头。
10. `DINPUT8.dll+0xFE4EC` 尚未符号化；elapsed=512ms 不代表该函数独占耗时 512ms。
=== SUMMARY_END ===
