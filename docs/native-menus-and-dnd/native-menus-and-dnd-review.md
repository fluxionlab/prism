# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| N-01 | d0 | note | D-02 | src/wire/types.mbt 中 KEY_CODE_CHAR == 0，MenuNodeRecord.shortcut_key_code_tag 无快捷键时需使用独立哨兵（如 -1 / MENU_SHORTCUT_KEY_NONE）或 state_flags 中的 HAS_SHORTCUT 标志位，并在无快捷键时校验 shortcut_key_arg == 0 且 shortcut_modifiers == 0。 | note | |
| N-02 | d0 | note | D-03 | prism_bridge_window_query_drag_feedback（或配对的 UTF-16 路径回读接口如 prism_bridge_window_read_dropped_path）应暴露每条规范化 dropped_paths[i] 的 UTF-16 内容而非仅 dropped_path_count 与 dropped_text_utf16，以便 C11、macOS 与 Windows 宿主直接断言中文路径与 Emoji 文本跨端 100% 一致。 | note | |
| N-03 | d0 | note | D-04 | DropDock（ClipShape::RoundedRect 半径 24px、水平内边距 12px）须保证顶部投放卡片 drop-files 的自身矩形与 24px 圆角外裁切区存在真实重叠（例如顶部内边距为 0 或减小水平内边距，使整数坐标点严格落入卡片自身矩形且严格落于圆角弧外；注意 (12,12) 距圆心 (24,24) 仅 16.97<24），且 DropDock 容器本身不注册为 DropTarget（因 @locus vis.clip() 仅裁剪后代）。同时工作台菜单快捷键应避开 workspace_core_trajectory() 既有编辑器快捷键 Cmd/Ctrl+A/C/V/Z。 | note | |
| N-04 | d0 | note | D-05 | macOS 上 NSApp.mainMenu 为进程全局单例；在 C3 多窗口隔离场景中，销毁窗口时应仅在 NSApp.mainMenu == host->main_menu 时才将其置空，避免误清另一存活窗口的菜单栏，同时保持全部窗口销毁后 menu_live=0。 | note | |
| N-05 | d0 | note | M-01 | 为在 M-01 真实退休 R-06，M-01.2 应将 prism_menu_tree.c 加入 scripts/test-native-hosts.sh 的 C11_SRCS、MACOS_SHARED_SRCS 与 WIN_SHARED_SRCS（并在 C++17 头文件探针中加入 prism_menu_tree.h），并确认草稿 PR 在 ubuntu-latest 与 windows-latest（MSVC -std:c11 -W4 -WX）C11 往返全绿；此外 M-03.1 需在 WIN_SYS_LIBS 中补充 shell32.lib 以链接 DragQueryFileW。 | note | |


## 评审结论（d0，2026-12-16 04:05 +0800）
- **结论**：**`通过`**（状态头已置为 `status: 实现中`，`next-step` 指向 `M-01.1`，并已初始化 `docs/native-menus-and-dnd/native-menus-and-dnd-acceptance.md`）。
- **四项评审条件核验**：
  1. **无未反驳阻塞问题**：**已满足**——经逐项核查 `D-01..D-06`、`R-01..R-06`、`C1..C3` 与 `M-01..M-03`，无满足概念 6 条件的阻塞问题（`blocking=0`）。记录 5 项非阻塞注意事项（`N-01..N-05`，不阻塞通过、不写入设计）。
  2. **验收契约与编号要求确立方式**：**已满足**——3 条核心目标对应 `C1..C3`，人口权威来源、信任基、未知即失败、残余容忍（均为 `0`，与 Task「价值判断」一致）、资格化方式、命令清单与切片实测字段齐全；全部 6 条编号要求（`R1..R6`）均在「目标与完成定义」中写明承重关系与确立方式。
  3. **真实切片运行、单位成本、估算与硬预算**：**已满足**——独立复跑 `bash scripts/ci.sh` 全绿（`native 150/150`、`js 147/147`、`wasm-gc 147/147`、`C11 23/23` `bytes_rc=158/158` `a11y_live=0` `runtime_clean=1`、`macOS 27/27` `bytes_rc=290/290` `a11y_live=0` `ct_live=0` `runtime_clean=1`、`WINDOWS_STATIC_OK`），与 `evidence/d0/e2_slice_benchmark.txt` 及 `docs/native-accessibility/retro.md#L458-L465` 所引单位成本完全吻合；未验证的平台与集成不确定量均已列为风险（`R-03..R-06`）；`C=6` 估算依据与下一次核对点（`M-01` 结束）清晰，用户硬预算（`0 美元`）独立列明。
  4. **风险清单与首个竖切里程碑**：**已满足**——6 条风险（`R-01..R-06`）均有明确消除方式与分支；属于立项期义务的 `R-01`（macOS 无头 `NSMenu`/`NSDraggingDestination` 实验 E1）与 `R-02`（`@locus.hit_test` 对 `ClipShape::RoundedRect` 后代裁剪与 `W_children` 滚动逆变换支持）已独立核实退休；`M-01` 为端到端竖切片（`src/shell/` -> `src/wire/` -> `src/app/` -> `src/spine_native/` -> `platforms/shared/` C11 往返与草稿 PR），并在完成后退休 `R-03` 与 `R-06`。
- **源码与协议实核摘要**：
  - 核实 `.deps/locus/src/input/hit_testing.mbt#L328-L422`、`.deps/locus/src/primitive/visual.mbt#L54-L65` 与 `.deps/locus/src/scene/kinematics.mbt#L287-L300`：`hit_test` 原生执行 `visible` 门控、`PointerEvents` 短路、`W_self` 逆变换与 `ClipShape::RoundedRect::contains_point` 后代裁剪并返回完整 `node_path()`。
  - 核实 `src/wire/codec.mbt`、`src/wire/types.mbt`、`platforms/shared/prism_wire.h` 与 `src/spine_native/spine_abi.h`：`MenuUpdate`（`"PRMM"` v1，32B 顶层头 + 8B 对齐索引区 + 48B 固定头 `12×i32` 节点记录）与 `HostEvent` 24..28（基于既有 56B 固定头扩展变长 UTF-16 文本与路径数组，全部 4B/8B 对齐零填充）字节算术无误且与既有 `1..23` 事件及 `A11yUpdate` 完全兼容。
  - 核实 `src/widgets/split_pane.mbt#L250-L255`（`pane_a` 为 `flex_column`）、`src/app/workspace.mbt`、`src/app/workspace_test.mbt`、`src/app/a11y_integration_test.mbt`、`platforms/macos/prism_macos_host.m`（`isFlipped == YES`）与 `platforms/windows/prism_windows_host.cpp`（`CoInitializeEx(COINIT_APARTMENTTHREADED)`、`AdjustWindowRectEx`、`WM_GETOBJECT`）及 `scripts/test-native-hosts.sh`，确认双端接入与风险分支准确。
