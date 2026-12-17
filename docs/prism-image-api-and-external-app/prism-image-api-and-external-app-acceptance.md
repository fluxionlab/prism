# 验收记录：prism-image-api-and-external-app

## 未闭合缺陷

无（全部里程碑 `M-01`、`M-02`、`M-03`、`M-04` 均已验收通过，全部风险 `R-01..R-04` 已退休，全部核心目标 1–3 与编号要求 `REQ-01..REQ-08`、契约 `C-01..C-03` 全部达成，任务进入终态 `已完成`）。

- **历史范围外基线观察（备查，不阻塞）**：第 6 圈曾在 PR `#13` Run `50091817570` 记录的主干既有 `test_macos_host.m:9705-9706` 时序竞态（由基线提交 `e8ed18a` 引入）在 PR `#13` 最终全绿 Run `50102821810` 与本圈 `origin/main` 独立干净克隆两次连续完整实跑中均未复现。

## 根因与范围

- 当前里程碑 `M-04` 及全任务终态复验无实现缺陷与验证缺口（全任务唯一实现/验证缺陷 `DEF-01` 已于第 6 圈结构性闭合，并在第 7、8 圈独立符号链接干净克隆与三平台 CI 中持续保持零退化）。
- **第 8 圈 `M-04` 终态与全任务独立复验摘要（PR `#13` 最终提交 `fc5fd6d74f537813188c8be6ec70aeade8ace548` 已 `--merge` 合入 `origin/main` `27026a4eadeaabbb5e22ddeb846adc0200a63e3f`）**：
  - **独立符号链接 `origin/main` 干净克隆实测**（`/var/folders/.../prism-accept-c8-wE70pe` 未做 `pwd -P`，`git checkout --detach 27026a4eadeaabbb5e22ddeb846adc0200a63e3f`）：
    - `diff -q README.mbt.md src/README.mbt.md` 字节完全一致（`README_BYTE_IDENTICAL_OK`）；全仓检索确认无任何 `check-rc-cleanup.sh` 独立于 `scripts/ci.sh` 的旧表述与私有主目录路径（`NO_STALE_OR_PRIVATE_PATHS`）。
    - `bash scripts/check-docs.sh`：`DOCS_CHECK_PASS docs=4 links=73 scanned_files=154 root_pub=1 app_leaks=0`。
    - `bash scripts/check-rc-cleanup.sh --self-test && bash scripts/check-rc-cleanup.sh`：`RC_CLEANUP_SELF_TEST_PASS cases=17 negative_rejected=14 positive_passed=3 temp_cleaned=1`、`RC_CLEANUP_PASS files=39 audited_structs=25 closure_enums=2 violations=0 unknown=0`。
    - `bash scripts/test-native-host-gate.sh`：`Native host gate self-tests passed.`。
    - 完整 `bash scripts/ci.sh`（耗时 `96s`）：`moon fmt --check`、`.mbti` 检查、`native 226/226`、`js 222/222`、`wasm-gc 222/222`（含新增 `README.mbt.md` 图像池 `mbt check` doctest 与 200 轮同构长稳）、`Archive symbol audit OK: moonbit_init=1 exported=48/48`、`C11_ROUNDTRIP_PASS tests=41` + 250 轮长稳、`MACOS_HOST_PASS tests=76` + 200 轮长稳（`ct_live=0 image_live=0 cg_image_live=0`）+ `MACOS_DEMO_SMOKE_PASS` ×2（`image_draws=1 image_live=0`）、`WINDOWS_STATIC_OK`、`EXTERNAL_APP_C11_PASS`、`MACOS_APP_BUNDLE_OK`、`MACOS_DEMO_SMOKE_PASS`（`image_draws=3 appearance=2 runtime_clean=1`）、`EXTERNAL_APP_MACOS_PASS`（`pixels_ok=1 tooltip_500ms=1 editor_scroll_delta=48.0 ed_diff=24706 menu_cmd=1` 全零泄漏）、`EXTERNAL_APP_INTEGRATION_PASS os=Darwin moonbit_init=1 exported=48/48`。
    - 完整 `bash scripts/verify-clean-clone.sh`（耗时 `107s`，在 `origin/main` 干净克隆上实跑）：内含嵌套干净克隆全量 `ci.sh`、替换自定义 `.mount()` 根、`scripts/audit-native-symbols.mjs` 单一权威审计（`moonbit_init=1 exported=48/48`）、`CUSTOM_ROOT_C11_PASS`、`CUSTOM_ROOT_MACOS_PASS`（`changed_pixels=13784 ct_live=0 image_live=0 cg_image_live=0 a11y_live=0 menu_live=0 runtime_clean=1`），输出 `CLEAN_CLONE_VERIFY_PASS moonbit_init=1 exported=48/48 c11=pass macos=pass`。
    - `bash scripts/update-mbti.sh` + `git diff --exit-code` 零漂移（`MBTI_ZERO_DRIFT_OK`），三只读上游 `.deps/{delta,layout,locus}` `dirty=0`，`/tmp/prism-ext-consumer-*` 与 `/tmp/prism-macos-app-*` 清理归零（`TEMP_DIRS_ZERO_RESIDUE`），输出 `ACCEPTANCE_C8_ORIGIN_MAIN_ALL_OK`。
  - **PR `#13` 远端三平台 CI 与合入状态独立核验**（Run `50102821810`，`headSha=fc5fd6d74f537813188c8be6ec70aeade8ace548`）：
    - `gh pr view 13`：`state=MERGED`、`isDraft=false`、`mergeCommit=27026a4eadeaabbb5e22ddeb846adc0200a63e3f`、`mergedAt=2026-12-17T16:41:56Z`，`origin/prism-image-api-and-external-app` 分支完整保留未被删除，`git merge-base --is-ancestor fc5fd6d origin/main` 成立。
    - `check (ubuntu-latest)`（Job `154478666740`，`3m30s`）：`DOCS_CHECK_PASS links=73`、`RC_CLEANUP_PASS`、`226/222/222`、`Archive symbol audit OK: moonbit_init=1 exported=48/48`、`C11_ROUNDTRIP_PASS tests=41` + 250r、`WINDOWS_STATIC_OK`、`EXTERNAL_APP_C11_PASS`、`EXTERNAL_APP_INTEGRATION_PASS os=Linux moonbit_init=1 exported=48/48`。
    - `check (macos-latest)`（Job `154478666629`，`5m53s`）：`DOCS_CHECK_PASS links=73`、`RC_CLEANUP_PASS`、`226/222/222`、`C11_ROUNDTRIP_PASS tests=41`、`MACOS_HOST_PASS tests=76` + 200r、`MACOS_DEMO_SMOKE_PASS` ×2（`image_draws=1`）、`MACOS_APP_BUNDLE_OK`、`MACOS_DEMO_SMOKE_PASS image_draws=3`、`EXTERNAL_APP_MACOS_PASS`、`EXTERNAL_APP_INTEGRATION_PASS os=Darwin moonbit_init=1 exported=48/48`。
    - `check (windows-latest)`（Job `154478666082`，`5m13s`）：`DOCS_CHECK_PASS links=73`、`RC_CLEANUP_PASS`、`226/222/222`、`Windows COFF archive symbol audit OK: moonbit_init=1 exported=48/48`、`C11_ROUNDTRIP_PASS tests=41`、`WINDOWS_HOST_PASS tests=81` + 200r（`d2d_bitmap_live=0 image_live=0`）、`WINDOWS_DEMO_SMOKE_PASS` ×2（`image_draws=1`）、`WINDOWS_APP_EXE_OK crt=-MT moonbit_init=1 exported=48/48`、`WINDOWS_DEMO_SMOKE_PASS image_draws=3`、`EXTERNAL_APP_WINDOWS_PASS`、`EXTERNAL_APP_INTEGRATION_PASS os=MINGW64_NT-10.0-26100 moonbit_init=1 exported=48/48`。

## 下一步要达成的结果

- **任务已进入终态 `已完成`**（`milestones: 4/4`，`risks: 4/4`，`progress: milestones_remaining(down): 4, 4, 3, 3, 2, 2, 2, 1, 0`，`cycle: 8/8`）。
- 交主 agent 按任务规范写入终态总结、向用户报告、提交落盘 `docs/prism-image-api-and-external-app/` 终态记录并合入推送 `main`，随后执行队列接力条款。

## 门禁

- **当前应红**：无（全部门禁已全绿达成）。
- **完成应绿（全部已实证全绿）**：
  - `diff -q README.mbt.md src/README.mbt.md`（通过）
  - `bash scripts/check-docs.sh`（`DOCS_CHECK_PASS docs=4 links=73 scanned_files=154 root_pub=1 app_leaks=0`）
  - `bash scripts/check-rc-cleanup.sh --self-test && bash scripts/check-rc-cleanup.sh`（`cases=17`、`files=39 violations=0 unknown=0`）
  - `bash scripts/ci.sh`（本机 `origin/main` 干净克隆 `96s` 全绿 + PR `#13` Run `50102821810` `ubuntu-latest`/`macos-latest`/`windows-latest` 三平台全绿）
  - `bash scripts/verify-clean-clone.sh`（本机 `origin/main` 干净克隆 `107s` 全绿：`CLEAN_CLONE_VERIFY_PASS moonbit_init=1 exported=48/48 c11=pass macos=pass`）
  - `gh pr view 13 --json state,mergedAt`（`state=MERGED`，`mergeCommit=27026a4eadeaabbb5e22ddeb846adc0200a63e3f`）
- **不得退化（全部已实证零退化）**：
  - `M-01`（图像池 API + ImageIO/WIC + `prism_demo_app` 图标）、`M-02`（跨层单调时钟 + Windows AltGr 抑制 + ScrollView 内容同步 + 外部根/窗口配置）、`M-03`（薄包装包生成器 + `.app`/`.exe` 打包 + `DEF-01` symlink 防线 + `$TMPDIR` 外部多包消费者三平台集成测试）与 `M-04`（文档收口 + `verify-clean-clone.sh` + 合入 `origin/main`）
  - `.deps/{delta,layout,locus}` 全程只读零污染，`.mbti` 零漂移

## 工作者提案

（无——任务已完成，终态验收通过。）
