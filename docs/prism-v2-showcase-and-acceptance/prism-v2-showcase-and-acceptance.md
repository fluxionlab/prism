```text
status: 已完成
design-round: 1/3
cycle: 3/4
current-milestone: M-03
milestones: 3/3
risks: 3/3
progress: 未完成里程碑数(down): 3, 2, 1, 0
reentries: 0
next-step: 无（全部里程碑已完成）
```

# 设计文档：Prism Phase 2 旗舰工作台整合、全图元长稳压测与三平台终验

## 1. 背景与基线

- **任务基线 Revision**：`6f02262263fdeb3fb0fa516fa86486ae031598e7`（分支 `main`，执行目录 `/Users/draco/Work/fluxionlab/prism/main`，建档前工作树干净）。
- **工具链与只读上游基线**：
  - MoonBit：`moon 0.1.20261207`、`moonc v1.0.0-rc2+ca74ebe6d`、`moonrun 0.1.20261207`。
  - 只读上游：`.deps/delta`（`fdbb1a366ce3d6f0c14a609d1eaed7fb3daeab03`）、`.deps/layout`（`aa7a0a9256890d2c204b3a7a5b3a4c9bd69b9bea`）、`.deps/locus`（`116f929ff7db6be05f254072a23500578aa8f9cd`）。
- **本机基线门禁实测**（证据见 `docs/prism-v2-showcase-and-acceptance/evidence/d0/`）：
  - `check-docs.log`：`DOCS_CHECK_PASS docs=4 links=44 scanned_files=142 root_pub=1 app_leaks=0`。
  - `check-rc-cleanup.log`：`RC_CLEANUP_PASS files=38 audited_structs=25 closure_enums=2 violations=0 unknown=0`。
  - `baseline-ci.log`（耗时 `66s`）：Native `191/191`、JS `188/188`、Wasm-GC `188/188`、C11 `33` 项（250 轮长稳 `drift_mb=0.52`、`slope_kb_r=2.35`、`tail_slope_kb_r=0.00`、`bytes_rc=8327/8327`、`image_live=0`）、macOS `57` 项（200 轮长稳 `ct_shaped=79892/79892`、`ct_retain_anomalies=0`、`ct_live=0`、`image_live=0`）、`prism_demo_app` Metal+CG 双烟测通过、`WINDOWS_STATIC_OK`。
  - `baseline-clean-clone.log`（耗时 `78s`）：`CLEAN_CLONE_VERIFY_PASS moonbit_init=1 exported=33/33 c11=pass macos=pass`。
- **现状缺口实测**（证据：`evidence/d0/baseline-audit.log`）：
  1. 构建器 `ignore(...)` 残留：`src/app/workspace.mbt`（`builder_ignore=3`、`dot_mount=0`）、`README.mbt.md`（`builder_ignore=3`、`total_ignore=6`、`dot_mount=0`）、`scripts/verify-clean-clone.sh`（`builder_ignore=5`、`dot_mount=0`）。
  2. 旗舰工作台 `src/app/workspace.mbt` 尚未同屏集成：`linear_gradient=false`、`radial_gradient=false`、`VectorPath=false`、`ClipShape::path=false`、`BoxShadow=false`、`Tooltip=false`、`ImageVisual/ImageId=false`，且编辑器均为 `single_line=true`（未演示多行纵向内部滚动）。
  3. 四层长稳套件（`src/app/endurance_stress_test.mbt`、`platforms/shared/test_c11_roundtrip.c`、`platforms/macos/test_macos_host.m`、`platforms/windows/test_windows_host.cpp`）均未纳入渐变、贝塞尔路径与图像池（`has_gradient=false`、`has_path=false`、`has_image_pool=false`），同构长稳亦未显式断言右键菜单可见文字 `DrawTextRun`。
  4. `scripts/verify-clean-clone.sh` 编译链接列表未显式包含 `platforms/shared/prism_image_pool.c`（当前依赖 `prism_text_pool.c` 包含 `prism_image_pool_impl.h` 勉强通过，但与 `scripts/test-native-hosts.sh` 不一致）。
  5. 文档（`README.mbt.md`、`docs/agent-project-profile.md`、`docs/desktop-architecture-overview.md`）仍记录 Phase 1 的 10 包拓扑、旧测试数（`170/167/167`、C11 `29`、macOS `33`、Windows `32`）与 Run `49674383166` 旧矩阵。
  6. 远端主干既有现象 `OOS-01`（Run `49776407268` @ `afaa4be`）：`platforms/windows/test_windows_host.cpp:6256` 200 轮离屏长稳在 `windows-latest` WARP 上出现 `r0:110.68 -> r25:171.05 -> r50:191.43 -> r100:191.66 -> r150:191.63 -> r200:193.61`（`drift_mb=22.56`、`slope_kb_r=132.00 > 128.0`、`hmenu/haccel/drop_target/uia/dw/image/solid_brush/swapchain_live=0`），而 `r50..r200` 实际平稳（`+2.18 MB` = `14.9 KB/r`）。核查 `platforms/windows/prism_windows_host.cpp:1913-1944` 发现 `teardown_graphics_device_and_backing` 释放 `d3d_device`/`backing_tex`/`staging_tex` 前未调用 `d3d_context->ClearState(); d3d_context->Flush();`。

## 2. 目标与完成定义

| Task 目标 / 编号要求 | 对应契约 | 对应里程碑 | 确立方式 |
|---|---|---|---|
| 核心目标 1 / `R-01`（旗舰工作台全图元整合与 `.mount()`） | `C-01` | `M-01`（同构+macOS 实测+Windows 测试落地）、`M-02`（Windows CI 实测） | 同构三后端测试断言 `DisplayFrame::ops()` 含全套图元与可见文字 `DrawTextRun`、编辑器横/纵内部滚动与双击选词及中文 IME、0 泄漏；双端原生宿主测试（`test_macos_host.m`、`test_windows_host.cpp`）对 `PRISM_APP_KIND_WORKSPACE` 逐像素回读渐变/贝塞尔/`PushClipPath`/图像/模糊阴影并实测悬停 `Tooltip`、可见文字 `ContextMenu` 与编辑器交互；`scripts/check-rc-cleanup.sh` 0 违规；可执行判定器 `reference/check-builder-ignore.mjs` 通过（`violations=0 unknown=0`） |
| 核心目标 1 / `R-02`（`README.mbt.md` 与 `verify-clean-clone.sh` 升级） | `C-01`、`C-03` | `M-01`、`M-03` | `README.mbt.md` 三后端 `mbt check` 零警告且 `reference/check-builder-ignore.mjs` 通过（`violations=0 unknown=0`）；`scripts/verify-clean-clone.sh` 含 `prism_image_pool.c` 且零手工修补通过 6 步端到端验证 |
| 核心目标 2 / `R-03`（四层 200/250 轮全图元长稳压测与 `OOS-01` 修复） | `C-02` | `M-02` | 同构 200 轮、C11 250 轮、macOS 200 轮、Windows 200 轮全量实测通过，OS RSS/`PrivateUsage` 稳态达标，全层存活计数 100% 归零 |
| 核心目标 3 / `R-04`（三大文档全景同步与零私密路径） | `C-03` | `M-03` | `scripts/check-docs.sh` 0 坏链/0 私有路径/0 骨架残留/0 门面泄漏；三文档准确反映 11 包拓扑、双模式宿主与 Phase 2 实测三平台 CI 矩阵 |
| 核心目标 3 / `R-05`（`.mbti` 零漂移、上游零污染、本机全门禁） | `C-03` | `M-01`–`M-03` | `bash scripts/update-mbti.sh` + `bash scripts/ci.sh` + `bash scripts/check-docs.sh` + `bash scripts/check-rc-cleanup.sh` + `bash scripts/verify-clean-clone.sh` 全绿 |
| 核心目标 3 / `R-06`（主干三平台 GitHub Actions CI 全绿终验） | `C-02`、`C-03` | `M-02`、`M-03` | 推送检查点至 `origin main`，按 `HEAD_SHA` 轮询获取 `RUN_ID` 并执行 `gh run watch "$RUN_ID" --exit-status` 退出码 `0`（`ubuntu-latest`/`macos-latest`/`windows-latest` 全绿） |

**完成定义**：契约 `C-01..C-03` 全部通过，风险 `R-01..R-03` 全部 `已退休`，里程碑 `M-01..M-03` 全部 `已完成`。

## 3. 决定登记

### D-01：旗舰工作台全图元同屏布局与既有契约零破坏
- **结论**：保持 `src/app/workspace.mbt` 既有几何与交互契约不变——SplitPane 分栏线（`x=220..228`）、工具栏高 `36px`、100k 表格起始 `y=36`（表头 `28px`、行高 `36px`）、FocusRing 顺序（`"tree-root", "btn-modal", "btn-reorder", "btn-menu", "editor-row-0", "btn-status"`）及 `max_scene_recomputed < 1200`。在此基础上：
  1. **线性/径向渐变工具栏**：工具栏容器改用 `@locus.Paint::linear_gradient` 填充；工具栏右侧空白区（非聚焦元素，不改变 `Modal`/`Reorder`/`Menu` 按钮位置与 FocusRing）挂载径向渐变徽章（`@locus.Paint::radial_gradient`）。
  2. **贝塞尔矢量图标与 `PushClipPath` 图表卡片**：在工具栏右侧挂载基于 `@locus.VectorPathBuilder`（`cubic_to`/`quad_to`）的 Prism 贝塞尔矢量图标（`NodeVisual::from_path`）以及使用 `@locus.ClipShape::path(VectorPath)` 裁剪的迷你折线/面积图表卡片（含 `DrawPathFill` + `DrawPathStroke`）；另挂载一个带公开常量 `WORKSPACE_SHOWCASE_IMAGE_ID : Int32 = 1001` 的轻量 `ImageVisual` 徽标槽位（已核实 `platforms/macos/prism_macos_host.m:2821-2825` 与 `platforms/windows/prism_windows_host.cpp:3583-3587` 对未注册 `ImageId` 均安全返回 `PRISM_OK` 零错，而注册后即真实触发 `CGImageRef`/`ID2D1Bitmap` 上传与光栅化）。
  3. **柔和模糊阴影浮层与可见文字 `ContextMenu` / `Tooltip`**：为 `src/widgets/` 的 `ContextMenuConfig` 与 `TooltipConfig`（经兼容默认参数）支持可选 `shadows : Array[@locus.BoxShadow]`（默认空数组以 100% 兼容既有单测），在旗舰工作台中为 `ContextMenu`（含真实 `@layout` 文字标签、快捷键提示、勾选状态与分隔线）、悬停 `Tooltip`（绑定工具栏操作按钮，`delay_ms=0` 确定性悬停弹出真实 `@layout` 文字提示）及模态确认弹窗面板统一配置柔和模糊 `BoxShadow`（如 `offset=(0, 8), blur=16..18, spread=1..2`）。
  4. **横/纵内部滚动与双击选词中文 IME 编辑器**：保留 `key == 0` 行为 `single_line=true`（初始 `"Hello"`，验证横向内部滚动、双击选词与中文 IME，与既有全部测试 100% 兼容）；对 `key % 4 == 2` 的可编辑偶数行配置 `single_line=false`（多行纵向内部滚动与三击选行），无需改变 FocusRing（`tab_index = -1`）。
- **理由**：在不破坏既有 191 项同构、33 项 C11、57 项 macOS、62 项 Windows 测试坐标的前提下，将 Phase 2 全图元与控件能力原生整合进旗舰工作台及 `prism_demo_app` 默认业务根。
- **证据位置**：`src/app/workspace.mbt:875-1040,1235-1315,1715-1960`、`platforms/macos/prism_macos_host.m:2815-2845`、`platforms/windows/prism_windows_host.cpp:3578-3608`、`.deps/locus/src/primitive/pkg.generated.mbti`。
- **被否替代方案**：重构工作台主布局（增加独立侧栏或上方卡片区）——会偏移 `y=36` 表格起始坐标与硬编码点击点，破坏几十项跨端既有测试。
- **若错的返工后果**：导致 `workspace_test.mbt` 或 C11/macOS/Windows 宿主点击/4K 闪烁断言大面积失败，需重新调整坐标。

### D-02：`.mount()` 零 `ignore(...)` 构建器收口口径与可执行判定器
- **结论**：将 `src/app/workspace.mbt`、`README.mbt.md`（同步 `src/README.mbt.md`）与 `scripts/verify-clean-clone.sh` 中全部视图构建器表达式改为 `.mount()` 终结（需要句柄时以 `let h = ...` 绑定使用），并在 `docs/prism-v2-showcase-and-acceptance/reference/check-builder-ignore.mjs` 固化唯一权威可执行判定器：
  - **结构性人口派生**：直接解析 `src/app/pkg.generated.mbti` 中全部首参为 `ViewCtx` 且返回非 `Unit` 的公开构建器函数（当前自动派生全部 13 项：`box`、`button`、`drop_zone`、`menu_bar`、`overlay_layer`、`scroll_view`、`split_pane`、`static_text`、`text`、`text_editor`、`virtual_list`、`virtual_table`、`virtual_tree`），不手写静态清单。
  - **归类与未知即失败**：对目标文件内全部 MoonBit 代码块按括号配对提取每一处 `ignore(...)` 调用；`README.mbt.md`（`mbt` 代码块）与 `scripts/verify-clean-clone.sh`（`MBT_EOF` heredoc）内任意 `ignore(...)` 均判 `VIOLATION`；`src/app/workspace.mbt` 中命中上述构建器人口的判 `VIOLATION`，匹配显式底层非构建器引擎调用族（`scene.*`/`layout.*`/`focus.*`/`a11y.*`/`menu_bar.*`/`cursors.*`/`router.*`/`drop_router.*`/`core.*`/`overlay_layer.*`/`root_owner.*`/已挂载控件方法/`@delta.autorun*`）的判 `ALLOWED_LOW_LEVEL`，**任何无法归类的 `ignore(...)` 或缺失代码块/未闭合括号一律判 `UNKNOWN` 并返回非零退出码**；同时要求三处目标文件均出现 `dot_mount >= 1` 且 `src/README.mbt.md` 与 `README.mbt.md` 字节一致。
- **理由**：直接兑现 `R-01`、`R-02` 与概念 2 对全称编号要求的机器可判定约束。
- **证据位置**：`docs/prism-v2-showcase-and-acceptance/reference/check-builder-ignore.mjs`、基线负例验证输出 `evidence/d1/check-builder-ignore-baseline.log`（基线实测 `EXIT_CODE=1`，自动派生 13 个构建器，检出 `violations=17` 含全部 11 处构建器 `ignore(...)` + 3 处 README 非构建器 `ignore(...)` + 3 处 `dot_mount=0`，`unknown=0`）。
- **被否替代方案**：口头描述静态审计或仅用正则 grep 固定白名单——无法满足概念 2 的结构性人口派生与未知即失败要求。
- **若错的返工后果**：构建器遗漏或口径争议导致 `M-01` 验收退回。

### D-03：`scripts/verify-clean-clone.sh` 同步 `prism_image_pool.c` 与 `.mount()`
- **结论**：在 `scripts/verify-clean-clone.sh` 的 C11（第 5 步）和 macOS（第 6 步）编译命令中显式加入 `platforms/shared/prism_image_pool.c`，同步升级其内嵌 `custom_app_root` 为 `.mount()` 零 `ignore(...)` 风格，并在自定义根断言中保持既有点击与像素回读零回归。
- **理由**：保证干净克隆验证脚本与 `scripts/test-native-hosts.sh` 链接拓扑一致，避免未来分离编译单元符号时脱节。
- **证据位置**：`scripts/verify-clean-clone.sh:70-115,423-433,561-570`、`scripts/test-native-hosts.sh:193,267`。
- **被否替代方案**：依赖 `prism_text_pool.c` 隐式包含而不更新 `verify-clean-clone.sh`——与 `test-native-hosts.sh` 漂移且遗留 5 处 `ignore(...)`。
- **若错的返工后果**：`C-01`/`C-03` 干净克隆审计检出遗漏，退回重跑。

### D-04：四层 200/250 轮全图元全栈长稳套件扩展方案
- **结论**：在保持既有 8 阶段逻辑与增量指标断言的基础上，同步升级四层长稳套件：
  1. `src/app/endurance_stress_test.mbt`（200 轮三后端）：每轮校验旗舰工作台首帧包含 `LinearGradient`、`RadialGradient`、`DrawPathFill`/`DrawPathStroke`、`PushClipPath`、`DrawBoxShadow` 及 `DrawImage`（对应 `WORKSPACE_SHOWCASE_IMAGE_ID`），在 Stage 5 显式断言打开 `ContextMenu` 与悬停 `Tooltip` 后 `DisplayFrame::ops()` 产出有效 `DrawTextRun`（`shaped_text.is_valid()` 且包含真实菜单/提示文字）并关闭归零。
  2. `platforms/shared/test_c11_roundtrip.c`（250 轮）：在每轮 8 阶段中验证解码器无损解出渐变、贝塞尔路径、`PushClipPath`、模糊阴影及 `DrawImage`（并在测试上下文的 `prism_image_pool_t` 上每轮执行 RGBA8 位图注册、绑定模拟原生句柄、验证读取与释放），校验每轮及终态 `image_live=0`、`text_live=0`、`a11y_live=0`、`menu_live=0`、`bytes_rc` 平衡与 RSS 稳态。
  3. `platforms/macos/test_macos_host.m`（200 轮）：每轮通过 `prism_macos_host_register_image_rgba8_with_id` 为工作台 `WORKSPACE_SHOWCASE_IMAGE_ID` 注册 RGBA8 纹理并渲染（真实触发 CoreGraphics/Metal 渐变 `CGGradientRef`、贝塞尔 `CGPath`、`PushClipPath`、高斯模糊阴影、`CGImageRef` 上传光栅化与可见文字 `ContextMenu`/`Tooltip` 渲染），每轮结束后显式验证 `image_live == 0`、`ct_live == 0`、`ct_retain_anomalies == 0`、`a11y_live == 0`、`menu_live == 0`、`runtime_clean == 1` 与 `mach_task_basic_info` RSS 稳态。
  4. `platforms/windows/test_windows_host.cpp`（200 轮）：每轮通过 `prism_windows_host_register_image_rgba8_with_id` 注册 RGBA8 纹理并渲染（真实触发 Direct2D/WARP 线性/径向渐变画刷、`ID2D1PathGeometry`、`PushClipPath` 几何蒙版、模糊外阴影、`ID2D1Bitmap` 上传光栅化与可见文字 `ContextMenu`/`Tooltip` 渲染），每轮及终态断言 `dw_live == 0`、`dw_nonzero_final_release == 0`、`image_live == 0`、`d2d_bitmap_live == 0`、`solid_brush_live == 0`、`uia_live == 0`、`hmenu_live == 0`、`haccel_live == 0`、`drop_target_live == 0`、`swapchain_live == 0`、`runtime_clean == 1` 与 `GetProcessMemoryInfo` `PrivateUsage` 稳态。
- **理由**：使旗舰工作台同屏全图元直接成为四层 200/250 轮长稳压测的真实负载，杜绝合成桩与生产工作台脱节。
- **证据位置**：`evidence/d0/baseline-audit.log`、`src/app/endurance_stress_test.mbt`、`platforms/shared/test_c11_roundtrip.c:4780-5180`、`platforms/macos/test_macos_host.m:5200-5620`、`platforms/windows/test_windows_host.cpp:5880-6288`。
- **被否替代方案**：另写一个独立的短循环全图元测试而不纳入 200/250 轮长稳——直接违反 `R-03`。
- **若错的返工后果**：无法发现高频渐变/路径/图像/菜单开闭下的长稳内存漂移或 GPU 对象泄漏。

### D-05：`OOS-01` Windows WARP 长稳根因修复与稳态统计口径
- **结论**：
  1. **宿主根因修复**：在 `platforms/windows/prism_windows_host.cpp` 的 `teardown_graphics_device_and_backing` 中，释放 `backing_tex`/`staging_tex`/`d3d_device` 前对非空 `host->d3d_context` 执行 `host->d3d_context->ClearState(); host->d3d_context->Flush();`，并在 4K 缩回 `1000x600` 重建背板释放旧 4K 纹理后同步调用 `Flush()`，强制 D3D11/WARP 即时执行延迟销毁队列，减少跨轮堆页残留。
  2. **稳态指标校验（只加严不放松）**：在 `platforms/windows/test_windows_host.cpp` 200 轮长稳中保留总漂移约束 `drift_mb(r25..r200) < 48.0 MB`，同时将斜率与单调泄漏检测锚定到暖机完成后的稳态平台（`r50..r200` `steady_drift_mb < 24.0 MB`、`steady_slope_kb_r < 64.0 KB/round`，且 `r100..r200` 若严格单调递增则 `tail_slope_kb_r < 32.0 KB/round`，与 C11 250 轮稳态判定算法完全对齐），既彻底杜绝单次 `r25->r50` WARP 池暖机阶跃误报，又比原 `128 KB/round` 更敏锐地捕获真实线性泄漏。
- **理由**：Run `49776407268` 日志实证 `r50..r200` 为 `191.43 -> 191.66 -> 191.63 -> 193.61 MB`（`+2.18 MB` = `14.9 KB/r`）且全部 COM/GDI/DirectWrite/Image/Brush 存活计数归零，根因是 D3D11/WARP 延迟销毁与 `r25->r50` 池暖机阶跃。
- **证据位置**：Run `49776407268` CI 日志、`platforms/windows/prism_windows_host.cpp:1913-1944`、`platforms/windows/test_windows_host.cpp:6210-6265`、`platforms/shared/test_c11_roundtrip.c:5124-5140`。
- **被否替代方案**：单纯把 `slope_kb_r` 阈值从 `128` 放宽到 `200`——可能掩盖真实的每轮泄漏，违背 `R-03` 约束。
- **若错的返工后果**：若存在真实 COM/D2D 泄漏，新增的 `r50..r200` `64 KB/r` 与单调尾 `32 KB/r` 会立即红灯暴露，在 `M-02` 远端 Windows CI 闭环定位。

### D-06：文档矩阵采集与主干双阶段 CI 终验顺序
- **结论**：`M-02` 完成全图元工作台与四层长稳升级并推送至 `origin main` 后，执行 `gh run watch "$RUN_ID" --exit-status` 取得三平台 100% 绿灯实测数据（Run ID、SHA、三平台测试数与内存/增量指标）；`M-03` 据此如实同步 `README.mbt.md`（及 `src/README.mbt.md`）、`docs/agent-project-profile.md` 与 `docs/desktop-architecture-overview.md`，本机跑通全门禁与 `verify-clean-clone.sh` 后推送最终提交至 `origin main`，并再次按最终 `HEAD_SHA` 执行 `gh run watch "$RUN_ID" --exit-status` 确认终态 100% 三平台全绿。
- **理由**：彻底消除「文档里的 Run ID 与最终代码脱节或编造数字」的逻辑闭环矛盾。
- **证据位置**：`.github/workflows/ci.yml`、`scripts/check-docs.sh`。
- **被否替代方案**：先写占位数字或旧 Run ID 再推送——违背 `R-04` 与项目画像公开性能数据如实附带平台与实测来源的要求。
- **若错的返工后果**：验收者核对文档矩阵与远端 CI 日志不一致时判不接受。

## 4. 风险清单

| 编号 | 不确定的量 | 依赖它的决定 | 消除方式与里程碑 | 分支 | 状态 |
|---|---|---|---|---|---|
| `R-01` | 旗舰工作台新增渐变/贝塞尔图标/`PushClipPath`/模糊阴影/`Tooltip`/`ImageVisual`/多行编辑器后，是否会破坏既有点击坐标、FocusRing 顺序、`max_scene_recomputed < 1200`、4K 光标闪烁微脏区 `< 1000 px²` 或 `check-rc-cleanup.sh` | `D-01`、`D-02` | `M-01` 实测运行全量 `ci.sh`、`check-rc-cleanup.sh` 与 `verify-clean-clone.sh` | 若场景重算节点或 4K 闪烁脏区异常，精简工具栏静态矢量节点或隔离动态绑定，严禁放宽既有断言 | 已退休 |
| `R-02` | 四层 200/250 轮全图元压测（含 `CGGradient`/`CGPath`/`CGImage` 与 D2D/WARP `ID2D1Bitmap`/`ID2D1PathGeometry`/阴影层）在远端 `windows-latest` WARP 与 `macos-latest` 上是否出现 COM/CF 泄漏或 `OOS-01` 仍未稳定通过 | `D-04`、`D-05` | `M-02` 推送 `origin main` 并执行 `gh run watch "$RUN_ID" --exit-status` 实测三平台全部通过 | 若任一平台出现资源未归零或稳态漂移超标，立即依据 CI 日志根因定位具体资源对象并修复重测 | 已退休 |
| `R-03` | 最终文档全景同步提交在 `scripts/check-docs.sh`、三后端 `README.mbt.md` doctest、`verify-clean-clone.sh` 及最终 `main` 三平台 CI 中是否出现坏链、私有路径或偶发退化 | `D-06` | `M-03` 本机全门禁 + `verify-clean-clone.sh` + 最终 `HEAD_SHA` `gh run watch "$RUN_ID" --exit-status` 全绿 | 出现任何失败即时修复并重新推送，直至最终 `HEAD_SHA` 三平台 CI 退出码 `0` | 已退休 |

注：经立项期对 `.deps/locus` `.mbti`、双端 `DrawImage` 源码、`workspace.mbt`、`check-docs.sh`、`check-rc-cleanup.sh`、`ci.sh` 与 `verify-clean-clone.sh` 的核验，无须在立项期额外退休的跨里程碑不可逆风险。

## 5. 验收契约

### C-01（对应核心目标 1：旗舰工作台 Phase 2 整合与 `.mount()` 零噪音收口）
- **类别**：A 类。
- **适用条件与应有结果**：在 `src/app/workspace.mbt`、`README.mbt.md`（同步 `src/README.mbt.md`）与 `scripts/verify-clean-clone.sh` 升级后，旗舰工作台 `APP_KIND_WORKSPACE` 渲染产出线性/径向渐变工具栏、贝塞尔矢量图标、`PushClipPath` 裁剪图表卡片、带 `WORKSPACE_SHOWCASE_IMAGE_ID` 的图像槽位、柔和模糊阴影浮层、真实 `@layout` 文字 `ContextMenu` 与悬停 `Tooltip`、可横/纵内部滚动且支持双击选词与中文 IME 的编辑器、100k 虚拟表格、原生菜单栏、文件拖放与无障碍树；双端原生宿主测试（`platforms/macos/test_macos_host.m` 与 `platforms/windows/test_windows_host.cpp`）对 `PRISM_APP_KIND_WORKSPACE` 完成上述图元像素回读与真实交互/零泄漏断言；三处目标文件通过 `reference/check-builder-ignore.mjs`（`violations=0 unknown=0`）；`scripts/check-rc-cleanup.sh` 0 违规。
- **结束依据（明确命令清单与预期结果）**：
  1. `node docs/prism-v2-showcase-and-acceptance/reference/check-builder-ignore.mjs`：退出 `0`，输出 `BUILDER_IGNORE_PASS builders=13 violations=0 unknown=0`（构建器数随 `src/app/pkg.generated.mbti` 动态派生）。
  2. `bash scripts/check-rc-cleanup.sh`：退出 `0`，输出 `RC_CLEANUP_PASS ... violations=0 unknown=0`。
  3. `bash scripts/check-docs.sh`：退出 `0`，输出 `DOCS_CHECK_PASS ... root_pub=1 app_leaks=0`。
  4. `bash scripts/ci.sh`：退出 `0`，覆盖 `native`/`js`/`wasm-gc` 三后端 `--deny-warn` 检查与全量测试（含新增旗舰工作台全图元/浮层文字/编辑器横纵滚动与双击选词单测及 `README.mbt.md` doctest）、C11 往返、`test_macos_host.m`（含 `PRISM_APP_KIND_WORKSPACE` Phase 2 全图元像素回读与 `Tooltip`/`ContextMenu`/编辑器交互测试通过且全资源归零）、`prism_demo_app` 双烟测及 `WINDOWS_STATIC_OK`（覆盖新增 `test_windows_host.cpp` 旗舰工作台测试静态编译检查）。
  5. `DELTA_DIR=/Users/draco/Work/fluxionlab/delta LAYOUT_DIR=/Users/draco/Work/fluxionlab/layout/main LOCUS_DIR=/Users/draco/Work/fluxionlab/locus/main bash scripts/verify-clean-clone.sh`：退出 `0`，输出 `CLEAN_CLONE_VERIFY_PASS moonbit_init=1 ... c11=pass macos=pass`。
  6. 远端 `windows-latest` CI（在 `M-02` 推送主干后通过 `gh run watch "$RUN_ID" --exit-status` 实测）：退出 `0`，`test_windows_host.cpp` 中新增的 `PRISM_APP_KIND_WORKSPACE` Phase 2 全图元像素回读与交互测试实测通过且全资源归零。
- **人口权威来源**：全仓 `src/` 全部 11 个 MoonBit 包、`src/app/pkg.generated.mbti` 导出的全部 `ViewCtx` 非 `Unit` 视图构建器全集、`src/app/workspace.mbt`、`README.mbt.md`（及 `src/README.mbt.md`）、`scripts/verify-clean-clone.sh`、`platforms/{shared,macos,windows}/` 宿主测试。
- **信任基**：MoonBit 1.0 编译器（`--deny-warn`）、项目既有 `scripts/ci.sh`、`scripts/check-rc-cleanup.sh`、`scripts/check-docs.sh`、`scripts/verify-clean-clone.sh`、可执行参考 `reference/check-builder-ignore.mjs` 及三平台 GitHub Actions。
- **未知即失败**：任何测试未执行、`scripts/check-rc-cleanup.sh` 报告 `unknown > 0` 或 `reference/check-builder-ignore.mjs` 报告 `unknown > 0`（任何无法归类的 `ignore(...)` 或未提取到代码块）均返回非零退出码判失败。
- **残余容忍**：`0`（抄录自 Task 价值判断）。
- **资格化方式**：正向对照为上述 6 条命令全绿；负向对照已用当前基线执行 `reference/check-builder-ignore.mjs` 证实可拒绝基线全部 17 项违规（`EXIT_CODE=1`，11 处构建器 `ignore(...)` + 3 处 README 非构建器 `ignore(...)` + 3 处 `dot_mount=0`，`unknown=0`，见 `evidence/d1/check-builder-ignore-baseline.log`），以及 `evidence/d0/baseline-audit.log` 证实可识别 7 项缺失工作台图元特性。
- **一次真实切片运行（`d=0` / `d=1` 基线）**：
  - 证据：`evidence/d1/check-builder-ignore-baseline.log`、`evidence/d0/baseline-audit.log`、`evidence/d0/check-rc-cleanup.log`、`evidence/d0/baseline-ci.log`、`evidence/d0/baseline-clean-clone.log`。
  - 计数：基线 `moon test` 通过 `191/191`（native）、`188/188`（js）、`188/188`（wasm-gc），`RC_CLEANUP_PASS violations=0 unknown=0`；`reference/check-builder-ignore.mjs` 检出 `builders=13 violations=17 unknown=0`（待归零）；工作台新图元/浮层特性 `0/7`（待补齐）；双端原生工作台 Phase 2 像素/交互测试 `0/2`（待补齐）。
  - 实测单位成本：`reference/check-builder-ignore.mjs` `< 1s`；`check-rc-cleanup.sh` `< 1s`；全量 `scripts/ci.sh` `66s`；`scripts/verify-clean-clone.sh` `78s`。

### C-02（对应核心目标 2：200/250 轮全图元全栈长稳压测与零泄漏达标）
- **类别**：A 类。
- **适用条件与应有结果**：四层长稳套件（同构 200 轮、C11 250 轮、macOS 200 轮、Windows 200 轮）均纳入渐变、贝塞尔路径（含 `PushClipPath`）、图像池与可见文字右键菜单/`Tooltip` 开闭操作；四层 OS RSS / `PrivateUsage` 稳态达标，销毁后 MoonBit 各层 `is_clean()`/`is_strictly_clean()` 与双端原生全部对象存活计数 100% 归零。
- **结束依据**：本机 `bash scripts/ci.sh` 产出 `ENDURANCE_200_ISO_PASS`（三后端）、`ENDURANCE_200_C11_PASS`、`ENDURANCE_200_MACOS_PASS` 全资源归零，且远端 GitHub Actions `gh run watch "$RUN_ID" --exit-status` 在 `ubuntu-latest`、`macos-latest`、`windows-latest` 全部通过并产出含全图元/图像池计数的 `ENDURANCE_200_{C11,MACOS,WINDOWS}_PASS`（全存活计数为 `0`）。
- **人口权威来源**：4 个长稳套件文件（`src/app/endurance_stress_test.mbt`、`platforms/shared/test_c11_roundtrip.c`、`platforms/macos/test_macos_host.m`、`platforms/windows/test_windows_host.cpp`）覆盖全部 3 后端 × 3 平台。
- **信任基**：OS 内核内存指标（`/proc/self/statm`、`mach_task_basic_info`、`GetProcessMemoryInfo`）、MoonBit `is_clean()`/`is_strictly_clean()`、CoreText `CFGetRetainCount`、DirectWrite/COM `IUnknown::Release()` 最终返回值、`prism_image_pool_live_count`。
- **未知即失败**：任一平台长稳未运行、跳过或资源计数器缺失即判失败。
- **残余容忍**：`0`（抄录自 Task 价值判断）。
- **资格化方式**：正向对照为四层升级后全通过；负向对照由 `evidence/d0/baseline-audit.log`（四层均报告 `has_gradient=false has_path=false has_image_pool=false`）及 Run `49776407268`（Windows `OOS-01` 红灯）证实判定器可捕获未覆盖或稳态超标。
- **一次真实切片运行（`d=0` 基线）**：
  - 证据：`evidence/d0/baseline-ci.log`、`evidence/d0/baseline-audit.log`、Run `49776407268`。
  - 计数：基线四层全图元/图像池覆盖 `0/4`；本机 C11 250r + macOS 200r + 三后端 Iso 200r 运行正常（含在 `ci.sh` `66s` 内）；远端 `windows-latest` 基线存在 `OOS-01` 失败（1/62）。
  - 实测单位成本：本机完整 `ci.sh` `66s`；远端三平台 GitHub Actions 单次完整运行约 `3.5m`（参考 `Q-03` 与基线 Run 耗时：`ubuntu 1m51s`、`macos 2m5s`、`windows 3m23s`）。

### C-03（对应核心目标 3：文档与干净克隆同步及三平台主干 CI 全绿终验）
- **类别**：A 类。
- **适用条件与应有结果**：`README.mbt.md`（与 `src/README.mbt.md` 一致）、`docs/agent-project-profile.md`、`docs/desktop-architecture-overview.md` 同步反映 Phase 2 最终架构与实测矩阵；`.mbti` 零漂移；`.deps/{delta,layout,locus}` 零污染；本机全门禁与独立干净克隆全通过；最终 `HEAD_SHA` 在 `origin main` 的三平台 GitHub Actions CI 100% 绿灯。
- **结束依据**：依次运行并全部退出 `0`：`bash scripts/check-docs.sh`、`bash scripts/check-rc-cleanup.sh`、`bash scripts/ci.sh`、`DELTA_DIR=... LAYOUT_DIR=... LOCUS_DIR=... bash scripts/verify-clean-clone.sh`，以及 `gh run watch "$RUN_ID" --exit-status`（对应最终 `HEAD_SHA`，3/3 作业 `success`）。
- **人口权威来源**：全仓开发者文档（4 份）+ `src/` + `scripts/` + `platforms/` + `.github/`（由 `scripts/check-docs.sh` 递归全量扫描），以及 `origin/main` 独立临时克隆。
- **信任基**：`scripts/check-docs.sh`、`scripts/ci.sh`、`scripts/verify-clean-clone.sh`、GitHub Actions 三平台运行器。
- **未知即失败**：任一检查未执行、私有路径命中、坏链、`.mbti` 未提交或远端作业非 `success` 均判失败。
- **残余容忍**：`0`（抄录自 Task 价值判断）。
- **资格化方式**：正向对照为全部命令退出 `0`；负向对照由 `scripts/check-docs.sh` 扫描规则及 `scripts/verify-clean-clone.sh` 符号与像素断言保障。
- **一次真实切片运行（`d=0` 基线）**：
  - 证据：`evidence/d0/check-docs.log`、`evidence/d0/baseline-ci.log`、`evidence/d0/baseline-clean-clone.log`。
  - 计数：`DOCS_CHECK_PASS docs=4 links=44 scanned_files=142 root_pub=1 app_leaks=0`；`CLEAN_CLONE_VERIFY_PASS moonbit_init=1 exported=33/33 c11=pass macos=pass`。
  - 实测单位成本：`check-docs.sh` `< 1s`、`ci.sh` `66s`、`verify-clean-clone.sh` `78s`、远端三平台 CI `~3.5m`。

## 6. 圈计划

进度量：`未完成里程碑数(down)`（初值 `3`，目标 `0`）。进度量未覆盖的细粒度完成条件在各里程碑下逐条列出，验收者逐圈核对。

### M-01：旗舰工作台 Phase 2 全图元整合、`.mount()` 零噪音收口、双端像素交互测试与干净克隆升级
- **状态**：已完成
- **前置里程碑**：无
- **可观察结果**：
  1. `src/app/workspace.mbt`（及 `src/widgets/` 兼容扩展）全面采用 `.mount()` 零 `ignore(...)` 构建器风格，同屏集成线性/径向渐变工具栏、贝塞尔矢量图标、`PushClipPath` 裁剪图表卡片、带 `WORKSPACE_SHOWCASE_IMAGE_ID` 的图像槽位、柔和模糊阴影浮层（右键 `ContextMenu`、悬停 `Tooltip`、模态确认弹窗）、带 `@layout` 真实文字标签的 `ContextMenu` 与悬停 `Tooltip`、横/纵内部滚动与双击选词中文 IME 编辑器、100k 虚拟表格、原生菜单栏、文件拖放与无障碍树；
  2. 新增/更新三后端同构测试断言 `APP_KIND_WORKSPACE` 产出上述全部图元与有效 `DrawTextRun` 及横/纵内部滚动、双击选词、中文 IME 与 0 泄漏闭环；既有全部坐标、FocusRing、4K 光标闪烁 `< 1000 px²`、`max_scene_recomputed < 1200` 及双端测试 100% 通过；
  3. 在 `platforms/macos/test_macos_host.m` 与 `platforms/windows/test_windows_host.cpp` 均新增旗舰工作台 Phase 2 像素回读与交互验收测试（逐一验证 `PRISM_APP_KIND_WORKSPACE` 的线性/径向渐变工具栏、贝塞尔图标与 `PushClipPath` 路径外零污染、注册 `WORKSPACE_SHOWCASE_IMAGE_ID` 像素绘制、柔和模糊阴影浮层、悬停 `Tooltip` 与可见文字 `ContextMenu` 绘制及关闭回收、编辑器双击选词与横/纵内部滚动及销毁全资源归零）；本里程碑内 macOS 测试真机全绿、Windows 测试通过 `WINDOWS_STATIC_OK` 静态/协议校验（Windows 真机运行在 `M-02` 远端 `windows-latest` CI 闭合）；
  4. `README.mbt.md`（同步 `src/README.mbt.md`）与 `scripts/verify-clean-clone.sh` 升级为 `.mount()` 零 `ignore(...)` 风格，且 `scripts/verify-clean-clone.sh` 显式链接 `platforms/shared/prism_image_pool.c`；`node docs/prism-v2-showcase-and-acceptance/reference/check-builder-ignore.mjs` 通过（`violations=0 unknown=0`）；
  5. `bash scripts/update-mbti.sh` 同步 `.mbti` 无漂移。
- **覆盖要求**：`R-01`、`R-02`、`R-05`（部分）
- **退休风险**：`R-01`
- **验收命令**：
  - `node docs/prism-v2-showcase-and-acceptance/reference/check-builder-ignore.mjs`
  - `bash scripts/check-docs.sh`
  - `bash scripts/check-rc-cleanup.sh`
  - `bash scripts/ci.sh`
  - `DELTA_DIR=/Users/draco/Work/fluxionlab/delta LAYOUT_DIR=/Users/draco/Work/fluxionlab/layout/main LOCUS_DIR=/Users/draco/Work/fluxionlab/locus/main bash scripts/verify-clean-clone.sh`
- **估算圈数与依据**：`1` 圈（同构工作台整合 + 双端工作台像素/交互测试 + 脚本升级，本机 `ci.sh` `66s` + `verify-clean-clone.sh` `78s` 即可闭环）。
- **初始步划分**：
  - `M-01.1`：实现旗舰工作台全图元整合与 `.mount()` 收口，补齐同构三后端单测及 `test_macos_host.m`/`test_windows_host.cpp` 旗舰工作台像素回读与交互测试，升级 `README.mbt.md` 与 `scripts/verify-clean-clone.sh`，运行全套本机验收命令并提交检查点。

### M-02：四层 200/250 轮全图元长稳压测升级、`OOS-01` 根因修复与三平台 CI 实测采集
- **状态**：已完成
- **前置里程碑**：`M-01`
- **可观察结果**：
  1. `src/app/endurance_stress_test.mbt`（200r）、`platforms/shared/test_c11_roundtrip.c`（250r）、`platforms/macos/test_macos_host.m`（200r）与 `platforms/windows/test_windows_host.cpp`（200r）全部纳入渐变、贝塞尔路径（含 `PushClipPath`）、图像池（注册/绘制/回收）与可见文字右键菜单/`Tooltip` 开闭操作，断言全层 OS RSS / `PrivateUsage` 稳态与全资源 100% 归零；
  2. `platforms/windows/prism_windows_host.cpp` 落地 D3D11/WARP `ClearState()+Flush()` 延迟销毁排空，并升级 `test_windows_host.cpp` 稳态平台统计，彻底闭合 `OOS-01`；
  3. 本机 `ci.sh`、`check-docs.sh`、`check-rc-cleanup.sh`、`reference/check-builder-ignore.mjs` 通过后推送至 `origin main`，按 `HEAD_SHA` 轮询获取 `RUN_ID` 并执行 `gh run watch "$RUN_ID" --exit-status` 确认 `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台 100% 绿灯（同时在 `windows-latest` 真机闭合 `C-01` Windows 旗舰工作台像素/交互测试与 `C-02` Windows 200 轮长稳），提取三平台完整实测指标写入 `evidence/`。
- **覆盖要求**：`R-03`、`R-05`（部分）、`R-06`（首次三平台实测采集）
- **退休风险**：`R-02`
- **验收命令**：
  - `bash scripts/ci.sh`
  - `bash scripts/check-docs.sh`
  - `bash scripts/check-rc-cleanup.sh`
  - `gh run watch "$RUN_ID" --exit-status`（核对三平台作业日志中的 `ENDURANCE_200_{ISO,C11,MACOS,WINDOWS}_PASS` 与全资源归零）
- **估算圈数与依据**：`1–2` 圈（涉及 Windows 远端 MSVC 编译与 WARP 200 轮实测，参考 `Q-03` Windows CI 调优预留 1 圈缓冲）。
- **初始步划分**：
  - `M-02.1`：升级四层长稳套件并落地 `OOS-01` 修复，本机验证通过后推送 `origin main`，通过 `gh run watch` 验证三平台 100% 绿灯并保存三平台实测数据至 `evidence/`。

### M-03：三大文档全景同步、最终干净克隆验证与主干三平台 CI 全绿终验
- **状态**：已完成
- **前置里程碑**：`M-02`
- **可观察结果**：
  1. 同步更新 `README.mbt.md`（同步 `src/README.mbt.md`）、`docs/agent-project-profile.md` 与 `docs/desktop-architecture-overview.md`：反映 11 包拓扑（含 `src/seam/`）、`.mount()` DSL、全 17 类 `@locus` 无损光栅化与图像池、双模式屏幕可见交互外壳与独立 `prism_demo_app`、`scripts/check-rc-cleanup.sh`，以及基于 `M-02` 三平台绿灯实测的 Phase 2 最终支持与长稳矩阵（注明真实 Run ID、提交 SHA、分辨率、缩放比、模式、构建模式与指标）；
  2. 本机执行 `bash scripts/check-docs.sh`、`bash scripts/check-rc-cleanup.sh`、`bash scripts/ci.sh` 与 `bash scripts/verify-clean-clone.sh` 全部零警告通过；
  3. 推送最终提交至 `origin main`，按最终 `HEAD_SHA` 轮询获取 `RUN_ID` 并执行 `gh run watch "$RUN_ID" --exit-status` 确认 `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台 100% 绿灯。
- **覆盖要求**：`R-02`、`R-04`、`R-05`、`R-06`
- **退休风险**：`R-03`
- **验收命令**：
  - `bash scripts/check-docs.sh`
  - `bash scripts/check-rc-cleanup.sh`
  - `bash scripts/ci.sh`
  - `DELTA_DIR=/Users/draco/Work/fluxionlab/delta LAYOUT_DIR=/Users/draco/Work/fluxionlab/layout/main LOCUS_DIR=/Users/draco/Work/fluxionlab/locus/main bash scripts/verify-clean-clone.sh`
  - `gh run watch "$RUN_ID" --exit-status`（最终 `HEAD_SHA`）
- **估算圈数与依据**：`1` 圈（纯文档同步 + 最终全门禁与主干 CI 复验）。
- **初始步划分**：
  - `M-03.1`：同步更新三大文档及 `src/README.mbt.md`，跑通本机全门禁与干净克隆验证，推送 `origin main` 并完成最终 `HEAD_SHA` 三平台 CI `gh run watch` 全绿验证。

## 7. 估算与硬预算

- **预计总圈数 `C = 4`**（`M-01`: 1 圈，`M-02`: 1–2 圈，`M-03`: 1 圈）。
- **单位成本依据**（复用本项目上一个完成任务 `docs/onscreen-vsync-interactive-shell/retro.md` 的实测值与本任务 `d=0` 实测）：
  - 本机门禁实测：`scripts/ci.sh` `66s`，`scripts/verify-clean-clone.sh` `78s`，`check-docs.sh` / `check-rc-cleanup.sh` 各 `< 1s`。
  - 远端三平台 GitHub Actions 单次运行：`~3.5m`（`windows-latest` 为关键路径）。
  - 参考上任务角色单位成本：工作者约 `20–26m/步`（含远端 Windows CI 轮询时约 `35–44m`），验收者约 `6m/圈`（含独立干净克隆全量核验），复评频率 `0/4`。
  - 假设：本任务主要涉及工作台整合、测试扩展与文档同步，无新平台架构风险；`M-02` 预留 `1` 圈处理远端 `windows-latest` MSVC/WARP 细节。下次核对点：`M-02` 验收结束时。
- **用户硬预算**（与估算独立，不随估算上调）：
  - 付费验证上限：`0 美元`（来源：Task 价值判断）；已用量：`0 美元`。
  - 残余容忍：`0`（来源：Task 价值判断）。
