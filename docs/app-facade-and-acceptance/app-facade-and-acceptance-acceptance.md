# 验收记录：`app-facade-and-acceptance`（Q-08）

## 未闭合缺陷

无（`M-01` 全部阻塞缺陷已闭合；当前进入 `M-02`）。

> 已闭合历史参考（`M-01`）：`DEF-01`（`跨边界丢字段 · src/app`，`DesktopApp::open_window` 与 `open_custom` 创建窗口前未透传 `platform` 导致 `Windows` 挂载期读到 `MacOS` 且首帧 `MenuPatch` 编码为 `MODIFIER_META`）已于提交 `1a9809eef6b5fcf64d6c28aba4ba172904e39f3f` 完成全同类结构性修复并通过三后端先红后绿回归验收。

## 根因与范围

- **Cycle 2 独立干净克隆核验摘要（提交 `1a9809eef6b5fcf64d6c28aba4ba172904e39f3f`，克隆于 `_build/verify-cycle-2`，验收后已清理）**：
  1. **DEF-01 闭合与同类普查核验**：
     - 核查 `src/app/` 全部同构窗口创建入口（`AppSession::{new_with_runtime,new,new_by_kind}`、`DesktopRuntime::{create_window,create_window_by_kind}`、`MultiWindowVirtualHost::{open_window,open_window_by_kind}`、`VirtualHost::{new,new_by_kind}`、`DesktopApp::{open_window,open_custom}`）：均已增加向后兼容可选参数 `platform? : @focus.PlatformKind`（默认 `MacOS`）并在 `root(ctx)` 挂载及 Frame 0 渲染提交前传给 `FocusManager::new(rt, platform~)`，无延迟 `set_window_platform` 残留。
     - 先红证据（`evidence/cycle-2/def01_red_before_fix.txt`）精确复现目标断言失败 `Some(MacOS) != Some(Windows)`；干净克隆 `1a9809e` 三后端单测全部通过（Native `169/169`、JS `166/166`、Wasm-GC `166/166`，较 Cycle 1 净增 `2` 个 `DEF-01` 回归用例，覆盖 `MacOS`/`Windows` × `open_window`/`open_custom` × 默认继承/显式 `WindowConfig` 覆盖及 `VirtualHost`/`MultiWindowVirtualHost` 直传，校验挂载期平台、首帧 `MenuPatch`/`MenuUpdateWire` 修饰键、主快捷键匹配、错误平台修饰键拒绝与严格清理）。
  2. **M-01 全部门禁与契约复验（`R1` 达成，`R-03`、`R-04` 正式退休）**：
     - `bash scripts/update-mbti.sh && git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti'` 零漂移通过；
     - `src/pkg.generated.mbti` 仅暴露 `pub fn version() -> String`，`src/moon.pkg` 仅在 `for "test"` 段导入同构包（含 `fluxionlab/prism/app`，零 native 导入，`R-04` 退休）；
     - `src/app/pkg.generated.mbti` 检出 `0` 个泄漏的 `ViewCtx::on_*` 内部测试钩子、`0` 个 wire 字节偏移常量，具备完整正交门面与跨子系统构建器；
     - 全量 `bash scripts/ci.sh` 在干净克隆上零警告全绿（耗时 `21.6s`：Native `169/169`、JS `166/166`、Wasm-GC `166/166`、C11 `tests=28` `bytes_rc=185/185` `runtime_clean=1` `a11y_live=0` `menu_live=0`、macOS `tests=32` `bytes_rc=363/363` `menu_live=0` `a11y_live=0` `ct_live=0` `runtime_clean=1`、`WINDOWS_STATIC_OK`、三上游 `.deps/{delta,layout,locus}` 均 `dirty=0`）；
     - Release 归档 `_build/native/release/build/fluxionlab/prism/spine_native/spine_native.a` 独立 `nm -g` 核对：`moonbit_init = 1` 且 `29/29` 个 `#export_name` 符号齐全（含 `prism_window_create_app`）；
     - 独立编译运行 200 轮交替 `APP_KIND_WORKSPACE` / `prism_bridge_window_create_app` C11 RSS 探针实测：`r0=2.58MB`, `r25=16.48MB`, `r200=16.48MB`, `drift=0.00MB`, `slope=0.00KB/r`, `alloc=13400/rel=13400`, `live=0`, `bytes_rc=0/0`（零回归，`R-03` 退休）。
  3. **结论**：`M-01` 验收通过并标为 `已完成`（`milestones: 1/3`、`risks: 4/6`、进度量 `未达成的编号要求项(down): 5`），推进至 `M-02.1`。

## 下一步要达成的结果

- **目标里程碑与步**：`M-02`（四层 200+ 轮全栈长稳压力回归与三平台 CI 实测）— 步 **`M-02.1`**（退休风险 `R-05`，达成 `R2` 及 `R6` 预验）。
- **必须成立的不变量与完成条件**：
  1. **四层均覆盖不少于 `200` 轮完整 8 阶段全栈闭环（无需物理外设，100% 自动执行）**：
     - 覆盖全部 4 层：同构 `VirtualHost` / `MultiWindowVirtualHost`（`src/app/endurance_stress_test.mbt`，在 `native`、`js`、`wasm-gc` 三后端全部执行）、C11 ABI 往返（`platforms/shared/test_c11_roundtrip.c`，在 macOS 与 `ubuntu-latest` 执行）、macOS 原生宿主（`platforms/macos/test_macos_host.m`，本机与 `macos-latest` 执行）、Windows 原生宿主（`platforms/windows/test_windows_host.cpp`，`windows-latest` 执行）。
     - 每轮完整串联 8 阶段：① 多窗口并发创建（含 100,000 行 `APP_KIND_WORKSPACE` 与伴随辅助窗口）；② 100,000 行虚拟表格滚动与同 key 重排（断言 `table_mounted_count` 受视口与预取上界严格约束、Pinned 行作用域不重建）；③ Live Resize 与 DPI 热切换（`1.0x ↔ 2.0x ↔ 1.25x`）以及 4K（`3840x2160`）光标闪烁微脏区采样断言（`damage_area < 1000.0 px²`、`text_measure_calls == 0`）；④ 中文 IME 组合输入（Marked Text → Commit）+ 剪贴板复制粘贴 + 平台主快捷键撤销（`Cmd/Ctrl+Z`）；⑤ 右键上下文菜单浮层与模态 `FocusTrap` 开闭；⑥ 无障碍子树/焦点/值查询与辅助动作 + 原生菜单命令（含启用/禁用切换与执行）+ 外部文件/文本拖放（含 Unicode 路径与代理对）；⑦ 拒帧恢复（`reject_frame` 后重渲染确认恢复正常）；⑧ 无下一帧直接关窗销毁。
  2. **5 类分层增量指标输出与硬门槛断言**：
     - 四层均打印并断言：布局缓存命中率（`> 0`）、场景矩阵重算节点数（有界）、4K `3840x2160` 光标闪烁微脏区面积（`< 1000.0 px²` 且 `text_measure_calls == 0`）、协议提交字节数、原生塑形分配/释放严格相等（`alloc == release`、`live == 0`、`violations == 0`）。
  3. **零泄漏与 OS 级常驻内存稳态硬门槛**：
     - 每轮关窗后与 200 轮结束后：全部 MoonBit 诊断报告 `is_clean()` / `is_strictly_clean()`（`active_windows == 0`、`runtime_clean == 1`）；
     - 全部原生账本严格归零：C11（`bytes_rc` 平衡、`text_pool_live == 0`、`a11y_live == 0`、`menu_live == 0`）、macOS（`CFGetRetainCount` 释放前零异常 `ct_retain_anomalies == 0`、`ct_live == 0`、`a11y_live == 0`、`menu_live == 0`；注意 `-fobjc-arc` 下每轮循环须避免主线程自动释放池积压，参见评审账本 `N-03`）、Windows（`dw_live == 0`、`dw_nonzero_final_release_count == 0`、`uia_live == 0`、`hmenu_live == 0`、`haccel_live == 0`、`drop_target_live == 0`）；
     - OS 级真实进程内存采样非零且 `25..200` 轮稳态区间无单调线性增长泄漏：
       - C11（macOS `mach_task_basic_info.resident_size`、Linux `/proc/self/status` `VmRSS` 或 `/proc/self/statm`，且严格遵守 `platforms/shared/` 禁止 `#include <windows.h>` 门禁，参见评审账本 `N-02`）：`drift_25_200 < 32 MB` 且 `slope < 64 KB/round`；
       - macOS（`mach_task_basic_info.resident_size`）：`drift_25_200 < 48 MB` 且 `slope < 128 KB/round`；
       - Windows（`GetProcessMemoryInfo` `PrivateUsage` / `WorkingSetSize`，`scripts/test-native-hosts.sh` 链接 `psapi.lib`）：`drift_25_200 < 48 MB` 且 `slope < 128 KB/round`。
  4. **门禁与三平台远端 CI 实测闭环**：
     - `scripts/test-native-hosts.sh` 的非 Windows 静态门禁新增对 Windows 200 轮压力入口与 `GetProcessMemoryInfo` 的校验，运行期断言各原生压力测试输出达标；
     - `moon fmt ./src README.mbt.md`、`bash scripts/update-mbti.sh` 零漂移、本机 `bash scripts/ci.sh` 零警告全绿且三后端（含 `js`/`wasm-gc`）耗时可控（不得缩水任何平台或子系统的 `>= 200` 轮覆盖）；
     - 提交检查点并 `git push origin main`，按 `HEAD_SHA=$(git rev-parse HEAD)` 轮询获取对应 `RUN_ID` 并运行 `gh run watch "$RUN_ID" --exit-status`，确认 `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台作业 100% 绿色通过且日志实证包含满 `200` 轮指标与零泄漏输出（若任一平台报错则当步用 `gh run view "$RUN_ID" --log-failed` 修复重推至全绿），将实测日志归档至 `evidence/cycle-3/` 后标 `M-02` 为 `待审`。
- **输入范围与判定标准**：4 层 × `>= 200` 轮完整 8 阶段全栈循环 × 3 个 CI OS 平台（`ubuntu-latest`、`macos-latest`、`windows-latest`）× 3 个 MoonBit 后端（`native`、`js`、`wasm-gc`），全部退出码 `0` 且无任何资源或内存门槛违规。
- **下一圈可二元判定的预期**：
  1. 同构 `src/app/endurance_stress_test.mbt` 在 `native`/`js`/`wasm-gc` 三后端全部完成 `>= 200` 轮 8 阶段闭环并通过全量 `bash scripts/ci.sh`（含本机 C11 与 macOS `>= 200` 轮压测、`ct_retain_anomalies == 0` 与 RSS 稳态门槛，零警告、`.mbti` 零漂移、三上游零污染）。
  2. 推送至 `origin main` 的最终 `M-02` 代码提交在 GitHub Actions 上经 `gh run view "$RUN_ID"` 核实 `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台全部 `conclusion == "success"`，且三平台原始日志中明确包含满 `>= 200` 轮实测分层指标、全部原生资源账本 `== 0` 及 OS 级 RSS/PrivateUsage 稳态达标数据。
  3. 预计投入：`25–40m`（含四层 200 轮压测实现、本机验证与三平台远端 CI 排队/排障）。

## 门禁

- **当前缺口（M-02 完成前尚未覆盖）**：
  - 尚无 `src/app/endurance_stress_test.mbt`（三后端 200 轮全栈压测）；
  - `test_c11_roundtrip.c`、`test_macos_host.m`（含 `CFGetRetainCount` 零异常校验）与 `test_windows_host.cpp`（含 `GetProcessMemoryInfo` / `psapi.lib`）尚未包含 200 轮 8 阶段全栈压力与 RSS 稳态断言；
  - 尚未在远端 `ubuntu-latest` / `macos-latest` / `windows-latest` 三平台实测 200 轮全栈长稳。
- **本步完成应绿**：
  - `moon fmt --check ./src README.mbt.md`；
  - `bash scripts/update-mbti.sh && git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti'`；
  - `bash scripts/ci.sh`（本机全绿零警告，含三后端 + C11 + macOS 200 轮压力与 Windows 静态边界检查）；
  - `gh run watch "$RUN_ID" --exit-status`（匹配 `HEAD_SHA` 的三平台 CI 100% 绿色通过）。
- **不得退化**：`src/pkg.generated.mbti` 仅保留 `pub fn version() -> String`、`src/app/pkg.generated.mbti` 0 泄漏钩子与 0 wire 字节偏移、`spine_native.a` `moonbit_init == 1` 与 29/29 导出符号、既有 `169` Native / `166` JS / `166` Wasm-GC 单测、C11 `28+` 项、macOS `32+` 项、`DEF-01` Windows 平台首帧回归以及 `.deps/{delta,layout,locus}` 零污染。

## 工作者提案

- **执行步与检查点提交**：步 `M-02.1`，最终代码检查点提交 `92432fac2d268cdf63bd7ba2b51e092bd9fea6dc`（序列：`9ca38ae` 四层 200 轮长稳套件与 `CFGetRetainCount`/`GetProcessMemoryInfo` 落地 → `a619298` macOS Metal `MTLPurgeableStateEmpty` + AppKit RunLoop 排空与 C11 Win32 RSS 对齐 → `92432fa` C11 250 轮 + `r150..r250` 尾部稳态斜率校验），已推送 `origin/main` 并标 `M-02` 为 `待审`。
- **本步完成的工作**：
  1. **同构三后端 200 轮全栈 8 阶段压力回归（`src/app/endurance_stress_test.mbt`）**：在 `MultiWindowVirtualHost` 上连续执行 `200` 轮完整 8 阶段闭环（多窗口并发创建 100k `APP_KIND_WORKSPACE` + 伴随窗口、100k 表滚动与同 key 重排、Live Resize/DPI 切换与 5 次 4K `3840x2160` 光标闪烁微脏区采样、中文 IME 组合提交 + 剪贴板粘贴 + 平台主快捷键撤销、右键 ContextMenu + 模态 FocusTrap 开闭、无障碍树查询与 `Archive` 展开 + 原生菜单命令/禁用门禁 + Unicode/Emoji 文件与文本拖放、拒帧恢复、无下一帧直接关窗销毁），输出并断言 5 类分层增量指标与严格零泄漏；在 `native`（`6.3s`）、`js`（`6.7s`）、`wasm-gc`（`2.9s`）三后端结果完全一致且单后端远低于 `45s`：
     - `ENDURANCE_200_ISO_PASS rounds=200 layout_hits=176985/648005 (27%) scene_recomp=340950 max_scene=839 blink4k_max_area=35 commit_bytes=50945136 shaped=78560/78560 runtime_clean=true`。
  2. **C11 ABI 250 轮全栈 8 阶段长稳与三 OS 进程 RSS 稳态（`platforms/shared/test_c11_roundtrip.c`）**：严格遵守 `N-02`（`platforms/shared/` 零 OS 头文件包含），实现 macOS `mach_task_basic_info.resident_size`、Linux 纯 ISO C11 `/proc/self/status` `VmRSS:`、Windows ABI 原型 `K32GetProcessMemoryInfo` `WorkingSetSize` 采样；连续运行 `250` 轮（`>= 200` 轮）完整 8 阶段闭环，断言 `drift_25_250 < 32 MB`、`slope < 64 KB/round` 及尾部 `tail_slope (r150..r250) < 32 KB/round`：
     - `ubuntu-latest`：`rss_mb=[r0:34.96,r25:35.14,r50:35.14,r100:35.15,r150:35.14,r200:35.14,r250:35.14]`，`drift_mb=0.00`，`slope_kb_r=0.00`，`tail_slope_kb_r=0.00`，`shaped=98035/98035`，`a11y_live=0`，`menu_live=0`，`text_live=0`，`runtime_clean=1`；
     - `macos-latest`：`drift_mb=0.05`，`slope_kb_r=0.21`，`tail_slope_kb_r=0.00`（本机 macOS `drift_mb=0.48`，`slope_kb_r=2.20`，`tail_slope_kb_r=3.04`）；
     - `windows-latest`：`rss_mb=[r0:10.69,r25:10.60,r50:10.86,r100:10.64,r150:21.80,r200:10.84,r250:20.13]`，`drift_mb=9.53`，`slope_kb_r=43.38`，`tail_slope_kb_r=-17.08`。
  3. **macOS 原生宿主 200 轮长稳、`CFGetRetainCount` 零异常与 Metal/RunLoop 内存治理（`platforms/macos/{prism_macos_text.{h,m},prism_macos_host.{h,m},test_macos_host.m}`）**：
     - 在 `prism_macos_text_destroy_callback` 最终 `CFRelease(shaped->frame)` 前显式核验 `CFGetRetainCount(shaped->frame) == 1` 并累计 `ct_retain_anomalies`（单窗口与全局原子统计）；
     - 定位并修复首轮实测暴露的 AppKit `WMWindowTransactionAction` / `CA::Render` 未排空与释放 `MTLTexture` 驻留问题：在 `prism_macos_host.m` 替换/释放 `host->mtl_texture` 前调用 `[host->mtl_texture setPurgeableState:MTLPurgeableStateEmpty]`，并在 `test_macos_host.m` 每轮独立 `@autoreleasepool`（`N-03`）外执行 `[CATransaction flush]` + `NSApp`/`NSRunLoop` 排空；`macos-latest` 稳态斜率由 `+216.59 KB/round` 降至 **`-63.73 KB/round`**：
     - `macos-latest`：`ENDURANCE_200_MACOS_PASS rounds=200 layout_hits=173785/626005 (27%) scene_recomp=378550 max_scene=839 blink4k_max_area=28.0 commit_bytes=43005616 ct_shaped=78560/78560 ct_retain_anomalies=0 rss_mb=[r0:206.58,r25:212.78,r50:213.91,r100:214.14,r150:214.33,r200:201.89] drift_mb=-10.89 slope_kb_r=-63.73 ct_live=0 a11y_live=0 menu_live=0 runtime_clean=1`（本机 macOS `drift_mb=-49.91`，`slope_kb_r=-292.02`，`ct_retain_anomalies=0`）。
  4. **Windows 原生宿主 200 轮长稳、COM/DW/UIA/GDI 全账本归零与 `GetProcessMemoryInfo` 稳态（`platforms/windows/test_windows_host.cpp`、`scripts/test-native-hosts.sh`）**：
     - 在 `scripts/test-native-hosts.sh` 补充 `psapi.lib` 链接、四端 `ENDURANCE_200_*_PASS` 与 `ct_retain_anomalies=0` 运行期强断言，以及非 Windows 静态门禁对 `psapi.h`/`PROCESS_MEMORY_COUNTERS_EX`/`GetProcessMemoryInfo`/`ENDURANCE_200_WINDOWS_PASS` 的校验；
     - `windows-latest` 首次 MSVC `-std:c++17 -W4 -WX` 零警告编译并通过全部 `32` 项测试：`ENDURANCE_200_WINDOWS_PASS rounds=200 layout_hits=173785/626005 (27%) scene_recomp=378550 max_scene=839 blink4k_max_area=37.2 commit_bytes=43005616 dw_shaped=78560/78560 dw_nonzero_final_release=0 private_mb=[r0:110.81,r25:192.68,r50:191.42,r100:193.33,r150:192.31,r200:192.21] ws_mb=[r25:212.75,r200:181.61] drift_mb=-0.47 slope_kb_r=-2.77 dw_live=0 uia_live=0 hmenu_live=0 haccel_live=0 drop_target_live=0 runtime_clean=1`。
  5. **三平台 GitHub Actions 全绿实测（`RUN_ID=49674383166`，匹配 `HEAD_SHA=92432fac2d268cdf63bd7ba2b51e092bd9fea6dc`）**：
     - `ubuntu-latest`（ID `153006766512`，`1m51s`）：`success`；
     - `macos-latest`（ID `153006766607`，`2m5s`）：`success`；
     - `windows-latest`（ID `153006766180`，`3m23s`）：`success`。
- **实际投入**：活动墙钟 `47m`（`06:52`–`07:39 +0800`，其中约 `23m` 为 3 次远端三平台 GitHub Actions CI 排队与运行等待，纯开发/内存排障约 `24m`）。
- **对照预期的完成情况**：
  1. 预期 1（四层 `>= 200` 轮全栈 8 阶段长稳、5 类增量指标、本机 `bash scripts/ci.sh` 全绿零警告与 `.mbti` 零漂移）：自查达成（证据：`evidence/cycle-3/ci_local_m02_final.txt`：`46.0s` 全绿，Native `170/170`、JS `167/167`、Wasm-GC `167/167`、C11 `29` 项、macOS `33` 项、`WINDOWS_STATIC_OK`、三上游 `dirty=0`）。
  2. 预期 2（`origin main` 代码检查点经 `gh run watch` / `gh run view` 确认三平台 CI 100% 绿色通过且原始日志实证满 `>= 200` 轮与零泄漏达标）：自查达成（证据：`evidence/cycle-3/ci_run_49674383166_summary.txt`）。
- **进度量的本步值及来源**：待 `cycle 3` 验收通过并退休 `R-05`、`R2` 达成后，预计 `未达成的编号要求项(down)` 由 `5` 推进至 `4`（剩余 `R3` 文档、`R4` 干净克隆端到端脚本、`R5` 终态门禁、`R6` 终态三平台 CI 归档；或按里程碑规划在 `M-02` 完成后推进至 `3`—交由验收者按原口径裁定）。
- **下一步提案及理由**：建议 `cycle 3` 独立验收者复验提交 `92432fac2d268cdf63bd7ba2b51e092bd9fea6dc` 及远端 CI `RUN_ID=49674383166`，通过后将 `M-02` 标为 `已完成`、退休 `R-05`，并推进至 `M-03.1`（更新 3 份跨平台工程文档、落地 `scripts/check-docs.sh` 与 `scripts/verify-clean-clone.sh`、在独立临时克隆端到端实测自定义业务根替换并完成最终 `HEAD_SHA` 三平台 CI 归档）。
- **复评或换量提案**：无。
- **向主 agent 提过的问题及回答**：无。
- **证据位置**：
  - 代码检查点提交：`92432fac2d268cdf63bd7ba2b51e092bd9fea6dc`（GitHub Actions `RUN_ID=49674383166`）
  - `docs/app-facade-and-acceptance/evidence/cycle-3/ci_local_m02_final.txt`
  - `docs/app-facade-and-acceptance/evidence/cycle-3/ci_run_49674383166_summary.txt`
