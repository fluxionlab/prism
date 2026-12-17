# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| N-01 | d0 | note | D-01 | 图像更新触发场景重绘：更新已挂载 ImageId 的像素/编码/文件时场景节点属性不变，须在 ImageRegistry 变更或非空图像补丁时标记场景脏区（避免 DisplayFrame::is_noop()==true 导致持久背板停留旧像素）。 | note | |
| N-02 | d0 | note | D-01 | window_dispatch_event_only_wire Close 分支：src/spine_native/spine_native.mbt:1663-1671 处理 HostEvent::Close 销毁帧时同样发射 commit/a11y/menu，M-01.2 须同步在该分支调用 emit_window_image_guarded 以确保 VSync 模式下关窗也下发 full_reset 清理。 | note | |
| N-03 | d0 | note | D-02 | 保留 register_rgba8_with_id 去重语义与 removed_ids 幂等释放：test_c11_roundtrip.c:6213-6214 显式断言 prism_image_pool_register_rgba8_with_id 对重复 ID 返回 PRISM_ERR_POOL_VIOLATION，M-01.2 应新增独立 upsert 函数；宿主处理 PRMI removed_ids 时对已释放或解码失败未入池的 ID 应幂等忽略。 | note | |
| N-04 | d0 | note | D-03/D-05 | prism_demo_app 复用为外部启动器：须记录 CLI 显式传入标志以实现 CLI 优先级高于 prism_query_initial_window_config，确保 query 触发 moonbit_init 与薄包装包 ensure_external_app_registered()，且非 workspace 外部根烟测不硬依赖 PRISM_WORKSPACE_ACTION_FOCUS_EDITOR。 | note | |
| N-05 | d0 | note | REQ-06 | 外部多包消费者端到端交互断言：M-03.2 的 scripts/test-external-app.sh 须真实断言 REQ-06 列举的全部能力（自定义根、初始窗口配置、RGBA8+PNG/文件图像像素非空、500ms 延迟 Tooltip、可滚轮多行 TextEditorView、原生 MenuBar 与零泄漏退出），不能仅跑默认空跑烟测。 | note | |

## 评审结论 · d0（首次立项的评审）

- **结论**：`通过`
- **四项评审条件核验**：
  1. **无未反驳阻塞问题**：逐条核验 `D-01..D-05`、`R-01..R-04`、`C-01..C-03`、`REQ-01..REQ-08` 与 `M-01..M-04` 及对应源码（`src/spine_native/spine_native.mbt`、`src/app/session.mbt`、`src/app/desktop_runtime.mbt`、`platforms/shared/prism_image_pool.h`、`platforms/macos/prism_macos_host.m`、`platforms/macos/prism_demo_app.m`、`platforms/windows/prism_windows_host.cpp`、`scripts/check-docs.sh`、`scripts/test-native-hosts.sh`），未发现阻塞问题（`blocking=0`），记入 5 条实现期注意事项（`N-01..N-05`，不阻塞通过）。
  2. **验收契约齐全且残余容忍一致**：核心目标 1、2、3 分别对应 A 类契约 `C-01`、`C-02`、`C-03`，字段齐全，残余容忍均为 `0`（与 Task「价值判断」一致）；`REQ-01..REQ-08` 均写明确立方式。
  3. **切片实跑与单位成本/估算/硬预算齐全**：独立复验 `scripts/check-docs.sh`（`DOCS_CHECK_PASS docs=4 links=55 scanned_files=146 root_pub=1 app_leaks=0`）、`scripts/check-rc-cleanup.sh --self-test && scripts/check-rc-cleanup.sh`（`violations=0 unknown=0`）、`moon test --target native ./src/wire ./src/app --deny-warn`（`70/70` 通过含 `ENDURANCE_200_ISO_PASS`）及 `evidence/d0/{exp-r01-external-foreign-lib.txt,exp-r02-macos-imageio.txt}` 全部成立；未验证的 Windows CI 段已登记为 `R-03`；估算 `C=8` 与硬预算（`0 美元`）清晰分离。
  4. **风险清单与首个竖切片**：立项期义务 `R-01`、`R-02` 已以最小实验退休；`R-03`、`R-04` 有明确消除方式与分支；`M-01` 为端到端图像全栈竖切片。
- **状态头更新**：`status -> 实现中`，`next-step -> M-01.1: 同构 PRMI v1 图像协议、src/app 图像池 API 与 workspace_app_root 实景图标`；验收记录 `prism-image-api-and-external-app-acceptance.md` 已初始化 `M-01.1` 的「下一步要达成的结果」。
