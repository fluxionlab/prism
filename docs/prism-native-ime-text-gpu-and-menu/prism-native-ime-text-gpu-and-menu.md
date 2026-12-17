```text
status: 已完成
design-round: 0/3
cycle: 6/6
current-milestone: M-04
milestones: 4/4
risks: 4/4
progress: open_requirements(down): 10, 10, 6, 6, 6, 1, 0
reentries: 0
next-step: 无（任务已完成）
```

# 设计文档：原生宿主输入法、文本排版、GPU 自愈与菜单路由闭环

## 1. 背景与基线

- **任务来源**：队列 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v3/prism-v3.md` 的 **Q-02**（与并行 **Q-01** `prism-core-clock-rc-and-widgets` 严格零文件交集）。
- **基线 Git Revision**：`15f315a3358e66e324cb2533dc3edd13b93710d9`（分支 `prism-native-ime-text-gpu-and-menu`，干净工作树）。
- **工具链与只读上游**：
  - MoonBit：`moon 0.1.20261207 (454d7df 2026-12-07)`；Node.js：`v26.13.0`。
  - `.deps/delta`：`7a803b7c2da4c4f4e5f927fd14d47aaf78712b8e`；`.deps/layout`：`7467dbdef280e34346c05edfedc44619750ad272`；`.deps/locus`：`86bb2d8474acc2eb1a07abc5231d6258119be721`（只读）。
- **基线实测结果**（证据：`docs/prism-native-ime-text-gpu-and-menu/evidence/d0/baseline-ci.log`，实测耗时 `62s`）：
  - `DOCS_CHECK_PASS docs=4 links=55 scanned_files=142 root_pub=1 app_leaks=0`
  - `RC_CLEANUP_SELF_TEST_PASS cases=6` & `RC_CLEANUP_PASS files=38 audited_structs=25 closure_enums=2 violations=0 unknown=0`
  - 三后端同构测试：Native `192/192`、JS `189/189`、Wasm-GC `189/189`
  - C11 往返套件：`C11_ROUNDTRIP_PASS tests=33` + `ENDURANCE_200_C11_PASS rounds=250`
  - macOS 原生宿主套件：`MACOS_HOST_PASS tests=60` + `ENDURANCE_200_MACOS_PASS rounds=200` + `prism_demo_app` 双烟测（基线日志实测 `dl_api=1 dl_ticks=9 fb_ticks=10`，坐实 `CADisplayLink` 就绪时备用定时器仍在空转）
  - 非 Windows 静态检查：`WINDOWS_STATIC_OK`
- **基线最小实验**（证据：`docs/prism-native-ime-text-gpu-and-menu/evidence/d0/exp-ensure-deps.log`）：
  - 当 `.deps/delta` 指向假 `*/_build/delta` 目录（含 `moon.mod`）时，运行 `bash scripts/ensure-deps.sh` 后符号链接仍留在 `_build` 路径未自愈，证实 `scripts/ensure-deps.sh:46` 缺口。

## 2. 目标与完成定义

| Task 目标 / 编号要求 | 承重 | 确立方式 | 覆盖里程碑 |
|---|---|---|---|
| **核心目标 1**：原生真窗 IME、国际键盘、CoreText 尾换行空行与 VSync 候选框/捕获同步 | — | 契约 `C-01`（`test_macos_host.m` + `test_windows_host.cpp` + 静态契约 + 三平台 CI） | M-01, M-03 |
| **核心目标 2**：GPU 设备/表面丢失自愈、规范原生菜单与焦点优先快捷键、共享 C11 溢出/OOM、空闲定时器降噪与 CI/依赖自愈 | — | 契约 `C-02`（`test_c11_roundtrip.c` + `test_macos_host.m` + `prism_demo_app` + `test_windows_host.cpp` + `prism_demo_app.exe` + `ensure-deps.sh` 自愈检验） | M-01, M-02, M-03 |
| **核心目标 3**：严守零交集边界、三平台 CI 全绿并合入 `main` 且干净克隆复验通过 | — | 契约 `C-03`（`git diff --name-only` 边界核查 + `scripts/ci.sh` + `scripts/check-docs.sh` + `gh pr checks --watch` + `origin/main` 干净克隆验收） | M-04 |
| `REQ-01` macOS `keyDown: -> NSTextInputContext` & `Option` 字符 | 核心目标 1 | `test_macos_host.m` 真实 `NSEvent` `keyDown:` 触发 `setMarkedText:`/`insertText:`、死键、非组合方向键/快捷键无重复、无焦点按键与 `Option+<key>` 回归 | M-01 |
| `REQ-02` Windows `AltGr`、`VK_PROCESSKEY` 与 `PointerMove` 捕获同步 | 核心目标 1 | `test_windows_host.cpp` `WM_CHAR`/`WM_KEYDOWN`/`PointerMove` 回归（`windows-latest` 实测）+ `WINDOWS_STATIC_OK` 静态校验 | M-03 |
| `REQ-03` macOS CoreText 末尾 `\n`/`\r\n` 空行与 DirectWrite 对齐 | 核心目标 1 | `test_macos_host.m` 对 `"hello\n"`、`"hello\r\n"`、`"\n"`、多行与 `max_lines` 校验 `line_count`/`measured_height`/`caret_rect(utf16_len)`/`hit_test_point`/`draw`/`selection_rects` | M-01 |
| `REQ-04` `vsync_coalescing=1` 下双端 IME 候选框实时同步 | 核心目标 1 | macOS `firstRectForCharacterRange:` 在脏帧下轻量刷新后立即返回新坐标；Windows `render_frame` 后立即同步 `ImmSetCandidateWindow` 坐标，双端实测验证 | M-01, M-03 |
| `REQ-05` 双端真窗运行循环 `SURFACE_LOST`/`DEVICE_LOST` 自动自愈 | 核心目标 2 | macOS 与 Windows 运行循环遇模拟表面/设备丢失自动调用 `recover_surface`/`recover_device` 重建并重绘当前帧，断言恢复计数、画面像素与无死循环 | M-02, M-03 |
| `REQ-06` macOS 第 0 槽 Application Menu、keyWindow 门控、`ACCELERATOR`/`MENU` 区分、`F13..F24` 与双端焦点优先 `Cmd/Ctrl+C/V/X/Z/Y/A` | 核心目标 2 | `test_macos_host.m` 与 `test_windows_host.cpp` 验证应用菜单槽位、多窗口 keyWindow 隔离、来源区分、`F13..F24` 及编辑快捷键不劫持 | M-02, M-03 |
| `REQ-07` 空闲定时器与无焦点/失焦光标闪烁降噪（兼容烟测与既有单测） | 核心目标 2 | `test_macos_host.m`、`prism_demo_app`、`test_windows_host.cpp`、`prism_demo_app.exe` 验证 `fb_ticks==0`（当 `dl_api==1`）、Windows 空闲 VSync 零空转、无焦点编辑器零闪烁、`PRISM_WORKSPACE_ACTION_FOCUS_EDITOR` 后即刻 `caret_blink_timer_active==1`、显式失焦暂停与获焦恢复、空闲窗口 0 冗余提交 | M-02, M-03 |
| `REQ-08` MSVC 溢出保护与共享 C11 溢出/OOM 不变量 | 核心目标 2 | `test_c11_roundtrip.c` 验证 `prism_wire.c` 超界溢出拒绝、`prism_text_pool_apply_commit` OOM 不调 `rasterize_fn`、`prism_menu_tree` 拷贝失败不递增 `live_count`；`windows-latest` MSVC 编译 `-W4 -WX` 全绿 | M-01 |
| `REQ-09` `.github/workflows/ci.yml` `delta` ref 升级与 `ensure-deps.sh` 自愈 | 核心目标 2 | `ci.yml` 固定 `7a803b7c2da4c4f4e5f927fd14d47aaf78712b8e` 并经三平台 CI 实测；`ensure-deps.sh` 对 `*/_build/*` 陈旧链接自愈实测通过 | M-01 |
| `REQ-10` 零交集文件边界、零私有路径、三平台 CI 与合入 `main` | 核心目标 3 | `git diff --name-only origin/main...HEAD` 校验 + `check-docs.sh` + `gh pr checks --watch` + `origin/main` 干净克隆验收 | M-04 |

**完成定义**：全部 3 份核心目标契约（`C-01`、`C-02`、`C-03`）通过，全部 4 条风险（`R-01..R-04`）退休，全部 4 个里程碑（`M-01..M-04`）标为 `已完成`。

## 3. 决定登记

- **D-01（macOS `keyDown:` 与 `NSTextInputContext` 无重复路由）**：
  - **结论**：在 `prism_macos_host_t` 中增加重入状态位（`in_ime_keydown_dispatch`、`ime_keydown_consumed_text`、`ime_keydown_saw_command`）。在 `-[PrismHostView keyDown:]` 中先查询 `prism_bridge_window_query_interaction_state`：仅当 `istate.has_focused_editor != 0` 且（`istate.has_marked_text != 0` 或按键不含 `PRISM_MODIFIER_META | PRISM_MODIFIER_CTRL`）时，置 `in_ime_keydown_dispatch = 1` 并调用 `BOOL handled = [[self inputContext] handleEvent:event]`。回调 `setMarkedText:` / `insertText:` / `unmarkText` 触发时置 `ime_keydown_consumed_text = 1`；`doCommandBySelector:` 在 `in_ime_keydown_dispatch == 1` 时仅置 `ime_keydown_saw_command = 1` 而**不**当场合成键事件（在 `in_ime_keydown_dispatch == 0` 时保持既有直接派发以兼容直接测试调用）。`handleEvent:` 返回后：若 `ime_keydown_consumed_text == 1`，不重复派发 `macos_dispatch_ns_key_event`；若 `!handled || ime_keydown_saw_command`，回落调用 `macos_dispatch_ns_key_event(h, event, kind)` 保留完整原始 `NSEvent` 修饰键与 `isARepeat`；若 `handled && !ime_keydown_consumed_text && !ime_keydown_saw_command`（IME 内部消化候选按键），置 `last_ns_event_rc = PRISM_OK` 且不重复派发。`macos_dispatch_ns_key_event` 中 `has_shortcut_mod` 收窄为 `(mods & (PRISM_MODIFIER_CTRL | PRISM_MODIFIER_META)) != 0` 以放行 `Option+<key>` 可打印字符。
  - **理由**：彻底避免 `doCommandBySelector:` 与 `macos_dispatch_ns_key_event` 双重派发或丢失 `Option+Left` / `Shift+Arrow` / `isARepeat` 修饰位，同时完整支持真实 IME 候选消费与死键。
  - **证据位置**：`platforms/macos/prism_macos_host.m:444-470, 1081-1092, 1393-1435`。
  - **被否替代方案**：无条件在 `doCommandBySelector:` 中派发事件（会丢弃 `Option`/`Shift`/`isARepeat` 或与非文本按键双重派发）；或对 `Cmd/Ctrl` 快捷键也一律过 `inputContext`（会被系统 `noop:`/`beep` 或 Emacs 键绑定干扰）。
  - **若错返工后果**：需调整 `prism_macos_host.m` 的按键与 IME 路由（局限在 M-01）。

- **D-02（macOS CoreText 末尾换行合成空行布局模型）**：
  - **结论**：在 `platforms/macos/prism_macos_text.m` 的 `prism_macos_text_measure` 中，检测原始 `text_utf16` 是否以 `\n`（`0x000A`）结尾（含 `\r\n`）。当 `used_lines > 0` 且末尾为 `\n` 且未因 `params->max_lines` 截断（`params->max_lines <= 0 || used_lines < (CFIndex)params->max_lines`）时，在缓存数组末尾追加一条合成空行（`ct_line_count = (int32_t)used_lines` 单独记录真实 `CTLine` 数，`shaped->line_count = ct_line_count + 1`）：`line_x = 0.0`、`line_top = prev_top + prev_height`（确保单调不重叠）、`line_height = fmax(target_line_h, shaped->default_line_height)`、`line_baseline_y = line_top + font_ascent`、`line_width = 0.0`、`line_start_utf16 = text_utf16_len`、`line_len_utf16 = 0`。更新 `measured_height = ceil(fmax(max_bottom, synthetic_bottom))` 与 `last_baseline = synthetic_baseline_y`。在 `prism_macos_text_draw` 与 `selection_rects` 中按真实 `CTLine` 上界（`avail_lines`）遍历，不对合成空行调用 `CFArrayGetValueAtIndex`；在 `caret_rect(utf16_len)` 中命中合成空行返回 `(x=0, y=line_top[last], w=2, h=line_height[last])`；在 `hit_test_point` 中若命中合成空行直接返回 `(utf16_offset=utf16_len, affinity=LEADING, line_index=last)`。
  - **理由**：与 Windows DirectWrite `IDWriteTextLayout` 的末尾空行语义 100% 像素级对齐，同时 `CTFrame` 仍保持单一不可变对象，零额外 `CFRelease` 风险、零越界访问 `CTFrameGetLines`。
  - **证据位置**：`platforms/macos/prism_macos_text.m:380-505, 525-594, 654-969`。
  - **被否替代方案**：向 `CFString` 末尾拼接零宽空格 `\u200B`（会污染 `CFRange`/UTF-16 索引与 `hit_test_point` 偏移，造成 off-by-one 漏洞）。
  - **若错返工后果**：仅影响 `prism_macos_text.m` 与对应单测（局限在 M-01）。

- **D-03（`vsync_coalescing=1` 下双端 IME 候选框实时同步与 Windows `PointerMove` 捕获同步）**：
  - **结论**：
    - macOS：在 `-[PrismHostView firstRectForCharacterRange:actualRange:]` 中，若 `h->vsync_coalescing && h->needs_frame && !h->in_host_callback`，先调用 `prism_macos_host_render_frame(h)`（或轻量布局提交）确保 `LayoutEngine` 与 `SceneGraph` 坐标为最新，再执行 `prism_bridge_window_query_ime_rect_for_range`。
    - Windows：在 `prism_windows_host_render_frame` 完成提交后，若 `host->ime_composing` 或交互状态 `has_marked_text != 0`，调用 `win_update_ime_candidate_window_with_state`（同时刷新 `has_focused_editor` 状态）；在 `prism_windows_host_dispatch_event_only` 中，对 `PRISM_EVENT_TAG_POINTER_MOVE` 也同步检查 `has_pointer_capture` 与 `host->os_capture_active`（以及 `has_focused_editor` 跃迁），在状态不一致时立即执行 `SetCapture`/`ReleaseCapture`。
  - **理由**：彻底消除 VSync 合并导致的候选框滞后一拍与指针捕获状态延迟，且仅在确实脏或捕获状态变化时触发 OS 调用，不破坏 `100 -> 1` 帧合并。
  - **证据位置**：`platforms/macos/prism_macos_host.m:1289-1327`；`platforms/windows/prism_windows_host.cpp:5933-5947, 6023-6042`。
  - **被否替代方案**：取消 `vsync_coalescing` 或每次 `PointerMove` 全帧渲染（破坏高刷事件合并性能契约）。
  - **若错返工后果**：局限在 M-01/M-03 对应平台宿主文件。

- **D-04（双端 GPU 表面/设备丢失运行循环自愈与防死循环守卫）**：
  - **结论**：在 `macos_run_loop_vsync_step` 与 `win_run_loop_vsync_step`（以及 `prism_macos_host_run_loop`/`prism_windows_host_run_loop` 入口首帧绘制）中检查 `prism_*_host_tick_vsync` 返回码：遇 `PRISM_ERR_MACOS_SURFACE_LOST` / `PRISM_ERR_WINDOWS_DEVICE_LOST` 时，若连续恢复次数未达上限（如单次连续失败上限 `3` 次），立即调用 `prism_macos_host_recover_surface(host)` / `prism_windows_host_recover_device(host)`（注意：若模拟测试中 `simulate_surface_lost` / `simulate_device_lost` 标志仍置位，测试应明确区分持久故障与瞬态故障——恢复流程本身通过 `recover_surface`/`recover_device` 清除模拟丢失态或按真实硬件重建；恢复成功后清零连续恢复计数并计入 `vsync_frames_rendered`，恢复失败则记录错误并置 `needs_frame = 0` 防止无限自旋）。
  - **理由**：确保真实驱动 TDR 或 Metal 表面丢失后自动重建并恢复画面，同时硬件永久不可用时不会陷入死循环。
  - **证据位置**：`platforms/macos/prism_macos_host.m:3866-3886, 4578-4616`；`platforms/windows/prism_windows_host.cpp:1977-1997, 5785-5860`。
  - **被否替代方案**：仅在外部调用者手工捕获错误码后显式恢复（真窗主循环下无外部调用者，导致永久白屏）。
  - **若错返工后果**：局限在 M-02/M-03。

- **D-05（macOS 第 0 槽 Application Menu、多窗口 keyWindow 隔离、来源区分与双端焦点优先编辑快捷键）**：
  - **结论**：
    - `prism_macos_menu.m`：`main_menu` 始终在第 0 槽持有独立构造的标准 macOS Application Menu（标题取进程名或 `"Prism"`，含 `Hide` `Cmd+H`、`Hide Others` `Cmd+Opt+H`、`Show All`、分隔线、`Quit` `Cmd+Q` 绑定 `[NSApp terminate:]`，且用普通 `NSMenu`/`NSMenuItem` 或正确计数的 `PrismMacosMenu`/`PrismMacosMenuItem` 确保销毁时 `prism_macos_menu_live_object_count() == 0`），业务根菜单从索引 `1` 起与 `menu->tree.root_ids` 同步；弹出菜单 `prism_macos_menu_create_popup_menu` 不含第 0 槽应用菜单。
    - `prism_macos_menu_flush` 仅在当前窗口 `isKeyWindow` 为真、或 `[NSApp keyWindow] == nil` 且尚未有其他窗口占用活跃 key 焦点时才调用 `[NSApp setMainMenu:menu->main_menu]`。
    - 在 `PrismMacosMenu` 上覆写 `-performKeyEquivalent:`，调用期间递增/递减 `owner->in_key_equivalent`，使无论从 AppKit 键盘路由还是 `prism_macos_menu_perform_key_equivalent` 触发的菜单命令均准确上报 `PRISM_MENU_COMMAND_SOURCE_ACCELERATOR`，鼠标点击上报 `PRISM_MENU_COMMAND_SOURCE_MENU`；在 `shortcut_to_appkit` 中将 `PRISM_KEY_CODE_F` 范围从 `1..12` 扩展至 `1..24`（`NSF1FunctionKey + (key_arg - 1)`）。
    - **双端焦点优先标准编辑快捷键**：定义精确集合 `is_standard_edit_shortcut(key, mods)`：macOS 为纯 `Cmd`（`META` 且无 `CTRL`/`ALT`）+ `{c, v, x, z, y, a}`（及 `Cmd+Shift+Z` 重做）；Windows 为纯 `Ctrl`（`CTRL` 且无 `ALT`/`META`）+ `{C, V, X, Z, Y, A}`（及 `Ctrl+Shift+Z` 重做）。
      - macOS：在 `PrismHostView`/`PrismHostWindow` 的 `-performKeyEquivalent:` 及 `prism_macos_menu_perform_key_equivalent` 前置判断：若当前窗口 `has_focused_editor != 0` 且命中标准编辑快捷键，则直接把事件交由 `-[PrismHostView keyDown:]` / `macos_dispatch_ns_key_event` 消费并返回 `YES`，不让全局 `NSMenu` 抢占。
      - Windows：在 `prism_windows_host_run_loop` 消息循环的 `TranslateAcceleratorW` 之前及 `prism_windows_menu_translate_accelerator` 中，若当前窗口 `has_focused_editor != 0` 且按键命中标准编辑快捷键（`Ctrl+C/V/X/Z/Y/A` / `Ctrl+Shift+Z`），跳过 `TranslateAcceleratorW` 让 `WM_KEYDOWN` 正常派发至焦点编辑器。
  - **理由**：符合 macOS HIG 与 Windows 桌面应用惯例，消除编辑框内按 `Cmd/Ctrl+C/V/Z` 被全局菜单截胡的经典 UX 缺陷，同时保持既有非编辑快捷键（如 `Cmd+S`、`Cmd+Shift+T`）正常走菜单加速键。
  - **证据位置**：`platforms/macos/prism_macos_menu.m:253-259, 906-916, 1051-1062`；`platforms/macos/test_macos_host.m:4434-4442`（需同步更新断言 `numberOfItems == 4`、索引 `0` 为 Application Menu、`1..3` 为 `File/View/Window`）；`platforms/windows/prism_windows_host.cpp:6273-6279`；`platforms/windows/prism_windows_menu.cpp:776-818`。
  - **被否替代方案**：完全禁用全局菜单加速键当编辑器聚焦（会破坏 `Cmd+S` 保存等非编辑快捷键）。
  - **若错返工后果**：需调整快捷键白名单或菜单槽位断言（局限在 M-02/M-03）。

- **D-06（空闲定时器降噪与显式窗口焦点状态位）**：
  - **结论**：
    - macOS VSync：当 `CADisplayLink` 成功创建并加入 RunLoop（`host->display_link != nil`）时，**不**再创建常驻 16ms `vsync_fallback_timer`（仅在 `display_link == nil` 时创建备用定时器）。
    - Windows VSync：不在 `prism_windows_host_run_loop` 中对空闲窗口常驻 16ms `kPrismWinTimerVsync`；改为按需调度 `win_arm_vsync_timer(host)`——当 `host->needs_frame != 0` 或处于 `smoke_target_frames > 0 && caret_blink_interval_ms <= 0` 模式时启动定时器，当 `win_run_loop_vsync_step` 渲染完成且 `host->needs_frame == 0`（且无需为无 blink 烟测补帧）时立即 `KillTimer(host->hwnd, kPrismWinTimerVsync)`，下次事件置 `needs_frame = 1` 时重新启动。
    - 双端 `caret_blink_timer`：新增显式状态字段 `window_has_focus`（构造时初始化为 `1`，**仅**在 `windowDidResignKey:`/`WM_KILLFOCUS` 置 `0`、在 `windowDidBecomeKey:`/`WM_SETFOCUS` 置 `1`，严禁轮询 `[window isKeyWindow]` 或 `GetFocus()`）与缓存位 `has_focused_editor`（构造时初始化为 `0`）。在每次事件派发与帧渲染后同步查询 `has_focused_editor`（若跃迁 `0 <-> 1` 或首次同步），仅当 `caret_blink_interval_ms > 0 && window_has_focus != 0 && has_focused_editor != 0 && !closed && !destroyed` 时启动并保持 `caret_blink_timer`，否则立即停止（且定时器回调中若 `!has_focused_editor || !window_has_focus` 直接忽略不派发空帧）。
  - **理由**：完全满足 Q-02 item 4 兼容契约：`PRISM_WORKSPACE_ACTION_FOCUS_EDITOR` 派发后 `run_loop` 前即刻触发 `has_focused_editor: 0 -> 1` 跃迁使 `caret_blink_timer_active == 1`；无界面 `smoke_exit_after_frames` 下 `window_has_focus == 1` 保证 `blink_ticks >= 1` 绝不卡死；空闲无编辑器或失焦窗口产生 `0` 次冗余唤醒与 `0` 次冗余帧提交。
  - **证据位置**：`platforms/macos/prism_macos_host.m:3819-3845, 5013-5038`；`platforms/windows/prism_windows_host.cpp:1902-1921, 6240-6244`。
  - **被否替代方案**：轮询 `[window isKeyWindow]`/`GetFocus()`（在无头 CI 烟测中窗口未激活会误停闪烁定时器导致超时卡死）。
  - **若错返工后果**：若与既有烟测冲突可在 M-02/M-03 单测中立即可见。

- **D-07（共享 C11 溢出/OOM 不变量、MSVC 编译标志与 `ensure-deps.sh` 自愈）**：
  - **结论**：
    - `prism_wire.c`：`prism_host_event_aligned_bytes`、`prism_menu_update_upserts_offset`、`prism_menu_node_record_aligned_bytes` 及 `prism_a11y_node_record_aligned_bytes` 统一在 `int64_t` 下计算并校验结果 `<= INT32_MAX`（且对 `utf16_len > PRISM_HOST_EVENT_MAX_UTF16_LEN` 或负值/超界返回 `-1` 或错误码，调用方显式校验 `< 0` 拒绝）。
    - `prism_text_pool.c`：`prism_text_pool_apply_commit` 在 `stage_rc != PRISM_OK` 时立即返回 `stage_rc`，绝不调用 `prism_text_pool_commit_candidate_sync`（防止无 `gpu_in_flight` 执行 `rasterize_fn`）。
    - `prism_menu_tree.c`：`prism_menu_tree_apply_view` 中对于新插入节点，若后续 `copy_i32_le_array` 或 `title`/`shortcut_text` 拷贝发生 OOM，回滚刚占用的槽位（置 `slot->key = -1`、`free_node_buffers`）且仅在全部拷贝成功后才 `tree->live_count += 1`（或先拷贝到临时缓冲再提交写入槽位与递增 `live_count`，保证对已有节点的更新在 OOM 时也保持强异常安全）。
    - `scripts/test-native-hosts.sh`：MSVC `cl.exe` 编译行统一追加 `-d2UndefIntOverflow`（与 `docs/desktop-architecture-overview.md:152` 约定一致）。
    - `scripts/ensure-deps.sh`：在 `link_dep` 中，当 `.deps/$name` 已存在且为符号链接时，先 `readlink` 检查目标路径是否匹配 `*/_build/*` 或目标失效；若匹配则不早退，继续解析真实上游工作区目录并覆盖重建符号链接。
  - **理由**：闭合全部 C11 溢出与 OOM 不变量漏洞，修复陈旧构建产物符号链接污染。
  - **证据位置**：`platforms/shared/prism_wire.c:523-528, 3186-3203`；`platforms/shared/prism_text_pool.c:581-594`；`platforms/shared/prism_menu_tree.c:156-192, 338-385`；`scripts/ensure-deps.sh:46-48`；`docs/prism-native-ime-text-gpu-and-menu/evidence/d0/exp-ensure-deps.log`。
  - **被否替代方案**：仅在 `prism_menu_tree.c` 失败后 `live_count -= 1` 而不保护已有节点（不如先完成分配再提交强异常安全）。
  - **若错返工后果**：局限在 M-01。

## 4. 风险清单

| 编号 | 状态 | 不确定的量 | 依赖它的决定 | 消除方式与分支 |
|---|---|---|---|---|
| **R-01** | **已退休** | Windows MSVC `cl.exe`（GitHub Actions `windows-latest` 当前版本）是否接受 `-d2UndefIntOverflow` 且在 `-W4 -WX` 下零警告（不产生 D9002 未知选项警告） | D-07 | **Cycle 2 已退休**：Run `50026419825` 证实 MSVC VS2022 `p2` 拒绝 `-d2UndefIntOverflow`（`C1007`），已按预决定分支移除该开关并将 `platforms/shared/prism_wire.c` 算术收口为显式 `int64_t`/`size_t`（提交 `8e5f59e`），PR `#11` Run `50029060380` `windows-latest` MSVC `-W4 -WX` 全绿零警告。 |
| **R-02** | **已退休** | `.github/workflows/ci.yml` 升级 `fluxionlab/delta` ref 至 `7a803b7c2da4c4f4e5f927fd14d47aaf78712b8e` 后，三平台 GitHub Actions 上 `moon check`/`moon test` 与 `upstream_contract_test.mbt` 是否全绿 | REQ-09 | **Cycle 2 已退休**：PR `#11` Run `50029060380` 三平台（`ubuntu-latest`、`macos-latest`、`windows-latest`）均检出 `fluxionlab/delta@7a803b7c2da4c4f4e5f927fd14d47aaf78712b8e` 并全绿通过。 |
| **R-03** | **已退休** | macOS 无头/SSH 会话下 `[[host->view inputContext] handleEvent:event]` 对真实合成 `NSEvent`（普通字母、死键、方向键）的实际回调行为是否与交互式登录桌面一致 | D-01 | **Cycle 2 已退休**：本机干净克隆与 `macos-latest` CI（Run `50029060380`）均实测通过 `test_m01_2_macos_keydown_ime_input_context_and_option_chars`（含真 `CGEvent` `Option+e` 死键 `dead_marked=1 -> 'é'`、`insertText:`、`doCommandBySelector:` 回落与零双发）。 |
| **R-04** | **已退休** | 本机环境与只读 `.deps` 基线是否可独立运行 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` 且 `gh` CLI 是否可用 | 全局验收 | **立项期已退休**：基线运行 62s 全绿（`evidence/d0/baseline-ci.log`），`gh auth status` 已登录（`sskyy`）。 |

## 5. 验收契约

### 契约 C-01（对应核心目标 1：原生输入法、国际键盘、CoreText 尾换行与 VSync 同步）

- **类别**：A 类（外部可执行测试套件 + 非 Windows 静态契约门禁 + 三平台 CI）。
- **人口的权威来源**：`REQ-01`、`REQ-02`、`REQ-03`、`REQ-04` 全部行为维度，映射至 `test_macos_host.m`、`test_windows_host.cpp` 与 `scripts/test-native-hosts.sh` 的可执行测试与静态门禁。
- **信任基**：Apple AppKit / CoreText 公开 API、Win32 / DirectWrite / IMM32 公开 API、仓库既有 `scripts/ci.sh` 与 GitHub Actions 三平台运行器。
- **未知即失败**：任一新增或既有测试失败、被跳过、编译产生警告或未在目标平台运行均判失败。
- **残余容忍**：`0`（抄录自 Task「价值判断」）。
- **资格化方式**：每项修复先在修复前或可控负向路径确认原缺陷可复现（红），修复后全量测试通过（绿）；同时检查负向边界（如无焦点按键不走 IME、`Ctrl+A` 不插入控制字符、`max_lines` 不越界）。
- **命令清单与预期结果**：
  1. 本机 macOS：`PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` -> 退出 0，`MACOS_HOST_PASS`（含全部新增测试）与 `WINDOWS_STATIC_OK`。
  2. 远端三平台 CI：`gh pr checks prism-native-ime-text-gpu-and-menu --watch` -> `ubuntu-latest`、`macos-latest`、`windows-latest` 全部通过（含 `WINDOWS_HOST_PASS` 新增测试）。
- **立项真实切片运行**：`evidence/d0/baseline-ci.log`，通过 `60/60` macOS 既有测试 + `33/33` C11 测试 + `WINDOWS_STATIC_OK`，失败 `0`，未知 `0`；单位成本（全量 `ci.sh`）：`62s`（单次 C11+macOS 宿主重编测试约 `18s`）。

### 契约 C-02（对应核心目标 2：GPU 自愈、规范原生菜单与焦点优先快捷键、C11 溢出/OOM、空闲定时器降噪与脚本/CI 升级）

- **类别**：A 类（外部可执行测试套件与脚本实测）。
- **人口的权威来源**：`REQ-05`、`REQ-06`、`REQ-07`、`REQ-08`、`REQ-09` 全部行为维度，映射至 `test_c11_roundtrip.c`、`test_macos_host.m`、`prism_demo_app.m`、`test_windows_host.cpp`、`prism_demo_app.cpp`、`scripts/ensure-deps.sh` 自愈验证与 `.github/workflows/ci.yml`。
- **信任基**：ISO C11 语义、Apple AppKit / Metal / CoreGraphics、Win32 / DXGI / D2D1 / D3D11 WARP、仓库既有 `scripts/ci.sh` 与 GitHub Actions 三平台运行器。
- **未知即失败**：任一测试失败、泄露计数非零（`ct_live`/`image_live`/`cg_image_live`/`a11y_live`/`menu_live`/`hmenu_live`/`haccel_live`/`swapchain_live`/`dw_live`）、`runtime_clean != 1`、编译警告或 `ensure-deps.sh` 未替换 `_build` 链接均判失败。
- **残余容忍**：`0`（抄录自 Task「价值判断」）。
- **资格化方式**：对溢出/OOM/表面丢失/菜单抢占/空闲定时器/陈旧链接均提供先红后绿回归验证与资源归零断言。
- **命令清单与预期结果**：
  1. `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` -> 退出 0，`C11_ROUNDTRIP_PASS`、`MACOS_HOST_PASS`、`MACOS_DEMO_SMOKE_PASS`（`dl_api=1` 时 `fb_ticks=0`）、`WINDOWS_STATIC_OK`。
  2. `scripts/ensure-deps.sh` 临时目录自愈实测 -> 指向 `*/_build/*` 的 `.deps/delta` 被自动替换为真实上游路径。
  3. 远端 `windows-latest` CI -> MSVC `-W4 -WX` 全绿、`WINDOWS_HOST_PASS`、`WINDOWS_DEMO_SMOKE_PASS` 全绿。
- **立项真实切片运行**：`evidence/d0/baseline-ci.log`（`62s`，既有门禁全绿，且暴露 `fb_ticks=10`）与 `evidence/d0/exp-ensure-deps.log`（`<1s`，复现 `_build` 陈旧链接未自愈）。

### 契约 C-03（对应核心目标 3：边界零交集、三平台 CI 全绿与合入 `main`）

- **类别**：A 类（Git 边界检查 + 文档门禁 + GitHub Actions 三平台 CI + `origin/main` 干净克隆复验）。
- **人口的权威来源**：本分支相对 `origin/main` 的全部改动文件集合与 `origin/main` 合并后的干净克隆。
- **信任基**：Git、`scripts/check-docs.sh`、`scripts/ci.sh`、GitHub Actions。
- **未知即失败**：出现任何越界文件改动（`src/**`、`scripts/check-rc-cleanup.sh`、`README.mbt.md`、`docs/desktop-architecture-overview.md`、`.deps/*`）、任意平台 CI 失败或干净克隆任一门禁失败均判失败。
- **残余容忍**：`0`（抄录自 Task「价值判断」）。
- **资格化方式**：
  1. `git diff --name-only origin/main...HEAD` 逐行校验全部路径落在白名单目录/文件内。
  2. `bash scripts/check-docs.sh` -> `DOCS_CHECK_PASS`。
  3. `gh pr checks prism-native-ime-text-gpu-and-menu --watch` -> `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台全绿。
  4. `gh pr merge prism-native-ime-text-gpu-and-menu --merge`（不传 `--delete-branch`）。
  5. 验收者在 `origin/main` 干净克隆上执行 `DELTA_DIR=/Users/draco/Work/fluxionlab/delta LAYOUT_DIR=/Users/draco/Work/fluxionlab/layout/main LOCUS_DIR=/Users/draco/Work/fluxionlab/locus/main bash scripts/ensure-deps.sh` 与 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` 及 `bash scripts/check-docs.sh` 全部通过。
- **立项真实切片运行**：`bash scripts/check-docs.sh` 在 `evidence/d0/baseline-ci.log` 中 `<1s` 通过（`DOCS_CHECK_PASS`）。

## 6. 圈计划

| 里程碑 | 状态 | 前置 | 覆盖要求 | 退休风险 | 进度量 | 估算圈数与依据 |
|---|---|---|---|---|---|---|
| **M-01**：C11 安全/CI/依赖自愈 + macOS IME/Option/CoreText/VSync 候选框（竖切并开草稿 PR） | 已完成 | 无 | `REQ-01`, `REQ-03`, `REQ-04`(macOS), `REQ-08`, `REQ-09` | R-01, R-02, R-03 | `open_requirements(down)` | 2 圈（2 步，每步 1 圈；本机 `ci.sh` 62s，远端草稿 PR CI ~3-4m） |
| **M-02**：macOS GPU 自愈、第 0 槽应用菜单、焦点优先快捷键与空闲/失焦定时器降噪 | 已完成 | M-01 | `REQ-05`(macOS), `REQ-06`(macOS), `REQ-07`(macOS) | 无 | `open_requirements(down)` | 2 圈（2 步，每步 1 圈；菜单槽位与定时器重构各自独立验证） |
| **M-03**：Windows 原生宿主全项闭环与远端 `windows-latest` 三平台实测 | 已完成 | M-02 | `REQ-02`, `REQ-04`(Win), `REQ-05`(Win), `REQ-06`(Win), `REQ-07`(Win) | 无 | `open_requirements(down)` | 1 圈（1 步集中实现 + 草稿 PR 远端 `windows-latest` 实测；若 CI 暴露 MSVC/运行时缺陷则续用修复） |
| **M-04**：合入最新 `origin/main`、三平台 CI 全绿、PR 合入与 `origin/main` 干净克隆复验 | 已完成 | M-03 | `REQ-10` | 无 | `open_requirements(down)` | 1 圈（1 步完成合并、PR 转正、三平台绿灯、`gh pr merge --merge` 及干净克隆核验） |

### 各里程碑可观察结果、验收命令与初始步划分

- **M-01**：
  - **可观察结果**：C11 溢出/OOM 负向单测全绿、`ensure-deps.sh` 自愈 `_build` 链接通过、`ci.yml` `delta` ref 更新、macOS 真 `NSEvent` `keyDown: -> inputContext` 与 `Option` 字符、CoreText `"hello\n"`/`"hello\r\n"` 尾换行空行与 `vsync_coalescing=1` 候选框同步全部实测通过，草稿 PR 推送并完成首次三平台 CI 校验（退休 `R-01`、`R-02`、`R-03`）。
  - **验收命令**：`PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`scripts/ensure-deps.sh` 临时目录自愈校验、`gh pr checks prism-native-ime-text-gpu-and-menu --watch`。
  - **量反映不了的完成条件**：所有新增测试均零泄漏（`ct_live=0`、`bytes_rc` 平衡、`runtime_clean=1`），且草稿 PR 在 `ubuntu-latest`/`macos-latest`/`windows-latest` 三平台均全绿。
  - **初始步划分**：
    - `M-01.1`：`platforms/shared/{prism_wire.c,prism_text_pool.c,prism_menu_tree.c,test_c11_roundtrip.c}` + `scripts/test-native-hosts.sh`（MSVC `-d2UndefIntOverflow`）+ `.github/workflows/ci.yml`（`delta` ref）+ `scripts/ensure-deps.sh`（`_build` 自愈）。
    - `M-01.2`：`platforms/macos/{prism_macos_host.h,prism_macos_host.m,prism_macos_text.h,prism_macos_text.m,test_macos_host.m}` 实现 `REQ-01`、`REQ-03`、`REQ-04`(macOS) 并新增完整单测；推送分支并开启草稿 PR 验证三平台 CI（退休 `R-01`、`R-02`、`R-03`）。

- **M-02**：
  - **可观察结果**：macOS 主菜单第 0 槽前置标准 Application Menu、业务菜单从第 1 槽挂载、keyWindow 门控、来源区分、`F13..F24`、焦点编辑器优先消费 `Cmd+C/V/X/Z/Y/A`；`macos_run_loop_vsync_step` 遇 `PRISM_ERR_MACOS_SURFACE_LOST` 自动恢复并重绘；`CADisplayLink` 就绪时 `fb_ticks == 0`；无焦点/失焦窗口 `caret_blink_timer` 零空渲染且兼容全部烟测与单测。
  - **验收命令**：`PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh`、`bash scripts/check-docs.sh`。
  - **量反映不了的完成条件**：`prism_demo_app` 双烟测（AUTO/Metal 与 CG-fallback Dark）均 `dl_api=1` 且 `fb_ticks=0`、`blink_ticks>=1`、`menu_live=0`、`runtime_clean=1`。
  - **初始步划分**：
    - `M-02.1`：`platforms/macos/{prism_macos_menu.h,prism_macos_menu.m,prism_macos_host.m,test_macos_host.m}` 实现 `REQ-06`(macOS) 全部要求与测试。
    - `M-02.2`：`platforms/macos/{prism_macos_host.h,prism_macos_host.m,test_macos_host.m}` 实现 `REQ-05`(macOS) 与 `REQ-07`(macOS) 全部要求与测试。

- **M-03**：
  - **可观察结果**：Windows 原生宿主完整实现 `REQ-02`、`REQ-04`(Win)、`REQ-05`(Win)、`REQ-06`(Win)、`REQ-07`(Win)，`test_windows_host.cpp` 新增对应全套自动化测试，`scripts/test-native-hosts.sh` 更新 Windows 静态契约，推送至草稿 PR 并在 GitHub Actions `windows-latest` / `macos-latest` / `ubuntu-latest` 三平台全绿实测通过。
  - **验收命令**：本机 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` + `bash scripts/check-docs.sh` + 推送并执行 `gh pr checks prism-native-ime-text-gpu-and-menu --watch` 确认三平台全绿（检查 `windows-latest` 日志含全部新增 Windows 测试与零泄漏账本）。
  - **量反映不了的完成条件**：`windows-latest` 实测 `WINDOWS_HOST_PASS`、`ENDURANCE_200_WINDOWS_PASS`、`WINDOWS_DEMO_SMOKE_PASS` 全部通过且无任何 `-W4 -WX` 警告。
  - **初始步划分**：
    - `M-03.1`：实现 `platforms/windows/{prism_windows_host.h,prism_windows_host.cpp,prism_windows_menu.h,prism_windows_menu.cpp,test_windows_host.cpp}` 与 `scripts/test-native-hosts.sh` 静态断言更新；推送至草稿 PR 验证 `windows-latest` + `macos-latest` + `ubuntu-latest` 全绿。

- **M-04**：
  - **可观察结果**：最新 `origin/main` 已合并进本分支（无 rebase）、零越界文件改动、本机 `ci.sh` 与 `check-docs.sh` 全绿、PR 转正且三平台 CI 全绿后经 `gh pr merge --merge` 合入 `main`，验收者在 `origin/main` 干净克隆上独立复验全绿。
  - **验收命令**：`git diff --name-only origin/main...HEAD`、`PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`gh pr checks prism-native-ime-text-gpu-and-menu --watch`、`gh pr merge prism-native-ime-text-gpu-and-menu --merge`、验收者 `origin/main` 干净克隆复验。
  - **量反映不了的完成条件**：`git merge-base --is-ancestor prism-native-ime-text-gpu-and-menu origin/main`（合入的业务与代码提交已在 `origin/main`），工作区与只读 `.deps/*` 零污染。
  - **初始步划分**：
    - `M-04.1`：合并最新 `origin/main`、本机全量验证、推送并转正 PR、等待三平台 CI 全绿后 `gh pr merge prism-native-ime-text-gpu-and-menu --merge`（不传 `--delete-branch`）。

## 7. 估算与硬预算

- **预计总圈数 `C`**：`6` 圈（M-01: 2 圈，M-02: 2 圈，M-03: 1 圈，M-04: 1 圈）。
- **单位成本假设与实测**：
  - 本机完整 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` 实测：`62s`（其中同构三后端约 `20s`，C11+macOS 编译与测试约 `42s`）。
  - 远端 GitHub Actions 三平台 CI（参照项目画像 Phase 2 实测 Run `49788769892`）：`ubuntu-latest` `~2.5m`、`macos-latest` `~2.5m`、`windows-latest` `~3.5m`（并行约 `3.5–4.5m`）。
  - 预计单步工作者墙钟：`5–12 min`（假设，首次实测核对点：`M-01.1` 验收后）；预计单圈验收墙钟：`2–5 min`。
- **硬预算**：
  - 付费验证上限：`0 美元`（来源：Task「价值判断」；当前已用量：`0 美元`）。
  - 无额外时间或圈数硬上限。
