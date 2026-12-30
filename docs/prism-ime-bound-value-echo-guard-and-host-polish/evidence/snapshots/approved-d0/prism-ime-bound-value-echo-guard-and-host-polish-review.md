# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| N-01 | d0 | note | D-05 | M-02.1 新增双无 key 可编辑编辑器测试探针根时应复用既有 prism_app_set_external_root_mode（如 mode=16）而非新增导出符号，确保 C-ABI 保持 exported=59/59；同时 macos_sync_editor_focus_state 与 win_apply_focused_editor_state 在 has_focused_editor 1->0 或会话关闭/销毁时须同步清零 ime_marked_active 与 last_focused_editor_key_len 防后续重焦误判。 | note | |
| N-02 | d0 | note | D-02 | AppCore::emit_lifecycle_request 排空循环中若回调重入入队或中途 dispose/清空 hook，应通过入队前队列偏移量精确捕获本次入队项对应回调的 Bool 返回值，确保 request_set_appearance 的 if ok 语义不受先序队列项或重入项影响。 | note | |


## d0 · 独立评审结论（首次立项）

- **结论**：`通过`（`blocking = 0`，`note = 2`：`N-01`、`N-02`，`out-of-scope = 0`）
- **四项评审条件核验**：
  1. **无未反驳阻塞问题**：逐条对照真实源码核验 `D-01..D-05` 均成立且无跨里程碑返工或规则冲突——已实查 `src/app/blueprint.mbt`（`RegisteredEditor`、`with_editor_user_edit`、`sync_editor_internal_text_changes`、`emit_lifecycle_request`、`BoxBuilder::a11y`/`focusable`）、`src/app/facade.mbt`（`bind_value`/`resync_bound_value`）、`src/editor/state.mbt`（`apply_external_text`）、`src/app/session.mbt`（`query_interaction_state`、`drain_lifecycle_requests`）、`src/a11y/pkg.generated.mbti`（`set_focus_node`/`set_action_mask`）、`src/widgets/scroll_view.mbt`（确认仅 `root_scene` 绑定被动事件，滚动条滑块/轨道绑定交互 `Down`）、`.deps/locus/src/input/pkg.generated.mbti`（确认 `PointerRouter` 仅暴露 `listener_count`）、`src/spine_native/spine_abi.h`（`prism_interaction_state_t`）、`platforms/macos/prism_macos_host.m` 与 `platforms/macos/test_macos_host.m:17740-17865`（确认 `D-03` 的 `[NSCursor currentCursor] == prev_ns_cursor` 守卫既修复浮层原地关闭残留又保护既有 `m03_1_dedup` 第 4 步 `IBeamCursor`）、`platforms/windows/prism_windows_host.{h,cpp}`（`prism_win_imm_ops_t`、`prism_windows_host_set_imm_ops`、`WM_IME_*`、`win_sync_post_dispatch_state`），并核实全仓 8 处 `focused_key == ""` / `focused_key_utf16_len == 0` 断言均在 `focused() == None` 路径及四只读上游工作树零污染。
  2. **契约完备性与残余容忍一致**：`C-01`、`C-02`、`C-03` 分别覆盖核心目标 1、2、3，字段齐全，残余容忍均为 `0`（与 Task 价值判断一致），`REQ-01..REQ-06` 均有明确确立方式与里程碑归属；独立复跑 `bash scripts/check-docs.sh`（`docs=5 links=86 canonical_urls=7 scanned_files=195 root_pub=1 app_leaks=0`）与 `bash scripts/check-rc-cleanup.sh`（`files=42 audited_structs=35 closure_enums=2 violations=0 unknown=0`）与基线一致。
  3. **真实切片运行、单位成本与估算**：三份契约均在 `d0` 完成真实切片运行并留存 `evidence/d0/baseline-slice.log` 与 `evidence/d0/native-hosts-slice.log`（`src/app` 135×3=22.5s、`check-docs`+`check-rc-cleanup` 0.5s、`test-native-hosts` 173 项=158.8s），未本地实跑的 `windows-latest` MSVC 已显式记为 `R-02`；`C = 5` 估算基于实测成本并标明假设，硬预算 `$0` 与估算分开。
  4. **风险与竖切片**：`R-01`（`M-01.1` 三后端边缘回归）与 `R-02`（`M-02.1` Draft PR `windows-latest` CI 实跑）均不触发返工检验立项期强制退休条件，各自有明确消除方式与触发分支；`M-01` 为可独立编译、全三后端测试的竖切片，步划分（`M-01.1`、`M-01.2`、`M-02.1`、`M-03.1`）符合「步的大小」。
- **放行状态**：置 `status: 实现中`，`next-step` 为 `M-01.1`，保存放行基线快照 `approved-d0`，并初始化验收记录。
