# 验收记录：native-menus-and-dnd

## 未闭合缺陷

无未闭合缺陷（`cycle=5` 独立终验 `M-03.2`、PR `#6` 合并提交 `origin/main` @ `0e8050f1c7291e15d8ac2a0aa0b19cb62f682554` 及三平台 CI 运行 `49656563695` / `49658096674` 全部通过，裁定 **`已完成`**；里程碑 **`M-03`** 标为 **`已完成`**（`milestones: 3/3`），风险 **`R-01..R-06`** 全部 **`已退休`**（`risks: 6/6`），全部编号要求 **`R1..R6`** 与核心目标 **1、2、3** 达成（残余 `0`），进度量 `未达成的编号要求项(down)` 收敛为 `6, 5, 3, 2, 1, 0`，状态头已置为 `status: 已完成`、`cycle: 5/6`）。

## 根因与范围

- **本圈（`cycle=5`，核验 `M-03.2`、`M-03` 待审及任务终验）独立复验结果**：
  - **`origin/main` 干净克隆独立终验**：先 `git fetch origin` 确认 `origin/main == 0e8050f1c7291e15d8ac2a0aa0b19cb62f682554`，在 `_build/verify-cycle-5` 检出 `origin/main` 干净克隆并显式传入只读上游路径执行 `ensure-deps.sh`（复验结束后已彻底删除 `_build/verify-cycle-5` 且工作树无未跟踪残留）。全量独立复验退出码均为 `0`：
    - 包边界与改动范围：`diff e8ce15c..0e8050f` 严格限定于 `src/{shell,wire,app,spine_native}/`、`platforms/{shared,macos,windows}/`、`scripts/test-native-hosts.sh` 与 `docs/native-menus-and-dnd/`；`origin/main..HEAD`（`671ab2a`）仅含 `docs/native-menus-and-dnd/` 下 4 个文档/证据文件；`src/shell/moon.pkg` 仅依赖 `delta`/`locus`/`focus`/`wire`（无 `app` 或 `*_native` 反向导入）；根包 `src/moon.pkg` 保持纯同构门面；队列文档 `docs/prism/prism.md` 未被改动。
    - 格式、接口与上游只读性：`moon fmt --check ./src README.mbt.md` 通过、`bash scripts/update-mbti.sh` 后 `git diff --exit-code` 为空（`.mbti` 零漂移）、三上游 `.deps/{delta,layout,locus}` `git status --porcelain` 均为 `0` 行脏文件。
    - 全量 `bash scripts/ci.sh`（`21.9s`）与 `bash scripts/test-native-host-gate.sh` 零警告通过：
      - `moon check --deny-warn`（`native`/`js`/`wasm-gc`）全部零警告；
      - `native` `163/163`、`js` `160/160`、`wasm-gc` `160/160` 全部通过；
      - `C11_ROUNDTRIP_PASS tests=27 moonbit_init=1 bytes_rc=184/184 active_sessions=0 active_windows=0 runtime_clean=1 a11y_live=0 menu_live=0`；
      - `MACOS_HOST_PASS tests=31 moonbit_init=1 bytes_rc=362/362 active_sessions=0 active_windows=0 menu_live=0 a11y_live=0 ct_live=0 runtime_clean=1`（含原生 `NSApp.mainMenu`/弹出 `NSMenu`/`performKeyEquivalent:` 禁用拦截、多窗口隔离、`NSDraggingDestination` 圆角/滚动裁剪与 `AUTO/Metal` & `CG-fallback` 局部像素脏区及中文路径/Emoji 载荷实测）；
      - `WINDOWS_STATIC_OK` 与 `Native host gate self-tests passed`。
  - **独立远端 PR 与三平台 GitHub Actions 核查**：
    - `gh pr view 6` 核实 PR `#6`（`native-menus-and-dnd` -> `main`）`state=MERGED`、`isDraft=false`、`headRefOid=9db407a824d9faca2cee07fefa16a5679a8ca5af`、`mergeCommit=0e8050f1c7291e15d8ac2a0aa0b19cb62f682554`、`mergedAt=2026-12-15T22:00:32Z`。
    - `gh run view 49656563695`（`pull_request` on `9db407a`）及逐 job 日志核实三平台全部 `conclusion=success`：
      - `check (ubuntu-latest)`（job `152943443837`）：`163/163` native、`160/160` js、`160/160` wasm-gc、`C11_ROUNDTRIP_PASS tests=27 ... runtime_clean=1 a11y_live=0 menu_live=0`、`WINDOWS_STATIC_OK`、`All prism CI gates passed`。
      - `check (macos-latest)`（job `152943443740`）：`163/163` native、`160/160` js、`160/160` wasm-gc、`C11_ROUNDTRIP_PASS tests=27 ... a11y_live=0 menu_live=0`、`MACOS_HOST_PASS tests=31 ... menu_live=0 a11y_live=0 ct_live=0 runtime_clean=1`、`WINDOWS_STATIC_OK`、`All prism CI gates passed`。
      - `check (windows-latest)`（job `152943443221`）：`163/163` native、`160/160` js、`160/160` wasm-gc、`C11_ROUNDTRIP_PASS tests=27 ... a11y_live=0 menu_live=0`、`WINDOWS_HOST_PASS tests=31 moonbit_init=1 bytes_rc=381/381 active_sessions=0 active_windows=0 hmenu_live=0 haccel_live=0 drop_target_live=0 uia_live=0 dw_live=0 runtime_clean=1`、`All prism CI gates passed`。
    - 额外核实合入 `main` 后的 `push` 事件运行 `49658096674`（`headSha=0e8050f`）三平台 job（`152948951035` / `152948951497` / `152948951639`）亦全部 `conclusion=success`。
- **核心目标与契约终验核对**：
  - **核心目标 1 / 契约 C1**（声明式响应式原生菜单与加速键双端同步）：三后端 + C11 + macOS + Windows 全部通过，残余 `0`。
  - **核心目标 2 / 契约 C2**（裁剪与滚动感知的操作系统级拖放精确命中路由）：`VirtualHost` + macOS `NSDraggingDestination` + Windows COM `IDropTarget` 全部通过（含圆角/滚动零误命中、局部像素高亮与移出擦除、中文路径与 Emoji 代理对 100% 一致），残余 `0`。
  - **核心目标 3 / 契约 C3**（零泄漏生命周期与三平台 CI 合入闭环）：全链路诊断与原生句柄计数归零，三平台 CI 双重全绿，`origin/main` 干净克隆复验通过，残余 `0`。

## 下一步要达成的结果

- **任务已达到终态（`status: 已完成`）**：全部里程碑 `M-01..M-03` 已完成、全部风险 `R-01..R-06` 已退休、全部核心目标与编号要求 `R1..R6` 零残余通过。
- **交回主 agent 执行终态收口**：
  1. 按「运行记录」条款在 `docs/native-menus-and-dnd/retro.md` 补充终态总结并向用户报告。
  2. 按任务特定说明第 1、2 条将 `docs/native-menus-and-dnd/` 终态记录提交落盘（确认工作树干净），合入并推送至 `main`，再启动队列接力新会话。

## 门禁

- **最终核验全部通过（`origin/main` @ `0e8050f1c7291e15d8ac2a0aa0b19cb62f682554`）**：
  - `moon fmt --check ./src README.mbt.md`（通过）
  - `bash scripts/update-mbti.sh` 且 `git diff --exit-code`（通过，`.mbti` 零漂移）
  - `bash scripts/ci.sh`（退出码 `0`，`21.9s`：Native `163/163`、JS `160/160`、Wasm-GC `160/160`、C11 `27/27` `a11y_live=0` `menu_live=0` `runtime_clean=1`、macOS `31/31` `menu_live=0` `a11y_live=0` `ct_live=0` `runtime_clean=1`、`WINDOWS_STATIC_OK`，`.deps/*` 零污染）
  - `bash scripts/test-native-host-gate.sh`（退出码 `0`）
  - GitHub Actions 三平台矩阵：PR `#6` 运行 `49656563695`（`9db407a`）与 `main` push 运行 `49658096674`（`0e8050f`）`ubuntu-latest`、`macos-latest`、`windows-latest`（`WINDOWS_HOST_PASS tests=31 ... hmenu_live=0 haccel_live=0 drop_target_live=0 uia_live=0 dw_live=0 runtime_clean=1`）全部 `conclusion=success`

## 工作者提案

（任务已终态完成，本段保留供协议结构完整。）
