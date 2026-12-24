# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| REV-01 | d0 | note | D-02/D-03 | 确认 ScopedAction 实际方法为 run()（非 REQ-02 文本中的 invoke()），D-03 已对齐；另在 VirtualList::sync_measured_heights() 中若 pending_scroll_into_view_key 对应键已不存在（index_of_key 返回 None），应立即清空 pending_scroll_into_view_key 并回退至 apply_anchor(anchor)。 | note | |
| REV-02 | d0 | note | D-05 | src/editor/view.mbt 第 1525 行 sync_visuals 中 state.display_text().is_empty() 因 UTF-16 1:1 掩码保长而无害；密文模式下 move_word_left/right 与 delete_word_backward/forward 仍须保留 composition 终结与既有非折叠选区语义，并在多行行首/行尾按簇跨过换行符。 | note | |
| REV-03 | d0 | note | D-07 | M-03.1 在 probe_configure_external_app 新增自定义 app_kind>=101 探针模式时，mode==0 须同步反注册对应探针 kind 以守卫 prism_runtime_is_clean()；has_registered_app_root_for_kind 须先校验 app_kind>=APP_KIND_CUSTOM 再委托 DesktopRuntime::has_root（因后者对内置 0..4 返回 true）。 | note | |

## d0 首次立项评审结论：通过

- **核验结果**：全部 4 项评审条件均已满足，阻塞问题 `0` 项，注意事项 `3` 项（`REV-01..REV-03`），范围外 `0` 项。
  1. **条件 1（零未反驳阻塞问题）**：亲自核查 `src/virtual/{virtual_list,virtual_table,virtual_tree,fenwick}.mbt`、`src/app/{blueprint,facade,session,desktop_runtime}.mbt`、`src/editor/{state,view}.mbt`、`src/a11y/{types,tree}.mbt`、`src/wire/{types,wire_test}.mbt`、`src/spine_native/spine_native.mbt`、`platforms/{shared,macos,windows}/`、`scripts/{check-rc-cleanup.sh,check-docs.sh,audit-native-symbols.mjs,test-native-hosts.sh}` 与 `.deps/{delta,headless}` 接口，确认 `D-01..D-07` 与 `REQ-01..REQ-06` 及项目权威规则完全一致，无阻塞问题。
  2. **条件 2（契约完整且残余容忍一致）**：`C-01..C-03` 覆盖 `G-01..G-03` 及全部全体性 B 类人口（Perceus RC 41 文件 32 结构体+2 枚举、`view.mbt` 8 处布局/陈旧点+`src/app/` 3 处编辑器无障碍点+`EnableSecureEventInput == 0`、`57/57` `#export_name` 精确不变+`moonbit_init=1`+`check-docs.sh` 168 文件+四上游只读洁净），残余容忍均为 `0`（与 Task 价值判断一致），无 C 类项。
  3. **条件 3（真实切片运行、单位成本与估算/硬预算分离）**：独立复核 `evidence/d0/{c01,c02,c03}-slice.txt` 计数并实跑 `check-docs.sh`（`DOCS_CHECK_PASS docs=4 links=81 scanned_files=168`）、`check-rc-cleanup.sh --self-test && check-rc-cleanup.sh`（`cases=24`, `files=41 audited_structs=32 closure_enums=2 violations=0 unknown=0`）、`#export_name=57` 与四上游 `dirty=0`；核对前序任务 `docs/prism-editor-reactivity-focus-defaults-and-clipboard/retro.md` 实测单位成本（`14 min/步`、`4 min/圈`、`0/3` 复评），估算 `C = 5` 与硬预算（`0 美元`）清晰分离。
  4. **条件 4（风险消除方式完备且首里程碑竖切）**：立项期义务风险 `R-01`/`R-02` 已凭源码与门禁实测退休；`R-03..R-07` 均有明确消除方式与归属里程碑；`M-01`（`src/virtual/` + `src/app/` 异高收敛、动态视口、目标滚动、RC 安全与 4K 微脏区）为端到端首竖切并优先退休最高风险 `R-03`/`R-04`。
- **放行动作**：状态置为 `实现中`，`next-step` 设为 `M-01.1`，写入批准快照 `evidence/snapshots/approved-d0`，在验收记录「下一步要达成的结果」写入 `M-01.1` 的可二元判定预期与预计投入。
