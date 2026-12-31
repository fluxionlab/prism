```text
status: 已完成
design-round: 0/3
cycle: 4/4
current-milestone: M-03
milestones: 3/3
risks: 2/2
progress: m03_remaining_gates(down): 4, 1, 0 || 2, 0 || 2, 0
reentries: 0
next-step: 无（已完成）
```

# 设计文档：活跃 IME 失焦缓冲清理、跨分栏按钮落焦与五项边界一致性修复

## 1. 背景与基线

- **仓库与分支基线**：工作目录 `/Users/draco/Work/fluxionlab/prism/prism-ime-blur-discard-and-cross-pane-button-focus`，分支 `prism-ime-blur-discard-and-cross-pane-button-focus`，基线提交 `281292f080a731b0cf8fc1b339e6ecccb925a267`，工作树干净。
- **工具链与四只读上游基线**（均只读零污染，且本任务全部 5 项均完全在 `fluxionlab/prism` 内闭环，无任何上游框架修改需求）：
  - MoonBit：`moon 0.1.20261207 (454d7df 2026-12-07)`；Node.js：`v26.13.0`。
  - `.deps/delta`：`7a803b7c2da4c4f4e5f927fd14d47aaf78712b8e`
  - `.deps/layout`：`4639a577273d97fd9635fa73a875f631819d268f`
  - `.deps/locus`：`d160a940a47f9b01c1176d46c8dadd35060de174`
  - `.deps/headless`：`c0b970aba56d39059986fb3fc1bf9ca65e6ab001`
- **基线源码与测试实测证据**（落盘于 `docs/prism-ime-blur-discard-and-cross-pane-button-focus/evidence/d0/`）：
  - `check-docs.sh`（`evidence/d0/check-docs.log`，0.07s）：`DOCS_CHECK_PASS docs=5 links=86 canonical_urls=7 scanned_files=198 root_pub=1 app_leaks=0`。
  - `check-rc-cleanup.sh`（`evidence/d0/check-rc-cleanup.log`，0.43s）：`RC_CLEANUP_SELF_TEST_PASS cases=24 negative_rejected=19 positive_passed=5 temp_cleaned=1`；`RC_CLEANUP_PASS files=42 audited_structs=35 closure_enums=2 violations=0 unknown=0`。
  - `moon test --target native ./src/app`（`evidence/d0/moon-test-app.log`，9.84s）：`145/145` 通过（含 `ENDURANCE_200_ISO_PASS`）。
  - `scripts/test-native-hosts.sh`（`evidence/d0/test-native-hosts.log`，162.15s）：
    - 符号表审计：`moonbit_init=1 exported=59/59`；
    - C11 往返与 250 轮长稳：`C11_ROUNDTRIP_PASS tests=54`，`ENDURANCE_200_C11_PASS`，全指标归零；
    - macOS 原生宿主与双烟测：`MACOS_HOST_PASS tests=121`，`ENDURANCE_200_MACOS_PASS`，`VIDEO_ENDURANCE_200_PASS`，2 项 `MACOS_DEMO_SMOKE_PASS`，零泄漏；
    - Windows 静态校验：`WINDOWS_STATIC_OK`；
    - 外部多包消费：`EXTERNAL_APP_INTEGRATION_PASS os=Darwin moonbit_init=1 exported=59/59 extra_exports=moonbit_init=1 exported=62/62`。
- **源码现状核实**：
  - `platforms/macos/prism_macos_host.m:7768` 仅在 `editor_switched && prev_ime_active` 时调用 `[ctx discardMarkedText]`；`platforms/windows/prism_windows_host.cpp:2589` 仅在 `editor_switched && prev_composing` 时调用 `win_cancel_os_ime_composition(host)`（且全部 3 处调用点 `#L1123`、`#L2609`、`#L6623` 均位于 `win_sync_ime_context` 之前）。
  - `src/app/blueprint.mbt:2815-2822` 的 `find_by_scene_node(sn)` 分支未受 `already_in_box_subtree` 守卫，导致跨分栏点击不自获焦的 `ButtonBuilder::focusable` 时漏过外层 `BoxBuilder::focusable(true)` 迁焦。
  - `src/app/blueprint.mbt:136,416,498` 与 `src/app/facade.mbt:1154` 的 `last_ime_on_input_echo` 仅匹配单个原始 `after_display` 且未在命中后消费或在 `scheduler.flush()` 后清空（`src/app/session.mbt` 共 8 处 `scheduler.flush()` 调用：`#L536,1036,1059,1116,1148,1179,1227,1872`）。
  - `src/app/blueprint.mbt:1059-1068` 的 `AppCore::is_passive_scroll_root_scene` 仅遍历 `self.scroll_views`，未纳入独立挂载的 `VirtualList`（`viewport_scene()`）、`VirtualTable`（`root_scene()`；已核实 `src/virtual/virtual_table.mbt:524-537` 未向内部 `VirtualList` 传 `router`，仅 `root_scene` 绑定了 `Wheel`）与 `VirtualTree`（`viewport_scene()`）。
  - `platforms/macos/prism_macos_host.m:5433,5473` 未跳过 `rec.externalView == nil || [rec.externalView isHidden]`（且 `macos_has_visible_external_slot` 也未跳过隐藏的 `clipView`）；`src/app/session.mbt:2599` 为 `Some(k) => k`，未过滤空串 `k.length() == 0`。

## 2. 目标与完成定义

| 编号 | 对应核心目标 | 确立方式 | 承重里程碑 |
|---|---|---|---|
| `REQ-01` | 核心目标 1 | 修改 macOS/Windows `1 -> 0` 失焦 IME 清理条件（Windows 保持在 `win_sync_ime_context` 之前）、更新双端第 6 步断言并新增单编辑器+`focusable(true)`面板空白失焦回归（复用 `spine_native` 探针 `mode == 17`）；macOS 本机实测 + Windows 经 PR `windows-latest` CI 实测 | `M-02`、`M-03` |
| `REQ-02` | 核心目标 2 | 将 `BoxBuilder::focusable(true)` `PointerDown` 中 `find_by_scene_node` 跳过分支纳入 `already_in_box_subtree` 守卫，并新增双分栏 `ShortcutScope::subtree` + `ButtonBuilder::focusable` 跨栏点击与 `Escape` 路由单测；三后端全绿 | `M-01` |
| `REQ-03` | 核心目标 3 | 统一 `AppCore::invoke_ime_on_input_with_echo`（调用前后 `rt.untrack(getter)` 比对，仅 `post != pre` 纳入派生值）、`bind_value` 命中即消费、`AppCore::flush_scheduler` 统一在 `scheduler.flush()` 后清空瞬时回声；同步更新白盒测试并新增 `max_len` 同步截断与单向受控外部重置正反向单测；三后端全绿 | `M-01` |
| `REQ-04` | 核心目标 2 | 扩展 `RegisteredVirtualSync` 记录 `passive_wheel_scene : @locus.SceneNodeId?`，在 `facade.mbt` 三处挂载点按 `enable_wheel` 登记对应根节点并纳入 `AppCore::is_passive_scroll_root_scene`；新增三类独立虚拟容器空白区落焦与行内按钮保焦单测；三后端全绿 | `M-01` |
| `REQ-05` | 核心目标 3 | macOS 抽取单一权威辅助函数 `macos_slot_has_active_external_view` 供 `macos_has_visible_external_slot` 与 `macos_hit_uncovered_native_slot` 共用，统一跳过隐藏 `clipView` 或 `externalView == nil`/隐藏；`AppSession::query_interaction_state` 收紧 `Some(k) if k.length() > 0 => k`；新增 macOS 光标过滤与同构空串 `focus_key=""` 回归单测 | `M-01`、`M-02` |
| `REQ-06` | 核心目标 1、2、3 | 全仓通过 `ci.sh`、`check-docs.sh`、`check-rc-cleanup.sh`、`test-external-app.sh`、`verify-clean-clone.sh` 及 GitHub PR 三平台 CI 全绿后合入 `main`，验收者在 `origin/main` 干净克隆上复验 | `M-03` |

- **完成定义**：核心目标 1、2、3 的验收契约全部通过（0 残余、0 警告、0 泄漏），`R-01..R-02` 全部 `已退休`，`M-01..M-03` 全部 `已完成` 且最终变更已合入 `origin/main`。

## 3. 决定登记

- **`D-01`（双端原生宿主 `1 -> 0` 活跃 IME 失焦清理 + `mode == 17` 探针，对应 `REQ-01`）**：
  - **结论**：
    1. 在 `platforms/macos/prism_macos_host.m` `macos_sync_editor_focus_state` 中引入 `int32_t blurred_editable_editor = (prev_has_ed && !next_has_ed) ? 1 : 0;`，触发条件改为 `if ((editor_switched || blurred_editable_editor) && prev_ime_active)`；块内仅当 `next_has_ed` 为真时同步 `istate->has_marked_text`，否则保持 `host->ime_marked_active = 0`，并沿用 `!host->in_host_callback && host->view != nil && !host->in_ime_discard_marked_text` 重入守卫调用 `[ctx discardMarkedText]` 与递增 `ime_editor_switch_discard_count`。
    2. 在 `platforms/windows/prism_windows_host.cpp` `win_apply_focused_editor_state` 中同样改为 `if ((editor_switched || (prev_has_ed && !next_has_ed)) && prev_composing) { win_cancel_os_ime_composition(host); }`。已核实全部 3 处调用点（`#L1123`、`#L2609`、`#L6623`）均严格位于 `win_sync_ime_context(host)` 之前，因此 `ImmNotifyIME(himc, NI_COMPOSITIONSTR, CPS_CANCEL, 0)` 总是在解绑 `HIMC` 之前执行；`win_cancel_os_ime_composition` 将 `host->ime_composing = 0`，后续 `0 -> 1` 不二次误触发。
    3. 在 `src/spine_native/spine_native.mbt` 的 `prism_bridge_probe_configure_external_app` 新增内部模式 `mode == 17`（`single_editor_focusable_panel_ime_probe_root`：`BoxBuilder::focusable(true)` 面板内放单个可编辑 `TextEditor` 与下方可点击空白区域，配菜单命令将编辑器文本同步至窗口标题，不改动任何 `#export_name` 导出符号），供 `test_macos_host.m` 与 `test_windows_host.cpp` 在更新既有第 6 步断言（`1 -> 0` 增至 `2`，随后 `0 -> 1` 保持 `2`）的同时，完整测试“组合态点击 `focusable(true)` 面板空白失焦 → 取消 OS IME → 点回该编辑器输入普通字符零残留预编辑串”。
  - **理由**：与既有 `1 -> 1` 切换路径共享同一单一权威状态迁移函数与计数器，避免新增 C-ABI 符号破坏 59 符号契约，且自然覆盖失焦至面板空白、按钮、只读编辑器与 `clear_focus()` 全部 `1 -> 0` 场景。
  - **证据位置**：`platforms/macos/prism_macos_host.m:7729-7781`、`platforms/windows/prism_windows_host.cpp:1123,2551-2615,6623`、`src/spine_native/spine_native.mbt:5139-5225`。
  - **被否替代方案**：在 `win_sync_ime_context` 内联取消 IME（会与 `1 -> 1` 路径形成双副本漂移，且难与 `prev_composing` 对齐）；新增导出 C 函数专用于测试（会改变 59 个导出符号计数与 ABI）。
  - **若错返工后果**：局部限于 `M-02` 宿主函数与测试，不影响 `M-01`。

- **`D-02`（`BoxBuilder::focusable(true)` 冒泡 `PointerDown` 守卫收紧，对应 `REQ-02`）**：
  - **结论**：在 `src/app/blueprint.mbt:2815-2828` 中，将 `while cur is Some(sn) && sn != box_scene` 整段（包含 `find_by_scene_node(sn)` 与 `listener_count(sn) > 0 && !is_passive_scroll_root_scene(sn)` 两分支）收纳入 `if already_in_box_subtree { ... }`。
  - **理由**：`@locus.PointerRouter` 先派发目标及内层后代 `PointerDown` 再冒泡至 `box_scene`。若目标或内层后代（如 `TextEditorView` 或嵌套 `BoxBuilder::focusable(true)`）在 `PointerDown` 自获焦，则冒泡至 `box_scene` 时 `core.focus.focused()` 已落入 `box_focus` 真后代子树（`already_in_box_subtree == true`），循环仍命中并跳过；若目标是点击时不自获焦的 `ButtonBuilder::focusable` 且原焦点位于本面板之外（`already_in_box_subtree == false`），则不再跳过，`box_focus` 当拍接管焦点；若原焦点已在面板内兄弟 `TextEditor` 上，则 `already_in_box_subtree == true`，点击面板内按钮仍不抢焦点。
  - **证据位置**：`src/app/blueprint.mbt:2803-2836`。
  - **被否替代方案**：修改 `ButtonBuilder::focusable` 使其在 `PointerDown` 上自获焦（会破坏既有点击面板内按钮不抢兄弟 `TextEditor` 焦点的桌面交互契约与第 4 步回归）。
  - **若错返工后果**：仅限 `M-01` `src/app/blueprint.mbt` 局部修改。

- **`D-03`（受控 `bind_value` 同步转换 `on_input` 瞬时回声白名单与 `AppCore::flush_scheduler` 单一清空点，对应 `REQ-03`）**：
  - **结论**：
    1. 将 `RegisteredEditor.last_ime_on_input_echo` 的值类型升级为无闭包值结构 `priv struct ImeOnInputEcho { edit_version : Int64; primary : String; mut derived : String? }`（包装在 `Ref[ImeOnInputEcho?]`，对 `check-rc-cleanup.sh` 零闭包负担）。
    2. 抽取单一权威辅助方法 `AppCore::invoke_ime_on_input_with_echo(self, ed, after_display, has_marked, edit_version)` 供 `sync_editor_internal_text_changes` 与 `with_editor_user_edit` 共用：非组合态先置 `None` 再回调；组合态先通过 `ed.bind_value_getter.get()` + `self.rt.untrack(getter)` 读取 `pre_bound`，设置主回声 `{ edit_version, primary: after_display, derived: None }`，调用 `ed.on_input.call(after_display)`，返回后若 `!self.disposed && ed.view.is_alive() && ed.view.state().has_marked_text() && ed.view.state().edit_version() == edit_version`，再次无追踪读取 `post_bound`，**仅当 `post_bound != pre_bound` 且 `post_bound != after_display` 时**将 `derived = Some(post_bound)` 写入该版本回声项（若 `on_input` 内同步 flush 已消耗主回声但未消耗派生值，不重新造假主回声、仅在原回声仍存时补充 `derived`，若原回声已被同步 flush 消费且 `post_bound` 已在同步 flush 中被应用/比对，不再残留过期项）。
    3. 在 `src/app/facade.mbt` `MountedTextEditor::bind_value` 的 `autorun` 中，匹配条件为 `st.has_marked_text() && echo.edit_version == st.edit_version() && (echo.primary == next_text || echo.derived == Some(next_text))`；**无论命中还是未命中，均立即置 `echo_ref.val = None`**（命中即单次消费跳过 `apply_external_text`，未命中则照常 `apply_external_text`）。
    4. 抽取 `AppCore::flush_scheduler(self)`（先 `self.scheduler.flush()` 再遍历 `self.editors` 清空 `last_ime_on_input_echo.val = None`），替换 `src/app/session.mbt` 全部 8 处 `scheduler.flush()` 调用，确保瞬时回声绝不跨帧悬留；同步更新 `src/app/ime_bound_value_echo_guard_wbtest.mbt` 在 `dispatch_event_only`（flush 前）验证记录、在 `render_frame_wire`（flush 后）验证即时清空。
  - **理由**：彻底消除 `sync_editor_internal_text_changes` 与 `with_editor_user_edit` 双副本漂移，用 `pre_bound != post_bound` 严格区分“同步改写绑定源”与“单向受控未写回”，用单次消费 + `flush_scheduler` 清空杜绝跨帧误吞真实外部同值重置。
  - **证据位置**：`src/app/blueprint.mbt:136,388-520`、`src/app/facade.mbt:1143-1170`、`src/app/session.mbt:536,1036,1059,1116,1148,1179,1227,1872`、`src/app/ime_bound_value_echo_guard_wbtest.mbt:170-265`。
  - **被否替代方案**：无条件把 `post_bound` 放入白名单（会破坏单向受控输入框组合期外部重置回原值的语义）；不在 `flush()` 后清空（会跨帧悬留误吞后续外部重置）。
  - **若错返工后果**：局部限于 `M-01` `src/app/`。

- **`D-04`（独立 `VirtualList`/`VirtualTable`/`VirtualTree` 被动滚轮根纳入 `is_passive_scroll_root_scene`，对应 `REQ-04`）**：
  - **结论**：在 `RegisteredVirtualSync` 新增 `passive_wheel_scene : @locus.SceneNodeId?`（无闭包，零 RC 负担），`AppCore::register_virtual_container` 增加 `passive_wheel_scene~ : @locus.SceneNodeId? = None` 参数；`src/app/facade.mbt` 三处调用点当 `enable_wheel` 为真时分别传入 `Some(list.viewport_scene())`、`Some(table.root_scene())`、`Some(tree.viewport_scene())`（`enable_wheel == false` 时传 `None` 避免误豁免用户自定义监听器）；`AppCore::is_passive_scroll_root_scene` 在遍历 `scroll_views` 后继续遍历 `virtual_containers` 匹配 `passive_wheel_scene == Some(scene_node)`。
  - **理由**：复用现有 `RegisteredVirtualSync` 生命周期与 `scope.on_cleanup` 卸载机制，零额外数组或清理泄漏风险，且已确认三类虚拟容器各自仅在上述节点绑定了 `Wheel` 监听器。
  - **证据位置**：`src/app/blueprint.mbt:158-163,1059-1135`、`src/app/facade.mbt:1615,1685,1749`、`src/virtual/virtual_list.mbt:545`、`src/virtual/virtual_table.mbt:524-537,687`、`src/virtual/virtual_tree.mbt:1401-1404`。
  - **被否替代方案**：另建平行数组登记虚拟滚动根（增加一处易遗漏的清理注册表）；不区分 `enable_wheel`（用户显式禁用默认滚轮并自挂点击监听时可能误判）。
  - **若错返工后果**：局部限于 `M-01` `src/app/`。

- **`D-05`（macOS 空/隐藏 `externalView` 槽位单一权威过滤 + `query_interaction_state` 空串 `focus_key` 兜底，对应 `REQ-05`）**：
  - **结论**：
    1. 在 `platforms/macos/prism_macos_host.m` 抽取 `static int macos_slot_has_active_external_view(const PrismSlotRecord *rec)`，要求 `rec != nil && rec.visible && rec.kind == PRISM_NATIVE_SLOT_KIND_EXTERNAL_VIEW && !(rec.clipView != nil && [rec.clipView isHidden]) && rec.externalView != nil && ![rec.externalView isHidden]`；`macos_has_visible_external_slot` 与 `macos_hit_uncovered_native_slot` 统一调用该函数。
    2. 在 `src/app/session.mbt:2599` 将 `Some(k) => k` 收紧为 `Some(k) if k.length() > 0 => k`，使显式空串 `focus_key=""` 回退到合成标识 `"__prism_editor_\{ed.id}"`（非编辑器节点仍返回 `""`）。
  - **理由**：消除两处 macOS 槽位可见性判断的多副本漂移，与 `PrismSlotClipView::hitTest:` 透传语义 100% 对齐；避免显式传 `focus_key=""` 导致跨编辑器焦点比较退化为长度为 0 的空键。
  - **证据位置**：`platforms/macos/prism_macos_host.m:2690-2694,5427-5490`、`src/app/session.mbt:2595-2610`。
  - **被否替代方案**：仅在 `macos_hit_uncovered_native_slot` 补判断而不改 `macos_has_visible_external_slot`（会导致 `resetCursorRects` 仍错误认为存在可见外部槽位而跳过 AppKit `cursorRect`）。
  - **若错返工后果**：局部限于 `M-01`（同构）与 `M-02`（macOS）。

## 4. 风险清单

| 编号 | 状态 | 不确定的量 | 依赖决定 | 消除方式与分支 |
|---|---|---|---|---|
| `R-01` | 已退休 | 本机为 macOS，无法本地执行 MSVC `cl.exe -std:c++17 -W4 -WX` 编译及 `test_windows_host.exe` 运行时实测，存在 Windows 编译器警告或 IMM32 mock 断言细节差异风险 | `D-01` | `M-02` 完成本机 `WINDOWS_STATIC_OK` 与人工类型/警告审查；`M-03` 经 GitHub Actions `windows-latest` PR CI（PR `#27` Run `52911594167` Job `163810106218`）实测全量 `WINDOWS_HOST_PASS tests=90`、`ENDURANCE_200_WINDOWS_PASS`、双 `WINDOWS_DEMO_SMOKE_PASS` 与 `EXTERNAL_APP_INTEGRATION_PASS` 零警告零泄漏通过，已退休 |
| `R-02` | 已退休 | `last_ime_on_input_echo` 改为单次消费且在 `flush_scheduler()` 后清空，是否会与既有白盒测试或 VSync `dispatch_event_only` 路径冲突 | `D-03` | 立项期源码全量核查退休：确认全部 8 处 `scheduler.flush()` 均位于 `session.mbt`，`dispatch_event_only` 不触发 `flush()`（VSync 合并安全），仅 `ime_bound_value_echo_guard_wbtest.mbt` 直接断言 flush 后残余 `Some(_)`，已纳入 `D-03` 同步更新为 flush 前/后双断言 |

## 5. 验收契约

### 契约 C-01（对应核心目标 1：`REQ-01` 原生宿主活跃 IME `1 -> 0` 失焦与 `1 -> 1` 切焦清理）

- **性质**：A 类（原生宿主具体行为回归，覆盖 macOS AppKit/CoreText/Metal 与 Windows Win32/IMM32）。
- **适用条件、应有结果与结束依据**：在同步与 VSync 两种分发模式下，活跃 IME 组合期间发生可编辑编辑器 `1 -> 1` 切焦或 `1 -> 0` 失焦（含 `clear_focus()`、点击 `focusable(true)` 面板空白、切换至非编辑/只读控件）时，当拍调用 OS 取消接口一次并归零组合态；后续 `0 -> 1` 重焦不再误触发且普通输入无残留预编辑串；非组合态切换与同编辑器内点击零误触发；销毁后全原生句柄与 `runtime_clean` 归零。覆盖上述状态转移且三平台 CI 全绿后结束。
- **人口的权威来源**：`platforms/macos/test_macos_host.m` 全部测试用例、`platforms/windows/test_windows_host.cpp` 全部测试用例及 `platforms/shared/test_c11_roundtrip.c` 全部测试用例。
- **信任基**：`clang`/`cl.exe`、AppKit `NSTextInputContext`、Win32 `IMM32`（含既有 mock 钩子）、`scripts/test-native-hosts.sh` 与 GitHub Actions `ci.yml`。
- **未知即失败**：任何测试跳过、构建失败、缺少 `MACOS_HOST_PASS`/`WINDOWS_HOST_PASS`/`C11_ROUNDTRIP_PASS` 或非零泄漏计数均判失败。
- **残余容忍**：`0`。
- **资格化方式**：对 `REQ-01` 新增回归测试执行红绿对照（在未修 `1 -> 0` 条件的基线上验证新测试与更新后的第 6 步必红，修复后必绿）。
- **一次真实切片上的运行（`d0` 基线，`evidence/d0/test-native-hosts.log`）**：
  - macOS 原生宿主套件：实际处理 `121` 个测试，通过 `121`、失败 `0`、未知 `0`（含 `ENDURANCE_200_MACOS_PASS`、`VIDEO_ENDURANCE_200_PASS` 与双 Demo 烟测）；C11 套件 `54/54` 通过；Windows 本机静态校验 `WINDOWS_STATIC_OK`（真机运行记为 `R-01` 于 `M-03` PR CI 实测）；
  - 实测总耗墙钟：`162.15s`（含 release 构建 + C11 + macOS 全套件 + 外部多包打包）；单测中位单位成本约 `0.9s/组`（不含首次 release 编译与 200 轮压测）。

### 契约 C-02（对应核心目标 2：`REQ-02` 跨分栏点击按钮落焦 & `REQ-04` 独立虚拟容器落焦）

- **性质**：A 类（三后端同构确定性行为回归）。
- **适用条件、应有结果与结束依据**：在 `native`、`js`、`wasm-gc` 三后端下，跨分栏点击不自获焦的可聚焦/不可聚焦按钮迁入目标 `BoxBuilder::focusable(true)` 焦点并正确路由 `ShortcutScope::subtree` `Escape`；面板内点击 `TextEditor`、嵌套内层 `focusable(true)` 子 `Box` 及原焦点已在面板内兄弟控件时点击按钮全部零回退；独立挂载 `VirtualList`/`VirtualTable`/`VirtualTree` 空白区点击归位至 `box_focus` 且行内按钮保焦。覆盖全部矩阵并通过三后端测试且严格零泄漏后结束。
- **人口的权威来源**：`src/app/` 及全仓 10 个同构包全部 `*_test.mbt` / `*_wbtest.mbt` 测试套件。
- **信任基**：MoonBit `1.0` 编译器（`--deny-warn`）与 `native`/`js`/`wasm-gc` 运行时、`VirtualHost`。
- **未知即失败**：任何后端编译警告、测试失败或 `is_all_strictly_clean() == false` 均判失败。
- **残余容忍**：`0`。
- **资格化方式**：新增回归单测先于实现逻辑或以反向断言验证缺陷复现，修复后三后端全绿。
- **一次真实切片上的运行（`d0` 基线，`evidence/d0/moon-test-app.log`）**：
  - `moon test --target native ./src/app`：实际处理 `145` 个测试，通过 `145`、失败 `0`、未知 `0`；
  - 实测耗墙钟：`9.84s`（单位成本约 `0.068s/测试`）。

### 契约 C-03（对应核心目标 3：`REQ-03` 同步转换回声保护、`REQ-05` 空原生槽光标过滤与空串 `focus_key` 兜底、`REQ-06` 全仓门禁与合入 `main`）

- **性质**：A 类（具体行为单测与宿主回归）+ B 类（全仓结构与接口确定性判定器）。
- **适用条件、应有结果与结束依据**：
  - A 类：正向 `max_len` 同步截断型受控 `on_input` 组合取消保留 `committed_text` 与 Undo 栈；反向单向受控 `on_input` 与组合期外部重置生效；单次消费与 `flush_scheduler` 清空；macOS 空/隐藏 `externalView` 不遮蔽 Layer 0 光标与 `cursorRect`；`focus_key=""` 返回合成编辑器标识；外部多包打包与干净克隆端到端通过；PR 三平台 CI 全绿并合入 `main`。
  - B 类：
    - 文档与门面判定器：`bash scripts/check-docs.sh`（权威人口：5 份公开开发文档 + `src/`/`scripts/`/`platforms/`/`.github/` 全量非二进制文本文件 + `src/pkg.generated.mbti` + `src/app/pkg.generated.mbti`）；要求 `DOCS_CHECK_PASS` 且 `root_pub=1 app_leaks=0`。
    - Perceus RC 清理判定器：`bash scripts/check-rc-cleanup.sh --self-test && bash scripts/check-rc-cleanup.sh`（权威人口：`src/` 全部 `.mbt` 源码中含闭包或 `@delta.Scoped*` 的 `struct`/`enum`）；要求 24 项自检通过且 `RC_CLEANUP_PASS violations=0 unknown=0`。
    - 符号表判定器：`scripts/audit-native-symbols.mjs`（权威人口：`src/spine_native/spine_native.mbt` 全部 `#export_name` 声明与归档符号表）；要求 `moonbit_init=1 exported=59/59`。
- **信任基**：MoonBit `1.0`、`clang`/`cl.exe`/`nm`/`dumpbin.exe`、上述 3 个仓库既有门禁脚本及 `scripts/ci.sh`、`scripts/test-external-app.sh`、`scripts/verify-clean-clone.sh`。
- **未知即失败**：任何判定器 `unknown > 0`、`violations > 0`、坏链、私有路径、`.mbti` 漂移、上游 `.deps/*` 污染或 CI 失败均判失败。
- **残余容忍**：`0`。
- **资格化方式**：`check-rc-cleanup.sh --self-test` 自带 19 项负向拒收 + 5 项正向通过资格化；`REQ-03`/`REQ-05` 新增测试执行红绿对照验证判别力。
- **一次真实切片上的运行（`d0` 基线，`evidence/d0/check-docs.log`、`check-rc-cleanup.log`、`test-native-hosts.log`）**：
  - `check-docs.sh`：扫描 `5` 篇文档、`86` 条相对链接、`7` 条规范 URL、`198` 个源码文件；通过 `198`、失败 `0`、未知 `0`；耗墙钟 `0.07s`（单位成本 `0.35ms/文件`）。
  - `check-rc-cleanup.sh`：自检 `24/24`（`negative_rejected=19 positive_passed=5`）；全仓扫描 `42` 文件、`35` 个结构体、`2` 个闭包枚举；通过 `37`、失败 `0`、未知 `0`；耗墙钟 `0.43s`（单位成本 `11.6ms/对象`）。
  - `audit-native-symbols.mjs`：校验 `59` 个导出符号 + `1` 个 `moonbit_init`；通过 `59/59`、失败 `0`、未知 `0`；耗墙钟 `<0.2s`。

## 6. 圈计划

### `M-01`（状态：`已完成`）— 同构竖切：跨分栏按钮落焦、同步转换回声保护、独立虚拟容器落焦与空串 `focus_key` 兜底

- **可观察结果**：`REQ-02`、`REQ-03`、`REQ-04` 与 `REQ-05`（同构空串 `focus_key=""` 兜底）全部生效并由新增回归单测锁入 `native`/`js`/`wasm-gc` 三后端测试道，全仓 B 类门禁（`check-docs.sh`、`check-rc-cleanup.sh`）零违规通过。
- **覆盖的 Task 要求**：`REQ-02`、`REQ-03`、`REQ-04`、`REQ-05`（同构半部）。
- **前置里程碑**：无（首里程碑竖切）。
- **验收命令**：
  - `bash scripts/update-mbti.sh`（确认 `.mbti` 零漂移）
  - `moon fmt --check ./src README.mbt.md`
  - `bash scripts/check-docs.sh`
  - `bash scripts/check-rc-cleanup.sh --self-test && bash scripts/check-rc-cleanup.sh`
  - `moon check --deny-warn --target native ./src/...`、`moon check --deny-warn --target js`、`moon check --deny-warn --target wasm-gc`（10 同构包）
  - `moon test --target native ./src/app`、`moon test --target js ./src/app`、`moon test --target wasm-gc ./src/app`
- **退休的风险**：无（`R-02` 已在立项期退休）。
- **进度量**：`m01_remaining_items(down)`，初值 `4`（`REQ-02`、`REQ-03`、`REQ-04`、`REQ-05-iso`）。
- **估算圈数及依据**：`1` 圈（4 项均在 `src/app/` 内、共约 100 行核心改动 + 单测，`moon test ./src/app` 实测 `9.84s`）。
- **量反映不了的完成条件**：无未清理闭包字段（`violations=0 unknown=0`）；既有 `subtree_shortcut_and_box_focus_test.mbt`、`ime_bound_value_echo_guard_test.mbt` 与 `ime_bound_value_echo_guard_wbtest.mbt` 全部通过；零下游业务词汇或私有路径；`.deps/*` 零污染。
- **初始步划分**：
  - **`M-01.1`**：按 `D-02`、`D-03`、`D-04`、`D-05`（同构半部）修改 `src/app/blueprint.mbt`、`src/app/facade.mbt`、`src/app/session.mbt`，更新 `src/app/ime_bound_value_echo_guard_wbtest.mbt`，补充 4 组覆盖正反向与边界的回归单测，运行 `M-01` 全部验收命令并通过后提交检查点并标 `待审`。

### `M-02`（状态：`已完成`）— 双端原生宿主补丁：活跃 IME `1 -> 0` 失焦清理与 macOS 空原生槽光标过滤

- **可观察结果**：macOS 与 Windows 宿主在 `1 -> 0` 活跃 IME 失焦当拍取消 OS 预编辑（Windows 在解绑 `HIMC` 前取消），后续 `0 -> 1` 零误触发；macOS 空/隐藏 `externalView` 不遮蔽 Layer 0 光标与 `cursorRect`；`spine_native` 保持 `59/59` 导出符号与 `moonbit_init=1`；本地全套 `ci.sh` 与 `test-external-app.sh` 全绿。
- **覆盖的 Task 要求**：`REQ-01`（代码实现 + macOS 实测 + Windows 代码/测试与静态校验）、`REQ-05`（macOS 半部）。
- **前置里程碑**：`M-01`。
- **验收命令**：
  - `bash scripts/ci.sh`（涵盖三后端全 11/10 包测试、`check-docs.sh`、`check-rc-cleanup.sh`、`audit-native-symbols.mjs`、C11 往返与 250 轮长稳、macOS 全部宿主测试与双 Demo 烟测、Windows 静态校验、`test-external-app.sh`）
- **退休的风险**：无（`R-01` 留待 `M-03` Windows 真机 CI 退休）。
- **进度量**：`m02_remaining_items(down)`，初值 `2`（`REQ-01-host-patch`、`REQ-05-macos-slot-cursor`）。
- **估算圈数及依据**：`1` 圈（`scripts/test-native-hosts.sh` 实测 `162s`，全部改动集中于 4 个宿主/测试文件 + `spine_native.mbt` `mode == 17` 探针）。
- **量反映不了的完成条件**：macOS 与 Windows 既有第 6 步断言同步升级为 `1 -> 0` 当拍增至 `2`、`0 -> 1` 保持 `2`；双端均新增单可编辑编辑器+`focusable(true)`面板空白失焦回归；macOS 新增空/隐藏 `externalView` 光标过滤回归；全原生句柄与 `runtime_clean=1` 零泄漏。
- **初始步划分**：
  - **`M-02.1`**：按 `D-01`、`D-05`（macOS 半部）修改 `src/spine_native/spine_native.mbt`、`platforms/macos/prism_macos_host.m`、`platforms/macos/test_macos_host.m`、`platforms/windows/prism_windows_host.cpp`、`platforms/windows/test_windows_host.cpp`，运行 `bash scripts/update-mbti.sh`、`bash scripts/ci.sh`、`bash scripts/test-external-app.sh`，全部通过后提交检查点、推送 `origin prism-ime-blur-discard-and-cross-pane-button-focus` 并标 `待审`。

### `M-03`（状态：`已完成`）— 干净克隆端到端核验、三平台 PR CI 实测与合入 `main`

- **可观察结果**：分支合并最新 `origin/main` 后通过全部 5 道本地门禁（含 `verify-clean-clone.sh`），GitHub PR 在 `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台全绿（实测 Windows `test_windows_host.exe` 与 `prism_demo_app.exe` 退休 `R-01`），PR 合并至 `main` 且验收者在 `origin/main` 干净克隆上复验通过。
- **覆盖的 Task 要求**：`REQ-01`（Windows 真机闭环）、`REQ-06`（全仓门禁与合入 `main`）。
- **前置里程碑**：`M-02`。
- **验收命令**：
  - `git fetch origin && git merge --no-edit origin/main`
  - `bash scripts/ci.sh && bash scripts/check-docs.sh && bash scripts/check-rc-cleanup.sh && bash scripts/test-external-app.sh && bash scripts/verify-clean-clone.sh`
  - PR 创建/转正 + 检查注册轮询 + `gh pr checks prism-ime-blur-discard-and-cross-pane-button-focus --watch`（三平台全绿）+ `gh pr merge prism-ime-blur-discard-and-cross-pane-button-focus --merge`
  - 验收者在 `origin/main` 干净克隆上复验提交、三平台 CI 运行记录及核心门禁
- **退休的风险**：`R-01`（Windows 真机编译与运行时全绿）。
- **进度量**：`m03_remaining_gates(down)`，初值 `2`（`local_5_gates_clean_clone`、`pr_3platform_ci_merged`）。
- **估算圈数及依据**：`1–2` 圈（正常 `1` 圈完成，预留 `1` 圈应对 `R-01` Windows MSVC 警告或运行时细节微调）。
- **量反映不了的完成条件**：`origin/main` 包含完整修复与回归测试；三平台 CI（`ubuntu-latest`、`macos-latest`、`windows-latest`）均有可查全绿运行记录；零工作树或上游残留污染。
- **初始步划分**：
  - **`M-03.1`**：同步合并 `origin/main`，运行全部 5 道本地门禁与 `verify-clean-clone.sh`，推送分支、创建/转正 PR、等待三平台 CI 全绿并执行 `gh pr merge prism-ime-blur-discard-and-cross-pane-button-focus --merge` 后标 `待审`。

## 7. 估算与硬预算

- **估算总圈数 `C`**：`4`（`M-01` 1 圈 + `M-02` 1 圈 + `M-03` 1 圈 + `1` 圈缓冲应对 `R-01` Windows 真机实测或局部返工）。
  - 依据：`d0` 实测 `moon test ./src/app` 约 `9.8s`、`check-docs`+`check-rc-cleanup` 约 `0.5s`、`test-native-hosts.sh` 约 `162s`；每步工作者墙钟预计 `5–15 min`（含编译、编码、自查与门禁），每圈验收者墙钟预计 `3–10 min`（干净克隆构建与复验），预计复评率 `0`。下一次核对点：`M-01` 验收结束时。
- **硬预算**：
  - 付费外部验证上限：`0` 美元（来源：Task「价值判断」；已用量：`0` 美元）。
  - 轮次/时间硬上限：无额外明文上限；严守单次首次立项最多 3 轮修订（`design-round: d/3`）。
