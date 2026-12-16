# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| N-01 | d0 | note | 设计第 4/6 节 | 风险清单(R-01..R-04)与 Task 编号要求(R-01..R-07)共用 R-0n 前缀；虽表格分列已区分，后续验收记录与 retro.md 引用时建议显式标明「要求 R-0n」或「风险 R-0n」以免混淆。 | note | |
| N-02 | d0 | note | D-02 / D-03 | 实现注意：① WindowConfig 含 #derive(Eq, Debug)，新增 min/max 逻辑尺寸必须严格清洗 NaN/Inf/非正值及 min>max；② macOS CG 回退在 isFlipped=YES 的 PrismHostView::drawRect: 绘制 CGImageRef 需翻转 CTM 防倒置，CAMetalLayer blit 需钳制到 min(mtl_present_texture, drawable.texture) 防 Live Resize 瞬态越界；③ 同进程先跑 headless 后跑 Onscreen 时实测 Prohibited->Regular 切换成功(p1=2->p2=0)，新增 Onscreen 测试不应破坏后续 headless 断言。 | note | |
| N-03 | d0 | note | D-04 / M-03 | 实现注意：① Windows WM_GETMINMAXINFO 在 CreateWindowExW 期间早于 WM_NCCREATE 触发(GWLP_USERDATA 尚为空)，须判空回退默认 1..16384；② vsync_coalescing=1 时鼠标 Down/Up/Cancel 走 dispatch_event_only 后应保留指针捕获同步(SetCapture/ReleaseCapture)以免跨边界拖拽失焦；③ prism_demo_app.cpp 须同步纳入 scripts/test-native-hosts.sh 的 WIN_REQUIRED_FILES 与原生 Win32 控件 grep 门禁。 | note | |
| N-04 | d0 | note | D-05 / M-02 / M-03 | 实现注意：workspace_app_root 首帧默认未聚焦编辑器，若 prism_demo_app --smoke-exit-after-frames 仅靠 CaretBlinkTick 驱动帧计数且编辑器未聚焦，可能触发 is_noop() 导致 backing_draw_count 不增；建议烟测模式在首帧后聚焦编辑器(如 PRISM_WORKSPACE_ACTION_FOCUS_EDITOR)以实测至少一次非空闪烁微脏区重绘，且 macOS 退出 RunLoop 时主动唤醒防 [NSApp stop:nil] 等待下一事件挂死。 | note | |

---

## 评审结论：d=0（首次立项的评审）

- **结论**：`通过`
- **四项评审条件核验**：
  1. **无未反驳的阻塞问题（概念 6）**：**满足**。独立核查 `src/app/{session,desktop_runtime,facade}.mbt`、`src/spine_native/{spine_native,app_entry}.mbt`、`platforms/shared/{prism_wire,prism_spine_bridge}.h`、`platforms/macos/prism_macos_host.{h,m}`、`platforms/windows/prism_windows_host.{h,cpp}`、`scripts/{check-docs,test-native-hosts,verify-clean-clone}.sh` 与 `.github/workflows/ci.yml`，确认 `D-01..D-05` 无单点矛盾、无链接拓扑冲突（`verify-clean-clone.sh` 5 文件硬编码清单受 `D-01` 保护、`prism_image_pool.c` 既有双拓扑不破、`-framework QuartzCore -framework Metal` 已链接）、无 `WindowConfig` 破坏性变更（全仓均经 `WindowConfig::new` / `WindowConfig::default` 构造）、Windows `PRISM_MOUSE_BUTTON_MIDDLE/BACK/FORWARD` 线协议常量已完备。独立复跑 `scripts/check-docs.sh`（`DOCS_CHECK_PASS docs=4 links=44 scanned_files=140 root_pub=1 app_leaks=0`）、上游只读工作树核验（`.deps/{delta@fdbb1a3,layout@c36d709,locus@bb7d918}` 均 `dirty=0`）及 macOS `NSApplicationActivationPolicyProhibited -> Regular` 进程内切换探针（`POLICY_TRANSITION r1=0 p1=2 r2=1 p2=0`）均与设计主张一致。阻塞问题 `0` 项，非阻塞实现注意事项 `4` 项（`N-01..N-04`）。
  2. **核心目标契约与编号要求确立方式完备**：**满足**。全部 3 条核心目标对应 `C-01..C-03`，字段齐全（人口权威来源、信任基、未知即失败、残余容忍均为 `0` 与 Task 价值判断一致、正负向资格化、适用条件与结束依据、切片运行），编号要求 `R-01..R-07` 均逐项映射且无放宽或取舍。
  3. **每份契约真实切片运行、单位成本与估算/硬预算分离**：**满足**。`C-01`（`645` 项通过、`61s`）、`C-02`（`87` 项通过、`35s/套组` + `1s/探针`）、`C-03`（文档门禁 `1/1` + 引用前序任务 `docs/lossless-locus-wire-and-rasterizer/retro.md` 实测干净克隆 `70s` 与三平台 CI 墙钟及各角色实测单位成本，经核对数值精确吻合）；未验证部分已列为风险 `R-02..R-04`；硬预算（付费上限 `0 美元`）与圈数估算（`C=6`，下一次核对点 `c=2`）独立列明。
  4. **风险消除方式、立项期义务退休与首里程碑竖切**：**满足**。属于立项期义务的 `R-01`（macOS 27.2 SDK `CAMetalLayer` / `presentsWithTransaction` / `CADisplayLink` + `NSTimer`）已在 `d=0` 由实测实验退休；`R-02..R-04` 均写明依赖决定、回退/消除分支与目标里程碑；`M-01` 贯通同构 → C-ABI → 共享 C11 → macOS 真实宿主与草稿 PR，为完整端到端竖切片。
- **状态头更新**：`status` 设为 `实现中`，`next-step` 设为 `M-01.1`，并已在 `docs/onscreen-vsync-interactive-shell/onscreen-vsync-interactive-shell-acceptance.md` 写入 `M-01.1` 的「下一步要达成的结果」、可二元判定预期与预计投入。
