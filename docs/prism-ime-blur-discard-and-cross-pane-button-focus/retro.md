# 运行记录：prism-ime-blur-discard-and-cross-pane-button-focus

<!-- generated-by: orchestrated-task | template-sha256: b5f663485901 | generated-at: 2026-12-31 -->

本任务属于队列 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v9/prism-v9.md`。主 agent 在任何终止出口（状态头 status 为 已完成、停止尝试、不可实现 或 协议失败）写入终态总结并向用户报告之后、启动接力会话之前，必须先把 `docs/prism-ime-blur-discard-and-cross-pane-button-focus/` 的终态记录提交落盘（执行 `git add -A docs/prism-ime-blur-discard-and-cross-pane-button-focus && (git diff --cached --quiet || git commit -m "docs(prism-ime-blur-discard-and-cross-pane-button-focus): record terminal status")` 并确认 `git status --porcelain` 为空；若本任务直接在 `main` 分支执行，紧接着执行 `git fetch origin && git merge --no-edit origin/main && git push origin main` 将该纯文档终态记录推送至远端，无需重跑 CI；若本任务在隔离 worktree 执行，仅当终态 status 为 `已完成` 时按第 6 条将终态记录合入并推送 `main`，当终态 status 为 `停止尝试`、`不可实现` 或 `协议失败` 时只执行 `git push -u origin prism-ime-blur-discard-and-cross-pane-button-focus` 保留分支与 worktree 现场，严禁将未验收通过的分支推送至 `main`）。完成上述终态记录同步后，使用 `/Users/draco/Work/fluxionlab/prism/main/prompt/skill/new-antigravity-session.md` 中的方法启动一个新的 chat（执行 `bash /Users/draco/Work/fluxionlab/prism/main/prompt/skill/new_antigravity_session.sh -w /Users/draco/Work/fluxionlab/prism/main --model gemini-4-neon-high 'Please execute /Users/draco/Work/fluxionlab/prism/main/docs/prism-v9/prism-v9.md'`），只要启动并确认输出 conversationId 就可以结束，不要自己执行队列文档。主会话中断后恢复的主 agent 到终态时同样执行本条。

## 执行环境说明

- 执行环境：Antigravity，隔离 worktree `/Users/draco/Work/fluxionlab/prism/prism-ime-blur-discard-and-cross-pane-button-focus`（分支 `prism-ime-blur-discard-and-cross-pane-button-focus`）。
- 子角色派发：使用 `invoke_subagent(TypeName="self", Model="inherit")` 继承 `Gemini 4 Neon (High)`，同一步续用与双工问答使用 `send_message`。执行环境不直接上报子 agent token 费用时用量记「无」。

---

## [2026-12-31] 立项 d=0 — 主 agent

- **轮次与角色**：立项 `d=0` / 主 agent
- **模型与强度**：Gemini 4 Neon / High
- **结论**：完成任务文件生成、基线源码核实（确认零上游框架修改需求）、三份验收契约在真实切片上的基线运行与计数测量，并完成七部分设计文档编写；`R-02` 通过源码全量普查在立项期退休；准备派发首次立项独立评审。
- **上一轮预期核对**：首次立项，无上一轮预期。
- **本轮预期与预计投入**：
  1. 独立评审验证四项评审条件（无未反驳阻塞问题、3 份契约字段完整且残余容忍为 0、均有真实切片计数与单位成本、风险消除方式清晰且 `M-01` 为竖切片）后给出 `通过` 结论；
  2. 独立评审生成 `approved-d0` 快照并将 `next-step` 设为 `M-01.1`。
  - 预计投入：独立评审 1 次，约 3–5 分钟。
- **偏离说明**：无。
- **证据位置**：
  - 任务文件：`docs/prism-ime-blur-discard-and-cross-pane-button-focus/prism-ime-blur-discard-and-cross-pane-button-focus-task.md`
  - 设计文档：`docs/prism-ime-blur-discard-and-cross-pane-button-focus/prism-ime-blur-discard-and-cross-pane-button-focus.md`
  - 基线切片日志：`docs/prism-ime-blur-discard-and-cross-pane-button-focus/evidence/d0/{check-docs.log,check-rc-cleanup.log,moon-test-app.log,test-native-hosts.log}`
- **本轮用量**：无（执行环境未上报 token/费用）
- **活动墙钟**：约 6 分钟（含 162s `test-native-hosts.sh` 与 9.8s `moon test ./src/app` 实测）
- **下一步**：派发独立评审（进入方式：首次立项的评审）。

## [2026-12-31] 首次立项评审（d=0） — 独立评审

- **轮次与角色**：立项 `d=0` / 独立评审
- **模型与强度**：Gemini 4 Neon / High
- **结论**：`通过`（`blocking: 0`，`note: 2` 为 `N-01`/`N-02`）。已置 `status: 实现中`、`next-step: M-01.1`，生成 `evidence/snapshots/approved-d0/` 快照，并在验收记录写入 `M-01.1` 的不变量、预期与预计投入。
- **上一轮预期核对**：
  1. 「独立评审验证四项评审条件后给出 `通过` 结论」——**命中**（证据：`prism-ime-blur-discard-and-cross-pane-button-focus-review.md` `d=0` 评审结论与独立源码/日志核验）；
  2. 「独立评审生成 `approved-d0` 快照并将 `next-step` 设为 `M-01.1`」——**命中**（证据：`evidence/snapshots/approved-d0/` 与设计文档状态头）。
- **本轮预期与预计投入**：
  1. `M-01.1` 工作者完成 `REQ-02`、`REQ-03`、`REQ-04`、`REQ-05` 同构半部实现与正反向回归单测，`m01_remaining_items` 由 `4` 降至 `0`，`native`/`js`/`wasm-gc` 三后端测试与 `check-docs.sh`/`check-rc-cleanup.sh` 全绿；
  2. 验收者在干净克隆上复验通过并将 `M-01` 标为 `已完成`。
  - 预计投入：工作者 1 步约 `5–15 min`，验收者 1 圈约 `3–8 min`。
- **偏离说明**：无。
- **证据位置**：
  - 评审账本：`docs/prism-ime-blur-discard-and-cross-pane-button-focus/prism-ime-blur-discard-and-cross-pane-button-focus-review.md`
  - 批准快照：`docs/prism-ime-blur-discard-and-cross-pane-button-focus/evidence/snapshots/approved-d0/`
  - 验收记录：`docs/prism-ime-blur-discard-and-cross-pane-button-focus/prism-ime-blur-discard-and-cross-pane-button-focus-acceptance.md`
- **本轮用量**：无（执行环境未上报 token/费用）
- **活动墙钟**：约 3 分钟
- **下一步**：主 agent 派发 `M-01.1` 工作者。

---

## [2026-12-31] 派发 M-01.1 — 主 agent

- **轮次与角色**：`cycle 1` 派发前 / 主 agent
- **模型与强度**：Gemini 4 Neon / High（派发工作者：Gemini 4 Neon / High via `invoke_subagent(TypeName="self", Model="inherit")`）
- **结论**：收到独立评审 `d=0` 结论 `通过`（`blocking=0`、`note=2`、`approved-d0` 已落盘、`next-step: M-01.1`），按状态头派发 `M-01.1` 工作者执行同构竖切实现与三后端验证。
- **交底的核实源码线索**：
  - `REQ-02`：`src/app/blueprint.mbt:2803-2836`（`BoxBuilder::focusable(true)` 冒泡 `PointerDown` 监听器），既有测试在 `src/app/subtree_shortcut_and_box_focus_test.mbt`；
  - `REQ-03`：`src/app/blueprint.mbt:122-140,388-525`（`RegisteredEditor.last_ime_on_input_echo`、`sync_editor_internal_text_changes`、`with_editor_user_edit`）、`src/app/facade.mbt:1130-1180`（`MountedTextEditor::bind_value`）、`src/app/session.mbt` 8 处 `scheduler.flush()`（`#L536,1036,1059,1116,1148,1179,1227,1872`），既有测试在 `src/app/ime_bound_value_echo_guard_test.mbt` 与 `src/app/ime_bound_value_echo_guard_wbtest.mbt`（白盒测试需同步更新为 flush 前/后双断言）；
  - `REQ-04`：`src/app/blueprint.mbt:158-163,1059-1135`（`RegisteredVirtualSync`、`AppCore::is_passive_scroll_root_scene`、`AppCore::register_virtual_container`）及 `src/app/facade.mbt:1615,1685,1749`（三处 `register_virtual_container` 挂载点）；
  - `REQ-05`（同构半部）：`src/app/session.mbt:2595-2610`（`AppSession::query_interaction_state`），既有测试在 `src/app/box_a11y_focus_and_editor_key_test.mbt`；
  - 格式化参考 `N-02`：使用 `moon fmt --check ./src README.mbt.md src/guide.mbt.md` 与 `scripts/ci.sh` 对齐；检查点提交后推送至 `origin prism-ime-blur-discard-and-cross-pane-button-focus`（不要改动 `main`）。
- **本轮用量**：无
- **活动墙钟**：< 1 分钟
- **下一步**：等待 `M-01.1` 工作者完成实现、提交检查点、更新验收记录「工作者提案」与 `retro.md` 后返回。

## [2026-12-31] cycle 1（M-01.1） — 工作者

- **轮次与角色**：`cycle 1` / 工作者（`M-01.1`）
- **模型与强度**：Gemini 4 Neon / High
- **结论**：完成 `M-01.1` 全部 4 项同构修改（`REQ-02`、`REQ-03`、`REQ-04`、`REQ-05` 同构半部）与正反向/白盒回归单测，完成修复前 5/5 精准红对照与修复后 `M-01` 全套验收命令验证，提交并推送检查点 `3b2feaa25bf686273ca2c93dcce4718b1bdb9142`，将设计文档 `M-01` 标为 `待审`，并在验收记录写入客观「工作者提案」。
- **上一轮预期核对**：本轮为工作者执行步，预期核对由验收者独立作出。
- **本轮预期与预计投入**：由验收者独立核验 `M-01` 并写出下一圈预期。
- **偏离说明**：无（并按 `N-02` 在 `moon fmt --check` 中同步纳入 `src/guide.mbt.md` 与 `scripts/ci.sh` 对齐，且额外运行了全 11 包 `moon test --target native` 确认 `373/373` 通过）。
- **证据位置**：
  - 检查点提交：`3b2feaa25bf686273ca2c93dcce4718b1bdb9142`（分支 `origin/prism-ime-blur-discard-and-cross-pane-button-focus`）
  - 验证日志：`docs/prism-ime-blur-discard-and-cross-pane-button-focus/evidence/cycle-1/{pre-fix-red,fmt-check,update-mbti,check-docs,check-rc-cleanup,check-native,check-js,check-wasm-gc,test-app-native,test-app-js,test-app-wasm-gc,test-all-native}.log`
  - 工作者提案：`docs/prism-ime-blur-discard-and-cross-pane-button-focus/prism-ime-blur-discard-and-cross-pane-button-focus-acceptance.md`
- **本轮用量**：无（执行环境未上报 token/费用）
- **活动墙钟**：约 8 分钟
- **下一步**：交付主 agent 派发 `cycle 1` 验收者核验 `M-01`。

---

## [2026-12-31] 派发 cycle 1 验收者 — 主 agent

- **轮次与角色**：`cycle 1` 验收派发 / 主 agent
- **模型与强度**：Gemini 4 Neon / High（派发验收者：Gemini 4 Neon / High via `invoke_subagent(TypeName="self", Model="inherit")`）
- **结论**：核实 `M-01.1` 工作者已留下检查点提交 `3b2feaa25bf686273ca2c93dcce4718b1bdb9142`（已推送至 `origin prism-ime-blur-discard-and-cross-pane-button-focus`）、`M-01` 标为 `待审` 与客观「工作者提案」；现新起 `cycle 1` 验收者进行干净克隆独立复验。
- **本轮用量**：无
- **活动墙钟**：< 1 分钟
- **下一步**：等待 `cycle 1` 验收者返回结论并按结论推进。

## [2026-12-31] cycle 1 验收（M-01.1） — 验收者

- **轮次与角色**：`cycle 1` / 验收者
- **模型与强度**：Gemini 4 Neon / High
- **结论**：`不接受`（`M-01` 恢复为 `开放`，`next-step` 保持 `M-01.1`）。干净克隆全套 `M-01` 门禁及 `REQ-02`/`REQ-04`/`REQ-05` 同构半部均独立复验通过，但对抗性审查在 `REQ-03` VSync 同帧合并多拍路径上检出 1 项范围内阻塞实现缺陷 `DEF-C1-01`；本步首次退回不触发复评，交由同一工作者局部返工。
- **上一轮预期核对**（对照 `d=0` 独立评审写下的 `cycle 1` 预期）：
  1. 「`M-01.1` 覆盖 `REQ-02`/`REQ-03`/`REQ-04`/`REQ-05` 同构半部的 4 组正反向回归单测及全部既有测试在三后端零警告全绿（`m01_remaining_items` 从 `4` 降至 `0`）」——**未命中**（既有与新增 151 项单测三后端全绿，但独立对抗测试在 `REQ-03` VSync 同帧合并路径上复现缺陷 `DEF-C1-01`，`m01_remaining_items` 实测剩余 `1`；证据：`evidence/cycle-1/acceptor-req03-vsync-repro.log`）；
  2. 「`check-docs.sh` 与 `check-rc-cleanup.sh` 零违规通过，`.mbti` 零漂移且四只读上游工作树干净」——**命中**（干净克隆实测 `DOCS_CHECK_PASS docs=5 links=86 canonical_urls=7 scanned_files=198 root_pub=1 app_leaks=0`，`RC_CLEANUP_SELF_TEST_PASS cases=24 negative_rejected=19 positive_passed=5`，`RC_CLEANUP_PASS files=42 audited_structs=35 closure_enums=2 violations=0 unknown=0`，`MBTI_ZERO_DRIFT_OK`，四只读上游 `dirty_lines=0`；证据：`evidence/cycle-1/acceptor-clean-clone.log`）；
  3. 「验收者在干净克隆上复验通过并将 `M-01` 标为 `已完成`」——**未命中**（因阻塞缺陷 `DEF-C1-01` 判 `不接受`）。
- **设计差异核对**：`diff approved-d0` 仅将 `M-01` 状态由 `开放` 改为 `待审`，未越过冻结项，未删改必达条件与门禁。
- **本轮预期与预计投入**：
  1. `DEF-C1-01` 对应的 VSync 同帧合并多拍正反向回归单测及全套 `src/app` 单测在三后端零警告全绿（`m01_remaining_items` 由 `1` 降至 `0`）；
  2. `check-docs.sh`、`check-rc-cleanup.sh`、`.mbti` 零漂移与四只读上游零污染全部通过；
  3. 验收者在干净克隆上复验通过并将 `M-01` 标为 `已完成`。
  - 预计投入：工作者局部返工 1 步约 `3–8 min`，验收者局部续验 1 圈约 `2–5 min`。
- **偏离说明**：无。
- **缺陷检索记录**：
  - `VSync 同帧合并多拍 ImeSetMarkedText 覆写丢弃前拍已入队未消费的合法回声值，导致受控 max_len 截断取消组合破坏原文本与 Undo 栈 | REQ-03 / 核心目标 3 | 状态模型缺维度 · src/app | 两次 flush_scheduler() 之间经 dispatch_event_only 连续派发多拍组合输入，首拍改写绑定源排入 autorun、后拍截断写回同值 | DEF-C1-01（阻塞，未闭合） | docs/prism-ime-blur-discard-and-cross-pane-button-focus/evidence/cycle-1/acceptor-req03-vsync-repro.log`
- **证据位置**：
  - 干净克隆全量门禁复验日志：`docs/prism-ime-blur-discard-and-cross-pane-button-focus/evidence/cycle-1/acceptor-clean-clone.log`
  - `DEF-C1-01` 候选提交与基线双复现日志：`docs/prism-ime-blur-discard-and-cross-pane-button-focus/evidence/cycle-1/acceptor-req03-vsync-repro.log`
  - 验收记录：`docs/prism-ime-blur-discard-and-cross-pane-button-focus/prism-ime-blur-discard-and-cross-pane-button-focus-acceptance.md`
- **本轮用量**：无（执行环境未上报 token/费用）
- **活动墙钟**：约 4 分钟
- **下一步**：交主 agent 续用 `M-01.1` 工作者按验收记录局部返工闭合 `DEF-C1-01`。

---

## [2026-12-31] 续用 M-01.1 工作者局部返工（cycle 2）— 主 agent

- **轮次与角色**：`cycle 2` 返工派发 / 主 agent
- **模型与强度**：Gemini 4 Neon / High（续用工作者 `a26b1955-a9af-48ff-87bb-2d0687146e67`：Gemini 4 Neon / High）
- **结论**：收到 `cycle 1` 独立验收者结论 `不接受`（`REQ-02`/`REQ-04`/`REQ-05` 同构半部与全部 B 类门禁通过；检出 `DEF-C1-01`：`REQ-03` 在 VSync 事件合并同帧多拍 `dispatch_event_only` 下覆写 `last_ime_on_input_echo` 丢失前拍已写入绑定源且尚未被 `flush_scheduler()` 消费的合法回声）。按协议首次退回不触发复评，续用原 `M-01.1` 工作者仅就 `DEF-C1-01` 进行局部返工（第 1 次续用），保持已核验项零退化。
- **本轮用量**：无
- **活动墙钟**：< 1 分钟
- **下一步**：等待 `M-01.1` 工作者修复 `DEF-C1-01`、补充 VSync 同帧多拍正反向回归、更新证据 `evidence/cycle-2/`、提交新检查点、更新「工作者提案」与 `retro.md` 并重新将 `M-01` 标为 `待审`。

## [2026-12-31] cycle 2（M-01.1 局部返工） — 工作者

- **轮次与角色**：`cycle 2` / 工作者（`M-01.1` 局部返工，第 1 次续用）
- **模型与强度**：Gemini 4 Neon / High
- **结论**：闭合 `DEF-C1-01`（为 `ImeOnInputEcho` 补齐 `written_bound : String?` 状态维度并在 `AppCore::invoke_ime_on_input_with_echo` 中按 `prev_written_bound == pre_bound` 有条件继承同帧已写回绑定值，外部覆盖或 `flush_scheduler()` 立即失效），新增 VSync 同帧合并多拍正反向黑盒与白盒回归用例并完成修复前红对照（`Some(2) != None`）与修复后全套 `M-01` 门禁验证（三后端 `153/153`、全 11 包 `375/375`、`.mbti` 零漂移、`check-docs.sh` 与 `check-rc-cleanup.sh` 零违规、四只读上游零污染），已核验的 `REQ-02`/`REQ-04`/`REQ-05` 零改动；提交并推送检查点 `9d39a9f11fcf808cbb4e91983b155ba6e14a7d7c`，将设计文档 `M-01` 重新标为 `待审`，更新验收记录「工作者提案」。
- **上一轮预期核对**：本轮为工作者局部返工步，预期核对由验收者独立作出。
- **本轮预期与预计投入**：由验收者独立复验 `M-01` 并写出下一圈预期。
- **偏离说明**：无。
- **证据位置**：
  - 检查点提交：`9d39a9f11fcf808cbb4e91983b155ba6e14a7d7c`（分支 `origin/prism-ime-blur-discard-and-cross-pane-button-focus`）
  - 验证日志：`docs/prism-ime-blur-discard-and-cross-pane-button-focus/evidence/cycle-2/{pre-fix-red,fmt-check,update-mbti,check-docs,check-rc-cleanup,check-native,check-js,check-wasm-gc,test-app-native,test-app-js,test-app-wasm-gc,test-all-native}.log`
  - 工作者提案：`docs/prism-ime-blur-discard-and-cross-pane-button-focus/prism-ime-blur-discard-and-cross-pane-button-focus-acceptance.md`
- **本轮用量**：无（执行环境未上报 token/费用）
- **活动墙钟**：约 3 分钟
- **下一步**：交付主 agent 派发 `cycle 2` 验收者局部续验 `M-01`。

---

## [2026-12-31] 派发 cycle 2 验收者 — 主 agent

- **轮次与角色**：`cycle 2` 验收派发 / 主 agent
- **模型与强度**：Gemini 4 Neon / High（派发验收者：Gemini 4 Neon / High via `invoke_subagent(TypeName="self", Model="inherit")`）
- **结论**：核实 `M-01.1` 工作者已提交修复 `DEF-C1-01` 的检查点 `9d39a9f11fcf808cbb4e91983b155ba6e14a7d7c`（已推送至 `origin prism-ime-blur-discard-and-cross-pane-button-focus`）、重新将 `M-01` 标为 `待审` 并更新「工作者提案」；现新起 `cycle 2` 验收者在干净克隆上执行局部续验。
- **本轮用量**：无
- **活动墙钟**：< 1 分钟
- **下一步**：等待 `cycle 2` 验收者返回结论。


## [2026-12-31] cycle 2 验收（M-01.1 局部返工） — 验收者

- **轮次与角色**：`cycle 2` / 验收者
- **模型与强度**：Gemini 4 Neon / High
- **结论**：`接受`（`M-01` 标为 `已完成`，`milestones: 1/3`，`current-milestone: M-02`，`next-step: M-02.1`）。提交 `9d39a9f11fcf808cbb4e91983b155ba6e14a7d7c` 在独立干净克隆上全部 `M-01` 验收命令、契约及额外 3 项强对抗性边界变体均零警告零泄漏通过，`DEF-C1-01` 完整闭合，已核验的 `REQ-02`/`REQ-04`/`REQ-05` 同构半部零退化。
- **上一轮预期核对**（对照 `cycle 1` 验收者写下的 `cycle 2` 预期）：
  1. 「`DEF-C1-01` 对应的 VSync 同帧合并多拍正反向回归单测及全套 `src/app` 单测在 `native`/`js`/`wasm-gc` 三后端零警告全绿（`m01_remaining_items` 由 `1` 降至 `0`）」——**命中**（干净克隆三后端均 `153/153` 通过且 `ENDURANCE_200_ISO_PASS ... runtime_clean=true`，3 项额外对抗变体 `156/156` 通过；证据：`evidence/cycle-2/acceptor-clean-clone.log`、`evidence/cycle-2/acceptor-adversarial-variants.log`）；
  2. 「`check-docs.sh`（`DOCS_CHECK_PASS`）、`check-rc-cleanup.sh`（`violations=0 unknown=0`）、`.mbti` 零漂移与四只读上游零污染全部通过」——**命中**（干净克隆实测 `DOCS_CHECK_PASS docs=5 links=86 canonical_urls=7 scanned_files=198 root_pub=1 app_leaks=0`，`RC_CLEANUP_SELF_TEST_PASS cases=24 negative_rejected=19 positive_passed=5`，`RC_CLEANUP_PASS files=42 audited_structs=35 closure_enums=2 violations=0 unknown=0`，`MBTI_ZERO_DRIFT_OK`，四只读上游 `dirty_lines=0`；证据：`evidence/cycle-2/acceptor-clean-clone.log`）；
  3. 「验收者在干净克隆上复验通过并将 `M-01` 标为 `已完成`」——**命中**（`M-01` 已标记为 `已完成`，`milestones: 1/3`）。
- **设计差异核对与进度换量**：`diff approved-d0` 仅含状态头推进及 `M-01` 状态变更，未越过冻结项。因 `M-01` 完成且 `m01_remaining_items` 收口至 `0`，已切换 `current-milestone: M-02` 并按实测基线（`platforms/` 与 `src/spine_native/` 尚无改动）换量为 `m02_remaining_items(down): 4, 1, 0 || 2`。
- **本轮预期与预计投入**（下一圈 `cycle 3`）：
  1. `M-02.1` 完成 `REQ-01`（双端 `1 -> 0` 失焦 IME 清理、`mode == 17` 探针与双端回归）及 `REQ-05` macOS 半部（空/隐藏 `externalView` 槽位光标过滤与回归）并具备修复前红对照，完整 `bash scripts/ci.sh` 与 `bash scripts/test-external-app.sh` 零警告全绿（`m02_remaining_items` 由 `2` 降至 `0`）；
  2. 验收者在干净克隆上独立复验 `M-02` 通过并将 `M-02` 标为 `已完成`、进入 `M-03.1`。
  - 预计投入：工作者 1 步约 `10–20 min`，验收者 1 圈约 `5–10 min`。
- **偏离说明**：无。
- **缺陷检索记录**：
  - `VSync 同帧合并多拍 ImeSetMarkedText 覆写丢弃前拍已入队未消费的合法回声值，导致受控 max_len 截断取消组合破坏原文本与 Undo 栈 | REQ-03 / 核心目标 3 | 状态模型缺维度 · src/app | 两次 flush_scheduler() 之间经 dispatch_event_only 连续派发多拍组合输入，首拍改写绑定源排入 autorun、后拍截断写回同值 | DEF-C1-01（已闭合） | 9d39a9f11fcf808cbb4e91983b155ba6e14a7d7c; docs/prism-ime-blur-discard-and-cross-pane-button-focus/evidence/cycle-2/{acceptor-clean-clone,acceptor-adversarial-variants}.log`
- **证据位置**：
  - 干净克隆全套 `M-01` 复验日志：`docs/prism-ime-blur-discard-and-cross-pane-button-focus/evidence/cycle-2/acceptor-clean-clone.log`
  - 额外 3 项强对抗性边界变体验证日志：`docs/prism-ime-blur-discard-and-cross-pane-button-focus/evidence/cycle-2/acceptor-adversarial-variants.log`
  - 验收记录：`docs/prism-ime-blur-discard-and-cross-pane-button-focus/prism-ime-blur-discard-and-cross-pane-button-focus-acceptance.md`
- **本轮用量**：无（执行环境未上报 token/费用）
- **活动墙钟**：约 4 分钟
- **下一步**：交主 agent 派发新工作者执行 `M-02.1`。

---

## [2026-12-31] 派发 M-02.1 — 主 agent

- **轮次与角色**：`cycle 3` 派发前 / 主 agent
- **模型与强度**：Gemini 4 Neon / High（派发工作者：Gemini 4 Neon / High via `invoke_subagent(TypeName="self", Model="inherit")`）
- **结论**：收到 `cycle 2` 独立验收者结论 `接受`（`DEF-C1-01` 闭合，`M-01` 标为 `已完成`，进度量换为 `m02_remaining_items(down): 2`，`next-step: M-02.1`）。现新起 `M-02.1` 工作者实现双端原生宿主 IME `1 -> 0` 失焦清理（`REQ-01`）与 macOS 空/隐藏 `externalView` 原生槽光标过滤（`REQ-05` macOS 半部），并运行本机完整 `bash scripts/ci.sh` 与 `bash scripts/test-external-app.sh`。
- **交底的核实源码线索**：
  - `REQ-01`（macOS）：`platforms/macos/prism_macos_host.m:7729-7781`（`macos_sync_editor_focus_state`，全部 5 处调用点 `#L1207,1448,7795,9300,9348`）；既有第 6 步测试在 `platforms/macos/test_macos_host.m:18245-18262`；
  - `REQ-01`（Windows）：`platforms/windows/prism_windows_host.cpp:2551-2593`（`win_apply_focused_editor_state`，全部 3 处调用点 `#L1123,2609,6623` 均在 `win_sync_ime_context` 之前）；既有第 6 步测试在 `platforms/windows/test_windows_host.cpp:12785-12802`；特别注意 MSVC `-std:c++17 -W4 -WX` 零警告（无未使用变量/隐式收窄/符号比较警告）；
  - `REQ-01`（探针）：`src/spine_native/spine_native.mbt:5139-5225`（`mode == 16` 为 `dual_keyless_editors_ime_probe_root`，可紧接扩展 `mode == 17` 单可编辑编辑器 + `BoxBuilder::focusable(true)` 面板探针，不改任何 `#export_name` 导出符号，保持 `59/59` 与 `moonbit_init=1`）；
  - `REQ-05`（macOS）：`platforms/macos/prism_macos_host.m:5427-5495`（`macos_has_visible_external_slot`、`macos_hit_uncovered_native_slot`），参考评审注意 `N-01`：Objective-C ARC 下辅助函数参数使用 `PrismSlotRecord *rec`（不加 `const`）与 `macos_slot_effective_visible_rect` 保持一致以通过 `-Wall -Wextra -Werror`；既有原生槽光标测试在 `platforms/macos/test_macos_host.m:17040-17150` 附近。
- **本轮用量**：无
- **活动墙钟**：< 1 分钟
- **下一步**：等待 `M-02.1` 工作者完成实现、本地全套门禁验证、检查点提交与推送、`M-02` 标 `待审` 并写完「工作者提案」与 `retro.md` 后返回。

## [2026-12-31] cycle 3（M-02.1） — 工作者

- **轮次与角色**：`cycle 3` / 工作者（`M-02.1`）
- **模型与强度**：Gemini 4 Neon / High
- **结论**：完成 `M-02.1` 全部两项原生宿主改动（`REQ-01` macOS/Windows `1 -> 0` 活跃 IME 失焦清理、`mode == 17` 探针与双端第 6 步更新/单编辑器面板空白失焦回归；`REQ-05` macOS 空/隐藏 `externalView` 原生槽光标过滤与回归），留存修复前 3 项精准红对照并全绿通过 `scripts/update-mbti.sh` 与完整 `scripts/ci.sh`（含三后端 11/10 包、`check-docs.sh`、`check-rc-cleanup.sh`、`moonbit_init=1 exported=59/59`、C11 54 项与 250 轮长稳、macOS 123 项与双长稳/双 Demo 烟测、`WINDOWS_STATIC_OK`、`test-external-app.sh`）；提交并推送检查点 `5d97d27db17abdb357a9276a1d1d75574d2a7790`，将设计文档 `M-02` 标为 `待审`，在验收记录写入客观「工作者提案」。
- **上一轮预期核对**：本轮为工作者执行步，预期核对由验收者独立作出。
- **本轮预期与预计投入**：由验收者独立复验 `M-02` 并写出下一圈预期。
- **偏离说明**：无。
- **证据位置**：
  - 检查点提交：`5d97d27db17abdb357a9276a1d1d75574d2a7790`（分支 `origin/prism-ime-blur-discard-and-cross-pane-button-focus`）
  - 验证日志：`docs/prism-ime-blur-discard-and-cross-pane-button-focus/evidence/cycle-3/{pre-fix-red,update-mbti,ci}.log`
  - 工作者提案：`docs/prism-ime-blur-discard-and-cross-pane-button-focus/prism-ime-blur-discard-and-cross-pane-button-focus-acceptance.md`
- **本轮用量**：无（执行环境未上报 token/费用）
- **活动墙钟**：约 13 分钟
- **下一步**：交付主 agent 派发 `cycle 3` 验收者核验 `M-02`。

---

## [2026-12-31] 派发 cycle 3 验收者 — 主 agent

- **轮次与角色**：`cycle 3` 验收派发 / 主 agent
- **模型与强度**：Gemini 4 Neon / High（派发验收者：Gemini 4 Neon / High via `invoke_subagent(TypeName="self", Model="inherit")`）
- **结论**：核实 `M-02.1` 工作者已留下检查点提交 `5d97d27db17abdb357a9276a1d1d75574d2a7790`（已推送至 `origin prism-ime-blur-discard-and-cross-pane-button-focus`）、将 `M-02` 标为 `待审` 并写完客观「工作者提案」；现新起 `cycle 3` 验收者在干净克隆上执行独立复验。
- **本轮用量**：无
- **活动墙钟**：< 1 分钟
- **下一步**：等待 `cycle 3` 验收者返回结论。

## [2026-12-31] cycle 3 验收（M-02.1） — 验收者

- **轮次与角色**：`cycle 3` / 验收者
- **模型与强度**：Gemini 4 Neon / High
- **结论**：`接受`（`M-02` 标为 `已完成`，`milestones: 2/3`，`current-milestone: M-03`，`next-step: M-03.1`）。提交 `5d97d27db17abdb357a9276a1d1d75574d2a7790` 在独立干净克隆上全部 `M-02` 验收命令、契约、Windows 静态与调用时序审查及 2 项独立对抗性 macOS 变体均零警告零泄漏通过，`REQ-01` 本机与静态部分及 `REQ-05` macOS 半部全部闭合，`M-01` 既有成果零退化。
- **上一轮预期核对**（对照 `cycle 2` 验收者写下的 `cycle 3` 预期）：
  1. 「`M-02.1` 完成 `REQ-01`（双端 `1 -> 0` 失焦 IME 清理、`mode == 17` 探针与双端回归）及 `REQ-05` macOS 半部（空/隐藏 `externalView` 槽位光标过滤与回归）并具备修复前红对照，完整 `bash scripts/ci.sh` 与 `bash scripts/test-external-app.sh` 零警告全绿（`m02_remaining_items` 由 `2` 降至 `0`）」——**命中**（修复前 3 项精准红对照核实于 `evidence/cycle-3/pre-fix-red.log`；干净克隆 `moon fmt --check ./src README.mbt.md src/guide.mbt.md` 与完整 `bash scripts/ci.sh` 零警告通过：`DOCS_CHECK_PASS docs=5 links=86 canonical_urls=7 scanned_files=198 root_pub=1 app_leaks=0`、`RC_CLEANUP_PASS files=42 audited_structs=35 closure_enums=2 violations=0 unknown=0`、native `375/375` / js `369/369` / wasm-gc `369/369`、`moonbit_init=1 exported=59/59`、`C11_ROUNDTRIP_PASS tests=54`、`MACOS_HOST_PASS tests=123` + 双长稳 + 双 Demo 烟测、`WINDOWS_STATIC_OK`、`EXTERNAL_APP_INTEGRATION_PASS`，四只读上游 `dirty_lines=0`；证据：`evidence/cycle-3/acceptor-clean-clone.log`）；
  2. 「验收者在干净克隆上独立复验 `M-02` 通过并将 `M-02` 标为 `已完成`、进入 `M-03.1`」——**命中**（含独立对抗变体 A：mode 12 可编辑编辑器组合态切只读编辑器 `1 -> 0` 同步/VSync 清理，与变体 B：静止指针下 `detach_external_view` 即时恢复 Layer-0 光标与预隐藏 `attach_external_view` 透传；证据：`evidence/cycle-3/acceptor-adversarial-macos.log`）。
- **设计差异核对与进度换量**：`diff approved-d0` 仅含状态头推进及 `M-01`/`M-02` 状态变更，未越过冻结项。因 `M-02` 完成且 `m02_remaining_items` 收口至 `0`，已切换 `current-milestone: M-03` 并按基线实测（`gh pr list` 为空、尚未合并与跑 `verify-clean-clone.sh`）换量为 `m03_remaining_gates(down): 4, 1, 0 || 2, 0 || 2`；`R-01` 仍保持 `开放`（`risks: 1/2`）待 `M-03` Windows 真机 CI 退休。
- **本轮预期与预计投入**（下一圈 `cycle 4`）：
  1. `M-03.1` 合并 `origin/main` 后全部 5 道本地门禁（含 `verify-clean-clone.sh`）零警告零泄漏通过，GitHub PR 在 `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台 CI 全绿并合入 `origin/main`（`m03_remaining_gates` 由 `2` 降至 `0`）；
  2. 验收者在 `origin/main` 干净克隆上复验最终提交、三平台 CI 运行记录与核心门禁全部通过，退休 `R-01`（`risks: 2/2`）、将 `M-03` 标为 `已完成`（`milestones: 3/3`）并置任务终态为 `已完成`。
  - 预计投入：工作者 1 步约 `15–25 min`，验收者 1 圈约 `5–10 min`。
- **偏离说明**：无。
- **证据位置**：
  - 干净克隆全套 `M-02` 门禁复验日志：`docs/prism-ime-blur-discard-and-cross-pane-button-focus/evidence/cycle-3/acceptor-clean-clone.log`
  - 独立对抗性 macOS 变体验证日志：`docs/prism-ime-blur-discard-and-cross-pane-button-focus/evidence/cycle-3/acceptor-adversarial-macos.log`
  - 验收记录：`docs/prism-ime-blur-discard-and-cross-pane-button-focus/prism-ime-blur-discard-and-cross-pane-button-focus-acceptance.md`
- **本轮用量**：无（执行环境未上报 token/费用）
- **活动墙钟**：约 6 分钟
- **下一步**：交主 agent 派发新工作者执行 `M-03.1`。

---

## [2026-12-31] 派发 M-03.1 — 主 agent

- **轮次与角色**：`cycle 4` 派发前 / 主 agent
- **模型与强度**：Gemini 4 Neon / High（派发工作者：Gemini 4 Neon / High via `invoke_subagent(TypeName="self", Model="inherit")`）
- **结论**：收到 `cycle 3` 独立验收者结论 `接受`（`M-02` 标为 `已完成`，进度量换为 `m03_remaining_gates(down): 2`，`next-step: M-03.1`）。现新起 `M-03.1` 工作者合并最新 `origin/main`、执行全套 5 道本地门禁（含 `verify-clean-clone.sh`）、推送并创建 PR、等待 GitHub Actions 三平台（`ubuntu-latest`、`macos-latest`、`windows-latest`）CI 全绿（退休 `R-01`）并执行 `gh pr merge --merge` 合入 `main`。
- **交底的核实事实线索**：
  - 当前分支最新代码提交为 `5d97d27db17abdb357a9276a1d1d75574d2a7790`（`docs/prism-ime-blur-discard-and-cross-pane-button-focus/` 为流程目录，照前两步惯例不提交进代码 PR，留待终态由主 agent 统一落盘提交）；
  - 严格按任务文件「任务特定说明」与验收记录命令执行：`git fetch origin && git merge --no-edit origin/main`（勿 rebase）→ 5 道本地门禁（`ci.sh`、`check-docs.sh`、`check-rc-cleanup.sh`、`test-external-app.sh`、`verify-clean-clone.sh`）→ `git push -u origin prism-ime-blur-discard-and-cross-pane-button-focus` → `gh pr create --base main --head prism-ime-blur-discard-and-cross-pane-button-focus --fill`（或已有 PR 时 `gh pr ready`）→ 先轮询检查已注册（`until [ "$(gh pr checks prism-ime-blur-discard-and-cross-pane-button-focus --json name --jq 'length' 2>/dev/null || echo 0)" -gt 0 ]; do sleep 3; done`）→ 再 `gh pr checks prism-ime-blur-discard-and-cross-pane-button-focus --watch` → 三平台全绿后 `gh pr merge prism-ime-blur-discard-and-cross-pane-button-focus --merge`（严禁传 `--delete-branch`）；
  - 遵守「资源等待不结束轮次」：三平台 CI 运行期间如命令等待超通知阈值须继续等待至三平台全部完成，不得提前结束本步；若 `windows-latest` 等平台报错，原地修复、复跑本地 5 道门禁并推送重跑直至三平台全绿；
  - 队列文档 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v9/prism-v9.md` 不在本 worktree 改动，也不在本步执行终态文档提交或队列接力。
- **本轮用量**：无
- **活动墙钟**：< 1 分钟
- **下一步**：等待 `M-03.1` 工作者完成 5 道本地门禁、三平台 PR CI 全绿并合入 `main`、将 `M-03` 标为 `待审` 并写完「工作者提案」与 `retro.md` 后返回。

## [2026-12-31] cycle 4（M-03.1） — 工作者

- **轮次与角色**：`cycle 4` / 工作者（`M-03.1`）
- **模型与强度**：Gemini 4 Neon / High
- **结论**：完成 `M-03.1` 全部本地与远端交付流程：合并最新 `origin/main`（`Already up to date.`），全绿通过 5 道本地门禁（`check-docs.sh`、`check-rc-cleanup.sh --self-test && check-rc-cleanup.sh`、`ci.sh`、`test-external-app.sh`、`verify-clean-clone.sh`，四只读上游 `dirty_lines=0`），推送分支并创建 PR `#27`（`https://github.com/fluxionlab/prism/pull/27`），等待 GitHub Actions Run `52911594167` 在 `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台全绿通过（Windows 真机实测 `WINDOWS_HOST_PASS tests=90` 含更新第 6 步与 `req01_windows_single_editor_panel_blank_blur_ime_cancel` 及双 Demo 烟测零泄漏），随后执行 `gh pr merge --merge` 合入 `origin/main`（合并提交 `5b29e1c541c1fb32d239e68c0c704798304ee818`），将设计文档 `M-03` 标为 `待审` 并在验收记录末尾填写客观「工作者提案」。
- **上一轮预期核对**：本轮为工作者执行步，预期核对由验收者独立作出。
- **本轮预期与预计投入**：由验收者在 `origin/main` 干净克隆上独立复验 `M-03` 与三平台 CI 记录并作终态判定。
- **偏离说明**：无。
- **证据位置**：
  - Pull Request：`#27`（`https://github.com/fluxionlab/prism/pull/27`）
  - 三平台 CI Run：`52911594167`（`https://github.com/fluxionlab/prism/actions/runs/52911594167`）
  - `origin/main` 合并提交：`5b29e1c541c1fb32d239e68c0c704798304ee818`
  - 验证日志：`docs/prism-ime-blur-discard-and-cross-pane-button-focus/evidence/cycle-4/{check-docs,check-rc-cleanup,ci,test-external-app,verify-clean-clone,pr-checks-watch,windows-ci-summary,pr-merge}.log` 与 `{pr-checks,pr-view-merged}.json`
  - 工作者提案：`docs/prism-ime-blur-discard-and-cross-pane-button-focus/prism-ime-blur-discard-and-cross-pane-button-focus-acceptance.md`
- **本轮用量**：无（执行环境未上报 token/费用）
- **活动墙钟**：约 20 分钟
- **下一步**：交付主 agent 派发 `cycle 4` 验收者在 `origin/main` 干净克隆上独立复验 `M-03`。

---

## [2026-12-31] 派发 cycle 4 验收者 — 主 agent

- **轮次与角色**：`cycle 4` 验收派发 / 主 agent
- **模型与强度**：Gemini 4 Neon / High（派发验收者：Gemini 4 Neon / High via `invoke_subagent(TypeName="self", Model="inherit")`）
- **结论**：核实 `M-03.1` 工作者已完成 5 道本地门禁（含 `verify-clean-clone.sh`）、PR `#27` 三平台 CI（Run `52911594167`：`ubuntu-latest` / `macos-latest` / `windows-latest` 全绿，`WINDOWS_HOST_PASS tests=90`）并合入 `origin/main`（`5b29e1c541c1fb32d239e68c0c704798304ee818`）、将 `M-03` 标为 `待审` 且写完客观「工作者提案」；现新起 `cycle 4` 验收者在 `origin/main` 干净克隆上执行独立终验。
- **本轮用量**：无
- **活动墙钟**：< 1 分钟
- **下一步**：等待 `cycle 4` 验收者返回最终验收结论。

## [2026-12-31] cycle 4 验收（M-03.1 终验） — 验收者

- **轮次与角色**：`cycle 4` / 验收者
- **模型与强度**：Gemini 4 Neon / High
- **结论**：`已完成`（`M-03` 标为 `已完成`，`milestones: 3/3`；`R-01` 标为 `已退休`，`risks: 2/2`；`m03_remaining_gates` 由 `2` 降至 `0`；`cycle: 4/4`；`status: 已完成`；`next-step: 无（已完成）`）。在 `origin/main`（`5b29e1c541c1fb32d239e68c0c704798304ee818`）的独立干净克隆上复验全部 5 道本地门禁与 `verify-clean-clone.sh` 全绿，独立核实 PR `#27`（合并提交与 CI 测试提交树差异为 `0` 行、`.mbti` 零漂移）及 GitHub Actions Run `52911594167` 三平台（`ubuntu-latest`、`macos-latest`、`windows-latest`）全绿运行记录，全部核心目标（1–3）、契约（`C-01`–`C-03`）与编号要求（`REQ-01`–`REQ-06`）以零残余、零警告、零泄漏收口。
- **上一轮预期核对**（对照 `cycle 3` 验收者写下的 `cycle 4` 预期）：
  1. 「`M-03.1` 合并 `origin/main` 后全部 5 道本地门禁（含 `verify-clean-clone.sh`）零警告零泄漏通过，GitHub PR 在 `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台 CI 全绿并合入 `origin/main`（`m03_remaining_gates` 由 `2` 降至 `0`）」——**命中**（证据：PR `#27` `MERGED` `5b29e1c541c1fb32d239e68c0c704798304ee818`、`MERGE_DRIFT_LINES=0`、`MBTI_DIFF_LINES=0`，Run `52911594167` 三平台全绿，Windows Job `163810106218` 实测 `WINDOWS_HOST_PASS tests=90` 含 `m02_1_req05` `blur=2 refocus=2` 与 `req01_windows_single_editor_panel_blank_blur_ime_cancel` `before_himc=OK residual_preedit=0 leaks=0`、`ENDURANCE_200_WINDOWS_PASS`、双 `WINDOWS_DEMO_SMOKE_PASS`、`EXTERNAL_APP_INTEGRATION_PASS`；独立干净克隆实测 `CLEAN_CLONE_VERIFY_PASS moonbit_init=1 exported=59/59 c11=pass macos=pass`；证据：`evidence/cycle-4/acceptor-ci-verification.log`、`evidence/cycle-4/acceptor-origin-main-clean-clone.log`）；
  2. 「验收者在 `origin/main` 干净克隆上复验最终提交、三平台 CI 运行记录与核心门禁全部通过，退休 `R-01`（`risks: 2/2`）、将 `M-03` 标为 `已完成`（`milestones: 3/3`）并置任务终态为 `已完成`」——**命中**（状态头、设计风险/里程碑与验收记录均已落盘）。
- **设计差异核对**：`diff approved-d0` 仅含状态头推进及 `M-01`/`M-02`/`M-03` 状态变更，未越过固定约束 6 的冻结项；四只读上游 `.deps/{delta,layout,locus,headless}` 零污染（`dirty=0`）。
- **本轮预期与预计投入**：任务已达终态 `已完成`，无后续执行圈。
- **偏离说明**：无。
- **证据位置**：
  - `origin/main` 独立干净克隆全量复验日志：`docs/prism-ime-blur-discard-and-cross-pane-button-focus/evidence/cycle-4/acceptor-origin-main-clean-clone.log`
  - PR `#27` 与 Run `52911594167` 三平台 CI 独立核验日志：`docs/prism-ime-blur-discard-and-cross-pane-button-focus/evidence/cycle-4/acceptor-ci-verification.log`
  - 验收记录：`docs/prism-ime-blur-discard-and-cross-pane-button-focus/prism-ime-blur-discard-and-cross-pane-button-focus-acceptance.md`
- **本轮用量**：无（执行环境未上报 token/费用）
- **活动墙钟**：约 6 分钟
- **下一步**：交主 agent 补充 `retro.md` 终态总结、向用户报告、提交并同步终态文档至 `main` 后执行队列接力。

---

## [2026-12-31] 终态总结 — 主 agent

- **终止状态与原因**：`已完成` — 全部 3 条核心目标（`C-01`–`C-03`）、6 项编号要求（`REQ-01`–`REQ-06`）、2 项风险（`R-01`–`R-02`）与 3 个里程碑（`M-01`–`M-03`）均在独立干净克隆与三平台 GitHub Actions CI 上以零残余、零警告、零泄漏验收通过，PR `#27` 已合入 `origin/main`（合并提交 `5b29e1c541c1fb32d239e68c0c704798304ee818`）。
- **立项轮数、圈数与各里程碑最终状态**：
  - 立项轮数：`design-round: 0/3`（首次立项一次通过）；
  - 实现圈数：`cycle: 4/4`（与初始估算 `C=4` 精准吻合）；
  - 里程碑最终状态（`3/3`）：`M-01`（`已完成`，`cycle 2`）、`M-02`（`已完成`，`cycle 3`）、`M-03`（`已完成`，`cycle 4`）；
  - 风险最终状态（`2/2`）：`R-02`（`已退休`，立项 `d=0`）、`R-01`（`已退休`，`cycle 4` 经 `windows-latest` CI Job `163810106218` 实测）。
- **预期核对命中情况**：总计 12 条可二元判定预期，命中 `10/12`、未命中 `2/12`（均在 `cycle 1` 因独立对抗测试检出 `DEF-C1-01`），无法判断 `0/12`：
  - `d=0` 评审核对主 agent：2/2 命中；
  - `cycle 1` 验收核对 `d=0` 评审：1/3 命中（B 类门禁命中；`M-01` 全通过与完成未命中，检出 `DEF-C1-01`）；
  - `cycle 2` 验收核对 `cycle 1`：3/3 命中；
  - `cycle 3` 验收核对 `cycle 2`：2/2 命中；
  - `cycle 4` 验收核对 `cycle 3`：2/2 命中。
- **评审账本统计**：`blocking: 0`、`note: 2`（`N-01` ObjC ARC 签名、`N-02` `src/guide.mbt.md` 格式化对齐）、`rebutted: 0`、`out-of-scope: 0`、转换为风险：`0`。
- **再入次数与原因**：`reentries: 0`（无运行期独立复评或再设计）。
- **实现缺陷、验证缺口与结构性修改**：
  - 实现缺陷：`1` 项（`DEF-C1-01`，`cycle 1` 检出、`cycle 2` 提交 `9d39a9f` 闭合）；验证缺口：`0` 项；
  - 逃逸类别分布：`B 用例不足`：`1`（`A: 0`，`B: 1`，`C: 0`）；
  - 「机制·模块」与结构性修改：`状态模型缺维度 · src/app`（`DEF-C1-01`）——为 `ImeOnInputEcho` 增补同帧未 flush 周期的 `written_bound` 维度并通过统一 `AppCore::invoke_ime_on_input_with_echo` 与 `AppCore::flush_scheduler` 单一权威收口，消除同帧 VSync 事件合并丢失回声与跨帧悬留风险；同时 `D-05` 抽取 `macos_slot_has_active_external_view` 单一权威辅助函数消除 macOS 两处槽位可见性多副本漂移。
- **进度量完整序列**：`m03_remaining_gates(down): 4, 1, 0 || 2, 0 || 2, 0`（`M-01: m01_remaining_items 4 -> 1 -> 0`；`M-02: m02_remaining_items 2 -> 0`；`M-03: m03_remaining_gates 2 -> 0`）。
- **主干既有缺陷及登记**：无（`DEF-C1-01` 可在基线 `281292f` 复现且属本任务 `REQ-03` 范围内必达修复，已随本任务完整闭合）。
- **对编号要求的取舍**：无任何取舍、放宽或降级（`REQ-01`–`REQ-06` 100% 按原文验收通过）。
- **各角色用量合计与实测单位成本**：
  - 执行环境未上报 token/费用（均记「无」）；付费外部验证已用量：`0` 美元（预算上限 `0` 美元）；
  - 实测活动墙钟合计：主 agent 约 `10 min`（立项 `6 min` + 派发与终态收口 `4 min`）；独立评审 1 次约 `3 min`；工作者 4 步合计约 `44 min`（`M-01.1` `8 min` + `M-01.1` 返工 `3 min` + `M-02.1` `13 min` + `M-03.1` `20 min` 含三平台 CI 等待），**每步工作者平均墙钟 `11.0 min`**（纯开发步平均 `8.0 min`）；验收者 4 圈合计约 `20 min`（`cycle 1` `4 min` + `cycle 2` `4 min` + `cycle 3` `6 min` + `cycle 4` `6 min`），**每圈验收平均墙钟 `5.0 min`**；**复评次数与圈数之比 `0/4 = 0.00`**。
- **人工介入次数**：`0`（全程无人值守闭环）。
- **对协议的改进建议**：
  1. **事件驱动 UI 项目建议在立项模板的「探索边界」检查项中显式提示“同步派发 vs 帧合并（VSync coalescing）”双路径**：本任务 `DEF-C1-01` 之所以在 `cycle 1` 逃逸工作者自测，正是因为工作者仅测试了同步 `send_event` 路径而遗漏了宿主真实运行的 `dispatch_event_only` 同帧合并多拍路径（证据：`evidence/cycle-1/acceptor-req03-vsync-repro.log`）；`cycle 1` 独立验收的对抗审查有效兜底并仅花 3 分钟即完成局部返工闭合。
