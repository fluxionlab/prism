# 验收记录：prism-lifecycle-drain-subtree-shortcuts-and-host-polish

## 未闭合缺陷

无（第 7 圈终审验收已在 `origin/main` 合入提交 `6cdc424ca628ef7ef6749467f26ecf4ad6433037` 的独立干净克隆上完成全部发布门禁与自定义根端到端复验，并实时通过 `gh` 核验 PR `#25` 合入状态与三平台 GitHub Actions Run `52284649045` 实测日志；全部 3 条核心目标、3 份验收契约 `C-01`–`C-03`、7 条编号要求、4 项风险 `R-01`–`R-04` 与 4 个里程碑 `M-01`–`M-04` 全部达成，任务终态判定为 **`已完成`**）。

## 根因与范围

- **设计差异核对**：执行 `node prompt/skill/cycle.mjs docs/prism-lifecycle-drain-subtree-shortcuts-and-host-polish diff approved-d0`（确认 `approved-d0` 为最新放行快照），差异仅含常规里程碑与风险状态推进（`M-01`–`M-03` 标 `已完成`、`R-02`–`R-04` 标 `已退休`，本圈将 `M-04` 标 `已完成`），未触及固定约束 6 的冻结项，未调序跳过或抹除上一圈 `acceptance.md` 的必达条件与门禁。
- **Git 主干与 PR `#25` 独立实时核验**：
  - `git fetch origin --prune` 后确认 `origin/main == 6cdc424ca628ef7ef6749467f26ecf4ad6433037`（`Merge: fe7a745 a1307fd`，合并 PR `#25`），`git merge-base --is-ancestor a1307fd26855c6a8a3ffd1003305eac0b9035be5 origin/main` 退出码 `0`。
  - `git ls-tree -r --name-only origin/main | grep prism-lifecycle-drain` 为空（`NO_PROCESS_DOCS_IN_ORIGIN_MAIN_OK`），确认工作区流程文件未泄漏进 PR `#25` 或 `origin/main`。
  - `gh pr view 25` 实时确认：`state: MERGED`、`isDraft: false`、`baseRefName: main`、`headRefOid: a1307fd26855c6a8a3ffd1003305eac0b9035be5`、`mergeCommit.oid: 6cdc424ca628ef7ef6749467f26ecf4ad6433037`、`mergedAt: 2026-12-28T11:33:04Z`。
- **三平台 GitHub Actions CI 运行记录实时独立审计（Run `52284649045`，`headSha == a1307fd26855c6a8a3ffd1003305eac0b9035be5`）**：
  - 证据位置：`docs/prism-lifecycle-drain-subtree-shortcuts-and-host-polish/evidence/cycle-7/verifier-ci-live-audit.log`
  - `check (ubuntu-latest)`（Job `161693038085`）：`conclusion: success`；`DOCS_CHECK_PASS docs=5 links=86 canonical_urls=7 scanned_files=195 root_pub=1 app_leaks=0`、`RC_CLEANUP_SELF_TEST_PASS cases=24`、`RC_CLEANUP_PASS files=42 audited_structs=35 closure_enums=2 violations=0 unknown=0`、`native 357/357`、`js 351/351`、`wasm-gc 351/351`、`Archive symbol audit OK: moonbit_init=1 exported=59/59`、`C11_ROUNDTRIP_PASS tests=54`（含 `m01_1_run_once_first_frame_lifecycle_drain`，全资源归零）、`WINDOWS_STATIC_OK`、`EXTERNAL_APP_INTEGRATION_PASS os=Linux moonbit_init=1 exported=59/59 extra_exports=moonbit_init=1 exported=62/62`、`All prism CI gates passed.`。
  - `check (macos-latest)`（Job `161693037499`）：`conclusion: success`；`DOCS_CHECK_PASS docs=5 links=86 canonical_urls=7`、`RC_CLEANUP_PASS violations=0 unknown=0`、`357/357` + `351/351` + `351/351`、`C11_ROUNDTRIP_PASS tests=54`、`MACOS_HOST_PASS tests=119`（含 `m01_1_macos_run_once_first_frame_lifecycle_two_phase_drain` 与 `m03_1_macos_sandwich_mouse_moved_dedup_and_native_slot_cursor_preservation`，`ct_live=0`、`ct_retain_anomalies=0`、`image_live=0`、`video_*_live=0`、`runtime_clean=1`）、`MACOS_DEMO_SMOKE_PASS` ×4、`WINDOWS_STATIC_OK`、`EXTERNAL_APP_INTEGRATION_PASS os=Darwin`、`All prism CI gates passed.`。
  - `check (windows-latest)`（Job `161693038172`）：`conclusion: success`；`DOCS_CHECK_PASS docs=5 links=86 canonical_urls=7`、`RC_CLEANUP_PASS violations=0 unknown=0`、`357/357` + `351/351` + `351/351`、`C11_ROUNDTRIP_PASS tests=54`、`WINDOWS_HOST_PASS tests=88`（含 `m01_1_windows_run_once_first_frame_lifecycle_and_title_close` 与 `m01_1_windows_readonly_and_non_editor_himc_disassociate`，`hmenu_live=0`/`haccel_live=0`/`drop_target_live=0`/`uia_live=0`/`dw_live=0`/`image_live=0`/`solid_brush_live=0`/`swapchain_live=0`/`runtime_clean=1`）、`WINDOWS_DEMO_SMOKE_PASS` ×4、`EXTERNAL_APP_INTEGRATION_PASS os=MINGW64_NT-10.0-26100`、`All prism CI gates passed.`。
- **`origin/main`（`6cdc424ca628ef7ef6749467f26ecf4ad6433037`）独立干净克隆全量终审核验**：
  - 证据位置：`docs/prism-lifecycle-drain-subtree-shortcuts-and-host-polish/evidence/cycle-7/verifier-origin-main-clean-clone.log`
  - 独立干净克隆检出 `CLONE_HEAD=6cdc424ca628ef7ef6749467f26ecf4ad6433037`、`CLONE_STATUS=0`、`README_SYMLINK_IDENTICAL_OK`、`FMT_ALL_OK`、`MBTI_ZERO_DRIFT_OK`、`NO_UNTRACKED_MBTI_OK`。
  - 在干净克隆上完整执行 `bash scripts/verify-clean-clone.sh`（内置隔离复跑 `ensure-deps.sh`、`check-docs.sh`、`check-rc-cleanup.sh --self-test`、`check-rc-cleanup.sh`、`ci.sh`（含三后端 `--deny-warn` 检查与测试、C11 54 项、macOS 119 项 + 2 项 Demo 烟测、`WINDOWS_STATIC_OK`、`test-external-app.sh`）、自定义业务根替换与发布符号审计、C11/macOS 自定义根真窗点击像素回读零泄漏关闭）：退出码 `0`（耗时 3m18s），输出 `DOCS_CHECK_PASS docs=5 links=86 canonical_urls=7 scanned_files=195 root_pub=1 app_leaks=0`、`RC_CLEANUP_PASS files=42 audited_structs=35 closure_enums=2 violations=0 unknown=0`、`native 357/357`、`js 351/351`、`wasm-gc 351/351`、`Archive symbol audit OK: moonbit_init=1 exported=59/59`、`C11_ROUNDTRIP_PASS tests=54`、`MACOS_HOST_PASS tests=119`、`EXTERNAL_APP_INTEGRATION_PASS os=Darwin`、`CUSTOM_ROOT_C11_PASS`、`CUSTOM_ROOT_MACOS_PASS changed_pixels=13784 runtime_clean=1`、`CLEAN_CLONE_VERIFY_PASS moonbit_init=1 exported=59/59 c11=pass macos=pass`、`VERIFIER_ORIGIN_MAIN_CLEAN_CLONE_ALL_OK`。
  - 主工作区与干净克隆中四个只读上游（`.deps/{delta,layout,locus,headless}`）`git status --porcelain` 全部为 `dirty=0`。
- **全量最终 diff 对抗审查（`fe7a7459dfec7d190f33c1edecb0edc49c71938b..origin/main`，35 files changed, +6091/-289）**：
  - 零机器私有路径（`NO_PRIVATE_PATHS_OK`）、零下游业务词汇、根包 `src/pkg.generated.mbti` 严格保持极简 `pub fn version() -> String`（`root_pub=1`）、`src/app/pkg.generated.mbti` 零内部桩泄漏（`app_leaks=0`）。
  - 全部 `.mbti` 变更均为 100% 向后兼容的增量方法或可选默认参数，`ShortcutScope` 严格保持原有 3 变体不变（`Node`/`Trap`/`Global` + `ShortcutScope::subtree` 构造器），全部核心目标 1–3 与编号要求 1–7 逐条兑现无残余。

## 下一步要达成的结果

无（任务终态已判定为 **`已完成`**；由主 agent 按任务协议补充 `retro.md` 终态总结、向用户报告、提交并同步流程文档至 `main` 后执行队列接力）。

## 门禁

- **当前应红**：无。
- **全部完成且已绿（`origin/main` `6cdc424ca628ef7ef6749467f26ecf4ad6433037` 独立干净克隆 + PR `#25` Run `52284649045` 三平台实测）**：
  - `moon fmt --check ./src README.mbt.md src/guide.mbt.md`
  - `bash scripts/update-mbti.sh && git diff --exit-code`
  - `bash scripts/check-docs.sh`（`docs=5 links=86 canonical_urls=7 root_pub=1 app_leaks=0`）
  - `bash scripts/check-rc-cleanup.sh --self-test && bash scripts/check-rc-cleanup.sh`（`cases=24`、`violations=0 unknown=0`）
  - `bash scripts/ci.sh`（`native 357/357`、`js 351/351`、`wasm-gc 351/351`、`moonbit_init=1 exported=59/59`、`C11 tests=54`、`macOS tests=119`、`WINDOWS_STATIC_OK`、`EXTERNAL_APP_INTEGRATION_PASS`）
  - `bash scripts/test-external-app.sh`
  - `bash scripts/verify-clean-clone.sh`（`CLEAN_CLONE_VERIFY_PASS moonbit_init=1 exported=59/59 c11=pass macos=pass`）
  - GitHub Actions 三平台 CI（`ubuntu-latest` Job `161693038085`、`macos-latest` Job `161693037499`、`windows-latest` Job `161693038172` 全 `SUCCESS`，`WINDOWS_HOST_PASS tests=88`、`WINDOWS_DEMO_SMOKE_PASS` ×4）
  - 四只读上游（`.deps/{delta,layout,locus,headless}`）零污染
- **不得退化**：上述全部门禁及 0 泄漏/0 告警/0 死链/0 私有路径不变量。

## 工作者提案

（任务已完成，无后续工作者提案。）
