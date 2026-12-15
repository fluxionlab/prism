# 验收记录：十万行窗口化列表表格树与高密度分栏滚动浮层控件（`split-and-virtual-table`）

> 当前轮次：`cycle 5` 独立验收完成，结论：**`不接受`**（在干净克隆 `_build/verify-cycle-5` @ `f1d9855` / 代码 `ebf1d95` 上，`bash scripts/ci.sh` 全 7 步与既有 `12/12` `src/widgets` 测试及对抗探针 `ADV-2`、`ADV-3`、`ADV-4` 全部通过，但独立对抗审查在真实实现上复现两项阻塞性实现缺陷 **`DEF-04`** 与 **`DEF-05`**；`M-02` 保持 **`开放`**，`R-02` 保持 **`开放`**，`milestones: 1/3`，`risks: 1/3`，`cycle: 5/6`，`progress: 未达成的编号要求项(down): 8, 7, 6, 6, 5, 5`，`next-step` 仍指向 `M-02.1` 以结构性闭合 `DEF-04` 与 `DEF-05`）。

## 未闭合缺陷

### 缺陷卡片 `DEF-04`（阻塞 · `多副本漂移` · `src/widgets`）
- **现象**：`SplitPane`（`src/widgets/split_pane.mbt`）与 `ScrollView`（`src/widgets/scroll_view.mbt`）各自在本地缓存 `active_drag_pointer`（及 `active_drag_axis`）副本，未以 `PointerRouter::captured_node(pid)` 为指针捕获归属的单一权威源，导致三类交互与生命周期故障：
  1. **外部释放捕获后的幽灵拖拽/幽灵滚动**：捕获被外部调用 `router.release_pointer_capture(pid)` 释放后，用户未按键仅将指针悬停移动至 `SplitPane::divider_scene` 或 `ScrollView::{v,h}_thumb_scene`，控件仍按残留 `active_drag_pointer` 触发分栏改尺寸与滚动，且 `is_dragging()` / `is_dragging_thumb()` 滞留 `true`；
  2. **跨控件误释放他人捕获**：当控件 A 捕获 `pid` 后被控件 B 经 `router.set_pointer_capture(pid, other)` 接管，随后销毁控件 A（或触发控件 A 的释放路径）时，控件 A 未校验 `router.captured_node(pid) == Some(own_target)` 即无条件调用 `router.release_pointer_capture(pid)`，直接破坏控件 B 的活跃捕获；
  3. **滚动条隐藏后残留不可见滑块捕获**：`ScrollView` 拖拽滑块中途若 `set_content_size` / `set_viewport_size` 使对应轴滚动条 `visible` 变为 `false`，`update_scrollbars` 仅设置 `scene.set_visible(..., false)` 而未释放该滑块持有的捕获，导致不可见节点继续占据 `router.captured_node(pid)` 并劫持后续指针输入。
- **当前失败证据**（干净克隆 `_build/verify-cycle-5` @ `f1d9855`，完整日志见 `docs/split-and-virtual-table/evidence/cycle-5/verifier_adversarial.log`）：
  - `ADV-1A`（`SplitPane` 外部释放捕获后悬停 `Move`）：`FAILED: 202 != 200`（未按下鼠标仅悬停移动即改写 `first_size`）；
  - `ADV-1B`（`split1` 捕获被 `split2` 接管后 `split1.dispose()`）：`FAILED: None != Some({ index: 3, gen: 1 })`（`split2` 的合法捕获被 `split1` 销毁路径误释放）；
  - `ADV-1C`（`ScrollView` 外部释放捕获后悬停 `Move`）：`FAILED: 60 != 0`（无捕获悬停滑块触发幽灵滚动；且同等 `on_cleanup` 误释放他人捕获）；
  - `ADV-1D`（`ScrollView` 拖拽垂直滑块中途 `set_content_size(200.0, 100.0)` 隐藏滚动条）：`FAILED: true is not false`（`sv.is_dragging_thumb()` 仍为 `true`，`active_captures == 1`）。
- **根因机制与模块**：`多副本漂移` · `src/widgets`（涉及 `src/widgets/split_pane.mbt` L525-639、L934-941 与 `src/widgets/scroll_view.mbt` L388-434、L805-1101、L1570-1577）。
- **能否在任务基线上复现**：否（基线 `a70dbb5` 不存在 `src/widgets/`，缺陷由本步 `ebf1d95` 新建引入）。
- **阻塞判断与依据**：**阻塞（范围内）**——按概念 8，缺陷位于本步新建的产品代码 `src/widgets/` 中，直接违反编号要求 4、5、`D-05` 与 `C-2` 的指针捕获安全与状态一致性要求（残余容忍 `0`），且将直接影响 `M-02.2` 多控件/浮层共存场景。

### 缺陷卡片 `DEF-05`（阻塞 · `状态模型缺维度` · `src/widgets`）
- **现象**：`ScrollView` 仅在 `root_scene` 的 `Move` 监听器（`src/widgets/scroll_view.mbt` L728-735）与 `commit_scroll` 末尾调用 `refresh_cursor()`，未覆盖指针离开 `ScrollView`（`root_scene` 收到 `Leave`）及滑块拖拽 `Up`/`Cancel`/隐藏释放捕获时的光标刷新，导致指针从带自定义光标的行直接移出 `ScrollView` 至外部空白处时，`sv.current_cursor()` 永久滞留为旧行光标且 `on_cursor_change` 不触发复位。
- **当前失败证据**（干净克隆 `_build/verify-cycle-5` @ `f1d9855`，日志见 `docs/split-and-virtual-table/evidence/cycle-5/verifier_adversarial.log`）：
  - `ADV-5`（悬停于 `IBeam` 行后将指针移至 `ScrollView` 外部 `(300.0, 20.0)`）：`FAILED: IBeam != Arrow`（`sv.current_cursor()` 滞留 `IBeam`）。
- **根因机制与模块**：`状态模型缺维度` · `src/widgets`（`src/widgets/scroll_view.mbt` L728-735、L868-905、L984-1021、L388-434）。
- **能否在任务基线上复现**：否（基线 `a70dbb5` 不存在 `src/widgets/`，缺陷由本步 `ebf1d95` 新建引入）。
- **阻塞判断与依据**：**阻塞（范围内）**——按概念 8，缺陷位于本步新建的 `ScrollView` 光标同步公开能力中，违反编号要求 5、`D-05` 与 `C-2` 悬停光标精确同步要求（残余容忍 `0`）。

## 根因与范围

### 逃逸证明、逃逸类别、同类普查与补救

1. **`DEF-04`（`多副本漂移` · `src/widgets`）**：
   - **逃逸证明**：在修复前提交 `f1d9855`（代码 `ebf1d95`）上运行工作者声称通过的全量命令 `bash scripts/ci.sh` 与 `moon test ./src/widgets`，既有 12 项测试全部绿灯（`native 74/74`、`js 71/71`、`wasm-gc 71/71`），因为既有测试仅覆盖单控件正常 `Down -> Move -> Up/Cancel/dispose` 闭环，没有测试「外部释放捕获后悬停」「捕获被他方抢占后旧控件卸载」「滚动条中途隐藏时释放滑块捕获」三类场景，属于**没有相关测试**导致逃逸。
   - **逃逸类别**：**B（用例不足）**，且根因具**结构性**（`SplitPane` 与 `ScrollView` 两处独立维护捕获状态副本且逾 10 处裸调 `release_pointer_capture(pid)`）。
   - **同类普查**：
     - 全量核查 `src/widgets/` 中所有 `set_pointer_capture` / `release_pointer_capture` / `active_drag_pointer` 读写点：
       - `split_pane.mbt`：`Down` 双击复位释放旧捕获（L526-532）、`Down` 异指针接管释放旧捕获（L537-541）、`Move` 拖拽判定（L565-585）、`Up` 释放（L597-604）、`Cancel` 释放（L616-622）、`on_cleanup` 卸载释放（L632-638）、`is_dragging()` / `active_drag_pointer()` 查询（L934-941）；
       - `scroll_view.mbt`：`update_scrollbars` 隐藏轨道/滑块（L401-434）、`v_thumb_scene` 与 `h_thumb_scene` 的 `Down` 异指针释放（L805-809、L922-926）、`Move` 拖拽判定（L837-861、L953-977）、`Up` 释放（L874-882、L990-998）、`Cancel` 释放（L894-901、L1010-1017）、`on_cleanup` 卸载释放（L1093-1100）、`is_dragging_thumb()` / `active_drag_axis()` 查询（L1570-1577）。
     - 核查 `CursorRegistry`（`common.mbt`）：`resolve_cursor` 直接读取 `router.captured_node(pointer_id)` 与 `scene.ancestors(cap_node)`（上游 `SceneGraph::ancestors` 为 `[parent, ..., root]`，与实现顺序一致），无副本漂移。
   - **复现判断**：首次在 `src/widgets` 发现，无复发。
   - **结构性补救**：以 `PointerRouter::captured_node(pid)` 作为唯一捕获归属权威，收口 `SplitPane` 与 `ScrollView` 全部捕获校验、拖拽状态查询与按所有权条件释放逻辑，并在 `ScrollView` 隐藏对应轴滚动条时立即释放己方滑块捕获；将 `ADV-1A..1D`（覆盖水平/垂直两轴及双控件抢占）纳入三后端永久回归测试。

2. **`DEF-05`（`状态模型缺维度` · `src/widgets`）**：
   - **逃逸证明**：既有 `scroll_view_test.mbt` 仅在指针停留于 `ScrollView` 内部时验证 `Move`、`Wheel` 与 `set_content_size` 后的光标更新，未测试指针移出 `ScrollView` 边界（触发 `root_scene` `Leave`）及滑块捕获释放后光标回落，属于**没有相关测试**导致逃逸。
   - **逃逸类别**：**B（用例不足）**。
   - **同类普查**：核查 `ScrollView` 所有可能改变悬停或捕获路径的入口：`Move`、`Leave`（`root_scene` 收到 `Leave` 时上游 `PointerRouter::reconcile_hover` 先派发 `Leave` 后 `pop` `root_scene`，需注意所有子节点已弹出，若调用方未给 `root_scene` 设光标则已归默认，若给 `root_scene` 或其自身设光标则需排除正在离开的 `root_scene`）、`commit_scroll`、滑块 `Down`/`Up`/`Cancel` 及滑块隐藏释放捕获。
   - **复现判断**：首次在 `src/widgets` 发现，无复发。
   - **补救**：补齐 `ScrollView` 全路径光标同步（含指针移出 `ScrollView` 与滑块拖拽结束/取消/隐藏释放），并将 `ADV-5` 及滑块释放光标回落纳入三后端永久回归测试。

### `cycle 5` 干净克隆独立复验与通过项摘要
- **干净克隆基线门禁**（`_build/verify-cycle-5` @ `f1d9855`，证据：`docs/split-and-virtual-table/evidence/cycle-5/verifier_ci.log`）：
  - `bash scripts/update-mbti.sh` 零漂移；
  - `git diff --name-only a70dbb5..f1d9855` 仅含 `src/virtual/`、`src/widgets/` 与 `docs/split-and-virtual-table/`（`OUT_OF_BOUNDS=[]`）；`src/virtual/moon.pkg` 与 `src/widgets/moon.pkg` 零违规依赖（`FORBIDDEN_DEPS=[]`）；`.deps/{delta,layout,locus}` 均 `dirty=0`；
  - `bash scripts/ci.sh` 全 7 步 `13s` 退出码 `0` 零警告（`native 74/74`、`js 71/71`、`wasm-gc 71/71`、`C11_ROUNDTRIP_PASS tests=15`、`MACOS_HOST_PASS tests=16`、`WINDOWS_STATIC_OK`）；`M-01` 全部 26 项 `src/virtual` 测试零退化。
- **已验证通过的独立对抗探针**（证据：`docs/split-and-virtual-table/evidence/cycle-5/verifier_adversarial.log`）：
  - `ADV-2`：`ScrollView` 自动测量水平溢出宽度（600px）并经横向滚轮精确触发静止悬停 `Leave`/`Enter`——**通过**；
  - `ADV-3`：`SplitPane` 置于非零分数父偏移 `(40/3, 7/3)` 下，以 `1.0x`/`1.5x`/`2.0x` 对 60 组任意浮点尺寸（含折叠态 `0.0`）扫频，相邻物理边缘严格 `0px` 裂缝——**通过**；
  - `ADV-4`：`SplitPane` 拖拽折叠并松手后，再次抓取分隔条反向拖出恢复至 `min_first`——**通过**。

## 下一步要达成的结果

- **所属里程碑与步**：`M-02`（当前状态 `开放`） / **`M-02.1`**（续用同一步，结构性闭合 `DEF-04` 与 `DEF-05`，保持 `M-02` `开放`）。
- **需成立的不变量、输入范围与判定标准**：
  1. **单一权威指针捕获所有权不变量（闭合 `DEF-04`，覆盖 `SplitPane` 与 `ScrollView` 全路径）**：
     - 指针捕获是否仍归当前控件的特定节点（`SplitPane::divider_scene` 或 `ScrollView::{v,h}_thumb_scene`）持有，必须唯一以 `PointerRouter::captured_node(pid) == Some(own_target)`（及事件 `is_captured()` 状态）为权威依据；
     - **失捕无幽灵拖拽**：当指针捕获被外部 `router.release_pointer_capture(pid)` 释放或被其他节点接管后，控件的 `is_dragging()` / `active_drag_pointer()` / `is_dragging_thumb()` / `active_drag_axis()` 不得继续报告活跃拖拽，后续未持有捕获的 `Move` 经过分隔条或滑块时绝不修改分栏尺寸或滚动偏移，并同步清理过期本地拖拽字段；
     - **所有权守卫释放**：`SplitPane` 与 `ScrollView` 在任何释放捕获路径（`Down` 双击复位、`Down` 异指针接管、`Up`、`Cancel`、`on_cleanup` 中途卸载、滚动条隐藏）中，仅当 `router.captured_node(pid) == Some(own_target)` 时才调用 `router.release_pointer_capture(pid)`；当 `pid` 已被其他控件接管时，旧控件的释放或 `dispose()` 绝不得影响新持有者的活跃捕获；
     - **滚动条隐藏即时解捕**：在拖拽垂直或水平滚动条滑块中途，若 `set_content_size`、`set_viewport_size`、`sync_content_size_from_layout` 或 `update_scrollbars` 导致该轴滚动条 `visible` 变为 `false`，必须立即释放该滑块持有的指针捕获并清除拖拽状态，使 `router.captured_node(pid)` 与 `active_captures` 同步归零（且同样遵守所有权守卫，不误释放他方捕获）。
  2. **`ScrollView` 全路径悬停光标同步不变量（闭合 `DEF-05`）**：
     - 当指针进入/移动于 `ScrollView` 内、通过滚轮/平滑步进/轨道翻页/滑块拖拽或编程接口改变滚动偏移、结束/取消/隐藏滑块拖拽捕获、以及指针移出 `ScrollView` 边界（`root_scene` 触发 `Leave`）或离开视口时，`sv.current_cursor()` 与 `on_cursor_change` 必须及时同步更新，移出后可靠回落至外部/祖先或默认光标（`@wire.CursorKind::Arrow`），且在 `root_scene` 自身也注册了自定义光标时移出 `root_scene` 同样回落正确；
     - 仍严格保持不私自调用 `scene.flush_frame()`，保留挂起脏区供宿主单次渲染。
  3. **既有不变量与并行隔离零退化**：
     - `SplitPane` 与 `ScrollView` 既有 12 项测试及 `M-01` 全部 26 项 `src/virtual` 测试在 `native`/`js`/`wasm-gc` 三后端 100% 通过，全诊断严格归零；
     - 改动面严格限定在 `src/widgets/` 与 `docs/split-and-virtual-table/`，严禁修改 `src/virtual/`、`src/focus/`、`src/editor/`、`src/app/`、`src/wire/`、`src/spine_native/`、`src/moon.pkg`、`platforms/`、`scripts/` 或 `.deps/*`。
- **完成条件**：
  1. 结构性闭合 `DEF-04` 与 `DEF-05`；
  2. 补齐覆盖 `DEF-04`（`SplitPane` 失捕防幽灵拖拽 + 捕获被抢占后 `dispose` 不误释放他人捕获；`ScrollView` 垂直与水平滑块失捕防幽灵滚动 + 抢占后 `dispose` 不误释放 + 中途隐藏滚动条即时解捕）与 `DEF-05`（指针移出 `ScrollView` 光标回落 + 滑块捕获结束光标同步）的三后端永久回归测试，并证明修复前目标断言红灯、修复后全绿（留存先红后绿证据于 `docs/split-and-virtual-table/evidence/cycle-6/`）；
  3. 仅使用 `moon fmt ./src/widgets` 与 `bash scripts/update-mbti.sh` 同步 `.mbti`（如有接口变化），通过 `bash scripts/ci.sh` 全 7 步零警告门禁并核验边界零越界与 `.deps/*` 均 `dirty=0`；
  4. 提交检查点并推送至 `origin split-and-virtual-table`，保持 `M-02` 为 **`开放`**，更新文末「工作者提案」与 `retro.md`。
- **下一圈（`cycle 6`）可二元判定预期**：
  1. **【推进预期】** `DEF-04` 与 `DEF-05` 经先红后绿回归验证与结构性核验正式闭合，`src/widgets` 全部测试（含 `DEF-04`/`DEF-05` 回归及独立对抗抽检）在 `native`/`js`/`wasm-gc` 三后端 100% 通过且全诊断严零，`M-02.1` 验收通过，未达成编号要求项由 `5` 降至 `3`，推进至 `M-02.2`。
  2. **【门禁预期】** `bash scripts/update-mbti.sh` 零漂移、`bash scripts/ci.sh` 全 7 步退出码 `0` 零警告、改动面仅限 `src/virtual/`、`src/widgets/` 与 `docs/split-and-virtual-table/`、`src/widgets/moon.pkg` 无违规依赖、`.deps/{delta,layout,locus}` 均 `dirty=0`。
- **预计投入**：续用工作者活动墙钟约 `6–10 分钟`；独立验收活动墙钟约 `4–5 分钟`。

## 门禁

- **当前应红（待本步修复闭合）**：
  - `DEF-04` 回归用例（`SplitPane` 与 `ScrollView` 外部失捕后防幽灵拖拽、跨控件抢占后 `dispose` 不误释放他人捕获、`ScrollView` 隐藏滚动条即时释放滑块捕获）；
  - `DEF-05` 回归用例（指针移出 `ScrollView` 后 `current_cursor()` 复位与 `on_cursor_change` 通知）。
- **本步完成应绿（`M-02.1` 修复检查点，保持 `M-02` `开放`）**：
  - `bash scripts/update-mbti.sh && git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti'`
  - `moon check --deny-warn --target native ./src/widgets && moon check --deny-warn --target js ./src/widgets && moon check --deny-warn --target wasm-gc ./src/widgets`
  - `moon test --target native ./src/widgets && moon test --target js ./src/widgets && moon test --target wasm-gc ./src/widgets`
  - 边界与依赖检查：`git diff --name-only "$(git merge-base origin/main HEAD)"..HEAD` 仅含 `src/virtual/`、`src/widgets/` 与 `docs/split-and-virtual-table/`，`src/widgets/moon.pkg` 不含 `fluxionlab/prism/app` 或 `_native`
  - `bash scripts/ci.sh`（全 7 步零警告通过，含三后端测试、C11 `15/15`、macOS `16/16`、`WINDOWS_STATIC_OK` 与 `.deps/*` 零污染校验）
- **不得退化**：
  - `M-01` 全部 26 项 `src/virtual` 三后端测试、`M-02.1` 既有 12 项 `src/widgets` 三后端测试及全部仓库基线门禁。

## 工作者提案

- **步编号与里程碑状态**：`M-02.1`（第 1 次续用，结构性闭合 `DEF-04` 与 `DEF-05`；`M-02` 保持 **`开放`**）。
- **本步修复代码检查点提交**：`01d8d2d980d13bdf515688decbec74ed2aafbc49`（`fix(widgets): enforce single-authority capture ownership and full-path ScrollView cursor sync (DEF-04, DEF-05)`，已推送至 `origin split-and-virtual-table`）。
- **本步做了什么（含同类普查、排除依据与结构性收敛）**：
  1. **结构性闭合 `DEF-04`（单一权威指针捕获所有权，零裸释放）**：
     - 在 [`src/widgets/common.mbt`](../../src/widgets/common.mbt) 新增单一权威原语 `owns_pointer_capture(router, scene, pid, expected_node)` 与 `release_owned_pointer_capture(router, pid, expected_node)`（严格校验 `router.captured_node(pid) == Some(expected_node)` 才调用 `router.release_pointer_capture(pid)`，利用代际 `SceneNodeId` 唯一性保证即使在 `OwnerScope::dispose()` 中也只释放己方捕获、绝不误释放他方接管捕获）；静态核查确认全 `src/widgets/` 生产代码中仅 `src/widgets/common.mbt:125` 存在唯一一处 `router.release_pointer_capture(pid)` 调用。
     - 在 [`src/widgets/split_pane.mbt`](../../src/widgets/split_pane.mbt) 收口为 `verified_drag_pointer()` 与 `release_drag_capture()`：`is_dragging()`/`active_drag_pointer()` 与 `Move` 均以 `PointerRouter::captured_node` 与 `ev.is_captured()` 为权威（失捕后立即清理过期本地字段且不修改分栏尺寸）；`Down` 双击复位、`Down` 异指针接管、`Up`、`Cancel`、`on_cleanup` 全部改走 `release_drag_capture()`。
     - 在 [`src/widgets/scroll_view.mbt`](../../src/widgets/scroll_view.mbt) 收口为 `verified_drag()`、`release_drag_capture()` 与 `release_axis_capture_if_owned(axis)`：垂直与水平滑块的 `Down`/`Move`/`Up`/`Cancel`/`on_cleanup` 及 `is_dragging_thumb()`/`active_drag_axis()` 全部以 `PointerRouter::captured_node`、`ev.is_captured()` 及轴可见性为权威；`update_scrollbars()` 在垂直或水平滚动条 `visible` 变为 `false` 时立即按所有权守卫释放该轴滑块捕获并同步 `router.sync_hover(self.scene)` + `refresh_cursor()`（不调用 `scene.flush_frame()`）。
     - **同类普查与排除**：已全量核查 `src/widgets/` 内所有 `set_pointer_capture`/`release_pointer_capture`/`active_drag_pointer` 读写点（`split_pane.mbt` 7 处、`scroll_view.mbt` 13 处）全部收敛至单一原语；`CursorRegistry::resolve_cursor` 直接读 `router.captured_node` 与 `scene.ancestors`，无本地副本漂移。
  2. **结构性闭合 `DEF-05`（`ScrollView` 全路径悬停光标同步）**：
     - 在 [`src/widgets/common.mbt`](../../src/widgets/common.mbt) 抽提 `CursorRegistry::resolve_cursor_for_path(scene, path, default_cursor?)` 消除路径光标解析重复；
     - 在 [`src/widgets/scroll_view.mbt`](../../src/widgets/scroll_view.mbt) 统一单一写者 `set_resolved_cursor(next)`，补齐全状态迁移路径：`root_scene` `Enter`/`Move`/`Leave`（`refresh_cursor_on_leave_root` 正确处理移出至外部空白、外部兄弟/祖先、自定义 `root_scene` 光标以及 `pointer_leave_viewport`）、滑块 `Down`/`Up`（`refresh_cursor_at_world_pos`）/`Cancel`（复位 `Arrow`）以及滚动条隐藏释放捕获路径；全程保持不私自调用 `scene.flush_frame()`。
  3. **先红后绿永久回归验证（证据：`docs/split-and-virtual-table/evidence/cycle-6/`）**：
     - 先在 [`src/widgets/split_pane_test.mbt`](../../src/widgets/split_pane_test.mbt) 与 [`src/widgets/scroll_view_test.mbt`](../../src/widgets/scroll_view_test.mbt) 新增 3 项覆盖 `DEF-04`（`SplitPane` `ADV-1A`/`ADV-1B`、`ScrollView` 垂直/水平 `ADV-1C`/抢占 `dispose`/`ADV-1D` 隐藏解捕）与 `DEF-05`（`ADV-5`、自定义 `root_scene` 光标移出回落、外部兄弟、视口离开、滑块 `Down`/`Up`/`Cancel`/隐藏解捕光标同步与脏区保持）的回归测试；
     - 修复前运行精准确认 3 项新增回归在目标断言失败（`12 passed, 3 failed`，`RED_EXIT=2`，证据：`docs/split-and-virtual-table/evidence/cycle-6/def04_def05_red.log`）；
     - 修复后仅运行 `moon fmt ./src/widgets` 与 `bash scripts/update-mbti.sh`，`src/widgets` `15/15` 在 `native`/`js`/`wasm-gc` 三后端 `--deny-warn` 全绿（证据：`docs/split-and-virtual-table/evidence/cycle-6/widgets_checks.log`），完整 `bash scripts/ci.sh` 全 7 步零警告通过（`native 77/77`、`js 74/74`、`wasm-gc 74/74`、`C11_ROUNDTRIP_PASS tests=15`、`MACOS_HOST_PASS tests=16`、`WINDOWS_STATIC_OK`，证据：`docs/split-and-virtual-table/evidence/cycle-6/ci.log`），边界检查 `OUT_OF_BOUNDS_COUNT=0`、`FORBIDDEN_DEPS_COUNT=0`、`.deps/{delta,layout,locus}` 均 `dirty=0`（证据：`docs/split-and-virtual-table/evidence/cycle-6/boundary_check.log`）。
- **实际投入**：活动墙钟约 `5 分钟`（预计 `6–10 分钟`）。
- **对照预期的完成情况**：自查全部命中 `cycle 6` 推进与门禁预期（待独立验收者干净克隆复验与对抗抽检裁定）。
- **进度量的本步值及来源**：自测 `未达成的编号要求项 = 3`（较上圈 `5` 降至 `3`，编号要求 4、5 已闭合；最终数值由独立验收者复跑裁定）。
- **下一步提案及理由**：提案 `cycle 6` 独立验收确认 `DEF-04`/`DEF-05` 闭合且 `M-02.1` 通过后，推进至 **`M-02.2`**（在 `src/widgets/` 实现 `OverlayLayer`、`compute_overlay_rect`、`ContextMenu`、`Popover` 双遮罩模式与确定性时钟 `Tooltip`，完成后标 `M-02` `待审`）。
- **复评或换量提案**：无。
- **向主 agent 提过的问题及得到的回答**：无。
