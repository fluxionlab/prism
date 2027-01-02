# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| N-01 | d0 | note | progress/M-01..M-03 | 设计明确 open_deliverables(down) 为 6->2->1->0，建议验收按 6 项映射计账：REQ-01(ci.yml 同步)+REQ-02(G1)+REQ-03(G2)+REQ-04(G3) 属 M-01(6->4->2)、REQ-06(文档刷新) 属 M-02(2->1)、REQ-07(五道门禁+三平台 PR CI+合入 main) 属 M-03(1->0)。 | note | |
| N-02 | d0 | note | D-02 | scripts/check-rc-cleanup.sh:2533（Pass 2 fnHasReachableOnCleanupDispose）也调用 extractStructFieldBindings，收紧该函数签名时需保持该调用点兼容（传入 parentStruct）；同时保持 DropRouter/MenuBar/A11yTree::dispose 的早退 if self.disposed { return } 与 AppSession::destroy_wire 的顶层 if !self.disposed { ... } 均零误报。 | note | |
| N-03 | d0 | note | D-05 | 核实三份公开文档当前精确行号为 docs/agent-project-profile.md:81-87（Windows 88 项在第 87 行）、src/guide.mbt.md:328-336（含要点与支持矩阵表 Linux/macOS/Windows 三行）、docs/desktop-architecture-overview.md:37-41,226,248-254（历史运行 50096134031 表起于第 254 行，保留原历史数据并加历史运行快照标注）。 | note | |

## d0 评审结论：通过

- **核验对象**：设计文档 `prism-rc-gate-v2-hardening-and-delta-pin-sync.md`（`d = 0`）、`evidence/d0/baseline-ci.log`、`evidence/d0/slice-unit-costs.txt`、`.github/workflows/ci.yml`、`.deps/{delta,layout,locus,headless}`、`scripts/check-rc-cleanup.sh`、`src/` 相关结构体与清理实现、`docs/agent-project-profile.md`、`src/guide.mbt.md`、`docs/desktop-architecture-overview.md`。
- **评审四条件逐项核验**：
  1. **无未反驳阻塞问题**：独立核实 `D-01..D-05` 均无触发返工、核心目标不可达、违反 Task 明文约束或未验证关键主张的阻塞项；仅登记 3 项非阻塞注意事项（`N-01..N-03`），不阻塞放行。
  2. **验收契约与编号要求完备**：3 条核心目标各有对应契约（`C-01..C-03`），人口权威来源、信任基、未知即失败、残余容忍（`0`，与 Task 价值判断一致）、资格化方式、探索边界与实测切片字段齐全；`REQ-01..REQ-07` 全部写明确立方式。
  3. **真实切片运行、单位成本与估算**：独立复核 `evidence/d0/baseline-ci.log`（Native `393/393`、JS `387/387`、Wasm-GC `387/387`、发布符号 `moonbit_init=1 exported=59/59`、C11 `55` 项、macOS `126` 项、`WINDOWS_STATIC_OK`、`EXTERNAL_APP_INTEGRATION_PASS`）并本轮独立复跑 `check-docs.sh`、`check-rc-cleanup.sh --self-test`、`check-rc-cleanup.sh` 确认计数完全吻合；`C = 4` 与硬预算（`$0` 付费外部验证上限，已用 `$0`）明确分离，未验证范围（`R-02`、`R-03`）已登记为风险。
  4. **风险与首里程碑竖切**：`R-01` 已在 `d0` 经全量本地 `ci.sh` 实测退休；`R-02`/`R-03` 各有明确消除方式与分支；`M-01`（起步 `M-01 / Step 1`）为端到端可验收竖切片，覆盖 `REQ-01` + `G1` 并率先验证全仓 42 文件零误报。
- **放行动作**：置 `status: 实现中`，`next-step` 指向 `M-01 / Step 1`，保存 `approved-d0` 快照并在验收记录写入首步预期与预计投入。
