# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| B-01 | d0 | blocking | D-03 | A11yUpdate 更新区节点记录宣称 88 字节固定头，但列出的 16 个 i32 字段（node_id..reserved=0，64B）与 4 个 f64 bounds（32B）合计为 96 字节（64+32=96≠88）。后果：D-03 是跨越 M-01（src/wire、platforms/shared）、M-02（macOS）与 M-03（Windows）的冻结二进制协议接口，固定头字节数与字段表自相矛盾将导致编码器/解码器错位、被迫删减网格/树层级字段破坏跨端契约，或在实现期触发违背冻结项的再入返工。请统一修正固定头字节数为 96 字节并核对全部偏移（同类检查：已核对 40B 顶层头 10×i32=40B 与 HostEvent 56B 变长布局均无错算）。 | closed | d1: 已在 D-03 将更新区节点记录固定头由 88B 修正为 96B（16×i32 [0..63] + 4×f64 [64..95]），列明顶层 40B 头与节点 96B 头全部字节偏移及 8 字节对齐零填充规则。 |
| N-01 | d0 | note | D-01 | D-01 误写依赖包名为 fluxionlab/focus，仓库实际包名为 fluxionlab/prism/focus（参见 src/app/moon.pkg）。 | note | |
| N-02 | d0 | note | 背景与基线 | 第 1 节记录的只读上游提交 SHA（delta fdbb1a3 / layout aa7a0a9 / locus 116f929）与当前 .deps 实际 HEAD 不符（实测 delta=77b41bbb4c6d8ce8a9a72b0c7fe42b8c5525eb06、layout=c36d709db611daa51ce74a2422cce39eb9185dd3、locus=bb7d9189293deb9def8e8677265867bb1a46705d）；所依赖 API 在实际 HEAD 均存在，不构成阻塞，建议修订时同步更正以符合 Task 第 6 节调研记录要求。 | note | |
| N-03 | d0 | note | D-05 | 模态开启时 prism_a11y_tree_t 保留背景节点以支持 O(1) 关闭恢复，建议在共享 C11 镜像树层提供单一权威查询（如 prism_a11y_tree_is_exposed），供 macOS accessibilityHitTest: 与 Windows ElementProviderFromPoint/UIA_E_ELEMENTNOTAVAILABLE 统一复用，避免双端多副本漂移。 | note | |


## 评审结论（d0，2026-12-16 01:54 +0800）
- **结论**：**`需要修订`**（`design-round` 已推进至 `1/3`）。
- **四项评审条件核验**：
  1. **无未反驳阻塞问题**：**未满足**——存在 1 项阻塞问题 `B-01`（`D-03` 中 `A11yUpdate` 更新区节点固定头字节数写成 `88` 字节，与列出的 16×`i32` + 4×`f64` = `96` 字节自相矛盾；冻结跨里程碑二进制协议头长度矛盾会造成实现期接口错位或被迫触发再入）。另记 3 项非阻塞注意事项（`N-01..N-03`），不阻塞通过。
  2. **验收契约与编号要求确立方式**：**已满足**——3 条核心目标对应 `C-01..C-03`，字段齐全，残余容忍均为 `0` 与 Task「价值判断」一致；全部 6 条编号要求（`R1..R6`）确立方式明确且无漏项。
  3. **真实切片运行、单位成本、估算与硬预算**：**已满足**——独立复跑 `bash scripts/ci.sh` 验证基线全绿（暖缓存 `5.2s` / 冷缓存 `18s`：`native 137/137`、`js 134/134`、`wasm-gc 134/134`、`C11 19/19`、`macOS 24/24`、`WINDOWS_STATIC_OK`），核对 `evidence/d0/macos_{a11y,roles}_probe.txt` 与 `Q-05` `retro.md` 实测单位成本；未验证项已分别登记为 `R-03..R-06`；`C=8` 与硬预算（`0 美元`）清晰分离。
  4. **风险清单与首个竖切里程碑**：**已满足**——立项期义务风险 `R-01`/`R-02` 已以真实无头 macOS 探针退休，`R-03..R-06` 均有明确消除里程碑与预设分支；`M-01` 为端到端竖切（`src/a11y/` -> `src/wire/` -> `src/app/` -> `src/spine_native/` -> `platforms/shared/` C11 镜像树与往返 + 草稿 PR）并退休 `R-03`。
- **源码实核结论**：已核实 `.deps/locus/src/scene/kinematics.mbt`（`local_to_world_rect`）、`src/virtual/pkg.generated.mbti`（`VirtualTable`/`VirtualTree`）、`src/widgets/pkg.generated.mbti`（`ContextMenu` `on_open`/`on_close`/`panel_scene`/`item_scene`）、`src/editor/pkg.generated.mbti`（`TextEditorView::set_text`/`selected_range`/`edit_version`）、`src/app/{session,workspace,roots}.mbt`、`src/wire/codec.mbt`、`src/spine_native/spine_abi.h`、`platforms/shared/prism_spine_bridge.c`、`platforms/macos/prism_macos_host.m` 与 `scripts/test-native-hosts.sh`，除 `B-01` 及非阻塞 `N-01..N-03` 外，整体架构与跨端边界完全成立。
- **修订要求**：主 agent 先执行 `snapshot design-d1`（或按流程保存修订前快照），关闭 `B-01`（将 `D-03` 节点记录固定头字节数修正为 `96` 字节并核对全部字段偏移），更新账本状态后再次派发独立评审。

## 评审结论（d1，2026-12-16 01:57 +0800）
- **结论**：**`通过`**（状态头已置为 `status: 实现中`，`next-step` 指向 `M-01.1`，并已初始化 `docs/native-accessibility/native-accessibility-acceptance.md`）。
- **上一轮 `open` 项核验（`diff design-d1`）**：
  - `B-01`（`closed`）→ **核验通过**。`diff design-d1` 确认仅修订 `D-03` 中 `A11yUpdate` 二进制格式：顶层固定头 `40` 字节（`10×i32 [0..39]`，8 字节对齐）；移除区起始偏移 `40`，奇数个 `i32` 时补 4 字节零填充对齐至 8 字节边界；更新区节点记录固定头已由 `88` 字节修正为 `96` 字节（`16×i32 [0..63]` + `4×f64 [64..95]`，`96 % 8 == 0` 且全部 `f64` 偏移均 8 字节对齐），变长载荷 `[96..]` 按 `child_count×i32`、`name_utf16_len×u16`、`value_utf16_len×u16` 排列并末尾零填充 `0..7` 字节至 8 字节对齐。另核实 `src/wire/codec.mbt` 与 `platforms/shared/prism_wire.h` 中既有 `HostEvent` tag `1..22` 与 `host_event_aligned_bytes` 56 字节定长头布局可无冲突容纳 tag `23`（`node_id`、`action`、UTF-16 `text`）。`ledger list open` 为空。
- **四项评审条件核验**：
  1. **无未反驳阻塞问题**：**已满足**（`B-01` 已闭合且无新阻塞项；`N-01..N-03` 为非阻塞注意事项，不阻塞通过）。
  2. **验收契约与编号要求确立方式**：**已满足**（`C-01..C-03` 字段齐全、残余容忍均为 `0`，与 Task「价值判断」一致；`R1..R6` 确立方式完备）。
  3. **真实切片运行、单位成本、估算与硬预算**：**已满足**（基线 `bash scripts/ci.sh` 与 macOS 探针证据齐全，`Q-05` 单位成本与 `C=8` 估算有据，硬预算 `$0` 独立列明）。
  4. **风险清单与首个竖切里程碑**：**已满足**（立项期风险 `R-01`/`R-02` 已实测退休，`R-03..R-06` 消除方式与分支清晰；`M-01` 为端到端竖切）。
