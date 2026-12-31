<!-- generated-by: orchestrated-task | template-sha256: b5f663485901 | generated-at: 2026-12-31 -->
# prism 项目画像

## 1. 项目定位

`fluxionlab/prism` 是 FluxionLab 的 L3 Desktop 项目（macOS 与 Windows），目标是把 MoonBit 应用逻辑 AOT 编译为原生代码，以 `@layout.LayoutEngine`、`@locus.SceneGraph` 与 `@locus.PointerRouter` 统一驱动保留模式 2D GPU 场景图渲染桌面高密度界面，并深度接入双端原生窗口、字体塑形、输入法、菜单、剪贴板与无障碍外壳。

**当前已落地 Phase 2 全栈桌面实现、Wave 2 L2 跨层统一与作用域回调收口、双模式原生交互外壳、无需 Fork 外部多包打包流水线与三平台 CI 验收闭环。** 全仓共 11 个 MoonBit 包（10 个三后端同构包 + 1 个原生导出包）与 3 个平台目录：[根包公开接口](../src/pkg.generated.mbti)保持极简同构门面（仅导出 `version()`），与 [`README.mbt.md`](../README.mbt.md) 一起在 `native`、`js`、`wasm-gc` 三后端验证；[同构应用门面](../src/app/pkg.generated.mbti)（含 13 项 `.mount()` 零 `ignore(...)` 视图构建器、MoonBit 图像池 API、采用 `@delta.Scoped*` 作用域安全回调容器与旗舰工作台 `workspace_app_root`）与 8 个同构核心子包（`seam`、`wire`、`focus`、`editor`、`virtual`、`widgets`、`a11y`、`shell`）统一复用四只读上游（`delta`、`layout`、`locus`、`headless`），覆盖 `@layout -> @locus` 权威补丁交接（`ShapedTextId::to_pool_index()`）、`@locus` 零拷贝视图帧编解码（`encode_view` / `decode_frame_view`）、响应式协调、多窗口与焦点/快捷键、委托 `@headless` UAX #29/UTF-16 分词并带横/纵内部滚动与多击选词/选行的自绘文本编辑、委托 `@headless.FenwickHeights` 与 `@headless.TreeKeyProjection` 的 100,000 行窗口化表格/列表/树、委托 `@headless.compute_overlay_layout` 与 `@delta.Scoped*` 的分栏/滚动/右键菜单/悬停提示浮层、无障碍树增量同步、原生菜单与拖放以及内存测试宿主 `VirtualHost`；[原生导出包](../src/spine_native/pkg.generated.mbti)以单一 `foreign_library` 归档（59 个 `#export_name` 符号）与可替换业务入口 [`app_entry.mbt`](../src/spine_native/app_entry.mbt)（默认挂载 `workspace_app_root` 并驱动独立 `prism_demo_app`，同时支持外部多包工程经 [`gen-external-wrapper.mjs`](../scripts/gen-external-wrapper.mjs) 与双端打包脚本及 [`build-macos-host-lib.sh`](../scripts/build-macos-host-lib.sh) 零 Fork 消费）暴露可移植 C11 ABI；`platforms/{shared,macos,windows}/` 落地共享 C11 无损 17 类 `@locus` 与 `"PRMI"`/`"PRMS"` 协议解码器、四方字形池、`prism_image_pool` 图像池与统一 `prism_bridge_is_in_dispatch` 忙态守卫，以及 macOS（AppKit + CoreText + ImageIO + 双模式屏幕可见 VSync `CAMetalLayer`/CoreGraphics 持久背板 + 三层翻转 `NSView` 三明治/浮层光标屏蔽/硬件 `BT.601`/`BT.709` 视频槽/多窗口 `prism_macos_app_t` 与析构安全 `schedule_external_drain` + `NSTextInputClient` + `NSMenu` + `NSAccessibility` + `NSDraggingDestination` + 独立 [`prism_demo_app.m`](../platforms/macos/prism_demo_app.m)）、Windows（Win32 DPI v2 + DirectWrite + WIC + 双模式屏幕可见 VSync DXGI/Direct2D/D3D11 WARP + 生命周期 ABI v3/只读编辑器协同 + IMM32 + `HMENU`/`HACCEL` + COM `IDropTarget` + `UIAutomation` + 独立 [`prism_demo_app.cpp`](../platforms/windows/prism_demo_app.cpp)）双端原生宿主与四层 200/250 轮全图元长稳压力套件。[烟测](../src/prism_test.mbt)与[跨仓回归](../src/upstream_contract_test.mbt)持续守卫 L0–L2 四上游接缝不变量。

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
| `src/focus/` | 窗口级 `FocusRing`、模态/菜单 `FocusTrap`、子树作用域（`ShortcutScope::subtree`）与两阶段（`ShortcutPhase::{BeforeCapture, AfterBubble}`）按平台惯例（macOS `Cmd` / Windows `Ctrl`）匹配的快捷键路由。纯同构 |
| `src/editor/` | 自绘文本编辑器状态机与视图（委托 `@headless` UAX #29 扩展字素簇与 UTF-16 分词引擎，支持横向/纵向内部滚动、双击选词/三击选行、UTF-16 选区、闪烁光标、撤销/重做、剪贴板、IME 组合态保护）。纯同构 |
| `src/virtual/` | 委托 `@headless.FenwickHeights` / `compute_anchor_scroll_adjustment` 与 `@headless.TreeKeyProjection` 的有界挂载变高 `VirtualList`、多列 `VirtualTable`（实测 100,000 行）与可折叠 `VirtualTree`。纯同构 |
| `src/widgets/` | 委托 `@headless.compute_overlay_layout` 与 `@delta.Scoped*` 回调槽位的可拖拽 `SplitPane`（支持对称 `max_first`/`max_second` 限宽）、平滑 `ScrollView`、`OverlayLayer`、带 `@layout` 真实可见文字与柔和模糊阴影的 `ContextMenu` / 多行折行及打开期重测 `Popover` / `Tooltip` 与 `CursorRegistry`。纯同构 |
| `src/a11y/` | 增量无障碍语义树、世界坐标同步与屏幕阅读器动作路由。纯同构 |
| `src/shell/` | 声明式原生 `MenuBar` 差异同步与裁剪/滚动感知 `DropRouter`（跨平台路径规范化）。纯同构 |
| `src/app/` | 公开应用门面（`DesktopApp`、`WindowConfig`、`ViewCtx`、图像池 API 与全部 13 项 `.mount()` 零 `ignore(...)` 正交构建器，含 `BoxBuilder::{focus_group, focusable, tab_index}` 与顺序无关 `BoxBuilder::a11y`/`children`、`MountedTextEditor::{resync_bound_value, dispose}` 及专属子作用域双向幂等销毁、同帧多槽焦点回退合并，采用 `@delta.Scoped*` 与 `@locus.WireEncoder::encode_view`）、旗舰全图元工作台 `workspace_app_root`、多窗口 `DesktopRuntime`、`AppSession` 及确定性内存测试宿主 `VirtualHost` / `MultiWindowVirtualHost`。不得向业务层泄漏内部测试桩或协议字节偏移 |
| `src/spine_native/` | Native C-ABI 导出包，声明 `supported_targets = "native"` 和 `pkgtype(kind: "foreign_library")`，导出 59 个 `#export_name` 平面 C 符号（含挂载前 `spawn_token` 构造 `prism_window_create_with_token` / `prism_window_create_app_with_token`、Run-Once 首帧两阶段非重入生命周期排空与生命周期 ABI v3、首帧平台标识构造 `prism_window_create_app_with_platform`、VSync 事件合并 `prism_window_dispatch_event_only_wire`、单调时钟/定时器/`last_key_handled`、初始窗口配置与 `"PRMI"`/`"PRMS"` 桥接），只绑定可移植 ISO C11 函数表桩；通过 [`app_entry.mbt`](../src/spine_native/app_entry.mbt)（默认挂载 `workspace_app_root`）及外部包装器 [`gen-external-wrapper.mjs`](../scripts/gen-external-wrapper.mjs) 提供可替换业务根入口；每个可执行程序只链接单一最终导出归档（恰好 1 个 `moonbit_init`） |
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

1. **格式、接口、文档与三后端同构门禁（`scripts/ci.sh`）**：检查 `moon fmt --check ./src README.mbt.md src/guide.mbt.md`、`.mbti` 零漂移与未跟踪生成物、[文档与公开接口门禁](../scripts/check-docs.sh)（覆盖 `docs=5` 含 `src/guide.mbt.md`，同时校验 Markdown 相对链接、HTML `href`/`src` 及仓库规范 GitHub/raw URL 本地磁盘路径映射；0 坏链、0 硬编码私有路径、0 骨架残留、根包极简与 `src/app/` 零内部桩泄漏）；全 **11** 包通过 `native` 类型检查与测试（`357/357`），**10** 个同构包与 `README.mbt.md` / `src/guide.mbt.md` `mbt check` 同时通过 `js`（`351/351`）、`wasm-gc`（`351/351`）检查与测试（`--deny-warn`），包含覆盖渐变/贝塞尔路径/`PushClipPath`/模糊阴影/图像槽位与可见文字浮层的同构三后端 200 轮全图元长稳压力回归（`src/app/endurance_stress_test.mbt`）；末尾校验四个只读上游（`delta`/`layout`/`locus`/`headless`）工作树零污染。
2. **Perceus RC 跨文件回调清理静态审计门禁（`scripts/check-rc-cleanup.sh`）**：已内置于 `scripts/ci.sh` 与 `scripts/verify-clean-clone.sh`（在三平台 GitHub Actions `ci.yml` 全量执行），先运行 `--self-test` 24 项负向/跨文件/死函数/`@delta.Scoped*` 绑定与 `.clear()` 自检夹具证明判别力（`negative_rejected=19 positive_passed=5`），再按包目录跨文件聚合解析 `src/` 持有闭包或 `@delta.Scoped*` 字段的 `struct`/`enum` 及可达的 `dispose`/`on_cleanup`/`register_*_cleanup` 清理路径（实测 `RC_CLEANUP_PASS files=42 audited_structs=35 closure_enums=2 violations=0 unknown=0`），确保卸载与作用域销毁路径 100% 置空回调防 RC 引用环。
3. **原生门禁分派自测**：[原生门禁](../scripts/check-native-hosts.sh)在检测到 native 专用包、`src/ffi`、`src/*_native`、`platforms/{shared,macos,windows}` 或 `.c`、`.h`、`.m`、`.mm`、`.cpp`、`.swift` 文件时，强制要求非空的 [原生宿主测试脚本](../scripts/test-native-hosts.sh)并执行一次，失败码原样上抛（由 `bash scripts/test-native-host-gate.sh` 自测分派与错误传播）。
4. **单一发布归档、可移植 C11 ABI 往返与外部多包消费验证（`PRISM_C11=required`）**：通过 `moon build --target native --release --output-json ./src/spine_native` 生成单一归档并由 [`scripts/audit-native-symbols.mjs`](../scripts/audit-native-symbols.mjs) 校验恰好 1 个 `moonbit_init` 定义与全部 **59** 个 `#export_name` 导出符号（含 `prism_window_create_app`、`prism_window_create_app_with_platform`、`prism_window_create_with_token`、`prism_window_create_app_with_token`、`prism_window_dispatch_event_only_wire`、Run-Once 首帧两阶段生命周期排空与生命周期 ABI v3、单调时钟/定时器/`last_key_handled`、初始窗口配置与 `"PRMI"`/`"PRMS"` 桥接）；在 macOS 与 Linux 用 `-std=c11 -Wall -Wextra -Werror`（Windows 用 MSVC `-std:c11 -W4 -WX`）编译链接（含 `platforms/shared/prism_image_pool.c` 与 `prism_native_slot_tree.c`）并运行全量往返（`54` 项）与 **250 轮全图元跨子系统 OS RSS 稳态长稳回归**，并通过 [`scripts/test-external-app.sh`](../scripts/test-external-app.sh) 在仓库外临时目录验证无需声明 `fluxionlab/headless` 的外部多包消费者打包（含 macOS `scripts/build-macos-host-lib.sh` 静态库缓存与 `build-macos-app.sh --extra-cxxflags` 隔离）与端到端执行。
5. **双端真实原生宿主、独立交互 Demo 烟测与干净克隆端到端复现（`PRISM_MACOS=required` / `PRISM_WINDOWS=required`）**：
   - **macOS（本机与 `macos-latest`）**：以 `-fobjc-arc -Wall -Wextra -Werror` 编译运行双模式（屏幕可见 VSync 交换链交互 + 离屏）AppKit + CoreText + ImageIO + Metal/CoreGraphics 真实宿主测试（`119` 项，含全 17 类原语与旗舰工作台像素回读/交互、侧键 `BACK`/`FORWARD`/`MIDDLE` 映射回归、单调时钟 500ms Tooltip 与外部根/窗口配置透传、Run-Once 首帧两阶段生命周期排空、多窗口 `spawn_token`/`RaiseWindow`、只读编辑器协同、四维 `is_busy` 与析构安全 `schedule_external_drain`、原生槽正向聚焦/去重 `try_handle_key_equivalent`/三明治双 `NSTrackingArea` `mouseMoved:` 去重/未遮挡 `ExternalView` 光标保护与浮层光标接管、`BT.601`/`BT.709` 硬件视频像素回读、**200 轮全图元与视频全栈长稳压测**、`CFGetRetainCount` 零异常检查、`cg_image_live=0`/`image_live=0`/`video_*_live=0` 与 `mach_task_basic_info` RSS 稳态断言），并链接校验独立 `prism_demo_app`（恰好 1 个 `moonbit_init`）完成 `AUTO/Metal` 与 `CG-fallback Dark` 双烟测，以及外部多包 `.app` 打包、嵌入式静态库无头 CLI 与真窗零泄漏集成验证。
   - **Windows（`windows-latest`）**：在 MSVC 环境下以 `-std:c++17 -W4 -WX` 编译运行双模式（屏幕可见 VSync DXGI/WIC + 离屏）Win32 + DirectWrite + WIC + Direct2D/D3D11（无独显 CI 自动启用 WARP 光栅化并执行 `ClearState()+Flush()` 延迟销毁排空）+ Run-Once 首帧两阶段生命周期排空（含 `SetWindowTitle`/`CloseWindow`）与 ABI v3 + `read_only`/非编辑焦点 `HIMC` 动态解绑（`ImmAssociateContextEx`）+ IMM32 + UIAutomation + `HMENU`/`HACCEL` + COM `IDropTarget` 真实宿主测试（`88` 项，含真实 `SendMessageW` 多击追踪、首帧 HiDPI 自动探测、`AltGr` 快捷键消费抑制 `WM_CHAR`、CSS 等比圆角胶囊盒像素回读、全 17 类原语与旗舰工作台像素回读/交互、**200 轮全图元全栈长稳压测**、DirectWrite/COM/画刷/图像/交换链终态 100% 归零与 `GetProcessMemoryInfo` `PrivateUsage` 稳态平台断言），并完成独立 `prism_demo_app.exe` 双烟测与外部多包 `.exe` 打包真窗集成验证；非 Windows 开发机本机执行共享 C11 往返与 Windows 宿主源码语法/协议/边界静态校验（`WINDOWS_STATIC_OK`），合入主分支前通过 GitHub Actions 三平台 CI 实测；任何 `required` 平台缺工具、缺产物或零测试均须失败。
   - **独立干净克隆端到端核验**：[干净克隆验证脚本](../scripts/verify-clean-clone.sh)在独立临时克隆上零手工修补完成四上游 `ensure-deps.sh`、`check-docs.sh`、`check-rc-cleanup.sh --self-test`、`check-rc-cleanup.sh`、`ci.sh`（含 `test-external-app.sh`）、以 `.mount()` 零 `ignore(...)` 风格替换 `src/spine_native/app_entry.mbt` 自定义业务根、`moon build --target native --release` 符号表全量核验（`moonbit_init=1`、`59/59` 导出符号）、显式链接 `prism_image_pool.c` 与 `prism_native_slot_tree.c` 的 C11 往返、本机 macOS 真实启动/点击/像素回读严格零泄漏关闭以及四只读上游工作树零污染复核。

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

- 设计文档：`docs/prism-same-editor-ime-cancel-and-split-collapse-focus/prism-same-editor-ime-cancel-and-split-collapse-focus.md`，开头是状态头。
- 评审账本：`docs/prism-same-editor-ime-cancel-and-split-collapse-focus/prism-same-editor-ime-cancel-and-split-collapse-focus-review.md`，跨轮追加，不覆盖。
- 验收记录：`docs/prism-same-editor-ime-cancel-and-split-collapse-focus/prism-same-editor-ime-cancel-and-split-collapse-focus-acceptance.md`，每圈覆盖，保留四个常设段落（见「验收者」）。
- 运行记录：`docs/prism-same-editor-ime-cancel-and-split-collapse-focus/retro.md`，每轮追加一条（见「运行记录」）。
- 证据目录：`docs/prism-same-editor-ime-cancel-and-split-collapse-focus/evidence/`。runner 写的快照在 `evidence/snapshots/<标签>/`（立项 `design-d<d>`，再入 `design-r<n>`，复评 `review-c<c>`，独立评审放行基线 `approved-d<d>` / `approved-c<推进后圈号>`）；立项与再设计的实验输出放 `evidence/d<d>/`，每圈（圈号 `c+1`）的运行输出放 `evidence/cycle-<圈号>/`。
- 可执行参考：`docs/prism-same-editor-ime-cancel-and-split-collapse-focus/reference/`。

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
node prompt/skill/cycle.mjs docs/prism-same-editor-ime-cancel-and-split-collapse-focus state set <key> <value>      # 改一个状态头字段
node prompt/skill/cycle.mjs docs/prism-same-editor-ime-cancel-and-split-collapse-focus snapshot design-d<d>         # 改写设计前存快照
node prompt/skill/cycle.mjs docs/prism-same-editor-ime-cancel-and-split-collapse-focus diff design-d<d-1>           # 上一快照与当前设计的差异
node prompt/skill/cycle.mjs docs/prism-same-editor-ime-cancel-and-split-collapse-focus ledger add <id> <blocking|note|out-of-scope> <攻击对象> <后果或内容>
node prompt/skill/cycle.mjs docs/prism-same-editor-ime-cancel-and-split-collapse-focus ledger set <id> <open|closed|rebutted|note> [说明]
node prompt/skill/cycle.mjs docs/prism-same-editor-ime-cancel-and-split-collapse-focus progress append <value>      # 记录本圈实测值
node prompt/skill/cycle.mjs docs/prism-same-editor-ime-cancel-and-split-collapse-focus progress redefine "<量名>(<down|up>)" <value>  # 换量，旧序列保留在 || 之前
node prompt/skill/cycle.mjs docs/prism-same-editor-ime-cancel-and-split-collapse-focus cycle advance                # c 加一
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

## 任务：同聚焦编辑器非 IME 断组字双端同步取消、分栏折叠可见性与焦点收拢及按钮可选点击落焦

### 背景

`prism-v9` 合入后终审深度复查检出 4 项需要封版微型外科热修的问题：
1. `[Prism-P1-01]` 同一聚焦 `TextEditor` 内由非操作系统 IME 事件（如框内点击新光标偏移、快捷键撤销/取消，或同栏不抢焦按钮/定时器/`bind_value` 外部文本重置）终结 MoonBit 组合态（`has_marked_text: 1 -> 0`）时，macOS（`platforms/macos/prism_macos_host.m:7739-7790`）与 Windows（`platforms/windows/prism_windows_host.cpp:2551-2595`）原生宿主仅在跨编辑器切焦或失焦时调用 `discardMarkedText` / `ImmNotifyIME(CPS_CANCEL)`，未同步取消系统输入法预编辑缓冲。
2. `[Prism-2B-03]` `@widgets.SplitPane`（`src/widgets/split_pane.mbt`）拖拽越过 `collapse_threshold` 折叠为 `0px` 时，未同步隐藏被折叠窗格的场景节点，未区分用户主动拖拽/双击复位与容器被动缩放/程序设宽；`@focus.FocusManager`（`src/focus/manager.mbt`）尚未结合 `@locus.SceneGraph::is_effectively_visible` 判定节点可见性，`@app.split_pane`（`src/app/facade.mbt:1009-1033`）尚未实现展开/折叠非对称时序的焦点收拢。
3. `[Prism-2B-02]` `@app.ButtonBuilder`（`src/app/blueprint.mbt`）当前点击不改焦点（符合桌面工具栏/查找栏按钮默认不抢焦契约），但缺少可选的点击落焦级联声明能力。
4. `[Prism-P2-01..02]` 两项宿主与会话销毁防御性收口：macOS `macos_try_focus_native_slot`（`platforms/macos/prism_macos_host.m:6812-6826`）缺少 `[rec.externalView isHidden]` 守卫；`AppSession::destroy_wire`（`src/app/session.mbt:1932-1960`）兜底销毁循环缺少 `ed.bind_value_getter.clear()`。

源码现状核实（基线 `9a2109e`）：
- 上游只读包 `.deps/locus/src/scene/pkg.generated.mbti` 已公开 `SceneGraph::is_effectively_visible(Self, @math.SceneNodeId) -> Bool`，`src/focus/moon.pkg` 已导入 `fluxionlab/locus`，4 项改动均在本仓内闭环，无需修改任何上游框架。
- 本仓工作树干净，分支 `prism-same-editor-ime-cancel-and-split-collapse-focus` 从 `main`（`9a2109e`）切出，`prompt/skill/cycle.mjs` 已就位且与模板同源。

### 核心目标

1. **核心目标 1（同聚焦编辑器非 OS IME 断组字双端同步取消，`[Prism-P1-01]`）**：同一聚焦 `TextEditor` 处于活跃 IME 组合态时，凡由非操作系统 IME 事件导致 MoonBit 组合态结束（`has_marked_text: 1 -> 0`），macOS 与 Windows 原生宿主当拍同步取消系统 IME 预编辑缓冲（macOS `[inputContext discardMarkedText]`、Windows `ImmNotifyIME(himc, NI_COMPOSITIONSTR, CPS_CANCEL, 0)`）；同时操作系统 IME 自身正常驱动的提交/取消/分句续组（含 `GCS_RESULTSTR | GCS_COMPSTR` 及 `WM_IME_STARTCOMPOSITION` 与首条 `GCS_COMPSTR` 间穿插消息）与直接注入的 `PRISM_EVENT_TAG_IME_*` 线事件零反向重入与零误取消。
   - **可判定验收**：macOS（含同步更新的 `run_m02_1_req05_dual_keyless_editors_ime_discard_body` 与新增正向/防误触发回归）与 Windows（含新增正向/分句续组/穿插消息回归）宿主测试全绿，三平台 GitHub Actions CI 全绿。
2. **核心目标 2（`SplitPane` 折叠可见性与非对称时序焦点收拢、主动分隔条缩放判定及按钮可选点击落焦，`[Prism-2B-03]` & `[Prism-2B-02]`）**：`SplitPane` 折叠为 `0px` 的窗格准确隐藏对应场景节点并保持 `divider_scene` 可见；提供 `SplitPane::is_user_resizing() -> Bool` 区分用户主动操作分隔条与被动/程序缩放；`FocusManager` 感知 `@locus.SceneGraph::is_effectively_visible` 并暴露 `reconcile_focus()`，`@app.split_pane` 严格按“展开先可见后 `on_change`、折叠/隐藏先 `on_change` 后隐藏并兜底 `reconcile_focus`”执行；`ButtonBuilder` 保持默认不抢焦契约 100% 兼容并新增可选 `ButtonBuilder::focus_on_click(Bool) -> Unit`（优先按钮自身 → 最近可聚焦祖先 → `clear_focus()`）。
   - **可判定验收**：`native`/`js`/`wasm-gc` 三后端同构单测全绿（含新增正向/边界回归与既有 `src/app/subtree_shortcut_and_box_focus_test.mbt` 零改动全绿）。
3. **核心目标 3（宿主/销毁防御性收口与全仓门禁/三平台合入闭环，`[Prism-P2-01..02]`）**：补齐 macOS `macos_try_focus_native_slot` 的 `[rec.externalView isHidden]` 守卫与 `AppSession::destroy_wire` 的 `ed.bind_value_getter.clear()`；保持 11 包无环架构、公开 API 与 C-ABI 100% 向后兼容、零下游业务词汇泄漏与零机器私有路径泄漏，通过全套本地五道门禁与 PR 三平台 CI 全绿并合入 `main`。
   - **可判定验收**：`scripts/ci.sh`、`scripts/check-docs.sh`、`scripts/check-rc-cleanup.sh`（`violations=0 unknown=0`）、`scripts/test-external-app.sh`、`scripts/verify-clean-clone.sh` 零警告通过，GitHub Actions `ubuntu-latest`/`macos-latest`/`windows-latest` 三平台全绿且分支合入 `origin/main`。

### 编号要求

1. **REQ-01（承重：核心目标 1）—— 双端同聚焦编辑器非 OS IME 事件终结组合态同步取消系统 IME 预编辑（`[Prism-P1-01]`）**：
   - **macOS（`platforms/macos/prism_macos_host.m`）**：
     - 在 `NSTextInputClient` 三处由操作系统输入法主动驱动的回调入口（`setMarkedText:selectedRange:replacementRange:`、`insertText:replacementRange:`、`unmarkText`）分发 `macos_dispatch_input_event` 期间维护重入深度计数（`host->in_os_ime_client_callback` 进出配对递增/递减，配合既有 `host->in_ime_keydown_dispatch`），并在 `prism_macos_host_dispatch_event` / `prism_macos_host_dispatch_event_only` 中识别直接注入的 `PRISM_EVENT_TAG_IME_*` 线事件作为 `is_direct_ime_event` 豁免；
     - 在 `macos_sync_editor_focus_state` 中，当 `prev_ime_active == 1` 且查询到 `istate->has_marked_text == 0` 时，除既有 `editor_switched`（`1 -> 1` 不同 `focus_key`）与 `blurred_editable_editor`（`1 -> 0` 失焦）外，纳入同编辑器非 OS IME 终结分支 `same_editor_non_ime_end = (prev_has_ed && next_has_ed && !editor_switched && istate->has_marked_text == 0 && !host->in_os_ime_client_callback && !host->in_ime_keydown_dispatch && !is_direct_ime_event)`：在 `!host->in_host_callback && host->view != nil && !host->in_ime_discard_marked_text` 守卫下调用 `[[host->view inputContext] discardMarkedText]`、归零 `host->ime_marked_active` 并递增 `host->stats.ime_editor_switch_discard_count`；
     - 当 OS IME 自身调用 `insertText:`、`unmarkText`、`setMarkedText:@""` 或测试直接派发 `PRISM_EVENT_TAG_IME_*` 线事件时，绝不反向重入调用 `discardMarkedText`；
     - 同步更新 `platforms/macos/test_macos_host.m` `run_m02_1_req05_dual_keyless_editors_ime_discard_body` Step 5b–6：先保留非组字态同框点击 `(80.0, 28.0)` 断言 `g_m02_1_discard_marked_text_calls == 1`，再对活跃组字态（`"ni"`）同框点击断言触发 `+1` 次 `discardMarkedText`（`1 -> 2`，随后 Step 6 `1 -> 0` 失焦增至 `3`，`0 -> 1` 聚焦 Editor B 保持 `3`）。
   - **Windows（`platforms/windows/prism_windows_host.cpp`）**：
     - 在 `prism_windows_host_t` 中独立新增 `int32_t ime_marked_active`（仅跟踪上一次同步时 MoonBit `ist->has_marked_text != 0` 的真实预编辑激活态，与 `host->ime_composing` 区分，并在 `win_reset_focused_editor_tracking`、`win_cancel_os_ime_composition` 及 `!next_has_ed` 时一并归零）；
     - 在 `WM_IME_STARTCOMPOSITION`、`WM_IME_COMPOSITION`、`WM_IME_ENDCOMPOSITION` 消息处理作用域内维护 `host->in_os_ime_message` 进出配对计数，并在 `prism_windows_host_dispatch_event[_only]` 中豁免直接注入的 `PRISM_EVENT_TAG_IME_*` 线事件；
     - 在 `win_apply_focused_editor_state` 中：① 跨编辑器切焦或失焦 `(editor_switched || blurred_editable_editor)` 当 `(prev_composing || prev_marked_active)` 为真时调用 `win_cancel_os_ime_composition(host)`；② 同聚焦编辑器非 OS IME 终结 `same_editor_non_ime_end` 仅当 `prev_marked_active == 1 && prev_has_ed && next_has_ed && !editor_switched && ist->has_marked_text == 0 && !host->in_os_ime_message && !is_direct_ime_event` 时归零 `host->ime_composing` 与 `host->ime_marked_active` 并调用 `win_cancel_os_ime_composition(host)`（触发 `ImmNotifyIME(himc, NI_COMPOSITIONSTR, CPS_CANCEL, 0)` 并递增 `ime_editor_switch_cancel_count`）。
   - **双端宿主回归测试**：在 `platforms/macos/test_macos_host.m` 与 `platforms/windows/test_windows_host.cpp` 新增实测：① 同一聚焦 `TextEditor` 活跃组字（`"ni"`）时框内另一字符偏移发送 `PointerDown` 固化文本 → 立即触发 1 次 `discardMarkedText` / `CPS_CANCEL`；② OS IME 正常 `insertText` / `WM_IME_COMPOSITION(GCS_RESULTSTR)`（含 `GCS_RESULTSTR | GCS_COMPSTR` 连续分句组字）及 Win32 `WM_IME_STARTCOMPOSITION` 后穿插 `WM_MOUSEMOVE` + `render_frame` 再发首条 `GCS_COMPSTR` → 断言 `ime_editor_switch_discard_count` / `ime_editor_switch_cancel_count` 零误增。
2. **REQ-02（承重：核心目标 2）—— `SplitPane` 折叠可见性、`is_user_resizing()`、`FocusManager` 场景可见性感知与 `@app.split_pane` 非对称时序焦点收拢（`[Prism-2B-03]`）**：
   - `src/widgets/split_pane.mbt`：
     - 在 `SplitPane::try_new`、`SplitPane::apply_geometry` 与 `SplitPane::set_second_visible` 中统一维护两子窗格根场景节点可见性（`second_visible == true` 时 `divider_scene` 恒为 `visible = true`）：`!second_visible` 时 `pane_a = true`、`divider = false`、`pane_b = false`；`second_visible` 时 `pane_a = !(geom.collapsed && sized_pane == First)`、`pane_b = !(geom.collapsed && sized_pane == Second)`；
     - 新增只读查询 `pub fn SplitPane::is_user_resizing(self : SplitPane) -> Bool`：在指针拖拽分隔条（`self.is_dragging()`）及双击分隔条触发 `reset_to_default()` 执行 `on_change` 回调期间返回 `true`，在 `set_size` / `bind_container_size` 容器被动缩放或外部程序化 `set_first_size` / `set_second_size` 期间返回 `false`；
     - 内部维护 `(pane_a_vis, pane_b_vis)` 快照与绑定 `scope` 的可选窗格可见性变化钩子（`@delta.ScopedCallback[(Bool, Bool), Unit]`，`check-rc-cleanup.sh` 保持 `violations=0`，且在 `geom == self.geometry` 仅翻转 `second_visible` 时同样触发）。
   - `src/focus/manager.mbt` 与 `src/app/session.mbt`：
     - `FocusManager::new(rt, platform?, scene? : @locus.SceneGraph)` 增加向后兼容可选参数 `scene?`（由 `src/app/session.mbt` 传入 `scene=core.scene`，无新增闭包字段）；
     - 将 `manager.mbt` 全部 5 处节点可见性判定（`first_effectively_focusable_in_subtree`、`first_effectively_focusable_descendant`、`is_effectively_enabled_and_visible`、`collect_dfs_ring`、`first_focusable_in_subtree`）统一收口为 `self.is_entry_self_visible(entry)`（要求 `entry.visible` 为真，且当 `(self.scene, entry.scene_node)` 为 `(Some(sg), Some(sn))` 时满足 `sg.is_effectively_visible(sn)`）；
     - 暴露 `pub fn FocusManager::reconcile_focus(self : FocusManager) -> Unit`（委托 `reconcile_focus_after_attr_change()`）。
   - `src/app/facade.mbt`（`@app.split_pane`）：
     - 将 `a_ctx.parent_focus` / `b_ctx.parent_focus` 通过 `core_ref.focus.set_scene_node(..., Some(split.pane_{a,b}_scene()))` 绑定至对应窗格场景根，并注册窗格可见性变化钩子，全路径严格执行非对称通知时序：
       1. 任一窗格由隐藏/折叠变为可见（`false -> true`）：先置 `scene.set_visible(pane_scene, true)` 并触发可见性钩子将对应 `pane_focus_group` 置 `visible = true`，再调用用户 `on_change`；
       2. 任一窗格由可见变为隐藏/折叠（`true -> false`）：先在 `pane_scene` 与 `pane_focus_group` 仍为 `visible = true` 时调用用户 `on_change`（保持折叠前 `FocusManager::focused()` 完好，供业务层 `is_in_subtree` 判定并主动迁焦），待 `on_change` 返回后立即置 `pane_scene` `visible = false` 并触发可见性钩子将 `pane_focus_group` 置 `visible = false`、执行 `core_ref.focus.reconcile_focus()`（若未主动迁焦则兜底清焦至 `None`、触发编辑器 `Blur` 并移出 `Tab` 环）。
   - 补充 `sized_pane = First` 与 `Second` 双向折叠、仅 `set_second_visible` 翻转（`geom` 未变）、`on_change` 内主动迁焦、未主动迁焦兜底失焦退出 `Tab` 环、展开恢复及 `is_user_resizing()` 三后端同构单测。
3. **REQ-03（承重：核心目标 2）—— `ButtonBuilder::focus_on_click(Bool) -> Unit` 可选落焦级联声明（`[Prism-2B-02]`）**：
   - 保持 `@app.button` 默认 `focus_on_click = false`（既有 `src/app/subtree_shortcut_and_box_focus_test.mbt` 全量断言零改动全绿）；
   - 在 `src/app/blueprint.mbt` `ButtonBuilder` 新增 `pub fn ButtonBuilder::focus_on_click(self : ButtonBuilder, enabled : Bool) -> Unit`（符合 `..` 级联规范、零 `unused value` 警告）：当显式设为 `true` 且左键 `PointerUp` 命中有效点击（`should_click == true`）时，在执行 `click_handler.run()` 前，若 `button_focus_node` 有效且 `core.focus.focus(button_focus_node)` 成功则聚焦按钮自身；否则从 `self.parent_focus` 起沿 `core.focus.parent(cur)` 向上逐层查找最近满足 `core.focus.focus(anc)` 的可聚焦祖先容器；整条祖先链均无可聚焦容器时调用 `core.focus.clear_focus()`；补充单测并保持 `check-rc-cleanup.sh` 零违规。
4. **REQ-04（承重：核心目标 3）—— 两项宿主与会话销毁防御性收口（`[Prism-P2-01]`、`[Prism-P2-02]`）**：
   - 在 `platforms/macos/prism_macos_host.m` `macos_try_focus_native_slot` 前置守卫中补齐 `|| [rec.externalView isHidden]`（与 `[rec.clipView isHidden]` 及 `macos_slot_has_active_external_view` 对齐），补充对应单测验证隐藏 `externalView` 时返回 `0` 不聚焦；
   - 在 `src/app/session.mbt` `AppSession::destroy_wire` 的 `self.core.editors` 兜底销毁循环中补齐 `ed.bind_value_getter.clear()`，与组件作用域 `on_cleanup` 对称。
5. **REQ-05（承重：核心目标 3）—— 全仓确定性结构不变量、本地五道门禁与 PR 三平台 CI 合入 `main`**：
   - 代码改动后统一运行 `bash scripts/update-mbti.sh` 更新并纳入本仓 `pkg.generated.mbti`，严禁修改 `.deps/*` 或裸跑 `moon info` / `moon fmt`；
   - 框架纯粹性：所有新增/修改代码、注释与测试完全使用通用 UI 框架术语，零下游产品名或机器私有路径泄漏；
   - 合并最新 `origin/main` 后本地全绿通过 `bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`bash scripts/check-rc-cleanup.sh`、`bash scripts/test-external-app.sh`、`bash scripts/verify-clean-clone.sh`，推送分支并经 PR 确认 GitHub Actions `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台全绿后合入 `main`。

### 准入分类

按性质拆分为 **A 类 + B 类**（零 C 类，所有要求均有确定性可执行判据）：

- **A 类（具体行为与回归矩阵）**：
  1. 同聚焦 `TextEditor` 非 OS IME 事件断组字双端同步取消及防反向重入/防误触发（REQ-01）：由 macOS 真实宿主测试套件（`PRISM_MACOS=required bash scripts/test-native-hosts.sh`）及 GitHub Actions `windows-latest` Windows 真实宿主测试套件（含 `test_windows_host.cpp` 新增与既有全部用例）直接判定；
  2. `SplitPane` 折叠场景可见性、`is_user_resizing()`、`FocusManager` 场景可见性集成与 `@app.split_pane` 非对称时序焦点收拢（REQ-02）：由 `moon test --target {native,js,wasm-gc} --deny-warn`（覆盖 `src/focus`、`src/widgets`、`src/app`）直接判定；
  3. `ButtonBuilder::focus_on_click(Bool) -> Unit` 与默认不抢焦兼容（REQ-03）：由 `moon test --target {native,js,wasm-gc} --deny-warn`（含 `src/app/subtree_shortcut_and_box_focus_test.mbt` 零改动全绿及新增回归）直接判定；
  4. `macos_try_focus_native_slot` `externalView isHidden` 守卫与 `AppSession::destroy_wire` `bind_value_getter.clear()`（REQ-04）：由 macOS 宿主测试、三后端同构单测与 `scripts/verify-clean-clone.sh` 直接判定。
- **B 类（全仓确定性结构不变量，复用既有 `scripts/` 判定器并输出非零分母计数）**：
  1. 公开文档链接、接口边界与机器私有路径零泄漏：`bash scripts/check-docs.sh`（输出 `docs=5`、`links`、`root_pub=1`、`app_leaks=0`）；
  2. Perceus RC 跨文件回调清理全体审计：`bash scripts/check-rc-cleanup.sh --self-test && bash scripts/check-rc-cleanup.sh`（输出 `RC_CLEANUP_PASS files=... audited_structs=... closure_enums=... violations=0 unknown=0`）；
  3. 单一 Native 发布归档与符号完整性：`node scripts/audit-native-symbols.mjs`（`moonbit_init=1`、全部 `#export_name` 导出符号）；
  4. 全仓三后端编译/测试/格式/`.mbti`/外部多包/只读上游零污染：`bash scripts/ci.sh`、`bash scripts/test-external-app.sh`、`bash scripts/verify-clean-clone.sh` 与 GitHub Actions 三平台 CI。

### 价值判断

- **全称性质残余容忍**：`0`（B 类门禁均要求 `violations=0`、`unknown=0`、`errors=0`、零警告）。
- **信任基允许范围**：MoonBit `1.0` 编译器与标准库、`clang`/`cl.exe`/`nm`/`dumpbin.exe`、AppKit（`NSTextInputContext`）、Win32 IMM32 及本仓三平台门禁脚本（`scripts/ci.sh`、`scripts/check-docs.sh`、`scripts/check-rc-cleanup.sh`、`scripts/audit-native-symbols.mjs`、`scripts/test-external-app.sh`、`scripts/verify-clean-clone.sh`）。
- **付费外部验证上限**：`0` 美元。
- **范围判定**：范围严格限定于 Q-01 所列 4 项微补丁（`[Prism-P1-01]`、`[Prism-2B-03]`、`[Prism-2B-02]`、`[Prism-P2-01..02]`）及对应单测与门禁合入；范围外缺陷按概念 8 登记，不扩大修改面；上游 `.deps/{delta,layout,locus,headless}` 严格只读。
- **降级分支**：无降级裁剪分支；所有 4 项需求均须完整交付并经三平台 CI 验证。

任务特定说明：

- **工作目录与子角色派发约定**：
  - 本任务执行目录为 `/Users/draco/Work/fluxionlab/prism/prism-same-editor-ime-cancel-and-split-collapse-focus`；所有相对路径读写及 shell 命令均以该目录为工作目录，每次执行 `run_command` 第一行必须先 `cd "/Users/draco/Work/fluxionlab/prism/prism-same-editor-ime-cancel-and-split-collapse-focus"`。
  - 环境准备：执行命令前确保 `export PATH="$HOME/.moon/bin:$PATH"`，需要 `node` 时自动纳入 `$HOME/.nvm/versions/node` 下最新 `bin`。
  - 在 Antigravity 内派发子角色（独立评审、工作者、验收者）时使用 `invoke_subagent`（`TypeName: "self"`, `Model: "inherit"`，brief 中写明本任务执行目录 `/Users/draco/Work/fluxionlab/prism/prism-same-editor-ime-cancel-and-split-collapse-focus` 以便子角色每次 `run_command` 先 `cd "/Users/draco/Work/fluxionlab/prism/prism-same-editor-ime-cancel-and-split-collapse-focus"`），并用 `send_message` 实现同一步续用与双工问答。
- **只读上游、框架纯粹性与门禁铁律**：
  - `.deps/{delta,layout,locus,headless}` 为只读上游符号链接，严禁修改其内任何文件，严禁无路径裸跑 `moon info` 或 `moon fmt`（统一运行 `bash scripts/update-mbti.sh` 与 `moon fmt ./src README.mbt.md src/guide.mbt.md`）。
  - 所有源码、注释、测试与公开文档完全使用通用 UI 框架术语，严禁出现任何特定下游业务产品名或嵌入式引擎名，严禁在 `src/`、`scripts/`、`platforms/`、`.github/` 及 5 份公开开发文档中出现机器私有路径（`/Users/...`、`/home/...`、`C:\Users\...`）。
  - 涉及 `platforms/windows/prism_windows_host.cpp` 改动后，可在最后里程碑之前通过 Draft PR 提前触发 `windows-latest` CI 实测（本机为 macOS，本机 `test-native-hosts.sh` 对 Windows 做静态校验 `WINDOWS_STATIC_OK`，最终须由 GitHub Actions 三平台实测全绿）。
- **隔离 worktree 与合入 `main` 约定**：
  - 本任务在隔离 worktree `/Users/draco/Work/fluxionlab/prism/prism-same-editor-ime-cancel-and-split-collapse-focus`（分支 `prism-same-editor-ime-cancel-and-split-collapse-focus`，从 `main` 切出）上执行，不直接改动 `main`：检查点提交推送到 `origin prism-same-editor-ime-cancel-and-split-collapse-focus`。把「合入 main」作为最后一个里程碑的完成条件：工作者把最新 `origin/main` 合并进分支（`git fetch origin && git merge --no-edit origin/main`，不用 rebase；冲突按仓库规则解决，共享的台账与清单取并集），`bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`bash scripts/check-rc-cleanup.sh`、`bash scripts/test-external-app.sh` 与 `bash scripts/verify-clean-clone.sh` 通过后先 `git push -u origin prism-same-editor-ime-cancel-and-split-collapse-focus`，再创建或转正 PR（`gh pr create --base main --head prism-same-editor-ime-cancel-and-split-collapse-focus --fill` 或 `gh pr ready prism-same-editor-ime-cancel-and-split-collapse-focus`），轮询确认检查已注册（`until [ "$(gh pr checks prism-same-editor-ime-cancel-and-split-collapse-focus --json name --jq 'length' 2>/dev/null || echo 0)" -gt 0 ]; do sleep 3; done`；严禁直接 `until gh pr checks prism-same-editor-ime-cancel-and-split-collapse-focus`，因 pending 返回退出码 8、失败返回 1 会死循环）后执行 `gh pr checks prism-same-editor-ime-cancel-and-split-collapse-focus --watch`（确认 `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台全绿），全绿后 `gh pr merge prism-same-editor-ime-cancel-and-split-collapse-focus --merge`（不要传 `--delete-branch` 以免 worktree 内切回 `main` 报错）；验收者在 `origin/main` 的干净克隆上核验该里程碑及三平台 CI 运行记录。终态之后、接力之前，主 agent 先执行 `git add -A docs/prism-same-editor-ime-cancel-and-split-collapse-focus && (git diff --cached --quiet || git commit -m "docs(prism-same-editor-ime-cancel-and-split-collapse-focus): record terminal status")` 并确认 `git status --porcelain` 为空；仅当终态 status 为 `已完成` 时执行 `git fetch origin && git merge --no-edit origin/main && git push origin HEAD:main`（若推送被拒则重新 `git fetch origin && git merge --no-edit origin/main` 后重试直至成功）；非 `已完成` 终态只执行 `git push -u origin prism-same-editor-ime-cancel-and-split-collapse-focus`，严禁推送 `main`。`.deps/{delta,layout,locus,headless}` 为只读上游符号链接，严禁修改其内任何文件或无路径裸跑 `moon info`（统一运行 `bash scripts/update-mbti.sh`）。队列文档本身只在主仓库根改动，不在本 worktree 改动。
- **队列终态接力条款**：
  - 本任务属于队列 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v10/prism-v10.md`。主 agent 在任何终止出口（状态头 status 为 已完成、停止尝试、不可实现 或 协议失败）写入终态总结并向用户报告之后、启动接力会话之前，必须先把 `docs/prism-same-editor-ime-cancel-and-split-collapse-focus/` 的终态记录提交落盘（执行 `git add -A docs/prism-same-editor-ime-cancel-and-split-collapse-focus && (git diff --cached --quiet || git commit -m "docs(prism-same-editor-ime-cancel-and-split-collapse-focus): record terminal status")` 并确认 `git status --porcelain` 为空；若本任务直接在 `main` 分支执行，紧接着执行 `git fetch origin && git merge --no-edit origin/main && git push origin main` 将该纯文档终态记录推送至远端，无需重跑 CI；若本任务在隔离 worktree 执行，仅当终态 status 为 `已完成` 时按第 6 条将终态记录合入并推送 `main`，当终态 status 为 `停止尝试`、`不可实现` 或 `协议失败` 时只执行 `git push -u origin prism-same-editor-ime-cancel-and-split-collapse-focus` 保留分支与 worktree 现场，严禁将未验收通过的分支推送至 `main`）。完成上述终态记录同步后，使用 `/Users/draco/Work/fluxionlab/prism/main/prompt/skill/new-antigravity-session.md` 中的方法启动一个新的 chat（执行 `bash /Users/draco/Work/fluxionlab/prism/main/prompt/skill/new_antigravity_session.sh -w /Users/draco/Work/fluxionlab/prism/main --model gemini-4-neon-high 'Please execute /Users/draco/Work/fluxionlab/prism/main/docs/prism-v10/prism-v10.md'`），只要启动并确认输出 conversationId 就可以结束，不要自己执行队列文档。主会话中断后恢复的主 agent 到终态时同样执行本条。

## 模型放置

| 角色 | 模型 | 强度 | 来源与理由 |
|---|---|---|---|
| 主 agent | Gemini 4 Neon | High | 用户指定；负责立项、探路与步编排、答疑拍板与推进 |
| 独立评审 | Gemini 4 Neon | High | 用户指定；负责独立设计审查与运行期复评（Antigravity `invoke_subagent` `TypeName: "self"`, `Model: "inherit"`） |
| 工作者 | Gemini 4 Neon | High | 用户指定；负责按步实现与检查点提交（Antigravity `invoke_subagent` `TypeName: "self"`, `Model: "inherit"`） |
| 验收者 | Gemini 4 Neon | High | 用户指定；负责干净克隆独立复验与判定（Antigravity `invoke_subagent` `TypeName: "self"`, `Model: "inherit"`） |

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

你是独立验收者。目的：独立判断本圈是否取得了有效成果、工作者的提案是否值得执行、进度是多少；你不写实现方案，不读工作者的对话记录与主 agent 的推理。代码与测试在最后一个代码提交的干净克隆（或项目画像规定的等价隔离环境）上核验；`docs/prism-same-editor-ime-cancel-and-split-collapse-focus` 下的流程文件与 runner 在主工作区原地读写。按以下顺序执行：

1. **去锚定化建标、设计差异核对与范围复验**：在阅读「工作者提案」的解释前，先执行 `diff <最近一次 approved-* 快照>`（有 `approved-c*` 取最大圈号及最新序号，否则取 `approved-d<d>`）核对累计自治设计改动——不评判技术偏好，只确认未越过固定约束 6 的冻结项、未调序跳过或抹除上一圈 `acceptance.md` 的必达条件与门禁（若越界，本圈里程碑保持 `开放`，经第 8–9 步记录证据并置 `next-step` 为 `复评：...` 后于第 10 步判 `提请复评`）。随后依据 Task 权威要求、设计契约与上一圈「下一步要达成的结果」（主 agent 合法拆合步时，结合设计「步划分」与 `next-step` 取当前子步子集或并入步并集）从原始源码或证据独立建立本步判据，再核对上一圈预期（逐条判命中、未命中或无法判断并写明证据；工作者不满足目的的偏离按未完成处理，独立评审的提请复评）。然后按「验收的范围与局部保留续验」执行首次验收或局部续验；工作者标 `待审` 时执行该里程碑的全部验收命令与契约，只运行一次。失败按概念 8 判断是否阻塞。不考核工作者草稿中的一次性取数命令。
2. 按「探索边界」对照 Task 要求（按经取舍的口径）、设计和代码差异对真实实现做对抗性审查。语义按 Task 约定范围先从原始证据独立判断，再核对结论标签、理由及共用处置对各对象的适用条件。区分声明、预置与实际生效的行为。错误依 Task 处置，确定性约束另验。以具体输入发现确定性行为漏检时先交给对应的判定器运行。报告失败或未知的是未完成的工作；静默放过并掩盖了当前树中成员的，是契约定义缺陷（概念 2），写入「下一步要达成的结果」由下一步改定义并重跑人口；静默放过但没有掩盖当前树中任何成员的，记录供下次独立评审参考，不据此退回或单独发起复评（见「探索边界」）。区分真实未完成项与误报，不把证明方法变成目标要求。阻塞性问题附可复现失败、测试输出或明确的代码证据。
3. 按概念 5 区分问题。实现缺陷：建立失败复现，按「缺陷卡片」写卡片并按概念 8 判断是否阻塞，阻塞的使里程碑恢复为 `开放`。验证缺口：修复或有据替换验证方式，立即复验受影响结论，不自动触发结构性修改。
4. 按「同类一次处理」独立核对范围、预期和反例。对每个实现缺陷按「复现与结构性修改」判断根因和复发，结论与复发时的漏检原因写入卡片。结构性原因写入完成条件。
5. 记录进度：自己复跑或重算本圈进度量，`progress append <value>`；需要换量时按「进度量」用 `progress redefine`，在 `retro.md` 写明理由。
6. 更新里程碑：验收通过且没有阻塞的实现缺陷时，`待审` 标为 `已完成`，`milestones` 加一，退休的风险标 `已退休` 并更新 `risks`，`current-milestone` 改为下一个未完成里程碑，以其进度量的实测初值 `progress redefine`；否则为 `开放`。
7. 判提案与下一步：对照预期核对结果、近期有效成果与实际投入，以证据接受或否决工作者的下一步。出现「何时复评」所列情形时提请复评。接受时写明下一步（属于哪个里程碑、哪一步）、下一圈可二元判定的预期（一到三条）与预计投入。
8. 覆盖写入 `docs/prism-same-editor-ime-cancel-and-split-collapse-focus/prism-same-editor-ime-cancel-and-split-collapse-focus-acceptance.md`（当前处于拆分出的前序子步时，无论本圈判 `接受` 还是 `不接受`，均须在其中保留或结转归属后续子步的未执行完成条件、契约修补项与门禁），保留四个常设段落：**未闭合缺陷**（卡片摘要、阻塞判断与当前失败证据；逐项语义裁定步同时标明**已核验锁定保留的条目范围**，供局部返工与局部续验遵守）、**根因与范围**（逃逸证明、逃逸类别、定向同类核查范围、复现判断与阻塞判断的依据）、**下一步要达成的结果**（只写要成立的不变量、输入范围、判定标准、完成条件，以及下一圈的预期与预计投入；不写实现方案）、**门禁**（当前应红、完成应绿、不得退化的命令）；末尾保留工作者提案段供下一圈覆盖。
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
