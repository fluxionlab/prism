# 验收记录：native-ime-and-workspace-host

## 未闭合缺陷

### DEF-01（阻塞 · `M-01.1`）：IME `(start, len)` 范围跨边界转换发生 Int32 有符号溢出，破坏文档内容并截断查询结果
- **现象**：在编辑框内容 `"Hello"` 上：① 合法上行 wire 事件 `HostEvent::ImeInsertText(text="X", rep_start=1, rep_len=2147483647)` 被协议层接受后，`src/app/session.mbt:902` 计算 `rep_start + rep_len` 溢出为 `-2147483648`，`TextRange::new(1, -2147483648)` 反向钳位为 `[0, 1]`，将 `"Hello"` 破坏为 `"Xello"`（错误删除光标前的 `'H'`，而非替换 `[1, 5]` 得到 `"HX"`）；② `AppSession::query_ime_substring(2, 2147483647)`（`src/app/session.mbt:1300`）溢出返回 `Some(("", 2, 0))` 而非 `Some(("llo", 2, 3))`；③ `AppSession::query_ime_rect_for_range(2, 2147483647)`（`src/app/session.mbt:1257`）溢出返回 `actual_len=0` 而非 `3`；④ 同类位置 `ImeSetMarkedText`（`src/app/session.mbt:850,856,859`）对 `sub_sel_start + sub_sel_len` 与 `rep_start + rep_len` 存在同样 Int32 溢出；⑤ 同文件 `decode_wire_key_event`（`src/app/session.mbt:185`）对 `key_arg > 0` 直接调用 `unsafe_to_char()`，绕过 wire 直接调 `AppSession::dispatch_event` 时缺少合法 Unicode 标量值（非代理区间且 `<= 0x10FFFF`）防护。
- **当前失败证据**（干净克隆 `a2a6fc5` 对抗探针，详见 `docs/native-ime-and-workspace-host/evidence/cycle-1/acceptance_verify.txt`）：
  ```text
  PROBE_SUB=|2|0
  PROBE_RECT=2|0
  PROBE_AFTER_INSERT=Xello
  ```
- **阻塞判断**：**阻塞**（位于本任务 `M-01.1` 新建代码 `src/app/session.mbt` 中，违反编号要求 2 协议边界语义正确性与编号要求 5 `NSTextInputClient` `NSRange` 查询/替换语义，且残余容忍为 `0`）。

### DEF-02（阻塞 · `M-01.1`）：`WorkspaceSnapshot.cursor` 硬编码 `pointer_id=0`，与 `FrameCommit.cursor` / `InteractionState.cursor` 多副本漂移
- **现象**：`src/app/workspace.mbt:1327` 独立调用 `cursors.resolve_cursor(router, scene, pointer_id=0)`，而 `AppSession::resolve_cursor()`（`src/app/session.mbt:442-448`）与 `InteractionState` 按 `active_pointer_id` 解析。当事件携带非 0 指针 ID（如 `PointerMove(pointer_id=1, x=224.0, y=200.0, modifiers=0)` 悬停分栏分割条）时，`FrameCommit.cursor` 与 `InteractionState.cursor` 为 `ResizeEW (3)`，但 `WorkspaceSnapshot.cursor` 返回 `Arrow (0)`。
- **当前失败证据**（干净克隆 `a2a6fc5` 对抗探针，详见 `docs/native-ime-and-workspace-host/evidence/cycle-1/acceptance_verify.txt`）：
  ```text
  PROBE_CURSOR frame=3 ist=3 snap=0
  ```
- **阻塞判断**：**阻塞**（位于本任务 `M-01.1` 新建代码 `src/app/workspace.mbt` 中，违反设计决定 `D-02` 单一权威光标解析与编号要求 3 统一工作台快照一致性，且残余容忍为 `0`）。

## 根因与范围

### DEF-01 卡片详情
- **根因机制 · 模块**：`跨边界丢字段` · `src/app`
- **能否在任务基线上复现**：否（基线 `8832106` 尚无标签 `15..20`、`ImeInsertText`/`ImeSetMarkedText` 分发及 `query_ime_*` 接口，完全由 `M-01.1` 新增代码引入）。
- **逃逸证明**：在修复前提交 `a2a6fc5` 的干净克隆上运行工作者全部验收命令（`PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh`），全 7 步 100% 通过（`native 135/135`、`js 132/132`、`wasm-gc 132/132`、`C11 tests=16`、`macOS tests=16`、`WINDOWS_STATIC_OK`）；逃逸原因为现有测试仅使用小整数范围长度，**没有覆盖 `(start > 0, len = 2147483647)` 边界的相关测试**。
- **逃逸类别**：**B 用例不足**（加范围边界转换缺少单一饱和加法不变量）。
- **同类普查**：全量扫描 `src/app/`、`src/wire/` 与 `platforms/shared/` 中全部 `(start, len)` 加法、`unsafe_to_char` 与变长长度计算：
  - `src/app/session.mbt` 共 4 处 IME `(start, len)` 加法（lines 850, 856, 859, 902, 1257, 1300，其中 line 850/856/859 属 `ImeSetMarkedText`、line 902 属 `ImeInsertText`、line 1257 属 `query_ime_rect_for_range`、line 1300 属 `query_ime_substring`）及 1 处 `unsafe_to_char`（line 185）；
  - `src/wire/codec.mbt` 与 `platforms/shared/prism_wire.c` 的 `utf16_len` 均先校验 `<= HOST_EVENT_MAX_UTF16_LEN (1048576)`，协议编解码路径无溢出（`clang -Wconversion -Wsign-conversion` 零警告）。
- **复发判断**：首次出现（非复发）。
- **补救**：在 `src/app/session.mbt` 全部 4 处 IME 范围转换使用统一饱和/无溢出计算（不翻转 `start..end`），为 `decode_wire_key_event` 补充 Unicode 标量值防护，并在 `src/app/workspace_test.mbt` 补充覆盖全部 4 处入口的大长度边界回归测试（三后端全绿）。
- **阻塞判断依据**：按概念 8，位于本步新增产品代码、由本任务改动造成、破坏合法协议输入下的文档内容与 `NSTextInputClient` 查询语义，属当前里程碑阻塞缺陷。

### DEF-02 卡片详情
- **根因机制 · 模块**：`多副本漂移` · `src/app`
- **能否在任务基线上复现**：否（`src/app/workspace.mbt` 为 `M-01.1` 新增）。
- **逃逸证明**：在 `a2a6fc5` 干净克隆上运行 `scripts/ci.sh` 全绿；`workspace_test.mbt` 中所有指针事件均硬编码 `pointer_id=0`，**没有覆盖非 0 `pointer_id` 的光标快照一致性测试**。
- **逃逸类别**：**B 用例不足**（同时在结构上存在两处独立光标推导）。
- **同类普查**：全量扫描 `src/app/` 所有 `resolve_cursor`、`pointer_id=0` 与 `active_pointer_id` 引用；仅 `src/app/workspace.mbt:1327` 硬编码 `pointer_id=0`，其余（`AppSession::resolve_cursor` 与 `AppSession::query_interaction_state`）均使用 `active_pointer_id`。
- **复发判断**：首次出现（非复发）。
- **补救（含结构性要求）**：消除多处独立推导，使 `WorkspaceSnapshot.cursor`、`InteractionState.cursor` 与 `FrameCommit.cursor` 共享同一权威解析来源（随 `active_pointer_id` 一致更新），并补充非 0 `pointer_id` 的回归断言。
- **阻塞判断依据**：按概念 8，位于本步新增产品代码、违反 `D-02` 单一权威与编号要求 3 统一快照一致性，属当前里程碑阻塞缺陷。

## 下一步要达成的结果

- **所属里程碑与步**：`M-01` / `M-01.1`（续用同一工作者修复 `DEF-01` 与 `DEF-02` 后复验；`M-01` 保持 `开放`）
- **要成立的不变量**：
  1. **保留 `M-01.1` 已通过的全部不变量零退化**：单向无环包依赖与根包隔离、标签 `1..22` 8 字节对齐协议与 C11 严格编译零警告、100k 行窗口化常数上界、组合期同 key 重排与离屏滚回零丢态、4K 光标闪烁 `< 1000 px²` & `text_measure_calls == 0`、销毁后 `is_strictly_clean() == true`。
  2. **闭合 `DEF-01`（跨边界 IME 范围无溢出与标量防护）**：
     - 对编辑器任意非空文本（含 ASCII/CJK/Emoji 代理对），当 `start >= 0` 且 `len` 为任意非负 `Int32`（含 `2147483647`）时：
       - `HostEvent::ImeInsertText(text, rep_start, rep_len)` 与 `HostEvent::ImeSetMarkedText(text, sub_sel_start, sub_sel_len, rep_start, rep_len)` 将范围端界无溢出钳位至文本末尾，绝不因 32 位加法回绕为负值而反转选区或误删光标前内容；
       - `AppSession::query_ime_substring(start, len)` 与 `AppSession::query_ime_rect_for_range(start, len)` 同样无溢出钳位至文本末尾，返回真实的截断子串、矩形与 `(actual_start, actual_len)`；
       - 直接调用 `AppSession::dispatch_event` 传入非法代理码位或越界 `key_arg` 的 `KeyEvent` 时不会调用 `unsafe_to_char()` 产生非法字符。
  3. **闭合 `DEF-02`（单一权威光标来源）**：
     - `WorkspaceSnapshot.cursor`、`InteractionState.cursor` 与 `FrameCommit.cursor` 对任意合法非负 `pointer_id`（含 `pointer_id=0` 与 `pointer_id=1`）100% 一致，不再存在 `workspace.mbt` 独立硬编码 `pointer_id=0` 的第二推导副本。
- **输入范围与判定标准**：
  - 在 `src/app/workspace_test.mbt` 中补充可先红后绿的回归用例：覆盖 `(start=2, len=2147483647)` 下的 `query_ime_substring`、`query_ime_rect_for_range`、`ImeSetMarkedText` 与 `(rep_start=1, rep_len=2147483647)` 下的 `ImeInsertText`（在 `"Hello"` 上产生 `"HX"` 而非 `"Xello"`），以及 `PointerMove(pointer_id=1, x=224.0, y=200.0, modifiers=0)` 下三处光标同为 `ResizeEW`（并在离开视口后同回 `Arrow`）。
  - 所有既有与新增测试在 `native`、`js`、`wasm-gc`、C11 与 macOS 原生宿主全绿。
- **本步完成条件**：
  1. `DEF-01` 与 `DEF-02` 均已修复，且在「工作者提案」中给出先红后绿证据（修复前复现失败输出 + 修复后回归通过输出）。
  2. `bash scripts/update-mbti.sh` 与 `moon fmt --check ./src README.mbt.md` 通过，无未跟踪生成物。
  3. `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` 全 7 步零警告通过，并存输出至 `docs/native-ime-and-workspace-host/evidence/cycle-2/`。
  4. 提交新的检查点 commit 并更新「工作者提案」。
- **下一圈可二元判定的预期**：
  1. `DEF-01` 四处 IME 范围边界（`ImeSetMarkedText`、`ImeInsertText`、`query_ime_substring`、`query_ime_rect_for_range`）在 `len = 2147483647` 下全部无溢出、不破坏前文内容，`decode_wire_key_event` 拒绝非法 `key_arg` 标量值。
  2. `DEF-02` 在 `pointer_id=1` 悬停分栏分割条时 `FrameCommit.cursor == InteractionState.cursor == WorkspaceSnapshot.cursor == ResizeEW`，且 `src/app/workspace.mbt` 中无独立硬编码 `pointer_id=0` 光标推导。
  3. `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` 在最新检查点干净克隆上全 7 步零警告通过（`native`/`js`/`wasm-gc`、`C11 tests>=16`、`macOS tests=16`、`WINDOWS_STATIC_OK`、`.deps/*` 零污染）。
- **预计投入**：续用同一工作者约 `4–5m` + 独立验收（`cycle=2`）约 `4m`。

## 门禁

- **当前应红 / 待新增通过**：
  - `src/app/workspace_test.mbt` 新增 `DEF-01`（`len = 2147483647` 覆盖 `query_ime_substring`、`query_ime_rect_for_range`、`ImeSetMarkedText`、`ImeInsertText` 与非法 `key_arg` 防护）回归测试；
  - `src/app/workspace_test.mbt` 新增 `DEF-02`（非 0 `pointer_id` 下 `FrameCommit`/`InteractionState`/`WorkspaceSnapshot` 光标一致）回归测试。
- **完成应绿且不得退化**：
  - `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh`（全 7 步零警告，含 `moon fmt --check`、`.mbti` 零漂移、`native`/`js`/`wasm-gc`、`C11_ROUNDTRIP_PASS`、`MACOS_HOST_PASS`、`WINDOWS_STATIC_OK`、`.deps/*` 零污染）。

## 工作者提案

- **本步做了什么（`M-01.1` 第 1 次续用，闭合 `DEF-01` 与 `DEF-02`）**：
  1. **修复 `DEF-01`（跨边界 IME `(start, len)` 无溢出饱和转换与 Unicode 标量防护）**：
     - 在 [src/app/session.mbt](file:///Users/draco/Work/fluxionlab/prism/native-ime-and-workspace-host/src/app/session.mbt) 引入单一权威无溢出饱和端界计算函数 `saturating_range_end(start, len)`（`Int64` 求和并钳位至 `[0, 2147483647]`），统一替换全部 4 处 IME `(start, len)` 入口：`ImeSetMarkedText`（`sub_sel_start + sub_sel_len` 与 `rep_start + rep_len`）、`ImeInsertText`（`rep_start + rep_len`）、`query_ime_rect_for_range` 与 `query_ime_substring`（含负 `start` 防护）。
     - 新增 `is_valid_unicode_scalar(cp)`（`1..=0x10FFFF` 排除代理区间 `0xD800..=0xDFFF`），在 `decode_wire_key_event` 中调用 `unsafe_to_char()` 前强制校验，杜绝绕过 wire 直接调用 `AppSession::dispatch_event` 时传入代理或越界码位产生非法字符。
     - 同类普查确认 `src/app/` 与 `src/wire/` 无其它 `unsafe_to_char` 或未防护 `(start, len)` 加法位置（`src/wire/codec.mbt` 与 `platforms/shared/prism_wire.c` 的 `utf16_len` 均先校验 `<= 1048576`）。
  2. **修复 `DEF-02`（结构性消除第二光标副本，建立单一权威 `AppCore::resolve_cursor`）**：
     - 将 `active_pointer_id` 上移至 `AppCore`（[src/app/blueprint.mbt](file:///Users/draco/Work/fluxionlab/prism/native-ime-and-workspace-host/src/app/blueprint.mbt)），新增单一权威方法 `AppCore::resolve_cursor()`。
     - `AppSession::resolve_cursor()`、`AppSession::query_interaction_state()`（[src/app/session.mbt](file:///Users/draco/Work/fluxionlab/prism/native-ime-and-workspace-host/src/app/session.mbt)）与 [src/app/workspace.mbt](file:///Users/draco/Work/fluxionlab/prism/native-ime-and-workspace-host/src/app/workspace.mbt) 中 `WorkspaceSnapshot.cursor` 全部改走 `core.resolve_cursor()`，彻底消除 `workspace.mbt` 硬编码 `pointer_id=0` 的第二光标推导副本。
     - 同类普查确认 `src/app/` 所有非测试源码已零 `pointer_id=0` 硬编码光标推导。
  3. **先红后绿回归证据（[src/app/workspace_test.mbt](file:///Users/draco/Work/fluxionlab/prism/native-ime-and-workspace-host/src/app/workspace_test.mbt)）**：
     - **修复前先红**（`evidence/cycle-2/red_before_fix.txt`，`moon test --target native ./src/app` 退出码 `2`，`18 passed / 2 failed`）：
       - `DEF-01 regression` 失败于目标断言：`Some(("", 2, 0)) != Some(("llo", 2, 3))`；
       - `DEF-02 regression` 失败于目标断言：`Arrow != ResizeEW`（`pointer_id=1` 悬停分栏分割条时 `snap1.cursor` 漂移为 `Arrow`）。
     - **修复后全绿**（`evidence/cycle-2/green_after_fix.txt` 与 `evidence/cycle-2/ci_full.txt`）：
       - 同一回归测试在 `src/app` 通过 `20/20`（验证 `query_ime_substring(2, 2147483647) == Some(("llo", 2, 3))`、`query_ime_rect_for_range(2, 2147483647)` 返回 `(2, 3)`、`ImeSetMarkedText` 在 `sub_sel_len=INT32_MAX, rep_len=INT32_MAX` 下保留前文 `'H'`、`ImeInsertText(rep_start=1, rep_len=2147483647)` 产出 `"HX"`、Emoji 代理对边界、非法 `key_arg=0xD800/0x110000` 安全防护，以及 `pointer_id=1` 下 `FrameCommit`/`InteractionState`/`WorkspaceSnapshot` 三处光标在 `ResizeEW` → `IBeam` → 滚轮 `PointingHand` → 离窗 `Arrow` 全程 100% 一致）；
       - 全 7 步 CI `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` 零警告通过：`native 137/137`、`js 134/134`、`wasm-gc 134/134`、`moonbit_init == 1`、`C11_ROUNDTRIP_PASS tests=16 bytes_rc=59/59 runtime_clean=1`、`MACOS_HOST_PASS tests=16 bytes_rc=99/99 runtime_clean=1`、`WINDOWS_STATIC_OK`、`.mbti` 零漂移、`.deps/*` 零污染。
  - `M-01` 保持 `开放`（待 `M-01.2` 完成后标 `待审`）。
- **实际投入**：约 `4m` 活动墙钟（符合预计 `4–5m`）。
- **对照预期的完成情况**：
  - 预期 1（`DEF-01` 四处 IME 范围转换在 `len = 2147483647` 下无溢出且不破坏前文，`decode_wire_key_event` 具合法 Unicode 标量防护）→ **已达成**（证据：`evidence/cycle-2/red_before_fix.txt` → `evidence/cycle-2/green_after_fix.txt`）。
  - 预期 2（`DEF-02` 消除 `workspace.mbt` 硬编码 `pointer_id=0`，`pointer_id=1` 下三处光标一致为 `ResizeEW`）→ **已达成**（证据：`evidence/cycle-2/red_before_fix.txt` → `evidence/cycle-2/green_after_fix.txt`）。
  - 预期 3（`PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` 全 7 步零警告通过且 `.deps/*` 零污染）→ **已达成**（证据：`evidence/cycle-2/ci_full.txt`）。
- **进度量的本步值及来源**：待验收者独立复验确认；`M-01.1` 全部阻塞缺陷已修复，预期 `M-01.2` 完成后关闭 `M-01`（`8 → 5`）。
- **下一步提案及理由**：验收者 `cycle=2` 复验闭合 `DEF-01`/`DEF-02` 并接受 `M-01.1` 后，推进 **`M-01.2`**（扩展 `src/spine_native/` 与 `platforms/shared/prism_spine_bridge.{h,c}` 交互回调表与非重入查询、`test_c11_roundtrip.c` 工作台轨迹回放一致与 4K 光标闪烁实测，并推送分支开启草稿 PR）。
- **复评或换量提案**：无。
- **向主 agent 提过的问题及回答**：无。
- **证据位置**：
  - `docs/native-ime-and-workspace-host/evidence/cycle-2/red_before_fix.txt`
  - `docs/native-ime-and-workspace-host/evidence/cycle-2/green_after_fix.txt`
  - `docs/native-ime-and-workspace-host/evidence/cycle-2/ci_full.txt`
