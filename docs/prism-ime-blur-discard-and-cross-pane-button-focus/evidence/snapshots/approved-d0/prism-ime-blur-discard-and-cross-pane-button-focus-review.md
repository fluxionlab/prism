# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| N-01 | d0 | note | D-05 | Objective-C ARC 下 PrismSlotRecord 为 ObjC 类，参照既有 macos_slot_effective_visible_rect(PrismSlotRecord *rec) 签名，建议辅助函数参数用 PrismSlotRecord *rec（不加 const）避免 -Wall -Wextra -Werror 限定符警告 | note | |
| N-02 | d0 | note | M-01 | M-01 验收命令所列 moon fmt --check ./src README.mbt.md 较 ci.sh 少了 src/guide.mbt.md；因 M-01 不改 guide 且 M-02/M-03 执行完整 ci.sh 不构成阻塞，建议执行时顺带包含 src/guide.mbt.md 与 ci.sh 对齐 | note | |

## [2026-12-31] 首次立项评审（d=0）结论：通过

- **评审角色与模型**：独立评审（Gemini 4 Neon / High）
- **四项评审条件逐项核验**：
  1. **无未反驳的阻塞问题（概念 6）**：成立（`blocking: 0`，`note: 2` 为 `N-01`、`N-02`，均不构成阻塞）。已独立核实源码与证据：
     - `D-01`：已核对 `platforms/macos/prism_macos_host.m`（`macos_sync_editor_focus_state` 及全部 5 处调用点 `#L1207,1448,7795,9300,9348`）、`platforms/windows/prism_windows_host.cpp`（`win_apply_focused_editor_state`、全部 3 处调用点 `#L1123,2609,6623` 均在 `win_sync_ime_context` 之前、`win_cancel_os_ime_composition` 及 `ime_composing` 写点）、`src/spine_native/spine_native.mbt`（`mode == 16` 紧接新增 `mode == 17` 不改 59 个导出符号）与双端既有第 6 步测试；
     - `D-02`：已核对 `src/app/blueprint.mbt:2795-2836` 与 `ButtonBuilder`（`PointerDown` 不自获焦），将 `while cur is Some(sn) && sn != box_scene` 收纳入 `already_in_box_subtree` 守卫可满足跨栏点击迁焦且保持面板内 `TextEditor`、嵌套 `focusable(true)` 子 `Box` 及同面板兄弟按钮零回退；
     - `D-03`：已核对 `src/app/blueprint.mbt:122-140,385-530`、`src/app/facade.mbt:1135-1180`、`src/app/session.mbt` 全部 8 处 `scheduler.flush()` 调用点（全仓 grep 确认无遗漏）及 `src/app/ime_bound_value_echo_guard_wbtest.mbt`，`ImeOnInputEcho` 无闭包零 RC 负担且单次消费 + `flush_scheduler` 清空严格匹配 `REQ-03`；
     - `D-04`：已核对 `src/app/blueprint.mbt:158-163,1055-1145`、`src/app/facade.mbt:1580-1765` 及 `src/virtual/{virtual_list,virtual_table,virtual_tree}.mbt`，确认三类虚拟容器仅分别在 `list.viewport_scene()`、`table.root_scene()`、`tree.viewport_scene()` 绑定了 `Wheel` 监听器，按 `enable_wheel` 登记且复用 `RegisteredVirtualSync` 清理路径零泄漏；
     - `D-05`：已核对 `platforms/macos/prism_macos_host.m:2685-2700,1680-1715,5420-5610`（与 `PrismSlotClipView::hitTest:` 透传语义对齐）及 `src/app/session.mbt:2595-2615`（`focus_key=""` 回退合成编辑器标识）。
  2. **验收契约完整且与价值判断一致**：成立。核心目标 1、2、3 分别对应 `C-01`、`C-02`、`C-03`，残余容忍均为 `0`，字段完整；`REQ-01..REQ-06` 均落有明确确立方式与承重里程碑；B 类全仓门禁（`check-docs.sh`、`check-rc-cleanup.sh`、`audit-native-symbols.mjs`）仅承诺可独立判定的确定性性质。
  3. **真实切片运行、单位成本、估算与硬预算**：成立。已核实 `evidence/d0/{check-docs.log,check-rc-cleanup.log,moon-test-app.log,test-native-hosts.log}` 原始日志，全部计数与耗墙钟吻合；本机无法实测的 Windows 运行时已显式记为 `R-01`；`C=4` 依据实测成本并注明假设与核对点，硬预算（`0` 美元、首次立项最多 3 轮）与估算分离。
  4. **风险清单与 `M-01` 竖切片**：成立。`R-02` 经全仓 `scheduler.flush()` 普查在立项期退休，`R-01` 具备清晰的 `M-02` 静态校验 + `M-03` `windows-latest` PR CI 消除路径与失败修复分支；`M-01` 为同构竖切片，可独立编译并在三后端端到端验收。
- **结论**：`通过`。已将状态头置为 `status: 实现中`、`next-step: M-01.1`，生成 `approved-d0` 快照，并在验收记录写明 `M-01.1` 的目标、预期与预计投入。
