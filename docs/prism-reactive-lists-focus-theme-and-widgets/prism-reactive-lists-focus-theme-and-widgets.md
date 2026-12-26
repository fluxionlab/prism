```text
status: 已完成
design-round: 1/3
cycle: 7/6
current-milestone: M-05
milestones: 5/5
risks: 5/5
progress: milestones_completed(up): 0, 0, 1, 2, 3, 3, 4, 5
reentries: 0
next-step: 无（任务已完成，移交主 agent 补充终态总结、提交落盘流程文档、同步 main 并触发队列接力）
```

# 设计文档：同构响应式动态列表、焦点快捷键防护、运行时主题热切换与桌面控件人体工学

## 1. 背景与基线

- **仓库与分支**：隔离 worktree `/Users/draco/Work/fluxionlab/prism/prism-reactive-lists-focus-theme-and-widgets`，分支 `prism-reactive-lists-focus-theme-and-widgets`（从 `main` 切出）。
- **任务起始 Git Revision**：
  - `fluxionlab/prism`：`7f624212f545af1866a156e696aad8427cff5463`（工作树洁净，仅含本任务生成的 `docs/prism-reactive-lists-focus-theme-and-widgets/`）
  - 只读上游 `.deps/delta`：`7a803b7c2da4c4f4e5f927fd14d47aaf78712b8e`
  - 只读上游 `.deps/layout`：`4639a577273d97fd9635fa73a875f631819d268f`
  - 只读上游 `.deps/locus`：`d160a940a47f9b01c1176d46c8dadd35060de174`
  - 只读上游 `.deps/headless`：`c0b970aba56d39059986fb3fc1bf9ca65e6ab001`
- **工具链版本**：`moon 0.1.20261207 (454d7df 2026-12-07)`，`node v26.13.0`。
- **d0 实测基线（证据位于 `docs/prism-reactive-lists-focus-theme-and-widgets/evidence/d0/`）**：
  - `scripts/check-docs.sh`：`DOCS_CHECK_PASS docs=4 links=81 scanned_files=173 root_pub=1 app_leaks=0`（0.062s，`evidence/d0/check_docs.log`）。
  - `scripts/check-rc-cleanup.sh --self-test`：`RC_CLEANUP_SELF_TEST_PASS cases=24 negative_rejected=19 positive_passed=5 temp_cleaned=1`（0.059s，`evidence/d0/rc_self_test.log`）。
  - `scripts/check-rc-cleanup.sh`：`RC_CLEANUP_PASS files=41 audited_structs=33 closure_enums=2 violations=0 unknown=0`（0.316s，`evidence/d0/rc_audit.log`）。
  - 目标 6 同构包（`focus`/`editor`/`virtual`/`widgets`/`a11y`/`app`）测试全绿：`242/242` passed（`native` 5.230s、`js` 6.804s、`wasm-gc` 3.914s，含 `ENDURANCE_200_ISO_PASS`，`evidence/d0/test_iso_{native,js,wasm}.log`）。
  - 单一 release `foreign_library` 符号审计（`src/spine_native`）：`moonbit_init=1 exported=57/57`（10.772s，`evidence/d0/symbol_audit.log`；注意：当前基线已有 57 个 `#export_name` 符号，本任务保持 57/57 不变）。
- **源码现状核实**：
  - `src/app/moon.pkg` 当前未直接导入 `fluxionlab/headless`（`src/virtual`、`src/widgets`、`src/editor` 已导入），而 `scripts/gen-external-wrapper.mjs`（第 877 行）已将 `headlessDir` 自动写入 `moon.work`。`d1` 立项最小实验（`evidence/d1/exp_b03_external_headless_and_batch_dispose.log`）实测证明：即使上游库 `.mbti` 直接导出 `@headless.ReconcileError[K]`（引入 `"fluxionlab/headless/reconcile"`），未在 `moon.mod` 声明 `fluxionlab/headless` 的外部消费者在 `native`/`js`/`wasm-gc` 三后端均零警告通过 `moon check --deny-warn` 与 `moon test`。
  - `.deps/headless/src/reconcile/keyed_reconciler.mbt` 已实现三阶段 `KeyedReconciler[T, K]`（`try_new`、原子 `OwnerScope` 分配、单 `rt.batch` 提交 `mount -> pre-sync index -> on_update -> on_move -> batch-end dispose`、`stats()`、`diagnostics()`），其内部通过 `source.on_change(scheduler?, ...)`（`.deps/delta/src/patch/channel.mbt:223-254`）经 `scheduler.schedule(job)` 派发每次 `apply_patches(batch)`，因此可通过包装 `@delta.Scheduler` 在不改只读上游前提下精确包裹每次补丁批。
  - `.deps/headless/src/reconcile/tree_key_projection.mbt:1762-1806` 实证 `TreeKeyProjection::replace_roots` 以新输入 `TreeNodeInput.expanded` 为权威覆盖整棵树展开态并清除未标记展开的旧键，故 `VirtualTree::bind_roots` 必须在 `src/virtual/` 层预先合并旧树展开态后再调用 `replace_roots`。
  - `.deps/layout/src/tree/topology.mbt:196` `LayoutTree::insert_child_at` 与 `.deps/locus/src/scene/scene_graph.mbt:369` `SceneGraph::insert_child` 均原生支持同父重排且保留存续节点缓存/仅标 `DIRTY_ORDER`；`src/a11y/tree.mbt:760` 支持 `register_node(..., index?)`、`reparent_node(..., index?)` 与 `reorder_children`。
  - `.deps/delta/src/core/runtime.mbt:982,5663` 及 `d1` 最小实验（`evidence/d1/exp_b03_external_headless_and_batch_dispose.log`）证实 `Runtime::create_manual_effect_for_signal`（默认 `SyncScheduler`）在 `rt.batch` 嵌套归零退出时自动同步冲刷，且在回调内自毁 `dispose_effect` / `dispose_signal` 后 `rt.diagnostics().is_clean() == true`。
  - `src/editor/view.mbt:1164` 实证 `TextEditorView::set_style` 无条件执行 `self.scroll_to_caret_pending = true`，即仅改色时也触发滚回光标缺陷。

## 2. 目标与完成定义

| 核心目标 / 编号要求 | 对应决定 | 验证契约 | 交付里程碑 |
| --- | --- | --- | --- |
| 核心目标 1 / REQ-01（`ViewCtx::for_each` + 四棵树混排锚点 + `parent_focus`） | D-01 | C-01 | M-01 |
| 核心目标 1 / REQ-02（`mount_keyed` / `mount_when_some` / `mount_dynamic` 锚点 + `VirtualTree::bind_roots`） | D-01, D-06 | C-01 | M-01 |
| 核心目标 2 / REQ-03（焦点/IME 自省 + 无环快捷键防护 + AltGr + macOS `Cmd+Y`） | D-02 | C-02 | M-02 |
| 核心目标 2 / REQ-04（批末确定性焦点回退 + `BoxBuilder::a11y` 默认 `FOCUS` 掩码） | D-03 | C-02 | M-02 |
| 核心目标 3 / REQ-05（全组件运行时主题热切换 + `EditorConfig.read_only`） | D-04, D-05 | C-03 | M-03 |
| 核心目标 3 / REQ-06（`VirtualList` `StickToBottom` + `SplitPane` 尾窗格定宽/折展 + `Popover`/`Tooltip` `auto_size`） | D-06, D-07 | C-03 | M-04 |
| 核心目标 1-3 / REQ-07（头文件缓存防护 + 全仓门禁 + 外部消费 + 干净克隆 + 三平台 PR 合入 `main`） | D-08 | C-01, C-02, C-03 | M-05 |

**完成定义**：全部 3 份核心目标契约（`C-01`、`C-02`、`C-03`）通过，全部 5 条风险（`R-01..R-05`）退休，全部 5 个里程碑（`M-01..M-05`）状态为 `已完成` 且 PR 经 GitHub Actions 三平台全绿合入 `main`。

## 3. 决定登记

### D-01：四棵树独立递归 Slot 树架构、`ReconcileBatchScheduler` 与 `ViewCtx::for_each` / `mount_keyed` / `mount_when_some`
- **结论**：
  1. **零外层包装盒与三树独立递归 `TreeSlotNode[Id]`（彻底解决 A11y 跨无 `.a11y()` 中间 `box` 与嵌套动态槽穿透）**：
     - 严禁在 `for_each`、`mount_keyed`、`mount_when_some`、`mount_dynamic` 外插入额外 `LayoutNodeId`/`SceneNodeId`/`A11yNodeId`。
     - 在 `ViewCtx` 上为三棵物理树分别维护独立的递归槽位指针：`layout_slot : TreeSlotNode[@layout.LayoutNodeId]`、`scene_slot : TreeSlotNode[@locus.SceneNodeId]`、`a11y_slot : TreeSlotNode[@a11y.A11yNodeId]`，加上 `parent_focus : @focus.FocusId`。每个 `TreeSlotNode[Id]` 为有序树节点（`Leaf(Id)` 或 `Group(children : Array[TreeSlotNode[Id]])`，持有父槽引用以计算当前物理父容器内的精确 DFS 前置存活叶子数 `prefix_count()`）。
     - **透传分离规则**：`box(ctx)` 创建新 `layout_node` 与 `scene_node` 时，为 `BoxBuilder::children` 创建绑定该新节点的**全新** `layout_slot`/`scene_slot` 根；而在 A11y 树上，`box(ctx)` 在构造时即于 `ctx.a11y_slot` 的当前声明位置预留一个子 `Group` 槽位 `box_a11y_slot`：
       - 若调用了 `BoxBuilder::a11y(...)`（或 `a11y_id` 触发注册），在 `box_a11y_slot` 的 `prefix_count()` 位置将新 `aid` 注册至祖先 `parent_a11y`，并给 `children` 分配以 `aid` 为物理父节点的**全新** `a11y_slot` 根；
       - 若未调用 `.a11y(...)`（无 a11y 中间盒透传），`children` 直接接收 `box_a11y_slot`（物理父仍为祖先 `parent_a11y`），因此无论跨多少层无 `.a11y()` 中间 `box` 或嵌套动态槽，任何后代注册的 `A11yNodeId` 都挂在正确的嵌套 `Group` 下，其 `prefix_count()` 与所在动态槽的扁平叶子列表均 100% 精确。
     - `ViewCtx::child_ctx` 创建独立物理父容器上下文时初始化对应的全新槽位根（若省略 `a11y_parent` 沿用祖先 `parent_a11y` 则在当前 `ctx.a11y_slot` 下派生子 `Group` 透传）。
  2. **全部 13 类子元素入口统一接入（含子包直接 `append_child` 的复合控件）**：
     - 全部挂载入口（`box`、`text`、`static_text`、`button`、`text_editor`、`split_pane`、`scroll_view`、`virtual_list`、`virtual_table`、`virtual_tree`、`drop_zone`、`native_slot`、`register_a11y` 及嵌套动态槽）均通过 `ViewCtx` 的槽位附着辅助函数挂入父节点：
       - 直接在 `src/app/` 构造的节点（`box`、`text`、`static_text`、`button`、`drop_zone`、`native_slot`、`register_a11y`）：追加 `Leaf(id)` 到当前槽，以 `idx = leaf.prefix_count()` 调用 `LayoutEngine::insert_child_at` / `SceneGraph::insert_child` / `A11yTree::register_node(..., index=idx)`；
       - 由子包内部 `append_child` 挂到父末尾的复合控件（`text_editor`、`split_pane`、`scroll_view`、`virtual_list`、`virtual_table`、`virtual_tree`）：构造返回后在 `@app` 门面立即将其根 `layout_node` 与 `scene_node` 追加为 `Leaf` 进 `ctx.{layout,scene}_slot`，并以 `idx = leaf.prefix_count()` 立即原地重定位（`LayoutEngine::insert_child_at` 与 `SceneGraph::insert_child` 均支持同父原地移动且不丢缓存，见 `topology.mbt:206-225` 与 `scene_graph.mbt:386-408`）；
       - 每个 `Leaf` 与动态 `Group` 随其 `OwnerScope::on_cleanup` 自动从父槽摘除，防止悬空引用与偏移漂移。
  3. **`KeyedReconciler` 零上游改动批包裹（`ReconcileBatchScheduler`）与无条件批末四树同步**：
     - 鉴于 `.deps/headless/src/reconcile/keyed_reconciler.mbt:273-277,842-944` 中 `try_new` 自注册 `source.on_change(scheduler?, ...)` 且 Phase 3 顺序固定为 `mount -> update -> on_move -> on_unmount + dispose`，在 `src/app/` 实现轻量 `ReconcileBatchScheduler`（实现 `@delta.Scheduler`，内含 `inner : @delta.QueueScheduler` 与绑定在 `region_scope` 上的 `@delta.ScopedAction` 批末钩子，确保 `check-rc-cleanup.sh` 零违例）传入 `KeyedReconciler::try_new(..., scheduler=wrapped_sched)`。
     - 经 `.deps/delta/src/patch/channel.mbt:223-254` 证实，`RxList::on_change` 每次派发 `apply_patches(batch)` 均通过 `wrapped_sched.schedule(job)` 调度。`wrapped_sched.schedule(job)` 转发至 `core.scheduler.schedule` 执行：
       `core.focus.with_deferred_focus_fallback(slot_root=region_focus_group, () => { job(); sync_region_order() })`。
     - **闭环保障**：① 每次补丁批（无论纯插入、纯删除、`SetAt` 换 key、`Reorder`、`ReplaceAll` 还是 `Clear`，不依赖 `on_move` 是否触发）在 `job()` 完整跑完 `mount` 与 `on_unmount + scope.dispose()` 之后，无条件执行一次 `sync_region_order()`，从而天然消除 `mount` 先于 `dispose` 时的暂态占槽错位；② `sync_region_order()` 按最终 `reconciler.keys()` 重排三棵树的 `region_group.children`（含每项下经无 `.a11y()` `box` 透传的全部后代 `a11y` 叶子），从 `base = region_group.prefix_count()` 起仅对位置偏移的叶子调用 `layout.insert_child_at` / `scene.insert_child` / `a11y.reparent_node`，绝不触碰静态前缀与后缀兄弟；③ 同步调用 `focus.reorder_children(ordered_item_focus_groups, parent=Some(region_focus_group))`，且发生在 `with_deferred_focus_fallback` 退出之前，确保批末焦点回退按最终列表顺序挑选首个可聚焦项；④ `try_new` 初次挂载后及 `ForEachHandle::resync()` 内部同样执行 `with_deferred_focus_fallback + sync_region_order()`。
  4. **焦点树层级传播与公开 API**：
     - `ViewCtx` 增加 `parent_focus : @focus.FocusId`（根为 `FocusId::none()`）；`box` 与每个动态槽（`for_each`/`mount_keyed`/`mount_when_some`/`mount_dynamic`）在 `ctx.parent_focus` 下按声明顺序创建不可聚焦结构分组 `FocusId`（`focusable=false`），`for_each` 每项创建子项分组 `FocusId`；`button.focusable`、`text_editor`、`ViewCtx::register_focus_node` 未显式指定 `parent` 时默认挂载至 `ctx.parent_focus`。
     - 在 `src/app/` 新增 `ViewCtx::for_each[T, K : Hash + Eq](self, @list.RxList[T], key_of~ : (T) -> K, render_item~ : (ViewCtx, @core.Atom[T], @core.Atom[Int32]) -> Unit, item_eq? : (T, T) -> Bool, on_error? : ((@headless.ReconcileError[K]) -> Unit)?) -> Unit` 及返回控制器句柄的 `ViewCtx::for_each_handle`（暴露 `keys()`、`length()`、`stats()`、`last_error()`、`resync()`、`is_alive()`）；新增 `ViewCtx::mount_keyed[K : Eq]` 与 `ViewCtx::mount_when_some[T : Eq]`（借助 `scheduler=core.scheduler` 批处理保证同帧多次状态写入只挂载最终稳定分支，键值相等不重建）；升级 `mount_dynamic` 共用同一递归槽位与 `with_deferred_focus_fallback(slot_root=region_focus_group, ...)` 机制。
     - `d1` 最小实验已实证：在 `src/app/pkg.generated.mbti` 直接使用 `@headless.ReconcileError[K]` 时，未在 `moon.mod` 声明 `fluxionlab/headless` 的外部消费者在 `native`/`js`/`wasm-gc` 三后端均零警告编译通过，无需削弱或改写 REQ-01 指定签名。
- **理由**：三树独立递归槽彻底消除 A11y 透传漂移，`ReconcileBatchScheduler` 零上游改动闭环 `KeyedReconciler` 批末排序与焦点回退，`d1` 实验实证外部消费者零破坏。
- **证据位置**：`.deps/headless/src/reconcile/keyed_reconciler.mbt:273-277,842-944`、`.deps/delta/src/patch/channel.mbt:223-254`、`.deps/layout/src/tree/topology.mbt:196-225`、`.deps/locus/src/scene/scene_graph.mbt:369-408`、`src/a11y/tree.mbt:760-795`、`evidence/d1/exp_b03_external_headless_and_batch_dispose.log`。
- **被否方案**：用额外 `LayoutNodeId` 包裹动态区（破坏 Flexbox/Grid）；单层 `ChildSlotContainer`（无法处理无 `.a11y()` 中间 `box` 透传）；依赖 `on_move` 同步（漏掉纯删插与 `mount`-before-`dispose` 暂态）。
- **错误返工后果**：需重做 `M-01` 动态挂载与焦点传播机制。

### D-02：无环焦点/IME 自省与向后兼容快捷键防护
- **结论**：
  1. `src/focus/moon.pkg` **保持仅依赖 `fluxionlab/delta` 与 `fluxionlab/locus`**，绝不反向导入 `@editor`。
  2. 在 `src/focus/` 新增公开枚举 `#derive(Eq, Hash, Debug) pub(all) enum EditorShortcutFilter { AllowAll; AllowPrimaryCommandOnly }`，并在 `FocusManager` 增加无环状态谓词注入方法 `set_input_guard_provider(self, is_editable_editor_focused~ : (() -> Bool)?, is_ime_composing~ : (() -> Bool)?) -> Unit`（在 `FocusManager::dispose()` 中置 `None`，遵守 RC 清理门禁）。`AppSession::new_with_runtime` 在构造 `AppCore` 后自动注入指向 `core.has_focused_editable_text_editor()` 与 `core.has_active_ime_composition()` 的谓词。
  3. 在 `FocusManager::register_shortcut` 与 `ViewCtx::register_shortcut` 新增可选参数 `ignore_during_ime? : Bool = true` 与 `editor_filter? : @focus.EditorShortcutFilter = AllowAll`（保持 100% 向后兼容，Modal `Escape` 与 `editor_interaction_test.mbt` `Option+E` 行为不变）；新增便捷方法 `ViewCtx::register_command_shortcut`（默认 `editor_filter=AllowPrimaryCommandOnly`, `ignore_during_ime=true`）。
  4. `FocusManager::dispatch_key` 在匹配快捷键前检查：① 若 `is_ime_composing()` 为真且该快捷键 `ignore_during_ime == true`，跳过该快捷键；② 若 `is_editable_editor_focused()` 为真且该快捷键 `editor_filter == AllowPrimaryCommandOnly`，仅当按键为纯平台主命令组合键时放行——macOS：`mods.meta() && !mods.ctrl()`；Windows/Linux：`mods.ctrl() && !mods.alt() && !mods.meta()`（显式排除 `AltGr = ctrl && alt`）。
  5. 在 `AppCore::handle_editor_key_event` 中，当平台为 `MacOS`、编辑器可编辑、按键为 `Primary+Y`（`Cmd+Y`）且 `!view.state().can_redo()` 时，**不消费也不阻断冒泡**，放行给外层或应用层快捷键/菜单；有 Redo 历史时则执行 `view.redo()` 并消费。
  6. 在 `ViewCtx`、`AppSession` 与 `VirtualHost` 公开 `focused_text_editor() -> @editor.TextEditorView?`、`has_focused_text_editor() -> Bool`、`has_focused_editable_text_editor() -> Bool`、`has_active_ime_composition() -> Bool`。
- **理由**：彻底消除包循环依赖，默认参数 100% 兼容所有既有调用点与测试。
- **证据位置**：`src/focus/moon.pkg`、`src/focus/manager.mbt:2575`、`src/app/blueprint.mbt:424-465`。
- **被否方案**：将 `editor_filter` 默认值设为 `AllowPrimaryCommandOnly`（会破坏既有 `Option+E` 与 Modal `Escape` 测试）；让 `src/focus` 导入 `src/editor`（引入循环依赖）。
- **错误返工后果**：需重做 `M-02` 快捷键分发与测试。

### D-03：批末/结构刷新末尾确定性焦点回退与 `BoxBuilder::a11y` 默认 `FOCUS` 掩码
- **结论**：
  1. 在 `FocusNodeOptions`、`FocusManager::register_node` 与 `ViewCtx::register_focus_node` 新增可选 `fallback? : FocusId`（`FocusNodeOptions` 新增字段 `fallback : FocusId?`，`FocusNodeOptions::new` 与 `default()` 保持默认 `None` 向后兼容）。
  2. 在 `FocusManager` 新增嵌套推迟上下文 `with_deferred_focus_fallback[T](self, slot_root? : FocusId, () -> T) -> T`（管理 `deferred_removal_depth` 与当前动态槽根 `active_slot_root`）。
  3. 在 `remove_node_internal` 卸载持有焦点的节点时（若非 `suppress_removal_fallback` 且非 `popped_top_trap`）：
     - 先快照被移除聚焦节点的显式 `fallback`、存活祖先链（由近到远）、roving 邻居、`active_slot_root` 以及 `blur_callbacks`；
     - 若处于 `self.rt.in_batch() || self.deferred_removal_depth > 0`：将 `self.focused` 暂置 `None`，把待结算记录存入 `pending_removal_fallback`，并按需惰性注册一个 `rt.without_owner` 的 `@delta` 手动信号与 `SyncScheduler` 效果并触发 `rt.notify_signal`（在结算时或 `FocusManager::dispose()` 中立即释放该信号与效果，保证空闲态 `rt.diagnostics().is_clean()` 零残留）；
     - 结算触发时机：在 `end_deferred_focus_fallback`（当 `deferred_removal_depth == 0` 且 `!rt.in_batch()`）或 `rt.batch` 最外层退出触发的 `SyncScheduler` 回调中执行一次结算：若期间已建立存活且 `is_effectively_focusable` 的新焦点则直接保留（仅触发原节点的 `blur_callbacks`）；否则按确定性顺序挑选目标：① 显式 `fallback`（存活且 `is_effectively_focusable`）-> ② `slot_root` 新挂载子树内按 DFS 首个 `is_effectively_focusable` 后代 -> ③ 已有 `roving_fallback`（若处于 RovingGroup）-> ④ 最近存活且 `is_effectively_focusable` 祖先节点 -> `None`，并以 `FocusReason::NodeRemoved` 完成通知；
     - 若不在批处理也不在推迟上下文内（同步单独调用 `unregister_node`）：仍立即同步按「显式 `fallback` -> `roving_fallback` -> 最近存活可聚焦祖先 -> `None`」结算，兼容全部既有单测。
  4. `mount_dynamic`、`mount_keyed`、`mount_when_some` 的分支切换直接包裹在 `focus.with_deferred_focus_fallback(slot_root=region_focus_group, ...)` 中，而 `for_each` 按 `D-01` 第 3 条经 `ReconcileBatchScheduler`（以及 `ForEachHandle::resync()`）将 `KeyedReconciler` 每次补丁批与批末 `sync_region_order()` 整体包裹在同一 `with_deferred_focus_fallback(slot_root=region_focus_group, ...)` 中，确保「先卸旧分支再挂新分支」、「`for_each` 删除聚焦项并同步最终列表顺序」以及同 batch 内「先聚焦后卸载」均在结构刷新末尾统一确定性结算。
  5. 在 `BoxBuilder::a11y` 将 `action_mask~ : Int32 = 0` 改为可选 `action_mask? : Int32`：当调用方未显式传 `action_mask`（`None`）且传入了有效且可聚焦（`is_intrinsically_focusable` 或 `is_alive && focusable`）的 `focus_node` 时，自动将掩码设为 `@a11y.A11Y_ACTION_MASK_FOCUS`；若调用方显式传入了 `action_mask`（包含 `0`）则严格尊重显式值。
- **理由**：同时覆盖用户直接 `rt.batch(...)` 场景和所有动态槽结构刷新场景，不修改只读上游 `@delta`，且不影响 `rt.diagnostics().is_clean()`。
- **证据位置**：`.deps/delta/src/core/runtime.mbt:982,5663`、`src/focus/manager.mbt:497-535`、`src/app/blueprint.mbt:2218-2258`。
- **被否方案**：仅在 `AppSession::render_frame_wire` 里补救焦点（`rt.batch` 退出后立即断言 `focused()` 会看到悬空 `None`）；要求修改上游 `@delta` 增加 `on_batch_end` 钩子（不必要）。
- **错误返工后果**：需调整 `M-02` 焦点回退结算路径。

### D-04：全组件零重建运行时主题热切换绑定
- **结论**：
  1. `ButtonBuilder`：保留现有 `colors` / `bind_normal_color` / `text_color`，新增 `bind_text_color(self, () -> @locus.Color) -> Unit`（直接委托 `self.label_builder.bind_color`）与 `bind_colors(self, normal~ : () -> @locus.Color, hover~ : () -> @locus.Color, pressed~ : () -> @locus.Color, disabled? : () -> @locus.Color) -> Unit`（以 `@delta.ScopedCell` 托管全部闭包，写入单一 `scene.bind_visual` 驱动零重排刷新；`colors` / `bind_normal_color` 兼容清理对应 `ScopedCell`）。
  2. `TextEditorView::set_style`（`src/editor/view.mbt:1164`）：仅当 `prev.box_style != style.box_style || prev_eff_text_layout != next_eff_text_layout || prev_eff_ts != next_eff_ts`（即排版/尺寸实际发生变化）时才置 `self.scroll_to_caret_pending = true`；仅颜色/光标色/选区色/下划线色变化时**不触碰 `scroll_to_caret_pending`**、**不脏布局**，仅更新场景视觉与选区/IME 下划线池颜色，100% 保留滚动位置、文本、光标、选区、Undo/Redo 与 IME 组合态。在 `@app` 新增 `MountedTextEditor::bind_style(self, () -> @editor.EditorViewStyle) -> Unit`（`owner` 作用域内 `autorun_with_options(scheduler=core.scheduler)`，重复调用释放前一个 `EffectHandle` 并在 `scope.on_cleanup` 置空）。
  3. `@widgets.{Popover, ContextMenu, Tooltip, SplitPane, ScrollView}`：各新增主题色更新结构体/方法 `set_theme_colors(...)`（同步更新 `config` 及当前存活场景节点视觉，零子树重建）与 `bind_theme_colors(...)`（由组件自身 `scope` 管理的 `autorun_with_options` 驱动，闭包托管于 `OwnerScope` 并在销毁时清理，确保 `check-rc-cleanup.sh` 零违例）。
- **理由**：全部通过 `@locus.SceneGraph::set_visual` / `bind_visual` 实现纯视觉局部重绘，零布局失效与零状态丢失。
- **证据位置**：`src/app/blueprint.mbt:2660-2960`、`src/editor/view.mbt:1115-1170`、`src/widgets/{popover,context_menu,tooltip,split_pane,scroll_view}.mbt`。
- **被否方案**：切主题时卸载重装组件（丢失滚动位置、选区、Undo 与 IME 组合态）。
- **错误返工后果**：局部限于 `M-03`。

### D-05：只读可划词复制文本编辑器模式（`EditorConfig.read_only`）
- **结论**：
  1. 在 `@editor.EditorConfig` 新增字段 `read_only : Bool`（`EditorConfig::new(..., read_only? : Bool = false)`，`default()` 保持 `false`），新增便捷构造函数 `EditorConfig::read_only(single_line? : Bool = false) -> EditorConfig` 及查询 `EditorConfig::is_read_only(self) -> Bool`、`TextEditorState::is_read_only(self) -> Bool`、`TextEditorView::is_read_only(self) -> Bool`。
  2. `TextEditorState`：当 `read_only == true` 时，`insert_text`、`insert_newline`、`delete_*`、`cut`、`paste`、`undo`、`redo`、`set_marked_text`、`update_composition`、`commit_composition` 均拒绝修改并返回 `false`/`None`/无操作（`set_text` / `apply_external_text` 仍允许程序化更新外部绑定只读文本）；`copy`、`select_all`、`select_word_at`、`select_line_at`、`set_caret`、`set_selection` 与全部 `move_*` 导航完全保留。
  3. `TextEditorView`：`should_show_caret()` 在 `self.state.is_read_only()` 为真时返回 `false`（隐藏闪烁光标，但选区高亮与指针单击/拖拽/双击选词/三击选行/滚轮滚动 100% 正常工作）。
  4. `AppCore` 与 `@app.text_editor`：
     - `text_editor(...)` 当 `config.read_only == true` 时，无障碍节点 `action_mask` 仅设 `A11Y_ACTION_MASK_FOCUS`（省略 `A11Y_ACTION_MASK_SET_VALUE`），且 `SetValue` 动作返回 `false`；
     - `AppCore::handle_editor_key_event` 当 `view.is_read_only()` 为真时：**仅处理并消费 `Primary+A`、`Primary+C` 以及光标/选区导航键（`Arrow*`、`Home`、`End`、`PageUp`、`PageDown` 及 macOS `Ctrl+A`/`Ctrl+E`）**；对 `Primary+X/V/Z/Shift+Z/Y`、`Backspace`、`Delete`、`Enter`、`Escape` 及普通字符/`Space` 直接返回，**绝不调用 `ctx.consume()` 或 `ctx.stop_propagation()`**；
     - `AppSession::dispatch_event_only` 中 `Ime*` 与 `ClipboardPaste` 事件对只读聚焦编辑器不做编辑；`CaretBlinkTick` 对只读编辑器跳过光标闪烁；
     - `AppSession::query_interaction_state` 中 `has_focused_editor` 仅当存在聚焦的**可编辑**（`!view.is_read_only()`）编辑器时置 `true`（与 `has_focused_editable_text_editor()` 一致），杜绝原生宿主唤起系统 IME 候选框或闪烁定时器。
- **理由**：严格对齐 Q-01 与 Q-02 跨任务契约，不改动 C-ABI 结构体即可让原生宿主在只读文本上不弹 IME。
- **证据位置**：`src/editor/types.mbt`、`src/editor/state.mbt`、`src/editor/view.mbt:952`、`src/app/blueprint.mbt:424`、`src/app/facade.mbt:1039`、`src/app/session.mbt`。
- **被否方案**：用自定义只读 `TextBuilder` 重新造选区与多击逻辑（重复实现且失去跨行/滚轮/UTF-16 选区对齐）。
- **错误返工后果**：局部限于 `M-03`。

### D-06：`VirtualList` 底部吸附（`StickToBottom`）与 `VirtualTree::bind_roots`
- **结论**：
  1. 在 `src/virtual/` 新增 `#derive(Eq, Debug) pub(all) enum VirtualAnchorPolicy { PreserveTop; Top; StickToBottom(threshold_px~ : Double) }`（构造/解析时对 `threshold_px` 做 `sanitize_non_negative`）。在 `VirtualListConfig` 新增可选字段 `anchor_policy : VirtualAnchorPolicy`：未显式传 `anchor_policy` 时，若 `preserve_anchor_at_top == true` 则映射到 `PreserveTop`，否则兼容既有行为（默认 `PreserveTop` 语义下保持既有 `preserve_anchor_at_top` 布尔行为 100% 不变——需核对既有 `virtual_list_test.mbt` 默认 `preserve_anchor_at_top=false` 断言！具体策略：在 `VirtualListConfig::new` 中 `anchor_policy? : VirtualAnchorPolicy` 为可选；若显式传入 `anchor_policy`，以它为准并同步 `preserve_anchor_at_top`；若省略 `anchor_policy`，保留 `preserve_anchor_at_top` 既有精确行为，默认 `PreserveTop` 仅当 `preserve_anchor_at_top=true` 或显式 `PreserveTop`，`Top` 表示禁用顶部锚点补偿，从而 100% 零回归既有测试）。新增 `VirtualList::anchor_policy(self)`、`VirtualList::set_anchor_policy(self, VirtualAnchorPolicy)` 与 `VirtualList::is_stuck_to_bottom(self) -> Bool`。
  2. `StickToBottom(threshold_px~)` 状态机：
     - 维护 `stuck_to_bottom : Bool`：初始挂载启用 `StickToBottom` 时置 `true` 并立即对齐 `scroll_y = max_scroll_y()`；
     - 用户主动滚轮/调用 `set_scroll_y` / `scroll_by` / `set_scroll_offset` 改变滚动位置后，检查 `max_scroll_y() - scroll_y <= threshold_px`：若超出阈值则 `stuck_to_bottom = false`（切换为历史阅读锚点保持，防止尾部新增或上方测高跳动），若滚回阈值内则恢复 `stuck_to_bottom = true`；
     - 尾部追加新项（`apply_patch`）、视口缩放或 `sync_measured_heights()` 多趟不等高行高实测收敛时，若 `stuck_to_bottom == true`，在同一帧内将 `scroll_y` 精确更新为最新 `max_scroll_y()` 并触发 `reconcile()`，使 `AppSession::compute_layout_with_convergence` 在同帧收敛至最新底部零视觉跳帧。
  3. `VirtualTree::bind_roots(self, get_roots : () -> Array[TreeNodeInput[T, K]], scheduler? : &@delta.Scheduler) -> Unit`：
     - 鉴于 `.deps/headless/src/reconcile/tree_key_projection.mbt:1762-1806` 实证 `TreeKeyProjection::replace_roots` 将新输入 `TreeNodeInput.expanded` 视为整棵树展开态的权威值（会清除未在输入标 `expanded=true` 的旧展开键），`VirtualTree::bind_roots` 在 `self.tree_scope` 内挂载 `autorun_with_options`，每次求值得到新 `raw_roots` 后，在 `src/virtual/virtual_tree.mbt` 层先基于当前 `self.projection` 快照既有节点存在性与展开态，再递归构造 `merged_roots` 交给 `self.replace_roots(merged_roots)`，严格遵循三类键确定性合并语义：
       1) **旧树已展开键（`self.projection.contains_key(k) && self.projection.is_expanded(k)`）**：强制置 `expanded = true`（保留用户已展开态，不被新快照默认 `false` 折叠）；
       2) **旧树已折叠键（`self.projection.contains_key(k) && !self.projection.is_expanded(k)`）**：强制置 `expanded = false`（保留用户已手动折叠态，不被新快照初始 `true` 重新弹开）；
       3) **新出现键（`!self.projection.contains_key(k)`）**：沿用新输入 `node.expanded`（初始空树绑定如 `roots=[]` 配合 `bind_roots` 时全部节点均归入此类，忠实按输入初始化展开态）。
     - 旧树已移除的键由 `replace_roots` 同步清理不残留；直接命令式调用 `VirtualTree::replace_roots` 保持既有权威覆盖语义零回归；`bind_roots` 重复调用时先释放旧 `EffectHandle` 并在 `tree_scope.on_cleanup` 置 `None`（满足 `check-rc-cleanup.sh`）。在 `@app.virtual_tree` 新增可选参数 `bind_roots? : () -> Array[@virtual.TreeNodeInput[T, K]]`。
- **理由**：与既有 `AppSession::compute_layout_with_convergence` 4 趟收敛管线天然无缝协同，并在 `VirtualTree` 层精确补齐 `bind_roots` 展开态保留契约，不触碰只读上游 `headless`。
- **证据位置**：`src/virtual/virtual_list.mbt:1-60,1215-1340`、`src/virtual/virtual_tree.mbt:868-945`、`.deps/headless/src/reconcile/tree_key_projection.mbt:1762-1806`、`src/app/session.mbt:834-905`。
- **被否方案**：用定时器下一帧滚底（产生一帧明显视觉跳动）。
- **错误返工后果**：局部限于 `M-01`（`bind_roots`）与 `M-04`（`StickToBottom`）。

### D-07：`SplitPane` 尾窗格定宽/折展、`@app.{scroll_view, split_pane}` 响应式尺寸与自适应测量 `Popover`/`Tooltip`
- **结论**：
  1. `SplitPane`：新增 `#derive(Eq, Hash, Debug) pub(all) enum SplitSizedPane { First; Second }`；`SplitPaneConfig` 新增 `sized_pane : SplitSizedPane`（默认 `First`）与 `second_visible : Bool`（默认 `true`），均以带默认值可选参数接入 `SplitPaneConfig::new`。
     - 当 `sized_pane == Second` 时，`initial_size`/`default_size` 及当前记忆尺寸表示**第二窗格（尾窗格）的目标尺寸**；窗口 `set_size` 缩放时保持尾窗格尺寸恒定（受 `min_second`/`min_first`/`divider_size` 钳制），主内容区 `pane_a` 自动伸缩；拖拽分割条时更新保存的尾窗格尺寸。
     - 新增 `SplitPane::is_second_visible(self) -> Bool`、`SplitPane::set_second_visible(self, Bool) -> Unit`、`SplitPane::bind_second_visible(self, () -> Bool) -> Unit`：设为 `false` 时，记录当前尾窗格尺寸（若尚未隐藏），将分割条占宽归 `0.0`（隐藏 `divider_scene`/`pane_b_scene` 且禁用分割条拖拽），`pane_a` 占满 100% 容器尺寸；重新设为 `true` 时恢复隐藏前保存的尾窗格尺寸并重新显示分割条与 `pane_b`。
     - 在 `@app.scroll_view` 新增可选参数 `viewport_size? : () -> (Double, Double)`，在 `@app.split_pane` 新增可选参数 `container_size? : () -> (Double, Double)`（委托现有 `bind_viewport_size` / `bind_container_size`）。
  2. `Popover` / `Tooltip` `auto_size`：
     - `PopoverConfig` 新增 `auto_size : Bool`（默认 `false`）、`max_width : Double?`（默认 `None`）、`max_height : Double?`（默认 `None`）；`TooltipConfig` 新增 `auto_size : Bool`（默认 `false`）、`max_width : Double?`（默认 `None`）、`max_height : Double?`（默认 `None`）；同时 `Popover::open_at_*` 支持挂载 `@layout` 内容节点（当 `OverlayLayer` 拥有 `layout` 时，为 `Popover` 创建 `panel_layout` 并提供 `Popover::panel_layout(self) -> @layout.LayoutNodeId?` 及支持 `open_at_*` 在 `mount_content` 中直接挂载布局子节点或提供 `mount_layout_content` / `ViewCtx` 友好接入）。
     - 开启 `auto_size == true` 时：先在 `OverlayLayer` 的 `LayoutEngine` 上对浮层内容容器（配置 `width: Auto`, `height: Auto`, `max_width`/`max_height` 受 `config.max_*` 与视口安全边界约束）执行一次测量，取得真实内容宽高后，再在同一帧调用 `solve_overlay_layout_with_headless`（底层 `@headless.compute_overlay_layout`）完成视口碰撞翻转与安全边距钳制，更新 `panel_scene`、`panel_layout`（含 `Tooltip` 文本节点）的最终坐标与尺寸。
     - 为支持 `AppSession::render_frame_wire` 与独立 `OverlayLayer::sync_layout(measurer)` 两种调用模式：在 `OverlayLayer` 注册轻量 `auto_size_hooks` 列表，当 `OverlayLayer::sync_layout(measurer)` 或 `AppSession::render_frame_wire`（在主布局 pass0 之前/之初）运行时自动驱动待测量的 `Popover`/`Tooltip` 完成「`LayoutEngine` 测量 -> `@headless.compute_overlay_layout` 定位 -> 最终布局同步」同一帧闭环（零跳帧）；同时为 `Popover`/`Tooltip` 提供直接传入 `measurer` 的 `sync_auto_size(&@layout.TextMeasurer, scale_factor?)` 供单元测试即时验证。
- **理由**：复用了 `OverlayLayer` 既有的 `LayoutEngine` + `root_layout` 挂载通道，避免再造估算公式，且与 `AppSession` 同帧渲染无缝衔接。
- **证据位置**：`src/widgets/split_pane.mbt`、`src/widgets/popover.mbt`、`src/widgets/tooltip.mbt`、`src/widgets/overlay.mbt:386-590`。
- **被否方案**：用字符数启发式估算 `Popover`/`Tooltip` 宽高（违反 REQ-06「先以 `LayoutEngine` 测量求得真实内容宽高」）。
- **错误返工后果**：局部限于 `M-04`。

### D-08：`scripts/ci.sh` 头文件哈希驱动的陈旧 `native-stub` `.o` 缓存失效防护（`2B-10`）
- **结论**：新增共享脚本 `scripts/invalidate-stale-native-stubs.sh`（按排序后的 `src/**/*.h` 与 `platforms/**/*.h` 计算内容哈希并与 `_build/tmp/native_stub_headers.sha256` 比对；若变化则删除 `_build/native` 下陈旧的 `spine_native` C stub `.o`/`.obj` 缓存并刷新哈希记录），并在 `scripts/ci.sh`、`scripts/test-native-hosts.sh`、`scripts/build-macos-app.sh`、`scripts/build-windows-app.sh` 构建原生目标前统一调用；同时补充脚本级正反自测验证修改头文件后缓存自动失效。
- **理由**：消除 MoonBit `native-stub` 不追踪 `#include` 头文件改动导致的 ABI 静默错位盲区，单点维护零漂移。
- **证据位置**：`scripts/ci.sh`、`scripts/test-native-hosts.sh`。
- **被否方案**：每次全量 `rm -rf _build`（大幅拖慢增量构建）。
- **错误返工后果**：局部限于 `M-05`。

## 4. 风险清单

| 编号 | 不确定的量 | 依赖它的决定 | 消除方式与分支 | 状态 |
| --- | --- | --- | --- | --- |
| R-01 | 四只读上游（`@delta`/`@layout`/`@locus`/`@headless`）是否完整提供四棵树原地重排、Keyed 协调批调度、树投影及批末同步冲刷原语 | D-01, D-03, D-06 | 立项期源码实证（`topology.mbt:196`、`scene_graph.mbt:369`、`keyed_reconciler.mbt:273-277,842-944`、`channel.mbt:223-254`、`tree_key_projection.mbt:1762-1806`、`runtime.mbt:982,5663`）与 `d0`/`d1` 实验（`evidence/d1/exp_b03_external_headless_and_batch_dispose.log`） | 已退休（d1 复核） |
| R-02 | `src/app/` 直接导入 `fluxionlab/headless` 并在公开签名使用 `@headless.ReconcileError[K]` 时，未声明 `fluxionlab/headless` 的外部消费者（`scripts/test-external-app.sh`）是否零报错通过编译打包 | D-01 | `d1` 独立工作区最小实验（`evidence/d1/exp_b03_external_headless_and_batch_dispose.log`）实测：库 `.mbti` 直接暴露 `@reconcile.ReconcileError[K]` 时，未在 `moon.mod` 声明 `fluxionlab/headless` 的外部消费者在 `native`/`js`/`wasm-gc` 三后端均零警告通过 `moon check --deny-warn` 与 `moon test`（`M-01` 仍运行 `scripts/test-external-app.sh` 做实仓端到端回归） | 已退休（d1） |
| R-03 | `FocusManager` 批末推迟焦点回退是否破坏既有 `src/focus/focus_test.mbt` 中同步 `unregister_node` / `RovingGroup` / `FocusTrap` 断言 | D-03 | 在 `M-02` 严格按 `in_batch() || deferred_removal_depth > 0` 触发推迟，并在全量 `focus_test.mbt` + 新增批末/动态槽回归上验证（`evidence/cycle-3/accept_clean_clone.log`、`accept_adversarial_probe.log`） | 已退休（c=3） |
| R-04 | `Popover`/`Tooltip` `auto_size` 在 `AppSession::render_frame_wire` 单帧内完成「测量 -> 翻转定位 -> 场景提交」时是否会产生残留旧布局脏区或双帧跳变 | D-07 | 在 `M-04` 通过 `VirtualHost` 首帧渲染断言（1 帧内 `rect` 已翻转且 `is_noop()` 后续帧归零）验证（`evidence/cycle-5/accept_adversarial_probe.log`、`evidence/cycle-6/accept_clean_clone.log`） | 已退休（c=6） |
| R-05 | 新增响应式闭包槽位与多平台代码是否全部满足 `check-rc-cleanup.sh`（`violations=0 unknown=0`）及 GitHub Actions 三平台（`ubuntu-latest`/`macos-latest`/`windows-latest`）零警告门禁 | D-01..D-08 | 在每步运行 `check-rc-cleanup.sh`、`ci.sh`，在 `M-05` 运行 `test-external-app.sh`、`verify-clean-clone.sh` 及 PR #22 三平台 CI（Run `51917513110`）实测，并在 `origin/main`（`83b47a9a`）干净克隆独立复验（`evidence/cycle-7/accept_origin_main_clean_clone.log`、`accept_ci_audit.log`、`accept_adversarial_stub_probe.log`） | 已退休（c=7） |

## 5. 验收契约

### C-01（对应核心目标 1：四棵树有序、$O(|\Delta|)$ 增量的响应式结构原语与树根绑定）
- **A 类（具体行为与三后端测试）**：
  - 适用条件：`ViewCtx::for_each` / `for_each_handle`、`mount_keyed`、`mount_when_some`、`mount_dynamic` 在静态前缀/后缀与多动态区段混排父 `box` 中的挂载、插入、删除、原地更新、同 key 重排、同帧多写稳定分支，以及 `VirtualTree::bind_roots` 保留 `expanded_keys`。
  - 应有结果：Layout/Scene/A11y/Focus（`Tab` 焦点环 DFS）四棵树子节点次序 100% 精确；零外层包装 `LayoutNodeId`；变更挂卸载计数严格 $O(|\Delta|)$；存续 key 的 `OwnerScope`、`MountedTextEditor`（焦点/光标/Undo/IME）与 `NativeSurfaceSlot` 原地保留不重建；关窗/卸载后 `is_strictly_clean()` 为真。
  - 命令与预期：`moon test --target native ./src/virtual ./src/app`、`moon test --target js ./src/virtual ./src/app`、`moon test --target wasm-gc ./src/virtual ./src/app`、`bash scripts/test-external-app.sh` 全部退出 0 且 0 失败。
- **B 类（全仓结构与 RC 清理不变量）**：
  - 人口的权威来源：`src/` 全部 `.mbt` 源码、`scripts/check-docs.sh` 扫描全集、`src/spine_native/spine_native.mbt` 导出全集。
  - 信任基：MoonBit 1.0 编译器、`scripts/check-docs.sh`、`scripts/check-rc-cleanup.sh`、`scripts/audit-native-symbols.mjs`。
  - 未知即失败：是（`unknown == 0`）。
  - 残余容忍：`0`（抄自 Task 价值判断）。
  - 资格化方式：`bash scripts/check-rc-cleanup.sh --self-test`（24 项正反对照：`negative_rejected=19 positive_passed=5`）+ 全仓全量运行。
- **d0 真实切片运行记录**：
  - `check_docs`：通过 `docs=4 links=81 scanned_files=173 root_pub=1 app_leaks=0`，失败 0，未知 0，耗时 0.062s（`evidence/d0/check_docs.log`）。
  - `rc_audit`：通过 `files=41 audited_structs=33 closure_enums=2`，失败 0，未知 0，耗时 0.316s（`evidence/d0/rc_audit.log`，自检 24/24 耗时 0.059s）。
  - `test_iso_{native,js,wasm}`：242/242 通过，失败 0，耗时 5.230s / 6.804s / 3.914s（`evidence/d0/test_iso_*.log`）。
  - `symbol_audit`：`moonbit_init=1 exported=57/57`，失败 0，未知 0，耗时 10.772s（`evidence/d0/symbol_audit.log`）。
  - 单位成本：单包三后端测试均值 ~2.7s/包（6 包合计 15.95s），全仓 B 类门禁合计 ~11.2s。
- **结束依据**：所有 REQ-01/REQ-02 场景在三后端单测全绿、外部消费通过且 B 类门禁零违例。

### C-02（对应核心目标 2：无环焦点/IME 自省、向后兼容快捷键防护、批末确定性焦点回退与无障碍聚焦掩码）
- **A 类（具体行为与三后端测试）**：
  - 适用条件：`ViewCtx`/`AppSession`/`VirtualHost` 焦点/IME 自省；`register_shortcut`（默认 `AllowAll`、`ignore_during_ime=true`）与 `register_command_shortcut`（`AllowPrimaryCommandOnly`）在 macOS/Windows、活跃 IME、可编辑 vs 只读编辑器、Windows `AltGr`（`ctrl && alt`）及 macOS `Cmd+Y`（有/无 Redo 历史）场景；`rt.batch` 与动态槽切换下 `FocusNodeOptions.fallback` -> 动态槽新子树首个可聚焦后代 -> 最近存活可聚焦祖先回退；`BoxBuilder::a11y` 省略/显式 `action_mask` 掩码行为；`src/focus/moon.pkg` 无反向依赖 `@editor`。
  - 应有结果：既有 `focus_test.mbt`、`editor_interaction_test.mbt`、Modal `Escape` 与全部新增回归三后端 0 失败；无悬空焦点、无 IME 误截获、无 `AltGr` 误放行。
  - 命令与预期：`moon test --target native ./src/focus ./src/a11y ./src/app`、`moon test --target js ./src/focus ./src/a11y ./src/app`、`moon test --target wasm-gc ./src/focus ./src/a11y ./src/app` 全部退出 0；`! grep -q "prism/editor" src/focus/moon.pkg` 退出 0。
- **B 类**：同 C-01（`check-docs.sh`、`check-rc-cleanup.sh`、`audit-native-symbols.mjs` 全绿，残余容忍 `0`，未知即失败）。
- **d0 真实切片运行记录**：共享 `evidence/d0/` 实测数据（242/242 通过，B 类 0 违例 0 未知，单位成本 ~2.7s/包）。
- **结束依据**：所有 REQ-03/REQ-04 场景三后端全绿、既有回归 0 退化、`src/focus` 包边界洁净且 B 类门禁零违例。

### C-03（对应核心目标 3：运行时主题热切换、只读文本编辑器、桌面控件人体工学与三平台 CI 合入 `main`）
- **A 类（具体行为、全仓门禁与三平台 CI）**：
  - 适用条件：`ButtonBuilder` 主题绑定、`TextEditorView::set_style` 仅改色保滚动 + `MountedTextEditor::bind_style`、`EditorConfig.read_only` 全交互/冒泡/`has_focused_editor` 契约、`@widgets.{Popover, ContextMenu, Tooltip, SplitPane, ScrollView}` 主题色更新与绑定、`VirtualList` `StickToBottom`（含不等高收敛同帧贴底与上滚解除/回底恢复）、`SplitPane` `Second` 定宽与受控显隐、`@app.{scroll_view, split_pane}` 响应式尺寸、`Popover`/`Tooltip` `auto_size` 同帧 `LayoutEngine` 测量与翻转定位、`scripts/ci.sh` 头文件哈希缓存失效防护、以及合入 `main` 流程。
  - 应有结果：全 11 包 `native` 与 10 同构包 `js`/`wasm-gc` 零警告测试全绿；`bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`bash scripts/check-rc-cleanup.sh`、`bash scripts/test-external-app.sh`、`bash scripts/verify-clean-clone.sh` 全部退出 0；PR 在 GitHub Actions `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台全绿并合入 `main`。
- **B 类**：同 C-01（`check-docs.sh`、`check-rc-cleanup.sh`、`audit-native-symbols.mjs` 全绿，残余容忍 `0`，未知即失败，`.deps/*` 工作树零污染）。
- **d0 真实切片运行记录**：共享 `evidence/d0/` 实测数据（242/242 通过，`symbol_audit` 57/57，`check_docs` 0 错，`rc_audit` 0 违例）。
- **结束依据**：所有 REQ-05/REQ-06/REQ-07 场景通过、本地五门禁全绿、PR 三平台 CI 全绿合入 `main` 并在 `origin/main` 干净克隆复验通过。

## 6. 圈计划

| 里程碑 | 状态 | 前置 | 覆盖要求 | 退休风险 | 可观察结果与初始步划分 | 验收命令 | 进度量与估算圈数 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| M-01（竖切） | 已完成 | 无 | REQ-01, REQ-02 | 无（R-01/R-02 已于立项期退休） | **M-01.S1**：落地三树独立递归 `TreeSlotNode[Id]`（含无 `.a11y()` 中间 `box` 透传与复合控件原地重定位）、`ReconcileBatchScheduler`、`ViewCtx.parent_focus`、`ViewCtx::for_each`/`for_each_handle`、`mount_keyed`、`mount_when_some`、`mount_dynamic` 统一锚点与 `VirtualTree::bind_roots`（含三类展开键合并语义）；覆盖混排次序、$O(|\Delta|)$、存续编辑器/`NativeSurfaceSlot`、同帧多写与外部消费者打包 | `bash scripts/update-mbti.sh`、`moon fmt --check ./src README.mbt.md`、`bash scripts/check-docs.sh`、`bash scripts/check-rc-cleanup.sh`、`moon check --deny-warn` & `moon test`（三后端 `virtual`/`app`）、`bash scripts/test-external-app.sh` | `milestones_completed(up)`；1 圈（单一强内聚架构竖切） |
| M-02 | 已完成 | M-01 | REQ-03, REQ-04 | R-03 | **M-02.S1**：落地焦点/IME 自省、无环 `EditorShortcutFilter` + `ignore_during_ime` + `register_command_shortcut` + Windows `AltGr` + macOS `Cmd+Y` 放行、批末/结构刷新确定性焦点回退（`fallback` -> 新子树后代 -> 祖先）与 `BoxBuilder::a11y` 默认 `FOCUS` 掩码 | `bash scripts/update-mbti.sh`、`moon fmt --check ./src README.mbt.md`、`bash scripts/check-docs.sh`、`bash scripts/check-rc-cleanup.sh`、`! grep -q "prism/editor" src/focus/moon.pkg`、`moon check --deny-warn` & `moon test`（三后端 `focus`/`a11y`/`app`） | `milestones_completed(up)`；1 圈 |
| M-03 | 已完成 | M-02 | REQ-05 | 无 | **M-03.S1**：落地 `ButtonBuilder::bind_text_color`/`bind_colors`、`TextEditorView::set_style` 仅改色保滚动 + `MountedTextEditor::bind_style`、`EditorConfig.read_only` 全契约（交互/冒泡/`has_focused_editor`/A11y）及 `@widgets.{Popover, ContextMenu, Tooltip, SplitPane, ScrollView}` `set_theme_colors`/`bind_theme_colors` | `bash scripts/update-mbti.sh`、`moon fmt --check ./src README.mbt.md`、`bash scripts/check-docs.sh`、`bash scripts/check-rc-cleanup.sh`、`moon check --deny-warn` & `moon test`（三后端 `editor`/`widgets`/`app`） | `milestones_completed(up)`；1 圈 |
| M-04 | 已完成 | M-03 | REQ-06 | R-04 | **M-04.S1**：落地 `VirtualList` `VirtualAnchorPolicy::StickToBottom`（含不等高收敛同帧贴底与上滚解除/回底恢复）、`SplitPane` `SplitSizedPane::Second` + `set_second_visible`/`bind_second_visible`、`@app.{scroll_view, split_pane}` 响应式尺寸及 `Popover`/`Tooltip` `auto_size` 同帧 `LayoutEngine` 测量与翻转定位 | `bash scripts/update-mbti.sh`、`moon fmt --check ./src README.mbt.md`、`bash scripts/check-docs.sh`、`bash scripts/check-rc-cleanup.sh`、`moon check --deny-warn` & `moon test`（三后端 `virtual`/`widgets`/`app`） | `milestones_completed(up)`；1 圈 |
| M-05（合入 main） | 已完成 | M-04 | REQ-07 | R-05 | **M-05.S1**：落地 `scripts/invalidate-stale-native-stubs.sh` 并接入 `scripts/ci.sh` 与原生脚本（含缓存失效自测）；合并最新 `origin/main`；全量通过 `ci.sh`、`check-docs.sh`、`check-rc-cleanup.sh`、`test-external-app.sh`、`verify-clean-clone.sh`；推送分支并创建/转正 PR；等待 `ubuntu-latest`/`macos-latest`/`windows-latest` 三平台 CI 全绿后 `gh pr merge --merge` 合入 `main`；验收者在 `origin/main` 干净克隆复验 | `bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`bash scripts/check-rc-cleanup.sh`、`bash scripts/test-external-app.sh`、`bash scripts/verify-clean-clone.sh`、`gh pr checks --watch` 全绿且已合入 `origin/main` | `milestones_completed(up)`；1 圈 |

量反映不了的完成条件（验收者逐圈核对）：
- 新增公开 API 与既有调用点 100% 向后兼容；
- 框架纯粹性（零下游业务名、零私有绝对路径、`.deps/*` 零污染、`src/spine_native` 57 导出符号保持不变）；
- `M-05` 必须在 `origin/main` 干净克隆与 GitHub Actions 三平台 CI 实际运行记录上复核。

## 7. 估算与硬预算

- **预计总圈数 `C = 6`**（5 个里程碑各 1 圈 + 1 圈返工缓冲）。
- **估算假设**：基于 `d0` 实测单次局部三后端编译测试 ~16s、全仓 B 类门禁 ~11s，以及本项目 `orchestrated-task` 历史经验估算（每步工作者墙钟约 8–15 分钟，每圈验收墙钟约 4–8 分钟，复评频率 < 20%；首次按假设，后续以实测修正）。下次核对点：`M-02` 验收完成后核对实际单圈耗时与返工率。
- **硬预算**：付费验证上限 `$0`（来自 Task 价值判断，当前已用 `$0`）；无外部日历时间硬限额。
