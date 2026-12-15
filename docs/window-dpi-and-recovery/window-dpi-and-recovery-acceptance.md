# 验收记录：window-dpi-and-recovery

> `cycle 4` 独立验收已**完成**对 `M-03`（检查点 `001d985` / `181235ea51866b4e0a24b035318a9ff975b605d5`，PR `#1` 合并提交 `b111ab93ecb82dd117c2c6da226aaf3c62608f2a`）及全任务的最终核验：**`M-03` 标为 `已完成`**（`milestones: 3/3`），**`R-03` 标为 `已退休`**（`risks: 3/3`），进度量 `未达成的编号要求项(down)` 归 **`0`**（`8, 5, 4, 3, 0`），`cycle` 推进至 `4/6`，全任务状态推进至 **`已完成`**。

## 未闭合缺陷

无（`M-01`、`M-02`、`M-03` 全部干净克隆复验、对抗审查与三平台 CI 实测均零阻塞缺陷闭合；全任务 0 遗留缺陷）。

## 根因与范围

无（本里程碑 `M-03` 及全任务无未闭合实现缺陷卡片；`M-03.1` 期间工作者于首轮远端 Windows CI 检出的 `platforms/shared/test_c11_roundtrip.c` 块作用域 `extern` 引发 MSVC `C4210` 已在提交 `181235e` 移至文件作用域修复，经独立验收普查 `platforms/shared/` 与 `src/spine_native/` 零残余块作用域 `extern` 且 `-std=c11 -Wall -Wextra -Werror -Wpedantic` 零警告通过）。

## 下一步要达成的结果

- **终态核验已全部达成（无后续实现步）**：
  1. **全部核心目标与编号要求（1..8）核验通过**：
     - 核心目标 1 / 编号要求 1、4、5、6：单 UI 线程共享 `@delta.Runtime` 多窗口 64 位代数句柄隔离、ABA 旧代数拒收（`PRISM_ERR_STALE_WINDOW`）、单窗即时清零与末窗 `runtime_clean == 1` 在同构三后端（`native 36/36`、`js 33/33`、`wasm-gc 33/33`）、C11 往返（`tests=15`、`bytes_rc=59/59`）、macOS（`tests=16`、`bytes_rc=99/99`）与 Windows（`tests=16`、`bytes_rc=101/101`）全部实测通过；
     - 核心目标 2 / 编号要求 2、5、6：实时缩放（macOS `NSWindowDelegate` + `setFrameSize:` / Windows `WM_ENTERSIZEMOVE`/`WM_SIZING`/`WM_SIZE`/`WM_EXITSIZEMOVE`）零黑边、DPI 热切换（`1.0x → 2.0x → 1.25x`，macOS `windowDidChangeBackingProperties:` / Windows Per-Monitor DPI v2 + `WM_DPICHANGED`）显式 `invalidate_text_measurement`、`50.5px` 相邻盒各缩放比离屏像素回读 `seam_pixels == 0`、稳态立即回归局部微脏区且非脏区逐字节不变；
     - 核心目标 3 / 编号要求 3、4、5、6：四方 `ShapedTextId` 独立引用账本、严格显式 `ack_frame`/`reject_frame` 与核心目标 3 全部 6 类故障/生命周期场景（双节点共享分帧删除、同帧 `A → B → A`、`set_user_tag` 零重测量换绑、拒帧后继续点击自动全视口重同步、macOS 表面失效 / Windows `DXGI_ERROR_DEVICE_REMOVED` + 线协议 `HostEvent::SurfaceLost` 重建与冷渲染 `787500` 字节 `memcmp == 0`、在途 GPU 未完成提前关窗延迟 `CFRelease`/`IUnknown::Release` 归零 `ct_live == 0`/`dw_live == 0` 且 `dw_nonzero_final_release_count == 0`）全平台实测通过；
     - 编号要求 7、8：`git diff --name-only 60ddbe4..origin/main` 全 35 个文件严格在允许范围内，根包 `src/pkg.generated.mbti` 零变更，`.deps/{delta,layout,locus}` 均 `0 dirty`，PR `#1` 在三平台矩阵全绿（Run `49509584707`）后经 `--merge` 合入 `origin/main`（`b111ab9`），合入后 `main` push CI（Run `49509993059`）三平台再次全绿，且在 `origin/main`（`b111ab9`）干净克隆上独立复验全 7 步门禁与负向门禁全部通过。
  2. **全部里程碑与风险终态**：`M-01`、`M-02`、`M-03` 全部 `已完成`（`3/3`）；`R-01`、`R-02`、`R-03` 全部 `已退休`（`3/3`）。
  3. **主 agent 终态动作**：按任务协议补充 `retro.md` 终态总结、向用户报告、提交并同步 `docs/window-dpi-and-recovery/` 终态记录至 `origin/main`，并执行队列接力条款。

## 门禁

- **当前应红**：无（任务已达终态 `已完成`）。
- **已验证全绿的最终门禁**：
  - `origin/main`（`b111ab93ecb82dd117c2c6da226aaf3c62608f2a`）干净克隆：`PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` 全 7 步退出码 `0`（`native 36/36`、`js 33/33`、`wasm-gc 33/33`、`moonbit_init == 1`、`C11_ROUNDTRIP_PASS tests=15 bytes_rc=59/59`、`MACOS_HOST_PASS tests=16 bytes_rc=99/99`、`WINDOWS_STATIC_OK`、`.deps/*` 均 `0 dirty`）；
  - 本机门禁自测与负向验证：`bash scripts/test-native-host-gate.sh` 通过，`PRISM_WINDOWS=required bash scripts/test-native-hosts.sh` 在 macOS 返回退出码 `1`，非 Windows 静态边界检查器 3 组负向变异测试（注入 `Clear()`、注入 `prism_bridge_set_host_vtable`、移除 `WM_DPICHANGED`）均以退出码 `1` 拒绝；
  - 远端 GitHub Actions 三平台矩阵：PR `#1`（Run `49509584707`）与 `origin/main` `b111ab9`（Run `49509993059`）之 `ubuntu-latest`、`macos-latest`、`windows-latest` 全部 `success`，其中 `windows-latest` COFF `moonbit_init == 1`、`C11_ROUNDTRIP_PASS tests=15`、`WINDOWS_HOST_PASS tests=16 bytes_rc=101/101 active_sessions=0 active_windows=0 runtime_clean=1`。
- **不得退化**：上述全量三后端、C11、macOS、Windows 宿主及 `.deps/*` 零污染门禁。

## 工作者提案

（任务已由 `cycle 4` 独立验收裁定为 **`已完成`**，无待审工作者提案。）
