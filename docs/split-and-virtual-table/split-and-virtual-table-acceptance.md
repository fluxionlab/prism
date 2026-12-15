# 验收记录：十万行窗口化列表表格树与高密度分栏滚动浮层控件（`split-and-virtual-table`）

> 当前轮次：`cycle 2` 独立验收完成，结论：**`接受`**（`DEF-01` 已通过单一提交后传播路径结构性闭合，`M-01.1` 验收通过，进度 `未达成的编号要求项(down): 8, 7, 6`；`M-01` 保持 `开放`，`next-step` 推进至 `M-01.2`）。

## 未闭合缺陷

无（本里程碑 `M-01` 的阻塞性实现缺陷 `DEF-01` 已于 `cycle 2` 经结构性修复与独立干净克隆复验正式闭合；保留历史卡片于「根因与范围」供跨步检索）。

## 根因与范围

### `DEF-01` 缺陷卡片（已闭合 · 修复提交 `c0751d9`）

- **状态**：**已闭合**（`cycle 2` 独立验收于干净克隆 `_build/verify-cycle-2` @ `ce96861` 复验通过，证据：`docs/split-and-virtual-table/evidence/cycle-2/verifier_cycle2.log`）。
- **根因机制与模块**：`多副本漂移` · `src/virtual`（原实现将存续挂载行 `item_atom` / `index_atom` 传播逻辑分散手写在 `apply_splice`、`apply_set_at`、`apply_replace_all` 三处补丁分支中，造成 `apply_set_at` 在 `new_key != old_key` 分支漏更，且在镜像/高度/锚点提交前中途触发同步 effect 暴露撕裂态）。
- **结构性修复核验**：
  - `grep -n "item_atom\.set\|index_atom\.set" src/virtual/virtual_list.mbt` 确认全包仅存单一权威写者（`reconcile()` Step 6 L1068 / L1070，在镜像、高度、锚点、离屏卸载、存续几何同步与新行挂载全部提交后经 `self.rt.batch` 派发）；
  - 独立负向资格化：在干净克隆中仅将 `src/virtual/virtual_list.mbt` 回退至 `59ec82f` 并保留新测试，两项 `DEF-01` 回归测试精确命中目标断言失败（`Some("row-0-v1") != Some("row-0-v2-reintroduced")` 与 `2 != 1`，`12/14`），还原 `ce96861` 后三后端 `14/14` 全绿；
  - 独立对抗性审查：追加 4 组附加场景（`QueueScheduler` 同批 `SetAt`+`Swap` 与离屏 `SetAt`+`Swap` 换入、同批前有效 `SetAt` 后 `DuplicateKey` 拒错、无调度器同步 `RxList::splice` effect 一致性、Step 6 批派发内重入 `list.dispose()`、`Clear`+`Splice` 无 `estimate_height` 实测高度收敛），`native`/`js`/`wasm-gc` 三后端 `15/15` 全绿，全诊断严格归零。
- **逃逸证明与类别**：`cycle 1` 原 `12/12` 用例缺失跨补丁重引入与同步 effect 观察用例（逃逸类 **B 用例不足** + 结构性多副本写者）；已在 `c0751d9` 补齐三后端回归用例并消除多写者结构根因。
- **复现判断**：首次发现并已闭合，无复发。

## 下一步要达成的结果

- **所属里程碑与步**：`M-01`（`src/virtual/` 竖切） / `M-01.2`（完成 `VirtualTable` 与 `VirtualTree` 并通过全部 `M-01` 契约与全量门禁后，将 `M-01` 标为 `待审`，交下一圈独立验收者全量复验并退休 `R-01`）。
- **需成立的不变量与范围（编号要求 3、`D-04`、契约 `C-1` 与 `C-3`）**：
  1. **单一窗口化内核复用（`D-04`）**：`VirtualTable` 与 `VirtualTree` 均在 `src/virtual/` 内组合复用 `VirtualList` 作为纵向行窗口化内核，不得复制第二套虚拟滚动/前缀和/作用域对账实现。
  2. **多列表格 `VirtualTable`（编号要求 3）**：
     - 维护有序多列定义（列宽、最小/最大宽、可调宽约束等）及独立水平同步表头（纵向滚动时表头不随行内容滚走，水平滚动时表头与内容视口严格同步，不二次扣除滚动偏移）；
     - 列宽调整仅增量更新表头、总内容宽度及当前物化行（`O(window + overscan + pinned)`）的单元格几何，不得遍历全量十万行或销毁重建存续行作用域；
     - 在 `1.0x`、`1.5x`、`2.0x` 缩放比下，表头与可见行相邻列的物理右边界与下一列物理左边界严格闭合（`0px` 像素裂缝），且内容总宽/总高与实际列宽和行高总和一致；
     - 继承 `VirtualList` 的 `ListPatch` 增量消费、重复 key 拒绝、`1,000` vs `100,000` 行常数上界、Pinned 行保留与严零清理。
  3. **可折叠树 `VirtualTree`（编号要求 3）**：
     - 维护全树节点与展开/折叠状态，严格拒绝全树范围内重复业务 key（含初始化与增量变更）；
     - 展开/折叠节点时增量维护可见扁平投影与节点深度/缩进元数据，仅增删受影响子树范围，未折叠兄弟节点与 Pinned 节点保留原 `OwnerScope`/`LayoutNodeId`/`SceneNodeId`（重建计数 `== 0`）；
     - 支持 `100,000` 级节点规模（含深度嵌套与大批量展开/折叠），固定视口下存活的 `OwnerScope`、`@layout` 节点、`@locus` 场景节点与塑形段落数严格受 `window + overscan + pinned` 常数上界约束；
     - 折叠移除某已 Pinned 子树节点后再重新展开，以及整棵 `VirtualTree` 或其父作用域销毁后，`@delta`、`@layout` `is_clean()` 与 `@locus` 场景图及指针路由 `is_strictly_clean()` 严格归零。
  4. **并行隔离与三后端零警告门禁（编号要求 7、`C-3`）**：
     - 改动严格限定在 `src/virtual/` 与 `docs/split-and-virtual-table/`；`src/virtual/moon.pkg` 严禁导入 `fluxionlab/prism/app` 或任何 `src/*_native`；`.deps/{delta,layout,locus}` 零修改；
     - 同步 `src/virtual/pkg.generated.mbti`（`bash scripts/update-mbti.sh` 零漂移），在 `native`、`js`、`wasm-gc` 三后端零警告全绿通过 `bash scripts/ci.sh`。
- **完成条件**：
  1. 在 `src/virtual/` 中实现 `VirtualTable` 与 `VirtualTree` 及其确定性三后端单元测试（覆盖上述全部功能、边界、负向重复 key、多缩放 `1.0x`/`1.5x`/`2.0x` 零裂缝、100k 规模常数上界、Pinned 保留与严零诊断）；
  2. 运行 `bash scripts/update-mbti.sh` 更新并核对 `src/virtual/pkg.generated.mbti` 零漂移；
  3. 执行交验前自查（含独立负向/变异验证证明 `VirtualTable` 裂缝断言或 `VirtualTree` 上界/复用断言在被破坏时必红），运行完整 `bash scripts/ci.sh`（全 7 步零警告通过）并留存证据于 `docs/split-and-virtual-table/evidence/cycle-3/`；
  4. 核验 `git diff --name-only "$(git merge-base origin/main HEAD)"..HEAD` 零越界，提交检查点并推送至 `origin split-and-virtual-table`，将 `M-01` 状态标为 `待审`，在文末填写「工作者提案」。
- **下一圈（`cycle 3`）可二元判定预期**：
  1. **【推进预期】** `src/virtual/` 完成 `VirtualTable` 与 `VirtualTree` 全部测试（含 `1.0x`/`1.5x`/`2.0x` 列边缘 `0px` 裂缝、列宽增量联动、树展开/折叠存续与 Pinned 行零重建、十万级节点常数上界、全树重复 key 拒绝及卸载严零诊断），在 `native`/`js`/`wasm-gc` 三后端 100% 通过，`M-01` 独立复验通过标为 `已完成`、`R-01` 退休，未达成编号要求项由 `6` 降至 `5`。
  2. **【门禁预期】** `bash scripts/update-mbti.sh` 零漂移、`bash scripts/ci.sh` 全 7 步退出码 `0` 零警告，改动面仅限 `src/virtual/` 与 `docs/split-and-virtual-table/`，`src/virtual/moon.pkg` 无违规依赖，`.deps/{delta,layout,locus}` 保持 `dirty=0`。
- **预计投入**：工作者活动墙钟约 `12–16 分钟`；独立验收（`M-01` 全里程碑复验）活动墙钟约 `4–6 分钟`。

## 门禁

- **当前应红（`M-01.2` 尚未实现）**：
  - `src/virtual/` 尚未导出 `VirtualTable` 与 `VirtualTree`，编号要求 3 对应验收项尚未覆盖。
- **本步完成应绿（`M-01` 待审全量门禁）**：
  - `bash scripts/update-mbti.sh && git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti'`
  - `moon check --deny-warn --target native ./src/virtual && moon check --deny-warn --target js ./src/virtual && moon check --deny-warn --target wasm-gc ./src/virtual`
  - `moon test --target native ./src/virtual && moon test --target js ./src/virtual && moon test --target wasm-gc ./src/virtual`（覆盖 `FenwickHeights`、`VirtualList`、`VirtualTable`、`VirtualTree` 全部测试）
  - 边界与依赖检查：`git diff --name-only "$(git merge-base origin/main HEAD)"..HEAD` 仅含 `src/virtual/` 与 `docs/split-and-virtual-table/`，且 `src/virtual/moon.pkg` 不含 `fluxionlab/prism/app` 或 `_native`
  - `bash scripts/ci.sh`（全 7 步零警告通过，含 `native`/`js`/`wasm-gc`、C11 `15/15`、macOS `16/16`、`WINDOWS_STATIC_OK` 与 `.deps/*` 零污染校验）
- **不得退化**：
  - `M-01.1` 全部 14 项 `FenwickHeights` / `VirtualList` / `DEF-01` 回归测试与全部既有基线门禁（`native`/`js`/`wasm-gc`/C11/macOS/Windows 静态检查）。

## 工作者提案

- **本步做了什么（`M-01.2`）**：
  - 在 `src/virtual/` 中严格遵循 `D-04` 单一窗口化内核复用原则，组合 `VirtualList` 实现了多列表格 `VirtualTable[T, K]`（`src/virtual/virtual_table.mbt`）与可折叠树 `VirtualTree[T, K]`（`src/virtual/virtual_tree.mbt`），同步更新 `src/virtual/pkg.generated.mbti`（`bash scripts/update-mbti.sh` 零漂移）。
  - **`VirtualTable[T, K]`**：维护有序多列定义（`TableColumn` 含 `id`/`title`/`width`/`min_width`/`max_width`/`resizable` 校验与重复列 ID 拒绝）及独立水平同步表头视口（`header_viewport_scene.set_scroll_offset(Vec2::new(scroll_x, 0.0))` 纵向固定、横向与内容视口严格同步且不二次扣除滚动偏移）；列宽调整仅增量更新表头、总内容宽与当前物化行（`O(window + overscan + pinned)`，不遍历全量行、不销毁重建存续/Pinned 行作用域，并按 `N-01` 显式设置 `flex_shrink(0.0)`），在 `1.0x`/`1.5x`/`2.0x` 下经 `@layout` 累积边缘像素网格对齐实现表头与可见行相邻列 `0px` 物理像素裂缝与表头/正文精确对齐；完整继承 `VirtualList` 的 5 种 `ListPatch` 消费、重复行 key 拒绝、变高测量回写、跨窗口 `Reorder`、Pinned 行保留与严零清理。
  - **`VirtualTree[T, K]`**：维护单一权威全树节点表 `nodes`（纯迭代式遍历支持深度嵌套无栈溢出，初始化与增量 `insert_node`/`replace_roots` 严格拒绝含折叠子树在内的全树重复业务 key），通过内部 `@delta.RxList[K]` 向组合的 `VirtualList` 执行精确 `splice`/`replace_data` 增量维护可见扁平投影与 `depth * indent_width` 缩进；展开/折叠通过提交后细粒度 `expanded`/`has_children`/`data`/`depth` 原子更新，确保被切换节点本身、未折叠兄弟与 Pinned 行零销毁重建；正确处理 Pinned 子树折叠卸载与再展开自动恢复，支持 `100,000+` 节点规模下的常数物化上界与全诊断严零清理。
  - **测试覆盖与独立变异自查**：新增 `src/virtual/virtual_table_test.mbt`（5 项测试）与 `src/virtual/virtual_tree_test.mbt`（5 项测试），连同 `M-01.1` 共 `24/24` 项在 `native`/`js`/`wasm-gc` 三后端全部通过（耗时 `1.27s` / `0.48s` / `0.45s`）；交验前执行 2 项独立变异验证并还原：向表格行注入 `1px` 列间距时裂缝与世界坐标对齐断言精确红灯（`47 != 48`、`22/24`），关闭折叠子树重复 key 校验时树重复 key 测试精确红灯（`Ok(()) != Err(DuplicateKey(10))`、`23/24`）；全量 `bash scripts/ci.sh` 全 7 步零警告通过（`native 60/60`、`js 57/57`、`wasm-gc 57/57`、`C11_ROUNDTRIP_PASS tests=15`、`MACOS_HOST_PASS tests=16`、`WINDOWS_STATIC_OK`、`.deps/*` 均 `dirty=0`）。
  - 已将里程碑 `M-01` 标为 **`待审`**（代码检查点提交：`522ca3565a4d635e71dd28670a85c8874128972a`）。
- **实际投入**：约 `16 分钟`（预计 `12–16 分钟`，命中预计投入上限）。
- **对照预期的完成情况**：
  1. `VirtualTable` 与 `VirtualTree` 全部不变量与三后端测试（含 `1.0x`/`1.5x`/`2.0x` 零裂缝、列宽 `O(mounted)` 增量联动、`1,000` vs `100,000` 行/节点常数上界、Pinned 行保留与折叠再展开、全树重复 key 与 `DISPOSING` 拒绝及严零诊断）：全部达成并留存证据于 `docs/split-and-virtual-table/evidence/cycle-3/`；
  2. 全量门禁与隔离边界：`bash scripts/update-mbti.sh` 零漂移、`bash scripts/ci.sh` 退出码 `0` 零警告、改动面仅限 `src/virtual/` 与 `docs/split-and-virtual-table/`（`out_of_bounds_count=0`）、`src/virtual/moon.pkg` 无违规依赖、`.deps/{delta,layout,locus}` 均 `dirty=0`。
- **进度量的本步值及来源**：待验收者独立复验确认，预计 `未达成的编号要求项(down)` 由 `6` 降至 `5`（编号要求 1、2、3 全部达成，来源：`docs/split-and-virtual-table/evidence/cycle-3/{virtual_checks.log,ci.log,boundary_check.log}`）。
- **下一步提案及理由**：待 `cycle 3` 独立验收者全量复验 `M-01` 通过并退休 `R-01` 后，推进至 `M-02.1`（在 `src/widgets/` 建立 `moon.pkg`、实现 `SplitPane` 与 `ScrollView`，含 `ScrollView` + `VirtualList` 静止鼠标滚轮 `sync_hover` 集成测试与 `1.0x`/`1.5x`/`2.0x` 分栏无裂缝验证）。
- **复评或换量提案**：无（进度量与圈数估算 `C = 6` 均与实测吻合，`100,000` 行/节点三后端测试单后端均 `< 1.3s`，无需换量或复评）。
- **向主 agent 提过的问题及得到的回答**：
  - 问题：自查时误执行无路径参数的裸 `moon fmt` 顺带格式化了 `.deps/layout`（19 文件）与 `.deps/locus`（22 文件），鉴于 `.deps/*` 严格只读未私自还原，请示主 agent 处理。
  - 回答：主 agent 核实均为纯格式差异并已立即还原至原始干净 `HEAD`（`.deps/delta 77b41bb`、`.deps/layout c36d709`、`.deps/locus bb7d918` 均 `dirty=0`），指示后续严禁运行裸 `moon fmt`/`moon info`，统一使用显式路径 `moon fmt ./src/virtual` 与 `bash scripts/update-mbti.sh` 并重跑 `bash scripts/ci.sh` 留存全绿证据。
- **证据位置**：
  - 代码检查点：`522ca3565a4d635e71dd28670a85c8874128972a`
  - 门禁与自查日志：`docs/split-and-virtual-table/evidence/cycle-3/{virtual_checks.log,ci.log,boundary_check.log,mutation_table_seam_red.log,mutation_tree_dup_red.log}`
