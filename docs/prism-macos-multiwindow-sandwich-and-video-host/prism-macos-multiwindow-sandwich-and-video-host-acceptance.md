# 验收记录：prism-macos-multiwindow-sandwich-and-video-host

> 本圈验收：`c = 9`（目标步 `M-05.2` / 全任务终验，审验 `origin/main` 合并提交 `f4a8e70b15a87c34f814cf6e333be170c270d939`（PR `#17`，head `07084564ec15237a604fa5b06c85420dd8a2f1a4`），结论：**`已完成`**，`M-05` 标为 `已完成`，`R-04` 标为 `已退休`，`milestones: 5/5`，`risks: 4/4`，`current-milestone: M-05`，`remaining_steps(down): 6, 6, 6, 5, 4, 3, 2, 1, 0`）。
> 设计快照核对：`diff approved-c3` 验收前仅含 `c = 4`–`c = 8` 状态头推进字段及 `c = 5`/`c = 6` 验收者标注 `R-02`/`R-03` 已退休（设计正文零越界自治修改，未越过固定约束 6 冻结项）。

## 未闭合缺陷

当前无未闭合阻塞缺陷。本圈（`c = 9`）对 PR `#17` 三平台 CI 记录与 `origin/main`（`f4a8e70b15a87c34f814cf6e333be170c270d939`）独立临时干净克隆的全量终验均零缺陷、零编译警告通过。

## 根因与范围

- **GitHub PR `#17` 与三平台 CI 独立核验（证据：`evidence/cycle-9/acceptor-ci-run-51244041995-audit.log`）**：
  - `gh pr view 17` 核实：`state = MERGED`，`baseRefName = main`，`headRefName = prism-macos-multiwindow-sandwich-and-video-host`，`headRefOid = 07084564ec15237a604fa5b06c85420dd8a2f1a4`，`mergeCommit = f4a8e70b15a87c34f814cf6e333be170c270d939`（`parents: 8cadcb8 0708456`，非 rebase 合并，未删本地分支），`git diff --stat 0708456 origin/main` 为空，且 `origin/main` 中流程目录 `docs/prism-macos-multiwindow-sandwich-and-video-host/` 文件计数为 `0`。
  - `gh run view 51244041995` 与逐 Job 日志独立审计确认 `headSha: 07084564ec15237a604fa5b06c85420dd8a2f1a4` 三平台全部 `SUCCESS` 且 `0` 编译警告：
    - `check (ubuntu-latest)`（Job `158287146392`）：`DOCS_CHECK_PASS docs=4 links=81 scanned_files=164 root_pub=1 app_leaks=0`、`RC_CLEANUP_SELF_TEST_PASS cases=24`、`RC_CLEANUP_PASS files=40 audited_structs=29 violations=0 unknown=0`、`native 251/251`、`js 247/247`、`wasm-gc 247/247`、`ENDURANCE_200_C11_PASS rounds=250 runtime_clean=1`、`C11_ROUNDTRIP_PASS tests=49 runtime_clean=1`、`WINDOWS_STATIC_OK`、`EXTERNAL_APP_INTEGRATION_PASS os=Linux moonbit_init=1 exported=57/57 extra_exports=60/60`。
    - `check (macos-latest)`（Job `158287145945`）：`DOCS_CHECK_PASS`、`RC_CLEANUP_SELF_TEST_PASS cases=24`、`RC_CLEANUP_PASS violations=0 unknown=0`、`native 251/251`、`js 247/247`、`wasm-gc 247/247`、`C11_ROUNDTRIP_PASS tests=49`、`ENDURANCE_200_MACOS_PASS rounds=200 runtime_clean=1`、`VIDEO_ENDURANCE_200_PASS rounds=200 frames=400 pool_recreates=350 video_slots_live=0 video_pools_live=0 video_buffers_live=0 video_layers_live=0 cg_image_live=0 runtime_clean=1 rss_delta_kb=10816`、`MACOS_HOST_PASS tests=99 moonbit_init=1 active_sessions=0 active_windows=0 menu_live=0 a11y_live=0 ct_live=0 ct_retain_anomalies=0 image_live=0 video_slots_live=0 video_pools_live=0 video_buffers_live=0 runtime_clean=1`、`MACOS_DEMO_SMOKE_PASS` ×4、`WINDOWS_STATIC_OK`、`EXTERNAL_MACOS_CUSTOM_APP_PASS principal_class=AcmeCustomApplication ping=70 cxx=1 custom_main=1 extra_cflags=1 extra_ldflags=1 video_live=0 app_live=0 moonbit_init=1 runtime_clean=1`、`EXTERNAL_MACOS_BUILD_NEG_PASS cases=8`、`EXTERNAL_APP_INTEGRATION_PASS os=Darwin moonbit_init=1 exported=57/57 extra_exports=60/60`。
    - `check (windows-latest)`（Job `158287146241`）：`DOCS_CHECK_PASS`、`RC_CLEANUP_SELF_TEST_PASS cases=24`、`RC_CLEANUP_PASS violations=0 unknown=0`、`native 251/251`、`js 247/247`、`wasm-gc 247/247`、`C11_ROUNDTRIP_PASS tests=49`、`ENDURANCE_200_WINDOWS_PASS rounds=200 runtime_clean=1`、`WINDOWS_HOST_PASS tests=82 moonbit_init=1 active_sessions=0 active_windows=0 hmenu_live=0 haccel_live=0 drop_target_live=0 uia_live=0 dw_live=0 image_live=0 solid_brush_live=0 swapchain_live=0 runtime_clean=1`、`WINDOWS_DEMO_SMOKE_PASS` ×4、`EXTERNAL_APP_INTEGRATION_PASS os=MINGW64_NT-10.0-26100 moonbit_init=1 exported=57/57 extra_exports=60/60`。
- **`origin/main`（`f4a8e70b15a87c34f814cf6e333be170c270d939`）独立临时干净克隆全量终验（证据：`evidence/cycle-9/acceptor-{origin-main-setup,static-guards,check-docs,check-rc-cleanup,native-host-gate,clean-clone-ci,clean-clone-verify,summary}.log`）**：
  - `bash scripts/check-docs.sh`：退出码 `0`（`DOCS_CHECK_PASS docs=4 links=81 scanned_files=164 root_pub=1 app_leaks=0`）。
  - `bash scripts/check-rc-cleanup.sh --self-test && bash scripts/check-rc-cleanup.sh`：退出码 `0`（`RC_CLEANUP_SELF_TEST_PASS cases=24 negative_rejected=19 positive_passed=5 temp_cleaned=1`、`RC_CLEANUP_PASS files=40 audited_structs=29 closure_enums=2 violations=0 unknown=0`）。
  - `bash scripts/test-native-host-gate.sh`：退出码 `0`（`Native host gate self-tests passed.`）。
  - `bash scripts/ci.sh`：退出码 `0`，零编译警告、零 `AGX:`、零重入错误；`native 251/251`、`js 247/247`、`wasm-gc 247/247`、`ENDURANCE_200_C11_PASS`、`C11_ROUNDTRIP_PASS tests=49`、`ENDURANCE_200_MACOS_PASS`、`VIDEO_ENDURANCE_200_PASS rounds=200 frames=400 pool_recreates=350 video_slots_live=0 video_pools_live=0 video_buffers_live=0 video_layers_live=0 cg_image_live=0 runtime_clean=1 rss_delta_kb=13200`、`MACOS_HOST_PASS tests=99 moonbit_init=1 bytes_rc=8475/8475 active_sessions=0 active_windows=0 menu_live=0 a11y_live=0 ct_live=0 ct_retain_anomalies=0 image_live=0 video_slots_live=0 video_pools_live=0 video_buffers_live=0 runtime_clean=1`、`MACOS_DEMO_SMOKE_PASS` ×4、`WINDOWS_STATIC_OK`、`EXTERNAL_MACOS_CUSTOM_APP_PASS`、`EXTERNAL_MACOS_BUILD_NEG_PASS cases=8`、`EXTERNAL_APP_INTEGRATION_PASS os=Darwin moonbit_init=1 exported=57/57 extra_exports=60/60`。
  - `bash scripts/verify-clean-clone.sh`：退出码 `0`（`CLEAN_CLONE_VERIFY_PASS moonbit_init=1 exported=57/57 c11=pass macos=pass`，`VIDEO_ENDURANCE_200_PASS ... rss_delta_kb=13040`，`MACOS_HOST_PASS tests=99`，`EXTERNAL_MACOS_CUSTOM_APP_PASS`，`EXTERNAL_MACOS_BUILD_NEG_PASS cases=8`）。
  - 静态与结构不变量终验（`evidence/cycle-9/acceptor-static-guards.log`、`acceptor-summary.log`）：`moon.mod` 仅 4 个自有只读上游无第三方依赖；`EXPORT_NAME_COUNT=57`；`FORBIDDEN_APPKIT_HITS=0`；`COREMEDIA_HITS=0`；4 处 macOS 脚本（`build-macos-app.sh`、`test-native-hosts.sh`、`test-external-app.sh`、`verify-clean-clone.sh`）全部包含 `prism_macos_video.m`、`prism_macos_app.m`、`CoreVideo`、`AVFoundation`、`IOSurface`；`README.mbt.md` 与 `src/README.mbt.md` 字节级一致（`README_DIFF_BYTES=0`）；`/bin/bash -n`（macOS bash 3.2）语法全通过；四只读上游 `.deps/{delta,layout,locus,headless}` 终态均 `dirty=0` 且 SHA 与基线一致（`delta=7a803b7`、`layout=4639a57`、`locus=d160a94`、`headless=c0b970a`）；独立临时克隆清理完毕。
- **核心目标 1–3、REQ-01..REQ-06 与契约 1–3 终验闭合**：全部 3 条核心目标、6 项编号要求、3 份验收契约（残余 `0`）、4 项风险（`R-01..R-04` 已退休）与 5 个里程碑（`M-01..M-05` 已完成）全部通过实证终验。
- **逃逸与复发结论**：本圈零新增缺陷，无复发。

## 下一步要达成的结果

- **任务状态**：**`已完成`**（`milestones: 5/5`，`risks: 4/4`，`remaining_steps(down): 0`）。
- **后续主 agent 终态动作**：按 Task「运行记录」补充任务终止总结并向用户报告；按任务特定说明第 1、2 条将 `docs/prism-macos-multiwindow-sandwich-and-video-host/` 终态记录提交并合入推送 `main`，随后启动队列接力新会话。

## 门禁

- **当前应红**：无（任务已达终态 `已完成`）。
- **完成应绿（全部实证通过）**：
  - GitHub Actions PR `#17` Run `51244041995`：`check (ubuntu-latest)`、`check (macos-latest)`、`check (windows-latest)` 全部 `SUCCESS`，零编译警告；PR `#17` `state=MERGED`（`origin/main = f4a8e70b15a87c34f814cf6e333be170c270d939`）。
  - `origin/main` 独立临时干净克隆：`bash scripts/check-docs.sh`、`bash scripts/check-rc-cleanup.sh --self-test && bash scripts/check-rc-cleanup.sh`、`bash scripts/test-native-host-gate.sh`、`bash scripts/ci.sh`（内置 `scripts/test-external-app.sh`）与 `bash scripts/verify-clean-clone.sh` 全部退出码 `0`。
- **不得退化（全部守住）**：`native 251/251`、`js 247/247`、`wasm-gc 247/247`、`C11_ROUNDTRIP_PASS tests=49`、`MACOS_HOST_PASS tests=99`、`WINDOWS_HOST_PASS tests=82`、`ENDURANCE_200_MACOS_PASS`、`VIDEO_ENDURANCE_200_PASS`、`ENDURANCE_200_WINDOWS_PASS`、`DOCS_CHECK_PASS root_pub=1 app_leaks=0`、`RC_CLEANUP_PASS violations=0 unknown=0`、`EXTERNAL_MACOS_CUSTOM_APP_PASS`、`EXTERNAL_MACOS_BUILD_NEG_PASS cases=8`、`EXTERNAL_APP_INTEGRATION_PASS`（三平台 `exported=57/57`、`extra_exports=60/60`、`moonbit_init=1`）、`FORBIDDEN_APPKIT_HITS=0`、`COREMEDIA_HITS=0`、四只读上游 `dirty=0`。

## 工作者提案

（任务已达终态 `已完成`，本段保留供记录结构完整。）
