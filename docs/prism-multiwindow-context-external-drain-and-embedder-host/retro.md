# 运行记录：prism-multiwindow-context-external-drain-and-embedder-host

<!-- generated-by: orchestrated-task | template-sha256: b5f663485901 | generated-at: 2026-12-26 -->

本任务属于队列 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v6/prism-v6.md`。主 agent 在任何终止出口（状态头 status 为 已完成、停止尝试、不可实现 或 协议失败）写入终态总结并向用户报告之后、启动接力会话之前，必须先把 `docs/prism-multiwindow-context-external-drain-and-embedder-host/` 的终态记录提交落盘（执行 `git add -A docs/prism-multiwindow-context-external-drain-and-embedder-host && (git diff --cached --quiet || git commit -m "docs(prism-multiwindow-context-external-drain-and-embedder-host): record terminal status")` 并确认 `git status --porcelain` 为空；若本任务直接在 `main` 分支执行，紧接着执行 `git fetch origin && git merge --no-edit origin/main && git push origin main` 将该纯文档终态记录推送至远端，无需重跑 CI；若本任务在隔离 worktree 执行，仅当终态 status 为 `已完成` 时按第 6 条将终态记录合入并推送 `main`，当终态 status 为 `停止尝试`、`不可实现` 或 `协议失败` 时只执行 `git push -u origin prism-multiwindow-context-external-drain-and-embedder-host` 保留分支与 worktree 现场，严禁将未验收通过的分支推送至 `main`）。完成上述终态记录同步后，使用 `/Users/draco/Work/fluxionlab/prism/main/prompt/skill/new-antigravity-session.md` 中的方法启动一个新的 chat（执行 `bash /Users/draco/Work/fluxionlab/prism/main/prompt/skill/new_antigravity_session.sh -w /Users/draco/Work/fluxionlab/prism/main --model gemini-4-neon-high 'Please execute /Users/draco/Work/fluxionlab/prism/main/docs/prism-v6/prism-v6.md'`），只要启动并确认输出 conversationId 就可以结束，不要自己执行队列文档。主会话中断后恢复的主 agent 到终态时同样执行本条。

## d0 · 主 agent（任务生成与首次立项）

- **模型与强度**：Gemini 4 Neon / High（Antigravity 主会话；子角色通过 `invoke_subagent` `TypeName: "self"`, `Model: "inherit"` 继承相同模型与强度）
- **结论**：已生成自包含任务文件 `prism-multiwindow-context-external-drain-and-embedder-host-task.md`（模板哈希 `b5f663485901`，自检零未替换占位符，runner 为 `prompt/skill/cycle.mjs`），核实四个只读上游（`delta`/`layout`/`locus`/`headless`）零改动需求并完成七部分立项设计（`D-01..D-06`、`R-01..R-06`[立项期义务 `R-01`/`R-02` 已退休]、契约 `C-01..C-03` 真实切片实测、里程碑 `M-01..M-05`、`C=6`），已初始化状态头并准备派发 `d0` 首次独立评审。
- **上一轮预期核对**：无（首次进入）。
- **本轮预期与预计投入**：
  1. 首次独立评审核验 `D-01..D-06`、`R-01..R-06`、契约 `C-01..C-03` 与 `M-01..M-05`，无阻塞问题或仅发现可于 `d1` 闭合的局部补强项。
  2. 若评审通过，状态头将更新为 `status: 实现中`、`next-step: M-01.S1` 并保存 `approved-d0` 快照。
  - 预计投入：独立评审约 4–6 分钟。
- **偏离说明**：无。
- **证据位置**：
  - `docs/prism-multiwindow-context-external-drain-and-embedder-host/prism-multiwindow-context-external-drain-and-embedder-host-task.md`
  - `docs/prism-multiwindow-context-external-drain-and-embedder-host/prism-multiwindow-context-external-drain-and-embedder-host.md`
  - `docs/prism-multiwindow-context-external-drain-and-embedder-host/evidence/d0/{baseline_env,slice_check_docs,slice_check_rc,slice_stub_invalidation,slice_symbols_and_iso,slice_iso_app,slice_native_hosts}.log`
- **本轮用量**：无（执行环境未上报 token/费用）
- **活动墙钟**：约 6 分钟（含 2m04s 基线原生宿主切片实测）
- **下一步**：派发 `d0` 独立评审（进入方式「首次立项的评审」）。

## d0 · 独立评审（首次立项的评审）

- **模型与强度**：Gemini 4 Neon / High（`invoke_subagent` `TypeName: "self"`, `Model: "inherit"`）
- **结论**：`通过`（四项评审条件全部满足，`blocking=0`，记录 5 条非阻塞注意事项 `N-01..N-05`；状态头已置 `status: 实现中`、`next-step: M-01.S1`，已保存放行快照 `approved-d0`）。
- **上一轮预期核对**：
  1. 「首次独立评审核验 `D-01..D-06`、`R-01..R-06`、契约 `C-01..C-03` 与 `M-01..M-05`，无阻塞问题或仅发现可于 `d1` 闭合的局部补强项」——**命中**（证据：`prism-multiwindow-context-external-drain-and-embedder-host-review.md` `d0` 结论，`blocking=0`，`note=5`）。
  2. 「若评审通过，状态头将更新为 `status: 实现中`、`next-step: M-01.S1` 并保存 `approved-d0` 快照」——**命中**（证据：`prism-multiwindow-context-external-drain-and-embedder-host.md` 状态头与 `evidence/snapshots/approved-d0/`）。
- **本轮预期与预计投入**：
  1. `M-01.S1` 完成 `D-01`/`D-02`（含 `N-01` Windows `prism_windows_host_should_route_standard_edit_shortcut` 协同适配），三后端同构单测全绿，`audit-native-symbols.mjs` 实测 `moonbit_init=1 exported=59/59`，`check-rc-cleanup.sh` `violations=0 unknown=0`。
  2. C11 v1/v2/v3 生命周期 vtable 兼容、macOS `spawn_token`/`RaiseWindow`/`read_only` 5 项 IME/闪烁/按键协同（含 `Cmd+Y` `can_redo` 分流）及 Windows 宿主静态校验全绿。
  3. `bash scripts/ci.sh` 全绿并留下检查点提交，标 `M-01` 为 `待审`。
  - 预计投入：`M-01.S1` 工作者约 15–20 分钟，验收者约 8–10 分钟。
- **偏离说明**：无。
- **证据位置**：
  - `docs/prism-multiwindow-context-external-drain-and-embedder-host/prism-multiwindow-context-external-drain-and-embedder-host-review.md`
  - `docs/prism-multiwindow-context-external-drain-and-embedder-host/prism-multiwindow-context-external-drain-and-embedder-host-acceptance.md`
  - `docs/prism-multiwindow-context-external-drain-and-embedder-host/evidence/snapshots/approved-d0/`
- **本轮用量**：无（执行环境未上报 token/费用）
- **活动墙钟**：约 4 分钟
- **下一步**：由主 agent 派发 `M-01.S1` 工作者（注意交底 `N-01` Windows `prism_windows_host_should_route_standard_edit_shortcut` 同步更新要点）。

## c1-dispatch · 主 agent（处理 d0 结论并派发 M-01.S1 工作者）

- **模型与强度**：Gemini 4 Neon / High（工作者指定：Gemini 4 Neon / High）
- **结论**：`d0` 首次立项独立评审结论为 `通过`（`blocking=0`，记录 `N-01..N-05`，状态头已置 `status: 实现中`、`next-step: M-01.S1`，放行快照 `approved-d0` 已落盘）。现派发 `M-01.S1` 工作者实现 `D-01`、`D-02`（含 `N-01` Windows `prism_windows_host_should_route_standard_edit_shortcut` 同步更新）并退休 `R-03`。
- **派发给工作者的已核实事实线索**：
  - `src/app/desktop_runtime.mbt:147-201`：`DesktopRuntime::create_window` 当前在 `AppSession::new_with_runtime` 之后才分配槽位，需改为先预分配 `(idx, generation)` 与 `@wire.WindowHandle` 再注入 `AppSession`（执行 `root(ctx)` 之前）。
  - `src/app/session.mbt:105-120,360-560,2490-2535`：`pub(all) struct InteractionState` 保持字段不变；可复用 `has_focused_text_editor()`/`has_focused_editable_text_editor()` 并补充 `focused_editor_can_redo()` 填充 `prism_interaction_state_t` 尾部两字段。
  - `src/spine_native/spine_abi.h:443-453,544-560` & `src/spine_native/spine_stub.c:568-589`：`prism_window_lifecycle_vtable_t` 升版至 ABI v3，兼容 v1/v2/v3 三种 `struct_size`，尾部追加 `request_open_window_with_token`、`request_raise_window`、`request_focus_native_slot`；`spine_native.mbt` 新增 `prism_window_create_with_token` 与 `prism_window_create_app_with_token`（注意 `gen-external-wrapper.mjs` 与 `audit-native-symbols.mjs` 会自动解析全部 59 个导出；同时检查 `scripts/test-external-app.sh` 中若有任何硬编码 `57` 需同步核对）。
  - `platforms/macos/prism_macos_host.m:897-975`：`prism_macos_host_should_route_standard_edit_shortcut` 需区分 `Cmd+A/C`（editable || readonly）、`Cmd+X/V/Z/Shift+Z`（仅 editable）、`Cmd+Y`（仅 editable && can_redo）。
  - `platforms/windows/prism_windows_host.cpp:563-579,2128-2146,6519-6527`（`N-01`）：同步更新 `prism_windows_host_should_route_standard_edit_shortcut` 支持只读编辑器 `Ctrl+A`/`Ctrl+C` 绕过 Edit `HACCEL`，同步扩展延迟生命周期队列支持 `OpenWindow(spawn_token)`、`RaiseWindow`（`BringWindowToTop`/`SetForegroundWindow`）与 `FocusNativeSlot` 兼容，并在 `test_windows_host.cpp` 补齐测试。
  - 每次改动后运行 `bash scripts/update-mbti.sh`（禁裸跑 `moon info`）与 `bash scripts/ci.sh`，检查点提交推送至 `origin prism-multiwindow-context-external-drain-and-embedder-host`。
- **证据位置**：`docs/prism-multiwindow-context-external-drain-and-embedder-host/prism-multiwindow-context-external-drain-and-embedder-host-review.md`、`docs/prism-multiwindow-context-external-drain-and-embedder-host/prism-multiwindow-context-external-drain-and-embedder-host-acceptance.md`
- **本轮用量**：无
- **活动墙钟**：约 1 分钟
- **下一步**：等待 `M-01.S1` 工作者完成实现、门禁验证、检查点提交与提案，随后派发 `c=1` 独立验收者。

## c1 · 工作者（M-01.S1）

- **模型与强度**：Gemini 4 Neon / High（`invoke_subagent` `TypeName: "self"`, `Model: "inherit"`）
- **结论**：完成 `M-01.S1` 全部实现与验证（`D-01` 挂载前槽位预分配与 `WindowHandle`/`spawn_token` 注入、`D-02` 生命周期 ABI v3 向后兼容 v1/v2 与 `prism_window_create*_with_token`、`prism_interaction_state_t` 只读/重做尾字段不改动 `pub(all) struct InteractionState`、macOS 只读编辑器 5 项 IME/闪烁/按键协同含 `Cmd+Y(can_redo)`、Windows 同步适配及 `N-01` `read_only` `Ctrl+A/C` 协同与测试），`bash scripts/update-mbti.sh` 与 `bash scripts/ci.sh` 全绿通过，检查点提交 `f8e0402d82cdeac1d82677f5cd6a1b8b581e5711` 已推送至 `origin/prism-multiwindow-context-external-drain-and-embedder-host`，里程碑 `M-01` 已标 `待审`，并在 `acceptance.md` 写入客观「工作者提案」。
- **上一轮预期核对**：无（工作者不自评预期，交由 `c=1` 独立验收者核对）。
- **本轮预期与预计投入**：无（由独立验收者写下下一圈预期）。
- **偏离说明**：实现中为保持现有调用方在栈上未 `memset` `prism_macos_host_lifecycle_delegate_t` 时的二进制/栈布局兼容性，保留原 3 字段结构体不变，并新增独立 `prism_macos_host_set_lifecycle_ext_callbacks` 注册 v3 扩展回调，同时保留 `prism_macos_app_set_open_window_hook` 兼容并新增 `prism_macos_app_set_open_window_with_token_hook`；`D-02` 的向后兼容与功能目标完全满足。
- **证据位置**：
  - 提交 `f8e0402d82cdeac1d82677f5cd6a1b8b581e5711`（`origin/prism-multiwindow-context-external-drain-and-embedder-host`）
  - `docs/prism-multiwindow-context-external-drain-and-embedder-host/evidence/cycle-1/ci.log`
  - `docs/prism-multiwindow-context-external-drain-and-embedder-host/prism-multiwindow-context-external-drain-and-embedder-host-acceptance.md`（「工作者提案」）
- **本轮用量**：无（执行环境未上报 token/费用）
- **活动墙钟**：约 32 分钟
- **下一步**：交由主 agent 派发 `c=1` 独立验收者复验 `M-01`（提交 `f8e0402d82cdeac1d82677f5cd6a1b8b581e5711`）。

## c1-accept-dispatch · 主 agent（派发 c=1 独立验收者）

- **模型与强度**：Gemini 4 Neon / High（验收者指定：Gemini 4 Neon / High）
- **结论**：已核实 `M-01.S1` 检查点提交 `f8e0402d82cdeac1d82677f5cd6a1b8b581e5711` 已推送至 `origin/prism-multiwindow-context-external-drain-and-embedder-host`、里程碑 `M-01` 已标 `待审` 且验收记录末尾已写入「工作者提案」，现派发新 `c=1` 独立验收者执行独立复验。
- **证据位置**：`docs/prism-multiwindow-context-external-drain-and-embedder-host/prism-multiwindow-context-external-drain-and-embedder-host-acceptance.md`
- **本轮用量**：无
- **活动墙钟**：约 1 分钟
- **下一步**：等待 `c=1` 独立验收者返回结论。

## c1 · 独立验收者（M-01.S1 / M-01）

- **模型与强度**：Gemini 4 Neon / High（`invoke_subagent` `TypeName: "self"`, `Model: "inherit"`）
- **结论**：`接受`（`M-01` 标为 `已完成`，`R-03` 标为 `已退休`，`milestones` 更新为 `1/5`，`risks` 更新为 `3/6`，`current-milestone` 推进至 `M-02`，`next-step` 置为 `M-02.S1`，`progress` 追加 `1`）。
- **设计差异核对**：`diff approved-d0` 仅显示 `M-01` 状态由 `开放` 改为 `待审`，零冻结项越界。
- **上一轮预期核对（对照 `d0` 独立评审预期）**：
  1. 「`M-01.S1` 完成 `D-01`/`D-02`（含 `N-01` Windows `prism_windows_host_should_route_standard_edit_shortcut` 协同适配），三后端同构单测全绿，`audit-native-symbols.mjs` 实测 `moonbit_init=1 exported=59/59`，`check-rc-cleanup.sh` `violations=0 unknown=0`」——**命中**（独立干净克隆实测 `native 339/339`、`js 333/333`、`wasm-gc 333/333`，`moonbit_init=1 exported=59/59`，`RC_CLEANUP_PASS files=42 audited_structs=35 closure_enums=2 violations=0 unknown=0`；证据：`evidence/cycle-1/verifier_clean_clone_ci.log`）。
  2. 「C11 v1/v2/v3 生命周期 vtable 兼容、macOS `spawn_token`/`RaiseWindow`/`read_only` 5 项 IME/闪烁/按键协同（含 `Cmd+Y` `can_redo` 分流）及 Windows 宿主静态校验全绿」——**命中**（`C11_ROUNDTRIP_PASS tests=52`、`MACOS_HOST_PASS tests=109`、`WINDOWS_STATIC_OK`；证据：`evidence/cycle-1/verifier_clean_clone_ci.log`）。
  3. 「`bash scripts/ci.sh` 全绿并留下检查点提交，标 `M-01` 为 `待审`」——**命中**（检查点提交 `f8e0402d82cdeac1d82677f5cd6a1b8b581e5711` 已推送远端，独立干净克隆 `MBTI_ZERO_DRIFT=1` 且 `bash scripts/ci.sh` 退出码 `0`）。
  - 投入对照：预计工作者 `15–20m`、实测 `~32m`（四层竖切首次全量调试偏高，但 3/3 主要预期全部一次命中）；预计验收者 `8–10m`、实测 `~6m`。
- **本轮预期与预计投入（下一圈 `M-02.S1`）**：
  1. `test_c11_roundtrip.c` 新增 `prism_bridge_is_in_dispatch` 测试通过，全部 C -> MoonBit 调用栈内为 `1`、返回后（含错误分支）归 `0`，`C11_ROUNDTRIP_PASS` 零泄漏。
  2. `test_macos_host.m` 新增四维 `prism_macos_host_is_busy`/`prism_macos_app_is_busy`、多线程并发 `prism_macos_app_schedule_external_drain` + `destroy` 压力无 UAF、自重入有界快照与同周期渲染测试通过，既有 `pre_tick_calls == post_tick_calls` 与 `app_live == 0` 成立。
  3. `bash scripts/ci.sh` 全绿并推送检查点提交，标 `M-02` 为 `待审`。
  - 预计投入：工作者约 `20–30 分钟`，验收者约 `6–8 分钟`。
- **偏离说明**：核对工作者偏离（保留 `prism_macos_host_lifecycle_delegate_t` 原 3 字段并新增 `prism_macos_host_set_lifecycle_ext_callbacks` 注册 v3 扩展回调，同时保留 `prism_macos_app_set_open_window_hook` 并新增 `prism_macos_app_set_open_window_with_token_hook`）：完全满足 `D-02` 的向后兼容与令牌/置顶透传目的，无栈布局未初始化风险，予以认可。
- **证据位置**：
  - `docs/prism-multiwindow-context-external-drain-and-embedder-host/evidence/cycle-1/verifier_clean_clone_ci.log`（独立干净克隆 `f8e0402d82cdeac1d82677f5cd6a1b8b581e5711` 完整复验日志）
  - `docs/prism-multiwindow-context-external-drain-and-embedder-host/prism-multiwindow-context-external-drain-and-embedder-host-acceptance.md`
- **本轮用量**：无（执行环境未上报 token/费用）
- **活动墙钟**：约 6 分钟（含 2m37s 独立干净克隆全量 `ci.sh` 复验）
- **下一步**：由主 agent 派发 `M-02.S1` 工作者实现 `D-03`（`REQ-03`、`N-02`）并退休 `R-04`。

## c2-dispatch · 主 agent（处理 c=1 结论并派发 M-02.S1 工作者）

- **模型与强度**：Gemini 4 Neon / High（工作者指定：Gemini 4 Neon / High）
- **结论**：`c=1` 独立验收者结论为 `接受`（`M-01` -> `已完成`，`R-03` -> `已退休`，`milestones: 1/5`，`risks: 3/6`，`cycle: 1/6`，`next-step: M-02.S1`，0 阻塞缺陷）。现派发 `M-02.S1` 工作者实现 `D-03`（`REQ-03`、`N-02`）并退休 `R-04`。
- **派发给工作者的已核实事实线索**：
  - `platforms/shared/prism_spine_bridge.{h,c}`：维护主线程 `g_in_spine_call_depth` 覆盖全部调用 MoonBit `#export_name` 导出函数的入口（含所有早退错误分支），公开 `int32_t prism_bridge_is_in_dispatch(void)`；跨线程纯 C 锁函数 `prism_bridge_register_wake`/`unregister_wake`/`request_frame` 不触碰 `g_in_spine_call_depth`；保持纯 ISO C11（零 `<windows.h>`）。
  - `platforms/macos/prism_macos_app.h:51`：既有回调类型 `typedef void (*prism_macos_app_tick_fn)(void *user_data, prism_macos_app_t *app);`；`prism_macos_app_schedule_external_drain` 严格采用 Task 约定签名 `int32_t prism_macos_app_schedule_external_drain(prism_macos_app_t *app, prism_macos_app_tick_fn fn, void *user_data)`。
  - `src/spine_native/spine_stub.c:75-180`：非紧凑全局槽表 + `active`/`unregistering`/`in_flight` + 条件变量等待的跨线程防 UAF 模板可对齐复用至 `prism_macos_app.m` 全局存活表。
  - `platforms/macos/prism_macos_app.m:241-290,715-820,1095-1155` & `test_macos_host.m:13867,14045`：`app_wake_source_perform` 与 `prism_macos_app_pump_once` 在安全点先执行 `pre_tick_fn`（严守 `pre_tick_calls == post_tick_calls`）并原子摘取当前排空快照链表有界执行，随后同周期调用 `app_drain_wakes_and_dirty_windows(app, 1)` 渲染所有被排空标脏的窗口；忙态延后遵守 `N-02` 避免嵌套 RunLoop 内立即 signal+wake 高频自旋（如标记 `deferred_wake_needed` 并通过异步主队列或退出忙态路径触发，不死循环）。
  - `platforms/macos/prism_macos_host.{h,m}`：公开 `int32_t prism_macos_host_is_busy(const prism_macos_host_t *host)`（`host == NULL` 返回 `0`，否则四维检查），以及 `platforms/macos/prism_macos_app.{h,m}` 公开 `int32_t prism_macos_app_is_busy(const prism_macos_app_t *app)`。
  - 提交前运行 `bash scripts/ci.sh` 全绿并推送至 `origin prism-multiwindow-context-external-drain-and-embedder-host`。
- **证据位置**：`docs/prism-multiwindow-context-external-drain-and-embedder-host/prism-multiwindow-context-external-drain-and-embedder-host-acceptance.md`
- **本轮用量**：无
- **活动墙钟**：约 1 分钟
- **下一步**：等待 `M-02.S1` 工作者完成实现、门禁验证、检查点提交与提案，随后派发 `c=2` 独立验收者。

## c2 · 工作者（M-02.S1）

- **模型与强度**：Gemini 4 Neon / High（`invoke_subagent` `TypeName: "self"`, `Model: "inherit"`）
- **结论**：完成 `M-02.S1` 全部实现与验证（`D-03` / `REQ-03` / `N-02`：`platforms/shared/prism_spine_bridge.{h,c}` 主线程 `g_in_spine_call_depth` 覆盖全部 59 个 `#export_name` 导出符号的 71 处调用点并公开 `prism_bridge_is_in_dispatch()`，`platforms/macos/prism_macos_host.{h,m}` 公开四维 `prism_macos_host_is_busy`，`platforms/macos/prism_macos_app.{h,m}` 公开 `prism_macos_app_is_busy` 与基于全局非紧凑存活表 + `in_flight` + condvar 防析构 UAF 的 `prism_macos_app_schedule_external_drain`，修正 `app_wake_source_perform` / `app_run_loop_observer_cb` / `prism_macos_app_pump_once` 实现 `N-02` 非自旋忙态延后、单轮有界快照排空、同周期渲染与 `pre_tick_calls == post_tick_calls` 严格配对），`bash scripts/ci.sh` 全绿通过（`C11_ROUNDTRIP_PASS tests=53`、`MACOS_HOST_PASS tests=112`、`DOCS_CHECK_PASS`、`RC_CLEANUP_PASS`、`WINDOWS_STATIC_OK`、`EXTERNAL_APP_INTEGRATION_PASS`），检查点提交 `5e1b9b632c9dd54370aa96c4e60d3fb7af4a8902` 已推送至 `origin/prism-multiwindow-context-external-drain-and-embedder-host`，里程碑 `M-02` 已标 `待审`，并在 `acceptance.md` 写入客观「工作者提案」。
- **上一轮预期核对**：无（工作者不自评预期，交由 `c=2` 独立验收者核对）。
- **本轮预期与预计投入**：无（由独立验收者写下下一圈预期）。
- **偏离说明**：无（`N-02` 忙态延后通过 `deferred_wake_pending` + `app_run_loop_observer_cb` 在 `prism_macos_app_is_busy(app) == 0` 时补发 `wake_source` 信号实现，避免嵌套 RunLoop 内立即重 signal 导致的自旋，完全满足 `D-03` 与 `N-02` 目的）。
- **证据位置**：
  - 提交 `5e1b9b632c9dd54370aa96c4e60d3fb7af4a8902`（`origin/prism-multiwindow-context-external-drain-and-embedder-host`）
  - `docs/prism-multiwindow-context-external-drain-and-embedder-host/evidence/cycle-2/ci.log`
  - `docs/prism-multiwindow-context-external-drain-and-embedder-host/prism-multiwindow-context-external-drain-and-embedder-host-acceptance.md`（「工作者提案」）
- **本轮用量**：无（执行环境未上报 token/费用）
- **活动墙钟**：约 15 分钟
- **下一步**：交由主 agent 派发 `c=2` 独立验收者复验 `M-02`（提交 `5e1b9b632c9dd54370aa96c4e60d3fb7af4a8902`）。

## c2-accept-dispatch · 主 agent（派发 c=2 独立验收者）

- **模型与强度**：Gemini 4 Neon / High（验收者指定：Gemini 4 Neon / High）
- **结论**：已核实 `M-02.S1` 检查点提交 `5e1b9b632c9dd54370aa96c4e60d3fb7af4a8902` 已推送至 `origin/prism-multiwindow-context-external-drain-and-embedder-host`、里程碑 `M-02` 已标 `待审` 且验收记录末尾已写入「工作者提案」，现派发新 `c=2` 独立验收者执行独立复验。
- **证据位置**：`docs/prism-multiwindow-context-external-drain-and-embedder-host/prism-multiwindow-context-external-drain-and-embedder-host-acceptance.md`
- **本轮用量**：无
- **活动墙钟**：约 1 分钟
- **下一步**：等待 `c=2` 独立验收者返回结论。

## c2 · 独立验收者（M-02.S1 / M-02）

- **模型与强度**：Gemini 4 Neon / High（`invoke_subagent` `TypeName: "self"`, `Model: "inherit"`）
- **结论**：`接受`（`M-02` 标为 `已完成`，`R-04` 标为 `已退休`，`milestones` 更新为 `2/5`，`risks` 更新为 `4/6`，`current-milestone` 推进至 `M-03`，`next-step` 置为 `M-03.S1`，`progress` 追加 `2`）。
- **设计差异核对**：`diff approved-d0` 仅显示 `c=1` 验收状态更新与 `M-02` 标 `待审`，零冻结项越界。
- **上一轮预期核对（对照 `c=1` 验收者预期）**：
  1. 「`test_c11_roundtrip.c` 新增 `prism_bridge_is_in_dispatch` 测试通过，全部 C -> MoonBit 调用栈内为 `1`、返回后（含错误分支）归 `0`，`C11_ROUNDTRIP_PASS` 零泄漏」——**命中**（独立审计 `spine_native.mbt` 全部 `59/59` 导出符号在 `prism_spine_bridge.c` 中 `71` 处调用点 100% 成对包裹、`0` 漏包、纯 C wake 锁函数未触碰计数；独立干净克隆 `C11_ROUNDTRIP_PASS tests=53 bytes_rc=9506/9506 runtime_clean=1`；证据：`evidence/cycle-2/verifier_clean_clone_ci.log`）。
  2. 「`test_macos_host.m` 新增四维 `prism_macos_host_is_busy`/`prism_macos_app_is_busy`、多线程并发 `prism_macos_app_schedule_external_drain` + `destroy` 压力无 UAF、自重入有界快照与同周期渲染测试通过，既有 `pre_tick_calls == post_tick_calls` 与 `app_live == 0` 成立」——**命中**（独立干净克隆 `MACOS_HOST_PASS tests=112 bytes_rc=9188/9188 runtime_clean=1`，含 20 轮 × 4 线程并发压测 `ok=236292 stale=837731 ran=88328 after_destroy=0 live=0`、`N-02` 忙态非自旋延后与 `pump_once`/`app_run`/`standalone` 同周期渲染及 `pre==post` 配对；证据：`evidence/cycle-2/verifier_clean_clone_ci.log`）。
  3. 「`bash scripts/ci.sh` 全绿并推送检查点提交，标 `M-02` 为 `待审`」——**命中**（检查点提交 `5e1b9b632c9dd54370aa96c4e60d3fb7af4a8902` 已推送远端，独立干净克隆 `MBTI_ZERO_DRIFT=1` 且 `bash scripts/ci.sh` 退出码 `0`）。
  - 投入对照：预计工作者 `20–30m`、实测 `~15m`（3/3 主要预期全部一次命中）；预计验收者 `6–8m`、实测 `~5m`。
- **本轮预期与预计投入（下一圈 `M-03.S1`）**：
  1. 三后端同构单测（`native`/`js`/`wasm-gc`）覆盖 `ViewCtx::request_focus_native_slot` 有效/隐藏/非法 `slot_id` 边界及内部焦点彻底清零（`has_focused_editor=0`/`focused_key_utf16_len=0`），`check-rc-cleanup.sh` `violations=0 unknown=0`。
  2. `test_macos_host.m` 覆盖正向聚焦原生槽位无 `focus_pullback` 震荡、`prism_macos_host_try_handle_key_equivalent`（忙态/去重/延迟副作用/既有 `F02` 不退化）与 Layer-2 `PrismOverlayHostView` 活跃浮层悬停光标遮挡，200 轮长稳与全部宿主计数零泄漏。
  3. `bash scripts/update-mbti.sh` 零漂移且 `bash scripts/ci.sh` 全绿，推送检查点提交并标 `M-03` 为 `待审`。
  - 预计投入：工作者约 `20–30 分钟`，验收者约 `6–8 分钟`。
- **偏离说明**：无（工作者采用 `deferred_wake_pending` + `app_run_loop_observer_cb` 在非忙态安全点补发 `wake_source` 信号，完全满足 `D-03` 与 `N-02` 非自旋延后目的）。
- **证据位置**：
  - `docs/prism-multiwindow-context-external-drain-and-embedder-host/evidence/cycle-2/verifier_clean_clone_ci.log`（独立干净克隆 `5e1b9b632c9dd54370aa96c4e60d3fb7af4a8902` 完整复验日志）
  - `docs/prism-multiwindow-context-external-drain-and-embedder-host/prism-multiwindow-context-external-drain-and-embedder-host-acceptance.md`
- **本轮用量**：无（执行环境未上报 token/费用）
- **活动墙钟**：约 5 分钟（含 2m31s 独立干净克隆全量 `ci.sh` 复验）
- **下一步**：由主 agent 派发 `M-03.S1` 工作者实现 `D-04`（`REQ-04`、`N-03`）并退休 `R-05`。

## c3-dispatch · 主 agent（处理 c=2 结论并派发 M-03.S1 工作者）

- **模型与强度**：Gemini 4 Neon / High（工作者指定：Gemini 4 Neon / High）
- **结论**：`c=2` 独立验收者结论为 `接受`（`M-02` -> `已完成`，`R-04` -> `已退休`，`milestones: 2/5`，`risks: 4/6`，`cycle: 2/6`，`next-step: M-03.S1`，0 阻塞缺陷）。现派发 `M-03.S1` 工作者实现 `D-04`（`REQ-04`、`N-03`）并退休 `R-05`。
- **派发给工作者的已核实事实线索**：
  - `src/app/native_slots.mbt:42-455` & `src/app/blueprint.mbt` & `src/app/session.mbt` & `src/app/desktop_runtime.mbt`：`WindowLifecycleRequest::FocusNativeSlot(slot_id~)` 及 ABI v3 桩/桥接/Windows 宿主兼容已在 `M-01` 预置；本步需在 `NativeSlotRegistry` 增加有效存活且可见判定（若设置了 `visible` 闭包则求值为 `true`），并在 `ViewCtx`（及 `AppSession`/`DesktopRuntime`）公开 `request_focus_native_slot(slot_id : Int32) -> Bool`：有效可见时先调用 `FocusManager::clear_focus()` 清零全部内部焦点再发射 `FocusNativeSlot`，非法/未注册/不可见时返回 `false` 且不修改焦点、不发请求。
  - `platforms/macos/prism_macos_host.m:682-725,1710-1780,6669-6705`（`N-03` 关键点）：
    1. `PrismHostWindow performKeyEquivalent:` 先走 `PrismHostView performKeyEquivalent:` 再走子视图；`prism_macos_host_try_handle_key_equivalent(host, event)` 检查既有 `key_equiv_dedup` 时，若命中由 `performKeyEquivalent:` 留下的记录，采用只读匹配（不清空供后续 `keyDown:` 冒泡使用的去重记录，或区分来源通道），避免 `keyDown:` 失去抑制而双发；
    2. `try_handle_key_equivalent` 消费按键时**仅**走 `prism_bridge_window_dispatch_event_only` + 置 `needs_frame = 1` + 置 `has_pending_deferred_key_equiv_sync = 1` + 触发异步唤醒，把焦点拉回、原生槽同步、生命周期排空与渲染全部推迟至退栈后的下一个非重入安全点（并确保在单窗口 tick 与 `prism_macos_app` 安全点——即使当帧为 `is_noop`——也能排空 `has_pending_deferred_key_equiv_sync`！）；
    3. `macos_drain_deferred_lifecycle` 消费 `FocusNativeSlot` 时确认槽位存在、可见且挂有 `externalView`，在 `in_focus_sync = 1` 下调 `[host->window makeFirstResponder:rec.externalView]` 并设置 `active_external_slot_id = slot_id`。
  - `platforms/macos/prism_macos_host.m:2579-2750`：Layer-2 `PrismOverlayHostView` 新增 `NSTrackingArea`（`NSTrackingMouseMoved | NSTrackingCursorUpdate | NSTrackingActiveInKeyWindow | NSTrackingInVisibleRect`），在 `updateTrackingAreas` 更新、销毁时移除；指针命中 `prism_bridge_window_hit_test_overlay == 1` 时拦截 `mouseMoved:` / `cursorUpdate:` 并强制应用 `[macos_nscursor_for_kind(h->current_cursor_kind) set]`，未命中时透传不拦截。
  - 改动后运行 `bash scripts/update-mbti.sh`（零漂移）与 `bash scripts/ci.sh` 全绿，推送检查点提交至 `origin prism-multiwindow-context-external-drain-and-embedder-host`。
- **证据位置**：`docs/prism-multiwindow-context-external-drain-and-embedder-host/prism-multiwindow-context-external-drain-and-embedder-host-acceptance.md`
- **本轮用量**：无
- **活动墙钟**：约 1 分钟
- **下一步**：等待 `M-03.S1` 工作者完成实现、门禁验证、检查点提交与提案，随后派发 `c=3` 独立验收者。

## c3 · 工作者（M-03.S1）

- **模型与强度**：Gemini 4 Neon / High（`invoke_subagent` `TypeName: "self"`, `Model: "inherit"`）
- **结论**：完成 `M-03.S1` 全部实现与验证（`D-04` / `REQ-04` / `N-03`：`NativeSlotRegistry::is_slot_focusable` 与 `ViewCtx`/`AppSession`/`DesktopRuntime`/`MultiWindowVirtualHost`/`VirtualHost`/`DesktopApp` `request_focus_native_slot` 正向聚焦通道及内部焦点/IME 清零；macOS `PRISM_MACOS_DEFERRED_FOCUS_NATIVE_SLOT` 帧后安全点移交 `firstResponder` 与 `pending_focus_native_slot_id` 合并帧重试；只读匹配 `macos_matches_key_equiv_dedup`、`prism_macos_host_try_handle_key_equivalent` 忙态/去重/非重入延迟同步与单窗口/noop 帧/`prism_macos_app` 安全点全路径排空；Layer-2 `PrismOverlayHostView` `NSTrackingArea` 与活跃浮层 `mouseMoved:`/`cursorUpdate:` 光标遮挡及非浮层透传），`bash scripts/update-mbti.sh` 零漂移且 `bash scripts/ci.sh` 全绿通过（`native 341/341`、`js 335/335`、`wasm-gc 335/335`、`C11_ROUNDTRIP_PASS tests=53`、`MACOS_HOST_PASS tests=115`、`WINDOWS_STATIC_OK`、`EXTERNAL_APP_INTEGRATION_PASS`），检查点提交 `8aea06009285c3d5cb960fd973c97f450724b798` 已推送至 `origin/prism-multiwindow-context-external-drain-and-embedder-host`，里程碑 `M-03` 已标 `待审`，并在 `acceptance.md` 写入客观「工作者提案」。
- **上一轮预期核对**：无（工作者不自评预期，交由 `c=3` 独立验收者核对）。
- **本轮预期与预计投入**：无（由独立验收者写下下一圈预期）。
- **偏离说明**：无（`PrismOverlayHostView` 在非浮层命中 `hit == 0` 时不调用 `[super cursorUpdate:event]` 以避免 AppKit 响应链向 `NSWindow` 冒泡重置底层 `ExternalView` 光标，且 `cursorUpdate:` 命中浮层时直接应用目标光标而不触发 `invalidateCursorRectsForView:` 防止递归，完全满足 `D-04` 目的）。
- **证据位置**：
  - 提交 `8aea06009285c3d5cb960fd973c97f450724b798`（`origin/prism-multiwindow-context-external-drain-and-embedder-host`）
  - `docs/prism-multiwindow-context-external-drain-and-embedder-host/evidence/cycle-3/ci.log`
  - `docs/prism-multiwindow-context-external-drain-and-embedder-host/prism-multiwindow-context-external-drain-and-embedder-host-acceptance.md`（「工作者提案」）
- **本轮用量**：无（执行环境未上报 token/费用）
- **活动墙钟**：约 20 分钟
- **下一步**：交由主 agent 派发 `c=3` 独立验收者复验 `M-03`（提交 `8aea06009285c3d5cb960fd973c97f450724b798`）。

## c3-accept-dispatch · 主 agent（派发 c=3 独立验收者）

- **模型与强度**：Gemini 4 Neon / High（验收者指定：Gemini 4 Neon / High）
- **结论**：已核实 `M-03.S1` 检查点提交 `8aea06009285c3d5cb960fd973c97f450724b798` 已推送至 `origin/prism-multiwindow-context-external-drain-and-embedder-host`、里程碑 `M-03` 已标 `待审` 且验收记录末尾已写入「工作者提案」，现派发新 `c=3` 独立验收者执行独立复验。
- **证据位置**：`docs/prism-multiwindow-context-external-drain-and-embedder-host/prism-multiwindow-context-external-drain-and-embedder-host-acceptance.md`
- **本轮用量**：无
- **活动墙钟**：约 1 分钟
- **下一步**：等待 `c=3` 独立验收者返回结论。

## c3 · 独立验收者（M-03.S1 / M-03）

- **模型与强度**：Gemini 4 Neon / High（`invoke_subagent` `TypeName: "self"`, `Model: "inherit"`）
- **结论**：`接受`（`M-03` 标为 `已完成`，`R-05` 标为 `已退休`，`milestones` 更新为 `3/5`，`risks` 更新为 `5/6`，`current-milestone` 推进至 `M-04`，`next-step` 置为 `M-04.S1`，`progress` 追加 `3`）。
- **设计差异核对**：`diff approved-d0` 仅显示 `c=1`/`c=2` 验收状态更新与 `M-03` 标 `待审`，零冻结项越界。
- **上一轮预期核对（对照 `c=2` 验收者预期）**：
  1. 「三后端同构单测（`native`/`js`/`wasm-gc`）覆盖 `ViewCtx::request_focus_native_slot` 有效/隐藏/非法 `slot_id` 边界及内部焦点彻底清零（`has_focused_editor=0`/`focused_key_utf16_len=0`），`check-rc-cleanup.sh` `violations=0 unknown=0`」——**命中**（独立干净克隆实测 `native 341/341`、`js 335/335`、`wasm-gc 335/335`，`src/app/focus_native_slot_test.mbt` 全覆盖有效/隐藏/祖先隐藏/动态卸载/非法/未注册边界与 IME 取消；`RC_CLEANUP_PASS files=42 audited_structs=35 closure_enums=2 violations=0 unknown=0`；证据：`evidence/cycle-3/verifier_clean_clone_ci.log`）。
  2. 「`test_macos_host.m` 覆盖正向聚焦原生槽位无 `focus_pullback` 震荡、`prism_macos_host_try_handle_key_equivalent`（忙态/去重/延迟副作用/既有 `F02` 不退化）与 Layer-2 `PrismOverlayHostView` 活跃浮层悬停光标遮挡，200 轮长稳与全部宿主计数零泄漏」——**命中**（独立干净克隆 `MACOS_HOST_PASS tests=115 bytes_rc=9223/9223 ct_live=0 ct_retain_anomalies=0 image_live=0 video_slots_live=0 video_pools_live=0 video_buffers_live=0 runtime_clean=1`，含 3 项 `M-03` 专项测试、既有 `F02` sync/vsync_coalescing 双模式去重回归、`ENDURANCE_200_MACOS_PASS`、`VIDEO_ENDURANCE_200_PASS`；证据：`evidence/cycle-3/verifier_clean_clone_ci.log`）。
  3. 「`bash scripts/update-mbti.sh` 零漂移且 `bash scripts/ci.sh` 全绿，推送检查点提交并标 `M-03` 为 `待审`」——**命中**（`HEAD` 与 `origin/prism-multiwindow-context-external-drain-and-embedder-host` 同指 `8aea06009285c3d5cb960fd973c97f450724b798`，独立干净克隆 `MBTI_ZERO_DRIFT=1`、`bash scripts/ci.sh` 退出码 `0`）。
  - 投入对照：预计工作者 `20–30m`、实测 `~20m`（3/3 主要预期全部一次命中）；预计验收者 `6–8m`、实测 `~5m`。
- **本轮预期与预计投入（下一圈 `M-04.S1`）**：
  1. `test_macos_host.m` 新增 `BT.601` 有限/全范围 NV12 GPU 像素回读、默认 `BT.709` 兼容、`CVBufferSetAttachment` 附件一致性（含 `N-05`）与非法参数测试全部通过，`MACOS_HOST_PASS` 零视频/内存泄漏。
  2. `scripts/test-external-app.sh` 新增无头嵌入式 CLI 通过 `scripts/build-macos-host-lib.sh`（冷/热缓存 + `--print-cflags`/`--print-ldflags`）编译运行及 `scripts/build-macos-app.sh --extra-cxxflags "-std=c++20 -fno-exceptions -fno-rtti"` 混编隔离与负向参数校验全部通过。
  3. `README.mbt.md`（与 `src/README.mbt.md` 逐字节一致）、`docs/agent-project-profile.md`、`docs/desktop-architecture-overview.md` 同步精确导出数 `59`，`bash scripts/check-docs.sh`、`bash scripts/check-rc-cleanup.sh`、`bash scripts/test-external-app.sh`、`bash scripts/ci.sh` 全部退出码 `0`，检查点推送远端且 `M-04` 标为 `待审`。
  - 预计投入：工作者约 `20–30 分钟`，验收者约 `6–8 分钟`。
- **偏离说明**：核对工作者偏离（`PrismOverlayHostView` 在 `hit == 0` 时不调用 `[super cursorUpdate:event]` 防 AppKit 重置底层外部视图光标，`hit == 1` 时直接 `[target set]` 防递归）：完全满足 `D-04` 浮层光标遮挡与非浮层透传目的，予以认可。
- **证据位置**：
  - `docs/prism-multiwindow-context-external-drain-and-embedder-host/evidence/cycle-3/verifier_clean_clone_ci.log`（独立干净克隆 `8aea06009285c3d5cb960fd973c97f450724b798` 完整复验日志）
  - `docs/prism-multiwindow-context-external-drain-and-embedder-host/prism-multiwindow-context-external-drain-and-embedder-host-acceptance.md`
- **本轮用量**：无（执行环境未上报 token/费用）
- **活动墙钟**：约 5 分钟（含 2m32s 独立干净克隆全量 `ci.sh` 复验）
- **下一步**：由主 agent 派发 `M-04.S1` 工作者实现 `D-05` 与 `D-06`（`REQ-05`、`REQ-06`、`N-05`）。

## c4-dispatch · 主 agent（处理 c=3 结论并派发 M-04.S1 工作者）

- **模型与强度**：Gemini 4 Neon / High（工作者指定：Gemini 4 Neon / High）
- **结论**：`c=3` 独立验收者结论为 `接受`（`M-03` -> `已完成`，`R-05` -> `已退休`，`milestones: 3/5`，`risks: 5/6`，`cycle: 3/6`，`next-step: M-04.S1`，0 阻塞缺陷）。现派发 `M-04.S1` 工作者实现 `D-05`、`D-06`（`REQ-05`、`REQ-06`、`N-05`）。
- **派发给工作者的已核实事实线索**：
  - `platforms/macos/prism_macos_video.{h,m}:25-95,1336-1355`（`N-05`）：`prism_video_uniforms_t` 已有预留 `uint32_t pad0` 可直接复用为 `uint32_t color_matrix`（`0u = BT.709` 默认，`1u = BT.601`）；Metal `prism_video_nv12_fs` 中 `BT.601` 系数为 `1.402 / -0.344136 / -0.714136 / 1.772`；设置 `kCVImageBufferYCbCrMatrix_ITU_R_601_4` 时同步核对 `kCVImageBufferColorPrimariesKey`（如 `kCVImageBufferColorPrimaries_SMPTE_C`）与 `kCVImageBufferTransferFunctionKey`（如 `kCVImageBufferTransferFunction_ITU_R_709_2`），确保 IOSurface 回退层与 Metal 着色器一致；`submit_video_cvpixelbuffer` 优先识别输入 `CVPixelBuffer` 已附带的 `kCVImageBufferYCbCrMatrixKey`，缺失时回退槽位配置的矩阵。
  - `scripts/build-macos-app.sh:340-415,525-605`：复用 `split_shell_flags` 解析可重复 `--extra-cxxflags <flags>`，严格仅传给 `.mm`/`.cc`/`.cpp` 的 `clang++` 编译命令，绝不传给 `.c`/`.m`。
  - `scripts/build-macos-host-lib.sh`（新建并 `chmod +x`）：按全部共享 C11 源（`platforms/shared/prism_{wire,a11y_tree,menu_tree,text_pool,image_pool,native_slot_tree,spine_bridge}.c`）+ macOS 宿主 `.m` 源（`platforms/macos/prism_macos_{text,a11y,menu,video,host,app}.m`，不含 `prism_demo_app.m`）+ 关联头文件 + `clang --version` 计算 SHA-256 内容寻址缓存，支持 `--out-lib <path>`、`--print-cflags`、`--print-ldflags`、`--prism-root`、`--cache-dir`、`--force`；路径全动态解析，零私有绝对路径。
  - `scripts/test-external-app.sh`：在 `Darwin` 分支增补无头 CLI 通过 `build-macos-host-lib.sh`（冷/热缓存 + `--print-cflags`/`--print-ldflags`）编跑 E2E 及 `build-macos-app.sh --extra-cxxflags "-std=c++20 -fno-exceptions -fno-rtti"` 隔离与负向校验（确保 Linux/Windows 分支零影响）。
  - 文档同步：同步更新 `README.mbt.md`（同步保持 `src/README.mbt.md` 逐字节一致，且过 `moon fmt --check ./src README.mbt.md`）、`docs/agent-project-profile.md`、`docs/desktop-architecture-overview.md` 中的新能力与精确导出数 `59`；严守零下游业务名、零私有路径、四只读上游零污染。
  - 提交前运行 `bash scripts/update-mbti.sh`、`bash scripts/check-docs.sh`、`bash scripts/check-rc-cleanup.sh`、`bash scripts/test-external-app.sh` 与 `bash scripts/ci.sh` 全绿并推送至 `origin prism-multiwindow-context-external-drain-and-embedder-host`。
- **证据位置**：`docs/prism-multiwindow-context-external-drain-and-embedder-host/prism-multiwindow-context-external-drain-and-embedder-host-acceptance.md`
- **本轮用量**：无
- **活动墙钟**：约 1 分钟
- **下一步**：等待 `M-04.S1` 工作者完成实现、四项门禁验证、检查点提交与提案，随后派发 `c=4` 独立验收者。

## c4-worker · 工作者（M-04.S1）

- **模型与强度**：Gemini 4 Neon / High（`invoke_subagent` `TypeName: "self"`, `Model: "inherit"`）
- **结论**：完成 `M-04.S1` 全部实现与验证（`D-05` / `D-06` / `REQ-05` / `REQ-06` / `N-05`：`platforms/macos/prism_macos_video.{h,m}` `BT.601`/`BT.709` 色彩矩阵与 `CVBufferSetAttachment` 同步及 `submit_video_cvpixelbuffer` 附件优先回退；`test_macos_host.m` `BT.601` 有限/全范围 GPU 像素回读与附件单测；新建 `scripts/build-macos-host-lib.sh` SHA-256 内容寻址缓存与 `--print-cflags`/`--print-ldflags`；`scripts/build-macos-app.sh` `--extra-cxxflags` 严格 C++/ObjC++ 隔离；`scripts/test-external-app.sh` 无头嵌入式 CLI 与 C++20 混编隔离/负向校验；同步 `README.mbt.md`[与 `src/README.mbt.md` 逐字节一致]、`docs/agent-project-profile.md`、`docs/desktop-architecture-overview.md` 精确导出数 `59`），`bash scripts/update-mbti.sh` 零漂移且 `check-docs.sh`、`check-rc-cleanup.sh`、`test-external-app.sh`、`ci.sh` 全绿通过（`MACOS_HOST_PASS tests=116`、`EXTERNAL_MACOS_EXTRA_CXXFLAGS_PASS`、`EXTERNAL_EMBEDDER_HOST_LIB_CLI_PASS`、`EXTERNAL_MACOS_HOST_LIB_PASS`、`DOCS_CHECK_PASS docs=4 links=85 scanned_files=189`），检查点提交 `f0ffbf67ed48184c10a01d25a0475b8e016a92a3` 已推送至 `origin/prism-multiwindow-context-external-drain-and-embedder-host`，里程碑 `M-04` 已标 `待审`，并在 `acceptance.md` 写入客观「工作者提案」。
- **上一轮预期核对**：无（工作者不自评预期，交由 `c=4` 独立验收者核对）。
- **本轮预期与预计投入**：无（由独立验收者写下下一圈预期）。
- **偏离说明**：无（在 `prism_macos_video.h` 附加只读检视辅助 `prism_macos_host_get_video_slot_pixel_buffer` 与 `prism_macos_video_slot_info_t.color_matrix` 尾字段，供单测直接核验 `CVBufferSetAttachment` 并保持 100% 向后兼容）。
- **证据位置**：
  - 提交 `f0ffbf67ed48184c10a01d25a0475b8e016a92a3`（`origin/prism-multiwindow-context-external-drain-and-embedder-host`）
  - `docs/prism-multiwindow-context-external-drain-and-embedder-host/evidence/cycle-4/worker_ci.log`
  - `docs/prism-multiwindow-context-external-drain-and-embedder-host/evidence/cycle-4/worker_check_docs.log`
  - `docs/prism-multiwindow-context-external-drain-and-embedder-host/evidence/cycle-4/worker_check_rc.log`
  - `docs/prism-multiwindow-context-external-drain-and-embedder-host/evidence/cycle-4/worker_test_external_app.log`
  - `docs/prism-multiwindow-context-external-drain-and-embedder-host/prism-multiwindow-context-external-drain-and-embedder-host-acceptance.md`（「工作者提案」）
- **本轮用量**：无（执行环境未上报 token/费用）
- **活动墙钟**：约 18 分钟
- **下一步**：交由主 agent 派发 `c=4` 独立验收者复验 `M-04`（提交 `f0ffbf67ed48184c10a01d25a0475b8e016a92a3`）。

## c4-accept-dispatch · 主 agent（派发 c=4 独立验收者）

- **模型与强度**：Gemini 4 Neon / High（验收者指定：Gemini 4 Neon / High）
- **结论**：已核实 `M-04.S1` 检查点提交 `f0ffbf67ed48184c10a01d25a0475b8e016a92a3` 已推送至 `origin/prism-multiwindow-context-external-drain-and-embedder-host`、里程碑 `M-04` 已标 `待审` 且验收记录末尾已写入「工作者提案」，现派发新 `c=4` 独立验收者执行独立复验。
- **证据位置**：`docs/prism-multiwindow-context-external-drain-and-embedder-host/prism-multiwindow-context-external-drain-and-embedder-host-acceptance.md`
- **本轮用量**：无
- **活动墙钟**：约 1 分钟
- **下一步**：等待 `c=4` 独立验收者返回结论。

## c4 · 独立验收者（M-04.S1 / M-04）

- **模型与强度**：Gemini 4 Neon / High（`invoke_subagent` `TypeName: "self"`, `Model: "inherit"`）
- **结论**：`接受`（`M-04` 标为 `已完成`，`milestones` 更新为 `4/5`，`risks` 保持 `5/6`[仅 `R-06` 待 `M-05` 三平台 CI 退休]，`current-milestone` 推进至 `M-05`，`next-step` 置为 `M-05.S1`，`progress` 追加 `4`）。
- **设计差异核对**：`diff approved-d0` 仅显示 `c=1`/`c=2`/`c=3` 验收状态更新与 `M-04` 标 `待审`，零冻结项越界。
- **上一轮预期核对（对照 `c=3` 验收者预期）**：
  1. 「`test_macos_host.m` 新增 `BT.601` 有限/全范围 NV12 GPU 像素回读、默认 `BT.709` 兼容、`CVBufferSetAttachment` 附件一致性（含 `N-05`）与非法参数测试全部通过，`MACOS_HOST_PASS` 零视频/内存泄漏」——**命中**（独立干净克隆实测 `m04_macos_video_bt601_bt709_color_matrix_and_attachments (bars_420f+420v=OK green_601=255 green_709=216 cvpb_att+fallback+invalid=OK live=0)`、`MACOS_HOST_PASS tests=116 bytes_rc=9224/9224 ct_live=0 ct_retain_anomalies=0 image_live=0 video_slots_live=0 video_pools_live=0 video_buffers_live=0 runtime_clean=1`；证据：`evidence/cycle-4/verifier_clean_clone_ci.log`）。
  2. 「`scripts/test-external-app.sh` 新增无头嵌入式 CLI 通过 `scripts/build-macos-host-lib.sh`（冷/热缓存 + `--print-cflags`/`--print-ldflags`）编译运行及 `scripts/build-macos-app.sh --extra-cxxflags "-std=c++20 -fno-exceptions -fno-rtti"` 混编隔离与负向参数校验全部通过」——**命中**（独立干净克隆实测 `EXTERNAL_MACOS_BUILD_NEG_PASS cases=10`、`EXTERNAL_MACOS_EXTRA_CXXFLAGS_PASS cxx20=1 no_exceptions=1 no_rtti=1 c_isolated=1 m_isolated=1 sum=170`、`MACOS_HOST_LIB_OK cache=miss/hit/forced objects=13`、影子目录头文件变更失效校验、`EXTERNAL_EMBEDDER_HOST_LIB_CLI_PASS drain=1 bt601=1 app_live=0 video_live=0 moonbit_init=1 bytes_rc=1/1 runtime_clean=1`、`EXTERNAL_MACOS_HOST_LIB_PASS cold_hit_force_invalidate=1 neg_cases=4`；证据：`evidence/cycle-4/verifier_clean_clone_ci.log`）。
  3. 「`README.mbt.md`（与 `src/README.mbt.md` 逐字节一致）、`docs/agent-project-profile.md`、`docs/desktop-architecture-overview.md` 同步精确导出数 `59`，`bash scripts/check-docs.sh`、`bash scripts/check-rc-cleanup.sh`、`bash scripts/test-external-app.sh`、`bash scripts/ci.sh` 全部退出码 `0`，检查点推送远端且 `M-04` 标为 `待审`」——**命中**（`HEAD` 与 `origin/prism-multiwindow-context-external-drain-and-embedder-host` 同指 `f0ffbf67ed48184c10a01d25a0475b8e016a92a3`，`src/README.mbt.md -> ../README.mbt.md` 逐字节一致，`MBTI_ZERO_DRIFT=1`，`DOCS_CHECK_PASS docs=4 links=85 scanned_files=189 root_pub=1 app_leaks=0`，`RC_CLEANUP_PASS files=42 audited_structs=35 closure_enums=2 violations=0 unknown=0`，`ci.sh` 退出码 `0`；证据：`evidence/cycle-4/verifier_clean_clone_ci.log`）。
  - 投入对照：预计工作者 `20–30m`、实测 `~18m`（3/3 主要预期全部一次命中）；预计验收者 `6–8m`、实测 `~5m`。
- **本轮预期与预计投入（下一圈 `M-05.S1`）**：
  1. 分支无 rebase 合入最新 `origin/main` 后，本地五大发布门禁（`ci.sh`、`check-docs.sh`、`check-rc-cleanup.sh`、`test-external-app.sh`、`verify-clean-clone.sh`）全部退出码 `0`，`.mbti` 零漂移且四只读上游零污染。
  2. PR 在 GitHub Actions `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台全部通过（退休 `R-06`），零跳过、零失败。
  3. PR 以 `--merge` 合入 `origin/main`（未传 `--delete-branch`），`origin/main` 包含合并提交且 `M-05` 标为 `待审`。
  - 预计投入：工作者约 `25–40 分钟`（含 `verify-clean-clone.sh` 与三平台 CI 等待），验收者约 `8–12 分钟`（`origin/main` 干净克隆最终复验）。
- **偏离说明**：核对工作者在 `prism_macos_video.h` 附加只读检视辅助 `prism_macos_host_get_video_slot_pixel_buffer`（borrowed）与 `prism_macos_video_slot_info_t.color_matrix` 尾字段，保持 100% 向后兼容并便于单测直验 `CVBufferSetAttachment`，予以认可。
- **证据位置**：
  - `docs/prism-multiwindow-context-external-drain-and-embedder-host/evidence/cycle-4/verifier_clean_clone_ci.log`（独立干净克隆 `f0ffbf67ed48184c10a01d25a0475b8e016a92a3` 完整复验日志）
  - `docs/prism-multiwindow-context-external-drain-and-embedder-host/prism-multiwindow-context-external-drain-and-embedder-host-acceptance.md`
- **本轮用量**：无（执行环境未上报 token/费用）
- **活动墙钟**：约 5 分钟（含 3m5s 独立干净克隆全量 `ci.sh` 复验）
- **下一步**：由主 agent 派发 `M-05.S1` 工作者执行合入 `origin/main` 与三平台 PR CI 发布闭环（`REQ-07`、退休 `R-06`）。

## c5-dispatch · 主 agent（处理 c=4 结论并派发 M-05.S1 工作者）

- **模型与强度**：Gemini 4 Neon / High（工作者指定：Gemini 4 Neon / High）
- **结论**：`c=4` 独立验收者结论为 `接受`（`M-04` -> `已完成`，`milestones: 4/5`，`risks: 5/6`，`cycle: 4/6`，`next-step: M-05.S1`，0 阻塞缺陷）。现派发 `M-05.S1` 工作者完成最新 `origin/main` 合入、本地五大发布门禁、PR 创建/转正、三平台 GitHub Actions 全绿守望与 `--merge` 合入 `origin/main`（退休 `R-06`）。
- **派发给工作者的已核实事实线索**：
  - 合入流程严格按任务特定说明第 5 条：`git fetch origin && git merge --no-edit origin/main`（禁止 rebase）-> 本地五门禁（`bash scripts/update-mbti.sh` 零漂移 + `bash scripts/ci.sh` + `bash scripts/check-docs.sh` + `bash scripts/check-rc-cleanup.sh` + `bash scripts/test-external-app.sh` + `bash scripts/verify-clean-clone.sh`）-> `git push -u origin prism-multiwindow-context-external-drain-and-embedder-host` -> `gh pr create --base main --head prism-multiwindow-context-external-drain-and-embedder-host --fill`（或 `gh pr ready`）。
  - 轮询检查注册：`until [ "$(gh pr checks prism-multiwindow-context-external-drain-and-embedder-host --json name --jq 'length' 2>/dev/null || echo 0)" -gt 0 ]; do sleep 3; done`（严禁裸用 `until gh pr checks ...`）；随后执行 `gh pr checks prism-multiwindow-context-external-drain-and-embedder-host --watch`。
  - 核实 `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台全绿；若遇真实编译/测试失败（尤其是 `windows-latest` MSVC）须在分支根因修复、重过本地门禁并推送重测；若遇托管 runner 瞬态排队取消则按「资源等待不结束轮次」用 `gh run rerun <run_id> --failed` 重跑并继续等待。
  - 全绿后执行 `gh pr merge prism-multiwindow-context-external-drain-and-embedder-host --merge`（**切勿**传 `--delete-branch`），`git fetch origin` 核对 `origin/main` 已含合并提交；不要把未跟踪的流程目录 `docs/prism-multiwindow-context-external-drain-and-embedder-host/` 提交进产品 PR（由主 agent 在终态验收通过后统一落盘）。
- **证据位置**：`docs/prism-multiwindow-context-external-drain-and-embedder-host/prism-multiwindow-context-external-drain-and-embedder-host-acceptance.md`
- **本轮用量**：无
- **活动墙钟**：约 1 分钟
- **下一步**：等待 `M-05.S1` 工作者完成三平台 PR CI 合入 `origin/main` 并写入提案，随后派发 `c=5` 独立验收者在 `origin/main` 干净克隆上做终态复验。

## c5-worker · 工作者（M-05.S1）

- **模型与强度**：Gemini 4 Neon / High（`invoke_subagent` `TypeName: "self"`, `Model: "inherit"`）
- **结论**：完成 `M-05.S1` 全部执行与发布闭环：分支无 rebase 合入最新 `origin/main`（`Already up to date.`），本地六项发布门禁（`update-mbti.sh` 零漂移、`ci.sh`、`check-docs.sh`、`check-rc-cleanup.sh`、`test-external-app.sh`、`verify-clean-clone.sh`）全部退出码 `0`；推送分支创建 PR #23（`https://github.com/fluxionlab/prism/pull/23`），GitHub Actions Run `51935982667` 在 attempt `3` 实现 `ubuntu-latest`（`4m28s`，job `160586159498`）、`windows-latest`（`7m21s`，job `160586159020`，`WINDOWS_HOST_PASS tests=86` 含 `m01_windows_spawn_token_raise_window_and_readonly_editor_collab`）与 `macos-latest`（`6m52s`，job `160586157356`，`MACOS_HOST_PASS tests=116`）三平台全绿；执行 `gh pr merge --merge`（未传 `--delete-branch`）合入 `origin/main`（合并提交 `85f7ffb5c7345c4669c37ec6038b61078c0c110f`，`git fetch origin` 核实 `f0ffbf67ed48184c10a01d25a0475b8e016a92a3` 为其祖先），里程碑 `M-05` 已标为 `待审`，并在 `acceptance.md` 写入客观「工作者提案」。
- **上一轮预期核对**：无（工作者不自评预期，交由 `c=5` 独立验收者核对）。
- **本轮预期与预计投入**：无（由独立验收者写下最终验收结论）。
- **偏离说明**：无（`macos-latest` 前两次尝试因 GitHub 托管 arm64 runner 容量排队 15m01s 未获分配被取消，严格按「资源等待不结束轮次」使用 `gh run rerun 51935982667 --failed` 重跑并在 attempt `3` 全绿通过）。
- **证据位置**：
  - PR #23：`https://github.com/fluxionlab/prism/pull/23`（合并提交 `85f7ffb5c7345c4669c37ec6038b61078c0c110f`）
  - CI Run `51935982667`：`docs/prism-multiwindow-context-external-drain-and-embedder-host/evidence/cycle-5/{ci_run_51935982667.json,pr_checks.json,pr_pre_merge.json,pr_post_merge.json,ci_three_platform_summary.log}`
  - 本地门禁日志：`docs/prism-multiwindow-context-external-drain-and-embedder-host/evidence/cycle-5/local_{update_mbti,ci,check_docs,check_rc,test_external_app,verify_clean_clone}.log`
  - `docs/prism-multiwindow-context-external-drain-and-embedder-host/prism-multiwindow-context-external-drain-and-embedder-host-acceptance.md`（「工作者提案」）
- **本轮用量**：无（执行环境未上报 token/费用）
- **活动墙钟**：约 54 分钟（含 `7m55s` 本地全量门禁与 `~43m` 三平台 CI 等待/排队重跑）
- **下一步**：交由主 agent 派发 `c=5` 独立验收者在 `origin/main`（`85f7ffb5c7345c4669c37ec6038b61078c0c110f`）干净克隆上复验 `M-05` 及三平台 CI 运行记录。

## c5-accept-dispatch · 主 agent（派发 c=5 独立验收者）

- **模型与强度**：Gemini 4 Neon / High（验收者指定：Gemini 4 Neon / High）
- **结论**：已核实 `M-05.S1` 已推动 PR #23（`https://github.com/fluxionlab/prism/pull/23`）在 GitHub Actions Run `51935982667` 三平台（`ubuntu-latest`/`macos-latest`/`windows-latest`）全绿并 `--merge` 合入 `origin/main`（`85f7ffb5c7345c4669c37ec6038b61078c0c110f`）、里程碑 `M-05` 已标 `待审` 且验收记录末尾已写入「工作者提案」。现派发新 `c=5` 独立验收者在 `origin/main` 干净克隆上复验 `M-05`、三平台 CI 运行记录与终态全部契约。
- **证据位置**：`docs/prism-multiwindow-context-external-drain-and-embedder-host/prism-multiwindow-context-external-drain-and-embedder-host-acceptance.md`
- **本轮用量**：无
- **活动墙钟**：约 1 分钟
- **下一步**：等待 `c=5` 独立验收者返回终态验收结论。

## c5 · 独立验收者（M-05.S1 / M-05）

- **模型与强度**：Gemini 4 Neon / High（`invoke_subagent` `TypeName: "self"`, `Model: "inherit"`）
- **结论**：`不接受`（`M-05` 恢复为 `开放`，`R-06` 保持 `开放`，`milestones` 保持 `4/5`，`risks` 保持 `5/6`，`current-milestone` 保持 `M-05`，`next-step` 保持 `M-05.S1`，`progress` 追加 `4`，`cycle` 推进至 `5/6`）。首次验收不接受，进入 `M-05.S1` 局部返工，不提请复评。
- **设计差异核对**：`diff approved-d0` 仅包含 `c=1..c=4` 验收更新与 `M-05` 标 `待审`，零冻结项越界。
- **上一轮预期核对（对照 `c=4` 验收者预期）**：
  1. 「分支无 rebase 合入最新 `origin/main` 后，本地五大发布门禁（`ci.sh`、`check-docs.sh`、`check-rc-cleanup.sh`、`test-external-app.sh`、`verify-clean-clone.sh`）全部退出码 `0`，`.mbti` 零漂移且四只读上游零污染」——**未命中**（独立在 `origin/main` `85f7ffb5c7345c4669c37ec6038b61078c0c110f` 干净克隆运行 `PRISM_C11=required PRISM_MACOS=required bash scripts/verify-clean-clone.sh` 时，`test_macos_host` 首次即失败于 `test_macos_host.m:16207` `m02_drain: standalone fired pre_tick`[`DEF-02`]；随后 10 连跑同一二进制又复现 2/10 失败于 `test_macos_host.m:16151` `m02_drain: D4 re-enqueued inside D1 did NOT run in round 1`[`DEF-01`]；证据：`evidence/cycle-5/verifier_origin_main_clean_clone.log`、`evidence/cycle-5/verifier_m02_flake_repro.log`）。
  2. 「PR 在 GitHub Actions `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台全部通过（退休 `R-06`），零跳过、零失败」——**命中**（独立拉取 PR #23 与 Run `51935982667` 三平台作业日志核实全绿，含 `windows-latest` MSVC `WINDOWS_HOST_PASS tests=86` 与 `m01_windows_spawn_token_raise_window_and_readonly_editor_collab`；因需提交新修复 PR 再过三平台 CI，`R-06` 延至最终 PR 绿灯后退休；证据：`evidence/cycle-5/verifier_ci_run_51935982667_logs.log`）。
  3. 「PR 以 `--merge` 合入 `origin/main`（未传 `--delete-branch`），`origin/main` 包含合并提交且 `M-05` 标为 `待审`」——**命中**（PR #23 已以 `--merge` 合入 `origin/main` `85f7ffb5c7345c4669c37ec6038b61078c0c110f`，未删除分支、未混入任务流程目录）。
  - 投入对照：预计工作者 `25–40m`、实测 `~54m`（含 `macos-latest` 两次 runner 排队重跑，且预期 1 未命中）；预计验收者 `8–12m`、实测 `~10m`。
- **缺陷检索行**：
  - `prism_macos_app_pump_once 单轮外部排空被 [NSApp nextEventMatchingMask:] 回调 app_wake_source_perform 二次排空提前执行 D4 | REQ-03 / D-03 | 异步竞态·platforms/macos | 单次 pump_once 内 app_wake_source_perform 未检查本轮已执行快照；原测试未预先投递 NSEvent 确定性触发事件排空 | DEF-01（阻塞 M-05，开放） | evidence/cycle-5/verifier_m02_flake_repro.log`
  - `test_macos_host.m:16205 与 15843-15844 裸调单/双次 CFRunLoopRunInMode(..., true) 被无关系统 RunLoop 源抢占导致漏调 app->wake_source | REQ-03 / REQ-07 | 异步竞态·platforms/macos | 未考虑主 CFRunLoop 存在其他系统/AppKit 源先于 wake_source 触发 | DEF-02（阻塞 M-05，开放） | evidence/cycle-5/verifier_origin_main_clean_clone.log`
- **本轮预期与预计投入（下一圈 `M-05.S1` 局部返工）**：
  1. `DEF-01`（`prism_macos_app_pump_once` 单轮有界快照守卫 + 确定性 `NSEvent` 回归用例先红后绿）与 `DEF-02`（`test_macos_host.m:16205,15843-15844` RunLoop 等待稳态修复）闭合，`test_macos_host` 连续运行 10 次 `10/10` 通过零泄漏。
  2. 合入最新 `origin/main` 并修复后，本地五大发布门禁（`update-mbti.sh` 零漂移、`ci.sh`、`check-docs.sh`、`check-rc-cleanup.sh`、`test-external-app.sh`、`verify-clean-clone.sh`）全部退出码 `0`，四只读上游 `dirty=0`。
  3. 推送分支创建新 PR，GitHub Actions `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台全绿并以 `--merge` 合入 `origin/main`（不传 `--delete-branch`），`M-05` 重新标为 `待审`。
  - 预计投入：工作者局部返工约 `20–35 分钟`，验收者约 `8–12 分钟`。
- **偏离说明**：无。
- **证据位置**：
  - `docs/prism-multiwindow-context-external-drain-and-embedder-host/evidence/cycle-5/verifier_origin_main_clean_clone.log`
  - `docs/prism-multiwindow-context-external-drain-and-embedder-host/evidence/cycle-5/verifier_m02_flake_repro.log`
  - `docs/prism-multiwindow-context-external-drain-and-embedder-host/evidence/cycle-5/verifier_ci_run_51935982667_logs.log`
  - `docs/prism-multiwindow-context-external-drain-and-embedder-host/prism-multiwindow-context-external-drain-and-embedder-host-acceptance.md`
- **本轮用量**：无（执行环境未上报 token/费用）
- **活动墙钟**：约 10 分钟（含 `origin/main` 干净克隆核验、三平台 CI 日志核查及 10 连跑竞态复现）
- **下一步**：由主 agent 按 `acceptance.md` 续用或派发工作者局部返工 `M-05.S1` 闭合 `DEF-01`、`DEF-02` 并经新 PR 三平台 CI 全绿 `--merge` 合入 `origin/main`。

## c6-rework-dispatch · 主 agent（处理 c=5 不接受结论并续用 M-05.S1 工作者局部返工）

- **模型与强度**：Gemini 4 Neon / High（续用原 `M-05.S1` 工作者，第 1 次续用，未触及复评条件）
- **结论**：`c=5` 独立验收者在 `origin/main`（`85f7ffb5c7345c4669c37ec6038b61078c0c110f`）干净克隆最终复验中发现 2 项阻塞缺陷（`DEF-01`：`prism_macos_app_pump_once` 与 `app_wake_source_perform` 单轮有界快照竞态；`DEF-02`：`test_macos_host.m:16205,15843-15844` 裸调单/双次 `CFRunLoopRunInMode(..., true)` 被无关系统源抢先返回），结论为 `不接受`（`M-05` 恢复 `开放`，`R-06` 保留 `开放`，`cycle: 5/6`，`next-step: M-05.S1`）。属本步首次 `不接受`，按「验收的范围与局部保留续验」直接续用原 `M-05.S1` 工作者（`cab232d2-fc07-4c82-8ed4-9ad209e9b3cb`）局部返工闭合 `DEF-01`、`DEF-02`，经确定性回归先红后绿、`test_macos_host` 10/10 连跑全绿、本地五门禁与新 PR 三平台 CI 全绿后 `--merge` 合入 `origin/main`。
- **证据位置**：`docs/prism-multiwindow-context-external-drain-and-embedder-host/prism-multiwindow-context-external-drain-and-embedder-host-acceptance.md`、`docs/prism-multiwindow-context-external-drain-and-embedder-host/evidence/cycle-5/`
- **本轮用量**：无
- **活动墙钟**：约 1 分钟
- **下一步**：等待 `M-05.S1` 局部返工工作者闭合 `DEF-01`/`DEF-02`、推送新 PR 三平台全绿合入 `origin/main` 并写入提案，随后派发 `c=6` 独立验收者做终态局部续验与 `origin/main` 干净克隆核验。

## c6-worker · 工作者（M-05.S1 局部返工）

- **模型与强度**：Gemini 4 Neon / High（`invoke_subagent` `TypeName: "self"`, `Model: "inherit"`）
- **结论**：完成 `M-05.S1` 局部返工，闭合 `DEF-01`（`platforms/macos/prism_macos_app.m` 单次 `prism_macos_app_pump_once` 至多 1 轮外部排空快照守卫与退栈后 `wake_source` 重置位）与 `DEF-02`（`platforms/macos/test_macos_host.m` 消除 `m02_dim3_open_window_hook` 与 `Part C` 独立排空对无关系统 RunLoop 源的脆弱依赖），新增确定性回归 `test_m05_def01_pump_once_single_snapshot_with_pending_nsevent` 证实修复前必红（`RED_EXIT_CODE=1`）、修复后转绿且 `test_macos_host` 连续 10 次运行 `10/10` 全通过（`MACOS_HOST_PASS tests=117 runtime_clean=1`）。检查点提交 `0d111d110c61f70f66a7e20f11ccb89c8ebea452` 通过本地六项门禁（`update-mbti.sh` 零漂移、`ci.sh`、`check-docs.sh`、`check-rc-cleanup.sh`、`test-external-app.sh`、`verify-clean-clone.sh`），经 PR #24（`https://github.com/fluxionlab/prism/pull/24`，Run `51944316090` attempt `1` 一次三平台全绿：`ubuntu-latest` `4m36s`、`windows-latest` `6m23s`、`macos-latest` `10m0s`）以 `--merge` 合入 `origin/main`（合并提交 `042ecb46d2b41600bfdf054b11c655747b11a8ad`），`M-05` 已重新标为 `待审` 并在 `acceptance.md` 写入客观「工作者提案」。
- **上一轮预期核对**：无（工作者不自评预期，交由 `c=6` 独立验收者核对）。
- **本轮预期与预计投入**：无（由独立验收者写下最终验收结论）。
- **偏离说明**：无。
- **证据位置**：
  - 修复提交 `0d111d110c61f70f66a7e20f11ccb89c8ebea452`、PR #24 `https://github.com/fluxionlab/prism/pull/24`、合并提交 `042ecb46d2b41600bfdf054b11c655747b11a8ad`（`origin/main`）
  - 先红后绿与 10 连跑：`docs/prism-multiwindow-context-external-drain-and-embedder-host/evidence/cycle-6/{def01_red_before_fix.log,def01_green_after_fix.log,test_macos_host_10x.log}`
  - 本地门禁：`docs/prism-multiwindow-context-external-drain-and-embedder-host/evidence/cycle-6/local_{update_mbti,ci,check_docs,check_rc,test_external_app,verify_clean_clone}.log`
  - PR #24 / CI Run `51944316090`：`docs/prism-multiwindow-context-external-drain-and-embedder-host/evidence/cycle-6/{pr24_checks_watch.log,pr24_checks.json,ci_run_51944316090.json,pr24_pre_merge.json,pr24_post_merge.json,pr24_merge_and_summary.log}`
  - `docs/prism-multiwindow-context-external-drain-and-embedder-host/prism-multiwindow-context-external-drain-and-embedder-host-acceptance.md`（「工作者提案」）
- **本轮用量**：无（执行环境未上报 token/费用）
- **活动墙钟**：约 31 分钟
- **下一步**：交由主 agent 派发 `c=6` 独立验收者在 `origin/main`（`042ecb46d2b41600bfdf054b11c655747b11a8ad`）干净克隆上复验 `M-05`、`DEF-01`/`DEF-02` 闭合、10 连跑与 PR #24 三平台 CI 运行记录。

## c6-accept-dispatch · 主 agent（派发 c=6 独立验收者）

- **模型与强度**：Gemini 4 Neon / High（验收者指定：Gemini 4 Neon / High）
- **结论**：已核实 `M-05.S1` 局部返工提交 `0d111d110c61f70f66a7e20f11ccb89c8ebea452` 闭合 `DEF-01` 与 `DEF-02`、PR #24（`https://github.com/fluxionlab/prism/pull/24`）在 GitHub Actions Run `51944316090`（attempt 1）三平台全绿并 `--merge` 合入 `origin/main`（`042ecb46d2b41600bfdf054b11c655747b11a8ad`）、`M-05` 已标为 `待审` 且验收记录末尾已写入「工作者提案」。现派发新 `c=6` 独立验收者在 `origin/main` 干净克隆上复验 `M-05`、`DEF-01`/`DEF-02` 闭合、10 连跑稳态与三平台 CI 运行记录。
- **证据位置**：`docs/prism-multiwindow-context-external-drain-and-embedder-host/prism-multiwindow-context-external-drain-and-embedder-host-acceptance.md`
- **本轮用量**：无
- **活动墙钟**：约 1 分钟
- **下一步**：等待 `c=6` 独立验收者返回最终验收结论。


## c6 · 独立验收者（M-05.S1 / M-05 终态复验）

- **模型与强度**：Gemini 4 Neon / High（`invoke_subagent` `TypeName: "self"`, `Model: "inherit"`）
- **结论**：`已完成`（`DEF-01`、`DEF-02` 均已闭合，`M-05` 标为 `已完成`，`R-06` 标为 `已退休`，`milestones` 更新为 `5/5`，`risks` 更新为 `6/6`，`progress` 追加 `5`，`cycle` 推进至 `6/6`，`status` 更新为 `已完成`，`next-step` 置为 `无`）。
- **设计差异核对**：`diff approved-d0` 仅含 `c=1..c=4` 验收状态更新与 `M-05` 标 `待审`，零冻结项越界。
- **上一轮预期核对（对照 `c=5` 验收者预期）**：
  1. 「`DEF-01`（`prism_macos_app_pump_once` 单轮有界快照守卫 + 确定性 `NSEvent` 回归用例先红后绿）与 `DEF-02`（`test_macos_host.m:16205,15843-15844` RunLoop 等待稳态修复）闭合，`test_macos_host` 连续运行 10 次 `10/10` 通过零泄漏」——**命中**（独立审计 `85f7ffb..042ecb46` 改动、`def01_red_before_fix.log` 先红断言，并在 `origin/main` `042ecb46d2b41600bfdf054b11c655747b11a8ad` 独立干净克隆上连续运行 `test_macos_host` 10 次实测 `VERIFIER_STABILITY_10X_PASS=10/10`，每次均 `MACOS_HOST_PASS tests=117 runtime_clean=1` 零泄漏；证据：`evidence/cycle-6/verifier_origin_main_macos_10x.log`）。
  2. 「合入最新 `origin/main` 并修复后，本地五大发布门禁（`update-mbti.sh` 零漂移、`ci.sh`、`check-docs.sh`、`check-rc-cleanup.sh`、`test-external-app.sh`、`verify-clean-clone.sh`）全部退出码 `0`，四只读上游 `dirty=0`」——**命中**（在 `origin/main` `042ecb46` 独立干净克隆上零修补运行 `ensure-deps.sh`、`update-mbti.sh`[`MBTI_ZERO_DRIFT=1`]、`invalidate-stale-native-stubs.sh --self-test`[`cases=7`]、`PRISM_C11=required PRISM_MACOS=required bash scripts/verify-clean-clone.sh`[`CLEAN_CLONE_VERIFY_PASS moonbit_init=1 exported=59/59 c11=pass macos=pass`，内含 `DOCS_CHECK_PASS docs=4 links=85 scanned_files=189 root_pub=1 app_leaks=0`、`RC_CLEANUP_PASS files=42 audited_structs=35 closure_enums=2 violations=0 unknown=0`、`native 341/341`、`js 335/335`、`wasm-gc 335/335`、`C11_ROUNDTRIP_PASS tests=53`、`MACOS_HOST_PASS tests=117`、`EXTERNAL_APP_INTEGRATION_PASS os=Darwin`] 与 `test-native-hosts.sh` 全部退出码 `0`，产品纯度净洁且四只读上游 `.deps/{delta,layout,locus,headless}` 均 `dirty=0`；证据：`evidence/cycle-6/verifier_origin_main_clean_clone.log`）。
  3. 「推送分支创建新 PR，GitHub Actions `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台全绿并以 `--merge` 合入 `origin/main`（不传 `--delete-branch`），`M-05` 重新标为 `待审`」——**命中**（独立拉取 PR #24 `https://github.com/fluxionlab/prism/pull/24` 与 Workflow Run `51944316090` attempt `1` 完整三平台日志核实 `ubuntu-latest`/`windows-latest`[`WINDOWS_HOST_PASS tests=86`、`m01_windows_spawn_token_raise_window_and_readonly_editor_collab`、`ENDURANCE_200_WINDOWS_PASS`、`WINDOWS_APP_EXE_OK`]/`macos-latest`[`MACOS_HOST_PASS tests=117`、`m05_def01_pump_once_single_snapshot_with_pending_nsevent`] 一次全绿并以 `--merge` 合入 `origin/main` `042ecb46d2b41600bfdf054b11c655747b11a8ad`，未删分支且未混入任务流程目录；证据：`evidence/cycle-6/verifier_ci_run_51944316090_logs.log`）。
  - 投入对照：预计工作者 `20–35m`、实测 `~31m`（3/3 主要预期全部命中）；预计验收者 `8–12m`、实测 `~18m`（首次本地 clone 误检出本地旧 `main`，即时纠偏为 `refs/remotes/origin/main` `042ecb46` 后完成完整干净克隆与 10 连跑复验）。
- **缺陷检索行（闭合）**：
  - `prism_macos_app_pump_once 单轮外部排空被 [NSApp nextEventMatchingMask:] 回调 app_wake_source_perform 二次排空提前执行 D4 | REQ-03 / D-03 | 异步竞态·platforms/macos | 单次 pump_once 内 app_wake_source_perform 未检查本轮已执行快照；原测试未预先投递 NSEvent 确定性触发事件排空 | DEF-01（已闭合） | 修复提交 0d111d11 / PR #24 合并 042ecb46，evidence/cycle-6/verifier_origin_main_macos_10x.log`
  - `test_macos_host.m:16205 与 15843-15844 裸调单/双次 CFRunLoopRunInMode(..., true) 被无关系统 RunLoop 源抢占导致漏调 app->wake_source | REQ-03 / REQ-07 | 异步竞态·platforms/macos | 未考虑主 CFRunLoop 存在其他系统/AppKit 源先于 wake_source 触发 | DEF-02（已闭合） | 修复提交 0d111d11 / PR #24 合并 042ecb46，evidence/cycle-6/verifier_origin_main_clean_clone.log`
- **本轮预期与预计投入**：无（任务终态 `已完成`）。
- **偏离说明**：无。
- **证据位置**：
  - `docs/prism-multiwindow-context-external-drain-and-embedder-host/evidence/cycle-6/verifier_ci_run_51944316090_logs.log`
  - `docs/prism-multiwindow-context-external-drain-and-embedder-host/evidence/cycle-6/verifier_origin_main_clean_clone.log`
  - `docs/prism-multiwindow-context-external-drain-and-embedder-host/evidence/cycle-6/verifier_origin_main_macos_10x.log`
  - `docs/prism-multiwindow-context-external-drain-and-embedder-host/prism-multiwindow-context-external-drain-and-embedder-host-acceptance.md`
- **本轮用量**：无（执行环境未上报 token/费用）
- **活动墙钟**：约 18 分钟
- **下一步**：交由主 agent 写入终态总结、向用户报告、提交落盘 `docs/prism-multiwindow-context-external-drain-and-embedder-host/` 并合入推送 `main` 后按任务特定说明第 6 条启动队列接力会话。

## 终态总结 · 主 agent

- **终止状态与原因**：`已完成` — 全部 3 项核心目标契约（`C-01`、`C-02`、`C-03`）通过，全部 7 项编号要求（`REQ-01..REQ-07`）100% 完整交付，全部 6 条风险（`R-01..R-06`）退休，全部 5 个里程碑（`M-01..M-05`）`已完成`；PR #23（`https://github.com/fluxionlab/prism/pull/23`，Run `51935982667` 三平台全绿，合并提交 `85f7ffb5c7345c4669c37ec6038b61078c0c110f`）与闭合 `DEF-01`/`DEF-02` 的 PR #24（`https://github.com/fluxionlab/prism/pull/24`，Run `51944316090` attempt `1` 一次三平台全绿，合并提交 `042ecb46d2b41600bfdf054b11c655747b11a8ad`）均已以 `--merge` 合入 `origin/main`，并由 `c=6` 独立验收者在 `origin/main` 干净克隆上完成全部发布门禁与 `test_macos_host` 10/10 连跑稳态最终核验。
- **立项轮数、圈数与里程碑最终状态**：
  - 立项轮数：`design-round = 0/3`（1 次独立评审 `d0` 一次 `通过`）。
  - 执行圈数：`cycle = 6/6`（严格命中立项估算 `C = 6`）。
  - 里程碑最终状态：`M-01` `已完成`（`c=1`）、`M-02` `已完成`（`c=2`）、`M-03` `已完成`（`c=3`）、`M-04` `已完成`（`c=4`）、`M-05` `已完成`（`c=6`；`c=5` 首次验收拦截 `DEF-01`/`DEF-02` 后单次局部返工闭合）。
- **预期核对命中情况**：
  - 立项阶段：`d0` 预期 `2/2` 全命中。
  - 实现验收阶段：6 圈共 `18` 条主要预期，`17` 条命中、`1` 条未命中（`c=5` 预期 1 因 `origin/main` 干净克隆复现 `DEF-01`/`DEF-02` 未命中）；`c=1`、`c=2`、`c=3`、`c=4`、`c=6` 全部 `100%` 命中。
- **评审账本统计**：阻塞问题 `0`、注意事项 `5`（`N-01..N-05`，均已在对应里程碑实现吸收）、驳回 `0`、转换为风险 `0`、范围外 `0`。
- **再入次数与原因**：`reentries = 0`（运行期复评 `0` 次）。
- **实现缺陷、验证缺口与结构性修改**：
  - 实现缺陷 `1` 项（`DEF-01`，已闭合）、验证缺口/范围内测试缺陷 `1` 项（`DEF-02`，已闭合），未闭合缺陷 `0` 项；逃逸类别分布：`A 验证体系缺陷` 1 项（`DEF-02`）、`B 用例不足` 1 项（`DEF-01`）、`C` 0 项。
  - `DEF-01`（`异步竞态·platforms/macos`）：结构性修改为在 `platforms/macos/prism_macos_app.m` 新增 `app_has_pending_external_drain` 并由 `app_wake_source_perform` 与 `prism_macos_app_pump_once` 共守 `app->pump_external_drains_accum`，严格保证单次 `pump_once` 周期内至多执行 1 轮外部排空快照且退栈后对剩余队列保持唤醒源就绪，并增补确定性回归 `test_m05_def01_pump_once_single_snapshot_with_pending_nsevent`（修复前必红、修复后必绿，修复提交 `0d111d110c61f70f66a7e20f11ccb89c8ebea452`）。
  - `DEF-02`（`异步竞态·platforms/macos`）：结构性修改为消除 `platforms/macos/test_macos_host.m` 全部 2 处裸调单/双次 `CFRunLoopRunInMode(..., true)`（`m02_dim3_open_window_hook` 与 `Part C` 独立排空）对主 RunLoop 无关系统源的脆弱依赖，并用独立 `10/10` 连跑稳态验证收口（修复提交 `0d111d110c61f70f66a7e20f11ccb89c8ebea452`）。
- **进度量完整序列**：`milestones_completed(up): 0, 1, 2, 3, 4, 4, 5`。
- **主干既有缺陷及登记**：无（`0` 项）。
- **对编号要求的取舍**：无（`0` 项取舍，`REQ-01..REQ-07` 与四只读上游零改动边界 100% 完整达成）。
- **各角色用量合计与实测单位成本**：
  - Token/费用：执行环境未上报（硬预算 `$0`，实际付费 `$0`）。
  - 实测墙钟：主 agent 累计约 `20 分钟`（立项 `6m` + 调度 `12m` + 终态收尾 `2m`）；独立评审 1 次（`~4 分钟`）；工作者 6 次执行（4 次常规非 CI 实现步：`32m`、`15m`、`20m`、`18m`，均值 `~21.3 分钟/步`；2 次含三平台 CI 的合入步：`54m`[含 `~43m` 排队重跑]、`31m`[含 `10m` 三平台 CI 一次过 + `5m` 10 连跑]）；验收者 6 次执行（`6m`、`5m`、`5m`、`5m`、`10m`、`18m`，均值 `~8.2 分钟/圈`，其中前 4 圈常规步均值 `~5.3 分钟/圈`）；运行期复评次数与圈数之比：`0/6 = 0.0%`。
- **人工介入次数**：`0` 次（全程无人值守闭环）。
- **对协议的改进建议**：
  1. 在涉及 OS RunLoop / 跨线程异步队列的里程碑验收（如 `M-02`）中，单次通过不足以暴露低概率竞态（本次 `DEF-01` 在 `10` 连跑中复现 `2/10`，`DEF-02` 直到 `M-05` 干净克隆才暴露）；建议对新增 RunLoop/多线程异步测试的步默认要求至少 `5–10` 次连续重复执行（证据：`evidence/cycle-5/verifier_m02_flake_repro.log`、`evidence/cycle-6/verifier_origin_main_macos_10x.log`）。
  2. 独立验收者在隔离 worktree 环境中对 `origin/main` 建干净克隆时，默认 `git clone <worktree>` 会检出本地分支而非 `refs/remotes/origin/main`（本次 `c=6` 首次 clone 即遇到该坑并即时纠偏）；建议工作约定明确以 `git clone --no-checkout <repo> <dir> && git -C <dir> checkout refs/remotes/origin/main`（或显式核对 `CLONE_HEAD == origin/main`）作为 `origin/main` 干净克隆的标准做法（证据：`retro.md` `c6 · 独立验收者` 投入对照记录）。
