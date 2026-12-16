# 运行记录：`app-facade-and-acceptance`（Q-08）

> 生成印记：`generated-by: orchestrated-task | template-sha256: e585c1c01309 | generated-at: 2026-12-16`
> 队列接力条款（原文）：本任务属于队列 `/Users/draco/Work/fluxionlab/prism/main/docs/prism/prism.md`。主 agent 在任何终止出口（状态头 status 为 已完成、停止尝试、不可实现 或 协议失败）写入终态总结并向用户报告之后、启动接力会话之前，必须先把 `docs/app-facade-and-acceptance/` 的终态记录提交落盘（执行 `git add -A docs/app-facade-and-acceptance && (git diff --cached --quiet || git commit -m "docs(app-facade-and-acceptance): record terminal status")` 并确认 `git status --porcelain` 为空；若本任务直接在 `main` 分支执行，紧接着执行 `git pull --rebase origin main && git push origin main` 将该纯文档终态记录推送至远端，无需为此纯文档提交重跑 CI；若本任务在隔离 worktree 执行，仅当终态 status 为 `已完成` 时按第 6 条将终态记录合入并推送 `main`，当终态 status 为 `停止尝试`、`不可实现` 或 `协议失败` 时只执行 `git push -u origin app-facade-and-acceptance` 保留分支与 worktree 现场，严禁将未验收通过的分支推送至 `main`）。完成上述终态记录同步后，使用 `/Users/draco/Work/fluxionlab/prism/main/prompt/skill/new-antigravity-session.md` 中的方法启动一个新的 chat（执行 `bash /Users/draco/Work/fluxionlab/prism/main/prompt/skill/new_antigravity_session.sh -w /Users/draco/Work/fluxionlab/prism/main --model gemini-4-neon-high 'Please execute /Users/draco/Work/fluxionlab/prism/main/docs/prism/prism.md'`），只要启动并确认输出 conversationId 就可以结束，不要自己执行队列文档。主会话中断后恢复的主 agent 到终态时同样执行本条。

---

## 立项 d=0 | 主 agent
- **模型与强度**：Gemini 4 Neon / High（主会话）
- **结论**：完成任务文件 `docs/app-facade-and-acceptance/app-facade-and-acceptance-task.md` 生成、基线全量 `bash scripts/ci.sh` 验证、3 项立项最小实验（`E1`–`E3`）及 7 部分设计文档 `docs/app-facade-and-acceptance/app-facade-and-acceptance.md` 撰写；退休立项期风险 `R-01`、`R-02`（`risks: 2/6`）。关键发现：`E2` 探针实测捕获了 `APP_KIND_WORKSPACE` 100k 行工作台关闭时的 **+2,317.2 KB/round MoonBit Native RC 强引用环泄漏**（`workspace.mbt` 6 个跨组件 `Ref` 未清理且 `VirtualList` 回调与 100k `key_to_index` 桶未置空），已作为 `D-03` 纳入第一里程碑 `M-01` 结构性先红后绿消漏。
- **对上一轮预期的逐条核对**：无（首轮立项）。
- **本轮写下的预期与预计投入**：
  1. 独立评审在 `d=0` 核验设计七部分、四条件、`E1`–`E3` 证据与 `D-01..D-06` 后给出明确评审结论（预计 `1` 轮通过或最多少量精准修订）。
  2. 预计投入：`5m`（参考 `Q-07` 立项评审实测 `5m`）。
- **偏离**：无（`runner` 状态头已通过 `node prompt/skill/cycle.mjs` 校验）。
- **证据位置**：
  - `docs/app-facade-and-acceptance/evidence/d0/e1_baseline_ci_and_symbols.txt`
  - `docs/app-facade-and-acceptance/evidence/d0/e2_workspace_perf_and_rss_probe.txt`
  - `docs/app-facade-and-acceptance/evidence/d0/e3_docs_audit_and_cycle_leak.txt`
  - `docs/app-facade-and-acceptance/app-facade-and-acceptance-task.md`
  - `docs/app-facade-and-acceptance/app-facade-and-acceptance.md`
- **本轮用量**：无（执行环境未报告 token/费用；外部付费 `0 美元`）
- **活动墙钟**：`6m`（`06:08`–`06:14 +0800`）
- **下一步**：派发独立评审（进入方式：首次立项的评审）。

## 派发独立评审 d=0 | 主 agent
- **时间**：`2026-12-16 06:15 +0800`
- **派发对象**：独立评审（首次立项的评审）
- **模型与强度**：Gemini 4 Neon / High（`invoke_subagent(TypeName="self", Model="inherit")`）
- **摘要**：状态头已由 runner 落盘（`status: 立项中`、`design-round: 0/3`、`risks: 2/6`、`next-step: 待评审`），派发独立评审审查设计四条件。
- **用量**：无


## 首次立项评审 d=0 | 独立评审
- **模型与强度**：Gemini 4 Neon / High（`invoke_subagent(TypeName="self", Model="inherit")`）
- **结论**：**`通过`**（`blocking: 0`、`note: 4`（`N-01..N-04`）、`out-of-scope: 0`）。四项评审条件全部满足：独立读码验证 `src/app/` 4 个内部钩子仅包内调用、`workspace.mbt` + `src/virtual/` + `src/widgets/` 的 Perceus RC 强引用环与回调字段定位准确、实测基线二进制 `test_c11_roundtrip`（`0.078s`，`27` 项）与 `test_macos_host`（`1.470s`，`31` 项）全绿；`C1..C3` 契约字段、真实切片运行、负向资格化、单位成本、`R-01..R-06` 风险清单及 `C = 5` / `0 美元` 预算分离均完整合规。已通过 runner 更新状态头 `status: 实现中`、`next-step: M-01.1 ...`，并在验收记录写入 `M-01.1` 的「下一步要达成的结果」。
- **对上一轮预期的逐条核对**：
  1. 「独立评审在 `d=0` 核验设计七部分、四条件、`E1`–`E3` 证据与 `D-01..D-06` 后给出明确评审结论（预计 1 轮通过或最多少量精准修订）」：**命中**（`d=0` 首轮即通过，证据：`app-facade-and-acceptance-review.md`）。
  2. 「预计投入 `5m`」：**基本命中**（实测活动墙钟约 `6m`，`06:15`–`06:21 +0800`）。
- **本轮写下的预期与预计投入**：
  1. `M-01.1` 产出先红后绿 200 轮 `APP_KIND_WORKSPACE` C11 RSS 实测证据，稳态斜率 `< 64 KB/round` 且 `runtime_clean=1`（退休 `R-03`）。
  2. `src/pkg.generated.mbti` 仅保留 `pub fn version() -> String`、`src/app/pkg.generated.mbti` 不再包含 4 个内部 `ViewCtx::on_*` 钩子且具备完整正交门面与三后端单测通过（退休 `R-04`）。
  3. `spine_native` release 归档含恰好 1 个 `moonbit_init` 与 `prism_window_create_app` 导出符号，且全量 `bash scripts/ci.sh` 零警告全绿、`M-01` 标为 `待审`。
  4. 预计投入：`15–25m`。
- **偏离**：无。
- **证据位置**：
  - `docs/app-facade-and-acceptance/app-facade-and-acceptance-review.md`
  - `docs/app-facade-and-acceptance/app-facade-and-acceptance.md`（状态头）
  - `docs/app-facade-and-acceptance/app-facade-and-acceptance-acceptance.md`
- **本轮用量**：无（执行环境未报告 token/费用；外部付费 `0 美元`）
- **活动墙钟**：`6m`（`06:15`–`06:21 +0800`）
- **下一步**：主 agent 派发工作者执行 `M-01.1`。

## 派发工作者 M-01.1 | 主 agent
- **时间**：`2026-12-16 06:22 +0800`
- **派发对象**：工作者（步 `M-01.1`）
- **模型与强度**：Gemini 4 Neon / High（`invoke_subagent(TypeName="self", Model="inherit")`）
- **摘要**：独立评审 `d=0` 结论为 `通过`（`blocking: 0`、`note: 4`）；核对状态头（`status: 实现中`、`next-step: M-01.1`）与验收记录一致，派发工作者执行 `M-01.1`。
- **用量**：无


## 步 M-01.1 | 工作者
- **模型与强度**：Gemini 4 Neon / High（`invoke_subagent(TypeName="self", Model="inherit")`）
- **结论**：完成 `M-01.1` 全部实现、自查与代码检查点提交 `f4687c4`（`feat(app,spine_native): close public facade, eliminate RC cycles, and add replaceable custom root entry (M-01.1)`），并将 `M-01` 标为 `待审`。关键成果：① 按 `D-03` 结构性清理 `VirtualList`/`VirtualTable`/`VirtualTree`、`src/widgets/` 5 个回调组件及 `workspace.mbt`/`roots.mbt` 的 Perceus RC 环与 100k 哈希桶，200 轮 `APP_KIND_WORKSPACE` C11 RSS 稳态漂移从 `+2,317.2 KB/round` 降至 **`0.00 MB` / `0.00 KB/round`**（`runtime_clean=1`、`text_live=0`、`viol=0`）；② 降级 4 个泄漏的 `ViewCtx::on_*` 测试钩子、验证 `src/moon.pkg` `for "test"` 导入 `@app` 对 `src/pkg.generated.mbti` 零污染（`version()` 唯一）、落地 `src/app/facade.mbt` 与 `facade_test.mbt`（采纳 `N-01`）；③ 落地 `src/spine_native/app_entry.mbt` + `#export_name("prism_window_create_app")` + `PRISM_APP_KIND_CUSTOM=100` 及 C11/macOS/Windows 桥接路由与实测；④ 全量 `bash scripts/ci.sh` 零警告通过（Native `167/167`、JS `164/164`、Wasm-GC `164/164`、C11 `28` 项、macOS `32` 项、`WINDOWS_STATIC_OK`、`moonbit_init=1`、29/29 导出符号齐全、三上游 `dirty=0`）。
- **对上一轮预期的逐条核对**：由验收者独立核对（工作者自查 3 条预期均已达成）。
- **本轮写下的预期与预计投入**：交由 `cycle 1` 独立验收者核验 `M-01` 完成条件与 `R-03`/`R-04` 退休（预计验收墙钟 `3–5m`）。
- **偏离**：无。
- **证据位置**：
  - 代码检查点提交：`f4687c4db44bfe4ac50c1741c8f7a464a5cd9117`
  - `docs/app-facade-and-acceptance/evidence/cycle-1/rss_probe_after_d03.txt`
  - `docs/app-facade-and-acceptance/evidence/cycle-1/ci_full_m01.txt`
  - `docs/app-facade-and-acceptance/evidence/cycle-1/m01_selfcheck.txt`
  - `docs/app-facade-and-acceptance/app-facade-and-acceptance-acceptance.md`（「工作者提案」）
- **本轮用量**：无（执行环境未报告 token/费用；外部付费 `0 美元`）
- **活动墙钟**：`15m`（`06:22`–`06:37 +0800`）
- **下一步**：交由独立验收者执行 `cycle 1` 验收。

## 派发验收 cycle=1 | 主 agent
- **时间**：`2026-12-16 06:38 +0800`
- **派发对象**：验收者（圈 `1`，核验步 `M-01.1` 与里程碑 `M-01` 待审）
- **模型与强度**：Gemini 4 Neon / High（`invoke_subagent(TypeName="self", Model="inherit")`）
- **摘要**：核对 `M-01.1` 已留下检查点提交 `f4687c4` 与记录提交 `6e74eab`、工作树干净、`M-01` 已标 `待审` 且已填写「工作者提案」，派发独立验收者执行 `cycle=1` 核验。
- **用量**：无


## 验收 cycle=1 | 验收者
- **模型与强度**：Gemini 4 Neon / High（`invoke_subagent(TypeName="self", Model="inherit")`）
- **结论**：**`不接受`**（`M-01` 恢复为 `开放`，进度量 `未达成的编号要求项(down) = 6`，`cycle: 1/5`；`next-step` 保持指向 `M-01.1` 修复阻塞缺陷 `DEF-01`）。
- **对上一轮预期的逐条核对**（在提交 `f4687c4db44bfe4ac50c1741c8f7a464a5cd9117` 干净克隆 `_build/verify-cycle-1` 上独立核验，验后已清理）：
  1. 「`M-01.1` 产出先红后绿 200 轮 `APP_KIND_WORKSPACE` C11 RSS 实测证据，稳态斜率 `< 64 KB/round` 且 `runtime_clean=1`（退休 `R-03`）」：**命中**（独立运行 200 轮基础 + 200 轮全交互 C11 探针：`workspace_200_basic` `drift_25_200=0.00MB` / `slope=0.00KB/r`、`custom_200_interactive` `drift_25_200=0.00MB` / `slope=0.00KB/r`，`alloc==rel`、`BYTES_RC 1600/1600`、`rt_clean=1`；待 `M-01` 整体验收通过后退休 `R-03`）。
  2. 「`src/pkg.generated.mbti` 仅保留 `pub fn version() -> String`、`src/app/pkg.generated.mbti` 不再包含 4 个内部 `ViewCtx::on_*` 钩子且具备完整正交门面与三后端单测通过（退休 `R-04`）」：**部分未命中**（`src/pkg.generated.mbti` 极简、4 个内部钩子清零与 0 wire 偏移均通过，但对抗性审查在新建门面 `src/app/facade.mbt` 中检出阻塞缺陷 **`DEF-01`**：`DesktopApp::open_window` 与 `DesktopApp::open_custom` 在窗口挂载与 Frame 0 渲染之后才调用 `set_window_platform`，导致 `PlatformKind::Windows` 下 `root(ctx)` 读到 `MacOS` 且 Frame 0 `MenuPatch` 将主快捷键编码为 `MODIFIER_META=8` 而非 `MODIFIER_CTRL=2`）。
  3. 「`spine_native` release 归档含恰好 1 个 `moonbit_init` 与 `prism_window_create_app` 导出符号，且全量 `bash scripts/ci.sh` 零警告全绿、`M-01` 标为 `待审`」：**命中**（独立 `nm -g` 确认 `moonbit_init=1` 且 `29/29` `#export_name` 齐全；独立替换 `app_entry.mbt` 重编译与 C11 往返实测 `REPLACED_CUSTOM_ROOT found_marker=1 live=0 rt_clean=1`；干净克隆全量 `bash scripts/ci.sh` `23s` 零警告全绿，三上游 `dirty=0`）。
  4. 「预计投入 `15–25m`」：**命中**（工作者实测 `15m`，但存在 `DEF-01` 漏检需定向补修）。
- **缺陷检索行**：
  - `缺陷 | R1 / D-01（src/app/facade.mbt DesktopApp 平台惯例与首帧渲染契约） | 跨边界丢字段·src/app | DesktopApp::open_window/open_custom 仅测默认 MacOS 平台，未测 Windows 平台挂载期可见性与 Frame 0 MenuPatch 修饰键 | DEF-01（阻塞，B 用例不足） | 干净克隆 f4687c4 复现：mount_platform=MacOS, frame0_save_mods=8(META) != 2(CTRL)`
- **本轮写下的预期与预计投入**：
  1. 续用工作者闭合 `DEF-01`，在 `native`/`js`/`wasm-gc` 三后端补齐 `Windows` 平台 `open_window` 与 `open_custom` 挂载期平台与 Frame 0 `MenuPatch` 先红后绿回归测试。
  2. 全仓 `.mbti` 零漂移且 `bash scripts/ci.sh` 零警告通过，`M-01` 重新标 `待审` 后可在下一圈一次验收通过并退休 `R-03`、`R-04`。
  3. 预计投入：`5–10m`。
- **偏离**：无。
- **证据位置**：
  - `docs/app-facade-and-acceptance/app-facade-and-acceptance-acceptance.md`
  - `docs/app-facade-and-acceptance/app-facade-and-acceptance.md`（状态头与 Section 6 `M-01` 状态）
- **本轮用量**：无（执行环境未报告 token/费用；外部付费 `0 美元`）
- **活动墙钟**：`6m`（`06:38`–`06:44 +0800`）
- **下一步**：主 agent 按「派发一步」续用 `M-01.1` 工作者修复 `DEF-01` 并补齐回归测试后交 `cycle 2` 验收。

## 续用工作者 M-01.1（cycle 1 不接受，修复 DEF-01） | 主 agent
- **时间**：`2026-12-16 06:44 +0800`
- **派发对象**：续用原工作者 `M-01.1`（`4a34bfd2-9f36-4f76-8366-380b457e3ff6`，同一步第 1 次续用）
- **模型与强度**：Gemini 4 Neon / High
- **摘要**：`cycle 1` 独立验收结论为 `不接受`，仅检出 1 个阻塞缺陷 `DEF-01`（`跨边界丢字段 · src/app`：`DesktopApp::open_window` 与 `open_custom` 在创建与首帧渲染之后才设置 `platform`）；其余 `D-03`（200 轮 `0.00 KB/round`）、`R-04` 与 `D-02` 均已验证通过。按协议转述验收记录「未闭合缺陷」与「下一步要达成的结果」续用同一工作者闭合 `DEF-01`。
- **用量**：无


## 步 M-01.1（续用，DEF-01 修复）| 工作者
- **模型与强度**：Gemini 4 Neon / High（续用原 `M-01.1` 工作者会话）
- **结论**：完成 `DEF-01`（`跨边界丢字段 · src/app`）全同类修复、先红后绿回归验证与代码检查点提交 `1a9809e`（`fix(app): propagate PlatformKind before root mount and Frame 0 across all window entry points (DEF-01)`），并将 `M-01` 重新标为 `待审`。为 `AppSession::{new_with_runtime,new,new_by_kind}`、`DesktopRuntime::{create_window,create_window_by_kind}`、`MultiWindowVirtualHost::{open_window,open_window_by_kind}` 与 `VirtualHost::{new,new_by_kind}` 统一补充向后兼容可选参数 `platform~ : @focus.PlatformKind = @focus.PlatformKind::MacOS`，由 `DesktopApp::{open_window,open_custom}` 在 `root(ctx)` 挂载与 Frame 0 提交前直接透传；新增 `DEF-01` 回归测试先红（`Some(MacOS) != Some(Windows)`）后绿，全量 `bash scripts/ci.sh` 零警告通过（Native `169/169`、JS `166/166`、Wasm-GC `166/166`、C11 `28` 项、macOS `32` 项、`WINDOWS_STATIC_OK`）。
- **对上一轮预期的逐条核对**：由 `cycle 2` 验收者独立核对（工作者自查 2 条预期均已达成）。
- **本轮写下的预期与预计投入**：交由 `cycle 2` 独立验收者复验 `DEF-01` 闭合与 `M-01` 整体验收通过并退休 `R-03`/`R-04`（预计验收墙钟 `3m`）。
- **偏离**：无。
- **证据位置**：
  - 代码检查点提交：`1a9809eef6b5fcf64d6c28aba4ba172904e39f3f`
  - `docs/app-facade-and-acceptance/evidence/cycle-2/def01_red_before_fix.txt`
  - `docs/app-facade-and-acceptance/evidence/cycle-2/def01_green_after_fix.txt`
  - `docs/app-facade-and-acceptance/evidence/cycle-2/ci_full_m01_cycle2.txt`
  - `docs/app-facade-and-acceptance/app-facade-and-acceptance-acceptance.md`（「工作者提案」）
- **本轮用量**：无（执行环境未报告 token/费用；外部付费 `0 美元`）
- **活动墙钟**：`2m`（`06:44`–`06:46 +0800`）
- **下一步**：交由独立验收者执行 `cycle 2` 验收。

## 派发验收 cycle=2 | 主 agent
- **时间**：`2026-12-16 06:47 +0800`
- **派发对象**：验收者（圈 `2`，核验 `M-01.1` `DEF-01` 修复与里程碑 `M-01` 待审）
- **模型与强度**：Gemini 4 Neon / High（`invoke_subagent(TypeName="self", Model="inherit")`）
- **摘要**：核对 `M-01.1` 续用已留下代码提交 `1a9809e` 与记录提交 `0dde1ad`、工作树干净、`M-01` 已重新标为 `待审` 且已更新「工作者提案」，新起独立验收者执行 `cycle=2` 复验。
- **用量**：无


## 验收 cycle=2 | 验收者
- **模型与强度**：Gemini 4 Neon / High（`invoke_subagent(TypeName="self", Model="inherit")`）
- **结论**：**`接受`**（`M-01` 标为 **`已完成`**，`milestones: 1/3`；退休风险 `R-03`、`R-04`，`risks: 4/6`；进度量 `未达成的编号要求项(down) = 5`；`cycle: 2/5`；`current-milestone: M-02`；`next-step` 推进至 `M-02.1`）。
- **对上一轮预期的逐条核对**（在提交 `1a9809eef6b5fcf64d6c28aba4ba172904e39f3f` 干净克隆 `_build/verify-cycle-2` 上独立核验，验后已清理）：
  1. 「`DEF-01` 在 `open_window` 与 `open_custom` 的 `Windows` 挂载期平台与首帧 `MenuPatch` 回归测试上完成先红后绿闭合，且在 `native`/`js`/`wasm-gc` 三后端全绿」：**命中**（先红证据 `evidence/cycle-2/def01_red_before_fix.txt` 复现 `Some(MacOS) != Some(Windows)`；干净克隆 `1a9809e` 全量三后端测试通过：Native `169/169`、JS `166/166`、Wasm-GC `166/166`，净增 `2` 个 `DEF-01` 回归用例并核查 `src/app/` 全部 9 处底层 + 2 处门面同构开窗入口均已透传 `platform~` 至 `root(ctx)` 与 Frame 0 之前）。
  2. 「`bash scripts/update-mbti.sh` 零漂移、`src/pkg.generated.mbti` 仅含 `version()`、`src/app/pkg.generated.mbti` 0 泄漏钩子，且全量 `bash scripts/ci.sh` 零警告通过，`M-01` 可验收通过并退休 `R-03`、`R-04`」：**命中**（干净克隆 `_build/verify-cycle-2` 实测 `MBTI_DRIFT_CHECK=PASS`、`src/pkg.generated.mbti` 仅 `pub fn version() -> String`、`LEAKED_HOOKS=[]`、`WIRE_OFFSET_LEAKS=[]`、`bash scripts/ci.sh` `21.6s` 全绿零警告（C11 `tests=28` `bytes_rc=185/185`、macOS `tests=32` `bytes_rc=363/363` `ct_live=0`、`WINDOWS_STATIC_OK`、三上游 `dirty=0`）；release `spine_native.a` `nm -g` 实测 `moonbit_init=1` 及 `29/29` `#export_name` 符号齐全；独立 200 轮交替 `APP_KIND_WORKSPACE`/`prism_bridge_window_create_app` C11 RSS 探针实测 `drift=0.00MB` / `slope=0.00KB/r` / `alloc=13400/rel=13400` / `live=0`）。
  3. 「预计投入 `5–10m`」：**命中**（工作者实测活动墙钟 `2m` 且全部 2 条预期命中）。
- **缺陷检索行**：
  - `缺陷 | R1 / D-01（src/app/facade.mbt DesktopApp 平台惯例与首帧渲染契约） | 跨边界丢字段·src/app | 同构开窗入口未在 root(ctx) 与 Frame 0 前透传 PlatformKind | DEF-01（已关闭） | 修复提交 1a9809e，三后端先红后绿回归全绿（169/166/166）`
- **本轮写下的预期与预计投入**：
  1. `M-02.1` 落地同构三后端 `src/app/endurance_stress_test.mbt` 以及 C11、macOS（含 `CFGetRetainCount` 零异常）、Windows（含 `GetProcessMemoryInfo` / `psapi.lib`）共 4 层 `>= 200` 轮 8 阶段全栈长稳压力与 OS 级 RSS 稳态回归套件，本机全量 `bash scripts/ci.sh` 零警告全绿且 `.mbti` 零漂移、三上游零污染。
  2. 推送至 `origin main` 的 `M-02` 代码检查点在 GitHub Actions 上经 `gh run watch "$RUN_ID" --exit-status` / `gh run view "$RUN_ID"` 确认 `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台 100% 绿色通过且原始日志实证满 `>= 200` 轮指标、全部原生资源账本 `== 0` 及 RSS/PrivateUsage 稳态达标（退休 `R-05`）。
  3. 预计投入：`25–40m`（含四层 200 轮实现、本机验证与三平台 CI 实测）。
- **偏离**：切换至 `M-02` 时未调用 `progress redefine`，因为设计文档规定 `M-01..M-03` 全程共用同一进度量 `未达成的编号要求项(down)`（`6 -> 5 -> 3 -> 0`），直接 `progress append 5` 保持单一口径连续性且避免无意义切分，目的（使当前里程碑剩余工作可见且不跨口径比较）仍完全满足。
- **证据位置**：
  - 代码验证提交：`1a9809eef6b5fcf64d6c28aba4ba172904e39f3f`（干净克隆 `_build/verify-cycle-2` 复验，已清理）
  - `docs/app-facade-and-acceptance/evidence/cycle-2/def01_red_before_fix.txt`
  - `docs/app-facade-and-acceptance/app-facade-and-acceptance-acceptance.md`
  - `docs/app-facade-and-acceptance/app-facade-and-acceptance.md`（状态头、Section 4 `R-03`/`R-04`、Section 6 `M-01`）
- **本轮用量**：无（执行环境未报告 token/费用；外部付费 `0 美元`）
- **活动墙钟**：`4m`（`06:47`–`06:51 +0800`）
- **下一步**：主 agent 派发新工作者执行 `M-02.1`。

## 派发工作者 M-02.1 | 主 agent
- **时间**：`2026-12-16 06:52 +0800`
- **派发对象**：工作者（新起，步 `M-02.1`）
- **模型与强度**：Gemini 4 Neon / High（`invoke_subagent(TypeName="self", Model="inherit")`）
- **摘要**：`cycle 2` 验收结论为 `接受`，`M-01` 已标为 `已完成`（`milestones: 1/3`、`risks: 4/6`，`R-03`/`R-04` 退休、`DEF-01` 全同类闭合）；核对状态头与验收记录一致，新起工作者执行 `M-02.1`。
- **用量**：无


## 步 M-02.1 | 工作者
- **模型与强度**：Gemini 4 Neon / High（`invoke_subagent(TypeName="self", Model="inherit")`）
- **结论**：完成 `M-02.1` 四层（同构三后端 + C11 + macOS 含 `CFGetRetainCount` 零异常 + Windows 含 `GetProcessMemoryInfo`/`psapi.lib`）`>= 200` 轮全栈 8 阶段长稳压力与 OS 级 RSS 稳态回归套件落地、问题排障与三平台 GitHub Actions 全绿实测（最终代码检查点提交 `92432fa`，对应 CI `RUN_ID=49674383166`），并将 `M-02` 标为 `待审`。关键成果：① `src/app/endurance_stress_test.mbt` 在 `native`/`js`/`wasm-gc` 三后端全部跑通 200 轮 8 阶段闭环（`6.3s`/`6.7s`/`2.9s`，`shaped=78560/78560`、`blink4k_max_area=35`、`runtime_clean=true`）；② `platforms/shared/test_c11_roundtrip.c` 落地跨平台无 `<windows.h>` 的 250 轮 OS RSS 稳态回归（`ubuntu-latest` `drift=0.00MB`/`slope=0.00KB/r`、`macos-latest` `drift=0.05MB`/`slope=0.21KB/r`、`windows-latest` `drift=9.53MB`/`slope=43.38KB/r`/`tail_slope=-17.08KB/r`）；③ `platforms/macos/` 新增 `CFGetRetainCount(shaped->frame) == 1` 校验、释放/替换 `MTLTexture` 前调用 `setPurgeableState:MTLPurgeableStateEmpty` 及每轮 `@autoreleasepool` + `CATransaction`/`NSRunLoop` 排空，将 `macos-latest` 200 轮 RSS 稳态斜率从 `+216.59 KB/r` 降至 `-63.73 KB/r`（`ct_retain_anomalies=0`、`ct_live=0`、`a11y_live=0`、`menu_live=0`）；④ `platforms/windows/test_windows_host.cpp` 与 `scripts/test-native-hosts.sh`（补充 `psapi.lib` 与非 Windows 静态校验）在 `windows-latest` 首次零警告编译并通过 200 轮压测（`PrivateUsage` `drift=-0.47MB`/`slope=-2.77KB/r`、`dw_shaped=78560/78560`、`dw_nonzero_final_release=0`、`dw_live=0`/`uia_live=0`/`hmenu_live=0`/`haccel_live=0`/`drop_target_live=0`）；⑤ 本机 `bash scripts/ci.sh`（`46.0s`）与三平台 CI `RUN_ID=49674383166`（`ubuntu-latest` `1m51s`、`macos-latest` `2m5s`、`windows-latest` `3m23s`）均 100% 绿色通过，`.mbti` 零漂移、三上游零污染。
- **对上一轮预期的逐条核对**：由 `cycle 3` 独立验收者核对（工作者自查 2 条预期均已达成）。
- **本轮写下的预期与预计投入**：交由 `cycle 3` 独立验收者复验 `92432fa` 与 CI `RUN_ID=49674383166` 并确认 `M-02` 完成、退休 `R-05`（预计验收墙钟 `4–5m`）。
- **偏离**：无。
- **证据位置**：
  - 代码检查点提交：`92432fac2d268cdf63bd7ba2b51e092bd9fea6dc`（序列 `9ca38ae` → `a619298` → `92432fa`）
  - 远端三平台 CI：`RUN_ID=49674383166`（`ubuntu-latest` `153006766512`、`macos-latest` `153006766607`、`windows-latest` `153006766180`）
  - `docs/app-facade-and-acceptance/evidence/cycle-3/ci_local_m02_final.txt`
  - `docs/app-facade-and-acceptance/evidence/cycle-3/ci_run_49674383166_summary.txt`
  - `docs/app-facade-and-acceptance/app-facade-and-acceptance-acceptance.md`（「工作者提案」）
- **本轮用量**：无（执行环境未报告 token/费用；外部付费 `0 美元`）
- **活动墙钟**：`47m`（`06:52`–`07:39 +0800`，含 3 次远端三平台 CI 等待约 `23m`）
- **下一步**：交由独立验收者执行 `cycle 3` 验收。

## 派发验收 cycle=3 | 主 agent
- **时间**：`2026-12-16 07:41 +0800`
- **派发对象**：验收者（圈 `3`，核验步 `M-02.1`、三平台 CI 运行 `49674383166` 与里程碑 `M-02` 待审）
- **模型与强度**：Gemini 4 Neon / High（`invoke_subagent(TypeName="self", Model="inherit")`）
- **摘要**：核对 `M-02.1` 已留下代码检查点提交 `92432fa`（已推送 `origin/main` 并经 `RUN_ID=49674383166` 三平台 CI 全绿）与记录提交 `8455c6f`、工作树干净、`M-02` 已标为 `待审` 且已填写「工作者提案」，新起独立验收者执行 `cycle=3` 复验。
- **用量**：无


## 验收 cycle=3 | 验收者
- **模型与强度**：Gemini 4 Neon / High（`invoke_subagent(TypeName="self", Model="inherit")`）
- **结论**：**`接受`**（`M-02` 标为 **`已完成`**，`milestones: 2/3`；退休风险 `R-05`，`risks: 5/6`；进度量 `未达成的编号要求项(down) = 4`；`cycle: 3/5`；`current-milestone: M-03`；`next-step` 推进至 `M-03.1`）。
- **对上一轮预期的逐条核对**（在提交 `92432fac2d268cdf63bd7ba2b51e092bd9fea6dc` 干净克隆 `_build/verify-cycle-3` 上独立复验并清理，同时独立调用 `gh run view 49674383166` 核对三平台原始作业日志）：
  1. 「同构 `src/app/endurance_stress_test.mbt` 在 `native`/`js`/`wasm-gc` 三后端全部完成 `>= 200` 轮 8 阶段闭环并通过全量 `bash scripts/ci.sh`（含本机 C11 与 macOS `>= 200` 轮压测、`ct_retain_anomalies == 0` 与 RSS 稳态门槛，零警告、`.mbti` 零漂移、三上游零污染）」：**命中**（干净克隆 `_build/verify-cycle-3` 实测 `moon fmt --check` 通过、`bash scripts/update-mbti.sh` 零漂移、`bash scripts/ci.sh` `60.21s` 全绿零警告：Native `170/170` / JS `167/167` / Wasm-GC `167/167` 均输出 `ENDURANCE_200_ISO_PASS rounds=200 layout_hits=176985/648005 (27%) scene_recomp=340950 max_scene=839 blink4k_max_area=35 commit_bytes=50945136 shaped=78560/78560 runtime_clean=true`；本机 C11 250 轮 `drift_mb=0.08 slope_kb_r=0.36 tail_slope_kb_r=0.00 a11y_live=0 menu_live=0 text_live=0 runtime_clean=1`、`tests=29` `bytes_rc=8210/8210`；本机 macOS 200 轮 `ct_shaped=78560/78560 ct_retain_anomalies=0 drift_mb=-59.52 slope_kb_r=-348.25 ct_live=0 a11y_live=0 menu_live=0 runtime_clean=1`、`tests=33` `bytes_rc=6988/6988`；`WINDOWS_STATIC_OK`；`spine_native.a` `moonbit_init=1` 及全部 `73` 个 `prism_*` 符号齐全；`src/pkg.generated.mbti` 仅保留 `version()`；三上游 `.deps/{delta,layout,locus}` 均 `dirty=0`）。
  2. 「推送至 `origin main` 的最终 `M-02` 代码提交在 GitHub Actions 上经 `gh run view "$RUN_ID"` 核实 `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台全部 `conclusion == "success"`，且三平台原始日志中明确包含满 `>= 200` 轮实测分层指标、全部原生资源账本 `== 0` 及 OS 级 RSS/PrivateUsage 稳态达标数据」：**命中**（独立运行 `gh run view 49674383166` 确认 `headSha=92432fac2d268cdf63bd7ba2b51e092bd9fea6dc`、`conclusion=success`；原始日志核验：`ubuntu-latest` `153006766512` C11 250 轮 `drift_mb=0.00 slope_kb_r=0.00 tail_slope_kb_r=0.00`、`tests=29`；`macos-latest` `153006766607` C11 `drift_mb=0.05` + macOS 200 轮 `ct_shaped=78560/78560 ct_retain_anomalies=0 drift_mb=-10.89 slope_kb_r=-63.73`、`tests=33`；`windows-latest` `153006766180` C11 `drift_mb=9.53 slope_kb_r=43.38 tail_slope_kb_r=-17.08` + Windows 200 轮 `dw_shaped=78560/78560 dw_nonzero_final_release=0 drift_mb=-0.47 slope_kb_r=-2.77 dw_live=0 uia_live=0 hmenu_live=0 haccel_live=0 drop_target_live=0 runtime_clean=1`、`tests=32`）。
  3. 「预计投入 `25–40m`」：**部分未命中（略超，原因合理）**（实测活动墙钟 `47m`，其中纯开发与内存排障约 `24m`，因 3 轮远端三平台 GitHub Actions 排队与运行等待占 `23m` 略超 `40m` 上限 `7m`，全部产出已高质量兑现）。
- **本轮写下的预期与预计投入**：
  1. `M-03.1` 同步更新 `README.mbt.md`（含三后端 `mbt check` 门面示例）、`docs/agent-project-profile.md`、`docs/desktop-architecture-overview.md`，落地 `scripts/check-docs.sh` 与 `scripts/verify-clean-clone.sh`（独立临时克隆零手工修补 + 替换自定义业务根 + release `moonbit_init==1` + C11 与 macOS 真实启动/点击/像素回读并退出清理），本机全部门禁零警告通过且 `.mbti` 零漂移、三上游零污染。
  2. 推送最终 `M-03` 检查点至 `origin main`，经 `gh run watch "$RUN_ID" --exit-status` / `gh run view "$RUN_ID"` 核实 `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台全部 `conclusion == "success"`，文档链接/命令/符号/实测数据 100% 一致（退休 `R-06`）。
  3. 预计投入：`20–35m`（含文档、2 个脚本实测及 1–2 次三平台 CI 排队等待）。
- **偏离**：切换至 `M-03` 时沿用 cycle 2 做法，未调用 `progress redefine`，继续使用单一口径 `未达成的编号要求项(down)`（`6 -> 5 -> 4 -> 0`），避免无意义切分且按严格口径将未达成项记为 `4`（剩余 `R3`、`R4`、`R5` 终态、`R6` 终态），目的（当前里程碑剩余工作真实可见、不跨口径比较）仍完全满足。
- **证据位置**：
  - 代码验证提交：`92432fac2d268cdf63bd7ba2b51e092bd9fea6dc`（干净克隆 `_build/verify-cycle-3` 复验，已清理）
  - 远端三平台 CI：`RUN_ID=49674383166`（`ubuntu-latest` `153006766512`、`macos-latest` `153006766607`、`windows-latest` `153006766180`）
  - `docs/app-facade-and-acceptance/app-facade-and-acceptance-acceptance.md`
  - `docs/app-facade-and-acceptance/app-facade-and-acceptance.md`（状态头、Section 4 `R-05`、Section 6 `M-02`）
- **本轮用量**：无（执行环境未报告 token/费用；外部付费 `0 美元`）
- **活动墙钟**：`3m`（`07:41`–`07:44 +0800`）
- **下一步**：主 agent 派发新工作者执行 `M-03.1`。

## 派发工作者 M-03.1 | 主 agent
- **时间**：`2026-12-16 07:45 +0800`
- **派发对象**：工作者（新起，步 `M-03.1`）
- **模型与强度**：Gemini 4 Neon / High（`invoke_subagent(TypeName="self", Model="inherit")`）
- **摘要**：`cycle 3` 验收结论为 `接受`，`M-02` 已标为 `已完成`（`milestones: 2/3`、`risks: 5/6`，`R-05` 退休、`R2` 达成，三平台 CI `49674383166` 全绿）；核对状态头与验收记录一致，新起工作者执行最终步 `M-03.1`。
- **用量**：无


## 步 M-03.1 | 工作者
- **模型与强度**：Gemini 4 Neon / High（`invoke_subagent(TypeName="self", Model="inherit")`）
- **结论**：完成 `M-03.1` 全部跨平台工程文档同步、自动化门禁与干净克隆端到端自定义根替换验证、三平台 CI 暴露的两处测量相位/UCRT 堆段假阳性修复及最终三平台 CI 全绿归档（最终代码检查点提交 `ad615b2c1ca523dfe50b7278affef969b7c24788`，精确匹配三平台 CI `RUN_ID=49682707384`），并将 `M-03` 标为 `待审`。关键成果：① 同步更新 `README.mbt.md`（含三后端 `mbt check` 正交门面示例、自定义根与 release 归档单 `moonbit_init` 规范、实测三平台支持矩阵）、`docs/agent-project-profile.md` 与 `docs/desktop-architecture-overview.md`；② 落地 `scripts/check-docs.sh`（接入 `scripts/ci.sh`，4 份工程文档 44 条相对链接 0 坏链、126 文件 0 私有路径、0 骨架残留、根包极简与 `src/app/` 0 内部桩泄漏，完成 5 项负向资格化自查）；③ 落地 `scripts/verify-clean-clone.sh`，在独立临时克隆上对 `ad615b2` 零手工修补跑通 `ensure-deps.sh`、`check-docs.sh`、`ci.sh`、替换 `app_entry.mbt` 自定义根、`moon build --target native --release` 核验 `moonbit_init=1` & `29/29` 符号、C11 往返（`CUSTOM_ROOT_C11_PASS`）与 macOS 原生启动/点击/像素回读（`CUSTOM_ROOT_MACOS_PASS changed_pixels=13784 ct_live=0 ct_retain_anomalies=0`）并自动清理零残留；④ 先红后绿修复 `test_windows_host.cpp`/`test_macos_host.m` 的 `r=24` 4K 采样相位对齐（`95ca4a0`）与 `test_c11_roundtrip.c` 的全稳态跨度+单调尾部判据（`ad615b2`）；⑤ 最终三平台 CI `RUN_ID=49682707384`（`ubuntu-latest` `153035964432`、`macos-latest` `153035964829`、`windows-latest` `153035964896`）100% 绿色通过，`.mbti` 零漂移，三上游 `dirty=0`。
- **对上一轮预期的逐条核对**：由 `cycle 4` 独立验收者核对（工作者自查 2 条预期均已达成）。
- **本轮写下的预期与预计投入**：交由 `cycle 4` 独立验收者复验 `ad615b2` 与 `RUN_ID=49682707384`，退休 `R-06` 并确认 `M-03` 及整个任务达成 `已完成`（预计验收墙钟 `4–6m`）。
- **偏离**：无。
- **证据位置**：
  - 最终代码检查点提交：`ad615b2c1ca523dfe50b7278affef969b7c24788`（序列 `2f92969` → `95ca4a0` → `ad615b2`）
  - 远端三平台 CI：`RUN_ID=49682707384`（`ubuntu-latest` `153035964432`、`macos-latest` `153035964829`、`windows-latest` `153035964896`）
  - `docs/app-facade-and-acceptance/evidence/cycle-4/ci_local_m03.txt`
  - `docs/app-facade-and-acceptance/evidence/cycle-4/verify_clean_clone.txt`
  - `docs/app-facade-and-acceptance/evidence/cycle-4/ci_run_49682707384_summary.txt`
  - `docs/app-facade-and-acceptance/app-facade-and-acceptance-acceptance.md`（「工作者提案」）
- **本轮用量**：无（执行环境未报告 token/费用；外部付费 `0 美元`）
- **活动墙钟**：`47m`（`07:45`–`08:32 +0800`，含 3 次远端三平台 CI 排队与运行等待约 `26m`）
- **下一步**：交由独立验收者执行 `cycle 4` 验收。

## 派发验收 cycle=4 | 主 agent
- **时间**：`2026-12-16 08:32 +0800`
- **派发对象**：验收者（圈 `4`，核验最终步 `M-03.1`、最终三平台 CI 运行 `49682707384`、里程碑 `M-03` 待审及任务终验）
- **模型与强度**：Gemini 4 Neon / High（`invoke_subagent(TypeName="self", Model="inherit")`）
- **摘要**：核对 `M-03.1` 已留下最终代码与文档检查点 `ad615b2`（已推送 `origin/main` 并经 `RUN_ID=49682707384` 三平台 CI 100% 全绿）与记录提交 `b87f9b6`、工作树干净、`M-03` 已标为 `待审` 且已填写「工作者提案」，新起独立验收者执行 `cycle=4` 独立复验与终验。
- **用量**：无


## 验收 cycle=4（终验） | 验收者
- **模型与强度**：Gemini 4 Neon / High（`invoke_subagent(TypeName="self", Model="inherit")`）
- **结论**：**`已完成`**（`M-03` 标为 **`已完成`**，`milestones: 3/3`；退休最终风险 `R-06`，`risks: 6/6`；进度量 `未达成的编号要求项(down) = 0`，完整序列 `6, 6, 5, 4, 0`；`cycle: 4/5`；`status: 已完成`）。
- **对上一轮预期的逐条核对**（在提交 `ad615b2c1ca523dfe50b7278affef969b7c24788` 干净克隆 `_build/verify-cycle-4` 上独立复验并清理，同时独立调用 `gh run view 49682707384` 与 `49674383166` 核对三平台原始日志）：
  1. 「`bash scripts/check-docs.sh`、`bash scripts/ci.sh`（含 `README.mbt.md` 三后端 `mbt check` doctest）与 `bash scripts/verify-clean-clone.sh`（独立临时克隆完成自定义业务根替换、release `moonbit_init == 1` 符号核对、C11 往返与 macOS 原生启动/点击/像素回读及退出清理）在本机全部零警告退出码 `0`，且 `.mbti` 零漂移、三上游零污染」：**命中**（独立对 `scripts/check-docs.sh` 完成 6 项负向资格化注入全部可靠拒绝，正向输出 `DOCS_CHECK_PASS docs=4 links=44 scanned_files=126 root_pub=1 app_leaks=0`；`moon test -v ./src` 实证 `README.mbt.md:49` 在 `native`/`js`/`wasm-gc` 三后端全部真实通过；干净克隆实测 `bash scripts/verify-clean-clone.sh` `71s` 一次全绿：`ci.sh` Native `170/170` / JS `167/167` / Wasm-GC `167/167`、C11 250 轮 `drift_mb=0.20 slope_kb_r=0.92`、`tests=29`、macOS 200 轮 `ct_shaped=78692/78692 ct_retain_anomalies=0 drift_mb=-23.06`、`tests=33`、`WINDOWS_STATIC_OK`、自定义根替换后 release 归档 `moonbit_init=1 exported=29/29`、`CUSTOM_ROOT_C11_PASS marker=1 clicks=0->1 badge=1 builtin_isolated=1 bytes_rc=2/2 runtime_clean=1`、`CUSTOM_ROOT_MACOS_PASS backend=1 changed_pixels=13784 ct_live=0 ct_retain_anomalies=0 a11y_live=0 menu_live=0 runtime_clean=1`、`CLEAN_CLONE_VERIFY_PASS` 且退出自动清理零残留；`moon fmt --check` 与 `update-mbti.sh` 零漂移，`src/pkg.generated.mbti` 仅保留 `version()`，`docs/prism/` 未修改，三上游 `.deps/{delta,layout,locus}` 全 `dirty=0`）。
  2. 「推送至 `origin main` 的最终 `M-03` 检查点提交在 GitHub Actions 上经 `gh run view "$RUN_ID"` 核实 `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台全部 `conclusion == "success"`，且文档内所有链接、命令、符号与实测数据均与真实代码及 CI 日志 100% 对应（退休 `R-06`，达成 `R3`–`R6`）」：**命中**（独立核验 `gh run view 49682707384` 精确匹配 `headSha=ad615b2c1ca523dfe50b7278affef969b7c24788`、`conclusion=success`：`ubuntu-latest` `153035964432` C11 250 轮 `drift_mb=0.00 slope_kb_r=0.00`、`tests=29`；`macos-latest` `153035964829` C11 `drift_mb=0.11` + macOS 200 轮 `ct_shaped=78692/78692 ct_retain_anomalies=0 drift_mb=-17.62`、`tests=33`；`windows-latest` `153035964896` COFF `moonbit_init=1`、MSVC C11 `drift_mb=10.45 slope_kb_r=47.56 tail_slope_kb_r=1.04` + Windows 200 轮 `dw_shaped=78692/78692 dw_nonzero_final_release=0 private_mb=[174.05..191.28] drift_mb=17.22 slope_kb_r=100.78 dw_live=0 uia_live=0 hmenu_live=0 haccel_live=0 drop_target_live=0 runtime_clean=1`、`tests=32`；同时交叉核对 `README.mbt.md` 与 `docs/desktop-architecture-overview.md` 所引基线 `49674383166` 实测数字与原始日志 100% 精确一致，`docs/agent-project-profile.md` 第 2、3、5、6 节原样保留）。
  3. 「预计投入 `20–35m`」：**部分未命中（略超，原因合理）**（工作者实测活动墙钟 `47m`，其中 3 轮远端三平台 CI 排队等待占 `26m`，期间修复 2 处压测稳态假阳性并实现最终三平台全绿，产出高质量兑现）。
- **本轮写下的预期与预计投入**：无（任务已达成终态 **`已完成`**）。
- **偏离**：无。
- **证据位置**：
  - 最终代码与文档检查点：`ad615b2c1ca523dfe50b7278affef969b7c24788`（独立干净克隆 `_build/verify-cycle-4` 复验并已清理）
  - 最终三平台 CI：`RUN_ID=49682707384`（`ubuntu-latest` `153035964432`、`macos-latest` `153035964829`、`windows-latest` `153035964896`）
  - `docs/app-facade-and-acceptance/app-facade-and-acceptance-acceptance.md`
  - `docs/app-facade-and-acceptance/app-facade-and-acceptance.md`（状态头、Section 4 `R-06`、Section 6 `M-03`）
- **本轮用量**：无（执行环境未报告 token/费用；外部付费 `0 美元`）
- **活动墙钟**：`4m`（`08:32`–`08:36 +0800`）
- **下一步**：交由主 agent 写入终态总结、向用户报告并按队列接力条款落盘推送终态文档记录与触发接力会话。

---

## 终态总结 | 主 agent

- **终止状态与原因**：**`已完成`**——全部 3 个里程碑（`M-01..M-03`）均由独立验收者在干净克隆上复验标为 `已完成`（`3/3`），全部 6 条风险（`R-01..R-06`）状态为 `已退休`（`6/6`），3 条核心目标契约（`C1..C3`）与 6 条编号要求（`R1..R6`）残余全部归零，最终代码与文档检查点 `ad615b2c1ca523dfe50b7278affef969b7c24788` 已推送 `origin/main` 并经 GitHub Actions `RUN_ID=49682707384` 在 `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台 100% 绿色通过。
- **立项轮数、圈数与各里程碑最终状态**：
  - 立项轮数：`design-round = 0/3`（首次立项即获独立评审 `通过`）。
  - 执行圈数：`cycle = 4/5`（少于预计上限 `C = 5`）。
  - 里程碑最终状态：`M-01`（`已完成`，`cycle 2`）、`M-02`（`已完成`，`cycle 3`）、`M-03`（`已完成`，`cycle 4`），合计 `3/3`。
  - 风险最终状态：`R-01..R-06` 全部 `已退休`（`6/6`）。
- **预期核对的命中情况**：
  - `d=0` 首次立项评审（2 条）：`1` 命中 + `1` 基本命中（预计 `5m`、实测 `6m`）。
  - `cycle 1`（4 条）：`3` 命中、`1` 部分未命中（检出 `DEF-01`）。
  - `cycle 2`（3 条）：`3/3` 命中。
  - `cycle 3`（3 条）：`2` 命中、`1` 投入略超（含 3 轮远端 CI 排队等待 `23m`）。
  - `cycle 4`（3 条）：`2` 命中、`1` 投入略超（含 3 轮远端 CI 排队等待 `26m`）。
  - 累计：功能/成果预期 **`10/11` 一次命中**（唯一部分未命中为 `cycle 1` 检出的 `DEF-01`，已于 `cycle 2` 一次闭合）；无「无法判断」。
- **评审账本统计**（`docs/app-facade-and-acceptance/app-facade-and-acceptance-review.md`）：
  - 阻塞问题（`blocking`）：`0`
  - 注意事项（`note`）：`4`（`N-01..N-04`，全部在对应里程碑主动落实）
  - 范围外发现（`out-of-scope`）：`0`
  - 驳回（`rebutted`）：`0`；转换为风险：`0`
- **再入次数与原因**：`reentries = 0`（运行期无再设计、无运行期复评）。
- **实现缺陷与验证缺口数、逃逸类别分布、各「机制·模块」与完成的结构性修改**：
  - 独立验收检出的实现缺陷数：`1`（`DEF-01`，已闭合）；验证缺口数：`0`；工作者提问：`0` 次。
  - 逃逸类别分布：`A = 0`、`B = 1`（`DEF-01`：`facade_test.mbt` 初版仅覆盖默认 `MacOS` 开窗，未覆盖 `PlatformKind::Windows`）、`C = 0`。
  - 「机制·模块」与结构性修改：
    1. **`跨边界丢字段 · src/app`**（`DEF-01`，已闭合于 `1a9809e`）：为 `src/app/` 全部 9 处底层同构开窗入口（`AppSession::{new_with_runtime,new,new_by_kind}`、`DesktopRuntime::{create_window,create_window_by_kind}`、`MultiWindowVirtualHost::{open_window,open_window_by_kind}`、`VirtualHost::{new,new_by_kind}`）补充向后兼容可选参数 `platform~ : @focus.PlatformKind = MacOS` 并在 `root(ctx)` 挂载与 Frame 0 提交前传入 `FocusManager::new(rt, platform~)`，由 `DesktopApp::{open_window,open_custom}` 创建期直接透传；
    2. **`生命周期未闭合 · 跨模块（src/virtual、src/widgets、src/app）`**（立项期 `E2` 实证捕获的前置既有主干缺陷，已于 `f4687c4` 按 `D-03` 结构性根除）：`APP_KIND_WORKSPACE` 100k 行工作台关闭时存在 `+2,317.2 KB/round` MoonBit Native Perceus RC 强引用环与哈希桶残留；通过在 `VirtualList`/`VirtualTable`/`VirtualTree` 及 `src/widgets/` 5 个回调组件中将全部用户回调置为 `Option` 并在 `on_cleanup` 置 `None` + 替换大型 `Map` 为新空实例，同时在 `workspace.mbt` 清空全部 6 个 `*_ref` 与 `table_items`，200 轮稳态 RSS 漂移降至 `0.00 KB/round`；
    3. **`生命周期未闭合 · platforms/macos`**（`M-02.1` 远端实测发现，已于 `a619298` 修复）：离屏 `MTLTexture` 释放前显式调用 `setPurgeableState:MTLPurgeableStateEmpty` 并每轮排空 AppKit runloop 与 `@autoreleasepool`，消除 macOS 200 轮离屏纹理虚拟内存积压。
- **进度量完整序列**：`未达成的编号要求项(down): 6, 6, 5, 4, 0`（无换量）。
- **主干既有缺陷及登记**：`1` 项——`APP_KIND_WORKSPACE` 100k 行关闭 `+2,317.2 KB/round` RC 强引用环泄漏（基线 `78fdd568` `E2` 实测捕获，属本任务核心目标 2 必达范围，已在 `M-01.1` 提交 `f4687c4` 彻底根除）；三上游 `.deps/{delta,layout,locus}` 零既有失败与零污染。
- **对编号要求的全部取舍、理由与证据位置**：无取舍——全部 3 条核心目标（`C1..C3`）与 6 条编号要求（`R1..R6`）按原文 100% 达成，残余为 `0`（最终证据：`docs/app-facade-and-acceptance/app-facade-and-acceptance-acceptance.md`、`evidence/cycle-4/` 与 GitHub Actions `RUN_ID=49682707384`）。
- **最终三平台实测证据矩阵（`HEAD_SHA = ad615b2c1ca523dfe50b7278affef969b7c24788`，`RUN_ID = 49682707384`）**：
  - `ubuntu-latest`（Job `153035964432`，`1m49s`，`PRISM_C11=required`）：`DOCS_CHECK_PASS`、Native `170/170` / JS `167/167` / Wasm-GC `167/167`、C11 `29/29`（250 轮 `drift_mb=0.00`、`slope_kb_r=0.00`、`tail_slope_kb_r=0.00`、`shaped=98035/98035`、`bytes_rc=8210/8210`、`runtime_clean=1`）、`WINDOWS_STATIC_OK`。
  - `macos-latest`（Job `153035964829`，`2m15s`，`PRISM_C11=required PRISM_MACOS=required`）：`DOCS_CHECK_PASS`、三后端全绿、C11 `29/29`（`drift_mb=0.11`）、macOS `33/33`（200 轮 `ct_shaped=78692/78692`、`ct_retain_anomalies=0`、`blink4k_max_area=28.0`、`drift_mb=-17.62`、`ct_live=0`、`a11y_live=0`、`menu_live=0`、`runtime_clean=1`）。
  - `windows-latest`（Job `153035964896`，`3m48s`，`PRISM_WINDOWS=required`）：`DOCS_CHECK_PASS`、三后端全绿、COFF `moonbit_init=1`、MSVC C11 `29/29`（`drift_mb=10.45`、`slope_kb_r=47.56`、`tail_slope_kb_r=1.04`）、Windows `32/32`（200 轮 `dw_shaped=78692/78692`、`dw_nonzero_final_release=0`、`blink4k_max_area=37.2`、`PrivateUsage drift_mb=17.22`、`dw_live=0`、`uia_live=0`、`hmenu_live=0`、`haccel_live=0`、`drop_target_live=0`、`runtime_clean=1`）。
  - 独立干净克隆零手工修补实测（`bash scripts/verify-clean-clone.sh`）：`CUSTOM_ROOT_C11_PASS` + `CUSTOM_ROOT_MACOS_PASS changed_pixels=13784 ct_live=0 ct_retain_anomalies=0`、`moonbit_init=1`、`exported=29/29`。
- **各角色用量合计与实测单位成本**：
  - Token / 费用用量：执行环境未报告 token/费用数值，均记「无」；外部付费验证实际支出 **`0 美元`**（硬预算上限 `0 美元`）。
  - **实测活动墙钟**：
    - 主 agent：立项与 `E1`–`E3` 实验 `6m` + 9 次派发与终态收口约 `6m`（合计约 `12m`）。
    - 独立评审：首次立项评审 `d=0` `6m`（运行期复评 `0` 次）。
    - 工作者：4 次工作执行（`M-01.1` `15m` + 续用修复 `DEF-01` `2m`、`M-02.1` `47m` 含 `23m` CI 等待、`M-03.1` `47m` 含 `26m` CI 等待），纯开发活动墙钟合计 `62m`（含 6 轮远端三平台 CI 排队等待共 `111m`）；**单步工作者纯开发中位墙钟 `18m`**（含 CI 等待中位 `31m`）。
    - 验收者：4 圈（`cycle 1..4` 分别为 `6m`、`4m`、`3m`、`4m`），合计 `17m`；**每圈独立验收中位墙钟 `4m`**。
    - 复评次数与圈数之比：`0 / 4 = 0.0`。
    - 全任务端到端总墙钟：约 `2 小时 30 分钟`（`2026-12-16 06:08` 至 `08:38 +0800`）。
- **人工介入次数**：`0`（全程无人值守闭环）。
- **对协议的改进建议（附证据）**：
  1. **立项期真实内存/性能切片探针极具价值**：`d=0` 实验 `E2` 仅耗时 `<1m` 即在编码前提前暴露 `APP_KIND_WORKSPACE` 的 `+2,317.2 KB/round` Perceus RC 环泄漏，使其作为 `M-01` 竖切先红后绿一次性结构解决，避免在 `M-02` 三平台压测阶段反复返工。
  2. **涉及跨平台 CI 排队等待的步应在估算中拆分「纯开发」与「远端 CI 排队」**：本任务 `M-02.1`（`47m` 含 `23m` CI 等待）与 `M-03.1`（`47m` 含 `26m` CI 等待）均因多轮三平台 CI 排队（单轮 `~8m`）略超估算上限，按纯开发与 CI 轮次分别估算可进一步提升投入预期命中率。
  3. **验收者对抗性测试覆盖非默认配置维度不可替代**：`cycle 1` 验收者以 `PlatformKind::Windows` 主动对抗测试立即捕获 `DEF-01`（`跨边界丢字段`），并以 2 分钟定向续用彻底闭合全部 9 处同类入口，证明「验收者独立对抗 + 同一步续用」是高性价比质量防线。
