# 验收记录：十万行窗口化列表表格树与高密度分栏滚动浮层控件（`split-and-virtual-table`）

> 当前轮次：`cycle 3` 独立验收完成，结论：**`不接受`**（在干净克隆 `_build/verify-cycle-3` @ `e1274ef` 上，`VirtualTable` 与全部既有门禁通过，但对抗性审查在 `src/virtual/virtual_tree.mbt` 检出两项阻塞性实现缺陷 `DEF-02`、`DEF-03` 并已在 `native`/`js`/`wasm-gc` 三后端稳定复现；`M-01` 由 `待审` 恢复为 `开放`，`cycle: 3/6`，`progress: 未达成的编号要求项(down): 8, 7, 6, 6`，`next-step` 保持 `M-01.2`）。

## 未闭合缺陷

1. **`DEF-02`（阻塞 · 开放 · `状态模型缺维度` · `src/virtual`）**：
   - **摘要**：在 `VirtualTree::insert_node(Some(parent_key), index, node_input)` 向已展开父节点末尾追加子节点（`index == parent.children.length()` 且此前已有兄弟）时，若其前一个兄弟节点 `prev_sib` 处于**折叠态**且存在隐藏子节点（含深层嵌套隐藏后代），新节点被错误插入到后续无关兄弟/根节点之后，破坏可见扁平投影的先序遍历顺序；后续对父节点执行 `collapse` 或 `remove_subtree` 将进一步误删无关节点。
   - **当前失败证据**（`docs/split-and-virtual-table/evidence/cycle-3/verifier_adversarial_repro.log`，`native`/`js`/`wasm-gc` 三后端 100% 复现）：
     - `ADV-1`：树 `1(expanded) -> [10(collapsed) -> [100, 101]]` 后续根 `2, 3, 4`，初始可见 `[1, 10, 2, 3, 4]`；调用 `tree.insert_node(Some(1), 1, node(11))` 后期望 `[1, 10, 11, 2, 3, 4]`，实际 `[1, 10, 2, 3, 11, 4]`；
     - `ADV-10`：`10(collapsed) -> [100(expanded) -> [1000, 1001]]`（3 个隐藏后代）后续根 `2, 3, 4, 5`，向 `1` 末尾插入展开子树 `11 -> [110]`，期望 `[1, 10, 11, 110, 2, 3, 4, 5]`，实际 `[1, 10, 2, 3, 4, 11, 110, 5]`。
   - **阻塞判断**：**阻塞（范围内）**——违反编号要求 3（`VirtualTree` 展开/折叠与增量可见扁平投影一致性）及契约 `C-1`（残余容忍 `0`），位于本步新建的 `src/virtual/virtual_tree.mbt` 中。

2. **`DEF-03`（阻塞 · 开放 · `状态模型缺维度` · `src/virtual`）**：
   - **摘要**：`VirtualTree::replace_roots` 执行后，本次**新挂载**的可见树节点在初始挂载当刻触发 2 次完全相同的 `ctx.data` 响应式通知（先在初始挂载时读取初始值，随后又被无条件重复写入一次自定义恒不等 `data_atom`）。
   - **当前失败证据**（`docs/split-and-virtual-table/evidence/cycle-3/verifier_adversarial_repro.log`，`native`/`js`/`wasm-gc` 三后端 100% 复现）：
     - `ADV-3`：`replace_roots([1(Updated-1), 2(BrandNew-2)])` 对新挂载行 `2` 监听 `ctx.data.get().label`，期望 `["BrandNew-2"]`，实际 `["BrandNew-2", "BrandNew-2"]`。
   - **阻塞判断**：**阻塞（范围内）**——违反项目 Run-Once / 精确增量响应式订阅语义及与 `VirtualList::reconcile` Step 6（仅通知存续行、不向新挂载行重复派发）一致的不变量（残余容忍 `0`），位于本步新建的 `src/virtual/virtual_tree.mbt` 中。

## 根因与范围

### `DEF-02` 缺陷卡片（开放 · 阻塞）

- **现象与证据**：见「未闭合缺陷」条目 1 及 `docs/split-and-virtual-table/evidence/cycle-3/verifier_adversarial_repro.log`（`ADV-1`、`ADV-10` 在 `native`/`js`/`wasm-gc` 三后端全部失败；附注：`ADV-2` 当 `prev_sib` 处于整树最末可见位置时因 `RxList::splice` 越界索引被内部钳制而碰巧掩盖了越界偏移）。
- **根因机制与模块**：`状态模型缺维度` · `src/virtual`（`src/virtual/virtual_tree.mbt` L549-576、L631-651、L848-853、L933）。`count_visible_descendants(key)` 未尊重根参数 `key` 自身的 `expanded` 状态（因 `set_expanded(key, false)` 先改写 `node.expanded = false` 再调用它），将「是否需先检 `expanded`」推成各调用方的隐式前置条件；`remove_subtree`（L933）手工补了 `if target.expanded` 守卫，而 `insert_node`（L851）直接调用 `count_visible_descendants(prev_sib)` 漏检 `prev_sib.expanded`，将折叠兄弟的隐藏后代误算入可见插入下标。
- **能否在任务基线上复现**：不适用（`src/virtual/virtual_tree.mbt` 为 `M-01.2` 新建代码）。
- **逃逸证明**：在检查点 `522ca35` / `e1274ef` 上，工作者声称通过的 `moon test ./src/virtual`（`24/24`）与 `bash scripts/ci.sh`（`60/57/57`）全部通过；`virtual_tree_test.mbt` L519-525 向 `Folder-1` 末尾追加 `End-12` 时其前一个兄弟 `Child-11` 是无子节点的叶子，未覆盖「前一个兄弟为已折叠非叶子节点」场景。
- **逃逸类别与补救**：**B 用例不足** + **结构性契约缺陷**。补救须消除隐式前置条件：使可见后代计数/收集入口自身严格以节点当前 `expanded` 状态为单一权威（不得要求调用方各自记忆是否需先判 `expanded`），并在三后端补齐覆盖「折叠兄弟（含单层与多层嵌套隐藏后代）后追加单节点与展开子树，以及紧接父节点 `collapse`/`remove_subtree`」的先红后绿回归测试。
- **同类普查**：全查 `src/virtual/virtual_tree.mbt` 全部可见下标与后代遍历位置（`collect_visible_descendants` L514、`count_visible_descendants` L549、`set_expanded` L639-652、`insert_node` L839-866、`remove_subtree` L931-941）：`collect_visible_descendants` 与 `count_visible_descendants` 存在相同的忽略根参数 `expanded` 的隐式契约陷阱，须一并收口为单一权威口径；`insert_node` 其余分支（`parent_key=None`、`index==0`、`index < siblings_len`）与 `remove_subtree` 经核对无越界。
- **复现判断**：首次发现，无复发。
- **阻塞判断依据**：概念 8 范围内产品缺陷，直接破坏 `VirtualTree` 可见扁平投影正确性（编号要求 3 / `C-1`），使 `M-01` 恢复为 `开放`。

### `DEF-03` 缺陷卡片（开放 · 阻塞）

- **现象与证据**：见「未闭合缺陷」条目 2 及 `docs/split-and-virtual-table/evidence/cycle-3/verifier_adversarial_repro.log`（`ADV-3` 在 `native`/`js`/`wasm-gc` 三后端全部失败）。
- **根因机制与模块**：`状态模型缺维度` · `src/virtual`（`src/virtual/virtual_tree.mbt` L396、L1066-1102）。`replace_roots` 在调用 `visible_list.replace_data(next_visible)` 后遍历全部 `mounted_tree_rows`，未区分「本次替换前已挂载的存续行」与「本次替换新挂载的行」，对新挂载行再次写入恒不等比较器的 `data_atom`，引发初始挂载当刻双重响应通知。
- **能否在任务基线上复现**：不适用（`src/virtual/virtual_tree.mbt` 为 `M-01.2` 新建代码）。
- **逃逸证明**：在提交 `522ca35` 上，既有 `virtual_tree_test.mbt` L566-583 仅验证 `replace_roots` 保留存续行 `scope_id`/`depth`，未断言新挂载行及存续行的 `ctx.data` 响应式订阅触发次数。
- **逃逸类别与补救**：**B 用例不足**。补救须使 `replace_roots` 明确区分存续挂载行与新挂载行，仅对存续行同步更新响应式原子与缩进（并与底层列表替换的响应式刷出保持原子无撕裂），在三后端补齐同时断言「存续行收到一次更新且保留原作用域、新挂载行仅触发一次初始挂载通知」的先红后绿回归测试。
- **同类普查**：核查 `src/virtual/virtual_tree.mbt` 全部写入 `mounted_tree_rows` 原子的位置（`set_expanded` L656、`expand_all` L746、`collapse_all` L769、`insert_node` L895、`remove_subtree` L974、`update_node_data` L1019、`replace_roots` L1074）：除 `replace_roots` 外，其余路径或只写目标单键、或只写具 `Eq` 相等去重的 `expanded_atom`，无同类双重触发问题。
- **复现判断**：首次发现，无复发。
- **阻塞判断依据**：概念 8 范围内产品缺陷，违反 Run-Once 精确增量订阅语义与残余容忍 `0`。

### `DEF-01` 缺陷卡片（已闭合 · 修复提交 `c0751d9`，保留供跨步检索）

- **状态**：**已闭合**（`cycle 2` 独立验收于 `_build/verify-cycle-2` @ `ce96861` 复验通过，证据：`docs/split-and-virtual-table/evidence/cycle-2/verifier_cycle2.log`；`cycle 3` 无复发）。
- **根因机制与模块**：`多副本漂移` · `src/virtual`（`VirtualList` 存续行 `item_atom`/`index_atom` 已收敛至 `reconcile()` Step 6 单一提交后批量派发路径）。

### 本圈已通过部分说明（`M-01.2` `VirtualTable` 与全量基线）

- 干净克隆 `_build/verify-cycle-3` @ `e1274ef` 上独立复验：`bash scripts/update-mbti.sh` 零漂移，`src/virtual` 三后端 `24/24` 全绿（`native 1.58s` / `js 0.72s` / `wasm-gc 0.73s`），全量 `bash scripts/ci.sh` 全 7 步 `11.07s` 退出码 `0` 零警告（`native 60/60`、`js 57/57`、`wasm-gc 57/57`、`C11_ROUNDTRIP_PASS tests=15`、`MACOS_HOST_PASS tests=16`、`WINDOWS_STATIC_OK`），改动面零越界（`OUT_OF_BOUNDS_COUNT=0`），`src/virtual/moon.pkg` 无违规依赖，`.deps/{delta,layout,locus}` 均 `dirty=0`（证据：`docs/split-and-virtual-table/evidence/cycle-3/verifier_ci.log`）。
- 独立对抗探针 `ADV-4..ADV-9` 全部通过（涵盖 `VirtualTable` 空列/零行/`header_height > viewport_height`、列宽收窄引发文本折行高度收敛与 `1.5x` `0px` 裂缝闭合、`Clear`+`ReplaceAll`+`QueueScheduler`+`set_column_width` 同步，以及 `VirtualTree` 折叠分支含展开 Pinned 后代时 `remove_subtree` 与 `set_expanded` 回调重入 `dispose()`）。

## 下一步要达成的结果

- **所属里程碑与步**：`M-01`（`src/virtual/` 竖切，当前已恢复为 `开放`） / `M-01.2`（续用同一工作者修复 `DEF-02` 与 `DEF-03`，补齐回归测试并通过全量门禁后重新将 `M-01` 标为 `待审`）。
- **需成立的不变量、输入范围与判定标准**：
  1. **可见后代计数/收集单一权威与先序插入不变量（闭合 `DEF-02`）**：
     - `VirtualTree` 内所有查询节点当前可见后代（数量或键序列）的逻辑必须自身严格遵守节点 `expanded` 状态（折叠节点的可见后代恒为空 / `0`），不得要求各调用方各自维护隐式 `if expanded` 前置守卫；
     - `VirtualTree::insert_node` 在全部位置（根节点与子节点、`index == 0` / 中间 / `index == siblings_len` 末尾）、全部前邻兄弟状态（叶子、展开分支含多层后代、折叠分支含单层及多层嵌套展开状态隐藏后代）以及插入单节点或已展开多节点子树时，可见扁平投影严格等于全树当前展开态的权威先序遍历结果；随后对其父节点执行 `collapse`、`expand` 或 `remove_subtree` 不得误删或错位任何后续无关兄弟/根节点。
  2. **`replace_roots` 精确增量通知不变量（闭合 `DEF-03`）**：
     - `VirtualTree::replace_roots` 执行时，已挂载的存续节点保留原 `OwnerScope`/`LayoutNodeId`/`SceneNodeId`，其 `data`/`depth`/`expanded`/`has_children` 与缩进原子性同步更新且对 `ctx.data` 订阅仅触发一次更新；
     - 本次新挂载的可见节点仅触发一次初始挂载读取，严禁被后续批量同步二次触发重复通知。
  3. **全量 `M-01` 与并行隔离不退化**：
     - 保持 `M-01.1`（`FenwickHeights`、`VirtualList`、`DEF-01`）与 `M-01.2`（`VirtualTable`、`VirtualTree`）全部既有功能、上界与严零清理不退化；
     - 改动严格限定在 `src/virtual/` 与 `docs/split-and-virtual-table/`，严禁运行无路径参数的裸 `moon fmt`/`moon info`，`.deps/{delta,layout,locus}` 保持 `dirty=0`。
- **完成条件**：
  1. 先在修复前代码上用覆盖 `DEF-02`（含单层及多层隐藏后代折叠兄弟后追加单节点与展开子树 + 后续 `collapse` 校验）与 `DEF-03`（`replace_roots` 同时断言存续行与新挂载行 `ctx.data` 通知次数）的回归测试证红，再实施结构性修复后证绿（`native`/`js`/`wasm-gc` 三后端全部通过），留存先红后绿证据于 `docs/split-and-virtual-table/evidence/cycle-4/`；
  2. 运行 `bash scripts/update-mbti.sh` 确认 `.mbti` 零漂移（如导出签名不变则零改动），运行完整 `bash scripts/ci.sh` 全 7 步零警告通过，并校验 `git diff --name-only "$(git merge-base origin/main HEAD)"..HEAD` 零越界与 `.deps/*` 均 `dirty=0`；
  3. 提交检查点并推送至 `origin split-and-virtual-table`，重新将 `M-01` 标为 `待审`，更新文末「工作者提案」。
- **下一圈（`cycle 4`）可二元判定预期**：
  1. **【推进预期】** `DEF-02` 与 `DEF-03` 均经先红后绿回归验证与结构性核验正式闭合，`src/virtual` 全部测试（含新增回归用例）在 `native`/`js`/`wasm-gc` 三后端 100% 通过，`M-01` 完整里程碑验收通过标为 `已完成`、`R-01` 退休，未达成编号要求项由 `6` 降至 `5`。
  2. **【门禁预期】** `bash scripts/update-mbti.sh` 零漂移、`bash scripts/ci.sh` 全 7 步退出码 `0` 零警告，改动面仅限 `src/virtual/` 与 `docs/split-and-virtual-table/`，`src/virtual/moon.pkg` 无违规依赖，`.deps/{delta,layout,locus}` 均 `dirty=0`。
- **预计投入**：续用工作者活动墙钟约 `5–8 分钟`；独立验收活动墙钟约 `3–5 分钟`。

## 门禁

- **当前应红（修复前复现 `DEF-02` 与 `DEF-03`）**：
  - `VirtualTree` 折叠兄弟后追加子节点与嵌套隐藏后代先序一致性断言（`DEF-02`，`ADV-1`/`ADV-10`）；
  - `VirtualTree::replace_roots` 新挂载行 `ctx.data` 单次通知断言（`DEF-03`，`ADV-3`）。
- **本步完成应绿（`M-01` 重新标 `待审` 全部门禁）**：
  - `bash scripts/update-mbti.sh && git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti'`
  - `moon check --deny-warn --target native ./src/virtual && moon check --deny-warn --target js ./src/virtual && moon check --deny-warn --target wasm-gc ./src/virtual`
  - `moon test --target native ./src/virtual && moon test --target js ./src/virtual && moon test --target wasm-gc ./src/virtual`（含 `DEF-02`、`DEF-03` 新增三后端回归用例）
  - 边界与依赖检查：`git diff --name-only "$(git merge-base origin/main HEAD)"..HEAD` 仅含 `src/virtual/` 与 `docs/split-and-virtual-table/`，且 `src/virtual/moon.pkg` 不含 `fluxionlab/prism/app` 或 `_native`
  - `bash scripts/ci.sh`（全 7 步零警告通过，含 `native`/`js`/`wasm-gc`、C11 `15/15`、macOS `16/16`、`WINDOWS_STATIC_OK` 与 `.deps/*` 零污染校验）
- **不得退化**：
  - `M-01.1` 全部 14 项 `FenwickHeights`/`VirtualList`/`DEF-01` 回归测试、`M-01.2` 既有 10 项 `VirtualTable`/`VirtualTree` 测试（含 1k vs 100k 上界与 `1.0x`/`1.5x`/`2.0x` `0px` 裂缝）及全部仓库基线门禁。

## 工作者提案

- **本步做了什么（`M-01.2` 续用修复 `DEF-02` 与 `DEF-03`）**：
  - **结构性修复 `DEF-02`（单一权威可见后代查询）**：在 `src/virtual/virtual_tree.mbt` 中使 `collect_visible_descendants(key)` 与 `count_visible_descendants(key)` 自身严格遵守 `if !node.expanded { return [] / 0 }` 契约，消除各调用方隐式前置守卫；调整 `set_expanded(key, false)` 先在 `node.expanded == true` 时度量待删可见后代数，再提交 `node.expanded = false` 与 `collapse_ops += 1` 后执行 `visible_list.splice`；清理 `remove_subtree` 中冗余的手工 `if target.expanded` 守卫，所有可见后代查询统一收口至单一权威口径。
  - **结构性修复 `DEF-03`（`replace_roots` 存续与新挂载行精确区分及原子批量同步）**：在 `replace_roots` 调用 `visible_list.replace_data(next_visible)` 前快照既有挂载映射 `pre_existing_mounted : Map[K, ScopeId]`，将 `replace_data`、移除旧 pin 与存续行同步包进同一 `self.rt.batch` 中，且仅对 `pre_existing_mounted.get(k) == Some(row.scope_id)` 的存续行更新 `content_layout` 缩进及 `data`/`depth`/`expanded`/`has_children` 原子——新挂载行仅在 `render_row` 初始挂载时读取一次最新数据，存续行在同一次批量事务中原子收到单次合并更新。
  - **同类普查与排除依据**：核查 `src/virtual/virtual_tree.mbt` 全部可见下标计算与后代遍历点（`collect_visible_descendants`、`count_visible_descendants`、`set_expanded`、`insert_node`、`remove_subtree`）及全部 `mounted_tree_rows` 原子写入点（`set_expanded`、`expand_all`、`collapse_all`、`insert_node`、`remove_subtree`、`update_node_data`、`replace_roots`）：其余路径无隐式前置守卫或向新挂载行重复写恒不等 `data_atom` 的问题。
  - **先红后绿回归验证**：先在修复前代码上添加覆盖 `DEF-02`（单层/多层嵌套隐藏后代折叠兄弟后追加单节点与展开子树 + 后续 `collapse`/`expand`/`remove_subtree`）与 `DEF-03`（`replace_roots` 同时断言新挂载行单次 `ctx.data` 通知与存续行单次原子合并更新）的三后端回归测试，运行证红（`24/26`，精确命中 `[1, 10, 2, 3, 11, 4] != [1, 10, 11, 2, 3, 4]` 与 `Some(["BrandNew-2", "BrandNew-2"]) != Some(["BrandNew-2"])`，证据：`docs/split-and-virtual-table/evidence/cycle-4/def02_def03_red.log`）；应用修复后在 `native`/`js`/`wasm-gc` 三后端全部 `26/26` 全绿（`evidence/cycle-4/virtual_checks.log`），`.mbti` 零漂移，完整 `bash scripts/ci.sh` 全 7 步零警告通过（`native 62/62`、`js 59/59`、`wasm-gc 59/59`、`C11_ROUNDTRIP_PASS tests=15`、`MACOS_HOST_PASS tests=16`、`WINDOWS_STATIC_OK`，`evidence/cycle-4/ci.log`），边界零越界且 `.deps/*` 均 `dirty=0`（`evidence/cycle-4/boundary_check.log`）。
  - 已将里程碑 `M-01` 重新标为 **`待审`**（代码修复检查点：`869553a22b9bd1a152dc1826554f1cb347d707c1`）。
- **实际投入**：约 `5 分钟`（预计 `5–8 分钟`，命中预计投入区间）。
- **对照预期的完成情况**：
  1. `DEF-02` 与 `DEF-03` 先红后绿回归与结构性修复完成，`src/virtual` 三后端 `26/26` 零警告全绿；
  2. `bash scripts/update-mbti.sh` 零漂移、`bash scripts/ci.sh` 全 7 步退出码 `0` 零警告、改动面仅限 `src/virtual/` 与 `docs/split-and-virtual-table/`、`src/virtual/moon.pkg` 无违规依赖、`.deps/{delta,layout,locus}` 均 `dirty=0`。
- **进度量的本步值及来源**：待 `cycle 4` 独立验收者复验确认，预计 `未达成的编号要求项(down)` 由 `6` 降至 `5`（`M-01` 标 `已完成`、`R-01` 退休，来源：`docs/split-and-virtual-table/evidence/cycle-4/{def02_def03_red.log,virtual_checks.log,ci.log,boundary_check.log}`）。
- **下一步提案及理由**：待 `cycle 4` 独立验收者全量复验 `M-01` 通过并退休 `R-01` 后，推进至 `M-02.1`（`src/widgets/` 建立 `moon.pkg` 并实现 `SplitPane` 与 `ScrollView`）。
- **复评或换量提案**：无。
- **向主 agent 提过的问题及得到的回答**：本轮续用无新增提问（严格遵守仅使用 `moon fmt ./src/virtual` 与 `bash scripts/update-mbti.sh`，`.deps/*` 保持 `dirty=0`）。
- **证据位置**：
  - 代码检查点：`869553a22b9bd1a152dc1826554f1cb347d707c1`（`src/virtual/{virtual_tree.mbt,virtual_tree_test.mbt}`）
  - 证据日志：`docs/split-and-virtual-table/evidence/cycle-4/{def02_def03_red.log,virtual_checks.log,ci.log,boundary_check.log}`
