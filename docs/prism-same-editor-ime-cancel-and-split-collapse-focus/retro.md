# 运行记录：prism-same-editor-ime-cancel-and-split-collapse-focus

<!-- generated-by: orchestrated-task | template-sha256: b5f663485901 | generated-at: 2026-12-31 -->

> 本任务属于队列 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v10/prism-v10.md`。主 agent 在任何终止出口（状态头 status 为 已完成、停止尝试、不可实现 或 协议失败）写入终态总结并向用户报告之后、启动接力会话之前，必须先把 `docs/prism-same-editor-ime-cancel-and-split-collapse-focus/` 的终态记录提交落盘（执行 `git add -A docs/prism-same-editor-ime-cancel-and-split-collapse-focus && (git diff --cached --quiet || git commit -m "docs(prism-same-editor-ime-cancel-and-split-collapse-focus): record terminal status")` 并确认 `git status --porcelain` 为空；若本任务直接在 `main` 分支执行，紧接着执行 `git fetch origin && git merge --no-edit origin/main && git push origin main` 将该纯文档终态记录推送至远端，无需重跑 CI；若本任务在隔离 worktree 执行，仅当终态 status 为 `已完成` 时按第 6 条将终态记录合入并推送 `main`，当终态 status 为 `停止尝试`、`不可实现` 或 `协议失败` 时只执行 `git push -u origin prism-same-editor-ime-cancel-and-split-collapse-focus` 保留分支与 worktree 现场，严禁将未验收通过的分支推送至 `main`）。完成上述终态记录同步后，使用 `/Users/draco/Work/fluxionlab/prism/main/prompt/skill/new-antigravity-session.md` 中的方法启动一个新的 chat（执行 `bash /Users/draco/Work/fluxionlab/prism/main/prompt/skill/new_antigravity_session.sh -w /Users/draco/Work/fluxionlab/prism/main --model gemini-4-neon-high 'Please execute /Users/draco/Work/fluxionlab/prism/main/docs/prism-v10/prism-v10.md'`），只要启动并确认输出 conversationId 就可以结束，不要自己执行队列文档。主会话中断后恢复的主 agent 到终态时同样执行本条。

## d0 · 主 agent（立项与基线切片）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：完成任务文件生成（`template-sha256: b5f663485901`）、源码调研、立项期风险 `R-01` 实证退休（`@locus.SceneGraph::is_effectively_visible` 已公开、`src/app/session.mbt:394-396` 先建 `scene` 后建 `focus`、零上游框架需求）、全套基线切片运行与 7 部分设计文档撰写，初始化状态头并准备派发首次立项独立评审。
- **上一轮预期核对**：无（首次立项）。
- **本轮预期与预计投入**：预期独立评审 `d0` 核验四条件成立并判 `通过`（`status -> 实现中`，`next-step -> M-01 / Step 1`）；预计独立评审墙钟 2–4 分钟。
- **偏离说明**：无（在 Antigravity 内使用 `invoke_subagent` `TypeName: "self"`, `Model: "inherit"` 派发独立评审）。
- **证据位置**：`docs/prism-same-editor-ime-cancel-and-split-collapse-focus/evidence/d0/{baseline-env.txt,check-docs.log,check-rc-cleanup.log,moon-test-slice.log,native-hosts.log}`。
- **本轮用量**：无（执行环境未单独报告 token/费用）。
- **活动墙钟**：~4m（含 `test-native-hosts.sh` 162s 基线实测）。
- **下一步**：派发独立评审（首次立项的评审）。


## d0 · 独立评审（首次立项的评审）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`通过`（四项评审条件全部满足；0 条阻塞问题，记录 3 条非阻塞注意事项 `N-01`–`N-03`）。已将状态头置为 `status: 实现中`、`next-step: M-01 / Step 1`，写入批准快照 `evidence/snapshots/approved-d0` 与初始验收记录。
- **上一轮预期核对**：
  - 预期「独立评审 `d0` 核验四条件成立并判 `通过`（`status -> 实现中`，`next-step -> M-01 / Step 1`）」：**命中**（证据：`prism-same-editor-ime-cancel-and-split-collapse-focus-review.md` `d0` 结论段及 `evidence/snapshots/approved-d0`）。
- **本轮预期与预计投入**：
  - 预期 1：`M-01 / Step 1` 工作者交付 `REQ-02`、`REQ-03`、`REQ-04`（MoonBit 部分）及三后端新增回归，且 `native`/`js`/`wasm-gc` 三后端 `--deny-warn` 全绿（含 `subtree_shortcut_and_box_focus_test.mbt` 零改动全绿）。
  - 预期 2：`check-rc-cleanup.sh`（`violations=0 unknown=0`）、`check-docs.sh`、`moon fmt --check` 与 `.mbti` 同步零漂移全绿。
  - 预期 3：进度量 `pending_requirements(down)` 由 `5` 降至 `2`，`M-01` 一次性达成 `已完成`。
  - 预计投入：`M-01 / Step 1` 工作者墙钟 6–12 分钟，验收者墙钟 4–8 分钟。
- **偏离说明**：无。
- **证据位置**：`docs/prism-same-editor-ime-cancel-and-split-collapse-focus/prism-same-editor-ime-cancel-and-split-collapse-focus-review.md`、`docs/prism-same-editor-ime-cancel-and-split-collapse-focus/prism-same-editor-ime-cancel-and-split-collapse-focus-acceptance.md`、`docs/prism-same-editor-ime-cancel-and-split-collapse-focus/evidence/snapshots/approved-d0`。
- **本轮用量**：无（执行环境未单独报告 token/费用）。
- **活动墙钟**：~2m。
- **下一步**：主 agent 派发工作者执行 `M-01 / Step 1`。

## cycle-1 · 主 agent（派发 M-01 / Step 1 工作者）

- **模型与强度**：Gemini 4 Neon / High（派发工作者：Gemini 4 Neon / High）
- **结论**：独立评审 `d0` 判 `通过`（`status: 实现中`，`next-step: M-01 / Step 1`），核对状态头与验收记录一致，派发新工作者执行 `M-01 / Step 1`。
- **上一轮预期核对**：命中（独立评审 `d0` 一次通过，无阻塞项）。
- **派发交底（核实事实线索）**：
  - `src/focus/manager.mbt:208, 326, 350, 1005, 1357, 1393, 1583, 1985`（全 5 处 `entry.visible` 读取、`FocusManager::new`、`parent`、`reconcile_focus_after_attr_change`）；`src/focus/moon.pkg` 已导入 `fluxionlab/locus`；`.deps/locus/src/scene/pkg.generated.mbti:77` 公开 `SceneGraph::is_effectively_visible`。
  - `src/app/session.mbt:393-396`（`scene` 已在 `focus` 前构造）与 `1932-1960`（`AppSession::destroy_wire` 的 `self.core.editors` 循环）。
  - `src/widgets/split_pane.mbt:311-345, 456-515, 765-795, 1005-1070`；可参考评审备注 `N-01`（阶段 1 先刷新 `pane_{a,b}_visible` 至 `(prev_a || next_a, prev_b || next_b)` 防 `on_change` 重入读到旧快照）。
  - `src/app/facade.mbt:740-744, 940-1035`；可参考评审备注 `N-03`（在调用 `build_a(a_ctx)` / `build_b(b_ctx)` 前对 `a_ctx.parent_focus` / `b_ctx.parent_focus` 执行 `set_scene_node` 与初始 `set_visible`）。
  - `src/app/blueprint.mbt:3414-3450, 3710-3730, 4050-4145`（`ButtonBuilder` 与 `PointerEventKind::Up` `should_click` 分支）；`src/app/subtree_shortcut_and_box_focus_test.mbt` 必须零改动全绿。
  - 提交前须运行 `bash scripts/update-mbti.sh`（严禁裸跑 `moon info`）、`moon fmt ./src README.mbt.md src/guide.mbt.md`（严禁裸跑 `moon fmt`），并按 `M-01` 门禁全绿通过后标 `待审`、提交检查点推送至 `origin prism-same-editor-ime-cancel-and-split-collapse-focus`。
- **本轮预期与预计投入**：工作者在 6–12 分钟内完成 `M-01 / Step 1`，提交检查点与「工作者提案」，标 `M-01` 为 `待审`。
- **偏离说明**：无。
- **证据位置**：`docs/prism-same-editor-ime-cancel-and-split-collapse-focus/prism-same-editor-ime-cancel-and-split-collapse-focus-review.md`、`docs/prism-same-editor-ime-cancel-and-split-collapse-focus/prism-same-editor-ime-cancel-and-split-collapse-focus-acceptance.md`。
- **本轮用量**：无。
- **活动墙钟**：<1m。
- **下一步**：等待 `M-01 / Step 1` 工作者完成或提问。

## cycle-1 · 工作者（M-01 / Step 1）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：完成 `M-01 / Step 1` 实现与三后端新增回归，提交检查点 `df9ad9d403bcccc2366feaf7406d9edff64fe48a` 并推送至 `origin prism-same-editor-ime-cancel-and-split-collapse-focus`，写入「工作者提案」并将 `M-01` 标为 `待审`。
- **上一轮预期核对**：
  - 预期「工作者在 6–12 分钟内完成 `M-01 / Step 1`，提交检查点与『工作者提案』，标 `M-01` 为 `待审`」：**命中**（实际墙钟 ~7m，检查点 `df9ad9d`）。
- **本轮预期与预计投入**：交付独立验收者复验 `M-01`（预期验收者复验全部门禁全绿、进度量降至 `2` 并进入 `M-02 / Step 1`，预计验收墙钟 4–8 分钟）。
- **偏离说明**：无（采纳评审备注 `N-01`、`N-03`，并为 `SplitPane::apply_geometry` 增加了 `apply_gen` 重入代号守卫以防 `on_change` 重入覆写最终可见性）。
- **证据位置**：`docs/prism-same-editor-ime-cancel-and-split-collapse-focus/evidence/cycle-1/{moon-test-native.log,moon-test-js.log,moon-test-wasm-gc.log,check-rc-cleanup.log,check-docs.log}`、检查点提交 `df9ad9d403bcccc2366feaf7406d9edff64fe48a`。
- **本轮用量**：无（执行环境未单独报告 token/费用）。
- **活动墙钟**：~7m。
- **下一步**：主 agent 派发 `cycle-1` 验收者对 `M-01` 独立复验。

## cycle-1 · 主 agent（派发 cycle-1 独立验收者）

- **模型与强度**：Gemini 4 Neon / High（派发验收者：Gemini 4 Neon / High）
- **结论**：已核实 `M-01 / Step 1` 工作者留下检查点提交 `df9ad9d403bcccc2366feaf7406d9edff64fe48a`（已推送）与「工作者提案」，派发新验收者执行 `cycle-1` 独立复验。
- **上一轮预期核对**：命中（工作者在 ~7m 内完成 `M-01 / Step 1` 交付并标 `待审`）。
- **本轮预期与预计投入**：等待独立验收者对 `M-01 / Step 1` 给出结论；预计墙钟 4–8 分钟。
- **偏离说明**：无。
- **证据位置**：检查点 `df9ad9d403bcccc2366feaf7406d9edff64fe48a`、`docs/prism-same-editor-ime-cancel-and-split-collapse-focus/prism-same-editor-ime-cancel-and-split-collapse-focus-acceptance.md`。
- **本轮用量**：无。
- **活动墙钟**：<1m。
- **下一步**：等待 `cycle-1` 验收者结论。


## cycle-1 · 验收者（M-01 / Step 1 独立复验）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`接受`（`M-01` 标为 `已完成`，`milestones: 1/3`，`current-milestone: M-02`，`progress: pending_requirements(down): 5, 2`，`cycle: 1/3`，`next-step: M-02 / Step 1`）。
- **上一轮预期核对**：
  - 预期 1（`moon test --target native/js/wasm-gc --deny-warn src/focus src/widgets src/app` 全部通过，含新增回归及 `subtree_shortcut_and_box_focus_test.mbt` 零改动全绿）：**命中**（在检查点 `df9ad9d` 干净克隆上三后端均 `221/221` 零警告通过，`git diff 9a2109e..df9ad9d -- src/app/subtree_shortcut_and_box_focus_test.mbt` 为空；证据：`evidence/cycle-1/accept-moon-test-{native,js,wasm-gc}.log`）。
  - 预期 2（`check-rc-cleanup.sh --self-test && check-rc-cleanup.sh`、`check-docs.sh`、`moon fmt --check` 与 `update-mbti.sh` 零漂移全绿）：**命中**（`cases=24 negative_rejected=19 positive_passed=5`，`files=42 audited_structs=35 closure_enums=2 violations=0 unknown=0`，`docs=5 links=86 canonical_urls=7 scanned_files=201 root_pub=1 app_leaks=0`，`moon fmt --check` 退出 `0`，`update-mbti.sh` 后 `.mbti` 零漂移且工作树干净；证据：`evidence/cycle-1/accept-check-rc-cleanup.log`、`evidence/cycle-1/accept-check-docs.log`）。
  - 预期 3（进度量 `pending_requirements(down)` 从 `5` 降至 `2`，`M-01` 达成 `已完成`）：**命中**（`REQ-02`、`REQ-03`、`REQ-04` MoonBit 部分经干净克隆独立复验与源码对抗审查均成立，无阻塞缺陷，`.deps/*` 零污染，零私有路径/下游业务词泄漏）。
  - 投入核对：工作者 ~7m（预计 6–12m）、验收者 ~3m（预计 4–8m），符合预期。
- **本轮预期与预计投入**（下一圈 `M-02 / Step 1`）：
  - 预期 1：`PRISM_C11=required PRISM_MACOS=required bash scripts/test-native-hosts.sh` 在干净克隆上退出 `0`（`moonbit_init=1 exported=59/59`、`C11_ROUNDTRIP_PASS`、`MACOS_HOST_PASS` 测试数 `>= 125` 严格零泄漏、`WINDOWS_STATIC_OK`）。
  - 预期 2：`bash scripts/ci.sh` 在干净克隆上退出 `0`（含三后端单测、`check-docs.sh`、`check-rc-cleanup.sh` `violations=0 unknown=0`、`test-external-app.sh` 与只读上游零污染）。
  - 预期 3：进度量 `pending_requirements(down)` 由 `2` 降至 `1`，`M-02` 达成 `已完成`。
  - 预计投入：工作者墙钟 8–15 分钟，验收者墙钟 5–10 分钟。
- **偏离说明**：无（`M-01` 与 `M-02` 共用同一进度量 `pending_requirements(down)`，按连续口径以 `progress append 2` 记录而非重复 `progress redefine`）。
- **证据位置**：`docs/prism-same-editor-ime-cancel-and-split-collapse-focus/evidence/cycle-1/{accept-moon-test-native.log,accept-moon-test-js.log,accept-moon-test-wasm-gc.log,accept-check-rc-cleanup.log,accept-check-docs.log}`、检查点 `df9ad9d403bcccc2366feaf7406d9edff64fe48a`。
- **本轮用量**：无（执行环境未单独报告 token/费用）。
- **活动墙钟**：~3m。
- **下一步**：主 agent 派发工作者执行 `M-02 / Step 1`。

## cycle-2 · 主 agent（派发 M-02 / Step 1 工作者）

- **模型与强度**：Gemini 4 Neon / High（派发工作者：Gemini 4 Neon / High）
- **结论**：`cycle-1` 独立验收判 `接受`（`M-01` 达成 `已完成`，进度 `5 -> 2`，`next-step: M-02 / Step 1`）；核对状态头与验收记录一致，派发新工作者执行 `M-02 / Step 1`。
- **上一轮预期核对**：命中（`cycle-1` 验收一次通过，墙钟 ~3.5m）。
- **派发交底（核实事实线索）**：
  - macOS 实现：`platforms/macos/prism_macos_host.m:2029-2140`（`setMarkedText:`/`insertText:`/`unmarkText` 回调入口）、`6812-6826`（`macos_try_focus_native_slot`，对照 `5427-5439` `macos_slot_has_active_external_view` 补齐 `|| [rec.externalView isHidden]`）、`7739-7810`（`macos_sync_editor_focus_state`）、`1207, 1448, 7806, 9311, 9359`（全部 5 处 `macos_sync_editor_focus_state` 调用点）；`platforms/shared/prism_wire.h:55-59`（5 个 `PRISM_EVENT_TAG_IME_*` 标签）。
  - macOS 测试：`platforms/macos/test_macos_host.m:18231-18260`（`run_m02_1_req05_dual_keyless_editors_ime_discard_body` Step 5b–6 须同步更新：先保留非组字态同框点击断言 `== 1`，再测活跃组字态 `"ni"` 同框点击触发 `+1` 至 `2`，随后 Step 6 `1 -> 0` 失焦增至 `3`、`0 -> 1` 聚焦 Editor B 保持 `3`）；并新增同聚焦编辑器正向/OS IME 正常提交与直接线事件防误触发回归及 `macos_try_focus_native_slot` 隐藏 `externalView` 防御用例。
  - Windows 实现：`platforms/windows/prism_windows_host.cpp:120`（`ime_composing`）、`1613-1720`（`WM_IME_STARTCOMPOSITION`/`WM_IME_COMPOSITION`/`WM_IME_ENDCOMPOSITION`）、`2518-2615`（`win_reset_focused_editor_tracking`、`win_cancel_os_ime_composition`、`win_apply_focused_editor_state`）、`6614-6660`（`win_sync_post_dispatch_state`）、`7411-7520`（`prism_windows_host_dispatch_event[_only]`）；同时参考评审备注 `N-02`（在 `WM_IME_ENDCOMPOSITION` 与 `win_sync_ime_context` `!has_focused_editor` 路径对称清零 `host->ime_marked_active`），使用局部 RAII 守卫维护 `in_os_ime_message` 防早退漏减，确保 MSVC `-std:c++17 -W4 -WX` 零告警。
  - Windows 测试：`platforms/windows/test_windows_host.cpp:12750-12910`（参考既有 `test_m02_1_req05_windows_dual_keyless_editors_direct_click_ime_cancel` 结构新增双模式同编辑器正向与 `GCS_RESULTSTR` / `GCS_RESULTSTR | GCS_COMPSTR` / `WM_IME_STARTCOMPOSITION` 穿插 `WM_MOUSEMOVE` + `render_frame` 负向防误触发回归）。
  - 验证日志放 `docs/prism-same-editor-ime-cancel-and-split-collapse-focus/evidence/cycle-2/`；完成后提交检查点并推送至 `origin prism-same-editor-ime-cancel-and-split-collapse-focus`，写入「工作者提案」与 `retro.md`。
- **本轮预期与预计投入**：工作者在 8–15 分钟内完成 `M-02 / Step 1`，跑通 `test-native-hosts.sh` 与 `ci.sh`，提交检查点与「工作者提案」，标 `M-02` 为 `待审`。
- **偏离说明**：无。
- **证据位置**：`docs/prism-same-editor-ime-cancel-and-split-collapse-focus/prism-same-editor-ime-cancel-and-split-collapse-focus-acceptance.md`。
- **本轮用量**：无。
- **活动墙钟**：<1m。
- **下一步**：等待 `M-02 / Step 1` 工作者完成或提问。

## cycle-2 · 工作者（M-02 / Step 1）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：完成 `M-02 / Step 1`（`REQ-01` macOS 与 Windows 同聚焦编辑器非 OS IME 断组字同步取消与防误触发、`REQ-04` macOS `macos_try_focus_native_slot` 隐藏 `externalView` 守卫及双端回归测试），提交检查点 `e552713047bb46285cd6c024a5ece93b59d5dcaf` 并推送至 `origin prism-same-editor-ime-cancel-and-split-collapse-focus`，写入「工作者提案」并将 `M-02` 标为 `待审`。
- **上一轮预期核对**：
  - 预期「工作者在 8–15 分钟内完成 `M-02 / Step 1`，跑通 `test-native-hosts.sh` 与 `ci.sh`，提交检查点与『工作者提案』，标 `M-02` 为 `待审`」：**命中**（实际墙钟 ~10m，检查点 `e552713`，`test-native-hosts.sh` 与 `ci.sh` 均一次退出 `0`）。
- **本轮预期与预计投入**：交付 `cycle-2` 独立验收者复验 `M-02`（预期验收者在干净克隆上复验 `test-native-hosts.sh` 与 `ci.sh` 全绿、进度量降至 `1` 并进入 `M-03 / Step 1`，预计验收墙钟 5–10 分钟）。
- **偏离说明**：无（采纳评审备注 `N-02`，在 Windows `WM_IME_ENDCOMPOSITION` 与 `win_sync_ime_context` `!has_focused_editor` 路径对称清零 `host->ime_marked_active`，并以文件作用域 RAII 守卫 `PrismWinOsImeMessageGuard` 维护 `in_os_ime_message`）。
- **证据位置**：`docs/prism-same-editor-ime-cancel-and-split-collapse-focus/evidence/cycle-2/{native-hosts.log,ci.log}`、检查点提交 `e552713047bb46285cd6c024a5ece93b59d5dcaf`。
- **本轮用量**：无（执行环境未单独报告 token/费用）。
- **活动墙钟**：~10m。
- **下一步**：主 agent 派发 `cycle-2` 验收者对 `M-02` 独立复验。

## cycle-2 · 主 agent（派发 cycle-2 独立验收者）

- **模型与强度**：Gemini 4 Neon / High（派发验收者：Gemini 4 Neon / High）
- **结论**：已核实 `M-02 / Step 1` 工作者留下检查点提交 `e552713047bb46285cd6c024a5ece93b59d5dcaf`（已推送）与「工作者提案」，派发新验收者执行 `cycle-2` 独立复验。
- **上一轮预期核对**：命中（工作者在 ~10m 内完成 `M-02 / Step 1` 交付并标 `待审`）。
- **本轮预期与预计投入**：等待独立验收者对 `M-02 / Step 1` 给出结论；预计墙钟 5–10 分钟（含 `test-native-hosts.sh`）。
- **偏离说明**：无。
- **证据位置**：检查点 `e552713047bb46285cd6c024a5ece93b59d5dcaf`、`docs/prism-same-editor-ime-cancel-and-split-collapse-focus/prism-same-editor-ime-cancel-and-split-collapse-focus-acceptance.md`。
- **本轮用量**：无。
- **活动墙钟**：<1m。
- **下一步**：等待 `cycle-2` 验收者结论。


## cycle-2 · 验收者（M-02 / Step 1 独立复验）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`接受`（`M-02` 标为 `已完成`，`milestones: 2/3`，`current-milestone: M-03`，`progress: pending_requirements(down): 5, 2, 1`，`cycle: 2/3`，`next-step: M-03 / Step 1`）。
- **上一轮预期核对**：
  - 预期 1（`PRISM_C11=required PRISM_MACOS=required bash scripts/test-native-hosts.sh` 在干净克隆退出 `0`，输出 `moonbit_init=1 exported=59/59`、`C11_ROUNDTRIP_PASS`、`MACOS_HOST_PASS` 测试数 `>= 125` 严格零泄漏、`WINDOWS_STATIC_OK`）：**命中**（在检查点 `e552713` 干净克隆上实测 `Archive symbol audit OK: moonbit_init=1 exported=59/59`、`C11_ROUNDTRIP_PASS tests=54`、`MACOS_HOST_PASS tests=125 active_sessions=0 active_windows=0 menu_live=0 a11y_live=0 ct_live=0 ct_retain_anomalies=0 image_live=0 video_slots_live=0 video_pools_live=0 video_buffers_live=0 runtime_clean=1`、含更新后的 `m02_1_req05` Step 5b–6 与新增 `req01_macos_same_editor_non_ime_cancel_and_no_misfire` / `req04_macos_try_focus_native_slot_hidden_external_view_guard`、`WINDOWS_STATIC_OK`、`EXTERNAL_APP_INTEGRATION_PASS`；证据：`evidence/cycle-2/accept-ci.log`）。
  - 预期 2（`bash scripts/ci.sh` 在干净克隆上退出 `0`，含三后端单测、`check-docs.sh`、`check-rc-cleanup.sh` `violations=0 unknown=0`、`test-external-app.sh` 与只读上游零污染）：**命中**（`DOCS_CHECK_PASS docs=5 links=86 canonical_urls=7 scanned_files=201 root_pub=1 app_leaks=0`、`RC_CLEANUP_SELF_TEST_PASS cases=24 negative_rejected=19 positive_passed=5`、`RC_CLEANUP_PASS files=42 audited_structs=35 closure_enums=2 violations=0 unknown=0`、`native 381/381`、`js 375/375`、`wasm-gc 375/375`、`.deps/*` 零污染；证据：`evidence/cycle-2/accept-ci.log`）。
  - 预期 3（进度量 `pending_requirements(down)` 由 `2` 降至 `1`，`M-02` 达成 `已完成`）：**命中**（代码对抗性审查核实 macOS `keyDown:`/`in_ime_keydown_dispatch`/`in_os_ime_client_callback`/`is_direct_ime_event`/全 5 处 `macos_sync_editor_focus_state`/`macos_try_focus_native_slot` 与 Windows `ime_marked_active`/`PrismWinOsImeMessageGuard`/`win_is_ime_event_tag`/`win_apply_focused_editor_state`/对称清零点/`m02_1_ime_switch_mock_ctx` `GCS_RESULTSTR` 支持及 `test_m02_1_req05_windows` 无冲突均严密无缺陷，零私有路径与下游词汇泄漏，`diff approved-d0` 无越界改动）。
  - 投入核对：工作者 ~10m（预计 8–15m）、验收者 ~4m（预计 5–10m），符合预期。
- **本轮预期与预计投入**（下一圈 `M-03 / Step 1`）：
  - 预期 1：`origin/main` 合入本任务分支，PR 经 GitHub Actions `ubuntu-latest`/`macos-latest`/`windows-latest` 三平台 CI 全绿（含 `test_windows_host.cpp` 新增回归），风险 `R-02` 退休（`risks: 2/2`）。
  - 预期 2：`origin/main` 最新提交的独立干净克隆通过 `ci.sh`（含 `PRISM_C11=required PRISM_MACOS=required`）、`check-docs.sh`、`check-rc-cleanup.sh`、`test-external-app.sh` 与 `verify-clean-clone.sh` 五道门禁，零警告、零泄漏、`.deps/*` 零污染。
  - 预期 3：进度量 `pending_requirements(down)` 由 `1` 降至 `0`，`M-03` 达成 `已完成`（`milestones: 3/3`），任务终态判定为 `已完成`。
  - 预计投入：工作者墙钟 12–20 分钟，验收者墙钟 6–12 分钟。
- **偏离说明**：无（`M-02` 与 `M-03` 共用 `pending_requirements(down)` 连续口径，以 `progress append 1` 记录；带 `PRISM_C11=required PRISM_MACOS=required` 在干净克隆执行单次完整 `scripts/ci.sh` 同时覆盖 `test-native-hosts.sh` 与全部门禁，避免同一圈重复运行完整测试道）。
- **证据位置**：`docs/prism-same-editor-ime-cancel-and-split-collapse-focus/evidence/cycle-2/accept-ci.log`、检查点 `e552713047bb46285cd6c024a5ece93b59d5dcaf`。
- **本轮用量**：无（执行环境未单独报告 token/费用）。
- **活动墙钟**：~4m。
- **下一步**：主 agent 派发工作者执行 `M-03 / Step 1`。

## cycle-3 · 主 agent（派发 M-03 / Step 1 工作者）

- **模型与强度**：Gemini 4 Neon / High（派发工作者：Gemini 4 Neon / High）
- **结论**：`cycle-2` 独立验收判 `接受`（`M-02` 达成 `已完成`，`milestones: 2/3`，进度 `2 -> 1`，`next-step: M-03 / Step 1`）；核对状态头与验收记录一致，派发新工作者执行 `M-03 / Step 1`。
- **上一轮预期核对**：命中（`cycle-2` 验收一次通过，墙钟 ~4.5m）。
- **派发交底（核实事实线索）**：
  - 当前分支 `prism-same-editor-ime-cancel-and-split-collapse-focus` 位于 `e552713047bb46285cd6c024a5ece93b59d5dcaf`（已推送至 `origin`）。
  - 执行顺序：① `git fetch origin && git merge --no-edit origin/main`（禁用 rebase；不要把未跟踪的 `docs/prism-same-editor-ime-cancel-and-split-collapse-focus/` 提交进代码 PR，终态流程文档由主 agent 在终态后统一落盘）；② 依次运行全套本地五道门禁（`bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`bash scripts/check-rc-cleanup.sh --self-test && bash scripts/check-rc-cleanup.sh`、`bash scripts/test-external-app.sh`、`bash scripts/verify-clean-clone.sh`）并保存日志至 `docs/prism-same-editor-ime-cancel-and-split-collapse-focus/evidence/cycle-3/`；③ 推送分支 `git push -u origin prism-same-editor-ime-cancel-and-split-collapse-focus`，创建 PR `gh pr create --base main --head prism-same-editor-ime-cancel-and-split-collapse-focus --fill`（若已存在则 `gh pr ready`）；④ 严格按安全轮询命令等待检查注册：`until [ "$(gh pr checks prism-same-editor-ime-cancel-and-split-collapse-focus --json name --jq 'length' 2>/dev/null || echo 0)" -gt 0 ]; do sleep 3; done`，再执行 `gh pr checks prism-same-editor-ime-cancel-and-split-collapse-focus --watch` 确认 `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台全绿（若 `windows-latest` 报编译告警或断言失败，当步修复提交并重跑全套五道门禁与三平台 CI 至全绿，并保存 PR/CI 运行记录及 `windows-latest` 关键日志到 `evidence/cycle-3/`）；⑤ 三平台全绿后执行 `gh pr merge prism-same-editor-ime-cancel-and-split-collapse-focus --merge`（严禁传 `--delete-branch`），再 `git fetch origin` 核实 `origin/main` 已包含合并提交。
  - 完成后标 `M-03` 为 `待审`，写入「工作者提案」与 `retro.md`。
- **本轮预期与预计投入**：工作者在 12–20 分钟内通过本地五道门禁与 GitHub Actions 三平台 CI 全绿、退休 `R-02` 并完成 PR 合入 `main`。
- **偏离说明**：无。
- **证据位置**：`docs/prism-same-editor-ime-cancel-and-split-collapse-focus/prism-same-editor-ime-cancel-and-split-collapse-focus-acceptance.md`。
- **本轮用量**：无。
- **活动墙钟**：<1m。
- **下一步**：等待 `M-03 / Step 1` 工作者完成或提问。

## cycle-3 · 工作者（M-03 / Step 1）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：完成 `M-03 / Step 1`——`origin/main` 同步（无冲突）、本地全套五道门禁零警告通过、创建 PR `#28`（`https://github.com/fluxionlab/prism/pull/28`）、GitHub Actions Run `52972578814` 三平台（`ubuntu-latest`、`macos-latest`、`windows-latest`）一次全绿（含 `windows-latest` MSVC `-std:c++17 -MT -W4 -WX` 零警告及 `WINDOWS_HOST_PASS tests=91` / `req01_windows_same_editor_non_ime_cancel_and_no_misfire` 通过），并执行 `gh pr merge --merge` 合入 `origin/main`（合并提交 `154b14772d293501b7b36e7b2c615a2c3ef53531`，`.deps/*` 零污染）；标 `M-03` 为 `待审` 并写入「工作者提案」。
- **上一轮预期核对**：
  - 预期「工作者在 12–20 分钟内通过本地五道门禁与 GitHub Actions 三平台 CI 全绿、退休 `R-02` 并完成 PR 合入 `main`」：**结果命中，墙钟略超预计**（实际活动墙钟 ~26m，其中本地五道门禁 ~8m、远端 GitHub Actions `macos-latest` 排队与运行 ~16m；全套门禁与三平台 CI 一次全绿并合入 `origin/main` `154b147`；证据：`evidence/cycle-3/{ci.log,check-docs.log,check-rc-cleanup.log,test-external-app.log,verify-clean-clone.log,pr-checks.json,pr-merged.json,windows-latest-excerpt.log}`）。
- **本轮预期与预计投入**：交付 `cycle-3` 独立验收者在 `origin/main`（`154b14772d293501b7b36e7b2c615a2c3ef53531`）干净克隆上完成 `M-03` 与终态核验（预期验收者复验全套门禁与三平台 CI 记录通过、退休 `R-02`、进度量降至 `0` 并判定任务 `已完成`，预计验收墙钟 6–12 分钟）。
- **偏离说明**：无。
- **证据位置**：`docs/prism-same-editor-ime-cancel-and-split-collapse-focus/evidence/cycle-3/{ci.log,check-docs.log,check-rc-cleanup.log,test-external-app.log,verify-clean-clone.log,pr-checks.json,pr-checks-final.txt,pr-merged.json,windows-latest-excerpt.log}`、PR `#28`（`https://github.com/fluxionlab/prism/pull/28`）、`origin/main` 合并提交 `154b14772d293501b7b36e7b2c615a2c3ef53531`。
- **本轮用量**：无（执行环境未单独报告 token/费用）。
- **活动墙钟**：~26m。
- **下一步**：主 agent 派发 `cycle-3` 独立验收者在 `origin/main` 干净克隆上复验 `M-03` 并做终态判定。

## cycle-3 · 主 agent（派发 cycle-3 独立验收者）

- **模型与强度**：Gemini 4 Neon / High（派发验收者：Gemini 4 Neon / High）
- **结论**：已核实 `M-03 / Step 1` 工作者完成 PR `#28` 合并至 `origin/main`（`154b14772d293501b7b36e7b2c615a2c3ef53531`）与「工作者提案」，派发新验收者执行 `cycle-3` 独立最终复验（在 `origin/main` 干净克隆上核验该里程碑及三平台 CI 运行记录）。
- **上一轮预期核对**：命中（工作者在 ~26m 内通过本地五道门禁、三平台 CI 全绿并完成合入 `main`，标 `M-03` 为 `待审`）。
- **本轮预期与预计投入**：等待独立验收者对 `M-03` 与全量终态核验给出结论；预计墙钟 6–12 分钟。
- **偏离说明**：无。
- **证据位置**：`origin/main` `154b14772d293501b7b36e7b2c615a2c3ef53531`、PR `#28`、`docs/prism-same-editor-ime-cancel-and-split-collapse-focus/evidence/cycle-3/`。
- **本轮用量**：无。
- **活动墙钟**：<1m。
- **下一步**：等待 `cycle-3` 验收者结论。

## cycle-3 · 验收者（M-03 / Step 1 及最终终态独立复验）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`已完成`（`M-03` 标为 `已完成`，`milestones: 3/3`，`risks: 2/2`（退休 `R-02`），`progress: pending_requirements(down): 5, 2, 1, 0`，`cycle: 3/3`，`status: 已完成`，`next-step: 无（任务已完成）`）。
- **上一轮预期核对**：
  - 预期 1（`origin/main` 包含本任务全量 4 项热修合入提交，PR 三平台 GitHub Actions CI `ubuntu-latest`/`macos-latest`/`windows-latest` 全绿且含 `test_windows_host.cpp` 新增 `test_req01_windows_same_editor_non_ime_cancel_and_no_misfire`，退休风险 `R-02`）：**命中**（独立直查 `gh pr view 28` 与 `gh run view 52972578814` 三平台原始作业日志确认：`PR #28` 已合入 `origin/main` `154b14772d293501b7b36e7b2c615a2c3ef53531`，`git diff e552713..origin/main` 为空；`ubuntu-latest` job `164011905679`、`macos-latest` job `164011905498`、`windows-latest` job `164011905264` 全部 `SUCCESS`，其中 `windows-latest` 实测 `WINDOWS_HOST_PASS tests=91` 含 `[ok] req01_windows_same_editor_non_ime_cancel_and_no_misfire (sync+vsync pos=2 interleave=0 result=0 clause=0 wire=0 leaks=0)` 及 `runtime_clean=1`；风险 `R-02` 退休）。
  - 预期 2（`origin/main` 最新提交独立干净克隆通过 `ci.sh`（带 `PRISM_C11=required PRISM_MACOS=required`）、`check-docs.sh`、`check-rc-cleanup.sh`、`test-external-app.sh` 与 `verify-clean-clone.sh`，零警告、零泄漏、`.deps/*` 零污染）：**命中**（在 `origin/main` `154b14772d293501b7b36e7b2c615a2c3ef53531` 的临时干净克隆上独立执行 `PRISM_C11=required PRISM_MACOS=required bash scripts/verify-clean-clone.sh` 一次退出 `0`，完整覆盖上述五道门禁：`DOCS_CHECK_PASS docs=5 links=86 canonical_urls=7 scanned_files=201 root_pub=1 app_leaks=0`、`RC_CLEANUP_SELF_TEST_PASS cases=24 negative_rejected=19 positive_passed=5`、`RC_CLEANUP_PASS files=42 audited_structs=35 closure_enums=2 violations=0 unknown=0`、`native 381/381`、`js 375/375`、`wasm-gc 375/375`、`moonbit_init=1 exported=59/59`、`C11_ROUNDTRIP_PASS tests=54`、`MACOS_HOST_PASS tests=125` 严格零泄漏、`WINDOWS_STATIC_OK`、`EXTERNAL_APP_INTEGRATION_PASS os=Darwin moonbit_init=1 exported=59/59 extra_exports=moonbit_init=1 exported=62/62`、`CUSTOM_ROOT_C11_PASS`、`CUSTOM_ROOT_MACOS_PASS`、`CLEAN_CLONE_VERIFY_PASS`，`.deps/{delta,layout,locus,headless}` 零污染；证据：`evidence/cycle-3/verifier-origin-main-clean-clone.log`）。
  - 预期 3（进度量 `pending_requirements(down)` 由 `1` 降至 `0`，`M-03` 达成 `已完成`，最终核验全绿，任务结论为 `已完成`）：**命中**（同时完成 `diff approved-d0` 核对仅含合法状态头推进，以及 `9a2109e..origin/main` 全量 17 文件生产代码对抗性复核，确认 `REQ-01`–`REQ-05`、`D-01`–`D-06` 与 `C-01`–`C-03` 全部成立且零业务词/私有路径泄漏、`subtree_shortcut_and_box_focus_test.mbt` 零改动）。
  - 投入核对：工作者 ~26m（预计 12–20m，因远端 GitHub Actions `macos-latest` 排队与执行约 16m 略超预期，一次全绿）；验收者 ~5m（预计 6–12m，低于预计且全部预期命中）。
- **本轮预期与预计投入**：无（任务终态 `已完成`，交由主 agent 补充终态总结、落盘推送流程文档并执行队列接力）。
- **偏离说明**：无（在 `origin/main` 独立干净克隆上直接执行带 `PRISM_C11=required PRISM_MACOS=required` 的 `scripts/verify-clean-clone.sh`，单次覆盖 `ensure-deps.sh`、`check-docs.sh`、`check-rc-cleanup.sh`、`ci.sh`、`test-native-hosts.sh`、`test-external-app.sh` 与自定义根发布构建实测，满足「同一圈完整核验只运行一次」且不漏任一道门禁）。
- **证据位置**：`docs/prism-same-editor-ime-cancel-and-split-collapse-focus/evidence/cycle-3/verifier-origin-main-clean-clone.log`、PR `#28`（`https://github.com/fluxionlab/prism/pull/28`）、GitHub Actions Run `52972578814`、`origin/main` `154b14772d293501b7b36e7b2c615a2c3ef53531`。
- **本轮用量**：无（执行环境未单独报告 token/费用）。
- **活动墙钟**：~5m。
- **下一步**：主 agent 补充终态总结、提交落盘终态文档并按任务规范合入推送 `main` 后触发队列接力。

## 终态总结（主 agent）

- **终止状态与原因**：`已完成`——全部 3 条核心目标、5 条编号要求（`REQ-01`–`REQ-05`）、3 份验收契约（`C-01`–`C-03`）、2 条风险（`R-01`、`R-02`）与 3 个里程碑（`M-01`–`M-03`）均经独立验收者在干净克隆上复验通过，PR `#28`（`https://github.com/fluxionlab/prism/pull/28`）已通过 GitHub Actions 三平台 CI（Run `52972578814`：`ubuntu-latest`、`macos-latest`、`windows-latest` 全绿）并合入 `origin/main`（合并提交 `154b14772d293501b7b36e7b2c615a2c3ef53531`）。
- **立项轮数、圈数与各里程碑最终状态**：
  - 立项轮数：`design-round = 0/3`（首次立项一次通过）。
  - 执行圈数：`cycle = 3/3`（实测与立项估算 `C = 3` 完全一致）。
  - 里程碑最终状态：`M-01` `已完成`（`cycle-1`）、`M-02` `已完成`（`cycle-2`）、`M-03` `已完成`（`cycle-3`），共 `3/3`；风险 `R-01`（`d0` 退休）、`R-02`（`cycle-3` 退休），共 `2/2`。
- **预期核对的命中情况**：
  - `d0`（1/1 命中）、`cycle-1`（3/3 命中）、`cycle-2`（3/3 命中）、`cycle-3`（3/3 命中），全流程所有可二元判定预期 **10/10 命中**（仅 `M-03 / Step 1` 工作者墙钟因 GitHub Actions `macos-latest` 远端排队略超预估 26m vs 12–20m）。
- **评审账本统计**：阻塞问题 `0`、注意事项 `3`（`N-01`–`N-03`，均已在 `M-01`/`M-02` 采纳落地）、驳回 `0`、转换为风险 `0`。
- **再入次数与原因**：`reentries = 0`（无再设计，无运行期复评）。
- **实现缺陷与验证缺口统计**：实现缺陷 `0`、验证缺口 `0`；逃逸类别分布 `A=0, B=0, C=0`；无缺陷卡片，无须补救性结构性修改。
- **进度量完整序列**：`pending_requirements(down): 5, 2, 1, 0`（无换量）。
- **主干既有缺陷及登记**：无（范围外缺陷 `0` 条）。
- **编号要求取舍**：无任何取舍或降级裁剪，`REQ-01`–`REQ-05` 全部按 Task 原文 100% 兑现（证据：`evidence/cycle-1/*`、`evidence/cycle-2/accept-ci.log`、`evidence/cycle-3/*`）。
- **各角色用量合计与实测单位成本**：
  - 模型：全部四角色均使用 `Gemini 4 Neon / High`（付费外部验证 `$0` / 硬预算 `$0`；执行环境未单独报告 token/费用）。
  - 主 agent：总活动墙钟 ~7m（立项含 162s 基线实测 ~4m + 各轮派发/收口 ~3m）。
  - 独立评审：1 次（首次立项 `d0`），总墙钟 ~2m；运行期复评次数与圈数之比 `0/3 = 0.00`。
  - 工作者：3 步（`M-01` ~7m、`M-02` ~10m、`M-03` ~26m 含远端三平台 CI 等待），总墙钟 ~43m，均值 **~14.3m/步**（不含远端 CI 等待均值 ~8.5m/步）。
  - 验收者：3 圈（`cycle-1` ~3m、`cycle-2` ~4m、`cycle-3` ~5m），总墙钟 ~12m，均值 **~4.0m/圈**。
- **人工介入次数**：`0` 次（全程无人值守闭环）。
- **对协议的改进建议**：
  1. 跨平台合入步（如 `M-03`）的预计投入应将「本地五道门禁时间」与「远端 GitHub Actions 排队/运行时间」分开估算，避免因远端 macOS/Windows runner 排队波动导致墙钟预估偏紧（证据：`cycle-3` 工作者本地 8m + 远端 CI 16m = 26m vs 估算 12–20m）。
  2. `scripts/verify-clean-clone.sh` 在 `cycle-3` 独立验收中单次即可覆盖 `ensure-deps`、`check-docs`、`check-rc-cleanup`、`ci.sh`、`test-native-hosts`、`test-external-app` 与自定义根验证，后续 `prism` 终圈验收可直接作为统一单次核验入口以减少重复耗时（证据：`evidence/cycle-3/verifier-origin-main-clean-clone.log` 耗时 `3m25s` 全覆盖）。
