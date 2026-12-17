# 验收记录：prism-native-ime-text-gpu-and-menu

## 未闭合缺陷

（暂无；第 6 圈 `M-04.1`、里程碑 `M-04` 与全任务终态独立复验全部通过，0 项阻塞缺陷。）

## 根因与范围

（暂无未闭合实现缺陷。第 6 圈独立验收者已在远端 PR `#11`、GitHub Actions Run `50054724517` 及 `origin/main`（`ef9487d36c94cfad3e476cdd88d5b2240d541038`）独立干净克隆上完成 `M-04` 与全任务最终核验，全部核心目标（1–3）、验收契约（`C-01`、`C-02`、`C-03`）、编号要求（`REQ-01..REQ-10`，含 `R-01` 经记录分支）、风险（`R-01..R-04` 4/4 已退休）与里程碑（`M-01..M-04` 4/4 已完成）全部通过：
1. **PR `#11` 合入状态、树一致性与边界核查（`REQ-10`、`C-03`）**：
   - 独立查询 `gh pr view 11`、`gh pr checks 11` 与 `gh run view 50054724517`（证据：`evidence/cycle-6/{verifier-pr11.json,verifier-pr11-checks.log,verifier-run-50054724517.json}`）：PR `#11` 已转正（`isDraft == false`）且 `state == MERGED`（`mergedAt: 2026-12-17T12:43:58Z`，`headRefOid: c42155bb647627e3990469e502a406e4cd380434`，`mergeCommit: ef9487d36c94cfad3e476cdd88d5b2240d541038`）。
   - `git merge-base --is-ancestor` 核实 `c42155bb647627e3990469e502a406e4cd380434` 与 `ef9487d36c94cfad3e476cdd88d5b2240d541038` 均为 `origin/main` 祖先；`c42155bb^{tree}` 与 `ef9487d3^{tree}` 完全一致（均为 `e7e6824a7e50e8f264d5f6470c08575f00003903`，`git diff --stat` 为空）。
   - 合并提交改动文件清单 `git diff --name-only ef9487d3^1 ef9487d3`（证据：`evidence/cycle-6/verifier-merge-files.txt`）严格仅含 **21** 个 `REQ-10` 白名单文件（`.github/workflows/ci.yml`、`platforms/{shared,macos,windows}/`、`scripts/{ensure-deps.sh,test-native-hosts.sh}`），与并行 `Q-01` 严格零文件交集，零 `src/**`、`scripts/check-rc-cleanup.sh`、`README.mbt.md`、`docs/desktop-architecture-overview.md` 或 `.deps/*` 改动；diff 零硬编码私有主目录路径（`PRIVATE_PATH_CHECK=PASS`）；工作树无未预期代码修改，只读 `.deps/{delta,layout,locus}` 均 0 脏文件。
2. **三平台 GitHub Actions CI 原始日志独立查验（`C-01`、`C-02`、`C-03`）**：
   - 直接拉取 Run `50054724517`（`headSha == c42155bb647627e3990469e502a406e4cd380434`，与 `origin/main` 树字节一致）三平台完整 job 日志（证据：`evidence/cycle-6/verifier-gh-{ubuntu,macos,windows}.log`），确认三平台均检出 `fluxionlab/delta@7a803b7c2da4c4f4e5f927fd14d47aaf78712b8e` 并全绿通过：
     - `ubuntu-latest`（job `154309876138`，`2m3s`）：`DOCS_CHECK_PASS`、`RC_CLEANUP_SELF_TEST_PASS cases=17`、`RC_CLEANUP_PASS violations=0 unknown=0`、三后端同构（`214/214`、`211/211`、`211/211`）、`C11_ROUNDTRIP_PASS tests=36`、`ENDURANCE_200_C11_PASS rounds=250` 全计数归零、`WINDOWS_STATIC_OK`。
     - `macos-latest`（job `154309876706`，`4m24s`）：`DOCS_CHECK_PASS`、`RC_CLEANUP_PASS`、三后端同构、`C11_ROUNDTRIP_PASS tests=36`、`MACOS_HOST_PASS tests=70`（含 `m01_2_*`、`m02_1_*`、`m02_2_*` 全部 10 项新增测试）、`ENDURANCE_200_MACOS_PASS rounds=200` 全计数归零、`MACOS_DEMO_SMOKE_PASS`×2（`dl_api=1 fb_ticks=0`）、`WINDOWS_STATIC_OK`。
     - `windows-latest`（job `154309876776`，`4m8s`）：`DOCS_CHECK_PASS`、`RC_CLEANUP_PASS`、三后端同构、MSVC `-W4 -WX` 零警告、`C11_ROUNDTRIP_PASS tests=36`、`ENDURANCE_200_C11_PASS rounds=250`、`WINDOWS_HOST_PASS tests=74`（含全部 6 项新增 `m03_1_req*` 测试，`hmenu_live=0 haccel_live=0 drop_target_live=0 uia_live=0 dw_live=0 image_live=0 solid_brush_live=0 swapchain_live=0 runtime_clean=1`）、`ENDURANCE_200_WINDOWS_PASS rounds=200` 全计数归零、`WINDOWS_DEMO_SMOKE_PASS`×2（AUTO/DXGI 与 WIC/GDI Dark 均 `frames=3 blink_ticks=1 timed_out=0 runtime_clean=1`）。
3. **`origin/main` 独立干净克隆全量终验（`C-01`、`C-02`、`C-03`、`REQ-09`）**：
   - 在临时目录创建 `origin/main`（`ef9487d36c94cfad3e476cdd88d5b2240d541038`）独立干净克隆，先制造指向假 `*/_build/delta` 的陈旧 `.deps/delta` 符号链接并执行 `DELTA_DIR=/Users/draco/Work/fluxionlab/delta LAYOUT_DIR=/Users/draco/Work/fluxionlab/layout/main LOCUS_DIR=/Users/draco/Work/fluxionlab/locus/main bash scripts/ensure-deps.sh`，实测 `.deps/delta` 自动自愈替换为 `/Users/draco/Work/fluxionlab/delta`（`ENSURE_DEPS_SELF_HEAL=PASS`）；核查 `.github/workflows/ci.yml:32` 为 `7a803b7c2da4c4f4e5f927fd14d47aaf78712b8e`。
   - 紧接着在同干净克隆运行 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` 与 `bash scripts/check-docs.sh`（耗时 `68s`，退出 0，证据：`evidence/cycle-6/verifier-origin-main-clean-clone.log`）：`DOCS_CHECK_PASS docs=4 links=55 scanned_files=146 root_pub=1 app_leaks=0`、`RC_CLEANUP_SELF_TEST_PASS cases=17`、`RC_CLEANUP_PASS files=38 audited_structs=25 closure_enums=2 violations=0 unknown=0`、三后端同构（Native `214/214`、JS `211/211`、Wasm-GC `211/211`）、`C11_ROUNDTRIP_PASS tests=36`、`ENDURANCE_200_C11_PASS rounds=250`、`MACOS_HOST_PASS tests=70`（`menu_live=0 a11y_live=0 ct_live=0 ct_retain_anomalies=0 image_live=0 runtime_clean=1`）、`ENDURANCE_200_MACOS_PASS rounds=200`、`MACOS_DEMO_SMOKE_PASS`×2（AUTO/Metal `dl_api=1 dl_ticks=6 fb_ticks=0 blink_ticks=3 runtime_clean=1`、CG-fallback Dark `dl_api=1 dl_ticks=5 fb_ticks=0 blink_ticks=3 runtime_clean=1`）、`WINDOWS_STATIC_OK` 全绿通过。
4. **终态判定**：`M-04` 由 `待审` 标为 `已完成`（`milestones: 4/4`、`risks: 4/4`、`open_requirements(down)` 归零 `0`、`cycle: 6/6`、`status: 已完成`），任务达到完成定义。）

## 下一步要达成的结果

- 无后续实现步；任务状态已置为 `已完成`。交由主 agent 按「运行记录」补充任务终态总结、提交并按任务特定说明同步终态文档记录后向用户报告并执行队列接力。

## 门禁

- **当前应红**：无（全部目标与门禁均已闭合）。
- **完成应绿（已全部实测通过）**：
  - `git diff --name-only ef9487d3^1 ef9487d3`：21 个文件严格落在 `REQ-10` 白名单内，`PRIVATE_PATH_CHECK=PASS`
  - `gh pr view 11`：`state == MERGED`，`isDraft == false`，`mergeCommit == ef9487d36c94cfad3e476cdd88d5b2240d541038`
  - `gh pr checks 11` / Run `50054724517`：`ubuntu-latest`、`macos-latest`、`windows-latest` 三平台全绿
  - `origin/main` 独立干净克隆 `scripts/ensure-deps.sh` 自愈（`ENSURE_DEPS_SELF_HEAL=PASS`）+ `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh`（`68s` 全绿）+ `bash scripts/check-docs.sh`（`DOCS_CHECK_PASS`）
- **不得退化（已验证零退化）**：
  - `DOCS_CHECK_PASS`、`RC_CLEANUP_SELF_TEST_PASS`、`RC_CLEANUP_PASS`、三后端同构全量测试（`214/214`、`211/211`、`211/211`）、`C11_ROUNDTRIP_PASS`（`tests=36`）、`ENDURANCE_200_C11_PASS`（`rounds=250`）、`MACOS_HOST_PASS`（`tests=70`）、`ENDURANCE_200_MACOS_PASS`（`rounds=200`）、`MACOS_DEMO_SMOKE_PASS`×2（`dl_api=1`、`fb_ticks=0`、`blink_ticks=3`）、`WINDOWS_HOST_PASS`（`tests=74`）、`ENDURANCE_200_WINDOWS_PASS`（`rounds=200`）、`WINDOWS_DEMO_SMOKE_PASS`×2、`WINDOWS_STATIC_OK`、只读 `.deps/{delta,layout,locus}` 零污染。

## 工作者提案

（任务已完成，无待审提案。）
