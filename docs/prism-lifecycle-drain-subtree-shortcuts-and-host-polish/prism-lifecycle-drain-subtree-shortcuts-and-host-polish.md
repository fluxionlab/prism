# 设计：Run-Once 首帧生命周期排空、子树快捷键原语、Windows/macOS 宿主收口与文档门禁闭环

```text
status: 已完成
design-round: 0/3
cycle: 7/8
current-milestone: M-04
milestones: 4/4
risks: 4/4
progress: m04_merge_gates_remaining(down): 2, 1, 0 || 3, 2, 1, 0 || 2, 0 || 1, 0
reentries: 0
next-step: 无（全部里程碑已完成并合入 origin/main）
```

## 1. 背景与基线

- **仓库与基线提交**：隔离 worktree `/Users/draco/Work/fluxionlab/prism/prism-lifecycle-drain-subtree-shortcuts-and-host-polish`，分支 `prism-lifecycle-drain-subtree-shortcuts-and-host-polish`，基线提交 `fe7a7459dfec7d190f33c1edecb0edc49c71938b`（与 `origin/main` 对齐），工作树干净。
- **工具链与四只读上游基线**：
  - MoonBit：`moon 0.1.20261207 (454d7df 2026-12-07)`；Node：`v26.13.0`；宿主 OS：macOS (Darwin)。
  - `.deps/delta`：`7a803b7c2da4c4f4e5f927fd14d47aaf78712b8e`（只读）
  - `.deps/layout`：`4639a577273d97fd9635fa73a875f631819d268f`（只读）
  - `.deps/locus`：`d160a940a47f9b01c1176d46c8dadd35060de174`（只读）
  - `.deps/headless`：`c0b970aba56d39059986fb3fc1bf9ca65e6ab001`（只读）
- **基线实测结果（证据位于 `docs/prism-lifecycle-drain-subtree-shortcuts-and-host-polish/evidence/d0/`）**：
  - `moon test --target native` 全 11 包：`342/342` 通过，墙钟 `6.74s`；核心 4 包切片（`focus`/`widgets`/`app`/`spine_native`）：`189/189` 通过，墙钟 `10.78s`（`evidence/d0/moon-test-slice.log`）。
  - `bash scripts/test-native-hosts.sh`：`C11_ROUNDTRIP_PASS tests=53`、`MACOS_HOST_PASS tests=117`、2 项 `MACOS_DEMO_SMOKE_PASS`、`WINDOWS_STATIC_OK`、`Archive symbol audit OK: moonbit_init=1 exported=59/59`、`EXTERNAL_APP_INTEGRATION_PASS`，全套墙钟 `2m33s`（`evidence/d0/native-hosts-baseline.log`）。
  - `bash scripts/check-docs.sh`：`DOCS_CHECK_PASS docs=4 links=59 scanned_files=190 root_pub=1 app_leaks=0`（`evidence/d0/check-docs-baseline.log`）。
  - `bash scripts/check-rc-cleanup.sh`：`RC_CLEANUP_PASS files=42 audited_structs=35 closure_enums=2 violations=0 unknown=0`（`evidence/d0/check-rc-baseline.log`）。
- **源码现状核实**：
  - `src/spine_native/spine_native.mbt` 在 `attach_window_handle`（`L2714-2740`）后注册实时 `lifecycle_hook`，但 `window_render_frame`（`L4067-4104`）、`window_dispatch_event_only_wire`（`L4111-4157`）与 `window_dispatch_event_wire`（`L4162-4205`）均未调用 `registry.desktop.drain_window_lifecycle_requests(handle)`；`platforms/windows/prism_windows_host.cpp:6809-6820` 未注册 `request_set_window_title` 与 `request_close_window`。
  - `platforms/windows/prism_windows_host.cpp` 的 `imm_ops` 尚无 `associate_context_ex`，`WM_IME_STARTCOMPOSITION`（`L1576-1582`）未按 `has_focused_editor` 守卫；`scripts/test-native-hosts.sh:586` 与 `scripts/build-windows-app.sh:445` 均已链接 `imm32.lib`。
  - `src/focus/types.mbt:276-280` `ShortcutScope` 为 `Node(FocusId) | Trap(TrapId) | Global`，`FocusManager::dispatch_key`（`src/focus/manager.mbt:3149-3419`）尚无 `AfterBubble` 阶段；`BoxBuilder`（`src/app/blueprint.mbt:2242-2603`）已持有 `box_focus_group` 但未公开 `focus_group()` / `focusable(...)` / `tab_index(...)`。
  - `SplitPaneConfig`（`src/widgets/split_pane.mbt:36-50`）尚无 `max_second`；`Popover::reconcile_auto_size_from_layout`（`src/widgets/popover.mbt:386-396`）与 `Tooltip`（`src/widgets/tooltip.mbt:495-505`）收紧宽度时把未折行高度锁入 `max_height`。
  - `src/app/facade.mbt:1344-1445` `text_editor` 直接把 `focus_id`/`a11y_id`/`TreeSlotNode` 叶子绑定在父 `ctx.owner`；`AppSession::render_frame_wire`（`src/app/session.mbt:1095, 1125, 1154, 1200`）未用 `with_deferred_focus_fallback` 包裹 `scheduler.flush()`；`BoxBuilder::children`（`src/app/blueprint.mbt:2546-2554`）按调用时刻冻结 `parent_a11y`。
  - `platforms/macos/prism_macos_host.m` 中 `PrismHostView`（`L1596-1642`）与 `PrismOverlayHostView`（`L2844-2870`）双装 `NSTrackingMouseMoved` 且后者转发 `[h->view mouseMoved:event]` 造成双发，`macos_apply_cursor`（`L5274-5295`）与 `resetCursorRects`（`L1627-1632`）覆盖未遮挡 `NativeSurfaceSlot` 光标；`scripts/check-docs.sh:25-30` 未纳入 `src/guide.mbt.md` 且未校验 HTML `href`/`src` 与规范 GitHub URL。

## 2. 目标与完成定义

| Task 目标 / 编号要求 | 承重核心目标 | 确立方式 | 覆盖里程碑 |
|---|---|---|---|
| 核心目标 1 / 要求 1 `[PRISM-P1-01]` | 核心目标 1 | A 类：C11（`test_c11_roundtrip.c`）、macOS（`test_macos_host.m`）、Windows（`test_windows_host.cpp` + `windows-latest` CI）首帧 6/8 类 `WindowLifecycleRequest` 精确执行 1 次回归测试，含非重入与零泄漏断言 | `M-01`、`M-04` |
| 核心目标 1 / 要求 2 `[PRISM-P1-02]` | 核心目标 1 | A 类：Windows 宿主 `imm_ops` 注入测试验证 `read_only`/非编辑/可编辑焦点切换时 `HIMC` 解绑/恢复计数、字母键零误触发 IME 及销毁前恢复默认关联（`windows-latest` CI 实测 + 本机 `WINDOWS_STATIC_OK` 静态校验） | `M-01`、`M-04` |
| 核心目标 2 / 要求 3 `[2B-03]` | 核心目标 2 | A 类：`src/focus/` 与 `src/app/` 三后端（`native`/`js`/`wasm-gc`）交互矩阵测试（IME `Escape` / 二级浮层 `on_key` + `NodeRemoved` 回退到面板根 / `ShortcutScope::subtree + AfterBubble` / 兄弟窗格隔离 / `Tab` 环排除 `tab_index=-1`） | `M-02`、`M-04` |
| 核心目标 2 / 要求 4 `[2B-04]` + `[PRISM-P2-03]` | 核心目标 2 | A 类：`src/widgets/` 与 `src/app/` 三后端单测覆盖 `SplitPaneConfig.max_second` 全入口对称夹紧，以及 `Popover`/`Tooltip` `auto_size` 超宽折行展开与打开期响应式文本更新重测 | `M-02`、`M-04` |
| 核心目标 2 / 要求 5 `[2B-05]` + `[2B-06]` + `[PRISM-P2-02]` | 核心目标 2 | A 类 + B 类：`src/app/` 与 `src/editor/` 三后端单测覆盖 `resync_bound_value`（含 IME 保护）、`MountedTextEditor::dispose` ↔ `TextEditorView::dispose` 双向幂等销毁零残留、同帧多槽焦点回退合并、`BoxBuilder::a11y`/`children` 双向链式等价（含动态槽与透传盒）；B 类 `scripts/check-rc-cleanup.sh` 保持 `violations=0 unknown=0` | `M-02`、`M-04` |
| 核心目标 1, 3 / 要求 6 `[PRISM-P2-04]` + `[PRISM-P2-01]` | 核心目标 1、3 | A 类：macOS 宿主测试断言活跃浮层命中时真实双 `NSTrackingArea` 交付仅派发 1 次 `PointerMove`、未遮挡 `NativeSurfaceSlot` 外部光标不被覆写、浮层遮挡时光标被接管；B 类：增强版 `scripts/check-docs.sh` 覆盖 `src/guide.mbt.md`、HTML `href`/`src`、规范 GitHub/raw URL 本地路径映射并经正反对照资格化 | `M-03`、`M-04` |
| 核心目标 1, 2, 3 / 要求 7 | 核心目标 1、2、3 | B 类 + A 类：本地五道门禁（`ci.sh`、`check-docs.sh`、`check-rc-cleanup.sh`、`test-external-app.sh`、`verify-clean-clone.sh`）与 GitHub PR 三平台 CI 全绿，PR 合入 `origin/main` 后由验收者在 `origin/main` 干净克隆上核验 | `M-01`–`M-04` |

**完成定义**：全部核心目标（1–3）的验收契约通过、全部风险（`R-01`–`R-04`）状态为 `已退休`、全部里程碑（`M-01`–`M-04`）状态为 `已完成`，且分支经三平台全绿 PR 合入 `origin/main`。

## 3. 决定登记

- **`D-01`（Run-Once 首帧生命周期两阶段非重入排空与 Windows 标题/关闭回调补齐）**
  - **结论**：
    1. 在 `src/spine_native/spine_native.mbt` 新增私有辅助函数 `drain_window_lifecycle_guarded(window_handle : UInt64, handle : @wire.WindowHandle)`：仅当 `registry.desktop.is_window_alive(handle)`（或销毁前刚出队的尾账）时调用 `registry.desktop.drain_window_lifecycle_requests(handle)` 并按 FIFO 顺序逐条转发至 `window_lifecycle_request_guarded(window_handle, req)`。在 `window_render_frame`（紧随 `emit_window_native_slot_guarded` 之后）、`window_dispatch_event_wire`（紧随 `emit_window_native_slot_guarded` 之后）及 `window_dispatch_event_only_wire`（`Ok(None)` 路径与 `Ok(Some(_))` 紧随 `emit_window_native_slot_guarded` 之后）调用该辅助函数；严禁在 `attach_window_handle` 或宿主 `create` 中提前排空。
    2. 保持 macOS（`prism_macos_host_commit_pending_frame -> macos_drain_deferred_lifecycle`）与 Windows（`prism_windows_host_render_frame -> win_sync_post_dispatch_state -> win_drain_pending_lifecycle`）第二阶段既有非重入执行点不变。
    3. 在 `platforms/windows/prism_windows_host.cpp` 扩展 `prism_win_deferred_lifecycle_kind` 新增 `SetWindowTitle`（携带 UTF-8/UTF-16 标题缓冲）与 `CloseWindow`（携带 `force` 标志），在 `prism_bridge_window_set_lifecycle_callbacks` 注册 `request_set_window_title` 与 `request_close_window` 入队回调；在 `win_drain_pending_lifecycle` 中执行 `SetWindowTextW`（复用标题设置逻辑并递增计数/更新状态）与延迟 `PostMessageW(hwnd, WM_CLOSE, 0, 0)`（无 `hwnd` 或配置关闭钩子时触发对应钩子/记录标志）。
  - **理由**：在 `create_window*` 期间 C 侧 `entry->has_lifecycle == 0` 且宿主尚未绑定 `enable_native_slots` / `prism_macos_app_attach_window` / 外部槽位观察者；等到首帧 `render_frame`（或先行的 `dispatch_event*`）时 `has_lifecycle == 1` 且原生槽更新已就绪，C 侧回调安全入队、第二阶段在 `ack_frame` 后非重入执行，零提前重入、零丢失。
  - **证据**：`src/spine_native/spine_native.mbt:2714-2740, 4067-4205`、`platforms/shared/prism_spine_bridge.c:391-618, 1567-1590`、`platforms/windows/prism_windows_host.cpp:250-265, 2254-2318, 6809-6820`。
  - **被否替代方案**：在 `attach_window_handle` 或 `set_lifecycle_callbacks` 内立刻执行 -> 违背 Task 要求 1 红线，会导致 `PRISM_ERR_NO_VTABLE` 或在外部观察者与原生槽绑定前提前执行。
  - **返工后果**：若两阶段顺序错位，将导致 `FocusNativeSlot` / `OpenWindow` 在宿主未就绪时失败或重入，需重调 `spine_native` 与双端宿主回调时序（限于 `M-01` 内发现并关闭）。

- **`D-02`（Windows `read_only` 与非编辑焦点 `HIMC` 动态解绑及可测试注入接口）**
  - **结论**：
    1. 在 `platforms/windows/prism_windows_host.h` 的 `prism_win_imm_ops_t` 尾部新增可选函数指针 `BOOL (*associate_context_ex)(HWND hwnd, HIMC himc, DWORD flags, void *ctx)`（`NULL` 时默认调用真实 Win32 `ImmAssociateContextEx`，保持旧结构体零初始化向后兼容），在 `prism_windows_host_stats_t` 中记录 `himc_disassociate_count` / `himc_restore_count` / `ime_start_blocked_count`（便于无头与 `windows-latest` 断言）。
    2. 在 `platforms/windows/prism_windows_host.cpp` 维护 `int32_t ime_context_disabled` 幂等状态位与统一辅助函数 `win_sync_ime_context(prism_windows_host_t *host)`：当 `host->hwnd != NULL` 时，若 `host->has_focused_editor == 0` 且 `!host->ime_context_disabled`，调用 `associate_context_ex(hwnd, NULL, 0)` 并置 `ime_context_disabled = 1`；若 `host->has_focused_editor != 0` 且 `host->ime_context_disabled`，调用 `associate_context_ex(hwnd, NULL, IACE_DEFAULT)` 并置 `ime_context_disabled = 0`。
    3. 在 `win_sync_focused_editor_and_blink`、`win_sync_post_dispatch_state`（改为复用 `win_sync_focused_editor_and_blink` 或调用 `win_sync_ime_context`）与 `WM_SETFOCUS` 中统一同步；在 `WM_IME_STARTCOMPOSITION` 开头校验 `if (!host->has_focused_editor)`，为真时确保解绑、递增 `ime_start_blocked_count` 且不置 `host->ime_composing = 1` 直接返回 `0`；在窗口关闭/销毁（`DestroyWindow` 前）若 `ime_context_disabled != 0` 恢复 `IACE_DEFAULT`。
  - **理由**：幂等状态位避免每帧重复调用 `ImmAssociateContextEx`，可注入 `associate_context_ex` 使 `en-US` 无头 `windows-latest` CI 也能 100% 确定性验证解绑/恢复调用序列与真实 `WM_IME_STARTCOMPOSITION` 拦截，同时默认路径直连真实 `imm32.lib` API。
  - **证据**：`platforms/windows/prism_windows_host.cpp:491-528, 1352-1362, 1576-1582, 2400-2417, 6358-6360, 8655-8715`、`scripts/test-native-hosts.sh:586`。
  - **被否替代方案**：仅在 `WM_IME_STARTCOMPOSITION` 返回 0 而不调 `ImmAssociateContextEx` -> Windows 仍会激活中文/日文 IME 候选条并吞掉物理字母键，无法满足要求 2。
  - **返工后果**：若遗漏某条焦点同步路径（如 `win_sync_post_dispatch_state`），会在键盘切换只读编辑器后漏解绑 `HIMC`，通过 `M-01` 多路径切换单测直接拦截。

- **`D-03`（子树快捷键构造器、`ShortcutPhase::AfterBubble` 与 `BoxBuilder` 容器焦点原语）**
  - **结论**：
    1. `src/focus/types.mbt`：保持 `ShortcutScope` 现有 3 变体不变，新增 `pub fn ShortcutScope::subtree(root : FocusId) -> ShortcutScope { ShortcutScope::Node(root) }`；新增 `pub(all) enum ShortcutPhase { BeforeCapture; AfterBubble }`（派生 `Eq, Show`）。
    2. `src/focus/manager.mbt`：`ShortcutEntry` 增加 `phase : ShortcutPhase`；`FocusManager::register_shortcut` 新增可选参数 `phase? : ShortcutPhase = BeforeCapture`；将 Phase 1 快捷键匹配逻辑抽为共享内部辅助 `dispatch_shortcuts_for_phase(self, event, target_phase, ...)`，在 `dispatch_key` 中 Phase 1 调用 `BeforeCapture`，Phase 2（2a 捕获 -> 2b 目标 -> 2c 默认/编辑器 -> 2d 冒泡）均未消费且未 `default_prevented` 时，在 Phase 3（`Tab`/`Shift+Tab`/方向键漫游）之前调用 `AfterBubble`；两个阶段统一严格遵守 `ignore_during_ime`、`editor_filter` 与活跃焦点陷阱 `block_global_shortcuts`。
    3. `src/app/facade.mbt`：`ViewCtx::register_shortcut` 与 `ViewCtx::register_command_shortcut` 新增可选参数 `phase? : @focus.ShortcutPhase = @focus.ShortcutPhase::BeforeCapture` 并透传 `target?` 与 `phase?`。
    4. `src/app/blueprint.mbt`：`BoxBuilder` 新增 `pub fn BoxBuilder::focus_group(self) -> @focus.FocusId`、`pub fn BoxBuilder::focusable(self, enabled : Bool) -> Unit`（调用 `focus.set_focusable(self.box_focus_group, enabled)` 并同步绑定 `scene_node` 映射，以便点击面板空白背景时在 `PointerDown` 命中该 `box` 容器且未被子控件消费时自动将焦点移至该容器根）与 `pub fn BoxBuilder::tab_index(self, index : Int32) -> Unit`（调用 `focus.set_tab_index(self.box_focus_group, index)`，支持 `tab_index=-1` 排除 `Tab` 环但允许程序聚焦、点击空白背景聚焦及 `NodeRemoved` 祖先回退）。
  - **理由**：复用 `ShortcutScope::Node(FocusId)` 既有 `build_bubble_path` 子树特异性匹配与节点销毁自动清理逻辑，不破坏下游穷举匹配；共享 `dispatch_shortcuts_for_phase` 消除 `BeforeCapture` / `AfterBubble` 逻辑漂移；点击可聚焦 `BoxBuilder` 空白背景自动聚焦容器根确保面板交互矩阵开箱即用。
  - **证据**：`src/focus/types.mbt:276-280`、`src/focus/manager.mbt:1089, 1137, 2935-2980, 3149-3419`、`src/app/blueprint.mbt:825-860, 2242-2285`。
  - **被否替代方案**：给 `ShortcutScope` 新增 `Subtree(FocusId)` 变体 -> 破坏下游 `match scope` 穷举且与 `Node(FocusId)` 语义重复，违反要求 3 明文约定。
  - **返工后果**：若 `BoxBuilder::focusable(true)` 的点击聚焦与子控件点击聚焦抢占顺序不当，会导致点击内部编辑器时焦点被外层容器夺走——须在 `PointerDown` 冒泡到自身且仅当目标为该 `box` 自身（或无更深可聚焦后代被聚焦）时才聚焦，由 `M-02.1` 面板嵌套编辑器点击矩阵测试守卫。

- **`D-04`（`SplitPane` `max_second` 对称限宽与 `Popover`/`Tooltip` `auto_size` 多行折行及打开期响应式重测）**
  - **结论**：
    1. `src/widgets/split_pane.mbt` 与 `src/app/facade.mbt`：`SplitPaneConfig` 新增 `max_second : Double?`（`::new` 新增 `max_second? : Double? = None`，负数/非有限值经既有 `sanitize_optional_non_negative` 规则净化）；`compute_split_geometry` 在 `SplitSizedPane::First` 模式引入 `lo_from_max_second = match max_second { Some(ms) => max(0.0, available - ms); None => 0.0 }` 与 `min_first` 协同夹紧，在 `SplitSizedPane::Second` 模式将 `hi_second` 同时受 `max_second` 约束，确保拖拽、代码设值（`set_first_size`/`set_second_size`）与容器缩放全部对称夹紧；`@app.split_pane` 透传 `max_second?`。
    2. `src/widgets/popover.mbt` 与 `src/widgets/tooltip.mbt`：在 `reconcile_auto_size_from_layout` 中，当 `placed.rect.width() + 1e-6 < measured_size.width()`（宽度需收紧以触发折行）时，**仅将 `max_width` 收紧为 `panel_local_rect.width()`，而 `max_height` 保持 `compute_auto_size_max_bounds(...)` 给出的配置/视口可用高度上限**（仅当同时高度本身已超上限 `placed.rect.height() + 1e-6 < measured_size.height()` 时才夹紧高度到 `panel_local_rect.height()`）；在 `reposition()` 与打开期间检测到内容节点/子文本在宽松/收紧后尺寸变更（或内容布局脏位触发 `panel_layout` 重新提交尺寸）时，若当前处于曾收紧状态且内容发生变化，自动恢复 `compute_auto_size_max_bounds(...)` 并标脏触发新一轮两趟收敛，避免打开期间动态增长/缩短的文本卡死在旧窄框。
  - **理由**：首趟未折行时 `measured_size.height()` 是单行高度，将其写进 `max_height` 会锁死第二趟折行展开；将交叉轴上限解耦为配置/视口 `max_h` 彻底消除截断，并在打开期响应内容变更。
  - **证据**：`src/widgets/split_pane.mbt:161-285`、`src/widgets/popover.mbt:292-399`、`src/widgets/tooltip.mbt:406-508`。
  - **被否替代方案**：在 `Popover`/`Tooltip` 每次 `sync_layout` 无条件重置为宽松 `max_bounds` -> 会导致每帧无谓重排与无限 2-pass 振荡；仅在内容实际变化或 `reposition`/viewport 变化时才放宽可保证静止帧 0 重排与有界 2-pass 收敛（见 `R-03`）。
  - **返工后果**：若打开期放宽条件写得过宽会引起收敛抖动，由 `M-02.2` 单测断言静止帧 `is_noop()` / 0 布局补丁与折行/变长/变短多轮收敛直接把关。

- **`D-05`（`MountedTextEditor` 重同步与专属子作用域双向幂等销毁）**
  - **结论**：
    1. `@app.text_editor`（`src/app/facade.mbt`）为每个编辑器创建专属子作用域 `ed_scope = ctx.core.rt.try_create_child_scope(owner=ctx.owner)`（父作用域已销毁时优雅退化返回死句柄）。将 `focus_id`、`TreeSlotNode` 叶子挂载、`AppCore.editors` 注册、`bind_value`/`bind_secure`/`bind_style` 效应、`a11y_id` 与 `pre_a11y_hook` 全部绑定到 `ed_scope`。
    2. 为实现 `MountedTextEditor::dispose()` 与 `TextEditorView::dispose()` 双向幂等销毁联动：在 `TextEditorView`（`src/editor/view.mbt`）通过其内建子作用域清理（或新增作用域安全 `on_dispose` 回调 / `ed_scope` 监听 `view` 销毁）在 `TextEditorView::dispose()` 触发时调用 `ed_scope.dispose()`（若 `ed_scope` 尚未销毁）；在 `MountedTextEditor::dispose(self)` 直接调用 `ed_scope.dispose()`。利用 `@delta.OwnerScope::dispose()` 的幂等与重入安全保证，无论先调哪一方，所有 `TreeSlotNode` 叶子、`focus_id`、`a11y_id`、`AppCore.editors` 与 `view` 均精确销毁一次、零残留且不破坏父容器同级动态槽偏移。
    3. `MountedTextEditor::bind_value` 将最新绑定的 getter 经 `@delta.ScopedCallback`（或 `ed_scope.on_cleanup` 显式置 `None` 的槽位，满足 `check-rc-cleanup.sh`）登记到 `MountedTextEditor` / `RegisteredEditor`；新增 `pub fn MountedTextEditor::resync_bound_value(self) -> Bool`：当编辑器存活、已绑定 `bind_value` 且 `!self.view.state().has_marked_text()`（非活跃 IME 预编辑）时，重新求值 getter 并将显示文本重置为规范值，返回 `true`；否则返回 `false`（绝不破坏活跃 IME 预编辑）。
  - **理由**：所有资源收束于唯一子 `OwnerScope`（单一生命周期权威），从根源消除局部卸载后 `TreeSlotNode`/焦点/无障碍孤儿；用 `@delta.Scoped*` 或 `ed_scope.on_cleanup` 置空确保 0 Perceus RC 引用环（`R-04`）。
  - **证据**：`src/app/facade.mbt:1080-1129, 1344-1445`、`src/editor/view.mbt:576-632`。
  - **被否替代方案**：在 `MountedTextEditor::dispose()` 手工逐项反注册而不建 `ed_scope` -> 调 `ed.view.dispose()` 仍会泄漏 `focus_id`/`a11y_id`/`TreeSlotNode` 叶子，违反要求 5 双向联动。
  - **返工后果**：若 `ed_scope` 清理与 `TextEditorView::dispose` 存在析构顺序问题可能触发双删或 RC 告警，由 `M-02.3` 双向顺序测试 + `check-rc-cleanup.sh` 直接核验。

- **`D-06`（同帧多槽焦点回退合并与 `BoxBuilder::a11y`/`children` 链式顺序等价）**
  - **结论**：
    1. 在 `src/app/session.mbt` 中，`AppSession::render_frame_wire`（以及初始挂载与收敛循环中的 `self.core.scheduler.flush()`）外层统一包裹 `self.core.focus.with_deferred_focus_fallback(() => self.core.scheduler.flush())`，使同一帧内多个独立 `mount_dynamic`/`mount_keyed` 槽位同时卸载旧焦点节点与挂载新焦点节点时，在全部结构刷清完成后统一结算一次焦点回退。
    2. 在 `src/app/dynamic_slots.mbt` 为 `TreeSlotNode[@a11y.A11yNodeId]` 新增 `effective_a11y_parent(fallback : @a11y.A11yNodeId) -> @a11y.A11yNodeId`（沿 `parent` 链上溯至 `SlotRootOwner::A11y(id)`）与 `reparent_group(core, new_parent_root)`（将已有子组从原 `box_a11y_slot` 迁移至新 `a11y_slot_root_for(aid)` 并维持 `leaf_count` 计数准确）。
    3. 在 `src/app/blueprint.mbt` 中，`BoxBuilder::children` 始终在当前有效父槽下创建并记录专属 `inner_a11y_group`（存入 `BoxBuilder` 的 `child_a11y_groups : Array[TreeSlotNode[@a11y.A11yNodeId]]`）；当 `BoxBuilder::a11y(...)` 在 `children(...)` 之后调用时，先按 `self.box_a11y_slot.effective_a11y_parent(self.parent_a11y)` 注册 `aid` 并附挂叶子，再把已记录的 `child_a11y_groups` 经 `reparent_group` 迁入 `core.a11y_slot_root_for(aid)`，并按序遍历其中的存活 `Leaf(child_aid)` 调用 `core.a11y.reparent_node(child_aid, aid, index=...)`；同时 `ViewCtx::register_a11y` 与 `for_each`/`mount_keyed`/`mount_when_some`/`mount_dynamic` 均通过 `a11y_slot.effective_a11y_parent(...)` 解析实时物理父节点，彻底消除静态与动态子节点在两种链式顺序下的差异。
  - **理由**：`TreeSlotNode` 本身已记录 `SlotRootOwner::A11y(id)` 与层级树结构，以它为单一物理父节点权威同时解决静态子节点、动态槽后续增量挂载与中间透传 `box` 三类场景，零多副本状态漂移。
  - **证据**：`src/app/dynamic_slots.mbt:1-140`、`src/app/blueprint.mbt:2438-2575`、`src/a11y/tree.mbt:789`、`src/focus/manager.mbt:432-450`。
  - **被否替代方案**：延迟执行 `children` 闭包直到 `.mount()` -> 破坏 Run-Once 即时执行语义及调用方在 `children` 后立即读取句柄/子节点的既有代码。
  - **返工后果**：若 `reparent_group` 漏更新祖先 `leaf_count`，会导致后续同级无障碍节点插入索引偏移；由 `M-02.3` 双向顺序 + 动态槽增删 + 透传盒多级嵌套单测核验无障碍树完全同构。

- **`D-07`（macOS 三明治层 `NSTrackingArea` 去重与未遮挡原生槽光标保护）**
  - **结论**：
    1. 在 `platforms/macos/prism_macos_host.m` 统一 `PrismHostView` 与 `PrismOverlayHostView` 的 `mouseMoved:` 派发归属：为 `prism_macos_host_t` 记录最近已派发的 `mouseMoved` 事件标识（事件指针/时间戳+窗口坐标去重键），并抽取统一内部派发函数 `macos_dispatch_mouse_moved_once(host, event, from_overlay)`。当活跃浮层命中（`prismOverlayHitTestEvent == 1`）时，无论 AppKit 将同一次真实 `NSEvent` 同时投递给 `PrismOverlayHostView` 和 `PrismHostView`（双 `NSTrackingArea`），还是测试直接调用单层，均保证向 MoonBit 仅派发 **1 次** `PointerMove` 并由 `PrismOverlayHostView` 维持浮层光标；同时在 `PrismHostView::dealloc` 清理 `trackingArea`。
    2. 新增辅助判定 `macos_point_hits_uncovered_native_slot(host, view_point)`：检查点是否落在任一可见活跃 `NativeSurfaceSlot`（`ExternalView`）裁剪矩形内且**未被**活跃 `PrismOverlayHostView` 命中遮挡。
    3. `PrismHostView` 跟踪最近鼠标位置，改由 `NSTrackingCursorUpdate` + `cursorUpdate:`（与 `resetCursorRects` 扣除活跃原生槽矩形或交由 `cursorUpdate:` 精确按点应用）配合 `macos_apply_cursor`：当指针位于无浮层遮挡的活跃 `NativeSurfaceSlot` 矩形上方时，`macos_apply_cursor` 仅更新状态镜像，**不**调用 `[target set]` 以底板 `Arrow` 覆盖外部原生视图光标，同时记录 `native_slot_cursor_preserved_count` 供测试断言；当有浮层遮挡该槽位时，`PrismOverlayHostView` 正常接管并强制应用浮层光标。
  - **理由**：同时兼容真实 macOS AppKit 双 `NSTrackingArea` 投递与 `test_macos_host.m` 既有直接消息测试，彻底根除 `PointerMove` 双发和外部视图光标被底板 `Arrow` 闪烁覆写的问题。
  - **证据**：`platforms/macos/prism_macos_host.m:1596-1642, 2825-2870, 5274-5295`。
  - **被否替代方案**：删除 `PrismOverlayHostView` 的 `NSTrackingArea` -> 鼠标在外部 `NSView` 上方移入覆盖其上的浮层时，`PrismHostView` 可能被外部 `NSView` 拦截无法即时触发浮层光标接管。
  - **返工后果**：若去重键误吞不同时刻同坐标移动或漏掉 `mouseExited:`，会影响悬停响应；须同时比对事件对象/时间戳与坐标并由 `M-03.1` 连续移动与双层同步投递测试覆盖。

- **`D-08`（`README.mbt.md` 规范 GitHub URL 与 `scripts/check-docs.sh` 扩展校验闭环）**
  - **结论**：
    1. 将 `README.mbt.md` 中所有跨目录仓库链接（含 Markdown `[...](...)` 与 HTML `<a href="src/guide.mbt.md">` 等）统一改写为规范 URL `https://github.com/fluxionlab/prism/blob/main/<repo-rel-path>`（保留页内 `#anchor` 与既有 `raw.githubusercontent.com/...` 图片 URL），确保 `README.mbt.md` 与 `src/README.mbt.md` 软链逐字节一致且在 GitHub 根视图、`src/` 视图及 `mooncakes.io` 均可点击直达。
    2. 升级 `scripts/check-docs.sh`：将 `src/guide.mbt.md` 加入 `developerDocs`（文档数 `4 -> 5`）；链接解析同时提取 Markdown `[...](...)` 与 HTML `href="..."`/`src="..."`；对匹配 `https://github.com/fluxionlab/prism/blob/main/<path>` 与 `https://raw.githubusercontent.com/fluxionlab/prism/refs/heads/main/<path>` 的链接剥离前缀与 `#anchor`/`?query` 后强制断言 `<rootDir>/<path>` 本地磁盘文件真实存在（同时输出 `canonical_urls=<n>` 计数，非零分母可查）；对 `check-docs.sh` 做正反对照资格化（在临时拷贝构造死链、失效规范 URL 与失效 HTML `href` 均被拒收，还原后通过）。
    3. 同步刷新 `src/guide.mbt.md`（修正过时历史数字 `226/226`、`48/48` 与 README doctest 归属，补充本任务新增原语说明）与 `docs/agent-project-profile.md`（同步最新测试规模、文档门禁与新增原语说明）。
  - **理由**：一次解决 `src/README.mbt.md` 相对路径断链、`src/guide.mbt.md` 逃出文档门禁和 HTML/规范 URL 漏检三处结构盲区。
  - **证据**：`README.mbt.md:10-22, 116, 149, 155`、`src/guide.mbt.md:326-335`、`scripts/check-docs.sh:25-106`。
  - **被否替代方案**：仅在 `README.mbt.md` 保留相对路径 -> 在 `src/README.mbt.md` 视图与 `mooncakes.io` 上路径解析失效，违反要求 6。
  - **返工后果**：若误匹配外部仓库 GitHub URL（如 `fluxionlab/delta`），会产生误报；正则须严格锚定 `https://github.com/fluxionlab/prism/blob/main/` 与 `https://raw.githubusercontent.com/fluxionlab/prism/refs/heads/main/` 两个本仓前缀。

## 4. 风险清单

| 编号 | 不确定的量 | 依赖它的决定 | 消除方式与分支 | 状态 |
|---|---|---|---|---|
| `R-01` | 本任务 6 项需求是否依赖修改只读上游 `fluxionlab/{delta,layout,locus,headless}` | 全部 `D-01`–`D-08` | **立项期义务**：逐项源码核查四上游现有接口与本仓接线。若需改上游则按队列规则立即终止并上报；否则在 `prism` 内闭环。**实测结果**：四上游原语已完备（`@delta.OwnerScope`/`Scoped*`、`@layout`、`@locus`、`@headless` 均无需改动），证据见第 1 节源码核实。 | `已退休` |
| `R-02` | Windows MSVC (`-std:c++17 -W4 -WX`) 对 `D-01`/`D-02`（`SetWindowTextW`/`PostMessageW`/`ImmAssociateContextEx`/新 `imm_ops` 字段）的真实编译与 `test_windows_host.exe` 运行结果（本机为 macOS 无法跑 `cl.exe`） | `D-01`、`D-02` | 在 `M-01.2` 提前推送分支并开启 Draft PR 触发 GitHub Actions `windows-latest` CI 实测。**实测结果**：Draft PR `#25` Run `52264058523`（Job `161633103587`）在 `windows-latest` 一次性通过 MSVC `-W4 -WX` 编译、`C11_ROUNDTRIP_PASS tests=54`、`m01_1_windows_run_once_first_frame_lifecycle_and_title_close`、`m01_1_windows_readonly_and_non_editor_himc_disassociate` 与 `WINDOWS_HOST_PASS tests=88`（零泄漏、`runtime_clean=1`），证据见 `evidence/cycle-2/windows-latest-job-161633103587.log`。 | `已退休` |
| `R-03` | `Popover`/`Tooltip` `auto_size` 打开期放宽重测是否导致多帧收敛抖动或破坏静止帧 0 重排不变量 | `D-04` | 在 `M-02.2` 用长文本折行 + 动态变短/变长 + 静止后多帧 `render_frame_wire` 单测验证 2-pass 有界收敛与后续空闲帧 `is_noop()`。**实测结果**：独立干净克隆提交 `ec5a5b063f1376f04cf6c2f27a2b4f490dcae582` 在 `native`/`js`/`wasm-gc` 三后端全部通过 `Popover`/`Tooltip` 折行、高度单独收紧、不可折行超宽子元素、打开期响应式变长/变短/`invalidate_text_measurement`/`reposition()` 与每次收敛后连续 2 帧 `IdleTick` 严格 `layout_patches=0`/`text_measure_calls=0`/`is_noop=true` 及 `is_all_strictly_clean()`，证据见 `evidence/cycle-4/verifier-clean-clone-m02-2.log`。 | `已退休` |
| `R-04` | `MountedTextEditor` 专属 `ed_scope` 双向销毁联动与 `resync_bound_value` 闭包是否引入 Perceus RC 环或触发 `check-rc-cleanup.sh` 告警 | `D-05` | 在 `M-02.3` 运行 `bash scripts/check-rc-cleanup.sh`（要求 `violations=0 unknown=0`）及双向销毁后 `is_runtime_clean() == true` 单测。**实测结果**：独立干净克隆提交 `55f72c6e49b138f62ef0f8b0b8cae1a8218254e4` 通过 `RC_CLEANUP_SELF_TEST_PASS cases=24` 与 `RC_CLEANUP_PASS files=42 audited_structs=35 closure_enums=2 violations=0 unknown=0`（`RegisteredEditor.bind_value_getter` 使用 `@delta.ScopedCell` 并在 `scope.on_cleanup` 显式 `.clear()`），且双向销毁白盒/黑盒单测在三后端验证 `core.editors`/`pre_a11y_hooks`/`text_nodes`/`a11y_slot_roots` 归零与 `is_strictly_clean() == true`，证据见 `evidence/cycle-5/verifier-clean-clone-m02-3.log`。 | `已退休` |

## 5. 验收契约

### 契约 C-01（对应核心目标 1：原生宿主生命周期、Windows `HIMC` 与 macOS 指针/光标收口）

- **人口的权威来源**：
  - A 类：所有 8 种 `WindowLifecycleRequest` 变体（6 项跨 C11/macOS/Windows + 2 项子弹窗跨 C11/macOS）、Windows `has_focused_editor` 全部状态迁移（可编辑 ↔ 只读 ↔ 非编辑 ↔ `WM_SETFOCUS` ↔ `WM_IME_STARTCOMPOSITION` ↔ 销毁）、macOS 三明治层（`PrismHostView` + `PrismNativeSlotContainerView` + `PrismOverlayHostView`）全部指针移动与光标归属组合。
  - B 类：`src/spine_native` 发布的唯一 `foreign_library` 归档符号全集（由 `scripts/audit-native-symbols.mjs` 从 `nm`/`dumpbin` 输出派生）。
- **信任基**：MoonBit `1.0` 编译器与标准库、`clang`/`cl.exe`/`nm`/`dumpbin.exe`、AppKit `NSTrackingArea`/`NSCursor`、Win32 IMM32 `ImmAssociateContextEx`、本仓 `scripts/test-native-hosts.sh` 与三平台 GitHub Actions CI。
- **未知即失败**：任何测试套件未运行、符号审计缺项、`WINDOWS_STATIC_OK` 失败、或 `windows-latest` CI 缺失均判失败。
- **残余容忍**：`0`（`root(ctx)` 首帧生命周期请求丢失、Windows 只读文本唤起 IME、macOS 浮层鼠标双发/外部槽光标覆写或原生句柄泄漏容忍度均为 `0`）。
- **资格化方式**：
  - A 类：每项新增回归测试先确认修复前语义缺陷存在（或对照旧路径断言失败），修复后在对应测试二进制（`test_c11_roundtrip`、`test_macos_host`、`test_windows_host.exe`）通过并输出 0 泄漏统计。
  - B 类：`scripts/audit-native-symbols.mjs` 与 `scripts/test-native-host-gate.sh`（后者已内置失败码传播自测）。
- **真实切片基线运行（`d0`）**：
  - 命令：`bash scripts/test-native-hosts.sh`
  - 结果：C11 `53/53` 通过（失败 `0`、未知 `0`）；macOS `117/117` 通过 + 2 项 Demo 烟测通过（失败 `0`、未知 `0`）；Windows 静态审计 `WINDOWS_STATIC_OK`；符号审计 `moonbit_init=1 exported=59/59`；外部多包 `EXTERNAL_APP_INTEGRATION_PASS`；`windows-latest` 真机实测在 `d0` 尚未运行（记为风险 `R-02` 在 `M-01.2` 消除）。
  - 证据位置：`docs/prism-lifecycle-drain-subtree-shortcuts-and-host-polish/evidence/d0/native-hosts-baseline.log`
  - 实际处理成员数：C11 53 项 + macOS 117 项 + 符号 59 项（共 229 项，>5 成员）。
  - 实测单位成本：全套 `test-native-hosts.sh` `153s`（单次 C11+macOS 增量重编运行约 `40-60s`，含外部多包全套 `153s`）。
- **A 类命令与预期**：
  - `bash scripts/test-native-hosts.sh` -> 退出码 `0`，新增 `PRISM-P1-01`（C11/macOS）与 `PRISM-P2-04`（macOS）回归通过，全资源归零（`ct_live=0`、`image_live=0`、`slot_live=0`、`runtime_clean=1`），`WINDOWS_STATIC_OK`。
  - GitHub Actions PR CI（`ubuntu-latest`、`macos-latest`、`windows-latest`）-> 三平台全绿，含 `test_windows_host.exe` 对 `PRISM-P1-01` 与 `PRISM-P1-02` 实测通过。

### 契约 C-02（对应核心目标 2：桌面容器、焦点/快捷键与编辑器声明式原语完备）

- **人口的权威来源**：
  - A 类：`src/focus/`、`src/widgets/`、`src/editor/`、`src/app/` 全部新增原语与边界矩阵用例，覆盖 `native`、`js`、`wasm-gc` 三个后端。
  - B 类：全仓 `src/` 持有闭包或 `@delta.Scoped*` 字段的全部 `struct`/`enum`（由 `scripts/check-rc-cleanup.sh` 跨文件解析派生），以及 `src/pkg.generated.mbti` 与 `src/app/pkg.generated.mbti` 全部公开符号（由 `scripts/check-docs.sh` 与 `scripts/ci.sh` 解析派生）。
- **信任基**：MoonBit `1.0` 三后端编译器与测试运行器、本仓 `scripts/check-rc-cleanup.sh`（含 24 项 `--self-test` 判别力夹具）与 `scripts/ci.sh`。
- **未知即失败**：`check-rc-cleanup.sh` 报 `unknown > 0` 或 `violations > 0`、任一后端存在编译告警（`--deny-warn`）或 `.mbti` 漂移均判失败。
- **残余容忍**：`0`（`unknown = 0`、Perceus RC 泄漏或快捷键跨子树误劫持容忍度均为 `0`）。
- **资格化方式**：
  - A 类：各项原语与缺陷修复配套正/负双向回归单测（如兄弟窗格按 `Escape` 不误关、活跃 IME 组合下 `resync_bound_value` 返回 `false` 不破坏预编辑、先 `children` 后 `a11y` 与先 `a11y` 后 `children` 产生同构无障碍树）。
  - B 类：`bash scripts/check-rc-cleanup.sh --self-test`（24 项夹具验证 `negative_rejected=19 positive_passed=5`）。
- **真实切片基线运行（`d0`）**：
  - 命令：`moon test --target native ./src/focus ./src/widgets ./src/app ./src/spine_native` 与全 11 包 `moon test --target native` + `bash scripts/check-rc-cleanup.sh`。
  - 结果：4 包切片 `189/189` 通过（`10.78s`），全 11 包 `342/342` 通过（`6.74s` 温缓存）；`check-rc-cleanup.sh` 扫描 `42` 文件、`35` 结构体、`2` 闭包枚举，`violations=0 unknown=0`（`<1s`）。
  - 证据位置：`evidence/d0/moon-test-slice.log`、`evidence/d0/check-rc-baseline.log`。
  - 实际处理成员数：342 项单测 + 37 个闭包类型定义。
  - 实测单位成本：增量包单测 `~7-11s`/次，`check-rc-cleanup.sh` `<1s`/次。
- **A 类命令与预期**：
  - `moon check --deny-warn --target native/js/wasm-gc` 与 `moon test --target native/js/wasm-gc` -> 退出码 `0`，零告警，所有新增原语与边界回归全绿。
  - `bash scripts/check-rc-cleanup.sh --self-test && bash scripts/check-rc-cleanup.sh` -> 退出码 `0`，`violations=0 unknown=0`。

### 契约 C-03（对应核心目标 3：文档规范 URL 门禁闭环与主干三平台合入）

- **人口的权威来源**：
  - B 类：`developerDocs` 全集（扩展后为 5 份权威开发文档：`README.mbt.md`、`src/guide.mbt.md`、`AGENTS.md`、`docs/agent-project-profile.md`、`docs/desktop-architecture-overview.md`，及软链 `src/README.mbt.md`）中的全部相对链接、HTML `href`/`src` 链接、仓库规范 GitHub/raw URL，以及 `src/`、`scripts/`、`platforms/`、`.github/` 全部非二进制源码文件。
  - A 类：本地五道发布门禁（`ci.sh`、`check-docs.sh`、`check-rc-cleanup.sh`、`test-external-app.sh`、`verify-clean-clone.sh`）与 `origin/main` 合入后的三平台 GitHub Actions 运行记录及干净克隆复验。
- **信任基**：Node.js 运行时、本仓增强后的 `scripts/check-docs.sh`、`scripts/verify-clean-clone.sh`、`git` 与 `gh` CLI。
- **未知即失败**：存在无法解析的相对/HTML/规范仓库 URL、任何机器私有路径、未同步的 `src/README.mbt.md`、过期骨架声明，或任一平台 CI 未绿均判失败。
- **残余容忍**：`0`（文档死链、私有路径、过时骨架/历史计数或平台 CI 失败容忍度均为 `0`）。
- **资格化方式**：
  - 在 `M-03.1` 改写 `scripts/check-docs.sh` 后，使用 `PRISM_CHECK_DOCS_ROOT=<临时目录>` 执行正反对照实验（① 注入损坏的 Markdown 相对链接 -> 拒收；② 注入损坏的 HTML `href`/`src` -> 拒收；③ 注入指向不存在文件的 `https://github.com/fluxionlab/prism/blob/main/no-such-file.md` -> 拒收；④ 注入指向不存在文件的 `https://raw.githubusercontent.com/fluxionlab/prism/refs/heads/main/no-such.png` -> 拒收；⑤ 还原真实仓库 -> 通过且输出非零 `docs=5`、`links`、`canonical_urls`），结果记录至 `evidence/`。
- **真实切片基线运行（`d0`）**：
  - 命令：`bash scripts/check-docs.sh`
  - 结果：`DOCS_CHECK_PASS docs=4 links=59 scanned_files=190 root_pub=1 app_leaks=0`（失败 `0`、未知 `0`，`<1s`）；基线尚缺 `src/guide.mbt.md` 与 HTML/规范 URL 校验（`M-03.1` 补齐后 `docs` 增至 `5`）。
  - 证据位置：`evidence/d0/check-docs-baseline.log`。
  - 实际处理成员数：4 份文档、59 条链接、190 个扫描文件。
  - 实测单位成本：`<1s`/次。
- **A 类命令与预期**：
  - `bash scripts/ci.sh && bash scripts/check-docs.sh && bash scripts/check-rc-cleanup.sh && bash scripts/test-external-app.sh && bash scripts/verify-clean-clone.sh` -> 退出码 `0`。
  - `gh pr checks prism-lifecycle-drain-subtree-shortcuts-and-host-polish --watch` -> `ubuntu-latest`、`macos-latest`、`windows-latest` 全绿；`gh pr merge --merge` 后验收者在 `origin/main` 干净克隆上核验通过。

## 6. 圈计划

| 里程碑 | 状态 | 覆盖要求 | 前置 | 退休风险 | 可观察结果 | 验收命令 | 进度量 | 估算圈数 |
|---|---|---|---|---|---|---|---|---|
| **`M-01`**（竖切片） | `已完成` | 要求 1 `[PRISM-P1-01]`、要求 2 `[PRISM-P1-02]` | 无 | `R-02` | Run-Once `root(ctx)` 首帧 6/8 类生命周期请求在 C11/macOS/Windows 两阶段非重入精确执行一次；Windows 宿主按 `has_focused_editor` 动态解绑/恢复 `HIMC` 并拦截只读/非编辑 IME；Draft PR 在 `windows-latest` MSVC CI 实测全绿 | `bash scripts/ci.sh` + `bash scripts/test-native-hosts.sh` + Draft PR `windows-latest` CI 绿 | `m01_host_items_remaining(down)`: `2 -> 0` | 2 圈 |
| **`M-02`** | `已完成` | 要求 3 `[2B-03]`、要求 4 `[2B-04]`+`[PRISM-P2-03]`、要求 5 `[2B-05]`+`[2B-06]`+`[PRISM-P2-02]` | `M-01` | `R-03`、`R-04` | 子树快捷键与 `AfterBubble`/`BoxBuilder` 焦点原语、`SplitPane` `max_second`、`Popover`/`Tooltip` `auto_size` 折行与打开期重测、`MountedTextEditor` 重同步与专属子作用域双向销毁、同帧多槽焦点回退合并、`BoxBuilder::a11y` 链式顺序等价全部落地并通过三后端测试与 RC 审计 | `bash scripts/update-mbti.sh && bash scripts/ci.sh`（含三后端 `--deny-warn` + `check-rc-cleanup.sh`） | `m02_core_groups_remaining(down)`: `3 -> 0` | 3 圈 |
| **`M-03`** | `已完成` | 要求 6 `[PRISM-P2-04]`+`[PRISM-P2-01]` | `M-02` | 无 | macOS 三明治层消除活跃浮层 `PointerMove` 双发并保护未遮挡 `NativeSurfaceSlot` 光标；`README.mbt.md` 规范 URL 改写与增强版 `scripts/check-docs.sh`（覆盖 `src/guide.mbt.md`、HTML `href`/`src` 及仓库规范 URL 本地映射并经正反对照）通过；`src/guide.mbt.md` 与 `docs/agent-project-profile.md` 同步刷新 | `bash scripts/check-docs.sh`（含正反对照证据）+ `bash scripts/ci.sh` | `m03_polish_items_remaining(down)`: `2 -> 0` | 1 圈 |
| **`M-04`** | `已完成` | 要求 7、核心目标 3 合入 `main` | `M-03` | 无 | 合入最新 `origin/main` 后本地五道门禁全绿，PR 转正并在三平台 CI 全绿后合入 `origin/main`，由验收者在 `origin/main` 干净克隆独立核验通过 | `ci.sh`、`check-docs.sh`、`check-rc-cleanup.sh`、`test-external-app.sh`、`verify-clean-clone.sh` + `gh pr checks --watch` + `gh pr merge --merge` | `m04_merge_gates_remaining(down)`: `1 -> 0` | 1 圈 |

### 初始步划分

- **`M-01.1`（代码竖切片：首帧生命周期两阶段排空 + Windows `HIMC` 解绑与本地 C11/macOS/静态门禁）**：
  - 完成条件：① `src/spine_native/spine_native.mbt` 按 `D-01` 在 `window_render_frame`（紧随 `emit_window_native_slot_guarded` 后）与 `window_dispatch_event*` 末尾排空 `lifecycle_requests`；② `platforms/windows/prism_windows_host.{h,cpp}` 补齐 `request_set_window_title` / `request_close_window` 与 `D-02` `HIMC` 动态解绑/恢复及 `WM_IME_STARTCOMPOSITION` 守卫；③ 在 `test_c11_roundtrip.c`、`test_macos_host.m`、`test_windows_host.cpp` 补齐定向回归测试（覆盖 `PRISM-P1-01` 与 `PRISM-P1-02`）；④ `bash scripts/update-mbti.sh` 与 `bash scripts/ci.sh` 本机全绿；提交检查点。
- **`M-01.2`（跨平台风险退休：Draft PR 预跑 `windows-latest` MSVC CI 实测）**：
  - 完成条件：推送分支至 `origin prism-lifecycle-drain-subtree-shortcuts-and-host-polish`，创建 Draft PR（`gh pr create --draft --base main --head prism-lifecycle-drain-subtree-shortcuts-and-host-polish --fill`），等待 GitHub Actions 检查注册并完成 `windows-latest`（及三平台）编译与测试实测全绿（确认 `test_windows_host.exe` 跑通 `PRISM-P1-01` 与 `PRISM-P1-02`），留存运行 ID 与日志摘要于 `evidence/`，标 `M-01` 为 `待审`。
- **`M-02.1`（子树焦点作用域构造器、`ShortcutPhase::AfterBubble` 与 `BoxBuilder` 容器焦点能力）**：
  - 完成条件：按 `D-03` 完成 `src/focus/` 与 `src/app/` 改造，补齐要求 3 完整交互矩阵三后端单测，`bash scripts/update-mbti.sh`、`moon check/test`（`native`/`js`/`wasm-gc`）与 `scripts/check-rc-cleanup.sh` 全绿；提交检查点。
- **`M-02.2`（`SplitPane` `max_second` 与 `Popover`/`Tooltip` `auto_size` 多行折行及打开期重测修复）**：
  - 完成条件：按 `D-04` 完成 `src/widgets/` 与 `src/app/` 改造，补齐对称限宽与折行/打开期响应式文本变化有界收敛单测（退休 `R-03`），`bash scripts/update-mbti.sh` 与三后端 `moon check/test` 全绿；提交检查点。
- **`M-02.3`（`MountedTextEditor` 重同步与专属子作用域双向销毁、同帧多槽焦点回退合并与 `BoxBuilder::a11y` 顺序等价）**：
  - 完成条件：按 `D-05`、`D-06` 完成 `src/app/` 与 `src/editor/` 改造，补齐三后端单测，`bash scripts/update-mbti.sh` 与完整 `bash scripts/ci.sh`（含 `check-rc-cleanup.sh` `violations=0 unknown=0`，退休 `R-04`）全绿，标 `M-02` 为 `待审`；提交检查点。
- **`M-03.1`（macOS 三明治 `NSTrackingArea` 去重/原生槽光标保护 + 文档规范 URL 门禁闭环与文档刷新）**：
  - 完成条件：按 `D-07` 完成 `platforms/macos/prism_macos_host.m` 改造与 `test_macos_host.m` 回归测试；按 `D-08` 完成 `README.mbt.md`、`scripts/check-docs.sh`（附正反对照证据）、`src/guide.mbt.md` 与 `docs/agent-project-profile.md` 更新；运行 `bash scripts/check-docs.sh` 与完整 `bash scripts/ci.sh` 全绿，标 `M-03` 为 `待审`；提交检查点。
- **`M-04.1`（全套五道门禁、三平台 PR CI 全绿与合入 `origin/main`）**：
  - 完成条件：按任务特定说明第 4 条合入最新 `origin/main`，通过本地全部五道门禁（`ci.sh`、`check-docs.sh`、`check-rc-cleanup.sh`、`test-external-app.sh`、`verify-clean-clone.sh`），推送并将 PR 转正（`gh pr ready`），轮询确认检查注册后 `gh pr checks --watch` 确认 `ubuntu-latest`/`macos-latest`/`windows-latest` 三平台全绿，执行 `gh pr merge --merge`（不传 `--delete-branch`），保存三平台 CI 运行记录证据，标 `M-04` 为 `待审`。

### 量反映不了的完成条件（各里程碑通用）

- 全仓 11 包无环、`root_pub == 1`、`app_leaks == 0`、零特定下游业务词汇、零机器私有路径、`.deps/{delta,layout,locus,headless}` 零污染、`--deny-warn` 零警告。

## 7. 估算与硬预算

- **圈数估算**：计划共 7 步（`M-01` 2 圈 + `M-02` 3 圈 + `M-03` 1 圈 + `M-04` 1 圈），加 1 圈返工缓冲，设定初始估算 **`C = 8`**。
  - **单位成本假设（基于 `d0` 实测）**：同构单测切片 `~7-11s`、`check-docs.sh` / `check-rc-cleanup.sh` `<1s`、全套 `test-native-hosts.sh` `~153s`、GitHub Actions 三平台 CI `~5-10 min`；假设每步工作者活动墙钟 `~8-15 min`，每圈独立验收墙钟 `~4-8 min`，将在 `M-01` 结束后按首两圈实测复核。
- **硬预算**：付费外部验证上限 **`0` 美元**（当前已用 `$0`）。无其它硬时间或圈数上限。
