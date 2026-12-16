```text
status: 已完成
design-round: 1/3
cycle: 6/6
current-milestone: M-04
milestones: 4/4
risks: 5/5
progress: 未完成里程碑数(down): 4, 3, 3, 2, 2, 1, 0
reentries: 0
next-step: 无（任务已完成）
```

# 无损 `@locus` 绘制流解码与双端全图元光栅化及首帧平台时序修复 — 设计文档

## 1. 背景与基线

- **任务起点 Git Revision**：`6004b0881a9c7f8fcbd4ee30acd599e37ca2d207`（分支 `lossless-locus-wire-and-rasterizer`，隔离 worktree `/Users/draco/Work/fluxionlab/prism/lossless-locus-wire-and-rasterizer`，从 `main` 切出）。
- **工具链与只读上游提交**：
  - `moon 0.1.20261207 (454d7df 2026-12-07)`、`node v26.13.0`、`Apple clang 21.0.0`。
  - `.deps/delta`: `fdbb1a366ce3d6f0c14a609d1eaed7fb3daeab03`
  - `.deps/layout`: `c36d709db611daa51ce74a2422cce39eb9185dd3`
  - `.deps/locus`: `bb7d9189293deb9def8e8677265867bb1a46705d`
- **基线全量门禁实测**（证据：`docs/lossless-locus-wire-and-rasterizer/evidence/d0/baseline-ci.log`，墙钟 `58.1s`）：
  - `bash scripts/ci.sh`：退出码 `0`（零警告）。
  - `bash scripts/check-docs.sh`：`DOCS_CHECK_PASS docs=4 links=44 scanned_files=126 root_pub=1 app_leaks=0`。
  - MoonBit 测试：`native 170/170`、`js 167/167`、`wasm-gc 167/167`（含 200 轮同构长稳）。
  - C11 往返：`C11_ROUNDTRIP_PASS tests=29 moonbit_init=1 bytes_rc=8210/8210 active_sessions=0 active_windows=0 runtime_clean=1 a11y_live=0 menu_live=0` + `ENDURANCE_200_C11_PASS`。
  - macOS 原生宿主：`MACOS_HOST_PASS tests=33 moonbit_init=1 bytes_rc=6993/6993 active_sessions=0 active_windows=0 menu_live=0 a11y_live=0 ct_live=0 ct_retain_anomalies=0 runtime_clean=1` + `ENDURANCE_200_MACOS_PASS`。
  - Windows 静态检查：`WINDOWS_STATIC_OK`。
- **源码现状核实**：
  - `platforms/shared/prism_wire.c`：`lr_read_paint`（L1702–L1761）读完 `LinearGradient` 的 `start`/`end`/`stops` 和 `RadialGradient` 的 `center`/`radius`/`stops` 即丢弃；`lr_read_vector_path`（L1802–L1851）读完 `fill_rule` 与所有路径命令即丢弃；`prism_locus_op_t` 未暴露渐变参数/色标视图与路径游标视图。
  - `platforms/macos/prism_macos_host.m`：`rasterize_commit_to_backing`（L1650–L1905）仅处理 `PRISM_PAINT_SOLID`，忽略 `PushClipPath`、`DrawPathFill`、`DrawPathStroke`、`DrawImage`、`StrokeAlignment`；`DrawBoxShadow`（L1863–L1892）无 `spread_radius`、无 `inset`、且以不透明黑路径填充导致半透明盒内留下实心黑块伪影；`characterIndexForPoint:`（L1073–L1090）仅返回 `istate.selected_start` 桩值。
  - `platforms/windows/prism_windows_host.cpp` & `prism_windows_text.cpp`：`rasterize_commit_to_backing`（L1616–L1903）仅处理 `PRISM_PAINT_SOLID`、逐指令 `CreateSolidColorBrush`/`Release`、`PushClipPath`/`DrawPathFill`/`DrawPathStroke`/`DrawImage`/`StrokeAlignment`/`BlendMode` 未实现、`DrawBoxShadow` 退化为硬边矩形且无 `inset`；`CreateTextFormat`（L195–L217）硬编码 `L"en-US"`；`prism_windows_host_create`（L2637–L2670）在窗口创建并完成 `root(ctx)` Run-Once 挂载后才调用 `prism_bridge_window_set_platform(handle, PRISM_PLATFORM_WINDOWS)`；`test_windows_host.cpp` 缺少 `test_custom_app_root_entry_windows`。
  - `src/app/desktop_runtime.mbt`（L136–L194）的 `DesktopRuntime::create_window` 与 `create_window_by_kind` **已支持** `platform~ : @focus.PlatformKind` 入参，无需修改 `src/app/`。

## 2. 目标与完成定义

| Task 目标 / 要求 | 确立方式 | 覆盖里程碑 |
|---|---|---|
| 核心目标 1（无损 `@locus` 全 17 类指令解码 + RGBA8 图像池） | A 类契约 `C-01`：C11 往返套件逐字段解码校验全部 17 类指令、恶意载荷拒绝、图像池创建/查找/释放/零泄漏与 C++17 头文件探测 | `M-01` |
| 核心目标 2（macOS + Windows 全图元光栅化、字形命中、COM 缓存与 Locale） | A 类契约 `C-02`：macOS 本机离屏像素回读（Metal + CG 双后端）与 `characterIndexForPoint:` CoreText 命中测试；Windows `windows-latest` CI MSVC + Direct2D/D3D11 WARP + DirectWrite 像素回读、COM 零泄漏与 Locale 测试 | `M-02`, `M-03` |
| 核心目标 3（增量兼容 C-ABI 首帧平台入口、Windows 自定义根对称测试、零交集边界与三平台全绿合入 `main`） | A 类契约 `C-03`：`bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`bash scripts/verify-clean-clone.sh`、`git diff --name-only origin/main...HEAD` 边界断言、GitHub Actions 三平台 PR 全绿合入与 `origin/main` 干净克隆验收 | `M-01`, `M-03`, `M-04` |
| `R-01`（承重：核心目标 1） | `prism_wire.{h,c}` 零拷贝暴露渐变/路径/图像/阴影/描边对齐/混合模式 + C11 单测 | `M-01` |
| `R-02`（承重：核心目标 1） | `prism_image_pool.{h,c}` 实现 + 接入 `scripts/test-native-hosts.sh` + C11/双端销毁归零单测 | `M-01`, `M-02`, `M-03` |
| `R-03`（承重：核心目标 2） | macOS 宿主渐变/路径/裁剪/内外模糊阴影/描边对齐/图像/`characterIndexForPoint:` + 像素回读与命中单测 | `M-02` |
| `R-04`（承重：核心目标 2） | Windows 宿主渐变/路径/裁剪/内外模糊阴影/描边对齐/图像/混合模式/缓存画刷/系统与可配置 Locale + CI 像素回读单测 | `M-03` |
| `R-05`（承重：核心目标 3） | `src/spine_native/` + `prism_spine_bridge.{h,c}` 新增 `*_with_platform`（保留旧签名不变）+ `prism_windows_host_create` 首帧传 `PRISM_PLATFORM_WINDOWS` + `test_custom_app_root_entry_windows` + 首帧平台探针单测 | `M-01`, `M-03` |
| `R-06`（承重：核心目标 1、2、3） | C11、macOS、Windows 新增全部逐像素回读、命中、Locale 与首帧平台测试 | `M-01`, `M-02`, `M-03` |
| `R-07`（承重：核心目标 3） | `git diff --name-only origin/main...HEAD` 严格仅位于允许目录集合内 | `M-01`, `M-02`, `M-03`, `M-04` |
| `R-08`（承重：核心目标 3） | 全部既有测试与 200/250 轮长稳零退化 + 三平台 CI 全绿合入 `main` + 干净克隆复验 | `M-04` |

**完成定义**：全部核心目标契约 `C-01`、`C-02`、`C-03` 通过，全部风险 `R-01..R-05` 退休，全部里程碑 `M-01..M-04` 状态为 `已完成`，且代码已通过三平台 CI 合入 `origin/main` 并在干净克隆上复验通过。

## 3. 决定登记

- **D-01：零拷贝 `prism_locus_op_t` 扩展与游标读取接口（替代动态分配数组）**
  - **结论**：沿用 `prism_a11y_node_record_view_t` 与 `prism_menu_node_record_view_t` 的零拷贝视图模式，在 `prism_locus_op_t` 中扩展：
    - 渐变字段：`prism_vec2_t gradient_start; prism_vec2_t gradient_end; prism_vec2_t gradient_center; double gradient_radius; int32_t gradient_stop_count; const uint8_t *gradient_stops_le_bytes;`（配合访问函数 `prism_locus_op_gradient_stop(const prism_locus_op_t *op, int32_t index, double *out_offset, prism_color_t *out_color)` 安全小端读取，每条色标 40 字节：`f64 offset + 4 * f64 rgba`）；
    - 矢量路径字段：`int32_t path_fill_rule; int32_t path_command_count; const uint8_t *path_commands_le_bytes; int32_t path_commands_wire_bytes;`（配合游标 `prism_locus_path_cursor_t` + `prism_locus_path_cursor_init` + `prism_locus_path_next_cmd` 产出 `prism_locus_path_cmd_t { int32_t tag; prism_vec2_t p0, p1, p2; }`）。
    - 新增枚举常量宏：`PRISM_FILL_RULE_NON_ZERO (0)` / `PRISM_FILL_RULE_EVEN_ODD (1)`、`PRISM_PATH_CMD_MOVE_TO (0)` .. `PRISM_PATH_CMD_CLOSE (4)`、`PRISM_STROKE_ALIGN_CENTER (0)` / `INSIDE (1)` / `OUTSIDE (2)`、`PRISM_BLEND_MODE_NORMAL (0)` .. `CLEAR (9)`、`PRISM_IMAGE_FIT_FILL (0)` .. `NONE (4)`。
  - **理由**：零堆分配、零泄漏风险、与现有 `prism_frame_commit_view_t` 借用生命周期完全一致，单帧遍历开销 $O(1)$。
  - **证据**：`.deps/locus/src/display_list/wire_encode.mbt` L74–L112 & L213–L318 与 `platforms/shared/prism_wire.c` L1677–L1851。
  - **被否替代方案**：在 `prism_locus_op_t` 内 `malloc` 色标/命令数组（引入逐 op 释放义务与失败路径泄漏风险）。
  - **返工后果**：若错，仅需调整 `prism_wire.{h,c}` 与双端调用方，但必须在 `M-01` 冻结以免返工 `M-02`/`M-03`。

- **D-02：共享 RGBA8 图像资源池 `platforms/shared/prism_image_pool.{h,c}` 与双链接拓扑兼容（修正 `B-01`）**
  - **结论**：在 `platforms/shared/` 落地便携 ISO C11 图像注册表（无任何 OS 头文件依赖，带 `extern "C"` 兼容 C++17），并采用**单符号归属 + 双链接拓扑兼容**的文件组织：
    - `platforms/shared/prism_image_pool.h`：公开接口头文件，声明完整 RGBA8 图像资源池 API（以正 31 位 `@locus.ImageId` `1..2147483647` 为键）：
      - `prism_image_pool_init(pool, start_id, destroy_fn, destroy_ctx)` / `prism_image_pool_deinit(pool)`（返回泄漏数）与 `prism_image_pool_clear(pool)`（释放所有条目并触发原生销毁回调）；
      - `prism_image_pool_register_rgba8(pool, width, height, rgba8_pixels, stride_bytes, out_image_id)`（深拷贝 RGBA8 像素并自动分配正 31 位 ID）与 `prism_image_pool_register_rgba8_with_id(pool, image_id, width, height, rgba8_pixels, stride_bytes)`；
      - `prism_image_pool_get(pool, image_id)`（返回只读条目视图 `width`/`height`/`rgba8_pixels`/`native_handle`/`native_generation`）与 `prism_image_pool_is_live(pool, image_id)` / `prism_image_pool_live_count(pool)`；
      - `prism_image_pool_set_native(pool, image_id, native_obj, generation)`（替换旧原生对象时自动调用 `destroy_fn`）、`prism_image_pool_invalidate_all_native(pool)`（Windows 设备丢失/重建时释放全部旧 `ID2D1Bitmap` 但保留 RGBA8 源像素以便自动重建）；
      - `prism_image_pool_release(pool, image_id)`（释放条目像素并触发 `destroy_fn`）；
      - `prism_image_pool_abi_version(void)`（独立编译单元探针符号，由 `test_c11_roundtrip.c` 调用，不由 `prism_macos_host.m` 或 `prism_windows_host.cpp` 调用）。
    - `platforms/shared/prism_image_pool_impl.h`：保存上述全部核心 `prism_image_pool_*` 外部符号实现，**仅由已纳入 `scripts/verify-clean-clone.sh` L428 & L565 原 5 文件列表的 `platforms/shared/prism_text_pool.c` 经 `#include "prism_image_pool_impl.h"` 编入单一目标文件**。
    - `platforms/shared/prism_image_pool.c`：包含 `prism_image_pool.h` 并仅定义独立 ABI 探针符号 `prism_image_pool_abi_version(void)`，按 `R-02` 纳入 `scripts/test-native-hosts.sh` 的 C11 / macOS / Windows 编译与 C++17 头文件探测，保证与 `prism_text_pool.o` 链接时**零重复符号、零空翻译单元警告**，且在不修改 `scripts/verify-clean-clone.sh`（仅链接原 5 个共享 `.c`）时 `prism_macos_host.m` 仍**零未定义符号、零警告通过**。
  - **理由**：同时满足 `R-02`（独立图像池模块与 `test-native-hosts.sh` 接入）、`R-07`（禁改 `scripts/verify-clean-clone.sh`）与 `R-08`/`C-03`（`verify-clean-clone.sh` 零手工修补通过），并把 RGBA8 源像素与可失效 GPU 句柄解耦以支持 Windows `DXGI_ERROR_DEVICE_REMOVED` 无缝重建。
  - **证据**：`scripts/verify-clean-clone.sh` L425–L429 & L561–L566；双链接拓扑最小编译链接实验 `docs/lossless-locus-wire-and-rasterizer/evidence/d1/exp-b01-dual-link.log`（Topology A 5 文件 `TOPO_A_PASS`、Topology B 6 文件 C11 `TOPO_B_C11_PASS` 与 macOS `TOPO_B_MACOS_PASS`、C++17 头文件探测 `CXX17_PROBE_PASS` 均零错误零警告）。
  - **被否替代方案**：(1) 将全部核心符号放进独立 `prism_image_pool.c`（在未修改的 `scripts/verify-clean-clone.sh` 5 文件链接下触发未定义符号失败）；(2) 各自在 macOS/Windows 单独维护散列表（违背 Q-02 共享注册表要求并引发双端漂移）；(3) 全头文件 `static inline` 实现（无法持有单一进程级符号且在 C11/C++17 混合告警面更大）。
  - **返工后果**：已在立项期通过双拓扑实验关闭 `B-01`，`M-01..M-04` 无跨里程碑链接返工风险。

- **D-03：纯增量兼容的 C-ABI 首帧 `PlatformKind` 窗口创建入口与探针**
  - **结论**：
    - 在 `src/spine_native/spine_native.mbt` 保留原有 `prism_window_create`、`prism_window_create_app`、`prism_window_create_utf16_probe` 签名与行为 100% 不变（保障 `scripts/verify-clean-clone.sh` 零修改通过）；
    - 新增导出符号：
      - `prism_window_create_with_platform(app_kind : Int32, width : Double, height : Double, scale_factor : Double, platform_tag : Int32) -> UInt64`（`app_kind == APP_KIND_CUSTOM` 时路由到 `window_create_app_with_platform`）；
      - `prism_window_create_app_with_platform(width : Double, height : Double, scale_factor : Double, platform_tag : Int32) -> UInt64`；
      - `prism_window_create_platform_probe_with_platform(width : Double, height : Double, scale_factor : Double, platform_tag : Int32) -> UInt64`（挂载仅在 Run-Once 首帧读取 `ctx.focus_manager().platform()` 并输出静态文本 `"MOUNT_PLATFORM=MacOS"` / `"MOUNT_PLATFORM=Windows"` 的探针根，用于 C11 与双端宿主客观验证 Run-Once 首帧挂载期间即生效正确平台）；
    - 在 `platforms/shared/prism_spine_bridge.{h,c}` 对应新增 `prism_bridge_window_create_with_platform`、`prism_bridge_window_create_app_with_platform`、`prism_bridge_window_create_platform_probe_with_platform`（严格校验 `platform_tag` 仅允许 `PRISM_PLATFORM_MACOS (0)` / `PRISM_PLATFORM_WINDOWS (1)`，非法返回 `PRISM_ERR_INVALID_ARG`）；
    - `prism_windows_host_create` 直接调用 `*_with_platform(..., PRISM_PLATFORM_WINDOWS, ...)`（`prism_macos_host_create` 直接调用 `*_with_platform(..., PRISM_PLATFORM_MACOS, ...)`）。
  - **理由**：严格满足 Q-02 增量兼容要求、`scripts/verify-clean-clone.sh` 兼容性以及「严禁修改 `src/app/`」边界。
  - **证据**：`src/app/desktop_runtime.mbt` L136–L194 已接受 `platform~`；`scripts/verify-clean-clone.sh` L192–L218 依赖原有符号签名。
  - **被否替代方案**：修改现有 `prism_window_create` 签名（破坏 `verify-clean-clone.sh` 与 Q-02 明文约束）。
  - **返工后果**：低；接口简单且增量。

- **D-04：双端高阶图元统一渲染语义（渐变、路径、内外模糊阴影、描边对齐、图像适配、混合模式）**
  - **结论**：
    1. **线性/径向渐变**：
       - macOS：用 `CGGradientCreateWithColorComponents` + `CGContextClip`（或对描边用 `CGContextReplacePathWithStrokedPath` + `CGContextClip`）+ `CGContextDrawLinearGradient` / `CGContextDrawRadialGradient`（带 `kCGGradientDrawsBeforeStartLocation | kCGGradientDrawsAfterEndLocation`），严格 `CGGradientRelease`。
       - Windows：用 `rt->CreateGradientStopCollection` + `CreateLinearGradientBrush` / `CreateRadialGradientBrush`（支持 `Fill*` 与 `Draw*` 描边，使用后立即 `Release`）。
    2. **矢量路径与裁剪**：
       - macOS：`CGMutablePathRef` 完整翻译 `MoveTo`/`LineTo`/`QuadTo`(`CGPathAddQuadCurveToPoint`)/`CubicTo`(`CGPathAddCurveToPoint`)/`Close`(`CGPathCloseSubpath`)；`DrawPathFill` 按 `path_fill_rule` 区分 `CGContextFillPath`（NonZero）与 `CGContextEOFillPath`（EvenOdd）；`PushClipPath` 区分 `CGContextClip` 与 `CGContextEOClip`。
       - Windows：`ID2D1PathGeometry` + `ID2D1GeometrySink`（`SetFillMode(WINDING/ALTERNATE)`，处理无前导 `MoveTo` 与多子路径、`AddQuadraticBezier`、`AddBezier`、`EndFigure(CLOSED/OPEN)`；闭合路径用 `D2D1_FIGURE_BEGIN_FILLED`）；`PushClipPath` 通过 `push_host_layer(..., path_geom, ...)` 压入 `PRISM_WIN_CLIP_LAYER` 并在 `PopClip` 对称弹出释放。
    3. **外阴影与 `inset` 内阴影（零半透明盒内部实心黑块伪影）**：
       - **外阴影 (`shadow_inset == 0`)**：
         - 阴影投射体为 `rounded_rect` 按 `spread_radius` 胀缩（圆角半径同步正向扩大/缩减钳制到 `>= 0`；负 `spread_radius` 使尺寸 `<= 0` 时跳过），平移 `shadow_offset`。
         - 必须裁剪排除原始 `rounded_rect` 内部（macOS：`[大外框 + box_path]` 配 `CGContextEOClip`；Windows：构造 `EXCLUDE` 或 `ALTERNATE` 反转几何蒙版，仅允许在 `box_path` 外部绘制），彻底杜绝半透明背景盒内部出现黑色/深色实心伪影。
         - macOS 使用离屏偏移投射法（将投射体平移至裁剪区外 `(+far, 0)`，将 `CGContextSetShadowWithColor` 的偏移按设备缩放系数设置为对应反移 + `shadow_offset`，模糊半径乘以 `scale_factor`），或离屏高斯模糊，确保只绘制真实高斯模糊阴影而不绘制投射体本身。
         - Windows 在 `d2d_dc != nullptr`（D3D11 HW & WARP）上将投射体渲染到临时离屏 `ID2D1Bitmap1`（或 `ID2D1CommandList`），通过 `CLSID_D2D1GaussianBlur`（`standardDeviation = blur_radius * 0.5`、`OPTIMIZATION_BALANCED`、`BORDER_MODE_SOFT`）绘制到主目标（受外部排除裁剪层保护）；在 WIC 软件路径上使用可分离高斯/盒式模糊或柔和衰减回退，绝不退化为硬边无模糊实心矩形。
       - **内阴影 (`shadow_inset != 0`)**：
         - 严格裁剪至原始 `rounded_rect` 内部（盒外零像素污染）。
         - 构造「大外框减去按 `spread_radius` 收缩并平移 `shadow_offset` 后的内孔」环形路径（若内孔宽/高 `<= 0` 则盒内直接填充阴影色），对其施加与外阴影一致的真实高斯模糊后绘制在盒内裁剪区中。
    4. **`StrokeAlignment` (`Center`/`Inside`/`Outside`)**：
       - 矩形/圆角矩形：
         - `Center`：按原边界以 `stroke_width` 描边。
         - `Inside`：向内缩进 `stroke_width * 0.5` 绘制（若 `stroke_width >= min(w, h)` 则直接填充原形状，保证永不超出外边界）。
         - `Outside`：向外扩张 `stroke_width * 0.5` 绘制（圆角半径同步 `+ stroke_width * 0.5`），保证内边界不侵入盒内。
       - 任意闭合矢量路径：
         - `Inside`：先裁剪到路径内部（按 `fill_rule`），再以 `2 * stroke_width` 居中描边；
         - `Outside`：先以反转蒙版排除路径内部，再以 `2 * stroke_width` 居中描边；
         - 开放路径按 `@locus` 语义（`StrokeStyle::effective_path_outset`）回退 `Center`。
    5. **`DrawImage`**：
       - 从共享 `prism_image_pool_t` 查找 `op.image_id`；未注册时安全跳过不崩溃；按 `op.has_source_rect` 计算源矩形（钳制到 `[0, img_w] x [0, img_h]`），按 `op.image_fit`（`Fill`/`Contain`/`Cover`/`ScaleDown`/`None`）计算目标绘制框；若 `op.image_radii` 非零或 `Cover`/`None` 溢出目标框则按目标圆角矩形/矩形裁剪。
       - macOS 惰性创建并缓存 `CGImageRef`（`CGDataProviderCreateWithData` 或拷贝 `CFDataRef` 确保与池像素生命周期解耦，销毁回调 `CGImageRelease`）；Windows 在 `rt` 上惰性创建 `ID2D1Bitmap`（RGBA8→BGRA8 预乘上传，销毁回调 `Release`，设备丢失时 `prism_image_pool_invalidate_all_native` 全部释放）。
    6. **`BlendMode`（Windows 补齐）**：
       - 在 `d2d_dc != nullptr`（HW & WARP）上支持全部 10 种 `@locus.BlendMode`：`Normal` 走现有 `PushLayer`；`PlusLighter` 使用 `D2D1_PRIMITIVE_BLEND_ADD`（或离屏图层合成）；`Multiply`/`Screen`/`Overlay`/`Darken`/`Lighten` 将层内容渲染到离屏 `ID2D1Bitmap1` 后结合当前背板快照经 `CLSID_D2D1Blend` 合成；`SrcIn`/`DstIn`/`Clear` 经 `CLSID_D2D1Composite` / `D2D1_PRIMITIVE_BLEND_COPY` 合成。
  - **理由**：全面对齐 `.deps/locus` 语义，双端在无独显 CI（macOS CG/Metal + Windows D3D11 WARP）均可逐像素确定性验证。
  - **证据**：`.deps/locus/src/primitive/{paint,path,visual}.mbt` 与 `platforms/{macos,windows}/prism_*_host.*`。
  - **被否替代方案**：用纯 CPU 软件光栅化替换 CoreGraphics/Direct2D（违背双端原生图形架构）。
  - **返工后果**：若 Windows `CLSID_D2D1GaussianBlur`/`CLSID_D2D1Blend` 在 WARP 下有边界差异，记为 `R-03` 在 `M-03` 实测并按分支处理。

- **D-05：macOS `characterIndexForPoint:` 对接 CoreText 真实命中（零 `src/app/` 改动）**
  - **结论**：在 `prism_macos_host_t` 记录 `mac_window_caret_rect` 最近一次回调的 `last_caret_query_shaped_text_id` 与 `last_caret_query_local_rect`。在 `characterIndexForPoint:(NSPoint)point` 中：
    1. 将屏幕坐标转窗口坐标再转翻转视图坐标 `view_pt`，若 `!NSPointInRect(view_pt, [self bounds])` 返回 `NSNotFound`；
    2. 查询 `prism_bridge_window_query_interaction_state`，若无聚焦编辑器返回 `NSNotFound`；
    3. 清零 `h->last_caret_query_shaped_text_id`，调用 `prism_bridge_window_query_ime_rect_for_range(h->window_handle, 0, 0, &r0)`——该调用同步触发 `mac_window_caret_rect` 捕获聚焦编辑器的准确 `shaped_text_id` 与局部光标框 `local_r0`，同时返回偏移 `0` 的精确世界坐标框 `r0.world_rect`（自动包含全部容器偏移、滚动偏移与变换）；
    4. 计算 `local_x` / `local_y`（支持缩放比例），调用 `prism_macos_text_hit_test_point(&h->text_engine, shaped_id, local_x, local_y, &hit_valid, &hit)`（底层即 CoreText `CTLineGetStringIndexForPosition` 且保护 UTF-16 代理对不分裂），返回 `(NSUInteger)hit.utf16_offset`（若编辑器文本为空且 `r0.valid`，返回 `0`）。
  - **理由**：100% 遵守 Q-02 零修改 `src/app/` 边界，无脏区缓存过期风险，与现有 CoreText 命中测试代码单一来源。
  - **证据**：`src/app/session.mbt` L1540–L1585、`src/editor/view.mbt` L1440–L1464、`platforms/macos/prism_macos_text.m` L828–L969。
  - **被否替代方案**：修改 `src/app/` 新增编辑器查询接口（违反 `R-07` 与并行 `Q-01` 的零交集文件隔离）。
  - **返工后果**：极低，已在立项期通过源码调用链验证退休 `R-02`。

- **D-06：Windows `ID2D1SolidColorBrush` 复用缓存与 DirectWrite 系统/可配置 Locale**
  - **结论**：
    - 在 `prism_windows_host_t`（以及按需传给 `prism_windows_text_draw`）维护单一可复用 `ID2D1SolidColorBrush *solid_brush`（惰性创建于当前 `rt`，绘制前通过 `SetColor(...)` 原地更新颜色，在 `teardown_graphics_device_and_backing`、`allocate_backing_surface` 重建 `rt` 及宿主销毁时释放归零），并增加统计计数器（如 `solid_brush_create_count`）验证整个渲染帧/200 轮长稳中仅创建常量级画刷而非随 `Draw*` 指令线性增长。
    - 在 `prism_windows_text_engine_t` 增加 `wchar_t locale_name[LOCALE_NAME_MAX_LENGTH]` 字段：`prism_windows_text_engine_init` 默认调用 `GetUserDefaultLocaleName(engine->locale_name, LOCALE_NAME_MAX_LENGTH)`，若失败或返回空串则回退 `L"en-US"`；新增 `prism_windows_text_set_locale(engine, locale_utf16)` 与 `prism_windows_host_set_text_locale(host, locale_utf16)`（传 `NULL` 或空串恢复系统默认），供无头测试注入 `L"zh-CN"` / `L"ja-JP"` 并验证实际传给 `IDWriteFactory::CreateTextFormat` 的 Locale 生效且塑形/绘制正常。
  - **理由**：直接消除逐指令 COM 创建销毁抖动，严格满足 Q-02 对 DirectWrite Locale 的全部要求。
  - **证据**：`platforms/windows/prism_windows_host.cpp` L1725–L1885、`platforms/windows/prism_windows_text.cpp` L195–L217 & L471–L525。
  - **被否替代方案**：保留逐指令创建画刷或仅在编译期宏切换 Locale（不满足运行期无头测试多 Locale 切换与消除 COM 抖动要求）。
  - **返工后果**：低。

## 4. 风险清单

| 编号 | 不确定的量 | 依赖它的决定 | 状态 | 消除方式与分支 |
|---|---|---|---|---|
| `R-01` | `@locus` 全部 17 类绘制指令线缆格式与 `DesktopRuntime::create_window*` 是否已支持 `platform` 入参（无需改 `src/app/`） | `D-01`, `D-03` | **已退休**（立项期） | 立项期已核实 `.deps/locus/src/display_list/wire_encode.mbt` 全 17 类编码及 `src/app/desktop_runtime.mbt` L136–L194 已带 `platform~` 入参，无需触碰 `src/app/` 或 `.deps/*` |
| `R-02` | macOS `characterIndexForPoint:` 在不修改 `src/app/` 的前提下能否获取聚焦编辑器精确 `shaped_text_id` 与世界原点 | `D-05` | **已退休**（立项期） | 立项期已核实 `query_ime_rect_for_range(0, 0)` 同步经 `AppSession` → `TextEditorView::ime_candidate_world_rect` → `mac_window_caret_rect` 传入聚焦编辑器真实 `shaped_text_id` 与局部框并返回精确世界框 |
| `R-03` | Windows `windows-latest` CI（无独显 `D3D_DRIVER_TYPE_WARP`）下 `CLSID_D2D1GaussianBlur` / `CLSID_D2D1Blend` / `CLSID_D2D1Composite` 链接（`dxguid.lib`）及像素精度表现 | `D-04`, `D-06` | **已退休**（`M-03` / `c=5`） | 经 `15bcbfb` PR #7 Run `49744086442` `windows-latest` MSVC `-std:c++17 -MT -W4 -WX` 零警告实测 56 项全绿（`AUTO` + `D3D11-WARP` + `WIC`、`dw_live=0`/`dw_nonzero_final_release=0`/`image_live=0`/`solid_brush_live=0`、`ENDURANCE_200_WINDOWS_PASS` `solid_brushes=400/400` `max_brush_per_host=1` `slope_kb_r=-23.47`）及 `DEF-02` 正式闭合（证据 `evidence/cycle-5/verifier-windows-ci-49744086442.log`、`verifier-def02-asan-sm.log`） |
| `R-04` | macOS `CGContextSetShadowWithColor` 在翻转 CTM + Retina 2x 下的偏移方向、模糊缩放及与 `CGContextEOClip` 组合时半透明盒内部像素洁净度 | `D-04` | **已退休**（`M-02` / `c=3`） | 经 `b043cb7` 独立干净克隆 Metal/CG 双后端 1x/2x 52 项测试与 5 组对抗性探针（含 4K@2x 最右侧、局部脏区远距/尾迹/盒内、旋转/镜像、屏外大偏移与极端 spread）实测全绿闭合（证据 `evidence/cycle-3/verifier-clean-clone.log`、`verifier-adversarial-probe.log`） |
| `R-05` | 并行 `Q-01` 同期合入 `main` 时潜在的合并冲突或 `scripts/verify-clean-clone.sh` 兼容性回归 | `D-03`, `R-07` | **已退休**（`M-04` / `c=6`） | 无冲突合入含 `Q-01`（`abe6f8a`）的最新 `origin/main`，PR #7 经三平台 CI Run `49749388546` 全绿合入 `origin/main`（`097fd2e`），`c=6` 验收者在 `origin/main` 独立干净克隆上复验 `verify-clean-clone.sh`、`ci.sh`、`check-docs.sh`、`check-rc-cleanup.sh` 全部零警告通过，20 变更文件 0 越界（证据 `evidence/cycle-6/verifier-origin-main-clean-clone.log`、`verifier-boundary-and-abi.log`） |

## 5. 验收契约

### 契约 `C-01`（对应核心目标 1：无损 `@locus` 解码与 RGBA8 图像池）

- **类型**：A 类（已有可执行门禁扩展）
- **人口的权威来源**：`.deps/locus/src/display_list/wire_types.mbt` 定义的全部 17 类 `OP_*`（`1..=17`）、`Paint` 4 类、`PathCommand` 5 类、`FillRule` 2 类、`StrokeAlignment` 3 类、`BlendMode` 10 类、`ImageFit` 5 类、`BoxShadow` 全字段，以及 `prism_image_pool.{h,c}` 公开生命周期操作。
- **适用条件与结束依据**：在 `platforms/shared/test_c11_roundtrip.c` 中覆盖全部 17 类指令编码/解码无损往返、非法/截断/越界载荷拒绝及图像池注册/查询/原生句柄失效/释放归零；通过 `bash scripts/test-native-hosts.sh` 中 C11（`-std=c11 -Wall -Wextra -Werror`）与 C++17 头文件探测（`-std=c++17 -Wall -Wextra -Werror`）零警告通过即结束。
- **信任基**：系统 C11/C++17 编译器（`clang` / MSVC `cl.exe`）、`moon` 编译器、现有 `scripts/test-native-hosts.sh` 门禁。
- **未知即失败**：任何未知 opcode / enum tag / 非零 padding / 非有限浮点 / 池泄漏均使测试以非零码失败。
- **残余容忍**：`0`（抄录自 Task「价值判断」）。
- **资格化方式**：正向验证（全部 17 类指令完整字段往返通过）+ 负向验证（篡改色标数、路径命令 tag、负半径、截断载荷、非法 `platform_tag`、重复/无效图像 ID 均返回预期 `PRISM_ERR_*` 错误码）。
- **立项真实切片运行**：`bash scripts/ci.sh` 中 C11 门禁基线运行（证据：`docs/lossless-locus-wire-and-rasterizer/evidence/d0/baseline-ci.log`）—— 通过 `29` 项、失败 `0`、未知 `0`、`bytes_rc=8210/8210`、`runtime_clean=1`；整套 `ci.sh` 墙钟 `58.1s`（其中 C11 编译+运行+250 轮压测约 `12s`，单个 C11 测试项中位耗时 `<0.1s`）。

### 契约 `C-02`（对应核心目标 2：macOS + Windows 双端全图元真实光栅化、字形命中与文本/COM 治理）

- **类型**：A 类（已有可执行门禁扩展）
- **人口的权威来源**：Q-02 规定的双端图元与交互清单（线性渐变、径向渐变、二次/三次贝塞尔 `NonZero` vs `EvenOdd` 路径填充与描边、`PushClipPath`、`DrawBoxShadow` 外模糊阴影含 `spread` 且半透明盒内零黑块伪影 + `inset` 内阴影、`StrokeAlignment` `Center`/`Inside`/`Outside`、`DrawImage` 含 `ImageFit`/`source_rect`/`CornerRadii` 与销毁归零、`BlendMode`、macOS `characterIndexForPoint:` 多位置字形命中与代理对保护、Windows `ID2D1SolidColorBrush` 复用计数、Windows DirectWrite 系统 Locale + 中日韩可配置 Locale）。
- **适用条件与结束依据**：
  - macOS：本机与 `macos-latest` CI 运行 `bash scripts/test-native-hosts.sh`（`-fobjc-arc -Wall -Wextra -Werror`），在 Metal 与 CG 双后端上全部逐像素回读与字形命中测试通过，`ct_live=0`、`ct_retain_anomalies=0`、图像池存活 `0`、`runtime_clean=1` 且 200 轮长稳通过；
  - Windows：非 Windows 机通过 `WINDOWS_STATIC_OK`（扩展覆盖新增符号与测试函数名），`windows-latest` CI 运行 MSVC `-std:c++17 -W4 -WX` 编译并执行全部逐像素回读、画刷复用、Locale 与 COM 零泄漏测试（`dw_live=0`、`dw_nonzero_final_release=0`、图像池存活 `0`、`runtime_clean=1`、200 轮长稳通过）。
- **信任基**：macOS AppKit/CoreText/CoreGraphics/Metal、Windows Win32/DirectWrite/Direct2D/D3D11 WARP、GitHub Actions `macos-latest` 与 `windows-latest` 运行器。
- **未知即失败**：任一像素回读偏离断言容差、任一存活资源计数非零、任一编译警告均判失败。
- **残余容忍**：`0`。
- **资格化方式**：正向像素/坐标断言 + 负向边界断言（路径裁剪外像素保持背景色零污染、半透明盒内部无黑色实心阴影像素、内阴影盒外零溢出、`characterIndexForPoint:` 视图外返回 `NSNotFound`、无效 `ImageId` 不崩溃且零像素污染）。
- **立项真实切片运行**：`bash scripts/ci.sh` 中 macOS 宿主基线运行（证据：`docs/lossless-locus-wire-and-rasterizer/evidence/d0/baseline-ci.log`）—— macOS 通过 `33` 项、失败 `0`、未知 `0`、`ct_live=0`、`ct_retain_anomalies=0`、`runtime_clean=1`；Windows 静态检查 `WINDOWS_STATIC_OK`；macOS 全套编译+33 项+200 轮压测约 `18s`（单测试项中位耗时 `<0.15s`）。

### 契约 `C-03`（对应核心目标 3：增量兼容首帧平台 C-ABI、Windows 自定义根对称测试、零交集边界与三平台全绿合入 `main`）

- **类型**：A 类（既有门禁 + GitHub Actions 三平台 CI + 干净克隆验证）
- **人口的权威来源**：`src/spine_native/spine_native.mbt` 全部 `#export_name` 导出符号表、`git diff --name-only origin/main...HEAD` 变更文件全集、GitHub Actions 工作流 3 个平台作业（`ubuntu-latest`、`macos-latest`、`windows-latest`）。
- **适用条件与结束依据**：
  - `bash scripts/ci.sh` 零警告通过；
  - `bash scripts/check-docs.sh` 通过（0 坏链、0 私有路径、根包极简、`src/app/` 零泄漏）；
  - `bash scripts/verify-clean-clone.sh` 通过（验证既有 `prism_window_create_app` / `prism_bridge_window_create_app` 100% 兼容且 `moonbit_init == 1`）；
  - `git diff --name-only origin/main...HEAD` 严格只含允许目录集合内的文件；
  - PR 经 `gh pr checks lossless-locus-wire-and-rasterizer --watch` 确认三平台全绿后合入 `main`，验收者在 `origin/main` 干净克隆上复验通过。
- **信任基**：`scripts/ci.sh`、`scripts/check-docs.sh`、`scripts/verify-clean-clone.sh`、GitHub Actions 三平台 CI。
- **未知即失败**：任一越界文件、缺失符号、`moonbit_init != 1`、CI 作业非绿均失败。
- **残余容忍**：`0`。
- **资格化方式**：正向验证（首帧平台探针 `PRISM_PLATFORM_WINDOWS` 挂载期即产出 `"MOUNT_PLATFORM=Windows"`、`test_custom_app_root_entry_windows` 通过、旧签名调用兼容）+ 负向验证（非法 `platform_tag` 如 `-1`/`2` 返回 `PRISM_ERR_INVALID_ARG`）。
- **立项真实切片运行**：`bash scripts/ci.sh` + `bash scripts/check-docs.sh` 基线运行通过（墙钟 `58.1s`，`moonbit_init=1`，`DOCS_CHECK_PASS`）。

## 6. 圈计划

| 里程碑 | 状态 | 覆盖要求 | 前置 | 退休风险 | 进度量 | 估算圈数 |
|---|---|---|---|---|---|---|
| `M-01`（竖切）：无损 `@locus` 解码、RGBA8 图像池与首帧平台 C-ABI | `已完成` | `R-01`, `R-02`, `R-05`(ABI/C11), `R-06`(C11), `R-07` | 无 | 无（锁定三端契约接口） | 未完成里程碑数(down) | 1 圈 |
| `M-02`：macOS 全 17 类图元光栅化与 `characterIndexForPoint:` 字形命中 | `已完成` | `R-03`, `R-06`(macOS), `R-07` | `M-01` | `R-04` | 未完成里程碑数(down) | 2 圈 |
| `M-03`：Windows 全 17 类图元光栅化、COM 缓存、DirectWrite Locale 与自定义根对称测试 | `已完成` | `R-04`, `R-05`(Win), `R-06`(Win), `R-07` | `M-01` | `R-03` | 未完成里程碑数(down) | 2 圈 |
| `M-04`：合入 `main` 与 `origin/main` 干净克隆三平台终验 | `已完成` | `R-07`, `R-08` | `M-02`, `M-03` | `R-05` | 未完成里程碑数(down) | 1 圈 |

### 各里程碑完成条件与初始步划分

- **`M-01`（竖切片）**
  - **可观察结果**：`platforms/shared/prism_wire.{h,c}` 无损解码并暴露全部 17 类 `@locus` 指令（含渐变起止/中心/半径与色标访问函数、`VectorPath` 填充规则与命令游标）；`platforms/shared/prism_image_pool.{h,c}` 落地 RGBA8 图像注册表；`src/spine_native/` 与 `platforms/shared/prism_spine_bridge.{h,c}` 以纯增量方式新增 `*_with_platform` 窗口创建与首帧平台探针入口并更新 `src/spine_native/pkg.generated.mbti`；`scripts/test-native-hosts.sh` 接入 `prism_image_pool.c`；`test_c11_roundtrip.c` 全量覆盖通过；推送分支并创建草稿 PR 触发早期 CI。
  - **验收命令**：`bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`git diff --name-only origin/main...HEAD` 边界检查。
  - **量反映不了的完成条件**：草稿 PR 已创建且变更文件 100% 落在允许边界内；既有 `prism_window_create[_app]` 签名未改动。
  - **初始步划分**：`M-01.1`（一次工作会话完成 M-01 全部实现、单测、门禁与草稿 PR 推送）。

- **`M-02`（macOS 原生宿主全图元光栅化与字形命中）**
  - **可观察结果**：`prism_macos_host.{h,m}` 与 `prism_macos_text.{h,m}` 完整实现渐变、矢量路径填充/描边与 `PushClipPath`（区分 `NonZero`/`EvenOdd`）、外/内高斯模糊阴影（半透明盒内零黑色实心伪影）、`Inside`/`Outside` 描边对齐、`DrawImage`（对接 `prism_image_pool_t` 与 `CGImageRef` 零泄漏）、`BlendMode` 及真实 CoreText `characterIndexForPoint:`；`test_macos_host.m` 在 Metal 与 CG 双后端上通过全部新增逐像素回读与字形命中测试，`ct_live=0`、`ct_retain_anomalies=0`、图像池存活 `0`、`runtime_clean=1`。
  - **验收命令**：`bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`git diff --name-only origin/main...HEAD` 边界检查。
  - **量反映不了的完成条件**：`test_macos_host.m` 逐一覆盖 Q-02 要求的全部像素与字形命中场景且无静默降级；Metal 与 CG 双后端均通过。
  - **初始步划分**：`M-02.1`（完成 macOS 光栅化全图元、图像池接入、`characterIndexForPoint:` 修复与全量像素/命中测试并推送检查点）。

- **`M-03`（Windows 原生宿主全图元光栅化、COM 缓存、Locale 与自定义根对称测试）**
  - **可观察结果**：`prism_windows_host.{h,cpp}` 与 `prism_windows_text.{h,cpp}` 完整实现缓存复用 `ID2D1SolidColorBrush`、线性/径向渐变画刷、`ID2D1PathGeometry` 填充/描边/裁剪（区分 `WINDING`/`ALTERNATE`）、真模糊外阴影与 `inset` 内阴影（兼容 WARP 与 WIC，半透明盒内零伪影）、`Inside`/`Outside` 描边对齐、`ID2D1Bitmap` 图像池 `DrawImage`、`BlendMode`、系统默认与可配置 CJK Locale，并在 `prism_windows_host_create` 中传入 `PRISM_PLATFORM_WINDOWS`；`test_windows_host.cpp` 补齐 `test_custom_app_root_entry_windows` 及全部逐像素回读/画刷复用/Locale/首帧平台测试；更新 `scripts/test-native-hosts.sh` 链接库（如 `dxguid.lib`）与非 Windows 静态检查；推送草稿 PR 实测 `windows-latest`、`ubuntu-latest`、`macos-latest` 三平台 CI 全绿（退休 `R-03`）。
  - **验收命令**：本机 `bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`git diff --name-only origin/main...HEAD` 边界检查 + 远端草稿 PR `gh pr checks lossless-locus-wire-and-rasterizer --watch` 确认 `windows-latest` / `ubuntu-latest` / `macos-latest` 全绿。
  - **量反映不了的完成条件**：`windows-latest` CI 日志确认全部新增 Windows 测试实际编译运行通过且 `dw_live=0`、`dw_nonzero_final_release=0`、图像池存活 `0`、`ENDURANCE_200_WINDOWS_PASS`。
  - **初始步划分**：`M-03.1`（完成 Windows 全图元实现、Locale、画刷缓存、首帧平台接线与测试，推草稿 PR 验证三平台 CI；若 `windows-latest` 报编译或 WARP 像素差异则在同一步续用修复）。

- **`M-04`（合入 `main` 与干净克隆三平台终验）**
  - **可观察结果**：分支合并最新 `origin/main`（不用 rebase），`bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`bash scripts/verify-clean-clone.sh` 全绿，PR 转正并通过 `gh pr checks lossless-locus-wire-and-rasterizer --watch` 确认三平台全绿后以 `gh pr merge lossless-locus-wire-and-rasterizer --merge`（不传 `--delete-branch`）合入 `main`；验收者在 `origin/main` 干净克隆上完成全部终验。
  - **验收命令**：`bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`bash scripts/verify-clean-clone.sh`、`gh pr checks lossless-locus-wire-and-rasterizer --watch`、`git diff --name-only <base>...origin/main` 边界核对。
  - **量反映不了的完成条件**：PR 已合并至 `origin/main`，三平台 CI 绿色记录可查，干净克隆复验零手工修补通过。
  - **初始步划分**：`M-04.1`（同步 `origin/main`、全门禁 + 干净克隆自查、转正 PR、等待三平台 CI 全绿并合入 `main`）。

## 7. 估算与硬预算

- **预计总圈数 `C = 6`**：
  - 依据：本机完整 `bash scripts/ci.sh` 实测 `58.1s`，GitHub Actions 三平台 CI 单次实测约 `3–4 分钟`（参见 `docs/desktop-architecture-overview.md` 矩阵：ubuntu `1m51s`、macos `2m5s`、windows `3m23s`）。`M-01` 预计 1 圈（纯 C11 + MoonBit，本机可 100% 实测），`M-02` 预计 2 圈（macOS 光栅化含阴影/描边细节，留 1 圈像素微调缓冲），`M-03` 预计 2 圈（Windows 在远端 CI 实测 MSVC + WARP，留 1 圈远端编译/像素修正缓冲），`M-04` 预计 1 圈（合入与干净克隆终验）。
  - 假设：并行 `Q-01` 严格零文件交集无冲突；本机与 GitHub Actions 环境正常。
  - 下一次核对点：`M-01` 验收完成后核对实测每步墙钟与 CI 耗时。
- **硬预算**：
  - 付费验证上限：`0 美元`（来源：Task「价值判断」；当前已用 `0 美元`）。
  - 圈数与时间：无用户硬上限（`C = 6` 为估算值，不构成终止条件）。
