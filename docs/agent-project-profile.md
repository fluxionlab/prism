# prism 项目画像

## 1. 项目定位

`fluxionlab/prism` 是 FluxionLab 的 L3 Desktop 项目（macOS 与 Windows），目标是把 MoonBit 应用逻辑 AOT 编译为原生代码，以 `@layout.LayoutEngine`、`@locus.SceneGraph` 与 `@locus.PointerRouter` 统一驱动保留模式 2D GPU 场景图渲染桌面高密度界面，并深度接入双端原生窗口、字体塑形、输入法、菜单、剪贴板与无障碍外壳。

**当前为工程骨架。** [根包公开接口](../src/pkg.generated.mbti)只有 `version()`。[包清单](../src/moon.pkg)仅在测试中导入 `@delta`、`@layout`、`@locus`。[烟测](../src/prism_test.mbt)覆盖三层绑定与严格清理。[跨仓回归](../src/upstream_contract_test.mbt)验证共享文本退役、代数换绑、滚动容器下 IME 光标世界坐标映射、4K 双角微脏区与静止指针滚轮悬停同步，以及父作用域销毁期拦截。尚无组件协调器、桌面宿主协议、原生导出包或 macOS / Windows 宿主工程。

本文约束项目目标、包边界和验收条件。[桌面架构指南](desktop-architecture-overview.md)记录上游行为、C-FFI 与双端接入要点。[统一门禁](../scripts/ci.sh)检查当前已落地的部分。

## 2. 功能目标

1. 用 MoonBit 静态函数和 `..` 级联构建器描述视图蓝图。每个持续挂载的逻辑组件实例在独立的 `@delta.OwnerScope` 中构建一次（Run-Once），属性跟踪响应式读取闭包，动态列表消费 `RxList` 的 `ListPatch`。同一蓝图可在内存测试宿主与真实桌面上确定性回放。
2. 窗内控件统一经 `@layout` 求解几何并物化为 `@locus` 保留场景图节点：弹性与网格容器、可拖拽分栏（Split Pane）、按钮与悬停提示、平滑滚轮与高密度窗口化列表/表格/树、弹出浮层与右键上下文菜单，以及带选区、闪烁光标、撤销栈和系统剪贴板的自绘文本编辑器。
3. 在桌面层建立窗口级键盘导航与快捷键路由：支持 `Tab` / `Shift+Tab` 焦点环（FocusRing）、模态与菜单焦点陷阱（FocusTrap）、列表方向键漫游，以及按平台惯例（macOS `Cmd`、Windows `Ctrl`）匹配的快捷键组合与冒泡拦截。
4. 用 macOS CoreText 与 Windows DirectWrite 实现同步文本测量与光标/选区命中查询，复用 `1..2147483647` 共享塑形句柄直接绘制字形；接入 `NSTextInputClient` 与 Windows `TSF` / `IMM32` 处理组合输入（Marked Text）提交与取消，按场景世界坐标实时定位候选词窗口。
5. 提供可移植 C11 桥接与 macOS、Windows 原生宿主外壳：支持多窗口实例生命周期、实时拖拽缩放（Live Resize）无黑边闪烁、跨显示器 DPI 比例热切换、系统鼠标光标切换、原生应用菜单栏与快捷键、剪贴板/拖放，以及 `NSAccessibility` 与 `UIAutomation` 无障碍语义树增量同步。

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

`moon.mod` 设置 `source = "src"`。保持包依赖单向无环，按以下边界演进。

| 位置 | 职责与约束 |
| --- | --- |
| `src/` 根包 | 轻量同构门面。与 `README.mbt.md` 一起在 native、js、wasm-gc 上编译测试，严禁导入 native 专用包 |
| 同构子包 | 蓝图构建器、作用域协调、多窗口与焦点/快捷键管理、自绘编辑与窗口化状态机、协议编解码、内存测试宿主。不得引入平台 FFI |
| `src/ffi/` 或 `src/*_native/` | Native C-ABI 导出包声明 `supported_targets = "native"` 和 `pkgtype(kind: "foreign_library")`，只绑定可移植 ISO C11 函数表桩；每个可执行程序只由单一最终入口包导出符号 |
| `platforms/` | `shared/` 共享 C11 协议与资源账本层，以及 `macos/`、`windows/` 原生宿主工程。AppKit、CoreText、Metal、Win32、DirectWrite、Direct2D/D3D12、TSF、无障碍代码留在此层 |

## 5. 编码与修改原则

1. 从增量补丁、状态机、双矩阵坐标或引用账本定位残影、错位、闪烁、输入法断词与卸载残留；只在表面丢失或拒帧等明确恢复路径中重建宿主映射或全量重绘。
2. 顶层项以 `///|` 分隔，公开函数写明完整类型。集合索引、计数与 UTF-16 代码单元偏移用 `Int32`，逻辑像素几何用 `Double`（左上角原点，`+X` 向右、`+Y` 向下）。共享塑形句柄限定在 `1..2147483647`。带 `Eq` 的类型禁存 `NaN`。
3. 代码改动后运行 `bash scripts/update-mbti.sh` 更新并核对本仓 `pkg.generated.mbti` 纳入 Git；严禁手改 `.mbti` 或无包路径裸跑 `moon info`。
4. `.deps/delta`、`.deps/layout`、`.deps/locus` 严格只读，严禁修改仓库外文件。

## 6. 调研入口

先读 [AGENTS.md](../AGENTS.md) 和 [桌面架构指南](desktop-architecture-overview.md)。通过 `bash scripts/ensure-deps.sh` 准备工作区后，核对三个上游各自的 `src/**/pkg.generated.mbti` 及 `.deps/layout/docs/l2-architecture-and-seam-contract.md`，记录实际提交 SHA 与工具链版本。

## 7. 测试与分级验收门禁

每步与每个里程碑结束前运行 `bash scripts/ci.sh`，所有适用门禁须零警告通过。

1. 检查格式、`.mbti` 漂移与未跟踪生成物；全包通过 `native` 类型检查与测试，同构包与 `README.mbt.md` 同时通过 `js`、`wasm-gc` 检查与测试（`--deny-warn`）；末尾校验三个上游工作树零污染。
2. [原生门禁](../scripts/check-native-hosts.sh)在检测到 native 专用包、`src/ffi`、`src/*_native`、`platforms/{shared,macos,windows}` 或 `.c`、`.h`、`.m`、`.mm`、`.cpp`、`.swift` 文件时，强制要求非空的 `scripts/test-native-hosts.sh` 并执行一次，失败码原样上抛（由 `bash scripts/test-native-host-gate.sh` 自测分派与错误传播）。
3. 导出包由 `moon build --target native` 生成归档。桥接落地起，runner 须在 macOS 与 Linux（`PRISM_C11=required`）用 `-std=c11 -Wall -Wextra -Werror` 编译、链接并运行真实的事件、同步测量、帧提交、拒帧恢复与销毁释放往返测试。
4. 宿主落地起，macOS 在本机与 `macos-latest`（`PRISM_MACOS=required`）编译并运行无头/离屏 AppKit + CoreText + Metal/CoreGraphics 真实宿主测试；Windows 在 `windows-latest`（`PRISM_WINDOWS=required`）编译并运行 Win32 + DirectWrite + Direct2D/D3D12（无独显 CI 自动启用 WARP 光栅化）+ 输入法/无障碍真实宿主测试。非 Windows 开发机本机至少跑共享 C11 往返与 Windows 宿主源码语法/协议检查，且合入主分支前必须通过 GitHub Actions 三平台 CI 实测；任何 `required` 平台缺工具、缺产物或零测试均须失败。
