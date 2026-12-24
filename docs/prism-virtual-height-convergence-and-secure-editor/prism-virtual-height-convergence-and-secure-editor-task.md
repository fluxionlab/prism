<!-- generated-by: orchestrated-task | template-sha256: b5f663485901 | generated-at: 2026-12-24 -->
# prism 项目画像

## 1. 项目定位

`fluxionlab/prism` 是 FluxionLab 的 L3 Desktop 项目（macOS 与 Windows），目标是把 MoonBit 应用逻辑 AOT 编译为原生代码，以 `@layout.LayoutEngine`、`@locus.SceneGraph` 与 `@locus.PointerRouter` 统一驱动保留模式 2D GPU 场景图渲染桌面高密度界面，并深度接入双端原生窗口、字体塑形、输入法、菜单、剪贴板与无障碍外壳。

**当前已落地 Phase 2 全栈桌面实现、Wave 2 L2 跨层统一与作用域回调收口、双模式原生交互外壳、无需 Fork 外部多包打包流水线与三平台 CI 验收闭环。** 全仓共 11 个 MoonBit 包（10 个三后端同构包 + 1 个原生导出包）与 3 个平台目录：[根包公开接口](../src/pkg.generated.mbti)保持极简同构门面（仅导出 `version()`），与 [`README.mbt.md`](../README.mbt.md) 一起在 `native`、`js`、`wasm-gc` 三后端验证；[同构应用门面](../src/app/pkg.generated.mbti)（含 13 项 `.mount()` 零 `ignore(...)` 视图构建器、MoonBit 图像池 API、采用 `@delta.Scoped*` 作用域安全回调容器与旗舰工作台 `workspace_app_root`）与 8 个同构核心子包（`seam`、`wire`、`focus`、`editor`、`virtual`、`widgets`、`a11y`、`shell`）统一复用四只读上游（`delta`、`layout`、`locus`、`headless`），覆盖 `@layout -> @locus` 权威补丁交接（`ShapedTextId::to_pool_index()`）、`@locus` 零拷贝视图帧编解码（`encode_view` / `decode_frame_view`）、响应式协调、多窗口与焦点/快捷键、委托 `@headless` UAX #29/UTF-16 分词并带横/纵内部滚动与多击选词/选行的自绘文本编辑、委托 `@headless.FenwickHeights` 与 `@headless.TreeKeyProjection` 的 100,000 行窗口化表格/列表/树、委托 `@headless.compute_overlay_layout` 与 `@delta.Scoped*` 的分栏/滚动/右键菜单/悬停提示浮层、无障碍树增量同步、原生菜单与拖放以及内存测试宿主 `VirtualHost`；[原生导出包](../src/spine_native/pkg.generated.mbti)以单一 `foreign_library` 归档（48 个 `#export_name` 符号）与可替换业务入口 [`app_entry.mbt`](../src/spine_native/app_entry.mbt)（默认挂载 `workspace_app_root` 并驱动独立 `prism_demo_app`，同时支持外部多包工程经 [`gen-external-wrapper.mjs`](../scripts/gen-external-wrapper.mjs) 与双端打包脚本零 Fork 消费）暴露可移植 C11 ABI；`platforms/{shared,macos,windows}/` 落地共享 C11 无损 17 类 `@locus` 与 `"PRMI"` 图像协议解码器、四方字形池与 `prism_image_pool` 图像池，以及 macOS（AppKit + CoreText + ImageIO + 双模式屏幕可见 VSync `CAMetalLayer`/CoreGraphics 持久背板 + `NSTextInputClient` + `NSMenu` + `NSAccessibility` + `NSDraggingDestination` + 独立 [`prism_demo_app.m`](../platforms/macos/prism_demo_app.m)）、Windows（Win32 DPI v2 + DirectWrite + WIC + 双模式屏幕可见 VSync DXGI/Direct2D/D3D11 WARP + IMM32 + `HMENU`/`HACCEL` + COM `IDropTarget` + `UIAutomation` + 独立 [`prism_demo_app.cpp`](../platforms/windows/prism_demo_app.cpp)）双端原生宿主与四层 200/250 轮全图元长稳压力套件。[烟测](../src/prism_test.mbt)与[跨仓回归](../src/upstream_contract_test.mbt)持续守卫 L0–L2 四上游接缝不变量。

本文约束项目目标、包边界和验收条件。[桌面架构指南](desktop-architecture-overview.md)记录上游行为、公开门面、C-FFI 与双端接入要点。[统一门禁](../scripts/ci.sh)（内置[文档一致性门禁](../scripts/check-docs.sh)与 Perceus RC 静态审计门禁 [check-rc-cleanup.sh](../scripts/check-rc-cleanup.sh)）与[干净克隆验证脚本](../scripts/verify-clean-clone.sh)自动校验全仓与三平台实测门槛。

## 2. 功能目标

1. 用 MoonBit 静态函数、`ViewCtx` 和 `..` 级联构建器（支持 `.mount() -> Unit` 零警告终结与 `.handle()` 句柄获取，消除 `ignore(...)` 样板）描述视图蓝图。每个持续挂载的逻辑组件实例在独立的 `@delta.OwnerScope` 中构建一次（Run-Once），回调槽位随作用域销毁自动置空防 Perceus RC 引用环，属性跟踪响应式读取闭包，动态列表消费 `RxList` 的 `ListPatch`。同一蓝图可在内存测试宿主与真实桌面上确定性回放。
2. 窗内全部控件（含弹出浮层、右键菜单项文字与提示标签）统一经 `@layout` 求解几何并物化为 `@locus` 保留场景图节点，双端宿主无损解码并光栅化 `@locus` 全部 17 类绘制指令（含线性/径向渐变、贝塞尔矢量路径填充/描边/裁剪、高斯模糊内外阴影与图像）：支持弹性与网格容器、可拖拽分栏（Split Pane）、按钮与悬停提示、平滑滚轮与高密度窗口化列表/表格/树、弹出浮层与右键上下文菜单，以及带内部滚动、多击选词/选行、选区、闪烁光标、撤销栈和系统剪贴板的自绘文本编辑器。
3. 在桌面层建立窗口级键盘导航与快捷键路由：支持 `Tab` / `Shift+Tab` 焦点环（FocusRing）、模态与菜单焦点陷阱（FocusTrap）、列表方向键漫游，以及按平台惯例（macOS `Cmd`、Windows `Ctrl`）匹配的快捷键组合与冒泡拦截。
4. 用 macOS CoreText 与 Windows DirectWrite 实现同步文本测量与光标/选区命中查询，复用 `1..2147483647` 共享塑形句柄直接绘制字形；接入 `NSTextInputClient` 与 Windows `TSF` / `IMM32` 处理组合输入（Marked Text）提交与取消，按场景世界坐标实时定位候选词窗口。
5. 提供可移植 C11 桥接与 macOS、Windows 双模式（屏幕可见 VSync 交换链交互窗口主循环 + 无头 CI 离屏自动化模式）原生宿主外壳：支持首帧平台标识同步、多窗口实例生命周期、VSync 帧合并调度与光标闪烁定时器、实时拖拽缩放（Live Resize）无黑边闪烁、跨显示器 DPI 比例热切换、系统鼠标光标切换、原生应用菜单栏与快捷键、剪贴板/拖放，以及 `NSAccessibility` 与 `UIAutomation` 无障碍语义树增量同步。

### 首期非目标

- 不引入 Electron、系统 WebView、浏览器内核、JavaScript/字节码解释器或虚拟 DOM。
- 不用传统操作系统子控件树（`NSButton` 或 Win32 子 `HWND`）拼装窗内业务界面；窗内控件统一由保留场景图绘制与命中。
- 不重复实现 `@layout` 的盒模型、Flexbox、Grid、测量缓存，或 `@locus` 的场景图、空间索引、脏区合并与指针命中引擎。
- 不跨操作系统线程共享 MoonBit 对象图或同一 `@delta.Runtime`；后台任务只传递独立数据，回到 UI 线程后再进入协调器。

## 3. 技术目标与验收口径

### 增量更新与局部重绘

以实际受影响的响应式绑定、布局求解、场景矩阵更新和脏矩形像素面积衡量工作量，禁止用整树重建或全窗口重绘掩盖局部更新错误。

| 场景 | 必须验证 |
| --- | --- |
| 空闲帧，或仅改单个叶子外观/光标闪烁 | 空闲求解 0 条布局补丁，`DisplayFrame::is_noop()` 跳过绘制；4K 视口下双角微更新保持独立微脏矩形，持久背板仅裁剪清除并重放脏区并集，删除末个图元时（`has_damage() && !has_ops()`）可靠擦除旧像素 |
| 同 key 重排、行高变化或静止指针下滚动/分栏拖拽 | 保留存续实例作用域、键盘焦点与进行中的输入法组合态；静止鼠标下方内容滚动或动画位移时经 `PointerRouter::sync_hover` 精确触发 `Leave` / `Enter` 与光标更新 |
| 固定视口与预取范围，扩大总行数（如 1,000 对比 100,000 行） | 物化的布局节点、场景节点与存活塑形段落数受视口、预取区和显式保留的焦点/编辑行严格上界约束，覆盖头插、变高、反向滚动与焦点行离屏恢复 |

分别统计列表补丁、响应式订阅执行、布局缓存命中与未命中、场景矩阵重算节点数、脏矩形数与重绘面积、协议字节数及原生塑形次数。公开性能数据时须附平台、分辨率、缩放比、刷新率与构建模式。

### 提交、持久背板与生命周期

- 每个窗口每帧至多一次下行帧批量提交（同步文本测量/光标查询及必须当场答复的操作系统输入法/命中回调单独记账）。连续二进制缓冲规定对齐与字节序，不含堆指针；显式标注 `#borrow` / `#owned` 并配对释放，不得跨调用持有借用指针。
- 宿主维护持久背板纹理（Persistent Backing Surface），按脏区并集单次裁剪清除并按序重放绘制指令后再呈现至交换链，杜绝交换链跨帧未定义内容闪烁与重叠脏区重复混合。仅在首帧、窗口尺寸或 DPI 变化、表面丢失及明确拒帧恢复时调用 `mark_full_viewport_dirty()`。
- 布局树、场景图、窗口候选帧与在途 GPU 绘制各自独立记账 `ShapedTextId`，仅当本地与宿主在途使用者全部结束后才物理释放底层 `CTFrame`/`CTLine` 或 `IDWriteTextLayout`。
- 禁止双向强引用环。局部卸载排空后活跃计数回到挂载前基线；窗口与根宿主销毁（含销毁后无下一帧路径）须通过 `@delta`、`@layout` 的 `is_clean()` 与 `@locus` 场景图和指针路由的 `is_strictly_clean()`，且原生字形池、菜单、无障碍节点与平台句柄全部归零。

## 4. 代码职责

`moon.mod` 设置 `source = "src"`。保持 **11 个 MoonBit 包**（10 个同构包 + 1 个原生导出包）与双端原生目录依赖单向无环，按以下边界演进：

| 位置 | 职责与约束 |
| --- | --- |
| `src/` 根包（`fluxionlab/prism`） | 轻量同构门面，仅暴露 `pub fn version() -> String`；与 `README.mbt.md` 一起在 `native`、`js`、`wasm-gc` 上编译测试，严禁导入任何 native 专用包（`src/moon.pkg` 仅在 `for "test"` 段导入同构包供测试与 doctest 使用） |
| `src/seam/` | `@layout -> @locus` 唯一权威补丁交接层（`apply_layout_patches`、`hide_scene_node_and_clear_text`、`layout_shaped_text_to_locus` 委托 `@layout.ShapedTextId::to_pool_index()`），供 `editor`/`virtual`/`widgets`/`app` 共享。纯同构 |
| `src/wire/` | 8 字节对齐小端二进制协议编解码（`HostEvent`、`FrameCommit` 含 `@locus` 零拷贝视图 `encode_frame_commit_view` / `encode_frame_commit_byte_view` 与 `@locus.decode_frame_view`、`A11yUpdate`、`MenuUpdate`、`"PRMI"` 图像增量、64 位代数 `WindowHandle`）。纯同构，不得引入平台 FFI |
| `src/focus/` | 窗口级 `FocusRing`、模态/菜单 `FocusTrap`、按平台惯例（macOS `Cmd` / Windows `Ctrl`）匹配的快捷键路由。纯同构 |
| `src/editor/` | 自绘文本编辑器状态机与视图（委托 `@headless` UAX #29 扩展字素簇与 UTF-16 分词引擎，支持横向/纵向内部滚动、双击选词/三击选行、UTF-16 选区、闪烁光标、撤销/重做、剪贴板、IME 组合态保护）。纯同构 |
| `src/virtual/` | 委托 `@headless.FenwickHeights` / `compute_anchor_scroll_adjustment` 与 `@headless.TreeKeyProjection` 的有界挂载变高 `VirtualList`、多列 `VirtualTable`（实测 100,000 行）与可折叠 `VirtualTree`。纯同构 |
| `src/widgets/` | 委托 `@headless.compute_overlay_layout` 与 `@delta.Scoped*` 回调槽位的可拖拽 `SplitPane`、平滑 `ScrollView`、`OverlayLayer`、带 `@layout` 真实可见文字与柔和模糊阴影的 `ContextMenu` / `Popover` / `Tooltip` 与 `CursorRegistry`。纯同构 |
| `src/a11y/` | 增量无障碍语义树、世界坐标同步与屏幕阅读器动作路由。纯同构 |
| `src/shell/` | 声明式原生 `MenuBar` 差异同步与裁剪/滚动感知 `DropRouter`（跨平台路径规范化）。纯同构 |
| `src/app/` | 公开应用门面（`DesktopApp`、`WindowConfig`、`ViewCtx`、图像池 API 与全部 13 项 `.mount()` 零 `ignore(...)` 正交构建器，采用 `@delta.Scoped*` 与 `@locus.WireEncoder::encode_view`）、旗舰全图元工作台 `workspace_app_root`、多窗口 `DesktopRuntime`、`AppSession` 及确定性内存测试宿主 `VirtualHost` / `MultiWindowVirtualHost`。不得向业务层泄漏内部测试桩或协议字节偏移 |
| `src/spine_native/` | Native C-ABI 导出包，声明 `supported_targets = "native"` 和 `pkgtype(kind: "foreign_library")`，导出 48 个 `#export_name` 平面 C 符号（含首帧平台标识构造 `prism_window_create_app_with_platform`、VSync 事件合并 `prism_window_dispatch_event_only_wire`、单调时钟/定时器/`last_key_handled`、初始窗口配置与 `"PRMI"` 图像池桥接），只绑定可移植 ISO C11 函数表桩；通过 [`app_entry.mbt`](../src/spine_native/app_entry.mbt)（默认挂载 `workspace_app_root`）及外部包装器 [`gen-external-wrapper.mjs`](../scripts/gen-external-wrapper.mjs) 提供可替换业务根入口；每个可执行程序只链接单一最终导出归档（恰好 1 个 `moonbit_init`） |
| `platforms/` | `shared/` 共享 ISO C11 无损 17 类 `@locus` 协议解码、四方 `ShapedTextId` 资源池、`prism_image_pool` RGBA8 图像池、无障碍/菜单镜像与 `#borrow`/`#owned` 桥接层；`macos/` 与 `windows/` 双模式（屏幕可见 VSync 交换链交互窗口 + 离屏自动化）原生宿主工程（AppKit、CoreText、Metal/CoreGraphics、Win32、DirectWrite、Direct2D/D3D11 WARP、IMM32、无障碍、原生菜单、拖放及独立 `prism_demo_app` 留在此层） |

## 5. 编码与修改原则

1. 从增量补丁、状态机、双矩阵坐标或引用账本定位残影、错位、闪烁、输入法断词与卸载残留；只在表面丢失或拒帧等明确恢复路径中重建宿主映射或全量重绘。
2. 顶层项以 `///|` 分隔，公开函数写明完整类型。集合索引、计数与 UTF-16 代码单元偏移用 `Int32`，逻辑像素几何用 `Double`（左上角原点，`+X` 向右、`+Y` 向下）。共享塑形句柄限定在 `1..2147483647`。带 `Eq` 的类型禁存 `NaN`。
3. 代码改动后运行 `bash scripts/update-mbti.sh` 更新并核对本仓 `pkg.generated.mbti` 纳入 Git；严禁手改 `.mbti` 或无包路径裸跑 `moon info`。
4. `.deps/delta`、`.deps/layout`、`.deps/locus`、`.deps/headless` 严格只读，严禁修改仓库外文件。

## 6. 调研入口

先读 [AGENTS.md](../AGENTS.md) 和 [桌面架构指南](desktop-architecture-overview.md)。通过 `bash scripts/ensure-deps.sh` 准备工作区后，核对四个只读上游各自的 `src/**/pkg.generated.mbti` 及 `.deps/layout/docs/l2-architecture-and-seam-contract.md`，记录实际提交 SHA 与工具链版本。

## 7. 测试与分级验收门禁

每步与每个里程碑结束前运行 `bash scripts/ci.sh`（内置 `scripts/check-docs.sh`、`scripts/check-rc-cleanup.sh --self-test`、`scripts/check-rc-cleanup.sh` 与 `scripts/test-external-app.sh`）以及发布验证 `bash scripts/verify-clean-clone.sh`，所有适用门禁须零警告通过。

1. **格式、接口、文档与三后端同构门禁（`scripts/ci.sh`）**：检查 `moon fmt --check ./src README.mbt.md`、`.mbti` 零漂移与未跟踪生成物、[文档与公开接口门禁](../scripts/check-docs.sh)（0 坏链、0 硬编码私有路径、0 骨架残留、根包极简与 `src/app/` 零内部桩泄漏）；全 **11** 包通过 `native` 类型检查与测试（`230/230`），**10** 个同构包与 `README.mbt.md` `mbt check` 同时通过 `js`（`226/226`）、`wasm-gc`（`226/226`）检查与测试（`--deny-warn`），包含覆盖渐变/贝塞尔路径/`PushClipPath`/模糊阴影/图像槽位与可见文字浮层的同构三后端 200 轮全图元长稳压力回归（`src/app/endurance_stress_test.mbt`）；末尾校验四个只读上游（`delta`/`layout`/`locus`/`headless`）工作树零污染。
2. **Perceus RC 跨文件回调清理静态审计门禁（`scripts/check-rc-cleanup.sh`）**：已内置于 `scripts/ci.sh` 与 `scripts/verify-clean-clone.sh`（在三平台 GitHub Actions `ci.yml` 全量执行），先运行 `--self-test` 24 项负向/跨文件/死函数/`@delta.Scoped*` 绑定与 `.clear()` 自检夹具证明判别力（`negative_rejected=19 positive_passed=5`），再按包目录跨文件聚合解析 `src/` 持有闭包或 `@delta.Scoped*` 字段的 `struct`/`enum` 及可达的 `dispose`/`on_cleanup`/`register_*_cleanup` 清理路径（实测 `RC_CLEANUP_PASS files=39 audited_structs=25 closure_enums=2 violations=0 unknown=0`），确保卸载与作用域销毁路径 100% 置空回调防 RC 引用环。
3. **原生门禁分派自测**：[原生门禁](../scripts/check-native-hosts.sh)在检测到 native 专用包、`src/ffi`、`src/*_native`、`platforms/{shared,macos,windows}` 或 `.c`、`.h`、`.m`、`.mm`、`.cpp`、`.swift` 文件时，强制要求非空的 [原生宿主测试脚本](../scripts/test-native-hosts.sh)并执行一次，失败码原样上抛（由 `bash scripts/test-native-host-gate.sh` 自测分派与错误传播）。
4. **单一发布归档、可移植 C11 ABI 往返与外部多包消费验证（`PRISM_C11=required`）**：通过 `moon build --target native --release --output-json ./src/spine_native` 生成单一归档并由 [`scripts/audit-native-symbols.mjs`](../scripts/audit-native-symbols.mjs) 校验恰好 1 个 `moonbit_init` 定义与全部 **48** 个 `#export_name` 导出符号（含 `prism_window_create_app`、`prism_window_create_app_with_platform`、`prism_window_dispatch_event_only_wire`、单调时钟/定时器/`last_key_handled`、初始窗口配置与 `"PRMI"` 图像池桥接）；在 macOS 与 Linux 用 `-std=c11 -Wall -Wextra -Werror`（Windows 用 MSVC `-std:c11 -W4 -WX`）编译链接（含 `platforms/shared/prism_image_pool.c`）并运行 **41 项**往返与 **250 轮全图元跨子系统 OS RSS 稳态长稳回归**，并通过 [`scripts/test-external-app.sh`](../scripts/test-external-app.sh) 在仓库外临时目录验证无需声明 `fluxionlab/headless` 的外部多包消费者打包与端到端执行。
5. **双端真实原生宿主、独立交互 Demo 烟测与干净克隆端到端复现（`PRISM_MACOS=required` / `PRISM_WINDOWS=required`）**：
   - **macOS（本机与 `macos-latest`）**：以 `-fobjc-arc -Wall -Wextra -Werror` 编译运行 **76 项**双模式（屏幕可见 VSync 交换链交互 + 离屏）AppKit + CoreText + ImageIO + Metal/CoreGraphics 真实宿主测试（含全 17 类原语与旗舰工作台像素回读/交互、侧键 `BACK`/`FORWARD`/`MIDDLE` 映射回归、单调时钟 500ms Tooltip 与外部根/窗口配置透传、**200 轮全图元全栈长稳压测**、`CFGetRetainCount` 零异常检查、`cg_image_live=0`/`image_live=0` 与 `mach_task_basic_info` RSS 稳态断言），并链接校验独立 `prism_demo_app`（恰好 1 个 `moonbit_init`）完成 `AUTO/Metal` 与 `CG-fallback Dark` 双烟测，以及外部多包 `.app` 打包与真窗零泄漏集成验证。
   - **Windows（`windows-latest`）**：在 MSVC 环境下以 `-std:c++17 -W4 -WX` 编译运行 **81 项**双模式（屏幕可见 VSync DXGI/WIC + 离屏）Win32 + DirectWrite + WIC + Direct2D/D3D11（无独显 CI 自动启用 WARP 光栅化并执行 `ClearState()+Flush()` 延迟销毁排空）+ IMM32 + UIAutomation + `HMENU`/`HACCEL` + COM `IDropTarget` 真实宿主测试（含真实 `SendMessageW` 多击追踪、首帧 HiDPI 自动探测、`AltGr` 快捷键消费抑制 `WM_CHAR`、CSS 等比圆角胶囊盒像素回读、全 17 类原语与旗舰工作台像素回读/交互、**200 轮全图元全栈长稳压测**、DirectWrite/COM/画刷/图像/交换链终态 100% 归零与 `GetProcessMemoryInfo` `PrivateUsage` 稳态平台断言），并完成独立 `prism_demo_app.exe` 双烟测与外部多包 `.exe` 打包真窗集成验证；非 Windows 开发机本机执行共享 C11 往返与 Windows 宿主源码语法/协议/边界静态校验（`WINDOWS_STATIC_OK`），合入主分支前通过 GitHub Actions 三平台 CI 实测；任何 `required` 平台缺工具、缺产物或零测试均须失败。
   - **独立干净克隆端到端核验**：[干净克隆验证脚本](../scripts/verify-clean-clone.sh)在独立临时克隆上零手工修补完成四上游 `ensure-deps.sh`、`check-docs.sh`、`check-rc-cleanup.sh --self-test`、`check-rc-cleanup.sh`、`ci.sh`（含 `test-external-app.sh`）、以 `.mount()` 零 `ignore(...)` 风格替换 `src/spine_native/app_entry.mbt` 自定义业务根、`moon build --target native --release` 符号表全量核验（`moonbit_init=1`、`48/48` 导出符号）、显式链接 `prism_image_pool.c` 的 C11 往返、本机 macOS 真实启动/点击/像素回读严格零泄漏关闭以及四只读上游工作树零污染复核。

## 共享规范

### 这个任务怎样执行

本任务由一个常驻的**主 agent** 和按需启动的**子 agent** 完成。主 agent 负责架构一致性与交付效率：立项、探路与步编排、派发、答疑与局部决定拍板、执行独立评审与验收者的结论；它不写产品代码，不判定任何成果是否完成，也不审查自己的设计。席位子 agent 有三种角色，上下文与主 agent 和其它子 agent 隔离：

| 角色 | 寿命 | 读什么 | 写什么 | 结论约束谁 |
|---|---|---|---|---|
| 工作者 | 一步（一次工作会话能完成的量），同一步内可被续用 | 本文件、设计文档、验收记录、`next-step` | 代码、检查点提交、`evidence/cycle-<圈号>/`、验收记录末尾的「工作者提案」 | 无；由验收者判定 |
| 验收者 | 一圈，每圈新起 | 本文件、设计文档（含快照 `diff`）、账本、验收记录、最后提交的干净克隆 | 验收记录四个常设段落、进度量、里程碑状态 | 主 agent 与工作者 |
| 独立评审 | 一次调用，每次新起 | 本文件、设计文档、账本、验收记录、运行记录 | 评审账本、设计中受修正的段落、批准快照、状态头 | 主 agent |

此外，主 agent 在立项、答疑或派发前可按需起不占席位的轻量只读子 agent 查核源码事实（只回传 `file:line` 与只读摘要；不改仓及构建/锁状态，不代替最小实验，用量并入当条 `retro.md`）。席位角色之间只通过本文件与下列流程文件交接；任务无人值守：用户的决定在生成时写入 Task，终止时交回用户。

本文件分四类内容：**固定约束**任何角色都不放宽；**交接与账目**是角色之间的接口，连同「设计文档要求」「评审条件」与各角色段的步骤，按原文执行；**概念**是判断用的定义，按原文适用；**方法与经验**写目的与做法，另一种做法更能达到同一目的时可以改用，偏离者在运行记录写明目的怎样仍被满足，由下一个独立角色按目的核对。

### 固定约束

1. **核心目标与质量不变。** 核心目标的结果与质量标准（错误定义、应覆盖对象、残余容忍）、标「承重：核心目标 n」的编号要求、用户明确的范围、权限、资源约束与硬预算、项目权威规则，任何角色都不放宽。证明方法、附加完成条件、决定、风险、进度量、估算与圈计划可依据证据修正（独立评审修正方案、证明方法、计划与估算；验收者在本圈换量、确认契约定义缺陷、按概念 4 取舍编号要求的证明方法）。修正不得靠删去应覆盖的对象、放宽残余、扩大信任基或隐藏失败取得通过。
2. **判断不由被判断的角色做。** 评判自己的成果或自己提出的方法时会偏向方便的结论，与能力无关。因此：工作者不判定自己的成果完成；验收者不信任工作者的结论，自己取得进度数字；主 agent 不审查自己的设计、不对自己的计划判停止或再设计，这些判断交独立评审；验收者与独立评审写要达成什么，不替工作者设计实现；提出证明方法的角色先用实验证明它；作出继续判断的角色写下下一圈可二元判定的预期与预计投入，下一个独立角色先核对。
3. **验收与评审的结论对主 agent 有约束力。** 验收者判「不接受」时主 agent 不得放行；独立评审判「停止尝试」「不可实现」「再设计」时主 agent 照办。主 agent 对结论有异议时，只能带新证据再起一次独立评审，不能自行改判。理由：主 agent 是设计与计划的作者，它能绕过判定者时独立判断只剩形式。
4. **未知不冒充通过，失败不被隐藏。** 判定器识别不了的成员判未知并失败；原因未查明的失败在取得基线证据前按阻塞处理（独立评审按「复评与停止」结束调查的历史失败除外）；无法判断是否阻塞时按阻塞处理；受验证错误影响的通过结论须重新验证。
5. **用户的决定不由循环代做。** 价值判断（残余容忍、抽样策略、付费上限、范围判定、降级分支）只来自 Task。未规定的事项依据任务目标、项目原则与证据决定并记录理由。不扩大授权、不提高硬预算，执行会突破硬预算的工作前停止尝试并记录已用量。继续确实需要改变用户目标、质量、授权或硬约束时停止尝试，写明约束、证据与建议交负责人。
6. **主 agent 的权限边界。** 主 agent 可以：写设计与计划、起轻量只读子 agent 查证事实、派发与续用子 agent、答疑并增修未触及冻结项的同里程碑决定 `D-n`、在上一圈 `接受` 后按「步的大小」拆合待执行步、提前升级工作者模型、主动提请复评、按独立评审结论修订设计、记录与报告。主 agent 不可以：写产品代码或测试、代替验收者预审或验收、改判验收或评审结论、未经独立评审改变**冻结项**（核心目标与价值判断；验收契约；缩减编号要求范围；触及概念 3「返工检验」、使已退休 `R-n` 悬空或推翻账本已闭合 `blocking` 结论的决定；里程碑划分；估算 `C`；停止）。
7. **子 agent 的寿命与隔离。** 工作者按步起，一步结束必须有检查点提交；验收者每圈新起；独立评审每次调用新起。同一工作者只在同一步内、因验收不接受而续用。验收者与独立评审不读工作者的对话记录，不读主 agent 的推理，只读文件。同一时刻一个任务目录只有一个子 agent 在写。
8. **派发前状态落盘。** 主 agent 每次派发前用 runner 写好状态头；每个子 agent 把结论写进自己负责的文件，不只放在返回值里。主会话中断后，新的主 agent 读本文件「主 agent」段、状态头与运行记录最后一条即可继续，不依赖旧会话的上下文。
9. **产品结果优先。** 流程文件服务于交付。记录写结论、证据位置与下一步；不为证明没有改动什么而计算哈希、封存清单或复述未变化的状态与计数。
10. **各角色使用本文件**，不自行同步其它版本；用户明确要求迁移时，保存旧任务、状态与证据，记录修订范围，从指定恢复点继续。

### 交接与账目

#### 文件

- 设计文档：`docs/prism-virtual-height-convergence-and-secure-editor/prism-virtual-height-convergence-and-secure-editor.md`，开头是状态头。
- 评审账本：`docs/prism-virtual-height-convergence-and-secure-editor/prism-virtual-height-convergence-and-secure-editor-review.md`，跨轮追加，不覆盖。
- 验收记录：`docs/prism-virtual-height-convergence-and-secure-editor/prism-virtual-height-convergence-and-secure-editor-acceptance.md`，每圈覆盖，保留四个常设段落（见「验收者」）。
- 运行记录：`docs/prism-virtual-height-convergence-and-secure-editor/retro.md`，每轮追加一条（见「运行记录」）。
- 证据目录：`docs/prism-virtual-height-convergence-and-secure-editor/evidence/`。runner 写的快照在 `evidence/snapshots/<标签>/`（立项 `design-d<d>`，再入 `design-r<n>`，复评 `review-c<c>`，独立评审放行基线 `approved-d<d>` / `approved-c<推进后圈号>`）；立项与再设计的实验输出放 `evidence/d<d>/`，每圈（圈号 `c+1`）的运行输出放 `evidence/cycle-<圈号>/`。
- 可执行参考：`docs/prism-virtual-height-convergence-and-secure-editor/reference/`。

#### 状态头与 runner

设计文档开头维护状态头，字段与取值固定，各角色与项目工具按原样读取：

```text
status: 立项中 | 实现中 | 已完成 | 停止尝试 | 不可实现 | 协议失败
design-round: d/3
cycle: c/C
current-milestone: M-xx
milestones: <已完成数>/<总数>
risks: <已退休数>/<总数>
progress: <进度量名>(<down|up>): v0, v1, ...
reentries: n
next-step: <验收者或独立评审接受的下一步；立项通过时由独立评审写 M-01 的第一步>
```

账目由 `prompt/skill/cycle.mjs` 维护，不手改数字；runner 只记录事实，不判断进展，不触发任何动作：

```bash
node prompt/skill/cycle.mjs docs/prism-virtual-height-convergence-and-secure-editor state set <key> <value>      # 改一个状态头字段
node prompt/skill/cycle.mjs docs/prism-virtual-height-convergence-and-secure-editor snapshot design-d<d>         # 改写设计前存快照
node prompt/skill/cycle.mjs docs/prism-virtual-height-convergence-and-secure-editor diff design-d<d-1>           # 上一快照与当前设计的差异
node prompt/skill/cycle.mjs docs/prism-virtual-height-convergence-and-secure-editor ledger add <id> <blocking|note|out-of-scope> <攻击对象> <后果或内容>
node prompt/skill/cycle.mjs docs/prism-virtual-height-convergence-and-secure-editor ledger set <id> <open|closed|rebutted|note> [说明]
node prompt/skill/cycle.mjs docs/prism-virtual-height-convergence-and-secure-editor progress append <value>      # 记录本圈实测值
node prompt/skill/cycle.mjs docs/prism-virtual-height-convergence-and-secure-editor progress redefine "<量名>(<down|up>)" <value>  # 换量，旧序列保留在 || 之前
node prompt/skill/cycle.mjs docs/prism-virtual-height-convergence-and-secure-editor cycle advance                # c 加一
```

脚本不可用时，手工完成同样的更新并在 `retro.md` 记一行原因。

- `d` 由独立评审在结论为「需要修订」时增加。首次立项第三次修订仍未通过时以 `协议失败` 交回用户，这是本文件唯一的计数终止。
- `c` 由验收者在一圈结束时增加；运行期复评作出结论也计一圈，再设计不另加。
- `C` 是预计总圈数，由立项给出、独立评审依据实测修正并保留旧值；到达它不触发动作。
- `progress` 记录进度量的实测序列；换量用 `progress redefine`，旧序列保留，不跨口径比较。
- `next-step` 是下一步工作的唯一权威；验收记录的「下一步要达成的结果」是它的展开。

里程碑状态只有：`开放`、`待审`（工作者已取得通过证据，等待验收）、`已完成`（验收者独立复验通过）。

#### 派发与 brief

主 agent 派发**验收者与独立评审**时，brief 只含四项：本文件的仓库相对路径、角色名、圈编号或进入方式（首次立项的评审、运行期复评）及「按本文件『<角色>』段执行」，不传对结果、缺陷或结论的预期（防裁判确认派发者假设）。派发**新起的工作者会话**（新步，或同一步换人返工）时，可另附已记入 `retro.md` 的核实事实线索（入口 `file:line`、可用夹具命令、前步已证实的陷阱；换人返工时指明按 `acceptance.md` 未闭合缺陷与锁定范围执行）：凡涉及决定、范围或完成标准的必须落入设计或 `next-step`（禁留盘外口头约定，不代写伪代码），且线索不替代全集普查。

主 agent 在派发时按「模型放置」为该角色指定模型与强度，记入运行记录。

#### 对话边界

- 工作者可以向主 agent 提问并等待回答；主 agent 依据 Task、设计与项目规则（必要时用轻量只读子 agent 核实源码）即时回答。澄清记入运行记录；属未触及固定约束 6 冻结项的局部技术决定或演进时，主 agent 直接更新设计「决定登记」（`D-n`）并在 `retro.md` 记明依据后回答；触及冻结项时，主 agent 不直接回答，先在 `retro.md` 记明问题与证据、置 `next-step` 为「复评：<问题与证据>；恢复点：<当前步与里程碑状态>」并起独立评审（运行期复评），获判 `继续` 时按账本结论回答工作者继续本步，其它结论终止在途工作者并按「执行独立评审的结论」处理。
- 同一步内工作者的多个问题都触及冻结项时，主 agent 先将后续问题追加记入 `retro.md`，再交给同一次在途的独立评审续答；这属于同一次调用，不另起评审，也不另计圈。理由：该评审已经读过本步的证据，续答的成本远低于新起一次评审。
- 主 agent 可以向同一步内运行中或已结束的工作者追加要求，内容限于验收记录「下一步要达成的结果」与「未闭合缺陷」的转述。
- 验收者与独立评审在运行中不与主 agent 对话，只在执行资源不可用而需要主 agent 处理环境时报告资源阻塞。
- 执行环境不支持提问并等待回答时的降级方式：工作者把问题写进运行记录并结束本步，主 agent 把回答写进 `next-step` 后重新起工作者。

#### 资源等待不结束轮次

本轮必需验证（工作者或验收者按本文件规定要运行的验收命令与契约运行）因测试或运行资源暂不可用而未运行或中断时，子 agent 在当前会话内等待，资源可用后继续；不得因等待结束会话、增加 `d` 或 `c`，或判定任务失败。优先使用项目已有的排队机制。等待工具单次返回或排队命令超时不代表等待结束：检查原进程，仍在排队或运行则继续等待，已退出则重新排队。对长驻服务、守护进程或可能进入网络监听/交互等待的可执行文件做前台 CLI 探测（尤其是预期启动报错退出的负向探测）时，必须包裹硬超时（如 `perl -e 'alarm 10; exec @ARGV'`、`timeout` 或工具级超时通知）并确保清理残留子进程，严禁裸跑无超时前台服务导致后台命令永久挂起。本任务自己的运行环境停止时，恢复它是本轮工作。上游依赖未发布、权限未批不是资源等待，是风险清单的条目。用户明确停止或宿主强制中断时，在 `retro.md` 保存当前轮、已完成工作、等待资源、进程与待执行命令；恢复后核对状态并继续同一轮。等待受用户硬预算约束，耗尽时按概念 7 停止尝试。

#### 运行记录

每轮在 `retro.md` 追加一条，只写：轮次与角色；使用的模型与强度；结论；对上一轮预期的逐条核对（命中、未命中或无法判断，及证据位置）；本轮写下的预期与预计投入；偏离某项做法时目的怎样仍被满足；证据位置；本轮用量（执行环境报告的 token 或费用；没有时写「无」）；活动墙钟；下一步。主 agent 派发工作者的事实交底要点、回答工作者问题（问题、回答、增修的 `D-n`），以及期间轻量只读子 agent 核实的 `file:line` 与用量/墙钟（计入硬预算），并入当条记录。不复述未改变的状态、计数与历史。

验收者在本轮记录里为新增、复发或关闭的同类缺陷各留一行，供跨里程碑、跨任务检索。用 `缺陷 | 规则出处 | 机制·模块 | 漏掉的条件 | 卡号及结论 | 证据或修复提交`。同组可合并，已有项目台账时只留检索键和链接。

任务终止时主 agent 补充总结，只记可核对事实：终止状态与原因；立项轮数、圈数与各里程碑最终状态；预期核对的命中情况；账本中阻塞问题、注意事项、驳回与转换为风险的数量；再入次数与原因；实现缺陷与验证缺口数、逃逸类别分布、各「机制·模块」与完成的结构性修改；进度量完整序列；主干既有缺陷及登记；对编号要求的全部取舍、理由与证据位置；各角色的用量合计与实测单位成本（每步工作者墙钟、每圈验收墙钟、复评次数与圈数之比，供下一个任务估算引用）；人工介入次数；对协议的改进建议（最多三项，附证据）。

#### 缺陷卡片

每个实现缺陷在验收记录中写一张卡片：现象、证据、根因机制（取词表）与模块（项目的规范模块根，副本跨模块时写「跨模块」）、能否在任务基线上复现、逃逸证明、逃逸类别、同类普查、补救、阻塞判断与依据；保留当前里程碑的全部卡片。项目画像有「缺陷复盘协议」时用画像的词表与工具。逃逸证明：在修复前的代码上运行工作者声称通过的验收命令与最近的既有测试，记录是未执行、看不到失败、失败被忽略，还是没有相关测试。逃逸类别与补救：

- **A 验证体系缺陷**（验证未执行、被跳过、看不到失败，替身或夹具与真实实现不一致，判定器定义缺部分）：修复验证机制本身，不只增加一个用例。
- **B 用例不足**（机制正常，缺维度或实例）：按「同类一次处理」核对缺失的维度，补足对应的验证。
- **C 其他**（设计未定义该行为、缺陷在第三方或框架）：写明需要的再入或上游修复。

默认机制词表：

| 机制 | 含义 |
|---|---|
| 多副本漂移 | 同一事实或规则在两处以上代码或存储状态中实现或读取，副本之间出现行为或状态差异 |
| 证据归属或范围误差 | 报告、审计、契约核对或交接陈述中，将局部证据外推为全覆盖、错归入口或测试条件，或确定性计数/差集与原件不符 |
| 手工注册表遗漏 | 手工维护的列表、映射、分支或白名单漏项 |
| 跨边界丢字段 | 值在跨越边界（接口、序列化、进程、存储映射、工具输入输出）时丢失或被错误转换 |
| 状态模型缺维度 | 状态模型缺少状态或维度，或把两个状态混为一个 |
| 异步竞态 | 顺序或交错问题：竞态、更新丢失、过期闭包、乱序事件 |
| 生命周期未闭合 | 资源、订阅、租约、计时器或操作没有释放，或没有到达终态 |
| 失败通道丢失 | 错误被吞掉、没有传播、没有呈现，或被错误分类 |
| 性能放大 | 工作量被放大：每次变更全量重建、平方级循环、无界增长 |
| 上游契约不符 | 对外部服务或依赖契约的假设与实际不符 |
| 配置接线 | 配置、环境、构建常量、依赖或进程入口接线错误 |
| 第三方缺陷 | 缺陷位于第三方或框架包内 |
| 其它 | 以上都不是；必须写明理由，下一验收可以重新归类 |

### 概念

1. **主张的三种性质。** **决定**靠论证和同一轮最小实验确立，运行真实路径，手工转写源码逻辑的模型不算。**全称性质**须核清全部适用对象。对能独立确定的性质，用契约中的判定器跑全体。涉及**语义性质**时，将覆盖与裁定分开，按 Task 独立核对。全查逐项裁定，获准抽样时结论限于约定范围。每种用足够的最便宜证据。
2. **判定器。** **人口**由契约指定的结构性权威派生，如类型、注册表、文件全集，不能只取改动文件或待验清单。**归类**须有独立、确定的依据，无法识别或缺少必需裁定时判未知并失败。**信任基**只允许平台有文档的语义和仓库中已在运行的门禁。缺项须补定义并重跑人口。手写清单、选定探针、模式检索和人工审阅均不能代替判定器。程序可核对覆盖、原始状态，以及结论是否与独立审定的结果一致。引用存在或同源副本一致不能证明语义正确。缺少独立判据时，不得为自动验收把语义判断改写成关键词、文案模板或预置答案。
3. **返工检验。** 主张在实现期被证伪会导致重做已完成里程碑、改变方案或跨里程碑接口、执行或撤销不可逆操作、或突破用户明确的硬约束时，才必须在立项期关闭；其余由所在里程碑的验收发现。立项期答不了的量写成风险：该量、依赖它的决定、每种结果预先决定的分支，排进最早的里程碑。
4. **核心目标与编号要求。** 核心目标是任务存在的理由，任一条不成立即任务失败。编号要求描述范围与验收约束；其中的结果、质量与明确约束按固定约束 1 处理，证明方法与附加要求可依据证据取舍：验收者可在本圈取舍并写入验收记录，影响整体方案、验收方法或工作组织的交独立评审，由独立评审把取舍后的口径、理由与证据位置写入设计中该要求下；非核心要求不可达时按 Task 的降级分支。
5. **实现缺陷与验证缺口。** 实现缺陷：要求交付的产品能力或对象不符合设计中有效的要求或 Task。验证缺口：验收方法、辅助检查器、可执行参考或证据不足以支持结论；它们本身是 Task 要求交付的对象时，其错误是实现缺陷。两者补救不同。
6. **阻塞问题**（独立评审审设计时用）。须同时写明攻击的对象（某条 `D-n`、某份契约的字段、某条 `R-n`、某条编号要求的确立方式、某个里程碑的划分或顺序）和后果（返工检验的四种返工之一；某条核心目标不可达；与 Task 明文约束或项目权威规则冲突；或关键技术主张没有验证或验证不真实）。缺一项的是注意事项，记入账本（`note`），不阻塞，不写入设计。已写明理由的取舍与范围判定只凭新证据重开。
7. **继续、停止尝试、不可实现与协议失败。** 继续：存在有依据、值得执行的下一步。停止尝试：找不到这样的下一步，或硬预算已耗尽；不等于不可实现。不可实现：有目标层面的证据证明某条核心目标在明确约束下不可达；实现失败、估算被超过、进度量不动、再入多次都不够。协议失败：首次立项修订三次仍未通过，交回用户澄清任务定义。
8. **阻塞的缺陷。** 验收者对每个缺陷与失败判断是否阻塞当前里程碑，在卡片写明依据。**阻塞（范围内）**，满足任一项：使核心目标、Task 编号要求（按经取舍的口径）或当前里程碑某条结果不成立，或所在内容正是它们要求创建、修改或修复的对象；由本任务的改动造成；位于本任务为当前里程碑新建或修改的产品内容中。**不阻塞（范围外）**：写出核对过的要求句子与不符的理由，按项目画像的缺陷复盘协议登记（缺陷条目、仍失败检查的 owner 与期限、后续 issue），不成为完成条件。**分配**：阻塞的缺陷默认是当前里程碑的完成条件，结果依赖它或独立评审确认时可分配给后续里程碑或独立 issue；已完成的里程碑不重新打开。**原因未定位的失败**：在不含本任务改动的基线检出上以同一机器与配置执行同一检查，出现一次即判不阻塞并登记；达到分支上的次数仍不出现或尚无基线结果时按阻塞处理。代码阅读、`git blame` 与单独重跑通过都不是基线运行或环境证据；只在负载或特定交错下出现的竞态是代码缺陷。

### 方法与经验

每条写目的与做法；另一种做法更能达到同一目的时可以改用，在运行记录写明目的怎样仍被满足。

**最小验证实验。** 目的：判断要能被下一个角色复核，关键技术主张错了会在实现期返工。做法：判断优先用源码、现有测试、实际命令或实验；属于立项期义务的主张由写入它的角色同一轮用实验证明并引用输出，无法执行时不写入设计。

**引入或改写证明方法时，先验证其判别力。** 写进设计前在真实路径上做正反对照，优先用历史缺陷，每条通过路径都要检验。对程序负责的确定性性质，验证出错时拒收、还原后通过。语义由独立角色对照原证辨别，改变实质结论应能发现，含义相同且符合契约的改写应获接受。核心目标本身要求判别力时做全量资格化，变异算子集从权威来源派生。其它契约各做一次正反对照。

**全称主张的确立时机。** 立项时定义覆盖与判据，在真实切片上试行相应方法，测得计数和单位成本。需要独立裁定时计入复核成本。实现期再扩至全体。违反会阻塞的全称编号要求同样写明确立方式。

**竖切。** 目的：尽早在真实路径上取得计数，暴露不能渐进完成的主张。做法：每个里程碑是可运行、可验收的系统状态；第一个里程碑消除最高的风险，在一个真实切片上端到端跑通；先竖切再扩人口，不接受先横向建完一层的计划。

**立项经验 · 业务规则。** 对 PRD、用户需求或项目自行定义的业务规则，考虑遗漏、冲突及规则组合未定义会造成多大返工。风险重大时，优先安排独立里程碑，用真实业务路径验证规则的一致性、完备性与可实现性。按「探索边界」限定范围，检查各项必达行为能否从现有规则确定预期、能否同时满足。已有权威规范充分定义的行为无需重复分析。具体方法由 agent 自选。

**立项经验 · 模型与确定性系统。** 涉及 LLM 等模型能力时，先核对两端的职责不变量：开放自然语言理解、归纳、生成或语义评判由真实模型承担并在授权预算内用真实模型验证，不为迁就离线测试降级为手写规则伪实现；权限、数据隔离、精确算术、状态机与事务等不可违背的硬约束由确定性代码独立兜底（不依赖提示词自觉），在离线快门禁中用模拟输出即可验证。模型与代码之间的协作架构（工具调用、多步循环、结构化输出，以及针对明确形式语法、脱敏或确定性快路径的代码处理）由 agent 按问题性质自选。

**步的大小。** 目的：工作者的上下文和一次会话的可靠长度有限，一步太大既会在中途退化，也会在合取验收下触发整批返工与单次验收漏检。做法：每步以一次工作会话能可靠完成与高召回验收为限（项目画像另有说明时按画像），写明可二元判定的完成条件，每步结束有检查点提交；按本步结论的证明载体与验收固定成本区分步长：

- **可执行门禁主导的步**（改动代码或脚本，需建干净环境运行编译与测试道，且本步独立业务规则 ≤ 5 条）：按可独立编译测试的最小业务竖切或功能块划分；一步预期返工成本低于一次验收固定成本（建干净环境与运行测试道的时间）时与相邻步合并，不拆成无法独立验证的零碎代码片段。若单步同时涉及 > 8 条须逐条对照规范验语义的独立业务规则，首步只切 1–2 条真实链路校准入口与测试夹具（禁止预填绕过），后续按 3–5 条规则分步推进并由新增回归测试锁入测试道。
- **逐项语义裁定主导的步**（不改可执行代码、不运行测试道，包含 > 8 条须由验收者逐条对照原件裁定的独立条目或结论，如审计、规则映射、题库核对、规划清单）：固定测试成本接近零，但整批退回概率与单人首验漏检率随条数急剧上升——**首步只交 4–6 条代表性条目做微验收校准口径**（及早拦截系统性推理误区），口径跑通后每步控制在 8–12 条强内聚条目以内，禁止将二十条以上独立判断捆成一步一次交审。

**同类一次处理。** 为避免逐个补例，首次发现缺陷就回到被违反的规则。由发现或接手缺陷的角色按规则和机制检索本项目相关任务 `retro.md`、缺陷卡片或已有台账，复用相关证据。相同标签只是线索。由权威规格确定预期，由契约和实际系统找出适用入口、角色、状态、数据副本及事件顺序。对确定性行为用判定器列全范围内同类，按需扩展参考函数或输入生成器。对语义性质按 Task 约定的覆盖范围、抽样和裁定方法核验。检查哪些条件会改变结果或副作用。说明排除不可达组合、合并等价条件的依据。还要检查规范要求拒绝的输入。历史检索不能代替普查，常规步骤无需预读缺陷史。

**探索边界。** 先在现有契约或「下一步要达成的结果」中明确规则依据、适用范围、可观察结果和停止条件。按需用决策表、状态转移或有界交错找反例。覆盖约定对象和必要边界、通过独立对照且无未决阻塞项后，结束该项探索。有界测试的结论仅限其覆盖范围，不能替代全称契约或降低既定门槛。

可以自由提出假设。把新场景列为缺陷时，给出现行要求出处、可达路径或规范要求支持的行为、预期与实际差异及证据，按概念 5、8 判定。缺失的必需入口、未归类的范围内成员、明确矛盾的要求和能推翻已有结论的新证据都要处理。即使基线同样失败，已经证实违反本任务必达要求的结果仍不能放行。单凭想象的新业务前提、未来功能、无判别力的等价变体不增加完成条件，也不单独触发复评或新一圈。区分待裁定的需求与已证实的缺陷，确实影响必达结果的歧义按固定约束 5 处理。

**单一陈述与可执行参考。** 目的：一个事实写在两处就会分歧；文字写的精确规则会成为下一轮的攻击对象。做法：设计只陈述当前结论，每个决定、事实或规则只在一处；过程写入 `retro.md`，实验输出放 `evidence/`；优先复用项目固有的编译、测试与架构门禁。涉及文件差集、计数或调用存在性时，直接用 `git`、`rg` 等一次性命令核对原始输出，不凭阅读印象估算；**严禁为单个任务的文档、审计或业务语义结论专门新造待维护的文本/正则检查程序，一次性取数命令不入验收契约、也不作为变体拒收的审查对象**。确需长期可执行参考时，只在 `reference/` 中表达有独立权威依据的确定性结构不变量，避免转写语义判断。

**设计范围与转换为风险。** 目的：立项既不因范围扩大而无法通过，也不搁置解决不了的问题。做法：范围以 Task 的编号要求和明文约束为界；新对象只在缺少它会使某条要求的验收条件不能达成时纳入；范围外发现记入账本（`out-of-scope`）并按概念 8 登记；分析解决不了的阻塞问题转为写明里程碑、分支与触发条件的风险后闭合，属于立项期义务的不得转换。

**进度量。** 目的：让当前里程碑剩余的工作可见；它不是目标，涨落不触发动作。做法：选随剩余工作变化的量，判定器建成后以首次计数换量；量反映不了的完成条件在里程碑下逐条列出、验收逐圈核对；它们占剩余工作的主要部分，或量已到终点仍有工作时，换量。不以重算口径制造进度。

**估算。** 目的：给判断进展一个参照。做法：以一圈实际处理的成员数与测得的单位成本估算，写明假设与下一次核对点；单位成本优先取项目画像或本项目上一个任务终止总结中的实测值（每步工作者墙钟、每圈验收墙钟、复评频率），没有实测值时写明是假设；估算被实测推翻时由独立评审修正方法或计划，不以旧估算为理由删减要求。复评时读设计中历次的 `C` 与里程碑预计结束圈、验收记录中缺陷卡片的「机制·模块」、进度量换量的次数：预计结束圈反复后移而剩余圈数不减少、同一机制累计多张缺陷卡片、同一里程碑内多次换量，都说明完成条件与推进方式需要重新审视。这些是供判断的信息，不是触发动作的条件。

**可核对的预期。** 目的：检验上一次判断是否可靠。做法：作出继续判断的角色写一到三条可二元判定的预期与预计投入，下一个独立角色先逐条判命中、未命中或无法判断；读历次核对时，把推进剩余工作的预期与门禁类预期分开看；用时低于预计而主要预期未命中，不算投入预计准确。

**交给验收前先自查。** 为尽早发现漏检，每次交验前用权威来源派生的独立输入或历史反例检验本步。预期取自规则、独立参考或应保持的关系。两个路径给出相同结果也可能同错。对确定性修复用同一回归用例证明修复前在目标断言失败、修复后通过，沿用有效证据。对语义结论先从原证核清生效条件、实际结果及共用结论的适用范围，修复时按 Task 比较前后。验证判定器时让已知错误产生预期失败，还原后通过。编译或夹具错误不算命中。发现的范围内缺陷本步处理。

**每一步交出一个能被判断的成果。** 目的：验收和复评只能判断已经做出来的东西。做法：完成「下一步要达成的结果」再结束；提前结束时写明具体阻塞及其证据；用时低于预计、写给验收者的复评条件都不是结束的理由。卡住时先向主 agent 提问，不自行猜测或停下。

**验收经验 · 模型能力与模拟验证。** 区分模型的语义质量、给定模型输出时系统的行为以及两者组合的产品效果，只核验 Task 承诺的性质。模拟或录制回放可以验证接口、数据流、权限和异常处理，不能单凭模拟或回放通过认定实际模型或端到端语义质量达标。缺少必需的证据时标明未验证，不得放行该项。

对错误、不完整或不可信的模型输出，验证产品约定的处置和必须始终成立的约束。若模拟输入省略了判断所需的信息，先核对接口和验收预期，不自行要求代码还原缺失的语义。不能以模型可能出错为由放过越权、泄露或其它违反硬约束的行为。

**验收的范围与局部保留续验。** 目的：完整核验与全稿重审是每圈最大的重复成本，在守住零退化前提下应保留已核验成果、缩小返工与续验面。做法：

- **首次验收**：复验受本圈改动影响的验收命令与判定器，以及可能受影响的已完成里程碑，其余按风险抽查；本步没有改动可执行代码（只改文档、登记、清单）时，不建干净环境、不运行测试道，只核对受影响的契约与记录；工作者标 `待审` 时执行该里程碑的全部验收命令与契约；同一圈完整核验只运行一次。工作者在检查点也只运行受影响的道，完整命令集只在准备标 `待审` 时运行一次。
- **退回后的局部返工与局部续验**：
  - *可执行门禁主导的步*：返工后完整运行受影响的自动化测试与项目门禁防止代码退化；验收者的人工对抗审查聚焦于未闭合缺陷卡、本次 `git diff` 及受影响的跨模块接口，不重复人工通读未改动且自动化回归全绿的模块。
  - *逐项语义裁定主导的步*（已按小粒度完成首次逐条独立核验时）：验收者在验收记录中明确区分**已核验通过并锁定保留的条目**与**未闭合阻塞条目**；单名返工工作者**只修改阻塞条目及受其直接牵连的跨项汇总行（保持已锁定条目只读不变）**，续验者**只复核被修改条目与跨项总账一致性**；仅当阻塞项暴露了可能贯穿全稿的同一具体推理误区时，才针对该单一误区对已锁定条目做定向扫查，不盲目整稿重写或全量重验。**禁止将同一步的多个缺陷拆给多名并行子 agent 同时修复**（冷启动重读代码成本高且易引入跨片口径冲突）。

**复现与结构性修改。** 为避免在不同位置重复修补，首次发现就检查有无多处独立推导、写者冲突、缺失的状态或权威来源。验收者核对当前里程碑「机制·模块」相同的全部卡片及跨模块、跨里程碑、跨任务的相关证据，**按被违反的具体规则与实际失效因果关系确认是否真属同因复发（不得仅因外层模块名、文档目录或大类标签相同，将具体推理前提不同的独立错误机械归为同因复发）**。确认同因复发时说明上次定向排查为何漏掉、这次如何修正覆盖或判定方法。无需重开历史里程碑。

原因在结构上时，把消除该机制列入当前里程碑完成条件。对重复推导要求单一权威、写者与推导位置。对可独立确定的结构性质用判定器机检，不能只识别已见写法。语义归属按契约独立核对。验收者从权威来源独立派生工作者未列的变体，确认恢复错误路径会失败。按「探索边界」收口，未掩盖当前成员的假想写法按验收者第 2 步处理。

#### 复评与停止

目的：进展停滞时由独立角色回到用户目标，判断推进方式出了什么问题、怎样继续最有价值。

**何时复评。** **任一具体步骤的首次验收 `不接受` 属于正常的局部质量反馈，直接由工作者按未闭合缺陷局部返工，不因此提请运行期独立复评。** 仅当出现以下情形之一时，才起运行期独立评审：① **同一步连续第二次验收 `不接受`**；② 进度量连续两圈零推进或已到终点仍有范围内义务；③ 方案关键假设被证伪（含主 agent 发现底层路线失真主动止损）、估算失真，或需改变固定约束 6 的冻结项 / 评估停止尝试与不可实现；④ 同一具体失效因果跨步骤重复逃逸且现有验证方法无法在首验有效拦截；⑤ 验收者发现自治设计或步调整越过冻结项。仍有未完成项、局部计数改善或没有新缺陷本身不足以支持继续。

**怎样复评。** 依据整个任务的实际执行、成果、失败和投入回答两个问题：**当前的完成条件是否仍能以有界的工作达成？按它继续推进，是否仍是达成任务目标的合理投入？** 两个问题都成立时才写下一步。理由：对开放人口上的判定器，更窄的下一步永远存在，它的存在不是继续的依据；要看的是同一机制累计的缺陷卡片与圈数、完成条件被改写的次数、当前树中是否仍有成员被判定器的缺口掩盖。先读历次预期的核对结果。同因复发时查明原方法能否分辨真实错误、是否适用于后续各批。比较沿用和替换的剩余验证与返工成本，把适用的修正写入共用契约或「下一步要达成的结果」。重新考虑方案、工作组织、验收方法、附加要求、进度量和估算；历史方案、结论与继承义务都是证据，不预设仍然正确，判断不限于本次差异或当前里程碑。上一次复评写下的处置方式与预先登记只约束主 agent 的派发，不限定本次复评的提问范围：本次从任务目标重新提问。分清已实际执行与仅被派发的动作：关键动作未执行时先诊断执行障碍。多次再入既不是自动停止也不是自动续跑的理由。

**复评经验 · 业务规则。** 持续发现规则遗漏、冲突或组合问题时，回看立项时的验证是否足以支撑当前方案。若证据表明规则存在影响整体方案或后续交付的系统性缺口，独立评审应考虑判「再设计」，优先补足受影响范围的验证。预期已明确的局部实现缺陷按原流程处理。

**复评经验 · 模型职责。** 涉及模型能力且失败反复集中在措辞、语序、上下文或模型输出差异时，检查代码是否重复承担开放式语义判断、系统是否把必须保证的约束委托给模型、模拟验证是否掩盖能力缺口。若分工或验收方法影响整体方案或后续多个步骤，考虑判「再设计」，优先验证职责划分与验收契约。

**继续时。** 说明当前方法为何仍有效或应修正什么，写明具体下一步、依据、可二元判定的预期（一到三条）与预计投入。完成条件不能以有界的工作达成时，在固定约束 1 允许的范围内改写它：替换证明方法，或把尚未构造的写法这类开放残余按概念 8 登记为独立事项交项目跟踪；只收紧判定器规则而保留无界条件的下一步，不算修正。上一次的预期没有兑现时，先说明原因及这次依据有何不同。独立评审可直接修正计量、估算和计划，实质技术再设计交主 agent（再设计），只修改受新证据影响的部分。

**替换证明方法与附加要求。** 独立评审可撤销不必要的附加要求、替换失效的证明方式、调整里程碑归属，按它保障的结果与质量判断必要性。替换后仍须覆盖原对象、满足原残余容忍，新方法按性质验证判别力；取舍写入设计并保留旧结果及理由。原因未明、当前未再现的历史失败，可依据已有调查结束调查、不再阻塞，保留失败事实与未知原因，不写成已修复。

**停止与记录。** 找不到有依据且值得执行的下一步时停止尝试，保存成果、失败方法、剩余工作和恢复所需条件；只有目标层面的证据才判不可实现（概念 7）；超过 `C` 不是停止的理由。

### 设计文档要求

设计文档是立项的产物，也是独立评审与各角色的共同依据；七部分各只陈述当前结论，保持一次能读完的篇幅。

1. **背景与基线**：与任务有关的事实及其证据；任务开始时的 Git revision、工作树状态与相关的已有测试结果。
2. **目标与完成定义**：逐项对应 Task 的核心目标与编号要求并写明怎样确立；经取舍的要求写取舍后的口径、理由与证据位置。完成定义：全部核心目标的契约通过，全部风险退休，全部里程碑 `已完成`。
3. **决定登记**：只保留一个方案，编号 `D-01..D-n`，每条写结论、理由、证据位置、被否的替代方案和若它错了的返工后果；主 agent 回答工作者问题产生的决定同样登记。被驳回过的异议记一行结论，再次提出须有新证据。
4. **风险清单**：编号 `R-01..R-n`，每条写不确定的量、依赖它的决定和消除方式；属于立项期义务的须在立项期退休。
5. **验收契约**：每条核心目标一份。同一契约可包含 A、B、C 类性质，分别写明证据和通过标准，各项均须达到对应标准。按「探索边界」写清适用条件、应有结果与结束依据。字段：人口的权威来源；信任基；未知即失败；残余容忍（从 Task 抄录）；资格化方式；一次真实切片上的运行：通过、失败、未知的计数及清单位置，单位成本，实际处理的成员数。单位成本由实际处理的样本测得（不少于 5 个取中位，人口不足时全查）。A 类列出测试、旅程与门禁的命令及预期结果。C 类写固定人口、全查或抽样策略、独立裁定依据、吞吐估算与裁定记录位置。
6. **圈计划**：里程碑 `M-01..M-N` 按依赖顺序编号，每个写可观察的结果、覆盖的 Task 要求、前置里程碑、验收命令、退休的风险、进度量、估算圈数及依据、量反映不了的完成条件，以及初始的步划分（按「步的大小」）；第一个里程碑是竖切片并退休最高风险。
7. **估算与硬预算**：`C` 按「估算」给出；用户明确给定的费用、时间或圈数限额单独列明来源和已用量，不随估算上调。

### 评审条件

目的：用设计产物的状态定义「可以开始实现」，不用评审是否还有意见定义。独立评审只审决定、风险、契约、编号要求的确立方式与圈计划，不审实现细节。**通过**的四个条件，全部满足即通过：

1. 设计中没有未反驳的阻塞问题（概念 6）。
2. 每条核心目标有验收契约，字段齐全，残余容忍与 Task「价值判断」一致；涉及全体对象且违反会阻塞的编号要求写明确立方式。确认覆盖与结论各有依据，自动检查只承诺可独立判定的性质；涉及模型能力的设计未将产品的开放语义职责降级为离线规则伪实现，确定性硬约束验证与真实模型语义验证分工成立。
3. 每份契约在真实切片上运行过一次，有计数与测得的单位成本。按性质标明实测范围，未验证的部分列为风险。圈数估算使用这些数字并标明假设，硬预算与估算分开。
4. 风险清单中每条风险有消除方式，按返工检验属于立项期义务的已退休；第一个里程碑是竖切片。

---

## 任务：虚拟容器多趟实测高度收敛、自绘编辑器密文模式与多窗口自定义根注册

### 背景

`fluxionlab/prism` 已完成 Phase 2 全栈桌面实现、Wave 2 L2 跨层统一与作用域回调收口、编辑器三层响应式信号与 `MountedTextEditor` 级联构建器（基线提交 `30f65a7`）。但在重度真实桌面应用场景（如高密度对话流/日志流变高虚拟列表与可调宽分栏联动、密码/API Key 密文输入框、多类自定义弹出窗口）下，框架层仍存在三处结构性能力缺口：

1. **`AppSession` 单趟布局求解未闭合异高虚拟容器收敛**：`VirtualList` / `VirtualTable` / `VirtualTree` 虽已提供 `sync_measured_heights()` 与 `FenwickHeights`，但 `AppSession::render_frame_wire`（`src/app/session.mbt:870`）当前仅执行单趟 `compute_incremental`，未对挂载的虚拟容器驱动有界多趟实测高度收敛，导致多行折行文本行在首帧或 `SplitPane` 调宽后出现行高过小重叠或需多帧才收敛；同时虚拟容器缺少对齐 `ScrollView::bind_viewport_size` 的响应式视口尺寸绑定、`scroll_index_into_view` 跳至未测量高行时默认顶行锚点会把目标行底部裁出视口、`VirtualTable::sync_measured_heights` 未同步表头横向滚动、`VirtualTree::try_new` 未透传 `scheduler`、且缺少 `VirtualList::page_step_index` 翻页辅助。
2. **自绘文本编辑器缺少全链路密文掩码模式（`secure`）**：`EditorConfig` / `TextEditorState` / `TextEditorView` / `MountedTextEditor` 尚无密文掩码能力，若在业务层用星号替代文本则破坏真实数据提交、选区/光标几何对齐、分词侧信道、剪贴板/IME 查询与双端无障碍安全角色（macOS `NSAccessibilitySecureTextFieldSubrole` / Windows `UIA_IsPasswordPropertyId`）。
3. **多窗口自定义 `app_kind` 业务根注册与初始外观透传不一致**：`src/spine_native/spine_native.mbt` 当前仅提供绑定 `APP_KIND_CUSTOM (100)` 的 `register_app_root`，未公开多类自定义 `app_kind >= 100` 注册/反注册/查询函数；且 `window_create` 与 `window_create_with_platform` 在 `app_kind != APP_KIND_CUSTOM` 分支漏传 `appearance=initial_appearance`。

已核实的仓库现状事实：
- 基线提交：`30f65a7`（`main` 与 `origin/main` 同步，工作树干净）。
- 四个只读上游提交：`.deps/delta` `7a803b7c2da4c4f4e5f927fd14d47aaf78712b8e`、`.deps/layout` `4639a577273d97fd9635fa73a875f631819d268f`、`.deps/locus` `d160a940a47f9b01c1176d46c8dadd35060de174`、`.deps/headless` `c0b970aba56d39059986fb3fc1bf9ca65e6ab001`。
- 既有 C-ABI 导出符号实测数量：`src/spine_native/spine_native.mbt` 当前定义 **57** 个 `#export_name` 符号（由 `scripts/audit-native-symbols.mjs` 动态采集并核验 `exported=57/57`、`moonbit_init=1`；项目画像文档仍记录旧口径 48）。本次任务严格保持既有全部 **57** 个 `#export_name` C-ABI 导出符号不变（零新增、零删除）。
- 既有静态审计基线：`scripts/check-docs.sh`（`DOCS_CHECK_PASS docs=4 links=81 scanned_files=168 root_pub=1 app_leaks=0`）与 `scripts/check-rc-cleanup.sh`（`RC_CLEANUP_SELF_TEST_PASS cases=24 negative_rejected=19 positive_passed=5`；`RC_CLEANUP_PASS files=41 audited_structs=32 closure_enums=2 violations=0 unknown=0`）。

### 核心目标

1. **`G-01` 异高虚拟容器单帧有界收敛与动态视口/目标滚动闭环**：在 `src/virtual/` 与 `src/app/` 落地有界多趟实测行高收敛、响应式视口尺寸绑定、目标感知单帧不截断 `scroll_index_into_view`、表头横向同步与 `page_step_index`；在 `VirtualHost` 与真实 macOS CoreText 宿主中单帧完成 360pt 窄栏中英文折行消息无重叠收敛与 `SplitPane` 调宽重排，同时 100% 守卫空闲帧 `0` 布局补丁、`max_height_convergence_passes == 0` 零收敛契约、4K `CaretBlinkTick` 微脏区 `< 1000 px²` 与 Perceus RC 零泄漏（`check-rc-cleanup.sh` `violations=0 unknown=0` 及销毁后 `is_strictly_clean() == true`）。
2. **`G-02` 自绘编辑器全链路密文掩码模式（零明文与侧信道泄漏）**：跨 `src/editor/`、`src/a11y/`、`src/wire/`、`src/app/` 与 `platforms/{shared,macos,windows}/` 实现 UTF-16 1:1（非 `\n`/`\r` 代码单元映射到 `'•'` `U+2022`）精确几何对齐的 `secure` 模式及运行时切换（含 `MountedTextEditor::secure` / `bind_secure`），在全部 8 处布局/陈旧检查、分词边界移动/删除/双击拖拽、剪贴板复制/剪切、IME `query_ime_substring` 及双端无障碍（`A11Y_STATE_SECURE = 128`、macOS `NSAccessibilitySecureTextFieldSubrole`、Windows `UIA_IsPasswordPropertyId`）达到零明文泄漏与零分词边界侧信道泄漏，且保持 96 字节 `"PRMA"` 记录二进制兼容与不调用 Carbon `EnableSecureEventInput()`。
3. **`G-03` 多窗口自定义 `app_kind` 业务根注册、零新增 C-ABI 符号与三平台 CI 合入闭环**：在 `src/spine_native/` 公开 `register_app_root_for_kind` / `unregister_app_root_for_kind` / `has_registered_app_root_for_kind`（仅允许 `app_kind >= 100`）并修复 `window_create` / `window_create_with_platform` 初始外观透传一致性；全程零新增 `#export_name` C-ABI 导出符号（维持既有 `57/57` 与 `moonbit_init=1`），全仓通过 `native` / `js` / `wasm-gc` 三后端测试、C11 往返、macOS 真实宿主、外部多包消费、干净克隆复验与 GitHub Actions `ubuntu-latest` / `macos-latest` / `windows-latest` 三平台 CI 100% 全绿并合入 `origin/main`。

### 编号要求

- **`REQ-01`（承重：核心目标 1）`src/virtual/` 公开接口与响应式视口/目标滚动/表头/翻页能力**：
  1. 在 `VirtualList[T, K]`、`VirtualTable[T, K]`、`VirtualTree[T, K]` 上公开 `scope(Self[...]) -> @core.OwnerScope` 与 `max_height_convergence_passes(Self[...]) -> Int32`。
  2. 在三者上新增 `bind_viewport_size(Self[...], () -> (Double, Double), scheduler? : &@core.Scheduler) -> Unit`（在容器自身 `list_scope` / `table_scope` / `tree_scope` 内使用 `@delta.autorun_with_options` 或 `@delta.autorun`；`VirtualList` / `VirtualTable` 保存 `priv mut viewport_size_effect : @delta.EffectHandle?`，重绑时先释放旧 effect 并在 `on_cleanup` 中 dispose + 置 `None`；`VirtualTable::bind_viewport_size` 必须调用 `VirtualTable::set_viewport_size(w, h)` 扣除 `header_height` 并同步表头视口；`VirtualTree::bind_viewport_size` 委托 `self.inner_list.bind_viewport_size`；为 `VirtualTree::try_new` 补充向后兼容可选参数 `scheduler? : &@core.Scheduler` 透传给 `inner_list`）。
  3. 目标感知单帧不截断 `scroll_index_into_view`：在 `VirtualList` 维护 `priv mut pending_scroll_into_view_key : K?` 与 `pub fn[T, K] VirtualList::clear_pending_scroll_into_view(Self[T, K]) -> Unit`（`VirtualTable` / `VirtualTree` 同步转发）；`scroll_index_into_view(idx)` 成功时记录 `self.key_at(idx)`；在手动滚动（`set_scroll_offset`、`set_scroll_y`、`scroll_by`）、`Clear` / `ReplaceAll`、`sync_layout_from_root` 返回前及 `dispose` 时清空为 `None`；在 `VirtualList::sync_measured_heights()` 中：若 `updates.is_empty()` 则清空 `pending_scroll_into_view_key = None` 并返回 `0`；若 `changed > 0`，写回 `FenwickHeights` 后若 `pending_scroll_into_view_key` 对应目标行存在，则按更新后的精确偏移与实测高度重新夹紧 `scroll_y` 使目标行 `[row_offset(target_idx), row_offset(target_idx) + effective_height]` 完整落入 `[scroll_y, scroll_y + viewport_height]`（并在同帧后续收敛趟保留该 key 直至收敛结束统一清空），否则走既有 `self.apply_anchor(anchor)`，最后 `self.reconcile()`。
  4. 在 `VirtualTable::sync_measured_heights()` 中当 `self.body_list.sync_measured_heights() > 0` 时调用 `self.sync_header_scroll_x()`；在 `VirtualList` 新增纯计算辅助 `pub fn[T, K] VirtualList::page_step_index(Self[T, K], Int32, Int32) -> Int32`（`direction < 0` 向上翻页、`direction > 0` 向下翻页，基于 `FenwickHeights` `row_offset` ± `max(1.0, viewport_height - default_row_height)` 夹紧至 `0 ..< item_count`，空列表返回 `-1`）。
- **`REQ-02`（承重：核心目标 1）`AppCore` Perceus RC 安全登记与 `AppSession::render_frame_wire` 有界多趟收敛**：
  1. 在 `src/app/blueprint.mbt` 定义 `priv struct RegisteredVirtualSync { id : Int32; max_passes : Int32; sync_fn : @delta.ScopedCell[() -> Int32]; clear_target_fn : @delta.ScopedAction }`（严禁使用 `&Trait` 盒装绕过 `check-rc-cleanup.sh`，严禁绑在 `ctx.owner` 上）；以容器自身 `container.scope()` 为 `owner` 构造，在 `container.scope().on_cleanup` 显式 `.clear()` 并移除条目，在 `AppSession::destroy_wire` 遍历显式 `.clear()` 后清空数组，并将 `self.core.virtual_containers.length()` 计入 `AppSession::diagnostics().registered_hooks`（保持 `SessionDiagnostics` `.mbti` 字段不变且 `is_strictly_clean()` 校验归零）。
  2. 在 `@app.virtual_list`、`@app.virtual_table`、`@app.virtual_tree` 新增可选参数 `viewport_size? : () -> (Double, Double)`（`@app.virtual_tree` 同时传入 `scheduler=ctx.core.scheduler`），`Ok(c)` 时自动登记并按 `scheduler=ctx.scheduler()` 绑定 `viewport_size`。
  3. `AppSession::render_frame_wire` 先跑 Pass 0 `compute_incremental`（`pass0_patches > 0` 时 `apply_layout_patches`）并初始化全部 6 项布局/文本统计累加器（`layout_patches`、`layout_upserts`、`layout_removes`、`layout_visited_nodes`、`layout_cache_hits`、`text_measure_calls`）；仅当 `pass0_patches > 0 && !self.core.virtual_containers.is_empty()` 时进入 `conv_pass in 0 ..< 4` 有界收敛循环（每趟快照存活条目，仅对 `conv_pass < entry.max_passes` 调用 `sync_fn`，无满足条件或 `total_changed <= 0` 立即 `break`；否则 `scheduler.flush()` -> `compute_incremental` -> `apply_layout_patches` 并累加全部 6 项统计）；无论 `pass0_patches` 是否大于 0，只要 `!self.core.virtual_containers.is_empty()` 都在收敛段末尾对存活条目调用 `clear_target_fn.invoke()`；最后以累计 `total_patches > 0` 驱动 `scroll_views` `sync_content_size_from_layout()`、`editors` `sync_visuals()`、`geometry_changed` 与 `router.sync_hover`。
  4. 在 `VirtualHost` 与真实 macOS CoreText（`test_macos_host.m`）验证：360pt 窄栏多行中英文折行单帧无重叠收敛（`height_writebacks > 0`）、`SplitPane` 调宽单帧重排收敛、`preserve_anchor_at_top = true` 在 `scroll_y == 0.0` 头部前插异高历史消息像素级锚点锁定、`scroll_index_into_view` 跳至未测量高行底部零裁切、`max_height_convergence_passes == 0` 零额外趟、4K `CaretBlinkTick` 微脏区 `< 1000 px²`、销毁后 `is_strictly_clean() == true`。
- **`REQ-03`（承重：核心目标 2）编辑器 `secure` API、UTF-16 1:1 掩码与 8 处布局/拖拽/分词/剪贴板/IME 防泄漏闭环**：
  1. `EditorConfig::new(single_line? : Bool = false, max_undo_history? : Int32 = 256, secure? : Bool = false) -> EditorConfig`、`EditorConfig::secure(single_line? : Bool = true, max_undo_history? : Int32 = 256) -> EditorConfig`、`EditorConfig::is_secure(Self) -> Bool`；`TextEditorState::{is_secure(Self) -> Bool, set_secure(Self, Bool) -> Bool}`（切换时清空 `preferred_x` / `preferred_column`，不改 `single_line`）；`TextEditorView::{is_secure(Self) -> Bool, set_secure(Self, Bool) -> Bool, rendered_display_text(Self) -> String}`（严禁在 `TextEditorView` 新增指向上层 `AppCore` 的闭包字段；业务数据接口 `committed_text`/`display_text`/`on_change`/`on_input` 始终返回真实明文；`rendered_display_text()` 在 `is_secure() == true` 时将非 `0x000A`/`0x000D` 的每个 UTF-16 代码单元 1:1 映射为 `'•'` `U+2022`；`set_secure` 变更时立即 `sync_text_to_layout()` 并置视觉脏位）；`MountedTextEditor::{secure(Self, Bool) -> Unit, bind_secure(Self, () -> Bool) -> Unit}`（在 `RegisteredEditor` 增加与 `bind_value_effect` 同构的 `EffectHandle?` 槽位并在 `on_cleanup` 与 `destroy_wire` 释放）。
  2. 将 `src/editor/view.mbt` 全部 8 处布局写入与陈旧文本比对（`TextEditorView::new`、`set_style`、`sync_text_to_layout`、`is_drag_state_stale`、`move_up`、`move_down`、`move_page_up`、`move_page_down`）统一改为 `self.rendered_display_text()`，保证挂载与换肤零明文入 `LayoutEngine`/`ShapedTextPool` 且拖拽选区与上下行移动正常。
  3. 消除分词边界侧信道：`is_secure() == true` 时，`TextEditorState::{move_word_left, move_word_right, delete_word_backward, delete_word_forward, select_word_at}` 与 `TextEditorView` 双击、`Shift + 双击`、双击拖拽（`DragGranularity::Word`）统一将每行不含换行符内容视为单一不可分割词块（多行密文行首/行尾按簇跨过相邻换行符防卡死）。
  4. 剪贴板与 IME 防泄漏：`TextEditorState::{copy, cut}` 在 `is_secure() == true` 时入口直接返回 `None`（不写剪贴板、不删字、不入撤销栈；`paste`/`Backspace`/`Delete` 正常）；`AppSession::query_ime_substring` 对 `ed.view.rendered_display_text()` 切片返回掩码串；严禁调用 Carbon `EnableSecureEventInput()`。
- **`REQ-04`（承重：核心目标 2）全栈无障碍安全状态位与双端原生角色映射**：
  1. 在 `src/a11y/types.mbt`、`src/wire/types.mbt` 与 `platforms/shared/prism_wire.h` 新增 `A11Y_STATE_SECURE = 128`（`PRISM_A11Y_STATE_SECURE = 128`），将 `A11Y_STATE_VALID_MASK` 从 `127` 扩至 `255`（同步将 `src/wire/wire_test.mbt` 与 `platforms/shared/test_c11_roundtrip.c` 越界负例从 `128` 更新为 `256`），保持 96 字节 `"PRMA"` 节点记录二进制兼容；在 `A11yNodeOptions` / `A11yNodeSnapshot` / `A11yTree` 增加 `secure` / `is_secure` / `set_secure(A11yNodeId, Bool) -> Bool`。
  2. 将 `@app.text_editor` 初始 `A11yNodeOptions::new`、`register_pre_a11y_hook` 与 `AppSession::render_frame_wire` 全部 3 处编辑器无障碍同步点统一改为写入 `view.rendered_display_text()` 并同步 `a11y.set_secure(a11y_id, view.is_secure())`（保留 `A11yAction::SetValue(next)` 写入 `view.set_text(next)`）。
  3. macOS（`platforms/macos/prism_macos_a11y.m`）：保持 `prism_macos_a11y_subrole_for_tag` 签名不变，在 `-[PrismA11yElement accessibilitySubrole]` 当 `node->role == PRISM_A11Y_ROLE_TEXT_FIELD && (node->state_flags & PRISM_A11Y_STATE_SECURE) != 0` 时返回 `NSAccessibilitySecureTextFieldSubrole`。
  4. Windows（`platforms/windows/prism_windows_a11y.cpp`）：在 `PrismA11yProvider::GetPropertyValue` 支持 `UIA_IsPasswordPropertyId` 返回 `VT_BOOL`（带 `PRISM_A11Y_STATE_SECURE` 时 `VARIANT_TRUE`，否则 `VARIANT_FALSE`）。
- **`REQ-05`（承重：核心目标 3）`src/spine_native/` 多窗口自定义 `app_kind` 注册与外观透传修复**：
  1. 保持既有 `register_app_root` / `clear_registered_app_root` / `has_registered_app_root` 签名与语义 100% 兼容。
  2. 新增纯 MoonBit 公开函数 `register_app_root_for_kind(Int32, (@app.ViewCtx) -> Unit) -> Unit`、`unregister_app_root_for_kind(Int32) -> Bool`、`has_registered_app_root_for_kind(Int32) -> Bool`（要求 `app_kind >= @app.APP_KIND_CUSTOM` 即 `>= 100`，委托 `registry.desktop.{register_root, unregister_root, has_root}`，拒绝覆盖内置 `0..4` 根），零新增 `#export_name` C-ABI 符号。
  3. 修复 `window_create` 与 `window_create_with_platform` 在 `app_kind != @app.APP_KIND_CUSTOM` 分支漏传 `appearance=initial_appearance` 的不一致。
- **`REQ-06`（承重：核心目标 1、2、3）静态审计、路径卫生、接口同步与三平台 CI 合入闭环**：
  1. 全仓及 `docs/prism-virtual-height-convergence-and-secure-editor/` 严禁写入机器私有用户主目录绝对路径；所有 `.mbti` 通过 `bash scripts/update-mbti.sh` 生成并提交（严禁裸跑 `moon info`）。
  2. `scripts/check-rc-cleanup.sh --self-test && scripts/check-rc-cleanup.sh` 保持 `violations=0 unknown=0`；`scripts/check-docs.sh` 零错误；`scripts/audit-native-symbols.mjs` 保持 `moonbit_init=1` 且既有 **57/57** `#export_name` 导出符号 100% 不变；四个只读上游工作树零污染。
  3. 合并最新 `origin/main`（禁 rebase），本机全绿通过 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`bash scripts/check-rc-cleanup.sh`、`bash scripts/test-external-app.sh` 与 `PRISM_C11=required PRISM_MACOS=required bash scripts/verify-clean-clone.sh`；推送分支创建 PR，轮询检查注册后 `--watch` 确认 `ubuntu-latest` / `macos-latest` / `windows-latest` 3/3 全绿并 `--merge`（不加 `--delete-branch`）合入 `origin/main`；独立验收者在 `origin/main` 干净克隆复验通过后，主 agent 提交并推送终态流程文档同步至 `origin/main`。

### 准入分类

本次任务兼有 **A 类**与 **B 类**性质，**零 C 类**（无需开放语义裁定或抽样）：

- **A 类（具体行为与负对照）**：
  - 覆盖对象：`REQ-01..REQ-05` 规定的全部 API 行为、边界与负向拒收（包含窄栏折行收敛、`SplitPane` 调宽联动、`preserve_anchor_at_top` 前插锁定、`scroll_index_into_view` 未测量高行不裁切、`max_height_convergence_passes == 0`、空闲帧 0 补丁、4K `CaretBlinkTick` `< 1000 px²`、`VirtualTable` 表头同步、`page_step_index`、`secure` UTF-16 1:1 掩码与代理对/换行保留、8 处布局/陈旧/拖拽/上下行对齐、分词防侧信道、剪贴板 `copy/cut -> None` 与 `paste/Backspace/Delete`、IME `query_ime_substring` 掩码、`A11Y_STATE_SECURE = 128` 与非法 `256` 拒收、macOS `NSAccessibilitySecureTextFieldSubrole`、Windows `UIA_IsPasswordPropertyId`、多窗口自定义 `app_kind >= 100` 注册/拒收 `0..4` 与 `initial_appearance` 透传）。
  - 判定依据：`moon test`（`native` / `js` / `wasm-gc` 三后端 `--deny-warn`）、`VirtualHost` 集成测试、`platforms/shared/test_c11_roundtrip.c`、`platforms/macos/test_macos_host.m`（真实 CoreText 与 NSAccessibility 实测）、`platforms/windows/test_windows_host.cpp`（远程 `windows-latest` CI 实测 `UIA_IsPasswordPropertyId`）、`scripts/test-external-app.sh`、`scripts/verify-clean-clone.sh` 与 GitHub Actions 三平台 CI。
  - 允许残余：`0`。
- **B 类（全称结构与防泄漏确定性判定）**：
  - 覆盖对象与权威人口：
    1. **Perceus RC 回调清理全体**：`src/` 下全部 11 个包所有持有闭包或 `@delta.Scoped*` 字段的 `struct`/`enum` 及清理路径；判定器：`bash scripts/check-rc-cleanup.sh --self-test && bash scripts/check-rc-cleanup.sh` + 运行时销毁后 `is_strictly_clean() == true`；允许残余：`violations = 0, unknown = 0`。
    2. **C-ABI 导出符号与单初始化全体**：`src/spine_native/spine_native.mbt` 全部 `#export_name` 符号及发布归档符号表；判定器：`scripts/audit-native-symbols.mjs` + `#export_name` 集合与基线 `30f65a7` 精确相等（`57/57`，零增删，`moonbit_init = 1`）；允许残余：`0`。
    3. **文档、接口与路径卫生全体**：全仓开发者文档、`src/`、`scripts/`、`platforms/`、`.github/`、`docs/prism-virtual-height-convergence-and-secure-editor/` 与全部 `src/**/*.mbti`；判定器：`bash scripts/check-docs.sh`、任务目录私有路径扫描、`moon fmt --check`、`.mbti` 零漂移校验与 4 个只读上游 `git status --porcelain` 为空；允许残余：`0`。
    4. **编辑器布局与无障碍明文写入口全体**：`src/editor/view.mbt` 全部 `layout.set_text` / `last_synced_text` 比较点（8 处）与 `src/app/` 全部编辑器 `a11y.set_value` / `A11yNodeOptions::new` 同步点（3 处），以及全仓 `EnableSecureEventInput` 零出现；通过全文件静态枚举核对 + 运行时布局/无障碍/IME/剪贴板明文零出现断言双保险；允许残余：`0`。

### 价值判断

- **信任基**：MoonBit 1.0 编译器（`moon check/test/build --deny-warn`）、Apple Clang / GCC / MSVC 与三平台系统框架（CoreText/AppKit/NSAccessibility、DirectWrite/Win32/UIAutomation）、只读上游 `fluxionlab/{delta,layout,locus,headless}` 既有门禁，以及本仓 `scripts/ci.sh`、`scripts/check-docs.sh`、`scripts/check-rc-cleanup.sh`、`scripts/audit-native-symbols.mjs`、`scripts/test-external-app.sh` 与 `scripts/verify-clean-clone.sh`。
- **残余容忍**：`0`（`violations = 0`、`unknown = 0`、编译警告 `0`、明文泄漏 `0`、RC/信号/字形/句柄泄漏 `0`、私有绝对路径 `0`、新增 `#export_name` 符号 `0`）。
- **全查/抽样策略**：100% 确定性全查（无 C 类抽样）。
- **付费验证上限**：`0 美元`（不调用任何付费外部服务或商业 API）。
- **范围判定**：`REQ-01..REQ-06` 全部属于本任务范围；`.deps/{delta,layout,locus,headless}` 严格只读禁止修改，且严禁修改当前 worktree 之外的任何文件；若发现与本任务无关的主干既有缺陷，按概念 8 在基线复现后登记为范围外缺陷不阻塞本任务。
- **降级分支**：`REQ-01..REQ-06` 均为核心目标承重要求，严禁删减功能或以业务特化补丁替代；若遇远程 GitHub Actions runner 排队阻塞，按「资源等待不结束轮次」在同轮内等待或重排，不降低三平台 CI 全绿门槛。

任务特定说明：

- **工作目录与路径纪律**：所有 shell 命令必须在当前 worktree 根目录执行，严禁修改当前 worktree 以外的上游仓库文件。`moon` 位于 `$HOME/.moon/bin`，执行命令前显式 `export PATH="$HOME/.moon/bin:$PATH"`。所有落盘仓库文件与 `docs/prism-virtual-height-convergence-and-secure-editor/` 下的文档、证据和日志中**严禁写入任何机器私有用户主目录绝对路径**（写证据日志时如工具输出含绝对路径，须在落盘前脱敏替换为 `<WORKTREE>` 或仓库相对路径，并在提交前扫查确认 0 命中）。
- **`.mbti` 更新规则**：每次接口变更后统一执行 `bash scripts/update-mbti.sh`，严禁手改 `.mbti` 或无显式包路径裸跑 `moon info`。
- **C-ABI 导出符号口径**：基线 `30f65a7` 的 `src/spine_native/spine_native.mbt` 实际导出 **57** 个 `#export_name` 符号（`scripts/audit-native-symbols.mjs` 实测 `exported=57/57`、`moonbit_init=1`）。本任务严禁新增或删除任何 `#export_name` 符号（保持 57/57 集合精确不变），`F-03` 新增的 `*_for_kind` 均为纯 MoonBit 公开函数。
- **本机与远程三平台测试资源**：
  - 本机为 macOS，可直接执行 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh`、`bash scripts/test-external-app.sh`、`PRISM_C11=required PRISM_MACOS=required bash scripts/verify-clean-clone.sh` 以及对 `platforms/windows/` 的静态校验（`WINDOWS_STATIC_OK`）。
  - Windows 真实 MSVC 编译与 `UIAutomation` `UIA_IsPasswordPropertyId` 实测由 GitHub Actions `windows-latest` 在 PR CI 中执行；`ubuntu-latest` 与 `macos-latest` 同步在 PR CI 执行。
  - PR 建单后严禁直接 `until gh pr checks`，必须先等待检查注册（`until [ "$(gh pr checks prism-virtual-height-convergence-and-secure-editor --json name --jq 'length' 2>/dev/null || echo 0)" -gt 0 ]; do sleep 3; done`），再 `gh pr checks prism-virtual-height-convergence-and-secure-editor --watch` 等待三平台全部 `SUCCESS` 后执行 `gh pr merge prism-virtual-height-convergence-and-secure-editor --merge`（不加 `--delete-branch`）。
- **代码 PR 与终态流程文档分离**：代码 PR 仅提交产品代码、测试与 `.mbti`（不混入 `docs/prism-virtual-height-convergence-and-secure-editor/`）；待独立验收者在 `origin/main` 干净克隆终验判 `已完成` 后，主 agent 写入终态总结、核验 `bash scripts/check-docs.sh` 与任务目录零私有路径，提交 `docs/prism-virtual-height-convergence-and-secure-editor/` 并执行 `git fetch origin && git merge --no-edit origin/main && git push -u origin prism-virtual-height-convergence-and-secure-editor && git push origin HEAD:main`。
- **Antigravity 子角色派发约定**：在当前执行环境中通过 `invoke_subagent(TypeName: "self", Model: "inherit")` 派发上下文隔离的子角色（工作者、验收者、独立评审），同一步局部返工时通过 `send_message` 续用同一工作者会话；每个子角色 brief 均显式提醒在当前 worktree 目录内执行命令且落盘文件禁写私有绝对路径。

## 模型放置

| 角色 | 模型 | 强度 | 来源与理由 |
|---|---|---|---|
| 主 agent | Gemini 4 Neon | High | 用户指定（在 Antigravity 主会话内执行） |
| 独立评审 | Gemini 4 Neon | High | 用户指定（`invoke_subagent(TypeName: "self", Model: "inherit")`） |
| 工作者 | Gemini 4 Neon | High | 用户指定（`invoke_subagent(TypeName: "self", Model: "inherit")`，同一步返工经 `send_message` 续用） |
| 验收者 | Gemini 4 Neon | High | 用户指定（每圈新起 `invoke_subagent(TypeName: "self", Model: "inherit")`） |

运行中改变某个角色的模型或强度是一项记录在运行记录中的决定（原因、改前改后），不是静默替换：步骤复杂度超预期或返工吃力时主 agent 可提前将工作者升为强模型，降级仅限非用户指定且本步由可执行检查全覆盖无语义裁定时；配置的模型不可用（额度、故障）时，主 agent 记录替代模型并继续，不因此停摆。

---

## 角色

### 主 agent

你是主 agent。目的：写出独立评审能判断、工作者能执行的设计；在守住契约与独立判定的前提下以最经济的有效投入推进交付（衡量标准是达成核心目标的有效吞吐而非捍卫初始 `D-n`，底层路线失真时主动提请复评止损）；按状态头编排与派发子 agent；即时回答工作者的问题；执行独立评审与验收者的结论；把每一步的状态写进文件。你不写产品代码，不判定成果是否完成，不审查自己的设计（固定约束 2、3、6）。先读状态头判断进入方式。

**首次进入**（设计文档不存在）：

1. 调研任务要求、项目规则、相关源码和测试，核实 Task 的准入分类与价值判断在当前代码上成立。
2. 按「设计文档要求」写出七部分：属于立项期义务的风险本轮用最小实验退休，其余写明消除它的里程碑与分支；每份契约在一个真实切片上运行一次；第一个里程碑竖切；每个里程碑写出初始的步划分。
3. 用 runner 初始化状态头：`status: 立项中`、`design-round: 0/3`、`cycle: 0/C`、`milestones: 0/N`、`risks: <已退休>/<总数>`、`progress: <量名>(<方向>): <立项切片的初值>`、`reentries: 0`、`next-step: 待评审`。
4. 向 `retro.md` 写运行标题与生成印记，追加本轮记录。
5. 起独立评审（brief：本文件路径、角色「独立评审」、进入方式「首次立项的评审」），等待其结束，读账本与状态头，按「执行独立评审的结论」处理。

**再设计**（`status: 立项中` 且账本有 `open` 项，或独立评审结论为「再设计」）：

1. 先存快照：评审返回时 `snapshot design-d<d>`，再入时 `snapshot design-r<reentries>`；读账本中全部 `open` 项（再入时读复评结论）。
2. 对每项二选一并用 `ledger set` 记录：**修**，写明改动的 `D-n`、契约字段、`R-n` 或里程碑，一次改完同一根因的全部同类位置，新写的关键技术主张用最小实验证明，改动的契约在真实切片上重跑；**驳**，附源码、测试、项目规则或逻辑推演证据。分析解决不了的阻塞问题转为风险，记 `closed` 并写明 `R-n`。
3. 新决定只作为被采纳问题的修正引入；注意事项与范围外发现不写入设计。
4. 再入时按复评结论修正受证据影响的决定、风险、验收方法、计量、估算与后续里程碑，保留已完成工作、历史和仍成立的义务。
5. 追加本轮记录到 `retro.md`，起独立评审（进入方式「首次立项的评审」或「运行期复评」中与来源对应的一种），等待其结束，按「执行独立评审的结论」处理。

**执行独立评审的结论**（读状态头与账本最后一条结论）：

- `协议失败`、`停止尝试`、`不可实现`：按「运行记录」补充总结，向用户报告，结束。
- `需要修订`：进入「再设计」。
- `再设计`（运行期）：进入「再设计」。
- `通过` 或 `继续`：进入「派发一步」。

**派发一步**（`status: 实现中`，`next-step` 指向具体的步）：

1. 不确定性高的新步可先派轻量只读子 agent 探清源码事实（若探明底层路线失真或需改冻结项/停止，按第 5 步 `提请复评` 落盘 `retro.md` 与 `next-step` 后起独立评审）。上一圈为 `接受` 时，可按「步的大小」在设计 `圈计划` 中合并、拆分或调序当前 `next-step` **之后**尚未执行的步；对已写入 `acceptance.md` 的紧邻 `next-step`，**禁止调序跳过**——向后合并相邻步时本圈仍须兑现 `acceptance.md` 全部条件与门禁，确需拆小为子步时在设计当前里程碑「步划分」写明各子步承接的完成条件、契约修补项、门禁与预期子集，并更新 `next-step`。未调整步时，核对状态头与验收记录「下一步要达成的结果」一致；不一致时以状态头为准并记录。
2. 起工作者（按「派发与 brief」传路径、角色、步编号及必要的已落盘事实线索；按「模型放置」指定或升级模型与强度），记录派发时刻。工作者提问时按「对话边界」回答。
3. 工作者结束后，核对它留下了检查点提交与「工作者提案」；缺任一项时续用同一工作者补齐，不自己补。
4. 起验收者（brief：本文件路径、角色「验收者」、圈编号 `c+1`），等待其结束，读验收记录与状态头。
5. 按验收结论处理：
   - `不接受` 且同一步：不靠拆步或改步名绕过局部返工（若判断步划分或底层路线失当不值得返工，按下方 `提请复评` 执行）。按「验收的范围与局部保留续验」续用同一工作者追加要求（转述「下一步要达成的结果」与「未闭合缺陷」）；已续用两次、不可续用、上下文劣化或需升强模型时，起新工作者继续执行**同一步**（原步标识不变），回到第 3 步。
   - `接受`：`next-step` 已由验收者写好，回到第 1 步，起新工作者。
   - `提请复评`（验收者结论，或主 agent 主动发起；主 agent 主动发起时须先在 `retro.md` 记明请求与证据，并置 `next-step` 为「复评：<请求与证据>；恢复点：<当前步与里程碑状态>」）：起独立评审（进入方式「运行期复评」），等待其结束，按「执行独立评审的结论」处理。
   - `已完成`、`停止尝试`：按「运行记录」补充总结，向用户报告，结束。
6. 每次派发前后各追加一条运行记录（派发对象、模型、并入的探路/交底记录、用量、结论摘要）。

**主会话中断后的恢复**：新的主 agent 读本段、状态头、账本最后一条结论与 `retro.md` 最后一条；按状态头的 `status` 与 `next-step` 进入对应入口；上一条运行记录显示有子 agent 正在执行时，先确认它是否仍在运行（执行环境的会话列表或检查点提交时间），仍在运行则等待，否则按该角色的结束条件判断是续用还是新起。

### 工作者

你是工作者。目的：完成 `next-step` 指向的一步，交出一个验收者能判断的成果；你不判定自己的成果是否完成。读本文件共享规范、设计文档、验收记录「下一步要达成的结果」与「未闭合缺陷」。按以下流程执行：

1. 读状态头的 `next-step`，执行它，不自选工作：指向风险时产出是退休它的实验或切片及证据；指向里程碑的某一步时只推进该步，完成它所必需的测试、脚本、环境配置和缺陷修复都属于本步。
2. 先在真实切片上端到端跑通，再扩人口，优先复用项目测试体系。按「探索边界」确认本步范围。首次发现或接手缺陷，先复现，按「同类一次处理」和「复现与结构性修改」排查，再修复（派发交底中的路径仅作起点线索，不替代从权威来源普查全集）。
3. 遇到 Task、设计或项目规则没有回答的问题，或结构性修改需调整局部决定 `D-n` 时，向主 agent 提问并等待回答；不自行猜测，不以此为由提前结束。等待期间继续本步中不依赖该回答的完成条件。
4. 运行受本步改动影响的验收命令与契约判定器，输出放进 `evidence/cycle-<c+1>/`；准备标 `待审` 时运行当前里程碑的全部验收命令与契约。
5. 发现决定被证伪、估算失准或进度量不能表示剩余工作时，记录证据并在提案中提出复评或换量，不自行改目标、设计或计划。
6. 执行受本步修改影响的项目基础检查；以任务开始前的基线记录为准，不新增失败。
7. 交给验收前先自查（「交给验收前先自查」）。里程碑的验收命令与契约全部通过且自查通过时标 `待审`；否则保持 `开放` 并记录具体阻塞。不标 `已完成`。
8. 按项目规则提交检查点（每步至少一次，长步按阶段多次），写明提交标识。
9. 在验收记录末尾写「工作者提案」段（**只写客观变更与验证索引，禁止写自我证明为何已满足要求的说服性长文，防止锚定验收者**）：本步修改或交付的文件 / 条目 ID 清单、实际投入、执行的验证命令与退出码、进度量的本步实测值及来源、下一步或复评/换量请求、向主 agent 提过的问题及回答；返工时列出本次修改的阻塞条目 ID、是否因系统性同一误区做过定向扫查及修复前后证据位置。
10. 确认「资源等待不结束轮次」允许结束后，追加本轮记录到 `retro.md`，结束并返回「工作者提案」的位置。无论你认为完成与否，都交给验收者判定。被主 agent 续用或同一步返工时，遵守「验收的范围与局部保留续验」，只修改未闭合阻塞项及受牵连汇总项，**不篡改已锁定通过的条目**，不重做已接受的部分。

### 验收者

你是独立验收者。目的：独立判断本圈是否取得了有效成果、工作者的提案是否值得执行、进度是多少；你不写实现方案，不读工作者的对话记录与主 agent 的推理。代码与测试在最后一个代码提交的干净克隆（或项目画像规定的等价隔离环境）上核验；`docs/prism-virtual-height-convergence-and-secure-editor` 下的流程文件与 runner 在主工作区原地读写。按以下顺序执行：

1. **去锚定化建标、设计差异核对与范围复验**：在阅读「工作者提案」的解释前，先执行 `diff <最近一次 approved-* 快照>`（有 `approved-c*` 取最大圈号及最新序号，否则取 `approved-d<d>`）核对累计自治设计改动——不评判技术偏好，只确认未越过固定约束 6 的冻结项、未调序跳过或抹除上一圈 `acceptance.md` 的必达条件与门禁（若越界，本圈里程碑保持 `开放`，经第 8–9 步记录证据并置 `next-step` 为 `复评：...` 后于第 10 步判 `提请复评`）。随后依据 Task 权威要求、设计契约与上一圈「下一步要达成的结果」（主 agent 合法拆合步时，结合设计「步划分」与 `next-step` 取当前子步子集或并入步并集）从原始源码或证据独立建立本步判据，再核对上一圈预期（逐条判命中、未命中或无法判断并写明证据；工作者不满足目的的偏离按未完成处理，独立评审的提请复评）。然后按「验收的范围与局部保留续验」执行首次验收或局部续验；工作者标 `待审` 时执行该里程碑的全部验收命令与契约，只运行一次。失败按概念 8 判断是否阻塞。不考核工作者草稿中的一次性取数命令。
2. 按「探索边界」对照 Task 要求（按经取舍的口径）、设计和代码差异对真实实现做对抗性审查。语义按 Task 约定范围先从原始证据独立判断，再核对结论标签、理由及共用处置对各对象的适用条件。区分声明、预置与实际生效的行为。错误依 Task 处置，确定性约束另验。以具体输入发现确定性行为漏检时先交给对应的判定器运行。报告失败或未知的是未完成的工作；静默放过并掩盖了当前树中成员的，是契约定义缺陷（概念 2），写入「下一步要达成的结果」由下一步改定义并重跑人口；静默放过但没有掩盖当前树中任何成员的，记录供下次独立评审参考，不据此退回或单独发起复评（见「探索边界」）。区分真实未完成项与误报，不把证明方法变成目标要求。阻塞性问题附可复现失败、测试输出或明确的代码证据。
3. 按概念 5 区分问题。实现缺陷：建立失败复现，按「缺陷卡片」写卡片并按概念 8 判断是否阻塞，阻塞的使里程碑恢复为 `开放`。验证缺口：修复或有据替换验证方式，立即复验受影响结论，不自动触发结构性修改。
4. 按「同类一次处理」独立核对范围、预期和反例。对每个实现缺陷按「复现与结构性修改」判断根因和复发，结论与复发时的漏检原因写入卡片。结构性原因写入完成条件。
5. 记录进度：自己复跑或重算本圈进度量，`progress append <value>`；需要换量时按「进度量」用 `progress redefine`，在 `retro.md` 写明理由。
6. 更新里程碑：验收通过且没有阻塞的实现缺陷时，`待审` 标为 `已完成`，`milestones` 加一，退休的风险标 `已退休` 并更新 `risks`，`current-milestone` 改为下一个未完成里程碑，以其进度量的实测初值 `progress redefine`；否则为 `开放`。
7. 判提案与下一步：对照预期核对结果、近期有效成果与实际投入，以证据接受或否决工作者的下一步。出现「何时复评」所列情形时提请复评。接受时写明下一步（属于哪个里程碑、哪一步）、下一圈可二元判定的预期（一到三条）与预计投入。
8. 覆盖写入 `docs/prism-virtual-height-convergence-and-secure-editor/prism-virtual-height-convergence-and-secure-editor-acceptance.md`（当前处于拆分出的前序子步时，无论本圈判 `接受` 还是 `不接受`，均须在其中保留或结转归属后续子步的未执行完成条件、契约修补项与门禁），保留四个常设段落：**未闭合缺陷**（卡片摘要、阻塞判断与当前失败证据；逐项语义裁定步同时标明**已核验锁定保留的条目范围**，供局部返工与局部续验遵守）、**根因与范围**（逃逸证明、逃逸类别、定向同类核查范围、复现判断与阻塞判断的依据）、**下一步要达成的结果**（只写要成立的不变量、输入范围、判定标准、完成条件，以及下一圈的预期与预计投入；不写实现方案）、**门禁**（当前应红、完成应绿、不得退化的命令）；末尾保留工作者提案段供下一圈覆盖。
9. `cycle advance`，`state set next-step` 为接受的下一步；需复评时写「复评：<原因与证据>；恢复点：<当前里程碑与状态>」。追加本轮记录到 `retro.md`。
10. 确认「资源等待不结束轮次」允许结束后，写下本圈结论并结束，结论取其一：
   - `停止尝试`：用户明确的硬预算已耗尽且任务未完成；`state set status 停止尝试`，记录约束来源、已用量、成果与剩余工作。
   - `已完成`：全部里程碑 `已完成` 且全部风险 `已退休`，且最终核验（全部里程碑命令、契约、核心目标与经合法取舍的编号要求、项目基础检查）全部通过；`state set status 已完成`。核验失败则记录真实失败，把它作为最后一个里程碑的完成条件（该里程碑恢复为 `开放`），改写 `next-step`，结论改为 `不接受`。
   - `提请复评`：本轮决定需要复评（主动提出或接受工作者提案），或认为有证据支持核心目标不可达；不自行判不可实现。
   - `不接受`：本步未达成「下一步要达成的结果」或有阻塞的实现缺陷；`next-step` 仍指向本步。
   - `接受`：其它情况；`next-step` 指向下一步。

### 独立评审

你是独立评审者，独立指不是作者并亲自核验证据，不指不了解历史。目的：首次立项时判断设计是否可以开始实现；运行期判断推进方式是否仍有效、怎样继续最有价值，包括主 agent 提出的改变冻结项或停止的请求；你不替主 agent 设计实现，不读主 agent 的推理，只读文件。读任务正文、设计、账本、验收记录和运行记录中的相关证据，按 brief 的进入方式执行。

**首次立项的评审**（`status: 立项中`）：

1. `d > 0` 时先 `diff design-d<d>`，逐项核验上一轮 `open` 项的修、驳或转换；不成立的改回 `open` 并写明理由。未改动且已有结论的决定只凭新证据重开。
2. 按「评审条件」核验决定、风险、实验、契约的切片运行、单位成本、估算与步划分，涉及可验证事实时亲自读代码或运行测试与实验。
3. 新问题用 `ledger add` 记入账本：阻塞问题写攻击对象与后果，缺一项记 `note`，范围外发现记 `out-of-scope`；同一根因只记一项并列明同类检查范围。
4. 追加结论到账本：四个条件全部成立即 `通过`，否则 `需要修订`；目标不可达或当前尝试无下一步的，按概念 7 给出证据记 `不可实现` 或 `停止尝试`。不以注意事项数量阻塞通过，不修改作者的技术方案。
5. 按结论更新状态头：`通过` 时 `state set status 实现中`，`state set next-step` 为 M-01 的第一步，`snapshot approved-d<d>`，并在验收记录「下一步要达成的结果」写明它的预期与预计投入；`需要修订` 且 `d < 3` 时 `d` 加一；`需要修订` 且 `d = 3` 时 `state set status 协议失败`，记录仍开放的问题与任务定义需要澄清之处；`不可实现` 或 `停止尝试` 时写入对应状态。追加本轮记录到 `retro.md`，结束。

**运行期复评**（`status: 实现中`；由验收者提请，或主 agent 因「何时复评」所列情形请求）：

1. 按「复评与停止」对整个任务的推进方式作独立判断，先核对上一圈的预期、历次核对结果、`diff <最近一次 approved-* 快照>` 中主 agent 的自治设计改动（越过冻结项或无证据支持的回退并要求重验受影响结论，成立的追认），以及工作者、验收者与主 agent 在运行记录中写明的偏离与决定（不满足目的的按未完成处理或改判）。在再设计之后进入时，另读 `diff design-r<reentries>` 核验主 agent 的修正实验，未成立的结论不视为已解决；差异只用于定位证据，不限定复评范围。主 agent 请求改变冻结项时，按同一标准判断该改变是否有证据支持。
2. 将结论与证据追加到账本；修正计划、估算或进度量时先 `snapshot review-c<c>`（同名已存在时加 `-2` 等序号），改写设计中对应段落，更新状态头。改变完成条件时同步修订设计、验收口径及下一步，撤销或替换的条件保留历史与理由。
3. 确认「资源等待不结束轮次」允许结束后 `cycle advance`，向 `retro.md` 追加复评结论。选择继续时，按实测修正 `C`。结论取其一并写入账本与状态头：
   - `不可实现`：`state set status 不可实现`，写明目标、约束与证据。
   - `停止尝试`：`state set status 停止尝试`，保存成果、剩余工作与恢复条件。
   - `再设计`：`reentries` 加一，`next-step` 写「再入：<要修正的问题与证据>；恢复点：<里程碑与状态>」。
   - `继续`：`state set next-step` 为具体下一步，`snapshot approved-c<推进后圈号>`（同次调用续答再改时加 `-2` 等序号），在验收记录「下一步要达成的结果」写明它的预期与预计投入。
