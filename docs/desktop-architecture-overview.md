# FluxionLab 全栈与 prism 桌面端架构指南

本文为 `fluxionlab/prism`（macOS + Windows 桌面框架）提供全栈上下文、已核实的上游 `@delta` / `@layout` / `@locus` / `@headless` 接入契约、MoonBit 1.0 Native C-FFI 所有权规范以及双端原生图形/字体/输入法/窗口工程指南。

[项目画像](agent-project-profile.md)是约束项目目标、非目标、包边界与验收门禁的宪法性文档；具体子包内部模块切分与数据结构可在实施任务（如 `orchestrated-task` 立项设计）中根据实测证据演进，但跨仓接缝语义、内存安全、增量复杂度与原生门禁不可违背。

---

## 1. 全栈分层与桌面端（Group 2）核心定位

FluxionLab 将跨平台 UI 技术栈按物理渲染与交互机制划分为三组独立的 L3 框架，共享 L0–L2 纯 MoonBit 核心底座与统一的声明式响应式心智模型：

| 层级 | 仓库 | 核心职责 | `prism` 的消费方式 |
| --- | --- | --- | --- |
| **L0** | `fluxionlab/delta` | 细粒度响应式图（`Atom`/`Computed`/`Effect`）、分层生命周期 `OwnerScope`、`ScopedAction`/`ScopedCallback`/`ScopedCell` 作用域安全容器、`RxList` 结构化 `ListPatch`、`QueueScheduler` | 驱动逻辑组件实例作用域、作用域自动置空回调槽位、属性闭包订阅与动态列表增量对账 |
| **L1** | `fluxionlab/axiom` | 响应式领域状态与业务规则引擎 | 业务应用可自由引入，`prism` 框架自身不依赖 `axiom` |
| **L2** | `fluxionlab/layout` | 确定性盒模型、Flexbox、CSS Grid 增量几何求解器、有界文本测量缓存、`ShapedTextId::to_pool_index()` 权威句柄转换与 UTF-16 光标/选区查询协议 | 为窗内所有控件容器与文本段落求解未滚动父相几何框及基线，并经 `src/seam/` 统一交接给 `@locus` |
| **L2** | `fluxionlab/locus` | 保留模式 2D 矢量场景图（双矩阵 `W_self`/`W_children`）、动态空间索引、有界多矩形脏区追踪、精确几何命中与 `PointerRouter`、8 字节对齐零拷贝视图绘制流（`WireEncoder::encode_view` / `decode_frame_view`） | **窗内全部 UI 控件的统一保留渲染、局部脏区裁剪、零拷贝帧提交解码与指针悬停/捕获命中内核** |
| **L2** | `fluxionlab/headless` | 跨端无头 L2 算法原语：变高 `FenwickHeights` 与锚点滚动对齐、`TreeKeyProjection` 树到扁平可见流 `ListPatch` 投影、`compute_overlay_layout` 浮层翻转/夹紧几何求解、UAX #29 扩展字素簇与 UTF-16 分词引擎 | **正式包依赖**（`src/virtual/`、`src/widgets/`、`src/editor/` 直接委托消费）；桌面窗口焦点/快捷键与渲染物化仍由 `prism` 同构子包负责 |
| **L3** | `facet` / `prism` / `basis` | Web DOM（Group 1）、Desktop macOS+Windows（Group 2）、Mobile iOS+Android（Group 3） | 共享 Run-Once 静态函数 + `..` 级联构建器范式，按端物化 |

### 为什么桌面端（`prism`）与移动端（`basis`）物化路径不同？

移动端（`basis`）将常规按钮、列表与输入框映射为 `UIKit` / `Android Views` 原生控件以复用系统触控惯性滚动、软键盘避让与 Passkey 表单，仅在图表区域嵌入 `@locus` 局部画布。

桌面端（`prism`）面对的是 **4K/5K 高分屏高信息密度面板、可拖拽多级分栏、十万行级高频刷新表格/代码树、亚像素悬停高亮与自定义快捷键工作流**。若用几千个 `NSView` 或 Win32 子 `HWND` 拼装窗内控件，操作系统窗口句柄开销、跨层裁剪撕裂与双端原生控件样式差异会直接击穿性能与一致性。因此 `prism` 采用 **「统一 GPU 保留场景图内胆 + 深度原生 OS 外骨骼」** 架构：

1. **窗内统一保留场景图（Interior UI）**：每个窗口持有一套配对的 `@layout.LayoutEngine`、`@locus.SceneGraph` 与 `@locus.PointerRouter`。所有容器、分栏、按钮、滚动视口、窗口化列表行、弹出菜单浮层乃至自绘输入框（含选区高亮、闪烁光标与组合文本下划线）均作为场景图节点统一排版、局部脏区光栅化与几何命中。
2. **原生操作系统外骨骼（Native OS Exoskeleton）**：
   - **macOS**：`NSApplication`（支持自定义 `NSPrincipalClass`）、`NSWindow` / 三层翻转 `NSView` 三明治（Layer 0 基底面 `PrismHostView` + Layer 1 每槽位独立裁剪子容器 `PrismNativeSlotContainerView` + Layer 2 透明点击穿透浮层面 `PrismOverlayHostView`）、非激活无边框透明子 `NSPanel`、`IOSurface`/`CVPixelBuffer` 硬件加速视频表面槽（`CoreVideo`/`AVFoundation`/`IOSurface` + `CVMetalTextureCache` Metal YUV→RGB 着色器 / `IOSurface` 回退）、应用级多窗口 RunLoop 控制器 `prism_macos_app_t`（`CADisplayLink`、`CFRunLoopSourceRef` 跨线程唤醒、`CloseRequested` 异步拦截、Pre/Post Tick 与 `applicationShouldTerminate:` 钩子）、`CAMetalLayer` / Metal + CoreGraphics 持久背板合成、`CoreText` 字形塑形与渲染、`NSTextInputClient` 原生输入法协议、`NSCursor`、`NSMenu`、`NSPasteboard`、`NSAccessibility`。
   - **Windows**：Win32 `HWND`（Per-Monitor DPI v2 `WM_DPICHANGED`、实时缩放 `WM_SIZE`/`WM_SIZING`、Mica/深色标题栏）、Direct3D 11/12 + Direct2D 持久背板与 DXGI 交换链（无独显环境自动回退 **WARP** 软件光栅化适配器）、`DirectWrite`（`IDWriteFactory` / `IDWriteTextLayout`）、`TSF` / `IMM32` 输入法候选窗与组合串、Win32 `HMENU`/快捷键表、剪贴板、`UIAutomation` Provider。

---

## 2. 已核实的上游接口契约与接缝不变量

当前已固定并验证四个只读上游权威提交（见 [`.github/workflows/ci.yml`](../.github/workflows/ci.yml) 与 [`src/upstream_contract_test.mbt`](../src/upstream_contract_test.mbt)）：
- `fluxionlab/delta`：`8f9c0c3b87becc9a44f4f33887925f31508796d1`
- `fluxionlab/layout`：`4639a577273d97fd9635fa73a875f631819d268f`
- `fluxionlab/locus`：`d160a940a47f9b01c1176d46c8dadd35060de174`
- `fluxionlab/headless`：`4fa3d376d356329b16a87aff033698e76258a66f`

### 2.1 `@delta` 显式父子作用域、帧级批处理与 `Scoped*` 回调收口

- 每个 UI 线程持有独立的 `@delta.Runtime::new()` 与共享的 `@delta.QueueScheduler::new()`；外部输入事件到达时在 `rt.batch(() => ...)` 中更新响应式信号，随后在帧构建入口调用 `scheduler.flush()` 一次性排空结构与属性副作用。
- **动态子节点与延迟回调必须使用 `rt.try_create_child_scope(owner=parent)`**：
  - `RxList::on_change` 或条件分支在异步/延迟刷清时，`rt.current_scope()` 已不在外层组件构建栈内。统一调用 `rt.try_create_child_scope(owner=parent)` 创建行或分支的独立子作用域。
  - 当 `parent` 处于已销毁或**正在销毁（`DISPOSING`）**状态时，`try_create_child_scope` 返回 `None` 且不污染存活计数；此时必须立即放弃节点、绑定与监听器的分配（切勿仅凭 `scope.is_alive()` 判断，兄弟清理回调期间 `is_alive()` 可能尚未翻转）。
- **作用域安全回调容器（`@delta.ScopedAction` / `@delta.ScopedCallback` / `@delta.ScopedCell`）**：`src/app/blueprint.mbt`（`TextBuilder`、`ButtonBuilder`，在 `scope=None` 死作用域路径显式绑定已销毁 `ctx.owner` 构造非活跃空槽）与 `src/widgets/`（`SplitPane`、`ScrollView`、`OverlayLayer`、`ContextMenu`、`Popover`、`Tooltip`）统一采用 `@delta.Scoped*` 容器托管回调闭包，随 `OwnerScope` 销毁自动置空并拒绝销毁后复活，消除手工 `Ref[(...) -> ...?]` + `scope.on_cleanup` 样板。
- 动态列表协调按稳定且唯一的**业务 key** 处理 `ListPatch`（`Reorder` 移动存续实例并保持焦点与 IME 组合态；`SetAt` 同 key 更新数据源、换 key 重建子作用域；`Splice`/`Clear`/`ReplaceAll` 仅为新增项建子作用域、对真正移除项执行一次 `scope.dispose()`）。

### 2.2 `@layout` → `@locus` 几何补丁交接、零拷贝帧视图与双矩阵运动学

`src/seam/`（[`src/seam/pkg.generated.mbti`](../src/seam/pkg.generated.mbti)）固化了 `@layout -> @locus` 的单一权威接缝实现（`apply_layout_patches`、`hide_scene_node_and_clear_text`、`layout_shaped_text_to_locus`，其中 `layout_shaped_text_to_locus` 直接委托 `@layout.ShapedTextId::to_pool_index()` 消除手写上限常量），由 `editor`、`virtual`、`widgets` 与 `app` 共同消费，消除多副本补丁漂移。下行帧提交路径（`src/wire/codec.mbt` 与 `src/app/session.mbt`）已接通 `@locus` 零拷贝视图 API：`AppSession::render_frame_wire` 与 `dispose` 直接消费 `self.wire_encoder.encode_view(display_frame) : ArrayView[Byte]` 经 `@wire.encode_frame_commit_byte_view` 写入 `"PRMF"` 帧封套（零临时 `Bytes` 堆分配与二次拷贝），`src/wire/` 同时公开 `encode_frame_commit_view(... : BytesView)`，且 `decode_frame_commit` 先在零拷贝 `BytesView` 子切片上通过 `@locus.decode_frame_view` 完成校验与解码。

- **显式窗口根约束**：窗口根布局节点使用 `@layout.flex_column().with_size(@layout.px(viewport_w), @layout.px(viewport_h))`（否则包裹内容的自动尺寸根不会撑满窗口），在窗口尺寸或缩放比变化时更新并传入 `scale_factor`。
- **64 位代数安全关联**：把目标场景节点的 `scene_node_id.to_u64()`（高 32 位代数 + 低 32 位槽位）存入布局节点的 `user_tag`。经 `@seam.apply_layout_patches` 消费 `LayoutPatch` 时：
  - `Upsert(user_tag~, frame~, ..)`：将未滚动父内容框 `frame.rect()`、`frame.content_size()`、`frame.first_baseline()` 与经 `@seam.layout_shaped_text_to_locus` 转换后的 `ShapedTextId` 经 `scene.apply_layout_by_user_tag(...)` 写入场景图，并确保节点 `visible = true`。注意：仅调用 `tree.set_user_tag(node, new_tag)` 换绑时，即使几何未脏，下一次 `compute` 也会发出一条 `0` 次重测量的 `Upsert` 同步新映射。
  - `Remove(node_id~, user_tag~)`：必须用 `tree.is_alive(node_id)` 区分**隐藏（`Display::None`）**与**销毁**！若 `tree.is_alive(node_id)` 为真，组件逻辑实例仍存活，调用 `@seam.hide_scene_node_and_clear_text(scene, target)` 将节点置 `visible = false` 并用 `scene.set_shaped_text(target, @locus.ShapedTextId::none())` 显式腾退该场景节点的旧文本持有（注意：`apply_layout_by_user_tag` 省略 `shaped_text` 参数会保留旧句柄，清空必须显式传 `none()`）；若 `is_alive` 为假，调用 `scene.remove_node(target)`。
- **双矩阵分裂律（`W_self` vs `W_children`）与滚动容器**：
  - `@layout` 输出的 `frame.rect()` 始终是**未扣除父级滚动偏移**的父内容局部坐标。
  - 滚动偏移只写入滚动容器场景节点的 `scene.set_scroll_offset(scroll_node, Vec2::new(sx, sy))`（用 `frame.content_size()` 钳制合法滚动范围），**严禁**再手动从子节点 `rect` 中减一次 `scroll_offset`。
  - `@locus.SceneGraph` 自动以 `W_self` 绘制与裁剪滚动容器自身的背景、圆角边框与阴影（容器自身绝不随内容滚走），并以 `W_children = W_self * Translate(-sx, -sy)` 变换所有后代节点。

### 2.3 共享 `ShapedTextId`（`1..2147483647`）多持有者账本与 `prism_image_pool` 图像生命周期

`@layout.ShapedTextId` 底层为 `UInt64`（`0UL` 为空），`@locus.ShapedTextId` 底层为有符号 `Int32`（`<= 0` 为空）。双端原生字形池分配 ID 时**必须严格限定在正 31 位整数区间 `1..2147483647`**（满载回绕时跳过仍存活的 ID，绝不截断高位）。

同一塑形段落句柄可同时被四处持有，宿主资源池（`platforms/shared/prism_text_pool.{h,c}`）必须按来源分开记账，**禁止在单一回调中直接销毁原生文本对象**：

1. **布局树持有（`layout_hold`）**：`TextMeasurer::measure` 返回句柄时记入布局树持有；`@layout` 在该树内测量缓存、探测结果与采纳框全部释放某 ID 后，于 `compute` 返回前回调一次 `TextMeasurer::release(id)`（窗口销毁且不再执行下一次 `compute` 时，必须显式调用 `engine.release_retired_shaped_texts(measurer)` 排空尾账）。
2. **场景图持有（`scene_hold`）**：场景节点绑定有效 `ShapedTextId` 时持有；当该图内最后一个持有该 ID 的存活节点换绑或移除（且同帧排空前未被重获，见 `A -> B -> A` 撤销语义）时，由每帧末及 `scene.dispose()` 后的 `scene.drain_retired_shaped_texts()` 排空通知。
3. **待确认帧与在途 GPU 绘制持有（`frame_hold` / `gpu_hold`）**：生成绘制流交给原生宿主时，为本帧 `DrawTextRun` 引用的 ID 增加在途持有；只有当该帧完成光栅化/GPU 命令缓冲结束，且 `layout_hold == 0 && scene_hold == 0` 时，宿主才物理调用 `CFRelease`（CoreText）或 `IUnknown::Release`（DirectWrite）回收对象。

对于 `DrawImage` 引用的位图资源，Prism 实现了跨 **MoonBit (`src/app/`) ↔ 线缆 (`src/wire/` `"PRMI"` v1) ↔ 原生 C-ABI (`src/spine_native/`) ↔ 共享图像池 (`platforms/shared/prism_image_pool.{h,c}`) ↔ 双端原生解码器（macOS ImageIO / Windows WIC）** 的完整闭环：

1. **MoonBit 公开图像 API 与作用域自动回收**：业务代码可通过 `ViewCtx`（绑定当前 `@delta.OwnerScope` 自动清理）、`AppSession`、`DesktopRuntime`、`DesktopApp` 或 `VirtualHost` 注册、更新与释放图像，支持三种来源：① 直通非预乘 RGBA8 内存字节（`register_image_rgba8` / `update_image_rgba8`，严格校验正宽高、步幅对齐、溢出与字节长度）；② PNG/JPEG 编码字节（`register_image_encoded` / `update_image_encoded`）；③ 本地文件路径（`register_image_file` / `update_image_file`，拒绝空串或内嵌 NUL）。支持自动分配正 31 位 `@locus.ImageId`（`1..2147483647`）或指定 ID；`ImageRegistry` 不持有闭包字段（零 Perceus RC 引用环风险），组件卸载（`OwnerScope::on_cleanup`）、显式 `release_image` 或窗口销毁时可靠发射释放增量。
2. **8 字节对齐 `"PRMI"` v1 增量通道与双端直通 RGBA8 解码**：图像增量与 `A11yUpdate`（`"PRMA"`）/`MenuUpdate`（`"PRMM"`）对称，在每次 `on_frame_commit` **之前**经 `prism_window_image_vtable_t` 发射至宿主；更新既有 `ImageId` 时自动标记场景脏区强制非空重绘，并由 `prism_image_pool` 原子释放旧条目（回收旧 `CGImageRef` / `ID2D1Bitmap`）后写入新像素。macOS 经 `-framework ImageIO`（`CGImageSourceCreateWithData` / `CGImageSourceCreateWithURL`）解码 PNG/JPEG/文件并将半透明像素反预乘为直通 RGBA8；Windows 复用 `windowscodecs.lib`（`IWICImagingFactory` + `GUID_WICPixelFormat32bppRGBA`）输出直通 RGBA8。损坏数据、不支持格式或不存在路径仅递增 `image_decode_errors` 安全恢复不崩溃；渲染未注册 `ImageId` 时安全跳过返回 `PRISM_OK`。`workspace_app_root` 直接在 MoonBit 中注册 `WORKSPACE_SHOWCASE_IMAGE_ID`（`1001`）16×16 徽标，使 macOS/Windows `prism_demo_app` 无需手工 C 预注册即可渲染清晰图标，销毁时严格验证 `image_live == 0` 与 `cg_image_live == 0` / `d2d_bitmap_live == 0`。

### 2.4 `@headless` L2 无头算法原语统一复用

Wave 2 已移除 `prism` 内部重复维护的 L2 纯算法副本，在保持 100% 既有公开 API 兼容的前提下统一委托至 `fluxionlab/headless`：

- **`src/virtual/`**：`src/virtual/fenwick.mbt` 委托 `@headless.FenwickHeights`、`@headless.sanitize_size`、`@headless.sanitize_non_negative` 与 `@headless.validate_reorder_info`；`VirtualList` 锚点滚动对齐委托 `@headless.compute_anchor_scroll_adjustment`；`src/virtual/virtual_tree.mbt` 委托 `@headless.TreeKeyProjection[T, K]` 驱动树节点到扁平可见流 `RxList[K]` 的增量 `ListPatch` 投影，保留迭代输入转换、轻量 `root_keys()` 镜像、`contains_key` 区分查询与 `tree_pinned_keys` 共享固定行集合语义。
- **`src/widgets/overlay.mbt`**：删除手写轴向翻转与夹紧求解器，薄适配器经 `@headless.compute_overlay_layout`（`MainAxisFitPolicy::Shift`、`FlipAxisPolicy::Both`、平滑边距收敛与非有限锚点/负 `offset` 净化）求解浮层坐标与夹紧标志。
- **`src/editor/utf16.mbt`**：删除近 800 行重复 UAX #29 扩展字素簇表与分词状态机，全面委托 `@headless` 根门面权威实现，在薄包装层保留簇内向前回退先 `snap_grapheme_down` 与行界判定一致性。

---

## 3. 持久背板局部重绘、实时缩放与高刷合成

### 3.1 为什么必须使用持久背板（Persistent Backing Texture）？

在 macOS `CAMetalLayer`（`nextDrawable`）与 Windows DXGI Flip Model 交换链（`DXGI_SWAP_EFFECT_FLIP_SEQUENTIAL` / `FLIP_DISCARD`）中，每一帧取出的交换链后备缓冲包含的是数帧前的旧画面或未定义内容。而 `@locus.render_frame` / `render_frame_wire` 在局部更新（例如 4K 屏幕上 `2 × 18` 像素的文本光标闪烁，或鼠标移过单个按钮）时，**只输出受影响脏矩形集合 `damage_rects()` 及与之相交的绘制指令**。

若直接在交换链缓冲上重放局部指令，脏区之外的窗口区域会闪烁或黑屏。因此双端宿主必须遵循以下标准合成管线：

1. **跳过真正的空帧**：仅当 `DisplayFrame::is_noop()` 为真（`!has_damage() && !has_ops()`）时，跳过本帧 GPU 光栅化与交换链呈现（仍须正常排空退役文本队列）。
2. **注意「仅损伤无指令」帧**：当删除窗口或区域内最后一个可见图元时，`has_ops()` 为假（`is_empty() == true`），但 `has_damage()` 为真（`is_noop() == false`）！宿主**必须**进入背板清除该脏区并呈现，否则被删图元会留下幽灵残影。
3. **单次并集裁剪与零重复混合**：
   - 宿主为每个窗口维护一张与物理像素尺寸（`ceil(logical_w * scale_factor) × ceil(logical_h * scale_factor)`）匹配的持久渲染目标纹理（Metal `MTLTexture` / CoreGraphics 位图背板，或 Direct3D/Direct2D 目标位图；注意在无外接显示器的无头 `macos-latest` CI 中应直接渲染至离屏 `MTLTexture`——若虚拟化环境 `MTLCreateSystemDefaultDevice()` 返回 `nil` 则自动回退 `CGBitmapContext` 持久位图背板，避免无显示器下阻塞于 `CAMetalLayer.nextDrawable`）。
   - 将本帧所有 `damage_rects()` 构造为**精确不重叠的裁剪区域并集**（如多 Scissor Pass 且每块互不重叠，或 Stencil/Region Clip 并集），先将脏区并集清除为窗口底色/透明通道，再按原始拓扑顺序重放 `RenderOp` 状态栈（`PushTransform`/`PushClip*`/`PushOpacityLayer`/`Draw*`/`Pop*`）。**严禁**对互相重叠或共享边界的候选区域重复叠加混合半透明图元。
   - 最后将更新后的持久背板拷贝（Blit）或呈现至当前交换链缓冲（在支持 `Present1` DirtyRects 的 Windows DXGI 路径上可同步附带脏矩形提示降低合成带宽）。
4. **全视口失效触发时机与无损 17 类指令光栅化**：窗口首次挂载、客户区逻辑尺寸变化、跨屏幕 DPI `scale_factor` 变化、GPU 设备/纹理丢失重建（`DXGI_ERROR_DEVICE_REMOVED`）或拒帧重同步时，调用 `scene.mark_full_viewport_dirty()` 重建持久背板并全量绘制一帧，确认生效后立即恢复局部脏区增量模式。`platforms/shared/prism_wire.{h,c}` 无损解码 `@locus` 全部 17 类绘制与状态栈指令（含线性/径向渐变、三次/二次贝塞尔 `VectorPath` 填充与描边、`PushClipPath` 路径裁剪、高斯模糊内外 `BoxShadow`、`DrawImage`、圆角矩形、文本运行与不透明度层），macOS（Metal + CoreGraphics）与 Windows（Direct2D/D3D11 + WARP）均完成原生像素级光栅化。在 Windows D3D11/WARP 路径上，背板尺寸缩回或销毁图形设备前执行 `d3d_context->ClearState(); d3d_context->Flush();`，及时排空延迟销毁队列以避免跨轮堆页残留。

### 3.2 双模式原生宿主外壳（屏幕可见 VSync 交互 + 离屏自动化）与独立 `prism_demo_app`

macOS 与 Windows 原生宿主同时支持两种运行模式，共享同一套协议桥接与光栅化管线：

- **屏幕可见交互窗口模式（Onscreen VSync Interactive）**：
  - **macOS**：`NSWindow` + `CAMetalLayer`（通过 `CADisplayLink` / 回退 `NSTimer` 驱动 VSync 帧合并呈现与 `NSTimer` 光标闪烁，支持系统/深浅色外观切换及无 Metal 设备时自动回退 `CGBitmapContext`）；独立入口 [`platforms/macos/prism_demo_app.m`](../platforms/macos/prism_demo_app.m) 默认挂载 `PRISM_APP_KIND_CUSTOM`（旗舰 `workspace_app_root`）。
  - **Windows**：Win32 `HWND` + DXGI Flip Model 交换链（`Present1` 脏矩形呈现，无 DXGI/硬件时自动回退 WARP 或 WIC/GDI），配对 VSync 帧合并调度与 `SetTimer` 光标闪烁，支持 `DWMWA_USE_IMMERSIVE_DARK_MODE` 深浅色标题栏；独立入口 [`platforms/windows/prism_demo_app.cpp`](../platforms/windows/prism_demo_app.cpp) 默认挂载 `PRISM_APP_KIND_CUSTOM`。
  - **高频事件 VSync 合并、首帧平台标识与单调时钟联动**：
    - 高频输入事件（如鼠标连发移动/滚轮）在帧间隔内经 `prism_window_dispatch_event_only_wire` 入队合并，等到下一 VSync 节拍再一次性提交渲染（实测 `100 -> 1` 帧合并）；窗口创建经 `prism_window_create_app_with_platform` / `prism_window_create_with_platform` 在挂载 Frame 0 前写入真实平台标识（macOS `Cmd` / Windows `Ctrl`），杜绝首帧平台误判。
    - 宿主维护单调毫秒时钟（macOS `clock_gettime_nsec_np(CLOCK_UPTIME_RAW)`、Windows `GetTickCount64()`）并桥接 `prism_window_advance_clock` 与 `prism_window_has_active_timers`：**空闲唤醒派发任何输入事件之前必须先同步单调时钟**（防止空闲期间冻结的旧 `clock_ms` 导致 500ms 延迟 `Tooltip` 提前在 16ms 瞬时弹出）；在 VSync 帧步进中若 `advance_clock` 返回 `0` 且无其它 `needs_frame` 脏位，严格跳过 `render_frame_wire`（500ms 等待期零空报文）；仅在 `has_active_timers == 1` 时维持 VSync 驱动，动画与悬停提示到期收敛后自动恢复 0Hz 空闲。
    - 双端启动器（`prism_demo_app` 及外部打包应用）在初始化后调用 `prism_bridge_query_initial_window_config` 读取 MoonBit 通过 `@spine_native.set_initial_window_config(...)` 声明的初始窗口标题、逻辑宽高、最小/最大尺寸、外观模式、VSync 合并与光标闪烁间隔，同时保留显式 CLI 参数的更高优先级。
- **离屏自动化模式（Headless/Offscreen CI）**：供 `test_macos_host.m` 与 `test_windows_host.cpp` 在无显示器的三平台 CI 中确定性执行逐像素回读、输入法/拖放/无障碍验证及 200 轮长稳压测；独立 `prism_demo_app` 亦提供 `--smoke-exit-after-frames N`、`--blink-ms`、`--backend`、`--dark/--light/--system` 等参数在 CI 中实测真实主循环呈现与零泄漏退出。

### 3.4 macOS 三层翻转三明治合成、非激活子 `NSPanel`、硬件视频槽与多窗口控制器

在保持既有单窗口 `prism_macos_host_run_loop` 与单平面路径 100% 向后兼容的前提下，macOS 原生宿主完整落地了重度混合桌面所需的四项能力：

1. **三层翻转 `NSView` 三明治与帧后 `"PRMS"` 槽位容器（`platforms/macos/prism_macos_host.{h,m}`）**：
   - 启用 `enable_split_overlay_plane = 1` / `enable_native_slots = 1`（或运行时调用 `prism_macos_host_set_split_overlay_plane` / `prism_macos_host_ensure_slot_view`）后，窗口内构成三层翻转（`isFlipped == YES`）视图栈：**Layer 0** `PrismHostView` 光栅化基底面；**Layer 1** `PrismNativeSlotContainerView` 为每个 `slot_id` 维护独立裁剪子容器 `PrismSlotClipView`（`wantsLayer = YES`、`masksToBounds = YES`，不污染外部子视图自身的 `CALayer`），暴露 `prism_macos_host_ensure_slot_view`、`prism_macos_host_attach_external_view`、`prism_macos_host_detach_external_view`、`prism_macos_host_set_slot_observer` 与面向嵌入式子视图的非重入去重预按键询问 `prism_macos_host_try_handle_key_equivalent`（消费快捷键时仅置脏异步唤醒，将焦点拉回/槽位同步/生命周期排空与渲染推迟至退栈后安全点）；**Layer 2** `PrismOverlayHostView`（预乘 Alpha `bg_a = 0`、`CAMetalLayer.opaque = NO`、CG 回退透明绘制）经 `NSWindowAbove` 锚定在 Layer 1 之上，专门光栅化 `on_overlay_frame_commit`（与基底面共享四方文本池/图像池并锁步完成 `ack_overlay_frame`/`reject_overlay_frame`，`is_noop` 时 0Hz 零绘制），重写 `-hitTest:` 调用 `prism_bridge_window_hit_test_overlay` 实现浮层外点击、悬停、滚轮无损穿透，并维护 `NSTrackingArea` 在命中活跃浮层时拦截 `mouseMoved:` / `cursorUpdate:` 强制维持 Prism 浮层光标，防止底层外部子视图篡改光标。
   - 所有槽位几何、裁剪交集、`cornerRadius`、`z_order` 与观察回调严格延迟到 `on_frame_commit` / `on_overlay_frame_commit` 返回并确认后执行（`in_host_callback == 0`），杜绝 `PRISM_ERR_REENTRANCY`。
   - 通过 `NSWindow.firstResponder` KVO（带 `in_focus_sync` 防振荡守卫）实现焦点双向同步：进入 Layer 1 外部视图时向 MoonBit 派发 `HostEvent::ExternalFocusChanged(slot_id, true)` 使自绘编辑器失焦停闪；MoonBit 侧调用 `ViewCtx::request_focus_native_slot(slot_id)` 清零内部焦点并在帧后安全点将 `firstResponder` 正向交还外部视图且零拉回震荡；点击 Layer 0、MoonBit 聚焦内部控件或调用 `prism_macos_host_focus_base_view` 时自动拉回 `[window makeFirstResponder:baseHostView]`；对 `read_only` 文本节点不激活 `NSTextInputContext` 与 530ms 闪烁、仅按可编辑及 `can_redo()` 条件分流标准编辑快捷键（放通 `Cmd+A/C`）。
2. **非激活无边框透明子 `NSPanel` 与外部点击收起（`prism_macos_host.{h,m}` + `src/wire/` + `src/app/`）**：
   - `prism_macos_host_create` 作为每个 `window_handle` 向 `prism_bridge_window_set_lifecycle_callbacks` 注册的单一权威，维护 FIFO 延迟生命周期队列（兼容 ABI v1/v2/v3）：在帧/事件回调返回后安全执行 `open_child_popup`、`update_child_popup_frame`、`set_window_title` 与 `focus_native_slot`，并将 `open_window(spawn_token)` / `raise_window` / `close_window` 经 `prism_macos_host_set_lifecycle_delegate` 委托给多窗口控制器。
   - 子弹窗采用 `PrismChildPopupPanel : NSPanel`（`NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel`、`becomesKeyOnlyIfNeeded = YES`、`opaque = NO`、`backgroundColor = clearColor`、`hasShadow = YES`）经 `addChildWindow:ordered:NSWindowAbove` 挂载，精确将父窗翻转逻辑矩形转换为全局屏幕左下角坐标（支持超出父窗底边展开），弹出/更新期间绝不抢夺父窗 `keyWindow` 或打断父窗 CJK IME `markedText` 组合态，随父窗移动/缩放/关闭联动回收。
   - 通过 `prism_macos_host_set_child_popup_anchor_rect` 注册豁免锚点矩形，并安装本地鼠标监听（按 `[event window]` 归属校验，覆盖 Layer 1 外部原生 `NSView`、跨窗口重叠区域与父窗外点击），在命中弹窗与锚点之外时向父窗 MoonBit 派发固定 56 字节 `HostEvent::ChildPopupDismissRequested(popup_id)`（tag `31`），直达作用域安全的 `ViewCtx::on_child_popup_dismiss` 回调。
3. **零 CPU CG 拷贝硬件加速视频表面槽（[`platforms/macos/prism_macos_video.h`](../platforms/macos/prism_macos_video.h) / `prism_macos_video.m`）**：
   - 暴露 `prism_macos_host_submit_video_cvpixelbuffer`、`prism_macos_host_submit_video_nv12`、`prism_macos_host_submit_video_nv12_with_matrix`、`prism_macos_host_set_video_color_matrix` / `get_video_color_matrix`（`PRISM_MACOS_VIDEO_COLOR_MATRIX_BT709 = 0` 默认兼容、`PRISM_MACOS_VIDEO_COLOR_MATRIX_BT601 = 1`）与 `prism_macos_host_set_video_contents_gravity`（默认 `kCAGravityResizeAspect`，支持 `ResizeAspectFill` 与 `Resize`），头文件内置 `#ifdef __cplusplus extern "C"`。
   - 内部基于 `IOSurface` 支撑的可复用 `CVPixelBufferPool` 严格区分 `full_range == 0` -> `'420v'`（video-range）与 `full_range != 0` -> `'420f'`（full-range），通过 `CVMetalTextureCache`（`R8Unorm` + `RG8Unorm` / `BGRA8Unorm`）与支持 `BT.601`/`BT.709` 矩阵切换的 Metal YUV→RGB 着色器直接 GPU 合成，同步写入 `CVBufferSetAttachment`（`kCVImageBufferYCbCrMatrix_ITU_R_601_4` / `_709_2` 及对应 `ColorPrimaries`/`TransferFunction`；`submit_video_cvpixelbuffer` 优先识别输入 buffer 附件、缺失时回退槽位矩阵）供 `IOSurface` 回退层一致识别，全程零 `CGImageRef` / `CGBitmapContext` 位图拷贝，链接 `-framework CoreVideo -framework AVFoundation -framework IOSurface`。
4. **应用级多窗口控制器与安全点外部排空（[`platforms/macos/prism_macos_app.h`](../platforms/macos/prism_macos_app.h) / `prism_macos_app.m`）**：
   - `prism_macos_app_t`（`create`/`destroy`/`create_window`/`attach_window`/`detach_window`/`close_window`/`window_count`/`run`/`pump_once`/`stop`/`set_terminate_hook`/`set_pump_hooks`/`set_open_window_hook`/`set_open_window_with_token_hook`/`is_busy`/`schedule_external_drain`，头文件支持 `extern "C"`）管理同进程多个并发窗口、`spawn_token` 透传、`RaiseWindow` 置顶与 `keyWindow` 菜单栏切换，完整兼容 `PRISM_MACOS_WINDOW_MODE_HEADLESS`（全程零窗口上屏、不抢焦点）。
   - `prism_macos_host_is_busy` 与 `prism_macos_app_is_busy` 统一覆盖四维忙态（`prism_bridge_is_in_dispatch()` C -> MoonBit 正向栈、`in_host_callback`、`in_lifecycle_drain`、`in_window_close_delegate`）；跨线程 `prism_macos_app_schedule_external_drain` 通过全局互斥存活表 + `in_flight` 条件变量防析构 UAF，在 `app_wake_source_perform` / `pump_once` 安全点先运行 `pre_tick_fn` 并原子摘取单轮有界快照排空，随后在同一次唤醒周期内完成脏窗渲染。
   - 通过主 RunLoop `kCFRunLoopCommonModes` 的 `CFRunLoopSourceRef` 对接 `prism_register_wake` / `prism_request_frame`（后台 `pthread` 仅原子标脏并信号唤醒，销毁前先 `prism_bridge_unregister_wake` 排空在途回调）；经 `prism_macos_host_set_lifecycle_delegate` 协同 `open_window(spawn_token)`/`raise_window`/`close_window`；在 `windowShouldClose:` 路由 `HostEvent::CloseRequested` 异步关闭拦截（veto 返回 `NO`，批准放行后经 `macos_finalize_closed_session` 统一收口并跳过 `ack`/`query` 杜绝 `PRISM_ERR_STALE_WINDOW`，关闭非最后窗口不提前终止运行循环）；提供 `applicationShouldTerminate:` 与外部 Pre/Post Tick 钩子。

### 3.3 桌面窗口实时缩放（Live Resize）与多显示器 DPI 切换

- **消除缩放黑边与拉伸伪影**：macOS 用户拖拽窗口边缘（`inLiveResize` / `setFrameSize:`）与 Windows 进入模态缩放循环（`WM_SIZING` / `WM_SIZE`，此时外部主消息循环可能阻塞在 `DefWindowProc` 内）时，宿主必须在窗口尺寸回调驱动下**当场同步完成一次 `layout -> scene -> backing resize -> synchronous draw & present`**（macOS 可开启 `CAMetalLayer.presentsWithTransaction = YES` 仅在 Live Resize 期间与 WindowServer 同步事务，平时保持异步高刷）。
- **Per-Monitor DPI v2 与像素网格对齐**：
  - macOS 监听 `windowDidChangeBackingProperties:`（`backingScaleFactor` 1.0 ↔ 2.0），Windows 启用 `DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2` 并处理 `WM_DPICHANGED`（按系统建议的 `LPRECT` 更新窗口位置与物理尺寸，防止跨屏拖拽乒乓振荡）。
  - 向 `@layout.LayoutEngine::compute(..., scale_factor=scale)` 与 `@locus.DisplayListConfig::with_pixel_snap(scale)` 传入一致的 `scale_factor`，利用累积边缘像素对齐消除分栏线与相邻表格单元格在 `1.25x` / `1.5x` / `2.0x` 缩放下的 `1px` 亚像素裂缝。

---

## 4. 字体塑形、桌面键盘焦点环与原生输入法（IME）

### 4.1 `CoreText` 与 `DirectWrite` 坐标及 UTF-16 对齐

MoonBit Native 运行时的 `String` 内存布局天然是 **UTF-16 代码单元数组**（`uint16_t*`，通过 `Moonbit_array_length(str)` 读取 UTF-16 代码单元长度，支持内嵌 `\0` 与 Emoji 代理对 `Surrogate Pair`），且 `@layout` 的 `TextLayoutQuery`（`caret_rect`、`selection_rects`、`hit_test_point`）统一采用 `Int32` UTF-16 偏移：

| 平台引擎 | UTF-16 桥接优势 | 坐标系与基线注意事项 |
| --- | --- | --- |
| **macOS CoreText** (`CTFramesetter` / `CTFrame` / `CTLine`) | 直接用 `CFStringCreateWithCharacters(NULL, chars, len)` 构造 `CFStringRef`，`CFRange` 偏移与 MoonBit UTF-16 偏移 **1:1 严格一致** | CoreText 排版局部坐标系为**左下角原点、`+Y` 向上**！无论在测量首末行基线、`CTLineGetOffsetForStringIndex` 计算光标框、`NSTextInputClient` 的 `characterIndexForPoint:` 点选命中，还是在位图/纹理上下文绘制字形时，必须统一翻转 Y 轴至 `@layout`/`@locus` 的**左上角原点、`+Y` 向下**，保证绘制字形与光标点击命中像素级重合 |
| **Windows DirectWrite** (`IDWriteFactory` / `IDWriteTextLayout`) | Windows `WCHAR` 即 `uint16_t`，直接传入 `CreateTextLayout((const WCHAR*)chars, (UINT32)len, ...)` 并显式配置系统/有效 BCP-47 Locale，与 `HitTestPoint` / `HitTestTextPosition` 的 UTF-16 索引 **1:1 零转换对齐** | DirectWrite 原生即为左上角原点、`+Y` 向下；通过 `GetLineMetrics` 读取 `baseline` 计算 `first_baseline` / `last_baseline`。在无独显的 Windows CI 服务器上，Direct2D/D3D 设备初始化遇到硬件适配器不可用时须自动回退 `D3D_DRIVER_TYPE_WARP` |

### 4.2 窗口级键盘导航、鼠标悬停与原生 IME 协同

1. **指针悬停、捕获与系统光标**：
   - 桌面鼠标在未按下时持续产生 `Move`（离开窗口客户区时宿主显式触发 `router.pointer_leave_viewport(scene, pointer_id)`，彻底清除边缘残留 Hover 高亮）。
   - 分栏条拖拽、滚动条拖拽与文本划选按下时调用 `router.set_pointer_capture(pointer_id, node_id)` 并同步请求操作系统窗口级鼠标捕获（Windows `SetCapture` / macOS 拖拽事件跟踪），使鼠标移出窗口边界时仍能平滑拖拽并在松开或失焦（`WM_CAPTURECHANGED`）时可靠释放。
   - 当滚轮滚动或动画导致静止鼠标下方节点变化时，帧更新后调用 `router.sync_hover(scene)`，并将当前最深命中节点声明的光标语义（箭头 `Arrow`、文本 `IBeam`、分栏 `ResizeEW`/`ResizeNS`、手型 `PointingHand` 等）同步给宿主切换原生鼠标指针；此外 `AppSession::render_frame_wire` 在布局补丁非零（`patch_count > 0`）时自动对所有已注册的 `@app.scroll_view` 调用 `sync_content_size_from_layout()`，确保动态子内容变化后滚轮边界即时生效。
2. **焦点环（FocusRing）、焦点陷阱（FocusTrap）与快捷键**：
   - 每个窗口维护当前键盘焦点节点与焦点作用域栈。`Tab` / `Shift+Tab` 按可聚焦组件的逻辑树顺序循环推进；打开模态对话框或弹出菜单时压入 `FocusTrap` 限制焦点逃逸，关闭时自动将焦点归还触发控件。
   - 键盘事件先经过快捷键/菜单加速键匹配，未消费时发往当前焦点组件并沿逻辑/场景祖先链冒泡；当焦点所在列表发生同 key `Reorder` 或窗口滚动离屏时，必须显式保留焦点身份（不可退化丢失焦点或吞掉正在输入的字符）。在 Windows 宿主中，`WM_KEYDOWN` / `WM_SYSKEYDOWN` 处理 `AltGr`（`Ctrl+Alt` 且无 `Meta`）组合键后查询 `prism_bridge_window_last_key_handled`：若被显式注册的 `Ctrl+Alt+<key>` 快捷键消费，则抑制紧随的 `WM_CHAR` 避免向焦点编辑器重复插入字符（并在非 `AltGr` 按键、`WM_KEYUP` 与 `WM_KILLFOCUS` 时清零抑制标志）；未被快捷键消费的 `AltGr` 国际字符仍正常放行插入。
3. **自绘文本编辑器的内部滚动、多击选区、ZWJ 字素簇与原生 IME 闭环（`NSTextInputClient` & `TSF` / `IMM32`）**：
   - `TextEditorState` / `TextEditorView` 支持单行横向与多行纵向内部滚动（随光标与选区自动滚入视口）、双击按词选取、三击按行选取、ZWJ 扩展字素簇安全移动/删除、撤销/重做栈与系统剪贴板；右键上下文菜单 `ContextMenu` 与悬停 `Tooltip` 的文字标签均统一经 `@layout` 测量塑形为有效 `DrawTextRun` 并附带柔和模糊 `BoxShadow` 渲染。
   - 自绘输入框获焦时激活窗口输入法上下文，失焦或切换编辑节点前主动结束/取消未提交的组合态。
   - **组合态保护（Marked Text / Composition String）**：在用户拼写中文/日文候选词期间（macOS `setMarkedText:selectedRange:replacementRange:`，Windows `WM_IME_STARTCOMPOSITION` / `WM_IME_COMPOSITION` 或 TSF Composition），编辑器在组合区间绘制组合下划线与内部子光标，并锁定编辑序号，禁止外部迟到的响应式回写打断或覆盖正在拼写的拼音/假名串；直到 `insertText:` / `GCS_RESULTSTR` 提交或取消后，再推进编辑版本号并按 UTF-16 边界校核光标。
   - **候选词弹窗精确定位**：操作系统随时同步查询当前输入光标或组合区间在屏幕上的矩形（macOS `firstRectForCharacterRange:actualRange:`，注意需从窗口左上角逻辑坐标翻转为 macOS 屏幕左下角全局坐标；Windows `ImmSetCandidateWindow` / TSF `GetTextExt` 客户区或屏幕物理像素坐标）。协调器直接通过 `@layout.LayoutEngine::caret_rect` 取得文本节点局部光标框，再经 `@locus.SceneGraph::local_to_world_rect` 自动叠加所有外层容器偏移、滚轮偏移 `W_children` 与仿射变换，实时返回精确坐标。在 Windows 宿主实现中，建议将 `WndProc` 对 `ImmGetCompositionStringW` / `ImmSetCandidateWindow` 的读取与定位封装为默认走真实 Win32 IMM32 API、无头测试可注入确定性组合串的轻量函数表，从而在未登录交互式中文桌面的 `en-US` `windows-latest` CI 运行器上也能 100% 确定性驱动完整中文组合消息序列与 DPI 候选框坐标校验。

---

## 5. MoonBit 1.0 Native C-FFI 边界与多平台编译约定

1. **单一最终导出归档原则**：
   - 同构核心包（`src/` 及各业务/协调子包）绝不写 `extern "C"`，确保 `native`、`js`、`wasm-gc` 三后端全部可编译测试。
   - Native 导出包放在 `src/ffi` 或 `src/*_native`，在 `moon.pkg` 中声明 `supported_targets = "native"` 与 `pkgtype(kind: "foreign_library")`，只通过可移植 ISO C11 函数表（vtable）桩与外部通信，不直接 `#include <Cocoa/Cocoa.h>` 或 `<windows.h>`，使 `moon test --target native` 与 `moon build --target native` 在 Linux、macOS、Windows 上均零平台头文件依赖编译通过。
   - MoonBit 的 C 导出不跨包传递：每个原生可执行程序/宿主动态库只链接**一份**最终入口归档（在入口包用 `#export_name` 导出平面 C 符号），并在 UI 主线程首次调用前执行且仅执行一次 `moonbit_init()`（切勿把两份独立 `foreign_library` 归档同时链入同一二进制以免 `moonbit_init` 符号冲突）。
2. **`#borrow` / `#owned` 引用计数铁律**：
   - 所有跨 `extern "C"` 传递的 `Bytes`、`String`、`FixedArray` 参数必须显式标注 `#borrow` 或 `#owned`。
   - **C → MoonBit**：绝不可把普通 `uint8_t*` 栈/堆裸指针强转为 `moonbit_bytes_t`（MoonBit 会往前读对象头导致内存越界崩溃）！必须调用 `moonbit_make_bytes_raw(len)` 分配真正的 MoonBit 字节对象并 `memcpy` 填充；若导出函数参数标为 `#borrow`，调用返回后（含错误分支）由 C 调用方配对执行 `moonbit_decref`。
   - **MoonBit → C**：C 回调借用 MoonBit 传入的连续帧缓冲或 `moonbit_string_t` 时，只能在本次调用栈内只读解码或复制（如 `CFStringCreateWithCharacters` / DirectWrite `CreateTextLayout`），严禁跨调用保存裸指针，也不得对借入指针调用 `moonbit_decref`。
3. **跨平台编译器语义与 Windows MSVC ABI 标志**：
   - 在 Windows 上，`moon build --target native` 使用 MSVC 工具链产出 COFF 静态归档 `<pkg>.lib`（精确路径可通过 `moon build --target native --output-json` 或 `_build/native/` 获取），其内嵌运行时对象依赖 MSVC `#pragma comment(lib, ...)` 自动链接系统库（如 `secur32.lib`、`Crypt32.lib`、`Bcrypt.lib`、`Pathcch.lib`、`ntdll.lib`、`ws2_32.lib`、`DbgHelp.lib`）。因此 `platforms/windows/` **必须使用 MSVC ABI 工具链**（`cl.exe`、`clang-cl` 或由 `ilammy/msvc-dev-cmd` 初始化的 CMake Visual Studio / Ninja+MSVC 生成器）编译链接，**严禁**混用 MinGW `gcc` 链接 `.lib`。
   - 编译自建 C 代码或定制编译单元时，在 Clang / GCC / `clang-cl` 下统一开启 `-fwrapv -fno-strict-aliasing -ffp-contract=off`（原生 MSVC `cl.exe` 对应开启 `/d2UndefIntOverflow /fp:precise`），确保有符号整数回绕与浮点确定性与 MoonBit 语义一致。

---

## 6. 已落地包拓扑、公开应用门面与可替换业务根发布规范

### 6.1 单向无环 11 包依赖拓扑

仓库已落地 **11 个 MoonBit 包**（10 个三后端同构包 + 1 个 `native` 专用 `foreign_library` 导出包）与 3 个原生平台目录：

```text
src/ (fluxionlab/prism: 极简同构根门面, 仅暴露 version(); for "test" 消费 delta/layout/locus/headless/app/wire)

src/seam/     ──▶ @layout, @locus
src/wire/     ──▶ @locus
src/focus/    ──▶ @delta, @locus
src/virtual/  ──▶ @delta, @layout, @locus, @headless, @seam
src/editor/   ──▶ @delta, @layout, @locus, @headless, @focus, @seam
src/widgets/  ──▶ @delta, @layout, @locus, @headless, @seam, @wire  (for "test" 消费 @virtual)
src/a11y/     ──▶ @delta, @locus, @focus
src/shell/    ──▶ @delta, @locus, @focus, @wire
src/app/      ──▶ @delta, @layout, @locus, @seam, @wire, @focus, @editor, @virtual, @widgets, @a11y, @shell
src/spine_native/ (supported_targets="native", foreign_library)
              ──▶ @layout, @app, @focus, @shell, @wire + spine_stub.c (ISO C11)
```

- `platforms/shared/`：`prism_wire.{h,c}`（无损 17 类 `@locus`、`"PRMI"` v1 图像增量、`"PRMS"` v1 原生槽位增量与 `ExternalFocusChanged`/`CloseRequested`/`ChildPopupDismissRequested` 事件编解码）、`prism_native_slot_tree.{h,c}`、`prism_text_pool.{h,c}`、`prism_image_pool.{h,c}`（含 `prism_image_pool_impl.h` 原子替换更新）、`prism_a11y_tree.{h,c}`、`prism_menu_tree.{h,c}`、`prism_spine_bridge.{h,c}`（含双平面浮层、跨线程唤醒、生命周期回调表、单调时钟、初始窗口配置与 `last_key_handled` 桥接）与 `test_c11_roundtrip.c`（严格 `-std=c11`，零 OS 头文件依赖，通过 `extern "C"` 兼容 C++17）。
- `platforms/macos/`：`prism_macos_text.{h,m}`、`prism_macos_a11y.{h,m}`、`prism_macos_menu.{h,m}`、`prism_macos_video.{h,m}`、`prism_macos_host.{h,m}`、`prism_macos_app.{h,m}`、`test_macos_host.m` 与独立交互入口 `prism_demo_app.m`（ARC、CoreText、ImageIO `CGImageSource` 解码、三层翻转 `NSView` 三明治与 `"PRMS"` 槽位容器、非激活无边框透明子 `NSPanel`、硬件 `CVPixelBuffer`/`IOSurface` NV12 视频槽、多窗口 `prism_macos_app_t` 控制器、双模式屏幕可见 VSync `CAMetalLayer`/CoreGraphics 与离屏持久背板、单调时钟联动与 0Hz 空闲收敛、全 17 类光栅化、`NSTextInputClient`、`NSMenu`、`NSAccessibility`、`NSDraggingDestination`；统一链接 `-framework CoreVideo -framework AVFoundation -framework IOSurface` 等系统框架）。
- `platforms/windows/`：`prism_windows_text.{h,cpp}`、`prism_windows_a11y.{h,cpp}`、`prism_windows_menu.{h,cpp}`、`prism_windows_dnd.{h,cpp}`、`prism_windows_host.{h,cpp}`、`test_windows_host.cpp` 与独立交互入口 `prism_demo_app.cpp`（MSVC C++17、Win32 DPI v2、DirectWrite、WIC `IWICImagingFactory` 解码、双模式屏幕可见 VSync DXGI/WIC 与离屏 Direct2D/D3D11 WARP 持久背板、单调时钟联动与 AltGr 快捷键 `WM_CHAR` 抑制、全 17 类光栅化、IMM32、`HMENU`/`HACCEL`、COM `IDropTarget`、`UIAutomation`）。

### 6.2 `src/app/` 正交公开应用门面、`.mount()` DSL、图像池 API 与 Perceus RC 清理不变量

业务层面向 [`src/app/facade.mbt`](../src/app/facade.mbt) 与 [`src/app/pkg.generated.mbti`](../src/app/pkg.generated.mbti) 编程，不接触任何内部测试桩或 wire 协议字节偏移：

- **应用与多窗口挂载**：`WindowConfig::new` / `WindowConfig::onscreen`（支持 `width`、`height`、`scale_factor`、`platform`、`title`、`min_width`/`min_height`、`max_width`/`max_height`、`appearance`、`vsync_coalescing`、`caret_blink_ms`）、`DesktopApp::new(platform?)`、`register_root` / `register_custom_root`（`APP_KIND_CUSTOM = 100`）、`open_window` / `open_custom`、`advance_clock` / `has_active_timers_or_animations` / `last_key_handled`、`dispatch_event`、`send_menu_command`、`send_a11y_action`、`close_window`、`window_diagnostics`、`is_runtime_clean`。
- **MoonBit 图像池公开 API**：`ViewCtx` / `AppSession` / `DesktopRuntime` / `DesktopApp` / `VirtualHost` 均提供 `register_image_rgba8`、`register_image_encoded`（PNG/JPEG）、`register_image_file`、`update_image_rgba8`、`update_image_encoded`、`update_image_file`、`release_image`、`has_image` 与 `image_count`，`ViewCtx` 注册的图像默认绑定当前 `OwnerScope` 并在子树卸载或关窗时自动回收原生位图/纹理句柄。
- **13 项 `.mount()` 零 `ignore(...)` Run-Once 构建器**：`box`、`text`、`static_text`、`button`、`split_pane`、`scroll_view`（布局补丁非零时自动同步内容尺寸）、`overlay_layer`、`text_editor`（自动联动 `FocusManager`、`IBeam` 光标与无障碍节点）、`virtual_list`、`virtual_table`、`virtual_tree`、`drop_zone`、`menu_bar`，均支持 `.mount() -> Unit` 零警告终结或绑定句柄使用，以及 `ViewCtx::{child_ctx, register_focus_node, register_shortcut, push_focus_trap, set_menu_bar}`。
- **旗舰桌面工作台 `workspace_app_root`**：作为 `APP_KIND_WORKSPACE` 与 `prism_demo_app` 默认业务根，同屏整合线性/径向渐变工具栏、贝塞尔矢量图标与 `PushClipPath` 裁剪图表卡片、由 MoonBit 直接注册 `WORKSPACE_SHOWCASE_IMAGE_ID`（`1001`）16×16 徽标的图像槽位、柔和模糊阴影浮层、带 `@layout` 真实文字标签的右键 `ContextMenu` 与 500ms 单调时钟悬停 `Tooltip`、单/多行自绘编辑器（横/纵内部滚动、双击选词与中文 IME）、`100,000` 行 `VirtualTable`、原生 `MenuBar`、文件拖放区与 `A11yTree`。
- **Perceus RC 回调清理门禁（已内置于 `scripts/ci.sh` 与三平台 `ci.yml`）**：所有持有回调闭包字段的组件与子系统在 `@delta.OwnerScope` 清理、采用 `@delta.ScopedAction` / `@delta.ScopedCallback` / `@delta.ScopedCell` 作用域安全容器或 `dispose()` 时强制清空闭包槽位防止引用环；[`scripts/check-rc-cleanup.sh`](../scripts/check-rc-cleanup.sh) 已内置于 [`scripts/ci.sh`](../scripts/ci.sh) 并在 GitHub Actions `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台全量执行——先运行 `--self-test` 42 项负向/跨文件/死函数/`@delta.Scoped*` 绑定与 `.clear()`/`.shrink_to_fit()` 自检（`RC_CLEANUP_SELF_TEST_PASS cases=42 negative_rejected=30 positive_passed=12`），再跨文件审计 `src/` 全包（`RC_CLEANUP_PASS files=42 audited_structs=38 closure_enums=2 violations=0 unknown=0`）。

### 6.3 无需 Fork 的外部多包 `moon.mod` 桌面应用创建与双端打包规范

MoonBit `1.0.0-rc2` C 后端仅发射当前根目标 `foreign_library` 包自身声明的 `#export_name` 符号，子包中的 `#export_name("prism_*")` 会被 DCE 裁剪，且每个原生可执行程序必须仅链接 **1** 份 `foreign_library` 归档（`moonbit_init == 1`）。Prism 提供无需修改或 Fork 仓内源码的标准外部打包流水线（同时完全向后兼容仓内 `app_entry.mbt` 替换）：

1. **推荐路径（无需 Fork）：外部独立多包 `moon.mod` + 双端自动化打包脚本**：
   - 外部工程在自己的 `moon.mod` 中声明对 `fluxionlab/prism`（及直接使用的 `delta`/`layout`/`locus`）的依赖，无需显式声明传递依赖 `fluxionlab/headless`，并可按业务拆分任意多个子包（如 `src/ui/`、`src/entry/`）。
   - 在入口子包调用 `@spine_native.set_initial_window_config(@app.WindowConfig::onscreen(...))`（可选）与 `@spine_native.register_app_root(@ui.app_root)`（向 `DesktopRuntime` 注册 `APP_KIND_CUSTOM` 根，零新增闭包结构体、零 RC 环风险；或直接将 `(@app.ViewCtx) -> Unit` 传给打包脚本的 `--root-fn` 参数）。
   - **薄根包装包生成与单一权威符号审计**：[`scripts/gen-external-wrapper.mjs`](../scripts/gen-external-wrapper.mjs) 动态解析 [`src/spine_native/spine_native.mbt`](../src/spine_native/spine_native.mbt) 全部 **59** 个 `#export_name(...)`（含 `#borrow(...)` 注解）以及可重复的 `--extra-export-pkg <pkg:dir>` 外部包导出，支持可选 `--headless-dir <dir>`（默认从 `<prism-root>/.deps/headless` 或 `HEADLESS_DIR` 解析并自动写入生成 `moon.work` `members`）与 `--extra-member <dir>`，在隔离临时工作区生成外部工程的薄根 `foreign_library` 转发包（幂等调用外部 `--init-fn` / `--root-fn` 并原样转发全部 `prism_*` 及外部导出符号）；[`scripts/audit-native-symbols.mjs`](../scripts/audit-native-symbols.mjs) 作为单一权威符号审计器（兼容 macOS/Linux `nm -g` 与 Windows `dumpbin.exe -nologo -symbols`）强制校验产出归档满足 `moonbit_init == 1` 且 `59/59`（及额外转发）导出符号无一遗漏。
   - **macOS `.app` 打包（[`scripts/build-macos-app.sh`](../scripts/build-macos-app.sh)）与嵌入式宿主静态库构建（[`scripts/build-macos-host-lib.sh`](../scripts/build-macos-host-lib.sh)）**：`build-macos-app.sh` 支持可选 `--headless-dir <dir>`、`--extra-member <dir>`、`--extra-export-pkg <pkg:dir>`，以及面向混合原生应用的 6 项扩展参数：`--principal-class <ClassName>`（正则校验 `^[A-Za-z_][A-Za-z0-9_]*$`，写入 `Info.plist` `NSPrincipalClass`，默认 `NSApplication`）、`--extra-native-src <file>`（可重复，支持 `.c`/`.m`/`.mm`/`.cc`/`.cpp`，使用序号前缀防不同目录同名目标文件覆盖，含 `.mm`/`.cc`/`.cpp` 时自动链接 `-lc++`）、`--extra-cflags <flags>`（可重复，支持带空格的引号参数）、`--extra-cxxflags <flags>`（可重复，严格仅传递给 `.mm`/`.cc`/`.cpp` 的 `clang++` 编译单元，绝不污染 `.c`/`.m`）、`--extra-ldflags <flags>`（可重复）与 `--custom-main`（跳过内置 `prism_demo_app.m`，强制要求至少提供一个 `--extra-native-src`）。脚本自动调用生成器与符号审计器，编译链接 `platforms/shared/` 与 `platforms/macos/`（含 `prism_macos_video.m`、`prism_macos_app.m` 与 `-framework CoreVideo -framework AVFoundation -framework IOSurface -framework ImageIO`，全部 macOS 构建/测试脚本 `build-macos-app.sh` / `build-macos-host-lib.sh` / `test-native-hosts.sh` / `test-external-app.sh` / `verify-clean-clone.sh` 保持同步），产出含 `plutil -lint` 校验通过的规范 `Info.plist` 的 `<AppName>.app` 标准应用包。面向外部构建系统集成的嵌入式/无头 macOS 宿主可直接调用 [`scripts/build-macos-host-lib.sh`](../scripts/build-macos-host-lib.sh)（`--out-lib <path>` 基于全部共享 C11 源、macOS 宿主 `.m` 源、关联头文件与 `clang --version` 的 SHA-256 内容寻址缓存构建 `libprism_macos_host.a`，`--print-cflags` / `--print-ldflags` 单源输出头文件路径与系统 `-framework` 标志，支持 `--prism-root` / `--cache-dir` / `--force`）。
   - **Windows `.exe` 打包（[`scripts/build-windows-app.sh`](../scripts/build-windows-app.sh)）**：支持可选 `--headless-dir <dir>`、`--extra-member <dir>`、`--extra-export-pkg <pkg:dir>`（经 `to_win_path` 转换），在 MSVC 环境下自动调用生成器与 COFF 符号审计器，自动检测 MoonBit 归档 CRT（`/MT` vs `/MD`），编译链接 `platforms/shared/` 与 `platforms/windows/`（含 `windowscodecs.lib` 与 `prism_demo_app.cpp` 通用启动器），产出独立 `<AppName>.exe`。
   - **三平台外部多包消费者集成测试（[`scripts/test-external-app.sh`](../scripts/test-external-app.sh)）**：已接入 `scripts/test-native-hosts.sh` 与 `scripts/ci.sh`，每次 CI 在仓库外 OS 临时目录创建多包 `moon.mod` 工程（自定义根、初始 `WindowConfig`、MoonBit RGBA8/PNG/文件三源图像、500ms 延迟 `Tooltip`、可滚轮多行 `TextEditorView`、原生 `MenuBar`、`--extra-export-pkg` / `--extra-member`），在 Linux 上验证薄包装包构建、符号审计与 C11 E2E 往返，在 macOS/Windows 上分别通过打包脚本生成真实 `.app`/`.exe` 并完成真窗首帧渲染、逐像素回读、交互与 100% 零泄漏退出烟测；macOS 端同时实测 `--principal-class` + `--extra-native-src`（`.mm`/`.cc`/`.cpp`/`.c`/`.m`）+ `--extra-cflags`/`--extra-cxxflags`/`--extra-ldflags` + `--custom-main` 真 `.app` 打包、无头嵌入式 CLI 调用 `scripts/build-macos-host-lib.sh`（冷/热缓存、头文件变更失效、`--print-cflags`/`--print-ldflags`）编跑与非法参数 fail-fast 拒收对照。
2. **仓内快速替换路径（向后兼容）**：直接修改 [`src/spine_native/app_entry.mbt`](../src/spine_native/app_entry.mbt) 中的 `fn custom_app_root(ctx : @app.ViewCtx) -> Unit`（在未调用 `register_app_root` 时作为回退，默认挂载 `@app.workspace_app_root(ctx)`），保持内置测试根 `0..4` 零改动；执行 `moon build --target native --release --output-json ./src/spine_native` 产出单一归档，以 `node scripts/audit-native-symbols.mjs` 核验 `moonbit_init=1` 与全部 **59/59** `#export_name` 符号；原生宿主通过 `prism_bridge_window_create_app_with_platform(...)`、`prism_bridge_window_create_app_with_token(...)`、`prism_bridge_window_create_app(...)` 或 `PRISM_APP_KIND_CUSTOM`（`100`）挂载自定义业务根。
3. **端到端干净克隆复现**：运行 [`scripts/verify-clean-clone.sh`](../scripts/verify-clean-clone.sh) 可在 `_build/` 临时克隆中自动验证 `ensure-deps.sh`、`check-docs.sh`、`check-rc-cleanup.sh --self-test`、`check-rc-cleanup.sh`、`ci.sh`（含 `test-external-app.sh`）、以 `.mount()` 零 `ignore(...)` 风格替换 `app_entry.mbt`、`moon build --target native --release` 符号表核对（`moonbit_init=1`、`59/59` 导出符号）、显式链接 `prism_image_pool.c` 与 `prism_native_slot_tree.c` 的 C11 ABI 往返与本机 macOS 原生宿主（链接 `-framework CoreVideo -framework AVFoundation -framework IOSurface -framework ImageIO`）启动/点击/像素回读及严格零泄漏关闭全流程。

---

## 7. 双层测试体系与三平台 200/250 轮全图元长稳实测矩阵

桌面端采用 **「纯内存 `VirtualHost` 全量确定性回放 + 双模式真实原生宿主 CI 门禁 + 仓库外多包外部消费者三平台打包实跑 + 四层 200/250 轮全图元长稳零泄漏压测」** 验证体系；[`scripts/ci.sh`](../scripts/ci.sh) 内置 [`scripts/check-docs.sh`](../scripts/check-docs.sh) 与 [`scripts/check-rc-cleanup.sh`](../scripts/check-rc-cleanup.sh)（先 `--self-test` 再全仓跨文件静态审计），在 `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台 GitHub Actions `ci.yml` 全量自动执行：

1. **同构内存宿主（`VirtualHost` / `MultiWindowVirtualHost`）**：在纯 MoonBit 中实现可控字体度量、`"PRMI"` 图像镜像与帧指令解码校验、输入事件回放器，在 `native`（`393/393`）、`js`（`387/387`）、`wasm-gc`（`387/387`）三后端上运行全量单测（含 `README.mbt.md` 与 `src/guide.mbt.md` 门面与图像池 `mbt check` doctest、Wave 2 `@headless` / `@layout.ShapedTextId` / `@locus` 零拷贝视图跨仓契约与 UTF-16 边界回归、图像三源校验与作用域清理、单调时钟 500ms `Tooltip`、布局驱动 `ScrollView` 内容尺寸同步与 `last_key_handled`），并包含 [`src/app/endurance_stress_test.mbt`](../src/app/endurance_stress_test.mbt) 200 轮 8 阶段全图元长稳回归与 `is_all_strictly_clean()` 断言。
2. **可移植 C11 ABI 往返程序与外部多包消费者验证（`PRISM_C11=required`）**：在 macOS、Linux（`-std=c11 -Wall -Wextra -Werror`）与 Windows（MSVC `-std:c11 -W4 -WX`）上链接真实 `moon build --target native --release` 归档（`scripts/audit-native-symbols.mjs` 校验 `moonbit_init=1 exported=59/59`）与 `platforms/shared/`，运行 **55 项**全量往返（含 `"PRMI"`/`"PRMS"` 协议、生命周期 ABI v1/v2/v3 向后兼容、`prism_bridge_is_in_dispatch` 忙态守卫、图像注册/更新/释放/错误处理、外部根/窗口配置、单调时钟/定时器/`last_key_handled` 与重入/过期句柄防护）、**250 轮全图元跨子系统 OS RSS 稳态压测**，以及仓库外 `$TMPDIR` 多包 `moon.mod` 消费者 C11 集成测试（`EXTERNAL_APP_C11_PASS`）。
3. **macOS 与 Windows 双模式真实原生宿主测试、`prism_demo_app` 烟测与外部打包实跑（`PRISM_MACOS=required` / `PRISM_WINDOWS=required`）**：
   - **macOS（本机 + GitHub Actions `macos-latest`）**：**126 项**测试覆盖双模式（屏幕可见 VSync `CAMetalLayer`/`CADisplayLink` 交互 + 离屏）`NSWindow` + `NSView` + `CoreText` + ImageIO PNG/JPEG/文件解码 + `MTLTexture`/`CGBitmapContext` 持久背板像素回读、单调时钟空闲唤醒防 16ms 提前弹出与等待期零空报文、零 C 预注册 `workspace_app_root` 徽标像素回读、外部根与窗口配置透传、`NSTextInputClient` 中文组合、`NSMenu`、`NSAccessibility`、`NSDraggingDestination`，以及 **200 轮全图元全栈长稳回归**；同时执行 `prism_demo_app` 双烟测（`AUTO/Metal` 与 `CG-fallback Dark`，均断言 `image_draws=1 image_live=0`）及外部多包 `scripts/build-macos-app.sh` `.app` 打包、真窗烟测与像素/500ms Tooltip/滚轮编辑器/菜单零泄漏集成测试（`MACOS_APP_BUNDLE_OK` + `EXTERNAL_APP_MACOS_PASS`）。
   - **Windows（GitHub Actions `windows-latest`）**：**91 项**测试在 MSVC 环境下覆盖双模式（屏幕可见 VSync DXGI/WIC 交互 + 离屏）Win32 `HWND` + `DirectWrite` + WIC PNG/JPEG/文件解码 + Direct2D/D3D11（WARP 自动回退与 `ClearState()+Flush()` 排空）持久背板像素回读、单调时钟空闲唤醒与等待期零空报文、`AltGr` 快捷键消费抑制 `WM_CHAR`（对比未绑定 `AltGr` 放行）、零 C 预注册 `workspace_app_root` 徽标像素回读、外部根与窗口配置透传、`WM_DPICHANGED`/`WM_SIZE`/IMM32、`HMENU`/`HACCEL`、COM `IDropTarget`、`UIAutomation`，以及 **200 轮全图元全栈长稳回归**；同时执行 `prism_demo_app.exe` 双烟测（`AUTO/DXGI` 与 `WIC/GDI Dark`，均断言 `image_draws=1 image_live=0`）及外部多包 `scripts/build-windows-app.sh` `.exe` 打包、真窗烟测与像素/500ms Tooltip/滚轮编辑器/菜单零泄漏集成测试（`WINDOWS_APP_EXE_OK` + `EXTERNAL_APP_WINDOWS_PASS`）。非 Windows 开发机本机执行 Windows 头文件语法与协议/边界静态检查（`WINDOWS_STATIC_OK`）。

### 三平台 CI 实测支持矩阵（历史运行快照：GitHub Actions 运行 `50096134031`，提交 `ec8c3337ce33ac44e89421b146f5279118378e59`，release 归档）

> **历史运行快照说明**：下表完整保留三平台 CI 运行 `50096134031` 当时的原始遥测与测试规模数据，不随后续新增用例覆写；当前最新套件与门禁规模（Native `393/393`、JS `387/387`、Wasm-GC `387/387`、`check-rc-cleanup.sh` `42` 项自检 / `42` 文件 / `38` 结构体 / `2` 闭包枚举、C11 `55` 项、macOS `126` 项、Windows `91` 项）见上文第 6.2 节与第 7 节正文。测试条件：主窗口 `1000×600` 旗舰工作台（含线性/径向渐变工具栏、贝塞尔图标与 `PushClipPath` 图表卡片、MoonBit 自动注册的 `WORKSPACE_SHOWCASE_IMAGE_ID` 徽标、模糊阴影与 `@layout` 真实文字 `ContextMenu`/500ms 单调时钟 `Tooltip`、横/纵内部滚动编辑器与 `100,000` 行 `VirtualTable`）+ `400×300@2x` 伴随副窗，执行完整 8 阶段循环与每 50 轮 `3840×2160@1x` 4K 光标闪烁微脏区采样（离屏模式）、`1024×680` 屏幕可见 VSync 交互 `prism_demo_app` 双后端烟测，以及仓库外 `$TMPDIR` 多包 `moon.mod` 外部消费者打包与端到端集成测试。`scripts/ci.sh` 在三平台均内置执行 `scripts/check-docs.sh`（`DOCS_CHECK_PASS root_pub=1 app_leaks=0`）与 `scripts/check-rc-cleanup.sh`（`RC_CLEANUP_SELF_TEST_PASS cases=17`、`RC_CLEANUP_PASS files=39 audited_structs=25 closure_enums=2 violations=0 unknown=0`）；新增 `README.mbt.md` 图像池 `mbt check` 示例后同构总用例数为 Native `226/226`、JS `222/222`、Wasm-GC `222/222`。

| 平台与作业 | 测试项与编译模式 | 分层增量、全图元渲染与外部消费者 E2E 实测 | 200/250 轮 OS 内存稳态与 100% 零泄漏账本 |
| --- | --- | --- | --- |
| **`ubuntu-latest`**<br>Job `154455300057`（`2m53s`） | Native `225/225`（含 README 图像例 `226`）、JS `221/221`（`222`）、Wasm-GC `221/221`（`222`）、`check-docs`、`check-rc-cleanup`、C11 `41` 项、`WINDOWS_STATIC_OK`、外部多包 `EXTERNAL_APP_C11_PASS`（`48/48` 导出，release，`--deny-warn`，`-Werror`） | Iso 200r：`layout_hits=179805/660455 (27%)`、`max_scene=845`、`blink4k_max_area=35 px²`、`shaped=80960/80960`、`lin_grad=200`、`rad_grad=200`、`path_fill=400`、`path_stroke=400`、`clip_path=200`、`box_shadow=600`、`image_ops=200`、`overlay_text_checks=600`；C11 250r：`blink4k_max_area=35.0 px²`、`shaped=101299/101299`、`images=250/250`、`overlay_text_checks=750`、`commit_bytes=45671440 B`；外部消费者：`images=3`、`draw_image_ops=3`、`tooltip_500ms=1`、`editor_scroll_delta=48.0`、`menu_cmd=1` | `/proc/self/statm` VmRSS（`r25 → r250`）：`28.91 → 28.91 MB`（`drift=0.00 MB`，`slope=0.00 KB/r`，`tail_slope=0.00 KB/r`）；`bytes_rc=8856/8856`、`text_live=0`、`image_live=0`、`a11y_live=0`、`menu_live=0`、`runtime_clean=1` |
| **`macos-latest`**<br>Job `154455299918`（`5m08s`） | Native `225/225`（`226`）、JS `221/221`（`222`）、Wasm-GC `221/221`（`222`）、`check-docs`、`check-rc-cleanup`、C11 `41` 项、macOS `76` 项、`prism_demo_app` ×2 烟测（`image_draws=1`）、外部多包 `MACOS_APP_BUNDLE_OK` + `EXTERNAL_APP_MACOS_PASS`（`48/48` 导出，release） | macOS 200r：`layout_hits=178006/630626 (28%)`、`max_scene=845`、`blink4k_max_area=28.0 px²`、`ct_shaped=80892/80892`、`grad_draws=4424`、`path_draws=8048`、`clip_paths=2012`、`shadow_draws=600`、`image_draws=2012`、`cg_images=200/200`、`overlay_text_checks=600`；外部 `.app`：`image_draws=3`、`appearance=2`、`pixels_ok=1`、`tooltip_500ms=1`、`editor_scroll_delta=48.0`、`ed_diff=24733`、`menu_cmd=1` | `mach_task_basic_info`：C11（`r25 → r250`）`28.38 → 28.44 MB`（`drift=0.06 MB`，`slope=0.28 KB/r`）；macOS（`r25 → r200`）`218.25 → 200.34 MB`（`drift=-17.91 MB`，`slope=-104.78 KB/r`）；`bytes_rc=7813/7813`、`ct_retain_anomalies=0`、`ct_live=0`、`image_live=0`、`cg_image_live=0`、`a11y_live=0`、`menu_live=0`、`runtime_clean=1` |
| **`windows-latest`**<br>Job `154455299261`（`4m11s`） | Native `225/225`（`226`）、JS `221/221`（`222`）、Wasm-GC `221/221`（`222`）、`check-docs`、`check-rc-cleanup`、MSVC C11 `41` 项、Windows `81` 项、`prism_demo_app.exe` ×2 烟测（`image_draws=1`）、外部多包 `WINDOWS_APP_EXE_OK`（`-MT`）+ `EXTERNAL_APP_WINDOWS_PASS`（`48/48` 导出，release + WARP） | Windows 200r：`layout_hits=178006/630626 (28%)`、`max_scene=845`、`blink4k_max_area=37.2 px²`、`dw_shaped=80892/80892`、`grad_draws=4424`、`path_draws=8048`、`clip_paths=2012`、`shadow_draws=600`、`image_draws=2012`、`d2d_bitmaps=200/200`、`overlay_text_checks=600`；外部 `.exe`：`image_draws=3`、`appearance=2`、`dxgi_swapchain=1`、`pixels_ok=1`、`tooltip_500ms=1`、`editor_scroll_delta=48.0`、`ed_diff=19130`、`menu_cmd=1` | `GetProcessMemoryInfo` `PrivateUsage`：`r25: 229.70 → r50: 230.55 → r200: 196.95 MB`（`drift=-32.75 MB`，稳态 `r50..r200` `steady_drift=-33.60 MB`，`steady_slope=-229.39 KB/r`，`tail_slope=-17.80 KB/r`）；`bytes_rc=8070/8070`、`dw_nonzero_final_release=0`、`dw_live=0`、`image_live=0`、`d2d_bitmap_live=0`、`solid_brush_live=0`、`swapchain_live=0`、`uia_live=0`、`hmenu_live=0`、`haccel_live=0`、`drop_target_live=0`、`runtime_clean=1` |
