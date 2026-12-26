# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| N-01 | d0 | note | D-02 第4条（Windows 只读编辑器 Ctrl+A/Ctrl+C 协同） | platforms/windows/prism_windows_host.cpp:563-579 的 prism_windows_host_should_route_standard_edit_shortcut 当前仅检查 ist.has_focused_editor != 0，而 Q-01 已对 read_only 编辑器将该字段收口为 0；M-01 须同步更新该函数使 Ctrl+A/Ctrl+C 在 has_focused_editor \|\| has_focused_readonly_editor 时绕过 HACCEL，并在 test_windows_host.cpp 覆盖带 Edit HACCEL 场景 | note | |
| N-02 | d0 | note | D-03 第4条（app_wake_source_perform 忙态延后与 pump_once 排空） | 若 prism_macos_app_is_busy(app) != 0 时在 app_wake_source_perform 内立即重新 CFRunLoopSourceSignal + WakeUp，嵌套 RunLoop 场景可能高频重入自旋，建议退出忙态后再补 signal 或走非阻塞主队列延后；同时确保 prism_macos_app_pump_once 也于安全点执行 external_drain 有界快照 | note | |
| N-03 | d0 | note | D-04 第2条（try_handle_key_equivalent 与 performKeyEquivalent/keyDown 去重及延迟同步） | PrismHostWindow performKeyEquivalent: 先调 PrismHostView 再调子视图 ExternalView；若 try_handle_key_equivalent 命中既有 key_equiv_dedup 时直接清空去重记录，后续 keyDown: 冒泡会失去抑制而双发，建议只读匹配或区分通道；另确保 has_pending_deferred_key_equiv_sync 在单窗口与 prism_macos_app 安全点（含 noop 帧）均被排空 | note | |
| N-04 | d0 | note | 设计第1节第2条（源码行号引用） | prism_window_lifecycle_vtable_t 的实际位置为 src/spine_native/spine_abi.h:443-453（非 350-359），当前 ABI_VERSION=2 含 6 项函数指针的实质事实准确 | note | |
| N-05 | d0 | note | D-05（BT.601 CVPixelBuffer 附件一致性） | prism_macos_video.m:1336-1348 同时设置 YCbCrMatrix/ColorPrimaries/TransferFunction，M-04 切换 BT.601 矩阵附件为 kCVImageBufferYCbCrMatrix_ITU_R_601_4 时建议同步核对 ColorPrimaries 与 TransferFunction 以保持 IOSurface 回退与 Metal 一致 | note | |
