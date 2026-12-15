# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| N-01 | d0 | note | D-02 | Resize 触发 scale_factor 变更时（src/app/session.mbt:648-652），除既有 text_nodes 外须同步使已注册 TextEditorView.layout_text 及虚拟表格/树内文本节点失效重测，避免 DPI 切换后光标/选区查询使用旧缩放比缓存。 | note | |
| N-02 | d0 | note | D-02 | AppSession::new_with_runtime 在 window_create 写入 window_measurers 之前执行 root(ctx)，TextEditorView::new 须绑定 AppCore 持有的可委托 TextLayoutQuery 包装器，在窗口句柄注册完成后再挂接原生查询委托，避免构造期顺序耦合。 | note | |
| N-03 | d0 | note | D-03 | platforms/macos/prism_macos_host.m 与 platforms/windows/prism_windows_host.cpp 中用于测试检查的快照数组上限 PRISM_MACOS_MAX_TRACKED_IDS / PRISM_WIN_MAX_TRACKED_IDS 当前为 64；高密度工作台单帧文本运行数超过 64 时须扩容或动态分配，以免测试辅助函数截断 last_drawn_ids。 | note | |
| N-04 | d0 | note | D-04 | 工作台组合 ScrollView 与 VirtualTable 时须遵守 src/widgets/scroll_view.mbt:130 的 delegate_scroll_offset 约定，避免外层与内层对同一滚动偏移双重扣减，同时确保真实 W_children 嵌套滚动变换覆盖 IME 候选框世界坐标验证。 | note | |


## 首次立项评审结论（d=0）

- **结论**：**通过**
- **模型与强度**：Gemini 4 Neon / High
- **独立核验事实**：
  - 亲自核对 `git rev-parse HEAD`（`8832106cb6311541a29607d3e9b400a4a6bdebb0`）、`src/*/pkg.generated.mbti`、`src/wire/{codec,wire_test}.mbt`、`src/app/{session,virtual_host}.mbt`、`src/editor/view.mbt`、`src/virtual/virtual_list.mbt`、`src/widgets/scroll_view.mbt`、`src/spine_native/{spine_abi.h,spine_native.mbt}`、`platforms/shared/{prism_wire.h,prism_spine_bridge.{h,c}}`、`platforms/macos/{prism_macos_text.m,prism_macos_host.{h,m}}`、`platforms/windows/{prism_windows_text.cpp,prism_windows_host.{h,cpp}}` 与 `scripts/{ci.sh,test-native-hosts.sh}`。
  - 独立复跑 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh`，与 `evidence/d0/baseline_ci.log` 一致：`native 130/130`、`js 127/127`、`wasm-gc 127/127`、`moonbit_init == 1`、`C11_ROUNDTRIP_PASS tests=15 bytes_rc=59/59 runtime_clean=1`、`MACOS_HOST_PASS tests=16 bytes_rc=99/99 runtime_clean=1`、`WINDOWS_STATIC_OK`，`.deps/*` 零污染。
- **四项评审条件核验**：
  1. **无未反驳阻塞问题**：`D-01..D-06` 均与 Task 核心目标、编号要求 1–8、既有 Q-01..Q-04 契约及项目权威规则一致；记录 4 条非阻塞实施注意事项（`N-01..N-04`），无阻塞项（`0 open`）。
  2. **验收契约与编号要求完备**：3 条核心目标各有完整 A 类契约（`C-01..C-03`），字段齐全、残余容忍均为 `0`（与 Task「价值判断」一致）；8 条编号要求（全部承重）确立方式清晰且全覆盖。
  3. **真实切片运行、单位成本与估算分离**：`C-01..C-03` 均在真实切片实测并给出计数与单位成本（本地 CI `13.7s`、原生宿主 `~6s`、macOS IME 坐标/剪贴板探针 `<1s`、远端三平台 CI `6m22s`）；未验证项全部登记为 `R-03..R-06`；总圈数估算 `C = 9` 引用历史实测单位成本并标明假设与核对点，硬预算（`0 美元`）独立列明。
  4. **风险清单与首个竖切片**：6 条风险均有明确消除方式与分支；属于立项期义务的 `R-01`（包 DAG 与根包隔离）和 `R-02`（macOS 无头 `NSTextInputClient`/Y-flip/CoreText UTF-16/`NSPasteboard`/ARC 探针）已以实测证据退休；`M-01` 为端到端竖切片（协议 + `AppSession` 100k 工作台聚合 + C-ABI/C11 往返 + 草稿 PR 早期 CI），优先退休 `R-03`/`R-04`。
- **下一步**：状态头切为 `status: 实现中`，`next-step` 设为 `M-01.1`，并写入验收记录初始「下一步要达成的结果」。
