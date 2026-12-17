```text
status: 已完成
design-round: 0/3
cycle: 8/8
current-milestone: M-04
milestones: 4/4
risks: 4/4
progress: milestones_remaining(down): 4, 4, 3, 3, 2, 2, 2, 1, 0
reentries: 0
next-step: 无（任务已完成，交主 agent 写入终态总结、落盘同步并执行队列接力）
```

# 设计文档：Prism MoonBit 图像池 API、跨层时钟联动与外部多包桌面应用打包流水线

## 1. 背景与基线

- **Git 基线**：分支 `prism-image-api-and-external-app`，起始提交 `356d6134aa477d8fb7924803e273af2cca425d07`（基于已合入 `Q-01` 与 `Q-02` 的 `origin/main`），工作树干净。
- **只读上游提交**：
  - `.deps/delta`: `7a803b7c2da4c4f4e5f927fd14d47aaf78712b8e`
  - `.deps/layout`: `4639a577273d97fd9635fa73a875f631819d268f`（远端 CI 固定 `aa7a0a9256890d2c204b3a7a5b3a4c9bd69b9bea`）
  - `.deps/locus`: `51ecabf64e1aa16a222e028e22092f531191ebab`（远端 CI 固定 `116f929ff7db6be05f254072a23500578aa8f9cd`）
- **工具链**：`moon 0.1.20261207 (454d7df 2026-12-07)`、`moonc v1.0.0-rc2+ca74ebe6d (2026-12-04)`、`moonrun 0.1.20261207`。
- **基线门禁实测（`bash scripts/ci.sh`，耗时 `1m03s`）**：
  - `scripts/check-docs.sh`：`DOCS_CHECK_PASS docs=4 links=55 scanned_files=146 root_pub=1 app_leaks=0`
  - `scripts/check-rc-cleanup.sh`：`RC_CLEANUP_SELF_TEST_PASS cases=17 negative_rejected=14 positive_passed=3`；`RC_CLEANUP_PASS files=38 audited_structs=25 closure_enums=2 violations=0 unknown=0`
  - 三后端同构测试：`native 214/214`、`js 211/211`、`wasm-gc 211/211`（`--deny-warn` 全绿）
  - C11 往返套件：`C11_ROUNDTRIP_PASS tests=36 moonbit_init=1 bytes_rc=8837/8837 runtime_clean=1` + `ENDURANCE_200_C11_PASS rounds=250`
  - macOS 宿主套件：`MACOS_HOST_PASS tests=70 moonbit_init=1 bytes_rc=7786/7786 ct_live=0 image_live=0 runtime_clean=1` + `ENDURANCE_200_MACOS_PASS` + `prism_demo_app` 双烟测（`AUTO/Metal`、`CG-fallback+dark`）`MACOS_DEMO_SMOKE_PASS`
  - Windows 静态边界检查：`WINDOWS_STATIC_OK`
- **待闭环缺口核实**：
  1. `platforms/shared/prism_image_pool.{h,c}` 与双端宿主已有底层 RGBA8 图像池与 `CGImageRef`/`ID2D1Bitmap` 缓存（均按直通非预乘 RGBA8 消费），但 MoonBit 侧无注册/更新/解码/释放 API，`workspace_app_root` 仅在场景节点引用 `WORKSPACE_SHOWCASE_IMAGE_ID = 1001` 而未从 MoonBit 注册像素，`prism_demo_app` 中该图标槽位为空。
  2. `src/spine_native/` 仅通过修改 `app_entry.mbt` 的 `custom_app_root` 替换根视图，尚无公开 `register_app_root` / 初始 `WindowConfig` 透传 API，也无外部多包 `moon.mod` 打包脚本与三平台 CI 外部消费者测试。
  3. `Q-01` 已落地 `AppSession::advance_clock` / `has_active_timers_or_animations` 及 `ScrollView::sync_content_size_from_layout`，但尚未接通 `src/spine_native/` 与双端原生 VSync 循环、`AppSession::render_frame_wire` 尚未在 `patch_count > 0` 时调用 `sync_content_size_from_layout()`，Windows `WM_CHAR` 尚未在 `WM_KEYDOWN` 命中显式 `Ctrl+Alt+<key>` 快捷键后被抑制。
  4. `README.mbt.md`（第 153 行）与 `docs/desktop-architecture-overview.md`（第 189、201 行）仍写 `check-rc-cleanup.sh` 独立于 `scripts/ci.sh`，且未覆盖图像注册 API 与外部多包 `moon.mod` 打包流程。

## 2. 目标与完成定义

| 编号 | 对应核心目标 | 确立方式 |
|---|---|---|
| REQ-01 | 核心目标 1（承重） | `src/wire/` `"PRMI"` v1 协议与 `src/app/` 图像注册/更新/释放及作用域自动清理 API，三后端（`native`/`js`/`wasm-gc`）同构测试 + `scripts/check-rc-cleanup.sh` + `scripts/check-docs.sh` 全部通过 |
| REQ-02 | 核心目标 1（承重） | `src/spine_native/` + `platforms/shared/` + macOS ImageIO + Windows WIC 解码与渲染闭环，`workspace_app_root` 从 MoonBit 注册 `WORKSPACE_SHOWCASE_IMAGE_ID`，C11/macOS/Windows 宿主测试（含像素回读、错误输入不崩溃与零泄漏）与 `prism_demo_app` 烟测全绿 |
| REQ-03 | 核心目标 2（承重） | `src/spine_native/` 暴露 `register_app_root` / `clear_registered_app_root` / `set_initial_window_config` / `clear_initial_window_config` 与 C-ABI `prism_query_initial_window_config`，C11/macOS/Windows 与外部多包 `moon.mod` 集成测试通过 |
| REQ-04 | 核心目标 2（承重） | 单调时钟 C-ABI（`prism_window_advance_clock` / `prism_window_has_active_timers` / `prism_window_last_key_handled`）接通双端宿主，三项跨层联动守则（① 空闲唤醒先同步时钟且空步进跳过 `render_frame_wire`；② Windows AltGr 快捷键命中抑制后续 `WM_CHAR`；③ `patch_count > 0` 同步 `ScrollView::sync_content_size_from_layout()`）由同构 + C11 + macOS + Windows 回归测试实证 |
| REQ-05 | 核心目标 2（承重） | `scripts/gen-external-wrapper.mjs` + `scripts/build-macos-app.sh` + `scripts/build-windows-app.sh` 自动生成薄根 `foreign_library` 包装包、校验 `moonbit_init == 1` 与 100% `#export_name` 符号，产出可运行 macOS `.app`（含 `Info.plist`）与 Windows `.exe`，通过 `check-docs.sh` 零私有机路径检查 |
| REQ-06 | 核心目标 2（承重） | `scripts/test-external-app.sh` 在 `$TMPDIR` 创建 ≥2 子包的独立外部 `moon.mod` 消费者（自定义根、初始窗口配置、MoonBit RGBA8+PNG/文件图像、500ms 延迟 `Tooltip`、滚轮多行 `TextEditorView`、原生 `MenuBar`），接入 `scripts/test-native-hosts.sh` 并在三平台 CI 实跑全绿 |
| REQ-07 | 核心目标 3（承重） | 更新 `README.mbt.md`（同步 `src/README.mbt.md`）与 `docs/desktop-architecture-overview.md`，通过 `moon test` doctest 与 `bash scripts/check-docs.sh` |
| REQ-08 | 核心目标 3（承重） | 合并最新 `origin/main`，本机 `ci.sh` / `check-docs.sh` / `verify-clean-clone.sh` 全绿，PR 经 GitHub Actions `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台全绿后合入 `main`，验收者在 `origin/main` 干净克隆上复验通过 |

**完成定义**：全部核心目标契约通过，全部风险 `已退休`，全部里程碑 `M-01..M-04` 为 `已完成`，且分支已合入 `origin/main` 并由验收者在 `origin/main` 干净克隆上复验通过。

## 3. 决定登记

- **D-01：MoonBit 图像资源跨层协议采用 8 字节对齐小端 `"PRMI"` v1 帧级增量通道（在 `on_frame_commit` 之前发射）**
  - **结论**：仿照既有 `A11yUpdate`（`"PRMA"` v1）与 `MenuUpdate`（`"PRMM"` v1），在 `src/wire/` 新增 `ImageUpdateWire`（魔数 `"PRMI"`，版本 `1`，8 字节对齐小端，严格零填充/边界/溢出检查），包含 `seq`、`full_reset`、`removed_ids : Array[Int32]` 与 `upserts : Array[ImageUpsertRecordWire]`（枚举三种源：`0 = Rgba8(width, height, stride, bytes)`、`1 = EncodedBytes(bytes)`、`2 = FilePath(utf16_path)`）。在 `src/app/` 维护 `ImageRegistry`（于 `AppCore` 内，无闭包字段，零 RC 环风险；支持自动分配 `1..2147483647` 或显式 `ImageId`、RGBA8 尺寸/长度校验、PNG/JPEG 魔数校验、路径非空与无 NUL 校验，并通过 `OwnerScope::on_cleanup` 在作用域销毁时自动登记释放，`destroy_wire` 时发射 `full_reset=true` 与全部存活 ID 清理）。在 `src/spine_native/` 新增可选 `prism_window_image_vtable_t`（`PRISM_WINDOW_IMAGE_ABI_VERSION = 1U`，不破坏既有 vtable 兼容性），且在 `window_render_frame`、`window_dispatch_event_wire` 与 `window_destroy` 中于 `emit_window_commit_guarded` **之前**调用 `emit_window_image_guarded`。
  - **理由**：`root(ctx)` 在 `prism_window_create*` 返回 `window_handle` 之前即已执行，若用同步回调则在 `root(ctx)` 期间宿主尚未绑定窗口句柄；采用与 A11y/Menu 完全对称的帧级增量线缆并在 `on_frame_commit` 之前发射，既支持 `root(ctx)` 首帧注册即在 Frame 0 光栅化，又在纯同构 `VirtualHost`（`native`/`js`/`wasm-gc`）中零 FFI 确定性回放。
  - **证据位置**：`src/spine_native/spine_native.mbt:1482-1495`（`create_window` 先执行 `root(ctx)` 再返回句柄）与 `src/spine_native/spine_native.mbt:1623-1628`。
  - **被否替代方案**：同步 vtable 注册回调（在 `root(ctx)` 阶段无有效 `window_handle`，且破坏同构 `VirtualHost` 独立性）。
  - **若错了的返工后果**：需重做 `src/wire/`、`src/app/`、`src/spine_native/` 与双端宿主图像桥接层。

- **D-02：双端原生图像解码统一输出直通非预乘 RGBA8 存入 `prism_image_pool`，并在更新既有 ID 时原子替换**
  - **结论**：macOS 宿主链接 `-framework ImageIO`（同步更新 `scripts/test-native-hosts.sh` 与 `scripts/verify-clean-clone.sh`），用 `CGImageSourceCreateWithData` / `CGImageSourceCreateWithURL` 解码 PNG/JPEG/文件，光栅化到 RGBA8 位图并把 `0 < a < 255` 像素反预乘为直通 RGBA8 后写入 `prism_image_pool`；Windows 宿主复用已链接的 `windowscodecs.lib`（`IWICImagingFactory` + `IWICStream` / `CreateDecoderFromFilename` + `IWICFormatConverter` 转 `GUID_WICPixelFormat32bppRGBA` 直通 RGBA8）。`prism_image_pool` 对重复 ID 的 upsert 先释放旧条目（自动触发 `destroy_fn` 回收旧 `CGImageRef`/`ID2D1Bitmap*`）再写入新像素；解码失败/损坏字节/不存在文件递增 `image_decode_errors` 计数并返回安全恢复不崩溃。`workspace_app_root` 在 MoonBit 内直接注册 `WORKSPACE_SHOWCASE_IMAGE_ID`（`1001`）为清晰可见的 16×16 紫红/靛蓝多面体徽标（中心保持鲜明紫红以兼容现有视觉基准并让 `prism_demo_app` 零手工 C 预注册即渲染真实图标）。
  - **理由**：实测 `prism_macos_host.m:3158`（`kCGImageAlphaLast`）与 `prism_windows_host.cpp:4013-4022`（上传前执行 `(c*a+127)/255` 预乘）均以直通 RGBA8 为单一权威格式；ImageIO 最小实验已验证 PNG 1×1 解码与 `-framework ImageIO` 链接通过。
  - **证据位置**：`docs/prism-image-api-and-external-app/evidence/d0/exp-r02-macos-imageio.txt`、`platforms/macos/prism_macos_host.m:3151-3162`、`platforms/windows/prism_windows_host.cpp:4013-4022`。
  - **被否替代方案**：在宿主另存预乘像素分支（引入双格式漂移和半透明发黑）。
  - **若错了的返工后果**：需修改双端图像解码器与像素回读测试。

- **D-03：外部自定义根注册复用 `DesktopRuntime::register_root(APP_KIND_CUSTOM, ...)`，初始窗口配置经 C-ABI 结构体透传**
  - **结论**：在 `src/spine_native/` 暴露 `pub fn register_app_root(root : (@app.ViewCtx) -> Unit) -> Unit`（直接委托 `registry.desktop.register_root(@app.APP_KIND_CUSTOM, root)`，不向 `SpineRegistry` 引入新闭包字段，天然满足 `scripts/check-rc-cleanup.sh`）、`pub fn clear_registered_app_root() -> Unit`、`pub fn set_initial_window_config(config : @app.WindowConfig) -> Unit`、`pub fn clear_initial_window_config() -> Unit` 与 `pub fn initial_window_config() -> @app.WindowConfig?`。`window_create_app` / `window_create_app_with_platform` 优先检查 `registry.desktop.has_root(@app.APP_KIND_CUSTOM)`，未注册时回退仓内 `custom_app_root`（100% 兼容既有 `app_entry.mbt` 替换路径与内置根 `0..4`）。新增 `#export_name("prism_query_initial_window_config")` 将配置写入 `spine_stub.c` 读回缓冲 `prism_initial_window_config_t`（标题 UTF-16/UTF-8、宽高、最小/最大尺寸、外观、VSync 合并、光标闪烁间隔），供 `prism_demo_app` 及打包启动器在创建窗口前读取（显式 CLI 参数优先级更高）。
  - **理由**：零新增闭包结构体、零 RC 自环风险、完全复用 `DesktopRuntime` 既有注册表并保持全部 33 个旧导出符号与行为不变。
  - **证据位置**：`src/app/desktop_runtime.mbt:70-98`、`scripts/check-rc-cleanup.sh:1657`。
  - **被否替代方案**：在 `SpineRegistry` 新增全局变量保存闭包（需额外纳入 `check-rc-cleanup.sh` 审计规则且重复 `DesktopRuntime.custom_roots`）。
  - **若错了的返工后果**：仅影响 `src/spine_native/` 与启动器初始化代码，可控。

- **D-04：跨层单调时钟、Windows AltGr 快捷键抑制与 ScrollView 内容尺寸同步**
  - **结论**：
    1. `src/spine_native/` 新增 `#export_name`：`prism_window_advance_clock(window_handle : UInt64, now_ms : Int64) -> Int32`（返回 `1` 表示状态变化、`0` 表示无变化、负值为错误码）、`prism_window_has_active_timers(window_handle : UInt64) -> Int32`（返回 `1`/`0`/负错误码）与 `prism_window_last_key_handled(window_handle : UInt64) -> Int32`（返回最近一次 `KeyEvent` 是否被 `FocusManager` 或 `MenuBar` 快捷键消费：`1`/`0`/负错误码）。`platforms/shared/prism_spine_bridge.{h,c}` 暴露对应 C11 桥接函数。
    2. 双端宿主维护单调毫秒时钟（macOS `clock_gettime_nsec_np(CLOCK_UPTIME_RAW)`、Windows `GetTickCount64()`，并暴露测试确定性时钟覆盖钩子以便毫秒级精准回归）。严格落实守则 ①：派发任何输入事件之前先调 `advance_clock(now_ms)`（使进入 Tooltip 时记录精确当前时间戳）；派发/渲染后刷新 `has_active_timers` 并同步 VSync 驱动启停；VSync 步进中先调 `advance_clock(now_ms)`，若返回 `0` 且 `needs_frame == 0` 则严格跳过 `render_frame_wire`（500ms 等待期零空报文），待到期返回 `1` 时渲染并更新 `has_active_timers`，全部收敛后恢复 0Hz 空闲。
    3. 严格落实守则 ②：Windows `WM_KEYDOWN` 在 `CTRL|ALT && !META` 派发后查询 `prism_bridge_window_last_key_handled`，若返回 `1` 则置 `host->suppress_next_altgr_char = 1`，紧随的 `WM_CHAR` 见标志即清除并直接 `return 0` 不向编辑器插入字符；在非 AltGr `WM_KEYDOWN`、`WM_KEYUP` 与 `WM_KILLFOCUS` 时清零该标志防脏状态泄漏。
    4. 严格落实守则 ③：`AppSession::render_frame_wire` 在 `if patch_count > 0` 内紧随 `self.apply_layout_patches(layout_result.patches)` 遍历 `self.core.scroll_views` 对存活项调用 `entry.scroll_view.sync_content_size_from_layout()`。
  - **理由**：单调时钟与 `last_key_handled` 直接复用 `Q-01` 已验证的 `AppSession` 状态，零协议破坏、零空闲唤醒。
  - **证据位置**：`src/app/session.mbt:663-672,971-985,1324-1339`、`src/widgets/scroll_view.mbt:1606-1659`、`platforms/windows/prism_windows_host.cpp:1231-1334`。
  - **被否替代方案**：把时间戳编码进每个 `HostEvent` 字节流（需破坏全部既有 56B/64B 线缆布局与 C11 编解码测试）。
  - **若错了的返工后果**：影响双端宿主事件循环与 C-ABI 桥接。

- **D-05：外部多包 `moon.mod` 打包脚本使用自动化生成的薄根目标 `foreign_library` C-ABI 转发包装包**
  - **结论**：新增 `scripts/gen-external-wrapper.mjs` 作为单一权威代码生成器，动态扫描 `src/spine_native/spine_native.mbt` 中全部 `#export_name(...)` 与 `#borrow(...)` 函数声明，在临时构建目录生成外部项目的薄根 `foreign_library` 包（导入 `fluxionlab/prism/spine_native` 与外部业务入口包，提供幂等 `ensure_external_app_registered()` 调用外部 `--init-fn` 或 `--root-fn` 并原样转发全部 `prism_*` C 导出符号）。`scripts/build-macos-app.sh`（生成 `<AppName>.app/Contents/{Info.plist,MacOS/<bin>}`）与 `scripts/build-windows-app.sh`（MSVC `cl.exe` 自动检测 `/MT` vs `/MD` 生成 `<AppName>.exe`）均调用该生成器，在打包阶段强制审计归档 `moonbit_init == 1` 且 100% 导出符号齐全，并复用 `platforms/{macos,windows}/prism_demo_app.{m,cpp}` 作为通用启动器（由 `prism_bridge_query_initial_window_config` 驱动窗口默认配置，支持 `--smoke-exit-after-frames` 供 CI 实跑）。
  - **理由**：立项最小实验 `exp-r01-external-foreign-lib.txt` 已在 `moonc v1.0.0-rc2` 上实证：① 外部 `moon.mod` 可通过 `moon.work` 直接导入 `fluxionlab/prism/spine_native` 并自动带入 `spine_stub.c`；② 非根包 `#export_name` 确实会被裁剪，必须由根目标薄包装包转发；③ 动态派生转发函数杜绝符号表漂移。
  - **证据位置**：`docs/prism-image-api-and-external-app/evidence/d0/exp-r01-external-foreign-lib.txt`。
  - **被否替代方案**：手工维护一份转发文件模板（每次新增 `#export_name` 极易漏项导致链接失败）。
  - **若错了的返工后果**：需调整外部打包脚本与包装包生成逻辑。

## 4. 风险清单

| 编号 | 不确定的量 | 依赖它的决定 | 状态 | 消除方式与分支 |
|---|---|---|---|---|
| R-01 | MoonBit `1.0.0-rc2` 外部 `moon.mod` 导入 `fluxionlab/prism/spine_native`（含 `native-stub` 与 `foreign_library`）能否通过薄根 `foreign_library` 包装包成功编译、带入 `spine_stub.c` 并保证 `moonbit_init == 1` 与转发符号可见 | D-05 | **已退休（立项期）** | 立项实验 `evidence/d0/exp-r01-external-foreign-lib.txt` 实测通过：`native_entry.a` 成功产出，`_moonbit_init` 恰好 1 个，`_prism_spine_set_window_vtable` 与转发符号 `_prism_window_active_count`/`_prism_runtime_is_clean` 均以 `T` 导出，未转发符号确被裁剪 |
| R-02 | macOS `clang -fobjc-arc` 链接 `-framework ImageIO` 调用 `CGImageSourceCreateWithData` 解码 PNG 并读取 RGBA8 像素在当前无头/本地环境是否可用 | D-02 | **已退休（立项期）** | 立项实验 `evidence/d0/exp-r02-macos-imageio.txt` 实测通过：`COMPILE_LINK_WITH_IMAGEIO=OK`、`IMAGEIO_OK w=1 h=1 rgba=(255,0,0,255)` |
| R-03 | Windows CI（`windows-latest` MSVC）上 WIC `IWICImagingFactory` 内存流/文件解码与 `scripts/build-windows-app.sh` 外部 `moon.mod` + `moon.work` 路径分隔符（MSYS/Win 路径转换）与 MSVC `/MT` vs `/MD` 自动匹配是否零告警一次通过 | D-02, D-05 | **已退休（M-03）** | `M-01.2` 草稿 PR `#13`（Run `50067203103`）实证 `windows-latest` MSVC `-W4 -WX` 与 WIC 解码全绿；`M-03.2` 草稿 PR `#13`（Run `50096134031`，Job `154455299261`）实证 `scripts/build-windows-app.sh` 产出 `AcmeExternalApp.exe`（`WINDOWS_APP_EXE_OK crt=-MT moonbit_init=1 exported=48/48`）、真窗烟测通过（`WINDOWS_DEMO_SMOKE_PASS image_draws=3 appearance=2`）与外部多包像素/500ms Tooltip/滚轮编辑器/HMENU 全零泄漏通过（`EXTERNAL_APP_WINDOWS_PASS`） |
| R-04 | 既有 `test_macos_host.m` 与 `test_windows_host.cpp` 中手工调用 `register_image_rgba8_with_id(host, 1001, ...)` 后渲染 `workspace_app_root` 的测试与 MoonBit 自动注册 `WORKSPACE_SHOWCASE_IMAGE_ID` 的顺序交互（覆盖顺序与 `image_live` 计数） | D-01, D-02 | **已退休（M-01）** | `M-01.2` 通过独立 `prism_image_pool_upsert_rgba8_with_id` 原子替换与 `delta` 全局计数维护在 macOS（`74` 项）与 Windows（`78` 项）双端实证：既有手工注册 `1001` 用例零退化、零 C 预注册 `workspace_app_root` 双端像素精确一致（`center=(236,36,164) outer=(67,56,202)`）且 `prism_demo_app` 双端 `image_draws=1 image_live=0` |

## 5. 验收契约（A 类）

全部三条核心目标均属 **A 类**，残余容忍一律为 `0`（抄录自 Task「价值判断」），抽样策略为 100% 全量执行。

### 契约 C-01（核心目标 1：MoonBit 图像池 API 与实景图标）
- **人口权威来源**：`src/wire/` `"PRMI"` 协议全部消息与错误码；`src/app/` 图像注册/更新/释放公开 API；`platforms/macos/` ImageIO 解码器；`platforms/windows/` WIC 解码器；`workspace_app_root` 与双端 `prism_demo_app`。
- **信任基**：MoonBit `1.0.0-rc2` 工具链、macOS AppKit/CoreGraphics/ImageIO、Windows Win32/Direct2D/WIC、仓库现有 `scripts/ci.sh` 与 `scripts/check-rc-cleanup.sh`。
- **未知即失败**：任何未识别图像源标签、越界/溢出尺寸、损坏 PNG/JPEG 或不存在路径必须返回明确错误或递增错误计数，禁止静默通过或崩溃；退出时 `image_live == 0`、`cg_image_live == 0` / `d2d_bitmap_live == 0`。
- **残余容忍**：`0`。
- **命令清单与预期**：
  - `moon test --target native ./src/wire ./src/app ./src/spine_native`、`moon test --target js ./src/wire ./src/app`、`moon test --target wasm-gc ./src/wire ./src/app`（新增图像协议、API、作用域自动释放与错误校验测试全绿）
  - `bash scripts/check-rc-cleanup.sh --self-test && bash scripts/check-rc-cleanup.sh`（`violations=0 unknown=0`）
  - `PRISM_C11=required PRISM_MACOS=required bash scripts/test-native-hosts.sh`（本机）及 GitHub Actions `windows-latest`（`PRISM_WINDOWS=required`）：C11/macOS/Windows 新增 MoonBit RGBA8 + PNG + JPEG + 文件解码、更新替换、作用域卸载归零、错误源安全拒绝与 `workspace_app_root` 零 C 预注册图标像素回读测试全绿；`prism_demo_app` 烟测输出 `image_draws >= 1` 且 `image_live=0`。
- **立项真实切片运行**：基线 `bash scripts/ci.sh` 已完整运行（`native 214/214`、`js 211/211`、`wasm-gc 211/211`、C11 `36` 项、macOS `70` 项、`prism_demo_app` ×2，通过 `100%`，失败 `0`，未知 `0`，单次全量单位成本 `63s`；清单见 `evidence/d0/exp-r02-macos-imageio.txt` 与本轮基线记录）。

### 契约 C-02（核心目标 2：跨层时钟联动、外部自定义根注册与双端打包流水线）
- **人口权威来源**：`AppSession::advance_clock`/`has_active_timers_or_animations`/`ScrollView::sync_content_size_from_layout`；`src/spine_native/` 全部 `#export_name` 符号表；macOS/Windows 原生 VSync 与事件循环；`scripts/{gen-external-wrapper.mjs,build-macos-app.sh,build-windows-app.sh,test-external-app.sh}`；`$TMPDIR` 独立多包 `moon.mod` 消费者工程。
- **信任基**：MoonBit `1.0.0-rc2`、`clang`/`nm`（macOS/Linux）、MSVC `cl.exe`/`dumpbin.exe`（Windows）、GitHub Actions 三平台运行器。
- **未知即失败**：薄包装包归档中 `moonbit_init != 1` 或缺失任一 `#export_name` 符号即失败；外部多包消费者烟测超时、图像像素全白/空、退出有任何资源泄漏即失败；空闲唤醒提前弹出 500ms Tooltip、等待期空发 `render_frame_wire`、或 Windows `AltGr` 快捷键命中后重复插字即失败。
- **残余容忍**：`0`。
- **命令清单与预期**：
  - `bash scripts/ci.sh`（含 `scripts/test-native-hosts.sh` 自动驱动 `scripts/test-external-app.sh`）在本机 macOS 与远端 `ubuntu-latest`、`macos-latest`、`windows-latest` 全部 0 退出码通过。
- **立项真实切片运行**：外部 `moon.mod` 薄根 `foreign_library` 构建切片已在 `evidence/d0/exp-r01-external-foreign-lib.txt` 实跑通过（单次构建+符号核验约 `3s`，`moonbit_init=1`，失败 `0`，未知 `0`）。

### 契约 C-03（核心目标 3：文档收口与合入 `main`）
- **人口权威来源**：`README.mbt.md`、`src/README.mbt.md`、`docs/desktop-architecture-overview.md`、`AGENTS.md`、`docs/agent-project-profile.md` 及全仓扫描文件集（`scripts/check-docs.sh`）；`origin/main` 干净克隆与 GitHub Actions PR 三平台 CI 检查集。
- **信任基**：`scripts/check-docs.sh`、`scripts/verify-clean-clone.sh`、`gh pr checks`。
- **未知即失败**：存在任一坏链、私有机路径、`src/README.mbt.md` 不同步、根包多余导出、`src/app/` 内部钩子泄漏或任一远端平台 CI 非绿即失败。
- **残余容忍**：`0`。
- **命令清单与预期**：
  - `bash scripts/check-docs.sh`（`DOCS_CHECK_PASS ... root_pub=1 app_leaks=0`）
  - `bash scripts/verify-clean-clone.sh`（`CLEAN_CLONE_VERIFY_PASS`）
  - `gh pr checks prism-image-api-and-external-app --watch`（`ubuntu-latest`、`macos-latest`、`windows-latest` 三平台全绿）后 `gh pr merge prism-image-api-and-external-app --merge`，验收者在 `origin/main` 干净克隆上复验 `bash scripts/ci.sh` 与 `bash scripts/check-docs.sh` 通过。
- **立项真实切片运行**：基线 `bash scripts/check-docs.sh` 已运行（`DOCS_CHECK_PASS docs=4 links=55 scanned_files=146 root_pub=1 app_leaks=0`，耗时 `<1s`）。

## 6. 圈计划

| 里程碑 | 前置 | 可观察结果 | 覆盖要求 | 退休风险 | 验收命令 | 进度量与估算 | 初始步划分 |
|---|---|---|---|---|---|---|---|
| **M-01**（已完成） | 无 | 图像池全栈闭环（`"PRMI"` v1 + MoonBit RGBA8/PNG/JPEG/文件注册更新释放 + macOS ImageIO + Windows WIC + `prism_demo_app` 工具栏实景图标渲染且零泄漏），并开启草稿 PR 触发首次三平台 CI | REQ-01, REQ-02 | R-04（并提前验证 R-03 WIC 段） | `bash scripts/ci.sh`、`bash scripts/check-docs.sh`、草稿 PR 三平台 CI（含 `windows-latest` WIC 实测） | `milestones_remaining(down)`；预计 `2` 圈（实测 `2` 圈完成） | `M-01.1` 同构 `"PRMI"` 协议 + `src/app/` 图像 API 与 `workspace_app_root` 图标；`M-01.2` `spine_native` + `platforms/{shared,macos,windows}` ImageIO/WIC 解码、`prism_demo_app` 图标断言、推分支开草稿 PR |
| **M-02**（已完成） | M-01 | 跨层单调时钟联动（守则 ① 空闲唤醒先同步时钟且空步进跳过 `render_frame_wire`）、Windows AltGr 快捷键抑制 `WM_CHAR`（守则 ②）、`ScrollView` 自动内容尺寸同步（守则 ③），以及 `spine_native` 公共根注册与初始 `WindowConfig` 透传 | REQ-03, REQ-04 | 无 | `bash scripts/ci.sh`、`bash scripts/check-docs.sh`、草稿 PR 三平台 CI | `milestones_remaining(down)`；预计 `2` 圈（实测 `2` 圈完成） | `M-02.1` 同构 `ScrollView` 自动尺寸同步 + `last_key_handled` + `spine_native` 公共根/窗口配置/时钟导出 + C11 桥接与单测；`M-02.2` macOS/Windows 原生 VSync 时钟联动、AltGr 快捷键抑制、启动器窗口配置透传与三平台回归 |
| **M-03**（已完成） | M-02 | 可复用 `scripts/gen-external-wrapper.mjs` + `scripts/build-macos-app.sh`（产出标准 `.app` + `Info.plist`）+ `scripts/build-windows-app.sh`（产出 `.exe`）+ 仓库外 `$TMPDIR` 多包 `moon.mod` 消费者集成测试接入三平台 CI 全绿 | REQ-05, REQ-06 | R-03 | `bash scripts/ci.sh`、`bash scripts/check-docs.sh`、草稿 PR 三平台 CI（含外部消费者实跑） | `milestones_remaining(down)`；预计 `2` 圈（实测 `3` 圈完成，含 1 圈 `DEF-01` 修复复验） | `M-03.1` 薄根包装包生成器 + macOS `.app` 与 Windows `.exe` 打包脚本；`M-03.2` `$TMPDIR` 独立多包 `moon.mod` 消费者测试脚本接入 `test-native-hosts.sh` 并经草稿 PR 三平台 CI 实证 |
| **M-04**（已完成） | M-03 | `README.mbt.md`（同步 `src/README.mbt.md`）与 `docs/desktop-architecture-overview.md` 更新完善、`scripts/verify-clean-clone.sh` 通过、合入最新 `origin/main`、PR 三平台 CI 全绿并合入 `main`，验收者在 `origin/main` 干净克隆上复验通过 | REQ-07, REQ-08 | 无 | `bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`bash scripts/verify-clean-clone.sh`、`gh pr checks --watch`、`origin/main` 干净克隆复验 | `milestones_remaining(down)`；预计 `2` 圈（实测 `1` 圈完成） | `M-04.1` 文档更新、同步 `verify-clean-clone.sh`、合入最新 `origin/main`、全量门禁、PR 转正等待三平台全绿并 `--merge` 合入 `main` |

**量反映不了的完成条件（验收者每圈对照核对）**：
- `scripts/check-docs.sh` 零私有机路径、零坏链、`src/README.mbt.md` 与 `README.mbt.md` 字节一致、根包 `src/` 仅暴露 `version()`。
- `.deps/{delta,layout,locus}` 全程只读零污染。
- 每次修改 `src/` 后统一通过 `bash scripts/update-mbti.sh` 更新并提交 `.mbti`，零手改、零漂移。
- Windows 新增 C++17 / C11 代码必须通过草稿 PR 在 `windows-latest` MSVC `-W4 -WX` 下实跑验证，不以本机静态检查代替。

## 7. 估算与硬预算

- **预计总圈数 `C = 8`**：基于 4 个里程碑共 7 步（`M-01` 2 步、`M-02` 2 步、`M-03` 2 步、`M-04` 1 步）加上 1 圈远端 Windows CI 返修缓冲。
- **单位成本假设（基于本次基线实测）**：本机全量 `bash scripts/ci.sh` 实测 `~63s`；远端三平台 GitHub Actions CI 参考项目画像实测 `~3m20s`；单步工作者预计墙钟 `10–18 min`；单圈验收（含干净克隆与 `ci.sh`）预计墙钟 `4–8 min`。下一次核对点：`M-01.1` 验收完成后核对实际单位成本。
- **用户硬预算**：付费验证上限 `0 美元`（已用量 `0 美元`）；无额外时间/圈数硬限额。
