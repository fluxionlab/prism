```text
status: 已完成
design-round: 0/3
cycle: 6/6
current-milestone: M-05
milestones: 5/5
risks: 6/6
progress: milestones_completed(up): 0, 1, 2, 3, 4, 4, 5
reentries: 0
next-step: 无
```

# 设计文档：多窗口上下文透传、安全点外部排空与嵌入式宿主工具链

## 1. 背景与基线

- **Git 基线**：分支 `prism-multiwindow-context-external-drain-and-embedder-host`（独立 worktree `/Users/draco/Work/fluxionlab/prism/prism-multiwindow-context-external-drain-and-embedder-host`），基线提交 `b72e0f88b5d84fbe1802d401ea2ebb6b59d84809`（含 `Q-01` PR #22 合并提交 `83b47a9`），除本任务目录 `docs/prism-multiwindow-context-external-drain-and-embedder-host/` 外工作树干净（证据：`evidence/d0/baseline_env.log`）。
- **工具链与只读上游**：`moon 0.1.20261207 (454d7df 2026-12-07)`、`node v26.13.0`、`Apple clang 21.0.0 (arm64-apple-darwin27.2.0)`、`gh 2.103.3`。四个只读上游提交分别为 `delta=7a803b7c`、`layout=4639a577`、`locus=d160a940`、`headless=c0b970ab`，均 `dirty=0`。
- **关键源码基线事实**：
  1. `src/app/desktop_runtime.mbt:147-201` 当前在 `AppSession::new_with_runtime(...)` 执行 Run-Once `root(ctx)` **之后**才从 `free_slots`/`slots` 分配 `(window_id, host_generation)`，故 `root(ctx)` 首行无法读取真实 `@wire.WindowHandle` 或 `spawn_token`。
  2. `src/spine_native/spine_abi.h:350-359` 的 `prism_window_lifecycle_vtable_t` 当前为 `ABI_VERSION = 2`（含 6 个函数指针，兼容 v1）；`src/spine_native/spine_native.mbt` 当前导出 `57` 个 `#export_name` 符号（`evidence/d0/slice_symbols_and_iso.log` 实测 `moonbit_init=1 exported=57/57`）。
  3. `src/app/session.mbt:2500-2523` 的 `InteractionState.has_focused_editor` 已在 `Q-01` 收口为仅在 `!read_only` 可编辑编辑器聚焦时为 `true`，但 `platforms/macos/prism_macos_host.m:942-956` 的 `prism_macos_host_should_route_standard_edit_shortcut` 对 `has_focused_editor == 1` 无条件拦截 `Cmd+Y`（未核对 `can_redo()`），且对 `read_only` 编辑器未在 Segment 1 放通 `Cmd+A`/`Cmd+C` 优先于 Edit 菜单。
  4. `platforms/shared/prism_spine_bridge.c` 尚无统一的 `in_spine_call_depth` 与 `prism_bridge_is_in_dispatch()`；`platforms/macos/prism_macos_app.m:241-255` 的 `app_wake_source_perform` 仅调 `app_drain_wakes_and_dirty_windows(app, 0)`，尚无四维忙态谓词与析构安全、单轮快照有界排空并同周期渲染的 `prism_macos_app_schedule_external_drain`。
  5. `platforms/macos/prism_macos_host.m:2579-2750` 的 Layer-2 `PrismOverlayHostView` 尚无 `NSTrackingArea` 与 `cursorUpdate:` 光标遮挡；宿主尚无面向嵌入式外部子视图的 `prism_macos_host_try_handle_key_equivalent` 及 MoonBit 正向聚焦槽位 `ViewCtx::request_focus_native_slot`。
  6. `platforms/macos/prism_macos_video.m:25-92,1336-1348` 的 `prism_video_uniforms_t` 预留了 `uint32_t pad0`，着色器 `prism_video_nv12_fs` 与 `CVBufferSetAttachment` 当前写死 `BT.709` 系数与 `kCVImageBufferYCbCrMatrix_ITU_R_709_2`。
- **基线门禁实测**（全部零失败，`evidence/d0/`）：
  - `check-docs.sh`：`DOCS_CHECK_PASS docs=4 links=81 scanned_files=186 root_pub=1 app_leaks=0`（`<1s`）。
  - `check-rc-cleanup.sh`：`RC_CLEANUP_SELF_TEST_PASS cases=24 negative_rejected=19 positive_passed=5` + `RC_CLEANUP_PASS files=42 audited_structs=35 closure_enums=2 violations=0 unknown=0`（`<1s`）。
  - `invalidate-stale-native-stubs.sh --self-test`：`NATIVE_STUB_INVALIDATION_SELF_TEST_PASS cases=7 temp_cleaned=1`。
  - `moon test --target native --deny-warn ./src/app`：`120/120` 通过（含 `ENDURANCE_200_ISO_PASS`，`7s`）。
  - `audit-native-symbols.mjs`（`./src/spine_native` release）：`moonbit_init=1 exported=57/57`（`11s`）。
  - `PRISM_C11=required PRISM_MACOS=required PRISM_WINDOWS=auto bash scripts/test-native-hosts.sh`：全绿通过（含 C11 往返、macOS 全量宿主测试、`prism_demo_app` 双烟测、Windows 静态检查与 `EXTERNAL_APP_INTEGRATION_PASS os=Darwin moonbit_init=1 exported=57/57 extra_exports=moonbit_init=1 exported=60/60`，耗时 `117s`）。

## 2. 目标与完成定义

| 编号 | 承重核心目标 | 确立方式 |
|---|---|---|
| 核心目标 1 | — | 契约 `C-01`（三后端同构单测 + C11 v1/v2/v3 往返 + macOS/Windows 宿主实测 + `check-rc-cleanup` + `audit-native-symbols`） |
| 核心目标 2 | — | 契约 `C-02`（同构单测 + C11 忙态守卫测试 + macOS 多线程排空/析构压测 + 正向聚焦/预按键/浮层光标测试 + 200 轮零泄漏） |
| 核心目标 3 | — | 契约 `C-03`（macOS `BT.601`/`BT.709` GPU 像素回读单测 + `test-external-app.sh` 无头 CLI 与 `--extra-cxxflags` E2E + 五门禁 + 三平台 PR CI 合入 `origin/main`） |
| `REQ-01` | 核心目标 1 | `M-01` 交付，三后端同构单测验证 `root(ctx)` 首行读取预分配非零 `WindowHandle` 与 `spawn_token`、`request_open_window(spawn_token)`、`request_raise_window` 及单窗口默认值 |
| `REQ-02` | 核心目标 1 | `M-01` 交付，C11 v1/v2/v3 生命周期 vtable 兼容测试、macOS `read_only` IME/闪烁/`Cmd+A/C`/`Cmd+X/V/Z`/`Cmd+Y(can_redo)` 测试与 Windows 宿主三平台 CI 实测（`M-05` 闭环） |
| `REQ-03` | 核心目标 2 | `M-02` 交付，C11 `prism_bridge_is_in_dispatch` 测试与 macOS 四维 `is_busy`、多线程并发 `schedule_external_drain`+析构无 UAF、单轮快照有界排空同周期渲染测试 |
| `REQ-04` | 核心目标 2 | `M-03` 交付，同构+macOS+Windows 测试验证 `request_focus_native_slot` 清零内部焦点无拉回震荡、`try_handle_key_equivalent` 去重与延迟副作用、`PrismOverlayHostView` 悬停光标屏蔽 |
| `REQ-05` | 核心目标 3 | `M-04` 交付，macOS GPU 像素回读单测验证 `BT.601` 有限/全范围 NV12 零色偏、默认 `BT.709` 兼容及 IOSurface `CVBufferSetAttachment` 一致性 |
| `REQ-06` | 核心目标 3 | `M-04` 交付，`scripts/build-macos-host-lib.sh` 缓存命中/失效与外部无头 CLI E2E、`build-macos-app.sh --extra-cxxflags` C++20 隔离实跑及 `check-docs.sh` 与权威文档符号计数同步 |
| `REQ-07` | 核心目标 1、2、3 | `M-05` 交付，合入最新 `origin/main` 后本地五门禁全绿、GitHub Actions `ubuntu-latest`/`macos-latest`/`windows-latest` 三平台 PR CI 全绿并 `--merge` 合入 `origin/main` |

**取舍记录**：无（`REQ-01..REQ-07` 全部完整交付，零降级）。

**完成定义**：契约 `C-01`、`C-02`、`C-03` 全部通过；风险 `R-01..R-06` 全部退休；里程碑 `M-01..M-05` 全部 `已完成` 且最终在 `origin/main` 干净克隆上复验通过。

## 3. 决定登记

### D-01：挂载前窗口槽位预分配与 `window_handle` / `spawn_token` 注入时序
- **结论**：重构 `DesktopRuntime::create_window` 在构造 `AppSession` 之前先确定槽位索引 `idx` 与 `generation`（从 `free_slots` 弹出已有槽位或追加新槽位占位 `session: None`），生成真实非零 `handle = @wire.WindowHandle::new(window_id=idx + 1, host_generation=generation)`，将其与 `spawn_token : UInt64 = 0UL` 透传进 `AppSession::new_with_runtime` 并写入 `AppCore.window_handle` / `AppCore.spawn_token` 后再执行 Run-Once `root(ctx)`；构造完成后回填 `slot.session = Some(session)` 并递增 `active_count`。单窗口 `AppSession::new` / `VirtualHost` 默认赋予 `(window_id=1, host_generation=1)` 与 `0UL`。在 `ViewCtx`、`AppSession`、`VirtualHost`、`DesktopRuntime`、`MultiWindowVirtualHost`、`DesktopApp` 公开向后兼容只读查询与可选 `spawn_token? : UInt64 = 0UL` 参数；扩展 `WindowLifecycleRequest::OpenWindow` 携带 `spawn_token~ : UInt64`，新增 `WindowLifecycleRequest::RaiseWindow(target~ : @wire.WindowHandle)` 与 `WindowLifecycleRequest::FocusNativeSlot(slot_id~ : Int32)`，并公开 `ViewCtx::request_raise_window`（及 `M-03` 的 `ViewCtx::request_focus_native_slot`）。
- **理由**：彻底消除 `root(ctx)` 首行读取不到句柄或依赖进程全局 FIFO 偷渡上下文的根因；新增字段全为纯值类型（零闭包字段，零 Perceus RC 风险），既有公开函数仅增可选参数，保持 100% 源码向后兼容。
- **证据位置**：`src/app/desktop_runtime.mbt:147-201`、`src/app/session.mbt:360-560`、`src/app/blueprint.mbt:1608-1670`。
- **被否的替代方案**：在 `root(ctx)` 后通过 `Effect` 异步补写 `window_handle`（违背 `REQ-01`「`root(ctx)` 首行即可读取真实非零句柄与 `spawn_token`」的硬要求）。
- **返工后果**：若预分配槽位在多窗口销毁/复用周期产生代际漂移，会破坏所有跨语言路由与多窗口生命周期单测（由 `R-03` 在 `M-01` 验证关闭）。

### D-02：生命周期 vtable 单次升版（ABI v3 向后兼容 v1/v2）、带令牌开窗导出与双端只读编辑器协同
- **结论**：
  1. `src/spine_native/spine_abi.h` 保留 `PRISM_WINDOW_LIFECYCLE_ABI_VERSION_V1 (1U)`，定义 `PRISM_WINDOW_LIFECYCLE_ABI_VERSION_V2 (2U)`，将 `PRISM_WINDOW_LIFECYCLE_ABI_VERSION` 升为 `3U`，在 `prism_window_lifecycle_vtable_t` 与 `prism_window_lifecycle_callbacks_t` 尾部一次性追加 `request_open_window_with_token`、`request_raise_window`、`request_focus_native_slot` 三项函数指针（不改动前 6 项偏移与签名）。`prism_spine_set_window_lifecycle_vtable` 接受 v1/v2/v3 精确 `struct_size` 并对低版本尾项置 `NULL`；`request_open_window_with_token` 为 `NULL` 时自动回退调用旧 `request_open_window`。
  2. `src/spine_native/spine_native.mbt` 新增 2 个 `#export_name` 符号：`prism_window_create_with_token` 与 `prism_window_create_app_with_token`（使总导出符号由 `57` 增至 `59`，所有旧 `prism_window_create*` 签名零变动）；配套在 `prism_spine_bridge.{h,c}` 暴露 `prism_bridge_window_create_with_token` / `prism_bridge_window_create_app_with_token`，在 `prism_macos_host_config_t` 与 `prism_windows_host_config_t` 新增 `uint64_t spawn_token`，并在 `prism_macos_app.h` 保留旧 `prism_macos_app_set_open_window_hook` 同时新增 `prism_macos_app_set_open_window_with_token_hook`。
  3. **macOS `read_only` 编辑器与 `Cmd+Y` 精确分流（不破坏 `pub(all) struct InteractionState`）**：在 `AppSession` 提供无副作用只读辅助 `focused_editor_can_redo()`（与既有 `has_focused_text_editor()` / `has_focused_editable_text_editor()` 配套），在 `prism_interaction_state_t` 尾部追加 `int32_t has_focused_readonly_editor` 与 `int32_t focused_editor_can_redo`。`has_focused_editor` 保持仅可编辑编辑器聚焦时为 `1`（天然关闭 `read_only` 上的 `NSTextInputContext` 与 530ms 闪烁）；修改 `prism_macos_host_should_route_standard_edit_shortcut` 使 `Cmd+A`/`Cmd+C` 在 `has_focused_editor || has_focused_readonly_editor` 时优先进 Segment 1，`Cmd+X/V/Z/Shift+Z` 仅在 `has_focused_editor` 时进 Segment 1，`Cmd+Y` 仅在 `has_focused_editor && focused_editor_can_redo` 时进 Segment 1（无 Redo 历史或只读时直落 Segment 2 `NSMenu` / Segment 3 `FocusManager`，零双重派发）。
  4. **Windows 宿主同步适配**：在 `platforms/windows/prism_windows_host.{h,cpp}` 延迟生命周期队列处理 `OpenWindow(spawn_token)`、`RaiseWindow(target_handle)`（非 HEADLESS 调 `BringWindowToTop` / `SetForegroundWindow`，HEADLESS 记录目标句柄与统计不弹出隐藏窗）与 `FocusNativeSlot(slot_id)`（兼容记录/空操作），并在 `test_windows_host.cpp` 增补多窗口 `spawn_token`/`RaiseWindow` 与 `read_only` 编辑器 `Ctrl+A`/`Ctrl+C` 协同测试。
- **理由**：vtable 单次升版避免 `M-01` 与 `M-03` 两次变更 ABI；通过 `prism_interaction_state_t` 只读标志避免对 `Cmd+Y` 试探派发引发 `NSMenu` 优先级反转或双重派发，同时保持 `pub(all) struct InteractionState` 源码 100% 兼容。
- **证据位置**：`src/spine_native/spine_abi.h:350-359,544-560`、`src/spine_native/spine_stub.c:568-589`、`platforms/macos/prism_macos_host.m:897-975`、`platforms/windows/prism_windows_host.cpp:2128-2146,6519-6527`。
- **被否的替代方案**：在 `pub(all) struct InteractionState` 上直接新增字段（会破坏外部按结构体字面量构造 `InteractionState` 的源码兼容性）；或让 Segment 1 先向 MoonBit 派发 `Cmd+Y` 失败后再回退 `NSMenu`（当应用同时在 `NSMenu` 与 `FocusManager` 注册 `Cmd+Y` 时会颠倒 `NSMenu > FocusManager` 优先级）。
- **返工后果**：若 vtable `struct_size` 偏移计算错误或 `spine_stub.c` 缓存未失效，将导致 C11/macOS/Windows 回调崩溃（`scripts/invalidate-stale-native-stubs.sh` 已内置全构建链，且 `M-01` 通过 C11 v1/v2/v3 兼容单测验证）。

### D-03：统一 `in_spine_call_depth`、四维忙态谓词与析构安全有界快照外部排空
- **结论**：
  1. 在 `platforms/shared/prism_spine_bridge.c` 维护主线程静态计数 `g_in_spine_call_depth`（所有调用 MoonBit `#export_name` 符号的桥接入口均成对递增/递减，涵盖全部错误返回分支；跨线程纯 C 锁函数 `prism_bridge_register_wake`/`unregister_wake`/`request_frame` 不触碰该计数），在 `prism_spine_bridge.h` 公开 `int32_t prism_bridge_is_in_dispatch(void)`。
  2. 在 `platforms/macos/prism_macos_host.{h,m}` 与 `prism_macos_app.{h,m}` 公开 `prism_macos_host_is_busy(host)`（`prism_bridge_is_in_dispatch() != 0 || in_host_callback > 0 || in_lifecycle_drain > 0 || in_window_close_delegate > 0`）与 `prism_macos_app_is_busy(app)`（`prism_bridge_is_in_dispatch() != 0` 或任一托管窗口 `prism_macos_host_is_busy(host) != 0`）。
  3. 在 `platforms/macos/prism_macos_app.m` 建立全局静态 `pthread_mutex_t` + `pthread_cond_t` 保护的非紧凑活跃 `app` 槽表（对齐 `spine_stub.c` `g_wake_slots` 模型）：`prism_macos_app_schedule_external_drain(app, fn, user_data)` 在锁内验证 `active && !destroying` 后入队、`in_flight += 1`、`CFRetain` `wake_source` 与 `main_run_loop` -> 解锁后 `CFRunLoopSourceSignal` + `CFRunLoopWakeUp` -> `CFRelease` -> 重新加锁递减 `in_flight` 并按需唤醒析构线程；`prism_macos_app_destroy` 在锁内设 `active = 0; destroying = 1;`，等待 `in_flight == 0` 并释放未执行队列节点后再销毁 RunLoop 源与 `free(app)`。
  4. 排空与同周期渲染顺序：在 `app_wake_source_perform` 与 `prism_macos_app_pump_once` 中，先检查 `prism_macos_app_is_busy(app) == 0`（若忙则重新 signal 延后至下一次 RunLoop 安全点）；安全点成立时，保证 `pre_tick_fn` 先执行且严格保持 `pre_tick_calls == post_tick_calls`（`in_run_loop && !in_pump_once && !tick_cycle_open` 时设 `tick_cycle_open = 1` 并调 `app_fire_pre_tick`；非 `in_run_loop` 且非 `in_pump_once` 时成对包裹 `pre_tick`/`post_tick`），随后在锁内一次性原子摘取当前排空队列快照链表执行（执行期间新入队的项进入新空链表并保持 `wake_source` 置位留待下一轮唤醒，杜绝自重入死循环），最后在**同一次唤醒周期内**调用 `app_drain_wakes_and_dirty_windows(app, 1)` 立即渲染所有由排空或 `pre_tick` 标脏的窗口。
- **理由**：杜绝后台工作线程在 `prism_macos_app_destroy` 期间访问悬垂 `app` 指针（UAF），解决双周期渲染空转与自重入死循环，并严格保住既有 `test_macos_host.m:13867,14045` 的 `pre_tick_calls == post_tick_calls` 不变量。
- **证据位置**：`src/spine_native/spine_stub.c:75-180`、`platforms/macos/prism_macos_app.m:241-290,715-820`、`platforms/macos/test_macos_host.m:13861-13867,14045`。
- **被否的替代方案**：在 `app` 结构体自身内部持锁（后台线程在 `free(app)` 后加锁即触发 UAF）；或在 `app_wake_source_perform` 中 `while (queue != NULL)` 无限排空（回调自调度会永久饿死渲染与 AppKit 事件）。
- **返工后果**：锁序设计不当会引发死锁或析构 UAF（由 `R-04` 在 `M-02` 通过多线程并发压测关闭）。

### D-04：`NativeSurfaceSlot` 正向聚焦、去重延迟副作用预按键快捷键 C-ABI 与 Layer-2 浮层光标遮挡
- **结论**：
  1. **正向聚焦原生槽位**：`ViewCtx::request_focus_native_slot(self, slot_id : Int32) -> Bool` 经 `NativeSlotRegistry::is_slot_focusable(slot_id)` 确认槽位已注册存活且有效可见后，先执行 `ignore(self.core.focus.clear_focus())` 清零全部内部焦点（保证 `has_focused_editor == 0`、`has_focused_readonly_editor == 0` 且 `focused_key_utf16_len == 0`），再发出 `WindowLifecycleRequest::FocusNativeSlot(slot_id~)`。macOS 宿主将该请求压入延迟生命周期队列，在帧后非重入安全点 `macos_drain_deferred_lifecycle` 查找 `slot_records[@(slot_id)]`（有效可见且已挂 `externalView`）并在 `in_focus_sync = 1` 下调 `[host->window makeFirstResponder:rec.externalView]`、设置 `active_external_slot_id = slot_id`；下一帧 `macos_apply_interaction_state_focus_pullback` 因内部焦点已空绝不拉回 `PrismHostView`。
  2. **嵌入式子视图预按键快捷键询问 C-ABI**：在 `platforms/macos/prism_macos_host.{h,m}` 新增 `int32_t prism_macos_host_try_handle_key_equivalent(prism_macos_host_t *host, NSEvent *event)`：先校验非空、`NSEventTypeKeyDown` 且 `prism_macos_host_is_busy(host) == 0`；再调用 `macos_consume_matching_key_equiv_dedup`——命中则返回 `0` 绝不双重派发；否则经 `UCKeyTranslate` 键位归一化调用 `prism_bridge_window_dispatch_event_only`（绝不在调用栈内执行同步渲染、`makeFirstResponder:` 焦点拉回、原生槽几何同步或关窗生命周期排空）；若 `last_key_handled == 1` 或会话被关闭，仅置 `host->needs_frame = 1` + `host->has_pending_deferred_key_equiv_sync = 1` 并经 `prism_bridge_request_frame` + 主循环异步唤醒推迟全部副作用至退栈后的下一个非重入安全点，同步返回 `1`；未消费则记录 `key_equiv_dedup` 并返回 `0`。
  3. **Layer-2 `PrismOverlayHostView` 悬停光标遮挡**：为 `PrismOverlayHostView` 维护 `NSTrackingArea`（`NSTrackingMouseMoved | NSTrackingCursorUpdate | NSTrackingActiveInKeyWindow | NSTrackingInVisibleRect`，在 `updateTrackingAreas` 更新、销毁时移除）：当指针位于 `prism_bridge_window_hit_test_overlay == 1` 活跃浮层/遮罩上方时，`mouseMoved:` 转发给 `h->view` 后强制 `[macos_nscursor_for_kind(h->current_cursor_kind) set]`，`cursorUpdate:` 拦截并强制应用 Prism 浮层光标，阻断底层 `ExternalView` `NSTrackingArea` 篡改光标；未命中浮层时不拦截。
- **理由**：三项机制均严格遵守「回调栈内零同步 OS 视图变更、所有副作用推迟至非重入安全点」与「唯一焦点权威」铁律，消除焦点震荡、按键双发、栈内重入与浮层光标闪烁。
- **证据位置**：`platforms/macos/prism_macos_host.m:682-725,1710-1780,2579-2750,6669-6705`、`src/app/native_slots.mbt:42-455`、`src/focus/pkg.generated.mbti:85`。
- **被否的替代方案**：在 `try_handle_key_equivalent` 内直接同步调用 `macos_dispatch_input_event` 渲染与拉回焦点（当由嵌入式外部子视图的 `performKeyEquivalent:` / 键盘回调栈调用时会触发栈内重入破坏外部视图或触发 `PRISM_ERR_REENTRANCY`）。
- **返工后果**：若 `key_equiv_dedup` 与既有 `PrismHostView performKeyEquivalent:`/`keyDown:` 互相覆盖，会破坏现有 `F02` 去重测试（由 `R-05` 在 `M-03` 联动验证关闭）。

### D-05：硬件视频槽 `BT.601`/`BT.709` 色彩矩阵切换
- **结论**：在 `platforms/macos/prism_macos_video.{h,m}` 新增 `prism_macos_video_color_matrix_t`（`BT709 = 0` 默认，`BT601 = 1`）、`prism_macos_host_set_video_color_matrix` / `get_video_color_matrix` 与 `prism_macos_host_submit_video_nv12_with_matrix`；将 `prism_video_uniforms_t.pad0` 复用为 `uint32_t color_matrix`（零增大 uniform 缓冲体积），在 Metal 片段着色器 `prism_video_nv12_fs` 中按 `u.color_matrix == 1u` 切换 ITU-R BT.601 系数（`1.402 / -0.344136 / -0.714136 / 1.772`）与 `0u` 的既有 BT.709 系数（`1.5748 / -0.187324 / -0.468124 / 1.8556`）；同步将 `kCVImageBufferYCbCrMatrix_ITU_R_601_4` / `kCVImageBufferYCbCrMatrix_ITU_R_709_2` 写入 `CVBufferSetAttachment` 供 IOSurface 回退层识别；`submit_video_cvpixelbuffer` 优先尊重输入 buffer 的 `kCVImageBufferYCbCrMatrixKey` 附件，缺失时回退至槽位配置矩阵。
- **理由**：默认 `0 = BT.709` 100% 向后兼容；uniform 槽位复用零额外开销；Metal 与 IOSurface 回退路径色彩语义一致。
- **证据位置**：`platforms/macos/prism_macos_video.m:25-92,1336-1348`。
- **被否的替代方案**：在 CPU 侧将 NV12 转为 BGRA（违背 `prism_macos_video` 零 CPU 拷贝原则）。
- **返工后果**：矩阵系数或有限/全范围归一化有误差会立刻被 `M-04` GPU 像素回读单测捕获。

### D-06：官方嵌入式宿主静态库脚本、`--extra-cxxflags` 与权威文档同步
- **结论**：
  1. 新增 `scripts/build-macos-host-lib.sh`，支持 `--print-cflags`、`--print-ldflags` 与 `--out-lib <path>`（基于全部共享 C11 源 + macOS 宿主 `.m` 源[不含 `prism_demo_app.m`] + 关联头文件 + `clang --version` 的 SHA-256 内容寻址缓存；可选 `--prism-root`、`--cache-dir`、`--force`）；路径全部动态解析，严禁写入任何机器私有绝对路径。
  2. 为 `scripts/build-macos-app.sh` 新增可重复 `--extra-cxxflags <flags>`，复用 `split_shell_flags` 仅传递给 `.mm`/`.cc`/`.cpp` 的 `clang++` 命令，不污染 `.c`/`.m`。
  3. 在 `scripts/test-external-app.sh` 增补 macOS 无头嵌入式 CLI E2E 测试（调用 `build-macos-host-lib.sh --out-lib` 验证冷热缓存、读取 `--print-cflags`/`--print-ldflags` 编译链接运行）与 `--extra-cxxflags "-std=c++20 -fno-exceptions -fno-rtti"` 混编隔离测试及负向参数测试。
  4. 同步更新 `README.mbt.md`（与 `src/README.mbt.md` 逐字节一致）、`docs/agent-project-profile.md` 与 `docs/desktop-architecture-overview.md` 中的全部新能力与精确 `#export_name` 符号总数（`59`），并通过 `bash scripts/check-docs.sh` 校验。
- **理由**：消除外部嵌入式宿主重复硬编码 Prism 源文件清单、include 路径与 `-framework` 列表的多副本漂移；保持 C++20 宿主与 C11/ObjC 宿主编译标志严格隔离。
- **证据位置**：`scripts/build-macos-app.sh:340-415,525-605`、`scripts/test-external-app.sh:2739-3090`、`scripts/check-docs.sh:1-287`。
- **被否的替代方案**：让外部应用把 `-std=c++20` 塞进现有 `--extra-cflags`（会导致 `.c`/`.m` 编译单元直接报错失败）。
- **返工后果**：若 `--print-cflags`/`--print-ldflags` 漏掉任一框架或头目录，`M-04` 仓库外无头 CLI 端到端测试将直接编译/链接失败。

## 4. 风险清单

| 编号 | 不确定的量 | 依赖它的决定 | 消除方式与分支 | 状态 |
|---|---|---|---|---|
| `R-01` | `Q-02` 是否隐含需要修改只读上游 `.deps/{delta,layout,locus,headless}` 的需求 | 整体任务范围 | **立项期义务**：核对全部四上游与 `Q-02` 4 项要求的代码边界。结果：全部改动在 `prism` 仓内，零上游需求（证据：`evidence/d0/baseline_env.log`）。 | 已退休 |
| `R-02` | `app_wake_source_perform` 调整 `pre_tick` 时序是否破坏既有 `pre_tick_calls == post_tick_calls` 断言，以及 `InteractionState` 扩展是否破坏源码兼容 | `D-02`、`D-03` | **立项期义务**：源码核对 `test_macos_host.m:13867,14045` 与 `session.mbt:105` + `spine_abi.h:544`。结果：用 `tick_cycle_open` 配对维护等式，用 `AppSession` 辅助方法 + `prism_interaction_state_t` 尾字段扩展避免改动 `pub(all) struct InteractionState`。 | 已退休 |
| `R-03` | 预分配槽位在多窗口销毁/复用周期的代际一致性、`prism_window_lifecycle_vtable_t` v1/v2/v3 向后兼容，及 `spine_abi.h` 改动后 `invalidate-stale-native-stubs.sh` 自动失效是否零 ABI 错位 | `D-01`、`D-02` | **已在 `M-01`（`c=1`）退休**：干净克隆实测三后端同构槽位复用代际递增、C11 v1/v2/v3 兼容（`tests=52`）、macOS 宿主（`tests=109`）、符号审计 `59/59` 与 `ci.sh` 全绿（证据：`evidence/cycle-1/verifier_clean_clone_ci.log`）。 | 已退休 |
| `R-04` | 多后台线程并发调用 `prism_macos_app_schedule_external_drain` 同时主线程执行 `prism_macos_app_destroy` 是否存在锁序死锁或 UAF，以及自重入入队是否导致死循环/双周期空转 | `D-03` | **已在 `M-02`（`c=2`）退休**：干净克隆实测 20 轮 × 4 线程并发 `schedule_external_drain` + `destroy`（`ok=236292 stale=837731 ran=88328 after_destroy=0 live=0`）、自重入有界快照与同周期渲染、`N-02` 忙态非自旋延后及 `C11`/`macOS`/`ci.sh` 全绿（证据：`evidence/cycle-2/verifier_clean_clone_ci.log`）。 | 已退休 |
| `R-05` | `prism_macos_host_try_handle_key_equivalent` 与 `PrismHostWindow/PrismHostView performKeyEquivalent:`/`keyDown:` 共享 `key_equiv_dedup` 是否引起既有 `F02` 去重回归，以及 `PrismOverlayHostView` `NSTrackingArea` 在多轮创建销毁中是否零泄漏 | `D-04` | **已在 `M-03`（`c=3`）退休**：干净克隆实测 `MACOS_HOST_PASS tests=115`（含 `m03_macos_request_focus_native_slot_no_pullback_oscillation`、`m03_macos_try_handle_key_equivalent_dedup_busy_and_deferred_sync`、`m03_macos_overlay_hover_cursor_shield_and_tracking_area_lifecycle`、既有 `F02` sync/vsync 双模式去重回归、`ENDURANCE_200_MACOS_PASS`、`VIDEO_ENDURANCE_200_PASS` 全绿零泄漏；证据：`evidence/cycle-3/verifier_clean_clone_ci.log`）。 | 已退休 |
| `R-06` | `windows-latest` MSVC 对新增 `prism_window_lifecycle_vtable_t` v3、`BringWindowToTop`/`SetForegroundWindow` 与只读编辑器 `Ctrl+A/C` 协同实测，及三平台 GitHub Actions CI 全绿 | `D-02`、`D-04` | **已在 `M-05`（`c=6`）退休**：PR #24（Run `51944316090` attempt `1`，`headSha=0d111d11`）在 GitHub Actions `ubuntu-latest`/`windows-latest`（`WINDOWS_HOST_PASS tests=86`、`m01_windows_spawn_token_raise_window_and_readonly_editor_collab`、`ENDURANCE_200_WINDOWS_PASS`、`WINDOWS_APP_EXE_OK`）/`macos-latest`（`MACOS_HOST_PASS tests=117`、`m05_def01_pump_once_single_snapshot_with_pending_nsevent`）三平台一次全绿并 `--merge` 合入 `origin/main`（`042ecb46`），且 `origin/main` 独立干净克隆 `verify-clean-clone.sh` 与 10 连跑 `10/10` 全部通过（证据：`evidence/cycle-6/verifier_ci_run_51944316090_logs.log`、`evidence/cycle-6/verifier_origin_main_clean_clone.log`、`evidence/cycle-6/verifier_origin_main_macos_10x.log`）。 | 已退休 |

## 5. 验收契约

### 契约 C-01（核心目标 1：多窗口上下文透传、生命周期 v3 与只读编辑器双端协同）
- **适用条件、应有结果与结束依据**：适用于所有通过 `DesktopRuntime` / `AppSession` / `MultiWindowVirtualHost` / `VirtualHost` / `spine_native` 创建的窗口与全部生命周期请求及只读/可编辑文本编辑器。应有结果：`root(ctx)` 首行可读预分配非零 `WindowHandle` 与 `spawn_token`；v1/v2/v3 生命周期 vtable 全部向后兼容；`read_only` 编辑器在 macOS/Windows 上不激活 IME/闪烁、不拦截修改快捷键、支持 `Primary+A/C`，macOS `Cmd+Y` 仅在 `can_redo()` 为真时由编辑器消费。全部 A/B 类检查零失败、零未知、零泄漏时结束。
- **A 类命令与预期**：
  - `moon test --target native --deny-warn ./src/app ./src/spine_native`、`moon test --target js --deny-warn ./src/app`、`moon test --target wasm-gc --deny-warn ./src/app`：全部通过，0 失败。
  - `PRISM_C11=required PRISM_MACOS=required PRISM_WINDOWS=auto bash scripts/test-native-hosts.sh`（及 `windows-latest` 上 `PRISM_WINDOWS=required`）：C11 v1/v2/v3 兼容、macOS `read_only` & `Cmd+Y` & `spawn_token` & `RaiseWindow` 测试、Windows 宿主测试全部通过且 `runtime_clean=1`、零资源泄漏。
- **B 类判定器**：
  - **人口权威来源**：① `src/` 全部 `.mbt` 文件（由 `scripts/check-rc-cleanup.sh` 扫描）；② `src/spine_native/spine_native.mbt` 全部 `#export_name(...)` 声明（由 `scripts/audit-native-symbols.mjs` 经 `collectAllExpectedExports` 自动派生）。
  - **信任基**：MoonBit 1.0 工具链、`clang`/`nm`/`dumpbin.exe`、本仓既有门禁脚本 `scripts/check-rc-cleanup.sh` 与 `scripts/audit-native-symbols.mjs`。
  - **未知即失败**：`check-rc-cleanup.sh` 要求 `violations=0 unknown=0`；`audit-native-symbols.mjs` 要求 `moonbit_init=1` 且 `exported=N/N`（缺 1 符号即非零退出）。
  - **残余容忍**：`0`（抄录自 Task 价值判断）。
  - **资格化方式**：`scripts/check-rc-cleanup.sh --self-test`（24 项正反夹具，`negative_rejected=19 positive_passed=5`）与 `scripts/test-external-app.sh` 中剥离符号负向拒收自检。
- **一次真实切片上的运行（`d0` 基线）**：
  - A 类切片：`moon test --target native --deny-warn ./src/app`（`120/120` 通过，`0` 失败，`0` 未知，`7s`，单位成本约 `0.058s/用例`；证据：`evidence/d0/slice_iso_app.log`）。
  - B 类切片 1：`check-rc-cleanup.sh`（`42` 文件、`35` 结构体、`2` 闭包枚举，`pass=37 fail=0 unknown=0`，`<1s`，`self-test 24/24`；证据：`evidence/d0/slice_check_rc.log`）。
  - B 类切片 2：`audit-native-symbols.mjs`（`57/57` 导出、`moonbit_init=1`，`0` 缺失，`0` 未知，`11s` 含 release 构建，单位成本 `~0.19s/符号`；证据：`evidence/d0/slice_symbols_and_iso.log`）。

### 契约 C-02（核心目标 2：安全点外部排空与 `NativeSurfaceSlot` 混合交互）
- **适用条件、应有结果与结束依据**：适用于 `prism_spine_bridge` 全部 C -> MoonBit 导出入口、`prism_macos_host_t`、`prism_macos_app_t`、Layer-1 `NativeSurfaceSlot` 与 Layer-2 `PrismOverlayHostView`。应有结果：四维忙态精准报告；并发 `schedule_external_drain` + 析构零 UAF；单轮快照有界排空且在同周期渲染；`request_focus_native_slot` 清零内部焦点且无 `focus_pullback` 震荡；`try_handle_key_equivalent` 去重、忙态保护、延迟副作用非重入；活跃浮层悬停光标不被底层外部视图篡改。全部 A/B 类检查零失败、零泄漏时结束。
- **A 类命令与预期**：
  - `moon test --target native --deny-warn ./src/app` + `js`/`wasm-gc`：正向聚焦槽位清零内部焦点与生命周期发射单测全绿。
  - `PRISM_C11=required PRISM_MACOS=required PRISM_WINDOWS=auto bash scripts/test-native-hosts.sh`：C11 `prism_bridge_is_in_dispatch` 测试、macOS 忙态/并发排空析构/有界快照同周期渲染/正向聚焦/预按键去重/浮层悬停光标遮挡与 200 轮长稳压测全部通过，所有全局存活计数（`app_live`、`ct_live`、`image_live`、`video_live`、`bytes_rc`）严格归零。
- **B 类判定器**：同 `C-01`（`check-rc-cleanup.sh`、`audit-native-symbols.mjs` 与 `invalidate-stale-native-stubs.sh --self-test`）。
- **一次真实切片上的运行（`d0` 基线）**：
  - A 类切片：`PRISM_C11=required PRISM_MACOS=required PRISM_WINDOWS=auto bash scripts/test-native-hosts.sh` 全量通过（涵盖 C11 + macOS 全量测试 + 200/250 轮长稳 + 外部应用，`117s`，样本数远超 `>=5`；证据：`evidence/d0/slice_native_hosts.log`）。
  - B 类切片：`invalidate-stale-native-stubs.sh --self-test`（`7/7` 通过，`0` 失败，`0` 未知，`<1s`；证据：`evidence/d0/slice_stub_invalidation.log`）。

### 契约 C-03（核心目标 3：视频 `BT.601`/`BT.709` 矩阵、嵌入式宿主工具链与三平台发布）
- **适用条件、应有结果与结束依据**：适用于 `prism_macos_video.{h,m}` 全部 NV12/CVPixelBuffer 提交路径、`scripts/build-macos-host-lib.sh`、`scripts/build-macos-app.sh`、权威文档 4 份及全仓非二进制文件、以及 GitHub Actions 三平台 CI 流水线。应有结果：`BT.601` 有限/全范围 NV12 GPU 像素回读零色偏且默认 `BT.709` 无回归；无头 CLI 通过 `build-macos-host-lib.sh` 缓存构建并运行通过；`--extra-cxxflags` 仅作用于 C++/ObjC++ 单元；文档与符号数同步且零私有路径/业务名；三平台 PR CI 全绿并 `--merge` 合入 `origin/main`。
- **A 类命令与预期**：
  - `PRISM_C11=required PRISM_MACOS=required PRISM_WINDOWS=auto bash scripts/test-native-hosts.sh`（含 `BT.601`/`BT.709` GPU 像素回读单测与 `scripts/test-external-app.sh` 无头 CLI & `--extra-cxxflags` 测试）。
  - 五大发布门禁：`bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`bash scripts/check-rc-cleanup.sh`、`bash scripts/test-external-app.sh`、`bash scripts/verify-clean-clone.sh` 全部退出 `0`。
  - GitHub Actions PR CI：`ubuntu-latest`、`macos-latest`、`windows-latest` 三平台全部 `pass`，`gh pr merge --merge` 合入 `origin/main`。
- **B 类判定器**：
  - **人口权威来源**：`scripts/check-docs.sh` 扫描的 4 份权威文档 + `src/` + `scripts/` + `platforms/` + `.github/` 全量非二进制文件，以及 `audit-native-symbols.mjs` 的全量 `#export_name` 符号集合。
  - **信任基**：`scripts/check-docs.sh`、`scripts/check-rc-cleanup.sh`、`scripts/audit-native-symbols.mjs`、GitHub Actions 三平台运行器。
  - **未知即失败**：`check-docs.sh` 发现任一坏链/私有路径/骨架残留/根包多导出/协议泄漏即退出 `1`。
  - **残余容忍**：`0`（抄录自 Task 价值判断）。
  - **资格化方式**：`scripts/check-docs.sh` 自带全量扫描校验，`scripts/test-external-app.sh` 自带负向参数拒收与剥离符号拒收校验。
- **一次真实切片上的运行（`d0` 基线）**：
  - B 类切片：`scripts/check-docs.sh`（`docs=4 links=81 scanned_files=186 root_pub=1 app_leaks=0`，`pass=186 fail=0 unknown=0`，`<1s`；证据：`evidence/d0/slice_check_docs.log`）。
  - A 类外部构建切片：`scripts/test-external-app.sh`（随 `test-native-hosts.sh` 执行，`EXTERNAL_APP_INTEGRATION_PASS os=Darwin moonbit_init=1 exported=57/57 extra_exports=moonbit_init=1 exported=60/60`，负向检查 `8/8` 通过；证据：`evidence/d0/slice_native_hosts.log`）。

## 6. 圈计划

进度量：`milestones_completed(up)`（已完成里程碑数，目标 `5`，初值 `0`；各里程碑内细项通过完成条件清单由验收者逐条核对）。

| 里程碑 | 覆盖要求 | 前置 | 退休风险 | 预计圈数 | 状态 |
|---|---|---|---|---|---|
| `M-01`（竖切） | `REQ-01`、`REQ-02` | 无 | `R-03` | 1–2 | 已完成 |
| `M-02` | `REQ-03` | `M-01` | `R-04` | 1 | 已完成 |
| `M-03` | `REQ-04` | `M-02` | `R-05` | 1 | 已完成 |
| `M-04` | `REQ-05`、`REQ-06` | `M-03` | 无 | 1 | 已完成 |
| `M-05` | `REQ-07` | `M-04` | `R-06` | 1 | 已完成 |

### `M-01`（竖切）：挂载前多窗口上下文透传、生命周期 v3 扩展与只读编辑器双端协同
- **可观察结果**：`root(ctx)` 首行读取真实预分配 `WindowHandle` 与 `spawn_token`；带令牌开窗与跨窗口置顶穿透 MoonBit -> `spine_native`（ABI v3 向后兼容 v1/v2）-> `prism_spine_bridge` -> macOS & Windows 宿主；macOS `read_only` 编辑器不激活 `NSTextInputContext` / 不闪烁 / 不拦截 `Cmd+X/V/Z/Shift+Z` / `Cmd+Y` 按 `can_redo()` 条件放行 / 支持 `Cmd+A/C`；Windows 宿主同步适配新增分支、Win32 置顶与 `read_only` `Ctrl+A/C` 协同。
- **验收命令**：`bash scripts/update-mbti.sh`（零漂移）、`bash scripts/ci.sh`（含 `check-docs.sh`、`check-rc-cleanup.sh`、`test-native-hosts.sh`、`test-external-app.sh`）。
- **量反映不了的完成条件**：① 三后端（`native`/`js`/`wasm-gc`）同构单测覆盖 `root(ctx)` 首行 `window_handle`/`spawn_token`、多窗口槽位复用、`request_open_window(spawn_token)`、`request_raise_window`；② C11 单测覆盖 v1/v2/v3 生命周期 vtable 向后兼容与 `prism_window_create*_with_token`（符号审计 `59/59`、`moonbit_init=1`）；③ macOS 宿主单测覆盖 `spawn_token` 透传、`prism_macos_app_set_open_window_with_token_hook` 与旧钩子兼容、`RaiseWindow`、`read_only` 编辑器全部 5 项 IME/闪烁/按键协同；④ Windows 宿主与 `test_windows_host.cpp` 完成编译安全同步适配并通过 `WINDOWS_STATIC_OK`；⑤ 四只读上游零污染。
- **初始步划分**：`M-01.S1`（单步可执行竖切：实现 `D-01` 与 `D-02` 全部 MoonBit/C11/macOS/Windows 改动与测试，通过 `ci.sh` 并提交检查点，标 `M-01` 为 `待审`）。

### `M-02`：统一 Spine 忙态守卫与析构安全有界快照外部排空
- **可观察结果**：`prism_bridge_is_in_dispatch()` 覆盖所有 C -> MoonBit 调用；`prism_macos_host_is_busy` 与 `prism_macos_app_is_busy` 覆盖四维忙态；`prism_macos_app_schedule_external_drain` 跨线程并发调用与 `prism_macos_app_destroy` 竞态零 UAF；`app_wake_source_perform` 与 `pump_once` 在渲染脏窗前于安全点执行 `pre_tick_fn` + 有界快照外部排空并在同一次唤醒周期渲染脏窗，且 `pre_tick_calls == post_tick_calls` 保持成立。
- **验收命令**：`bash scripts/ci.sh`（重点运行 C11 `prism_bridge_is_in_dispatch` 测试与 macOS 多线程并发调度/析构/有界快照同周期渲染测试）。
- **量反映不了的完成条件**：① C11 单测验证全部桥接入口在回调栈内 `prism_bridge_is_in_dispatch() == 1`、返回后（含错误分支）归 `0`；② macOS 单测覆盖四维 `is_busy`、多后台线程并发调度 + `destroy` 压力无 UAF、排空内自重入入队留待下轮不死循环、排空标脏在同一次唤醒周期直接完成渲染且 `app_live == 0`。
- **初始步划分**：`M-02.S1`（实现 `D-03` 全部代码与压测，通过 `ci.sh` 并标 `M-02` 为 `待审`）。

### `M-03`：`NativeSurfaceSlot` 正向聚焦、去重预按键快捷键 C-ABI 与 Layer-2 浮层悬停光标屏蔽
- **可观察结果**：`ViewCtx::request_focus_native_slot(slot_id)` 清零内部焦点并在帧后安全点将 `NSWindow.firstResponder` 交给 `externalView` 且下一帧零拉回震荡（Windows 同步兼容）；`prism_macos_host_try_handle_key_equivalent` 去重防双发、忙态返回 `0`、消费快捷键后延迟全部副作用至非重入安全点并同步返回 `1`；Layer-2 `PrismOverlayHostView` 追踪区在活跃浮层上拦截 `mouseMoved:` / `cursorUpdate:` 阻断底层 `ExternalView` 篡改光标。
- **验收命令**：`bash scripts/ci.sh`（覆盖三后端同构测试、C11 往返与 macOS 真实/离屏宿主及 200 轮长稳压测）。
- **量反映不了的完成条件**：① 同构单测验证 `request_focus_native_slot` 有效/隐藏/非法 `slot_id` 边界与内部焦点彻底清零；② macOS 单测覆盖正向聚焦无 `focus_pullback`、`try_handle_key_equivalent` 命中 `key_equiv_dedup` 返回 `0`、忙态返回 `0`、`ExternalView` 聚焦下 `Ctrl+Tab`/`F1..F12`/`Alt+Arrow`/`Escape` 消费后不触发栈内拉回/渲染而于下一安全点生效、既有 `F02` 去重零回归；③ macOS 单测验证活跃浮层上 `mouseMoved:`/`cursorUpdate:` 保持 Prism 光标且非浮层区透传，200 轮长稳零泄漏。
- **初始步划分**：`M-03.S1`（实现 `D-04` 全部代码与测试，通过 `ci.sh` 并标 `M-03` 为 `待审`）。

### `M-04`：硬件视频 `BT.601`/`BT.709` 色彩矩阵、官方嵌入式宿主工具链与文档同步
- **可观察结果**：`prism_macos_video.{h,m}` 支持 `BT.601`/`BT.709` 色彩矩阵与 `submit_video_nv12_with_matrix`；`scripts/build-macos-host-lib.sh` 与 `scripts/build-macos-app.sh --extra-cxxflags` 落地并通过外部无头 CLI 及 C++20 隔离端到端实跑；权威文档与导出符号计数（`59`）同步且零私有路径/业务名。
- **验收命令**：`bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`bash scripts/check-rc-cleanup.sh`、`bash scripts/test-external-app.sh`。
- **量反映不了的完成条件**：① macOS GPU 像素回读单测覆盖 `BT.601` 有限范围与全范围 NV12 彩条/纯色零色偏、默认 `BT.709` 零回归、`CVBufferSetAttachment` 一致性与 `video_live == 0`；② `scripts/test-external-app.sh` 覆盖 `build-macos-host-lib.sh` 冷/热缓存命中、`--print-cflags`/`--print-ldflags` 无头 CLI 编跑与 `--extra-cxxflags "-std=c++20 -fno-exceptions -fno-rtti"` 隔离测试；③ `README.mbt.md`（与 `src/README.mbt.md` 一致）、`docs/agent-project-profile.md`、`docs/desktop-architecture-overview.md` 同步更新并通过 `check-docs.sh`。
- **初始步划分**：`M-04.S1`（实现 `D-05` 与 `D-06` 全部代码、脚本、测试与文档同步，通过四项门禁并标 `M-04` 为 `待审`）。

### `M-05`：合入 `origin/main` 与三平台 PR CI 发布闭环
- **可观察结果**：分支合并最新 `origin/main`，本地五门禁全绿，PR 在 GitHub Actions `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台全绿并 `--merge` 合入 `origin/main`；验收者在 `origin/main` 干净克隆上复验通过。
- **验收命令**：`bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`bash scripts/check-rc-cleanup.sh`、`bash scripts/test-external-app.sh`、`bash scripts/verify-clean-clone.sh`、`gh pr checks prism-multiwindow-context-external-drain-and-embedder-host --watch`。
- **量反映不了的完成条件**：① `origin/main` 无 rebase 合并且工作树零冲突；② 本地五门禁全绿；③ PR 三平台检查注册后 `--watch` 全绿并 `gh pr merge --merge`（不传 `--delete-branch`）合入 `origin/main`；④ `origin/main` 干净克隆与 CI 运行记录由验收者独立复验通过。
- **初始步划分**：`M-05.S1`（合并 `origin/main` -> 跑通本地五门禁 -> 推分支建 PR -> 守望三平台全绿 -> `--merge` 合入 `origin/main` 并标 `M-05` 为 `待审`）。

## 7. 估算与硬预算

- **预计总圈数 `C = 6`**（5 个主实现/发布里程碑各 1 圈 + 1 圈局部返工缓冲）。
- **估算假设与单位成本来源**：引用本项目上一任务 `Q-01`（`docs/prism-reactive-lists-focus-theme-and-widgets/retro.md` 终态总结）实测单位成本：常规非 CI 工作者步均值 `~14.8 分钟/步`，局部返工 `~5.8 分钟/次`，独立验收者 `~7.9 分钟/圈`，CI 合入步（含三平台等待）`~35 分钟`，运行期复评率 `0/7 = 0%`。结合 `d0` 基线门禁实测（`iso_app=7s`、`symbol_audit=11s`、`native_hosts+external_app=117s`），预计本任务总活动墙钟约 `2.0–2.8 小时`；下一次核对点：`M-01` 验收完成后对照实际工作者/验收者墙钟校核剩余估算。
- **用户硬预算**：付费验证上限 `$0`（来源：Task 价值判断；已用量 `$0`）；首次立项修订轮数上限 `design-round <= 3`（已用 `0`）。
