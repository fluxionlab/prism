# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| N-01 | d0 | note | D-02/D-05 | 经核查 .deps/layout/src/style/box_style.mbt:102，BoxStyle::default() 的 flex_shrink 默认为 1.0。VirtualList 的 content_layout（位于 viewport_layout 内）、SplitPane 的 pane_a/divider/pane_b 以及 VirtualTable 单元格均须显式设置 with_flex_shrink(0.0)（并按需配合 align_items = FlexStart），避免被父 flex 容器压缩导致 content_size 失真或分隔条变窄。 | note | |
| N-02 | d0 | note | D-05 | 经核查 .deps/locus/src/scene/kinematics.mbt:198-212 与 input/hit_testing.mbt:104-106，SceneGraph::world_self_transform 在脏图上实时求值而不清空脏区，PointerRouter::sync_hover 默认 HitTestOptions::default()（use_spatial_index=false）精确遍历全树。因此 ScrollView 在 Wheel/滑块拖拽内更新 set_scroll_offset 后切勿私自调用 scene.flush_frame()（以免提前清空挂起脏区导致宿主 render_frame 返回 noop 不重绘），直接调用 router.sync_hover(scene) 即可在脏图与已刷帧图两种路径下精确触发 Leave/Enter，将每帧唯一一次 render_frame 留给宿主。 | note | |
| N-03 | d0 | note | D-02/D-03 | 核心目标 1 要求逐帧断言存活塑形段落数受 window + overscan + pinned 常数上界约束：1,000 vs 100,000 行测试须逐帧按共享文本双账本顺序排空 layout.release_retired_shaped_texts(measurer) 与 scene.drain_retired_shaped_texts()，并同时断言 scene.diagnostics().active_shaped_texts 与 measurer 活跃段落数均 <= 上界；另 FenwickHeights::find_index_at_offset(y) 须妥善处理零高行（h == 0.0）与 y == 0.0 边界，VirtualList 应对 ReorderInfo 越界索引进行防御性校验。 | note | |
| N-04 | d0 | note | D-06 | 经核查 .deps/locus/src/input/hit_testing.mbt:297 与 router.mbt:772-775，VisualKind::Container 窄相命中恒为 false 且 hit == None 时不会触发 scene.root() 冒泡监听器。PassThroughBoxNone 模式除在底层有效 BoxVisual 命中冒泡路径上关闭浮层外，建议同时提供空白画布外部点击兜底关闭入口，并在测试中分别验证 DismissScrim 零绘制指令（ops == 0）零全屏脏区与 PassThroughBoxNone 点击底层透传同时关闭浮层。 | note | |
| N-05 | d0 | note | M-03.1 | M-03.1 轮询远端 PR 检查时须严格按任务特定说明使用 gh run list --commit "$HEAD_SHA" + gh run watch --exit-status 及 gh pr checks --json name --jq 'length'，切勿裸用 until gh pr checks ... 以防因退出码 8（pending）陷入死循环。 | note | |

## 立项评审结论（d=0）

- **结论**：**`通过`**（`status` 由 `立项中` 推进至 `实现中`，`next-step` 设为 `M-01.1`）
- **评审条件逐条核验**：
  1. **无未反驳的阻塞问题（满足）**：逐条核查 `D-01..D-06`、`R-01..R-03`、`C-1..C-3`、`M-01..M-03` 及仓库权威源码（`scripts/ci.sh`、`scripts/update-mbti.sh`、`src/wire/pkg.generated.mbti`、`src/upstream_contract_test.mbt`、`.deps/delta/src/{core,list,patch}/pkg.generated.mbti`、`.deps/layout/src/{pkg.generated.mbti,style/box_style.mbt,geom/pixel_grid.mbt,flex/absolute.mbt,flex/flex_test.mbt,tree/engine.mbt}`、`.deps/locus/src/{pkg.generated.mbti,scene/pkg.generated.mbti,scene/kinematics.mbt,input/pkg.generated.mbti,input/hit_testing.mbt,input/router.mbt,primitive/visual.mbt,display_list/builder.mbt}`）。检出 `0` 项阻塞问题，登记 `5` 条非阻塞实现注意事项（`N-01..N-05`），不阻塞通过。
  2. **核心目标契约齐全、残余容忍一致、编号要求确立方式完整（满足）**：核心目标 1、2、3 分别对应 A 类契约 `C-1`、`C-2`、`C-3`，字段（适用条件与结束依据、人口权威来源、信任基、未知即失败、残余容忍 `0`、资格化方式、真实切片运行计数与单位成本）齐全且残余容忍与 Task「价值判断」一致；编号要求 1..8 均明确了承重映射与确立方式，并行隔离边界与无降级核心不变量严格对齐 Task。
  3. **每份契约在真实切片上运行过并有计数与单位成本，估算与硬预算分离（满足）**：
     - 独立核验基线提交 `a70dbb5f0f531c208302e108c7e26e557391d231` 与 `origin/main` 一致、`.deps/{delta,layout,locus}` 修订分别为 `77b41bb` / `c36d709` / `bb7d918`（均 `dirty=0`）、工具链 `moon 0.1.20261207` / `node v26.13.0`；
     - 独立复跑基线 `bash scripts/ci.sh` 零警告通过（耗时 `4.808s`，`native 36/36`、`js 33/33`、`wasm-gc 33/33`、`C11_ROUNDTRIP_PASS tests=15`、`MACOS_HOST_PASS tests=16`、`WINDOWS_STATIC_OK`）；
     - 独立核对 `docs/desktop-window-spine/retro.md` 与 `docs/window-dpi-and-recovery/retro.md` 终态总结中引用的单位成本（纯本机单步工作者 `12–13m`、含远端 CI 步 `18–49m`、每圈独立验收 `4–5m`）；估算 `C = 6` 明确假设与 `M-01` 完成核对点，硬预算（外部付费上限 `0 美元`、残余容忍 `0`）与估算清晰分离。
  4. **风险清单完备、立项期义务已退休、首个里程碑为竖切片（满足）**：依赖的上游能力与 `scripts/ci.sh` 自动包发现机制已在立项期通过源码与基线实跑核实；剩余风险 `R-01..R-03` 均给出不确定量、依赖决定、消除方式与降级/优化分支并按依赖排入 `M-01..M-03`；`M-01`（`src/virtual/` 窗口化列表/表格/树竖切）直击最高风险 `R-01`，可在三后端端到端验收。
- **状态更新与下一步**：已通过 `prompt/skill/cycle.mjs` 将状态头置为 `status: 实现中`、`next-step: M-01.1`，并在 `docs/split-and-virtual-table/split-and-virtual-table-acceptance.md` 写明 `M-01.1` 的不变量、输入范围、完成条件、可二元判定预期与预计投入。
