# 验收记录：native-ime-and-workspace-host

## 未闭合缺陷

### DEF-03（阻塞·未闭合）
- **现象**：在包含四字节 Emoji 代理对的字符串 `"A你好😀B"`（UTF-16 索引 `3..4` 为 `😀`）上，调用 `prism_macos_text_selection_rects(engine, id, 4, 4, ...)` 查询折叠（空）选区 `[4, 4)` 时，实际返回 `rc = PRISM_OK, out_count = 1`（返回覆盖整个 Emoji `[3, 5)` 的非空选区矩形），而非 `out_count = 0`。
- **证据**：`platforms/macos/prism_macos_text.m:743-749`；干净克隆 `9c026b1` 独立对抗探针输出 `[INFO] collapsed mid-surrogate selection [4,4]: rc=0 count=1` / `[FAIL] collapsed mid-surrogate range [4,4] returns 0 selection rects`（详见 `docs/native-ime-and-workspace-host/evidence/cycle-4/acceptance_verify.txt`）。
- **根因机制与模块**：`状态模型缺维度 · platforms/macos`（未先区分「折叠空区间 `start == end`」与「非空选区 `start != end`」两种状态，直接对相同端点做非对称的 `ct_snap_utf16_down(lo)` 与 `ct_snap_utf16_up(hi)`，把空区间 `[4, 4)` 错误膨胀为 `[3, 5)`）。
- **任务基线复现**：否（`prism_macos_text_selection_rects` 为本任务 `M-02.1` 新建函数，基线 `8832106` 不存在）。
- **阻塞判断**：**阻塞（范围内）**——位于本任务 `M-02.1` 新建产品代码 `platforms/macos/prism_macos_text.m`，直接违反编号要求 4 与 `M-02.1` 不变量 1（UTF-16 代理对边界与空选区契约）。

### DEF-04（阻塞·未闭合）
- **现象**：`PrismHostView::keyDown:` / `keyUp:` 在处理真实 macOS AppKit `Ctrl+<字母/符号>` 事件（`charactersIgnoringModifiers` 为非空基础键，而 AppKit 将 `characters` 转为 ASCII 控制码 `0x01..0x1F` / `0x7F`）时，将多个 `Ctrl` 组合键错误映射为特殊控制键：
  1. `Ctrl+H`（`keyCode=0x04, characters="\x08", charactersIgnoringModifiers="h", modifiers=CTRL`）在聚焦编辑框 `"Hello"` 上被误判为 `PRISM_KEY_CODE_BACKSPACE`，直接删掉末尾字符 `'o'`（`before_len=5 -> after_len=4`）；
  2. `Ctrl+C`（`keyCode=0x08, characters="\x03", charactersIgnoringModifiers="c", modifiers=CTRL`）在模态确认弹窗打开时被误判为 `PRISM_KEY_CODE_ENTER`，直接触发确认并关闭模态窗（`modal_open: 1->0, confirmed: 0->1`）。
- **证据**：`platforms/macos/prism_macos_host.m:343-348`（及 `210-280`）；干净克隆 `9c026b1` 独立对抗探针输出 `[INFO] Ctrl+H on 'Hello': before_len=5 after_len=4` 与 `BEFORE Ctrl+C: modal_open=1 confirmed=0` / `AFTER Ctrl+C: modal_open=0 confirmed=1`（详见 `docs/native-ime-and-workspace-host/evidence/cycle-4/acceptance_verify.txt`）。
- **根因机制与模块**：`跨边界丢字段 · platforms/macos`（`macos_dispatch_ns_key_event` 在 `charactersIgnoringModifiers` 非空且未命中特殊字符时，仍无条件回退到受 `Ctrl` 修饰改写的 `event.characters` 去匹配 `macos_map_special_unichar`，导致基础键信息跨 AppKit→Wire 边界丢失并被 ASCII 控制字符覆盖）。
- **任务基线复现**：否（`macos_dispatch_ns_key_event` 与 `keyDown:`/`keyUp:` 为本任务 `M-02.1` 新建代码，基线 `8832106` 不存在）。
- **阻塞判断**：**阻塞（范围内）**——位于本任务 `M-02.1` 新建产品代码 `platforms/macos/prism_macos_host.m`，直接违反编号要求 5 与 `M-02.1` 不变量 2（macOS `keyDown:`/`keyUp:` 修饰键与键值映射准确性），并在真实交互路径上造成数据误删与模态误确认。

## 根因与范围

- **逃逸证明与逃逸类别**：
  - `DEF-03`：在 `9c026b1` 运行工作者通过的 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh`（`MACOS_HOST_PASS tests=18`）与 ASan+UBSan 均全绿，无用例测试低代理偏移上的折叠选区 `[k, k)`（Test 17 仅测试了 `[2, 2)` 常规 BMP 字符与 `[3, 4)` 非空半代理范围）。属 **B 用例不足**。
  - `DEF-04`：在 `9c026b1` 运行全量 `ci.sh`（`MACOS_HOST_PASS tests=18`）全绿，Test 18 仅构造了 `characters == charactersIgnoringModifiers` 的 `Cmd+A/C/V/Z` 事件，未构造 AppKit 在按住 `Ctrl` 时 `characters` 与 `charactersIgnoringModifiers` 分叉的真实控制字符事件（`Ctrl+C/H/I/J/M/Y/[`）。属 **B 用例不足**。
- **同类普查**：
  - `DEF-03` 同类范围：`platforms/macos/prism_macos_text.m` 全部三个 UTF-16 查询接口（`caret_rect`、`selection_rects`、`hit_test_point`）的空区间、反向区间、代理对中间偏移、越界负值/超大值及多行/截断边界；其中 `caret_rect` 与 `hit_test_point` 经对抗探针核验无同类问题，`selection_rects` 须统一覆盖所有折叠区间（含低代理/高代理/越界端点）与非空部分代理区间（`[3,4)`、`[4,5)`、`[5,4)`、`[4,3)`）。
  - `DEF-04` 同类范围：`macos_map_special_unichar` 中所有与 AppKit `Ctrl+<key>` 产出 ASCII 控制码冲突的 8 组映射——`Ctrl+C`（`0x03`→`Enter`）、`Ctrl+H`（`0x08`→`Backspace`）、`Ctrl+I`（`0x09`→`Tab`）、`Ctrl+J`（`0x0A`→`Enter`）、`Ctrl+M`（`0x0D`→`Enter`）、`Ctrl+Y`（`0x19`→`Tab`）、`Ctrl+[`（`0x1B`→`Escape`）、`Ctrl+?`/`0x7F`→`Backspace`，以及需同时保持不受影响的真实特殊键（`Tab`/`Shift+Tab` BackTab `0x0019`、`Return`/`Keypad Enter` `0x0003`、`Escape`、`Backspace`/`Delete`、`Arrow`/`Home`/`End`/`PageUp`/`PageDown`/`F1..F12` 及 `charactersIgnoringModifiers` 为空时的合成回退）。
- **复现与复发判断**：
  - `DEF-03`（`状态模型缺维度 · platforms/macos`）为本里程碑首例，非复发。
  - `DEF-04`（`跨边界丢字段 · platforms/macos`）与 `M-01` 的 `DEF-01`（`跨边界丢字段 · src/app`）属不同模块、不同规则出处，非同模块复发；修复须按「同类一次处理」覆盖全部 8 组 `Ctrl` 控制码碰撞及正反特殊键矩阵，避免逐例修补。
- **阻塞判断依据**：按概念 8，两项均直接破坏本步新建产品代码对编号要求 4、5 与 `M-02.1` 不变量的承诺，`M-02` 保持 `开放`，`next-step` 维持 `M-02.1`。

## 下一步要达成的结果

- **所属里程碑与步**：`M-02` / `M-02.1`（同一步修复 `DEF-03` 与 `DEF-04`；本步完成后保持 `M-02` 为 `开放`，待 `cycle=5` 验收通过后再推进至 `M-02.2`）
- **要成立的不变量**：
  1. **闭合 `DEF-03`（CoreText `selection_rects` 空区间与代理对边界完备性）**：
     - 任意折叠区间 `start_utf16 == end_utf16`（包括落在四字节 Emoji 代理对低代理/高代理上的偏移，如 `"A你好😀B"` 的 `[4, 4)`、`[3, 3)`，以及越界负值/超长相同端点）调用 `prism_macos_text_selection_rects` 必须返回 `PRISM_OK` 且 `*out_count == 0`；
     - 任意非空部分代理区间（如 `[3, 4)`、`[4, 5)` 及其反向 `[4, 3)`、`[5, 4)`）仍完整扩展覆盖整个代理对 `[3, 5)`，且 `measure_calls` 增量为 `0`、`ct_live_count == 0`。
  2. **闭合 `DEF-04`（macOS `keyDown:`/`keyUp:` AppKit 控制码不劫持 `Ctrl+<key>` 映射）**：
     - 当真实 AppKit `NSEvent` 携带非空基础键 `charactersIgnoringModifiers` 且按下 `Ctrl` 修饰键导致 `characters` 为 ASCII 控制码（覆盖全部同类：`Ctrl+C`/`0x03`、`Ctrl+H`/`0x08`、`Ctrl+I`/`0x09`、`Ctrl+J`/`0x0A`、`Ctrl+M`/`0x0D`、`Ctrl+Y`/`0x19`、`Ctrl+[`/`0x1B`、`0x7F`）时，不得被误判为 `Enter`/`Backspace`/`Tab`/`Escape`，必须按对应字符键 + `PRISM_MODIFIER_CTRL` 派发（实测 `Ctrl+H` 不删除聚焦编辑框字符，`Ctrl+C`/`Ctrl+M`/`Ctrl+J` 不确认关闭模态弹窗，`Ctrl+[` 不取消关闭模态弹窗）；
     - 真实特殊键（`Tab`、`Shift+Tab`（含 BackTab `0x0019`）、`Return`、小键盘 `Keypad Enter`（`keyCode=0x4C` / `chars_ign=0x0003`）、`Escape`、`Backspace`、`Delete`、方向键、`Home`/`End`/`PageUp`/`PageDown`、`F1..F12`、`Cmd+A/C/V/Z`）及 `charactersIgnoringModifiers` 为空时的合成回退继续准确映射。
  3. **既有 `M-02.1` 全部不变量与门禁零退化**：
     - 保持 `9c026b1` 已通过的 CoreText 零重塑形查询、`<NSTextInputClient>`、屏幕左下角坐标翻转、`scrollWheel:`、真实 `NSPasteboard`、跨界拖拽、`mouseExited:`、5 种 `NSCursor`、`N-03` 动态数组扩容、ASan+UBSan 零错误与全 7 步 `ci.sh` 零警告通过。
- **输入范围与判定标准**：
  - 在 `platforms/macos/test_macos_host.m` 补充先红后绿回归断言：
    - 针对 `DEF-03`：覆盖折叠中代理 `[4, 4)`（必须返回 `0`）、`[3, 3)`、`[5, 5)`，以及非空半代理 `[3, 4)`、`[4, 5)`、`[5, 4)`、`[4, 3)`（必须覆盖 `[3, 5)`）；
    - 针对 `DEF-04`：覆盖全部同类 AppKit `Ctrl+<key>` 事件（`Ctrl+H` 不删编辑框文本、`Ctrl+C`/`Ctrl+M`/`Ctrl+J` 不确认模态窗、`Ctrl+[` 不关闭模态窗、`Ctrl+I`/`Ctrl+Y` 不误触 `Tab`），同时对照验证真实 `Backspace`/`Enter`/`Keypad Enter`/`Escape`/`Tab`/`Shift+Tab` 仍正常工作；
  - 须留存先红（在修复前产品代码上目标断言失败）与后绿（修复后全绿）的实测证据至 `docs/native-ime-and-workspace-host/evidence/cycle-5/`。
- **本步完成条件**：
  1. 修复 `DEF-03` 与 `DEF-04`，并在 `platforms/macos/test_macos_host.m` 补齐先红后绿回归测试。
  2. 本地运行 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh`（全 7 步零警告）与 ASan+UBSan（0 错误），证据存至 `docs/native-ime-and-workspace-host/evidence/cycle-5/`。
  3. 保持 `M-02` 为 `开放`，提交新检查点 commit 并填写「工作者提案」。
- **下一圈可二元判定的预期**：
  1. `DEF-03` 闭合：`prism_macos_text_selection_rects` 对折叠中代理 `[4, 4)` 等任意 `start == end` 返回 `PRISM_OK` 且 `count == 0`，同时非空半代理 `[3, 4)`/`[4, 5)`/`[5, 4)` 仍覆盖完整 Emoji `[3, 5)`，且具有修复前复现失败、修复后通过的先红后绿证据。
  2. `DEF-04` 闭合：`PrismHostView::keyDown:`/`keyUp:` 对真实 AppKit `Ctrl+C`/`Ctrl+H`/`Ctrl+I`/`Ctrl+J`/`Ctrl+M`/`Ctrl+Y`/`Ctrl+[` 不再误判为 `Enter`/`Backspace`/`Tab`/`Escape`（实测 `Ctrl+H` 不删字、`Ctrl+C`/`Ctrl+M`/`Ctrl+J` 不误确认模态窗），且真实 `Backspace`/`Enter`/`Keypad Enter`/`Tab`/`Shift+Tab`/`Escape` 及 `Cmd+A/C/V/Z` 全绿。
  3. 最新检查点在干净克隆上运行 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` 全 7 步零警告通过、ASan+UBSan 全绿、`ct_live == 0`、`bytes_rc` 配平且 `.deps/*` 零污染。
- **预计投入**：续用同一工作者修复约 `4–5m` + 独立验收（`cycle=5`）约 `4m`。

## 门禁

- **当前应红（修复前，修复后应绿）**：
  - `DEF-03` 回归用例：`prism_macos_text_selection_rects` 对 `"A你好😀B"` 折叠中代理范围 `[4, 4)` 断言 `count == 0`（`9c026b1` 实测 `count == 1`）；
  - `DEF-04` 回归用例：AppKit `Ctrl+H`（`chars="\x08"`, `charsIgn="h"`）断言不删除编辑框字符（`9c026b1` 实测 `len 5 -> 4`）与 `Ctrl+C`（`chars="\x03"`, `charsIgn="c"`）断言不确认关闭模态窗（`9c026b1` 实测 `modal_open 1 -> 0, confirmed 0 -> 1`）。
- **完成应绿且不得退化**：
  - `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh`（全 7 步零警告，含 `moon fmt --check`、`.mbti` 零漂移、`native`/`js`/`wasm-gc`、`C11_ROUNDTRIP_PASS tests=19`、`MACOS_HOST_PASS`、`WINDOWS_STATIC_OK`、`.deps/*` 零污染）；
  - `clang -fobjc-arc -Wall -Wextra -Werror -fsanitize=address,undefined` 编译运行 `test_macos_host.m` 零错误零泄漏；
  - 负向门禁 `PRISM_WINDOWS=required bash scripts/test-native-hosts.sh` 在 macOS 上返回非零退出码。

## 工作者提案

- **本步（`M-02.1` 第 1 次续用，修复 `DEF-03` 与 `DEF-04`）做了什么**：
  1. **修复 `DEF-03`（`platforms/macos/prism_macos_text.m`）**：
     - 在 `prism_macos_text_selection_rects` 中先区分折叠空区间 `start_utf16 == end_utf16`（覆盖落在四字节 Emoji 低代理 `[4, 4)`、高代理 `[3, 3)`、越界负值 `[-5, -5)` 与超长 `[999, 999)` 全部同类情形），直接返回 `PRISM_OK` 且 `*out_count == 0`；
     - 非空部分代理区间 `[3, 4)`、`[4, 5)`、`[4, 3)`、`[5, 4)` 仍对称经 `ct_snap_utf16_down(lo)` 与 `ct_snap_utf16_up(hi)` 扩展覆盖完整 Emoji `[3, 5)`，且 `measure_calls` 增量 `== 0`、`ct_live_count == 0`。
     - 同类普查确认 `prism_macos_text_caret_rect` 与 `prism_macos_text_hit_test_point` 均为单点查询，不存在两端点非对称膨胀路径。
  2. **修复 `DEF-04`（`platforms/macos/prism_macos_host.m`）**：
     - 在 `macos_dispatch_ns_key_event` 中区分 `has_chars_ign = (chars_ign != nil && [chars_ign length] > 0)`：当 `charactersIgnoringModifiers` 非空时仅以 `charactersIgnoringModifiers` 匹配 `macos_map_special_unichar`，绝不再用受 `Ctrl` 改写为 ASCII 控制码的 `characters` 回退匹配特殊键，一次性消除全部 8 组 AppKit `Ctrl+<key>` 控制码碰撞（`Ctrl+C`/`0x03`、`Ctrl+H`/`0x08`、`Ctrl+I`/`0x09`、`Ctrl+J`/`0x0A`、`Ctrl+M`/`0x0D`、`Ctrl+Y`/`0x19`、`Ctrl+[`/`0x1B`、`Ctrl+?`/`0x7F`）；
     - 当 `charactersIgnoringModifiers` 为空时保留 `characters` 合成回退与硬件 `keyCode` 映射；并支持 `prism_macos_host_send_ns_key_down`/`key_up` 显式传入空 `charactersIgnoringModifiers`（非 NULL 指针且 `len == 0`）用于验证合成回退。
  3. **先红后绿回归验证（`platforms/macos/test_macos_host.m`）**：
     - 扩展 Test 17（覆盖 `[0,0)`/`[2,2)`/`[3,3)`/`[4,4)`/`[5,5)`/`[999,999)`/`[-5,-5)` 全部折叠边界与 `[3,4)`/`[4,5)`/`[4,3)`/`[5,4)` 全部非空半代理）并新增 Test 19（`m02_1_def04_ctrl_control_chars_do_not_hijack_special_keys`，覆盖全部 8 组 `Ctrl+<key>` 在聚焦编辑框与模态弹窗下零误删/零误确认/零误关/零误切焦，同时对照验证真实 `Backspace`、`Tab`、`Shift+Tab`（BackTab `0x0019`）、`Escape`、`Keypad Enter`（`0x4C`/`0x0003`）、`Return` 及空 `charactersIgnoringModifiers` 合成回退）；
     - **先红证据**（`evidence/cycle-5/red_before_fix.txt`）：在未修复的 `9c026b1` 产品代码上直接触发目标断言失败——`DEF-03` 报 `collapsed selection (including mid-surrogate [4,4)) returns 0 rects (actual=1 expected=0)`，`DEF-04` 报 `DEF-04: Ctrl+<key> did NOT delete characters from 'Hello' (actual=4 expected=5)`；
     - **后绿证据**（`evidence/cycle-5/ci_full.txt`、`evidence/cycle-5/self_audit.txt`）：修复后全 7 步 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` 零警告通过（`native 137/137`、`js 134/134`、`wasm-gc 134/134`、`C11 tests=19 bytes_rc=135/135`、`MACOS tests=19 bytes_rc=151/151 runtime_clean=1`、`WINDOWS_STATIC_OK`），ASan+UBSan 19/19 零错误零泄漏，负向 `PRISM_WINDOWS=required` 退出码 `1`，`.deps/*` 零污染。
- **实际投入**：约 `4m`（预计 `4–5m`）。
- **对照预期的完成情况**：
  1. `DEF-03` 闭合（折叠中代理 `[4, 4)` 等任意 `start == end` 返回 `count == 0`，非空半代理覆盖 `[3, 5)`，先红后绿证据齐备）→ 已完成并实测通过。
  2. `DEF-04` 闭合（全部 8 组 `Ctrl+<key>` 不再被劫持，真实特殊键与 `Cmd` 快捷键及空 `charsIgn` 合成回退全绿，先红后绿证据齐备）→ 已完成并实测通过。
  3. 全 7 步 `ci.sh` 与 ASan+UBSan 全绿、`ct_live == 0`、`bytes_rc` 配平、`.deps/*` 零污染 → 已完成并实测通过。
- **进度量的本步值及来源**：`未达成的编号要求项(down) = 5`（保持 `M-02` 为 `开放`，待 `cycle=5` 验收通过后进入 `M-02.2`）。
- **下一步提案及理由**：建议 `cycle=5` 独立验收闭合 `DEF-03`/`DEF-04` 并接受进入 `M-02.2`（`platforms/macos/test_macos_host.m` 补齐工作台端到端三端一致回放、组合下划线像素回读、组合期重排/离屏保活、4K `< 1000 px²` 光标闪烁实测并标 `M-02` `待审`）。
- **复评或换量提案**：无。
- **向主 agent 提过的问题及得到的回答**：无。
- **证据位置**：
  - `docs/native-ime-and-workspace-host/evidence/cycle-5/red_before_fix.txt`
  - `docs/native-ime-and-workspace-host/evidence/cycle-5/ci_full.txt`
  - `docs/native-ime-and-workspace-host/evidence/cycle-5/self_audit.txt`
