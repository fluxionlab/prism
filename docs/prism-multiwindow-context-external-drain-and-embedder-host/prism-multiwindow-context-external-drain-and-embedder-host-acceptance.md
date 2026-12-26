# 验收记录：prism-multiwindow-context-external-drain-and-embedder-host

## 未闭合缺陷

无未闭合阻塞缺陷（`0` 项开放）。本圈（`c=6`，`M-05.S1` 局部续验与 `origin/main` 终态复验）已独立确认 `c=5` 登记的全部 2 项阻塞缺陷均已闭合，里程碑 `M-05` 标为 `已完成`，风险 `R-06` 标为 `已退休`，全部 5 个里程碑（`M-01..M-05`）、全部 6 项风险（`R-01..R-06`）、全部 3 份验收契约（`C-01..C-03`）与全部 7 项编号要求（`REQ-01..REQ-07`）均满足终态完成定义，判定结论 **`已完成`**。

以下保留当前里程碑（`M-05`）历史缺陷卡片与闭合结论：

### DEF-01（实现缺陷 · 原阻塞 `M-05` · 已闭合）

- **现象**：`c=5` 在 `origin/main`（`85f7ffb`）上对 `test_macos_host` 连续运行 10 次时 2/10 失败于 `test_macos_host.m:16151`：`m02_drain: D4 re-enqueued inside D1 did NOT run in round 1 (actual=1 expected=0)`。
- **证据**：原复现 `evidence/cycle-5/verifier_m02_flake_repro.log`；修复提交 `0d111d110c61f70f66a7e20f11ccb89c8ebea452`（PR #24 合并提交 `042ecb46d2b41600bfdf054b11c655747b11a8ad`）；先红证据 `evidence/cycle-6/def01_red_before_fix.log`（修复前在目标断言 `m05_def01: D4 re-enqueued inside D1 MUST NOT run in same pump_once (actual=1 expected=0)` 必红退出）；独立复验 `evidence/cycle-6/verifier_origin_main_clean_clone.log` 与 `evidence/cycle-6/verifier_origin_main_macos_10x.log`（`10/10` 通过）。
- **根因机制与模块**：`异步竞态`（兼 `状态模型缺维度`）· `platforms/macos`。
- **能否在任务基线上复现**：不适用（`M-02` 新增原语）。
- **逃逸证明**：`c=2`–`c=4` 与 PR #23 单次运行时 AppKit `nextEventMatchingMask:` 恰好未在同一时刻调度到已重信号化的 `wake_source`；`c=5` 10 连跑复现 2/10 失败。
- **逃逸类别**：**B 用例不足**（原测试未投递确定性 `NSEvent` 强制经过 `NSDefaultRunLoopMode` 事件排空路径）。
- **同类普查**：核查 `platforms/macos/prism_macos_app.m` 全部 3 处 `app_drain_external_queue_once` 调用点（行 470、1504、1534）及 `app_run_loop_observer_cb` / `prism_macos_app_pump_once`：单次 `pump_once` 内所有路径统一通过 `app->pump_external_drains_accum` 限制至多执行 1 轮外部排空快照，`pump_once` 期间延后重信号化，退出 `in_pump_once = 0` 后经 `app_has_pending_external_drain(app)` 保证待排空队列重信号化供下一周期执行；`prism_macos_app_schedule_external_drain` 拒绝 `fn == NULL`，确保非空快照必有 `executed >= 1`。
- **补救与闭合验证**：修复已随 PR #24 合入 `origin/main`（`042ecb46`）；新增确定性回归 `test_m05_def01_pump_once_single_snapshot_with_pending_nsevent` 覆盖 `NSEventTypeApplicationDefined` 5 轮连测与 `pump_once(25)` 后台线程唤醒路径，验收者在 `origin/main` 干净克隆上独立验证 `verify-clean-clone.sh` + `test-native-hosts.sh` + 10 连跑 `10/10`（合计 12/12）全部 `MACOS_HOST_PASS tests=117 runtime_clean=1` 零泄漏。
- **阻塞判断与依据**：**已闭合（非阻塞）**。

### DEF-02（验证缺口 / 范围内测试缺陷 · 原阻塞 `M-05` · 已闭合）

- **现象**：`c=5` 在 `origin/main`（`85f7ffb`）干净克隆首次运行 `verify-clean-clone.sh` 时，`test_macos_host.m:16207` 失败于 `m02_drain: standalone fired pre_tick`。
- **证据**：原复现 `evidence/cycle-5/verifier_origin_main_clean_clone.log`；修复提交 `0d111d110c61f70f66a7e20f11ccb89c8ebea452`（合并至 `origin/main` `042ecb46d2b41600bfdf054b11c655747b11a8ad`）；独立复验 `evidence/cycle-6/verifier_origin_main_clean_clone.log` 与 `evidence/cycle-6/verifier_origin_main_macos_10x.log`（`10/10` 通过）。
- **根因机制与模块**：`异步竞态` · `platforms/macos`。
- **能否在任务基线上复现**：不适用（`M-02` 新增测试）。
- **逃逸证明**：`c=5` 在干净克隆首次执行 `verify-clean-clone.sh` 直接命中失败。
- **逃逸类别**：**A 验证体系缺陷**（测试裸调单/双次 `CFRunLoopRunInMode(..., true)` 易被无关系统/AppKit RunLoop 源提前截断返回）。
- **同类普查**：核查 `platforms/macos/` 全部 `CFRunLoopRunInMode` 调用点：`m02_dim3_open_window_hook`（`test_macos_host.m:15845-15852`）已改为完整 25ms `returnAfterSourceHandled=false` 有界窗口 + 8 次 15ms 兜底重试，且保持对 `nested_drain_executed_inside == 0`、`nested_deferrals_delta >= 1` 与非自旋上界 `nested_fires_delta <= 2` 的严格断言；`Part C`（`test_macos_host.m:16214-16220`）已改为 32 次有界循环等待 `pre_tick_calls` 推进并保留 `pre_tick_calls == post_tick_calls` 断言；其余 5 处 `CFRunLoopRunInMode` 均已有界或采用 `returnAfterSourceHandled=false`。
- **补救与闭合验证**：修复已随 PR #24 合入 `origin/main`（`042ecb46`）；验收者在 `origin/main` 独立干净克隆上验证 `verify-clean-clone.sh` 一次通过且 `test_macos_host` 10 连跑 `10/10` 全通过零泄漏。
- **阻塞判断与依据**：**已闭合（非阻塞）**。

## 根因与范围

- **设计差异核对（`diff approved-d0`）**：`c=6` 复核 `node prompt/skill/cycle.mjs ... diff approved-d0` 仅包含 `c=1..c=4` 验收状态更新与 `M-05` 标 `待审`，零冻结项越界，零必达条件或门禁被删减。
- **PR #24 与 GitHub Actions 三平台 CI 独立核查**：
  - `gh pr view 24` 与 `git fetch origin` 独立核实 PR #24（`https://github.com/fluxionlab/prism/pull/24`）以 `--merge` 合入 `origin/main`（合并提交 `042ecb46d2b41600bfdf054b11c655747b11a8ad`，`headRefOid = 0d111d110c61f70f66a7e20f11ccb89c8ebea452`，`mergedAt = 2026-12-26T12:08:18Z`），分支未删、worktree 未污染、且 `origin/main` 树中不含任务流程目录 `docs/prism-multiwindow-context-external-drain-and-embedder-host/`。
  - 独立拉取 Workflow Run `51944316090`（attempt `1`，`headSha = 0d111d110c61f70f66a7e20f11ccb89c8ebea452`）三平台完整作业日志（证据：`evidence/cycle-6/verifier_ci_run_51944316090_logs.log`）：
    - `check (ubuntu-latest)`（job `160601746902`）：`success`（`4m36s`），`DOCS_CHECK_PASS docs=4 links=85 scanned_files=189 root_pub=1 app_leaks=0`、`RC_CLEANUP_SELF_TEST_PASS cases=24`、`RC_CLEANUP_PASS files=42 audited_structs=35 closure_enums=2 violations=0 unknown=0`、`NATIVE_STUB_INVALIDATION_SELF_TEST_PASS cases=7`、`native 341/341`、`js 335/335`、`wasm-gc 335/335`、`moonbit_init=1 exported=59/59`、`ENDURANCE_200_C11_PASS rounds=250`、`C11_ROUNDTRIP_PASS tests=53`、`WINDOWS_STATIC_OK`、`EXTERNAL_APP_INTEGRATION_PASS os=Linux moonbit_init=1 exported=59/59 extra_exports=moonbit_init=1 exported=62/62`。
    - `check (windows-latest)`（job `160601747264`）：`success`（`6m23s`），`DOCS_CHECK_PASS`、`RC_CLEANUP_PASS`、`native 341/341`、`js 335/335`、`wasm-gc 335/335`、`moonbit_init=1 exported=59/59`、`C11_ROUNDTRIP_PASS tests=53`、`ENDURANCE_200_WINDOWS_PASS rounds=200`、`m01_windows_spawn_token_raise_window_and_readonly_editor_collab`、`WINDOWS_HOST_PASS tests=86 runtime_clean=1`、双 `WINDOWS_DEMO_SMOKE_PASS`、`WINDOWS_APP_EXE_OK`（`59/59` & `62/62`）、`EXTERNAL_APP_WINDOWS_PASS`、`EXTERNAL_APP_INTEGRATION_PASS os=MINGW64_NT-10.0-26100`。
    - `check (macos-latest)`（job `160601747306`）：`success`（`10m0s`），`DOCS_CHECK_PASS`、`RC_CLEANUP_PASS`、`native 341/341`、`js 335/335`、`wasm-gc 335/335`、`moonbit_init=1 exported=59/59`、`C11_ROUNDTRIP_PASS tests=53`、`ENDURANCE_200_MACOS_PASS rounds=200`、`VIDEO_ENDURANCE_200_PASS rounds=200`、`m05_def01_pump_once_single_snapshot_with_pending_nsevent`、`MACOS_HOST_PASS tests=117 runtime_clean=1`、双 `MACOS_DEMO_SMOKE_PASS`、`WINDOWS_STATIC_OK`、`EXTERNAL_MACOS_EXTRA_CXXFLAGS_PASS`、`EXTERNAL_EMBEDDER_HOST_LIB_CLI_PASS`、`EXTERNAL_MACOS_HOST_LIB_PASS`、`EXTERNAL_APP_INTEGRATION_PASS os=Darwin`。
- **`origin/main`（`042ecb46`）独立干净克隆与 10 连跑实测复验**：
  - 独立创建隔离克隆检出 `refs/remotes/origin/main`（`CLONE_HEAD=042ecb46d2b41600bfdf054b11c655747b11a8ad`、`CLONE_CLEAN=1`、`NO_WORKFLOW_DIR=1`），零修补运行 `ensure-deps.sh`、`update-mbti.sh`（`MBTI_ZERO_DRIFT=1`）、`invalidate-stale-native-stubs.sh --self-test`（`cases=7`）、`PRISM_C11=required PRISM_MACOS=required bash scripts/verify-clean-clone.sh`（`DOCS_CHECK_PASS`、`RC_CLEANUP_PASS`、`native 341/341`、`js 335/335`、`wasm-gc 335/335`、`C11_ROUNDTRIP_PASS tests=53`、`MACOS_HOST_PASS tests=117`、`EXTERNAL_APP_INTEGRATION_PASS os=Darwin moonbit_init=1 exported=59/59 extra_exports=moonbit_init=1 exported=62/62`、`CLEAN_CLONE_VERIFY_PASS moonbit_init=1 exported=59/59 c11=pass macos=pass`）与 `test-native-hosts.sh` 全部退出码 `0`（证据：`evidence/cycle-6/verifier_origin_main_clean_clone.log`）。
  - 对 `origin/main` 编译出的 `_build/native-hosts/test_macos_host` 连续执行 **10 次**，`VERIFIER_STABILITY_10X_PASS=10/10`，每次均输出 `MACOS_HOST_PASS tests=117 runtime_clean=1`、`ct_live=0`、`image_live=0`、`video_slots_live=0`、`video_pools_live=0`、`video_buffers_live=0`、`m05_def01_pump_once_single_snapshot_with_pending_nsevent` 通过（证据：`evidence/cycle-6/verifier_origin_main_macos_10x.log`）。
- **纯度与只读上游核查**：`origin/main` 全部产品代码、脚本、权威文档及 `.github/` 零下游业务名、零机器私有绝对路径、`platforms/shared/` 与 `src/spine_native/` 零 `#include <windows.h>`，四只读上游 `.deps/{delta,layout,locus,headless}` 均 `dirty=0`。

## 下一步要达成的结果

无（全部里程碑 `M-01..M-05` 已完成，全部风险 `R-01..R-06` 已退休，全部契约 `C-01..C-03` 与编号要求 `REQ-01..REQ-07` 已在 `origin/main` `042ecb46d2b41600bfdf054b11c655747b11a8ad` 独立复验通过）。交由主 agent 按任务特定说明第 5、6 条写入终态总结、向用户报告、提交落盘 `docs/prism-multiwindow-context-external-drain-and-embedder-host/` 并合入推送 `main` 后启动队列接力会话。

## 门禁

- **当前应红**：无。
- **终态已全绿（`origin/main` `042ecb46d2b41600bfdf054b11c655747b11a8ad` 实测全部退出码 `0`）**：
  - `bash scripts/update-mbti.sh`（`MBTI_ZERO_DRIFT=1`）
  - `bash scripts/invalidate-stale-native-stubs.sh --self-test`（`cases=7`）
  - `bash scripts/check-docs.sh`（`DOCS_CHECK_PASS docs=4 links=85 scanned_files=189 root_pub=1 app_leaks=0`）
  - `bash scripts/check-rc-cleanup.sh --self-test && bash scripts/check-rc-cleanup.sh`（`cases=24`，`violations=0 unknown=0`）
  - `bash scripts/ci.sh`（含 `native 341/341`、`js 335/335`、`wasm-gc 335/335`、`C11_ROUNDTRIP_PASS tests=53`、`MACOS_HOST_PASS tests=117`、`WINDOWS_STATIC_OK`、`EXTERNAL_APP_INTEGRATION_PASS`）
  - `PRISM_C11=required PRISM_MACOS=required bash scripts/verify-clean-clone.sh`（`CLEAN_CLONE_VERIFY_PASS moonbit_init=1 exported=59/59 c11=pass macos=pass`）
  - `test_macos_host` 独立 10 连跑稳态压测（`VERIFIER_STABILITY_10X_PASS=10/10`）
  - GitHub Actions PR #24 Run `51944316090`（`ubuntu-latest`、`windows-latest`、`macos-latest` 三平台一次全绿并 `--merge` 合入 `origin/main`）
- **不得退化**：全部已验证契约 `C-01..C-03`、符号审计 `59/59`、`moonbit_init=1` 与四只读上游零污染。

## 工作者提案

（任务已终态 `已完成`，无待审提案。）
