```text
status: 已完成
design-round: 0/3
cycle: 4/5
current-milestone: M-03
milestones: 3/3
risks: 2/2
progress: merge_gates_remaining(down): 4, 2, 0 || 3, 0 || 2, 0
reentries: 0
next-step: 无（全部里程碑已完成、全部风险已退休，等待主 agent 补充终态总结、提交终态记录并启动队列接力）
```

# 设计文档：受控编辑器 IME 回声防护与宿主边界打磨

## 1. 背景与基线

- **仓库基线**：分支 `prism-ime-bound-value-echo-guard-and-host-polish`（从 `main` 切出），基线提交 `1a8f16463b7a71cad86a4a035ee86168c942216e`（`queue(prism-v8): sync status`），工作树无未提交业务改动。
- **工具链与只读上游版本**（实测证据见 [`evidence/d0/baseline-slice.log`](evidence/d0/baseline-slice.log)）：
  - MoonBit：`moon 0.1.20261207 (454d7df 2026-12-07)`
  - Clang：`Apple clang version 21.0.0 (clang-2100.5.3.3)`
  - 只读上游：`.deps/delta@7a803b7`、`.deps/layout@4639a57`、`.deps/locus@d160a94`、`.deps/headless@c0b970a`（均只读且零污染）。
- **源码核实与基线实测**（实测证据见 [`evidence/d0/baseline-slice.log`](evidence/d0/baseline-slice.log) 与 [`evidence/d0/native-hosts-slice.log`](evidence/d0/native-hosts-slice.log)）：
  - `scripts/check-docs.sh`：`DOCS_CHECK_PASS docs=5 links=86 canonical_urls=7 scanned_files=195 root_pub=1 app_leaks=0`（0.06s）。
  - `scripts/check-rc-cleanup.sh --self-test && scripts/check-rc-cleanup.sh`：`cases=24 negative_rejected=19 positive_passed=5`、`files=42 audited_structs=35 closure_enums=2 violations=0 unknown=0`（0.43s）。
  - `src/app` 三后端基线单测：`native` 135/135（11.4s）、`js` 135/135（7.0s）、`wasm-gc` 135/135（4.1s）。
  - `scripts/test-native-hosts.sh` 基线实测：`spine_native.a` 符号审计 `moonbit_init=1 exported=59/59`；`C11_ROUNDTRIP_PASS tests=54`；`MACOS_HOST_PASS tests=119`（`ct_live=0 ct_retain_anomalies=0 runtime_clean=1`）；`WINDOWS_STATIC_OK`；`EXTERNAL_APP_INTEGRATION_PASS`（总耗时 158.8s）。
  - 全部 5 项缺陷均可在 `fluxionlab/prism` 仓内独立修复，不依赖任何上游框架改动：
    1. `src/app/facade.mbt:1138` `MountedTextEditor::bind_value` 与 `src/app/blueprint.mbt:466-548` 未过滤活跃 IME 组合态下 `on_input` 发出的自身回声；
    2. `src/app/blueprint.mbt:1356` `AppCore::emit_lifecycle_request` 未先入队并做非重入 FIFO 排空；
    3. `platforms/macos/prism_macos_host.m:5526` `macos_apply_cursor` 未追踪 `was_preserving_external` 的 `0 -> 1` 跃迁刷新；
    4. `src/app/blueprint.mbt:2466-2735` `BoxBuilder::a11y` / `focusable` 未双向同步焦点绑定，且 `PointerDown` 监听器未区分同子树内不可聚焦交互子控件与被动 `ScrollView` 根节点；
    5. `src/app/session.mbt:2594` 对无显式 `focus_key` 的存活编辑器返回空 `focused_key`，且 `platforms/macos/prism_macos_host.m` 与 `platforms/windows/prism_windows_host.cpp` 未在 `has_focused_editor` `1 -> 1` 切换至另一可编辑编辑器时主动取消 OS IME 缓冲。

## 2. 目标与完成定义

| Task 项 | 归属核心目标 | 确立方式 | 覆盖里程碑 |
|---|---|---|---|
| `REQ-01`（承重：核心目标 1） | 核心目标 1 | `src/app` 跨帧受控输入 IME 专项回归（`Escape`、退格删空、Undo 保留、真实外部覆盖与 `A -> B -> A` 振荡、同步 `flush` 与 `unmarkText` 同串确认），在 `native`/`js`/`wasm-gc` 三后端通过 | `M-01` |
| `REQ-02`（承重：核心目标 2） | 核心目标 2 | `src/app` 生命周期交接期 FIFO、回调重入防递归及中途清空 hook 专项单测，三后端通过 | `M-01` |
| `REQ-03`（承重：核心目标 2） | 核心目标 2 | `platforms/macos/test_macos_host.m` 补齐三明治浮层原地关闭 `0 -> 1 -> 1` 光标刷新与稳态保护断言，同时保持既有 `m03_1_dedup` 全部断言通过 | `M-02` |
| `REQ-04`（承重：核心目标 2） | 核心目标 2 | `src/app` 补齐 `.a11y`/`.a11y_id`/`.focusable` 三种顺序与自定义覆盖保护单测，及 `ScrollView` 内非可聚焦按钮/装饰文本/面板外点击单测，同时保持 `subtree_shortcut_and_box_focus_test.mbt` 全绿 | `M-01` |
| `REQ-05`（承重：核心目标 2） | 核心目标 2 | `src/app` 单测验证无 key 编辑器合成 `focused_key` 与失焦空串及 `FocusManager::node_key == None` 不变；`test_macos_host.m` 与 `test_windows_host.cpp`（含 `windows-latest` CI 实跑）验证双无 key 可编辑编辑器组合态直接点击切焦时触发 OS IME 取消 | `M-01`、`M-02` |
| `REQ-06`（承重：核心目标 3） | 核心目标 3 | 本地五门禁（`ci.sh`、`check-docs.sh`、`check-rc-cleanup.sh`、`test-external-app.sh`、`verify-clean-clone.sh`）+ PR 三平台（`ubuntu-latest`/`macos-latest`/`windows-latest`）CI 全绿合入 `main` + `origin/main` 干净克隆验收 | `M-03` |

- **完成定义**：契约 `C-01`、`C-02`、`C-03` 全部通过，风险 `R-01`、`R-02` 全部退休，里程碑 `M-01`、`M-02`、`M-03` 全部 `已完成`。

## 3. 决定登记

### D-01：受控编辑器活跃 IME 组合态回声快照过滤（`REQ-01`）
- **结论**：在 `src/app/blueprint.mbt` `RegisteredEditor` 增加 `mut last_ime_on_input_echo : (Int64, String)?`（初始 `None`，纯数据无闭包不引入 Perceus RC 环）。
  1. 在 `AppCore::with_editor_user_edit` 与 `AppCore::sync_editor_internal_text_changes` 双路径中，于 `!committed_changed && !display_changed` 提前返回**之前**无条件判断 `if !after_st.has_marked_text() { ed.last_ime_on_input_echo = None }`（覆盖 `unmarkText` 原样确认 ASCII 串时 `display_changed == false` 分支）；即将调用 `ed.on_input.call(after_display)` **之前**，若 `after_st.has_marked_text()` 为真则写入 `ed.last_ime_on_input_echo = Some((after_st.edit_version(), after_display))`，否则清为 `None`（防御 `on_input` 回调内同步触发 `scheduler.flush()`）。
  2. 在 `MountedTextEditor::bind_value` 重新绑定、`resync_bound_value` 及编辑器 `scope.on_cleanup` 销毁路径清空为 `None`。
  3. 在 `MountedTextEditor::bind_value` 的 `autorun` 求值 `let next_text = getter()` 后：若 `view.state().has_marked_text()` 为真且 `ed.last_ime_on_input_echo == Some((view.state().edit_version(), next_text))`，直接跳过 `view.apply_external_text`；否则先将 `ed.last_ime_on_input_echo = None`（保证 `A -> B -> A` 振荡第二次回到原串时正常排队覆盖），再调用 `view.apply_external_text(next_text, view.state().edit_version())`。
- **理由**：以 `(edit_version, display_text)` 精确匹配当前组合周期刚发出的自身回声，不改动 `bind_value` 公开签名或非组合态语义，且在外部写入不同值后立即失效回声锁。
- **证据位置**：`src/app/blueprint.mbt:122-135, 466-548`、`src/app/facade.mbt:1138-1170`、`src/editor/state.mbt:497-525`。
- **被否替代方案**：① 在 `TextEditorState::apply_external_text` 内忽略所有组合期与 `display_text()` 相等的外部输入——会错误吞掉真实外部模型从 `A -> B -> A` 写回或用户外部主动设定同串的覆盖意图；② 新增 `bind_committed_value` API——破坏现有业务 `bind_value` + `on_input` 绑定同一状态源的无感防呆要求。
- **返工后果**：若快照清理时机漏掉某条退出组合路径，可能错误吞掉合法外部重置；局限于 `src/app` 内部，可在 `M-01` 内局部修正。

### D-02：`AppCore::emit_lifecycle_request` 非重入严格 FIFO 排空（`REQ-02`）
- **结论**：在 `src/app/blueprint.mbt` `AppCore` 新增 `mut draining_lifecycle : Bool`（初始 `false`）。`emit_lifecycle_request(req)` 在 `!self.disposed` 时一律先 `self.lifecycle_requests.push(req)`；当 `self.lifecycle_hook.val is None` 或 `self.draining_lifecycle == true` 时直接返回 `true`；否则置 `self.draining_lifecycle = true`，按 FIFO 从队首逐条 `remove(0)` 并在每次迭代实时检查 `!self.disposed` 与 `self.lifecycle_hook.val` 回调 `cb(item)`（中途 hook 置空则跳出循环保留队列剩余项），准确记录并返回本次入队项对应回调的 `Bool` 结果（使 `request_set_appearance` 的 `if ok` 语义保持不变），退出循环前复位 `self.draining_lifecycle = false`。
- **理由**：彻底消除 `attach_window_handle` 安装 `lifecycle_hook` 后至首次 `drain_window_lifecycle_guarded` 之间的窗口插队，并防止回调内重入发请求造成内层先于外层执行或栈溢出。
- **证据位置**：`src/app/blueprint.mbt:1356-1368`、`src/app/session.mbt:2111-2128`、`src/spine_native/spine_native.mbt:2715-2765`。
- **被否替代方案**：仅在 `set_lifecycle_handler` 时立即排空队列——违反 `spine_native` Run-Once 首帧两阶段非重入约束（`attach_window_handle` 期间 C 侧仍在创建窗口，不可同步回调外部 lifecycle delegate）。
- **返工后果**：若返回值未对齐当前请求项，会影响 `request_set_appearance` 本地状态同步；局限于 `AppCore::emit_lifecycle_request` 单点。

### D-03：macOS 三明治浮层关闭 `0 -> 1 -> 1` 光标刷新与稳态保护（`REQ-03`）
- **结论**：在 `platforms/macos/prism_macos_host.m` 抽取 `macos_hit_uncovered_native_slot(host, view_pt) -> PrismSlotRecord *`（按 `zOrder` 降序选最顶层可见 `EXTERNAL_VIEW` 槽且不被活跃浮层遮挡），在 `prism_macos_host` 增加 `int32_t was_preserving_external`（并在 `prism_macos_host_stats_t` 末尾追加 `int32_t native_slot_cursor_refresh_count`）。在 `macos_apply_cursor` 保存更新前的 `prev_ns_cursor` 与 `prev_preserving`：
  - 当 `preserve_external == 1` 且 `prev_preserving == 0`（`0 -> 1` 跃迁）：仅当 `prev_ns_cursor == nil || [NSCursor currentCursor] == prev_ns_cursor`（表明系统光标仍停留在 Prism 上一帧施加的浮层/底座光标，而非已被 `ExternalView` 经 `cursorUpdate:` 接管）时执行 `[target set]` 清除浮层残留特殊光标；随后若 `host->window != nil && hit_slot.externalView != nil` 调用 `[host->window invalidateCursorRectsForView:hit_slot.externalView]` 通知原生子视图刷新光标，并递增 `native_slot_cursor_refresh_count`。
  - 当 `preserve_external == 1` 且 `prev_preserving == 1`（`1 -> 1` 稳态）：完全跳过 `[target set]` 与 `invalidateCursorRectsForView:`。
  - 在 `mouseExited:` / 会话关闭时复位 `was_preserving_external = 0`。
- **理由**：实查 `platforms/macos/test_macos_host.m:17835-17852` 确认，当指针从浮层移动到裸露 `ExternalView` 且 `ext` 已先通过 `cursorUpdate:` 设成 `IBeamCursor` 时，若 `0 -> 1` 无条件 `[target set]` 会覆盖 `IBeamCursor`；加入 `[NSCursor currentCursor] == prev_ns_cursor` 守卫后，既在浮层原地关闭（`currentCursor` 仍停留在浮层 `pointingHandCursor == prev_ns_cursor`）时可靠清零并通知 `externalView` 刷新，又绝不误伤已由 `ExternalView` 接管的光标。
- **证据位置**：`platforms/macos/prism_macos_host.m:5450-5560`、`platforms/macos/test_macos_host.m:17815-17865`。
- **被否替代方案**：`0 -> 1` 无条件调用 `[target set]`——实证会破坏既有 `m03_1_dedup` 第 4 步（`test_macos_host.m:17850`）。
- **返工后果**：局限于 `platforms/macos/prism_macos_host.m` 单函数，可由 `test_macos_host.m` 即时验证。

### D-04：`BoxBuilder::focusable` 与 `.a11y` 顺序无关同步及非可聚焦交互子控件防抢焦（`REQ-04`）
- **结论**：
  1. 在 `BoxBuilder` 新增 `a11y_explicit_focus_node : Ref[Bool]`、`a11y_explicit_action_mask : Ref[Bool]` 与 `a11y_action_mask_ref : Ref[Int32]`。`BoxBuilder::a11y` 在调用方未显式传入 `focus_node` 且 `core.focus.is_intrinsically_focusable(box_focus_group)` 为真时自动解析为 `Some(box_focus_group)`，且未显式传入 `action_mask` 时自动置 `@a11y.A11Y_ACTION_MASK_FOCUS`；`BoxBuilder::focusable(enabled)` 在 `a11y_node_ref.val.is_valid()` 时对称同步 `a11y.set_focus_node`（当 `!a11y_explicit_focus_node.val`）与 `A11Y_ACTION_MASK_FOCUS` 位（当 `!a11y_explicit_action_mask.val && !a11y_explicit_focus_node.val`）。
  2. 在 `BoxBuilder::focusable(true)` 的冒泡 `PointerDown` 监听器中，先计算 `already_in_box_subtree = match core.focus.focused() { Some(cf) => cf != box_focus && core.focus.is_in_subtree(cf, box_focus); None => false }`；沿 `[ev.event().target() .. box_scene)` 上溯时，除既有 `deeper_focusable` 检查外，仅当 `already_in_box_subtree` 为真且节点 `sn` 满足 `core.router.listener_count(sn) > 0 && !core.is_passive_scroll_root_scene(sn)`（显式排除 `core.scroll_views` 中存活滚动容器的被动根节点 `sv.scroll_view.root_scene()`）时视为命中交互点击子控件并跳过抢焦。
- **理由**：`@a11y.A11yTree::dispatch_action`（`src/a11y/tree.mbt:1322-1325`）在未提供自定义 `on_action` 时已原生委托 `entry.focus_node` 处理 `A11yAction::Focus`，`@focus.FocusManager::is_in_subtree`（`src/focus/manager.mbt:1285`）与 `@locus.PointerRouter::listener_count`（`.deps/locus/src/input/pkg.generated.mbti:190`）均为现成只读上游/同构能力；区分 `already_in_box_subtree` 与排除 `sv.root_scene()` 同时满足全部 7 组既有断言与新增 3 组场景。
- **证据位置**：`src/app/blueprint.mbt:2466-2735, 3444-3495`、`src/widgets/scroll_view.mbt:981-1036`、`src/a11y/tree.mbt:1300-1328`、`src/focus/manager.mbt:1285-1301`。
- **被否替代方案**：无条件在 `listener_count(sn) > 0` 时不聚焦 `box_focus`——会把 `ScrollView` 内空白背景与装饰 `static_text`（冒泡经过 `sv.root_scene()`）以及焦点在面板外时点击按钮误判为跳过落焦。
- **返工后果**：局限于 `src/app/blueprint.mbt`，由 `subtree_shortcut_and_box_focus_test.mbt` 与新增单测全量守卫。

### D-05：双可编辑 `TextEditor` 直接点击切焦时原生 OS IME 组合缓冲重置（`REQ-05`）
- **结论**：
  1. **MoonBit 层（`src/app/session.mbt`）**：在 `AppSession::query_interaction_state` 中，当 `focus.focused()` 为 `Some(fid)` 且 `focus.node_key(fid)` 为 `None`、同时 `self.core.focused_editor()` 返回存活 `Some(ed)` 时，仅将 `InteractionState.focused_key` 填充为合成稳定标识 `"__prism_editor_\{ed.id}"`；不改动 `FocusManager::node_key(fid)`，`focused() == None` 时仍返回 `""`，`prism_interaction_state_t` 二进制布局零改动。实查全仓 8 处 `focused_key == ""` 断言均在 `focused() == None` 路径，零兼容性冲突。
  2. **macOS 宿主（`platforms/macos/prism_macos_host.{h,m}`）**：在 `prism_macos_host` 追踪 `last_focused_editor_key_utf16`、`last_focused_editor_key_len` 与 `ime_marked_active`（并在 `prism_macos_host_stats_t` 末尾追加 `int32_t ime_editor_switch_discard_count`），抽取统一辅助函数 `macos_sync_editor_focus_state(host, &istate)` 覆盖全部交互态同步点：当 `prev_has_ed == 1 && next_has_ed == 1` 且编辑器标识变化、同时 `prev_ime_active == 1` 时，复位 `ime_marked_active = 0`，在 `!host->in_host_callback && host->view != nil` 时调用 `[[host->view inputContext] discardMarkedText]` 并递增 `ime_editor_switch_discard_count`。
  3. **Windows 宿主（`platforms/windows/prism_windows_host.{h,cpp}`）**：在 `prism_win_imm_ops_t` 末尾新增可选钩子 `BOOL (*notify_ime)(void *user_data, HIMC himc, DWORD action, DWORD index, DWORD value)`（`NULL` 默认绑定 `ImmNotifyIME`，完全兼容既有测试构造），在 `prism_windows_host` 追踪 `last_focused_editor_key_utf16` / `last_focused_editor_key_len`（并在 `prism_windows_host_stats_t` 末尾追加 `int32_t ime_editor_switch_cancel_count`），抽取统一辅助函数 `win_apply_focused_editor_state(host, &ist)`：当 `prev_has_ed == 1 && next_has_ed == 1` 且编辑器标识变化、同时 `host->ime_composing != 0` 时，通过 `imm_ops.get_context` + `imm_ops.notify_ime(..., NI_COMPOSITIONSTR, CPS_CANCEL, 0)` + `imm_ops.release_context` 主动取消 OS 组合缓冲、置 `host->ime_composing = 0` 并递增 `ime_editor_switch_cancel_count`。
- **理由**：在 MoonBit 侧处理点击切焦后，新聚焦编辑器的 `istate.has_marked_text` 已为 `0`，因此宿主必须依靠切换前持有的 `ime_marked_active` / `ime_composing` 状态与前后 `focused_key_utf16` 差异识别 `1 -> 1` 跨编辑器切焦并及时清理系统 IME 缓冲。
- **证据位置**：`src/app/session.mbt:2594-2620`、`platforms/macos/prism_macos_host.m:7670-7690, 9180-9245`、`platforms/windows/prism_windows_host.h:97-116`、`platforms/windows/prism_windows_host.cpp:525-550, 2495-2515, 6515-6555`。
- **被否替代方案**：修改 `prism_interaction_state_t` 新增 `focused_editor_id` 字段——会破坏 C-ABI 结构体二进制布局，违反 `REQ-05` 零布局改动要求。
- **返工后果**：Windows 端 MSVC 编译/实跑在 `M-02` 通过 Draft PR 触发 `windows-latest` CI 实证，若有差异可在合入前局部修正。

## 4. 风险清单

| 编号 | 不确定的量 | 依赖它的决定 | 消除方式与触发分支 | 状态 |
|---|---|---|---|---|
| `R-01` | 受控编辑器在三后端（`native`/`js`/`wasm-gc`）上同步 `on_input -> scheduler.flush()`、`unmarkText` 同串确认、跨帧 `Escape`/退格删空及 `A -> B -> A` 外部振荡是否存在边缘状态遗漏 | `D-01` | 在 `M-01.1` 用专项回归用例覆盖全部 6 条子路径并在三后端实跑通过后退休；若发现 `TextEditorState` 内部序列号未覆盖某分支，则在 `M-01.1` 同步修补并扩充回归 | 已退休 |
| `R-02` | 本机为 macOS，无法本地执行 MSVC 编译与 Win32/IMM32 实测，`platforms/windows/prism_windows_host.{h,cpp}` 与 `test_windows_host.cpp` 在 `windows-latest` 下的真实 `-W4 -WX` 编译及 `ImmNotifyIME` 实跑行为待实证 | `D-05` | 在 `M-02.1` 完成代码并跑通本地 `WINDOWS_STATIC_OK` 后，提前推送分支创建 Draft PR 运行 GitHub Actions `windows-latest` 作业实证全绿后退休；若 `windows-latest` 报编译告警或断言失败，在 `M-02.1` 返工修复并重跑至绿 | 已退休 |

## 5. 验收契约

### 契约 C-01（对应核心目标 1：`REQ-01` 同构受控输入 IME 回声防护）
- **性质**：A 类（具体行为）。
- **人口的权威来源**：`REQ-01` 定义的 6 条受控输入场景（跨帧 `Escape` 取消、跨帧退格删空取消、取消后 Undo 保留、组合期外部写入不同值覆盖、组合期 `A -> B -> A` 振荡覆盖、同步 `on_input -> flush` 与 `unmarkText` 原样确认 ASCII 串清理回声）。
- **信任基**：MoonBit `1.0` 编译器与三后端测试运行器（`native`、`js`、`wasm-gc`）。
- **未知即失败**：任何测试跳过、告警或失败均判失败。
- **残余容忍**：`0`（抄录自 Task 价值判断）。
- **资格化方式**：修复前对照确认目标跨帧 `Escape` 取消用例失败（未提交回声被排入 `pending_external_sync` 并提交），修复后全部三后端通过；同步执行 `bash scripts/check-rc-cleanup.sh` 确认无 RC 违规。
- **适用条件、应有结果与结束依据**：不改动 `MountedTextEditor::bind_value` 签名与非组合态行为；覆盖上述 6 条路径且全仓 `src/app` 三后端 0 失败、0 警告后结束。
- **立项真实切片运行**（[`evidence/d0/baseline-slice.log`](evidence/d0/baseline-slice.log)）：基线 `moon test --target native/js/wasm-gc ./src/app` 运行 135 个测试全部通过（`pass=135, fail=0, unknown=0`），单位成本：三后端合计 22.5s（`native` 11.4s、`js` 7.0s、`wasm-gc` 4.1s；单测试中位 < 0.1s）。
- **A 类验收命令与预期**：
  - `moon test --target native ./src/app && moon test --target js ./src/app && moon test --target wasm-gc ./src/app` → 退出码 0，0 失败，包含新增跨帧受控 IME 专项测试全通过。

### 契约 C-02（对应核心目标 2：`REQ-02`、`REQ-03`、`REQ-04`、`REQ-05`）
- **性质**：A 类（具体行为）。
- **人口的权威来源**：`REQ-02`（挂载交接 FIFO + 重入嵌套 + 中途清 hook）、`REQ-03`（macOS 浮层原地关闭 `0 -> 1 -> 1` 光标刷新与稳态保护 + 既有 `m03_1_dedup`）、`REQ-04`（`.a11y`/`.a11y_id`/`.focusable` 三序同步 + 自定义覆盖保护 + `ScrollView` 内按钮/装饰文本/面板外点击 + 既有 `subtree_shortcut_and_box_focus_test.mbt`）、`REQ-05`（无 key 编辑器合成标识 + 失焦空串 + `FocusManager::node_key == None` + macOS/Windows 双无 key 可编辑编辑器组合态直接点击切焦 OS IME 取消）。
- **信任基**：MoonBit `1.0` 三后端、Apple clang `-fobjc-arc -Wall -Wextra -Werror` + AppKit、`test-native-hosts.sh`、GitHub Actions `windows-latest` MSVC `-std:c++17 -W4 -WX` + Win32/IMM32。
- **未知即失败**：任何必需平台缺测试、告警或失败均判失败。
- **残余容忍**：`0`（抄录自 Task 价值判断）。
- **资格化方式**：每项新增测试先在对应修复语义上形成明确断言覆盖，验证修复后通过且既有全套测试零回归；Windows 端在 Draft PR `windows-latest` CI 实跑实证。
- **适用条件、应有结果与结束依据**：同构三后端、C11 往返、macOS 宿主套件与 `windows-latest` MSVC 宿主套件全部零失败、零警告且全部资源/RC/句柄归零后结束。
- **立项真实切片运行**（[`evidence/d0/native-hosts-slice.log`](evidence/d0/native-hosts-slice.log)）：基线 `bash scripts/test-native-hosts.sh` 运行 `C11_ROUNDTRIP_PASS tests=54`、`MACOS_HOST_PASS tests=119`、`WINDOWS_STATIC_OK`、`EXTERNAL_APP_INTEGRATION_PASS`（`pass=173, fail=0, unknown=0`），单位成本：完整运行 158.8s（单宿主测试均值 ~0.9s）。
- **A 类验收命令与预期**：
  - `moon test --target native ./src/app && moon test --target js ./src/app && moon test --target wasm-gc ./src/app` → 退出码 0；
  - `bash scripts/test-native-hosts.sh` → 退出码 0（`C11_ROUNDTRIP_PASS`、`MACOS_HOST_PASS`、`WINDOWS_STATIC_OK`、`EXTERNAL_APP_INTEGRATION_PASS`）；
  - `gh pr checks prism-ime-bound-value-echo-guard-and-host-polish --watch` → `ubuntu-latest`、`macos-latest`、`windows-latest` 全绿。

### 契约 C-03（对应核心目标 3：`REQ-06` 全仓架构不变量与合入闭环）
- **性质**：B 类（全仓确定性结构不变量）+ A 类（外部多包消费、干净克隆与 PR 三平台合入）。
- **人口的权威来源**：
  1. 公开文档与代码全集：`scripts/check-docs.sh` 扫描的 5 份开发文档 + `src/`、`scripts/`、`platforms/`、`.github/` 全部非二进制文件；
  2. Perceus RC 闭包结构全集：`scripts/check-rc-cleanup.sh` 跨文件解析的 `src/` 全部 `.mbt` 源码结构体与枚举；
  3. 原生导出归档符号全集：`scripts/audit-native-symbols.mjs` 解析的 `spine_native.a` 符号表；
  4. 四只读上游工作树：`.deps/{delta,layout,locus,headless}` 的 `git status --porcelain`。
- **信任基**：仓库既有门禁脚本（`scripts/check-docs.sh`、`scripts/check-rc-cleanup.sh`、`scripts/audit-native-symbols.mjs`、`scripts/ci.sh`、`scripts/test-external-app.sh`、`scripts/verify-clean-clone.sh`）及 GitHub Actions 三平台 CI。
- **未知即失败**：`unknown > 0`、`violations > 0`、任何坏链/私有路径/下游业务词泄漏/符号缺口/上游工作树脏态均判失败。
- **残余容忍**：`0`（抄录自 Task 价值判断）。
- **资格化方式**：`scripts/check-rc-cleanup.sh --self-test` 24 项正反夹具（19 负向拒收 / 5 正向通过）与 `scripts/test-native-host-gate.sh` 门禁分派自测每次随 `ci.sh` 执行验证判别力。
- **立项真实切片运行**（[`evidence/d0/baseline-slice.log`](evidence/d0/baseline-slice.log) 与 [`evidence/d0/native-hosts-slice.log`](evidence/d0/native-hosts-slice.log)）：
  - `check-docs.sh`：`docs=5 links=86 canonical_urls=7 scanned_files=195 root_pub=1 app_leaks=0`（0.06s，pass=195, fail=0, unknown=0）；
  - `check-rc-cleanup.sh`：`self-test 24/24` + `files=42 audited_structs=35 closure_enums=2 violations=0 unknown=0`（0.43s，pass=37, fail=0, unknown=0）；
  - `audit-native-symbols.mjs`：`moonbit_init=1 exported=59/59`（pass=59, fail=0, unknown=0）。
- **验收命令与预期**：
  - `bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`bash scripts/check-rc-cleanup.sh`、`bash scripts/test-external-app.sh`、`bash scripts/verify-clean-clone.sh` 全部退出码 0；
  - `gh pr checks prism-ime-bound-value-echo-guard-and-host-polish --watch` 三平台全绿且 `gh pr merge prism-ime-bound-value-echo-guard-and-host-polish --merge` 合入 `main`，`origin/main` 干净克隆验收通过。

## 6. 圈计划

| 里程碑 | 状态 | 覆盖要求 | 前置 | 退休风险 | 进度量 | 估算圈数 |
|---|---|---|---|---|---|---|
| `M-01` | 已完成 | `REQ-01`、`REQ-02`、`REQ-04`、`REQ-05`（MoonBit 侧） | 无 | `R-01` | `req_isomorphic_remaining(down)`: 4 → 0 | 2 圈 |
| `M-02` | 已完成 | `REQ-03`、`REQ-05`（macOS & Windows 原生宿主） | `M-01` | `R-02` | `req_native_host_remaining(down)`: 3 → 0 | 1 圈 |
| `M-03` | 已完成 | `REQ-06`（全仓五门禁 + PR 三平台全绿合入 `main`） | `M-02` | 无 | `merge_gates_remaining(down)`: 2 → 0 | 1 圈 |

### M-01（同构核心竖切：`REQ-01`、`REQ-02`、`REQ-04`、`REQ-05` MoonBit 侧）
- **可观察结果**：受控输入跨帧 IME 回声防护、生命周期挂载交接与重入 FIFO 保序、`BoxBuilder::focusable`/`.a11y` 顺序无关双向同步与非可聚焦交互子控件防抢焦、无 key 存活编辑器合成 `focused_key` 全部在 `native`/`js`/`wasm-gc` 三后端通过专项回归，且 `check-docs.sh`、`check-rc-cleanup.sh`、`.mbti` 零漂移。
- **验收命令**：`bash scripts/update-mbti.sh && moon fmt --check ./src README.mbt.md src/guide.mbt.md && bash scripts/check-docs.sh && bash scripts/check-rc-cleanup.sh --self-test && bash scripts/check-rc-cleanup.sh && moon check --deny-warn --target native ./src/... && moon test --target native ./src/app && moon test --target js ./src/app && moon test --target wasm-gc ./src/app`（准备标 `待审` 时同时跑完整 `bash scripts/ci.sh`）。
- **量反映不了的完成条件**：零下游业务词汇、零私有路径、既有 `subtree_shortcut_and_box_focus_test.mbt` 全部 7 组断言原样通过、四个只读上游 `.deps/*` 零改动。
- **初始步划分**：
  - `M-01.1`：实现 `D-01`（`REQ-01`）与 `D-02`（`REQ-02`），补充跨帧受控 IME 回声/外部振荡与生命周期交接/重入 FIFO 专项单测，验证 `native`/`js`/`wasm-gc` 三后端全绿与 `check-rc-cleanup.sh` 零违规（期望 `req_isomorphic_remaining`: 4 → 2）。
  - `M-01.2`：实现 `D-04`（`REQ-04`）与 `D-05` MoonBit 侧（`REQ-05` `query_interaction_state` 合成编辑器标识），补充对应专项单测，运行 `bash scripts/update-mbti.sh` 与完整 `bash scripts/ci.sh` 全绿并标 `M-01` 为 `待审`（期望 `req_isomorphic_remaining`: 2 → 0）。

### M-02（双端原生宿主收口：`REQ-03` + `REQ-05` macOS/Windows 侧）
- **可观察结果**：macOS 三明治浮层原地关闭 `0 -> 1 -> 1` 光标刷新与稳态保护、macOS/Windows 双无 key 可编辑编辑器组合态直接点击切焦 OS IME 组合缓冲重置落地并通过本机 C11/macOS 实测、`WINDOWS_STATIC_OK` 及 Draft PR `windows-latest` MSVC 编译与全套单测。
- **验收命令**：`bash scripts/ci.sh`（含 C11 往返、macOS 宿主套件、Windows 静态检查、外部多包消费）+ Draft PR `windows-latest` CI 实跑通过。
- **量反映不了的完成条件**：`prism_interaction_state_t` 二进制布局零改动、`prism_macos_host` 零 `ct_live`/`ct_retain_anomalies`/`image_live` 泄漏、既有 `m03_1_dedup` 全部断言通过、`prism_win_imm_ops_t` 向后兼容既有测试调用。
- **初始步划分**：
  - `M-02.1`：按 `D-03` 与 `D-05` 修改 `platforms/macos/prism_macos_host.{h,m}`、`platforms/macos/test_macos_host.m`、`platforms/windows/prism_windows_host.{h,cpp}`、`platforms/windows/test_windows_host.cpp`，运行 `bash scripts/ci.sh` 全绿，推送分支并创建 Draft PR 触发 `windows-latest` CI 确认三平台（特别是 `windows-latest` MSVC 编译与 `test_windows_host`）绿灯后标 `M-02` 为 `待审`（期望 `req_native_host_remaining`: 3 → 0）。

### M-03（全仓五门禁与 PR 三平台全绿合入 `main`：`REQ-06`）
- **可观察结果**：分支合并最新 `origin/main`，本地五道门禁全绿，PR 转正且 `ubuntu-latest`/`macos-latest`/`windows-latest` 三平台 CI 全绿后合入 `main`，验收者在 `origin/main` 干净克隆核验通过。
- **验收命令**：`git fetch origin && git merge --no-edit origin/main`、`bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`bash scripts/check-rc-cleanup.sh`、`bash scripts/test-external-app.sh`、`bash scripts/verify-clean-clone.sh`、`gh pr checks prism-ime-bound-value-echo-guard-and-host-polish --watch`、`gh pr merge prism-ime-bound-value-echo-guard-and-host-polish --merge`。
- **量反映不了的完成条件**：合入 PR 不传 `--delete-branch`、只读上游 `.deps/*` 零改动、验收者在 `origin/main` 干净克隆复验通过并核实三平台 CI 记录。
- **初始步划分**：
  - `M-03.1`：合并最新 `origin/main`，运行全部本地五道门禁，推送并转正 PR（`gh pr ready`），轮询检查注册并 `--watch` 确认三平台全绿后执行 `gh pr merge --merge`，标 `M-03` 为 `待审`（期望 `merge_gates_remaining`: 2 → 0）。

## 7. 估算与硬预算

- **预计总圈数 `C = 5`**（4 步主路径：`M-01.1`、`M-01.2`、`M-02.1`、`M-03.1` + 1 圈缓冲用于可能的返工或 `windows-latest` MSVC 告警微调）。
- **估算假设与单位成本来源**：依据 `d0` 实测切片成本（`src/app` 三后端单测 22.5s，`check-docs.sh` + `check-rc-cleanup.sh` 0.5s，`test-native-hosts.sh` 158.8s），假设每步工作者墙钟 5–12 分钟（含 CI/Draft PR 等待），每圈验收者墙钟 3–8 分钟；下一次核对点为 `M-01` 完成时（第 2 圈结束）。
- **硬预算**：付费外部验证上限 `$0`（来源：Task 价值判断；已用量 `$0`）；无额外时间/圈数硬限额。
