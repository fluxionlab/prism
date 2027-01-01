```text
status: 已完成
design-round: 0/3
cycle: 5/6
current-milestone: M-04
milestones: 4/4
risks: 4/4
progress: m04-steps-remaining(down): 2, 1, 0 || 1, 0 || 1, 0 || 1, 0
reentries: 0
next-step: 无（全部里程碑已完成、全部风险已退休；交主 agent 补充终态总结、落盘终态记录、合入推送 main 并按队列条款接力）
```

# 设计文档：Perceus 数组槽位释放、RC 静态门禁 v2 与控件焦点契约封版

## 1. 背景与基线

- **任务开始基线（2027-01-01，证据：`docs/prism-perceus-array-retention-and-rc-gate-v2/evidence/d0/baseline-gates.log` 与 `app-slice.log`）**：
  - Git revision：`4f683dca87fcaee5ce437eaa101bc04aaf5bdf50`（分支 `prism-perceus-array-retention-and-rc-gate-v2`，干净工作树，仅新增本任务目录）。
  - 工具链：`moon 0.1.20261207 (454d7df 2026-12-07)`、`moonc v1.0.0-rc2+ca74ebe6d (2026-12-04)`、`moonrun 0.1.20261207`、`node v26.13.0`。
  - 只读上游 `.deps/*` 当前本地 `HEAD` 与 `.github/workflows/ci.yml` 锁定对比：
    - `delta`：本地 `.deps/delta` 为 `dec716c9eaa484440bccf9867e02e0cef50c898e`（已含 `QueueScheduler`/`VirtualClock`/`Selection` `Array` 槽位释放修复）；`.github/workflows/ci.yml:32` 仍锁定旧提交 `7a803b7c2da4c4f4e5f927fd14d47aaf78712b8e`。
    - `layout`：本地与 `ci.yml:39` 一致，`4639a577273d97fd9635fa73a875f631819d268f`。
    - `locus`：本地与 `ci.yml:46` 一致，`d160a940a47f9b01c1176d46c8dadd35060de174`。
    - `headless`：本地 `.deps/headless` 为 `8efb817aed10ddbfd89774b3b1314c1ad2e34e26`（已含 `reconcile` 槽位释放与 `delta` 锁定升级）；`.github/workflows/ci.yml:53` 仍锁定旧提交 `c0b970aba56d39059986fb3fc1bf9ca65e6ab001`。
  - 基线门禁与真实切片实测：
    - `bash scripts/check-docs.sh`：`DOCS_CHECK_PASS docs=5 links=86 canonical_urls=7 scanned_files=201 root_pub=1 app_leaks=0`（墙钟 `0.066s`）。
    - `bash scripts/check-rc-cleanup.sh --self-test`：`RC_CLEANUP_SELF_TEST_PASS cases=24 negative_rejected=19 positive_passed=5 temp_cleaned=1`（墙钟 `0.058s`）。
    - `bash scripts/check-rc-cleanup.sh`：`RC_CLEANUP_PASS files=42 audited_structs=35 closure_enums=2 violations=0 unknown=0`（墙钟 `0.385s`）。可观察基线盲区：`AppCore` 审计字段当前漏列 `overlay_layers`、`scroll_views`、`tooltips`（`G3`），`HookEntry`/`ProbeHookEntry`/`WorkspaceHookEntry` 仍持裸不可变闭包（`G2`），且所有 `Array` 字段仅凭 `.clear()` 放行（`G1`）。
    - 目标包 `native` 切片：`moon test --target native ./src/focus ./src/editor ./src/a11y ./src/virtual` `126/126` 通过（`3.751s`）；`moon test --target native ./src/app` `156/156` 通过（`9.915s`，含 200 轮同构长稳回归）。
  - C11 桥接测试路径核实：仓库中不存在 `platforms/c11/test_bridge.c`；由 `scripts/test-native-hosts.sh:185,591` 在 macOS/Linux/Windows 三平台统一编译运行的 C11 桥接测试文件为 `platforms/shared/test_c11_roundtrip.c`，该文件已内置跨平台 `c11_sample_process_rss_bytes()`（macOS `mach_task_basic_info`、Linux `/proc/self/status` `VmRSS:`、Windows `K32GetProcessMemoryInfo`）。

## 2. 目标与完成定义

| Task 目标 / 编号要求 | 承重核心目标 | 确立方式 | 覆盖里程碑 |
|---|---|---|---|
| 核心目标 1：彻底切断 `Array` 后备缓冲强引用滞留并锁定上游基线 | 核心目标 1 | 契约 C-01（`ci.yml` 与 `.deps/*` SHA 对齐 + 三后端单测含 ≥120 轮多窗口耐久 + C11 与 macOS 160 轮真进程 RSS 稳态门限） | M-01, M-03, M-04 |
| 核心目标 2：将 `G1..G3` 静态 RC 审计规则固化进 `scripts/check-rc-cleanup.sh` v2 | 核心目标 2 | 契约 C-02（`--self-test` 含 `G1..G3` 正反例全过 + 全仓 42+ 文件 `RC_CLEANUP_PASS violations=0 unknown=0`） | M-01, M-02, M-04 |
| 核心目标 3：补齐向后兼容控件裁剪与焦点/无障碍几何契约并通过三平台 CI 合入 `main` | 核心目标 3 | 契约 C-03（新增 API 单测 + `.mbti` 校验 + 五道本地门禁 + PR 三平台 CI 全绿合入 `main`） | M-02, M-04 |
| 编号要求 1：`.github/workflows/ci.yml` 升级 `delta`/`headless` SHA | 核心目标 1 | `ci.yml` diff + `bash scripts/ensure-deps.sh` + `.deps/*` HEAD 核对 | M-01, M-04 |
| 编号要求 2：`[P0-PRISM-01..03]` 与 `[P1-PRISM-04..06]` 全子系统 `Array` 槽位清零 | 核心目标 1 | 源码定点实现 + 三后端单测 + `check-rc-cleanup.sh` v2 + 120/160 轮多窗口耐久 | M-01, M-03 |
| 编号要求 3：`ButtonBuilder::{label_style, clip}`、`A11yTree::scene_node`、`ViewCtx::child_ctx` 绑定与 `find_by_scene_node` 优先级 | 核心目标 3 | 三后端单测全覆盖 + `scripts/update-mbti.sh` + `check-rc-cleanup.sh` v2 + `check-docs.sh` | M-02 |
| 编号要求 4：`check-rc-cleanup.sh` v2（`G1..G3`）+ 多窗口 `@app.text_editor` 同构与真进程 RSS 稳态测试 | 核心目标 1, 2 | `check-rc-cleanup.sh --self-test` 与全仓执行 + `src/app/` 120 轮测试 + `test_c11_roundtrip.c` & `test_macos_host.m` 160 轮 RSS 稳态断言 | M-01, M-03, M-04 |
| 编号要求 5：框架纯粹性、向后兼容、59 导出符号不变与五道门禁 + 三平台 CI 合入 `main` | 核心目标 3 | `check-docs.sh` + `audit-native-symbols.mjs` + `test-external-app.sh` + `verify-clean-clone.sh` + PR 三平台 CI + `origin/main` 干净克隆验收 | M-04 |

**完成定义**：契约 `C-01`、`C-02`、`C-03` 全部通过；风险 `R-01..R-04` 全部退休；里程碑 `M-01..M-04` 全部 `已完成`；最终代码合入 `origin/main` 且经验收者在 `origin/main` 干净克隆上核验通过。

## 3. 决定登记

- **`D-01` 统一尾部空槽擦除策略与原地覆写特例隔离**：
  - **结论**：
    1. 在 `src/app/` 定义通用辅助函数 `fn[T] scrub_removed_array_tail(arr : Array[T]) -> Unit`：若 `arr.is_empty() || (arr.capacity() > 16 && arr.length() * 4 <= arr.capacity())` 则调 `arr.shrink_to_fit()`，否则调 `arr.release_unused(placeholder=arr[0])`；应用于 `AppCore` 全部运行期动态 `.remove(...)` / `prune_captured_pointers`、`dynamic_slots.mbt` 的 `TreeSlotNode::Group(children)` `.remove(...)` 及 `src/virtual/virtual_tree.mbt` `array_remove_first`。
    2. 对存在原地覆写（`arr[0] = ...`）或惰性滑窗前缀的数组，**严禁**使用 `placeholder=arr[0]`：`src/editor/undo.mbt` 定义零捕获模块级静态空哑元 `empty_undo_entry`（`before_text: ""`, `after_text: ""`, 零选区, `Atomic`），`undo_head` 推进时立即写 `self.undo[old_head] = empty_undo_entry`，`pop()` 后空或稀疏（`capacity > 16 && len * 4 <= capacity`）则重置/`shrink_to_fit()`、非空则 `release_unused(placeholder=empty_undo_entry)`；`src/focus/list_binding.mbt` 4 处 `.clear()` 紧跟 `.shrink_to_fit()`，`RemoveAt` 空或稀疏时 `shrink_to_fit()`（不拿可能被 `SetAt(0)` 覆写的旧 `arr[0]` 作占位）。
    3. 全仓所有 `Array` 销毁或清空点（`AppSession::destroy_wire`、`FocusManager::dispose` 及 `pending_removal_blur_callbacks` 5 处、`UndoStack::clear` / `redo.clear()`、`TextEditorView` 销毁、`VirtualTable` `on_cleanup`、`A11yTree::dispose`、`MenuBar::dispose`、`SlotPool::clear`、`BoxBuilder` `child_a11y_groups.clear()`）均在 `.clear()` 后紧跟 `.shrink_to_fit()`（或在可重绑定字段上直接置空 `= []`）。
  - **理由**：与上游 `delta`（`.deps/delta/src/core/scheduler.mbt:98-122`、`.deps/delta/src/time/virtual_clock.mbt:141-143`）实践一致，既避免每次 `remove` 频繁重新分配内存，又保证 `[new_len .. capacity)` 不滞留任何强引用，并防止 `placeholder=arr[0]` 被后续原地覆写后留下旧对象引用。
  - **证据位置**：`.deps/delta/src/core/scheduler.mbt`、`src/editor/undo.mbt:20-150`、`src/focus/list_binding.mbt:270-310`。
  - **被否替代方案**：每次 `.remove` 无条件 `shrink_to_fit()`（长寿高频定时器和列表操作会产生 O(N) 重复拷贝抖动）；或在 `UndoStack` 中复用 `arr[0]` 作 `placeholder`（`undo_head > 0` 或原地合并覆写会导致保留已淘汰文本）。
  - **返工后果**：若某点位漏擦或 `placeholder` 引用了可变对象，真进程 RSS 稳态测试或 `check-rc-cleanup.sh` v2 将检出，局部修改受影响函数即可，不推翻架构。

- **`D-02` `HookEntry` / `ProbeHookEntry` / `WorkspaceHookEntry` 作用域化封装**：
  - **结论**：将 `src/app/blueprint.mbt:2-18` 升级为 `HookEntry { id : Int32, cb : @delta.ScopedAction }`、`ProbeHookEntry { id : Int32, cb : @delta.ScopedCallback[Int32, Unit] }`、`WorkspaceHookEntry { id : Int32, cb : @delta.ScopedCallback[(Int32, Int32, Int32), Unit] }`（或 `ScopedCell[(Int32, Int32, Int32) -> Unit]`，与 `CloseInterceptorEntry` 一致，调用点按 `.run(...)` / `.get()` 适配）。5 个注册函数（`register_pre_a11y_hook`、`register_workspace_hook`、`register_clear_hook`、`register_visual_hook`、`register_probe_hook`）以及新增的 `register_post_layout_hook` 均守卫 `if !scope.is_alive() || self.disposed { return }`、构造 `Scoped*` 时绑定 `owner=scope`，并在 `scope.on_cleanup` 中先调 `cb.clear()` 再从数组 `.remove(i)` 并调 `scrub_removed_array_tail(...)`；`AppSession::destroy_wire` 中先遍历各数组逐项 `entry.cb.clear()`，再 `.clear()` + `.shrink_to_fit()`。
  - **理由**：彻底闭合 `[P0-PRISM-01]`，同时满足 `G1` 与 `G2`，即使数组移除前作用域提前失效也能由 `@delta.Scoped*` 自动断环。
  - **证据位置**：`src/app/blueprint.mbt:2-30, 1314-1460`、`src/app/session.mbt:1968-1985`。
  - **被否替代方案**：仅加 `shrink_to_fit()` 而保留裸不可变闭包字段（违反 `G2`，且局部卸载未立即触发 `destroy_wire` 时若条目仍在容器内将依赖手动移除才能解环）。
  - **返工后果**：局部局限于 `src/app/` 内部私有结构体，零公开 API 变更。

- **`D-03` `ButtonBuilder::{label_style, clip}` 双路径裁剪协同设计**：
  - **结论**：
    1. `ButtonBuilder::label_style(self : ButtonBuilder, s : @layout.BoxStyle) -> Unit` 直接转发 `self.label_builder.style(s)`。
    2. `ButtonBuilder` 新增 `priv clip_enabled_ref : Ref[Bool]`（初值 `Ref(false)`）与 `priv post_layout_clip_registered : Ref[Bool]`（初值 `Ref(false)`），共享纯辅助函数 `desired_button_clip(scene : @locus.SceneGraph, scene_node : @locus.SceneNodeId, clip_enabled : Bool, radii : @locus.CornerRadii) -> @locus.ClipShape`：仅当 `clip_enabled` 为真且 `scene.rect(scene_node)` 宽高均 `> 0.0` 时，按 `!radii.is_zero()` 返回 `ClipShape::rounded_rect(0.0, 0.0, w, h, radii)` 或 `ClipShape::rect(0.0, 0.0, w, h)`，否则返回 `ClipShape::none()`。
    3. 路径 ①：`ButtonBuilder::install_visual_binding` 在 `scene.bind_visual` 回调中传 `clip=desired_button_clip(scene, scene_node, clip_enabled.val, radii.val)`（确保 `hover`/`pressed`/`disabled`/`radii`/颜色变化永不冲掉当前裁剪框）。
    4. 路径 ②：`AppCore` 新增 `post_layout_hooks : Array[HookEntry]`（遵守 `D-02` 的 `@delta.ScopedAction` + 卸载擦除 + `destroy_wire` 清理 + `registered_hooks` 诊断计入）；`ButtonBuilder::clip(enabled)` 设置 `clip_enabled_ref.val = enabled`，在首次启用 `clip(true)` 时通过 `core.register_post_layout_hook(scope, ...)` 注册布局后视觉同步回调，并且立即在当前 `scene_node` 已有视觉时同步一次 `clip`（支持运行期切换 `clip(true)`/`clip(false)`）。`AppSession::render_frame_wire` 在 `compute_layout_with_convergence` 产生布局补丁后（以及 `sync_hover` 触发二次布局收敛产生补丁后）、`scene.flush_frame` 之前遍历 `post_layout_hooks` 快照执行同步，仅当 `desired != current_visual.clip` 时调用 `scene.set_visual` 避免空闲帧误标脏。
  - **理由**：`@seam.apply_layout_patches` 只更新几何 `rect` 不重跑 `bind_visual`，而悬停/按压只重跑 `bind_visual` 不触发布局补丁；双路径共享同一 `desired_button_clip` 保证 Frame 0、窗口缩放、无布局变动悬停/按压与 `clip(false)` 关闭四种路径完全一致。
  - **证据位置**：`src/app/blueprint.mbt:3414-3515`、`src/app/session.mbt:1115-1185`。
  - **被否替代方案**：仅依赖 `bind_visual`（Frame 0 布局前 `rect` 为 0×0，缩放后不更新）；或仅在布局后覆写 `scene.set_visual`（空闲帧悬停重跑 `bind_visual` 会把 `clip` 覆写回 `None`）。
  - **返工后果**：仅局限于 `ButtonBuilder` 与 `AppCore`/`AppSession` 私有钩子，不影响默认 `clip=false` 的任何既有控件。

- **`D-04` `A11yTree::scene_node` 与 `ViewCtx::child_ctx` / `FocusManager::find_by_scene_node` 优先级**：
  - **结论**：
    1. `src/a11y/tree.mbt` 新增 `pub fn A11yTree::scene_node(self : A11yTree, id : A11yNodeId) -> @locus.SceneNodeId?`：仅当 `!self.disposed` 且 `self.nodes.get(id)` 存活且 `entry.scene_node` 有效（`sn.is_valid()`）时返回 `Some(sn)`，否则返回 `None`。
    2. `src/app/facade.mbt:741-745` `ViewCtx::child_ctx` 在创建 `next_focus_parent` 后，若 `scene_parent.is_valid()` 则调用 `ignore(core.focus.set_scene_node(next_focus_parent, Some(scene_parent)))`。
    3. `src/focus/manager.mbt:1092-1106` `FocusManager::find_by_scene_node` 遍历所有存活节点：记录首个匹配且 `entry.focusable == true` 的 `focusable_match`，以及首个匹配的被动节点 `fallback_match`，优先返回 `focusable_match`，仅当为 `None` 时返回 `fallback_match`。
  - **理由**：闭合 `[P2-INFO-A01]` 的同时杜绝 `child_ctx` 创建的低槽位非聚焦分组节点遮蔽同 `SceneNodeId` 上由 `BoxBuilder::focusable(true)` 等注册的可聚焦宿主节点。
  - **证据位置**：`src/app/facade.mbt:735-755`、`src/focus/manager.mbt:1092-1106`、`src/a11y/tree.mbt:162-185`。
  - **被否替代方案**：不做 `focusable` 优先过滤（会破坏绑定在同一 `scene_node` 上的 `BoxBuilder::focusable(true)` 查找结果）。
  - **返工后果**：局部局限于两个单函数修改，回归测试立即验证。

- **`D-05` `scripts/check-rc-cleanup.sh` v2（`G1..G3`）静态审计实现**：
  - **结论**：零硬编码结构体白名单，按三项通用语法规则升级：
    1. **`G1`**：在 `isFieldClearedInCode` 中将 `Array` / `Deque`（含 `Ref[Array[...]]` / `Ref[Deque[...]]`）从 `Map` / `SlotPool` 分支拆出——仅当同一清理执行单元（`on_cleanup` 展开单元集或 `dispose`/`destroy_wire` 展开单元集，注意按同字段目标匹配）同时存在 `${target}.clear()` 与 `${target}.shrink_to_fit()`，或可重绑定字段被重赋空容器（`= []` / `Array::new()` / `Deque::new()` / `= None`）时判为已清理；仅有裸 `.clear()` 判 `[VIOLATION]`。注：允许同一清理链路的展开单元集合中（如调用辅助函数）共同满足 `.clear()` + `.shrink_to_fit()` 或在单单元代码体内同时出现。
    2. **`G2`**：在第二遍 `deferredEntries` 审计中，若某非 `pub` `container-owned-entry` 结构体被任一 `Array` 或 `Deque` 宿主集合字段持有（通过 `getCollectionKind(o.ownerField.rawType).kind` 为 `"Array"` 或 `"Deque"` 判断），检查该结构体自身的直接闭包字段（`structDirectFields.get(s.name)`）：凡存在 `!field.isMut` 且既非 `@delta.Scoped*`（`kind !== "delta-scoped"`）又非 `Ref[...]` 的裸箭头闭包或闭包枚举字段，直接报 `[VIOLATION]`；仅由 `Map` / `SlotPool` 持有的条目（如 `DropTargetEntry`、`FocusListenerEntry`、`KeyListenerEntry`、`ShortcutEntry`、`ListBindingEntry`、`RegisteredNativeSlot`）不触发此违例。
    3. **`G3`**：在 `4c` `while (containerChanged)` 不动点循环中，增加对非 `pub` 被动包装结构体（无 `OwnerScope` 字段、无自有 `dispose`/`destroy_wire`/`clear_roots`、不调用 `Runtime::new`）的扫描：若其任一非可选、非集合字段的类型引用了本包 `closureHoldingStructs`（非自身）或跨包 `publicClosureStructs`，则将该结构体加入 `closureHoldingStructs` 并置 `containerChanged = true`（从而宿主容器的 `Array[RegisteredOverlayLayer]` 等字段自动被匹配并写入 `entryOwners` 与 `containerEntryFields`）；不动点收敛后，构造 `auditStructNames` 时仅把 `entryOwners.has(s.name)` 为真的被动包装结构体加入 `auditStructNames`（随后自然落入 `deferredEntries` 验证其宿主集合是否清空并收缩），确保无集合宿主的顶层单例包装或栈上值结构体（如 `SpineRegistry`、`ViewCtx`、`TimerHandle`、`BoxBuilder`、`WindowSlot`）绝不误入 `deferredEntries` 或引发 `unknown > 0`。
    4. 同步更新并扩充 `--self-test`（更新 `neg3_cross_file_partial_dispose` 补齐 `m.hooks.shrink_to_fit()`，并为 `G1`/`G2`/`G3` 各增正反例，含顶层非集合 `SingletonWrapper` 正例）。
  - **理由**：精准堵住专审检出的 3 处盲区且严格遵守零白名单、零误报原则。
  - **证据位置**：`scripts/check-rc-cleanup.sh:1040-1155, 1430-1495, 1900-2170`。
  - **被否替代方案**：手工把 `RegisteredOverlayLayer`/`RegisteredScrollView`/`RegisteredTooltip` 写入白名单或全量无门控把所有持闭包字段的结构体推入 `auditStructNames`（前者违反零白名单，后者会把 `ViewCtx`/`SpineRegistry` 等误判为 `unknown`）。
  - **返工后果**：脚本级静态检查，由 `--self-test`（正反例资格化）与全仓运行即时验证。

- **`D-06` 真进程多窗口 `@app.text_editor` 160 轮 RSS 稳态回归落点与零符号变更**：
  - **结论**：
    1. 核实仓库真实 C11 桥接测试文件为 `platforms/shared/test_c11_roundtrip.c`（替代任务背景中笔误的 `platforms/c11/test_bridge.c`），该文件已被 `scripts/test-native-hosts.sh` 在 macOS/Linux/Windows 三平台编入 CI；macOS 真实宿主测试文件为 `platforms/macos/test_macos_host.m`。
    2. 复用现有 `#export_name("prism_probe_configure_external_app")` 的 `mode == 6`（`editor_reactivity_clipboard_probe_root`，已挂载 `@app.text_editor`、`bind_value`、`on_change`/`on_input`/`on_submit`/`on_key`、`a11y_name`、`pre_a11y_hook` 与 `menu_bar`）或新增一个 `mode == 14`（仍走同一已导出的 `prism_probe_configure_external_app`，**零新增 `#export_name` 导出符号**，确保 `scripts/audit-native-symbols.mjs` 的 `59/59` 导出符号契约 100% 不变），在 `test_c11_roundtrip.c` 与 `test_macos_host.m` 中执行预热 20 轮 + 4 段×40 轮（共 160 轮）的窗口创建、文本输入/撤销/渲染帧、关闭销毁循环，每段末采集 `c11_sample_process_rss_bytes()` / `mach_task_basic_info.resident_size`，断言 4 段总增长 `< 8 MiB` 且不存在连续 4 段每段 `> 1.5 MiB` 单调爬坡，且窗口数归零、`prism_window_active_count() == 0`、`prism_runtime_is_clean() == 1`。
  - **理由**：在不破坏 C-ABI 59 符号锁定的前提下，在真实 OS 进程堆上直接覆盖跨窗口 `@app.text_editor` + `pre_a11y_hook` + `UndoStack` 建毁稳态。
  - **证据位置**：`scripts/test-native-hosts.sh:185,591`、`platforms/shared/test_c11_roundtrip.c:50-95`、`src/spine_native/spine_native.mbt:1770-1840, 4982-5115`。
  - **被否替代方案**：新建 `platforms/c11/test_bridge.c` 脱离现有门禁或新增 C-ABI 导出符号（前者不会被 `test-native-hosts.sh` 编译运行，后者会打破 59 符号审计基线）。
  - **返工后果**：仅涉及测试代码与探针模式，不触碰生产 ABI。

## 4. 风险清单

| 编号 | 不确定的量 | 依赖它的决定 | 状态 | 消除方式与分支 |
|---|---|---|---|---|
| `R-01` | 在 `scripts/check-rc-cleanup.sh` v2 启用 `G1..G3` 后，全仓 42 个源码文件中是否存在 Q-01 未显式列举的 `Array`/`Deque` 裸 `.clear()` 或被动包装条目触发额外 `[VIOLATION]` / `unknown`？ | `D-01`, `D-05` | **已退休**（`cycle 2` / `M-01`） | 已在 `M-01.2`（提交 `4e7c202`）独立干净克隆全仓运行 `scripts/check-rc-cleanup.sh` v2：`--self-test` `30/30` 通过，全仓 `files=42 audited_structs=38 closure_enums=2 violations=0 unknown=0`（覆盖 `RegisteredOverlayLayer`、`RegisteredScrollView`、`RegisteredTooltip` 与 `AppCore` 对应 3 字段，未发现额外违例或 `unknown`；证据 `evidence/cycle-2/verifier-clean-clone.log`、`verifier-discriminative.log`）。 |
| `R-02` | MoonBit `1.0`（`moonc v1.0.0-rc2+ca74ebe6d`）及上游 `delta`（`dec716c9...`）/`headless`（`8efb817a...`）是否已提供 `Array::shrink_to_fit` / `Array::release_unused` 且与本地 `.deps/*` 兼容编译通过？ | `D-01`, `D-02` | **已退休**（立项期 `d=0`） | 已在立项期核对 `.deps/delta`（`dec716c9...`）与 `.deps/headless`（`8efb817a...`）源码实际调用 `shrink_to_fit` / `release_unused`，并跑通 `moon test --target native ./src/focus ./src/editor ./src/a11y ./src/virtual ./src/app`（`282/282` 通过，证据 `evidence/d0/baseline-gates.log`、`app-slice.log`）。 |
| `R-03` | 在真实 C11 与 macOS 宿主进程中，预热 20 轮 + 4×40 轮（160 轮）含 `@app.text_editor` 窗口建毁后是否存在除 `Array` 槽位外的残余驻留增长导致突破 `< 8 MiB` 或连续 4 段均 `> 1.5 MiB`？ | `D-01`, `D-02`, `D-06` | **已退休**（`cycle 4` / `M-03`） | 已在 `M-03.1`（提交 `b7474b3`）独立干净克隆全量实测通过：C11 桥接 `20` 预热 + `4×40` 轮（`160` 轮）`rss_mib=[base:30.28,s1:30.28,s2:30.28,s3:30.28,s4:30.28]`、`total_delta_mib=0.00`、`monotonic_ramp_4=0`；macOS 真实宿主 `rss_mib=[base:254.23,s1:254.38,s2:254.39,s3:254.28,s4:254.55]`、`seg_delta_mib=[0.14,0.02,-0.11,0.27]`、`total_delta_mib=0.31`、`monotonic_ramp_4=0`，终态窗口与全部宿主资源池 100% 归零（证据 `evidence/cycle-4/verifier-clean-clone.log`）。 |
| `R-04` | 新增跨平台 `test_c11_roundtrip.c` RSS 稳态测试与全部改动在 `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台 CI（含 MSVC `-std:c11 -W4 -WX`）是否全部零警告通过？ | `D-06` | **已退休**（`cycle 5` / `M-04`） | 已在 PR `#29`（run `53162152076`）实测三平台全绿通过：`ubuntu-latest`（job `164631001690`，C11 160 轮 `total_delta_mib=0.00`）、`windows-latest`（job `164631003186`，MSVC `-std:c11 -W4 -WX` C11 160 轮 `total_delta_mib=0.00` + `WINDOWS_HOST_PASS tests=91`）、`macos-latest`（job `164631000575`，C11 160 轮 `0.00 MiB` + macOS 160 轮 `0.08 MiB` + `MACOS_HOST_PASS tests=126`），零警告零失败并合入 `origin/main`（`c838133734d0ba9b05d5d03760db394139a1c1a6`；证据 `evidence/cycle-5/verifier-ci-runs.log`、`verifier-origin-main-clean-clone.log`）。 |

## 5. 验收契约

### 契约 `C-01`（对应核心目标 1：上游基线对齐、`Array` 槽位清零与真进程多窗口驻留稳态）

- **性质**：A 类（具体行为、跨后端同构测试与真进程驻留稳态）。
- **人口的权威来源**：`.github/workflows/ci.yml` 上游 `ref` 行、`src/{app,focus,editor,virtual,a11y,shell}/` 全部 `Array` 槽位修复点位、11 个 MoonBit 包测试集、`platforms/shared/test_c11_roundtrip.c` 与 `platforms/macos/test_macos_host.m`。
- **信任基**：MoonBit `1.0` 工具链、C11/ObjC/MSVC 编译器、OS 进程 RSS 接口（macOS `mach_task_basic_info`、Linux `/proc/self/status`、Windows `K32GetProcessMemoryInfo`）与本仓 `scripts/ci.sh` / `scripts/verify-clean-clone.sh`。
- **未知即失败**：任何测试跳过、未执行的必需平台门禁或 RSS 采样返回 0 均判失败。
- **残余容忍**：`0`（与 Task「价值判断」一致）。
- **资格化方式**：
  1. 三后端同构单元测试证明 `UndoStack`、`ListBindingState`、`FocusManager`、`VirtualTable`/`VirtualList`/`VirtualTree`、`AppCore` 卸载与 120 轮多窗口 `@app.text_editor` 建毁后全部子系统与调度器严格归零；
  2. 真进程 C11 与 macOS 宿主 20 轮预热 + 4×40 轮（160 轮）含 `@app.text_editor` 多窗口建毁断言：`total_delta_rss < 8 MiB`、不存在连续 4 段每段 `> 1.5 MiB` 单调爬坡、终态窗口数与资源池 100% 归零；
  3. `.github/workflows/ci.yml` 中 `delta` 与 `headless` `ref` 精确匹配目标 SHA 且 `bash scripts/ensure-deps.sh` 对齐。
- **命令与预期结果**：
  - `bash scripts/ensure-deps.sh` + `git -C .deps/delta rev-parse HEAD` == `dec716c9eaa484440bccf9867e02e0cef50c898e` + `git -C .deps/headless rev-parse HEAD` == `8efb817aed10ddbfd89774b3b1314c1ad2e34e26`；
  - `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` 退出 0、零警告、全部新增同构/C11/macOS 耐久测试通过。
- **真实切片实测（立项期 `d=0`，证据：`evidence/d0/baseline-gates.log`、`app-slice.log`）**：
  - 实测范围：5 个核心包（`focus`、`editor`、`a11y`、`virtual`、`app`）共 `282` 个 `native` 测试全部通过（`pass=282, fail=0, unknown=0`）；
  - 测得单位成本：`focus/editor/a11y/virtual` 4 包 `126` 测耗时 `3.751s`（约 `0.94s/包`），`app` 包 `156` 测（含 200 轮同构耐久）耗时 `9.915s`；
  - 未验证部分（列为风险）：`R-03`（真进程 160 轮 `@app.text_editor` RSS 曲线）、`R-04`（三平台 CI）。

### 契约 `C-02`（对应核心目标 2：静态 RC 门禁 `scripts/check-rc-cleanup.sh` v2）

- **性质**：B 类（全仓确定性结构不变量，输出非零分母计数）。
- **人口的权威来源**：仓库 `src/` 下全部非测试 `.mbt` 文件按包目录结构性枚举（基线 `files=42`），不含手写白名单。
- **信任基**：Node.js 运行时与 `scripts/check-rc-cleanup.sh` 解析器（经 `--self-test` 正反例资格化证明判别力）。
- **未知即失败**：`unknown > 0` 或 `violations > 0` 即非零退出失败。
- **残余容忍**：`0`（`violations=0 unknown=0`，与 Task「价值判断」一致）。
- **资格化方式**：
  - `bash scripts/check-rc-cleanup.sh --self-test` 必须包含既有 24 项夹具（`neg3_cross_file_partial_dispose` 补齐 `m.hooks.shrink_to_fit()`）以及新增 `G1`、`G2`、`G3` 独立正反例（含裸 `Array::clear()` 必拒、`.clear() + .shrink_to_fit()` 必过、`Array[RawHookEntry]` 裸不可变闭包必拒、`@delta.ScopedAction` 必过、`Array[PassiveWrapper]` 漏 `shrink_to_fit()` 必拒、顶层非集合 `SingletonWrapper` 不误报 `unknown`），全量通过且 `temp_cleaned=1`；
  - 在真实仓库 `src/` 上运行 `bash scripts/check-rc-cleanup.sh` 输出 `RC_CLEANUP_PASS`、`violations=0 unknown=0` 且 `audited_structs >= 38`（纳入 `RegisteredOverlayLayer`、`RegisteredScrollView`、`RegisteredTooltip`）。
- **真实切片实测（立项期 `d=0`，证据：`evidence/d0/baseline-gates.log`）**：
  - 实测范围：现有 `--self-test` `24/24` 通过（`negative_rejected=19, positive_passed=5`，`0.058s`）；全仓实测 `files=42 audited_structs=35 closure_enums=2 violations=0 unknown=0`（`0.385s`）；
  - 测得单位成本：单次 `--self-test` + 全仓审计合计 `< 0.5s`（处理 `42` 文件中位 `< 10ms/文件`）；
  - 未验证部分（列为风险）：`R-01`（升级 `G1..G3` 后全仓是否检出隐藏违例）。

### 契约 `C-03`（对应核心目标 3：控件裁剪/焦点/无障碍几何契约与三平台 CI 合入 `main`）

- **性质**：A 类（新 API 行为与向后兼容测试 + 三平台 CI）+ B 类（`scripts/check-docs.sh` 全文件文档/私密路径/门面门禁 + `scripts/audit-native-symbols.mjs` 59 符号审计）。
- **人口的权威来源**：`ButtonBuilder`、`A11yTree`、`ViewCtx::child_ctx`、`FocusManager::find_by_scene_node` 全部改动接口与 `.mbti` 文件、`scripts/check-docs.sh` 扫描的 `5` 份公开文档与全仓源码/脚本/平台/CI 文件（基线 `201` 文件）、`src/spine_native` 全部导出符号（`59` 个）及三平台 GitHub Actions 工作流。
- **信任基**：MoonBit 三后端编译器与测试器、`scripts/check-docs.sh`、`scripts/audit-native-symbols.mjs`、`scripts/test-external-app.sh`、`scripts/verify-clean-clone.sh` 及 GitHub Actions（`ubuntu-latest`、`macos-latest`、`windows-latest`）。
- **未知即失败**：任何坏链、私密路径、`.mbti` 漂移、符号缺失/冗余、框架纯粹性违规或任一平台检查失败均判失败。
- **残余容忍**：`0`（与 Task「价值判断」一致）。
- **资格化方式与命令**：
  - 三后端同构单测覆盖：`ButtonBuilder::label_style` 窄宽单行防溢出、`ButtonBuilder::clip` Frame 0 首帧生效 + 视口缩放更新 + 无布局变动空闲帧悬停/按压不丢 `ClipShape` + `clip(false)` 清除、`A11yTree::scene_node` 存活/无效/销毁反查、`ViewCtx::child_ctx` 自动绑定 `scene_parent` 与 `FocusManager::find_by_scene_node` 可聚焦节点优先；
  - 五道本地门禁：`PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`bash scripts/check-rc-cleanup.sh --self-test && bash scripts/check-rc-cleanup.sh`、`bash scripts/test-external-app.sh`、`bash scripts/verify-clean-clone.sh`；
  - PR 三平台 CI 全绿（`ubuntu-latest`、`macos-latest`、`windows-latest`）并 `gh pr merge --merge` 合入 `main`，验收者在 `origin/main` 干净克隆上复核。
- **真实切片实测（立项期 `d=0`，证据：`evidence/d0/baseline-gates.log`）**：
  - `bash scripts/check-docs.sh`：`DOCS_CHECK_PASS docs=5 links=86 canonical_urls=7 scanned_files=201 root_pub=1 app_leaks=0`（`0.066s`，处理 `201` 文件中位 `< 1ms/文件`）；
  - 未验证部分（列为风险）：`R-04`（PR 三平台 CI）。

## 6. 圈计划

| 里程碑 | 状态 | 覆盖要求 | 前置 | 退休风险 | 进度量 | 预计圈数及依据 |
|---|---|---|---|---|---|---|
| `M-01` | 已完成 | 编号要求 1、2、4（静态门禁 v2 部分） | 无 | `R-01` | `m01-steps-remaining(down)`: `2 -> 0` | 2 圈（2 个代码步，每步 1 圈；实测单次测试道 < 15s） |
| `M-02` | 已完成 | 编号要求 3 | `M-01` | 无 | `m02-steps-remaining(down)`: `1 -> 0` | 1 圈（1 个内聚步，覆盖 3 组紧密相关 API 与单测） |
| `M-03` | 已完成 | 编号要求 4（同构 + C11/macOS 160 轮 RSS 耐久） | `M-02` | `R-03` | `m03-steps-remaining(down)`: `1 -> 0` | 1 圈（1 个测试耐久步 + 本地全量 `ci.sh` 与 `verify-clean-clone.sh`） |
| `M-04` | 已完成 | 编号要求 5（合并 `origin/main`、五道门禁、PR 三平台 CI 全绿合入 `main`） | `M-03` | `R-04` | `m04-steps-remaining(down)`: `1 -> 0` | 1 圈（同步 `origin/main` + PR 三平台 CI + 合入 `main` + `origin/main` 干净克隆验收） |

### 里程碑详情与初始步划分

- **`M-01`（竖切片：上游 SHA 锁定 + 全子系统 Perceus `Array` 槽位清零 + `check-rc-cleanup.sh` v2 `G1..G3`）**：
  - **可观察结果**：`.github/workflows/ci.yml` 与本地 `.deps/{delta,headless}` 完全对齐；`AppCore` 与 `focus`/`editor`/`virtual`/`a11y`/`shell` 全部 `Array` 槽位滞留闭合；`scripts/check-rc-cleanup.sh` v2 启用 `G1..G3`，`--self-test` 全过且全仓 `RC_CLEANUP_PASS violations=0 unknown=0`。
  - **验收命令**：`bash scripts/ensure-deps.sh`、`bash scripts/check-rc-cleanup.sh --self-test`、`bash scripts/check-rc-cleanup.sh`、`bash scripts/check-docs.sh`、`moon test --target native --deny-warn ./src/...`（及 `js`/`wasm-gc` 10 个同构包）。
  - **初始步划分**：
    - `M-01.1`：升级 `.github/workflows/ci.yml` 的 `delta`/`headless` `ref`；完成 `[P0-PRISM-01..03]` 与 `[P1-PRISM-04..06]` 全部子系统 `Array` 槽位清零（含 `HookEntry` 系列 `@delta.Scoped*` 化、`scrub_removed_array_tail`、`empty_undo_entry`、各子系统 `.shrink_to_fit()`）及单元回归测试；通过三后端 `moon test`、`bash scripts/update-mbti.sh` 零意外漂移与既有 `check-rc-cleanup.sh` / `check-docs.sh`。
    - `M-01.2`：升级 `scripts/check-rc-cleanup.sh` v2（`G1..G3` + 扩充 `--self-test` 正反例）并在全仓 42+ 文件端到端运行至 `violations=0 unknown=0`（同步闭合 `G1..G3` 检出的任何遗漏点位），退休 `R-01`，标 `M-01` 为 `待审`。
- **`M-02`（`ButtonBuilder::{label_style, clip}`、`A11yTree::scene_node` 与 `ViewCtx::child_ctx` 焦点场景绑定）**：
  - **可观察结果**：新增公开 API 完整落地、`.mbti` 经 `scripts/update-mbti.sh` 同步、全边界单测三后端通过、向后兼容且 `check-rc-cleanup.sh` v2 与 `check-docs.sh` 零违规。
  - **验收命令**：`bash scripts/check-docs.sh`、`bash scripts/check-rc-cleanup.sh --self-test`、`bash scripts/check-rc-cleanup.sh`、`moon test --target native/js/wasm-gc --deny-warn` 全包通过。
  - **初始步划分**：
    - `M-02.1`：按 `D-03` 与 `D-04` 实现 `ButtonBuilder::{label_style, clip}`（含 `post_layout_hooks` 与 `desired_button_clip` 双路径）、`A11yTree::scene_node`、`ViewCtx::child_ctx` 自动绑定 `scene_parent` 及 `FocusManager::find_by_scene_node` 可聚焦优先；运行 `bash scripts/update-mbti.sh`；补齐全部边界单测并通过三后端门禁与 `check-rc-cleanup.sh` v2 / `check-docs.sh`，标 `M-02` 为 `待审`。
- **`M-03`（同构 120 轮 + 真进程 C11 / macOS 160 轮 `@app.text_editor` 驻留内存稳态回归）**：
  - **可观察结果**：同构 120 轮多窗口全组件建毁严格归零；C11 桥接（`platforms/shared/test_c11_roundtrip.c`）与 macOS 真实宿主（`platforms/macos/test_macos_host.m`）预热 20 轮 + 4×40 轮（160 轮）含 `@app.text_editor` 窗口建毁总驻留增长 `< 8 MiB` 且无连续 4 段均 `> 1.5 MiB` 单调爬坡；本地全量五道门禁全绿。
  - **验收命令**：`PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`bash scripts/check-rc-cleanup.sh --self-test && bash scripts/check-rc-cleanup.sh`、`bash scripts/test-external-app.sh`、`bash scripts/verify-clean-clone.sh`。
  - **初始步划分**：
    - `M-03.1`：按 `D-06` 新增 `src/app/` 120 轮同构多窗口耐久测试、`platforms/shared/test_c11_roundtrip.c` 与 `platforms/macos/test_macos_host.m` 160 轮（20 预热 + 4×40）真进程 RSS 稳态测试（保持 `59/59` `#export_name` 导出符号不变）；运行本地五道门禁全绿，退休 `R-03`，标 `M-03` 为 `待审`。
- **`M-04`（合入 `main`：同步 `origin/main`、五道本地门禁与 GitHub PR 三平台 CI 全绿）**：
  - **可观察结果**：分支合并最新 `origin/main`，五道本地门禁全绿，PR 在 `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台 CI 全绿并通过 `gh pr merge --merge` 合入 `main`，验收者在 `origin/main` 干净克隆上复验通过。
  - **验收命令**：五道本地门禁命令 + `gh pr checks prism-perceus-array-retention-and-rc-gate-v2 --watch` + `gh pr merge prism-perceus-array-retention-and-rc-gate-v2 --merge` + `origin/main` 干净克隆复验。
  - **初始步划分**：
    - `M-04.1`：执行 `git fetch origin && git merge --no-edit origin/main`，复跑五道本地门禁确认全绿，推送分支并创建/转正 PR，轮询检查注册并 `--watch` 确认三平台全绿后 `gh pr merge --merge`（不传 `--delete-branch`），退休 `R-04`，标 `M-04` 为 `待审`（由验收者在 `origin/main` 干净克隆上终验）。

## 7. 估算与硬预算

- **预计总圈数 `C = 6`**（基线假设：5 个计划步共需 5 圈正常交付 + 1 圈预留给潜在局部返工或跨平台 CI 调整；单步测试切片实测 `< 15s`，全量本地五道门禁估算 `3–6 min/次`，GitHub PR 三平台 CI 估算 `8–15 min`；尚未有本任务历史单步实测值，首次核对点为 `M-01.1` 验收结束）。
- **硬预算**：
  - 付费外部验证上限：`0` 美元（来源：Task「价值判断」；当前已用量：`0` 美元）。
  - 无额外用户给定圈数或时间硬上限；本地与 GitHub Actions CI 资源等待遵循「资源等待不结束轮次」。
