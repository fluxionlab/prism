# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| B-01 | d0 | blocking | D-04 | 核心目标 3 要求同构、C11、macOS 与 Windows 宿主全部实测通过 6 类故障/生命周期场景（含双节点共享同一 ShapedTextId 分帧删除、同帧 A→B→A 换回、只改 user_tag 零重测量换绑、拒帧后继续响应点击并自动全量重同步、表面丢失重建冷渲染逐字节一致、在途 GPU 提前关窗延迟释放），Task 价值判断抽样策略亦要求在 VirtualHost/C11/双端原生宿主一致回放比对、编号要求 4 要求 C11 覆盖共享文本。当前 D-02/D-03/D-04 仅定义了 dpi_seam_root，缺少供 C11/macOS/Windows 驱动共享字形分帧删除、同帧 A→B→A 与 user_tag 零重测量换绑的跨 ABI 探针根与线协议事件，且 C-2/C-3/M-02/M-03 完成条件均漏覆上述 3 类场景（M-02/M-03 亦漏覆拒帧后继续点击重同步）。后果：与核心目标 3 及 Task 明文约束直接冲突导致核心目标 3 不可达，且会在 M-02/M-03 迫使重开已完成的 M-01（src/wire/、src/app/）与 M-02.1（src/spine_native/、platforms/shared/）接口。同类检查范围：D-03、D-04、C-2、C-3、M-01、M-02、M-03。 | open | |
| B-02 | d0 | blocking | D-03 | D-03 §2 对未确认候选帧直接渲染下一帧保留「按隐式未确认（不推进旧候选基线并重算差分）或显式 ack 兼容 Q-01 单步调用路径」的二选一歧义，违反设计文档「只保留一个方案」要求；若按隐式推进实现则直接违反 Task 价值判断零容忍核心不变量「未确认不推进基线（无降级分支）」，若 Q-01 兼容包装未显式 ack 则导致既有 Q-01 单步回归测试 scene_held 泄漏。此外 D-03 引用 HostEvent::SurfaceLost 而 D-04 仅列独立 C-ABI 函数 prism_window_surface_lost，未明确 src/wire/types.mbt 与 platforms/shared/prism_wire.{h,c} 的新增 EVENT_TAG_* 清单及二者单一权威关系。后果：与核心不变量冲突并引发 M-01→M-02 跨里程碑线协议返工。同类检查范围：D-03、D-04、M-01、M-02.1。 | open | |
| N-01 | d0 | note | D-01 | 共享 @delta.Runtime 多窗口模式下，关闭窗口 1 而窗口 2 仍存活时 AppSession::diagnostics().delta_clean（查询共享 Runtime）为 false；须区分单窗自身资源即时归零（layout/scene/router/tracked_scene_shaped_texts/tracked_text_nodes/cursors/hooks 全清零）与末窗关闭后共享 DesktopRuntime 的 delta_clean == true，并在 C-ABI 诊断结构中明确区分窗口级与运行时级清零判定。 | note | |
| N-02 | d0 | note | D-04 | Q-01 spine_abi.h 的 prism_host_vtable_t 回调参数为 int32_t session_id，无法承载 64 位 uint64_t window_handle；M-02.1 须提供接收 uint64_t window_handle 的多窗口回调表（或 v2 vtable）注册至 spine_stub.c，并维持 in_host_callback 重入保护——宿主须在 on_frame_commit 回调返回后再调用 prism_window_ack_frame / prism_window_reject_frame，避免触发 ERR_REENTRANCY。 | note | |
| N-03 | d0 | note | D-05 | macOS PrismWindowDelegate::windowDidResize: / PrismHostView::setFrameSize: 与 Windows WM_SIZE / WM_DPICHANGED（调用 SetWindowPos）在程序化 Resize 路径中存在递归重入风险，双端宿主须加 in_programmatic_resize 重入守卫；另 macOS 无头 CI 无法让 WindowServer 原生切换至 1.25x backingScaleFactor，建议通过轻量 NSWindow 子类可覆写 backingScaleFactor 并走真实 windowDidChangeBackingProperties: 代理路径验证 1.0x→2.0x→1.25x。 | note | |

## 立项评审结论（d=0）

- **结论**：**`需要修订`**（`design-round` 推进至 `1/3`，保留 `status: 立项中`）
- **评审条件逐条核验**：
  1. **无未反驳的阻塞问题（不满足）**：共检出 2 项阻塞问题（`B-01`、`B-02`）与 3 项非阻塞注意事项（`N-01..N-03`）：
     - `B-01`（攻击 `D-04`，同类范围 `D-03`/`C-2`/`C-3`/`M-01..M-03`）：缺少跨 `src/wire/` + `src/app/` + `src/spine_native/` 的生命周期探针根/线协议事件，且 `C-2`/`C-3`/`M-02`/`M-03` 漏覆核心目标 3 要求的共享字形分帧删除、同帧 `A → B → A`、`set_user_tag` 零重测量换绑（及 `M-02`/`M-03` 漏覆拒帧后继续点击自动全量重同步），与核心目标 3 可判定验收及 Task 抽样策略冲突，且会引发跨里程碑接口返工。
     - `B-02`（攻击 `D-03`，同类范围 `D-04`/`M-01`/`M-02.1`）：`D-03` §2 对未确认候选帧行为保留「或」二选一歧义，且未明确 `HostEvent::SurfaceLost` 等新增 `EVENT_TAG_*` 在 `src/wire/` 与 `platforms/shared/prism_wire.{h,c}` 中的单一权威契约，存在违背「未确认不推进基线」核心不变量及引发线协议返工的风险。
  2. **核心目标契约与编号要求确立方式（部分满足，受 `B-01` 影响）**：`C-1`、`C-2`、`C-3` 字段完整且残余容忍均为 `0`（与 Task 价值判断一致），编号要求 1..8 均有承重映射，但 `C-2`、`C-3` 资格化/完成条件需随 `B-01` 补齐核心目标 3 全部 6 类场景。
  3. **真实切片运行、单位成本、估算与硬预算（满足）**：
     - 独立复跑基线 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` 全 7 步零警告通过（`native 28/28`、`js 26/26`、`wasm-gc 26/26`、`moonbit_init == 1`、C11 `8/8`、macOS `8/8`、`WINDOWS_STATIC_OK`）；
     - 独立核验基线提交 `60ddbe45e06b26be89a66d52e23412cfca0dff1b`、`.deps/{delta,layout,locus}` 工作树零污染且树哈希与 `.github/workflows/ci.yml` 固定验证基线一致（`delta: 9eacd48a...`、`layout: b65a4da9...`、`locus: 87d98d96...`）；
     - 独立核验 `docs/window-dpi-and-recovery/evidence/d0/exp1_layout_dpi_snap.log`、`exp2_macos_multiwin_seam.log` 及 Q-01 `docs/desktop-window-spine/retro.md` 终态实测单位成本与 Run `49353862043`；估算 `C=6` 与硬预算（付费上限 `0 美元`）清晰分离。
  4. **风险清单与首个里程碑竖切（满足）**：`R-01`、`R-02` 已凭真实源码与本机 AppKit/CoreGraphics 实验退休；`R-03`（`windows-latest` CI 实测）有明确消除方式与降级分支并排入 `M-03`；`M-01` 为覆盖蓝图→`@delta`→`@layout`→`@locus`→`src/wire/`→`VirtualHost` 的端到端同构竖切片。
- **修订后重审要点**：主 agent 须先执行 `snapshot design-d1`（或 `design-d0` 后按流程快照），逐项处理 `B-01`、`B-02` 并用 `ledger set` 记账，确保不引入新歧义且不改动已验证成立的 `D-01`/`D-02`/`D-05`/`D-06`/`R-01`/`R-02` 结论后再次提交独立评审。
