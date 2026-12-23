```text
status: 已完成
design-round: 1/3
cycle: 5/7
current-milestone: M-04
milestones: 4/4
risks: 6/6
progress: remaining_steps(down): 5, 4, 3, 2, 1, 0
reentries: 0
next-step: 无（全部里程碑已完成、全部风险已退休且已在 origin/main 干净克隆终验通过）
```

# 设计文档：Prism 桌面行编辑、macOS 快捷键规范化、通用定时器、运行时外观同步与虚拟滚动/右键菜单键盘导航

## 1. 背景与基线

- **Git 基线**：分支 `prism-desktop-ergonomics-timers-appearance-and-shortcuts`，起始提交 `c7bc45e0a83dd6a4e436c4b1ef4564e9cefcf5ed`（与 `main` / `origin/main` 一致），工作树除本任务新建目录 `docs/prism-desktop-ergonomics-timers-appearance-and-shortcuts/` 外完全干净。
- **工具链与只读上游版本**：
  - `moon 0.1.20261207 (454d7df 2026-12-07)`、`node v26.13.0`、`Apple clang 21.0.0`、`gh 2.103.3`。
  - 四只读上游：`.deps/delta@7a803b7`、`.deps/layout@4639a57`、`.deps/locus@d160a94`、`.deps/headless@c0b970a`（均严格只读）。
- **基线实测结果**（完整原始输出存 `docs/prism-desktop-ergonomics-timers-appearance-and-shortcuts/evidence/d1/baseline-and-slices.txt` 与 `evidence/d0/carbon-uckeytranslate-probe.txt`）：
  - `bash scripts/check-docs.sh`：`DOCS_CHECK_PASS docs=4 links=81 scanned_files=164 root_pub=1 app_leaks=0`（0.05s）。
  - `bash scripts/check-rc-cleanup.sh --self-test && bash scripts/check-rc-cleanup.sh`：`RC_CLEANUP_SELF_TEST_PASS cases=24 negative_rejected=19 positive_passed=5` + `RC_CLEANUP_PASS files=40 audited_structs=29 closure_enums=2 violations=0 unknown=0`（0.33s）。
  - 11 包原生全量测试（`moon test --target native --deny-warn ./src ... ./src/spine_native`）：`251/251` 全过（6.68s，含 200 轮同构全图元长稳压测 `ENDURANCE_200_ISO_PASS ... runtime_clean=true`）；5 包原生切片（`editor`/`virtual`/`widgets`/`wire`/`app`）：`199/199` 全过（9.00s）。
  - 4 包 `js` 同构测试切片（`editor`/`virtual`/`widgets`/`wire`）：`127/127` 全过（0.90s）；4 包 `wasm-gc` 同构测试切片：`127/127` 全过（0.89s）。
  - `spine_native` 发布归档符号审计（`scripts/audit-native-symbols.mjs`）：`moonbit_init=1 exported=57/57`（0.08s 缓存构建后审计）。
- **源码现状核实**：
  - `src/editor/state.mbt:829` 与 `src/editor/view.mbt:2004` 已有 `delete_to_line_start`，`src/editor/utf16.mbt` 已有 `line_end_offset`，缺少 `delete_to_line_end`；`src/app/blueprint.mbt:370` `AppCore::handle_editor_key_event` 尚无 macOS `Ctrl+A`/`Ctrl+E`/`Ctrl+K` 分支。
  - `platforms/macos/prism_macos_host.m:1489` `PrismHostView::performKeyEquivalent:` 仅处理 7 项焦点编辑器标准编辑快捷键，未消费的非菜单 `Cmd`/`Ctrl` 快捷键直接落给 `[super performKeyEquivalent:]`；`macos_dispatch_ns_key_event`（第 549 行）直接使用 `[event charactersIgnoringModifiers]`，未剥离 `Shift` 标点变形。
  - `src/app/blueprint.mbt:716-779` 已有 `AppCore::has_active_timers_or_animations`、`step_timers_and_animations_at_current_clock` 与 `advance_clock` 驱动 `OverlayLayer` / `Tooltip` / `ScrollView`，且 macOS/Windows 宿主已接入 `prism_bridge_window_has_active_timers` 零空转启停泵，但尚未接入用户级定时器与防抖 API。
  - `src/app/pkg.generated.mbti` 已有 `WindowAppearance`（`System | Light | Dark`）与 `WindowLifecycleRequest`（5 项），`src/spine_native/spine_abi.h:43-45` 已有 `PRISM_WINDOW_APPEARANCE_*`，`platforms/macos/prism_macos_host.m:8282` 与 `platforms/windows/prism_windows_host.cpp:6896` 已有 `*_set_appearance`；但 `WindowLifecycleRequest` 尚缺 `SetWindowAppearance`，`src/wire` 尚缺上行 `SystemAppearanceChanged`，`PrismHostView` 尚缺 `viewDidChangeEffectiveAppearance`，Windows 宿主尚未接线生命周期回调。
  - `src/virtual` 三个虚拟容器均具备 `row_offset` / `row_height` / `set_scroll_y` / `viewport_height`（`VirtualTable` 为 `body_viewport_height`），缺少 `scroll_index_into_view`。
  - `src/widgets/context_menu.mbt` 已有 `ActiveContextMenu` 与 `@delta.ScopedCallback`/`ScopedCell`，缺少键盘导航；`src/focus/moon.pkg` 仅依赖 `delta`/`locus`，`src/widgets` 引入 `fluxionlab/prism/focus` 保持 11 包严格无环。

## 2. 目标与完成定义

| 要求 | 承重核心目标 | 确立方式 |
| --- | --- | --- |
| `REQ-01`（`F-01` 行尾删除与 macOS Cocoa 行编辑） | 核心目标 1 | `src/editor` 与 `src/app` 单元测试（三后端 `native`/`js`/`wasm-gc`）覆盖单行/多行、选区、行尾空操作、IME 组合态收敛、原子 `undo`/`redo`、macOS `Ctrl+A`/`Ctrl+E`/`Ctrl+Shift+A`/`Ctrl+Shift+E`/`Ctrl+K`/`Ctrl+Shift+K` 与 Windows `Ctrl+A` 零回归 |
| `REQ-02`（`F-02` macOS `performKeyEquivalent:` 与标点基键规范化） | 核心目标 1 | `platforms/macos/test_macos_host.m` 真实 `NSEvent` 回归覆盖：7 项编辑快捷键优先、`NSMenu` 优先、非菜单 `Cmd+1..9` / `Cmd+Shift+[` / `]` 命中返回 `YES`、未注册 `Cmd+H` 返回 `NO` 且随后 `keyDown:` 不重复分发、`UCKeyTranslate`+ANSI 回退基键规范化且保留 `mods.shift()`、普通 `Shift+[` 可打印输入 `ev.text() == "{"` 不受影响 |
| `REQ-03`（`F-03` 绑定 `OwnerScope` 通用定时器与防抖） | 核心目标 1、3 | `src/app` 三后端 `VirtualHost::advance_clock` 确定性测试（`set_timeout`、`set_interval`、`Debouncer`、顺序、重入自取消、`OwnerScope` 卸载自动清理、零泄漏 `is_strictly_clean() == true`）、`scripts/check-rc-cleanup.sh` 0 违例、macOS `test_macos_host.m` 真宿主时钟推进与停泵回归、以及 Windows `platforms/windows/test_windows_host.cpp` 帧循环触发/取消/卸载清理与停泵回归（本机 `WINDOWS_STATIC_OK` + `windows-latest` CI 实测） |
| `REQ-04`（`F-04` 运行时外观双向同步） | 核心目标 2、3 | `src/wire` 8B 对齐编解码正负向测试、`platforms/shared/test_c11_roundtrip.c` 往返与 v1/v2 生命周期桥接测试、`src/app` `VirtualHost`/`MultiWindowVirtualHost` 响应式 `system_is_dark()`/`effective_is_dark()` 测试、`test_macos_host.m` 多窗口热切与 `viewDidChangeEffectiveAppearance` 测试、`test_windows_host.cpp` 生命周期外观热切与 `WM_SETTINGCHANGE` 同步测试（`windows-latest` MSVC `-W4 -WX` 全绿） |
| `REQ-05`（`E-01` 虚拟容器 `scroll_index_into_view`） | 核心目标 2 | `src/virtual` 三后端测试覆盖 `VirtualList`/`VirtualTable`/`VirtualTree` 视口内零抖动、上方顶对齐、下方底对齐、`FenwickHeights` 变高行、超高单行、越界与已释放安全返回 `false` |
| `REQ-06`（`E-02` `ContextMenu` 键盘导航） | 核心目标 2、3 | `src/widgets` 与 `src/app` 三后端测试覆盖 `ArrowDown`/`ArrowUp`/`Home`/`End` 跳过 `Separator` 与 `disabled`、循环导航、`Enter`/`Space` 激活与 `close_on_select`、`Escape` 关闭、与鼠标悬停高亮协调及 `OwnerScope` 卸载零 RC 泄漏 |
| `REQ-07`（三平台门禁、脚本同步与 `origin/main` 合入） | 核心目标 3 | `bash scripts/update-mbti.sh` 核对向后兼容、四脚本同步 `-framework Carbon`、本机全套门禁 + `verify-clean-clone.sh` + GitHub Actions 三平台 CI 全绿 + PR 合入 `main` + `origin/main` 干净克隆独立复验通过 |

**完成定义**：全部核心目标验收契约通过（残余 `0`），全部风险 `R-01..R-06` 已退休，全部里程碑 `M-01..M-04` 标 `已完成` 且代码已合入 `origin/main`。

## 3. 决定登记

### D-01：`F-01` `delete_to_line_end` 与 macOS Cocoa 行编辑路由
- **结论**：在 `src/editor/state.mbt` 新增 `TextEditorState::delete_to_line_end(Self) -> Bool`、在 `src/editor/view.mbt` 新增 `TextEditorView::delete_to_line_end(Self) -> Bool`，与 `delete_to_line_start` 完全对称（IME 组合态先 `finalize_composition_for_edit()` 返回 `false`；非折叠选区原子删除选区；折叠光标时按 `line_end_offset(self.committed_text, pos)` 删除 `[pos, end)`，`pos >= end` 返回 `false`，使用 `EditCoalesceKind::Atomic`）。在 `src/app/blueprint.mbt` `AppCore::handle_editor_key_event` 的 `PlatformKind::MacOS` 路径中，于 `primary()` 块之后、常规 `match key` 之前拦截 `mods.ctrl() && !mods.meta() && !mods.alt()`：`Char("a")` → `move_line_start(extend_selection=mods.shift())`，`Char("e")` → `move_line_end(extend_selection=mods.shift())`，`Char("k") && !mods.shift()` → `delete_to_line_end()`；命中即标记视觉脏区、`ctx.consume()`、`ctx.stop_propagation()` 并返回。
- **理由**：与既有 `delete_to_line_start` 及 `KeyCode::char` ASCII 小写规范化完全一致；前置在常规分支之前杜绝 `Ctrl+A/E/K` 落入可打印文本插入；非 macOS 平台零行为变化。
- **证据位置**：`src/editor/state.mbt:829`、`src/app/blueprint.mbt:370-480`、`src/focus/types.mbt:60-71`。
- **被否替代方案**：在 macOS 宿主层将 `Ctrl+A/E/K` 改写为 `Home`/`End`/自定义事件。被否原因：破坏同构 `VirtualHost`（三后端）可测性并违背桌面快捷键路由集中于 `src/app` 的单一权威原则。
- **返工后果**：局部局限于 `src/editor` 与 `src/app`，返工可控。

### D-02：`F-02` macOS `performKeyEquivalent:` 消费回执、防重发与 `UCKeyTranslate` 基键规范化
- **结论**：
  1. 在 `PrismHostView::performKeyEquivalent:`（及 `PrismHostWindow::performKeyEquivalent:` 既有委托）中按三段顺序处理 `NSEventTypeKeyDown`：
     - 段 1：焦点编辑器 7 项标准编辑快捷键优先（既有 `prism_macos_host_should_route_standard_edit_shortcut` → 返回 `YES`）；
     - 段 2：当 `mods & (PRISM_MODIFIER_META | PRISM_MODIFIER_CTRL)` 非零且存在 `host->menu != NULL` 且不在递归重入中时，先尝试 `prism_macos_menu_perform_key_equivalent(host->menu, event)`，命中则返回 `YES`（保障菜单项优先级高于非菜单快捷键，且兼容真实 AppKit 与直接调用 `[win performKeyEquivalent:]` 的测试）；
     - 段 3：仍未命中时，对 `mods & (PRISM_MODIFIER_META | PRISM_MODIFIER_CTRL)` 非零的按键调用 `macos_dispatch_ns_key_event(h, event, kind)`，并检查 `prism_bridge_window_last_key_handled(h->window_handle)`：若 `== 1` 则返回 `YES`（抑制蜂鸣且阻止后续 `keyDown:`）；若 `== 0` 则在 `prism_macos_host_t` 写入一次性防重发令牌（`timestamp`、`keyCode`、`mods`、`valid = 1`）并返回 `NO`。`PrismHostView::keyDown:` 入口检测若当前 `NSEvent` 与该防重发令牌完全匹配（且未过期）则消费令牌并直接返回（不重复调用 `macos_dispatch_ns_key_event`）；任何其他事件均清除旧令牌。
  2. 在 `macos_dispatch_ns_key_event` 中，当 `has_shortcut_mod`（`Cmd` 或 `Ctrl`）且未匹配特殊控制键时，若 `(mods & PRISM_MODIFIER_SHIFT) != 0`（或标点键），调用 `TISCopyCurrentKeyboardLayoutInputSource` + `TISGetInputSourceProperty(..., kTISPropertyUnicodeKeyLayoutData)` + `UCKeyTranslate(..., modifierKeyState=0, kUCKeyTranslateNoDeadKeysBit, ...)` 查询未移位基键 Unicode 标量；无键盘布局数据时回退标准 ANSI 虚拟键码映射表（`[`、`]`、`=`、`-`、`;`、`'`、`,`、`.`、`/`、`\`、`` ` `` 及 `0..9`）。保留 `mods.shift() == true`，绝不修改 `!has_shortcut_mod` 路径的 `ev.text()`。
  3. 在 `scripts/build-macos-app.sh`、`scripts/test-native-hosts.sh`、`scripts/test-external-app.sh`、`scripts/verify-clean-clone.sh` 同步添加 `-framework Carbon`。
- **理由**：与 Windows 宿主既有的 `prism_bridge_window_last_key_handled` 消费语义完全对齐；Carbon `UCKeyTranslate` 经 `d0` 6 键切片实验证实可在 `-fobjc-arc -Wall -Wextra -Werror` 下无警告准确剥离 `Shift`；跨脚本统一加 `-framework Carbon` 避免外部打包与干净克隆链接缺符号。
- **证据位置**：`docs/prism-desktop-ergonomics-timers-appearance-and-shortcuts/evidence/d0/carbon-uckeytranslate-probe.txt`（6/6 通过）、`platforms/macos/prism_macos_host.m:549-825,1489-1575`、`platforms/macos/prism_macos_menu.m:121-139`。
- **被否替代方案**：仅靠手写 US-ANSI 反向字符表（`'{' -> '['`）。被否原因：在非美式键盘布局（如 ISO/JIS/德语布局）下失准；以 `UCKeyTranslate` 为主路径、ANSI 虚拟键码表为无布局回退兼顾国际布局与无头 CI。
- **返工后果**：若防重发令牌误判或漏判会影响 `test_macos_host.m` 既有 76 项测试，排入 `M-01` 首步竖切立即验证并锁入回归。

### D-03：`F-03` 基于 `Int64` 单调时钟与 `@delta.ScopedAction` 的 `ViewCtx` 通用定时器 / 防抖 API
- **结论**：在 `src/app` 为 `AppCore` 新增 `Int64` 毫秒原生定时器表 `user_timers : Array[UserTimerEntry]`（每条持 `id : Int64`、`mut due_ms : Int64`、`mut seq : Int64`、`interval_ms : Int64?`、`callback : @delta.ScopedAction`、`mut active : Bool`），不直接使用 `@delta.VirtualClock`。在 `src/app` 公开 `TimerHandle`（`id`、`is_active`、`cancel`）与 `Debouncer`（`delay_ms`、`set_delay_ms`、`is_pending`、`trigger`、`cancel`；回调经 `@delta.ScopedAction` 持有并绑定 `OwnerScope`），在 `ViewCtx` 公开：
  - `ViewCtx::set_timeout(Self, delay_ms~ : Int64, () -> Unit, scope? : @delta.OwnerScope) -> TimerHandle`
  - `ViewCtx::set_interval(Self, interval_ms~ : Int64, () -> Unit, scope? : @delta.OwnerScope) -> TimerHandle`
  - `ViewCtx::debouncer(Self, delay_ms~ : Int64, () -> Unit, scope? : @delta.OwnerScope) -> Debouncer`
  全部定时器注册与触发接入 `AppCore::has_active_timers_or_animations()` 及 `AppCore::step_timers_and_animations_at_current_clock()`（按 `(due_ms ASC, seq ASC)` 确定性执行，设单步最大执行上限 `1024` 次以防休眠大跳卡死，支持回调内重入取消/续订/销毁作用域）；`scope.on_cleanup` 与 `AppCore::dispose()` 均对称调用 `callback.clear()` 并移除条目；新增活跃定时器时通过 `request_frame()` 通知原生宿主及时启动时钟泵，无活跃定时器与动画时立即停泵零空转。
- **理由**：源码核验 `.deps/delta/src/time/virtual_clock.mbt` 证实 `VirtualClock` 使用 `Double` 毫秒、在 `interval_ms <= 0` 或时间回退时 `abort`、且持裸 `() -> Unit` 闭包无整表清理能力；自建 `Int64` + `@delta.ScopedAction` 调度表与 `AppCore.clock_ms : Int64` 精度一致、永不 `abort`、且 100% 满足 `scripts/check-rc-cleanup.sh` 静态闭包审计与 `is_strictly_clean() == true`。
- **证据位置**：`.deps/delta/src/time/virtual_clock.mbt`、`src/app/blueprint.mbt:716-779`、`scripts/check-rc-cleanup.sh`。
- **被否替代方案**：直接把 `@delta.VirtualClock` 挂进 `AppCore`。被否原因：引入 `Double` 精度漂移、非法参数 `abort` 与裸闭包 RC 滞留风险。
- **返工后果**：公开 API 定义于 `src/app`，独立于 `F-01`/`F-02`，在 `M-02` 内一次收敛。

### D-04：`F-04` `SetWindowAppearance` 向下热切与 `SystemAppearanceChanged` 向上同步
- **结论**：
  1. **线协议（`src/wire` + `platforms/shared`）**：新增 `EVENT_TAG_SYSTEM_APPEARANCE_CHANGED = 32` 与 `HostEvent::SystemAppearanceChanged(dark~ : Bool)`（56 字节小端 8 字节对齐固定包，`arg0 = 0|1`，解码严格拒绝非 0/1 与非零填充）；C 侧新增 `PRISM_EVENT_TAG_SYSTEM_APPEARANCE_CHANGED 32` 与 `prism_event_system_appearance_changed(int32_t dark)`。
  2. **MoonBit 状态与门面（`src/app`）**：`WindowLifecycleRequest` 新增 `SetWindowAppearance(appearance~ : WindowAppearance)`；`AppCore` 持 `system_dark : @delta.Atom[Bool]`（初值 `false`）与 `window_appearance : @delta.Atom[WindowAppearance]`（初值 `System`）；在 `ViewCtx` 暴露 `request_set_appearance(Self, WindowAppearance) -> Bool`、`system_is_dark(Self) -> Bool`、`effective_is_dark(Self) -> Bool`、`window_appearance(Self) -> WindowAppearance`（其中 `effective_is_dark()` 对 `Light` 返回 `false`、`Dark` 返回 `true`、`System` 读取 `system_dark.get()`，全响应式追踪）；`AppSession`/`DesktopRuntime`/`VirtualHost`/`MultiWindowVirtualHost` 暴露对应请求、读取与 `set_system_dark(Bool)`（经 `HostEvent::SystemAppearanceChanged` 真实线协议注入）。
  3. **C-ABI 兼容扩展（`src/spine_native` + `platforms/shared`）**：`prism_window_lifecycle_vtable_t` 末尾追加 `prism_window_request_set_window_appearance_fn request_set_window_appearance` 并升级 `PRISM_WINDOW_LIFECYCLE_ABI_VERSION` 至 `2U`，同时 `prism_spine_set_window_lifecycle_vtable` 向后兼容接受 `v1` 尺寸结构体（缺省字段置 `NULL`）；`prism_window_lifecycle_callbacks_t` 末尾追加 `request_set_window_appearance`。
  4. **双端宿主**：
     - macOS：`prism_macos_host.m` 延迟生命周期队列增加 `PRISM_MACOS_DEFERRED_SET_WINDOW_APPEARANCE` 调用 `prism_macos_host_set_appearance`（多窗口由 `prism_macos_app.m` 与各窗各自队列协同即时生效）；在初始化、`PrismHostView::viewDidChangeEffectiveAppearance` 与切回 `PRISM_MACOS_APPEARANCE_SYSTEM` 时通过 `[NSApp effectiveAppearance]`（在 `SYSTEM` 模式下与 `[view effectiveAppearance]` 一致）判定系统真实深浅色并去重派发 `SystemAppearanceChanged`，确保单窗强制 `Dark`/`Light` 不会污染 `system_is_dark()`。
     - Windows：`prism_windows_host.cpp` 为窗口注册生命周期回调支持 `request_set_window_appearance`（安全应用 `prism_windows_host_set_appearance` 同步 `DWMWA_USE_IMMERSIVE_DARK_MODE`），并在初始化、`WM_SETTINGCHANGE`（`ImmersiveColorSet`）及切回 `SYSTEM` 时读取 `AppsUseLightTheme` 去重派发 `SystemAppearanceChanged`，保持 MSVC `-std:c++17 -W4 -WX` 零警告。
- **理由**：保持 8 字节对齐线协议规范、`src/app` 零魔法常量泄漏、v1/v2 C-ABI 兼容，以及系统深浅色与单窗覆写外观的严格解耦。
- **证据位置**：`src/app/pkg.generated.mbti`（已有 `WindowAppearance`）、`src/spine_native/spine_abi.h:43-45,447-456`、`platforms/macos/prism_macos_host.m:5504-5534,8282`、`platforms/windows/prism_windows_host.cpp:2035-2080,6896`。
- **被否替代方案**：直接把 `effectiveAppearance` 覆写结果上报给 `SystemAppearanceChanged`。被否原因：当窗口强制切换到 `Dark` 后再切回 `System` 时会误把上次强制值当成系统主题。
- **返工后果**：跨 `wire`/`app`/`spine_native`/`shared`/`macos`/`windows`，集中安排在 `M-03.2` 统一收口并经 `M-04` 三平台 CI 实测。

### D-05：`E-01` 虚拟容器 `scroll_index_into_view` 行为契约
- **结论**：在 `src/virtual` 为 `VirtualList`、`VirtualTable`、`VirtualTree` 新增 `scroll_index_into_view(Self, Int32) -> Bool`：
  - 已释放或越界（`index < 0 || index >= count`；`VirtualTree` 按 `visible_count()`）或有效视口高度 `<= 0.0` 时，不修改 `scroll_y` 并返回 `false`；
  - 有效索引按 `top = row_offset(index)`、`h = row_height(index)`（`FenwickHeights` 变高行实时前缀和）、`vh = viewport_height()`（`VirtualTable` 用 `body_viewport_height()`）计算：
    - 若 `top >= cur && top + h <= cur + vh`：已完整在视口内，不调用 `set_scroll_y`（`scroll_y` 零抖动），返回 `true`；
    - 若 `top < cur || h > vh`：调用 `set_scroll_y(top)` 对齐视口顶边，返回 `true`；
    - 否则（`top + h > cur + vh`）：调用 `set_scroll_y(top + h - vh)` 对齐视口底边，返回 `true`。
- **理由**：覆盖等高、变高与单行超高三种几何情况，保证视口内调用零抖动且越界安全返回 `false`。
- **证据位置**：`src/virtual/pkg.generated.mbti`（`row_offset`/`row_height`/`set_scroll_y`/`body_viewport_height` 均已存在）。
- **被否替代方案**：仅在行移动时返回 `true`、行已在视口内返回 `false`。被否原因：无法区分「越界失败」与「有效行已在视口内」；任务明文要求「目标行已完整在视口内时不抖动 `scroll_y`……越界安全返回 `false`」，返回 `true` 表示目标索引合法并已处于视口内、`false` 表示越界/已释放，语义最清晰。
- **返工后果**：纯同构 `src/virtual` 内部方法，返工极低。

### D-06：`E-02` `ContextMenu` 键盘导航、高亮统一与 `@delta.Scoped*` 清理
- **结论**：在 `src/widgets/moon.pkg` 增加 `fluxionlab/prism/focus` 依赖（无环）；在 `ActiveContextMenu` 中维护有序菜单项表与 `mut highlighted_item_id : String?`（与鼠标 `Enter`/`Leave` 悬停高亮视觉双向同步，保留 `hovered_item_id()` 兼容并新增 `highlighted_item_id(Self) -> String?`、`set_highlighted_item(Self, String?) -> Bool`、`handle_key_event(Self, @focus.KeyEvent) -> Bool`、`handle_key_context(Self, @focus.KeyEventContext) -> Bool` 与 `bind_key_navigation(Self, @focus.FocusManager, scope? : @delta.OwnerScope) -> @focus.KeyListenerId`）。按键语义：`ArrowDown`/`ArrowUp` 跳过 `Separator` 与 `disabled` 项循环移动高亮，`Home`/`End` 跳至首/末可用项，`Enter`/`Space` 激活当前高亮项并按 `close_on_select` 收起（经 `@delta.ScopedCallback` 触发 `on_select`），`Escape` 以 `OverlayDismissReason::Programmatic` 收起菜单（不破坏 `pub(all) enum OverlayDismissReason` 既有枚举变体向后兼容性）。全部监听器绑定随 `scope.on_cleanup` 自动解绑，零 RC 泄漏。
- **理由**：直接复用 `@focus.KeyEvent`/`KeyEventContext`/`FocusManager` 避免重复定义按键类型，且不破坏任何已有公开枚举穷举匹配。
- **证据位置**：`src/focus/moon.pkg`（仅依赖 `delta`/`locus`）、`src/widgets/context_menu.mbt:220-315,740-820`。
- **被否替代方案**：在 `src/widgets` 自造一套 `MenuKey` 枚举。被否原因：增加下游转译样板并偏离 Prism 统一 `@focus.KeyEvent` 体系。
- **返工后果**：局限于 `src/widgets`，在 `M-03.1` 一次验证闭环。

### D-07：`test_macos_host.m` 既有 IME 组合态 `Ctrl` 探针键更新（`M-01.1` 答疑决定）
- **结论**：保持 `REQ-01` / `D-01` 语义完整（macOS `Ctrl+A`/`Ctrl+E`/`Ctrl+K` 与 `ArrowLeft`/`Home`/`delete_to_line_start` 对称，在 `has_marked_text` 时按编辑器既有规则收敛组合态），将 `platforms/macos/test_macos_host.m:8436`（`test_m01_2_macos_keydown_ime_input_context_and_option_chars`）中用于验证「`has_marked_text == 1` 时 `Ctrl` 键仍先经 `NSTextInputContext` 路由」的任意未绑定 `Ctrl` 探针键由已被 `REQ-01` 正式占用的 `Ctrl+A`（`0x00`, `'a'`）改为未绑定 `Ctrl+Q`（`0x0C`, `'q'`），原断言意图与组合态提交检验 100% 保持不变。
- **理由**：`platforms/macos/test_macos_host.m:8430-8449` 原先仅借未绑定的 `Ctrl+A` 测试 `NSTextInputContext` 路由分支；若为迁就旧探针而给 `Ctrl+A/E/K` 加 `!has_marked_text()` 守卫，反而会违背 `REQ-01` 要求 `delete_to_line_end` 与 `delete_to_line_start` 在 IME 组合态下按 `finalize_composition_for_edit()` 对称收敛的语义。
- **证据位置**：`platforms/macos/test_macos_host.m:8430-8450`、`src/editor/state.mbt:829`。
- **被否替代方案**：方案 B（在 `handle_editor_key_event` 给 macOS `Ctrl+A/E/K` 增加 `!has_marked_text()` 守卫）。被否原因：导致 `Ctrl+K` 绕过 `delete_to_line_end()` 的 `finalize_composition_for_edit()`，与 `delete_to_line_start` / `Home` / `ArrowLeft` 不对称。
- **返工后果**：仅涉及一处测试探针键，零产品面返工风险。

## 4. 风险清单

| ID | 不确定的量 | 依赖决定 | 状态 | 消除方式与分支 |
| --- | --- | --- | --- | --- |
| `R-01` | macOS `Carbon` 框架 `TISCopyCurrentKeyboardLayoutInputSource` + `UCKeyTranslate` 在当前 Xcode/SDK `-fobjc-arc -Wall -Wextra -Werror` 下能否无警告编译并准确剥离 `Shift` 标点 | `D-02` | **已退休**（立项期实验） | 立项期已运行 6 键实测（`evidence/d0/carbon-uckeytranslate-probe.txt`：`[`, `]`, `=`, `-`, `;`, `/` `6/6` 通过，0 警告）。无布局数据时走 ANSI 虚拟键码回退分支 |
| `R-02` | `src/widgets` 引入 `fluxionlab/prism/focus` 是否保持 11 包依赖无环，以及 `src/spine_native` 实际基线导出符号总数 | `D-06`, `REQ-07` | **已退休**（立项期实验） | 已核实 `src/focus/moon.pkg` 仅依赖 `delta`/`locus`（无环），且 `audit-native-symbols.mjs` 实测基线为 `moonbit_init=1 exported=57/57`（`evidence/d0/symbol-audit-slice.txt`） |
| `R-03` | macOS `PrismHostView::performKeyEquivalent:` 分发非菜单 `Cmd`/`Ctrl` 后与 `PrismMacosMenu` 优先级、7 项编辑快捷键优先级及 `keyDown:` 防重发在真实 AppKit 与既有 76 项测试中是否存在边界冲突 | `D-02` | **已退休**（第 1 圈 M-01 实测） | 第 1 圈干净克隆独立复验 `MACOS_HOST_PASS tests=100` 全绿（含 `m01_1_f02_perform_key_equiv_shift_punctuation_and_dedup` `sync` 与 `vsync_coalescing` 双模式：`Cmd+A/C` 编辑优先、`Cmd+S` 菜单优先、`Cmd+1..9` 与 `Cmd+Shift+[/]/=/-/;//` / `Ctrl+Shift+[` 命中返回 `YES`、`Cmd+H` 未命中返回 `NO` 且 `NSWindow` 与后续 `keyDown:` 均不双发 `dedup=1`、普通 `Shift+[` 文本输入正常，四处构建脚本 `-framework Carbon` 经外部多包 `.app` 打包验证通过） |
| `R-04` | `src/app` 新增 `UserTimerEntry` / `Debouncer` / `ContextMenu` 键盘绑定是否 100% 通过 `scripts/check-rc-cleanup.sh` 静态闭包审计，以及 macOS 与 Windows 原生宿主在事件回调中注册定时器后能否可靠唤醒并停泵 | `D-03`, `D-06` | **已退休**（第 2 圈 M-02 实测） | 第 2 圈干净克隆独立复验：`check-rc-cleanup.sh --self-test && check-rc-cleanup.sh` 通过（`files=41 audited_structs=31 closure_enums=2 violations=0 unknown=0`，覆盖 `Debouncer`/`UserTimerEntry`/`AppCore.user_timers`），三后端 `is_strictly_clean() == true`，macOS `MACOS_HOST_PASS tests=101` 实测 `m02_1_f03_macos_user_timers_debouncer_scope_unmount_and_idle_pump (wait_skipped=13, idle_vsync=0)` 及创建/空闲跳过双端泵同步（`macos_refresh_active_timers`/`macos_sync_vsync_driver`、`win_refresh_active_timers`/`win_sync_vsync_timer`），`platforms/windows/test_windows_host.cpp` 已补齐 `F-03` 帧循环回归并通过 `WINDOWS_STATIC_OK`（`windows-latest` MSVC 实机验证由 `R-06` 在 `M-04` 闭环；`M-03.1` `ContextMenu` 键盘绑定将继续受 `check-rc-cleanup.sh` 守卫） |
| `R-05` | `prism_window_lifecycle_vtable_t` 扩展 `request_set_window_appearance` 对既有 C11 调用方的二进制/源码兼容性，以及 macOS `viewDidChangeEffectiveAppearance` 在无头 `NSWindow` 中触发条件 | `D-04` | **已退休**（第 4 圈 M-03 实测） | 第 4 圈干净克隆独立复验：`C11_ROUNDTRIP_PASS tests=50` 实测 `m03_2_f04_system_appearance_wire_and_v1_v2_lifecycle_compat`（`v1` 按 `offsetof` 尺寸兼容、`v1`/`v2` 混配被拒、6 回调 18/18 及 `set_window_appearance` 9/9 重入守卫全过，Clang `-std=c11 -Wall -Wextra -Werror` 与 `clang++` C++17 零警告），`MACOS_HOST_PASS tests=102` 实测单窗与 `prism_macos_app_t` 多窗热切、显式 `viewDidChangeEffectiveAppearance` 与切回 `SYSTEM` 同步均零泄漏通过，`WINDOWS_STATIC_OK` 通过（Windows MSVC 实机执行由 `R-06` 在 `M-04` 闭环） |
| `R-06` | `platforms/windows/prism_windows_host.cpp` 与 `test_windows_host.cpp` 新增 `F-03` 定时器帧循环回归与 `F-04` 生命周期回调/`WM_SETTINGCHANGE` 外观同步在 `windows-latest` MSVC `-std:c++17 -W4 -WX` 下是否存在隐式转换/未用参数警告，以及跨脚本加 `-framework Carbon` 后干净克隆与外部打包是否全绿 | `D-02`, `D-03`, `D-04`, `REQ-07` | **已退休**（第 5 圈 M-04 实测） | 第 5 圈独立终验核实：PR `#18`（`98044a3`）在 GitHub Actions Run `51366965160` 中 `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台 100% `SUCCESS`（`windows-latest` MSVC `-std:c++17 -W4 -WX` 零警告通过 `C11_ROUNDTRIP_PASS tests=50`、`WINDOWS_HOST_PASS tests=84` 含 `m02_1_f03`/`m03_2_f04`、`WINDOWS_DEMO_SMOKE_PASS` 双模式与 `EXTERNAL_APP_WINDOWS_PASS`；`macos-latest` 与 `ubuntu-latest` 全绿），已合入 `origin/main`（`8e49699`）且在 `origin/main` 干净克隆独立复验 `bash scripts/verify-clean-clone.sh` 通过（`CLEAN_CLONE_VERIFY_PASS moonbit_init=1 exported=57/57 c11=pass macos=pass`） |

## 5. 验收契约

### 契约 C-01（对应核心目标 1：`F-01`、`F-02`、`F-03`）
- **性质**：A 类（具体行为、三后端单测、macOS 与 Windows 真实宿主测试）+ B 类（Perceus RC 闭包静态审计）
- **人口权威来源**：
  - A 类：`src/editor`、`src/app`、`platforms/macos/prism_macos_host.m`、`platforms/macos/test_macos_host.m`、`platforms/windows/prism_windows_host.cpp` 与 `platforms/windows/test_windows_host.cpp` 中对应 `REQ-01..REQ-03` 的全部行为路径与边界输入；
  - B 类：`src/` 下全部 `.mbt` 源码中持有闭包或 `@delta.Scoped*` 的 `struct`/`enum` 全集（由 `scripts/check-rc-cleanup.sh` 自动解析）。
- **信任基**：MoonBit 1.0 三后端编译器、Apple Clang `-fobjc-arc -Wall -Wextra -Werror`、MSVC `-std:c++17 -W4 -WX`、AppKit/Carbon/Win32 系统框架、`scripts/check-rc-cleanup.sh`（经 `--self-test` 24 项正反夹具资格化）。
- **未知即失败**：是（`unknown > 0` 或测试 skipped/ignored 即失败）。
- **残余容忍**：`0`（抄自 Task 价值判断）。
- **资格化方式**：
  - A 类：每个新增能力与缺陷修复先写回归测试证明基线/未修前失败，实现后在三后端与双端原生宿主全绿；
  - B 类：`bash scripts/check-rc-cleanup.sh --self-test`（24 项夹具：`negative_rejected=19 positive_passed=5`）。
- **验收命令与预期**：
  - `moon test --target native --deny-warn ./src/editor ./src/app` 与 `--target js` / `--target wasm-gc` 全部通过（0 警告、0 失败）；
  - `PRISM_C11=required PRISM_MACOS=required bash scripts/test-native-hosts.sh` 通过（含 `F-02` 真实 `NSEvent`、`F-03` macOS 定时器唤醒/停泵回归及 Windows 宿主源码 `WINDOWS_STATIC_OK` 校验，0 泄漏）；
  - GitHub Actions `windows-latest` 执行全量 `test_windows_host.cpp`（含 `F-03` 帧循环触发/取消/卸载清理与停泵回归）0 警告全绿；
  - `bash scripts/check-rc-cleanup.sh --self-test && bash scripts/check-rc-cleanup.sh` 输出 `violations=0 unknown=0`。
- **立项期真实切片运行**：
  - 切片 1（Carbon 6 键 `UCKeyTranslate` 实测，`evidence/d0/carbon-uckeytranslate-probe.txt`）：成员数 `6`（`[`, `]`, `=`, `-`, `;`, `/`），`pass=6 fail=0 unknown=0`，编译+运行墙钟 `< 0.5s`（中位单键耗时 `< 1ms`）；
  - 切片 2（5 包 native 切片 `editor`/`virtual`/`widgets`/`wire`/`app`，`evidence/d1/baseline-and-slices.txt`）：成员数 `199` 项测试，`pass=199 fail=0 unknown=0`，总墙钟 `9.00s`（单位成本 `~45ms/test`）；
  - 切片 3（4 包 `js` 与 `wasm-gc` 同构测试切片 `editor`/`virtual`/`widgets`/`wire`，`evidence/d1/baseline-and-slices.txt`）：各 `127` 项测试，`pass=127 fail=0 unknown=0`，墙钟分别为 `0.90s`（`js`，`~7ms/test`）与 `0.89s`（`wasm-gc`，`~7ms/test`）；
  - 切片 4（`check-rc-cleanup.sh` 全仓切片，`evidence/d1/baseline-and-slices.txt`）：`files=40 audited_structs=29 closure_enums=2 violations=0 unknown=0`，总墙钟 `0.33s`。
- **探索边界与停止依据**：覆盖 `REQ-01..REQ-03` 全部列明快捷键组合、修饰键矩阵、IME 组合态、作用域销毁与双端宿主停泵边界且上述命令全绿后结束。

### 契约 C-02（对应核心目标 2：`F-04`、`E-01`、`E-02`）
- **性质**：A 类（三后端单测、C11 ABI 往返、macOS/Windows 原生宿主测试）+ B 类（`check-docs.sh` 接口卫生与 `check-rc-cleanup.sh`）
- **人口权威来源**：
  - A 类：`src/wire`、`src/app`、`src/virtual`、`src/widgets`、`src/spine_native`、`platforms/{shared,macos,windows}` 对应 `REQ-04..REQ-06` 的全部接口与事件路径；
  - B 类：`src/app/pkg.generated.mbti` 与全仓受控文件（`scripts/check-docs.sh`），以及 `src/` 闭包容器全集（`scripts/check-rc-cleanup.sh`）。
- **信任基**：MoonBit 1.0 三后端编译器、Clang C11 `-Wall -Wextra -Werror`、MSVC C11/C++17 `-W4 -WX`、`scripts/check-docs.sh`、`scripts/check-rc-cleanup.sh`。
- **未知即失败**：是。
- **残余容忍**：`0`（抄自 Task 价值判断）。
- **资格化方式**：`src/wire` 编解码与 C11 往返均含正/负向用例（非法 `arg0`、非零填充、截断帧必被拒绝）；`check-docs.sh` 验证 `src/app/` 零内部线协议常量泄漏；`check-rc-cleanup.sh --self-test` 验证 19 项负向拒收。
- **验收命令与预期**：
  - `moon test --target native/js/wasm-gc --deny-warn ./src/wire ./src/virtual ./src/widgets ./src/app` 全部通过；
  - `PRISM_C11=required PRISM_MACOS=required bash scripts/test-native-hosts.sh` 通过（含 `test_c11_roundtrip.c`、`test_macos_host.m` 与 `WINDOWS_STATIC_OK`）；
  - GitHub Actions `windows-latest` 执行全量 `test_windows_host.cpp` 0 警告全绿；
  - `bash scripts/check-docs.sh` 与 `bash scripts/check-rc-cleanup.sh` 全绿。
- **立项期真实切片运行**：
  - 切片 1（全 11 包原生测试，`evidence/d1/baseline-and-slices.txt`）：`251/251 passed, 0 failed, 0 unknown`（含 200 轮长稳压测），总墙钟 `6.68s`（单位成本 `~27ms/test`）；
  - 切片 2（4 包 `js` / `wasm-gc` 同构测试切片 `editor`/`virtual`/`widgets`/`wire`，`evidence/d1/baseline-and-slices.txt`）：`js` `127/127 passed`（`0.90s`），`wasm-gc` `127/127 passed`（`0.89s`）；
  - 切片 3（`check-docs.sh`，`evidence/d1/baseline-and-slices.txt`）：`docs=4 links=81 scanned_files=164 root_pub=1 app_leaks=0`，`0.05s`。
- **探索边界与停止依据**：覆盖 `REQ-04..REQ-06` 全部状态转移（`System`/`Light`/`Dark` 互切与系统主题变化、变高与越界滚入视口、菜单全套键盘导航与禁用/分隔符跳过）且三平台全绿后结束。

### 契约 C-03（对应核心目标 3：全仓卫生、单一归档符号与 `origin/main` 闭环）
- **性质**：A 类（外部多包打包集成、干净克隆复现、三平台 CI 与 PR 合入）+ B 类（符号表完备性、全仓零私有路径、只读上游零污染）
- **人口权威来源**：
  - `src/spine_native/spine_native.mbt` 全部 `#export_name` 导出符号（由 `scripts/audit-native-symbols.mjs` 解析）；
  - 全仓受控文件 + `docs/prism-desktop-ergonomics-timers-appearance-and-shortcuts/` 全部文件；
  - 全部 11 个包的 `pkg.generated.mbti` 与四个只读上游工作树。
- **信任基**：`scripts/ci.sh`、`scripts/check-docs.sh`、`scripts/check-rc-cleanup.sh`、`scripts/audit-native-symbols.mjs`、`scripts/test-external-app.sh`、`scripts/verify-clean-clone.sh` 及 GitHub Actions 三平台运行器。
- **未知即失败**：是。
- **残余容忍**：`0`（抄自 Task 价值判断）。
- **资格化方式**：`scripts/test-native-host-gate.sh` 校验原生门禁错误传播；`scripts/verify-clean-clone.sh` 在独立临时克隆上零手工修补执行全链路。
- **验收命令与预期**：
  - `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`bash scripts/check-rc-cleanup.sh`、`bash scripts/test-external-app.sh`、`bash scripts/verify-clean-clone.sh` 全绿；
  - 对 `docs/prism-desktop-ergonomics-timers-appearance-and-shortcuts/` 扫描机器私有路径（`/Users/`、`/home/`、`C:\Users\`）匹配数 `== 0`；
  - `gh pr checks prism-desktop-ergonomics-timers-appearance-and-shortcuts --watch` 全部三平台（`ubuntu-latest`、`macos-latest`、`windows-latest`）绿色通过并合入 `origin/main`；
  - 验收者在 `origin/main` 干净克隆复验 `bash scripts/verify-clean-clone.sh` 通过。
- **立项期真实切片运行**：
  - 切片 1（`spine_native` 归档符号审计，`evidence/d1/baseline-and-slices.txt`）：`moonbit_init=1 exported=57/57`（`0` 缺失，`0` 未知），审计墙钟 `0.08s`（已缓存构建产物）。
- **探索边界与停止依据**：`origin/main` 已包含合并提交、三平台 CI 全绿、干净克隆独立复验通过且四只读上游零污染。

## 6. 圈计划

进度量统一使用 `remaining_steps(down)`（初值 `5`，每接受一个业务步减 `1`，终值 `0`）。

### M-01：竖切 — `F-01` 行尾删除与 macOS 行编辑 + `F-02` macOS 快捷键消费回执与标点基键规范化（状态：已完成，第 1 圈验收通过）
- **可观察结果**：`TextEditorState`/`TextEditorView` 支持 `delete_to_line_end()` 与 macOS `Ctrl+A`/`Ctrl+E`/`Ctrl+K`；macOS `PrismHostView::performKeyEquivalent:` 对非菜单 `Cmd`/`Ctrl` 快捷键基于 `last_key_handled` 返回 `YES`/`NO` 且不双发 `keyDown:`，`UCKeyTranslate`+ANSI 回退将 `Shift` 标点规范化为未移位基键；四处构建脚本同步 `-framework Carbon`。
- **覆盖要求**：`REQ-01`、`REQ-02`（以及 `REQ-07` 的 `-framework Carbon` 脚本同步）。
- **前置里程碑**：无（首个竖切片，退休最高风险 `R-03`）。
- **验收命令**：`bash scripts/update-mbti.sh && git diff --exit-code` 核对 `.mbti`；`moon test --target native --deny-warn ./src/editor ./src/app` + `--target js` + `--target wasm-gc`；`PRISM_C11=required PRISM_MACOS=required bash scripts/test-native-hosts.sh`；`bash scripts/check-docs.sh`；`bash scripts/check-rc-cleanup.sh`。
- **退休风险**：`R-03`。
- **进度量与估算圈数**：`remaining_steps(down)` 预期 `5 -> 4`；估算 `1–2` 圈（按历史同仓中位 `~20 min/步` + 验收 `~7 min/圈`）。
- **量反映不了的完成条件**：`test_macos_host.m` 既有 76 项测试零退化且新增真实 `NSEvent` 回归证明 `Cmd+Shift+[` / `]` / `=`、`Cmd+1..9`、`Cmd+H` 防重发与普通 `Shift+[` 文本输入全部成立。
- **初始步划分**：
  - `M-01.1`：端到端完成 `F-01`（`src/editor` + `src/app` + 三后端单测）与 `F-02`（`platforms/macos/prism_macos_host.m` + 四脚本 `-framework Carbon` + `platforms/macos/test_macos_host.m` 真实 `NSEvent` 回归），跑通验收命令并标 `M-01` `待审`。

### M-02：`F-03` 绑定 `OwnerScope` 同构通用定时器 / 防抖 API 与双端零空转泵协同（状态：已完成，第 2 圈验收通过）
- **可观察结果**：`ViewCtx` 暴露 `set_timeout`、`set_interval`、`debouncer` 与 `TimerHandle`/`Debouncer`，接入 `AppCore::has_active_timers_or_animations()` 与 `step_timers_and_animations_at_current_clock()`，在三后端 `VirtualHost`、macOS 真宿主与 Windows 宿主帧循环（本机 `WINDOWS_STATIC_OK` + `M-04` `windows-latest` 实测）中确定性触发、取消、作用域卸载自动清理、停泵零空转且 `check-rc-cleanup.sh` 零违例。
- **覆盖要求**：`REQ-03`。
- **前置里程碑**：`M-01`。
- **验收命令**：`moon test --target native/js/wasm-gc --deny-warn ./src/app`；`bash scripts/check-rc-cleanup.sh --self-test && bash scripts/check-rc-cleanup.sh`；`PRISM_C11=required PRISM_MACOS=required bash scripts/test-native-hosts.sh`（含 macOS 实测与 `WINDOWS_STATIC_OK`）；`bash scripts/check-docs.sh`。
- **退休风险**：`R-04`。
- **进度量与估算圈数**：`remaining_steps(down)` 预期 `4 -> 3`；估算 `1` 圈。
- **量反映不了的完成条件**：销毁带未到期 `set_timeout`/`set_interval`/`Debouncer` 的子 `OwnerScope` 与完整 `VirtualHost` 后 `is_strictly_clean() == true`；macOS 真宿主实测验证有活跃定时器时泵运行、全部触发或取消后立即停泵零空转；`platforms/windows/prism_windows_host.cpp` 协同刷新定时器状态并在 `platforms/windows/test_windows_host.cpp` 补齐 `F-03` 帧循环触发/取消/卸载清理与停泵回归（通过本机 `WINDOWS_STATIC_OK`，实机编译与执行由 `M-04` `windows-latest` CI 闭环）。
- **初始步划分**：
  - `M-02.1`：实现 `src/app` 用户定时器调度、`TimerHandle`、`Debouncer`、`ViewCtx` 公开方法及 macOS/Windows 宿主事件后定时器刷新联动，补齐三后端单测、RC 审计、macOS `test_macos_host.m` 实测与 Windows `test_windows_host.cpp` `F-03` 回归，跑通验收命令并标 `M-02` `待审`。

### M-03：`E-01` 虚拟容器滚入视口 + `E-02` 右键菜单键盘导航 + `F-04` 窗口外观运行时双向同步（状态：已完成，第 4 圈验收通过）
- **可观察结果**：`VirtualList`/`VirtualTable`/`VirtualTree` 具备 `scroll_index_into_view`；`ContextMenu` 具备完整键盘导航与高亮查询；`WindowLifecycleRequest::SetWindowAppearance` 与 `HostEvent::SystemAppearanceChanged` 在 `wire`/`app`/`spine_native`/`shared`/`macos`/`windows` 全栈打通。
- **覆盖要求**：`REQ-04`、`REQ-05`、`REQ-06`。
- **前置里程碑**：`M-02`。
- **验收命令**：全 11 包 `moon test --target native --deny-warn` + 10 包 `js`/`wasm-gc`；`bash scripts/check-docs.sh`；`bash scripts/check-rc-cleanup.sh`；`PRISM_C11=required PRISM_MACOS=required bash scripts/test-native-hosts.sh`（含 `test_c11_roundtrip.c`、`test_macos_host.m`、`WINDOWS_STATIC_OK`）。
- **退休风险**：`R-05`。
- **进度量与估算圈数**：`remaining_steps(down)` 预期 `3 -> 1`；估算 `2–3` 圈（2 步 + 1 圈返工余量）。
- **量反映不了的完成条件**：`ContextMenu` 所有回调零 RC 泄漏；`src/app/pkg.generated.mbti` 零线协议魔法常量泄漏；单窗切换 `Dark`/`Light` 不污染 `system_is_dark()`，切回 `System` 自动恢复同步系统有效外观；Windows 宿主代码严格符合 MSVC `-W4 -WX` 规范并通过 `WINDOWS_STATIC_OK`。
- **初始步划分**：
  - `M-03.1`：实现 `E-01`（`src/virtual` 三个容器 `scroll_index_into_view` 及变高/越界/零抖动测试）与 `E-02`（`src/widgets` `ContextMenu` 键盘导航、高亮同步、`FocusManager` 绑定及 RC 零泄漏测试），更新 `.mbti` 并通过三后端 + RC + 文档门禁。
  - `M-03.2`：实现 `F-04` 全栈（`src/wire` `SystemAppearanceChanged`、`src/app` `SetWindowAppearance` 与响应式深浅色、`src/spine_native` + `platforms/shared` v1/v2 兼容桥接与 C11 往返测试、`platforms/macos` `viewDidChangeEffectiveAppearance` + 多窗口热切与测试、`platforms/windows` 生命周期热切 + `WM_SETTINGCHANGE` 与测试），通过全套本机三后端+C11+macOS+`WINDOWS_STATIC_OK` 门禁并标 `M-03` `待审`。

### M-04：全量三平台门禁、外部打包验证、干净克隆复现与合入 `origin/main`（状态：已完成，第 5 圈终验通过）
- **可观察结果**：全部 11 包 `.mbti` 更新且向后兼容，合并最新 `origin/main` 后本机全套门禁（含 `test-external-app.sh`、`verify-clean-clone.sh`）全绿，PR 在 GitHub Actions `ubuntu-latest` / `macos-latest` / `windows-latest` 三平台 CI 100% 全绿并合入 `origin/main`，独立验收者在 `origin/main` 干净克隆上复验通过。
- **覆盖要求**：`REQ-07`（及全量回归复核 `REQ-01..REQ-06`）。
- **前置里程碑**：`M-03`。
- **验收命令**：`PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh`；`bash scripts/check-docs.sh`；`bash scripts/check-rc-cleanup.sh`；`bash scripts/test-external-app.sh`；`bash scripts/verify-clean-clone.sh`；`gh pr checks prism-desktop-ergonomics-timers-appearance-and-shortcuts --watch`；`origin/main` 干净克隆独立复验。
- **退休风险**：`R-06`。
- **进度量与估算圈数**：`remaining_steps(down)` 预期 `1 -> 0`；估算 `1–2` 圈。
- **量反映不了的完成条件**：全仓（含 `docs/prism-desktop-ergonomics-timers-appearance-and-shortcuts/`）零机器私有路径；四只读上游工作树零污染；`origin/main` 含合并提交且三平台 CI 全绿。
- **初始步划分**：
  - `M-04.1`：合并 `origin/main`、执行全量本机门禁与 `verify-clean-clone.sh`、推送分支创建 PR、等待三平台 CI 全绿（若有 `windows-latest`/`ubuntu-latest` 警告或失败当步修绿）、`gh pr merge --merge` 合入 `main` 并标 `M-04` `待审`。

## 7. 估算与硬预算

- **预计总圈数 `C = 7`**（5 个业务步 + 2 圈返工/远程 CI 调整余量）。
- **估算依据**（取自本仓上一任务 `docs/prism-macos-multiwindow-sandwich-and-video-host/retro.md` 实测单位成本与 `d0` 切片实测）：
  - 常规业务步工作者中位墙钟：`~20 min/步`（5 步约 `100 min`）；
  - 独立验收中位墙钟：`~7 min/圈`（含干净克隆编译与测试道）；
  - 历史复评比率：`1/9 ≈ 0.11`；
  - 本任务切片门禁耗时（`evidence/d1/baseline-and-slices.txt`）：`check-docs` `0.05s`、`check-rc-cleanup` `0.33s`、11 包 native 全量测试 `6.68s`（`251/251`）、5 包 native 切片 `9.00s`（`199/199`）、4 包 `js` 切片 `0.90s`（`127/127`）、4 包 `wasm-gc` 切片 `0.89s`（`127/127`）、`spine_native` 符号审计 `0.08s`（已缓存构建产物，全量重编 `~10.6s`）；
  - 假设：macOS 本机测试环境稳定、GitHub Actions 三平台队列等待在常规 5–15 分钟内。下一次核对点：`M-01.1` 验收结束时对照实际步耗与返工数校验 `C`。
- **硬预算**：
  - 付费验证上限：`0 美元`（来源：Task 价值判断）；当前已用：`0 美元`。
  - 时间/圈数硬限额：无（无人值守持续推进至终态）。
