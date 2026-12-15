# 验收记录：十万行窗口化列表表格树与高密度分栏滚动浮层控件（`split-and-virtual-table`）

> 当前轮次：`cycle 8` 独立验收完成（`M-02` 完整里程碑复验），结论：**`不接受`**（在干净克隆 `_build/verify-cycle-8` @ `2560f7b` / 代码 `448f9ef` 上，`bash scripts/ci.sh` 全 7 步零警告通过，`src/widgets` 既有 24 项三后端测试、独立负向资格化及 5 组独立对抗探针 `C8-ADV-2`/`C8-ADV-3`/`C8-ADV-4`/`C8-ADV-6`/`C8-ADV-7` 全绿，但深度对抗性审查在 `src/widgets/{overlay,tooltip}.mbt` 复现两项阻塞性实现缺陷 **`DEF-06`** 与 **`DEF-07`**（`native`/`js`/`wasm-gc` 三后端 100% 稳定失败）；`M-02` 由 `待审` 恢复为 **`开放`**，`R-02` 保持 **`开放`**，`milestones: 1/3`，`risks: 1/3`，`cycle: 8/6`，`progress: 未达成的编号要求项(down): 8, 7, 6, 6, 5, 5, 4, 3, 3`，`next-step` 保持指向 **`M-02.2`**）。

## 未闭合缺陷

当前存在 **2 项阻塞性实现缺陷**（`DEF-06`、`DEF-07`）；同时保留当前里程碑 `M-02` 全部历史缺陷卡片（`DEF-04`、`DEF-05`）以供追溯：

### 缺陷卡片 `DEF-06`（阻塞 · 开放 · `其它（视口原点隐含零坐标假设）` · `src/widgets`）
- **现象**：`compute_overlay_placement_coords`（`src/widgets/overlay.mbt:304-313`）计算右/下边界最大起点时写为 `if safe_max_x > out_w { safe_max_x - out_w } else { safe_min_x }` 与 `if safe_max_y > out_h { safe_max_y - out_h } else { safe_min_y }`，隐含假设视口原点为 `(0, 0)`。当视口原点为负（如双显示器主屏左侧/上侧副屏 `Rect::new(-800.0, 0.0, 800.0, 600.0)`、`Rect::new(-800.0, -600.0, 800.0, 600.0)`）或跨零视口且 `safe_max <= out_len`（如 `Rect::new(-100.0, -50.0, 300.0, 200.0)` 配宽 `220.0`）时，尽管浮层完全可容纳于视口内甚至零溢出，`safe_max > out_len` 仍判 `false`，导致 `max_origin` 坍塌为 `safe_min`，将所有浮层强行钉死在视口最左/最顶边并产生错误 `clamped_x`/`clamped_y = true`。
- **当前失败证据**（干净克隆 `_build/verify-cycle-8` @ `2560f7b`，三后端 `native`/`js`/`wasm-gc` 100% 复现，日志：`docs/split-and-virtual-table/evidence/cycle-8/verifier_adversarial.log`）：
  - `C8-ADV-1`：`compute_overlay_placement(Rect(-400, 200, 40, 24), Size(180, 120), viewport=Rect(-800, 0, 800, 600), placement=BottomStart, offset=4, padding=4)` 失败：`{ x: -796, y: 228, width: 180, height: 120 } != { x: -400, y: 228, width: 180, height: 120 }`（在 `native`/`js`/`wasm-gc` 均 `EXIT=2`）。
- **根因机制与模块**：`其它（视口原点隐含零坐标假设：以绝对上限 safe_max 而非相对可用跨度 safe_max - safe_min 与 out_w/out_h 比较）` · `src/widgets`（`src/widgets/overlay.mbt:304-313`）。
- **能否在任务基线上复现**：不适用（`src/widgets/overlay.mbt` 为本任务 `M-02.2` 新建）。
- **阻塞判断与依据**：**阻塞（范围内）**——位于本步新建的 `src/widgets/overlay.mbt`，直接违反编号要求 6、`D-06` 与契约 `C-2` 的纯函数定位器视口边界钳制正确性（残余容忍为 `0`）。
- **状态**：**开放（阻塞）**。

### 缺陷卡片 `DEF-07`（阻塞 · 开放 · `多副本漂移` · `src/widgets`）
- **现象**：`Tooltip` 在 `src/widgets/tooltip.mbt` 中对「触发节点存活且有效可见」的不变量存在 5 处分散检查：`mount_open_popup`（L231）、`begin_hover`（L295）、`tick(PendingOpen)`（L367）、`tick(Open)`（L389）均同时校验 `scene.contains(trigger) && scene.is_effectively_visible(trigger)`，但第 5 处 `Tooltip::reposition()`（L545）仅通过 `anchor_world_rect` 检查 `scene.contains` 而漏掉 `scene.is_effectively_visible`。当触发节点（或其祖先）被 `set_visible(false)` 隐藏后调用 `tip.reposition()` 时，不会像 `tick()` 一样取消 `Open` 态，反而返回 `Some(placed)` 并将孤儿 `Tooltip` 维持在 `Open` 状态并重定位至不可见锚点。
- **当前失败证据**（干净克隆 `_build/verify-cycle-8` @ `2560f7b`，三后端 `native`/`js`/`wasm-gc` 100% 复现，日志：`docs/split-and-virtual-table/evidence/cycle-8/verifier_adversarial.log`）：
  - `C8-ADV-5`：`Tooltip` 打开后执行 `scene.set_visible(trigger, false)` 再调用 `tip.reposition()` 失败：`Some({ rect: { x: 90, y: 166, width: 160, height: 28 }, resolved_placement: TopCenter, ... }) != None`（在 `native`/`js`/`wasm-gc` 均 `EXIT=2`）。
- **根因机制与模块**：`多副本漂移` · `src/widgets`（`src/widgets/tooltip.mbt:231,295,367,389,545`；与 `M-02.1` 已闭合的 `DEF-04` 属不同规则与不同组件，非 `DEF-04` 复发，但须结构性收口为单一权威存活与可见性判定）。
- **能否在任务基线上复现**：不适用（`src/widgets/tooltip.mbt` 为本任务 `M-02.2` 新建）。
- **阻塞判断与依据**：**阻塞（范围内）**——位于本步新建的 `src/widgets/tooltip.mbt`，直接违反编号要求 6、`D-06` 与契约 `C-2` 的 `Tooltip` 触发器隐藏/失效零残留与状态机一致性不变量（残余容忍为 `0`）。
- **状态**：**开放（阻塞）**。

### 缺陷卡片 `DEF-04`（已闭合 · `多副本漂移` · `src/widgets`）
- **原现象**：`SplitPane` 与 `ScrollView` 本地缓存 `active_drag_pointer` / `active_drag_axis` 且多处裸调 `release_pointer_capture(pid)`。
- **闭合验证证据**（`01d8d2d` 于 `cycle 6` 闭合，`cycle 8` 复核 `src/widgets/` 生产代码仍仅保留 `src/widgets/common.mbt:136` 单一所有权守卫调用点且零 `flush_frame()`，日志：`docs/split-and-virtual-table/evidence/cycle-8/verifier_ci.log`）。
- **状态**：**已闭合**。

### 缺陷卡片 `DEF-05`（已闭合 · `状态模型缺维度` · `src/widgets`）
- **原现象**：`ScrollView` 离开根与滑块跨界 `Cancel`/隐藏后离视口光标同步缺维度。
- **闭合验证证据**（`20e7961` 于 `cycle 7` 闭合，`cycle 8` 全量 CI 与 `C8-ADV-6` 集成复核零退化，日志：`docs/split-and-virtual-table/evidence/cycle-8/{verifier_ci.log,verifier_adversarial.log}`）。
- **状态**：**已闭合**。

## 根因与范围

### 逃逸证明、逃逸类别、同类普查与复现判断
- **`DEF-06`**：
  - **逃逸证明**：工作者在 `src/widgets/overlay_test.mbt` 运行了 `Rect(0, 0, 800, 600)` 与正原点 `Rect(100, 50, 400, 300)`（此两类视口上 `safe_max > out_len` 恰好恒真），未覆盖负原点或跨零视口，既有测试集无相关用例。
  - **逃逸类别**：**B（用例不足）**。
  - **同类普查**：全量审计 `src/widgets/{overlay,popover,context_menu,tooltip}.mbt` 中所有坐标与矩形边界计算：`sanitize_rect` 允许负坐标、`eff_pad_x/y` 基于 `vp_w/vp_h` 跨度、`overflow_1d` 基于 `[safe_min, safe_max]` 相对比较、`world_rect_to_layer_local` 基于双角点逆变换，均无零原点假设；仅 `overlay.mbt:304-313` 两处（`max_origin_x` 与 `max_origin_y`）存在该缺陷。
  - **补救与结构要求**：修复 `max_origin_x` 与 `max_origin_y` 比较口径为相对可用区间（兼容任意正/零/负原点视口），补齐负原点（左侧/上方/左上副屏）与跨零视口（`safe_max <= out_len`）三后端先红后绿回归测试。
- **`DEF-07`**：
  - **逃逸证明**：工作者在 `src/widgets/overlay_test.mbt` 覆盖了触发器隐藏后 `tick()` 取消，但未测试触发器或其祖先隐藏后调用 `Tooltip::reposition()` 的路径，既有测试集无相关用例。
  - **逃逸类别**：**B（用例不足）** + **结构性收口要求**。
  - **同类普查**：全量检查 `src/widgets/tooltip.mbt` 全部 5 处触发器存活/可见判定（`mount_open_popup`、`begin_hover`、`tick(PendingOpen)`、`tick(Open)`、`reposition`），确认仅 `reposition` 漏掉 `is_effectively_visible`；同时核对 `Popover::open_for_node` 与 `ContextMenu::open_for_node`（均属显式一次性打开，无持久触发器会话不变量）。
  - **复发判断**：`DEF-04` 为 `SplitPane`/`ScrollView` 指针捕获所有权副本漂移，与 `DEF-07`（新建 `Tooltip` 触发器存活判定分散）属于不同规则与不同控件，不构成 `DEF-04` 复发；按「复现与结构性修改」，要求将 `Tooltip` 触发器存活与可见性判定收敛为单一权威内部入口，消除分散重复推导。

### `cycle 8` 干净克隆独立复验、负向资格化与全量门禁
- **干净克隆全量门禁**（`_build/verify-cycle-8` @ `2560f7b` / 代码 `448f9ef`，证据：`docs/split-and-virtual-table/evidence/cycle-8/verifier_ci.log`）：
  - `git diff --name-only a70dbb5..2560f7b` 仅含 `src/virtual/`、`src/widgets/` 与 `docs/split-and-virtual-table/`（`OUT_OF_BOUNDS=[]`）；`b3828cf..448f9ef` 仅改动 `src/widgets/{common,overlay,popover,context_menu,tooltip,overlay_test}.mbt` 与 `src/widgets/pkg.generated.mbti`；
  - `src/virtual/moon.pkg` 与 `src/widgets/moon.pkg` 零违规依赖（`FORBIDDEN_DEPS=[]`）；
  - 全 `src/widgets/` 生产代码仍仅保留 `src/widgets/common.mbt:136` 唯一 `release_pointer_capture` 调用点，且生产代码零 `flush_frame()` 调用；
  - `bash scripts/update-mbti.sh` 零漂移（`MBTI_EXIT=0`）；
  - `bash scripts/ci.sh` 全 7 步 `12.839s` 退出码 `0` 零警告（`native 86/86`、`js 83/83`、`wasm-gc 83/83`、`C11_ROUNDTRIP_PASS tests=15`、`MACOS_HOST_PASS tests=16`、`WINDOWS_STATIC_OK`）；`M-01` 全部 26 项 `src/virtual` 与 `M-02.1` 全部 16 项 `src/widgets` 测试零退化；
  - `.deps/{delta,layout,locus}` 分别为 `77b41bb` / `c36d709` / `bb7d918`，均 `dirty=0`。
- **独立负向资格化**（证据：`docs/split-and-virtual-table/evidence/cycle-8/verifier_neg_qual.log`）：
  - 在干净克隆中将 `DismissScrim` 无墨水 `Paint::none()` 临时替换为 `alpha=1` 实色填充，`moon test --target native ./src/widgets` 精确在 `src/widgets/overlay_test.mbt:435`（`scrim_vis.local_ink_bounds(vp.size()).is_empty()`）失败（`23 passed, 1 failed`，`NEG_EXIT=2`），确认无墨水遮罩判定器具备真实拒错能力。
- **独立对抗审查通过项**（证据：`docs/split-and-virtual-table/evidence/cycle-8/verifier_adversarial.log`）：
  - `C8-ADV-2`（全部 12 种 `OverlayPlacement` × 9 锚点 × 3 视口 × 2 尺寸 = 648 组定位全绿）、`C8-ADV-3`（`ContextMenu` `PassThroughBoxNone` 打开态右键重开替换不误关 + `close_on_select=false` + 禁用项 + 外点透传关闭全绿）、`C8-ADV-4`（`DismissScrim` 打开借 `sync_hover` 取消 `Tooltip` + `dismiss_on_outside_click=false` 模态阻断全绿）、`C8-ADV-6`（嵌套 `SplitPane` + `ScrollView` + 滚动锚定 `ContextMenu` + `Tooltip` + 拖拽中途销毁整链路严零清理全绿）、`C8-ADV-7`（`layer.dispose()` 清理所有打开中浮层 + 空菜单 + 触发器直切 `Reentered` + `on_open` 重入取消全绿）。

## 下一步要达成的结果

- **所属里程碑与步**：`M-02`（恢复为 **`开放`**） / **`M-02.2`**（续用同一工作者修复阻塞缺陷 `DEF-06` 与 `DEF-07`，完成后重新将 `M-02` 标为 **`待审`**）。
- **需成立的不变量、输入范围与判定标准**：
  1. **全坐标域视口边界钳制不变量（闭合 `DEF-06`）**：
     - 对任意有限视口原点（正原点、零原点、纯负原点如 `(-800, 0, 800, 600)` 与 `(-800, -600, 800, 600)`、以及跨零视口如 `(-100, -50, 300, 200)` 且 `safe_max <= overlay_len`），`compute_overlay_placement` / `compute_overlay_rect` 及其点锚定变体必须严格按视口可用区间 `[safe_min, safe_max - out_len]` 钳制：
       - 浮层完全落入安全区间时保持精确摆放坐标且 `clamped_x == false` / `clamped_y == false`，绝不错误钉死至 `safe_min`；
       - 浮层靠近负坐标视口四边/四角（含右下角 `(-20, -20)`）时正常完成主/副轴翻转并仅在必要时贴齐真实右/下安全边界 `safe_max - out_len`。
  2. **`Tooltip` 触发器存活与可见性单一权威不变量（闭合 `DEF-07`）**：
     - `Tooltip` 对触发节点（及其祖先链）存活与有效可见性（`scene.contains && scene.is_effectively_visible`）的所有状态查询/推进/重定位入口（`begin_hover`、`mount_open_popup`、`tick`、`reposition`）必须收敛为单一权威判定；
     - 当 `Tooltip` 处于 `Open`（或 `PendingOpen`）且触发节点或触发节点祖先被设为 `visible=false` 或从场景移除时，调用 `Tooltip::reposition()` 必须返回 `None`、立即以 `TooltipCancelReason::TriggerDisposed` 取消并清理浮层作用域/节点，状态转为 `Hidden`，零孤儿浮层。
  3. **既有不变量、并行隔离与严零诊断零退化**：
     - 改动严格限定在 `src/widgets/` 与 `docs/split-and-virtual-table/`；`src/widgets/moon.pkg` 无违规依赖；保持全 `src/widgets/` 生产代码唯一 `release_pointer_capture` 调用点与零 `flush_frame()`；
     - 新增先红后绿回归测试覆盖 `DEF-06`（纯负原点左屏/左上屏与跨零视口）与 `DEF-07`（触发器隐藏及祖先隐藏后 `reposition()` 取消），所有测试末尾均显式断言 `cursors.is_clean()`、`rt`/`layout` `is_clean()` 与 `scene`/`router` `is_strictly_clean()`。
- **完成条件**：
  1. 在 `src/widgets/overlay.mbt` 修复 `DEF-06`，在 `src/widgets/tooltip.mbt` 结构性收口单一触发器存活/可见判定并修复 `DEF-07`；
  2. 在 `src/widgets/overlay_test.mbt` 补齐 `DEF-06` 与 `DEF-07` 三后端回归测试，提供同一回归用例修复前精确在目标断言失败（红）、修复后 `native`/`js`/`wasm-gc` 三后端全通过（绿）的日志于 `docs/split-and-virtual-table/evidence/cycle-9/`；
  3. 仅运行 `moon fmt ./src/widgets`（严禁裸跑无路径 `moon fmt` 或 `moon info`）与 `bash scripts/update-mbti.sh`，确保 `bash scripts/ci.sh` 全 7 步零警告通过、边界零越界、`.deps/*` 均 `dirty=0`；
  4. 提交并推送新检查点至 `origin split-and-virtual-table`，重新将 `docs/split-and-virtual-table/split-and-virtual-table.md` 中 `M-02` 标为 **`待审`**，更新文末「工作者提案」与 `retro.md`。
- **下一圈（`cycle 9`）可二元判定预期**：
  1. **【推进预期】** `DEF-06` 与 `DEF-07` 经独立负向资格化（先红后绿）、结构性单点收口核验与三后端复跑正式闭合，`src/widgets` 全部测试在 `native`/`js`/`wasm-gc` 三后端 100% 通过且全诊断严零，`M-02` 整里程碑标为 **`已完成`**、`R-02` 标为 **`已退休`**，未达成编号要求项由 `3` 降至 `1`，推进至 `M-03.1`。
  2. **【门禁预期】** `bash scripts/update-mbti.sh` 零漂移、`bash scripts/ci.sh` 全 7 步退出码 `0` 零警告、改动面仅限 `src/virtual/`、`src/widgets/` 与 `docs/split-and-virtual-table/`、`src/widgets/moon.pkg` 无违规依赖、`.deps/{delta,layout,locus}` 均 `dirty=0`。
- **预计投入**：续用工作者活动墙钟约 `3–5 分钟`；独立验收（含 `M-02` 最终封口与退休 `R-02`）活动墙钟约 `3–5 分钟`。

## 门禁

- **当前应红（待修复）**：
  - `DEF-06`（负原点/跨零视口 `compute_overlay_placement` 钳制回归）与 `DEF-07`（触发器/祖先隐藏后 `Tooltip::reposition()` 取消回归）在当前代码 `448f9ef` 上须精确在目标断言失败。
- **本步完成应绿（`M-02.2` 修复检查点，重新标 `M-02` `待审`）**：
  - `bash scripts/update-mbti.sh && git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti'`
  - `moon check --deny-warn --target native ./src/widgets && moon check --deny-warn --target js ./src/widgets && moon check --deny-warn --target wasm-gc ./src/widgets`
  - `moon test --target native ./src/widgets && moon test --target js ./src/widgets && moon test --target wasm-gc ./src/widgets`
  - 边界与依赖检查：`git diff --name-only "$(git merge-base origin/main HEAD)"..HEAD` 仅含 `src/virtual/`、`src/widgets/` 与 `docs/split-and-virtual-table/`，`src/virtual/moon.pkg` 与 `src/widgets/moon.pkg` 均不含 `fluxionlab/prism/app` 或 `_native`
  - `bash scripts/ci.sh`（全 7 步零警告通过，含三后端测试、C11 `15/15`、macOS `16/16`、`WINDOWS_STATIC_OK` 与 `.deps/*` 零污染校验）
- **不得退化**：
  - `M-01` 全部 26 项 `src/virtual` 三后端测试、`M-02.1` 全部 16 项 `src/widgets` 三后端测试（含 `DEF-04`/`DEF-05` 回归）、`M-02.2` 既有 8 项 `src/widgets` 浮层测试及全部仓库基线门禁。

## 工作者提案

- **步编号与修复代码检查点**：`M-02.2`（第 1 次续用） / 代码检查点提交 `b85ebb45d50038314da9f90b4ad77dae5494fcb7`（已重新将 `M-02` 里程碑状态标为 **`待审`**，待 `cycle 9` 独立验收者复验闭合 `DEF-06`/`DEF-07` 并完成 `M-02` 封口与 `R-02` 退休）。
- **本步完成内容（含同类普查、排除依据与先红后绿证据）**：
  1. **修复 `DEF-06`（全坐标域视口相对跨度钳制，`src/widgets/overlay.mbt:304-313`）**：
     - 将 `compute_overlay_placement_coords` 中 `max_origin_x`/`max_origin_y` 的零原点绝对比较（`safe_max > out_len`）改为相对可用跨度比较（`safe_max_x - out_w > safe_min_x` / `safe_max_y - out_h > safe_min_y`），兼容任意正原点、零原点、纯负原点（如左侧/左上副屏）及跨零视口（`safe_max <= out_len`），避免可容纳浮层被错误钉死至 `safe_min` 或产生虚假 `clamped_x`/`clamped_y`；
     - 同类普查确认 `src/widgets/{overlay,popover,context_menu,tooltip}.mbt` 其余坐标计算（`sanitize_rect`、`eff_pad_x/y`、`overflow_1d`、`world_rect_to_layer_local`）均无零原点隐含假设。
  2. **结构性闭合 `DEF-07`（`Tooltip` 触发器存活与有效可见性单一权威收口，`src/widgets/tooltip.mbt:230-236`）**：
     - 引入单一权威内部入口 `Tooltip::is_trigger_live_and_visible(self, trigger_node)`（统一校验 `scene.contains(trigger_node) && scene.is_effectively_visible(trigger_node)`），将 `src/widgets/tooltip.mbt` 全量 5 处触发器状态校验（`mount_open_popup` L243、`begin_hover` L306、`tick(PendingOpen)` L377、`tick(Open)` L398、`reposition` L549）全部收口至该唯一入口；全文件仅存 `src/widgets/tooltip.mbt:235` 单一 `is_effectively_visible` 调用点；
     - `Tooltip::reposition()` 在 `Open` 与 `PendingOpen` 下若触发器或其任意祖先隐藏/移除，立即以 `TooltipCancelReason::TriggerDisposed` 取消并清理浮层作用域/节点并返回 `None`，杜绝孤儿浮层。
     - 排除依据：核对 `Popover::open_for_node` 与 `ContextMenu::open_for_node` 均为一次性显式打开（无持续触发器会话状态机），不属于同类持久触发器不变量。
  3. **先红后绿回归验证与全量门禁**：
     - **先红证据**（`docs/split-and-virtual-table/evidence/cycle-9/def06_def07_red.log`）：在修复前代码 `448f9ef` 上运行新增回归测试 `DEF-06`（纯负左屏 `(-800, 0, 800, 600)`、纯负左上屏 `(-800, -600, 800, 600)` 含右下角翻转与边界钳制、跨零视口 `(-100, -50, 300, 200)`）与 `DEF-07`（触发器隐藏、祖先隐藏 `Open`/`PendingOpen` 调用 `reposition()` 取消），精准在目标断言失败（`24 passed, 2 failed`，`RED_EXIT=2`）；
     - **后绿证据**（`docs/split-and-virtual-table/evidence/cycle-9/{widgets_checks,ci,boundary_check}.log`）：修复后 `src/widgets` 在 `native`/`js`/`wasm-gc` 三后端 `26/26` 全绿；`bash scripts/update-mbti.sh` 零漂移；`bash scripts/ci.sh` 全 7 步零警告通过（`native 88/88`、`js 85/85`、`wasm-gc 85/85`、`C11_ROUNDTRIP_PASS tests=15`、`MACOS_HOST_PASS tests=16`、`WINDOWS_STATIC_OK`）；`OUT_OF_BOUNDS_COUNT=0`、`FORBIDDEN_DEPS_COUNT=0`、生产代码仅保留 `src/widgets/common.mbt:136` 单一 `release_pointer_capture` 与零 `flush_frame()`、`.deps/{delta,layout,locus}` 均 `dirty=0`。
- **实际投入**：活动墙钟约 `2 分钟`（预计 `3–5 分钟`）。
- **对照预期的完成情况**：自查全部命中 `cycle 9` 推进预期与门禁预期（`DEF-06`/`DEF-07` 先红后绿与单点收口全部达成，三后端 `26/26` 全绿，全量 CI `88/85/85/15/16` 零警告通过），交由 `cycle 9` 独立验收者复验裁定。
- **进度量本步值及来源**：待独立验收者复验确认；若 `DEF-06`、`DEF-07` 正式闭合且 `M-02` 通过封口，未达成编号要求项预计由 `3` 降至 `1`（仅剩 `M-03` 编号要求 8）。
- **下一步提案及理由**：提案 `cycle 9` 独立验收者复验 `DEF-06`/`DEF-07` 闭合及 `M-02` 整里程碑全量门禁通过后，将 `M-02` 标为 **`已完成`**、退休 `R-02`，并将 `next-step` 推进至 `M-03.1`。
- **复评或换量提案**：无。
- **向主 agent 提过的问题及得到的回答**：无。
- **证据位置**：
  - 修复代码检查点：`b85ebb45d50038314da9f90b4ad77dae5494fcb7`（`src/widgets/{overlay.mbt,tooltip.mbt,overlay_test.mbt}`）
  - 先红证据：`docs/split-and-virtual-table/evidence/cycle-9/def06_def07_red.log`
  - 三后端后绿日志：`docs/split-and-virtual-table/evidence/cycle-9/widgets_checks.log`
  - 全量 CI 日志：`docs/split-and-virtual-table/evidence/cycle-9/ci.log`
  - 边界与结构收口日志：`docs/split-and-virtual-table/evidence/cycle-9/boundary_check.log`
