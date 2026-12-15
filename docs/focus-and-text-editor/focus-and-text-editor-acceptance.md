# 验收记录：focus-and-text-editor（Q-03）

## 未闭合缺陷

### DEF-01（阻塞 · 需结构性修改）
- **现象**：当模态 `FocusTrap` 激活期间发生任一属性变更（如弹窗内按钮 `set_enabled`/`set_visible`/`set_focusable`）或后台 `RxList` 推送 patch（或对后台 `RovingGroup` 增删成员），处于背景（非当前聚焦）的 `RovingGroup` 的 `active_item` 被清空为 `None`，且全部成员 `tab_index` 被永久覆写为 `-1`；弹窗关闭后，整个背景 `RovingGroup` 从 `FocusRing` 永久消失，无法再通过 `Tab`/`Shift+Tab` 进入。
- **证据**：`docs/focus-and-text-editor/evidence/cycle-1/verify_cycle1_adversarial.log`：
  - `ADV-1a` 失败：`fm.roving_active_item(hg)` 为 `None != Some({ index: 3, gen: 1 })`；
  - `ADV-1b` 失败：后台 `RxList` `push("d")` 后关弹窗，`fm.focus_ring()` 为 `[{ index: 0, gen: 1 }] != [{ index: 0, gen: 1 }, { index: 3, gen: 1 }]`。
- **根因机制与模块**：`状态模型缺维度` · `src/focus/`（`manager.mbt`）。
- **能否在任务基线上复现**：否（`src/focus/` 为本任务新建包）。
- **阻塞判断与依据**：**阻塞**（概念 8）。直接违反 Task `R2`（承重：核心目标 1，`FocusRing`、`FocusTrap` 与 `RovingGroup` 协作）及 `R4`（承重：核心目标 1，弹窗打开期间后台 `RxList` 更新后关闭弹窗列表丧失 Tab 可达性），且位于本步新建产品代码中。

### DEF-02（阻塞）
- **现象**：3 层及以上嵌套 `FocusTrap`（如 窗口背景 `bg_btn` → `t1` → `t2` → `t3`）中，当两个外层非栈顶陷阱以任意顺序移除（`t1` 先 `t2` 后、`t2` 先 `t1` 后、或整棵嵌套外层容器子树一次卸载）后关闭栈顶 `t3` 时，最外层 `t1` 保存的恢复快照被覆盖或丢弃，焦点未能归还给存活且可聚焦的 `bg_btn`，而是错误漂移到其他节点。
- **证据**：`docs/focus-and-text-editor/evidence/cycle-1/verify_cycle1_adversarial.log`：
  - `ADV-2` 失败：`fm.focused()` 为 `Some({ index: 3, gen: 1 }) != Some({ index: 2, gen: 1 })`。
- **根因机制与模块**：`状态模型缺维度` · `src/focus/`（`manager.mbt`）。
- **能否在任务基线上复现**：否（`src/focus/` 为本任务新建包）。
- **阻塞判断与依据**：**阻塞**（概念 8）。直接违反 Task `R2`（承重：核心目标 1）与 `D-03` 多层嵌套 `FocusTrap` 栈非栈顶销毁后归还原触发焦点的要求，且位于本步新建产品代码中。

### DEF-03（阻塞）
- **现象**：调用 `unregister_node(panel)` 一次性卸载包含「当前聚焦的非漫游节点」与「另一个无关 `RovingGroup` 的活跃项」的容器子树时，`RovingGroup` 的 `active_item` 正确迁至邻近项 `rg_b`，但窗口焦点被错误劫持到无关的 `rg_b` 而非清空为 `None`。
- **证据**：`docs/focus-and-text-editor/evidence/cycle-1/verify_cycle1_adversarial.log`：
  - `ADV-3` 失败：`fm.focused()` 为 `Some({ index: 3, gen: 1 }) != None`。
- **根因机制与模块**：`状态模型缺维度` · `src/focus/`（`manager.mbt`）。
- **能否在任务基线上复现**：否（`src/focus/` 为本任务新建包）。
- **阻塞判断与依据**：**阻塞**（概念 8）。违反 Task `R1`/`R2`（承重：核心目标 1）中节点卸载焦点清理与漫游组隔离边界，且位于本步新建产品代码中。

### DEF-04（阻塞）
- **现象**：当 `FocusListBinding` 绑定的某一行节点下挂载了可聚焦子控件（如行内编辑器或按钮）且该子控件持有当前焦点时，若 `RxList` 执行 `Splice`/`SetAt`/`ReplaceAll`/`Clear` 真正移除该业务 key 所在行，焦点未按邻近策略迁移至相邻列表行，而是直接跌落为 `None`。
- **证据**：`docs/focus-and-text-editor/evidence/cycle-1/verify_cycle1_adversarial.log`：
  - `ADV-4` 失败：`fm.focused()` 为 `None != Some({ index: 3, gen: 1 })`。
- **根因机制与模块**：`状态模型缺维度` · `src/focus/`（`list_binding.mbt`）。
- **能否在任务基线上复现**：否（`src/focus/` 为本任务新建包）。
- **阻塞判断与依据**：**阻塞**（概念 8）。违反 Task `R4`（承重：核心目标 1）中「仅当持有焦点的业务 key 被真正移除时按邻近策略安全迁移焦点」，且直接影响 `M-02`/`Q-05` 中列表行内嵌 `TextEditor` 的焦点连续性，位于本步新建产品代码中。

## 根因与范围

- **逃逸证明**：在提交 `98a86e9` / `2542e3b` 的干净克隆上运行工作者声称通过的全部既有验收命令（`C-1` 三后端 `moon check --deny-warn` & `moon test` 11/11、`C-3` 边界/依赖检查与全仓 `bash scripts/ci.sh`）均以退出码 `0` 通过、未暴露任何失败；独立验收者针对 `R2`/`R4` 组合边界构造的 5 条对抗用例全部失败（`docs/focus-and-text-editor/evidence/cycle-1/verify_cycle1_adversarial.log`）。
- **逃逸类别**：全部四项（`DEF-01..DEF-04`）均为 **B 用例不足**（门禁与测试执行机制正常，但既有单测缺少跨特性组合与深层状态边界用例）。
- **同类普查与根因总结**：
  1. **DEF-01 同类普查（结构性修改）**：普查 `src/focus/manager.mbt` 与 `src/focus/list_binding.mbt` 全部 12 处 `is_effectively_focusable` 调用，确认有 4 处状态持久化维护路径（`reconcile_focus_after_attr_change`、`pick_initial_roving_active`、`find_roving_neighbor`、`sync_roving_tab_indices`）将「节点固有可聚焦性（存活 + `focusable` + 祖先链 `enabled && visible`）」与「瞬态 `FocusTrap` 域归属（`is_in_active_domain`）」混为一谈；同时 `reconcile_focus_after_attr_change` 仅在 `manage_tab_index=true` 时维护 `active_item`，漏掉了 `manage_tab_index=false` 的 `RovingGroup`。其余 8 处（`focus`、`push_trap`、陷阱恢复、方向键移动落点、`dispatch_key`、列表焦点回退、节点移除回退落点）确需校验有效域。结构性要求：明确拆分两个状态维度，确保任何 `RovingGroup` 持久化元数据维护路径只依赖固有可聚焦性，绝不受异域 `FocusTrap` 干扰。
  2. **DEF-02 同类普查**：普查 `FocusTrap` 栈的全部摘除与恢复路径（`pop_trap`、`pop_top_trap`、scope cleanup、`remove_node_internal` 子树连带移除多个嵌套陷阱），确认 `TrapEntry` 单值继承字段在 3 层及以上任意摘除顺序（自底向上、自顶向下、或整棵嵌套容器子树一次卸载）下均会丢失更外层恢复快照。
  3. **DEF-03 同类普查**：普查 `remove_node_internal` 对所有 `roving_groups` 的遍历与 `roving_fallback` 赋值，确认 `roving_fallback` 仅应来源于「当前焦点节点本身属于该 `RovingGroup` 且被本次卸载移除」的组，不得被同子树中其他无关 `RovingGroup` 的 `active_item` 覆盖。
  4. **DEF-04 同类普查**：普查 `FocusListBinding::apply_list_patches` 的全部 5 种 `ListPatch`（`Reorder`/`Splice`/`SetAt`/`ReplaceAll`/`Clear`）与批次末尾聚焦迁移逻辑，确认 `Reorder`/存续 key 路径已天然保持行内子节点焦点，但删除判定仅匹配精确节点相等，漏判行子树内焦点（含单级与多级子孙节点），且需确保 `Blur` 监听快照和 `ListPatchFallback` 通知仍只触发一次。
- **复发判断**：首圈实现首次发现，非历史复发。
- **非阻塞补充观察（供实现时顺手留意，不单独构成阻塞）**：`src/focus/types.mbt#L24-L30` 的 `normalize_ascii_lower` 对同时含大写 ASCII 与非 BMP 代理对的字符串逐 `UInt16` 调 `unsafe_to_char()` 存在损坏代理对风险，建议只安全转换 ASCII 字节或保留原始非 ASCII 切片。

## 下一步要达成的结果

- **目标里程碑与步**：`M-01` / `M-01.1`（续用同一工作者在同一步内闭合 `DEF-01..DEF-04` 并重过 `M-01` 全套门禁；里程碑 `M-01` 已恢复为 `开放`）。
- **必须成立的不变量、输入范围与判定标准**：
  1. **不变量 1（闭合 DEF-01，结构性要求）**：`RovingGroup` 的固有活跃项与 `tab_index` 状态与瞬态 `FocusTrap` 域隔离。
     - **输入范围**：任意非当前聚焦的后台 `RovingGroup`（含 `manage_tab_index=true` 与 `false`，以及绑定至 `RxList` 的 `RovingGroup`），在存在活跃模态 `FocusTrap` 期间经历：① 弹窗内节点 `set_enabled`/`set_visible`/`set_focusable`；② 后台 `RxList` 推送 patch（`push`/`splice`/`reorder`/`replace_data`）；③ 后台 `RovingGroup` 增删成员或新建 `RovingGroup`；④ 卸载后台 `RovingGroup` 中非聚焦成员。
     - **判定标准**：上述操作后关闭 `FocusTrap`，后台 `RovingGroup` 的 `roving_active_item` 保持原有效项（或正确邻近项），`manage_tab_index=true` 时该活跃项保持 `tab_index == 0` 且在 `focus_ring()` 中可达；`manage_tab_index=false` 时当其 `active_item` 自身被禁用/隐藏也能同步迁移至固有可聚焦邻近项；同时所有实际聚焦转移/方向键落点/弹窗内导航仍严格受栈顶 `FocusTrap` 域约束。
  2. **不变量 2（闭合 DEF-02）**：任意深度（>=3 层）嵌套 `FocusTrap` 栈在非栈顶陷阱以任意顺序被移除（自底向上、自顶向下、交错、或整棵嵌套外层容器子树一次性卸载）后，关闭剩余栈顶陷阱时必须按由近及远的完整快照链恢复首个仍存活且在最新有效域内可聚焦的原触发节点（若全部原触发节点不可用，则按完整快照链顺序执行邻近回退）。
     - **输入范围**：3 层及以上独立陷阱按 `t1→t2→t3`、`t2→t1→t3` 顺序移除，以及 `modal1 > dialog2 > menu3` 嵌套节点子树通过单次 `unregister_node(modal1)` 卸载。
     - **判定标准**：上述所有情形均精确归还最外层存活的 `bg_btn`，不漂移到无关首尾节点，且清理后 `FocusDiagnostics::is_clean()` 与 `@delta.Runtime::diagnostics().is_clean()` 为真。
  3. **不变量 3（闭合 DEF-03）**：单次子树卸载同时包含「当前聚焦的非漫游节点」与「一个或多个无关 `RovingGroup` 的 `active_item`」时，无关 `RovingGroup` 仅更新自身 `active_item` 与 `tab_index`，绝不劫持窗口焦点；仅当当前焦点本身正是被卸载的 `RovingGroup` 成员时，才将焦点迁至该组邻近有效项。
     - **判定标准**：`unregister_node(panel)` 后，无关 `RovingGroup` 的 `roving_active_item` 迁至其邻近项，而 `fm.focused()` 为 `None`（不劫持焦点）；卸载属于 `RovingGroup` 的当前聚焦项时仍正确迁至邻近项。
  4. **不变量 4（闭合 DEF-04）**：`FocusListBinding` 识别行自身及行任意深度子孙节点持有的焦点。
     - **输入范围**：焦点位于列表行子节点（及多层子孙节点）上，经历 `Reorder`/`Splice`(前缀增删)/同 key `SetAt`/`ReplaceAll`（存续）以及 `Splice`/`SetAt`(换 key)/`ReplaceAll`(删除)/`Clear`（真删除）。
     - **判定标准**：存续时子节点保持原聚焦态与零 blur/focus 抖动；真删除该行时触发且仅触发一次 `Blur` 与 `ListPatchFallback`，按邻近策略迁移焦点至相邻列表行（或回退父节点/焦点环），且清零诊断为真。
  5. **不变量 5（先红后绿与零退化）**：对 `DEF-01..DEF-04` 全部提供先红后绿回归证据（复现测试在修复前失败、修复后三后端全绿），`src/focus/` 全部既有 11 条测试与新增回归测试在 `native`、`js`、`wasm-gc` 三后端零警告全通过，满足 `C-3` 零越界/零禁止导入/全仓 `bash scripts/ci.sh` 全 7 步零警告通过与 `.mbti` 同步。
- **完成条件**：
  - 修复 `DEF-01..DEF-04`，在 `src/focus/focus_test.mbt` 中固化覆盖四类缺陷及同类边界的确定性回归测试；
  - 在 `docs/focus-and-text-editor/evidence/cycle-2/` 留存先红后绿证据、三后端 `C-1` 日志、边界/依赖检查与全仓 `bash scripts/ci.sh` 日志；
  - 若公开接口有变，运行 `bash scripts/update-mbti.sh` 同步 `src/focus/pkg.generated.mbti`；
  - 提交检查点，将 `M-01` 重新标为 `待审` 并写入「工作者提案」。
- **下一圈可二元判定的预期（供 `cycle 2` 验收者逐条核对）**：
  1. `DEF-01..DEF-04` 全部闭合且 `docs/focus-and-text-editor/evidence/cycle-2/` 含修复前失败、修复后通过的先红后绿证据；`./src/focus` 在 `native`、`js`、`wasm-gc` 三后端 `--deny-warn` 类型检查与全量单测（含新增回归）全部 0 警告、0 失败通过。
  2. `git diff --name-only origin/main...HEAD` 越界文件数为 `0`，`src/focus/moon.pkg` 禁止导入数为 `0`，全仓 `bash scripts/ci.sh` 退出码 `0`（含 `.mbti` 零漂移与 `.deps/*` 零污染）。
  3. 进度量 `未达成的编号要求项(down)` 由 `6` 降至 `4`（R1–R4 全部达成），里程碑 `M-01` 验收通过并转为 `已完成`。
- **预计投入**：续用同一步工作者修复并补测活动墙钟 `6–10m`，`cycle 2` 独立验收者 `4–5m`。

## 门禁

- **当前应红（修复前在 `2542e3b` 上已复现失败）**：
  - `DEF-01` 对抗用例：`FocusTrap` 激活期间弹窗改属性 / 后台 `RxList` 变更后关闭弹窗，后台 `RovingGroup` `active_item` 与 `focus_ring()` 校验失败；
  - `DEF-02` 对抗用例：3 层嵌套 `FocusTrap` 移除两外层非栈顶陷阱后关闭栈顶陷阱，恢复原 `bg_btn` 校验失败；
  - `DEF-03` 对抗用例：`unregister_node(panel)` 同时移除非漫游聚焦节点与无关 `RovingGroup` 活跃项，聚焦清空为 `None` 校验失败；
  - `DEF-04` 对抗用例：`FocusListBinding` 删除持有子节点焦点的行，迁移至邻近行校验失败。
- **完成应绿**：
  - 上述 `DEF-01..DEF-04` 全部回归测试纳入 `src/focus/focus_test.mbt` 后：
  - `moon check --deny-warn --target native ./src/focus && moon check --deny-warn --target js ./src/focus && moon check --deny-warn --target wasm-gc ./src/focus`
  - `moon test --target native ./src/focus && moon test --target js ./src/focus && moon test --target wasm-gc ./src/focus`
  - `git diff --name-only origin/main...HEAD | grep -vE '^(src/focus/|src/editor/|docs/focus-and-text-editor/|$)'`（空输出，0 条越界）
  - `grep -E '"fluxionlab/prism/(app|[^"]*_native|ffi)|"fluxionlab/headless' src/focus/moon.pkg`（空输出，0 条禁止导入）
  - `bash scripts/ci.sh`
- **不得退化**：
  - 既有 `src/focus/` 11 条单测（R1–R4）与全仓基线 `bash scripts/ci.sh` 全 7 步（含 `C11_ROUNDTRIP_PASS tests=15`、`MACOS_HOST_PASS tests=16`、`WINDOWS_STATIC_OK`、`.deps/{delta,layout,locus}` 零污染）。

## 工作者提案

- **执行步与检查点提交**：`M-01.1`（同一步续用闭合 `DEF-01..DEF-04`），代码检查点提交 `ae4f92a`（`fix(focus): close DEF-01..DEF-04 via intrinsic focusability split, trap snapshot chain, roving isolation, and list descendant focus`）。里程碑 `M-01` 已完成自查并重新标为 `待审`。
- **本步修复与同类范围**：
  1. **`DEF-01`（结构性修改 · `src/focus/manager.mbt`）**：在 `FocusManager` 中显式拆分固有可聚焦性 `is_intrinsically_focusable(node)`（存活 + `focusable` + 祖先链 `enabled && visible`）与瞬态有效域可聚焦性 `is_effectively_focusable(node)`（`is_intrinsically_focusable(node) && is_in_active_domain(node)`）。普查全部 12 处调用：将 `pick_initial_roving_active`、`find_roving_neighbor`、`sync_roving_tab_indices` 与 `reconcile_focus_after_attr_change` 全部切换至 `is_intrinsically_focusable`，同时解除 `reconcile_focus_after_attr_change` 仅对 `manage_tab_index=true` 生效的限制（涵盖 `manage_tab_index=false`），并修复 `pick_initial_roving_active` 在全禁用时误回退 `items[0]` 的边界；其余实际聚焦/陷阱恢复/方向键落点/卸载焦点回退/列表回退路径均保持 `is_effectively_focusable` 域约束。
  2. **`DEF-02`（`src/focus/manager.mbt`）**：将 `TrapEntry` 单值 `inherited_snapshot` 升级为由近及远有序数组 `inherited_snapshots : Array[TrapRestoreSnapshot]`。非栈顶陷阱摘除（含 `pop_trap`、scope cleanup 与 `remove_node_internal` 一次性卸载多层嵌套容器子树）时，将 `[entry.snapshot (if restore_on_pop), ...entry.inherited_snapshots]` 追加至紧邻上层陷阱的 `inherited_snapshots`；`find_restore_target` 按完整快照链执行三阶段恢复（① 由近及远精确 `restore_node`；② 由近及远兄弟/祖先兄弟邻近回退；③ 有效域 `focus_ring()` 同位邻近索引/首项/`None`）。覆盖 >=3 层任意移除顺序（`t1→t2→t3`、`t2→t1→t3`、单次 `unregister_node(modal1)` 及全触发节点死亡邻近链回退）。
  3. **`DEF-03`（`src/focus/manager.mbt`）**：在 `remove_node_internal` 中为每个 `RovingGroup` 独立记录 `removed_focused_idx`（仅当 `prev_focused == Some(item)` 且 `item` 在本次卸载子树中时置位），仅允许真正拥有被移除当前焦点的 `RovingGroup` 提供 `roving_fallback`（通过域约束的 `find_roving_neighbor_in_domain`），无关 `RovingGroup` 仅更新自身 `active_item` 与 `tab_index`，绝不劫持窗口焦点。
  4. **`DEF-04`（`src/focus/list_binding.mbt`）**：在 `apply_list_patches` 中将焦点归属判定由精确相等改为 `manager.is_in_subtree(fb, row_node)`，完整识别行自身及任意深度子孙节点焦点；存续补丁零失焦/获焦抖动，真删除时在移除子树前快照子孙 `Blur` 监听并抑制中间回退，批次末尾统一按邻近行（优先行自身 `is_effectively_focusable`，非聚焦行容器则降落至 `first_focusable_in_subtree`）→ 父节点 → `focus_ring()` 迁移一次焦点并触发单次 `Blur` 与 `ListPatchFallback`。
  5. **非阻塞补充观察（`src/focus/types.mbt`）**：将 `normalize_ascii_lower` 改为按 Unicode 标量 `for ch in s` 迭代，仅折叠 ASCII `'A'..'Z'`，确保非 BMP Emoji 代理对（如 `"A😀Z"` -> `"a😀z"`）绝不损坏。
  6. 运行 `bash scripts/update-mbti.sh` 同步 `src/focus/pkg.generated.mbti`（新增公开查询 `FocusManager::is_intrinsically_focusable`）。
- **先红后绿回归证据**：
  - 修复前（提交 `2542e3b` 上新增 `DEF-01..DEF-04` 回归测试）：4 条缺陷回归测试全部在目标断言失败（`Total tests: 16, passed: 12, failed: 4`, `red_exit_code=2`；证据：`docs/focus-and-text-editor/evidence/cycle-2/red_before_fix.log`）。
  - 修复后（提交 `ae4f92a`）：`./src/focus` 在 `native`、`js`、`wasm-gc` 三后端 `moon check --deny-warn` 0 警告、`moon test` 16/16 全绿（证据：`docs/focus-and-text-editor/evidence/cycle-2/c1_focus_tests_green.log`）。
- **门禁与边界核验**：
  - `C-3` 变更边界 0 越界、`src/focus/moon.pkg` 0 禁止导入（证据：`docs/focus-and-text-editor/evidence/cycle-2/c3_boundary_and_deps.log`）。
  - 全仓 `bash scripts/ci.sh` 全 7 步零警告通过（`native 52/52`、`js 49/49`、`wasm-gc 49/49`、`C11 15/15`、`macOS 16/16`、`WINDOWS_STATIC_OK`、`.deps/*` 零污染；证据：`docs/focus-and-text-editor/evidence/cycle-2/ci_full.log`）。
- **实际投入**：本次续用修复与回归活动墙钟约 `5` 分钟（对照预计 `6–10m` 略低且全部预期项完整达成）。
- **进度量本步值及来源**：建议值 `4`（`未达成的编号要求项(down)` 由 `6` 降至 `4`；R1–R4 全部闭合待 `cycle 2` 验收者复验，剩余 R5–R7 在 `M-02`、R8 远端合入在 `M-03`）。
- **下一步提案及理由**：若 `cycle 2` 验收通过并关闭 `M-01`，按圈计划进入 `M-02.1`——在 `src/editor/` 实现 UTF-16 簇安全缓冲、单/多行导航与 `preferred_x`、Shift 选区、有界可合并 Undo/Redo、剪贴板命令及双平台 IME 组合状态机（含版本锁与暂存重验）并附三后端全覆盖单测。
- **复评或换量提案**：无。
- **向主 agent 提过的问题及回答**：无。
