# 验收记录：prism-desktop-ergonomics-timers-appearance-and-shortcuts

> 第 5 圈独立终验完成（核验 `origin/main` 合并提交：`8e49699a73af45cd4307ca2dc762ec0e34c3712d`，对应 PR `#18` 分支头 `98044a3e230998d6f1e06c02fc5af8646d29116c`；结论：`已完成`；`M-04` 标为 `已完成`，退休最终风险 `R-06`，`milestones: 4/4`，`risks: 6/6`，进度量 `remaining_steps(down)` 推进至 `0`，`cycle: 5/7`，`status: 已完成`）。

## 未闭合缺陷

无。第 5 圈独立终验在 `origin/main`（`8e49699a73af45cd4307ca2dc762ec0e34c3712d`）的干净克隆隔离环境中完整复验 `PRISM_C11=required PRISM_MACOS=required bash scripts/verify-clean-clone.sh`（覆盖 `ensure-deps.sh`、`check-docs.sh`、`check-rc-cleanup.sh --self-test && check-rc-cleanup.sh`、`ci.sh` 全 11 包 `native` `269/269`、全 10 同构包 `js` `265/265` 与 `wasm-gc` `265/265`、`test-native-hosts.sh`、`test-external-app.sh`、自定义业务根替换与 C11/macOS 实窗零泄漏复核），并独立核验 GitHub Actions Run `51366965160`（`ubuntu-latest`、`macos-latest`、`windows-latest` 三平台 100% `SUCCESS`）及 PR `#18` `MERGED` 状态，全部核心目标 1–3、编号要求 `REQ-01..REQ-07`、验收契约 `C-01..C-03`、风险 `R-01..R-06` 与里程碑 `M-01..M-04` 均零警告、零泄漏、零残余证毕。

## 根因与范围

- **设计差异核对（`diff approved-d1`）**：累计仅含既有合法局部决定 `D-07` 与各里程碑完成/风险退休/状态头推进，未越过固定约束 6 的冻结项，未调序跳过或抹除 `approved-d1` 或第 4 圈 `acceptance.md` 的任何必达条件与门禁。
- **`M-04.1` 新增修复提交对抗审查**：
  - `f10e87579d60211b38da1e5d267c222401c8a2ee`（`platforms/windows/test_windows_host.cpp`）：在 `host` 窗口仍存活于共享 `DesktopRuntime` 期间销毁并发窗口 `w2` 时，校验 `d2.is_window_strictly_clean == 1` 与 `d2.delta_clean == 0`，随后销毁最后窗口 `host` 时校验 `diag.is_window_strictly_clean == 1`、`diag.is_strictly_clean == 1` 与 `prism_bridge_runtime_is_clean() == 1`，断言语义严格准确。
  - `98044a3e230998d6f1e06c02fc5af8646d29116c`（`platforms/macos/prism_macos_host.m`、`platforms/windows/prism_windows_host.cpp`）：在双端 `*_check_smoke_exit` 与 `*_run_loop` 入口条件中，当启用光标闪烁且 `smoke_target_frames >= 3` 时对称要求 `host->stats.backing_draw_count >= 3`（否则 `>= 1`），且仍受 `smoke_timeout_timer` 兜底有界退出，与 `prism_demo_app` 断言一致，消除了启动空帧导致 Windows 外部打包 `.exe` 烟测早退的偶发问题。
- **全仓 `.mbti` 向后兼容性核验（`c7bc45e..origin/main`）**：全部 11 个包零破坏性删除或改签名（`src/app` 仅在 9 处既有构造/开窗接口末尾追加可选带默认值参数 `appearance? : WindowAppearance`；`src/` 根包仍仅导出 `version()`；`src/app/` 零线协议常量泄漏；`src/spine_native` 仍保持 `moonbit_init=1 exported=57/57`）；`git diff 98044a3 origin/main` 为空，确认 `origin/main` 与 CI 验证树完全一致。
- **`origin/main` 干净克隆独立终验实测（`8e49699a73af45cd4307ca2dc762ec0e34c3712d`）**：
  - `DOCS_CHECK_PASS docs=4 links=81 scanned_files=167 root_pub=1 app_leaks=0`
  - `RC_CLEANUP_SELF_TEST_PASS cases=24 negative_rejected=19 positive_passed=5 temp_cleaned=1` + `RC_CLEANUP_PASS files=41 audited_structs=31 closure_enums=2 violations=0 unknown=0`
  - `moon test --deny-warn`：`native` 11 包 `269/269`、`js` 10 同构包 `265/265`、`wasm-gc` 10 同构包 `265/265`（含三后端 200 轮长稳压测 `runtime_clean=true`）
  - `C11_ROUNDTRIP_PASS tests=50 moonbit_init=1 bytes_rc=9494/9494 runtime_clean=1`（含 250 轮 C11 长稳回归与 `m03_2_f04_system_appearance_wire_and_v1_v2_lifecycle_compat`）
  - `MACOS_HOST_PASS tests=102 moonbit_init=1 bytes_rc=9104/9104 ct_live=0 ct_retain_anomalies=0 image_live=0 video_slots_live=0 runtime_clean=1`（含 `m01_1_f02` 双模式、`m02_1_f03`、`m03_2_f04` 及 200 轮 macOS/视频长稳压测）、`MACOS_DEMO_SMOKE_PASS` 双模式、`WINDOWS_STATIC_OK`
  - `EXTERNAL_APP_INTEGRATION_PASS os=Darwin moonbit_init=1 exported=57/57 extra_exports=moonbit_init=1 exported=60/60`
  - 自定义根替换复核：`Symbol audit OK: moonbit_init=1 exported=57/57`、`CUSTOM_ROOT_C11_PASS ... runtime_clean=1`、`CUSTOM_ROOT_MACOS_PASS ... runtime_clean=1`、`CLEAN_CLONE_VERIFY_PASS moonbit_init=1 exported=57/57 c11=pass macos=pass`
- **GitHub Actions 三平台 CI 与 PR `#18` 核验**：
  - PR `#18`（`https://github.com/fluxionlab/prism/pull/18`）：`state=MERGED`，`headRefOid=98044a3e230998d6f1e06c02fc5af8646d29116c`，`mergeCommit=8e49699a73af45cd4307ca2dc762ec0e34c3712d`（`mergedAt=2026-12-23T15:36:44Z`）。
  - Run `51366965160`：
    - `check (ubuntu-latest)`：`SUCCESS`（`269/269`、`265/265`、`265/265`、`C11_ROUNDTRIP_PASS tests=50`、`WINDOWS_STATIC_OK`、`EXTERNAL_APP_INTEGRATION_PASS os=Linux`）；
    - `check (macos-latest)`：`SUCCESS`（`MACOS_HOST_PASS tests=102`、`MACOS_DEMO_SMOKE_PASS` 双模式、`EXTERNAL_APP_INTEGRATION_PASS os=Darwin`）；
    - `check (windows-latest)`：`SUCCESS`（MSVC `-std:c++17 -W4 -WX` 零警告、`C11_ROUNDTRIP_PASS tests=50`、`WINDOWS_HOST_PASS tests=84` 含 `m02_1_f03_windows_user_timers_debouncer_scope_unmount_and_idle_pump` 与 `m03_2_f04_windows_appearance_hot_switch_wm_settingchange_and_dedup`、`WINDOWS_DEMO_SMOKE_PASS` DXGI/GDI 双模式、`EXTERNAL_APP_WINDOWS_PASS`、`EXTERNAL_APP_INTEGRATION_PASS os=MINGW64_NT-10.0-26100`）。
  - 合并后 `main` push CI Run `51370836995`（`8e49699`）抽检时 `ubuntu-latest` 与 `windows-latest` 亦已 `success`。
- **路径卫生与只读上游核验**：分支全部代码变更及 `docs/prism-desktop-ergonomics-timers-appearance-and-shortcuts/`（含本圈新建证据）零真实机器私有绝对路径（`REAL_PRIVATE_PATHS=0`）；四只读上游 `.deps/{delta,layout,locus,headless}` 工作树均为空（零污染）。
- **独立终验证据位置**：`docs/prism-desktop-ergonomics-timers-appearance-and-shortcuts/evidence/cycle-5/acceptance-origin-main-clean-clone.txt`。

## 下一步要达成的结果

无（全部里程碑 `M-01..M-04` 已完成、全部风险 `R-01..R-06` 已退休、全部契约 `C-01..C-03` 与三平台 CI 已在 `origin/main` 上独立终验通过；交由主 agent 按「运行记录」补充任务终止总结，并按任务特定说明将 `docs/prism-desktop-ergonomics-timers-appearance-and-shortcuts/` 终态流程记录提交同步至 `origin/main`）。

## 门禁

- **已完成终验（全绿）**：
  - `origin/main`（`8e49699`）干净克隆 `PRISM_C11=required PRISM_MACOS=required bash scripts/verify-clean-clone.sh`（含 `ci.sh`、`check-docs.sh`、`check-rc-cleanup.sh --self-test && check-rc-cleanup.sh`、`test-native-hosts.sh`、`test-external-app.sh` 与自定义根替换复核）：`exit 0`
  - GitHub Actions PR `#18` Run `51366965160`（`ubuntu-latest`、`macos-latest`、`windows-latest`）：`3/3 SUCCESS`
  - `gh pr view 18 --json state,mergeCommit`：`MERGED`（`8e49699a73af45cd4307ca2dc762ec0e34c3712d`）
  - 四只读上游 `.deps/{delta,layout,locus,headless}` `git status --porcelain`：全部为空
- **主 agent 终态落盘前复核**：
  - `bash scripts/check-docs.sh`（确认终态流程记录零私有路径、零坏链）与 `git status --porcelain` 干净

## 工作者提案

（任务已终态 `已完成`，无后续工作者提案。）
