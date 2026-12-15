# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| N-01 | d0 | note | D-08 | LayoutEngine::caret_rect/selection_rects 返回 scene_text 局部坐标；scene_caret/selection_layer/ime_underline_layer 作为 scene_text 同级子节点挂载在 scene_root 下时，需叠加 scene_text 在 scene_root 内的局部原点偏移（或与 scene_text 原点对齐），确保带 padding 编辑框像素精确对齐。 | note | |
| N-02 | d0 | note | D-07 | 在 src/editor/ 公开 API 注释中明确 apply_external_text(text, expected_version) 约定外部响应式回写传入发起时的 base edit_version（使组合提交推进版本号后自动丢弃组合前暂存快照），并确保失焦/blur 场景按 desktop-architecture-overview.md#L119 妥善收口活跃组合态并隐藏闪烁光标。 | note | |
| N-03 | d0 | note | D-04 | 明确并单测 FocusTrap 激活期间 ShortcutScope::Global 的裁决语义（背景非陷阱子树节点快捷键严格拦截、陷阱内/Trap 作用域优先），同时确保 FocusListBinding 在子 OwnerScope::with_scope 内调用 RxList::on_change 或在 on_cleanup 显式释放 PatchSubscription，保障局部解绑后 @delta is_clean()。 | note | |
| OOS-01 | c6 | out-of-scope | .deps/locus PointerRouter | 只读上游 .deps/locus/src/input/router.mbt#L867-L883 为单指针无 buttons 位掩码捕获模型，对同 pointer_id 任一 PointerEventKind::Up 无条件释放 captured_node；若未来需支持单指针按住左键拖拽期间按放副键仍维持捕获的多键和弦拖拽，应在上游 fluxionlab/locus 增加 buttons/captured_button 或在 Q-05 原生宿主输入适配层按 W3C Pointer Events 仅于末键抬起时发射 PointerInput::up，不属 Q-03 范围。 | note | |


## d=0 首次立项评审结论（2026-12-15）

- **结论**：`通过`
- **四条件逐项核验**：
  1. **无未反驳阻塞问题**：逐条核验 `D-01..D-09` 及对应上游源码与接口（`.deps/delta/src/{core,list,patch}`、`.deps/layout/src/{engine,text/virtual_measurer,tree}`、`.deps/locus/src/{input,scene}`、`scripts/ci.sh`、`scripts/update-mbti.sh`、`src/app/moon.pkg`、`src/upstream_contract_test.mbt`），确认无返工检验四类阻塞项、无与 Task 明文约束或项目权威规则冲突、无未验证关键主张；记录 3 条非阻塞注意事项（`N-01..N-03`），不阻塞通过、不写入设计。
  2. **验收契约与编号要求完备**：全部 3 条核心目标各有 A 类验收契约（`C-1..C-3`），字段齐全，残余容忍均为 `0`（与 Task 价值判断一致），`R1..R8` 全部写明客观确立方式。
  3. **真实切片运行与估算分离**：独立复跑 `moon test`（`./src` 三后端 `8/8` 通过）并核对 Git 基线（`HEAD dbe1032`、`origin/main a70dbb5`、`.deps/{delta,layout,locus}` 零污染及 `evidence/d0/{upstream_slice,baseline_ci,boundary_check}.log`）；`C = 5` 引用 `docs/window-dpi-and-recovery/retro.md` 实测单位成本并标明假设，硬预算 `0 美元` 单独列明。
  4. **风险与首里程碑竖切**：`R-01` 已在立项期用实测切片退休，`R-02`（`M-02`）与 `R-03`（`M-03`）均有明确消除方式与分支；`M-01`（`src/focus/` 完整落地并过三后端全量单测与 `bash scripts/ci.sh`）为独立可验收竖切片。
- **状态头更新**：`status: 实现中`，`next-step: M-01.1：实现 src/focus/ 全部核心模块、更新 .mbti 并通过三后端全覆盖单测与 bash scripts/ci.sh`。

## cycle 6 运行期复评结论（2026-12-15）

- **结论**：`继续`（不需再设计，`reentries` 维持 `0`；修订 `DEF-10` / 不变量 2 验收口径以对齐只读上游 `PointerRouter` 契约，按实测将 `C` 由 `5` 修正为 `9`，保持 `M-02.2` 续用推进至 `cycle 7` 验收）。
- **历次预期、偏离与主 agent 问答核对**：
  1. **历次预期命中模式（`d=0`–`cycle 5`）**：
     - 门禁/边界类预期（0 越界、0 禁止导入、`bash scripts/ci.sh` 全绿、`.deps/*` 零污染）：`cycle 1..5` **5/5 全部命中**。
     - 推进类预期：三个实现步的首轮（`cycle 1` `M-01.1`、`cycle 3` `M-02.1`、`cycle 5` `M-02.2`）均因独立对抗审查检出深层状态机/异步竞态边界缺陷未命中，但在第 1 次续用（`cycle 2`、`cycle 4`）均 **3/3 全部命中**并一次收口。进度量稳步下降 `8 → 6 → 4 → 4 → 3 → 3`，`M-01`（`src/focus/`）已 `已完成`，`M-02.1` 已接受，`M-02.2` 既有 `22/22` 单测及 4K 闪烁微脏区、`R-02` 复合回归、`is_strictly_clean()` 均已通过。
     - 上一圈（`cycle 5` 验收写下给 `cycle 6` 的预期）核对：在 `M-02.2` 第 1 次续用执行中途因发现只读上游契约冲突而暂停提请复评，故 3 条预期**无法判断（执行中途暂停等待裁定）**，将在本复评修订口径后于 `cycle 7` 核对。
  2. **偏离与主 agent 问答核对**：
     - `M-02.2` 工作者误跑裸 `moon fmt` 污染 `.deps/{layout,locus}` 后即时请示，主 agent 恢复上游工作树并验证 `ALL_DEPS_CLEAN=1`，未构成新决定，干净克隆已验证零污染——目的满足。
     - 本次工作者发现 `DEF-10` 与只读上游 `.deps/locus` 冲突后，主 agent 严格遵守固定约束 3 与「对话边界」，未自行改判验收者结论，直接提请运行期复评——合规。
- **两个复评核心问题独立判断**：
  1. **当前完成条件是否仍能以有界的工作达成？** — **是（修正 `DEF-10` 上游冲突条款后）**：
     - 经直接核验只读上游 `.deps/locus/src/input/router.mbt#L10-L17,L843-L903` 及 `.deps/locus/src/input/router_test.mbt#L484,L576-L578`：
       - `PointerState` 仅维护单指针 `captured_node : @math.SceneNodeId?`，无 `captured_button` 与 `buttons` 位掩码；
       - `PointerRouter::dispatch` 处于活跃捕获（`Some(cap_id)`）时：`Move | Down | Wheel`（L847–L865）保留 `captured_node`；而任意 `PointerEventKind::Up`（L867–L883，不区分 `input.button`）在 `dispatch_bubbling` 返回后**无条件执行 `if state.captured_node == Some(cap_id) { state.captured_node = None; ... }`** 并立即执行 `reconcile_hover`。
       - 由于 `.deps/locus` 严格只读，对同一 `pointer_id` 派发 `MouseButton::Right` / `Middle` 的 `Up` 后，要求 `router.captured_node(pid) == Some(scene_root)` 在数学上不可达；原 `cycle 5` 不变量 2 将不可达的上游限制错当成了 `src/editor/` 实现要求。
     - **方案裁决（采纳方案 A，否决方案 B）**：
       - **否决方案 B**（非左键 `Up` 仅跳过选区改写但保留 `dragging_pointer = Some(pid)`）：会在上游清捕获后制造 `view.is_dragging() == true` 与 `router.captured_node(pid) == None` 的裂脑状态；若后续鼠标在编辑框外释放左键，因已失捕获收不到 `Up`，`is_dragging()` 将永久悬垂为 `true`。
       - **采纳方案 A（与只读上游捕获终态严格对齐）**：
         1. 左键拖拽（`pid`）期间，**同 `pid` 非左键 `Down`** 及 **异 `pointer_id`（`pid2 != pid`）任意按键 `Down`/`Up`** 均不干扰拖拽：`is_dragging() == true`、`router.captured_node(pid) == Some(scene_root)`、选区保持不变，后续左键 `Move`/`Up` 正常续拖；
         2. **同 `pid` 非左键 `Up`** 绝不得命中测试或改写选区/光标（完全消除 `DEF-10` 选区篡改问题），并同步清空 `dragging_pointer`（`release_active_capture()`），与上游 `router.captured_node(pid) == None` 终态严格一致，后续普通 `Move` 不得改写选区；
         3. 该修订未放宽任何核心目标、编号要求 `R6` 或零残余约束（`R6` 要求跨界拖拽捕获及松开/取消/卸载安全释放，从未要求突破单指针 `PointerRouter` 的无 `buttons` 契约）；单指针副键抬起仍保捕获的多键和弦拖拽记入账本 `OOS-01`。
     - `DEF-09`（`DEF-08` 复发：`异步竞态·src/editor/`）维持原结构性完成条件不变（工作者工作区已有针对 `state.mbt`、`view.mbt` 的修复草稿，边界清晰有界，待完稿并经 `cycle 7` 独立验收核验）。
  2. **按它继续推进是否仍是达成任务目标的合理投入？** — **是**：
     - 累计已用墙钟约 `1h45m`、付费 `0 美元`（硬预算完好）、0 越界改动，`M-01` 已完成、`M-02` 仅余 `DEF-09` 收尾与 `DEF-10`（方案 A）落地及 1 轮验收（预计 `4–6m` 工作者 + `4–5m` 验收者），随后仅剩 `M-03.1` 合并 `origin/main` 与三平台 CI 收口（1 圈 + 1 圈风险缓冲）。
- **设计、验收口径与状态头同步更新**：
  - 改写前已存快照：`docs/focus-and-text-editor/evidence/snapshots/review-c5/`。
  - 设计文档：补充 `D-08` 只读上游 `PointerRouter` 单指针捕获终态语义；更新第 6 节 `M-02` 实测圈数记录；更新第 7 节 `C: 5 → 9`（保留旧值 `C = 5` 与修正依据）。
  - 验收记录：同步修订 `DEF-10` 卡片、不变量 2（保留 `cycle 5` 旧口径与修订理由）、不变量 3（证据目录对齐至 `evidence/cycle-7/` 并清理复评前失效草稿）与 `cycle 7` 三条可二元判定预期。
  - 状态头更新：`cycle: 6/9`，`next-step` 指向 `M-02.2` 按修订口径闭合 `DEF-09` 与 `DEF-10`（方案 A）。
