# 验收记录：native-ime-and-workspace-host

## 未闭合缺陷

无未闭合阻塞缺陷（当前里程碑 `M-02` 全部已发现缺陷卡片均已闭合，按规保留如下）：

### DEF-03（已闭合·`0e420c2`）
- **现象**：包含四字节 Emoji 代理对的字符串 `"A你好😀B"` 在折叠中代理区间 `[4, 4)` 上调用 `prism_macos_text_selection_rects` 曾返回 `count == 1`（误扩为 `[3, 5)`）而非 `0`。
- **根因机制与模块**：`状态模型缺维度 · platforms/macos`（`prism_macos_text_selection_rects` 未先区分折叠空区间 `start == end` 与非空区间）。
- **任务基线复现**：否（`M-02.1` 新建函数，基线 `8832106` 不存在）。
- **闭合验证（`cycle=5`）**：已在干净克隆 `0e420c2` 独立复现先红（回退至 `9c026b1` 报 `actual=1 expected=0`）后绿（`MACOS_HOST_PASS tests=19`），并经独立 ASan+UBSan 对抗探针覆盖 `"😀"` `INT32_MIN..INT32_MAX` 折叠区间（含 `NULL/0`）、越界空区间、`max_rects=0` 部分代理 `BUFFER_TOO_SMALL` 与多行跨行部分代理全绿（`docs/native-ime-and-workspace-host/evidence/cycle-5/acceptance_verify.txt`）。

### DEF-04（已闭合·`0e420c2`）
- **现象**：`PrismHostView::keyDown:` / `keyUp:` 在处理 AppKit `Ctrl+<key>` 事件（`characters` 为 ASCII 控制码 `0x03/0x08/0x09/0x0A/0x0D/0x19/0x1B/0x7F`、`charactersIgnoringModifiers` 为非空基础键）时曾无条件回退 `characters` 匹配特殊键，导致 `Ctrl+H` 误删字符、`Ctrl+C` 误确认关闭模态窗。
- **根因机制与模块**：`跨边界丢字段 · platforms/macos`（`macos_dispatch_ns_key_event` 跨 AppKit→Wire 边界用控制码覆盖非空基础键）。
- **任务基线复现**：否（`M-02.1` 新建代码，基线 `8832106` 不存在）。
- **闭合验证（`cycle=5`）**：已在干净克隆 `0e420c2` 独立复现先红（回退至 `9c026b1` 报 `actual=4 expected=5`）后绿（`Test 19` 覆盖全部 8 组碰撞键与正反对照特殊键/合成回退），并经独立 ASan+UBSan 对抗探针覆盖大写 `Ctrl+Shift+C/H/I/J/M/Y/{`（含 `keyDown`/`keyUp`）、`Ctrl+Space`、`Ctrl+A`、`kVK_ANSI_A (0x00)`、`Cmd+Z` 及双形态 `Shift+Tab` 全绿（`docs/native-ime-and-workspace-host/evidence/cycle-5/acceptance_verify.txt`）。

## 根因与范围

- **逃逸证明与类别（`M-02` 已闭合卡片汇总）**：`DEF-03` 与 `DEF-04` 均属 **B 用例不足**，已按同类一次处理分别补齐全部折叠/半代理边界（`Test 17`）与全部 8 组 `Ctrl+<key>` 控制码碰撞 + 真实特殊键对照矩阵（`Test 19`）。
- **复现与复发判断**：`DEF-03`（`状态模型缺维度 · platforms/macos`）与 `DEF-04`（`跨边界丢字段 · platforms/macos`）均为本里程碑首例，无复发，无待执行的结构性修改。
- **阻塞判断**：当前无阻塞缺陷，`M-02.1` 接受通过；`M-02` 保持 `开放`，进入 `M-02.2`。

## 下一步要达成的结果

- **所属里程碑与步**：`M-02` / `M-02.2`（完成本步且全部 `M-02` 验收命令与契约全绿、自查通过后，将 `M-02` 标为 `待审`）
- **要成立的不变量**：
  1. **三端一致工作台确定性轨迹回放（核心目标 1 / 编号要求 3、7）**：
     - 在 `platforms/macos/test_macos_host.m` 上于 `APP_KIND_WORKSPACE` 回放与 `VirtualHost`（`src/app/`）及 `test_c11_roundtrip.c`（Test 18）相同的确定性事件轨迹，逐字段断言最终业务状态、焦点身份、文本内容、UTF-16 选区、组合串、光标类型及 `100,000` 行窗口化存活计数上界（`owner_scopes`、布局节点、场景节点、塑形段落数严格受常数上界约束）完全一致。
  2. **macOS 原生 IME、像素下划线、滚动/DPI 候选窗坐标、重排/离屏保活、Emoji/剪贴板/`Cmd+Z`（核心目标 2 / 编号要求 4、5、7，退休 `R-05`）**：
     - ① 在嵌套滚动容器内的自绘编辑框中驱动真实 `<NSTextInputClient>` 中文组合串输入（`setMarkedText:selectedRange:replacementRange:`），通过离屏持久背板像素回读证实组合下划线真实绘制在文本底部像素行（与未组合帧存在确定性非零像素差异），并验证 `firstRectForCharacterRange:actualRange:` 返回的 macOS 屏幕左下角坐标随外层滚动偏移与 Retina 2x DPI 精确平移、且 `measure_calls` 增量 `== 0`；
     - ② 组合进行中发生列表同 key `Reorder` 及焦点行滚出视口再滚回时，组合串、选区、光标与焦点零丢失不断词零吞词；
     - ③ 经 `insertText:replacementRange:` 提交中文候选词、四字节 Emoji 代理对输入（不劈裂）、真实 `NSPasteboard`（独立命名隔离）复制粘贴与 `Cmd+Z` 撤销，结果与 `VirtualHost` / C11 完全一致；
     - ④ 4K 视口（`3840 × 2160`）下仅驱动 `CaretBlinkTick` 光标闪烁时，单帧重绘脏区面积严格 `< 1000 px²` 且 CoreText `measure_calls` 增量为 `0`。
  3. **跨界拖拽、焦点陷阱、滚轮静止指针光标切换与零泄漏销毁（核心目标 3 / 编号要求 5、7）**：
     - 实测经真实 AppKit 事件拖拽分栏分割条移出窗口边界（含负坐标）再松开后准确更新分栏比例并安全释放捕获；`Tab` 遍历焦点环与模态弹窗 `FocusTrap` 严格拦截焦点在模态内循环；滚轮滚动下静止鼠标触发 `IBeam` ↔ `PointingHand` 实时 `NSCursor` 切换及 `mouseExited:` 悬停清空；
     - 全部测试关闭销毁后 `@delta`/`@layout`/`@focus` `is_clean()`、`@locus` 场景图与指针路由 `is_strictly_clean()`、CoreText `ct_live_count == 0`、`prism_text_pool` 泄漏 `0`、C11 `bytes_alloc_count == bytes_decref_count`、`live_bytes_count == 0` 且零 `NSTextField`/`NSTextView` 引用。
- **输入范围与判定标准**：
  - 所有上述 ①–④ 及工作台回放、跨界拖拽、焦点陷阱、滚轮光标切换与销毁清零断言固化于 `platforms/macos/test_macos_host.m`，由 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` 自动执行并验证 `MACOS_HOST_PASS`、`ct_live=0`、`bytes_rc` 配平与 `runtime_clean=1`；
  - 同时验证 ASan+UBSan 编译运行 `test_macos_host.m` 零错误零泄漏，且不修改 `src/focus/`、`src/editor/`、`src/virtual/`、`src/widgets/` 引入反向依赖或破坏任何既有测试。
- **本步完成条件**：
  1. 扩展 `platforms/macos/test_macos_host.m` 固化 `M-02` 全部端到端实测项（含像素回读与数值断言）；如实测暴露 `platforms/macos/` 边角问题，在本步内一并修复并按先红后绿留证。
  2. 运行完整 `M-02` 验收命令：`PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh`（全 7 步零警告）、ASan+UBSan 全量通过、负向 `PRISM_WINDOWS=required` 退出码非零、`.deps/{delta,layout,locus}` 零污染，证据存至 `docs/native-ime-and-workspace-host/evidence/cycle-6/`。
  3. 自查通过后，在设计文档中将 `M-02` 状态标为 `待审`（不标 `已完成`，不自行退休 `R-05`），提交检查点并填写「工作者提案」。
- **下一圈可二元判定的预期**：
  1. `platforms/macos/test_macos_host.m` 固化并通过工作台三端一致轨迹回放（含 100k 窗口化上界）、嵌套滚动中文 IME 离屏下划线像素回读与滚动/2x DPI 屏幕坐标换算、组合期同 key 重排与离屏滚回保活、提交/Emoji/`NSPasteboard`/`Cmd+Z` 及 4K（`3840 × 2160`）光标闪烁 `< 1000 px²` & `text_measure_calls == 0`（提供退休 `R-05` 的全部客观实测证据）。
  2. `platforms/macos/test_macos_host.m` 实测通过分栏越界负坐标拖拽松开、`Tab` 与模态 `FocusTrap`、滚轮静止指针 `IBeam` ↔ `PointingHand` `NSCursor` 实时切换与 `mouseExited:` 清理，且零 `NSTextField`/`NSTextView` 引用。
  3. 最新检查点在干净克隆上运行 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` 全 7 步零警告通过、ASan+UBSan 零错误、`ct_live == 0`、`bytes_rc` 严格配平、`runtime_clean == 1`、`.deps/*` 零污染，且 `M-02` 已标 `待审`。
- **预计投入**：工作者 `M-02.2` 约 `12–16m` + 独立验收（`cycle=6`，含 `M-02` 整里程碑验收）约 `5–6m`。

## 门禁

- **完成应绿且不得退化**：
  - `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh`（全 7 步零警告：格式、`.mbti` 零漂移、`native 137/137`、`js 134/134`、`wasm-gc 134/134`、`moonbit_init == 1`、`C11_ROUNDTRIP_PASS tests=19`、`MACOS_HOST_PASS` 含 `M-02.2` 全部新增端到端实测、`WINDOWS_STATIC_OK`、`.deps/*` 零污染）；
  - `clang -fobjc-arc -Wall -Wextra -Werror -Wshadow -Wstrict-prototypes -fsanitize=address,undefined -fno-sanitize-recover=all` 编译运行 `test_macos_host.m` 全量零错误零泄漏；
  - 负向门禁：`PRISM_WINDOWS=required bash scripts/test-native-hosts.sh` 在 macOS 上返回非零退出码；
  - 禁止符号检查：`platforms/macos/prism_macos_*.{h,m}` 中零 `NSTextField`/`NSTextView`/`NSButton`/`NSControl`/`NSScrollView`/`NSTableView`。

## 工作者提案

- **本步做了什么**：
  1. 在 `platforms/macos/test_macos_host.m` 固化新增 5 项端到端实测（Test 20–24，macOS 宿主测试总数由 `19` 增至 `24`）：
     - **Test 20（`test_m02_2_workspace_deterministic_replay_parity`）**：在 `APP_KIND_WORKSPACE`（`960×600 @ 1.0x`，真实独立隔离 `NSPasteboard`）经真实 AppKit `NSEvent` / `NSTextInputClient` / `NSPasteboard` 回放与 `src/app/workspace_test.mbt` 及 `test_c11_roundtrip.c`（Test 18）完全相同的 24 步 `workspace_core_trajectory()`，逐字段断言最终业务状态、`focused_key == "editor-row-0"`、`editor_text == "Hello世界🚀"`（UTF-16 长度 `9`）、选区 `[9,9)`、`modal_confirm_count == 1`、`tree_visible_count == 24`、`table_item_count == 100000` 及 100k 窗口化常数上界（实测 `table_mounted_count=16 <= 25`、`active_scopes=807 < 900`、`active_layout_nodes=306 < 350`、`active_scene_nodes=337 < 400`、`active_shaped_texts=79 < 120`），以及 `NSPasteboard` 内容与零泄漏销毁。
     - **Test 21 & 22（`test_m02_2_ime_pixels_scroll_retina_reorder_offscreen_emoji_clipboard_undo`，同时覆盖 `AUTO/Metal` 与 `CG-fallback` 双后端）**：
       - ① 驱动真实 `<NSTextInputClient>` `setMarkedText("中文拼音", selectedRange=(0,2))`，通过离屏持久背板像素回读（`MTLTexture getBytes:` 与 `CGBitmapContext`）实测证实未组合前下划线区 `0` 像素、组合期真实绘制工作台子选区粗下划线 `(29,78,216)`（`1x: 84 px`）与基础下划线 `(37,99,235)`（`1x: 56 px`），且提交后完全擦除回 `0`；验证 `firstRectForCharacterRange:` 精确换算为 macOS 左下角全局屏幕坐标、`scrollWheel:` `+10px` 滚轮使屏幕 Y 精确上移 `+10px` 且离屏下划线同步平移（`84 px`）、`NSWindowDidChangeBackingPropertiesNotification` 热切换 Retina `2.0x` 后屏幕坐标公式保持成立且 2x 物理背板下划线按 `4×` 缩放（`336 px`）、`2.0x` 下再滚 `+6px` 屏幕坐标精确平移 `+6px`，全程 IME 查询 `ct_measure_calls` 增量 `== 0`。
       - ② 组合进行中触发同 key `REORDER_ROWS(0, 2)`（`active_row_mount_count == 1`，屏幕候选框精确下移 `-72px`）及滚至第 `5000` 行完全离屏再滚回第 `0` 行（100k 上界全成立），`hasMarkedText == YES`、`markedRange == {5,4}`、`selectedRange == {5,2}` 与焦点 `"editor-row-0"` 零丢失。
       - ③ 经 `insertText:` 提交中文 `"世界"` 与四字节 Emoji `"🚀"`，验证 `LeftArrow`/`RightArrow` 整对跨越代理对（`9 ↔ 7`，不劈裂）、真实隔离 `NSPasteboard` `Cmd+A`/`Cmd+C`/`Cmd+V`/`Cmd+Z` 及外部写入 `"🎉测试"` 粘贴撤销全部一致。
     - **Test 23（`test_m02_2_4k_caret_blink_micro_damage_and_zero_remeasure`）**：在 `3840 × 2160` 4K 视口实测 `IdleTick` 跳过无操作帧、驱动 `CaretBlinkTick` OFF/ON 单帧重绘脏区面积 `28.0 px² < 1000 px²`、`layout_patches == 0`、`text_measure_calls == 0`、CoreText `ct_measure_calls` 与 `ct_alloc_count` 增量均为 `0`、Metal 局部纹理上传 `45 px < 1000 px`，且 4K 离屏像素回读证实光标像素真实翻转（`12 -> 40`）而远处背景像素零扰动。
     - **Test 24（`test_m02_2_cross_edge_split_drag_focustrap_wheel_cursor_context_menu_and_exit`）**：实测分栏分割条拖出窗口左边界至 `x=-60` 并于窗外 `x=-60` 松开准确夹紧至 `120.0` 并释放捕获、再次拖至 `340` 更新为 `336.0`、`windowDidResignKey:` 安全取消捕获；静止指针 `(400, 82)` 下 `scrollWheel:` `+36px`/`-36px` 实时触发 `IBeam` ↔ `PointingHand` `NSCursor` 切换（`cursor_changes=13`）、`mouseExited:` 恢复 `Arrow`；直接点击编辑器触发 CoreText `hit_test_point`（`hit_tests=2`）；完整 `Tab`/`Shift+Tab` 焦点环遍历、模态 `FocusTrap` 严格拦截 `Tab`/`Shift+Tab` 与窗外点击并在 `Escape` 恢复 `"editor-row-0"`；右键 `ContextMenu` 打开并选中 `"pin-row"`；全部测试销毁后 `@delta`/`@layout`/`@focus`/`@locus`、`ct_live == 0`、`ct_alloc == ct_release`、`pool_active == 0` 与 `bytes_rc=260/260` 严格清零。
  2. 在 `scripts/test-native-hosts.sh` 的 macOS 原生门禁段固化禁止符号扫描，自动拦截 `platforms/macos/prism_macos_*.{h,m}` 中任何 `NSTextField`/`NSTextView`/`NSButton`/`NSControl`/`NSScrollView`/`NSTableView` 偷换（已做正负向判定器资格化验证）。
  3. 完整运行 `M-02` 全部验收命令与自查后，在设计文档中将 `M-02` 状态标为 `待审`（不标 `已完成`，不自行退休 `R-05`）。
- **实际投入**：约 `8m`（低于预计 `12–16m`）。
- **对照预期的完成情况**：
  - 预期 1（工作台三端一致轨迹回放、100k 上界、嵌套滚动中文 IME 离屏下划线像素与滚动/2x DPI 屏幕坐标、组合期重排与离屏滚回保活、提交/Emoji/`NSPasteboard`/`Cmd+Z`、4K `< 1000 px²` & `0` 重测）：已全部固化于 Test 20–23 实测通过（证据：`evidence/cycle-6/ci_full.txt`、`evidence/cycle-6/self_audit.txt`）。
  - 预期 2（分栏越界负坐标拖拽松开、`Tab`/模态 `FocusTrap`、滚轮静止指针 `IBeam` ↔ `PointingHand` `NSCursor` 切换、`mouseExited:` 清理及零 `NSTextField`/`NSTextView` 引用）：已全部固化于 Test 24 与 `scripts/test-native-hosts.sh` 实测通过（证据：`evidence/cycle-6/ci_full.txt`、`evidence/cycle-6/self_audit.txt`）。
  - 预期 3（`PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` 全 7 步零警告、ASan+UBSan 零错误、`ct_live == 0`、`bytes_rc` 配平、`runtime_clean == 1`、`.deps/*` 零污染、负向 `PRISM_WINDOWS=required` 非零退出、`M-02` 标 `待审`）：已全部实测通过（`native 137/137`、`js 134/134`、`wasm-gc 134/134`、`C11 tests=19 bytes_rc=135/135`、`MACOS tests=24 bytes_rc=260/260 runtime_clean=1`、严苛 `-Wshadow -Wstrict-prototypes` + ASan/UBSan 24/24 全绿、`WINDOWS_STATIC_OK`、`PRISM_WINDOWS_REQUIRED_EXIT_CODE=1`、`.deps/*` 均 `dirty=0`）。
- **进度量的本步值及来源**：待验收者独立复验并闭合 `M-02` 后更新（当前 `M-02` 标 `待审`，若 `M-02` 通过预计 `未达成的编号要求项(down)` 由 `5` 降至 `3`——对应 `编号要求 5` 与 `编号要求 4/7` 的 macOS 部分达成，剩余 Windows 外骨骼 `6`、Windows 侧 `4/7` 与三平台 CI 合入 `8`）。
- **下一步提案及理由**：建议 `cycle=6` 独立验收者在干净克隆上执行 `M-02` 全里程碑复验，确认全部实测与零泄漏通过后将 `M-02` 标为 `已完成`、退休 `R-05`，并推进至 `M-03.1`（Windows 原生外骨骼：DirectWrite 同步布局查询、Win32 键盘与可注入 `imm32.lib` 薄层、`SetCapture`/`WM_CAPTURECHANGED`、`TrackMouseEvent(TME_LEAVE)`、滚轮、5 光标、`CF_UNICODETEXT`、`test_windows_host.cpp` 及推送草稿 PR 触发 `windows-latest` 实测）。
- **复评或换量提案**：无（进度正常，估算 `C = 9` 吻合实际节奏）。
- **向主 agent 提过的问题及得到的回答**：无。
