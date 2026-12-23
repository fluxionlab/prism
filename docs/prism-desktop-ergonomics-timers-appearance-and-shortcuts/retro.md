# 运行记录：prism-desktop-ergonomics-timers-appearance-and-shortcuts

> `generated-by: orchestrated-task | template-sha256: b5f663485901 | generated-at: 2026-12-23`
> 执行环境说明：Antigravity（子角色通过 `invoke_subagent(TypeName: "self", Model: "inherit")` 派发，同一步续用与双工问答使用 `send_message`；执行环境不单独上报 token/费用，用量字段记「无」）。

## 立项 d0（主 agent）

- **角色与模型**：主 agent（Gemini 4 Neon / High）
- **结论**：完成任务文件生成与首次立项设计（七部分齐全，退休立项期风险 `R-01`、`R-02`，完成三份验收契约的真实切片实测），初始化状态头并准备派发独立评审（首次立项的评审）。
- **上轮预期核对**：首次立项，无上轮预期。
- **本轮预期与预计投入**：
  1. 独立评审在核验 `D-01..D-06`、`R-01..R-06`、`C-01..C-03` 与 `M-01..M-04` 后，能基于源码与 `evidence/d0/` 切片事实给出明确结论（无缺字段或未运行切片导致的阻塞）；预计投入 1 次只读独立评审调用（约 5–8 min）。
- **偏离说明**：无。
- **证据位置**：
  - `docs/prism-desktop-ergonomics-timers-appearance-and-shortcuts/prism-desktop-ergonomics-timers-appearance-and-shortcuts-task.md`
  - `docs/prism-desktop-ergonomics-timers-appearance-and-shortcuts/prism-desktop-ergonomics-timers-appearance-and-shortcuts.md`
  - `docs/prism-desktop-ergonomics-timers-appearance-and-shortcuts/evidence/d0/baseline-gates.txt`
  - `docs/prism-desktop-ergonomics-timers-appearance-and-shortcuts/evidence/d0/carbon-uckeytranslate-probe.txt`
  - `docs/prism-desktop-ergonomics-timers-appearance-and-shortcuts/evidence/d0/symbol-audit-slice.txt`
- **本轮用量**：无（付费验证 0 美元）
- **活动墙钟**：约 5 min
- **下一步**：派发独立评审执行「首次立项的评审」。


## 立项评审 d0（独立评审）

- **角色与模型**：独立评审（Gemini 4 Neon / High）
- **结论**：`需要修订`（`design-round: 0/3 -> 1/3`，`status: 立项中`）
- **上轮预期核对**：
  1. 「独立评审在核验 `D-01..D-06`、`R-01..R-06`、`C-01..C-03` 与 `M-01..M-04` 后，能基于源码与 `evidence/d0/` 切片事实给出明确结论（无缺字段或未运行切片导致的阻塞）」：**未命中** — 核验发现 2 项阻塞问题：`REV-01`（`REQ-03` Windows 宿主帧循环测试在 `C-01`/第 2 节/`M-02`..`M-04` 中缺失）与 `REV-02`（`evidence/d0/baseline-gates.txt` 与设计 `251/251` 引述矛盾且含失败 `nm` 输出、`C-01` 切片 2 未落盘、`js`/`wasm-gc` 未跑测试切片），详见 `docs/prism-desktop-ergonomics-timers-appearance-and-shortcuts/prism-desktop-ergonomics-timers-appearance-and-shortcuts-review.md`。
- **本轮预期与预计投入**：
  1. 主 agent 在 `d1` 存快照并按 `REV-01` 补齐 `REQ-03` Windows 宿主帧循环回归覆盖与风险登记；
  2. 主 agent 在 `d1` 按 `REV-02` 重跑并落盘干净一致的 `native`（11 包 `251/251`）、`C-01` 切片 2、`js`/`wasm-gc` 同构测试切片与 `spine_native.a` 符号审计输出，使 `d1` 独立评审一次通过；
  - 预计投入：1 轮主 agent 再设计（约 5–8 min）+ 1 轮独立评审（约 4–6 min）。
- **偏离说明**：无。
- **证据位置**：
  - `docs/prism-desktop-ergonomics-timers-appearance-and-shortcuts/prism-desktop-ergonomics-timers-appearance-and-shortcuts-review.md`（`REV-01`..`REV-04` 与 `d0` 结论）
  - 独立复核命令：`moon test --target native ./src ... ./src/spine_native`（`251/251 passed, 0 failed`）、`nm -g _build/native/release/build/fluxionlab/prism/spine_native/spine_native.a | ... audit-native-symbols.mjs`（`moonbit_init=1 exported=57/57`）及源码核验（`src/editor/state.mbt`、`src/editor/utf16.mbt`、`src/app/blueprint.mbt`、`src/app/facade.mbt`、`src/widgets/context_menu.mbt`、`.deps/delta/src/time/virtual_clock.mbt`、`platforms/macos/prism_macos_host.m`、`platforms/macos/prism_macos_menu.m`、`platforms/windows/prism_windows_host.cpp`、`platforms/shared/test_c11_roundtrip.c`）
- **本轮用量**：无（付费验证 0 美元）
- **活动墙钟**：约 4 min
- **下一步**：主 agent 进入「再设计」，存 `design-d1` 快照，闭合 `REV-01` 与 `REV-02` 后重新派发独立评审。

## 立项再设计 d1（主 agent）

- **角色与模型**：主 agent（Gemini 4 Neon / High）
- **结论**：已保存 `design-d1` 快照，按账本闭合全部 2 项阻塞问题（`REV-01`、`REV-02`），在 `evidence/d1/baseline-and-slices.txt` 落盘干净一致的三后端与符号审计切片实测，提交 `d1` 独立评审。
- **上轮预期核对**：
  1. `d0` 预期「独立评审给出明确结论（无缺字段或未运行切片导致的阻塞）」：**未命中**（`REV-01` 漏掉 `REQ-03` Windows 宿主帧循环测试覆盖，`REV-02` `evidence/d0/baseline-gates.txt` 未带显式包路径导致 1359/139 unsupported 且缺 `js`/`wasm-gc` 测试切片）。
- **本轮预期与预计投入**：
  1. 独立评审核验 `diff design-d1` 与 `evidence/d1/baseline-and-slices.txt` 后，确认 `REV-01`、`REV-02` 均已闭合且四项评审条件全部满足，给出 `通过` 结论并写入 `approved-d1` 与 `next-step: M-01.1`；预计投入 1 次只读独立评审调用（约 4–6 min）。
- **偏离说明**：无。
- **证据位置**：
  - `docs/prism-desktop-ergonomics-timers-appearance-and-shortcuts/evidence/snapshots/design-d1`
  - `docs/prism-desktop-ergonomics-timers-appearance-and-shortcuts/evidence/d1/baseline-and-slices.txt`
  - `docs/prism-desktop-ergonomics-timers-appearance-and-shortcuts/prism-desktop-ergonomics-timers-appearance-and-shortcuts-review.md`
- **本轮用量**：无（付费验证 0 美元）
- **活动墙钟**：约 3 min
- **下一步**：派发独立评审执行 `d1`「首次立项的评审」。


## 立项评审 d1（独立评审）

- **角色与模型**：独立评审（Gemini 4 Neon / High）
- **结论**：`通过`（`status: 立项中 -> 实现中`，`design-round: 1/3`，已写快照 `approved-d1`，`next-step` 置为 `M-01.1`）
- **上轮预期核对**：
  1. 主 agent `d1` 预期「独立评审核验 `diff design-d1` 与 `evidence/d1/baseline-and-slices.txt` 后，确认 `REV-01`、`REV-02` 均已闭合且四项评审条件全部满足，给出 `通过` 结论并写入 `approved-d1` 与 `next-step: M-01.1`」：**命中** — 证据见 `docs/prism-desktop-ergonomics-timers-appearance-and-shortcuts/prism-desktop-ergonomics-timers-appearance-and-shortcuts-review.md` `d1` 评审结论与独立重跑结果（`check-docs.sh`、`check-rc-cleanup.sh --self-test && check-rc-cleanup.sh`、4 包 `js`/`wasm-gc` 测试切片均 `127/127 passed`）。
- **本轮预期与预计投入**：
  1. `M-01.1` 完成后，`F-01` 三后端回归与 `F-02` 真实 `NSEvent` 回归（含既有 76 项 macOS 宿主测试零退化与四处脚本 `-framework Carbon` 同步）全绿，退休 `R-03`，进度量 `remaining_steps(down)` 推进至 `4`；
  2. `.mbti` 零漂移、`PRISM_C11=required PRISM_MACOS=required bash scripts/test-native-hosts.sh`、`check-docs.sh` 与 `check-rc-cleanup.sh` 全部零警告、零泄漏通过；
  - 预计投入：工作者 1 步（约 `20 min`）+ 独立验收 1 圈（约 `7 min`）。
- **偏离说明**：无。
- **证据位置**：
  - `docs/prism-desktop-ergonomics-timers-appearance-and-shortcuts/prism-desktop-ergonomics-timers-appearance-and-shortcuts-review.md`（`d1` 评审结论）
  - `docs/prism-desktop-ergonomics-timers-appearance-and-shortcuts/evidence/snapshots/approved-d1`
  - `docs/prism-desktop-ergonomics-timers-appearance-and-shortcuts/prism-desktop-ergonomics-timers-appearance-and-shortcuts-acceptance.md`
  - `docs/prism-desktop-ergonomics-timers-appearance-and-shortcuts/evidence/d1/baseline-and-slices.txt`
- **本轮用量**：无（付费验证 0 美元）
- **活动墙钟**：约 3 min
- **下一步**：主 agent 进入「派发一步」，派发工作者执行 `M-01.1`。

## 派发 M-01.1（主 agent）

- **派发对象与模型**：工作者 `M-01.1`（Gemini 4 Neon / High，Antigravity `invoke_subagent(TypeName: "self", Model: "inherit")`）
- **核实源码线索（交底）**：
  - `F-01`：`src/editor/state.mbt:829`（既有 `delete_to_line_start`）、`src/editor/view.mbt:2004`（既有 `TextEditorView::delete_to_line_start`）、`src/editor/utf16.mbt`（已有 `line_end_offset`）、`src/app/blueprint.mbt:370-480`（`AppCore::handle_editor_key_event`）、`src/focus/types.mbt:60-71`（`KeyCode::char` ASCII 小写规范化）。
  - `F-02`：`platforms/macos/prism_macos_host.m:549`（`macos_dispatch_ns_key_event`）、`817`（`PrismHostWindow::performKeyEquivalent:`）、`1489`（`PrismHostView::performKeyEquivalent:`）、`1500`（`keyDown:`）、`platforms/macos/prism_macos_menu.m:121`（`PrismMacosMenu::performKeyEquivalent:`，注意不要破坏 `test_macos_host.m` 既有 `menu_commands_dispatched` 与 7 项编辑优先断言）、四处 macOS 链接脚本（`scripts/build-macos-app.sh:555`、`scripts/test-native-hosts.sh:297`、`scripts/test-external-app.sh:1492`、`scripts/verify-clean-clone.sh:545`）。
  - 工具链 PATH：`export PATH="$HOME/.moon/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"`；更新 `.mbti` 统一跑 `bash scripts/update-mbti.sh`；落盘文件严禁含机器私有绝对路径。
- **本轮用量**：无
- **活动墙钟**：< 1 min
- **下一步**：等待工作者 `M-01.1` 完成实现、检查点提交与「工作者提案」后派发第 1 圈验收者。

## 答疑拍板 M-01.1（主 agent → 工作者 M-01.1）

- **工作者提问**：`platforms/macos/test_macos_host.m:8436` 原以 `Ctrl+A` 作未绑定 `Ctrl` 探针验证 `has_marked_text == 1` 时 `keyDown:` 经由 `NSTextInputContext` 路由并保持 marked 文本未提交；接入 `REQ-01` 后 `Ctrl+A` 触发 `move_line_start()` 收敛 marked 文本，询问采用方案 A（探针键改未绑定 `Ctrl+Q`，保持 `REQ-01` 语义对称）或方案 B（在 `handle_editor_key_event` 跳过 `has_marked_text`）。
- **主 agent 核查与回答**：核查 `platforms/macos/test_macos_host.m:8415-8465` 确认原测试仅借未绑定 `Ctrl` 键测 `NSTextInputContext` 路由分支。拍板采用**方案 A**并登记局部决定 `D-07`（未触及冻结项）：保持 `REQ-01` / `D-01` 完整语义，将 `test_macos_host.m:8436` 探针键改为未绑定 `Ctrl+Q`（`keyCode=0x0C`），继续严格验证 `has_marked_text == 1` 时 `Ctrl` 键经 `NSTextInputContext` 路由且 marked 文本保持直至 `ime_insert_text("你")` 提交。
- **本轮用量**：无；**活动墙钟**：< 1 min。

## 第 1 圈工作 M-01.1（工作者）

- **角色与模型**：工作者 `M-01.1`（Gemini 4 Neon / High）
- **结论**：完成 `M-01.1` 全部实现、自查与 `M-01` 全套验收命令验证，已提交检查点 `f5944c375bed2cfc21588a5c49424c3a4dbcc276` 并填写「工作者提案」（提议 `M-01` 标 `待审`）。
- **上轮预期核对**：不替代独立验收者裁定，由第 1 圈独立验收者对照 `approved-d1` 与 `f5944c3` 独立复核。
- **本轮预期与预计投入**：交付验收者第 1 圈独立复验（预计约 `7 min`）。
- **偏离说明**：无（`platforms/macos/test_macos_host.m:8436` 探针键调整已按主 agent 拍板 `D-07` 执行）。
- **证据位置**：
  - 检查点提交：`f5944c375bed2cfc21588a5c49424c3a4dbcc276`
  - `docs/prism-desktop-ergonomics-timers-appearance-and-shortcuts/evidence/cycle-1/moon-docs-rc.txt`
  - `docs/prism-desktop-ergonomics-timers-appearance-and-shortcuts/evidence/cycle-1/native-hosts.txt`
  - `docs/prism-desktop-ergonomics-timers-appearance-and-shortcuts/prism-desktop-ergonomics-timers-appearance-and-shortcuts-acceptance.md`（末尾「工作者提案」）
- **本轮用量**：无（付费验证 0 美元）
- **活动墙钟**：约 17 min
- **下一步**：交由主 agent 派发第 1 圈独立验收者对 `M-01.1`（提交 `f5944c3`）进行干净克隆独立复验。

## 派发第 1 圈验收（主 agent）

- **派发对象与模型**：验收者（第 1 圈，`Gemini 4 Neon / High`，Antigravity `invoke_subagent(TypeName: "self", Model: "inherit")`）
- **核实交付物**：检查点提交 `f5944c3` 已落库，`acceptance.md` 含「工作者提案」，流程目录零机器私有路径。
- **本轮用量**：无；**活动墙钟**：< 1 min。
- **下一步**：等待第 1 圈验收者于干净克隆完成独立复验并落盘结论。


## 第 1 圈验收 M-01.1（验收者）

- **角色与模型**：验收者（第 1 圈，`Gemini 4 Neon / High`）
- **结论**：`接受`（`M-01` 由 `待审` 标为 `已完成`，`milestones: 0/4 -> 1/4`，退休风险 `R-03`，`risks: 2/6 -> 3/6`，进度量 `remaining_steps(down): 5 -> 4`，`current-milestone: M-01 -> M-02`，`cycle: 0/7 -> 1/7`，`next-step` 推进至 `M-02.1`）
- **上轮预期核对（对照 `d1` 独立评审放行预期）**：
  1. 推进预期（`F-01` 三后端 0 警告全绿 + `F-02` macOS 既有宿主测试零退化与新增真实 `NSEvent` 回归全绿、退休 `R-03`、`remaining_steps` `5 -> 4`）：**命中** — 干净克隆独立复验 `native` 全 11 包 `253/253`、`js` `editor+app` `107/107`、`wasm-gc` `editor+app` `107/107`、`MACOS_HOST_PASS tests=100`（含 `m01_1_f02_perform_key_equiv_shift_punctuation_and_dedup` `sync` 与 `vsync_coalescing` 双模式及 `UCKeyTranslate`/ANSI 回退双路径、7 项编辑优先、`NSMenu` 优先、`Cmd+1..9`、`Cmd+Shift+[/]/=/-/;/`、`Ctrl+Shift+[`、`Cmd+H` 防重发与普通 `Shift+[` 文本输入）。
  2. 门禁预期（`.mbti` 零漂移、`test-native-hosts.sh`、`check-docs.sh`、`check-rc-cleanup.sh` 全部退出码 `0` 且零泄漏）：**命中** — 干净克隆实测全部 `exit 0`，`DOCS_CHECK_PASS docs=4 links=81 scanned_files=164 root_pub=1 app_leaks=0`，`RC_CLEANUP_PASS files=40 audited_structs=29 closure_enums=2 violations=0 unknown=0`，`moonbit_init=1 exported=57/57`，`C11_ROUNDTRIP_PASS tests=49`，`EXTERNAL_APP_INTEGRATION_PASS`（验证 `-framework Carbon` 跨脚本外部 `.app` 打包），四只读上游零污染。
  3. 投入核对：工作者 `~17 min`（预计 `20 min`），验收者 `~5 min`（预计 `7 min`），估算 `C = 7` 保持有效。
- **本轮预期与预计投入（第 2 圈 `M-02.1`）**：
  1. `src/app` 新增 `F-03` 定时器与防抖测试在 `native`/`js`/`wasm-gc` 三后端全部 0 警告通过（含销毁后 `is_strictly_clean() == true`），macOS `test_macos_host.m` 新增 `F-03` 唤醒/停泵回归通过，Windows `test_windows_host.cpp` 补齐 `F-03` 帧循环回归并通过 `WINDOWS_STATIC_OK`，退休 `R-04`，`remaining_steps(down)` 由 `4` 推进至 `3`；
  2. `moon fmt --check`、`update-mbti.sh` 零漂移、`check-docs.sh`、`check-rc-cleanup.sh --self-test && check-rc-cleanup.sh`（`violations=0 unknown=0`）与 `PRISM_C11=required PRISM_MACOS=required bash scripts/test-native-hosts.sh` 全部 `exit 0` 且零泄漏；
  - 预计投入：工作者 1 步（约 `20 min`）+ 独立验收 1 圈（约 `6–7 min`）。
- **缺陷检索行**：无（本圈无新增、复发或关闭实现缺陷）。
- **偏离说明**：无（`diff approved-d1` 核实仅增 `D-07`，未越过冻结项）。
- **证据位置**：
  - 核验提交：`f5944c375bed2cfc21588a5c49424c3a4dbcc276`
  - `docs/prism-desktop-ergonomics-timers-appearance-and-shortcuts/evidence/cycle-1/acceptance-clean-clone.txt`
  - `docs/prism-desktop-ergonomics-timers-appearance-and-shortcuts/prism-desktop-ergonomics-timers-appearance-and-shortcuts-acceptance.md`
- **本轮用量**：无（付费验证 0 美元）
- **活动墙钟**：约 5 min
- **下一步**：交由主 agent 派发工作者执行 `M-02.1`。

## 派发 M-02.1（主 agent）

- **派发对象与模型**：工作者 `M-02.1`（Gemini 4 Neon / High，Antigravity `invoke_subagent(TypeName: "self", Model: "inherit")`）
- **核实源码线索（交底）**：
  - `src/app/blueprint.mbt:716-779`（`AppCore::has_active_timers_or_animations`、`step_timers_and_animations_at_current_clock`、`advance_clock`）及 `src/app/session.mbt:1323,1912-1927`（`AppSession::advance_clock`、`has_active_timers_or_animations`）。
  - `scripts/check-rc-cleanup.sh:469,1139`：原生支持 `@delta.ScopedAction` / `@delta.ScopedCallback` / `@delta.ScopedCell`（传入 `owner=scope` 并在 `scope.on_cleanup` 与 `AppCore::dispose()` 中清理/置空）。
  - `src/spine_native/spine_native.mbt:1478`（既有 `clock_probe_root`）、`platforms/macos/test_macos_host.m:10207`、`platforms/windows/test_windows_host.cpp:10956`（均已有 `cfg.use_clock_probe = 1` 基础设施，可在不破坏既有断言前提下扩展 `F-03` 真宿主定时器/防抖/卸载清理/停泵回归，无需新增导出符号）。
  - `platforms/macos/prism_macos_host.m`（`macos_refresh_active_timers`、`macos_sync_vsync_driver`）与 `platforms/windows/prism_windows_host.cpp`（`win_refresh_active_timers`、`win_sync_vsync_timer`）：核查事件分发后是否刷新活跃定时器并驱动泵启停。
  - 工具链 PATH：`export PATH="$HOME/.moon/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"`；更新 `.mbti` 统一执行 `bash scripts/update-mbti.sh`；严禁在仓库文件中写入机器私有绝对路径。
- **本轮用量**：无；**活动墙钟**：< 1 min。
- **下一步**：等待工作者 `M-02.1` 完成实现、检查点提交与「工作者提案」后派发第 2 圈验收者。

## 第 2 圈工作 M-02.1（工作者）

- **角色与模型**：工作者 `M-02.1`（Gemini 4 Neon / High）
- **结论**：完成 `M-02.1` 全部实现、自查与 `M-02` 全套验收命令验证，已提交检查点 `311a29512324e0524b2be50607001003a51f6256` 并填写「工作者提案」（提议 `M-02` 标 `待审`）。
- **上轮预期核对**：不替代独立验收者裁定，由第 2 圈独立验收者对照 `approved-d1` 与 `311a295` 独立复核。
- **本轮预期与预计投入**：交付验收者第 2 圈独立复验（预计约 `6–7 min`）。
- **偏离说明**：无。
- **证据位置**：
  - 检查点提交：`311a29512324e0524b2be50607001003a51f6256`
  - `docs/prism-desktop-ergonomics-timers-appearance-and-shortcuts/evidence/cycle-2/moon-docs-rc.txt`
  - `docs/prism-desktop-ergonomics-timers-appearance-and-shortcuts/evidence/cycle-2/native-hosts.txt`
  - `docs/prism-desktop-ergonomics-timers-appearance-and-shortcuts/prism-desktop-ergonomics-timers-appearance-and-shortcuts-acceptance.md`（末尾「工作者提案」）
- **本轮用量**：无（付费验证 0 美元）
- **活动墙钟**：约 16 min
- **下一步**：交由主 agent 派发第 2 圈独立验收者对 `M-02.1`（提交 `311a295`）进行干净克隆独立复验。

## 派发第 2 圈验收（主 agent）

- **派发对象与模型**：验收者（第 2 圈，`Gemini 4 Neon / High`，Antigravity `invoke_subagent(TypeName: "self", Model: "inherit")`）
- **核实交付物**：检查点提交 `311a295` 已落库，`acceptance.md` 含「工作者提案」，流程目录零机器私有路径。
- **本轮用量**：无；**活动墙钟**：< 1 min。
- **下一步**：等待第 2 圈验收者于干净克隆完成独立复验并落盘结论。

## 第 2 圈验收 M-02.1（验收者）

- **角色与模型**：验收者（第 2 圈，`Gemini 4 Neon / High`）
- **结论**：`接受`（`M-02` 由 `待审` 标为 `已完成`，`milestones: 1/4 -> 2/4`，退休风险 `R-04`，`risks: 3/6 -> 4/6`，进度量 `remaining_steps(down): 4 -> 3`，`current-milestone: M-02 -> M-03`，`cycle: 1/7 -> 2/7`，`next-step` 推进至 `M-03.1`）
- **上轮预期核对（对照第 1 圈验收写下的第 2 圈预期）**：
  1. 推进预期（`src/app` 新增 `F-03` 定时器与防抖测试在三后端 0 警告通过含 `is_strictly_clean() == true`，macOS `test_macos_host.m` 新增 `F-03` 唤醒/停泵回归通过，Windows `test_windows_host.cpp` 补齐 `F-03` 帧循环回归并通过 `WINDOWS_STATIC_OK`，退休 `R-04`，`remaining_steps` `4 -> 3`）：**命中** — 干净克隆独立复验全 11 包 `native` `260/260`、`js` `app` `80/80`、`wasm-gc` `app` `80/80` 全部通过（含 6 项新增 `F-03` 单测/白盒 RC 测试与 200 轮长稳压测 `runtime_clean=true`）；macOS 实测 `MACOS_HOST_PASS tests=101` 含 `m02_1_f03_macos_user_timers_debouncer_scope_unmount_and_idle_pump (wait_skipped=13, idle_vsync=0)`；`platforms/windows/test_windows_host.cpp` 已补齐对称回归并接入 `main()` 与 `WINDOWS_STATIC_OK`。
  2. 门禁预期（`moon fmt --check`、`update-mbti.sh` 零漂移、`check-docs.sh`、`check-rc-cleanup.sh --self-test && check-rc-cleanup.sh` 零违例与 `PRISM_C11=required PRISM_MACOS=required bash scripts/test-native-hosts.sh` 全部 `exit 0` 且零泄漏）：**命中** — 干净克隆实测全部 `exit 0`，`DOCS_CHECK_PASS docs=4 links=81 scanned_files=166 root_pub=1 app_leaks=0`，`RC_CLEANUP_PASS files=41 audited_structs=31 closure_enums=2 violations=0 unknown=0`，`moonbit_init=1 exported=57/57`，`C11_ROUNDTRIP_PASS tests=49`，`MACOS_HOST_PASS tests=101 runtime_clean=1`，`WINDOWS_STATIC_OK`，`EXTERNAL_APP_INTEGRATION_PASS`，四只读上游零污染。
  3. 投入核对：工作者约 `16 min`（预计 `20 min`），验收者约 `5 min`（预计 `6–7 min`），估算 `C = 7` 持续有效。
- **本轮预期与预计投入（第 3 圈 `M-03.1`）**：
  1. `src/virtual`（`VirtualList`/`VirtualTable`/`VirtualTree` `scroll_index_into_view`）与 `src/widgets`（`ContextMenu` 键盘导航、高亮同步与 `FocusManager` 绑定）新增 `E-01`/`E-02` 回归测试在 `native`/`js`/`wasm-gc` 三后端全部 0 警告通过（含 `is_strictly_clean() == true`），进度量 `remaining_steps(down)` 由 `3` 推进至 `2`；
  2. `moon fmt --check ./src README.mbt.md`、`bash scripts/update-mbti.sh && git diff --exit-code -- 'src/**/pkg.generated.mbti'`、`bash scripts/check-docs.sh`、`bash scripts/check-rc-cleanup.sh --self-test && bash scripts/check-rc-cleanup.sh`（`violations=0 unknown=0`）与全 11 包 `native` 测试全部 `exit 0` 且四只读上游零污染；
  - 预计投入：工作者 1 步（约 `18–20 min`）+ 独立验收 1 圈（约 `5 min`）。
- **缺陷检索行**：无（本圈无新增、复发或关闭实现缺陷）。
- **偏离说明**：无（`diff approved-d1` 核实自第 1 圈以来无新增设计改动，未越过冻结项）。
- **证据位置**：
  - 核验提交：`311a29512324e0524b2be50607001003a51f6256`
  - `docs/prism-desktop-ergonomics-timers-appearance-and-shortcuts/evidence/cycle-2/acceptance-clean-clone.txt`
  - `docs/prism-desktop-ergonomics-timers-appearance-and-shortcuts/prism-desktop-ergonomics-timers-appearance-and-shortcuts-acceptance.md`
- **本轮用量**：无（付费验证 0 美元）
- **活动墙钟**：约 5 min
- **下一步**：交由主 agent 派发工作者执行 `M-03.1`。

## 派发 M-03.1（主 agent）

- **派发对象与模型**：工作者 `M-03.1`（Gemini 4 Neon / High，Antigravity `invoke_subagent(TypeName: "self", Model: "inherit")`）
- **核实源码线索（交底）**：
  - `E-01`：`src/virtual/virtual_list.mbt:1417,1647,1691,1700`、`src/virtual/virtual_table.mbt:874,1281,1347,1355`（注意 `VirtualTable` 有效视口高度为 `body_viewport_height()`）、`src/virtual/virtual_tree.mbt:1055,1233,1297,1305`（按 `visible_count()` 判界）。
  - `E-02`：`src/widgets/moon.pkg`（引入 `fluxionlab/prism/focus`，保持 11 包严格无环）、`src/widgets/context_menu.mbt:220-315,740-860,1036-1045`（`ActiveContextMenu` 与 `@delta.ScopedCallback`/`ScopedCell`）、`src/focus/pkg.generated.mbti`（`FocusManager::on_key` / `off_key` 与 `root()`，可支持可选 `target? : @focus.FocusId` 绑定）。
  - 注意：`M-03.1` 是 `M-03` 的第 1 步（`M-03` 保持 `开放`，待 `M-03.2` 完成 `F-04` 后标 `待审`）；统一运行 `bash scripts/update-mbti.sh`；严禁写入机器私有绝对路径。
- **本轮用量**：无；**活动墙钟**：< 1 min。
- **下一步**：等待工作者 `M-03.1` 完成实现、检查点提交与「工作者提案」后派发第 3 圈验收者。


## 第 3 圈工作 M-03.1（工作者）

- **角色与模型**：工作者 `M-03.1`（Gemini 4 Neon / High）
- **结论**：完成 `M-03.1`（`E-01` 虚拟容器 `scroll_index_into_view` 与 `E-02` `ContextMenu` 键盘导航及 `FocusManager` 绑定）全部实现、自查与受影响门禁验证，已提交检查点 `458973315ac82fc169715ac967a610c2b2a665a9` 并填写「工作者提案」（`M-03` 保持 `开放`，待 `M-03.2` 完成 `F-04` 后标 `待审`）。
- **上轮预期核对**：不替代独立验收者裁定，由第 3 圈独立验收者对照 `approved-d1` 与 `4589733` 独立复核。
- **本轮预期与预计投入**：交付验收者第 3 圈独立复验（预计约 `5 min`）。
- **偏离说明**：无。
- **证据位置**：
  - 检查点提交：`458973315ac82fc169715ac967a610c2b2a665a9`
  - `docs/prism-desktop-ergonomics-timers-appearance-and-shortcuts/evidence/cycle-3/moon-docs-rc.txt`
  - `docs/prism-desktop-ergonomics-timers-appearance-and-shortcuts/prism-desktop-ergonomics-timers-appearance-and-shortcuts-acceptance.md`（末尾「工作者提案」）
- **本轮用量**：无（付费验证 0 美元）
- **活动墙钟**：约 9 min
- **下一步**：交由主 agent 派发第 3 圈独立验收者对 `M-03.1`（提交 `4589733`）进行干净克隆独立复验。

## 派发第 3 圈验收（主 agent）

- **派发对象与模型**：验收者（第 3 圈，`Gemini 4 Neon / High`，Antigravity `invoke_subagent(TypeName: "self", Model: "inherit")`）
- **核实交付物**：检查点提交 `4589733` 已落库，`acceptance.md` 含「工作者提案」，流程目录零机器私有路径。
- **本轮用量**：无；**活动墙钟**：< 1 min。
- **下一步**：等待第 3 圈验收者于干净克隆完成独立复验并落盘结论。


## 第 3 圈验收 M-03.1（验收者）

- **角色与模型**：验收者（第 3 圈，`Gemini 4 Neon / High`）
- **结论**：`接受`（`M-03.1` 验收通过，`M-03` 保持 `开放`，`milestones: 2/4`，`risks: 4/6`，进度量 `remaining_steps(down): 3 -> 2`，`cycle: 2/7 -> 3/7`，`next-step` 推进至 `M-03.2`）
- **上轮预期核对（对照第 2 圈验收写下的第 3 圈预期）**：
  1. 推进预期（`src/virtual` `scroll_index_into_view` 与 `src/widgets` `ContextMenu` 键盘导航、高亮同步及 `FocusManager` 绑定新增 `E-01`/`E-02` 回归在 `native`/`js`/`wasm-gc` 三后端全部 0 警告通过含 `is_strictly_clean() == true`，`remaining_steps` `3 -> 2`）：**命中** — 干净克隆独立复验 `native` 全 11 包 `266/266`、`js` 全 10 同构包 `262/262`（受影响 3 包 `virtual`/`widgets`/`app` `151/151`）、`wasm-gc` 全 10 同构包 `262/262`（受影响 3 包 `151/151`）全部 0 警告通过，覆盖全部变高/超高/零视口/越界/展开折叠/鼠标悬停与键盘高亮联动/空与全禁用菜单/`FocusManager` 绑定与双路径卸载清理且均通过 `is_strictly_clean() == true`。
  2. 门禁预期（`moon fmt --check`、`update-mbti.sh` 零漂移、`check-docs.sh`、`check-rc-cleanup.sh --self-test && check-rc-cleanup.sh` 零违例与全 11 包 `native` 测试全部 `exit 0` 且四只读上游零污染）：**命中** — 干净克隆实测全部 `exit 0`，`FMT_OK`、`MBTI_OK`（`virtual` +3、`widgets` +6 均 100% 向后兼容）、`DOCS_CHECK_PASS docs=4 links=81 scanned_files=166 root_pub=1 app_leaks=0`、`RC_CLEANUP_PASS files=41 audited_structs=31 closure_enums=2 violations=0 unknown=0`，四只读上游零污染，私有路径零泄漏。
  3. 投入核对：工作者约 `9 min`（预计 `18–20 min`），验收者约 `4 min`（预计 `5 min`），估算 `C = 7` 持续有效。
- **本轮预期与预计投入（第 4 圈 `M-03.2`）**：
  1. `F-04` 在 `src/wire`（`SystemAppearanceChanged` 8B 对齐正负向编解码）、`src/app`（`SetWindowAppearance` 与响应式 `system_is_dark()`/`effective_is_dark()`/`window_appearance()` 及 `VirtualHost`/`MultiWindowVirtualHost` 注入）、`src/spine_native` + `platforms/shared`（v1/v2 兼容生命周期表与 C11 往返测试）、`platforms/macos`（单窗/多窗口热切与 `viewDidChangeEffectiveAppearance` 真宿主回归）与 `platforms/windows`（生命周期热切与 `WM_SETTINGCHANGE` 同步及对称回归通过 `WINDOWS_STATIC_OK`）全栈落地，退休风险 `R-05`，`M-03` 标 `已完成`，`remaining_steps(down)` 由 `2` 推进至 `1`；
  2. `moon fmt --check`、`update-mbti.sh` 零漂移、`check-docs.sh`、`check-rc-cleanup.sh --self-test && check-rc-cleanup.sh`（`violations=0 unknown=0`）、全 11 包 `native` 与全 10 同构包 `js`/`wasm-gc` `--deny-warn` 测试及 `PRISM_C11=required PRISM_MACOS=required bash scripts/test-native-hosts.sh` 全部 `exit 0` 且零泄漏、四只读上游零污染；
  - 预计投入：工作者 1 步（约 `25–30 min`）+ 独立验收 1 圈（约 `6–8 min`）。
- **缺陷检索行**：无（本圈无新增、复发或关闭实现缺陷）。
- **偏离说明**：无（`diff approved-d1` 核实自第 2 圈以来无新增设计改动，未越过冻结项）。
- **证据位置**：
  - 核验提交：`458973315ac82fc169715ac967a610c2b2a665a9`
  - `docs/prism-desktop-ergonomics-timers-appearance-and-shortcuts/evidence/cycle-3/acceptance-clean-clone.txt`
  - `docs/prism-desktop-ergonomics-timers-appearance-and-shortcuts/prism-desktop-ergonomics-timers-appearance-and-shortcuts-acceptance.md`
- **本轮用量**：无（付费验证 0 美元）
- **活动墙钟**：约 4 min
- **下一步**：交由主 agent 派发工作者执行 `M-03.2`。

## 派发 M-03.2（主 agent）

- **派发对象与模型**：工作者 `M-03.2`（Gemini 4 Neon / High，Antigravity `invoke_subagent(TypeName: "self", Model: "inherit")`）
- **核实源码线索（交底）**：
  - `src/wire/types.mbt` / `src/wire/codec.mbt`、`platforms/shared/prism_wire.h:70` / `prism_wire.c`：当前末个事件标签为 `EVENT_TAG_CHILD_POPUP_DISMISS_REQUESTED = 31`，新增 `EVENT_TAG_SYSTEM_APPEARANCE_CHANGED = 32`（56 字节小端 8B 对齐固定包）。
  - `src/app/blueprint.mbt:38,945-1060`、`src/app/facade.mbt:51,219`、`src/app/session.mbt`、`src/app/desktop_runtime.mbt`、`src/app/virtual_host.mbt`：`WindowAppearance`（`System | Light | Dark`）与 `WindowConfig::appearance` 已存在，可向后兼容透传可选 `appearance? : WindowAppearance`（默认 `System`）保证首帧 `effective_is_dark()` 一致，且单窗覆写 `Dark`/`Light` 绝不污染 `system_is_dark()`。
  - `src/spine_native/spine_abi.h:18,43-45,447-456`、`src/spine_native/spine_stub.c:567`、`src/spine_native/spine_native.mbt:135,1854,2154`（`wake_lifecycle_probe_root`）、`platforms/shared/prism_spine_bridge.h:54-61`、`platforms/shared/prism_spine_bridge.c:827,1317`、`platforms/shared/test_c11_roundtrip.c:8812,9657`（注意这两处位置初始化 `prism_window_lifecycle_callbacks_t` 需同步更新防 `-Wmissing-field-initializers`）。
  - `platforms/macos/prism_macos_host.m:5504,6892,7857,8282` 与 `platforms/macos/prism_macos_app.m:549,887`：延迟生命周期队列加 `PRISM_MACOS_DEFERRED_SET_WINDOW_APPEARANCE`；`PrismHostView` 加 `viewDidChangeEffectiveAppearance` 并基于系统真实有效外观（`[NSApp effectiveAppearance]` / `SYSTEM` 下视图有效外观）去重派发 `SystemAppearanceChanged`。
  - `platforms/windows/prism_windows_host.cpp:2034,6263,6896`（注意第 6263 行原仅在 `ONSCREEN` 调 `win_apply_appearance`，需保证 `HEADLESS`/`ONSCREEN` 均正确初始化并上报 `SystemAppearanceChanged`；补齐 `prism_bridge_window_set_lifecycle_callbacks` 与 `WM_SETTINGCHANGE` `ImmersiveColorSet` 处理，严守 MSVC `-std:c++17 -W4 -WX` 零警告习惯）与 `platforms/windows/test_windows_host.cpp`、`scripts/test-native-hosts.sh`（`WINDOWS_STATIC_OK`）。
  - 工具链 PATH：`export PATH="$HOME/.moon/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"`；统一跑 `bash scripts/update-mbti.sh`；严禁在仓库文件中写入机器私有绝对路径。
- **本轮用量**：无；**活动墙钟**：< 1 min。
- **下一步**：等待工作者 `M-03.2` 完成实现、检查点提交与「工作者提案」（并标 `M-03` `待审`）后派发第 4 圈验收者。

## 第 4 圈工作 M-03.2（工作者）

- **角色与模型**：工作者 `M-03.2`（Gemini 4 Neon / High）
- **结论**：完成 `M-03.2`（`F-04` 运行时窗口外观热切与系统有效深浅色双向同步全栈实现及回归）与 `M-03` 全套验收命令验证，已提交检查点 `1fa516667bf5fa8e2eb69ce83a48050185dacdc8` 并填写「工作者提案」（提议 `M-03` 标 `待审`，退休 `R-05`）。
- **上轮预期核对**：不替代独立验收者裁定，由第 4 圈独立验收者对照 `approved-d1` 与 `1fa5166` 独立复核。
- **本轮预期与预计投入**：交付验收者第 4 圈独立复验（预计约 `6–8 min`）。
- **偏离说明**：无。
- **证据位置**：
  - 检查点提交：`1fa516667bf5fa8e2eb69ce83a48050185dacdc8`
  - `docs/prism-desktop-ergonomics-timers-appearance-and-shortcuts/evidence/cycle-4/moon-docs-rc.txt`
  - `docs/prism-desktop-ergonomics-timers-appearance-and-shortcuts/evidence/cycle-4/native-hosts.txt`
  - `docs/prism-desktop-ergonomics-timers-appearance-and-shortcuts/prism-desktop-ergonomics-timers-appearance-and-shortcuts-acceptance.md`（末尾「工作者提案」）
- **本轮用量**：无（付费验证 0 美元）
- **活动墙钟**：约 18 min
- **下一步**：交由主 agent 派发第 4 圈独立验收者对 `M-03.2` / `M-03`（提交 `1fa5166`）进行干净克隆独立复验。

## 派发第 4 圈验收（主 agent）

- **派发对象与模型**：验收者（第 4 圈，`Gemini 4 Neon / High`，Antigravity `invoke_subagent(TypeName: "self", Model: "inherit")`）
- **核实交付物**：检查点提交 `1fa5166` 已落库，`acceptance.md` 含「工作者提案」，流程目录零机器私有路径。
- **本轮用量**：无；**活动墙钟**：< 1 min。
- **下一步**：等待第 4 圈验收者于干净克隆完成独立复验并落盘结论。


## 第 4 圈验收 M-03.2 / M-03（验收者）

- **角色与模型**：验收者（第 4 圈，`Gemini 4 Neon / High`）
- **结论**：`接受`（`M-03` 由 `待审` 标为 `已完成`，`milestones: 2/4 -> 3/4`，退休风险 `R-05`，`risks: 4/6 -> 5/6`，进度量 `remaining_steps(down): 2 -> 1`，`current-milestone: M-03 -> M-04`，`cycle: 3/7 -> 4/7`，`next-step` 推进至 `M-04.1`）
- **上轮预期核对（对照第 3 圈验收写下的第 4 圈预期）**：
  1. 推进预期（`F-04` 在 `src/wire`、`src/app`、`src/spine_native`、`platforms/{shared,macos,windows}` 全栈落地并补齐三后端、C11 v1/v2 往返、macOS 真宿主与 Windows 宿主回归，退休 `R-05`，`M-03` 标 `已完成`，`remaining_steps` `2 -> 1`）：**命中** — 干净克隆独立复验全 11 包 `native` `269/269`、全 10 同构包 `js` `265/265`、`wasm-gc` `265/265`、`C11_ROUNDTRIP_PASS tests=50`（含 `m03_2_f04_system_appearance_wire_and_v1_v2_lifecycle_compat` v1/v2 兼容、6 回调 18/18 及 `set_window_appearance` 9/9 重入守卫）、`MACOS_HOST_PASS tests=102 runtime_clean=1`（含 `m03_2_f04_macos_appearance_hot_switch_multiwindow_and_effective_appearance` 单窗与 `prism_macos_app_t` 多窗热切隔离）与 `WINDOWS_STATIC_OK` 全部通过（且源码逐行审读确认 Windows 宿主 `HEADLESS`/`ONSCREEN` 初始化、5 处 post-dispatch 延迟排空与 `WM_SETTINGCHANGE` 处理符合 MSVC `-std:c++17 -W4 -WX` 规范）。
  2. 门禁预期（`moon fmt --check`、`update-mbti.sh` 零漂移、`check-docs.sh`、`check-rc-cleanup.sh --self-test && check-rc-cleanup.sh` 零违例、三后端测试及 `PRISM_C11=required PRISM_MACOS=required bash scripts/test-native-hosts.sh` 全部 `exit 0` 且零泄漏、四只读上游零污染）：**命中** — 干净克隆实测全部 `exit 0`，`FMT_OK`、`MBTI_OK`、`DOCS_CHECK_PASS docs=4 links=81 scanned_files=167 root_pub=1 app_leaks=0`、`RC_CLEANUP_PASS files=41 audited_structs=31 closure_enums=2 violations=0 unknown=0`、`moonbit_init=1 exported=57/57`、`ENDURANCE_200_C11_PASS`（250 轮）、`MACOS_DEMO_SMOKE_PASS` 双模式、`EXTERNAL_APP_INTEGRATION_PASS`，四只读上游零污染；首趟跑 `test_macos_host` 时既有 onscreen 测试 `req07` 150ms `run_loop` 受交互桌面鼠标经过 `NSTrackingActiveAlways` 窗口触发 3+4 次 noop commit（0 绘制、0 闪烁），随后 4 次独立干净克隆运行（全量 `test-native-hosts.sh` 1 次 + 连续 3 次 `test_macos_host` `bytes_rc=9104/9104` 恒定）4/4 全绿，确认为交互桌面光标干扰而非代码缺陷。
  3. 投入核对：工作者约 `18 min`（预计 `25–30 min`），验收者约 `9 min`（含稳定复测，预计 `6–8 min`），估算 `C = 7` 持续有效（当前推进后 `cycle = 4/7`，仅剩最终步 `M-04.1`）。
- **本轮预期与预计投入（第 5 圈 `M-04.1`）**：
  1. 分支合并最新 `origin/main` 并通过全量本机门禁与 `verify-clean-clone.sh` 后推 PR，GitHub Actions `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台 CI 100% 绿色通过并合入 `origin/main`，独立验收者在 `origin/main` 干净克隆复验 `bash scripts/verify-clean-clone.sh` 通过，退休 `R-06`，`M-04` 标为 `已完成`，`remaining_steps(down)` 由 `1` 推进至 `0` 且任务终态为 `已完成`；
  2. `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh`、`check-docs.sh`、`check-rc-cleanup.sh --self-test && check-rc-cleanup.sh`、`test-external-app.sh`、`verify-clean-clone.sh` 与三平台远程 CI 全部 `exit 0`（`violations=0 unknown=0`、`moonbit_init=1 exported=57/57`、零泄漏、零机器私有路径、四只读上游零污染）；
  - 预计投入：工作者 1 步（约 `15–25 min`，含三平台 CI 等待）+ 独立验收 1 圈（约 `6–8 min`）。
- **缺陷检索行**：无（本圈无新增、复发或关闭实现缺陷）。
- **偏离说明**：无（`diff approved-d1` 核实自第 3 圈以来零新增设计改动，未越过冻结项）。
- **证据位置**：
  - 核验提交：`1fa516667bf5fa8e2eb69ce83a48050185dacdc8`
  - `docs/prism-desktop-ergonomics-timers-appearance-and-shortcuts/evidence/cycle-4/acceptance-clean-clone.txt`
  - `docs/prism-desktop-ergonomics-timers-appearance-and-shortcuts/prism-desktop-ergonomics-timers-appearance-and-shortcuts-acceptance.md`
- **本轮用量**：无（付费验证 0 美元）
- **活动墙钟**：约 9 min
- **下一步**：交由主 agent 派发工作者执行 `M-04.1`。

## 派发 M-04.1（主 agent）

- **派发对象与模型**：工作者 `M-04.1`（Gemini 4 Neon / High，Antigravity `invoke_subagent(TypeName: "self", Model: "inherit")`）
- **核实线索（交底）**：
  - 按任务特定说明执行完整 `origin/main` 合并与 PR 闭环：
    1. `git fetch origin && git merge --no-edit origin/main`（禁止 rebase）；
    2. 本机运行 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`bash scripts/check-rc-cleanup.sh --self-test && bash scripts/check-rc-cleanup.sh`、`bash scripts/test-external-app.sh` 与 `bash scripts/verify-clean-clone.sh`（注意勿将 `docs/prism-desktop-ergonomics-timers-appearance-and-shortcuts/` 误提交进功能 PR，终态流程记录由主 agent 终态统一提交推送）；
    3. `git push -u origin prism-desktop-ergonomics-timers-appearance-and-shortcuts` → `gh pr create --base main --head prism-desktop-ergonomics-timers-appearance-and-shortcuts --fill`；
    4. 等待检查注册：`until [ "$(gh pr checks prism-desktop-ergonomics-timers-appearance-and-shortcuts --json name --jq 'length' 2>/dev/null || echo 0)" -gt 0 ]; do sleep 3; done`（严禁直接 `until gh pr checks`）→ `gh pr checks prism-desktop-ergonomics-timers-appearance-and-shortcuts --watch`；
    5. 若远程三平台任一平台报编译警告/测试失败，当步修复、提交、本地复核、重推并等待三平台 100% 全绿；
    6. 三平台全绿后执行 `gh pr merge prism-desktop-ergonomics-timers-appearance-and-shortcuts --merge`（不加 `--delete-branch`），保存证据到 `evidence/cycle-5/` 并标 `M-04` `待审`。
  - 严禁在任何写入仓库的文件中出现机器私有绝对路径。
- **本轮用量**：无；**活动墙钟**：< 1 min。
- **下一步**：等待工作者 `M-04.1` 完成三平台 CI 全绿与 PR 合入 `main` 后，派发第 5 圈独立验收者在 `origin/main` 干净克隆上终验。

## 第 5 圈工作 M-04.1（工作者）

- **角色与模型**：工作者 `M-04.1`（Gemini 4 Neon / High）
- **结论**：完成 `M-04.1` 全部本机门禁、`verify-clean-clone.sh`、PR `#18` 三平台 GitHub Actions CI 100% 全绿与 `gh pr merge --merge` 合入 `origin/main`（合并提交 `8e49699a73af45cd4307ca2dc762ec0e34c3712d`），已在 `acceptance.md` 末尾填写「工作者提案」（提议 `M-04` 标 `待审`，退休 `R-06`）。期间远程 `windows-latest` CI 实测暴露 2 项问题并当步定位修复提交：
  1. `f10e875`：`platforms/windows/test_windows_host.cpp` `test_m03_2_f04_windows_appearance_hot_switch_wm_settingchange_and_dedup` 在 `host` 仍存活时销毁并发窗口 `w2` 误断言 `d2.is_strictly_clean == 1`（应为 `d2.is_window_strictly_clean == 1` 与 `d2.delta_clean == 0`），修复后 `WINDOWS_HOST_PASS tests=84` 零警告零泄漏全绿；
  2. `98044a3`：`platforms/windows/prism_windows_host.cpp` 与 `platforms/macos/prism_macos_host.m` 烟测退出条件在启用光标闪烁且 `smoke_target_frames >= 3` 时未要求 `backing_draw_count >= 3`，导致 `test-external-app.sh` 打包 `.exe` 烟测偶发因启动 2 次空帧早退仅 `dxgi_present_frames=2 < 3`，双端对称补齐后三平台 CI（run `51366965160`）100% 全绿。
- **上轮预期核对**：不替代独立验收者裁定，由第 5 圈独立验收者在 `origin/main`（`8e49699`）干净克隆上独立复验 `bash scripts/verify-clean-clone.sh` 与三平台 CI 状态。
- **本轮预期与预计投入**：交付第 5 圈独立验收者在 `origin/main` 干净克隆完成终验（预计约 `6–8 min`）。
- **偏离说明**：无。
- **证据位置**：
  - 分支检查点提交：`f10e87579d60211b38da1e5d267c222401c8a2ee`、`98044a3e230998d6f1e06c02fc5af8646d29116c`
  - PR `#18`：`https://github.com/fluxionlab/prism/pull/18`；合并提交：`8e49699a73af45cd4307ca2dc762ec0e34c3712d`
  - `docs/prism-desktop-ergonomics-timers-appearance-and-shortcuts/evidence/cycle-5/ci.log`
  - `docs/prism-desktop-ergonomics-timers-appearance-and-shortcuts/evidence/cycle-5/check-docs.log`
  - `docs/prism-desktop-ergonomics-timers-appearance-and-shortcuts/evidence/cycle-5/check-rc-cleanup.log`
  - `docs/prism-desktop-ergonomics-timers-appearance-and-shortcuts/evidence/cycle-5/test-external-app.log`
  - `docs/prism-desktop-ergonomics-timers-appearance-and-shortcuts/evidence/cycle-5/verify-clean-clone.log`
  - `docs/prism-desktop-ergonomics-timers-appearance-and-shortcuts/evidence/cycle-5/pr-ci-merge.txt`
  - `docs/prism-desktop-ergonomics-timers-appearance-and-shortcuts/prism-desktop-ergonomics-timers-appearance-and-shortcuts-acceptance.md`（末尾「工作者提案」）
- **本轮用量**：无（付费验证 0 美元）
- **活动墙钟**：约 58 min
- **下一步**：交由主 agent 派发第 5 圈独立验收者在 `origin/main`（`8e49699`）干净克隆上完成终验。

## 派发第 5 圈验收（主 agent）

- **派发对象与模型**：验收者（第 5 圈 / 终验，`Gemini 4 Neon / High`，Antigravity `invoke_subagent(TypeName: "self", Model: "inherit")`）
- **核实交付物**：分支最新提交 `98044a3`，`origin/main` 已含合并提交 `8e49699`（PR #18），`acceptance.md` 含「工作者提案」，流程目录零机器私有路径。
- **本轮用量**：无；**活动墙钟**：< 1 min。
- **下一步**：等待第 5 圈独立验收者在 `origin/main` 干净克隆上完成终验复核并落盘终态结论。


## 第 5 圈终验 M-04.1 / M-04（验收者）

- **角色与模型**：验收者（第 5 圈 / 终验，`Gemini 4 Neon / High`）
- **结论**：`已完成`（`M-04` 标为 `已完成`，`milestones: 3/4 -> 4/4`，退休最终风险 `R-06`，`risks: 5/6 -> 6/6`，进度量 `remaining_steps(down): 1 -> 0`，`cycle: 4/7 -> 5/7`，`status: 实现中 -> 已完成`，`next-step` 置为终态）
- **上轮预期核对（对照第 4 圈验收写下的第 5 圈预期）**：
  1. 推进预期（合并 `origin/main` 并通过全量本机门禁与 `verify-clean-clone.sh` 后推 PR，GitHub Actions `ubuntu-latest`/`macos-latest`/`windows-latest` 三平台 CI 100% 全绿并合入 `origin/main`，独立验收者在 `origin/main` 干净克隆复验 `bash scripts/verify-clean-clone.sh` 通过，退休 `R-06`，`M-04` 标 `已完成`，`remaining_steps` `1 -> 0` 且任务终态 `已完成`）：**命中** — 独立核实 PR `#18`（`98044a3`）在 Run `51366965160` 中三平台 `3/3 SUCCESS`（`windows-latest` MSVC `-std:c++17 -W4 -WX` 通过 `WINDOWS_HOST_PASS tests=84` 含 `m02_1_f03`/`m03_2_f04`、`WINDOWS_DEMO_SMOKE_PASS` 双模式与 `EXTERNAL_APP_WINDOWS_PASS`；`ubuntu-latest` 与 `macos-latest` 全部通过），已合入 `origin/main`（`8e49699a73af45cd4307ca2dc762ec0e34c3712d`，`git diff 98044a3 origin/main` 为空），且在 `origin/main` 干净克隆独立复验 `PRISM_C11=required PRISM_MACOS=required bash scripts/verify-clean-clone.sh` 一次通过（`CLEAN_CLONE_VERIFY_PASS moonbit_init=1 exported=57/57 c11=pass macos=pass`）。
  2. 门禁预期（`ci.sh`、`check-docs.sh`、`check-rc-cleanup.sh --self-test && check-rc-cleanup.sh`、`test-external-app.sh`、`verify-clean-clone.sh` 与三平台远程 CI 全部 `exit 0`、`violations=0 unknown=0`、`moonbit_init=1 exported=57/57`、零泄漏、零机器私有路径、四只读上游零污染）：**命中** — `origin/main` 干净克隆实测 `DOCS_CHECK_PASS docs=4 links=81 scanned_files=167 root_pub=1 app_leaks=0`、`RC_CLEANUP_SELF_TEST_PASS cases=24`、`RC_CLEANUP_PASS files=41 audited_structs=31 closure_enums=2 violations=0 unknown=0`、`native 269/269`、`js 265/265`、`wasm-gc 265/265`、`C11_ROUNDTRIP_PASS tests=50`、`MACOS_HOST_PASS tests=102`、`WINDOWS_STATIC_OK`、`EXTERNAL_APP_INTEGRATION_PASS os=Darwin moonbit_init=1 exported=57/57 extra_exports=moonbit_init=1 exported=60/60`、`CUSTOM_ROOT_C11_PASS`、`CUSTOM_ROOT_MACOS_PASS`、`REAL_PRIVATE_PATHS=0`、四只读上游零污染、全仓 `.mbti` 100% 向后兼容。
  3. 投入核对：工作者约 `58 min`（高于预计 `15–25 min`，原因为 3 轮 GitHub Actions 三平台 CI 队列等待及定位修复 2 项 `windows-latest` CI 实测问题 `f10e875`/`98044a3`），验收者约 `5 min`（预计 `6–8 min`）；全任务共耗时 `5` 圈（低于估算 `C = 7`）。
- **本轮预期与预计投入**：任务已达终态 `已完成`，无后续执行圈。
- **缺陷检索行**：无（本圈无未闭合实现缺陷；`M-04.1` 工作者在推 PR 阶段经 `windows-latest` CI 捕获并当步修复的 `f10e875` 与 `98044a3` 均已在终验中对抗核实且三平台全绿通过）。
- **偏离说明**：无（`diff approved-d1` 核实自第 4 圈以来无新增设计改动，未越过冻结项）。
- **证据位置**：
  - 终验提交：`origin/main = 8e49699a73af45cd4307ca2dc762ec0e34c3712d`（PR `#18`：`https://github.com/fluxionlab/prism/pull/18`，分支头 `98044a3e230998d6f1e06c02fc5af8646d29116c`，CI Run `51366965160`）
  - `docs/prism-desktop-ergonomics-timers-appearance-and-shortcuts/evidence/cycle-5/acceptance-origin-main-clean-clone.txt`
  - `docs/prism-desktop-ergonomics-timers-appearance-and-shortcuts/prism-desktop-ergonomics-timers-appearance-and-shortcuts-acceptance.md`
- **本轮用量**：无（付费验证 0 美元）
- **活动墙钟**：约 5 min
- **下一步**：交由主 agent 按「运行记录」补充任务终止总结，核验 `bash scripts/check-docs.sh` 与 `git status --porcelain` 干净后，按任务特定说明将终态记录提交并同步至 `origin/main`。

---

## 任务终止总结（主 agent）

- **终止状态与原因**：`已完成` — 全部 6 项桌面框架能力（`F-01`、`F-02`、`F-03`、`F-04`、`E-01`、`E-02`）及全部 7 项编号要求（`REQ-01..REQ-07`）100% 交付，PR `#18`（`https://github.com/fluxionlab/prism/pull/18`）在 GitHub Actions `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台 CI（Run `51366965160`）100% `SUCCESS` 后以 `--merge` 合入 `origin/main`（合并提交 `8e49699a73af45cd4307ca2dc762ec0e34c3712d`），并由第 5 圈独立验收者在 `origin/main` 独立临时干净克隆上复验 `PRISM_C11=required PRISM_MACOS=required bash scripts/verify-clean-clone.sh` 一次通过（`CLEAN_CLONE_VERIFY_PASS moonbit_init=1 exported=57/57 c11=pass macos=pass`）。
- **立项轮数、圈数与各里程碑最终状态**：
  - 立项轮数：`design-round = 1/3`（`d0` 需要修订 → `d1` 通过并留存放行快照 `approved-d1`）。
  - 实现与验收圈数：`cycle = 5/7`（初始估算 `C = 7`，实际 5 圈全部首验一次通过收口，无返工、无运行期复评）。
  - 里程碑最终状态：`M-01` 已完成、`M-02` 已完成、`M-03` 已完成、`M-04` 已完成（`4/4`）；风险 `R-01..R-06` 全部 `已退休`（`6/6`）。
- **预期核对命中情况**：
  - 立项阶段：2 条预期（`d0` 未命中、`d1` 命中，`1/2`）。
  - 实现与验收阶段（`c = 1..5`）：共 10 条可二元判定预期（每圈推进预期 + 门禁预期各 1 条），`10/10` 全部命中。
- **评审账本统计**：阻塞问题 `2` 项（`REV-01`、`REV-02`，均在 `d1` 闭合 `closed`）、注意事项 `2` 项（`REV-03`、`REV-04`，均在对应步派发线索中吸纳规避）、驳回 `0` 项、转换为风险 `0` 项、范围外 `0` 项。
- **再入次数与原因**：`reentries = 0`（无运行期再设计，无运行期复评）。
- **实现缺陷与验证缺口**：
  - 独立验收阶段实现缺陷卡片 `0` 张、验证缺口 `0` 个（逃逸类别分布：A 类 `0`、B 类 `0`、C 类 `0`）。
  - 注：在 `M-04.1` 推 PR 后由远程 `windows-latest` CI 实机提前拦截并在当步修复 2 处跨平台细节（提交 `f10e875`：`platforms/windows/test_windows_host.cpp` 并发双窗中销毁 `w2` 应核验 `is_window_strictly_clean == 1`；提交 `98044a3`：双端宿主在开启光标闪烁且 `smoke_target_frames >= 3` 时对称等待 `backing_draw_count >= 3`，消除外部 `.exe` 烟测偶发早退），修复后重跑本机全量门禁与远程三平台 CI 100% 全绿。
- **进度量完整序列**：`remaining_steps(down): 5, 4, 3, 2, 1, 0`（零换量）。
- **主干既有缺陷及登记**：无（范围外缺陷 `0`；第 4 圈验收记录 1 条交互桌面真实鼠标掠过可见测试窗引发的瞬态 noop commit 观测，连续 4 次干净克隆全绿确认非代码缺陷）。
- **对编号要求的全部取舍、理由与证据位置**：`REQ-01..REQ-07` 全部按原口径 100% 交付，无取舍或降级（仅在 `M-01.1` 经双工答疑登记局部决定 `D-07`，将既有测试 `platforms/macos/test_macos_host.m:8436` 中原借用未绑定 `Ctrl+A` 的 IME 组合态探针键改为未绑定 `Ctrl+Q`，以完整守卫 `REQ-01` 的 macOS `Ctrl+A` 语义，证据见 `docs/prism-desktop-ergonomics-timers-appearance-and-shortcuts/prism-desktop-ergonomics-timers-appearance-and-shortcuts.md` `D-07` 与 `evidence/cycle-1/acceptance-clean-clone.txt`）。
- **各角色用量合计与实测单位成本**：
  - 执行环境不单独上报 token/费用（记「无」）；付费验证已用 `0 美元`（硬预算上限 `0 美元`）。
  - 主 agent：约 `13 min` 累计活动墙钟（生成任务、`d0`/`d1` 立项与切片实验、1 次双工答疑、10 次派发与终态收口）。
  - 独立评审：2 次首次立项评审（`d0` `4m`、`d1` `3m`），0 次运行期复评（运行期复评比率 `0/5 = 0.00`）。
  - 工作者：5 次工作会话（`M-01.1` `17m`、`M-02.1` `16m`、`M-03.1` `9m`、`M-03.2` `18m`、`M-04.1` `58m` 含远程三平台 CI 等待与两处 Windows 修复），全部 5 步中位工作者墙钟 **`17 min/步`**（常规编码步 `M-01.1..M-03.2` 中位 **`16.5 min/步`**）。
  - 验收者：5 圈干净克隆独立复验（`c1` `5m`、`c2` `5m`、`c3` `4m`、`c4` `9m`、`c5` `5m`），中位每圈验收墙钟 **`5 min/圈`**。
- **人工介入次数**：`0` 次（全程无人值守一次闭环至 `origin/main`）。
- **对协议的改进建议**：
  1. 在跨平台任务（本机 macOS + 远程 `windows-latest` CI）的 `M-01`–`M-03` 编码步中，将本机 `WINDOWS_STATIC_OK` 静态规则补充对并发多窗断言模式（如 `is_strictly_clean` vs `is_window_strictly_clean`）与烟测 `min_presents` 守卫的提示，可进一步减少最终里程碑等待远程 `windows-latest` 重跑轮次（证据：`M-04.1` 远程 CI 耗时占全任务工作者墙钟近一半，其中两处修复 `f10e875`、`98044a3` 均在实机首跑即暴露）。
  2. 立项期基线切片命令统一优先使用显式包路径（而非裸 `moon test` 扫描 `.deps/*` 产生 `unsupported` 噪声），并在首次立项即包含 `js`/`wasm-gc` 测试切片，可减少一次立项修订往返（证据：`d0` `REV-02` → `d1` 修订）。
