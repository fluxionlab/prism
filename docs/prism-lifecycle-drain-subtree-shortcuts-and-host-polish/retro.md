# 运行记录：prism-lifecycle-drain-subtree-shortcuts-and-host-polish

<!-- generated-by: orchestrated-task | template-sha256: b5f663485901 | generated-at: 2026-12-28 -->

本任务属于队列 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v7/prism-v7.md`。主 agent 在任何终止出口（状态头 status 为 已完成、停止尝试、不可实现 或 协议失败）写入终态总结并向用户报告之后、启动接力会话之前，必须先把 `docs/prism-lifecycle-drain-subtree-shortcuts-and-host-polish/` 的终态记录提交落盘（执行 `git add -A docs/prism-lifecycle-drain-subtree-shortcuts-and-host-polish && (git diff --cached --quiet || git commit -m "docs(prism-lifecycle-drain-subtree-shortcuts-and-host-polish): record terminal status")` 并确认 `git status --porcelain` 为空；若本任务直接在 `main` 分支执行，紧接着执行 `git fetch origin && git merge --no-edit origin/main && git push origin main` 将该纯文档终态记录推送至远端，无需重跑 CI；若本任务在隔离 worktree 执行，仅当终态 status 为 `已完成` 时按第 6 条将终态记录合入并推送 `main`，当终态 status 为 `停止尝试`、`不可实现` 或 `协议失败` 时只执行 `git push -u origin prism-lifecycle-drain-subtree-shortcuts-and-host-polish` 保留分支与 worktree 现场，严禁将未验收通过的分支推送至 `main`）。完成上述终态记录同步后，使用 `/Users/draco/Work/fluxionlab/prism/main/prompt/skill/new-antigravity-session.md` 中的方法启动一个新的 chat（执行 `bash /Users/draco/Work/fluxionlab/prism/main/prompt/skill/new_antigravity_session.sh -w /Users/draco/Work/fluxionlab/prism/main --model gemini-4-neon-high 'Please execute /Users/draco/Work/fluxionlab/prism/main/docs/prism-v7/prism-v7.md'`），只要启动并确认输出 conversationId 就可以结束，不要自己执行队列文档。主会话中断后恢复的主 agent 到终态时同样执行本条。

## 执行环境说明

- 执行环境：Antigravity（主会话模型 Gemini 4 Neon / High）；子角色经 `invoke_subagent`（`TypeName: "self"`, `Model: "inherit"`）隔离执行，同一步续用与双工问答经 `send_message`；轻量只读探路经 `invoke_subagent`（`TypeName: "research"`, `Model: "inherit"`）。
- 执行目录：`/Users/draco/Work/fluxionlab/prism/prism-lifecycle-drain-subtree-shortcuts-and-host-polish`（隔离 worktree，分支 `prism-lifecycle-drain-subtree-shortcuts-and-host-polish`）。

## 轮次记录

### d=0 | 主 agent（首次立项）
- **模型与强度**：Gemini 4 Neon / High（含 2 个轻量只读 `research` 子 agent 核实源码 `file:line`，未改仓）
- **结论**：完成任务文件生成、全 6 项源码核实（确认零上游框架 `delta`/`layout`/`locus`/`headless` 修改需求，退休 `R-01`）、基线真实切片运行与设计七部分编写（`D-01`–`D-08`、`R-01`–`R-04`、`C-01`–`C-03`、`M-01`–`M-04`），初始化状态头为 `立项中 / 待评审`，派发独立评审。
- **上一轮预期核对**：无（首次立项）。
- **本轮预期与预计投入**：预期独立评审 `d=0` 核验四个评审条件（无未反驳阻塞问题、3 份契约完整、实测基线齐全、立项期义务 `R-01` 已退休且 `M-01` 竖切）；预计评审墙钟 3–5 分钟。
- **探路事实摘要**：
  - `research` #1（Host & Docs）：核实 `src/spine_native/spine_native.mbt:2714-2740, 4067-4205`、`platforms/windows/prism_windows_host.cpp:250-265, 491-528, 1352-1362, 1576-1582, 2254-2318, 2400-2417, 6358-6360, 6809-6820`、`scripts/test-native-hosts.sh:586`、`platforms/macos/prism_macos_host.m:1596-1642, 2825-2870, 5274-5295`、`README.mbt.md`、`src/guide.mbt.md:326-335`、`scripts/check-docs.sh:25-30`。
  - `research` #2（Core Framework）：核实 `src/focus/types.mbt:276-280`、`src/focus/manager.mbt:362-450, 1089, 1137, 2935-2980, 3102-3431`、`src/app/blueprint.mbt:825-860, 2242-2603`、`src/widgets/split_pane.mbt:36-50, 161-285`、`src/widgets/popover.mbt:292-399`、`src/widgets/tooltip.mbt:406-508`、`src/app/facade.mbt:824-870, 934-996, 1080-1129, 1344-1445`、`src/app/session.mbt:535, 1020, 1040, 1095, 1125, 1154, 1200`、`src/app/dynamic_slots.mbt:1-140`、`src/editor/view.mbt:576-632`。
- **偏离**：无。
- **证据位置**：`docs/prism-lifecycle-drain-subtree-shortcuts-and-host-polish/evidence/d0/{moon-test-slice.log,check-docs-baseline.log,check-rc-baseline.log,native-hosts-baseline.log}`。
- **本轮用量**：无（环境未报告 token/费用）。
- **活动墙钟**：约 6 分钟（含 2m33s 完整 `scripts/test-native-hosts.sh` 基线运行）。
- **下一步**：起独立评审（首次立项的评审）。

### d=0 | 独立评审（首次立项的评审）
- **模型与强度**：Gemini 4 Neon / High
- **结论**：**通过**（四个评审条件全部满足，无未反驳阻塞问题，登记 3 条非阻塞注意事项 `N-01`–`N-03`）。
- **上一轮预期核对**：
  - 预期「独立评审 `d=0` 核验四个评审条件（无未反驳阻塞问题、3 份契约完整、实测基线齐全、立项期义务 `R-01` 已退休且 `M-01` 竖切）」：**命中**（证据：`prism-lifecycle-drain-subtree-shortcuts-and-host-polish-review.md` 与 `evidence/d0/*`）。
- **本轮预期与预计投入**：
  - 预期 1（`M-01.1`）：`bash scripts/test-native-hosts.sh` 通过，新增 `PRISM-P1-01`（C11/macOS）首帧生命周期精确执行 1 次回归全绿、`WINDOWS_STATIC_OK` 通过且资源严格归零。
  - 预期 2（`M-01.1`）：`bash scripts/ci.sh` 全绿（含三后端 `--deny-warn`、`check-rc-cleanup.sh` `violations=0 unknown=0`、`test-external-app.sh` 与四上游零污染）。
  - 预计投入：`M-01.1` 工作者活动墙钟 10–15 分钟，验收墙钟 5–8 分钟。
- **偏离**：无。
- **证据位置**：`docs/prism-lifecycle-drain-subtree-shortcuts-and-host-polish/prism-lifecycle-drain-subtree-shortcuts-and-host-polish-review.md`、`docs/prism-lifecycle-drain-subtree-shortcuts-and-host-polish/evidence/snapshots/approved-d0/`、`docs/prism-lifecycle-drain-subtree-shortcuts-and-host-polish/prism-lifecycle-drain-subtree-shortcuts-and-host-polish-acceptance.md`。
- **本轮用量**：无（环境未报告 token/费用）。
- **活动墙钟**：约 3 分钟。
- **下一步**：`M-01.1：Run-Once 首帧生命周期两阶段排空、Windows 标题/关闭回调与 HIMC 动态解绑及本地 C11/macOS/静态门禁`。

### c=0 -> c=1 派发前 | 主 agent（派发 `M-01.1` 工作者）
- **模型与强度**：主 agent Gemini 4 Neon / High；派发工作者 Gemini 4 Neon / High（`invoke_subagent` `TypeName: "self"`, `Model: "inherit"`）
- **结论**：接收独立评审 `d=0` `通过` 结论（状态头 `status: 实现中`，`next-step: M-01.1`），派发新工作者执行 `M-01.1`。
- **上一轮预期核对**：命中（`d=0` 首次立项评审 4 条评审条件一次性通过，证据见 `prism-lifecycle-drain-subtree-shortcuts-and-host-polish-review.md`）。
- **事实交底要点**：① `src/spine_native/spine_native.mbt` `window_render_frame` (`L4067-4104`)、`window_dispatch_event_only_wire` (`L4111-4157`, 含 `Ok(None)` 与 `Ok(Some)` 双分支)、`window_dispatch_event_wire` (`L4162-4205`) 紧随 `emit_window_native_slot_guarded` 之后（或 `Ok(None)` 末尾）调用 `drain_window_lifecycle_requests`；② 留意 `N-01`：`prism_win_imm_ops_t` 既有回调把 `void *user_data` 放首位、Windows `request_close_window` 区分 `force` 语义与 `hwnd==nullptr` 守卫、切至非编辑/只读焦点时同步清理残留 `ime_composing`；③ 检查 `scripts/test-native-hosts.sh:895-900` Windows 静态审计字符串清单。
- **本轮预期与预计投入**：预期工作者完成 `M-01.1` 代码与回归测试，本地 `scripts/ci.sh` 与 `scripts/test-native-hosts.sh` 全绿并提交检查点（保持 `M-01` `开放`）；预计工作者墙钟 10–15 分钟。
- **本轮用量**：无。
- **活动墙钟**：<1 分钟。
- **下一步**：等待 `M-01.1` 工作者完成并交验。

### c=1 | 工作者（`M-01.1`）
- **模型与强度**：Gemini 4 Neon / High
- **结论**：完成 `M-01.1` 实现、定向回归测试与本地门禁，提交检查点 `95d631679c35a749e71e5e2575752bfba14403b3`；保持 `M-01` 为 `开放`（待 `M-01.2` Draft PR `windows-latest` CI 实测退休 `R-02`），交验收者独立核验。
- **上一轮预期核对**：
  - 预期 1（`bash scripts/test-native-hosts.sh` 退出码 `0`，新增 `PRISM-P1-01` C11/macOS 回归全绿、`WINDOWS_STATIC_OK` 通过且资源归零）：**命中**（`C11_ROUNDTRIP_PASS tests=54`、`MACOS_HOST_PASS tests=118`、`WINDOWS_STATIC_OK`、`ct_live=0`/`image_live=0`/`slot_live=0`/`runtime_clean=1`，证据：`evidence/cycle-1/test-native-hosts.log`）。
  - 预期 2（`bash scripts/ci.sh` 退出码 `0` 含三后端 `--deny-warn`、`check-rc-cleanup.sh`、`test-external-app.sh`、符号审计 `moonbit_init=1` 与四上游零污染）：**命中**（`native 342/342`、`js 336/336`、`wasm-gc 336/336`、`RC_CLEANUP_PASS violations=0 unknown=0`、`moonbit_init=1 exported=59/59`，证据：`evidence/cycle-1/ci.log`）。
- **本轮预期与预计投入**：由验收者独立核验 `M-01.1` 后给出下一圈（`M-01.2`）预期。
- **偏离**：无。
- **证据位置**：`docs/prism-lifecycle-drain-subtree-shortcuts-and-host-polish/evidence/cycle-1/{test-native-hosts.log,ci.log}`、`docs/prism-lifecycle-drain-subtree-shortcuts-and-host-polish/prism-lifecycle-drain-subtree-shortcuts-and-host-polish-acceptance.md`（「工作者提案」段）、提交 `95d631679c35a749e71e5e2575752bfba14403b3`。
- **本轮用量**：无（环境未报告 token/费用）。
- **活动墙钟**：约 15 分钟（含 `test-native-hosts.sh` 2m31s 与 `ci.sh` 2m42s）。
- **下一步**：验收者对 `M-01.1`（圈 `c=1`）独立核验。

### c=1 验收派发 | 主 agent（派发 `M-01.1` 验收者）
- **模型与强度**：主 agent Gemini 4 Neon / High；派发验收者 Gemini 4 Neon / High（`invoke_subagent` `TypeName: "self"`, `Model: "inherit"`）
- **结论**：核实 `M-01.1` 工作者已留检查点提交 `95d631679c35a749e71e5e2575752bfba14403b3` 与「工作者提案」，派发新验收者执行第 1 圈独立复验。
- **本轮用量**：无。
- **活动墙钟**：<1 分钟。
- **下一步**：等待第 1 圈验收者返回结论。

### c=1 | 验收者（`M-01.1`）
- **模型与强度**：Gemini 4 Neon / High
- **结论**：**接受**（`M-01` 保持 `开放`，进度量 `m01_host_items_remaining(down)` 记为 `1`，推进至 `M-01.2`）
- **上一轮预期核对**：
  - 预期 1（`bash scripts/test-native-hosts.sh` 退出码 `0`，新增 `PRISM-P1-01` C11/macOS 回归通过、`WINDOWS_STATIC_OK` 通过且资源严格归零）：**命中**（独立干净克隆实测 `C11_ROUNDTRIP_PASS tests=54` 含 `m01_1_run_once_first_frame_lifecycle_drain`、`MACOS_HOST_PASS tests=118` 含 `m01_1_macos_run_once_first_frame_lifecycle_two_phase_drain`、`WINDOWS_STATIC_OK`、`ct_live=0`/`image_live=0`/`slot_live=0`/`runtime_clean=1`，证据：`evidence/cycle-1/verifier-clean-clone-ci.log`）。
  - 预期 2（`bash scripts/ci.sh` 退出码 `0` 含三后端 `--deny-warn`、`check-docs.sh`、`check-rc-cleanup.sh` `violations=0 unknown=0`、`test-external-app.sh`、符号审计 `moonbit_init=1` 与四只读上游零污染）：**命中**（独立干净克隆实测 `DOCS_CHECK_PASS docs=4 links=59 scanned_files=190 root_pub=1 app_leaks=0`、`RC_CLEANUP_SELF_TEST_PASS cases=24`、`RC_CLEANUP_PASS files=42 audited_structs=35 closure_enums=2 violations=0 unknown=0`、`native 342/342`、`js 336/336`、`wasm-gc 336/336`、`moonbit_init=1 exported=59/59`、`EXTERNAL_APP_INTEGRATION_PASS` 与四只读上游零污染，证据：`evidence/cycle-1/verifier-clean-clone-ci.log`）。
- **设计差异与对抗审查**：`diff approved-d0` 无差异；逐行核查 `src/spine_native/spine_native.mbt`、`platforms/windows/prism_windows_host.{h,cpp}`、`platforms/macos/test_macos_host.m`、`platforms/shared/test_c11_roundtrip.c`、`platforms/windows/test_windows_host.cpp` 与 `scripts/test-native-hosts.sh`，确认 `attach_window_handle` 零提前排空、`drain_window_lifecycle_guarded` FIFO + `is_window_alive` 守卫、Windows `title_wide` 全路径释放、`force` 关闭语义、`imm_ops.associate_context_ex` 零初始化向后兼容、`win_sync_ime_context` 幂等解绑/恢复与既有 Windows IME 单测兼容性均成立，无私有路径或下游业务词汇。
- **本轮预期与预计投入**：
  - 预期 1（`M-01.2`）：Draft PR 已创建，GitHub Actions `windows-latest`/`macos-latest`/`ubuntu-latest` 三平台全绿，且 `windows-latest` 日志实证 `m01_1_windows_run_once_first_frame_lifecycle_and_title_close` 与 `m01_1_windows_readonly_and_non_editor_himc_disassociate` 通过且零泄漏。
  - 预期 2（`M-01.2`）：若因 `windows-latest` 实测修改代码，最新提交在本地 `bash scripts/ci.sh` 与远端三平台 CI 均全绿且四上游零污染；否则远端 HEAD 保持 `95d631679c35a749e71e5e2575752bfba14403b3`。
  - 预计投入：`M-01.2` 工作者活动墙钟 8–15 分钟，验收墙钟 3–5 分钟。
- **偏离**：无。
- **证据位置**：`docs/prism-lifecycle-drain-subtree-shortcuts-and-host-polish/evidence/cycle-1/verifier-clean-clone-ci.log`、`docs/prism-lifecycle-drain-subtree-shortcuts-and-host-polish/prism-lifecycle-drain-subtree-shortcuts-and-host-polish-acceptance.md`、提交 `95d631679c35a749e71e5e2575752bfba14403b3`。
- **本轮用量**：无（环境未报告 token/费用）。
- **活动墙钟**：约 5 分钟（含独立干净克隆全套 `scripts/ci.sh` 2m59s）。
- **下一步**：`M-01.2：推送分支创建 Draft PR 预跑 windows-latest（及三平台）MSVC CI 实测并退休 R-02，标 M-01 待审`。

### c=1 -> c=2 派发前 | 主 agent（派发 `M-01.2` 工作者）
- **模型与强度**：主 agent Gemini 4 Neon / High；派发工作者 Gemini 4 Neon / High（`invoke_subagent` `TypeName: "self"`, `Model: "inherit"`）
- **结论**：第 1 圈验收结论为 `接受`（`cycle: 1/8`，`progress: 2, 1`，`next-step: M-01.2`），派发新工作者执行 `M-01.2`。
- **上一轮预期核对**：命中（第 1 圈验收在干净克隆复跑 `scripts/ci.sh` 全绿，预期 1、预期 2 均命中）。
- **事实交底要点**：当前分支代码检查点为 `95d631679c35a749e71e5e2575752bfba14403b3`；请保持 `docs/prism-lifecycle-drain-subtree-shortcuts-and-host-polish/` 流程文件留于工作区不混入代码 PR 提交（仅在 `windows-latest` CI 发现需代码修复时再建代码检查点提交）；严格遵守轮询检查已注册命令（勿裸跑 `until gh pr checks`）。
- **本轮预期与预计投入**：预期 Draft PR 三平台 CI（尤其 `windows-latest` MSVC + `test_windows_host.exe`）全绿，产出 `evidence/cycle-2/` 证据并标 `M-01` 为 `待审`；预计墙钟 8–15 分钟。
- **本轮用量**：无。
- **活动墙钟**：<1 分钟。
- **下一步**：等待 `M-01.2` 工作者完成并交验。

### c=2 | 工作者（`M-01.2`）
- **模型与强度**：Gemini 4 Neon / High
- **结论**：推送分支至 `origin/prism-lifecycle-drain-subtree-shortcuts-and-host-polish`（`95d631679c35a749e71e5e2575752bfba14403b3`）并创建 Draft PR `#25`（`https://github.com/fluxionlab/prism/pull/25`）；GitHub Actions Run `52264058523` 三平台（`windows-latest`、`macos-latest`、`ubuntu-latest`）全绿（`windows-latest` 首跑一次性通过，零 MSVC 告警，实测通过 `m01_1_windows_run_once_first_frame_lifecycle_and_title_close`、`m01_1_windows_readonly_and_non_editor_himc_disassociate` 与 `WINDOWS_HOST_PASS tests=88` 且零泄漏；`macos-latest` 首跑因 GitHub runner 排队 15m 取消，经 `gh run rerun 52264058523 --failed` 重跑后 8m45s 通过）。保存完整元数据与日志摘录于 `evidence/cycle-2/`，在「工作者提案」中标 `M-01` 为 `待审`，交第 2 圈验收者独立复验。
- **上一轮预期核对**：
  - 预期 1（Draft PR 已创建，GitHub Actions `windows-latest`/`macos-latest`/`ubuntu-latest` 三平台全绿，且 `windows-latest` 日志实证 `m01_1_windows_run_once_first_frame_lifecycle_and_title_close` 与 `m01_1_windows_readonly_and_non_editor_himc_disassociate` 通过且零泄漏）：**命中**（Run `52264058523` Jobs `161633103587`/`161633101199`/`161633173262` 全 `SUCCESS`，证据：`evidence/cycle-2/{pr-25-checks.json,windows-latest-excerpt.log,macos-latest-excerpt.log,ubuntu-latest-excerpt.log}`）。
  - 预期 2（若零修补则远端 PR HEAD 与 `95d631679c35a749e71e5e2575752bfba14403b3` 一致且四上游零污染）：**命中**（`headRefOid: 95d631679c35a749e71e5e2575752bfba14403b3`，四只读上游修改数为 0，证据：`evidence/cycle-2/pr-25-meta.json`）。
- **本轮预期与预计投入**：由第 2 圈验收者复验 `M-01`（含 `R-02` 退休）并给出下一步（预计进入 `M-02.1`）预期。
- **偏离**：无。
- **证据位置**：`docs/prism-lifecycle-drain-subtree-shortcuts-and-host-polish/evidence/cycle-2/{pr-25-meta.json,pr-25-checks.json,run-52264058523.json,windows-latest-job-161633103587.log,windows-latest-excerpt.log,macos-latest-job-161633101199.log,macos-latest-excerpt.log,ubuntu-latest-job-161633173262.log,ubuntu-latest-excerpt.log}`、`docs/prism-lifecycle-drain-subtree-shortcuts-and-host-polish/prism-lifecycle-drain-subtree-shortcuts-and-host-polish-acceptance.md`（「工作者提案」段）。
- **本轮用量**：无（环境未报告 token/费用）。
- **活动墙钟**：约 35 分钟（含 GitHub Actions `macos-latest` 首次排队 15m 取消及重跑排队+执行 ~18m）。
- **下一步**：验收者对 `M-01.2` / `M-01`（圈 `c=2`）独立核验。

### c=2 验收派发 | 主 agent（派发 `M-01.2` / `M-01 待审` 验收者）
- **模型与强度**：主 agent Gemini 4 Neon / High；派发验收者 Gemini 4 Neon / High（`invoke_subagent` `TypeName: "self"`, `Model: "inherit"`）
- **结论**：核实 `M-01.2` 工作者已推送检查点 `95d631679c35a749e71e5e2575752bfba14403b3`、创建 Draft PR `#25` 并写明「工作者提案」（标 `M-01` 为 `待审`），派发新验收者执行第 2 圈独立复验。
- **本轮用量**：无。
- **活动墙钟**：<1 分钟。
- **下一步**：等待第 2 圈验收者返回结论。

### c=2 | 验收者（`M-01.2` / `M-01` 验收）
- **模型与强度**：Gemini 4 Neon / High
- **结论**：**接受**（里程碑 **`M-01`** 标为 **`已完成`**，`milestones: 1/4`；风险 **`R-02`** 标为 **`已退休`**，`risks: 2/4`；`current-milestone` 切换至 **`M-02`**，进度量换量为 `m02_core_groups_remaining(down): 3`，推进至 `M-02.1`）
- **上一轮预期核对**：
  - 预期 1（Draft PR 已创建，GitHub Actions `windows-latest`/`macos-latest`/`ubuntu-latest` 三平台全绿，且 `windows-latest` 日志实证 `m01_1_windows_run_once_first_frame_lifecycle_and_title_close` 与 `m01_1_windows_readonly_and_non_editor_himc_disassociate` 通过且零泄漏）：**命中**（独立实时查询 `gh pr view 25`、`gh pr checks 25`、`gh run view 52264058523` 与全部 3 平台作业日志，与本地 `evidence/cycle-2/` 逐字节一致 `WIN_LOG_MATCH=1`；`windows-latest` Job `161633103587` MSVC `-W4 -WX` 零警告通过，`C11_ROUNDTRIP_PASS tests=54`、`m01_1_windows_run_once_first_frame_lifecycle_and_title_close`、`m01_1_windows_readonly_and_non_editor_himc_disassociate` 与 `WINDOWS_HOST_PASS tests=88 runtime_clean=1` 全绿，零泄漏；`macos-latest` Job `161633101199` 与 `ubuntu-latest` Job `161633173262` 同步 `SUCCESS`）。
  - 预期 2（零代码修补时远端 PR HEAD 与 `95d631679c35a749e71e5e2575752bfba14403b3` 一致且四只读上游零污染）：**命中**（`headRefOid == 95d631679c35a749e71e5e2575752bfba14403b3`，四上游 `git status --porcelain` 均为空）。
- **里程碑 `待审` 完整核验与换量理由**：
  - `diff approved-d0` 仅含状态头推进，未触及冻结项。
  - 在 `/tmp/prism-verify-c2.*` 独立干净克隆（提交 `95d631679c35a749e71e5e2575752bfba14403b3`）完整复跑 `bash scripts/ci.sh`（3m4s，退出码 `0`，含 `test-native-hosts.sh` 与全套门禁，证据：`evidence/cycle-2/verifier-clean-clone-ci.log`），结合远端三平台 CI 实测，`M-01` 全部验收命令与契约 `C-01`（`PRISM-P1-01`/`PRISM-P1-02`）全部满足。
  - 进度量换量理由：`m01_host_items_remaining(down)` 已到达终点 `0` 且 `M-01` 已完成，进入 `M-02` 时按设计第 6 节换量为 `m02_core_groups_remaining(down): 3`（对应 `M-02.1`/`M-02.2`/`M-02.3` 三个核心框架原语组）。
- **本轮预期与预计投入**：
  - 预期 1（`M-02.1`）：`src/focus/` 与 `src/app/` 新增原语（`ShortcutScope::subtree`、`ShortcutPhase::AfterBubble`、`BoxBuilder::{focus_group, focusable, tab_index}`）及要求 3 完整交互矩阵单测在 `native`/`js`/`wasm-gc` 三后端经 `moon check --deny-warn` 与 `moon test` 全绿。
  - 预期 2（`M-02.1`）：`bash scripts/update-mbti.sh` 后 `.mbti` 零漂移，`bash scripts/check-docs.sh`（`root_pub=1 app_leaks=0`）与 `bash scripts/check-rc-cleanup.sh`（`violations=0 unknown=0`）全绿，四只读上游零污染。
  - 预计投入：`M-02.1` 工作者活动墙钟 10–15 分钟，验收墙钟 4–6 分钟。
- **偏离**：无。
- **证据位置**：`docs/prism-lifecycle-drain-subtree-shortcuts-and-host-polish/evidence/cycle-2/{verifier-clean-clone-ci.log,pr-25-meta.json,pr-25-checks.json,windows-latest-job-161633103587.log,macos-latest-job-161633101199.log,ubuntu-latest-job-161633173262.log}`、`docs/prism-lifecycle-drain-subtree-shortcuts-and-host-polish/prism-lifecycle-drain-subtree-shortcuts-and-host-polish-acceptance.md`。
- **本轮用量**：无（环境未报告 token/费用）。
- **活动墙钟**：约 5 分钟（含独立干净克隆全套 `scripts/ci.sh` 3m4s 与实时 GitHub PR/Actions 日志核验）。
- **下一步**：`M-02.1：子树焦点作用域构造器（ShortcutScope::subtree）、ShortcutPhase::AfterBubble 与 BoxBuilder 容器焦点原语（focus_group/focusable/tab_index）`。

### c=2 -> c=3 派发前 | 主 agent（派发 `M-02.1` 工作者）
- **模型与强度**：主 agent Gemini 4 Neon / High；派发工作者 Gemini 4 Neon / High（`invoke_subagent` `TypeName: "self"`, `Model: "inherit"`）
- **结论**：第 2 圈验收结论为 `接受`（`M-01` 已标 `已完成`，`R-02` 已退休，`milestones: 1/4`，`risks: 2/4`，`cycle: 2/8`，`next-step: M-02.1`），派发新工作者执行 `M-02.1`。
- **上一轮预期核对**：命中（第 2 圈独立核验 Draft PR `#25` 三平台全绿与干净克隆 `scripts/ci.sh` 全绿，预期 1、预期 2 均命中）。
- **事实交底要点**：① `src/focus/types.mbt:276-280`（`ShortcutScope` 3 变体保持不变，增 `ShortcutScope::subtree` 与 `ShortcutPhase`）；② `src/focus/manager.mbt:1089, 1137, 2935-2980, 3102-3431`（抽共享快捷键阶段派发函数，`AfterBubble` 在 Phase 2d 之后、Phase 3 之前触发，无焦点 `path_len == 0` 时亦匹配 `Global`/`Trap`）；③ `src/app/facade.mbt:824-870`（`ViewCtx::register_shortcut` / `register_command_shortcut` 透传可选 `target?`/`phase?`）；④ `src/app/blueprint.mbt:825-860, 2242-2603`（`BoxBuilder` 增 `focus_group()`、`focusable(Bool)`、`tab_index(Int32)`，支持空白背景 `PointerDown` 聚焦且不抢占可聚焦子控件焦点，并保持 `check-rc-cleanup.sh` 0 违规）。
- **本轮预期与预计投入**：预期 `M-02.1` 代码与完整交互矩阵三后端单测零警告全绿，`.mbti` 零漂移，`check-rc-cleanup.sh` `violations=0 unknown=0`，提交检查点（保持 `M-02` `开放`）；预计工作者墙钟 10–15 分钟。
- **本轮用量**：无。
- **活动墙钟**：<1 分钟。
- **下一步**：等待 `M-02.1` 工作者完成并交验。

### c=3 | 工作者（`M-02.1`）
- **模型与强度**：Gemini 4 Neon / High
- **结论**：完成 `M-02.1` 实现与三后端回归单测（`ShortcutScope::subtree`、`ShortcutPhase::AfterBubble`、`ViewCtx::register_shortcut`/`register_command_shortcut` `phase~` 透传、`BoxBuilder::{focus_group, focusable, tab_index}`），通过三后端 `moon check --deny-warn`、`moon test`、`update-mbti.sh`、`check-docs.sh` 与 `check-rc-cleanup.sh`，提交检查点 `9bdd9776d6ad395d484a3ac4bbe99da3eee7eae7`（保持 `M-02` 为 `开放`），交第 3 圈验收者独立复验。
- **上一轮预期核对**：
  - 预期 1（`src/focus/` 与 `src/app/` 新增原语及要求 3 完整交互矩阵单测在 `native`/`js`/`wasm-gc` 三后端经 `moon check --deny-warn` 与 `moon test` 全绿）：**命中**（`native 347/347`、`js 341/341`、`wasm-gc 341/341`，零告警，证据：`evidence/cycle-3/m02-1-gates.log`）。
  - 预期 2（`bash scripts/update-mbti.sh` 后 `.mbti` 零漂移，`bash scripts/check-docs.sh` `root_pub=1 app_leaks=0` 与 `bash scripts/check-rc-cleanup.sh` `violations=0 unknown=0` 全绿，四只读上游零污染）：**命中**（`DOCS_CHECK_PASS docs=4 links=59 scanned_files=192 root_pub=1 app_leaks=0`、`RC_CLEANUP_SELF_TEST_PASS cases=24`、`RC_CLEANUP_PASS files=42 audited_structs=35 closure_enums=2 violations=0 unknown=0`、四只读上游均 `CLEAN`，证据：`evidence/cycle-3/m02-1-gates.log`）。
- **本轮预期与预计投入**：由第 3 圈验收者独立复验 `M-02.1` 后给出下一步（`M-02.2`）预期。
- **偏离**：无。
- **证据位置**：`docs/prism-lifecycle-drain-subtree-shortcuts-and-host-polish/evidence/cycle-3/m02-1-gates.log`、`docs/prism-lifecycle-drain-subtree-shortcuts-and-host-polish/prism-lifecycle-drain-subtree-shortcuts-and-host-polish-acceptance.md`（「工作者提案」段）、提交 `9bdd9776d6ad395d484a3ac4bbe99da3eee7eae7`。
- **本轮用量**：无（环境未报告 token/费用）。
- **活动墙钟**：约 11 分钟。
- **下一步**：验收者对 `M-02.1`（圈 `c=3`）独立核验。

### c=3 验收派发 | 主 agent（派发 `M-02.1` 验收者）
- **模型与强度**：主 agent Gemini 4 Neon / High；派发验收者 Gemini 4 Neon / High（`invoke_subagent` `TypeName: "self"`, `Model: "inherit"`）
- **结论**：核实 `M-02.1` 工作者已留检查点提交 `9bdd9776d6ad395d484a3ac4bbe99da3eee7eae7` 与「工作者提案」，派发新验收者执行第 3 圈独立复验。
- **本轮用量**：无。
- **活动墙钟**：<1 分钟。
- **下一步**：等待第 3 圈验收者返回结论。

### c=3 | 验收者（`M-02.1`）
- **模型与强度**：Gemini 4 Neon / High
- **结论**：**接受**（`M-02` 保持 `开放`，进度量 `m02_core_groups_remaining(down)` 记为 `2`，推进至 `M-02.2`）
- **上一轮预期核对**：
  - 预期 1（`src/focus/` 与 `src/app/` 新增原语及要求 3 完整交互矩阵单测在 `native`/`js`/`wasm-gc` 三后端经 `moon check --deny-warn` 与 `moon test` 全绿）：**命中**（独立干净克隆提交 `9bdd9776d6ad395d484a3ac4bbe99da3eee7eae7` 实测 `moon check --deny-warn` 三后端全零警告，`moon test` `native 347/347`、`js 341/341`、`wasm-gc 341/341` 全绿，覆盖全部 6 项矩阵分支与 200 轮同构长稳回归，证据：`evidence/cycle-3/verifier-clean-clone-m02-1.log`）。
  - 预期 2（`bash scripts/update-mbti.sh` 后 `.mbti` 零漂移，`bash scripts/check-docs.sh` `root_pub=1 app_leaks=0` 与 `bash scripts/check-rc-cleanup.sh` `violations=0 unknown=0` 全绿，四只读上游零污染）：**命中**（独立干净克隆实测 `update-mbti.sh && git diff --exit-code` 零漂移、`DOCS_CHECK_PASS docs=4 links=59 scanned_files=192 root_pub=1 app_leaks=0`、`RC_CLEANUP_SELF_TEST_PASS cases=24`、`RC_CLEANUP_PASS files=42 audited_structs=35 closure_enums=2 violations=0 unknown=0`、`moon build --target native ./src/spine_native` 通过、四只读上游 `0 dirty`，证据：`evidence/cycle-3/verifier-clean-clone-m02-1.log`）。
- **设计差异与对抗审查**：`diff approved-d0` 仅含 `M-01` 完成后的状态头推进与 `R-02` 退休记录，未触及冻结项；逐行核查 `src/focus/{types,manager}.mbt`、`src/app/{facade,blueprint}.mbt` 及 5 项新增单测，确认 `ShortcutScope` 3 变体向后兼容、`ShortcutPhase` derive 一致性、`AfterBubble` 阶段排序与 `path_len == 0` / IME / `editor_filter`（含 Windows `AltGr`）/ `FocusTrap` / `MenuBar` 协作、`BoxBuilder::{focus_group, focusable, tab_index}` 的 `Container` 视觉透明升格与回退、左键空白点击聚焦不抢占更深有效可聚焦子控件焦点以及 `focusable(false)`/`scope.on_cleanup` 监听注销零泄漏均成立，无下游业务词与私有路径。
- **本轮预期与预计投入**：
  - 预期 1（`M-02.2`）：`src/widgets/` 与 `src/app/` 新增 `SplitPane` `max_second` 与 `Popover`/`Tooltip` `auto_size` 折行及打开期重测修复及对应回归单测（含 `R-03` 静止帧 `is_noop()` 断言）在 `native`/`js`/`wasm-gc` 三后端经 `moon check --deny-warn` 与 `moon test` 全绿。
  - 预期 2（`M-02.2`）：`bash scripts/update-mbti.sh` 后 `.mbti` 零漂移，`bash scripts/check-docs.sh`（`root_pub=1 app_leaks=0`）与 `bash scripts/check-rc-cleanup.sh`（`violations=0 unknown=0`）全绿，`moon build --target native ./src/spine_native` 通过，四只读上游零污染。
  - 预计投入：`M-02.2` 工作者活动墙钟 10–15 分钟，验收墙钟 4–6 分钟。
- **偏离**：无。
- **证据位置**：`docs/prism-lifecycle-drain-subtree-shortcuts-and-host-polish/evidence/cycle-3/verifier-clean-clone-m02-1.log`、`docs/prism-lifecycle-drain-subtree-shortcuts-and-host-polish/prism-lifecycle-drain-subtree-shortcuts-and-host-polish-acceptance.md`、提交 `9bdd9776d6ad395d484a3ac4bbe99da3eee7eae7`。
- **本轮用量**：无（环境未报告 token/费用）。
- **活动墙钟**：约 4 分钟。
- **下一步**：`M-02.2：SplitPane max_second 对称限宽与 Popover/Tooltip auto_size 多行折行及打开期重测修复（含退休 R-03）`。

### c=3 -> c=4 派发前 | 主 agent（派发 `M-02.2` 工作者）
- **模型与强度**：主 agent Gemini 4 Neon / High；派发工作者 Gemini 4 Neon / High（`invoke_subagent` `TypeName: "self"`, `Model: "inherit"`）
- **结论**：第 3 圈验收结论为 `接受`（`cycle: 3/8`，`progress: 3, 2`，`next-step: M-02.2`），派发新工作者执行 `M-02.2`。
- **上一轮预期核对**：命中（第 3 圈独立干净克隆全绿，预期 1、预期 2 均命中）。
- **事实交底要点**：① `src/widgets/split_pane.mbt:36-115, 161-285, 1098-1237` 与 `src/app/facade.mbt:934-996`（`SplitPaneConfig.max_second` 对称限宽，覆盖 `First`/`Second` 锚定、水平/垂直、拖拽、`set_first_size`/`set_second_size`、缩放与 `set_second_visible`）；② `src/widgets/popover.mbt:292-399, 524-535, 664-725`、`src/widgets/tooltip.mbt:406-508, 636-652, 929-1000`、`src/widgets/overlay.mbt:117-132, 686-702` 与 `src/app/session.mbt:968-975, 1035-1055`（收紧宽度时不锁预折行单行高，交叉轴上限遵循 `compute_auto_size_max_bounds`；打开期内容响应式更新及 `reposition` 时放宽重测且保证 2-pass 有界收敛与后续空闲帧 `is_noop()`）。
- **本轮预期与预计投入**：预期 `M-02.2` 代码与回归单测（含 `R-03` 静止帧 `is_noop()` 与动态变长/变短重测）三后端零警告全绿，`.mbti` 零漂移，`check-rc-cleanup.sh` 零违规，提交检查点（保持 `M-02` `开放`）；预计工作者墙钟 10–15 分钟。
- **本轮用量**：无。
- **活动墙钟**：<1 分钟。
- **下一步**：等待 `M-02.2` 工作者完成并交验。

### c=4 | 工作者（`M-02.2`）
- **模型与强度**：Gemini 4 Neon / High
- **结论**：完成 `M-02.2` 实现与三后端回归单测（`SplitPaneConfig.max_second` 与 `@app.split_pane` 透传对称限宽、`Popover`/`Tooltip` `auto_size` 交叉轴不锁单行高与打开期脏布局/`reposition()` 放宽重测、有界收敛与空闲帧 `DisplayFrame::is_noop()` / 0 布局补丁），通过三后端 `moon check --deny-warn`、`moon test`、`update-mbti.sh`、`check-docs.sh`、`check-rc-cleanup.sh` 与 `spine_native` 构建，提交检查点 `ec5a5b063f1376f04cf6c2f27a2b4f490dcae582`（保持 `M-02` 为 `开放`），交第 4 圈验收者独立复验（含 `R-03` 退休复验）。
- **上一轮预期核对**：
  - 预期 1（`src/widgets/` 与 `src/app/` 新增 `SplitPane` `max_second` 与 `Popover`/`Tooltip` `auto_size` 折行及打开期重测修复及对应回归单测含 `R-03` 静止帧 `is_noop()` 断言在 `native`/`js`/`wasm-gc` 三后端经 `moon check --deny-warn` 与 `moon test` 全绿）：**命中**（`native 351/351`、`js 345/345`、`wasm-gc 345/345`，零告警，证据：`evidence/cycle-4/m02-2-gates.log`）。
  - 预期 2（`bash scripts/update-mbti.sh` 后 `.mbti` 零漂移，`bash scripts/check-docs.sh` `root_pub=1 app_leaks=0` 与 `bash scripts/check-rc-cleanup.sh` `violations=0 unknown=0` 全绿，`moon build --target native ./src/spine_native` 通过，四只读上游零污染）：**命中**（`DOCS_CHECK_PASS docs=4 links=59 scanned_files=194 root_pub=1 app_leaks=0`、`RC_CLEANUP_SELF_TEST_PASS cases=24`、`RC_CLEANUP_PASS files=42 audited_structs=35 closure_enums=2 violations=0 unknown=0`、`spine_native` 构建通过、四只读上游均 `UPSTREAM_CLEAN`，证据：`evidence/cycle-4/m02-2-gates.log`）。
- **本轮预期与预计投入**：由第 4 圈验收者独立复验 `M-02.2`（及 `R-03` 退休）后给出下一步（`M-02.3`）预期。
- **偏离**：无。
- **证据位置**：`docs/prism-lifecycle-drain-subtree-shortcuts-and-host-polish/evidence/cycle-4/m02-2-gates.log`、`docs/prism-lifecycle-drain-subtree-shortcuts-and-host-polish/prism-lifecycle-drain-subtree-shortcuts-and-host-polish-acceptance.md`（「工作者提案」段）、提交 `ec5a5b063f1376f04cf6c2f27a2b4f490dcae582`。
- **本轮用量**：无（环境未报告 token/费用）。
- **活动墙钟**：约 13 分钟。
- **下一步**：验收者对 `M-02.2`（圈 `c=4`）独立核验。

### c=4 验收派发 | 主 agent（派发 `M-02.2` 验收者）
- **模型与强度**：主 agent Gemini 4 Neon / High；派发验收者 Gemini 4 Neon / High（`invoke_subagent` `TypeName: "self"`, `Model: "inherit"`）
- **结论**：核实 `M-02.2` 工作者已留检查点提交 `ec5a5b063f1376f04cf6c2f27a2b4f490dcae582` 与「工作者提案」，派发新验收者执行第 4 圈独立复验。
- **本轮用量**：无。
- **活动墙钟**：<1 分钟。
- **下一步**：等待第 4 圈验收者返回结论。


### c=4 | 验收者（`M-02.2`）
- **模型与强度**：Gemini 4 Neon / High
- **结论**：**接受**（退休 `R-03`，`risks: 3/4`；`M-02` 保持 `开放`，进度量 `m02_core_groups_remaining(down)` 记为 `1`，推进至 `M-02.3`）
- **上一轮预期核对**：
  - 预期 1（`src/widgets/` 与 `src/app/` 新增 `SplitPane` `max_second` 与 `Popover`/`Tooltip` `auto_size` 折行及打开期重测修复及对应回归单测含 `R-03` 静止帧 `is_noop()` 断言在 `native`/`js`/`wasm-gc` 三后端经 `moon check --deny-warn` 与 `moon test` 全绿）：**命中**（独立干净克隆提交 `ec5a5b063f1376f04cf6c2f27a2b4f490dcae582` 实测 `moon check --deny-warn` 三后端零警告，`moon test` `native 351/351`、`js 345/345`、`wasm-gc 345/345` 全绿，覆盖 200 轮同构长稳与全部新增 4 项单测，证据：`evidence/cycle-4/verifier-clean-clone-m02-2.log`）。
  - 预期 2（`bash scripts/update-mbti.sh` 后 `.mbti` 零漂移，`bash scripts/check-docs.sh` `root_pub=1 app_leaks=0` 与 `bash scripts/check-rc-cleanup.sh` `violations=0 unknown=0` 全绿，`moon build --target native ./src/spine_native` 通过，四只读上游零污染）：**命中**（独立干净克隆实测 `MBTI_ZERO_DRIFT_OK`、`DOCS_CHECK_PASS docs=4 links=59 scanned_files=194 root_pub=1 app_leaks=0`、`RC_CLEANUP_SELF_TEST_PASS cases=24`、`RC_CLEANUP_PASS files=42 audited_structs=35 closure_enums=2 violations=0 unknown=0`、`spine_native.a` 构建成功、`ALL_UPSTREAMS_CLEAN`，证据：`evidence/cycle-4/verifier-clean-clone-m02-2.log`）。
- **设计差异与对抗审查**：`diff approved-d0` 未触及固定约束 6 的冻结项；逐行核查 `src/widgets/{split_pane,overlay,popover,tooltip}.mbt`、`src/app/{facade,session}.mbt`、`.deps/layout/src/tree/tree.mbt`（确认 `LayoutTree::is_dirty` 包含 `has_dirty_descendant` 且 `set_text`/`invalidate_text_measurement` 沿父链传播至 `panel_layout`）及 4 项新增单测，确认 `SplitPaneConfig.max_second` 与 `max_first` 数学严格对偶、`@app.split_pane` 完整透传 15 项字段、`Popover`/`Tooltip` 收紧宽度时交叉轴保持 `compute_auto_size_max_bounds` 上限不锁单行高、打开期脏布局与 `reposition()` 放宽重测仅在 Pass 0 前触发（不入收敛循环，避免振荡）且收敛后连续空闲帧 `layout_patches=0`/`text_measure_calls=0`/`is_noop=true`，`OverlayLayer.auto_size_prepare_hooks` 双路径清零，无下游业务词与私有路径；`R-03` 正式退休。
- **本轮预期与预计投入**：
  - 预期 1（`M-02.3`）：`src/app/` 与 `src/editor/` 完成 `MountedTextEditor::{resync_bound_value, dispose}` 与 `ed_scope` 双向销毁、同帧多槽焦点回退合并、`BoxBuilder::a11y`/`children` 链式顺序等价实现及三后端回归单测，通过 `bash scripts/update-mbti.sh`（`.mbti` 零漂移）与完整 `bash scripts/ci.sh` 全绿。
  - 预期 2（`M-02.3`）：`R-04` 实证 `RC_CLEANUP_PASS violations=0 unknown=0` 与双向销毁严格零残留，`M-02` 标为 `待审`，四只读上游零污染。
  - 预计投入：`M-02.3` 工作者活动墙钟 15–22 分钟，验收墙钟 6–10 分钟。
- **偏离**：无。
- **证据位置**：`docs/prism-lifecycle-drain-subtree-shortcuts-and-host-polish/evidence/cycle-4/verifier-clean-clone-m02-2.log`、`docs/prism-lifecycle-drain-subtree-shortcuts-and-host-polish/prism-lifecycle-drain-subtree-shortcuts-and-host-polish-acceptance.md`、提交 `ec5a5b063f1376f04cf6c2f27a2b4f490dcae582`。
- **本轮用量**：无（环境未报告 token/费用）。
- **活动墙钟**：约 3 分钟。
- **下一步**：`M-02.3：MountedTextEditor 重同步与专属子作用域双向销毁、同帧多槽焦点回退合并与 BoxBuilder::a11y 链式顺序等价（含退休 R-04 并标 M-02 待审）`。

### c=4 -> c=5 派发前 | 主 agent（派发 `M-02.3` 工作者）
- **模型与强度**：主 agent Gemini 4 Neon / High；派发工作者 Gemini 4 Neon / High（`invoke_subagent` `TypeName: "self"`, `Model: "inherit"`）
- **结论**：第 4 圈验收结论为 `接受`（`R-03` 已退休，`risks: 3/4`，`cycle: 4/8`，`progress: 3, 2, 1`，`next-step: M-02.3`），派发新工作者执行 `M-02.3`（`M-02` 收尾步）。
- **上一轮预期核对**：命中（第 4 圈独立干净克隆全绿，`R-03` 退休，预期 1、预期 2 均命中）。
- **事实交底要点**：① `src/app/facade.mbt:1080-1129, 1344-1445`、`src/app/blueprint.mbt:868-954`、`src/editor/view.mbt:576-632`（`text_editor` 专属 `ed_scope`、与 `TextEditorView::dispose()` 双向幂等销毁联动、`resync_bound_value` 遵守 IME 保护与 `check-rc-cleanup.sh` 零违规）；② `src/app/session.mbt:535, 1020, 1040, 1095, 1125, 1154, 1200` 与 `src/focus/manager.mbt:432-450`（含 `N-03`，`scheduler.flush()` 统一包裹 `with_deferred_focus_fallback`）；③ `src/app/dynamic_slots.mbt:1-140, 890-1390`、`src/app/blueprint.mbt:2242-2603`、`src/a11y/tree.mbt:789`（以 `TreeSlotNode[@a11y.A11yNodeId]` 为物理无障碍父节点单一权威，`effective_a11y_parent` + `reparent_group` + `A11yTree::reparent_node`）；④ 本步为 `M-02` 末步，须运行完整 `bash scripts/ci.sh` 后标 `M-02` 为 `待审`。
- **本轮预期与预计投入**：预期 `M-02.3` 全部代码、单测与完整 `scripts/ci.sh`（含 `RC_CLEANUP_PASS violations=0 unknown=0`）全绿，退休 `R-04`，标 `M-02` 为 `待审`；预计工作者墙钟 15–22 分钟。
- **本轮用量**：无。
- **活动墙钟**：<1 分钟。
- **下一步**：等待 `M-02.3` 工作者完成并交验。

### c=5 | 工作者（`M-02.3`）
- **模型与强度**：Gemini 4 Neon / High
- **结论**：完成 `M-02.3` 实现与三后端回归单测（`MountedTextEditor::{resync_bound_value, dispose}` 与 `ed_scope` 双向幂等销毁、`TextEditorView::new` `dispose_owner_scope`、`AppSession` 初始挂载/收敛循环/`render_frame_wire` 全路径 `with_deferred_focus_fallback` 包裹 `scheduler.flush()`、`TreeSlotNode::{effective_a11y_parent, reparent_group}` 与 `BoxBuilder::a11y`/`children` 双向顺序等价），通过 `moon fmt --check ./src README.mbt.md src/guide.mbt.md`、`bash scripts/update-mbti.sh` 与完整 `bash scripts/ci.sh`（全绿，含 `RC_CLEANUP_PASS violations=0 unknown=0` 退休 `R-04` 证据与四只读上游零污染），提交检查点 `55f72c6e49b138f62ef0f8b0b8cae1a8218254e4`，在「工作者提案」标 `M-02` 为 `待审`（不标 `已完成`），交第 5 圈验收者独立复验。
- **上一轮预期核对**：
  - 预期 1（`src/app/` 与 `src/editor/` 完成 `MountedTextEditor::{resync_bound_value, dispose}` 与 `ed_scope` 双向销毁、同帧多槽焦点回退合并、`BoxBuilder::a11y`/`children` 链式顺序等价实现及三后端回归单测，通过 `bash scripts/update-mbti.sh` `.mbti` 零漂移与完整 `bash scripts/ci.sh` 全绿）：**命中**（`native 357/357`、`js 351/351`、`wasm-gc 351/351`、`C11_ROUNDTRIP_PASS tests=54`、`MACOS_HOST_PASS tests=118`、`WINDOWS_STATIC_OK`、`EXTERNAL_APP_INTEGRATION_PASS`、`All prism CI gates passed`，证据：`evidence/cycle-5/ci.log`）。
  - 预期 2（`R-04` 实证 `RC_CLEANUP_PASS violations=0 unknown=0` 与双向销毁严格零残留，`M-02` 标为 `待审`，四只读上游零污染）：**命中**（`RC_CLEANUP_SELF_TEST_PASS cases=24`、`RC_CLEANUP_PASS files=42 audited_structs=35 closure_enums=2 violations=0 unknown=0`、白盒与黑盒双向销毁断言 `core.editors/pre_a11y_hooks/text_nodes/a11y_slot_roots` 归零与 `is_strictly_clean() == true`、四只读上游全 `CLEAN`，证据：`evidence/cycle-5/ci.log`）。
- **本轮预期与预计投入**：由第 5 圈验收者独立复验 `M-02`（含 `R-04` 退休）并给出下一步（预计 `M-03.1`）预期。
- **偏离**：无。
- **证据位置**：`docs/prism-lifecycle-drain-subtree-shortcuts-and-host-polish/evidence/cycle-5/ci.log`、`docs/prism-lifecycle-drain-subtree-shortcuts-and-host-polish/prism-lifecycle-drain-subtree-shortcuts-and-host-polish-acceptance.md`（「工作者提案」段）、提交 `55f72c6e49b138f62ef0f8b0b8cae1a8218254e4`。
- **本轮用量**：无（环境未报告 token/费用）。
- **活动墙钟**：约 16 分钟（含完整 `bash scripts/ci.sh` 2m56s）。
- **下一步**：验收者对 `M-02.3` / `M-02`（圈 `c=5`）独立核验。

### c=5 验收派发 | 主 agent（派发 `M-02.3` / `M-02 待审` 验收者）
- **模型与强度**：主 agent Gemini 4 Neon / High；派发验收者 Gemini 4 Neon / High（`invoke_subagent` `TypeName: "self"`, `Model: "inherit"`）
- **结论**：核实 `M-02.3` 工作者已留检查点提交 `55f72c6e49b138f62ef0f8b0b8cae1a8218254e4` 与「工作者提案」（标 `M-02` 为 `待审`），派发新验收者执行第 5 圈独立复验。
- **本轮用量**：无。
- **活动墙钟**：<1 分钟。
- **下一步**：等待第 5 圈验收者返回结论。


### c=5 | 验收者（`M-02.3` / `M-02` 里程碑验收）
- **模型与强度**：Gemini 4 Neon / High
- **结论**：**接受**（退休 `R-04`，`risks: 4/4`；`M-02` 标为 `已完成`，`milestones: 2/4`；进度量 `m02_core_groups_remaining(down)` 记为 `0` 后切换至 `M-03` 进度量 `m03_polish_items_remaining(down): 2`，推进至 `M-03.1`）
- **上一轮预期核对**：
  - 预期 1（`src/app/` 与 `src/editor/` 完成 `MountedTextEditor::{resync_bound_value, dispose}` 与 `ed_scope` 双向销毁、同帧多槽焦点回退合并、`BoxBuilder::a11y`/`children` 链式顺序等价实现及三后端回归单测，通过 `bash scripts/update-mbti.sh` `.mbti` 零漂移与完整 `bash scripts/ci.sh` 全绿）：**命中**（独立干净克隆提交 `55f72c6e49b138f62ef0f8b0b8cae1a8218254e4` 实测 `FMT_ALL_OK`、`MBTI_ZERO_DRIFT_OK`、`DOCS_CHECK_PASS docs=4 links=59 scanned_files=195 root_pub=1 app_leaks=0`、`moon check --deny-warn` 三后端零警告、`moon test` `native 357/357` / `js 351/351` / `wasm-gc 351/351`、`C11_ROUNDTRIP_PASS tests=54`、`MACOS_HOST_PASS tests=118`、2 项 `MACOS_DEMO_SMOKE_PASS`、`WINDOWS_STATIC_OK`、`EXTERNAL_APP_INTEGRATION_PASS`、`All prism CI gates passed`，证据：`evidence/cycle-5/verifier-clean-clone-m02-3.log`）。
  - 预期 2（`R-04` 实证 `RC_CLEANUP_PASS violations=0 unknown=0` 与双向销毁严格零残留，`M-02` 标为 `待审`，四只读上游零污染）：**命中**（独立干净克隆实测 `RC_CLEANUP_SELF_TEST_PASS cases=24`、`RC_CLEANUP_PASS files=42 audited_structs=35 closure_enums=2 violations=0 unknown=0`，`RegisteredEditor` 归类 `[OK:container-owned-entry]` 且 `bind_value_getter` 使用 `@delta.ScopedCell` 并在 `scope.on_cleanup` 显式 `.clear()`，双向销毁白盒/黑盒回归验证 `core.editors`/`pre_a11y_hooks`/`text_nodes`/`a11y_slot_roots` 归零及 `is_strictly_clean() == true`，四只读上游均 `0 dirty`，证据：`evidence/cycle-5/verifier-clean-clone-m02-3.log`）。
- **设计差异与对抗审查**：`diff approved-d0` 未触及固定约束 6 的冻结项；逐行核查 `src/editor/view.mbt`、`src/app/{facade,blueprint,dynamic_slots,session}.mbt`、`src/a11y/tree.mbt` 及新增 6 项回归单测，确认 `TextEditorView::new(..., dispose_owner_scope~ : Bool = false)` 与 `ed_scope` 双向销毁防重入幂等、`MountedTextEditor::resync_bound_value` 经 `rt.untrack` + `apply_external_text` 保护活跃 IME 且不递增 `internal_text_change_seqs`（零误触发 `on_change`/`on_input`）、`AppSession` 初始挂载/收敛循环（含 `N-03`）/`render_frame_wire` 全路径 `scheduler.flush()` 统一包裹 `with_deferred_focus_fallback`、`TreeSlotNode::{effective_a11y_parent, reparent_group}` 在 `BoxBuilder::a11y` 与 `children` 双向顺序/多次调用/二次重声明/透传盒与全部 4 类动态槽下保持精确父子结构与 `leaf_count`；无下游业务词与私有路径；`R-04` 正式退休，`M-02` 全部里程碑门禁通过。
- **本轮预期与预计投入**：
  - 预期 1（`M-03.1`）：`platforms/macos/prism_macos_host.m` 与 `test_macos_host.m` 完成三明治层 `PointerMove` 去重与未遮挡原生槽外部光标保护及定向回归，完整 `bash scripts/ci.sh` 全绿且全资源归零。
  - 预期 2（`M-03.1`）：`README.mbt.md`、`scripts/check-docs.sh`、`src/guide.mbt.md` 与 `docs/agent-project-profile.md` 完成改造与刷新，`bash scripts/check-docs.sh` 输出 `DOCS_CHECK_PASS docs=5 ... canonical_urls=<n> (>0) ... root_pub=1 app_leaks=0`，4 类负向正反对照夹具全部拒收、真实仓库通过，证据落盘 `evidence/cycle-6/`，`M-03` 标为 `待审`，四只读上游零污染。
  - 预计投入：`M-03.1` 工作者活动墙钟 15–25 分钟，验收墙钟 6–10 分钟。
- **偏离**：无。
- **证据位置**：`docs/prism-lifecycle-drain-subtree-shortcuts-and-host-polish/evidence/cycle-5/verifier-clean-clone-m02-3.log`、`docs/prism-lifecycle-drain-subtree-shortcuts-and-host-polish/prism-lifecycle-drain-subtree-shortcuts-and-host-polish-acceptance.md`、提交 `55f72c6e49b138f62ef0f8b0b8cae1a8218254e4`。
- **本轮用量**：无（环境未报告 token/费用）。
- **活动墙钟**：约 5 分钟（含独立干净克隆完整 `scripts/ci.sh` 3m05s）。
- **下一步**：`M-03.1：macOS 三明治层 NSTrackingArea 去重与未遮挡原生槽光标保护、README 规范 URL 改写、增强版 check-docs.sh（含正反对照）及文档刷新（标 M-03 待审）`。

### c=5 -> c=6 派发前 | 主 agent（派发 `M-03.1` 工作者）
- **模型与强度**：主 agent Gemini 4 Neon / High；派发工作者 Gemini 4 Neon / High（`invoke_subagent` `TypeName: "self"`, `Model: "inherit"`）
- **结论**：第 5 圈验收结论为 `接受`（`R-04` 已退休 `risks: 4/4`，`M-02` 已标 `已完成` `milestones: 2/4`，`cycle: 5/8`，`current-milestone: M-03`，`next-step: M-03.1`），派发新工作者执行 `M-03.1`。
- **上一轮预期核对**：命中（第 5 圈独立干净克隆完整 `scripts/ci.sh` 全绿，`R-04` 退休，预期 1、预期 2 均命中）。
- **事实交底要点**：① `platforms/macos/prism_macos_host.{h,m}`：`PrismHostView`（`L1425-1431, 1596-1642`）、`PrismOverlayHostView`（`L2667-2870`）、`macos_apply_cursor`（`L5274-5295`），注意同时兼容真实双 `NSTrackingArea` 投递与既有 `test_macos_host.m` 断言，并在 `PrismHostView::dealloc` 清理 `trackingArea`；② `README.mbt.md`（与 `src/README.mbt.md` 软链一致）改写跨目录链接（含 `<a href="src/guide.mbt.md">` 与 Markdown 相对链接）为 `https://github.com/fluxionlab/prism/blob/main/<repo-rel-path>`；③ `scripts/check-docs.sh` 纳入 `src/guide.mbt.md`（`docs=5`）、扩展 HTML `href`/`src` 及仓库规范 GitHub/raw URL 本地路径存在性校验（输出非零 `canonical_urls=<n>`）并做 4 类负向正反对照资格化；④ 刷新 `src/guide.mbt.md`（注意它是 `.mbt.md` 参与 `moon fmt` 与 `moon test`！）与 `docs/agent-project-profile.md`；⑤ 运行完整 `bash scripts/ci.sh` 后标 `M-03` 为 `待审`。
- **本轮预期与预计投入**：预期 `M-03.1` 全部改动、macOS 新增回归、`check-docs.sh` 正反对照与完整 `scripts/ci.sh` 全绿，标 `M-03` 为 `待审`；预计工作者墙钟 15–25 分钟。
- **本轮用量**：无。
- **活动墙钟**：<1 分钟。
- **下一步**：等待 `M-03.1` 工作者完成并交验。

### c=6 | 工作者（`M-03.1`）
- **模型与强度**：Gemini 4 Neon / High
- **结论**：完成 `M-03.1` 实现、macOS 宿主回归测试、`scripts/check-docs.sh` 正反对照资格化与文档刷新，通过 `moon fmt --check ./src README.mbt.md src/guide.mbt.md`、`bash scripts/check-docs.sh` 及完整 `bash scripts/ci.sh`（四只读上游零污染），提交检查点 `a1307fd26855c6a8a3ffd1003305eac0b9035be5`，在「工作者提案」标 `M-03` 为 `待审`（不标 `已完成`），交第 6 圈验收者独立复验。
- **上一轮预期核对**：
  - 预期 1（`platforms/macos/prism_macos_host.m` 与 `test_macos_host.m` 完成三明治层 `PointerMove` 去重与未遮挡原生槽外部光标保护及定向回归，完整 `bash scripts/ci.sh` 全绿且全资源归零）：**命中**（`MACOS_HOST_PASS tests=119` 含 `m03_1_macos_sandwich_mouse_moved_dedup_and_native_slot_cursor_preservation`、`MACOS_DEMO_SMOKE_PASS` ×2、`C11_ROUNDTRIP_PASS tests=54`、`WINDOWS_STATIC_OK`、`EXTERNAL_APP_INTEGRATION_PASS`、`ct_live=0`/`image_live=0`/`video_*_live=0`/`runtime_clean=1`，证据：`evidence/cycle-6/ci.log`）。
  - 预期 2（`README.mbt.md`、`scripts/check-docs.sh`、`src/guide.mbt.md` 与 `docs/agent-project-profile.md` 完成改造与刷新，`bash scripts/check-docs.sh` 输出 `DOCS_CHECK_PASS docs=5 ... canonical_urls=<n> (>0) ... root_pub=1 app_leaks=0`，4 类负向正反对照夹具全部拒收、真实仓库通过，证据落盘 `evidence/cycle-6/`，`M-03` 标为 `待审`，四只读上游零污染）：**命中**（`DOCS_CHECK_PASS docs=5 links=86 canonical_urls=7 scanned_files=195 root_pub=1 app_leaks=0`；5 项负向对照全部退出码 `1` 拒收、还原与真仓通过，四只读上游均 `CLEAN`，证据：`evidence/cycle-6/{check-docs-qualification.log,ci.log}`）。
- **本轮预期与预计投入**：由第 6 圈验收者独立复验 `M-03` 后给出下一步（预计进入 `M-04` / `M-04.1`）预期。
- **偏离**：无。
- **证据位置**：`docs/prism-lifecycle-drain-subtree-shortcuts-and-host-polish/evidence/cycle-6/{check-docs-qualification.log,ci.log}`、`docs/prism-lifecycle-drain-subtree-shortcuts-and-host-polish/prism-lifecycle-drain-subtree-shortcuts-and-host-polish-acceptance.md`（「工作者提案」段）、提交 `a1307fd26855c6a8a3ffd1003305eac0b9035be5`。
- **本轮用量**：无（环境未报告 token/费用）。
- **活动墙钟**：约 15 分钟（含完整 `bash scripts/ci.sh` 2m40s）。
- **下一步**：验收者对 `M-03.1` / `M-03`（圈 `c=6`）独立核验。

### c=6 验收派发 | 主 agent（派发 `M-03.1` / `M-03 待审` 验收者）
- **模型与强度**：主 agent Gemini 4 Neon / High；派发验收者 Gemini 4 Neon / High（`invoke_subagent` `TypeName: "self"`, `Model: "inherit"`）
- **结论**：核实 `M-03.1` 工作者已留检查点提交 `a1307fd26855c6a8a3ffd1003305eac0b9035be5` 与「工作者提案」（标 `M-03` 为 `待审`），派发新验收者执行第 6 圈独立复验。
- **本轮用量**：无。
- **活动墙钟**：<1 分钟。
- **下一步**：等待第 6 圈验收者返回结论。

### c=6 | 验收者（`M-03.1` / `M-03 待审`）
- **模型与强度**：Gemini 4 Neon / High
- **结论**：**接受**（`M-03` 标为 `已完成`，`milestones: 3/4`；进度量 `m03_polish_items_remaining(down)` 记为 `0` 后切换至 `M-04` 进度量 `m04_merge_gates_remaining(down): 1`，推进至 `M-04.1`）
- **上一轮预期核对**：
  - 预期 1（`platforms/macos/prism_macos_host.m` 与 `test_macos_host.m` 完成三明治层 `PointerMove` 去重与未遮挡原生槽外部光标保护及定向回归，完整 `bash scripts/ci.sh` 全绿且全资源归零）：**命中**（独立干净克隆提交 `a1307fd26855c6a8a3ffd1003305eac0b9035be5` 实测 `MACOS_HOST_PASS tests=119` 含 `m03_1_macos_sandwich_mouse_moved_dedup_and_native_slot_cursor_preservation`、`MACOS_DEMO_SMOKE_PASS` ×2、`C11_ROUNDTRIP_PASS tests=54`、`WINDOWS_STATIC_OK`、`EXTERNAL_APP_INTEGRATION_PASS`、`ct_live=0`/`ct_retain_anomalies=0`/`image_live=0`/`video_*_live=0`/`runtime_clean=1`，证据：`evidence/cycle-6/verifier-clean-clone-m03.log`）。
  - 预期 2（`README.mbt.md`、`scripts/check-docs.sh`、`src/guide.mbt.md` 与 `docs/agent-project-profile.md` 完成改造与刷新，`bash scripts/check-docs.sh` 输出 `DOCS_CHECK_PASS docs=5 ... canonical_urls=<n> (>0) ... root_pub=1 app_leaks=0`，4 类负向正反对照夹具全部拒收、真实仓库通过，证据落盘 `evidence/cycle-6/`，`M-03` 标为 `待审`，四只读上游零污染）：**命中**（独立干净克隆实测 `README_SYMLINK_IDENTICAL_OK`、`FMT_ALL_OK`、`MBTI_ZERO_DRIFT_OK`、`DOCS_CHECK_PASS docs=5 links=86 canonical_urls=7 scanned_files=195 root_pub=1 app_leaks=0`、6 项负向对照全部退出码 `1` 拒收且外部仓库 GitHub URL 正向放行、完整 `bash scripts/ci.sh` `native 357/357` / `js 351/351` / `wasm-gc 351/351` / `RC_CLEANUP_PASS violations=0 unknown=0` 全绿、四只读上游均 `0 dirty`，证据：`evidence/cycle-6/verifier-clean-clone-m03.log`）。
- **设计差异、进度换量与对抗审查**：`diff approved-d0` 未触及固定约束 6 的冻结项；核查 `platforms/macos/prism_macos_host.{h,m}` 确认 `macos_dispatch_mouse_moved_once` 跨层去重且不吞连续移动、`macos_apply_cursor` 在 `in_host_callback == 0 && prism_bridge_is_in_dispatch() == 0` 下精确区分未遮挡 `ExternalView` 槽位与浮层遮挡并保护外部原生光标、双视图析构完整移除 `NSTrackingArea`；核查 `README.mbt.md`、`scripts/check-docs.sh`、`src/guide.mbt.md` 与 `docs/agent-project-profile.md` 确认跨目录链接全量规范化、锚点存在、历史数字清零、无私有路径或下游业务词；因 `M-03` 完成且 `m03_polish_items_remaining(down)` 归 `0`，按规则切换至 `M-04` 进度量 `m04_merge_gates_remaining(down): 1`。
- **本轮预期与预计投入**：
  - 预期 1（`M-04.1`）：合并最新 `origin/main` 后本地五道门禁（`ci.sh`、`check-docs.sh`、`check-rc-cleanup.sh`、`test-external-app.sh`、`verify-clean-clone.sh`）全部退出码 `0` 通过，四只读上游零污染，日志落盘至 `evidence/cycle-7/`。
  - 预期 2（`M-04.1`）：PR `#25` 转正后三平台 GitHub Actions CI（`ubuntu-latest`、`macos-latest`、`windows-latest`）全绿并经 `gh pr merge --merge` 合入 `origin/main`，合入 SHA 与三平台 Run/Job 证据留存于 `evidence/cycle-7/`，`M-04` 标为 `待审`。
  - 预计投入：`M-04.1` 工作者活动墙钟 15–25 分钟，第 7 圈终审验收墙钟 6–10 分钟。
- **偏离**：无。
- **证据位置**：`docs/prism-lifecycle-drain-subtree-shortcuts-and-host-polish/evidence/cycle-6/verifier-clean-clone-m03.log`、`docs/prism-lifecycle-drain-subtree-shortcuts-and-host-polish/prism-lifecycle-drain-subtree-shortcuts-and-host-polish-acceptance.md`、提交 `a1307fd26855c6a8a3ffd1003305eac0b9035be5`。
- **本轮用量**：无（环境未报告 token/费用）。
- **活动墙钟**：约 5 分钟（含独立干净克隆完整 `scripts/ci.sh` 与 `check-docs.sh` 正反对照 3m03s）。
- **下一步**：`M-04.1：合入最新 origin/main，通过本地五道门禁与三平台 PR CI 全绿并合入 origin/main（标 M-04 待审）`。

### c=6 -> c=7 派发前 | 主 agent（派发 `M-04.1` 工作者）
- **模型与强度**：主 agent Gemini 4 Neon / High；派发工作者 Gemini 4 Neon / High（`invoke_subagent` `TypeName: "self"`, `Model: "inherit"`）
- **结论**：第 6 圈验收结论为 `接受`（`M-03` 已标 `已完成` `milestones: 3/4`，`cycle: 6/8`，`current-milestone: M-04`，`next-step: M-04.1`），派发新工作者执行最终里程碑 `M-04.1`。
- **上一轮预期核对**：命中（第 6 圈独立干净克隆全绿且 6 项负向 + 外部 URL 正向资格化全通过，预期 1、预期 2 均命中）。
- **事实交底要点**：① 先执行 `git fetch origin && git merge --no-edit origin/main`（不用 rebase），并保持 `docs/prism-lifecycle-drain-subtree-shortcuts-and-host-polish/` 流程目录留于工作区不混入 PR `#25` 提交（终态文档提交由主 agent 在终态后执行）；② 依次运行全部五道本地门禁（`ci.sh`、`check-docs.sh`、`check-rc-cleanup.sh`、`test-external-app.sh`、`verify-clean-clone.sh`）；③ 推送并 `gh pr ready prism-lifecycle-drain-subtree-shortcuts-and-host-polish` 后，务必确认新触发的 GitHub Actions Run 对应的 `headSha` 为最新推送提交 `$(git rev-parse HEAD)`（防止误读 `M-01.2` 旧提交 `95d63167` 的历史检查），再 `gh pr checks ... --watch` 确认三平台全绿，全绿后执行 `gh pr merge prism-lifecycle-drain-subtree-shortcuts-and-host-polish --merge`（严禁传 `--delete-branch`）并 `git fetch origin` 核实合入提交，标 `M-04` 为 `待审`。
- **本轮预期与预计投入**：预期本地五道门禁全绿、PR `#25` 在最新提交上三平台 CI 全绿并合入 `origin/main`，标 `M-04` 为 `待审`；预计工作者墙钟 15–25 分钟。
- **本轮用量**：无。
- **活动墙钟**：<1 分钟。
- **下一步**：等待 `M-04.1` 工作者完成并交终审验收。


### c=7 | 工作者（`M-04.1`）
- **模型与强度**：Gemini 4 Neon / High
- **结论**：完成 `M-04.1` 全部发布门禁与主干合入（`git fetch origin && git merge --no-edit origin/main` 为 `Already up to date.`，本地五道门禁 `ci.sh`/`check-docs.sh`/`check-rc-cleanup.sh`/`test-external-app.sh`/`verify-clean-clone.sh` 全部退出码 `0` 通过且四只读上游零污染；推送 `a1307fd26855c6a8a3ffd1003305eac0b9035be5` 并将 PR `#25` 转正，核验新触发的 GitHub Actions Run `52284649045` `headSha == a1307fd26855c6a8a3ffd1003305eac0b9035be5` 且 `ubuntu-latest`/`macos-latest`/`windows-latest` 三平台一次性全绿；执行 `gh pr merge prism-lifecycle-drain-subtree-shortcuts-and-host-polish --merge` 合入 `origin/main` 提交 `6cdc424ca628ef7ef6749467f26ecf4ad6433037`），所有日志与元数据已落盘 `evidence/cycle-7/`，在「工作者提案」标 `M-04` 为 `待审`（不标 `已完成`），交第 7 圈终审验收者独立复验。
- **上一轮预期核对**：
  - 预期 1（合并最新 `origin/main` 后本地五道门禁 `ci.sh`/`check-docs.sh`/`check-rc-cleanup.sh`/`test-external-app.sh`/`verify-clean-clone.sh` 全部退出码 `0` 通过，四只读上游零污染，日志落盘至 `evidence/cycle-7/`）：**命中**（五道门禁均退出码 `0`，`CLEAN_CLONE_VERIFY_PASS moonbit_init=1 exported=59/59 c11=pass macos=pass`，四只读上游均 `dirty=0`，证据：`evidence/cycle-7/{gate1-ci.log,gate2-check-docs.log,gate3-check-rc-cleanup.log,gate4-test-external-app.log,gate5-verify-clean-clone.log,upstreams.log}`）。
  - 预期 2（PR `#25` 转正后三平台 GitHub Actions CI `ubuntu-latest`/`macos-latest`/`windows-latest` 全绿并经 `gh pr merge --merge` 合入 `origin/main`，合入 SHA 与三平台 Run/Job 证据留存于 `evidence/cycle-7/`，`M-04` 标为 `待审`）：**命中**（Run `52284649045` `headSha == a1307fd26855c6a8a3ffd1003305eac0b9035be5` Jobs `161693038085`/`161693037499`/`161693038172` 全 `SUCCESS`，PR `#25` `MERGED` 至 `origin/main` `6cdc424ca628ef7ef6749467f26ecf4ad6433037`，证据：`evidence/cycle-7/{run-52284649045.json,pr-25-checks-after-watch.json,pr-25-merged-meta.json,merge-verification.log,ubuntu-latest-excerpt.log,macos-latest-excerpt.log,windows-latest-excerpt.log}`）。
- **本轮预期与预计投入**：由第 7 圈终审验收者在 `origin/main`（`6cdc424ca628ef7ef6749467f26ecf4ad6433037`）干净克隆上独立复验 `M-04`（`待审`）与全部核心目标/契约并作出最终裁定。
- **偏离**：无。
- **证据位置**：`docs/prism-lifecycle-drain-subtree-shortcuts-and-host-polish/evidence/cycle-7/*`、`docs/prism-lifecycle-drain-subtree-shortcuts-and-host-polish/prism-lifecycle-drain-subtree-shortcuts-and-host-polish-acceptance.md`（「工作者提案」段）、`origin/main` 合并提交 `6cdc424ca628ef7ef6749467f26ecf4ad6433037`。
- **本轮用量**：无（环境未报告 token/费用）。
- **活动墙钟**：约 20 分钟（本地五道门禁 7m44s + 三平台 GitHub Actions CI 9m30s + 合入与证据落盘 ~2m）。
- **下一步**：验收者对 `M-04.1` / `M-04`（圈 `c=7`）在 `origin/main` 干净克隆上做终审独立核验。

### c=7 验收派发 | 主 agent（派发 `M-04.1` / `M-04 待审` 终审验收者）
- **模型与强度**：主 agent Gemini 4 Neon / High；派发验收者 Gemini 4 Neon / High（`invoke_subagent` `TypeName: "self"`, `Model: "inherit"`）
- **结论**：核实 `M-04.1` 工作者已完成合入 `origin/main`（`6cdc424ca628ef7ef6749467f26ecf4ad6433037`，PR `#25` `MERGED`）并写明「工作者提案」（标 `M-04` 为 `待审`），派发新验收者执行第 7 圈独立终审核验。
- **本轮用量**：无。
- **活动墙钟**：<1 分钟。
- **下一步**：等待第 7 圈终审验收者返回结论。

### c=7 | 验收者（`M-04.1` / `M-04 待审` 终审验收）
- **模型与强度**：Gemini 4 Neon / High
- **结论**：**已完成**（`M-04` 标为 `已完成`，`milestones: 4/4`、`risks: 4/4`；进度量 `m04_merge_gates_remaining(down)` 记为 `0`；状态头置 `status: 已完成`，`cycle: 7/8`）
- **上一轮预期核对**：
  - 预期 1（合并最新 `origin/main` 后本地五道门禁 `ci.sh`/`check-docs.sh`/`check-rc-cleanup.sh`/`test-external-app.sh`/`verify-clean-clone.sh` 全部退出码 `0` 通过，四只读上游零污染，日志落盘至 `evidence/cycle-7/`）：**命中**（在 `origin/main` 提交 `6cdc424ca628ef7ef6749467f26ecf4ad6433037` 的独立干净克隆上复跑全部门禁退出码 `0`：`FMT_ALL_OK`、`MBTI_ZERO_DRIFT_OK`、`DOCS_CHECK_PASS docs=5 links=86 canonical_urls=7 scanned_files=195 root_pub=1 app_leaks=0`、`RC_CLEANUP_SELF_TEST_PASS cases=24`、`RC_CLEANUP_PASS files=42 audited_structs=35 closure_enums=2 violations=0 unknown=0`、`native 357/357`、`js 351/351`、`wasm-gc 351/351`、`Archive symbol audit OK: moonbit_init=1 exported=59/59`、`C11_ROUNDTRIP_PASS tests=54`、`MACOS_HOST_PASS tests=119`、`MACOS_DEMO_SMOKE_PASS` ×4、`WINDOWS_STATIC_OK`、`EXTERNAL_APP_INTEGRATION_PASS os=Darwin`、`CUSTOM_ROOT_C11_PASS`、`CUSTOM_ROOT_MACOS_PASS changed_pixels=13784 runtime_clean=1`、`CLEAN_CLONE_VERIFY_PASS`，主工作区与干净克隆四只读上游均 `dirty=0`；证据：`evidence/cycle-7/verifier-origin-main-clean-clone.log`）。
  - 预期 2（PR `#25` 转正后三平台 GitHub Actions CI `ubuntu-latest`/`macos-latest`/`windows-latest` 全绿并经 `gh pr merge --merge` 合入 `origin/main`，合入 SHA 与三平台 Run/Job 证据留存于 `evidence/cycle-7/`，`M-04` 标为 `待审`）：**命中**（实时 `gh pr view 25` 与 `gh run view 52284649045 --job <id> --log` 确认 PR `#25` 已 `MERGED`（`isDraft: false`）至 `origin/main` `6cdc424ca628ef7ef6749467f26ecf4ad6433037`，Run `52284649045` `headSha == a1307fd26855c6a8a3ffd1003305eac0b9035be5` 三平台全 `SUCCESS`：`ubuntu-latest` Job `161693038085`、`macos-latest` Job `161693037499`（含 `m01_1_macos_run_once_first_frame_lifecycle_two_phase_drain` 与 `m03_1_macos_sandwich_mouse_moved_dedup_and_native_slot_cursor_preservation`、`MACOS_HOST_PASS tests=119`）、`windows-latest` Job `161693038172`（含 `m01_1_windows_run_once_first_frame_lifecycle_and_title_close` 与 `m01_1_windows_readonly_and_non_editor_himc_disassociate`、`WINDOWS_HOST_PASS tests=88`、`WINDOWS_DEMO_SMOKE_PASS` ×4、`EXTERNAL_APP_INTEGRATION_PASS`）；证据：`evidence/cycle-7/verifier-ci-live-audit.log`）。
- **设计差异与全量对抗审查**：`diff approved-d0` 未触及固定约束 6 冻结项；核查 `fe7a745..origin/main`（35 files, +6091/-289）确认流程目录未混入 `origin/main`、零私有路径、零下游业务词汇、`.mbti` 变更 100% 向后兼容、`root_pub=1`、`app_leaks=0`，全部 3 条核心目标、3 份验收契约（`C-01`–`C-03`）、7 条编号要求、4 项风险（`R-01`–`R-04`）与 4 个里程碑（`M-01`–`M-04`）均已独立验证通过。
- **本轮预期与预计投入**：无（任务终态为 `已完成`）。
- **偏离**：无。
- **证据位置**：`docs/prism-lifecycle-drain-subtree-shortcuts-and-host-polish/evidence/cycle-7/verifier-origin-main-clean-clone.log`、`docs/prism-lifecycle-drain-subtree-shortcuts-and-host-polish/evidence/cycle-7/verifier-ci-live-audit.log`、`docs/prism-lifecycle-drain-subtree-shortcuts-and-host-polish/prism-lifecycle-drain-subtree-shortcuts-and-host-polish-acceptance.md`、`origin/main` 合并提交 `6cdc424ca628ef7ef6749467f26ecf4ad6433037`。
- **本轮用量**：无（环境未报告 token/费用）。
- **活动墙钟**：约 5 分钟（含 `origin/main` 独立干净克隆完整 `verify-clean-clone.sh` 3m18s 与三平台 CI 实时日志核验）。
- **下一步**：无（交主 agent 补充终态总结、提交并同步流程文档至 `main` 后执行队列接力）。

## 终态总结（主 agent）

- **终止状态与原因**：`已完成` — 全部 3 条核心目标契约（`C-01`–`C-03`）、7 条编号要求、4 项风险（`R-01`–`R-04`）与 4 个里程碑（`M-01`–`M-04`）全部达成，PR `#25`（提交 `a1307fd26855c6a8a3ffd1003305eac0b9035be5`）经本地五道发布门禁与 GitHub Actions Run `52284649045` 三平台（`ubuntu-latest`、`macos-latest`、`windows-latest`）一次性全绿后合入 `origin/main`（`6cdc424ca628ef7ef6749467f26ecf4ad6433037`），并由第 7 圈独立终审验收者在 `origin/main` 干净克隆上复验全通过。
- **立项轮数、圈数与各里程碑最终状态**：
  - 立项轮数：`d = 0`（`0/3`，首次立项评审一次性通过）
  - 实测圈数：`7` 圈（初始估算 `C = 8`）
  - 里程碑最终状态：`M-01` `已完成`、`M-02` `已完成`、`M-03` `已完成`、`M-04` `已完成`（`4/4`）
  - 风险最终状态：`R-01`–`R-04` 全部 `已退休`（`4/4`）
- **预期核对命中情况**：独立评审 `d=0` 与第 1–7 圈全部 14/14 条可二元判定预期全部 **命中**（命中率 `100%`，0 未命中，0 无法判断）。
- **账本统计**：阻塞问题 `0`、注意事项 `3`（`N-01`–`N-03`，实现期全部采纳落地）、驳回 `0`、转换为风险 `0`、范围外 `0`。
- **再入次数与原因**：`0` 次。
- **实现缺陷与验证缺口统计**：实现缺陷 `0`、验证缺口 `0`、逃逸类别分布 `A:0 / B:0 / C:0`、复发缺陷 `0`；已完成 8 项设计决定的结构性落地（两阶段非重入生命周期排空、Windows 幂等 `HIMC` 管理与可注入 `imm_ops`、共享阶段快捷键路由、`SplitPane` 对称夹紧与浮层交叉轴独立收紧/打开期放宽、`MountedTextEditor` 专属 `ed_scope` 双向幂等销毁、`TreeSlotNode` 单一无障碍父节点权威、macOS 双层 `NSTrackingArea` 联合去重与未遮挡槽位光标保护、`check-docs.sh` HTML+规范 URL 本地路径映射门禁）。
- **进度量完整序列**：`m04_merge_gates_remaining(down): 2, 1, 0 || 3, 2, 1, 0 || 2, 0 || 1, 0`（依次对应 `M-01` `m01_host_items_remaining` -> `M-02` `m02_core_groups_remaining` -> `M-03` `m03_polish_items_remaining` -> `M-04` `m04_merge_gates_remaining`）。
- **主干既有缺陷及登记**：无新增发现的主干范围外既有缺陷。
- **对编号要求的取舍**：零取舍、零降级；编号要求 1–7 全部按原文口径完整交付并获独立复验（证据见 `evidence/cycle-1` 至 `evidence/cycle-7`）。
- **各角色用量合计与实测单位成本**：
  - 执行环境报告的 token/费用：`无`（付费外部验证 `$0`，未超 `$0` 硬预算）。
  - 主 agent：约 15 分钟（含 `d=0` 立项与 2 个轻量只读探路子 agent + 7 圈派发与收尾）。
  - 独立评审：1 次（`d=0`），约 3 分钟；运行期复评 `0` 次（复评次数/圈数 = `0/7 = 0.00`）。
  - 工作者：7 步共约 125 分钟（含 `M-01.2` GitHub Actions `macos-latest` 排队与重跑 ~33m 及 `M-04.1` 终审三平台 CI ~10m）；平均每步工作者墙钟约 `17.9` 分钟（纯本地代码实现步 `M-01.1`/`M-02.1`/`M-02.2`/`M-02.3`/`M-03.1` 均值约 `14.0` 分钟）。
  - 验收者：7 圈共约 33 分钟；平均每圈验收墙钟约 `4.7` 分钟（含 5 次独立干净克隆全量 `ci.sh` / `verify-clean-clone.sh` 复验）。
- **人工介入次数**：`0` 次（全流程无人值守）。
- **对协议的改进建议**：
  1. 在隔离 worktree 内以 Draft PR 提前预跑跨平台 CI（本任务 `M-01.2` 提前退休 `R-02`）收益极高，建议在涉及非本机平台原生代码时作为标准竖切片模板复用（证据：`M-01.2` 首跑即验证 `windows-latest` MSVC 零警告与 `test_windows_host.exe` 88/88 全绿，`M-04.1` 一次过关零返工）。
  2. 复用已有 Draft PR 进行最终推送并 `gh pr ready` 时，建议在 `M-04` 检查等待模板中显式按 `headSha == $(git rev-parse HEAD)` 校验新 Run 已创建，避免误读上一提交的旧绿色检查（证据：`M-04.1` 通过校验 `Run 52284649045` 的 `headSha == a1307fd2...` 精确确认了最终提交的三平台 CI 结果）。
