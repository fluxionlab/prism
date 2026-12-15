# 验收记录：十万行窗口化列表表格树与高密度分栏滚动浮层控件（`split-and-virtual-table`）

> 当前轮次：`cycle 7` 独立验收完成，结论：**`接受`**（在干净克隆 `_build/verify-cycle-7` @ `b3828cf` / 代码 `20e7961` 上，`bash scripts/ci.sh` 全 7 步零警告通过，`DEF-05` 经独立负向资格化、三后端恢复全绿及 5 组独立对抗探针 `C7-ADV-1`/`C7-ADV-2`/`C7-ADV-3`/`C7-ADV-5`/`C7-ADV-6` 正式**闭合**，编号要求 5 `ScrollView` 与 `M-02.1` 全部验收通过；`M-02` 保持 **`开放`**，`R-02` 保持 **`开放`**，`milestones: 1/3`，`risks: 1/3`，`cycle: 7/6`，`progress: 未达成的编号要求项(down): 8, 7, 6, 6, 5, 5, 4, 3`，`next-step` 推进至 **`M-02.2`**）。

## 未闭合缺陷

当前无未闭合的阻塞缺陷。以下保留当前里程碑 `M-02` 全部历史缺陷卡片以供追溯：

### 缺陷卡片 `DEF-04`（已闭合 · `多副本漂移` · `src/widgets`）
- **原现象**：`SplitPane` 与 `ScrollView` 本地缓存 `active_drag_pointer` / `active_drag_axis` 且多处裸调 `release_pointer_capture(pid)`，导致外部释放捕获后幽灵拖拽/滚动、抢占后 `dispose` 误释放他人捕获，以及滚动条隐藏后残留不可见滑块捕获。
- **闭合验证证据**（`01d8d2d` / `1e92ca1` 于 `cycle 6` 闭合，`20e7961` / `b3828cf` 于 `cycle 7` 复核零退化；日志见 `docs/split-and-virtual-table/evidence/cycle-6/{verifier_ci.log,verifier_neg_qual.log,verifier_adversarial.log}` 与 `docs/split-and-virtual-table/evidence/cycle-7/verifier_ci.log`）：
  - 静态结构核验持续确认全 `src/widgets/` 生产代码仅剩 `src/widgets/common.mbt:125` 唯一一处 `router.release_pointer_capture(pid)`（按 `router.captured_node(pid) == Some(expected_node)` 守卫），且生产代码无 `flush_frame` 调用。
- **状态**：**已闭合**。

### 缺陷卡片 `DEF-05`（已闭合 · `状态模型缺维度` · `src/widgets`）
- **原现象**：`ScrollView` 初版缺少离开 `ScrollView` 及滑块结束捕获的光标同步；`01d8d2d` 引入 `refresh_cursor_on_leave_root(world_pos)` 后未区分上游 `@locus.PointerRouter` 的「悬停清空（`hit=None`：垂直/水平滑块跨界拖拽至外部控件/父容器后 `Cancel` teardown，以及 `root_scene` 隐藏/移位后 `pointer_leave_viewport`）」与「正常移至外部控件」，导致 `sv.current_cursor()` 在上述 `hit=None` 场景被误覆写为外部节点光标（`ResizeEW` / `PointingHand`）而非 `Arrow`。
- **闭合验证证据**（`20e7961` / `b3828cf`，干净克隆 `_build/verify-cycle-7`，日志见 `docs/split-and-virtual-table/evidence/cycle-7/{verifier_ci.log,verifier_neg_qual.log,verifier_adversarial.log}`）：
  - **独立负向资格化**：在干净克隆 `_build/verify-cycle-7` 中将 `src/widgets/scroll_view.mbt` 临时回退至 `01d8d2d`，保留 `20e7961` 测试并运行 `moon test --target native ./src/widgets`，新增回归用例精确在目标断言失败（`src/widgets/scroll_view_test.mbt:1544 FAILED: ResizeEW != Arrow`，`15 passed, 1 failed`，`NEG_EXIT=2`）；还原至 `HEAD` 后 `src/widgets` 在 `native`/`js`/`wasm-gc` 三后端 `16/16` 全绿；
  - **独立对抗探针（三后端 `17/17` 全绿）**：
    - `C7-ADV-1`（非光标指针 `pid=1` 抓垂直滑块拖至外部兄弟并 `Cancel`，不污染 `pid=0` 悬停光标 `IBeam` 且不留脏标记，`pid=0` 随后正常移至外部兄弟正确采纳 `ResizeEW`）；
    - `C7-ADV-2`（`pid=0` 抓垂直滑块后中途隐藏 `sv.root_scene()` 再 `Cancel`，光标精确回落 `Arrow` 且无多余外部光标回调）；
    - `C7-ADV-3`（移位 `sv.root_scene()` 后：`sync_hover` 正确采纳背后父容器 `PointingHand`，而 `pointer_leave_viewport` 因 `last_world_pos == None` 精确回落 `Arrow`）；
    - `C7-ADV-5`（滑块拖拽至外部兄弟上方执行 `Up`，仅触发一次 `ResizeEW` 回调、紧随的 `Leave` 无重复回调）；
    - `C7-ADV-6`（抓垂直滑块拖至外部兄弟上方后收缩内容隐藏滚动条，即时释放捕获、`sync_hover` 更新为 `ResizeEW` 且保留 `scene.is_dirty() == true`）。
- **状态**：**已闭合**。

## 根因与范围

### `cycle 7` 干净克隆独立复验、边界与非阻塞备忘
- **干净克隆全量门禁**（`_build/verify-cycle-7` @ `b3828cf` / 代码 `20e7961`，证据：`docs/split-and-virtual-table/evidence/cycle-7/verifier_ci.log`）：
  - `git diff --name-only a70dbb5..b3828cf` 仅含 `src/virtual/`、`src/widgets/` 与 `docs/split-and-virtual-table/`（`OUT_OF_BOUNDS=[]`）；`1e92ca1..20e7961` 仅改动 `src/widgets/{scroll_view.mbt,scroll_view_test.mbt}`；
  - `src/virtual/moon.pkg` 与 `src/widgets/moon.pkg` 零违规依赖（`FORBIDDEN_DEPS=[]`）；
  - 全 `src/widgets/` 生产代码仍仅保留 `src/widgets/common.mbt:125` 唯一 `release_pointer_capture` 调用点，且无 `flush_frame()` 调用；
  - `bash scripts/update-mbti.sh` 零漂移（`MBTI_EXIT=0`）；
  - `bash scripts/ci.sh` 全 7 步 `12.295s` 退出码 `0` 零警告（`native 78/78`、`js 75/75`、`wasm-gc 75/75`、`C11_ROUNDTRIP_PASS tests=15`、`MACOS_HOST_PASS tests=16`、`WINDOWS_STATIC_OK`）；`M-01` 全部 26 项 `src/virtual` 三后端测试与 `M-02.1` 全部 16 项 `src/widgets` 三后端测试零退化；
  - `.deps/{delta,layout,locus}` 分别为 `77b41bb` / `c36d709` / `bb7d918`，均 `dirty=0`。
- **上游非冒泡 `Cancel` 架构备忘（非阻塞，供 `Q-05` 集成参考）**：
  - 上游只读 `@locus.PointerRouter::dispatch(Cancel)` 对未捕获或由任意用户子节点捕获的场景仅向叶节点非冒泡派发 `Cancel`，不冒泡至 `ScrollView::root_scene`，紧接着以 `hit=None` 触发 `root_scene` `Leave`。`ScrollView` 自身管辖的所有滑块/视口/正常移出路径均已闭环；窗口级宿主（`Q-05`）在每次 `router.dispatch` 后仍应以 `CursorRegistry::resolve_cursor(router, scene)` 作为全窗口最终系统光标权威读取源。

## 下一步要达成的结果

- **所属里程碑与步**：`M-02`（当前状态 `开放`） / **`M-02.2`**（在 `src/widgets/` 实现桌面浮动层定位器与交互状态机，完成后将 `M-02` 标为 **`待审`**）。
- **需成立的不变量、输入范围与判定标准**：
  1. **高 `z_index` 浮层根容器与纯函数防裁切定位器（编号要求 6、`D-06`、`C-2`）**：
     - `OverlayLayer` 作为高 `z_index`（默认 `>= 10_000`）浮层根容器挂载于独立 `@delta.OwnerScope`（在父作用域 `DISPOSING` 或已销毁时返回 `Err(WidgetError::ParentScopeDisposed)` 零泄漏），自身 `PointerEvents::BoxNone`，空闲或无模态遮罩时绝不拦截底层控件指针命中；
     - `compute_overlay_rect(anchor_world, overlay_size, viewport, placement, offset, padding)`（并支持经 `SceneGraph::local_to_world_rect` 读取滚动画布或变换祖先内触发锚点的世界包围盒）对窗口四边与四角（尤其右下角触发向左上翻转、顶/左/右/下贴边自动向对侧翻转并钳制、超宽/超高浮层贴边不溢出、`NaN`/非法输入安全清洗）严格满足：只要 `overlay_size <= viewport` 可容纳区域，输出矩形完全落于视口裁剪区内且无 `NaN`/负宽高。
  2. **`ContextMenu` 与 `Popover` 双遮罩模式交互不变量（编号要求 6、`D-06`、`C-2`）**：
     - 覆盖 `BackdropPolicy::DismissScrim`（默认）与 `BackdropPolicy::PassThroughBoxNone` 两种遮罩策略：
       - `DismissScrim`：全视口无墨水遮罩（`BoxVisual::new(fill=Paint::none())`，`local_ink_bounds == Rect::empty()`，触发单次打开/关闭菜单不产生全屏无墨水绘制指令或全屏假脏区），点击浮层外部命中遮罩立即关闭浮层且不误触底层控件，点击浮层面板/菜单项正常触发且不提前被遮罩吞掉；
       - `PassThroughBoxNone`：遮罩保持 `PointerEvents::BoxNone`，点击浮层外部既关闭浮层又允许底层目标正常收到该次点击（透传），点击浮层内部正常交互且不误关闭；
     - 支持右键（`MouseButton::Right`）或锚点触发定位、菜单项选择/禁用项不可选/分隔项与重开替换旧浮层，关闭或作用域销毁后所有浮层节点、遮罩节点、监听器和光标条目严格清理。
  3. **确定性时钟 `Tooltip` 状态机不变量（编号要求 6、`D-06`、`C-2`）**：
     - 状态机涵盖 `Hidden` / `PendingOpen(deadline_ms)` / `Open`，仅由外部注入 `now_ms` / `tick(now_ms)` 推进（不依赖系统真实时间或线程休眠，三后端 100% 确定性）；
     - 浮层节点设为 `PointerEvents::None` 防止遮挡或抢占触发器悬停导致抖动；
     - 未到延迟期限前不挂载/不显示浮层；到期后按定位器防裁切显示；在 `PendingOpen` 或 `Open` 期间收到触发器 `Leave`、`Down`、`Cancel`、`pointer_leave_viewport`、或触发器/`Tooltip` 作用域销毁时均立即可靠取消并清理浮层，零悬垂状态与零残留节点。
  4. **并行隔离、结构不变量与严零诊断（编号要求 7、`D-01`、`C-3`）**：
     - 改动严格限定在 `src/widgets/` 与 `docs/split-and-virtual-table/`，严禁修改 `src/virtual/`、`src/focus/`、`src/editor/`、`src/app/`、`src/wire/`、`src/spine_native/`、`src/moon.pkg`、`platforms/`、`scripts/` 或 `.deps/*`；
     - `src/widgets/moon.pkg` 保持单向无环且严禁导入 `fluxionlab/prism/app` 或任何 `src/*_native`；
     - 保持全 `src/widgets/` 生产代码仅单一所有权守卫 `release_pointer_capture` 调用点且绝不私自调用 `scene.flush_frame()`；
     - 所有新增测试末尾显式断言 `cursors.is_clean()`、`rt.diagnostics().is_clean()`、`layout.diagnostics().is_clean()`、`scene.diagnostics().is_strictly_clean()` 与 `router.diagnostics().is_strictly_clean()`。
- **完成条件**：
  1. 在 `src/widgets/` 实现 `OverlayLayer`、`compute_overlay_rect`、`ContextMenu`、`Popover`（含 `DismissScrim` 与 `PassThroughBoxNone` 双遮罩策略）与确定性时钟 `Tooltip`；
  2. 补齐覆盖四角/四边翻转与滚动画布锚点 `local_to_world_rect` 对齐、无墨水遮罩零全屏绘制指令与双模式外点关闭/内点透传、以及 `Tooltip` 延迟打开/提前取消/销毁清理的三后端确定性测试；
  3. 交验前执行至少两项独立负向变异检验（验证破坏贴边翻转或破坏遮罩关闭/Tooltip 取消时目标测试必红，还原后全绿），留存日志于 `docs/split-and-virtual-table/evidence/cycle-8/`；
  4. 仅运行 `moon fmt ./src/widgets`（严禁裸跑无路径 `moon fmt` 或 `moon info`）与 `bash scripts/update-mbti.sh`，确保 `bash scripts/ci.sh` 全 7 步零警告通过、边界零越界、`.deps/*` 均 `dirty=0`；
  5. 提交检查点并推送至 `origin split-and-virtual-table`，将 `docs/split-and-virtual-table/split-and-virtual-table.md` 中 `M-02` 状态标为 **`待审`**（不标 `已完成`），更新文末「工作者提案」与 `retro.md`。
- **下一圈（`cycle 8`）可二元判定预期**：
  1. **【推进预期】** `src/widgets/` 完整交付 `OverlayLayer`、`compute_overlay_rect`、`ContextMenu`、`Popover`（双遮罩模式）与确定性时钟 `Tooltip`，全部测试及独立对抗审查在 `native`/`js`/`wasm-gc` 三后端 100% 通过且全诊断严零，`M-02` 整里程碑验收通过标为 **`已完成`**、`R-02` 退休，未达成编号要求项由 `3` 降至 `1`（仅剩 `M-03` 编号要求 8），推进至 `M-03.1`。
  2. **【门禁预期】** `bash scripts/update-mbti.sh` 零漂移、`bash scripts/ci.sh` 全 7 步退出码 `0` 零警告、改动面仅限 `src/virtual/`、`src/widgets/` 与 `docs/split-and-virtual-table/`、`src/widgets/moon.pkg` 无违规依赖、`.deps/{delta,layout,locus}` 均 `dirty=0`。
- **预计投入**：工作者活动墙钟约 `12–16 分钟`；独立验收（含 `M-02` 完整里程碑复验与退休 `R-02`）活动墙钟约 `5–7 分钟`。

## 门禁

- **当前应红（尚未实现）**：
  - `src/widgets/` 浮层定位器与交互状态机测试（`OverlayLayer`、`compute_overlay_rect`、`ContextMenu`、`Popover`、`Tooltip` 尚未创建）。
- **本步完成应绿（`M-02.2` 检查点，标 `M-02` `待审`）**：
  - `bash scripts/update-mbti.sh && git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti'`
  - `moon check --deny-warn --target native ./src/widgets && moon check --deny-warn --target js ./src/widgets && moon check --deny-warn --target wasm-gc ./src/widgets`
  - `moon test --target native ./src/widgets && moon test --target js ./src/widgets && moon test --target wasm-gc ./src/widgets`
  - 边界与依赖检查：`git diff --name-only "$(git merge-base origin/main HEAD)"..HEAD` 仅含 `src/virtual/`、`src/widgets/` 与 `docs/split-and-virtual-table/`，`src/virtual/moon.pkg` 与 `src/widgets/moon.pkg` 均不含 `fluxionlab/prism/app` 或 `_native`
  - `bash scripts/ci.sh`（全 7 步零警告通过，含三后端测试、C11 `15/15`、macOS `16/16`、`WINDOWS_STATIC_OK` 与 `.deps/*` 零污染校验）
- **不得退化**：
  - `M-01` 全部 26 项 `src/virtual` 三后端测试、`M-02.1` 全部 16 项 `src/widgets` 三后端测试（含已闭合的 `DEF-04`、`DEF-05` 回归）及全部仓库基线门禁。

## 工作者提案

- **步编号与代码检查点**：`M-02.2` / 代码检查点提交 `448f9ef0cb484d9aa6624aa2ff773d8c143b057e`（已将 `M-02` 里程碑状态标为 **`待审`**，待 `cycle 8` 独立验收者全量复验 `M-02` 并退休 `R-02`）。
- **本步完成内容**：
  1. **高 `z_index` 浮层根容器与纯函数防裁切定位器（`src/widgets/overlay.mbt`、`src/widgets/common.mbt`）**：
     - 实现 `OverlayPlacement`（12 方向含 `flip_main` / `flip_cross`）、`BackdropPolicy::{DismissScrim, PassThroughBoxNone}`、`OverlayDismissReason`、`OverlayPlacementResult`、`anchor_world_rect`（直接复用 `SceneGraph::local_to_world_rect`，自动叠加祖先 `W_children` 滚动偏移与变换且不调 `scene.flush_frame()`）；
     - 实现统一纯函数求解器 `compute_overlay_placement` / `compute_overlay_rect` 及点锚定变体 `compute_overlay_placement_for_point` / `compute_overlay_rect_for_point`（规避 `@locus.Rect::new` 对零面积矩形归一化为 `Rect::empty()` 丢失点击坐标），覆盖四边与四角（含右下角右键点击双轴翻转至 `TopEnd`）、超宽/超高浮层贴边不溢出、`NaN`/`±Inf`/负尺寸清洗；
     - 实现 `OverlayLayer`（默认 `base_z_index = 10_000`、`PointerEvents::BoxNone`、`ClipShape::None`、`DISPOSING`/已销毁父作用域返回 `Err(WidgetError::ParentScopeDisposed)` 零泄漏、支持平移父容器坐标变换 `world_rect_to_layer_local` 与视口缩放通知），并抽离单一权威 `mount_overlay_backdrop` 供 `Popover` 与 `ContextMenu` 共享，消除双组件遮罩漂移。
  2. **`Popover` 与 `ContextMenu` 双遮罩交互状态机（`src/widgets/popover.mbt`、`src/widgets/context_menu.mbt`）**：
     - 完整支持 `DismissScrim`（全视口无墨水 `BoxVisual::new(fill=Paint::none())`，`local_ink_bounds == Rect::empty()`，零全屏绘制指令与零全屏假脏区，外部点击拦截关闭且不误触底层控件，内部面板/菜单项点击正常交互）与 `PassThroughBoxNone`（遮罩保持 `PointerEvents::BoxNone`，外部点击透传至底层目标同时自动关闭，内部点击与自移除子控件及触发点击 `opening_event` 不误关闭）；
     - `ContextMenu` 支持右键触发绑定、点/锚点/节点打开、启用项悬停高亮与选择回调、禁用项不可选、分隔项、重开替换旧作用域及 `CursorRegistry` 光标绑定；`Popover` 与 `ContextMenu` 的外部触发器绑定均采用双生命周期 `binding_scope`，无论先销毁触发器作用域或浮层组件均零悬垂监听器。
  3. **确定性时钟 `Tooltip` 状态机（`src/widgets/tooltip.mbt`）**：
     - 实现 `TooltipPhase::{Hidden, PendingOpen(deadline_ms~), Open}` 与 `TooltipCancelReason`，完全由注入时钟 / `tick(now_ms)` / `set_time_ms(now_ms)` 驱动，三后端 100% 确定性；
     - 浮层节点强制设为 `PointerEvents::None` 绝不抢占触发器悬停，支持到期前零挂载、到期按实时 `anchor_world_rect` 防裁切显示，覆盖 `Leave`、`Down`、`Cancel`、`pointer_leave_viewport`、触发器作用域销毁、触发器隐藏/移除、滚动容器静止滚轮移走触发器以及组件/浮层销毁全部取消路径，并保证多指针下稳定不误关。
  4. **三后端确定性测试、负向变异资格化与全量门禁（`src/widgets/overlay_test.mbt`、`src/widgets/pkg.generated.mbti`）**：
     - 新增 7 组覆盖四角四边/超宽/`NaN`、`OverlayLayer` `BoxNone` 与 `DISPOSING` 守卫、`ContextMenu` `DismissScrim` 零全屏脏区与右下角翻转、`Popover`/`ContextMenu` `PassThroughBoxNone` 透传关闭与自移除子按钮、`ScrollView` 滚动画布内 `local_to_world_rect` 锚定、`Tooltip` 确定性延迟与全取消路径、以及平移父容器/堆叠浮层/双生命周期触发器/多指针稳定性对抗测试；全部测试末尾显式断言 `cursors.is_clean()`、`rt.diagnostics().is_clean()`、`layout.diagnostics().is_clean()`、`scene.diagnostics().is_strictly_clean()` 与 `router.diagnostics().is_strictly_clean()`；
     - 完成 3 项独立负向变异检验（`evidence/cycle-8/{mutation_overlay_flip_red,mutation_backdrop_dismiss_red,mutation_tooltip_cancel_red}.log`）：破坏主轴翻转 `EXIT=2`（4 组目标断言失败）、破坏 `PassThroughBoxNone` 外点关闭 `EXIT=2`（1 组目标断言失败）、破坏 `Tooltip` `Leave` 取消 `EXIT=2`（3 组目标断言失败），还原后 `src/widgets` 在 `native`/`js`/`wasm-gc` 三后端 `24/24` 全绿；
     - `bash scripts/ci.sh` 全 7 步退出码 `0` 零警告通过（`native 86/86`、`js 83/83`、`wasm-gc 83/83`、`C11_ROUNDTRIP_PASS tests=15`、`MACOS_HOST_PASS tests=16`、`WINDOWS_STATIC_OK`）；边界与结构核验确认 `OUT_OF_BOUNDS_COUNT=0`、`FORBIDDEN_DEPS_COUNT=0`、全 `src/widgets/` 生产代码仍仅保留 `src/widgets/common.mbt:136` 单一 `release_pointer_capture` 调用点且零 `flush_frame()` 调用、`.deps/{delta,layout,locus}` 均 `dirty=0`。
- **实际投入**：活动墙钟约 `13 分钟`（预计 `12–16 分钟`）。
- **对照预期的完成情况**：自查全部命中 `cycle 8` 推进预期与门禁预期（完整交付 `OverlayLayer`、`compute_overlay_rect`、`Popover`、`ContextMenu`、`Tooltip` 三后端 `24/24` 全绿、全量 CI `86/83/83/15/16` 全绿、3 项变异红灯精准命中、边界零越界、全诊断严零），交由 `cycle 8` 独立验收者按 `M-02` 完整里程碑口径复验裁定。
- **进度量本步值及来源**：待验收者独立复验确认；按本步交付口径，编号要求 6（桌面浮动层定位器与交互状态机）与编号要求 7（并行隔离、无环依赖与三后端零警告本地封口）均已达成，预计未达成编号要求项由 `3` 降至 `1`（仅剩 `M-03` 编号要求 8：合并 `origin/main` + PR 三平台 CI 合入 `main` 与干净克隆终验）。
- **下一步提案及理由**：提案 `cycle 8` 独立验收者复验 `M-02` 全量验收命令、契约 `C-2`/`C-3` 本地边界与对抗审查通过后，将 `M-02` 标为 **`已完成`**、退休 `R-02`，并将 `next-step` 推进至 `M-03.1`（合并最新 `origin/main`、PR 三平台 CI 全绿合入 `main` 与干净克隆终验）。
- **复评或换量提案**：无。当前实现与测试推进健康，未出现方案证伪或进度量失真。
- **向主 agent 提过的问题及得到的回答**：无。
- **证据位置**：
  - 代码检查点：`448f9ef0cb484d9aa6624aa2ff773d8c143b057e`（`src/widgets/{common.mbt,overlay.mbt,popover.mbt,context_menu.mbt,tooltip.mbt,overlay_test.mbt,pkg.generated.mbti}`）
  - 三后端检查与测试日志：`docs/split-and-virtual-table/evidence/cycle-8/widgets_checks.log`
  - 独立负向变异检验日志：`docs/split-and-virtual-table/evidence/cycle-8/{mutation_overlay_flip_red,mutation_backdrop_dismiss_red,mutation_tooltip_cancel_red}.log`
  - 全量 CI 日志：`docs/split-and-virtual-table/evidence/cycle-8/ci.log`
  - 边界与结构不变量日志：`docs/split-and-virtual-table/evidence/cycle-8/boundary_check.log`
