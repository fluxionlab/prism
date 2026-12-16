```text
status: 已完成
design-round: 1/3
cycle: 3/4
current-milestone: M-03
milestones: 3/3
risks: 3/3
progress: open-merge-gates(down): 6, 3, 0 || 1, 0
reentries: 0
next-step: 无（任务已完成）
```

# Prism Phase 2 审计缺陷修复（`prism-v2-hotfix`）设计文档

## 1. 背景与基线

- **任务来源**：队列 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v2/prism-v2.md` 的 `Q-05`（`prism-v2-hotfix`），闭合 Phase 2 完工后独立对抗性审计检出的全部 6 项跨端交互、几何渲染与门禁缺陷（`P0-1`、`P1-1..4`、`P2-1`），经 `PR + 三平台 CI` 合入 `main` 并在 `origin/main` 干净克隆上完成终验。
- **基线 Git 与依赖状态**（实测于 2026-12-17）：
  - 工作目录与分支：隔离 worktree `/Users/draco/Work/fluxionlab/prism/prism-v2-hotfix`，分支 `prism-v2-hotfix`，基线 commit `03084c037930eaa5faa277dfaf6c9dc38d50c51d`（与 `origin/main` 一致），工作树除新建的 `docs/prism-v2-hotfix/` 外完全干净。
  - 只读上游 SHA：`.deps/delta` = `fdbb1a366ce3d6f0c14a609d1eaed7fb3daeab03`，`.deps/layout` = `c36d709db611daa51ce74a2422cce39eb9185dd3`，`.deps/locus` = `bb7d9189293deb9def8e8677265867bb1a46705d`。
  - 工具链版本：`moon 0.1.20261207 (454d7df)`、`moonc v1.0.0-rc2+ca74ebe6d`、`moonrun 0.1.20261207`；本机 OS：`macOS 27.2.1 (26B131)`。
  - 既有 PR 状态：`gh pr list --head prism-v2-hotfix --state all` 为空（尚未创建 PR）。
- **基线实测结果**（证据目录 `docs/prism-v2-hotfix/evidence/d0/`）：
  - `bash scripts/check-docs.sh`（耗时 `<1s`，`evidence/d0/check-docs.log`）：`DOCS_CHECK_PASS docs=4 links=55 scanned_files=142 root_pub=1 app_leaks=0`。
  - `bash scripts/check-rc-cleanup.sh`（耗时 `<1s`，`evidence/d0/check-rc-cleanup.log`）：`RC_CLEANUP_PASS files=38 audited_structs=25 closure_enums=2 violations=0 unknown=0`。
  - `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh`（耗时 `65s`，`evidence/d0/baseline-ci.log`）与默认 `bash scripts/ci.sh`（耗时 `50s`，`evidence/d0/baseline-default-ci.log`）：
    - `moon fmt --check`、`.mbti` 零漂移、`check-docs.sh`、`moon check --deny-warn`（`native`/`js`/`wasm-gc`）、`moon test`（`native` 192/192、`js` 189/189、`wasm-gc` 189/189）、`test-native-host-gate.sh`、`test_c11_roundtrip`（`33/33`，`ENDURANCE_200_C11_PASS`）、`test_macos_host`（`59/59`，`ENDURANCE_200_MACOS_PASS`）全部通过。
    - **基线既有失败记录**：在未改动基线 `03084c0` 上，本机 macOS 27.2.1 执行 `prism_demo_app --smoke-exit-after-frames 3 --blink-ms 40`（及 `--backend cg --dark --smoke-exit-after-frames 2`）确定性失败：`FAIL: leaked macOS native menu objects = 1`（`active_windows=0 menu_live=1 a11y_live=0 ct_live=0 image_live=0 runtime_clean=1`）。该问题列为风险 `R-01` 在 `M-02` 中排查修复。
- **基线源码缺陷核实**：
  1. `P0-1`：`platforms/windows/prism_windows_host.cpp:1234` 仅设 `CS_HREDRAW | CS_VREDRAW`（缺 `CS_DBLCLKS`）；`934–992` 缺 `WM_*BUTTONDBLCLK` 与 `WM_KILLFOCUS` 处理且 `pending_win32_click_count == 0` 时硬编码 `clicks = 1`。
  2. `P1-1`：`platforms/windows/prism_windows_host.cpp:5269–5283` 中 `prism_windows_host_onscreen_config()` 继承 `scale_factor = 1.0`；`5363` 与 `5417–5443` 直接传递 `config->scale_factor`。
  3. `P1-2`：`platforms/windows/prism_windows_host.cpp:2268–2293`、`2926–2940`、`3006–3023` 仍直接按 `half_w`/`half_h` 独立截断半径；`2423–2454` `compute_effective_corner_radii()` 未将单轴为零的角归零。
  4. `P1-3`：`scripts/check-rc-cleanup.sh` 未被 `scripts/ci.sh` 与 `scripts/verify-clean-clone.sh` 调用，缺少 `--self-test` 模式；且最小验证实验（`evidence/d0/rc-crossfile-probe.log`）证实其 `functionsForStruct()` 未追踪同包跨文件 `register_*_cleanup` 辅助函数（导致跨文件 helper 清理出现误报 `rc=1`）。
  5. `P1-4`：`platforms/shared/test_c11_roundtrip.c:5066` 4K 闪烁仅在 `r == 0 || r == 49 || r == 99 || r == 149 || r == 199` 采样（`blink_4k_samples == 5`），缺少 `r == 24` 与 `r == 249`。
  6. `P2-1`：`platforms/macos/prism_macos_host.m:956–984` 的 `otherMouseDown:`/`otherMouseUp:` 硬编码 `PRISM_MOUSE_BUTTON_MIDDLE`；`5100–5213` 测试投递辅助函数仅区分 `LEFT`/`RIGHT`（及 drag 时的 `MIDDLE`），未转发侧键 `3`/`4`。

## 2. 目标与完成定义

### 核心目标与编号要求映射

| 要求 | 承重目标 | 确立方式 |
|---|---|---|
| **R-01**（Windows 真机多击状态机 `P0-1`） | 核心目标 1 | `windows-latest` CI 运行 `test_windows_host.exe` 新增无 `pending_win32_click_count` 桩的真实 `SendMessageW` 双击选词/三击选行与位移/换键/`WM_KILLFOCUS` 重置测试 + `ubuntu-latest` CI（及 `M-02` 退休 `R-01` 后的本机 macOS）保持既有 `WINDOWS_STATIC_OK` 通过 |
| **R-02**（Windows 屏幕可见窗口首帧 HiDPI 自动探测 `P1-1`） | 核心目标 1 | `windows-latest` CI 运行 `test_windows_host.exe` 新增 `scale_factor <= 0.0` 自动 DPI 解析（验证 `prism_windows_host_onscreen_config().scale_factor == 0.0` 及 `GetDpiForWindow` 生效）与显式 `scale_factor > 0.0` 覆盖单测 + `prism_demo_app.exe` 双烟测 |
| **R-03**（Windows 圆角矩形 CSS 等比缩放统一 `P1-2`） | 核心目标 1 | `windows-latest` CI 运行 `test_windows_host.exe` 新增胶囊盒（`120x36`, `r = 999`）逐像素回读测试（验证上下水平直边、左右半圆端帽、单轴零角直角化及阴影/描边轮廓贴合） |
| **R-04**（Perceus RC 跨文件聚合与 CI 接入 `P1-3`） | 核心目标 2 | 本机及三平台 CI 执行 `bash scripts/check-rc-cleanup.sh --self-test`（含单文件负例、跨文件负例、跨文件 `register_*_cleanup`/构造/`dispose` 正例及零临时残留）与 `bash scripts/ci.sh`、`bash scripts/verify-clean-clone.sh` 内自动执行 `bash scripts/check-rc-cleanup.sh` |
| **R-05**（C11 250 轮 4K 边界对称 `P1-4` & macOS 侧键对称 `P2-1`） | 核心目标 2 | 三平台 CI 运行 `test_c11_roundtrip` 验证 `blink_4k_samples == 7`（覆盖 `r == 0, 24, 49, 99, 149, 199, 249`）与 RSS 稳态；本机及 `macos-latest` 运行 `test_macos_host` 验证真实 `NSEvent` `buttonNumber == 3`（`BACK`）与 `4`（`FORWARD`）及非 3/4（`MIDDLE`）投递 |
| **R-06**（文档合规、PR+CI 三平台全绿合入 `main` 与干净克隆终验） | 核心目标 3 | `bash scripts/check-docs.sh` 零错误、`gh pr checks prism-v2-hotfix --watch` 三平台全绿、`gh pr merge prism-v2-hotfix --merge`（不传 `--delete-branch`），验收者在 `origin/main` 干净克隆复验全套门禁并通过 |

### 完成定义

全部 3 条核心目标的验收契约通过（残余容忍 `0`），全部 3 条风险（`R-01..R-03`）退休，全部 3 个里程碑（`M-01..M-03`）状态为 `已完成`，且 `.deps/{delta,layout,locus}` 零污染。

## 3. 决定登记

- **D-01（Windows 真机多击状态机设计）**
  - **结论**：在 `ensure_win32_window_class()` 将 `wc.style` 设为 `CS_HREDRAW | CS_VREDRAW | CS_DBLCLKS`。在 `prism_windows_host` 增加多击追踪字段（`last_click_button`、`last_click_count`、`last_click_time_ms`、`last_click_phys_x`、`last_click_phys_y`、`has_last_click`）。封装统一 helper `win_resolve_down_click_count(host, btn, phys_x, phys_y, is_dblclk)` 与 `win_resolve_up_click_count(host, btn)` 及 `win_reset_click_tracking(host)`：
    - 若 `host->pending_win32_click_count > 0`，直接使用该覆盖值（保持全部既有单测辅助函数 100% 兼容）；
    - 否则按下时读取 `DWORD now = static_cast<DWORD>(GetMessageTime())`、`UINT dbl_ms = GetDoubleClickTime()`、`int half_cx = GetSystemMetrics(SM_CXDOUBLECLK) / 2`、`int half_cy = GetSystemMetrics(SM_CYDOUBLECLK) / 2`：若 `has_last_click` 为真、同按钮 `btn == last_click_button`、无符号时间差 `static_cast<DWORD>(now - last_click_time_ms) <= dbl_ms` 且 `std::abs(phys_x - last_click_phys_x) <= half_cx && std::abs(phys_y - last_click_phys_y) <= half_cy`，则 `clicks = last_click_count + 1`（若是 `WM_*BUTTONDBLCLK` 且按上述条件算出 `< 2`，仍至少为 `2`）；否则 `clicks = 1`。更新追踪状态；
    - 抬起时若 `has_last_click && btn == last_click_button` 则沿用 `last_click_count`，否则为 `1`；
    - 在 `WM_KILLFOCUS`、`WM_CANCELMODE` 或 `WM_CAPTURECHANGED`（外部抢占取消）时调用 `win_reset_click_tracking(host)`；
    - 完整覆盖 `WM_LBUTTONDBLCLK`、`WM_RBUTTONDBLCLK`、`WM_MBUTTONDBLCLK`、`WM_XBUTTONDBLCLK`（其中 `WM_XBUTTONDBLCLK` 返回 `TRUE`）。
  - **理由**：与 Windows 官方 `DOWN -> UP -> DBLCLK -> UP -> DOWN -> UP` 消息序列一致，无符号 `DWORD` 差值免疫 49.7 天计时回绕，同时保留 `pending_win32_click_count` 既有单测兼容。
  - **证据位置**：`platforms/windows/prism_windows_host.cpp:104, 934–992, 1234`。
  - **被否替代方案**：仅响应 `WM_LBUTTONDBLCLK` 返回固定 `2`（无法支持三击选行与中/右/侧键多击，被否）。
  - **返工后果**：若 Windows `GetMessageTime()` 在无消息泵 `SendMessageW` 下与真实窗口消息有差异导致选词/选行测试失败，将在 `M-01` 首次 `windows-latest` 草稿 PR CI 上立即暴露并修正，不牵连其他里程碑。

- **D-02（Windows 屏幕可见窗口首帧 HiDPI 自动探测时序）**
  - **结论**：将 `prism_windows_host_onscreen_config()` 的 `cfg.scale_factor` 设为 `0.0`（与 macOS `0.0` 自动探测语义对称）；`prism_windows_host_default_config()` 维持 `1.0`。在 `prism_windows_host_create()` 中：
    - 判断 `const bool auto_scale = !(config->scale_factor > 0.0 && std::isfinite(config->scale_factor));`；
    - 若 `auto_scale`，建窗前先查询 `UINT sys_dpi = GetDpiForSystem(); double init_scale = (sys_dpi > 0) ? (static_cast<double>(sys_dpi) / 96.0) : 1.0;`（否则 `init_scale = config->scale_factor`）；
    - 按 `init_scale` 分配初始背板并调用 `create_host_hwnd(...)`；
    - 建窗后若 `auto_scale`，再查询 `UINT win_dpi = GetDpiForWindow(host->hwnd); double resolved_scale = (win_dpi > 0) ? (static_cast<double>(win_dpi) / 96.0) : init_scale;`；若 `std::fabs(resolved_scale - host->scale_factor) > 1e-6`，重新调用 `allocate_backing_surface(host, config->logical_width, config->logical_height, resolved_scale)`，并在 `host->in_programmatic_resize = 1` 下按新 DPI 调用 `AdjustWindowRectExForDpi` + `SetWindowPos(..., SWP_NOMOVE | SWP_NOZORDER | SWP_NOACTIVATE)` 同步调整窗口物理客户区尺寸；
    - 在 `win_create_dxgi_swapchain` 之前完成上述同步，且随后所有 4 条 `prism_bridge_window_create*` 分支统一传入 `host->scale_factor`（而非 `config->scale_factor`）。
    - 在 `prism_demo_app.cpp` 中保留既有选项兼容并可按需支持 `--scale`（或确认默认 `prism_windows_host_onscreen_config` 自动解析为 `> 0.0`）；检查 `test_windows_host.cpp` 所有既有 `prism_windows_host_onscreen_config` 调用，确保不破坏显式 `scale_factor` 覆盖。
  - **理由**：保证高 DPI 显示器上首帧布局、文字测量、背板纹理与 DXGI 交换链均一步到位处于原生 DPI，避免首帧 1x 糊帧后再跳变。
  - **证据位置**：`platforms/windows/prism_windows_host.cpp:5269–5444`；macOS 对照 `platforms/macos/prism_macos_host.m:4226–4231`。
  - **被否替代方案**：仅在 `WM_DPICHANGED` 后修正（高分屏首帧仍以 1.0x 挂载，违反 `R-02`，被否）。
  - **返工后果**：局部限于 `prism_windows_host_create`，由 `M-01` `windows-latest` CI 验证。

- **D-03（Windows 圆角矩形统一 CSS 等比缩放）**
  - **结论**：
    - 在 `compute_effective_corner_radii(const prism_rounded_rect_t *rr)` 中补充单轴为零收敛为直角逻辑（`if (tlx <= 0.0 || tly <= 0.0) { tlx = 0.0; tly = 0.0; }`，四角一致，且对 `NaN`/负值安全归零，与 macOS `prism_macos_host.m:1954–1957` 完全一致）；
    - 新增 `corner_radii_is_uniform(const prism_corner_radii_t *r)` 供均一圆角快路径判断；
    - `create_rounded_rect_geometry()`、`draw_rounded_rect_fill_win()` 与 `draw_rounded_rect_stroke_aligned_win()` 的 `Center` 分支全部先调用 `prism_corner_radii_t eff = compute_effective_corner_radii(&rr)`，再统一使用 `eff`（均一时走 `CreateRoundedRectangleGeometry`/`FillRoundedRectangle`/`DrawRoundedRectangle`，非均一时走四段三次贝塞尔路径）；
    - 审计全文件所有访问 `radii` 的位置（`grep` 已核实仅 `rounded_rect_is_uniform`、`create_rounded_rect_geometry`、`compute_effective_corner_radii`、`inflate_rounded_rect`、`draw_rounded_rect_fill_win`、`draw_rounded_rect_stroke_aligned_win` 6 处），杜绝漏点。
  - **理由**：彻底消除 `120x36`、`r = 999` 胶囊盒在 Windows 上被独立截断成 `(60, 18)` 椭圆而与 `inflate_rounded_rect`（已用 `compute_effective_corner_radii` 算出 `(18, 18)`）产生填充/阴影/描边轮廓分离的缺陷。
  - **证据位置**：`platforms/windows/prism_windows_host.cpp:2247–2496, 2913–3036`；macOS 权威对照 `platforms/macos/prism_macos_host.m:1938–1980`。
  - **被否替代方案**：仅修改 `create_rounded_rect_geometry()` 而保留 `FillRoundedRectangle` 快路径独立截断（导致常规均一胶囊盒填充仍画成椭圆，被否）。
  - **返工后果**：局部限于 `prism_windows_host.cpp` 圆角绘制 helpers，在 `M-01` 像素回读测试中直接验证。

- **D-04（`scripts/check-rc-cleanup.sh` 跨文件聚合补全、`--self-test` 与 CI 集成）**
  - **结论**：
    - 保持按包目录聚合全部非测试 `.mbt` 文件的结构，同时升级函数与清理路径追踪：
      1. 对 `scope-owned` 结构体，除 `S::...` 与返回 `S` 的构造函数外，追踪包内被 `S` 相关函数调用的清理辅助函数（如 `register_*_cleanup` 或接收 `S` 参数并注册 `.on_cleanup(...)` 的同包函数），使跨文件拆分的 `on_cleanup` / `register_*_cleanup` 正确被解析（同时保留任何未置 `None`/未 `.clear()` 闭包字段必报 `VIOLATION` 的严格性）；
      2. 对 `container/subsystem` 结构体，追踪 `S::dispose` / `S::destroy_wire` / `S::clear_roots`（以及被其调用的同包清理辅助函数）跨文件置 `None`/`.clear()`；
    - 新增 `--self-test` CLI 参数：在临时目录（`trap` 确保退出必清理）运行 4 组独立夹具：
      1. 单文件未置空闭包字段（负例 → 必退出非零且含 `VIOLATION`）；
      2. 同包跨文件（`types.mbt` + `ctor.mbt`）漏清部分闭包字段（负例 → 必退出非零且含 `VIOLATION`）；
      3. 同包跨文件（`types.mbt` + `teardown.mbt`）`dispose` 漏清闭包集合/字段（负例 → 必退出非零且含 `VIOLATION`）；
      4. 同包跨文件（`types.mbt` + `cleanup_helper.mbt`）通过 `register_*_cleanup` / `on_cleanup` 与 `dispose` 全部置空（正例 → 必退出 0 且 `violations=0 unknown=0`）；
    - 在 `scripts/ci.sh`（第 `[2/7]` 步紧随 `bash scripts/check-docs.sh` 之后）调用 `bash scripts/check-rc-cleanup.sh --self-test` 与 `bash scripts/check-rc-cleanup.sh`；在 `scripts/verify-clean-clone.sh`（第 `[clean-clone 2/6]` 步）显式调用 `bash scripts/check-rc-cleanup.sh --self-test` 与 `bash scripts/check-rc-cleanup.sh`；同步更新 `docs/agent-project-profile.md` 第 7 节对 `check-rc-cleanup.sh` 已纳入 `scripts/ci.sh` 的事实描述。
  - **理由**：立项最小实验（`evidence/d0/rc-crossfile-probe.log`）证实当前脚本缺少 `--self-test`、未接入 `ci.sh`/`verify-clean-clone.sh`、且跨文件 `register_*_cleanup` 存在盲区。
  - **证据位置**：`scripts/check-rc-cleanup.sh`、`scripts/ci.sh:50–56`、`scripts/verify-clean-clone.sh:65–69`、`evidence/d0/rc-crossfile-probe.log`。
  - **被否替代方案**：仅在 `ci.sh` 接入而不补 `register_*_cleanup` 与 `--self-test`（不满足 `R-04` 且无法证明门禁判别力，被否）。
  - **返工后果**：纯脚本改动，耗时 `<1s`，返工成本极低。

- **D-05（C11 250 轮压测 4K 边界对称与 macOS 侧键映射对称）**
  - **结论**：
    - `platforms/shared/test_c11_roundtrip.c:5066` 将 4K 闪烁条件改为 `if (r == 0 || r == 24 || r == 49 || r == 99 || r == 149 || r == 199 || r == 249)`，同步更新 `5328` 行断言 `CHECK_EQ_I32(blink_4k_samples, 7, "7 periodic 4K caret blink samples")`。
    - `platforms/macos/prism_macos_host.m`：
      - 新增静态映射函数 `macos_other_mouse_button_from_number(NSInteger button_number)`：`3 -> PRISM_MOUSE_BUTTON_BACK`，`4 -> PRISM_MOUSE_BUTTON_FORWARD`，其余 -> `PRISM_MOUSE_BUTTON_MIDDLE`，在 `otherMouseDown:` 与 `otherMouseUp:` 统一调用；
      - 升级 `prism_macos_host_send_ns_mouse_down` / `prism_macos_host_send_ns_mouse_up` / `prism_macos_host_send_ns_mouse_drag` 支持 `PRISM_MOUSE_BUTTON_MIDDLE`、`PRISM_MOUSE_BUTTON_BACK`、`PRISM_MOUSE_BUTTON_FORWARD`：对 `other` 按钮使用 `CGEventCreateMouseEvent` + `CGEventSetIntegerValueField(cg, kCGMouseEventButtonNumber, btn_num)`（`MIDDLE->2`, `BACK->3`, `FORWARD->4`）+ `[NSEvent eventWithCGEvent:cg]` 构造真实带 `buttonNumber` 的 `NSEvent` 并转发至 `otherMouseDown:`/`otherMouseUp:`/`otherMouseDragged:`（已由立项最小实验 `evidence/d0/macos-side-btn-probe.log` 验证 `buttonNumber` 精确输出 `2`/`3`/`4`）；并在 `prism_macos_host_stats_t` 或既有统计字段记录最后派发的 mouse button / 侧键处理计数以便 `test_macos_host.m` 断言真实路由结果（不改既有 C-ABI 签名）。
  - **理由**：立项最小实验证实 `[NSEvent mouseEventWithType:NSEventTypeOtherMouseDown ...]` 无法自定义 `buttonNumber`，必须经 `CGEvent` + `kCGMouseEventButtonNumber` 生成真实 `buttonNumber == 3/4` 的 `NSEvent`。
  - **证据位置**：`evidence/d0/macos-side-btn-probe.log`、`platforms/macos/prism_macos_host.m:956–984, 5100–5213`、`platforms/shared/test_c11_roundtrip.c:5066, 5328`。
  - **被否替代方案**：仅在测试里 mock 一个 fake `NSEvent` 子类（不走真实 AppKit/CGEvent 构造路径，被否）。
  - **返工后果**：局部限于 `platforms/macos/` 与 `test_c11_roundtrip.c`，本机 macOS 1 分钟内即可实测。

- **D-06（里程碑顺序与草稿 PR 策略）**
  - **结论**：按「最高跨平台风险前置」划分 3 个里程碑：`M-01`（Windows `P0-1`/`P1-1`/`P1-2` + 推送并建草稿 PR 验证 `windows-latest` CI）→ `M-02`（`P1-3` RC 门禁 + `P1-4` C11 压测 + `P2-1` macOS 侧键 + `R-01` 本机 macOS 27.2.1 `prism_demo_app` `menu_live=1` 排查修复，全量本地门禁 + 三平台草稿 PR CI 全绿）→ `M-03`（合入最新 `origin/main` → PR 转正 → 三平台 CI 全绿 → `gh pr merge --merge` 不删分支 → 验收者 `origin/main` 干净克隆终验）。
  - **理由**：Windows 代码无法在 macOS 本地编译执行，尽早在 `M-01` 开启草稿 PR 触发 `windows-latest` CI 可在最早时间暴露任何 MSVC `-W4 -WX` 编译或 Win32 运行时问题，避免后期返工。
  - **证据位置**：任务特定说明第 2 条。
  - **被否替代方案**：先做完所有改动再建 PR（会把 Windows 编译/运行时问题推迟到最后，返工成本高，被否）。
  - **返工后果**：无。

## 4. 风险清单

| 编号 | 不确定的量 | 依赖它的决定 | 消除方式与分支 | 状态 |
|---|---|---|---|---|
| **R-01** | 本机 macOS 27.2.1 上基线 `prism_demo_app --smoke-exit-after-frames` 确定性报 `menu_live=1` 的根因（是 `prism_macos_host_close_window` 中 `prism_macos_menu_teardown` 早于 `teardown_appkit_and_backing` 关窗/或 RunLoop 事件排空不足，还是 macOS 27.2.1 系统级只增缓存） | `D-06`（本机 `bash scripts/ci.sh` 全绿） | 排入 `M-02`：工作者用最小诊断确认哪一个 `PrismMacosMenu`/`MenuItem`/`Target` 存活及保留路径。**分支 A**（优先）：在 `platforms/macos/prism_macos_menu.m` / `prism_macos_host.m` 修正卸载顺序与 AppKit 菜单排空，使本机 macOS 27.2.1 与 `macos-latest` CI 上 `prism_demo_app` 均稳定 `menu_live=0` 且既有 59 项 macOS 测试全绿。**分支 B**：若确证为 macOS 27.2.1 AppKit 框架进程内不可释放单例，提供精确对象类名与 retain count 证据并提交独立评审裁定（不得静默放宽 `macos-latest` CI 门禁）。 | 已退休（`cycle-2`，分支 A 闭合：本机干净克隆与 Run `49868794580` `macos-latest` @ `f62f8e7` 双烟测均 `menu_live=0`） |
| **R-02** | `platforms/windows/` 新增代码在真实 MSVC 19.x `-std:c++17 -W4 -WX` 与 `windows-latest`（Windows Server 96-DPI 无头交互桌面）上的编译警告与真实 `SendMessageW` `WM_LBUTTONDBLCLK`/`GetMessageTime()`/`GetDpiForWindow()` 行为 | `D-01`、`D-02`、`D-03` | 排入 `M-01`（首个里程碑）：推送 `origin prism-v2-hotfix` 并创建草稿 PR，直接观察 `windows-latest` CI 实测日志；若有 MSVC 警告或 Win32 消息/DPI 行为偏差，当场在 `M-01` 内修正并重测至绿。 | 已退休（`cycle-1`，Run `49863149466` Job `153653079882` @ `5ebf008`） |
| **R-03** | `scripts/check-rc-cleanup.sh` 升级跨文件与 `register_*_cleanup` 解析并在 `scripts/ci.sh`（三平台 Windows Git Bash + Linux + macOS）执行时，是否存在 Windows 路径分隔符（`\` vs `/`）或跨平台 `mktemp`/Node 临时目录清理差异 | `D-04` | 排入 `M-02`：脚本内统一使用 Node `os.tmpdir()` + `fs.mkdtempSync` + `finally { fs.rmSync }` + POSIX 路径归一化，在本机 macOS 与草稿 PR `ubuntu-latest`/`windows-latest` CI 上三平台实测验证。 | 已退休（`cycle-2`，本机干净克隆与 Run `49868794580` 三平台 CI @ `f62f8e7` 均 `RC_CLEANUP_SELF_TEST_PASS ... temp_cleaned=1` 且 `RC_CLEANUP_PASS`） |

## 5. 验收契约

### 契约 C-01（对应核心目标 1：`P0-1`、`P1-1`、`P1-2` Windows 真机多击、首帧 HiDPI 与 CSS 圆角统一）

- **探索边界**：
  - 适用条件：`platforms/windows/prism_windows_host.cpp` 与 `platforms/windows/test_windows_host.cpp`（严格限定于 Task「价值判断 · 范围判定」与 `R-06` 允许改动面，不修改 `scripts/test-native-hosts.sh`）。
  - 应有结果：Windows 真机窗口消息（无 `pending_win32_click_count` 桩）支持左/右/中/侧键多击递增与超时/换键/位移超界/`WM_KILLFOCUS` 重置并在工作台编辑器触发双击选词与三击选行；`prism_windows_host_onscreen_config().scale_factor == 0.0` 自动探测 `GetDpiForSystem()`/`GetDpiForWindow()` 且显式 `scale_factor > 0.0` 原样生效；填充/裁剪/描边统一 CSS 等比圆角且单轴零角直角化，胶囊盒像素回读与阴影/描边轮廓贴合；既有 64 项 Windows 宿主测试、`prism_demo_app.exe` 双烟测与既有 `WINDOWS_STATIC_OK` 静态校验零退化、零泄漏。
  - 结束依据：草稿/正式 PR 上 `windows-latest` CI 运行 `PRISM_WINDOWS=required bash scripts/ci.sh` 全绿且新增测试均通过、`ubuntu-latest` CI 产出既有 `WINDOWS_STATIC_OK`（`M-02` 退休风险 `R-01` 后本机 macOS `bash scripts/ci.sh` 同样到达第 7 步并产出 `WINDOWS_STATIC_OK`）。
- **人口的权威来源**：`platforms/windows/test_windows_host.cpp` 全部测试用例（基线 64 项 + 新增 `P0-1`/`P1-1`/`P1-2` 回归测试）与 `platforms/windows/prism_demo_app.cpp` 双烟测（AUTO/DXGI + WIC/GDI Dark）。
- **信任基**：GitHub Actions `windows-latest` MSVC 工具链、Win32/Direct2D/DirectWrite/D3D11 WARP 系统 API 及既有 `scripts/ci.sh` 门禁。
- **未知即失败**：`windows-latest` CI 未运行、跳过任一新增测试、编译存在警告（`-W4 -WX`）或任意资源计数非零均判失败。
- **残余容忍**：`0`（抄自 Task「价值判断」）。
- **资格化方式**：A 类契约——`windows-latest` CI 执行 `PRISM_WINDOWS=required bash scripts/ci.sh` 产出 `WINDOWS_HOST_PASS`（含全部新增测试 `[ok]` 项）、`ENDURANCE_200_WINDOWS_PASS`、`WINDOWS_DEMO_SMOKE_PASS` ×2；`ubuntu-latest` CI（及 `M-02` 退休风险 `R-01` 后的本机 macOS）执行既有 `scripts/test-native-hosts.sh` 静态段产出 `WINDOWS_STATIC_OK`。
- **立项真实切片运行**：
  - 远端 `main` 基线实测（Run `49796758074` @ `d367f13cc9420c9fcf1c36cb53acc46ccfc867a9`，证据 `evidence/d1/main-ci-49796758074-jobs.json`）：`check (windows-latest)` `success`（实测 `208s`，覆盖现有 64/64 Windows 宿主测试与 2 次 `WINDOWS_DEMO_SMOKE_PASS`），`check (ubuntu-latest)` `success`（实测 `153s`，覆盖 `WINDOWS_STATIC_OK`），`check (macos-latest)` `success`（实测 `215s`）。
  - 本机基线切片如实记录：`evidence/d0/baseline-ci.log`（`65s`）在 `scripts/test-native-hosts.sh` 第 6b 步因 macOS 27.2.1 既有基线风险 `R-01`（`prism_demo_app` `menu_live=1`）中止，本机尚未到达第 7 步 `WINDOWS_STATIC_OK`；因此 `M-01` 期间 `WINDOWS_STATIC_OK` 改由草稿 PR 的 `ubuntu-latest` CI 实测，本机端到端全通归入 `M-02` 退休风险 `R-01` 后。
  - 新增 3 项审计回归测试尚未编写（通过 `0` / 失败 `3` / 未知 `0`，Windows 运行时编译与实测风险列为 `R-02`）。

### 契约 C-02（对应核心目标 2：`P1-3` RC 跨文件门禁与 CI 接入、`P1-4` C11 4K 边界对称、`P2-1` macOS 侧键映射对称）

- **探索边界**：
  - 适用条件：`scripts/check-rc-cleanup.sh`、`scripts/ci.sh`、`scripts/verify-clean-clone.sh`、`platforms/shared/test_c11_roundtrip.c`、`platforms/macos/prism_macos_host.m`、`platforms/macos/test_macos_host.m`（及 `R-01` 涉及的 `platforms/macos/prism_macos_menu.m`）。
  - 应有结果：`scripts/check-rc-cleanup.sh --self-test` 全部负向夹具必失败（退出非零）、跨文件正向夹具必通过且无临时文件残留；`scripts/check-rc-cleanup.sh` 在全仓 `src/` 通过（`violations=0 unknown=0`）并由 `scripts/ci.sh` 与 `scripts/verify-clean-clone.sh` 自动执行；`test_c11_roundtrip` 250 轮压测执行 `blink_4k_samples == 7`（覆盖 `r=0,24,49,99,149,199,249`）且 RSS 稳态全绿；`test_macos_host` 通过真实 `NSEvent` `buttonNumber == 3`（`BACK`）与 `4`（`FORWARD`）及非 3/4（`MIDDLE`）投递断言。
  - 结束依据：本机 `bash scripts/check-rc-cleanup.sh --self-test`、`bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`bash scripts/verify-clean-clone.sh` 全部退出 0，且三平台 CI 日志均含 `RC_CLEANUP_PASS`、`blink_4k_samples` 7 次采样通过、`MACOS_HOST_PASS` 与 `MACOS_DEMO_SMOKE_PASS`。
- **人口的权威来源**：全仓 `src/` 全部非测试 `.mbt` 文件（基线 38 文件、25 审计结构体、2 闭包枚举）；`test_c11_roundtrip.c` 全部 33 项测试；`test_macos_host.m` 全部 59+ 项测试与 `prism_demo_app` 双烟测。
- **信任基**：Node.js 运行时、MoonBit 1.0 工具链、Apple Clang + AppKit/CoreGraphics/Metal 及既有门禁脚本。
- **未知即失败**：`check-rc-cleanup.sh` 输出任何 `unknown > 0` 或 `violations > 0`、`--self-test` 任一负例未拒绝、任何测试跳过或资源计数非零均判失败。
- **残余容忍**：`0`（抄自 Task「价值判断」）。
- **资格化方式**：A 类契约——`--self-test` 自带正/负向夹具证明判别力；`test_c11_roundtrip` 与 `test_macos_host` 在本机与三平台 CI 全量运行并输出全量通过标记。
- **立项真实切片运行**：
  - 已于 `evidence/d0/` 实测：`check-rc-cleanup.sh` 通过（`files=38 audited_structs=25 closure_enums=2 violations=0 unknown=0`，耗时 `<1s`），跨文件 `register_*_cleanup` 探针 `evidence/d0/rc-crossfile-probe.log` 检出 1 个已知缺口（Case 1 误报 `rc=1`），`--self-test` 与 CI 接入尚未实现；`test_c11_roundtrip` 基线 `33/33` 通过（`blink_4k_samples=5`，尚缺 `r=24,249`）；`test_macos_host` 基线 `59/59` 通过（尚缺侧键 `3/4` 测试）；`prism_demo_app` 本机基线存在 `menu_live=1`（见 `R-01`）。实测本地 `ci.sh` 单位耗时约 `50–65s`。

### 契约 C-03（对应核心目标 3：三平台 CI 全绿合入 `main` 与干净克隆终验）

- **探索边界**：
  - 适用条件：合并最新 `origin/main` 后的分支 `prism-v2-hotfix` → PR 合入 `main` → `origin/main` 独立干净克隆。
  - 应有结果：`bash scripts/check-docs.sh` 零错误（0 坏链、0 机器私有绝对路径、0 门面泄漏）；`gh pr checks prism-v2-hotfix --watch` 显示 `check (ubuntu-latest)`、`check (macos-latest)`、`check (windows-latest)` 全部 `pass`；`gh pr merge prism-v2-hotfix --merge` 成功合入 `main`（保留分支）；验收者在 `origin/main` 独立干净克隆上运行 `ensure-deps.sh`、`check-rc-cleanup.sh --self-test`、`check-docs.sh`、`ci.sh` 与 `verify-clean-clone.sh` 全部零警告通过，且 `.deps/{delta,layout,locus}` 零污染。
  - 结束依据：上述全部命令退出 0 且 `git merge-base --is-ancestor prism-v2-hotfix origin/main` 成立。
- **人口的权威来源**：GitHub Actions `.github/workflows/ci.yml` 全部 3 个矩阵平台 + 仓库全部 11 个 MoonBit 包与全部原生宿主套件 + `scripts/verify-clean-clone.sh` 全 6 阶段。
- **信任基**：GitHub Actions 官方 runner、Git 历史完整性与项目既有门禁脚本。
- **未知即失败**：任一平台 CI 非 `success`、任一脚本退出非零或 `.deps/*` 出现脏状态均判失败。
- **残余容忍**：`0`（抄自 Task「价值判断」）。
- **资格化方式**：A 类契约——直接运行仓库标准门禁命令与 GitHub Actions PR checks。
- **立项真实切片运行**：
  - 已于 `evidence/d0/check-docs.log`（`<1s`，`DOCS_CHECK_PASS`）与 `evidence/d0/baseline-ci.log`（`65s`）实测本地基线；远端三平台 CI 单轮实测耗时参考 `docs/onscreen-vsync-interactive-shell/retro.md`（约 `5–8m`）。

## 6. 圈计划

| 里程碑 | 前置 | 覆盖要求 | 退休风险 | 进度量 | 估算圈数与依据 | 初始步划分 |
|---|---|---|---|---|---|---|
| **M-01**：Windows `P0-1` 多击、`P1-1` 首帧 HiDPI、`P1-2` CSS 圆角统一 + 草稿 PR `windows-latest` CI 实测（竖切片） | 无 | `R-01`, `R-02`, `R-03` | `R-02` | `open-audit-items(down)`：从 `6` 降至 `3` | 1 圈（工作者 1 步实现 + 草稿 PR 等 `windows-latest`/`ubuntu-latest` CI 约 `12–18m`，验收者 1 圈约 `5–8m`） | `M-01.1`：实现 `platforms/windows/prism_windows_host.cpp` 全部 3 项修复与 `platforms/windows/test_windows_host.cpp` 新增真实 `SendMessageW` 多击/HiDPI/胶囊盒像素测试（不修改 `scripts/test-native-hosts.sh`）→ 检查点提交并推送 `origin prism-v2-hotfix` → 开草稿 PR 验证 `windows-latest` 与 `ubuntu-latest` CI 全绿 |
| **M-02**：`P1-3` RC 跨文件门禁与 CI 接入、`P1-4` C11 4K 采样对称、`P2-1` macOS 侧键映射对称 + `R-01` 修复 | `M-01` | `R-04`, `R-05` | `R-01`, `R-03` | `open-audit-items(down)`：从 `3` 降至 `0` | 1 圈（工作者 1 步实现 + 本机全门禁 & 草稿 PR 三平台 CI 约 `15–20m`，验收者 1 圈约 `6–10m`） | `M-02.1`：升级 `scripts/check-rc-cleanup.sh`（跨文件 helper + `--self-test`）并接入 `scripts/ci.sh`/`verify-clean-clone.sh`；更新 `test_c11_roundtrip.c` 4K 边界（7 次采样）；实现 `prism_macos_host.m` 侧键 `3/4` 映射与 `test_macos_host.m` 回归；排查并闭合 `R-01`（本机 `prism_demo_app` `menu_live=1`）→ 本地 `ci.sh`/`check-docs.sh`/`verify-clean-clone.sh` 全绿并推分支确认草稿 PR 三平台 CI 全绿 |
| **M-03**：合入 `main` 与 `origin/main` 干净克隆终验 | `M-02` | `R-06` | 无 | `open-merge-gates(down)`：从 `1` 降至 `0` | 1 圈（工作者 1 步合入 `origin/main` + 转正 PR + 三平台 CI 全绿 + `gh pr merge --merge` 约 `8–12m`，验收者 1 圈 `origin/main` 干净克隆终验约 `5–8m`） | `M-03.1`：合并最新 `origin/main`（`git merge --no-edit origin/main`，不用 rebase）→ 运行全套本地门禁 → 推送分支、PR 转正、等待 `ubuntu-latest`/`macos-latest`/`windows-latest` 三平台全绿 → `gh pr merge prism-v2-hotfix --merge`（不删分支）→ 验收者在 `origin/main` 干净克隆独立终验 |

### 里程碑验收命令与量反映不了的完成条件

- **M-01 验收命令与完成条件**：
  - 本机执行 `bash scripts/check-docs.sh` 零错误（0 坏链、0 机器私有绝对路径）；
  - 草稿 PR 上 GitHub Actions `check (ubuntu-latest)` 绿色通过且日志明确产出既有 `WINDOWS_STATIC_OK`（不因 `M-02` 待修的本机 macOS 27.2.1 风险 `R-01` 阻塞 `M-01`）；
  - 草稿 PR 上 GitHub Actions `check (windows-latest)` 绿色通过，且 CI 日志中明确出现无桩真实 `SendMessageW` 双击选词/三击选行、自动 DPI 解析与胶囊盒逐像素回读测试 `[ok]`、`WINDOWS_HOST_PASS`、`ENDURANCE_200_WINDOWS_PASS` 及 2 次 `WINDOWS_DEMO_SMOKE_PASS`；
  - `.deps/*` 零污染，严格限定改动面于 `platforms/windows/`（严禁修改 `scripts/test-native-hosts.sh` 等未授权文件）。
- **M-02 验收命令与完成条件**：
  - `bash scripts/check-rc-cleanup.sh --self-test` 通过且不残留临时目录；
  - 本机执行 `bash scripts/check-docs.sh`、`bash scripts/ci.sh`（退休风险 `R-01` 后本机端到端通过第 6b 步 `MACOS_DEMO_SMOKE_PASS` `menu_live=0` 并到达第 7 步产出 `WINDOWS_STATIC_OK`）、`bash scripts/verify-clean-clone.sh` 全部零警告退出 0（含 `RC_CLEANUP_PASS`、`blink_4k_samples == 7`、macOS 侧键 `3/4` 回归）；
  - 草稿 PR 上 `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台 CI 全部绿色通过；
  - 变更严格遵守无机器私有绝对路径与 `.deps/*` 零污染规则。
- **M-03 验收命令与完成条件**：
  - PR 已以 `gh pr merge prism-v2-hotfix --merge`（未删分支）合入 `main` 且合并前最后提交三平台 CI 100% 绿；
  - 验收者在 `origin/main` 独立干净克隆（经 `DELTA_DIR=... LAYOUT_DIR=... LOCUS_DIR=... bash scripts/ensure-deps.sh`）执行 `bash scripts/check-rc-cleanup.sh --self-test`、`bash scripts/check-docs.sh`、`bash scripts/ci.sh`、`bash scripts/verify-clean-clone.sh` 全部零警告通过。

## 7. 估算与硬预算

- **预计总圈数 `C = 4`**（3 个里程碑各 1 圈 + 1 圈跨平台 Windows CI / `R-01` 缓冲余量）。
- **单位成本依据**：
  - 本机门禁实测：`check-docs.sh` `<1s`，`check-rc-cleanup.sh` `<1s`，完整 `scripts/ci.sh` `50–65s`（`evidence/d0/`）。
  - 远端三平台 CI 实测基线（Run `49796758074`，`evidence/d1/main-ci-49796758074-jobs.json`）：`ubuntu-latest` `153s`、`windows-latest` `208s`、`macos-latest` `215s`。
  - 跨平台工作/验收单位成本参考同仓库刚完成任务 `docs/onscreen-vsync-interactive-shell/retro.md` 实测值：每步工作者约 `12–20m`（含 GitHub Actions 三平台等待约 `4–6m`），每圈验收约 `5–8m`，复评频率 `0`。
- **硬预算**：付费验证上限 `0 美元`（来自 Task「价值判断」），当前已用量 `0 美元`。无其他用户给定硬时间/硬圈数限额。
