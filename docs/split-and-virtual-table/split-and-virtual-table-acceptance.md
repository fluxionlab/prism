# 验收记录：十万行窗口化列表表格树与高密度分栏滚动浮层控件（`split-and-virtual-table`）

> 当前轮次：`d=0` 立项评审通过，尚未开始实现圈（`cycle: 0/6`）。

## 未闭合缺陷

无（尚未进入实现阶段）。

## 根因与范围

无（尚未进入实现阶段）。

## 下一步要达成的结果

- **所属里程碑与步**：`M-01`（`src/virtual/` 竖切） / `M-01.1`（完成本步后保持 `M-01` 为 `开放`，待 `M-01.2` 完成 `VirtualTable` 与 `VirtualTree` 后标 `待审`）。
- **需成立的不变量与范围**：
  1. **包边界与单向无环依赖（`D-01`、编号要求 7）**：新建独立三后端同构子包 `src/virtual/`（`fluxionlab/prism/virtual`），`src/virtual/moon.pkg` 仅依赖 `fluxionlab/delta`、`fluxionlab/layout`、`fluxionlab/locus`，不声明 `supported_targets = "native"`，绝不导入 `fluxionlab/prism/app` 或任何 `src/*_native`，且不改动 `src/virtual/` 与 `docs/split-and-virtual-table/` 以外的任何路径。
  2. **`FenwickHeights` 可变行高索引（`D-02`、编号要求 2）**：支持有限非负 `Double` 行高（含 `0.0` 行高与 `y == 0.0` 边界）的 `O(log N)` 单行高度更新、前缀偏移查询与偏移→行索引定位，以及批量结构变更后的精确前缀和重建；绝不引入 `NaN` 或负偏移。
  3. **`RxList` 全量 `ListPatch` 消费与重复 key 原子拒绝（`D-03`、编号要求 1）**：`VirtualList[T, K]` 消费 `@delta.RxList` 全部 5 种 `ListPatch`（`Splice`、`SetAt`、`Reorder`、`ReplaceAll`、`Clear`）；在构造（`try_new`）及每条增量补丁提交前显式检测并拒绝重复业务 key（返回/记录结构化错误且不污染内部索引表与已挂载作用域）；对越界 `ReorderInfo` 做防御性校验；全部动态行作用域通过 `rt.try_create_child_scope(owner=parent)` 创建，在父作用域 `DISPOSING` 或已销毁时安全放弃分配且零泄漏。
  4. **双矩阵坐标协议、视觉滚动锚点保持与全挂载逐框一致（`D-02`、编号要求 2）**：行节点持有未滚动父内容局部坐标并严格对接滚动视口 `SceneGraph::set_scroll_offset`（`W_children`），绝不二次扣除 `scroll_offset`；头部插入或视口上方行高度变更时自动执行视觉滚动锚点保持消除画面跳变；在小规模全挂载对照集（独立非虚拟化 `flex_column`）上，每个可见行的未滚动布局框、滚动后 `local_to_world_rect` 与容器 `content_size` 与 `VirtualList` 100% 精确一致。
  5. **十万行窗口化常数上界、Pinned 零重建与严零诊断（`D-02`/`D-03`、编号要求 1、2）**：固定视口与预取范围下对比 `1,000` 行与 `100,000` 行真实源数据集，逐帧排空 retired shaped texts 并断言实际存活的 `@delta.OwnerScope`、`@layout` 节点、`@locus` 场景节点及塑形段落数（`scene.diagnostics().active_shaped_texts` 与 `measurer` 活跃数）均严格 `<= window + overscan + pinned` 常数上界；完整回放头插、首行变高锚点保持、跨窗口 `Reorder`、快速反向滚动及 Pinned 行滚出视口再滚回全程保留同一 `OwnerScope::id()`、`LayoutNodeId` 与 `SceneNodeId`（重建计数 `== 0`）；关闭/卸载后 `@delta`、`@layout` `is_clean()` 与 `@locus` 场景图及指针路由 `is_strictly_clean()` 严格归零。
- **完成条件**：
  1. `src/virtual/` 实现 `FenwickHeights` 与 `VirtualList[T, K]` 及覆盖上述全部正向/负向场景的确定性测试，同步 `src/virtual/pkg.generated.mbti`；
  2. `bash scripts/ci.sh` 在 `native`、`js`、`wasm-gc` 三后端及全部既有门禁零警告全绿；
  3. 改动面边界核查仅含 `src/virtual/` 与 `docs/split-and-virtual-table/`，留存检查点提交与 `evidence/cycle-1/` 输出，并在本文件末尾写入「工作者提案」。
- **下一圈（`cycle 1`）可二元判定预期**：
  1. **【推进预期】** `src/virtual/` 在 `native`/`js`/`wasm-gc` 三后端全部通过 `FenwickHeights` 与 `VirtualList` 测试，其中 `1,000` vs `100,000` 行对比实测存活 `OwnerScope`/`@layout`/`@locus`/塑形段落数均严格 `<= window + overscan + pinned`，小规模全挂载逐框比对与 Pinned 离屏恢复零重建断言全绿，且 `M-01` 对应未达成编号要求项由 `8` 降至 `6`（编号要求 1、2 在 `VirtualList` 切片落地）。
  2. **【门禁预期】** `bash scripts/update-mbti.sh` 零漂移、`bash scripts/ci.sh` 退出码 `0` 且零警告，`git diff --name-only "$(git merge-base origin/main HEAD)"..HEAD` 不含 `src/virtual/` 与 `docs/split-and-virtual-table/` 以外的任何文件，`.deps/{delta,layout,locus}` 保持 `dirty=0`。
- **预计投入**：工作者活动墙钟约 `12–15 分钟`；独立验收活动墙钟约 `4–6 分钟`。

## 门禁

- **当前应红（尚未建成）**：`moon test --target native ./src/virtual`（`src/virtual/` 尚不存在）。
- **本步完成应绿**：
  - `bash scripts/update-mbti.sh && git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti'`
  - `moon check --deny-warn --target native ./src/virtual && moon check --deny-warn --target js ./src/virtual && moon check --deny-warn --target wasm-gc ./src/virtual`
  - `moon test --target native ./src/virtual && moon test --target js ./src/virtual && moon test --target wasm-gc ./src/virtual`
  - 边界与依赖检查：`git diff --name-only "$(git merge-base origin/main HEAD)"..HEAD` 仅含 `src/virtual/` 与 `docs/split-and-virtual-table/`，且 `src/virtual/moon.pkg` 不含 `fluxionlab/prism/app` 或 `_native`
- **不得退化**：`bash scripts/ci.sh`（全 7 步零警告通过，含既有 `native`/`js`/`wasm-gc`、C11 `15/15`、macOS `16/16`、`WINDOWS_STATIC_OK` 与 `.deps/*` 零污染校验）。

## 工作者提案

- **检查点提交标识**：代码检查点 `59ec82f05f7ce1d8ee98ab8965735ba653e61d2f`（`59ec82f`，`feat(virtual): implement FenwickHeights and VirtualList core (M-01.1)`），另随本步提交文档与证据日志并推送至 `origin split-and-virtual-table`。
- **本步做了什么**：
  1. 新建三后端同构子包 [`src/virtual/moon.pkg`](../../src/virtual/moon.pkg)（仅依赖 `fluxionlab/delta`、`fluxionlab/layout`、`fluxionlab/locus`，无 `supported_targets`、无 `fluxionlab/prism/app` 或 `_native` 依赖），并经 `bash scripts/update-mbti.sh` 同步生成 [`src/virtual/pkg.generated.mbti`](../../src/virtual/pkg.generated.mbti)。
  2. 在 [`src/virtual/fenwick.mbt`](../../src/virtual/fenwick.mbt) 实现可变行高前缀和索引 `FenwickHeights`（`sanitize_height` 过滤 `NaN`/无穷/负值、`O(log N)` `update`/`swap`/`offset_of`/`find_index_at_offset`/`visible_range`、`O(N)` 纯非负 `rebuild`、`splice`/`apply_reorder`/`replace_all`/`clear` 以及防御性 `validate_reorder_info` 越界与闭合置换校验，正确处理 `h == 0.0` 与 `y == 0.0` 边界）。
  3. 在 [`src/virtual/virtual_list.mbt`](../../src/virtual/virtual_list.mbt) 实现 `VirtualList[T, K]` 与 `apply_layout_patches_to_scene`：
     - 完整消费 `@delta.RxList` 全部 5 种 `ListPatch`（`Splice`、`SetAt`、`Reorder`、`ReplaceAll`、`Clear`）及支持 `QueueScheduler`；
     - 在 `try_new`、`Splice`（含批内重复与存量冲突，允许同批删后重插）、`SetAt`（改键冲突）与 `ReplaceAll` 全部 4 类入口原子检测并拒绝重复业务 key（返回/记录 `VirtualListError::DuplicateKey`，零污染内部索引表与已挂载作用域），并防御性拒绝越界/非闭合 `ReorderInfo`（`VirtualListError::InvalidPatch`）；
     - 全部动态行作用域严格经 `rt.try_create_child_scope(owner=list_scope)` 创建，在 `owner`/`list_scope` 处于 `DISPOSING` 或已销毁时安全放弃分配且零泄漏；
     - 严格采用 `viewport_layout`/`viewport_scene`（唯一通过 `set_scroll_offset` 施加 `W_children` 滚动偏移，显式 `with_flex_shrink(0.0)`）包裹 `content_layout`/`content_scene`（显式 `with_flex_shrink(0.0)`）与 `Position::Absolute` + `block_style()` 行节点（持有未滚动父内容局部坐标 `inset.top = offset_of(idx)`，绝不二次扣除滚动偏移），支持有界收敛动态行高回写（`sync_layout` / `sync_layout_from_root` / `sync_measured_heights`）与头插/视口上方删除/视口上方行变高的视觉滚动锚点保持（含 `preserve_anchor_at_top` 顶锚模式）；
     - 支持 `pin_key`/`unpin_key`/`clear_pins` 离屏保留，存续行（同 key `SetAt`、`Splice`、`Reorder`、`ReplaceAll` 及 Pinned 行离屏再回屏）严禁销毁重建 `OwnerScope`。
  4. 在 [`src/virtual/fenwick_test.mbt`](../../src/virtual/fenwick_test.mbt)（4 项测试）与 [`src/virtual/virtual_list_test.mbt`](../../src/virtual/virtual_list_test.mbt)（8 项测试）建立覆盖上述全部正向/负向场景、独立全挂载非虚拟化 `flex_column` 逐框与 `content_size` 100% 精确比对（含静态变高与 `VirtualTextMeasurer` 动态换行文本）、`1,000` vs `100,000` 行逐帧常数上界断言（含双账本 `release_retired_shaped_texts` / `drain_retired_shaped_texts` 及 `scene.diagnostics().active_shaped_texts` 与 `measurer.active_shaped_count()` 同框断言）及全部严零清理诊断的确定性测试集。
  5. **交付前自查与变异检验**：临时破坏 `reconcile()` 中的 Pinned 键保留逻辑，运行 `moon test --target native ./src/virtual` 确认在目标断言 `run_scale_bound_scenario` 离屏 Pinned 检查处失败（证据：`evidence/cycle-1/mutation_pinned_red.log`），还原后三后端与全量门禁全绿。
- **实际投入**：活动墙钟约 `16 分钟`（预计 `12–15 分钟`，含 `N-01`/`N-03` 细化、动态换行全挂载对照与变异自查）。
- **对照预期的完成情况**：
  1. **推进预期**：全部达成——`src/virtual/` 12 项测试在 `native`、`js`、`wasm-gc` 三后端全部 12/12 通过（三后端合计约 `4.7s`）；`1,000` vs `100,000` 行实测峰值 `mounted <= 16`、`active_scopes - base == 6 + 6 * mounted <= 102`、`layout.active_nodes == 2 + 2 * mounted <= 34`、`scene.active_nodes == 2 + 2 * mounted <= 34`、`active_shaped_texts <= 16`、`measurer.active_shaped_count() <= 16` 且 1k 与 100k 峰值完全一致；全挂载逐框比对（静态变高 + 动态换行文本）与 Pinned 离屏+跨窗口 `Reorder`+快速反向滚动回屏零重建（`mount_count == 1`、相同 `ScopeId`/`LayoutNodeId`/`SceneNodeId`）全绿（证据：`evidence/cycle-1/virtual_checks.log`）。
  2. **门禁预期**：全部达成——`bash scripts/update-mbti.sh` 零漂移，`bash scripts/ci.sh` 全 7 步退出码 `0` 零警告（`native 48/48`、`js 45/45`、`wasm-gc 45/45`、`C11_ROUNDTRIP_PASS tests=15`、`MACOS_HOST_PASS tests=16`、`WINDOWS_STATIC_OK`、`.deps/*` 零污染；证据：`evidence/cycle-1/ci.log`），改动面严格仅限 `src/virtual/` 与 `docs/split-and-virtual-table/`，且 `src/virtual/moon.pkg` 无违规导入（证据：`evidence/cycle-1/boundary_check.log`）。
- **进度量的本步值及来源**：建议更新为 `6`（`未达成的编号要求项(down)`: `8 -> 6`，编号要求 1、2 已在 `VirtualList` 竖切落地；来源：`evidence/cycle-1/ci.log`、`evidence/cycle-1/virtual_checks.log`、`evidence/cycle-1/boundary_check.log`）。`M-01` 按计划保持 `开放`，待 `M-01.2` 完成 `VirtualTable` 与 `VirtualTree` 后标 `待审`。
- **下一步提案及理由**：验收通过后推进至 `M-01.2`（在 `src/virtual/` 内基于 `VirtualList` 组合实现 `VirtualTable[T, K]` 列宽联动/表头水平同步/`1.0x`/`1.5x`/`2.0x` 零裂缝与 `VirtualTree[T, K]` 展开/折叠增量扁平投影/十万级节点上界/重复 key 拒绝，补齐测试并将 `M-01` 标为 `待审`、退休 `R-01`）。理由：`VirtualList` 已预留 `set_content_width`、`parent_layout`/`parent_scene` 与 `sync_layout_from_root` 组合接口，可直接无副本复用。
- **复评或换量提案**：无（当前进度量、估算与设计决定 `D-01..D-04` 均经实测成立，`100,000` 行在三后端运行流畅，无需修改 `R-01` 分支或发起复评）。
- **向主 agent 提过的问题及得到的回答**：无（设计文档、`N-01..N-03` 及上游源码契约已明确全部接口与边界）。
