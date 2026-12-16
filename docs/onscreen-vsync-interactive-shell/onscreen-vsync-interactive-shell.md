```text
status: 已完成
design-round: 0/3
cycle: 4/6
current-milestone: M-04
milestones: 4/4
risks: 4/4
progress: 未完成里程碑数(down): 4, 3, 2, 1, 0
reentries: 0
next-step: 已完成
```

# 双模式屏幕可见交互窗口外壳、VSync 帧合并调度与独立原生桌面 Demo — 设计文档

## 1. 背景与基线

- **Git revision & 分支**：基线提交 `783c62c86378b76aa197d88a1022919f5054d9d8`，隔离 worktree 分支 `onscreen-vsync-interactive-shell`（从 `main` 切出），工作树除本任务新建的 `docs/onscreen-vsync-interactive-shell/` 外 100% 干净。
- **工具链与只读上游版本**：
  - `moon 0.1.20261207 (454d7df 2026-12-07)` / `moonc v1.0.0-rc2+ca74ebe6d (2026-12-04)` / `node v26.13.0` / `macOS 27.2.1 (SDK 27.2)`
  - 只读上游 SHA：`.deps/delta` @ `fdbb1a3`，`.deps/layout` @ `c36d709`，`.deps/locus` @ `bb7d918`（均 0 污染）。
- **基线全量门禁实测**（证据：[baseline-ci.log](evidence/d0/baseline-ci.log)，总墙钟 `61s`）：
  - `DOCS_CHECK_PASS docs=4 links=44 scanned_files=140 root_pub=1 app_leaks=0`
  - `native`：`189/189` 通过；`js`：`186/186` 通过；`wasm-gc`：`186/186` 通过
  - `C11_ROUNDTRIP_PASS tests=32 moonbit_init=1 bytes_rc=8214/8214 active_sessions=0 active_windows=0 runtime_clean=1 a11y_live=0 menu_live=0 image_live=0`；`ENDURANCE_200_C11_PASS rounds=250`
  - `MACOS_HOST_PASS tests=52 moonbit_init=1 bytes_rc=6997/6997 active_sessions=0 active_windows=0 menu_live=0 a11y_live=0 ct_live=0 ct_retain_anomalies=0 image_live=0 runtime_clean=1`；`ENDURANCE_200_MACOS_PASS rounds=200`
  - `WINDOWS_STATIC_OK`
- **关键现状核实（源码实查）**：
  1. `src/app/session.mbt:796-1149` 中 `AppSession::dispatch_event` 每次路由输入事件后无条件调用 `self.render_frame_wire(measurer)`，导致高频 `PointerMove` 无法在不触发布局与 `FrameCommit` 的情况下批量合并。且 `self.core.rt.batch(...)` 块内所有非 `Close` 事件分支均不依赖 `measurer`。
  2. `platforms/macos/prism_macos_host.m:475-478, 3483-3506` 全局固定 `NSApplicationActivationPolicyProhibited` 且 `NSWindow` 仅具 `Titled | Closable | Resizable`（缺 `Miniaturizable` 与全屏能力）、`[win orderOut:nil]`、无 `CAMetalLayer`、无 `presentsWithTransaction`、无 `CADisplayLink`/RunLoop VSync 帧合并或 `NSTimer` 闪烁；`backing_pixels` 与离屏 `mtl_texture` 均为 `RGBA8Unorm`。
  3. `platforms/windows/prism_windows_host.cpp:515-524, 669-695, 954-983, 1289-1356` 固定隐藏 `HWND`（无 `WS_VISIBLE`）、`WM_GETMINMAXINFO` 写死 `1..16384`、无 `DWMWA_USE_IMMERSIVE_DARK_MODE`、`WndProc` 仅处理左/右键（缺 `WM_MBUTTON*`/`WM_XBUTTON*`）、无 `IDXGISwapChain1` 交换链、无 `GetMessageW` 主循环或 `SetTimer` 闪烁；`backing_tex` 已是 `DXGI_FORMAT_B8G8R8A8_UNORM`。
  4. `src/spine_native/app_entry.mbt` 的 `custom_app_root` 挂载 `@app.workspace_app_root(ctx)`，可直接作为 `prism_demo_app` 默认业务根。
  5. `scripts/verify-clean-clone.sh:561-580` 硬编码了 `platforms/shared/` 与 `platforms/macos/` 链接清单（`prism_wire.c`、`prism_a11y_tree.c`、`prism_menu_tree.c`、`prism_text_pool.c`、`prism_spine_bridge.c` + 4 个 macOS `.m` 文件），因此共享 C 增量不得新增 `prism_macos_host.m` 必链的新 `.c` 文件。
- **立项期最小实验实证**（证据：[exp-macos-metal-displaylink.log](evidence/d0/exp-macos-metal-displaylink.log)）：
  - 在本机 macOS 27.2 SDK 以 `-fobjc-arc -Wall -Wextra -Werror` 编译运行两项真实 Cocoa/Metal/QuartzCore 探针：
    - `EXP_MACOS_OK policy=0 has_metal=1 metal_layer=1 tx=1 drawable=1 blit_present=1 dl_api=1 dl_ticks=0 blink_ticks=6 title=Prism Metal Probe appearance=NSAppearanceNameDarkAqua`
    - `EXP_MACOS_TX_OK sync_tx_ok=1`
  - 证实三项关键架构事实：① 引入 `#import <QuartzCore/QuartzCore.h>` 才能完整声明 `CADisplayLink`（仅引 `CAMetalLayer.h` 会因前向声明编译失败）；② `CAMetalLayer` 使用 `MTLPixelFormatBGRA8Unorm` 配合共享 `BGRA8` 纹理 `MTLBlitCommandEncoder` 拷贝，且 Live Resize 期间 `presentsWithTransaction = YES` + `[CATransaction]` + `[cb commit]; [cb waitUntilScheduled]; [drawable present];` 同步呈现零错误；③ 对 `orderOut` 或无物理显示器的 CI VM 窗口，`CADisplayLink` 返回 `dl_ticks=0` 而 `NSTimer` 正常触发 `blink_ticks=6`，因此 VSync 调度必须由 `CADisplayLink` 与主 RunLoop 兜底定时器协同消费同一 `needs_frame` 标志，杜绝 CI 挂死。

## 2. 目标与完成定义

| 要求 | 对应目标 | 确立方式 |
|---|---|---|
| 核心目标 1 / R-01 | 输入—渲染解耦与高频输入 VSync 帧合并 | 契约 `C-01`：同构三后端单测 + C11 + macOS + Windows 宿主实测连续注入 `100` 次 `MouseMove` 仅触发 `1` 次布局/场景/背板提交，Live Resize 回调仍同步重绘 |
| 核心目标 2 / R-02, R-03 | macOS 双模式可见交互外壳与 `CAMetalLayer` / CG 回退 | 契约 `C-02`：macOS 原生测试实测 Onscreen 样式/全屏/标题/最小最大尺寸/深浅色外观、`CAMetalLayer` 与 `presentsWithTransaction`、CG 回退、`CADisplayLink`+RunLoop 帧合并、`NSTimer` 闪烁与全资源归零 |
| 核心目标 2 / R-02, R-04 | Windows 双模式可见交互外壳、DXGI Flip-Model、中侧键与 Win32 消息泵 | 契约 `C-02`：非 Windows 静态符号门禁 + `windows-latest` CI 实测 `WS_VISIBLE`/标题/`WM_GETMINMAXINFO`/`DWMWA_USE_IMMERSIVE_DARK_MODE`/`WM_MBUTTON*`/`WM_XBUTTON*`/`IDXGISwapChain1::Present1` 脏矩形/GDI 回退/100 次合并/Live Resize/`SetTimer` 与全 COM/GDI/MoonBit 归零 |
| 核心目标 3 / R-05, R-06, R-07 | 双端独立可运行 `prism_demo_app` 与三平台 CI 合入 `main` | 契约 `C-03`：`scripts/test-native-hosts.sh` 编译链接（`moonbit_init=1`）并运行 `prism_demo_app --smoke-exit-after-frames 3 --blink-ms 40`；`scripts/ci.sh`、`scripts/check-docs.sh`、`scripts/verify-clean-clone.sh` 及 GitHub Actions 三平台全绿合入 `main`，验收者在 `origin/main` 干净克隆终验 |

**完成定义**：契约 `C-01..C-03` 全部通过，风险 `R-01..R-04` 全部 `已退休`，里程碑 `M-01..M-04` 全部 `已完成`（含正式合入 `origin/main` 且干净克隆终验通过）。无编号要求取舍或放宽。

## 3. 决定登记

- **D-01：单一权威输入路由与纯增量 `dispatch_event_only` 解耦接口**
  - **结论**：在 `src/app/session.mbt` 将 `AppSession::dispatch_event` 拆分为 `AppSession::dispatch_event_only(self, event, measurer) -> Bytes?`（常规事件在 `self.core.rt.batch` 内完成状态路由后返回 `None`，不触发布局求解、`SceneGraph::commit` 或 `FrameCommit` 编码；仅 `HostEvent::Close` 立即执行 `destroy_wire` 返回 `Some(teardown_bytes)`，杜绝漏销毁），原 `AppSession::dispatch_event` 委托给 `dispatch_event_only` 后在 `None` 分支调用 `render_frame_wire(measurer)`。同步向上增量暴露 `DesktopRuntime::dispatch_event_only` / `dispatch_event_wire_only`、`DesktopApp::dispatch_event_only` / `render_frame`、`src/spine_native` `#export_name("prism_window_dispatch_event_only_wire")` 及 `platforms/shared/prism_spine_bridge.{h,c}` `prism_bridge_window_dispatch_event_only` / `prism_bridge_window_dispatch_raw_event_bytes_only`（全部放在既有 `.c` 文件内，零新增必链 `.c` 文件以兼容 `scripts/verify-clean-clone.sh`）。
  - **理由**：彻底消除输入路由多副本漂移，保证既有全部 `dispatch_event` / `prism_window_dispatch_event_wire` 签名与语义 100% 向后兼容，同时为双端 VSync 帧合并提供零布局开销的输入提交原语。
  - **证据**：`src/app/session.mbt:796-1149`、`src/spine_native/spine_native.mbt:1638-1670`、`scripts/verify-clean-clone.sh:561-570`。
  - **被否替代方案**：① 在宿主层自行丢弃中间 `MouseMove` 仅保留最后一个坐标——否决，因为会破坏 `PointerRouter` 中间 `Enter`/`Leave` 轨迹、多击序列及键盘/滚轮事件顺序；② 修改 `prism_window_dispatch_event_wire` 默认不渲染——否决，会破坏全部既有无头测试与 `verify-clean-clone.sh`。
  - **若错的返工后果**：高频输入合并不成立或破坏既有 189+32+52+56 项回归，返工波及全部里程碑。

- **D-02：双模式配置向后兼容与窗口外壳元数据扩展**
  - **结论**：在 `src/app/facade.mbt`（`WindowConfig` 可选参数：`title?`、`min_width?`、`min_height?`、`max_width?`、`max_height?`、`appearance?`、`vsync_coalescing?`、`caret_blink_ms?`，保持 `WindowConfig::new()`/`WindowConfig::default()` 完全向后兼容且无内部泄漏）及 macOS/Windows 原生配置结构 `prism_{macos,windows}_host_config_t` 纯增量追加双模式字段（`window_mode`: `HEADLESS=0` / `ONSCREEN=1`；`appearance`: `SYSTEM=0` / `LIGHT=1` / `DARK=2`；`vsync_coalescing`: `0/1`；`title_utf8`；`min/max_logical_width/height`；`caret_blink_interval_ms`）。`*_default_config(app_kind)` 保持 `HEADLESS`、`vsync_coalescing=0`、`caret_blink_interval_ms=0`，另提供 `*_onscreen_config(app_kind)` 便捷预设（`ONSCREEN`、`vsync_coalescing=1`、`caret_blink_interval_ms=530`）及运行时 `set_title`/`set_size_constraints`/`set_appearance`/`set_vsync_coalescing`/`set_caret_blink_interval_ms`/`tick_vsync`/`run_loop`/`request_close` API。
  - **理由**：默认配置零破坏兼容既有全部无头离屏测试，Onscreen 预设与运行时控制接口覆盖 Q-03 全部窗口外壳能力。
  - **证据**：`platforms/macos/prism_macos_host.h:25-37`、`platforms/windows/prism_windows_host.h:37-49`、`src/app/facade.mbt:21-48`。
  - **被否替代方案**：把 `window_mode` 作为必需参数改写 `*_default_config`——否决，会破坏 `scripts/verify-clean-clone.sh` 内的测试驱动代码。
  - **若错的返工后果**：破坏 `verify-clean-clone.sh` 或造成双端配置语义漂移。

- **D-03：macOS `CAMetalLayer` RGBA8→BGRA8 呈现、Live Resize 事务同步与 `CADisplayLink`+RunLoop 双保险 VSync**
  - **结论**：
    1. Onscreen 模式按需调用 `[NSApp setActivationPolicy:NSApplicationActivationPolicyRegular]`（Headless 保持 `Prohibited`），创建带 `NSWindowStyleMaskTitled | Closable | Miniaturizable | Resizable` 与 `NSWindowCollectionBehaviorFullScreenPrimary` 的可见 `NSWindow`，同步标题、`minSize`/`maxSize` 与 `NSAppearance`（`nil` / `NSAppearanceNameAqua` / `NSAppearanceNameDarkAqua`）。
    2. 保持既有离屏 `backing_pixels`（`RGBA8Unorm`）与 `mtl_texture`（`MTLPixelFormatRGBA8Unorm`）100% 兼容，Onscreen + Metal 模式下 `PrismHostView` 通过 `makeBackingLayer` 绑定 `CAMetalLayer`（`MTLPixelFormatBGRA8Unorm`, `framebufferOnly = NO`, `drawableSize = (phys_w, phys_h)`），维护复用 `id<MTLCommandQueue>` 与共享 `MTLPixelFormatBGRA8Unorm` 呈现缓冲 `mtl_present_texture`，仅将脏区（或首帧/全量时全幅）执行 RGBA→BGRA swizzle 写入后经 `MTLBlitCommandEncoder` 拷贝至 `nextDrawable.texture`；Live Resize 期间开启 `presentsWithTransaction = YES` 并走 `[CATransaction]` + `[cb commit]; [cb waitUntilScheduled]; [drawable present];`，常规帧走 `presentsWithTransaction = NO` + `[cb presentDrawable:drawable]; [cb commit];`；无 Metal 设备或强制 `PRISM_MACOS_BACKEND_CG` 时回退 `CALayer`/`drawRect:`（从 `backing_cg` 创建临时 `CGImageRef` 立即绘制并 `CGImageRelease`）。
    3. VSync 节流开启时（`vsync_coalescing == 1`），`PrismHostView` 键鼠/滚轮/IME 回调路由至 `prism_bridge_window_dispatch_event_only` 并置 `needs_frame = 1`，不触发渲染；`setFrameSize:`/`windowDidResize:`/`windowDidChangeBackingProperties:` 仍当场同步重建背板、渲染并同步呈现（清除 `needs_frame`）；`run_loop` 同时挂载 `[view displayLinkWithTarget:selector:]`（`@available(macOS 14.0, *)`，`#import <QuartzCore/QuartzCore.h>`）与主 RunLoop 16ms 兜底定时器消费同一 `needs_frame`（任意一方先消费即清零，避免重复渲染且保证 headless CI VM 永不挂死）；光标闪烁由独立 `NSTimer`（`NSRunLoopCommonModes`）驱动，关闭/销毁前严格 `invalidate`。
  - **理由**：直接由 `d=0` 实测实验证明 `CAMetalLayer` 要求 `BGRA8Unorm`、`presentsWithTransaction = YES` 同步提交通过、且无显示器窗口下 `CADisplayLink` 需 RunLoop 兜底定时器防挂死。
  - **证据**：[exp-macos-metal-displaylink.log](evidence/d0/exp-macos-metal-displaylink.log)。
  - **被否替代方案**：① 将离屏 `backing_pixels` 整体改为 BGRA——否决，会牵连 `prism_macos_host_read_pixels` 与全部 52 项既有 RGBA8 像素断言；② 仅依赖 `CADisplayLink` 无 RunLoop 兜底——否决，`d=0` 实验实测 `dl_ticks=0` 会在 CI 挂死。
  - **若错的返工后果**：macOS CI 挂死、Metal 呈现崩溃或既有 52 项像素回归失败。

- **D-04：Windows DXGI Flip-Model (`IDXGISwapChain1` + `Present1`)、中/侧键映射、`WM_GETMINMAXINFO`、深色标题栏与 Win32 消息泵**
  - **结论**：
    1. Onscreen 模式创建 `WS_OVERLAPPEDWINDOW | WS_VISIBLE` 可见窗口（UTF-8→UTF-16 标题），`WM_GETMINMAXINFO` 根据配置最小/最大逻辑尺寸 × 当前 DPI 比例 + `win_get_nonclient_overhead` 精确钳制 `ptMinTrackSize`/`ptMaxTrackSize`；经 `<dwmapi.h>`（链接 `dwmapi.lib`，兜底定义 `DWMWA_USE_IMMERSIVE_DARK_MODE 20`）应用深色标题栏；`WndProc` 补齐 `WM_MBUTTONDOWN`/`WM_MBUTTONUP`（`PRISM_MOUSE_BUTTON_MIDDLE`）与 `WM_XBUTTONDOWN`/`WM_XBUTTONUP`（`XBUTTON1`→`BACK`、`XBUTTON2`→`FORWARD`，返回 `TRUE`）。
    2. Onscreen + D3D11（HW/WARP）下经 `IDXGIFactory2::CreateSwapChainForHwnd` 创建 `IDXGISwapChain1`（`DXGI_FORMAT_B8G8R8A8_UNORM` 与 `backing_tex` 同格式、`BufferCount = 2`、`DXGI_SWAP_EFFECT_FLIP_SEQUENTIAL`）：每次呈现通过 `GetBuffer(0)` + `CopyResource(back_buffer, backing_tex)` + 立即 `back_buffer->Release()` 保证双缓冲一致，首帧及 `ResizeBuffers` 后首次传 `DirtyRectsCount = 0`（遵循 DXGI Flip-Model 硬性规范），后续增量帧经 `DXGI_PRESENT_PARAMETERS` 传入截断物理 `RECT` 脏矩形数组调用 `Present1`；设备丢失（`DXGI_ERROR_DEVICE_REMOVED`/`RESET`）路由至既有恢复路径；WIC 后端或交换链创建失败时回退 GDI `SetDIBitsToDevice` 并在 `WM_PAINT` 重绘。
    3. `vsync_coalescing == 1` 时，`WndProc` 键鼠/滚轮/键盘/字符/IME 消息改走 `prism_bridge_window_dispatch_event_only` 并置 `needs_frame = 1`，`WM_SIZE`/`WM_DPICHANGED` 仍同步重建、渲染与呈现；`prism_windows_host_run_loop` 使用标准 `GetMessageW`/`TranslateAcceleratorW`/`TranslateMessage`/`DispatchMessageW`，配合 `SetTimer` 帧合并定时器（16ms，消费 `needs_frame`）与光标闪烁定时器（`caret_blink_interval_ms`），关闭/销毁前严格 `KillTimer` 并释放 `IDXGISwapChain1` 使 COM/GDI/MoonBit 存活计数全部归零。
  - **理由**：`DXGI_SWAP_EFFECT_FLIP_SEQUENTIAL` 原生支持 `Present1` 脏矩形提示且 `CopyResource` 从 `B8G8R8A8_UNORM` 持久背板零格式转换拷贝；首帧全量 + 后续脏矩形符合 DXGI 规范，避免 `DXGI_ERROR_INVALID_CALL`。
  - **证据**：`platforms/windows/prism_windows_host.cpp:515-524, 669-695, 1289-1356`、`scripts/test-native-hosts.sh:436-439`。
  - **被否替代方案**：使用 `DXGI_SWAP_EFFECT_FLIP_DISCARD` 传 `pDirtyRects`——否决，DXGI 规范对 `FLIP_DISCARD` 传非零 `DirtyRectsCount` 返回 `DXGI_ERROR_INVALID_CALL`。
  - **若错的返工后果**：`windows-latest` CI 上 `Present1` 失败或 COM 泄漏计数非零。

- **D-05：双端独立桌面应用 `prism_demo_app` 与 `--smoke-exit-after-frames` 自动化烟测协议**
  - **结论**：新增 `platforms/macos/prism_demo_app.m` 与 `platforms/windows/prism_demo_app.cpp`，以 `PRISM_APP_KIND_CUSTOM`（当前为完整工作台）在 Onscreen + VSync 合并模式下运行，支持 `--smoke-exit-after-frames N`、`--blink-ms M`、`--width W`、`--height H`、`--dark`/`--light`；在烟测模式下启动真实 OS RunLoop / Win32 `GetMessageW` 消息泵与闪烁定时器，确保至少完成 `N` 帧呈现与闪烁定时器触发后优雅关窗销毁，校验全部存活计数归零并输出 `MACOS_DEMO_SMOKE_PASS` / `WINDOWS_DEMO_SMOKE_PASS`；接入 `scripts/test-native-hosts.sh`（同步校验链接单一 `spine_native` 归档仅含 `1` 个 `moonbit_init`）。
  - **理由**：直接满足 R-05 与核心目标 3，且在不人工值守的 `macos-latest` 与 `windows-latest` CI 上可确定性秒级完成。
  - **证据**：`src/spine_native/app_entry.mbt`、`scripts/test-native-hosts.sh:101-151, 313-338, 478-500`。
  - **被否替代方案**：仅在单元测试里模拟 `run_loop` 而不编译独立二进制——否决，不满足 R-05「独立编译链接可执行程序」要求。
  - **若错的返工后果**：Demo 二进制链接重复 `moonbit_init` 或在 CI 无人环境超时挂死。

## 4. 风险清单

| 编号 | 不确定的量 | 依赖决定 | 状态与消除方式 |
|---|---|---|---|
| **R-01** | macOS 27.2 SDK 下 `CAMetalLayer`（`BGRA8Unorm` + `presentsWithTransaction`）与 `NSView.displayLinkWithTarget:` 在有/无显示器下的实际行为与编译警告 | D-03 | **已退休（立项期 `d=0`）**：最小实验 [exp-macos-metal-displaylink.log](evidence/d0/exp-macos-metal-displaylink.log) 实证 `EXP_MACOS_OK` + `EXP_MACOS_TX_OK`，并发现需引 `<QuartzCore/QuartzCore.h>` 及配对 RunLoop 兜底定时器。 |
| **R-02** | `windows-latest` CI（无独显 WARP 环境、Session 0/桌面会话）下 `CreateSwapChainForHwnd`（`FLIP_SEQUENTIAL` + `Present1` 脏矩形）与 `DwmSetWindowAttribute(DWMWA_USE_IMMERSIVE_DARK_MODE)` 的实际返回码与 COM 释放计数 | D-04 | **已退休（`c=3`/`M-03`）**：`windows-latest` CI（Run `49772186792` on `3ca3b32`）实测 `CreateSwapChainForHwnd`（`FLIP_SEQUENTIAL`）+ `Present1`（首帧全量 + 增量脏矩形）+ `ResizeBuffers` + 设备丢失重建与 `DwmSetWindowAttribute(DWMWA_USE_IMMERSIVE_DARK_MODE)` 均成功（`dxgi=1 presents=6 full=4 dirty=2 resize_bufs=2 dwm_dark=1`），WIC/GDI 回退（`gdi_presents=4 wm_paint=1 upright_parity=1`）同步通过，`swapchain_live=0`、`solid_brush_live=0`、全 COM 零泄漏。 |
| **R-03** | `macos-latest` 与 `windows-latest` GitHub Actions VM 无人桌面下 `prism_demo_app --smoke-exit-after-frames 3 --blink-ms 40` 是否在 10 秒内稳定跑通真实 RunLoop / `GetMessageW`、闪烁定时器与关窗零泄漏退出 | D-03, D-04, D-05 | **已退休（`c=2`/`M-02` macOS 侧 + `c=3`/`M-03` Windows 侧）**：macOS 侧在 `macos-latest` CI 以 `~0.6s` 通过 AUTO/Metal 与 CG-fallback+dark 两组烟测；Windows 侧在 `windows-latest` CI（Run `49772186792` on `3ca3b32`）以 `~0.25s` 通过 AUTO/DXGI（`dxgi_swapchain=1 dxgi_presents=4 dxgi_dirty_presents=3`）与 WIC/GDI+dark（`gdi_presents=3 dwm_dark_applied=1`）两组烟测，`timed_out=0` 且全资源计数归零。 |
| **R-04** | 合入 `main` 前 `origin/main` 合并、三平台 CI 全绿（含已知 `test_windows_host.cpp:6256` 200 轮 WARP 采样相位注意项）及 `scripts/verify-clean-clone.sh` 独立干净克隆零回归 | D-01, D-02, D-05 | **已退休（`c=4`/`M-04`）**：PR `#9`（head `3ca3b32`）合入前 Run `49772186792` 三平台 CI（`ubuntu-latest`/`macos-latest`/`windows-latest`）全绿，经 `gh pr merge --merge`（未删分支）正式合入 `origin/main`（合并提交 `afaa4be`，与 `3ca3b32` 树零差异，20 产品/测试文件零过程文档混入）；`c=4` 验收者在 `origin/main`（`afaa4be`）独立干净克隆零手工修补跑通 `ensure-deps.sh`、`update-mbti.sh`（零漂移）、`check-docs.sh`、`test-native-host-gate.sh`、`ci.sh` 与 `verify-clean-clone.sh`（`CLEAN_CLONE_VERIFY_PASS moonbit_init=1 exported=33/33`），`.deps/*` 0 污染。 |

## 5. 验收契约（A 类）

### 契约 C-01：输入—渲染解耦与高频输入 VSync 帧合并（对应核心目标 1）

- **人口权威来源**：仓库内全部 10 个 MoonBit 包（`src/**/moon.pkg`）、`platforms/shared/test_c11_roundtrip.c`、`platforms/macos/test_macos_host.m` 与 `platforms/windows/test_windows_host.cpp` 中关于输入解耦、100 次高频 `MouseMove` 帧合并与 Live Resize 同步重绘的测试集。
- **信任基**：MoonBit 1.0 工具链（`native`/`js`/`wasm-gc`）、Clang/MSVC 严格零警告编译（`-Wall -Wextra -Werror` / `-W4 -WX`）及仓库既有门禁脚本 `scripts/ci.sh`。
- **未知即失败**：任何测试跳过、断言缺失、帧提交计数不为 `1`（针对 100 次 VSync 合并 `MouseMove`）或 Live Resize 同步提交计数为 `0`，均判失败。
- **残余容忍**：`0`（抄录自 Task 价值判断）。
- **资格化方式**：正向验证（100 次 `MouseMove` 合并为 `1` 次 `FrameCommit`/渲染且最终指针位置与悬停状态准确；Live Resize 当场同步提交）+ 负向对照（关闭 `vsync_coalescing` 或经旧 `dispatch_event` 同步路径投递同样输入，确认每次事件均触发提交，证明计数断言具有真实判别力）。
- **适用条件、应有结果与结束依据**：适用于所有同构三后端与双端原生宿主；全部门禁命令退出码 `0` 且 100 次合并实测 `commits == 1`、Live Resize 同步提交 `>= 1`、所有既有测试零退化即结束。
- **立项期真实切片运行**（证据：[baseline-ci.log](evidence/d0/baseline-ci.log)）：
  - 命令：`bash scripts/ci.sh`
  - 计数：通过 `561` 同构测试项（`189 native + 186 js + 186 wasm-gc`）+ `32` C11 + `52` macOS = `645` 项，失败 `0`，未知 `0`（新增长效 VSync 合并测试将在 `M-01`/`M-03` 纳入）。
  - 实测单位成本：整套本地 `scripts/ci.sh` 墙钟 `61s`（约 `0.095s/测试项`）。

### 契约 C-02：双模式屏幕可见交互窗口外壳与 GPU 交换链呈现（对应核心目标 2）

- **人口权威来源**：`platforms/macos/prism_macos_host.{h,m}`、`platforms/macos/test_macos_host.m`、`platforms/windows/prism_windows_host.{h,cpp}`、`platforms/windows/test_windows_host.cpp` 与 `scripts/test-native-hosts.sh` 的双端原生宿主测试与静态边界规则全集。
- **信任基**：macOS Cocoa/CoreText/QuartzCore/Metal 框架、Windows Win32/DWM/DirectWrite/Direct2D/D3D11(WARP)/DXGI 框架、GitHub Actions `macos-latest` 与 `windows-latest` 官方运行环境。
- **未知即失败**：`PRISM_MACOS=required` / `PRISM_WINDOWS=required` 下任一新增 Onscreen/交换链/外观/尺寸约束/中侧键/定时器断言失败、出现原生子控件替代自绘、或销毁后任一资源存活计数（`ct_live`/`image_live`/`a11y_live`/`menu_live`/`dw_live`/`solid_brush_live`/`swapchain_live`/`runtime_clean`）非零，均判失败。
- **残余容忍**：`0`（抄录自 Task 价值判断）。
- **资格化方式**：正向验证（macOS Onscreen `NSWindow`/`CAMetalLayer`+`presentsWithTransaction`/CG 回退/`NSTimer`；Windows Onscreen `WS_VISIBLE`/`WM_GETMINMAXINFO`/`DWMWA_USE_IMMERSIVE_DARK_MODE`/`WM_MBUTTON*`/`WM_XBUTTON*`/`IDXGISwapChain1::Present1` 脏矩形/GDI 回退/`SetTimer`）+ 负向对照（测试验证超限尺寸被 `min/max` 钳制、Headless 模式仍保持不可见/同步语义、非法参数返回错误码、禁用原生子控件 grep 门禁可捕获违规）。
- **适用条件、应有结果与结束依据**：本机实测 macOS 与 Windows 静态门禁，GitHub Actions CI 实测三平台全绿（无 GPU 环境按降级分支验证软件/WARP 回退仍零泄漏通过）。
- **立项期真实切片运行**（证据：[baseline-ci.log](evidence/d0/baseline-ci.log)、[exp-macos-metal-displaylink.log](evidence/d0/exp-macos-metal-displaylink.log)）：
  - 命令：`PRISM_C11=required PRISM_MACOS=required bash scripts/test-native-hosts.sh`（包含于 `ci.sh`）+ macOS Metal/DisplayLink 探针。
  - 计数：通过 `84` 项既有原生测试（`32 C11 + 52 macOS`）+ `1` 项 Windows 静态门禁 + `2` 项 macOS Metal 探针 = `87`，失败 `0`，未知 `0`。
  - 实测单位成本：原生宿主套组约 `35s/次`（含 250+200 轮长稳）；单次 Metal 探针约 `1s`。

### 契约 C-03：双端独立桌面 Demo（`prism_demo_app`）与三平台 CI 合入（对应核心目标 3）

- **人口权威来源**：`platforms/macos/prism_demo_app.m`、`platforms/windows/prism_demo_app.cpp`、`scripts/test-native-hosts.sh`、`scripts/check-docs.sh`、`scripts/verify-clean-clone.sh` 及 `.github/workflows/ci.yml` 三平台矩阵（`ubuntu-latest`、`macos-latest`、`windows-latest`）。
- **信任基**：GitHub Actions 三平台 CI、本机 `git clone` 独立干净克隆环境、`nm`/`dumpbin` 符号表检查工具。
- **未知即失败**：Demo 二进制未编译、符号表 `moonbit_init != 1`、烟测未输出 `*_DEMO_SMOKE_PASS` 或退出码非 `0`、任一 CI 平台非 `success`、`verify-clean-clone.sh` 失败或 `.deps/*` 被污染，均判失败。
- **残余容忍**：`0`（抄录自 Task 价值判断）。
- **资格化方式**：正向验证（`prism_demo_app --smoke-exit-after-frames 3 --blink-ms 40` 在本机 macOS、远端 `macos-latest` 与 `windows-latest` 实跑并打印帧数/闪烁次数/全零泄漏标志）+ 负向对照（确认无 `--smoke-exit-after-frames` 非法值如 `0`/`-1` 被拒绝或安全处理，且 `verify-clean-clone.sh` 独立替换 `app_entry.mbt` 仍全绿）。
- **适用条件、应有结果与结束依据**：PR 通过三平台 CI 全绿合入 `origin/main`，且验收者在 `origin/main` 独立干净克隆执行 `bash scripts/verify-clean-clone.sh` 零手工修补通过。
- **立项期真实切片运行**（证据：[baseline-ci.log](evidence/d0/baseline-ci.log) 及前序任务 `Q-02` `retro.md` 实测数据）：
  - 命令：`bash scripts/check-docs.sh` + `bash scripts/ci.sh`（本地 `61s`）；参考 `Q-02` 同仓干净克隆 `verify-clean-clone.sh` 实测 `70s`，三平台 CI 实测 `ubuntu-latest ~1m36s` / `macos-latest ~2m18s` / `windows-latest ~3m50s`。
  - 计数：基线文档/接口检查通过 `1/1`（`docs=4 links=44 scanned_files=140 root_pub=1 app_leaks=0`），失败 `0`，未知 `0`。

## 6. 圈计划

| 里程碑 | 状态 | 覆盖要求 | 前置 | 退休风险 | 初始步划分 | 验收命令与完成条件 | 预计圈数与依据 |
|---|---|---|---|---|---|---|---|
| **M-01** | `已完成` | R-01, R-02, R-03, R-06 | 无 | （竖切片，验证核心解耦与 macOS 方案） | `M-01.1`（1 步）：落地同构/C-ABI/Bridge `dispatch_event_only` 与 `WindowConfig` 可选元数据；落地 macOS 双模式外壳（`Onscreen`、`NSApplicationActivationPolicyRegular`、标题/最小最大尺寸/深浅色外观、`CAMetalLayer`+`presentsWithTransaction`+CG 回退、`CADisplayLink`+RunLoop VSync 帧合并、`NSTimer` 光标闪烁）及全套单测（含 100 次 `MouseMove` 合并为 1 帧 + Live Resize 同步重绘）；推送分支并开草稿 PR | `bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`bash scripts/update-mbti.sh` 零漂移；新增同构/C11/macOS 100 次合并为 1 帧 + Live Resize + Onscreen 外壳断言全绿；草稿 PR 已建且三平台 CI 触发。量反映不了的完成条件：既有 52 项 macOS 测试与 `verify-clean-clone.sh` 链接零破坏 | `1` 圈（竖切片集中同构+macOS，约 15–20m） |
| **M-02** | `已完成` | R-05, R-06 | M-01 | R-03（macOS 侧已退休） | `M-02.1`（1 步）：实现 `platforms/macos/prism_demo_app.m`（支持 `--smoke-exit-after-frames N`、`--blink-ms M`、`--dark`/`--light` 等），在 `scripts/test-native-hosts.sh` 中编译链接（校验单一 `moonbit_init`）并执行 `--smoke-exit-after-frames 3 --blink-ms 40` 烟测；本机跑通 `ci.sh`、`check-docs.sh`、`verify-clean-clone.sh` 并推送验证 `macos-latest` CI | `bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`bash scripts/verify-clean-clone.sh` 全绿；输出 `MACOS_DEMO_SMOKE_PASS` 且 `frames>=3`、`blink_ticks>=1`、`runtime_clean=1`、全资源归零；远端 `macos-latest` CI 绿 | `1` 圈（独立二进制与脚本集成，约 10–15m） |
| **M-03** | `已完成` | R-02, R-04, R-05, R-06 | M-02 | R-02, R-03（双端均已退休） | `M-03.1`（1 步）：落地 Windows 双模式外壳（`WS_OVERLAPPEDWINDOW \| WS_VISIBLE`、标题、`WM_GETMINMAXINFO` 最小/最大尺寸按 DPI 钳制、`DWMWA_USE_IMMERSIVE_DARK_MODE`、`WM_MBUTTON*`/`WM_XBUTTON*`、`IDXGISwapChain1` `FLIP_SEQUENTIAL` + `Present1` 脏矩形 + GDI 回退、标准 `GetMessageW`/`TranslateAcceleratorW`/`DispatchMessageW` + 帧节流合并主循环 + `SetTimer` 光标闪烁）、新增 `test_windows_host.cpp` 全套实测与 `platforms/windows/prism_demo_app.cpp`，接入 `scripts/test-native-hosts.sh`（含 `dwmapi.lib`、烟测与非 Windows 静态门禁）；推送草稿 PR 实测 `windows-latest` CI 全绿 | 本机 `bash scripts/ci.sh`（含 `WINDOWS_STATIC_OK`）+ `bash scripts/check-docs.sh` 全绿；草稿 PR 在 `windows-latest` CI 实测编译 `-W4 -WX`、`test_windows_host.exe`（含 100 次 `WM_MOUSEMOVE` 合并为 1 帧 + Live Resize + DXGI `Present1` + 中侧键 + 深色标题栏 + 200 轮长稳）及 `prism_demo_app.exe --smoke-exit-after-frames 3 --blink-ms 40` 输出 `WINDOWS_DEMO_SMOKE_PASS` 全绿零泄漏 | `2` 圈（含 1 圈远端 MSVC/DXGI 实测修补缓冲，参考 Q-02 M-03 实测；实测 1 圈一次通过） |
| **M-04** | `已完成` | R-06, R-07 | M-03 | R-04 | `M-04.1`（1 步）：合并最新 `origin/main`（`git fetch origin && git merge --no-edit origin/main`，不用 rebase），本机跑通 `ci.sh`、`check-docs.sh`、`verify-clean-clone.sh`，推送分支并将 PR 转正（`gh pr ready`），`gh pr checks onscreen-vsync-interactive-shell --watch` 确认 `ubuntu-latest`/`macos-latest`/`windows-latest` 三平台全绿后 `gh pr merge onscreen-vsync-interactive-shell --merge`（不传 `--delete-branch`） | PR 已正式合入 `origin/main`；合并前最新提交三平台 CI 全绿；验收者在 `origin/main` 独立干净克隆零手工修补跑通 `bash scripts/verify-clean-clone.sh` 且 `.deps/*` 0 污染 | `1–2` 圈（含 CI 等待与合并校验；实测 1 圈一次通过） |

- **进度量**：`未完成里程碑数(down)`，初值 `4`（每个里程碑由验收者独立核验通过后减 1 至 `0`）。

## 7. 估算与硬预算

- **预计总圈数 `C = 6`**（4 个里程碑各 1 步主跑 + 2 圈用于对抗性验收缺陷或 `windows-latest` DXGI/MSVC 实测修复缓冲）。
- **单位成本依据**（引用本项目上一个刚完工任务 `docs/lossless-locus-wire-and-rasterizer/retro.md` 实测值）：
  - 工作者：平均 `15.8m/步`（含本机与远端 CI 等待）；
  - 验收者：平均 `5.7m/圈`（含独立干净克隆 `verify-clean-clone.sh` 约 `1m10s` 与对抗性探针）；
  - 独立评审：平均 `3m/次`，运行期复评频率 `0/6`。
  - 下一次核对点：`c=2` 结束时对照实测墙钟与 `M-01`/`M-02` 缺陷率复核估算。
- **硬预算（独立于估算，不可上调）**：
  - 付费验证上限：`0 美元`（来源：Task 价值判断；已用量：`0 美元`）。
  - 圈数/墙钟硬上限：无用户显式设定硬限额（受上述 `0 美元` 付费上限约束）。
