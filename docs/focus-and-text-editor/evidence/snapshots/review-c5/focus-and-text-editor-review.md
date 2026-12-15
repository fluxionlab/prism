# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| N-01 | d0 | note | D-08 | LayoutEngine::caret_rect/selection_rects 返回 scene_text 局部坐标；scene_caret/selection_layer/ime_underline_layer 作为 scene_text 同级子节点挂载在 scene_root 下时，需叠加 scene_text 在 scene_root 内的局部原点偏移（或与 scene_text 原点对齐），确保带 padding 编辑框像素精确对齐。 | note | |
| N-02 | d0 | note | D-07 | 在 src/editor/ 公开 API 注释中明确 apply_external_text(text, expected_version) 约定外部响应式回写传入发起时的 base edit_version（使组合提交推进版本号后自动丢弃组合前暂存快照），并确保失焦/blur 场景按 desktop-architecture-overview.md#L119 妥善收口活跃组合态并隐藏闪烁光标。 | note | |
| N-03 | d0 | note | D-04 | 明确并单测 FocusTrap 激活期间 ShortcutScope::Global 的裁决语义（背景非陷阱子树节点快捷键严格拦截、陷阱内/Trap 作用域优先），同时确保 FocusListBinding 在子 OwnerScope::with_scope 内调用 RxList::on_change 或在 on_cleanup 显式释放 PatchSubscription，保障局部解绑后 @delta is_clean()。 | note | |


## d=0 首次立项评审结论（2026-12-15）

- **结论**：`通过`
- **四条件逐项核验**：
  1. **无未反驳阻塞问题**：逐条核验 `D-01..D-09` 及对应上游源码与接口（`.deps/delta/src/{core,list,patch}`、`.deps/layout/src/{engine,text/virtual_measurer,tree}`、`.deps/locus/src/{input,scene}`、`scripts/ci.sh`、`scripts/update-mbti.sh`、`src/app/moon.pkg`、`src/upstream_contract_test.mbt`），确认无返工检验四类阻塞项、无与 Task 明文约束或项目权威规则冲突、无未验证关键主张；记录 3 条非阻塞注意事项（`N-01..N-03`），不阻塞通过、不写入设计。
  2. **验收契约与编号要求完备**：全部 3 条核心目标各有 A 类验收契约（`C-1..C-3`），字段齐全，残余容忍均为 `0`（与 Task 价值判断一致），`R1..R8` 全部写明客观确立方式。
  3. **真实切片运行与估算分离**：独立复跑 `moon test`（`./src` 三后端 `8/8` 通过）并核对 Git 基线（`HEAD dbe1032`、`origin/main a70dbb5`、`.deps/{delta,layout,locus}` 零污染及 `evidence/d0/{upstream_slice,baseline_ci,boundary_check}.log`）；`C = 5` 引用 `docs/window-dpi-and-recovery/retro.md` 实测单位成本并标明假设，硬预算 `0 美元` 单独列明。
  4. **风险与首里程碑竖切**：`R-01` 已在立项期用实测切片退休，`R-02`（`M-02`）与 `R-03`（`M-03`）均有明确消除方式与分支；`M-01`（`src/focus/` 完整落地并过三后端全量单测与 `bash scripts/ci.sh`）为独立可验收竖切片。
- **状态头更新**：`status: 实现中`，`next-step: M-01.1：实现 src/focus/ 全部核心模块、更新 .mbti 并通过三后端全覆盖单测与 bash scripts/ci.sh`。
