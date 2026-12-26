# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| N-01 | d0 | note | D-02 第4条（Windows 只读编辑器 Ctrl+A/Ctrl+C 协同） | platforms/windows/prism_windows_host.cpp:563-579 的 prism_windows_host_should_route_standard_edit_shortcut 当前仅检查 ist.has_focused_editor != 0，而 Q-01 已对 read_only 编辑器将该字段收口为 0；M-01 须同步更新该函数使 Ctrl+A/Ctrl+C 在 has_focused_editor \|\| has_focused_readonly_editor 时绕过 HACCEL，并在 test_windows_host.cpp 覆盖带 Edit HACCEL 场景 | note | |
| N-02 | d0 | note | D-03 第4条（app_wake_source_perform 忙态延后与 pump_once 排空） | 若 prism_macos_app_is_busy(app) != 0 时在 app_wake_source_perform 内立即重新 CFRunLoopSourceSignal + WakeUp，嵌套 RunLoop 场景可能高频重入自旋，建议退出忙态后再补 signal 或走非阻塞主队列延后；同时确保 prism_macos_app_pump_once 也于安全点执行 external_drain 有界快照 | note | |
| N-03 | d0 | note | D-04 第2条（try_handle_key_equivalent 与 performKeyEquivalent/keyDown 去重及延迟同步） | PrismHostWindow performKeyEquivalent: 先调 PrismHostView 再调子视图 ExternalView；若 try_handle_key_equivalent 命中既有 key_equiv_dedup 时直接清空去重记录，后续 keyDown: 冒泡会失去抑制而双发，建议只读匹配或区分通道；另确保 has_pending_deferred_key_equiv_sync 在单窗口与 prism_macos_app 安全点（含 noop 帧）均被排空 | note | |
| N-04 | d0 | note | 设计第1节第2条（源码行号引用） | prism_window_lifecycle_vtable_t 的实际位置为 src/spine_native/spine_abi.h:443-453（非 350-359），当前 ABI_VERSION=2 含 6 项函数指针的实质事实准确 | note | |
| N-05 | d0 | note | D-05（BT.601 CVPixelBuffer 附件一致性） | prism_macos_video.m:1336-1348 同时设置 YCbCrMatrix/ColorPrimaries/TransferFunction，M-04 切换 BT.601 矩阵附件为 kCVImageBufferYCbCrMatrix_ITU_R_601_4 时建议同步核对 ColorPrimaries 与 TransferFunction 以保持 IOSurface 回退与 Metal 一致 | note | |

## d0 首次立项评审结论：通过

- **条件 1（无未反驳阻塞问题）**：满足。亲自核验 `src/app/{desktop_runtime,session,blueprint,native_slots}.mbt`、`src/spine_native/{spine_abi.h,spine_stub.c,spine_native.mbt}`、`platforms/shared/prism_spine_bridge.c`、`platforms/macos/prism_macos_{host,app,video}.m`、`platforms/windows/prism_windows_host.cpp`、`scripts/{build-macos-app.sh,check-docs.sh,invalidate-stale-native-stubs.sh,gen-external-wrapper.mjs,audit-native-symbols.mjs}` 及 `evidence/d0/` 日志：`D-01..D-06` 逻辑自洽且均向后兼容（`InteractionState` 源码零破坏、生命周期 vtable 单次升版 ABI v3 兼容 v1/v2、2 个新导出符号 `57 -> 59` 由 `gen-external-wrapper.mjs` 与 `audit-native-symbols.mjs` 全自动派生并注入 `ensure_external_app_registered()`、四只读上游严格零改动）。记录 5 条非阻塞注意事项 `N-01..N-05`，`blocking=0`。
- **条件 2（契约与编号要求覆盖）**：满足。核心目标 1–3 对应契约 `C-01..C-03`，字段齐全，残余容忍均为 `0`（与 Task 价值判断一致），`REQ-01..REQ-07` 全部写明确立方式与里程碑归属，零降级分支。
- **条件 3（真实切片实测、单位成本与估算）**：满足。`C-01..C-03` 均在 `d0` 真实切片运行且日志实证与设计计数吻合（`iso_app 120/120` `7s`、`check-rc-cleanup 42 files / self-test 24/24` `<1s`、`audit-native-symbols 57/57 moonbit_init=1` `11s`、`test-native-hosts + external-app` `117s`、`check-docs 186 files` `<1s`、`invalidate-stale-native-stubs 7/7` `<1s`）；估算 `C=6` 经核对准确引用上一任务 `Q-01` 实测单位成本并与硬预算（`$0`、`design-round <= 3`）分开列明。
- **条件 4（风险消除与首里程碑竖切）**：满足。立项期义务 `R-01`、`R-02` 已核实退休，`R-03..R-06` 均有消除里程碑与失败分支；`M-01` 为跨 MoonBit / `spine_native` ABI v3 / C11 bridge / macOS & Windows 宿主的端到端竖切片，并退休 `R-03`。
- **放行动作**：状态头已置 `status: 实现中`、`next-step: M-01.S1`，已写入放行基线快照 `evidence/snapshots/approved-d0`，并在验收记录中写明 `M-01.S1` 的完成条件、预期与预计投入。
