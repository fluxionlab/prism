# 验收记录：`prism-perceus-array-retention-and-rc-gate-v2`

> 每圈覆盖，保留四个常设段落；末尾保留「工作者提案」段供下一步工作者填写。

## 未闭合缺陷

无（`cycle 5` 在 `origin/main` 合并提交 `c838133734d0ba9b05d5d03760db394139a1c1a6` 的独立干净克隆与 GitHub Actions 实时运行记录上完成 `M-04` 及全任务最终核验，0 项阻塞或非阻塞缺陷；`M-04` 标为 `已完成`，`milestones` 更新为 `4/4`；风险 `R-04` 标为 `已退休`，`risks` 更新为 `4/4`；进度量 `m04-steps-remaining(down)` 记为 `0`；全部核心目标 1–3、编号要求 1–5、契约 `C-01..C-03` 与三平台 CI 全部满足，状态头置为 `status: 已完成`）。

## 根因与范围

- **逃逸证明与类别**：无（本圈及全任务未检出未闭合实现缺陷或验证缺口）。
- **设计差异核对**：`diff approved-d0` 仅含状态头推进、`R-01` / `R-03` 退休记录与里程碑状态推进（`M-01..M-03 已完成`、`M-04 待审`），未越过固定约束 6 任何冻结项，未调序跳过或抹除上一圈 `acceptance.md` 的任何必达条件与门禁。
- **PR `#29` 合入与三平台 GitHub Actions CI 独立核验（`evidence/cycle-5/verifier-ci-runs.log`）**：
  - 实时 `gh pr view 29` 与 `gh pr checks 29` 确认：PR `https://github.com/fluxionlab/prism/pull/29` 状态为 `MERGED`（`mergedAt: 2027-01-01T16:22:52Z`），`headRefOid: b7474b364431fa7e2bc3d0da8dca902f7ffdf66b`，`mergeCommit: c838133734d0ba9b05d5d03760db394139a1c1a6`，且 `git merge-base --is-ancestor b7474b3 origin/main` 成立、`origin/main` 精确等于 `c838133734d0ba9b05d5d03760db394139a1c1a6`。
  - 逐平台核查运行 `53162152076` 真实作业日志（0 cancelled / 0 failing / 3 successful / 0 skipped）：
    - **`ubuntu-latest`（job `164631001690`，`SUCCESS`，`4m5s`）**：`DOCS_CHECK_PASS docs=5 links=86 canonical_urls=7 scanned_files=205 root_pub=1 app_leaks=0`、`RC_CLEANUP_SELF_TEST_PASS cases=30 negative_rejected=22 positive_passed=8`、`RC_CLEANUP_PASS files=42 audited_structs=38 closure_enums=2 violations=0 unknown=0`、`native 393/393` / `js 387/387` / `wasm-gc 387/387`（三端均含 `PERCEUS_MULTIWINDOW_120_ISO_PASS`）、`moonbit_init=1 exported=59/59`、`EDITOR_RSS_STEADY_STATE_C11_PASS warmup=20 segments=4x40 total_rounds=160 shaped=3600/3600 rss_mib=[base:22.15,s1:22.15,s2:22.15,s3:22.15,s4:22.15] total_delta_mib=0.00 monotonic_ramp_4=0`、`C11_ROUNDTRIP_PASS tests=55`、`WINDOWS_STATIC_OK`、`EXTERNAL_APP_INTEGRATION_PASS os=Linux moonbit_init=1 exported=59/59 extra_exports=moonbit_init=1 exported=62/62`。
    - **`windows-latest`（job `164631003186`，`SUCCESS`，`8m3s`）**：同上文档、RC v2 门禁与三后端单测全绿；`Windows COFF archive symbol audit OK: moonbit_init=1 exported=59/59`；MSVC `-std:c11 -W4 -WX` 编译运行 `EDITOR_RSS_STEADY_STATE_C11_PASS ... rss_mib=[base:22.87,s1:22.87,s2:22.87,s3:22.87,s4:22.87] total_delta_mib=0.00 monotonic_ramp_4=0`、`C11_ROUNDTRIP_PASS tests=55`；`WINDOWS_HOST_PASS tests=91`、`WINDOWS_DEMO_SMOKE_PASS`（DXGI + GDI 双烟测）、`EXTERNAL_APP_INTEGRATION_PASS os=MINGW64_NT-10.0-26100 moonbit_init=1 exported=59/59 extra_exports=moonbit_init=1 exported=62/62`。
    - **`macos-latest`（job `164631000575`，`SUCCESS`，`9m52s`）**：同上文档、RC v2 门禁与三后端单测全绿；`moonbit_init=1 exported=59/59`；`EDITOR_RSS_STEADY_STATE_C11_PASS ... total_delta_mib=0.00`、`C11_ROUNDTRIP_PASS tests=55`；`EDITOR_RSS_STEADY_STATE_MACOS_PASS warmup=20 segments=4x40 total_rounds=160 ct_shaped=3600/3600 rss_mib=[base:281.33,s1:281.36,s2:281.38,s3:281.34,s4:281.41] seg_delta_mib=[0.03,0.02,-0.03,0.06] total_delta_mib=0.08 monotonic_ramp_4=0`、`MACOS_HOST_PASS tests=126`、`MACOS_DEMO_SMOKE_PASS`（Metal + CG 双烟测）、`WINDOWS_STATIC_OK`、`EXTERNAL_APP_INTEGRATION_PASS os=Darwin moonbit_init=1 exported=59/59 extra_exports=moonbit_init=1 exported=62/62`。
  - 另核查合入后 `main` push 触发的 run `53165354266`：`ubuntu-latest` 与 `windows-latest` 已 `success`（`macos-latest` 排队中）。
- **对抗性范围、向后兼容与框架纯粹性核查（`4f683dc..origin/main`）**：
  - `origin/main` 共合入 29 文件变更（`+3434 / -177`），未包含 `docs/prism-perceus-array-retention-and-rc-gate-v2/` 流程目录；
  - `.mbti` 相对基线仅精确新增 3 项向后兼容 API：`A11yTree::scene_node`、`ButtonBuilder::clip`、`ButtonBuilder::label_style`；根包 `src/pkg.generated.mbti` 仍仅暴露 `pub fn version() -> String`；`src/spine_native/` 零改动（`59/59` `#export_name` 与 C-ABI 布局 100% 不变）；
  - `scripts/check-rc-cleanup.sh` 核心审计逻辑零硬编码结构体白名单；全量 diff 无私密主目录路径、无特定下游产品名。
- **`origin/main` 独立干净克隆全量五道门禁实测（`evidence/cycle-5/verifier-origin-main-clean-clone.log`）**：
  - 在隔离目录 `/tmp/prism-verifier-c5-85111` 检出 `origin/main`（`c838133734d0ba9b05d5d03760db394139a1c1a6`）执行全部门禁，总耗时 `8m29s`，退出码 `0`：
    - `bash scripts/ensure-deps.sh` 对齐 4 个上游精确匹配 `.github/workflows/ci.yml`（`delta=dec716c9eaa484440bccf9867e02e0cef50c898e`、`headless=8efb817aed10ddbfd89774b3b1314c1ad2e34e26`、`layout=4639a577273d97fd9635fa73a875f631819d268f`、`locus=d160a940a47f9b01c1176d46c8dadd35060de174`），测前测后均 `dirty=0`；
    - `moon fmt --check ./src README.mbt.md src/guide.mbt.md` 与 `bash scripts/update-mbti.sh` 零漂移通过；
    - `bash scripts/check-docs.sh`：`DOCS_CHECK_PASS docs=5 links=86 canonical_urls=7 scanned_files=205 root_pub=1 app_leaks=0`；
    - `bash scripts/check-rc-cleanup.sh --self-test && bash scripts/check-rc-cleanup.sh`：`RC_CLEANUP_SELF_TEST_PASS cases=30 negative_rejected=22 positive_passed=8 temp_cleaned=1`、`RC_CLEANUP_PASS files=42 audited_structs=38 closure_enums=2 violations=0 unknown=0`；
    - `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh`：`native` `393/393`、`js` `387/387`、`wasm-gc` `387/387`（均含 `PERCEUS_MULTIWINDOW_120_ISO_PASS`）、`moonbit_init=1 exported=59/59`、C11 160 轮 `EDITOR_RSS_STEADY_STATE_C11_PASS total_delta_mib=0.00 monotonic_ramp_4=0`、`C11_ROUNDTRIP_PASS tests=55`、macOS 160 轮 `EDITOR_RSS_STEADY_STATE_MACOS_PASS rss_mib=[base:259.97,s1:259.98,s2:260.00,s3:259.89,s4:259.91] total_delta_mib=-0.06 monotonic_ramp_4=0`、`MACOS_HOST_PASS tests=126`、`WINDOWS_STATIC_OK`、`EXTERNAL_APP_INTEGRATION_PASS os=Darwin moonbit_init=1 exported=59/59 extra_exports=moonbit_init=1 exported=62/62`；
    - `bash scripts/test-external-app.sh`：`EXTERNAL_APP_INTEGRATION_PASS os=Darwin moonbit_init=1 exported=59/59 extra_exports=moonbit_init=1 exported=62/62`；
    - `PRISM_C11=required PRISM_MACOS=required bash scripts/verify-clean-clone.sh`：内层二次干净克隆 C11 `total_delta_mib=0.00`、macOS `total_delta_mib=0.16`、`CLEAN_CLONE_VERIFY_PASS moonbit_init=1 exported=59/59 c11=pass macos=pass`。

## 下一步要达成的结果

- **任务状态**：**已完成**（全部里程碑 `M-01..M-04` 为 `已完成`，全部风险 `R-01..R-04` 为 `已退休`，全部契约 `C-01..C-03` 与核心目标 1–3 在 `origin/main` 上独立核验通过）。
- **无后续实现步**：请主 agent 按任务文件「运行记录」与「队列接力条款」补充终态总结、提交 `docs/prism-perceus-array-retention-and-rc-gate-v2/` 终态记录、合并推送 `main` 并启动队列接力会话。

## 门禁

- **当前应红**：无（全部门禁已在 `origin/main` 合并提交 `c838133734d0ba9b05d5d03760db394139a1c1a6` 与三平台 PR CI 全绿通过）。
- **完成应绿（均已实测通过）**：
  - `bash scripts/ensure-deps.sh`（4 上游精确对齐 `ci.yml` 且 `dirty=0`）
  - `moon fmt --check ./src README.mbt.md src/guide.mbt.md` 与 `bash scripts/update-mbti.sh`（零漂移）
  - `bash scripts/check-docs.sh`（`DOCS_CHECK_PASS docs=5 links=86 canonical_urls=7 scanned_files=205 root_pub=1 app_leaks=0`）
  - `bash scripts/check-rc-cleanup.sh --self-test && bash scripts/check-rc-cleanup.sh`（`cases=30`、`files=42 audited_structs=38 violations=0 unknown=0`）
  - `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh`（`native 393/393`、`js 387/387`、`wasm-gc 387/387`、C11 160 轮 `0.00 MiB`、macOS 160 轮 `-0.06 MiB`、`59/59` 导出符号）
  - `bash scripts/test-external-app.sh`（`EXTERNAL_APP_INTEGRATION_PASS`）
  - `PRISM_C11=required PRISM_MACOS=required bash scripts/verify-clean-clone.sh`（`CLEAN_CLONE_VERIFY_PASS`）
  - GitHub PR `#29` 三平台 CI（`ubuntu-latest`、`macos-latest`、`windows-latest` 全 `SUCCESS`，已 `MERGED` 至 `main`）
- **不得退化**：上述全套三后端、静态 RC v2、文档门面、单一归档 `59/59` 导出符号、外部多包与三平台 CI 不变量全部满足。

## 工作者提案

（任务已终验完成，无待处理提案。）
