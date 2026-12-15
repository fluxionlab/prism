# 验收记录：native-menus-and-dnd

## 未闭合缺陷

无未闭合缺陷（`cycle=4` 独立复验 `M-03.1` 检查点 `a355191` / 证据提交 `5551555` 与草稿 PR `#6` 三平台 CI 运行 `49654757782` **接受**；编号要求 **`R5`** 达成，风险 **`R-04`** 与 **`R-05`** 标为 **`已退休`**（`risks: 6/6`），进度量推进为 `6, 5, 3, 2, 1`，里程碑 **`M-03`** 保持 **`开放`**，推进至最终步 **`M-03.2`**）。

## 根因与范围

- **本圈（`cycle=4`，核验 `M-03.1`）独立复验结果**：
  - **干净克隆本机复验**：在 `_build/verify-cycle-4` 干净克隆（checkout `5551555`，确认 `a355191..5551555` 仅含 `docs/native-menus-and-dnd/` 差异；显式传入只读上游路径执行 `ensure-deps.sh`，复验结束后已彻底删除 `_build/verify-cycle-4`）上全量独立复验通过：`bash scripts/ci.sh` 与 `bash scripts/test-native-host-gate.sh` 退出码均为 `0`（总耗时 `22s`），`moon fmt --check ./src README.mbt.md` 通过，`.mbti` 零漂移，`moon check --deny-warn` 三后端零警告，Native `163/163`、JS `160/160`、Wasm-GC `160/160`、`C11_ROUNDTRIP_PASS tests=27 moonbit_init=1 bytes_rc=184/184 active_sessions=0 active_windows=0 runtime_clean=1 a11y_live=0 menu_live=0`、`MACOS_HOST_PASS tests=31 moonbit_init=1 bytes_rc=362/362 active_sessions=0 active_windows=0 menu_live=0 a11y_live=0 ct_live=0 runtime_clean=1`、`WINDOWS_STATIC_OK`（含新增 `prism_windows_menu.h`/`prism_windows_dnd.h` C11/C++17 语法与禁止子控件/符号检查），三上游 `.deps/{delta,layout,locus}` `git status --porcelain` 全空。
  - **独立远端三平台 CI 核查**：通过 `gh pr view 6` 与 `gh run view 49654757782`（含 `--job=152936928918 --log` 等三平台日志）独立核实 PR `#6`（`isDraft=true`，`headRefOid=a355191ff417b695315920a9b60e65fbd2a77d07`）全部三平台矩阵 `conclusion=success`：
    - `check (ubuntu-latest)`（job `152936929503`）：`C11_ROUNDTRIP_PASS tests=27 ... a11y_live=0 menu_live=0`、`WINDOWS_STATIC_OK`、`All prism CI gates passed`。
    - `check (macos-latest)`（job `152936929477`）：`C11_ROUNDTRIP_PASS tests=27`、`MACOS_HOST_PASS tests=31 ... menu_live=0 a11y_live=0 ct_live=0 runtime_clean=1`、`WINDOWS_STATIC_OK`、`All prism CI gates passed`。
    - `check (windows-latest)`（job `152936928918`）：MSVC `-std:c11 -MT -W4 -WX` 编译共享 C11 桥接并运行 `C11_ROUNDTRIP_PASS tests=27 ... a11y_live=0 menu_live=0`；MSVC `-std:c++17 -EHsc -MT -W4 -WX` 零警告编译 `prism_windows_{text,a11y,menu,dnd,host}.cpp` + `test_windows_host.cpp` 并链接 `shell32.lib`；全量运行 `WINDOWS_HOST_PASS tests=31 moonbit_init=1 bytes_rc=381/381 active_sessions=0 active_windows=0 hmenu_live=0 haccel_live=0 drop_target_live=0 uia_live=0 dw_live=0 runtime_clean=1`，覆盖 `m03_1_windows_hmenu_accels_wm_command_modal_dpi_and_rebuilds`（`cmds=8, rejected=4, rebuilds=8`，退休 **`R-05`**）、`m03_1_windows_menu_multiwindow_isolation_and_close_path` 与 `m03_1_windows_com_idrop_target_rounded_clip_scroll_pixels_payloads_and_modal`（`AUTO` 与 `D3D11-WARP` 双后端，`enter=10, over=3, leave=8, drop=3, hl_files=5600, hl_text=6160, hl_hidden=6160`，退休 **`R-04`**）。
- **对抗性审查结论**：逐文件审查 `platforms/windows/prism_windows_menu.{h,cpp}`、`platforms/windows/prism_windows_dnd.{h,cpp}`、`platforms/windows/prism_windows_host.{h,cpp}`、`platforms/windows/test_windows_host.cpp` 与 `scripts/test-native-hosts.sh`：
  - 核实 `prism_windows_menu_on_update` 及全部 5 个镜像树钩子严格非重入（零 Win32/MoonBit 调用）；全部 4 处宿主出口（`render_frame`/`dispatch_event`/`recover_device`/`win_handle_live_size_or_scale_change`）返回后对称 `prism_windows_menu_flush`；`destroy_all_win32_hmenus` 先 `SetMenu(hwnd, nullptr)` 与 `RemoveMenu` 分离子菜单再 `DestroyMenu`，杜绝双重释放并精确维护原子 `hmenu_live`/`haccel_live`；`prune_stale_submenus` 在结构变更时即时回收陈旧子菜单；`rebuild_accelerator_table` 仅载入有效启用项且 `WM_COMMAND` 统一经单一权威 `prism_menu_tree_can_invoke_command` 门控；`prism_windows_host_attach_hmenu` 与 `get_hwnd_nonclient_delta` 通过 `AdjustWindowRectExForDpi` + 两趟客户区外框补偿保持 `1.0x`/`1.5x`/`2.0x` 物理客户区精确零偏差且 `wm_size_count == 0`。
  - 核实 `PrismWinDropTarget` 实现原子计数 COM `IDropTarget`（`QueryInterface`/`AddRef`/`Release`），`OleInitialize`/`RegisterDragDrop` 与 `CoInitializeEx(COINIT_APARTMENTTHREADED)` 及 UIAutomation COM Provider 无冲突共存；`HostEvent::Close` 与 `close_window` 均在 `DestroyWindow` 前调用 `prism_windows_dnd_revoke`（`RevokeDragDrop` + `detach()` + `Release()`），`destroy` 在 `CoUninitialize()` 前配对 `OleUninitialize()`；`CF_HDROP` 与 `CF_UNICODETEXT` 严格配对 `GlobalUnlock` 与 `ReleaseStgMedium` 并带边界长度校验；无禁止的 Win32 业务子控件。

## 下一步要达成的结果

- **目标步**：**`M-03.2`**（里程碑 `M-03` 最终步：合并最新 `origin/main`、转正 PR `#6`、等待三平台 GitHub Actions 全绿并执行 `gh pr merge native-menus-and-dnd --merge` 合入 `main`，覆盖编号要求 **`R6`** 并将 **`M-03`** 标为 **`待审`**）。
- **必须成立的不变量、输入范围与完成条件**：
  1. **合并最新 `origin/main` 并保持全量门禁零退化（R6、契约 C1/C2/C3）**：
     - 执行 `git fetch origin && git merge --no-edit origin/main`（严禁 rebase；若有冲突按仓库规则解决，共享台账与清单取并集）。
     - 确认所有本仓 `pkg.generated.mbti` 经 `bash scripts/update-mbti.sh` 同步零漂移、`moon fmt --check ./src README.mbt.md` 通过、只读上游 `.deps/{delta,layout,locus}` 零污染、队列文档 `docs/prism/prism.md` 未被改动。
     - 运行全量 `bash scripts/ci.sh` 与 `bash scripts/test-native-host-gate.sh` 零警告通过（`M-03` 准备标 `待审` 的全部本地门禁命令）。
  2. **推送分支、转正 PR `#6`、三平台 CI 全绿并合入 `main`（R6、核心目标 3）**：
     - 将合并与检查点提交 `git push -u origin native-menus-and-dnd`。
     - 执行 `gh pr ready native-menus-and-dnd` 将草稿 PR `#6` 转为正式 PR。
     - 按任务条款轮询确认检查已注册（`until [ "$(gh pr checks native-menus-and-dnd --json name --jq 'length' 2>/dev/null || echo 0)" -gt 0 ]; do sleep 3; done`），等待当前 HEAD 对应的 GitHub Actions 三平台矩阵（`ubuntu-latest`、`macos-latest`、`windows-latest`）全部 `conclusion=success`（核实 `windows-latest` 仍输出 `WINDOWS_HOST_PASS ... hmenu_live=0 haccel_live=0 drop_target_live=0 uia_live=0 dw_live=0 runtime_clean=1`、`macos-latest` 输出 `MACOS_HOST_PASS ... menu_live=0 a11y_live=0 ct_live=0 runtime_clean=1`、`ubuntu-latest` 输出 `C11_ROUNDTRIP_PASS ... a11y_live=0 menu_live=0`）。
     - 三平台全部通过后执行 `gh pr merge native-menus-and-dnd --merge`（严禁传 `--delete-branch`），并确认 `git fetch origin` 后 `origin/main` 已包含合并提交且 PR `#6` 状态为 `MERGED`。
  3. **文档与证据落盘**：
     - 留存 `docs/native-menus-and-dnd/evidence/cycle-5/` 证据（本机全量 `ci.sh` + `test-native-host-gate.sh` 输出、PR `#6` 转正后三平台 CI 全绿运行 ID 与 `windows-latest`/`macos-latest`/`ubuntu-latest` 摘要、合并后的 `origin/main` SHA 与 `gh pr view 6` 合并记录）。
     - 在设计文档圈计划表将 `M-03` 状态标为 `待审`（不标 `已完成`），填写「工作者提案」并提交文档检查点（留在分支待 `cycle=5` 验收者在 `origin/main` 干净克隆独立终验通过后由主 agent 按终态条款合入终态文档记录）。
- **下一圈（`cycle=5`）可二元判定的预期**：
  1. PR `#6` 已为 `MERGED` 状态且 `origin/main` 包含完整合并提交，其合并前最终 HEAD 对应的 GitHub Actions `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台矩阵全部 `conclusion=success`（含全部零泄漏输出断言）。
  2. 验收者在 `origin/main` 干净克隆上独立执行全量 `bash scripts/ci.sh` 与 `bash scripts/test-native-host-gate.sh` 全部零警告通过，且三上游 `.deps/{delta,layout,locus}` 零污染、`.mbti` 零漂移。
  3. `docs/native-menus-and-dnd/evidence/cycle-5/` 证据完整且 `M-03` 已标为 `待审`，足以在终验通过后将任务推进至 `status: 已完成`。
- **预计投入**：工作者活动墙钟约 `10–15m`（含远端三平台 GitHub Actions 等待与 PR 合并）。

## 门禁

- **当前应绿（不得退化）**：
  - `moon fmt --check ./src README.mbt.md`
  - `bash scripts/update-mbti.sh` 且 `git diff --exit-code -- 'src/**/pkg.generated.mbti'`
  - `bash scripts/ci.sh`（Native `163/163`、JS `160/160`、Wasm-GC `160/160`、C11 `27/27` `a11y_live=0` `menu_live=0` `runtime_clean=1`、macOS `31/31` `menu_live=0` `a11y_live=0` `ct_live=0` `runtime_clean=1`、`WINDOWS_STATIC_OK`，`.deps/*` 零污染）
  - `bash scripts/test-native-host-gate.sh`
- **本步（`M-03.2`）与最终里程碑（`M-03`）完成应绿**：
  - 合并最新 `origin/main` 后本机 `bash scripts/ci.sh` 与 `bash scripts/test-native-host-gate.sh` 全绿
  - 正式 PR `#6` 对应最终 HEAD 的 GitHub Actions `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台矩阵全部 `conclusion=success`
  - `gh pr merge native-menus-and-dnd --merge` 成功合入 `origin/main` 且 `origin/main` 干净克隆独立终验全绿

## 工作者提案

- **本步（`M-03.2`）做了什么**：
  1. 执行 `git fetch origin && git merge --no-edit origin/main`（`Already up to date.`，严守无 rebase 约定），核实 `bash scripts/update-mbti.sh` 与 `.mbti` 零漂移、`moon fmt --check ./src README.mbt.md` 通过、只读上游 `.deps/{delta,layout,locus}` 零污染、队列文档 `docs/prism/prism.md` 未被改动、且 `src/shell/moon.pkg` 无反向依赖。
  2. 运行全量本机门禁 `bash scripts/ci.sh`（耗时 `7s`）与 `bash scripts/test-native-host-gate.sh` 零警告通过（Native `163/163`、JS `160/160`、Wasm-GC `160/160`、`C11_ROUNDTRIP_PASS tests=27 moonbit_init=1 bytes_rc=184/184 active_sessions=0 active_windows=0 runtime_clean=1 a11y_live=0 menu_live=0`、`MACOS_HOST_PASS tests=31 moonbit_init=1 bytes_rc=362/362 active_sessions=0 active_windows=0 menu_live=0 a11y_live=0 ct_live=0 runtime_clean=1`、`WINDOWS_STATIC_OK`），证据留存于 `docs/native-menus-and-dnd/evidence/cycle-5/m03_2_ci.txt` 与 `m03_2_gate.txt`。
  3. 提交合并前检查点 `9db407a824d9faca2cee07fefa16a5679a8ca5af` 并推送至 `origin/native-menus-and-dnd`，执行 `gh pr ready native-menus-and-dnd` 将 PR `#6` 转为正式 PR。
  4. 等待正式 PR `#6` 对应 HEAD `9db407a` 的 GitHub Actions 三平台矩阵运行 `49656563695` 全部 `conclusion=success` 并逐一核查日志（`windows-latest` job `152943443221`：`WINDOWS_HOST_PASS tests=31 ... hmenu_live=0 haccel_live=0 drop_target_live=0 uia_live=0 dw_live=0 runtime_clean=1`、`C11_ROUNDTRIP_PASS tests=27 ... a11y_live=0 menu_live=0`；`macos-latest` job `152943443740`：`MACOS_HOST_PASS tests=31 ... menu_live=0 a11y_live=0 ct_live=0 runtime_clean=1`、`WINDOWS_STATIC_OK`；`ubuntu-latest` job `152943443837`：`C11_ROUNDTRIP_PASS tests=27 ... a11y_live=0 menu_live=0`、`WINDOWS_STATIC_OK`）。
  5. 执行 `gh pr merge native-menus-and-dnd --merge`（未传 `--delete-branch`）合入 `main`，经 `git fetch origin` 与 `gh pr view 6` 核实 PR `#6` 状态为 `MERGED`（`mergedAt=2026-12-15T22:00:32Z`），`origin/main` 已更新至合并提交 `0e8050f1c7291e15d8ac2a0aa0b19cb62f682554`；证据留存于 `docs/native-menus-and-dnd/evidence/cycle-5/m03_2_pr_ci_and_merge.txt`。
  6. 在设计文档圈计划表中将 `M-03` 标为 `待审`（不标 `已完成`），文档检查点提交留在 `native-menus-and-dnd` 分支供 `cycle=5` 独立验收者在 `origin/main` 干净克隆终验通过后由主 agent 按终态条款收口。
- **实际投入**：活动墙钟 `10m`（`05:51`–`06:01 +0800`，含本机验证、合并与文档 `~3m` 及远端三平台 GitHub Actions 等待 `~7m`），符合预计投入 `10–15m`；外部付费 `0 美元`。
- **对照预期的完成情况**：
  1. 合并最新 `origin/main` 并保持本机全量 `bash scripts/ci.sh` 与 `bash scripts/test-native-host-gate.sh` 零警告通过、`.mbti` 零漂移、`.deps/*` 零污染、队列文档未改动 → **已完成**（`docs/native-menus-and-dnd/evidence/cycle-5/m03_2_ci.txt`、`m03_2_gate.txt`）。
  2. PR `#6` 已转正、最终 HEAD `9db407a` 对应三平台 GitHub Actions 运行 `49656563695` 全部 `success` 且已执行 `gh pr merge native-menus-and-dnd --merge` 合入 `origin/main`（`0e8050f`）→ **已完成**（`docs/native-menus-and-dnd/evidence/cycle-5/m03_2_pr_ci_and_merge.txt`）。
  3. `docs/native-menus-and-dnd/evidence/cycle-5/` 证据齐全、`M-03` 已标为 `待审` 且已提交文档检查点 → **已完成**。
- **进度量的本步值及来源**：`未达成的编号要求项(down)` 建议记账为 **`0`**（`R1`–`R5` 已在前四圈达成，本步完成 `R6`——全量门禁、`.mbti` 同步、三平台 CI 全绿与 PR `#6` 合入 `origin/main`；最终数值待 `cycle=5` 验收者在 `origin/main` 干净克隆独立终验后裁定）。
- **下一步提案及理由**：提案由 `cycle=5` 独立验收者在 `origin/main`（`0e8050f1c7291e15d8ac2a0aa0b19cb62f682554`）的干净克隆上独立复验全量 `bash scripts/ci.sh`、`bash scripts/test-native-host-gate.sh` 与三平台 CI 运行 `49656563695` 核查；通过后将 `M-03` 标为 `已完成`（`milestones: 3/3`、`risks: 6/6`、`progress: 6, 5, 3, 2, 1, 0`）并裁定任务 `已完成`。
- **复评或换量提案**：无。
- **向主 agent 提过的问题及得到的回答**：无。
