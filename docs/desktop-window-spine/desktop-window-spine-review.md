# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| N-01 | d0 | note | D-02 | FrameCommit 中 scene_acquired_ids 与 scene_retired_ids 的 Int32 总个数为奇数时须显式补 4 字节 0-padding，保证内嵌 @locus 显示帧起始偏移 8 字节对齐且解码校验 padding 为 0 | note | |
| N-02 | d0 | note | D-04 | 宿主处理每帧文本引用时建议严格按「先置 scene_acquired_ids -> 对 DrawTextRun 引用 ID 增 in_flight_frames -> 光栅化 -> 减 in_flight_frames -> 最后置 scene_retired_ids 并回收全零条目」执行，保证同帧新建即删与 A->B->A 撤销语义不误释放或泄漏 | note | |
| N-03 | d0 | note | D-05 | Direct2D ID2D1RenderTarget::Clear 会忽略 PushLayer 与裁剪区域而清空整张背板；M-03 Windows 宿主清除脏区并集时须用 FillGeometry(union_geom, bg_brush) 或区域覆盖，严禁在局部重绘帧调用 Clear() | note | |
| N-04 | d0 | note | D-06 | platforms/shared/*.h 须加 #ifdef __cplusplus extern "C" 包裹供 C++ 宿主链接；在 Windows Git Bash (shell: bash) 中调用 MSVC cl.exe 时须使用 - 前缀标志或 MSYS_NO_PATHCONV=1 防止 MSYS2 将 /std:c++17 等参数误转为路径 | note | |

## 立项评审结论（d=0）

- **结论**：**通过**
- **评审条件逐条核验**：
  1. **无未反驳的阻塞问题**：逐条核查 `D-01..D-06`、`R-01..R-04`、`C-1..C-3` 与 `M-01..M-03` 及项目权威文件（`AGENTS.md`、`docs/desktop-architecture-overview.md`、`scripts/ci.sh`、`scripts/check-native-hosts.sh`、`.github/workflows/ci.yml`、`.deps/{delta,layout,locus}`）。发现 0 项阻塞问题，登记 4 条非阻塞注意事项（`N-01..N-04`）供实现期参考，不阻塞通过。
  2. **核心目标契约齐全、残余容忍一致、编号要求确立方式完整**：核心目标 1、2、3 分别对应 A 类契约 C-1、C-2、C-3，字段（人口权威来源、信任基、未知即失败、残余容忍 `0`、资格化方式、真实切片运行与单位成本）齐全且残余容忍与 Task 价值判断一致；编号要求 1..8 均明确了验收确立方式与承重里程碑，范围边界与降级分支严格对齐 Task。
  3. **每份契约在真实切片上运行过并有计数与单位成本，估算与硬预算分离**：
     - 独立复验基线 `bash scripts/ci.sh` 通过（`0.626s`，三后端 8/8 测试零警告全绿，`test-native-host-gate.sh` 通过）；
     - 独立核验本地 `.deps/{delta,layout,locus}` 的 tree SHA 与 `.github/workflows/ci.yml` 固定提交完全一致（`delta: 9eacd48a...`、`layout: b65a4da9...`、`locus: 87d98d96...`），无基线漂移；
     - 独立在隔离临时目录验证 `pkgtype(kind: "foreign_library")` + `options("native-stub": [...], "supported_targets": "native")` 的 `moon fmt --check`、`moon info`、`moon check --deny-warn --target native`、`moon test --target native` 与 `moon build --target native --release --output-json` 完整门禁链均零警告通过；
     - 核验 `docs/desktop-window-spine/evidence/d0/` 下全部日志及 `gh run list` 历史耗时（`1m18s–5m43s`）；圈数估算 `C=6` 标明了假设与 M-02 核对点，硬预算（付费上限 `0 美元`）单独列明。
  4. **风险清单完备、立项期义务已退休、M-01 为竖切片**：R-01（MoonBit 1.0 rc2 `foreign_library` + C11 ABI）与 R-02（macOS 离屏 `NSWindow`/`CoreText`/`MTLTexture` 与 ARC 生命周期）已凭真实实验退休；R-03、R-04（远端三平台 CI 实测）有明确消除方式与预设分支并排入 M-02/M-03；M-01 为端到端同构竖切片（蓝图 → `@delta` → `@layout` → `@locus` → `src/wire/` → `VirtualHost`）。
