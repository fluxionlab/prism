```text
status: 已完成
design-round: 0/3
cycle: 8/9
current-milestone: M-03
milestones: 3/3
risks: 3/3
progress: 未达成的编号要求项(down): 8, 6, 4, 4, 3, 3, 1, 0
reentries: 0
next-step: 无（全部里程碑与终态核验已通过，待主 agent 终态总结、同步文档并启动队列接力）
```

# 设计文档：focus-and-text-editor（Q-03）

## 1. 背景与基线

本任务实现队列 `/Users/draco/Work/fluxionlab/prism/main/docs/prism/prism.md` 的 **Q-03（`focus-and-text-editor`）**，在隔离 worktree `/Users/draco/Work/fluxionlab/prism/focus-and-text-editor`（分支 `focus-and-text-editor`）中建成纯同构的桌面窗口级键盘焦点与快捷键路由内核（`src/focus/`）以及 UTF-16 自绘文本编辑与原生 IME 组合输入内核（`src/editor/`），并与并行推进的 `Q-04`（`src/virtual/`、`src/widgets/`）保持零改动面重叠。

已核实的任务起始基线（证据：`docs/focus-and-text-editor/evidence/d0/upstream_slice.log`、`baseline_ci.log`、`boundary_check.log`）：
- **Git 基线**：
  - 当前分支 HEAD：`dbe103248517fe1497b1345f3850d5356d5c57eb`（`focus-and-text-editor`）
  - 远端 `origin/main`：`a70dbb5f0f531c208302e108c7e26e557391d231`（仅超前 1 条队列调度提交标记 Q-04 `修复中`）；`git merge-base origin/main HEAD` 为 `dbe103248517fe1497b1345f3850d5356d5c57eb`；工作树干净，分支引入越界文件数 `0`。
  - 只读上游提交（等价于 `.github/workflows/ci.yml` 固定验证树）：`fluxionlab/delta` `77b41bbb`、`fluxionlab/layout` `c36d709d`、`fluxionlab/locus` `bb7d9189`。
- **工具链与门禁基线**：
  - MoonBit `moon 0.1.20261207 (454d7df 2026-12-07)`、Node `v26.13.0`、`macOS arm64`。
  - 基线 `bash scripts/ci.sh` 全 7 步零警告通过（冷启动 `12.8s`，热缓存 `4.28s`）：`native 36/36`、`js 33/33`、`wasm-gc 33/33`、`C11_ROUNDTRIP_PASS tests=15`、`MACOS_HOST_PASS tests=16`、`WINDOWS_STATIC_OK`、`.deps/*` 零污染。
  - 上游接缝回归 `src/upstream_contract_test.mbt` 三后端 `8/8` 全绿（`native 66ms`、`js 98ms`、`wasm-gc 71ms`），已验证 `LayoutEngine::caret_rect` + `SceneGraph::local_to_world_rect` 随 `W_children` 平移、4K 双角微脏区、父作用域 `DISPOSING` 拦截及 `RxList` + `try_create_child_scope` 行为。

## 2. 目标与完成定义

| Task 条目 | 承重关系 | 确立方式 | 目标里程碑 |
|---|---|---|---|
| 核心目标 1（`src/focus/` 焦点环、陷阱、漫游、平台快捷键与列表保焦） | — | 验收契约 `C-1`（三后端全量测试 + `FocusDiagnostics`/`@delta` `is_clean()`） | `M-01` |
| 核心目标 2（`src/editor/` UTF-16 缓冲、场景图自绘编辑、4K 光标微脏区与 IME 状态机） | — | 验收契约 `C-2`（三后端全量测试 + 4K 微脏区/`text_measure_calls==0` + 全层 `is_strictly_clean()`） | `M-02` |
| 核心目标 3（并行 worktree 强隔离与三平台 CI 合入 `origin/main`） | — | 验收契约 `C-3`（变更边界检查 + 依赖方向检查 + `bash scripts/ci.sh` + PR & 三平台 CI） | `M-03` |
| R1：可聚焦节点注册、`OwnerScope` 自动摘除与 `DISPOSING` 拦截 | 承重：核心目标 1 | `C-1` 单元测试断言注册/自动注销/父作用域 `DISPOSING` 拒绝与诊断归零 | `M-01` |
| R2：`Tab`/`Shift+Tab` 焦点环、多层嵌套 `FocusTrap` 回退与方向键漫游 | 承重：核心目标 1 | `C-1` 单元测试覆盖循环顺序、多层陷阱弹栈与原节点销毁后邻近回退、Roving Focus | `M-01` |
| R3：平台敏感快捷键（macOS `Cmd` vs Windows `Ctrl`）与祖先冒泡/`stop_propagation` | 承重：核心目标 1 | `C-1` 单元测试覆盖双平台修饰键匹配、优先级及 `stop_propagation`/`stop_immediate_propagation` | `M-01` |
| R4：动态 `RxList` `Reorder`/`Splice`/`SetAt`/`ReplaceAll`/`Clear` 存续焦点零丢失 | 承重：核心目标 1 | `C-1` 单元测试覆盖全部 `ListPatch` 变体、零失焦抖动与真删除邻近迁移 | `M-01` |
| R5：UTF-16 簇安全文本缓冲、多行导航/`preferred_x`、Shift 选区、Undo/Redo、剪贴板 | 承重：核心目标 2 | `C-2` 单元测试覆盖 Emoji 代理对与 `\r\n` 不劈裂、多行移动、有界合并 Undo/Redo、Cut/Copy/Paste | `M-02` |
| R6：`@layout` + `@locus` 自绘编辑器、跨界拖拽捕获、4K 光标微脏区与严格清零 | 承重：核心目标 2 | `C-2` 单元测试验证 `hit_test_point`/`selection_rects` 拖拽捕获与卸载自愈、4K 闪烁 1 个微脏区且 `text_measure_calls == 0`、`is_strictly_clean()` | `M-02` |
| R7：macOS `NSTextInputClient` / Windows `TSF`/`IMM32` 语义 IME 状态机与嵌套滚动坐标 | 承重：核心目标 2 | `C-2` 单元测试验证组合下划线与子选区、版本锁阻断外部回写、组合期 `RxList` 重排不吞词不断词、提交/取消重验与 `local_to_world_rect` 随 `W_children` 平移 | `M-02` |
| R8：强隔离边界、单向无环依赖、`.mbti` 同步与三平台 PR+CI 合入 | 承重：核心目标 3 | `C-3` 变更集/导入检查、`bash scripts/ci.sh` 及 `origin/main` 干净克隆与三平台 CI 日志核验 | `M-01..M-03` |

**完成定义**：全部核心目标验收契约（`C-1..C-3`）通过、全部风险（`R-01..R-03`）`已退休`、全部里程碑（`M-01..M-03`）`已完成`、残余为 `0`。

## 3. 决定登记

### D-01：单向无环包依赖与并行强隔离边界
- **结论**：新建且仅新建两个纯同构子包 `src/focus/`（`fluxionlab/prism/focus`）与 `src/editor/`（`fluxionlab/prism/editor`）。`src/focus/moon.pkg` 仅依赖 `fluxionlab/delta` 与 `fluxionlab/locus`；`src/editor/moon.pkg` 仅依赖 `fluxionlab/delta`、`fluxionlab/layout`、`fluxionlab/locus` 与 `fluxionlab/prism/focus`。两者均严禁导入 `fluxionlab/prism/app`、`src/*_native` 或 `fluxionlab/headless`，全任务严禁改动 `src/focus/`、`src/editor/`、`docs/focus-and-text-editor/` 以外的任何仓库文件。
- **理由**：保证与并行 worktree `Q-04`（`src/virtual/`、`src/widgets/`）合入 `main` 零代码冲突，同时确保 `Q-05` 中 `src/app/` 能单向无环聚合 `wire`、`focus`、`editor`、`virtual`、`widgets`。
- **证据位置**：`docs/focus-and-text-editor/evidence/d0/boundary_check.log`、`src/app/moon.pkg`。
- **被否替代方案**：在 `src/wire/` 新增键盘/IME 线协议或在 `src/app/` 直接集成编辑控件（违反 Q-03 强隔离边界且会导致与 Q-04 并发冲突，且原生桥接明确归属 Q-05）。
- **错了的返工后果**：引入包依赖环或产生跨任务合入冲突，导致 `M-03` PR 合入受阻。

### D-02：`src/focus/` 代数安全句柄与无环 `OwnerScope` 生命周期管理
- **结论**：模仿 `.deps/locus/src/input/router.mbt#L214-L258` 的无环模式：`FocusManager` 仅持有 `@delta.Runtime` 与子作用域的 `@delta.ScopeId?`，绝不强持有 `@delta.OwnerScope`；节点句柄 `FocusId`、陷阱句柄 `TrapId`、漫游组句柄 `RovingGroupId`、监听器/快捷键/列表绑定句柄均采用代数安全结构（槽位释放递增代数，拒绝陈旧句柄 ABA 操作）。所有挂靠外部 `OwnerScope` 的注册入口统一通过 `rt.try_create_child_scope(owner~)` 创建子作用域并挂接幂等 `on_cleanup`；当 `owner` 已销毁或处于 `DISPOSING` 返回 `None` 时，立即返回无效句柄且零状态分配。暴露 `FocusDiagnostics` 与 `is_clean()`。
- **理由**：避免 Perceus 引用计数环路泄漏，同时满足父作用域 `DISPOSING` 期间兄弟回调注册被严格拦截。
- **证据位置**：`.deps/locus/src/input/router.mbt#L214-L258`、`src/upstream_contract_test.mbt#L345-L373`。
- **被否替代方案**：仅用 `scope.is_alive()` 检查后直接注册，或在 `FocusManager` 中保存 `OwnerScope` 对象（前者在 `DISPOSING` 期误分配，后者制造强引用环）。
- **错了的返工后果**：作用域销毁后 `@delta.Runtime::diagnostics().is_clean()` 或 `FocusDiagnostics::is_clean()` 失败。

### D-03：`FocusRing` 排序、多层嵌套 `FocusTrap` 回退与 `RovingGroup` 语义
- **结论**：
  - **焦点环（`FocusRing`）**：在当前有效域（存在活跃陷阱时为栈顶活跃陷阱的 `container` 子树，否则为整棵逻辑树）内收集满足 `alive && focusable && enabled && visible`（且祖先链均 `enabled && visible`）且 `tab_index >= 0` 的节点；排序规则为 `tab_index > 0` 按值升序、相同按逻辑树前序 DFS 序，`tab_index == 0` 排在其后按逻辑树前序 DFS 序；`tab_index < 0` 可程序/点击/漫游聚焦但不参与 `Tab`/`Shift+Tab` 环。
  - **多层嵌套 `FocusTrap` 栈**：`push_trap(container, initial_focus?, restore_on_pop?, scope?)` 记录入栈前的焦点快照（`restore_node`、原 `parent` 链与兄弟邻近定位信息），并立即将焦点迁入陷阱子树（优先 `initial_focus`，否则陷阱内首个有效焦点环节点，否则 `None`）。支持栈顶弹栈与非栈顶陷阱中途销毁摘除；栈顶陷阱弹栈且 `restore_on_pop` 为真时，若原 `restore_node` 仍存活且在新的有效域内可聚焦则归还之，否则按确定性邻近回退顺序查找有效节点（原父节点剩余兄弟后继→前驱→逐级祖先邻近兄弟→新有效域焦点环同位邻近索引→首项→`None`）。
  - **方向键漫游（`RovingGroup`）**：支持 `Horizontal`、`Vertical`、`Grid(columns)`、`wrap: Bool` 与 `Home`/`End`；记录组内 `active_item: FocusId?` 并在焦点进入/方向键移动时更新，当前 `active_item` 被卸载时自动迁至邻近有效项。
- **理由**：完整满足桌面弹窗/子菜单嵌套陷阱、工具栏/列表单次 Tab 进出与节点中途销毁不丢焦/不崩的确定性预期。
- **证据位置**：Q-03 正文与编号要求 R2。
- **被否替代方案**：仅维护单层 `active_trap: FocusId?` 或原触发节点销毁后直接置焦点为 `None`（无法支持菜单嵌套模态弹窗，且不满足 R2 邻近安全回退要求）。
- **错了的返工后果**：多层陷阱或动态卸载测试失败，需要重写陷阱栈与回退算法。

### D-04：平台敏感快捷键优先级与键盘事件冒泡协议
- **结论**：定义同构键盘类型 `PlatformKind (MacOS | Windows)`、`KeyCode`（规范化大小写字符与导航/功能键）、`ShortcutModifiers { primary, ctrl, meta, alt, shift }`（`primary` 在 `MacOS` 映射为 `meta=true && ctrl=false`，在 `Windows` 映射为 `ctrl=true && meta=false`，并支持显式修饰键精确匹配）、`KeyEvent` 与 `KeyEventContext`（提供 `stop_propagation()`、`stop_immediate_propagation()`、`prevent_default()`）。快捷键支持 `ShortcutScope (Node(FocusId) | Trap(TrapId) | Global)` 与 `priority: Int32`；分派顺序固定为：① 当前有效域（受栈顶 `FocusTrap` 截断，背景节点快捷键不触发）内按 `(priority 降序, 作用域深度/特异性降序)` 匹配快捷键；② 若未被快捷键消费且未阻止默认冒泡，则将按键事件发往当前焦点节点并沿有效域祖先链冒泡，逐层严格尊重 `stop_immediate_propagation()` 与 `stop_propagation()`；③ 若仍未消费且未 `prevent_default()`，交由内置默认键盘路由执行 `Tab`/`Shift+Tab` 与 `RovingGroup` 方向键漫游。
- **理由**：统一抽象 macOS `Cmd` 与 Windows `Ctrl` 惯例，同时让节点局部快捷键、弹窗局部快捷键（如 `Escape` 关闭陷阱）与全局快捷键在冒泡与优先级上确定无歧义。
- **证据位置**：Q-03 正文与编号要求 R3。
- **被否替代方案**：将 `Cmd` 与 `Ctrl` 硬编码为同一修饰位（无法区分 macOS 下 `Ctrl+A` 与 `Cmd+A`），或快捷键无视 `FocusTrap` 误触背景节点快捷键。
- **错了的返工后果**：双平台快捷键语义冲突或模态弹窗期间误触发背景快捷键。

### D-05：`RxList` 全量 `ListPatch` 消费与同 key 焦点身份零丢失
- **结论**：在 `src/focus/` 提供 `FocusListBinding[T, K]`，消费 `@delta.RxList[T]` 的 `on_change(scheduler~)` 全量五种 `ListPatch`（`Reorder`、`Splice`、`SetAt`、`ReplaceAll`、`Clear`），按唯一业务 key `K`（要求 `Eq + Hash`）维护 `key -> FocusId` 与当前有序项列表，并自动同步父节点逻辑子节点序与关联 `RovingGroup`（如有）：
  - `Reorder(info)`：直接对内部项数组执行 `info.apply_to_array(...)` 并更新父节点子节点序，**绝不销毁或重建 `FocusId`**，不触发失焦/获焦回调；
  - `Splice` / `SetAt` / `ReplaceAll` / `Clear`：先按业务 key 计算存续集与真删除集，存续 key 原位复用原 `FocusId`（焦点身份与聚焦态 100% 保持）；仅为真新增 key 分配新 `FocusId`；对真删除 key 注销节点，若被删除项正持有焦点则在整个 patch 批次结束后统一按邻近索引迁移焦点（优先原索引处剩余项，否则前一项，否则回退父节点/焦点环）。
- **理由**：精确匹配 `@delta` 的 `ReorderInfo` 契约与桌面虚拟列表/可排序表格对焦点与 IME 连续性的刚性要求。
- **证据位置**：`.deps/delta/src/patch/pkg.generated.mbti#L15-L21,L100-L125`、`src/upstream_contract_test.mbt#L376-L430`。
- **被否替代方案**：将 `Reorder` 或 `ReplaceAll` 退化为全清重建（导致焦点丢失、触发虚假 blur/focus 且破坏正在进行的 IME 组合态）。
- **错了的返工后果**：R4 焦点保持与 R7 组合期列表重排不吞词不断词双双失败。

### D-06：`src/editor/` UTF-16 簇安全内核、多行导航、有界 Undo/Redo 与剪贴板命令
- **结论**：
  - 统一实现纯函数 UTF-16 簇边界模块（与 `.deps/layout/src/text/virtual_measurer.mbt#L96-L195` 对齐）：合法代理对（`0xD800..0xDBFF` + `0xDC00..0xDFFF`）与 `\r\n` 均视为不可劈裂的 2-unit 簇；所有 `Int32` 偏移入口统一经 `snap_down` / `snap_up` 钳制对齐。
  - `TextEditorState` 维护 `committed_text`、方向性 `TextSelection { anchor, focus }`、`preferred_x: Double?`、`single_line: Bool` 与有界 `UndoStack`（默认 `max_history = 256`，支持相邻同向单字符键入/退格合并，遇到空白/换行/光标移动/粘贴/IME 提交/显式 `break_undo_group` 分组，超界淘汰最旧条目；IME 组合中间过程不入主撤销栈，仅最终提交入一条原子记录）。
  - 光标移动支持左/右字符簇、左/右词边界（区分 ASCII 字母数字、CJK 字符、标点与空白）、行首/行尾、文档首/尾、上下行（有 `@layout.TextLayoutQuery` 时依据 `caret_rect` 与 `hit_test_point` 维持精确视觉 `preferred_x`；无布局查询的纯数据模式下提供逻辑行偏移回退），全部支持 `extend_selection: Bool`（`Shift`）。
  - 剪贴板提供纯数据命令 `copy() -> String?`、`cut() -> String?`、`paste(String) -> Bool`。
- **理由**：确保纯数据编辑逻辑在无图形上下文时 100% 可独立单测，并在接入 `@layout` 时无缝支持软换行视觉上下行导航。
- **证据位置**：`.deps/layout/src/text/virtual_measurer.mbt#L96-L195,L482-L520`。
- **被否替代方案**：按 UTF-8 字节或裸 code-unit `offset ± 1` 移动（必然劈裂 Emoji 代理对与 `\r\n`，导致渲染乱码或越界）。
- **错了的返工后果**：违反零容忍约束（代理对/CRLF 劈裂），且与 CoreText/DirectWrite UTF-16 索引错位。

### D-07：双平台兼容 IME 组合状态机与外部回写版本锁
- **结论**：`TextEditorState` 内置完整 `CompositionState`（`replace_start`、`original_replaced_text`、`marked_text`、`sub_selection_start`、`sub_selection_end`）与单调递增 `edit_version: Int64`：
  - `set_marked_text(marked, sub_sel_start, sub_sel_end, replacement_range?)`（macOS `NSTextInputClient` 语义）与 `update_composition(marked, cursor_pos)`（Windows `WM_IME_COMPOSITION` `GCS_COMPSTR` + `GCS_CURSORPOS` 语义）：进入或更新组合态，支持替换当前选区或显式 `replacement_range` 并保留 `original_replaced_text` 供取消还原；所有子选区偏移严格按 UTF-16 簇边界对齐。
  - `insert_text(text, replacement_range?)` / `commit_composition(text?)`：提交最终文本替换组合区，推进 `edit_version += 1`，写入一条原子 Undo 记录，并清空组合态。
  - `unmark_text()`：遵循 Apple `NSTextInputClient` 语义，将当前 `marked_text` 确认为正式提交文本（推进 `edit_version += 1`、记入原子 Undo、清除组合标记）。
  - `cancel_composition()`：撤销当前组合并无损恢复 `original_replaced_text` 与原选区，清除组合标记（不污染 Undo 栈）。
  - **外部响应式回写版本锁**：外部信号调用 `apply_external_text(text, expected_version)` 时：① `expected_version < edit_version` 判陈旧直接忽略（`IgnoredStale`）；② 若当前 `has_marked_text()` 为真，**绝不修改组合串或提交文本**，仅把最新非陈旧外部值写入 `pending_external_sync` 返回 `DeferredDuringComposition`；③ 组合结束时重验 `pending_external_sync`——若是 `commit_composition`/`insert_text`/`unmark_text`（已推进新 `edit_version`），则组合期暂存的旧版快照因 `pending.version < edit_version` 自动失效丢弃（不吞新提交的词）；若是 `cancel_composition` 且 `pending.version >= edit_version`，则安全应用暂存外部更新并推进版本号。
  - 查询方法完整对齐 `NSTextInputClient`：`display_text()`、`has_marked_text()`、`marked_range()`、`selected_range()`、`attributed_substring(start, end)`。
- **理由**：同时精准匹配 macOS 与 Windows 输入法语义差异（尤其是 `unmarkText` 确认 vs `cancel_composition` 撤销），并以版本号锁彻底消除异步响应式信号覆盖拼音/吞词竞态。
- **证据位置**：`docs/desktop-architecture-overview.md#L118-L121`、Q-03 正文与编号要求 R7。
- **被否替代方案**：组合期间直接把拼音写入外部 `Atom[String]`（导致外部派生逻辑误消费未提交拼音，且外部回写触发重设选区打断输入法）。
- **错了的返工后果**：违反零容忍约束（IME 组合串被外部回写覆盖或重排吞词断词）。

### D-08：`@layout` + `@locus` 保留场景图视图控制器、4K 独立光标节点与嵌套滚动世界坐标
- **结论**：`TextEditorView` 绑定外部 `@layout.LayoutEngine`、`@locus.SceneGraph`、`@locus.PointerRouter` 与 `@delta.OwnerScope`（遵循 `try_create_child_scope` + `ScopeId` 无环清理，不强持有 `OwnerScope`）：
  - **分层场景拓扑**：
    - `layout_box`（编辑框容器，`user_tag = scene_root.to_u64()`）→ 子节点 `layout_text`（文本节点，`user_tag = scene_text.to_u64()`）。
    - `scene_root` → `scene_selection_layer`（按需复用/显隐选区高亮 `BoxVisual` 子节点）+ `scene_text`（`TextRunVisual`，承接 `layout_text` 的 `ShapedTextId`）+ `scene_ime_underline_layer`（按 `layout.selection_rects(layout_text, marked_start, marked_end, query)` 在组合区间行底生成下划线与子选区加粗下划线 `BoxVisual` 节点）+ **`scene_caret`（独立 `2px` 宽 `BoxVisual` 光标节点，不绑定任何布局节点）**。
  - **4K 光标闪烁微脏区保证**：`set_caret_visible(Bool)` / `toggle_caret_blink()` **只**调用 `scene.set_visible(self.scene_caret, visible)`，零布局标脏、零 `set_text`，确保 4K（`3840x2160`）视口下闪烁仅输出单个微脏矩形（面积 `< 1000 px²`）且 `text_measure_calls == 0`。
  - **鼠标点击与跨界拖拽划选**：通过 `router.on(scene_root, Down/Move/Up/Cancel, scope~)` 接入指针路由：`Down` 仅响应 `MouseButton::Left`，使用 `scene.world_to_local_point(scene_text, world_pos)` + `layout.hit_test_point(layout_text, local_pt, query)` 定位并调用 `router.set_pointer_capture(pointer_id, scene_root)`；`Move` 在捕获态下跨出边界乃至负坐标持续更新选区；`Up`/`Cancel`/`dispose()` 可靠调用 `router.release_pointer_capture(pointer_id)`。**只读上游 `@locus.PointerRouter` 单指针捕获边界（`cycle 6` 运行期复评明确）**：左键拖拽期间，同 `pointer_id` 的非左键 `Down` 及异 `pointer_id` 的任意 `Down`/`Up` 不得干扰活跃左键拖拽、捕获或选区；对同 `pointer_id` 的非左键 `Up`，因只读上游 `.deps/locus/src/input/router.mbt#L867-L883` 在任意 `PointerEventKind::Up` 后无条件清空 `state.captured_node`（单指针无 `buttons` 位掩码模型），`TextEditorView` 绝不对非左键 `Up` 执行命中测试或改写选区/光标，并同步清除 `dragging_pointer`（调用 `release_active_capture()`），杜绝 `is_dragging() == true` 与 `router.captured_node(pid) == None` 裂脑（单指针副键抬起仍保捕获的多键和弦拖拽归属上游或 `Q-05` 宿主层，记入账本 `OOS-01`）。
  - **嵌套滚动候选词世界坐标**：`ime_candidate_world_rect(query)` 通过 `layout.caret_rect(layout_text, offset, query)` 获取局部光标框，再调用 `scene.local_to_world_rect(scene_text, local_rect)`（自动叠加外层容器偏移、滚动容器 `W_children` 与仿射变换）；同时提供 `ime_marked_world_rects(query)`。
  - **严格清零**：`dispose()` 或绑定 `OwnerScope::dispose()` 释放活跃指针捕获、注销全部 `PointerRouter` 监听器、移除全部布局节点与场景节点并清零内部跟踪计数，确保排空退役文本后 `@delta`、`@layout` `is_clean()` 与 `@locus` `SceneGraph`/`PointerRouter` `is_strictly_clean()` 与 `VirtualTextMeasurer::assert_clean()` 全通过。
- **理由**：将高频光标闪烁、选区高亮与组合下划线与文本塑形解耦，保证 4K 增量微脏区与跨层坐标系精确一致。
- **证据位置**：`src/upstream_contract_test.mbt#L187-L342`、`.deps/layout/src/text/virtual_measurer.mbt#L815-L990`。
- **被否替代方案**：将光标或选区拼进文本内容或重建文本节点（每次闪烁触发文本重测量与整框重绘，直接违反 `text_measure_calls == 0`）。
- **错了的返工后果**：4K 光标闪烁门禁失败，且重排版造成高分屏卡顿。

### D-09：三平台 PR+CI 轮询防挂起约定
- **结论**：`M-03` 合入 `origin/main` 推送分支并创建 PR 后，先轮询 `gh pr checks focus-and-text-editor --json name --jq 'length'`（非零即已注册）或按 `HEAD` SHA 轮询 `RUN_ID=$(gh run list --branch focus-and-text-editor --commit "$(git rev-parse HEAD)" --limit 1 --json databaseId --jq '.[0].databaseId')` 非空后再执行 `gh run watch "$RUN_ID" --exit-status` 并复核 `gh pr checks focus-and-text-editor`，规避 `Q-02` 复盘证实的 `until gh pr checks <branch>` 在 pending 状态返回退出码 `8` 导致的死循环挂起。
- **理由**：确保全无人值守 CI 闭环稳定收敛，零挂起。
- **证据位置**：`docs/window-dpi-and-recovery/retro.md#L381`。
- **被否替代方案**：直接裸跑 `until gh pr checks focus-and-text-editor >/dev/null 2>&1; do sleep 3; done`（已在 Q-02 实测挂起 14 小时）。
- **错了的返工后果**：`M-03` 工作者阻塞挂起无法自动合入。

## 4. 风险清单

| 编号 | 状态 | 不确定的量 | 依赖它的决定 | 消除方式与分支 |
|---|---|---|---|---|
| **R-01** | `已退休`（立项期） | 上游 `@layout.VirtualTextMeasurer`、`@locus.SceneGraph` / `PointerRouter` 与 `@delta.RxList` 在三后端对 UTF-16 簇对齐、`W_children` 坐标映射、4K 微脏区与 `DISPOSING` 拦截的真实行为 | `D-02`, `D-05`, `D-06`, `D-08` | 立项期已阅读上游源码并运行 `src/upstream_contract_test.mbt` 三后端 `8/8` 通过（证据：`evidence/d0/upstream_slice.log`），已证实完全成立并退休。 |
| **R-02** | `已退休`（`M-02` / `cycle 7`） | 中文 IME 组合态进行中并发发生「外层 `RxList` 同 key `Reorder` + 外部迟到响应式文本回写 + 嵌套滚动容器 `set_scroll_offset` 变化」时，组合串保持、焦点稳定性与候选窗 `local_to_world_rect` 实时精度 | `D-05`, `D-07`, `D-08` | 已在 `src/editor/view_test.mbt` 固化 `R-02` 复合集成回归与未 flush/flush 后 `local_to_world_rect` 逐位一致断言，并于 `cycle 7` 干净克隆三后端全绿与独立深化对抗验证通过后退休（证据：`docs/focus-and-text-editor/evidence/cycle-7/verify_cycle7_independent.log`）。 |
| **R-03** | `已退休`（`M-03` / `cycle 8`） | 并行 worktree `Q-04` 可能先于本任务合入 `origin/main`，以及 `ubuntu-latest` / `windows-latest` 远端 CI 矩阵是否出现平台相关差异（如行尾/路径/类型检查） | `D-01`, `D-09` | 全程严格零越界修改；`M-03.1` 零冲突合入 `origin/main`（`fa035bb`），PR #2 获三平台 CI Run `49536859056`（`ubuntu-latest`/`macos-latest`/`windows-latest`）一次全绿并 `--merge` 合入 `origin/main`（`27e2517`，合入后 `main` push Run `49537275151` 亦三平台全绿）；`cycle 8` 独立验收者在 `origin/main` 干净克隆 `_build/verify-cycle-8` 上复验全套门禁通过后退休（证据：`docs/focus-and-text-editor/evidence/cycle-8/verify_cycle8_independent.log`）。 |

## 5. 验收契约

### 契约 C-1（对应核心目标 1：`src/focus/` 焦点与快捷键路由内核）
- **类别**：A 类（外部可执行确定性门禁）
- **适用条件、应有结果与结束依据**：适用于 `src/focus/` 全部公开与内部模块；要求在 `native`、`js`、`wasm-gc` 三后端全部通过类型检查（`--deny-warn`）与单元测试，覆盖 R1–R4 全部约定场景及边界/负向输入（无效句柄、`DISPOSING` 作用域拒绝、多层嵌套陷阱原节点销毁回退、双平台快捷键优先级与 `stop_propagation`、`RxList` 全 5 种 `ListPatch` 保焦），且全部作用域销毁后 `FocusDiagnostics::is_clean()` 与 `@delta.Runtime::diagnostics().is_clean()` 为真；全部测试通过且无未决阻塞缺陷即结束。
- **人口的权威来源**：`src/focus/` 全部 `.mbt` 源码与测试文件集合（由 `moon check` / `moon test` 自动扫描包全集）。
- **信任基**：MoonBit 1.0 工具链（`moon fmt` / `moon info` / `moon check --deny-warn` / `moon test`）与只读上游 `@delta`、`@locus` 已有稳定语义。
- **未知即失败**：任何编译警告、未同步 `.mbti`、测试失败或未覆盖的编号要求场景均判失败。
- **残余容忍**：`0`（与 Task 价值判断一致）。
- **资格化方式**：正向运行三后端测试全绿；负向验证至少 1 处定向破坏（如移除 `DISPOSING` 拦截或移除 `Reorder` 身份保持）在测试中稳定报错，还原后通过。
- **命令清单与预期结果**：
  - `moon check --deny-warn --target native ./src/focus && moon check --deny-warn --target js ./src/focus && moon check --deny-warn --target wasm-gc ./src/focus` → 退出码 `0`，零警告。
  - `moon test --target native ./src/focus && moon test --target js ./src/focus && moon test --target wasm-gc ./src/focus` → 退出码 `0`，全部测试通过（`failed: 0`）。
- **立项切片运行记录**：基线尚无 `src/focus/`，在等价上游同构包 `./src`（8 条测试）实测三后端运行全部通过（`8/8`，0 失败、0 未知），单后端中位耗时 `71ms`（三后端合计 `235ms`；证据：`docs/focus-and-text-editor/evidence/d0/upstream_slice.log`）；历史同仓单步工作者实测中位墙钟 `13m`、验收者 `4m`（证据：`docs/window-dpi-and-recovery/retro.md#L376-L377`）。

### 契约 C-2（对应核心目标 2：`src/editor/` UTF-16 自绘编辑器与 IME 内核）
- **类别**：A 类（外部可执行确定性门禁）
- **适用条件、应有结果与结束依据**：适用于 `src/editor/` 全部公开与内部模块；要求在 `native`、`js`、`wasm-gc` 三后端全部通过类型检查（`--deny-warn`）与单元测试，覆盖 R5–R7 全部约定场景（UTF-16 四字节 Emoji 代理对与 `\r\n` 不劈裂、单/多行字符/词/行首行尾/上下行 `preferred_x` 移动、Shift 选区、有界合并 Undo/Redo、Cut/Copy/Paste、鼠标点击与跨界负坐标拖拽捕获及卸载自愈、4K 视口下仅光标闪烁输出 1 个微脏矩形 `< 1000 px²` 且 `text_measure_calls == 0`、中文 IME 组合下划线与子选区、版本锁阻断外部回写、组合期 `RxList` 同 key 重排与外部迟到信号并存不吞词不断词、`insert_text`/`commit_composition`/`unmark_text`/`cancel_composition` 暂存重验、外层滚动后候选词 `local_to_world_rect` 随 `W_children` 精确平移，以及 `OwnerScope::dispose()` 后 `@delta`/`@layout` `is_clean()`、`@locus` `SceneGraph`/`PointerRouter` `is_strictly_clean()` 与 `VirtualTextMeasurer::assert_clean()`）；全部通过且无未决阻塞缺陷即结束。
- **人口的权威来源**：`src/editor/` 全部 `.mbt` 源码与测试文件集合（由 `moon check` / `moon test` 自动扫描包全集）。
- **信任基**：MoonBit 1.0 工具链与只读上游 `@delta`、`@layout`（含 `VirtualTextMeasurer`）、`@locus` 已有稳定语义。
- **未知即失败**：任何代理对/CRLF 劈裂、闪烁触发重测量（`text_measure_calls > 0`）、外部回写覆盖组合串、候选框坐标偏差或清理诊断非零均判失败。
- **残余容忍**：`0`（与 Task 价值判断一致）。
- **资格化方式**：正向运行三后端全绿；负向验证至少 1 处定向破坏（如跳过代理对对齐或移除组合期版本锁）在测试中稳定失败，还原后通过。
- **命令清单与预期结果**：
  - `moon check --deny-warn --target native ./src/editor && moon check --deny-warn --target js ./src/editor && moon check --deny-warn --target wasm-gc ./src/editor` → 退出码 `0`，零警告。
  - `moon test --target native ./src/editor && moon test --target js ./src/editor && moon test --target wasm-gc ./src/editor` → 退出码 `0`，全部测试通过（`failed: 0`）。
- **立项切片运行记录**：基线尚无 `src/editor/`，在等价上游同构包 `./src`（含 `upstream_contract_test.mbt` 中 IME `caret_rect` + `local_to_world_rect` 与 4K 双角微脏区测试）实测三后端 `8/8` 通过（`native 66ms`、`js 98ms`、`wasm-gc 71ms`，0 失败、0 未知；证据：`docs/focus-and-text-editor/evidence/d0/upstream_slice.log`）。

### 契约 C-3（对应核心目标 3：并行 worktree 强隔离、全仓门禁与三平台 PR+CI 合入）
- **类别**：A 类（外部可执行确定性门禁）
- **适用条件、应有结果与结束依据**：适用于整个分支相对于 `origin/main` 的全部变更文件、`src/{focus,editor}/moon.pkg`、全仓 `bash scripts/ci.sh` 以及 PR 合入后的 `origin/main` 与 GitHub Actions 三平台运行记录；要求零越界文件、零禁止导入、全仓 CI 全 7 步零警告通过、`.deps/*` 零污染、三平台 CI 全绿且已合入 `origin/main`。
- **人口的权威来源**：`git diff --name-only origin/main...HEAD` 完整变更文件列表、`src/{focus,editor}/moon.pkg` 全文、`bash scripts/ci.sh` 扫描的 `./src/**/moon.pkg` 全集及 GitHub Actions `ci.yml` 三平台矩阵作业。
- **信任基**：Git、`bash scripts/ci.sh`（已在基线验证）、GitHub Actions `ubuntu-latest`/`macos-latest`/`windows-latest` 运行器。
- **未知即失败**：任何非允许路径的文件改动、任何禁止包导入、`.mbti` 漂移、`.deps/*` 脏文件或任一平台 CI 非 `success` 均判失败。
- **残余容忍**：`0`（与 Task 价值判断一致）。
- **资格化方式**：立项期已对边界与导入检查执行正向（`0` 违规）与 2 组负向对照（模拟越界文件 `src/app/foo.mbt` 与禁止导入 `fluxionlab/prism/app`/`spine_native` 均精准检出，证据：`docs/focus-and-text-editor/evidence/d0/boundary_check.log`）。
- **命令清单与预期结果**：
  - 变更边界检查：`git diff --name-only origin/main...HEAD | grep -vE '^(src/focus/|src/editor/|docs/focus-and-text-editor/|$)'` → 空输出（0 条越界）。
  - 单向依赖检查：`grep -E '"fluxionlab/prism/(app|[^"]*_native|ffi)|"fluxionlab/headless' src/focus/moon.pkg src/editor/moon.pkg` → 空输出（0 条禁止导入）。
  - 全仓统一门禁：`bash scripts/ci.sh` → 退出码 `0`（全 7 步零警告通过）。
  - 远端三平台 CI 与合入核验：`gh pr view` 状态 `MERGED` 且 `ubuntu-latest`/`macos-latest`/`windows-latest` 全部 `success`，并在 `origin/main` 干净克隆上复跑 `bash scripts/ci.sh` 退出码 `0`。
- **立项切片运行记录**：基线运行 `boundary_check` 0 越界（负向对照 2/2 检出），`bash scripts/ci.sh` 退出码 `0`、热耗时 `4.28s`（冷启动 `12.8s`，36 native / 33 js / 33 wasm-gc / 15 C11 / 16 macOS 全绿；证据：`docs/focus-and-text-editor/evidence/d0/boundary_check.log`、`baseline_ci.log`）。

## 6. 圈计划

| 里程碑 | 状态 | 前置 | 覆盖要求 | 退休风险 | 可观察结果 | 验收命令 | 进度量 | 估算圈数与依据 | 初始步划分 |
|---|---|---|---|---|---|---|---|---|---|
| **M-01** | `已完成` | 无 | 核心目标 1、R1–R4、R8（隔离） | — | `src/focus/` 完整落地并通过三后端全量单测与清零诊断（含焦点环、嵌套陷阱与原节点销毁回退、漫游、双平台快捷键与冒泡拦截、`RxList` 全 5 种 `ListPatch` 保焦） | `C-1` 命令集 + `C-3` 本地边界/依赖/`bash scripts/ci.sh` | `未达成的编号要求项(down)`（预期 `8 → 4`） | `1` 圈（参考 Q-02 同构竖切步 `M-01.1` 实测 14m 一次过验） | `M-01.1`：实现 `src/focus/` 全部核心模块、更新 `.mbti` 并通过三后端全覆盖单测与 `bash scripts/ci.sh` |
| **M-02** | `已完成` | `M-01` | 核心目标 2、R5–R7、R8（隔离） | `R-02` | `src/editor/` 完整落地并通过三后端全量单测（UTF-16 代理对/CRLF、多行导航/`preferred_x`、Undo/Redo、剪贴板、鼠标跨界拖拽捕获、4K 光标闪烁 1 个微脏区且 `text_measure_calls==0`、IME 组合下划线与版本锁+重排不吞词不断词+嵌套滚动世界坐标、全层 `is_strictly_clean()`） | `C-2` 命令集 + `C-3` 本地边界/依赖/`bash scripts/ci.sh` | `未达成的编号要求项(down)`（实测 `4 → 4 → 3 → 3 → 1`） | 原估 `2` 圈；`cycle 6` 复评按实测修正为 `5` 圈，实际于 `cycle 7` 按计划闭环（`M-02.1` 2 圈、`M-02.2` 首轮 `cycle 5` + 运行期复评 `cycle 6` + 闭合 `cycle 7`） | `M-02.1`：实现 `src/editor/` UTF-16 安全缓冲、导航/选区/Undo-Redo/剪贴板与完整 IME 状态机及三后端单测；`M-02.2`：实现 `@layout`+`@locus` 保留场景图编辑视图 `TextEditorView`、4K 闪烁微脏区、鼠标捕获拖拽、嵌套滚动候选窗坐标、与 `src/focus/`+`RxList` 重排组合集成回归与严格清零 |
| **M-03** | `已完成` | `M-02` | 核心目标 3、R8（合入） | `R-03` | 合并最新 `origin/main`、通过本地 `bash scripts/ci.sh`、开启 PR 获 `ubuntu-latest`/`macos-latest`/`windows-latest` 三平台 CI 全绿并合入 `origin/main`，经独立验收者在 `origin/main` 干净克隆上复验通过 | `C-3` 全量命令集（含 `origin/main` 干净克隆 `bash scripts/ci.sh` 与三平台 CI 运行记录核验） | `未达成的编号要求项(down)`（实测 `1 → 0`） | `1` 圈（实测 `1` 圈于 `cycle 8` 一次过验，含三平台 CI 全绿合入） | `M-03.1`：合入最新 `origin/main`、复跑 `bash scripts/ci.sh`、推送分支创建 PR、等待三平台 CI 全绿后 `gh pr merge focus-and-text-editor --merge` |

**进度量反映不了但每圈须核对的完成条件**：
- 变更边界零越界（`git diff --name-only origin/main...HEAD` 严禁触碰 `src/focus/`、`src/editor/`、`docs/focus-and-text-editor/` 以外文件）与 `moon.pkg` 单向无环零禁止导入。
- 严禁手改 `.mbti`（统一 `bash scripts/update-mbti.sh`）且 `.deps/{delta,layout,locus}` 零污染。
- 涉及修复或关键判定时保留先红后绿或负向资格化证据。

## 7. 估算与硬预算

- **预计总圈数 `C = 9`**（原估 `C = 5`，`cycle 6` 运行期复评按实测修正，保留旧值）。
  - 修正依据（本任务 `cycle 1–6` 实测值 + 上一任务 `docs/window-dpi-and-recovery/retro.md#L371-L378` 参考）：
    - 本任务实测每步首轮对抗审查均检出 2–4 项跨特性边界缺陷并在第 1 次续用内闭环：`M-01.1` 用 2 圈（`cycle 1–2`）、`M-02.1` 用 2 圈（`cycle 3–4`）、`M-02.2` 经 `cycle 5` 首轮验收与 `cycle 6` 运行期复评（裁定只读上游 `PointerRouter` `Up` 捕获边界），剩余计划为 `cycle 7`（`M-02.2` 续用闭合 `DEF-09`/`DEF-10` 并完成 `M-02`）+ `cycle 8`（`M-03.1` 合入 `origin/main` 与三平台 CI 验收）+ `1` 圈 `R-03` 远端 CI 风险缓冲 = `9` 圈。
    - 本任务实测单位成本：首轮实现工作者 `12–13m`（`12m`/`12m`/`13m`）、续用修复工作者 `5–9m`（`5m`/`9m`）、独立验收 `4–6m`（`5m`/`4m`/`6m`/`4m`/`6m`）、运行期复评 `~4m`；本地热缓存 `bash scripts/ci.sh` 约 `4.3s`（冷克隆约 `13–15s`）。
    - `M-03.1` 无原生 C++/Win32 改动，预计工作者 `8–15m`（含远端三平台 CI 等待）、独立验收 `4–5m`。
  - 下一次估算核对点：`M-02` 验收完成后（`cycle 7`）核对 `M-02.2` 实际闭环圈数与 `M-03` 剩余预算。
- **硬预算**：
  - 外部付费验证上限：**`0 美元`**（来源：Task 价值判断与队列共同约定；当前已用量：**`0 美元`**）。
  - 无额外墙钟或圈数硬限额；严禁突破 `0 美元` 硬预算。
