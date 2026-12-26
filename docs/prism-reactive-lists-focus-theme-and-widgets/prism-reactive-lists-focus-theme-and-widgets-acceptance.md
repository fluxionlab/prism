# 验收记录：prism-reactive-lists-focus-theme-and-widgets

## 未闭合缺陷

无开放阻塞缺陷。全任务（`M-01..M-05`）已通过终态验收。

## 根因与范围

- **本圈（`c=7`）`M-05` 与任务终态独立验收结果**：
  - **设计差异核对**：`diff approved-d1` 仅含状态头、风险 `R-03`/`R-04` 退休与 `M-01..M-05` 里程碑状态推进，零越界自治改动。
  - **代码与合入边界核对（`7f624212..origin/main` 及 `a65886d..7116e8e`）**：
    - `M-05` 增量改动（`a65886d..7116e8e`，6 文件 +541 行）仅新增 `scripts/invalidate-stale-native-stubs.sh` 并接入 `scripts/{ci,test-native-hosts,build-macos-app,build-windows-app,verify-clean-clone}.sh`。
    - `origin/main` 为 `83b47a9a8bb78dac2ab85ec427b35b2a5359c0d2`（PR #22 `https://github.com/fluxionlab/prism/pull/22` `--merge` 合入，`mergedAt: 2026-12-26T08:12:06Z`），包含分支检查点 `7116e8e6e74b7a7699665c0e73982016ed3e183c` 且 `git diff 7116e8e origin/main` 为 0 行（树内容完全一致）。
    - 全任务差异（`7f624212..origin/main`）零私有主目录路径（`ZERO_PRIVATE_PATHS_OK`）、零触碰 `src/spine_native/`/`platforms/`/`.deps/`（`ZERO_SPINE_PLATFORMS_DEPS_CHANGES_OK`）、根包 `src/pkg.generated.mbti` 0 改动、`src/focus/moon.pkg` 仅依赖 `@delta`/`@locus`、`docs/prism-reactive-lists-focus-theme-and-widgets/` 未混入 `origin/main`（`NO_PROCESS_DOCS_IN_PR_OK`）。
  - **GitHub Actions 三平台 PR CI 独立复核（Workflow Run `51917513110`，`headSha=7116e8e6e74b7a7699665c0e73982016ed3e183c`，详见 `evidence/cycle-7/accept_ci_audit.log`）**：
    - `check (ubuntu-latest)`（Job `160522016360`）：`SUCCESS` — `DOCS_CHECK_PASS docs=4 links=81 scanned_files=186 root_pub=1 app_leaks=0`、`RC_CLEANUP_SELF_TEST_PASS 24/24`、`RC_CLEANUP_PASS files=42 audited_structs=35 closure_enums=2 violations=0 unknown=0`、`NATIVE_STUB_INVALIDATION_SELF_TEST_PASS cases=7`（`hash=78fd367cfd48 headers=20`）、`native 336/336` + `js 330/330` + `wasm-gc 330/330`（含三后端 `ENDURANCE_200_ISO_PASS`）、`moonbit_init=1 exported=57/57`、`C11_ROUNDTRIP_PASS tests=51`、`WINDOWS_STATIC_OK`、`EXTERNAL_APP_INTEGRATION_PASS os=Linux 57/57 + 60/60`。
    - `check (windows-latest)`（Job `160521964403`）：`SUCCESS` — 同上三后端与静态门禁全绿（`hash=78fd367cfd48 headers=20` 跨平台一致）、COFF 归档 `moonbit_init=1 exported=57/57`、`C11_ROUNDTRIP_PASS tests=51`、`WINDOWS_HOST_PASS tests=85`（零资源泄漏、`runtime_clean=1`）、`WINDOWS_DEMO_SMOKE_PASS` 双后端（DXGI + GDI）、`WINDOWS_APP_EXE_OK`（`57/57` 与 `60/60`）、`EXTERNAL_APP_WINDOWS_PASS`、`EXTERNAL_APP_INTEGRATION_PASS os=MINGW64_NT-10.0-26100`。
    - `check (macos-latest)`（Job `160521962556`）：`SUCCESS` — 同上三后端与静态门禁全绿（`hash=78fd367cfd48 headers=20`）、`moonbit_init=1 exported=57/57`、`C11_ROUNDTRIP_PASS tests=51`、`MACOS_HOST_PASS tests=107`（零资源泄漏、`ct_retain_anomalies=0`、`runtime_clean=1`）、`MACOS_DEMO_SMOKE_PASS` 双后端（Metal + CG）、`MACOS_APP_BUNDLE_OK`（`57/57` 与 `60/60`）、`EXTERNAL_APP_MACOS_PASS`、`EXTERNAL_MACOS_CUSTOM_APP_PASS`、`EXTERNAL_APP_INTEGRATION_PASS os=Darwin`。
    - 另注：合入触发的 `main` `push` Run `51920112902`（`83b47a9a`）中 `ubuntu-latest` 与 `windows-latest` 亦已 `success`（`macos-latest` 排队中）。
  - **`origin/main`（`83b47a9a8bb78dac2ab85ec427b35b2a5359c0d2`）独立干净克隆全量复验（详见 `evidence/cycle-7/accept_origin_main_clean_clone.log`）**：
    - `CLONED_HEAD=83b47a9a8bb78dac2ab85ec427b35b2a5359c0d2`、`CLONE_CLEAN_OK`、`FOCUS_NO_EDITOR_OK`
    - `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh`：exit 0，`native` 11 包 `336/336`、`js` 10 包 `330/330`、`wasm-gc` 10 包 `330/330`（含 `ENDURANCE_200_ISO_PASS`）、`moonbit_init=1 exported=57/57`、`C11_ROUNDTRIP_PASS tests=51`、`MACOS_HOST_PASS tests=107`、`MACOS_DEMO_SMOKE_PASS` 双模式、`WINDOWS_STATIC_OK`、`EXTERNAL_APP_INTEGRATION_PASS os=Darwin 57/57 + 60/60`。
    - 独立复跑 `check-docs.sh`（`docs=4 links=81 scanned_files=186 root_pub=1 app_leaks=0`）、`check-rc-cleanup.sh --self-test`（`24/24`）、`check-rc-cleanup.sh`（`files=42 audited_structs=35 closure_enums=2 violations=0 unknown=0`）、`invalidate-stale-native-stubs.sh --self-test`（`cases=7 temp_cleaned=1`）、`test-external-app.sh`（exit 0）与 `verify-clean-clone.sh`（`CLEAN_CLONE_VERIFY_PASS moonbit_init=1 exported=57/57 c11=pass macos=pass`）。
    - 四只读上游 `.deps/{delta,layout,locus,headless}` 全 `dirty=0` 且 SHA 与基线完全一致。
  - **独立真实构建对抗探针（`evidence/cycle-7/accept_adversarial_stub_probe.log`，`ADVERSARIAL_STUB_PROBE_ALL_PASS`）**：
    - 在 `ci.sh` 产出的真实 `_build/native/{debug/{build,test},release/build}/fluxionlab/prism/spine_native/spine_stub.o`（3 个真实对象文件）上实测：
      - 头文件未变更：`NATIVE_STUB_CACHE_KEEP hash=78fd367cfd48 headers=20 removed=0`，3 个真实 `spine_stub.o` 全部保留；
      - 修改 `src/spine_native/spine_abi.h`：`NATIVE_STUB_CACHE_INVALIDATED removed=3`，3 个真实 `spine_stub.o` 全部精准清除，同时 78 个 `runtime-*.o` 与 29 个 `__moonbit_link_core__/*.o` 完好无损；
      - 重跑 `moon build --target native --release ./src/spine_native` 实证触发重编译生成新 `spine_stub.o`；
      - 隐藏 `node`（纯 POSIX shell 回退路径 `shasum -a 256`）并修改 `platforms/shared/prism_wire.h`：实证精准清除重建出的 `spine_stub.o`（`removed=1`），随后以 `node` 路径运行确认 `NATIVE_STUB_CACHE_KEEP removed=0`（shell 与 node SHA-256 100% 字节级一致）；还原头文件后恢复原哈希 `78fd367cfd48`。
  - **核心目标、编号要求、契约与风险终态核验**：
    - `C-01`（`REQ-01`/`REQ-02`）、`C-02`（`REQ-03`/`REQ-04`）、`C-03`（`REQ-05`/`REQ-06`/`REQ-07`）全部 A 类与 B 类标准在 `origin/main` 干净克隆与三平台 CI 全量通过，残余 `0`、`unknown=0`。
    - 风险 `R-05` 正式退休（`risks: 4/5 -> 5/5`）；里程碑 `M-05` 晋升 `已完成`（`milestones: 4/5 -> 5/5`）；任务进入终态 `已完成`。

## 下一步要达成的结果

无后续实现步。任务已满足全部核心目标、编号要求与验收契约，状态头已更新为 `status: 已完成`，移交主 agent 按「运行记录」与任务特定说明第 3–4 条补充终态总结、提交落盘 `docs/prism-reactive-lists-focus-theme-and-widgets/`、同步推送 `main` 并触发队列接力。

## 门禁

- **当前应红**：无（全部门禁已绿）。
- **完成应绿（已于 `origin/main` `83b47a9a8bb78dac2ab85ec427b35b2a5359c0d2` 干净克隆与 PR #22 三平台 CI Run `51917513110` 全部独立验证通过）**：
  - `bash scripts/invalidate-stale-native-stubs.sh --self-test` & 真实构建正反/shell-node 一致性探针
  - `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh`
  - `bash scripts/check-docs.sh`
  - `bash scripts/check-rc-cleanup.sh --self-test && bash scripts/check-rc-cleanup.sh`
  - `bash scripts/test-external-app.sh`
  - `bash scripts/verify-clean-clone.sh`
  - GitHub Actions 三平台 CI（`ubuntu-latest` / `macos-latest` / `windows-latest` 全绿）及 `--merge` 合入 `origin/main`
- **不得退化**：全仓 `native` 11 包（`336/336`）与 `js`/`wasm-gc` 10 同构包（`330/330`）、`ENDURANCE_200_ISO_PASS`、`src/focus/moon.pkg` 无 `@editor`、`root_pub=1`、`app_leaks=0`、`RC_CLEANUP_PASS violations=0 unknown=0`、`moonbit_init=1 exported=57/57`、`.deps/*` 只读洁净。

## 工作者提案

（任务已终态 `已完成`，无待执行下一步。）
