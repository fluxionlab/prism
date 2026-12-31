# 验收记录：prism-ime-blur-discard-and-cross-pane-button-focus

## 未闭合缺陷

无（全部里程碑 `M-01`、`M-02`、`M-03` 均已独立复验通过并标记为 `已完成`，全部风险 `R-01`、`R-02` 均已标记为 `已退休`，无未闭合缺陷；唯一历史实现缺陷 `DEF-C1-01` 已于 `cycle 2` 在 `9d39a9f11fcf808cbb4e91983b155ba6e14a7d7c` 闭合）。

## 根因与范围

- **`M-03` 与终态（`cycle 4` `origin/main` 独立干净克隆复验结论）**：
  - **设计差异核对**：执行 `diff approved-d0` 确认仅含状态头推进及 `M-01`/`M-02`/`M-03` 状态变更，未越过固定约束 6 的冻结项，未删改或跳过任何验收契约、编号要求与门禁。
  - **合入与树等价性核实**：Pull Request `#27`（`https://github.com/fluxionlab/prism/pull/27`）已于 `2026-12-31T06:03:39Z` 合并至 `origin/main`（合并提交 `5b29e1c541c1fb32d239e68c0c704798304ee818`）；实测 `git diff 5d97d27db17abdb357a9276a1d1d75574d2a7790..origin/main` 为 `0` 行（合入 `origin/main` 的代码树与 PR CI 实测提交完全一致），相对任务基线 `281292f080a731b0cf8fc1b339e6ecccb925a267` 净变更为 12 个文件（`+2627 / -100`），`.mbti` 公开接口差异 `0` 行（100% 向后兼容），无私有路径泄漏，`docs/prism-ime-blur-discard-and-cross-pane-button-focus/` 未混入代码 PR（`DOCS_TASK_DIR_FILES=0`）。
  - **三平台 GitHub Actions CI 独立核验（Run `52911594167`，`headSha=5d97d27db17abdb357a9276a1d1d75574d2a7790`，证据：`evidence/cycle-4/acceptor-ci-verification.log`）**：
    - `check (windows-latest)`（Job `163810106218`，`SUCCESS`，正式退休 `R-01`）：`DOCS_CHECK_PASS docs=5 links=86 canonical_urls=7 scanned_files=198 root_pub=1 app_leaks=0`、`RC_CLEANUP_SELF_TEST_PASS cases=24`、`RC_CLEANUP_PASS files=42 audited_structs=35 closure_enums=2 violations=0 unknown=0`、native `375/375` / js `369/369` / wasm-gc `369/369`、`Windows COFF archive symbol audit OK: moonbit_init=1 exported=59/59`、`C11_ROUNDTRIP_PASS tests=54`、`ENDURANCE_200_WINDOWS_PASS`、`m02_1_req05_windows_dual_keyless_editors_direct_click_ime_cancel (sync+vsync switch=1 blur=2 refocus=2 non_comp=0 leaks=0)`、`req01_windows_single_editor_panel_blank_blur_ime_cancel (sync+vsync blur=1 before_himc=OK refocus=1 residual_preedit=0 non_comp=0 leaks=0)`、`WINDOWS_HOST_PASS tests=90`（全部 `live=0`、`runtime_clean=1`）、2 项 `WINDOWS_DEMO_SMOKE_PASS`、`EXTERNAL_APP_INTEGRATION_PASS os=MINGW64_NT-10.0-26100 moonbit_init=1 exported=59/59 extra_exports=moonbit_init=1 exported=62/62`；
    - `check (macos-latest)`（Job `163810106565`，`SUCCESS`）：三后端 `375/375`、`369/369`、`369/369`、`moonbit_init=1 exported=59/59`、`C11_ROUNDTRIP_PASS tests=54`、`ENDURANCE_200_MACOS_PASS`、`VIDEO_ENDURANCE_200_PASS`、`MACOS_HOST_PASS tests=123`、2 项 `MACOS_DEMO_SMOKE_PASS`、`WINDOWS_STATIC_OK`、`EXTERNAL_APP_INTEGRATION_PASS os=Darwin`；
    - `check (ubuntu-latest)`（Job `163810106609`，`SUCCESS`）：`DOCS_CHECK_PASS`、`RC_CLEANUP_PASS`、三后端 `375/375`、`369/369`、`369/369`、`moonbit_init=1 exported=59/59`、`C11_ROUNDTRIP_PASS tests=54`、`ENDURANCE_200_C11_PASS`、`WINDOWS_STATIC_OK`、`EXTERNAL_APP_INTEGRATION_PASS os=Linux`。
  - **`origin/main` 独立干净克隆全量实测（`5b29e1c541c1fb32d239e68c0c704798304ee818`，耗时 `3m26s`，退出码 `0`，证据：`evidence/cycle-4/acceptor-origin-main-clean-clone.log`）**：
    - `FMT_CHECK_OK`（`moon fmt --check ./src README.mbt.md src/guide.mbt.md`）；
    - `scripts/verify-clean-clone.sh` 端到端全绿：`DOCS_CHECK_PASS`、`RC_CLEANUP_SELF_TEST_PASS`、`RC_CLEANUP_PASS violations=0 unknown=0`、三后端 `375/375` / `369/369` / `369/369`、`C11_ROUNDTRIP_PASS tests=54`、`ENDURANCE_200_C11_PASS`、`MACOS_HOST_PASS tests=123`（含 `m02_1_req05`、`req01_macos_single_editor_panel_blank_blur_ime_discard`、`req05_macos_empty_and_hidden_external_slot_cursor_passthrough`）、`ENDURANCE_200_MACOS_PASS`、`VIDEO_ENDURANCE_200_PASS`、双 `MACOS_DEMO_SMOKE_PASS`、`WINDOWS_STATIC_OK`、`EXTERNAL_APP_INTEGRATION_PASS os=Darwin`、`CUSTOM_ROOT_C11_PASS`、`CUSTOM_ROOT_MACOS_PASS`、`CLEAN_CLONE_VERIFY_PASS moonbit_init=1 exported=59/59 c11=pass macos=pass`；
    - 四只读上游 `.deps/{delta,layout,locus,headless}` 全部 `dirty=0`。
  - **全部核心目标与编号要求最终核对**：核心目标 1、2、3（契约 `C-01`、`C-02`、`C-03`）及 `REQ-01`–`REQ-06` 均以 `0` 残余、`0` 警告、`0` 泄漏满足完成定义；硬预算实耗 `0` 美元（上限 `0` 美元）。

## 下一步要达成的结果

- **终态**：本任务已达成全部核心目标、契约、风险退休（`2/2`）与里程碑（`3/3`），状态头已置为 `status: 已完成`、`next-step: 无（已完成）`。
- **主 agent 收尾动作**（按任务文件「运行记录」与「队列接力条款」）：补充 `retro.md` 终态总结、向用户报告、提交并合入 `docs/prism-ime-blur-discard-and-cross-pane-button-focus/` 终态记录至 `main` 后执行队列接力。

## 门禁

- **当前应红 / 未达成**：无。
- **全部完成已绿（已在 `origin/main` `5b29e1c541c1fb32d239e68c0c704798304ee818` 干净克隆与 PR `#27` Run `52911594167` 三平台 CI 全绿通过）**：
  - `moon fmt --check ./src README.mbt.md src/guide.mbt.md`
  - `bash scripts/check-docs.sh`
  - `bash scripts/check-rc-cleanup.sh --self-test && bash scripts/check-rc-cleanup.sh`
  - `bash scripts/ci.sh`
  - `bash scripts/test-external-app.sh`
  - `bash scripts/verify-clean-clone.sh`
  - GitHub Actions PR `#27` Run `52911594167`（`ubuntu-latest` / `macos-latest` / `windows-latest` 全绿）及 `origin/main` 合入核实
  - 四只读上游 `.deps/{delta,layout,locus,headless}` 零污染

## 工作者提案

（任务已终验完成，无待处理提案。）
