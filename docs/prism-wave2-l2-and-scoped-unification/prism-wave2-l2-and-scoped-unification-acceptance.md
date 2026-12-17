# 验收记录 — `prism-wave2-l2-and-scoped-unification`

## 未闭合缺陷

无（`M-04` 及全任务最终核验已在 cycle 5 基于 `origin/main` 提交 `545a1a98c51c8d276a6f0af52d62496dcf2e73ee` 的独立干净克隆全量复验通过，0 实现缺陷、0 验证缺口；风险 `R-05` 标为 `已退休`（`risks: 5/5`），里程碑 `M-04` 标为 `已完成`（`milestones: 4/4`），`progress: remaining_work_units(down): 5, 4, 3, 2, 1, 0`，`cycle: 5/5`，状态头已置为 `status: 已完成`）。

## 根因与范围

无新增或未闭合实现缺陷。cycle 5 独立核验了 PR #14 合入、三平台 GitHub Actions CI 结果，并在 `origin/main`（`545a1a98c51c8d276a6f0af52d62496dcf2e73ee`）独立干净克隆上完整复验了全部契约 `C-01`、`C-02`、`C-03`、核心目标 1–3 与编号要求 `R-01..R-08`（证据：`docs/prism-wave2-l2-and-scoped-unification/evidence/cycle-5/verifier-origin-main-clean-clone.log`）：

1. **PR #14、三平台 CI 与祖先关系独立核验**：
   - `gh pr view 14`：`state: "MERGED"`、`baseRefName: "main"`、`headRefName: "prism-wave2-l2-and-scoped-unification"`、`headRefOid: "ea3923e34323eaa03dac8ede495c989168ddc01c"`、`mergeCommit.oid: "545a1a98c51c8d276a6f0af52d62496dcf2e73ee"`、`mergedAt: "2026-12-17T18:48:47Z"`；
   - `git ls-remote --heads origin prism-wave2-l2-and-scoped-unification` 确认远端分支仍保留于 `ea3923e34323eaa03dac8ede495c989168ddc01c`（未删分支），`git merge-base --is-ancestor prism-wave2-l2-and-scoped-unification origin/main` 退出 0（`ANCESTOR_OK`），且 `origin/prism-wave2-l2-and-scoped-unification..origin/main` 代码差异为空；
   - `gh pr checks 14` 与 `gh run view 50126340322`（attempt 2）确认三平台 3/3 `SUCCESS`（0 失败、0 取消、0 跳过）：`check (ubuntu-latest)`（job `154570753370`）、`check (macos-latest)`（job `154570814584`）、`check (windows-latest)`（job `154570750904`，含 Windows 81/81 + 200 轮长稳 `drift_mb=-28.54` + 3× `WINDOWS_DEMO_SMOKE_PASS` + `EXTERNAL_APP_INTEGRATION_PASS os=MINGW64_NT-10.0-26100 48/48`）；
   - **概念 8 独立复核（Attempt 1 Windows 瞬态失败）**：核对 Attempt 1 失败日志（`evidence/cycle-5/run-50126340322-windows-fail.log`，`test_windows_host.cpp:6351` `private_mb=[r25:198.42,r50:178.79,r100:168.40,r150:169.34,r200:199.19]`、`drift_mb=0.77`、全部原生句柄/对象均归零）、`git diff bc1a5b8..origin/main -- platforms/` 为空、历史 `main` 基线运行（job `154491398334` / `154491563508` 同样处于 `[145.15..199.44 MB]` D3D11/WARP 4K 池波动区间），且 Attempt 2 与合入 `main` 后 push run `50130501788`（job `154576225981`）连续两次 `windows-latest` 全部直接 `success`；确认该瞬态波动属既有基线范围外观察，不阻塞本任务验收。
2. **`origin/main`（`545a1a9`）独立干净克隆全量最终核验**：
   - 验证前后四个只读上游 `.deps/{delta,layout,locus,headless}` 均精确锁定 Wave 1 SHA（`7a803b7c2da4c4f4e5f927fd14d47aaf78712b8e`、`4639a577273d97fd9635fa73a875f631819d268f`、`51ecabf64e1aa16a222e028e22092f531191ebab`、`c0b970aba56d39059986fb3fc1bf9ca65e6ab001`）且 `dirty=0`；
   - `C-01` 结构与去重核对全过（`STRUCTURAL_C01_ALL_OK`：`moon.mod`/`moon.work`/`ci.yml` 锁定四上游与 `headless`；`gen-external-wrapper.mjs`/`build-macos-app.sh`/`build-windows-app.sh` 支持 `--headless-dir`；`seam.mbt` 无 `MAX_SHAPED_TEXT_ID` 且调用 `to_pool_index()`；`session.mbt` 无 `wire_encoder.encode(` 且调用 `encode_view(`；`codec.mbt` 提供 `encode_frame_commit_view`/`encode_frame_commit_byte_view` 与 `@locus.decode_frame_view`；`fenwick.mbt`/`virtual_tree.mbt`/`overlay.mbt`/`utf16.mbt`（229 行）均已删除手写重复实现并委托 `@headless`，`overlay_test.mbt` 相对任务基线 `bc1a5b8` 零差异；`blueprint.mbt` 与 `widgets/` 采用 `@delta.Scoped*`；`moon fmt --check` 与 `update-mbti.sh` 零漂移）；
   - 全量本地门禁均退出 0：
     - `bash scripts/check-docs.sh`：`DOCS_CHECK_PASS docs=4 links=77 scanned_files=154 root_pub=1 app_leaks=0`；
     - `bash scripts/check-rc-cleanup.sh --self-test`：`RC_CLEANUP_SELF_TEST_PASS cases=23 negative_rejected=18 positive_passed=5 temp_cleaned=1`；
     - `bash scripts/check-rc-cleanup.sh`：`RC_CLEANUP_PASS files=39 audited_structs=25 closure_enums=2 violations=0 unknown=0`；
     - `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh`（93s）：native `230/230`、js `226/226`、wasm-gc `226/226`（均含 200 轮同构长稳 `runtime_clean=true`）、C11 `41/41`（`bytes_rc=8856/8856` + 250 轮 RSS `drift_mb=0.08`、`tail_slope_kb_r=0.00`、`runtime_clean=1`）、macOS `76/76`（`bytes_rc=7809/7809`、`ct_retain_anomalies=0` + 200 轮长稳 `cg_image_live=0`、`runtime_clean=1` + 双烟测）、`WINDOWS_STATIC_OK`、`EXTERNAL_APP_INTEGRATION_PASS os=Darwin moonbit_init=1 exported=48/48`；
     - 独立 `bash scripts/test-external-app.sh`（26s）：`EXTERNAL_APP_INTEGRATION_PASS os=Darwin moonbit_init=1 exported=48/48`；
     - 独立 `bash scripts/verify-clean-clone.sh`（106s）：`CLEAN_CLONE_VERIFY_PASS moonbit_init=1 exported=48/48 c11=pass macos=pass`。

## 下一步要达成的结果

- **任务已进入终态（`status: 已完成`）**：全部 4 个里程碑（`M-01..M-04`）均已 `已完成`，全部 5 条风险（`R-01..R-05`）均已 `已退休`，全部 3 份验收契约（`C-01`、`C-02`、`C-03`）、核心目标 1–3 与编号要求 `R-01..R-08` 均在 `origin/main` 干净克隆与三平台 GitHub Actions CI 上独立复验通过。
- **交由主 agent 的终态收尾动作**：按本任务「运行记录」补充终态总结并向用户报告；将 `docs/prism-wave2-l2-and-scoped-unification/` 终态记录提交落盘，按任务特定说明合入并推送纯文档终态记录至 `main`，随后执行队列接力条款启动新会话。

## 门禁

- **当前应红**：无（任务已完成）。
- **完成应绿（已全部独立复验通过）**：
  - `gh pr checks 14`（`ubuntu-latest`、`macos-latest`、`windows-latest` 3/3 `SUCCESS`）
  - `gh pr view 14 --json state,mergeCommit`（`state == "MERGED"`，`mergeCommit == "545a1a98c51c8d276a6f0af52d62496dcf2e73ee"`）
  - `git fetch origin && git merge-base --is-ancestor prism-wave2-l2-and-scoped-unification origin/main`（退出 0，远端分支保留）
  - `origin/main` 独立干净克隆全量门禁：`ensure-deps.sh`、`check-docs.sh`、`check-rc-cleanup.sh --self-test`、`check-rc-cleanup.sh`、`PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh`、`test-external-app.sh`、`verify-clean-clone.sh`（全部退出 0）
  - 四上游 `.deps/{delta,layout,locus,headless}` 精确锁定 Wave 1 SHA 且 `git status --porcelain` 全为空
- **不得退化**：全部 11 包三后端单测与 200 轮同构长稳、C11 41 项与 250 轮 RSS、macOS 76 项与 200 轮长稳、Windows 81 项与 200 轮长稳、三平台外部多包 `acme/ext_consumer`、`M-01` 零拷贝接缝、`M-02` `@headless` 去重与 `overlay_test.mbt` 零退化、`M-03` `@delta.Scoped*` 与 `check-rc-cleanup.sh` 23 项自检及文档一致性门禁（已全量确认无退化）。

## 工作者提案

（任务已完成，无待审提案。）
