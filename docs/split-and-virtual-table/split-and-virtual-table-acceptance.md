# 验收记录：十万行窗口化列表表格树与高密度分栏滚动浮层控件（`split-and-virtual-table`）

> 当前轮次：`cycle 1` 独立验收完成，结论：**`不接受`**（`M-01.1` 检出阻塞性实现缺陷 `DEF-01`，`M-01` 保持 `开放`，`next-step` 仍指向 `M-01.1`）。

## 未闭合缺陷

### `DEF-01`（阻塞 · 范围内）：跨补丁批次 `SetAt` 重引入已挂载 key 丢弃 `item_atom` 更新，且 `apply_splice` 等补丁路径中途触发同步 effect 暴露撕裂态

- **现象**：
  1. 在 `QueueScheduler` 批处理模式下，同一批次内先经 `Splice` / `SetAt` / `Clear` 移除已挂载的业务 key `K`，再经 `SetAt` 以新数据重新引入 `K`（`new_key != old_key`）并 `flush()` 时，`reconcile()` 复用已有行作用域但 `row.item_atom` 永久停留在旧值，导致行渲染内容与高度失真，并在下一次 `sync_layout()` 时被 `sync_measured_heights()` 将旧布局高度反写覆盖 `FenwickHeights`。
  2. 在同步 `VirtualList::apply_patch(Splice)`（同批删后重插已挂载 key）路径下，`apply_splice` 在更新 `self.keys`、`self.items_mirror`、尾部 `self.key_to_index`、`self.heights` 与滚动锚点之前即触发 `row.item_atom.set` / `row.index_atom.set`，使绑定于 `ctx.item` 的同步 effect 观测到半更新的撕裂状态（`item_count() == 2` 而非 `3`、`index_of_key` 仍指向旧尾部下标）。
- **当前失败证据**（干净克隆 `_build/verify-cycle-1` @ `2e8b7ed`，完整输出见 `docs/split-and-virtual-table/evidence/cycle-1/verifier_adversarial_repro.log`）：
  - `ADVERSARIAL_A`（`QueueScheduler` 同批 `Splice` 删 key `0` + `SetAt` 重引入 key `0`）：`FAILED: Some("row-0-v1") != Some("row-0-v2-reintroduced")`
  - `ADVERSARIAL_B`（`QueueScheduler` 同批 `SetAt` 暂替换 key `10` + `SetAt` 重引入 key `10`）：`FAILED: Some("k10-v1") != Some("k10-v2")`
  - `ADVERSARIAL_C`（直接 `apply_patch(Splice)` 同步 effect 读取 `list.item_count()`）：`FAILED: [2] != [3]`
- **源码位置**：
  - `src/virtual/virtual_list.mbt` L695-702（`apply_splice` 循环中途写 `item_atom`/`index_atom`）
  - `src/virtual/virtual_list.mbt` L742-759（`apply_set_at` 在 `new_key != old_key` 分支遗漏同步 `mounted_rows.get(new_key)`，且 `new_key == old_key` 分支在 `heights.update` 与 `apply_anchor` 之前提前写 `item_atom`）
  - `src/virtual/virtual_list.mbt` L854-865（`apply_replace_all` 在 `apply_anchor` 之前提前写 `item_atom`/`index_atom`）
- **阻塞判断**：**阻塞（范围内）**。

## 根因与范围

### `DEF-01` 缺陷卡片分析

- **根因机制与模块**：`多副本漂移` · `src/virtual`（同一「数据镜像变更 → 存续挂载行 `item_atom` / `index_atom` 响应式传播」逻辑被分散手写在 `apply_splice`、`apply_set_at`、`apply_replace_all` 三处补丁分支中，造成 `apply_set_at` 的 `new_key != old_key` 分支遗漏传播，且各分支在镜像/高度/锚点尚未全部提交时过早触发同步 reactive 通知）。
- **能否在任务基线上复现**：否（任务基线 `a70dbb5` 不存在 `src/virtual/`，该缺陷位于 `M-01.1` 新建代码中）。
- **逃逸证明**：在修复前代码（`59ec82f` / `2e8b7ed`）的干净克隆 `_build/verify-cycle-1` 上独立复跑工作者声称通过的全部验收命令（`moon test --target {native,js,wasm-gc} ./src/virtual` 12/12 与 `bash scripts/ci.sh` 全 7 步 48/45/45/15/16 全绿）：**没有相关测试**——既有 `virtual_list_test.mbt` 的 `QueueScheduler` 用例每次变更后均立即 `scheduler.flush()`，未覆盖同一队列批次内跨补丁删除后由 `SetAt` 重引入已挂载 key 的组合，也未覆盖直接 `apply_patch` 时同步 effect 读取 `VirtualList` 一致性的场景。
- **逃逸类别与补救**：**B 用例不足**（同时涉及结构性多副本写者，按「复现与结构性修改」须在当前里程碑消除多处分散传播机制，收敛为单一权威的提交后传播路径，并补齐覆盖全部跨补丁批处理重引入/删除组合与同步 effect 一致性的三后端回归测试）。
- **同类普查**：核查 `src/virtual/virtual_list.mbt` 全部 5 种 `ListPatch`（`Splice`、`SetAt`、`Reorder`、`ReplaceAll`、`Clear`）、批处理入口 `handle_incoming_patches`、直接入口 `apply_patch` 以及 `reconcile` 中全部 `item_atom` / `index_atom` 写者：
  1. `apply_splice` L695-702：在 `self.keys`、`self.items_mirror`、尾部 `self.key_to_index`、`self.heights` 与 `apply_anchor` 提交前中途触发 `item_atom.set` / `index_atom.set`；
  2. `apply_set_at` L742-749（`new_key != old_key`）：当同批先前补丁（`Splice` / `SetAt` / `Clear`）移除某已挂载 key 且本条 `SetAt` 重新引入该 key 时完全遗漏更新其 `item_atom`；
  3. `apply_set_at` L751-759（`new_key == old_key`）与 `apply_replace_all` L854-865：在 `heights.update` / `apply_anchor` 完成前提前触发 `item_atom.set`；
  4. 批处理内先 `SetAt(k)` 再 `Splice` 删除 `k` 时，旧实现还会对即将卸载的 `k` 触发多余的 `item_atom.set`；
  5. 另独立抽查 `FenwickHeights`（`0.0` 行高、`y == 0.0`、`NaN`/`Inf`、100k 行）、双矩阵 `W_children` 零二次扣除（变异验证必红）、重复 key 4 入口（变异验证 `apply_set_at` 必红）、`scale_factor` `1.0`/`1.5`/`2.0` 收敛、全挂载逐框一致、`1,000` vs `100,000` 行上界与 Pinned 零重建、以及并行边界与 `.deps/*` 零污染，均未检出其他缺陷。
- **复现判断**：首次发现（`cycle 1` 首检，无历史复发）。
- **阻塞判断依据（概念 8）**：缺陷位于 `M-01.1` 新建产品代码 `src/virtual/virtual_list.mbt` 中，直接违反核心目标 1、编号要求 1（`RxList` 全量 `ListPatch` 增量消费，残余容忍 `0`）与 `D-03`，且将在 `M-01.2` 被 `VirtualTable` / `VirtualTree` 直接复用，必须在本步闭合后方可推进。

## 下一步要达成的结果

- **所属里程碑与步**：`M-01`（`src/virtual/` 竖切） / `M-01.1`（修复 `DEF-01` 后保持 `M-01` 为 `开放`，待验收通过后再推进 `M-01.2`）。
- **需成立的不变量与范围**：
  1. **单一权威的提交后响应式传播（结构性消除 `DEF-01`）**：`VirtualList` 内对存续已挂载行 `item_atom` / `index_atom` 的更新须收口到单一权威位置，禁止分散在各补丁镜像变更中途触发；镜像字段（`keys`、`items_mirror`、`key_to_index`、`heights`）与视觉滚动锚点（`scroll_y`）须先全部提交完毕，且离屏/已删除行完成卸载后，再向存续已挂载行派发最终的 `item_atom` / `index_atom` 更新。
  2. **跨补丁批处理全组合一致性（编号要求 1、`D-03`）**：在 `QueueScheduler` 批处理模式下，任意将已挂载 key 移除后于同一批次内重新引入的补丁组合——至少覆盖 `Splice` 删 + `SetAt` 重引入、`SetAt` 替换 + `SetAt` 重引入、`Clear` + `Splice` / `SetAt` 重引入，以及先 `SetAt` 改值后同批 `Splice` 删除（被删行不得收到多余更新且卸载严零）——`flush()` 后所有存续行必须保留原 `OwnerScope`（重建计数 `== 0`）并收到最终 `item` 与 `index`、同步更新后的布局高度与 `FenwickHeights` 一致，无陈旧数据残留。
  3. **同步补丁下的无撕裂观察保证**：通过 `RxList` 订阅及直接调用 `VirtualList::apply_patch`（覆盖 `Splice` 同批删后重插、`SetAt`、`ReplaceAll`）触发的同步 row effect 在回调中读取 `item_count()`、`index_of_key(...)`、`row_offset(...)`、`scroll_y()` 时，必须观测到完全提交后的一致状态（而非循环中途的半更新状态）。
  4. **不退化全部既有 `M-01.1` 不变量**：保持 `FenwickHeights`、`1,000` vs `100,000` 行常数上界、小规模全挂载逐框一致、Pinned 离屏恢复零重建、重复 key 4 入口原子拒绝、`DISPOSING` 守卫、全诊断严零清理、并行改动面隔离（仅 `src/virtual/` 与 `docs/split-and-virtual-table/`）及三后端零警告通过。
- **完成条件**：
  1. 结构性修复 `DEF-01` 并在 `src/virtual/virtual_list_test.mbt` 新增先红后绿回归测试，覆盖上述全部跨补丁重引入/删除批处理组合与直接 `apply_patch` 同步 effect 一致性断言；
  2. 若公开接口有变同步 `src/virtual/pkg.generated.mbti`（`bash scripts/update-mbti.sh` 零漂移）；
  3. `bash scripts/ci.sh` 在 `native`、`js`、`wasm-gc` 三后端及既有原生门禁零警告全绿，改动面严格仅限 `src/virtual/` 与 `docs/split-and-virtual-table/`，提交新检查点并推送至 `origin split-and-virtual-table`，在文末更新「工作者提案」（附修复前红/修复后绿证据路径）。
- **下一圈（`cycle 2`）可二元判定预期**：
  1. **【推进预期】** `DEF-01` 全部复现用例（`QueueScheduler` `Splice`+`SetAt`、`SetAt`+`SetAt`、`Clear`+`SetAt`/`Splice` 重引入及直接 `apply_patch(Splice)` 同步 effect 一致性）在 `native`/`js`/`wasm-gc` 三后端 100% 通过，且 `src/virtual/virtual_list.mbt` 中 `item_atom` 更新已收敛至单一提交后传播路径，未达成编号要求项由 `7` 降至 `6`（`M-01.1` 验收通过，可推进 `M-01.2`）。
  2. **【门禁预期】** `bash scripts/update-mbti.sh` 零漂移、`bash scripts/ci.sh` 全 7 步退出码 `0` 零警告，改动面仅限 `src/virtual/` 与 `docs/split-and-virtual-table/`，`.deps/{delta,layout,locus}` 保持 `dirty=0`。
- **预计投入**：续用工作者活动墙钟约 `5–8 分钟`；独立验收活动墙钟约 `3–5 分钟`。

## 门禁

- **当前应红（`DEF-01` 未修复）**：
  - `QueueScheduler` 同批 `Splice` 删 + `SetAt` 重引入已挂载 key、同批 `SetAt` 替 + `SetAt` 重引入已挂载 key、以及直接 `apply_patch(Splice)` 同步 effect 观察 `item_count()` / `index_of_key()` 回归用例（见 `docs/split-and-virtual-table/evidence/cycle-1/verifier_adversarial_repro.log`）。
- **本步完成应绿**：
  - `bash scripts/update-mbti.sh && git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti'`
  - `moon check --deny-warn --target native ./src/virtual && moon check --deny-warn --target js ./src/virtual && moon check --deny-warn --target wasm-gc ./src/virtual`
  - `moon test --target native ./src/virtual && moon test --target js ./src/virtual && moon test --target wasm-gc ./src/virtual`（含 `DEF-01` 全部回归测试）
  - 边界与依赖检查：`git diff --name-only "$(git merge-base origin/main HEAD)"..HEAD` 仅含 `src/virtual/` 与 `docs/split-and-virtual-table/`，且 `src/virtual/moon.pkg` 不含 `fluxionlab/prism/app` 或 `_native`
- **不得退化**：
  - `bash scripts/ci.sh`（全 7 步零警告通过，含 `native`/`js`/`wasm-gc`、C11 `15/15`、macOS `16/16`、`WINDOWS_STATIC_OK` 与 `.deps/*` 零污染校验）。

## 工作者提案

- **检查点提交标识**：代码检查点 `c0751d990609fe54e314cf364e065e6171d22f6e`（`c0751d9`，`fix(virtual): unify post-commit row atom propagation in reconcile (DEF-01)`），随后提交本提案与 `retro.md` 更新并推送至 `origin split-and-virtual-table`。
- **本步做了什么（结构性消除 `DEF-01`）**：
  1. **单一权威的提交后响应式传播**：在 [`src/virtual/virtual_list.mbt`](../../src/virtual/virtual_list.mbt) 引入延迟待同步标记（`pending_item_updates : Map[K, Unit]` 与 `pending_replace_all_items : Bool`，在 `list_scope.on_cleanup` 与每次 `reconcile()` 分发前清零防重入），彻底删除 `apply_splice`、`apply_set_at`、`apply_replace_all` 中所有中途 `item_atom.set` / `index_atom.set` 调用，仅记录键级变更标记（其中 `apply_set_at` 统一覆盖 `new_key == old_key` 与 `new_key != old_key`）。
  2. **完整提交后批量派发**：`reconcile()` 严格按序执行：先钳制并同步 `scroll_x`/`scroll_y` 与 `content_layout` 尺寸 → 卸载全部离屏/已删除行 → 提交全部存续行的新 `current_index`/`current_top`/`row_layout` 样式 → 挂载新进入窗口的行 → 最后在单一权威 Step 6（全文件唯一 `item_atom.set` L1068 / `index_atom.set` L1070）经 `self.rt.batch(...)` 向存续已挂载行原子派发最终 `item_atom` / `index_atom` 更新（带 `is_live()` 与 `is_scope_alive()` 守卫，保证已删除行零多余通知、同步 effect 无撕裂观察、item+index 合并单次触发）。
  3. **同类普查与排除依据**：逐一核对全部 5 种 `ListPatch`（`Splice`、`SetAt`、`Reorder`、`ReplaceAll`、`Clear`）、队列批处理入口 `handle_incoming_patches`、直接入口 `apply_patch` 及 `reconcile()`，经 `grep -n "item_atom\.set\|index_atom\.set" src/virtual/virtual_list.mbt` 确认全包仅存单一写者（`evidence/cycle-2/virtual_checks.log`）。
  4. **先红后绿回归证据**：在 [`src/virtual/virtual_list_test.mbt`](../../src/virtual/virtual_list_test.mbt) 新增 2 项完整回归测试，覆盖 `QueueScheduler` 同批 `Splice` 删 + `SetAt` 重引入、`SetAt` 替 + `SetAt` 重引入、`Clear` + `Splice`/`SetAt` 重引入、先 `SetAt` 后同批 `Splice` 删除（零多余更新与严零清理），以及直接 `apply_patch`（`Splice`/`SetAt`/`ReplaceAll`）同步 effect 观察 `item_count()`/`index_of_key()`/`row_offset()`/`scroll_y()`/`mounted_row_info()` 一致性与单次批触发：
     - 修复前（`59ec82f`）运行同一回归测试失败 `2/14`（命中 `Some("row-0-v1") != Some("row-0-v2-reintroduced")` 与 `2 != 1`；证据：`evidence/cycle-2/def01_red.log`）；
     - 修复后（`c0751d9`）运行同一回归测试三后端全部通过 `14/14`（证据：`evidence/cycle-2/virtual_checks.log`）。
- **实际投入**：续用活动墙钟约 `4 分钟`（预计 `5–8 分钟`）。
- **对照预期的完成情况**：
  1. **推进预期**：全部达成——`DEF-01` 全部复现组合与同步 effect 一致性测试在 `native`/`js`/`wasm-gc` 三后端 `14/14` 全绿，`item_atom`/`index_atom` 写者已收口至 `reconcile()` Step 6 单一路径。
  2. **门禁预期**：全部达成——`bash scripts/update-mbti.sh` 零漂移，`bash scripts/ci.sh` 全 7 步零警告通过（`native 50/50`、`js 47/47`、`wasm-gc 47/47`、`C11_ROUNDTRIP_PASS tests=15`、`MACOS_HOST_PASS tests=16`、`WINDOWS_STATIC_OK`、`.deps/*` 零污染；证据：`evidence/cycle-2/ci.log`），改动面严格仅限 `src/virtual/` 与 `docs/split-and-virtual-table/`，且 `src/virtual/moon.pkg` 无违规导入（证据：`evidence/cycle-2/boundary_check.log`）。
- **进度量的本步值及来源**：建议更新为 `6`（`未达成的编号要求项(down)`: `7 -> 6`，`M-01.1` 编号要求 1、2 闭合；来源：`evidence/cycle-2/{def01_red.log,virtual_checks.log,ci.log,boundary_check.log}`）。`M-01` 保持 `开放`，待验收通过后推进 `M-01.2`。
- **下一步提案及理由**：`M-01.1` 验收通过后推进至 `M-01.2`（基于 `VirtualList` 实现 `VirtualTable[T, K]` 与 `VirtualTree[T, K]` 并标 `M-01` 为 `待审`、退休 `R-01`）。
- **复评或换量提案**：无。
- **向主 agent 提过的问题及得到的回答**：无。
