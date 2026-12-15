# 验收记录：native-menus-and-dnd

## 未闭合缺陷

无未闭合缺陷（`cycle=3` 独立复验 `M-02.1` 检查点 `f4f2989` / 证据提交 `c06e08a` **接受**；里程碑 **`M-02`** 已标为 **`已完成`**（`milestones: 2/3`），`R4` 全部达成，进度量推进为 `6, 5, 3, 2`，`current-milestone` 推进至 **`M-03`**）。

## 根因与范围

- **本圈（`cycle=3`，核验 `M-02.1` 及里程碑 `M-02` 待审）独立复验结果**：在 `_build/verify-cycle-3` 干净克隆（checkout `c06e08a`，确认 `f4f2989..c06e08a` 仅含 `docs/native-menus-and-dnd/` 差异；显式传入只读上游路径执行 `ensure-deps.sh`，复验结束后已彻底删除 `_build/verify-cycle-3`）上全量独立复验通过：
  - **门禁与全量测试**：`bash scripts/ci.sh`（耗时 `21.6s`）与 `bash scripts/test-native-host-gate.sh` 退出码均为 `0`：`moon fmt --check ./src README.mbt.md` 通过；`.mbti` 零漂移；`moon check --deny-warn` 三后端零警告；Native `163/163`、JS `160/160`、Wasm-GC `160/160`；`C11_ROUNDTRIP_PASS tests=27 moonbit_init=1 bytes_rc=184/184 active_sessions=0 active_windows=0 runtime_clean=1 a11y_live=0 menu_live=0`；`MACOS_HOST_PASS tests=31 moonbit_init=1 bytes_rc=362/362 active_sessions=0 active_windows=0 menu_live=0 a11y_live=0 ct_live=0 runtime_clean=1`（覆盖新增 Test 28–31 及既有 27 项用例零退化）；`WINDOWS_STATIC_OK`；三上游 `.deps/{delta,layout,locus}` `git status --porcelain` 全空。
  - **独立 Clang ASan + UBSan 核验**：在 `_build/verify-cycle-3` 上独立以 `-fobjc-arc -fsanitize=address,undefined -Wall -Wextra -Werror` 编译运行全量 `test_macos_host`（`31/31`），零内存/未定义行为错误且 `menu_live=0`、`a11y_live=0`、`ct_live=0`、`runtime_clean=1`。
  - **远端 CI 核验**：独立 `gh pr view 6` 核实当前 `headRefOid=c06e08ac088f44bf33e2c8f8adb912888bf203b0` 对应的 GitHub Actions 运行 `49651872719` 在 `check (ubuntu-latest)`、`check (macos-latest)`（`PRISM_MACOS=required` 运行全部 31 项 macOS 实测）与 `check (windows-latest)` 全部 `SUCCESS`。
- **对抗性审查结论**：逐文件审查 `platforms/macos/prism_macos_menu.{h,m}`、`platforms/macos/prism_macos_host.{h,m}`、`platforms/macos/test_macos_host.m` 与 `scripts/test-native-hosts.sh`：
  - 核实 `prism_macos_menu_on_update` 严格非重入（零 AppKit 调用），全部 4 个宿主出口（`render_frame`/`dispatch_event`/`recover_surface`/`macos_handle_live_size_or_scale_change`）返回后对称调用 `prism_macos_menu_flush`；全部 `NSMenu` 禁用 `autoenablesItems`；增量更新原地复用 `PrismMacosMenuItem`（`0` 新建、`0` 全量重建）；动作点击、`performKeyEquivalent:`、直接 target 调用与过期弹出 `NSMenu` 统一受单一权威 `prism_menu_tree_can_invoke_command` 门控拦截；`teardown` 立即 `[action_target invalidate]` 并按 `N-04` 仅在归属本窗口时解绑 `NSApp.mainMenu` 与 `[win menu]` 及 `NSApp` 特殊槽位。
  - 核实 `PrismHostView` 遵循 `<NSDraggingDestination>` 并注册 `NSPasteboardTypeFileURL`/`NSPasteboardTypeString`，通过 flipped view + `convertPoint:fromView:nil` 完成窗口左下角到逻辑左上角坐标转换，测试经真实隔离 `NSPasteboard`（配对 `[pb releaseGlobally]`）端到端驱动并在 `AUTO/Metal` 与 `CG-fallback` 双后端与 Retina `2.0x` 实测验证圆角裁剪角外零误命中、滚动裁剪切换、局部微脏区高亮（`0` 布局补丁、`0` CoreText 重塑、`<25000 px^2`）、`draggingExited:` 字节级无残影恢复、中文路径与 Emoji 代理对载荷精确一致及模态零穿透；无禁止的 AppKit 业务子控件替代。
  - 非阻塞备忘（未掩盖当前树中任何成员，不阻塞通过）：`apply_node_properties_to_item` 在未来若同一 `item_id` 不经 `on_item_remove` 而原地由 `Submenu` 变为 `Action` 时，`menu->submenus[@(item_id)]` 要到 `teardown` 才清理；当前树结构均采用单调递增 ID 且节点类型不变，行为完全正确。

## 下一步要达成的结果

- **目标步**：**`M-03.1`**（里程碑 `M-03` 第一步：Windows 原生 `HMENU` + 加速键表与 COM `IDropTarget` 实测闭环，覆盖编号要求 **`R5`** 并通过 `windows-latest` 实测退休风险 **`R-04`** 与 **`R-05`**；本步结束后保持 `M-03` 为 **`开放`**，待 `M-03.2` 完成合并最新 `origin/main` 与 PR 合入后标 `待审`）。
- **必须成立的不变量、输入范围与完成条件**：
  1. **Windows 原生 `HMENU` + `CreateAcceleratorTableW` + `WM_COMMAND` 增量同步（R5、契约 C1/C3、风险 R-05）**：
     - 接入 `prism_bridge_window_set_shell_callbacks` 与共享单一权威 `prism_menu_tree_t`，在 `render_frame`/`dispatch_event`/`recover_device`/尺寸与 DPI 变更返回后（严禁在 `on_menu_update` 回调重入期内调用 Win32 菜单或桥接接口）将增量 `MenuUpdate` 同步至真实窗口 `HMENU`（`CreateMenu`/`CreatePopupMenu`/`InsertMenuItemW`/`SetMenuItemInfoW`/`SetMenu`）与加速键表 `HACCEL`（`CreateAcceleratorTableW`）。
     - 经 `GetMenuItemInfoW` 可实测验证多级子菜单（`File -> Export -> Export CSV`）、分隔线、`MFS_ENABLED`/`MFS_GRAYED`、`MFS_CHECKED`/`MFS_UNCHECKED` 及快捷键文本与镜像树完全一致；响应式切换 `enabled: true ↔ false`、`checked: false ↔ true` 与模态 `FocusTrap` 开关实时增量同步到原生 `HMENU`（非整表重建）并刷新 `HACCEL`。
     - 启用菜单项经 `WM_COMMAND` 与 `TranslateAcceleratorW` 均驱动业务状态更新；禁用项（含响应式禁用项与模态期间受控项）经 `TranslateAcceleratorW` 及直接 `WM_COMMAND` 均 **0 触发**（单一权威 `prism_menu_tree_can_invoke_command` 门控 + MoonBit 双重拦截）；模态豁免项（`Dismiss Modal`）在模态期间仍可触发。
     - **风险 `R-05` 实测验证**：在 `windows-latest` 无头 `HWND` 下核实挂载 `HMENU` 对客户区尺寸与跨 DPI（`1.0x`/`1.5x`/`2.0x`）像素坐标的影响（必要时通过 `AdjustWindowRectExForDpi(..., bMenu=TRUE, ...)` 补偿窗口外框，确保既有 Q-05/Q-06 像素与坐标断言 100% 零退化）。
     - 反复重建菜单（`>= 6` 次）、多窗口隔离与关窗/销毁（含 `HostEvent::Close` 与直接 `destroy`）严格配对 `SetMenu(hwnd, NULL)`、`DestroyMenu`、`DestroyAcceleratorTable`，`hmenu_live == 0` 且 `haccel_live == 0`。
     - 严禁在 `platforms/windows/` 引入 Win32 业务子控件（`EDIT`/`BUTTON`/`LISTBOX`/`COMBOBOX`/`RICHEDIT`/`WC_LISTVIEW`/`WC_TREEVIEW`）替代窗内自绘控件。
  2. **Windows COM `IDropTarget` 裁剪与滚动感知拖放闭环（R5、契约 C2/C3、风险 R-04）**：
     - 实现标准 COM `IDropTarget`（`QueryInterface`/`AddRef`/`Release` 原子引用计数，追踪 `drop_target_live`）并在窗口生命周期内配对 `OleInitialize`/`RegisterDragDrop`/`RevokeDragDrop`/`OleUninitialize`（同步退休 **`R-04`**：核实与现有 `CoInitializeEx(COINIT_APARTMENTTHREADED)` 及 UIAutomation COM Provider 在 `windows-latest` 共存无 `RPC_E_CHANGED_MODE` 冲突且 `uia_live == 0`、`drop_target_live == 0`）。
     - `DragEnter`/`DragOver`/`DragLeave`/`Drop` 将屏幕物理 `POINTL` 经 `ScreenToClient` + DPI 缩放换算为场景图逻辑坐标，经 `IDataObject::GetData` 读取 `CF_HDROP`（`DragQueryFileW`）文件列表与 `CF_UNICODETEXT` 文本（严格配对 `ReleaseStgMedium`），路由 `HostEvent 25..28` 并回填匹配的 `DROPEFFECT_NONE/COPY/MOVE/LINK`。
     - 在 `APP_KIND_WORKSPACE` 真实 Windows 离屏宿主（Direct2D/WARP 持久背板像素回读）中通过真实计数 COM `IDataObject` 驱动窗口关联的真实 COM `IDropTarget` 自动验证：
       - `DropDock` 圆角裁剪（`r=24px`）角外整数坐标零误命中（`DROPEFFECT_NONE` 且背板像素零变化）；
       - 滑入 `drop-files`/`drop-text` 返回 `DROPEFFECT_COPY`/`DROPEFFECT_MOVE`，离屏背板像素回读证实卡片高亮生效、局部微脏区（`0` 布局补丁、`0` DirectWrite 重塑、远小于全窗口）且右分栏像素零变动；
       - `DragLeave` 后背板高亮像素字节级恢复至基线（零残影）；
       - 初始滚动隐藏区 `drop-hidden` 零误命中，滚动 `DropDock` 后顶卡滚出零误命中、`drop-hidden` 命中并接受中文路径（含反斜杠规范化与中文/Emoji 文件名）投放，以及含四字节 Emoji 代理对 Unicode 文本投放，经 `prism_bridge_window_query_drag_feedback` 与 `prism_bridge_window_read_dropped_path` 回读与 `VirtualHost`/macOS 100% 一致；
       - 模态开启期间背景投放区零穿透；高 DPI（如 `2.0x`）下 `ScreenToClient` + 缩放换算与高亮像素精确匹配；
       - 关闭与销毁后 `drop_target_live == 0`、`hmenu_live == 0`、`haccel_live == 0`、`uia_live == 0`、`dw_live == 0`、`shell_clean == 1`、`is_strictly_clean == 1`、`runtime_clean == 1`。
  3. **门禁与三平台草稿 PR CI 实测（R5、N-05、契约 C3）**：
     - 更新 `scripts/test-native-hosts.sh`：将新增 `prism_windows_menu.{h,cpp}` 与 `prism_windows_dnd.{h,cpp}` 纳入 `WIN_REQUIRED_FILES`、Win32 禁止子控件检查、`WIN_CPP_SRCS`、非 Windows C11/C++17 头文件语法探针与静态符号检查；在 `WIN_SYS_LIBS` 补齐 `shell32.lib`（`N-05`）；Windows 实测输出强制断言 `WINDOWS_HOST_PASS` 同时含 `hmenu_live=0`、`haccel_live=0`、`drop_target_live=0`、`uia_live=0`、`dw_live=0`、`runtime_clean=1`。
     - 本机 `bash scripts/ci.sh` 与 `bash scripts/test-native-host-gate.sh` 零警告通过（`.mbti` 零漂移、`.deps/{delta,layout,locus}` 零污染），推送分支至草稿 PR `#6` 并等待 GitHub Actions `ubuntu-latest`、`macos-latest`、`windows-latest`（`PRISM_WINDOWS=required`，MSVC `-std:c++17 -W4 -WX` 编译并实测运行 `test_windows_host.exe` 全绿）三平台矩阵全部 `conclusion=success`，留存 `evidence/cycle-4/` 证据（含 `windows-latest` 完整 `WINDOWS_HOST_PASS` 日志摘要与运行 ID）。
- **下一圈（`cycle=4`）可二元判定的预期**：
  1. 干净克隆上执行本机 `bash scripts/ci.sh` 与 `bash scripts/test-native-host-gate.sh` 全部零警告通过（含新增 Windows 菜单/拖放头文件 C11/C++17 语法与静态协议边界检查 `WINDOWS_STATIC_OK`、macOS `31/31`、C11 `27/27`、三后端同构全绿、`.deps/*` 零污染）。
  2. 草稿 PR `#6` 对应本步检查点提交的 GitHub Actions 三平台矩阵（`ubuntu-latest`、`macos-latest`、`windows-latest`）全部 `conclusion=success`，其中 `windows-latest` 实测输出包含 `WINDOWS_HOST_PASS` 且强制满足 `hmenu_live=0`、`haccel_live=0`、`drop_target_live=0`、`uia_live=0`、`dw_live=0`、`runtime_clean=1`，足以退休风险 `R-04` 与 `R-05`。
  3. 检查点已提交并推送至 `origin/native-menus-and-dnd`，留存 `docs/native-menus-and-dnd/evidence/cycle-4/` 证据（本机 CI 日志 + 三平台远端 CI 运行记录与 `windows-latest` 输出摘要），`M-03` 保持 `开放`。
- **预计投入**：工作者活动开发墙钟约 `25–35m`（不含远端 `windows-latest` GitHub Actions 队列等待时间；参照 `Q-06` `M-03` 实测 `~30m`）。

## 门禁

- **当前应绿（不得退化）**：
  - `moon fmt --check ./src README.mbt.md`
  - `bash scripts/update-mbti.sh` 且 `git diff --exit-code -- 'src/**/pkg.generated.mbti'`
  - `bash scripts/ci.sh`（当前基线：Native `163/163`、JS `160/160`、Wasm-GC `160/160`、C11 `27/27` `bytes_rc=184/184` `a11y_live=0` `menu_live=0` `runtime_clean=1`、macOS `31/31` `menu_live=0` `a11y_live=0` `ct_live=0` `runtime_clean=1`、`WINDOWS_STATIC_OK`，`.deps/*` 零污染）
  - `bash scripts/test-native-host-gate.sh`
- **本步（`M-03.1`）完成应绿**：
  - 本机 `bash scripts/ci.sh` 与 `bash scripts/test-native-host-gate.sh`（全量零警告通过，含新增 Windows 菜单/拖放静态与语法检查）
  - 草稿 PR `#6` GitHub Actions `ubuntu-latest`、`macos-latest`、`windows-latest`（`WINDOWS_HOST_PASS ... hmenu_live=0 haccel_live=0 drop_target_live=0 uia_live=0 dw_live=0 runtime_clean=1`）全部 `conclusion=success`

## 工作者提案

- **本步（`M-03.1`）完成内容**：
  1. **Windows 原生 `HMENU` + `CreateAcceleratorTableW` + `WM_COMMAND` 增量同步（R5、D-06、R-05）**：新增 `platforms/windows/prism_windows_menu.{h,cpp}` 消费共享单一权威 `prism_menu_tree_t`，在 `on_menu_update` 回调内严格零 Win32 调用，在 `render_frame`/`dispatch_event`/`recover_device`/`win_handle_live_size_or_scale_change` 返回后统一 `prism_windows_menu_flush`；通过 `CreateMenu`/`CreatePopupMenu`/`InsertMenuItemW`/`SetMenuItemInfoW`/`RemoveMenu`/`DestroyMenu` 增量维护多级 `HMENU`（原地复用现有 `HMENU` 句柄，`RemoveMenu` 分离后再 `DestroyMenu` 并以原子计数追踪 `hmenu_live` 与 `haccel_live`），按有效启用集合刷新 `CreateAcceleratorTableW` 并在 `WM_COMMAND` 经单一权威 `prism_menu_tree_can_invoke_command` 拦截禁用项与模态受控项。在 `prism_windows_host_attach_hmenu` 中通过 `in_programmatic_resize` 保护 + `AdjustWindowRectExForDpi(..., bMenu, ex_style, dpi)` 与两趟 `GetWindowRect`/`GetClientRect` 外框补偿，保持 `HMENU` 挂载与 `1.0x`/`1.5x`/`2.0x` DPI 切换期间物理客户区尺寸与坐标 100% 精确不变（`wm_size_count == 0`），关闭风险 `R-05`。
  2. **Windows COM `IDropTarget` + OLE/UIA STA 共存拖放闭环（R5、D-06、R-04）**：新增 `platforms/windows/prism_windows_dnd.{h,cpp}` 实现标准原子引用计数 COM `IDropTarget`（`QueryInterface`/`AddRef`/`Release`/`DragEnter`/`DragOver`/`DragLeave`/`Drop`，追踪 `drop_target_live`），配对 `OleInitialize(nullptr)` + `RegisterDragDrop(hwnd, target)` 与销窗前 `RevokeDragDrop(hwnd)` + `detach()`/`Release()` + `OleUninitialize()`；在 `DragEnter`/`DragOver`/`DragLeave`/`Drop` 中通过 `ScreenToClient` + `/ scale_factor` 将屏幕物理 `POINTL` 转为逻辑坐标，经 `IDataObject::GetData` 读取 `CF_HDROP`（`DragQueryFileW`）与 `CF_UNICODETEXT`（严格配对 `GlobalUnlock` 与 `ReleaseStgMedium`），派发 `HostEvent 25..28` 并回填 `DROPEFFECT_NONE/COPY/MOVE/LINK`。实测证实与现有 `CoInitializeEx(COINIT_APARTMENTTHREADED)` 及 UIAutomation COM Provider 在 `windows-latest` 共存无 `RPC_E_CHANGED_MODE` 冲突，关闭风险 `R-04`。
  3. **宿主集成、实测用例与门禁（R5、N-05）**：更新 `platforms/windows/prism_windows_host.{h,cpp}`（`WM_COMMAND` 路由、`prism_bridge_window_set_shell_callbacks`、4 处出口对称 `flush`、`HostEvent::Close` 与 `close_window` 立即 `teardown`/`revoke`、`prism_windows_host_stats_t` 遥测）；在 `platforms/windows/test_windows_host.cpp` 增补 4 项端到端实测（总计 `31/31`，含计数 COM `TestWinDataObject`、`GetMenuItemInfoW` 多级菜单/分隔线/勾选/禁用核验、`TranslateAcceleratorW` + `WM_COMMAND` 启用与禁用/模态拦截、6 轮重建与多窗口隔离、`AUTO` & `D3D11-WARP` 双后端圆角/滚动裁剪与微脏区像素回读、`DragLeave` 零残影恢复、Windows 反斜杠中文/Emoji 路径规范化与 Emoji 文本载荷、`2.0x` DPI 切换与全零句柄泄漏断言）；更新 `scripts/test-native-hosts.sh`（纳入 `prism_windows_{menu,dnd}.{h,cpp}`、补齐 `shell32.lib`、`WIN_REQUIRED_FILES`/禁止子控件检查/C11&C++17 头文件语法探针/静态符号检查，并在 Windows 实测门禁强制断言 `hmenu_live=0`、`haccel_live=0`、`drop_target_live=0`、`uia_live=0`、`dw_live=0`、`runtime_clean=1`）。
- **实际投入**：活动开发墙钟 `11m` + GitHub Actions 三平台 CI 等待 `2.5m`（合计 `13m`，`05:33`–`05:46 +0800`，优于预计 `25–35m`）。
- **对照预期的完成情况**：
  1. 本机 `bash scripts/ci.sh` 与 `bash scripts/test-native-host-gate.sh` 零警告全绿（Native `163/163`、JS `160/160`、Wasm-GC `160/160`、C11 `27/27` `a11y_live=0` `menu_live=0` `runtime_clean=1`、macOS `31/31` `menu_live=0` `a11y_live=0` `ct_live=0` `runtime_clean=1`、`WINDOWS_STATIC_OK` 含 C11/C++17 新增头文件探针、`.deps/*` 零污染；证据：`docs/native-menus-and-dnd/evidence/cycle-4/m03_1_ci.txt`、`m03_1_gate.txt`）。
  2. 草稿 PR `#6` 对应代码检查点 `a355191ff417b695315920a9b60e65fbd2a77d07` 的 GitHub Actions 运行 `49654757782` 在 `ubuntu-latest`（`1m19s`）、`macos-latest`（`1m52s`）、`windows-latest`（`2m21s`，MSVC `-std:c++17 -MT -W4 -WX` 零警告编译链接 `shell32.lib` 并运行 `31/31` 全绿）三平台全部 `SUCCESS`，`windows-latest` 输出 `WINDOWS_HOST_PASS tests=31 moonbit_init=1 bytes_rc=381/381 active_sessions=0 active_windows=0 hmenu_live=0 haccel_live=0 drop_target_live=0 uia_live=0 dw_live=0 runtime_clean=1`（像素高亮 `hl_files=5600, hl_text=6160, hl_hidden=6160` 与 macOS 完全一致；证据：`docs/native-menus-and-dnd/evidence/cycle-4/m03_1_draft_pr_ci.txt`）。
  3. 里程碑 `M-03` 保持 `开放`（待 `M-03.2` 完成合并最新 `origin/main` 与 PR 合入后再标 `待审`）。
- **进度量的本步值及来源**：建议由独立验收者复验后将 `未达成的编号要求项(down)` 记账为 `1`（`R5` 达成，`R-04` 与 `R-05` 退休，仅余 `R6` 合入 `main` 与干净克隆终验），来源为本机 CI 与草稿 PR `#6` 运行 `49654757782` 三平台实测全绿。
- **下一步提案及理由**：推进至 **`M-03.2`**（合并最新 `origin/main`、转正 PR `#6`、等待三平台 CI 全绿后执行 `gh pr merge native-menus-and-dnd --merge` 合入 `main` 并标 `M-03` 为 `待审`，预计墙钟 `10–15m` 含远端 CI）。理由：`R1..R5` 与 `R-01..R-06` 均已有三平台实测证据，只剩最终合入闭环。
- **复评或换量提案**：无（进度与估算完全正常，无需复评或换量）。
- **向主 agent 提过的问题及回答**：无。
- **代码与证据检查点提交**：代码提交 `a355191ff417b695315920a9b60e65fbd2a77d07`（已推送至 `origin/native-menus-and-dnd` 并完成三平台 CI 实测）；本步文档与证据提交紧随其后落盘（仅含 `docs/native-menus-and-dnd/`）。
