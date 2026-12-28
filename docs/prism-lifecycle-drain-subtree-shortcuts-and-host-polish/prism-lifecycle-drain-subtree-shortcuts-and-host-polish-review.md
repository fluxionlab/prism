# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| N-01 | d0 | note | D-01/D-02 | 实现期注意：Windows request_close_window 需区分 force=true 与 force=false 语义（匹配 macOS，force=true 绕过 on_close_requested），并留意 win_drain_pending_lifecycle 中 hwnd==nullptr 守卫；prism_win_imm_ops_t 新增 associate_context_ex 建议与既有回调保持 void *user_data 在首位，并在切换至非编辑/只读焦点时同步清理残留 ime_composing 状态。 | note | |
| N-02 | d0 | note | D-03 | 实现期注意：ShortcutPhase 建议与 ShortcutScope/EditorShortcutFilter 保持一致的 derive 集合；dispatch_key 的 AfterBubble 阶段在 path_len==0（当前无焦点）时也应对 Global/Trap 快捷键生效（只要 !handled && !default_prevented）。 | note | |
| N-03 | d0 | note | D-06 | 实现期注意：除 render_frame_wire 的 scheduler.flush() 外，核查 compute_layout_with_convergence（src/app/session.mbt:1020,1040）中的 scheduler.flush() 是否亦应包裹 with_deferred_focus_fallback，避免收敛循环内的多槽替换提前触发焦点回退。 | note | |

## 评审结论

### d=0 | 首次立项的评审 — **通过**

- **核验方式**：逐条核对设计七部分（`D-01`–`D-08`、`R-01`–`R-04`、`C-01`–`C-03`、`M-01`–`M-04`）与 Task 核心目标、编号要求 1–7、价值判断，亲自核读 `src/spine_native/spine_native.mbt`、`platforms/shared/prism_spine_bridge.c`、`platforms/macos/prism_macos_host.m`、`platforms/windows/prism_windows_host.{h,cpp}`、`src/focus/{types,manager}.mbt`、`src/widgets/{split_pane,popover,tooltip}.mbt`、`src/editor/view.mbt`、`src/app/{blueprint,facade,session,dynamic_slots}.mbt`、`src/a11y/tree.mbt`、`README.mbt.md`、`src/guide.mbt.md`、`scripts/check-docs.sh` 及 `evidence/d0/*` 全部基线实测日志。
- **评审条件逐条核定**：
  1. **无未反驳阻塞问题**：通过。8 项设计决定均有源码核实支撑，无返工风险或与 Task 约束/项目规则冲突之处；登记 3 条非阻塞实现注意事项（`N-01`、`N-02`、`N-03`），不阻塞放行。
  2. **验收契约完整且残余容忍一致**：通过。3 条核心目标一一对应 `C-01`–`C-03`，字段齐全，残余容忍均为 `0`（与 Task 价值判断一致），7 条编号要求均有明确立方式与覆盖里程碑。
  3. **真实切片运行、单位成本、估算与硬预算**：通过。3 份契约均有 `evidence/d0/` 真实切片日志与实测计数/耗时，本机无法实测的 Windows MSVC 运行已显式列为风险 `R-02` 并前置至 `M-01.2` Draft PR 消除；`C=8`（7 步 + 1 圈缓冲）与 `$0` 硬预算分离列明。
  4. **风险清单与首个竖切片**：通过。立项期义务 `R-01`（四只读上游充足性）经源码核实已退休，`R-02`/`R-03`/`R-04` 均写明消除里程碑与分支；`M-01` 为跨 MoonBit -> C11 -> macOS/Windows 真机竖切片并退休最高风险 `R-02`。
- **放行动作**：置 `status: 实现中`，置 `next-step` 为 `M-01.1`，写入 `approved-d0` 快照并在验收记录写入 `M-01.1` 的「下一步要达成的结果」、二元预期与预计投入。
