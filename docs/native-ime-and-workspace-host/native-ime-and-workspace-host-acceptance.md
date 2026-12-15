# 验收记录：native-ime-and-workspace-host

## 未闭合缺陷

无未闭合缺陷（`M-01.1` 检出的 `DEF-01`、`DEF-02` 均已于提交 `02451c3` 修复并在 `cycle=2` 干净克隆独立复验闭合）。

### 本里程碑（`M-01`）已闭合缺陷摘要

- **DEF-01（已闭合 · `02451c3` · 原阻塞 `M-01.1`）**：IME `(start, len)` 范围跨边界转换 Int32 有符号溢出及 `decode_wire_key_event` 缺 Unicode 标量防护。已在 `src/app/session.mbt` 收敛至 `saturating_range_end` 与 `is_valid_unicode_scalar`，`cycle=2` 干净克隆先红（`a2a6fc5` `18/20`）后绿（`02451c3` `20/20`）且极端边界探针三后端 `21/21` 通过。
- **DEF-02（已闭合 · `02451c3` · 原阻塞 `M-01.1`）**：`WorkspaceSnapshot.cursor` 硬编码 `pointer_id=0` 与 `FrameCommit`/`InteractionState` 多副本漂移。已结构性上移 `active_pointer_id` 至 `AppCore` 并以 `AppCore::resolve_cursor()` 作为全窗口唯一权威来源，`cycle=2` 干净克隆先红后绿且多指针切换探针三后端 `21/21` 通过。

## 根因与范围

### DEF-01 卡片详情（已闭合 · 修复提交 `02451c3`）
- **根因机制 · 模块**：`跨边界丢字段` · `src/app`
- **能否在任务基线上复现**：否（基线 `8832106` 尚无标签 `15..20`、`ImeInsertText`/`ImeSetMarkedText` 分发及 `query_ime_*` 接口，由 `M-01.1` 新增代码引入）。
- **逃逸证明**：在修复前提交 `a2a6fc5` 干净克隆上运行全 7 步 CI 全绿；逃逸原因为原有测试未覆盖 `(start > 0, len = 2147483647)` 边界。`cycle=2` 独立回退 prod 文件至 `a2a6fc5` 复跑新回归测试，确认报 `Some(("", 2, 0)) != Some(("llo", 2, 3))`（退出码 `2`），恢复 `02451c3` 后通过。
- **逃逸类别**：**B 用例不足**（加范围边界转换缺少单一饱和加法不变量）。
- **同类普查**：全量扫描 `src/app/`、`src/wire/` 与 `platforms/shared/` 全部 `(start, len)` 加法与 `unsafe_to_char`：`src/app/session.mbt` 全部 4 处 IME 范围转换已统一经 `saturating_range_end`（`Int64` 饱和至 `[0, 2147483647]`），唯一 `unsafe_to_char` 已由 `is_valid_unicode_scalar` 防护；`src/wire/codec.mbt` 与 `platforms/shared/prism_wire.c` 均先校验 `utf16_len <= 1048576` 且拒绝非法负值。
- **复发判断**：首次出现，已于 `cycle=2` 闭合，无复发。
- **补救与验证**：已合入 `02451c3`；独立对抗探针覆盖 `(INT32_MIN, INT32_MIN)`、`(INT32_MIN, INT32_MAX)`、`(INT32_MAX, INT32_MAX)`、负 `len`、wire 拒绝负 `rep_start < -1` 及非法代理码位 `0xDFFF`/`0`/`-2147483648`，三后端全绿（证据：`docs/native-ime-and-workspace-host/evidence/cycle-2/acceptance_verify.txt`）。
- **阻塞判断依据**：原为当前里程碑阻塞缺陷，现已闭合，不再阻塞。

### DEF-02 卡片详情（已闭合 · 修复提交 `02451c3`）
- **根因机制 · 模块**：`多副本漂移` · `src/app`
- **能否在任务基线上复现**：否（`src/app/workspace.mbt` 为 `M-01.1` 新增）。
- **逃逸证明**：在修复前提交 `a2a6fc5` 干净克隆上全 7 步 CI 全绿；逃逸原因为原有测试全部硬编码 `pointer_id=0`。`cycle=2` 独立回退 prod 文件至 `a2a6fc5` 复跑新回归测试，确认报 `Arrow != ResizeEW`（退出码 `2`），恢复 `02451c3` 后通过。
- **逃逸类别**：**B 用例不足**（同时在结构上存在两处独立光标推导）。
- **同类普查**：全量检索 `src/app/` 全部非测试源码的 `resolve_cursor` 与 `pointer_id`：`AppSession::resolve_cursor`、`AppSession::query_interaction_state` 与 `src/app/workspace.mbt:1327` 全部唯一委托 `AppCore::resolve_cursor()`，已无任何第二副本或硬编码 `pointer_id=0` 光标推导。
- **复发判断**：首次出现，已于 `cycle=2` 闭合，无复发。
- **补救与验证（含结构性修改）**：已合入 `02451c3`；独立对抗探针覆盖多指针切换 `pointer_id=7 -> 2 -> leave` 下 `FrameCommit`/`InteractionState`/`WorkspaceSnapshot` 三处光标一致，三后端全绿（证据：`docs/native-ime-and-workspace-host/evidence/cycle-2/acceptance_verify.txt`）。
- **阻塞判断依据**：原为当前里程碑阻塞缺陷，现已闭合，不再阻塞。

## 下一步要达成的结果

- **所属里程碑与步**：`M-01` / `M-01.2`（`M-01.1` 已验收通过；完成 `M-01.2` 后标 `M-01` 为 `待审`）
- **要成立的不变量**：
  1. **向后兼容的 C-ABI 交互回调表与非重入查询扩展（编号要求 1、2，`D-03`）**：
     - 保留既有 `prism_window_host_vtable_t`（ABI v2）结构体布局、既有 16 项 C11 与 16 项 macOS 回归零修改通过；
     - 在 `src/spine_native/`（`spine_abi.h`/`spine_stub.c`/`spine_native.mbt`）与 `platforms/shared/prism_spine_bridge.{h,c}` 新增可选注册的 `prism_window_interaction_vtable_t`（v1，按 64 位 `window_handle` 路由同步 `caret_rect`/`selection_rects`/`hit_test_point` 与 `clipboard_write_utf16`/`clipboard_read_utf16` 回调），并新增非回调期纯查询/配置导出符号：`prism_window_set_platform`、`prism_window_query_interaction_state`、`prism_window_query_ime_rect_for_range`、`prism_window_query_ime_substring`、`prism_window_query_workspace_snapshot`；
     - 所有新增 C→MoonBit 字节传递一律使用 `moonbit_make_bytes_raw` + `#borrow` + 成对 `moonbit_decref`，跨调用零悬垂借用指针；同步回调重入保护（`PRISM_ERR_REENTRANCY`）与代际/销毁后句柄安全检查（`PRISM_ERR_INVALID_HANDLE`/`PRISM_ERR_DISPOSED`）覆盖全部新增查询符号；
     - `src/spine_native/` 与 `platforms/shared/` 严禁 `#include` 任何 macOS/Windows OS 头文件，保持单一 `foreign_library` 归档与 `moonbit_init == 1`，Clang `-std=c11 -Wall -Wextra -Werror` 与 C++17 `extern "C"` 兼容检查及 MSVC `-std:c11 -W4 -WX` 全部零警告。
  2. **C11 端工作台确定性轨迹回放与 `VirtualHost` 逐字段一致（编号要求 3、7(C11)，`D-04`，退休 `R-04`）**：
     - 在 `platforms/shared/test_c11_roundtrip.c` 驱动 `APP_KIND_WORKSPACE` 完整确定性事件轨迹，验证与 `VirtualHost`（`native`/`js`/`wasm-gc`）逐字段一致（业务状态、焦点身份、文本、UTF-16 选区、组合串、光标类型、指针捕获及存活计数）；
     - 实测 `100,000` 行窗口化存活 `OwnerScope`/布局/场景/塑形数受常数上界约束；
     - 实测同步 `TextLayoutQuery` 回调（`caret_rect`/`selection_rects`/`hit_test_point`）与剪贴板回调（`clipboard_write_utf16`/`clipboard_read_utf16`）端到端往返、IME 组合期同 key 重排与焦点行离屏滚回零丢态、Emoji 代理对、`Primary+Z` 撤销、分栏跨界拖拽与 `PointerCancel` 捕获释放、滚轮静止指针 `IBeam`↔`PointingHand` 切换、`Tab`/模态 `FocusTrap`；
     - 实测 4K 视口（`3840 × 2160`）下仅光标闪烁单帧重绘面积 `< 1000 px²` 且 `text_measure_calls == 0`；
     - 实测销毁窗口后 `runtime_clean=1`（`@delta`/`@layout`/`@focus`/`@locus` 全部归零）、`active_sessions=0`、`active_windows=0`、`bytes_rc` 严格配平。
  3. **早期三平台 CI 反馈与草稿 PR（退休 `R-03`）**：
     - 推送分支至 `origin native-ime-and-workspace-host`，创建草稿 PR（`gh pr create --draft --base main --head native-ime-and-workspace-host --fill`）并观察三平台 `ci.yml` 运行结果（用 `gh run list --commit` + `gh run watch --exit-status`），核验 `ubuntu-latest`（`PRISM_C11=required`）、`macos-latest`（`PRISM_MACOS=required`）与 `windows-latest`（`PRISM_WINDOWS=required` MSVC `-std:c11 -W4 -WX`）零警告通过，留存运行 ID 与日志证据至 `evidence/cycle-3/`。
- **输入范围与判定标准**：
  - 覆盖全部新增 C-ABI 符号的正向往返与负向边界（空指针、过期/已销毁句柄、越界范围 `len = INT32_MAX`、重入调用拒绝、超长/截断/非零填充 UTF-16 事件、零泄漏 teardown）。
  - 所有改动文件经 `bash scripts/update-mbti.sh` 与 `moon fmt --check ./src README.mbt.md` 零漂移通过，`.deps/{delta,layout,locus}` 零污染。
- **本步完成条件**：
  1. `src/spine_native/`、`platforms/shared/prism_spine_bridge.{h,c}` 与 `platforms/shared/test_c11_roundtrip.c` 完成全部扩展与实测断言。
  2. 本地运行 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` 全 7 步零警告通过，并存输出至 `docs/native-ime-and-workspace-host/evidence/cycle-3/`。
  3. 推送分支并建立草稿 PR，确认三平台 CI（含 `windows-latest` MSVC `-std:c11 -W4 -WX`）运行结果并留存证据至 `docs/native-ime-and-workspace-host/evidence/cycle-3/`。
  4. 标 `M-01` 为 `待审`（在设计文档里程碑表更新 `M-01` 状态），提交检查点 commit 并填写「工作者提案」。
- **下一圈可二元判定的预期**：
  1. `src/spine_native/` 与 `platforms/shared/prism_spine_bridge.{h,c}` 交付 `D-03` 全部可选交互回调与非重入查询导出符号，既有 v2 vtable 与 16 项 macOS 回归零破坏，`moonbit_init == 1`，C11/C++17 零警告且零 OS 头文件 `#include`。
  2. `test_c11_roundtrip.c` 新增并全部通过 `APP_KIND_WORKSPACE` 确定性回放、100k 上界、同步 `TextLayoutQuery`/剪贴板回调、IME 组合重排与离屏保活、4K 光标闪烁 `< 1000 px²` & `text_measure_calls == 0` 及销毁 `bytes_rc` 配平 / `runtime_clean=1`，本地 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` 在干净克隆上全 7 步零警告通过。
  3. 草稿 PR 已推送并取得三平台 GitHub Actions（`ubuntu-latest`/`macos-latest`/`windows-latest`）全绿实测证据（关闭 `R-03`、`R-04`），`M-01` 已标 `待审`。
- **预计投入**：工作者 `M-01.2` 约 `15–20m` + 草稿 PR 三平台 CI 约 `6–8m` + 独立验收（`cycle=3`）约 `6m`。

## 门禁

- **当前待新增通过**：
  - `platforms/shared/test_c11_roundtrip.c` 新增 `APP_KIND_WORKSPACE` 确定性回放、同步 `TextLayoutQuery`/剪贴板回调、IME/重排/离屏保活、4K `< 1000 px²` 光标闪烁、非重入查询与越界/句柄负向边界断言；
  - 草稿 PR 三平台 GitHub Actions（`ubuntu-latest` `PRISM_C11=required`、`macos-latest` `PRISM_MACOS=required`、`windows-latest` `PRISM_WINDOWS=required`）全绿。
- **完成应绿且不得退化**：
  - `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh`（全 7 步零警告，含 `moon fmt --check`、`.mbti` 零漂移、`native`/`js`/`wasm-gc`、`C11_ROUNDTRIP_PASS`、`MACOS_HOST_PASS`、`WINDOWS_STATIC_OK`、`.deps/*` 零污染）；
  - 负向门禁 `PRISM_WINDOWS=required bash scripts/test-native-hosts.sh` 在 macOS 上必须返回非零退出码。

## 工作者提案

- **本步（`M-01.2`）完成了什么**：
  1. **向后兼容的 C-ABI 可选交互回调表与非重入查询扩展（`D-03`、编号要求 1 & 2）**：
     - 完整保留既有 `prism_window_host_vtable_t`（ABI v2）结构体布局、16 项 C11、16 项 macOS 及 16 项 Windows 回归零修改通过；将 `prism_rect_t` 统一归口至 `src/spine_native/spine_abi.h`（去除 `platforms/shared/prism_wire.h` 重复定义），并在 `prism_session_diagnostics_t` 末尾追加 `focus_clean` 与 `registered_editors`。
     - 在 `src/spine_native/{spine_abi.h,spine_stub.c,spine_native.mbt,moon.pkg}` 与 `platforms/shared/prism_spine_bridge.{h,c}` 新增可选注册的 `prism_window_interaction_vtable_t`（ABI v1，按 64 位 `window_handle` 路由同步 `caret_rect`/`selection_rects`/`hit_test_point` 与 `clipboard_write_utf16`/`clipboard_read_utf16` 回调），并在 `window_create`/`window_create_utf16_probe` 完成后自动通过 `set_window_text_layout_query` 与 `set_window_clipboard_handlers` 挂载委托（遵循 `N-02`；未注册交互回调的窗口自动平滑回退）。
     - 新增 5 个非回调期纯查询/配置导出符号及对应桥接包装：`prism_window_set_platform`、`prism_window_query_interaction_state`、`prism_window_query_ime_rect_for_range`、`prism_window_query_ime_substring`、`prism_window_query_workspace_snapshot`；全部覆盖 `in_host_callback` 重入拒绝（`PRISM_ERR_REENTRANCY`）与非法/过期/已销毁句柄拒绝（`PRISM_ERR_STALE_WINDOW`）；升级 `prism_bridge_dispatch_event` 与 `prism_bridge_window_dispatch_event` 支持变长 UTF-16 LE 事件（标签 `12..22`），严格配对 `moonbit_make_bytes_raw` + `#borrow` + `moonbit_decref`，跨调用零悬垂借用指针；更新 `src/spine_native/pkg.generated.mbti` 与 `src/spine_native/spine_native_test.mbt`。
  2. **C11 端工作台确定性轨迹回放与全量边界实测（`D-04`、编号要求 3 & 7(C11)、关闭 `R-04`）**：
     - 在 `platforms/shared/test_c11_roundtrip.c` 新增 3 项完整测试（Test 17–19，C11 总数 `16 -> 19`）：
       - **Test 17（`test_interaction_vtable_and_query_boundaries`）**：验证 v1 交互表版本/大小校验、NULL 出参、非法/未知/已销毁句柄拒绝（含 `stale_handle_rejects` 计数）、非工作台窗口 `PRISM_ERR_NOT_AVAILABLE`、未获焦编辑器 `valid==0`、`query_ime_substring` 缓冲过小（`PRISM_ERR_BUFFER_TOO_SMALL`）与 `len=INT32_MAX` 饱和无溢出（`DEF-01` 跨 C-ABI 覆盖）、`measure_text`/`caret_rect`/`clipboard_write_utf16` 三类回调内重入全部 5 个新符号均返回 `PRISM_ERR_REENTRANCY`、变长 UTF-16 畸形包拒绝与 `bytes_rc` 严格配平。
       - **Test 18（`test_workspace_deterministic_replay_parity`）**：在 `APP_KIND_WORKSPACE` 上执行与 `src/app/workspace_test.mbt` 完全一致的 24 步 `workspace_core_trajectory()`，逐字段核对 `WorkspaceSnapshot`（`split_first_size=220.0`、`tree_visible_count=24`、`table_item_count=100000`、`table_mounted_count<=25`、`active_row_index=2`、`active_row_mount_count=1`、`focused_key="editor-row-0"`、`editor_text="Hello世界🚀"`、`sel=[9,9]`、`modal_confirm_count=1`、存活计数常数上界）与 `InteractionState`，并核对同步 `caret_rect`/`selection_rects`/`clipboard_write_utf16`/`clipboard_read_utf16` 回调真实触发且主机剪贴板保存精确 UTF-16 内容。
       - **Test 19（`test_workspace_full_interaction_ime_4k_blink_and_zero_leak`）**：实测分栏跨界负坐标拖拽与 `PointerCancel` 捕获释放、静止非零 `pointer_id=1` 滚轮 `IBeam`↔`PointingHand` 三处光标一致、编辑器点击触发 `hit_test_point`、`Tab`/模态 `FocusTrap`、`ContextMenu` 选择 `"pin-row"`、嵌套滚动 IME 组合（`+20px` 滚动候选框与范围框精确 `-20.0px` 平移、同 key 重排 `+72.0px` 零卸载、滚至第 5000 行离屏 100k 常数上界与零断词）、Emoji 代理对、外部剪贴板注入与 `set_platform(Windows)` `Meta+Z` vs `Ctrl+Z` 切换、4K（`3840×2160 @ 2.0x`）光标闪烁 `layout_patches==0` & `text_measure_calls==0` & 宿主 `measure_calls` 增量为 `0` & `damage_rect_count==1` & `0 < damage_area < 1000 px²`，以及关闭窗口后 `focus_clean=1`/`registered_editors=0`/`is_strictly_clean=1`/`pool.active_count=0`/`native_objects_live=0`/`runtime_clean=1`。
  3. **草稿 PR 与三平台 GitHub Actions 早期实测（关闭 `R-03`）**：
     - 推送分支 `native-ime-and-workspace-host`（代码提交 `852bd66`）并开启草稿 PR `#4`（`https://github.com/fluxionlab/prism/pull/4`）。
     - GitHub Actions Run `49556564375`（`https://github.com/fluxionlab/prism/actions/runs/49556564375`）三平台全绿通过：`ubuntu-latest`（`1m21s`，`C11_ROUNDTRIP_PASS tests=19 bytes_rc=135/135`）、`windows-latest`（`1m49s`，MSVC `-std:c11 -W4 -WX` `-MT` 零警告、`C11_ROUNDTRIP_PASS tests=19`、`WINDOWS_HOST_PASS tests=16 bytes_rc=101/101`）、`macos-latest`（首次排队 15m 被 runner 取消，重跑后 `1m13s` 全绿：`C11_ROUNDTRIP_PASS tests=19`、`MACOS_HOST_PASS tests=16 bytes_rc=99/99`）。
     - 标 `M-01` 为 `待审`（`docs/native-ime-and-workspace-host/native-ime-and-workspace-host.md`）。
- **实际投入**：实现与本机自查约 `12m`，三平台 CI 等待（含 `macos-latest` 首次队列取消后按「资源等待不结束轮次」重跑）约 `26m`，总墙钟约 `38m`。
- **对照预期的完成情况**：
  1. 预期 1（`D-03` 可选交互回调与 5 个非重入查询、v2 兼容、`moonbit_init==1`、C11/C++17 零警告、零 OS 头文件）→ 已全部完成并自查通过（含 `-Wpedantic -Wshadow -Wstrict-prototypes -Wconversion -Wsign-conversion` 零警告；证据：`docs/native-ime-and-workspace-host/evidence/cycle-3/ci_full.txt`、`self_audit.txt`）。
  2. 预期 2（`test_c11_roundtrip.c` 19/19 通过，覆盖工作台回放、100k 上界、同步 `TextLayoutQuery`/剪贴板、IME 组合重排/离屏保活、4K `< 1000 px²` & `text_measure_calls==0`、`bytes_rc=135/135`、`runtime_clean=1`）→ 已完成且本地全 7 步 CI 与负向 `PRISM_WINDOWS=required`（退出码 `1`）均通过（证据：`docs/native-ime-and-workspace-host/evidence/cycle-3/ci_full.txt`、`self_audit.txt`）。
  3. 预期 3（草稿 PR `#4` 与三平台 CI `49556564375` 全绿、`M-01` 标 `待审`）→ 已完成（证据：`docs/native-ime-and-workspace-host/evidence/cycle-3/ci_three_platform.txt`）。
- **进度量的本步值及来源**：建议验收者在复验闭合 `M-01` 后将 `未达成的编号要求项(down)` 由 `8` 更新为 `5`（覆盖闭合编号要求 2 及 `M-01` 竖切，并退休风险 `R-03`、`R-04`；具体数字由验收者独立判定）。
- **下一步提案及理由**：由独立验收者（`cycle=3`）对 `M-01` 完整复验后验收通过并推进至 `M-02.1`（实现 `platforms/macos/prism_macos_text.{h,m}` 同步 CoreText 零重塑形查询与 `platforms/macos/prism_macos_host.{h,m}` 全套 `NSTextInputClient`、键盘、滚轮、`NSPasteboard`、捕获与 5 种 `NSCursor` 桥接）。
- **复评或换量提案**：无（进度量与圈计划按预期推进，无结构性阻塞）。
- **向主 agent 提过的问题及得到的回答**：无。
