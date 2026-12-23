# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| B-01 | d0 | blocking | D-03 | 外部点击收起核心机制被源码证伪且锚点/弹窗归属未闭合：(1) D-03 第3条称父窗外点击派发 HostEvent::PointerDown(-1.0, -1.0) 可触发 OverlayLayer/业务收起，但 .deps/locus/src/input/router.mbt:762-774 与 src/widgets/overlay.mbt:925-990 证明 world_pos=(-1.0,-1.0) 在 hit_test 返回 None 时直接返回、不执行 dispatch_bubbling，DismissScrim 与 PassThroughBoxNone 均收不到任何事件；(2) 点击 Layer 1 外部 NSView 时盲目向 MoonBit 派发常规 PointerDown(x,y) 会误击下方控件，且未说明 request_open_child_popup(popup_id) 独立子 NSPanel 如何把外部点击收起事件明确通知回宿主/MoonBit；(3) prism_window_request_open_child_popup_fn (src/spine_native/spine_abi.h:416-424) 仅传弹窗自身矩形，D-03 未定义「锚点矩形」来源与子 NSPanel 内部内容视图边界。后果：核心目标 1 / REQ-02 外部点击收起路径不可达，实现期必推翻 D-03 并引发事件/回调契约返工。同类检查范围：D-03、D-06(sandwich_probe_root)、M-02。 | closed | d1: 修：改用增量固定56B事件 HostEvent::ChildPopupDismissRequested(popup_id) (tag 31) + ViewCtx::on_child_popup_dismiss (@delta.ScopedCallback[Int32])，彻底避开 PointerDown(-1,-1) 被 hit_test 丢弃与 Layer 1 误击问题；D-03 明确子 NSPanel 内置 PrismChildPopupContentView 与可选锚点矩形注册 API；核实 platforms/windows 无 PRISM_EVENT_TAG 穷举 switch；同步更新 D-03、D-06、M-02.1 |
| B-02 | d0 | blocking | D-05 | 跨里程碑 lifecycle 回调单槽归属冲突且 CloseRequested 放行销毁路径缺失：(1) platforms/shared/prism_spine_bridge.c:385-475 中每个 window_handle 仅存唯一一份 prism_window_lifecycle_callbacks_t，重复调用会整表覆盖；M-02(D-03) 要在 prism_macos_host 接入 open/update_child_popup 延迟队列，M-04(D-05) 又要在 prism_macos_app 调用 set_lifecycle_callbacks 接管全部 5 个回调，未定义单一注册权威与 host->app 委托接缝；(2) 现有 prism_macos_host_dispatch_event(_only) (platforms/macos/prism_macos_host.m:5643-5658,5693-5701) 仅在 PRISM_EVENT_TAG_CLOSE 执行 teardown（apply_teardown_staged、a11y/menu 卸载、session_closed=1、跳过 ack_frame），而 CloseRequested 获批后 MoonBit 已立即 destroy_window_wire 并从 g_routes 注销句柄 (test_c11_roundtrip.c:8902-8918)，D-05 未定义放行后的宿主同步收口与防 PRISM_ERR_STALE_WINDOW 路径。后果：M-04 会覆盖或迫使返工重写已完成里程碑 M-02，且 CloseRequested 放行后触发文本/a11y/menu 泄漏与 stale 错误，威胁核心目标 2。同类检查范围：D-03、D-05、M-02、M-04。 | closed | d1: 修：D-03/D-05 确立 prism_macos_host 为唯一 lifecycle 回调注册权威并暴露 prism_macos_host_set_lifecycle_delegate 供 prism_macos_app 挂接 open_window/close_window（零覆盖冲突）；D-05 在 dispatch_event(_only) 为 CloseRequested 放行路径补齐统一收口 macos_finalize_closed_session（跳过 ack/query 杜绝 PRISM_ERR_STALE_WINDOW 并完整卸载 a11y/menu/slots/popups/双平面暂存）；同步更新 D-03、D-05、M-02.1、M-04.1 |
| B-03 | d0 | blocking | D-02 | 双平面启用语义、HEADLESS 像素覆盖判定与焦点拉回规则未定清，威胁既有 77 项测试兼容与 M-01..M-04 接口稳定：(1) 现有 77 项测试与 EXTERNAL_APP_MACOS_PASS 依赖单平面 on_frame_commit 的 read_pixels、box_shadow_draw_calls 与 find_drawn_text_id_ascii (test_macos_host.m:5459-5478, test-external-app.sh:1352)，D-02 未明确 split_overlay_plane 是按需启用还是默认开启及双平面下统计/回读兼容语义；(2) D-02 未明确 HEADLESS 离屏模式下如何验证核心目标 1「Layer 2 浮层打开后像素覆盖其上」（例如透明背板像素回读、NSWindowAbove 兄弟层序与合成验证），亦未明确双平面与 defer_frame_commit/resize/surface_lost/teardown 及共享 text_pool 的协同；(3) prism_macos_host.m:1146-1158,4527-4544 当前未自动调用 makeFirstResponder:baseHostView，D-02 第6条未明确从 prism_interaction_state_t (has_focused_editor/focused_key_utf16_len) 与 Layer 0 点击拉回焦点的触发条件与防 KVO 振荡约束。后果：M-01 为后续所有里程碑基座，接口或兼容边界失真将导致跨里程碑返工或破坏核心目标 1 与既有测试零退化约束。同类检查范围：D-02、D-06、M-01、契约 1。 | closed | d1: 修：D-02 明确 enable_split_overlay_plane 默认 0 保既有 77 项测试与 EXTERNAL_APP_MACOS_PASS 零回归；明确双平面暂存/共享 text_pool/defer_frame_commit/resize/surface_lost/teardown 锁步协同；新增 evidence/d1/headless-composite-probe.log 实证 cacheDisplayInRect 三层真实合成像素覆盖并写入契约 1；明确 Layer 0 mouseDown、interaction_state 内部聚焦切换与 focus_base_view 三条拉回路径及 in_focus_sync 防振荡守卫；同步更新 D-02、契约 1、M-01.1 |
| N-01 | d0 | note | D-01 | 新增 platforms/macos/prism_macos_video.h 与 prism_macos_app.h 须加 #ifdef __cplusplus extern "C" 保护供 M-05 外部 .mm 直接包含；同时 platforms/macos/ 全部新增源码与注释须严格规避 test-native-hosts.sh:276 扫描的 6 个原生控件标识符。 | note | |
| N-02 | d0 | note | D-04 | Metal 路径下须确认 CAMetalLayer.contentsGravity (默认 kCAGravityResizeAspect) 与 drawableSize/着色器投影在非等比槽位上的一致性，并在 M-03 像素断言中实证 '420v' 有限范围与 '420f' 全范围转换结果存在预期色彩差异。 | note | |
| N-03 | d0 | note | D-07 | scripts/build-macos-app.sh 新增 --extra-cflags/--extra-ldflags 须兼顾重复传参与 macOS 默认 bash 3.2 下 set -u 空数组展开安全（沿用 ${ARR[@]+"${ARR[@]}"} 惯例）。 | note | |
| N-04 | d1 | note | D-03 | D-03 文本提及 @delta.ScopedCallback[Int32]，按 .deps/delta/src/core/scoped.mbt:127 实际签名为双类型参数 @delta.ScopedCallback[Int32, Unit]；另 M-01.1 先创建 sandwich_probe_root 供三明治/焦点实证，M-02.1 新增 ViewCtx::on_child_popup_dismiss 后再增量接入该探针（不破坏 M-01 接口）。 | note | |
| N-05 | c2 | note | M-01..M-04 | M-01 连续两圈被对抗审查命中的 3 项缺陷（DEF-01/DEF-02/DEF-03）均属「生命周期未闭合 · platforms/macos」+「B 类 用例不足」，共同特征为跨 API 状态组合（模式开关/错误回滚 × defer_frame_commit/resize/DPI/async_gpu_flight_mode）。本步闭合 DEF-03 时须把双平面开关切换（1->0 与 0->1）× 待提交候选（has_staged_commit / has_staged_overlay_commit 任意组合）一次收口，后续 M-02..M-04 交验前亦须自查「模式切换/销毁/错误回滚 × 延迟队列/异步态」矩阵。 | note | |

---

## d0 首次立项评审结论

- **结论**：`需要修订`（`design-round` 由 `0/3` 推进至 `1/3`，`status` 保持 `立项中`）。
- **四项评审条件核验**：
  1. **无未反驳阻塞问题**：**未满足** — 经源码核实记入 3 项阻塞问题（`B-01` 攻击 `D-03`、`B-02` 攻击 `D-05`、`B-03` 攻击 `D-02`）与 3 项不阻塞注意事项（`N-01`–`N-03`）。
  2. **验收契约与编号要求完备性**：基本满足（核心目标 1–3 各有一份契约，残余容忍均抄录自 Task 为 `0`，B 类全集人口与正反对照齐全），但契约 1 中 `HEADLESS` 下 Layer 2 像素覆盖的判定载体需随 `B-03` 同步明确。
  3. **真实切片运行、单位成本、估算与硬预算**：**满足** — 已核验 `evidence/d0/baseline-ci.log`（`121s`，`native 249/249`、`js 245/245`、`wasm-gc 245/245`、`C11 48`、`MACOS 77`、`exported 56/56`）、`evidence/d0/macos-capability-probe.log`（`6/6`）、Git 基线 `8cadcb83f96ecb4405bdca63dfc71019a5530ed7` 与四只读上游 SHA/`dirty=0`，估算 `C = 7` 依据同仓前置 `Q-01` 实测中位单位成本（工作者 `~16 min/步`、验收者 `~4.5 min/圈`、复评 `0/6`）且与硬预算 `0 美元` 分离。
  4. **风险清单与首里程碑竖切**：**满足** — `R-01` 已在立项期实证退休，`R-02`–`R-04` 均有消除里程碑与分支，`M-01` 为跨 MoonBit → C 桥 → macOS 原生宿主的完整竖切；但 `B-01` 修订后若引入新的外部点击收起机制，须在 `d1` 用源码/最小实验证实其在真实 MoonBit/AppKit 路径上生效。
- **下一步要求**：主 agent 进入「再设计」（先 `snapshot design-d1`），逐项修/驳 `B-01`–`B-03` 并更新账本，修正涉及的 `D-02`/`D-03`/`D-05`/`D-06`/契约 1/`M-01`–`M-04` 边界后再次提请首次立项评审。

---

## d1 首次立项评审结论

- **结论**：`通过`（`status` 由 `立项中` 置为 `实现中`，`next-step` 置为 `M-01.1`，已留存 `snapshot approved-d1`）。
- **`d0` 阻塞项复核（对照 `diff design-d1` 与源码事实）**：
  - `B-01`（攻击 `D-03`）：**闭合成立**。已弃用 `PointerDown(-1.0, -1.0)` 伪路径，改用固定 56B 向后兼容增量事件 `HostEvent::ChildPopupDismissRequested(popup_id)`（tag `31`，源码核实当前最大 tag 为 `30` `PRISM_EVENT_TAG_CLOSE_REQUESTED`，`platforms/windows/` 无穷举 `switch`）与 `ViewCtx::on_child_popup_dismiss`（符合 `scripts/check-docs.sh` 与 `scripts/check-rc-cleanup.sh` 规范），并明确子 `NSPanel` 内置 `PrismChildPopupContentView` 与可选锚点矩形注册 API。
  - `B-02`（攻击 `D-05`）：**闭合成立**。确立 `prism_macos_host_create` 为每窗口调用 `prism_bridge_window_set_lifecycle_callbacks` 的唯一注册权威并暴露 `prism_macos_host_set_lifecycle_delegate` 供 `M-04` `prism_macos_app_t` 挂接 `open_window`/`close_window`（消除跨里程碑覆盖冲突）；明确 `dispatch_event` / `dispatch_event_only` 在 `PRISM_EVENT_TAG_CLOSE_REQUESTED` 放行（源码核实 `prism_bridge_window_is_alive(handle) == 0` 且 `DesktopRuntime::destroy_window_wire` 同步写入 `last_destroyed_diag`）时统一调用 `macos_finalize_closed_session` 收口并跳过 `ack`/`query`，杜绝 `PRISM_ERR_STALE_WINDOW` 与资源泄漏。
  - `B-03`（攻击 `D-02`）：**闭合成立**。明确 `enable_split_overlay_plane` / `enable_native_slots` 默认 `0` 保既有 77 项测试与 `EXTERNAL_APP_MACOS_PASS` 零回归；明确双平面共享 `text_pool`/`image_pool`、锁步 `ack`/`reject` 与 `defer_frame_commit`/`resize`/`surface_lost`/`teardown` 协同；以真实离屏三层合成最小实验 `evidence/d1/headless-composite-probe.log`（`HEADLESS_COMPOSITE overlap=(209,0,5) ext_only=(0,0,211) base_only=(25,194,4)`）落实 `HEADLESS` 像素覆盖判定载体并同步写入契约 1；明确三条焦点拉回路径（含 `prism_interaction_state_t` `has_focused_editor`/`focused_key_utf16_len` 字段核实）与 `in_focus_sync` 防振荡守卫。
- **四项评审条件核验**：
  1. **无未反驳阻塞问题**：**满足** — `B-01`–`B-03` 全部有效闭合，无新增阻塞项（记入 1 条不阻塞工程提示 `N-04`）。
  2. **验收契约与编号要求完备性**：**满足** — 核心目标 1–3 对应契约 1–3，字段齐全、残余容忍均为 `0`、`REQ-01..REQ-06` 全量落入承接里程碑与确立方式。
  3. **真实切片运行、单位成本、估算与硬预算**：**满足** — 基线 `scripts/ci.sh`（`121s`）、`macos-capability-probe.log`（`6/6`）、`headless-composite-probe.log`（`1/1`）均已核验；`C = 7` 依据同仓前置 `Q-01` 实测中位成本，硬预算 `0 美元` 独立列明。
  4. **风险清单与首里程碑竖切**：**满足** — `R-01` 立项退休，`R-02`–`R-04` 各有明确消除里程碑与分支，`M-01` 为跨 MoonBit → C 桥 → macOS 原生宿主完整竖切。
- **下一步**：主 agent 按「派发一步」启动 `M-01.1` 工作者（详见验收记录「下一步要达成的结果」）。

---

## c3 运行期复评结论

- **结论**：`继续`（`cycle` 由 `2/7` 修正估算并推进为 `3/10`，`status` 维持 `实现中`，`next-step` 置为 `M-01.1` 局部收口 `DEF-03`，已留存 `snapshot review-c2` 与 `snapshot approved-c3`）。
- **独立核查事实（对照 `diff approved-d1`、源码与实证日志）**：
  1. **自治设计改动核对**：`diff approved-d1` 仅包含状态头推进字段（`cycle`/`progress`/`next-step`），设计正文零改动，未越过固定约束 6 冻结项。
  2. **偏离与决定核对**：`c = 1` 工作者唯一偏离说明（`capture_composited_sandwich_pixels` 显式 retag `[NSColorSpace sRGBColorSpace]` 防广色域显示器 ICC 偏移）满足跨机器确定性 sRGB 像素判定目的且已在两圈干净克隆实证通过；无其它偏离或未登记决定。
  3. **历次预期核对规律**：`d0`/`d1` 立项预期全命中；`c = 1` 与 `c = 2` 的主功能/门禁类预期（全量 `scripts/ci.sh`、`DEF-01`/`DEF-02` 闭合）全部命中，未命中仅出现在 `M-01` 标为 `已完成` 预期上——原因是跨 API 状态组合（`set_split_overlay_plane` × `resize/DPI`/`defer_frame_commit`）在交验前自查覆盖不足，每圈阻塞缺陷已收敛为单一精准点（`2 -> 1`）。
  4. **源码独立复核 `DEF-03` 及关联状态入口**：亲自核查 `platforms/macos/prism_macos_host.m:4845-5045,6630-6920,8834-8909,9053-9093,9439-9547` 与 `src/app/session.mbt:625-774`：
     - `prism_macos_host_set_split_overlay_plane(host, 0)`（`8890-8907`）仅取消 `host->staged_overlay_commit` 而遗留 `host->staged_commit`，且未向 MoonBit 配对拒绝既有双平面 `pending_commit`（`AppSession::set_split_overlay_plane(false)` 不清除 `pending_commit`），致使随后 `commit_pending_frame` 仅 `ack_frame` 未 `ack_overlay_frame`，宿主 `text_pool.scene_held` 推进而 MoonBit `host_confirmed_ids` 滞留在旧基线，下一帧触发 `PRISM_ERR_POOL_VIOLATION` (`-33`) 且销毁泄漏 3 项（证据：`evidence/cycle-2/acceptor-adv-check.log`）。
     - 同步核查 `set_split_overlay_plane(1)`、`ensure_slot_view`（隐式启用双平面）、`commit_pending_frame`、`reject_pending_frame`、`recover_surface`、`apply_teardown_staged` 与 `destroy`：除 `set_split_overlay_plane` 外其余入口均成对处理双平面候选；但须注意 `has_staged_commit == 1 && has_staged_overlay_commit == 0`（如 overlay 报文解码失败时）及 `0 -> 1` 切换时若仍携带待提交候选亦应纳入统一配对契约（记入 `N-05` 与 `acceptance.md` 不变量）。
- **两个根本问题判断**：
  1. **当前完成条件是否仍能以有界的工作达成？** **是。** `M-01` 全部主功能与 `DEF-01`/`DEF-02` 已在独立干净克隆上实证全绿（`MACOS_HOST_PASS tests=84`、`native 249/249`、`js 245/245`、`wasm-gc 245/245`、`C11 48`、`exported 57/57`、`extra_exports 60/60`、`RC_CLEANUP_PASS violations=0 unknown=0`），当前仅余 `DEF-03` 单点局部状态不对称，修复与回归测试完全有界；`D-01..D-07` 无任何架构假设被证伪。
  2. **继续推进是否仍是达成任务目标的合理投入？** **是。** 本任务 `c = 1..2` 实测投入稳定（大步实现 `26 min`、局部返工 `11 min`、干净克隆验收 `5–8 min`，硬预算已用 `0 美元`）；闭合 `DEF-03` 预计仅需工作者 `5–8 min` + 验收者 `4–5 min` 即可完成 `M-01` 并解锁 `M-02..M-05`。
- **估算与计划修正**：
  - 进度量 `remaining_steps(down)` 仍准确反映 6 个垂直切片步的剩余工作，不换量。
  - 按实测修正总圈数 **`C = 10`**（保留旧值 `C = 7`）：本轮复评结束计为 `c = 3`，剩余 `M-01.1` 收口（`1` 圈）+ `M-02.1`..`M-05.2`（`5` 步各 `1` 圈）+ 后续复杂里程碑局部返工缓冲（`1` 圈）= 剩余 `7` 圈，合计 `3 + 7 = 10` 圈；已在设计文档「7. 估算与硬预算」留档并附实测单位成本。
  - 下一步收口 `DEF-03` 时要求一次覆盖双平面模式切换（`1 -> 0` 及 `0 -> 1`）× 待提交候选（`has_staged_commit` / `has_staged_overlay_commit` 任意组合）的配对不变式与回归测试，避免同源状态组合再次逃逸。
- **下一步**：主 agent 派发工作者局部执行 `M-01.1`（见 `acceptance.md`「下一步要达成的结果」；因 `Worker M-01.1` 已在 `c = 2` 续用 1 次，可按协议续用第 2 次或起新工作者执行同一步 `M-01.1`）。
