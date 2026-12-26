# 运行记录：prism-reactive-lists-focus-theme-and-widgets

- generated-by: orchestrated-task | template-sha256: b5f663485901 | generated-at: 2026-12-26

本任务属于队列 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v6/prism-v6.md`。主 agent 在任何终止出口（状态头 status 为 已完成、停止尝试、不可实现 或 协议失败）写入终态总结并向用户报告之后、启动接力会话之前，必须先把 `docs/prism-reactive-lists-focus-theme-and-widgets/` 的终态记录提交落盘（执行 `git add -A docs/prism-reactive-lists-focus-theme-and-widgets && (git diff --cached --quiet || git commit -m "docs(prism-reactive-lists-focus-theme-and-widgets): record terminal status")` 并确认 `git status --porcelain` 为空；若本任务直接在 `main` 分支执行，紧接着执行 `git fetch origin && git merge --no-edit origin/main && git push origin main` 将该纯文档终态记录推送至远端，无需重跑 CI；若本任务在隔离 worktree 执行，仅当终态 status 为 `已完成` 时按第 6 条将终态记录合入并推送 `main`，当终态 status 为 `停止尝试`、`不可实现` 或 `协议失败` 时只执行 `git push -u origin prism-reactive-lists-focus-theme-and-widgets` 保留分支与 worktree 现场，严禁将未验收通过的分支推送至 `main`）。完成上述终态记录同步后，使用 `/Users/draco/Work/fluxionlab/prism/main/prompt/skill/new-antigravity-session.md` 中的方法启动一个新的 chat（执行 `bash /Users/draco/Work/fluxionlab/prism/main/prompt/skill/new_antigravity_session.sh -w /Users/draco/Work/fluxionlab/prism/main --model gemini-4-neon-high 'Please execute /Users/draco/Work/fluxionlab/prism/main/docs/prism-v6/prism-v6.md'`），只要启动并确认输出 conversationId 就可以结束，不要自己执行队列文档。主会话中断后恢复的主 agent 到终态时同样执行本条。

## d0 · 主 agent（生成与首次立项）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：完成任务文件生成与自检（模板哈希 `b5f663485901`，零未替换占位符），完成源码核实与 `d0` 基线切片运行（退休 `R-01`），写出七部分设计文档并初始化状态头，准备派发首次立项独立评审。
- **上一轮预期核对**：无（首次立项）。
- **本轮预期与预计投入**：
  1. 独立评审在 1 轮内（`d=0`）核验 `D-01..D-08`、契约 `C-01..C-03`、`d0` 证据及 `M-01..M-05` 圈计划后，给出明确评审结论（预期 `通过` 或聚焦具体阻塞项的 `需要修订`）。
  2. 预计投入：独立评审约 2–4 分钟墙钟。
- **偏离说明**：无（执行环境通过 Antigravity `invoke_subagent` `TypeName: "self"`, `Model: "inherit"` 启动独立子角色，并显式锚定隔离 worktree 路径）。
- **证据位置**：
  - `docs/prism-reactive-lists-focus-theme-and-widgets/prism-reactive-lists-focus-theme-and-widgets-task.md`
  - `docs/prism-reactive-lists-focus-theme-and-widgets/prism-reactive-lists-focus-theme-and-widgets.md`
  - `docs/prism-reactive-lists-focus-theme-and-widgets/evidence/d0/{check_docs,rc_self_test,rc_audit,test_iso_native,test_iso_js,test_iso_wasm,symbol_audit}.log`
- **本轮用量**：无（执行环境未上报 token/费用）
- **活动墙钟**：约 4 分钟
- **下一步**：派发独立评审（进入方式：首次立项的评审）。

## d0 · 独立评审（首次立项的评审）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`需要修订`（登记 3 项阻塞 `B-01`、`B-02`、`B-03` 与 4 项注意事项 `N-01..N-04`；`design-round` 推进为 `1/3`，保持 `status: 立项中`）。
- **上一轮预期核对**：
  1. 「独立评审在 1 轮内（`d=0`）核验 `D-01..D-08`、契约 `C-01..C-03`、`d0` 证据及 `M-01..M-05` 圈计划后，给出明确评审结论」：**命中**（详见 `prism-reactive-lists-focus-theme-and-widgets-review.md`）。
  2. 「预计投入约 2–4 分钟墙钟」：**命中**（约 3 分钟）。
- **本轮预期与预计投入**：
  1. 主 agent 在 `d1` 针对 `B-01`、`B-02`、`B-03` 逐项修/驳并完成 `R-02` 外部消费者编译最小实验（输出落盘 `evidence/d1/`）后，下一轮独立评审（`d=1`）1 轮内可核验闭合全部阻塞项并判 `通过`。
  2. 预计投入：主 agent 再设计 5–10 分钟（含最小实验），`d1` 独立评审 2–3 分钟。
- **偏离说明**：无。
- **证据位置**：
  - `docs/prism-reactive-lists-focus-theme-and-widgets/prism-reactive-lists-focus-theme-and-widgets-review.md`
  - 源码核验：`.deps/headless/src/reconcile/tree_key_projection.mbt:1762-1806`、`.deps/headless/src/reconcile/keyed_reconciler.mbt:273-277,842-944`、`src/app/blueprint.mbt:2264-2277`、`src/*/pkg.generated.mbti`、`scripts/test-external-app.sh:246-256`、`src/widgets/tooltip.mbt:334-395`。
- **本轮用量**：无（执行环境未上报 token/费用）
- **活动墙钟**：约 3 分钟
- **下一步**：交主 agent 进入「再设计」（先存 `snapshot design-d1`，逐项处置 `B-01`、`B-02`、`B-03`，完成后再起首次立项独立评审）。

## d1 · 主 agent（再设计修订）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：已按 `d0` 独立评审结论完成 `snapshot design-d1`，逐项修复并闭合全部 3 项阻塞问题（`B-01`、`B-02`、`B-03`），实测退休 `R-02`（`risks: 1/5 -> 2/5`），未将非阻塞注意事项写入设计，准备发起 `d1` 独立评审。
- **上一轮预期核对**：`d0` 预期「1 轮内给出明确结论」——命中（`d0` 独立评审精准定位 3 项架构/实证阻塞问题 `B-01..B-03`）。
- **本轮预期与预计投入**：
  1. `d1` 独立评审核验 `diff design-d1`、`evidence/d1/exp_b03_external_headless_and_batch_dispose.log` 及 `B-01..B-03` 闭合后判 `通过`，写入 `approved-d1` 快照与 `next-step`（`M-01.S1`）。
  2. 预计投入：独立评审约 2–3 分钟墙钟。
- **偏离说明**：无。
- **证据位置**：
  - `docs/prism-reactive-lists-focus-theme-and-widgets/evidence/snapshots/design-d1`
  - `docs/prism-reactive-lists-focus-theme-and-widgets/evidence/d1/exp_b03_external_headless_and_batch_dispose.log`
  - `docs/prism-reactive-lists-focus-theme-and-widgets/prism-reactive-lists-focus-theme-and-widgets-review.md`
- **本轮用量**：无
- **活动墙钟**：约 3 分钟
- **下一步**：派发新独立评审（进入方式：首次立项的评审，d1）。


## d1 · 独立评审（首次立项的评审）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`通过`（`B-01..B-03` 全部核验闭合，新增非阻塞注意事项 `N-05`；`status: 立项中 -> 实现中`，`next-step` 设为 `M-01.S1`，存入基线快照 `evidence/snapshots/approved-d1` 并在验收记录写明 `M-01.S1` 预期与预计投入）。
- **上一轮预期核对**：
  1. 「`d1` 独立评审核验 `diff design-d1`、`evidence/d1/exp_b03_external_headless_and_batch_dispose.log` 及 `B-01..B-03` 闭合后判 `通过`，写入 `approved-d1` 快照与 `next-step`（`M-01.S1`）」：**命中**（详见 `prism-reactive-lists-focus-theme-and-widgets-review.md` 与 `evidence/snapshots/approved-d1`）。
  2. 「预计投入：独立评审约 2–3 分钟墙钟」：**命中**（约 2 分钟）。
- **本轮预期与预计投入**：
  1. `M-01.S1` 工作者在 1 圈内完成四棵树递归槽位、`ReconcileBatchScheduler`、`ViewCtx.parent_focus`、`for_each`/`for_each_handle`/`mount_keyed`/`mount_when_some`/`mount_dynamic` 与 `VirtualTree::bind_roots`，三后端 `./src/virtual ./src/app` 测试全绿且覆盖全部混排/$O(|\Delta|)$/存续状态/展开键合并用例。
  2. `check-docs.sh`、`check-rc-cleanup.sh`（`violations=0 unknown=0`）与 `test-external-app.sh` 全绿且 `.deps/*` 零污染。
  3. 预计投入：工作者约 10–15 分钟，验收者约 5–8 分钟。
- **偏离说明**：无。
- **证据位置**：
  - `docs/prism-reactive-lists-focus-theme-and-widgets/prism-reactive-lists-focus-theme-and-widgets-review.md`
  - `docs/prism-reactive-lists-focus-theme-and-widgets/prism-reactive-lists-focus-theme-and-widgets-acceptance.md`
  - `docs/prism-reactive-lists-focus-theme-and-widgets/evidence/snapshots/approved-d1/`
  - 源码与实验核验：`evidence/d1/exp_b03_external_headless_and_batch_dispose.log`、`evidence/d0/{check_docs,rc_self_test,symbol_audit,test_iso_native}.log`、`.deps/headless/src/reconcile/{pkg.generated.mbti,keyed_reconciler.mbt}`、`.deps/delta/src/patch/channel.mbt`、`.deps/delta/src/core/scheduler.mbt`、`.deps/layout/src/tree/topology.mbt`、`.deps/locus/src/scene/scene_graph.mbt`、`src/a11y/tree.mbt`、`src/virtual/virtual_tree.mbt`、`src/app/blueprint.mbt`、`scripts/check-docs.sh`、`scripts/gen-external-wrapper.mjs`。
- **本轮用量**：无（执行环境未上报 token/费用）
- **活动墙钟**：约 2 分钟
- **下一步**：交主 agent 派发 `M-01.S1` 工作者。

## c1-dispatch · 主 agent（派发 M-01.S1 工作者）

- **模型与强度**：Gemini 4 Neon / High（工作者指定：Gemini 4 Neon / High）
- **结论**：`d1` 独立评审已通过（`approved-d1` 已落盘），核对状态头与 `acceptance.md` 一致，派发 `M-01.S1` 工作者。
- **上一轮预期核对**：`d1` 预期「独立评审核验后判通过并写入 `approved-d1` 与 `M-01.S1`」——命中（`prism-reactive-lists-focus-theme-and-widgets-review.md`）。
- **事实交底要点（已核实源码线索）**：
  - `src/app/moon.pkg` 需新增 `"fluxionlab/headless"`（`d1` 实证外部未声明 `headless` 消费者三后端零警告通过）。
  - `src/app/blueprint.mbt:1510-2320` 为 `ViewCtx`、`mount_dynamic`、`BoxBuilder`、`TextBuilder`、`ButtonBuilder` 入口；`src/app/facade.mbt:640-1420` 为 `child_ctx`、`register_focus_node`、`split_pane`、`scroll_view`、`text_editor`、`virtual_*`、`drop_zone`、`native_slot` 入口；`src/virtual/virtual_tree.mbt:868-945` 为 `VirtualTree::replace_roots`。
  - 关键陷阱提示（含 `N-05`）：① `TreeSlotNode[Id]` 持有父槽指针时，在 `OwnerScope::on_cleanup` 摘除节点必须同步断开 `parent = None` 并清空子数组，杜绝 Perceus RC 双向强引用环；② `ReconcileBatchScheduler` 须正确实现 `@delta.Scheduler` 的 `schedule` 与 `epoch`（委托 `core.scheduler.epoch()`）并用 `@delta.ScopedAction` / `region_scope.on_cleanup` 清理闭包以满足 `check-rc-cleanup.sh`；③ `M-01` 中先用 `AppCore` 内部统一辅助（如 `run_structural_slot_update(region_focus_group, ...)`）包裹 `ReconcileBatchScheduler` 与 `mount_dynamic`/`mount_keyed`/`mount_when_some`，待 `M-02` 接入 `FocusManager::with_deferred_focus_fallback` 零返工；④ `ForEach` 与 `mount_*` 切勿修改只读上游 `.deps/*`，且必须用 `bash scripts/update-mbti.sh` 更新 `.mbti`、用 `moon fmt ./src README.mbt.md` 格式化。
- **证据位置**：`docs/prism-reactive-lists-focus-theme-and-widgets/prism-reactive-lists-focus-theme-and-widgets-acceptance.md`
- **本轮用量**：无
- **活动墙钟**：约 1 分钟
- **下一步**：等待 `M-01.S1` 工作者提交检查点与提案，随后派发 `c=1` 独立验收者。

## c1 · 工作者（M-01.S1）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：完成 `M-01.S1` 实现、三后端回归与全部 `M-01` 门禁验证，已提交并推送检查点 commit `c965bc9fe449da2133c5479997177725f0c8d2ed`，将设计文档中 `M-01` 状态标为 `待审`，并在验收记录末尾写入「工作者提案」。
- **上一轮预期核对**：
  1. `c1-dispatch` 预期 1（三后端 `./src/virtual ./src/app` 零警告测试全绿并覆盖全部混排/$O(|\Delta|)$/存续状态/展开键合并用例）：自测通过（`native`/`js`/`wasm-gc` 均 `161/161 passed`，含新增 8 项回归；最终由验收者独立复验）。
  2. `c1-dispatch` 预期 2（`check-docs.sh`、`check-rc-cleanup.sh`、`test-external-app.sh` 全绿且 `.deps/*` 零污染）：自测通过（`root_pub=1 app_leaks=0`、`violations=0 unknown=0`、`exported=57/57`、`.deps/*` 全 `0`）。
  3. 预计投入（工作者 10–15 分钟）：实际约 14 分钟。
- **本轮预期与预计投入**：由 `c=1` 独立验收者在干净克隆上复验 `c965bc9fe449da2133c5479997177725f0c8d2ed`（预计 5–8 分钟）。
- **偏离说明**：实现中在 `src/a11y/tree.mbt` 新增只读 `A11yTree::children` 以支持无冗余标脏的区间对齐（同构包内纯只读辅助，三后端与 `.mbti` 同步纳入验证）；在 `AppCore` 以 `{layout,scene,a11y}_slot_roots` 维护单一权威物理父槽根表，根治同一物理父容器多次 `child_ctx` 调用间的多副本位序漂移（经 `ownership_and_pointer_test.mbt` 实测暴露并结构性修复）。
- **证据位置**：
  - `docs/prism-reactive-lists-focus-theme-and-widgets/evidence/cycle-1/{fmt_check,check_docs,check_rc_cleanup,test_native,test_js,test_wasm_gc,test_external_app,deps_clean}.log`
  - `docs/prism-reactive-lists-focus-theme-and-widgets/prism-reactive-lists-focus-theme-and-widgets-acceptance.md`
  - commit `c965bc9fe449da2133c5479997177725f0c8d2ed`
- **本轮用量**：无（执行环境未上报 token/费用）
- **活动墙钟**：约 14 分钟
- **下一步**：交主 agent 派发 `c=1` 独立验收者。

## c1-accept-dispatch · 主 agent（派发 c=1 独立验收者）

- **模型与强度**：Gemini 4 Neon / High（验收者指定：Gemini 4 Neon / High）
- **结论**：已核实 `M-01.S1` 检查点提交 `c965bc9fe449da2133c5479997177725f0c8d2ed` 与验收记录「工作者提案」完整落盘，现派发 `c=1` 独立验收者在干净克隆上复验 `M-01`（`待审`）。
- **证据位置**：`docs/prism-reactive-lists-focus-theme-and-widgets/prism-reactive-lists-focus-theme-and-widgets-acceptance.md`
- **本轮用量**：无
- **活动墙钟**：约 1 分钟
- **下一步**：等待 `c=1` 独立验收者返回结论。


## c1 · 验收者（M-01.S1 首次独立验收）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`不接受`（`M-01` 由 `待审` 恢复为 `开放`，`milestones` 保持 `0/5`，`progress` 记 `0`，`cycle` 推进为 `1/6`，`next-step` 仍指向 `M-01.S1` 由工作者局部返工闭合阻塞缺陷 `DEF-01`）。
- **设计差异核对**：`diff approved-d1` 仅变更 `M-01` 状态 `开放 -> 待审`，零越界改动。
- **上一轮预期核对（对照 `d1` / `acceptance.md` `c=1` 预期）**：
  1. 「三后端 `./src/virtual ./src/app` 零警告测试全绿并覆盖四棵树混排/$O(|\Delta|)$/存续状态/同帧多写/`VirtualTree::bind_roots`」：**命中**（干净克隆 `c965bc9` 全仓 `native` 11 包 `309/309`、`js` 10 包 `303/303`、`wasm-gc` 10 包 `303/303` 全绿，`evidence/cycle-1/accept_clean_clone.log`）。
  2. 「`check-docs.sh`、`check-rc-cleanup.sh`（`violations=0 unknown=0`）与 `test-external-app.sh` 全绿且 `.deps/*` 零污染」：**命中**（`root_pub=1 app_leaks=0`、`RC_CLEANUP_PASS violations=0 unknown=0`、`moonbit_init=1 exported=57/57`、四上游 `dirty=0`，`evidence/cycle-1/accept_clean_clone.log`）。
  3. 「`M-01` 晋升 `已完成`（`milestones: 0/5 -> 1/5`）」：**未命中**（对抗审查在 `c965bc9` 新引入的 `AppCore::{layout,scene,a11y}_slot_roots` 上发现局部卸载/虚拟滚动无界泄漏阻塞缺陷 `DEF-01`，见 `evidence/cycle-1/accept_repro_slot_roots.log`）。
  4. 「预计投入：工作者 10–15 分钟，验收者 5–8 分钟」：工作者约 14 分钟、验收者约 6 分钟，但主要推进预期（3）未命中。
- **缺陷检索行**：
  - `DEF-01：ViewCtx::child_ctx 与 with_a11y_parent 局部卸载后 AppCore::{layout,scene,a11y}_slot_roots 条目永不回收、随虚拟滚动单调无界增长 | 项目画像§3（局部卸载回基线与虚拟列表有界性）、M-01 生命周期洁净 | 生命周期未闭合·src/app | 未在局部卸载与虚拟滚动后检查内部槽位根表长度，仅在整窗 close 后检查 is_strictly_clean() | DEF-01（阻塞，开放） | evidence/cycle-1/accept_repro_slot_roots.log`
- **本轮预期与预计投入（下一圈 `c=2`）**：
  1. 工作者统一收口 `AppCore::{layout,scene,a11y}_slot_roots` 局部回收不变量并补齐三后端白盒回归，证明修复后 `VirtualList`/`VirtualTree` 滚动回收与 `mount_dynamic` + `with_a11y_parent`/`child_ctx` 反复显隐后槽位根表严格受存活容器上界约束/回基线，且同父多 `child_ctx` 位序零漂移。
  2. `M-01` 全部门禁在干净克隆上退出 0，局部续验闭合 `DEF-01` 并使 `M-01` 晋升 `已完成`（`milestones: 0/5 -> 1/5`）。
  3. 预计投入：工作者返工约 4–6 分钟，验收者局部续验约 3–5 分钟。
- **偏离说明**：无（干净克隆除 `M-01` 要求的 `virtual`/`app` 外顺带全量复验了全部 11 包 `native` 与 10 同构包 `js`/`wasm-gc`，以确认新增 `A11yTree::children` 与 `ViewCtx` 槽位改造对全仓零回归）。
- **证据位置**：
  - `docs/prism-reactive-lists-focus-theme-and-widgets/evidence/cycle-1/accept_clean_clone.log`
  - `docs/prism-reactive-lists-focus-theme-and-widgets/evidence/cycle-1/accept_repro_slot_roots.log`
  - `docs/prism-reactive-lists-focus-theme-and-widgets/prism-reactive-lists-focus-theme-and-widgets-acceptance.md`
- **本轮用量**：无（执行环境未上报 token/费用）
- **活动墙钟**：约 6 分钟
- **下一步**：交主 agent 续用/派发 `M-01.S1` 工作者按 `acceptance.md` 局部返工闭合 `DEF-01`。

## c2-rework-dispatch · 主 agent（续用 M-01.S1 工作者局部返工闭合 DEF-01）

- **模型与强度**：Gemini 4 Neon / High（续用原 `M-01.S1` 工作者，第 1/2 次续用）
- **结论**：`c=1` 独立验收返回 `不接受`（阻塞实现缺陷 `DEF-01`：`AppCore::{layout,scene,a11y}_slot_roots` 在经 `ViewCtx::child_ctx` / `ViewCtx::with_a11y_parent` 挂载后局部卸载未回收导致单调增长；其余四棵树混排与全部门禁均通过）。按「何时复评」不触发复评，直接续用原 `M-01.S1` 工作者做局部返工闭合 `DEF-01`。
- **上一轮预期核对**：`c=1` 预期 1、2 命中，预期 3（`M-01` 晋升 `已完成`）未命中（因 `DEF-01`）。
- **证据位置**：`docs/prism-reactive-lists-focus-theme-and-widgets/prism-reactive-lists-focus-theme-and-widgets-acceptance.md`、`docs/prism-reactive-lists-focus-theme-and-widgets/evidence/cycle-1/accept_repro_slot_roots.log`
- **本轮用量**：无
- **活动墙钟**：约 1 分钟
- **下一步**：等待续用的 `M-01.S1` 工作者完成局部返工、提交检查点并更新「工作者提案」，随后派发 `c=2` 新独立验收者做局部续验。

## c2 · 工作者（M-01.S1 局部返工，闭合 DEF-01）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：已按统一根槽自动回收不变量完成 `DEF-01` 结构性修复与先红后绿三后端白盒回归，全部 `M-01` 门禁通过；已提交并推送检查点 commit `88697d7e63b629391bf7fba88474efff1b8998da`，将 `M-01` 标为 `待审` 并覆盖写入「工作者提案」。
- **上一轮预期核对**：
  1. `c=1` 验收者预期 1（新增白盒回归证明 `VirtualList`/`VirtualTree` 滚动与 `mount_dynamic` + `with_a11y_parent`/`child_ctx` 反复显隐后 `slot_roots` 回基线/有界且同父多 `child_ctx` 零漂移）：修复前 3/3 复现失败（`evidence/cycle-2/repro_before_fix.log`），修复后三后端 3/3 转绿（`164/164 passed`，待 `c=2` 验收者独立复验）。
  2. `c=1` 验收者预期 2（`M-01` 全部门禁零警告通过、`.mbti` 零漂移、`.deps/*` 零污染）：自测全部 exit 0（待 `c=2` 验收者在干净克隆上独立复验）。
  3. 预计投入（工作者局部返工 4–6 分钟）：实际约 5 分钟。
- **本轮预期与预计投入**：由 `c=2` 独立验收者在 `88697d7e63b629391bf7fba88474efff1b8998da` 干净克隆上复验闭合 `DEF-01` 并推进 `M-01 -> 已完成`（预计 3–5 分钟）。
- **偏离说明**：无。
- **证据位置**：
  - `docs/prism-reactive-lists-focus-theme-and-widgets/evidence/cycle-2/{repro_before_fix,fmt_check,check_docs,check_rc_cleanup,test_native,test_js,test_wasm_gc,test_external_app,deps_clean}.log`
  - `docs/prism-reactive-lists-focus-theme-and-widgets/prism-reactive-lists-focus-theme-and-widgets-acceptance.md`
  - commit `88697d7e63b629391bf7fba88474efff1b8998da`
- **本轮用量**：无（执行环境未上报 token/费用）
- **活动墙钟**：约 5 分钟
- **下一步**：交主 agent 派发 `c=2` 独立验收者。

## c2-accept-dispatch · 主 agent（派发 c=2 独立验收者）

- **模型与强度**：Gemini 4 Neon / High（验收者指定：Gemini 4 Neon / High）
- **结论**：已核实 `M-01.S1` 局部返工检查点提交 `88697d7e63b629391bf7fba88474efff1b8998da` 与验收记录「工作者提案」完整落盘，现派发新 `c=2` 独立验收者在干净克隆上局部续验 `DEF-01` 与 `M-01`（`待审`）。
- **证据位置**：`docs/prism-reactive-lists-focus-theme-and-widgets/prism-reactive-lists-focus-theme-and-widgets-acceptance.md`
- **本轮用量**：无
- **活动墙钟**：约 1 分钟
- **下一步**：等待 `c=2` 独立验收者返回结论。


## c2 · 验收者（M-01.S1 局部续验与里程碑验收）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`接受`（闭合阻塞缺陷 `DEF-01`，`M-01` 由 `待审` 晋升为 `已完成`，`milestones: 0/5 -> 1/5`，`progress` 追加 `1`，`current-milestone: M-01 -> M-02`，`cycle` 推进为 `2/6`，`next-step` 切换为 `M-02.S1`）。
- **设计差异核对**：`diff approved-d1` 仅变更状态头与 `M-01` 状态，零越界改动。
- **上一轮预期核对（对照 `c=1` 验收记录 `c=2` 预期）**：
  1. 「新增白盒回归在三后端通过：`VirtualList`/`VirtualTree` 滚动回收与 `mount_dynamic` + `with_a11y_parent`/`child_ctx` 反复显隐后 `AppCore::{layout,scene,a11y}_slot_roots` 严格回到基线/受存活容器上界约束，且同父多 `child_ctx` 四棵树次序零漂移」：**命中**（`evidence/cycle-2/repro_before_fix.log` 证明修复前 3/3 在目标断言失败；干净克隆 `88697d7` 上三后端 `a11y`/`virtual`/`app` `164/164` 及全仓 `native` 11 包 `312/312`、`js` 10 包 `306/306`、`wasm-gc` 10 包 `306/306` 全绿，`evidence/cycle-2/accept_clean_clone_tests.log`；额外独立对抗探针验证 `VirtualTable` 滚动、`split_pane`/`scroll_view` 反复卸载、死 `OwnerScope` 守卫与 `BoxBuilder::children` + 外部 `child_ctx` 混排，三后端 1/1 通过，`evidence/cycle-2/accept_adversarial_probe.log`）。
  2. 「`M-01` 全部门禁在干净克隆上退出 0」：**命中**（`update-mbti.sh` 零漂移、`moon fmt --check`、`check-docs.sh` `docs=4 links=81 scanned_files=177 root_pub=1 app_leaks=0`、`check-rc-cleanup.sh --self-test` 24/24 与 `check-rc-cleanup.sh` `files=42 audited_structs=35 closure_enums=2 violations=0 unknown=0`、`test-external-app.sh` `moonbit_init=1 exported=57/57 extra_exports=60/60`、`.deps/*` 全 `dirty=0`，详见 `evidence/cycle-2/accept_clean_clone.log` 与 `evidence/cycle-2/accept_clean_clone_tests.log`）。
  3. 「`M-01` 经独立验收者局部续验闭合 `DEF-01` 并晋升 `已完成`（`milestones: 0/5 -> 1/5`）」：**命中**。
  4. 「预计投入：工作者返工 4–6 分钟，验收者局部续验 3–5 分钟」：**命中**（工作者约 5 分钟，验收者约 5 分钟）。
- **缺陷检索行**：
  - `DEF-01：ViewCtx::child_ctx 与 with_a11y_parent 局部卸载后 AppCore::{layout,scene,a11y}_slot_roots 条目永不回收、随虚拟滚动单调无界增长 | 项目画像§3（局部卸载回基线与虚拟列表有界性）、M-01 生命周期洁净 | 生命周期未闭合·src/app | 此前缺少局部卸载与虚拟滚动后内部槽位根表有界性白盒回归，已在 TreeSlotNode::detach(core) 建立空根自动回收不变量并补齐三后端回归 | DEF-01（已闭合） | 88697d7e63b629391bf7fba88474efff1b8998da`
- **本轮预期与预计投入（下一圈 `c=3`，`M-02.S1`）**：
  1. `M-02.S1` 全部 `REQ-03` 与 `REQ-04` 行为（焦点/IME 自省、无环 `EditorShortcutFilter` + `ignore_during_ime` + `register_command_shortcut` + AltGr + macOS `Cmd+Y`、批末与动态槽确定性焦点回退、`BoxBuilder::a11y` 默认 `FOCUS` 掩码）在干净克隆三后端 `./src/focus ./src/a11y ./src/app` 零警告测试全绿且既有测试零回归。
  2. `src/focus/moon.pkg` 无 `@editor` 反向依赖，且 `update-mbti.sh` 零漂移、`moon fmt --check`、`check-docs.sh`、`check-rc-cleanup.sh`（`violations=0 unknown=0`）与 `.deps/*` 零污染全绿。
  3. 里程碑 `M-02` 晋升 `已完成`（`milestones: 1/5 -> 2/5`）并退休风险 `R-03`（`risks: 2/5 -> 3/5`）。
  4. 预计投入：工作者约 10–15 分钟，验收者约 5–8 分钟。
- **偏离说明**：无（干净克隆除 `M-01` 必跑命令外一并复验了全仓 11/10/10 包三后端测试与独立对抗探针）。
- **证据位置**：
  - `docs/prism-reactive-lists-focus-theme-and-widgets/evidence/cycle-2/accept_clean_clone.log`
  - `docs/prism-reactive-lists-focus-theme-and-widgets/evidence/cycle-2/accept_clean_clone_tests.log`
  - `docs/prism-reactive-lists-focus-theme-and-widgets/evidence/cycle-2/accept_adversarial_probe.log`
  - `docs/prism-reactive-lists-focus-theme-and-widgets/prism-reactive-lists-focus-theme-and-widgets-acceptance.md`
- **本轮用量**：无（执行环境未上报 token/费用）
- **活动墙钟**：约 5 分钟
- **下一步**：交主 agent 派发 `M-02.S1` 新工作者。

## c3-dispatch · 主 agent（派发 M-02.S1 工作者）

- **模型与强度**：Gemini 4 Neon / High（工作者指定：Gemini 4 Neon / High）
- **结论**：`c=2` 独立验收返回 `接受`，`DEF-01` 已闭合、`M-01` 晋升 `已完成`（`milestones: 1/5`），核对状态头与 `acceptance.md` 一致，派发新 `M-02.S1` 工作者（覆盖 `REQ-03`、`REQ-04`，退休风险 `R-03`）。
- **上一轮预期核对**：`c=2` 全部 3 条预期均命中（`DEF-01` 回归与对抗探针通过、全量门禁与三后端全绿、`M-01` 晋升 `已完成`）。
- **事实交底要点（已核实源码线索）**：
  - `src/focus/moon.pkg` 必须保持仅依赖 `fluxionlab/delta` 与 `fluxionlab/locus`（严禁引入 `@editor`）。
  - `src/focus/manager.mbt:161-185,497-535,2591-2800` 为 `FocusManager`、`remove_node_internal`、`register_shortcut`、`dispatch_key` 与 `dispose()` 入口；新增的输入防护谓词槽位必须在 `FocusManager::dispose()` 置 `None`（满足 `check-rc-cleanup.sh`）。
  - 批末延迟回退：`d1` 实验（`evidence/d1/exp_b03_external_headless_and_batch_dispose.log`）已实证 `rt.without_owner` 下惰性创建的 `create_manual_effect_for_signal` 可在 `rt.batch` 退出回调内自毁并保持 `rt.diagnostics().is_clean() == true`；同时注意 `FocusManager::dispose()` 清理任何未结算的临时信号/效果。
  - `src/app/dynamic_slots.mbt` 已预留 `AppCore::run_structural_slot_update` 接缝，直接对接 `core.focus.with_deferred_focus_fallback(slot_root=..., ...)`；`src/app/blueprint.mbt:424` 为 `AppCore::handle_editor_key_event`（macOS `Cmd+Y` 无 Redo 历史放行）、`src/app/blueprint.mbt:2218` 为 `BoxBuilder::a11y`；`src/app/session.mbt`、`src/app/virtual_host.mbt` 为 `AppSession`/`VirtualHost` 自省出口。
- **证据位置**：`docs/prism-reactive-lists-focus-theme-and-widgets/prism-reactive-lists-focus-theme-and-widgets-acceptance.md`
- **本轮用量**：无
- **活动墙钟**：约 1 分钟
- **下一步**：等待 `M-02.S1` 工作者提交检查点与提案，随后派发 `c=3` 独立验收者。

## c3 · 工作者（M-02.S1）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：完成 `M-02.S1`（`REQ-03`、`REQ-04`、退休风险 `R-03`）实现、三后端回归与全部门禁验证，已提交并推送检查点 commit `3023d5837af43f68aa483ce322b5053e423f36b3`，将设计文档 `M-02` 标为 `待审`，并在验收记录末尾写入「工作者提案」。
- **上一轮预期核对**：
  1. `c=2` 预期 1（`M-02.S1` 全部 `REQ-03`/`REQ-04` 行为在三后端 `./src/focus ./src/a11y ./src/app` 零警告测试全绿且既有测试零回归）：自测通过（`native`/`js`/`wasm-gc` 均 `143/143 passed`，全仓 `native` 11 包 `318/318`、`js` 10 包 `312/312`、`wasm-gc` 10 包 `312/312`；待 `c=3` 验收者独立复验）。
  2. `c=2` 预期 2（`src/focus/moon.pkg` 无 `@editor`、`update-mbti.sh` 零漂移、`moon fmt --check`、`check-docs.sh`、`check-rc-cleanup.sh` 与 `.deps/*` 零污染全绿）：自测全部 exit 0（`root_pub=1 app_leaks=0`、`violations=0 unknown=0`、四上游 `dirty=0`）。
  3. 预计投入（工作者 10–15 分钟）：实际约 12 分钟。
- **本轮预期与预计投入**：由 `c=3` 独立验收者在 `3023d5837af43f68aa483ce322b5053e423f36b3` 干净克隆上复验 `M-02` 并退休 `R-03`（预计 5–8 分钟）。
- **偏离说明**：无（`FocusManager::set_focus_internal` 在检测到存在未结算的 `pending_removal_fallback` 时立即以 `pending.prev_focused` 与缓存 `blur_callbacks` 结算切换，保证了同 batch 内 `unregister -> focus` 的 Blur-before-Focus 次序并避免显式 `clear_focus()` 被批末回退覆盖）。
- **证据位置**：
  - `docs/prism-reactive-lists-focus-theme-and-widgets/evidence/cycle-3/{update_mbti,fmt_check,check_docs,check_rc_cleanup,focus_pkg_boundary,test_m02_native,test_m02_js,test_m02_wasm_gc,test_all_native,test_all_js,test_all_wasm_gc,deps_clean}.log`
  - `docs/prism-reactive-lists-focus-theme-and-widgets/prism-reactive-lists-focus-theme-and-widgets-acceptance.md`
  - commit `3023d5837af43f68aa483ce322b5053e423f36b3`
- **本轮用量**：无（执行环境未上报 token/费用）
- **活动墙钟**：约 12 分钟
- **下一步**：交主 agent 派发 `c=3` 独立验收者。

## c3-accept-dispatch · 主 agent（派发 c=3 独立验收者）

- **模型与强度**：Gemini 4 Neon / High（验收者指定：Gemini 4 Neon / High）
- **结论**：已核实 `M-02.S1` 检查点提交 `3023d5837af43f68aa483ce322b5053e423f36b3` 与验收记录「工作者提案」完整落盘，现派发新 `c=3` 独立验收者在干净克隆上复验 `M-02`（`待审`）。
- **证据位置**：`docs/prism-reactive-lists-focus-theme-and-widgets/prism-reactive-lists-focus-theme-and-widgets-acceptance.md`
- **本轮用量**：无
- **活动墙钟**：约 1 分钟
- **下一步**：等待 `c=3` 独立验收者返回结论。


## c3 · 验收者（M-02.S1 首次独立验收与里程碑验收）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`接受`（`M-02` 由 `待审` 晋升为 `已完成`，`milestones: 1/5 -> 2/5`，风险 `R-03` 退休，`risks: 2/5 -> 3/5`，`progress` 追加 `2`，`current-milestone: M-02 -> M-03`，`cycle` 推进为 `3/6`，`next-step` 切换为 `M-03.S1`）。
- **设计差异核对**：`diff approved-d1` 仅含状态头与 `M-01`/`M-02` 里程碑状态推进，零越界自治改动。
- **上一轮预期核对（对照 `c=2` 验收记录 `c=3` 预期）**：
  1. 「`M-02.S1` 全部 `REQ-03` 与 `REQ-04` 行为在干净克隆三后端 `./src/focus ./src/a11y ./src/app` 零警告测试全绿且既有测试零回归」：**命中**（干净克隆 `3023d58` 上三后端 `focus`/`a11y`/`app` `143/143` 及全仓 `native` 11 包 `318/318`、`js` 10 包 `312/312`、`wasm-gc` 10 包 `312/312` 全绿，`evidence/cycle-3/accept_clean_clone.log`；独立对抗探针覆盖 `FocusNodeOptions::new(fallback)`/`node_fallback`/`set_fallback`、同 batch 双移除、`with_deferred_focus_fallback` 与 `rt.batch` 双向嵌套、`KeyEventKind::Repeat` + `Node`/`Trap` 防护、`mount_dynamic` 卸载嵌套 `box` 内活跃 IME 编辑器、`mount_keyed` 嵌套 `box` 切分支与 `BoxBuilder::a11y_id` 链式顺序，三后端 `113/113` 全绿，`evidence/cycle-3/accept_adversarial_probe.log`）。
  2. 「`src/focus/moon.pkg` 无 `@editor` 反向依赖，`update-mbti.sh` 零漂移、`moon fmt --check`、`check-docs.sh`、`check-rc-cleanup.sh`（`violations=0 unknown=0`）与 `.deps/*` 零污染全绿」：**命中**（`FOCUS_NO_EDITOR_OK`、`MBTI_ZERO_DRIFT_OK`、`FMT_CHECK_OK`、`docs=4 links=81 scanned_files=179 root_pub=1 app_leaks=0`、`RC_CLEANUP_SELF_TEST_PASS 24/24`、`RC_CLEANUP_PASS files=42 audited_structs=35 closure_enums=2 violations=0 unknown=0`、`moonbit_init=1 exported=57/57`、四上游 `dirty=0`，`evidence/cycle-3/accept_clean_clone.log`、`evidence/cycle-3/accept_adversarial_probe.log`）。
  3. 「`M-02` 晋升 `已完成`（`milestones: 1/5 -> 2/5`）并退休风险 `R-03`（`risks: 2/5 -> 3/5`）」：**命中**。
  4. 「预计投入：工作者 10–15 分钟，验收者 5–8 分钟」：**命中**（工作者约 12 分钟，验收者约 6 分钟）。估算核对点（设计§7）：前两里程碑实测 3 圈（`M-01` 含 1 次返工 2 圈、`M-02` 1 圈直过，单步工作者均值 ~10 分钟、验收均值 ~6 分钟），与剩余 3 里程碑及 `C = 6` 估算一致，无需调整 `C`。
- **本轮预期与预计投入（下一圈 `c=4`，`M-03.S1`）**：
  1. `M-03.S1` 全部 `REQ-05` 行为（`ButtonBuilder` 主题绑定、`TextEditorView::set_style` 仅改色保滚动 + `MountedTextEditor::bind_style`、`EditorConfig.read_only` 全交互/冒泡/`has_focused_editor`/A11y 契约、`@widgets.{Popover, ContextMenu, Tooltip, SplitPane, ScrollView}` 运行时主题热切换）在干净克隆三后端 `./src/editor ./src/widgets ./src/app` 零警告测试全绿且全仓既有测试零回归。
  2. `update-mbti.sh` 零漂移、`moon fmt --check`、`check-docs.sh`、`check-rc-cleanup.sh`（`violations=0 unknown=0`）与 `.deps/*` 零污染全绿。
  3. 里程碑 `M-03` 晋升 `已完成`（`milestones: 2/5 -> 3/5`）。
  4. 预计投入：工作者约 12–18 分钟，验收者约 6–8 分钟。
- **偏离说明**：无（干净克隆除 `M-02` 必跑命令外一并复验了全仓 11/10/10 包三后端测试、`spine_native` 57/57 符号表审计与独立对抗探针）。
- **证据位置**：
  - `docs/prism-reactive-lists-focus-theme-and-widgets/evidence/cycle-3/accept_clean_clone.log`
  - `docs/prism-reactive-lists-focus-theme-and-widgets/evidence/cycle-3/accept_adversarial_probe.log`
  - `docs/prism-reactive-lists-focus-theme-and-widgets/prism-reactive-lists-focus-theme-and-widgets-acceptance.md`
- **本轮用量**：无（执行环境未上报 token/费用）
- **活动墙钟**：约 6 分钟
- **下一步**：交主 agent 派发 `M-03.S1` 新工作者。

## c4-dispatch · 主 agent（派发 M-03.S1 工作者 + M-02 估算核对）

- **模型与强度**：Gemini 4 Neon / High（工作者指定：Gemini 4 Neon / High）
- **结论**：`c=3` 独立验收返回 `接受`，`M-02` 晋升 `已完成`（`milestones: 2/5`），`R-03` 已退休（`risks: 3/5`）。完成设计第 7 节估算核对点：前两里程碑实测 3 圈（工作者约 13–14m/步、6m 返工，验收约 5–7m/圈，复评 0 次），剩余 `M-03`/`M-04`/`M-05` 预计各 1 圈，总计 6 圈与 `C=6` 完全吻合。现核对状态头与 `acceptance.md` 一致，派发新 `M-03.S1` 工作者（覆盖 `REQ-05`、`D-04`、`D-05`）。
- **上一轮预期核对**：`c=3` 全部 3 条预期均命中（`M-02` 全行为与既有回归三后端全绿、包边界与 B 类门禁全绿、`M-02` 晋升 `已完成` 且 `R-03` 退休）。
- **事实交底要点（已核实源码线索）**：
  - `src/app/blueprint.mbt:2660-2960` 为 `ButtonBuilder`（注意 `ButtonBuilder::bind_colors` 的 `hover`/`pressed`/`disabled` 闭包槽位统一用 `@delta.ScopedCell` 托管，并在 `colors()` / `bind_normal_color()` 调用时妥善清理冲突的响应式槽位）。
  - `src/editor/types.mbt`、`src/editor/state.mbt`、`src/editor/view.mbt:952,1115-1170` 为 `EditorConfig`、`should_show_caret()`、`TextEditorView::set_style`（第 1164 行无条件置 `scroll_to_caret_pending = true` 须改为仅排版/尺寸字段变化时置位，且仅颜色变化不脏布局，同时刷新选区与 IME 下划线池颜色）。
  - `src/app/blueprint.mbt` `AppCore::has_focused_editable_text_editor()`、`AppCore::handle_editor_key_event`、`src/app/session.mbt` `query_interaction_state` / `CaretBlinkTick` / `Ime*` / `ClipboardPaste` 与 `src/app/facade.mbt` `MountedTextEditor` / `text_editor` 需统一接入 `view.is_read_only()`（注意 `has_focused_editable_text_editor` 与 `InteractionState.has_focused_editor` 均仅在聚焦可编辑编辑器时为 `true`，且只读编辑器在 `handle_editor_key_event` 对编辑键与普通字符绝不调用 `consume()`/`stop_propagation()`）。
  - `src/widgets/{popover,context_menu,tooltip,split_pane,scroll_view}.mbt` 五类控件各自补齐 `set_theme_colors` 与 `bind_theme_colors`（闭包必须经 `OwnerScope` 清理或 `@delta.Scoped*` 托管，确保 `check-rc-cleanup.sh` 保持 `violations=0 unknown=0`；已打开的 `Popover`/`ContextMenu`/`Tooltip` 面板、条目、文本与 `SplitPane` 分割条、`ScrollView` 轨道/滑块需即时更新场景视觉不重建子树）。
- **证据位置**：`docs/prism-reactive-lists-focus-theme-and-widgets/prism-reactive-lists-focus-theme-and-widgets-acceptance.md`
- **本轮用量**：无
- **活动墙钟**：约 1 分钟
- **下一步**：等待 `M-03.S1` 工作者提交检查点与提案，随后派发 `c=4` 独立验收者。

## c4 · 工作者（M-03.S1）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：完成 `M-03.S1`（`REQ-05`、`D-04`、`D-05`）实现、先红后绿 `TextEditorView::set_style` 复现验证、三后端回归测试与全部门禁验证，已提交并推送检查点 commit `29461dcc5b8704d993ef7848603437d304dc1793`，将设计文档 `M-03` 标为 `待审`，并在验收记录末尾写入「工作者提案」。
- **上一轮预期核对**：
  1. `c=3` 预期 1（`M-03.S1` 全部 `REQ-05` 行为在三后端 `./src/editor ./src/widgets ./src/app` 零警告测试全绿且全仓既有测试零回归）：自测通过（目标包三后端 `191/191 passed`，全仓 `native` 11 包 `326/326`、`js` 10 同构包 `320/320`、`wasm-gc` 10 同构包 `320/320`；待 `c=4` 验收者独立复验）。
  2. `c=3` 预期 2（`update-mbti.sh` 零漂移、`moon fmt --check`、`check-docs.sh`、`check-rc-cleanup.sh` 与 `.deps/*` 零污染全绿）：自测全部 exit 0（`root_pub=1 app_leaks=0`、`violations=0 unknown=0`、`moonbit_init=1 exported=57/57`、四上游 `dirty=0`）。
  3. 预计投入（工作者 12–18 分钟）：实际约 14 分钟。
- **本轮预期与预计投入**：由 `c=4` 独立验收者在 `29461dcc5b8704d993ef7848603437d304dc1793` 干净克隆上复验 `M-03` 并推进 `M-03 -> 已完成`（预计 6–8 分钟）。
- **偏离说明**：无。
- **证据位置**：
  - `docs/prism-reactive-lists-focus-theme-and-widgets/evidence/cycle-4/{repro_set_style_before_fix,update_mbti,fmt_check,check_docs,check_rc_cleanup,focus_pkg_boundary,deps_clean,test_m03_native,test_m03_js,test_m03_wasm_gc,test_all_native,test_all_js,test_all_wasm_gc,symbol_audit}.log`
  - `docs/prism-reactive-lists-focus-theme-and-widgets/prism-reactive-lists-focus-theme-and-widgets-acceptance.md`
  - commit `29461dcc5b8704d993ef7848603437d304dc1793`
- **本轮用量**：无（执行环境未上报 token/费用）
- **活动墙钟**：约 14 分钟
- **下一步**：交主 agent 派发 `c=4` 独立验收者。

## c4-accept-dispatch · 主 agent（派发 c=4 独立验收者）

- **模型与强度**：Gemini 4 Neon / High（验收者指定：Gemini 4 Neon / High）
- **结论**：已核实 `M-03.S1` 检查点提交 `29461dcc5b8704d993ef7848603437d304dc1793` 与验收记录「工作者提案」完整落盘，现派发新 `c=4` 独立验收者在干净克隆上复验 `M-03`（`待审`）。
- **证据位置**：`docs/prism-reactive-lists-focus-theme-and-widgets/prism-reactive-lists-focus-theme-and-widgets-acceptance.md`
- **本轮用量**：无
- **活动墙钟**：约 1 分钟
- **下一步**：等待 `c=4` 独立验收者返回结论。


## c4 · 验收者（M-03.S1 首次独立验收与里程碑验收）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`接受`（`M-03` 由 `待审` 晋升为 `已完成`，`milestones: 2/5 -> 3/5`，`progress` 追加 `3`，`current-milestone: M-03 -> M-04`，`cycle` 推进为 `4/6`，`next-step` 切换为 `M-04.S1`）。
- **设计差异核对**：`diff approved-d1` 仅含状态头、`R-03` 退休与 `M-01`/`M-02`/`M-03` 里程碑状态推进，零越界自治改动。
- **上一轮预期核对（对照 `c=3` 验收记录 `c=4` 预期）**：
  1. 「`M-03.S1` 全部 `REQ-05` 行为（`ButtonBuilder` 主题绑定、`TextEditorView::set_style` 仅改色保滚动 + `MountedTextEditor::bind_style`、`EditorConfig.read_only` 全交互/冒泡/`has_focused_editor`/A11y 契约、`@widgets.{Popover, ContextMenu, Tooltip, SplitPane, ScrollView}` 运行时主题热切换）在干净克隆三后端 `./src/editor ./src/widgets ./src/app` 零警告测试全绿且全仓既有测试零回归」：**命中**（干净克隆 `29461dc` 上三后端 `editor`/`widgets`/`app` `191/191` 及全仓 `native` 11 包 `326/326`、`js` 10 包 `320/320`、`wasm-gc` 10 包 `320/320` 全绿，`evidence/cycle-4/accept_clean_clone.log`、`evidence/cycle-4/accept_adversarial_probe.log`；另核实修复前 `set_style` 复现日志 `evidence/cycle-4/repro_set_style_before_fix.log` 精确失败于 `0 != 120`；独立对抗探针在三后端 `3/3` 全绿，验证了 `ButtonBuilder` 静态/响应式覆盖矩阵与卸载停止求值、单行 `read_only` `Enter` 不触发 `on_submit` 且冒泡、macOS `Ctrl+K` 放行、`caret_visible_when_unfocused=true` 仍隐藏只读光标、仅背景/文字/光标色快路径零布局标脏、`bind_style` 重绑销毁旧效果、以及全部 5 类 `@widgets` 关闭态改色后打开、重绑销毁旧效果、`ContextMenu` 高亮切色再取消高亮恢复新 `item_color` 且保留非空 `ClipShape` 与销毁后严格洁净）。
  2. 「`update-mbti.sh` 零漂移、`moon fmt --check`、`check-docs.sh`、`check-rc-cleanup.sh`（`violations=0 unknown=0`）与 `.deps/*` 零污染全绿」：**命中**（`FOCUS_NO_EDITOR_OK`、`MBTI_ZERO_DRIFT_OK`、`FMT_CHECK_OK`、`docs=4 links=81 scanned_files=182 root_pub=1 app_leaks=0`、`RC_CLEANUP_SELF_TEST_PASS 24/24`、`RC_CLEANUP_PASS files=42 audited_structs=35 closure_enums=2 violations=0 unknown=0`、`moonbit_init=1 exported=57/57`、四上游 `dirty=0`，`evidence/cycle-4/accept_clean_clone.log`）。
  3. 「里程碑 `M-03` 晋升 `已完成`（`milestones: 2/5 -> 3/5`）」：**命中**。
  4. 「预计投入：工作者 12–18 分钟，验收者 6–8 分钟」：**命中**（工作者约 14 分钟，验收者约 7 分钟）。
- **本轮预期与预计投入（下一圈 `c=5`，`M-04.S1`）**：
  1. `M-04.S1` 全部 `REQ-06` 行为（`VirtualList` `StickToBottom`、`SplitPane` `Second` 定宽与折展、`@app.{scroll_view, split_pane}` 响应式尺寸、`Popover`/`Tooltip` `auto_size` 同帧 `LayoutEngine` 测量翻转与空闲帧 `is_noop()`）在干净克隆三后端 `./src/virtual ./src/widgets ./src/app` 零警告测试全绿且全仓既有测试零回归。
  2. `update-mbti.sh` 零漂移、`moon fmt --check`、`check-docs.sh`、`check-rc-cleanup.sh`（`violations=0 unknown=0`）、`spine_native` 57/57 导出符号不变与 `.deps/*` 零污染全绿。
  3. 里程碑 `M-04` 晋升 `已完成`（`milestones: 3/5 -> 4/5`）并退休风险 `R-04`（`risks: 3/5 -> 4/5`）。
  4. 预计投入：工作者约 14–20 分钟，验收者约 6–9 分钟。
- **偏离说明**：无（干净克隆除 `M-03` 必跑命令外一并复验了全仓 11/10/10 包三后端测试、`spine_native` 57/57 符号表审计与独立三后端对抗探针）。
- **证据位置**：
  - `docs/prism-reactive-lists-focus-theme-and-widgets/evidence/cycle-4/accept_clean_clone.log`
  - `docs/prism-reactive-lists-focus-theme-and-widgets/evidence/cycle-4/accept_adversarial_probe.log`
  - `docs/prism-reactive-lists-focus-theme-and-widgets/evidence/cycle-4/repro_set_style_before_fix.log`
  - `docs/prism-reactive-lists-focus-theme-and-widgets/prism-reactive-lists-focus-theme-and-widgets-acceptance.md`
- **本轮用量**：无（执行环境未上报 token/费用）
- **活动墙钟**：约 7 分钟
- **下一步**：交主 agent 派发 `M-04.S1` 新工作者。

## c5-dispatch · 主 agent（派发 M-04.S1 工作者）

- **模型与强度**：Gemini 4 Neon / High（工作者指定：Gemini 4 Neon / High）
- **结论**：`c=4` 独立验收返回 `接受`，`M-03` 晋升 `已完成`（`milestones: 3/5`）。现核对状态头与 `acceptance.md` 一致，派发新 `M-04.S1` 工作者（覆盖 `REQ-06`、`D-06`、`D-07`，退休风险 `R-04`）。
- **上一轮预期核对**：`c=4` 全部 3 条预期均命中（`M-03` 全行为与既有回归三后端全绿、全仓 B 类门禁全绿、`M-03` 晋升 `已完成`）。
- **事实交底要点（已核实源码线索）**：
  - `src/virtual/virtual_list.mbt:1-60,1215-1340` 为 `VirtualListConfig`、`apply_patch`、`sync_measured_heights` 与 `scroll_by`/`set_scroll_y` 入口；注意 `VirtualListConfig::new` 在省略 `anchor_policy` 时须 100% 保留既有 `preserve_anchor_at_top` 行为；启用 `StickToBottom` 时须确保初始挂载、尾部追加、`set_viewport_size` 及 `sync_measured_heights()`（含 `AppSession::compute_layout_with_convergence`）均在同帧对齐最新 `max_scroll_y()`。
  - `src/widgets/split_pane.mbt:1-380` 为 `SplitPaneConfig`、`compute_split_geometry` 与 `SplitPane`；注意 `sized_pane == Second` 时缩放保持第二窗格尺寸恒定、`set_second_visible(false)` 隐藏 `divider_scene`/`pane_b_scene` 且禁用分割条拖拽与释放进行中的指针捕获、`bind_second_visible` 重复调用释放旧 `EffectHandle` 并在 `scope.on_cleanup` 清理。
  - `src/app/facade.mbt:760-850` 为 `@app.split_pane` 与 `@app.scroll_view` 门面入口，直接接入可选 `container_size?` / `viewport_size?`。
  - `src/widgets/overlay.mbt`、`src/widgets/popover.mbt`、`src/widgets/tooltip.mbt` 与 `src/app/session.mbt`（`compute_layout_with_convergence` / `render_frame_wire`）：开启 `auto_size` 时先用 `OverlayLayer` 的 `LayoutEngine` 实测内容宽高（`Tooltip` 须去除初始定宽并同步刷新 `popup_scene` 的 `ClipShape` 与 `text_layout` 约束，避免 `N-02` 裁剪或换行失真），再在同帧调 `solve_overlay_layout_with_headless` 完成视口翻转与夹紧并收敛，确保首帧即落终态且下一空闲帧 `is_noop() == true`；注意 `OverlayLayer` 新增的 `auto_size_hooks` 必须在 `open_scope.on_cleanup` 与 `layer_scope.on_cleanup` 清空以通过 `check-rc-cleanup.sh`。
- **证据位置**：`docs/prism-reactive-lists-focus-theme-and-widgets/prism-reactive-lists-focus-theme-and-widgets-acceptance.md`
- **本轮用量**：无
- **活动墙钟**：约 1 分钟
- **下一步**：等待 `M-04.S1` 工作者提交检查点与提案，随后派发 `c=5` 独立验收者。

## c5 · 工作者（M-04.S1）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：完成 `M-04.S1`（`REQ-06`、`D-06`、`D-07`、`R-04`）实现、三后端回归测试与全部门禁验证，已提交并推送检查点 commit `f3b74a5388bfb577553933c2290f56e61f699a97`，将设计文档 `M-04` 标为 `待审`，并在验收记录末尾写入「工作者提案」。
- **上一轮预期核对**：
  1. `c=4` 预期 1（`M-04.S1` 全部 `REQ-06` 行为在三后端 `./src/virtual ./src/widgets ./src/app` 零警告测试全绿且全仓既有测试零回归）：自测通过（目标包三后端 `205/205 passed`，全仓 `native` 11 包 `335/335`、`js` 10 同构包 `329/329`、`wasm-gc` 10 同构包 `329/329`；待 `c=5` 验收者独立复验）。
  2. `c=4` 预期 2（`update-mbti.sh` 零漂移、`moon fmt --check`、`check-docs.sh`、`check-rc-cleanup.sh`、`spine_native` 57/57 与 `.deps/*` 零污染全绿）：自测全部 exit 0（`root_pub=1 app_leaks=0`、`violations=0 unknown=0`、`moonbit_init=1 exported=57/57`、四上游 `dirty=0`）。
  3. 预计投入（工作者 14–20 分钟）：实际约 16 分钟。
- **本轮预期与预计投入**：由 `c=5` 独立验收者在 `f3b74a5388bfb577553933c2290f56e61f699a97` 干净克隆上复验 `M-04` 并核验 `R-04` 退休（预计 6–9 分钟）。
- **偏离说明**：无（`OverlayLayer::sync_layout` 沿父链寻至布局树根以避免调用单层 `sync_layout` 时切换 `LayoutEngine.last_root_id` 隐藏主窗口兄弟子树；`Popover` 在 `auto_size == false` 时维持原 `clip: None` 保持既有 `theme_colors_test.mbt` 100% 兼容，在 `auto_size == true` 时同步刷新 `ClipShape::rect`）。
- **证据位置**：
  - `docs/prism-reactive-lists-focus-theme-and-widgets/evidence/cycle-5/{update_mbti,fmt_check,check_docs,check_rc_cleanup,focus_pkg_boundary,deps_clean,test_m04_native,test_m04_js,test_m04_wasm_gc,test_all_native,test_all_js,test_all_wasm_gc,symbol_audit}.log`
  - `docs/prism-reactive-lists-focus-theme-and-widgets/prism-reactive-lists-focus-theme-and-widgets-acceptance.md`
  - commit `f3b74a5388bfb577553933c2290f56e61f699a97`
- **本轮用量**：无（执行环境未上报 token/费用）
- **活动墙钟**：约 16 分钟
- **下一步**：交主 agent 派发 `c=5` 独立验收者。

## c5-accept-dispatch · 主 agent（派发 c=5 独立验收者）

- **模型与强度**：Gemini 4 Neon / High（验收者指定：Gemini 4 Neon / High）
- **结论**：已核实 `M-04.S1` 检查点提交 `f3b74a5388bfb577553933c2290f56e61f699a97` 与验收记录「工作者提案」完整落盘，现派发新 `c=5` 独立验收者在干净克隆上复验 `M-04`（`待审`）。
- **证据位置**：`docs/prism-reactive-lists-focus-theme-and-widgets/prism-reactive-lists-focus-theme-and-widgets-acceptance.md`
- **本轮用量**：无
- **活动墙钟**：约 1 分钟
- **下一步**：等待 `c=5` 独立验收者返回结论。


## c5 · 验收者（M-04.S1 首次独立验收）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`不接受`（`M-04` 由 `待审` 恢复为 `开放`，`milestones` 保持 `3/5`，`risks` 保持 `3/5`，`progress` 追加 `3`，`cycle` 推进为 `5/6`，`next-step` 保持 `M-04.S1` 由工作者局部返工闭合阻塞缺陷 `DEF-02`）。
- **设计差异核对**：`diff approved-d1` 仅含状态头、`R-03` 退休与 `M-01..M-04` 里程碑状态推进，零越界自治改动。
- **上一轮预期核对（对照 `c=4` 验收记录 `c=5` 预期）**：
  1. 「`M-04.S1` 全部 `REQ-06` 行为在干净克隆三后端 `./src/virtual ./src/widgets ./src/app` 零警告测试全绿且全仓既有测试零回归」：**部分命中 / 实测暴露阻塞缺陷**（干净克隆 `f3b74a5` 既有与新增测试全绿：目标三包 `205/205`、全仓 `native` 11 包 `335/335`、`js` 10 包 `329/329`、`wasm-gc` 10 包 `329/329`，`evidence/cycle-5/accept_clean_clone.log`；独立三后端对抗审查证实 `VirtualList` `StickToBottom`、`SplitPane` `Second` 定宽/折叠、`@app.{scroll_view, split_pane}` 响应式尺寸及 `Popover`/`Tooltip` `auto_size`（含 `split_overlay_plane=true`、500ms 延迟、中帧 `sync_hover`、超小视口钳制与空闲帧 `is_noop()`）均通过，但在 `SplitPane` `second_visible=false` 跨布局同步/渲染路径发现阻塞缺陷 `DEF-02`，`evidence/cycle-5/accept_repro_split_second_visible.log`、`accept_adversarial_probe.log`）。
  2. 「`update-mbti.sh` 零漂移、`moon fmt --check`、`check-docs.sh`、`check-rc-cleanup.sh`（`violations=0 unknown=0`）、`spine_native` 57/57 导出符号不变与 `.deps/*` 零污染全绿」：**命中**（`FOCUS_NO_EDITOR_OK`、`MBTI_ZERO_DRIFT_OK`、`FMT_CHECK_OK`、`docs=4 links=81 scanned_files=185 root_pub=1 app_leaks=0`、`RC_CLEANUP_SELF_TEST_PASS 24/24`、`RC_CLEANUP_PASS files=42 audited_structs=35 closure_enums=2 violations=0 unknown=0`、`moonbit_init=1 exported=57/57`、四上游 `dirty=0`，`evidence/cycle-5/accept_clean_clone.log`）。
  3. 「里程碑 `M-04` 晋升 `已完成`（`milestones: 3/5 -> 4/5`）并退休风险 `R-04`（`risks: 3/5 -> 4/5`）」：**未命中**（因阻塞缺陷 `DEF-02` 退回局部返工）。
  4. 「预计投入：工作者 14–20 分钟，验收者 6–9 分钟」：工作者约 16 分钟、验收者约 7 分钟，但主要推进预期（3）未命中。
- **缺陷检索行**：
  - `DEF-02：SplitPane second_visible=false 仅设 SceneGraph 可见性而未同步置 divider_layout/pane_b_layout 为 Display::None，经 sync_layout/VirtualHost 渲染后被 apply_layout_patches 覆写回 visible=true 且 pane_b 子树文本继续绘制 | REQ-06、D-07、M-04 完成条件 | 多副本漂移·src/widgets | 仅在 sync_layout 前检查 scene.visible，未在 VirtualHost/布局同步后检查 scene.visible 与 pane_b 文本绘制省略 | DEF-02（阻塞，开放） | evidence/cycle-5/accept_repro_split_second_visible.log`
- **本轮预期与预计投入（下一圈 `c=6`，`M-04.S1` 局部返工）**：
  1. 工作者统一 `SplitPane` 隐藏态在 `@layout`（`Display::None`）与 `@locus`（`visible=false`）的单一权威可见性并补齐三后端先红后绿回归，验证初始与切换 `second_visible=false` 经 `sync_layout` / `VirtualHost` 渲染后 `divider_scene`/`pane_b_scene` 均保持 `Some(false)`、`pane_b` 文本不发射 `DrawTextRun`，重新展开恢复正常绘制且空闲帧 `is_noop() == true`。
  2. `M-04` 全部门禁与全仓三后端测试在干净克隆退出 0，局部续验闭合 `DEF-02` 并使 `M-04` 晋升 `已完成`（`milestones: 3/5 -> 4/5`）及退休 `R-04`（`risks: 3/5 -> 4/5`）。
  3. 预计投入：工作者局部返工约 4–7 分钟，验收者局部续验约 4–6 分钟。
- **偏离说明**：无（干净克隆除 `M-04` 必跑命令外一并复验了全仓 11/10/10 包三后端测试、`spine_native` 57/57 符号表审计与独立三后端对抗探针）。
- **证据位置**：
  - `docs/prism-reactive-lists-focus-theme-and-widgets/evidence/cycle-5/accept_clean_clone.log`
  - `docs/prism-reactive-lists-focus-theme-and-widgets/evidence/cycle-5/accept_adversarial_probe.log`
  - `docs/prism-reactive-lists-focus-theme-and-widgets/evidence/cycle-5/accept_repro_split_second_visible.log`
  - `docs/prism-reactive-lists-focus-theme-and-widgets/prism-reactive-lists-focus-theme-and-widgets-acceptance.md`
- **本轮用量**：无（执行环境未上报 token/费用）
- **活动墙钟**：约 7 分钟
- **下一步**：交主 agent 续用/派发 `M-04.S1` 工作者按 `acceptance.md` 局部返工闭合 `DEF-02`。

## c6-rework-dispatch · 主 agent（续用 M-04.S1 工作者局部返工闭合 DEF-02）

- **模型与强度**：Gemini 4 Neon / High（续用原 `M-04.S1` 工作者，第 1/2 次续用）
- **结论**：`c=5` 独立验收返回 `不接受`（`VirtualList` `StickToBottom`、`SplitPane` `Second` 定宽、`@app.{scroll_view, split_pane}` 响应式尺寸与 `Popover`/`Tooltip` `auto_size` 及全仓基础门禁均已通过；发现 1 项阻塞实现缺陷 `DEF-02`：`SplitPane` `second_visible=false` 未将 `@layout` 权威源 `divider_layout`/`pane_b_layout` 置 `Display::None`，导致布局同步后 `Upsert` 补丁覆写回 `visible = Some(true)` 且 `pane_b` 文本继续绘制）。按「何时复评」不触发复评，直接续用原 `M-04.S1` 工作者做局部返工闭合 `DEF-02`。
- **上一轮预期核对**：`c=5` 预期 2 命中，预期 1、3 未命中（因 `DEF-02`）。
- **证据位置**：`docs/prism-reactive-lists-focus-theme-and-widgets/prism-reactive-lists-focus-theme-and-widgets-acceptance.md`、`docs/prism-reactive-lists-focus-theme-and-widgets/evidence/cycle-5/accept_repro_split_second_visible.log`
- **本轮用量**：无
- **活动墙钟**：约 1 分钟
- **下一步**：等待续用的 `M-04.S1` 工作者闭合 `DEF-02`、提交检查点并更新「工作者提案」，随后派发 `c=6` 新独立验收者做局部续验。

## c6 · 工作者（M-04.S1 局部返工，闭合 DEF-02）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：已完成 `DEF-02` 单一权威可见性结构性修复（`SplitPane` 隐藏态同步驱动 `divider_layout`/`pane_b_layout` 为 `Display::None`）及先红后绿三后端回归，全部 `M-04` 门禁与全仓三后端测试全绿；已提交并推送检查点 commit `a65886da917258fd0ece9e6cfdfdba8fa117641e`，将 `M-04` 标为 `待审` 并覆盖写入「工作者提案」。
- **上一轮预期核对**：
  1. `c=5` 验收者预期 1（`DEF-02` 回归修复前目标断言失败、修复后三后端全绿，`second_visible=false` 经 `sync_layout`/`VirtualHost` 渲染后保持 `Some(false)` 且 `pane_b` 文本不绘制/旧 `ShapedTextId` 退休，展开后恢复且空闲帧 `is_noop() == true`）：修复前 2/2 在目标断言 `Some(true) != Some(false)` 失败（`evidence/cycle-6/repro_def02_before_fix.log`），修复后三后端 `206/206` 与全仓 `336/330/330` 全绿（待 `c=6` 验收者独立复验）。
  2. `c=5` 验收者预期 2（`M-04` 全部门禁零警告通过、`.mbti` 零漂移、`spine_native` 57/57、`.deps/*` 零污染）：自测全部 exit 0（待 `c=6` 验收者在干净克隆上独立复验）。
  3. 预计投入（工作者局部返工 4–7 分钟）：实际约 5 分钟。
- **本轮预期与预计投入**：由 `c=6` 独立验收者在 `a65886da917258fd0ece9e6cfdfdba8fa117641e` 干净克隆上局部续验闭合 `DEF-02`、推进 `M-04 -> 已完成` 并退休 `R-04`（预计 4–6 分钟）。
- **偏离说明**：无。
- **证据位置**：
  - `docs/prism-reactive-lists-focus-theme-and-widgets/evidence/cycle-6/{repro_def02_before_fix,update_mbti,fmt_check,check_docs,check_rc_cleanup,focus_pkg_boundary,deps_clean,test_m04_native,test_m04_js,test_m04_wasm_gc,test_all_native,test_all_js,test_all_wasm_gc,symbol_audit}.log`
  - `docs/prism-reactive-lists-focus-theme-and-widgets/prism-reactive-lists-focus-theme-and-widgets-acceptance.md`
  - commit `a65886da917258fd0ece9e6cfdfdba8fa117641e`
- **本轮用量**：无（执行环境未上报 token/费用）
- **活动墙钟**：约 5 分钟
- **下一步**：交主 agent 派发 `c=6` 独立验收者。

## c6-accept-dispatch · 主 agent（派发 c=6 独立验收者）

- **模型与强度**：Gemini 4 Neon / High（验收者指定：Gemini 4 Neon / High）
- **结论**：已核实 `M-04.S1` 局部返工检查点提交 `a65886da917258fd0ece9e6cfdfdba8fa117641e` 与验收记录「工作者提案」完整落盘，现派发新 `c=6` 独立验收者在干净克隆上局部续验 `DEF-02` 与 `M-04`（`待审`）。
- **证据位置**：`docs/prism-reactive-lists-focus-theme-and-widgets/prism-reactive-lists-focus-theme-and-widgets-acceptance.md`
- **本轮用量**：无
- **活动墙钟**：约 1 分钟
- **下一步**：等待 `c=6` 独立验收者返回结论。


## c6 · 验收者（M-04.S1 局部续验与里程碑验收）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`接受`（闭合阻塞缺陷 `DEF-02`，`M-04` 由 `待审` 晋升为 `已完成`，`milestones: 3/5 -> 4/5`，风险 `R-04` 退休，`risks: 3/5 -> 4/5`，`progress` 追加 `4`，`current-milestone: M-04 -> M-05`，`cycle` 推进为 `6/6`，`next-step` 切换为 `M-05.S1`）。
- **设计差异核对**：`diff approved-d1` 仅含状态头、`R-03` 退休与 `M-01..M-04` 里程碑状态推进，零越界自治改动。
- **上一轮预期核对（对照 `c=5` 验收记录 `c=6` 预期）**：
  1. 「`DEF-02` 回归用例在修复前目标断言失败、修复后在干净克隆三后端 `./src/virtual ./src/widgets ./src/app` 零警告全绿：`SplitPane` 初始与切换 `second_visible=false` 经 `sync_layout` 与 `VirtualHost` 渲染后 `divider_scene`/`pane_b_scene` 均保持 `Some(false)` 且 `pane_b` 文本不发射 `DrawTextRun`，重新展开后恢复绘制且空闲帧 `is_noop() == true`、关窗严格洁净」：**命中**（核实修复前复现日志 `evidence/cycle-6/repro_def02_before_fix.log` 两项回归均以 `Some(true) != Some(false)` 失败，`REPRO_EXIT=2`；干净克隆 `a65886d` 上三后端 `virtual`/`widgets`/`app` `206/206` 及全仓 `native` 11 包 `336/336`、`js` 10 包 `330/330`、`wasm-gc` 10 包 `330/330` 全绿，`evidence/cycle-6/accept_clean_clone.log`；独立三后端对抗探针覆盖深层嵌套 `pane_b` 隐藏期响应式更新严格 no-op、`Vertical`/`First`/`clip_panes=true` 隐藏态指针交互隔离、以及嵌套 `SplitPane` 5 轮交替显隐 `text_pool.active_count == 2` 与关窗严格洁净，三后端 `123/123` 全绿，`evidence/cycle-6/accept_adversarial_probe.log`）。
  2. 「`M-04` 全部门禁（`update-mbti.sh` 零漂移、`moon fmt --check`、`check-docs.sh`、`check-rc-cleanup.sh` `violations=0 unknown=0`、`! grep -q "prism/editor" src/focus/moon.pkg`、全仓三后端测试、`spine_native` 57/57 与 `.deps/*` 零污染）在干净克隆退出 0」：**命中**（`FOCUS_NO_EDITOR_OK`、`MBTI_ZERO_DRIFT_OK`、`FMT_CHECK_OK`、`docs=4 links=81 scanned_files=185 root_pub=1 app_leaks=0`、`RC_CLEANUP_SELF_TEST_PASS 24/24`、`RC_CLEANUP_PASS files=42 audited_structs=35 closure_enums=2 violations=0 unknown=0`、`moonbit_init=1 exported=57/57`、四上游 `dirty=0`，`evidence/cycle-6/accept_clean_clone.log`）。
  3. 「局部续验闭合 `DEF-02`，`M-04` 晋升 `已完成`（`milestones: 3/5 -> 4/5`）并退休风险 `R-04`（`risks: 3/5 -> 4/5`）」：**命中**。
  4. 「预计投入：工作者局部返工 4–7 分钟，验收者局部续验 4–6 分钟」：**命中**（工作者约 5 分钟，验收者约 6 分钟）。
- **缺陷检索行**：
  - `DEF-02：SplitPane second_visible=false 仅设 SceneGraph 可见性而未同步置 divider_layout/pane_b_layout 为 Display::None，经 sync_layout/VirtualHost 渲染后被 apply_layout_patches 覆写回 visible=true 且 pane_b 子树文本继续绘制 | REQ-06、D-07、M-04 完成条件 | 多副本漂移·src/widgets | 此前缺少布局同步与 VirtualHost 帧渲染后的场景可见性与隐藏子树文本省略回归，已在 make_pane_style/make_divider_style/try_new/apply_geometry 统一以 second_visible 驱动 Display::None 并补齐三后端回归 | DEF-02（已闭合） | a65886da917258fd0ece9e6cfdfdba8fa117641e`
- **本轮预期与预计投入（下一圈 `c=7`，`M-05.S1`）**：
  1. `scripts/invalidate-stale-native-stubs.sh` 落地并接入原生构建入口，正反缓存失效自测通过，本地五门禁（`ci.sh`、`check-docs.sh`、`check-rc-cleanup.sh`、`test-external-app.sh`、`verify-clean-clone.sh`）全部零警告退出 0。
  2. 分支合入最新 `origin/main` 并推送后，PR 在 GitHub Actions `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台全绿并 `--merge` 合入 `origin/main`。
  3. 验收者在 `origin/main` 干净克隆复验全仓门禁、契约 `C-01..C-03` 与三平台 CI 运行记录全部通过，退休风险 `R-05`（`risks: 4/5 -> 5/5`），`M-05` 晋升 `已完成`（`milestones: 4/5 -> 5/5`），任务进入终态 `已完成`。
  4. 预计投入：工作者约 15–25 分钟（含 `verify-clean-clone.sh` 与三平台 CI 等待），验收者约 8–12 分钟。
- **偏离说明**：无（干净克隆除 `M-04` 必跑命令外一并复验了全仓 11/10/10 包三后端测试、`spine_native` 57/57 符号表审计与独立三后端对抗探针）。
- **证据位置**：
  - `docs/prism-reactive-lists-focus-theme-and-widgets/evidence/cycle-6/accept_clean_clone.log`
  - `docs/prism-reactive-lists-focus-theme-and-widgets/evidence/cycle-6/accept_adversarial_probe.log`
  - `docs/prism-reactive-lists-focus-theme-and-widgets/evidence/cycle-6/repro_def02_before_fix.log`
  - `docs/prism-reactive-lists-focus-theme-and-widgets/prism-reactive-lists-focus-theme-and-widgets-acceptance.md`
- **本轮用量**：无（执行环境未上报 token/费用）
- **活动墙钟**：约 6 分钟
- **下一步**：交主 agent 派发 `M-05.S1` 新工作者。

## c7-dispatch · 主 agent（派发 M-05.S1 工作者）

- **模型与强度**：Gemini 4 Neon / High（工作者指定：Gemini 4 Neon / High）
- **结论**：`c=6` 独立验收返回 `接受`，`DEF-02` 已闭合、`R-04` 已退休（`risks: 4/5`）、`M-04` 晋升 `已完成`（`milestones: 4/5`）。现核对状态头与 `acceptance.md` 一致，派发最后一个里程碑 `M-05.S1` 的新工作者（覆盖 `REQ-07`、`D-08`，退休风险 `R-05`，含三平台 CI 全绿与 PR `--merge` 合入 `main`）。
- **上一轮预期核对**：`c=6` 全部 3 条预期均命中（`DEF-02` 先红后绿与对抗探针通过、全仓门禁与三后端全绿、`M-04` 晋升 `已完成` 且 `R-04` 退休）。
- **事实交底要点（已核实源码线索）**：
  - 需接入 `scripts/invalidate-stale-native-stubs.sh` 的原生构建入口：`scripts/ci.sh:60`、`scripts/test-native-hosts.sh:66`、`scripts/build-macos-app.sh:477`（传 `--build-root "$WORK_DIR"`）、`scripts/build-windows-app.sh:334`（传 `--build-root "$WORK_DIR"`），支持可选 `--self-test` 做正反自测（验证修改头文件后清除 `_build/native/{debug,release}` 下陈旧 `spine_stub.{o,obj}`，未修改时保留缓存），且哈希计算需兼容 `ubuntu-latest`/`macos-latest`/`windows-latest`（例如优先 `node` 或 `sha256sum`/`shasum -a 256` 回退）。
  - 严格遵守 `scripts/check-docs.sh`：新建/修改的 `scripts/` 严禁出现机器私有绝对路径或下游业务名。
  - PR 检查点只提交产品与脚本改动，不要把 `docs/prism-reactive-lists-focus-theme-and-widgets/` 提交进 PR（终态由主 agent 单独提交落盘）。
  - PR 流程严格按任务特定说明第 3 条：`git fetch origin && git merge --no-edit origin/main` -> 本地五门禁全绿 -> `git push -u origin prism-reactive-lists-focus-theme-and-widgets` -> `gh pr create --base main --head prism-reactive-lists-focus-theme-and-widgets --fill`（或 `gh pr ready`）-> `until [ "$(gh pr checks prism-reactive-lists-focus-theme-and-widgets --json name --jq 'length' 2>/dev/null || echo 0)" -gt 0 ]; do sleep 3; done` -> `gh pr checks prism-reactive-lists-focus-theme-and-widgets --watch`（确认 `ubuntu-latest`/`macos-latest`/`windows-latest` 全绿）-> `gh pr merge prism-reactive-lists-focus-theme-and-widgets --merge`（严禁传 `--delete-branch`）。
- **证据位置**：`docs/prism-reactive-lists-focus-theme-and-widgets/prism-reactive-lists-focus-theme-and-widgets-acceptance.md`
- **本轮用量**：无
- **活动墙钟**：约 1 分钟
- **下一步**：等待 `M-05.S1` 工作者完成五门禁、三平台 PR CI 合入 `main` 并提交提案，随后派发 `c=7` 独立验收者在 `origin/main` 干净克隆上做最终验收。


## c7 · 工作者（M-05.S1）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：完成 `M-05.S1`（`REQ-07`、`D-08`、`R-05`），落地跨平台头文件哈希驱动 `scripts/invalidate-stale-native-stubs.sh` 并接入 `scripts/{ci,test-native-hosts,build-macos-app,build-windows-app,verify-clean-clone}.sh`，通过本地五门禁及 GitHub Actions 三平台 PR CI（Run `51917513110`），已将 PR #22（`https://github.com/fluxionlab/prism/pull/22`）以 `--merge` 合入 `main`（merge commit `83b47a9a8bb78dac2ab85ec427b35b2a5359c0d2`），将设计文档 `M-05` 标为 `待审` 并在验收记录末尾写入「工作者提案」。
- **上一轮预期核对**：
  1. `c=6` 预期 1（`scripts/invalidate-stale-native-stubs.sh` 落地并接入原生构建入口，正反缓存失效自测通过，本地五门禁全绿退出 0）：自测全部通过（`NATIVE_STUB_INVALIDATION_SELF_TEST_PASS cases=7 temp_cleaned=1`、`ci.sh` / `check-docs.sh` / `check-rc-cleanup.sh` / `test-external-app.sh` / `verify-clean-clone.sh` 全部 exit 0；待 `c=7` 验收者独立复验）。
  2. `c=6` 预期 2（分支合入最新 `origin/main` 并推送后，PR 在 GitHub Actions `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台全绿并 `--merge` 合入 `origin/main`）：已达成（PR #22 Run `51917513110` 三平台全绿，merge commit `83b47a9a8bb78dac2ab85ec427b35b2a5359c0d2`；注：首次 `macos-latest` 因 GitHub 托管 runner 排队 15 分钟 0 步被平台取消，经 `gh run rerun 51917513110 --failed` 重跑 8m36s 通过）。
  3. 预计投入（工作者 15–25 分钟）：实际约 35 分钟（多出约 10 分钟系 `macos-latest` 首次 runner 排队 15m 取消后重跑 9m 导致）。
- **本轮预期与预计投入**：由 `c=7` 独立验收者在 `origin/main`（`83b47a9a8bb78dac2ab85ec427b35b2a5359c0d2`）干净克隆上复验全仓门禁、契约 `C-01..C-03` 与 Run `51917513110` 三平台 CI 记录，退休风险 `R-05` 并将 `M-05` 与任务推进至终态 `已完成`（预计 8–12 分钟）。
- **偏离说明**：除 `D-08` 指定的 `ci.sh`/`test-native-hosts.sh`/`build-macos-app.sh`/`build-windows-app.sh` 外，在 `verify-clean-clone.sh` 步骤 4 构建前同步调用了 `scripts/invalidate-stale-native-stubs.sh` 以保持全仓原生构建入口一致。
- **证据位置**：
  - `docs/prism-reactive-lists-focus-theme-and-widgets/evidence/cycle-7/{invalidate_stubs_self_test,check_docs,check_rc_cleanup,focus_pkg_boundary,deps_clean,gate1_ci,gate2_check_docs,gate3_check_rc_cleanup,gate4_test_external_app,gate5_verify_clean_clone,pr_create,pr_checks_watch,pr_checks_watch_rerun1,pr_merge}.log`
  - `docs/prism-reactive-lists-focus-theme-and-widgets/evidence/cycle-7/{pr_view,pr_checks_final,pr_merged_view,ci_run_51917513110}.json`
  - `docs/prism-reactive-lists-focus-theme-and-widgets/prism-reactive-lists-focus-theme-and-widgets-acceptance.md`
  - 分支 commit `7116e8e6e74b7a7699665c0e73982016ed3e183c` / `origin/main` merge commit `83b47a9a8bb78dac2ab85ec427b35b2a5359c0d2` / PR `https://github.com/fluxionlab/prism/pull/22`
- **本轮用量**：无（执行环境未上报 token/费用）
- **活动墙钟**：约 35 分钟（含三平台 CI 等待与 `macos-latest` 瞬时排队取消重跑）
- **下一步**：交主 agent 派发 `c=7` 独立验收者在 `origin/main` 干净克隆上做最终验收。

## c7-accept-dispatch · 主 agent（派发 c=7 独立验收者）

- **模型与强度**：Gemini 4 Neon / High（验收者指定：Gemini 4 Neon / High）
- **结论**：已核实 `M-05.S1` 检查点提交 `7116e8e6e74b7a7699665c0e73982016ed3e183c`、PR #22 合入 `origin/main`（`83b47a9a8bb78dac2ab85ec427b35b2a5359c0d2`）与验收记录「工作者提案」完整落盘，现派发新 `c=7` 独立验收者在 `origin/main` 干净克隆上独立复验 `M-05`（`待审`）、三平台 CI 运行记录与终态全部契约。
- **证据位置**：`docs/prism-reactive-lists-focus-theme-and-widgets/prism-reactive-lists-focus-theme-and-widgets-acceptance.md`
- **本轮用量**：无
- **活动墙钟**：约 1 分钟
- **下一步**：等待 `c=7` 独立验收者返回最终验收结论。


## c7 · 验收者（M-05.S1 及任务终态独立验收）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`已完成`（`M-05` 由 `待审` 晋升为 `已完成`，`milestones: 4/5 -> 5/5`，风险 `R-05` 退休，`risks: 4/5 -> 5/5`，`progress` 追加 `5`，`cycle` 推进为 `7/6`，`status: 实现中 -> 已完成`）。
- **设计差异核对**：`diff approved-d1` 仅含状态头、`R-03`/`R-04` 退休与 `M-01..M-05` 里程碑状态推进，零越界自治改动。
- **上一轮预期核对（对照 `c=6` 验收记录 `c=7` 预期）**：
  1. 「`scripts/invalidate-stale-native-stubs.sh` 落地并接入原生构建入口，正反缓存失效自测通过，本地五门禁（`ci.sh`、`check-docs.sh`、`check-rc-cleanup.sh`、`test-external-app.sh`、`verify-clean-clone.sh`）全部零警告退出 0」：**命中**（在 `origin/main` `83b47a9a` 干净克隆上全部独立复跑退出 0：`NATIVE_STUB_INVALIDATION_SELF_TEST_PASS cases=7 temp_cleaned=1`、`DOCS_CHECK_PASS docs=4 links=81 scanned_files=186 root_pub=1 app_leaks=0`、`RC_CLEANUP_SELF_TEST_PASS 24/24`、`RC_CLEANUP_PASS files=42 audited_structs=35 closure_enums=2 violations=0 unknown=0`、`native 336/336`、`js 330/330`、`wasm-gc 330/330`、`moonbit_init=1 exported=57/57`、`C11_ROUNDTRIP_PASS tests=51`、`MACOS_HOST_PASS tests=107`、`EXTERNAL_APP_INTEGRATION_PASS os=Darwin 57/57 + 60/60`、`CLEAN_CLONE_VERIFY_PASS`、四上游 `dirty=0`；真实构建对抗探针证实对 3 个真实 `spine_stub.o` 精准保持/失效/重编译及 POSIX shell 与 Node.js SHA-256 字节级一致，`evidence/cycle-7/accept_origin_main_clean_clone.log`、`accept_adversarial_stub_probe.log`）。
  2. 「分支合入最新 `origin/main` 并推送后，PR 在 GitHub Actions `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台全绿并 `--merge` 合入 `origin/main`」：**命中**（独立经 `gh pr view 22`、`gh run view 51917513110` 与三平台日志审计核实 PR #22 `https://github.com/fluxionlab/prism/pull/22` 在 `headSha=7116e8e6e74b7a7699665c0e73982016ed3e183c` 上 `ubuntu-latest`/`windows-latest`/`macos-latest` 全部 `SUCCESS` 且每平台均实测通过全量单测、C11/平台宿主与外部消费者打包，已于 `2026-12-26T08:12:06Z` `--merge` 合入 `origin/main` `83b47a9a8bb78dac2ab85ec427b35b2a5359c0d2`，且 `git diff 7116e8e origin/main` 为 0 行，`evidence/cycle-7/accept_ci_audit.log`）。
  3. 「验收者在 `origin/main` 干净克隆复验全仓门禁、契约 `C-01..C-03` 与三平台 CI 运行记录全部通过，退休风险 `R-05`（`risks: 4/5 -> 5/5`），`M-05` 晋升 `已完成`（`milestones: 4/5 -> 5/5`），任务进入终态 `已完成`」：**命中**。
  4. 「预计投入：工作者 15–25 分钟，验收者 8–12 分钟」：验收者约 10 分钟（命中）；工作者约 35 分钟（因 GitHub 托管 `macos-latest` runner 首次排队 15 分钟 0 步超时取消并重跑 9 分钟超出预计约 10 分钟）。
- **本轮预期与预计投入**：任务已达终态 `已完成`，无下一圈预期。
- **偏离说明**：无（除 `M-05` 与任务终态必跑命令外，一并执行了基于真实 `_build/native` `spine_stub.o` 与 shell/node 双路径的对抗缓存失效探针，并直接审计了 GitHub Actions Run `51917513110` 三平台完整作业日志）。
- **证据位置**：
  - `docs/prism-reactive-lists-focus-theme-and-widgets/evidence/cycle-7/accept_origin_main_clean_clone.log`
  - `docs/prism-reactive-lists-focus-theme-and-widgets/evidence/cycle-7/accept_adversarial_stub_probe.log`
  - `docs/prism-reactive-lists-focus-theme-and-widgets/evidence/cycle-7/accept_ci_audit.log`
  - `docs/prism-reactive-lists-focus-theme-and-widgets/prism-reactive-lists-focus-theme-and-widgets-acceptance.md`
- **本轮用量**：无（执行环境未上报 token/费用）
- **活动墙钟**：约 10 分钟
- **下一步**：移交主 agent 补充终态总结、提交落盘 `docs/prism-reactive-lists-focus-theme-and-widgets/`、同步推送 `main` 并按任务特定说明第 4 条启动队列接力会话。

## 终态总结 · 主 agent

- **终止状态与原因**：`已完成` — 全部 3 项核心目标契约（`C-01`、`C-02`、`C-03`）通过，全部 7 项编号要求（`REQ-01..REQ-07`）100% 达成，全部 5 条风险（`R-01..R-05`）退休，全部 5 个里程碑（`M-01..M-05`）`已完成`；PR #22（`https://github.com/fluxionlab/prism/pull/22`）在 GitHub Actions `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台全绿后 `--merge` 合入 `origin/main`（`83b47a9a8bb78dac2ab85ec427b35b2a5359c0d2`），并由 `c=7` 独立验收者在 `origin/main` 干净克隆上完整复验通过。
- **立项轮数、圈数与里程碑最终状态**：
  - 立项轮数：`design-round = 1/3`（2 次独立评审：`d0` `需要修订` -> `d1` `通过`）。
  - 执行圈数：`cycle = 7`（原估算 `C = 6`；多出 1 圈源于 `M-01` 与 `M-04` 各 1 次首次验收局部返工，均单圈闭合）。
  - 里程碑最终状态：`M-01` `已完成`（`c=2`）、`M-02` `已完成`（`c=3`）、`M-03` `已完成`（`c=4`）、`M-04` `已完成`（`c=6`）、`M-05` `已完成`（`c=7`）。
- **预期核对命中情况**：
  - 立项阶段：`d0`、`d1` 预期全命中（2/2）。
  - 实现验收阶段：7 圈验收共 21 条二元预期，18 条命中、3 条未命中（`c=1` 预期 3 因 `DEF-01` 未命中；`c=5` 预期 1、3 因 `DEF-02` 未命中）；`c=2`、`c=3`、`c=4`、`c=6`、`c=7` 全部 100% 命中。
- **评审账本统计**：阻塞问题 `3`（`B-01..B-03`，全部 `closed`）、注意事项 `5`（`N-01..N-05`，`note`）、驳回 `0`、转换为风险 `0`、范围外 `0`。
- **再入次数与原因**：`reentries = 0`（运行期复评 `0` 次）。
- **实现缺陷、验证缺口与结构性修改**：
  - 实现缺陷 `2` 项（均已闭合，零未闭合），验证缺口 `0` 项；逃逸类别分布：`B 用例不足` 2 项（`DEF-01`、`DEF-02`），`A` 0 项，`C` 0 项。
  - `DEF-01`（`生命周期未闭合·src/app`）：结构性修改为在 `TreeSlotNode[Id]` 增设无闭包 `SlotRootOwner` 并于 `TreeSlotNode::detach(core)` 摘除末个子槽时自动经 `release_*_slot_root_if_match` 回收空根槽（修复提交 `88697d7e63b629391bf7fba88474efff1b8998da`）。
  - `DEF-02`（`多副本漂移·src/widgets`）：结构性修改为 `SplitPane` 将 `second_visible == false` 统一驱动权威源 `@layout.LayoutEngine` 的 `divider_layout`/`pane_b_layout` 为 `Display::None`，消除布局同步后 `Upsert` 覆写可见性与隐藏子树继续塑形绘制（修复提交 `a65886da917258fd0ece9e6cfdfdba8fa117641e`）。
- **进度量完整序列**：`milestones_completed(up): 0, 0, 1, 2, 3, 3, 4, 5`。
- **主干既有缺陷及登记**：无（`0` 项）。
- **对编号要求的取舍**：无（`0` 项取舍，`REQ-01..REQ-07` 与四只读上游边界 100% 完整交付）。
- **各角色用量合计与实测单位成本**：
  - Token/费用：执行环境未上报（硬预算 `$0`，实际付费 `$0`）。
  - 实测墙钟：主 agent 累计约 15 分钟；独立评审 2 次（合计约 11 分钟）；工作者 7 次执行（5 次常规步：14m、13m、15m、17m、36m[含三平台 CI 等待与 macOS 排队重跑]，常规非 CI 步均值 ~14.8 分钟/步；2 次局部返工：6m、5.5m，均值 ~5.8 分钟/次）；验收者 7 次执行（7m、5m、7m、10m、8m、8m、10m，均值 ~7.9 分钟/圈）；运行期复评次数与圈数之比：`0/7 = 0.0%`。
- **人工介入次数**：`0` 次（全程无人值守闭环）。
- **对协议的改进建议**：
  1. 在 `M-01`（`DEF-01`）与 `M-04`（`DEF-02`）中，两起逃逸均属同类「只测了局部卸载前或整窗销毁后、未测局部卸载/隐藏后经下一帧布局同步的内部表与场景态」，建议在项目级自查清单中固化「局部卸载后检查内部注册表基线 + 隐藏后执行一帧完整 `render_frame` 检查可见性与 `DrawTextRun`」两条必验探针（证据：`evidence/cycle-1/accept_repro_slot_roots.log`、`evidence/cycle-5/accept_repro_split_second_visible.log`）。
  2. 在 `M-05` 中 `macos-latest` CI 出现一次平台排队 15m 未启动即取消的瞬态故障（经 `gh run rerun --failed` 后 8m36s 全绿），属典型测试资源暂不可用场景；现有「资源等待不结束轮次」条款有效兜底了该情况，无需新增规则（证据：`evidence/cycle-7/accept_ci_audit.log`）。
