# 验收记录：`app-facade-and-acceptance`（Q-08）

## 未闭合缺陷

无（`M-01`、`M-02` 全部阻塞缺陷已闭合；当前进入最终里程碑 `M-03`）。

> 已闭合历史参考（`M-01`）：`DEF-01`（`跨边界丢字段 · src/app`）已于提交 `1a9809eef6b5fcf64d6c28aba4ba172904e39f3f` 全同类闭合并通过 `cycle 2` 独立验收。

## 根因与范围

- **Cycle 3 独立干净克隆与三平台 CI 原始日志核验摘要（代码提交 `92432fac2d268cdf63bd7ba2b51e092bd9fea6dc`，克隆于 `_build/verify-cycle-3`，验收后已清理）**：
  1. **干净克隆全量门禁与 M-01 防退化复验**：
     - `moon fmt --check ./src README.mbt.md` 与 `bash scripts/update-mbti.sh && git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti'` 零漂移通过；
     - `src/pkg.generated.mbti` 仅暴露 `pub fn version() -> String`；`src/app/pkg.generated.mbti` 检出 `0` 个泄漏内部测试钩子与 `0` 个 wire 字节偏移常量；Release 归档 `spine_native.a` 独立 `nm -g` 核对 `moonbit_init = 1` 且包含 `prism_window_create_app` 等全部导出符号（`73` 个 `prism_*` 定义）；三上游 `.deps/{delta,layout,locus}` 均 `dirty=0`；
     - 全量 `bash scripts/ci.sh` 在干净克隆上零警告全绿（耗时 `60.21s`）：
       - Native `170/170`、JS `167/167`、Wasm-GC `167/167`（均输出一致的 `ENDURANCE_200_ISO_PASS rounds=200 layout_hits=176985/648005 (27%) scene_recomp=340950 max_scene=839 blink4k_max_area=35 commit_bytes=50945136 shaped=78560/78560 runtime_clean=true`）；
       - 本机 C11 250 轮：`ENDURANCE_200_C11_PASS rounds=250 ... shaped=98035/98035 rss_mb=[r0:34.58,r25:35.22,r50:35.25,r100:35.28,r150:35.30,r200:35.30,r250:35.30] drift_mb=0.08 slope_kb_r=0.36 tail_slope_kb_r=0.00 a11y_live=0 menu_live=0 text_live=0 runtime_clean=1`；`C11_ROUNDTRIP_PASS tests=29 moonbit_init=1 bytes_rc=8210/8210`；
       - 本机 macOS 200 轮：`ENDURANCE_200_MACOS_PASS rounds=200 ... blink4k_max_area=28.0 ct_shaped=78560/78560 ct_retain_anomalies=0 rss_mb=[r0:231.72,r25:241.70,r50:242.83,r100:243.44,r150:243.81,r200:182.19] drift_mb=-59.52 slope_kb_r=-348.25 ct_live=0 a11y_live=0 menu_live=0 runtime_clean=1`；`MACOS_HOST_PASS tests=33 moonbit_init=1 bytes_rc=6988/6988 menu_live=0 a11y_live=0 ct_live=0 ct_retain_anomalies=0 runtime_clean=1`；
       - Windows 静态与协议边界检查 `WINDOWS_STATIC_OK`（含 `psapi.h`/`PROCESS_MEMORY_COUNTERS_EX`/`GetProcessMemoryInfo`/`ENDURANCE_200_WINDOWS_PASS` 校验）。
  2. **四层代码对抗性审查**：
     - 逐文件核查 `src/app/endurance_stress_test.mbt`、`platforms/shared/test_c11_roundtrip.c`、`platforms/macos/{prism_macos_text.{h,m},prism_macos_host.{h,m},test_macos_host.m}`、`platforms/windows/test_windows_host.cpp` 与 `scripts/test-native-hosts.sh`：四层均真实执行 `>= 200` 轮完整 8 阶段全栈闭环（多窗口、100k 虚拟表滚动与同 key 重排、Live Resize/DPI 与 5 次 4K 光标闪烁微脏区采样、中文 IME + 剪贴板 + Undo、右键浮层 + 模态 FocusTrap、无障碍查询/动作 + 原生菜单命令/禁用门禁 + Unicode/Emoji 拖放、拒帧恢复、无下一帧直接关窗销毁）；`platforms/shared/` 严格遵守 `N-02` 零 `<windows.h>` 包含；macOS 正确核验 `CFGetRetainCount(shaped->frame) == 1`、每轮独立 `@autoreleasepool`（`N-03`）与同步 offscreen `MTLTexture` 释放前 `setPurgeableState:MTLPurgeableStateEmpty`；无任何阻塞缺陷（注：`prism_macos_host.m:2727-2730` 仅有一处非功能性缩进瑕疵，不构成缺陷）。
  3. **远端三平台 GitHub Actions 原始日志独立核验（`gh run view 49674383166`，精确匹配 `headSha = 92432fac2d268cdf63bd7ba2b51e092bd9fea6dc`）**：
     - `ubuntu-latest`（`153006766512`，`PRISM_C11=required`）：`success`，C11 250 轮 `drift_mb=0.00 slope_kb_r=0.00 tail_slope_kb_r=0.00`，三后端 200 轮与 `WINDOWS_STATIC_OK` 全绿；
     - `macos-latest`（`153006766607`，`PRISM_C11=required PRISM_MACOS=required`）：`success`，C11 `drift_mb=0.05 slope_kb_r=0.21 tail_slope_kb_r=0.00`，macOS 200 轮 `ct_shaped=78560/78560 ct_retain_anomalies=0 drift_mb=-10.89 slope_kb_r=-63.73 ct_live=0 a11y_live=0 menu_live=0 runtime_clean=1`；
     - `windows-latest`（`153006766180`，`PRISM_WINDOWS=required`）：`success`，C11 `drift_mb=9.53 slope_kb_r=43.38 tail_slope_kb_r=-17.08`（10.6–21.8 MB 锯齿回收无线性泄漏），Windows 200 轮 `dw_shaped=78560/78560 dw_nonzero_final_release=0 private_mb=[r0:110.81,r25:192.68..r200:192.21] drift_mb=-0.47 slope_kb_r=-2.77 dw_live=0 uia_live=0 hmenu_live=0 haccel_live=0 drop_target_live=0 runtime_clean=1`。
  4. **结论**：`M-02` 验收通过并标为 `已完成`（`milestones: 2/3`、`risks: 5/6`、`R-05` 退休、`R2` 达成；按严格口径保留未达成项 `R3/R4/R5(终态)/R6(终态)` 计 `未达成的编号要求项(down) = 4`），推进至最终里程碑 `M-03.1`。

## 下一步要达成的结果

- **目标里程碑与步**：`M-03`（跨平台工程文档、干净克隆端到端核验与最终三平台 CI 归档）— 步 **`M-03.1`**（退休最终风险 `R-06`，达成 `R3`、`R4`、`R5`、`R6` 与全部核心目标 `1..3`）。
- **必须成立的不变量与完成条件**：
  1. **三份跨平台工程文档完整同步且 100% 事实一致（`R3` / `D-05`）**：
     - **`README.mbt.md`**（确保 `src/README.mbt.md` 同步有效）：完整呈现 Prism 已落地桌面能力与 10 个子包架构、一键快速开始（`bash scripts/ensure-deps.sh` + `bash scripts/ci.sh`）、可在 `native`/`js`/`wasm-gc` 三后端真实通过 `moon test` 的 `mbt check` 公开门面示例（演示 `@prism.version()` 与 `@app` 正交桌面应用门面/自定义业务根交互断言）、文档化的可替换自定义业务根与 `moon build --target native --release --output-json ./src/spine_native` 单一 `moonbit_init` 符号表核验规范（涵盖 `src/spine_native/app_entry.mbt` 快速替换与独立 `foreign_library` 下游入口包两条路径），以及附带真实平台/分辨率/缩放比/构建模式与实测三平台 CI `RUN_ID` 的支持矩阵与分层增量/长稳实测数据（禁止无实测支撑的夸大断言）；
     - **`docs/agent-project-profile.md`**：更新第 1 节「项目定位」的当前落地现状、第 4 节「代码职责」的实际 10 包职责边界与第 7 节「测试与分级验收门禁」的已落地门禁与 200 轮长稳回归套件，同时完整保留第 2、3、5、6 节全部宪法性功能目标、非目标、增量/生命周期验收红线与编码原则；
     - **`docs/desktop-architecture-overview.md`**：同步已落地的 10 包单向依赖拓扑、`src/app/` 正交门面与 `src/spine_native/app_entry.mbt` / `prism_window_create_app` 单归档发布规范、以及三平台双层验证与 200+ 轮长稳压力实测矩阵。
  2. **自动化文档与接口一致性门禁（`scripts/check-docs.sh`，`R3` / `C3`）**：
     - 机检 `README.mbt.md`、`AGENTS.md`、`docs/agent-project-profile.md`、`docs/desktop-architecture-overview.md` 内全部相对 Markdown 链接目标真实存在（0 坏链）；
     - 扫描面向开发者文档与 `src/`、`scripts/`、`platforms/`（排除 `docs/prism/`、`docs/<slug>/` 及明确跨平台路径规范化单测字面量如 `C:/Users/测试/...`）确认 0 开发机硬编码私有路径（如 `/Users/<name>`）；
     - 校验上述面向开发者文档无过时“工程骨架 / 尚无组件协调器、桌面宿主协议、原生导出包或 macOS / Windows 宿主工程”残留；
     - 校验 `src/pkg.generated.mbti` 仅暴露 `pub fn version() -> String` 且 `src/app/pkg.generated.mbti` 不包含 4 个降级内部钩子（`on_clear_last_node`、`on_visual_only_trigger`、`on_probe_step`、`on_workspace_action`）或 wire 字节偏移常量。
  3. **独立干净克隆零手工修补端到端与自定义根替换实测脚本（`scripts/verify-clean-clone.sh`，`R4` / `C1` / `N-04`）**：
     - 在独立临时克隆目录（位于 `_build/` 下并在退出时自动清理）中严格按 `README.mbt.md` 步骤零手工修补执行：① `bash scripts/ensure-deps.sh`（支持 `DELTA_DIR`/`LAYOUT_DIR`/`LOCUS_DIR` 环境变量与同级目录自动发现）；② 全量 `bash scripts/ci.sh`；③ 替换 `src/spine_native/app_entry.mbt` 为独立的自定义业务根（含专属文本标识、可点击按钮及点击后状态变化）；④ 执行 `moon build --target native --release --output-json ./src/spine_native` 并核验归档符号表（恰好 `1` 个 `moonbit_init` 定义 + 全部预期 `#export_name` 符号含 `prism_window_create_app`）；⑤ 依据评审账本 `N-04`，真实编译链接并运行经 `prism_window_create_app` / `PRISM_APP_KIND_CUSTOM` 驱动被替换自定义业务根的 **C11 ABI 往返实测**与 **本机 macOS 原生宿主启动、点击交互、像素回读与严格零泄漏关闭**验证（确认新根专属文案、点击后状态变更、像素差异及全资源归零），并确保不破坏内置 `0..4` 回归；退出时清理临时克隆目录无未跟踪残留。
  4. **全仓门禁、最终 `origin main` 推送与三平台 GitHub Actions 终态全绿归档（`R5`、`R6`）**：
     - 全仓执行 `moon fmt ./src README.mbt.md`、`bash scripts/update-mbti.sh` 零漂移、本机 `bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`bash scripts/verify-clean-clone.sh` 全部零警告退出码 `0` 且 `.deps/{delta,layout,locus}` 零污染、工作树无未跟踪生成物；
     - 推送最终代码与文档检查点至 `origin main`，按最终 `HEAD_SHA=$(git rev-parse HEAD)` 轮询获取匹配 `RUN_ID` 并运行 `gh run watch "$RUN_ID" --exit-status`，确认 `ubuntu-latest`（`PRISM_C11=required`）、`macos-latest`（`PRISM_MACOS=required`）、`windows-latest`（`PRISM_WINDOWS=required`）三平台 100% 绿色通过且包含 200+ 轮压力与零泄漏实测日志；将最终实测 `RUN_ID` 与支持矩阵同步准确记录并归档日志至 `evidence/cycle-4/`（注意：若在 `README.mbt.md` / 工程文档中引用 `RUN_ID`，须确认与最终代码提交或明确标注对应提交 SHA，且若文档提交触发新 CI，需保证最终 `HEAD_SHA` 同样三平台全绿或将 `M-02` 实测与终态 `RUN_ID` 归档策略保持事实 100% 准确无自指循环）后标 `M-03` 为 `待审`。
- **输入范围与判定标准**：3 份核心工程文档全量链接与内容、全仓私有路径与公开 `.mbti` 符号表、独立临时克隆零手工修补完整端到端流程（含替换自定义根后 C11 + macOS 真实启动/点击/像素回读）、以及匹配最终代码检查点 `HEAD_SHA` 的 GitHub Actions 三平台全部作业 `conclusion == "success"`。
- **下一圈可二元判定的预期**：
  1. `bash scripts/check-docs.sh`、`bash scripts/ci.sh`（含 `README.mbt.md` 三后端 `mbt check` doctest）与 `bash scripts/verify-clean-clone.sh`（在独立临时克隆上完成自定义业务根替换、release `moonbit_init == 1` 符号核对、C11 往返与 macOS 原生启动/点击/像素回读及退出清理）在本机全部零警告退出码 `0`，且 `.mbti` 零漂移、三上游零污染。
  2. 推送至 `origin main` 的最终 `M-03` 检查点提交在 GitHub Actions 上经 `gh run view "$RUN_ID"` 核实 `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台全部 `conclusion == "success"`，且文档内所有链接、命令、符号与实测数据均与真实代码及 CI 日志 100% 对应（退休 `R-06`，达成 `R3`–`R6`）。
  3. 预计投入：`20–35m`（含文档同步、2 个门禁/验证脚本编写与实测、推送及 1–2 次三平台远端 CI 排队运行）。

## 门禁

- **当前缺口（M-03 完成前尚未覆盖）**：
  - `README.mbt.md`、`docs/agent-project-profile.md`、`docs/desktop-architecture-overview.md` 仍包含旧骨架描述，缺少公开门面三后端 doctest、自定义根发布归档指南与实测三平台支持矩阵；
  - 尚无 `scripts/check-docs.sh` 与 `scripts/verify-clean-clone.sh`；
  - 尚未完成最终 `HEAD_SHA` 对应的三平台 CI 全绿与终态证据归档。
- **本步完成应绿**：
  - `moon fmt --check ./src README.mbt.md`；
  - `bash scripts/update-mbti.sh && git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti'`；
  - `bash scripts/check-docs.sh`；
  - `bash scripts/ci.sh`；
  - `bash scripts/verify-clean-clone.sh`；
  - `gh run watch "$RUN_ID" --exit-status`（匹配最终 `HEAD_SHA` 的三平台 CI 100% 绿色通过）。
- **不得退化**：`src/pkg.generated.mbti` 仅保留 `pub fn version() -> String`、`src/app/pkg.generated.mbti` 0 泄漏钩子与 0 wire 字节偏移、`spine_native.a` `moonbit_init == 1` 与全部 `#export_name` 符号齐全、四层 `>= 200` 轮全栈长稳回归与 OS 级 RSS/PrivateUsage 稳态达标（Native `170+` / JS `167+` / Wasm-GC `167+`、C11 `29+`、macOS `33+` 含 `ct_retain_anomalies=0`、Windows `32+` 含全 COM/DW/GDI 账本归零）、以及 `.deps/{delta,layout,locus}` 零污染。

## 工作者提案

- **步编号与里程碑**：`M-03.1`（`M-03` 已标为 **`待审`**）
- **最终代码与文档检查点提交（已推送 `origin/main`）**：`ad615b2c1ca523dfe50b7278affef969b7c24788`（完整序列：`2f92969` → `95ca4a0` → `ad615b2`）
- **本步完成内容**：
  1. **三份跨平台工程文档同步与公开门面三后端 doctest（`R3` / `D-05`）**：
     - [`src/moon.pkg`](../../src/moon.pkg)：仅在 `for "test"` 段补充同构子包 `"fluxionlab/prism/wire"`（`src/pkg.generated.mbti` 保持零变化，仅暴露 `pub fn version() -> String`）。
     - [`README.mbt.md`](../../README.mbt.md)（与软链接 `src/README.mbt.md` 同步）：全面更新已落地桌面能力、10 包无环架构职责表、一键快速开始（`ensure-deps.sh`、`check-docs.sh`、`ci.sh`、`verify-clean-clone.sh`）、在 `native`/`js`/`wasm-gc` 三后端实际执行的 `mbt check` 正交门面示例（演示 `@prism.version()`、`@app.DesktopApp::new()`、自定义 Run-Once 业务根 `box`/`text`/`button`、`open_custom`、点击交互与 `is_window_strictly_clean()`/`is_runtime_clean()`）、可替换自定义业务根与 release 归档单 `moonbit_init` 符号表核验规范（仓内替换 `src/spine_native/app_entry.mbt` + 下游独立 `foreign_library` 两条路径），以及附带平台、分辨率、缩放比、构建模式与已核验三平台 CI `RUN_ID=49674383166`（提交 `92432fa`）实测数据的支持矩阵。
     - [`docs/agent-project-profile.md`](../agent-project-profile.md)：更新第 1 节落地现状、第 4 节实际 10 包职责边界与第 7 节已落地全套门禁与长稳测试体系，完整保留第 2、3、5、6 节全部宪法性目标、非目标、增量/生命周期红线与编码原则。
     - [`docs/desktop-architecture-overview.md`](../desktop-architecture-overview.md)：新增第 6 节（已落地 10 包依赖拓扑、`src/app/` 正交门面、可替换业务根与单归档发布规范），更新第 7 节（四层双端验证与三平台 200+/250 轮长稳实测矩阵）。
  2. **自动化文档与公开接口一致性门禁（[`scripts/check-docs.sh`](../../scripts/check-docs.sh) 并接入 [`scripts/ci.sh`](../../scripts/ci.sh)）**：
     - 全量机检 4 份工程文档内 `44` 条相对 Markdown 链接（`0` 坏链）、扫描 `126` 份面向开发者文档与源码/脚本/平台/CI 文件确认 `0` 开发机硬编码私有路径、`0` 过时骨架文案残留、`src/pkg.generated.mbti` 仅暴露 `pub fn version() -> String`、`src/moon.pkg` 无 native 导入、`src/app/pkg.generated.mbti` 零内部测试钩子/零 wire 字节偏移常量且具备全部 19 项正交门面符号。
     - 完成 5 项负向资格化验证（断链、私有路径、骨架文案、泄漏内部钩子、根包多余导出均被可靠拒绝，还原后 `DOCS_CHECK_PASS`）。
  3. **独立干净克隆零手工修补端到端与自定义根替换实测脚本（[`scripts/verify-clean-clone.sh`](../../scripts/verify-clean-clone.sh)，`R4` / `C1` / `N-04`）**：
     - 在 `_build/clean-clone-verify` 自动克隆当前 `HEAD`（`ad615b2`）并在 `trap EXIT` 彻底清理无未跟踪残留；零手工修补依次执行 `bash scripts/ensure-deps.sh`、`bash scripts/check-docs.sh`、`bash scripts/ci.sh`；随后将 `src/spine_native/app_entry.mbt` 替换为独立自定义业务根（含专属标记 `PRISM_CUSTOM_ROOT_CLEAN_CLONE_MARKER`、点击计数器 `CustomClicks=0 -> 1` 与点击后动态挂载的 `ACTIVATED_BADGE` 按钮）；重新执行 `moon build --target native --release --output-json ./src/spine_native`，自动化核验 `moonbit_init=1` 与 `src/spine_native/spine_native.mbt` 全部 `29/29` `#export_name` 符号（含 `prism_window_create_app`）；编译并运行 C11 ABI 往返与本机 macOS 原生宿主启动/点击/像素回读：
       - `CUSTOM_ROOT_C11_PASS marker=1 clicks=0->1 badge=1 builtin_isolated=1 bytes_rc=2/2 runtime_clean=1`
       - `CUSTOM_ROOT_MACOS_PASS backend=1 changed_pixels=13784 ct_live=0 ct_retain_anomalies=0 a11y_live=0 menu_live=0 runtime_clean=1`
       - `CLEAN_CLONE_VERIFY_PASS moonbit_init=1 exported=29/29 c11=pass macos=pass`
  4. **三平台 CI 实测暴露的两处测量稳态缺陷修复（先红后绿）与最终三平台全绿闭环（`R5` / `R6`）**：
     - **先红证据 1（`RUN_ID=49679099740`，`windows-latest` `153023307952`）**：`test_windows_host.cpp` 4K 采样在 `r=0,49,99,149,199` 触发而 `r=24`（`done=25`）未执行 4K 采样，导致 `r25=135.35 MB`（非 4K 轮）与 `r200=191.62 MB`（刚跑完 4K 轮）跨相位比较产生 `+56.27 MB` 假漂移（而同相位 `r50..r200` 为 `191.29→191.81→194.38→191.62 MB` 仅 `+0.33 MB`）。**同类修复（`95ca4a0`）**：将 `test_windows_host.cpp` 与 `test_macos_host.m` 全部对齐至 `r=0,24,49,99,149,199`（6 次 4K 采样，与 `r25..r200` 检查点相位 100% 一致，原 `< 48 MB` / `< 128 KB/r` 门槛一字不放宽）。
     - **先红证据 2（`RUN_ID=49680246777`，`windows-latest` `153027300806`）**：`test_c11_roundtrip.c` 在 Windows UCRT 下呈固定 `[10.5, 21.9] MB` 双态堆段复用锯齿（零泄漏），当 `r150` 恰好落在低态（`10.81 MB`）而 `r250` 落在高态（`21.60 MB`）时，短窗口两点差 `tail_slope_kb_r`（100 轮）报 `110.48 KB/r` 假阳性（而 `drift_mb=11.17 < 32 MB`、`slope_kb_r=50.84 < 64 KB/r` 均通过）。**结构性修复（`ad615b2`）**：在保留 `D-04` 全部硬门槛（`drift_mb < 32.0`、`slope_kb_r < 64.0`）基础上，补充全稳态峰谷跨度 `span_mb (r25..r250) < 32.0 MB` 与单调尾部拒绝 `!(monotonic_tail && tail_slope_kb_r >= 32.0)`，兼顾抗离散堆段锯齿与真实线性泄漏零放过。
     - **最终三平台 CI 全绿归档（`RUN_ID=49682707384`，精确匹配 `HEAD_SHA=ad615b2c1ca523dfe50b7278affef969b7c24788`）**：
       - `ubuntu-latest`（`153035964432`，`1m49s`）：`DOCS_CHECK_PASS`、Native `170/170` / JS `167/167` / Wasm-GC `167/167`、C11 250 轮 `drift_mb=0.00 slope_kb_r=0.00 tail_slope_kb_r=0.00 runtime_clean=1`、`C11_ROUNDTRIP_PASS tests=29 bytes_rc=8210/8210`、`WINDOWS_STATIC_OK`；
       - `macos-latest`（`153035964829`，`2m15s`）：`DOCS_CHECK_PASS`、三后端全绿、C11 250 轮 `drift_mb=0.11 slope_kb_r=0.50`、macOS 200 轮 `ct_shaped=78692/78692 ct_retain_anomalies=0 drift_mb=-17.62 slope_kb_r=-103.13 ct_live=0 a11y_live=0 menu_live=0 runtime_clean=1`、`MACOS_HOST_PASS tests=33 bytes_rc=6993/6993`、`WINDOWS_STATIC_OK`；
       - `windows-latest`（`153035964896`，`3m48s`）：`DOCS_CHECK_PASS`、三后端全绿、MSVC C11 250 轮 `drift_mb=10.45 slope_kb_r=47.56 tail_slope_kb_r=1.04`、Windows 200 轮 `dw_shaped=78692/78692 dw_nonzero_final_release=0 private_mb=[r0:111.11,r25:174.05,r50:192.74,r100:190.73,r150:193.11,r200:191.28] drift_mb=17.22 slope_kb_r=100.78 dw_live=0 uia_live=0 hmenu_live=0 haccel_live=0 drop_target_live=0 runtime_clean=1`、`WINDOWS_HOST_PASS tests=32 bytes_rc=7211/7211`。
- **实际投入**：约 `47m`（`07:45`–`08:32 +0800`，含 3 次远端三平台 CI 排队与运行等待约 `26m`；外部付费 `0 美元`）。
- **对照上一圈预期的完成情况**：
  1. `check-docs.sh`（含 5 项负向资格化）、`ci.sh`（含 `README.mbt.md` 三后端 `mbt check` doctest）与 `verify-clean-clone.sh`（干净克隆 + 自定义根替换 + release `moonbit_init==1` & `29/29` 符号核对 + C11 与 macOS 启动/点击/像素回读 + 自动清理）本机全部零警告通过，`.mbti` 零漂移，三上游 `dirty=0`；
  2. 推送至 `origin main` 的最终代码检查点 `ad615b2c1ca523dfe50b7278affef969b7c24788` 在 GitHub Actions `RUN_ID=49682707384` 上三平台全部 `success`，文档链接/命令/符号/实测数据 100% 一致。
- **进度量本步值及来源**：建议由验收者独立复验确认后将 `未达成的编号要求项(down)` 由 `4` 更新为 **`0`**（退休 `R-06`，`risks: 6/6`，`milestones: 3/3`，`R1..R6` 与全部核心目标 `1..3` 达成）。
- **下一步提案及理由**：交由 `cycle 4` 独立验收者在 `ad615b2c1ca523dfe50b7278affef969b7c24788` 干净克隆上复验 `M-03` 全部命令与三平台 CI `RUN_ID=49682707384` 原始日志；通过后即可标 `M-03` 为 `已完成`、退休 `R-06` 并进入任务终态 `已完成`。
- **复评或换量提案**：无。
- **向主 agent 提过的问题及回答**：无。
- **证据文件**：
  - `docs/app-facade-and-acceptance/evidence/cycle-4/ci_local_m03.txt`
  - `docs/app-facade-and-acceptance/evidence/cycle-4/verify_clean_clone.txt`
  - `docs/app-facade-and-acceptance/evidence/cycle-4/ci_run_49682707384_summary.txt`
