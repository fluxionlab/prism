# 验收记录：focus-and-text-editor（Q-03）

## 未闭合缺陷

当前未闭合阻塞缺陷：**`2` 项**（`DEF-09`、`DEF-10`；`M-02` 已由 `待审` 恢复为 `开放`，需续用同一步 `M-02.2` 工作者闭合两项阻塞缺陷并补齐先红后绿回归证据后再次交验）。

### 阻塞缺陷卡片（当前里程碑 `M-02`）

#### `DEF-09`（阻塞 · **`DEF-08` 复发** · 要求结构性修改）
- **现象**：在活跃 IME 组合态期间存在高版本 `pending_external_sync`（`expected_version >= edit_version`）时，两类依赖外部布局/屏幕坐标的复合入口在组合退出触发权威缓冲替换后，继续把组合前的陈旧布局坐标施用于新权威文本：
  1. **视图指针单击/拖拽路径（`src/editor/view.mbt#L1293-L1372`）**：用户在活跃组合态（如 `"Local"` + marked `"ime"`）且存在高版本延迟外部同步（如 `"ServerAuth"`, `99L` 或同文本 `"Localime"`, `99L`）时执行一次正常单击（`PointerInput::down` + 同点 `PointerInput::up`）。`Down` 中 `state.set_caret`/`set_selection` 已因权威同步接管而放弃定位（光标留在 `8`），但 `handle_pointer_down` 仍设置 `drag_anchor = 8` 并获取 `set_pointer_capture`（`dragging_pointer = Some(pid)`）；随后的 `PointerInput::up`（或 `Move`）继续对陈旧的 `"Localime"` 布局帧执行 `hit_test_world_point`，调用 `state.set_selection(8, 1)`，将单次点击篡改为反向选区 `{ anchor: 8, focus: 1 }`（`"erverAu"`）。同类边界还包括：在拖拽捕获进行中若外部调用 `set_text` 或 `apply_external_text` 替换了整个缓冲（`Applied`），旧 `drag_anchor` 与陈旧布局帧同样会污染新文本。
  2. **视觉行上下移动路径（`src/editor/state.mbt#L1143-L1145,L1223-L1225` → `TextEditorView::move_up` / `move_down`）**：`move_up_with_layout` 与 `move_down_with_layout` 仍调用裸 `ignore(self.unmark_text())` 而非 `finalize_composition_for_edit()`。当 2 行组合态 `"Line1\nLine2"` + `"ime"` 被高版本 1 行权威文本 `"OneLineOnly_0123456789"` 接管后，`move_up_with_layout`（及 `move_down_with_layout`）仍拿组合前的旧 `shaped_id` 查询 `caret_rect` / `hit_test_point`，把单行文本的光标误跳至旧 2 行布局残留偏移（如 `5`）。
- **证据**：`docs/focus-and-text-editor/evidence/cycle-5/verify_cycle5_adversarial.log`：
  - `ADV5-1a` 失败：`{ anchor: 8, focus: 1 } != { anchor: 8, focus: 8 }`（单击 `Down+Up` 篡改权威选区）；
  - `ADV5-1b` 失败：`true is not false`（高版本同文本 `"Localime"` `Down` 仍获取陈旧拖拽捕获）；
  - `ADV5-3` 失败：`true is not false`（`v_up.move_up()` / `v_down.move_down()` 对陈旧 `shaped_id` 执行跳转）。
- **根因机制 · 模块**：`异步竞态` · `src/editor/`（与 `DEF-08` 同一根因机制与模块，确认为复发）。
- **任务基线复现**：否（基线无 `src/editor/`）。
- **逃逸证明**：在提交 `c6e413c` 上运行工作者声称通过的全部门禁（`./src/editor` 三后端 `22/22`、`bash scripts/ci.sh` 全 7 步）均返回 0。具体漏检点：① `src/editor/view_test.mbt#L1100-L1122` 在 `Down` 后断言了 `caret_offset() == 8`，随后虽派发了 `PointerInput::up` 却**未在 `Up` 后断言 `selection()` 或 `caret_offset()`**，亦未检查 `Down` 后 `is_dragging() == false`；② `cycle 4` 对 `DEF-08` 的普查只覆盖了纯文本编辑/范围方法，遗漏了接受外部 `ShapedTextId` 的 `move_up_with_layout` / `move_down_with_layout`（它们在源码中仍调用裸 `unmark_text()`），且 `M-02.2` 新增 `TextEditorView` 指针层时未沿用 `finalize_composition_for_edit()` 门控。
- **逃逸类别**：`B 用例不足`（跨层复发，需结构性收束并扩展静态检查口径）。
- **同类普查**：全量扫描 `src/editor/*.mbt` 全部 `unmark_text` 与 `finalize_composition_for_edit` 调用点（见 `verify_cycle5_adversarial.log` 静态审计输出）：
  - 纯文本导航方法（`select_all`、`move_left/right`、`move_word_*`、`move_line_*`、`move_doc_*`、`move_up`/`move_down`）均在 `unmark_text()` 后仅读取最新的 `self.committed_text`，不携带外部坐标或 `ShapedTextId`；
  - 其余全部接受外部坐标、`TextRange` 或 `ShapedTextId` 的入口（`set_caret`、`set_selection`、`insert_text`、`set_marked_text`、`cut`、**`move_up_with_layout`**、**`move_down_with_layout`** 以及视图层 **`handle_pointer_down`/`move`/`up`**）必须 100% 受 `finalize_composition_for_edit()` 或等价权威接管判定保护，且拖拽期间若 `set_text`/`apply_external_text` 替换缓冲必须终止陈旧拖拽捕获。
- **补救（结构性修改，列入 `M-02` 完成条件）**：
  - 消除 `src/editor/` 内任何“接受外部坐标/`ShapedTextId`/跨事件拖拽状态却绕过权威同步接管判定继续施用陈旧坐标”的入口：覆盖 `move_up_with_layout`、`move_down_with_layout`、`TextEditorView` 指针按压/移动/抬起全路径（含不同文本与高版本同文本延迟同步，以及拖拽中途外部替换缓冲释放捕获）；
  - 建立机器可核查的静态约束（全部携带外部坐标或 `ShapedTextId` 的入口 0 处裸调用 `unmark_text()`）并保留针对 `DEF-09` 的先红后绿回归单测与至少 1 处负向变异验证。
- **阻塞判断与依据**：**阻塞（范围内）** — 直接违反核心目标 2、编号要求 R5/R6/R7、设计 `D-07`/`D-08` 及 Task 零残余价值判断（IME 组合退出版本锁与指针/视觉行坐标一致性），且位于本步新建/修改产品代码中（概念 8）。

#### `DEF-10`（阻塞）
- **现象**：`TextEditorView::handle_pointer_up`（`src/editor/view.mbt#L1348-L1372`）未校验 `ev.button() == @locus.MouseButton::Left`，与 `handle_pointer_down`（仅接受 `MouseButton::Left` 启动拖拽）不对称。当用户按住鼠标左键拖拽划选期间（`pointer_id = 1`），按下并释放右键或中键（同 `pointer_id = 1`）时，`handle_pointer_up` 会错误终止左键拖拽、释放指针捕获并将选区终点篡改至右键/中键释放位置。
- **证据**：`docs/focus-and-text-editor/evidence/cycle-5/verify_cycle5_adversarial.log`：`ADV5-2` 失败（`Right` 键 `Up` 后 `view.is_dragging()` 变为 `false`，期望 `true`）。
- **根因机制 · 模块**：`状态模型缺维度` · `src/editor/`。
- **任务基线复现**：否（基线无 `src/editor/`）。
- **逃逸证明**：在 `c6e413c` 上既有 `view_test.mbt#L452-L468` 仅在非拖拽状态下测试了右键按下不改选区，未覆盖左键拖拽期间收到非左键 `Up` 事件，故现有 22/22 测试全绿未能检出。
- **逃逸类别**：`B 用例不足`。
- **同类普查**：核查 `TextEditorView` 全部 4 个指针处理器（`Down`/`Move`/`Up`/`Cancel`）：`Down` 已限定 `MouseButton::Left`，`Move` 与 `Cancel` 与按键无关，`Up` 唯一缺少按键匹配判断。
- **补救（`cycle 6` 运行期复评修订为方案 A，保留 `cycle 5` 旧口径与理由）**：
  - **原 `cycle 5` 口径（已替换）**：要求左键拖拽期间同 `pointer_id` 收到非左键 `Up` 时保持 `is_dragging() == true` 且 `router.captured_node(pid) == Some(scene_root)`。
  - **替换理由**：经 `cycle 6` 独立复评直接核验只读上游 `.deps/locus/src/input/router.mbt#L867-L883`，`PointerRouter::dispatch` 对同 `pointer_id` 任一 `PointerEventKind::Up`（不区分 `button`）在 `dispatch_bubbling` 返回后无条件将 `state.captured_node` 置为 `None`，且 `PointerInput` 无 `buttons` 位掩码、`.deps/locus` 严格只读，故原口径中同 `pointer_id` 非左键 `Up` 后维持 `captured_node == Some(scene_root)` 在数学上不可达；若保留 `dragging_pointer`（方案 B）将制造 `is_dragging() == true` 与 `captured_node == None` 裂脑态。单指针多键和弦保捕获已按范围外记入账本 `OOS-01`。
  - **现行补救口径（方案 A，对齐只读上游捕获终态）**：① 左键拖拽期间（`pid`），**同 `pid` 非左键 `Down`** 及 **异 `pointer_id`（`pid2 != pid`）任意按键 `Down`/`Up`** 均不得干扰左键拖拽（`is_dragging() == true`、`router.captured_node(pid) == Some(scene_root)`、选区不变，后续左键 `Move`/`Up` 正常续拖）；② **同 `pid` 非左键 `Up`**（`Right`/`Middle`）绝不得执行命中测试或改写选区/光标（保持原左键拖出选区），同时同步清空 `dragging_pointer`（调用 `release_active_capture()`），使 `is_dragging() == false` 与上游 `router.captured_node(pid) == None` 终态严格一致，且后续普通 `Move` 不得改写选区；③ 补齐先红后绿回归测试覆盖上述全部三类分支（修复前 `c6e413c` 上同 `pid` 非左键 `Up` 篡改选区可稳定复现失败）。
- **阻塞判断与依据**：**阻塞（范围内）** — 违反核心目标 2、编号要求 R6 与设计 `D-08` 对鼠标指针捕获拖拽状态机的正确性要求，且位于本步新建产品代码中（概念 8）。

### 当前里程碑（`M-02`）已闭合缺陷卡片汇总（均已于 `35d2e07` 闭合并在 `cycle 4` 复验通过）

- **`DEF-05`（已闭合 @ `35d2e07`）**：`apply_external_text(..., record_undo=true)` 延迟重验丢失 `record_undo`（`跨边界丢字段` · `src/editor/`）。
- **`DEF-06`（已闭合 @ `35d2e07`）**：`set_marked_text` / `update_composition` 在 `\r`/`\n` 接缝劈裂 `\r\n` 簇（`状态模型缺维度` · `src/editor/`）。
- **`DEF-07`（已闭合 @ `35d2e07`，结构性修改）**：`replacement_range` 未对齐裸比较收束至单一 `is_replacement_matching_marked`（`多副本漂移` · `src/editor/`）。
- **`DEF-08`（已闭合 @ `35d2e07`，结构性修改；本圈 `DEF-09` 确认跨层复发）**：活跃组合期高版本 `pending_external_sync` 替换缓冲后旧坐标篡改新文本（`异步竞态` · `src/editor/`）。

## 根因与范围

- **本圈（`cycle 5`）干净克隆独立复验摘要**（证据：`docs/focus-and-text-editor/evidence/cycle-5/verify_cycle5_adversarial.log`）：
  - 在最后提交 `1110eed`（代码 `c6e413c`）的干净克隆 `_build/verify-cycle-5` 上复跑全部 `M-02` 门禁：`C-2`（`./src/editor` 三后端 `--deny-warn` 0 警告、`22/22` 全绿）、`M-01` 非退化（`./src/focus` 三后端 `--deny-warn` 0 警告、`16/16` 全绿）、`C-3` 本地边界与依赖检查（`OUT_OF_BOUNDS=[]`、`FORBIDDEN=[]`）、全仓 `bash scripts/ci.sh` 全 7 步零警告通过（`native 74/74`、`js 71/71`、`wasm-gc 71/71`、`C11_ROUNDTRIP_PASS tests=15`、`MACOS_HOST_PASS tests=16`、`WINDOWS_STATIC_OK`、`.deps/*` 零污染）。
  - 核查工作者偏离记录（中途误跑裸 `moon fmt` 污染 `.deps/{layout,locus}` 后按对话边界由主 agent 复原至 `ALL_DEPS_CLEAN=1`）：干净克隆复验 `.deps/*` 零污染，目的已满足；核查 `evidence/cycle-5/negative_qualification.log`：2 组针对 4K 闪烁零重测量与中途 `dispose()` 释放捕获的负向对照有效（`NEG1_EXIT=2`、`NEG2_EXIT=2`、`RESTORED_EXIT=0`）。
  - 独立对抗审查运行 6 组对抗用例（`ADV5-1a`、`ADV5-1b`、`ADV5-2`、`ADV5-3`、`ADV5-4`、`ADV5-5`）：
    - **通过（2 组）**：`ADV5-4`（`@locus.render_frame` 实际输出选区高亮/IME 下划线/光标 `DrawOp` 且清空与销毁时正确发射 `has_damage() && !has_ops()` 擦除像素）、`ADV5-5`（空字符串编辑器 4K 单微脏区闪烁与 `apply_layout_wire`、无 `OwnerScope` 独立视图手动销毁清零、嵌套滚动+2x 缩放容器内点击与拖拽精准命中）。
    - **失败（4 组，`ADVERSARIAL_EXIT=2`）**：`ADV5-1a`、`ADV5-1b`、`ADV5-3` 复现阻塞缺陷 `DEF-09`（`DEF-08` 复发）；`ADV5-2` 复现阻塞缺陷 `DEF-10`。
  - 复发核查：`DEF-09` 与 `DEF-08` 同属 `异步竞态 · src/editor/`，已查明上次普查漏掉 `move_up_with_layout`/`move_down_with_layout` 与新建 `TextEditorView` 指针层的原因，并将全包坐标/布局入口零绕过作为结构性完成条件。临时克隆 `_build/verify-cycle-5` 已彻底清理。

## 下一步要达成的结果

- **目标里程碑与步**：`M-02` / `M-02.2`（续用同一步工作者闭合 `DEF-09` 与 `DEF-10`，补齐先红后绿回归单测与结构性验证，全部通过后重新将 `M-02` 标为 `待审`）。
- **必须成立的不变量、输入范围与判定标准**：
  1. **不变量 1（`DEF-09` 结构性闭合：全包坐标/`ShapedTextId`/指针入口在组合态权威同步接管下零陈旧坐标污染，R5 / R6 / R7 / D-07 / D-08）**：
     - **输入范围**：活跃 IME 组合态期间存在高版本 `pending_external_sync`（覆盖不同文本如 `"ServerAuth"`、单行替换多行如 `"OneLineOnly_0123456789"` / `"SingleLineReplacement"`、以及高版本同文本 `"Localime"`），触发：① 完整单击（`Down` + 同点 `Up`）、`Shift+Click`、`Down` + `Move` + `Up`；② `TextEditorView::move_up` / `move_down` 与直接调用 `TextEditorState::move_up_with_layout` / `move_down_with_layout`；③ 左键拖拽捕获进行中收到 `set_text` 或 `apply_external_text`（`Applied`）替换缓冲后再收到 `Move`/`Up`。
     - **判定标准**：
       - ① 单击与 `Shift+Click` 触发权威同步接管后，不得开始陈旧拖拽捕获（`is_dragging() == false`、`captured_node == None`），且后续同点 `Up` 或 `Move` 绝不篡改权威文本与选区；
       - ② `move_up_with_layout` / `move_down_with_layout`（及视图层 `move_up` / `move_down`）在权威同步接管时返回 `false` 并保留权威文本与选区，绝不拿旧 `shaped_id` 计算跳转偏移；
       - ③ 拖拽期间若缓冲被 `set_text` 或 `apply_external_text`（`Applied`）整体替换，活跃拖拽捕获立即安全释放，后续 `Move`/`Up` 不对新缓冲施用旧 `drag_anchor`/旧布局偏移；
       - ④ `src/editor/` 内所有接受外部坐标、`TextRange` 或 `ShapedTextId` 的入口 0 处绕过权威同步接管判定调用裸 `unmark_text()`。
  2. **不变量 2（`DEF-10` 闭合 · `cycle 6` 运行期复评修订为方案 A：对齐只读上游 `PointerRouter` 单指针捕获语义且非左键 `Up` 零选区污染、零裂脑，R6 / D-08）**：
     - **口径变更说明**：替换原 `cycle 5` 中“同 `pointer_id` 非左键 `Up` 后仍保持 `is_dragging() == true` 且 `router.captured_node(pid) == Some(scene_root)`”的不可达条件（详见上方 `DEF-10` 卡片与 `focus-and-text-editor-review.md` `cycle 6` 结论及 `OOS-01`）。
     - **输入范围**：左键按下（`pointer_id = pid`）并拖拽划选出非空选区 `S` 后，分别验证三类交错事件：
       - (a) **同 `pid` 非左键 `Down`**（`MouseButton::Right`、`MouseButton::Middle`）穿插在左键 `Move` 与左键 `Up` 之间；
       - (b) **异 `pointer_id`（`pid2 != pid`）的任意 `Up` 及非左键 `Down`** 穿插在 `pid` 左键拖拽期间；
       - (c) **同 `pid` 非左键 `Up`**（`MouseButton::Right`、`MouseButton::Middle`）发生在与当前拖拽点不同的世界坐标，随后再派发普通 `Move` 与左键 `Up`。
     - **判定标准**：
       - 分支 (a) 与 (b)：`is_dragging()` 保持 `true`、`router.captured_node(pid)` 保持 `Some(scene_root)`、选区保持 `S` 不变，且后续 `pid` 的跨界左键 `Move` 与左键 `Up` 正常更新并结束选区；
       - 分支 (c)：非左键 `Up` 绝不触发命中测试或篡改选区/光标（选区严格保持 `S`），同时 `is_dragging()` 同步变为 `false` 与上游 `router.captured_node(pid) == None` 终态严格一致（零裂脑），且随后的普通 `Move` 与左键 `Up`（无新左键 `Down`）绝不改写选区 `S`。
  3. **不变量 3（先红后绿、结构性负向资格化与全套 `M-02` 门禁无退化，C-2 / C-3）**：
     - 在 `docs/focus-and-text-editor/evidence/cycle-7/`（因 `cycle 6` 为运行期复评，下一验收圈为 `cycle 7`；同步清理复评前失效草稿 `docs/focus-and-text-editor/evidence/cycle-6/red_before_fix.log`）留存：
       - 先红后绿证明（同一组 `DEF-09`、`DEF-10` 修订版回归单测在修复前代码 `c6e413c` 上全部在目标断言失败——其中 `DEF-10` 在 `c6e413c` 上因非左键 `Up` 篡改选区失败——修复后在三后端全绿）；
       - 至少 1 处针对 `DEF-09` 结构性防线的定向负向变异证据；
       - `C-2` 三后端（`native`/`js`/`wasm-gc`）`--deny-warn` 与全量单测日志、`C-3` 边界/依赖检查日志及全仓 `bash scripts/ci.sh` 日志。
     - `git diff --name-only origin/main...HEAD` 越界文件数为 `0`，`src/{focus,editor}/moon.pkg` 禁止导入数为 `0`，严禁不带路径裸跑 `moon fmt`/`moon info`（统一 `moon fmt ./src README.mbt.md` 与 `bash scripts/update-mbti.sh`），`.deps/{delta,layout,locus}` 零污染。
- **完成条件**：
  - 在 `src/editor/` 闭合 `DEF-09`（结构性收束）与 `DEF-10`（方案 A）并固化回归单测；
  - 留存先红后绿、负向变异与门禁证据于 `docs/focus-and-text-editor/evidence/cycle-7/`（并清理复评前失效的 `evidence/cycle-6/red_before_fix.log`）；
  - 同步 `.mbti`（若有接口变化）并运行 `M-02` 全套验收命令（`C-2` 三后端 + `C-3` 边界/依赖 + 全仓 `bash scripts/ci.sh`）全绿；
  - 在设计文档重新将 `M-02` 标为 `待审`，提交检查点并在本文件末尾更新「工作者提案」。
- **下一圈可二元判定的预期（供 `cycle 7` 验收者逐条核对）**：
  1. `DEF-09`（含 `ADV5-1a`/`ADV5-1b`/`ADV5-3` 与拖拽中途外部替换缓冲释放捕获）与 `DEF-10`（按 `cycle 6` 方案 A 口径覆盖同 `pid` 非左键 `Down`、异 `pid` `Down`/`Up` 及同 `pid` 非左键 `Up` 零选区污染且 `is_dragging()==false` 零裂脑）全部闭合，且 `evidence/cycle-7/` 留存修复前目标断言失败、修复后通过的先红后绿及负向变异证据；`./src/editor` 三后端 `--deny-warn` 与全量单测 0 警告 0 失败通过。
  2. `git diff --name-only origin/main...HEAD` 越界文件数为 `0`，`src/{focus,editor}/moon.pkg` 禁止导入数为 `0`，全仓 `bash scripts/ci.sh` 退出码 `0`（含 `.mbti` 零漂移、`.deps/*` 零污染及 `M-01` 零退化）。
  3. 进度量 `未达成的编号要求项(down)` 由 `3` 降至 `1`（R6 与 R7 全部达成），风险 `R-02` 退休（`risks: 2/3`），里程碑 `M-02` 验收通过转为 `已完成`（`milestones: 2/3`）。
- **预计投入**：续用同一步工作者剩余收尾 `4–6m`，`cycle 7` 独立验收者 `4–5m`。

## 门禁

- **当前应红**：
  - `DEF-09`（`ADV5-1a`/`ADV5-1b` 视图单击/拖拽、`ADV5-3` `move_up_with_layout`/`move_down_with_layout` 在高版本延迟外部同步接管时施用陈旧坐标，以及拖拽中途外部替换缓冲）与 `DEF-10`（`cycle 6` 方案 A：在 `c6e413c` 上左键拖拽期间派发同 `pid` 非左键 `Up` 至另一坐标会篡改选区）在 `c6e413c` 上可稳定复现目标断言失败。
- **完成应绿**：
  - `moon check --deny-warn --target native ./src/editor && moon check --deny-warn --target js ./src/editor && moon check --deny-warn --target wasm-gc ./src/editor`
  - `moon test --target native ./src/editor && moon test --target js ./src/editor && moon test --target wasm-gc ./src/editor`
  - `git diff --name-only origin/main...HEAD | grep -vE '^(src/focus/|src/editor/|docs/focus-and-text-editor/|$)'`（空输出，0 条越界）
  - `grep -E '"fluxionlab/prism/(app|[^"]*_native|ffi)|"fluxionlab/headless' src/focus/moon.pkg src/editor/moon.pkg`（空输出，0 条禁止导入）
  - `bash scripts/ci.sh`
- **不得退化**：
  - 已完成里程碑 `M-01`（`./src/focus` 三后端 `--deny-warn` 与 16/16 单测）、`./src/editor` 既有 22/22 单测（含 4K 光标闪烁单微脏区零重测量、`R-02` 嵌套滚动与 `RxList` 重排组合回归及 `DEF-05..DEF-08` 回归）以及全仓 `bash scripts/ci.sh` 全 7 步（含 `C11_ROUNDTRIP_PASS tests=15`、`MACOS_HOST_PASS tests=16`、`WINDOWS_STATIC_OK`、`.deps/{delta,layout,locus}` 零污染）。

## 工作者提案

- **本步续用完成内容**（代码检查点提交：`46d5d11`）：
  1. **闭合 `DEF-09`（`DEF-08` 跨层复发 · 结构性收束）**：
     - **`src/editor/state.mbt`（视觉行导航路径）**：将 `TextEditorState::move_up_with_layout` 与 `TextEditorState::move_down_with_layout` 全部由裸 `unmark_text()` 改为统一调用 `if self.finalize_composition_for_edit() { return false }`，当高版本延迟外部同步接管缓冲时立即中止而不拿旧 `shaped_id` 查询跳转偏移。
     - **`src/editor/view.mbt`（视图指针点击/拖拽与外部缓冲替换路径）**：
       - 在 `handle_pointer_down` 中于命中测试与 `set_pointer_capture` 之前统一经单一入口 `if self.state.finalize_composition_for_edit()` 门控：若高版本延迟同步接管（不同文本或高版本同文本），仅同步布局/视觉并直接返回，绝不建立陈旧 `drag_anchor` 或启动拖拽捕获（`is_dragging() == false`、`captured_node == None`），后续同点 `Up`/`Move` 零篡改。
       - 新增 `drag_edit_version : Int64` 与 `is_drag_state_stale()` 防线：`set_text` 与 `apply_external_text`（`Applied`）在拖拽期间立即调用 `release_active_capture()` 释放捕获；即使调用方绕过 `TextEditorView` 直接调用 `view.state().set_text(...)` 替换缓冲，`handle_pointer_move` 与 `handle_pointer_up` 亦会立即检测 `is_drag_state_stale()` 并释放捕获、拒绝把陈旧坐标施用于新文本。
     - **同类普查与静态约束**：全量审计 `src/editor/state.mbt` 与 `src/editor/view.mbt` 全部 `unmark_text` / `finalize_composition_for_edit` 调用点（`evidence/cycle-7/negative_mutation.log`）：全部接受外部坐标、`TextRange` 或 `ShapedTextId` 的入口（`set_caret`、`set_selection`、`insert_text`、`set_marked_text`、`cut`、`delete_*`、`insert_newline`、`paste`、`move_up_with_layout`、`move_down_with_layout`、`handle_pointer_down`）均 `100%` 受 `finalize_composition_for_edit()` 保护，0 处裸调用 `unmark_text()`；仅剩的纯文本相对导航方法（`select_all`、`move_left/right/word/line/doc/up/down`）不携带任何外部坐标或 `ShapedTextId`，只在 `unmark_text()` 后读取最新 `committed_text`。
  2. **闭合 `DEF-10`（按 `cycle 6` 独立复评裁定方案 A）**：
     - 在 `src/editor/view.mbt` 的 `handle_pointer_up` 中校验 `ev.button() == @locus.MouseButton::Left`：左键拖拽（`pid`）期间，同 `pid` 非左键 `Down` 与异 `pointer_id`（`pid2 != pid`）任意 `Down`/`Up` 均不干扰拖拽与捕获；同 `pid` 非左键 `Up`（`Right`/`Middle`）绝不执行命中测试或改写选区，同时调用 `release_active_capture()` 同步清零 `dragging_pointer`，使 `is_dragging() == false` 与只读上游 `@locus.PointerRouter`（`router.mbt#L880-L883`）`captured_node(pid) == None` 终态严格一致（零裂脑）。
  3. **固化先红后绿回归单测与证据（`src/editor/view_test.mbt` 新增 4 组测试，包内共 `26/26`）**：
     - 清理复评前失效草稿 `docs/focus-and-text-editor/evidence/cycle-6/`，全部新证据落盘至 `docs/focus-and-text-editor/evidence/cycle-7/`。
     - 同一组 `DEF-09a`、`DEF-09b`、`DEF-09c`、`DEF-10 (Scheme A)` 回归测试在修复前代码 `c6e413c` 上 `4/4` 在目标断言稳定失败（`22/26`, `RED_BEFORE_FIX_EXIT=2`），在修复后代码 `46d5d11` 上三后端 `26/26` 全绿（`evidence/cycle-7/red_before_fix.log`、`c2_editor_tests.log`）。
     - 2 组针对 `DEF-09` 结构性防线的定向负向变异（恢复 `move_up_with_layout` 裸 `unmark_text()` 与移除 `handle_pointer_down` 的 `finalize_composition_for_edit()` 门控）均稳定触发对应回归测试失败（`MUT1_DEF09_STATE_EXIT=2`、`MUT2_DEF09_VIEW_EXIT=2`），还原后 `26/26` 通过（`evidence/cycle-7/negative_mutation.log`）。
- **实际投入**：本轮续用总计约 `8` 分钟（其中 `cycle 6` 复评答复后收尾约 `4` 分钟，在预计 `4–6m` 区间内）。
- **对照预期的完成情况**：
  1. **预期 1（`DEF-09`/`DEF-10` 闭合、先红后绿、负向变异与 `C-2` 三后端）**：自查全部满足 — `DEF-09a/09b/09c` 与 `DEF-10 (Scheme A)` 修复前 `4/4` 目标断言失败、修复后 `./src/editor` 三后端 `--deny-warn` 0 警告且 `26/26` 全绿，2 组 `DEF-09` 负向变异均精准失败（`evidence/cycle-7/{red_before_fix,negative_mutation,c2_editor_tests}.log`）。
  2. **预期 2（`C-3` 强隔离边界、零禁止导入与全仓 `bash scripts/ci.sh`）**：自查全部满足 — `OUT_OF_BOUNDS=[]`、`FORBIDDEN=[]`（`evidence/cycle-7/c3_boundary_and_deps.log`），`.mbti` 零漂移，`bash scripts/ci.sh` 全 7 步零警告通过（`native 78/78`、`js 75/75`、`wasm-gc 75/75`、`C11_ROUNDTRIP_PASS tests=15`、`MACOS_HOST_PASS tests=16`、`WINDOWS_STATIC_OK`、`.deps/*` 零污染，`M-01` `16/16` 零退化；`evidence/cycle-7/ci_full.log`）。
  3. **预期 3（里程碑与进度量）**：已在设计文档重新将 `M-02` 标为 `待审`，交由 `cycle 7` 独立验收者复验并决定是否退休 `R-02`、将 `M-02` 标为 `已完成` 及推进进度量至 `1`。
- **进度量本步自测值及来源**：`1`（R1–R7 本地三后端全绿，仅剩 `M-03` 远端 PR+CI 合入 `origin/main`；来源：`evidence/cycle-7/{red_before_fix,negative_mutation,c2_editor_tests,c3_boundary_and_deps,ci_full}.log`；正式值由 `cycle 7` 独立验收者独立判定）。
- **下一步提案及理由**：建议 `cycle 7` 独立验收者验收 `M-02` 通过后，推进至 `M-03` / `M-03.1`（合入最新 `origin/main`、通过本地 `bash scripts/ci.sh`、建 PR 获 `ubuntu-latest`/`macos-latest`/`windows-latest` 三平台矩阵全绿后 `gh pr merge focus-and-text-editor --merge`）。
- **复评或换量提案**：无（`cycle 6` 已完成上游契约边界裁定与 `C=9` 估算校准）。
- **向主 agent 提过的问题及得到的回答**：
  - **问题**：落实 `DEF-10` 时核实只读上游 `.deps/locus/src/input/router.mbt#L867-L883` 在任意 `PointerEventKind::Up` 后无条件清空 `captured_node`，与原 `cycle 5` 不变量 2（要求同 `pid` 非左键 `Up` 后维持 `captured_node == Some(scene_root)`）冲突，请示口径。
  - **回答**：主 agent 提请 `cycle 6` 独立评审（运行期复评），裁定采纳**方案 A**（同步修订设计 `D-08`、验收记录不变量 2、记入 `OOS-01` 并修正估算 `C=9`），指示按方案 A 闭合 `DEF-10` 并将证据落盘至 `docs/focus-and-text-editor/evidence/cycle-7/`。
- **证据位置**：
  - 代码检查点提交：`46d5d11`
  - 证据目录：`docs/focus-and-text-editor/evidence/cycle-7/red_before_fix.log`、`negative_mutation.log`、`c2_editor_tests.log`、`c3_boundary_and_deps.log`、`ci_full.log`
