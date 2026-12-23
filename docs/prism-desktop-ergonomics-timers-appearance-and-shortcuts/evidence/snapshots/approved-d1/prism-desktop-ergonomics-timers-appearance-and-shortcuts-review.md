# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| REV-01 | d0 | blocking | C-01 | 违反 Task REQ-03 明文约束（核心目标 1 承重）：REQ-03 要求验证在 VirtualHost（三后端）、macOS 与 Windows 宿主帧循环中确定性触发、取消、作用域卸载自动清理与停泵；但设计第 2 节 REQ-03 确立方式、契约 C-01 人口/验收命令与 M-02/M-03/M-04 步划分均遗漏了 platforms/windows/test_windows_host.cpp 的 F-03 定时器帧循环回归（及 WINDOWS_STATIC_OK 符号校验与 windows-latest CI 核验），照此推进会在 M-02 放行后遗漏承重要求或于 M-04 触发跨里程碑返工。同类检查范围：REQ-01..REQ-07、C-01..C-03、M-01..M-04 跨平台测试覆盖。 | closed | d1: 已修：补齐第2节REQ-03确立方式、R-04/R-06、契约C-01与M-02/M-02.1/M-04的platforms/windows/test_windows_host.cpp F-03定时器帧循环回归（本机WINDOWS_STATIC_OK+M-04 windows-latest CI实测） |
| REV-02 | d0 | blocking | C-02 | 关键验证切片证据不一致/缺失，违反评审条件 3：1）设计第 1 节与 C-02 切片 1 引述 evidence/d0/baseline-gates.txt 为全 11 包 251/251 passed，但该文件第 47 行实为 Total tests: 1359, passed: 1220, failed: 0, unsupported: 139，且第 56-57 行 spine_native 符号审计命令实报错 No such file or directory（虽本评审亲跑核实全 11 包确为 251/251、audit-native-symbols.mjs 确为 moonbit_init=1 exported=57/57，但落盘证据与设计引述不符，验收者无法复核）；2）C-01 切片 2（199 项测试）无 evidence/d0/ 落盘文件；3）C-01/C-02 承诺 js 与 wasm-gc 10 同构包 moon test，但 d0 仅运行 moon check 未运行一次 js/wasm-gc 测试切片亦未标注未测风险。同类检查范围：evidence/d0/ 全部切片证据与 C-01..C-03 实测引述。 | closed | d1: 已修：重新运行干净切片落盘evidence/d1/baseline-and-slices.txt（11包native 251/251、5包native 199/199、4包js 127/127、4包wasm-gc 127/127、check-docs、check-rc-cleanup、spine_native符号审计57/57无报错）并同步第1/5/7节引述 |
| REV-03 | d0 | note | D-04 | WindowConfig::appearance 初始同步建议：当前 WindowConfig（src/app/facade.mbt:51）已含 appearance 字段，但 D-04 写 AppCore.window_appearance 初值固定为 System；实现时建议在 DesktopApp::open_window / AppSession / AppCore 向后兼容透传可选 appearance? : WindowAppearance，避免以 Dark 启动时首帧 effective_is_dark() 与原生窗口不一致；另 platforms/windows/prism_windows_host.cpp:6263 现仅在 ONSCREEN 模式初始化调用 win_apply_appearance，实现 F-04 时需保证 HEADLESS/ONSCREEN 均正确初始化并上报 SystemAppearanceChanged。 | note | |
| REV-04 | d0 | note | D-04 | C11 -Wmissing-field-initializers 与 macOS 菜单计数兼容提示：platforms/shared/test_c11_roundtrip.c:8816 以 6 字段位置初始化 prism_window_lifecycle_callbacks_t，M-03.2 扩展末尾字段时需同步更新全部既有初始化点以保持 -Wall -Wextra -Werror 零警告；另 D-02 段 2 在 performKeyEquivalent: 调用菜单匹配时需确保不破坏 test_macos_host.m 既有 menu_commands_dispatched 计数预期（已在 R-03 跟踪）。 | note | |


## 轮次 d0 评审结论（首次立项的评审）

- **结论**：`需要修订`（`design-round` 推进为 `1/3`，`status` 保持 `立项中`）
- **四项评审条件核验**：
  1. **阻塞问题**：不通过 — 存在 2 项未闭合阻塞问题（`REV-01`、`REV-02`）；另登记 2 项非阻塞注意事项（`REV-03`、`REV-04`）。
  2. **验收契约与编号要求确立方式**：部分通过 — `REQ-01`、`REQ-02`、`REQ-04`、`REQ-05`、`REQ-06`、`REQ-07` 与 `D-01`..`D-06` 核心技术方案经源码与命令核实成立（`line_end_offset`、`.deps/delta/src/time/virtual_clock.mbt`、`EVENT_TAG=32`、`src/widgets -> focus` 无环、四处 macOS 脚本 `-framework Cocoa` 对应关系、`last_key_handled` 在 `dispatch_event_only` 中的更新与保持均已复核）；但 `REQ-03` 的 Windows 宿主帧循环验证义务在 `C-01`、第 2 节及 `M-02`..`M-04` 中被遗漏（`REV-01`）。
  3. **真实切片运行、单位成本与估算**：不通过 — 虽 `carbon-uckeytranslate-probe.txt`（6/6）与 `symbol-audit-slice.txt`（`moonbit_init=1 exported=57/57`）真实有效且本评审亲跑确认 11 包 native 测试确为 `251/251`，但 `evidence/d0/baseline-gates.txt` 记录的却是 `1359` 测试（含 `139 unsupported`）及失败的 `find`/`nm` 报错，`C-01` 切片 2 未落盘，`js`/`wasm-gc` 同构 `moon test` 亦未在切片中实测或记为风险（`REV-02`）。
  4. **风险清单与竖切**：通过 — `R-01`、`R-02` 已在立项期退休，`R-03..R-06` 均有明确消除方式与分支，`M-01` 为合理竖切片并优先退休 `R-03`；`C = 7` 估算与 `0 美元` 硬预算分开列明。
- **修订通过门槛**：主 agent 在 `d1` 中先存 `design-d1` 快照，按账本逐项闭合 `REV-01` 与 `REV-02`（补齐 `REQ-03` Windows 宿主帧循环验证口径与计划、在 `evidence/d1/` 落盘干净一致的切片实测含 `native` 11 包与 `js`/`wasm-gc` 同构测试切片及正确符号审计输出并同步设计引述）后，重新提交首次立项的评审。


## 轮次 d1 评审结论（首次立项的评审）

- **结论**：`通过`（`status: 立项中 -> 实现中`，`design-round: 1/3`，已写放行基线快照 `approved-d1`，`next-step` 置为 `M-01.1`）
- **上轮未闭合项核验（`diff design-d1`）**：
  - `REV-01`（`blocking`，`C-01`）：**确认已闭合** — 设计第 2 节 `REQ-03` 确立方式、第 4 节 `R-04`/`R-06`、第 5 节 `C-01`（人口、信任基、验收命令、探索边界）及第 6 节 `M-02`/`M-02.1` 均已补齐 `platforms/windows/prism_windows_host.cpp` 定时器刷新协同、`platforms/windows/test_windows_host.cpp` `F-03` 帧循环回归（本机 `WINDOWS_STATIC_OK` + `M-04` `windows-latest` CI MSVC `-std:c++17 -W4 -WX` 实测）。
  - `REV-02`（`blocking`，`C-02`）：**确认已闭合** — `evidence/d1/baseline-and-slices.txt` 已干净落盘 `check-docs`（`DOCS_CHECK_PASS docs=4 links=81 scanned_files=164 root_pub=1 app_leaks=0`）、`check-rc-cleanup`（`24` 自检 + `files=40 audited_structs=29 closure_enums=2 violations=0 unknown=0`）、5 包 native 切片（`199/199`）、11 包 native 全量（`251/251`）、4 包 `js` 切片（`127/127`）、4 包 `wasm-gc` 切片（`127/127`）及 `spine_native` 符号审计（`moonbit_init=1 exported=57/57`，无报错），且第 1/5/7 节引述与原始证据完全一致。本评审已独立重跑 `check-docs.sh`、`check-rc-cleanup.sh --self-test && check-rc-cleanup.sh` 以及 4 包 `js` / `wasm-gc` 测试切片（均 `127/127 passed`）核实无误，并复核全部 4 处 macOS 构建脚本（`scripts/build-macos-app.sh`、`scripts/test-native-hosts.sh`、`scripts/test-external-app.sh`、`scripts/verify-clean-clone.sh`）确为 `-framework Cocoa` 对应点。
- **四项评审条件核验**：
  1. **阻塞问题**：通过 — 账本中无 `open` 阻塞问题（`REV-01`、`REV-02` 均已核实闭合；`REV-03`、`REV-04` 为非阻塞 `note`）。
  2. **验收契约与编号要求确立方式**：通过 — 三条核心目标对应 `C-01`、`C-02`、`C-03` 字段齐全，残余容忍均为 `0` 且与 Task「价值判断」一致；`REQ-01..REQ-07` 均写明确立方式，覆盖全部 B 类全称不变量与跨平台实测路径。
  3. **真实切片运行、单位成本与估算**：通过 — 每份契约均在真实切片上运行过并有完整计数、单位成本与可复核落盘证据（`evidence/d0/carbon-uckeytranslate-probe.txt` 与 `evidence/d1/baseline-and-slices.txt`）；未在 macOS 本机实测的 Windows MSVC 路径已列为风险 `R-04`/`R-06`；`C = 7` 引用历史实测单位成本与本任务切片耗时，与硬预算（`0 美元`）分开列明。
  4. **风险清单与竖切**：通过 — 立项期风险 `R-01`、`R-02` 已退休，`R-03..R-06` 均有明确消除方式与分支；`M-01` 为端到端竖切片并优先退休最高风险 `R-03`。
