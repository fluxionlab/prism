# 验收记录：`onscreen-vsync-interactive-shell`

## 未闭合缺陷

- **阻塞性实现缺陷**：无（`0` 项阻塞缺陷，`0` 项验证缺口；`c=4` 独立复验 `origin/main` 合并提交 `afaa4becf6d67e01f5482f74405d95a0f8001de2`、PR `#9` 合入态与三平台 CI、独立干净克隆全量门禁与对抗性边界扫描全部通过；里程碑 `M-01..M-04` 全部 `已完成`，`风险 R-01..R-04` 全部 `已退休`，状态头已置 `status: 已完成`）。
- **登记的非阻塞主干既有缺陷（概念 8 · 范围外，不阻塞本任务）**：
  - **OOS-01｜Windows `test_windows_host.cpp:6256` 200 轮 WARP 采样相位抖动**：
    - **现象与证据**：PR `#9` 合入后触发的 `main` push CI Run `49776407268`（`afaa4be`）中 `ubuntu-latest` 与 `macos-latest` 全绿、`windows-latest` 61/62 通过（含本任务全部 6 项新增 M-03 测试与 `hmenu_live=0 haccel_live=0 drop_target_live=0 uia_live=0 dw_live=0 image_live=0 solid_brush_live=0 swapchain_live=0`），仅既有 Phase 1 离屏长稳测试 `test_windows_host.cpp:6256` 在 `r25=171.05 -> r50=191.43 -> r100=191.66 -> r150=191.63 -> r200=193.61` 录得 `drift_mb=22.56, slope_kb_r=132.00`（超 `128.0 KB/r` 门槛；`r50..r200` 稳态实际平坦，`evidence/cycle-4/acceptor-main-ci-49776407268-failed.log`）。
    - **基线复现与不阻塞依据（概念 8）**：本任务未改动 `test_windows_endurance_200` 及其离屏循环；在不含本任务任何改动的基线 `main` 提交 `9ca7c9f`（Run `49751456828`）与 `5cb90e5`（Run `49727033444`，详见 `docs/lossless-locus-wire-and-rasterizer/retro.md:509`）同一 `windows-latest` 机器与配置上已复现完全一致的故障（`9ca7c9f`：`private_mb=[r0:110.21,r25:170.66,r50:193.86,r100:193.23,r150:193.21,r200:193.43] drift_mb=22.77 slope_kb_r=133.23`）。同一树内容的 PR `#9` 合入前 Run `49772186792`（`3ca3b32`，与 `afaa4be` `git diff` 为空）三平台全绿且 `ENDURANCE_200_WINDOWS_PASS drift_mb=-35.00`。
    - **登记信息**：归属后续队列项 `Q-04`（旗舰工作台升级与全栈长稳收口，owner：后续 `Q-04` 队列任务，期限：`Q-04` 合入 `main` 前一并评估处理），不放宽既有断言。

## 根因与范围

- **本圈（`c=4`）最终核验结论**：`已完成`（全部 4 个里程碑 `M-01..M-04` 已完成，全部 4 项风险 `R-01..R-04` 已退休，全部 3 条核心目标 / 契约 `C-01..C-03` / 编号要求 `R-01..R-07` 与全量项目门禁在 `origin/main` 独立干净克隆上零警告、零泄漏通过）。
- **独立复验摘要（`origin/main` @ `afaa4becf6d67e01f5482f74405d95a0f8001de2`）**：
  1. **PR `#9` 合入与分支拓扑审计（`evidence/cycle-4/acceptor-gh-audit.log`、`acceptor-adversarial-and-main-ci.log`）**：
     - `gh pr view 9` 确认 `state=MERGED`、`isDraft=false`、`baseRefName=main`、`headRefName=onscreen-vsync-interactive-shell`、`headRefOid=3ca3b32e2a0545942153e0d0d72cb0b62b0118c1`、`mergeCommit=afaa4becf6d67e01f5482f74405d95a0f8001de2`（`mergedAt=2026-12-16T10:34:53Z`）。
     - `git cat-file -p origin/main` 确认标准双亲合并提交（`parent 783c62c8...` + `parent 3ca3b32e...`，非 rebase/squash）；`git diff 3ca3b32 origin/main` 零差异；本地与远端 `onscreen-vsync-interactive-shell` 分支及 worktree 均保留未删除；共合入 20 个产品/测试文件，无过程文档 `docs/onscreen-vsync-interactive-shell/` 混入，无新增共享 `.c` 文件（保持 5 文件拓扑）。
     - 合入前 PR `#9` Run `49772186792`（head `3ca3b32`）三平台 `check (ubuntu-latest)`、`check (macos-latest)`、`check (windows-latest)` 全部 `success`（含 `WINDOWS_HOST_PASS tests=62`、`ENDURANCE_200_WINDOWS_PASS`、2 组 `WINDOWS_DEMO_SMOKE_PASS`、2 组 `MACOS_DEMO_SMOKE_PASS`）。
  2. **`origin/main` 独立干净克隆零手工修补全量终验（`evidence/cycle-4/acceptor-origin-main-clean-clone.log`）**：
     - 从 `origin/main`（`afaa4be`）建独立临时克隆，验证过程文档不存在；零手工修补依次通过 `ensure-deps.sh`、`update-mbti.sh`（`MBTI_ZERO_DRIFT_OK`）、`check-docs.sh`（`DOCS_CHECK_PASS docs=4 links=44 scanned_files=142 root_pub=1 app_leaks=0`）、`test-native-host-gate.sh`、`ci.sh` 与 `verify-clean-clone.sh`（`CLEAN_CLONE_VERIFY_PASS moonbit_init=1 exported=33/33 c11=pass macos=pass`）。
     - 实测全量指标：`191/191` native、`188/188` js、`188/188` wasm-gc 同构；`C11_ROUNDTRIP_PASS tests=33` + `ENDURANCE_200_C11_PASS rounds=250`（`drift_mb=0.53`/`0.11`, `runtime_clean=1`）；`MACOS_HOST_PASS tests=57` + `ENDURANCE_200_MACOS_PASS rounds=200`（`drift_mb=-46.36`/`-57.41`, `ct_live=0 ct_retain_anomalies=0 menu_live=0 a11y_live=0 image_live=0 runtime_clean=1`）；`prism_demo_app` `moonbit_init=1`、非法 CLI 拒绝、AUTO/Metal 与 CG-fallback+dark 两组 `MACOS_DEMO_SMOKE_PASS`（`frames=3 backing_draws=3 blink_ticks=3 timed_out=0 runtime_clean=1`）；`WINDOWS_STATIC_OK`；`.deps/{delta@fdbb1a3,layout@c36d709,locus@bb7d918}` 均 `dirty=0`。
  3. **对抗性静态扫描（`evidence/cycle-4/acceptor-adversarial-and-main-ci.log`）**：
     - 合入的 20 个文件与全部代码/开发者文档私有绝对路径扫描 `0` 命中（`MERGED_20_FILES_PRIVATE_PATH_OK`、`PRIVATE_PATH_SCAN_OK`）；macOS/Windows 宿主与 Demo 禁用原生子控件扫描 `0` 命中（`MACOS_NO_NATIVE_CONTROLS_OK` + `WINDOWS_STATIC_OK`）。
- **同类与全任务复核**：`M-01..M-04` 全部 4 圈均一次通过、无返工、无再入（`reentries: 0`）、无编号要求取舍或放宽；任务在 `c=4`（低于预计 `C=6`）完成全部交付与终验。

## 下一步要达成的结果

- **无后续工作步（任务已达终态 `已完成`）**。
- 交还主 agent 按任务协议执行终态出口：写入 `retro.md` 终态总结、向用户报告、按隔离 worktree 与队列接力条款提交并同步 `docs/onscreen-vsync-interactive-shell/` 终态记录至 `main` 并启动队列接力会话。

## 门禁

- **当前应红**：无。
- **已完成并终验全绿（`origin/main` @ `afaa4becf6d67e01f5482f74405d95a0f8001de2`）**：
  - `gh pr view 9`：`state=MERGED`、`isDraft=false`、`mergeCommit=afaa4be`，合入前 Run `49772186792`（`3ca3b32`）三平台 CI 全绿；
  - `origin/main` 独立干净克隆零手工修补：`ensure-deps.sh`、`update-mbti.sh`（`MBTI_ZERO_DRIFT_OK`）、`check-docs.sh`（`DOCS_CHECK_PASS docs=4 links=44 scanned_files=142 root_pub=1 app_leaks=0`）、`test-native-host-gate.sh`、`ci.sh`（`191/188/188` 同构、`33` C11 + 250 轮、`57` macOS + 200 轮 + 2 组 `MACOS_DEMO_SMOKE_PASS`、`WINDOWS_STATIC_OK`）、`verify-clean-clone.sh`（`CLEAN_CLONE_VERIFY_PASS moonbit_init=1 exported=33/33 c11=pass macos=pass`）；
  - `.deps/{delta@fdbb1a3,layout@c36d709,locus@bb7d918}` 均 `dirty=0`。
- **不得退化（已守住）**：
  - 全套既有无头离屏回归、5 文件共享 C 链接拓扑、单一 `moonbit_init=1` 导出归档、根包极简（`root_pub=1`）与 `src/app/` 零内部泄漏（`app_leaks=0`）。

## 工作者提案

（任务已于 `c=4` 终验 `已完成`，无需新一轮工作者提案。）
