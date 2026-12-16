# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| B-01 | d0 | blocking | M-01 | M-01（及 C-01 探索边界适用条件）将修改 scripts/test-native-hosts.sh 静态检查列表纳入计划与完成条件，与 Task「价值判断·范围判定」及 R-06 明文限定的允许改动面冲突（scripts/test-native-hosts.sh 不在授权改动列表内，且不修改该脚本仍可在 windows-latest CI 完整编译运行全部新增单测并保持既有 WINDOWS_STATIC_OK 门禁通过）。 | open | |
| B-02 | d0 | blocking | M-01 | M-01 验收条件与 C-01 资格化方式要求在本机 macOS 运行 scripts/test-native-hosts.sh 产出 WINDOWS_STATIC_OK，且 C-01 声称立项切片本机静态检查耗时 <1s；但实查 scripts/test-native-hosts.sh:243-254,468-474 可知在 macOS 上 RUN_MACOS=1 不可跳过且 6b 步 prism_demo_app 先于第 7 步 WINDOWS_STATIC_OK 执行，而基线风险 R-01（本机 macOS 27.2.1 menu_live=1）排在 M-02 修复，导致 evidence/d0/baseline-ci.log 在 6b 步中断从未跑通 WINDOWS_STATIC_OK。按当前计划 M-01 本机验收命令不可达且立项切片验证不真实（可在 M-01 改由草稿 PR ubuntu-latest CI 验证 WINDOWS_STATIC_OK 并将本机全通归入 M-02 退休 R-01 后，或前置 R-01 并如实记录切片）。 | open | |
| N-01 | d0 | note | D-02 | D-02 中 auto_scale = !(config->scale_factor > 0.0 && std::isfinite(config->scale_factor)) 会把 NaN/+Inf 静默当作自动探测；建议实现时改用 std::isfinite(config->scale_factor) && config->scale_factor <= 0.0，保持 NaN/Inf 由 allocate_backing_surface 拒绝。 | note | |
| N-02 | d0 | note | D-05 | platforms/macos/prism_macos_host.m 中 [NSEvent eventWithCGEvent:cg] 构造的 NSEvent 其 window 为 nil、windowNumber 为 0，locationInWindow 为屏幕坐标；实现侧键测试投递时须参照 scrollWheel: (999-1007行) 在 otherMouseDown:/otherMouseUp:/mouseDragged: 做屏幕到视图坐标转换，并设置 kCGMouseEventClickState 与 CGEventSetFlags。 | note | |
| N-03 | d0 | note | D-04 | 升级 scripts/check-rc-cleanup.sh 追踪同包跨文件 register_*_cleanup 与 teardown 辅助函数时，须验证辅助函数从目标结构体构造/方法或 dispose/destroy_wire/clear_roots 存在调用可达关系，防止未被调用的死函数造成假阴性漏检。 | note | |
| N-04 | d0 | note | D-01 | pending_win32_click_count > 0 覆盖路径建议不污染或重置 last_click_* 状态，防止旧桩辅助调用干扰同宿主后续真实 SendMessageW 多击；同时确认 WM_XBUTTONDBLCLK 递增 wm_xbutton_events_handled 并返回 TRUE。另：Task 编号要求 R-01..R-06 与风险清单 R-01..R-03 编号同名，引用时保持附带说明避免混淆。 | note | |


## 评审结论 · 立项 d0（2026-12-17）

- **结论**：`需要修订`（`design-round` 已推进至 `1/3`，`status` 保持 `立项中`）。
- **四项评审条件核验**：
  1. **设计中无未反驳阻塞问题**：**不满足** — 存在 2 项阻塞问题（`B-01`、`B-02`）：
     - `B-01`：`M-01` 与 `C-01` 要求修改 `scripts/test-native-hosts.sh`，直接超出 Task「价值判断 · 范围判定」与 `R-06` 明文限定的允许改动文件列表。
     - `B-02`：`M-01` 与 `C-01` 要求本机 macOS 执行 `scripts/test-native-hosts.sh` 产出 `WINDOWS_STATIC_OK` 并声称立项切片耗时 `<1s`，但实查 `scripts/test-native-hosts.sh:243-254,468-474` 与 `evidence/d0/baseline-ci.log:99-102` 证实 macOS 上 `RUN_MACOS=1` 无法跳过且第 6b 步 `prism_demo_app` 因 `R-01`（`menu_live=1`，排在 `M-02`）提前退出，导致 `M-01` 期间本机 `WINDOWS_STATIC_OK` 命令不可达。
  2. **核心目标契约与编号要求确立方式**：`C-01..C-03` 字段齐全、残余容忍与 Task 一致（`0`），`R-01..R-06` 均有确立方式；但 `C-01` 须同步移除 `scripts/test-native-hosts.sh` 修改要求并修正 `WINDOWS_STATIC_OK` 执行口径（见 `B-01`、`B-02`）。
  3. **契约真实切片与估算/硬预算**：`C-02`、`C-03` 基线切片（`check-docs.sh`、`check-rc-cleanup.sh`、`rc-crossfile-probe.log`、`macos-side-btn-probe.log`、`baseline-ci.log`）经独立复核全部属实，`C=4` 估算依据与硬预算（`0 美元`）分离清晰；`C-01` 立项切片中对本机 `WINDOWS_STATIC_OK` `<1s` 的未实跑表述须按 `B-02` 如实修正。
  4. **风险清单与首个里程碑竖切**：`R-01..R-03` 消除方式与分支清晰，无立项期未退休返工义务，`M-01` 为 Windows 跨平台高风险竖切片。
- **独立复核摘要**：亲自核对 Git 基线 `03084c037930eaa5faa277dfaf6c9dc38d50c51d`、`.deps/{delta,layout,locus}` 只读 SHA 与零污染状态、`gh pr list` 为空、实跑 `scripts/check-docs.sh` 与 `scripts/check-rc-cleanup.sh`，并逐行核查 `platforms/windows/prism_windows_host.cpp`、`platforms/windows/test_windows_host.cpp`、`platforms/macos/prism_macos_host.m`、`platforms/macos/prism_macos_menu.m`、`platforms/shared/test_c11_roundtrip.c`、`scripts/test-native-hosts.sh`、`.github/workflows/ci.yml`。技术方案 `D-01..D-06` 主体成立；4 项非阻塞注意事项（`N-01..N-04`）记入账本供后续实现参考，不作为修订阻塞项。
