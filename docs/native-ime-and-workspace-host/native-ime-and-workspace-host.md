```text
status: 实现中
design-round: 0/3
cycle: 7/9
current-milestone: M-03
milestones: 2/3
risks: 6/6
progress: 未达成的编号要求项(down): 8, 8, 8, 5, 5, 5, 3, 1
reentries: 0
next-step: M-03.2: 合并最新 origin/main（git fetch origin && git merge --no-edit origin/main，不用 rebase），本地全门禁通过后推送并转正 PR #4（gh pr ready），确认最终提交在 GitHub Actions ubuntu-latest / macos-latest / windows-latest 三平台矩阵全绿后执行 gh pr merge native-ime-and-workspace-host --merge 合入 main，标 M-03 为待审交最终验收者在 origin/main 干净克隆上复验
```

# Q-05 设计文档：原生输入法闭环与高密度桌面工作台宿主集成

## 1. 背景与基线

- **任务基线**：
  - 工作区：隔离 worktree `/Users/draco/Work/fluxionlab/prism/native-ime-and-workspace-host`，分支 `native-ime-and-workspace-host`，起点提交 `8832106cb6311541a29607d3e9b400a4a6bdebb0`（与 `origin/main` 一致）。
  - 工具链与环境（证据：`evidence/d0/baseline_env_and_dag.txt`）：macOS arm64、`moon 0.1.20261207 (454d7df 2026-12-07)`、`Node v26.13.0`、`Apple clang 21.0.0`、`gh` 已登录（`evidence/d0/gh_status.txt`，`main` 最近三平台 CI 绿色通过）。
  - 只读上游工作树（零污染）：`.deps/delta`（`77b41bb`）、`.deps/layout`（`c36d709`）、`.deps/locus`（`bb7d918`），均 `dirty=0`。
- **基线门禁实测**（证据：`evidence/d0/baseline_ci.log`）：
  - `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` 全 7 步零警告通过，耗时 `13.7s`：
    - `moon test --target native`：`130/130` 通过；`js`：`127/127` 通过；`wasm-gc`：`127/127` 通过；
    - `spine_native.a`：`moonbit_init == 1`；
    - `C11_ROUNDTRIP_PASS tests=15 bytes_rc=59/59 runtime_clean=1`；
    - `MACOS_HOST_PASS tests=16 bytes_rc=99/99 runtime_clean=1`；
    - `WINDOWS_STATIC_OK`；`.deps/{delta,layout,locus}` 零污染。
- **当前缺口事实**：
  - `src/focus/`、`src/editor/`、`src/virtual/`、`src/widgets/` 已在 `Q-03` 与 `Q-04` 建成且全绿，但 `src/app/moon.pkg` 尚未导入它们（`evidence/d0/baseline_env_and_dag.txt`）。
  - `src/wire/` 仅支持定长 56 字节事件标签 `1..11`，尚无键盘、精确滚轮、指针取消、光标闪烁、IME 组合/提交/取消、剪贴板粘贴与工作台动作事件。
  - `src/spine_native/` 与 `platforms/shared/` 尚无同步 `TextLayoutQuery`（`caret_rect`/`selection_rects`/`hit_test_point`）、系统剪贴板、IME 选区/子串/候选框矩形、指针捕获状态与工作台快照查询通路。
  - `platforms/macos/` 尚无 CoreText 同步布局查询、`NSTextInputClient`、`NSPasteboard`、键盘与滚轮桥接；`platforms/windows/` 尚无 DirectWrite 同步布局查询、Win32 键盘、`WM_IME_*`（可注入 IMM32 薄层）、`SetCapture`/`WM_CAPTURECHANGED`、`TrackMouseEvent(TME_LEAVE)`、滚轮与 `CF_UNICODETEXT` 剪贴板桥接。

## 2. 目标与完成定义

逐项对应 Task 的 3 条核心目标与 8 条编号要求（全部为 **A 类**，残余容忍 `0`，无取舍）：

| Task 条目 | 确立方式 | 承重 | 对应里程碑 |
|---|---|---|---|
| **核心目标 1**（全栈聚合与三端工作台回放一致、100k 行窗口化上界） | 同构三后端测试 + C11 / macOS / Windows 工作台确定性轨迹回放逐字段快照比对 + 存活作用域/节点/塑形数上界断言 | 承重 | M-01, M-02, M-03 |
| **核心目标 2**（macOS `NSTextInputClient` & Windows `IMM32` 输入法、剪贴板、4K `< 1000 px²` 微脏区） | `scripts/test-native-hosts.sh` 驱动双端真实原生 IME 序列、像素回读（组合下划线）、滚动/DPI 候选窗坐标、重排/离屏不丢组合态、Emoji/剪贴板/撤销与 4K 光标闪烁面积断言 | 承重 | M-02, M-03 |
| **核心目标 3**（鼠标捕获、5 光标切换、严格零泄漏销毁与三平台 CI 合入 `main`） | 双端分栏越界拖拽、`Tab`/`FocusTrap`、静止指针滚轮 `IBeam`↔`PointingHand`、销毁清零诊断 + GitHub Actions 三平台矩阵全绿 + `origin/main` 干净克隆复验 | 承重 | M-01, M-02, M-03 |
| 编号要求 1（单向无环包依赖与根包隔离） | `src/*/moon.pkg` DAG 检查、`scripts/ci.sh` 三后端编译与 `test-native-hosts.sh` 头文件扫描 + `moonbit_init == 1` | 核心目标 1 | M-01..M-03 |
| 编号要求 2（协议与 C-ABI 扩展） | `src/wire/` 正负边界单测 + C11 `-std=c11 -Wall -Wextra -Werror` 与 MSVC `-std:c11 -W4 -WX` 往返与 `#borrow`/`moonbit_decref` 计数平衡 | 核心目标 1、2、3 | M-01 |
| 编号要求 3（高密度工作台组件与统一快照） | `APP_KIND_WORKSPACE`（`SplitPane` + `VirtualTree` + 100k `VirtualTable` + `TextEditorView` + `ContextMenu` + 模态 `FocusTrap` + 状态栏）在四端执行同一轨迹比对快照 | 核心目标 1 | M-01, M-02, M-03 |
| 编号要求 4（CoreText / DirectWrite 同步布局查询） | 零重塑形 `caret_rect`/`selection_rects`/`hit_test_point` 实测（含 CJK 与 Emoji 代理对、macOS Y-flip 对齐） | 核心目标 2 | M-02, M-03 |
| 编号要求 5（macOS 原生外骨骼接入） | `PrismHostView <NSTextInputClient>`、屏幕坐标换算、`keyDown:`/`scrollWheel:`/`NSPasteboard`/5 种 `NSCursor`/拖拽与 `mouseExited:` 实测 | 核心目标 2、3 | M-02 |
| 编号要求 6（Windows 原生外骨骼接入） | `prism_win_wndproc` 键盘、可注入 `imm32.lib` 薄层与物理 DPI `ImmSetCandidateWindow`、`SetCapture`/`WM_CAPTURECHANGED`、`TrackMouseEvent(TME_LEAVE)`、滚轮、5 光标与 `CF_UNICODETEXT` 实测 | 核心目标 2、3 | M-03 |
| 编号要求 7（双端综合实测与零泄漏） | `test_c11_roundtrip.c`、`test_macos_host.m`、`test_windows_host.cpp`、`scripts/test-native-hosts.sh` 固化全部 6 组断言 | 核心目标 2、3 | M-01, M-02, M-03 |
| 编号要求 8（三平台 CI 全绿与 PR 合入 `main`） | 合并 `origin/main` + PR + GitHub Actions `ubuntu-latest`/`macos-latest`/`windows-latest` 全绿 + `gh pr merge --merge` + `origin/main` 干净克隆独立复验 | 核心目标 1、2、3 | M-03 |

**完成定义**：全部 3 份核心目标验收契约通过，全部 6 条风险退休（`6/6`），全部 3 个里程碑 `已完成`（`3/3`），且分支已通过三平台 CI 合入 `origin/main` 并在干净克隆上复验无误。

## 3. 决定登记

- **D-01（向后兼容的 8 字节对齐上行 `HostEvent` 变长扩展）**
  - **结论**：保留 `HOST_EVENT_MAGIC`（`0x454D5250`）、`PROTOCOL_VERSION = 1`、既有标签 `1..11`（严格 56 字节）与 `FrameCommit` 40 字节头（`FRAME_FLAGS_VALID_MASK = 7`）零改动；利用偏移 `12` 已有 `declared_len` 字段扩展新标签 `12..22`：
    - `12 = PointerWheel`（定长 64 字节：`pointer_id`、`modifiers`、`x`、`y`、`delta_x`、`delta_y`）；
    - `13 = PointerCancel`、`14 = CaretBlinkTick`、`18 = ImeUnmarkText`、`19 = ImeCancelComposition`、`21 = WorkspaceAction`（定长 56 字节）；
    - `15 = KeyEvent`（`key_kind`, `key_code_tag`, `key_arg`, `modifiers`, `utf16_len` + UTF-16 LE 载荷）、`16 = ImeSetMarkedText`（`sub_sel_start`, `sub_sel_len`, `rep_start`, `rep_len`, `utf16_len` + UTF-16 LE 载荷）、`17 = ImeUpdateComposition`（`cursor_pos`, `utf16_len` + UTF-16 LE 载荷）、`20 = ImeInsertText`（`rep_start`, `rep_len`, `utf16_len` + UTF-16 LE 载荷）、`22 = ClipboardPaste`（`utf16_len` + UTF-16 LE 载荷），总长严格 `align8(56 + utf16_len * 2)`，尾部 0..7 填充字节严格校验为 `0`。
  - **理由**：`src/wire/wire_test.mbt` 与 `test_c11_roundtrip.c` 严格锁定标签 `1..11` 的 56 字节长度与 `FrameCommit` 标志位掩码 `7`；基于 `declared_len` 按标签校验既 100% 兼容既有契约，又可直接沿用 `prism_bridge_window_dispatch_raw_event_bytes` 的 `moonbit_make_bytes_raw` + `#borrow` + `moonbit_decref` 通道。
  - **证据**：`src/wire/codec.mbt`、`src/wire/wire_test.mbt`、`platforms/shared/prism_wire.c`。
  - **被否替代方案**：升级 `PROTOCOL_VERSION = 2` 或把所有事件强行塞入定长 256 字节包（会破坏既有 Q-01/Q-02 协议单测并截断长剪贴板/组合文本）。
  - **返工后果**：若编解码偏移或对齐填充有误，需同步修改 `src/wire/` 与 `platforms/shared/prism_wire.{h,c}`，在 M-01 即被 C11 往返与负向测试拦截。

- **D-02（`AppSession` 单向聚合、单一 `CursorRegistry` 与非冗余 4K 微脏区帧管线）**
  - **结论**：`src/app/moon.pkg` 单向引入 `focus`/`editor`/`virtual`/`widgets`；`AppCore` 以 `@widgets.CursorRegistry` 替代原有独立 `node_cursors` Map 作为全窗口唯一光标权威，并持有 `@focus.FocusManager`（支持 `PlatformKind::MacOS` / `Windows`）、已注册 `TextEditorView` 列表、可委托 `&@layout.TextLayoutQuery` 与剪贴板读写委托。`render_frame_wire` 仅在 `patch_count > 0` 或编辑器状态标记视觉脏时调用 `sync_visuals()`（`CaretBlinkTick` 仅调用 `toggle_caret_blink()` 翻转 `scene_caret` 可见性，零布局求解、零文本重测量）；并在 `patch_count > 0 || recomputed_nodes > 0` 时调用 `router.sync_hover(scene)`，确保纯 `W_children` 滚轮位移立即更新静止指针悬停与光标。`destroy_wire` 释放 `FocusManager` 并将 `focus_clean` 纳入 `SessionDiagnostics::is_window_strictly_clean()`。
  - **理由**：彻底消除光标多副本漂移、避免滚轮位移漏触发 `sync_hover`（`src/app/session.mbt:489` 原仅检查 `patch_count > 0`），并保障 4K 视口光标闪烁严格 `< 1000 px²`。
  - **证据**：`evidence/d0/baseline_env_and_dag.txt`、`src/app/session.mbt`、`src/editor/view.mbt:789-809`。
  - **被否替代方案**：在工作台内维护第二套光标表或每帧无条件调用 `sync_visuals()`（会引入多副本漂移或破坏闪烁帧零冗余不变量）。
  - **返工后果**：若帧管线钩子顺序有误，M-01 的 `VirtualHost` 与 4K 闪烁测试会直接报错。

- **D-03（C-ABI 可选交互回调表与派发后非重入状态查询）**
  - **结论**：保留 `prism_window_host_vtable_t`（ABI v2）不变，新增可选注册的 `prism_window_interaction_vtable_t`（v1，按 64 位 `window_handle` 在 `prism_spine_bridge` 路由）：同步 `caret_rect`/`selection_rects`/`hit_test_point` 回调与 `clipboard_write_utf16`/`clipboard_read_utf16` 回调。新增非回调期纯查询/配置导出符号：`prism_window_set_platform`、`prism_window_query_interaction_state`（含 `has_pointer_capture`、IME 标记/选区/候选框世界矩形）、`prism_window_query_ime_rect_for_range`、`prism_window_query_ime_substring`、`prism_window_query_workspace_snapshot`。宿主在事件派发返回、退出 `in_host_callback` 之后根据 `has_pointer_capture` 同步调用 `SetCapture`/`ReleaseCapture`。
  - **理由**：`TextEditorView` 命中测试与视觉同步必须在事件/帧内同步调用 `TextLayoutQuery`，而 Windows `SetCapture` 可能同步触发 `WM_CAPTURECHANGED` 重入 `WndProc`；分离「同步纯数据查询回调」与「派发后宿主 OS 状态同步」可从结构上根除重入死锁与 ABI 破坏。
  - **证据**：`src/spine_native/spine_abi.h`、`src/spine_native/spine_stub.c`、`src/editor/view.mbt:1026-1524`。
  - **被否替代方案**：在 `on_frame_commit` 内直接调 `SetCapture` 或破坏性修改 v2 vtable 结构体大小（会导致 `PRISM_ERR_REENTRANCY` 或破坏 Q-02 测试）。
  - **返工后果**：影响 `spine_abi.h`、`spine_stub.c` 与双端桥接层，在 M-01 结束前完成锁定。

- **D-04（高密度工作台业务根 `APP_KIND_WORKSPACE = 4` 与确定性回放轨迹）**
  - **结论**：在 `src/app/` 新增内置业务根 `APP_KIND_WORKSPACE = 4`：水平 `SplitPane`（左 `VirtualTree` 可折叠导航树，右嵌套 `ScrollView` + `100,000` 行 `VirtualTable`，含嵌入式自绘 `TextEditorView` 单元格/编辑区与 `PointingHand` 动作按钮单元格、右键 `ContextMenu`、带 `FocusTrap` 模态确认弹窗及底部状态栏）。活动编辑行获焦或处于 IME 组合态时自动 `pin_key` 保活，滚出视口再滚回及同 key `Reorder` 时零销毁重建；提供固定共享的确定性事件轨迹规范（覆盖分栏跨界拖拽、100k 行滚动、静止指针滚轮 `IBeam`↔`PointingHand`、`Tab`/模态 `FocusTrap`、右键菜单打开/选择、嵌套滚动内中文 IME 组合/重排/离屏滚回/提交、Emoji 代理对、剪贴板复制粘贴、`Primary+Z` 撤销及 4K 光标闪烁），由 `VirtualHost`、C11、macOS 与 Windows 宿主共同执行并比对 `WorkspaceSnapshot`。
  - **理由**：满足核心目标 1–3 与验收约束 1–3 的全量可观测断言且避免四端各自构造不兼容测试夹具。
  - **证据**：`src/virtual/pkg.generated.mbti`、`src/widgets/pkg.generated.mbti`、`src/editor/pkg.generated.mbti`、`src/focus/pkg.generated.mbti`。
  - **被否替代方案**：拆分多个零散样例根各自测试单个控件（无法验证分栏+虚拟表格+自绘 IME+焦点陷阱+光标切换的真实复合交互）。
  - **返工后果**：若工作台坐标布局不稳定导致跨平台命中偏差，M-01 固定确定性坐标几何并在 M-02/M-03 复用同一坐标查询接口即可规避。

- **D-05（macOS `NSTextInputClient` 坐标换算、CoreText 零重塑形查询与 `NSPasteboard` 隔离）**
  - **结论**：`prism_macos_text.m` 在缓存的 `CTFrameRef` + 行数组上直接以 `CTLineGetOffsetForStringIndex`/`CTLineGetStringIndexForPosition` 实现 `caret_rect`/`selection_rects`/`hit_test_point`（Y 轴翻转为左上角 `+Y` 向下）；`PrismHostView` 遵循 `<NSTextInputClient>`，在 `firstRectForCharacterRange:actualRange:` 中经 `[view convertRect:worldRect toView:nil]` + `[window convertRectToScreen:winRect]` 换算为 macOS 屏幕左下角坐标；`PrismHostWindow` 强制 `[window setReleasedWhenClosed:NO]`（消除 ARC 双释放崩溃）；剪贴板支持真实 `[NSPasteboard generalPasteboard]` 并在测试配置中支持真实 `[NSPasteboard pasteboardWithUniqueName]`（销毁时 `releaseGlobally`）。
  - **理由**：`d0` 最小实验（`evidence/d0/macos_ime_coord_probe.txt`）已实测验证上述三项在无头 macOS 下精确成立，且使用独立命名 `NSPasteboard` 既运行 100% 真实 AppKit 剪贴板栈，又不污染本机剪贴板或引入并发竞态。
  - **证据**：`evidence/d0/macos_ime_coord_probe.txt`。
  - **被否替代方案**：无头测试绕过 `NSPasteboard` 用纯内存 mock，或手写数学公式绕过 `NSWindow::convertRectToScreen:`（会漏掉真实窗口原点与标题栏坐标系验证）。
  - **返工后果**：仅局限于 `platforms/macos/`，M-02 独立实测关闭。

- **D-06（Windows DirectWrite 查询、可注入 `imm32.lib` 薄层与无头 CI 实测策略）**
  - **结论**：`prism_windows_text.cpp` 直接在缓存的 `IDWriteTextLayout` 上以 `HitTestTextPosition`/`HitTestTextRange`/`HitTestPoint` 实现 `TextLayoutQuery`；`prism_windows_host.cpp` 封装轻量 `prism_win_imm_ops_t` 函数表（默认绑定真实 `imm32.lib` 的 `ImmGetContext`/`ImmReleaseContext`/`ImmGetCompositionStringW`/`ImmSetCandidateWindow`，在 `scripts/test-native-hosts.sh` 的 `WIN_SYS_LIBS` 中添加 `imm32.lib`；无头 CI 测试可注入组合串表并截获 `ImmSetCandidateWindow` 的物理 DPI `CANDIDATEFORM` 坐标，驱动真实 `SendMessageW(hwnd, WM_IME_STARTCOMPOSITION / WM_IME_COMPOSITION / WM_IME_ENDCOMPOSITION, ...)`）；`CF_UNICODETEXT` 剪贴板默认走真实 `OpenClipboard`/`EmptyClipboard`/`SetClipboardData`/`GetClipboardData`（加有界重试防无头环境瞬时锁冲突）；本机 macOS 静态检查器扩展覆盖 Q-05 新增 Win32/IMM32/DirectWrite 符号，最终由 `windows-latest` CI 实测闭环。
  - **理由**：完全契合 `docs/desktop-architecture-overview.md` §4.2 与 Task 编号要求 6，既保证生产路径 100% 走真实 Win32 IMM32 + `CF_UNICODETEXT`，又确保无交互中文桌面登录的 `en-US` `windows-latest` CI 100% 确定性通过。
  - **证据**：`scripts/test-native-hosts.sh:366-369`、`platforms/windows/prism_windows_text.cpp`、`docs/desktop-architecture-overview.md` §4.2。
  - **被否替代方案**：在无头 CI 跳过 Windows IME 测试或强依赖交互式中文输入法切换（违反零跳过与可重复 CI 铁律）。
  - **返工后果**：MSVC 编译/链接或 Win32 消息差异将在 M-01 末/M-03 经 GitHub Actions `windows-latest` 实测暴露并当步修正。

## 4. 风险清单

| 编号 | 不确定的量 | 依赖它的决定 | 状态 | 消除方式与分支 |
|---|---|---|---|---|
| **R-01** | `src/focus`、`src/editor`、`src/virtual`、`src/widgets` 并入 `src/app` 后是否严格无环且与 `Q-01/Q-02` 根包/三后端零冲突 | D-02 | **已退休（立项期）** | `evidence/d0/baseline_env_and_dag.txt` 已核验四个包均零依赖 `app`/`*_native`，`src/moon.pkg` 零 native 依赖；立项期实测关闭。 |
| **R-02** | macOS 无头环境下 `NSTextInputClient`、`NSWindow convertRectToScreen:`（flipped view Y-flip）、`CoreText` UTF-16 CJK+Emoji 索引及 `NSPasteboard` 是否可用且无 ARC 崩溃 | D-05 | **已退休（立项期）** | `evidence/d0/macos_ime_coord_probe.txt` 已编译运行真实 AppKit+CoreText 探针证实：`releasedWhenClosed=NO` 防 ARC 双释放、`convertRectToScreen:` 精确翻转 Y、`CTLineGetOffsetForStringIndex` 1:1 映射 UTF-16、`NSPasteboard` 往返通过。 |
| **R-03** | 变长 UTF-16 `HostEvent` 与同步 `TextLayoutQuery`/剪贴板 C-ABI 扩展是否 100% 兼容 `Q-01/Q-02` 全部 15 项 C11 与 16 项 macOS 回归、且在 MSVC `-std:c11 -W4 -WX` 下零警告 | D-01, D-03 | **已退休（M-01）** | `M-01` 已于草稿 PR `#4`（Run `49556564375` & `49562319908`）实测关闭：`ubuntu-latest`/`macos-latest`/`windows-latest`（MSVC `-std:c11 -W4 -WX`）三平台全绿零警告，`C11 tests=19`、`MACOS tests=16`、`WINDOWS tests=16` 全部通过（证据：`evidence/cycle-3/acceptance_verify.txt`）。 |
| **R-04** | `100,000` 行 `VirtualTable` + 嵌入式 `TextEditorView` 在 `AppSession` 统一帧管线下，是否满足常数存活上界、IME 组合期间同 key `Reorder` / 离屏滚回不丢状态，以及 4K 视口光标闪烁 `< 1000 px²` & `text_measure_calls == 0` | D-02, D-04 | **已退休（M-01）** | `M-01` 已在 `VirtualHost`（`native`/`js`/`wasm-gc`）与 `test_c11_roundtrip.c`（Test 18–19，含 ASan+UBSan）实测关闭：100k 行常数存活上界、IME 组合重排/离屏保活、4K `< 1000 px²` & `text_measure_calls == 0` 与销毁全链路清零全部验证通过（证据：`evidence/cycle-3/acceptance_verify.txt`）。 |
| **R-05** | CoreText 多行/单行 `caret_rect`/`selection_rects`/`hit_test_point` 在 CJK + 四字节 Emoji 代理对 + 嵌套滚动 + Retina DPI 下是否与 `NSTextInputClient` 下划线像素和 `firstRectForCharacterRange:` 严格重合 | D-05 | **已退休（M-02）** | `M-02` 已在 `test_macos_host.m`（Test 17–24，含 `AUTO/Metal` 与 `CG-fallback` 双后端与 ASan+UBSan）及独立对抗探针实测关闭：零 CoreText 重塑形、CJK/Emoji 代理对不劈裂、离屏下划线像素（`1x=84/56`、`2x=336`、提交后 `0`）与滚动/Retina `2.0x`/`1.25x` 左下角屏幕坐标严格重合、4K 闪烁 `28.0 px² < 1000 px²` & `ct_live == 0`（证据：`evidence/cycle-6/acceptance_verify.txt`）。 |
| **R-06** | `windows-latest`（`en-US` 无头 MSVC + `imm32.lib` + DirectWrite + D2D/WARP）上 `WM_IME_*` 可注入薄层、`SetCapture`/`WM_CAPTURECHANGED`、`TrackMouseEvent(TME_LEAVE)`、`CF_UNICODETEXT` 与 4K WARP 光标闪烁 `< 1000 px²` 是否一次全绿 | D-06 | **已退休（M-03.1）** | `M-03.1` 已于草稿 PR `#4`（Run `49581187704`，Job `152722027627`，提交 `db04803`）实测关闭：MSVC `-std:c11/-std:c++17 -MT -W4 -WX` + `imm32.lib` 零警告，`C11_ROUNDTRIP_PASS tests=19`、`WINDOWS_HOST_PASS tests=24 bytes_rc=249/249 runtime_clean=1`、真实 OS `CF_UNICODETEXT`（`os_clip=3/5`）、`AUTO` 与 `D3D11-WARP` 下划线像素 `1x=108`/`2x=432`、4K WARP 光标闪烁 `37.2 px² < 1000 px²` & `0` 重测、`dw_live == 0`（证据：`evidence/cycle-7/acceptance_verify.txt`）。 |

## 5. 验收契约

本任务 3 条核心目标均为 **A 类**，残余容忍均为 **`0`**。

### 契约 C-01（对应核心目标 1：全栈工作台聚合、十万行窗口化上界与四端确定性回放一致）
- **适用条件与结束依据**：每次 `src/wire/`、`src/app/`、`src/spine_native/` 或宿主回放改动后运行；当 `native`/`js`/`wasm-gc`、C11、macOS、Windows 四端工作台回放全部字段一致且 `100,000` 行存活计数满足 `window + overscan + pinned` 常数上界、零警告全绿时结束。
- **人口的权威来源**：仓库 `src/**/moon.pkg` 全部包（`scripts/ci.sh` 自动枚举 `find ./src -name "moon.pkg"`）、`platforms/shared/` 全部 C11 源文件、`platforms/macos/` 与 `platforms/windows/` 宿主回放用例。
- **信任基**：MoonBit 1.0 工具链（`moon fmt --check`、`moon info`、`moon check --deny-warn`、`moon test`、`moon build`）、Clang / MSVC 编译器（`-Werror` / `-WX`）、`scripts/ci.sh` 与 GitHub Actions 三平台运行器。
- **未知即失败**：任一包未编译、任一未识别事件标签/协议错误码、任一快照字段缺失或 `0` 测试输出均判失败（`test-native-hosts.sh` 强制校验 `C11_ROUNDTRIP_PASS`/`MACOS_HOST_PASS`/`WINDOWS_HOST_PASS`）。
- **残余容忍**：`0`（抄录自 Task「价值判断」）。
- **资格化方式**：正向运行 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh`；负向验证包括畸形/越界/非零填充变长事件包被 MoonBit 与 C11 双方严格拒绝、`PRISM_WINDOWS=required` 在 macOS 上返回非零退出码、以及 `scripts/test-native-host-gate.sh` 错误传播自测。
- **立项切片实测（`d=0`）**：运行 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh`（证据：`evidence/d0/baseline_ci.log`），基线通过 `130` native / `127` js / `127` wasm-gc / `15` C11 / `16` macOS，失败 `0`，未知 `0`；单位成本（全量本地 CI 7 步）：`13.7s`（对 `Q-05` 新增 8 项编号要求当前待完成 `8`）。

### 契约 C-02（对应核心目标 2：双端真实原生 IME、剪贴板与 4K 光标微脏区闭环）
- **适用条件与结束依据**：M-02（macOS）与 M-03（Windows）原生宿主改动后运行；当双端均通过 ① 组合下划线离屏像素与滚动/DPI 候选窗坐标、② 组合期重排与离屏滚回零丢态、③ 候选词提交/Emoji 代理对/剪贴板/`Cmd+Z` vs `Ctrl+Z` 撤销一致、④ 4K 视口光标闪烁 `< 1000 px²` 且 `text_measure_calls == 0`，且零 `NSTextField`/Win32 `EDIT` 偷换时结束。
- **人口的权威来源**：`platforms/macos/{prism_macos_text,prism_macos_host,test_macos_host}.{h,m}`、`platforms/windows/{prism_windows_text,prism_windows_host,test_windows_host}.{h,cpp}`、`scripts/test-native-hosts.sh` 静态与运行时门禁。
- **信任基**：Apple AppKit/CoreText/Metal/CoreGraphics SDK、Microsoft Win32/IMM32/DirectWrite/Direct2D/D3D11(WARP) SDK、`scripts/test-native-hosts.sh`。
- **未知即失败**：任一 `required` 平台缺符号、缺测试、返回非法坐标（`NaN`/未随滚动变化）、像素回读无下划线变化或重绘面积 `>= 1000 px²` 均判失败。
- **残余容忍**：`0`（抄录自 Task「价值判断」）。
- **资格化方式**：本机运行 `PRISM_MACOS=required bash scripts/test-native-hosts.sh` 与非 Windows 静态边界检查（含负向注入测试）；Windows 端在 GitHub Actions `windows-latest` 运行 `PRISM_WINDOWS=required bash scripts/ci.sh`。
- **立项切片实测（`d=0`）**：本机 `evidence/d0/macos_ime_coord_probe.txt`（实测耗时 `< 1s`）验证 CoreText UTF-16 CJK+Emoji 定位、`NSWindow convertRectToScreen:` Y-flip 与 `NSPasteboard` 往返通过；基线 `test_macos_host` 16/16 与 `WINDOWS_STATIC_OK` 通过（`evidence/d0/baseline_ci.log`，原生宿主段耗时 `~6s`）。

### 契约 C-03（对应核心目标 3：指针捕获、5 光标切换、零泄漏销毁与三平台 CI 合入 `main`）
- **适用条件与结束依据**：每个里程碑验收及最终 PR 合入前/后运行；当拖拽分栏越界松开、`Tab`/模态 `FocusTrap`、滚轮静止指针 `IBeam`↔`PointingHand`、关闭窗口全链路零泄漏（`is_clean()` + `is_strictly_clean()` + `ct_live == 0` + `dw_live == 0` + `bytes_rc` 配平）在双端实测通过，且 PR 经 `ubuntu-latest`/`macos-latest`/`windows-latest` 三平台 CI 全绿合入 `main` 并在 `origin/main` 干净克隆复验全绿时结束。
- **人口的权威来源**：全仓 `git diff origin/main...HEAD`、GitHub Actions `.github/workflows/ci.yml` 三平台矩阵作业及 `origin/main` 干净克隆。
- **信任基**：GitHub Actions 标准三平台运行器、`gh` CLI、`scripts/ci.sh`。
- **未知即失败**：任一 CI 矩阵作业非 `success`、任一平台泄漏计数 `> 0`、或 `.deps/*` 存在未清理改动均判失败。
- **残余容忍**：`0`（抄录自 Task「价值判断」）。
- **资格化方式**：干净克隆（`_build/verify-cycle-<c>`）运行 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` + 负向 `PRISM_WINDOWS=required` 退出码校验 + `gh run view <run-id>` 三平台日志核验。
- **立项切片实测（`d=0`）**：`evidence/d0/baseline_ci.log` 验证本地全门禁 `13.7s` 且 `ct_live=0`、`bytes_rc=59/59 & 99/99`、`runtime_clean=1`；`evidence/d0/gh_status.txt` 验证远端 `main` 三平台 CI 运行耗时 `~6.4m`。

## 6. 圈计划

| 里程碑 | 状态 | 前置 | 覆盖编号要求 | 退休风险 | 进度量 | 估算圈数 |
|---|---|---|---|---|---|---|
| **M-01**（竖切：协议 + `AppSession` 工作台聚合 + C-ABI 交互桥接 + C11 往返与草稿 PR 早期 CI） | `已完成` | 无 | 1, 2, 3, 7(C11) | R-03, R-04 | `未达成的编号要求项(down)`（8→5） | 3 圈（2 主步 + 1 修复余量） |
| **M-02**（macOS 原生外骨骼：CoreText 查询 + `NSTextInputClient` + `NSPasteboard` + 4K 微脏区/捕获得分实测） | `已完成` | M-01 | 1, 3(macOS), 4(macOS), 5, 7(macOS) | R-05 | `未达成的编号要求项(down)`（5→3） | 3 圈（2 主步 + 1 修复余量） |
| **M-03**（Windows 原生外骨骼：DirectWrite 查询 + Win32 IMM32 薄层 + `CF_UNICODETEXT` + 三平台 CI 合入 `main`） | `待审` | M-02 | 1, 3(Win), 4(Win), 6, 7(Win), 8 | R-06 | `未达成的编号要求项(down)`（3→0） | 3 圈（2 主步 + 1 修复余量） |

### 里程碑详情与初始步划分

#### M-01：竖切——扩展协议、`AppSession` 工作台聚合与 C-ABI/C11 闭环
- **可观察结果**：`src/wire/` 与 `platforms/shared/prism_wire.{h,c}` 完整支持键鼠/滚轮/取消/闪烁/IME/剪贴板/工作台事件；`src/app/` 无环聚合 `@focus`/`@editor`/`@virtual`/`@widgets` 并交付 `APP_KIND_WORKSPACE`（`100,000` 行窗口化可编辑表格 + `SplitPane` + `VirtualTree` + `ContextMenu` + 模态 `FocusTrap` + 状态栏）；`src/spine_native/` 与 `platforms/shared/prism_spine_bridge.{h,c}` 打通同步 `TextLayoutQuery`、剪贴板、IME 选区/子串/候选框矩形与工作台快照查询；`VirtualHost`（`native`/`js`/`wasm-gc`）与 `test_c11_roundtrip.c` 在同一确定性轨迹上快照逐字段一致且严格零泄漏；推送分支并开启草稿 PR 验证早期三平台编译反馈。
- **验收命令**：`PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh`（全 7 步零警告、`native`/`js`/`wasm-gc`、`C11_ROUNDTRIP_PASS`、`MACOS_HOST_PASS`、`WINDOWS_STATIC_OK`、`.deps/*` 零污染）。
- **量反映不了的完成条件**：`100,000` 行下存活 `OwnerScope`/布局/场景/塑形数常数上界；4K 视口光标闪烁 `< 1000 px²` 且 `text_measure_calls == 0`；既有 `Q-01/Q-02` 全部回归零修改通过。
- **初始步划分**：
  - `M-01.1`：`src/wire/` + `platforms/shared/prism_wire.{h,c}` 变长协议扩展（含负向越界/非零填充/NaN 测试）+ `src/app/` 聚合 `@focus`/`@editor`/`@virtual`/`@widgets`、统一 `CursorRegistry`、实现 `APP_KIND_WORKSPACE` 100k 行工作台与 `VirtualHost` 全量确定性回放测试（三后端全绿）。
  - `M-01.2`：`src/spine_native/`（`spine_abi.h`/`spine_stub.c`/`spine_native.mbt`）与 `platforms/shared/prism_spine_bridge.{h,c}` 交互回调表与非重入查询扩展 + `test_c11_roundtrip.c` 工作台轨迹回放一致/IME/剪贴板/捕获/4K 闪烁/零泄漏测试 + 推送分支并开草稿 PR。

#### M-02：macOS 原生外骨骼实测闭环
- **可观察结果**：CoreText 在缓存 `CTFrame`/`CTLine` 上零重塑形实现 `caret_rect`/`selection_rects`/`hit_test_point`；`PrismHostView` 完整实现 `<NSTextInputClient>`、`firstRectForCharacterRange:` 屏幕左下角坐标换算、`keyDown:`/`keyUp:`（`Cmd`）、`scrollWheel:`、`NSPasteboard`、跨界拖拽、`mouseExited:` 与 5 种 `NSCursor`；`test_macos_host.m` 实测全部验收约束 1–3（含组合下划线离屏像素、滚动/DPI 候选窗坐标、组合期重排与离屏滚回、Emoji 代理对、剪贴板、`Cmd+Z`、4K 光标闪烁 `< 1000 px²`、分栏越界拖拽、`Tab`/`FocusTrap`、滚轮静止指针 `IBeam`↔`PointingHand`、`ct_live == 0`）。
- **验收命令**：`PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh`（含 `MACOS_HOST_PASS` 及全部新增测试项）。
- **量反映不了的完成条件**：零 `NSTextField` 偷换；离屏像素回读证实组合下划线真实绘制且 4K 光标闪烁单帧重绘面积 `< 1000 px²` 且 `text_measure_calls == 0`。
- **初始步划分**：
  - `M-02.1`：实现 `platforms/macos/prism_macos_text.{h,m}` 同步 CoreText 查询与 `platforms/macos/prism_macos_host.{h,m}` 全套 `NSTextInputClient`、键盘、滚轮、`NSPasteboard`、捕获与 5 光标桥接。
  - `M-02.2`：扩展 `platforms/macos/test_macos_host.m` 完成工作台三端一致轨迹回放及全部 macOS IME/像素/4K 微脏区/分栏拖拽/焦点陷阱/光标切换/零泄漏实测，提交并标 `M-02` `待审`。

#### M-03：Windows 原生外骨骼、三平台 CI 全绿与 PR 合入 `main`
- **可观察结果**：DirectWrite 在缓存 `IDWriteTextLayout` 上实现零重塑形 `caret_rect`/`selection_rects`/`hit_test_point`；`prism_windows_host.cpp` 完整接入 Win32 键盘（`Ctrl`）、可注入 `imm32.lib` 薄层（真实 `WM_IME_STARTCOMPOSITION`/`WM_IME_COMPOSITION`/`WM_IME_ENDCOMPOSITION` 与 DPI 物理像素 `ImmSetCandidateWindow`）、`SetCapture`/`ReleaseCapture`/`WM_CAPTURECHANGED`、`TrackMouseEvent(TME_LEAVE)`、`WM_MOUSEWHEEL`/`WM_MOUSEHWHEEL`、5 种 `LoadCursorW` 与 `CF_UNICODETEXT` 剪贴板；`test_windows_host.cpp` 与 `scripts/test-native-hosts.sh`（链接 `imm32.lib` + 扩展非 Windows 静态检查）就绪；合并最新 `origin/main` 后通过 PR + GitHub Actions `ubuntu-latest`/`macos-latest`/`windows-latest` 三平台全绿合并至 `main`，并在 `origin/main` 干净克隆上复验通过。
- **验收命令**：本地 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh`、远端 GitHub Actions `ubuntu-latest` + `macos-latest` + `windows-latest` 全绿日志（`gh run watch --exit-status` / `gh run view --log`）、`gh pr merge native-ime-and-workspace-host --merge`，以及 `origin/main` 干净克隆复验。
- **量反映不了的完成条件**：零 Win32 `EDIT` 子窗口偷换；`windows-latest` 真实日志证实 `WINDOWS_HOST_PASS`、IMM32 组合下划线与 DPI 候选框坐标、重排/离屏不丢态、Emoji/`CF_UNICODETEXT`/`Ctrl+Z`、4K `< 1000 px²`、`dw_live == 0`、`bytes_rc` 配平且已合入 `origin/main`。
- **初始步划分**：
  - `M-03.1`：实现 `platforms/windows/prism_windows_text.{h,cpp}`、`platforms/windows/prism_windows_host.{h,cpp}`、`platforms/windows/test_windows_host.cpp` 与 `scripts/test-native-hosts.sh`（含 `imm32.lib` 与非 Windows 静态符号/边界校验），本地全门禁通过并推送草稿 PR 触发三平台实测。
  - `M-03.2`：合并最新 `origin/main`（`git fetch origin && git merge --no-edit origin/main`）、解决可能存在的 `windows-latest`/`ubuntu-latest` 实测反馈、转正 PR（`gh pr ready`）、确认三平台 CI 全绿后执行 `gh pr merge native-ime-and-workspace-host --merge`，标 `M-03` `待审` 交验收者在 `origin/main` 干净克隆上最终复验。

## 7. 估算与硬预算

- **单位成本依据**（取自本项目 `docs/split-and-virtual-table/retro.md` 与 `docs/window-dpi-and-recovery/retro.md` 实测值）：
  - 主实现工作者步中位墙钟：`15m`（含跨 C11/原生宿主的步骤约 `15–20m`）；
  - 单次验收退回后缺陷修复续用中位墙钟：`4–5m`；
  - 单圈独立验收（含干净克隆 + 本地 `13.7s` `ci.sh` + 对抗探针）中位墙钟：`5m`；
  - 远端三平台 GitHub Actions 单轮耗时：`~6–8m`（`evidence/d0/gh_status.txt` 实测 `6m22s`）。
- **总圈数估算**：`C = 9`（6 个主实现步 × `1.5` 系数，预留每个里程碑 1 圈对抗缺陷闭合余量；预计总活动墙钟约 `2.5–3.5 小时`；下一次核对点：`M-01` 完成验收后）。
- **硬预算**：
  - 外部付费验证上限：**`0 美元`**（来源：Task「价值判断」；当前已用量：`0 美元`）。
  - 圈数与墙钟无硬限额（超过 `C` 不触发停止，但进展显著偏离时按「何时复评」提请独立评审）。
