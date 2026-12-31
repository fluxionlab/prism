# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| N-01 | d0 | note | D-03 SplitPane::apply_geometry 阶段 1 | 建议在阶段 1 完成 false->true 后同步刷新 pane_{a,b}_visible 至 (prev_a\|\|next_a, prev_b\|\|next_b)，再于阶段 3 更新为 (next_a, next_b)，防止 on_change 重入读到旧快照（不阻塞） | note | |
| N-02 | d0 | note | D-02 Windows WM_IME_ENDCOMPOSITION / win_sync_ime_context | 建议在 WM_IME_ENDCOMPOSITION 与 win_sync_ime_context 的 !has_focused_editor 路径一并清零 host->ime_marked_active，与 host->ime_composing 保持对称（不阻塞） | note | |
| N-03 | d0 | note | D-04 @app.split_pane 初始挂载顺序 | 建议在调用 build_a(a_ctx)/build_b(b_ctx) 之前先对 pane_{a,b} 焦点组执行 set_scene_node 与初始 set_visible，确保初始折叠或 second_visible=false 时子构建器内 focused=true 被立即拒焦（不阻塞） | note | |


## d0 · 首次立项独立评审结论：通过

- **核验范围**：独立核对 Task 全部核心目标（1–3）与编号要求（`REQ-01`–`REQ-05`）、设计文档 `D-01`–`D-06`、`R-01`–`R-02`、验收契约 `C-01`–`C-03`、圈计划 `M-01`–`M-03`、估算与硬预算，并亲自核查了 `evidence/d0/*` 全部输出及 `.deps/locus/src/scene/{pkg.generated.mbti,kinematics.mbt}`、`src/focus/{moon.pkg,manager.mbt}`、`src/widgets/split_pane.mbt`、`src/app/{session.mbt,facade.mbt,blueprint.mbt,subtree_shortcut_and_box_focus_test.mbt}`、`platforms/shared/prism_wire.h`、`platforms/macos/{prism_macos_host.m,test_macos_host.m}` 与 `platforms/windows/prism_windows_host.cpp` 源码事实。
- **四项评审条件核验**：
  1. **无未反驳阻塞问题（通过）**：`D-01`–`D-06` 关键路径与源码行号/调用点完全吻合（macOS `macos_sync_editor_focus_state` 5 处调用点、Windows `WM_IME_*` 与 `win_apply_focused_editor_state`、FocusManager 全 5 处 `entry.visible` 读取、`SceneGraph::is_effectively_visible` 未 flush 时动态遍历祖先、ButtonBuilder 落焦链路与默认不抢焦兼容、`macos_try_focus_native_slot` 与 `destroy_wire` 防御点位）；仅记录 3 条非阻塞 `note`（`N-01`–`N-03`）。
  2. **验收契约完整且与价值判断一致（通过）**：`C-01`–`C-03` 覆盖核心目标 1–3 与 `REQ-01`–`REQ-05`，残余容忍均为 `0`，字段齐全，B 类全体对象门禁均复用本仓既有确定性脚本。
  3. **真实切片运行与估算（通过）**：`C-01`（`native-hosts.log` 162s，`C11=54`、`MACOS=123`、`WINDOWS_STATIC_OK`）、`C-02`（`moon-test-slice.log` 10s，`215/215`）、`C-03`（`check-docs.log` `scanned_files=198` 0s，`check-rc-cleanup.log` `files=42 audited_structs=35 closure_enums=2 violations=0 unknown=0` 1s）均已实测；Windows 真机验证列为 `R-02`；估算 `C = 3` 引用实测单位成本并与硬预算（0 美元）分离。
  4. **风险与首里程碑竖切（通过）**：`R-01` 已在立项期以源码实证退休；`R-02` 具明确 `M-03` 消除路径与失败修复分支；`M-01` 为独立可编译测试的同构竖切，步大小合理。
- **状态更新**：`status: 实现中`，`next-step: M-01 / Step 1`，已写入批准快照 `evidence/snapshots/approved-d0` 与验收记录初始「下一步要达成的结果」。
