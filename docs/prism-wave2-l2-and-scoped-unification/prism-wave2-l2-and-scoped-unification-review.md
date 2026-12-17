# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| N-01 | d0 | note | D-02 / src/wire/codec.mbt | encode_frame_commit(commit) 委托共享零拷贝路径前须先校验原始 commit.flags（含未知高位如 8 / -1，参见 wire_test.mbt:581），避免转成 3 个 Bool 后丢失非法标志位导致 InvalidFlags.flags 失真。 | note | |
| N-02 | d0 | note | D-03 / src/virtual/virtual_tree.mbt | 迁移至 @headless.TreeKeyProjection 时，传入 TreeKeyProjection::try_new 的 on_error 闭包不得强捕获 VirtualTree 实例（或须随 OwnerScope 自动清零），以防引入 Perceus RC 强引用环。 | note | |
| N-03 | d0 | note | D-06 / scripts/check-rc-cleanup.sh & src/app/blueprint.mbt | 升级 check-rc-cleanup.sh 时须使 isMutableOrContainerField 识别 @delta.Scoped* 不可变内变容器以便 subsystem-dispose 的 .clear() 校验生效；TextBuilder/ButtonBuilder 在 scope=None 分支须用已销毁 owner 构造 Scoped*::empty 避免残留闭包。 | note | |


## 首次立项评审 d0 结论：**通过**

- **评审结论**：`通过`（阻塞项 0，注意事项 3：`N-01`、`N-02`、`N-03`，范围外 0）。
- **四项评审条件核验**：
  1. **无未反驳阻塞问题（概念 6）**：独立核对基线 Git HEAD（`bc1a5b8f5920ced89b20bde0d75e589ae7967c50`）、四个只读上游提交 SHA 与干净状态（`delta` `7a803b7`、`layout` `4639a57`、`locus` `51ecabf`、`headless` `c0b970a`）、上游 `pkg.generated.mbti` 实际导出签名（`@locus.WireEncoder::encode_view -> ArrayView[Byte]`、`@locus.decode_frame_view(BytesView)`、`@layout.ShapedTextId::{from_pool_index, to_pool_index, is_locus_compatible}`、`@headless.{FenwickHeights, TreeKeyProjection, compute_overlay_layout, compute_anchor_scroll_adjustment, ...}`、`@delta.{ScopedAction, ScopedCallback, ScopedCell}`）、本仓全部 9 处配置/脚本与受影响源码（`seam`/`wire`/`session`/`virtual`/`widgets`/`editor`/`blueprint`/`check-rc-cleanup.sh`），7 项决定（`D-01..D-07`）均与真实代码及 Task 约束一致，无阻塞问题。
  2. **契约齐全且残余容忍一致**：核心目标 1–3 对应 `C-01`、`C-02`、`C-03`，字段齐全，残余容忍均为零容忍（0 失败/0 警告/0 违规/0 未知/0 泄漏/0 上游污染/3 平台全绿），全部 8 条阻塞性编号要求（`R-01..R-08`）均已写明确立方式与里程碑归属。
  3. **真实切片运行与估算分离**：独立复跑确认 `evidence/d0/baseline-slice.log` 真实可复现——`check-docs.sh`（154 文件 / 73 链接，通过）、`check-rc-cleanup.sh --self-test`（17/17，通过）、`check-rc-cleanup.sh`（39 文件 / 25 结构体 / 0 违规 / 0 未知）、5 核心受影响包 `moon test --target native`（123/123，3s）。未验证项已分别登记于风险 `R-03`（外部消费传递依赖）、`R-04`（`@headless` 孤立 `\r` 与 `VirtualTree` 迁移细节）、`R-05`（三平台 CI 差异）；估算 `C=5` 标明假设与下一次核对点，硬预算与估算分开。
  4. **风险闭环与首里程碑竖切**：立项期义务风险 `R-01`、`R-02` 已在 d0 通过真实 `.mbti` 核验退休；其余 `R-03..R-05` 均有明确消除里程碑与回退分支；`M-01` 为真实端到端竖切片（贯通四上游固定、外部多包打包与 `seam`/`wire`/`session` 零拷贝通道并退休 `R-03`）。
- **状态头更新**：`status` -> `实现中`，`next-step` -> `M-01-S1`，已在验收记录写入 `M-01-S1` 的完成条件、可二元判定预期与预计投入。
