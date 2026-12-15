# 验收记录：native-ime-and-workspace-host

## 未闭合缺陷

无未闭合阻塞缺陷（当前里程碑 `M-03` 尚无已发现缺陷；`M-03.1` 已在 `cycle=7` 独立复验通过，风险 `R-06` 已退休，`risks` 更新为 `6/6`；`M-03` 保持 `开放`，等待 `M-03.2` 合并 `origin/main`、转正 PR `#4`、最终三平台 CI 全绿并经 `gh pr merge` 合入 `main` 后标 `待审`）。

## 根因与范围

- **本圈复验结论（`cycle=7`）**：在检查点 `76e5f2e`（代码提交 `db04803`，核实 `db04803..76e5f2e` 仅含文档与证据、零代码差异）的干净克隆 `_build/verify-cycle-7` 上独立完成全套本机 7 步 CI（`18s`，零警告：`native 137/137`、`js 134/134`、`wasm-gc 134/134`、`moonbit_init == 1`、`C11_ROUNDTRIP_PASS tests=19 bytes_rc=135/135`、`MACOS_HOST_PASS tests=24 bytes_rc=260/260`、`WINDOWS_STATIC_OK`、`.deps/{delta,layout,locus}` 零污染）、负向资格化验证（`PRISM_WINDOWS=required` 退出码 `1`，注入 `L"EDIT"` / `WC_TREEVIEW` / `PRISM_WIN_MAX_TRACKED_IDS` 均被门禁真实拦截退出码 `1`）、跨平台头文件 `-Wpedantic -Werror` 检查、GitHub Actions Run `49581187704` 三平台原始日志审计（`ubuntu-latest` / `macos-latest` / `windows-latest` 全 `success`，`windows-latest` MSVC `-std:c11/-std:c++17 -MT -W4 -WX` + `imm32.lib` 零警告、`WINDOWS_HOST_PASS tests=24 bytes_rc=249/249 runtime_clean=1`、真实 OS `CF_UNICODETEXT` `os_clip=3/5`、4K WARP `37.2 px² < 1000 px²`、`dw_live=0`）及对抗性代码审查（核实 `scene=336` vs `337` 系 `IMM32` 折叠光标与 `NSTextInputClient` 非空子选区的正常协议语义差异，确认 `WM_KEYDOWN`/`WM_CHAR` 与 `blueprint.mbt` 去重一致、`DEF-03`/`DEF-04` 跨端免疫、非回调期 `SetCapture`/`ReleaseCapture` 无重入及动态数组全量释放），0 实现缺陷、0 验证缺口，接受 `M-03.1`，退休 `R-06`，进度量由 `3` 推进至 `1`（仅剩编号要求 8 合入 `main`），推进至 `M-03.2`。
- **逃逸与复发判断**：本圈无新增或复发缺陷，无待执行的结构性修改。
- **阻塞判断**：当前无阻塞缺陷。

## 下一步要达成的结果

- **所属里程碑与步**：`M-03` / `M-03.2`（本步完成全部合入与最终三平台 CI 证据后，将设计文档中的 `M-03` 标为 `待审`，交由 `cycle=8` 最终验收者在 `origin/main` 干净克隆上完成整任务终验）
- **要成立的不变量**：
  1. **分支与 `origin/main` 无变基合流与本地全门禁零回归（核心目标 1、3 / 编号要求 1、8）**：
     - 同步最新远端并执行 `git fetch origin && git merge --no-edit origin/main`（严禁 rebase）；
     - 保持工作区 `src/` 单向无环包依赖、根包零 native 依赖、`src/spine_native` 与 `platforms/shared` 零 OS 头文件、零 `NSTextField`/Win32 `EDIT` 子控件偷换，以及 `.deps/{delta,layout,locus}` 零污染；
     - 本地运行 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` 全 7 步零警告通过（`native 137/137`、`js 134/134`、`wasm-gc 134/134`、`C11 tests=19`、`MACOS tests=24`、`WINDOWS_STATIC_OK`）。
  2. **PR `#4` 转正、最终三平台 CI 全绿与合入 `main`（核心目标 1、2、3 / 编号要求 8，契约 C-01..C-03）**：
     - 将最新检查点推送至 `origin native-ime-and-workspace-host` 并执行 `gh pr ready native-ime-and-workspace-host` 将草稿 PR `#4` 转正；
     - 等待并核实当前分支最新 HEAD 提交对应的 GitHub Actions 运行记录在 `ubuntu-latest`（`PRISM_C11=required`）、`macos-latest`（`PRISM_MACOS=required`）、`windows-latest`（`PRISM_WINDOWS=required`）三平台矩阵全部 `success`（使用 `gh run list --branch native-ime-and-workspace-host --commit "$(git rev-parse HEAD)"` + `gh run watch --exit-status`，严禁 `until gh pr checks` 死循环；若遇 runner 排队取消则按「资源等待不结束轮次」在同会话内等待并重跑直至全绿）；
     - 三平台全绿后执行 `gh pr merge native-ime-and-workspace-host --merge`（严禁传 `--delete-branch`），并执行 `git fetch origin` 核实 `origin/main` 已包含合并提交且 `PR #4` 状态为 `MERGED`。
  3. **证据与交接状态完整（交接与账目）**：
     - 将本步本地 CI 日志、转正后最终三平台 CI Run/Job 实测日志与 `gh pr merge` / `origin/main` 合并提交记录保存至 `docs/native-ime-and-workspace-host/evidence/cycle-8/`；
     - 在设计文档里程碑表中将 `M-03` 状态更新为 `待审`（不标 `已完成`），保留干净检查点提交并填写「工作者提案」。
- **输入范围与判定标准**：
  - 本地门禁：`PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` 退出码 `0`、零警告、`.deps/*` 零污染；
  - 远端 PR 与 CI：`gh pr view 4 --json state,isDraft,mergeCommit` 显示 `state == "MERGED"`、`isDraft == false`、`mergeCommit.oid` 存在于 `origin/main`；对应最终 PR HEAD 提交的 GitHub Actions Run 三个矩阵 Job（`ubuntu-latest`/`macos-latest`/`windows-latest`）全部 `conclusion == "success"` 且日志包含完整 `C11_ROUNDTRIP_PASS tests=19`、`MACOS_HOST_PASS tests=24`、`WINDOWS_HOST_PASS tests=24`、`runtime_clean=1` 与零泄漏。
- **本步完成条件**：
  1. 执行 `git fetch origin && git merge --no-edit origin/main`（如 `origin/main` 无新提交则记录基线一致），本地全 7 步 `scripts/ci.sh` 全绿通过。
  2. 推送分支、执行 `gh pr ready native-ime-and-workspace-host`、等待最新 HEAD 对应的三平台 GitHub Actions 全绿、执行 `gh pr merge native-ime-and-workspace-host --merge` 合入 `main` 并核实 `origin/main` 已更新（注意：PR 合入后本步文档/证据提交留在分支检查点上，终态同步由主 agent 按任务条款处理）。
  3. 完整实测证据落盘至 `docs/native-ime-and-workspace-host/evidence/cycle-8/`，设计文档 `M-03` 标为 `待审`，提交检查点并填写「工作者提案」与 `retro.md`。
- **下一圈可二元判定的预期**：
  1. PR `#4` 已转正并在最新合并前代码提交上取得 GitHub Actions `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台矩阵全绿（`C11 tests=19`、`MACOS tests=24`、`WINDOWS tests=24`、零警告、零泄漏）。
  2. PR `#4` 已通过 `gh pr merge native-ime-and-workspace-host --merge` 成功合入 `main`（`state == "MERGED"`），`origin/main` 包含完整 `Q-05` 交付代码。
  3. 最终验收者在 `origin/main` 干净克隆上独立运行完整本地门禁（`PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh`）及负向门禁全部零警告通过、`.deps/*` 零污染，满足全部 3 条核心目标与 8 条编号要求。
- **预计投入**：工作者 `M-03.2`（合并、转正、最终三平台 CI 等待与 `gh pr merge`）约 `10–20m`（不含可能的 GitHub `macos-latest` runner 容量排队等待）+ 最终独立验收（`cycle=8`，`origin/main` 干净克隆整任务终验）约 `6–8m`。

## 门禁

- **完成应绿且不得退化**：
  - 本机 / `origin/main` 干净克隆：`PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh`（全 7 步零警告：`native 137/137`、`js 134/134`、`wasm-gc 134/134`、`moonbit_init == 1`、`C11_ROUNDTRIP_PASS tests=19`、`MACOS_HOST_PASS tests=24`、`WINDOWS_STATIC_OK`、`.deps/*` 零污染）；
  - 本机负向：`PRISM_WINDOWS=required bash scripts/test-native-hosts.sh` 在 macOS 上返回非零退出码；
  - 远端三平台 CI 与 `main` 合入：PR `#4` `state == "MERGED"`，对应最新代码提交的 GitHub Actions `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台全部 `success` 且 `WINDOWS_HOST_PASS tests=24`、`dw_live=0`、`bytes_rc` 配平、`runtime_clean=1`。

## 工作者提案

- **本步做了什么（`M-03.2`）**：
  1. **合流最新 `origin/main` 与本地全门禁自查**：执行 `git fetch origin && git merge --no-edit origin/main`（非 rebase），确认 `origin/main`（`8832106`）已为分支祖先（`Already up to date.`，`9` 个提交领先 `origin/main`）。在本地运行完整 7 步门禁 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh`（耗时 `5.15s`，零警告全绿：`native 137/137`、`js 134/134`、`wasm-gc 134/134`、`moonbit_init == 1`、`C11_ROUNDTRIP_PASS tests=19 bytes_rc=135/135 runtime_clean=1`、`MACOS_HOST_PASS tests=24 bytes_rc=260/260 runtime_clean=1`、`WINDOWS_STATIC_OK`），并完成负向门禁（`PRISM_WINDOWS=required` 返回退出码 `1`）、包 DAG 隔离、OS 头文件隔离、禁用子控件扫描与 `.deps/{delta,layout,locus}` 零污染自查（证据：`evidence/cycle-8/ci_local.txt`、`evidence/cycle-8/self_audit.txt`）。
  2. **PR `#4` 转正与最终三平台 GitHub Actions 全绿**：确认 `git push -u origin native-ime-and-workspace-host` 同步至 `76e5f2e283874fe9935200cfced7f7e0d482bac5`，更新 PR `#4` 说明并执行 `gh pr ready native-ime-and-workspace-host` 转正草稿 PR。跟踪 `headSha = 76e5f2e283874fe9935200cfced7f7e0d482bac5` 对应的 GitHub Actions Run `49596902011`（`ubuntu-latest` 与 `windows-latest` 首次即绿，`macos-latest` 因 GitHub runner 容量排队 15m 超时取消 2 次，按「资源等待不结束轮次」在同会话内 `gh run rerun --failed` 至第 3 次成功）：
     - `check (ubuntu-latest)` Job `152753236051`（`1m4s`，`success`）：`native 137/137`、`js 134/134`、`wasm-gc 134/134`、`moonbit_init=1`、`C11_ROUNDTRIP_PASS tests=19 bytes_rc=135/135 runtime_clean=1`、`WINDOWS_STATIC_OK`；
     - `check (macos-latest)` Job `152753233921`（`1m31s`，`success`）：`native 137/137`、`js 134/134`、`wasm-gc 134/134`、`moonbit_init=1`、`C11_ROUNDTRIP_PASS tests=19`、`MACOS_HOST_PASS tests=24 bytes_rc=260/260 runtime_clean=1`（4K `28.0 px² < 1000 px²`、`ct_live=0`）、`WINDOWS_STATIC_OK`；
     - `check (windows-latest)` Job `152753236550`（`1m48s`，`success`）：`native 137/137`、`js 134/134`、`wasm-gc 134/134`、`Windows COFF archive moonbit_init=1`、`C11_ROUNDTRIP_PASS tests=19`、`WINDOWS_HOST_PASS tests=24 bytes_rc=249/249 runtime_clean=1`（4K WARP `37.2 px² < 1000 px²`、`os_clip=3/5`、`dw_live=0`）；
     完整日志与状态落盘于 `evidence/cycle-8/ci_three_platform.txt`。
  3. **合入 `main` 与标 `M-03` 待审**：三平台全绿且 `mergeStateStatus == "CLEAN"` 后执行 `gh pr merge native-ime-and-workspace-host --merge`（不传 `--delete-branch`）合入 `main`；执行 `git fetch origin` 核实 `PR #4` 为 `state == "MERGED"`、`isDraft == false`，`origin/main` 已更新至合并提交 `d942662e5d9e319d9057a62d717454073129626f` 且与合并前 PR HEAD `76e5f2e` 树内容完全一致（证据：`evidence/cycle-8/pr_merge.txt`）。已将设计文档里程碑表中 `M-03` 标为 `待审`（不标 `已完成`），保留文档与证据提交在分支检查点上。
- **实际投入**：活动墙钟约 `28m`（含本地门禁与自查 `2m` + GitHub Actions `macos-latest` runner 容量排队等待与自动重跑 `24m` + 合并与证据落盘 `2m`）。
- **对照预期的完成情况**：
  - 预期 1（PR `#4` 转正并在最新合并前代码提交上取得 GitHub Actions `ubuntu-latest`/`macos-latest`/`windows-latest` 三平台矩阵全绿）：已取得 Run `49596902011`（`attempt=3`，`headSha=76e5f2e`）三平台全绿实测证据，交验收者独立核验。
  - 预期 2（PR `#4` 通过 `gh pr merge native-ime-and-workspace-host --merge` 合入 `main`，`state == "MERGED"`，`origin/main` 包含完整 `Q-05` 交付代码）：已合入 `origin/main`（`d942662e5d9e319d9057a62d717454073129626f`），交验收者独立核验。
  - 预期 3（最终验收者在 `origin/main` 干净克隆上独立运行完整本地门禁及负向门禁全部零警告通过）：已具备 `origin/main`（`d942662`）干净克隆独立终验条件，交验收者执行与判定。
- **进度量的本步值及来源**：建议 `未达成的编号要求项(down)` 由 `1` 推进至 `0`（编号要求 `1..8` 已全部取得本机与三平台 CI 及 `origin/main` 合入实测证据；最终数值由 `cycle=8` 验收者在 `origin/main` 干净克隆上独立复验后记录）。
- **下一步提案及理由**：由 `cycle=8` 独立验收者在 `origin/main`（`d942662e5d9e319d9057a62d717454073129626f`）干净克隆上执行整任务终验（含本机全 7 步 `ci.sh`、负向门禁、`PR #4` 与 Run `49596902011` 三平台日志审计及全部 3 条核心目标/8 条编号要求核对）；若全部通过，将 `M-03` 标为 `已完成`（`milestones: 3/3`、`risks: 6/6`、`progress: 0`）并宣告任务 `已完成`，再由主 agent 执行终态文档同步与队列接力。
- **复评或换量提案**：无（无决定被证伪，无新增缺陷，进度量已到终点且与最终验收条件一致）。
- **向主 agent 提过的问题及得到的回答**：无（本步全部依据设计文档、验收记录与 Task 明确规则直接执行）。
