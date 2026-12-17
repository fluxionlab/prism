```text
status: 已完成
design-round: 0/3
cycle: 5/5
current-milestone: M-04
milestones: 4/4
risks: 5/5
progress: remaining_work_units(down): 5, 4, 3, 2, 1, 0
reentries: 0
next-step: 已完成（全部 4/4 里程碑、5/5 风险与 C-01/C-02/C-03 验收契约已在 origin/main 干净克隆全量复验通过）
```

# Prism Wave 2 L2 跨层统一与作用域回调收口 — 设计文档

## 1. 背景与基线

- **任务基线 Git revision**：`bc1a5b8f5920ced89b20bde0d75e589ae7967c50`（隔离 worktree `/Users/draco/Work/fluxionlab/prism/prism-wave2-l2-and-scoped-unification`，分支 `prism-wave2-l2-and-scoped-unification`，切自 `main`，工作树干净）。
- **工具链实测版本**：`moon 0.1.20261207 (454d7df 2026-12-07)`、`moonc v1.0.0-rc2+ca74ebe6d (2026-12-04)`、`moonrun 0.1.20261207`、`node v26.13.0`。
- **四个本地只读上游实测提交**（与 Wave 1 权威 SHA 100% 匹配）：
  - `fluxionlab/delta`：`7a803b7c2da4c4f4e5f927fd14d47aaf78712b8e`（`/Users/draco/Work/fluxionlab/delta`，导出 `@delta.ScopedAction`、`@delta.ScopedCallback[A, R]`、`@delta.ScopedCell[T]`）。
  - `fluxionlab/layout`：`4639a577273d97fd9635fa73a875f631819d268f`（`/Users/draco/Work/fluxionlab/layout/main`，导出 `@layout.ShapedTextId::{from_pool_index, to_pool_index, is_locus_compatible}`）。
  - `fluxionlab/locus`：`51ecabf64e1aa16a222e028e22092f531191ebab`（`/Users/draco/Work/fluxionlab/locus/main`，导出 `@locus.WireEncoder::encode_view(Self, DisplayFrame) -> ArrayView[Byte]` 与 `@locus.decode_frame_view(BytesView) -> Result[DisplayFrame, WireError]`）。
  - `fluxionlab/headless`：`c0b970aba56d39059986fb3fc1bf9ca65e6ab001`（`/Users/draco/Work/fluxionlab/headless/main`，导出 `@headless.FenwickHeights`、`@headless.TreeKeyProjection[T, K]`、`@headless.compute_overlay_layout`、`@headless.compute_anchor_scroll_adjustment` 与完整 UAX #29 / UTF-16 分词门面）。
- **立项前基线切片运行证据**（`docs/prism-wave2-l2-and-scoped-unification/evidence/d0/baseline-slice.log`）：
  - `bash scripts/check-docs.sh`：`DOCS_CHECK_PASS docs=4 links=73 scanned_files=154 root_pub=1 app_leaks=0`（墙钟 0s）。
  - `bash scripts/check-rc-cleanup.sh --self-test`：`RC_CLEANUP_SELF_TEST_PASS cases=17 negative_rejected=14 positive_passed=3 temp_cleaned=1`（墙钟 0s）。
  - `bash scripts/check-rc-cleanup.sh`：`RC_CLEANUP_PASS files=39 audited_structs=25 closure_enums=2 violations=0 unknown=0`（墙钟 1s）。
  - `moon test --target native ./src/seam ./src/wire ./src/virtual ./src/widgets ./src/editor`：`Total tests: 123, passed: 123, failed: 0`（墙钟 3s）。
  - 5 个核心受影响包与门禁合计基线切片耗时 4s，零失败。

## 2. 目标与完成定义

### 目标对应表

| 需求 | 对应核心目标 | 确立方式 |
|---|---|---|
| 核心目标 1 | 四上游固定与全链路去重统一 | 契约 C-01（源码去重核对 + 跨仓/零拷贝单测 + `check-rc-cleanup.sh` 自测与全仓审计 + `scripts/ci.sh`） |
| 核心目标 2 | 公开接口、外部多包打包与双端原生宿主 100% 兼容零退化 | 契约 C-02（`scripts/ci.sh` + `scripts/check-docs.sh` + `scripts/test-external-app.sh` + `scripts/verify-clean-clone.sh` + 四上游零污染校验） |
| 核心目标 3 | 三平台 GitHub Actions CI 全绿并合入 `main` | 契约 C-03（GitHub Actions `ubuntu-latest`/`macos-latest`/`windows-latest` 全绿 + `gh pr merge --merge` + `origin/main` 干净克隆复验） |
| R-01 | 核心目标 1、2 | `moon.mod`、`moon.work`、`ci.yml`、`ensure-deps.sh`、`ci.sh`、`verify-clean-clone.sh`、`gen-external-wrapper.mjs`、`build-macos-app.sh`、`build-windows-app.sh` 全部接入并固定四上游，经 M-01 `ci.sh` 与 `test-external-app.sh` 验证 |
| R-02 | 核心目标 1、2 | `src/virtual/fenwick.mbt` 与 `src/virtual/virtual_tree.mbt` 删除重复实现并委托 `@headless.FenwickHeights` / `@headless.TreeKeyProjection`，经 M-02 三后端单测与 10 万行压测验证 |
| R-03 | 核心目标 1、2 | `src/widgets/overlay.mbt` 删除手写求解器并委托 `@headless.compute_overlay_layout`，`src/widgets/overlay_test.mbt` 一字不改 100% 通过 |
| R-04 | 核心目标 1、2 | `src/editor/utf16.mbt` 删除 ~800 行重复 UAX #29/分词代码并委托 `@headless`，`src/editor/` 全部测试 100% 通过 |
| R-05 | 核心目标 1、2 | `src/seam/seam.mbt` 用 `to_pool_index()`、`src/wire/codec.mbt` 与 `src/app/session.mbt` 接通零拷贝视图编码/解码通道、`src/upstream_contract_test.mbt` 补充跨仓断言 |
| R-06 | 核心目标 1、2 | `scripts/check-rc-cleanup.sh` 识别 `@delta.Scoped*` 与 `.clear()` 并补充 `--self-test` 正负用例，代表性作用域回调改用 `@delta.Scoped*`，全仓 0 违规 0 未知 + 200/250 轮长稳归零 |
| R-07 | 核心目标 2 | `bash scripts/update-mbti.sh` 同步 `.mbti`，更新 `docs/desktop-architecture-overview.md` 与 `docs/agent-project-profile.md`，`bash scripts/check-docs.sh` 零错误 |
| R-08 | 核心目标 3 | 合并最新 `origin/main`，推送 PR、三平台 CI 全绿后 `--merge` 合入 `main`，验收者在 `origin/main` 干净克隆复验 |

### 完成定义

全部 3 份验收契约（C-01、C-02、C-03）通过，全部 5 条风险（R-01..R-05）退休，全部 4 个里程碑（M-01..M-04）状态为 `已完成`。

## 3. 决定登记

- **D-01（四上游接入与外部传递依赖解析方案）**：在 `moon.mod` 新增 `"fluxionlab/headless@0.1.0"`、`moon.work` 新增 `".deps/headless"`、`ci.yml` 固定 4 个 Wave 1 SHA，`scripts/ensure-deps.sh` 新增 `link_dep "headless" "${HEADLESS_DIR:-}"`，`scripts/ci.sh` 与 `scripts/verify-clean-clone.sh` 覆盖 `headless` 解析与工作树零污染校验。外部多包打包链（`scripts/gen-external-wrapper.mjs`、`scripts/build-macos-app.sh`、`scripts/build-windows-app.sh`）支持可选 `--headless-dir <dir>`（默认 `<prism-root>/.deps/headless` 或 `HEADLESS_DIR`），并将 `headlessDir` 自动写入临时 `moon.work` `members`，使外部 `acme/ext_consumer` 无需在自身 `moon.mod` 中声明 `fluxionlab/headless` 即可零配置解析传递依赖。
  - 理由：保持外部消费者零配置体验，与 `delta`/`layout`/`locus` 现有解析机制完全对称。
  - 证据：`scripts/gen-external-wrapper.mjs:352-378,608-633`、`scripts/test-external-app.sh:258-274`。
  - 被否替代方案：要求所有外部消费者在自己的 `moon.mod` 手动声明 `fluxionlab/headless`（破坏向后兼容与零配置契约）。
  - 返工后果：若 `gen-external-wrapper.mjs` 漏写 `headlessDir`，`scripts/test-external-app.sh` 立即编译失败。

- **D-02（`@locus` 零拷贝视图编解码双入口设计）**：已核实上游 `locus` `51ecabf` 精确签名：`@locus.WireEncoder::encode_view(Self, DisplayFrame) -> ArrayView[Byte]`，`@locus.decode_frame_view(BytesView) -> Result[DisplayFrame, WireError]`。因此在 `src/wire/codec.mbt` 中抽取单一内部校验与头写入辅助（校验 `frame_seq`、`flags`、`display_len`、`scene_acquired_ids`、`scene_retired_ids` 并写入 40 字节帧头与 4 字节奇偶零填充），对外同时提供：
  1. `pub fn encode_frame_commit_view(..., display_frame_view~ : BytesView) -> Result[Bytes, ProtocolError]`（按 Task 规定签名，`encode_frame_commit(commit)` 直接委托调用它）；
  2. `pub fn encode_frame_commit_byte_view(..., display_frame_view~ : ArrayView[Byte]) -> Result[Bytes, ProtocolError]`（直接从 `ArrayView[Byte]` 逐字节写入预分配容量 `Buffer(capacity=total_bytes)`，零临时 `Bytes` 堆分配与二次拷贝）。
  `AppSession::render_frame_wire`（含已销毁快速路径与常规路径）及 `AppSession::dispose` 统一改用 `self.wire_encoder.encode_view(...)` + `@wire.encode_frame_commit_byte_view(...)`；`decode_frame_commit` 先经 `@locus.decode_frame_view(bytes[display_offset:display_offset + display_len])` 零拷贝完成校验与解码，校验及 flags 交叉核对全部通过后再切出 `display_frame_bytes` 保持 `DecodedFrameCommit` 公开字段兼容。
  - 理由：上游 `WireEncoder::encode_view` 返回 `ArrayView[Byte]` 而非 `BytesView`，双入口设计既 100% 满足 Task 指定的 `encode_frame_commit_view(... : BytesView)` 公开签名，又真正消除了每帧 `WireEncoder::encode` 到 `FrameCommit` 封套间的临时 `Bytes` 堆分配。
  - 证据：`/Users/draco/Work/fluxionlab/locus/main/src/display_list/pkg.generated.mbti:30,134-135`、`src/wire/codec.mbt:1612-1807`、`src/app/session.mbt:648,781,1316`。
  - 被否替代方案：在 `AppSession` 把 `ArrayView[Byte]` 先 `Bytes::from_array(...)` 再传给 `BytesView`（会保留一次整帧临时堆分配与二次拷贝，违背零拷贝目标）。
  - 返工后果：若仅实现 `BytesView` 入口而在 `session.mbt` 转成 `Bytes`，会造成多余分配与验收返工。

- **D-03（`src/virtual/` 委托 `@headless.FenwickHeights` 与 `@headless.TreeKeyProjection` 策略）**：
  - `src/virtual/fenwick.mbt`：`@virtual.FenwickHeights` 包装单个内部字段 `inner : @headless.FenwickHeights`，删除手写 `bit` / `heights` / `max_power_of_two` / `upper_bound_le` / `lower_bound_lt` / `validate_reorder_info` 重复实现，全部方法一对一委托给 `@headless.FenwickHeights`（`from_heights -> from_sizes`、`height_at -> size_at`、`update -> set_size`、`total_height -> total_size`、`find_index_at_offset -> index_at_offset` 等），`sanitize_height` 委托 `@headless.sanitize_size`，`validate_reorder_info` 委托 `@headless.validate_reorder_info`；`VirtualList` 锚点滚动计算委托 `@headless.compute_anchor_scroll_adjustment`（若发现边界差异先用测试核对）。
  - `src/virtual/virtual_tree.mbt`：以 `@headless.TreeKeyProjection[T, K]` 作为权威树节点存储与扁平可见流生成器，将 `proj.target() : @delta.RxList[K]` 直接交给内部 `VirtualList`，彻底删除手写 `TreeNode` 表、`parse_tree_inputs` 与扁平可见区间 `Splice` 索引计算。包装层保留：① 迭代式（显式栈，非递归）将 `@virtual.TreeNodeInput[T, K]` 转换为 `@headless.TreeNodeInput[T, K]`；② 轻量 `root_keys : Array[K]` 镜像以维持 `O(R)` `root_keys()` 查询（因为 `@headless.TreeKeyProjection` 未公开 `root_keys()`）；③ `is_expanded(k)` / `has_children(k)` / `child_keys(k)` 先以 `proj.contains_key(k)` 区分 `Some(...)` 与 `None`；④ 精确映射 `ReconcileError` -> `VirtualTreeError` 并维持 `VirtualTreeStats`（复用 `proj.stats()` 映射 `expand_ops` / `collapse_ops` / `rejected_ops` 等）；⑤ 原样保留 `tree_pinned_keys` 共享集合并与 `inner_list.set_external_pinned_keys(Some(tree_pinned_keys))` 绑定，严禁回退固定行语义。
  - 理由：最大限度消除重复实现与维护漂移，同时 100% 维持 `VirtualTree` 公开接口与 100k 行零每节点 `OwnerScope` 性能特性。
  - 证据：`/Users/draco/Work/fluxionlab/headless/main/src/fenwick/pkg.generated.mbti`、`/Users/draco/Work/fluxionlab/headless/main/src/reconcile/pkg.generated.mbti:95-136`、`src/virtual/virtual_tree.mbt:304-307,468-479,1559-1560`。
  - 被否替代方案：重写 `VirtualTree` 公开返回类型以对齐 `TreeKeyProjection`（破坏公开 API 向后兼容）。
  - 返工后果：若漏维护 `root_keys` 或未区分 `contains_key(k)`，会直接导致 `virtual_tree_test.mbt` 大量失败。

- **D-04（`src/widgets/overlay.mbt` 委托 `@headless.compute_overlay_layout` 边界适配）**：删除 `compute_overlay_placement_coords` 与 `overflow_1d`，在薄适配器中：① 净化 `viewport` 后，以 `vp_x` / `vp_y` 为 fallback 净化非有限锚点坐标 `raw_ax` / `raw_ay`，以 `@headless.sanitize_non_negative` 钳制负 `offset` 和 `padding`；② 按 `if vp_len >= out_len + 2.0 * clean_pad { clean_pad } else if vp_len >= out_len { (vp_len - out_len) * 0.5 } else { 0.0 }` 计算 `eff_pad_x` / `eff_pad_y` 构造 `@headless.OverlayEdges::symmetric(horizontal=eff_pad_x, vertical=eff_pad_y)`；③ 调用 `@headless.compute_overlay_layout(..., main_axis_fit=@headless.MainAxisFitPolicy::Shift, flip=@headless.FlipAxisPolicy::Both)`；④ 将结果映射回 `@widgets.OverlayPlacementResult` 并按既有语义确保 `clamped_x = res.clamped_x || out_w != raw_w`、`clamped_y = res.clamped_y || out_h != raw_h`。
  - 理由：既完全消除重复几何求解逻辑，又保证 `src/widgets/overlay_test.mbt` 一字不改 100% 通过。
  - 证据：`/Users/draco/Work/fluxionlab/headless/main/src/overlay/layout.mbt:44-76,209-260`、`src/widgets/overlay.mbt:150-332`。
  - 被否替代方案：直接传入未收敛的 `OverlayEdges::all(clean_pad)`（超大浮层 `1200x900` 在 `800x600` 视口、`padding=8` 下会被挤缩为 `784x584`，违反既有单测）。
  - 返工后果：`src/widgets/overlay_test.mbt` 失败。

- **D-05（`src/editor/utf16.mbt` 委托 `@headless` UAX #29 与分词引擎的边界适配）**：删除近 800 行重复 `GcbClass` / 扩展象形文字表 / 字素簇扫描与分词分类器，全面委托 `@headless` 根门面。两个已核实的精确边界适配：
  1. `prev_cluster_boundary(text, offset)` 与 `prev_word_boundary(text, offset)` 先调用 `@headless.snap_grapheme_down(text, offset)` 再调用 `@headless.prev_grapheme_offset` / `@headless.prev_word_offset`，保持落于代理对或 ZWJ 簇内部时向前回退至前一簇/词首的既有契约；
  2. 已核实 `@headless/utf16/word.mbt` 中 `is_hard_newline_unit` 将孤立 `\r` 视为硬换行，而 `src/editor/utf16.mbt` 原仅将 `\n` 与 `\r\n` 视为硬换行（孤立 `\r` 视作行内字符）。在 M-02-S2 中以现有 `src/editor/` 全部单测为权威回归门禁：优先直接委托 `@headless.line_start_offset` / `@headless.line_end_offset` / `line_range_at`；若任何既有孤立 `\r` 单测期望孤立 `\r` 不分行，则在 `src/editor/utf16.mbt` 的 10 行薄包装中显式保持该行界约定（零复制 UAX #29 字素簇表），确保 `src/editor/` 全部测试 100% 绿灯。
  - 理由：彻底删除 ~800 行复杂字素簇/分词实现，同时对已核实的 `\r` 差异预先定好清晰边界处理。
  - 证据：`/Users/draco/Work/fluxionlab/headless/main/src/utf16/word.mbt:12-14,79-105`、`src/editor/utf16.mbt:584-618,735-878`。
  - 被否替代方案：修改既有 `editor_test.mbt` 以迁就不同 `\r` 行为（违背 100% 向后兼容约束）。
  - 返工后果：若忽略代理对内部回退或孤立 `\r` 边界，会导致 `src/editor/` 测试失败。

- **D-06（`@delta.Scoped*` 落地与 `scripts/check-rc-cleanup.sh` 静态审计升级方案）**：
  - 在 `scripts/check-rc-cleanup.sh` 中新增 `isDeltaScopedType(rawType)` 识别 `@delta.ScopedCell[...]`、`@delta.ScopedCallback[...]`、`@delta.ScopedAction`（及 `@core.Scoped*`），使其既被纳入闭合审计（即使 `ScopedAction` / `ScopedCallback` 类型文本中不含 `->`），又按所属结构体生命周期精准判别：
    - 对 `scope-owned` 结构体（含 `OwnerScope` 字段）：`@delta.Scoped*` 字段若在每个直接构造路径中通过 `Scoped*::new(...)` / `Scoped*::empty(...)` 绑定作用域（或经 `.clear()` 清理），即判定为原生安全清理（无需手工 `scope.on_cleanup(() => r.val = None)`）；若在构造路径中仅接收外部裸 `Scoped*` 参数且既无构造绑定也无清理则按缺失/未证明报违规。
    - 对 `subsystem-dispose` 结构体（不含 `OwnerScope` 字段）：`isFieldClearedInCode` 为 `@delta.Scoped*` 字段识别 `.clear()` 调用（如 `self.cb.clear()` / `self.core.cb.clear()`），若 `dispose` 未调用 `.clear()` 则严格报违规！
    - 裸 `Ref[(...) -> ...]`、`mut (...) -> ...` 及集合容器原有检测规则 100% 保持零削弱；补充 `--self-test` 正向用例（`scope-owned` 使用 `ScopedAction`/`ScopedCallback`/`ScopedCell` 通过、`subsystem-dispose` 调用 `.clear()` 通过）与负向用例（`subsystem-dispose` 使用 `ScopedAction` 漏调 `.clear()` 被拒、`scope-owned` 混用 `ScopedAction` 与未清理裸 `Ref` 被拒）。
  - 在生产代码中将代表性作用域回调槽位迁移为 `@delta.Scoped*`：`src/app/blueprint.mbt` 中 `TextBuilder`（`content_fn` -> `@delta.ScopedCell[() -> String]` 或 `@delta.ScopedCallback[Unit, String]`）与 `ButtonBuilder`（`label_fn`、`disabled_fn`、`normal_color_fn`、`click_handler` -> `@delta.ScopedAction` / `@delta.ScopedCell`），以及 `src/widgets/` 中代表性控件（如 `SplitPane::on_change`、`ScrollView::{on_scroll, on_cursor_change}`、`OverlayLayer::on_track_text_node`），消除冗余手工 `Ref[(...) -> ...?]` + `on_cleanup` 样板。
  - 理由：用 L0 原生 `Scoped*` 容器消除手工清闭包样板，同时保证静态审计门禁既识别新容器又对漏清理零盲区。
  - 证据：`/Users/draco/Work/fluxionlab/delta/src/core/pkg.generated.mbti:167-195`、`scripts/check-rc-cleanup.sh:932-955,1475-1676`、`docs/prism-wave2-l2-and-scoped-unification/evidence/d0/baseline-slice.log`。
  - 被否替代方案：把 `Scoped*` 字段直接从审计器中忽略（会制造非作用域结构体持有 `ScopedAction` 却未 `.clear()` 时的审计盲区）。
  - 返工后果：若 `check-rc-cleanup.sh` 未识别 `ScopedAction` 或出现误报/漏报，将导致 `ci.sh` 失败或审计判别力下降。

- **D-07（文档同步与零私有路径约束）**：在 M-03 完成所有代码与脚本落地后，运行 `bash scripts/update-mbti.sh` 同步 `.mbti`，按最新真实导出符号数、四上游固定 SHA、分层复用表与测试套件计数同步更新 `docs/desktop-architecture-overview.md` 与 `docs/agent-project-profile.md`，确保 `bash scripts/check-docs.sh` 零错误、零私有路径。
  - 理由：保持项目画像、架构指南与真实代码/CI 状态严格一致。
  - 证据：`scripts/check-docs.sh:133-274`、`docs/desktop-architecture-overview.md:19,37-40`。
  - 被否替代方案：提前手写猜测的测试数字（容易与实际实测数字漂移）。
  - 返工后果：`scripts/check-docs.sh` 或评审不通过。

## 4. 风险清单

| 编号 | 不确定的量 / 风险 | 依赖它的决定 | 状态 | 消除方式 / 里程碑与分支 |
|---|---|---|---|---|
| R-01 | `@locus.WireEncoder::encode_view` 实际返回类型是否与 Task 所述 `BytesView` 一致 | D-02 | **已退休** | 立项期已核实 `locus/main/src/display_list/pkg.generated.mbti:135` 返回 `ArrayView[Byte]`，`decode_frame_view` 接受 `BytesView`；据此在 D-02 定型双入口零拷贝方案。 |
| R-02 | `@headless.TreeKeyProjection` 是否公开 `root_keys()` 与 `Option` 风格查询 | D-03 | **已退休** | 立项期已核实 `headless/main/src/reconcile/pkg.generated.mbti:95-136` 未暴露 `root_keys()` 且 `is_expanded`/`has_children` 返回 `Bool`、`children_of` 返回 `Array[K]`；据此在 D-03 定型轻量 `root_keys` 镜像与 `contains_key` 区分策略。 |
| R-03 | 外部多包消费项目 `acme/ext_consumer` 不显式声明 `fluxionlab/headless` 时，仅通过 `gen-external-wrapper.mjs` 将 `headlessDir` 写入 `moon.work` 能否在三平台正确解析传递依赖 | D-01 | **已退休** | Cycle 1（M-01 验收）在干净克隆运行 `bash scripts/ci.sh` 与 `bash scripts/test-external-app.sh` 实测通过（`EXTERNAL_APP_INTEGRATION_PASS`，48/48 导出、`moonbit_init=1`、C11 + macOS `.app` 真窗 0 泄漏），`--headless-dir` 正负探针通过；三平台远端矩阵由 `R-05` 承接。 |
| R-04 | `@headless` 的 `line_start_offset`/`line_end_offset` 对孤立 `\r` 的处理与 `src/editor/` 既有单测是否存在行为差异，以及 `VirtualTree` 迁移至 `TreeKeyProjection` 后 `tree_pinned_keys` / `VirtualTreeStats` / 100k 行性能是否完全对齐 | D-03、D-05 | **已退休** | Cycle 2–3（M-02 验收）在干净克隆实测退休：`VirtualTree` 完整保持 `tree_pinned_keys`/`VirtualTreeStats`/100k 行树测试全绿，`src/editor/utf16.mbt` 直接委托 `@headless` 并在 `is_hard_newline_at` 统一 `\r\n`/`\n`/孤立 `\r` 后既有 `src/editor/` 测试与新增 `Wave 2 R-04` 边界回归在三后端 100% 通过。 |
| R-05 | Windows MSVC（`windows-latest`）与 Linux（`ubuntu-latest`）GitHub Actions 环境在接入四上游（含 `headless` 检出与 `build-windows-app.sh --headless-dir`）及升级 `check-rc-cleanup.sh` 后是否存在平台差异（如路径转换、符号审计或长稳压测） | D-01、D-06 | **已退休** | Cycle 5（M-04 验收）在 PR #14 GitHub Actions Run `50126340322`（`ubuntu-latest` job `154570753370`、`macos-latest` job `154570814584`、`windows-latest` job `154570750904`）3/3 全绿通过，合入 `origin/main`（`545a1a9`）后 push run `50130501788` 中 `ubuntu-latest` 与 `windows-latest` 再次直接通过，且 `origin/main` 独立干净克隆全量复验全绿；实证三平台 `headless` 检出、`build-windows-app.sh --headless-dir`、`check-rc-cleanup.sh`（23/23 自检 + 0 违规 0 未知）与 200/250 轮长稳均零平台差异。 |

## 5. 验收契约

### 契约 C-01（对应核心目标 1：四上游固定、算法去重、零拷贝升级与 `Scoped*` RC 收口）

- **类型**：A 类（已有外部判定器）
- **适用条件与范围**：本工作树内 `moon.mod`、`moon.work`、`.github/workflows/ci.yml`、`scripts/`、`src/{seam,wire,virtual,widgets,editor,app}/` 与 `src/upstream_contract_test.mbt`。
- **人口权威来源**：仓库内全部 11 个 MoonBit 包（`find ./src -name "moon.pkg"`）、全部非测试 `.mbt` 源码（由 `scripts/check-rc-cleanup.sh` 自动枚举）及去重目标文件（`src/virtual/fenwick.mbt`、`src/virtual/virtual_tree.mbt`、`src/widgets/overlay.mbt`、`src/editor/utf16.mbt`、`src/seam/seam.mbt`、`src/wire/codec.mbt`、`src/app/session.mbt`）。
- **信任基**：MoonBit 1.0 工具链（`moonc v1.0.0-rc2+ca74ebe6d`）、Node.js v26、`scripts/ci.sh` 与 `scripts/check-rc-cleanup.sh --self-test` 既有测试框架。
- **未知即失败**：`scripts/check-rc-cleanup.sh` 任何 `unknown > 0` 或 `violations > 0` 即失败；`moon check --deny-warn` 任何警告即失败；目标文件若仍保留旧手写重复实现（如 `GcbClass`、`overflow_1d`、`MAX_SHAPED_TEXT_ID`、手写 `bit : Array[Double]`、手写 `parse_tree_inputs`）即失败。
- **残余容忍**：0 失败、0 警告、0 违规、0 未知（与 Task「价值判断」一致）。
- **资格化方式**：
  1. `bash scripts/check-rc-cleanup.sh --self-test` 必须拒绝全部负向夹具（含新增 `Scoped*` 漏清理负例）并放行全部正向夹具；
  2. `bash scripts/check-rc-cleanup.sh` 全仓 0 违规 0 未知；
  3. 结构化去重验证命令（`grep` 确认旧重复符号已移除且 `@headless` / `to_pool_index` / `encode_view` / `decode_frame_view` / `@delta.Scoped` 已接入）；
  4. 新增跨仓契约测试（`src/upstream_contract_test.mbt`）与零拷贝编解码单测（`src/wire/`）在 `native`、`js`、`wasm-gc` 三后端全部通过。
- **立项切片实测运行**：见 `evidence/d0/baseline-slice.log`——`check-rc-cleanup.sh --self-test`（17/17 通过，0s）、`check-rc-cleanup.sh`（39 文件 / 25 结构体 / 0 违规 / 0 未知，1s）、5 个核心受影响包 `moon test --target native`（123/123 通过，3s）。实测单位成本：5 包共 123 项测试耗时 3s（中位每包 0.6s）。

### 契约 C-02（对应核心目标 2：公开接口、外部多包打包与双端原生宿主 100% 兼容零退化）

- **类型**：A 类（已有外部判定器）
- **适用条件与范围**：全部 11 个包公开 `.mbti`、同构三后端全量测试、C11 往返与 250 轮 RSS 压测、macOS 真窗 76 项与 200 轮长稳、仓库外多包 `acme/ext_consumer` 打包实跑、`verify-clean-clone.sh` 与文档一致性检查。
- **人口权威来源**：仓库全部 11 个包、`README.mbt.md`、4 份开发者文档、全部 `platforms/{shared,macos,windows}` 宿主测试与仓库外临时生成的 `acme/ext_consumer` 3 包工程。
- **信任基**：仓库既有 `scripts/ci.sh`、`scripts/check-docs.sh`、`scripts/test-external-app.sh`、`scripts/verify-clean-clone.sh` 及本机 macOS AppKit/CoreText/Metal/ImageIO 环境。
- **未知即失败**：任一门禁非零退出、`.mbti` 漂移、私有路径检出或任一只读上游 `.deps/{delta,layout,locus,headless}` `git status --porcelain` 非空即失败。
- **残余容忍**：0 失败、0 警告、0 泄漏、0 上游污染（与 Task「价值判断」一致）。
- **资格化方式**：依次执行：
  1. `bash scripts/ci.sh`（包含 `check-docs.sh`、`check-rc-cleanup.sh`、三后端检查测试、C11 ABI、macOS 宿主、外部应用与四上游零污染检查）；
  2. `bash scripts/check-docs.sh`；
  3. `bash scripts/test-external-app.sh`；
  4. `bash scripts/verify-clean-clone.sh`（在隔离干净克隆中全流程零手工修补复跑）。
- **立项切片实测运行**：见 `evidence/d0/baseline-slice.log`——`check-docs.sh` 扫描 154 文件 / 73 链接全部通过（0s），核心 5 包 123 项测试全绿（3s）；完整 `ci.sh` 与 `verify-clean-clone.sh` 在 M-01 首次全链路贯通后实测计时。

### 契约 C-03（对应核心目标 3：三平台 GitHub Actions CI 全绿并合入 `main`）

- **类型**：A 类（已有外部判定器）
- **适用条件与范围**：分支 `prism-wave2-l2-and-scoped-unification` 合并最新 `origin/main` 后提交 PR 至 `main`。
- **人口权威来源**：`.github/workflows/ci.yml` 定义的 `matrix.os: [ubuntu-latest, macos-latest, windows-latest]` 全部作业与合入后的 `origin/main` 干净克隆。
- **信任基**：GitHub Actions 三平台运行器与 `gh` CLI。
- **未知即失败**：检查列表为空、任一平台未全绿、PR 未合并或 `origin/main` 干净克隆任一门禁失败均判失败。
- **残余容忍**：3/3 平台全绿（0 失败）。
- **资格化方式**：
  1. `until [ "$(gh pr checks prism-wave2-l2-and-scoped-unification --json name --jq 'length' 2>/dev/null || echo 0)" -gt 0 ]; do sleep 3; done && gh pr checks prism-wave2-l2-and-scoped-unification --watch` 三平台全绿；
  2. `gh pr merge prism-wave2-l2-and-scoped-unification --merge`（不传 `--delete-branch`）；
  3. 验收者在 `origin/main` 的干净克隆上核验 `ensure-deps.sh`、`ci.sh`、`check-docs.sh`、`test-external-app.sh`、`verify-clean-clone.sh` 与四上游提交 SHA。
- **立项切片实测运行**：基线仓库已存在 `.github/workflows/ci.yml` 三平台矩阵（`ubuntu-latest`、`macos-latest`、`windows-latest`），历史 Phase 2/v3 CI 均在该工作流上全绿运行；本次 PR 实测将于 M-04 执行。

## 6. 圈计划

| 里程碑 | 状态 | 前置 | 覆盖要求 | 退休风险 | 进度量 | 预计圈数 |
|---|---|---|---|---|---|---|
| M-01 | 已完成 | 无 | R-01、R-05 | R-03 | `remaining_work_units(down)` (5 -> 4) | 1 |
| M-02 | 已完成 | M-01 | R-02、R-03、R-04 | R-04 | `remaining_work_units(down)` (4 -> 2) | 2 |
| M-03 | 已完成 | M-02 | R-06、R-07 | 无 | `remaining_work_units(down)` (2 -> 1) | 1 |
| M-04 | 已完成 | M-03 | R-08 | R-05 | `remaining_work_units(down)` (1 -> 0) | 1 |

### M-01（竖切片）：四上游固定接入 `headless`、构建/外部打包全链路贯通与 `seam`/`wire` 零拷贝升级
- **可观察结果**：四上游固定至 Wave 1 SHA，`fluxionlab/headless` 贯通本地构建、CI 配置、干净克隆与仓库外多包 `acme/ext_consumer` 打包链；`src/seam/seam.mbt` 使用 `ShapedTextId::to_pool_index()`；`src/wire/codec.mbt` 与 `src/app/session.mbt` 接通 `@locus` 零拷贝视图编解码通道；`src/upstream_contract_test.mbt` 与 `src/wire/` 新增跨仓与零拷贝测试全绿。
- **验收命令**：`bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`bash scripts/test-external-app.sh`、四上游 `.deps/{delta,layout,locus,headless}` `git status --porcelain` 空校验。
- **量反映不了的完成条件**：`MAX_SHAPED_TEXT_ID` 已从 `src/seam/seam.mbt` 移除；`AppSession::render_frame_wire` 与 `dispose` 无 `wire_encoder.encode(` 调用且使用 `encode_view`；`decode_frame_commit` 使用 `@locus.decode_frame_view`；`gen-external-wrapper.mjs` / `build-macos-app.sh` / `build-windows-app.sh` 均支持 `--headless-dir`。
- **初始步划分**：
  - **M-01-S1**：完成 R-01 全部 9 处配置/脚本更新 + R-05 `seam.mbt` / `wire/codec.mbt` / `app/session.mbt` 零拷贝升级与单测 + `upstream_contract_test.mbt` 断言 + `update-mbti.sh`，运行 `ci.sh` 与 `test-external-app.sh`，提交检查点并标 `待审`。

### M-02：L2 `@headless` 核心算法全量去重（`virtual`、`widgets/overlay`、`editor/utf16`）
- **可观察结果**：`src/virtual/fenwick.mbt`、`src/virtual/virtual_tree.mbt`、`src/widgets/overlay.mbt`、`src/editor/utf16.mbt` 的重复算法实现真正删除并委托给 `@headless`，无死代码副本，既有公开接口与 `overlay_test.mbt` / `virtual` / `editor` 测试 100% 通过。
- **验收命令**：`bash scripts/ci.sh`、`bash scripts/check-docs.sh` + 源码去重结构核对（确认旧手写实现已删除）。
- **量反映不了的完成条件**：`VirtualTree` 迭代转换 `TreeNodeInput`、`root_keys()`、`VirtualTreeError`/`VirtualTreeStats`、`Option` 返回与 `tree_pinned_keys` 共享集合零回退；`src/widgets/overlay_test.mbt` 一字未改 100% 通过；`src/editor/utf16.mbt` 删除 ~800 行旧表与状态机并保持 `prev_cluster_boundary`/`prev_word_boundary` 及孤立 `\r` 语义。
- **初始步划分**：
  - **M-02-S1**：`src/virtual/moon.pkg` 引入 `@headless`，完成 `src/virtual/fenwick.mbt`、`src/virtual/virtual_list.mbt`（锚点滚动对齐）与 `src/virtual/virtual_tree.mbt`（委托 `@headless.TreeKeyProjection`）去重，运行 `update-mbti.sh` 与三后端 `virtual` / `widgets` / `app` 测试并提交检查点。
  - **M-02-S2**：`src/widgets/moon.pkg` 与 `src/editor/moon.pkg` 引入 `@headless`，完成 `src/widgets/overlay.mbt` 与 `src/editor/utf16.mbt` 去重，运行 `update-mbti.sh` 与全量 `bash scripts/ci.sh`，提交检查点并标 `待审`。

### M-03：`@delta.Scoped*` 落地、`scripts/check-rc-cleanup.sh` 升级与架构文档/画像同步
- **可观察结果**：`scripts/check-rc-cleanup.sh` 识别 `@delta.Scoped*` 与 `.clear()` 且 `--self-test` 新增正负用例全部通过；`src/app/blueprint.mbt` 与 `src/widgets/` 代表性作用域回调槽位采用 `@delta.Scoped*` 消除手工 `Ref` + `on_cleanup` 样板；`docs/desktop-architecture-overview.md` 与 `docs/agent-project-profile.md` 同步完成且无私有路径。
- **验收命令**：`bash scripts/check-rc-cleanup.sh --self-test`、`bash scripts/check-rc-cleanup.sh`、`bash scripts/check-docs.sh`、`bash scripts/ci.sh`、`bash scripts/test-external-app.sh`、`bash scripts/verify-clean-clone.sh`。
- **量反映不了的完成条件**：裸 `Ref`/可变闭包/未清理集合与非作用域 `Scoped*` 漏调 `.clear()` 均能被 `check-rc-cleanup.sh --self-test` 负例可靠拒绝；同构 200 轮与 C11 250 轮 / macOS 200 轮长稳归零。
- **初始步划分**：
  - **M-03-S1**：升级 `scripts/check-rc-cleanup.sh`（含 `--self-test`），迁移代表性作用域回调为 `@delta.Scoped*`，运行 `update-mbti.sh`，同步更新架构指南与项目画像，跑通全部本地门禁（含 `verify-clean-clone.sh`），提交检查点并标 `待审`。

### M-04：三平台 GitHub Actions CI 全绿并合入 `main`
- **可观察结果**：分支合并最新 `origin/main` 并通过本地全部门禁，推送 PR 后 GitHub Actions `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台全绿并执行 `gh pr merge --merge`（不传 `--delete-branch`），验收者在 `origin/main` 干净克隆上复验全绿。
- **验收命令**：`gh pr checks prism-wave2-l2-and-scoped-unification --watch`、PR `MERGED` 状态校验、验收者在 `origin/main` 干净克隆上运行 `ensure-deps.sh` + `ci.sh` + `check-docs.sh` + `test-external-app.sh` + `verify-clean-clone.sh`。
- **量反映不了的完成条件**：不传 `--delete-branch`；`git merge-base --is-ancestor prism-wave2-l2-and-scoped-unification origin/main` 退出 0；四只读上游零污染。
- **初始步划分**：
  - **M-04-S1**：执行合并 `origin/main`、本地全门禁复验、推送 PR、监视三平台 CI 全绿并合入 `main`，提交检查点并标 `待审`。

## 7. 估算与硬预算

- **预计总圈数 `C`**：`5` 圈（M-01: 1 圈；M-02: 2 圈；M-03: 1 圈；M-04: 1 圈）。
- **单位成本假设与实测依据**：立项基线切片实测（`evidence/d0/baseline-slice.log`）：`check-docs.sh` 0s、`check-rc-cleanup.sh` 1s、5 包 native 单测（123 项）3s。假设（无前任务实测终止总结值）：每步工作者墙钟 5–12 分钟（含编码、本地单测与完整门禁），每圈验收者墙钟 3–6 分钟（干净克隆 + 完整门禁，M-04 另含三平台 CI 等待 6–12 分钟），预计复评次数 0–1 次。
- **下一次核对点**：M-01-S1 验收完成后按首圈实测墙钟与 `ci.sh` / `test-external-app.sh` 耗时核对估算。
- **硬预算**：用户未设定费用或时间硬上限；唯一协议计数上限为首次立项修订次数 `design-round <= 3`（协议固定约束）。
