# 设计文档：虚拟容器多趟实测高度收敛、自绘编辑器密文模式与多窗口自定义根注册

```text
status: 已完成
design-round: 0/3
cycle: 4/5
current-milestone: M-04
milestones: 4/4
risks: 7/7
progress: remaining_steps(down): 4, 3, 2, 1, 0
reentries: 0
next-step: 无（全部里程碑 M-01..M-04、风险 R-01..R-07 与契约 C-01..C-03 已完成终验；待主 agent 写入终态总结并同步流程文档至 origin/main）
```

## 1. 背景与基线

- **基线 Git revision**：`30f65a7`（`HEAD` 与 `origin/main` 同步，分支 `prism-virtual-height-convergence-and-secure-editor`，工作树干净）。
- **工具链**：`moon 0.1.20261207 (454d7df 2026-12-07)`、Node.js v26.13.0、`gh` CLI、Apple Clang（macOS 本机）。
- **四个只读上游基线（均 `dirty=0`）**：
  - `.deps/delta`：`7a803b7c2da4c4f4e5f927fd14d47aaf78712b8e`（已核实 `ScopedAction::{new,empty,run,clear}` 与 `ScopedCell::{new,empty,get,set,clear}`）
  - `.deps/layout`：`4639a577273d97fd9635fa73a875f631819d268f`
  - `.deps/locus`：`d160a940a47f9b01c1176d46c8dadd35060de174`
  - `.deps/headless`：`c0b970aba56d39059986fb3fc1bf9ca65e6ab001`
- **基线门禁与切片实测（`evidence/d0/c01-slice.txt`、`c02-slice.txt`、`c03-slice.txt`）**：
  - `./src/virtual`：`38/38` 通过（`202 ms`）；`./src/app`：`89/89` 通过（`5687 ms`，含 `ENDURANCE_200_ISO_PASS blink4k_max_area=35 runtime_clean=true`）。
  - `./src/editor` + `./src/a11y` + `./src/wire`：`76/76` 通过（`1374 ms`）。
  - `./src/spine_native`：`4/4` 通过（`1711 ms`）；`src/spine_native/spine_native.mbt` 当前共 **57** 个 `#export_name` C-ABI 导出符号（`scripts/audit-native-symbols.mjs` 单一权威核验 `exported=57/57`、`moonbit_init=1`）。
  - `scripts/check-docs.sh`：`DOCS_CHECK_PASS docs=4 links=81 scanned_files=168 root_pub=1 app_leaks=0`（`88 ms`）。
  - `scripts/check-rc-cleanup.sh --self-test && scripts/check-rc-cleanup.sh`：`cases=24 (negative_rejected=19 positive_passed=5)`、`files=41 audited_structs=32 closure_enums=2 violations=0 unknown=0`（`377 ms`）。
- **已证实的基线缺口**：
  - `AppSession::render_frame_wire`（`src/app/session.mbt:870-1155`）仅执行单趟 `compute_incremental`，`virtual_containers` 注册与多趟 `sync_measured_heights()` 命中数为 `0`；`VirtualList`/`VirtualTable`/`VirtualTree` 缺少 `scope()`、`max_height_convergence_passes()`、`bind_viewport_size(...)`、`clear_pending_scroll_into_view()`、`page_step_index(...)` 与 `VirtualTree::try_new` `scheduler?` 透传。
  - `src/editor/view.mbt` 全部 8 处布局/陈旧文本访问均直接读取 `state.display_text()`；`src/app/` 全部 3 处编辑器无障碍文本同步点（`src/app/facade.mbt:1120`、`1152`、`src/app/session.mbt:1045`）均直接写入明文；`A11Y_STATE_VALID_MASK` 三处均为 `127`（尚无 `A11Y_STATE_SECURE = 128`）；macOS/Windows 无障碍密文角色命中数均为 `0`；全仓 `EnableSecureEventInput` 命中数为 `0`。
  - `src/spine_native/spine_native.mbt` 尚无 `*_for_kind` 注册函数，且 `window_create`（`L3113`）与 `window_create_with_platform`（`L3375`）在 `app_kind != APP_KIND_CUSTOM` 分支漏传 `appearance=initial_appearance`。

## 2. 目标与完成定义

| Task 目标 / 要求 | 承重关系 | 确立方式 |
|---|---|---|
| `G-01` 异高虚拟容器单帧有界收敛与动态视口/目标滚动闭环 | 核心目标 1 | 契约 `C-01`（`M-01` 竖切 + `M-03` 真实 macOS CoreText 实测 + `M-04` 三平台 CI） |
| `G-02` 自绘编辑器全链路密文掩码模式（零明文与侧信道泄漏） | 核心目标 2 | 契约 `C-02`（`M-02` 全栈实现与静态+动态零泄漏验证 + `M-03` macOS `NSAccessibilitySecureTextFieldSubrole` + `M-04` Windows `UIA_IsPasswordPropertyId` 实测） |
| `G-03` 多窗口自定义 `app_kind` 注册、零新增 C-ABI 符号与合入 `origin/main` | 核心目标 3 | 契约 `C-03`（`M-03` 纯 MoonBit API 与 `57/57` 符号守卫 + `M-04` 干净克隆与三平台 CI 合入） |
| `REQ-01` `src/virtual/` 公开接口、响应式视口、目标感知滚动、表头同步与翻页 | 承重：核心目标 1 | `M-01` 三后端单测 + `VirtualHost` 集成测试 |
| `REQ-02` `AppCore` RC 安全登记与 `AppSession::render_frame_wire` 有界多趟收敛 | 承重：核心目标 1 | `M-01` `check-rc-cleanup.sh` + `VirtualHost` + `ENDURANCE_200_ISO_PASS` + `M-03` macOS CoreText 端到端 |
| `REQ-03` 编辑器 `secure` API、UTF-16 1:1 掩码、8 处布局/拖拽/分词/剪贴板/IME 闭环 | 承重：核心目标 2 | `M-02` 三后端单测 + 8 处人口静态清零 + `VirtualHost` 零明文断言 + `EnableSecureEventInput == 0` |
| `REQ-04` `A11Y_STATE_SECURE = 128`、3 处编辑器无障碍同步与双端原生安全角色 | 承重：核心目标 2 | `M-02` MoonBit/C11 往返（合法 `128` / 越界 `256`）+ `M-03` macOS 实测 + `M-04` `windows-latest` CI 实测 |
| `REQ-05` `src/spine_native/` 多窗口自定义 `app_kind >= 100` 注册与外观透传修复 | 承重：核心目标 3 | `M-03` `spine_native_test.mbt` + macOS 宿主测试 + `57/57` `#export_name` 精确一致 |
| `REQ-06` 静态审计、路径卫生、`.mbti` 同步、外部消费、干净克隆与三平台 CI 合入 `origin/main` | 承重：核心目标 1、2、3 | 每步受影响门禁 + `M-04` 全量本机门禁、三平台 PR CI 3/3 `SUCCESS` 与 `origin/main` 干净克隆终验 |

**完成定义**：全部核心目标契约（`C-01..C-03`）通过，全部风险（`R-01..R-07`）`已退休`，全部里程碑（`M-01..M-04`）`已完成`，代码 PR 经三平台 CI 全绿合入 `origin/main` 且独立验收者在 `origin/main` 干净克隆上复验通过。

## 3. 决定登记

- **`D-01` 虚拟容器作用域、响应式视口绑定与 `VirtualTree` 调度器透传**：
  - **结论**：在 `VirtualList`/`VirtualTable`/`VirtualTree` 公开 `scope() -> @core.OwnerScope`、`max_height_convergence_passes() -> Int32`、`bind_viewport_size(() -> (Double, Double), scheduler? : &@core.Scheduler) -> Unit`；`VirtualList` 与 `VirtualTable` 保存 `priv mut viewport_size_effect : @delta.EffectHandle?`，重绑时先 dispose 旧 effect，在各自 `list_scope`/`table_scope` 的 `on_cleanup` 中 dispose 并置 `None`；`VirtualTable::bind_viewport_size` 调用 `VirtualTable::set_viewport_size(w, h)` 扣除 `header_height` 并同步表头视口；`VirtualTree::bind_viewport_size` 委托 `self.inner_list.bind_viewport_size`；`VirtualTree::try_new` 新增向后兼容可选参数 `scheduler? : &@core.Scheduler` 透传给 `inner_list`，`@app.virtual_tree` 显式传入 `scheduler=ctx.core.scheduler`；`@app.virtual_list`/`virtual_table`/`virtual_tree` 均新增可选参数 `viewport_size? : () -> (Double, Double)`，提供时以 `scheduler=ctx.scheduler()` 自动绑定。
  - **理由**：对齐 `ScrollView::bind_viewport_size` 语义，同时在 `SplitPane` 拖拽/按键调宽时借 `@delta.QueueScheduler` 在同一帧布局 Pass 0 前刷清尺寸变更并收敛。
  - **证据位置**：`src/widgets/scroll_view.mbt:1482-1515`、`src/virtual/virtual_table.mbt:919-945`、`src/virtual/virtual_tree.mbt:329-364`。
  - **被否替代方案**：让 `VirtualTable::bind_viewport_size` 直接委托 `body_list.bind_viewport_size`（会漏扣 `header_height` 并导致表头视口不同步）；不在 `on_cleanup` 释放重绑的 `EffectHandle`（会导致多次重绑时旧 effect 滞留至作用域销毁）。
  - **返工后果**：影响 `M-01` 与 `M-03` 跨模块测试（`SplitPane` 联动失败）。

- **`D-02` 目标感知单帧不截断 `scroll_index_into_view`、表头横向同步与 `page_step_index`**：
  - **结论**：
    1. `VirtualList` 维护 `priv mut pending_scroll_into_view_key : K?` 与 `pub fn[T, K] clear_pending_scroll_into_view(Self[T, K]) -> Unit`（`VirtualTable` / `VirtualTree` 同步转发）。`scroll_index_into_view(idx)` 成功时先完成估算定位（不破坏 `pending_scroll_into_view_key`：通过内部 helper 或在 `set_scroll_y` 之后写入 `self.pending_scroll_into_view_key = self.key_at(idx)`），即使估算位置已在视口内也记录该 key，确保后续实测增高时底部不被裁切；手动滚动（`set_scroll_offset`、`set_scroll_y`、`scroll_by`）、`apply_clear`、`apply_replace_all`、`sync_layout_from_root` 返回前及 `dispose` 均清空为 `None`。
    2. `VirtualList::sync_measured_heights()` 中：若 `updates.is_empty()`，置 `self.pending_scroll_into_view_key = None` 并返回 `0`；若 `changed > 0`，更新 `FenwickHeights` 后，若 `pending_scroll_into_view_key` 为 `Some(k)` 且 `index_of_key(k)` 为 `Some(target_idx)`，按更新后的精确 `top = row_offset(target_idx)` 与 `h = row_height(target_idx)` 夹紧 `scroll_y` 使 `[top, top + h]` 落入 `[scroll_y, scroll_y + viewport_height]`（`top < cur || h > vh` 对齐 `top`，`top + h > cur + vh` 对齐 `top + h - vh`，再夹紧至 `[0.0, max_scroll_y()]`），并保留 key 至本帧收敛结束由统一清理阶段清空；否则走既有 `self.apply_anchor(anchor)`，最后 `self.reconcile()`。
    3. `VirtualTable::sync_measured_heights()` 在 `let changed = self.body_list.sync_measured_heights(); if changed > 0 { self.sync_header_scroll_x() }; changed`。
    4. `VirtualList::page_step_index(self, current_index : Int32, direction : Int32) -> Int32`：空列表返回 `-1`；先夹紧 `cur` 到 `[0, n - 1]`，`direction == 0` 返回 `cur`；步距 `step = max(1.0, viewport_height - default_row_height)`，基于 `row_offset(cur) ± step` 查 `FenwickHeights::find_index_at_offset` 夹紧至 `[0, n - 1]`（单行高于 `step` 时保证 `direction > 0` 至少前进 1 行、`direction < 0` 至少后退 1 行防翻页卡死）。
  - **理由**：彻底消除跳至未测量高行时顶行锚点截断底部的问题，并避免 `scroll_index_into_view` 内部调用 `set_scroll_y` 误清自身 pending key。
  - **证据位置**：`src/virtual/virtual_list.mbt:1182-1515`、`src/virtual/virtual_table.mbt:995-999`。
  - **被否替代方案**：沿用默认顶行锚点（会导致跳转到未测量高行后底部被裁出视口）；在单趟 `sync_measured_heights` 后立即清空 `pending_scroll_into_view_key`（会在多趟收敛第 2 趟回退为顶行锚点）。
  - **返工后果**：`M-01` / `M-03` 跳转底部不裁切用例失败。

- **`D-03` `AppCore` Perceus RC 安全登记（`RegisteredVirtualSync`）与 `AppSession::render_frame_wire` 有界多趟收敛**：
  - **结论**：
    1. 在 `src/app/blueprint.mbt` 定义 `priv struct RegisteredVirtualSync { id : Int32; max_passes : Int32; sync_fn : @delta.ScopedCell[() -> Int32]; clear_target_fn : @delta.ScopedAction }`，在 `AppCore` 持有 `virtual_containers : Array[RegisteredVirtualSync]`。以容器自身 `container.scope()` 作为 `owner` 构造 `ScopedCell::new(rt, sync_cb, owner=scope)` 与 `ScopedAction::new(rt, clear_cb, owner=scope)`；在 `scope.on_cleanup` 中显式 `sync_fn.clear()`、`clear_target_fn.clear()` 并移除数组项；在 `AppSession::destroy_wire` 中遍历显式 `.clear()` 后清空数组；将 `self.core.virtual_containers.length()` 计入 `AppSession::diagnostics().registered_hooks`（保持 `SessionDiagnostics` 字段兼容）。`@app.virtual_list`/`virtual_table`/`virtual_tree` 在 `Ok(c)` 时自动登记。
    2. `AppSession::render_frame_wire` 先跑 Pass 0 `compute_incremental`，若 `pass0_patches > 0` 执行 `apply_layout_patches`，并初始化 6 项累加器（`layout_patches`、`layout_upserts`、`layout_removes`、`layout_visited_nodes`、`layout_cache_hits`、`text_measure_calls`）。仅当 `pass0_patches > 0 && !self.core.virtual_containers.is_empty()` 时进入 `conv_pass in 0 ..< 4` 循环：快照存活条目，仅对 `conv_pass < entry.max_passes` 的容器经 `entry.sync_fn.get()` 调用并累加 `total_changed`；若无满足条件容器或 `total_changed <= 0` 立即 `break`；否则 `self.core.scheduler.flush()` -> `compute_incremental` -> 累加 6 项指标 -> 若本趟 `p > 0` 执行 `apply_layout_patches`。循环后只要 `!self.core.virtual_containers.is_empty()`，统一快照并调用 `ignore(entry.clear_target_fn.run())`。后续 `scroll_views` `sync_content_size_from_layout()`、`editors` `sync_visuals()`、`geometry_changed` 与 `router.sync_hover` 全部基于累计 `total_patches > 0`。
  - **理由**：满足 `check-rc-cleanup.sh` `[OK:container-owned-entry]` 静态追踪（`ScopedCell`/`ScopedAction` 显式 `owner=scope` + `on_cleanup` + `destroy_wire` 双清理），容器早于父作用域手动 `dispose()` 时立刻脱钩无悬垂，且严格守卫空闲帧 0 补丁、`max_height_convergence_passes == 0` 零额外趟与 4K `CaretBlinkTick` 微脏区 `< 1000 px²`。
  - **证据位置**：`src/app/blueprint.mbt:119-160`、`src/app/session.mbt:870-1155,1700-1755,2110-2140`、`scripts/check-rc-cleanup.sh:469-496,2187,3347-3446`、`.deps/delta/src/core/pkg.generated.mbti:170-195`。
  - **被否替代方案**：使用 `&Trait` 盒装虚拟容器（绕过 `check-rc-cleanup.sh` 静态闭包追踪，明令禁止）；把清理绑在 `ctx.owner`（容器单独 `dispose()` 时无法及时反注册）；只在 `pass0_patches > 0` 时清空 `pending_scroll_into_view_key`（已测量行 `pass0_patches == 0` 会遗留陈旧 target key）。
  - **返工后果**：触发 `check-rc-cleanup.sh` 违规或 4K 闪烁微脏区退化。

- **`D-04` 自绘编辑器 `secure` API、UTF-16 1:1 掩码与 `MountedTextEditor` 绑定**：
  - **结论**：
    1. `EditorConfig` 增加 `secure : Bool` 字段，`EditorConfig::new(single_line? : Bool = false, max_undo_history? : Int32 = 256, secure? : Bool = false)`、`EditorConfig::secure(single_line? : Bool = true, max_undo_history? : Int32 = 256)`、`EditorConfig::is_secure(Self) -> Bool`。
    2. `TextEditorState::{is_secure(Self) -> Bool, set_secure(Self, Bool) -> Bool}`（变化时更新 `self.config`、调用 `self.clear_preferred_vertical()` 清空 `preferred_x`/`preferred_column`、不改 `single_line` 并返回 `true`，无变化返回 `false`）。
    3. `TextEditorView::{is_secure(Self) -> Bool, set_secure(Self, Bool) -> Bool, rendered_display_text(Self) -> String}`（零新增上层 `AppCore` 闭包字段）；`rendered_display_text()` 在 `!is_secure()` 时直接返回 `self.state.display_text()`，在 `is_secure()` 时将 `self.state.display_text()` 中除 `0x000A` (`\n`) 与 `0x000D` (`\r`) 外的每个 UTF-16 代码单元 1:1 映射为 `'•'` (`0x2022`)；`set_secure` 变更时立即 `ignore(self.sync_text_to_layout())` 并设置 `self.visuals_dirty = true`（驱动「显隐眼睛按钮」单帧刷新布局、场景与无障碍）。进程内 `committed_text()`/`display_text()`/`on_change`/`on_input` 始终返回真实明文。
    4. `MountedTextEditor::{secure(Self, Bool) -> Unit, bind_secure(Self, () -> Bool) -> Unit}`：在 `RegisteredEditor` 增加 `bind_secure_effect : Ref[@delta.EffectHandle?]`，重绑时先 dispose 旧 effect，在 `scope.on_cleanup` 与 `AppSession::destroy_wire` 中 dispose 并置 `None`（与 `bind_value_effect` 同构）。
  - **理由**：每个非换行 UTF-16 代码单元 1:1 映射为 `U+2022` 严格保证与 macOS CoreText `characterIndexForPoint:` / Windows DirectWrite UTF-16 偏移、`selectedRange` 及 `move_up_with_layout`/`move_down_with_layout` 1:1 几何对齐，且代理对/ZWJ 簇边界由既有 `snap_utf16_*` 作用在真实串上保证绝不切半。
  - **证据位置**：`src/editor/types.mbt:158-174`、`src/editor/view.mbt:300-505`、`src/app/blueprint.mbt:119-130,787-835`、`src/app/facade.mbt:890-945`。
  - **被否替代方案**：按码点或按字素簇映射为单个 `'•'`（会导致 Emoji 代理对/ZWJ 簇 UTF-16 长度与 `LayoutEngine`/`CoreText` 偏移错位）；在 `TextEditorView` 存回调通知 `AppCore`（引入反向闭包与 RC 风险，明令禁止）。
  - **返工后果**：密文点击/选区/拖拽错位或 RC 审计失败。

- **`D-05` 8 处布局/陈旧检查 + 分词侧信道消除 + 剪贴板/IME 防泄漏**：
  - **结论**：
    1. `src/editor/view.mbt` 全部 8 处布局写入与陈旧文本比对统一改用 `rendered_display_text`（1: `TextEditorView::new` 与 `make_rejected_view` 的 `layout_text` 初始串及 `last_synced_text`——注意 `last_notified_display_text` 保持真实 `state.display_text()`；2: `set_style`；3: `sync_text_to_layout`；4: `is_drag_state_stale`；5: `move_up`；6: `move_down`；7: `move_page_up`；8: `move_page_down`）。
    2. 分词侧信道消除：当 `is_secure() == true` 时，在 `TextEditorState` 中 `select_word_at`、`move_word_left`、`move_word_right`、`delete_word_backward`、`delete_word_forward` 以及 `TextEditorView` 中双击、`Shift + 双击`、`apply_drag_hit(DragGranularity::Word)` 统一调用密文词块语义——将每行不含换行符内容 `[line_start, line_end]` 视为单一不可分割词块；多行密文模式下光标位于行首向左时按 `prev_cluster_boundary` 跨过相邻换行符、位于行尾向右时按 `next_cluster_boundary` 跨过相邻换行符，绝不在空格/连字符/标点处停顿。
    3. 剪贴板与 IME 保护：`TextEditorState::copy()` 与 `TextEditorState::cut()` 在 `self.config.secure` 为真时入口直接返回 `None`（不改文本、不入 Undo 栈、不写剪贴板；`paste`/`delete_backward`/`delete_forward` 照常工作）；`AppSession::query_ime_substring` 先用真实 `display_text` 确定簇对齐范围 `actual`，再对 `ed.view.rendered_display_text()` 切 `[actual.start, actual.end)` 返回掩码串；全仓严禁调用 Carbon `EnableSecureEventInput()`。
  - **理由**：闭合全部视觉、字形池、侧信道、剪贴板与系统 IME 回读泄漏面，且避免无头 CI 宿主被 `EnableSecureEventInput` 锁死输入。
  - **证据位置**：`evidence/d0/c02-slice.txt`、`src/editor/state.mbt:605-645,782-825,929-980,1052-1075`、`src/editor/view.mbt:1773-1940`、`src/app/session.mbt:2325-2346`。
  - **被否替代方案**：仅在 `sync_text_to_layout` 掩码而漏改 `TextEditorView::new`/`set_style`/`is_drag_state_stale`（会导致首帧与换肤泄漏明文且拖拽永远判 stale 失效）。
  - **返工后果**：安全泄漏或拖拽/上下行交互损坏。

- **`D-06` 全栈 `A11Y_STATE_SECURE = 128` 与双端原生无障碍安全角色（96 字节 `"PRMA"` 兼容）**：
  - **结论**：
    1. 在 `src/a11y/types.mbt`、`src/wire/types.mbt` 与 `platforms/shared/prism_wire.h` 新增 `A11Y_STATE_SECURE = 128`（`PRISM_A11Y_STATE_SECURE = 128`），将 `A11Y_STATE_VALID_MASK` 从 `127` 扩至 `255`（保持 96 字节 `"PRMA"` 节点记录头部零布局变化）；同步将 `src/wire/wire_test.mbt:1411` 与 `platforms/shared/test_c11_roundtrip.c:3873` 中非法 `state_flags` 越界负例值从 `128` 更新为 `256` 并新增 `128` 合法往返测试。
    2. 在 `A11yNodeOptions` 新增 `secure : Bool`（`A11yNodeOptions::new(..., secure? : Bool = false)`，`register_node` 当 `options.secure` 为真时将 `A11Y_STATE_SECURE` 并入 `state_flags`），在 `A11yNodeSnapshot` 新增 `is_secure(Self) -> Bool`，在 `A11yTree` 新增 `set_secure(Self, A11yNodeId, Bool) -> Bool`。
    3. 将 `@app.text_editor` 初始 `A11yNodeOptions::new`（`src/app/facade.mbt:1117`）、`register_pre_a11y_hook`（`src/app/facade.mbt:1150`）与 `AppSession::render_frame_wire`（`src/app/session.mbt:1040`）全部 3 处同步点统一改为写入 `view.rendered_display_text()` 并同步 `a11y.set_secure(a11y_id, view.is_secure())`（保留 `A11yAction::SetValue(next)` 调用 `view.set_text(next)`）。
    4. macOS（`platforms/macos/prism_macos_a11y.m:247`）：保持 `prism_macos_a11y_subrole_for_tag(int32_t role_tag)` 签名不变，在 `-[PrismA11yElement accessibilitySubrole]` 中当 `node->role == PRISM_A11Y_ROLE_TEXT_FIELD && (node->state_flags & PRISM_A11Y_STATE_SECURE) != 0` 时返回 `NSAccessibilitySecureTextFieldSubrole`。
    5. Windows（`platforms/windows/prism_windows_a11y.cpp:542`）：在 `PrismA11yProvider::GetPropertyValue` 新增 `case UIA_IsPasswordPropertyId:` 返回 `VT_BOOL`（带 `PRISM_A11Y_STATE_SECURE` 返回 `VARIANT_TRUE`，否则 `VARIANT_FALSE`），并在 `platforms/windows/test_windows_host.cpp` 补充实测断言供 `windows-latest` CI 验证。
  - **理由**：复用既有 `state_flags` 预留位 `128`，实现零协议破坏的跨端无障碍密码字段语义。
  - **证据位置**：`src/a11y/types.mbt:35-39,333-425`、`platforms/shared/prism_wire.h:185-186`、`platforms/macos/prism_macos_a11y.m:113,247-253`、`platforms/windows/prism_windows_a11y.cpp:542-625`。
  - **被否替代方案**：新增 `A11yRole::SecureTextField`（破坏既有角色枚举范围 `1..13` 与三端映射表）；修改 `prism_macos_a11y_subrole_for_tag` 签名（破坏既有声明，明令禁止）。
  - **返工后果**：C11/macOS/Windows 协议或无障碍回归失败。

- **`D-07` `src/spine_native/` 多窗口自定义 `app_kind >= 100` 注册与外观透传修复（零新增 `#export_name`）**：
  - **结论**：保持 `register_app_root` / `clear_registered_app_root` / `has_registered_app_root` 不变；新增纯 MoonBit 公开函数 `register_app_root_for_kind(app_kind : Int32, root : (@app.ViewCtx) -> Unit) -> Unit`、`unregister_app_root_for_kind(app_kind : Int32) -> Bool`、`has_registered_app_root_for_kind(app_kind : Int32) -> Bool`，均校验 `app_kind >= @app.APP_KIND_CUSTOM`（拒绝 `< 100` 内置 `0..4` 根），委托 `registry.desktop.{register_root, unregister_root, has_root}`；在 `window_create`（`L3113`）与 `window_create_with_platform`（`L3375`）的 `app_kind != @app.APP_KIND_CUSTOM` 分支同样读取 `registry.initial_window_config` 的 `appearance`（缺省 `WindowAppearance::System`）并传入 `create_window_by_kind(..., appearance=initial_appearance)`。在 `platforms/macos/test_macos_host.m` 的真实宿主端到端测试统一复用既有 `probe_configure_external_app(mode)`（新增 `mode >= 7` 分支），保证零新增 `#export_name` 导出符号（维持既有 **57/57**）。
  - **理由**：使外部多窗口业务可自由注册 `app_kind = 101, 102, ...` 并共享一致的初始外观，同时 100% 遵守零新增 C-ABI 符号红线。
  - **证据位置**：`src/spine_native/spine_native.mbt:1050-1066,3095-3120,3348-3395,4411-4485`、`evidence/d0/c03-slice.txt`。
  - **被否替代方案**：新增 `#export_name` 探针符号（违反零新增 C-ABI 符号硬红线）；允许覆盖内置 `0..4` 根（破坏内置测试根稳定性）。
  - **返工后果**：违反 `G-03` 符号不变要求。

## 4. 风险清单

| 编号 | 不确定的量 / 风险 | 依赖决定 | 状态与消除方式 |
|---|---|---|---|
| `R-01` | `RegisteredVirtualSync`（含 `ScopedCell`/`ScopedAction`）与 `bind_secure_effect`/`viewport_size_effect`（`EffectHandle?`）是否被 `scripts/check-rc-cleanup.sh` 正确分类为 `[OK:container-owned-entry]` 且 `violations=0 unknown=0` | `D-01`, `D-03`, `D-04` | **已退休（立项期 `d0` 核实）**：已核查 `scripts/check-rc-cleanup.sh:469-496,2187,3347-3446` 及 `.deps/delta` `ScopedCell`/`ScopedAction` 接口（`evidence/d0/c01-slice.txt`），确认 `owner=scope` + `on_cleanup` + `destroy_wire` 双清理满足现有静态审计；`M-01`/`M-02` 实跑复核。 |
| `R-02` | 基线 `#export_name` 精确符号数与 macOS/Windows 无障碍接口签名是否与需求描述存在漂移 | `D-06`, `D-07` | **已退休（立项期 `d0` 核实）**：实测 `src/spine_native/spine_native.mbt` 现有 **57** 个 `#export_name` 符号（`evidence/d0/c03-slice.txt`），`prism_macos_a11y_subrole_for_tag(int32_t)` 签名不变、`A11Y_STATE_VALID_MASK` 三端一致扩至 `255`（`evidence/d0/c02-slice.txt`）。 |
| `R-03` | `AppSession::render_frame_wire` 引入有界多趟收敛后，是否在空闲帧产生非零补丁、在 `max_height_convergence_passes == 0` 多跑收敛、或使 4K `CaretBlinkTick` 脏区超过 `1000 px²` | `D-03` | **已退休（`cycle 1` / `M-01` 干净克隆复验）**：提交 `13c7573` 经三后端 `139/139` 测试与 `ENDURANCE_200_ISO_PASS` 实测空闲帧 `layout_patches=0`、`text_measure_calls=0`、`is_noop=true`、`max_height_convergence_passes == 0` 零写回、4K `CaretBlinkTick` `blink4k_max_area=35 (< 1000 px²)` 且 `runtime_clean=true`（`evidence/cycle-1/verifier-clean-clone.txt`）。 |
| `R-04` | `scroll_index_into_view` 跳至未测量高行、`SplitPane` 调宽重排与 `preserve_anchor_at_top = true` 在 `scroll_y == 0.0` 头部前插异高消息能否在同一帧像素级稳定收敛且无重叠 | `D-01`, `D-02`, `D-03` | **已退休（`cycle 1` / `M-01` 干净克隆复验，`M-03` CoreText 真宿主继续复核）**：提交 `13c7573` 在 `VirtualHost` 三后端实测 360pt 窄栏中英文折行、`SplitPane` 调宽/拖拽联动、`preserve_anchor_at_top=true` 头插像素级锚点锁定与 `scroll_index_into_view` 未测量高行/超视口高行/失键回退单帧收敛零重叠全部通过（`evidence/cycle-1/verifier-clean-clone.txt`）。 |
| `R-05` | 密文模式下 8 处 `view.mbt` + 3 处 `app` a11y + 分词 + 剪贴板 + IME 是否存在任一边缘路径（如换肤、双击拖拽、代理对、多行换行、IME 组合态）泄漏明文或坐标错位 | `D-04`, `D-05`, `D-06` | **已退休（`cycle 2` / `M-02` 干净克隆复验）**：提交 `cb07681` 经静态 8+3+0 人口全查、三后端 `297/293/293` 全测、C11 往返 `50/50`（合法 `128`/`255`、越界 `256`）与 macOS `104/104`（含 `m02_macos_a11y_secure_text_field_subrole`）实测全部通过，全链路零明文/侧信道/RC 泄漏（`evidence/cycle-2/verifier-clean-clone.txt`）。 |
| `R-06` | 真实 macOS CoreText 折行收敛、`NSAccessibilitySecureTextFieldSubrole` 与多窗口 `app_kind = 101` 外观透传在真宿主下是否存在平台差异或 `CFGetRetainCount`/资源泄漏 | `D-03`, `D-06`, `D-07` | **已退休（`cycle 3` / `M-03` 干净克隆复验）**：提交 `d99be75` 经真实 macOS 宿主 `107/107` 全测实证 `F-01` CoreText 360pt 窄栏中英文折行 + `SplitPane` 调宽单帧零重叠收敛、`F-02` 真实密文编辑器 + `NSAccessibilitySecureTextFieldSubrole` + 剪贴板阻断 + 单帧切换、`F-03` 多窗口 `100/101/102` + `Dark`/`Light` 外观透传与 `mode 0` 清理全部通过，且 `ct_live=0`、`ct_retain_anomalies=0`、`a11y_live=0`、`menu_live=0`、`image_live=0`、`runtime_clean=1`、`57/57` `#export_name` 零差异（`evidence/cycle-3/verifier-clean-clone.txt`）。 |
| `R-07` | Windows MSVC `UIA_IsPasswordPropertyId` 实测与 GitHub Actions `ubuntu-latest`/`macos-latest`/`windows-latest` 三平台 CI（含 `macos-latest` 算力排队）是否全绿通过 | `D-06`, `D-07` | **已退休（`cycle 4` / `M-04` 远程三平台 CI + `origin/main` 干净克隆终验）**：PR `#20`（run `51639692901`，提交 `2b380ea`）取得 `ubuntu-latest`/`macos-latest`/`windows-latest` `3/3 SUCCESS`（其中 `windows-latest` 实测通过 `m02_windows_a11y_is_password_property`、`WINDOWS_HOST_PASS tests=85`、`C11_ROUNDTRIP_PASS tests=51`、`moonbit_init=1 exported=57/57` 与 `EXTERNAL_APP_INTEGRATION_PASS`），已经 `--merge` 合入 `origin/main`（`915e706`，不含任务目录），并在独立临时干净克隆上复验 `CLEAN_CLONE_VERIFY_PASS` 一次通过（`evidence/cycle-4/verifier-origin-main-clean-clone.txt`）。 |

## 5. 验收契约

### 契约 `C-01`（对应核心目标 `G-01`：`F-01` 虚拟容器单帧收敛、视口联动、目标滚动与 RC/4K 守卫）

- **性质**：A 类（具体行为与负对照）+ B 类（Perceus RC 全体静态审计）。
- **人口的权威来源**：
  - B 类 RC 全体：`src/` 下全部 11 个 MoonBit 包的所有 `.mbt` 源码文件及其中持有闭包或 `@delta.Scoped*` 字段的全部 `struct`/`enum`（由 `scripts/check-rc-cleanup.sh` 全量解析派生）。
  - A 类行为集：`REQ-01` 与 `REQ-02` 规定的全部 7 项核心场景（360pt 窄栏中英文折行收敛、`SplitPane` 调宽联动、`preserve_anchor_at_top` 头插锚点锁定、`scroll_index_into_view` 未测量高行零裁切、`max_height_convergence_passes == 0` 零额外趟、空闲帧 0 补丁与 4K `CaretBlinkTick` `< 1000 px²`、`VirtualTable` 表头横向同步与 `page_step_index`）及销毁后 `is_strictly_clean() == true`。
- **信任基**：MoonBit 1.0 编译器（`--deny-warn`）、`scripts/check-rc-cleanup.sh`（24 项 `--self-test` 自检通过）、Apple Clang + CoreText（`test_macos_host.m`）。
- **未知即失败**：`check-rc-cleanup.sh` 任一 `unknown > 0` 或 `violations > 0` 即判失败；任一测试失败或 `is_strictly_clean() == false` 即判失败。
- **残余容忍**：`0`（与 Task 价值判断一致：`violations = 0`、`unknown = 0`、编译警告 `0`、RC/句柄泄漏 `0`）。
- **资格化方式**：`scripts/check-rc-cleanup.sh --self-test` 每次运行 24 项正反对照夹具（`negative_rejected=19 positive_passed=5`）证明判别力；A 类测试在实现前于基线 `30f65a7` 对应缺口不可编译/不收敛，实现后在 `native`/`js`/`wasm-gc` 与 macOS CoreText 下 100% 通过。
- **真实切片运行（立项 `d0`，清单位置：`evidence/d0/c01-slice.txt`）**：
  - 实际处理成员数：B 类全量 `41` 文件 / `32` 个受审计结构体 + `2` 个闭包枚举；A 类 `./src/virtual` `38` 用例 + `./src/app` `89` 用例（合计 `127` 用例，含 `ENDURANCE_200_ISO_PASS`）。
  - 基线计数：B 类 `passed=32 failed=0 unknown=0`（`377 ms`，单位成本 `~11.8 ms/struct`）；A 类既有单测 `passed=127 failed=0 unknown=0`（`./src/virtual` `202 ms` `~5.3 ms/test`；`./src/app` `5687 ms` `~63.9 ms/test`，`blink4k_max_area=35`）；新增能力缺口计数：`app_virtual_convergence_hits=0`。
- **A 类命令与预期**：
  - `moon check --deny-warn --target native ./src/virtual ./src/app && moon check --deny-warn --target js ./src/virtual ./src/app && moon check --deny-warn --target wasm-gc ./src/virtual ./src/app` -> `exit 0` 零警告。
  - `moon test --target native ./src/virtual ./src/app && moon test --target js ./src/virtual ./src/app && moon test --target wasm-gc ./src/virtual ./src/app` -> 全部通过，`ENDURANCE_200_ISO_PASS` 报告 `blink4k_max_area < 1000` 且 `runtime_clean=true`。
  - `bash scripts/check-rc-cleanup.sh --self-test && bash scripts/check-rc-cleanup.sh` -> `violations=0 unknown=0`（含 `RegisteredVirtualSync` 标为 `[OK:container-owned-entry]`）。
  - `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh`（`M-03`/`M-04`）-> `MACOS_HOST_PASS` 含真实 CoreText 360pt 窄栏多行中英文折行收敛与 `SplitPane` 调宽单帧收敛、`runtime_clean=1`。
- **探索边界**：覆盖 `VirtualList`/`VirtualTable`/`VirtualTree` 三类容器、空列表/单行超视口高度/重绑 `bind_viewport_size`/提前 `dispose()`/`max_height_convergence_passes = 0` 与 `>= 4` 上界截断；无未决阻塞项且全命令通过即结束。

### 契约 `C-02`（对应核心目标 `G-02`：`F-02` 编辑器全链路密文掩码与双端无障碍安全角色）

- **性质**：A 类（具体行为与负对照）+ B 类（布局/无障碍明文写入口全体与 `EnableSecureEventInput` 禁止全查）。
- **人口的权威来源**：
  - B 类人口 1：`src/editor/view.mbt` 中全部向 `LayoutEngine` 写入文本或与 `last_synced_text` 比对的站点（全文件精确 8 处逻辑点：`TextEditorView::new`/`make_rejected_view`、`set_style`、`sync_text_to_layout`、`is_drag_state_stale`、`move_up`、`move_down`、`move_page_up`、`move_page_down`）。
  - B 类人口 2：`src/app/` 中全部编辑器向 `A11yTree` 写入文本值的站点（全目录精确 3 处：`src/app/facade.mbt:1120`、`1152`、`src/app/session.mbt:1045`）。
  - B 类人口 3：全仓 `src/`、`platforms/`、`scripts/` 对 `EnableSecureEventInput` 的调用扫描（必须为 `0`）。
  - B 类人口 4：`A11Y_STATE_SECURE` 与 `A11Y_STATE_VALID_MASK` 三端权威定义（`src/a11y/types.mbt`、`src/wire/types.mbt`、`platforms/shared/prism_wire.h`）。
  - A 类行为集：`REQ-03` 与 `REQ-04` 规定的全部行为与负对照（UTF-16 1:1 掩码含 `\n`/`\r`/Emoji 代理对/ZWJ、运行时 `set_secure`/`bind_secure` 单帧刷新、明文接口保留、布局/拖拽/上下行对齐、分词防侧信道含双击/`Shift+双击`/双击拖拽与多行跨 `\n`、剪贴板 `copy`/`cut -> None` 与 `paste`/`Backspace`/`Delete`、IME `query_ime_substring` 掩码、`A11Y_STATE_SECURE = 128` 往返与越界 `256` 拒收、macOS `NSAccessibilitySecureTextFieldSubrole`、Windows `UIA_IsPasswordPropertyId`）。
- **信任基**：MoonBit 1.0 编译器（`--deny-warn`）、Apple Clang / MSVC、C11 往返套件、macOS `NSAccessibility` 实测、GitHub Actions `windows-latest` `UIAutomation` COM 实测。
- **未知即失败**：任一布局/无障碍/IME/剪贴板站点回读到明文子串、任一 `EnableSecureEventInput` 命中、或任一三端测试失败即判失败。
- **残余容忍**：`0`（明文泄漏 `0`、侧信道分词停顿 `0`、编译警告 `0`、`EnableSecureEventInput` `0`）。
- **资格化方式**：基线 `d0` 静态扫描已确认 8 处 `view.mbt`、3 处 `app` a11y、3 处 `VALID_MASK=127` 均被精确检出（正反对照）；实现后 8+3 处清零明文直写、`VALID_MASK=255` 且新旧负例（`256` 拒收、`128` 通过）全部通过。
- **真实切片运行（立项 `d0`，清单位置：`evidence/d0/c02-slice.txt`）**：
  - 实际处理成员数：B 类 `8 + 3 + 3 = 14` 个精确站点及全仓 `EnableSecureEventInput` 扫描；A 类 `./src/editor` + `./src/a11y` + `./src/wire` 共 `76` 个单测。
  - 基线计数：A 类既有单测 `passed=76 failed=0 unknown=0`（`1374 ms`，单位成本 `~18.1 ms/test`）；B 类基线现状：`8/8` `view.mbt` 站点未掩码、`3/3` `app` a11y 站点未掩码、`3/3` `VALID_MASK=127`、`EnableSecureEventInput=0`、macOS/Windows 密文角色 `0/2`。
- **A 类命令与预期**：
  - `moon check --deny-warn` + `moon test`（`native`/`js`/`wasm-gc`）覆盖 `./src/editor ./src/a11y ./src/wire ./src/app` -> 全部通过零警告。
  - `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` -> `C11_ROUNDTRIP_PASS`（含 `state_flags=128` 通过、`256` 返回 `PRISM_ERR_INVALID_FLAGS`）、`MACOS_HOST_PASS`（含 `NSAccessibilitySecureTextFieldSubrole` 实测）、`WINDOWS_STATIC_OK`。
  - 远程 `windows-latest` CI（`M-04`）-> `test_windows_host.exe` 实测 `UIA_IsPasswordPropertyId`（带 `PRISM_A11Y_STATE_SECURE` 返回 `VARIANT_TRUE`，非密文返回 `VARIANT_FALSE`）全绿。
- **探索边界**：覆盖空串、纯 ASCII、含空格/连字符/标点的 API Key（如 `sk-live 1234-abcd`）、多行密文（`\n`/`\r\n`）、Emoji 代理对与 ZWJ 簇、IME 组合态下 `query_ime_substring`、`A11yAction::SetValue` 填值后读回掩码值、密文动态切换（`false -> true -> false`）。

### 契约 `C-03`（对应核心目标 `G-03`：`F-03` 多窗口自定义 `app_kind`、零新增 C-ABI 符号、路径卫生与三平台 CI 合入）

- **性质**：A 类（具体行为与三平台 CI 集成）+ B 类（`#export_name` 符号全体、文档/路径卫生全体、`.mbti` 同步与四上游只读全体）。
- **人口的权威来源**：
  - B 类人口 1：`src/spine_native/spine_native.mbt` 全部 `#export_name` 导出符号及发布归档符号表（基线 `30f65a7` 精确 **57** 项，由 `scripts/audit-native-symbols.mjs` 权威核验）。
  - B 类人口 2：全仓开发者文档、`src/`、`scripts/`、`platforms/`、`.github/`、`docs/prism-virtual-height-convergence-and-secure-editor/` 全部文本文件（`scripts/check-docs.sh` + 任务目录私有路径扫描）与 11 个包全部 `pkg.generated.mbti` + 4 个只读上游 `.deps/{delta,layout,locus,headless}`。
  - A 类行为集：`register_app_root_for_kind` / `unregister_app_root_for_kind` / `has_registered_app_root_for_kind`（`>= 100` 正常、`< 100` 拒绝不覆盖 `0..4`）、`window_create` / `window_create_with_platform` 外观透传、`test-external-app.sh`、`verify-clean-clone.sh` 与三平台 GitHub Actions CI。
- **信任基**：`scripts/audit-native-symbols.mjs`、`scripts/check-docs.sh`、`scripts/ci.sh`、`scripts/test-external-app.sh`、`scripts/verify-clean-clone.sh`、GitHub Actions `ubuntu-latest` / `macos-latest` / `windows-latest`。
- **未知即失败**：任一 `#export_name` 增删、`moonbit_init != 1`、任一私有绝对路径、任一 `.mbti` 漂移、任一上游工作树非空、或任一平台 CI 非 `SUCCESS` 即判失败。
- **残余容忍**：`0`。
- **资格化方式**：`scripts/audit-native-symbols.mjs` 与 `scripts/check-docs.sh` 为仓库长期运行门禁，且基线 `d0` 已完整实测 57 项符号与 168 个扫描文件。
- **真实切片运行（立项 `d0`，清单位置：`evidence/d0/c03-slice.txt`）**：
  - 实际处理成员数：B 类 `57` 个 `#export_name` 符号、`168` 个文档/源码扫描文件、`4` 个只读上游；A 类 `./src/spine_native` `4` 个单测。
  - 基线计数：`export_name_count=57`、`DOCS_CHECK_PASS scanned_files=168`（`88 ms`，单位成本 `~0.52 ms/file`）、`./src/spine_native` `passed=4 failed=0`（`1711 ms`）、4 上游 `dirty=0/0/0/0`、`for_kind_hits=0`。
- **A 类命令与预期**：
  - `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` -> `exit 0`（含 `moonbit_init=1`、`exported=57/57`、`EXTERNAL_APP_INTEGRATION_PASS`）。
  - `PRISM_C11=required PRISM_MACOS=required bash scripts/verify-clean-clone.sh` -> `CLEAN_CLONE_VERIFY_PASS`（`origin/main` 独立干净克隆复验）。
  - `gh pr checks prism-virtual-height-convergence-and-secure-editor --watch` -> `ubuntu-latest`、`macos-latest`、`windows-latest` 3/3 `SUCCESS` 并经 `gh pr merge --merge` 合入 `origin/main`。
- **探索边界**：覆盖 `app_kind = -1, 0, 4, 99` 负例拒收、`app_kind = 100, 101` 多窗口并发挂载、`initial_window_config` `Dark`/`Light`/`System` 外观透传至 `window_create` 与 `window_create_with_platform`、以及既有 `register_app_root` 100% 兼容。

## 6. 圈计划

| 里程碑 | 目标与可观察结果 | 覆盖要求 | 前置 | 退休风险 | 进度量 | 估算圈数与依据 | 初始步划分 |
|---|---|---|---|---|---|---|---|
| **`M-01`**（首竖切） | 完成 `F-01` 全部 `src/virtual/` 与 `src/app/` 能力：有界多趟收敛、`bind_viewport_size`、`scroll_index_into_view` 目标感知不截断、表头横向同步、`page_step_index`、`RegisteredVirtualSync` Perceus RC 零违规与 4K 微脏区守卫 | `REQ-01`, `REQ-02` | 无 | `R-03`, `R-04` | `remaining_steps(down)`: `4 -> 3` | `1` 圈（参照前序任务常规编码步 `14 min`、验收 `4 min`） | **`M-01.1`**：实现 `src/virtual/` + `src/app/` 全部 `F-01` 能力与三后端单测/`VirtualHost` 端到端测试、更新 `.mbti`，通过三后端 `check/test`、`check-docs.sh`、`check-rc-cleanup.sh` 与 `ENDURANCE_200_ISO_PASS`。 |
| **`M-02`** | 完成 `F-02` 全栈密文掩码模式：`EditorConfig`/`TextEditorState`/`TextEditorView`/`MountedTextEditor`、8 处布局/陈旧/拖拽修复、分词侧信道消除、剪贴板/IME 保护、`A11Y_STATE_SECURE = 128`、3 处 `app` a11y 同步、macOS `NSAccessibilitySecureTextFieldSubrole` 与 Windows `UIA_IsPasswordPropertyId`（含 `test_windows_host.cpp` 用例与 C11 往返） | `REQ-03`, `REQ-04` | `M-01` | `R-05` | `remaining_steps(down)`: `3 -> 2` | `1` 圈（常规编码步 `16–22 min`、验收 `5 min`） | **`M-02.1`**：实现 `src/editor/` + `src/a11y/` + `src/wire/` + `src/app/` + `platforms/{shared,macos,windows}/` 全部 `F-02` 能力与测试、更新 `.mbti`，通过静态 8+3+0 扫描与 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh`。 |
| **`M-03`** | 完成 `F-03` 多窗口自定义 `app_kind >= 100` 注册与外观透传修复，并在 `platforms/macos/test_macos_host.m`（复用既有 `probe_configure_external_app` 零新增 `#export_name`）完成 `F-01`/`F-02`/`F-03` 真实 macOS CoreText + `NSAccessibilitySecureTextFieldSubrole` + 多窗口外观端到端实测 | `REQ-02`（macOS 实测）, `REQ-04`（macOS 实测）, `REQ-05` | `M-02` | `R-06` | `remaining_steps(down)`: `2 -> 1` | `1` 圈（常规编码步 `14–18 min`、验收 `5 min`） | **`M-03.1`**：实现 `src/spine_native/spine_native.mbt` `F-03` + 探针模式与 `spine_native_test.mbt` + `platforms/macos/test_macos_host.m` 真宿主端到端测试、更新 `.mbti`，核验 `57/57` `#export_name` 精确一致与完整 `ci.sh` + `test-external-app.sh`。 |
| **`M-04`**（合入闭环） | 合并最新 `origin/main`（禁 rebase），本机全量通过 `ci.sh`/`check-docs.sh`/`check-rc-cleanup.sh`/`test-external-app.sh`/`verify-clean-clone.sh`，推分支创建 PR 并等 GitHub Actions 三平台 CI 3/3 `SUCCESS` 后 `--merge` 合入 `origin/main`，由独立验收者在 `origin/main` 干净克隆终验 | `REQ-06`（全量终验） | `M-03` | `R-07` | `remaining_steps(down)`: `1 -> 0` | `1` 圈（本机 `8 min` + 远程三平台 CI 等待 `15–45 min`、终验 `6 min`） | **`M-04.1`**：同步 `origin/main`、全量本机门禁与干净克隆验真、建 PR 等三平台 3/3 `SUCCESS` 并 `--merge` 合入 `origin/main`（不含任务目录）；独立验收者在 `origin/main` 干净克隆复验后由主 agent 提交并同步终态流程文档。 |

**量反映不了的完成条件（验收者每圈必核）**：
- 每步均有检查点提交、零机器私有绝对路径、`.mbti` 通过 `scripts/update-mbti.sh` 同步零漂移、四只读上游零污染。
- `M-01`：`check-rc-cleanup.sh` 审计 `RegisteredVirtualSync` 为 `[OK:container-owned-entry]` 且 `violations=0 unknown=0`；`ENDURANCE_200_ISO_PASS` `blink4k_max_area < 1000` 且 `runtime_clean=true`。
- `M-02`：`src/editor/view.mbt` 8 处布局/陈旧点与 `src/app/` 3 处编辑器无障碍点 100% 切换至 `rendered_display_text()`；全仓 `EnableSecureEventInput` 为 `0`；`TextEditorView` 零新增指向 `AppCore` 的闭包字段；96 字节 `"PRMA"` 记录二进制兼容。
- `M-03`：`src/spine_native/spine_native.mbt` `#export_name` 符号与基线 `30f65a7` 精确集合相等（`57/57`，`moonbit_init=1`）。
- `M-04`：PR 在 `ubuntu-latest`/`macos-latest`/`windows-latest` 全部 `SUCCESS` 且 `origin/main` 干净克隆 `verify-clean-clone.sh` 一次通过。

## 7. 估算与硬预算

- **圈数估算 `C = 5`**：4 个里程碑共 4 个执行步（每步 1 圈），加 1 圈局部返工冗余缓冲。
- **单位成本依据**：取自本仓上一已完成任务 `docs/prism-editor-reactivity-focus-defaults-and-clipboard/retro.md` 的实测值——常规编码步工作者中位活动墙钟 **`14 min/步`**、验收者中位活动墙钟 **`4 min/圈`**、运行期复评与圈数之比 **`0/3 (0.00)`**、合入步含远程 GitHub Actions 等待约 **`20–55 min`**（本机约 `8 min`），加本任务 `d0` 实测单测/门禁速度（`virtual` `202 ms`、`editor+a11y+wire` `1374 ms`、`app` `5687 ms`、`rc-cleanup` `377 ms`、`check-docs` `88 ms`）。下次核对点：第 2 圈验收结束时核对 `M-01`/`M-02` 实际投入。
- **硬预算（与估算分开，不随估算上调）**：
  - 付费验证上限：**`0 美元`**（来源：Task「价值判断」；已用量：**`0 美元`**）。
  - 其余时间/圈数无额外用户硬上限。
