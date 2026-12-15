```text
status: 已完成
design-round: 1/3
cycle: 5/8
current-milestone: M-03
milestones: 3/3
risks: 6/6
progress: 未达成的编号要求项(down): 6, 6, 3, 2, 1, 0
reentries: 0
next-step: 已完成：全部里程碑（M-01..M-03）与风险（R-01..R-06）已通过 origin/main 干净克隆与三平台 CI 最终核验，交主 agent 写入终态总结、提交合入终态文档并启动队列接力
```

# native-accessibility：原生无障碍语义树增量同步与双端读屏接入（设计文档）

## 1. 背景与基线

- **仓库与分支基线**：
  - 执行目录：`/Users/draco/Work/fluxionlab/prism/native-accessibility`（从 `main` 切出的隔离 worktree，分支 `native-accessibility`）。
  - 任务起始 Git revision：`e1a9acd4385a219c985e3b88a832c37c93addd19`（`e1a9acd`），工作树起始完全干净。
  - 工具链版本：`moon 0.1.20261207 (454d7df 2026-12-07)`、Node `v26.13.0`、Apple Clang `21.0.0`。
  - 只读上游固定提交（严禁修改 `.deps/{delta,layout,locus}`）：`delta` `fdbb1a366ce3d6f0c14a609d1eaed7fb3daeab03`、`layout` `aa7a0a9256890d2c204b3a7a5b3a4c9bd69b9bea`、`locus` `116f929ff7db6be05f254072a23500578aa8f9cd`。
- **基线门禁实测（`d=0`）**：
  - `bash scripts/ci.sh` 在基线 `e1a9acd` 上零警告通过，耗时 `18s`（证据：`docs/native-accessibility/evidence/d0/baseline_ci.txt`）：
    - `native` / `js` / `wasm-gc` 三后端 `moon check --deny-warn` 与 `moon test` 全绿；
    - C11 往返套件：`C11_ROUNDTRIP_PASS tests=19 moonbit_init=1 bytes_rc=135/135 active_sessions=0 active_windows=0 runtime_clean=1`；
    - macOS 原生宿主套件：`MACOS_HOST_PASS tests=24 moonbit_init=1 bytes_rc=260/260 active_sessions=0 active_windows=0 runtime_clean=1`；
    - Windows 非本机静态与协议检查：`WINDOWS_STATIC_OK`。
- **关键现状核实**：
  - `@locus.SceneGraph::local_to_world_rect(SceneNodeId, Rect) -> Rect?` 已在 `.deps/locus/src/scene/pkg.generated.mbti` 就绪，自动叠加外层容器偏移、滚动偏移 `W_children` 与仿射变换。
  - `@focus.FocusManager` 已提供 `focused()`、`active_trap()`、`active_domain_root()`、`trap_depth()`、`is_in_subtree()`、`on_focus_change()` 与 `node_scene_node()`。
  - `APP_KIND_COUNTER`（`0`）包含响应式标签 `"Count: <n>"`、`"Increment"` 按钮与 `"Theme"` 按钮；`APP_KIND_WORKSPACE`（`4`）包含水平 `SplitPane`、左侧 24 节点 `VirtualTree`、右侧工具栏（`"Modal"`/`"Reorder"`/`"Menu"`）、`100,000` 行 `VirtualTable`（偶数行嵌入自绘 `TextEditorView`，奇数行 `"Inspect #k"` 按钮）、右键 `ContextMenu`、模态 `FocusTrap` 对话框（`"Confirm"`/`"Cancel"`）与底部状态栏。
  - `scripts/test-native-hosts.sh` 中 Windows MSVC `WIN_SYS_LIBS` 当前不含 `oleaut32.lib` 与 `uiautomationcore.lib`，需在 `M-03` 补充以链接真实 COM `SysAllocString`/`Variant` 与 `UIAutomation` API。
  - 立项期 macOS 无头实测（`evidence/d0/macos_a11y_probe.txt`、`evidence/d0/macos_roles_probe.txt`）已验证：在无头离屏 `NSWindow` + flipped `NSView` 上，自定义 `NSAccessibilityElement` 子类、13 种标准 `NSAccessibility*Role`/`Subrole` 常量、`convertRect:toView:nil` + `convertRectToScreen:` 屏幕左下角翻转、`NSAccessibilityPostNotification(..., NSAccessibilityFocusedUIElementChangedNotification)` 及 `accessibilityPerformPress` / `setAccessibilityValue:` 均在 `-fobjc-arc -Wall -Wextra -Werror` 下零警告通过，且 ARC 回收后元素存活计数归零（`elem_live_after_pool=0`）。

## 2. 目标与完成定义

| Task 目标 / 编号要求 | 承重关系 | 确立方式与权威契约 | 所属里程碑 |
|---|---|---|---|
| **核心目标 1**（同构增量无障碍树、世界坐标映射、模态隔离与十万行常数上界） | 核心目标 1 | 契约 C-01（`bash scripts/ci.sh` + `src/a11y` / `src/wire` / `src/app` 三后端单测与复杂度/上界/清零断言） | `M-01` |
| **核心目标 2**（macOS `NSAccessibility` 树、坐标翻转、焦点通知与动作闭环） | 核心目标 2 | 契约 C-02（`scripts/test-native-hosts.sh` `PRISM_C11=required` + `PRISM_MACOS=required` + ASan/UBSan + 禁用控件扫描） | `M-02` |
| **核心目标 3**（Windows `UIAutomation` Provider、`0` COM 泄漏与三平台 CI 合入 `main`） | 核心目标 3 | 契约 C-03（`scripts/test-native-hosts.sh` `PRISM_WINDOWS=required` + 三平台 GitHub Actions CI + `origin/main` 干净克隆核验） | `M-03` |
| **R1**（`src/a11y/` 单向无环包、13 角色、5 动作、状态位、UTF-16 选区、`O(\|\Delta_{a11y}\|)` 差分、`is_clean()`） | 承重：核心目标 1 | 契约 C-01（包 DAG 检查 + 13 角色/5 动作全枚举与复杂度单测） | `M-01` |
| **R2**（`@locus` `local_to_world_rect`、模态背景隐藏与恢复、十万行常数上界） | 承重：核心目标 1 | 契约 C-01（`VirtualHost` 滚动/缩放包围盒核对、模态隔离、100,000 行上界断言） | `M-01` |
| **R3**（8 字节对齐 `A11yUpdate` & `HostEvent::A11yAction`、C11 校验与往返） | 承重：核心目标 1、2、3 | 契约 C-01 & C-02（`src/wire` 三后端编解码 + `test_c11_roundtrip` macOS/Linux `-std=c11 -Wall -Wextra -Werror`） | `M-01` |
| **R4**（macOS `NSAccessibility` 子树、屏幕坐标翻转、焦点通知、动作回写与归零） | 承重：核心目标 2 | 契约 C-02（`test_macos_host` `APP_KIND_COUNTER` + `APP_KIND_WORKSPACE` 实测 + `ct_live==0` & `a11y_live==0`） | `M-02` |
| **R5**（Windows `UIAutomation` Server-Side Provider、`WM_GETOBJECT`、DPI 屏幕矩形、动作回写与 `0` COM 泄漏） | 承重：核心目标 3 | 契约 C-03（`test_windows_host` `windows-latest` MSVC 实测 + 非 Windows 静态/头文件检查 + `uia_live==0`） | `M-03` |
| **R6**（合并 `origin/main`、PR 转正、三平台 CI 全绿合入 `main`、干净克隆最终核验） | 承重：核心目标 1、2、3 | 契约 C-03（`gh pr view`/`gh run view` 三平台原始日志 + `origin/main` 干净克隆全量核验） | `M-03` |

**完成定义**：全部 3 份核心目标验收契约（C-01、C-02、C-03）通过、全部 6 条风险（`R-01..R-06`）退休、全部 3 个里程碑（`M-01..M-03`）经独立验收者判定为 `已完成`，且代码已通过三平台 CI 全绿 PR 合入 `origin/main` 并在干净克隆上复验无残余缺陷。

## 3. 决定登记

### D-01：`src/a11y/` 单向无环同构包与无障碍语义模型
- **结论**：新建同构子包 `fluxionlab/prism/a11y`（`src/a11y/`），其 `moon.pkg` 仅导入 `fluxionlab/delta`、`fluxionlab/locus`、`fluxionlab/focus`（严禁导入 `fluxionlab/prism/app`、`fluxionlab/prism/wire` 或任何 `src/*_native`）。定义正 31 位单调不复用 `A11yNodeId`（`>= 1`，`0` 为无效哨兵，杜绝 ABA 动作误触）、13 种角色（`Window(1)`、`Group(2)`、`SplitGroup(3)`、`Button(4)`、`TextField(5)`、`List(6)`、`Table(7)`、`Row(8)`、`Cell(9)`、`TreeItem(10)`、`Menu(11)`、`MenuItem(12)`、`Dialog(13)`）、状态位掩码（`FOCUSED(1)`、`CHECKED(2)`、`EXPANDED(4)`、`DISABLED(8)`、`EXPANDABLE(16)`、`MODAL(32)`、`HIDDEN(64)`）、5 种辅助动作（`Press(1)`、`Focus(2)`、`SetValue(3)`、`ExpandCollapse(4)`、`ScrollIntoView(5)`）及能力位掩码、名称/文本值、UTF-16 选区与光标偏移（`selection_start`, `selection_end`，其中光标为 `selection_end`）、容器逻辑规模元数据（`row_count`, `row_index`, `col_count`, `col_index`, `tree_level`）与有限窗口世界包围盒 `bounds : @locus.Rect`。节点注册接受 `scope? : @delta.OwnerScope`，卸载时通过 `scope.on_cleanup` 自动摘除节点、动作回调与父子连接；`A11yTree::dispose()` 彻底清空所有表并使 `A11yDiagnostics::is_clean() == true`。
- **理由**：遵守队列「单向无环包依赖铁律」；单调 `A11yNodeId` 彻底消除异步/迟到辅助动作命中新挂载行（ABA）的风险；与 `src/focus/` 相同的 `OwnerScope` 绑定模式保证动态列表行卸载零残留。
- **证据位置**：`docs/prism/prism.md`「各项共同约定」单向无环铁律；`src/focus/pkg.generated.mbti`。
- **被否的替代方案**：复用 `@locus.SceneNodeId` 直接作为无障碍 ID——否决，因为虚拟化/容器语义节点（如 `Window`/`Table`/`Dialog`/无独立场景节点的逻辑分组）与场景节点并非 1:1，且复用槽位需额外代数编码，而正 31 位单调 ID 天然适配 macOS/Windows `Int32` UIA `RuntimeId`。
- **返工后果**：若包依赖出现环路或缺少角色/元数据字段，将导致 `src/app/` 无法聚合或跨端协议返工。

### D-02：`O(|Δ_a11y|)` 增量差分、世界包围盒同步与模态背景隔离单一权威
- **结论**：
  1. **增量脏集驱动**：`A11yTree` 维护 `dirty_nodes : Map[Int32, Unit]`、`pending_removed : Map[Int32, Unit]` 与已发布快照 `published`。仅修改节点名称/值/状态/子列表或焦点变更时，仅将受影响节点加入 `dirty_nodes`（常数 `O(1)`）；每帧 `sync(scene, focus, geometry_changed~)` 仅当 `geometry_changed == true`（即 `layout_patches > 0 || scene_recomputed_nodes > 0`）或节点首次挂载/显式标脏时才通过 `@locus.SceneGraph::local_to_world_rect(sid, Rect::new(0.0, 0.0, r.width(), r.height()))` 刷新绑定场景节点的包围盒，并与已发布包围盒以 `1e-6` 容差比对，仅变化节点生成 `upsert`。当某帧无任何语义、焦点、模态或包围盒变更时输出空补丁（`upserts == 0 && removed == 0 && !focus_changed && !modal_changed`）。
  2. **模态背景隔离（单一权威）**：`A11yTree` 根据当前活动的模态节点栈（由 `is_modal=true` 注册并与 `FocusManager::active_trap()` 同步）维护 `active_modal_root : A11yNodeId?`。当 `active_modal_root == Some(dialog_id)` 时，根节点 `Window` 对外发布的 `effective_children` 收缩为 `[dialog_id]`，所有非 `dialog_id` 子树的节点从可读有效暴露集中隐藏（且其 `dispatch_action` 被拒收返回 `false`，防止读屏绕过模态触发背景按钮）；当模态关闭时，`Window` 的 `effective_children` 自动恢复常规子树，焦点按 `FocusManager::pop_trap` 恢复顺序精确发布。
  3. **十万行窗口化常数上界**：`VirtualTable` 仅在行挂载 `cctx.scope` 内注册当前挂载行（`visible + overscan + pinned`）的 `Row`/`Cell`/`TextField`/`Button` 无障碍节点，行卸载时由 `cctx.scope.dispose()` 自动移除；`Table` 容器节点静态声明 `row_count = 100000`、`col_count = 3`，绝不为未挂载行创建无障碍对象。
- **理由**：彻底杜绝每帧全树重建与背景控件在模态开启时泄漏给读屏。
- **证据位置**：`.deps/locus/src/scene/pkg.generated.mbti`（`local_to_world_rect`）；`src/app/session.mbt`（`layout_patches`、`recomputed_nodes`）；`src/app/workspace.mbt`（`table_items` 与 `modal_scope_ref`）。
- **被否的替代方案**：每帧无条件遍历全部无障碍节点重算 `local_to_world_rect`——否决，当仅改按钮标签或移焦点且几何未变时虽视口节点有界，但违背 `O(|Δ_a11y|)` 增量原则；依赖原生宿主各自实现模态隐藏——否决，易引发 macOS/Windows 双端多副本漂移。
- **返工后果**：若模态隔离或脏集漏更新（如滚动后 `scene_recomputed_nodes > 0` 未刷新包围盒），将导致双端读屏包围盒错位。

### D-03：8 字节对齐二进制无障碍协议（`A11yUpdate` 下行与 `HostEvent::A11yAction` 上行）
- **结论**：
  1. 保持现有 `FrameCommit`（`PRISM_FRAME_COMMIT_MAGIC` v1）格式完全兼容不变。
  2. 在 `src/wire/` 与 `platforms/shared/prism_wire.{h,c}` 扩展 `HostEvent` 新增 tag `23`（`EVENT_TAG_A11Y_ACTION = 23`）：`HostEvent::A11yAction(node_id~ : Int32, action~ : Int32, text~ : String)`，沿用现有变长 UTF-16 LE 8 字节对齐编码（`host_event_aligned_bytes(utf16_len)`，`node_id >= 1`，`action` 严格校验 `1..5`，非 `SetValue` 动作要求 `utf16_len == 0`，支持内嵌 `\0` 与 Emoji 代理对）。
  3. 新增 8 字节对齐小端无堆指针下行补丁包 `A11yUpdate`：
     - **40 字节固定顶层头**（`10 × i32 = 40B`，偏移 `0..39`，8 字节对齐）：`[0] magic: u32 = 0x414D5250U`（`"PRMA"` LE）、`[4] version: i32 = 1`、`[8] total_bytes: i32`（8 字节对齐）、`[12] seq: i32`（递增序号）、`[16] root_id: i32`、`[20] focused_id: i32`（`0` 表示无焦点）、`[24] active_modal_id: i32`（`0` 表示无模态）、`[28] flags: i32`（`bit0: FULL_RESET`, `bit1: FOCUS_CHANGED`, `bit2: MODAL_CHANGED`，其余位必须为 `0`）、`[32] upsert_count: i32`、`[36] remove_count: i32`。
     - **移除区**（起始偏移 `40`）：`remove_count * i32`（每个 `>= 1`），`remove_count` 为奇数时末尾补 4 字节零填充，使更新区起始偏移严格 8 字节对齐。
     - **更新区**：`upsert_count` 条 8 字节对齐变长节点记录，每条包含 **96 字节固定节点头**（`16 × i32 = 64B [0..63]` + `4 × f64 = 32B [64..95]`，合计 `96B`，8 字节对齐）：`[0] node_id`、`[4] parent_id`、`[8] role(1..13)`、`[12] state_flags`、`[16] action_mask`、`[20] selection_start`、`[24] selection_end`、`[28] row_count`、`[32] row_index`、`[36] col_count`、`[40] col_index`、`[44] tree_level`、`[48] child_count`、`[52] name_utf16_len`、`[56] value_utf16_len`、`[60] reserved = 0`、`[64] bounds.x: f64`、`[72] bounds.y: f64`、`[80] bounds.width: f64`、`[88] bounds.height: f64`；紧随其后为变长载荷 `[96..] child_count × i32`、`name_utf16_len × u16`、`value_utf16_len × u16` 及末尾零填充（`0..7` 字节）使整条记录长度严格 8 字节对齐。
- **理由**：与 `FrameCommit`/`HostEvent` 保持一致的零堆指针、8 字节对齐、UTF-16 零转码、严格边界与非零填充校验语义，且零破坏既有 `Q-01..Q-05` 全部协议单测。
- **证据位置**：`src/wire/pkg.generated.mbti`、`platforms/shared/prism_wire.h`。
- **被否的替代方案**：把 `A11yUpdate` 塞进 `FrameCommit` 修改 v1 头部——否决，会破坏 `Q-01..Q-05` 所有 `FrameCommit` 固定偏移校验；使用 JSON 字符串传递——否决，违反连续对齐二进制无堆指针原则。
- **返工后果**：若字段缺失（如缺少 `col_count`/`row_index`/`tree_level`）会引发 `src/wire/` 与 C11 解码器及双端宿主同时修改。

### D-04：C-FFI 可选无障碍回调表 `prism_window_a11y_vtable_t` 与非重入通知时机
- **结论**：沿用 `Q-05` 的 `prism_window_interaction_vtable_t` 零破坏扩展模式，在 `src/spine_native/spine_abi.h`、`src/spine_native/spine_stub.c`、`src/spine_native/spine_native.mbt` 与 `platforms/shared/prism_spine_bridge.{h,c}` 新增可选 per-window 回调表 `prism_window_a11y_vtable_t`（`PRISM_WINDOW_A11Y_ABI_VERSION = 1U`，回调 `on_a11y_update(void *user_data, uint64_t window_handle, const uint8_t *update_bytes, int32_t update_len)`，参数为 `#borrow` 仅本次调用有效）。在每帧 `render_frame_wire` 结束提交后、仅当无障碍补丁非空时调用该回调（窗口销毁时发出最终空树/重置或由宿主销毁路径清理）；回调函数在 `in_host_callback` 守卫下只做零重入解码与本地镜像树更新，将 OS 通知（`NSAccessibilityPostNotification` / `UiaRaiseAutomationEvent`）延迟到 `prism_bridge_window_render_frame` / `prism_bridge_window_dispatch_event` 返回（`in_host_callback == 0`）之后发出，彻底避免操作系统读屏在通知回调内重入 MoonBit 触发 `PRISM_ERR_REENTRANCY`。
- **理由**：完全复刻 `Q-05` 经过三平台验证的零破坏回调路由与防重入架构。
- **证据位置**：`src/spine_native/spine_abi.h`（`prism_window_interaction_vtable_t`）、`platforms/shared/prism_spine_bridge.h`。
- **被否的替代方案**：在 `on_a11y_update` 回调内部直接发 OS 读屏通知——否决，VoiceOver/UIA 会在通知中同步查询属性甚至触发动作，导致 `in_host_callback` 重入冲突。
- **返工后果**：若回调时机导致重入，双端原生测试将直接失败于 `PRISM_ERR_REENTRANCY`。

### D-05：共享 ISO C11 增量无障碍镜像树 `platforms/shared/prism_a11y_tree.{h,c}`
- **结论**：在 `platforms/shared/` 新增完全可移植的 ISO C11 模块 `prism_a11y_tree.{h,c}`，负责解码应用 `prism_a11y_update_view_t`，维护每窗口的 `node_id -> prism_a11y_node_t` 动态映射（动态扩容无硬上限，同时追踪实时 `live_node_count`）、子节点数组、UTF-16 名称/值拷贝、焦点/模态状态及生命周期变更钩子（`on_node_upsert`、`on_node_remove`、`on_focus_changed`、`on_tree_reset`）。macOS 与 Windows 宿主只实现轻量原生对象包装层，不重复实现增量补丁合并与树结构校验。
- **理由**：结构性消除双端增量合并逻辑的「多副本漂移」，并使全部补丁应用、节点移除、模态子列表切换和边界错误处理都在 macOS 与 `ubuntu-latest` Linux C11 套件（含 ASan/UBSan）下统一验证。
- **证据位置**：`docs/native-ime-and-workspace-host/retro.md`（结构性消除多副本漂移经验）；`platforms/shared/prism_text_pool.{h,c}` 先例。
- **被否的替代方案**：在 `platforms/macos/` 与 `platforms/windows/` 各自手写补丁解码与节点哈希表——否决，高概率导致双端行为分歧与内存泄漏差异。
- **返工后果**：若 C11 镜像树未暴露必要的变更钩子或字段，双端绑定层将需要补扩展接口。

### D-06：macOS `NSAccessibility` 暴露架构、坐标系翻转与 ARC 零泄漏
- **结论**：在 `platforms/macos/` 新增 `prism_macos_a11y.{h,m}`（或与 `prism_macos_host.m` 协同并加入 `scripts/test-native-hosts.sh` 编译与禁用原生控件扫描列表），严禁引入 `NSButton`/`NSTextField`/`NSTextView`/`NSControl`/`NSScrollView`/`NSTableView`。`PrismHostView` 实现 `-isAccessibilityElement`（`NO`）、`-accessibilityChildren`、`-accessibilityFocusedUIElement` 与 `-accessibilityHitTest:`；每个暴露节点对应一个 `PrismA11yElement : NSAccessibilityElement`，持有 `node_id` 与弱/非拥有 `prism_macos_host_t *host`（卸载或关窗时置 `NULL`），所有属性按需从 `prism_a11y_tree_t` 动态读取：
  - 13 种角色映射至标准 `NSAccessibility*Role`（其中 `TreeItem` -> `NSAccessibilityRowRole` + `NSAccessibilityOutlineRowSubrole`；`Dialog` -> `NSAccessibilityGroupRole` + `NSAccessibilityDialogSubrole`）；
  - `accessibilityFrame` 经 `[view convertRect:worldRect toView:nil]` + `[window convertRectToScreen:]` 翻转为 macOS 屏幕左下角全局坐标；
  - `accessibilitySelectedTextRange`、`accessibilityNumberOfCharacters`、`accessibilityValue`、`accessibilityTitle`、`isAccessibilityFocused`、`isAccessibilityEnabled`、`isAccessibilityDisclosed`、`accessibilityRows`/`accessibilityVisibleRows`/`accessibilityIndex` 完整映射；
  - 动作入口：`accessibilityPerformPress` -> `Press`、`setAccessibilityFocused:` -> `Focus`、`setAccessibilityValue:` -> `SetValue`、`setAccessibilityDisclosed:` -> `ExpandCollapse`、以及显式无障碍滚动动作入口 -> `ScrollIntoView`，统一经 `prism_macos_host_dispatch_event` 闭环回传 MoonBit；
  - 焦点变更在回调退出后调用 `NSAccessibilityPostNotification(focusedElem, NSAccessibilityFocusedUIElementChangedNotification)` 并记录通知序列；销毁节点或关闭窗口时清除父子强引用并置 `host = NULL`，全局原子计数 `prism_macos_a11y_live_element_count()` 严格归零。
- **理由**：与立项期实测（`evidence/d0/macos_a11y_probe.txt`、`evidence/d0/macos_roles_probe.txt`）完全一致，无 retain cycle，且屏幕坐标翻转与 `Q-05` `firstRectForCharacterRange:` 复用同一权威转换。
- **证据位置**：`docs/native-accessibility/evidence/d0/macos_a11y_probe.txt`、`docs/native-accessibility/evidence/d0/macos_roles_probe.txt`、`platforms/macos/prism_macos_host.m#L997-L1009`。
- **被否的替代方案**：在每个 `PrismA11yElement` 上双向强持有父子指针——否决，会导致 ARC 强引用环泄漏。
- **返工后果**：若未断开 `accessibilityParent` 或字典中的强引用，窗口销毁后 `prism_macos_a11y_live_element_count()` 无法归零。

### D-07：Windows `UIAutomation` Server-Side Provider COM 架构与零泄漏保障
- **结论**：
  1. 在 `scripts/test-native-hosts.sh` 的 `WIN_SYS_LIBS` 中补充 `oleaut32.lib` 与 `uiautomationcore.lib`，并在 `platforms/windows/` 新增 `prism_windows_a11y.{h,cpp}`（纳入 MSVC 编译及非 Windows C11/C++17 头文件语法与禁用控件静态扫描）。
  2. 实现严格遵循 COM 规则的 Server-Side Provider：`PrismUiaNodeProvider`（实现 `IRawElementProviderSimple`、`IRawElementProviderFragment`，根节点额外实现 `IRawElementProviderFragmentRoot`，并按角色与 `action_mask` 通过 `GetPatternProvider` 按需返回 `IInvokeProvider`、`IValueProvider`、`IExpandCollapseProvider`、`IScrollItemProvider`、`IGridProvider`、`IGridItemProvider`）。
  3. `prism_win_wndproc` 响应 `WM_GETOBJECT`：当 `(long)lparam == (long)UiaRootObjectId` 且窗口有效时，取根节点 Provider 并返回 `UiaReturnRawElementProvider(hwnd, wparam, lparam, root)`，同时记录 `wm_getobject_count`。
  4. `get_BoundingRectangle` 将节点逻辑世界坐标乘以当前窗口 `scale_factor` 转为物理像素尺寸，并用 `ClientToScreen(hwnd, &origin)` 加上客户区屏幕物理原点，输出精确的 `UiaRect`（`left`, `top`, `width`, `height`）。
  5. 焦点变更在回调退出后调用 `UiaRaiseAutomationEvent(focusedProvider, UIA_AutomationFocusChangedEventId)` 并同时记录宿主焦点通知日志与返回值（确保在无外接读屏监听 `UiaClientsAreListening() == FALSE` 的无头 `windows-latest` CI 上也能 100% 实测真实 API 调用与精确通知顺序）。
  6. 严格 COM 引用计数与零泄漏：每个自定义 Provider 实例构造时 `InterlockedIncrement(&g_prism_uia_live_providers)`，最终 `Release() == 0` 析构时 `InterlockedDecrement(&g_prism_uia_live_providers)`；节点从 `prism_a11y_tree_t` 移除或窗口销毁时，先将其 `host_` 置 `nullptr`（防止迟到 COM 调用悬垂访问）并调用 `UiaDisconnectProvider(provider)` 通知 UIA 核心断开其内部引用，随后释放宿主容器所持引用；窗口关闭且测试方 `Release()` 所持接口指针后，断言 `prism_windows_a11y_live_provider_count() == 0`。
- **理由**：完整满足 Windows UIAutomation Server-Side Provider 规范与 `0` COM 泄漏硬要求，且与非 Windows 开发机上的静态边界检查兼容。
- **证据位置**：`scripts/test-native-hosts.sh#L384-L387`、`platforms/windows/prism_windows_host.cpp#L471`、`L3038`。
- **被否的替代方案**：使用 MSAA (`IAccessible`) 替代 UIAutomation——否决，Task 明确要求 `UIAutomation` Server-Side Provider（`IRawElementProviderSimple`/`Fragment`/`FragmentRoot`/`IInvokeProvider`/`IValueProvider`/`WM_GETOBJECT` `UiaReturnRawElementProvider`）。
- **返工后果**：若 `WM_GETOBJECT` 漏配对 `AddRef`/`Release` 或忘记 `UiaDisconnectProvider`，将在 `windows-latest` CI 上直接触发 COM 存活计数非零失败。

### D-08：`src/app/` 无障碍接入策略（`APP_KIND_COUNTER` + `APP_KIND_WORKSPACE` 全覆盖）
- **结论**：在 `AppSession` 持有 `a11y : @a11y.A11yTree`（生命周期绑定 `root_scope`，销毁时 `a11y.dispose()` 并纳入 `SessionDiagnostics::a11y_clean` 与 `is_window_strictly_clean()`）；在 `ViewCtx`、`BoxBuilder`、`ButtonBuilder`、`TextBuilder` 上提供无障碍声明方法，为 `APP_KIND_COUNTER`（`Window` -> `Group` -> 计数器文本、`Increment` 按钮、`Theme` 按钮）与 `APP_KIND_WORKSPACE`（`Window` -> `SplitGroup` -> 左侧 `VirtualTree` `List`+`TreeItem`、右侧工具栏 `Button`s、`100,000` 行 `VirtualTable` `Table`+挂载 `Row`/`Cell`/`TextField`/`Button`、右键 `ContextMenu` `Menu`+`MenuItem`、模态 `Dialog`+`Confirm`/`Cancel` `Button`、底部状态栏 `Group`+`Status` `Button`）接入完整双向无障碍语义与动作回调（`Press`/`Focus`/`SetValue`/`ExpandCollapse`/`ScrollIntoView`），并在 `VirtualHost` 暴露 `a11y_tree()` 与最近增量补丁查询接口，使同构回放与双端原生宿主使用同一套确定性无障碍语义源。
- **理由**：无需单独造假测试应用，直接覆盖真实高密度桌面工作台的全部 13 种角色、5 种动作、模态 `FocusTrap` 与十万行虚拟表格。
- **证据位置**：`src/app/roots.mbt`、`src/app/workspace.mbt`、`src/app/session.mbt`。
- **被否的替代方案**：单独新建一个仅用于无障碍测试的 `APP_KIND_A11Y_DEMO` 而不在 `APP_KIND_WORKSPACE` 上接线——否决，Task 验收约束明确要求在真实分栏、按钮、十万行虚拟列表/表格可见行、自绘输入框与模态对话框上端到端验证。
- **返工后果**：若 `workspace_app_root` 中某控件漏绑无障碍动作（如 `ScrollIntoView` 或 `SetValue`），双端实测将无法驱动完整闭环。

## 4. 风险清单

| 编号 | 不确定的量 | 依赖它的决定 | 消除方式与预设分支 | 状态 |
|---|---|---|---|---|
| **R-01** | macOS 无头离屏 `NSWindow` 下 `NSAccessibilityElement`、`NSAccessibilityPostNotification` 与 `convertRectToScreen:` 是否无崩溃且 ARC 归零 | `D-06` | 立项期最小实验：编译运行 `_build/tmp/probe_macos_a11y.m`（`-fobjc-arc -Wall -Wextra -Werror`）。结果：`probe_ok=1`、`screen=(116,404,160,40)`、`elem_live_after_pool=0`（`evidence/d0/macos_a11y_probe.txt`）。 | **已退休** |
| **R-02** | macOS SDK 中 13 种 `NSAccessibility*Role`/`Subrole` 与选区/展开选择器是否零警告编译且不命中禁用控件扫描 | `D-06` | 立项期最小实验：编译运行 `_build/tmp/probe_macos_roles.m`。结果：`roles_verified=13`，零警告，无 `NSButton`/`NSTextField` 命中（`evidence/d0/macos_roles_probe.txt`）。 | **已退休** |
| **R-03** | `APP_KIND_WORKSPACE` 100,000 行表格下局部改标签/移焦点时 `A11yTree::sync` 是否真正做到 `O(\|\Delta_{a11y}\|)` 常数级补丁且不误标脏全树 | `D-02`, `D-08` | 在 `M-01`（提交 `4506d99`，`cycle=2` 独立复验）实测验证：100,000 行表格存活无障碍节点数 `<= 160` 且 `Table.row_count == 100000`，空闲帧与光标闪烁 `0` 补丁，单按钮改标签 `upserts == 1, removed == 0`，焦点转移 `upserts <= 2, removed == 0`（证据：`evidence/cycle-2/verifier_cycle2_{ci,asan,probes}.txt`）。 | **已退休** |
| **R-04** | macOS `NSAccessibility` 动作回调或 `NSAccessibilityPostNotification` 在真实宿主上是否引发重入错误或 ARC 强引用环泄漏 | `D-04`, `D-06` | 在 `M-02`（提交 `303e2c0`，`cycle=3` 独立复验）用 `test_macos_host`（27/27）+ ASan/UBSan + 独立对抗探针（含焦点通知回调内链式触发聚焦动作）实测通过：`a11y_live == 0`、`ct_live == 0`、`runtime_clean == 1`、`reentrancy_errors == 0`（证据：`evidence/cycle-3/verifier_cycle3_{ci,asan,probes}.txt`）。 | **已退休** |
| **R-05** | Windows `windows-latest` 无头 CI（MSVC）下 `<uiautomation.h>`、`uiautomationcore.lib`、`oleaut32.lib` 链接、`WM_GETOBJECT` `UiaReturnRawElementProvider`、`UiaRaiseAutomationEvent` 与 `UiaDisconnectProvider` 实测是否零警告且 `0` COM 泄漏 | `D-07` | 在 `M-03.1`（提交 `3bdc21a`，`cycle=4` 独立复验）于 `windows-latest`（`PRISM_WINDOWS=required`，Run `49628740201` Job `152843650396`）MSVC `-std:c++17 -MT -W4 -WX` 零警告编译链接并通过全部 27 项测试：经真实独立 MTA 线程 `IUIAutomation::ElementFromHandle` 驱动 `WM_GETOBJECT` -> `UiaReturnRawElementProvider`，先子节点后根节点且在 `DestroyWindow` 前执行 `BeginDisconnect()` -> `UiaDisconnectProvider` -> `EndDisconnectAndInvalidate()` + `PeekMessageW` 排空，输出 `WINDOWS_HOST_PASS tests=27 moonbit_init=1 bytes_rc=298/298 active_sessions=0 active_windows=0 uia_live=0 dw_live=0 runtime_clean=1`（`roles=13/13`, `peak_providers=117<=160`；证据：`evidence/cycle-4/verifier_windows_job.log`）。 | **已退休** |
| **R-06** | GitHub Actions `macos-latest` arm64 runner 容量拥堵导致三平台 CI 排队取消 | `R6` | 在 `M-03.2`（`cycle=5` 独立复验）实测消除：PR `#5` 转正后合并前提交 `3bdc21a` 在 Run `49628740201` 上 `ubuntu-latest`/`macos-latest`/`windows-latest` 三平台矩阵全部 `COMPLETED / SUCCESS` 并合入 `origin/main`（`07a5d0f`），合入后 `main` push Run `49631213300` 三平台矩阵亦全部 `COMPLETED / SUCCESS`（证据：`evidence/cycle-5/verifier_pr5.json`、`verifier_run_49628740201.json`、`verifier_main_push_run_49631213300.json`、`verifier_run_{ubuntu,macos,windows}.txt`）。 | **已退休** |

## 5. 验收契约

### 契约 C-01（对应核心目标 1：`src/a11y/` + `src/wire/` + `src/app/` 同构无障碍语义树与增量差分）
- **适用条件**：所有同构包（`src/` 根包、`src/a11y/`、`src/wire/`、`src/focus/`、`src/editor/`、`src/virtual/`、`src/widgets/`、`src/app/`）与 `README.mbt.md` 在 `native`/`js`/`wasm-gc` 三后端；`src/spine_native/` 与 `platforms/shared/` 在 macOS/Linux C11 往返套件上。
- **应有结果**：
  1. `src/a11y/moon.pkg`（含测试依赖）零反向导入 `src/app` 或 `src/*_native`；
  2. 13 种角色、状态位、UTF-16 选区/光标、容器行数元数据与 5 种辅助动作全部通过三后端确定性测试；
  3. 局部改标签/移焦点仅产生常数级 `O(|Δ_a11y|)` 补丁，空闲帧 `0` 补丁；
  4. 滚动与缩放后节点包围盒与 `SceneGraph::local_to_world_rect` 误差 `<= 1e-6`；
  5. `100,000` 行 `VirtualTable` 存活无障碍节点数严格受视口+预取+Pinned 常数上界约束且表格暴露 `row_count == 100000`；
  6. 模态 `FocusTrap` 开启期间背景按钮不在可读子列表中且拒收动作，关闭后自动恢复且焦点变更通知顺序精确；
  7. `A11yUpdate` / `HostEvent::A11yAction` 在 MoonBit 与 C11 之间精确往返且严格拒绝畸形/截断/非对齐/越界/非法标签/非零填充载荷，配对 `moonbit_make_bytes_raw`/`moonbit_decref` 严格平衡；
  8. 窗口销毁后 `A11yDiagnostics::is_clean()` 与 `SessionDiagnostics::is_strictly_clean()` 全部为 `true`。
- **人口权威来源**：`find ./src -name "moon.pkg"` 枚举的全量包集合、`src/a11y/` 定义的全量 13 角色枚举与 5 动作枚举、`src/wire/` 定义的全部 `HostEvent` tag（`1..23`）与 `A11yUpdate` 错误分支集合、`APP_KIND_COUNTER` 与 `APP_KIND_WORKSPACE` 挂载的全部无障碍节点集合。
- **信任基**：MoonBit 1.0 编译器（`moon check --deny-warn`/`moon test`/`moon fmt`/`moon info`）、Apple Clang/GCC `-std=c11 -Wall -Wextra -Werror` 与 ASan/UBSan、只读上游 `@delta`/`@layout`/`@locus` 已验证契约。
- **未知即失败**：任何未声明角色 tag、非法动作 tag、越界偏移、非有限浮点或未清理的节点/监听器均直接返回错误或使 `is_clean()` 失败，不得静默跳过。
- **残余容忍**：`0`（抄录自 Task「价值判断」）。
- **资格化方式**：正向运行 `bash scripts/ci.sh`；负向对照（验证判定器拒绝失败）——注入非法 `A11yUpdate` 字节（非零填充/截断/无效角色 tag/NaN 包围盒）、非法 `A11yAction` tag、模态开启期对背景按钮触发 `Press`、以及构造未清理的模拟节点，确认编码/解码/动作/诊断门禁均按预期拒绝并报告失败。
- **真实切片基线运行（`d=0`）**：在基线 `e1a9acd` 上执行 `bash scripts/ci.sh`（证据：`docs/native-accessibility/evidence/d0/baseline_ci.txt`）：通过 `7/7` 阶段，当前已有包全绿（C11 `19` 项通过，`0` 失败，`0` 未知），尚无 `src/a11y/` 与 `A11yUpdate`（对应 `6/6` 未达成编号要求）。全量 `ci.sh` 实测单次墙钟 `18s`。
- **结束依据**：上述 8 条应有结果全部绿色且负向对照通过，无未决阻塞缺陷。

### 契约 C-02（对应核心目标 2：macOS `NSAccessibility` 真实原生读屏与动作闭环）
- **适用条件**：本机 macOS 与 GitHub Actions `macos-latest`（`PRISM_MACOS=required`）上的 `platforms/macos/` 宿主与 `scripts/test-native-hosts.sh`。
- **应有结果**：
  1. 禁用原生控件扫描通过（`platforms/macos/` 宿主代码中零出现 `NSTextField`/`NSTextView`/`NSButton`/`NSControl`/`NSScrollView`/`NSTableView`）；
  2. `clang -fobjc-arc -Wall -Wextra -Werror` 零警告编译并链接单一 `spine_native` 归档（`moonbit_init == 1`）；
  3. 通过真实 `NSAccessibility` 接口（`accessibilityChildren`、`accessibilityRole`、`accessibilitySubrole`、`accessibilityTitle`、`accessibilityValue`、`accessibilityFrame`、`accessibilitySelectedTextRange`、`accessibilityFocusedUIElement`）遍历查询 `APP_KIND_COUNTER` 与 `APP_KIND_WORKSPACE` 中的分栏、按钮、虚拟列表可见行、树项与自绘输入框，核验翻转后屏幕坐标与视口逻辑世界坐标精确一致（覆盖 `1x`/`2x` Retina 与滚轮滚动）；
  4. 核验 `NSAccessibilityFocusedUIElementChangedNotification` 焦点变更通知顺序及模态对话框开启期间背景按钮从 `accessibilityChildren` 消失、关闭后恢复；
  5. 触发真实 `accessibilityPerformPress`、`setAccessibilityValue:`、`setAccessibilityFocused:`、`setAccessibilityDisclosed:` 与滚入视口动作驱动 MoonBit 状态变化并同步回读新无障碍值与画面像素更新；
  6. 销毁窗口后 `prism_macos_a11y_live_element_count() == 0`、`ct_live == 0`、`bytes_rc` 严格配对、`runtime_clean == 1`，且 ASan+UBSan 零报错。
- **人口权威来源**：`platforms/macos/prism_macos_*.{h,m}` 源码全集、`APP_KIND_COUNTER` 与 `APP_KIND_WORKSPACE` 在 macOS 宿主暴露的全部 `PrismA11yElement` 实例集合及全局原子存活计数器。
- **信任基**：macOS AppKit `NSAccessibility` 框架、CoreText/Metal/CoreGraphics、Apple Clang `-fobjc-arc -Wall -Wextra -Werror` 与 ASan/UBSan。
- **未知即失败**：`test_macos_host` 必须输出 `MACOS_HOST_PASS` 且 `a11y_live=0`、`ct_live=0`、`runtime_clean=1`；任何未知角色、越界坐标、空元素或非零存活计数均立即终止失败。
- **残余容忍**：`0`（抄录自 Task「价值判断」）。
- **资格化方式**：正向运行 `PRISM_C11=required PRISM_MACOS=required bash scripts/test-native-hosts.sh` 与 ASan+UBSan 构建运行；负向对照——在临时拷贝中注入禁用控件名（如 `NSButton`）验证静态扫描失败，并在测试中核验向已关闭/模态隐藏节点发动作被安全拒绝。
- **真实切片基线运行（`d=0`）**：基线 `bash scripts/ci.sh` 中 macOS 套件 `24` 项通过（`MACOS_HOST_PASS tests=24`），且立项期无头 `NSAccessibility` 探针 `evidence/d0/macos_a11y_probe.txt` 与 `macos_roles_probe.txt` 均通过（`elem_live_after_pool=0`, `roles_verified=13`），单次 macOS 宿主编译运行耗时约 `6s`。
- **结束依据**：上述 6 条应有结果全部绿色、ASan/UBSan 零报错、无未决阻塞缺陷。

### 契约 C-03（对应核心目标 3：Windows `UIAutomation` Provider、`0` COM 泄漏与三平台 CI 合入 `main`）
- **适用条件**：非 Windows 开发机（macOS/Linux）上的静态与头文件边界检查，以及 GitHub Actions `windows-latest`（`PRISM_WINDOWS=required`）+ `ubuntu-latest`（`PRISM_C11=required`）+ `macos-latest`（`PRISM_MACOS=required`）三平台矩阵与 `origin/main` 干净克隆。
- **应有结果**：
  1. 禁用 Win32 控件扫描通过（`platforms/windows/` 宿主代码中零出现 `EDIT`/`BUTTON`/`LISTBOX`/`COMBOBOX`/`RICHEDIT`/`WC_LISTVIEW`/`WC_TREEVIEW`）；
  2. 非 Windows 机上 `prism_windows_a11y.h` 与 `prism_windows_host.h` 通过 C11 & C++17 `-Wall -Wextra -Werror -fsyntax-only`，且静态符号检查覆盖全部必需 `UIAutomation` API 与 COM 计数断言；
  3. 在 `windows-latest`（MSVC `-W4 -WX`）成功编译链接 `oleaut32.lib` + `uiautomationcore.lib` + 单一 `spine_native.lib`（`moonbit_init == 1`），通过真实 `WM_GETOBJECT`（`UiaReturnRawElementProvider`）与 `IRawElementProviderSimple` / `IRawElementProviderFragment` / `IRawElementProviderFragmentRoot` / `IInvokeProvider` / `IValueProvider` / `IExpandCollapseProvider` / `IScrollItemProvider` 遍历片段树、校验物理像素 `BoundingRectangle`（含 DPI 缩放与滚动偏移）与焦点属性、验证 `100,000` 行表格常量级 Provider 数与模态背景隔离、调用 `Invoke`/`SetValue`/`Expand`/`Collapse`/`ScrollIntoView` 驱动 MoonBit 状态更新并回读新值、`UiaRaiseAutomationEvent` 焦点通知计数与顺序精确；
  4. 销毁窗口且释放测试持有的 COM 接口后，全局自定义 COM Provider 存活计数严格归零（`uia_live=0`、`dw_live=0`、`bytes_rc` 严格配对、`runtime_clean=1`）；
  5. PR 转正后 GitHub Actions `ubuntu-latest`/`macos-latest`/`windows-latest` 三平台矩阵对最新合并前提交全绿，经 `gh pr merge native-accessibility --merge` 合入 `main`，并在 `origin/main` 干净克隆上完成全部本地门禁与三平台 CI 原始日志核验。
- **人口权威来源**：`platforms/windows/prism_windows_*.{h,cpp}` 源码全集、Windows 宿主创建的全部自定义 COM Provider 实例（由 `InterlockedIncrement`/`InterlockedDecrement` 全局原子计数追踪）、GitHub Actions 三个矩阵作业集合（`ubuntu-latest`, `macos-latest`, `windows-latest`）。
- **信任基**：Windows SDK `<uiautomation.h>`/`uiautomationcore.lib`/`oleaut32.lib`、MSVC `cl.exe -W4 -WX`、GitHub Actions 官方运行器与 `gh` CLI API。
- **未知即失败**：任何未处理的 `WM_GETOBJECT`、COM `HRESULT` 失败、未知角色、`uia_live != 0` 或任一 CI 矩阵平台未达 `success` 均判失败。
- **残余容忍**：`0`（抄录自 Task「价值判断」）。
- **资格化方式**：正向运行非 Windows 静态门禁 + GitHub Actions 三平台矩阵 + `origin/main` 干净克隆复验；负向对照——核验禁用 Win32 控件扫描能拒绝注入的 `"BUTTON"`，并在 Windows 宿主测试中核验向已断开/模态隐藏 Provider 调用 `Invoke`/`SetValue` 返回 `UIA_E_ELEMENTNOTAVAILABLE` 且不触发业务回调。
- **真实切片基线运行（`d=0`）**：基线 `WINDOWS_STATIC_OK` 通过；依据 `Q-05` 实测（`docs/native-ime-and-workspace-host/retro.md`），`windows-latest` MSVC 构建与全量测试墙钟约 `3–4m`，三平台完整 CI 轮询（无拥堵 `5–8m`，遇 `macos-latest` 拥堵 `24–70m`）。
- **结束依据**：上述 5 条应有结果全部绿色，PR 已合入 `main` 且 `origin/main` 干净克隆最终核验通过。

## 6. 圈计划

| 里程碑 | 状态 | 可观察结果 | 覆盖要求 | 前置 | 验收命令 | 退休风险 | 进度量与估算 |
|---|---|---|---|---|---|---|---|
| **M-01**（竖切：同构 `src/a11y/` + `src/wire/` + `src/app/` 集成 + `src/spine_native/` + `platforms/shared/` C11 镜像树与往返） | 已完成 | `src/a11y/` 单向无环同构建成，`APP_KIND_COUNTER` 与 `APP_KIND_WORKSPACE` 暴露完整 13 角色/5 动作/世界包围盒/模态隔离/十万行常数上界增量补丁，`A11yUpdate` & `A11yAction` 打通 C-FFI 与共享 C11 镜像树并开启草稿 PR 预热 `ubuntu-latest` CI | `R1`, `R2`, `R3` | 无 | `bash scripts/ci.sh`（三后端 + `PRISM_C11=required` + ASan/UBSan） | `R-03` | `未达成的编号要求项(down)`：`6 -> 3`；预计 `2–3` 圈（2 主步 + 1 余量） |
| **M-02**（macOS `NSAccessibility` 真实原生读屏与动作闭环） | 已完成 | `platforms/macos/` 挂载 `NSAccessibilityElement` 树，通过真实 `NSAccessibility` API 遍历 `APP_KIND_COUNTER` & `APP_KIND_WORKSPACE`、校验 `1x`/`2x` 翻转后 `accessibilityFrame` 与滚动同步、模态背景隔离、焦点通知及动作回写，销毁后 `a11y_live==0`、`ct_live==0`、ASan/UBSan 零报错 | `R4` | `M-01` | `PRISM_C11=required PRISM_MACOS=required bash scripts/test-native-hosts.sh` + `bash scripts/ci.sh` + ASan/UBSan | `R-04` | `未达成的编号要求项(down)`：`3 -> 2`；预计 `1–2` 圈（1 主步 + 1 余量） |
| **M-03**（Windows `UIAutomation` Server-Side Provider、三平台 CI 全绿与 PR 合入 `main`） | 已完成 | `platforms/windows/` 实现 COM UIAutomation Server-Side Provider + `WM_GETOBJECT` + 物理 DPI `BoundingRectangle` + `Invoke`/`SetValue`/`ExpandCollapse`/`ScrollIntoView` + `0` COM 泄漏，三平台 GitHub Actions CI 全绿并 `gh pr merge native-accessibility --merge` 合入 `main`，`origin/main` 干净克隆最终核验通过 | `R5`, `R6` | `M-02` | `bash scripts/ci.sh` + GitHub Actions 三平台矩阵全绿 + `origin/main` 干净克隆全量核验 | `R-05`, `R-06` | `未达成的编号要求项(down)`：`2 -> 0`；预计 `2–3` 圈（2 主步 + 1 余量） |

### 初始步划分（按「步的大小」）
- **M-01.1**：新建 `src/a11y/`（13 角色、5 动作、状态位、UTF-16 选区、容器行数元数据、`OwnerScope` 自动清理、`@locus` `local_to_world_rect`、`O(|Δ_a11y|)` 差分、模态背景隔离、`A11yDiagnostics::is_clean()` 与全量三后端单测）并扩展 `src/wire/`（`A11yUpdate` 与 `HostEvent::A11yAction` tag 23 编解码与严格边界单测），运行 `bash scripts/update-mbti.sh` 与 `bash scripts/ci.sh` 全绿并提交检查点。
- **M-01.2**：将 `src/a11y/` 完整接入 `src/app/`（`AppSession`、`ViewCtx`、`counter_app_root`、`workspace_app_root`、`VirtualHost` 增量/十万行上界/模态隔离/动作闭环单测）、`src/spine_native/`（`prism_window_a11y_vtable_t` 导出与防重入）与 `platforms/shared/`（`prism_wire.c`、`prism_a11y_tree.{h,c}` 共享增量镜像树、`prism_spine_bridge.c`、`test_c11_roundtrip.c` 完整往返与畸形包测试），更新 `scripts/test-native-hosts.sh` 纳入 `prism_a11y_tree.c`，运行 `bash scripts/ci.sh` 全绿、推送分支并创建草稿 PR，标记 `M-01` 为 `待审`。
- **M-02.1**：在 `platforms/macos/` 实现 `PrismA11yElement : NSAccessibilityElement`、`PrismHostView` 无障碍协议方法、13 角色/subrole 映射、屏幕左下角坐标翻转、模态隔离、`NSAccessibilityFocusedUIElementChangedNotification` 焦点通知与 `Press`/`Focus`/`SetValue`/`ExpandCollapse`/`ScrollIntoView` 动作闭环，在 `platforms/macos/test_macos_host.m` 与 `scripts/test-native-hosts.sh` 接入 `APP_KIND_COUNTER` & `APP_KIND_WORKSPACE` 全量无障碍实测（含 `1x`/`2x`、滚轮滚动、十万行常数上界、动作回写与 `0` 存活元素清零），运行 `bash scripts/ci.sh` 与 ASan/UBSan 全绿，提交推送并标记 `M-02` 为 `待审`。
- **M-03.1**：在 `platforms/windows/` 实现 COM UIAutomation Server-Side Provider（`prism_windows_a11y.{h,cpp}` + `prism_windows_host.cpp` `WM_GETOBJECT` `UiaReturnRawElementProvider` + DPI 物理屏幕 `BoundingRectangle` + `UiaRaiseAutomationEvent` + `IInvokeProvider`/`IValueProvider`/`IExpandCollapseProvider`/`IScrollItemProvider`/`IGridProvider`/`IGridItemProvider` + `UiaDisconnectProvider` + 全局 COM 存活计数 `0` 泄漏断言），补充 `platforms/windows/test_windows_host.cpp` 与 `scripts/test-native-hosts.sh`（增加 `oleaut32.lib`/`uiautomationcore.lib` 与非 Windows 头文件/静态边界检查），推送草稿 PR 并在 `windows-latest` CI 实测全绿。
- **M-03.2**：合并最新 `origin/main`（`git fetch origin && git merge --no-edit origin/main`），本地 `bash scripts/ci.sh` 全绿后推送，将 PR 转正（`gh pr ready native-accessibility`），轮询确认 GitHub Actions `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台矩阵全绿，执行 `gh pr merge native-accessibility --merge` 合入 `main`，整理全部三平台 CI 与合入证据，标记 `M-03` 为 `待审`。

### 量反映不了的完成条件（验收者逐圈核对）
- 无障碍包围盒与场景渲染实际位置在 `1x`/`2x`/`1.25x` 及滚轮滚动/分栏拖拽下零错位；
- 双端宿主代码中严格零出现禁用原生业务子控件；
- `A11yUpdate` 与 `HostEvent::A11yAction` 严格遵守 `#borrow`/`#owned`、`moonbit_make_bytes_raw`/`moonbit_decref` 配对与回调零重入；
- `M-03` 最终必须通过 GitHub Actions 三平台真实运行器全绿合入 `main`，不可仅以非 Windows 静态检查替代 `windows-latest` 实测。

## 7. 估算与硬预算

- **预计总圈数**：`C = 8`（5 个主开发步 + 3 圈余量用于对抗审查缺陷修复或 `windows-latest` 首次 COM/UIA 实测微调）。
- **估算依据与单位成本**（引用 `Q-05` `docs/native-ime-and-workspace-host/retro.md` 实测值 + 本任务 `d=0` 实测）：
  - 本地全量 `bash scripts/ci.sh`：`18s`；
  - 工作者纯本机单步主开发：中位 `15m`（含远端三平台 CI 轮询时约 `20–70m`，受 `macos-latest` runner 容量影响）；
  - 工作者单次缺陷修复续用：中位 `4m`；
  - 独立验收者单圈（含干净克隆 + 全量门禁 + ASan/UBSan 对抗探针）：中位 `5m`；
  - 历史复评率：`0 / 8 = 0.0`；
  - 下一次估算核对点：`M-01` 验收完成后，依据 `M-01` 实际圈数与缺陷卡片密度核对剩余 `M-02`/`M-03` 估算。
- **硬预算**：
  - 外部付费验证限额：`0 美元`（来源：Task「价值判断」；已用量：`0 美元`）。
  - 圈数/墙钟无硬截止限额（遵循「资源等待不结束轮次」）。
