```text
status: 立项中
design-round: 1/3
cycle: 0/6
current-milestone: M-01
milestones: 0/4
risks: 2/5
progress: remaining_steps(down): 5
reentries: 0
next-step: 待评审
```

# 设计文档：原生子视图槽位、双平面浮层接缝、跨线程唤醒、多窗口关闭拦截、a11y_id 与自定义导出转发

## 1. 背景与基线

- **仓库与分支**：隔离 worktree（分支 `prism-native-slots-wake-and-a11y-id`），起始提交 `28452f227b64cd86f8b4ec50e197c1492c566ff6`，生成任务文件前工作树干净。
- **工具链**：`moon 0.1.20261207 (454d7df 2026-12-07)`、`node v26.13.0`、`Apple clang version 21.0.0`。
- **只读上游核实（均在 `.deps/*` 锁定，无需上游改动）**：
  - `fluxionlab/delta`：`7a803b7c2da4c4f4e5f927fd14d47aaf78712b8e`（`OwnerScope`、`ScopedAction` / `ScopedCallback` / `ScopedCell`）。
  - `fluxionlab/layout`：`4639a577273d97fd9635fa73a875f631819d268f`。
  - `fluxionlab/locus`：`d160a940a47f9b01c1176d46c8dadd35060de174`（已在 `.deps/locus/src/scene/` 与 `.deps/locus/src/input/` 核实：`BASE_PLANE = 0`、`SceneGraph::set_plane` 继承子树、`flush_frame_by_plane` 按平面返回脏区、`mark_full_viewport_dirty` 标记全部活跃平面、`mark_plane_full_viewport_dirty` 单独标记指定平面、`build_display_list_for_plane`、`hit_test_plane_xy`、`hit_test_subtree_xy`、`ancestor_clip_world_aabb`、`local_to_world_rect`）。
  - `fluxionlab/headless`：`c0b970aba56d39059986fb3fc1bf9ca65e6ab001`。
- **基线切片实测证据**：
  - `docs/prism-native-slots-wake-and-a11y-id/evidence/d0/baseline-slices.txt`：
    - `scripts/check-docs.sh`：`DOCS_CHECK_PASS docs=4 links=77 scanned_files=154 root_pub=1 app_leaks=0`（`<1s`）
    - `scripts/check-rc-cleanup.sh`：`--self-test` `24/24`（`negative_rejected=19 positive_passed=5`）+ 全仓 `files=39 audited_structs=25 closure_enums=2 violations=0 unknown=0`（`<1s`）
    - `moon test --target native ./src/wire ./src/a11y`：`32/32` 通过（`2s`）
  - `docs/prism-native-slots-wake-and-a11y-id/evidence/d0/symbol-audit-slice.txt`：
    - `spine_native.a` 发布归档 `audit-native-symbols.mjs`：`moonbit_init=1 exported=48/48`（冷编 `~10s`，增量审计 `<1s`）
  - `docs/prism-native-slots-wake-and-a11y-id/evidence/d0/c11-wake-probe.txt`：
    - C11 `<pthread.h>` + `_WIN32` 无 `<windows.h>` `SRWLOCK`/`CONDITION_VARIABLE` 前向声明最小实验：`C11_WAKE_PROBE_OK`、`NO_OS_HEADER_OK`。

## 2. 目标与完成定义

| 要求 | 归属目标 | 归属里程碑 | 确立方式 |
| --- | --- | --- | --- |
| R-01 跨线程安全唤醒注册表（`prism_register_wake`/`unregister_wake`/`request_frame` + `@app` `request_frame`） | 核心目标 1 | M-01 | 三后端同构单测 + C11 多线程并发唤醒/注销 `in_flight` 排空测试 + `test-native-hosts.sh` 无 `<windows.h>` 静态校验 + `windows-latest` CI 实跑 |
| R-02 `NativeSurfaceSlot` 与 `"PRMS"` 增量二进制协议 + `prism_native_slot_tree.{h,c}` | 核心目标 1 | M-01 | 三后端同构布局/裁剪/显隐/200 轮增删零泄漏测试 + C11 `"PRMS"` 编解码与畸形包测试 + `check-rc-cleanup.sh` + 5 处 `SHARED_SRCS` 同步构建 |
| R-03 双平面浮层分离（`Base`/`Overlay`）、共享文本/图像池统一退休、`hit_test_overlay`、`ExternalFocusChanged` | 核心目标 1 | M-01 | 三后端双平面增量与失焦单测 + C11 双平面原子提交/单面拒绝无 `PRISM_ERR_POOL_VIOLATION` 与命中穿透回归 |
| R-04 `CloseRequested` 异步关闭拦截与 `prism_window_lifecycle_vtable_t` | 核心目标 1 | M-01 | 三后端 `on_close_requested` 返回 `false`/`true` 与请求队列单测 + C11 非重入 `in_host_callback` 回归 + `check-rc-cleanup.sh` |
| R-05 全链路 `a11y_id`（`src/a11y`、`@app`、`"PRMA"`、`prism_a11y_tree`、macOS、Windows） | 核心目标 2 | M-02 | 三后端单测 + C11 `"PRMA"` UTF-16 `identifier` 往返 + macOS `accessibilityIdentifier` 实测 + Windows `UIA_AutomationIdPropertyId` 静态检查与 `windows-latest` CI 实跑 |
| R-06 `--extra-export-pkg` 自定义 `#export_name` 转发与联合符号审计 | 核心目标 3 | M-03 | `gen-external-wrapper.mjs` / `audit-native-symbols.mjs` 正反对照（重名/非 `pub`/未知类型/空包拒绝） + `test-external-app.sh` 多文件包 `ext_app_ping`/`ext_app_push_bytes` 三平台实跑 |
| R-07 双端兼容边界、全仓门禁与 PR 三平台全绿合入 `main` | 核心目标 1、2、3 | M-04 | `ci.sh`、`check-docs.sh`、`check-rc-cleanup.sh`、`test-external-app.sh`、`verify-clean-clone.sh` 全绿 + GitHub Actions 三平台全绿合入 `main` + `origin/main` 干净克隆终验 |

**完成定义**：核心目标 1–3 的全部验收契约通过（残余 `0`），风险 `R-01..R-05` 全部退休，里程碑 `M-01..M-04` 全部为 `已完成` 且已在 `origin/main` 干净克隆上完成终验。

## 3. 决定登记

- **D-01（跨线程安全唤醒注册表实现）**：在 `src/spine_native/spine_abi.h` 与 `spine_stub.c` 实现持久化线程安全唤醒表（固定或动态扩容槽位，支持指定 `window_handle` 及全局 `0` 广播），并在 `platforms/shared/prism_spine_bridge.{h,c}` 暴露 `prism_register_wake` / `prism_unregister_wake` / `prism_request_frame` 转发包装。`#if !defined(_WIN32)` 用 `<pthread.h>` 静态初始化 `PTHREAD_MUTEX_INITIALIZER` / `PTHREAD_COND_INITIALIZER`；`#if defined(_WIN32)` 严禁 `#include <windows.h>`，直接前向声明 ABI 恒定的 `kernel32` `SRWLOCK`/`CONDITION_VARIABLE`（静态零初始化 `{0}`，`__declspec(dllimport)` + `__stdcall` 声明 4 个函数，Windows 侧默认链接 `kernel32.lib`）。`prism_request_frame(window_handle)` 在锁内拷贝匹配回调并递增槽位 `in_flight`，**释放锁后再调用回调**，返回后重新加锁递减 `in_flight` 并在归零时广播唤醒；`prism_unregister_wake(window_handle, expected_user_data)` 校验 `user_data`、标记注销并循环等待该槽 `in_flight == 0` 后返回。MoonBit 侧通过 `extern "C"` 调用 `prism_request_frame`，在 `AppSession`（绑定可选 `request_frame_hook` / 窗口句柄）、`ViewCtx::request_frame` 与 `DesktopRuntime::request_frame` 暴露。
  - *理由*：避免回调持锁死锁与悬垂 `user_data` 竞争，满足 `test-native-hosts.sh` 无 `<windows.h>` 硬门禁且零初始化竞态。
  - *证据*：`docs/prism-native-slots-wake-and-a11y-id/evidence/d0/c11-wake-probe.txt`。
  - *被否方案*：C11 `<threads.h>`（macOS Apple Clang 缺失）或 `windows.h`（被静态门禁禁止）。
  - *返工后果*：若 Windows MSVC 链接或调用约定不符，仅需调整 `spine_stub.c` `_WIN32` 条件分支，不影响 MoonBit 与协议层。

- **D-02（`NativeSurfaceSlot` 声明式模型与 `"PRMS"` v1 协议）**：
  - 在 `src/app/` 新增 `pub(all) enum NativeSlotKind { ExternalView; VideoSurface }`（线编码 `1` / `2`）与 `pub fn native_slot(ctx : ViewCtx, slot_id~ : Int32, kind? : NativeSlotKind, z_order? : Int32, corner_radius? : Double, visible? : () -> Bool) -> BoxBuilder`。槽位复用 `BoxBuilder` 的常规 `@layout` 与 `@locus` 节点（默认无绘制背景，`PointerEvents::None` 或可配置，使其参与 Flexbox/Grid 排版），并在 `AppCore.native_slots` 注册。
  - `visible` 闭包采用 `@delta.ScopedCell[() -> Bool]`（绑定当前 `OwnerScope`），随作用域销毁自动置空并在 `OwnerScope::on_cleanup` 与 `AppSession::destroy_wire` 两处同步清理，彻底满足 `check-rc-cleanup.sh` 零违例。
  - 每帧在 `layout.compute_incremental` 与 `scene.flush_frame` / `flush_frame_by_plane` 后同步槽位表：经 `scene.local_to_world_rect` 取逻辑世界矩形，经 `scene.ancestor_clip_world_aabb` 取祖先裁剪交集（若无祖先裁剪则以视口或无裁剪标志表示，若交集为空、`Display::None`、节点不可见或 `visible()` 返回 `false` 则有效可见性为 `false`）；仅在相对上次已发布快照发生变化或增删时发出 8 字节对齐小端 `"PRMS"` v1（magic `0x534D5250U`）增量包，窗口销毁发射 `full_reset = true` 清空包；纳入 `SessionDiagnostics`（`native_slots_clean`、`registered_native_slots == 0`）。
  - `"PRMS"` 常量严格仅定义在 `src/wire/`（绝不从 `src/app/` 重导出，守卫 `check-docs.sh` `app_leaks == 0`）。C 侧在 `platforms/shared/prism_native_slot_tree.{h,c}` 实现 O(1) 哈希表镜像、事务性解码与生命周期钩子，同步加入全部 5 处构建/测试脚本 `SHARED_SRCS`。
  - *理由*：复用既有 `PRMI`/`PRMA`/`PRMM` 的增量通道与镜像表架构，零新概念负担，直接为 `Q-02` 的每槽位裁剪容器提供精确世界框 + 祖先裁剪框。
  - *被否方案*：在 `FrameCommit` 内部塞入槽位指令（破坏 `@locus` 17 类渲染流独立性并污染 `DisplayFrame`）。
  - *返工后果*：若 `"PRMS"` 字段缺失，需同步更新 `src/wire/` 与 `platforms/shared/prism_wire.c` + `prism_native_slot_tree.c`。

- **D-03（双平面浮层分离与共享池原子退休）**：
  - 定义常量 `OVERLAY_PLANE : Int32 = 1`（相对 `@locus.BASE_PLANE = 0`）。在 `WindowConfig` 与 `AppSession::new_with_runtime` / `DesktopRuntime::create_window` 新增带默认值参数 `split_overlay_plane~ : Bool = false`（100% 兼容既有单画布模式）。
  - 当 `split_overlay_plane == true` 时：注册的每个 `OverlayLayer` 根节点执行 `scene.set_plane(layer.root_scene(), Some(OVERLAY_PLANE))`（`@locus` 自动继承至全部浮层后代）；帧提交调用 `scene.flush_frame_by_plane(viewport~)`，分别用 `build_display_list_for_plane` 生成 `base`（`BASE_PLANE`）与 `overlay`（`OVERLAY_PLANE`）两份标准 `"PRMF"` `FrameCommit`（同 `frame_seq`）：
    - `base` 携带全窗 `scene_acquired_ids` / `scene_retired_ids`；`overlay` 携带空 `scene_acquired_ids = []` / `scene_retired_ids = []`（`overlay` 的 `DrawTextRun` 仍被宿主 `prism_text_pool_stage_candidate` 纳入 `candidate_held` / `gpu_in_flight` 保护）。
    - `AppSession.pending_commit` 跟踪 `base_pending : Bool` 与 `overlay_pending : Bool`：单平面模式 `overlay_pending = false`，既有 `ack_frame(seq)` 行为零变化；双平面模式需 `ack_frame(seq)` 与 `ack_overlay_frame(seq)`（新增导出 `prism_window_ack_overlay_frame` / `prism_window_reject_overlay_frame`）**均确认**后才推进 `host_confirmed_ids`；任一平面拒绝即保留旧 `host_confirmed_ids` 并调用 `scene.mark_full_viewport_dirty()` 标记全部平面重同步。宿主侧先 `stage` 两平面、先光栅化 `overlay`（不触碰 `scene_held`）、成功后光栅化并提交 `base`（原子更新 `scene_held`），确保任意失败路径 `prism_text_pool` 零提前释放、零 `PRISM_ERR_POOL_VIOLATION`。
  - 浮层命中查询：`AppSession::hit_test_overlay(x, y) -> Bool` 在双平面模式直接调用 `@locus.hit_test_plane_xy(scene, OVERLAY_PLANE, x, y)`，在单平面模式遍历 `overlay_layers` 调用 `@locus.hit_test_subtree_xy(scene, root_scene, x, y)`；命中面板或 `DismissScrim` 遮罩返回 `true`（C-ABI 返回 `1`），空白穿透区或非有限坐标返回 `false`（`0`），不触发任何重入回调。
  - 外部焦点协调：新增 `HostEvent::ExternalFocusChanged(slot_id~ : Int32, focused~ : Bool)`（`EVENT_TAG_EXTERNAL_FOCUS_CHANGED = 29`）；当 `focused == true` 时调用 `focus.clear_focus()` 并对活动 `TextEditorView` 取消/收口焦点闪烁（停止光标可见），`focused == false` 时仅记录外部焦点退出。
  - *理由*：100% 复用上游 `@locus` 已验证平面原语，从协议状态机层面杜绝双平面文本句柄竞态。
  - *证据*：`.deps/locus/src/scene/{scene_graph,kinematics}.mbt`、`.deps/locus/src/input/hit_testing.mbt`、`platforms/shared/prism_text_pool.c`。
  - *被否方案*：在双平面中各自独立维护文本池（会导致重复 CoreText/DirectWrite 塑形与句柄空间分裂）。
  - *返工后果*：若双平面 `ack` 协议被宿主误用，可通过单一双平面事务辅助函数封装收口。

- **D-04（`CloseRequested` 异步关闭拦截与 `prism_window_lifecycle_vtable_t`）**：
  - 新增 `HostEvent::CloseRequested`（`EVENT_TAG_CLOSE_REQUESTED = 30`）与 `ViewCtx::on_close_requested(self, cb : () -> Bool)`（经 `@delta.ScopedCell[() -> Bool]` 或 `AppCore` 受管表存储并在 `OwnerScope::on_cleanup` 与 `destroy_wire` 清零）。收到 `CloseRequested` 时：若存在存活拦截器且任一返回 `false`，窗口保持存活不销毁；若无拦截器或全部返回 `true`，在 `AppSession` 按既有 `Close` 语义执行无下一帧严格销毁并返回 teardown commit。
  - 新增可选 `prism_window_lifecycle_vtable_t`（`PRISM_WINDOW_LIFECYCLE_ABI_VERSION = 1U`，字段含 `request_open_window`、`request_open_child_popup`、`request_update_child_popup_frame`、`request_set_window_title`、`request_close_window`），经 `prism_spine_set_window_lifecycle_vtable` / `prism_bridge_window_set_lifecycle_callbacks` 注册。MoonBit 在 `@app` 提供对应的 `ViewCtx` / `AppSession` / `DesktopRuntime` 请求方法（如 `request_open_window`、`request_open_child_popup`、`request_update_child_popup_frame`、`request_set_window_title`、`request_close_window`），在无原生 vtable 的同构内存宿主中落入可观测请求队列供单测断言；在 `spine_native` 中受 `in_host_callback` 守卫并要求宿主入队延迟执行，回调内同步重入 MoonBit 一律返回 `PRISM_ERR_REENTRANCY`。
  - *理由*：解耦 MoonBit 异步清理（如 CEF 标签关闭排空）与原生窗口关闭，并完全避免在帧/事件栈内同步创建/销毁原生窗口导致的重入崩溃。
  - *被否方案*：在 `Close` 事件中拦截（破坏既有 `Close` 必须立即销毁的契约与大量既有测试）。
  - *返工后果*：局部于事件分发与新增可选 vtable，不波及既有事件路径。

- **D-05（`"PRMA"` v1 零膨胀扩展 `a11y_id`）**：
  - 在 `src/a11y/` 为 `A11yNodeOptions` 新增字段 `identifier : String`（`A11yNodeOptions::new(..., identifier? : String = "")` 向后 100% 兼容）、`A11yNodeSnapshot.identifier : String` 及 `A11yTree::set_identifier(self, id, identifier) -> Bool`（变更时标脏触发增量补丁）。
  - 在 `src/app/` 为 `BoxBuilder`、`ButtonBuilder`、`TextBuilder` 新增 `.a11y_id(self, id : String) -> Self`，为 `text_editor` 新增可选参数 `a11y_id? : String`。
  - 在 `"PRMA"` v1（`A11Y_NODE_HEADER_BYTES = 96`）中，将节点固定头偏移 `+60` 的原 4 字节 `reserved = 0` 启用为 `identifier_u16 : Int32`（范围 `0..=A11Y_MAX_UTF16_LEN`），UTF-16LE `identifier` 载荷紧接在 `value` 之后、8 字节零填充之前。空 `identifier` 时报文与旧版 100% 字节一致；更新 `src/wire/wire_test.mbt` 原 `+60` 预留位单测为 `identifier_u16` 负值/超长/截断/UTF-16 往返校验。
  - 在 `platforms/shared/prism_a11y_tree.{h,c}` 为 `prism_a11y_node_t` 增加 `identifier_utf16` / `identifier_utf16_len` / `identifier_capacity`；macOS `PrismA11yElement` 实现 `- (NSString *)accessibilityIdentifier`（非空返回对应 `NSString`，空返回 `nil` 或空串并按 AppKit 惯例保持确定性——采用空返回 `@""` 或按节点存在返回非空 `NSString`；统一约定：节点不可用返回 `nil`，暴露节点空 `identifier` 返回 `@""`、非空返回对应 UTF-16 `NSString`）；Windows `PrismUiaNodeProvider::GetPropertyValue` 增加 `case UIA_AutomationIdPropertyId:` 返回 `VT_BSTR`（`bstr_from_utf16(node->identifier_utf16, node->identifier_utf16_len)`）。
  - *理由*：零头部膨胀、保持 `"PRMA"` v1 版本号与旧包字节兼容，双端均零额外编码转换（直通 UTF-16）。
  - *被否方案*：升级 `"PRMA"` 到 v2 并扩大节点头至 104 字节（增加无必要的协议分叉与双版本解码复杂度）。
  - *返工后果*：若需变更空 `identifier` 在 macOS 的返回值（`@""` vs `nil`），仅需调整 `prism_macos_a11y.m` 3 行代码。

- **D-06（`--extra-export-pkg` 多文件转发与联合符号审计）**：
  - 扩展 `scripts/gen-external-wrapper.mjs`：新增可重复 CLI 参数 `--extra-export-pkg <pkg_import_path>:<pkg_dir>`（同时保留对 `opts.extraExportPkgs` 编程调用的支持）。对每个 `<pkg_dir>` 递归/直属扫描该包目录下全部非测试 `.mbt` 文件（排除 `*_test.mbt`、`*_wbtest.mbt`）：提取每个文件的 `#export_name(...)`（复用单文件严格解析器，允许辅助 `.mbt` 文件为 `0` 个导出，但整个 `--extra-export-pkg` 包汇总导出数必须 `>= 1`，`spine_native.mbt` 仍要求 `>= 1`）。
  - 别名与模块依赖：在生成的 `wrapper/moon.pkg` 中为每个额外导出包分配唯一确定性别名 `@ext_export_0`、`@ext_export_1`…；在 `wrapper/moon.mod` 中根据 `<pkg_import_path>` 匹配 `--app-dir` 或 `--extra-member` 模块清单并去重补入 `import { ... }`；跨 `spine_native` 与全部 `--extra-export-pkg` 检查全局 `exportName` 重名、非 `pub` 声明、未知 ABI 类型或非法 `#borrow`/`#owned`，任一违例立即报错退出（`unknown = fail`）。生成的转发函数使用确定性不冲突的包装函数名（如 `wrap_ext_<pkgIdx>_<fnName>`）并先调用 `ensure_external_app_registered()` 再原样转发参数/返回与 `#borrow`/`#owned`。
  - 扩展 `scripts/audit-native-symbols.mjs`：新增可重复 `--extra-export-pkg <pkg_import_path>:<pkg_dir>`（或 `--extra-export-dir <pkg_dir>`，与 `gen-external-wrapper.mjs` 参数格式保持一致），联合计算 `spine_native.mbt` 与全部 `--extra-export-pkg` 的预期导出全集并核验 `moonbit_init == 1` 且 `exported == N/N`。同步透传接入 `scripts/build-macos-app.sh`、`scripts/build-windows-app.sh` 与 `scripts/test-external-app.sh`。
  - *理由*：保持单一权威解析器（`gen-external-wrapper.mjs` 被 `audit-native-symbols.mjs` 导入复用），杜绝生成与审计口径漂移。
  - *被否方案*：手工传入符号名白名单 `--extra-symbol`（违反结构性权威人口原则，容易遗漏签名或 `#borrow` 标注）。
  - *返工后果*：集中于 2 个 `.mjs` 脚本与 3 个 `.sh` 脚本，改动面高度内聚。

- **D-07（Perceus RC 与 `check-docs.sh` 零违例守卫）**：所有新增闭包字段（`NativeSlotEntry.visible`、`close_requested` 拦截器等）统一使用 `@delta.ScopedCell` / `@delta.ScopedCallback` 或由 `AppCore` 受管表持有并在 `OwnerScope::on_cleanup` 与 `AppSession::destroy_wire` 两处显式清零；严禁向 `src/app/` 公开导出现场线协议常量（`MAGIC`/`HEADER_SIZE`/`OFFSET`/`WIRE_`）；`src/pkg.generated.mbti` 保持仅导出 `pub fn version() -> String`。

- **D-08（ABI 零破坏演进）**：所有既有 48 个 `#export_name` 符号签名与既有 6 个 vtable 结构体布局保持 100% 不变；新增功能仅通过新增可选 vtable（`native_slot`、`overlay`、`lifecycle`）与新增导出函数交付，确保既有 `platforms/macos/` 与 `platforms/windows/` 测试零回归。

## 4. 风险清单

| 编号 | 不确定的量 | 依赖它的决定 | 消除方式与分支 | 状态 |
| --- | --- | --- | --- | --- |
| R-01 | 上游 `@locus`（`d160a940`）是否已具备完整的平面分区渲染、子树/平面命中与祖先裁剪世界框原语 | D-02、D-03 | 立项期核实 `.deps/locus/src/scene/{scene_graph,kinematics}.mbt` 与 `.deps/locus/src/input/hit_testing.mbt`（已确认全部就绪，无上游框架需求） | 已退休 |
| R-02 | 无 `#include <windows.h>` 的 C11 跨平台同步原语（`<pthread.h>` + `_WIN32` `SRWLOCK` 前向声明）是否满足 Clang `-std=c11 -Wall -Wextra -Werror` 与 `test-native-hosts.sh` 头文件禁令 | D-01 | 立项期最小编译与正则门禁实验（`evidence/d0/c11-wake-probe.txt`：`C11_WAKE_PROBE_OK` + `NO_OS_HEADER_OK`） | 已退休 |
| R-03 | 双平面 `Base`+`Overlay` 异步提交、单面拒绝与同帧文本退休交错下，`prism_text_pool` 与 `AppSession.host_confirmed_ids` 是否存在提前释放或 `PRISM_ERR_POOL_VIOLATION` | D-03 | M-01.1 同构双平面状态机单测 + M-01.2 C11 拒绝/重试/200 轮动态槽位与浮层压测；若某交错触发冲突，则收紧宿主双平面 staging 顺序并固化回归用例 | 开放（M-01 退休） |
| R-04 | 新增闭包字段（`native_slot` `visible`、`on_close_requested`）及 `"PRMA"` `+60` 字段启用是否触发 `check-rc-cleanup.sh` 未知/违例或既有测试失败 | D-02、D-04、D-05、D-07 | M-01 与 M-02 每步运行 `check-rc-cleanup.sh` 及全量三后端/C11 测试；若 `check-rc-cleanup.sh` 报未知模式，改为标准 `@delta.ScopedCell` 或在 `AppCore` 显式双路径清零 | 开放（M-02 退休） |
| R-05 | Windows MSVC (`windows-latest` `cl.exe -std:c11 -W4 -WX` / `-std:c++17`) 对前向声明 `SRWLOCK`/`CONDITION_VARIABLE`、`UIA_AutomationIdPropertyId`、`prism_native_slot_tree.c` 与 `--extra-export-pkg` `.exe` 打包的实测兼容性 | D-01、D-05、D-06 | 本机先跑 `WINDOWS_STATIC_OK` 静态校验，M-04 通过 GitHub Actions `windows-latest` 三平台 CI 实测；若 MSVC 报符号修饰或类型签名告警（如 `BOOL` vs `int` / `__stdcall` / `ULONG`），按实测错误精准修正并重跑三平台 CI | 开放（M-04 退休） |

## 5. 验收契约

### 契约 1（对应核心目标 1：混合嵌入底座——唤醒、原生槽位、双平面浮层、关闭拦截与生命周期）

- **性质**：A 类（具体行为、线协议、并发交错、200 轮长稳）+ B 类（全仓 Perceus RC 闭包清零 + 文档/接口边界）。
- **人口的权威来源**：
  - A 类：`R-01..R-04` 规定的全部新增 API、`"PRMS"` v1 与 `ExternalFocusChanged`/`CloseRequested` 线协议字段/畸形边界、双平面提交/拒绝/命中穿透/失焦交错、多线程并发唤醒与注销排空、200 轮动态槽位增删场景。
  - B 类：`src/**/*.mbt` 全部持有闭包或 `@delta.Scoped*` 的 `struct`/`enum`（`check-rc-cleanup.sh`），以及受控公开文档、全量 `src/**/pkg.generated.mbti` 与 `src/`/`scripts/`/`platforms/`/`.github/` 跟踪文件（`check-docs.sh`）。
- **信任基**：MoonBit `1.0` 工具链、`clang`/`cl.exe`、`pthread`/`kernel32` 文档语义、`scripts/check-rc-cleanup.sh`（经 24 项 `--self-test` 正反夹具证明判别力）、`scripts/check-docs.sh`。
- **未知即失败**：`check-rc-cleanup.sh` `unknown > 0` 或线协议未知字段/标签/非零填充均判失败。
- **残余容忍**：`0`（同 Task 价值判断）。
- **资格化方式**：`check-rc-cleanup.sh --self-test`（`19` 负向拒绝 + `5` 正向通过）；新增协议编解码器正反对照（逐字段破坏 magic/version/alignment/padding/NaN/负计数验证拒绝）；唤醒注册表多线程竞争与 `expected_user_data` 失配负向测试；双平面 `reject_overlay_frame` 后重同步负向测试。
- **A 类命令与预期**：
  - `moon test --target native ./src/wire ./src/app ./src/spine_native` 与 `moon test --target js ./src/wire ./src/app`、`moon test --target wasm-gc ./src/wire ./src/app`：全部 0 失败 0 警告。
  - `PRISM_C11=required PRISM_MACOS=required bash scripts/test-native-hosts.sh`：C11 往返全绿（含多线程唤醒、`"PRMS"`、双平面、生命周期、200 轮压测）、macOS 宿主全绿、`WINDOWS_STATIC_OK`。
  - `bash scripts/check-rc-cleanup.sh --self-test && bash scripts/check-rc-cleanup.sh`：`violations=0 unknown=0`。
  - `bash scripts/check-docs.sh`：`DOCS_CHECK_PASS ... root_pub=1 app_leaks=0`。
- **立项真实切片实测（`evidence/d0/baseline-slices.txt`）**：
  - `check-docs.sh`：通过 `154/154` 文件、`77/77` 链接、失败 `0`、未知 `0`（耗时 `<1s`，单文件 `<7ms`）。
  - `check-rc-cleanup.sh`：通过 `25/25` 结构体、`24/24` 自检、失败 `0`、未知 `0`（耗时 `<1s`）。
  - `moon test --target native ./src/wire ./src/a11y`：通过 `32/32` 用例、失败 `0`、未知 `0`（耗时 `2s`，均值 `~62ms/用例`）。
- **探索边界与停止条件**：覆盖 `R-01..R-04` 全部入口、有效/畸形/重入/空表/200 轮动态增删及双平面确认与拒绝交错，全部断言与全仓门禁通过且无未决阻塞项即结束。

### 契约 2（对应核心目标 2：全链路无障碍稳定标识符 `a11y_id`）

- **性质**：A 类（`a11y`/`app`/`wire`/C11/macOS/Windows 全链路 UTF-16 `identifier` 同步）+ B 类（`check-docs.sh` 与 `A11yNodeOptions` 向后兼容）。
- **人口的权威来源**：`src/a11y/`、`src/app/` 全部支持 `a11y_id` 的构建器（`BoxBuilder`、`ButtonBuilder`、`TextBuilder`、`text_editor`）、`"PRMA"` 线协议、`prism_a11y_tree.{h,c}`、`prism_macos_a11y.m`、`prism_windows_a11y.cpp`。
- **信任基**：MoonBit 工具链、macOS AppKit `NSAccessibility`、Windows `UIAutomation`、`scripts/ci.sh`。
- **未知即失败**：`"PRMA"` 解码遇到负 `identifier_u16`、超限长度、截断载荷或非零对齐填充即报错失败。
- **残余容忍**：`0`。
- **资格化方式**：UTF-16 边界正反对照（空串、ASCII、CJK、Emoji 代理对、内嵌 `\0`、动态 `set_identifier` 增量标脏、畸形 `identifier_u16` 拒绝）；macOS 真实 `PrismA11yElement` 查询 `accessibilityIdentifier`；Windows UIA `GetPropertyValue(UIA_AutomationIdPropertyId)` 在 `windows-latest` CI 实测。
- **A 类命令与预期**：
  - `moon test --target native ./src/a11y ./src/wire ./src/app` + `js` / `wasm-gc`：0 失败。
  - `PRISM_C11=required PRISM_MACOS=required bash scripts/test-native-hosts.sh`：C11、macOS `accessibilityIdentifier` 测试与 `WINDOWS_STATIC_OK` 全绿。
  - GitHub Actions `windows-latest`：`test_windows_host.cpp` UIA `UIA_AutomationIdPropertyId` 实测全绿。
- **立项真实切片实测（`evidence/d0/baseline-slices.txt`）**：`moon test --target native ./src/wire ./src/a11y` 通过 `32/32`、失败 `0`、未知 `0`（`2s`）。
- **探索边界与停止条件**：覆盖空/非空/Unicode/动态更新/销毁归零及既有调用零破坏，三平台实测通过即结束。

### 契约 3（对应核心目标 3：外部工程自定义 `#export_name` 转发审计与三平台合入 `main`）

- **性质**：A 类（多文件外部工程打包与 C11/macOS/Windows 端到端调用 `ext_app_ping`/`ext_app_push_bytes`）+ B 类（唯一根归档导出符号全集完备性审计）。
- **人口的权威来源**：`src/spine_native/spine_native.mbt` 与全部 `--extra-export-pkg` 包目录下非测试 `.mbt` 的 `#export_name` 声明全集，对照 `nm -g` / `dumpbin -symbols` 实际导出表。
- **信任基**：MoonBit `1.0` 编译器、`nm`/`dumpbin.exe`、经正反对照验证的 `scripts/gen-external-wrapper.mjs` 与 `scripts/audit-native-symbols.mjs`、GitHub Actions 三平台运行器。
- **未知即失败**：`gen-external-wrapper.mjs` / `audit-native-symbols.mjs` 遇到符号重名、非 `pub` 导出、未知 ABI 类型、非法 `#borrow`/`#owned`、或显式 `--extra-export-pkg` 整包导出数为 `0` 时一律报错退出。
- **残余容忍**：`0`。
- **资格化方式**：正反对照验证解析与审计判别力（正向：多文件包含无导出辅助 `.mbt` + `ext_app_ping` + `ext_app_push_bytes` 端到端调用成功且 `moonbit_init == 1`、`exported == N/N`；负向：与 `prism_*` 重名、包内重名、非 `pub` 函数、未知类型、0 导出包、故意删减导出符号触发审计失败）。
- **A 类与 B 类命令与预期**：
  - `bash scripts/test-external-app.sh`：通过外部多包 + `--extra-export-pkg` 多文件包实跑与负向测试。
  - `bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`bash scripts/check-rc-cleanup.sh`、`bash scripts/verify-clean-clone.sh`：全部零警告全绿。
  - `gh pr checks prism-native-slots-wake-and-a11y-id --watch`：`ubuntu-latest`、`macos-latest`、`windows-latest` 全绿并 `gh pr merge --merge`，验收者在 `origin/main` 干净克隆上复验通过。
- **立项真实切片实测（`evidence/d0/symbol-audit-slice.txt`）**：`audit-native-symbols.mjs` 实测基线 `moonbit_init=1 exported=48/48`、失败 `0`、未知 `0`（冷编 `~10s`，审计 `<1s`，均值 `<21ms/符号`）。
- **探索边界与停止条件**：覆盖多文件包、`--extra-member` 模块依赖补全、正反负向全部 5 类错误、三平台 CI 全绿与 `origin/main` 干净克隆终验通过即结束。

## 6. 圈计划

全局进度量：`remaining_steps(down)`，初值 `5`（对应 5 个可执行竖切步：`M-01.1`、`M-01.2`、`M-02.1`、`M-03.1`、`M-04.1`）。

### M-01（开放）：混合嵌入核心底座（唤醒、原生槽位 `"PRMS"`、双平面浮层接缝与关闭/生命周期协议）

- **可观察结果**：MoonBit 三后端同构层、`"PRMS"`/`HostEvent` 协议、`spine_native` C-ABI 与 `platforms/shared/` 完整支持跨线程安全唤醒、`native_slot` 排版/裁剪/显隐增量同步、可选双平面浮层分离与共享文本池原子退休、`hit_test_overlay` 穿透查询、`ExternalFocusChanged` 失焦、`CloseRequested` 异步拦截与 `prism_window_lifecycle_vtable_t`，全仓既有 C11/macOS/Windows 静态门禁零退化。
- **覆盖要求**：R-01、R-02、R-03、R-04。
- **前置里程碑**：无（首个竖切里程碑）。
- **退休风险**：R-03（及 R-04 的 M-01 范围）。
- **进度量与估算**：`remaining_steps(down)` 从 `5 -> 3`；估算 `2` 圈（必要时 +1 局部返工缓冲）。
- **量反映不了的完成条件**：`check-docs.sh` 零 `app_leaks`、零私有路径；`check-rc-cleanup.sh` `violations=0 unknown=0`；`test-native-hosts.sh` 零 `<windows.h>` 违例；`prism_native_slot_tree.c` 已同步加入全部 5 处脚本 `SHARED_SRCS`。
- **验收命令**：`bash scripts/ci.sh`（覆盖 `check-docs.sh`、`check-rc-cleanup.sh`、三后端全包测试、C11 往返与 200 轮压测、macOS 宿主、Windows 静态检查、`test-external-app.sh`）。
- **初始步划分**：
  - **M-01.1**：在 `src/wire/` 落地 `"PRMS"` v1 编解码器与 `ExternalFocusChanged`/`CloseRequested` 事件；在 `src/app/` 落地 `NativeSlotKind`/`native_slot`（`NativeSlotRegistry` + 世界框/祖先裁剪交集 + `OwnerScope` 清理）、`WindowConfig.split_overlay_plane`、`AppSession` 双平面 `flush_frame_by_plane`/`build_display_list_for_plane`/双阶段 `ack_frame`+`ack_overlay_frame`/`hit_test_overlay`/`on_close_requested`/`request_frame`/生命周期请求、`SessionDiagnostics` 更新，并运行 `update-mbti.sh`、三后端同构单测（含 200 轮槽位动态增删）与 `check-docs.sh` / `check-rc-cleanup.sh`。
  - **M-01.2**：在 `src/spine_native/{spine_abi.h,spine_stub.c,spine_native.mbt}` 与 `platforms/shared/{prism_wire.{h,c},prism_native_slot_tree.{h,c},prism_spine_bridge.{h,c}}` 落地唤醒注册表（`pthread` + Win32 `SRWLOCK` 前向声明）、`"PRMS"` 镜像树与 vtable、双平面 `on_overlay_frame_commit` + `hit_test_overlay` + `ack_overlay_frame`/`reject_overlay_frame`、`lifecycle` vtable、同步更新 5 处构建/测试脚本 `SHARED_SRCS` 及 macOS/Windows 桥接默认兼容初始化，补齐 `test_c11_roundtrip.c` 全套正反/并发唤醒/双平面拒绝/200 轮长稳测试并运行 `bash scripts/ci.sh` 标 `待审`。

### M-02（开放）：全链路无障碍稳定标识符 `a11y_id`

- **可观察结果**：`src/a11y/`、`src/app/`（`BoxBuilder`/`ButtonBuilder`/`TextBuilder`/`text_editor`）、`"PRMA"` 线协议、`prism_a11y_tree.{h,c}`、macOS `-[PrismA11yElement accessibilityIdentifier]` 与 Windows `UIA_AutomationIdPropertyId` 全链路打通 UTF-16 `identifier` 增量同步，既有调用 100% 向后兼容。
- **覆盖要求**：R-05。
- **前置里程碑**：M-01。
- **退休风险**：R-04。
- **进度量与估算**：`remaining_steps(down)` 从 `3 -> 2`；估算 `1` 圈。
- **量反映不了的完成条件**：`A11yNodeOptions::new` 既有调用零破坏；macOS 真窗实测 `accessibilityIdentifier`；Windows UIA `UIA_AutomationIdPropertyId` 实现及 `test_windows_host.cpp` + `test-native-hosts.sh` 静态断言就绪。
- **验收命令**：`bash scripts/ci.sh`。
- **初始步划分**：
  - **M-02.1**：实现 `src/a11y/`、`src/app/` 构建器、`"PRMA"` offset `+60` `identifier_u16`、`platforms/shared/prism_a11y_tree.{h,c}`、`platforms/macos/prism_macos_a11y.m`、`platforms/windows/prism_windows_a11y.cpp` 与全层测试，更新 `.mbti`，运行 `bash scripts/ci.sh` 标 `待审`。

### M-03（开放）：外部工程自定义 `#export_name` 转发与联合符号审计

- **可观察结果**：`gen-external-wrapper.mjs`、`audit-native-symbols.mjs`、`build-macos-app.sh`、`build-windows-app.sh` 与 `test-external-app.sh` 完整支持 `--extra-export-pkg <pkg_import_path>:<pkg_dir>` 多文件包转发、自动模块依赖补全、正反错误拦截及三平台 `ext_app_ping` / `ext_app_push_bytes` 端到端实跑。
- **覆盖要求**：R-06。
- **前置里程碑**：M-02。
- **退休风险**：无新增风险。
- **进度量与估算**：`remaining_steps(down)` 从 `2 -> 1`；估算 `1` 圈。
- **量反映不了的完成条件**：多文件包中含无导出辅助 `.mbt` 可正常通过，显式 `--extra-export-pkg` 整包 0 导出/符号重名/非 `pub`/未知 ABI 类型均严格失败。
- **验收命令**：`bash scripts/test-external-app.sh && bash scripts/ci.sh`。
- **初始步划分**：
  - **M-03.1**：升级 `gen-external-wrapper.mjs`、`audit-native-symbols.mjs`、`build-macos-app.sh`、`build-windows-app.sh`，在 `test-external-app.sh` 增加多文件包自定义 `ext_app_ping` / `ext_app_push_bytes` E2E 与正反对照测试，运行 `bash scripts/test-external-app.sh && bash scripts/ci.sh` 标 `待审`。

### M-04（开放）：全仓干净克隆验证、PR 三平台 CI 全绿与合入 `main`

- **可观察结果**：合并最新 `origin/main`，本地全量门禁与 `verify-clean-clone.sh` 零警告通过，PR 在 GitHub Actions `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台全绿后合入 `main`，验收者在 `origin/main` 干净克隆上复验通过。
- **覆盖要求**：R-07。
- **前置里程碑**：M-03。
- **退休风险**：R-05。
- **进度量与估算**：`remaining_steps(down)` 从 `1 -> 0`；估算 `1` 圈。
- **量反映不了的完成条件**：GitHub Actions 三平台检查全部 `pass` 且 PR 状态为 `MERGED`，四只读上游 `.deps/*` 零污染，干净克隆复验通过。
- **验收命令**：`bash scripts/ci.sh && bash scripts/check-docs.sh && bash scripts/check-rc-cleanup.sh && bash scripts/test-external-app.sh && bash scripts/verify-clean-clone.sh` + `gh pr checks` 三平台全绿 + `origin/main` 干净克隆核验。
- **初始步划分**：
  - **M-04.1**：`git fetch origin && git merge --no-edit origin/main`，运行全部本地门禁与 `verify-clean-clone.sh`，`git push -u origin prism-native-slots-wake-and-a11y-id`，创建 PR、轮询检查注册并 `gh pr checks --watch` 确认三平台全绿（若 `windows-latest` 或 `ubuntu-latest` 报编译/测试问题当场修复重推直至全绿），执行 `gh pr merge prism-native-slots-wake-and-a11y-id --merge` 后标 `待审`。

## 7. 估算与硬预算

- **预计总圈数 `C`**：`6`（5 个业务/合入实现步 + 1 圈局部返工/Windows CI 调优缓冲）。
- **单位成本依据**：
  - 已实测门禁耗时：`check-docs.sh` `<1s`、`check-rc-cleanup.sh` `<1s`、`moon test` 子包切片 `2s`、`spine_native` 冷发布编译 + 符号审计 `~10s`。
  - 工作者/验收者单步墙钟暂无本仓历史实测均值，按假设估算：每步工作者 `~8–15 min`，每圈独立验收（含干净克隆编译与测试）`~4–8 min`，下一次核对点为 `c = 2`（M-01 完成后按实测更新）。
- **硬预算**：付费验证上限 `0 美元`（来自 Task 价值判断，当前已用 `0 美元`）；无强制圈数上限，超过 `C` 不触发停止。
