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
