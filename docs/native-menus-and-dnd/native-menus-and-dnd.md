```text
status: 实现中
design-round: 0/3
cycle: 3/6
current-milestone: M-03
milestones: 2/3
risks: 4/6
progress: 未达成的编号要求项(down): 6, 5, 3, 2
reentries: 0
next-step: M-03.1：实现 Windows 原生 HMENU/CreateAcceleratorTableW/WM_COMMAND 与 COM IDropTarget 闭环（platforms/windows/prism_windows_menu.{h,cpp}、prism_windows_dnd.{h,cpp}、prism_windows_host.{h,cpp}、test_windows_host.cpp），更新 scripts/test-native-hosts.sh 门禁并在草稿 PR #6 三平台 CI（含 windows-latest）实测全绿以退休 R-04 与 R-05
```

# 设计文档：`native-menus-and-dnd`（Q-07 桌面原生应用菜单栏与操作系统级拖放路由闭环）

## 1. 背景与基线

- **任务来源**：队列 `/Users/draco/Work/fluxionlab/prism/main/docs/prism/prism.md` 中的 **Q-07（`native-menus-and-dnd`）**，需求文档见 [`native-menus-and-dnd-task.md`](native-menus-and-dnd-task.md)。
- **基线 Git Revision 与工作树状态**：
  - 分支与提交：`native-menus-and-dnd` @ `e8ce15c86f9be89e2287739f906e3e0eee24a891`（与 `origin/main` 一致，初始工作树干净）。
  - 工具链版本：`moon 0.1.20261207 (454d7df 2026-12-07)`、Node `v26.13.0`、Apple Clang `21.0.0 (clang-2100.4.1.1)`、macOS arm64。
  - 只读上游依赖：`.deps/delta`、`.deps/layout`、`.deps/locus` 保持零修改。
- **已有测试基线**（本轮实测通过，见 [`evidence/d0/e2_slice_benchmark.txt`](evidence/d0/e2_slice_benchmark.txt)）：
  - `bash scripts/ci.sh` 全绿（耗时 `19s`）：Native `150/150`、JS `147/147`、Wasm-GC `147/147`、C11 roundtrip `23/23`（`bytes_rc=158/158`、`a11y_live=0`、`runtime_clean=1`）、macOS host `27/27`（`bytes_rc=290/290`、`a11y_live=0`、`ct_live=0`、`runtime_clean=1`）、Windows static checks `WINDOWS_STATIC_OK`。
- **源码与立项最小实验核实**：
  - `@locus.hit_test`（`.deps/locus/src/input/hit_testing.mbt#L328-L422`）已原生执行 `visible` 门控、`PointerEvents` 短路、`W_self`/`W_children` 逆变换（自动叠加外层滚动偏移 `scroll_offset`）以及 `vis.clip().contains_local_point(local_pos)`（含 `ClipShape::RoundedRect`）后代裁剪，并返回 root-to-target 的完整 `node_path()`。
  - `APP_KIND_WORKSPACE` 现有节点规模为 `active_scopes=812 (<900)`、`active_layout_nodes=306 (<350)`、`active_scene_nodes=337 (<400)`、`a11y peak_elems=118 (<=160)`；左分栏现有 11 个可见树节点下方在默认 `1000x600` 视口下留有充裕空间，且既有测试未硬编码 `tree_mounted_count`。
  - **实验 E1（macOS 无头 `NSMenu` + `NSDraggingDestination` 实测）**（[`evidence/d0/e1_macos_menu_dnd_probe.txt`](evidence/d0/e1_macos_menu_dnd_probe.txt)）：在无头 macOS 上证实 `NSApp.mainMenu` + `[menu setAutoenablesItems:NO]` 可精确维持 `enabled=NO` 与 `state=NSControlStateValueOn`；`[mainMenu performKeyEquivalent:]` 对启用项触发 action（`calls=1`）、对禁用项 0 触发（`calls` 保持 `1`，注意其返回值仍为 `YES` 因 AppKit 吞掉命中禁用项的快捷键）；flipped `NSView` 下 `convertPoint:[sender draggingLocation] fromView:nil` 将窗口左下角 `(250, 450)`（高 600）精确转为左上角 `(250, 150)`；真实 `NSPasteboard` 完整往返中文路径 `/tmp/测试目录/报告_😀.txt` 与 Unicode 文本 `你好🚀Prism`，销毁后自定义 target 计数严格归零（`live_targets=0`）。

## 2. 目标与完成定义

| Task 目标 / 编号要求 | 承重关系 | 确立方式 |
|---|---|---|
| 核心目标 1：声明式响应式原生菜单与加速键双端同步 | — | 验收契约 C1（同构三后端 + C11 + macOS `NSMenu` + Windows `HMENU`/`HACCEL`） |
| 核心目标 2：裁剪与滚动感知的操作系统级拖放精确命中路由 | — | 验收契约 C2（`VirtualHost` + macOS `NSDraggingDestination` + Windows COM `IDropTarget` 像素与载荷对照） |
| 核心目标 3：零泄漏资源生命周期与三平台 CI 合入闭环 | — | 验收契约 C3（`is_strictly_clean()` + 双端句柄账本归零 + `scripts/ci.sh` + 三平台 GitHub Actions 全绿合入 `main`） |
| R1：同构 `src/shell/` 包与单向无环依赖边界 | 核心目标 1、2、3 | `src/shell/moon.pkg` 导入边界检查 + `moon check/test`（`native`/`js`/`wasm-gc`）全绿 |
| R2：8B 对齐线协议与共享 C11 菜单镜像/ABI 桥接 | 核心目标 1、2、3 | `src/wire/` 编解码正负单测 + `test_c11_roundtrip`（macOS & Linux `-std=c11 -Wall -Wextra -Werror`）+ C++17 头文件探测 |
| R3：`src/app/` 工作台集成与跨端确定性回放 | 核心目标 1、2、3 | `src/app/` 新增菜单与圆角滚动拖放测试 + 既有 `workspace_test.mbt` / `a11y_integration_test.mbt` 零退化 |
| R4：macOS `NSMenu` 与 `NSDraggingDestination` 实测闭环 | 核心目标 1、2、3 | `platforms/macos/test_macos_host.m` 实测 + `scripts/test-native-hosts.sh`（本机 & `macos-latest` `PRISM_MACOS=required`） |
| R5：Windows `HMENU`/加速键与 COM `IDropTarget` 实测闭环 | 核心目标 1、2、3 | 非 Windows 静态/语法检查 + `windows-latest`（`PRISM_WINDOWS=required`）MSVC 编译运行 `test_windows_host.cpp` 全绿 |
| R6：`.mbti` 同步、上游零污染、三平台 CI 与合入 `main` | 核心目标 3 | `bash scripts/ci.sh` + PR 三平台 CI 全绿 + `gh pr merge --merge` + `origin/main` 干净克隆独立复验 |

- **完成定义**：核心目标 1、2、3 的验收契约全部通过（残余 `0`），风险 `R-01..R-06` 全部 `已退休`，里程碑 `M-01..M-03` 全部 `已完成`，且最终提交已通过三平台 CI 合入 `origin/main` 并在干净克隆上复验通过。

## 3. 决定登记

### D-01：同构子包 `src/shell/` 单向无环边界与双子系统架构
- **结论**：新建 `src/shell/`，其 `moon.pkg`（含测试）仅导入 `fluxionlab/delta`、`fluxionlab/locus`、`fluxionlab/prism/focus`（严禁导入 `src/app` 或任何 `src/*_native`）。子包提供：
  1. `MenuBar`：正 31 位 `MenuItemId` 与唯一正 `MenuCommandId`、支持 `Action`/`Checkbox`/`Submenu`/`Separator` 多级嵌套、平台快捷键 `@focus.ShortcutCombo?`、挂接 `@delta.OwnerScope` 的响应式绑定（`bind_enabled`/`bind_checked`/`bind_title`）与 `disable_in_modal` 标志；`sync(platform~, modal_active~) -> MenuPatch` 输出 O(|Δ_menu|) 增量补丁（含 `effective_enabled = enabled && !(modal_active && disable_in_modal)` 与按平台格式化后的快捷键描述）；`dispatch_command(command_id, modal_active~)` 严格以存活且 `effective_enabled == true`（且无禁用祖先）为门控拦截禁用项。
  2. `DropRouter`：按 `@delta.OwnerScope` 自动摘除的 `DropTarget` 注册表；`handle_drag_enter/over/leave/drop` 直接调用 `@locus.hit_test(scene, world_pos)`（复用其 `visible`、`PointerEvents`、`W_children` 滚动逆变换及 `ClipShape::RoundedRect` 裁剪），按模态隔离过滤，沿 `hit.node_path()` 提取已注册投放目标链并按新旧链 LCA 逆序派发 `DragLeave`、正序派发 `DragEnter`、自深向浅派发 `DragOver` 仲裁 `DropEffect`（`None`/`Copy`/`Move`/`Link`）；提供确定性 `normalize_local_paths`（去 `file://` 前缀与多余/尾随非根斜杠，统一 `\`→`/`，零损保留中文与 UTF-16 代理对）。
  3. `ShellDiagnostics`（`menu_clean && drop_clean`）汇总并接入 `SessionDiagnostics::shell_clean`。
- **理由**：与 `src/a11y/moon.pkg` 一致，彻底遵守单向无环包依赖铁律；复用 `@locus.hit_test` 杜绝二次实现几何裁剪导致的多副本漂移。
- **证据**：`.deps/locus/src/input/hit_testing.mbt#L328-L422`、`src/a11y/moon.pkg`。
- **被否替代方案**：在 `src/shell/` 手工维护投放目标 AABB 列表做点包含测试（无法自动跟随圆角裁剪 `ClipShape::RoundedRect`、旋转变换与滚动容器 `W_children`，会造成隐藏区误命中）。
- **返工后果**：若包依赖方向出错或未复用 `@locus.hit_test`，将导致 `src/app/` 循环依赖编译失败或圆角/滚动裁剪误命中，需重写 `src/shell/` 与 `src/app/` 集成层。

### D-02：8 字节对齐小端二进制协议扩展（`MenuUpdate` `"PRMM"` v1 与 `HostEvent` 24..28）
- **结论**：保持 `PROTOCOL_VERSION = 1` 及既有事件 `1..23`、`FrameCommit`（`"PRMF"`）、`A11yUpdate`（`"PRMA"`）完全向后兼容：
  1. 下行新增 `MenuUpdate`（magic `0x4D4D5250U` `"PRMM"` LE，v1）：32B 头部（`magic, version, total_bytes, seq, flags(FULL_RESET=1, MODAL_ACTIVE=2), root_count, remove_count, upsert_count`）+ `root_ids[root_count]` + `removed_ids[remove_count]` + 8B 零填充 + `upsert_count` 条 8B 对齐 `MenuNodeRecord`（48B 头：`item_id, parent_id, kind, command_id, state_flags(ENABLED=1, CHECKED=2, DISABLE_IN_MODAL=4, EFFECTIVE_ENABLED=8), shortcut_key_code_tag, shortcut_key_arg, shortcut_modifiers, child_count, title_utf16_len, shortcut_text_utf16_len, reserved=0` + `children[child_count]` + UTF-16 LE 串 + 零填充）。
  2. 上行新增 5 个 `HostEvent` 标签：`EVENT_TAG_MENU_COMMAND = 24`（固定 56B，`pointer_id = command_id`, `button = source_tag`）、`EVENT_TAG_DRAG_ENTER = 25`、`EVENT_TAG_DRAG_OVER = 26`、`EVENT_TAG_DRAG_LEAVE = 27`（固定 56B）、`EVENT_TAG_DRAG_DROP = 28`。其中 `25/26/28` 在 56B 头部后紧跟 `text_utf16_len(i32)` + `path_count(i32)` + `text_utf16`（4B 对齐零填充）+ `path_count` 条长度前缀 UTF-16 LE 路径（每条 4B 对齐零填充）+ 尾 8B 对齐零填充；`pointer_id` 存 `allowed_effects_mask`，`button` 存 `data_kind`，`modifiers` 存按键修饰符，`f0=x, f1=y`。
- **理由**：与既有 `A11yUpdate` 与变长 `HostEvent` 保持同一 8B 对齐、严格零填充与长度前缀 UTF-16 LE 风格，无需任何分隔符转义即可无损传输含内嵌 `\0`、中文与 Emoji 代理对的多路径和文本。
- **证据**：`src/wire/pkg.generated.mbti`、`platforms/shared/prism_wire.h`。
- **被否替代方案**：用 `\n` 拼接多个文件路径塞入单字符串字段（若路径或文本含换行符会产生歧义，且无法区分空路径列表与单空字符串）。
- **返工后果**：若二进制布局变更，需同步改写 `src/wire/`、`platforms/shared/prism_wire.{h,c}` 与三端测试。

### D-03：非重入 C-ABI 扩展与 `platforms/shared/prism_menu_tree.{h,c}` 单一权威镜像
- **结论**：
  1. 在 `src/spine_native/spine_abi.h` 中新增可选的每窗口 `prism_window_shell_vtable_t`（`PRISM_WINDOW_SHELL_ABI_VERSION = 1`，回调 `on_menu_update`）及非重入接口 `prism_bridge_window_set_shell_callbacks`、`prism_bridge_window_request_menu_full_reset`、`prism_bridge_window_query_drag_feedback`（返回当前 `drag_active, drop_effect, target_id, last_drop_accepted, last_drop_effect, last_drop_target_id, dropped_path_count, dropped_text_utf16` 等）；在 `prism_session_diagnostics_t` 尾部追加 `shell_clean`。
  2. 在 `platforms/shared/prism_menu_tree.{h,c}` 实现纯 ISO C11 增量菜单镜像状态机（含事务性解码、生命周期钩子、以及单一权威的 `prism_menu_tree_can_invoke_command` 门控），被 macOS 与 Windows 共同消费。
  3. 严格保持 `in_host_callback` 防重入保护：宿主在 `on_menu_update` 内仅更新镜像树与标记脏位，在 `render_frame` / `dispatch_event` 返回后再执行 OS 菜单句柄同步与命令触发。
- **理由**：沿用 `Q-06` `prism_a11y_tree.{h,c}` 已验证成功的单一权威设计，消除双端菜单树合并与模态启用判断漂移。
- **证据**：`platforms/shared/prism_a11y_tree.h`、`docs/native-accessibility/retro.md#L453`。
- **被否替代方案**：在 ObjC 与 C++ 各自独立解码 `MenuUpdate` 并维护禁用/模态逻辑（高概率出现双端门控分歧）。
- **返工后果**：若未将 `MenuUpdate` 镜像下沉至 `platforms/shared/`，`M-02` 与 `M-03` 会重复实现并易引发双端状态不一致。

### D-04：`APP_KIND_WORKSPACE` 菜单栏与圆角裁剪滚动投放面板布局
- **结论**：直接扩展 `workspace_app_root`（`APP_KIND_WORKSPACE`），保持既有右分栏、分隔线、工具栏、十万行虚拟表格、状态栏与模态对话框坐标 100% 不变：
  1. 挂载响应式多级应用菜单栏（`File`：`New Item`、`Save Workspace`[绑定响应式 `can_save`]、分隔线、二级子菜单 `Export` -> `Export CSV`；`View`：`Toggle Auto-Save`[Checkbox，绑定响应式 `auto_save_checked`]、`Toggle Save Enabled`、`Reset Split Pane`；`Window`：`Open Confirm Dialog`[模态禁用]、`Dismiss Modal`[模态仍可用]），通过统一 `WorkspaceSnapshot` 字段暴露菜单执行计数、最近命令 ID、当前 `can_save` 与 `auto_save_checked` 状态。
  2. 在左分栏底部划分固定高 `180px` 的圆角裁剪滚动投放面板 `DropDock`（`ClipShape::RoundedRect` 半径 `24px`，水平内边距 `12px`；上方 `VirtualTree` 高度为 `body_h - 180`，在默认 `600px` 窗口下为 `388px`，完整容纳初始 11 项 `308px`）：内含 3 个垂直排列的投放卡片（`drop-files` 接受文件返回 `Copy`、`drop-text` 接受文本返回 `Move`、`drop-hidden` 位于内容下方 `y=220..304` 初始被滚动裁剪隐藏，接受文件与文本返回 `Copy`），卡片通过响应式 `Atom[Bool]` 绑定 `NodeVisual` 背景高亮（仅产生单个卡片微脏区，0 布局求解与 0 文本重测量），且新增 `WORKSPACE_ACTION_SCROLL_DROP_DOCK` / `WORKSPACE_ACTION_REBUILD_MENU` / `WORKSPACE_ACTION_TOGGLE_MENU_SAVE_ENABLED` / `WORKSPACE_ACTION_TOGGLE_MENU_AUTO_SAVE` 支持跨端确定性脚本化测试。
- **理由**：在 `APP_KIND_WORKSPACE` 现有预算内（仅新增 ~4 布局节点、~4 场景节点、0 额外 `OwnerScope`，远低于 `<350` / `<400` / `<900` 与 `a11y<=160` 阈值）即可真实覆盖「带圆角裁剪的滚动分栏工作台」，且无需新建重复业务根。
- **证据**：`src/app/workspace.mbt`、`src/app/workspace_test.mbt#L184-L186`。
- **被否替代方案**：新建独立 `APP_KIND_SHELL_DEMO` 脱离分栏与工作台（不符合 Q-07 要求在带圆角裁剪的滚动分栏工作台中验证菜单、模态焦点与拖放协同）。
- **返工后果**：若 `DropDock` 改变右分栏坐标或突破节点阈值，会破坏既有 Q-05/Q-06 回归测试。

### D-05：macOS 原生菜单同步（`NSMenu`）与 `NSDraggingDestination` 桥接
- **结论**：在 `platforms/macos/` 新增 `prism_macos_menu.{h,m}` 并在 `PrismHostView` 上遵循 `NSDraggingDestination`：
  1. 菜单同步：消费 `prism_menu_tree_t` 增量更新 `NSApp.mainMenu` 及可独立验证的原生弹出 `NSMenu`；所有 `NSMenu` 显式调用 `[menu setAutoenablesItems:NO]` 防止 AppKit 覆写 `enabled = NO`；按 `item_id` 索引持久 `NSMenuItem` 对象，仅对变更项增量更新 `title`、`enabled`（由 `effective_enabled` 驱动）、`state`（`NSControlStateValueOn/Off`）、`keyEquivalent` 与 `keyEquivalentModifierMask`；菜单动作 target 通过自定义计数对象追踪存活实例，点击或 `[mainMenu performKeyEquivalent:]` 触发时先经 `prism_menu_tree_can_invoke_command` 校验再派发 `EVENT_TAG_MENU_COMMAND`；反复重建菜单与销毁窗口时解除 `NSApp.mainMenu` 并清空强引用表，断言 `menu_live=0`（自定义 target 与追踪 `NSMenuItem` 全部释放）。
  2. 拖放接入：`PrismHostView` 调用 `registerForDraggedTypes:@[NSPasteboardTypeFileURL, NSPasteboardTypeString]` 并实现 `draggingEntered:`、`draggingUpdated:`、`draggingExited:`、`performDragOperation:`；使用 `[self convertPoint:[sender draggingLocation] fromView:nil]` 将窗口左下角坐标转为 flipped view 左上角逻辑坐标；从 `[sender draggingPasteboard]` 读取 `NSURL` 文件路径列表（`fileURL.path`）与 `NSPasteboardTypeString` 文本，派发 `DRAG_ENTER`/`DRAG_OVER`/`DRAG_LEAVE`/`DRAG_DROP`，查询 `prism_bridge_window_query_drag_feedback` 映射为 `NSDragOperationNone/Copy/Move/Link` 返回。
- **理由**：实验 E1 已实测验证 `[menu setAutoenablesItems:NO]`、flipped view 坐标转换、`performKeyEquivalent:` 禁用拦截与 ARC 零泄漏。
- **证据**：[`evidence/d0/e1_macos_menu_dnd_probe.txt`](evidence/d0/e1_macos_menu_dnd_probe.txt)。
- **被否替代方案**：依赖 AppKit 默认 `autoenablesItems = YES` 和 `validateMenuItem:` 回调（在无头测试和异步响应状态更新时容易与镜像树状态不同步）。
- **返工后果**：若未设置 `autoenablesItems = NO`，禁用菜单项会被 AppKit 自动重新启用，直接违背零误触发红线。

### D-06：Windows 原生 `HMENU` + 加速键表与 COM `IDropTarget` 桥接
- **结论**：在 `platforms/windows/` 新增 `prism_windows_menu.{h,cpp}` 与 `prism_windows_dnd.{h,cpp}`：
  1. 菜单与加速键：消费 `prism_menu_tree_t`，增量维护窗口 `HMENU`（`CreateMenu`/`CreatePopupMenu`/`InsertMenuItemW`/`SetMenuItemInfoW`/`SetMenu`）与加速键表 `HACCEL`（`CreateAcceleratorTableW`），在 `SetMenuItemInfoW` 精确同步 `MFS_ENABLED`/`MFS_GRAYED`、`MFS_CHECKED`/`MFS_UNCHECKED`；仅将当前有效启用项装入 `HACCEL`（并在 `WM_COMMAND` 路由入口再用 `prism_menu_tree_can_invoke_command` + MoonBit 双重拦截，确保禁用项既不可由 `TranslateAcceleratorW` 也不可由直接 `WM_COMMAND` 触发）；重建与关窗时严格配对 `SetMenu(hwnd, NULL)`、`DestroyMenu`、`DestroyAcceleratorTable`，维护 `hmenu_live_count` 与 `haccel_live_count` 账本归零。
  2. 拖放接入：实现标准 COM `IDropTarget` 对象（`InterlockedIncrement`/`InterlockedDecrement` 原子计数，跟踪 `drop_target_live_count`），在窗口创建时尝试 `OleInitialize(NULL)` + `RegisterDragDrop(hwnd, target)`（若线程已处于非 STA 模式导致 `OleInitialize` 返回 `RPC_E_CHANGED_MODE`，记录 `ole_register_hr` 而不假报成功且不泄漏引用；成功注册则在销窗前严格 `RevokeDragDrop(hwnd)` + `OleUninitialize()`）；`DragEnter/Over/Leave/Drop` 将屏幕 `POINTL` 经 `ScreenToClient` + `/ scale_factor` 转为场景图逻辑坐标，经 `IDataObject::GetData` 读取 `CF_HDROP`（`DragQueryFileW`）与 `CF_UNICODETEXT`（配对 `ReleaseStgMedium`），派发对应 `HostEvent` 并回填 `DROPEFFECT_*`。无头测试通过构造真实计数 COM `IDataObject` 直接调用窗口关联的真实 COM `IDropTarget` 方法，既验证真实 COM 边界与零泄漏又不阻塞于系统 `DoDragDrop` 循环。
- **理由**：与 `Q-06` UIAutomation COM Provider 及 `Q-05` IMM32 薄层模式一致，在 `windows-latest` 非交互式 CI 运行器上可 100% 确定性编译、执行并证明 COM 引用归零。
- **证据**：`platforms/windows/prism_windows_a11y.cpp`、`platforms/windows/prism_windows_host.cpp`。
- **被否替代方案**：仅使用旧式 `DragAcceptFiles` / `WM_DROPFILES`（不支持 `DragEnter`/`DragOver` 实时悬停高亮、光标 `DROPEFFECT` 反馈、也不支持 Unicode 文本拖放）。
- **返工后果**：若 `OleInitialize`/`RegisterDragDrop` 与现有 `CoInitializeEx` 线程公寓模型冲突，将导致注册失败或 COM 泄漏（已列为风险 `R-04` 在 `M-03.1` 实测关闭）。

## 4. 风险清单

| 编号 | 不确定的量 | 依赖它的决定 | 消除方式与分支 | 状态 |
|---|---|---|---|---|
| R-01 | macOS 无头环境下 `NSApp.mainMenu`、`[menu setAutoenablesItems:NO]`、`performKeyEquivalent:` 禁用拦截及 flipped `NSDraggingDestination` 坐标与 ARC 清理是否全部成立 | D-05 | 立项期最小实验 E1（[`evidence/d0/e1_macos_menu_dnd_probe.txt`](evidence/d0/e1_macos_menu_dnd_probe.txt)）已证实全部成立且 `live_targets=0` | **已退休** |
| R-02 | `@locus.hit_test` 是否原生支持 `ClipShape::RoundedRect` 后代裁剪与滚动 `W_children` 逆变换且输出完整 `node_path()` | D-01, D-04 | 立项期核读 `.deps/locus/src/input/hit_testing.mbt#L328-L422` 证实原生支持；将在 `M-01.1` / `M-01.2` 以带圆角裁剪滚动场景的真实单测固化验证 | **已退休** |
| R-03 | `APP_KIND_WORKSPACE` 增补菜单与左分栏 `DropDock` 后是否保持所有既有 Q-05/Q-06 坐标、节点上限（`<350/<400/<900`）与 `a11y<=160` 全绿 | D-04 | `M-01.2` 集成后干净克隆全量实测通过（`scopes=752<900`、`layout=279<350`、`scene=313<400`、`a11y peak_elems=118<=160`，`workspace_test.mbt`/`a11y_integration_test.mbt`/`test_macos_host.m` 零退化） | **已退休** |
| R-04 | `windows-latest` 上 `prism_windows_host.cpp` 当前已调用 `CoInitializeEx`，引入 `OleInitialize` + `RegisterDragDrop` 时是否因 COM 公寓模型冲突返回 `RPC_E_CHANGED_MODE` 或影响现有 UIAutomation COM Provider | D-06 | 在 `M-03.1` 核查现有 `CoInitializeEx` 参数（统一使用 `COINIT_APARTMENTTHREADED` / `OleInitialize`）并推送草稿 PR 到 `windows-latest` 实测；若 UIA 与 OLE 共存 STA 成立则全程验证 `RegisterDragDrop`/`RevokeDragDrop` 返回 `S_OK`；若某测试线程处于 MTA 则记录 `ole_register_hr` 并在 STA 测试线程与直接 `IDropTarget` 路径双验证，同时断言 `drop_target_live=0`、`uia_live=0` | 开放（`M-03` 退休） |
| R-05 | `windows-latest` 无头 `HWND`（隐藏窗口 `WS_OVERLAPPEDWINDOW` 未显示）上 `SetMenu` / `GetMenuItemInfoW` / `TranslateAcceleratorW` / `ScreenToClient` 在不同 DPI 下的精确行为 | D-06 | 在 `M-03.1` 推送草稿 PR 到 `windows-latest` 实测；若隐藏窗口下 `SetMenu` 改变客户区高度影响既有像素坐标，分支为在测试窗口显式通过 `AdjustWindowRectExForDpi(..., bMenu=TRUE, ...)` 补偿窗口外框尺寸，或仅在挂载了菜单的会话按需附着 `HMENU` 并保持像素客户区尺寸恒定 | 开放（`M-03` 退休） |
| R-06 | 共享 `MenuUpdate` / 变长拖放 `HostEvent` 在跨平台 MSVC `-W4 -WX` 与 Clang/GCC `-std=c11 -Wall -Wextra -Werror` 下是否存在对齐、有符号/无符号转换或内存/ASan 边界问题 | D-02, D-03 | `M-01.2` 本机干净克隆 Clang `-std=c11 -Wall -Wextra -Werror` + ASan/UBSan 全绿，且草稿 PR `#6`（`aa3a819`）GitHub Actions 运行 `49643359226` 在 `ubuntu-latest`、`macos-latest`、`windows-latest`（MSVC `-std:c11 -W4 -WX`）三平台矩阵全绿 | **已退休** |

## 5. 验收契约

本任务准入分类为 **A 类**，全部 3 份核心目标契约均由确定性可执行测试与三平台 CI 门禁客观判定，**残余容忍均为 `0`**，未知即失败（任一门禁缺测试、零执行、编译警告或句柄未归零均判失败）。

### 契约 C1（对应核心目标 1：声明式响应式原生菜单与加速键双端同步）
- **人口权威来源**：`src/shell/` 全部菜单与命令类型/状态转移、`src/wire/` `MenuUpdate` 与 `EVENT_TAG_MENU_COMMAND` 编码表、`platforms/shared/prism_menu_tree.{h,c}` 状态机、`platforms/macos/prism_macos_menu.m` 与 `platforms/windows/prism_windows_menu.cpp` 原生菜单/加速键路径。
- **信任基**：MoonBit 1.0 编译器与三后端测试运行器、Apple AppKit `NSMenu`/`NSMenuItem`、Win32 `user32.lib` 菜单/加速键 API、仓库既有 `scripts/ci.sh` 与 GitHub Actions 三平台运行器。
- **未知即失败**：任何非法菜单项类型/无效命令 ID/截断 `MenuUpdate`/禁用项误触发/原生回读与镜像不一致均直接断言失败。
- **残余容忍**：`0`（抄自 Task 价值判断）。
- **资格化方式**：正向（响应式 `enabled`/`checked`/`title` 增量同步、多级子菜单、启用命令与加速键驱动业务更新、模态期间受控项禁用与豁免项可用）+ 负向（禁用项点击/加速键/直接命令均 0 触发、畸形 `MenuUpdate` 事务性拒绝、重复/无效 ID 拒绝）在 `VirtualHost`（三后端）、C11、macOS 与 Windows 宿主全量执行。
- **命令清单与预期结果**：
  - `moon test --target native ./src/shell ./src/wire ./src/app`（0 失败）
  - `moon test --target js ./src/shell ./src/wire ./src/app`（0 失败）
  - `moon test --target wasm-gc ./src/shell ./src/wire ./src/app`（0 失败）
  - `bash scripts/test-native-hosts.sh`（输出 `C11_ROUNDTRIP_PASS`、`MACOS_HOST_PASS`、`WINDOWS_STATIC_OK` 或在 Windows 上输出 `WINDOWS_HOST_PASS`）
- **立项切片实测**（[`evidence/d0/e2_slice_benchmark.txt`](evidence/d0/e2_slice_benchmark.txt)）：
  - 既有子包基准切片：`./src/a11y` 5 次采样 `[66, 62, 64, 64, 64] ms`（中位 `64 ms`）；`./src/{app,wire,focus,widgets}` `80` 用例 `80 passed / 0 failed / 0 unknown`（`native 199ms`、`js 407ms`、`wasm-gc 234ms`）；`test-native-hosts.sh` `50` 用例（C11 `23` + macOS `27`）`50 passed / 0 failed / 0 unknown`（`2897 ms`）。

### 契约 C2（对应核心目标 2：裁剪与滚动感知的操作系统级拖放精确命中路由）
- **人口权威来源**：`src/shell/` `DropRouter`（`DragEnter`/`DragOver`/`DragLeave`/`Drop` + LCA 派发 + `normalize_local_paths`）、`src/wire/` `HostEvent` `25..28`、`src/app/workspace.mbt` `DropDock`、`platforms/macos/prism_macos_host.m`（`NSDraggingDestination`）与 `platforms/windows/prism_windows_dnd.cpp`（COM `IDropTarget`）。
- **信任基**：上游 `@locus.hit_test`（`.deps/locus/src/input/hit_testing.mbt`）、AppKit `NSDraggingDestination`/`NSPasteboard`、Win32/OLE `IDropTarget`/`IDataObject`/`CF_HDROP`/`CF_UNICODETEXT`、仓库既有离屏持久背板像素回读管线。
- **未知即失败**：非有限坐标、畸形载荷、未注册或被裁剪隐藏节点被命中、跨端载荷字节/UTF-16 失配、局部高亮退化为全窗口重绘或移出后像素残留均判失败。
- **残余容忍**：`0`（抄自 Task 价值判断）。
- **资格化方式**：正向（可见投放区命中、`Copy`/`Move` 反馈、局部脏区高亮像素核验、滚动后隐藏区转可见命中、中文路径与四字节 Emoji 代理对文本跨端 100% 一致）+ 负向（`ClipShape::RoundedRect` 圆角外坐标零误命中、被滚动裁剪滚出的隐藏区零误命中、移出投放区与 `DragLeave` 高亮立即清零、模态开启时背景投放区零穿透、不支持的数据类型返回 `DropEffect::None`）。
- **命令清单与预期结果**：同 C1 的三后端测试 + `scripts/test-native-hosts.sh` + GitHub Actions 三平台矩阵。
- **立项切片实测**（[`evidence/d0/e1_macos_menu_dnd_probe.txt`](evidence/d0/e1_macos_menu_dnd_probe.txt) & [`evidence/d0/e2_slice_benchmark.txt`](evidence/d0/e2_slice_benchmark.txt)）：macOS 无头 `NSDraggingDestination` 探针 `1/1` 通过（坐标 `(250,450)->(250,150)`、中文路径与 Emoji 文本全匹配）；全仓同构与原生测试基线 `0 failed / 0 unknown`。

### 契约 C3（对应核心目标 3：零泄漏资源生命周期与三平台 CI 合入闭环）
- **人口权威来源**：全部 MoonBit 子包诊断（`@delta`/`@layout`/`@locus`/`@focus`/`@a11y`/`@shell`）、C11 `bytes_rc` 与菜单镜像账本、macOS `menu_live`/`dnd_live`/`a11y_live`/`ct_live`、Windows `hmenu_live`/`haccel_live`/`drop_target_live`/`uia_live`/`dw_live`、全仓 `pkg.generated.mbti` 与只读上游 `.deps/*`。
- **信任基**：`scripts/ci.sh`、`scripts/check-native-hosts.sh`、GitHub Actions `ubuntu-latest`/`macos-latest`/`windows-latest` 运行器与 Clang ASan/UBSan（验收独立核验）。
- **未知即失败**：任何诊断非 clean、任一存活句柄计数 `!= 0`、`.mbti` 漂移、编译警告、`.deps/*` 污染或任一 CI 平台失败即判失败。
- **残余容忍**：`0`（抄自 Task 价值判断）。
- **资格化方式**：在反复重建菜单、多窗口隔离、多轮拖放与直接关窗（含无下一帧路径）后全量断言诊断与句柄归零，并在 `origin/main` 干净克隆复验及核查三平台 CI 绿色运行记录。
- **命令清单与预期结果**：
  - `bash scripts/ci.sh`（退出码 0，零警告）
  - macOS 输出强制含 `MACOS_HOST_PASS ... menu_live=0 ... a11y_live=0 ct_live=0 runtime_clean=1`
  - Windows CI 输出强制含 `WINDOWS_HOST_PASS ... hmenu_live=0 haccel_live=0 drop_target_live=0 uia_live=0 dw_live=0 runtime_clean=1`
  - GitHub Actions `ubuntu-latest`、`macos-latest`、`windows-latest` 全部 `conclusion=success`。
- **立项切片实测**（[`evidence/d0/e2_slice_benchmark.txt`](evidence/d0/e2_slice_benchmark.txt)）：基线 `bash scripts/ci.sh` `19s` 零警告全绿（`150` native + `147` js + `147` wasm-gc + `23` C11 + `27` macOS + Windows static ok，全部 `0 failed / 0 unknown`）。

## 6. 圈计划

| 里程碑 | 可观察结果 | 覆盖要求 | 前置 | 验收命令 | 退休风险 | 进度量 | 估算圈数与依据 | 量反映不了的完成条件 | 初始步划分 |
|---|---|---|---|---|---|---|---|---|---|
| **M-01**（竖切主干，状态：`已完成`） | `src/shell/` 菜单与 `@locus.hit_test`/LCA 拖放内核、`src/wire/` `MenuUpdate`+拖放事件、`src/app/` 工作台集成（菜单栏 + 圆角裁剪滚动 `DropDock`）、`src/spine_native/` 与 `platforms/shared/prism_menu_tree.{h,c}` + C11 往返全绿并开草稿 PR | R1, R2, R3 | 无 | `bash scripts/ci.sh`（三后端 + C11 + 既有 macOS/Win 静态检查） | R-03, R-06 | `未达成的编号要求项(down)`（`6 -> 3`） | 2 圈（参照 Q-06 M-01 实测 2 步 × 1 圈/步） | `src/shell/moon.pkg` 无反向依赖；既有 Q-05/Q-06 断言零退化；草稿 PR 已建并触发 CI | `M-01.1`：`src/shell/` + `src/wire/` 及三后端测试；`M-01.2`：`src/app/` + `src/spine_native/` + `platforms/shared/`（含 `prism_menu_tree.{h,c}` 与 `test_c11_roundtrip.c`）+ 草稿 PR |
| **M-02**（macOS 原生闭环，状态：`已完成`） | macOS `NSApp.mainMenu`/原生弹出 `NSMenu`/`performKeyEquivalent:` 增量同步与 `PrismHostView <NSDraggingDestination>` 实测闭环（菜单响应、禁用拦截、模态协同、圆角/滚动裁剪拖放命中与局部像素脏区、中文路径/Emoji 载荷、反复重建与关窗零泄漏） | R4 | M-01 | `bash scripts/ci.sh`（含 `PRISM_MACOS=required`、`menu_live=0`、`ct_live=0`、`a11y_live=0`、`runtime_clean=1`） | 无（R-01 已退休） | `未达成的编号要求项(down)`（`3 -> 2`） | 1 圈（参照 Q-06 M-02 macOS 实测 1 步 1 圈） | 禁用菜单项快捷键 0 触发；离屏背板像素局部高亮脏区验证无全屏重绘与移出残留 | `M-02.1`：`platforms/macos/prism_macos_menu.{h,m}`、`prism_macos_host.{h,m}`、`test_macos_host.m` 与 `scripts/test-native-hosts.sh` 更新并全绿 |
| **M-03**（Windows 原生闭环与 PR 合入 `main`，状态：`开放`） | Windows `HMENU`+`CreateAcceleratorTableW`+`WM_COMMAND` 与 COM `IDropTarget` 实测闭环；三平台 GitHub Actions 全绿并合入 `origin/main` 且干净克隆核验通过 | R5, R6 | M-02 | 本机 `bash scripts/ci.sh` + GitHub Actions `ubuntu-latest`/`macos-latest`/`windows-latest` 全绿 + `gh pr merge --merge` + `origin/main` 干净克隆复验 | R-04, R-05 | `未达成的编号要求项(down)`（`2 -> 0`） | 2–3 圈（参照 Q-06 M-03 实测 2 步 + 预留 1 圈缓冲用于 Windows CI 实测修正） | `hmenu_live=0`、`haccel_live=0`、`drop_target_live=0`、`uia_live=0`、`dw_live=0`、`runtime_clean=1`；PR 已合入 `origin/main` 且 `.deps/*` 零污染 | `M-03.1`：`platforms/windows/prism_windows_menu.{h,cpp}`、`prism_windows_dnd.{h,cpp}`、`prism_windows_host.{h,cpp}`、`test_windows_host.cpp`、`scripts/test-native-hosts.sh` 及三平台草稿 PR CI 全绿；`M-03.2`：合并最新 `origin/main`、转正 PR、三平台 CI 全绿后 `gh pr merge --merge` 合入 `main` |

## 7. 估算与硬预算

- **预计总圈数 `C = 6`**：
  - 依据：5 个计划主步（`M-01.1`, `M-01.2`, `M-02.1`, `M-03.1`, `M-03.2`）各预计 1 圈，外加 1 圈缓冲应对 `windows-latest` 首次 COM `IDropTarget`/OLE/Win32 菜单实测可能发现的平台边角问题。
  - 单位成本来源（直接引用 `Q-06` `docs/native-accessibility/retro.md#L458-L465` 实测值与本轮 `e2_slice_benchmark.txt`）：
    - 单步工作者中位墙钟：`12m`（纯本机步 `11–22m`，含 `windows-latest` 远端联调步 `~30m`）；
    - 每圈独立验收中位墙钟：`4m`（含干净克隆 + `bash scripts/ci.sh` `19s` + ASan/UBSan 探针）；
    - 下一次估算核对点：`M-01` 结束（预计第 2 圈结束时核对 `M-01` 实际圈数与单步耗时）。
- **用户硬预算**：
  - 外部付费验证硬上限：**`0 美元`**（来源：Task 价值判断与队列「各项共同约定」）；当前已用量：**`0 美元`**。
  - 无额外时间或圈数硬上限（`C = 6` 仅为估算参照，不触发强制停止）。
