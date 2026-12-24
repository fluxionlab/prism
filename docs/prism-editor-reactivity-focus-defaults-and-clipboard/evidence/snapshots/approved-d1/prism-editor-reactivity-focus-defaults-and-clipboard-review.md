# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| REV-01 | d0 | blocking | D-03 | FocusManager::dispatch_key Phase 2b 门控写为 !handled && !capture_stopped，而 Phase 2d 写为 !handled_by_shortcut && !capture_stopped && !ctx.is_propagation_stopped()；实查 src/focus/manager.mbt:2768-2785 与 types.mbt:343-345，ctx.consume() 仅置 handled=true 并不停止传播。若 Phase 2a 捕获监听器调用 consume() 而未调 stop_propagation()，按 D-03 原文会跳过 Phase 2b（目标用户监听器）却继续触发 Phase 2d（祖先冒泡监听器），直接违背 REQ-02 6 阶段契约并破坏 M-01->M-02 跨里程碑焦点接口。须将 Phase 2b 门控改为 !handled_by_shortcut && !capture_stopped（Phase 2c 改为 !handled_by_shortcut && !capture_stopped && !ctx.is_consumed() && !ctx.is_default_prevented() && !ctx.is_immediate_propagation_stopped()），并明确 Phase 2a 节点内 stop_immediate_propagation 与 stop_propagation 的截断边界。 | closed | d1: 已修订 D-03：显式分离 handled_by_shortcut 与 handled，Phase 2a/2b/2c/2d 均以 !handled_by_shortcut && !capture_stopped 门控，并明确节点内 stop_immediate_propagation 与节点末 stop_propagation 截断边界 |
| REV-02 | d0 | blocking | C-02 | 验收契约 C-02「A 类命令与预期」要求对 src/app/ 搜索 visuals_dirty 与 mark_editor_visuals_dirty 输出为空，但 REQ-03 与 D-04 第 4 条明确要求在 src/app/session.mbt（set_text_layout_query 与 Resize scale_changed）调用 ed.view.mark_visuals_dirty()，该合法调用必然匹配子串 visuals_dirty。这导致 C-02 契约判定器与 REQ-03 自相矛盾，任何合规实现在 M-02 验收都会被冻结契约误判失败。须将正则修正为仅匹配被禁止的私有字段与辅助函数（即 mark_editor_visuals_dirty、.visuals_dirty 成员访问与 visuals_dirty: 结构体字段定义，不命中 ed.view.mark_visuals_dirty()），并在 evidence/d1/ 跑一次正反对照（基线命中 28 行、合法调用命中 0 行）。 | closed | d1: 已修订 C-02 禁止正则为整词匹配 (^\|[^A-Za-z0-9_])(mark_editor_visuals_dirty(_by_focus)?\|visuals_dirty)([^A-Za-z0-9_]\|$)，并在 evidence/d1/c02-regex-qualification.txt 实测 baseline_hits=28、forbidden_sample_hits=4、legal_api_hits=0 |
| REV-03 | d0 | blocking | D-04 | D-04 第 3 条仅将 after_state_mutation()、set_style()、set_focused(false)(had_composition) 纳入 visuals_dirty=true + sync_visuals_if_layout_ready()，遗漏了 src/editor/view.mbt 中 4 处指针交互路径的裸 self.sync_visuals() 调用：handle_pointer_down（L1711、L1775，其中 L1707 finalize_composition_for_edit 后 sync_text_to_layout 已标脏 layout_text）、handle_pointer_move（L1800、L1809）、handle_pointer_up（L1834、L1848）、handle_pointer_cancel（L1864）。直接保留裸调用会在指针点击定稿/拖选遇脏布局时违背 REQ-03 对旧 ShapedTextId 提前发起跨 C-FFI 查询，且在 patch_count==0 路径漏标 visuals_dirty，造成 M-01 完成后在 M-02 交互回归返工。须在 D-04 第 3 条将全部 4 个 handle_pointer_* 路径纳入统一 visuals_dirty=true + sync_visuals_if_layout_ready() 规则，消除 view.mbt 内除 compute_and_sync 外的所有裸 sync_visuals() 调用。 | closed | d1: 已修订 D-04 第 3 条：将 handle_pointer_down/move/up/cancel 全部 4 个指针路径纳入 visuals_dirty=true + sync_visuals_if_layout_ready()，消除除 compute_and_sync 与 sync_visuals_if_layout_ready 外全部裸 sync_visuals() 调用 |
| REV-04 | d0 | blocking | M-01 | M-01.1 验收命令仅运行 ./src/focus ./src/editor ./src/widgets 三后端测试，未纳入直接下游消费包 ./src/app（立项实测 ./src/focus ./src/editor ./src/app 三后端全跑仅需 15s）。M-01 修改 FocusManager::dispatch_key 与 TextEditorView::after_state_mutation 后若破坏既有 src/app 测试（如 editor_interaction_test.mbt、controls_interaction_test.mbt、ENDURANCE_200_ISO_PASS），漏检将导致 M-01 在仓库非全绿状态下关闭并在 M-02 触发已完成里程碑返工（违背竖切可运行系统状态原则与概念 3）。须将 ./src/app 纳入 M-01.1 的三后端回归门禁。 | closed | d1: 已修订 M-01 / M-01.1：将直接下游 ./src/app 纳入 M-01.1 三后端回归门禁（./src/focus ./src/editor ./src/widgets ./src/app） |
| REV-05 | d0 | note | D-03 | 实施提示：src/focus/manager.mbt 中 remove_node_internal（L534）、remove_key_listener_internal（L2491）与 FocusManager::dispose（L2869）目前仅清理 node_key_listeners，新增 node_default_key_listener 后须在这 3 处同步清理，并在单测覆盖重复 set_default_key_handler 替换与旧 KeyListenerId off_key 不误删新槽位。 | note | |
| REV-06 | d0 | note | D-02 | 实施提示：(1) handle_editor_key_event 入口允许 Down/Repeat，MountedTextEditor::on_submit 单行无修饰 Enter 建议对齐 ButtonBuilder::focusable 仅在 KeyEventKind::Down 触发，避免长按 Repeat 重复提交；(2) ViewCtx::register_editor 为公开 Unit 签名，内部新增私有 register_editor_with_id -> Int32 供 text_editor 构造 MountedTextEditor，死作用域下 6 个级联方法安全无操作；(3) 失焦与 PointerDown 同步 internal_text_change_seqs 触发回调前先更新 seen_view_*_seq 并遍历 editors.copy() 防重入。 | note | |
| REV-07 | d1 | note | D-01 | 实施提示：src/editor/view.mbt 的 handle_pointer_down 调用 finalize_composition_for_edit() 前须先记录 had_composition 与修改前文本快照：若返回 true（延迟外部同步覆盖缓冲），须调用 notify_text_signals_if_changed() 但不得递增 internal_user_*_seq（防编程同步被误判为用户 on_change/on_input）；若返回 false 且 had_composition 为 true（用户左键点击定稿提交组合串），须同时触发 notify_text_signals_if_changed() 并在文本实际变化时递增 internal_user_*_seq。 | note | |

## 评审结论 d0（独立评审）

- **结论**：`需要修订`（`design-round` 已由 `0/3` 推进至 `1/3`，保持 `status: 立项中`）
- **四项评审条件核验**：
  1. **无未反驳阻塞问题**：未满足 — 本轮经逐行源码核验发现 4 项阻塞问题（`REV-01` 攻击 `D-03`、`REV-02` 攻击 `C-02`、`REV-03` 攻击 `D-04`、`REV-04` 攻击 `M-01`）与 2 项注意事项（`REV-05`、`REV-06`）。
  2. **核心目标契约与编号要求完备性**：基本满足，除 `REV-02` 揭示的 `C-02` `grep` 正则与 `REQ-03`/`D-04` `mark_visuals_dirty()` 自相矛盾外，`C-01..C-03` 字段齐全、残余容忍均为 `0`（与 Task 价值判断一致），`REQ-01..REQ-06` 均已映射确立方式。
  3. **真实切片运行、单位成本与估算分离**：满足 — 亲自复核 `evidence/d0/baseline-gates.txt`、`evidence/d0/baseline-tri-target-slice.txt`、前序任务实测成本（`docs/prism-desktop-ergonomics-timers-appearance-and-shortcuts/retro.md`）、`scripts/check-docs.sh` 及仓库零私有路径，估算 `C = 4` 与硬预算（`0 美元`）清晰分离；仅需在 `d1` 补跑修正后 `C-02` 正则的正反对照切片（`evidence/d1/`）。
  4. **风险清单与首里程碑竖切**：基本满足 — 亲自核验 `@delta.Runtime::{create_custom_signal,dispose_signal,track_signal,notify_signal}`、`active_custom_signals`、`scripts/check-rc-cleanup.sh` 审计规则与混合 `pub`/`priv` 结构体语法均成立；补齐 `REV-04`（将 `./src/app` 纳入 `M-01.1` 三后端回归）后首里程碑可确保可运行全绿系统状态。
- **下一步**：交主 agent 存 `design-d1` 快照，逐项修/驳 `REV-01..REV-04` 并在 `evidence/d1/` 补充 `C-02` 正则正反对照证据后重提 `d1` 独立评审。


## 评审结论 d1（独立评审）

- **结论**：`通过`（`status` 已切换为 `实现中`，留存批准快照 `evidence/snapshots/approved-d1`，`next-step` 置为 `M-01.1`）
- **上一轮阻塞项核验（`diff design-d1`）**：
  - `REV-01`（`D-03`）：**闭合有效** — 已对照 `src/focus/manager.mbt:2650-2800` 与 `src/focus/types.mbt:280-380` 复核，修正后的 `D-03` 显式分离 `handled_by_shortcut` 与 `handled`，统一以 `!handled_by_shortcut && !capture_stopped` 门控 `Phase 2a/2b/2c/2d`，并写清节点内 `stop_immediate_propagation` 与节点末 `stop_propagation` 的截断边界，`consume()` 仅阻止 `2c`/`3` 而不破坏 `2b`/`2d` 传播语义。
  - `REV-02`（`C-02`）：**闭合有效** — 独立复跑修正后的整词禁止正则 `(^|[^A-Za-z0-9_])(mark_editor_visuals_dirty(_by_focus)?|visuals_dirty)([^A-Za-z0-9_]|$)`，复测确认基线 `src/app/` 命中 `28` 行、4 类禁止样本命中 `4` 行、合法 `ed.view.mark_visuals_dirty()` 与 `ed.view.needs_visual_sync()` 命中 `0` 行，与 `evidence/d1/c02-regex-qualification.txt` 一致。
  - `REV-03`（`D-04`）：**闭合有效** — 独立遍历 `src/editor/view.mbt` 全部 11 处 `sync_visuals(` 调用（`L890/949/1462/1649/1715/1742/1751/1780/1794/1812/1926`），确认 `D-04` 第 3 条已完整覆盖 `after_state_mutation()`、`set_style()`、`set_focused(false)`（`had_composition`）及全部 4 个 `handle_pointer_*` 路径，无遗漏裸调用。
  - `REV-04`（`M-01`）：**闭合有效** — `M-01` / `M-01.1` 已将直接下游 `./src/app` 纳入三后端回归门禁（`./src/focus ./src/editor ./src/widgets ./src/app`）。
  - 本轮另追加 1 条非阻塞实施提示 `REV-07`（`note`，不阻塞通过）。
- **四项评审条件核验**：
  1. **无未反驳阻塞问题**：满足 — 账本中全部 4 项 `blocking` 已有效闭合，无新阻塞项。
  2. **核心目标契约与编号要求完备性**：满足 — `C-01..C-03` 对应三条核心目标，字段齐全且残余容忍均为 `0`（与 Task 价值判断一致），`REQ-01..REQ-06` 均有确定性可执行确立方式。
  3. **真实切片运行、单位成本与估算分离**：满足 — 三份契约均已在真实切片实测（`evidence/d0/baseline-gates.txt`、`evidence/d0/baseline-tri-target-slice.txt`、`evidence/d1/c02-regex-qualification.txt`），估算 `C = 4` 与硬预算（`0 美元`）清晰分离。
  4. **风险清单与首里程碑竖切**：满足 — `R-01..R-06` 均含明确消除方式与分支，`M-01` 为覆盖 `@focus` + `@editor` + 直接下游 `./src/widgets ./src/app` 的可运行三后端竖切片。
- **下一步**：进入 `实现中`，由主 agent 派发工作者执行 `M-01.1`。
