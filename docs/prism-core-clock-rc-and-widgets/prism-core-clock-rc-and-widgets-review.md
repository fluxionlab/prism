# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| N-01 | d0 | note | D-02 | 跨包 subsystem-dispose 父级校验需区分所有权持有者（AppCore/AppSession）与借用句柄（FocusListBinding、ViewCtx、BoxBuilder/TextBuilder/ButtonBuilder）防误报；pub struct 入容器后仍须自身具备合法清理生命周期；--self-test 既有 pos1_cross_file_complete 的 CrossGoodMgr 需同步补齐父级或作用域 dispose 调用 | note | |
| N-02 | d0 | note | D-04 | OverlayLayer 同步时钟给 Tooltip 时须兼容 overlay_test.mbt 中显式 initial_time_ms/set_time_ms 且未调 layer.set_clock_ms 的既有单测；CaretBlinkTick 联动步进时不得伪造推进 clock_ms，仅按当前 clock_ms 步进平滑滚动与到期检查 | note | |
| N-03 | d0 | note | D-06 | @locus.PointerRouter 仅按 pointer_id 提供 captured_node(pid)，建议在 AppCore 轻量追踪已捕获 pointer_id 集合并在 destroy_wire 清空，确保双指针交错捕获且先释放主指针时 query_interaction_state() 仍回报活跃捕获指针 | note | |
| N-04 | d0 | note | D-07 | VirtualTable 启用默认 Wheel 滚轮时应调用 table.set_scroll_offset（而非仅透传 router 给内部 body_list），确保横向滚轮同步触发 sync_header_scroll_x() | note | |
| N-05 | d0 | note | D-07 | @app.button 禁用态须同步拦截 ButtonBuilder::a11y 默认 A11yAction::Press；bind_disabled 切换光标时仅注册一次 scope 清理、后续用无 scope 的 CursorRegistry::set_cursor 更新以防 on_cleanup 闭包累积 | note | |


## 评审结论（d0 · 首次立项的评审）

- **结论**：`通过`
- **四项评审条件逐条核验**：
  1. **无未反驳阻塞问题**：逐项核验 `D-01..D-07` 与源码（`src/focus/{list_binding,manager}.mbt`、`scripts/check-rc-cleanup.sh`、`src/app/{blueprint,session,facade,a11y_integration_test,facade_test}.mbt`、`src/widgets/{tooltip,overlay,scroll_view,common}.mbt`、`src/a11y/{tree,types}.mbt`、`src/virtual/{virtual_list,virtual_table}.mbt`、`src/shell/dnd.mbt`、`src/editor/{state,view}.mbt` 及 `.deps/{delta,locus}` 只读接口），均未发现返工检验四类后果或违反 Task 明文约束/零交集文件边界的阻塞问题；5 项实现注意点已记为 `N-01..N-05`（`note`，不阻塞通过）。
  2. **核心目标契约与编号要求齐全**：3 条核心目标分别对应 `C-01..C-03`（A 类），字段完整且残余容忍均为 `0`（与 Task「价值判断」一致）；`REQ-01..REQ-11` 全部在设计第 2 节写明确立方式与覆盖里程碑。
  3. **真实切片运行、单位成本与估算合规**：独立复跑 `git rev-parse HEAD`（`15f315a3358e66e324cb2533dc3edd13b93710d9`）、`scripts/check-docs.sh`（`docs=4 links=55 scanned_files=142 root_pub=1 app_leaks=0`）、`scripts/check-rc-cleanup.sh --self-test`（`cases=6 negative_rejected=5 positive_passed=1`）、`scripts/check-rc-cleanup.sh`（`files=38 audited_structs=25 closure_enums=2 violations=0 unknown=0`）及 `moon test --target native ./src/focus`（`16/16`），与 `evidence/d0/baseline-slice.txt`、`evidence/d0/rc-bypass-repro.txt` 完全吻合；`C = 5` 引用实测单位成本并标明假设，硬预算（`0 美元`）与估算分开。
  4. **风险与竖切合规**：`R-01..R-04` 均写明消除方式与分支，`R-02` 与 `R-03` 已在立项期通过源码核验退休；`M-01` 为真实竖切片且优先退休最高风险 `R-01`（先加固 RC 审计器再在 `M-02`/`M-03` 新增闭包字段）。
- **状态迁移**：`status: 立项中 -> 实现中`，`next-step: M-01.1`，验收记录「下一步要达成的结果」已写入 `M-01.1` 的预期与预计投入。
