# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| R-N1 | d0 | note | D-03 / AppSession::render_frame_wire | 非阻塞实现提醒：AppSession::render_frame_wire 含 !split_overlay 与 split_overlay 双分支，两处 sync_hover 二次布局收敛后（或统一收口于 compute_layout_with_convergence 产生补丁后）均须触发 post_layout_hooks，避免 split_overlay 下按钮缩放漏刷 ClipShape。 | note | |
| R-N2 | d0 | note | D-05 / scripts/check-rc-cleanup.sh | 非阻塞实现提醒：scripts/check-rc-cleanup.sh 中 hasOwnerScopeField/teardownMethodsForStruct/ownsRootDeltaRuntime 当前定义在 4c 不动点循环之后，实现 G3 时须前移声明；G1 若允许跨清理辅助函数成对完成 .clear()+.shrink_to_fit()，需确认 isFieldClearedInCode 的调用粒度与展开单元聚合一致。 | note | |
| R-N3 | d0 | note | D-06 / platforms/shared/test_c11_roundtrip.c | 非阻塞实现提醒：test_c11_roundtrip.c 在 Windows 分支 c11_sample_process_rss_bytes() 优先返回 working_set_size，在 M-03/M-04 跑三平台 CI 时关注 Windows 工作集波动与 8 MiB / 1.5 MiB 阈值的表现（已由 R-04 覆盖）。 | note | |

## d=0 · 首次立项评审结论：**通过**

- **核验范围与源码复核**：
  - 复核 `.deps/{delta,layout,locus,headless}` 实际 `HEAD` 与 `.github/workflows/ci.yml:25-60` 的 `ref` 偏差，确认基线描述真实一致；
  - 复核 `evidence/d0/baseline-gates.log` 与 `evidence/d0/app-slice.log` 实测计数与墙钟，核验 `C-01`（282/282）、`C-02`（24/24 self-test + 42 文件全仓审计）、`C-03`（5 文档 + 201 文件扫描）均在真实切片上运行过且记录了单位成本与风险边界；
  - 逐一复核 `src/app/{blueprint.mbt,session.mbt,facade.mbt,timers.mbt,dynamic_slots.mbt}`、`src/focus/{manager.mbt,list_binding.mbt}`、`src/editor/undo.mbt`、`src/virtual/{virtual_list.mbt,virtual_table.mbt,virtual_tree.mbt}`、`src/a11y/tree.mbt`、`src/shell/dnd.mbt`、`src/widgets/{overlay.mbt,popover.mbt}`、`scripts/check-rc-cleanup.sh`、`platforms/shared/test_c11_roundtrip.c`、`platforms/macos/test_macos_host.m` 与 `src/spine_native/spine_native.mbt`，核实：
    1. 仓库不存在 `platforms/c11/test_bridge.c`，实际三平台 CI 编入的 C11 桥接测试为 `platforms/shared/test_c11_roundtrip.c`（内置 `c11_sample_process_rss_bytes()`），且复用已有 `#export_name("prism_probe_configure_external_app")` 可保持 `59/59` 导出符号与既有 ABI 100% 不变（`D-06` 成立）；
    2. `src/widgets/` 中 `OverlayLayer`/`Popover`/`ContextMenu`/`Tooltip` 的 `child_disposers`/`binding_disposers` 均为 `Map`（非 `Array`），`DropRouter.targets` 为 `Map`，`UserTimerEntry.callback` 已为 `@delta.ScopedAction`，`G1..G3` 在零硬编码白名单约束下与全仓结构体集合兼容（`D-05` 成立，`R-01` 覆盖潜在长尾点位）；
    3. `UndoStack` 与 `ListBindingState` 原地覆写特例隔离（`D-01`）、`HookEntry` 系列作用域化封装（`D-02`）、`ButtonBuilder::{label_style, clip}` 双路径裁剪协同（`D-03`）、`A11yTree::scene_node` 与 `ViewCtx::child_ctx` / `FocusManager::find_by_scene_node` 优先级（`D-04`）均无与 Task 或项目规则冲突的阻塞问题。
- **四项评审条件核对**：
  1. 无未反驳的阻塞问题（`blocking=0`，仅记录 3 条非阻塞 `note`：`R-N1..R-N3`）——满足；
  2. 核心目标 1–3 均有对应契约 `C-01..C-03`，字段齐全，残余容忍为 `0` 与 Task 一致，全称编号要求（静态审计、文档门禁、59 符号审计、三后端单测）均写明结构性派生人口与确立方式——满足；
  3. 每份契约均在真实切片上运行过一次并测得计数与单位成本，未验证部分明确列为 `R-01`/`R-03`/`R-04`，估算 `C=6` 写明假设与核对点且与 `$0` 硬预算分开——满足；
  4. `R-02`（工具链与上游 `Array::shrink_to_fit`/`release_unused` 兼容，属立项期义务）已通过实跑切片退休，其余风险各有消除里程碑与分支，`M-01` 为端到端竖切片——满足。
- **放行指示**：状态头置为 `实现中`，`next-step` 指向 `M-01.1`，拍 `approved-d0` 放行快照，并在验收记录「下一步要达成的结果」写明 `M-01.1` 的不变量、预期与预计投入。
