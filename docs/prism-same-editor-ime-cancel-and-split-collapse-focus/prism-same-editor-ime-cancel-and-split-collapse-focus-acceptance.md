# 验收记录：prism-same-editor-ime-cancel-and-split-collapse-focus

## 未闭合缺陷

无（`M-03` 及全量最终核验已于 `cycle-3` 独立复验通过，全部 3 个里程碑 `M-01`–`M-03` 均为 `已完成`、`risks: 2/2`、任务终态判定为 `已完成`）。

- **独立核验实证（`origin/main` `154b14772d293501b7b36e7b2c615a2c3ef53531` 干净克隆 + GitHub PR/CI 原始记录直查）**：
  - `git diff e552713047bb46285cd6c024a5ece93b59d5dcaf..origin/main` 为空（合并提交与三平台 CI 验证的 `headSha` 代码树完全一致），`git diff --stat 9a2109e..origin/main` 为预期 17 个文件（`+1824 / -57`），无未跟踪流程文件泄漏、`src/app/subtree_shortcut_and_box_focus_test.mbt` 零改动、零机器私有路径或下游业务词汇泄漏、`.deps/{delta,layout,locus,headless}` 零污染；
  - GitHub PR `#28`（`https://github.com/fluxionlab/prism/pull/28`）状态 `MERGED`（`mergeCommit=154b14772d293501b7b36e7b2c615a2c3ef53531`），Actions Run `52972578814` 三平台全绿：`check (ubuntu-latest)` `SUCCESS`（job `164011905679`）、`check (macos-latest)` `SUCCESS`（job `164011905498`）、`check (windows-latest)` `SUCCESS`（job `164011905264`，MSVC `-std:c++17 -W4 -WX` 零警告、`WINDOWS_HOST_PASS tests=91` 含 `[ok] req01_windows_same_editor_non_ime_cancel_and_no_misfire (sync+vsync pos=2 interleave=0 result=0 clause=0 wire=0 leaks=0)`、`runtime_clean=1`），风险 `R-02` 正式退休；
  - 在 `origin/main`（`154b14772d293501b7b36e7b2c615a2c3ef53531`）独立干净克隆上运行 `PRISM_C11=required PRISM_MACOS=required bash scripts/verify-clean-clone.sh` 退出 `0`（证据：`evidence/cycle-3/verifier-origin-main-clean-clone.log`）：`DOCS_CHECK_PASS docs=5 links=86 canonical_urls=7 scanned_files=201 root_pub=1 app_leaks=0`、`RC_CLEANUP_SELF_TEST_PASS cases=24 negative_rejected=19 positive_passed=5`、`RC_CLEANUP_PASS files=42 audited_structs=35 closure_enums=2 violations=0 unknown=0`、`native 381/381`、`js 375/375`、`wasm-gc 375/375`、`Archive symbol audit OK: moonbit_init=1 exported=59/59`、`C11_ROUNDTRIP_PASS tests=54`、`MACOS_HOST_PASS tests=125`（严格零泄漏 `runtime_clean=1`）、`WINDOWS_STATIC_OK`、`EXTERNAL_APP_INTEGRATION_PASS os=Darwin moonbit_init=1 exported=59/59 extra_exports=moonbit_init=1 exported=62/62`、`CUSTOM_ROOT_C11_PASS`、`CUSTOM_ROOT_MACOS_PASS`、`CLEAN_CLONE_VERIFY_PASS`。

## 根因与范围

无（本任务全 3 圈零实现缺陷、零验证缺口、零同因复发；`diff approved-d0` 仅含合法状态头推进，未越过固定约束 6 冻结项；核心目标 1–3、契约 `C-01`–`C-03`、编号要求 `REQ-01`–`REQ-05` 全部经独立复验成立）。

## 下一步要达成的结果

无（任务已达成终态 `已完成`，交由主 agent 按「运行记录」补充任务终止总结、落盘提交 `docs/prism-same-editor-ime-cancel-and-split-collapse-focus/` 终态记录并合入推送 `main`，随后执行队列终态接力）。

## 门禁

- **当前应红**：无。
- **已完成并全绿（`origin/main` `154b14772d293501b7b36e7b2c615a2c3ef53531` 独立干净克隆 + GitHub Actions 三平台 CI）**：
  - `PRISM_C11=required PRISM_MACOS=required bash scripts/verify-clean-clone.sh`（内置并完整执行 `ensure-deps.sh`、`check-docs.sh`、`check-rc-cleanup.sh --self-test`、`check-rc-cleanup.sh`、`ci.sh`、`test-native-hosts.sh`、`test-external-app.sh` 与自定义业务根发布归档/C11/macOS 实测）→ 退出 `0`
  - PR `#28` GitHub Actions Run `52972578814`：`check (ubuntu-latest)`、`check (macos-latest)`、`check (windows-latest)` 3/3 `SUCCESS`
  - `origin/main` 合入核验：`154b14772d293501b7b36e7b2c615a2c3ef53531` 包含全部 4 项热修且 `.deps/{delta,layout,locus,headless}` 零污染
- **不得退化**：
  - 11 包无环架构、`moonbit_init=1`、`exported=59/59`、`root_pub=1`、`app_leaks=0`、`violations=0 unknown=0`、`runtime_clean=1`、三后端与双端宿主零泄漏。

## 工作者提案

（任务已完成，无后续提案；`M-03 / Step 1` 提案已由 `cycle-3` 独立验收者复验并接受。）
