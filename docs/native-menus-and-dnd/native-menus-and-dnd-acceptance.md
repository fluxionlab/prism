# 验收记录：native-menus-and-dnd

## 未闭合缺陷

无未闭合缺陷（`cycle=2` 独立复验 `M-01.2` 检查点 `aa3a8195622b02b486372e505920aa7f3d257500` / 文档提交 `c094085` **接受**；里程碑 **`M-01`** 已标为 **`已完成`**，风险 **`R-03`** 与 **`R-06`** 已标为 **`已退休`**，`current-milestone` 推进至 **`M-02`**）。

## 根因与范围

- **本圈（`cycle=2`，核验 `M-01.2` 及里程碑 `M-01` 待审）独立复验结果**：在 `_build/verify-cycle-2` 干净克隆（checkout `aa3a8195622b02b486372e505920aa7f3d257500`，并核实 `aa3a819..HEAD` 仅含 `docs/native-menus-and-dnd/` 差异；显式传入只读上游路径执行 `ensure-deps.sh`，复验后已彻底删除 `_build/verify-cycle-2`）上全量独立复验通过：
  - **门禁与三后端单测**：`bash scripts/ci.sh` 与 `bash scripts/test-native-host-gate.sh` 退出码均为 `0`（耗时 `25s`）：`moon fmt --check ./src README.mbt.md` 通过；`.mbti` 零漂移；`moon check --deny-warn` 三后端零警告；Native `163/163`、JS `160/160`、Wasm-GC `160/160`；`C11_ROUNDTRIP_PASS tests=27 moonbit_init=1 bytes_rc=184/184 active_sessions=0 active_windows=0 runtime_clean=1 a11y_live=0 menu_live=0`；C++17 `extern "C"` 探针含 `prism_menu_tree.h` 零警告通过；`MACOS_HOST_PASS tests=27 bytes_rc=290/290 a11y_live=0 ct_live=0 runtime_clean=1`；`WINDOWS_STATIC_OK`；三上游 `.deps/{delta,layout,locus}` `git status --porcelain` 全空。
  - **独立 Clang ASan + UBSan 核验**：在 `_build/verify-cycle-2` 上独立以 `-std=c11 -fsanitize=address,undefined -Wall -Wextra -Werror` 编译运行 `test_c11_roundtrip`，零错误输出 `C11_ROUNDTRIP_PASS tests=27 ... bytes_rc=184/184 ... runtime_clean=1 a11y_live=0 menu_live=0`。
  - **`R-03` 实测核验**：`APP_KIND_WORKSPACE` 节点规模实测 `scopes=752 (<900)`、`layout=279 (<350)`、`scene=313 (<400)`、`a11y peak_elems=118 (<=160)`，既有 `workspace_test.mbt`、`a11y_integration_test.mbt`、`test_macos_host.m` 全部零退化 → `R-03` 退休。
  - **`R-06` 远端三平台 CI 实测核验**：独立执行 `gh pr view 6` 与 `gh run view 49643359226` 确认草稿 PR `#6`（`headRefOid == aa3a8195622b02b486372e505920aa7f3d257500`）的 GitHub Actions 运行 `49643359226` 在 `check (ubuntu-latest)`（`152906879522`）、`check (macos-latest)`（`152906875556`）与 `check (windows-latest)`（`152906984051`，MSVC `-std:c11 -W4 -WX`）全部 `conclusion=success` → `R-06` 退休。
- **对抗性审查结论**：逐文件审查 `src/shell/{moon.pkg,dnd.mbt}`、`src/app/{session.mbt,desktop_runtime.mbt,workspace.mbt,shell_integration_test.mbt}`、`src/spine_native/{spine_abi.h,spine_stub.c,spine_native.mbt}`、`platforms/shared/{prism_wire.c,prism_menu_tree.{h,c},prism_spine_bridge.c,test_c11_roundtrip.c}` 与 `scripts/test-native-hosts.sh`：
  - 核实 `DropDock` 圆角裁剪（`r=24px`）三个负例坐标 `(6,390)`、`(214,390)`、`(6,562)` 均严格落于对应投放卡片自身矩形内且严格位于 `24px` 圆角裁切弧外（`dist^2 = 808 / 648 > 576`），`DropDock` 容器本身未注册 `DropTarget`；滚动裁剪、微脏区高亮（`0` 布局补丁、`0` 文本重测量）、模态遮挡、多窗口隔离与零泄漏 teardown 全部成立。
  - 核实 `prism_menu_tree.{h,c}` 事务性校验与祖先+模态门控、`prism_wire.c` 8B 对齐/零填充/防 OOM 边界与 `prism_spine_bridge.c` 全结构体 `memset(..., 0)` 槽位清零均无阻塞性缺陷。
  - 估算核对点（`M-01` 结束）：预计 `2` 圈、实际 `2` 圈完成，单位成本与 `C = 6` 估算一致，无需复评或调整 `C`。

## 下一步要达成的结果

- **目标步**：**`M-02.1`**（里程碑 `M-02`：macOS 原生菜单栏与 `NSDraggingDestination` 实测闭环，覆盖编号要求 **`R4`**，完成后将 `M-02` 标为 **`待审`**）。
- **必须成立的不变量、输入范围与完成条件**：
  1. **macOS 原生菜单栏与加速键同步（R4、契约 C1/C3）**：
     - 接入 `prism_bridge_window_set_shell_callbacks` 与共享单一权威 `prism_menu_tree_t`，在 `render_frame`/`dispatch_event` 返回后（非回调重入期内）将增量 `MenuUpdate` 同步至真实 `NSApp.mainMenu` 及可独立验证的原生弹出 `NSMenu`（含多级子菜单 `File -> Export -> Export CSV`、分隔线、Checkbox `state` 与 `keyEquivalent`/`keyEquivalentModifierMask`）。
     - 显式禁止 AppKit 自动覆写禁用态，确保响应式切换 `enabled: true ↔ false`、`checked: false ↔ true` 及模态 `FocusTrap` 开关实时反映在真实 `NSMenuItem` 属性上；启用菜单项动作点击与 `[mainMenu performKeyEquivalent:]` 均驱动业务状态更新，禁用项（含响应式禁用项与模态期间受控项）点击及快捷键均 **0 触发**，模态豁免项（`Dismiss Modal`）在模态期间仍可触发。
     - 多窗口隔离满足 `N-04`：销毁窗口时仅在 `NSApp.mainMenu` 属于该窗口时才置空，不误清另一存活窗口的菜单栏；反复重建菜单（`>= 5` 次）与全部窗口销毁后，追踪的原生菜单对象计数 `menu_live` 严格归零（`0` 泄漏）。
     - 严禁在 `platforms/macos/` 引入 `NSTextField`/`NSTextView`/`NSButton`/`NSControl`/`NSScrollView`/`NSTableView` 替代窗内自绘控件。
  2. **macOS `NSDraggingDestination` 裁剪与滚动感知拖放闭环（R4、契约 C2/C3）**：
     - `PrismHostView` 遵循 `NSDraggingDestination` 协议并注册文件与文本拖拽类型（`NSPasteboardTypeFileURL`、`NSPasteboardTypeString`），实现 `draggingEntered:`、`draggingUpdated:`、`draggingExited:`、`performDragOperation:`，将 AppKit 视图/窗口坐标正确转换至场景图左上角逻辑坐标，经 `HostEvent 25..28` 路由并返回匹配的 `NSDragOperation`（`None`/`Copy`/`Move`/`Link`）。
     - 在 `APP_KIND_WORKSPACE` 真实 macOS 离屏宿主（含 Metal 与 CoreGraphics 背板像素回读）中自动验证：
       - `DropDock` 圆角裁剪角外整数坐标零误命中（返回 `NSDragOperationNone` 且背板像素无高亮变化）；
       - 滑入可见投放区（`drop-files`/`drop-text`）返回匹配 `NSDragOperationCopy`/`Move`，离屏持久背板像素回读证实卡片高亮绘制生效且脏区面积严格为局部微脏区（远小于全窗口、0 布局补丁与 0 文本重测量）；
       - 移出投放区 / `draggingExited:` 后背板高亮像素立即恢复至基线（无残影）；
       - 初始滚动隐藏区（`drop-hidden`）零误命中，滚动 `DropDock` 后滚出的顶部卡片零误命中而滚入的隐藏区命中并接受投放；
       - 经真实 `NSPasteboard` 投放中文路径与含四字节 Emoji 代理对 Unicode 文本，经 `prism_bridge_window_query_drag_feedback` 与 `prism_bridge_window_read_dropped_path` 回读与 `VirtualHost` 100% 一致；
       - 模态开启期间背景投放区零穿透。
  3. **自动化实测与门禁强化（R4、契约 C3）**：
     - 扩充 `platforms/macos/test_macos_host.m` 覆盖上述全部菜单、加速键、模态协同、多窗口隔离、`NSDraggingDestination` 像素脏区/载荷与反复重建/关窗零泄漏断言，输出强制包含 `menu_live=0`、`a11y_live=0`、`ct_live=0`、`runtime_clean=1`。
     - 更新 `scripts/test-native-hosts.sh` 将新增 macOS 菜单源文件纳入构建清单，并强制校验 `MACOS_HOST_PASS` 输出同时包含 `menu_live=0`、`a11y_live=0`、`ct_live=0`、`runtime_clean=1`。
     - 全量运行 `bash scripts/ci.sh` 与 `bash scripts/test-native-host-gate.sh` 零警告通过（`.mbti` 零漂移、`.deps/{delta,layout,locus}` 零污染），推送分支至草稿 PR `#6` 留存 `evidence/cycle-3/` 证据并将 `M-02` 标为 `待审`。
- **下一圈（`cycle=3`）可二元判定的预期**：
  1. 在干净克隆上执行 `bash scripts/ci.sh` 与 `bash scripts/test-native-host-gate.sh` 全部零警告通过，macOS 原生宿主实测输出包含 `MACOS_HOST_PASS` 且 `menu_live=0`、`a11y_live=0`、`ct_live=0`、`runtime_clean=1`，所有新增菜单与 `NSDraggingDestination` 用例及既有 27 项用例零失败、`.deps/*` 零污染。
  2. `platforms/macos/test_macos_host.m` 实测覆盖真实 `NSApp.mainMenu`/弹出 `NSMenu`/`performKeyEquivalent:` 禁用拦截、多窗口菜单隔离、`NSDraggingDestination` 圆角/滚动裁剪零误命中、离屏持久背板局部高亮像素回读与移出擦除、以及真实 `NSPasteboard` 中文路径与 Emoji 文本跨端一致回读。
  3. 检查点已提交至 `native-menus-and-dnd` 分支，工作者已留存 `docs/native-menus-and-dnd/evidence/cycle-3/` 证据并将 `M-02` 标为 `待审`。
- **预计投入**：工作者活动墙钟约 `18–25m`（参照设计文档 `M-02` 估算 1 步 1 圈）。

## 门禁

- **当前应绿（不得退化）**：
  - `moon fmt --check ./src README.mbt.md`
  - `bash scripts/update-mbti.sh` 且 `git diff --exit-code -- 'src/**/pkg.generated.mbti'`
  - `bash scripts/ci.sh`（当前基线：Native `163/163`、JS `160/160`、Wasm-GC `160/160`、C11 `27/27` `bytes_rc=184/184` `a11y_live=0` `menu_live=0` `runtime_clean=1`、macOS `27/27` `a11y_live=0` `ct_live=0` `runtime_clean=1`、`WINDOWS_STATIC_OK`，`.deps/*` 零污染）
  - `bash scripts/test-native-host-gate.sh`
- **本步（`M-02.1`）完成应绿**：
  - `bash scripts/ci.sh`（全量零警告通过，且 `scripts/test-native-hosts.sh` 强制断言 `MACOS_HOST_PASS` 同时含 `menu_live=0`、`a11y_live=0`、`ct_live=0`、`runtime_clean=1`，macOS 新增菜单与 `NSDraggingDestination` 像素/载荷/零泄漏用例全部通过）
  - `bash scripts/test-native-host-gate.sh`

## 工作者提案

- **本步（`M-02.1`）完成了什么**：
  1. **macOS 原生菜单栏与加速键同步（`platforms/macos/prism_macos_menu.{h,m}`）**：
     - 接入 `prism_bridge_window_set_shell_callbacks` 与单一权威 `prism_menu_tree_t`，在 `on_menu_update` 内仅更新镜像树并记录脏位（零 AppKit/重入调用），在 `render_frame`/`dispatch_event`/`recover_surface`/`live_size_or_scale_change` 返回后由 `prism_macos_menu_flush` 增量同步至真实 `NSApp.mainMenu`（以及可独立构建与触发的原生弹出 `NSMenu`）。
     - 通过追踪子类 `PrismMacosMenu` / `PrismMacosMenuItem` / `PrismMacosMenuTarget` 原子计数全部由 Prism 分配的原生菜单对象（`prism_macos_menu_live_object_count()` -> `menu_live`），全部菜单均显式关闭 `autoenablesItems = NO`，精确同步多级子菜单（`File -> Export -> Export CSV`）、分隔线、`enabled`、`state`（`NSControlStateValueOn/Off`）与 `keyEquivalent`+`keyEquivalentModifierMask`，增量属性更新原地复用同一 `NSMenuItem` 对象（`0` 新建、`0` 全量重建）。
     - 菜单动作与 `performKeyEquivalent:` 统一经 `prism_menu_tree_can_invoke_command` 单一权威门控拦截禁用项、模态禁用项及过期弹出菜单项；遵循 `N-04` 多窗口隔离（`windowDidBecomeKey:` 切换 `NSApp.mainMenu`，销毁窗口仅在 `NSApp.mainMenu == menu->main_menu` 时置空，且同步解绑 `[NSWindow menu]` 与 `windowsMenu`/`servicesMenu`/`helpMenu` 特殊槽位，防止 AppKit 延迟释放导致泄漏）。
  2. **macOS `NSDraggingDestination` 拖放闭环（`platforms/macos/prism_macos_host.{h,m}`）**：
     - `PrismHostView` 遵循 `NSDraggingDestination` 协议并在初始化时注册 `NSPasteboardTypeFileURL` 与 `NSPasteboardTypeString`，实现 `draggingEntered:`、`draggingUpdated:`、`draggingExited:`、`prepareForDragOperation:`、`performDragOperation:` 与 `wantsPeriodicDraggingUpdates`，将 AppKit 窗口左下角坐标经 `convertPoint:fromView:nil` 转换至场景图左上角逻辑坐标，经 `HostEvent 25..28` 路由并返回匹配 `NSDragOperation`（`None`/`Copy`/`Move`/`Link`）。
     - 提供真实隔离 `NSPasteboard` + `PrismHeadlessDraggingInfo` 驱动接口，端到端演练 `PrismHostView` 原生拖放协议与 `prism_bridge_window_query_drag_feedback` / `prism_bridge_window_read_dropped_path` 载荷回读。
  3. **自动化实测与门禁强化（`platforms/macos/test_macos_host.m`、`scripts/test-native-hosts.sh`）**：
     - 新增 4 个 macOS 实测用例（总计 `31/31` 通过），覆盖真实 `NSApp.mainMenu` / 弹出 `NSMenu` / `performKeyEquivalent:` 禁用与模态拦截、多窗口 `N-04` 与 `HostEvent::Close` 立即清零、`APP_KIND_WORKSPACE` 在 `AUTO/Metal` 与 `CG-fallback` 双后端下的圆角裁剪角外零误命中、离屏持久背板局部高亮像素回读（`0` 布局补丁、`0` CoreText 重塑、`< 25000 px^2` 微脏区与 Metal 局部上传）与 `draggingExited:` 字节级无残影恢复、滚动裁剪切换、Retina `2.0x` DPI 缩放拖放、中文路径与四字节 Emoji 代理对载荷精确一致、模态零穿透及 6 轮重建 + 全量重置后 `menu_live=0`。
     - 更新 `scripts/test-native-hosts.sh` 纳入 `prism_macos_menu.m` 并强制校验 `MACOS_HOST_PASS` 同时输出 `menu_live=0`、`a11y_live=0`、`ct_live=0`、`runtime_clean=1`；严禁业务控件替代检查零命中。
- **自查发现与先红后绿修复证据**：
  - 交验前自查新增「在 `prism_macos_host_destroy()` 之前单独派发 `HostEvent::Close` 并立即断言 `menu_live == 0`」与多窗口 `NSWindowDidBecomeKeyNotification` 对照用例，复现到 `FAIL: menu_live == 0 immediately after HostEvent::Close (actual=1 expected=0)`。
  - 根因定位：AppKit 在设置 `NSApp.mainMenu` 后会在存活的 `NSWindow`（`[win menu]`）缓存对该 `NSMenu` 的强引用，直到窗口关闭才释放；同时 `prism_macos_menu_get_stats` 内的 `[NSApp mainMenu]` 读取需包裹在 `@autoreleasepool` 中避免延迟释放。
  - 结构性修复：在 `prism_macos_menu_teardown` 与空菜单栏路径中同步解绑 `[win setMenu:nil]`（仅当 `[win menu] == menu->main_menu`），并在全部子菜单移除/重建路径经 `detach_submenu_from_nsapp_special_slots` 解除 `windowsMenu`/`servicesMenu`/`helpMenu` 关联；复跑同组测试由红转绿（`menu_live=0` 在 `HostEvent::Close` 后立即成立，且 31/31 全绿 + Clang ASan/UBSan 零错误）。
- **实际投入**：活动墙钟约 `13m`（`05:15`–`05:28 +0800`，低于预计 `18–25m`）。
- **对照预期的完成情况**：
  1. `bash scripts/ci.sh` 与 `bash scripts/test-native-host-gate.sh` 全部零警告通过，输出 `MACOS_HOST_PASS tests=31 moonbit_init=1 bytes_rc=362/362 active_sessions=0 active_windows=0 menu_live=0 a11y_live=0 ct_live=0 runtime_clean=1`，`.mbti` 零漂移、`.deps/{delta,layout,locus}` 零污染（证据：`docs/native-menus-and-dnd/evidence/cycle-3/m02_1_ci.txt`、`m02_1_gate.txt`）。
  2. Clang `-fsanitize=address,undefined` 独立编译运行全部 31 项 macOS 宿主测试零错误通过（证据：`docs/native-menus-and-dnd/evidence/cycle-3/m02_1_asan.txt`）。
  3. 里程碑 `M-02` 已标为 **`待审`**，检查点已提交并推送至 `origin native-menus-and-dnd`（草稿 PR `#6`）。
- **进度量本步值及来源**：待验收者独立确认后，`未达成的编号要求项(down)` 预计由 `3` 降至 `2`（`R4` 达成，剩余 `R5`、`R6`）。
- **下一步提案及理由**：提案由验收者独立核验 `M-02`（`待审`），通过后推进至 **`M-03.1`**（实现 Windows 原生 `HMENU`+`CreateAcceleratorTableW`+`WM_COMMAND` 与 COM `IDropTarget` 闭环，更新 `scripts/test-native-hosts.sh`，并在草稿 PR `#6` 上通过 `windows-latest` / `ubuntu-latest` / `macos-latest` 三平台矩阵实测以退休 `R-04` 与 `R-05`）。
- **复评或换量提案**：无（进度与单位成本完全符合估算）。
- **向主 agent 提过的问题及回答**：无。
