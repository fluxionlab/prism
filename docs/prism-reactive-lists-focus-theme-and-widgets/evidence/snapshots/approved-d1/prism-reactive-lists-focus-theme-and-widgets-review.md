# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| B-01 | d0 | blocking | D-06（及 R-01） | 关键技术主张未经验证且与只读上游源码直接冲突：D-06 第 3 条称 VirtualTree::bind_roots 将变化同步至既有 replace_roots(...) 且仅标注需核实保留 expanded_keys，但实查 .deps/headless/src/reconcile/tree_key_projection.mbt:1762-1806 及 tree_key_projection_test.mbt:660 证实 TreeKeyProjection::replace_roots 以新 TreeNodeInput.expanded 为权威覆盖整棵树展开态，会清除旧树中已展开但新输入未标 expanded=true 的全部键。直接导致 REQ-02 与核心目标 1（VirtualTree::bind_roots 保留 expanded_keys）失败。须在立项期写明 VirtualTree 层在调用 replace_roots 前快照并合并既有展开键的确定性语义（明确旧树已展开键、旧树已折叠键、新出现键三类优先级）。 | closed | d1: 已修订 D-06 第 3 条与 R-01：VirtualTree::bind_roots 在调用 replace_roots 前基于 self.projection 快照既有节点存在性与展开态，按三类键确定性合并（旧树已展开->true、旧树已折叠->false、新出现->沿用输入 node.expanded），直接调用 replace_roots 保持既有语义 |
| B-02 | d0 | blocking | D-01（及 D-03 第 4 条） | 跨里程碑核心底座存在两处架构缺口，实现期证伪将导致重做已完成里程碑 M-01 并改变跨里程碑接口：(1) A11y 穿透漂移：src/app/blueprint.mbt:2264-2277 证实无 .a11y() 的中间 box 直接向 children 透传祖先 parent_a11y；D-01 仅在直接父容器维护单层 ChildSlotContainer 记录直接子节点，未定义静态兄弟或动态项经无 a11y 中间 box 或嵌套动态槽向祖先 parent_a11y 注册后代 a11y 节点时的插入偏移计算与列表重排机制，必然导致 A11yTree 与 Layout/Scene/Focus 错位；(2) KeyedReconciler 无外层包裹钩子与批末回调且 mount 先于 dispose：.deps/headless/src/reconcile/keyed_reconciler.mbt:273-277,842-944 证实 try_new 内部直接注册 source.on_change 调 apply_patches，Phase 3 顺序固定为 mount->update->on_move->on_unmount+dispose；因此 D-03 第 4 条字面包裹 for_each 刷新在只读上游下无法实现，且 mount 执行时待删旧项仍在父节点占槽、纯删插不触发 on_move、复合控件（text_editor/split_pane/scroll_view/virtual_*）由子包直接 append_child 到父末尾。同类检查范围：全部 13 类 ViewCtx 子元素挂载入口、嵌套动态槽（for_each/mount_keyed/mount_when_some/mount_dynamic）与无 a11y 中间 box 穿透。 | closed | d1: 已修订 D-01 与 D-03 第 4 条：(a) 拆分为三棵独立递归 TreeSlotNode[Id] 树解决无 .a11y() 中间 box 与嵌套动态槽透传，并统一覆盖全部 13 类子元素入口含复合控件原地重定位；(b) 经 PatchChannel::on_patch(scheduler?) 实证引入 ReconcileBatchScheduler 零上游改动包裹 KeyedReconciler 每次补丁批，在批末无条件执行 sync_region_order() 并先于 with_deferred_focus_fallback 退出完成 focus.reorder_children |
| B-03 | d0 | blocking | R-02（及 D-01 第 4 条） | 关键技术主张未做立项最小实验且消除分支逻辑无效：实查 src/*/pkg.generated.mbti 证实全仓目前零个包在公开 .mbti 签名暴露 @headless 类型，且 scripts/test-external-app.sh:246-256 及项目画像第 7 节第 4 条明文要求外部消费者无需在 moon.mod 声明 fluxionlab/headless。R-02 备选分支声称若编译器要求显式依赖则在 src/app 用 pub using @headless {type ReconcileError} 解决，但 pub using 仍会在 src/app/pkg.generated.mbti 引用 fluxionlab/headless/reconcile，无法消除未声明传递依赖问题。该签名直接定义 REQ-01 跨里程碑公开接口，须在立项期通过一次最小验证实验实测外部未声明 headless 的 moon.mod 能否编译消费暴露 @headless.ReconcileError[K] 的包，以实测退休 R-02 或给出成立的消除/取舍方案。 | closed | d1: 已在 d1 完成独立工作区最小实验（evidence/d1/exp_b03_external_headless_and_batch_dispose.log），实证暴露 @reconcile.ReconcileError[K] 的库可被未在 moon.mod 声明 fluxionlab/headless 的外部消费者在 native/js/wasm-gc 三后端零警告通过 moon check --deny-warn 与 moon test；已据此退休 R-02 并更新 D-01 第 4 条与 M-01 |
| N-01 | d0 | note | D-03（FocusManager 批末手动信号） | 在 rt.batch 退出触发的 SyncScheduler manual effect 回调内部调用 dispose_effect/dispose_signal 并派发用户 blur/focus 监听器时，建议在 M-02（或立项修订实验）确认 @delta.Runtime 允许在 flush 回调中自毁并保持 rt.diagnostics().is_clean() == true；同时明确 rt.flushing == true 且 !rt.in_batch() 场景的边界行为。 | note | |
| N-02 | d0 | note | D-07（Tooltip/Popover auto_size） | src/widgets/tooltip.mbt:334-395 证实 Tooltip::mount_open_popup 创建时即以初始大小硬编码 popup_scene 的 ClipShape::rect 并立即触发 on_open，且 text_layout 带 flex_grow(1.0)/min_width(0.0)。开启 auto_size 后须同步刷新 popup_scene 的 clip 矩形与 text_layout 约束，并明确 on_open 的触发时机与 rect 一致性。 | note | |
| N-03 | d0 | note | M-01/M-03/M-04（步的大小） | M-01、M-03、M-04 均跨 2-3 个包并包含 8-12+ 条独立业务规则，当前各压成单步 S1 且未在 retro.md 说明偏离「步的大小」的理由。建议在修订时按强内聚功能块拆步（如 M-03 拆主题热切换与 read_only 编辑器两步，M-04 拆 VirtualList/SplitPane 与 Popover/Tooltip auto_size 两步），降低合取验收整批返工成本。 | note | |
| N-04 | d0 | note | D-08（头文件缓存失效范围） | 本仓 _build/native 下存在 debug 与 release 两个目标目录（scripts/ci.sh 跑 debug、scripts/test-native-hosts.sh 跑 release），而 build-{macos,windows}-app.sh 构建于临时工作区；scripts/invalidate-stale-native-stubs.sh 应同时清理 _build/native/{debug,release} 下陈旧 spine_stub.{o,obj} 并覆盖带路径参数的外部工作区。 | note | |
| N-05 | d1 | note | D-01（TreeSlotNode 父引用与 ReconcileBatchScheduler::epoch） | 实现 D-01 时须注意两项细节：(1) TreeSlotNode 若持父槽指针，在 OwnerScope::on_cleanup 摘除时须同时清空 parent 引用（或改用槽位索引）以彻底避免 Perceus RC 双向强引用环；(2) ReconcileBatchScheduler 实现 @delta.Scheduler 时须将 epoch() 委托至 inner.epoch()（.deps/delta/src/core/scheduler.mbt:13,57），避免 clear() 后世代不同步。 | note | |

## d0 首次立项评审结论

- **结论**：`需要修订`（`design-round: 0/3 -> 1/3`，保持 `status: 立项中`）
- **四项评审条件核对**：
  1. **无未反驳阻塞问题**：**未通过**（开放 3 项：`B-01`、`B-02`、`B-03`；另记 4 项注意事项 `N-01..N-04`，不阻塞）。
  2. **核心目标契约与编号要求确立方式**：基本齐全，但 `B-01`/`B-02`/`B-03` 分别指向 `REQ-02`、`REQ-01`/`REQ-04` 与外部消费者接口契约的关键主张未核实或有架构缺口，须在修订中闭合。
  3. **真实切片运行与单位成本**：已验证 `evidence/d0/`（`check_docs`、`rc_self_test`、`rc_audit`、6 包 242 测试三后端及 `symbol_audit` 57/57），硬预算 `$0` 与估算分开。
  4. **风险清单与竖切**：`M-01` 为竖切片，但 `R-01` 对 `TreeKeyProjection::replace_roots` 的核实不实（见 `B-01`），`R-02` 的备选消除分支在 MoonBit 类型系统下逻辑无效且应通过立项最小实验核实（见 `B-03`）。
- **修订要求（不代替设计实现，只定需达成的闭合条件）**：
  1. **闭合 `B-01`**：修正 `D-06` 第 3 条（及 `R-01` 描述），明确 `VirtualTree::bind_roots` 在调用 `TreeKeyProjection::replace_roots` 之前如何保留既有 `expanded_keys` 并定义三类键（旧树已展开、旧树已折叠、新出现）的确定性合并语义。
  2. **闭合 `B-02`**：修正 `D-01` 与 `D-03` 第 4 条，给出：(a) 四棵树（尤其是 `A11yTree` 跨无 `.a11y()` 中间 `box` 与嵌套动态槽穿透时）的偏移计算与列表重排闭环；(b) 在不改只读上游 `.deps/headless` `KeyedReconciler` 前提下，将 `for_each` 接入批末焦点回退 `slot_root` 以及处理 `mount` 先于 `dispose`、无 `on_move` 删插与子包直接 `append_child` 复合控件的确定性同步机制。
  3. **闭合 `B-03`**：以立项最小实验实测「未声明 `fluxionlab/headless` 的外部 `moon.mod` 消费者能否编译消费在 `.mbti` 暴露 `@headless.ReconcileError[K]` 的 `src/app`」并留存输出到 `evidence/d1/`，据此退休 `R-02` 或给出成立的消除/接口取舍方案。


## d1 首次立项评审结论

- **结论**：`通过`（`status: 立项中 -> 实现中`，`next-step` 设为 `M-01.S1`，存基线快照 `evidence/snapshots/approved-d1`）
- **上一轮开放阻塞项逐项核验（`diff design-d1` + 源码/实验核实）**：
  1. **`B-01`（`D-06` 第 3 条 & `R-01`）**：**闭合成立**。独立核实 `.deps/headless/src/reconcile/pkg.generated.mbti` 确认 `TreeKeyProjection::contains_key` 与 `is_expanded` 可直接查询，`src/virtual/virtual_tree.mbt` 同包构造 `TreeNodeInput` 合并三类键（旧树已展开 -> `true`、旧树已折叠 -> `false`、新出现 -> 沿用 `node.expanded`）后再调用 `replace_roots`，兼顾直接 `replace_roots` 向后兼容与 `EffectHandle` 清理。
  2. **`B-02`（`D-01` & `D-03` 第 4 条）**：**闭合成立**。独立核实 `.deps/delta/src/patch/channel.mbt:223-254`（`PatchChannel::on_patch(scheduler?, ...)`）、`.deps/headless/src/reconcile/keyed_reconciler.mbt:206-210`（`source.on_change(scheduler?, ...)`）、`.deps/layout/src/tree/topology.mbt:206-225`（同父原地重排）、`.deps/locus/src/scene/scene_graph.mbt:386-408`（同父原地重排仅标 `DIRTY_ORDER`）及 `src/a11y/tree.mbt:815-835`（`reparent_node` 同父重排）。三树独立递归 `TreeSlotNode[Id]` + `box_a11y_slot` 透传解决无 `.a11y()` 中间盒与嵌套动态槽穿透，覆盖全部 13 类子元素入口含复合控件原地重定位；`ReconcileBatchScheduler` 零上游改动包裹每次 `KeyedReconciler` 补丁批，批末无条件 `sync_region_order()` 并先于 `with_deferred_focus_fallback` 退出执行 `focus.reorder_children`。另记非阻塞注意事项 `N-05`（清理 `TreeSlotNode` 父指针防 RC 环、委托 `Scheduler::epoch`）。
  3. **`B-03`（`R-02` & `D-01` 第 4 条）**：**闭合成立**。独立核实 `evidence/d1/exp_b03_external_headless_and_batch_dispose.log`、`scripts/gen-external-wrapper.mjs:877` 与 `scripts/check-docs.sh:214-245`：上游库 `.mbti` 直接暴露 `@reconcile.ReconcileError[K]` 时，未在 `moon.mod` 声明 `fluxionlab/headless` 的外部消费者在 `native`/`js`/`wasm-gc` 三后端均零警告通过 `moon check --deny-warn` 与 `moon test`，且不触碰 `check-docs.sh` `app_leaks` 检查；`R-02` 已以实测退休（`risks: 2/5`）。同时该实验亦顺带验证了 `N-01`（`rt.batch` 退出回调内自毁信号/效果后 `is_clean() == true`）。
- **四项评审条件核对**：
  1. **无未反驳阻塞问题**：**通过**（`B-01..B-03` 全部闭合，无新增阻塞问题；记注意事项 `N-05`，不阻塞）。
  2. **核心目标契约与编号要求确立方式**：**通过**（`C-01..C-03` 字段齐全、残余容忍 `0` 与 Task「价值判断」一致、`REQ-01..REQ-07` 全部映射并明确确立方式）。
  3. **真实切片运行、单位成本、估算与硬预算**：**通过**（已独立核对 `evidence/d0/*` 与 `evidence/d1/*` 原始输出，实测单位成本与 `C = 6` 假设明确，硬预算 `$0` 与估算分开）。
  4. **风险清单与竖切**：**通过**（立项期义务 `R-01`/`R-02` 已退休，剩余 `R-03..R-05` 消除方式与里程碑清晰，`M-01` 为端到端竖切片）。
