# 运行记录：`onscreen-vsync-interactive-shell`

<!-- generated-by: orchestrated-task | template-sha256: e585c1c01309 | generated-at: 2026-12-16 -->

> 本任务属于队列 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v2/prism-v2.md`。主 agent 在任何终止出口（状态头 status 为 已完成、停止尝试、不可实现 或 协议失败）写入终态总结并向用户报告之后、启动接力会话之前，必须先把 `docs/onscreen-vsync-interactive-shell/` 的终态记录提交落盘（执行 `git add -A docs/onscreen-vsync-interactive-shell && (git diff --cached --quiet || git commit -m "docs(onscreen-vsync-interactive-shell): record terminal status")` 并确认 `git status --porcelain` 为空；若本任务直接在 `main` 分支执行，紧接着执行 `git pull --rebase origin main && git push origin main` 将该纯文档终态记录推送至远端，无需重跑 CI；若本任务在隔离 worktree 执行，仅当终态 status 为 `已完成` 时按第 6 条将终态记录合入并推送 `main`，当终态 status 为 `停止尝试`、`不可实现` 或 `协议失败` 时只执行 `git push -u origin onscreen-vsync-interactive-shell` 保留分支与 worktree 现场，严禁将未验收通过的分支推送至 `main`）。完成上述终态记录同步后，使用 `/Users/draco/Work/fluxionlab/prism/main/prompt/skill/new-antigravity-session.md` 中的方法启动一个新的 chat（执行 `bash /Users/draco/Work/fluxionlab/prism/main/prompt/skill/new_antigravity_session.sh -w /Users/draco/Work/fluxionlab/prism/main --model gemini-4-neon-high 'Please execute /Users/draco/Work/fluxionlab/prism/main/docs/prism-v2/prism-v2.md'`），只要启动并确认输出 conversationId 就可以结束，不要自己执行队列文档。主会话中断后恢复的主 agent 到终态时同样执行本条。

---

### d=0 · 主 agent（生成任务、首次立项与派发独立评审）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：已生成 `docs/onscreen-vsync-interactive-shell/onscreen-vsync-interactive-shell-task.md`（模板哈希 `e585c1c01309`，`A 类` 准入，残余容忍 `0`，付费上限 `0 美元`），完成基线全量门禁（`61s` 全绿）与 macOS `CAMetalLayer` + `presentsWithTransaction` + `CADisplayLink`/`NSTimer` 两项最小实验（退休 `R-01`），写出设计文档七部分并用 `prompt/skill/cycle.mjs` 初始化状态头，现派发首次立项独立评审。
- **上一轮预期核对**：无（首次进入）。
- **本轮预期与预计投入**：
  - 预期 1：独立评审核验设计七部分、实验证据与四项通过条件，给出 `通过` 或带精确攻击对象与后果的 `需要修订` 结论（预计投入：约 `3m`）。
- **偏离说明**：无（执行环境为 Antigravity，通过 `invoke_subagent` `TypeName: "self"` / `Model: "inherit"` 派发隔离上下文子 agent，工作目录统一 `cd "/Users/draco/Work/fluxionlab/prism/onscreen-vsync-interactive-shell"`）。
- **证据位置**：
  - `docs/onscreen-vsync-interactive-shell/onscreen-vsync-interactive-shell-task.md`
  - `docs/onscreen-vsync-interactive-shell/onscreen-vsync-interactive-shell.md`
  - `docs/onscreen-vsync-interactive-shell/evidence/d0/baseline-ci.log`
  - `docs/onscreen-vsync-interactive-shell/evidence/d0/exp-macos-metal-displaylink.log`
- **本轮用量**：无（环境未上报 token/费用）。
- **活动墙钟**：约 `5m`。
- **下一步**：派发「独立评审」（首次立项的评审）。

---

### d=0 · 独立评审（首次立项的评审）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`通过`（四项评审条件全部满足，阻塞问题 `0` 项，记入非阻塞实现注意事项 `4` 项 `N-01..N-04`；状态头已更新为 `status: 实现中`、`next-step: M-01.1`，并已在验收记录写入 `M-01.1` 的「下一步要达成的结果」、预期与预计投入）。
- **上一轮预期核对**：
  - 预期 1（主 agent `d=0` 预期「独立评审核验设计七部分、实验证据与四项通过条件，给出 `通过` 或带精确攻击对象与后果的 `需要修订` 结论」）：**命中**（评审账本 `docs/onscreen-vsync-interactive-shell/onscreen-vsync-interactive-shell-review.md` 结论为 `通过`，四项条件逐条核实）。
- **本轮预期与预计投入**：
  - 预期 1（推进）：`M-01.1` 完成后，`bash scripts/ci.sh` 与 `bash scripts/check-docs.sh` 零警告通过，同构三后端、C11 往返与 macOS 原生宿主均实测通过连续 `100` 次 `MouseMove` 合并为 `1` 次帧提交、Live Resize 同步重绘、Onscreen 外壳/`CAMetalLayer`+CG 回退/`NSTimer` 闪烁与零泄漏销毁及负向对照测试。
  - 预期 2（兼容与边界）：既有 `189/186/186` 同构、`32` C11、`52` macOS 无头回归零退化；零新增 `prism_macos_host.m` 必链 `.c` 文件（保持 `verify-clean-clone.sh` 5 文件链接拓扑）；`.deps/{delta,layout,locus}` 零污染且无越界改动。
  - 预期 3（协作）：分支已推送 `origin onscreen-vsync-interactive-shell` 并建立指向 `main` 的草稿 PR 触发三平台 CI。
  - 预计投入：工作者 1 步（约 `15–20m`）+ 验收者 1 圈（约 `5–8m`）。
- **偏离说明**：无。
- **证据位置**：
  - `docs/onscreen-vsync-interactive-shell/onscreen-vsync-interactive-shell-review.md`
  - `docs/onscreen-vsync-interactive-shell/onscreen-vsync-interactive-shell.md`
  - `docs/onscreen-vsync-interactive-shell/onscreen-vsync-interactive-shell-acceptance.md`
  - `docs/onscreen-vsync-interactive-shell/evidence/d0/baseline-ci.log`
  - `docs/onscreen-vsync-interactive-shell/evidence/d0/exp-macos-metal-displaylink.log`
- **本轮用量**：无（环境未上报 token/费用）。
- **活动墙钟**：约 `3m`（含源码核查、`scripts/check-docs.sh` 复跑、`.deps/*` 洁净度核对与 macOS `Prohibited -> Regular` 独立实测探针）。
- **下一步**：`M-01.1`（主 agent 核对状态头与验收记录一致后派发工作者执行 `M-01.1`）。

---

### c=0 -> M-01.1 · 主 agent（处理 d=0 评审结论并派发工作者）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：独立评审（`d=0`）判 `通过`（0 阻塞问题，4 条非阻塞注意事项 `N-01..N-04`），状态头已更新为 `status: 实现中`、`next-step: M-01.1`，核对状态头与验收记录一致；现派发 `M-01.1` 工作者（模型：`Gemini 4 Neon / High`）。
- **上一轮预期核对**：
  - 预期 1（独立评审给出 `通过` 或带攻击对象/后果的 `需要修订`）：**命中**（首次即 `通过`，证据：`onscreen-vsync-interactive-shell-review.md`）。
- **本轮预期与预计投入**：按验收记录 `M-01.1` 预期（工作者约 `15–20m`）。
- **偏离说明**：无。
- **证据位置**：`docs/onscreen-vsync-interactive-shell/onscreen-vsync-interactive-shell-review.md`、`docs/onscreen-vsync-interactive-shell/onscreen-vsync-interactive-shell-acceptance.md`。
- **本轮用量**：无。
- **活动墙钟**：<1m。
- **下一步**：等待 `M-01.1` 工作者完成检查点提交并写入「工作者提案」。

---

### c=1 · M-01.1 · 工作者

- **模型与强度**：Gemini 4 Neon / High
- **结论**：完成 `M-01.1` 全部实现与自查（检查点提交 `b1dd58ecdcbf6bef7087cc287d2d20223d9c5dc9` 已推送至 `origin onscreen-vsync-interactive-shell`，草稿 PR `#9` 已建且三平台 CI 已触发），`M-01` 已标 `待审`，交验收者独立复验。
- **上一轮预期核对**：
  - 预期 1（推进 — `ci.sh` 与 `check-docs.sh` 零警告通过，三后端/C11/macOS 实测 100 次 `MouseMove` 合并为 1 帧、Live Resize 同步重绘、Onscreen 外壳/Metal+CG 回退/`NSTimer` 闪烁/零泄漏与负向对照）：**工作者自测命中**（待验收者独立核验；证据：`evidence/cycle-1/ci.log`、`evidence/cycle-1/check-docs.log`）。
  - 预期 2（兼容与边界 — 既有回归零退化、零新增 `.c` 文件保持 5 文件拓扑、`.deps/*` 零污染）：**工作者自测命中**（证据：`evidence/cycle-1/ci.log`、`evidence/cycle-1/five-file-topology.log`）。
  - 预期 3（协作 — 推送分支并开草稿 PR 触发三平台 CI）：**命中**（草稿 PR `#9` 已建，三平台 CI 已注册；证据：`evidence/cycle-1/draft-pr.log`）。
- **本轮预期与预计投入**：交付验收者独立复验 `M-01`（预计验收 `5–8m`）。
- **偏离说明**：无。
- **证据位置**：
  - 检查点提交：`b1dd58ecdcbf6bef7087cc287d2d20223d9c5dc9`
  - 草稿 PR：`https://github.com/fluxionlab/prism/pull/9`（`docs/onscreen-vsync-interactive-shell/evidence/cycle-1/draft-pr.log`）
  - `docs/onscreen-vsync-interactive-shell/evidence/cycle-1/check-docs.log`
  - `docs/onscreen-vsync-interactive-shell/evidence/cycle-1/ci.log`
  - `docs/onscreen-vsync-interactive-shell/evidence/cycle-1/five-file-topology.log`
  - `docs/onscreen-vsync-interactive-shell/onscreen-vsync-interactive-shell-acceptance.md`（「工作者提案」段）
- **本轮用量**：无（环境未上报 token/费用）。
- **活动墙钟**：约 `26m`。
- **下一步**：交由 `c=1` 验收者对 `M-01` 进行独立干净克隆复验。

---

### M-01.1 -> c=1 · 主 agent（核对检查点并派发验收者）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：核对 `M-01.1` 工作者已留下检查点提交 `b1dd58e`（已推 `origin onscreen-vsync-interactive-shell` 且创建草稿 PR #9）与验收记录「工作者提案」，工作树无未提交产品代码；现新起 `c=1` 验收者独立复验（模型：`Gemini 4 Neon / High`）。
- **上一轮预期核对**：待 `c=1` 验收者独立复验核对。
- **本轮预期与预计投入**：`c=1` 验收者在干净克隆上完成 `M-01` 全套复验与对抗性审查（预计约 `5–8m`）。
- **偏离说明**：无。
- **证据位置**：`docs/onscreen-vsync-interactive-shell/onscreen-vsync-interactive-shell-acceptance.md`、`docs/onscreen-vsync-interactive-shell/evidence/cycle-1/`。
- **本轮用量**：无。
- **活动墙钟**：<1m。
- **下一步**：等待 `c=1` 验收者返回结论。

---

### c=1 · 验收者（复验 `M-01` 检查点 `b1dd58e`）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`接受`（`M-01` 标记为 `已完成`，`milestones: 1/4`，`progress` 追加 `3`，`current-milestone: M-02`，`next-step: M-02.1`，`cycle: 1/6`；0 项实现缺陷，0 项验证缺口）。
- **上一轮预期核对**：
  - 预期 1（推进 — `ci.sh` 与 `check-docs.sh` 零警告通过，同构三后端、C11 往返与 macOS 宿主均实测通过 100 次 `MouseMove` 合并为 1 帧 + Live Resize 同步重绘 + Onscreen 外壳/Metal+CG 回退/`NSTimer` 闪烁/零泄漏及负向对照）：**命中**（独立干净克隆 `evidence/cycle-1/acceptor-clean-clone.log` 实测 `MBTI_ZERO_DRIFT_OK`、`DOCS_CHECK_PASS docs=4 links=44 scanned_files=140 root_pub=1 app_leaks=0`、同构 `191/188/188` 全绿、`C11_ROUNDTRIP_PASS tests=33` + 250 轮长稳、`MACOS_HOST_PASS tests=57` + 200 轮长稳、`WINDOWS_STATIC_OK`）。
  - 预期 2（兼容与边界 — 既有回归零退化、零新增 `.c` 文件保持 5 文件链接拓扑、`.deps/*` 零污染、无越界改动）：**命中**（独立干净克隆 `verify-clean-clone.sh` 实测 `CLEAN_CLONE_VERIFY_PASS moonbit_init=1 exported=33/33 c11=pass macos=pass`；15 个改动文件无新增 `.c`；`.deps/{delta@fdbb1a3,layout@c36d709,locus@bb7d918}` 均 `dirty=0`）。
  - 预期 3（协作 — 分支已推送 `origin onscreen-vsync-interactive-shell` 并建立指向 `main` 的草稿 PR 触发三平台 CI）：**命中**（草稿 PR `#9` @ `b1dd58e`，`ubuntu-latest` 与 `windows-latest` 已绿，`macos-latest` 已触发运行中）。
  - 独立对抗性审查与探针：核查全 15 改动文件无原生 AppKit 业务子控件、无私有绝对路径；独立编写并实测 3 组未覆盖边界（Onscreen+Metal `surface_lost` 注入→恢复→呈现；move+scroll+key 合并后 Live Resize 吸收 `needs_frame` + 挂起未渲染事件直接销毁；`NaN`/`Inf`/`min>max` 约束清洗、负 `run_loop` 参数拒绝与 `request_close` 立即退出），全绿（`evidence/cycle-1/acceptor-adversarial-probe.log`：`ADVERSARIAL_PROBE_PASS bytes_rc=85/85 menu_live=0 image_live=0 runtime_clean=1`）。
- **本轮预期与预计投入**：
  - 预期 1（推进）：`M-02.1` 检查点提交后，`bash scripts/ci.sh`、`bash scripts/check-docs.sh` 与 `bash scripts/verify-clean-clone.sh` 零警告通过，构建 `prism_demo_app`（`moonbit_init=1`）、拒绝非法 `--smoke-exit-after-frames` 参数并输出 `MACOS_DEMO_SMOKE_PASS`（`frames>=3`、`blink_ticks>=1`、`runtime_clean=1`、全存活计数归零）。
  - 预期 2（远端 CI — 退休 `风险 R-03` macOS 侧）：草稿 PR `#9` 最新提交上 `check (macos-latest)` 与 `check (ubuntu-latest)` 均绿且日志含 `MACOS_DEMO_SMOKE_PASS`。
  - 预期 3（兼容与边界）：既有 `191/188/188` 同构、`33` C11、`57` macOS、`WINDOWS_STATIC_OK` 与 5 文件链接拓扑零退化，`.deps/*` 零污染。
  - 预计投入：工作者 1 步（约 `10–15m`，含 `macos-latest` CI 等待）+ 验收者 1 圈（约 `5–8m`）。
- **偏离说明**：无。
- **证据位置**：
  - `docs/onscreen-vsync-interactive-shell/evidence/cycle-1/acceptor-clean-clone.log`
  - `docs/onscreen-vsync-interactive-shell/evidence/cycle-1/acceptor-adversarial-probe.log`
  - `docs/onscreen-vsync-interactive-shell/onscreen-vsync-interactive-shell-acceptance.md`
  - `docs/onscreen-vsync-interactive-shell/onscreen-vsync-interactive-shell.md`
- **本轮用量**：无（环境未上报 token/费用）。
- **活动墙钟**：约 `6m`（含独立干净克隆全量 `ci.sh` + `verify-clean-clone.sh` `2m15s` 与对抗性探针编译实测）。
- **下一步**：`M-02.1`（主 agent 派发新工作者执行 `M-02.1`）。

---

### c=1 -> M-02.1 · 主 agent（处理 c=1 验收结论并派发 M-02.1 工作者）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`c=1` 验收者判 `接受`（`M-01` 已标 `已完成`，`milestones: 1/4`，`progress: 4, 3`，`cycle: 1/6`，`current-milestone: M-02`，`next-step: M-02.1`），核对状态头与验收记录一致；现新起 `M-02.1` 工作者（模型：`Gemini 4 Neon / High`）。
- **上一轮预期核对**：已由 `c=1` 验收者逐条核对命中。
- **本轮预期与预计投入**：按验收记录 `M-02.1` 预期（工作者约 `10–15m` 含远端 `macos-latest` CI）。
- **偏离说明**：无。
- **证据位置**：`docs/onscreen-vsync-interactive-shell/onscreen-vsync-interactive-shell-acceptance.md`、`docs/onscreen-vsync-interactive-shell/evidence/cycle-1/`。
- **本轮用量**：无。
- **活动墙钟**：<1m。
- **下一步**：等待 `M-02.1` 工作者完成检查点提交与提案。


---

### c=2 · M-02.1 · 工作者

- **模型与强度**：Gemini 4 Neon / High
- **结论**：完成 `M-02.1` 全部实现、自查与远端三平台 CI 实测（检查点提交 `9e47f42b44a9ccbe690ad64e4846bc81c392a6bf` 已推送至 `origin onscreen-vsync-interactive-shell`，草稿 PR `#9` Run `49763923970` `ubuntu-latest`/`windows-latest`/`macos-latest` 三平台全绿），`M-02` 已标 `待审`，交验收者独立复验。
- **上一轮预期核对**：
  - 预期 1（推进 — `ci.sh`、`check-docs.sh`、`verify-clean-clone.sh` 零警告通过，构建 `prism_demo_app` `moonbit_init=1`，拒绝非法 CLI 参数并输出 `MACOS_DEMO_SMOKE_PASS` 且全存活计数归零）：**工作者自测命中**（待验收者独立核验；证据：`evidence/cycle-2/ci.log`、`evidence/cycle-2/check-docs.log`、`evidence/cycle-2/verify-clean-clone.log`、`evidence/cycle-2/self-check-adversarial.log`）。
  - 预期 2（远端 CI — 退休 `风险 R-03` macOS 侧）：**命中**（GitHub Actions Run `49763923970` on `9e47f42`：`check (macos-latest)`、`check (ubuntu-latest)`、`check (windows-latest)` 均 `success`，`macos-latest` 日志含两次 `MACOS_DEMO_SMOKE_PASS`；证据：`evidence/cycle-2/github-ci-summary.json`、`evidence/cycle-2/github-ci-macos-excerpt.log`）。
  - 预期 3（兼容与边界 — 既有 `191/188/188` 同构、`33` C11、`57` macOS、`WINDOWS_STATIC_OK`、5 文件拓扑零退化且 `.deps/*` 0 污染）：**工作者自测命中**（证据：`evidence/cycle-2/ci.log`、`evidence/cycle-2/verify-clean-clone.log`）。
- **本轮预期与预计投入**：交付验收者独立复验 `M-02`（预计验收 `5–8m`）。
- **偏离说明**：无。
- **证据位置**：
  - 检查点提交：`9e47f42b44a9ccbe690ad64e4846bc81c392a6bf`
  - `docs/onscreen-vsync-interactive-shell/evidence/cycle-2/check-docs.log`
  - `docs/onscreen-vsync-interactive-shell/evidence/cycle-2/native-host-gate.log`
  - `docs/onscreen-vsync-interactive-shell/evidence/cycle-2/ci.log`
  - `docs/onscreen-vsync-interactive-shell/evidence/cycle-2/verify-clean-clone.log`
  - `docs/onscreen-vsync-interactive-shell/evidence/cycle-2/self-check-adversarial.log`
  - `docs/onscreen-vsync-interactive-shell/evidence/cycle-2/github-ci-summary.json`
  - `docs/onscreen-vsync-interactive-shell/evidence/cycle-2/github-ci-macos-excerpt.log`
  - `docs/onscreen-vsync-interactive-shell/onscreen-vsync-interactive-shell-acceptance.md`（「工作者提案」段）
- **本轮用量**：无（环境未上报 token/费用）。
- **活动墙钟**：约 `20m`。
- **下一步**：交由 `c=2` 验收者对 `M-02` 进行独立干净克隆复验。

---

### M-02.1 -> c=2 · 主 agent（核对检查点并派发 c=2 验收者）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：核对 `M-02.1` 工作者已留下检查点提交 `9e47f42`（已推 `origin onscreen-vsync-interactive-shell`，PR #9 三平台 CI Run `49763923970` 已运行）与验收记录「工作者提案」，工作树无未提交产品代码；现新起 `c=2` 验收者独立复验（模型：`Gemini 4 Neon / High`）。
- **上一轮预期核对**：待 `c=2` 验收者独立复验核对。
- **本轮预期与预计投入**：`c=2` 验收者在干净克隆上完成 `M-02` 全套复验、远端 `macos-latest` CI 日志核验及对抗性审查（预计约 `5–8m`）。
- **偏离说明**：无。
- **证据位置**：`docs/onscreen-vsync-interactive-shell/onscreen-vsync-interactive-shell-acceptance.md`、`docs/onscreen-vsync-interactive-shell/evidence/cycle-2/`。
- **本轮用量**：无。
- **活动墙钟**：<1m。
- **下一步**：等待 `c=2` 验收者返回结论。

---

### c=2 · 验收者（复验 `M-02` 检查点 `9e47f42`）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`接受`（`M-02` 标记为 `已完成`，`milestones: 2/4`，`progress` 追加 `2`，`risks: 1/4`（`风险 R-03` macOS 侧已实测退休，Windows 侧待 `M-03`），`current-milestone: M-03`，`next-step: M-03.1`，`cycle: 2/6`；0 项实现缺陷，0 项验证缺口）。
- **上一轮预期核对**：
  - 预期 1（推进 — `ci.sh`、`check-docs.sh`、`verify-clean-clone.sh` 零警告通过，构建 `prism_demo_app` `moonbit_init=1`，拒绝非法 `--smoke-exit-after-frames` 参数并输出 `MACOS_DEMO_SMOKE_PASS` 全项断言通过）：**命中**（独立干净克隆 `9e47f42` 实测 `evidence/cycle-2/acceptor-clean-clone.log`：`DOCS_CHECK_PASS docs=4 links=44 scanned_files=141 root_pub=1 app_leaks=0`、`MBTI_ZERO_DRIFT_OK`、`test-native-host-gate.sh` 通过、`prism_demo_app moonbit_init=1`、10 组非法 CLI 拒绝 + `--help` 通过、AUTO/Metal 与 CG-fallback+dark 均输出 `MACOS_DEMO_SMOKE_PASS` 且 `frames=3 backing_draws=3 blink_ticks=3 timed_out=0 runtime_clean=1` 全存活计数归零、`CLEAN_CLONE_VERIFY_PASS moonbit_init=1 exported=33/33 c11=pass macos=pass`）。
  - 预期 2（远端 CI — 退休 `风险 R-03` macOS 侧）：**命中**（独立查询 `gh pr view 9` / `gh pr checks 9` / `gh run view --job 153305435349 --log`，核实 Run `49763923970` on `9e47f42`：`check (ubuntu-latest)` `2m24s`、`check (macos-latest)` `3m44s`、`check (windows-latest)` `3m3s` 三平台全部 `success`，远端 `macos-latest` 日志实测 `prism_demo_app moonbit_init=1` 及 AUTO/Metal 与 CG-fallback+dark 两次 `MACOS_DEMO_SMOKE_PASS`，各 `~0.6s` 无挂死无超时且全存活计数归零）。
  - 预期 3（兼容与边界 — 既有 `191/188/188` 同构、`33` C11、`57` macOS、`WINDOWS_STATIC_OK`、5 文件链接拓扑零退化且 `.deps/*` 零污染）：**命中**（独立干净克隆全绿；`.deps/{delta@fdbb1a3,layout@c36d709,locus@bb7d918}` 均 `dirty=0`；全量 diff 无禁用 AppKit 原生业务子控件与私有绝对路径）。
  - 独立对抗性审查与探针（`evidence/cycle-2/acceptor-adversarial-probe.log`）：独立编译 `prism_demo_app` 核查 `NM_MOONBIT_INIT_COUNT=1`，实测正向边界矩阵（`N=1`+`blink=40`、`N=1`+`blink=0`、`N=3`+`blink=0` 无挂死、`--opt=val` 语法+`320x240`+`--light`+UTF-8 标题、`--backend=metal`+`--system`）、5 次连续重启稳定 `menu_live=0 runtime_clean=1`、强制超时 `--timeout-ms 80` 返回非零且 `timed_out=1` 仍零泄漏、以及 18 组扩展非法 CLI（溢出、前导空格、`Inf`/`-Inf`、越界、空 `--title=` 等）全部返回退出码 `2`；另观察极小 `64x64` 视口下编辑器被裁剪出视口属预期布局行为（`blink=0` 仍零泄漏通过）。
  - `c=2` 估算核对点（设计第 7 节）：前两里程碑均 1 圈 0 缺陷一次通过，工作者实测均值 `23m/步`、验收者 `5.5m/圈`，`C = 6` 估算与剩余 `M-03`/`M-04` 吻合，无需复评或调整。
- **本轮预期与预计投入**：
  - 预期 1（远端 Windows CI 实测 — 推进 + 退休 `风险 R-02` 与 `风险 R-03`）：草稿 PR `#9` 最新提交上 `check (windows-latest)`、`check (macos-latest)`、`check (ubuntu-latest)` 三平台全绿，且 `windows-latest` 日志实测通过 MSVC `-W4 -WX`、`test_windows_host.exe`（含 100→1 合并、Live Resize、DXGI `Present1`/GDI 回退、中/侧键、`WM_GETMINMAXINFO`、深色标题栏、`SetTimer`、200 轮长稳）及 `prism_demo_app.exe`（`moonbit_init=1`、非法 CLI 拒绝、`WINDOWS_DEMO_SMOKE_PASS` 全资源归零）。
  - 预期 2（本机门禁与静态边界）：本机干净克隆通过 `ci.sh`、`check-docs.sh`、`test-native-host-gate.sh` 与 `WINDOWS_STATIC_OK`（覆盖 `prism_demo_app.cpp` 与 Win32 控件禁用规则），`.mbti` 零漂移、`.deps/*` 零污染。
  - 预期 3（既有回归零退化）：`191/188/188` 同构、`33` C11、`57` macOS、`MACOS_DEMO_SMOKE_PASS` 与 5 文件链接拓扑零退化。
  - 预计投入：工作者 1 步（约 `20–30m`，含 `windows-latest` CI 实测）+ 验收者 1 圈（约 `5–8m`）。
- **偏离说明**：无。
- **证据位置**：
  - `docs/onscreen-vsync-interactive-shell/evidence/cycle-2/acceptor-clean-clone.log`
  - `docs/onscreen-vsync-interactive-shell/evidence/cycle-2/acceptor-adversarial-probe.log`
  - `docs/onscreen-vsync-interactive-shell/onscreen-vsync-interactive-shell-acceptance.md`
  - `docs/onscreen-vsync-interactive-shell/onscreen-vsync-interactive-shell.md`
- **本轮用量**：无（环境未上报 token/费用）。
- **活动墙钟**：约 `6m`（含独立干净克隆 `ci.sh` + `verify-clean-clone.sh` `2m31s`、远端 CI 日志核验及对抗性边界探针实测）。
- **下一步**：`M-03.1`（主 agent 派发新工作者执行 `M-03.1`）。

---

### c=2 -> M-03.1 · 主 agent（处理 c=2 验收结论并派发 M-03.1 工作者）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`c=2` 验收者判 `接受`（`M-02` 已标 `已完成`，`milestones: 2/4`，`progress: 4, 3, 2`，`cycle: 2/6`，`current-milestone: M-03`，`next-step: M-03.1`；`c=2` 估算核对点维持 `C=6`），核对状态头与验收记录一致；现新起 `M-03.1` 工作者（模型：`Gemini 4 Neon / High`）。
- **上一轮预期核对**：已由 `c=2` 验收者逐条核对命中。
- **本轮预期与预计投入**：按验收记录 `M-03.1` 预期（工作者约 `20–30m` 含 `windows-latest` CI 实测）。
- **偏离说明**：无。
- **证据位置**：`docs/onscreen-vsync-interactive-shell/onscreen-vsync-interactive-shell-acceptance.md`、`docs/onscreen-vsync-interactive-shell/evidence/cycle-2/`。
- **本轮用量**：无。
- **活动墙钟**：<1m。
- **下一步**：等待 `M-03.1` 工作者完成检查点提交、远端三平台 CI 实测与提案。


---

### c=3 · M-03.1 · 工作者

- **模型与强度**：Gemini 4 Neon / High
- **结论**：完成 `M-03.1` 全部实现、同类烟测退出条件结构性修复、本机全量门禁/干净克隆自查及远端三平台 GitHub Actions CI 实测（最终检查点提交 `3ca3b32e2a0545942153e0d0d72cb0b62b0118c1` 已推送至 `origin onscreen-vsync-interactive-shell`，PR `#9` Run `49772186792` `windows-latest`/`macos-latest`/`ubuntu-latest` 三平台全绿），`M-03` 已标 `待审`，交验收者独立复验。
- **上一轮预期核对**：
  - 预期 1（远端 Windows CI 实测 — 推进 + 退休 `风险 R-02` 与 `风险 R-03`）：**工作者自测命中**（待验收者独立核验；Run `49772186792` on `3ca3b32` 三平台全绿，`windows-latest` 实测 MSVC `-W4 -WX` 零警告、`WINDOWS_HOST_PASS tests=62 ... swapchain_live=0 runtime_clean=1`、`ENDURANCE_200_WINDOWS_PASS ... drift_mb=-35.00`、`prism_demo_app.exe` `moonbit_init=1`、非法 CLI 拒绝及 AUTO/DXGI 与 WIC/GDI+dark 两组 `WINDOWS_DEMO_SMOKE_PASS`；证据：`evidence/cycle-3/github-ci-summary.json`、`evidence/cycle-3/github-ci-windows-excerpt.log`）。
  - 预期 2（本机门禁与静态边界）：**工作者自测命中**（`DOCS_CHECK_PASS docs=4 links=44 scanned_files=142 root_pub=1 app_leaks=0`、`test-native-host-gate.sh`、`ci.sh` 含 `WINDOWS_STATIC_OK`、`verify-clean-clone.sh` 均全绿，`.deps/*` 0 污染；证据：`evidence/cycle-3/check-docs.log`、`native-host-gate.log`、`ci.log`、`verify-clean-clone.log`）。
  - 预期 3（既有回归零退化）：**工作者自测命中**（`191/188/188` 同构、`33` C11 + 250 轮、`57` macOS + 200 轮 + 2 组 `MACOS_DEMO_SMOKE_PASS`、`CLEAN_CLONE_VERIFY_PASS moonbit_init=1 exported=33/33`；证据：`evidence/cycle-3/ci.log`、`verify-clean-clone.log`、`github-ci-macos-excerpt.log`）。
- **本轮预期与预计投入**：交付验收者独立复验 `M-03`（预计验收 `5–8m`）。
- **偏离说明**：无。
- **证据位置**：
  - 最终检查点提交：`3ca3b32e2a0545942153e0d0d72cb0b62b0118c1`（前序：`22801ab`、`62ddd0c`）
  - `docs/onscreen-vsync-interactive-shell/evidence/cycle-3/check-docs.log`
  - `docs/onscreen-vsync-interactive-shell/evidence/cycle-3/native-host-gate.log`
  - `docs/onscreen-vsync-interactive-shell/evidence/cycle-3/ci.log`
  - `docs/onscreen-vsync-interactive-shell/evidence/cycle-3/verify-clean-clone.log`
  - `docs/onscreen-vsync-interactive-shell/evidence/cycle-3/github-ci-summary.json`
  - `docs/onscreen-vsync-interactive-shell/evidence/cycle-3/github-ci-windows-excerpt.log`
  - `docs/onscreen-vsync-interactive-shell/evidence/cycle-3/github-ci-macos-excerpt.log`
  - `docs/onscreen-vsync-interactive-shell/onscreen-vsync-interactive-shell-acceptance.md`（「工作者提案」段）
- **本轮用量**：无（环境未上报 token/费用）。
- **活动墙钟**：约 `44m`（含 3 轮远端 CI 实测与末轮 `macos-latest` 排队等待）。
- **下一步**：交由 `c=3` 验收者对 `M-03` 进行独立复验。

---

### M-03.1 -> c=3 · 主 agent（核对检查点并派发 c=3 验收者）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：核对 `M-03.1` 工作者已留下检查点提交 `3ca3b32`（已推 `origin onscreen-vsync-interactive-shell`，PR #9 Run `49772186792` 三平台 CI 已全绿）与验收记录「工作者提案」，工作树无未提交产品代码；现新起 `c=3` 验收者独立复验（模型：`Gemini 4 Neon / High`）。
- **上一轮预期核对**：待 `c=3` 验收者独立复验核对。
- **本轮预期与预计投入**：`c=3` 验收者在干净克隆上完成 `M-03` 全套复验、远端 `windows-latest` CI 日志深度审计与对抗性代码/静态审查（预计约 `5–8m`）。
- **偏离说明**：无。
- **证据位置**：`docs/onscreen-vsync-interactive-shell/onscreen-vsync-interactive-shell-acceptance.md`、`docs/onscreen-vsync-interactive-shell/evidence/cycle-3/`。
- **本轮用量**：无。
- **活动墙钟**：<1m。
- **下一步**：等待 `c=3` 验收者返回结论。

---

### c=3 · 验收者（复验 `M-03` 检查点 `3ca3b32`）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`接受`（`M-03` 标记为 `已完成`，`milestones: 3/4`，`progress` 追加 `1`，`risks: 3/4`（`风险 R-02` 与 `风险 R-03` 双端均已实测退休），`current-milestone: M-04`，`next-step: M-04.1`，`cycle: 3/6`；0 项实现缺陷，0 项验证缺口）。
- **上一轮预期核对**：
  - 预期 1（远端 Windows CI 实测 — 推进 + 退休 `风险 R-02` 与 `风险 R-03`）：**命中**（独立查询 `gh pr view 9`、`gh pr checks 9`、`gh run view 49772186792` 并全量下载三平台日志 `acceptor-gh-windows-full.log` / `acceptor-gh-macos-full.log` / `acceptor-gh-ubuntu-full.log`：commit `3ca3b32e2a0545942153e0d0d72cb0b62b0118c1` 上 `check (windows-latest)` `3m15s`、`check (macos-latest)` `2m22s`、`check (ubuntu-latest)` `2m8s` 三平台全绿；`windows-latest` 实测 MSVC `-std:c++17 -MT -W4 -WX` 零警告、`WINDOWS_HOST_PASS tests=62` 含新增 6 项（`m03_windows_onscreen_shell` `backend=1 dxgi=1 presents=6 full=4 dirty=2 resize_bufs=2 dwm_dark=1`、`m03_windows_onscreen_gdi_fallback` `gdi_presents=4 wm_paint=1 upright_parity=1`、`m03_windows_middle_and_xbuttons` `mbutton=4 xbutton=8`、`m03_windows_vsync_100_mouse_move_coalescing` `100 moves -> 1 commit, capture_sync=1, live_resize_sync=1`、`m03_windows_run_loop_vsync_and_blink` `vsync_ticks=5 blink_ticks=2 frames=3 draws=2`、`m03_windows_post_onscreen_headless_compatibility` `visible=0 sync=1 clean=1`）、`ENDURANCE_200_WINDOWS_PASS` `drift_mb=-35.00`、`swapchain_live=0`、`runtime_clean=1`，以及 `prism_demo_app.exe` `moonbit_init=1`、11 组非法 CLI 拒绝 + `--help`、AUTO/DXGI 与 WIC/GDI+dark 两组 `WINDOWS_DEMO_SMOKE_PASS` 且 `frames=3`、`backing_draws>=1`、`blink_ticks>=1`、`timed_out=0`、全存活计数归零）。
  - 预期 2（本机门禁与静态边界）：**命中**（独立干净克隆 `3ca3b32` 实测 `evidence/cycle-3/acceptor-clean-clone.log`：`DOCS_CHECK_PASS docs=4 links=44 scanned_files=142 root_pub=1 app_leaks=0`、`MBTI_ZERO_DRIFT_OK`、`test-native-host-gate.sh` 全绿、`ci.sh` 含 `WINDOWS_STATIC_OK` 全绿、`verify-clean-clone.sh` 全绿 `CLEAN_CLONE_VERIFY_PASS moonbit_init=1 exported=33/33 c11=pass macos=pass`，`.deps/{delta@fdbb1a3,layout@c36d709,locus@bb7d918}` 均 `dirty=0`，全分支 diff 无私有绝对路径与禁用 Win32/AppKit 业务子控件）。
  - 预期 3（既有回归零退化）：**命中**（独立干净克隆实测 `191` native / `188` js / `188` wasm-gc 同构、`33` C11 + 250 轮长稳、`57` macOS + 200 轮长稳 + 2 组 `MACOS_DEMO_SMOKE_PASS`、5 文件共享 C 链接拓扑零退化）。
  - 独立对抗性审查与探针（`evidence/cycle-3/acceptor-adversarial-probe.log`）：逐行审计 `9e47f42..3ca3b32` 全 7 文件 diff，核实 `N-03`/`N-04`、DXGI `FLIP_SEQUENTIAL` 首帧及 `ResizeBuffers` 后全量 `Present1` + 脏矩形钳制 + `CopyResource` 释放 + 设备丢失路由、GDI 负高度 top-down DIB、全定时器 `KillTimer` 与 `IDXGISwapChain1` 归零；实测修订后的 macOS `check_smoke_exit` 在 `--blink-ms 0`、`--blink-ms 10`、`--blink-ms 15 --backend cg --dark` 及 `--timeout-ms 80` 强制超时均按契约通过且零泄漏；实测 Win32 禁用控件 grep 负向对照准确捕获 `L"BUTTON"`；非 Windows `clang++ -std=c++17 -Wall -Wextra -Werror -fsyntax-only` 验证 `prism_windows_host.h` 零警告。
- **本轮预期与预计投入**：
  - 预期 1（PR 合入与远端三平台 CI — 退休 `风险 R-04`）：`M-04.1` 合并最新 `origin/main`（不用 rebase）、转正 PR `#9`、最新提交上 `ubuntu-latest`/`macos-latest`/`windows-latest` 三平台 CI 全绿后经 `gh pr merge onscreen-vsync-interactive-shell --merge`（不传 `--delete-branch`）正式合入 `main`。
  - 预期 2（`origin/main` 独立干净克隆终验）：`c=4` 验收者在 `origin/main` 干净克隆零手工修补通过 `ensure-deps.sh`、`check-docs.sh`、`update-mbti.sh` 零漂移、`test-native-host-gate.sh`、`ci.sh` 与 `verify-clean-clone.sh`，`.deps/*` 0 污染。
  - 预期 3（全量回归零退化）：同构 `191/188/188`、C11 `33` + 250 轮、macOS `57` + 200 轮 + 2 组 Demo 烟测、Windows `62` + 200 轮 + 2 组 Demo 烟测（远端 CI）、`WINDOWS_STATIC_OK` 与 `CLEAN_CLONE_VERIFY_PASS moonbit_init=1 exported=33/33` 全部达标。
  - 预计投入：工作者 1 步（约 `10–15m`）+ 验收者 1 圈终验（约 `6–8m`）。
- **偏离说明**：无。
- **证据位置**：
  - `docs/onscreen-vsync-interactive-shell/evidence/cycle-3/acceptor-clean-clone.log`
  - `docs/onscreen-vsync-interactive-shell/evidence/cycle-3/acceptor-adversarial-probe.log`
  - `docs/onscreen-vsync-interactive-shell/evidence/cycle-3/acceptor-gh-windows-full.log`
  - `docs/onscreen-vsync-interactive-shell/evidence/cycle-3/acceptor-gh-macos-full.log`
  - `docs/onscreen-vsync-interactive-shell/evidence/cycle-3/acceptor-gh-ubuntu-full.log`
  - `docs/onscreen-vsync-interactive-shell/onscreen-vsync-interactive-shell-acceptance.md`
  - `docs/onscreen-vsync-interactive-shell/onscreen-vsync-interactive-shell.md`
- **本轮用量**：无（环境未上报 token/费用）。
- **活动墙钟**：约 `6m`（含独立干净克隆全量 `ci.sh` + `verify-clean-clone.sh` `2m23s`、三平台远端 CI 日志全量审计、7 文件 diff 逐行核查与对抗性探针）。
- **下一步**：`M-04.1`（主 agent 派发新工作者执行 `M-04.1`）。

---

### c=3 -> M-04.1 · 主 agent（处理 c=3 验收结论并派发 M-04.1 工作者）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`c=3` 验收者判 `接受`（`M-03` 已标 `已完成`，`milestones: 3/4`，`risks: 3/4`，`progress: 4, 3, 2, 1`，`cycle: 3/6`，`current-milestone: M-04`，`next-step: M-04.1`），核对状态头与验收记录一致；现新起 `M-04.1` 工作者执行最终合入 `main` 步（模型：`Gemini 4 Neon / High`）。
- **上一轮预期核对**：已由 `c=3` 验收者逐条核对命中。
- **本轮预期与预计投入**：按验收记录 `M-04.1` 预期（工作者约 `10–15m` 含 `origin/main` 合并、本机门禁与 PR #9 转正/CI 观察/合入）。
- **偏离说明**：无。
- **证据位置**：`docs/onscreen-vsync-interactive-shell/onscreen-vsync-interactive-shell-acceptance.md`、`docs/onscreen-vsync-interactive-shell/evidence/cycle-3/`。
- **本轮用量**：无。
- **活动墙钟**：<1m。
- **下一步**：等待 `M-04.1` 工作者完成 PR #9 合入 `origin/main` 与提案。

---

### c=4 · M-04.1 · 工作者

- **模型与强度**：Gemini 4 Neon / High
- **结论**：完成 `M-04.1` 全部执行与自查：`origin/main`（合并前 `783c62c`）已同步（`Already up to date.`），本机全量门禁（`check-docs.sh`、`update-mbti.sh`、`test-native-host-gate.sh`、`ci.sh`、`verify-clean-clone.sh`）零警告全绿，PR `#9` 已转正（`isDraft=false`）、在最新 head `3ca3b32e2a0545942153e0d0d72cb0b62b0118c1` 上确认 Run `49772186792` 三平台 CI（`ubuntu-latest`/`macos-latest`/`windows-latest`）全绿，并经 `gh pr merge onscreen-vsync-interactive-shell --merge`（未删分支）正式合入 `origin/main`（合并提交 `afaa4becf6d67e01f5482f74405d95a0f8001de2`）；`M-04` 已标 `待审`，交 `c=4` 验收者在 `origin/main` 独立干净克隆完成终验。
- **上一轮预期核对**：
  - 预期 1（PR 合入与远端三平台 CI — 退休 `风险 R-04`）：**工作者自测命中**（待验收者独立核验；PR `#9` `state=MERGED`、`isDraft=false`、`mergeCommit=afaa4becf6d67e01f5482f74405d95a0f8001de2`，Run `49772186792` 三平台均 `SUCCESS`，分支与 worktree 保留；证据：`evidence/cycle-4/pr-checks-pre-merge.log`、`pr-pre-merge.json`、`pr-merge.log`、`pr-post-merge.json`）。
  - 预期 2（本机门禁与 `.deps/*` 边界）：**工作者自测命中**（`DOCS_CHECK_PASS docs=4 links=44 scanned_files=142 root_pub=1 app_leaks=0`、`update-mbti.sh` 零漂移、`test-native-host-gate.sh` 通过、`ci.sh` 全绿、`verify-clean-clone.sh` `CLEAN_CLONE_VERIFY_PASS moonbit_init=1 exported=33/33 c11=pass macos=pass`，`.deps/{delta@fdbb1a3,layout@c36d709,locus@bb7d918}` 均 `dirty=0`；证据：`evidence/cycle-4/deps-and-mbti.log`、`check-docs.log`、`native-host-gate.log`、`ci.log`、`verify-clean-clone.log`）。
  - 预期 3（全量回归零退化）：**工作者自测命中**（`191/188/188` 同构、`33` C11 + 250 轮、`57` macOS + 200 轮 + 2 组 `MACOS_DEMO_SMOKE_PASS`、`62` Windows + 200 轮 + 2 组 `WINDOWS_DEMO_SMOKE_PASS`（远端 CI）、`WINDOWS_STATIC_OK`、`CLEAN_CLONE_VERIFY_PASS moonbit_init=1 exported=33/33`）。
- **本轮预期与预计投入**：交付 `c=4` 验收者在 `origin/main`（`afaa4becf6d67e01f5482f74405d95a0f8001de2`）独立干净克隆完成终验（预计验收 `6–8m`）。
- **偏离说明**：无。
- **证据位置**：
  - `origin/main` 合并提交：`afaa4becf6d67e01f5482f74405d95a0f8001de2`（PR `#9`，head `3ca3b32e2a0545942153e0d0d72cb0b62b0118c1`）
  - `docs/onscreen-vsync-interactive-shell/evidence/cycle-4/deps-and-mbti.log`
  - `docs/onscreen-vsync-interactive-shell/evidence/cycle-4/check-docs.log`
  - `docs/onscreen-vsync-interactive-shell/evidence/cycle-4/native-host-gate.log`
  - `docs/onscreen-vsync-interactive-shell/evidence/cycle-4/ci.log`
  - `docs/onscreen-vsync-interactive-shell/evidence/cycle-4/verify-clean-clone.log`
  - `docs/onscreen-vsync-interactive-shell/evidence/cycle-4/pr-checks-pre-merge.log`
  - `docs/onscreen-vsync-interactive-shell/evidence/cycle-4/pr-pre-merge.json`
  - `docs/onscreen-vsync-interactive-shell/evidence/cycle-4/pr-merge.log`
  - `docs/onscreen-vsync-interactive-shell/evidence/cycle-4/pr-post-merge.json`
  - `docs/onscreen-vsync-interactive-shell/onscreen-vsync-interactive-shell-acceptance.md`（「工作者提案」段）
- **本轮用量**：无（环境未上报 token/费用）。
- **活动墙钟**：约 `5m`。
- **下一步**：交由 `c=4` 验收者在 `origin/main` 独立干净克隆上完成终验。

---

### M-04.1 -> c=4 · 主 agent（核对合入提交并派发 c=4 终验验收者）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：核对 `M-04.1` 工作者已完成 PR `#9` 正式 `--merge` 合入 `origin/main`（合并提交 `afaa4be`，分支与 worktree 保留未删）并写入「工作者提案」；现新起 `c=4` 验收者在 `origin/main` 独立干净克隆上执行终验（模型：`Gemini 4 Neon / High`）。
- **上一轮预期核对**：待 `c=4` 终验验收者独立复验核对。
- **本轮预期与预计投入**：`c=4` 验收者在 `origin/main`（`afaa4be`）独立干净克隆上完成全部契约与全量门禁终验（预计约 `6–8m`）。
- **偏离说明**：无。
- **证据位置**：`docs/onscreen-vsync-interactive-shell/onscreen-vsync-interactive-shell-acceptance.md`、`docs/onscreen-vsync-interactive-shell/evidence/cycle-4/`。
- **本轮用量**：无。
- **活动墙钟**：<1m。
- **下一步**：等待 `c=4` 终验验收者返回结论；若为 `已完成`，按协议写入终态总结、提交并推送终态文档至 `main` 并启动队列接力会话。


---

### c=4 · 验收者（`origin/main` 独立干净克隆终验 `M-04` @ `afaa4be`）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`已完成`（`M-04` 标记为 `已完成`，`milestones: 4/4`，`risks: 4/4`（`风险 R-04` 已退休），`progress` 追加 `0`（完整序列 `4, 3, 2, 1, 0`），`cycle: 4/6`，`status: 已完成`，`next-step: 已完成`；0 项阻塞实现缺陷，0 项验证缺口；登记 1 项范围外主干既有非阻塞波动 `OOS-01`）。
- **上一轮预期核对**：
  - 预期 1（PR 合入与远端三平台 CI — 退休 `风险 R-04`）：**命中**（独立查询 `gh pr view 9` 与 `gh run view 49772186792` 证实 PR `#9` `state=MERGED`、`isDraft=false`、`headRefOid=3ca3b32e2a0545942153e0d0d72cb0b62b0118c1`、`mergeCommit=afaa4becf6d67e01f5482f74405d95a0f8001de2`；`git cat-file -p origin/main` 证实标准双亲 `--merge` 提交且 `git diff 3ca3b32 origin/main` 为空；本地与远端 `onscreen-vsync-interactive-shell` 分支与 worktree 保留未删；合入前 Run `49772186792` 三平台 `ubuntu-latest`/`macos-latest`/`windows-latest` 全部 `success`；20 个合入文件零过程文档混入、零私有路径、零禁用原生子控件、零新增共享 `.c` 文件；证据：`evidence/cycle-4/acceptor-gh-audit.log`、`acceptor-adversarial-and-main-ci.log`）。
  - 预期 2（`origin/main` 独立干净克隆终验 — 契约 `C-01`/`C-02`/`C-03` 全量终验）：**命中**（在独立临时目录克隆并检出 `origin/main` @ `afaa4be`，确认过程文档不存在，零手工修补依次全绿通过 `ensure-deps.sh`、`update-mbti.sh` `MBTI_ZERO_DRIFT_OK`、`check-docs.sh` `DOCS_CHECK_PASS docs=4 links=44 scanned_files=142 root_pub=1 app_leaks=0`、`test-native-host-gate.sh`、`ci.sh` 与 `verify-clean-clone.sh` `CLEAN_CLONE_VERIFY_PASS moonbit_init=1 exported=33/33 c11=pass macos=pass`，`.deps/{delta@fdbb1a3,layout@c36d709,locus@bb7d918}` 均 `dirty=0`；证据：`evidence/cycle-4/acceptor-origin-main-clean-clone.log`）。
  - 预期 3（核心目标与全量回归零退化）：**命中**（`origin/main` 干净克隆实测 `191/191` native、`188/188` js、`188/188` wasm-gc 同构、`C11_ROUNDTRIP_PASS tests=33` + `ENDURANCE_200_C11_PASS rounds=250`、`MACOS_HOST_PASS tests=57` + `ENDURANCE_200_MACOS_PASS rounds=200` + AUTO/Metal 与 CG-fallback+dark 两组 `MACOS_DEMO_SMOKE_PASS`、`WINDOWS_STATIC_OK`、`CLEAN_CLONE_VERIFY_PASS moonbit_init=1 exported=33/33`；远端 `windows-latest` Run `49772186792` 同一树实测 `WINDOWS_HOST_PASS tests=62` + `ENDURANCE_200_WINDOWS_PASS` + 2 组 `WINDOWS_DEMO_SMOKE_PASS` 全绿）。
  - 合入后 `main` push CI Run `49776407268` 独立核查：`ubuntu-latest` 与 `macos-latest` 全绿；`windows-latest` 61/62 通过（全部 6 项新增 M-03 测试通过且 `hmenu_live=0 haccel_live=0 drop_target_live=0 uia_live=0 dw_live=0 image_live=0 solid_brush_live=0 swapchain_live=0`），仅既有 Phase 1 离屏测试 `test_windows_host.cpp:6256` 触发与任务前基线 `main` Run `49751456828`（`9ca7c9f`）完全相同的 WARP `r25` 阶跃抖动（`afaa4be`：`r25=171.05 -> r50=191.43 .. r200=193.61, slope_kb_r=132.00`；基线 `9ca7c9f`：`r25=170.66 -> r50=193.86 .. r200=193.43, slope_kb_r=133.23`）。依概念 8 判为范围外主干既有非阻塞波动（`OOS-01`），登记供后续 `Q-04` 长稳收口评估。
- **缺陷检索行**：
  - `Windows 200轮离屏WARP r25阶跃波动(OOS-01) | Phase1既有长稳断言 test_windows_host.cpp:6256 | 其它(WARP冷启动4K离散池r25相位抖动)·platforms/windows | r25采样落在170MB与192MB阶跃前 | OOS-01 非阻塞(范围外基线既有，归Q-04评估) | 基线Run 49751456828(9ca7c9f) vs main Run 49776407268(afaa4be) & PR Run 49772186792`
- **本轮预期与预计投入**：无（任务已达终态 `已完成`，交还主 agent 执行终态总结、文档同步与队列接力）。
- **偏离说明**：无。
- **证据位置**：
  - `docs/onscreen-vsync-interactive-shell/evidence/cycle-4/acceptor-origin-main-clean-clone.log`
  - `docs/onscreen-vsync-interactive-shell/evidence/cycle-4/acceptor-gh-audit.log`
  - `docs/onscreen-vsync-interactive-shell/evidence/cycle-4/acceptor-adversarial-and-main-ci.log`
  - `docs/onscreen-vsync-interactive-shell/evidence/cycle-4/acceptor-main-ci-49776407268-failed.log`
  - `docs/onscreen-vsync-interactive-shell/onscreen-vsync-interactive-shell-acceptance.md`
  - `docs/onscreen-vsync-interactive-shell/onscreen-vsync-interactive-shell.md`
- **本轮用量**：无（环境未上报 token/费用）。
- **活动墙钟**：约 `6m`（含独立 `origin/main` 干净克隆全量 `ci.sh` + `verify-clean-clone.sh` `2m22s`、PR `#9` 与三平台 CI 审计、合入后 `main` CI 核查与对抗性静态扫描）。
- **下一步**：无（交由主 agent 按协议完成终态总结、终态文档提交同步与队列接力）。

---

## 终态总结（主 agent）

- **终止状态与原因**：`已完成` — 全部 3 条核心目标（输入—渲染解耦与高频输入 VSync 100→1 帧合并、macOS/Windows 双模式屏幕可见交互窗口外壳与 GPU 交换链呈现、双端独立可运行原生桌面 Demo `prism_demo_app` 及三平台 CI 合入）、全部 7 条编号要求（`R-01..R-07`）、全部 3 份验收契约（`C-01..C-03`）、全部 4 条风险（`R-01..R-04`）与全部 4 个里程碑（`M-01..M-04`）均已达成；PR `#9`（head `3ca3b32e2a0545942153e0d0d72cb0b62b0118c1`）在三平台 CI（`ubuntu-latest`/`macos-latest`/`windows-latest` Run `49772186792`）全绿后经 `--merge` 正式合入 `origin/main`（合并提交 `afaa4becf6d67e01f5482f74405d95a0f8001de2`），并由 `c=4` 验收者在 `origin/main` 独立干净克隆零手工修补终验通过。
- **立项轮数、圈数与各里程碑最终状态**：
  - 立项轮数：`0/3`（`d=0` 首次评审即 `通过`，零修订）。
  - 总圈数：`4/6`（低于预计 `C=6`）。
  - 里程碑最终状态：`4/4` 全部 `已完成`——`M-01`（`c=1` 完成，提交 `b1dd58e`）、`M-02`（`c=2` 完成，提交 `9e47f42`）、`M-03`（`c=3` 完成，提交 `3ca3b32`）、`M-04`（`c=4` 完成，PR `#9` 合并提交 `afaa4be`）。
  - 风险最终状态：`4/4` 全部 `已退休`——`R-01`（`d=0`）、`R-02`（`c=3`）、`R-03`（`c=2` macOS + `c=3` Windows）、`R-04`（`c=4`）。
- **预期核对的命中情况**：全流程所有独立核对预期 100% 命中（`d=0` 评审 1/1、`c=1` 验收 3/3、`c=2` 验收 3/3、`c=3` 验收 3/3、`c=4` 验收 3/3，合计 `13/13` 命中，0 未命中，0 无法判断）。
- **评审账本统计**：阻塞问题 `0` 项；注意事项（`note`）`4` 项（`N-01..N-04`，均在实现中落实）；驳回（`rebutted`）`0` 项；转换为风险 `0` 项；账本 `out-of-scope` `0` 项（主干既有非阻塞现象 `OOS-01` 记于验收记录与 `retro.md`）。
- **再入次数与原因**：`0` 次（`reentries: 0`）。
- **实现缺陷、验证缺口与结构性修改**：
  - 验收阶段检出的实现缺陷：`0` 项；验证缺口：`0` 项；逃逸类别分布：无。
  - 工作者自查与跨平台实测阶段主动拦截并完成的结构性修改共 `2` 项（均未逃逸至验收阶段）：
    1. `生命周期未闭合 · platforms/macos`（`M-02.1`，提交 `9e47f42`）：独立进程 `prism_demo_app` 退出时 AppKit `NSApp.mainMenu` 异步同步回调导致 `menu_live=1`；结构性修复为先摘除 `NSApp.mainMenu` 再清空子项、补全标准占位子菜单并在无活跃窗口时排空主 RunLoop 挂起菜单回调（经 5 次连续独立进程重启与远端 `macos-latest` CI 双烟测验证稳定 `menu_live=0`）。
    2. `异步竞态 · 跨模块 (platforms/windows + platforms/macos)`（`M-03.1`，提交 `3ca3b32`）：OS 初始 `WM_MOUSEMOVE` 或 CI 调度抖动导致开启闪烁的烟测循环在 `is_noop()` 帧累计满 `N` 帧时提前退环而无非空微脏区重绘；双端 `check_smoke_exit` 同类一次结构性修复，开启闪烁时额外要求 `draws_done >= 1`（经 Windows 远端 CI 与 macOS 4 组边界矩阵验证无挂死无回归）。
- **进度量完整序列**：`未完成里程碑数(down): 4, 3, 2, 1, 0`（无换量）。
- **主干既有缺陷及登记**：
  - `OOS-01`（非阻塞，范围外基线既有）：`test_windows_host.cpp:6256` 200 轮离屏长稳测试在 `windows-latest` WARP 上偶发 `r25` 4K 内存池离散阶跃采样相位抖动（合并后 `main` push CI Run `49776407268` 中 61/62 通过含全部 6 项新增 M-03 测试与 0 泄漏，仅此既有测试 `r25=171.05 -> r50=191.43..r200=193.61, slope_kb_r=132.00`，与本任务前基线 `main` Run `49751456828` @ `9ca7c9f` 的 `slope_kb_r=133.23` 完全同源，且同一树在 PR Run `49772186792` 以 `drift_mb=-35.00` 通过）。未放宽既有断言，已登记供后续 `Q-04` 长稳收口评估。
- **对编号要求的取舍**：无任何删减、取舍或放宽；`R-01..R-07` 100% 原口径达成。
- **各角色用量合计与实测单位成本**（供后续任务估算引用）：
  - 执行环境未上报 token/费用（记「无」）；付费验证已用 `0 美元`（硬预算 `0 美元`）。
  - 主 agent：立项 `d=0`（约 `5m`）+ 全流程派发与终态收尾（约 `4m`），合计约 `9m`。
  - 独立评审：`1` 次（`d=0`），耗时约 `3m`；运行期复评次数与圈数之比：`0/4 = 0.00`。
  - 工作者：`4` 步（`M-01.1` `26m`、`M-02.1` `20m`、`M-03.1` `44m` 含 3 轮远端 Windows CI 实测、`M-04.1` `5m`），合计约 `95m`，平均每步约 `23.8m`（含本机与远端 CI 等待）。
  - 验收者：`4` 圈（`c=1` `6m`、`c=2` `6m`、`c=3` `6m`、`c=4` `6m`），合计约 `24m`，平均每圈约 `6.0m`（含独立干净克隆全量 `ci.sh` + `verify-clean-clone.sh` ~`2m22s` 及对抗性探针/远端 CI 审计）。
- **人工介入次数**：`0` 次（全自动无人值守收敛至终态）。
- **对协议的改进建议（最多三项，附证据）**：
  1. **立项期针对 OS/GPU 特性做真机最小实验极高 ROI**：`d=0` 的 5 秒 `exp_macos_metal_displaylink.m` 实验提前暴露了 `<QuartzCore/QuartzCore.h>` 头文件依赖、`CAMetalLayer` `BGRA8Unorm` + `presentsWithTransaction=YES` 同步提交流程，以及无物理显示器窗口下 `CADisplayLink` `dl_ticks=0` 需配对 RunLoop 兜底定时器，使 `M-01`、`M-02` 均 1 圈零缺陷通过（证据：`evidence/d0/exp-macos-metal-displaylink.log`）。
  2. **独立评审的 `N-01..N-04` 风险提示显著前置消除了跨平台实现隐患**：例如 `N-03` 提前提醒 `WM_GETMINMAXINFO` 早于 `WM_NCCREATE` 触发以及 `vsync_coalescing` 下保持 `SetCapture`/`ReleaseCapture` 同步，`N-04` 提前提醒烟测聚焦编辑器避免全 `is_noop()`，直接转化为 `M-02`/`M-03` 的一次性健壮实现（证据：`onscreen-vsync-interactive-shell-review.md`）。
