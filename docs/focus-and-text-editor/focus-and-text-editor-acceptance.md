# 验收记录：focus-and-text-editor（Q-03）

## 未闭合缺陷

当前里程碑（`M-03`）未闭合阻塞缺陷：**`0` 项**。

- 上一里程碑 **`M-02`（`src/editor/`）已于 `cycle 7` 验收通过并标为 `已完成`**，风险 `R-02` 标为 `已退休`（`milestones: 2/3`、`risks: 2/3`、`progress: 1`）。
- `M-02` 全部 6 项历史阻塞缺陷已闭合并独立复验：
  - `DEF-05`（已闭合 @ `35d2e07`）、`DEF-06`（已闭合 @ `35d2e07`）、`DEF-07`（已闭合 @ `35d2e07`，结构性收束）、`DEF-08`（已闭合 @ `35d2e07`，结构性收束）；
  - **`DEF-09`（已闭合 @ `46d5d11`，`DEF-08` 跨层复发结构性收束）**：`move_up_with_layout`/`move_down_with_layout` 与 `TextEditorView::handle_pointer_down` 统一经 `finalize_composition_for_edit()` 门控，全包携带外部坐标/`TextRange`/`ShapedTextId` 的入口 0 处裸调用 `unmark_text()`；`set_text`/`apply_external_text(Applied)` 即时释放拖拽捕获，且 `drag_edit_version` + `is_drag_state_stale()` 兜底直接态修改与拖拽期插入/IME 组合；
  - **`DEF-10`（已闭合 @ `46d5d11`，按 `cycle 6` 独立复评裁定方案 A）**：左键拖拽期间同 `pid` 非左键 `Down` 及异 `pid` 任意 `Down`/`Up`/`Cancel` 不干扰左键拖拽捕获与选区；同 `pid` 非左键 `Up` 绝不命中测试或篡改选区，同时同步清零 `dragging_pointer` 与只读上游 `@locus.PointerRouter`（`captured_node == None`）终态一致（零裂脑）。

## 根因与范围

- **本圈（`cycle 7`）干净克隆独立复验摘要**（证据：`docs/focus-and-text-editor/evidence/cycle-7/verify_cycle7_independent.log`）：
  - 在最后提交 `ebfed48`（代码 `46d5d11`）的干净克隆 `_build/verify-cycle-7` 上完整复跑 `M-02` 全套门禁：
    - `C-2`：`./src/editor` 三后端（`native`/`js`/`wasm-gc`）`--deny-warn` 0 警告、`26/26` 单测全绿（`C2_EXIT=0`）；
    - `M-01` 非退化：`./src/focus` 三后端 `--deny-warn` 0 警告、`16/16` 单测全绿（`M01_EXIT=0`）；
    - `C-3` 本地强隔离：`git diff --name-only origin/main...ebfed48` 越界文件 `OUT_OF_BOUNDS=[]`，`src/{focus,editor}/moon.pkg` 禁止导入 `FORBIDDEN=[]`，复评前失效草稿 `evidence/cycle-6/` 已清理（`CYCLE6_DIR_EXISTS=no`），`.deps/{delta,layout,locus}` 全干净；
    - 全仓 `bash scripts/ci.sh` 全 7 步零警告通过（`CI_EXIT=0`：`native 78/78`、`js 75/75`、`wasm-gc 75/75`、`C11_ROUNDTRIP_PASS tests=15`、`MACOS_HOST_PASS tests=16`、`WINDOWS_STATIC_OK`）。
  - **独立静态审计、先红后绿与负向变异复核**：
    - 独立扫描 `src/editor/state.mbt` 与 `src/editor/view.mbt` 全部 `unmark_text` / `finalize_composition_for_edit` 调用点，确认携带外部坐标/`TextRange`/`ShapedTextId` 入口 0 处绕过；
    - 独立切回 `c6e413c` 代码配合 `46d5d11` 测试复跑，`DEF-09a`/`DEF-09b`/`DEF-09c`/`DEF-10 (Scheme A)` 4/4 在目标断言稳定失败（`22/26`, `IND_RED_BEFORE_FIX_EXIT=2`）；
    - 独立执行 3 组定向负向变异（`move_down_with_layout` 绕过门控、`handle_pointer_up` 移除 `DEF-10` 非左键判断、`is_drag_state_stale` 失效），3/3 精准触发对应回归单测失败（`exit=2`），还原后 `26/26` 通过；
    - 独立新增 3 组深化对抗测试（`ADV7-1` 拖拽中途 `insert_text`/`set_marked_text`/直接 `state().set_text+Up` 与 `extend_selection=true` 上下视觉行高版本同步、`ADV7-2` 同基线版本延迟同步点击提交正常定位与捕获、`ADV7-3` 异 `pid` `Middle`/`Cancel` 隔离及同 `pid` 右键抬起后新左键拖拽完整恢复），三后端 `29/29` 全绿（`ADV7_3BACKEND_EXIT=0`）。
  - 临时克隆 `_build/verify-cycle-7` 已彻底清理（`CLEANUP_DONE=yes`）。

## 下一步要达成的结果

- **目标里程碑与步**：`M-03` / `M-03.1`（新起工作者执行：合入最新 `origin/main`、通过本地全套门禁与边界检查、推送分支并创建 PR 获 `ubuntu-latest` / `macos-latest` / `windows-latest` 三平台 CI 全绿后合入 `origin/main`，退休风险 `R-03`，标 `M-03` 为 `待审`）。
- **必须成立的不变量、输入范围与判定标准**：
  1. **不变量 1（同步最新 `origin/main` 且保持并行强隔离边界，核心目标 3 / R8 / D-01 / C-3）**：
     - 在隔离 worktree `/Users/draco/Work/fluxionlab/prism/focus-and-text-editor`（分支 `focus-and-text-editor`）执行 `git fetch origin && git merge --no-edit origin/main`（**严禁 rebase**；若存在并发合入如 `Q-04`，按仓库规则解决冲突并严守零越界边界）；
     - 合并后核对本分支相对最新 `origin/main` 引入的变更仅限 `src/focus/`、`src/editor/` 与 `docs/focus-and-text-editor/`（`git diff --name-only origin/main...HEAD | grep -vE '^(src/focus/|src/editor/|docs/focus-and-text-editor/|$)'` 为空输出），`src/{focus,editor}/moon.pkg` 禁止导入数为 `0`，`.deps/{delta,layout,locus}` 零污染。
  2. **不变量 2（合并后本地全仓门禁全绿，C-1 / C-2 / C-3）**：
     - 合并 `origin/main` 后本地运行 `bash scripts/ci.sh` 全 7 步零警告退出码 `0`（含格式化检查、`.mbti` 零漂移、`native`/`js`/`wasm-gc` 三后端 `--deny-warn` 与全量测试、原生 C11/macOS 宿主测试、Windows 静态检查及 `.deps/*` 零污染），并将日志留存至 `docs/focus-and-text-editor/evidence/cycle-8/`。
  3. **不变量 3（PR 创建、无挂起三平台 CI 实测全绿与安全合入 `origin/main`，核心目标 3 / R8 / D-09 / R-03）**：
     - 推送分支 `git push -u origin focus-and-text-editor` 并创建 PR（未建 PR 时 `gh pr create --base main --head focus-and-text-editor --fill`，若已是草稿 PR 则 `gh pr ready focus-and-text-editor`）；
     - 严格按 `D-09` 防挂起约定等待远端检查注册与完成：先轮询 `gh pr checks focus-and-text-editor --json name --jq 'length'` 非零或按 `HEAD` SHA 轮询 `RUN_ID=$(gh run list --branch focus-and-text-editor --commit "$(git rev-parse HEAD)" --limit 1 --json databaseId --jq '.[0].databaseId')` 非空，再执行 `gh run watch "$RUN_ID" --exit-status` 并复核 `gh pr checks focus-and-text-editor`（**严禁**裸跑 `until gh pr checks focus-and-text-editor >/dev/null 2>&1`）；
     - 确认 `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台矩阵全部 `success`（若任一平台失败，用 `gh run view --log-failed` 定位修复、复跑本地 `bash scripts/ci.sh` 后重推直至三平台全绿）；
     - 三平台全绿后执行 `gh pr merge focus-and-text-editor --merge`（**严禁传 `--delete-branch`** 以免 worktree 内切回 `main` 报错），并确认远端 `origin/main` 已包含合并提交（`git fetch origin` 后验证 `gh pr view focus-and-text-editor --json state,mergeCommit` 为 `MERGED`）；
     - 在 `docs/focus-and-text-editor/evidence/cycle-8/` 留存合并后边界/依赖检查日志、本地 `bash scripts/ci.sh` 日志、PR 编号/状态与三平台 CI `run_id` / 检查结果日志（注意：合入 `origin/main` 后再落盘文档检查点提交，或按需同步提交记录，确保 `M-03` 标为 `待审` 且验收提案完整）。
- **完成条件**：
  - `origin/main` 已合入 `focus-and-text-editor` 的 PR（`state == MERGED`），且合并前对应的三平台 GitHub Actions CI（`ubuntu-latest`、`macos-latest`、`windows-latest`）全部 `success`；
  - 变更边界 `0` 越界、禁止导入 `0` 条、本地 `bash scripts/ci.sh` 退出码 `0`、`.deps/*` 零污染；
  - `docs/focus-and-text-editor/evidence/cycle-8/` 留存完整证据；
  - 在设计文档将 `M-03` 标为 `待审`，提交检查点并在本文件末尾更新「工作者提案」。
- **下一圈可二元判定的预期（供 `cycle 8` 验收者逐条核对）**：
  1. PR 已通过 `gh pr merge focus-and-text-editor --merge` 合入 `origin/main`（`state == MERGED`），对应 GitHub Actions 三平台矩阵（`ubuntu-latest`、`macos-latest`、`windows-latest`）全部 `success`，且该合并引入的变更相对于合入前基线无任何越界文件或禁止导入。
  2. 在 `origin/main` 的干净克隆上执行 `ensure-deps.sh` 后，独立复跑 `C-1`（`./src/focus` 三后端）、`C-2`（`./src/editor` 三后端）、`C-3`（依赖/边界检查）与全仓 `bash scripts/ci.sh` 全部退出码 `0`、零警告、`.deps/*` 零污染。
  3. 进度量 `未达成的编号要求项(down)` 由 `1` 降至 `0`（R8 达成），风险 `R-03` 退休（`risks: 3/3`），里程碑 `M-03` 转为 `已完成`（`milestones: 3/3`），且最终终态核验全部通过、状态头转为 `已完成`。
- **预计投入**：新起工作者 `M-03.1` 活动墙钟 `8–15m`（含远端三平台 CI 运行等待），`cycle 8` 独立验收者 `4–5m`。

## 门禁

- **当前应红（尚未达成）**：
  - `focus-and-text-editor` 尚未与最新 `origin/main` 合并，尚未创建并合入 PR，且尚无 `ubuntu-latest`/`macos-latest`/`windows-latest` 三平台 GitHub Actions CI `success` 记录。
- **完成应绿**：
  - `git diff --name-only origin/main...HEAD | grep -vE '^(src/focus/|src/editor/|docs/focus-and-text-editor/|$)'`（合入前核对为空输出，0 条越界）
  - `grep -E '"fluxionlab/prism/(app|[^"]*_native|ffi)|"fluxionlab/headless' src/focus/moon.pkg src/editor/moon.pkg`（空输出，0 条禁止导入）
  - `bash scripts/ci.sh`（退出码 `0`，全 7 步零警告通过）
  - `gh pr view focus-and-text-editor --json state,mergeCommit`（`MERGED`）且 `gh run view <run_id>` 三平台（`ubuntu-latest`、`macos-latest`、`windows-latest`）全部 `success`
  - 验收者在 `origin/main` 干净克隆上复跑 `bash scripts/ci.sh` 退出码 `0`
- **不得退化**：
  - 已完成里程碑 `M-01`（`./src/focus` 三后端 `--deny-warn` 与 `16/16` 单测）、`M-02`（`./src/editor` 三后端 `--deny-warn` 与 `26/26` 单测，含 4K 光标闪烁单微脏区零重测量、`R-02` 复合回归及 `DEF-05..DEF-10` 回归）以及全仓 `bash scripts/ci.sh` 全 7 步（含 `C11_ROUNDTRIP_PASS tests=15`、`MACOS_HOST_PASS tests=16`、`WINDOWS_STATIC_OK`、`.deps/{delta,layout,locus}` 零污染）。

## 工作者提案

- **本步完成内容（`M-03.1`）**：
  1. 先提交 `cycle 7` 验收与派发遗留文档改动（`3fe9fe5`），再按 `D-01` / 规范执行 `git fetch origin && git merge --no-edit origin/main`（无 rebase、零冲突，合并提交 `fa035bb` 引入 `origin/main` 的 `a70dbb5`）。
  2. 合并后完整复跑并留存本地门禁：
     - `C-3` 强隔离与依赖检查（`docs/focus-and-text-editor/evidence/cycle-8/c3_boundary_and_deps.log`）：`git diff --name-only origin/main...fa035bb` 越界文件 `OUT_OF_BOUNDS=[]`（0 条），`src/{focus,editor}/moon.pkg` 禁止导入 `FORBIDDEN=[]`（0 条），`.deps/{delta,layout,locus}` 均干净。
     - `C-1` 与 `C-2` 三后端（`docs/focus-and-text-editor/evidence/cycle-8/c1_c2_packages.log`）：`./src/focus` 三后端 `--deny-warn` 0 警告且 `16/16` 全绿，`./src/editor` 三后端 `--deny-warn` 0 警告且 `26/26` 全绿（`C1_C2_EXIT=0`）。
     - 全仓 `bash scripts/ci.sh`（`docs/focus-and-text-editor/evidence/cycle-8/ci_full.log`）：全 7 步零警告退出码 `0`（`native 78/78`、`js 75/75`、`wasm-gc 75/75`、`C11_ROUNDTRIP_PASS tests=15`、`MACOS_HOST_PASS tests=16`、`WINDOWS_STATIC_OK`、`.deps/*` 零污染）。
  3. 推送分支 `focus-and-text-editor`（`fa035bb`）并创建 PR #2（`https://github.com/fluxionlab/prism/pull/2`），按 `D-09` 防挂起约定检索 `RUN_ID=49536859056`（`https://github.com/fluxionlab/prism/actions/runs/49536859056`）并执行 `gh run watch 49536859056 --exit-status`，三平台矩阵全部一次 `success`：
     - `check (macos-latest)`（Job `152515324876`，`1m34s`，`success`）
     - `check (ubuntu-latest)`（Job `152515325714`，`1m5s`，`success`）
     - `check (windows-latest)`（Job `152515325361`，`1m40s`，`success`）
  4. 三平台全绿后执行 `gh pr merge focus-and-text-editor --merge`（未传 `--delete-branch`），并执行 `git fetch origin` 核验：`gh pr view focus-and-text-editor` 为 `MERGED`（`mergeCommit: 27e2517d93f76ab8e25d51e784ff639fec9989ea`，`mergedAt: 2026-12-15T12:13:02Z`），`git diff --name-only 27e2517^1 27e2517` 越界文件 `MERGED_OUT_OF_BOUNDS=[]`（证据：`docs/focus-and-text-editor/evidence/cycle-8/pr_ci_checks.log`）。
  5. 已将里程碑 `M-03` 标为 `待审`，并提交本步文档/提案检查点。
- **实际投入**：活动墙钟约 5 分钟（其中远端三平台 CI 运行 `1m48s`）；外部付费验证消耗 `0 美元`。
- **对照预期的完成情况**：
  - 不变量 1（同步最新 `origin/main` 且 0 越界 / 0 禁止导入 / `.deps/*` 零污染）：自查已达成（`fa035bb` 零冲突合入 `a70dbb5`，`OUT_OF_BOUNDS=[]`、`FORBIDDEN=[]`、`.deps/*` 全干净）。
  - 不变量 2（合并后本地 `bash scripts/ci.sh` 全 7 步零警告退出码 `0`）：自查已达成（`CI_EXIT=0`）。
  - 不变量 3（PR 创建、按 `D-09` 防挂起等待三平台 CI 全绿并 `--merge` 合入 `origin/main`）：自查已达成（PR #2 `MERGED` @ `27e2517`，run `49536859056` 三平台全部 `success`，`MERGED_OUT_OF_BOUNDS=[]`）。
- **进度量本步值及来源**：`未达成的编号要求项(down)` 自测为 **`0`**（来源：R1–R4 于 `M-01` 达成，R5–R7 于 `M-02` 达成，R8 对应的并行隔离、本地 `ci.sh`、PR #2 三平台 CI 全绿与合入 `origin/main` 均已于本步取得实证，待 `cycle 8` 独立验收者在 `origin/main` 干净克隆上最终复验并判定）。
- **下一步提案及理由**：提请 `cycle 8` 独立验收者在 `origin/main`（`27e2517`）的干净克隆上独立复验 `C-1`、`C-2`、`C-3`、全仓 `bash scripts/ci.sh` 与 PR #2 / run `49536859056` 三平台 CI 记录；若全部通过，将 `R-03` 标为 `已退休`（`risks: 3/3`）、`M-03` 标为 `已完成`（`milestones: 3/3`）、进度量记为 `0`，并置状态头为 `已完成` 结束任务。
- **复评或换量提案**：无。
- **向主 agent 提过的问题及得到的回答**：无。
