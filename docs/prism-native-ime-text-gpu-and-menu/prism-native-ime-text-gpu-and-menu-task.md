<!-- generated-by: orchestrated-task | template-sha256: e585c1c01309 | generated-at: 2026-12-17 -->
# prism 项目画像

## 1. 项目定位

`fluxionlab/prism` 是 FluxionLab 的 L3 Desktop 项目（macOS 与 Windows），目标是把 MoonBit 应用逻辑 AOT 编译为原生代码，以 `@layout.LayoutEngine`、`@locus.SceneGraph` 与 `@locus.PointerRouter` 统一驱动保留模式 2D GPU 场景图渲染桌面高密度界面，并深度接入双端原生窗口、字体塑形、输入法、菜单、剪贴板与无障碍外壳。

**当前已落地 Phase 2 全栈桌面实现、双模式原生交互外壳与三平台 CI 验收闭环。** 全仓共 11 个 MoonBit 包（10 个三后端同构包 + 1 个原生导出包）与 3 个平台目录：[根包公开接口](../src/pkg.generated.mbti)保持极简同构门面（仅导出 `version()`），与 [`README.mbt.md`](../README.mbt.md) 一起在 `native`、`js`、`wasm-gc` 三后端验证；[同构应用门面](../src/app/pkg.generated.mbti)（含 13 项 `.mount()` 零 `ignore(...)` 视图构建器与旗舰工作台 `workspace_app_root`）与 8 个同构核心子包（`seam`、`wire`、`focus`、`editor`、`virtual`、`widgets`、`a11y`、`shell`）覆盖 `@layout -> @locus` 统一补丁交接、响应式协调、多窗口与焦点/快捷键、带横/纵内部滚动与多击选词/选行及 ZWJ 字素簇的自绘文本编辑、100,000 行窗口化表格/列表/树、分栏/滚动与带 `@layout` 真实文字及模糊阴影的右键菜单/悬停提示浮层、无障碍树增量同步、原生菜单与拖放以及内存测试宿主 `VirtualHost`；[原生导出包](../src/spine_native/pkg.generated.mbti)以单一 `foreign_library` 归档（33 个 `#export_name` 符号）与可替换业务入口 [`app_entry.mbt`](../src/spine_native/app_entry.mbt)（默认挂载 `workspace_app_root` 并驱动独立 `prism_demo_app`）暴露可移植 C11 ABI；`platforms/{shared,macos,windows}/` 落地共享 C11 无损 17 类 `@locus` 协议解码器、四方字形池与 `prism_image_pool` 图像池，以及 macOS（AppKit + CoreText + 双模式屏幕可见 VSync `CAMetalLayer`/CoreGraphics 持久背板 + `NSTextInputClient` + `NSMenu` + `NSAccessibility` + `NSDraggingDestination` + 独立 [`prism_demo_app.m`](../platforms/macos/prism_demo_app.m)）、Windows（Win32 DPI v2 + DirectWrite + 双模式屏幕可见 VSync DXGI/Direct2D/D3D11 WARP + IMM32 + `HMENU`/`HACCEL` + COM `IDropTarget` + `UIAutomation` + 独立 [`prism_demo_app.cpp`](../platforms/windows/prism_demo_app.cpp)）双端原生宿主与四层 200/250 轮全图元长稳压力套件。[烟测](../src/prism_test.mbt)与[跨仓回归](../src/upstream_contract_test.mbt)持续守卫 L0–L2 接缝不变量。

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
| `src/seam/` | `@layout -> @locus` 唯一权威补丁交接层（`apply_layout_patches`、`hide_scene_node_and_clear_text`、`layout_shaped_text_to_locus`），供 `editor`/`virtual`/`widgets`/`app` 共享。纯同构 |
| `src/wire/` | 8 字节对齐小端二进制协议编解码（`HostEvent`、`FrameCommit`、`A11yUpdate`、`MenuUpdate`、64 位代数 `WindowHandle`）。纯同构，不得引入平台 FFI |
| `src/focus/` | 窗口级 `FocusRing`、模态/菜单 `FocusTrap`、按平台惯例（macOS `Cmd` / Windows `Ctrl`）匹配的快捷键路由。纯同构 |
| `src/editor/` | 自绘文本编辑器状态机与视图（横向/纵向内部滚动、双击选词/三击选行、ZWJ 扩展字素簇、UTF-16 选区、闪烁光标、撤销/重做、剪贴板、IME 组合态保护）。纯同构 |
| `src/virtual/` | 有界挂载变高 `VirtualList`、多列 `VirtualTable`（实测 100,000 行）与可折叠 `VirtualTree`。纯同构 |
| `src/widgets/` | 可拖拽 `SplitPane`、平滑 `ScrollView`、`OverlayLayer`、带 `@layout` 真实可见文字与柔和模糊阴影的 `ContextMenu` / `Tooltip` 与 `CursorRegistry`。纯同构 |
| `src/a11y/` | 增量无障碍语义树、世界坐标同步与屏幕阅读器动作路由。纯同构 |
| `src/shell/` | 声明式原生 `MenuBar` 差异同步与裁剪/滚动感知 `DropRouter`（跨平台路径规范化）。纯同构 |
| `src/app/` | 公开应用门面（`DesktopApp`、`WindowConfig`、`ViewCtx` 与全部 13 项 `.mount()` 零 `ignore(...)` 正交构建器）、旗舰全图元工作台 `workspace_app_root`、多窗口 `DesktopRuntime`、`AppSession` 及确定性内存测试宿主 `VirtualHost` / `MultiWindowVirtualHost`。不得向业务层泄漏内部测试桩或协议字节偏移 |
| `src/spine_native/` | Native C-ABI 导出包，声明 `supported_targets = "native"` 和 `pkgtype(kind: "foreign_library")`，导出 33 个 `#export_name` 平面 C 符号（含首帧平台标识构造 `prism_window_create_app_with_platform` 与 VSync 事件合并 `prism_window_dispatch_event_only_wire`），只绑定可移植 ISO C11 函数表桩；通过 [`app_entry.mbt`](../src/spine_native/app_entry.mbt)（默认挂载 `workspace_app_root`）与 `prism_window_create_app` / `PRISM_APP_KIND_CUSTOM` 提供可替换业务根入口；每个可执行程序只链接单一最终导出归档（恰好 1 个 `moonbit_init`） |
| `platforms/` | `shared/` 共享 ISO C11 无损 17 类 `@locus` 协议解码、四方 `ShapedTextId` 资源池、`prism_image_pool` RGBA8 图像池、无障碍/菜单镜像与 `#borrow`/`#owned` 桥接层；`macos/` 与 `windows/` 双模式（屏幕可见 VSync 交换链交互窗口 + 离屏自动化）原生宿主工程（AppKit、CoreText、Metal/CoreGraphics、Win32、DirectWrite、Direct2D/D3D11 WARP、IMM32、无障碍、原生菜单、拖放及独立 `prism_demo_app` 留在此层） |

## 5. 编码与修改原则

1. 从增量补丁、状态机、双矩阵坐标或引用账本定位残影、错位、闪烁、输入法断词与卸载残留；只在表面丢失或拒帧等明确恢复路径中重建宿主映射或全量重绘。
2. 顶层项以 `///|` 分隔，公开函数写明完整类型。集合索引、计数与 UTF-16 代码单元偏移用 `Int32`，逻辑像素几何用 `Double`（左上角原点，`+X` 向右、`+Y` 向下）。共享塑形句柄限定在 `1..2147483647`。带 `Eq` 的类型禁存 `NaN`。
3. 代码改动后运行 `bash scripts/update-mbti.sh` 更新并核对本仓 `pkg.generated.mbti` 纳入 Git；严禁手改 `.mbti` 或无包路径裸跑 `moon info`。
4. `.deps/delta`、`.deps/layout`、`.deps/locus` 严格只读，严禁修改仓库外文件。

## 6. 调研入口

先读 [AGENTS.md](../AGENTS.md) 和 [桌面架构指南](desktop-architecture-overview.md)。通过 `bash scripts/ensure-deps.sh` 准备工作区后，核对三个上游各自的 `src/**/pkg.generated.mbti` 及 `.deps/layout/docs/l2-architecture-and-seam-contract.md`，记录实际提交 SHA 与工具链版本。

## 7. 测试与分级验收门禁

每步与每个里程碑结束前运行 `bash scripts/ci.sh`（内置 `scripts/check-docs.sh`、`scripts/check-rc-cleanup.sh --self-test` 与 `scripts/check-rc-cleanup.sh`）以及发布验证 `bash scripts/verify-clean-clone.sh`，所有适用门禁须零警告通过。

1. **格式、接口、文档与三后端同构门禁（`scripts/ci.sh`）**：检查 `moon fmt --check ./src README.mbt.md`、`.mbti` 零漂移与未跟踪生成物、[文档与公开接口门禁](../scripts/check-docs.sh)（0 坏链、0 硬编码私有路径、0 骨架残留、根包极简与 `src/app/` 零内部桩泄漏）；全 **11** 包通过 `native` 类型检查与测试（`192/192`），**10** 个同构包与 `README.mbt.md` `mbt check` 同时通过 `js`（`189/189`）、`wasm-gc`（`189/189`）检查与测试（`--deny-warn`），包含覆盖渐变/贝塞尔路径/`PushClipPath`/模糊阴影/图像槽位与可见文字浮层的同构三后端 200 轮全图元长稳压力回归（`src/app/endurance_stress_test.mbt`）；末尾校验三个只读上游工作树零污染。
2. **Perceus RC 跨文件回调清理静态审计门禁（`scripts/check-rc-cleanup.sh`）**：已内置于 `scripts/ci.sh` 与 `scripts/verify-clean-clone.sh`（在三平台 GitHub Actions `ci.yml` 全量执行），先运行 `--self-test` 负向/跨文件/死函数自检夹具证明判别力，再按包目录跨文件聚合解析 `src/` 持有闭包字段的 `struct`/`enum` 及可达的 `dispose`/`on_cleanup`/`register_*_cleanup` 清理路径（实测 `RC_CLEANUP_PASS files=38 audited_structs=25 closure_enums=2 violations=0 unknown=0`），确保卸载与作用域销毁路径 100% 置空回调防 RC 引用环。
3. **原生门禁分派自测**：[原生门禁](../scripts/check-native-hosts.sh)在检测到 native 专用包、`src/ffi`、`src/*_native`、`platforms/{shared,macos,windows}` 或 `.c`、`.h`、`.m`、`.mm`、`.cpp`、`.swift` 文件时，强制要求非空的 [原生宿主测试脚本](../scripts/test-native-hosts.sh)并执行一次，失败码原样上抛（由 `bash scripts/test-native-host-gate.sh` 自测分派与错误传播）。
4. **单一发布归档与可移植 C11 ABI 往返（`PRISM_C11=required`）**：通过 `moon build --target native --release --output-json ./src/spine_native` 生成单一归档并校验恰好 1 个 `moonbit_init` 定义与全部 **33** 个 `#export_name` 导出符号（含 `prism_window_create_app`、`prism_window_create_app_with_platform`、`prism_window_dispatch_event_only_wire`）；在 macOS 与 Linux 用 `-std=c11 -Wall -Wextra -Werror`（Windows 用 MSVC `-std:c11 -W4 -WX`）编译链接（含 `platforms/shared/prism_image_pool.c`）并运行 **33 项**事件、首帧平台标识、全 17 类原语解码、图像池、同步测量、帧提交、拒帧恢复、销毁释放与 **250 轮全图元跨子系统 OS RSS 稳态长稳回归**。
5. **双端真实原生宿主、独立交互 Demo 烟测与干净克隆端到端复现（`PRISM_MACOS=required` / `PRISM_WINDOWS=required`）**：
   - **macOS（本机与 `macos-latest`）**：以 `-fobjc-arc -Wall -Wextra -Werror` 编译运行 **60 项**双模式（屏幕可见 VSync 交换链交互 + 离屏）AppKit + CoreText + Metal/CoreGraphics 真实宿主测试（含全 17 类原语与旗舰工作台像素回读/交互、侧键 `BACK`/`FORWARD`/`MIDDLE` 映射回归、**200 轮全图元全栈长稳压测**、`CFGetRetainCount` 零异常检查、`cg_image_live=0`/`image_live=0` 与 `mach_task_basic_info` RSS 稳态断言），并链接校验独立 `prism_demo_app`（恰好 1 个 `moonbit_init`）完成 `AUTO/Metal` 与 `CG-fallback Dark` 双烟测。
   - **Windows（`windows-latest`）**：在 MSVC 环境下以 `-std:c++17 -W4 -WX` 编译运行 **68 项**双模式（屏幕可见 VSync DXGI/WIC + 离屏）Win32 + DirectWrite + Direct2D/D3D11（无独显 CI 自动启用 WARP 光栅化并执行 `ClearState()+Flush()` 延迟销毁排空）+ IMM32 + UIAutomation + `HMENU`/`HACCEL` + COM `IDropTarget` 真实宿主测试（含真实 `SendMessageW` 多击追踪、首帧 HiDPI 自动探测、CSS 等比圆角胶囊盒像素回读、全 17 类原语与旗舰工作台像素回读/交互、**200 轮全图元全栈长稳压测**、DirectWrite/COM/画刷/图像/交换链终态 100% 归零与 `GetProcessMemoryInfo` `PrivateUsage` 稳态平台断言），并完成独立 `prism_demo_app.exe` 的 `AUTO/DXGI` 与 `WIC/GDI Dark` 双烟测；非 Windows 开发机本机执行共享 C11 往返与 Windows 宿主源码语法/协议/边界静态校验（`WINDOWS_STATIC_OK`），合入主分支前通过 GitHub Actions 三平台 CI 实测（Phase 2 实测参考：Run `49788769892` @ `d91211c6803f77d938c3166160a48426bc738528`，`release` 归档，`1000×600` 工作台 + `400×300@2x` 副窗 + `1.0x↔2.0x↔1.25x` DPI + 周期 `3840×2160@1x` 4K 采样，离屏长稳与 `1024×680` VSync 交互烟测三平台全绿）；任何 `required` 平台缺工具、缺产物或零测试均须失败。
   - **独立干净克隆端到端核验**：[干净克隆验证脚本](../scripts/verify-clean-clone.sh)在独立临时克隆上零手工修补完成 `ensure-deps.sh`、`check-docs.sh`、`check-rc-cleanup.sh --self-test`、`check-rc-cleanup.sh`、`ci.sh`、以 `.mount()` 零 `ignore(...)` 风格替换 `src/spine_native/app_entry.mbt` 自定义业务根、`moon build --target native --release` 符号表全量核验（`moonbit_init=1`、`33/33` 导出符号）、显式链接 `prism_image_pool.c` 的 C11 往返及本机 macOS 真实启动/点击/像素回读与严格零泄漏关闭。

## 共享规范

### 这个任务怎样执行

本任务由一个常驻的**主 agent** 和按需启动的**子 agent** 完成。主 agent 负责立项、派发、回答工作者的问题、执行独立评审与验收者的结论；它不写产品代码，不判定任何成果是否完成，也不审查自己的设计。子 agent 有三种角色，每个子 agent 的上下文与主 agent 和其它子 agent 隔离：

| 角色 | 寿命 | 读什么 | 写什么 | 结论约束谁 |
|---|---|---|---|---|
| 工作者 | 一步（一次工作会话能完成的量），同一步内可被续用 | 本文件、设计文档、验收记录、`next-step` | 代码、检查点提交、`evidence/cycle-<c>/`、验收记录末尾的「工作者提案」 | 无；由验收者判定 |
| 验收者 | 一圈，每圈新起 | 本文件、设计文档、验收记录、最后提交的干净克隆 | 验收记录四个常设段落、进度量、里程碑状态 | 主 agent 与工作者 |
| 独立评审 | 一次调用，每次新起 | 本文件、设计文档、账本、验收记录、运行记录 | 评审账本、设计中受修正的段落、状态头 | 主 agent |

子 agent 之间只通过本文件与下列流程文件交接；主 agent 派发时只传本文件路径、角色名与步或圈的编号，不传自己的预期或结论。子 agent 执行自己的角色段；其它角色段说明别的角色会怎样处理它的产出，可以参考。任务无人值守：用户的决定在生成时写入 Task，终止时交回用户。

本文件分四类内容：**固定约束**任何角色都不放宽；**交接与账目**是角色之间的接口，连同「设计文档要求」「评审条件」与各角色段的步骤，按原文执行；**概念**是判断用的定义，按原文适用；**方法与经验**写目的与做法，另一种做法更能达到同一目的时可以改用，偏离者在运行记录写明目的怎样仍被满足，由下一个独立角色按目的核对。

### 固定约束

1. **核心目标与质量不变。** 核心目标的结果与质量标准（错误定义、应覆盖对象、残余容忍）、标「承重：核心目标 n」的编号要求、用户明确的范围、权限、资源约束与硬预算、项目权威规则，任何角色都不放宽。证明方法、附加完成条件、决定、风险、进度量、估算与圈计划可依据证据修正（独立评审修正方案、证明方法、计划与估算；验收者在本圈换量、确认契约定义缺陷、按概念 4 取舍编号要求的证明方法）。修正不得靠删去应覆盖的对象、放宽残余、扩大信任基或隐藏失败取得通过。
2. **判断不由被判断的角色做。** 评判自己的成果或自己提出的方法时会偏向方便的结论，与能力无关。因此：工作者不判定自己的成果完成；验收者不信任工作者的结论，自己取得进度数字；主 agent 不审查自己的设计、不对自己的计划判停止或再设计，这些判断交独立评审；验收者与独立评审写要达成什么，不替工作者设计实现；提出证明方法的角色先用实验证明它；作出继续判断的角色写下下一圈可二元判定的预期与预计投入，下一个独立角色先核对。
3. **验收与评审的结论对主 agent 有约束力。** 验收者判「不接受」时主 agent 不得放行；独立评审判「停止尝试」「不可实现」「再设计」时主 agent 照办。主 agent 对结论有异议时，只能带新证据再起一次独立评审，不能自行改判。理由：主 agent 是设计与计划的作者，它能绕过判定者时独立判断只剩形式。
4. **未知不冒充通过，失败不被隐藏。** 判定器识别不了的成员判未知并失败；原因未查明的失败在取得基线证据前按阻塞处理（独立评审按「复评与停止」结束调查的历史失败除外）；无法判断是否阻塞时按阻塞处理；受验证错误影响的通过结论须重新验证。
5. **用户的决定不由循环代做。** 价值判断（残余容忍、抽样策略、付费上限、范围判定、降级分支）只来自 Task。未规定的事项依据任务目标、项目原则与证据决定并记录理由。不扩大授权、不提高硬预算，执行会突破硬预算的工作前停止尝试并记录已用量。继续确实需要改变用户目标、质量、授权或硬约束时停止尝试，写明约束、证据与建议交负责人。
6. **主 agent 的权限边界。** 主 agent 可以：写设计与计划、派发与续用子 agent、回答工作者的问题、按独立评审的结论修订设计、记录与报告。主 agent 不可以：写产品代码或测试、代替验收者运行验收并宣布通过、改变验收者或独立评审的结论、在没有独立评审的情况下改变冻结项（决定 `D-n`、验收契约、里程碑划分、`C`、停止）。回答工作者问题时产生的新决定，按「对话边界」登记。
7. **子 agent 的寿命与隔离。** 工作者按步起，一步结束必须有检查点提交；验收者每圈新起；独立评审每次调用新起。同一工作者只在同一步内、因验收不接受而续用。验收者与独立评审不读工作者的对话记录，不读主 agent 的推理，只读文件。同一时刻一个任务目录只有一个子 agent 在写。
8. **派发前状态落盘。** 主 agent 每次派发前用 runner 写好状态头；每个子 agent 把结论写进自己负责的文件，不只放在返回值里。主会话中断后，新的主 agent 读本文件「主 agent」段、状态头与运行记录最后一条即可继续，不依赖旧会话的上下文。
9. **产品结果优先。** 流程文件服务于交付。记录写结论、证据位置与下一步；不为证明没有改动什么而计算哈希、封存清单或复述未变化的状态与计数。
10. **各角色使用本文件**，不自行同步其它版本；用户明确要求迁移时，保存旧任务、状态与证据，记录修订范围，从指定恢复点继续。

### 交接与账目

#### 文件

- 设计文档：`docs/prism-native-ime-text-gpu-and-menu/prism-native-ime-text-gpu-and-menu.md`，开头是状态头。
- 评审账本：`docs/prism-native-ime-text-gpu-and-menu/prism-native-ime-text-gpu-and-menu-review.md`，跨轮追加，不覆盖。
- 验收记录：`docs/prism-native-ime-text-gpu-and-menu/prism-native-ime-text-gpu-and-menu-acceptance.md`，每圈覆盖，保留四个常设段落（见「验收者」）。
- 运行记录：`docs/prism-native-ime-text-gpu-and-menu/retro.md`，每轮追加一条（见「运行记录」）。
- 证据目录：`docs/prism-native-ime-text-gpu-and-menu/evidence/`。runner 写的快照在 `evidence/snapshots/<标签>/`（立项 `design-d<d>`，再入 `design-r<n>`，复评 `review-c<c>`，工作者修订决定 `work-c<c>`）；立项与再设计的实验输出放 `evidence/d<d>/`，每圈的运行输出放 `evidence/cycle-<c>/`。
- 可执行参考：`docs/prism-native-ime-text-gpu-and-menu/reference/`。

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
node prompt/skill/cycle.mjs docs/prism-native-ime-text-gpu-and-menu state set <key> <value>      # 改一个状态头字段
node prompt/skill/cycle.mjs docs/prism-native-ime-text-gpu-and-menu snapshot design-d<d>         # 改写设计前存快照
node prompt/skill/cycle.mjs docs/prism-native-ime-text-gpu-and-menu diff design-d<d-1>           # 上一快照与当前设计的差异
node prompt/skill/cycle.mjs docs/prism-native-ime-text-gpu-and-menu ledger add <id> <blocking|note|out-of-scope> <攻击对象> <后果或内容>
node prompt/skill/cycle.mjs docs/prism-native-ime-text-gpu-and-menu ledger set <id> <open|closed|rebutted|note> [说明]
node prompt/skill/cycle.mjs docs/prism-native-ime-text-gpu-and-menu progress append <value>      # 记录本圈实测值
node prompt/skill/cycle.mjs docs/prism-native-ime-text-gpu-and-menu progress redefine "<量名>(<down|up>)" <value>  # 换量，旧序列保留在 || 之前
node prompt/skill/cycle.mjs docs/prism-native-ime-text-gpu-and-menu cycle advance                # c 加一
```

脚本不可用时，手工完成同样的更新并在 `retro.md` 记一行原因。

- `d` 由独立评审在结论为「需要修订」时增加。首次立项第三次修订仍未通过时以 `协议失败` 交回用户，这是本文件唯一的计数终止。
- `c` 由验收者在一圈结束时增加；运行期复评作出结论也计一圈，再设计不另加。
- `C` 是预计总圈数，由立项给出、独立评审依据实测修正并保留旧值；到达它不触发动作。
- `progress` 记录进度量的实测序列；换量用 `progress redefine`，旧序列保留，不跨口径比较。
- `next-step` 是下一步工作的唯一权威；验收记录的「下一步要达成的结果」是它的展开。

里程碑状态只有：`开放`、`待审`（工作者已取得通过证据，等待验收）、`已完成`（验收者独立复验通过）。

#### 派发与 brief

主 agent 派发子 agent 时，brief 只含四项：本文件的仓库相对路径；角色名（工作者、验收者、独立评审）；步编号或圈编号（独立评审写进入方式：首次立项的评审、运行期复评）；一句「按本文件『<角色>』段执行」。brief 里不写主 agent 对结果的预期、对缺陷的猜测、对验收结论的期望。验收者核对的预期从验收记录读，工作者的任务从 `next-step` 与验收记录读。理由：子 agent 拿到派发者的假设时倾向于把它确认回来。

主 agent 在派发时按「模型放置」为该角色指定模型与强度，记入运行记录。

#### 对话边界

- 工作者可以向主 agent 提问并等待回答；主 agent 依据 Task、设计与项目规则回答。回答只是澄清时，记入运行记录；回答构成新决定时，主 agent 在设计「决定登记」追加 `D-n` 并记录依据；回答会改变冻结项（已有决定、验收契约、里程碑划分、核心目标的确立方式）时，主 agent 不直接回答，先起独立评审，按其结论回答。
- 同一步内工作者的多个问题都触及冻结项时，后续问题可以交给同一次在途的独立评审续答；这属于同一次调用，不另起评审，也不另计圈。理由：该评审已经读过本步的证据，续答的成本远低于新起一次评审。
- 主 agent 可以向同一步内运行中或已结束的工作者追加要求，内容限于验收记录「下一步要达成的结果」与「未闭合缺陷」的转述。
- 验收者与独立评审在运行中不与主 agent 对话，只在执行资源不可用而需要主 agent 处理环境时报告资源阻塞。
- 执行环境不支持提问并等待回答时的降级方式：工作者把问题写进运行记录并结束本步，主 agent 把回答写进 `next-step` 后重新起工作者。

#### 资源等待不结束轮次

本轮必需验证（工作者或验收者按本文件规定要运行的验收命令与契约运行）因测试或运行资源暂不可用而未运行或中断时，子 agent 在当前会话内等待，资源可用后继续；不得因等待结束会话、增加 `d` 或 `c`，或判定任务失败。优先使用项目已有的排队机制。等待工具单次返回或排队命令超时不代表等待结束：检查原进程，仍在排队或运行则继续等待，已退出则重新排队。本任务自己的运行环境停止时，恢复它是本轮工作。上游依赖未发布、权限未批不是资源等待，是风险清单的条目。用户明确停止或宿主强制中断时，在 `retro.md` 保存当前轮、已完成工作、等待资源、进程与待执行命令；恢复后核对状态并继续同一轮。等待受用户硬预算约束，耗尽时按概念 7 停止尝试。

#### 运行记录

每轮在 `retro.md` 追加一条，只写：轮次与角色；使用的模型与强度；结论；对上一轮预期的逐条核对（命中、未命中或无法判断，及证据位置）；本轮写下的预期与预计投入；偏离某项做法时目的怎样仍被满足；证据位置；本轮用量（执行环境报告的 token 或费用；没有时写「无」）；活动墙钟；下一步。主 agent 回答工作者的问题也记一条（问题、回答、是否构成决定）。不复述未改变的状态、计数与历史。

验收者在本轮记录里为新增、复发或关闭的同类缺陷各留一行，供跨里程碑、跨任务检索。用 `缺陷 | 规则出处 | 机制·模块 | 漏掉的条件 | 卡号及结论 | 证据或修复提交`。同组可合并，已有项目台账时只留检索键和链接。

任务终止时主 agent 补充总结，只记可核对事实：终止状态与原因；立项轮数、圈数与各里程碑最终状态；预期核对的命中情况；账本中阻塞问题、注意事项、驳回与转换为风险的数量；再入次数与原因；实现缺陷与验证缺口数、逃逸类别分布、各「机制·模块」与完成的结构性修改；进度量完整序列；主干既有缺陷及登记；对编号要求的全部取舍、理由与证据位置；各角色的用量合计与实测单位成本（每步工作者墙钟、每圈验收墙钟、复评次数与圈数之比，供下一个任务估算引用）；人工介入次数；对协议的改进建议（最多三项，附证据）。

#### 缺陷卡片

每个实现缺陷在验收记录中写一张卡片：现象、证据、根因机制（取词表）与模块（项目的规范模块根，副本跨模块时写「跨模块」）、能否在任务基线上复现、逃逸证明、逃逸类别、同类普查、补救、阻塞判断与依据；保留当前里程碑的全部卡片。项目画像有「缺陷复盘协议」时用画像的词表与工具。逃逸证明：在修复前的代码上运行工作者声称通过的验收命令与最近的既有测试，记录是未执行、看不到失败、失败被忽略，还是没有相关测试。逃逸类别与补救：

- **A 验证体系缺陷**（验证未执行、被跳过、看不到失败，替身或夹具与真实实现不一致，判定器定义缺部分）：修复验证机制本身，不只增加一个用例。
- **B 用例不足**（机制正常，缺维度或实例）：以判定器列出全部同类实例，扩展模型、参考函数或输入生成器。
- **C 其他**（设计未定义该行为、缺陷在第三方或框架）：写明需要的再入或上游修复。

默认机制词表：

| 机制 | 含义 |
|---|---|
| 多副本漂移 | 同一事实或规则在两处以上实现或读取，副本之间出现差异 |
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

1. **主张的三种性质。** **决定**（方案、事实归属、顺序、接口、取舍）靠论证加同一轮的最小验证实验确立，实验运行真实代码路径，手工转写源码逻辑的模型不算；**全称性质**（全部、每个、任一）靠契约中的判定器在真实人口上运行确立；**语义性质**（只能靠判断的类别）靠 Task 声明的固定人口、抽样策略与通过标准确立。每种用足够的最便宜证据。
2. **判定器。** 三部分：**人口**从结构性权威派生（类型、符号引用、注册表、生成物、文件全集、语法树节点种类全集），在契约中命名，不以本任务改动的文件为人口；**归类带未知分支**，不能识别或需要判断而未判断的成员判未知并失败；**信任基**写明接受而不证明的前提，只允许平台有文档的语义和仓库中已在运行的门禁。手写清单、选定模式检索、选定探针与阅读审阅都不是判定器。缺三部分之一是契约定义缺陷，修正是补全定义并重跑人口，不是补列成员或写法。固定的是应覆盖对象的定义与权威来源，不是某次枚举的行号。
3. **返工检验。** 主张在实现期被证伪会导致重做已完成里程碑、改变方案或跨里程碑接口、执行或撤销不可逆操作、或突破用户明确的硬约束时，才必须在立项期关闭；其余由所在里程碑的验收发现。立项期答不了的量写成风险：该量、依赖它的决定、每种结果预先决定的分支，排进最早的里程碑。
4. **核心目标与编号要求。** 核心目标是任务存在的理由，任一条不成立即任务失败。编号要求描述范围与验收约束；其中的结果、质量与明确约束按固定约束 1 处理，证明方法与附加要求可依据证据取舍：验收者可在本圈取舍并写入验收记录，影响整体方案、验收方法或工作组织的交独立评审，由独立评审把取舍后的口径、理由与证据位置写入设计中该要求下；非核心要求不可达时按 Task 的降级分支。
5. **实现缺陷与验证缺口。** 实现缺陷：要求交付的产品能力或对象不符合设计中有效的要求或 Task。验证缺口：验收方法、辅助检查器、可执行参考或证据不足以支持结论；它们本身是 Task 要求交付的对象时，其错误是实现缺陷。两者补救不同。
6. **阻塞问题**（独立评审审设计时用）。须同时写明攻击的对象（某条 `D-n`、某份契约的字段、某条 `R-n`、某条编号要求的确立方式、某个里程碑的划分或顺序）和后果（返工检验的四种返工之一；某条核心目标不可达；与 Task 明文约束或项目权威规则冲突；或关键技术主张没有验证或验证不真实）。缺一项的是注意事项，记入账本（`note`），不阻塞，不写入设计。已写明理由的取舍与范围判定只凭新证据重开。
7. **继续、停止尝试、不可实现与协议失败。** 继续：存在有依据、值得执行的下一步。停止尝试：找不到这样的下一步，或硬预算已耗尽；不等于不可实现。不可实现：有目标层面的证据证明某条核心目标在明确约束下不可达；实现失败、估算被超过、进度量不动、再入多次都不够。协议失败：首次立项修订三次仍未通过，交回用户澄清任务定义。
8. **阻塞的缺陷。** 验收者对每个缺陷与失败判断是否阻塞当前里程碑，在卡片写明依据。**阻塞（范围内）**，满足任一项：使核心目标、Task 编号要求（按经取舍的口径）或当前里程碑某条结果不成立，或所在内容正是它们要求创建、修改或修复的对象；由本任务的改动造成；位于本任务为当前里程碑新建或修改的产品内容中。**不阻塞（范围外）**：写出核对过的要求句子与不符的理由，按项目画像的缺陷复盘协议登记（缺陷条目、仍失败检查的 owner 与期限、后续 issue），不成为完成条件。**分配**：阻塞的缺陷默认是当前里程碑的完成条件，结果依赖它或独立评审确认时可分配给后续里程碑或独立 issue；已完成的里程碑不重新打开。**原因未定位的失败**：在不含本任务改动的基线检出上以同一机器与配置执行同一检查，出现一次即判不阻塞并登记；达到分支上的次数仍不出现或尚无基线结果时按阻塞处理。代码阅读、`git blame` 与单独重跑通过都不是基线运行或环境证据；只在负载或特定交错下出现的竞态是代码缺陷。

### 方法与经验

每条写目的与做法；另一种做法更能达到同一目的时可以改用，在运行记录写明目的怎样仍被满足。

**最小验证实验。** 目的：判断要能被下一个角色复核，关键技术主张错了会在实现期返工。做法：判断优先用源码、现有测试、实际命令或实验；属于立项期义务的主张由写入它的角色同一轮用实验证明并引用输出，无法执行时不写入设计。

**引入或改写证明方法时，先证明它能拒绝要拒绝的失败。** 目的：判定器能拒绝失败，它的通过才有意义；提出方法的角色最难看出自己方法的漏洞。做法：写进设计前在真实代码路径上运行，负例优先用历史缺陷卡片，在每一条通过路径上各试一次；核心目标本身陈述判别力时做全量资格化，变异算子集从权威来源派生；其它契约做一次正向与一次负向对照。

**全称主张的确立时机。** 目的：立项不必建完判定器，但要证明它能在真实人口上运行并知道成本。做法：立项期只要求定义与一次真实切片上的计数和单位成本，归零是实现期的工作；违反会阻塞的全称编号要求同样写明确立方式。

**竖切。** 目的：尽早在真实路径上取得计数，暴露不能渐进完成的主张。做法：每个里程碑是可运行、可验收的系统状态；第一个里程碑消除最高的风险，在一个真实切片上端到端跑通；先竖切再扩人口，不接受先横向建完一层的计划。

**立项经验 · 业务规则。** 对 PRD、用户需求或项目自行定义的业务规则，考虑遗漏、冲突及规则组合未定义会造成多大返工。风险重大时，优先安排独立里程碑，用真实业务路径验证规则的一致性、完备性与可实现性。按「探索边界」限定范围，检查各项必达行为能否从现有规则确定预期、能否同时满足。已有权威规范充分定义的行为无需重复分析。具体方法由 agent 自选。

**步的大小。** 目的：工作者的上下文和一次会话的可靠长度有限，一步太大会在中途丢失工作或退化。做法：每步以一次工作会话能完成为限（项目画像另有说明时按画像），写明可二元判定的完成条件；每步结束有检查点提交；一个里程碑由若干步组成，步在验收记录「下一步要达成的结果」中列出。一步的预期返工成本低于一次验收的固定成本（建干净环境与运行测试道的时间）时，与相邻的步合并，不单独验收；拆步的理由是一步失败时的返工代价，不是便于逐项核对。

**同类一次处理。** 为避免逐个补例，首次发现缺陷就回到被违反的规则。按规则和机制检索可用的本项目各任务 `retro.md`、缺陷卡片或已有台账，复用相关证据。相同标签只是线索。由权威规格确定预期，由契约和实际系统找出适用入口、角色、状态、数据副本及事件顺序。用判定器列全范围内同类，检查哪些条件会改变结果或副作用。说明排除不可达组合、合并等价条件的依据。还要检查规范要求拒绝的输入。历史检索不能代替普查。

**探索边界。** 先在现有契约或「下一步要达成的结果」中明确规则依据、适用范围、可观察结果和停止条件。按需用决策表、状态转移或有界交错找反例。覆盖约定对象和必要边界、通过独立对照且无未决阻塞项后，结束该项探索。有界测试的结论仅限其覆盖范围，不能替代全称契约或降低既定门槛。

可以自由提出假设。把新场景列为缺陷时，给出现行要求出处、可达路径或规范要求支持的行为、预期与实际差异及证据，按概念 5、8 判定。缺失的必需入口、未归类的范围内成员、明确矛盾的要求和能推翻已有结论的新证据都要处理。即使基线同样失败，已经证实违反本任务必达要求的结果仍不能放行。单凭想象的新业务前提、未来功能、无判别力的等价变体不增加完成条件，也不单独触发复评或新一圈。区分待裁定的需求与已证实的缺陷，确实影响必达结果的歧义按固定约束 5 处理。

**单一陈述与可执行参考。** 目的：一个事实写在两处就会分歧；文字写的精确规则会成为下一轮的攻击对象。做法：设计只陈述当前结论，每个决定、事实或规则只在一处；过程写入 `retro.md`，实验输出放 `evidence/`；精确行为（分类、取值表、逐条规则）交给 `reference/` 下的可执行参考作为唯一权威。

**设计范围与转换为风险。** 目的：立项既不因范围扩大而无法通过，也不搁置解决不了的问题。做法：范围以 Task 的编号要求和明文约束为界；新对象只在缺少它会使某条要求的验收条件不能达成时纳入；范围外发现记入账本（`out-of-scope`）并按概念 8 登记；分析解决不了的阻塞问题转为写明里程碑、分支与触发条件的风险后闭合，属于立项期义务的不得转换。

**进度量。** 目的：让当前里程碑剩余的工作可见；它不是目标，涨落不触发动作。做法：选随剩余工作变化的量，判定器建成后以首次计数换量；量反映不了的完成条件在里程碑下逐条列出、验收逐圈核对；它们占剩余工作的主要部分，或量已到终点仍有工作时，换量。不以重算口径制造进度。

**估算。** 目的：给判断进展一个参照。做法：以一圈实际处理的成员数与测得的单位成本估算，写明假设与下一次核对点；单位成本优先取项目画像或本项目上一个任务终止总结中的实测值（每步工作者墙钟、每圈验收墙钟、复评频率），没有实测值时写明是假设；估算被实测推翻时由独立评审修正方法或计划，不以旧估算为理由删减要求。复评时读设计中历次的 `C` 与里程碑预计结束圈、验收记录中缺陷卡片的「机制·模块」、进度量换量的次数：预计结束圈反复后移而剩余圈数不减少、同一机制累计多张缺陷卡片、同一里程碑内多次换量，都说明完成条件与推进方式需要重新审视。这些是供判断的信息，不是触发动作的条件。

**可核对的预期。** 目的：检验上一次判断是否可靠。做法：作出继续判断的角色写一到三条可二元判定的预期与预计投入，下一个独立角色先逐条判命中、未命中或无法判断；读历次核对时，把推进剩余工作的预期与门禁类预期分开看；用时低于预计而主要预期未命中，不算投入预计准确。

**交给验收前先自查。** 为尽早发现漏检，每次交验前用权威来源派生的独立输入或历史反例检验本步。预期取自规则、独立参考或应保持的关系。两个路径给出相同结果也可能同错。对修复用同一回归用例证明修复前在目标断言失败、修复后通过，沿用有效证据。验证判定器时让已知错误产生预期失败，还原后通过。编译或夹具错误不算命中。发现的范围内缺陷本步处理。

**每一步交出一个能被判断的成果。** 目的：验收和复评只能判断已经做出来的东西。做法：完成「下一步要达成的结果」再结束；提前结束时写明具体阻塞及其证据；用时低于预计、写给验收者的复评条件都不是结束的理由。卡住时先向主 agent 提问，不自行猜测或停下。

**验收的范围。** 目的：完整核验是每圈最大的固定成本，重复运行不增加信息。做法：验收者复验受本圈改动影响的验收命令与判定器，以及可能受影响的已完成里程碑，其余按风险抽查；本步没有改动可执行代码（只改文档、登记、清单）时，不建干净环境、不运行测试道，只核对受影响的契约与记录；工作者标 `待审` 时执行该里程碑的全部验收命令与契约；同一圈完整核验只运行一次，失败后修复再跑的是下一圈的工作。工作者在检查点也只运行受影响的道，完整命令集只在准备标 `待审` 时运行一次。

**复现与结构性修改。** 为避免在不同位置重复修补，首次发现就检查有无多处独立推导、写者冲突、缺失的状态或权威来源。验收者核对当前里程碑「机制·模块」相同的全部卡片及跨模块、跨里程碑、跨任务的相关证据，按被违反的规则和实际因果关系确认复发。复发时说明上次普查为何漏掉、这次如何修正覆盖或判定方法。无需重开历史里程碑。

原因在结构上时，把消除该机制列入当前里程碑完成条件。对重复推导要求单一权威、写者与推导位置。用判定器机检相应结构性质，不能只识别已见写法。验收者从权威来源独立派生工作者未列的变体，确认恢复错误路径会失败。按「探索边界」收口，未掩盖当前成员的假想写法按验收者第 2 步处理。

#### 复评与停止

目的：进展停滞时由独立角色回到用户目标，判断推进方式出了什么问题、怎样继续最有价值。

**何时复评。** 进展明显低于预期、上一圈预期未兑现且原因不在下一步可修复的局部、反复返工、方案被证伪、进度量失真或已到终点仍有范围内义务、同类失败反复出现、估算不再可信、主 agent 想改变冻结项或判停止时，起独立评审。仍有未完成项、局部计数改善或没有新缺陷本身不足以支持继续。

**怎样复评。** 依据整个任务的实际执行、成果、失败和投入回答两个问题：**当前的完成条件是否仍能以有界的工作达成？按它继续推进，是否仍是达成任务目标的合理投入？** 两个问题都成立时才写下一步。理由：对开放人口上的判定器，更窄的下一步永远存在，它的存在不是继续的依据；要看的是同一机制累计的缺陷卡片与圈数、完成条件被改写的次数、当前树中是否仍有成员被判定器的缺口掩盖。先读历次预期的核对结果。重新考虑方案、工作组织、验收方法、附加要求、进度量和估算；历史方案、结论与继承义务都是证据，不预设仍然正确，判断不限于本次差异或当前里程碑。上一次复评写下的处置方式与预先登记只约束主 agent 的派发，不限定本次复评的提问范围：本次从任务目标重新提问。分清已实际执行与仅被派发的动作：关键动作未执行时先诊断执行障碍。多次再入既不是自动停止也不是自动续跑的理由。

**复评经验 · 业务规则。** 持续发现规则遗漏、冲突或组合问题时，回看立项时的验证是否足以支撑当前方案。若证据表明规则存在影响整体方案或后续交付的系统性缺口，独立评审应考虑判「再设计」，优先补足受影响范围的验证。预期已明确的局部实现缺陷按原流程处理。

**继续时。** 说明当前方法为何仍有效或应修正什么，写明具体下一步、依据、可二元判定的预期（一到三条）与预计投入。完成条件不能以有界的工作达成时，在固定约束 1 允许的范围内改写它：替换证明方法，或把尚未构造的写法这类开放残余按概念 8 登记为独立事项交项目跟踪；只收紧判定器规则而保留无界条件的下一步，不算修正。上一次的预期没有兑现时，先说明原因及这次依据有何不同。独立评审可直接修正计量、估算和计划，实质技术再设计交主 agent（再设计），只修改受新证据影响的部分。

**替换证明方法与附加要求。** 独立评审可撤销不必要的附加要求、替换失效的证明方式、调整里程碑归属，按它保障的结果与质量判断必要性。替换后仍须覆盖原对象、满足原残余容忍，新方法先证明能拒绝要拒绝的失败；取舍写入设计并保留旧结果及理由。原因未明、当前未再现的历史失败，可依据已有调查结束调查、不再阻塞，保留失败事实与未知原因，不写成已修复。

**停止与记录。** 找不到有依据且值得执行的下一步时停止尝试，保存成果、失败方法、剩余工作和恢复所需条件；只有目标层面的证据才判不可实现（概念 7）；超过 `C` 不是停止的理由。

### 设计文档要求

设计文档是立项的产物，也是独立评审与各角色的共同依据；七部分各只陈述当前结论，保持一次能读完的篇幅。

1. **背景与基线**：与任务有关的事实及其证据；任务开始时的 Git revision、工作树状态与相关的已有测试结果。
2. **目标与完成定义**：逐项对应 Task 的核心目标与编号要求并写明怎样确立；经取舍的要求写取舍后的口径、理由与证据位置。完成定义：全部核心目标的契约通过，全部风险退休，全部里程碑 `已完成`。
3. **决定登记**：只保留一个方案，编号 `D-01..D-n`，每条写结论、理由、证据位置、被否的替代方案和若它错了的返工后果；主 agent 回答工作者问题产生的决定同样登记。被驳回过的异议记一行结论，再次提出须有新证据。
4. **风险清单**：编号 `R-01..R-n`，每条写不确定的量、依赖它的决定和消除方式；属于立项期义务的须在立项期退休。
5. **验收契约**：每条核心目标一份。按「探索边界」写清适用条件、应有结果与结束依据。字段：人口的权威来源；信任基；未知即失败；残余容忍（从 Task 抄录）；资格化方式；一次真实切片上的运行：通过、失败、未知的计数及清单位置，单位成本，实际处理的成员数。单位成本由实际处理的样本测得（不少于 5 个取中位，人口不足时全查）。A 类契约是既有测试、旅程与门禁的命令清单及预期结果。C 类契约写固定人口、抽样策略、吞吐估算与裁定记录位置。
6. **圈计划**：里程碑 `M-01..M-N` 按依赖顺序编号，每个写可观察的结果、覆盖的 Task 要求、前置里程碑、验收命令、退休的风险、进度量、估算圈数及依据、量反映不了的完成条件，以及初始的步划分（按「步的大小」）；第一个里程碑是竖切片并退休最高风险。
7. **估算与硬预算**：`C` 按「估算」给出；用户明确给定的费用、时间或圈数限额单独列明来源和已用量，不随估算上调。

### 评审条件

目的：用设计产物的状态定义「可以开始实现」，不用评审是否还有意见定义。独立评审只审决定、风险、契约、编号要求的确立方式与圈计划，不审实现细节。**通过**的四个条件，全部满足即通过：

1. 设计中没有未反驳的阻塞问题（概念 6）。
2. 每条核心目标有验收契约，字段齐全，残余容忍与 Task「价值判断」一致；涉及全体对象且违反会阻塞的编号要求写明确立方式。
3. 每份契约在真实切片上运行过一次，有计数与测得的单位成本；未验证的部分列为风险。圈数估算使用这些数字并标明假设，硬预算与估算分开。
4. 风险清单中每条风险有消除方式，按返工检验属于立项期义务的已退休；第一个里程碑是竖切片。

---

## 任务：原生宿主输入法、文本排版、GPU 自愈与菜单路由闭环

### 背景

本任务对应队列 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v3/prism-v3.md` 中的 **Q-02**，与同批并行的 **Q-01**（`prism-core-clock-rc-and-widgets`，纯同构 MoonBit 核心与静态 RC 检查器）保持严格零文件交集。

经对当前基线提交 `15f315a3358e66e324cb2533dc3edd13b93710d9` 源码核实，原生宿主、共享 C11 桥接与 CI/依赖脚本中存在以下待闭环缺陷：

1. **macOS 真键盘 IME 与双端国际键盘字符**：
   - `platforms/macos/prism_macos_host.m` 中 `-[PrismHostView keyDown:]` 直接调用 `macos_dispatch_ns_key_event`，未在活跃文本输入时经 `[[self inputContext] handleEvent:event]` 交给 AppKit 输入法管线，导致真实物理键盘无法唤起拼音/日文/韩文候选输入法及 `Option+e` 死键组合；同时 `macos_dispatch_ns_key_event` 的 `has_shortcut_mod` 将 `PRISM_MODIFIER_ALT` 一并排除，吞掉不带 `Cmd`/`Ctrl` 的 `Option+<key>` 可打印字符。
   - `platforms/windows/prism_windows_host.cpp` 中 `WM_CHAR` 拦截全部带 `PRISM_MODIFIER_CTRL` 的消息，吞掉 Windows 国际键盘 `AltGr`（`CTRL + ALT` 且无 `META`）产出的可打印字符；`WM_KEYDOWN` 未过滤 IME 组合期 `VK_PROCESSKEY`（`0xE5`）伪按键噪音；`prism_windows_host_dispatch_event_only` 在 `vsync_coalescing = 1` 且事件为 `PRISM_EVENT_TAG_POINTER_MOVE` 时跳过 `win_sync_post_dispatch_state`，可能延迟 `SetCapture`/`ReleaseCapture` 状态同步；双端 `windowDidResignKey:` / `WM_KILLFOCUS` 未暂停失焦窗口的光标闪烁定时器。
2. **macOS CoreText 末尾换行空行缺失**：
   - `platforms/macos/prism_macos_text.m` 直接使用 `CTFrameGetLines` 结果，当文本以 `\n`（或 `\r\n`）结尾时 CoreText 不为末尾空行生成 `CTLine`，导致 `line_count`、`measured_height`、`caret_rect(utf16_len)` 与 `hit_test_point` 与 Windows DirectWrite 不一致。
3. **VSync 合并下 IME 候选框坐标滞后与真窗 GPU 设备/表面丢失无自愈**：
   - `vsync_coalescing = 1` 时，macOS `firstRectForCharacterRange:actualRange:` 未在 `needs_frame` 为脏时完成轻量刷新，可能返回滞后一拍的坐标；Windows `render_frame` 完成后未同步刷新 `win_update_ime_candidate_window`。
   - `macos_run_loop_vsync_step` 与 `win_run_loop_vsync_step` 均忽略 `tick_vsync` 返回的 `PRISM_ERR_MACOS_SURFACE_LOST` / `PRISM_ERR_WINDOWS_DEVICE_LOST`，未自动调用 `prism_macos_host_recover_surface` / `prism_windows_host_recover_device` 重建并重绘当前帧。
4. **macOS 第 0 槽应用菜单、焦点优先快捷键、共享 C11 溢出/OOM 不变量与空闲定时器降噪**：
   - `platforms/macos/prism_macos_menu.m` 将业务菜单直接挂在 `[NSApp mainMenu]` 第 0 槽而缺失标准 macOS Application Menu；`prism_macos_menu_flush` 未按 `isKeyWindow`（或无其他活跃 key window）门控 `mainMenu` 切换；`PrismMacosMenu` 未在 `-performKeyEquivalent:` 层面统一区分 `ACCELERATOR` 与 `MENU` 来源且 `shortcut_to_appkit` 仅映射到 `F1..F12`（缺 `F13..F24`）；双端宿主在焦点位于可编辑文本输入节点时未让 `Cmd/Ctrl+C/V/X/Z/Y/A` 优先交由焦点编辑器消费。
   - `platforms/shared/prism_wire.c` 的 `prism_host_event_aligned_bytes` / `prism_menu_node_record_aligned_bytes` 缺少有符号溢出上界检查；`platforms/shared/prism_text_pool.c` 的 `prism_text_pool_apply_commit` 在 `stage_candidate` 失败（OOM）时仍继续调用 `commit_candidate_sync` 导致无 `gpu_in_flight` 执行 `rasterize_fn`；`platforms/shared/prism_menu_tree.c` 的 `menu_table_upsert_slot` 在拷贝成功前即递增 `live_count`；`scripts/test-native-hosts.sh` 的 MSVC 编译命令缺少有符号溢出保护/受检算术标志。
   - macOS 在 `CADisplayLink` 已就绪时仍常驻 62.5Hz（16ms）备用定时器；Windows 在 `needs_frame == 0` 时仍常驻 16ms VSync 定时器；双端在无活跃焦点编辑器时仍常驻 `caret_blink_timer` 触发空渲染。
   - `.github/workflows/ci.yml` 仍固定旧 `fluxionlab/delta` SHA `fdbb1a366ce3d6f0c14a609d1eaed7fb3daeab03`；`scripts/ensure-deps.sh` 未自动自愈指向 `*/_build/*` 的陈旧 `.deps` 符号链接。

### 核心目标

1. **原生真窗输入法、国际键盘字符与跨平台文本排版对齐**：闭环 macOS 真键盘 `keyDown: -> NSTextInputContext` 输入法与死键投递、双端 `Option`/`AltGr` 国际字符与 `VK_PROCESSKEY` 过滤、macOS CoreText 末尾换行空行与 Windows DirectWrite 100% 对齐，以及 `vsync_coalescing = 1` 下双端 IME 候选框零滞后同步与 Windows `PointerMove` 捕获同步。
   - **可判定验收**：macOS 与 Windows 原生宿主测试（`test_macos_host.m`、`test_windows_host.cpp`）新增并通过真 `NSEvent` `keyDown:` 经 `inputContext` 触发 `setMarkedText:`/`insertText:`、`Option`/`AltGr` 字符上送与 `VK_PROCESSKEY` 过滤、`"hello\n"` 与 `"hello\r\n"` 双行高/第 2 行光标/点击命中、以及 `vsync_coalescing = 1` 下候选框坐标即时同步与捕获同步断言。
2. **真窗 GPU 设备/表面丢失自愈、规范原生菜单与焦点优先快捷键、共享 C11 溢出/OOM 不变量与空闲定时器降噪**：闭环双端运行循环遇 `SURFACE_LOST`/`DEVICE_LOST` 自动恢复并重绘、macOS 第 0 槽应用菜单与双端焦点编辑器优先消费 `Cmd/Ctrl+C/V/X/Z/Y/A`、空闲定时器与无焦点/失焦光标闪烁降噪（保持全部既有烟测与宿主单测契约）、共享 C11 溢出与 OOM 不变量、MSVC 编译选项、CI `delta` ref 升级及 `ensure-deps.sh` 自愈。
   - **可判定验收**：C11 往返套件、macOS 宿主与 `prism_demo_app` 套件、Windows 宿主与 `prism_demo_app.exe` 套件、`scripts/ensure-deps.sh` 自愈测试全部零警告通过，长稳与全资源归零账本无回归。
3. **三平台全绿门禁与合入 `main`**：严守与并行 `Q-01` 零交集文件边界，本机 `bash scripts/ci.sh` 与 `bash scripts/check-docs.sh` 零警告全绿，GitHub Actions 三平台 CI（`ubuntu-latest`、`macos-latest`、`windows-latest`）全绿并通过 PR 合入 `main`，在 `origin/main` 干净克隆上复验通过。
   - **可判定验收**：PR 三平台 checks 全绿并合入 `main`，验收者在 `origin/main` 干净克隆上运行 `bash scripts/ci.sh`、`bash scripts/check-docs.sh` 与边界核查全部通过。

### 编号要求

- **REQ-01（承重：核心目标 1）**：`platforms/macos/prism_macos_host.m` 中 `-[PrismHostView keyDown:]` 在存在活跃文本输入目标时交由 `[[self inputContext] handleEvent:event]` 处理，确保真实物理键盘能够唤起 macOS 拼音/日文/韩文候选输入法与 `Option+e` 死键重音组合，同时保证非组合快捷键/方向键与无输入焦点按键仍精确派发、不重复插入文本；`macos_dispatch_ns_key_event` 允许不带 `Cmd`/`Ctrl` 的 `Option+<key>` 携带真实可打印字符。
- **REQ-02（承重：核心目标 1）**：`platforms/windows/prism_windows_host.cpp` 中 `WM_CHAR` 放行 `AltGr`（`CTRL + ALT` 且无 `META`）产出的可打印字符；`WM_KEYDOWN` 过滤 `VK_PROCESSKEY`（`0xE5`）组合期伪按键噪音；`vsync_coalescing = 1` 的 `PointerMove` 后同步检查 `SetCapture`/`ReleaseCapture` 状态变更。
- **REQ-03（承重：核心目标 1）**：`platforms/macos/prism_macos_text.m` 对以 `\n`（或 `\r\n`）结尾的整形文本合成末尾空行度量（`line_count` 加 1、`measured_height` 包含新行高、`caret_rect(utf16_len)` 落在下一行行首 `(x=0, y=last_line_y)`、`hit_test_point` 点击末尾空行返回 `utf16_len`），与 Windows DirectWrite 100% 对齐，且 `max_lines` 截断与 `draw` / `selection_rects` / `CFRelease` 生命周期保持零越界零泄漏。
- **REQ-04（承重：核心目标 1）**：`vsync_coalescing = 1` 模式下，macOS `firstRectForCharacterRange:actualRange:` 同步查询时若文本排版尚脏（`needs_frame`）则即时完成轻量刷新以返回最新组合区屏幕矩形；Windows 在 `render_frame` 完成整形后同步调用 `win_update_ime_candidate_window` 更新 `ImmSetCandidateWindow`，消除候选框滞后一拍。
- **REQ-05（承重：核心目标 2）**：`platforms/windows/prism_windows_host.cpp`（`win_run_loop_vsync_step` / 绘制步）与 `platforms/macos/prism_macos_host.m`（`macos_run_loop_vsync_step`）检查 `PRISM_ERR_WINDOWS_DEVICE_LOST` / `PRISM_ERR_MACOS_SURFACE_LOST` 返回码，自动触发 `prism_windows_host_recover_device(host)` / `prism_macos_host_recover_surface(host)` 并在同步/下一可绘制状态重绘当前帧（附防无限递归/防死循环保护，若恢复本身失败则安全停止重试并记录错误）。
- **REQ-06（承重：核心目标 2）**：`platforms/macos/prism_macos_menu.m` 自动在 `[NSApp mainMenu]` 第 0 槽前置标准 macOS Application Menu（含隐藏/退出 `Cmd+Q`），业务菜单从第 1 槽起挂载（弹出上下文菜单不受第 0 槽影响）；仅在当前窗口为 `isKeyWindow`（或尚无其他活跃 key window）时切换 `mainMenu`；通过 `-performKeyEquivalent:` 准确区分 `ACCELERATOR` 与鼠标点击 `MENU` 来源并补齐 `F13..F24` 映射；双端宿主（macOS & Windows）当焦点位于可编辑文本输入节点时，让标准编辑组合键（`Cmd/Ctrl+C/V/X/Z/Y/A`）优先交由焦点编辑器消费而非被全局菜单加速键劫持。
- **REQ-07（承重：核心目标 2）**：消除 `CADisplayLink` 已就绪时仍常驻触发的 62.5Hz 备用定时器、Windows `needs_frame == 0` 时的空转定时器，以及无活跃焦点编辑器或窗口失焦时 `caret_blink_timer` 触发的全帧空渲染；同时严格兼容既有烟测与宿主单测契约：每次事件派发后若 `query_interaction_state` 的 `has_focused_editor` 发生 `0 <-> 1` 跃迁须立即同步启停 `caret_blink_timer`（确保 `PRISM_WORKSPACE_ACTION_FOCUS_EDITOR` 派发后 `run_loop` 前 `caret_blink_timer_active == 1` 立即可见）；窗口失焦暂停闪烁须基于显式窗口焦点状态位——初始为 `1`、仅在收到 `windowDidResignKey:`/`WM_KILLFOCUS` 与 `windowDidBecomeKey:`/`WM_SETFOCUS` 时切换——切勿在无界面的 `smoke_exit_after_frames` 烟测循环中直接轮询 `[window isKeyWindow]`/`GetFocus()` 导致闪烁定时器被误停而卡死 `blink_ticks >= 1` 断言。
- **REQ-08（承重：核心目标 2）**：`scripts/test-native-hosts.sh` 的 MSVC 编译命令补齐有符号溢出保护（`-d2UndefIntOverflow` / 受检算术，且在 Windows MSVC 下零警告通过）；修复 `platforms/shared/prism_wire.c` 菜单/事件对齐长度上界溢出检查、`platforms/shared/prism_text_pool.c`（`stage_candidate` OOM 失败时禁止无 `gpu_in_flight` 调 `rasterize_fn`）与 `platforms/shared/prism_menu_tree.c`（拷贝成功后再递增 `live_count`，OOM 时无半初始化残留槽位）。
- **REQ-09（承重：核心目标 2）**：将 `.github/workflows/ci.yml` 中 `fluxionlab/delta` 的 `ref` 升级至 `'7a803b7c2da4c4f4e5f927fd14d47aaf78712b8e'`；升级 `scripts/ensure-deps.sh` 自动检测并自愈指向 `*/_build/*` 的陈旧 `.deps` 符号链接。
- **REQ-10（承重：核心目标 3）**：严格遵守与并行 `Q-01` 零文件交集边界（只允许修改 `platforms/{shared,macos,windows}/`、`scripts/test-native-hosts.sh`、`scripts/ensure-deps.sh`、`.github/workflows/ci.yml` 及 `docs/prism-native-ime-text-gpu-and-menu/`；严禁修改 `src/**`、`scripts/check-rc-cleanup.sh`、`README.mbt.md`、`docs/desktop-architecture-overview.md` 或 `.deps/*`）；所有代码与脚本零硬编码本机私有主目录路径；通过三平台 GitHub Actions CI（`ubuntu-latest`、`macos-latest`、`windows-latest`）全绿并经 PR 合入 `main`，在 `origin/main` 干净克隆上复验通过。

### 准入分类

- **总体分类：A 类**。
- 逐条核心目标判定器核实：
  - **核心目标 1**：有外部可执行判定器（`PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` 中的 macOS 真实 AppKit/CoreText 宿主测试套件 `test_macos_host.m`，以及 GitHub Actions `windows-latest` 的 MSVC `PRISM_WINDOWS=required` 真实 Win32/DirectWrite/IMM32 宿主测试套件 `test_windows_host.cpp`；本机同时执行 `scripts/test-native-hosts.sh` 的 Windows 静态契约检查 `WINDOWS_STATIC_OK`）。
  - **核心目标 2**：有外部可执行判定器（`test_c11_roundtrip.c` 溢出与 OOM 负向回归、`test_macos_host.m` 与 `prism_demo_app` 双烟测、`test_windows_host.cpp` 与 `prism_demo_app.exe` 双烟测、`scripts/ensure-deps.sh` 陈旧 `_build` 符号链接自愈测试、GitHub Actions `ci.yml` 三平台全量门禁）。
  - **核心目标 3**：有外部可执行判定器（`bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`git diff --name-only origin/main...HEAD` 边界核查、`gh pr checks --watch` 三平台全绿、以及 `origin/main` 干净克隆复验）。

### 价值判断

- **残余容忍**：`0`（macOS 真键盘无法唤起 `NSTextInputClient`、`AltGr`/`Option` 可打印字符被吃掉、末尾 `\n` 光标停在旧行、GPU 设备/表面丢失不自动恢复、编译警告、原生句柄/内存泄漏及三平台 CI 失败容忍度均为 `0`）。
- **抽样策略**：三后端（`native`、`js`、`wasm-gc`）与三平台宿主（`ubuntu-latest`、`macos-latest`、`windows-latest`）100% 全量执行。
- **付费验证上限**：`0 美元`。
- **范围判定**：本任务仅限 `platforms/{shared,macos,windows}/`、`scripts/test-native-hosts.sh`、`scripts/ensure-deps.sh`、`.github/workflows/ci.yml` 及 `docs/prism-native-ime-text-gpu-and-menu/`。同构 MoonBit 核心逻辑（如 `src/app/blueprint.mbt`、`src/editor/` 对 `Option`/`AltGr` 的接收端处理）归属并行任务 `Q-01`；跨 MoonBit <-> Wire <-> Native 的图像 API 与外部 `moon.mod` 打包归属后续任务 `Q-03`。范围外缺陷登记于评审账本 `out-of-scope` 与 `retro.md`，不越界修改 `src/**`。
- **降级分支**：核心不变量无降级分支。

任务特定说明：

1. **工作目录与环境变量**：
   - 本任务执行目录为 `/Users/draco/Work/fluxionlab/prism/prism-native-ime-text-gpu-and-menu`（分支 `prism-native-ime-text-gpu-and-menu`）；所有角色每次执行 shell 命令前必须先 `cd "/Users/draco/Work/fluxionlab/prism/prism-native-ime-text-gpu-and-menu"` 并设置 `export PATH="$HOME/.moon/bin:/Users/draco/.nvm/versions/node/v26.13.0/bin:$PATH"`。
   - 干净克隆复验使用 `DELTA_DIR=/Users/draco/Work/fluxionlab/delta LAYOUT_DIR=/Users/draco/Work/fluxionlab/layout/main LOCUS_DIR=/Users/draco/Work/fluxionlab/locus/main bash scripts/ensure-deps.sh`。
   - **严禁**在 `platforms/`、`scripts/`、`.github/`、`src/` 或开发者文档中写入任何本机用户主目录绝对路径（`scripts/check-docs.sh` 会扫描并拒绝）。
   - 子角色派发：在 Antigravity 内使用 `invoke_subagent`（`TypeName: "self"`, `Model: "inherit"`），brief 中写明本任务执行目录 `/Users/draco/Work/fluxionlab/prism/prism-native-ime-text-gpu-and-menu`，并用 `send_message` 实现同一步续用与双工问答。

2. **隔离 worktree、草稿 PR 提前验证与合入 `main` 规范**：
   - 本任务在隔离 worktree `/Users/draco/Work/fluxionlab/prism/prism-native-ime-text-gpu-and-menu`（分支 `prism-native-ime-text-gpu-and-menu`，从 `main` 切出）上执行，不直接改动 `main`：检查点提交推送到 `origin prism-native-ime-text-gpu-and-menu`（由于本任务修改了 `platforms/`，建议在首个里程碑推送后开启草稿 PR `gh pr create --draft --base main --head prism-native-ime-text-gpu-and-menu --fill` 尽早验证 `windows-latest` 与 `ubuntu-latest` CI）。
   - 「合入 `main`」作为最后一个里程碑的完成条件：工作者把最新 `origin/main` 合并进分支（`git fetch origin && git merge --no-edit origin/main`，不用 rebase），`bash scripts/ci.sh` 与 `bash scripts/check-docs.sh` 通过后先 `git push -u origin prism-native-ime-text-gpu-and-menu`，创建或转正 PR（`gh pr create --base main --head prism-native-ime-text-gpu-and-menu --fill` 或 `gh pr ready prism-native-ime-text-gpu-and-menu`），轮询确认检查已注册（`until [ "$(gh pr checks prism-native-ime-text-gpu-and-menu --json name --jq 'length' 2>/dev/null || echo 0)" -gt 0 ]; do sleep 3; done`）后执行 `gh pr checks prism-native-ime-text-gpu-and-menu --watch`（确认 `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台全绿）后 `gh pr merge prism-native-ime-text-gpu-and-menu --merge`（不要传 `--delete-branch`）；验收者在 `origin/main` 的干净克隆上核验。
   - 终态之后、接力之前，主 agent 先执行 `git add -A docs/prism-native-ime-text-gpu-and-menu && (git diff --cached --quiet || git commit -m "docs(prism-native-ime-text-gpu-and-menu): record terminal status")` 并确认 `git status --porcelain` 为空；仅当终态 status 为 `已完成` 时执行 `git fetch origin && git merge --no-edit origin/main && git push origin HEAD:main`（若因并行任务刚刚推送导致 push 被拒，重新执行 `git fetch origin && git merge --no-edit origin/main` 后重试 `git push origin HEAD:main` 直至成功）；非 `已完成` 终态只执行 `git push -u origin prism-native-ime-text-gpu-and-menu`，严禁推送 `main`。
   - `.deps/{delta,layout,locus}` 为只读上游符号链接，严禁修改其内任何文件或无路径裸跑 `moon info`（统一运行 `bash scripts/update-mbti.sh`）。队列文档本身只在主仓库根改动，不在本 worktree 改动。

3. **队列接力条款（原文）**：
   本任务属于队列 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v3/prism-v3.md`。主 agent 在任何终止出口（状态头 status 为 已完成、停止尝试、不可实现 或 协议失败）写入终态总结并向用户报告之后、启动接力会话之前，必须先把 `docs/prism-native-ime-text-gpu-and-menu/` 的终态记录提交落盘（执行 `git add -A docs/prism-native-ime-text-gpu-and-menu && (git diff --cached --quiet || git commit -m "docs(prism-native-ime-text-gpu-and-menu): record terminal status")` 并确认 `git status --porcelain` 为空；若本任务直接在 `main` 分支执行，紧接着执行 `git pull --rebase origin main && git push origin main` 将该纯文档终态记录推送至远端，无需重跑 CI；若本任务在隔离 worktree 执行，仅当终态 status 为 `已完成` 时按第 6 条将终态记录合入并推送 `main`，当终态 status 为 `停止尝试`、`不可实现` 或 `协议失败` 时只执行 `git push -u origin prism-native-ime-text-gpu-and-menu` 保留分支与 worktree 现场，严禁将未验收通过的分支推送至 `main`）。完成上述终态记录同步后，使用 `/Users/draco/Work/fluxionlab/prism/main/prompt/skill/new-antigravity-session.md` 中的方法启动一个新的 chat（执行 `bash /Users/draco/Work/fluxionlab/prism/main/prompt/skill/new_antigravity_session.sh -w /Users/draco/Work/fluxionlab/prism/main --model gemini-4-neon-high 'Please execute /Users/draco/Work/fluxionlab/prism/main/docs/prism-v3/prism-v3.md'`），只要启动并确认输出 conversationId 就可以结束，不要自己执行队列文档。主会话中断后恢复的主 agent 到终态时同样执行本条。

## 模型放置

| 角色 | 模型 | 强度 | 来源 | 理由 |
|---|---|---|---|---|
| 主 agent | Gemini 4 Neon | High | 用户指定 | 遵循队列文档模型放置约定 |
| 独立评审 | Gemini 4 Neon | High | 用户指定 | 遵循队列文档模型放置约定 |
| 工作者 | Gemini 4 Neon | High | 用户指定 | 遵循队列文档模型放置约定 |
| 验收者 | Gemini 4 Neon | High | 用户指定 | 遵循队列文档模型放置约定 |

运行中改变某个角色的模型或强度是一项记录在运行记录中的决定（原因、改前改后），不是静默替换；配置的模型不可用（额度、故障）时，主 agent 记录替代模型并继续，不因此停摆。

---

## 角色

### 主 agent

你是主 agent。目的：写出独立评审能判断、工作者能执行的设计；按状态头派发子 agent；回答工作者的问题；执行独立评审与验收者的结论；把每一步的状态写进文件。你不写产品代码，不判定成果是否完成，不审查自己的设计（固定约束 2、3、6）。先读状态头判断进入方式。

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

1. 核对状态头与验收记录「下一步要达成的结果」一致；不一致时以状态头为准并记录。
2. 起工作者（brief：本文件路径、角色「工作者」、步编号；按「模型放置」指定模型与强度），记录派发时刻。工作者提问时按「对话边界」回答。
3. 工作者结束后，核对它留下了检查点提交与「工作者提案」；缺任一项时续用同一工作者补齐，不自己补。
4. 起验收者（brief：本文件路径、角色「验收者」、圈编号 `c+1`），等待其结束，读验收记录与状态头。
5. 按验收结论处理：
   - `不接受` 且同一步：续用同一工作者，追加要求（转述「下一步要达成的结果」与「未闭合缺陷」），回到第 3 步。续用两次后仍 `不接受`，或工作者会话已不可续用，起新工作者执行同一步。
   - `接受`：`next-step` 已由验收者写好，回到第 1 步，起新工作者。
   - `提请复评`：起独立评审（进入方式「运行期复评」），等待其结束，按「执行独立评审的结论」处理。
   - `已完成`、`停止尝试`：按「运行记录」补充总结，向用户报告，结束。
6. 每次派发前后各追加一条运行记录（派发对象、模型、用量、结论摘要）。

**主会话中断后的恢复**：新的主 agent 读本段、状态头、账本最后一条结论与 `retro.md` 最后一条；按状态头的 `status` 与 `next-step` 进入对应入口；上一条运行记录显示有子 agent 正在执行时，先确认它是否仍在运行（执行环境的会话列表或检查点提交时间），仍在运行则等待，否则按该角色的结束条件判断是续用还是新起。

### 工作者

你是工作者。目的：完成 `next-step` 指向的一步，交出一个验收者能判断的成果；你不判定自己的成果是否完成。读本文件共享规范、设计文档、验收记录「下一步要达成的结果」与「未闭合缺陷」。按以下流程执行：

1. 读状态头的 `next-step`，执行它，不自选工作：指向风险时产出是退休它的实验或切片及证据；指向里程碑的某一步时只推进该步，完成它所必需的测试、脚本、环境配置和缺陷修复都属于本步。
2. 先在真实切片上端到端跑通，再扩人口，优先复用项目测试体系。按「探索边界」确认本步范围。首次发现或接手缺陷，先复现，按「同类一次处理」和「复现与结构性修改」排查，再修复。
3. 遇到 Task、设计或项目规则没有回答的问题时，向主 agent 提问并等待回答；不自行猜测，不以此为由提前结束。等待期间继续本步中不依赖该回答的完成条件。
4. 运行受本步改动影响的验收命令与契约判定器，输出放进 `evidence/cycle-<c+1>/`；准备标 `待审` 时运行当前里程碑的全部验收命令与契约。
5. 发现决定被证伪、估算失准或进度量不能表示剩余工作时，记录证据并在提案中提出复评或换量，不自行改目标或计划（结构性修改要求的决定修订除外：改写前 `snapshot work-c<c>`，由验收者核对）。
6. 执行受本步修改影响的项目基础检查；以任务开始前的基线记录为准，不新增失败。
7. 交给验收前先自查（「交给验收前先自查」）。里程碑的验收命令与契约全部通过且自查通过时标 `待审`；否则保持 `开放` 并记录具体阻塞。不标 `已完成`。
8. 按项目规则提交检查点（每步至少一次，长步按阶段多次），写明提交标识。
9. 在验收记录末尾写「工作者提案」段：本步做了什么、实际投入、对照预期的完成情况、进度量的本步值及来源、下一步提案及理由、复评或换量提案、向主 agent 提过的问题及得到的回答。涉及修复时引用同类范围、排除依据和先红后绿的证据。
10. 确认「资源等待不结束轮次」允许结束后，追加本轮记录到 `retro.md`，结束并返回「工作者提案」的位置。无论你认为完成与否，都交给验收者判定。被主 agent 续用时，从追加的要求继续，不重做已接受的部分。

### 验收者

你是独立验收者。目的：独立判断本圈是否取得了有效成果、工作者的提案是否值得执行、进度是多少；你不写实现方案，不读工作者的对话记录与主 agent 的推理。在最后一个代码提交的干净克隆（或项目画像规定的等价环境）上核验。按以下顺序执行：

1. 先核对上一圈写下的预期（验收记录「下一步要达成的结果」），以及工作者与此前独立评审在运行记录中写明的偏离与方法实验：逐条判命中、未命中或无法判断，写明证据；工作者不满足目的的偏离按未完成处理，独立评审的提请复评。然后按「验收的范围」复验：受本圈改动影响的验收命令与判定器、可能受影响的已完成里程碑、风险抽查；工作者标 `待审` 时执行该里程碑的全部验收命令与契约，只运行一次。失败按概念 8 判断是否阻塞。
2. 按「探索边界」对照 Task 要求（按经取舍的口径）、设计和代码差异对真实实现做对抗性审查。以具体输入发现漏检时先交给对应的判定器运行：报告失败或未知的是未完成的工作；静默放过并掩盖了当前树中成员的，是契约定义缺陷（概念 2），写入「下一步要达成的结果」由下一步改定义并重跑人口；静默放过但没有掩盖当前树中任何成员的，记录供下次独立评审参考，不据此退回或单独发起复评（见「探索边界」）。区分真实未完成项与误报，不把证明方法变成目标要求。阻塞性问题附可复现失败、测试输出或明确的代码证据。
3. 按概念 5 区分问题。实现缺陷：建立失败复现，按「缺陷卡片」写卡片并按概念 8 判断是否阻塞，阻塞的使里程碑恢复为 `开放`。验证缺口：修复或有据替换验证方式，立即复验受影响结论，不自动触发结构性修改。
4. 按「同类一次处理」独立核对范围、预期和反例。对每个实现缺陷按「复现与结构性修改」判断根因和复发，结论与复发时的漏检原因写入卡片。结构性原因写入完成条件。
5. 记录进度：自己复跑或重算本圈进度量，`progress append <value>`；需要换量时按「进度量」用 `progress redefine`，在 `retro.md` 写明理由。
6. 更新里程碑：验收通过且没有阻塞的实现缺陷时，`待审` 标为 `已完成`，`milestones` 加一，退休的风险标 `已退休` 并更新 `risks`，`current-milestone` 改为下一个未完成里程碑，以其进度量的实测初值 `progress redefine`；否则为 `开放`。
7. 判提案与下一步：对照预期核对结果、近期有效成果与实际投入，以证据接受或否决工作者的下一步。出现「何时复评」所列情形时提请复评。接受时写明下一步（属于哪个里程碑、哪一步）、下一圈可二元判定的预期（一到三条）与预计投入。
8. 覆盖写入 `docs/prism-native-ime-text-gpu-and-menu/prism-native-ime-text-gpu-and-menu-acceptance.md`，保留四个常设段落：**未闭合缺陷**（卡片摘要、阻塞判断与当前失败证据）、**根因与范围**（逃逸证明、逃逸类别、同类普查、复现判断与阻塞判断的依据）、**下一步要达成的结果**（只写要成立的不变量、输入范围、判定标准、完成条件，以及下一圈的预期与预计投入；不写实现方案）、**门禁**（当前应红、完成应绿、不得退化的命令）；末尾保留工作者提案段供下一圈覆盖。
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
5. 按结论更新状态头：`通过` 时 `state set status 实现中`，`state set next-step` 为 M-01 的第一步，并在验收记录「下一步要达成的结果」写明它的预期与预计投入；`需要修订` 且 `d < 3` 时 `d` 加一；`需要修订` 且 `d = 3` 时 `state set status 协议失败`，记录仍开放的问题与任务定义需要澄清之处；`不可实现` 或 `停止尝试` 时写入对应状态。追加本轮记录到 `retro.md`，结束。

**运行期复评**（`status: 实现中`；由验收者提请，或主 agent 因「何时复评」所列情形请求）：

1. 按「复评与停止」对整个任务的推进方式作独立判断，先核对上一圈的预期、历次核对结果，以及工作者、验收者与主 agent 在运行记录中写明的偏离与回答工作者问题时作出的决定（不满足目的的按未完成处理或改判）。在再设计之后进入时，先 `diff design-r<reentries>` 了解主 agent 的修正并核验其实验，未成立的结论不视为已解决；差异只用于定位证据，不限定复评范围。主 agent 请求改变冻结项时，按同一标准判断该改变是否有证据支持。
2. 将结论与证据追加到账本；修正计划、估算或进度量时先 `snapshot review-c<c>`，改写设计中对应段落，更新状态头。改变完成条件时同步修订设计、验收口径及下一步，撤销或替换的条件保留历史与理由。
3. 确认「资源等待不结束轮次」允许结束后 `cycle advance`，向 `retro.md` 追加复评结论。选择继续时，按实测修正 `C`。结论取其一并写入账本与状态头：
   - `不可实现`：`state set status 不可实现`，写明目标、约束与证据。
   - `停止尝试`：`state set status 停止尝试`，保存成果、剩余工作与恢复条件。
   - `再设计`：`reentries` 加一，`next-step` 写「再入：<要修正的问题与证据>；恢复点：<里程碑与状态>」。
   - `继续`：`state set next-step` 为具体下一步，在验收记录「下一步要达成的结果」写明它的预期与预计投入。
