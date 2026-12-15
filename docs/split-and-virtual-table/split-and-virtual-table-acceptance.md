# 验收记录：十万行窗口化列表表格树与高密度分栏滚动浮层控件（`split-and-virtual-table`）

> 当前轮次：`cycle 4` 独立验收完成，结论：**`接受`**（在干净克隆 `_build/verify-cycle-4` @ `1fec913` / 代码 `869553a` 上，`DEF-02` 与 `DEF-03` 均经先红后绿负向资格化与结构性核验正式闭合，`M-01` 全部验收命令、契约 `C-1` 与独立对抗探针 `C4-ADV-1..2` 在 `native`/`js`/`wasm-gc` 三后端全部通过；`M-01` 标为 **`已完成`**，`R-01` 标为 **`已退休`**，`milestones: 1/3`，`risks: 1/3`，`cycle: 4/6`，`current-milestone: M-02`，`progress: 未达成的编号要求项(down): 8, 7, 6, 6, 5`，`next-step` 推进至 `M-02.1`）。

## 未闭合缺陷

无（`M-01` 期间全部阻塞缺陷 `DEF-01`、`DEF-02`、`DEF-03` 均已闭合；`M-02` 尚未开始）。

## 根因与范围

### `M-01` 已闭合缺陷台账（归档备查）

1. **`DEF-02`（已闭合 · 修复提交 `869553a` · `状态模型缺维度` · `src/virtual`）**：
   - **逃逸证明与复验结论**：独立在干净克隆 `_build/verify-cycle-4` 上将 `src/virtual/virtual_tree.mbt` 回退至 `522ca35` 运行负向资格化，`DEF-02` 回归测试精确在目标断言失败（`[1, 10, 2, 3, 11, 4] != [1, 10, 11, 2, 3, 4]`）；还原至 `1fec913` 后三后端 `26/26` 全绿。
   - **结构性闭合与同类普查**：`collect_visible_descendants`（L515）与 `count_visible_descendants`（L554）已统一以 `if !node.expanded { return [] / 0 }` 为单一权威入口，`set_expanded` 先量后改再 splice，`remove_subtree`（L947）消除手工 `if target.expanded` 守卫，`insert_node`（L866）直接调用权威计数；独立对抗探针 `C4-ADV-1` 在多根混合展开/折叠嵌套树上系统验证全位置插入、重复 key 拒绝及交错 `collapse`/`expand`/`remove_subtree` 与权威先序遍历 100% 一致（三后端通过，证据：`docs/split-and-virtual-table/evidence/cycle-4/verifier_adversarial.log`）。
   - **复现判断**：首次修复即闭合，无复发。

2. **`DEF-03`（已闭合 · 修复提交 `869553a` · `状态模型缺维度` · `src/virtual`）**：
   - **逃逸证明与复验结论**：在干净克隆 `_build/verify-cycle-4` 回退 `src/virtual/virtual_tree.mbt` 至 `522ca35` 时，`DEF-03` 回归测试精确在目标断言失败（`Some(["BrandNew-2", "BrandNew-2"]) != Some(["BrandNew-2"])`）；还原至 `1fec913` 后三后端 `26/26` 全绿。
   - **结构性闭合与同类普查**：`replace_roots`（L1069-1130）在替换前快照 `pre_existing_mounted : Map[K, ScopeId]`，将 `visible_list.replace_data`、过时 pin 清理与存续行同步包入单一 `self.rt.batch`，仅对 `pre_existing_mounted.get(k) == Some(row.scope_id)` 的存续行更新缩进与响应式原子，彻底杜绝新挂载行双重通知；独立对抗探针 `C4-ADV-2` 覆盖 pinned 节点转隐藏再重新展开、隐藏节点转可见、存续行高度变化与全新节点，三后端全部通过且严零清理（证据：`docs/split-and-virtual-table/evidence/cycle-4/verifier_adversarial.log`）。
   - **复现判断**：首次修复即闭合，无复发。

3. **`DEF-01`（已闭合 · 修复提交 `c0751d9` · `多副本漂移` · `src/virtual`）**：`cycle 2` 闭合，`cycle 3`、`cycle 4` 无复发。

### `M-01` 完整验收与 `R-01` 退休核验摘要

- **干净克隆全量门禁**（`_build/verify-cycle-4` @ `1fec913`，证据：`docs/split-and-virtual-table/evidence/cycle-4/verifier_ci.log`）：
  - `bash scripts/update-mbti.sh` 零漂移；`src/virtual/moon.pkg` 仅依赖 `@delta`/`@layout`/`@locus`（无 `prism/app` 或 `_native`）；
  - `src/virtual` 在 `native`/`js`/`wasm-gc` 三后端 `--deny-warn` 类型检查与 `26/26` 确定性测试全绿；
  - `bash scripts/ci.sh` 全 7 步耗时 `10.43s` 退出码 `0` 零警告（`native 62/62`、`js 59/59`、`wasm-gc 59/59`、`C11_ROUNDTRIP_PASS tests=15`、`MACOS_HOST_PASS tests=16`、`WINDOWS_STATIC_OK`）；
  - 并行隔离边界：`git diff --name-only a70dbb5..1fec913` 仅含 `src/virtual/` 与 `docs/split-and-virtual-table/`（`OUT_OF_BOUNDS_COUNT=0`），`.deps/{delta,layout,locus}` 均 `dirty=0`。
- **契约 `C-1` 与量反映不了的完成条件逐条核实**：`1,000` vs `100,000`（`VirtualList` 100k、`VirtualTable` 100k、`VirtualTree` 100,300 含 200 层深链）逐帧核验 `active_scopes`、`layout.active_nodes`、`scene.active_nodes`、`scene.active_shaped_texts` 与 `measurer.active_shaped_count` 常数上界一致；全挂载 `flex_column` 逐框坐标、滚动后 `local_to_world_rect` 与 `content_size` 100% 一致；Pinned 离屏恢复与跨窗口 `Reorder` 零重建；`VirtualTable` `1.0x`/`1.5x`/`2.0x` 物理裂缝 `0px`；全部 22 项运行时测试均显式断言 `is_clean()` 与 `is_strictly_clean()`。`R-01` 风险正式退休。

## 下一步要达成的结果

- **所属里程碑与步**：`M-02`（`src/widgets/` 分栏、滚动条/静止悬停与桌面浮层状态机，当前状态 `开放`） / **`M-02.1`**（建立 `src/widgets/moon.pkg`、交付 `SplitPane` 与 `ScrollView` 及其三后端全量测试，保持 `M-02` `开放`）。
- **需成立的不变量、输入范围与判定标准**：
  1. **包边界与单向无环依赖（编号要求 7 / `D-01`）**：
     - 新建 `src/widgets/moon.pkg`（默认三后端同构，不设 `supported_targets`）；生产依赖仅允许 `@delta`、`@layout`、`@locus` 与 `fluxionlab/prism/wire`（复用 `@wire.CursorKind`）；黑盒测试可单向依赖 `fluxionlab/prism/virtual` 验证 `ScrollView` + `VirtualList` 联动；严禁导入 `fluxionlab/prism/app` 或任何 `src/*_native`；
     - 改动面严格限定在 `src/widgets/` 与 `docs/split-and-virtual-table/`，绝不修改 `src/virtual/`（除非存在经验证阻塞且须同步回归）、`src/focus/`、`src/editor/`、`src/app/`、`src/wire/`、`src/spine_native/`、`src/moon.pkg`、`platforms/`、`scripts/` 或 `.deps/*`。
  2. **`SplitPane` 可拖拽分栏容器（编号要求 4 / `D-05` / `C-2`）**：
     - 支持水平与垂直方向及任意嵌套组合（如水平分栏内嵌套垂直分栏），子面板与分隔条避免被父 flex 容器意外压缩；
     - 支持通过 `@locus.PointerRouter` 指针捕获执行跨界拖拽：拖拽起点在分隔条上按下，移动移出分隔条区域乃至进入负坐标（如 `(-250.0, -100.0)`）仍连续平滑调整分栏尺寸；
     - 支持最小/最大尺寸钳制、折叠吸附（拖至低于折叠阈值吸附为 `0.0`，反向拖出可恢复）、`click_count >= 2` 双击复位至默认分栏尺寸；
     - 分隔条声明对应方向光标 `@wire.CursorKind::ResizeEW`（水平分栏）或 `@wire.CursorKind::ResizeNS`（垂直分栏）；
     - 拖拽进行中遇到 `Up`、`Cancel` 或分栏节点/作用域中途卸载（`OwnerScope::dispose`）时，必须立即释放指针捕获并使 `router.diagnostics().active_captures == 0`；
     - 在 `1.0x`、`1.5x`、`2.0x` 三档缩放比下（含奇数及分数容器尺寸），相邻 `pane_a`、`divider`、`pane_b` 的物理右/下边缘与下一段物理左/上边缘严格重合（`0px` 裂缝，零重叠）。
  3. **`ScrollView` 平滑滚动与滚动条容器（编号要求 5 / `D-05` / `C-2`）**：
     - 滚动偏移唯一经 `SceneGraph::set_scroll_offset`（`W_children`）施加并钳制在 `[0, max_scroll_x] × [0, max_scroll_y]`，严禁对子内容二次扣除滚动偏移；
     - 支持平滑滚轮增量（覆盖立即步进与平滑插值步进）、水平/垂直滚动条轨道与滑块比例计算、轨道点击翻页及滑块指针捕获拖拽（含跨出滚动条区域与负坐标拖拽，拖拽中途卸载或 `Cancel` 时安全释放捕获使 `active_captures == 0`）；
     - 每次滚动偏移发生实际变更后自动调用 `PointerRouter::sync_hover(scene)` 并同步解析当前悬停光标，且不得在滚轮/滑块拖拽处理中私自调用 `scene.flush_frame()` 清空挂起脏区（保证宿主每帧唯一一次渲染不会收到误判 `noop`）；
     - 在静止鼠标悬停于滚动内容行（含 `ScrollView` 与 `VirtualList` 联动集成场景）上执行滚轮滚动与滑块拖拽时，精确触发旧悬停行 `Leave`、新进入指针下方行 `Enter` 与悬停光标更新。
  4. **生命周期严格清零**：
     - 所有 `SplitPane`、`ScrollView` 及其嵌套/联动测试在销毁与 `owner.dispose()` 后均须显式断言 `@delta.Runtime::diagnostics().is_clean()`、`@layout.LayoutEngine::diagnostics().is_clean()`、`@locus.SceneGraph::diagnostics().is_strictly_clean()` 与 `@locus.PointerRouter::diagnostics().is_strictly_clean()`（含 `active_captures == 0`）。
- **完成条件**：
  1. 完成 `src/widgets/moon.pkg`、`SplitPane`、`ScrollView` 及其在 `native`/`js`/`wasm-gc` 三后端全部通过的确定性测试（覆盖上述全部场景、边界、中途卸载、多缩放零裂缝及 `ScrollView` + `VirtualList` 静止悬停联动）；
  2. 执行至少两项独立负向变异/自查检验（如破坏中途卸载捕获释放或移除滚动后 `sync_hover` 调用）确认对应断言必红、还原后全绿，留存证据于 `docs/split-and-virtual-table/evidence/cycle-5/`；
  3. 仅使用带路径 `moon fmt ./src/widgets` 与 `bash scripts/update-mbti.sh` 同步 `.mbti`（严禁裸跑 `moon fmt`/`moon info`），通过完整 `bash scripts/ci.sh` 全 7 步零警告门禁并校验边界零越界与 `.deps/*` 均 `dirty=0`；
  4. 提交检查点并推送至 `origin split-and-virtual-table`，保持 `M-02` 为 **`开放`**，更新文末「工作者提案」与 `retro.md`。
- **下一圈（`cycle 5`）可二元判定预期**：
  1. **【推进预期】** `src/widgets/` 在 `native`/`js`/`wasm-gc` 三后端全部通过 `SplitPane` 与 `ScrollView`（含 `ScrollView` + `VirtualList` 联动静止悬停同步）测试，满足跨界/负坐标捕获、中途卸载 `active_captures == 0`、`1.0x`/`1.5x`/`2.0x` `0px` 裂缝、单次 `W_children` 偏移、滚轮后不清空挂起脏区且精确触发 `Leave`/`Enter` 及全诊断严零，编号要求 4、5 达成，未达成编号要求项由 `5` 降至 `3`。
  2. **【门禁预期】** `bash scripts/update-mbti.sh` 零漂移、`bash scripts/ci.sh` 全 7 步退出码 `0` 零警告，改动面仅限 `src/virtual/`、`src/widgets/` 与 `docs/split-and-virtual-table/`，`src/widgets/moon.pkg` 无违规依赖，`.deps/{delta,layout,locus}` 均 `dirty=0`。
- **预计投入**：工作者活动墙钟约 `12–16 分钟`；独立验收活动墙钟约 `4–6 分钟`。

## 门禁

- **当前应红（尚未实现）**：
  - `src/widgets/` 尚不存在（`SplitPane`、`ScrollView` 测试待建）。
- **本步完成应绿（`M-02.1` 检查点，保持 `M-02` `开放`）**：
  - `bash scripts/update-mbti.sh && git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti'`
  - `moon check --deny-warn --target native ./src/widgets && moon check --deny-warn --target js ./src/widgets && moon check --deny-warn --target wasm-gc ./src/widgets`
  - `moon test --target native ./src/widgets && moon test --target js ./src/widgets && moon test --target wasm-gc ./src/widgets`
  - 边界与依赖检查：`git diff --name-only "$(git merge-base origin/main HEAD)"..HEAD` 仅含 `src/virtual/`、`src/widgets/` 与 `docs/split-and-virtual-table/`，`src/widgets/moon.pkg` 不含 `fluxionlab/prism/app` 或 `_native`
  - `bash scripts/ci.sh`（全 7 步零警告通过，含 `native`/`js`/`wasm-gc`、C11 `15/15`、macOS `16/16`、`WINDOWS_STATIC_OK` 与 `.deps/*` 零污染校验）
- **不得退化**：
  - `M-01` 全部 26 项 `src/virtual` 三后端测试（含 `DEF-01`/`DEF-02`/`DEF-03` 回归、1k vs 100k 上界、`1.0x`/`1.5x`/`2.0x` 0px 裂缝）及全部仓库基线门禁。

## 工作者提案

- **步编号与里程碑状态**：`M-02.1`（`M-02` 保持 **`开放`**，待 `M-02.2` 补齐 `OverlayLayer`/`ContextMenu`/`Popover`/`Tooltip` 后标 `待审`）。
- **本步代码检查点提交**：`ebf1d95340d97de9aa8bef8323aa53035a42c350`（`feat(widgets): add SplitPane, ScrollView, and CursorRegistry for M-02.1`，已推送至 `origin split-and-virtual-table`）。
- **本步做了什么**：
  1. 新建同构子包 [`src/widgets/moon.pkg`](../../src/widgets/moon.pkg)：不设 `supported_targets`（默认三后端同构），生产依赖严格限定为 `@delta`、`@layout`、`@locus`、`fluxionlab/prism/wire`；测试依赖（`for "test"`）单向导入 `fluxionlab/prism/virtual` 用于 `ScrollView + VirtualList` 集成验证，零 `prism/app` 或 `_native` 依赖。
  2. 实现 [`src/widgets/common.mbt`](../../src/widgets/common.mbt)：封装 `WidgetError::ParentScopeDisposed`、有限非负几何净化、`apply_layout_patches_to_scene` 及作用域感知的 `CursorRegistry`（支持捕获节点祖先优先锁定拖拽光标、悬停路径由内向外解析光标与 `OwnerScope::on_cleanup` 自动清零）。
  3. 实现 [`src/widgets/split_pane.mbt`](../../src/widgets/split_pane.mbt)：
     - 纯函数求解器 `compute_split_geometry` 与 `SplitPane`（`Horizontal`/`Vertical` 及任意多级嵌套，提供 `bind_container_size` 响应式尺寸传导与 `with_flex_shrink(0.0)` 防压缩）；
     - 经 `@locus.PointerRouter` 指针捕获支持跨出分隔条乃至负坐标（如 `(-250.0, -100.0)`）的平滑无漂移拖拽，支持最小/最大尺寸钳制、超约束容器零溢出、折叠吸附（拖至 `< collapse_threshold` 吸附 `0.0`，反向拖出恢复）、`click_count >= 2` 双击复位（含折叠态复位且不残留捕获）、`Cancel` 与 **`OwnerScope::on_cleanup` 中途卸载立即调用 `release_pointer_capture`**（保证 `router.diagnostics().active_captures == 0`）；
     - 注册 `ResizeEW` / `ResizeNS` 光标并在 `1.0x`/`1.5x`/`2.0x` 下经 `@layout` 累积边缘像素对齐实现 `pane_a`/`divider`/`pane_b` 零物理像素裂缝（含同轴与正交嵌套世界坐标边链校验）。
  4. 实现 [`src/widgets/scroll_view.mbt`](../../src/widgets/scroll_view.mbt)：
     - 纯函数 `compute_scrollbar_metrics`（比例计算、`min_thumb_length` 钳制、`Auto`/`Always`/`Never` 策略与退化安全）与 `ScrollView`；
     - 滚动偏移唯一经 `SceneGraph::set_scroll_offset`（`W_children`）施加并钳制在 `[0, max_scroll_x] × [0, max_scroll_y]`，零二次扣除；支持 `delegate_scroll_offset=true` 无双减包装 `VirtualList`；
     - 支持立即步进与确定性平滑插值步进（`smooth_scroll=true` + `step_smooth_scroll`）、水平/垂直滚动条轨道点击翻页及滑块指针捕获拖拽（含跨界/负坐标拖拽、`Cancel` 与 `on_cleanup` 中途卸载捕获立即归零）；
     - 单一提交路径 `commit_scroll` 在每次滚动偏移实际变化后**不调用 `scene.flush_frame()`**（保留挂起脏区供宿主单次 `render_frame`），直接调用 `router.sync_hover(scene)` 并同步刷新悬停光标。
  5. 编写三后端确定性测试 [`src/widgets/split_pane_test.mbt`](../../src/widgets/split_pane_test.mbt)（6 项）与 [`src/widgets/scroll_view_test.mbt`](../../src/widgets/scroll_view_test.mbt)（6 项，含 1,000 行 `ScrollView + VirtualList` 联动静止悬停/光标/零双减/常数挂载上界测试及 `SplitPane + ScrollView` 联动测试），所有运行时测试末尾均显式断言 `rt`/`layout` `is_clean()`、`scene`/`router` `is_strictly_clean()` 与 `cursors.is_clean()`。
  6. 仅使用 `moon fmt ./src/widgets` 与 `bash scripts/update-mbti.sh` 生成并纳入 [`src/widgets/pkg.generated.mbti`](../../src/widgets/pkg.generated.mbti)。
- **实际投入**：活动墙钟约 `13 分钟`（预计 `12–16 分钟`）。
- **对照预期的完成情况**：
  1. **推进预期（自查通过，待独立验收判定）**：`src/widgets` 全部 `12/12` 测试在 `native`、`js`、`wasm-gc` 三后端 `--deny-warn` 全绿（证据：`docs/split-and-virtual-table/evidence/cycle-5/widgets_checks.log`）；完成两项独立负向变异检验：
     - 变异 1（移除 `SplitPane` `on_cleanup` 中的 `release_pointer_capture`）：2 项中途卸载测试精确在 `active_captures == 0` 断言失败（`1 != 0`，退出码 `2`，证据：`docs/split-and-virtual-table/evidence/cycle-5/mutation_split_capture_red.log`），还原后 `12/12` 全绿；
     - 变异 2（移除 `ScrollView::commit_scroll` 中的 `router.sync_hover(self.scene)`）：4 项静止悬停/滚轮/平滑滚动/滑块拖拽及 `ScrollView + VirtualList` 联动测试全部精确在 `Leave`/`Enter` 断言失败（`8 passed, 4 failed`，退出码 `2`，证据：`docs/split-and-virtual-table/evidence/cycle-5/mutation_scroll_sync_hover_red.log`），还原后 `12/12` 全绿。
  2. **门禁预期（自查通过，待独立验收判定）**：`bash scripts/ci.sh` 全 7 步零警告通过（`native 74/74`、`js 71/71`、`wasm-gc 71/71`、`C11_ROUNDTRIP_PASS tests=15`、`MACOS_HOST_PASS tests=16`、`WINDOWS_STATIC_OK`，退出码 `0`，证据：`docs/split-and-virtual-table/evidence/cycle-5/ci.log`）；并行隔离边界 `OUT_OF_BOUNDS_COUNT=0`、`FORBIDDEN_DEPS_COUNT=0`、`.deps/{delta,layout,locus}` 均 `dirty=0`（证据：`docs/split-and-virtual-table/evidence/cycle-5/boundary_check.log`）。
- **进度量的本步值及来源**：自测 `未达成的编号要求项 = 3`（较上圈 `5` 减少 `2`，即编号要求 4 `SplitPane` 与编号要求 5 `ScrollView` 已交付三后端测试与变异证据，剩余编号要求 6 浮层、编号要求 7 终验封口、编号要求 8 PR+CI 合入 `main`；最终计数以独立验收者复跑裁定为准）。
- **下一步提案及理由**：提案 `cycle 5` 独立验收通过 `M-02.1` 后推进至 **`M-02.2`**（在 `src/widgets/` 实现 `OverlayLayer`、`compute_overlay_rect`、`ContextMenu`、`Popover` 的 `DismissScrim`/`PassThroughBoxNone` 双遮罩模式与确定性时钟 `Tooltip`，完成后将 `M-02` 标为 `待审` 并准备退休 `R-02`）。
- **复评或换量提案**：无（进度量单调收敛，实耗 `13m` 落在预计区间内，无方案偏差或阻塞）。
- **向主 agent 提过的问题及得到的回答**：无。
