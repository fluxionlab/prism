```text
status: 已完成
design-round: 1/3
cycle: 4/6
current-milestone: M-03
milestones: 3/3
risks: 3/3
progress: 未达成的编号要求项(down): 8, 5, 4, 3, 0
reentries: 0
next-step: 已完成（M-01..M-03 全部通过并合入 origin/main b111ab9）
```

# 设计文档：window-dpi-and-recovery

## 1. 背景与基线

- **仓库与分支**：隔离 worktree `/Users/draco/Work/fluxionlab/prism/window-dpi-and-recovery`，分支 `window-dpi-and-recovery`，任务基线提交 `60ddbe45e06b26be89a66d52e23412cfca0dff1b`（工作树干净，不含未提交产品改动）。
- **工具链与上游基线**：
  - 本机环境：`macOS arm64`，MoonBit `moon 0.1.20261207 (454d7df 2026-12-07)` / `moonc v1.0.0-rc2+ca74ebe6d`，Node `v26.13.0`，Apple Clang 21，AppKit / CoreText / CoreGraphics / Metal SDK，`gh` 已就绪。
  - 上游只读依赖（`.deps/{delta,layout,locus}`，严格只读）：与 `.github/workflows/ci.yml` 固定验证的 `delta`（`fdbb1a366ce3d6f0c14a609d1eaed7fb3daeab03`）、`layout`（`aa7a0a9256890d2c204b3a7a5b3a4c9bd69b9bea`）、`locus`（`116f929ff7db6be05f254072a23500578aa8f9cd`）完全一致。
- **基线门禁实测**：在任务基线 `60ddbe4` 运行 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` 全 7 步零警告通过（总墙钟 `11.655s`）：`native 28/28`、`js 26/26`、`wasm-gc 26/26`、`moonbit_init == 1`、`C11_ROUNDTRIP_PASS tests=8`、`MACOS_HOST_PASS tests=8`、`WINDOWS_STATIC_OK`、`.deps/*` 零污染（证据：`docs/window-dpi-and-recovery/evidence/d0/baseline_ci.log`）。
- **现状代码缺口证据**：
  1. `src/app/session.mbt`：每个 `AppSession::new` 自建独立 `@delta.Runtime`，无共享运行时与带代数的 `WindowHandle`；`HostEvent::Resize` 未对存活文本节点调用 `LayoutEngine::invalidate_text_measurement`；`collect_text_lifecycle_deltas` 在发射帧前直接推进 `host_known_scene_ids`，无两阶段确认/拒帧机制。
  2. `src/spine_native/spine_stub.c`、`platforms/macos/prism_macos_host.m`（L936-946）、`platforms/windows/prism_windows_host.cpp`（L1370-1380）：仅存单一全局 `g_host_vtable.user_data`，并发多窗口会互相覆盖回调目标。
  3. `platforms/shared/prism_text_pool.h` / `src/app/virtual_host.mbt`：仅有三方计数（`layout_held`、`scene_held`、`in_flight_frames`）且同步结束 `in_flight`，不支持待确认候选帧隔离与异步在途 GPU 提前关窗延迟释放。
  4. `platforms/macos/` 与 `platforms/windows/`：缺少真实 Live Resize / DPI 热切换（`NSWindowDelegate` + `setFrameSize:` + `windowDidChangeBackingProperties:`；Per-Monitor DPI v2 + `WM_SIZING`/`WM_SIZE`/`WM_DPICHANGED`）与 GPU 背板表面丢失 / `DXGI_ERROR_DEVICE_REMOVED` 重建恢复及冷渲染逐像素核对路径。

## 2. 目标与完成定义

| Task 项 | 对应要求摘要 | 确立方式与证据位置 |
|---|---|---|
| 核心目标 1 / 编号要求 1 | 单 UI 线程多窗口代数隔离（`WindowId` + `host_generation`，并发 `1.0x`/`2.0x` 互不干扰，旧代数迟到事件安全丢弃，单窗清零与末窗共享 `@delta.Runtime` `is_clean()`） | 契约 `C-1`（三后端同构测试 + `C-2` C11/macOS + `C-3` Windows 并发多窗口测试） |
| 核心目标 2 / 编号要求 2 | 实时缩放、DPI 热切换（`1.0x → 2.0x → 1.25x`）触发 `invalidate_text_measurement`、`DisplayListConfig::with_pixel_snap(scale)`、相邻 `50.5px` 盒零 `1px` 裂缝、稳态恢复局部微脏区 | 契约 `C-1`（同构几何/对齐测试）+ `C-2`（macOS 离屏像素回读）+ `C-3`（Windows 离屏像素回读） |
| 核心目标 3 / 编号要求 3 | 四方 `ShapedTextId` 独立引用账本、双节点共享分帧删除、同帧 `A → B → A`、只改 `user_tag` 零重测量换绑、拒帧回退恢复、在途 GPU 未完成提前关窗延迟物理释放与最终零泄漏 | 契约 `C-1`（同构全场景测试）+ `C-2`（C11/macOS 延迟 `CFRelease` 与表面丢失冷渲染逐字节比对）+ `C-3`（Windows `DXGI_ERROR_DEVICE_REMOVED` 冷渲染逐字节比对与延迟 `IUnknown::Release`） |
| 编号要求 4 | 单一 `foreign_library` 归档（`moonbit_init == 1`）、按窗口代数路由 C11 vtable、四方 `prism_text_pool_t` 与 `#borrow`/`#owned` 严格配对 | 契约 `C-2`（`PRISM_C11=required bash scripts/ci.sh` + `nm`/`dumpbin`） |
| 编号要求 5 | macOS 多窗口、`NSWindowDelegate` Live Resize / `setFrameSize:` / `windowDidChangeBackingProperties:`、`50.5px` 像素无缝、表面失效冷渲染一致、延迟 `CFRelease` | 契约 `C-2`（`PRISM_MACOS=required bash scripts/ci.sh`） |
| 编号要求 6 | Windows 多窗口、Per-Monitor DPI v2、`WM_SIZING`/`WM_SIZE`/`WM_DPICHANGED`、`50.5px` 像素无缝、`DXGI_ERROR_DEVICE_REMOVED` 重建冷渲染一致、延迟 `IUnknown::Release` | 契约 `C-3`（`windows-latest` `PRISM_WINDOWS=required` + 非 Windows 静态边界检查） |
| 编号要求 7 | 同构包边界、`.mbti` 零漂移、`bash scripts/ci.sh` 三后端零警告、`.deps/*` 零污染 | 契约 `C-1`、`C-2`、`C-3` 全里程碑必跑 |
| 编号要求 8 | 分支合并 `origin/main`、PR 三平台 CI 全绿、`gh pr merge window-dpi-and-recovery --merge` 合入 `main`、`origin/main` 干净克隆复验 | 契约 `C-3`（`M-03` 完成条件与终态验收） |

**完成定义**：全部核心目标契约（`C-1`、`C-2`、`C-3`）通过，全部风险（`R-01..R-03`）已退休，全部里程碑（`M-01..M-03`）标为 `已完成`，未达成的编号要求项归 `0` 且零警告通过全量门禁与三平台 CI。

## 3. 决定登记

### D-01：单 UI 线程共享 `@delta.Runtime` 的多窗口协调器与 64 位代数窗口句柄
- **结论**：在 `src/wire/` 定义 `WindowHandle { window_id : Int32, host_generation : Int32 }`（要求 `window_id >= 1`、`host_generation >= 1`，提供 64 位无符号打包 `to_u64() = ((host_generation.to_uint64() << 32) | window_id.to_uint64())` 与 `from_u64` / `is_valid`）。在 `src/app/` 新增 `DesktopRuntime` 持有唯一共享 `@delta.Runtime` 与 `@delta.QueueScheduler`，管理槽位表与单调递增代数（窗口关闭后即使槽位复用也必升代数）；各窗口独立拥有 `AppSession`（复用共享 `rt`/`scheduler`、独立 `@delta.OwnerScope`、`@layout.LayoutEngine`、`@locus.SceneGraph`、`@locus.PointerRouter`、视口、`scale_factor`、帧序号与独立 `ShapedTextPool`）。保留 `AppSession::new` 兼容既有单窗测试。所有对窗口的调用先校验 `(window_id, host_generation)`，不匹配或已关闭一律返回 `StaleWindowHandle` / `PRISM_ERR_STALE_WINDOW` 并安全丢弃。
- **理由**：满足「同一运行时并发打开两个不同尺寸与不同 `scale_factor` 窗口」与 ABA 防护；经立项实验 1（`exp1_layout_dpi_snap.log`）证实共享 `@delta.Runtime` 下关闭窗口 1 后窗口 1 的布局/场景/指针路由立即 `is_clean()`/`is_strictly_clean()`，且末窗关闭后共享 `rt.diagnostics().is_clean() == true`。
- **证据位置**：`docs/window-dpi-and-recovery/evidence/d0/exp1_layout_dpi_snap.log`。
- **被否替代方案**：每窗独立新建 `@delta.Runtime`（违背 `desktop-architecture-overview.md` §2.1 单 UI 线程单运行时模型及 Q-02「同一运行时并发打开两窗」约束）；仅用 32 位递增 `session_id` 不带 `host_generation`（不满足 Q-02 明文要求的 `WindowId + host_generation` 代数句柄语义）。
- **错了的返工后果**：影响 `src/wire/`、`src/app/`、`src/spine_native/` 与双端宿主全部多窗口句柄签名，会导致跨里程碑接口重写。

### D-02：DPI 热切换显式 `invalidate_text_measurement` 与内置相邻 `50.5px` 无缝对齐根组件
- **结论**：
  1. `AppCore` 维护窗口存活文本布局节点映射 `text_nodes : Map[@layout.LayoutNodeId, Unit]`（创建文本/按钮文本时登记，在所属 `scope.on_cleanup` 中摘除；`SessionDiagnostics` 增加 `tracked_text_nodes` 并在销毁时校验归 `0`）。
  2. 当 `HostEvent::Resize(width~, height~, scale_factor~)` 使 `scale_factor` 发生实质变化时，在 `rt.batch` 中先对 `text_nodes` 全部调用 `layout.invalidate_text_measurement(id)`，更新 `viewport_w`/`viewport_h`/`scale_factor` 并调用 `scene.mark_full_viewport_dirty()`；仅尺寸变化（Live Resize）更新尺寸并调用 `scene.mark_full_viewport_dirty()`；尺寸与 `scale_factor` 均无变化则不置全视口脏。`render_frame_wire` 始终传 `DisplayListConfig::with_pixel_snap(scale)`。
  3. 新增内置业务根 `APP_KIND_DPI_SEAM_TEST = 2`（`dpi_seam_root`）：显式窗口尺寸容器内横向紧邻放置两个 `50.5 × 40.0` 逻辑像素纯色盒（红 `#DC2626` 与蓝 `#2563EB`，`gap = 0`），下方含随 `scale_factor` 与点击数变化的文本标签及可点击按钮（稳态点击/悬停仅局部微脏区重绘）。
- **理由**：立项实验 1（`exp1_layout_dpi_snap.log`）实测证实：`LayoutEngine::compute_incremental(..., scale_factor=new_scale)` 本身**不会**重测已缓存文本（`no_inv_measures=0`），必须显式调用 `invalidate_text_measurement` 才触发重测量（`after_inv_measures=1`）；同时证实 `@layout` + `DisplayListConfig::with_pixel_snap(scale)` 对相邻 `50.5px` 盒在 `1.0x`/`2.0x`/`1.25x`/`1.5x` 下产出精确整数物理像素边界且 `phys_gap == 0`；立项实验 2（`exp2_macos_multiwin_seam.log`）实测证实 CoreGraphics 光栅化在四档缩放比下 `seam_pixels == 0`。
- **证据位置**：`docs/window-dpi-and-recovery/evidence/d0/exp1_layout_dpi_snap.log`、`docs/window-dpi-and-recovery/evidence/d0/exp2_macos_multiwin_seam.log`。
- **被否替代方案**：依赖 `compute_incremental(..., scale_factor=...)` 自动重测文本（已被实验 1 证伪）；每次点击也强行 `mark_full_viewport_dirty()`（违反价值判断「正常交互禁止退化为全视口重绘」）。
- **错了的返工后果**：DPI 切换后文本继续沿用旧 DPI 塑形句柄，或相邻 `50.5px` 盒在 `1.25x` 出现 `1px` 背景透出裂缝，导致 `M-01`/`M-02`/`M-03` 全部返工。

### D-03：集合差分两阶段帧确认/拒帧协议、跨 ABI 生命周期探针与四方独立 `ShapedTextId` 引用账本
- **结论**：
  1. **协调器状态模型**：`AppSession` 维护 `scene_active_ids`（实时映射 `@locus.SceneGraph` 持有集）、`host_confirmed_ids`（仅在宿主显式确认 `ack_frame(frame_seq)` 后推进）及 `pending_commit : Option[PendingCommit]`。生成候选 `FrameCommit` 时以集合差分 `acquired = scene_active_ids \ host_confirmed_ids`、`retired = host_confirmed_ids \ scene_active_ids` 生成增量（同帧 `A → B → A` 自动抵消零扰动，双节点共享由 `@locus` 计数直至末节点移除才离开 `scene_active_ids`），**绝不提前更新 `host_confirmed_ids`**。
  2. **单一无歧义两阶段确认与拒帧/表面丢失恢复规则**：
     - **`AppSession` 核心唯一规则**：严禁任何隐式推进 `host_confirmed_ids`。宿主显式调用 `ack_frame(frame_seq)` 且 `pending_commit` 序号匹配时，才将 `host_confirmed_ids` 推进至候选快照并清空 `pending_commit`（非法或过旧 `frame_seq` 报错拒绝且不改基线）。一旦宿主调用 `reject_frame(frame_seq)`、触发 `on_surface_lost()`，或在上一候选帧未显式 `ack_frame` 确认前直接请求下一帧，协调器均保持 `host_confirmed_ids` 停留在上一次已确认基准（绝不推进），丢弃未确认的 `pending_commit` 并立即调用 `scene.mark_full_viewport_dirty()`，下一帧按最新 `scene_active_ids` 对 `host_confirmed_ids` 重算完整差分与全视口重同步候选帧。
     - **Q-01 兼容层唯一规则**：仅既有 Q-01 单步同步接口（`VirtualHost::send_event` 与旧 `prism_spine_render_frame`/`prism_spine_dispatch_event_wire` 兼容包装）在宿主成功完成应用后，**显式调用**一次 `ack_frame(frame_seq)` 推进确认基线；新多窗口接口（`DesktopRuntime`、`MultiWindowVirtualHost`、`prism_window_*`）一律由宿主在成功光栅化并提交后显式调用 `ack_frame(frame_seq)`，失败/拒帧时显式调用 `reject_frame(frame_seq)`。
  3. **四方独立字形池（`ShapedTextPool` 与 `prism_text_pool_t`）**：每个活 ID 独立记账 `layout_held`（0/1）、`scene_held`（0/1，仅在候选确认时更新）、`candidate_held`（待确认候选帧计数）与 `gpu_in_flight`（在途 GPU 绘制提交计数，由 `begin_gpu_flight` / `end_gpu_flight` 配对驱动）。物理销毁回调（`CFRelease` / `IUnknown::Release`）**仅且仅当四者全为 `0`** 时触发一次。
  4. **跨 ABI 统一生命周期探针根（`APP_KIND_LIFECYCLE_PROBE = 3`）**：在 `src/app/roots.mbt` 新增内置业务根 `lifecycle_probe_root`（`root_by_kind(3)`），与 `HostEvent::ProbeStep(step)`（见 `D-04`）配合，使 `VirtualHost`、C11 往返、macOS 宿主与 Windows 宿主共用完全一致的确定性路径覆盖核心目标 3 全部 6 类场景：
     - `step = 1`（双节点共享挂载）：两个场景节点（`node_a`、`node_b`）绑定同一正 31 位 `ShapedTextId`（`S1`），并挂载可点击计数按钮；
     - `step = 2`（双节点共享分帧首删）：移除 `node_a` 保留 `node_b` → `S1` 仍在 `scene_active_ids` 中（`scene_retired_ids` 不含 `S1`，原生池与字形对象保持存活）；
     - `step = 3`（双节点共享分帧末删）：移除 `node_b` → `@locus` 排空 `S1` 并随候选帧 `scene_retired_ids` 退役，确认且 GPU 完成后物理回收；
     - `step = 4`（同帧 `A → B → A` 换回）：单帧内先将活文本节点从 `A` 切至 `B` 再切回 `A` 后排空 → `@locus` 撤销 `A` 的退役登记，`A` 持续存活零提前释放；
     - `step = 5`（只改 `user_tag` 零重测量换绑）：调用 `layout.set_user_tag(text_layout_node, target_scene_node.to_u64())` 将已测文本换绑至目标场景节点并卸除旧场景节点引用 → 下一帧 `text_measure_calls == 0`、`layout_upserts >= 1` 且同一 `ShapedTextId` 无损延续。
- **理由**：集合差分模型 + 严格显式 `ack` 从数学上消除拒帧/乱序后的增量漂移、双重释放与悬垂字形句柄；内置 `APP_KIND_LIFECYCLE_PROBE = 3` + `ProbeStep` 使同构、C11、macOS 与 Windows 宿主无需重复造私有探针即可端到端回放全部 6 类故障/生命周期场景。
- **证据位置**：`src/app/session.mbt`（L285-310、L531-591）、`platforms/shared/prism_text_pool.c`（L78-92）、`docs/window-dpi-and-recovery/evidence/d0/exp1_layout_dpi_snap.log`（`rebind patches=1 measures=0`）、`src/upstream_contract_test.mbt`（共享文本与 `A-B-A` 回归）。
- **被否替代方案**：在发射 `FrameCommit` 时立即或隐式推进 `host_confirmed_ids`（违背「未经宿主确认不得推进基线」核心不变量）；仅在同构测试覆盖共享字形/`A → B → A`/`user_tag` 换绑而不向原生宿主暴露探针根（无法满足核心目标 3 在 C11/macOS/Windows 的实测要求）。
- **错了的返工后果**：导致跨 MoonBit、C11、macOS、Windows 四层的字形池状态机、线协议与宿主测试套件重做。

### D-04：单一归档多窗口代数 C-ABI 符号族、新增 `EVENT_TAG_*` 单一权威契约与按窗口分发路由表
- **结论**：
  1. **单一权威 `EVENT_TAG_*` 线协议扩展**（`src/wire/types.mbt`、`src/wire/codec.mbt` 与 `platforms/shared/prism_wire.{h,c}` 逐字段一致，维持固定 56 字节小端序、8 字节对齐与非零填充拒绝）：
     - 保留 Q-01 `EVENT_TAG_POINTER_MOVE (1) .. EVENT_TAG_IDLE_TICK (9)` 不变；
     - 新增 `EVENT_TAG_SURFACE_LOST = 10`（`HostEvent::SurfaceLost`：全部载荷槽位与填充位必须为 `0`）；
     - 新增 `EVENT_TAG_PROBE_STEP = 11`（`HostEvent::ProbeStep(step~ : Int32)`：`pointer_id` 槽位存 `step`，合法值域 `1..5`，其余载荷槽位与填充位必须为 `0`，越界 `step` 返回 `InvalidValue` / `PRISM_ERR_INVALID_VALUE`）。
  2. **单一底层表面丢失状态转换**：`AppSession::on_surface_lost()` 为唯一状态转换函数（保持 `host_confirmed_ids` 不变、清空 `pending_commit`、调用 `scene.mark_full_viewport_dirty()`）。`prism_window_surface_lost(window_handle)` 直接调用 `on_surface_lost()` 并返回 `PRISM_OK`（不立即发射帧，供宿主在重建 GPU 背板后调用 `prism_window_render_frame(window_handle)` 拉取全视口恢复帧）；经 `dispatch_event_wire` 派发 `HostEvent::SurfaceLost` 则调用同一 `on_surface_lost()` 后立即渲染并返回全视口恢复帧。
  3. **单一归档多窗口代数导出族与路由表**：在 `src/spine_native/` 维持单一 `foreign_library` 归档（`moonbit_init == 1`，零 OS 头文件），新增基于 `UInt64` 打包 `WindowHandle` 的平面 C 导出族（`prism_window_create`（支持 `app_kind 0..3`）、`prism_window_create_utf16_probe`、`prism_window_render_frame`、`prism_window_dispatch_event_wire`、`prism_window_ack_frame`、`prism_window_reject_frame`、`prism_window_surface_lost`、`prism_window_destroy`、`prism_window_query_diagnostics`、`prism_window_query_last_stats`、`prism_window_active_count`、`prism_runtime_is_clean`），保留 Q-01 `prism_spine_*` 兼容包装（其内显式调用 `ack_frame` 维持既有单步测试）。在 `platforms/shared/prism_spine_bridge.{h,c}` 实现单全局分派器注册至 `spine_stub.c`，内部按 `uint64_t window_handle` 查多窗口路由表精准分发 `measure_text` / `release_layout_text` / `on_frame_commit` 至各窗口独立上下文，未注册或旧代数句柄安全丢弃并计数。
- **理由**：彻底消除 Q-01 单全局 `g_host_vtable.user_data` 并发覆盖缺陷，以单一权威线协议和共享状态转换函数贯通同构、C11、macOS 与 Windows 全部多窗口与 6 类恢复/生命周期测试。
- **证据位置**：`src/wire/types.mbt`、`src/spine_native/spine_stub.c`（L9-39）、`platforms/macos/prism_macos_host.m`（L936-946）、`platforms/windows/prism_windows_host.cpp`（L1370-1380）。
- **被否替代方案**：每次调用前临时 `set_host_vtable` 切换全局指针（在重入或跨窗口事件回调中极易串窗）；`SurfaceLost` 事件与 `prism_window_surface_lost` 各自实现独立恢复逻辑（易产生多副本漂移）。
- **错了的返工后果**：并发多窗口原生宿主无法工作或线协议不统一，导致 `M-01`/`M-02`/`M-03` 跨里程碑返工。

### D-05：macOS 原生多窗口、`NSWindowDelegate` 同步缩放/DPI 与表面丢失重建
- **结论**：在 `platforms/macos/prism_macos_host.{h,m}` 中每窗通过 `D-04` 多窗口路由表独立注册，挂接 `PrismWindowDelegate`（实现 `windowWillStartLiveResize:`、`windowDidResize:`、`windowDidEndLiveResize:`、`windowDidChangeBackingProperties:`）与 `PrismHostView::setFrameSize:`，在尺寸或 `backingScaleFactor` 变更时当场同步重建匹配 `ceil(logical_w * scale) × ceil(logical_h * scale)` 的持久背板（`MTLTexture` + `CGBitmapContext`）并同步完成一次 `Resize` 渲染（消黑边）。提供表面丢失注入钩子（释放当前 `MTLTexture`/`CGBitmapContext` 触发拒帧 + `surface_lost` + 重建背板 + 全视口重绘）与异步 GPU 在途句柄测试钩子（延后 `end_gpu_flight` 至关窗之后验证延迟 `CFRelease` 归零）。
- **理由**：立项实验 2（`exp2_macos_multiwin_seam.log`）已在本机无头 AppKit 证实并发双 `NSWindow`（`releasedWhenClosed=NO`）、`setContentSize:`/`setFrame:display:` 同步触发 `PrismWindowDelegate` 与 `NSView::setFrameSize:`，以及 CoreGraphics 渲染 `50.5px` 相邻盒四档缩放 `seam_pixels == 0`。
- **证据位置**：`docs/window-dpi-and-recovery/evidence/d0/exp2_macos_multiwin_seam.log`。
- **被否替代方案**：仅在异步定时器回调中延迟重建背板（Live Resize 会产生黑边且无法在无头测试中同步验证无黑边帧）。
- **错了的返工后果**：macOS Live Resize、DPI 切换或表面丢失测试失败，需要重改 `platforms/macos/` 窗口回调生命周期。

### D-06：Windows 原生多窗口、Per-Monitor DPI v2、`WM_SIZE`/`WM_DPICHANGED` 与 `DXGI_ERROR_DEVICE_REMOVED` 重建
- **结论**：
  1. `platforms/windows/prism_windows_host.{h,cpp}` 接入 `D-04` 多窗口路由表，每窗独立 `HWND`、D2D/D3D11（自动 HW→WARP→WIC）持久背板、DirectWrite 文本引擎与四方字形池；初始化时调用 `SetProcessDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2)`（容忍已设置返回 `ERROR_ACCESS_DENIED`）。
  2. `prism_win_wndproc` 处理 `WM_ENTERSIZEMOVE` / `WM_EXITSIZEMOVE` / `WM_SIZING` / `WM_SIZE`（当场同步重建背板并渲染一帧无黑边）及 `WM_DPICHANGED`（解析 `HIWORD(wparam)` 为 `new_scale = dpi / 96.0`，若 `lparam` 含系统建议 `LPRECT` 则按建议矩形调用 `SetWindowPos` 更新窗口，重建匹配新物理尺寸的持久背板并同步渲染一帧）。
  3. Direct2D 增量光栅化延续 `N-03`（单次 `CreateGeometryGroup` 并集裁剪 + `FillGeometry` 清除，严禁调用 `Clear()`），并在绘制像素对齐的轴对齐实心矩形时使用 `D2D1_ANTIALIAS_MODE_ALIASED` 消除 `1.25x`/`1.5x` 亚像素缝隙。
  4. 实现 `DXGI_ERROR_DEVICE_REMOVED` 模拟与真实恢复路径：检测到 `DXGI_ERROR_DEVICE_REMOVED` / `D2DERR_RECREATE_TARGET`（含注入路径）时拒收候选帧、有序释放全部 D2D/D3D11 COM 接口、重建设备与持久背板并触发全视口恢复帧，通过像素回读验证与全新冷渲染窗口逐字节一致。
  5. 编译沿用 Q-01 在 `windows-latest` 实测通过的 MSVC 标志 `-std:c11 $CRT_FLAG -W4 -WX -fp:precise` 与 `-std:c++17 -EHsc $CRT_FLAG -W4 -WX -DUNICODE -D_UNICODE -fp:precise`（加 `MSYS_NO_PATHCONV=1`），并在 `scripts/test-native-hosts.sh` 非 Windows 侧扩充对 `WM_DPICHANGED`、`DXGI_ERROR_DEVICE_REMOVED`、`DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2` 等关键符号的静态边界检查。
- **理由**：完全匹配 Win32 Per-Monitor DPI v2 规范、D2D 设备丢失恢复语义及 Q-01 已验证的 `windows-latest` MSVC+WARP 工具链事实。
- **证据位置**：`docs/desktop-window-spine/retro.md`（Q-01 `M-03.1` 实测经验）、`scripts/test-native-hosts.sh`（L331-480）。
- **被否替代方案**：仅调用 `prism_windows_host_dispatch_event(Resize)` 而不接入真实 `WndProc` `WM_SIZE`/`WM_DPICHANGED`（不满足 Q-02 明文要求的 Win32 消息路径）；在增量绘制使用 `Clear()` 或默认抗锯齿导致 `1.25x` 接缝混色。
- **错了的返工后果**：在 `windows-latest` CI 触发像素裂缝、COM 泄漏或编译失败，增加远端 CI 排障往返。

## 4. 风险清单

| 编号 | 状态 | 不确定的量 | 依赖它的决定 | 消除方式与分支 |
|---|---|---|---|---|
| `R-01` | **已退休** | `@layout` 在 `scale_factor` 变化时是否自动重测文本；`DisplayListConfig::with_pixel_snap(scale)` 对相邻 `50.5px` 盒在 `1.0x`/`2.0x`/`1.25x`/`1.5x` 下的物理缝隙；`set_user_tag` 是否零重测量；共享 `@delta.Runtime` 双窗先后关闭时的 `is_clean()` 语义 | `D-01`、`D-02` | 立项期实验 1（`docs/window-dpi-and-recovery/evidence/d0/exp1_layout_dpi_snap.log`）在真实上游源码路径运行通过，证实需显式调用 `invalidate_text_measurement`，且 `phys_gap == 0`、`rebind measures == 0`、双窗先后清零成立。 |
| `R-02` | **已退休** | macOS 无头 AppKit 并发双 `NSWindow`（`releasedWhenClosed=NO`）+ `NSWindowDelegate` + `NSView::setFrameSize:` 同步缩放事件独立性，以及 CoreGraphics 渲染像素对齐相邻 `50.5px` 盒在 `1.0x`/`2.0x`/`1.25x`/`1.5x` 下的零缝隙特性 | `D-05` | 立项期实验 2（`docs/window-dpi-and-recovery/evidence/d0/exp2_macos_multiwin_seam.log`）在真实本机 macOS 编链运行通过，证实 `w1`/`w2` 独立缩放关窗无崩溃且四档缩放 `seam_pixels == 0`。 |
| `R-03` | **已退休** | `windows-latest` CI（无独显 WARP + MSVC `cl.exe`）下并发多 `HWND`、`WM_DPICHANGED`/`WM_SIZE` 实测消息行为、Direct2D `1.25x`/`2.0x` 相邻 `50.5px` 盒逐像素零裂缝、`DXGI_ERROR_DEVICE_REMOVED` 重建冷渲染逐字节一致及延迟 COM `Release()` 归零 | `D-06` | 已于 `M-03`（`cycle 4`）经 GitHub Actions `windows-latest`（`PRISM_WINDOWS=required`）在 PR `#1`（Run `49509584707`）与 `origin/main` `b111ab9`（Run `49509993059`）双轮实测零警告通过：COFF `moonbit_init == 1`、`C11_ROUNDTRIP_PASS tests=15`、`WINDOWS_HOST_PASS tests=16 bytes_rc=101/101 active_windows=0 runtime_clean=1`（`D3D11_HW` 与 `D3D11_WARP` 均 `seams=[1x:0,2x:0,1.25x:0]`、`787500` 字节 `memcmp == 0`、`dw_live == 0`、`dw_nonzero_final_release_count == 0`），风险退休。 |

## 5. 验收契约

本任务准入分类为 **A 类**，残余容忍一律为 **`0`**。三条核心目标分别对应契约 `C-1`、`C-2`、`C-3`，每条契约均在真实代码切片上实测运行过一次（见基线与立项实验日志）。

### C-1：同构核心契约（对应核心目标 1、2、3 同构部分与编号要求 1、2、3、7）
- **适用条件与结束依据**：每次 `src/wire/` 或 `src/app/` 改动后在干净克隆执行全部命令；全绿且零警告、零 `.mbti` 漂移、零 `.deps/*` 污染即闭合。
- **人口权威来源**：`src/` 下全部同构包（`./src`、`./src/wire`、`./src/app`）及其全部黑盒/白盒测试与 `README.mbt.md`。
- **信任基**：MoonBit 1.0 编译器/测试运行器（`native`/`js`/`wasm-gc`）、仓库既有门禁 `scripts/ci.sh` 与只读上游 `@delta`/`@layout`/`@locus`。
- **未知即失败**：任一测试失败、编译警告、`.mbti` 漂移或上游工作树污染均以非零退出码失败。
- **残余容忍**：`0`（与 Task 价值判断一致）。
- **资格化方式**：每项新增能力提供先红后绿或正向/负向成对断言（例如旧代数句柄注入必须返回错码且不改状态；DPI 改变必须 `text_measure_calls > 0` 而稳态点击/视觉更新必须保持局部微脏区/`0` 重测量；拒帧后不推进确认基线；在途 GPU 未结束提前关窗 `active_count > 0`、结束后 `== 0`）。
- **命令清单与预期**：
  - `bash scripts/ci.sh`（同构 0–6 步：`moon fmt --check`、`moon info` 零漂移、`moon check --deny-warn` 三后端、`moon test` 三后端全部通过且包含 `Q-02` 全量新增用例）。
- **真实切片首次运行**：基线 `60ddbe4` 上 `scripts/ci.sh` 同构部分（`26` 项同构测试 × 3 后端）全部通过（`0` 失败、`0` 未知），含 `exp1` 实测（`9/9` 通过），总计耗时约 `2.5s`（证据：`docs/window-dpi-and-recovery/evidence/d0/baseline_ci.log`、`exp1_layout_dpi_snap.log`）。

### C-2：单归档 C11 桥接与 macOS 真实离屏宿主契约（对应核心目标 1、2、3 的 C11/macOS 实测与编号要求 4、5、7）
- **适用条件与结束依据**：在干净克隆上执行单归档符号检查、`-std=c11 -Wall -Wextra -Werror` C11 往返测试、`clang -fobjc-arc -Wall -Wextra -Werror` macOS 离屏宿主像素回读与资源归零测试，全绿且非零测试数即闭合。
- **人口权威来源**：`src/spine_native/` 归档、`platforms/shared/` 全部 C11 源码/往返用例、`platforms/macos/` 全部 Objective-C 宿主与像素回读用例、`scripts/test-native-hosts.sh`。
- **信任基**：Apple Clang 21、macOS AppKit / CoreText / CoreGraphics / Metal SDK、`nm`、`scripts/check-native-hosts.sh`、`scripts/test-native-host-gate.sh`。
- **未知即失败**：缺工具、缺产物、归档 `moonbit_init != 1`、未输出 `C11_ROUNDTRIP_PASS` / `MACOS_HOST_PASS`、任一像素/泄漏/RC 不平衡断言失败均非零退出。
- **残余容忍**：`0`（与 Task 价值判断一致）。
- **资格化方式**：正负双测（旧代数句柄拒收、截断/越界/非法 `ProbeStep` 帧拒收且 `bytes_rc` 平衡、`PRISM_WINDOWS=required` 在 macOS 上必须返回非零；C11 与 macOS 均通过核心目标 3 全部 6 类场景：双节点共享分帧删除、同帧 `A → B → A` 换回、只改 `user_tag` 零重测量换绑、宿主拒收候选帧后继续点击并自动全视口重同步、macOS 表面丢失重建与冷渲染逐字节 `memcmp == 0`、在途 GPU 未完成提前关窗 `ct_live > 0` 且完成后 `ct_live == 0`；相邻 `50.5px` 盒在 `1.0x → 2.0x → 1.25x` 接缝 `seam_pixels == 0`）。
- **命令清单与预期**：
  - `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh`（退出码 `0`，输出 `moonbit_init == 1`、`C11_ROUNDTRIP_PASS`、`MACOS_HOST_PASS`、`WINDOWS_STATIC_OK`）。
- **真实切片首次运行**：基线 `60ddbe4` 实测 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` 全部通过（C11 `8/8`、macOS `8/8`、`0` 失败、`0` 未知，单次全量运行单位成本 `11.655s`；证据：`docs/window-dpi-and-recovery/evidence/d0/baseline_ci.log`、`exp2_macos_multiwin_seam.log`）。

### C-3：Windows 真实离屏宿主与三平台 PR+CI 合入 `main` 契约（对应核心目标 1、2、3 的 Windows 实测与编号要求 6、7、8）
- **适用条件与结束依据**：在隔离分支完成 `platforms/windows/` 与非 Windows 静态检查后，合并 `origin/main` 推送并发起/转正 PR，确认 GitHub Actions `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台作业全部绿色通过，合入 `main` 后由验收者在 `origin/main` 干净克隆复验本机全量门禁与三平台 CI 日志。
- **人口权威来源**：`platforms/windows/` 全部 C++17 源码与测试、`.github/workflows/ci.yml` 定义的三平台 CI 矩阵（`ubuntu-latest`、`macos-latest`、`windows-latest`）及 `origin/main` 合并后代码树。
- **信任基**：GitHub Actions 托管三平台运行器、Windows MSVC `cl.exe`/`dumpbin.exe`、Win32/DirectWrite/Direct2D/D3D11(HW/WARP) 运行时、`gh` CLI。
- **未知即失败**：任一平台作业失败/取消/跳过、COFF `moonbit_init != 1`、未输出 `WINDOWS_HOST_PASS`、任一冷渲染像素差或 COM `dw_live != 0`、或未合入 `origin/main` 均判失败。
- **残余容忍**：`0`（与 Task 价值判断一致）。
- **资格化方式**：`windows-latest` 上真实以 MSVC 链接 `spine_native.lib` 执行多窗口、Live Resize、`WM_DPICHANGED` `1.0x→2.0x→1.25x` 相邻 `50.5px` 盒零裂缝，并完整通过核心目标 3 全部 6 类场景（双节点共享分帧删除、同帧 `A → B → A` 换回、只改 `user_tag` 零重测量换绑、拒帧后继续点击并自动全视口重同步、`DXGI_ERROR_DEVICE_REMOVED` 重建冷渲染逐字节 `memcmp == 0`、在途 GPU 提前关窗延迟 `IUnknown::Release` 归零 `dw_live == 0`），配合非 Windows 侧静态符号门禁（负向测试 `PRISM_WINDOWS=required` 在 macOS 必须退出非零）。
- **命令清单与预期**：
  - 本机：`PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh`（含 `WINDOWS_STATIC_OK`）；
  - 远端：`gh pr checks window-dpi-and-recovery --watch` 三平台全绿 → `gh pr merge window-dpi-and-recovery --merge` → `origin/main` 干净克隆复验。
- **真实切片首次运行**：继承 Q-01 实测切片（Run `49353862043`：`ubuntu-latest`、`macos-latest`、`windows-latest` 三平台全绿，单轮三平台 CI 排队+执行中位耗时约 `6–10m`；本任务新增 Windows 能力列为 `R-03` 于 `M-03` 实测退休）。

## 6. 圈计划

| 里程碑 | 状态 | 覆盖编号要求 | 前置 | 退休风险 | 验收命令 | 进度量与预计结束圈 | 初始步划分 |
|---|---|---|---|---|---|---|---|
| `M-01` | `已完成` | 1、2、3、7（同构） | 无 | — | `bash scripts/ci.sh`（同构三后端 + 既有原生不退化） | `未达成的编号要求项(down): 8 → 5`；预计 1–2 圈（第 1–2 圈） | `M-01.1`：实现 `WindowHandle`、`DesktopRuntime`、新增 `EVENT_TAG_SURFACE_LOST (10)`/`EVENT_TAG_PROBE_STEP (11)`、DPI `invalidate_text_measurement`、`dpi_seam_root (2)`、`lifecycle_probe_root (3)`、四方 `ShapedTextPool`、严格显式 `ack` 集合差分两阶段确认/拒帧/表面丢失恢复及完整三后端测试 |
| `M-02` | `已完成` | 4、5、7（C11+macOS） | `M-01` | — | `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` | `未达成的编号要求项(down): 5 → 3`；预计 2 圈（第 3–4 圈） | `M-02.1`：`src/spine_native/` 多窗口代数符号族 + `platforms/shared/` 同步 `EVENT_TAG_{SURFACE_LOST,PROBE_STEP}`、按窗口路由与四方 `prism_text_pool_t` + C11 全量往返测试（覆盖多窗口、旧代数拒收与核心目标 3 全部 6 类场景）；`M-02.2`：`platforms/macos/` 多 `NSWindow` + Live Resize / DPI 热切换 + `50.5px` 无缝 + 核心目标 3 全部 6 类场景（含共享分帧删除/`A→B→A`/`user_tag` 零重测量/拒帧后点击重同步/表面丢失冷渲染逐字节一致/延迟 `CFRelease`）（推送分支并可选开草稿 PR） |
| `M-03` | `已完成` | 6、7（全量）、8 | `M-02` | `R-03` | 本机 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` + `gh pr checks window-dpi-and-recovery --watch` 三平台全绿 + `gh pr merge window-dpi-and-recovery --merge` + `origin/main` 干净克隆复验 | `未达成的编号要求项(down): 3 → 0`；预计 1–2 圈（第 5–6 圈） | `M-03.1`：`platforms/windows/` 多 `HWND` + Per-Monitor DPI v2 / `WM_SIZE` / `WM_DPICHANGED` + `50.5px` 无缝 + 核心目标 3 全部 6 类场景（含共享分帧删除/`A→B→A`/`user_tag` 零重测量/拒帧后点击重同步/`DXGI_ERROR_DEVICE_REMOVED` 重建冷渲染逐字节一致/延迟 `IUnknown::Release`）+ 更新 `scripts/test-native-hosts.sh` 静态检查 + 合并 `origin/main` 跑通 PR 三平台全绿并合入 `main` |

**量反映不了的完成条件（每里程碑由验收者逐条核对）**：
- `M-01`：① 共享 `@delta.Runtime` 双窗并发交互零串扰且旧代数句柄拒收；② DPI 切换实测触发 `invalidate_text_measurement` 且 `1.0x`/`2.0x`/`1.25x`/`1.5x` 相邻 `50.5px` 盒物理接缝 `0`；③ 稳态恢复局部微脏区；④ 严格显式 `ack` 不隐式推进基线，并通过 `lifecycle_probe_root`（`ProbeStep 1..5`）与拒帧/表面丢失/异步 GPU 完整通过核心目标 3 全部 6 类场景。
- `M-02`：① 单一归档 `moonbit_init == 1` 且无 OS 头文件；② `moonbit_make_bytes_raw`/`moonbit_decref` 全分支配对；③ C11 往返与 macOS 真实宿主均覆盖多窗口隔离、旧代数拒收及核心目标 3 全部 6 类场景（双节点共享分帧删除、同帧 `A → B → A`、`set_user_tag` 零重测量换绑、拒帧后继续点击自动全量重同步、macOS 表面失效重建与冷渲染 `memcmp == 0`、在途 GPU 提前关窗延迟 `CFRelease` 最终 `ct_live == 0`），且 macOS `Live Resize` / `windowDidChangeBackingProperties:` `1.0x→2.0x→1.25x` 相邻 `50.5px` 盒离屏像素 `seam_pixels == 0`、稳态恢复局部微脏区。
- `M-03`：① `windows-latest` MSVC 实测 COFF `moonbit_init == 1`、多 `HWND`、Per-Monitor DPI v2、`WM_SIZE`/`WM_DPICHANGED`、`50.5px` 像素 `seam_pixels == 0`、稳态恢复局部微脏区，并完整通过核心目标 3 全部 6 类场景（双节点共享分帧删除、同帧 `A → B → A`、`set_user_tag` 零重测量换绑、拒帧后继续点击自动全量重同步、`DXGI_ERROR_DEVICE_REMOVED` 重建与冷渲染 `memcmp == 0`、延迟 `IUnknown::Release` 归零 `dw_live == 0`）；② 三平台 CI 全绿并通过 `gh pr merge window-dpi-and-recovery --merge` 合入 `main`；③ `origin/main` 干净克隆复验全绿且 `.deps/*` 零污染。

## 7. 估算与硬预算

- **单位成本依据（引用同仓库 Q-01 `docs/desktop-window-spine/retro.md` 终态实测值）**：
  - 纯本机单步工作者中位墙钟：`~12m`（实测范围 `6m–12m`）；
  - 含远端三平台 CI 闭环步工作者墙钟：`~40–50m`（Q-01 实测 `49m`，含约 `21m` 远端排队与 MSVC 调优；本任务继承 Q-01 已验证的 MSVC 标志，预计首轮即更接近通畅路径）；
  - 每圈独立验收中位墙钟：`~5m`（实测范围 `4m–6m`）；
  - 独立评审墙钟：`~3m`；复评比例：`0/5 = 0.0`。
- **预计总圈数 `C = 6`**：4 个独立实现步（`M-01.1`、`M-02.1`、`M-02.2`、`M-03.1`）+ 2 圈用于应对潜在对抗缺陷或 `windows-latest` 实测调优缓冲。下一次估算核对点：`M-02` 完成时（预计 `cycle 3–4`）。
- **硬预算**：
  - 外部付费验证上限：**`0 美元`**（来源：Task 价值判断与队列共同约定；当前已用量：**`0 美元`**）。
  - 无额外时间或圈数硬限额（`C = 6` 为估算值，到达不触发停止）。
