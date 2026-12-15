# 验收记录：十万行窗口化列表表格树与高密度分栏滚动浮层控件（`split-and-virtual-table`）

> 当前轮次：`cycle 9` 独立验收完成（`M-02` 完整里程碑复验、契约 `C-2` 完整验证与 `R-02` 退休），结论：**`接受`**（在干净克隆 `_build/verify-cycle-9` @ `a15d5aa` / 修复代码 `b85ebb4` 上，`DEF-06` 与 `DEF-07` 均经独立负向资格化、结构性单点收口核验与 3 组三后端独立对抗探针 `C9-ADV-1..3` 正式**闭合**；`M-02` 全部验收命令、契约 `C-2` 与全量 7 步 `bash scripts/ci.sh` 在 `native`/`js`/`wasm-gc` 三后端及既有 C11/macOS/Windows 静态门禁零警告全绿；`M-02` 标为 **`已完成`**，`R-02` 标为 **`已退休`**，`milestones: 2/3`，`risks: 2/3`，`current-milestone: M-03`，`cycle: 9/6`，`progress: 未达成的编号要求项(down): 8, 7, 6, 6, 5, 5, 4, 3, 3, 1`，`next-step` 推进至 **`M-03.1`**）。

## 未闭合缺陷

当前里程碑 `M-03` 无未闭合缺陷（**`0` 项开放缺陷**）。

> `M-02` 里程碑已于 `cycle 9` 正式 **`已完成`**，其生命周期内检出的全部 4 项阻塞缺陷均已验证闭合（供追溯）：
> - **`DEF-04`**（已闭合 @ `cycle 6` / `01d8d2d`）：`SplitPane`/`ScrollView` 指针捕获所有权收口至 `src/widgets/common.mbt:136` 单一调用点；`cycle 9` 复核零退化。
> - **`DEF-05`**（已闭合 @ `cycle 7` / `20e7961`）：`ScrollView` 全路径悬停光标同步（含滑块跨界 `Cancel` 与隐藏根 `pointer_leave_viewport`）；`cycle 9` 复核零退化。
> - **`DEF-06`**（已闭合 @ `cycle 9` / `b85ebb4`）：`compute_overlay_placement_coords` 改按相对可用跨度 `safe_max - out_len > safe_min` 钳制，完整覆盖正/零/纯负原点与跨零视口（负向资格化回退 `448f9ef` 精确失败于 `src/widgets/overlay_test.mbt:1408`，还原后三后端 `26/26` 全绿，独立 1,728 组负/跨零视口扫频与实测负坐标副屏 `ContextMenu` 探针 `C9-ADV-1` 三后端全绿）。
> - **`DEF-07`**（已闭合 @ `cycle 9` / `b85ebb4`）：`Tooltip` 全量 5 处触发器存活与有效可见性检查收敛至单一权威内部入口 `Tooltip::is_trigger_live_and_visible`（`src/widgets/tooltip.mbt:235` 为全文件唯一 `is_effectively_visible` 调用点），`reposition()` 在 `Open`/`PendingOpen` 下遇到触发器或其祖先隐藏/脱离场景时立即以 `TriggerDisposed` 取消并返回 `None`（负向资格化回退 `448f9ef` 精确失败于 `src/widgets/overlay_test.mbt:1531`，还原后三后端 `26/26` 全绿，独立探针 `C9-ADV-2` 覆盖脱离父节点、滚动容器重定位、`PendingOpen` 取消后重显不复活、零延迟隐藏触发器忽略与 `on_close` 重入 `reposition()` 安全无副作用，三后端全绿）。

## 根因与范围

### `cycle 9` 干净克隆完整复验、负向资格化、独立对抗探针与 `R-02` 退休证据
- **干净克隆全量门禁**（`_build/verify-cycle-9` @ `a15d5aa` / 代码 `b85ebb4`，证据：`docs/split-and-virtual-table/evidence/cycle-9/verifier_ci.log`）：
  - 并行隔离边界：`git diff --name-only a70dbb5..a15d5aa` 仅含 `src/virtual/`、`src/widgets/` 与 `docs/split-and-virtual-table/`（`OUT_OF_BOUNDS=[]`）；
  - 单向无环依赖：`src/virtual/moon.pkg` 与 `src/widgets/moon.pkg` 零违规导入（`FORBIDDEN_DEPS=[]`，均不含 `fluxionlab/prism/app` 或 `_native`）；
  - 结构性不变量复核：全 `src/widgets/` 生产代码仅保留 `src/widgets/common.mbt:136` 唯一 `release_pointer_capture` 调用点、零 `flush_frame()` 调用、`src/widgets/tooltip.mbt:235` 唯一 `is_effectively_visible` 调用点；
  - 接口同步：`bash scripts/update-mbti.sh && git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti'` 退出码 `0`（`MBTI_EXIT=0`）；
  - `src/widgets` 三后端检查与测试：`moon check --deny-warn --target {native,js,wasm-gc} ./src/widgets` 零警告，`moon test --target {native,js,wasm-gc} ./src/widgets` 三后端均 `26/26` 全绿；
  - 仓库全量门禁：`bash scripts/ci.sh` 全 7 步 `11.223s` 退出码 `0` 零警告（`native 88/88`、`js 85/85`、`wasm-gc 85/85`、`C11_ROUNDTRIP_PASS tests=15`、`MACOS_HOST_PASS tests=16`、`WINDOWS_STATIC_OK`）；`M-01` 全部 26 项 `src/virtual` 与既有基线门禁零退化；
  - 上游只读零污染：`.deps/{delta,layout,locus}` 分别为 `77b41bb` / `c36d709` / `bb7d918`，全过程 `dirty=0`。
- **独立负向资格化**（证据：`docs/split-and-virtual-table/evidence/cycle-9/verifier_neg_qual.log`）：
  - 在干净克隆中将 `src/widgets/{overlay.mbt,tooltip.mbt}` 临时回退至 `448f9ef`，运行 `moon test --target native ./src/widgets`，精确在新增 `DEF-06` 与 `DEF-07` 回归测试目标断言失败（`src/widgets/overlay_test.mbt:1408` 与 `src/widgets/overlay_test.mbt:1531`，`24 passed, 2 failed`，`NEG_EXIT=2`）；还原至 `a15d5aa` 后恢复 `26/26` 全绿（`RESTORE_NATIVE_EXIT=0`）。
- **独立对抗探针与 `R-02` 退休验证**（证据：`docs/split-and-virtual-table/evidence/cycle-9/verifier_adversarial.log`）：
  - 在干净克隆中追加 3 组独立对抗测试并在 `native`/`js`/`wasm-gc` 三后端全部通过（`29/29`，`NATIVE_EXIT=0`、`JS_EXIT=0`、`WASM_EXIT=0`）：
    1. `C9-ADV-1`：4 个负原点/跨零视口 × 4 种尺寸（含超视口与精确等宽）× 9 锚点 × 12 方向 = `1,728` 组全量定位扫频零溢出零 `NaN`、精确等宽无误夹、以及纯负副屏 `(-800, -600, 800, 600)` 上实测 `ContextMenu` 右下角 `(-20, -20)` 翻转选区与 `(-750, -550)` 遮罩外点关闭全严零；
    2. `C9-ADV-2`：`Tooltip` 滚动容器内 `reposition()` 跟随世界坐标、`scene.remove_child` 脱离父节点后 `reposition()` 立即 `TriggerDisposed` 取消、`on_close` 回调重入 `reposition()` 安全返回 `None`、`PendingOpen` 隐藏后 `reposition()` 取消且重显不复活、以及零延迟隐藏触发器完全忽略；
    3. `C9-ADV-3`：`R-02` 端到端复合核验（奇数宽 `601.0` 水平 `SplitPane` @ `1.5x` 物理边缘 `0px` 裂缝闭合 + 负坐标 `(-300, -150)` 跨界拖拽 + 拖拽中途 `split_scope.dispose()` 即时归零 `active_captures == 0` + 全诊断严零）。
  - 结合 `cycle 5–8` 与本圈全量证据，`R-02` 全部不确定量已完全消除并正式标为 **`已退休`**，编号要求 4、5、6、7（本地封口部分）全部达成，未达成编号要求项由 `3` 降至 `1`（仅剩 `M-03` 编号要求 8）。

## 下一步要达成的结果

- **所属里程碑与步**：`M-03`（`开放`） / **`M-03.1`**（合并最新 `origin/main`、本地全绿验证、创建 PR 并确认远端三平台 CI 矩阵全绿、合入 `main` 并留存证据，将 `M-03` 标为 **`待审`**，待终验退休 `R-03` 并完成全任务）。
- **需成立的不变量、输入范围与判定标准**：
  1. **并行隔离与合入前零越界不变量（契约 `C-3` / 编号要求 7 & 8）**：
     - 合并 `origin/main` 前先核验本分支相对当前 `merge-base` 的改动面仅限 `src/virtual/`、`src/widgets/` 与 `docs/split-and-virtual-table/`，且 `src/virtual/moon.pkg` 与 `src/widgets/moon.pkg` 零反向依赖 `fluxionlab/prism/app` 或 `*_native`；
     - 同步最新主干必须使用 `git fetch origin && git merge --no-edit origin/main`（**严禁 rebase**）；若存在共享文件冲突须按仓库规则解决且不破坏并行分支（如 `Q-03`）或其他既有包/脚本。
  2. **本地全量门禁与远端三平台 CI 全绿不变量**：
     - 合并后在本地运行 `bash scripts/ci.sh` 全 7 步零警告通过且 `.deps/{delta,layout,locus}` 均 `dirty=0`；
     - 推送 `git push -u origin split-and-virtual-table` 后创建 PR（`gh pr create --base main --head split-and-virtual-table --fill`，若已存在则转正），采用非阻塞 SHA/length 轮询（切勿裸用 `until gh pr checks ...` 避免退出码 8 挂起）结合 `gh run watch "$RUN_ID" --exit-status` / `gh pr checks split-and-virtual-table` 确认 GitHub Actions `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台矩阵全部 `success`；
     - 三平台 CI 全绿后执行 `gh pr merge split-and-virtual-table --merge`（**严禁传 `--delete-branch`**，以免 worktree 内切换分支报错），确认 PR 状态为 `MERGED` 且 `origin/main` 已包含合并提交。
- **完成条件**：
  1. 完成合并前边界自检并留存日志于 `docs/split-and-virtual-table/evidence/cycle-10/`；
  2. 执行 `git fetch origin && git merge --no-edit origin/main`（不使用 rebase），运行 `bash scripts/ci.sh` 全 7 步零警告通过并留存日志；
  3. 推送 `origin split-and-virtual-table`，创建 PR 并实测确认 GitHub Actions `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台矩阵全部绿色通过，留存 PR 链接、`HEAD_SHA`、`RUN_ID`、`gh pr checks` 与 `gh run view` 证据；
  4. 执行 `gh pr merge split-and-virtual-table --merge`（不传 `--delete-branch`），确认 PR `MERGED` 与 `origin/main` 合并提交 SHA；
  5. 在 `docs/split-and-virtual-table/split-and-virtual-table.md` 中将 `M-03` 标为 **`待审`**，更新文末「工作者提案」与 `retro.md` 并提交推送至 `origin split-and-virtual-table`。
- **下一圈（`cycle 10`）可二元判定预期**：
  1. **【推进预期】** PR 已通过 GitHub Actions `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台矩阵全绿并以 `--merge` 合入 `origin/main`；独立验收者在 `origin/main` 干净克隆上复验 `bash scripts/ci.sh` 全 7 步零警告通过、亲自核验 `gh pr view`（`MERGED`）与 `gh run view` 三平台实测日志含 `src/virtual` 与 `src/widgets` 通过记录、边界与依赖零越界，正式将 `M-03` 标为 **`已完成`**、`R-03` 标为 **`已退休`**，未达成编号要求项由 `1` 降至 `0`，全任务状态进入 **`已完成`**。
  2. **【门禁预期】** 合并 `origin/main` 后本地与 `origin/main` 干净克隆 `bash scripts/ci.sh` 均退出码 `0` 零警告、`git diff` 改动面零越界（不含 `origin/main` 引入的上游提交）、`src/{virtual,widgets}/moon.pkg` 无违规依赖、`.deps/{delta,layout,locus}` 均 `dirty=0`、worktree 分支状态健康。
- **预计投入**：工作者活动墙钟约 `15–25 分钟`（含远端三平台 CI 排队与执行）；独立验收（`origin/main` 干净克隆终验与三平台 CI 日志核验）活动墙钟约 `4–6 分钟`。

## 门禁

- **当前应红 / 待达成**：
  - `split-and-virtual-table` 尚未合并最新 `origin/main` 并经 PR 三平台 CI 全绿合入 `main`（编号要求 8 未达成）。
- **本步完成应绿（`M-03.1` 标 `M-03` `待审`）**：
  - 合并前边界与依赖检查：改动面仅限 `src/virtual/`、`src/widgets/` 与 `docs/split-and-virtual-table/`，`src/{virtual,widgets}/moon.pkg` 均不含 `fluxionlab/prism/app` 或 `_native`；
  - `git fetch origin && git merge --no-edit origin/main` 成功且无越界改动；
  - `bash scripts/ci.sh`（全 7 步零警告通过，含三后端测试、C11 `15/15`、macOS `16/16`、`WINDOWS_STATIC_OK` 与 `.deps/*` 零污染校验）；
  - GitHub Actions `ci.yml` 三平台矩阵（`ubuntu-latest`、`macos-latest`、`windows-latest`）全部 `success`；
  - `gh pr merge split-and-virtual-table --merge` 成功且 `gh pr view` 显示 `MERGED`（不传 `--delete-branch`）。
- **不得退化**：
  - `M-01` 全部 26 项 `src/virtual` 三后端测试、`M-02` 全部 26 项 `src/widgets` 三后端测试、全部既有 `src/` / `src/wire/` / `src/app/` / `src/spine_native/` 及 C11 / macOS / Windows 宿主门禁。

## 工作者提案

（待 `M-03.1` 工作者完成检查点提交后填写。）
