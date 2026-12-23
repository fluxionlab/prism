```text
status: 立项中
design-round: 1/3
cycle: 0/7
current-milestone: M-01
milestones: 0/5
risks: 1/4
progress: remaining_steps(down): 6
reentries: 0
next-step: 待评审
```

# 设计文档：macOS 三层三明治合成、无边框子 NSPanel、硬件视频槽与多窗口原生宿主

## 1. 背景与基线

本任务实现 `prism-v5` 队列 `Q-02`（`prism-macos-multiwindow-sandwich-and-video-host`），构建于已合入 `main` 的 `Q-01`（`prism-native-slots-wake-and-a11y-id`）跨平台协议与 C-ABI 契约之上。

- **起始 Git Revision**：`8cadcb83f96ecb4405bdca63dfc71019a5530ed7`（分支 `prism-macos-multiwindow-sandwich-and-video-host`，干净工作树）。
- **只读上游基线**（均验证 `dirty=0`）：
  - `fluxionlab/delta`: `7a803b7c2da4c4f4e5f927fd14d47aaf78712b8e`
  - `fluxionlab/layout`: `4639a577273d97fd9635fa73a875f631819d268f`
  - `fluxionlab/locus`: `d160a940a47f9b01c1176d46c8dadd35060de174`
  - `fluxionlab/headless`: `c0b970aba56d39059986fb3fc1bf9ca65e6ab001`
- **本机工具链与系统**：`macOS 27.2.1 arm64`，`moon 0.1.20261207 (454d7df 2026-12-07)`，`Apple clang 21.0.0 (clang-2100.4.1.1)`，`Node v26.13.0`；Metal 默认 GPU 设备可用（`MTLCreateSystemDefaultDevice() != nil`），GitHub Actions `macos-latest` 实证亦具备 Metal 与 `CADisplayLink`（PR `#16` run `51114906807` job `157844763428`）。
- **基线门禁实测**（证据：`evidence/d0/baseline-ci.log`、`evidence/d0/baseline-check-docs.log`、`evidence/d0/baseline-rc-selftest.log`、`evidence/d0/baseline-rc-audit.log`，全量耗时 `121s`）：
  - `DOCS_CHECK_PASS docs=4 links=77 scanned_files=160 root_pub=1 app_leaks=0`
  - `RC_CLEANUP_SELF_TEST_PASS cases=24 negative_rejected=19 positive_passed=5`
  - `RC_CLEANUP_PASS files=40 audited_structs=28 closure_enums=2 violations=0 unknown=0`
  - MoonBit 三后端：`native 249/249`、`js 245/245`、`wasm-gc 245/245`（零警告）
  - 原生与外部消费：`C11_ROUNDTRIP_PASS tests=48`、`MACOS_HOST_PASS tests=77`（含 `ENDURANCE_200_MACOS_PASS`）、`WINDOWS_STATIC_OK`、`EXTERNAL_APP_INTEGRATION_PASS os=Darwin moonbit_init=1 exported=56/56 extra_exports=59/59`
- **立项期能力探测**（证据：`evidence/d0/macos-capability-probe.log`）：在无头 `NSWindow`（`orderOut:nil`）上实证通过三层翻转 `NSView` 三明治 `hitTest:`（`SANDWICH_HIT_V2 overlay=1 ext=1 base=1`）、`NSWindow.firstResponder` KVO（`KVO_FR changes=3 saw_ext=1 saw_base=1`）、非激活无边框透明子 `NSPanel` 超出父窗底边挂载（`CHILD_PANEL attached=1 extends_below=1 non_activating=1 opaque=0`，确认 AppKit 常量为 `NSWindowStyleMaskNonactivatingPanel`）、以及 `IOSurface` 支撑的 `'420v'`/`'420f'` `CVPixelBufferPool` + `CVMetalTextureCache` + Metal NV12 着色器编译（仅链接 `-framework Cocoa -framework QuartzCore -framework Metal -framework CoreVideo -framework AVFoundation -framework IOSurface`，无需 `-framework CoreMedia`）。
- **零上游框架阻塞**：`Q-01` 已完整暴露 `split_overlay_plane`、`on_overlay_frame_commit`、`ack/reject_overlay_frame`、`prism_bridge_window_hit_test_overlay`、`"PRMS"` `prism_native_slot_tree`、`HostEvent::ExternalFocusChanged`、`HostEvent::CloseRequested`、`prism_window_lifecycle_vtable_t` 与 `prism_register_wake/unregister_wake/request_frame`，本任务无需修改任何只读上游仓库。

## 2. 目标与完成定义

| Task 条目 | 对应核心目标 | 确立方式与承接里程碑 |
|---|---|---|
| 核心目标 1 / REQ-01 | 核心目标 1 | `M-01` 实现三层翻转 `NSView` 三明治（Layer 0/1/2）、帧后 `"PRMS"` 每槽位裁剪容器同步、`PrismOverlayHostView` 透明光栅化与 `hitTest:` 穿透、`firstResponder` KVO 焦点协调，并在 `test_macos_host.m` 实证像素覆盖、点击穿透与 `ExternalFocusChanged` 失焦停闪 |
| 核心目标 1 / REQ-02 | 核心目标 1 | `M-02` 实现非激活无边框透明子 `NSPanel`（`NSWindowStyleMaskBorderless \| NSWindowStyleMaskNonactivatingPanel`）、父窗逻辑到全局屏幕坐标转换（含超底边展开）、父窗移动/缩放/关闭联动、本地鼠标监听（覆盖 Layer 1 外部视图）派发外部点击收起事件，在 `test_macos_host.m` 实证坐标、IME `markedText` 不中断、外部点击收起与零泄漏 |
| 核心目标 2 / REQ-03 | 核心目标 2 | `M-03` 新增 `platforms/macos/prism_macos_video.{h,m}`，实现零 CPU CG 拷贝的 `CVPixelBuffer` / NV12（`'420v'` 与 `'420f'`）`IOSurface` `CVPixelBufferPool` + Metal YUV->RGB / `IOSurface` 回退显示与可配 `contentsGravity`，在 `test_macos_host.m` 实证红/绿/棋盘格渲染与 200 轮动态槽位增删/投递严格零泄漏 |
| 核心目标 2 / REQ-04 | 核心目标 2 | `M-04` 新增 `platforms/macos/prism_macos_app.{h,m}`，实现完整兼容 `HEADLESS` 的应用级多窗口 RunLoop 控制器 `prism_macos_app_t`（保留单窗口 `prism_macos_host_run_loop` 兼容），对接 `prism_register_wake`、`prism_window_lifecycle_vtable_t` 帧后延迟队列、`windowShouldClose:` -> `CloseRequested` 异步拦截、`applicationShouldTerminate:` 与外部 Pre/Post Tick 钩子，在 `test_macos_host.m` 实证后台 `pthread` 唤醒 0Hz 窗口与多窗口异步关闭 |
| 核心目标 3 / REQ-05 | 核心目标 3 | `M-05` 升级 `scripts/build-macos-app.sh` 新增 `--principal-class`、`--extra-native-src`（`.mm`/`.cc` 自动 `-lc++`）、`--extra-cflags`、`--extra-ldflags`、`--custom-main`，并在 4 处 macOS 脚本同步新增源文件与 3 个系统框架，在 `scripts/test-external-app.sh` 实证端到端打包与执行 |
| 核心目标 1–3 / REQ-06 | 核心目标 1、2、3 | `M-05` 同步更新 `README.mbt.md`、`src/README.mbt.md`、`docs/desktop-architecture-overview.md`，本地 5 大门禁与 GitHub Actions `ubuntu-latest`/`macos-latest`/`windows-latest` 三平台全绿后 PR 合入 `origin/main`，由验收者在 `origin/main` 干净克隆终验 |

**完成定义**：全部 3 条核心目标验收契约通过（残余 `0`），全部 4 条风险（`R-01..R-04`）状态为 `已退休`，全部 5 个里程碑（`M-01..M-05`）状态为 `已完成`，且 PR 已在三平台 CI 全绿后合入 `origin/main` 并经独立干净克隆终验。

## 3. 决定登记

- **D-01：macOS 源码按职责拆分为 `prism_macos_host.{h,m}`、`prism_macos_video.{h,m}` 与 `prism_macos_app.{h,m}`，并严格同步 4 处构建脚本**
  - **结论**：保持 `prism_macos_host.{h,m}` 承载单窗三明治（Layer 0/1/2）、`"PRMS"` 槽位容器、焦点协调与子 `NSPanel`；将硬件视频槽独立为 `platforms/macos/prism_macos_video.{h,m}`，将应用级多窗口控制器独立为 `platforms/macos/prism_macos_app.{h,m}`；新增源文件与 `-framework CoreVideo -framework AVFoundation -framework IOSurface` 同步写入 `scripts/build-macos-app.sh`、`scripts/test-native-hosts.sh`、`scripts/test-external-app.sh`、`scripts/verify-clean-clone.sh` 全部 4 处。
  - **理由**：`prism_macos_host.m` 已有 7,619 行，拆分视频与多窗口模块显著降低耦合和编译/审查复杂度，且与现有 `prism_macos_{text,a11y,menu}.{h,m}` 命名与边界一致。
  - **证据位置**：`platforms/macos/` 目录结构与 4 处脚本链接清单（`scripts/build-macos-app.sh:372-408`、`scripts/test-native-hosts.sh:261-303`、`scripts/test-external-app.sh:1471-1493`、`scripts/verify-clean-clone.sh:531-551`）。
  - **被否替代方案**：将视频槽与多窗口控制器全部塞入 `prism_macos_host.m`（导致单文件突破万行、状态交织、排错与审查困难）。
  - **返工后果**：若某处脚本遗漏新增 `.m` 或 framework，对应脚本编译链接立即失败，须补齐 4 处清单。

- **D-02：三层翻转 `NSView` 三明治 `hitTest:` 穿透协议、每槽位裁剪容器与帧后 `"PRMS"` 几何同步**
  - **结论**：
    1. 在 `PrismHostView`（Layer 0，`isFlipped == YES`）上按 `NSWindowAbove` 顺序挂载 `PrismNativeSlotContainerView`（Layer 1，`isFlipped == YES`）与 `PrismOverlayHostView`（Layer 2，`isFlipped == YES`、`CAMetalLayer.opaque = NO`、CG 回退透明绘制、`bg_a = 0`）。
    2. `PrismNativeSlotContainerView` 与每槽位 `PrismSlotClipView`（`isFlipped == YES`、`wantsLayer = YES`、`masksToBounds = YES`）均重写 `-hitTest:`：当 `[super hitTest:point] == self` 时返回 `nil`，确保空白区穿透至 Layer 0，槽位内命中直达外部 `NSView`。
    3. `PrismOverlayHostView` 重写 `-hitTest:`：将 `point` 转为局部翻转逻辑坐标 `(lx, ly)` 后调用 `prism_bridge_window_hit_test_overlay(window_handle, lx, ly)`，返回 `1` 时拦截返回 `self`（将鼠标/滚轮事件转发至宿主分发给 MoonBit），返回 `0` 时返回 `nil` 无损穿透至 Layer 1 或 Layer 0。
    4. `on_overlay_frame_commit` 采用与基底面独立但共享 `text_pool`/`image_pool` 的暂存与光栅化路径，并配对调用 `prism_bridge_window_ack_overlay_frame` / `reject_overlay_frame`（`is_noop` 时跳过绘制与呈现，保持 0Hz 空闲）。
    5. `on_native_slot_update` 仅在回调内把 `"PRMS"` 写入 `prism_native_slot_tree_t` 并置 `native_slots_dirty = 1`；所有 `PrismSlotClipView` / 外部 `NSView` 的 `frame`、裁剪偏移（裁剪时 `clipView.frame = clip_rect` 且外部 `view.frame = (bounds.x - clip.x, bounds.y - clip.y, bounds.width, bounds.height)`；未裁剪时 `clipView.frame = bounds` 且外部 `view.frame = (0, 0, bounds.width, bounds.height)`，不触碰外部 `view.layer`）、`cornerRadius`、`z_order` 排序、`hidden` 状态及可选 C 观察回调（`prism_macos_slot_observer_fn`）均**严格在帧回调返回并确认完成后执行**（`in_host_callback == 0`）。
    6. 通过 KVO 监听 `NSWindow.firstResponder`：进入 Layer 1 外部 `NSView`（或其后代）时向 MoonBit 派发 `HostEvent::ExternalFocusChanged(slot_id, true)`（不在重入回调栈内直接触发）；当 MoonBit 重新聚焦内部编辑器/控件或收到 `prism_macos_host_focus_base_view` 请求时调用 `[window makeFirstResponder:baseHostView]`。
  - **理由**：`d0` 最小实验已证明若 Layer 1 容器不重写 `hitTest:` 会吞掉空白区点击；帧后同步与 `in_host_callback == 0` 保证零 `PRISM_ERR_REENTRANCY`；裁剪容器承载 `masksToBounds` 与 `cornerRadius` 避免污染 CEF 等外部控件自有 `CALayer`。
  - **证据位置**：`evidence/d0/macos-capability-probe.log`（`SANDWICH_HIT_V2 overlay=1 ext=1 base=1`、`KVO_FR changes=3 saw_ext=1 saw_base=1`）。
  - **被否替代方案**：直接修改外部 `NSView` 的 `frame`/`layer.cornerRadius` 或在 `on_native_slot_update` 回调内同步调整 AppKit 视图（会触发 `NSViewFrameDidChange` / 布局重入与外部 `CALayer` 污染）。
  - **返工后果**：若槽位坐标或裁剪公式有偏差，仅影响 `prism_macos_host.m` 槽位同步函数与 M-01 测试。

- **D-03：非激活无边框透明子 `NSPanel` 坐标映射、IME 保持与外部点击收起**
  - **结论**：
    1. 封装 `PrismChildPopupPanel : NSPanel`，默认以 `NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel`、`becomesKeyOnlyIfNeeded = YES`、`opaque = NO`、`backgroundColor = [NSColor clearColor]`、`hasShadow = YES`、`releasedWhenClosed = NO` 创建，经 `[parentWindow addChildWindow:panel ordered:NSWindowAbove]` 挂载；在 `HEADLESS` 模式下保持离屏且绝不调用 `[NSApp activateIgnoringOtherApps:]` 或切换父窗 `keyWindow` / `firstResponder`。
    2. 父窗翻转逻辑锚点 `(x, y, w, h)` 转换为全局屏幕左下角坐标：`winRect = NSMakeRect(x, parent_logical_height - y - h, w, h)` -> `screenRect = [parentWindow convertRectToScreen:winRect]`，天然支持超出父窗底/右边展开；监听父窗 `windowDidMove:` / `windowDidResize:` 同步更新所有可见子弹窗屏幕位置，父窗关闭/销毁时先移除监听与子窗关系再关闭释放。
    3. 当存在可见子弹窗时安装本地鼠标事件监听（`addLocalMonitorForEventsMatchingMask:(NSEventMaskLeftMouseDown | NSEventMaskRightMouseDown | NSEventMaskOtherMouseDown)`），并通过统一内部判定函数处理点击（测试亦可经真实 `NSEvent` 驱动同一路径）：若点击落点既不在任何可见子弹窗内、也不在对应锚点矩形内，则触发可选 C 观察回调，且当点击目标并非 `PrismHostView` / `PrismOverlayHostView`（例如点击了 Layer 1 外部原生 `NSView` 或父窗外区域）时，向 MoonBit 派发外部点击 `HostEvent::PointerDown`（落在父窗内用对应逻辑坐标，落在父窗外用 `(-1.0, -1.0)`）触发 `OverlayLayer` / 业务收起逻辑，同时避免对 `PrismHostView` 常规点击重复派发。
  - **理由**：复用既有 `HostEvent::PointerDown` 零 ABI 破坏地接入 MoonBit `OverlayLayer` 根 `Down` 观察者与自定义弹窗收起处理，同时以可选 C 回调支持外部纯 C/ObjC 宿主监听。
  - **证据位置**：`evidence/d0/macos-capability-probe.log`（`CHILD_PANEL attached=1 extends_below=1 non_activating=1 opaque=0`）；`src/widgets/overlay.mbt:61-73`。
  - **被否替代方案**：新增 `HostEvent::ChildPopupDismissed` 线协议标签（需要同步改动 `src/wire/`、`platforms/shared/prism_wire.{h,c}`、Windows 宿主及 `test_c11_roundtrip.c`，超出 `Q-02` 聚焦 macOS 宿主的边界）。
  - **返工后果**：若 `HEADLESS` 模式下系统局部 monitor 仅在 `[NSApp sendEvent:]` 派发，M-02 须确保测试使用真实 `[NSApp sendEvent:]` 与统一判定函数核验。

- **D-04：零 CPU CG 拷贝硬件视频表面槽（`IOSurface` `CVPixelBufferPool` + Metal YUV->RGB / `IOSurface` 回退）**
  - **结论**：
    1. 暴露 `prism_macos_host_submit_video_cvpixelbuffer(host, slot_id, CVPixelBufferRef)`、`prism_macos_host_submit_video_nv12(host, slot_id, width, height, y_plane, y_stride, uv_plane, uv_stride, full_range)` 及 `prism_macos_host_set_video_contents_gravity(host, slot_id, prism_macos_video_gravity_t)`（默认 `kCAGravityResizeAspect`）。
    2. `submit_video_nv12` 使用 `kCVPixelBufferIOSurfacePropertiesKey: @{}` 与 `kCVPixelBufferMetalCompatibilityKey: @YES` 创建按 `(width, height, format)` 复用的 `CVPixelBufferPoolRef`，严格区分 `full_range == 0` -> `kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange` (`'420v'`) 与 `full_range != 0` -> `kCVPixelFormatType_420YpCbCr8BiPlanarFullRange` (`'420f'`)，直接按行写入锁定平面内存，严禁创建 `CGImageRef` 或 `CGBitmapContext`。
    3. Metal 可用时通过 `CVMetalTextureCache` 将双平面 `IOSurface` 零拷贝绑定为 `R8Unorm` + `RG8Unorm` 纹理（以及直通 `BGRA8Unorm` 路径供 BGRA `CVPixelBufferRef`），经轻量 Metal YUV->RGB 着色器（区分 `'420v'` BT.709 有限范围 `Y∈[16,235]` 与 `'420f'` 全范围 `Y∈[0,255]`）渲染至槽位 `CAMetalLayer`（同时在测试可读模式或按需单次渲染至离屏读回 `MTLTexture` 供像素断言）；Metal 不可用时将 `CVPixelBufferGetIOSurface(pb)` 直接设为 `CALayer.contents` 并保持 `contentsGravity`。
    4. 槽位卸载、格式变更或窗口销毁时严格刷新 `CVMetalTextureCacheFlush`、排空并释放 `CVPixelBufferPool`、清空 `layer.contents = nil`、移除子图层，并维护全局原子计数供 200 轮压测验证归零。
  - **理由**：仅需队列指定的 `-framework CoreVideo -framework AVFoundation -framework IOSurface`（无需追加 `-framework CoreMedia`），同时在 Metal 下具备确定性离屏 RGB 像素回读能力并在无 Metal 环境无缝降级至直接 `IOSurface` 合成。
  - **证据位置**：`evidence/d0/macos-capability-probe.log`（`NV12_420V_OK iosurface=1 metal_tex=1`、`NV12_420F_OK iosurface=1 metal_tex=1`、`METAL_NV12_SHADER_OK=1`）。
  - **被否替代方案**：仅使用 `AVSampleBufferDisplayLayer` + `CMSampleBufferCreateReadyWithImageBuffer`（强依赖额外 `-framework CoreMedia` 且难以在无头测试中确定性回读 RGB 像素验证 `'420v'` vs `'420f'` 色彩转换）。
  - **返工后果**：若 `'420v'`/`'420f'` 转换矩阵系数有误差，仅局部修正 `prism_macos_video.m` 着色器常量。

- **D-05：应用级多窗口控制器 `prism_macos_app_t`、`CFRunLoopSourceRef` 线程安全唤醒与延迟生命周期队列**
  - **结论**：
    1. 保留既有单窗口 `prism_macos_host_run_loop` 行为 100% 兼容；新增 `prism_macos_app_t`（`prism_macos_app_create` / `destroy` / `create_window` / `attach_window` / `close_window` / `window_count` / `run` / `pump_once` / `stop` / `set_terminate_hook` / `set_pump_hooks`）。
    2. 跨线程唤醒：初始化注册于 `CFRunLoopGetMain()` `kCFRunLoopCommonModes` 的 `CFRunLoopSourceRef`；对每个托管窗口调用 `prism_bridge_register_wake(handle, app_wake_cb, ...)`（及应用级 `0ULL` 广播），后台 `pthread` 调用 `prism_request_frame(handle)` 时仅以 `_Atomic` 标记待唤醒窗口并 `CFRunLoopSourceSignal` + `CFRunLoopWakeUp`，绝不触碰 MoonBit Perceus RC；销毁窗口/应用前先调用 `prism_bridge_unregister_wake` 排空在途回调。
    3. 延迟生命周期队列：接入 `prism_bridge_window_set_lifecycle_callbacks`，5 个回调内仅深拷贝请求参数入队返回 `PRISM_OK`（零重入），在 `render_frame` / `dispatch_event` 返回后按 FIFO 顺序执行开新窗、开/更子 `NSPanel`、改标题、强制/正常关窗。
    4. 异步关闭拦截：当窗口启用异步关闭拦截（`prism_macos_app_t` 托管窗口默认启用）时，`-[PrismWindowDelegate windowShouldClose:]` 派发 `HostEvent::CloseRequested` 并检查 `prism_bridge_window_is_alive(handle)`：仍存活（被拦截）则返回 `NO` 保持窗口存活；已销毁（放行）则完成窗口清理，且仅当最后一个托管窗口关闭或收到显式退出请求时才终止 `[NSApp run]`。
    5. `HEADLESS` 保证：在 `PRISM_MACOS_WINDOW_MODE_HEADLESS` 下，多窗口创建、`request_open_window`、子 `NSPanel`、外部槽位挂载、视频投递与 `pump_once`/`run`（带 `timeout_ms` 或退出条件）均禁止 `makeKeyAndOrderFront:` 推窗上屏或激活应用。
  - **理由**：`CFRunLoopSourceRef` 原生集成于 `NSApplication` 主 `CFRunLoop` 且覆盖模态追踪/Live Resize 的 `kCFRunLoopCommonModes`，配合 `Q-01` `unregister_wake` 在途排空彻底杜绝悬垂指针与跨线程 RC 竞态。
  - **证据位置**：`src/spine_native/spine_abi.h:398-493`、`platforms/shared/prism_spine_bridge.h:269-286`。
  - **被否替代方案**：仅用 `dispatch_async_f(dispatch_get_main_queue(), ...)`（在 `NSEventTrackingRunLoopMode` 拖拽/菜单循环中可能滞后，而 `CFRunLoopSourceRef` 注册于 `kCFRunLoopCommonModes` 在全模式下即时唤醒且与 `CFRunLoopStop` 兼容）。
  - **返工后果**：局部局限于 `prism_macos_app.m`。

- **D-06：在 `src/spine_native/` 增补私有 `sandwich_probe_root` 与 `prism_window_create_sandwich_probe`**
  - **结论**：参照 `Q-01` 的 `native_slot_probe_root` / `wake_lifecycle_probe_root` 模式，在 `src/spine_native/spine_native.mbt` 新增私有 `sandwich_probe_root` 及 `#export_name("prism_window_create_sandwich_probe")`（并在 `platforms/shared/prism_spine_bridge.{h,c}` 暴露 `prism_bridge_window_create_sandwich_probe`，同步 `bash scripts/update-mbti.sh`），同窗集成 Layer 0 可聚焦 IME `TextEditor`、Layer 1 `ExternalView` (`slot_id=1`) 与 `VideoSurface` (`slot_id=2`) + 动态压测槽 (`100+g`)、Layer 2 `OverlayLayer`（可开关局部覆盖 `slot_id=1` 左侧的纯色浮层面板 + 外部点击可收起 `Popover`）、可切换 `on_close_requested` 拦截器及 MenuBar 控制命令。
  - **理由**：现有 `native_slot_probe_root` 不含 `OverlayLayer`/`TextEditor`，`workspace_app_root` 不含 `native_slot`；新增私有探针不修改 `src/app/` 公开 API（`app_leaks == 0`），不改动既有 `native_slot_probe`/`wake_lifecycle_probe` 避免破坏 C11 既有测试，并被 `audit-native-symbols.mjs` 自动纳入全量导出符号审计（`56 -> 57`）。
  - **证据位置**：`src/spine_native/spine_native.mbt:1921-2162`、`scripts/check-docs.sh:224-274`。
  - **被否替代方案**：修改 `native_slot_probe_root`（会改变既有 `test_c11_roundtrip.c:9266` 依赖的布局几何与节点数）。
  - **返工后果**：若 Windows/Linux 链接需要新符号声明，已同步写入 `platforms/shared/prism_spine_bridge.{h,c}` 与 `src/spine_native/spine_abi.h`，零平台遗漏。

- **D-07：`scripts/build-macos-app.sh` 扩展参数校验与 `.mm`/`.cc` C++ 链接策略**
  - **结论**：向后兼容地新增 5 个可选参数：`--principal-class <ClassName>`（正则校验 `^[A-Za-z_][A-Za-z0-9_]*$`，写入 `Info.plist` `NSPrincipalClass`，默认 `NSApplication`）、`--extra-native-src <file>`（可重复，按扩展名 `.c`/`.m`/`.mm`/`.cc`/`.cpp` 选用对应 `clang`/`clang++` 标志并用序号前缀防目标文件重名，出现 `.mm`/`.cc`/`.cpp` 时自动追加 `-lc++`）、`--extra-cflags <flags>`、`--extra-ldflags <flags>`、`--custom-main`（跳过 `prism_demo_app.m` 并要求至少提供一个 `--extra-native-src`）。
  - **理由**：完整满足外部混合应用（如 CEF `NSApplication` 自定义主类 + `CefScopedLibraryLoader` `.mm` 入口）无需 Fork Prism 的打包需求，同时对非法参数 fail-fast。
  - **证据位置**：`scripts/build-macos-app.sh:15-493`。
  - **被否替代方案**：用环境变量透传扩展源文件与 flags（不符合 CLI 契约且难以做严格参数校验）。
  - **返工后果**：局限于 `scripts/build-macos-app.sh` 与 `scripts/test-external-app.sh`。

## 4. 风险清单

| 编号 | 不确定的量 | 依赖它的决定 | 状态 | 消除方式与分支 |
|---|---|---|---|---|
| `R-01` | 无头 macOS 下三层翻转 `NSView` `hitTest:`、KVO `firstResponder`、非激活子 `NSPanel` 样式常量与 `IOSurface` NV12 + Metal 着色器（无 CoreMedia）可用性 | `D-02`, `D-03`, `D-04` | **已退休**（立项期） | 已通过 `evidence/d0/macos-capability-probe.log` 实证全绿（并纠正 `NSWindowStyleMaskNonactivatingPanel` 拼写与 Layer 1 `hitTest:` 穿透返回 `nil`） |
| `R-02` | 无头模式下子 `NSPanel` 挂载期间父窗 `NSTextInputClient` `markedText` 不被破坏及本地鼠标事件监听对 Layer 1 外部视图点击的触发路径 | `D-03` | 开放（`M-02` 退休） | `M-02` 在真实 `PrismHostWindow` + `PrismChildPopupPanel` 上实测；若无头模式局部 monitor 仅响应 `[NSApp sendEvent:]`，测试统一经真实 `[NSApp sendEvent:]` 与同一判定逻辑验证，严禁测试专用旁路 |
| `R-03` | 200 轮动态 `VideoSurface` 槽位增删 + NV12 (`420v`/`420f`) 投递与跨格式切换下 `CVPixelBufferPool` / `CVMetalTextureCache` / `CAMetalLayer` 的零泄漏稳定性 | `D-04` | 开放（`M-03` 退休） | `M-03` 实跑 200 轮压测并断言 `video_slots_live=0`、`video_pools_live=0`、`video_buffers_live=0`、`ct_live=0`、`image_live=0`、`runtime_clean=1`；若 `CVMetalTextureCache` 延后释放，确保每次换帧及清理时调用 `CVMetalTextureCacheFlush(..., 0)` 并包裹 `@autoreleasepool` |
| `R-04` | 新增 `sandwich_probe`、macOS 新模块/框架与打包扩展在 GitHub Actions `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台零警告全绿 | `D-01`, `D-06`, `D-07` | 开放（`M-05` 退休） | `M-05` 推送分支开 PR 并 `gh pr checks --watch` 实证三平台全绿后合入 `origin/main`；若某远端平台出现编译警告或运行环境差异，在合并前修复并重跑三平台 CI 至全绿 |

## 5. 验收契约

### 契约 1（对应核心目标 1：三层翻转三明治合成与无边框透明子 `NSPanel`）

- **性质**：A 类（具体像素覆盖、命中穿透、焦点协调、子 `NSPanel` 坐标/IME/外部点击、零重入与零泄漏行为）+ B 类（`platforms/macos/` 零系统控件替代全集扫描、全仓 Perceus RC 闭包审计、唯一符号导出全集审计）。
- **人口的权威来源**：
  - A 类：`platforms/macos/test_macos_host.m` 全量测试集（含既有 77 项 + 新增三明治/焦点/子 `NSPanel` 实证测试）与 `scripts/ci.sh` 全量门禁。
  - B 类：`platforms/macos/` 全部源码文件（控件禁令扫描）、`src/**/*.mbt` 全部含闭包类型（`scripts/check-rc-cleanup.sh`）、`src/spine_native/spine_native.mbt` 全量 `#export_name` 声明（`scripts/audit-native-symbols.mjs`）。
- **信任基**：MoonBit `1.0` 编译器与标准库、Apple Clang `-fobjc-arc -Wall -Wextra -Werror`、macOS Cocoa/QuartzCore/Metal 有文档 API、`scripts/{ci,check-docs,check-rc-cleanup,test-native-hosts,verify-clean-clone}.sh`。
- **未知即失败**：任何解码错误、`PRISM_ERR_REENTRANCY`、RC 静态审计 `unknown > 0` 或导出符号缺失立即判失败。
- **残余容忍**：`0`（抄录自 Task 价值判断）。
- **探索边界**：覆盖 Layer 2 浮层开启（命中浮层 + 像素覆盖）与关闭/透明区（命中穿透 Layer 1 自定义 `NSView` 触发 `mouseDown:` 且触发 `ExternalFocusChanged` 使内部编辑器失焦停闪、以及空白区穿透 Layer 0）、部分裁剪与全裁剪 `ScrollView` 槽位、子 `NSPanel` 超出父窗底边展开、父窗 IME `markedText` 组合期间弹出不抢 `keyWindow`/不中断组合态、点击 Layer 1 外部视图收起子弹窗、父窗移动/缩放/关闭联动；通过独立干净克隆运行全部命令且无阻塞缺陷后收口。
- **资格化方式**：
  - A 类命令：`bash scripts/test-native-hosts.sh` 与 `bash scripts/ci.sh`（断言 `MACOS_HOST_PASS` 含新增三明治与子 `NSPanel` 计数、`reentrancy_errors=0`、`ct_live=0`、`image_live=0`、`menu_live=0`、`a11y_live=0`、`runtime_clean=1`）。
  - B 类正反对照：`bash scripts/check-rc-cleanup.sh --self-test`（24 项负向/正向夹具，`negative_rejected=19 positive_passed=5`）+ `bash scripts/test-native-host-gate.sh`（门禁分派与失败传播）。
- **立项切片运行**：已于基线运行 `bash scripts/ci.sh`（`evidence/d0/baseline-ci.log`）与 `evidence/d0/macos-capability-probe.log`：
  - 计数：基线 `MACOS_HOST_PASS tests=77`（`pass=77 fail=0 unknown=0`），`RC_CLEANUP_PASS files=40 audited_structs=28 violations=0 unknown=0`，`exported=56/56`，capability probe `pass=6/6`；新功能尚未实现，将在 `M-01`/`M-02` 实测并扩充测试计数。
  - 单位成本：基线全量 `scripts/ci.sh` `121s`（其中 B 类 `check-docs.sh` + `check-rc-cleanup.sh` 合计 `1s`）；参考紧邻前置同仓任务 `Q-01` 实测中位数：工作者约 `16 min/步`（6 步），验收者干净克隆全量复验约 `4.5 min/圈`（6 圈）。

### 契约 2（对应核心目标 2：硬件视频表面槽与 `prism_macos_app_t` 多窗口控制器）

- **性质**：A 类（NV12 `420v`/`420f` GPU 渲染与 RGB 准确性、零 CPU CG 位图拷贝、200 轮动态槽位增删/投递零泄漏、后台 `pthread` 连续 `prism_request_frame` 唤醒 0Hz 窗口、`CloseRequested` 首次拦截 `NO` 与异步关闭、多窗口独立销毁、`HEADLESS` 零上屏）+ B 类（`platforms/macos/` 零系统控件替代、4 处脚本链接一致、RC/符号全集审计）。
- **人口的权威来源**：`platforms/macos/test_macos_host.m`（含新增视频槽 200 轮压测与多窗口/并发唤醒/异步关闭测试）、4 处 macOS 编译链接脚本（`build-macos-app.sh`、`test-native-hosts.sh`、`test-external-app.sh`、`verify-clean-clone.sh`）、全仓 `src/**/*.mbt` 与 `spine_native.mbt`。
- **信任基**：同契约 1，叠加 macOS `CoreVideo`/`AVFoundation`/`IOSurface` 有文档框架语义与 `pthread` POSIX 语义。
- **未知即失败**：任何 `CVPixelBuffer`/缓冲池/图层/四方文本池/图像池/Perceus RC 非零残留、唤醒超时死锁或 `PRISM_ERR_REENTRANCY` 立即失败。
- **残余容忍**：`0`（抄录自 Task 价值判断）。
- **探索边界**：覆盖 `submit_video_cvpixelbuffer`（NV12 与 BGRA）与 `submit_video_nv12`（`full_range=0` `'420v'` 与 `full_range=1` `'420f'`，红/绿/棋盘格及非法参数拒绝）、`contentsGravity` 配置、200 轮动态增删/视频投递、后台 `pthread` 连续突发调用 `prism_request_frame` 唤醒 0Hz 空闲窗口、双窗口并发关闭非最后窗口继续运行 + 最后窗口正常退出、`CloseRequested` 首次 veto 返回 `NO` 后异步批准关闭、外部 Pre/Post Tick 钩子与 `applicationShouldTerminate:`；`HEADLESS` 全程零上屏。
- **资格化方式**：`bash scripts/test-native-hosts.sh`、`bash scripts/ci.sh`、`bash scripts/verify-clean-clone.sh`（断言 `VIDEO_ENDURANCE_200_PASS`、`video_slots_live=0`、`video_pools_live=0`、`video_buffers_live=0`、`MACOS_HOST_PASS`、`runtime_clean=1`）。
- **立项切片运行**：基线 `evidence/d0/baseline-ci.log`（`ENDURANCE_200_MACOS_PASS rounds=200 ct_live=0 image_live=0 runtime_clean=1`）+ `evidence/d0/macos-capability-probe.log`（`NV12_420V_OK iosurface=1 metal_tex=1`、`NV12_420F_OK iosurface=1 metal_tex=1`、`METAL_NV12_SHADER_OK=1`）；单位成本同契约 1。

### 契约 3（对应核心目标 3：`scripts/build-macos-app.sh` 扩展打包、文档同步与三平台 CI 合入 `main`）

- **性质**：A 类（自定义 `NSPrincipalClass` + `.mm`/`.m` `--extra-native-src` + `--extra-cflags`/`--extra-ldflags` + `--custom-main` 打包 `.app` 生成与端到端运行、非法参数拒收、三平台 CI 全绿与 PR 合入 `main`）+ B 类（`scripts/check-docs.sh` 全量文档/链接/零私有路径/`root_pub==1`/`app_leaks==0`、`scripts/audit-native-symbols.mjs` 全量导出符号与 `moonbit_init==1`）。
- **人口的权威来源**：受控 4 份开发者文档、`src/`/`scripts/`/`platforms/`/`.github/` 全量跟踪文件、`src/**/pkg.generated.mbti`、`src/spine_native/spine_native.mbt` 及 `--extra-export-pkg` 全量 `#export_name` 声明、GitHub Actions `ci.yml` 三平台矩阵（`ubuntu-latest`/`macos-latest`/`windows-latest`）。
- **信任基**：同契约 1，叠加 `plutil -lint`、`nm -g`、`dumpbin.exe -symbols`、`gh pr checks`。
- **未知即失败**：文档断链/私有路径/`README.mbt.md` 与 `src/README.mbt.md` 漂移、任意平台 CI 失败或检查未注册、任何导出符号漏导均判失败。
- **残余容忍**：`0`（抄录自 Task 价值判断）。
- **探索边界**：覆盖既有 `build-macos-app.sh` 用法 100% 兼容（含 `--extra-export-pkg`）、新增 5 项选项组合打包真实 `.app` 并校验 `Info.plist` `NSPrincipalClass` + `plutil -lint` + `moonbit_init == 1` + `.mm` C++ 运行时符号可执行、非法选项/缺少 `--extra-native-src` 配 `--custom-main` 明确报错非零退出；`origin/main` 干净克隆复验全量门禁与三平台 CI 记录。
- **资格化方式**：`bash scripts/check-docs.sh`、`bash scripts/test-external-app.sh`、`bash scripts/ci.sh`、`bash scripts/verify-clean-clone.sh`、`gh pr checks --watch`（三平台全绿）与 `origin/main` 干净克隆终验。
- **立项切片运行**：基线 `evidence/d0/baseline-ci.log`（`DOCS_CHECK_PASS docs=4 links=77 scanned_files=160 root_pub=1 app_leaks=0`、`EXTERNAL_APP_INTEGRATION_PASS os=Darwin moonbit_init=1 exported=56/56 extra_exports=59/59`）；单位成本同契约 1。

## 6. 圈计划

| 里程碑 | 覆盖要求 | 前置 | 退休风险 | 进度量 | 估算圈数 | 可观察结果与验收命令 |
|---|---|---|---|---|---|---|
| `M-01`（首竖切） | REQ-01, REQ-06(部分) | 无 | 无（R-01 已立项退休） | `remaining_steps(down)` | 1 圈（1 步） | 落地 `sandwich_probe_root`、Layer 0/1/2 三明治与 `"PRMS"` 帧后每槽位裁剪容器同步、`PrismOverlayHostView` 透明双平面光栅化与 `hitTest:` 穿透、`firstResponder` KVO `ExternalFocusChanged` 失焦协调；`test_macos_host.m` 实证自定义点击计数 `NSView` 像素覆盖/命中穿透/失焦停闪；`bash scripts/ci.sh` 全绿 |
| `M-02` | REQ-02, REQ-06(部分) | `M-01` | `R-02` | `remaining_steps(down)` | 1 圈（1 步） | 落地非激活无边框透明子 `NSPanel`（`NSWindowStyleMaskBorderless \| NSWindowStyleMaskNonactivatingPanel`）、超底边屏幕坐标转换、父窗移动/缩放/关闭联动、本地鼠标监听（含 Layer 1 外部视图）外部点击收起；`test_macos_host.m` 实证 IME `markedText` 不中断、超界坐标精度、外部点击收起与零泄漏；`bash scripts/ci.sh` 全绿 |
| `M-03` | REQ-03, REQ-06(部分) | `M-01` | `R-03` | `remaining_steps(down)` | 1 圈（1 步） | 落地 `platforms/macos/prism_macos_video.{h,m}` 与 4 处脚本链接 3 框架，支持 `submit_video_cvpixelbuffer` 与 `submit_video_nv12`（`IOSurface` `CVPixelBufferPool` 区分 `'420v'`/`'420f'` + Metal YUV->RGB / `IOSurface` 回退 + `contentsGravity`）；`test_macos_host.m` 实证红/绿/棋盘格渲染与 200 轮动态槽位增删/投递严格零泄漏；`bash scripts/ci.sh` 全绿 |
| `M-04` | REQ-04, REQ-06(部分) | `M-02`, `M-03` | 无 | `remaining_steps(down)` | 1 圈（1 步） | 落地 `platforms/macos/prism_macos_app.{h,m}` 并同步 4 处脚本，兼容 `HEADLESS` 与单窗 `prism_macos_host_run_loop`，接入 `prism_register_wake`（`CFRunLoopSourceRef`）、延迟 `prism_window_lifecycle_vtable_t`、`CloseRequested` 异步拦截、`applicationShouldTerminate:` 与 Pre/Post Tick 钩子；`test_macos_host.m` 实证后台 `pthread` 连续唤醒 0Hz 窗口与多窗口异步关闭；`bash scripts/ci.sh` 全绿 |
| `M-05` | REQ-05, REQ-06 | `M-04` | `R-04` | `remaining_steps(down)` | 2 圈（2 步） | `M-05.1`：升级 `scripts/build-macos-app.sh` 5 项扩展参数并在 `scripts/test-external-app.sh` 实证打包运行，同步更新 `README.mbt.md`/`src/README.mbt.md`/`docs/desktop-architecture-overview.md`，本地 5 大门禁全绿；`M-05.2`：合入最新 `origin/main`，推分支开 PR，三平台 CI（`ubuntu-latest`/`macos-latest`/`windows-latest`）全绿后 `gh pr merge --merge` 合入 `origin/main` 并由验收者在 `origin/main` 干净克隆终验 |

**初始步划分**（按「步的大小」，每步均为可独立编译验证的完整业务竖切，共 `6` 步）：
1. **`M-01.1`**：新增 `sandwich_probe_root`（`src/spine_native/` + `platforms/shared/prism_spine_bridge.{h,c}` + `update-mbti.sh`），在 `platforms/macos/prism_macos_host.{h,m}` 实现三层翻转 `NSView` 三明治（Layer 0/1/2）、帧后 `"PRMS"` 每槽位裁剪容器同步（含观察回调与 `ensure_slot_view` / `attach_external_view` / `detach_external_view`）、透明浮层双平面光栅化与 `hitTest:` 穿透、`firstResponder` KVO `ExternalFocusChanged` 协调，在 `test_macos_host.m` 新增自定义点击计数 `NSView` 三明治像素/命中/失焦实证测试，全跑 `bash scripts/ci.sh` 标 `M-01` 待审。
2. **`M-02.1`**：在 `platforms/macos/prism_macos_host.{h,m}` 实现非激活无边框透明子 `NSPanel`（接入 `request_open_child_popup` / `request_update_child_popup_frame` 帧后延迟执行）、父窗逻辑到全局屏幕坐标转换、父窗移动/缩放/关闭联动及本地鼠标事件监听外部点击收起，在 `test_macos_host.m` 实证超底边展开、IME `markedText` 不中断、点击 Layer 1 外部视图收起与零泄漏回收，全跑 `bash scripts/ci.sh` 标 `M-02` 待审。
3. **`M-03.1`**：新增 `platforms/macos/prism_macos_video.{h,m}`，在 `scripts/{build-macos-app,test-native-hosts,test-external-app,verify-clean-clone}.sh` 同步新文件与 `-framework CoreVideo -framework AVFoundation -framework IOSurface`，实现 `submit_video_cvpixelbuffer` / `submit_video_nv12`（`420v`/`420f`）与 `contentsGravity`，在 `test_macos_host.m` 实证红/绿/棋盘格 GPU 渲染与 200 轮动态槽位增删/视频投递零泄漏，全跑 `bash scripts/ci.sh` 与 `bash scripts/verify-clean-clone.sh` 标 `M-03` 待审。
4. **`M-04.1`**：新增 `platforms/macos/prism_macos_app.{h,m}` 并同步 4 处 macOS 脚本，实现多窗口控制器、`HEADLESS` 离屏保证、`CFRunLoopSourceRef` 跨线程 `prism_register_wake` 唤醒、延迟生命周期队列、`windowShouldClose:` -> `CloseRequested` 异步拦截、`applicationShouldTerminate:` 与 Pre/Post Tick 钩子，在 `test_macos_host.m` 实证后台 `pthread` 连续唤醒 0Hz 窗口与多窗口异步关闭，全跑 `bash scripts/ci.sh` 标 `M-04` 待审。
5. **`M-05.1`**：升级 `scripts/build-macos-app.sh` 新增 5 项原生扩展打包选项并在 `scripts/test-external-app.sh` 实证 `--principal-class` + `--extra-native-src`（含 `.mm`）+ `--extra-cflags`/`--extra-ldflags` + `--custom-main` 真 `.app` 打包与执行（含非法参数拒收对照），同步更新 `README.mbt.md`、`src/README.mbt.md` 与 `docs/desktop-architecture-overview.md`，全跑 5 大本地门禁全绿。
6. **`M-05.2`**：合并最新 `origin/main`（`git fetch origin && git merge --no-edit origin/main`），本地复验 5 大门禁全绿，推送 `prism-macos-multiwindow-sandwich-and-video-host`、创建 PR、`gh pr checks --watch` 实证三平台全绿（退休 `R-04`），`gh pr merge --merge` 合入 `origin/main` 标 `M-05` 待审，交验收者在 `origin/main` 干净克隆终验。

**量反映不了的完成条件**（逐圈由验收者核对）：
- 零第三方依赖、零 `platforms/macos/` 系统控件替代（`NSTextField`/`NSTextView`/`NSButton`/`NSControl`/`NSScrollView`/`NSTableView`）、零私有路径、零编译警告；
- `on_frame_commit`/`on_overlay_frame_commit`/`on_native_slot_update`/lifecycle 回调内零 `PRISM_ERR_REENTRANCY`；
- `HEADLESS` 模式下多窗口/子弹窗/槽位/视频全程不推可见窗上物理桌面或抢占焦点；
- 四只读上游 `.deps/{delta,layout,locus,headless}` 全程 `dirty=0`。

## 7. 估算与硬预算

- **预计总圈数 `C = 7`**：共 `6` 个垂直切片步（`M-01.1`、`M-02.1`、`M-03.1`、`M-04.1`、`M-05.1`、`M-05.2`），加 `1` 圈局部返工缓冲。
- **单位成本依据**：取自本仓刚完成的前置同构任务 `Q-01`（`docs/prism-native-slots-wake-and-a11y-id/retro.md` 实测值）：工作者中位 `~16 min/步`（本地），远程三平台 CI 等待步约 `20–29 min`，验收者干净克隆全量复验中位 `~4.5 min/圈`，复评比例 `0/6`。
- **下一次核对点**：`c = 1` 验收完成后，对照 `M-01.1` 实际墙钟与缺陷数核对 `C = 7` 假设。
- **硬预算**：付费验证上限 `0 美元`（来源：Task 价值判断），当前已用 `0 美元`；无时间/圈数硬限额。
