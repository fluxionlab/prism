# 验收记录：native-ime-and-workspace-host

## 未闭合缺陷

无（首次立项评审 `d=0` 已通过，尚未进入实现圈）。

## 根因与范围

无（首次立项评审 `d=0` 阶段，无实现缺陷卡片）。

## 下一步要达成的结果

- **所属里程碑与步**：`M-01` / `M-01.1`（`next-step`：扩展 `src/wire` 与 `platforms/shared/prism_wire` 变长协议，聚合 `focus`/`editor`/`virtual`/`widgets` 至 `src/app` 并实现 `APP_KIND_WORKSPACE` 100k 工作台与 `VirtualHost` 三后端确定性回放测试）
- **要成立的不变量**：
  1. **单向无环包依赖与根包隔离**：`src/app/` 单向依赖 `wire`/`focus`/`editor`/`virtual`/`widgets`；`src/focus/`、`src/editor/`、`src/virtual/`、`src/widgets/` 不反向引入 `app` 或 `*_native`；根包 `src/` 严禁导入任何 native 专用包；`.deps/{delta,layout,locus}` 零污染；所有 `.mbti` 同步无漂移。
  2. **8 字节对齐向后兼容协议**：`src/wire/` 与 `platforms/shared/prism_wire.{h,c}` 保持既有标签 `1..11`（严格 56 字节）与 `FrameCommit`（40 字节头、`FRAME_FLAGS_VALID_MASK == 7`）行为零退化；扩展标签 `12..22`（含 `PointerWheel`、`PointerCancel`、`CaretBlinkTick`、`KeyEvent`、`ImeSetMarkedText`、`ImeUpdateComposition`、`ImeUnmarkText`、`ImeCancelComposition`、`ImeInsertText`、`WorkspaceAction`、`ClipboardPaste`）严格满足 8 字节对齐、UTF-16 LE 载荷边界与非零填充/截断/非有限浮点拒绝。
  3. **高密度工作台全栈聚合与增量上界**：`AppSession` 统一 `CursorRegistry`、`FocusManager`、`TextEditorView` 与剪贴板/文本查询委托，`APP_KIND_WORKSPACE = 4` 包含水平 `SplitPane`（左可折叠 `VirtualTree`，右嵌套 `ScrollView` + `100,000` 行 `VirtualTable` 含嵌入式自绘 `TextEditorView` 与 `PointingHand` 动作单元）、右键 `ContextMenu`、模态 `FocusTrap` 弹窗与状态栏；`100,000` 行下存活 `OwnerScope`/布局/场景/塑形数受 `window + overscan + pinned` 常数上界约束；组合输入期间同 key `Reorder` 及焦点行滚出视口再滚回不丢组合串、光标与焦点；4K 视口（`3840 × 2160`）下 `CaretBlinkTick` 单帧重绘面积 `< 1000 px²` 且 `text_measure_calls == 0`；滚轮位移静止指针触发 `IBeam` ↔ `PointingHand` 光标切换；窗口关闭后 `is_strictly_clean()`（含 `focus_clean`）全部归零。
- **输入范围与判定标准**：
  - `src/wire/` 与 `platforms/shared/prism_wire.{h,c}` 覆盖标签 `1..22` 正向往返与截断/未对齐/越界/非零填充/非有限浮点负向用例。
  - `src/app/` 在 `VirtualHost`（`native`、`js`、`wasm-gc` 三后端）完整执行共享确定性工作台事件轨迹（分栏越界拖拽、100k 滚动、静止指针滚轮光标切换、`Tab`/模态 `FocusTrap`、右键菜单、嵌套滚动内中文组合/同 key 重排/离屏滚回/提交、Emoji 代理对、剪贴板复制粘贴、`Primary+Z` 撤销、4K 光标闪烁、窗口关闭清零），逐字段验证快照与上界断言；注意保持 `M-01` 状态为 `开放`（`M-01.2` 完成后再标 `待审`）。
- **本步完成条件**：
  1. `bash scripts/update-mbti.sh` 与 `moon fmt --check ./src README.mbt.md` 通过，无未跟踪生成物。
  2. `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` 全 7 步零警告通过（含 `native`/`js`/`wasm-gc` 全部既有及新增测试、`C11_ROUNDTRIP_PASS`、`MACOS_HOST_PASS`、`WINDOWS_STATIC_OK`）。
  3. 检查点提交落盘，验收记录末尾写好「工作者提案」，并将本步测试输出存入 `docs/native-ime-and-workspace-host/evidence/cycle-1/`。
- **下一圈可二元判定的预期**：
  1. `src/wire/` 新增标签 `12..22` 的正负向测试及 `platforms/shared/prism_wire.{h,c}` 同步扩展在 `clang -std=c11 -Wall -Wextra -Werror` 下零警告编译且全部既有 15 项 C11 与 16 项 macOS 回归测试通过。
  2. `VirtualHost` 上 `APP_KIND_WORKSPACE` 确定性回放测试在 `native`、`js`、`wasm-gc` 三后端 100% 通过，实测验证 `100,000` 行窗口化存活计数满足常数上界、组合期重排与离屏滚回零丢态、4K 光标闪烁重绘面积 `< 1000 px²` 且 `text_measure_calls == 0`、销毁后 `is_strictly_clean() == true`。
  3. 仓库包依赖保持单向无环、根包 `src/` 零 native 依赖、`.deps/{delta,layout,locus}` 零污染。
- **预计投入**：1 个工作者步（预计活动墙钟 `15–20m`）+ 1 圈独立验收（预计活动墙钟 `5m`）。

## 门禁

- **当前应红 / 待新增通过**：
  - `src/wire/` 标签 `12..22` 变长编解码正负向测试；
  - `src/app/` `APP_KIND_WORKSPACE = 4` 确定性回放、100k 行窗口化上界、组合期重排/离屏保活、4K 光标闪烁 `< 1000 px²` & `text_measure_calls == 0`、滚轮光标切换与 `focus_clean` 销毁测试（`native`/`js`/`wasm-gc`）。
- **完成应绿且不得退化**：
  - `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh`（全 7 步零警告，含 `moon fmt --check`、`.mbti` 零漂移、`native`/`js`/`wasm-gc`、`C11_ROUNDTRIP_PASS`、`MACOS_HOST_PASS`、`WINDOWS_STATIC_OK`、`.deps/*` 零污染）。

## 工作者提案

- **本步做了什么（`M-01.1`）**：
  1. **变长 8 字节对齐上行协议扩展（`D-01`）**：
     - 扩展 [src/wire/types.mbt](file:///Users/draco/Work/fluxionlab/prism/native-ime-and-workspace-host/src/wire/types.mbt) 与 [src/wire/codec.mbt](file:///Users/draco/Work/fluxionlab/prism/native-ime-and-workspace-host/src/wire/codec.mbt)，保持既有标签 `1..11`（56 字节）与 `FrameCommit`（40 字节头、`FRAME_FLAGS_VALID_MASK == 7`）行为零变更；新增标签 `12..22`（`PointerWheel` 64 字节，`PointerCancel`/`CaretBlinkTick`/`ImeUnmarkText`/`ImeCancelComposition`/`WorkspaceAction` 56 字节，`KeyEvent`/`ImeSetMarkedText`/`ImeUpdateComposition`/`ImeInsertText`/`ClipboardPaste` 变长 `align8(56 + utf16_len * 2)` UTF-16 LE 载荷并严格校验尾部填充字节全为 `0`、替换范围、Unicode 标量/F 键范围与非有限浮点拒绝）。
     - 同步扩展 [platforms/shared/prism_wire.h](file:///Users/draco/Work/fluxionlab/prism/native-ime-and-workspace-host/platforms/shared/prism_wire.h) 与 [platforms/shared/prism_wire.c](file:///Users/draco/Work/fluxionlab/prism/native-ime-and-workspace-host/platforms/shared/prism_wire.c)（`prism_host_event_aligned_bytes`、`prism_host_event_encoded_size`、`prism_encode_host_event_ex`、`prism_host_event_read_utf16` 及全套构造器与解码校验，单一权威编码入口），并在 [platforms/shared/test_c11_roundtrip.c](file:///Users/draco/Work/fluxionlab/prism/native-ime-and-workspace-host/platforms/shared/test_c11_roundtrip.c) 新增第 16 项 C11 编解码往返与负向边界测试（含 CJK + 4 字节 Emoji 代理对与尾部填充字节非零拒绝）。
     - 在 [src/wire/wire_test.mbt](file:///Users/draco/Work/fluxionlab/prism/native-ime-and-workspace-host/src/wire/wire_test.mbt) 新增标签 `12..22` 正负向全覆盖测试（含 `0..5` UTF-16 码元对齐余数、CJK/Emoji/内嵌 NUL、截断/未对齐/越界/非零填充/NaN/Inf）。
  2. **`src/app/` 单向聚合与非冗余帧管线（`D-02`、`N-01`、`N-02`）**：
     - 更新 [src/app/moon.pkg](file:///Users/draco/Work/fluxionlab/prism/native-ime-and-workspace-host/src/app/moon.pkg) 单向导入 `focus`/`editor`/`virtual`/`widgets`（无环、零反向依赖、根包 `src/` 零 native 依赖）。
     - 在 [src/app/blueprint.mbt](file:///Users/draco/Work/fluxionlab/prism/native-ime-and-workspace-host/src/app/blueprint.mbt) 与 [src/app/session.mbt](file:///Users/draco/Work/fluxionlab/prism/native-ime-and-workspace-host/src/app/session.mbt) 中以单一 `@widgets.CursorRegistry` 替代原有 `node_cursors`、聚合 `@focus.FocusManager`、可委托 `DelegatingTextLayoutQuery`（规避构造期顺序耦合 `N-02`）、剪贴板读写委托与已注册 `TextEditorView` 表；在 `Resize` 缩放比变更时同步失效所有 `text_nodes`（含已注册编辑器 `layout_text()` 与虚拟表格/树文本节点 `N-01`）；`CaretBlinkTick` 仅翻转 `scene_caret` 可见性（零布局、零重测量）；`render_frame_wire` 在 `patch_count > 0 || recomputed_nodes > 0` 时执行 `router.sync_hover(scene)`；`SessionDiagnostics` 新增 `focus_clean` 与 `registered_editors` 并纳入 `is_window_strictly_clean()`；新增非重入查询 API（`query_interaction_state`、`query_ime_rect_for_range`、`query_ime_substring`、`query_workspace_snapshot`）及 `DesktopRuntime` / `VirtualHost` 转发。
     - 在 [src/app/virtual_host.mbt](file:///Users/draco/Work/fluxionlab/prism/native-ime-and-workspace-host/src/app/virtual_host.mbt) 为 `ShapedTextPool` 实现 `@layout.TextLayoutQuery` 并在 `VirtualHost::new` / `MultiWindowVirtualHost::open_window` 自动挂接。
  3. **高密度工作台业务根 `APP_KIND_WORKSPACE = 4` 与三后端确定性回放测试（`D-04`、`N-04`）**：
     - 新增 [src/app/workspace.mbt](file:///Users/draco/Work/fluxionlab/prism/native-ime-and-workspace-host/src/app/workspace.mbt) 并在 [src/app/roots.mbt](file:///Users/draco/Work/fluxionlab/prism/native-ime-and-workspace-host/src/app/roots.mbt) 注册 `APP_KIND_WORKSPACE = 4`：水平 `SplitPane`（左可折叠 `VirtualTree`，右工具栏 + `ScrollView(delegate_scroll_offset=true)` + `100,000` 行 `VirtualTable`（偶数行嵌入自绘 `TextEditorView` 自动 Pin 保活与 `IBeam` 光标，奇数行 `PointingHand` 动作单元））+ 右键 `ContextMenu` + 模态 `FocusTrap` 确认弹窗 + 底部状态栏 + 统一 `WorkspaceSnapshot` 读回。
     - 新增 [src/app/workspace_test.mbt](file:///Users/draco/Work/fluxionlab/prism/native-ime-and-workspace-host/src/app/workspace_test.mbt) 验证 100k 行窗口化常数上界（实测 `table_mounted_count = 16 <= 25`、滚至第 5000 行仍 `<= 25` 且 `active_scopes`/`layout`/`scene`/`shaped` 严格受常数上界约束）、分栏负坐标越界拖拽与 `PointerCancel` 释放、静止指针滚轮 `IBeam` ↔ `PointingHand` 切换、`Tab` 焦点环与模态 `FocusTrap` 拦截、右键菜单选择、嵌套滚动中文 IME 组合（下划线 `>= 2`、滚轮 `20px` 后候选框世界 Y 精确平移 `-20px`）、组合期同 key `Reorder`（行 0 移至索引 2，`mount_count == 1`，候选框 Y 平移 `+72px`）、焦点行滚至第 5000 行再滚回零丢态、提交候选词与 Emoji 代理对、剪贴板复制粘贴、`Cmd+Z`/`Ctrl+Z` 平台差异、4K（`3840 × 2160 @ 2.0x`）光标闪烁 `layout_patches == 0` & `text_measure_calls == 0` & `damage_rect_count == 1` & `0 < damage_area < 1000 px²`、`VirtualHost` vs `MultiWindowVirtualHost` 快照逐字段一致及关闭窗口严格清零（`focus_clean == true`、`is_all_strictly_clean() == true`）。
  4. **接口同步与格式化**：运行 `moon fmt ./src README.mbt.md` 与 `bash scripts/update-mbti.sh` 同步更新 `src/wire/pkg.generated.mbti` 与 `src/app/pkg.generated.mbti`；`M-01` 保持 `开放`（待 `M-01.2` 完成后标 `待审`）。
- **实际投入**：约 `18m` 活动墙钟（符合预计 `15–20m`）。
- **对照预期的完成情况**：
  - 预期 1（`src/wire/` 与 `platforms/shared/prism_wire.{h,c}` 标签 `12..22` 变长编解码、`clang -std=c11 -Wall -Wextra -Werror` 零警告、既有 15 项 C11 与 16 项 macOS 回归全绿）→ **已达成**（证据：`evidence/cycle-1/ci_full.txt`，`C11_ROUNDTRIP_PASS tests=16 bytes_rc=59/59`、`MACOS_HOST_PASS tests=16 bytes_rc=99/99`、`WINDOWS_STATIC_OK`）。
  - 预期 2（`VirtualHost` 上 `APP_KIND_WORKSPACE` 确定性回放测试在 `native`/`js`/`wasm-gc` 三后端 100% 通过，实测验证 100k 行窗口化上界、组合期重排/离屏滚回零丢态、4K 光标闪烁 `< 1000 px²` & `text_measure_calls == 0`、`is_strictly_clean() == true`）→ **已达成**（证据：`evidence/cycle-1/ci_full.txt`，`native 135/135`、`js 132/132`、`wasm-gc 132/132`）。
  - 预期 3（包依赖单向无环、根包 `src/` 零 native 依赖、`.deps/{delta,layout,locus}` 零污染）→ **已达成**（证据：`evidence/cycle-1/dag_and_boundary_check.txt` 与 `evidence/cycle-1/ci_full.txt`）。
- **进度量的本步值及来源**：`未达成的编号要求项(down)` 当前由验收者独立复验判定；本步交付编号要求 2 的协议层（`src/wire` + `platforms/shared/prism_wire`）与编号要求 3 的同构层（`APP_KIND_WORKSPACE` + `VirtualHost` 三后端），尚待 `M-01.2` 补齐 `src/spine_native/` 与 `platforms/shared/prism_spine_bridge.{h,c}` C-ABI 扩展与 C11 工作台往返测试及草稿 PR 后再整体关闭 `M-01`（预期 `M-01` 完成后 `8 → 5`）。
- **下一步提案及理由**：验收者独立复验 `M-01.1` 通过后，按圈计划推进 **`M-01.2`**（扩展 `src/spine_native/` 与 `platforms/shared/prism_spine_bridge.{h,c}` 交互回调表 `prism_window_interaction_vtable_t` 与非重入状态/IME/工作台快照查询导出，在 `test_c11_roundtrip.c` 中回放与 `VirtualHost` 相同的 `APP_KIND_WORKSPACE` 确定性轨迹并断言逐字段一致、4K 光标闪烁 `< 1000 px²` 与零泄漏，推送分支并开启草稿 PR 取得三平台早期 CI 反馈，退休 `R-03`/`R-04`）。
- **复评或换量提案**：无（当前进度量、估算与决定均与实测吻合）。
- **向主 agent 提过的问题及回答**：无。
- **证据位置**：
  - `docs/native-ime-and-workspace-host/evidence/cycle-1/ci_full.txt`
  - `docs/native-ime-and-workspace-host/evidence/cycle-1/dag_and_boundary_check.txt`
