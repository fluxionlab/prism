# 验收记录：native-ime-and-workspace-host

## 未闭合缺陷

无未闭合阻塞缺陷（`M-03` 已在 `cycle=8` 最终独立验收中于 `origin/main` 干净克隆 `d942662e5d9e319d9057a62d717454073129626f` 上独立复验通过；全部 3 个里程碑 `M-01..M-03` 均已 `已完成`（`3/3`），全部 6 条风险 `R-01..R-06` 均已 `已退休`（`6/6`），进度量 `未达成的编号要求项(down)` 归零为 `0`，任务状态头已置为 `已完成`）。

## 根因与范围

- **最终独立复验结论（`cycle=8`）**：
  - **PR `#4`、合入与三平台 CI 原始日志审计**：独立通过 `gh pr view 4`、`gh run view 49596902011` 与 `git log/diff` 核实：`PR #4` 为 `state == "MERGED"`、`isDraft == false`，于 `2026-12-15T17:34:44Z` 通过非变基合并提交 `d942662e5d9e319d9057a62d717454073129626f`（父提交 `8832106` + `76e5f2e`）合入 `main`；`origin/main..HEAD`（`304c8ab`）仅含 `docs/native-ime-and-workspace-host/` 文档与证据，零未合入代码差异；`8832106..origin/main` 全部 67 个变更文件 100% 落在允许范围内，根包 `src/moon.pkg` 与 `src/{focus,editor,virtual,widgets}/` 零改动。合并前 CI Run `49596902011`（`attempt=3`，`headSha=76e5f2e`）三平台矩阵全部 `success` 且零编译警告：
    - `check (ubuntu-latest)`（Job `152753236051`）：`native 137/137`、`js 134/134`、`wasm-gc 134/134`、`moonbit_init=1`、`C11_ROUNDTRIP_PASS tests=19 bytes_rc=135/135 runtime_clean=1`、`WINDOWS_STATIC_OK`；
    - `check (macos-latest)`（Job `152753233921`）：`native 137/137`、`js 134/134`、`wasm-gc 134/134`、`moonbit_init=1`、`C11_ROUNDTRIP_PASS tests=19`、`MACOS_HOST_PASS tests=24 bytes_rc=260/260 runtime_clean=1`（24 步工作台一致与 100k 上界、`AUTO/Metal` & `CG-fallback` 下划线像素 `sub_1x=84`/`base_1x=56`/`sub_scroll=84`/`sub_2x=336`、4K 闪烁 `area_off=28.0`/`area_on=28.0 < 1000` & `0` 重测、`ct_live=0`）、`WINDOWS_STATIC_OK`；
    - `check (windows-latest)`（Job `152753236550`）：`native 137/137`、`js 134/134`、`wasm-gc 134/134`、`Windows COFF archive moonbit_init=1`、`C11_ROUNDTRIP_PASS tests=19`、`WINDOWS_HOST_PASS tests=24 bytes_rc=249/249 runtime_clean=1`（DirectWrite 零重塑形查询、24 步工作台一致与 100k 上界、真实 OS `CF_UNICODETEXT` `os_clip=3/5`、`AUTO` & `D3D11-WARP` 下划线像素 `ul_1x=108`/`ul_2x=432`、4K WARP 闪烁 `area_off=37.2`/`area_on=37.2 < 1000` & `0` 重测、跨界拖拽/`WM_CAPTURECHANGED`/`FocusTrap`/滚轮光标/`WM_MOUSELEAVE`、`dw_live=0`）。
    - 附加核实：`main` 合并推送触发的 Run `49604127568`（`headSha=d942662`）`ubuntu-latest`（`152755230293`）与 `windows-latest`（`152755230210`）亦已 `success`。
  - **`origin/main` 干净克隆独立复验**：在临时干净克隆 `_build/verify-cycle-8-main`（检出 `d942662e5d9e319d9057a62d717454073129626f`，验证后已清理）上独立运行：
    - `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh`（耗时 `18s`，退出码 `0`，零警告）：`native 137/137`、`js 134/134`、`wasm-gc 134/134`、`moonbit_init=1`、`C11_ROUNDTRIP_PASS tests=19 bytes_rc=135/135 runtime_clean=1`、`MACOS_HOST_PASS tests=24 bytes_rc=260/260 runtime_clean=1`、`WINDOWS_STATIC_OK`；
    - `bash scripts/test-native-host-gate.sh` 退出码 `0`；
    - 负向资格化验证：`PRISM_WINDOWS=required` 返回退出码 `1`，向 `platforms/macos/prism_macos_host.m` 注入 `NSTextField` 及向 `platforms/windows/prism_windows_host.cpp` 注入 `L"EDIT"` 均被门禁真实拦截返回退出码 `1`；
    - 严格 sanitizer 复核：`-std=c11 -Wall -Wextra -Werror -Wpedantic -fsanitize=address,undefined` C11 19/19 与 `-fobjc-arc -Wall -Wextra -Werror -fsanitize=address,undefined` macOS 24/24 全绿零错误；
    - 包 DAG、头文件与只读依赖校验：`src/` 依赖单向无环、根包 `src/moon.pkg` 零 native 依赖、`src/spine_native` 与 `platforms/shared` 零 OS 头文件、双端零禁用原生子控件、`.deps/{delta,layout,locus}` 均 `dirty=0`。
  - **全任务完备性核验**：3 条核心目标、8 条编号要求（全部承重，0 取舍）、3 份验收契约（`C-01..C-03`，残余 `0`）、6 条风险（`6/6` 已退休）、3 个里程碑（`3/3` 已完成）与硬预算（`$0 / $0`）全部满足；证据详见 `docs/native-ime-and-workspace-host/evidence/cycle-8/acceptance_verify.txt`。
- **逃逸与复发判断**：本圈 0 实现缺陷、0 验证缺口，无新增或复发缺陷。
- **阻塞判断**：无阻塞缺陷；任务终态判定为 **`已完成`**。

## 下一步要达成的结果

- **任务状态**：**已完成**（全部 3 个里程碑 `M-01..M-03` 已完成，全部 6 条风险 `R-01..R-06` 已退休，进度量 `未达成的编号要求项(down)` 归零为 `0`，全部交付代码已通过 PR `#4` 与三平台 CI 合入 `origin/main` `d942662` 并经独立干净克隆终验通过）。
- **交接主 agent 终态动作**：无需再派发工作者或独立评审；请主 agent 按任务规范补充 `retro.md` 终态总结、向用户报告、提交并同步 `docs/native-ime-and-workspace-host/` 终态文档至 `main` 后执行队列接力。

## 门禁

- **最终核验全部通过（残余 0）**：
  - `origin/main`（`d942662`）干净克隆：`PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh`（`18s`，退出码 `0`、`native 137/137`、`js 134/134`、`wasm-gc 134/134`、`moonbit_init=1`、`C11_ROUNDTRIP_PASS tests=19`、`MACOS_HOST_PASS tests=24`、`WINDOWS_STATIC_OK`、`.deps/*` 零污染）；
  - 门禁自测与负向验证：`bash scripts/test-native-host-gate.sh` 退出码 `0`、`PRISM_WINDOWS=required` 退出码 `1`、禁用控件注入（`NSTextField` / `L"EDIT"`）均退出码 `1`；
  - Sanitizer 复核：C11（`-Wpedantic -fsanitize=address,undefined`）19/19 与 macOS（`-fsanitize=address,undefined`）24/24 全绿；
  - 远端三平台 CI 与合入：PR `#4` `state == "MERGED"`，Run `49596902011` `ubuntu-latest`/`macos-latest`/`windows-latest` 三平台全 `success`（`C11 tests=19`、`MACOS tests=24`、`WINDOWS tests=24`、`dw_live=0`、`ct_live=0`、`bytes_rc` 配平、`runtime_clean=1`）。

## 工作者提案

（任务已于 `cycle=8` 终验通过，无后续工作者提案。）
