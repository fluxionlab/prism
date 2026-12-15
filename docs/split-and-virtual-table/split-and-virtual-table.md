```text
status: 实现中
design-round: 0/3
cycle: 9/6
current-milestone: M-03
milestones: 2/3
risks: 2/3
progress: 未达成的编号要求项(down): 8, 7, 6, 6, 5, 5, 4, 3, 3, 1
reentries: 0
next-step: M-03.1: 执行并行边界与依赖自检，合并最新 origin/main（git fetch origin && git merge --no-edit origin/main，禁用 rebase），通过本地 bash scripts/ci.sh 全量零警告门禁后推送 origin split-and-virtual-table，创建 PR 并轮询确认 GitHub Actions ubuntu-latest/macos-latest/windows-latest 三平台矩阵全绿，执行 gh pr merge split-and-virtual-table --merge（不传 --delete-branch），留存三平台 CI 证据并将 M-03 标为 待审
```

# 设计文档：十万行窗口化列表表格树与高密度分栏滚动浮层控件（`split-and-virtual-table`）

## 1. 背景与基线

- **任务来源**：队列 `/Users/draco/Work/fluxionlab/prism/main/docs/prism/prism.md` 中的 `Q-04`（`split-and-virtual-table`）及「各项共同约定」，需求全文固化于 [`docs/split-and-virtual-table/split-and-virtual-table-task.md`](split-and-virtual-table-task.md)。
- **任务开始基线**（证据：`docs/split-and-virtual-table/evidence/d0/baseline_env.log`、`baseline_ci.log`）：
  - Worktree：`/Users/draco/Work/fluxionlab/prism/split-and-virtual-table`，分支 `split-and-virtual-table`（自 `origin/main` 切出）。
  - Git revision：`a70dbb5f0f531c208302e108c7e26e557391d231`（干净基线，除本任务新生成的 `docs/split-and-virtual-table/` 外零改动）。
  - 只读上游修订：`.deps/delta` `77b41bb`、`.deps/layout` `c36d709`、`.deps/locus` `bb7d918`（均 `dirty=0`，等价于 `.github/workflows/ci.yml` 固定验证的上游提交）。
  - 工具链：`moon 0.1.20261207 (454d7df 2026-12-07)`、Node `v26.13.0`。
  - 既有包清单：`./src/moon.pkg`、`./src/wire/moon.pkg`、`./src/app/moon.pkg`、`./src/spine_native/moon.pkg`；`src/virtual/` 与 `src/widgets/` 尚不存在。
  - 基线全量门禁：`bash scripts/ci.sh` 退出码 `0`（热启动 `3s`，冷启动 `12s`：`native 36/36`、`js 33/33`、`wasm-gc 33/33`、`C11_ROUNDTRIP_PASS tests=15`、`MACOS_HOST_PASS tests=16`、`WINDOWS_STATIC_OK`）。
- **已验证的上游与脚本事实**：
  - `scripts/ci.sh` 与 `scripts/update-mbti.sh` 均通过 `find ./src -name "moon.pkg"` 动态发现子包，新增 `src/virtual/moon.pkg` 与 `src/widgets/moon.pkg` 无需修改 `scripts/` 或 `src/moon.pkg` 即可自动纳入格式化、`.mbti` 漂移检查与 `native`/`js`/`wasm-gc` 三后端 `--deny-warn` 类型检查与测试。
  - `@layout`（`.deps/layout/src/flex/absolute.mbt`、`flex_test.mbt`、`geom/pixel_grid.mbt`）已完整支持 `Position::Absolute` + `inset` 定位、溢出 `content_size` 计算及右结合累积边缘像素对齐 `round_rect_to_pixel_grid`。
  - `@locus`（`.deps/locus/src/input/router.mbt`、`hit_testing.mbt`、`primitive/visual.mbt`、`display_list/builder.mbt`）已完整支持 `SceneGraph::set_scroll_offset`（`W_children`）、`local_to_world_rect`、`z_index` 逆绘制序命中、`PointerRouter::{set_pointer_capture, release_pointer_capture, sync_hover}` 与失活捕获自愈、`PointerEvents::BoxNone`（`tests_self=false, tests_children=true`），以及无墨水 `BoxVisual::new(fill=Paint::none())`（`local_ink_bounds=Rect::empty()` 零绘制指令零脏区，但 `contains_local_point=true` 可拦截命中）。
  - `@delta`（`.deps/delta/src/patch/types.mbt`、`list/pkg.generated.mbti`、`core/pkg.generated.mbti`）已提供全量 `ListPatch::{Splice, SetAt, Reorder, ReplaceAll, Clear}`、`ReorderInfo::{apply_to_array, for_each_move, new_index_of}` 与 `Runtime::try_create_child_scope(owner=parent)`（在 `DISPOSING` 与已销毁状态下返回 `None`）。

---

## 2. 目标与完成定义

| Task 条目 | 承重关系 | 确立方式 |
|---|---|---|
| 核心目标 1 | — | 契约 `C-1`：三后端同构测试验证 `src/virtual/` 消费全量 5 种 `ListPatch`、拒绝重复 key、`1,000` vs `100,000` 行窗口化常数上界、全挂载逐框坐标与内容总尺寸 100% 一致、头插/变高锚点保持、跨窗口 `Reorder`、快速反向滚动、Pinned 行离屏恢复零销毁重建、`VirtualTable` 列宽联动无裂缝、`VirtualTree` 展开/折叠投影及卸载严零诊断 |
| 核心目标 2 | — | 契约 `C-2`：三后端同构测试验证 `src/widgets/` `SplitPane` 嵌套/指针捕获跨界与负坐标拖拽/中途卸载释放/最小最大钳制/折叠吸附/双击复位/光标/`1.0x`/`1.5x`/`2.0x` 零裂缝、`ScrollView` 单次 `W_children` 滚动/滑块捕获拖拽/滚轮后静止指针 `sync_hover`（`Leave`/`Enter`/光标）、`OverlayLayer` 高 `z_index` 四边翻转钳制/`ContextMenu`/`Popover` `BoxNone` 遮罩关闭/`Tooltip` 确定性时钟延迟启停取消及卸载严零诊断 |
| 核心目标 3 | — | 契约 `C-3`：`git diff --name-only` 强隔离边界检查、`moon.pkg` 无环依赖检查、`bash scripts/update-mbti.sh` 零漂移、`bash scripts/ci.sh` 三后端与既有原生门禁零警告全绿、合并 `origin/main` 并经 PR 三平台 CI（`ubuntu-latest`、`macos-latest`、`windows-latest`）全绿合入 `main` 与 `origin/main` 干净克隆复验 |
| 编号要求 1 | 承重：核心目标 1 | `C-1`（`M-01.1`）：`VirtualList` 5 种 `ListPatch` + 重复 key 拒绝 + `try_create_child_scope` + `DISPOSING` 安全放弃 + 视口/Overscan/Pinned 物化测试 |
| 编号要求 2 | 承重：核心目标 1 | `C-1`（`M-01.1`）：`FenwickHeights` `O(log N)` 定位与更新 + 头插/首行变高锚点保持 + 未滚动父坐标对接 `W_children` + 全挂载逐框对照 + `1,000` vs `100,000` 常数上界 + Pinned 行零重建 |
| 编号要求 3 | 承重：核心目标 1 | `C-1`（`M-01.2`）：`VirtualTable` 列宽联动/表头单元格对齐/多缩放零裂缝 + `VirtualTree` 展开折叠增量投影/十万级节点上界/严零清理 |
| 编号要求 4 | 承重：核心目标 2 | `C-2`（`M-02.1`）：`SplitPane` 水平垂直嵌套 + 跨界/负坐标指针捕获 + 中途卸载与 `Cancel` 释放 + 最小最大钳制/折叠吸附/双击复位 + `ResizeEW`/`ResizeNS` 光标 + `1.0x`/`1.5x`/`2.0x` 零裂缝 |
| 编号要求 5 | 承重：核心目标 2 | `C-2`（`M-02.1`）：`ScrollView` `set_scroll_offset` 范围钳制零二次扣除 + 平滑滚轮 + 滚动条滑块比例与指针捕获拖拽 + 滚动后自动 `PointerRouter::sync_hover` 静止鼠标 `Leave`/`Enter` 与光标同步 |
| 编号要求 6 | 承重：核心目标 2 | `C-2`（`M-02.2`）：高 `z_index` 浮层定位器（`local_to_world_rect` + 四边自动翻转/钳制防裁切）+ `ContextMenu` / `Popover`（含 `BoxNone` 遮罩点击关闭与内部交互透传）+ `Tooltip` 确定性时钟延迟启停与取消 |
| 编号要求 7 | 承重：核心目标 3 | `C-3`（每步持续校验，`M-02.2` 本地封口）：改动面仅限 `src/virtual/`、`src/widgets/`、`docs/split-and-virtual-table/`；单向无环依赖零反向导入 `app`/`*_native`；三后端零警告与全诊断严零 |
| 编号要求 8 | 承重：核心目标 3 | `C-3`（`M-03.1`）：合入最新 `origin/main`、PR 三平台 CI 全绿经 `gh pr merge split-and-virtual-table --merge` 合入 `main` 并在 `origin/main` 干净克隆独立复验 |

**完成定义**：契约 `C-1..C-3` 全部通过、残余为 `0`，风险 `R-01..R-03` 全部 `已退休`，里程碑 `M-01..M-03` 全部 `已完成`，且最终产物已通过 PR+三平台 CI 合入 `origin/main` 并经独立干净克隆复验通过。

---

## 3. 决定登记

### D-01：包边界与单向无环依赖拓扑
- **结论**：新建两个独立同构子包：
  - `src/virtual/moon.pkg`（`fluxionlab/prism/virtual`）：仅依赖 `fluxionlab/delta`、`fluxionlab/layout`、`fluxionlab/locus`。
  - `src/widgets/moon.pkg`（`fluxionlab/prism/widgets`）：生产依赖仅 `fluxionlab/delta`、`fluxionlab/layout`、`fluxionlab/locus`、`fluxionlab/prism/wire`（复用 `@wire.CursorKind` 避免在 `Q-05` 集成时出现双光标枚举）；黑盒测试可单向依赖 `fluxionlab/prism/virtual` 验证 `ScrollView` + `VirtualList` 联动静止悬停同步。
  - 两包均不声明 `supported_targets`（默认三后端同构），严禁导入 `fluxionlab/prism/app` 或任何 `src/*_native`，且不改动 `src/moon.pkg`、`src/wire/`、`src/app/`、`src/spine_native/`、`platforms/` 或 `scripts/`。
- **理由**：严格遵守并行 worktree 边界与单向无环包依赖铁律，确保与并行 `Q-03` 合入 `main` 零冲突，并为 `Q-05` 在 `src/app/` 聚合做好零适配成本准备。
- **证据位置**：`docs/split-and-virtual-table/evidence/d0/baseline_env.log`、`scripts/ci.sh` L20-30、`src/wire/pkg.generated.mbti` L100-109。
- **被否替代方案**：在 `src/widgets/` 内重复定义独立 `WidgetCursor` 枚举（会导致 `Q-05` 额外做双向映射并引发多副本漂移）；或在 `src/app/` 中直接添加示例（违反并行 worktree 强隔离红线）。
- **返工后果**：若在 `moon.pkg` 中误引入 `app` 或修改其他包，将直接违反核心目标 3 并与 `Q-03` 冲突，需重写包依赖。

### D-02：窗口化双矩阵坐标协议与动态行高 Fenwick 树
- **结论**：
  - 行高前缀和由 `FenwickHeights`（1-indexed Binary Indexed Tree，存储有限非负 `Double` 高度，默认估计行高 `> 0.0`）维护，支持 `O(log N)` 单行高度更新、前缀和查询 `offset_of(idx)` 及二进制倍增 `find_index_at_offset(y)`；对 `SetAt` 执行 `O(log N)` 单点更新、对 `Swap` 执行 `2 * O(log N)` 更新、对批量 `Splice`/`Reorder`/`ReplaceAll` 更新底层高度数组后线性 `O(N)` 重建 BIT（十万行无节点分配）。
  - 布局与场景拓扑严格采用两层：`viewport_layout`（显式 `(viewport_w, viewport_h)`、`Overflow::Scroll`）/`viewport_scene`（`ClipShape::rect(0, 0, viewport_w, viewport_h)` + `set_scroll_offset(Vec2::new(scroll_x, scroll_y))`）包裹单一 `content_layout`（`width = px(content_w)`、`height = px(total_height)`）/`content_scene`；每个物化行节点作为 `content_layout` 的 `Position::Absolute` 子节点（`inset.top = px(row_y)`、`inset.left = px(0.0)`）与 `content_scene` 的直接子节点。行节点永远持有**未滚动父内容局部坐标**，滚动平移仅由 `viewport_scene` 的 `W_children` 施加一次，严禁二次扣除 `scroll_offset`。
  - 动态行高回写与视觉滚动锚点保持：在结构补丁（头插、视口上方删除）或行高更新/布局测量回写前记录视觉锚点 `(anchor_key, anchor_delta = scroll_y - offset_of(anchor_idx))`；变更完成后若 `anchor_key` 仍存活且发生位移（默认在 `scroll_y > 0.0` 或显式启用顶锚模式时），按 `scroll_y = clamp(offset_of(new_anchor_idx) + anchor_delta, 0.0, max_scroll_y)` 自动校正，消除视口跳变；每帧测量回写以有界收敛迭代（最多 2 轮）保证坐标与 `content_layout` 总高一致。
- **理由**：直接复用 `@layout` 已验证的 `Position::Absolute` + `content_size` 与 `@locus` `W_children`，保证小规模全挂载对照集逐框坐标与内容总尺寸 100% 一致，且 Pinned 行滚出视口时自然留在其未滚动位置并由 `ClipShape` 裁剪，零销毁重建。
- **证据位置**：`.deps/layout/src/flex/absolute.mbt`、`.deps/layout/src/flex/flex_test.mbt` L2573-2796、`src/upstream_contract_test.mbt` L187-253。
- **被否替代方案**：用 `top_spacer + visible_flow_rows + bottom_spacer` 三段流式布局（无法自然容纳离屏 Pinned 行而不打乱流式顺序，且头插/离屏高度变更易与 Pinned 行冲突）；或手动将 `row_y - scroll_y` 写入行节点（违背禁止二次扣除滚动偏移铁律）。
- **返工后果**：若坐标协议错误导致二次扣除滚动偏移或与全挂载对照集偏差，需重写 `VirtualList`、`VirtualTable` 与 `VirtualTree` 的布局映射层。

### D-03：`ListPatch` 全量消费、重复业务 key 原子拒绝与 Pinned 作用域隔离
- **结论**：
  - `VirtualList[T, K]` 持有 `keys : Array[K]` 与 `key_to_index : Map[K, Int32]` 镜像，通过 `items.on_change(scheduler~, ...)` 消费全部 5 种 `ListPatch`（`Splice`、`SetAt`、`Reorder`、`ReplaceAll`、`Clear`）。
  - 构造（`try_new`）及每条增量补丁提交前先验证业务 key 唯一性：若检测到重复 key（包括初始化重复、`Splice` 插入已存在且未被本次删除的 key、`SetAt` 将键改为其他行已占用的 key、`ReplaceAll` 内部含重复 key），以结构化错误 `VirtualListError::DuplicateKey` 拒绝该次提交（记录 `last_error` 并触发可选错误回调），不污染内部索引表与已挂载作用域。
  - 物化集合精确定义为 `desired = [vis_start - overscan, vis_end + overscan] ∩ [0, N) ∪ { idx(k) | k ∈ pinned_keys ∧ k ∈ live_keys }`。仅对离开 `desired` 的 key 销毁行作用域，仅对新进入 `desired` 的 key 通过 `rt.try_create_child_scope(owner=parent_scope)` 创建独立行作用域（返回 `None` 时立即放弃分配，保证父作用域 `DISPOSING` 零泄漏）。存续 key（含 `Reorder` 移动、`SetAt` 同 key 更新、Pinned 行离屏再回屏）严禁销毁重建，仅更新其 `row_item`/`row_index` 信号与绝对 `top` 位置。
- **理由**：彻底消除重复 key 静默覆写与 `DISPOSING` 泄漏，使 `1,000` 行与 `100,000` 行的存活 `OwnerScope`/`LayoutNodeId`/`SceneNodeId`/塑形段落数严格受 `window + overscan + pinned` 常数上界约束。
- **证据位置**：`src/upstream_contract_test.mbt` L345-431、`.deps/delta/src/patch/types.mbt` L35-760。
- **被否替代方案**：发现重复 key 时覆盖旧槽位或按数组下标作为身份（违反“明确拒绝重复业务 key”与 `Reorder`/Pinned 身份不变量）。
- **返工后果**：若身份键与补丁对账模型出错，将导致 Pinned 行重建、作用域泄漏或十万行重排错位，需重构核心对账器。

### D-04：`VirtualTable` 列宽联动与 `VirtualTree` 增量扁平投影复用 `VirtualList`
- **结论**：
  - `VirtualTable[T, K]` 组合复用 `VirtualList[T, K]` 作为纵向行窗口化内核，另维护列定义表 `Array[TableColumn]`（id、width、min_width、max_width、resizable）及一个独立水平同步表头视口（`header_viewport_scene.set_scroll_offset(Vec2::new(scroll_x, 0.0))`）。行内与表头单元格使用 `flex_row()` 紧邻排列或等宽累积布局，经 `@layout` `scale_factor` 像素网格对齐保证列边界 `0px` 裂缝；调整列宽时仅更新表头、总内容宽与当前物化行（`O(window + overscan + pinned)`）的单元格宽度信号。
  - `VirtualTree[T, K]` 维护全树节点存储（按唯一业务 key 索引，拒绝全树范围重复 key）、子节点有序表及展开态，维护当前可见扁平投影 `RxList[VisibleTreeRow[T, K]]` 并交由 `VirtualList` 窗口化挂载。展开节点时向可见 `RxList` 执行精确 `splice(idx + 1, 0, descendants)`，折叠时执行 `splice(idx + 1, visible_descendant_count, [])` 并仅通过细粒度 `Atom[Bool]` 更新该行展开指示态，确保未折叠兄弟与 Pinned 节点作用域零销毁重建。
- **理由**：单一窗口化权威写者（杜绝多副本漂移），同时使 `VirtualTable` 与 `VirtualTree` 天然继承十万行上界、视觉锚点保持、Pinned 保留与严零诊断。
- **证据位置**：`.deps/layout/src/geom/pixel_grid.mbt` L31-82、`.deps/delta/src/list/pkg.generated.mbti` L48。
- **被否替代方案**：为表格和树各重写一套虚拟滚动引擎（制造三份窗口化副本，极易在 `Reorder`/Pinned/锚点处漂移）。
- **返工后果**：若将表头纵向塞入内容滚动画布会导致表头滚走；将列宽变更全量遍历 `100,000` 行会破坏 `O(window)` 增量目标。

### D-05：`SplitPane` 像素网格无裂缝、`ScrollView` 自动 `sync_hover` 与捕获卸载清零
- **结论**：
  - `SplitPane` 容器采用 `@layout.flex_row()`（水平分栏）或 `@layout.flex_column()`（垂直分栏）承载三个紧邻子节点：`pane_a`（`px(size_a)`）、`divider`（`px(divider_size)`，声明 `@wire.CursorKind::{ResizeEW, ResizeNS}`）、`pane_b`（`px(max(0.0, total - size_a - divider_size))`）。当 `LayoutEngine::compute(..., scale_factor=scale)` 求解时，右结合累积边缘像素对齐保证三者在 `1.0x`/`1.5x`/`2.0x` 下物理边缘无缝重合（`0px` 裂缝）；同时提供基于当前容器尺寸的纯函数几何检查接口与嵌套支持。
  - `SplitPane` 分隔条与 `ScrollView` 滚动条滑块在 `Down`（单次左键）时通过 `router.set_pointer_capture(pointer_id, handle_scene)` 捕获指针，在 `Move` 中按世界坐标增量（支持跨出分隔条/轨道乃至负坐标）连续更新分栏尺寸或滚动偏移，在 `Up`、`Cancel` 以及 **`OwnerScope::on_cleanup` 中途卸载回调中显式调用 `router.release_pointer_capture(pointer_id)`**，保证卸载当刻 `router.diagnostics().active_captures == 0`。
  - `SplitPane` 支持最小/最大尺寸钳制、折叠吸附阈值（拖至 `< collapse_threshold` 吸附到 `0.0`，反向拖出恢复）及 `click_count >= 2` 双击复位至默认分栏尺寸。
  - `ScrollView` 将滚动偏移唯一写入 `viewport_scene.set_scroll_offset(Vec2::new(sx, sy))`（钳制在 `[0, max_scroll_x] × [0, max_scroll_y]`），处理 `Wheel` 增量（支持平滑系数/多步插值步进与立即步进）及滑块拖拽/轨道点击翻页；每次滚动偏移实际变更并刷新场景帧后自动调用 `router.sync_hover(scene)` 并更新解析后的当前悬停光标。
- **理由**：直接消除跨界拖拽丢事件、中途卸载留死捕获、分栏分数 DPI `1px` 裂缝及静止鼠标下滚轮不触发 `Leave`/`Enter` 四类高发缺陷。
- **证据位置**：`.deps/layout/src/geom/pixel_grid.mbt` L20-82、`.deps/locus/src/input/router.mbt` L351-386 & L1073-1160、`src/upstream_contract_test.mbt` L313-334。
- **被否替代方案**：仅依赖下一次指针事件才触发 `PointerRouter` 死捕获自愈（若卸载后立刻检查 `is_strictly_clean()` 会因 `active_captures > 0` 失败）；或分别独立对 `pane_a`/`divider`/`pane_b` 宽高取整（在 `1.5x` 下产生 `1px` 裂缝）。
- **返工后果**：若未在 `on_cleanup` 释放捕获或未在滚轮后调用 `sync_hover`，将直接破坏核心目标 2 验收条件。

### D-06：高 `z_index` 浮层定位器、`BoxNone` 遮罩语义与确定性时钟 `Tooltip`
- **结论**：
  - `OverlayLayer` 作为高 `z_index`（默认 `10_000` 起步）的浮层根容器，自身设置 `PointerEvents::BoxNone`（`tests_self=false, tests_children=true`），空闲时与非模态浮层绝不拦截底层交互。
  - 纯函数定位器 `compute_overlay_rect(anchor_world, overlay_size, viewport, placement, offset, padding)`（输入锚点世界包围盒由 `scene.local_to_world_rect` 计算，自动叠加祖先滚动与变换）按优先方向摆放，主/副轴任一侧超出视口裁剪区时自动向对侧翻转，再严格钳制进视口边界（含右下角右键点击自动向左上翻转、超宽/超高浮层贴边不溢出不产生 `NaN`）。
  - `ContextMenu` 与 `Popover` 挂载于 `BoxNone` 浮层容器内，提供两种遮罩策略（均经测试验证）：
    - `BackdropPolicy::DismissScrim`（默认）：在浮层面板（`z_index = base + 1`, `PointerEvents::Auto`）下方放置全视口无墨水遮罩节点（`BoxVisual::new(fill=Paint::none())`, `PointerEvents::Auto`, `z_index = base`），`local_ink_bounds == Rect::empty()`（零绘制指令、零全屏脏区），点击浮层外部命中遮罩即关闭浮层而不误触底层控件，点击浮层内部命中面板/菜单项正常触发；
    - `BackdropPolicy::PassThroughBoxNone`：遮罩节点保持 `PointerEvents::BoxNone`（点击直接透传至底层），由挂在场景根节点的外部点击观察者在点击路径不包含浮层面板时自动关闭浮层。
  - `Tooltip` 使用确定性时钟状态机（`Hidden` / `PendingOpen(deadline_ms)` / `Open`），通过外部注入 `now_ms` 与 `tick(now_ms)` 推进（不依赖系统真时钟或线程休眠，三后端 100% 确定性），浮层节点设为 `PointerEvents::None` 防止抢占触发器悬停，收到 `Leave`、`Down`、`Cancel` 或宿主/触发器作用域销毁时立即取消待打开状态并清理浮层节点。
- **理由**：同时覆盖阻断式右键菜单/弹层与透传式 `BoxNone` 遮罩点击关闭，利用 `@locus` 无墨水盒零重绘特性杜绝弹出菜单引发全屏重绘，并保证 `Tooltip` 三后端完全确定性无泄漏。
- **证据位置**：`.deps/locus/src/input/hit_testing.mbt` L347-420、`.deps/locus/src/primitive/visual.mbt` L95-110 & L470-531、`.deps/locus/src/display_list/builder.mbt` L160-188。
- **被否替代方案**：给遮罩设置半透明纯色填充（会导致每次开关菜单产生全窗口重绘脏区）；或用真墙钟 `sleep` 测试 `Tooltip`（导致测试慢且在 `js`/`wasm-gc` 不可移植）。
- **返工后果**：若误将遮罩自身设为 `BoxNone` 却未装外部关闭观察者，外部点击不会关闭弹层；若遮罩阻断了面板内部点击，菜单项将无法选中。

---

## 4. 风险清单

| 风险 ID | 不确定的量 | 依赖它的决定 | 消除方式与分支 | 目标里程碑 | 状态 |
|---|---|---|---|---|---|
| `R-01` | `100,000` 行规模下，可变行高 Fenwick 树 + `Position::Absolute` + 动态测量回写 + 视觉锚点保持在 `native`/`js`/`wasm-gc` 三后端上的坐标一致性、上界严格性与性能（是否会出现超标重建或与全挂载对照偏差） | `D-02`、`D-03`、`D-04` | 在 `M-01.1` 竖切上直接运行 `1,000` vs `100,000` 行窗口化上界测试与小规模全挂载逐框坐标对照（覆盖头插、变高、跨窗口 `Reorder`、快速反向滚动与 Pinned 离屏恢复）；若全量 `O(N)` BIT 重建在 `js`/`wasm-gc` 连续高频单行插入下过慢，分支切换为增量块/惰性重建或 chunked prefix-sum，保持外部契约不变 | `M-01` | 已退休 |
| `R-02` | `SplitPane` 与 `ScrollView` 指针捕获在拖拽中途节点卸载（`OwnerScope::dispose`）与多级嵌套 `1.0x`/`1.5x`/`2.0x` 分数缩放下的边界闭合及 `is_strictly_clean()` 表现，以及 `BoxNone` 遮罩与 `ContextMenu`/`Popover` 内部/外部命中顺序 | `D-05`、`D-06` | 在 `M-02.1` 与 `M-02.2` 对抗测试中覆盖拖拽中途卸载、负坐标跨界、`1.0x`/`1.5x`/`2.0x` 分数尺寸缝隙检测、静止鼠标滚轮 `sync_hover` 与四边贴边翻转/`BoxNone` 遮罩双模式；若 `flex_row` 浮点尾差在特定奇数宽度触发 `1px` 缝隙，分支在 `SplitPane` 几何同步中直接采用 `@layout.round_rect_to_pixel_grid` 统一取整口径 | `M-02` | 已退休 |
| `R-03` | 与并行进行的 `Q-03`（`focus-and-text-editor`）合入 `origin/main` 时是否存在文件/台账/CI 冲突，以及新增 `src/virtual/`、`src/widgets/` 在远端 `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台矩阵下的测试耗时与零警告表现 | `D-01` | `M-03.1` 严格校验 `git diff --name-only` 零越界，先 `git fetch origin && git merge --no-edit origin/main` 合并最新主干并跑本地 `bash scripts/ci.sh`，随后通过 PR 实测远端三平台 CI 矩阵；若远端某平台因十万行测试耗时触发超时或警告，在保持 `100,000` 行核心上界断言不缩水的前提下优化测试数据构造开销并重跑全绿 | `M-03` | 开放 |

注：本任务无须在立项期写产品代码的立项期未退休义务——所有依赖的上游 `@delta`/`@layout`/`@locus` 能力与 `scripts/ci.sh` 自动包发现机制已在立项期通过源码阅读与基线实跑核实完毕（证据：`docs/split-and-virtual-table/evidence/d0/`）。

---

## 5. 验收契约

### 契约 `C-1`（核心目标 1：十万行级窗口化数据投影与实例生命周期不变量，A 类）
- **适用条件与结束依据**：作用于 `src/virtual/` 全部公开类型与方法（`FenwickHeights`、`VirtualList`、`VirtualTable`、`VirtualTree`）。在 `native`、`js`、`wasm-gc` 三后端 100% 全量通过全部确定性测试、全挂载对照集逐框比对误差为 `0`、`1,000` vs `100,000` 行存活计数满足常数上界、所有重复 key 与 `DISPOSING` 负向场景被拒绝且卸载后全诊断严格归零，且无未决阻塞项时结束。
- **人口的权威来源**：`src/virtual/` 内全部公开 API 及 `Q-04` 编号要求 1、2、3 列出的全部场景与边界集合（5 种 `ListPatch`、重复 key 4 类入口、`DISPOSING` 作用域拒绝、头插、首行变高锚点保持、跨窗口 `Reorder`、快速反向滚动、Pinned 行离屏再回屏、`1,000` vs `100,000` 行规模对比、全挂载逐框坐标与总尺寸对照、`VirtualTable` 列宽联动与多缩放零裂缝、`VirtualTree` 展开/折叠与十万级节点上界）。
- **信任基**：MoonBit 1.0 编译器与三后端测试运行器（`native`/`js`/`wasm-gc`）、只读上游 `@delta`/`@layout`/`@locus` 及其 `RetainedDiagnostics` 诊断接口、仓库既有门禁 `scripts/ci.sh`。
- **未知即失败**：任何测试跳过、未断言清零、未比对全挂载对照集、或用全量挂载后 `visible=false` 伪装虚拟化一律判失败。
- **残余容忍**：`0`（抄录自 Task「价值判断」）。
- **资格化方式**：`bash scripts/update-mbti.sh` 零漂移 + `moon check --deny-warn --target {native,js,wasm-gc} ./src/virtual` + `moon test --target {native,js,wasm-gc} ./src/virtual` + 独立验收者在干净克隆复跑并构造对抗性负向变异用例（如破坏 Pinned 保留或注入重复 key/二次减 scroll）验证判定器必红。
- **立项期真实切片运行**（证据：`docs/split-and-virtual-table/evidence/d0/baseline_env.log`、`baseline_ci.log`）：
  - 成员数：`src/virtual/` 当前为 `0` 个文件，编号要求 1–3 共 `3/3` 未达成（基线通过 `0`，失败/未实现 `3`，未知 `0`）；既有同构包 `33` 项测试在三后端全通过。
  - 测得单位成本：单次全量 `bash scripts/ci.sh` 热跑 `3s` / 冷跑 `12s`；引用本项目 `Q-01`/`Q-02` 历史终止总结实测值：纯本机单步工作者中位墙钟 `12–13m`，单圈独立验收中位墙钟 `4–5m`。

### 契约 `C-2`（核心目标 2：高密度交互容器与桌面浮动层控件，A 类）
- **适用条件与结束依据**：作用于 `src/widgets/` 全部公开类型与方法（`SplitPane`、`ScrollView`、`OverlayLayer`、`compute_overlay_rect`、`ContextMenu`、`Popover`、`Tooltip`）。在 `native`、`js`、`wasm-gc` 三后端 100% 全量通过全部确定性交互与几何测试、无像素裂缝、无悬垂捕获或泄漏且卸载后全诊断严格归零，且无未决阻塞项时结束。
- **人口的权威来源**：`src/widgets/` 内全部公开 API 及 `Q-04` 编号要求 4、5、6 列出的全部场景与边界集合（水平/垂直嵌套 `SplitPane`、跨界与负坐标拖拽、拖拽中途卸载与 `Cancel` 释放捕获、最小/最大钳制、折叠吸附、双击复位、`ResizeEW`/`ResizeNS` 光标、`1.0x`/`1.5x`/`2.0x` 像素网格零裂缝、`ScrollView` 单次 `W_children` 偏移/平滑滚轮/滑块拖拽/滚轮后静止指针 `sync_hover` 旧行 `Leave` 新行 `Enter` 与光标更新、四边贴边含右下角右键点击翻转钳制、`ContextMenu`/`Popover` `DismissScrim` 与 `PassThroughBoxNone` 遮罩关闭及内部点击透传、`Tooltip` 确定性时钟延迟启停与移出/按下/销毁取消）。
- **信任基**：MoonBit 1.0 三后端运行器、只读上游 `@delta`/`@layout`/`@locus`、`src/wire`（`@wire.CursorKind`）、仓库既有门禁 `scripts/ci.sh`。
- **未知即失败**：任何未验证的缩放档位、未验证的翻转边、未断言 `active_captures == 0` 或 `is_strictly_clean()` 的场景一律判失败。
- **残余容忍**：`0`（抄录自 Task「价值判断」）。
- **资格化方式**：`bash scripts/update-mbti.sh` 零漂移 + `moon check --deny-warn --target {native,js,wasm-gc} ./src/widgets` + `moon test --target {native,js,wasm-gc} ./src/widgets` + 独立验收者在干净克隆复跑并构造对抗性场景（嵌套分栏中途卸载、奇数分数尺寸 `1.5x` 缝隙、四角落翻转、快速进出 Tooltip 取消）。
- **立项期真实切片运行**（证据：`docs/split-and-virtual-table/evidence/d0/baseline_env.log`、`baseline_ci.log`）：
  - 成员数：`src/widgets/` 当前为 `0` 个文件，编号要求 4–6 共 `3/3` 未达成（基线通过 `0`，失败/未实现 `3`，未知 `0`）。
  - 测得单位成本：同 `C-1`（`bash scripts/ci.sh` 热跑 `3s` / 冷跑 `12s`；历史单步工作者 `12–13m`，单圈验收 `4–5m`）。

### 契约 `C-3`（核心目标 3：并行工作树强隔离、三后端零警告全绿与主分支合入，A 类）
- **适用条件与结束依据**：作用于本分支相对 `origin/main`（及合并后）的全部改动文件集合、包依赖图、`bash scripts/ci.sh` 全 7 步门禁及 GitHub Actions 三平台 CI 运行记录。仅当改动面零越界、依赖无环、本地与远端三平台 CI 全绿、PR 已合入 `main` 且独立验收者在 `origin/main` 干净克隆上复验全绿时结束。
- **人口的权威来源**：`git diff --name-only <merge-base>..HEAD` 全部改动文件清单、所有 `src/**/moon.pkg` 文件、`scripts/ci.sh` 全 7 步、GitHub Actions `ci.yml` 三平台矩阵（`ubuntu-latest`、`macos-latest`、`windows-latest`）。
- **信任基**：Git 历史、`scripts/ci.sh`（含 `test-native-host-gate.sh` 与 `check-native-hosts.sh`）、GitHub Actions 远端三平台运行器。
- **未知即失败**：改动面出现 `src/virtual/`、`src/widgets/`、`docs/split-and-virtual-table/` 以外的任何路径（不含合并 `origin/main` 引入的上游提交）、`moon.pkg` 反向导入 `app`/`*_native`、任何 `.mbti` 漂移、`.deps/*` 污染、编译警告或任一平台 CI 未绿均判失败。
- **残余容忍**：`0`（抄录自 Task「价值判断」）。
- **资格化方式**：
  1. 边界命令：`git diff --name-only "$(git merge-base origin/main HEAD)"..HEAD` 校验非允许路径计数 `== 0`；检查 `src/virtual/moon.pkg` 与 `src/widgets/moon.pkg` 不含 `fluxionlab/prism/app` 或 `_native`；
  2. 本地门禁：`bash scripts/ci.sh` 退出码 `0`；
  3. 远端三平台 CI：PR 合并前及 `origin/main` 合并后确认 `ubuntu-latest`、`macos-latest`、`windows-latest` 全部 `success`；
  4. 独立验收者在 `_build/verify-cycle-<c>` 干净克隆 `origin/main` 并重跑 `bash scripts/ci.sh` 退出码 `0`。
- **立项期真实切片运行**（证据：`docs/split-and-virtual-table/evidence/d0/baseline_ci.log`）：
  - 基线全量门禁 `bash scripts/ci.sh` 通过（退出码 `0`，`3s` 热跑 / `12s` 冷跑，既有 36 native / 33 js / 33 wasm-gc / 15 C11 / 16 macOS 全部绿）；编号要求 7–8 共 `2/2` 未达成（尚未完成全部交付与 PR+CI 合入）。

---

## 6. 圈计划

| 里程碑 | 状态 | 覆盖要求 | 前置 | 退休风险 | 进度量 | 估算圈数 |
|---|---|---|---|---|---|---|
| `M-01`：`src/virtual/` 十万行窗口化列表、可变行高锚点与表格/树投影（竖切） | 已完成 | 1, 2, 3（+7 持续校验） | 无 | `R-01` | `未达成的编号要求项(down)`（8 → 5） | 2 圈 |
| `M-02`：`src/widgets/` 分栏、滚动条/静止悬停与桌面浮层状态机 | 已完成 | 4, 5, 6, 7 | `M-01` | `R-02` | `未达成的编号要求项(down)`（5 → 1） | 2 圈 |
| `M-03`：合并 `origin/main`、PR 三平台 CI 全绿合入 `main` 与干净克隆终验 | 开放 | 8（+全任务终验） | `M-02` | `R-03` | `未达成的编号要求项(down)`（1 → 0） | 1 圈 |

### 各里程碑详情与初始步划分

#### `M-01`：`src/virtual/` 十万行窗口化列表、可变行高锚点与表格/树投影（竖切）
- **可观察结果**：`src/virtual/` 在 `native`/`js`/`wasm-gc` 三后端零警告通过，完成 `FenwickHeights`、`VirtualList`、`VirtualTable`、`VirtualTree` 全套增量窗口化投影；固定视口下 `1,000` 行与 `100,000` 行的存活 `OwnerScope`/`@layout`/`@locus`/塑形段落数严格受 `window + overscan + pinned` 常数上界约束；小规模全挂载对照集逐框坐标与总尺寸 100% 一致；全部 5 种 `ListPatch`、重复 key 拒绝、头插与首行变高锚点保持、跨窗口 `Reorder`、快速反向滚动、Pinned 行离屏恢复零重建、`VirtualTable` 列宽联动无裂缝与 `VirtualTree` 展开折叠全部通过且卸载严零清理。
- **验收命令**：
  - `bash scripts/update-mbti.sh && git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti'`
  - `bash scripts/ci.sh`
  - 边界检查：`git diff --name-only "$(git merge-base origin/main HEAD)"..HEAD` 仅含 `src/virtual/` 与 `docs/split-and-virtual-table/`，且 `src/virtual/moon.pkg` 不含 `prism/app` 或 `_native`
- **量反映不了的完成条件**：
  1. `100,000` 行测试真实创建 `100,000` 条源数据记录，逐帧核验 `rt.diagnostics().active_scopes`、`layout.diagnostics().active_nodes`、`scene.diagnostics().active_nodes` 与活跃塑形段落数均严格 `<= 上界`（绝非只测小数目或全量挂载后设 `visible=false`）；
  2. 全挂载对照测试使用独立非虚拟化 `flex_column` 布局求解全部行，与 `VirtualList` 每个可见行的未滚动布局框、滚动后 `local_to_world_rect` 及容器 `content_size` 逐项精确相等；
  3. Pinned 行在滚出视口再滚回及跨窗口 `Reorder` 全程保留完全相同的 `OwnerScope::id()`、`LayoutNodeId` 与 `SceneNodeId`（重建计数 `== 0`）；
  4. `VirtualTable` 多列相邻单元格在 `1.0x`/`1.5x`/`2.0x` 下物理右边界与下一列物理左边界严格相等（`0px` 裂缝）；
  5. 所有测试末尾显式断言 `@delta`、`@layout` `is_clean()` 与 `@locus` 场景图及指针路由 `is_strictly_clean()`。
- **初始步划分**：
  - **`M-01.1`**：建立 `src/virtual/moon.pkg`、`FenwickHeights` 与 `VirtualList[T, K]` 核心（5 种 `ListPatch`、重复 key 拒绝、`try_create_child_scope` + `DISPOSING` 守卫、视口+Overscan+Pinned 物化、动态行高回写与视觉滚动锚点保持、双矩阵 `W_children` 零二次扣除），覆盖全挂载逐框比对与 `1,000` vs `100,000` 行上界/头插/变高/跨窗口 `Reorder`/反向滚动/Pinned 离屏恢复与清零测试（保持 `M-01` `开放`，进度 8 → 6）。
  - **`M-01.2`**：实现 `VirtualTable[T, K]`（列宽联动、表头水平同步、多缩放零裂缝）与 `VirtualTree[T, K]`（展开/折叠增量扁平投影、保留存续与 Pinned 行实例、十万级节点窗口化上界与重复 key 拒绝），补齐边界与严零测试，同步 `.mbti` 并通过 `bash scripts/ci.sh` 后将 `M-01` 标为 `待审`（进度 6 → 5，退休 `R-01`）。

#### `M-02`：`src/widgets/` 分栏、滚动条/静止悬停与桌面浮层状态机
- **可观察结果**：`src/widgets/` 在 `native`/`js`/`wasm-gc` 三后端零警告通过，完整交付 `SplitPane`、`ScrollView`、`OverlayLayer`/`compute_overlay_rect`/`ContextMenu`/`Popover`/`Tooltip`，全部满足指针捕获跨界/负坐标与卸载自清零、`1.0x`/`1.5x`/`2.0x` 零裂缝、滚轮静止鼠标 `sync_hover`、贴边自动翻转钳制、`BoxNone` 遮罩双模式关闭与确定性时钟 `Tooltip` 状态机，且全部卸载路径严格清零、并行隔离边界零越界。
- **验收命令**：
  - `bash scripts/update-mbti.sh && git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti'`
  - `bash scripts/ci.sh`
  - 边界检查：`git diff --name-only "$(git merge-base origin/main HEAD)"..HEAD` 仅含 `src/virtual/`、`src/widgets/` 与 `docs/split-and-virtual-table/`，且 `src/virtual/moon.pkg` 与 `src/widgets/moon.pkg` 均不含 `prism/app` 或 `_native`
- **量反映不了的完成条件**：
  1. `SplitPane` 在水平、垂直及嵌套组合下验证负坐标拖拽（如 `(-250.0, -100.0)`）、最小/最大钳制、折叠吸附、双击复位、`ResizeEW`/`ResizeNS` 光标、拖拽中途销毁节点后 `router.diagnostics().active_captures == 0`，以及在 `1.0x`/`1.5x`/`2.0x` 下相邻分栏与分隔条 `0px` 物理裂缝；
  2. `ScrollView` 验证滚轮滚动与滚动条滑块捕获拖拽均仅经 `set_scroll_offset`（`W_children`）平移子节点，并在静止鼠标悬停于行列表（含 `ScrollView` + `VirtualList` 集成测试）时滚轮后精确触发旧行 `Leave`、新行 `Enter` 与光标更新；
  3. 浮层定位器覆盖窗口四角（尤其右下角右键 `ContextMenu` 向左上翻转）及滚动画布内锚点 `local_to_world_rect` 对齐，严格满足浮层矩形完全落于视口裁剪区内；`DismissScrim` 零绘制指令零全屏脏区且外部点击关闭/内部点击透传，`PassThroughBoxNone` 透传同时关闭；`Tooltip` 覆盖到期打开、移出/按下/销毁取消且零残留。
- **初始步划分**：
  - **`M-02.1`**：建立 `src/widgets/moon.pkg`、`SplitPane` 与 `ScrollView`（含与 `VirtualList` 联动的静止指针滚轮 `sync_hover` 测试），验证全部几何、指针捕获、卸载清零与多缩放零裂缝断言（保持 `M-02` `开放`，进度 5 → 3）。
  - **`M-02.2`**：实现 `OverlayLayer`、`compute_overlay_rect`、`ContextMenu`、`Popover`（含 `DismissScrim` 与 `PassThroughBoxNone` 遮罩模式）与 `Tooltip` 确定性时钟状态机，补齐全部对抗测试与并行边界自检，同步 `.mbti` 并通过 `bash scripts/ci.sh` 后将 `M-02` 标为 `待审`（进度 3 → 1，退休 `R-02`）。

#### `M-03`：合并 `origin/main`、PR 三平台 CI 全绿合入 `main` 与干净克隆终验
- **可观察结果**：分支合并最新 `origin/main`（保留并行隔离零越界），本地 `bash scripts/ci.sh` 全绿，经 PR 实测 GitHub Actions `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台矩阵全绿并通过 `gh pr merge split-and-virtual-table --merge` 合入 `main`，最终由独立验收者在 `origin/main` 干净克隆上复验全量门禁与三平台 CI 日志通过。
- **验收命令**：
  - 边界与依赖核验：`git diff --name-only <pre-merge-base>..HEAD` 零越界、`src/{virtual,widgets}/moon.pkg` 零违规导入
  - `bash scripts/ci.sh`（在 `origin/main` 干净克隆 `_build/verify-cycle-<c>` 中独立复跑）
  - 远端 CI 核验：`gh pr view`（确认 `MERGED`）与 `gh run view <run_id>`（确认 `ubuntu-latest`、`macos-latest`、`windows-latest` 全部 `success` 且含 `src/virtual` 与 `src/widgets` 三后端通过日志）
- **量反映不了的完成条件**：
  1. 合并 `origin/main` 不使用 rebase，无越界改动，未误改 `Q-03` 或其他包/脚本；
  2. PR 合并命令不传 `--delete-branch`，worktree 内分支状态健康；
  3. 独立验收者通过 `gh run view` 亲自核验三平台实测日志而非仅信任工作者摘录。
- **初始步划分**：
  - **`M-03.1`**：边界与依赖自检 → `git fetch origin && git merge --no-edit origin/main` → `bash scripts/ci.sh` 全绿 → `git push -u origin split-and-virtual-table` → 创建 PR → 使用非阻塞 SHA/length 轮询 + `gh run watch --exit-status` / `gh pr checks --watch` 确认三平台全绿 → `gh pr merge split-and-virtual-table --merge` → 留存三平台 CI 证据并将 `M-03` 标为 `待审`（进度 1 → 0，退休 `R-03`）。

---

## 7. 估算与硬预算

- **预计总圈数 `C = 6`**（依据：计划 5 个执行步 `M-01.1`、`M-01.2`、`M-02.1`、`M-02.2`、`M-03.1` 对应 5 圈，预留 1 圈应对验收对抗审查可能检出的局部缺陷修复；参考本项目实测历史：`Q-01` `5/6` 圈、`Q-02` `4/6` 圈）。
- **单位成本基线**（取自本项目 `docs/desktop-window-spine/retro.md` 与 `docs/window-dpi-and-recovery/retro.md` 实测值）：
  - 纯本机单步工作者中位活动墙钟：`12–13 分钟`；
  - 含远端三平台 PR+CI 合入步活动墙钟：`18–30 分钟`（含远端 CI 排队与运行）；
  - 每圈独立验收中位活动墙钟：`4–5 分钟`；
  - 全任务预计总活动墙钟：`约 95–125 分钟`。
- **下一次估算核对点**：`M-01` 完成时（预计 `cycle 2`），核对 `M-01` 实际耗时、十万行测试在三后端的执行时间与缺陷退回率，决定是否需调整 `M-02`/`M-03` 估算或提请复评。
- **硬预算**（来自 Task「价值判断」，与估算严格分离，绝不随估算上调）：
  - 外部付费验证硬预算上限：**`0 美元`**（当前已用量：`0 美元`）。
  - 残余容忍上限：**`0`**。
