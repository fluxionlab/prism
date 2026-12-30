# 运行记录：prism-ime-bound-value-echo-guard-and-host-polish

generated-by: orchestrated-task | template-sha256: b5f663485901 | generated-at: 2026-12-30

本任务属于队列 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v8/prism-v8.md`。主 agent 在任何终止出口（状态头 status 为 已完成、停止尝试、不可实现 或 协议失败）写入终态总结并向用户报告之后、启动接力会话之前，必须先把 `docs/prism-ime-bound-value-echo-guard-and-host-polish/` 的终态记录提交落盘（执行 `git add -A docs/prism-ime-bound-value-echo-guard-and-host-polish && (git diff --cached --quiet || git commit -m "docs(prism-ime-bound-value-echo-guard-and-host-polish): record terminal status")` 并确认 `git status --porcelain` 为空；若本任务直接在 `main` 分支执行，紧接着执行 `git fetch origin && git merge --no-edit origin/main && git push origin main` 将该纯文档终态记录推送至远端，无需重跑 CI；若本任务在隔离 worktree 执行，仅当终态 status 为 `已完成` 时按第 6 条将终态记录合入并推送 `main`，当终态 status 为 `停止尝试`、`不可实现` 或 `协议失败` 时只执行 `git push -u origin prism-ime-bound-value-echo-guard-and-host-polish` 保留分支与 worktree 现场，严禁将未验收通过的分支推送至 `main`）。完成上述终态记录同步后，使用 `/Users/draco/Work/fluxionlab/prism/main/prompt/skill/new-antigravity-session.md` 中的方法启动一个新的 chat（执行 `bash /Users/draco/Work/fluxionlab/prism/main/prompt/skill/new_antigravity_session.sh -w /Users/draco/Work/fluxionlab/prism/main --model gemini-4-neon-high 'Please execute /Users/draco/Work/fluxionlab/prism/main/docs/prism-v8/prism-v8.md'`），只要启动并确认输出 conversationId 就可以结束，不要自己执行队列文档。主会话中断后恢复的主 agent 到终态时同样执行本条。

## d0 · 主 agent（首次立项）
- 模型与强度：Gemini 4 Neon / High（Antigravity 主会话；子角色通过 `invoke_subagent(TypeName="self", Model="inherit")` 与 `send_message` 隔离调度）
- 结论：完成任务文件生成（模板哈希 `b5f663485901`）与首次立项设计文档（含 `D-01..D-05`、`R-01..R-02`、`C-01..C-03`、`M-01..M-03`），实测基线全绿并确认零上游框架修改需求；初始化状态头为 `立项中 / design-round: 0/3 / next-step: 待评审`。
- 上一轮预期核对：无（首轮立项）。
- 本轮预期与预计投入：预期独立评审按四条件一次判 `通过` 放行至 `M-01.1`；预计投入约 2–4 分钟。
- 偏离说明：无。
- 证据位置：`docs/prism-ime-bound-value-echo-guard-and-host-polish/evidence/d0/baseline-slice.log`、`docs/prism-ime-bound-value-echo-guard-and-host-polish/evidence/d0/native-hosts-slice.log`。
- 用量：无（环境未报告 token/费用）。
- 活动墙钟：约 7 分钟（含 `scripts/test-native-hosts.sh` 实测 2m39s）。
- 下一步：派发独立评审（进入方式「首次立项的评审」）。


## d0 · 独立评审（首次立项评审）
- 模型与强度：Gemini 4 Neon / High
- 结论：`通过`（`blocking=0, note=2 [N-01, N-02], out-of-scope=0`），四项评审条件全部满足；状态置为 `实现中`，`next-step` 置为 `M-01.1`，已写放行基线快照 `approved-d0` 与初始验收记录。
- 上一轮预期核对：
  - 预期 1（独立评审按四条件一次判 `通过` 放行至 `M-01.1`）：**命中**（证据：`prism-ime-bound-value-echo-guard-and-host-polish-review.md` `d0` 结论段与 `evidence/snapshots/approved-d0/`）。
- 本轮预期与预计投入：
  - 预期 1（推进剩余工作）：`M-01.1` 新增 `REQ-01`（6 条受控 IME 路径）与 `REQ-02`（3 条生命周期 FIFO/重入路径）专项单测在 `native`/`js`/`wasm-gc` 三后端全部通过，进度量 `req_isomorphic_remaining` 从 `4` 降至 `2`。
  - 预期 2（门禁）：`moon fmt --check ./src README.mbt.md src/guide.mbt.md`、`bash scripts/check-docs.sh`、`bash scripts/check-rc-cleanup.sh --self-test && bash scripts/check-rc-cleanup.sh` 退出码均为 `0`（`violations=0 unknown=0`），四只读上游工作树零污染。
  - 预计投入：工作者 5–10 分钟，验收者 3–5 分钟。
- 偏离说明：无。
- 证据位置：`docs/prism-ime-bound-value-echo-guard-and-host-polish/prism-ime-bound-value-echo-guard-and-host-polish-review.md`、`docs/prism-ime-bound-value-echo-guard-and-host-polish/evidence/snapshots/approved-d0/`、`docs/prism-ime-bound-value-echo-guard-and-host-polish/prism-ime-bound-value-echo-guard-and-host-polish-acceptance.md`。
- 用量：无（环境未报告 token/费用）。
- 活动墙钟：约 3 分钟。
- 下一步：主 agent 按 `next-step` 派发工作者执行 `M-01.1`。

## c1-dispatch · 主 agent（派发 M-01.1 工作者）
- 模型与强度：Gemini 4 Neon / High
- 结论：首次立项独立评审已判 `通过`（`approved-d0`）；核对状态头 `next-step` 与验收记录一致，派发新工作者执行 `M-01.1`（`REQ-01` + `REQ-02`，退休风险 `R-01`）。
- 派发事实交底要点：
  - `REQ-01` 入口：`src/app/blueprint.mbt:122-135`（`RegisteredEditor`）、`466-548`（`sync_editor_internal_text_changes`、`with_editor_user_edit`）、`860-950`（`register_editor_with_id` cleanup）；`src/app/facade.mbt:1138-1215`（`MountedTextEditor::bind_value`、`resync_bound_value`）；
  - `REQ-02` 入口：`src/app/blueprint.mbt:165-225`（`AppCore`）、`1356-1368`（`emit_lifecycle_request`）；`src/app/session.mbt:445-505`（`AppCore` 构造）；参考账本 `N-02` 准确返回本次入队项对应回调的 `Bool` 结果；
  - 既有参考测试：`src/app/editor_reactivity_focus_clipboard_test.mbt`、`src/app/wake_close_lifecycle_test.mbt`；
  - 门禁与格式：严禁修改 `.deps/*` 或无路径裸跑 `moon info`/`moon fmt`；须先复现目标用例失败再修复通过（证据写入 `evidence/cycle-1/`），提交检查点至当前分支 `prism-ime-bound-value-echo-guard-and-host-polish`，写验收记录「工作者提案」与 `retro.md`。
- 用量：无。
- 活动墙钟：< 1 分钟。
- 下一步：等待 `M-01.1` 工作者完成并提交检查点。

## c1 · 工作者（M-01.1）
- 模型与强度：Gemini 4 Neon / High
- 结论：完成 `M-01.1` 实现（`REQ-01` / `D-01` 与 `REQ-02` / `D-02`，覆盖 `N-02` 与 `R-01` 6 条边缘子路径），修复前 6 项新增目标测试红、修复后三后端 142/142 及文档/RC/上游只读门禁全绿；检查点提交 `70ec2a499baba47d877f3136dcd90c5a834cf1e3` 已推送至 `origin prism-ime-bound-value-echo-guard-and-host-polish`，保持 `M-01` 状态为 `开放`。
- 上一轮预期核对：
  - 预期 1（`REQ-01` 6 条受控 IME 路径与 `REQ-02` 3 条生命周期 FIFO/重入路径三后端全绿，`req_isomorphic_remaining` 4 → 2）：本步自测已取得三后端 142/142 通过日志（待独立验收者复验）。
  - 预期 2（`moon fmt --check`、`check-docs.sh`、`check-rc-cleanup.sh` 退出码 0，`.deps/*` 零污染）：本步自测全部退出码 0（待独立验收者复验）。
- 本轮预期与预计投入：交付独立验收者按干净克隆复验 `70ec2a499baba47d877f3136dcd90c5a834cf1e3`；预计验收墙钟 3–5 分钟。
- 偏离说明：`moon check --deny-warn --target native` 不接受 `./src/...` 通配路径，改按 `scripts/ci.sh` 同样方式展开全部 11 个 `moon.pkg` 目录（`native` 11 包、`js`/`wasm-gc` 10 同构包），完整覆盖全仓类型检查目的。
- 证据位置：`docs/prism-ime-bound-value-echo-guard-and-host-polish/evidence/cycle-1/pre-fix-red.log`、`docs/prism-ime-bound-value-echo-guard-and-host-polish/evidence/cycle-1/post-fix-green.log`、`docs/prism-ime-bound-value-echo-guard-and-host-polish/prism-ime-bound-value-echo-guard-and-host-polish-acceptance.md`（末尾「工作者提案」）。
- 用量：无（环境未报告 token/费用）。
- 活动墙钟：约 8 分钟。
- 下一步：交由主 agent 派发 `cycle-1` 独立验收者复验 `M-01.1`。

## c1-accept-dispatch · 主 agent（派发第 1 圈验收者）
- 模型与强度：Gemini 4 Neon / High
- 结论：已核对 `M-01.1` 工作者留下检查点提交 `70ec2a499baba47d877f3136dcd90c5a834cf1e3` 与验收记录「工作者提案」，派发新验收者执行第 1 圈（`cycle-1`）独立验收。
- 用量：无。
- 活动墙钟：< 1 分钟。
- 下一步：等待第 1 圈验收者结论。

## c1 · 验收者（M-01.1）
- 模型与强度：Gemini 4 Neon / High
- 结论：`接受`（提交 `70ec2a499baba47d877f3136dcd90c5a834cf1e3` 干净克隆独立复验全绿；风险 `R-01` 退休，`risks: 1/2`；`req_isomorphic_remaining`: `4 -> 2`；`M-01` 保持 `开放`，下一步进入 `M-01.2`）。
- 上一轮预期核对：
  - 预期 1（`REQ-01` 6 条受控 IME 路径与 `REQ-02` 3 条生命周期 FIFO/重入路径三后端全绿，`req_isomorphic_remaining` 4 → 2）：**命中**（独立干净克隆复跑 `native`/`js`/`wasm-gc` 均 `142/142` 通过，且回退生产文件至基线 `1a8f164` 实证 6 项新增目标断言全部失败；证据：`evidence/cycle-1/accept-clean-clone.log`）。
  - 预期 2（`moon fmt --check`、`check-docs.sh`、`check-rc-cleanup.sh` 退出码 0，四只读上游零污染）：**命中**（独立干净克隆实测 `DOCS_CHECK_PASS docs=5 links=86 canonical_urls=7 scanned_files=197 root_pub=1 app_leaks=0`、`RC_CLEANUP_SELF_TEST_PASS 24/24`、`RC_CLEANUP_PASS files=42 audited_structs=35 closure_enums=2 violations=0 unknown=0`、`.mbti` 零漂移、四上游 `dirty_lines=0`；证据：`evidence/cycle-1/accept-clean-clone.log`）。
- 本轮预期与预计投入：
  - 预期 1（推进剩余工作）：`M-01.2` 新增 `REQ-04`（`.a11y`/`.a11y_id`/`.focusable` 三序 + 自定义覆盖保护 + `ScrollView` 内按钮/装饰文本/面板外点击）与 `REQ-05` MoonBit 侧（双无 key 编辑器合成稳定 `focused_key` + 显式 key 不变 + `FocusManager::node_key == None` + 失焦空串）专项单测在三后端全通过，`req_isomorphic_remaining` 从 `2` 降至 `0`，`M-01` 标为 `待审`。
  - 预期 2（门禁）：完整 `bash scripts/ci.sh` 以退出码 `0` 通过。
  - 预计投入：工作者墙钟 8–12 分钟，验收者墙钟 5–8 分钟。
- 偏离说明：核验并接受工作者将 `moon check --deny-warn --target native ./src/...` 按 `scripts/ci.sh` 方式展开为全部 11 个 `native` 包与 10 个 `js`/`wasm-gc` 同构包的做法，全仓类型检查目的完全满足。
- 证据位置：`docs/prism-ime-bound-value-echo-guard-and-host-polish/evidence/cycle-1/accept-clean-clone.log`、`docs/prism-ime-bound-value-echo-guard-and-host-polish/prism-ime-bound-value-echo-guard-and-host-polish-acceptance.md`。
- 用量：无（环境未报告 token/费用）。
- 活动墙钟：约 3 分钟。
- 下一步：主 agent 派发工作者执行 `M-01.2`（`REQ-04` 与 `REQ-05` MoonBit 侧，并跑完整 `bash scripts/ci.sh` 标 `M-01` 为 `待审`）。

## c2-dispatch · 主 agent（派发 M-01.2 工作者）
- 模型与强度：Gemini 4 Neon / High
- 结论：第 1 圈验收判 `接受`（`R-01` 已退休，`req_isomorphic_remaining` = `2`）；核对状态头与验收记录一致，派发新工作者执行 `M-01.2`（`REQ-04` + `REQ-05` MoonBit 侧，并跑完整 `bash scripts/ci.sh` 后标 `M-01` 为 `待审`）。
- 派发事实交底要点：
  - `REQ-04` 入口：`src/app/blueprint.mbt:2268-2745`（`BoxBuilder` 构造、`a11y`、`a11y_id`、`focusable`）；`core.scroll_views`（`sv.scroll_view.root_scene()`）；`src/a11y/tree.mbt:1300-1328`；`src/focus/manager.mbt:1285`；既有回归 `src/app/subtree_shortcut_and_box_focus_test.mbt`；
  - `REQ-05` MoonBit 侧入口：`src/app/session.mbt:2570-2630`（`AppSession::query_interaction_state`）；
  - 门禁与格式：先复现目标用例失败再修复通过（证据放 `evidence/cycle-2/`），运行 `bash scripts/update-mbti.sh` 与完整 `bash scripts/ci.sh` 全绿后将设计文档里程碑表中 `M-01` 标为 `待审`，提交检查点至分支 `prism-ime-bound-value-echo-guard-and-host-polish` 并推送 `origin`，填写验收记录「工作者提案」与 `retro.md`。
- 用量：无。
- 活动墙钟：< 1 分钟。
- 下一步：等待 `M-01.2` 工作者完成并提交检查点。


## c2 · 工作者（M-01.2）
- 模型与强度：Gemini 4 Neon / High
- 结论：完成 `M-01.2` 实现（`REQ-04` / `D-04` 与 `REQ-05` MoonBit 侧 / `D-05`），修复前 3 项新增目标测试红（`142/145`），修复后 `src/app` 三后端 `145/145` 及完整 `bash scripts/ci.sh` 全绿（`native 367/367`、`js 361/361`、`wasm-gc 361/361`、`C11 54`、`macOS 119`、`WINDOWS_STATIC_OK`、`EXTERNAL_APP_INTEGRATION_PASS`、`DOCS_CHECK_PASS`、`RC_CLEANUP_PASS violations=0 unknown=0`、四只读上游 `0 dirty`）；检查点提交 `f79e1e6b49a12561f1e8266d7e8eea292fa3e126` 已推送至 `origin prism-ime-bound-value-echo-guard-and-host-polish`，设计文档里程碑表已将 `M-01` 标为 `待审`。
- 上一轮预期核对：
  - 预期 1（新增 `REQ-04` 与 `REQ-05` MoonBit 侧专项单测三后端全通过，`req_isomorphic_remaining` 2 → 0，`M-01` 标为 `待审`）：本步自测已取得三后端 `145/145` 全通过日志并标 `M-01` 为 `待审`（待独立验收者复验）。
  - 预期 2（完整 `bash scripts/ci.sh` 退出码 `0`）：本步自测完整 `bash scripts/ci.sh` 退出码 `0`（待独立验收者复验）。
- 本轮预期与预计投入：交付独立验收者按干净克隆复验 `f79e1e6b49a12561f1e8266d7e8eea292fa3e126` 与 `M-01` 全部验收命令；预计验收墙钟 5–8 分钟。
- 偏离说明：无。
- 证据位置：`docs/prism-ime-bound-value-echo-guard-and-host-polish/evidence/cycle-2/pre-fix-red.log`、`docs/prism-ime-bound-value-echo-guard-and-host-polish/evidence/cycle-2/post-fix-ci.log`、`docs/prism-ime-bound-value-echo-guard-and-host-polish/prism-ime-bound-value-echo-guard-and-host-polish-acceptance.md`（末尾「工作者提案」）。
- 用量：无（环境未报告 token/费用）。
- 活动墙钟：约 8 分钟。
- 下一步：交由主 agent 派发 `cycle-2` 独立验收者复验 `M-01.2` 及 `M-01` 里程碑。

## c2-accept-dispatch · 主 agent（派发第 2 圈验收者）
- 模型与强度：Gemini 4 Neon / High
- 结论：已核对 `M-01.2` 工作者留下检查点提交 `f79e1e6b49a12561f1e8266d7e8eea292fa3e126`、`M-01` 已标 `待审` 与验收记录「工作者提案」，派发新验收者执行第 2 圈（`cycle-2`）独立验收。
- 用量：无。
- 活动墙钟：< 1 分钟。
- 下一步：等待第 2 圈验收者结论。


## c2 · 验收者（M-01.2 / M-01 里程碑验收）
- 模型与强度：Gemini 4 Neon / High
- 结论：`接受`（提交 `f79e1e6b49a12561f1e8266d7e8eea292fa3e126` 独立干净克隆全量复验通过；`req_isomorphic_remaining`: `2 -> 0`；里程碑 `M-01` 标为 `已完成`，`milestones: 1/3`，`current-milestone` 切换至 `M-02` 并换量 `req_native_host_remaining(down): 3`；下一步进入 `M-02.1`）。
- 上一轮预期核对：
  - 预期 1（新增 `REQ-04` 与 `REQ-05` MoonBit 侧专项单测在三后端 0 失败通过，`req_isomorphic_remaining` 从 `2` 降至 `0`，`M-01` 标为 `待审`）：**命中**（干净克隆先红对照 `70ec2a4` 实证新增 3 项测试全部失败 `142/145, exit 2`；恢复 `f79e1e6` 后全仓 `native 367/367`、`js 361/361`、`wasm-gc 361/361` 均 0 失败，`req_isomorphic_remaining = 0`；证据：`evidence/cycle-2/accept-clean-clone.log`）。
  - 预期 2（完整 `bash scripts/ci.sh` 以退出码 `0` 通过）：**命中**（干净克隆实测 `FULL_CI_EXIT_CODE=0`，含 `DOCS_CHECK_PASS docs=5 links=86 canonical_urls=7 scanned_files=198 root_pub=1 app_leaks=0`、`RC_CLEANUP_SELF_TEST_PASS 24/24`、`RC_CLEANUP_PASS files=42 audited_structs=35 closure_enums=2 violations=0 unknown=0`、`moonbit_init=1 exported=59/59`、`C11_ROUNDTRIP_PASS tests=54`、`MACOS_HOST_PASS tests=119`、`WINDOWS_STATIC_OK`、`EXTERNAL_APP_INTEGRATION_PASS` 及四只读上游 `dirty_lines=0`；证据：`evidence/cycle-2/accept-clean-clone.log`）。
- 估算核对点（`M-01` 结束）：`M-01` 预计 2 圈、实测 2 圈，节奏与总估算 `C = 5` 一致。
- 本轮预期与预计投入：
  - 预期 1（推进剩余工作）：`M-02.1` 完成 `REQ-03`（macOS 浮层原地关闭 `0 -> 1 -> 1` 光标刷新与稳态保护）与 `REQ-05` 双端宿主侧（macOS/Windows 双无 key 可编辑编辑器组合态直接点击切焦 OS IME 取消）及对应宿主单测，`req_native_host_remaining` 从 `3` 降至 `0`，`M-02` 标为 `待审`。
  - 预期 2（门禁与 `R-02` 实证）：本机完整 `bash scripts/ci.sh` 退出码 `0`（保持 `moonbit_init=1 exported=59/59` 与全部资源归零），且 Draft PR 上 GitHub Actions `windows-latest`（及 `ubuntu-latest`/`macos-latest`）作业实跑全绿，实证 `R-02` 消除。
  - 预计投入：工作者墙钟约 10–18 分钟（含本地 `ci.sh` 与 Draft PR CI 等待），验收者墙钟约 5–10 分钟。
- 偏离说明：无（首次干净克隆运行在 `test-external-app.sh` 阶段因宿主机 `/System/Volumes/Data` 仅剩 908Mi 触发 `No space left on device`；按「资源等待不结束轮次」清理本工作树 gitignored `_build/` 704M 缓存释放至 1.6Gi 后，在干净克隆完整重跑全部验收步骤并一次全绿，同时因切换至 `M-02` 按规程 `progress redefine` 换量为 `req_native_host_remaining(down): 3`）。
- 证据位置：`docs/prism-ime-bound-value-echo-guard-and-host-polish/evidence/cycle-2/accept-clean-clone.log`、`docs/prism-ime-bound-value-echo-guard-and-host-polish/prism-ime-bound-value-echo-guard-and-host-polish-acceptance.md`。
- 用量：无（环境未报告 token/费用）。
- 活动墙钟：约 7 分钟（含磁盘空间恢复与完整干净克隆 `ci.sh` 3m21s）。
- 下一步：主 agent 派发工作者执行 `M-02.1`（`REQ-03` + `REQ-05` 双端宿主实现、本地 `ci.sh` 与 Draft PR `windows-latest` CI 实证，完成后标 `M-02` 为 `待审`）。

## c3-dispatch · 主 agent（派发 M-02.1 工作者）
- 模型与强度：Gemini 4 Neon / High
- 结论：第 2 圈验收判 `接受`，里程碑 `M-01` 已标 `已完成`（`milestones: 1/3`），`current-milestone` 推进至 `M-02`；核对状态头与验收记录一致，派发新工作者执行 `M-02.1`（`REQ-03` + `REQ-05` macOS/Windows 双端宿主侧 + 本机 `bash scripts/ci.sh` + Draft PR 实证 `windows-latest` CI 全绿以退休 `R-02`，完成后标 `M-02` 为 `待审`）。
- 派发事实交底要点：
  - `REQ-03` 入口：`platforms/macos/prism_macos_host.m:5450-5560`（`macos_point_hits_uncovered_native_slot`、`macos_apply_cursor`）、`platforms/macos/prism_macos_host.h:315-323`（`prism_macos_host_stats_t`）；既有回归 `platforms/macos/test_macos_host.m:17780-17865`（注意 `[NSCursor currentCursor] == prev_ns_cursor` 守卫，不得破坏既有 `m03_1_dedup` 第 4 步 `IBeamCursor`）；
  - `REQ-05` macOS 入口：`platforms/macos/prism_macos_host.m`（全部更新 `has_focused_editor` 的位置，含 `macos_sync_focused_editor_and_blink`、`prism_macos_host_dispatch_event`、`prism_macos_host_dispatch_event_only`、`onCaretBlinkTimer:` 等；`1 -> 1` 切焦触发 `[[host->view inputContext] discardMarkedText]`，`1 -> 0` / 关闭时清零追踪状态）；
  - `REQ-05` Windows 入口：`platforms/windows/prism_windows_host.h:97-116`（`prism_win_imm_ops_t` 末尾追加可选 `notify_ime`，`NULL` 默认绑定 `ImmNotifyIME`）、`platforms/windows/prism_windows_host.cpp:525-550, 2460-2520, 6515-6555, 8045-8068`、`platforms/windows/test_windows_host.cpp:2173, 12509`；
  - 测试探针根路由：参考评审账本 `N-01`，复用 `src/spine_native/spine_native.mbt` 中 `probe_configure_external_app` 新增 mode（不新增 C-ABI 导出符号，保持 `moonbit_init=1 exported=59/59` 且 `prism_interaction_state_t` 二进制布局零改动）；
  - 磁盘与 CI 提示：本机 `/System/Volumes/Data` 剩余空间较紧张（约 1.5GB），避免遗留大临时目录；完成代码并过本机 `bash scripts/ci.sh` 后推送分支 `origin prism-ime-bound-value-echo-guard-and-host-polish`，建 Draft PR（`gh pr create --draft --base main --head prism-ime-bound-value-echo-guard-and-host-polish --fill`），按任务特定说明轮询检查注册后执行 `gh pr checks prism-ime-bound-value-echo-guard-and-host-polish --watch` 实证 `windows-latest`（及三平台）全绿并留存日志至 `evidence/cycle-3/`，标 `M-02` 为 `待审`。
- 用量：无。
- 活动墙钟：< 1 分钟。
- 下一步：等待 `M-02.1` 工作者完成并提交检查点。

## c3 · 工作者（M-02.1）
- 模型与强度：Gemini 4 Neon / High
- 结论：完成 `M-02.1` 实现（`REQ-03` / `D-03` macOS 三明治浮层原地关闭 `0 -> 1 -> 1` 光标刷新与稳态保护，及 `REQ-05` / `D-05` macOS/Windows 双无 key 可编辑编辑器组合态直接点击切焦 OS IME 取消），复用 `probe_configure_external_app(16)` 零新增导出符号；修复前 macOS 新增 2 项测试精确在目标断言失败，修复后本机完整 `bash scripts/ci.sh` 全绿（`MACOS_HOST_PASS tests=121`、`moonbit_init=1 exported=59/59`、`C11_ROUNDTRIP_PASS tests=54`、`WINDOWS_STATIC_OK`、`EXTERNAL_APP_INTEGRATION_PASS`、四只读上游 `0 dirty`）；检查点提交 `d60b70177df91fd191f4da30a79b6b5672ddda08` 推送至 `origin prism-ime-bound-value-echo-guard-and-host-polish` 并创建 Draft PR `https://github.com/fluxionlab/prism/pull/26`，实证 GitHub Actions `windows-latest`（`WINDOWS_HOST_PASS tests=89`）、`ubuntu-latest` 与 `macos-latest` 三平台全绿（`macos-latest` 首跑排队 15m 被 runner 取消，重跑一次全绿）；已释放 `_build/` 缓存（本机剩余 3.6Gi）并将设计文档里程碑表 `M-02` 标为 `待审`。
- 上一轮预期核对：
  - 预期 1（`REQ-03` 与 `REQ-05` 双端宿主测试全通过，`req_native_host_remaining` 3 → 0，`M-02` 标为 `待审`）：本步自测已取得本机 `MACOS_HOST_PASS tests=121` 与 CI `WINDOWS_HOST_PASS tests=89` 全绿日志，并标 `M-02` 为 `待审`（待独立验收者复验）。
  - 预期 2（本机 `bash scripts/ci.sh` 退出码 `0` 且 Draft PR `windows-latest`/三平台 CI 实跑全绿）：本步自测与 Draft PR `#26` 三平台 CI 全部退出码 `0` / `SUCCESS`（待独立验收者复验）。
- 本轮预期与预计投入：交付独立验收者按干净克隆复验提交 `d60b70177df91fd191f4da30a79b6b5672ddda08` 与 PR `#26` 三平台 CI 运行记录，验收 `M-02` 并退休风险 `R-02`；预计验收墙钟 5–10 分钟。
- 偏离说明：无。
- 证据位置：`docs/prism-ime-bound-value-echo-guard-and-host-polish/evidence/cycle-3/pre-fix-red.log`、`docs/prism-ime-bound-value-echo-guard-and-host-polish/evidence/cycle-3/post-fix-ci.log`、`docs/prism-ime-bound-value-echo-guard-and-host-polish/evidence/cycle-3/windows-ci-summary.log`、`docs/prism-ime-bound-value-echo-guard-and-host-polish/evidence/cycle-3/pr-checks.log`、`docs/prism-ime-bound-value-echo-guard-and-host-polish/prism-ime-bound-value-echo-guard-and-host-polish-acceptance.md`（末尾「工作者提案」）。
- 用量：无（环境未报告 token/费用）。
- 活动墙钟：约 43 分钟（含本地 `ci.sh` 3 分钟与 Draft PR 三平台 CI 等待/重跑约 30 分钟）。
- 下一步：交由主 agent 派发 `cycle-3` 独立验收者复验 `M-02.1` 及 `M-02` 里程碑。

## c3-accept-dispatch · 主 agent（派发第 3 圈验收者）
- 模型与强度：Gemini 4 Neon / High
- 结论：已核对 `M-02.1` 工作者留下检查点提交 `d60b70177df91fd191f4da30a79b6b5672ddda08`、Draft PR `#26`、`M-02` 已标 `待审` 与验收记录「工作者提案」，派发新验收者执行第 3 圈（`cycle-3`）独立验收。
- 用量：无。
- 活动墙钟：< 1 分钟。
- 下一步：等待第 3 圈验收者结论。

## c3 · 验收者（M-02.1 / M-02 里程碑验收）
- 模型与强度：Gemini 4 Neon / High
- 结论：`接受`（提交 `d60b70177df91fd191f4da30a79b6b5672ddda08` 独立干净克隆全量复验与 Draft PR `#26` 三平台 GitHub Actions CI 实测核验通过；`req_native_host_remaining`: `3 -> 0`；风险 `R-02` 退休，`risks: 2/2`；里程碑 `M-02` 标为 `已完成`，`milestones: 2/3`；`current-milestone` 推进至 `M-03` 并换量 `merge_gates_remaining(down): 2`；下一步进入 `M-03.1`）。
- 上一轮预期核对：
  - 预期 1（`REQ-03` 与 `REQ-05` 双端宿主测试全通过，`req_native_host_remaining` 从 `3` 降至 `0`，`M-02` 标为 `待审`）：**命中**（独立干净克隆先红对照将 `platforms/macos/prism_macos_host.m` 回退至 `f79e1e6`，实证既有 119 项通过且新增 `m02_1_req03` 与 `m02_1_req05` 精确在目标断言失败 `exit 1`；完整 `d60b701` 实测 `MACOS_HOST_PASS tests=121` 全资源归零，直查 GitHub Actions job `163228687210` 原始日志实证 `WINDOWS_HOST_PASS tests=89` 含 `m02_1_req05_windows_dual_keyless_editors_direct_click_ime_cancel` 全资源归零；证据：`evidence/cycle-3/accept-clean-clone.log`、`evidence/cycle-3/accept-prefix-red.log`）。
  - 预期 2（本机完整 `bash scripts/ci.sh` 退出码 `0` 且 Draft PR `windows-latest`/三平台 CI 作业实跑全绿，具备退休 `R-02` 证据）：**命中**（干净克隆 `bash scripts/ci.sh` 返回 `FULL_CI_EXIT_CODE=0`，含 `DOCS_CHECK_PASS docs=5 links=86 canonical_urls=7 scanned_files=198 root_pub=1 app_leaks=0`、`RC_CLEANUP_PASS files=42 audited_structs=35 closure_enums=2 violations=0 unknown=0`、`native 367/367`、`js 361/361`、`wasm-gc 361/361`、`moonbit_init=1 exported=59/59`、`C11_ROUNDTRIP_PASS tests=54`、`MACOS_HOST_PASS tests=121`、`WINDOWS_STATIC_OK`、`EXTERNAL_APP_INTEGRATION_PASS` 与四只读上游 `dirty=0`；`gh run view 52736860503` 实证 `headSha == d60b70177df91fd191f4da30a79b6b5672ddda08` 下 `windows-latest`、`ubuntu-latest`、`macos-latest` 三平台全 `SUCCESS`，`R-02` 退休；证据：`evidence/cycle-3/accept-clean-clone.log`）。
- 本轮预期与预计投入：
  - 预期 1（本地五门禁）：`M-03.1` 合并最新 `origin/main` 后，本地五道门禁（`ci.sh`、`check-docs.sh`、`check-rc-cleanup.sh`、`test-external-app.sh`、`verify-clean-clone.sh`）全部退出码 `0`。
  - 预期 2（PR 合入与三平台 CI）：PR `#26` 转正（`gh pr ready`）并在最终分支 HEAD 上 `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台 CI 全绿后成功 `--merge` 合入 `main`（不传 `--delete-branch`），`merge_gates_remaining` 从 `2` 降至 `0`，`M-03` 标为 `待审`。
  - 预计投入：工作者墙钟约 10–18 分钟，验收者墙钟约 6–10 分钟。
- 偏离说明：无（按规程因 `M-02` 完成切换至 `M-03`，通过 `progress redefine` 将进度量切换为 `merge_gates_remaining(down): 2`）。
- 证据位置：`docs/prism-ime-bound-value-echo-guard-and-host-polish/evidence/cycle-3/accept-clean-clone.log`、`docs/prism-ime-bound-value-echo-guard-and-host-polish/evidence/cycle-3/accept-prefix-red.log`、`docs/prism-ime-bound-value-echo-guard-and-host-polish/prism-ime-bound-value-echo-guard-and-host-polish-acceptance.md`。
- 用量：无（环境未报告 token/费用）。
- 活动墙钟：约 8 分钟（含独立干净克隆 `ci.sh` 3m08s、独立先红对照 48s 及 GitHub Actions 日志直查）。
- 下一步：主 agent 派发工作者执行 `M-03.1`（合并最新 `origin/main`、本地五门禁全绿、转正并合并 PR `#26` 至 `main`，标 `M-03` 为 `待审`）。

## c4-dispatch · 主 agent（派发 M-03.1 工作者）
- 模型与强度：Gemini 4 Neon / High
- 结论：第 3 圈验收判 `接受`，风险 `R-02` 已退休（`risks: 2/2`），里程碑 `M-02` 已标 `已完成`（`milestones: 2/3`），`current-milestone` 推进至 `M-03`；核对状态头与验收记录一致，派发新工作者执行 `M-03.1`（合并最新 `origin/main`、通过本地五道门禁、推送并转正 PR `#26`、确认三平台 CI 全绿后 `gh pr merge --merge` 合入 `main` 并标 `M-03` 为 `待审`）。
- 派发事实交底要点：
  - 当前分支 HEAD 为 `d60b70177df91fd191f4da30a79b6b5672ddda08`（Draft PR `#26` 已在 Run `52736860503` 三平台全绿）；
  - 严禁把 `docs/prism-ime-bound-value-echo-guard-and-host-polish/` 流程目录提交到 PR `#26`（终态后由主 agent 单独落盘同步）；
  - 磁盘运维：执行 `bash scripts/verify-clean-clone.sh` 前可清理本 worktree gitignored `_build/` 缓存，防止 `/System/Volumes/Data` 空间不足；完成后同样保持工作树干净无残留大临时目录；
  - 合并 PR 严禁传 `--delete-branch`；确认三平台 CI 检查注册须用 `until [ "$(gh pr checks prism-ime-bound-value-echo-guard-and-host-polish --json name --jq 'length' 2>/dev/null || echo 0)" -gt 0 ]; do sleep 3; done` 再 `--watch`；
  - 全部验证输出与合入后 `origin/main` SHA、三平台 CI 记录写入 `docs/prism-ime-bound-value-echo-guard-and-host-polish/evidence/cycle-4/`，标 `M-03` 为 `待审`，填写验收记录「工作者提案」与 `retro.md`。
- 用量：无。
- 活动墙钟：< 1 分钟。
- 下一步：等待 `M-03.1` 工作者完成五门禁与 PR 合入。

## c4 · 工作者（M-03.1）
- 模型与强度：Gemini 4 Neon / High
- 结论：完成 `M-03.1`（`REQ-06` 全仓五门禁与 PR `#26` 三平台全绿合入 `main`）：`git fetch origin && git merge --no-edit origin/main` 为 `Already up to date.`（HEAD `d60b70177df91fd191f4da30a79b6b5672ddda08`）；本地五道门禁（`ci.sh`、`check-docs.sh`、`check-rc-cleanup.sh`、`test-external-app.sh`、`verify-clean-clone.sh`）全部退出码 `0` 且执行前后清理 `_build/` 保持 `/System/Volumes/Data` 剩余 3.5Gi；四只读上游 `.deps/{delta,layout,locus,headless}` 均 `dirty=0`；推送分支、转正 PR `#26`（`gh pr ready`）并经轮询与 `gh pr checks --watch` 确认 Run `52736860503`（`headSha == d60b70177df91fd191f4da30a79b6b5672ddda08`）三平台（`ubuntu-latest`、`macos-latest`、`windows-latest`）全部 `SUCCESS` 后，执行 `gh pr merge --merge`（未传 `--delete-branch`）合入 `main`，合入后 `origin/main` SHA 为 `0dfb36fa733544c4ce118f9d36324a408adc61f2`（PR `#26 state=MERGED`）；已将设计文档里程碑表 `M-03` 标为 `待审` 并填写验收记录「工作者提案」。
- 上一轮预期核对：
  - 预期 1（合并最新 `origin/main` 后本地五道门禁全部退出码 `0`）：本步自测五道门禁全部 `exit 0`（待独立验收者在 `origin/main` 干净克隆终验）。
  - 预期 2（PR `#26` 转正且三平台 CI 全绿后 `--merge` 合入 `main`，`merge_gates_remaining` 2 → 0，`M-03` 标为 `待审`）：PR `#26` 已 `MERGED` 至 `origin/main`（`0dfb36fa733544c4ce118f9d36324a408adc61f2`），`M-03` 已标为 `待审`（待独立验收者复验）。
- 本轮预期与预计投入：交付第 4 圈独立验收者在 `origin/main`（`0dfb36fa733544c4ce118f9d36324a408adc61f2`）干净克隆独立终验 `M-03` 与三平台 CI 记录；预计验收墙钟 6–10 分钟。
- 偏离说明：无。
- 证据位置：`docs/prism-ime-bound-value-echo-guard-and-host-polish/evidence/cycle-4/git-merge-origin-main.log`、`docs/prism-ime-bound-value-echo-guard-and-host-polish/evidence/cycle-4/ci.log`、`docs/prism-ime-bound-value-echo-guard-and-host-polish/evidence/cycle-4/check-docs.log`、`docs/prism-ime-bound-value-echo-guard-and-host-polish/evidence/cycle-4/check-rc-cleanup.log`、`docs/prism-ime-bound-value-echo-guard-and-host-polish/evidence/cycle-4/test-external-app.log`、`docs/prism-ime-bound-value-echo-guard-and-host-polish/evidence/cycle-4/verify-clean-clone.log`、`docs/prism-ime-bound-value-echo-guard-and-host-polish/evidence/cycle-4/pr-ready-and-checks.log`、`docs/prism-ime-bound-value-echo-guard-and-host-polish/evidence/cycle-4/pr-merge-and-origin-main.log`、`docs/prism-ime-bound-value-echo-guard-and-host-polish/prism-ime-bound-value-echo-guard-and-host-polish-acceptance.md`（末尾「工作者提案」）。
- 用量：无（环境未报告 token/费用）。
- 活动墙钟：约 10 分钟。
- 下一步：交由主 agent 派发 `cycle-4` 独立验收者在 `origin/main` 干净克隆上复验 `M-03` 及全任务终态。

## c4-accept-dispatch · 主 agent（派发第 4 圈验收者）
- 模型与强度：Gemini 4 Neon / High
- 结论：已核对 `M-03.1` 工作者完成本地五道门禁、PR `#26` 已合入 `origin/main`（`0dfb36fa733544c4ce118f9d36324a408adc61f2`）、`M-03` 已标 `待审` 且验收记录「工作者提案」完整，派发新验收者执行第 4 圈（`cycle-4`）独立验收（在 `origin/main` 干净克隆上核验最终里程碑与三平台 CI 运行记录）。
- 用量：无。
- 活动墙钟：< 1 分钟。
- 下一步：等待第 4 圈验收者终验结论。

## c4 · 验收者（M-03.1 / 最终验收）
- 模型与强度：Gemini 4 Neon / High
- 结论：`已完成`（在 `origin/main` 提交 `0dfb36fa733544c4ce118f9d36324a408adc61f2` 的独立干净克隆上复验 `M-03` 及全任务五道门禁全绿，并直查确认 PR `#26` 三平台 GitHub Actions CI Run `52736860503` 全 `SUCCESS` 且与 `origin/main` 文件树一致；`merge_gates_remaining`: `2 -> 0`；`M-03` 标为 `已完成`，`milestones: 3/3`、`risks: 2/2`、`cycle: 4/5`、`status: 已完成`）。
- 上一轮预期核对：
  - 预期 1（合并最新 `origin/main` 后，本地五道门禁 `ci.sh`、`check-docs.sh`、`check-rc-cleanup.sh`、`test-external-app.sh`、`verify-clean-clone.sh` 全部退出码 `0`）：**命中**（独立检出 `origin/main` `0dfb36fa733544c4ce118f9d36324a408adc61f2` 于临时干净克隆执行 `verify-clean-clone.sh`，完整覆跑五道门禁并退出码 `0`：`DOCS_CHECK_PASS docs=5 links=86 canonical_urls=7 scanned_files=198 root_pub=1 app_leaks=0`、`RC_CLEANUP_SELF_TEST_PASS 24/24`、`RC_CLEANUP_PASS files=42 audited_structs=35 closure_enums=2 violations=0 unknown=0`、`native 367/367`、`js 361/361`、`wasm-gc 361/361`、`moonbit_init=1 exported=59/59`、`C11_ROUNDTRIP_PASS tests=54`、`MACOS_HOST_PASS tests=121`、`WINDOWS_STATIC_OK`、`EXTERNAL_APP_INTEGRATION_PASS`、`CUSTOM_ROOT_C11_PASS`、`CUSTOM_ROOT_MACOS_PASS`、`CLEAN_CLONE_VERIFY_PASS`、四只读上游 `dirty=0`；证据：`evidence/cycle-4/accept-origin-main-clean-clone.log`）。
  - 预期 2（PR `#26` 转正且针对最终分支 HEAD 的 `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台 CI 全绿后成功 `--merge` 合入 `main`，`merge_gates_remaining` 从 `2` 降至 `0`，`M-03` 标为 `待审`）：**命中**（`gh pr view 26` 确认 `state=MERGED`、`isDraft=false`、`mergedAt=2026-12-30T11:56:08Z`、`headRefOid=d60b70177df91fd191f4da30a79b6b5672ddda08`、`mergeCommit.oid=0dfb36fa733544c4ce118f9d36324a408adc61f2`、`git diff d60b701..origin/main --stat` 为空；直查 Run `52736860503` 三作业原始日志全部 `SUCCESS` 且含 `WINDOWS_HOST_PASS tests=89` 与 `MACOS_HOST_PASS tests=121`；`git diff 1a8f164..origin/main` 零 `spine_abi.h`/`platforms/shared/`/`docs/` 变更、2701 行新增零私有路径/下游业务词；证据：`evidence/cycle-4/accept-origin-main-clean-clone.log`、`prism-ime-bound-value-echo-guard-and-host-polish-acceptance.md`）。
- 本轮预期与预计投入：无（任务已进入终态 `已完成`，交回主 agent 收口与队列接力）。
- 偏离说明：无。
- 证据位置：`docs/prism-ime-bound-value-echo-guard-and-host-polish/evidence/cycle-4/accept-origin-main-clean-clone.log`、`docs/prism-ime-bound-value-echo-guard-and-host-polish/prism-ime-bound-value-echo-guard-and-host-polish-acceptance.md`、`docs/prism-ime-bound-value-echo-guard-and-host-polish/prism-ime-bound-value-echo-guard-and-host-polish.md`。
- 用量：无（环境未报告 token/费用）。
- 活动墙钟：约 5 分钟（含 `origin/main` 独立干净克隆完整五门禁实跑 3m25s 及三平台 CI 原始日志直查）。
- 下一步：主 agent 补充 `retro.md` 终态总结、向用户报告、提交并同步 `docs/prism-ime-bound-value-echo-guard-and-host-polish/` 终态记录至 `main`，并启动队列接力会话。

## 终态总结（主 agent）

- **终止状态与原因**：`已完成` — 全部 3 条核心目标契约（`C-01`、`C-02`、`C-03`）通过、全部 6 项编号要求（`REQ-01`..`REQ-06`）落地并经 `origin/main` 干净克隆与三平台 GitHub Actions CI（Run `52736860503`）实测全绿、全部 2 项风险（`R-01`、`R-02`）已退休、全部 3 个里程碑（`M-01`、`M-02`、`M-03`）为 `已完成`；PR `#26`（`https://github.com/fluxionlab/prism/pull/26`）已合入 `origin/main`（`0dfb36fa733544c4ce118f9d36324a408adc61f2`）。
- **立项轮数、圈数与里程碑最终状态**：
  - 立项轮数：`design-round: 0/3`（首轮立项一次通过，批准快照 `approved-d0`）；
  - 实现与验收圈数：`cycle: 4/5`（4 步主路径全部首验一次 `接受`，0 次返工，0 次运行期复评）；
  - 里程碑最终状态：`M-01` `已完成`、`M-02` `已完成`、`M-03` `已完成`（`milestones: 3/3`）；风险：`R-01` `已退休`、`R-02` `已退休`（`risks: 2/2`）。
- **预期核对命中情况**：全流程 9 条可二元判定预期 **9/9 命中**（`d0` 1/1、`c1` 2/2、`c2` 2/2、`c3` 2/2、`c4` 2/2；推进类 4/4 命中、门禁类 5/5 命中）。
- **评审账本统计**：`blocking = 0`，`note = 2`（`N-01`、`N-02`，均在对应实现步落地），`rebutted = 0`，`out-of-scope = 0`，转换为风险 `= 0`。
- **再入次数与原因**：`reentries = 0`（无再入）。
- **实现缺陷、验证缺口与结构性修改**：实现缺陷 `0` 张、验证缺口 `0` 项、逃逸类别分布无；任务自身修复的 5 项产品缺陷（`REQ-01`..`REQ-05`）均在对应步完成结构性收口（含统一 `macos_sync_editor_focus_state` / `win_apply_focused_editor_state` 焦点状态机、双路径 `with_editor_user_edit` + `sync_editor_internal_text_changes` 回声清理、`AppCore::emit_lifecycle_request` 单层非重入 FIFO 排空、`BoxBuilder` `.a11y`/`.focusable` 对称同步与被动滚动根排除、`macos_apply_cursor` `0 -> 1` 守卫刷新）。
- **进度量完整序列**：`merge_gates_remaining(down): 4, 2, 0 || 3, 0 || 2, 0`（`M-01` `req_isomorphic_remaining`: `4 -> 2 -> 0`；`M-02` `req_native_host_remaining`: `3 -> 0`；`M-03` `merge_gates_remaining`: `2 -> 0`）。
- **主干既有缺陷及登记**：无新增主干既有缺陷；全仓门禁零失败、零警告，四只读上游 `.deps/{delta@7a803b7,layout@4639a57,locus@d160a94,headless@c0b970a}` 零污染。
- **编号要求取舍**：无任何放宽或裁剪（`REQ-01`..`REQ-06` 100% 按原文验收通过；仅 `M-01.1` 将 `moon check --deny-warn --target native ./src/...` 按 `scripts/ci.sh` 方式显式展开为全 11/10 包，见 `retro.md` `c1` 偏离说明）。
- **角色用量合计与实测单位成本**：
  - 执行环境未报告 token / 费用（全部角色用量：`无`；付费外部验证已用量：`$0 / $0`）；
  - 主 agent：立项 ~7m + 编排调度 ~4m = ~11m；
  - 独立评审（1 次，首轮立项）：~3m；
  - 工作者（4 步：`M-01.1` ~8m、`M-01.2` ~8m、`M-02.1` ~43m 含 Draft PR 三平台 CI 等待与 `macos-latest` 队列重跑、`M-03.1` ~10m）：合计 ~69m，均值 ~17.3m/步（不含外部 CI 排队约 9.8m/步）；
  - 验收者（4 圈：`c1` ~3m、`c2` ~7m、`c3` ~8m、`c4` ~5m）：合计 ~23m，均值 ~5.8m/圈；
  - 运行期复评次数与圈数之比：`0 / 4 = 0.0`。
- **人工介入次数**：`0`（全程无人值守闭环）。
- **对协议的改进建议**：
  1. 当本地开发机剩余磁盘空间紧张（本轮 `c2` 验收实测 `/System/Volumes/Data` 仅剩 908Mi 时触发 `No space left on device`），`verify-clean-clone.sh` 与独立验收干净克隆会在 `_build/` 上叠加约 700MB–1GB 临时构建产物；建议在同类多阶段任务的项目画像或脚本提示中默认清理主 worktree 已被忽略的 `_build/`，减少磁盘空间触发的临时重试（证据：`evidence/cycle-2/accept-clean-clone.log`）。
  2. 本轮在立项期实读既有回归测试 `platforms/macos/test_macos_host.m:17780-17865` 提前发现 `m03_1_dedup` 与 `REQ-03` `0 -> 1` 跃迁的交互边界并在 `D-03` 纳入 `[NSCursor currentCursor] == prev_ns_cursor` 守卫，避免了 `M-02.1` 返工；建议继续坚持立项期直读相邻回归测试的实践（证据：`prism-ime-bound-value-echo-guard-and-host-polish.md` `D-03` 与 `evidence/cycle-3/accept-clean-clone.log`）。
