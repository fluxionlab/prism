# 验收记录：desktop-window-spine

## 未闭合缺陷

无。

- 里程碑 `M-01`（编号要求 1、2、3；核心目标 1）：`cycle 2` 验收通过并标为 **`已完成`**（提交 `798cb0a11a332cf9dfcada2e5cf5bfc3505d59bb`），本圈三后端复验零退化。
- 里程碑 `M-02`（编号要求 4、5、6 及部分 8；核心目标 2 与核心目标 3 macOS 侧）：`cycle 4` 验收通过并标为 **`已完成`**（提交 `226e213fae4563ca9630d78d0a8ae91c3027dc70`），本圈本地与远端复验零退化。
- 里程碑 `M-03`（编号要求 7、8；核心目标 3 Windows 侧与三平台 CI 闭环）：`cycle 5` 在提交 `0cb3ab853469081f7f0c8281e45de7ecb2803d42` 的干净克隆与远端三平台 GitHub Actions Run `49353862043` 上完整独立复验通过并标为 **`已完成`**（`milestones: 3/3`），风险 `R-03` 与 `R-04` 退休（`risks: 4/4`），进度 `未达成的编号要求项(down): 8, 7, 5, 3, 2, 0`，最终核验全部通过，任务状态置为 **`已完成`**。

## 根因与范围

当前无未闭合缺陷卡片，0 项实现缺陷与 0 项验证缺口。`cycle 5` 对最新提交 `0cb3ab853469081f7f0c8281e45de7ecb2803d42`（与 `origin/main` 一致）执行的 `M-03` 完整验收与全任务最终核验结果如下：

- **干净克隆本机全量 CI 与负向门禁复验（`docs/desktop-window-spine/evidence/cycle-5/verify_ci.log`）**：
  - 在 `_build/verify-cycle-5` 干净克隆上显式执行 `DELTA_DIR=/Users/draco/Work/fluxionlab/delta LAYOUT_DIR=/Users/draco/Work/fluxionlab/layout/main LOCUS_DIR=/Users/draco/Work/fluxionlab/locus/main bash scripts/ensure-deps.sh`，单次运行 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` 全 7 步零警告通过（`CI_EXIT_CODE=0`）：格式化与 `.mbti` 零漂移、`native 28/28`、`js 26/26`、`wasm-gc 26/26`、`test-native-host-gate.sh` 通过、单归档 `moonbit_init == 1`、`-std=c11 -Wall -Wextra -Werror` C11 往返全 8 组通过（`C11_ROUNDTRIP_PASS tests=8 moonbit_init=1 bytes_rc=29/29 active_sessions=0`）、C++17 头文件检查通过、`-fobjc-arc -Wall -Wextra -Werror` macOS 离屏原生宿主全 8 组通过（`MACOS_HOST_PASS tests=8 moonbit_init=1 bytes_rc=24/24 active_sessions=0`）、Windows 源码与 `N-03` 静态协议边界检查通过（`WINDOWS_STATIC_OK`）且 `.deps/{delta,layout,locus}` 零污染；
  - 负向门禁 `PRISM_WINDOWS=required bash scripts/test-native-hosts.sh` 在 macOS 上精确返回退出码 `1`（`NEG_WINDOWS_EXIT_CODE=1`）。
- **远端三平台 GitHub Actions CI 独立核验（`docs/desktop-window-spine/evidence/cycle-5/verify_remote_ci.log`、`verify_remote_job_{151882194439,151882195848,151882195853}.log`）**：
  - 独立查询 `gh run list --branch main --commit 0cb3ab853469081f7f0c8281e45de7ecb2803d42`、`gh run view 49353862043` 与 `gh run watch 49353862043 --exit-status`（`WATCH_RC=0`），并逐行核查三平台原始作业日志：
    1. `check (ubuntu-latest)`（Job `151882194439`）：`success`；`native 28/28`、`js 26/26`、`wasm-gc 26/26`、`moonbit_init == 1`、`C11_ROUNDTRIP_PASS tests=8 moonbit_init=1 bytes_rc=29/29 active_sessions=0`、`WINDOWS_STATIC_OK`、`==> All prism CI gates passed.`。
    2. `check (macos-latest)`（Job `151882195848`）：`success`；`native 28/28`、`js 26/26`、`wasm-gc 26/26`、`moonbit_init == 1`、`C11_ROUNDTRIP_PASS tests=8`、`MACOS_HOST_PASS tests=8 moonbit_init=1 bytes_rc=24/24 active_sessions=0`（覆盖 `MTLTexture` 与 `CGBitmapContext` 回退）、`WINDOWS_STATIC_OK`、`==> All prism CI gates passed.`。
    3. `check (windows-latest)`（Job `151882195853`）：`success`；`native 28/28`、`js 26/26`、`wasm-gc 26/26`，`dumpbin.exe` 确认 COFF 归档 `moonbit_init == 1` 且 CRT 匹配 `-MT`，MSVC `cl.exe`（`-std:c11 -MT -W4 -WX -fp:precise` 与 `-std:c++17 -MT -W4 -WX -DUNICODE -D_UNICODE -fp:precise`）零警告编译链接真实 `spine_native.lib`，运行全部 8 组离屏像素回读与 COM 生命周期测试全部通过：`AUTO/D3D11_HW`（`dw_alloc=4, dw_rel=4, dw_live=0, label_px=160`）、`D3D11_WARP` 强制回退（`dw_live=0, label_px=160`）、`toggle_banner_root` 2x HiDPI 直接无下一帧销毁（`dw_live=0, banner_px=2175`）、`"A\0😀"` 彩色 Emoji（`non_white_px=271, emoji_chromatic_px=162, dw_live=0`）、重叠双脏矩形预置背景防 `Clear()` 误擦且零重复混合（`r1=(255,127,127) overlap=(255,127,127) bbox_outside=(0,128,128)`）、`1000x720@2x -> 600x450@1.5x` 动态缩放（`dw_live=0`）、DirectWrite `TTTT`/`LLLL` 正立性与同句柄动态变色/多行 `max_lines=2`/空串（`red_px=737, dw_live=0`）、`HostEvent::Close` 立即清零与越界拒绝（`dw_live_after_close=0, clean=1`），输出 `WINDOWS_HOST_PASS tests=8 moonbit_init=1 bytes_rc=26/26 active_sessions=0`、`==> All prism CI gates passed.`。
- **独立对抗代码与边界审查（`docs/desktop-window-spine/evidence/cycle-5/verify_final_audit.log`）**：
  - 逐行审计 `platforms/windows/{prism_windows_text,prism_windows_host}.{h,cpp}`、`test_windows_host.cpp`、`scripts/test-native-hosts.sh` 与 `.github/workflows/ci.yml`：确认 Win32 `HWND`/`WndProc` 生命周期安全（销毁前清空 `GWLP_USERDATA`）、`D2D1::Matrix3x2F::SetProduct(local, prev_mat)` 行向量复合顺序正确、`rasterize_commit_to_backing` 严格使用 `ID2D1GeometryGroup(D2D1_FILL_MODE_WINDING)` + `PushLayer` + `FillGeometry`（含半透明背景 `D2D1_PRIMITIVE_BLEND_COPY`）且零调用 `Clear()`（负向注入变异实测 `N-03` 静态检测器可靠捕获）；`src/` 同构包零 `extern "C"`、`src/spine_native/` 零 OS 头文件且跨 FFI 参数全显式 `#borrow`、`nm` 确认归档仅 1 个 `_moonbit_init`；`.github/workflows/ci.yml` 相对基线 `8a425bc` 仅增加 Windows MoonBit 安装器 3 次重试保护，未修改任何上游固定 SHA、工具链版本或矩阵门禁；移除不支持的 MSVC `-d2UndefIntOverflow` 属 `R-04` 预设调优分支且保持 `-W4 -WX -fp:precise` 零警告；`.deps/{delta,layout,locus}` 严格只读零污染。

## 下一步要达成的结果

无。全部里程碑（`M-01..M-03`）、全部核心目标（1–3）、全部编号要求（1–8）、全部验收契约（`C-1..C-3`）与全部风险（`R-01..R-04`）均已独立核验通过，任务状态已置为 **`已完成`**；由主 agent 在 `retro.md` 补充任务终态总结、提交并推送 `docs/desktop-window-spine/` 终态记录后按队列接力条款启动下一会话。

## 门禁

- **已全部通过（最终核验归档基线提交 `0cb3ab853469081f7f0c8281e45de7ecb2803d42`）**：
  - 本机干净克隆：`PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh`（全 7 步零警告通过，含 `WINDOWS_STATIC_OK`、`test-native-host-gate.sh` 与 `.deps/*` 零污染）
  - 本机负向门禁：`PRISM_WINDOWS=required bash scripts/test-native-hosts.sh`（macOS 上精确退出 `1`）
  - 远端三平台 CI（GitHub Actions Run `49353862043`）：`ubuntu-latest`、`macos-latest`、`windows-latest` 全部 `success`（`gh run watch 49353862043 --exit-status` 退出 `0`）

## 工作者提案

（任务已完成，无待审提案。）
