```text
status: 已完成
design-round: 0/3
cycle: 6/5
current-milestone: M-03
milestones: 3/3
risks: 4/4
progress: open-reqs(down): 11, 9, 7, 4, 3, 1, 0
reentries: 0
next-step: 无（全部里程碑与风险已闭环，origin/main 干净克隆终验通过）
```

# 设计文档：同构核心时钟、Perceus RC 零自环与桌面控件交互闭环（Q-01）

## 1. 背景与基线

- **任务基线**：分支 `prism-core-clock-rc-and-widgets`，HEAD `15f315a3358e66e324cb2533dc3edd13b93710d9`，工作树除新生成的任务文档与 `evidence/d0/` 外零代码改动。
- **工具链与只读上游版本**（实测证据：`docs/prism-core-clock-rc-and-widgets/evidence/d0/baseline-slice.txt`）：
  - `moon 0.1.20261207 (454d7df 2026-12-07)`，`node v26.13.0`
  - `.deps/delta`: `7a803b7c2da4c4f4e5f927fd14d47aaf78712b8e`（只读）
  - `.deps/layout`: `7467dbdef280e34346c05edfedc44619750ad272`（只读）
  - `.deps/locus`: `86bb2d8474acc2eb1a07abc5231d6258119be721`（只读）
- **基线测试与门禁实测**（`docs/prism-core-clock-rc-and-widgets/evidence/d0/baseline-slice.txt`）：
  - 7 个目标同构包（`focus`/`a11y`/`virtual`/`widgets`/`editor`/`shell`/`app`）：`native` `155/155`（5146ms）、`js` `155/155`（7335ms）、`wasm-gc` `155/155`（3576ms），零失败。
  - `bash scripts/check-docs.sh`：`DOCS_CHECK_PASS docs=4 links=55 scanned_files=142 root_pub=1 app_leaks=0`（83ms）。
  - `bash scripts/check-rc-cleanup.sh --self-test`：`RC_CLEANUP_SELF_TEST_PASS cases=6 negative_rejected=5 positive_passed=1 temp_cleaned=1`（40ms）。
  - `bash scripts/check-rc-cleanup.sh`：`RC_CLEANUP_PASS files=38 audited_structs=25 closure_enums=2 violations=0 unknown=0`（170ms）。
- **立项期已复现的基线缺陷证据**：
  - `scripts/check-rc-cleanup.sh` 三类静态绕过已在 `docs/prism-core-clock-rc-and-widgets/evidence/d0/rc-bypass-repro.txt` 实测复现：双构造函数并集漏检（`bypass1_ctor_union` -> `exit=0`）、`FixedArray`/`Deque`/`Ref[Array[...]]` 容器条目漏检（`bypass2a_entry_in_fixed_deque_refarray` -> `exit=0`）、非 `priv` 条目结构体漏检（`bypass2b_nonpriv_entry_in_container` -> `exit=0`）以及悬空 `subsystem-dispose` 漏检（`bypass3_dangling_subsystem_dispose` -> `exit=0`）。
  - 源码核验确认：`src/focus/list_binding.mbt:539-564` 中 `cleanup_fn` 强捕获 `self : FocusManager` 存入 `self.list_bindings`；`src/app/blueprint.mbt:339-349` 拒绝任何带 `alt` 的 `Char(_)`/`Space`；`src/app/session.mbt` 无 `advance_clock`/`has_active_timers_or_animations`；`src/a11y/tree.mbt:1463,1532` 无界追加 `focus_notifications` 且未纳入 `A11yDiagnostics::is_clean()`；`src/virtual/virtual_list.mbt:587-844` 未在变更时清理 `pinned_keys`；`src/shell/dnd.mbt:194` 强制 `!from_file_uri` 导致 `file://server/share/...` 与 `file:////server/share/...` 丧失 UNC 前缀且 `handle_drag_leave` 未清空 `last_payload`；`src/app/session.mbt:816-940` 副指针覆盖 `active_pointer_id`；`src/app/facade.mbt:542` 无条件 `mb.clear()`；多行 `TextEditorView` 与 `VirtualList`/`VirtualTable`/`VirtualTree` 缺少默认 `Wheel` 响应、`TextEditorView` 缺少桌面标准快捷键、`@app.button` 缺少 `disabled` 与键盘 `Enter`/`Space` 激活。

## 2. 目标与完成定义

| Task 要求 | 承重目标 | 确立方式 | 覆盖里程碑 |
|---|---|---|---|
| REQ-01 国际键盘 `Option`/`AltGr` 放行 | 核心目标 1 | `src/app/editor_interaction_test.mbt` 三后端单测覆盖 `Option`、`AltGr`（`Ctrl+Alt`）、纯 `Ctrl` 拦截、控制字符拦截与显式快捷键优先 | M-02 |
| REQ-02 单调时钟推进与活跃定时/动画查询 | 核心目标 1 | `src/app/` 与 `src/widgets/` 三后端测试覆盖 500ms 延迟 `Tooltip` 自动打开、`smooth_scroll=true` 自动收敛、`has_active_timers_or_animations()` 停表及 4K 闪烁不变量 | M-02 |
| REQ-03 `FocusManager::bind_list` 消除强自环 | 核心目标 2 | 代码结构检查（`list_bindings` 零捕获 `FocusManager`）+ `src/focus/focus_test.mbt` 挂载/分离/销毁三后端回归 | M-01 |
| REQ-04 升级 `scripts/check-rc-cleanup.sh` 堵住三处绕过 | 核心目标 2 | `bash scripts/check-rc-cleanup.sh --self-test` 拦截全部三类绕过反例并通过正例 + 全仓 `bash scripts/check-rc-cleanup.sh` 零违规零未知 | M-01 |
| REQ-05 `A11yTree.focus_notifications` 有界消费与诊断 | 核心目标 3 | `src/a11y/a11y_test.mbt` 与 `src/app/a11y_integration_test.mbt` 三后端测试验证有界上限、宿主消费归零与 `A11yDiagnostics::is_clean()` | M-02 |
| REQ-06 `VirtualList.pinned_keys` 死键清理 | 核心目标 3 | `src/virtual/virtual_list_test.mbt`（及 table/tree 回归）验证 `splice`/`set_at`/`replace_all`/`clear` 死键剔除与同键重插不复活 | M-02 |
| REQ-07 Windows UNC `file://` 与 `DropRouter` 载荷释放 | 核心目标 3 | `src/shell/shell_test.mbt` 三后端测试验证 `file://server/share/...`、`file:////server/share/...` 及 `Drop`/`DragLeave` 后载荷清零 | M-02 |
| REQ-08 多指针捕获保活与菜单栏代次所有权令牌 | 核心目标 3 | `src/app/` 三后端测试验证副指针移动/滚轮/离窗不覆盖主指针捕获，及旧子作用域卸载不清空新活跃菜单栏 | M-02 |
| REQ-09 滚轮、编辑器快捷键与 `@app.button` 禁用/键盘激活 | 核心目标 3 | `src/editor/`、`src/virtual/`、`src/app/` 三后端测试验证多行编辑器与虚拟容器默认滚轮（且与外层 `ScrollView` 无双滚）、标准快捷键及按钮禁用/键盘激活 | M-03 |
| REQ-10 零交集文件边界、`.mbti` 同步与本地全量门禁 | 核心目标 3 | `git diff --name-only origin/main...HEAD` 边界检查、`bash scripts/update-mbti.sh`、`bash scripts/check-docs.sh`、`bash scripts/ci.sh` 全绿 | M-01..M-03 |
| REQ-11 PR + 三平台远端 CI 合入 `main` 与干净克隆复验 | 核心目标 3 | `gh pr checks prism-core-clock-rc-and-widgets --watch` 三平台全绿、`gh pr merge --merge` 及 `origin/main` 干净克隆独立复验 | M-03 |

**完成定义**：全部 3 份核心目标契约通过（残余为 `0`），全部 4 条风险（`R-01..R-04`）均标 `已退休`，全部 3 个里程碑（`M-01..M-03`）为 `已完成`，改动已合入 `origin/main` 并在干净克隆上复验全绿。

## 3. 决定登记

- **D-01（`FocusManager::bind_list` 零自环重构）**：
  - **结论**：将 `ListBindingEntry`（`src/focus/manager.mbt`）中的 `cleanup_fn` 改为不捕获 `self : FocusManager` 的状态清理函数 `() -> Array[FocusId]`（只捕获 `state : ListBindingState[K]`，负责置 `state.alive = false`、释放 `detached_sub` 并返回待移除 `FocusId` 列表）；由 `FocusManager::remove_list_binding_internal` 接收返回的 `Array[FocusId]` 并在自身循环调用 `self.remove_node_internal(nid, false)`。在 `FocusManager::dispose()` 中同步遍历并清理全部活跃 `list_bindings`。
  - **理由**：彻底切断 `FocusManager -> list_bindings -> cleanup_fn -> FocusManager` 的直接强引用自环，且完全保持 `FocusListBinding` 公开 API 与行为兼容。
  - **证据**：`src/focus/list_binding.mbt:539-564`、`src/focus/manager.mbt:81-84`。
  - **被否替代方案**：改用 `cleanup_fn : (FocusManager) -> Unit` 虽然也不捕获 `self`，但 `() -> Array[FocusId]` 在类型层面进一步禁止清理闭包反向触碰 `FocusManager` 状态，更安全且更易审计。
  - **错时的返工后果**：若仍存在经 `list_bindings` 指向 `FocusManager` 的强引用，未调 `dispose()` 丢弃 `FocusManager` 时会泄漏整棵焦点树，违背核心目标 2。

- **D-02（`scripts/check-rc-cleanup.sh` 三类静态绕过封堵方案）**：
  - **结论**：
    1. **按构造路径独立核验**：对每个 `scope-owned` 结构体识别其全部构造函数（返回该结构体类型或 `Result[S, _]` / `S?` 的顶层函数或 `S::*` 静态构造，且排除仅作为只读 getter 的方法；构造委托如 `static_text -> text` 沿函数调用图可达继承被调构造函数的 `on_cleanup` 单元），逐一核验每个构造函数路径均清理了该结构体的全部闭包字段（dead-scope 早退分支如 `None => { ... }` 中仅写入 `None` / 非闭包字面量时不要求注册 `on_cleanup`，而真正分配活跃 `scope` 的构造路径必须覆盖全部闭包字段）。
    2. **扩展容器与非 `priv` 条目结构体**：将容器识别扩展至 `Map|Array|SlotPool|FixedArray|Deque` 以及 `Ref[(?:Map|Array|SlotPool|FixedArray|Deque)\[...\]`；清除判定支持 `FixedArray` 的 `.fill(None)` / 循环赋 `None`、`Deque` 的 `.clear()`、`Ref[容器]` 的 `.val.clear()` 或 `.val = []`/`Map([])`/`Deque::new()`；对所有包内结构体（不限 `priv`，含默认包内可见 `struct` 与 `pub struct`）作为容器元素时均纳入 `containerEntryFields` 强制审计容器字段清理，不再因 `vis !== "priv"` 放行。
    3. **核验 `subsystem-dispose` 的父级/作用域清理**：在所有包完成解析后建立跨包类型引用图（含 `@pkg.Type` 与同包 `Type`），对每个归类为 `subsystem-dispose` 的结构体 `S`：若存在直接持有 `S` 的父结构体 `P`（如 `AppCore` 持有 `A11yTree`/`FocusManager`/`DropRouter`/`MenuBar`，`AppSession` 持有 `AppCore`），则要求 `P`（或 `P` 的直接持有者的 `dispose`/`destroy_wire` 或 `on_cleanup`）中存在对 `S` 字段的 `.dispose()` 调用或对其全部闭包字段的直接清理；若 `S` 无任何父结构体持有，则要求在其构造/使用作用域内存在 `.on_cleanup(...dispose()...)` 或归类为明确暴露给外部调用者的独立根管理器并存在父级清理路径——对既无父级调用 `.dispose()` 又无 `on_cleanup` 调用的悬空 `subsystem-dispose` 结构体直接报违规！
  - **理由**：直接封堵 `evidence/d0/rc-bypass-repro.txt` 中实测通过的全部三类静态绕过，同时完整兼容仓库现有 25 个合法审计结构体（包括 `AppCore` 持有 4 个跨包子系统且 `AppSession::destroy_wire` 逐一调用 `.dispose()`）。
  - **证据**：`docs/prism-core-clock-rc-and-widgets/evidence/d0/rc-bypass-repro.txt` 与 `docs/prism-core-clock-rc-and-widgets/evidence/d0/baseline-slice.txt`。
  - **被否替代方案**：仅在现有 `check-rc-cleanup.sh` 上用正则特判白名单会违背「零手写白名单」原则并留有新绕过。
  - **错时的返工后果**：误报会阻塞 `ci.sh`，漏报会违背核心目标 2；因此在 M-01 先闭环并在全仓 `src/` + 扩充 `--self-test` 上验证。

- **D-03（国际键盘 `Option`/`AltGr` 字符插入判定规则）**：
  - **结论**：在 `src/app/blueprint.mbt` 新增纯函数 `is_printable_editor_text(text : String) -> Bool`（非空、且所有 UTF-16 代码单元均非 ASCII 控制字符 `0x00..0x1F` 与 `0x7F`）。在 `AppCore::handle_editor_key_event` 中：保留已有显式快捷键与编辑命令分支（`FocusManager::dispatch_key` Phase 1 已先于节点键监听器执行注册快捷键），对 `Char(_)` 与 `Space` 分支将放行条件更新为 `!mods.meta() && (!mods.ctrl() || mods.alt()) && is_printable_editor_text(resolved_text)`（其中 `Space` 在无 `ctrl`/`alt`/`meta` 且 `ev.text()` 为空时仍回退 `" "`，带 `alt` 时仅在 `ev.text()` 为非空可打印字符如 `\u00A0` 时插入）。同时将纯 `Ctrl`（`mods.ctrl() && !mods.alt()`）继续拦截，不插入控制字符或乱码。
  - **理由**：完整覆盖 macOS `Option+<key>`（`alt=true, ctrl=false, meta=false`）与 Windows 国际键盘 `AltGr`（`ctrl=true, alt=true, meta=false`），并与 `FocusManager` Phase 1 快捷键优先语义天然协同。
  - **证据**：`src/app/blueprint.mbt:197-357`、`src/focus/manager.mbt:2702-2730`。
  - **被否替代方案**：放行所有 `mods.ctrl()` 会导致未绑定的 `Ctrl+K` 等控制组合把字母插入编辑器，已否决。
  - **错时的返工后果**：仅影响 `src/app/blueprint.mbt` 局部逻辑，返工代价低。

- **D-04（单调时钟推进与 `Tooltip` / `ScrollView` 自动联动架构）**：
  - **结论**：
    1. 在 `src/widgets/overlay.mbt` 为 `OverlayLayer` 增加可选单调时钟源（`mut clock_ms : Int64`、`set_clock_ms(Int64)`、`tick(now_ms : Int64) -> Bool`、`has_pending_timers() -> Bool`）与 `Tooltip` 定时器注册表（`tooltip_tickers` / `tooltip_pending_checks`，全部在 `OverlayLayer` 与 `Tooltip` 的 `scope.on_cleanup` 中清理）；`Tooltip::try_new` 在未显式传入 `clock` 时自动读取所属 `OverlayLayer` 的 `clock_ms` 并在 `OverlayLayer` 注册自身，使任何挂载于 `@app.overlay_layer(ctx)` 的默认 `delay_ms = 500L` `Tooltip` 自动感知窗口单调时钟并在 `tick(now_ms)` 时到期打开。
    2. 在 `AppCore`（`src/app/blueprint.mbt`）维护单调 `mut clock_ms : Int64`、`overlay_layers` 弱清理表与 `scroll_views` 弱清理表（由 `@app.overlay_layer`、`@app.scroll_view` 自动注册，并提供 `ViewCtx::register_scroll_view` / `ViewCtx::register_tooltip` / `ViewCtx::clock_ms()` 供直接使用 `@widgets` 的业务方显式接入；所有条目均在 `scope.on_cleanup` 与 `AppSession::destroy_wire` 中清理）。
    3. 在 `AppSession`（`src/app/session.mbt`）新增公开接口：
       - `AppSession::advance_clock(self, now_ms : Int64) -> Bool`：单调更新 `clock_ms`（若 `now_ms > self.core.clock_ms` 则推进并同步给已注册 `OverlayLayer`/`Tooltip`），触发所有已注册 `OverlayLayer`/`Tooltip` 的 `tick(clock_ms)`，对所有 `has_pending_smooth_scroll() == true` 的已注册 `ScrollView` 调用 `step_smooth_scroll()`，返回本步是否产生状态变化；
       - `AppSession::has_active_timers_or_animations(self) -> Bool`：当且仅当存在 `Tooltip::is_pending()` 或 `ScrollView::has_pending_smooth_scroll()` 时返回 `true`（空闲与收敛后准确返回 `false`）。
       - 并在 `DesktopRuntime`、`MultiWindowVirtualHost`、`DesktopApp`、`VirtualHost` 提供对称透传方法，同时在 `CaretBlinkTick` 处理中仅当 `has_active_timers_or_animations()` 为 `true` 时联动步进一次（确保空闲 4K `CaretBlinkTick` 仍保持 0 布局补丁与 `< 1000 px²` 单微脏区）。
  - **理由**：不改动 `src/wire/` 与 `src/spine_native/`（严守与 `Q-02` 零交集边界），又为 `Q-03` 宿主 VSync 循环提供干净的 `advance_clock(now_ms)` + `has_active_timers_or_animations()` 契约，且支持开箱即用的 `@app.overlay_layer` + `Tooltip` 与 `@app.scroll_view`。
  - **证据**：`src/widgets/tooltip.mbt:146-497`、`src/widgets/scroll_view.mbt:1400-1440`、`src/widgets/overlay.mbt:440-573`、`src/app/facade.mbt:605-641,885-923`。
  - **被否替代方案**：在 `render_frame_wire` 无条件推进虚拟时间会破坏确定性并干扰 4K 闪烁测试；要求业务代码手动逐一调用 `Tooltip::tick` 与 `ScrollView::step_smooth_scroll` 违背 REQ-02。
  - **错时的返工后果**：接口签名被 `Q-03` 依赖，因此需在立项期定型并由独立评审审定。

- **D-05（长会话卫生：`A11yTree.focus_notifications` 有界消费 + `VirtualList.pinned_keys` 清理 + `DropRouter` 载荷与 UNC `file://`）**：
  - **结论**：
    1. `A11yTree`（`src/a11y/tree.mbt`/`types.mbt`）：引入上限常量 `pub const A11Y_MAX_FOCUS_NOTIFICATIONS : Int32 = 64`，在 `sync()` 追加通知时若达上限则移除最旧条目保证长会话严格 O(1) 有界内存；在 `A11yDiagnostics` 新增 `focus_notifications : Int32` 字段并纳入 `A11yDiagnostics::is_clean()`（要求 `== 0`，`dispose()` 已清空）；在 `AppSession::take_pending_a11y_update_wire()` 返回非空更新时排空 `self.core.a11y.drain_focus_notifications()`，既确保真实宿主每帧同步后归零，又 100% 兼容现有 `src/app/a11y_integration_test.mbt` 连续两次 `send_a11y_action` 后读取 2 条通知的断言。
    2. `VirtualList`（`src/virtual/virtual_list.mbt`）：在 `apply_splice`、`apply_set_at`、`apply_replace_all` 与 `apply_clear` 中将已不在 `self.key_to_index` 的键从 `self.pinned_keys` 同步剔除（`apply_clear` 直接 `self.pinned_keys.clear()`）。因 `VirtualTable` 与 `VirtualTree` 均委托内部 `VirtualList`，三者同步受益。
    3. `src/shell/dnd.mbt`：`normalize_local_path` 在解析 `file://` URI 且非 `file:///...`、非 `file://localhost/...` 时，区分 `file:////server/share/...`（剥离 `file://` 后保留 `//server/share/...` UNC）与 `file://server/share/...`（首个非 `/` 主机段后紧跟 `/`，保留 `//server/share/...` UNC 前缀），同时保持 `file:///tmp/...`、`file:///C:/...`、`file://localhost/...`、`\\server\share\...` 与中文/Emoji 百分号解码完全不变；在 `DropRouter::handle_drag_leave` 回调分发完成后重置 `self.last_payload = DragPayload::empty()`（`handle_drag_drop` 末尾调用 `handle_drag_leave` 同步释放）。
  - **理由**：逐项精准消除长会话内存泄漏与 UNC 路径回归，零破坏现有测试契约。
  - **证据**：`src/app/a11y_integration_test.mbt:134-150,444-506`、`src/virtual/virtual_list.mbt:587-844`、`src/shell/dnd.mbt:179-270,827-948`。
  - **被否替代方案**：在 `AppSession::render_frame_wire` 末尾直接清空 `focus_notifications` 会破坏 `src/app/a11y_integration_test.mbt`；已否决。
  - **错时的返工后果**：局部低风险，单测立即暴露。

- **D-06（多指针捕获保活与菜单栏代次所有权令牌）**：
  - **结论**：
    1. `src/app/session.mbt`：仅当当前 `self.core.active_pointer_id` 未持有指针捕获（`self.core.router.captured_node(self.core.active_pointer_id) is None`）时，才允许 `PointerMove` / `PointerWheel` / `PointerLeaveViewport` / `PointerDown` / `PointerUp` / `PointerCancel` 更新 `self.core.active_pointer_id`（若当前已捕获指针本身收到 `PointerUp` / `PointerCancel` 释放捕获，随后新事件可正常切换）。同时在 `query_interaction_state()` 优先回报当前实际持有捕获的指针 ID。
    2. `src/app/blueprint.mbt` + `src/app/facade.mbt`：在 `AppCore` 新增 `mut menu_bar_owner_gen : Int32`（初值 `0`）；`ViewCtx::set_menu_bar` 先递增 `menu_bar_owner_gen` 记为 `token`，清空并重建菜单栏，在其 `resolved_scope.on_cleanup` 中仅当 `core.menu_bar_owner_gen == token` 时才调用 `mb.clear()`。
  - **理由**：彻底消除多指针交错破坏拖拽捕获与视图切换期间旧作用域延迟卸载误清空新菜单栏的竞态缺陷。
  - **证据**：`src/app/session.mbt:816-947,1481-1485`、`src/app/facade.mbt:527-543`。
  - **被否替代方案**：无；状态机缺失维度必须补齐。
  - **错时的返工后果**：局部低风险。

- **D-07（桌面控件滚轮、标准快捷键与 `@app.button` 禁用/键盘激活）**：
  - **结论**：
    1. **多行 `TextEditorView` 默认滚轮**：在 `TextEditorView::register_pointer_listeners`（`src/editor/view.mbt`）增加 `PointerEventKind::Wheel` 监听；非单行模式下按 `(delta_x, delta_y)` 计算并夹紧新 `scroll_offset`（利用已有的文本内容宽高与视口内边距边界计算），更新 `scene.set_scroll_offset(self.scene_root, ...)` 并在实际位移时调用 `ctx.stop_propagation()`；单行模式水平溢出时亦可按需支持横向滚轮（若位移则消费）。
    2. **虚拟容器默认滚轮**：为 `VirtualList::try_new`、`VirtualTable::try_new`、`VirtualTree::try_new` 增加可选参数 `router? : @locus.PointerRouter`（默认 `None`，保持所有既有调用方 100% 兼容，如 `workspace.mbt` 中被 `ScrollView(delegate_scroll_offset=true)` 包裹的 `VirtualTable` 不受影响）。传入 `Some(r)` 时在 `viewport_scene` 上注册归属自身 `scope` 的 `Wheel` 监听器，调用 `set_scroll_offset(scroll_x + dx, scroll_y + dy)` 并在滚动实际发生时 `ctx.stop_propagation()`。在 `src/app/facade.mbt` 中：`ViewCtx` 新增 `priv delegated_scroll_parent : Bool`（`@app.scroll_view` 当 `config.delegate_scroll_offset == true` 时在 `content_ctx` 置 `true`），`@app.virtual_list` / `@app.virtual_table` / `@app.virtual_tree` 新增可选参数 `wheel_scroll? : Bool`（默认 `!ctx.delegated_scroll_parent`），启用时自动传入 `router=ctx.core.router`。
    3. **`TextEditorView` 桌面标准快捷键**：在 `TextEditorState` & `TextEditorView` 新增 `delete_to_line_start() -> Bool`（删除光标至当前逻辑行首，若已有非空选区则按标准行为删除选区，支持撤销栈）；在 `TextEditorView` 新增 `move_page_up(extend_selection? : Bool, query? : &@layout.TextLayoutQuery) -> Bool` 与 `move_page_down(...)`（按视口高度估算翻页行数步进并同步滚动）。在 `src/app/blueprint.mbt` 的 `handle_editor_key_event` 中接入：macOS `Cmd+Left/Right`（行首/行尾，含 `Shift` 扩选）、`Cmd+Up/Down`（文首/文尾，含 `Shift` 扩选）、`Cmd+Backspace`（删至行首）；Windows `Ctrl+Home/End`（文首/文尾，含 `Shift` 扩选）；双端 `PageUp/PageDown`（含 `Shift` 扩选）。
    4. **`@app.button` `disabled` 与键盘 `Enter`/`Space` 激活**：保留 `pub fn button(ctx : ViewCtx, label : () -> String, text_style? : @layout.TextStyle) -> ButtonBuilder` 原有签名与 `check-docs.sh` 兼容，新增级联方法 `ButtonBuilder::disabled(Bool)`、`ButtonBuilder::bind_disabled(() -> Bool)`、`ButtonBuilder::disabled_color(@locus.Color)`、`ButtonBuilder::focusable(key? : String, parent? : @focus.FocusId, tab_index? : Int32)`、`ButtonBuilder::focus_node() -> @focus.FocusId`（及可选在 `ButtonBuilder::a11y` 自动复用内部焦点节点并同步 `A11Y_STATE_DISABLED`）。禁用时阻止指针按下/点击与 `Enter`/`Space` 激活、重置 `pressed`/`hovered`、切换禁用配色与 `CursorKind::Arrow`、同步 `FocusManager::set_enabled(fid, !is_disabled)` 与 `A11yTree::set_state_flags`；聚焦且启用时按下 `Enter` 或 `Space` 触发 `click_handler` 并 `consume` + `stop_propagation`；所有新增闭包字段（如 `disabled_fn`）100% 在 `scope.on_cleanup` 置空并通过升级后的 `check-rc-cleanup.sh`。
  - **理由**：完整满足 REQ-09、完全向后兼容所有既有测试与 `check-docs.sh` 门面检查，同时从根源杜绝 `ScrollView(delegate_scroll_offset=true)` + `VirtualList`/`VirtualTable` 双重滚动冲突。
  - **证据**：`src/editor/view.mbt:493-526,986-1105`、`src/virtual/virtual_list.mbt:308-370`、`src/app/facade_test.mbt:265-341`、`src/app/blueprint.mbt:1471-1927`。
  - **被否替代方案**：无条件在 `VirtualList` 内部消费滚轮而不区分 `delegate_scroll_offset` 会导致 `ScrollView` 滚动条脱节；已否决。
  - **错时的返工后果**：影响 `src/app/` 与 `src/virtual/` 接口签名，需按本决定实施并一次性更新 `.mbti`。

## 4. 风险清单

| 编号 | 不确定的量 | 依赖它的决定 | 消除方式与分支 | 状态 |
|---|---|---|---|---|
| R-01 | 升级 `scripts/check-rc-cleanup.sh` 封堵三类绕过后，是否会在现有 `src/` 生产代码上暴露未预期的新违规或误报（特别是跨包 `subsystem-dispose` 父级追踪与多构造函数委托如 `static_text -> text`） | D-02 | 立项期已核查全仓 25 个现有审计结构体（5 个 `subsystem-dispose` 均由 `AppSession::destroy_wire` 清理，10 个 `scope-on-cleanup` 中仅 `TextBuilder` 有委托构造 `static_text`）；M-01 实现后在全仓 `src/` 实跑验证。若发现真实历史遗漏则顺带修复（在允许目录内），若属范围外包则记入 `out-of-scope` 并修正分析器边界 | 已退休（Cycle 1 干净克隆验证全仓 38 文件/25 结构体零违规零未知且 17 项自检+对抗变异全通过） |
| R-02 | `VirtualList`/`VirtualTable`/`VirtualTree` 接入默认 `Wheel` 滚动后，是否与现有 `workspace_app_root` 或 `facade_test.mbt` 中嵌套在 `ScrollView` 里的滚轮测试发生冲突 | D-07 | 立项期已核查 `workspace.mbt:1258`（直接调 `@virtual.VirtualTable::try_new`）与 `facade_test.mbt:265`（`@app.scroll_view` 嵌套 `@app.virtual_list`），通过可选 `router?` + `ViewCtx.delegated_scroll_parent` 精确隔离；M-03 运行全量 `app` 与 `virtual` 测试验证 | 已退休（立项期源码核验 + D-07 隔离设计，M-03 回归复核） |
| R-03 | `A11yTree.focus_notifications` 消费策略是否破坏既有 `src/app/a11y_integration_test.mbt` 断言 | D-05 | 立项期已阅读 `src/app/a11y_integration_test.mbt:134-150,444-506` 确认其跨两帧调用 `drain_focus_notifications()`，采用「`A11yTree` 固定上限有界队列 + `take_pending_a11y_update_wire` 排空 + `A11yDiagnostics::is_clean()` 断言」双保障方案 | 已退休（立项期源码核验 + D-05 确定） |
| R-04 | 并行任务 `Q-02` 先合入 `origin/main` 后，本分支合入 `origin/main` 与三平台远端 GitHub Actions CI 是否出现环境/冲突问题 | REQ-10, REQ-11 | 严守与 `Q-02` 零文件交集边界（每次验收核对 `git diff --name-only origin/main...HEAD`）；M-03.2 合入最新 `origin/main`（`git merge --no-edit origin/main`，不用 rebase）后推送并等待三平台 CI 全绿再合入 `main` | 已退休（Cycle 6 核实 PR #12 三平台 CI Run `50040009670` 全绿并 `--merge` 合入 `origin/main` `d10087692240d70cff8e7f36d0381b0d623b1018`，42 文件零越界，独立干净克隆全量门禁零警告通过） |

## 5. 验收契约

### 契约 C-01（对应核心目标 1：国际键盘输入与单调时钟动画驱动）
- **类别**：A 类
- **人口权威来源**：`src/app/`、`src/editor/`、`src/widgets/` 全量测试集（含新增 `Option`/`AltGr`、500ms 延迟 `Tooltip`、`smooth_scroll=true` 收敛、空闲停表与 4K 闪烁回归）在 `native`/`js`/`wasm-gc` 三后端的全量执行。
- **信任基**：MoonBit 1.0 编译器与三后端测试运行器、`scripts/ci.sh`。
- **未知即失败**：任何测试编译失败、警告（`--deny-warn`）或跳过均判失败。
- **残余容忍**：`0`（抄录自 Task「价值判断」）。
- **资格化方式**：正向验证 `Option`、`AltGr`（`Ctrl+Alt`）、500ms 延迟 Tooltip 到期打开、平滑滚动收敛与空闲 `has_active_timers_or_animations() == false`；负向对照纯 `Ctrl+<key>` 拦截、ASCII 控制字符拦截、显式快捷键优先、以及未达 500ms 截止时间前 Tooltip 不提前打开。
- **立项真实切片运行**（证据：`docs/prism-core-clock-rc-and-widgets/evidence/d0/baseline-slice.txt`）：
  - 7 个目标同构包实测（样本数 7 >= 5）：`native` `155/155`（5146ms，单包中位数 78ms）、`js` `155/155`（7335ms）、`wasm-gc` `155/155`（3576ms）；通过 155、失败 0、未知 0；三后端合计单位成本 ~16.1s/次。

### 契约 C-02（对应核心目标 2：Perceus RC 零自环与静态审计三类绕过封堵）
- **类别**：A 类
- **人口权威来源**：全仓 `src/**/*.mbt` 非测试生产文件全集（当前 38 文件、25 个审计结构体、2 个闭包枚举），由 `scripts/check-rc-cleanup.sh` 自动枚举；以及 `scripts/check-rc-cleanup.sh --self-test` 全量正反例夹具 + `src/focus` 三后端测试。
- **信任基**：Node.js 运行时、`scripts/check-rc-cleanup.sh` 源码解析器与三后端测试运行器。
- **未知即失败**：`check-rc-cleanup.sh` 对任何无法确定清理路径的结构体输出 `unknown > 0` 并以非零退出码失败。
- **残余容忍**：`0`（抄录自 Task「价值判断」）。
- **资格化方式**：`--self-test` 必须对三类新增绕过反例（双构造遗漏、`FixedArray`/`Deque`/`Ref[Array[...]]` 与非 `priv` 条目遗漏、悬空 `subsystem-dispose` 遗漏）全部给出非零失败并定位准确违规项，对对应正例全部通过（先红后绿证据基线见 `evidence/d0/rc-bypass-repro.txt`）。
- **立项真实切片运行**（证据：`evidence/d0/baseline-slice.txt`、`evidence/d0/rc-bypass-repro.txt`）：
  - 现有 `--self-test`：6/6 通过（40ms）；全仓审计：38 文件、25 结构体、`violations=0 unknown=0`（170ms）；3 类新绕过在基线脚本上 4/4 漏放（`exit=0`），证实基线确为红态；`./src/focus` `native` 16/16 通过（76ms）。

### 契约 C-03（对应核心目标 3：长会话内存卫生、所有权修复、桌面控件交互与合入 `main`）
- **类别**：A 类
- **人口权威来源**：全仓 `bash scripts/ci.sh`（11 包 `native` + 10 同构包 `js`/`wasm-gc` + `README.mbt.md` + `check-docs.sh` + `check-rc-cleanup.sh` + C11/macOS 原生宿主测试）、`git diff --name-only origin/main...HEAD` 文件边界全集、三平台远端 GitHub Actions CI（`ubuntu-latest`、`macos-latest`、`windows-latest`）以及 `origin/main` 干净克隆独立复验。
- **信任基**：GitHub Actions 三平台 runner、本机 macOS 工具链、MoonBit 1.0、`scripts/ci.sh`、`scripts/check-docs.sh`。
- **未知即失败**：任何边界外文件被修改、任何 `.mbti` 漂移、任何 `check-docs.sh` 错误或任意平台 CI 未全绿均判失败。
- **残余容忍**：`0`（抄录自 Task「价值判断」）。
- **资格化方式**：逐项新增正向与负向回归测试（`focus_notifications` 长会话上限与消费归零、`pinned_keys` 死键剔除与同键重插不复活、UNC `file://` 与非 UNC 对照、多指针捕获保活、菜单栏旧作用域卸载不误清空、多行编辑器与虚拟容器滚轮及外层 `ScrollView` 无双滚、桌面快捷键与 `Shift` 扩选、`@app.button` 禁用态拦截与键盘激活）+ 全量三平台 CI。
- **立项真实切片运行**（证据：`evidence/d0/baseline-slice.txt`）：
  - `scripts/check-docs.sh`：4 文档、55 链接、142 扫描文件，通过 142/142，失败 0，未知 0（83ms）；7 目标包三后端 155/155 通过（16.1s）。

## 6. 圈计划

### M-01（竖切片 · 最高风险先行）：Perceus RC 零自环与静态审计加固
- **状态**：`已完成`
- **覆盖要求**：REQ-03、REQ-04、REQ-10（局部边界与 `.mbti`）
- **前置里程碑**：无
- **退休风险**：R-01
- **可观察结果**：`FocusManager::bind_list`（挂载/分离）零反向强捕获 `FocusManager`；`scripts/check-rc-cleanup.sh --self-test` 拦截全部三类新增绕过反例并通过正例；全仓 `scripts/check-rc-cleanup.sh` 零违规零未知；`./src/focus` 三后端测试全绿。
- **验收命令**：
  - `bash scripts/check-rc-cleanup.sh --self-test`
  - `bash scripts/check-rc-cleanup.sh`
  - `moon check --deny-warn --target native ./src/focus && moon test --target native ./src/focus && moon test --target js ./src/focus && moon test --target wasm-gc ./src/focus`
  - `bash scripts/check-docs.sh`
  - 文件边界核对：`git diff --name-only origin/main...HEAD` 仅含允许路径
- **进度量**：`open-reqs(down)`（初值 `11`，M-01 完成后降至 `9`）
- **估算圈数**：`1` 圈（步 `M-01.1`：修改 `src/focus/{list_binding,manager,focus_test}.mbt` + `scripts/check-rc-cleanup.sh`，单次验证 < 10s）。
- **量反映不了的完成条件**：`list_bindings` 中不留任何捕获 `self : FocusManager` 的闭包；升级后的 RC 审计器不引入硬编码白名单。
- **初始步划分**：
  - `M-01.1`：完成 REQ-03 与 REQ-04 全部代码与自检夹具、更新 `.mbti`（如有）、跑通 M-01 验收命令并提交检查点，标 `待审`。

### M-02：国际键盘、单调时钟驱动、长会话卫生与路径/指针/菜单所有权
- **状态**：`已完成`
- **覆盖要求**：REQ-01、REQ-02、REQ-05、REQ-06、REQ-07、REQ-08、REQ-10（局部边界与 `.mbti`）
- **前置里程碑**：M-01
- **退休风险**：无（复核 R-03）
- **可观察结果**：
  - `Option` / `AltGr` 可打印字符正常插入编辑器，纯 `Ctrl` 与控制字符继续拦截；
  - `AppSession::advance_clock(now_ms)` 与 `has_active_timers_or_animations()` 驱动默认 `delay_ms = 500L` `Tooltip` 到期打开与 `smooth_scroll = true` `ScrollView` 收敛并空闲停表，4K `CaretBlinkTick` 零布局补丁与 `< 1000 px²` 微脏区不退化；
  - `A11yTree.focus_notifications` 有界消费并纳入 `A11yDiagnostics::is_clean()`；`VirtualList.pinned_keys` 在 4 类 patch 中剔除死键；UNC `file://` 规范化正确且 `Drop`/`DragLeave` 释放 `last_payload`；副指针不覆盖主指针捕获；`ViewCtx::set_menu_bar` 按代次令牌防误清空。
- **验收命令**：
  - `bash scripts/update-mbti.sh`（零漂移）
  - `bash scripts/check-docs.sh && bash scripts/check-rc-cleanup.sh --self-test && bash scripts/check-rc-cleanup.sh`
  - `moon check --deny-warn` 与 `moon test`（`native`/`js`/`wasm-gc`）覆盖 `./src/focus ./src/a11y ./src/virtual ./src/widgets ./src/editor ./src/shell ./src/app`
  - 文件边界核对
- **进度量**：`open-reqs(down)`（M-02.1 后降至 `7`，M-02.2 完成后降至 `3`）
- **估算圈数**：`2` 圈（步 `M-02.1` 完成 REQ-01+REQ-02；步 `M-02.2` 完成 REQ-05+REQ-06+REQ-07+REQ-08 并标 `待审`）。
- **量反映不了的完成条件**：不修改 `src/wire/` 与 `src/spine_native/`；新增闭包字段全部通过 M-01 加固后的 `check-rc-cleanup.sh`。
- **初始步划分**：
  - `M-02.1`：实现 REQ-01（`Option`/`AltGr`）与 REQ-02（单调时钟 + `Tooltip`/`ScrollView` 联动）及三后端回归测试，提交检查点。
  - `M-02.2`：实现 REQ-05、REQ-06、REQ-07、REQ-08 及三后端回归测试，运行 M-02 全量验收命令，提交检查点并标 `待审`。

### M-03：桌面控件滚轮/快捷键/按钮增强、全量门禁与 PR+CI 合入 `main`
- **状态**：`已完成`
- **覆盖要求**：REQ-09、REQ-10、REQ-11
- **前置里程碑**：M-02
- **退休风险**：R-04（并复核 R-02）
- **可观察结果**：
  - 多行 `TextEditorView` 与 `VirtualList`/`VirtualTable`/`VirtualTree` 具备默认滚轮响应且与 `ScrollView(delegate_scroll_offset=true)` 无双滚冲突；
  - `TextEditorView` 支持 macOS `Cmd+Left/Right/Up/Down/Backspace`、Windows `Ctrl+Home/End`、`PageUp/PageDown`（含 `Shift` 扩选）；
  - `@app.button` 支持可选 `disabled` 状态与键盘焦点 `Enter`/`Space` 激活；
  - 全仓 `bash scripts/ci.sh` 与 `bash scripts/check-docs.sh` 零警告全绿，零越界文件，分支合入最新 `origin/main` 后经 PR 触发三平台 GitHub Actions CI 全绿并合入 `main`，验收者在 `origin/main` 干净克隆上复验全绿。
- **验收命令**：
  - 本地：`bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`git diff --name-only origin/main...HEAD`
  - 远端与合入：`gh pr checks prism-core-clock-rc-and-widgets --watch`（`ubuntu-latest`/`macos-latest`/`windows-latest` 全绿）、`gh pr merge prism-core-clock-rc-and-widgets --merge`
  - 最终验收：在 `origin/main` 的独立干净克隆上运行 `DELTA_DIR=/Users/draco/Work/fluxionlab/delta LAYOUT_DIR=/Users/draco/Work/fluxionlab/layout/main LOCUS_DIR=/Users/draco/Work/fluxionlab/locus/main bash scripts/ensure-deps.sh && bash scripts/ci.sh && bash scripts/check-docs.sh`
- **进度量**：`open-reqs(down)`（M-03.1 后降至 `1`，M-03.2 合入 `main` 后降至 `0`）
- **估算圈数**：`2` 圈（步 `M-03.1` 实现 REQ-09 并过本地全量 `ci.sh`；步 `M-03.2` 合入 `origin/main` + PR + 三平台 CI + `gh pr merge` 并标 `待审`）。
- **量反映不了的完成条件**：`origin/main` 干净克隆复验通过且 `git merge-base --is-ancestor prism-core-clock-rc-and-widgets origin/main` 成立。
- **初始步划分**：
  - `M-03.1`：实现 REQ-09 全部功能与三后端测试，更新 `.mbti`，运行本地 `bash scripts/ci.sh` 与 `bash scripts/check-docs.sh` 全绿并提交检查点。
  - `M-03.2`：合并最新 `origin/main`，重跑 `bash scripts/ci.sh` 与 `bash scripts/check-docs.sh`，推送分支、开启 PR、等待三平台 CI 全绿后 `gh pr merge --merge`，标 `待审`。

## 7. 估算与硬预算

- **预计总圈数 `C = 5`**（M-01: 1 圈；M-02: 2 圈；M-03: 2 圈）。
- **单位成本与假设**：
  - 实测三后端 7 目标包测试耗时 `16.1s`（单包 `native` 中位数 `78ms`），`check-docs.sh` + `check-rc-cleanup.sh` 合计 `0.3s`；完整 `scripts/ci.sh`（含 macOS 原生编译与运行）预计 `~60-90s`；远端三平台 GitHub Actions CI 预计 `~5-10 min`。
  - 工作者每步墙钟假设 `3-8 min`，验收者每圈干净克隆复验假设 `2-5 min`（首个里程碑完成后按实测更新）。
  - 下一次核对点：`M-01.1` 验收结束（`cycle 1/5`）。
- **硬预算**：付费验证上限 `0 美元`（来源：Task「价值判断」；当前已用量 `0 美元`）。
