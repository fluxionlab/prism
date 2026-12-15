# 验收记录：十万行窗口化列表表格树与高密度分栏滚动浮层控件（`split-and-virtual-table`）

> 当前轮次：`cycle 6` 独立验收完成，结论：**`不接受`**（在干净克隆 `_build/verify-cycle-6` @ `1e92ca1` / 代码 `01d8d2d` 上，`bash scripts/ci.sh` 全 7 步零警告通过，`DEF-04` 经独立负向资格化、静态单点收口核验及对抗探针 `C6-ADV-1`/`C6-ADV-2`/`C6-ADV-4` 正式**闭合**、编号要求 4 `SplitPane` 达成，但独立对抗审查在 `ScrollView` 光标同步路径上复现 **`DEF-05` 未闭合/复发**——`C6-ADV-3`/`C6-ADV-3B`/`C6-ADV-3C` 在 `native`/`js`/`wasm-gc` 三后端 100% 稳定失败；`M-02` 保持 **`开放`**，`R-02` 保持 **`开放`**，`milestones: 1/3`，`risks: 1/3`，`cycle: 6/6`，`progress: 未达成的编号要求项(down): 8, 7, 6, 6, 5, 5, 4`，`next-step` 仍指向 `M-02.1` 彻底闭合 `DEF-05`）。

## 未闭合缺陷

### 缺陷卡片 `DEF-04`（已闭合 · `多副本漂移` · `src/widgets`）
- **原现象**：`SplitPane` 与 `ScrollView` 本地缓存 `active_drag_pointer` / `active_drag_axis` 且多处裸调 `release_pointer_capture(pid)`，导致外部释放捕获后幽灵拖拽/滚动、抢占后 `dispose` 误释放他人捕获，以及滚动条隐藏后残留不可见滑块捕获。
- **闭合验证证据**（`01d8d2d` / `1e92ca1`，干净克隆 `_build/verify-cycle-6`，日志见 `docs/split-and-virtual-table/evidence/cycle-6/{verifier_ci.log,verifier_neg_qual.log,verifier_adversarial.log}`）：
  - 静态结构核验确认全 `src/widgets/` 生产代码仅剩 `src/widgets/common.mbt:125` 唯一一处 `router.release_pointer_capture(pid)`（严格按 `router.captured_node(pid) == Some(expected_node)` 守卫）；
  - 独立负向资格化（在干净克隆内将 `src/widgets/{common,split_pane,scroll_view}.mbt` 临时回退至 `f1d9855`）确认两项 `DEF-04` 回归测试精确在目标断言失败（`12 passed, 3 failed`, `NEG_EXIT=2`）；还原后三后端 `15/15` 全绿；
  - 独立对抗探针 `C6-ADV-1`（`SplitPane` 双击复位/异指针 `Down`/`dispose` 不扰动被抢占捕获）、`C6-ADV-2`（`ScrollView` 跨轴 `Down` 与自动测量 `sync_layout` 隐藏双滚动条按所有权精确释放己方捕获且保留他方捕获）、`C6-ADV-4`（`on_scroll` 重入隐藏滚动条即时解捕）在 `native`/`js`/`wasm-gc` 三后端全部通过。
- **状态**：**已闭合**（保留于当前里程碑 `M-02` 卡片记录中）。

### 缺陷卡片 `DEF-05`（阻塞 · 复发/未闭合 · `状态模型缺维度` · `src/widgets`）
- **现象**：`ScrollView` 在 `01d8d2d` 中新增的 `refresh_cursor_on_leave_root(world_pos)`（`src/widgets/scroll_view.mbt` L612-652）在 `root_scene` 收到 `Leave` 时无条件以 `world_pos` 调用 `@locus.hit_test(self.scene, world_pos)` 并只要命中点不在 `self.root_scene` 内即采纳外部节点光标，未区分上游 `@locus.PointerRouter` 的「悬停清空（`hit=None`：`Cancel`  teardown 与 `pointer_leave_viewport`）」与「指针移至外部控件（`hit=Some(external)`）」两类状态，导致两类失败：
  1. **垂直/水平滑块跨界拖拽至外部控件或父容器后触发 `Cancel` 光标被覆写**：用户抓住 `v_thumb_scene` 或 `h_thumb_scene` 拖至 `ScrollView` 外部的相邻控件（如带 `ResizeEW` 光标的 `SplitPane` 分隔条/外部兄弟）或带自定义光标（如 `PointingHand`）的父容器上方，随后触发 `PointerInput::cancel()`。此时 `v_thumb_scene`/`h_thumb_scene` 的 `Cancel` 回调先将 `sv.current_cursor()` 置为 `Arrow`，紧接着上游 `PointerRouter::dispatch(Cancel)` 调用 `reconcile_hover(..., hit=None)` 派发 `root_scene` `Leave`（携带 `cancel_pos` 位于外部节点上），`refresh_cursor_on_leave_root` 命中外部节点并将 `sv.current_cursor()` 覆写为 `ResizeEW` / `PointingHand`（同时对 `on_cursor_change` 误发 `[..., Arrow, ResizeEW]`），与此时 `router.hover_path(0) == []` 及 `cursors.resolve_cursor(router, scene) == Arrow` 直接矛盾；
  2. **`ScrollView` 隐藏或移离后调用 `pointer_leave_viewport` 误采纳背后节点光标**：指针悬停于 `ScrollView` 后，若 `scene.set_visible(sv.root_scene(), false)` 隐藏（或移动）`ScrollView` 并紧接着调用 `router.pointer_leave_viewport(scene, 0)`，上游 `PointerRouter` 已将 `state.has_position` 置为 `false`（`router.last_world_pos(0) == None`）并以 `hit=None` 触发 `root_scene` `Leave`，但 `refresh_cursor_on_leave_root` 未检查 `router.last_world_pos(pid)`，仍对 `world_pos` 做 `hit_test` 命中背后父容器并把 `sv.current_cursor()` 错置为 `PointingHand` 而非 `Arrow`。
- **当前失败证据**（干净克隆 `_build/verify-cycle-6` @ `1e92ca1` / 代码 `01d8d2d`，完整日志见 `docs/split-and-virtual-table/evidence/cycle-6/verifier_adversarial.log`）：
  - `C6-ADV-3`（垂直滑块拖至外部兄弟 `ResizeEW` 后 `Cancel`，`native`/`js`/`wasm-gc` 三后端全部复现）：`FAILED: ResizeEW != Arrow`（此时 `router.captured_node(0) == None`、`router.hover_path(0).length() == 0`、`cursors.resolve_cursor(router, scene) == Arrow`）；
  - `C6-ADV-3B`（水平滑块拖至父容器 `PointingHand` 后 `Cancel`，`native`/`js`/`wasm-gc` 三后端全部复现）：`FAILED: PointingHand != Arrow`；
  - `C6-ADV-3C`（隐藏 `sv.root_scene()` 后调用 `pointer_leave_viewport`）：`FAILED: PointingHand != Arrow`（此时 `router.last_world_pos(0) == None`、`router.hover_path(0).length() == 0`、`cursors.resolve_cursor(router, scene) == Arrow`）。
- **根因机制与模块**：`状态模型缺维度` · `src/widgets`（`src/widgets/scroll_view.mbt` L612-652、L941-952、L1117-1134、L1245-1262）。
- **能否在任务基线上复现**：否（基线 `a70dbb5` 不存在 `src/widgets/`，缺陷由 `M-02.1` 引入并在 `01d8d2d` 修复不完整导致复发）。
- **阻塞判断与依据**：**阻塞（范围内）**——按概念 8，缺陷位于本步修改的产品代码 `src/widgets/scroll_view.mbt` 中，直接违反编号要求 5、`D-05`、`C-2` 及 `cycle 5` 验收记录「下一步要达成的结果」第 2 条关于滑块捕获取消与离开视口光标同步一致性的明确要求（残余容忍 `0`）。

## 根因与范围

### 逃逸证明、逃逸类别、复发分析与同类普查

1. **`DEF-05`（复发/未完全闭合 · `状态模型缺维度` · `src/widgets`）**：
   - **逃逸证明**：在 `1e92ca1`（代码 `01d8d2d`）上运行工作者声称通过的 `bash scripts/ci.sh` 与 `moon test ./src/widgets`，15 项测试全绿（`native 77/74/74`）。既有回归测试 `scroll_view_test.mbt` L1380-1389 在验证滑块 `Cancel` 时紧接着 `Down(195, 10)` 立即调用 `Cancel()`，中间没有跨界 `Move` 至 `external_sibling` 或 `parent` 上方，导致 `cancel_pos` 停留在 `sv.root_scene()` 内部，`inside_root == true` 巧合掩盖了 `Leave` 覆写问题；测试 `pointer_leave_viewport`（L1337-1346）时也未覆盖 `sv.root_scene()` 隐藏/移离后 `last_world_pos == None` 路径，属于**用例未覆盖跨界状态组合**导致逃逸。
   - **逃逸类别**：**B（用例不足）**，且根因是 `refresh_cursor_on_leave_root` 的状态模型缺维度（将 `Leave` 简单二分为「命中 `root_scene` 内 / 外」，漏掉了「`Cancel` 悬停清空」与「视口离开 `last_world_pos == None`」这两个 `hit=None` 分支）。
   - **复发与上次普查漏检原因**：`cycle 5` 首次发现 `DEF-05` 时指出 `ScrollView` 缺 `Leave` 与滑块 `Up`/`Cancel`/隐藏路径，但上次普查仅分析了「从 `ScrollView` 移出至空白/外部与 `root_scene` 自带自定义光标」，未交叉核对上游 `PointerRouter::dispatch(Cancel)` 在触发 `v_thumb_scene`/`h_thumb_scene` `Cancel` 后紧接着用 `cancel_pos` 触发 `reconcile_hover(..., hit=None) -> root_scene Leave` 的事件序，也未核对 `pointer_leave_viewport` 先置 `has_position = false`（`last_world_pos == None`）的契约。本次已直接对照 `.deps/locus/src/input/router.mbt` L660-729、L793-836、L904-939、L1190-1248 完成全部 `Leave` 触发源穷举。
   - **同类普查（全部 `root_scene` `Leave` 触发源与状态矩阵）**：
     1. 正常 `Move`/`Down`/`Up`/`Wheel` 移至外部空白或外部控件/父节点：`router.last_world_pos(pid)` 为 `Some(pos)` 且非 `Cancel` teardown → 应解析外部命中路径光标（空白则 `Arrow`）；
     2. `pointer_leave_viewport(scene, pid)`：上游已清空 `has_position`（`router.last_world_pos(pid) == None`）并以 `hit=None` 离开全部节点 → 无论 `root_scene` 当前是否可见或是否移位，均必须回落 `Arrow`；
     3. 垂直或水平滑块捕获拖拽期间（无论当前位置在 `ScrollView` 内、外部空白、外部兄弟还是父容器上方）触发 `PointerInput::cancel(pointer_id=pid)`：上游先向滑块派发 `Cancel`，紧接着以 `hit=None` 派发 `root_scene` `Leave`，结束后 `router.hover_path(pid) == []` 且 `cursors.resolve_cursor(router, scene) == Arrow` → 滑块 `Cancel` 及其紧随的 `root_scene` `Leave` 最终都必须保持 `sv.current_cursor() == Arrow` 且不向 `on_cursor_change` 误发外部节点光标（同时注意：后续重新移入/移出 `ScrollView` 不能残留过期标记）；
     4. 未捕获状态下在 `ScrollView` 内触发 `PointerInput::cancel(pointer_id=pid)`：`cancel_pos` 位于 `root_scene` 内（若 `root_scene` 仍可见则 `inside_root == true` 回落 `Arrow`；若外部也给 `ScrollView` 提供了显式同步则与 `CursorRegistry::resolve_cursor` 一致）。
   - **补救**：在 `ScrollView` 中明确区分 `Leave` 的 `hit=None` 悬停清空（`router.last_world_pos(pid) is None` 与垂直/水平滑块 `Cancel` 紧随的 `root_scene` `Leave` teardown）与正常移至外部节点路径，保证上述全部场景下 `sv.current_cursor()` 与 `cursors.resolve_cursor(router, scene)` 严格一致且无多余 `on_cursor_change` 抖动，并将 `C6-ADV-3`、`C6-ADV-3B`、`C6-ADV-3C` 纳入三后端永久回归测试。

### `cycle 6` 干净克隆独立复验与通过项摘要
- **干净克隆基线门禁**（`_build/verify-cycle-6` @ `1e92ca1` / 代码 `01d8d2d`，证据：`docs/split-and-virtual-table/evidence/cycle-6/verifier_ci.log`）：
  - `bash scripts/update-mbti.sh` 零漂移；
  - `git diff --name-only a70dbb5..1e92ca1` 仅含 `src/virtual/`、`src/widgets/` 与 `docs/split-and-virtual-table/`（`OUT_OF_BOUNDS=[]`）；`f1d9855..01d8d2d` 仅改动 `src/widgets/`；`src/virtual/moon.pkg` 与 `src/widgets/moon.pkg` 零违规依赖（`FORBIDDEN_DEPS=[]`）；`.deps/{delta,layout,locus}` 均 `dirty=0`；
  - `bash scripts/ci.sh` 全 7 步 `13s` 退出码 `0` 零警告（`native 77/77`、`js 74/74`、`wasm-gc 74/74`、`C11_ROUNDTRIP_PASS tests=15`、`MACOS_HOST_PASS tests=16`、`WINDOWS_STATIC_OK`）；`M-01` 全部 26 项 `src/virtual` 测试零退化。
- **已闭合项与通过的独立对抗探针**（证据：`docs/split-and-virtual-table/evidence/cycle-6/{verifier_neg_qual.log,verifier_adversarial.log}`）：
  - `DEF-04` 正式闭合，编号要求 4（`SplitPane`）达成，`progress` 由 `5` 降至 `4`；
  - 独立负向资格化：临时回退 `src/widgets/{common,split_pane,scroll_view}.mbt` 至 `f1d9855` 确认 3 项新增回归精确在目标断言失败（`12 passed, 3 failed`, `NEG_EXIT=2`）；
  - `C6-ADV-1`（`SplitPane` 双击复位/异指针 `Down`/`dispose` 不扰动他方捕获）——**三后端通过**；
  - `C6-ADV-2`（`ScrollView` 跨轴 `Down` 与 `sync_layout` 自动测量隐藏双滚动条按所有权精确解捕且保留他方捕获）——**三后端通过**；
  - `C6-ADV-4`（`ScrollView` 嵌套于带自定义光标父容器内移出采纳父光标、视口离开回落 `Arrow`、`on_scroll` 重入隐藏滚动条即时解捕）——**三后端通过**。

## 下一步要达成的结果

- **所属里程碑与步**：`M-02`（当前状态 `开放`） / **`M-02.1`**（续用同一步，彻底闭合 `DEF-05` 残留缺陷，保持 `M-02` `开放`）。
- **需成立的不变量、输入范围与判定标准**：
  1. **`ScrollView` `Leave` / `Cancel` / `pointer_leave_viewport` 光标终态一致性不变量（彻底闭合 `DEF-05`）**：
     - 当指针拖拽垂直或水平滚动条滑块跨界移动至 `ScrollView` 外部任意位置（含外部空白、带自定义光标的外部兄弟控件、带自定义光标的祖先/父容器）后触发 `PointerInput::cancel(pointer_id=sv.cursor_pointer_id)`：
       - 事件结束后必须满足 `router.captured_node(pid) == None`、`router.hover_path(pid).is_empty()`、`sv.current_cursor() == @wire.CursorKind::Arrow`（与 `cursors.resolve_cursor(router, scene)` 严格一致），且 `on_cursor_change` 不得在 `Cancel` 期间误发外部兄弟或父容器的光标；
       - 该次 `Cancel` 不得遗留状态污染，后续指针重新移入 `ScrollView` 再正常移至外部兄弟或父容器时，`sv.current_cursor()` 必须仍能准确采纳外部兄弟/父容器光标。
     - 当调用 `router.pointer_leave_viewport(scene, sv.cursor_pointer_id)` 时（无论 `sv.root_scene()` 当前可见、已通过 `scene.set_visible(..., false)` 隐藏还是已移位，且无论背后是否存在带自定义光标的父容器或兄弟节点）：
       - 因 `router.last_world_pos(pid)` 已为 `None` 且悬停路径为空，`sv.current_cursor()` 必须可靠回落至 `@wire.CursorKind::Arrow`（与 `cursors.resolve_cursor(router, scene)` 一致）。
     - 正常移动移出 `ScrollView` 至外部兄弟/父容器/空白、滚轮静止悬停、滑块 `Down`/`Up`/隐藏解捕、以及「绝不私自调用 `scene.flush_frame()`」等既有不变量均不得退化。
  2. **`DEF-04` 单一权威捕获与并行隔离零退化**：
     - 维持全 `src/widgets/` 生产代码仅单一所有权守卫释放点；
     - 改动面严格限定在 `src/widgets/` 与 `docs/split-and-virtual-table/`，严禁修改 `src/virtual/`、`src/focus/`、`src/editor/`、`src/app/`、`src/wire/`、`src/spine_native/`、`src/moon.pkg`、`platforms/`、`scripts/` 或 `.deps/*`。
- **完成条件**：
  1. 修复 `DEF-05` 上述全部剩余场景（垂直滑块跨界 `Cancel`、水平滑块跨界 `Cancel`、`root_scene` 隐藏后 `pointer_leave_viewport`，以及 `Cancel` 后再次正常移入/移出至外部节点验证无状态残留）；
  2. 在 `src/widgets/scroll_view_test.mbt` 中补齐覆盖上述场景的三后端永久回归测试，证明修复前目标断言红灯、修复后三后端全绿（留存先红后绿证据于 `docs/split-and-virtual-table/evidence/cycle-7/`）；
  3. 仅使用 `moon fmt ./src/widgets` 与 `bash scripts/update-mbti.sh`（如有接口变化），通过 `bash scripts/ci.sh` 全 7 步零警告门禁并核验边界零越界与 `.deps/*` 均 `dirty=0`；
  4. 提交检查点并推送至 `origin split-and-virtual-table`，保持 `M-02` 为 **`开放`**，更新文末「工作者提案」与 `retro.md`。
- **下一圈（`cycle 7`）可二元判定预期**：
  1. **【推进预期】** `DEF-05` 经先红后绿回归验证与独立对抗抽检正式闭合，`src/widgets` 全部测试（含垂直/水平跨界 `Cancel`、隐藏后 `pointer_leave_viewport` 及后续正常移出恢复）在 `native`/`js`/`wasm-gc` 三后端 100% 通过且全诊断严零，`M-02.1` 验收通过，编号要求 5 达成，未达成编号要求项由 `4` 降至 `3`，推进至 `M-02.2`。
  2. **【门禁预期】** `bash scripts/update-mbti.sh` 零漂移、`bash scripts/ci.sh` 全 7 步退出码 `0` 零警告、改动面仅限 `src/virtual/`、`src/widgets/` 与 `docs/split-and-virtual-table/`、`src/widgets/moon.pkg` 无违规依赖、`.deps/{delta,layout,locus}` 均 `dirty=0`。
- **预计投入**：续用工作者活动墙钟约 `3–5 分钟`；独立验收活动墙钟约 `3–4 分钟`。

## 门禁

- **当前应红（待本步修复闭合）**：
  - `DEF-05` 剩余回归用例（垂直/水平滑块拖至外部控件或父容器上方后 `Cancel` 光标保持 `Arrow` 不被覆写；隐藏 `ScrollView::root_scene` 后 `pointer_leave_viewport` 光标保持 `Arrow`）。
- **本步完成应绿（`M-02.1` 修复检查点，保持 `M-02` `开放`）**：
  - `bash scripts/update-mbti.sh && git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti'`
  - `moon check --deny-warn --target native ./src/widgets && moon check --deny-warn --target js ./src/widgets && moon check --deny-warn --target wasm-gc ./src/widgets`
  - `moon test --target native ./src/widgets && moon test --target js ./src/widgets && moon test --target wasm-gc ./src/widgets`
  - 边界与依赖检查：`git diff --name-only "$(git merge-base origin/main HEAD)"..HEAD` 仅含 `src/virtual/`、`src/widgets/` 与 `docs/split-and-virtual-table/`，`src/widgets/moon.pkg` 不含 `fluxionlab/prism/app` 或 `_native`
  - `bash scripts/ci.sh`（全 7 步零警告通过，含三后端测试、C11 `15/15`、macOS `16/16`、`WINDOWS_STATIC_OK` 与 `.deps/*` 零污染校验）
- **不得退化**：
  - `M-01` 全部 26 项 `src/virtual` 三后端测试、`M-02.1` 既有 15 项 `src/widgets` 三后端测试（含已闭合的 `DEF-04` 回归）及全部仓库基线门禁。

## 工作者提案

- **步编号与里程碑状态**：`M-02.1`（第 2 次续用，彻底闭合 `DEF-05` 残留边界；`M-02` 保持 **`开放`**）。
- **本步修复代码检查点提交**：`20e7961c1214a7a4661ffed9ca46db3384912b7e`（`fix(widgets): close DEF-05 residual cross-boundary thumb Cancel and hidden-root leave cursor reset`，已推送至 `origin split-and-virtual-table`）。
- **本步做了什么（含同类普查、排除依据与先红后绿证据）**：
  1. **彻底闭合 `DEF-05`（区分 `hit=None` 悬停清空与正常移出外部节点）**：
     - 对照 `.deps/locus/src/input/router.mbt`（L660-729、L793-836、L904-939、L1190-1248）穷举 `root_scene` 全部 `Leave` 触发源，在 [`src/widgets/scroll_view.mbt`](../../src/widgets/scroll_view.mbt) 引入 `pending_cancel_leave_reset` 与 `mark_cancel_leave_if_hovered()`，并在 `refresh_cursor_on_leave_root` 中显式区分三类路径：
       - **垂直/水平滑块或 `root_scene` `Cancel` teardown**：仅当 `self.root_scene` 当前位于 `router.hover_path(cursor_pointer_id)` 时设置 `pending_cancel_leave_reset = true` 并置光标为 `Arrow`，紧随的 `root_scene` `Leave` 立即消费该标记并维持 `Arrow`（绝不命中外部兄弟/父节点、绝不向 `on_cursor_change` 误发外部光标）；同时在 `root_scene` `Enter` 与 `Move` 中均显式清零 `pending_cancel_leave_reset`，杜绝状态残留；
       - **`pointer_leave_viewport`（含 `root_scene` 隐藏/移位且背后存在自定义光标父容器或兄弟）**：在 `refresh_cursor_on_leave_root` 中检查 `router.last_world_pos(cursor_pointer_id) is None`，直接回落 `@wire.CursorKind::Arrow` 而不做 `hit_test`；
       - **正常移出 `ScrollView` 至外部兄弟/父容器/空白**：`pending_cancel_leave_reset == false` 且 `last_world_pos` 为 `Some(_)`，按 `hit_test` 精确采纳外部目标光标（空白或仍在 `root_scene` 内回落 `Arrow`）。
     - 保持 `DEF-04` 单一权威释放点（全 `src/widgets/` 生产代码仅 `src/widgets/common.mbt:125`）与绝不私自调用 `scene.flush_frame()` 不变量零退化。
  2. **先红后绿回归验证（证据：`docs/split-and-virtual-table/evidence/cycle-7/`）**：
     - 在 [`src/widgets/scroll_view_test.mbt`](../../src/widgets/scroll_view_test.mbt) 新增永久回归测试覆盖 `C6-ADV-3`（垂直滑块跨界拖至外部兄弟 `ResizeEW` 后 `Cancel` + `cursor_log` 无多余抖动 + 后续正常移入/移出恢复 `ResizeEW`）、`C6-ADV-3B`（水平滑块跨界拖至自定义光标父容器 `PointingHand` 后 `Cancel` + 后续正常移入/移出恢复 `PointingHand`）与 `C6-ADV-3C`（隐藏 `sv.root_scene()` 后 `pointer_leave_viewport` 回落 `Arrow`）；
     - 修复前运行精确在目标断言失败（`FAILED: ResizeEW != Arrow`，`15 passed, 1 failed`，`RED_EXIT=2`，证据：`docs/split-and-virtual-table/evidence/cycle-7/def05_residual_red.log`）；
     - 修复后仅运行 `moon fmt ./src/widgets` 与 `bash scripts/update-mbti.sh`（零 `.mbti` 变化），`src/widgets` `16/16` 在 `native`/`js`/`wasm-gc` 三后端 `--deny-warn` 全绿（证据：`docs/split-and-virtual-table/evidence/cycle-7/widgets_checks.log`），完整 `bash scripts/ci.sh` 全 7 步零警告通过（`native 78/78`、`js 75/75`、`wasm-gc 75/75`、`C11_ROUNDTRIP_PASS tests=15`、`MACOS_HOST_PASS tests=16`、`WINDOWS_STATIC_OK`，证据：`docs/split-and-virtual-table/evidence/cycle-7/ci.log`），边界检查 `OUT_OF_BOUNDS_COUNT=0`、`FORBIDDEN_DEPS_COUNT=0`、`.deps/{delta,layout,locus}` 均 `dirty=0`（证据：`docs/split-and-virtual-table/evidence/cycle-7/boundary_check.log`）。
- **实际投入**：活动墙钟约 `3 分钟`（预计 `3–5 分钟`）。
- **对照预期的完成情况**：自查全部命中 `cycle 7` 推进与门禁预期（待独立验收者干净克隆复验与对抗抽检裁定）。
- **进度量的本步值及来源**：自测 `未达成的编号要求项 = 3`（较上圈 `4` 降至 `3`，编号要求 5 `ScrollView` 已闭合；最终数值由独立验收者复跑裁定）。
- **下一步提案及理由**：提案 `cycle 7` 独立验收确认 `DEF-05` 闭合且 `M-02.1` 通过后，推进至 **`M-02.2`**（在 `src/widgets/` 实现 `OverlayLayer`、`compute_overlay_rect`、`ContextMenu`、`Popover` 双遮罩模式与确定性时钟 `Tooltip`，完成后标 `M-02` `待审`）。
- **复评或换量提案**：无。
- **向主 agent 提过的问题及得到的回答**：无。
