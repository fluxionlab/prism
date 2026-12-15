# 验收记录：native-ime-and-workspace-host

## 未闭合缺陷

无未闭合缺陷（`M-01` 已于 `cycle=3` 验收通过并标为 `已完成`，风险 `R-03`/`R-04` 已退休；当前里程碑 `M-02` 无缺陷卡片）。

## 根因与范围

当前里程碑（`M-02`）尚无新增实现缺陷或验证缺口。`M-01` 期间检出的 `DEF-01`（`跨边界丢字段 · src/app`）与 `DEF-02`（`多副本漂移 · src/app`）已于 `02451c3` 闭合（详见 `retro.md` 与 `evidence/cycle-2/acceptance_verify.txt`）；`M-01.2` 全量验收及 ASan+UBSan 对抗探针未发现新缺陷（详见 `evidence/cycle-3/acceptance_verify.txt`）。

## 下一步要达成的结果

- **所属里程碑与步**：`M-02` / `M-02.1`（`M-01` 已验收完成；本步完成后保持 `M-02` 为 `开放`，待 `M-02.2` 补齐全部 macOS 端到端实测后标 `M-02` `待审`）
- **要成立的不变量**：
  1. **CoreText 缓存零重塑形同步布局查询（编号要求 4(macOS)，`D-05`）**：
     - 在 `platforms/macos/prism_macos_text.{h,m}` 基于已有 `ShapedTextId` 缓存的 `CTFrameRef` / 行数组（零重新塑形、零新增 `CTFramesetter`/文本重测）实现 `caret_rect`、`selection_rects` 与 `hit_test_point` 查询；
     - 严格遵守 UTF-16 代码单元索引 1:1 对齐（正确处理空串、行首/行尾、CJK 宽字符与四字节 Emoji 代理对不劈裂、多行换行及越界偏移安全钳位），且 Y 轴精确翻转为左上角原点 `+Y` 向下；
     - 与已有 CoreText 文本绘制和编辑器选区/组合下划线像素渲染几何重合；不泄漏任何 `CFTypeRef`（`ct_live == 0`）。
  2. **macOS `PrismHostView` 原生外骨骼完整接入（编号要求 5，`D-05`、`N-03`）**：
     - 在 `platforms/macos/prism_macos_host.{h,m}` 通过 `prism_bridge_window_set_interaction_callbacks` 绑定本窗口同步 `TextLayoutQuery` 与 `NSPasteboard` 剪贴板读写回调，并调用 `prism_bridge_window_set_platform(handle, PRISM_PLATFORM_MACOS)`；
     - `PrismHostView` 遵循 `<NSTextInputClient>` 实现全套方法：`setMarkedText:selectedRange:replacementRange:`、`insertText:replacementRange:`、`unmarkText`、`hasMarkedText`、`markedRange`、`selectedRange`、`attributedSubstringForProposedRange:actualRange:`、`firstRectForCharacterRange:actualRange:`、`characterIndexForPoint:`、`validAttributesForMarkedText`（严禁使用 `NSTextField`/`NSTextView` 偷换）；其中 `firstRectForCharacterRange:actualRange:` 将场景图左上角逻辑世界矩形经窗口坐标翻转为 macOS 屏幕左下角全局坐标；
     - 完整接入 `keyDown:`/`keyUp:`（含 `Cmd`/`Shift`/`Ctrl`/`Alt` 修饰键映射与特殊键/字符映射）、`scrollWheel:` 精确像素增量（含 `hasPreciseScrollingDeltas` 与非精确滚轮换算）、`NSPasteboard` UTF-16 读写（默认 `[NSPasteboard generalPasteboard]`，并支持测试配置使用真实 `[NSPasteboard pasteboardWithUniqueName]` 且销毁时 `releaseGlobally`）、5 种 `NSCursor`（`Arrow`/`PointingHand`/`IBeam`/`ResizeEW`/`ResizeNS`）动态切换、`mouseDragged:` 跨界（含负坐标）指针跟踪与 `mouseExited:` 离开客户区清理（以及光标闪烁心跳派发入口）；
     - 遵循 `D-05` 保持 `[window setReleasedWhenClosed:NO]` 杜绝 ARC 双释放，并遵循 `N-03` 解除 `PRISM_MACOS_MAX_TRACKED_IDS = 64` 截断上限（支持高密度工作台单帧 >64 文本运行无截断追踪），同时保持既有 16 项 macOS 宿主回归零破坏。
  3. **基础自测与零警告零泄漏**：
     - `platforms/macos/prism_macos_text.{h,m}` 与 `platforms/macos/prism_macos_host.{h,m}` 在 `clang -fobjc-arc -Wall -Wextra -Werror` 下零警告编译；
     - 在 `platforms/macos/test_macos_host.m` 补齐 `M-02.1` 最小可复验自查用例（验证 CoreText `caret_rect`/`selection_rects`/`hit_test_point` 零重塑形且覆盖 CJK+Emoji+多行、`<NSTextInputClient>` 协议符合性与 `firstRectForCharacterRange:` 屏幕坐标 Y-flip、独立 `NSPasteboard` 往返与 5 光标映射，及 `ct_live == 0`），既有 16 项 macOS 回归与全 7 步 `ci.sh` 全绿。
- **输入范围与判定标准**：
  - 覆盖 CoreText 单行/多行/空串/CJK/Emoji 代理对 UTF-16 边界偏移（含代理对中间偏移不劈裂、超范围偏移钳位与无效 `ShapedTextId` 安全返回 `valid=0`）；
  - 覆盖 `NSTextInputClient` `NSNotFound` 替换范围与有效替换范围、`attributedSubstringForProposedRange:` 长度超界饱和、屏幕坐标翻转（含外层滚动偏移变化）与窗口销毁后 `ct_live == 0`、`bytes_rc` 配平、`runtime_clean == 1`；
  - 严禁修改 `src/` 根包或 `.deps/{delta,layout,locus}`，不引入 `NSTextField`/`NSTextView`。
- **本步完成条件**：
  1. 完成 `platforms/macos/prism_macos_text.{h,m}` 与 `platforms/macos/prism_macos_host.{h,m}` 全部接入实现（含 `N-03` 追踪数组扩容/动态化）。
  2. 在 `platforms/macos/test_macos_host.m` 增加覆盖 `M-02.1` 核心不变量的自测用例（保留完整端到端工作台回放与 4K 像素实测给 `M-02.2`）。
  3. 本地运行 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` 全 7 步零警告通过，输出存至 `docs/native-ime-and-workspace-host/evidence/cycle-4/`。
  4. 保持 `M-02` 为 `开放`，提交检查点 commit 并填写「工作者提案」。
- **下一圈可二元判定的预期**：
  1. `platforms/macos/prism_macos_text.{h,m}` 基于缓存 `CTFrameRef`/行数组实现零重塑形 `caret_rect`/`selection_rects`/`hit_test_point`（覆盖空串、CJK、Emoji 代理对、多行与左上角 Y-flip），实测重塑形增量 `== 0` 且 `ct_live == 0`。
  2. `platforms/macos/prism_macos_host.{h,m}` 完成 `PrismHostView <NSTextInputClient>` 全套方法、屏幕左下角坐标换算、`keyDown:`/`keyUp:`、`scrollWheel:`、真实 `NSPasteboard` 读写、跨界拖拽、`mouseExited:`、5 种 `NSCursor` 映射与 `N-03` 文本追踪扩容，且零 `NSTextField`/`NSTextView` 引用。
  3. 干净克隆运行 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` 全 7 步零警告通过（`MACOS_HOST_PASS` 既有 16 项 + 新增自测全绿，`bytes_rc` 严格配平，`ct_live == 0`，`runtime_clean == 1`，`.deps/*` 零污染）。
- **预计投入**：工作者 `M-02.1` 约 `15–20m` + 独立验收（`cycle=4`）约 `5m`。

## 门禁

- **当前待新增通过**：
  - `platforms/macos/test_macos_host.m` 新增 `M-02.1` CoreText 同步查询（零重塑形、CJK/Emoji/多行/Y-flip）与 `PrismHostView <NSTextInputClient>` / `NSPasteboard` / 坐标换算 / 5 光标基础验证用例。
- **完成应绿且不得退化**：
  - `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh`（全 7 步零警告，含 `moon fmt --check`、`.mbti` 零漂移、`native`/`js`/`wasm-gc`、`C11_ROUNDTRIP_PASS tests=19`、`MACOS_HOST_PASS`、`WINDOWS_STATIC_OK`、`.deps/*` 零污染）；
  - 负向门禁 `PRISM_WINDOWS=required bash scripts/test-native-hosts.sh` 在 macOS 上必须返回非零退出码。

## 工作者提案

- **本步（`M-02.1`）做了什么**：
  1. **CoreText 缓存零重塑形同步布局查询（`platforms/macos/prism_macos_text.{h,m}`）**：
     - 扩展 `prism_macos_shaped_text_t` 在测量期一次性缓存每行 top-down 几何与 UTF-16 范围（`line_top`、`line_height`、`line_width`、`line_start_utf16`、`line_len_utf16`、`default_line_height`），并在 `prism_macos_text_destroy_callback` 与所有错误路径对称释放；
     - 实现零重塑形的 `prism_macos_text_caret_rect`、`prism_macos_text_selection_rects`（支持 `PRISM_ERR_BUFFER_TOO_SMALL` 返回精确需求数供 C-ABI 重试）与 `prism_macos_text_hit_test_point`（支持空串、CJK 宽字符、四字节 Emoji 代理对边界保护不劈裂、内嵌 `\0`、多行硬/软换行与 `\n` 前视觉行尾定位、非法/释放 `ShapedTextId` 安全返回 `valid=0`、非有限浮点返回 `PRISM_ERR_NON_FINITE_FLOAT`），统计 `caret_rect_calls`/`selection_rects_calls`/`hit_test_calls` 且全程 `measure_calls` 增量 `== 0`、`ct_live_count == 0`。
  2. **macOS `PrismHostView` 原生外骨骼接入（`platforms/macos/prism_macos_host.{h,m}`）**：
     - `prism_macos_host_create` 注册每窗口交互回调表（`prism_bridge_window_set_interaction_callbacks`：CoreText `caret_rect`/`selection_rects`/`hit_test_point` + 真实 `NSPasteboard` UTF-16 读写）并设置 `prism_bridge_window_set_platform(handle, PRISM_PLATFORM_MACOS)`；支持默认 `[NSPasteboard generalPasteboard]` 及测试隔离 `[NSPasteboard pasteboardWithUniqueName]`（销毁期 `releaseGlobally`）；
     - `PrismHostView` 遵循 `<NSTextInputClient>` 实现全套方法（`setMarkedText:selectedRange:replacementRange:`、`insertText:replacementRange:`、`unmarkText`、`hasMarkedText`、`markedRange`、`selectedRange`、`attributedSubstringForProposedRange:actualRange:`、`firstRectForCharacterRange:actualRange:`、`characterIndexForPoint:`、`validAttributesForMarkedText`、`doCommandBySelector:`），零 `NSTextField`/`NSTextView` 引用；`firstRectForCharacterRange:` 通过 `[self convertRect:worldRect toView:nil]` + `[window convertRectToScreen:]` 将场景图左上角逻辑世界矩形精确换算为 macOS 屏幕左下角全局坐标；
     - 完整接入 `keyDown:`/`keyUp:`（含 `Cmd`/`Shift`/`Ctrl`/`Alt` 修饰键、特殊键与 Unicode 标量/代理对映射）、`scrollWheel:`（支持精确像素与非精确滚轮行步进换算及坐标转换）、`mouseDragged:`/`rightMouseDragged:`/`otherMouse*` 跨界（含负坐标）指针跟踪、`updateTrackingAreas` + `mouseExited:`、`PrismWindowDelegate::windowDidResignKey:` 失焦取消捕获、5 种 `NSCursor`（`Arrow`/`PointingHand`/`IBeam`/`ResizeEW`/`ResizeNS`）动态切换，以及 `N-03` 动态数组扩容（移除 `PRISM_MACOS_MAX_TRACKED_IDS = 64` 截断上限，实测工作台首帧追踪 `91` 个文本运行无截断）。
  3. **最小可复验自测与 ASan+UBSan 自查（`platforms/macos/test_macos_host.m`）**：
     - 新增 Test 17（`m02_1_coretext_zero_reshape_layout_queries`）与 Test 18（`m02_1_nstextinputclient_pasteboard_keys_scroll_drag_cursors`），覆盖空串/CJK/Emoji/内嵌 `\0`/软硬换行/Y-flip/零重塑形、`<NSTextInputClient>` 全方法与屏幕坐标随滚轮平移、真实 `NSPasteboard` + `Cmd+A/C/V/Z`、跨界负坐标分栏拖拽与 `windowDidResignKey:` 取消捕获、5 种 `NSCursor` 与 `N-03`（`drawn_f0=91`），并在 ASan+UBSan 下全部 18 项零错误零泄漏通过。
- **实际投入**：约 `20m`（预计 `15–20m`）。
- **对照预期的完成情况**：
  1. CoreText 零重塑形同步查询（空串、CJK、Emoji 代理对、多行、Y-flip，重塑形增量 `== 0`，`ct_live == 0`）→ 已实现并实测通过（`evidence/cycle-4/ci_full.txt` Test 17：`measures=5, caret=20, sel=8, hit=8, ct_live=0`）。
  2. `PrismHostView <NSTextInputClient>`、屏幕左下角坐标换算、`keyDown:`/`keyUp:`、`scrollWheel:`、真实 `NSPasteboard`、跨界拖拽、`mouseExited:`、5 种 `NSCursor`、`N-03` 动态扩容且零 `NSTextField`/`NSTextView` → 已实现并实测通过（`evidence/cycle-4/ci_full.txt` Test 18：`drawn_f0=91, ime=4, keys=5, scroll=2, ct_live=0`；`evidence/cycle-4/self_audit.txt` 0 禁用符号）。
  3. 全 7 步门禁 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` 零警告通过（`native 137/137`、`js 134/134`、`wasm-gc 134/134`、`C11 tests=19 bytes_rc=135/135`、`MACOS tests=18 bytes_rc=115/115 runtime_clean=1`、`WINDOWS_STATIC_OK`、负向 `PRISM_WINDOWS=required` 返回退出码 `1`、ASan+UBSan 18/18 通过、`.deps/*` 均 `dirty=0`）。
- **进度量的本步值及来源**：`未达成的编号要求项(down) = 5`（与 `cycle=3` 持平；本步为 `M-02` 第一主步，保持 `M-02` 为 `开放`，待 `M-02.2` 补齐全部端到端工作台回放一致性、组合下划线离屏像素回读、组合期重排/离屏保活、4K `< 1000 px²` 微脏区实测后再标 `M-02` `待审` 并推进至 `3`）。
- **下一步提案及理由**：建议 `cycle=4` 独立验收通过后推进至 `M-02.2`——在 `platforms/macos/test_macos_host.m` 补齐 `APP_KIND_WORKSPACE` 完整确定性轨迹回放（与 `VirtualHost`/C11 快照逐字段一致）、嵌套滚动与 Retina 2x 下中文组合下划线离屏像素回读与候选窗坐标验证、组合期同 key 重排与焦点行离屏滚回零丢态、4K（`3840 × 2160`）光标闪烁单帧重绘面积 `< 1000 px²` 且 `text_measure_calls == 0`、`Tab`/模态 `FocusTrap`、静止指针滚轮 `IBeam`↔`PointingHand` 实时切换与全链路零泄漏实测，完成后标 `M-02` `待审` 并关闭风险 `R-05`。
- **复评或换量提案**：无（进度与估算均在预期内，无需复评或换量）。
- **向主 agent 提过的问题及得到的回答**：无。
- **证据位置**：
  - `docs/native-ime-and-workspace-host/evidence/cycle-4/ci_full.txt`
  - `docs/native-ime-and-workspace-host/evidence/cycle-4/self_audit.txt`
