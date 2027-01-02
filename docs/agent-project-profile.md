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

1. **格式、接口、文档与三后端同构门禁（`scripts/ci.sh`）**：检查 `moon fmt --check ./src README.mbt.md src/guide.mbt.md`、`.mbti` 零漂移与未跟踪生成物、[文档与公开接口门禁](../scripts/check-docs.sh)（覆盖 `docs=5` 含 `src/guide.mbt.md`，同时校验 Markdown 相对链接、HTML `href`/`src` 及仓库规范 GitHub/raw URL 本地磁盘路径映射；0 坏链、0 硬编码私有路径、0 骨架残留、根包极简与 `src/app/` 零内部桩泄漏）；全 **11** 包通过 `native` 类型检查与测试（`393/393`），**10** 个同构包与 `README.mbt.md` / `src/guide.mbt.md` `mbt check` 同时通过 `js`（`387/387`）、`wasm-gc`（`387/387`）检查与测试（`--deny-warn`），包含覆盖渐变/贝塞尔路径/`PushClipPath`/模糊阴影/图像槽位与可见文字浮层的同构三后端 200 轮全图元长稳压力回归（`src/app/endurance_stress_test.mbt`）；末尾校验四个只读上游（`delta`/`layout`/`locus`/`headless`）工作树零污染。
2. **Perceus RC 跨文件回调清理静态审计门禁（`scripts/check-rc-cleanup.sh`）**：已内置于 `scripts/ci.sh` 与 `scripts/verify-clean-clone.sh`（在三平台 GitHub Actions `ci.yml` 全量执行），先运行 `--self-test` 42 项负向/跨文件/死函数/`@delta.Scoped*` 绑定与 `.clear()`/`.shrink_to_fit()` 自检夹具证明判别力（`negative_rejected=30 positive_passed=12`），再按包目录跨文件聚合解析 `src/` 持有闭包或 `@delta.Scoped*` 字段的 `struct`/`enum` 及可达的 `dispose`/`on_cleanup`/`register_*_cleanup` 清理路径（实测 `RC_CLEANUP_PASS files=42 audited_structs=38 closure_enums=2 violations=0 unknown=0`），确保卸载与作用域销毁路径 100% 置空回调防 RC 引用环。
3. **原生门禁分派自测**：[原生门禁](../scripts/check-native-hosts.sh)在检测到 native 专用包、`src/ffi`、`src/*_native`、`platforms/{shared,macos,windows}` 或 `.c`、`.h`、`.m`、`.mm`、`.cpp`、`.swift` 文件时，强制要求非空的 [原生宿主测试脚本](../scripts/test-native-hosts.sh)并执行一次，失败码原样上抛（由 `bash scripts/test-native-host-gate.sh` 自测分派与错误传播）。
4. **单一发布归档、可移植 C11 ABI 往返与外部多包消费验证（`PRISM_C11=required`）**：通过 `moon build --target native --release --output-json ./src/spine_native` 生成单一归档并由 [`scripts/audit-native-symbols.mjs`](../scripts/audit-native-symbols.mjs) 校验恰好 1 个 `moonbit_init` 定义与全部 **59** 个 `#export_name` 导出符号（含 `prism_window_create_app`、`prism_window_create_app_with_platform`、`prism_window_create_with_token`、`prism_window_create_app_with_token`、`prism_window_dispatch_event_only_wire`、Run-Once 首帧两阶段生命周期排空与生命周期 ABI v3、单调时钟/定时器/`last_key_handled`、初始窗口配置与 `"PRMI"`/`"PRMS"` 桥接）；在 macOS 与 Linux 用 `-std=c11 -Wall -Wextra -Werror`（Windows 用 MSVC `-std:c11 -W4 -WX`）编译链接（含 `platforms/shared/prism_image_pool.c` 与 `prism_native_slot_tree.c`）并运行全量往返（`55` 项）与 **250 轮全图元跨子系统 OS RSS 稳态长稳回归**，并通过 [`scripts/test-external-app.sh`](../scripts/test-external-app.sh) 在仓库外临时目录验证无需声明 `fluxionlab/headless` 的外部多包消费者打包（含 macOS `scripts/build-macos-host-lib.sh` 静态库缓存与 `build-macos-app.sh --extra-cxxflags` 隔离）与端到端执行。
5. **双端真实原生宿主、独立交互 Demo 烟测与干净克隆端到端复现（`PRISM_MACOS=required` / `PRISM_WINDOWS=required`）**：
   - **macOS（本机与 `macos-latest`）**：以 `-fobjc-arc -Wall -Wextra -Werror` 编译运行双模式（屏幕可见 VSync 交换链交互 + 离屏）AppKit + CoreText + ImageIO + Metal/CoreGraphics 真实宿主测试（`126` 项，含全 17 类原语与旗舰工作台像素回读/交互、侧键 `BACK`/`FORWARD`/`MIDDLE` 映射回归、单调时钟 500ms Tooltip 与外部根/窗口配置透传、Run-Once 首帧两阶段生命周期排空、多窗口 `spawn_token`/`RaiseWindow`、只读编辑器协同、四维 `is_busy` 与析构安全 `schedule_external_drain`、原生槽正向聚焦/去重 `try_handle_key_equivalent`/三明治双 `NSTrackingArea` `mouseMoved:` 去重/未遮挡 `ExternalView` 光标保护与浮层光标接管、`BT.601`/`BT.709` 硬件视频像素回读、**200 轮全图元与视频全栈长稳压测**、`CFGetRetainCount` 零异常检查、`cg_image_live=0`/`image_live=0`/`video_*_live=0` 与 `mach_task_basic_info` RSS 稳态断言），并链接校验独立 `prism_demo_app`（恰好 1 个 `moonbit_init`）完成 `AUTO/Metal` 与 `CG-fallback Dark` 双烟测，以及外部多包 `.app` 打包、嵌入式静态库无头 CLI 与真窗零泄漏集成验证。
   - **Windows（`windows-latest`）**：在 MSVC 环境下以 `-std:c++17 -W4 -WX` 编译运行双模式（屏幕可见 VSync DXGI/WIC + 离屏）Win32 + DirectWrite + WIC + Direct2D/D3D11（无独显 CI 自动启用 WARP 光栅化并执行 `ClearState()+Flush()` 延迟销毁排空）+ Run-Once 首帧两阶段生命周期排空（含 `SetWindowTitle`/`CloseWindow`）与 ABI v3 + `read_only`/非编辑焦点 `HIMC` 动态解绑（`ImmAssociateContextEx`）+ IMM32 + UIAutomation + `HMENU`/`HACCEL` + COM `IDropTarget` 真实宿主测试（`91` 项，含真实 `SendMessageW` 多击追踪、首帧 HiDPI 自动探测、`AltGr` 快捷键消费抑制 `WM_CHAR`、CSS 等比圆角胶囊盒像素回读、全 17 类原语与旗舰工作台像素回读/交互、**200 轮全图元全栈长稳压测**、DirectWrite/COM/画刷/图像/交换链终态 100% 归零与 `GetProcessMemoryInfo` `PrivateUsage` 稳态平台断言），并完成独立 `prism_demo_app.exe` 双烟测与外部多包 `.exe` 打包真窗集成验证；非 Windows 开发机本机执行共享 C11 往返与 Windows 宿主源码语法/协议/边界静态校验（`WINDOWS_STATIC_OK`），合入主分支前通过 GitHub Actions 三平台 CI 实测；任何 `required` 平台缺工具、缺产物或零测试均须失败。
   - **独立干净克隆端到端核验**：[干净克隆验证脚本](../scripts/verify-clean-clone.sh)在独立临时克隆上零手工修补完成四上游 `ensure-deps.sh`、`check-docs.sh`、`check-rc-cleanup.sh --self-test`、`check-rc-cleanup.sh`、`ci.sh`（含 `test-external-app.sh`）、以 `.mount()` 零 `ignore(...)` 风格替换 `src/spine_native/app_entry.mbt` 自定义业务根、`moon build --target native --release` 符号表全量核验（`moonbit_init=1`、`59/59` 导出符号）、显式链接 `prism_image_pool.c` 与 `prism_native_slot_tree.c` 的 C11 往返、本机 macOS 真实启动/点击/像素回读严格零泄漏关闭以及四只读上游工作树零污染复核。
