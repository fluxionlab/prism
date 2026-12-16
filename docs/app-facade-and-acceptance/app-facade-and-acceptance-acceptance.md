# 验收记录：`app-facade-and-acceptance`（Q-08）

## 未闭合缺陷

无（全部里程碑 `M-01`、`M-02`、`M-03` 阻塞缺陷与验证缺口均为 `0`，任务进入终态 **`已完成`**）。

> 已闭合历史参考（`M-01`）：`DEF-01`（`跨边界丢字段 · src/app`）已于提交 `1a9809eef6b5fcf64d6c28aba4ba172904e39f3f` 全同类闭合并通过 `cycle 2` 独立验收。

## 根因与范围

- **Cycle 4 独立干净克隆、负向资格化与最终三平台 CI 原始日志核验摘要（最终代码与文档检查点提交 `ad615b2c1ca523dfe50b7278affef969b7c24788`，克隆于 `_build/verify-cycle-4`，验后已彻底清理）**：
  1. **文档与公开接口一致性门禁（`scripts/check-docs.sh`，含 6 项独立负向资格化）**：
     - 在隔离副本上对 `scripts/check-docs.sh` 注入 6 类违例（相对断链、硬编码 `/Users/alice/secret/path` 私有路径、过时“当前为工程骨架”文案、`src/app/pkg.generated.mbti` 泄漏 `ViewCtx::on_probe_step`、`src/pkg.generated.mbti` 多余 `pub fn extra_leak()`、`src/README.mbt.md` 与根 `README.mbt.md` 失步），全部 6 项均可靠退出非零拒绝；还原后正向通过：`DOCS_CHECK_PASS docs=4 links=44 scanned_files=126 root_pub=1 app_leaks=0`。
     - 独立核对 `docs/agent-project-profile.md` 第 2、3、5、6 节全部宪法性目标、非目标、增量/生命周期验收红线与编码原则原样保留；核对 `README.mbt.md` 与 `docs/desktop-architecture-overview.md` 中引用的 `RUN_ID=49674383166`（提交 `92432fa`）基线三平台实测矩阵数据与原始 GitHub Actions 日志 100% 精确一致；`src/README.mbt.md -> ../README.mbt.md` 符号链接有效且同步；`moon test -v ./src` 证实新增公开门面 doctest `README.mbt.md:49 ("readme: orthogonal DesktopApp facade and custom business root")` 在 `native`、`js`、`wasm-gc` 三后端全部真实运行通过（各 `9/9`）。
  2. **独立干净克隆零手工修补端到端与自定义根替换实测（`bash scripts/verify-clean-clone.sh`，耗时 `71s`）**：
     - 在 `_build/verify-cycle-4`（HEAD=`ad615b2`）中执行 `bash scripts/verify-clean-clone.sh`（自动建嵌套临时克隆 `_build/clean-clone-verify` 并在退出时自动清除，零脏文件残留）：
       - `ensure-deps.sh`、`check-docs.sh`、`ci.sh` 全绿零警告：Native `170/170`、JS `167/167`、Wasm-GC `167/167`（三后端均输出 `ENDURANCE_200_ISO_PASS rounds=200 layout_hits=176985/648005 (27%) scene_recomp=340950 max_scene=839 blink4k_max_area=35 commit_bytes=50945136 shaped=78560/78560 runtime_clean=true`）；
       - 本机 C11 250 轮：`ENDURANCE_200_C11_PASS rounds=250 ... shaped=98035/98035 rss_mb=[r0:34.52,r25:35.16..r250:35.36] drift_mb=0.20 slope_kb_r=0.92 tail_slope_kb_r=0.00 a11y_live=0 menu_live=0 text_live=0 runtime_clean=1`；`C11_ROUNDTRIP_PASS tests=29 moonbit_init=1 bytes_rc=8210/8210 active_sessions=0 active_windows=0 runtime_clean=1 a11y_live=0 menu_live=0`；
       - 本机 macOS 200 轮：`ENDURANCE_200_MACOS_PASS rounds=200 ... blink4k_max_area=28.0 ct_shaped=78692/78692 ct_retain_anomalies=0 rss_mb=[r0:231.12,r25:239.88..r200:216.81] drift_mb=-23.06 slope_kb_r=-134.95 ct_live=0 a11y_live=0 menu_live=0 runtime_clean=1`；`MACOS_HOST_PASS tests=33 moonbit_init=1 bytes_rc=6993/6993 active_sessions=0 active_windows=0 menu_live=0 a11y_live=0 ct_live=0 ct_retain_anomalies=0 runtime_clean=1`；
       - `WINDOWS_STATIC_OK`、`Native host gate self-tests passed`；
       - 替换 `src/spine_native/app_entry.mbt` 为独立自定义业务根、`moon build --target native --release --output-json ./src/spine_native` 符号表全量审计通过：`moonbit_init=1 exported=29/29`（含 `prism_window_create_app`）；
       - 自定义根 C11 ABI 往返与内置根隔离通过：`CUSTOM_ROOT_C11_PASS marker=1 clicks=0->1 badge=1 builtin_isolated=1 bytes_rc=2/2 runtime_clean=1`；
       - 自定义根 macOS 原生宿主启动、真实 AppKit 点击与像素回读通过：`CUSTOM_ROOT_MACOS_PASS backend=1 changed_pixels=13784 ct_live=0 ct_retain_anomalies=0 a11y_live=0 menu_live=0 runtime_clean=1`；
       - `CLEAN_CLONE_VERIFY_PASS moonbit_init=1 exported=29/29 c11=pass macos=pass`。
     - 独立校验 `moon fmt --check ./src README.mbt.md`、`bash scripts/update-mbti.sh && git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti'` 零漂移；`src/pkg.generated.mbti` 仅含 `pub fn version() -> String`；`src/app/pkg.generated.mbti` 零内部钩子/零 wire 字节偏移泄漏；`docs/prism/` 零修改；三上游 `.deps/{delta,layout,locus}` 全部 `dirty=0`。
  3. **代码对抗性审查（`92432fa..ad615b2`）**：
     - 逐项复核 `platforms/macos/test_macos_host.m` 与 `platforms/windows/test_windows_host.cpp` 将 4K 采样对齐至 `r=0,24,49,99,149,199`（6 次，消除 `r25` 非 4K 相位与 `r200` 4K 后相位跨态假漂移，原 `< 48 MB` / `< 128 KB/r` 门槛一字不放宽），以及 `platforms/shared/test_c11_roundtrip.c` 保留 `D-04` 全部硬门槛（`drift_mb < 32.0`、`slope_kb_r < 64.0`）并新增全稳态峰谷跨度 `span_mb < 32.0` 与单调尾部增长拒绝 `!(monotonic_tail && tail_slope_kb_r >= 32.0)`（数学验证对 `>= +32 KB/r` 单调真实泄漏及 `>= +64 KB/r` 任意噪声泄漏均可靠拒绝，同时消除 Windows UCRT 固定 `[10.6, 21.9] MB` 堆段双态锯齿假阳性）。无任何阻塞缺陷或范围外修改。
  4. **最终代码检查点三平台 GitHub Actions 原始日志独立核验（`gh run view 49682707384`，精确匹配 `headSha = ad615b2c1ca523dfe50b7278affef969b7c24788`，`conclusion = success`）**：
     - `ubuntu-latest`（Job `153035964432`）：`DOCS_CHECK_PASS`、Native `170/170` / JS `167/167` / Wasm-GC `167/167`、C11 250 轮 `drift_mb=0.00 slope_kb_r=0.00 tail_slope_kb_r=0.00 a11y_live=0 menu_live=0 text_live=0 runtime_clean=1`、`C11_ROUNDTRIP_PASS tests=29 moonbit_init=1 bytes_rc=8210/8210`、`WINDOWS_STATIC_OK`；
     - `macos-latest`（Job `153035964829`）：`DOCS_CHECK_PASS`、Native `170/170` / JS `167/167` / Wasm-GC `167/167`、C11 250 轮 `drift_mb=0.11 slope_kb_r=0.50 tail_slope_kb_r=0.00`、macOS 200 轮 `ct_shaped=78692/78692 ct_retain_anomalies=0 drift_mb=-17.62 slope_kb_r=-103.13 ct_live=0 a11y_live=0 menu_live=0 runtime_clean=1`、`MACOS_HOST_PASS tests=33 moonbit_init=1 bytes_rc=6993/6993`、`WINDOWS_STATIC_OK`；
     - `windows-latest`（Job `153035964896`）：`DOCS_CHECK_PASS`、Native `170/170` / JS `167/167` / Wasm-GC `167/167`、COFF `moonbit_init=1`、MSVC C11 250 轮 `drift_mb=10.45 slope_kb_r=47.56 tail_slope_kb_r=1.04`、`C11_ROUNDTRIP_PASS tests=29`、Windows 200 轮 `dw_shaped=78692/78692 dw_nonzero_final_release=0 private_mb=[r0:111.11,r25:174.05,r50:192.74,r100:190.73,r150:193.11,r200:191.28] drift_mb=17.22 slope_kb_r=100.78 dw_live=0 uia_live=0 hmenu_live=0 haccel_live=0 drop_target_live=0 runtime_clean=1`、`WINDOWS_HOST_PASS tests=32 moonbit_init=1 bytes_rc=7211/7211`。
  5. **终验结论**：`M-01..M-03` 全部 `已完成`（`milestones: 3/3`），`R-01..R-06` 全部 `已退休`（`risks: 6/6`），核心目标 `1..3`、契约 `C1..C3`、编号要求 `R1..R6` 与全仓门禁全部零残余通过，进度量 `未达成的编号要求项(down)` 归零（`6, 6, 5, 4, 0`），任务状态更新为 **`已完成`**。

## 下一步要达成的结果

无（全部里程碑 `M-01..M-03` 与全部风险 `R-01..R-06` 已终验完成，任务终态为 **`已完成`**；由主 agent 按「运行记录」与「队列接力条款」完成终态总结、提交并推送纯文档终态记录后触发下一会话接力）。

## 门禁

- **当前应红**：无（全部门禁已绿色收敛）。
- **终态已全绿并独立复验**：
  - `moon fmt --check ./src README.mbt.md`
  - `bash scripts/update-mbti.sh && git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti'`
  - `bash scripts/check-docs.sh`（含 6 项负向资格化检验）
  - `bash scripts/ci.sh`（三后端 `native`/`js`/`wasm-gc` `--deny-warn` 与 `README.mbt.md` doctest、`test-native-host-gate.sh`、C11 250 轮 + macOS 200 轮 + Windows 静态校验、上游零污染）
  - `bash scripts/verify-clean-clone.sh`（独立干净克隆 + 自定义业务根替换 + release 归档 `moonbit_init == 1` & `29/29` 符号全检 + C11 与 macOS 真实启动/点击/像素回读与退出零残留）
  - `gh run view 49682707384`（最终代码检查点 `ad615b2c1ca523dfe50b7278affef969b7c24788` 在 `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台 100% `success`）
- **不得退化**：根包 `src/pkg.generated.mbti` 仅保留 `pub fn version() -> String`、`src/app/pkg.generated.mbti` 0 泄漏钩子与 0 wire 字节偏移、`spine_native` release 归档 `moonbit_init == 1` 与全部 `#export_name` 符号齐全、四层 `>= 200` 轮全栈长稳零泄漏与 OS 级内存稳态、以及 `.deps/{delta,layout,locus}` 零污染。

## 工作者提案

（任务已于 `cycle 4` 终验 **`已完成`**，无后续工作提案。）
