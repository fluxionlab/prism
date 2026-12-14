```text
status: 已完成
design-round: 0/3
cycle: 5/6
current-milestone: M-03
milestones: 3/3
risks: 4/4
progress: 未达成的编号要求项(down): 8, 7, 5, 3, 2, 0
reentries: 0
next-step: 已完成（M-01..M-03 全部验收通过、R-01..R-04 全部退休、origin/main 三平台 CI 全绿）
```

# 设计文档：桌面核心竖切主干（Desktop Window Spine）

## 1. 背景与基线

- **仓库与基线提交**：`/Users/draco/Work/fluxionlab/prism/main`，分支 `main`，基线提交 `8a425bc13cad11b6bb1276fde13f60342539db9c`（任务启动前工作树干净，仅新增 `docs/desktop-window-spine/`）。
- **工具链与上游版本**：
  - MoonBit：`moon 0.1.20261207 (454d7df 2026-12-07)`，`moonc v1.0.0-rc2+ca74ebe6d (2026-12-04)`，`moonrun 0.1.20261207`；Node `v26.13.0`；Apple Clang 21 + AppKit/CoreText/CoreGraphics/Metal SDK（Apple M5 Ultra）；`gh` 已认证可用。
  - 只读上游固定提交（`.github/workflows/ci.yml`）：`fluxionlab/delta`（`fdbb1a366ce3d6f0c14a609d1eaed7fb3daeab03`）、`fluxionlab/layout`（`aa7a0a9256890d2c204b3a7a5b3a4c9bd69b9bea`）、`fluxionlab/locus`（`116f929ff7db6be05f254072a23500578aa8f9cd`）。
- **基线测试实测**（`docs/desktop-window-spine/evidence/d0/baseline_ci.log`）：`bash scripts/ci.sh` 耗时 `0.61s`，在 `native`、`js`、`wasm-gc` 三后端通过全部 8 个骨架与跨仓接缝测试（0 警告），`scripts/test-native-host-gate.sh` 全通过。
- **立项最小验证实验**：
  - **实验 1（MoonBit `foreign_library` + ISO C11 归档链接与 UTF-16/引用计数往返）**：`docs/desktop-window-spine/evidence/d0/exp1_moon_build.log`、`exp1_c11_link.log` 证明 `pkgtype(kind: "foreign_library")` + `options("native-stub": [...], "supported_targets": "native")` + `#export_name` + `#borrow` 可通过 `moon check --deny-warn --target native`、`moon test --target native` 与 `moon build --target native --release --output-json` 产出单一 `.a` 归档（`nm -g` 确认 `_moonbit_init` 仅 1 个），并在 `clang -std=c11 -Wall -Wextra -Werror -fwrapv -fno-strict-aliasing -ffp-contract=off` 下链接通过、实测 `moonbit_make_bytes_raw` / `moonbit_decref` 及含内嵌 `\0` 与 Emoji 代理对的 `"A\u{0000}😀"` UTF-16 1:1 透传（4 个 `uint16_t`：`0x0041, 0x0000, 0xD83D, 0xDE00`）。
  - **实验 2（macOS 离屏 `NSWindow` + `CoreText` Y 轴翻转 + `MTLTexture` 回读）**：`docs/desktop-window-spine/evidence/d0/exp2_macos_offscreen.log` 证明在 ARC 下必须显式设置 `[win setReleasedWhenClosed:NO]`（未设时 `[win close]` 触发 `SIGSEGV 139` 双重释放；设置后退出码 `0`），`CoreText` 测量并 Y 轴翻转绘制 `"Hi 😀"` 产出 `44.00x28.00` 尺寸与 `443` 非白字形像素，且 `MTLTexture` 上传/回读逐字节一致。

## 2. 目标与完成定义

| 任务项 | 对应验收确立方式 | 承重里程碑 |
|---|---|---|
| **核心目标 1**（同构组件协调与内存宿主竖切闭环） | 契约 C-1：`bash scripts/ci.sh` 在 `native`、`js`、`wasm-gc` 三后端全量运行 `src/wire` 与 `src/app` 确定性测试 | M-01 |
| **核心目标 2**（单一原生归档与可移植 C11 ABI 往返闭环） | 契约 C-2：`moon build --target native --release --output-json ./src/spine_native` + `nm` 符号表检查（仅 1 个 `moonbit_init`）+ `PRISM_C11=required bash scripts/test-native-hosts.sh`（本机 macOS 与 `ubuntu-latest` / `macos-latest` CI） | M-02、M-03 |
| **核心目标 3**（macOS 与 Windows 真实离屏原生窗口宿主闭环） | 契约 C-3：`PRISM_MACOS=required`（本机 + `macos-latest`）与 `PRISM_WINDOWS=required`（`windows-latest` MSVC ABI）运行真实加载 MoonBit 归档的离屏像素回读与资源计数测试，且 `origin/main` 三平台 CI 全绿 | M-02、M-03 |
| 编号要求 1（`src/wire/` 二进制协议） | 三后端单测覆盖正反编解码、8 字节对齐、越界/截断/非法 tag/NaN 拒绝 | M-01 |
| 编号要求 2（`src/app/` 蓝图、Run-Once 协调与 `VirtualHost`） | 三后端单测覆盖两份业务根组件、悬停/按下/光标、仅改背景色 `0` 布局 `0` 重测量、空闲帧 `is_noop()`、末节点删除 `has_damage() && !has_ops()` 与销毁清零 | M-01 |
| 编号要求 3（单向无环包边界与 `.mbti` 门禁） | `bash scripts/ci.sh` 校验根包 `src/` 及 `README.mbt.md` 三后端编译、`.mbti` 零漂移、上游 `.deps/*` 零污染 | M-01..M-03 |
| 编号要求 4（`src/spine_native/` 单一 `foreign_library` 导出） | `moon build --target native --release` 单归档支持两份业务根、无重复 `moonbit_init`、`#borrow`/`#owned` 显式标注 | M-02 |
| 编号要求 5（`platforms/shared/` C11 桥接与往返测试） | `-std=c11 -Wall -Wextra -Werror` 编译链接并通过内嵌零、Emoji、截断/越界非法帧、引用计数与塑形多持有者账本归零测试 | M-02 |
| 编号要求 6（`platforms/macos/` 离屏原生宿主） | `PRISM_MACOS=required` 实测 `NSWindow`/`NSView`、`CoreText` Y 轴翻转、持久背板并集裁剪像素回读、`NSCursor` 与 `CFRelease` 归零 | M-02 |
| 编号要求 7（`platforms/windows/` 离屏原生宿主） | `PRISM_WINDOWS=required` 在 `windows-latest` MSVC ABI 下实测 Win32 `HWND`、`DirectWrite`、Direct2D/D3D（含 WARP 回退）持久背板并集裁剪像素回读、光标与 `IUnknown::Release` 归零；非 Windows 机执行静态协议/源码检查 | M-03 |
| 编号要求 8（`scripts/test-native-hosts.sh` 与三平台 CI 全绿） | `scripts/check-native-hosts.sh` 调度 `scripts/test-native-hosts.sh`；`git push origin main` 后 `gh run watch "$RUN_ID" --exit-status` 确认三平台矩阵全绿 | M-02、M-03 |

**完成定义**：契约 C-1、C-2、C-3 全部通过（残余 `0`），风险 `R-01..R-04` 全部退休，里程碑 `M-01..M-03` 全部 `已完成`，且 `origin/main` 最新提交的三平台 GitHub Actions CI 全绿。

## 3. 决定登记

- **D-01（单向无环四层包拓扑）**：
  - 结论：根包 `src/` 保持极简同构门面（暂不新增对子包的重导出破坏骨架稳定性）；`src/wire/` 为同构叶子协议包（零外部/上游依赖或仅依赖标准库与 `@locus` 基础值）；`src/app/` 依赖 `@delta`、`@layout`、`@locus` 与 `src/wire/`；`src/spine_native/` 声明 `supported_targets = "native"`、`pkgtype(kind: "foreign_library")` 与 `options("native-stub": ["spine_stub.c"])`，仅依赖 `src/app/` 与 `src/wire/`。
  - 理由：严格满足 `AGENTS.md` 与队列文档的单向无环铁律，使后续 `Q-03`（`src/focus`、`src/editor`）与 `Q-04`（`src/virtual`、`src/widgets`）无需改动 `src/app` 或 `src/wire` 即可并行推进。
  - 证据：`scripts/ci.sh` 第 20–30 行按 `src/*_native` 与 `foreign_library` 自动分离同构与原生包；实验 1（`evidence/d0/exp1_moon_build.log`）已验证该 `moon.pkg` 写法。
  - 被否替代方案：把协议放进 `src/app/`（会导致未来并行子包与 C 协议耦合）；在根包 `src/` 放 `extern "C"`（违反三后端同构规则）。
  - 返工后果：包依赖成环会导致后续 `Q-02..Q-08` 无法编译，须在立项期冻结。

- **D-02（二进制协议直接内嵌 `@locus` 8 字节对齐显示帧线格式）**：
  - 结论：`src/wire/` 定义两类 8 字节对齐小端二进制包：① 上行 `HostEvent`（magic `0x454D5250U` `"PRME"`，version `1`，支持 `PointerMove`/`PointerDown`/`PointerUp`/`PointerLeaveViewport`/`Resize`/`Close`/`TriggerClearLastNode` 等显式事件，含严格长度、对齐、非零 padding、枚举 tag 与有限浮点检查）；② 下行 `FrameCommit`（magic `0x464D5250U` `"PRMF"`，version `1`，固定头含 `frame_seq`、`flags`（`IS_NOOP`/`HAS_DAMAGE`/`HAS_OPS`）、`cursor_kind`、`scene_acquired_count`、`scene_retired_count`、`display_frame_bytes`、`total_bytes`，紧接 8 字节对齐的 `scene_acquired_ids`、`scene_retired_ids` 及原样内嵌的 `@locus.render_frame_wire` 字节流）。同步文本测量通过 `spine_stub.c` 的 C11 vtable 直接传入 `#borrow` UTF-16 `String` 与标量样式参数，避免额外字符串拷贝序列化。
  - 理由：复用 `@locus` 已验证的 8 字节对齐线格式（magic `0x5344434CU` `"LCDS"`）消除双份绘制协议维护漂移；`FrameCommit` 显式携带 `scene_acquired_ids` 与 `scene_retired_ids` 让 C11 宿主字形池能精确区分「仅布局探测用」与「场景图持有」的 `ShapedTextId`。
  - 证据：`.deps/locus/src/display_list/wire_types.mbt`、`wire_encode.mbt` 及实验 1（`exp1_c11_link.log`）。
  - 被否替代方案：自造第二套绘图指令格式（违反不重复造轮子与单一权威原则）；用 JSON 跨 FFI（违背无堆指针连续对齐二进制要求）。
  - 返工后果：若协议不携带场景获取/退役 ID 集合，跨帧共享 `ShapedTextId` 或未采纳探测 ID 会在 `Q-01`/`Q-02` 产生泄漏或悬垂句柄，须立即在 `Q-01` 建立。

- **D-03（组件蓝图、Run-Once 协调与业务根可替换性）**：
  - 结论：`src/app/` 提供静态函数 + `..` 级联构建器（`box(ctx)`、`text(ctx, () => ...)`、`button(ctx, ...)`），每个组件/子块在独立 `@delta.OwnerScope` 中 Run-Once 构建一次；业务根组件签名为 `(ViewCtx) -> Unit`（同构层支持传入任意闭包，原生入口 `prism_spine_create(app_kind, w, h, scale)` 通过分发注册表选择至少两份不同业务根：`0 = counter_app_root`（带窗口显式尺寸弹性容器、响应式计数标签、悬停/按下变色与 `PointingHand` 光标按钮、以及点击/事件可触发的纯视觉变色按钮与末节点清空开关），`1 = toggle_banner_root`（结构与视觉态不同的第二份根组件））。
  - 理由：在无需二次编译归档的前提下用同一份 `spine_native` 归档证明两份不同业务根端到端可替换运行，同时满足仅改按钮背景色时（通过 `scene.bind_visual` 或细粒度视觉更新，不触碰 `@layout` 节点样式或文本）`0` 次布局求解与 `0` 次文本重测量。
  - 证据：`docs/agent-project-profile.md` 第 2–3 节、`src/upstream_contract_test.mbt`。
  - 被否替代方案：为每个业务根编出独立 `foreign_library` 再合并链接（会导致 `moonbit_init` 重复符号冲突）。
  - 返工后果：按钮悬停态若错误绑定到 `@layout` 样式闭包而非仅绑定 `@locus` 视觉闭包，会触发不必要重排版，违背「仅改按钮背景色 0 布局 0 重测量」约束。

- **D-04（共享 `ShapedTextId` 区间 `1..2147483647` 与多持有者延迟回收账本）**：
  - 结论：`platforms/shared/prism_text_pool.{h,c}` 维护正 31 位句柄表（`1..2147483647` 分配并跳过存活 ID），每条记录独立跟踪 `layout_held`（`measure` 置 1、`release_layout_text` 置 0）、`scene_held`（`FrameCommit.scene_acquired_ids` 置 1、`scene_retired_ids` 置 0）与 `in_flight_frames`（开始光栅化含该 ID 的帧前 `+1`、背板绘制完成后 `-1`）。仅当 `layout_held == 0 && scene_held == 0 && in_flight_frames == 0` 时调用宿主销毁回调物理执行 `CFRelease` / `IUnknown::Release`。窗口关闭（无下一帧路径）时，MoonBit `destroy()` 依次 `root_scope.dispose()`、`scheduler.flush()`、`layout.release_retired_shaped_texts(measurer)`、`router.dispose()`、`scene.dispose()`、`scene.drain_retired_shaped_texts()` 并下发终态退役通知，使宿主表存活计数严格归 `0`。
  - 理由：完全满足 L2 接缝契约 3.3 与项目画像第 3 节四方记账语义，并为 `Q-02` 异步 GPU 队列与拒帧恢复预留 `in_flight_frames` 字段无需重写表结构。
  - 证据：`.deps/layout/docs/l2-architecture-and-seam-contract.md` 第 3.3 节、`src/upstream_contract_test.mbt` 第 81–142 行。
  - 被否替代方案：在 `TextMeasurer::release` 中直接 `CFRelease` / `Release`（会导致场景图及在途绘制访问已释放原生字体对象崩溃）。
  - 返工后果：提前释放导致 UAF 崩溃或泄漏导致清零门禁失败。

- **D-05（持久背板单次并集裁剪合成与无头 CI 图形回退）**：
  - 结论：双端宿主均为每个窗口维护与物理尺寸匹配的持久 RGBA8 背板，并遵循统一渲染流程：① `IS_NOOP` 帧严格跳过背板清除、绘制与呈现（仅排空退役文本与同步光标）；② 非 noop 帧（包括 `has_damage && !has_ops` 的末节点删除清除帧）将 `damage_rects` 全部合并为**单次不重叠并集裁剪区域**（macOS 使用 `CGContextClipToRects`；Windows Direct2D 使用 `ID2D1Factory::CreateGeometryGroup(D2D1_FILL_MODE_WINDING)` 一次 `PushLayer` 几何裁剪），先清除并集区域为窗口背景色，再若 `has_ops` 按原始拓扑顺序单次重放 `RenderOp` 状态栈；③ macOS 优先将持久位图背板同步验证至离屏 `MTLTexture`（虚拟化 CI `MTLCreateSystemDefaultDevice()` 返回 `nil` 时自动使用纯 `CGBitmapContext` 持久背板，绝不阻塞 `CAMetalLayer.nextDrawable`）；Windows 优先使用 Direct3D11 + Direct2D 离屏目标，硬件适配器不可用时自动回退 `D3D_DRIVER_TYPE_WARP`（或配合 `IWICBitmap` 持久目标确保像素可确定性回读）。
  - 理由：彻底杜绝交换链未定义内容闪烁、重叠脏矩形多次混合半透明图元、末节点删除幽灵残影及无头 CI 无显示器/无独显阻塞。
  - 证据：实验 2（`evidence/d0/exp2_macos_offscreen.log`）、`docs/desktop-architecture-overview.md` 第 3.1 节。
  - 被否替代方案：逐个 `damage_rect` 循环重放 `RenderOp`（重叠区会重复混合）；每次全窗口清屏重绘（违反局部重绘核心约束）。
  - 返工后果：一旦采用逐矩形重放或全屏重绘，像素回归与半透明合成验收必败。

- **D-06（macOS 与 Windows 原生归档发现及 MSVC ABI 链接规则）**：
  - 结论：`scripts/test-native-hosts.sh` 统一调用 `moon build --target native --release --output-json ./src/spine_native` 并解析 `"$message_type":"artifact"` JSON 行的 `path` 字段定位真实归档（macOS/Linux 为 `.a`，Windows 为 `.lib`），绝不硬编码 `_build/` 内部易变子路径；在 macOS/Linux 上使用 `nm` 校验归档中 `moonbit_init` 定义符号数 `== 1`；在 Windows 上使用 MSVC `cl.exe`（由 CI `ilammy/msvc-dev-cmd@v1` 提供环境）配合 `/std:c++17 /W4 /WX /d2UndefIntOverflow /fp:precise` 链接 MoonBit `.lib` 与 Win32/Direct2D/DirectWrite/D3D11/WIC 系统库（严禁混用 MinGW）。
  - 理由：完全对齐 `moon build --help` 官方输出契约与 `docs/desktop-architecture-overview.md` 第 5.3 节 MSVC `#pragma comment(lib, ...)` 要求。
  - 证据：实验 1（`evidence/d0/exp1_moon_build.log`）、`.github/workflows/ci.yml` 第 77–86 行。
  - 被否替代方案：硬编码 `_build/native/release/build/...` 或用 MinGW `gcc` 链接 `.lib`（前者易漂移，后者必报 COFF/系统库链接失败）。
  - 返工后果：跨平台 CI 链接阶段失败导致整条 M-03 返工。

## 4. 风险清单

| 编号 | 不确定的量 / 风险 | 依赖的决定 | 归属与状态 | 消除方式与预设分支 |
|---|---|---|---|---|
| **R-01** | MoonBit 1.0 rc2 `foreign_library` + `native-stub` + `#export_name` + `#borrow` 编译/链接/UTF-16 透传行为 | D-01, D-02, D-06 | 立项期义务 · **已退休** | 实验 1（`evidence/d0/exp1_moon_build.log`、`exp1_c11_link.log`）已实测通过：`moon build --target native --release --output-json` 产出单一归档（1 个 `_moonbit_init`），`-std=c11 -Wall -Wextra -Werror` 链接并精确透传含 `\0` 与 Emoji 代理对 UTF-16。 |
| **R-02** | macOS 无头环境 `NSWindow`/`CoreText`/`Metal` 离屏初始化、Y 轴翻转字形光栅化及 ARC 关闭生命周期安全性 | D-05 | 立项期义务 · **已退休** | 实验 2（`evidence/d0/exp2_macos_offscreen.log`）已实测发现并消除 `[win setReleasedWhenClosed:NO]` ARC 双重释放陷阱，验证 CoreText 离屏字形像素非空与 `MTLTexture` 逐字节回读。 |
| **R-03** | `ubuntu-latest`（Linux GCC/Clang C11 链接）与 `macos-latest`（GitHub 虚拟化 runner 是否无 Metal 设备需走 `CGBitmapContext` 回退）的远端实际构建与运行行为 | D-05, D-06 | 实现期 · **已退休**（cycle 5） | `origin/main` 提交 `0cb3ab853469081f7f0c8281e45de7ecb2803d42` 的 GitHub Actions Run `49353862043` 实测全绿：`ubuntu-latest`（Job `151882194439`）通过 `moonbit_init == 1`、`C11_ROUNDTRIP_PASS tests=8` 与 `WINDOWS_STATIC_OK`；`macos-latest`（Job `151882195848`）通过 `C11_ROUNDTRIP_PASS tests=8`、`MACOS_HOST_PASS tests=8`（覆盖 `MTLTexture` 与 `CGBitmapContext` 双路径）与 `WINDOWS_STATIC_OK`（证据：`evidence/cycle-5/verify_remote_ci.log`）。 |
| **R-04** | `windows-latest` MSVC ABI 下 `moon build --target native --release` 产出的 `spine_native.lib` 链接依赖、Direct2D/DirectWrite + WARP 离屏像素回读与 `cl.exe` 严格警告（`/W4 /WX`）兼容性 | D-05, D-06 | 实现期 · **已退休**（cycle 5） | `origin/main` 提交 `0cb3ab853469081f7f0c8281e45de7ecb2803d42` 的 GitHub Actions Run `49353862043` 中 `windows-latest`（Job `151882195853`）实测全绿：`dumpbin.exe` 校验 COFF `moonbit_init == 1`、CRT 匹配 `-MT`，MSVC `cl.exe`（`-std:c11 -MT -W4 -WX -fp:precise` / `-std:c++17 -MT -W4 -WX -fp:precise`；移除不受支持的 `-d2UndefIntOverflow`）零警告链接 `spine_native.lib`，通过全部 8 组离屏像素回读、单次并集裁剪（`N-03`）、`D3D11_HW` + `D3D11_WARP` 与 DirectWrite `IUnknown::Release` 归零测试（`WINDOWS_HOST_PASS tests=8 moonbit_init=1 bytes_rc=26/26 active_sessions=0`、`dw_live=0`；证据：`evidence/cycle-5/verify_remote_ci.log`）。 |

## 5. 验收契约

本任务总体为 **A 类**，残余容忍均为 **`0`**。

### 契约 C-1（对应核心目标 1：同构组件协调与内存宿主竖切闭环）
- **人口的权威来源**：仓库 `src/` 下全部同构包（`src/`、`src/wire/`、`src/app/`）及 `README.mbt.md` 的格式、`.mbti` 接口、三后端（`native`、`js`、`wasm-gc`）类型检查与全部单元测试。
- **信任基**：MoonBit 1.0 rc2 编译器与运行器、`bash scripts/ci.sh`（仓库既有门禁）、只读上游 `@delta`/`@layout`/`@locus` 已固定提交。
- **未知即失败**：任一包未纳入 `ALL_PKGS`/`ISOMORPHIC_PKGS`、`--deny-warn` 警告、`.mbti` 漂移或上游 `.deps/*` 污染均判失败。
- **残余容忍**：`0`（抄录自 Task 价值判断）。
- **资格化方式**：正向运行 `bash scripts/ci.sh` 全部 7 步；负向验证包含在 `src/wire/` 畸形/截断/NaN 字节流拒绝测试与 `src/app/` 增量计数/泄漏诊断断言中（且 `scripts/test-native-host-gate.sh` 每次均做缺失/失败 runner 负向自测）。
- **一次真实切片运行（立项基线）**：`docs/desktop-window-spine/evidence/d0/baseline_ci.log`；通过 `8/8` 测试、失败 `0`、未知 `0`；覆盖 3 后端 × 8 测试 = 24 次执行；实测单位成本 `0.61s` 全量门禁。

### 契约 C-2（对应核心目标 2：单一原生归档与可移植 C11 ABI 往返闭环）
- **人口的权威来源**：`src/spine_native/` 编译产出的单一原生归档、`platforms/shared/` 全部 C11 源文件与往返测试套件（覆盖两份业务根、内嵌零、Emoji 代理对、截断/越界/非法帧拒绝与失败分支 `moonbit_decref`、同步测量、悬停光标、点击局部帧提交、无下一帧销毁与塑形池归零）。
- **信任基**：ISO C11 编译器（`-std=c11 -Wall -Wextra -Werror -fwrapv -fno-strict-aliasing -ffp-contract=off`）、`moon build --target native --release --output-json`、`nm` 符号表工具及 GitHub Actions `ubuntu-latest` / `macos-latest` 运行器。
- **未知即失败**：`PRISM_C11=required` 下缺编译器、缺归档、`moonbit_init` 数量 `!= 1`、编译警告或零测试均判失败。
- **残余容忍**：`0`（抄录自 Task 价值判断）。
- **资格化方式**：正向运行 `PRISM_C11=required bash scripts/test-native-hosts.sh` 与 `nm` 符号计数检查；负向验证包含截断/越界/非法 magic/NaN 事件包注入必须返回错误码且不泄漏内存或破坏后续合法事件处理。
- **一次真实切片运行（立项实验 1）**：`docs/desktop-window-spine/evidence/d0/exp1_moon_build.log`、`exp1_c11_link.log`；通过 `2/2`（`moon test` 1 项 + C11 链接运行 1 项）、失败 `0`、未知 `0`；`_moonbit_init` 计数 `= 1`；实测编译+链接+运行单位成本 `< 3s`。

### 契约 C-3（对应核心目标 3：macOS 与 Windows 真实无头/离屏原生窗口宿主闭环）
- **人口的权威来源**：`platforms/macos/` 与 `platforms/windows/` 加载真实 MoonBit 归档运行的全量交互与离屏像素回读用例集合（两份业务根启动、首帧字形非空像素、鼠标移入按钮 `Enter` 高亮 + `PointingHand`、移出窗口 `Arrow` + 默认态、点击文本更新局部脏区像素重绘且非脏背景零重绘、仅改按钮颜色 `0` 布局 `0` 重测量、空闲帧 `is_noop()` 跳过背板重绘、删除末节点 `has_damage() && !has_ops()` 彻底擦除无残影、销毁后 `@delta`/`@layout` `is_clean()` + `@locus` `is_strictly_clean()` + `CFRelease`/`IUnknown::Release` 存活塑形数 `== 0`）以及 GitHub Actions `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台矩阵运行结果。
- **信任基**：macOS AppKit/CoreText/CoreGraphics/Metal SDK、Windows MSVC + Win32/DirectWrite/Direct2D/D3D11（含 WARP）SDK、`gh run watch "$RUN_ID" --exit-status`。
- **未知即失败**：任一 `required` 平台缺工具/缺归档/零测试、像素回读全白或脏区外像素被意外覆盖、或三平台任一 CI 作业失败均判失败。
- **残余容忍**：`0`（抄录自 Task 价值判断）。
- **资格化方式**：本机运行 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` 验证 C11 + macOS 宿主 + Windows 源码静态检查；推送 `origin main` 后运行 `gh run watch "$RUN_ID" --exit-status` 验证三平台全绿。
- **一次真实切片运行（立项实验 2 + 基线 CI 记录）**：`docs/desktop-window-spine/evidence/d0/exp2_macos_offscreen.log` 证明 macOS 离屏 `NSWindow` + `CoreText` + `MTLTexture` 单次编译运行 `< 2s`（`443` 非白字形像素，先负向复现 `EXIT=139` ARC 双重释放崩溃，修复后 `EXIT=0`）；历史 `gh run list` 显示三平台 CI 单次运行实测耗时 `1m18s–5m43s`（中位约 `2m`）。

## 6. 圈计划

| 里程碑 | 覆盖要求 | 前置 | 退休风险 | 可观察结果 | 验收命令 | 进度量 | 估算圈数与依据 |
|---|---|---|---|---|---|---|---|
| **M-01** | 编号要求 1、2、3（核心目标 1） | 无 | 无（立项已退 R-01/R-02） | 建成 `src/wire/` 与 `src/app/`（静态函数+`..` 构建器、Run-Once 协调、`VirtualHost`、两份业务根），在 `native`/`js`/`wasm-gc` 三后端完整通过交互、增量计数、空闲帧、末节点删除与严格清零验证 | `bash scripts/ci.sh` | 未达成的编号要求项(down): 8 → 5 | 1 圈（同构纯 MoonBit 代码与测试；基线 CI `0.61s`，一步可闭环） |
| **M-02** | 编号要求 4、5、6、部分 8（核心目标 2 及核心目标 3 macOS 侧） | M-01 | 部分 R-03 | 建成 `src/spine_native/` 单一归档、`platforms/shared/` C11 协议与塑形账本及往返测试、`platforms/macos/` 离屏原生宿主像素回读测试与 `scripts/test-native-hosts.sh` | `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` 及 `nm` 校验归档 `moonbit_init == 1` | 未达成的编号要求项(down): 5 → 2 | 2 圈（分 2 步降低单步返工代价：步 1 落 C-ABI+C11 共享层，步 2 落 macOS 原生宿主） |
| **M-03** | 编号要求 7、8（核心目标 3 Windows 侧与三平台 CI 闭环） | M-02 | R-03、R-04 | 建成 `platforms/windows/` MSVC + Win32 + DirectWrite + Direct2D/D3D(WARP) 离屏原生宿主与像素回读测试，完善 `scripts/test-native-hosts.sh`；推送 `origin main` 后三平台 CI（`ubuntu-latest`、`macos-latest`、`windows-latest`）全绿 | `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` + `git push origin main` + `gh run watch "$RUN_ID" --exit-status` | 未达成的编号要求项(down): 2 → 0 | 3 圈（步 1 落 Windows 宿主并首推 CI，预留 1–2 圈处理远端 Windows MSVC/WARP 或 Linux C11 实测差异） |

**量反映不了的完成条件（验收每圈逐条核对）**：
- M-01：两份业务根组件可替换运行；仅改按钮背景色时 `layout_patches == 0` 且 `text_measure_calls == 0`；空闲帧 `is_noop() == true`；末节点删除 `has_damage() && !has_ops()`；关闭窗口无下一帧路径下 `is_clean()` 与 `is_strictly_clean()` 全真且无 `ShapedTextId` 残留。
- M-02：`moon build --target native --release` 单归档 `moonbit_init` 符号数精确为 `1`；C11 测试覆盖内嵌零、Emoji 代理对、截断/越界非法帧拒绝与失败分支 `moonbit_decref`；macOS 像素回读证明首帧非空字形、移入高亮+`PointingHand`、移出恢复+`Arrow`、点击后仅脏区重绘（非脏背景逐字节未变）、空闲帧跳过重绘、末节点删除彻底擦除无残影、`CFRelease` 后存活塑形数为 `0`。
- M-03：Windows 宿主真实加载 `spine_native.lib` 并通过与 macOS 等价的全部像素回读/局部重绘/光标/末节点擦除/`IUnknown::Release` 归零断言；`origin/main` 对应提交的 `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台 CI 全绿；`.deps/*` 零污染。

**初始步划分**：
- **M-01.1**：实现 `src/wire/` 与 `src/app/`（含两份业务根组件、`VirtualHost` 与全量三后端测试），更新 `.mbti`，运行 `bash scripts/ci.sh` 全绿并标 M-01 `待审`。
- **M-02.1**：实现 `src/spine_native/`、`platforms/shared/`（协议解码、事件封装、多持有者塑形账本、C11 往返测试）与初版 `scripts/test-native-hosts.sh`（`PRISM_C11=required` + 归档符号表检查），运行 `PRISM_C11=required bash scripts/ci.sh` 全绿。
- **M-02.2**：实现 `platforms/macos/` 离屏 `NSWindow`/`NSView`/`CoreText`/持久背板并集裁剪合成与全量像素回读测试，接入 `scripts/test-native-hosts.sh`（`PRISM_MACOS=required`），运行 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` 全绿并标 M-02 `待审`。
- **M-03.1**：实现 `platforms/windows/` MSVC + Win32 + `DirectWrite` + Direct2D/D3D(WARP) 离屏宿主与全量像素回读测试，接入 `scripts/test-native-hosts.sh`（`PRISM_WINDOWS=required` 与非 Windows 静态检查），本地全绿后推送 `origin main` 并以 `gh run watch "$RUN_ID" --exit-status` 验证三平台矩阵全绿，全绿后标 M-03 `待审`。

## 7. 估算与硬预算

- **预计总圈数 `C = 6`**：按「估算」基于本机实测构建/测试单位成本（`scripts/ci.sh` `0.61s`、C11/macOS 原生编译运行 `< 3s`、GitHub Actions 三平台单次约 `2m–6m`）及历史无本项目上一次任务实测值时的假设（每步工作者约 10–20 分钟、每圈验收约 3–8 分钟、复评预期 0–1 次），划分为 M-01（1 圈）+ M-02（2 圈）+ M-03（3 圈，含 1–2 圈 Windows 远端实测调优缓冲）。下一次估算核对点：M-02 完成时按实测步/圈墙钟校准 M-03。
- **硬预算**（来自 Task 价值判断）：付费验证上限 **`0 美元`**（已用量：`0 美元`）；无用户指定的圈数或时间硬上限。
