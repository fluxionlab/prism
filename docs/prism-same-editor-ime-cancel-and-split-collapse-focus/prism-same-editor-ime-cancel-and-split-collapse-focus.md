```text
status: 已完成
design-round: 0/3
cycle: 3/3
current-milestone: M-03
milestones: 3/3
risks: 2/2
progress: pending_requirements(down): 5, 2, 1, 0
reentries: 0
next-step: 无（任务已完成）
```

# 设计文档：同聚焦编辑器非 IME 断组字双端同步取消、分栏折叠可见性与焦点收拢及按钮可选点击落焦

## 1. 背景与基线

- **任务目标摘要**：完成 `prism-v9` 合入后终审深度复查检出的 4 项封版微型外科热修（`[Prism-P1-01]`、`[Prism-2B-03]`、`[Prism-2B-02]`、`[Prism-P2-01..02]`），保持 11 包无环架构、公开 API 与 C-ABI 100% 向后兼容、零下游业务词汇泄漏与零机器私有路径泄漏，经全套本地五道门禁与 GitHub Actions 三平台 CI 全绿后合入 `main`。
- **任务起始基线（证据：`evidence/d0/baseline-env.txt`）**：
  - Git revision：`9a2109e5f98101eeb478cb0965a58d4e979fc3e4`（分支 `prism-same-editor-ime-cancel-and-split-collapse-focus`，从 `origin/main` 切出，工作树起始干净）。
  - 工具链：`moon 0.1.20261207 (454d7df 2026-12-07)`、`node v26.13.0`。
  - 四只读上游（严格只读）：`delta=7a803b7c`、`layout=4639a577`、`locus=d160a940`、`headless=c0b970ab`。
- **源码与基线实验核实**：
  - `.deps/locus/src/scene/pkg.generated.mbti:77` 已公开 `SceneGraph::is_effectively_visible(Self, @math.SceneNodeId) -> Bool`，`src/focus/moon.pkg` 已导入 `fluxionlab/locus`，`src/app/session.mbt:394-396` 中 `scene` 先于 `focus` 构造；4 项热修全部在本仓内闭环，无上游框架变更需求。
  - `evidence/d0/check-docs.log`（0s）：`DOCS_CHECK_PASS docs=5 links=86 canonical_urls=7 scanned_files=198 root_pub=1 app_leaks=0`。
  - `evidence/d0/check-rc-cleanup.log`（1s）：`RC_CLEANUP_SELF_TEST_PASS cases=24 negative_rejected=19 positive_passed=5 temp_cleaned=1`；`RC_CLEANUP_PASS files=42 audited_structs=35 closure_enums=2 violations=0 unknown=0`。
  - `evidence/d0/moon-test-slice.log`（10s）：`moon test --target native --deny-warn src/focus src/widgets src/app` → `Total tests: 215, passed: 215, failed: 0.`。
  - `evidence/d0/native-hosts.log`（162s）：`PRISM_C11=required PRISM_MACOS=required bash scripts/test-native-hosts.sh` → `Archive symbol audit OK: moonbit_init=1 exported=59/59`、`C11_ROUNDTRIP_PASS tests=54`、`MACOS_HOST_PASS tests=123`、`WINDOWS_STATIC_OK`、`EXTERNAL_APP_INTEGRATION_PASS os=Darwin moonbit_init=1 exported=59/59 extra_exports=moonbit_init=1 exported=62/62`。

## 2. 目标与完成定义

| Task 目标 / 编号要求 | 承重关系 | 确立方式与验证入口 |
|---|---|---|
| 核心目标 1 / `REQ-01`（`[Prism-P1-01]`） | 核心目标 1 | A 类：`PRISM_MACOS=required bash scripts/test-native-hosts.sh`（macOS 同步更新 `run_m02_1_req05_dual_keyless_editors_ime_discard_body` Step 5b–6 + 新增正向/防误触发回归）与 GitHub Actions `windows-latest`（`test_windows_host.cpp` 新增正向/分句续组/穿插消息回归），见契约 `C-01` |
| 核心目标 2 / `REQ-02`（`[Prism-2B-03]`） | 核心目标 2 | A 类：`moon test --target {native,js,wasm-gc} --deny-warn` 覆盖 `src/focus`、`src/widgets`、`src/app` 新增 `First`/`Second` 双向折叠、仅 `set_second_visible` 翻转、`on_change` 主动迁焦与兜底失焦退环、展开恢复及 `is_user_resizing()` 回归，见契约 `C-02` |
| 核心目标 2 / `REQ-03`（`[Prism-2B-02]`） | 核心目标 2 | A 类：`moon test --target {native,js,wasm-gc} --deny-warn src/app`（既有 `src/app/subtree_shortcut_and_box_focus_test.mbt` 零改动全绿 + 新增 `ButtonBuilder::focus_on_click` 自身/最近可聚焦祖先/清空回退/默认不抢焦回归），见契约 `C-02` |
| 核心目标 3 / `REQ-04`（`[Prism-P2-01..02]`） | 核心目标 3 | A 类：macOS `macos_try_focus_native_slot` 隐藏 `externalView` 防御用例 + `src/app/session.mbt` `AppSession::destroy_wire` `bind_value_getter.clear()` 回归与 `verify-clean-clone.sh`，见契约 `C-03` |
| 核心目标 3 / `REQ-05`（全仓门禁与合入 `main`） | 核心目标 3 | B 类全仓门禁（`check-docs.sh`、`check-rc-cleanup.sh` `violations=0 unknown=0`、`audit-native-symbols.mjs`、`ci.sh`、`test-external-app.sh`、`verify-clean-clone.sh`）+ PR 三平台 CI 全绿并合入 `origin/main`，见契约 `C-03` |

**完成定义**：全部核心目标（1–3）的验收契约（`C-01`–`C-03`）通过，全部风险（`R-01`–`R-02`）退休，全部里程碑（`M-01`–`M-03`）经独立验收者判定为 `已完成`，且最终更改已通过三平台 CI 并合入 `origin/main`。

## 3. 决定登记

### D-01：macOS 同聚焦编辑器非 OS IME 事件终结组合态同步取消（`REQ-01`）
- **结论**：在 `platforms/macos/prism_macos_host.m` 的 `prism_macos_host_t` 新增 `int32_t in_os_ime_client_callback` 重入深度计数（在 `setMarkedText:selectedRange:replacementRange:`、`insertText:replacementRange:`、`unmarkText` 调用 `macos_dispatch_input_event` 前后配对 `+= 1` / `-= 1`，配合既有 `in_ime_keydown_dispatch`）；新增 `macos_is_ime_event_tag(int32_t tag)` 匹配 5 个 `PRISM_EVENT_TAG_IME_*` 标签，将 `macos_sync_editor_focus_state(host, istate, is_direct_ime_event)` 增加 `is_direct_ime_event` 参数（`prism_macos_host_dispatch_event[_only]` 传 `macos_is_ime_event_tag(event->tag)`，其余 3 处同步入口传 `0`）。在 `macos_sync_editor_focus_state` 中，当 `prev_ime_active == 1` 且满足 `editor_switched || blurred_editable_editor || same_editor_non_ime_end`（其中 `same_editor_non_ime_end = (prev_has_ed && next_has_ed && !editor_switched && istate->has_marked_text == 0 && !host->in_os_ime_client_callback && !host->in_ime_keydown_dispatch && !is_direct_ime_event)`）时，在 `!host->in_host_callback && host->view != nil && !host->in_ime_discard_marked_text` 守卫下调用 `[[host->view inputContext] discardMarkedText]`、保持 `host->ime_marked_active` 归零并递增 `host->stats.ime_editor_switch_discard_count`。同步更新 `platforms/macos/test_macos_host.m:18231-18260` Step 5b–6，并补足正向与防误触发双模式回归。
- **理由**：所有非 OS IME 路径（框内点击光标、快捷键撤销/取消、不抢焦按钮/定时器/`bind_value` 外部重置）均经 `macos_sync_editor_focus_state` 统一收敛，单点守卫即可覆盖全入口且通过 `in_os_ime_client_callback` / `in_ime_keydown_dispatch` / `is_direct_ime_event` 严防 OS IME 自身提交/取消时反向重入。
- **证据位置**：`platforms/macos/prism_macos_host.m:2029-2140, 7739-7790, 9238-9375`、`platforms/macos/test_macos_host.m:18225-18265`、`evidence/d0/native-hosts.log`。
- **被否的替代方案**：仅在 `mouseDown:` / `keyDown:` 局部调用 `discardMarkedText`（漏掉按钮/定时器/`bind_value` 外部文本重置）；或不区分 `in_os_ime_client_callback` 与 `is_direct_ime_event`（OS IME 自身 `insertText:` 提交上屏时会反向重入触发多余 `discardMarkedText`）。
- **错后的返工后果**：局部限于 `M-02` 的 macOS 宿主文件，不跨里程碑返工。

### D-02：Windows 同聚焦编辑器非 OS IME 事件终结组合态同步取消（`REQ-01`）
- **结论**：在 `platforms/windows/prism_windows_host.cpp` 的 `prism_windows_host_t` 独立新增 `int32_t ime_marked_active`（仅跟踪上一次 `win_apply_focused_editor_state` 同步时 MoonBit `ist->has_marked_text != 0` 的真实预编辑激活态，与 `host->ime_composing` 严格分离）及 `int32_t in_os_ime_message` 重入深度计数。在 `win_reset_focused_editor_tracking`、`win_cancel_os_ime_composition` 及 `!next_has_ed` 分支中将 `host->ime_marked_active = 0` 一并归零。在 `WM_IME_STARTCOMPOSITION`、`WM_IME_COMPOSITION`、`WM_IME_ENDCOMPOSITION` 消息处理作用域使用局部 RAII 递增/递减守卫维护 `host->in_os_ime_message`（保证任何早退路径均配对递减）。新增 `win_is_ime_event_tag(int32_t tag)`，并将 `is_direct_ime_event` 透传至 `win_sync_post_dispatch_state(host, is_direct_ime_event)` 与 `win_apply_focused_editor_state(host, ist, is_direct_ime_event)`（`prism_windows_host_dispatch_event[_only]` 传 `win_is_ime_event_tag(event->tag)`，其余调用点传 `0`）。在 `win_apply_focused_editor_state` 中：① 跨编辑器切焦或失焦 `(editor_switched || blurred_editable_editor) && (prev_composing || prev_marked_active)` 时调用 `win_cancel_os_ime_composition(host)`；② 同聚焦编辑器非 OS IME 终结 `same_editor_non_ime_end = (prev_marked_active == 1 && prev_has_ed && next_has_ed && !editor_switched && ist->has_marked_text == 0 && !host->in_os_ime_message && !is_direct_ime_event)` 时归零 `host->ime_composing` 与 `host->ime_marked_active` 并调用 `win_cancel_os_ime_composition(host)`；③ `next_has_ed` 为真且未触发取消时更新 `host->ime_marked_active = (ist->has_marked_text != 0) ? 1 : 0`。在 `platforms/windows/test_windows_host.cpp` 新增双模式（sync + vsync）正向、分句续组（`GCS_RESULTSTR | GCS_COMPSTR`）与 `WM_IME_STARTCOMPOSITION` 后穿插 `WM_MOUSEMOVE` + `render_frame` 回归。
- **理由**：`WM_IME_STARTCOMPOSITION` 置 `ime_composing = 1` 时 MoonBit 尚未收到预编辑文本（`has_marked_text == 0`），分离 `ime_marked_active` 与 `in_os_ime_message` 可彻底杜绝新会话启动瞬间或分句连续提交被穿插消息误取消。
- **证据位置**：`platforms/windows/prism_windows_host.cpp:1613-1720, 2518-2615, 6614-6660, 7411-7520`、`platforms/windows/test_windows_host.cpp:12840-12910`。
- **被否的替代方案**：直接以 `prev_composing == 1 && ist->has_marked_text == 0` 触发同编辑器取消（会在 `WM_IME_STARTCOMPOSITION` 后穿插 `WM_MOUSEMOVE` / `WM_TIMER` 时误取消新启动的组字会话）。
- **错后的返工后果**：局部限于 `M-02` / `M-03` 的 Windows 宿主文件，需重跑 `windows-latest` CI。

### D-03：`SplitPane` 折叠场景可见性、`is_user_resizing()` 与非对称通知三阶段时序（`REQ-02`）
- **结论**：在 `src/widgets/split_pane.mbt` 中：
  1. 新增纯函数 `pane_visibilities_for(config : SplitPaneConfig, geom : SplitPaneGeometry) -> (Bool, Bool)`：`!config.second_visible` 返回 `(true, false)`；`config.second_visible` 返回 `(!(geom.collapsed && config.sized_pane == First), !(geom.collapsed && config.sized_pane == Second))`。
  2. 在 `SplitPane` 新增 `priv mut pane_a_visible : Bool`、`priv mut pane_b_visible : Bool`、`priv mut user_resetting_divider : Bool` 与 `priv on_pane_visibility_change : @delta.ScopedCallback[(Bool, Bool), Unit]`（绑定 `scope`，零 RC 违规），并公开 `pub fn SplitPane::is_user_resizing(self : SplitPane) -> Bool`（返回 `self.is_dragging() || self.user_resetting_divider`，仅在分隔条双击 `click_count >= 2` 分支内围绕 `reset_to_default()` 置 `user_resetting_divider = true`）、`pub fn SplitPane::is_pane_a_visible(self : SplitPane) -> Bool`、`pub fn SplitPane::is_pane_b_visible(self : SplitPane) -> Bool` 与 `pub fn SplitPane::set_on_pane_visibility_change(self : SplitPane, cb : ((Bool, Bool) -> Unit)?) -> Unit`（保持 `SplitPane::try_new` 签名 100% 向后兼容）。
  3. `try_new` 初始化两窗格场景可见性为 `pane_visibilities_for(config, initial_geom)`，`divider_scene` 可见性为 `config.second_visible`。
  4. `set_second_visible` 不再提前修改场景可见性，统一交由 `apply_geometry(next_geom, true)` 按三阶段非对称时序执行（即使 `next_geom == self.geometry` 但可见性变化也会执行阶段 1 与阶段 3）：
     - **阶段 1（`on_change` 前，处理 `false -> true`）**：对发生 `false -> true` 的窗格置 `scene.set_visible(..., true)`；若 `config.second_visible` 则置 `divider_scene` `visible = true`；若有窗格 `false -> true`，先以 `(prev_a || next_a, prev_b || next_b)` 调用 `on_pane_visibility_change`（使新展开窗格焦点组立即变为 `visible = true`，同时即将隐藏窗格仍暂留 `visible = true`）。
     - **阶段 2（用户回调）**：若 `notify && changed`，调用 `self.on_change.call(geom)`。
     - **阶段 3（`on_change` 后，处理 `true -> false`）**：对发生 `true -> false` 的窗格置 `scene.set_visible(..., false)`；若 `!config.second_visible` 则置 `divider_scene` `visible = false`；更新 `(self.pane_a_visible, self.pane_b_visible) = (next_a, next_b)`；若有窗格 `true -> false`，以 `(next_a, next_b)` 调用 `on_pane_visibility_change`。
- **理由**：同时兼容展开即刻聚焦、折叠前观测既有焦点并允许主动迁焦、未主动迁焦时兜底失焦退环，以及同时发生一侧展开另一侧隐藏（如 `First` 折叠态下调用 `set_second_visible(false)`）或 `width == 0` 仅翻转 `second_visible` 的全部边界。
- **证据位置**：`src/widgets/split_pane.mbt:311-345, 456-515, 765-795, 1005-1070`。
- **被否的替代方案**：在 `try_new` 增加必选/可选回调参数（虽可选但无需改动构造签名；提供 `set_on_pane_visibility_change` 便于 `@app.split_pane` 先建 `a_ctx`/`b_ctx` 再绑定焦点组）；或在 `set_second_visible(false)` 提前隐藏 `pane_b_scene`（破坏 `on_change` 期间保留折叠前焦点的时序契约）。
- **错后的返工后果**：局部限于 `M-01` 同构包 `src/widgets` 与 `src/app`。

### D-04：`FocusManager` `@locus.SceneGraph` 可见性感知与 `@app.split_pane` 焦点收拢接线（`REQ-02`）
- **结论**：
  1. 在 `src/focus/manager.mbt` `FocusManager` 新增 `priv scene : @locus.SceneGraph?`（单向无环，非闭包），`FocusManager::new(rt : @delta.Runtime, platform? : PlatformKind = PlatformKind::MacOS, scene? : @locus.SceneGraph)` 保持完全向后兼容；`src/app/session.mbt:396` 改为 `@focus.FocusManager::new(rt, platform~, scene~)`。
  2. 新增 `FocusManager::is_entry_self_visible(self, entry : FocusNodeEntry) -> Bool`：返回 `entry.visible && match (self.scene, entry.scene_node) { (Some(sg), Some(sn)) => sg.is_effectively_visible(sn); _ => true }`，并将 `manager.mbt` 全部 5 处节点可见性判定（`first_effectively_focusable_in_subtree`、`first_effectively_focusable_descendant`、`is_effectively_enabled_and_visible`、`collect_dfs_ring`、`first_focusable_in_subtree`）统一收口至该谓词。
  3. 公开 `pub fn FocusManager::reconcile_focus(self : FocusManager) -> Unit` 委托 `self.reconcile_focus_after_attr_change()`。
  4. 在 `src/app/facade.mbt` `@app.split_pane` 中，对挂载的 `pane_a` / `pane_b` 分别保存 `a_ctx.parent_focus` / `b_ctx.parent_focus`，调用 `core_ref.focus.set_scene_node(fg, Some(pane_scene))` 与 `core_ref.focus.set_visible(fg, initial_vis)`，并经 `split.set_on_pane_visibility_change` 注册作用域内回调：同步更新两焦点组 `set_visible` 后调用 `core_ref.focus.reconcile_focus()`。
- **理由**：彻底统一 `FocusManager` 逻辑可见性与 `@locus.SceneGraph` 真实场景可见性（避免零散调用方仅改场景可见性时焦点滞留隐藏节点），且在 `@app.split_pane` 保证无 `pane_a`/`pane_b` 或初始即折叠的场景均严密一致。
- **证据位置**：`src/focus/moon.pkg`、`src/focus/manager.mbt:208, 326, 350, 1357, 1393, 1583, 1985`、`.deps/locus/src/scene/pkg.generated.mbti:77`、`src/app/session.mbt:393-396`、`src/app/facade.mbt:740-744, 1009-1035`。
- **被否的替代方案**：在 `FocusManager` 仅靠外部手工 `set_visible` 而不读 `SceneGraph::is_effectively_visible`（违背 REQ-02 明确要求的统一场景可见性感知与防漂移原则）。
- **错后的返工后果**：局部限于 `M-01` 同构包 `src/focus` 与 `src/app`。

### D-05：`ButtonBuilder::focus_on_click(Bool) -> Unit` 可选点击落焦（`REQ-03`）
- **结论**：在 `src/app/blueprint.mbt` `ButtonBuilder` 新增 `priv focus_on_click_ref : Ref[Bool]`（默认 `Ref(false)`）与 `pub fn ButtonBuilder::focus_on_click(self : ButtonBuilder, enabled : Bool) -> Unit`（级联返回 `Unit`，零 `--deny-warn` 警告）。在 `PointerEventKind::Up` 回调的 `if should_click` 分支内、`click_handler.run()` 之前，仅当 `focus_on_click_ref.val` 为 `true` 时按顺序执行：① 若 `focus_node_ref.val.is_valid()` 且 `core_ref.focus.focus(focus_node_ref.val)` 成功则结束；② 否则从 `mut cur : @focus.FocusId? = Some(parent_focus)` 沿 `core_ref.focus.parent(cid)` 向上查找最近满足 `core_ref.focus.focus(cid) == true` 的可聚焦祖先容器；③ 若整条祖先链均失败则调用 `core_ref.focus.clear_focus()`。默认 `false` 时零行为变化。
- **理由**：完整保留工具栏/查找栏按钮默认不抢兄弟编辑器焦点的既有桌面契约（`subtree_shortcut_and_box_focus_test.mbt` 零改动），同时为显式需要点击落焦的卡片/侧栏按钮提供向上穿透非聚焦排版盒子的精确落焦语义。
- **证据位置**：`src/app/blueprint.mbt:3414-3450, 3710-3730, 4050-4145`、`src/focus/manager.mbt:1005`。
- **被否的替代方案**：默认开启 `focus_on_click = true`（会破坏工具栏/查找栏默认不抢焦架构原则与既有回归测试）；或仅尝试 `parent_focus` 单层而不向上遍历祖先链（遇到按钮被 `flex_row` / `box` 排版容器包裹时会错误清焦）。
- **错后的返工后果**：局部限于 `M-01` 的 `src/app/blueprint.mbt`。

### D-06：宿主与会话销毁两项防御性收口（`REQ-04`）
- **结论**：
  1. `platforms/macos/prism_macos_host.m:6818-6822` `macos_try_focus_native_slot` 在前置守卫中增加 `|| [rec.externalView isHidden]`，与 `macos_slot_has_active_external_view`（`#L5427-5439`）完全一致，并在 `platforms/macos/test_macos_host.m` 补测隐藏 `externalView` 时拒绝抢焦（返回 `0` 且不改 `firstResponder`）。
  2. `src/app/session.mbt:1932-1960` `AppSession::destroy_wire` 的 `for ed in self.core.editors` 兜底循环增加 `ed.bind_value_getter.clear()`，与组件 `on_cleanup`（`src/app/blueprint.mbt:1049`）完全对称。
- **理由**：消除隐藏原生槽被误聚焦及会话级兜底销毁路径中 `bind_value_getter` 回调槽未显式清空的两处对称性缺口。
- **证据位置**：`platforms/macos/prism_macos_host.m:5427-5439, 6812-6826`、`src/app/session.mbt:1932-1960`、`src/app/blueprint.mbt:1049`。
- **被否的替代方案**：无（均为明确点位的一行对称补齐）。
- **错后的返工后果**：极低，局部改动。

## 4. 风险清单

| 编号 | 不确定的量 | 依赖它的决定 | 状态与消除方式 |
|---|---|---|---|
| `R-01` | 上游 `@locus.SceneGraph::is_effectively_visible` 是否已公开且 `src/app/session.mbt` 中 `scene` 是否先于 `focus` 构造 | `D-04` | **已退休（立项期 `d0` 实证）**：`.deps/locus/src/scene/pkg.generated.mbti:77` 已公开 `pub fn SceneGraph::is_effectively_visible(Self, @math.SceneNodeId) -> Bool`，`src/focus/moon.pkg` 已导入 `fluxionlab/locus`，`src/app/session.mbt:394-396` 已先构造 `scene` 再构造 `focus`，零上游需求 |
| `R-02` | `platforms/windows/prism_windows_host.cpp` 与 `test_windows_host.cpp` 在 MSVC `-std:c++17 -W4 -WX` 编译及真实 Win32 IMM32 环境下的运行结果（本机为 macOS 仅能跑 `WINDOWS_STATIC_OK`） | `D-02` | **已退休（`cycle-3` 实证）**：PR `#28`（`https://github.com/fluxionlab/prism/pull/28`）GitHub Actions Run `52972578814` 三平台全绿，其中 `check (windows-latest)`（job `164011905264`）以 MSVC `-std:c++17 -W4 -WX` 零警告通过 `WINDOWS_HOST_PASS tests=91`（含 `[ok] req01_windows_same_editor_non_ime_cancel_and_no_misfire (sync+vsync pos=2 interleave=0 result=0 clause=0 wire=0 leaks=0)`、`runtime_clean=1`），并已合入 `origin/main`（`154b14772d293501b7b36e7b2c615a2c3ef53531`） |

## 5. 验收契约

### 契约 `C-01`（核心目标 1：`REQ-01` 双端同聚焦编辑器非 OS IME 断组字同步取消）
- **性质**：A 类（双端原生宿主具体行为与防误触发矩阵）。
- **适用条件、应有结果与结束依据**：覆盖 macOS（`NSTextInputClient` + sync/vsync 双模式）与 Windows（Win32 `WM_IME_*` + sync/vsync 双模式）下同聚焦编辑器活跃组字时非 OS IME 终结组合态必触发 1 次 `discardMarkedText` / `CPS_CANCEL`，以及 OS IME 自身正常提交/取消/分句续组（`GCS_RESULTSTR | GCS_COMPSTR`）、`WM_IME_STARTCOMPOSITION` 与首条 `GCS_COMPSTR` 间穿插消息、非组字态点击与直接 `PRISM_EVENT_TAG_IME_*` 线事件均零误增；两平台测试全绿即结束探索。
- **人口的权威来源**：`platforms/macos/prism_macos_host.m` 全部 `NSTextInputClient` / `macos_sync_editor_focus_state` / `prism_macos_host_dispatch_event[_only]` 路径；`platforms/windows/prism_windows_host.cpp` 全部 `WM_IME_*` / `win_apply_focused_editor_state` / `prism_windows_host_dispatch_event[_only]` 路径。
- **信任基**：AppKit（`NSTextInputContext`）、Win32 IMM32、`clang` / `cl.exe`、`scripts/test-native-hosts.sh` 与 GitHub Actions 三平台 CI。
- **未知即失败**：任何测试跳过、缺产物、编译器警告（`-Werror`/`-WX`）或 `required` 平台未运行均判失败。
- **残余容忍**：`0`（从 Task 价值判断抄录）。
- **资格化方式**：正反对照——修复前 `platforms/macos/test_macos_host.m:18248` 显式断言活跃组字态同框点击 `discard == 1`（复现基线缺口），修复后同步更新断言并在新增回归中证明正向 `+1`、负向（OS IME 自身提交/分句/穿插/非组字态/直接线事件）`+0`。
- **命令与预期结果**：
  - macOS 本机：`PRISM_C11=required PRISM_MACOS=required bash scripts/test-native-hosts.sh` → 退出 0，`MACOS_HOST_PASS`（测试数 `>= 124`，`active_sessions=0 active_windows=0 ct_live=0 runtime_clean=1`），`WINDOWS_STATIC_OK`；
  - Windows CI：GitHub Actions `windows-latest` job → 全绿（含 `test_windows_host.cpp` 新增双模式同编辑器取消与分句/穿插防误触发测试）。
- **真实切片基线运行（`d0`）**：`evidence/d0/native-hosts.log`，`C11_ROUNDTRIP_PASS tests=54`、`MACOS_HOST_PASS tests=123`、`WINDOWS_STATIC_OK`，失败 `0`，未知 `0`，单位成本 `162s`（全量原生测试与外部打包回归一次完整执行）。

### 契约 `C-02`（核心目标 2：`REQ-02` & `REQ-03` `SplitPane` 折叠可见性/焦点收拢/`is_user_resizing` 与 `ButtonBuilder::focus_on_click`）
- **性质**：A 类（三后端同构确定性行为矩阵）。
- **适用条件、应有结果与结束依据**：覆盖 `SplitPane` `First`/`Second` 双向折叠、展开恢复、仅 `set_second_visible` 翻转（含 `geom` 不变边界）、`on_change` 内观测旧焦点主动迁焦 vs 未迁焦自动兜底失焦退 `Tab` 环、`is_user_resizing()`（拖拽/双击复位 `true`，`set_size`/`bind_container_size`/`set_first_size`/`set_second_size` `false`）、`FocusManager` 全部 5 处可见性判定结合 `SceneGraph::is_effectively_visible` 与 `reconcile_focus()`、`ButtonBuilder::focus_on_click(true)`（按钮自身 → 穿透排版盒子的最近可聚焦祖先 → `clear_focus()`）及默认 `false` 不抢焦（`subtree_shortcut_and_box_focus_test.mbt` 零改动）；三后端全部单测通过且零警告即结束探索。
- **人口的权威来源**：`src/focus/manager.mbt`（全部 5 处可见性判定）、`src/widgets/split_pane.mbt`（全部几何/可见性变更入口）、`src/app/facade.mbt`（`@app.split_pane`）、`src/app/blueprint.mbt`（`ButtonBuilder`）。
- **信任基**：MoonBit `1.0` 三后端（`native`、`js`、`wasm-gc`）编译器与测试运行器。
- **未知即失败**：任一后端编译警告（`--deny-warn`）或测试失败即失败。
- **残余容忍**：`0`。
- **资格化方式**：新增覆盖上述全部路径与负向边界的回归用例（先验证修复前基线无对应 API/行为导致失败，修复后三后端全绿），并确保 `src/app/subtree_shortcut_and_box_focus_test.mbt` 零改动全绿。
- **命令与预期结果**：
  - `moon test --target native --deny-warn src/focus src/widgets src/app` → 退出 0，0 失败；
  - `moon test --target js --deny-warn src/focus src/widgets src/app` → 退出 0，0 失败；
  - `moon test --target wasm-gc --deny-warn src/focus src/widgets src/app` → 退出 0，0 失败。
- **真实切片基线运行（`d0`）**：`evidence/d0/moon-test-slice.log`，`src/focus` + `src/widgets` + `src/app` 共 `215/215` 通过，失败 `0`，未知 `0`，单位成本 `10s`（215 条测试，均值约 `0.047s/test`）。

### 契约 `C-03`（核心目标 3：`REQ-04` & `REQ-05` 防御性收口、全仓 B 类不变量与 PR 三平台 CI 合入 `main`）
- **性质**：A 类（`REQ-04` 两项防御行为）+ B 类（全仓确定性结构不变量）。
- **人口的权威来源**：
  - B 类文档与私有路径审计：5 份公开开发文档 + `src/` + `scripts/` + `platforms/` + `.github/` 全部文件（基线 `scanned_files=198`）；
  - B 类 RC 清理审计：`src/` 全部 `.mbt` 文件中持有闭包或 `@delta.Scoped*` 的结构体与枚举（基线 `files=42 audited_structs=35 closure_enums=2`）；
  - B 类 Native 导出符号：`src/spine_native` 单一归档全部 `#export_name` 符号（基线 `59/59`，`moonbit_init=1`）；
  - A 类：`macos_try_focus_native_slot` 隐藏 `externalView` 用例、`AppSession::destroy_wire` `bind_value_getter.clear()` 回归、`origin/main` 干净克隆与 PR 三平台 CI 记录。
- **信任基**：本仓既有门禁脚本（`scripts/check-docs.sh`、`scripts/check-rc-cleanup.sh`、`scripts/audit-native-symbols.mjs`、`scripts/ci.sh`、`scripts/test-external-app.sh`、`scripts/verify-clean-clone.sh`）及 GitHub Actions 三平台 CI。
- **未知即失败**：`violations > 0`、`unknown > 0`、`app_leaks > 0`、`root_pub != 1`、`.mbti` 漂移、只读上游污染或任一 CI 平台非绿均判失败。
- **残余容忍**：`0`。
- **资格化方式**：`scripts/check-rc-cleanup.sh --self-test` 已内置 24 项正反对照夹具（`negative_rejected=19 positive_passed=5`）；`scripts/check-docs.sh` 与 `scripts/audit-native-symbols.mjs` 在 `ci.sh` / `verify-clean-clone.sh` 持续运行。
- **命令与预期结果**：
  - `bash scripts/check-docs.sh` → `DOCS_CHECK_PASS ... root_pub=1 app_leaks=0`；
  - `bash scripts/check-rc-cleanup.sh --self-test && bash scripts/check-rc-cleanup.sh` → `RC_CLEANUP_SELF_TEST_PASS ...` + `RC_CLEANUP_PASS ... violations=0 unknown=0`；
  - `bash scripts/ci.sh`、`bash scripts/test-external-app.sh`、`bash scripts/verify-clean-clone.sh` → 均退出 0；
  - `gh pr checks prism-same-editor-ime-cancel-and-split-collapse-focus --watch` → `ubuntu-latest`、`macos-latest`、`windows-latest` 全绿且已合入 `origin/main`。
- **真实切片基线运行（`d0`）**：`evidence/d0/check-docs.log`（`scanned_files=198`, 0s）+ `evidence/d0/check-rc-cleanup.log`（`files=42 audited_structs=35 closure_enums=2 violations=0 unknown=0`, 1s）+ `evidence/d0/native-hosts.log`（`exported=59/59`, 162s）。

## 6. 圈计划

| 里程碑 | 可观察结果 | 覆盖要求 | 前置 | 验收命令 | 退休风险 | 进度量 | 估算圈数与依据 | 量反映不了的完成条件 |
|---|---|---|---|---|---|---|---|---|
| `M-01`（竖切 1） | MoonBit 同构核心闭环：`SplitPane` 折叠可见性 + `is_user_resizing()` + 非对称可见性钩子、`FocusManager` 场景可见性感知与 `reconcile_focus()`、`@app.split_pane` 焦点收拢、`ButtonBuilder::focus_on_click`、`AppSession::destroy_wire` `bind_value_getter.clear()` 及全量三后端单测 + `.mbti` 同步 | `REQ-02`、`REQ-03`、`REQ-04`（MoonBit）、`REQ-05`（同构/RC/文档） | 无 | `moon test --target {native,js,wasm-gc} --deny-warn src/focus src/widgets src/app`、`bash scripts/check-rc-cleanup.sh`、`bash scripts/check-docs.sh`、`moon fmt --check ./src README.mbt.md src/guide.mbt.md`、`bash scripts/update-mbti.sh` 零漂移 | 无（`R-01` 已在立项退休） | `pending_requirements(down)`（初值 `5` → 目标 `2`） | `1` 圈（4 个 MoonBit 文件局部改动，单次测试道 ~30s，高内聚一次闭环） | `subtree_shortcut_and_box_focus_test.mbt` 零改动全绿；无机器私有路径/下游业务词；`.deps/*` 零污染 |
| `M-02`（竖切 2） | macOS 与 Windows 双端同聚焦编辑器非 OS IME 断组字同步取消与防反向重入/防误触发，`macos_try_focus_native_slot` `[rec.externalView isHidden]` 守卫，双端宿主回归测试与本机 `test-native-hosts.sh` + `ci.sh` 全绿 | `REQ-01`、`REQ-04`（macOS） | `M-01` | `PRISM_C11=required PRISM_MACOS=required bash scripts/test-native-hosts.sh`、`bash scripts/ci.sh` | 无 | `pending_requirements(down)`（`2` → `1`） | `1` 圈（2 个宿主实现文件 + 2 个宿主测试文件，单次原生测试道实测 `162s`） | macOS 同步更新 `run_m02_1_req05` Step 5b–6 与新增双端回归完整覆盖正负对照；`WINDOWS_STATIC_OK`；无泄漏（`ct_live=0`、`runtime_clean=1`） |
| `M-03`（合入闭环） | 合并最新 `origin/main`、通过本地五道门禁、PR 经 GitHub Actions `ubuntu-latest`/`macos-latest`/`windows-latest` 三平台 CI 全绿后合入 `main`，并在 `origin/main` 干净克隆核验 | `REQ-05` 及全量端到端闭环 | `M-02` | `bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`bash scripts/check-rc-cleanup.sh`、`bash scripts/test-external-app.sh`、`bash scripts/verify-clean-clone.sh`、`gh pr checks --watch`（三平台全绿）、`gh pr merge --merge` | `R-02` | `pending_requirements(down)`（`1` → `0`） | `1` 圈（合并 + 五道门禁 + 远端三平台 CI 等待与合入；若 Windows CI 报异常预留局部返工） | `origin/main` 干净克隆核验通过且记录三平台 CI 运行链接/结论；不传 `--delete-branch` |

**初始步划分**（按「步的大小」，每步均为可执行门禁主导的高内聚业务竖切）：
- `M-01 / Step 1`：实现 `D-03`、`D-04`、`D-05`、`D-06`（MoonBit 部分）及全部三后端单测，更新 `.mbti`，跑通 `M-01` 全部验收命令并提交检查点。
- `M-02 / Step 1`：实现 `D-01`、`D-02`、`D-06`（macOS 部分）及双端宿主回归测试，跑通 `PRISM_C11=required PRISM_MACOS=required bash scripts/test-native-hosts.sh` 与 `bash scripts/ci.sh` 并提交检查点（推送分支到 `origin prism-same-editor-ime-cancel-and-split-collapse-focus`）。
- `M-03 / Step 1`：合并最新 `origin/main`，跑通全套本地五道门禁（`ci.sh`、`check-docs.sh`、`check-rc-cleanup.sh`、`test-external-app.sh`、`verify-clean-clone.sh`），推送分支并创建/转正 PR，轮询并 `--watch` 确认三平台 CI 全绿（如 `windows-latest` 有问题当步修正并重验），全绿后 `gh pr merge prism-same-editor-ime-cancel-and-split-collapse-focus --merge`（不传 `--delete-branch`）并提交检查点。

## 7. 估算与硬预算

- **总圈数估算**：`C = 3`（`M-01` 1 圈 + `M-02` 1 圈 + `M-03` 1 圈）。
  - **假设与实测单位成本**：基于 `d0` 实测数据——同构三后端单测切片 ~`10s`/后端（三后端约 `30s`），`check-docs.sh` + `check-rc-cleanup.sh` 约 `1s`，`test-native-hosts.sh` 约 `162s`；每步工作者预计墙钟 6–12 分钟（`M-03` 含远端三平台 CI 等待约 12–20 分钟），每圈验收者预计墙钟 4–10 分钟。
  - **下一次核对点**：`M-01 / Step 1` 验收完成后核对同构测试与评审耗时是否符合预期；`M-02 / Step 1` 完成后核对原生测试耗时与 `windows-latest` 风险暴露情况。
- **硬预算**：
  - 付费外部验证上限：`0` 美元（来源：Task 价值判断；已用量：`0` 美元）。
  - 其余时间/圈数无额外用户硬上限（遵循协议立项轮次 `design-round <= 3` 上限）。
