# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| N-01 | d0 | note | D-01 | src/seam/moon.pkg 主 import 段严格仅依赖 fluxionlab/layout 与 fluxionlab/locus；由于 LayoutEngine::new 与 SceneGraph::new 需要 @delta.Runtime，测试段可使用 import { "fluxionlab/delta" } for "test"，C-01 核验时按主 import 段检查。 | note | |
| N-02 | d0 | note | D-05 | MoonBit 中 .. 级联返回接收者本身，零警告终结须使用单点 .mount()（如 box(ctx)..style(...)..children(...).mount()）；scripts/check-rc-cleanup.sh 建议同时跟踪含闭包变体的 enum（如 TextColorSource、FocusListenerTarget）以防间接闭包字段漏检。 | note | |
| N-03 | d0 | note | D-02 | OverlayLayer::set_viewport 在启用 root_layout 时同步更新其宽高为 (vp_w, vp_h)，并确保 ContextMenu/Tooltip/确认弹窗文本节点均通过 on_track_text_node 登记以覆盖 DPI scale_factor 切换重塑。 | note | |
| N-04 | d0 | note | D-04 | 升级 src/editor/utf16.mbt 支持扩展字素簇后，snap_utf16_down/snap_utf16_up 须扫描至完整多代码单元字素簇边界而非单步 off-1/off+1。 | note | |


## 评审结论（d0 · 首次立项的评审）

- **结论**：`通过`
- **核验要点**：
  1. **阻塞问题检查（条件 1）**：独立核查 `src/{app,editor,virtual,widgets}` 4 处重复桥接、`scripts/{ci,check-docs,update-mbti}.sh` 自动包发现与公开接口门禁、`.deps/layout/src/flex/absolute.mbt`、`@layout.TextWrap::NoWrap` 在双端原生宿主与 `VirtualHost` 的支持、`@locus.PointerEvent::click_count` 与 `SceneGraph::set_scroll_offset`、现有 `overlay_test.mbt` / `workspace_test.mbt` / `test_macos_host.m` 断言，以及 `src/` 全部含闭包结构体与枚举（22 结构体 + 2 枚举）。未发现未反驳的阻塞问题（`blocking=0`，`note=4`：`N-01`..`N-04`）。
  2. **契约完整性与残余容忍（条件 2）**：核心目标 1–3 分别由 `C-01`、`C-02`、`C-03` 覆盖，字段齐全（适用条件、权威人口来源、信任基、未知即失败、残余容忍 `0`、资格化方式、基线切片运行与实测单位成本），全称要求（R-01 重复桥接归 0、R-06 全仓闭包清理 0 违规、R-07 文件边界 0 越界及三平台全量 CI）均有结构性权威确立方式。
  3. **真实切片运行与估算（条件 3）**：三份契约均已在真实切片上实测（`evidence/d0/baseline-slice-audit.txt`、`evidence/d0/baseline-ci.log`），记录了通过/失败/未知计数及实测单位成本（扫描 `<1s`、单包单测 `3–6s`、全量 `ci.sh` `59s`）；`C = 5` 引用实测值并写明假设与核对点，硬预算（`0 美元`）与估算分离。
  4. **风险与竖切片（条件 4）**：立项期义务 `R-00` 已用源码核查与基线 `ci.sh` 实测退休，其余风险 `R-01..R-03` 各有明确消除里程碑与分支；`M-01` 为端到端竖切片（建 `src/seam/`、迁移 4 包、消除重复并过三后端与文档/接口门禁）。
- **状态头变更**：`status: 立项中 -> 实现中`，`next-step: M-01.1：新建纯同构叶子包 src/seam/（唯一 apply_layout_patches 与 Display::None 隐藏清文本桥接），将 src/{widgets,virtual,editor,app} 迁移委托至 @seam，补齐 src/seam 单测与 .mbti 检查点`。
