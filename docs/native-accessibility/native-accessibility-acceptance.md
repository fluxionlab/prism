# 验收记录：native-accessibility

## 未闭合缺陷

无未闭合缺陷（`cycle=4` 独立核验 `M-03.1` 提交 `3bdc21a` 通过，`R5` 与契约 `C-03` #1–#4 在真实 `windows-latest` MSVC 运行器上全部成立，风险 `R-05` 已退休，`M-03` 保持 `开放`，等待 `M-03.2` 完成 `R6` 合并 `origin/main`、PR 转正、三平台矩阵全绿合入 `main` 并标 `M-03` 为 `待审`）。

## 根因与范围

- **`cycle=4` 核验结论（`M-03.1` → `接受`，`R-05` 退休，`M-03` 保持 `开放`，`next-step` 推进至 `M-03.2`）**：
  - **干净克隆本地门禁复验**：在提交 `3bdc21a285172e8c4f86accc1e3706667330ba84` 的干净克隆 `_build/verify-cycle-4` 上独立运行 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` 零警告全绿（`20s`：`native 150/150`、`js 147/147`、`wasm-gc 147/147`、`C11 23/23` `bytes_rc=158/158` `a11y_live=0`、`macOS 27/27` `bytes_rc=290/290` `a11y_live=0` `ct_live=0` `runtime_clean=1`、`WINDOWS_STATIC_OK`、`.deps/{delta,layout,locus}` 零污染；证据：`docs/native-accessibility/evidence/cycle-4/verifier_cycle4_ci.txt`）。
  - **独立负向对照与禁用控件审计**：向干净克隆的 `platforms/windows/prism_windows_a11y.cpp` 临时注入 `L"BUTTON"`，运行 `bash scripts/test-native-hosts.sh` 准确拒绝退出（`RC_BUTTON=1`；证据：`docs/native-accessibility/evidence/cycle-4/verifier_cycle4_neg.txt`）；全目录审计 `platforms/windows/` 仅含 1 处 `CreateWindowExW`（顶层宿主窗口），零 `WS_CHILD`、零 Win32 子控件。
  - **独立 GitHub Actions 原始日志核验**：通过 `gh pr view 5`、`gh run view 49628740201` 与 `gh api` 独立拉取提交 `3bdc21a` 对应的三平台原始日志（证据：`docs/native-accessibility/evidence/cycle-4/verifier_gh_run.json`、`verifier_windows_job.log`、`verifier_ubuntu_job.log`、`verifier_macos_job.log`）：
    - `windows-latest`（job `152843650396`，`PRISM_WINDOWS=required`）：`COMPLETED / SUCCESS`，MSVC `-std:c11/-std:c++17 -MT -W4 -WX` 零警告（`ZERO_MSVC_WARNINGS=1`），`C11_ROUNDTRIP_PASS tests=23 a11y_live=0`，`WINDOWS_HOST_PASS tests=27 moonbit_init=1 bytes_rc=298/298 active_sessions=0 active_windows=0 uia_live=0 dw_live=0 runtime_clean=1`（`roles=13/13`、`peak_providers=117<=160`、`actions=12`、`rejected=2`）；
    - `ubuntu-latest`（job `152843650725`，`PRISM_C11=required`）：`COMPLETED / SUCCESS`，`C11_ROUNDTRIP_PASS tests=23 a11y_live=0`、`WINDOWS_STATIC_OK`；
    - `macos-latest`（job `152843650609`，`PRISM_MACOS=required`）：`COMPLETED / SUCCESS`，`C11_ROUNDTRIP_PASS tests=23 a11y_live=0`、`MACOS_HOST_PASS tests=27 a11y_live=0 ct_live=0 runtime_clean=1`、`WINDOWS_STATIC_OK`。
  - **独立源码对抗审计**：逐文件核验 `platforms/windows/prism_windows_a11y.{h,cpp}`、`prism_windows_host.{h,cpp}`、`prism_windows_text.{h,cpp}`、`test_windows_host.cpp` 与 `scripts/test-native-hosts.sh`——确认复用共享 `prism_a11y_tree_t` 与 `prism_a11y_tree_is_exposed` 单一权威、COM `IUnknown` 规范身份一致、非根节点 `IRawElementProviderFragmentRoot` 返回 `E_NOINTERFACE`、先子节点后根节点且在 `DestroyWindow(hwnd)` 前完成 `BeginDisconnect()` -> `UiaDisconnectProvider` -> `EndDisconnectAndInvalidate()` 断链、断链后所有外部 COM 调用安全返回 `UIA_E_ELEMENTNOTAVAILABLE` 零 UAF、`in_flush` 防重入循环保障焦点观察者内链式二次聚焦按 FIFO 投递且 `0` 重入、`PrismUiaTextRangeProvider` 与 `g_prism_win_dw_live_count` 原子计数含错误路径严格配对、`test_windows_host.cpp` 经独立 MTA 线程调用真实 `CUIAutomation`/`IUIAutomation::ElementFromHandle` 驱动 `WM_GETOBJECT` -> `UiaReturnRawElementProvider`。
  - **改动范围与上游边界**：`303e2c0..3bdc21a` 仅改动 `platforms/windows/`（7 文件）与 `scripts/test-native-hosts.sh`；`src/moon.pkg`、`src/{focus,editor,virtual,widgets}/` 与 `.deps/{delta,layout,locus}` 零改动/零污染。
- **逃逸与复发判断**：无逃逸缺陷、无复发缺陷。
- **阻塞判断**：无阻塞缺陷。

## 下一步要达成的结果

- **目标步**：`M-03.2`（所属里程碑：`M-03`——Windows `UIAutomation` Server-Side Provider、三平台 CI 全绿与 PR 合入 `main`；本步完成后将设计文档中 `M-03` 标为 `待审`，不标 `已完成`，交 `cycle=5` 独立验收者在 `origin/main` 干净克隆上完成全部里程碑与三平台 CI 最终核验）。
- **要成立的不变量**：
  1. **合并最新 `origin/main` 与本地全量门禁零警告通过（`R6`, `C-03` #5）**：
     - 在隔离 worktree `/Users/draco/Work/fluxionlab/prism/native-accessibility` 执行 `git fetch origin && git merge --no-edit origin/main`（严禁 rebase；若存在冲突按仓库规则解决，共享台账与清单取并集）。
     - 确认受限路径（`src/moon.pkg`、`src/{focus,editor,virtual,widgets}/`）与 `.deps/{delta,layout,locus}` 零违规/零污染，本地运行 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` 零警告全绿。
     - 将合并后的分支推送至 `origin native-accessibility`（`git push -u origin native-accessibility`）。
  2. **PR `#5` 转正与三平台 GitHub Actions CI 对最新合入前提交全部绿色（`R6`, `R-06`, `C-03` #5）**：
     - 若 PR `#5` 仍为草稿，执行 `gh pr ready native-accessibility` 转正。
     - 针对当前 `HEAD` 提交 SHA，轮询确认全部检查已注册（`until [ "$(gh pr checks native-accessibility --json name --jq 'length' 2>/dev/null || echo 0)" -gt 0 ]; do sleep 3; done`；严禁直接 `until gh pr checks native-accessibility`），并监控对应 Run 的 `ubuntu-latest`（`PRISM_C11=required`）、`macos-latest`（`PRISM_MACOS=required`）与 `windows-latest`（`PRISM_WINDOWS=required`）三平台矩阵全部达到 `COMPLETED / SUCCESS`。
     - 若遇 `macos-latest` runner 排队取消，按「资源等待不结束轮次」使用 `gh run rerun <run_id> --failed` 重跑并等待直至三平台全绿（若 `origin/main` 领先为 0 且合并未产生新提交、当前 `HEAD` 已具备三平台全绿检查，需确认该 SHA 与 `HEAD` 完全一致且转正后 PR 状态满足合入条件）。
  3. **合入 `main` 并留存完整证据、标 `M-03` 为 `待审`（`R6`, 隔离 worktree 约定第 6 条）**：
     - 三平台全绿后执行 `gh pr merge native-accessibility --merge` 合入 `main`（严禁传 `--delete-branch`，以免 worktree 内切回 `main` 报错），随后 `git fetch origin` 核实 `origin/main` 已包含合并提交且 PR `#5` 状态为 `MERGED`。
     - 将三平台 CI 汇总、各平台原始作业日志关键行、PR 合入信息与本地最终 `ci.sh` 日志保存至 `docs/native-accessibility/evidence/cycle-5/`。
     - 将 `docs/native-accessibility/native-accessibility.md` 中 `M-03` 状态改为 `待审`（不改状态头 `status`/`milestones`/`risks`/`progress`/`cycle`，不标 `已完成`），填写「工作者提案」与 `retro.md` 后结束。
- **输入范围与判定标准**：
  - `origin/main` 已包含 PR `#5` 的合并提交（`MERGED`），合并前最终 `HEAD` 对应的 GitHub Actions Run 上 `ubuntu-latest`、`macos-latest`、`windows-latest` 全部 `COMPLETED / SUCCESS`；
  - `origin/main` 干净克隆上全量 `bash scripts/ci.sh`（三后端 + C11 + macOS + Windows 静态门禁）与既有契约 `C-01`/`C-02`/`C-03` 全部成立，无任何退化或污染。
- **下一圈可二元判定的预期（`cycle=5`）**：
  1. PR `#5` 状态为 `MERGED` 且 `origin/main` 包含完整 `native-accessibility` 合并提交，`M-03` 在设计文档中已标为 `待审`，工作区与 `.deps/{delta,layout,locus}` 零污染、受限路径零违规。
  2. 针对 PR `#5` 合并前最终 `headRefOid` 的 GitHub Actions `ubuntu-latest`（`PRISM_C11=required`）、`macos-latest`（`PRISM_MACOS=required`）与 `windows-latest`（`PRISM_WINDOWS=required`）三平台矩阵均为 `COMPLETED / SUCCESS`，原始日志证实零警告通过且 `C11 >= 23`（`a11y_live=0`）、`macOS >= 27`（`a11y_live=0`, `ct_live=0`, `runtime_clean=1`）、`Windows >= 27`（`uia_live=0`, `dw_live=0`, `runtime_clean=1`）。
  3. 独立验收者在 `origin/main` 干净克隆上执行全量 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` 零警告全绿，全部核心目标（1–3）、编号要求（`R1`–`R6`）、风险（`R-01`–`R-06`）与契约（`C-01`–`C-03`）全部成立。
- **预计投入**：工作者单步约 `8–20m`（视 `origin/main` 是否前进及 `macos-latest` CI 排队而定），独立验收者终验约 `5–7m`。

## 门禁

- **当前应红（本步目标尚未完成）**：PR `#5` 仍为 `OPEN / isDraft=true`，尚未执行 `origin/main` 合入对齐、PR 转正与 `gh pr merge native-accessibility --merge` 合入 `main`；风险 `R-06` 仍为 `开放`；`M-03` 仍为 `开放`。
- **本步完成应绿**：PR `#5` 已 `MERGED` 入 `origin/main`，合并前最终提交在 `ubuntu-latest`/`macos-latest`/`windows-latest` 三平台 GitHub Actions CI 全绿，本地 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` 零警告全绿，且 `M-03` 已标 `待审`。
- **不得退化**：`native >= 150`、`js >= 147`、`wasm-gc >= 147`、`C11 >= 23`（`a11y_live=0`）、`macOS >= 27`（`a11y_live=0`, `ct_live=0`, `runtime_clean=1`）、`Windows >= 27`（`uia_live=0`, `dw_live=0`, `runtime_clean=1`）、`src/a11y/` 单向无环边界、`src/moon.pkg` 同构约束、双端禁用原生业务控件扫描与 `.deps/{delta,layout,locus}` 只读零污染。

## 工作者提案

### 本步做了什么（`M-03.2`，`cycle=5`）
1. **合并对齐 `origin/main` 与受限边界自查**：
   - 执行 `git fetch origin && git merge --no-edit origin/main`（未 rebase）：`origin/main`（`e1a9acd4385a219c985e3b88a832c37c93addd19`）领先 `0` 个提交，分支 `native-accessibility`（`3bdc21a285172e8c4f86accc1e3706667330ba84`）领先 `8` 个提交，`Already up to date.`。
   - 自查 `git diff --name-only origin/main...HEAD` 全部改动严格位于 `src/a11y/`、`src/wire/`、`src/app/`、`src/spine_native/`、`platforms/{shared,macos,windows}/` 与 `scripts/test-native-hosts.sh`；受限路径（`src/moon.pkg`、`src/{focus,editor,virtual,widgets}/`、`docs/prism`）零改动；`src/a11y/moon.pkg` 仅导入 `fluxionlab/delta`、`fluxionlab/locus`、`fluxionlab/prism/focus`；`.deps/{delta,layout,locus}` 全部 `dirty=0`（证据：`docs/native-accessibility/evidence/cycle-5/worker_self_audit.txt`）。
2. **本地全量门禁复跑零警告通过**：
   - 执行 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` 零警告全绿（退出码 `0`）：`native 150/150`、`js 147/147`、`wasm-gc 147/147`、`C11 23/23`（`moonbit_init=1 bytes_rc=158/158 active_sessions=0 active_windows=0 runtime_clean=1 a11y_live=0`）、`macOS 27/27`（`moonbit_init=1 bytes_rc=290/290 active_sessions=0 active_windows=0 a11y_live=0 ct_live=0 runtime_clean=1`、`roles=13/13`、`peak_elems=118<=160`）、`WINDOWS_STATIC_OK`、`.deps/{delta,layout,locus}` 零污染（证据：`docs/native-accessibility/evidence/cycle-5/worker_local_ci.txt`）。
3. **推送分支、PR `#5` 转正与三平台 GitHub Actions CI 核验**：
   - 执行 `git push -u origin native-accessibility` 与 `gh pr ready native-accessibility`，PR `#5`（`https://github.com/fluxionlab/prism/pull/5`）成功由草稿转为正式 PR（`isDraft=false`、`mergeable=MERGEABLE`、`mergeStateStatus=CLEAN`）。
   - 针对合并前最终 `HEAD = 3bdc21a285172e8c4f86accc1e3706667330ba84` 执行轮询确认与 `gh pr checks native-accessibility --watch`，Run `49628740201` 三平台矩阵全部 `COMPLETED / SUCCESS`：
     - `ubuntu-latest`（job `152843650725`，`PRISM_C11=required`）：`native 150/150`、`js 147/147`、`wasm-gc 147/147`、`C11_ROUNDTRIP_PASS tests=23 moonbit_init=1 bytes_rc=158/158 active_sessions=0 active_windows=0 runtime_clean=1 a11y_live=0`、`WINDOWS_STATIC_OK`；
     - `macos-latest`（job `152843650609`，`PRISM_MACOS=required`、`PRISM_C11=required`）：`native 150/150`、`js 147/147`、`wasm-gc 147/147`、`C11 23/23`（`a11y_live=0`）、`MACOS_HOST_PASS tests=27 moonbit_init=1 bytes_rc=290/290 active_sessions=0 active_windows=0 a11y_live=0 ct_live=0 runtime_clean=1`、`WINDOWS_STATIC_OK`；
     - `windows-latest`（job `152843650396`，`PRISM_WINDOWS=required`）：`native 150/150`、`js 147/147`、`wasm-gc 147/147`、`C11 23/23`（`a11y_live=0`）、`WINDOWS_HOST_PASS tests=27 moonbit_init=1 bytes_rc=298/298 active_sessions=0 active_windows=0 uia_live=0 dw_live=0 runtime_clean=1`（MSVC `-W4 -WX` 零警告）。
   - 完整三平台 JSON 汇总与原始日志关键行已保存至 `docs/native-accessibility/evidence/cycle-5/gh_pr5_three_platform_ci.json` 与 `gh_pr5_three_platform_summary.txt`。
4. **合入 `main` 并标 `M-03` 为 `待审`**：
   - 执行 `gh pr merge native-accessibility --merge`（未传 `--delete-branch`）合入 `main`，随后 `git fetch origin` 与 `gh pr view 5` 核实：
     - PR `#5` 状态为 `MERGED`（`mergedAt: 2026-12-15T19:45:56Z`）；
     - 合并提交为 `07a5d0f635e903c0ec454de4c6f2f3fc9a9b6ad6`（`Merge pull request #5 from fluxionlab/native-accessibility`）；
     - `origin/main` 已指向 `07a5d0f635e903c0ec454de4c6f2f3fc9a9b6ad6` 且 `git merge-base --is-ancestor 3bdc21a285172e8c4f86accc1e3706667330ba84 origin/main` 通过（`ANCESTOR_CHECK=PASS`；证据：`docs/native-accessibility/evidence/cycle-5/gh_pr5_merge.txt`）。
   - 已将设计文档 `docs/native-accessibility/native-accessibility.md` 第 6 节表中 `M-03` 状态更新为 `待审`（未改状态头与风险状态，不标 `已完成`），并在 `native-accessibility` 分支提交本步文档与证据检查点提交。

### 实际投入
- 活动墙钟：`4m`（预计 `8–20m`；因 `origin/main` 领先 0 提交且 `3bdc21a` 已具备完整三平台全绿 Run `49628740201`，无需额外等待远端排队）。

### 对照预期的完成情况
1. 合并对齐 `origin/main`、受限路径与 `.deps/*` 零污染、本地 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` 零警告全绿 → **已完成自测**（证据：`worker_self_audit.txt`、`worker_local_ci.txt`），待验收者在 `origin/main` 干净克隆上独立判定。
2. PR `#5` 转正且针对合并前最终 `headRefOid`（`3bdc21a285172e8c4f86accc1e3706667330ba84`）的三平台 GitHub Actions 矩阵全部 `COMPLETED / SUCCESS` → **已完成核验**（Run `49628740201` 三平台全绿；证据：`gh_pr5_three_platform_ci.json`、`gh_pr5_three_platform_summary.txt`），待验收者独立判定。
3. PR `#5` 已 `MERGED` 入 `origin/main`（`07a5d0f635e903c0ec454de4c6f2f3fc9a9b6ad6`）、`M-03` 已标 `待审`、完整证据已归档至 `docs/native-accessibility/evidence/cycle-5/` → **已完成**（证据：`gh_pr5_merge.txt`），待验收者独立判定。

### 进度量的本步值及来源
- 进度量 `未达成的编号要求项(down)`：工作者自测视图为 `0`（`R1`–`R5` 已在 `cycle=2..4` 验收通过，`R6` 合并 `origin/main` + PR `#5` 转正 + 三平台 CI 全绿 + 合入 `main` 已完成，待 `cycle=5` 独立验收者在 `origin/main` 干净克隆上最终核验并正式更新进度量、退休 `R-06` 与标记 `M-03` / 整任务 `已完成`）。

### 下一步提案及理由
- 提请主 agent 派发 `cycle=5` 独立验收者，在 `origin/main`（`07a5d0f635e903c0ec454de4c6f2f3fc9a9b6ad6`）干净克隆上独立核验：
  1. PR `#5` `MERGED` 状态、三平台 Run `49628740201` 原始作业日志与 `headRefOid` 一致性；
  2. `origin/main` 干净克隆全量 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` 与全部核心目标（1–3）、编号要求（`R1`–`R6`）、风险（`R-01`–`R-06`）与契约（`C-01`–`C-03`）；
  3. 若全部通过，退休 `R-06`、将 `M-03` 标为 `已完成`、更新 `milestones: 3/3` / `risks: 6/6` / `progress` 追加 `0`，并按验收者第 10 步判定整任务 `已完成`。

### 复评或换量提案
- 无（全部预期顺利命中，零缺陷，无需复评或换量）。

### 向主 agent 提过的问题及得到的回答
- 无。
