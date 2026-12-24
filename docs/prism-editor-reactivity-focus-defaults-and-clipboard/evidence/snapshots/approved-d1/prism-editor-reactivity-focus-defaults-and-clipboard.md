```text
status: 实现中
design-round: 1/3
cycle: 0/4
current-milestone: M-01
milestones: 0/3
risks: 0/6
progress: remaining_steps(down): 3
reentries: 0
next-step: M-01.1：实现 src/focus/ 6 阶段路由与 src/editor/ 双信号+内聚脏位，补齐三后端单测，执行 update-mbti.sh、check-rc-cleanup.sh 与 ./src/focus ./src/editor ./src/widgets ./src/app 三后端全绿
```

# 编辑器响应式信号、焦点默认动作时序、视觉脏位内聚与剪贴板公开 API — 设计文档

## 1. 背景与基线

- **仓库基线**：分支 `prism-editor-reactivity-focus-defaults-and-clipboard`，提交 `edac59d6b73b6ea14db23617ecd00a6a41a8c532`（与 `origin/main` 一致）。
- **四只读上游基线**：`delta@7a803b7`、`layout@4639a57`、`locus@d160a94`、`headless@c0b970a`（均严格只读、工作树干净）。
- **工具链**：`moon 0.1.20261207 (454d7df 2026-12-07)`、`node v26.13.0`。
- **立项基线实测**（原始输出见 `docs/prism-editor-reactivity-focus-defaults-and-clipboard/evidence/d0/baseline-gates.txt` 与 `evidence/d0/baseline-tri-target-slice.txt`）：
  - `bash scripts/check-docs.sh`：`DOCS_CHECK_PASS docs=4 links=81 scanned_files=167 root_pub=1 app_leaks=0`。
  - `bash scripts/check-rc-cleanup.sh --self-test && bash scripts/check-rc-cleanup.sh`：`RC_CLEANUP_SELF_TEST_PASS cases=24 negative_rejected=19 positive_passed=5`、`RC_CLEANUP_PASS files=41 audited_structs=31 closure_enums=2 violations=0 unknown=0`。
  - 静态结构普查：`src/editor/state.mbt` 中 `@delta` 引用 `0` 处；`src/editor/view.mbt` 中 `Scoped` 引用 `0` 处；`src/app/` 中手工 `visuals_dirty` / `mark_editor_visuals_dirty` 位置共 `28` 行（待清空至 `0`）；`src/app/` 与 `src/widgets/` 中 `FocusManager::on_key(` 调用点共 `7` 处（`AppCore::register_editor`、`ButtonBuilder::focusable`、`ContextMenu::bind_focus` 及 `workspace.mbt` 3 处业务按钮处理）。
  - 三后端基线切片（`./src/focus ./src/editor ./src/app` `moon check --deny-warn && moon test`）：`native` `134/134`（`6s`）、`js` `134/134`（`6s`）、`wasm-gc` `134/134`（`3s`），总计 `15s`，含 `ENDURANCE_200_ISO_PASS ... blink4k_max_area=35 ... runtime_clean=true`。

## 2. 目标与完成定义

| 编号 | 对应核心目标 | 确立方式 | 取舍/偏离 |
|---|---|---|---|
| `REQ-01`（`R-01`） | 核心目标 1 | `src/editor/` 三层分离与双 `@delta.SignalId` 单测 + `src/app/` `MountedTextEditor` 6 项级联方法与全交互/编程写入隔离矩阵 + `check-rc-cleanup.sh` 全量 AST 扫描 + 销毁后 `is_strictly_clean() == true` 且 `active_custom_signals == 0` | 无 |
| `REQ-02`（`R-02`） | 核心目标 2 | `src/focus/` 6 阶段 `dispatch_key`（`Capture`、`Target User`、`Target Default`、`Ancestor Bubble`、`Navigation`）完备单测 + `src/app/` 编辑器与 `ButtonBuilder::focusable` 迁移至 `Phase 2c` 集成回归（严禁 `on_key_preview` 补丁） | 无 |
| `REQ-03`（`R-03`） | 核心目标 2 | `TextEditorView` 内聚 `visuals_dirty` / `needs_visual_sync` / `mark_visuals_dirty` 与脏布局期零无效塑形查询单测 + `src/app/` 清零 28 处私有标脏补丁 + `set_text_layout_query`/`Resize(scale_changed)` 标脏 + 空闲帧 `0` 补丁与 4K `CaretBlinkTick < 1000 px²` | 无 |
| `REQ-04`（`R-04`） | 核心目标 3 | `ViewCtx::write_clipboard` / `read_clipboard` 公开门面 + `disposed` 守卫 + 宿主拒绝写入不覆盖 `in_memory_clipboard` + `VirtualHost` 模式与原生宿主回归（不改 Windows 空剪贴板 C++ 返回码契约） | 无 |
| `REQ-05` | 核心目标 1、2、3 | `bash scripts/update-mbti.sh` + `scripts/check-docs.sh` + 全任务目录零私有路径 + `scripts/check-rc-cleanup.sh --self-test && scripts/check-rc-cleanup.sh` + `scripts/audit-native-symbols.mjs` + 四只读上游零污染 | 无 |
| `REQ-06` | 核心目标 3 | 合并 `origin/main`、本机全量 `ci.sh`（`PRISM_C11=required PRISM_MACOS=required`）+ `test-external-app.sh` + `verify-clean-clone.sh` + PR 三平台 CI 全绿合入 `origin/main` + `origin/main` 干净克隆终验 | 无 |

**完成定义**：3 份验收契约（`C-01..C-03`）全部通过，全部 6 条风险（`R-01..R-06`）退休，全部 3 个里程碑（`M-01..M-03`）状态为 `已完成`，且 `origin/main` 干净克隆终验通过。

## 3. 决定登记

### D-01：`TextEditorView` 双值类型自定义信号与交互变更序号（`REQ-01`）
- **结论**：
  1. `TextEditorState`（`src/editor/state.mbt`）保持 100% 纯数据，不新增任何 `@delta` 依赖、信号或闭包。
  2. `TextEditorView`（`src/editor/view.mbt`）保持 100% 零闭包字段、零 `@delta.Scoped*` 字段，仅新增值类型字段：
     - `priv mut committed_text_sig : @delta.SignalId?`
     - `priv mut display_text_sig : @delta.SignalId?`
     - `priv mut last_notified_committed_text : String`
     - `priv mut last_notified_display_text : String`
     - `priv mut internal_user_committed_seq : Int64` / `priv mut internal_user_display_seq : Int64`（仅在 `set_focused(false)` 含活跃组合态或 `handle_pointer_down` 终结组合态实际改变对应文本时递增，供 `src/app/` 精确捕获失焦提交与点击定稿而不引入任何闭包字段）。
  3. 仅在 `TextEditorView::new` 存活分支（`rt.without_owner(...)` 内）调用两次 `rt.create_custom_signal()`；`make_rejected_view` 置 `None` 零分配；`dispose_internal` 中配对 `rt.dispose_signal(...)` 并清 `None`，保证作用域卸载或显式销毁后 `rt.diagnostics().active_custom_signals == 0`。
  4. 公开 `pub fn TextEditorView::committed_text(Self) -> String` 与 `pub fn TextEditorView::display_text(Self) -> String`（存活时 `rt.track_signal(sig)` 后返回 `state.*_text()`）；私有 `notify_text_signals_if_changed()` 先对比并更新 `last_notified_*` 再 `rt.notify_signal`（防重入双通知），由 `after_state_mutation()`、`set_focused(false)`（`had_composition`）和 `handle_pointer_down`（组合终结）调用。纯光标移动、无组合选区拖拽与 `CaretBlinkTick` 保证 `0` 通知；IME 组合期间仅当 `display_text` 变化通知 `display_text_sig`，绝不在提交前通知 `committed_text_sig`。
  5. 公开只读值序号 `pub fn TextEditorView::internal_text_change_seqs(Self) -> (Int64, Int64)`（返回 `(internal_user_committed_seq, internal_user_display_seq)`），使 `src/app/` 无需在 `TextEditorView` 上挂回调即可 100% 同步捕获 `BlurPolicy::CommitComposition` 与点击定稿，且在外部编程 `set_text` / `apply_external_text` 后失焦绝不误报。
- **理由**：严格满足架构红线 A/B，保持 `make_rejected_view` 零分配与 `check-rc-cleanup.sh` 跨包审计零告警，同时让失焦/点击组合终结路径对 `on_change`/`on_input` 可精确观测。
- **证据位置**：`.deps/delta/src/core/runtime.mbt:2473`（`create_custom_signal`）、`src/editor/view.mbt:222-375`、`evidence/d0/baseline-gates.txt`。
- **被否替代方案**：(a) 在 `TextEditorView` 存储 `@delta.Atom[String]` 或 `@delta.ScopedCallback`——违背红线 B 且触发 `check-rc-cleanup.sh` 跨包 `owningParent` 告警；(b) 让 `on_change` 直接订阅 `committed_text_sig`——无法区分外部编程 `view.set_text` 与用户交互输入，且易引发 `bind_value ↔ on_change` 环。
- **返工后果**：若 `create_custom_signal` 未在 `without_owner` 下手动配对释放，会导致 detached 视图泄漏或双重释放；将在 `M-01.1` 三后端单测立即暴露。

### D-02：`MountedTextEditor` `..` 级联构建器与 `RegisteredEditor` `Scoped*` 承载（`REQ-01`）
- **结论**：
  1. `pub struct MountedTextEditor` 保留原有 3 个公开只读字段（`view`、`focus_id`、`a11y_id`）及 `.mount()` / `.handle()`，新增私有句柄字段 `priv core : AppCore`、`priv owner : @delta.OwnerScope`、`priv editor_id : Int32`（零闭包字段，与 `BoxBuilder`/`ButtonBuilder` 同构）。不修改 `pub fn text_editor(...)` 12 参数签名。
  2. `RegisteredEditor`（`src/app/blueprint.mbt`）新增作用域安全槽位：`on_change : @delta.ScopedCallback[String, Unit]`、`on_input : @delta.ScopedCallback[String, Unit]`、`on_submit : @delta.ScopedAction`、`bind_value_effect : Ref[@delta.EffectHandle?]`（均以 `owner=scope` 创建，随 `scope.on_cleanup` 与 `AppSession::destroy_wire` 显式 `.clear()` / `.dispose()`），以及 `mut seen_view_committed_seq : Int64`、`mut seen_view_display_seq : Int64`。
  3. 在 `MountedTextEditor` 上实现 6 个正交 `..` 级联方法：
     - `bind_value(Self, () -> String) -> Unit`：释放旧 `bind_value_effect`（如有），在 `owner.with_scope` 中通过 `@delta.autorun_with_options(rt, scheduler=core.scheduler, _ => ...)` 调用 `view.apply_external_text(getter(), view.state().edit_version())`（不触发 `on_change`/`on_input`；IME 期间走 `DeferredDuringComposition`；同文走 `NoChange` 保留光标与 Undo）。
     - `on_change(Self, (String) -> Unit) -> Unit` / `on_input(Self, (String) -> Unit) -> Unit`：写入 `RegisteredEditor.on_change` / `on_input` 槽位。统一经 `AppCore::with_editor_user_edit(ed_id, () -> T)` 包裹全部直接用户/宿主入口（`handle_editor_key_event`、`ImeSetMarkedText`、`ImeUpdateComposition`、`ImeInsertText`、`ImeUnmarkText`、`ImeCancelComposition`、`ClipboardPaste`、`ExternalFocusChanged` 组合取消、`A11yAction::SetValue`），并在 `register_editor` 追加的 `focus.on_node_focus` 监听器及 `PointerDown` 分派后检查 `view.internal_text_change_seqs()` 捕获失焦 `BlurPolicy` 与左键点击组合终结；仅当对应字符串实际变化时同步触发。
     - `on_submit(Self, () -> Unit) -> Unit`：写入 `RegisteredEditor.on_submit` 槽位。在 `handle_editor_key_event`（`Phase 2c`）中当单行编辑器且 `!view.state().has_marked_text()` 且收到无修饰（无 `Shift`/`Ctrl`/`Alt`/`Meta`）`Enter` 时调用 `ed.on_submit.run()`，若已注册回调运行（返回 `true`）则消费并停止冒泡（未注册时保持原不消费行为，兼容外层对话框 `Enter` 确认）。
     - `on_focus(Self, (Bool) -> Unit) -> Unit`：委托 `core.focus.on_node_focus(self.focus_id, kind => cb(kind == @focus.FocusChangeKind::Focus), scope=self.owner)`。
     - `on_key(Self, (@focus.KeyEventContext) -> Unit, kind? : @focus.KeyEventKind, capture? : Bool = false) -> Unit`：委托 `core.focus.on_key(self.focus_id, cb, kind?, capture~, scope=self.owner)`。
- **理由**：与 L3 级联构建器范式一致，零回调泄露至 `TextEditorView`，100% 满足 `check-rc-cleanup.sh` 跨文件审计规则（`[OK:container-owned-entry]` + `AppCore` `destroy_wire` 显式 `.clear()`）。
- **证据位置**：`src/app/blueprint.mbt:119,628,940-960`、`src/app/session.mbt:1679-1700`、`scripts/check-rc-cleanup.sh:3347-3450`。
- **被否替代方案**：向 `pub fn text_editor(...)` 继续堆砌 6 个可选回调参数——违背架构红线 C 且破坏调用点可读性。
- **返工后果**：若 `RegisteredEditor` 清理未覆盖 `scope.on_cleanup` 与 `destroy_wire` 两端，`check-rc-cleanup.sh` 将立即拒收。

### D-03：`@focus.FocusManager` 捕获阶段与每节点控件默认动作阶段（`REQ-02`）
- **结论**：
  1. 在 `src/focus/manager.mbt` 中为 `KeyListenerEntry` 增加 `capture : Bool` 与 `is_default : Bool`，在 `FocusManager` 中增加 `priv node_default_key_listener : Map[FocusId, KeyListenerId]`（每节点至多 1 个默认动作槽位，重复注册先移除旧槽位，复用 `key_listeners` `SlotPool`、`off_key`、节点销毁与 `FocusManager::dispose` 清理路径，零新增泄漏面）。
  2. 为 `FocusManager::on_key` 增加向后兼容可选参数 `capture? : Bool = false`；新增 `pub fn FocusManager::set_default_key_handler(Self, FocusId, (KeyEventContext) -> Unit, kind? : KeyEventKind, scope? : @delta.OwnerScope) -> KeyListenerId`（死节点或死/外源/析构中 `scope` 零分配返回 `KeyListenerId::none()`）。
  3. `FocusManager::dispatch_key` 严格按 6 阶段执行（显式区分 `handled_by_shortcut` 与 `handled`：`ctx.consume()` 置 `handled = true` 以阻止 `Phase 2c`/`Phase 3`，但仅 `stop_propagation()` / `stop_immediate_propagation()` 阻断传播）：
     - `Phase 1 (Shortcuts)`：`Down`/`Repeat` 快捷键匹配（不变；消费时置 `handled_by_shortcut = true` 与 `handled = true`）；
     - `Phase 2a (Capture)`：若 `!handled_by_shortcut && path_len > 0`，沿 `bubble_path[path_len - 1 .. 0]`（`domain_root -> ... -> target`）FIFO 触发 `capture == true && !is_default` 监听器。节点内任一监听器调用 `stop_immediate_propagation()` 时立即中止本节点后续捕获监听器及后续所有阶段（`propagation_stopped = true; capture_stopped = true; break`）；节点内捕获监听器循环结束后若 `ctx.is_propagation_stopped()`，中止后续捕获节点并跳过 `2b/2c/2d`（`propagation_stopped = true; capture_stopped = true; break`）；仅调用 `consume()` 而不停传播时继续进入 `2b` 与 `2d`（同时阻止 `2c` 与 `3`）；
     - `Phase 2b (Target User Listeners)`：若 `!handled_by_shortcut && !capture_stopped && path_len > 0`，在 `target = bubble_path[0]` FIFO 触发 `capture == false && !is_default` 监听器（节点内 `stop_immediate_propagation()` 跳出本节点循环，`stop_propagation()` 仅阻止 `2d` 祖先冒泡）；
     - `Phase 2c (Target Widget Default Action)`：仅当 `!handled_by_shortcut && !capture_stopped && path_len > 0 && !ctx.is_consumed() && !ctx.is_default_prevented() && !ctx.is_immediate_propagation_stopped()` 时，触发 `node_default_key_listener.get(target)`（同步更新 `handled`/`default_prevented`/`propagation_stopped`）；
     - `Phase 2d (Ancestor Bubble)`：若 `!handled_by_shortcut && !capture_stopped && path_len > 1 && !ctx.is_propagation_stopped()`，沿 `bubble_path[1 .. path_len - 1]` FIFO 触发祖先 `capture == false && !is_default` 监听器；
     - `Phase 3 (Window Navigation Default)`：`if event.is_down_or_repeat() && !handled && !default_prevented` 执行 `Tab`/`Shift+Tab` `FocusRing` 与 `RovingGroup` 导航（不变）。
  4. 将 `AppCore::register_editor`（`handle_editor_key_event`）与 `ButtonBuilder::focusable`（`Enter`/`Space` 激活）迁至 `set_default_key_handler`（`Phase 2c`）；`ContextMenu::bind_focus` 与 `workspace.mbt` 业务按键处理器保持用户 `on_key`（不抢占语义）。
- **理由**：从根源消除控件默认行为抢跑业务 `on_key` 的时序倒置，严禁引入 `on_key_preview` 特化补丁，完整对齐 DOM/UI Events 捕获-目标-默认动作-冒泡语义。
- **证据位置**：`src/focus/manager.mbt:63,167-170,2433,2654-2770`、`src/app/blueprint.mbt:632,2930`、`src/widgets/context_menu.mbt:1395`。
- **被否替代方案**：在 `MountedTextEditor` 上新增 `on_key_preview`——明确违背红线且无法惠及 `ButtonBuilder` 等其它内置控件。
- **返工后果**：若 `dispatch_key` 中 `stop_propagation()` / `prevent_default()` / `consume()` 任一组合语义与既有 `focus_test.mbt` 或 `overlay_test.mbt` 冲突，将在 `M-01.1` 单测立即暴露。

### D-04：`TextEditorView` 视觉脏位内聚与跳过脏布局期提前塑形查询（`REQ-03`）
- **结论**：
  1. 在 `TextEditorView` 中维护 `priv mut visuals_dirty : Bool`（存活构造初始 `true`，`make_rejected_view` / 销毁后 `false`），公开 `pub fn TextEditorView::needs_visual_sync(Self) -> Bool`（`self.alive && self.visuals_dirty`）与 `pub fn TextEditorView::mark_visuals_dirty(Self) -> Unit`（存活时置 `true`）。
  2. 新增私有辅助 `TextEditorView::sync_visuals_if_layout_ready(self)`：判定 `layout_ready = !self.layout.is_dirty(self.layout_text) && !self.layout.is_dirty(self.layout_box) && self.layout.committed_frame(self.layout_text) is Some(_) && self.layout.committed_frame(self.layout_box) is Some(_)`。
     - 当 `!layout_ready` 时：跳过 `sync_visuals()`（零跨 C-FFI 无效 `TextLayoutQuery` 查询），仅同步零查询状态（`apply_caret_scene_visibility()`；`selected_range().is_empty()` 时隐藏选区池节点；`composition() is None` 时隐藏 IME 下划线池节点），保持 `self.visuals_dirty = true`。
     - 当 `layout_ready` 时：调用 `self.sync_visuals()`；`sync_visuals()` 内部仅在布局干净有 `committed_frame` 且文本查询就绪（`display_text.is_empty()` 或 `layout.caret_rect(...)` 返回 `Some(_)`）时清零 `self.visuals_dirty = false`，否则保留 `self.visuals_dirty = true`。
  3. `after_state_mutation()`、`set_style()`、`set_focused(false)`（`had_composition`）以及全部 4 个指针交互路径（`handle_pointer_down`、`handle_pointer_move`、`handle_pointer_up`、`handle_pointer_cancel`，含组合终结与过期拖选退出分支）统一置 `visuals_dirty = true` 后调用 `sync_visuals_if_layout_ready()`，消除 `src/editor/view.mbt` 中除 `compute_and_sync` 与 `sync_visuals_if_layout_ready` 外的全部裸 `self.sync_visuals()` 调用；`toggle_caret_blink()` / `set_caret_visible()` **不**置 `visuals_dirty`（保 4K `< 1000 px²` 微脏区与 0 `sync_visuals`）。
  4. `AppSession::render_frame_wire` 改为 `if ed.view.is_alive() && (patch_count > 0 || ed.view.needs_visual_sync()) { ed.view.sync_visuals() }`；`AppSession::set_text_layout_query` 与 `HostEvent::Resize`（`scale_changed`）对所有存活编辑器调用 `ed.view.mark_visuals_dirty()`；彻底删除 `RegisteredEditor.visuals_dirty`、`AppCore::mark_editor_visuals_dirty`、`AppCore::mark_editor_visuals_dirty_by_focus` 及全部 28 处手工标脏调用。
- **理由**：消除跨层私有脏位副本与每击同帧双跑 `sync_visuals()`，根治 `set_caret`/`select_all`/`set_style`、同帧 `A -> B -> A` 及后置 `set_text_layout_query` 在 `patch_count == 0` 下的漏同步。
- **证据位置**：`src/editor/view.mbt:1163-1310,1800-1820`、`src/app/session.mbt:917-922,1266,2135`、`evidence/d0/baseline-gates.txt`。
- **被否替代方案**：在 `src/app/` 继续补打更多 `mark_editor_visuals_dirty`——违背红线且无法消除 `after_state_mutation()` 的无效提前跨 FFI 查询。
- **返工后果**：若独立 `@editor` 单测依赖未布局时空选区/无组合隐藏行为，零查询快速更新分支保证兼容，将在 `M-01.1` `src/editor/view_test.mbt` 立即核验。

### D-05：`ViewCtx` 剪贴板公开 API 与宿主写入边界加固（`REQ-04`）
- **结论**：
  1. `AppCore::write_clipboard(self, text) -> Bool`：增加 `if self.disposed { return false }`；有宿主 `clipboard_write` 回调时，仅当回调返回 `true` 才更新 `in_memory_clipboard` 并返回 `true`，返回 `false` 时不覆盖 `in_memory_clipboard` 并返回 `false`；无宿主回调（`VirtualHost` 模式）直接写 `in_memory_clipboard` 并返回 `true`。
  2. `AppCore::read_clipboard(self) -> String?`：增加 `if self.disposed { return None }`，其余行为保持一致。
  3. 在 `ViewCtx` 上公开 `pub fn ViewCtx::write_clipboard(Self, String) -> Bool` 与 `pub fn ViewCtx::read_clipboard(Self) -> String?`，文档注释写明 `root(ctx)` 挂载期（此时原生宿主尚未绑定 `clipboard_write`/`clipboard_read` 委托，走 `in_memory_clipboard`）与交互回调期（已绑定 `NSPasteboard` / `CF_UNICODETEXT` 宿主 vtable）的时序边界。
  4. 不修改 `platforms/windows/prism_windows_host.cpp` 既有空剪贴板 C++ 返回码契约。
- **理由**：提供安全的业务层剪贴板读写入口并避免写失败污染缓存，同时保持 Windows 81+ 宿主测试 100% 兼容。
- **证据位置**：`src/app/blueprint.mbt:309-331`、`src/spine_native/spine_native.mbt:2218-2230`、`platforms/windows/prism_windows_host.cpp:5478-5540`。
- **被否替代方案**：无。
- **返工后果**：极低；单测与原生宿主测试立即可验证。

## 4. 风险清单

| 编号 | 不确定的量 | 依赖决定 | 消除方式与分支 | 状态 |
|---|---|---|---|---|
| `R-01` | `TextEditorView` 新增两个 `SignalId` 在 detached / scoped / rejected / 重复 `dispose` 路径下是否严格零泄漏（`active_custom_signals == 0`） | `D-01` | `M-01.1` 在 `src/editor/view_test.mbt` 覆盖 4 种生命周期路径并断言 `rt.diagnostics().is_clean()` 与 `active_custom_signals == 0`；若 `without_owner` 下仍有残留则修正 `dispose_internal` 顺序 | 未退休 |
| `R-02` | `after_state_mutation()` 跳过脏布局期 `sync_visuals()` 是否影响既有 `src/editor/view_test.mbt` 或 `src/app/editor_interaction_test.mbt` 断言（含 4K `CaretBlinkTick` 微脏区 `< 1000 px²` 与空闲帧 `0` 补丁） | `D-04` | `M-01.1` 运行 `src/editor` 三后端测试验证零查询隐藏与计数；`M-02.1` 运行 `src/app` 全部测试（含 `ENDURANCE_200_ISO_PASS`）；若某测试在未 compute 前读取 `caret_scene_rect` 则按真实场景核实并修正快速分支 | 未退休 |
| `R-03` | `FocusManager::dispatch_key` 引入 `Phase 2a/2b/2c/2d` 及 `ButtonBuilder::focusable` 迁至 `Phase 2c` 是否与既有 `focus_test.mbt`、`overlay_test.mbt`、`controls_interaction_test.mbt`、`workspace_test.mbt` 存在交互差异 | `D-03` | `M-01.1` 跑通 `src/focus` 与 `src/widgets` 全量测试；`M-02.1` 跑通 `src/app` 全量测试；若 `ButtonBuilder` 与某既有测试存在非预期冲突，核查冲突根因后仅对符合契约的控件迁至 `Phase 2c` | 未退休 |
| `R-04` | `RegisteredEditor` 新增 `@delta.ScopedCallback` / `@delta.ScopedAction` 与 `MountedTextEditor` 新增私有 `core`/`owner` 字段是否 100% 通过 `scripts/check-rc-cleanup.sh`（`violations=0 unknown=0`）及销毁后 `is_strictly_clean()` | `D-01`, `D-02` | `M-02.1` 执行 `scripts/check-rc-cleanup.sh --self-test && scripts/check-rc-cleanup.sh` 与 `src/app/rc_cleanup_wbtest.mbt`；若审计器报 `unknown`，核实是 `destroy_wire`/`scope.on_cleanup` 漏清并补全 | 未退休 |
| `R-05` | `on_change` / `on_input` 全交互入口矩阵（含 macOS `NSTextInputClient` 组词/取消/失焦提交、点击定稿、`A11yAction::SetValue`、双绑 `bind_value ↔ on_change`）是否存在漏触发或编程写入误触发 | `D-01`, `D-02` | `M-02.1` 编写覆盖全部 12+ 交互入口及 3 种编程写入负向入口的确定性矩阵单测；`M-03.1` 在真实 macOS 宿主测试补验端到端路径 | 未退休 |
| `R-06` | `windows-latest` / `ubuntu-latest` / `macos-latest` 三平台远程 CI（含 MSVC `-W4 -WX`、外部多包打包与 `verify-clean-clone.sh`）是否存在未预料跨平台回归 | `D-05`, `REQ-06` | `M-03.1` 本机通过全量 `ci.sh` + `test-external-app.sh` + `verify-clean-clone.sh` 后建 PR，实时监控三平台 CI 至 100% 全绿再合并；若远程某平台报错，当步定位修复并重跑全绿 | 未退休 |

## 5. 验收契约

### C-01：编辑器三层分离响应式信号与 `MountedTextEditor` 级联构建器（核心目标 1 / `REQ-01`）
- **性质**：A 类（具体响应式读写、通知过滤、IME 保护、交互与编程隔离行为）+ B 类（全仓结构体 RC 清理与 `TextEditorState`/`TextEditorView` 零闭包/零 `@delta.Scoped*` 全量核验）。
- **人口权威来源**：`src/editor/state.mbt`、`src/editor/view.mbt`、`src/app/{blueprint,facade,session}.mbt` 及全仓 `src/` 全部 `.mbt` 文件（由 `scripts/check-rc-cleanup.sh` 按包目录枚举）。
- **信任基**：MoonBit 1.0 编译器、`@delta.Runtime`（`diagnostics().active_custom_signals` / `is_clean()`）、`scripts/check-rc-cleanup.sh`（先跑 `--self-test` 24 例）。
- **未知即失败**：`check-rc-cleanup.sh` `unknown > 0` 或 `violations > 0` 即失败；任一三后端测试失败即失败。
- **残余容忍**：`0`（抄自 Task 价值判断）。
- **资格化方式**：`scripts/check-rc-cleanup.sh --self-test`（19 负向拒收 + 5 正向通过）；正反对照单测覆盖「变更必通知 / 无变更（光标移动、闪烁、拖拽、IME 未提交）0 通知」与「全部交互入口触发 `on_change`/`on_input` / 外部编程 `set_text`、`apply_external_text`、`bind_value` 0 触发」。
- **立项真实切片实测**（`evidence/d0/baseline-gates.txt` & `evidence/d0/baseline-tri-target-slice.txt`）：
  - `check-rc-cleanup.sh --self-test`：`24/24`（`negative_rejected=19 positive_passed=5`）；`check-rc-cleanup.sh`：`files=41 audited_structs=31 violations=0 unknown=0`；
  - `state_mbt_delta_refs=0`、`view_mbt_scoped_refs=0`；
  - `./src/focus ./src/editor ./src/app` 三后端：`native 134/134 (6s)`、`js 134/134 (6s)`、`wasm-gc 134/134 (3s)`，单位成本 `15s/三后端全跑`。
- **A 类命令与预期**：`moon check --deny-warn --target {native,js,wasm-gc} ./src/editor ./src/app` 与 `moon test --target {native,js,wasm-gc} ./src/editor ./src/app` 全部 `exit 0` 且零警告；`bash scripts/check-rc-cleanup.sh --self-test && bash scripts/check-rc-cleanup.sh` 输出 `violations=0 unknown=0`。

### C-02：焦点 6 阶段按键路由与编辑器视觉脏位内聚（核心目标 2 / `REQ-02`、`REQ-03`）
- **性质**：A 类（6 阶段时序、`prevent_default`/`consume`/`stop_propagation`/`stop_immediate_propagation` 组合矩阵、脏布局期 0 提前塑形查询、同帧 `A -> B -> A`/`set_caret`/`select_all`/`set_style`/`set_text_layout_query`/`Resize` 视觉同步、4K `CaretBlinkTick < 1000 px²`）+ B 类（`src/app/` 全目录零私有手工标脏补丁、零 `on_key_preview` 补丁、全部既有 `on_key` 调用点兼容核验）。
- **人口权威来源**：`src/focus/`、`src/editor/`、`src/app/`、`src/widgets/` 全部 `.mbt` 源文件。
- **信任基**：MoonBit 1.0 编译器、三后端单测、`VirtualHost` 帧统计与 `ENDURANCE_200_ISO_PASS`、`grep` 原始输出核对。
- **未知即失败**：任一阶段时序断言失败、任一 `src/app/` 残留 `mark_editor_visuals_dirty` / `RegisteredEditor.visuals_dirty`、或 4K `CaretBlinkTick` 面积 `>= 1000 px²` 即失败。
- **残余容忍**：`0`（抄自 Task 价值判断）。
- **资格化方式**：构造计数 `TextLayoutQuery` 证明脏布局期 `after_state_mutation()` 产生 `0` 次提前 `caret_rect`/`selection_rects` 查询，布局后单次 `sync_visuals()` 精准同步；构造 `ed..on_key(...)` 拦截 `ArrowDown`/`ArrowUp`/`Enter`/`Escape` 正反对照证明 `prevent_default()`/`consume()` 阻止编辑器默认移动，放行时编辑器消费且不向父容器冒泡泄漏。
- **立项真实切片实测**（`evidence/d0/baseline-gates.txt`、`evidence/d0/baseline-tri-target-slice.txt` & `evidence/d1/c02-regex-qualification.txt`）：
  - 精确整词禁止正则正反对照：`baseline_hits=28`（基线全量命中）、`forbidden_sample_hits=4`（覆盖字段定义/成员读写/旧辅助函数）、`legal_api_hits=0`（不误伤 `ed.view.mark_visuals_dirty()` 与 `ed.view.needs_visual_sync()`）；`focus_on_key_callers=7`；
  - `ENDURANCE_200_ISO_PASS ... blink4k_max_area=35 ... runtime_clean=true`（三后端均通过，单位成本 `15s/三后端全跑`）。
- **A 类命令与预期**：`moon test --target {native,js,wasm-gc} ./src/focus ./src/editor ./src/widgets ./src/app` 全部 `exit 0`；`grep -rnE '(^|[^A-Za-z0-9_])(mark_editor_visuals_dirty(_by_focus)?|visuals_dirty)([^A-Za-z0-9_]|$)' src/app/` 与 `grep -rn 'on_key_preview' src/` 输出均为空。

### C-03：剪贴板公开门面、全仓门禁与三平台 CI 合入 `origin/main`（核心目标 3 / `REQ-04`、`REQ-05`、`REQ-06`）
- **性质**：A 类（`ViewCtx::write_clipboard` / `read_clipboard`、`disposed` 与宿主写失败边界、`VirtualHost`/C11/macOS 真实宿主与外部多包消费、三平台 CI 与 `origin/main` 干净克隆验证）+ B 类（全仓文档/链接/路径卫生、全仓 `.mbti` 零漂移、`moonbit_init == 1` 与全部导出符号匹配、四只读上游零污染）。
- **人口权威来源**：本仓全部 11 个 MoonBit 包、`platforms/{shared,macos,windows}/`、`scripts/`、`docs/` 及 `origin/main` 干净克隆。
- **信任基**：`scripts/ci.sh`、`scripts/check-docs.sh`、`scripts/check-rc-cleanup.sh`、`scripts/audit-native-symbols.mjs`、`scripts/test-external-app.sh`、`scripts/verify-clean-clone.sh` 及 GitHub Actions `ubuntu-latest`/`macos-latest`/`windows-latest`。
- **未知即失败**：任一门禁非零退出、任一机器私有路径命中、任一上游工作树非空、任一远程 CI 平台非 `SUCCESS` 即失败。
- **残余容忍**：`0`（抄自 Task 价值判断）。
- **资格化方式**：正反对照验证 `ViewCtx::write_clipboard` 在宿主返回 `false` 时不覆写 `in_memory_clipboard` 且返回 `false`、`disposed` 后返回 `false`/`None`；`verify-clean-clone.sh` 在无手工干预的干净克隆上全链路复现。
- **立项真实切片实测**（`evidence/d0/baseline-gates.txt`）：`DOCS_CHECK_PASS docs=4 links=81 scanned_files=167 root_pub=1 app_leaks=0`，`RC_CLEANUP_PASS violations=0 unknown=0`；全量 `ci.sh` + `verify-clean-clone.sh` 单位成本参考上个同仓任务实测（单圈独立验收 `5 min/圈`，远程三平台 CI 合并步骤约 `20–40 min`）。
- **A 类命令与预期**：`PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh`、`bash scripts/test-external-app.sh`、`PRISM_C11=required PRISM_MACOS=required bash scripts/verify-clean-clone.sh` 全绿；`gh pr checks` 3/3 `SUCCESS` 且合入 `origin/main` 后独立验收者在 `origin/main` 干净克隆复验通过。

## 6. 圈计划

| 里程碑 | 状态 | 可观察结果 | 覆盖要求 | 前置 | 退休风险 | 进度量与初值 | 估算圈数 | 初始步划分 |
|---|---|---|---|---|---|---|---|---|
| `M-01` | `开放` | `@focus.FocusManager` 6 阶段按键路由（`capture?` + `set_default_key_handler`）与 `@editor.TextEditorView` 零闭包双自定义信号 + 内聚 `visuals_dirty`（跳过脏布局期无效查询）在三后端（含直接下游 `./src/app`）闭环通过且 `.mbti` 同步 | `REQ-01`（L1/L2）、`REQ-02`（focus 层）、`REQ-03`（editor 层）、`REQ-05`（部分） | 无 | `R-01`、`R-02`（editor 部分）、`R-03`（focus 部分） | `remaining_steps(down): 3` | 1 圈（依据：双核心子包高内聚修改 + 三后端单测，参考同仓上任务常规步中位 `16.5 min`） | `M-01.1`：实现 `src/focus/` 6 阶段路由与 `src/editor/` 双信号+内聚脏位，补齐三后端单测，执行 `update-mbti.sh`、`check-rc-cleanup.sh` 与 `./src/focus ./src/editor ./src/widgets ./src/app` 三后端全绿 |
| `M-02` | `开放` | `MountedTextEditor` 6 项 `..` 级联方法（`bind_value`/`on_change`/`on_input`/`on_submit`/`on_focus`/`on_key`）、`RegisteredEditor` `Scoped*` 清理、编辑器与 `ButtonBuilder::focusable` 迁至 `Phase 2c`、`src/app/` 28 处手工标脏补丁清零、`set_text_layout_query`/`Resize` 标脏与 `ViewCtx` 剪贴板公开加固全栈打通，本机 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` 全绿 | `REQ-01`（L3）、`REQ-02`（app 层）、`REQ-03`（app 层）、`REQ-04`、`REQ-05` | `M-01` | `R-02`、`R-03`、`R-04`、`R-05` | `remaining_steps(down): 2` | 1 圈（依据：`src/app/` 集成 + 完备交互矩阵单测 + 全量本地 `ci.sh`，参考同仓上任务中位 `17 min`） | `M-02.1`：完成 `src/app/{blueprint,facade,session,workspace}.mbt` 全部改造与三后端全矩阵测试（含 200 轮长稳压测与 4K 微脏区），执行 `update-mbti.sh`、`check-docs.sh`、`check-rc-cleanup.sh` 与 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` |
| `M-03` | `开放` | macOS 真实宿主与干净克隆复验通过、合并最新 `origin/main`、PR 在 `ubuntu-latest`/`macos-latest`/`windows-latest` 三平台 CI 100% 全绿并合入 `origin/main`，独立验收者在 `origin/main` 干净克隆完成终验 | `REQ-05`、`REQ-06` | `M-02` | `R-06` | `remaining_steps(down): 1` | 1–2 圈（含远程三平台 CI 等待与跨平台实测缓冲） | `M-03.1`：补齐/核验 macOS 真实宿主与外部多包回归，合并最新 `origin/main`，本机全绿通过 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh`、`test-external-app.sh` 与 `verify-clean-clone.sh`，建 PR 并监视三平台 CI 全绿后 `--merge` 合入 `origin/main` |

**量反映不了的完成条件**（验收者每圈核对）：
- `M-01`：`TextEditorState` 零 `@delta`/闭包；`TextEditorView` 零闭包/零 `Scoped*`；`make_rejected_view` 零信号分配；销毁后 `active_custom_signals == 0`；脏布局期 `after_state_mutation()` `0` 次提前 `TextLayoutQuery` 查询；`FocusManager` 严禁 `on_key_preview` 补丁。
- `M-02`：`MountedTextEditor` 公开字段与 `.mount()`/`.handle()` 100% 兼容；`text_editor(...)` 12 参数签名未扩增；`src/app/` 零 `RegisteredEditor.visuals_dirty` / `mark_editor_visuals_dirty*`；外部编程写入 `0` 次触发 `on_change`/`on_input`；`check-rc-cleanup.sh` `violations=0 unknown=0`；`platforms/windows/prism_windows_host.cpp` 零改动；4K `CaretBlinkTick` 面积 `< 1000 px²` 且空闲帧 `0` 布局补丁。
- `M-03`：`origin/main` 已包含 PR 合并提交；GitHub Actions `ubuntu-latest`/`macos-latest`/`windows-latest` 3/3 `SUCCESS`；`origin/main` 独立干净克隆 `verify-clean-clone.sh` 一次通过；全任务目录零机器私有绝对路径；四只读上游工作树零污染。

## 7. 估算与硬预算

- **预计总圈数 `C = 4`**（3 个执行步对应 3 圈，加 1 圈返工或远程 CI 缓冲）。
- **单位成本依据**：取自本仓上一个已完成任务（`docs/prism-desktop-ergonomics-timers-appearance-and-shortcuts/retro.md` 终止总结实测值）：常规编码步工作者中位墙钟 `16.5 min/步`、最终 PR/三平台 CI 步约 `25–58 min`（取决于 GitHub Actions 队列）、独立验收者中位墙钟 `5 min/圈`、复评率 `0.00`；加上本任务立项实测三后端核心包切片 `15s/次`。
- **下一次核对点**：`M-01.1`（第 1 圈验收完成后核对实际工作者/验收者墙钟与 `C = 4` 是否仍成立）。
- **硬预算**：
  - 付费验证上限：`0 美元`（来源：Task 价值判断；已用量：`0 美元`）。
  - 其余时间/圈数无用户硬上限（`C = 4` 仅为参照估算）。
