# 运行记录：prism-image-api-and-external-app

<!-- generated-by: orchestrated-task | template-sha256: e585c1c01309 | generated-at: 2026-12-17 -->

> **队列接力条款（原文）**：本任务属于队列 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v3/prism-v3.md`。主 agent 在任何终止出口（状态头 status 为 已完成、停止尝试、不可实现 或 协议失败）写入终态总结并向用户报告之后、启动接力会话之前，必须先把 `docs/prism-image-api-and-external-app/` 的终态记录提交落盘（执行 `git add -A docs/prism-image-api-and-external-app && (git diff --cached --quiet || git commit -m "docs(prism-image-api-and-external-app): record terminal status")` 并确认 `git status --porcelain` 为空；若本任务直接在 `main` 分支执行，紧接着执行 `git pull --rebase origin main && git push origin main` 将该纯文档终态记录推送至远端，无需重跑 CI；若本任务在隔离 worktree 执行，仅当终态 status 为 `已完成` 时按第 6 条将终态记录合入并推送 `main`，当终态 status 为 `停止尝试`、`不可实现` 或 `协议失败` 时只执行 `git push -u origin prism-image-api-and-external-app` 保留分支与 worktree 现场，严禁将未验收通过的分支推送至 `main`）。完成上述终态记录同步后，使用 `/Users/draco/Work/fluxionlab/prism/main/prompt/skill/new-antigravity-session.md` 中的方法启动一个新的 chat（执行 `bash /Users/draco/Work/fluxionlab/prism/main/prompt/skill/new_antigravity_session.sh -w /Users/draco/Work/fluxionlab/prism/main --model gemini-4-neon-high 'Please execute /Users/draco/Work/fluxionlab/prism/main/docs/prism-v3/prism-v3.md'`），只要启动并确认输出 conversationId 就可以结束，不要自己执行队列文档。主会话中断后恢复的主 agent 到终态时同样执行本条。

## 立项 d0 · 主 agent

- **模型与强度**：Gemini 4 Neon / High
- **结论**：完成任务文件生成（`template-sha256: e585c1c01309`）与首次立项设计七部分，基线全量 `scripts/ci.sh`（`63s`）全绿，两项立项期风险（R-01 外部 `moon.mod` 薄根 `foreign_library` 包装包、R-02 macOS ImageIO PNG 解码）通过最小实验退休；已初始化状态头并准备派发独立评审。
- **上一轮预期核对**：无（首轮立项）。
- **本轮预期与预计投入**：独立评审核验立项四条件通过并写入 `M-01.1` 为 `next-step`（预计 3–5 分钟）。
- **偏离说明**：无。
- **证据位置**：
  - `docs/prism-image-api-and-external-app/prism-image-api-and-external-app-task.md`
  - `docs/prism-image-api-and-external-app/prism-image-api-and-external-app.md`
  - `docs/prism-image-api-and-external-app/evidence/d0/exp-r01-external-foreign-lib.txt`
  - `docs/prism-image-api-and-external-app/evidence/d0/exp-r02-macos-imageio.txt`
- **用量**：无（执行环境未暴露精确 token 计数）
- **活动墙钟**：~5 min
- **下一步**：派发独立评审（进入方式：首次立项的评审）。

## 立项评审 d0 · 独立评审

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`通过`（`blocking=0`，记录 5 条实现期注意事项 `N-01..N-05`，`out-of-scope=0`；四项评审条件全部成立）。已更新状态头 `status: 实现中`、`next-step: M-01.1: 同构 PRMI v1 图像协议、src/app 图像池 API 与 workspace_app_root 实景图标`，并初始化验收记录 `M-01.1` 的「下一步要达成的结果」。
- **上一轮预期核对**：
  - 预期 1（主 agent 预期独立评审核验立项四条件通过并写入 `M-01.1` 为 `next-step`，预计 3–5 分钟）：**命中**（独立源码核验 + `check-docs.sh` + `check-rc-cleanup.sh` + `moon test --target native ./src/wire ./src/app` 全部通过，四条件满足；证据见 `prism-image-api-and-external-app-review.md`）。
- **本轮预期与预计投入**：
  - 预期 1：工作者完成 `M-01.1`（`"PRMI"` v1 协议、`src/app/` 图像池 API 与作用域生命周期、`workspace_app_root` 实景图标注册与更新脏区触发），`native`/`js`/`wasm-gc` 三后端新增正/负向单测全绿。
  - 预期 2：`check-rc-cleanup.sh`（`violations=0 unknown=0`）、`check-docs.sh`（`root_pub=1 app_leaks=0`）、`moon fmt --check` 与 `.mbti` 零漂移全部通过。
  - 预期 3：既有测试零退化且只读上游 `.deps/{delta,layout,locus}` 零污染。
  - 预计投入：工作者 `12–18 min`，验收者 `4–6 min`。
- **偏离说明**：无。
- **证据位置**：
  - `docs/prism-image-api-and-external-app/prism-image-api-and-external-app-review.md`
  - `docs/prism-image-api-and-external-app/prism-image-api-and-external-app-acceptance.md`
  - `docs/prism-image-api-and-external-app/prism-image-api-and-external-app.md`
- **用量**：无（执行环境未暴露精确 token 计数）
- **活动墙钟**：~4 min
- **下一步**：主 agent 派发工作者执行 `M-01.1`。

## 派发 M-01.1 · 主 agent

- **模型与强度**：Gemini 4 Neon / High
- **结论**：独立评审首次立项通过（`blocking=0`，`note=5`，已置 `status: 实现中`）。核对状态头与验收记录一致，派发工作者执行 `M-01.1`。
- **派发对象与模型**：工作者（`M-01.1`，Gemini 4 Neon / High）
- **证据位置**：`docs/prism-image-api-and-external-app/prism-image-api-and-external-app-review.md`
- **用量**：无
- **活动墙钟**：<1 min
- **下一步**：等待工作者完成 `M-01.1` 检查点提交与工作者提案，随后派发第 1 圈验收者。

## M-01.1 · 工作者

- **模型与强度**：Gemini 4 Neon / High
- **结论**：完成 `M-01.1`（`"PRMI"` v1 协议、`src/app/` 图像池与作用域生命周期 API、`N-01` 更新脏区重绘及 `workspace_app_root` 16×16 紫红/靛蓝徽标注册），检查点提交 `ee50b9a415a4c9c2a19497ae606ee19c5d4b2669` 已推送至 `origin prism-image-api-and-external-app`；`M-01` 保持 `开放` 交第 1 圈验收者复验。
- **上一轮预期核对**：工作者不判定自身成果，交验收者独立核对。
- **本轮预期与预计投入**：验收者在 `ee50b9a415a4c9c2a19497ae606ee19c5d4b2669` 干净克隆上复验 `M-01.1` 全部 5 项不变量、三后端单测与基础门禁通过，推进至 `M-01.2`（预计验收者 `4–6 min`）。
- **偏离说明**：无。
- **证据位置**：
  - 提交 `ee50b9a415a4c9c2a19497ae606ee19c5d4b2669`
  - `docs/prism-image-api-and-external-app/evidence/cycle-1/wire-app-3targets.txt`
  - `docs/prism-image-api-and-external-app/evidence/cycle-1/docs-and-rc.txt`
  - `docs/prism-image-api-and-external-app/evidence/cycle-1/ci.txt`
  - `docs/prism-image-api-and-external-app/prism-image-api-and-external-app-acceptance.md`（「工作者提案」段）
- **用量**：无（执行环境未暴露精确 token 计数）
- **活动墙钟**：~14 min
- **下一步**：交主 agent 派发第 1 圈验收者复验 `M-01.1`。

## 派发第 1 圈验收 · 主 agent

- **模型与强度**：Gemini 4 Neon / High
- **结论**：核对 `M-01.1` 工作者已留检查点提交 `ee50b9a415a4c9c2a19497ae606ee19c5d4b2669`（已推至 `origin prism-image-api-and-external-app`）与完整「工作者提案」，派发第 1 圈独立验收者核验。
- **派发对象与模型**：验收者（第 1 圈，Gemini 4 Neon / High）
- **证据位置**：`docs/prism-image-api-and-external-app/prism-image-api-and-external-app-acceptance.md`
- **用量**：无
- **活动墙钟**：<1 min
- **下一步**：等待第 1 圈验收结论。

## 第 1 圈验收 · 验收者

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`接受`（`M-01.1` 检查点提交 `ee50b9a415a4c9c2a19497ae606ee19c5d4b2669` 独立干净克隆全量复验通过，0 实现缺陷、0 验证缺口；`M-01` 保持 `开放`，进度量 `milestones_remaining = 4`，接受工作者提案推进至 `M-01.2`）。
- **上一轮预期核对**：
  - 预期 1（三后端 `./src/wire ./src/app --deny-warn` 全绿含 `"PRMI"` 正/负例、三种源注册/更新/作用域释放/窗口销毁与 `workspace_app_root` Frame 0 断言）：**命中**（独立干净克隆实测 `native 77/77`、`js 77/77`、`wasm-gc 77/77` 全部通过；源码审查确认 `src/wire/wire_test.mbt` 新增 2 项协议正负例、`src/app/image_pool_test.mbt` 新增 5 项全覆盖单测）。
  - 预期 2（`check-rc-cleanup.sh`、`check-docs.sh`、`moon fmt --check` 与 `.mbti` 零漂移）：**命中**（独立干净克隆实测 `RC_CLEANUP_SELF_TEST_PASS cases=17 negative_rejected=14 positive_passed=3`、`RC_CLEANUP_PASS files=39 audited_structs=25 closure_enums=2 violations=0 unknown=0`、`DOCS_CHECK_PASS docs=4 links=55 scanned_files=148 root_pub=1 app_leaks=0`、`moon fmt --check` 通过、`update-mbti.sh` 后 `git diff --exit-code` 零漂移）。
  - 预期 3（完整基线检查零新增失败且 `.deps/{delta,layout,locus}` 零污染）：**命中**（独立干净克隆完整运行 `bash scripts/ci.sh` 耗时 `1m20s` 全绿：`native 221/221`、`js 218/218`、`wasm-gc 218/218`、C11 36 项 + 250 轮长稳、macOS 70 项 + 200 轮长稳 + `prism_demo_app` 双烟测、`WINDOWS_STATIC_OK`；三上游 `git status --short` 均为空）。
  - 投入估算核对：工作者预计 `12–18 min` / 实测 `~14 min`（命中）；验收者预计 `4–6 min` / 实测 `~4 min`（命中）。
- **对抗性代码审查核对**：核查 `src/wire/{types,codec}.mbt`（Int64 溢出与 OOM 防护、共享校验器、对齐与零填充/内嵌 NUL 拒绝）、`src/app/{images,session,desktop_runtime,virtual_host,facade,workspace}.mbt`（无闭包 `ImageRegistry`、两次 `flush_frame` 前 `take_scene_dirty_needed()` 落定 `N-01`、`owner_gen` 代数守卫、`destroy_wire` 清理集合与 `is_strictly_clean()` 纳入、16×16 紫红/靛蓝多面体徽标中心像素兼容）与 `pkg.generated.mbti` 增量，未发现未完成项或契约定义缺陷。
- **本轮预期与预计投入**：
  - 预期 1：本机 `bash scripts/ci.sh` 与 `bash scripts/check-docs.sh` 零警告通过，C11 往返、macOS ImageIO 图像解码/更新/错误处理/零 C 预注册 `workspace_app_root` 像素回读与 `prism_demo_app` 双烟测（含 `image_draws >= 1`、`image_live=0`、`cg_image_live=0`）全绿。
  - 预期 2：开启草稿 PR 并通过 GitHub Actions `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台 CI（实证 Windows WIC 解码、`d2d_bitmap_live=0` 与 `prism_demo_app.exe` 烟测通过）。
  - 预期 3：`check-rc-cleanup.sh`、`moon fmt --check`、`.mbti` 零漂移与上游只读仓库零污染全部通过，且 `M-01` 标为 `待审`。
  - 预计投入：工作者 `18–28 min`（含远端 CI 等待），验收者 `5–8 min`。
- **偏离说明**：无。
- **证据位置**：
  - 提交 `ee50b9a415a4c9c2a19497ae606ee19c5d4b2669`（独立临时干净克隆完整复验，退出码 `0`，标志 `ACCEPTANCE_CLEAN_CLONE_ALL_OK`）
  - `docs/prism-image-api-and-external-app/prism-image-api-and-external-app-acceptance.md`
  - `docs/prism-image-api-and-external-app/prism-image-api-and-external-app.md`
- **用量**：无（执行环境未暴露精确 token 计数）
- **活动墙钟**：~4 min
- **下一步**：交主 agent 派发新工作者执行 `M-01.2`。

## 派发 M-01.2 · 主 agent

- **模型与强度**：Gemini 4 Neon / High
- **结论**：第 1 圈验收结论为「接受」（`M-01.1` 三条预期全部命中，0 缺陷，`cycle: 1/8`）。核对状态头与验收记录一致，派发新工作者执行 `M-01.2`（跨 Wire/C-ABI/macOS ImageIO/Windows WIC 图像解码、`prism_demo_app` 实景图标与草稿 PR 三平台验证）。
- **派发对象与模型**：工作者（`M-01.2`，Gemini 4 Neon / High）
- **证据位置**：`docs/prism-image-api-and-external-app/prism-image-api-and-external-app-acceptance.md`
- **用量**：无
- **活动墙钟**：<1 min
- **下一步**：等待工作者完成 `M-01.2` 检查点提交、草稿 PR 三平台 CI 验证与工作者提案，随后派发第 2 圈验收者。

## M-01.2 · 工作者

- **模型与强度**：Gemini 4 Neon / High
- **结论**：完成 `M-01.2`（`src/spine_native` `"PRMI"` v1 回调表与发射链路含 `N-02` `dispatch_event_only(Close)`、共享 C11 `"PRMI"` 解码器与 `N-03` 独立原子 upsert、macOS ImageIO 反预乘直通 RGBA8 解码、Windows WIC `GUID_WICPixelFormat32bppRGBA` 解码、双端零 C 预注册 `workspace_app_root` 徽标实测及 `prism_demo_app` `image_draws >= 1` 烟测），检查点提交 `87250a9659be3a48758fb8d0ae66ea087f90d63e` 已推送至 `origin prism-image-api-and-external-app` 并开启草稿 PR `#13`（Run `50067203103` 三平台全绿）；`M-01` 标为 `待审` 交第 2 圈验收者复验。
- **上一轮预期核对**：工作者不判定自身成果，交第 2 圈验收者独立核对。
- **本轮预期与预计投入**：验收者在 `87250a9659be3a48758fb8d0ae66ea087f90d63e` 独立干净克隆上复验 `M-01` 全部契约 `C-01`、本机全量 `scripts/ci.sh` 与草稿 PR `#13` 三平台 CI 结果，确认 `M-01` 达成并退休 `R-04`，推进至 `M-02.1`（预计验收者 `5–8 min`）。
- **偏离说明**：无。
- **证据位置**：
  - 提交 `87250a9659be3a48758fb8d0ae66ea087f90d63e`
  - 草稿 PR `#13`（`https://github.com/fluxionlab/prism/pull/13`，Run `50067203103`：`ubuntu-latest` / `windows-latest` / `macos-latest` 三平台 pass）
  - `docs/prism-image-api-and-external-app/evidence/cycle-2/ci.txt`
  - `docs/prism-image-api-and-external-app/evidence/cycle-2/pr-checks.txt`
  - `docs/prism-image-api-and-external-app/evidence/cycle-2/windows-ci-summary.txt`
  - `docs/prism-image-api-and-external-app/prism-image-api-and-external-app-acceptance.md`（「工作者提案」段）
- **用量**：无（执行环境未暴露精确 token 计数）
- **活动墙钟**：~35 min（含 ~14 min 远端三平台 CI 等待）
- **下一步**：交主 agent 派发第 2 圈验收者复验 `M-01`（`M-01.2`）。

## 派发第 2 圈验收 · 主 agent

- **模型与强度**：Gemini 4 Neon / High
- **结论**：核对 `M-01.2` 工作者已留检查点提交 `87250a9659be3a48758fb8d0ae66ea087f90d63e`（已推送至 `origin prism-image-api-and-external-app`，草稿 PR `#13` 三平台全绿）与完整「工作者提案」，并将 `M-01` 标为 `待审`；派发第 2 圈独立验收者进行完整里程碑复验。
- **派发对象与模型**：验收者（第 2 圈，Gemini 4 Neon / High）
- **证据位置**：`docs/prism-image-api-and-external-app/prism-image-api-and-external-app-acceptance.md`
- **用量**：无
- **活动墙钟**：<1 min
- **下一步**：等待第 2 圈验收结论。

## 第 2 圈验收 · 验收者

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`接受`（`M-01.2` 检查点提交 `87250a9659be3a48758fb8d0ae66ea087f90d63e` 独立干净克隆全量复验与草稿 PR `#13` Run `50067203103` 三平台远端 CI 核验全部通过，0 实现缺陷、0 验证缺口；`M-01` 由 `待审` 更新为 `已完成`，`R-04` 已退休，`milestones: 1/4`，`risks: 3/4`，`progress: milestones_remaining(down): 4, 4, 3`，`current-milestone: M-02`，接受工作者提案推进至 `M-02.1`）。
- **上一轮预期核对**：
  - 预期 1（本机完整 `bash scripts/ci.sh` 与 `bash scripts/check-docs.sh` 零警告通过，C11 往返、macOS ImageIO 解码/更新/错误恢复/零 C 预注册 `workspace_app_root` 像素回读与 `prism_demo_app` 双烟测含 `image_draws >= 1` 全部通过）：**命中**（独立临时干净克隆实跑退出码 `0`，耗时 `1m01s`：`native 221/221`、`js 218/218`、`wasm-gc 218/218`、`C11_ROUNDTRIP_PASS tests=39` + `ENDURANCE_200_C11_PASS rounds=250 image_live=0`、`MACOS_HOST_PASS tests=74 ... image_live=0 runtime_clean=1` + `ENDURANCE_200_MACOS_PASS rounds=200 cg_image_live=0 image_live=0`、`MACOS_DEMO_SMOKE_PASS` ×2 均含 `image_draws=1 image_live=0`、`WINDOWS_STATIC_OK`；独立核查 release 归档 `moonbit_init=1` 且全部 `42/42` `#export_name` 导出符号齐全）。
  - 预期 2（草稿 PR 已创建且 GitHub Actions `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台 CI 全绿，实证 Windows WIC 解码、像素回读、`d2d_bitmap_live=0` 与 `prism_demo_app.exe` 烟测通过）：**命中**（独立 `gh pr view 13` / `gh pr checks 13` / `gh run view 50067203103 --log` 核验：`headRefOid=87250a9659be3a48758fb8d0ae66ea087f90d63e`，`ubuntu-latest` pass `2m35s`、`windows-latest` pass `2m54s` 含 `m01_2_windows_wic_prmi_decode_update_scope_and_errors` / `m01_2_windows_workspace_zero_manual_preregister_icon center=(236,36,164) outer=(67,56,202)` / `WINDOWS_HOST_PASS tests=78` / `ENDURANCE_200_WINDOWS_PASS d2d_bitmap_live=0 image_live=0` / `WINDOWS_DEMO_SMOKE_PASS` ×2 均含 `image_draws=1 image_live=0`、`macos-latest` pass `4m12s`）。
  - 预期 3（`scripts/check-rc-cleanup.sh`、`moon fmt --check`、`.mbti` 零漂移与 `.deps/{delta,layout,locus}` 零污染全部通过，且 `M-01` 标为 `待审`）：**命中**（独立干净克隆实测 `RC_CLEANUP_SELF_TEST_PASS cases=17 negative_rejected=14 positive_passed=3`、`RC_CLEANUP_PASS files=39 audited_structs=25 closure_enums=2 violations=0 unknown=0`、`DOCS_CHECK_PASS docs=4 links=55 scanned_files=148 root_pub=1 app_leaks=0`、`moon fmt --check` 与 `update-mbti.sh` 零漂移、三上游 `git status --short` 均为空）。
  - 投入估算核对：工作者预计 `18–28 min` / 实测 `~35 min`（含 ~14 min GitHub Actions 排队与三平台实跑等待，编码与本机 CI 约 `21 min`）；验收者预计 `5–8 min` / 实测 `~4 min`（命中）。
- **对抗性代码审查核对**：逐项审查 `ee50b9a..87250a9` 跨 23 个文件的全部变更，核查 `src/spine_native/` `"PRMI"` 发射时序（含 `N-02` `dispatch_event_only(Close)`）与 `#borrow` / 重入守卫、`platforms/shared/prism_wire.c` 与 `src/wire/codec.mbt` 边界/溢出/唯一互斥 ID/UTF-16 无 NUL/零填充一致性、`prism_image_pool_impl.h` 原子 upsert 与 `N-03` `register_rgba8_with_id` 去重保留、`prism_macos_host.m` ImageIO 反预乘直通 RGBA8 与 `host->color_space` 生命周期（创建时已初始化且表面丢失不释放）、`prism_windows_host.cpp` WIC `GUID_WICPixelFormat32bppRGBA` 解码与 `temp_wic_fac`/COM 释放及全局 `image_live` / `d2d_bitmap_live` 计数守恒、双端零 C 预注册 `workspace_app_root` 与 `prism_demo_app` 烟测断言，未发现未完成项、实现缺陷或契约定义缺陷。
- **本轮预期与预计投入**：
  - 预期 1：三后端同构测试（`native`/`js`/`wasm-gc`）全绿，新增覆盖 `ScrollView` 动态内容自动尺寸同步、`last_key_handled` 与空闲唤醒时钟同步/500ms 延迟 `Tooltip` 的单测通过。
  - 预期 2：`src/spine_native/` 与 `platforms/shared/` 导出并桥接公共根注册、初始窗口配置查询、单调时钟推进、活跃定时器查询与 `last_key_handled`，单一 release 归档满足 `moonbit_init == 1` 且 100% `#export_name` 符号齐全，C11 往返套件新增正/负向回归测试全部通过且零泄漏。
  - 预期 3：本机完整 `bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`scripts/check-rc-cleanup.sh`、`.mbti` 零漂移与 `.deps/{delta,layout,locus}` 零污染全部通过。
  - 预计投入：工作者 `12–18 min`，验收者 `4–6 min`。
- **偏离说明**：无。
- **证据位置**：
  - 提交 `87250a9659be3a48758fb8d0ae66ea087f90d63e`（独立临时干净克隆完整复验，退出码 `0`，标志 `ACCEPTANCE_C2_CLEAN_CLONE_ALL_OK`，`moonbit_init=1`，`42/42` 导出符号齐全）
  - 草稿 PR `#13`（`https://github.com/fluxionlab/prism/pull/13`，Run `50067203103`：`ubuntu-latest` / `windows-latest` / `macos-latest` 三平台全绿）
  - `docs/prism-image-api-and-external-app/prism-image-api-and-external-app-acceptance.md`
  - `docs/prism-image-api-and-external-app/prism-image-api-and-external-app.md`
- **用量**：无（执行环境未暴露精确 token 计数）
- **活动墙钟**：~4 min
- **下一步**：交主 agent 派发新工作者执行 `M-02.1`。

## 派发 M-02.1 · 主 agent

- **模型与强度**：Gemini 4 Neon / High
- **结论**：第 2 圈验收结论为「接受」（`M-01` 已完成、`R-04` 已退休、`milestones: 1/4`、`risks: 3/4`、`cycle: 2/8`，0 缺陷）。核对状态头与验收记录一致，派发新工作者执行 `M-02.1`（同构 ScrollView 自动内容尺寸同步、`last_key_handled`、`spine_native` 公共根注册/初始窗口配置/单调时钟导出与 C11 桥接单测）。
- **派发对象与模型**：工作者（`M-02.1`，Gemini 4 Neon / High）
- **证据位置**：`docs/prism-image-api-and-external-app/prism-image-api-and-external-app-acceptance.md`
- **用量**：无
- **活动墙钟**：<1 min
- **下一步**：等待工作者完成 `M-02.1` 检查点提交与工作者提案，随后派发第 3 圈验收者。

## M-02.1 · 工作者

- **模型与强度**：Gemini 4 Neon / High
- **结论**：完成 `M-02.1`（`AppSession::render_frame_wire` 布局补丁非零自动同步 `@app.scroll_view` 内容尺寸、`last_key_handled` 全层暴露、`src/spine_native/` 公共外部根注册与初始 `WindowConfig` 透传、单调时钟/活跃定时器/`last_key_handled` C-ABI 导出与 C11 桥接、100% `#export_name` 动态符号审计及同构/C11 正负向单测），检查点提交 `627047bc3bbf030f4078fb69e90981a5554fe16a` 已推送至 `origin prism-image-api-and-external-app`；`M-02` 保持 `开放` 交第 3 圈验收者复验。
- **上一轮预期核对**：工作者不判定自身成果，交第 3 圈验收者独立核对。
- **本轮预期与预计投入**：验收者在 `627047bc3bbf030f4078fb69e90981a5554fe16a` 独立干净克隆上复验 `M-02.1` 全部 5 项不变量、三后端单测、`48/48` 符号表审计、C11 41 项往返与全量 `scripts/ci.sh` 通过，推进至 `M-02.2`（预计验收者 `4–6 min`）。
- **偏离说明**：无。
- **证据位置**：
  - 提交 `627047bc3bbf030f4078fb69e90981a5554fe16a`
  - `docs/prism-image-api-and-external-app/evidence/cycle-3/app-spine-3targets.txt`
  - `docs/prism-image-api-and-external-app/evidence/cycle-3/ci.txt`
  - `docs/prism-image-api-and-external-app/prism-image-api-and-external-app-acceptance.md`（「工作者提案」段）
- **用量**：无（执行环境未暴露精确 token 计数）
- **活动墙钟**：~16 min
- **下一步**：交主 agent 派发第 3 圈验收者复验 `M-02.1`。

## 派发第 3 圈验收 · 主 agent

- **模型与强度**：Gemini 4 Neon / High
- **结论**：核对 `M-02.1` 工作者已留检查点提交 `627047bc3bbf030f4078fb69e90981a5554fe16a`（已推至 `origin prism-image-api-and-external-app`）与完整「工作者提案」，派发第 3 圈独立验收者核验。
- **派发对象与模型**：验收者（第 3 圈，Gemini 4 Neon / High）
- **证据位置**：`docs/prism-image-api-and-external-app/prism-image-api-and-external-app-acceptance.md`
- **用量**：无
- **活动墙钟**：<1 min
- **下一步**：等待第 3 圈验收结论。

## 第 3 圈验收 · 验收者

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`接受`（`M-02.1` 检查点提交 `627047bc3bbf030f4078fb69e90981a5554fe16a` 独立临时干净克隆全量复验通过，0 实现缺陷、0 验证缺口；`M-02` 按计划保持 `开放`，进度量 `milestones_remaining = 3`，`cycle: 3/8`，接受工作者提案推进至 `M-02.2`）。
- **上一轮预期核对**：
  - 预期 1（三后端同构测试 `native`/`js`/`wasm-gc` 全绿，新增覆盖 `ScrollView` 动态内容自动尺寸同步、`last_key_handled` 与空闲唤醒时钟同步/500ms 延迟 `Tooltip` 的单测通过）：**命中**（独立干净克隆实测 `moon test --target native ./src/app ./src/spine_native --deny-warn` `61/61`、`js ./src/app` `57/57`、`wasm-gc ./src/app` `57/57` 全部通过；源码核验 `src/app/clock_scroll_key_test.mbt` 三项测试完整覆盖全部场景且终态零泄漏）。
  - 预期 2（`src/spine_native/` 与 `platforms/shared/` 导出并桥接公共根注册、初始窗口配置查询、单调时钟推进、活跃定时器查询与 `last_key_handled`，单一 release 归档满足 `moonbit_init == 1` 且 100% `#export_name` 符号齐全，C11 往返套件新增正/负向回归测试全部通过且零泄漏）：**命中**（独立干净克隆实测 `Archive symbol audit OK: moonbit_init=1 exported=48/48`、C++17 `extern "C"` 兼容检查通过、`C11_ROUNDTRIP_PASS tests=41 moonbit_init=1 bytes_rc=8856/8856 active_sessions=0 active_windows=0 runtime_clean=1 a11y_live=0 menu_live=0 text_live=0 image_live=0`、`ENDURANCE_200_C11_PASS rounds=250 ... image_live=0 runtime_clean=1`）。
  - 预期 3（本机完整 `bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`scripts/check-rc-cleanup.sh`、`.mbti` 零漂移与 `.deps/{delta,layout,locus}` 零污染全部通过）：**命中**（独立干净克隆实跑退出码 `0`，耗时 `1m21s`：`native 225/225`、`js 221/221`、`wasm-gc 221/221`、`DOCS_CHECK_PASS docs=4 links=55 scanned_files=149 root_pub=1 app_leaks=0`、`RC_CLEANUP_SELF_TEST_PASS cases=17 negative_rejected=14 positive_passed=3`、`RC_CLEANUP_PASS files=39 audited_structs=25 closure_enums=2 violations=0 unknown=0`、`MACOS_HOST_PASS tests=74`、`MACOS_DEMO_SMOKE_PASS` ×2 均含 `image_draws=1 image_live=0`、`WINDOWS_STATIC_OK`；`update-mbti.sh` 后 `git diff --exit-code` 为空；三上游 `dirty=0`）。
  - 投入估算核对：工作者预计 `12–18 min` / 实测 `~16 min`（命中）；验收者预计 `4–6 min` / 实测 `~4 min`（命中）。
- **对抗性代码审查核对**：逐项审查 `87250a9..627047b` 全部 16 个变更文件，核查 `src/app/session.mbt`（`patch_count > 0` 路径复制快照同步存活 `scroll_views`、`dispatch_event_only` 单一 `KeyEvent` 入口重置/写入 `last_key_handled` 且 `render_frame_wire` 保留状态与销毁清零）、`src/spine_native/{spine_native.mbt,spine_stub.c,spine_abi.h}`（`register_app_root` 委托 `registry.desktop` 零新增闭包字段、`window_create_app*` 优先注册根且保留内置根 `0..4` 与 `custom_app_root` 回退、`WindowConfig` 构造期清洗、`copy_mb_string_to_u16_buf_no_split_surrogate` 防拆代理对截断与 772B UTF-8 无截断编码、`#borrow(title)` 仅同步拷贝不逃逸、全新增导出含重入/负数/过期句柄防线）、`platforms/shared/{prism_spine_bridge.c,test_c11_roundtrip.c}`（6 路过期句柄 `stale_handle_rejects` 递增与 5 路重入拒绝实测）及 `scripts/test-native-hosts.sh`（macOS/Linux `nm` 与 Windows `dumpbin` 100% 动态符号审计，草稿 PR `#13` `ubuntu-latest` 已先期通过），未发现实现缺陷或验证缺口。
- **本轮预期与预计投入**：
  - 预期 1：本机完整 `bash scripts/ci.sh` 与 `bash scripts/check-docs.sh` 零警告通过，macOS 宿主套件新增单调时钟空闲唤醒防 16ms 提前弹出/等待期零空报文/平滑滚动收敛与外部配置透传回归全绿，`prism_demo_app` 双烟测通过且终态零泄漏。
  - 预期 2：草稿 PR `#13` 对应最新提交的 GitHub Actions `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台 CI 全部绿灯，Windows 日志实证单调时钟联动、AltGr 快捷键命中抑制 `WM_CHAR`（对比未绑定 AltGr 放行）与 `prism_demo_app.exe` 双烟测通过且 `d2d_bitmap_live=0`、`image_live=0`。
  - 预期 3：`scripts/check-rc-cleanup.sh`、`moon fmt --check`、`.mbti` 零漂移与 `.deps/{delta,layout,locus}` 零污染全部通过，且 `M-02` 标为 `待审`。
  - 预计投入：工作者 `18–28 min`（含远端三平台 CI 等待），验收者 `5–8 min`。
- **偏离说明**：无。
- **证据位置**：
  - 提交 `627047bc3bbf030f4078fb69e90981a5554fe16a`（独立临时干净克隆完整复验，退出码 `0`，标志 `ACCEPTANCE_C3_CLEAN_CLONE_ALL_OK`，`moonbit_init=1`，`48/48` 导出符号齐全）
  - `docs/prism-image-api-and-external-app/prism-image-api-and-external-app-acceptance.md`
  - `docs/prism-image-api-and-external-app/prism-image-api-and-external-app.md`
- **用量**：无（执行环境未暴露精确 token 计数）
- **活动墙钟**：~4 min
- **下一步**：交主 agent 派发新工作者执行 `M-02.2`。

## 派发 M-02.2 · 主 agent

- **模型与强度**：Gemini 4 Neon / High
- **结论**：第 3 圈验收结论为「接受」（`M-02.1` 三条预期全部命中，0 缺陷，`cycle: 3/8`）。核对状态头与验收记录一致，派发新工作者执行 `M-02.2`（macOS/Windows 原生 VSync 时钟联动、Windows AltGr 快捷键抑制、启动器初始窗口配置透传与三平台 CI 回归）。
- **派发对象与模型**：工作者（`M-02.2`，Gemini 4 Neon / High）
- **证据位置**：`docs/prism-image-api-and-external-app/prism-image-api-and-external-app-acceptance.md`
- **用量**：无
- **活动墙钟**：<1 min
- **下一步**：等待工作者完成 `M-02.2` 检查点提交、草稿 PR `#13` 三平台 CI 实测与工作者提案，随后派发第 4 圈验收者。

## M-02.2 · 工作者

- **模型与强度**：Gemini 4 Neon / High
- **结论**：完成 `M-02.2`（macOS/Windows 单调时钟输入唤醒同步与 VSync 跳过空帧/0Hz 空闲收敛、Windows `AltGr` 已消费快捷键抑制后续 `WM_CHAR` 及全退出路径清零、双端启动器 `prism_query_initial_window_config` 透传与 CLI 优先级覆盖及 `N-04` 非工作台根烟测兼容、双端新增 5 项原生回归及 `scripts/test-native-hosts.sh` `INIT_COUNT` 修复），检查点提交 `81ef505190b2e97cb700240dfd040a65b017a788` 已推送至 `origin prism-image-api-and-external-app` 并经草稿 PR `#13`（Run `50083364446`）三平台全绿验证；已将 `M-02` 标为 `待审` 交第 4 圈验收者复验。
- **上一轮预期核对**：工作者不判定自身成果，交第 4 圈验收者独立核对。
- **本轮预期与预计投入**：验收者在 `81ef505190b2e97cb700240dfd040a65b017a788` 独立干净克隆上复验 `M-02` 全部命令及 PR `#13` Run `50083364446` 三平台 CI 结果，确认 `M-02` 达成后推进至 `M-03.1`（预计验收者 `5–8 min`）。
- **偏离说明**：无。
- **证据位置**：
  - 提交 `403e86b2d12831d88315b49eff547b81cc915389`、`eb9dbc691cfc5ccc027c49752d1f5412361f27e0`、`81ef505190b2e97cb700240dfd040a65b017a788`
  - 草稿 PR `#13`（Run `50083364446`：`windows-latest` pass `4m33s` / `macos-latest` pass `3m52s` / `ubuntu-latest` pass `2m28s`）
  - `docs/prism-image-api-and-external-app/evidence/cycle-4/local-ci.log`
  - `docs/prism-image-api-and-external-app/evidence/cycle-4/local-check-docs.log`
  - `docs/prism-image-api-and-external-app/evidence/cycle-4/pr13-run.txt`
  - `docs/prism-image-api-and-external-app/evidence/cycle-4/pr13-checks.txt`
  - `docs/prism-image-api-and-external-app/evidence/cycle-4/pr13-win-macos-summary.txt`
  - `docs/prism-image-api-and-external-app/prism-image-api-and-external-app-acceptance.md`（「工作者提案」段）
- **用量**：无（执行环境未暴露精确 token 计数）
- **活动墙钟**：~41 min（含 3 轮远端三平台 CI 等待）
- **下一步**：交主 agent 派发第 4 圈验收者复验 `M-02`（`M-02.2`）。

## 派发第 4 圈验收 · 主 agent

- **模型与强度**：Gemini 4 Neon / High
- **结论**：核对 `M-02.2` 工作者已留检查点提交 `81ef505190b2e97cb700240dfd040a65b017a788`（已推送至 `origin prism-image-api-and-external-app`，草稿 PR `#13` Run `50083364446` 三平台全绿）与完整「工作者提案」，并将 `M-02` 标为 `待审`；派发第 4 圈独立验收者进行 `M-02` 完整里程碑复验。
- **派发对象与模型**：验收者（第 4 圈，Gemini 4 Neon / High）
- **证据位置**：`docs/prism-image-api-and-external-app/prism-image-api-and-external-app-acceptance.md`
- **用量**：无
- **活动墙钟**：<1 min
- **下一步**：等待第 4 圈验收结论。

## 第 4 圈验收 · 验收者

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`接受`（`M-02.2` 检查点提交 `81ef505190b2e97cb700240dfd040a65b017a788` 独立临时干净克隆全量复验与草稿 PR `#13` Run `50083364446` 三平台远端 CI 核验全部通过，0 实现缺陷、0 验证缺口；`M-02` 由 `待审` 更新为 `已完成`，`milestones: 2/4`，`risks: 3/4`，`progress: milestones_remaining(down): 4, 4, 3, 3, 2`，`current-milestone: M-03`，`cycle: 4/8`，接受工作者提案推进至 `M-03.1`）。
- **上一轮预期核对**：
  - 预期 1（本机完整 `bash scripts/ci.sh` 与 `bash scripts/check-docs.sh` 零警告通过，macOS 宿主套件新增单调时钟空闲唤醒防 16ms 提前弹出/等待期零空报文/平滑滚动收敛与外部配置透传回归全绿，`prism_demo_app` 双烟测通过且终态零泄漏）：**命中**（独立临时干净克隆实跑退出码 `0`，耗时 `70s`：`native 225/225`、`js 221/221`、`wasm-gc 221/221`、`Archive symbol audit OK: moonbit_init=1 exported=48/48`、`C11_ROUNDTRIP_PASS tests=41` + 250 轮长稳、`MACOS_HOST_PASS tests=76 moonbit_init=1 bytes_rc=7809/7809 ct_live=0 image_live=0 runtime_clean=1` 含 `m02_2_macos_monotonic_clock_tooltip_smooth_scroll_and_idle_convergence (wait_skipped=31, smooth_frames=9, idle_vsync=0)` 与 `m02_2_macos_external_root_and_initial_window_config_passthrough`、`MACOS_DEMO_SMOKE_PASS` ×2 均含 `image_draws=1 image_live=0 ct_live=0 runtime_clean=1`、`WINDOWS_STATIC_OK`）。
  - 预期 2（草稿 PR `#13` 对应最新提交的 GitHub Actions `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台 CI 全部绿灯，Windows 日志实证单调时钟联动、AltGr 快捷键命中抑制 `WM_CHAR` 与 `prism_demo_app.exe` 双烟测通过且 `d2d_bitmap_live=0`、`image_live=0`）：**命中**（独立 `gh pr view 13` / `gh pr checks 13` / `gh run view 50083364446 --job ... --log` 核验：`headRefOid=81ef505190b2e97cb700240dfd040a65b017a788`；`windows-latest` job `154409781230` pass `4m33s`，日志实证 `COFF archive symbol audit OK: moonbit_init=1 exported=48/48`、`m02_2_windows_monotonic_clock_tooltip_smooth_scroll_and_idle_convergence (wait_skipped=31, smooth_frames=9, idle_vsync=0)`、`m02_2_windows_altgr_shortcut_suppresses_wm_char_and_unbound_passes_through (suppressed=2, altgr_dispatched=1, editor='@abc')`、`m02_2_windows_external_root_and_initial_window_config_passthrough`、`WINDOWS_HOST_PASS tests=81 ... dw_live=0 image_live=0 solid_brush_live=0 swapchain_live=0 runtime_clean=1`、`ENDURANCE_200_WINDOWS_PASS ... dw_live=0 image_live=0 d2d_bitmap_live=0 runtime_clean=1`、`WINDOWS_DEMO_SMOKE_PASS` ×2 均含 `image_draws=1 image_live=0`；`macos-latest` job `154409781856` pass `3m52s`；`ubuntu-latest` job `154409781790` pass `2m28s`）。
  - 预期 3（`scripts/check-rc-cleanup.sh`、`moon fmt --check`、`.mbti` 零漂移与 `.deps/{delta,layout,locus}` 零污染全部通过，且 `M-02` 标为 `待审`）：**命中**（独立干净克隆实测 `DOCS_CHECK_PASS docs=4 links=55 scanned_files=149 root_pub=1 app_leaks=0`、`RC_CLEANUP_SELF_TEST_PASS cases=17 negative_rejected=14 positive_passed=3`、`RC_CLEANUP_PASS files=39 audited_structs=25 closure_enums=2 violations=0 unknown=0`、`update-mbti.sh` 后 `git diff --exit-code` 为空、三上游 `git status --short` 均为空、设计文档已标 `M-02` `待审`）。
  - 投入估算核对：工作者预计 `18–28 min` / 实测 `~41 min`（因 3 轮远端三平台 CI 排队与 `TME_LEAVE`/`INIT_COUNT` 修复迭代，纯编码与本机验证约 `18 min`）；验收者预计 `5–8 min` / 实测 `~4 min`（命中）。
- **对抗性代码审查核对**：逐项审查 `627047b..81ef505` 全部 9 个改动文件，遍历 `platforms/{macos,windows}/` 全部 `prism_bridge_window_dispatch_event` / `prism_bridge_window_dispatch_event_only` 调用点（每端恰好 3 处：`dispatch_event`、`dispatch_event_only`、`live_size_or_scale_change`）与焦点变化回调（`windowDidBecomeKey:`/`windowDidResignKey:`、`WM_SETFOCUS`/`WM_KILLFOCUS`），确认全部先调用单调时钟同步、后刷新 `has_active_timers` 并启停 VSync 驱动；核查 `tick_vsync` 空时钟步进跳过 `render_frame_wire` 及真窗 RunLoop/GetMessageW 0Hz 空闲收敛；核查 Windows `WM_KEYDOWN`/`WM_SYSKEYDOWN` -> `prism_bridge_window_last_key_handled` -> `WM_CHAR` 抑制（覆盖 BMP、代理对、未绑定 AltGr `@` 放行与全退出路径清零）；核查双端 `prism_demo_app` 调用 `prism_bridge_query_initial_window_config`（已先调 `prism_bridge_runtime_init()` 满足 `N-04`）、CLI 优先级覆盖与非工作台根烟测兼容，以及 `scripts/test-native-hosts.sh` `INIT_COUNT=1` 修复，未发现实现缺陷或验证缺口。
- **本轮预期与预计投入**：
  - 预期 1：`scripts/gen-external-wrapper.mjs`、`scripts/build-macos-app.sh`、`scripts/build-windows-app.sh` 落地且通过 `bash -n` 与 `scripts/check-docs.sh`（0 私有机路径、0 坏链）；生成器正/负向验证证明其动态覆盖 `src/spine_native/spine_native.mbt` 全部 `#export_name`（`48/48`）并拒绝非法参数。
  - 预期 2：在 `$TMPDIR` 独立外部 `moon.mod` 工程上执行 `scripts/build-macos-app.sh`，成功产出含合法 `Info.plist`（`plutil -lint` 通过）与 `moonbit_init == 1` 单一归档的标准 `.app`，且以 `--smoke-exit-after-frames 2` 启动运行后零超时、零资源泄漏退出（`runtime_clean=1`、`image_live=0`、`ct_live=0`）。
  - 预期 3：本机完整 `bash scripts/ci.sh`、`scripts/check-rc-cleanup.sh`、`moon fmt --check`、`.mbti` 零漂移与 `.deps/{delta,layout,locus}` 零污染全部通过。
  - 预计投入：工作者 `14–22 min`，验收者 `5–8 min`。
- **偏离说明**：无。
- **证据位置**：
  - 提交 `81ef505190b2e97cb700240dfd040a65b017a788`（独立临时干净克隆完整复验，退出码 `0`，标志 `ACCEPTANCE_C4_CLEAN_CLONE_ALL_OK`，`ci_seconds=70`，`moonbit_init=1`，`48/48` 导出符号齐全）
  - 草稿 PR `#13`（`https://github.com/fluxionlab/prism/pull/13`，Run `50083364446`：`windows-latest` job `154409781230` / `macos-latest` job `154409781856` / `ubuntu-latest` job `154409781790` 三平台全绿）
  - `docs/prism-image-api-and-external-app/prism-image-api-and-external-app-acceptance.md`
  - `docs/prism-image-api-and-external-app/prism-image-api-and-external-app.md`
- **用量**：无（执行环境未暴露精确 token 计数）
- **活动墙钟**：~4 min
- **下一步**：交主 agent 派发新工作者执行 `M-03.1`。

## 派发 M-03.1 · 主 agent

- **模型与强度**：Gemini 4 Neon / High
- **结论**：第 4 圈验收结论为「接受」（`M-02` 已完成、`milestones: 2/4`、`cycle: 4/8`，0 缺陷）。核对状态头与验收记录一致，派发新工作者执行 `M-03.1`（薄根包装包生成器 `scripts/gen-external-wrapper.mjs` 与 macOS `.app` / Windows `.exe` 外部打包脚本）。
- **派发对象与模型**：工作者（`M-03.1`，Gemini 4 Neon / High）
- **证据位置**：`docs/prism-image-api-and-external-app/prism-image-api-and-external-app-acceptance.md`
- **用量**：无
- **活动墙钟**：<1 min
- **下一步**：等待工作者完成 `M-03.1` 检查点提交与工作者提案，随后派发第 5 圈验收者。

## M-03.1 · 工作者

- **模型与强度**：Gemini 4 Neon / High
- **结论**：完成 `M-03.1`（单一权威薄根 `foreign_library` 包装包生成器 `scripts/gen-external-wrapper.mjs`、共享符号审计器 `scripts/audit-native-symbols.mjs` 并重构 `scripts/test-native-hosts.sh` 消除多副本漂移、对称接口的 macOS `.app` 打包脚本 `scripts/build-macos-app.sh` 与 Windows `.exe` 打包脚本 `scripts/build-windows-app.sh`，并修复实测暴露的 macOS 真实 `.app` 包启动时 `Prohibited -> Regular` 异步隐藏窗口导致 `CADisplayLink` 停摆缺陷 `platforms/macos/prism_macos_host.m`），检查点提交 `3e385264832ed8f32072e4b7e3830e56932fcba5` 已推送至 `origin prism-image-api-and-external-app`；`M-03` 保持 `开放` 交第 5 圈验收者复验。
- **上一轮预期核对**：工作者不判定自身成果，交第 5 圈验收者独立核对。
- **本轮预期与预计投入**：验收者在 `3e385264832ed8f32072e4b7e3830e56932fcba5` 独立干净克隆上复验 `M-03.1` 全部 4 项不变量、生成器与符号审计器正负向自测、`$TMPDIR` 独立外部 `moon.mod` 执行 `scripts/build-macos-app.sh` 产出 `.app`（`plutil -lint` + `--smoke-exit-after-frames 2`）及全量 `scripts/ci.sh` 与 `scripts/check-docs.sh` 通过，推进至 `M-03.2`（预计验收者 `5–8 min`）。
- **偏离说明**：无。
- **证据位置**：
  - 提交 `3e385264832ed8f32072e4b7e3830e56932fcba5`
  - `docs/prism-image-api-and-external-app/evidence/cycle-5/gen-and-audit-selftest.log`
  - `docs/prism-image-api-and-external-app/evidence/cycle-5/macos-external-slice.log`
  - `docs/prism-image-api-and-external-app/evidence/cycle-5/ci.log`
  - `docs/prism-image-api-and-external-app/prism-image-api-and-external-app-acceptance.md`（「工作者提案」段）
- **用量**：无（执行环境未暴露精确 token 计数）
- **活动墙钟**：~15 min
- **下一步**：交主 agent 派发第 5 圈验收者复验 `M-03.1`。

## 派发第 5 圈验收 · 主 agent

- **模型与强度**：Gemini 4 Neon / High
- **结论**：核对 `M-03.1` 工作者已留检查点提交 `3e385264832ed8f32072e4b7e3830e56932fcba5`（已推至 `origin prism-image-api-and-external-app`）与完整「工作者提案」，派发第 5 圈独立验收者复验。
- **派发对象与模型**：验收者（第 5 圈，Gemini 4 Neon / High）
- **证据位置**：`docs/prism-image-api-and-external-app/prism-image-api-and-external-app-acceptance.md`
- **用量**：无
- **活动墙钟**：<1 min
- **下一步**：等待第 5 圈验收结论。

## 第 5 圈验收 · 验收者

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`不接受`（在 `3e385264832ed8f32072e4b7e3830e56932fcba5` 独立临时干净克隆上发现阻塞性实现与验证体系缺陷 `DEF-01`：`scripts/gen-external-wrapper.mjs` 与 `scripts/audit-native-symbols.mjs` 的 ESM 直接 CLI 入口守卫未解析符号链接，导致在 macOS `mktemp -d` `/var/folders/...` 与 `/tmp/...` 干净克隆或任何符号链接路径上执行时静默跳过 `main()` 并以退出码 `0`、空 stdout 返回——既使 `scripts/build-macos-app.sh` 直接崩溃（`rc=1`），更使 `scripts/test-native-hosts.sh` 与打包脚本的符号表审计门禁静默放过所有缺失符号与重复 `moonbit_init`；`M-03` 保持 `开放`，`cycle: 5/8`，`progress: milestones_remaining(down): 4, 4, 3, 3, 2, 2`，`next-step` 保持指向 `M-03.1` 交主 agent 续用同一工作者修复 `DEF-01`）。
- **缺陷检索行**：
  - 缺陷 | REQ-05 / C-02 / 固定约束 4 | 失败通道丢失·scripts | Node ESM CLI 入口经由符号链接路径（macOS `/tmp`、`$TMPDIR` `/var/folders/...`、`mktemp -d` 干净克隆）调用及 shell 调用方未校验审计输出非空 | DEF-01（阻塞，A 类验证体系缺陷，已复现，交同一步修复） | 独立干净克隆 `3e385264832ed8f32072e4b7e3830e56932fcba5` 实测（空符号文件 `audit-native-symbols.mjs` 返回 `rc=0 out=''`，`build-macos-app.sh` 返回 `rc=1`）
- **上一轮预期核对**：
  - 预期 1（脚本落地、`bash -n`、`check-docs.sh`、生成器正负向验证覆盖 `48/48` 并拒绝非法参数）：**未命中**（`bash -n`、`check-docs.sh` 及真实物理路径下 ESM 导入解析 `48/48` 与 8 项负例均通过，但经 `/tmp/...` 或 `mktemp -d` `/var/folders/...` 符号链接路径以 CLI 调用 `gen-external-wrapper.mjs` 与 `audit-native-symbols.mjs` 均静默返回 `rc=0`、空输出，非法参数与空符号文件均被静默放过——`DEF-01`）。
  - 预期 2（`$TMPDIR` 独立外部 `moon.mod` 执行 `scripts/build-macos-app.sh` 产出 `.app`、`plutil -lint` 通过、`moonbit_init=1`、`--smoke-exit-after-frames 2` 零超时零泄漏）：**未命中**（真实物理路径干净克隆上带空格多包工程 `--init-fn` 与 `--root-fn` 双模式均通过且输出 `MACOS_DEMO_SMOKE_PASS`、`appearance=2`、`image_draws=1`、`image_live=0`、`runtime_clean=1`、`moonbit_init=1`，但在未做 `pwd -P` 的标准 macOS `mktemp -d` 干净克隆上调用 `build-macos-app.sh` 直接以 `rc=1` 失败——`DEF-01`）。
  - 预期 3（本机完整 `bash scripts/ci.sh`、`scripts/check-rc-cleanup.sh`、`moon fmt --check`、`.mbti` 零漂移与 `.deps/{delta,layout,locus}` 零污染）：**未命中**（真实物理路径干净克隆上 `bash scripts/ci.sh`、`check-docs.sh`、`check-rc-cleanup.sh`、`update-mbti.sh` 零漂移、三上游零污染及 PR `#13` 三平台 CI 全部通过，但经符号链接路径调用的 `test-native-hosts.sh` 中 `audit-native-symbols.mjs` 静默返回空串且退出 `0`，导致符号审计门禁失效——`DEF-01`）。
  - 投入估算核对：工作者预计 `14–22 min` / 实测 `~15 min`（用时在区间内但主要预期因 `DEF-01` 未命中）；验收者预计 `5–8 min` / 实测 `~6 min`。
- **对抗性代码审查核对**：审查 `81ef505..3e38526` 全部 6 个文件，命中 `DEF-01`（`gen-external-wrapper.mjs:723-726` 与 `audit-native-symbols.mjs:166-169` 的 `import.meta.url === pathToFileURL(path.resolve(process.argv[1])).href` 在符号链接路径下静默跳过 `main()`，及三处 shell 调用方 `pwd` 与空输出未校验）；除 `DEF-01` 外，`parseSpineNativeExports`、`auditNativeSymbols` API 层、`build-macos-app.sh` / `build-windows-app.sh` 参数与 MSVC 编译链接对齐、`platforms/macos/prism_macos_host.m` 激活策略修复均核查无其它缺陷。
- **本轮预期与预计投入**：
  - 预期 1：在 macOS 符号链接路径（`/tmp/...`、`mktemp -d` `/var/folders/...` 干净克隆与脚本 symlink）直接调用 `scripts/gen-external-wrapper.mjs` 与 `scripts/audit-native-symbols.mjs`，正例产出预期文件/摘要，负例（含空符号文件与非法 CLI 参数）100% 非零退出，无任何静默 `rc=0`。
  - 预期 2：在未做 `pwd -P` 的 `mktemp -d` 干净克隆上运行 `scripts/build-macos-app.sh` 打包独立外部 `moon.mod`，成功产出通过 `plutil -lint` 与 `--smoke-exit-after-frames 2` 的标准 `.app`。
  - 预期 3：全部调用方（`test-native-hosts.sh`、`build-macos-app.sh`、`build-windows-app.sh`）通过 `bash -n` 且包含审计输出格式校验，`bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`.mbti` 零漂移与三上游零污染全部通过。
  - 预计投入：工作者 `6–10 min`，验收者 `4–6 min`。
- **偏离说明**：无。
- **证据位置**：
  - 提交 `3e385264832ed8f32072e4b7e3830e56932fcba5`（符号链接干净克隆复现：`CLONE_SYMLINK=/var/folders/.../prism-accept-c5-sym-WsMalj` 上 `CORRUPTED_AUDIT_VIA_TMPDIR: rc=0 out=''`、`BUILD_MACOS_APP_VIA_TMPDIR: rc=1`；物理路径干净克隆复验：`ADV_GEN_AND_AUDIT_PASS`、`EXTERNAL_REALPATH_ALL_OK`、`ACCEPTANCE_REALPATH_SUITE_OK`）
  - `docs/prism-image-api-and-external-app/prism-image-api-and-external-app-acceptance.md`
  - `docs/prism-image-api-and-external-app/prism-image-api-and-external-app.md`
- **用量**：无（执行环境未暴露精确 token 计数）
- **活动墙钟**：~6 min
- **下一步**：交主 agent 续用同一工作者修复 `DEF-01` 并提交检查点后，派发第 6 圈验收者复验。

## 续用 M-03.1（第 1 次续用） · 主 agent

- **模型与强度**：Gemini 4 Neon / High
- **结论**：第 5 圈验收结论为「不接受」（命中阻塞缺陷 `DEF-01`：ESM CLI 入口守卫未解析符号链接导致 `/tmp` 与 `mktemp -d` `$TMPDIR` 干净克隆下静默跳过 `main()`，且 shell 调用方未对审计输出做非空格式断言；其余已验证功能无缺陷）。按协议续用同一 `M-03.1` 工作者（第 1 次续用）修复 `DEF-01` 并补全回归证据，不重做已接受部分。
- **派发对象与模型**：续用工作者 `M-03.1`（conversationId `7f4f2e9d-d922-4e11-82d3-0d849505e971`，Gemini 4 Neon / High）
- **证据位置**：`docs/prism-image-api-and-external-app/prism-image-api-and-external-app-acceptance.md`
- **用量**：无
- **活动墙钟**：<1 min
- **下一步**：等待续用工作者完成 `DEF-01` 修复检查点提交与提案，随后派发第 6 圈验收者。

## M-03.1（续用修复 DEF-01） · 工作者

- **模型与强度**：Gemini 4 Neon / High
- **结论**：完成 `DEF-01` 结构性修复（抽取单一权威 `isDirectCliExecution` 以 `fs.realpathSync.native` + 大小写归一化判定 ESM CLI 直接执行，消除 `gen-external-wrapper.mjs` 与 `audit-native-symbols.mjs` 两处脆性 `path.resolve` 副本；全部 3 处 shell 调用方 `test-native-hosts.sh`、`build-macos-app.sh`、`build-windows-app.sh` 统一改用 `pwd -P` 并新增审计非空格式强校验与生成器产物校验，移除 `build-windows-app.sh` `>/dev/null` 吞输出），检查点提交 `6c441d36af98de2574b270342df4bb2a9cd1a48e` 已推送至 `origin prism-image-api-and-external-app`；`M-03` 保持 `开放` 交第 6 圈验收者复验。
- **上一轮预期核对**：工作者不判定自身成果，交第 6 圈验收者独立核对。
- **本轮预期与预计投入**：验收者在 `6c441d36af98de2574b270342df4bb2a9cd1a48e` 未做 `pwd -P` 的 `mktemp -d` / `/tmp` 干净克隆与脚本 symlink 上复验 `DEF-01` 闭合、`build-macos-app.sh` 产出 `.app` 烟测与全量 `scripts/ci.sh` 通过，推进至 `M-03.2`（预计验收者 `4–6 min`）。
- **偏离说明**：无。
- **证据位置**：
  - 提交 `6c441d36af98de2574b270342df4bb2a9cd1a48e`
  - `docs/prism-image-api-and-external-app/evidence/cycle-6/def01-before.log`（先红复现）
  - `docs/prism-image-api-and-external-app/evidence/cycle-6/def01-after.log`（后绿全过）
  - `docs/prism-image-api-and-external-app/evidence/cycle-6/ci.log`（完整 `scripts/ci.sh` 53s 全绿）
  - `docs/prism-image-api-and-external-app/prism-image-api-and-external-app-acceptance.md`（「工作者提案」段）
- **用量**：无（执行环境未暴露精确 token 计数）
- **活动墙钟**：~5 min
- **下一步**：交主 agent 派发第 6 圈验收者复验 `M-03.1`（`DEF-01` 修复）。

## 派发第 6 圈验收 · 主 agent

- **模型与强度**：Gemini 4 Neon / High
- **结论**：核对 `M-03.1` 续用工作者已留 `DEF-01` 修复提交 `6c441d36af98de2574b270342df4bb2a9cd1a48e`（已推送至 `origin prism-image-api-and-external-app`）、完整先红后绿证据与「工作者提案」，派发第 6 圈独立验收者复验。
- **派发对象与模型**：验收者（第 6 圈，Gemini 4 Neon / High）
- **证据位置**：`docs/prism-image-api-and-external-app/prism-image-api-and-external-app-acceptance.md`
- **用量**：无
- **活动墙钟**：<1 min
- **下一步**：等待第 6 圈验收结论。

## 第 6 圈验收 · 验收者

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`接受`（`M-03.1` 修复提交 `6c441d36af98de2574b270342df4bb2a9cd1a48e` 在未做 `pwd -P` 的独立符号链接干净克隆上全量复验通过，`DEF-01` 正式闭合，0 新增实现缺陷、0 验证缺口；`M-03` 按计划保持 `开放`，`cycle: 6/8`，`progress: milestones_remaining(down): 4, 4, 3, 3, 2, 2, 2`，接受工作者提案推进至 `M-03.2`）。
- **缺陷检索行**：
  - 缺陷 | REQ-05 / C-02 / 固定约束 4 | 失败通道丢失·scripts | Node ESM CLI 入口经由符号链接路径（macOS `/tmp`、`$TMPDIR` `/var/folders/...`、脚本 symlink）调用及 shell 调用方未校验审计输出非空 | DEF-01（已闭合） | 提交 `6c441d36af98de2574b270342df4bb2a9cd1a48e`（独立干净克隆 6 路 symlink + 空格 + 大小写变体 + ESM import + 完整 `scripts/ci.sh` 全绿）
- **上一轮预期核对**：
  - 预期 1（在 macOS 符号链接路径 `/tmp/...`、`mktemp -d` `/var/folders/...` 干净克隆与脚本 symlink 直接调用 `scripts/gen-external-wrapper.mjs` 与 `scripts/audit-native-symbols.mjs`，正例产出预期文件/摘要，负例含空符号文件与非法 CLI 参数 100% 非零退出无静默 `rc=0`）：**命中**（独立干净克隆 `6c441d3` 实测覆盖 `/var/folders/...` symlink、`/tmp/.../repo link` 含空格 symlink、直接文件 symlink、链式 symlink、大小写目录变体 `SCRIPTS/`、相对路径 `./scripts/...` 及独立 `importer.mjs` ESM 导入：全部正例输出 `moonbit_init=1 exported=48/48`、`moonbit_init=1`、`help_len=1462`；全部负例空/缺符号/重复 `moonbit_init`/不存在文件/非法参数 100% 非零退出；模块导入不触发 `main()`）。
  - 预期 2（在未做 `pwd -P` 的 `mktemp -d` 干净克隆上运行 `scripts/build-macos-app.sh` 打包独立外部 `moon.mod`，成功产出通过 `plutil -lint` 与 `--smoke-exit-after-frames 2` 的标准 `.app`）：**命中**（独立干净克隆实测两路打包均通过：未规范 `/var/folders/...` 干净克隆执行 `--init-fn` + `WindowAppearance::Dark` 产出 `AcceptExtOne.app`，`/tmp/.../repo link` 含空格路径执行 `--root-fn` 产出 `AcceptExtTwo.app`，均输出 `WRAPPER_GEN_OK exports=48`、`Archive symbol audit OK: moonbit_init=1 exported=48/48`、`Final binary symbol audit OK: moonbit_init=1`、`Info.plist: OK` 与 `MACOS_DEMO_SMOKE_PASS frames=2 timed_out=0 appearance=2/0 moonbit_init=1 image_draws=1 image_live=0 ct_live=0 runtime_clean=1`）。
  - 预期 3（全部调用方 `test-native-hosts.sh`、`build-macos-app.sh`、`build-windows-app.sh` 通过 `bash -n` 且包含审计输出格式校验，`bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`.mbti` 零漂移与三上游零污染全部通过）：**命中**（`bash -n` 通过；对抗测试 `assert_archive_audit_output` 与 `assert_init_only_audit_output` 确认拒绝空串/数量不匹配/零导出/非预期 `moonbit_init`/尾缀垃圾；在未规范 `/var/folders/...` 干净克隆上完整执行 `bash scripts/ci.sh` 耗时 `71s` 全绿：`DOCS_CHECK_PASS docs=4 links=55 scanned_files=153 root_pub=1 app_leaks=0`、`RC_CLEANUP_SELF_TEST_PASS cases=17`、`RC_CLEANUP_PASS files=39 violations=0 unknown=0`、`native 225/225`、`js 221/221`、`wasm-gc 221/221`、`Archive symbol audit OK: moonbit_init=1 exported=48/48`、`C11_ROUNDTRIP_PASS tests=41` + 250 轮、`MACOS_HOST_PASS tests=76` + 200 轮 + `MACOS_DEMO_SMOKE_PASS` ×2、`WINDOWS_STATIC_OK`；`update-mbti.sh` 零漂移；三上游 `dirty=0`）。
  - 投入估算核对：工作者预计 `6–10 min` / 实测 `~5 min`（命中）；验收者预计 `4–6 min` / 实测 `~5 min`（命中）。
- **对抗性代码审查与远端 CI 观察**：
  - 逐行审查 `3e38526..6c441d3` 全部 5 个脚本变更，全仓检索 `scripts/` 与 `prompt/` 确认 `isDirectCliExecution` 为单一权威且无遗漏副本；`test-native-hosts.sh`、`build-macos-app.sh`、`build-windows-app.sh` 全部改用 `pwd -P` 并具备非空格式断言与生成产物校验。
  - 核查草稿 PR `#13` Run `50091817570`（`6c441d3`）：`ubuntu-latest`（`Archive symbol audit OK: moonbit_init=1 exported=48/48`、`C11_ROUNDTRIP_PASS tests=41`）与 `windows-latest`（`Windows COFF archive symbol audit OK: moonbit_init=1 exported=48/48`、`WINDOWS_HOST_PASS tests=81`、`WINDOWS_DEMO_SMOKE_PASS` ×2）均通过，验证 `assert_archive_audit_output` 在 Windows Git Bash 下无 CRLF 问题；`macos-latest`（Job `154439734102`）出现一次范围外主干既有测试时序竞态（`platforms/macos/test_macos_host.m:9705-9706`，由基线 `e8ed18a` 的 `PrismTestM022TimerHelper` `mode == 2` 在 `step == 2` 无条件清除故障引起，`6c441d3` 未触碰 `platforms/`，按概念 8 记为范围外非阻塞项备查）。
- **本轮预期与预计投入**：
  - 预期 1：`scripts/test-external-app.sh` 落地并接入 `scripts/test-native-hosts.sh`，独立干净克隆执行完整 `bash scripts/ci.sh`（自动运行 `$TMPDIR` 独立多包 `moon.mod` 消费者测试并验证 `.app` 打包/烟测/图像像素/延迟 Tooltip/滚轮多行编辑器/原生菜单/零泄漏）与 `bash scripts/check-docs.sh` 零警告通过。
  - 预期 2：草稿 PR `#13` 对应最新检查点提交的 GitHub Actions `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台 CI 全部绿灯，三平台日志明确实证仓库外多包 `moon.mod` 消费者测试与 `scripts/build-windows-app.sh` `.exe` 打包烟测均真实执行通过，满足退休 `R-03` 条件。
  - 预期 3：`scripts/check-rc-cleanup.sh`、`moon fmt --check`、`.mbti` 零漂移与 `.deps/{delta,layout,locus}` 零污染全部通过，且 `M-03` 标为 `待审`。
  - 预计投入：工作者 `20–32 min`（含远端三平台 CI 等待），验收者 `5–8 min`。
- **偏离说明**：无。
- **证据位置**：
  - 提交 `6c441d36af98de2574b270342df4bb2a9cd1a48e`（独立符号链接干净克隆复验：`BASH_SYNTAX_OK`、`IMPORT_AND_FIXTURE_OK`、`AUDIT_INV_PASS` ×5、`AUDIT_REL_PASS`、`GEN_INV_PASS` ×4、`BASH_ASSERT_HELPERS_OK`、双 `.app` 打包与烟测通过、完整 `scripts/ci.sh` `71s`、`UPSTREAMS_CLEAN_OK`、`ACCEPTANCE_C6_CLEAN_CLONE_ALL_OK`）
  - PR `#13` Run `50091817570`（`ubuntu-latest` Job `154439733223` pass、`windows-latest` Job `154439734030` pass、`macos-latest` Job `154439734102` 基线既有竞态记录）
  - `docs/prism-image-api-and-external-app/prism-image-api-and-external-app-acceptance.md`
  - `docs/prism-image-api-and-external-app/prism-image-api-and-external-app.md`
- **用量**：无（执行环境未暴露精确 token 计数）
- **活动墙钟**：~5 min
- **下一步**：交主 agent 派发新工作者执行 `M-03.2`。

## 派发 M-03.2 · 主 agent

- **模型与强度**：Gemini 4 Neon / High
- **结论**：第 6 圈验收结论为「接受」（`DEF-01` 正式闭合，`M-03.1` 全部预期命中，`cycle: 6/8`）。核对状态头与验收记录一致，派发新工作者执行 `M-03.2`（落地 `$TMPDIR` 独立多包 `moon.mod` 消费者集成测试并接入三平台 CI 全绿以退休 `R-03`、标 `M-03` 为 `待审`）。
- **派发对象与模型**：工作者（`M-03.2`，Gemini 4 Neon / High）
- **证据位置**：`docs/prism-image-api-and-external-app/prism-image-api-and-external-app-acceptance.md`
- **用量**：无
- **活动墙钟**：<1 min
- **下一步**：等待工作者完成 `M-03.2` 检查点提交、草稿 PR `#13` 三平台 CI 全绿与工作者提案，随后派发第 7 圈验收者。

## M-03.2 · 工作者

- **模型与强度**：Gemini 4 Neon / High
- **结论**：完成 `M-03.2`（落地仓库外 `$TMPDIR` 独立 3 子包 `moon.mod` 消费者端到端集成测试 `scripts/test-external-app.sh` 并接入 `scripts/test-native-hosts.sh`，覆盖公共外部根注册 + 初始 `WindowConfig` 透传、RGBA8 + PNG 编码字节 + 本地 PNG 文件 3 路图像像素回读、500ms 延迟 `Tooltip`、可滚轮 24 行 `TextEditorView`、原生 `MenuBar` 及三平台全零泄漏与 `.app`/`.exe` 打包烟测），检查点提交 `ec8c3337ce33ac44e89421b146f5279118378e59` 已推送至 `origin prism-image-api-and-external-app` 并经草稿 PR `#13` Run `50096134031` 三平台全绿验证；已将 `M-03` 标为 `待审` 交第 7 圈验收者复验。
- **上一轮预期核对**：工作者不判定自身成果，交第 7 圈验收者独立核对。
- **本轮预期与预计投入**：验收者在 `ec8c3337ce33ac44e89421b146f5279118378e59` 独立干净克隆上复验 `M-03` 全部契约 `C-02`、本机全量 `scripts/ci.sh` 与 PR `#13` Run `50096134031` 三平台远端日志，确认 `M-03` 达成并退休 `R-03`，推进至 `M-04.1`（预计验收者 `5–8 min`）。
- **偏离说明**：无。
- **证据位置**：
  - 提交 `ec8c3337ce33ac44e89421b146f5279118378e59`
  - 草稿 PR `#13` Run `50096134031`（`ubuntu-latest` Job `154455300057` `2m53s` pass / `macos-latest` Job `154455299918` `5m8s` pass / `windows-latest` Job `154455299261` `4m11s` pass）
  - `docs/prism-image-api-and-external-app/evidence/cycle-7/local-ci-head.log`
  - `docs/prism-image-api-and-external-app/evidence/cycle-7/check-docs-head.log`
  - `docs/prism-image-api-and-external-app/evidence/cycle-7/pr13-three-platform-summary.txt`
  - `docs/prism-image-api-and-external-app/prism-image-api-and-external-app-acceptance.md`（「工作者提案」段）
- **用量**：无（执行环境未暴露精确 token 计数）
- **活动墙钟**：~24 min（含 ~10 min 远端三平台 CI 等待）
- **下一步**：交主 agent 派发第 7 圈验收者复验 `M-03`（`M-03.2`）。

## 派发第 7 圈验收 · 主 agent

- **模型与强度**：Gemini 4 Neon / High
- **结论**：核对 `M-03.2` 工作者已留检查点提交 `ec8c3337ce33ac44e89421b146f5279118378e59`（已推送至 `origin prism-image-api-and-external-app`，草稿 PR `#13` Run `50096134031` 三平台全绿）与完整「工作者提案」，并将 `M-03` 标为 `待审`；派发第 7 圈独立验收者完整复验 `M-03` 与 `R-03` 退休条件。
- **派发对象与模型**：验收者（第 7 圈，Gemini 4 Neon / High）
- **证据位置**：`docs/prism-image-api-and-external-app/prism-image-api-and-external-app-acceptance.md`
- **用量**：无
- **活动墙钟**：<1 min
- **下一步**：等待第 7 圈验收结论。


## 第 7 圈验收 · 验收者

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`接受`（`M-03.2` 检查点提交 `ec8c3337ce33ac44e89421b146f5279118378e59` 在未做 `pwd -P` 的独立符号链接干净克隆及 PR `#13` Run `50096134031` 三平台远端 CI 上全量复验通过，0 实现缺陷、0 验证缺口；`M-03` 由 `待审` 更新为 `已完成`，`R-03` 正式退休，`milestones: 3/4`，`risks: 4/4`，`progress: milestones_remaining(down): 4, 4, 3, 3, 2, 2, 2, 1`，`current-milestone: M-04`，`cycle: 7/8`，接受工作者提案推进至最终里程碑 `M-04.1`）。
- **上一轮预期核对**：
  - 预期 1（`scripts/test-external-app.sh` 落地并接入 `scripts/test-native-hosts.sh`，独立干净克隆运行完整 `bash scripts/ci.sh` 与 `bash scripts/check-docs.sh` 零警告通过）：**命中**（独立 symlink 干净克隆 `/var/folders/.../prism-accept-c7-24LNoj` 实跑通过：`BASH_SYNTAX_AND_EXEC_OK`、`ADVERSARIAL_EXT_APP_CLI_OK` 实证仓内 `PRISM_EXTERNAL_APP_TMPDIR` 拒绝 `rc=1` 与 `--bogus-flag` 拒绝 `rc=2`；完整 `bash scripts/ci.sh` 耗时 `95s` 全绿，输出 `DOCS_CHECK_PASS docs=4 links=55 scanned_files=154 root_pub=1 app_leaks=0`、`RC_CLEANUP_PASS files=39 audited_structs=25 closure_enums=2 violations=0 unknown=0`、`native 225/225`、`js 221/221`、`wasm-gc 221/221`、`C11_ROUNDTRIP_PASS tests=41` + 250 轮、`MACOS_HOST_PASS tests=76` + 200 轮 + `MACOS_DEMO_SMOKE_PASS` ×2、`WINDOWS_STATIC_OK`、`EXTERNAL_CONSUMER_SCAFFOLD_OK pkgs=3`、`WRAPPER_GEN_OK exports=48`、`External consumer archive audit OK: moonbit_init=1 exported=48/48`、`EXTERNAL_APP_C11_PASS images=3 draw_image_ops=3 tooltip_500ms=1 editor_scroll_delta=48.0 menu_cmd=1`、`MACOS_APP_BUNDLE_OK`、`MACOS_DEMO_SMOKE_PASS` `image_draws=3 appearance=2 runtime_clean=1`、`EXTERNAL_APP_MACOS_PASS images=3 pixels_ok=1 tooltip_500ms=1 editor_scroll_delta=48.0 ed_diff=24706 menu_cmd=1` 全零泄漏、`EXTERNAL_APP_INTEGRATION_PASS os=Darwin moonbit_init=1 exported=48/48`；`TEMP_CLEANUP_OK` 零临时目录残留）。
  - 预期 2（草稿 PR `#13` 最新检查点提交 `ec8c3337ce33ac44e89421b146f5279118378e59` 的 `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台 CI 全绿，三平台日志实证外部多包消费者测试与 Windows `build-windows-app.sh` `.exe` 打包烟测均真实执行通过，满足退休 `R-03` 条件）：**命中**（独立 `gh pr view 13` / `gh pr checks 13` / `gh run view 50096134031 --job ... --log` 核验：`headRefOid=ec8c3337ce33ac44e89421b146f5279118378e59`；`ubuntu-latest` Job `154455300057` pass `2m53s` 含 `EXTERNAL_APP_C11_PASS` 与 `EXTERNAL_APP_INTEGRATION_PASS os=Linux moonbit_init=1 exported=48/48`；`macos-latest` Job `154455299918` pass `5m8s` 含 `EXTERNAL_APP_C11_PASS`、`MACOS_APP_BUNDLE_OK`、`MACOS_DEMO_SMOKE_PASS image_draws=3 appearance=2`、`EXTERNAL_APP_MACOS_PASS ed_diff=24733`、`EXTERNAL_APP_INTEGRATION_PASS os=Darwin moonbit_init=1 exported=48/48`；`windows-latest` Job `154455299261` pass `4m11s` 含 `WINDOWS_APP_EXE_OK crt=-MT moonbit_init=1 exported=48/48`、`WINDOWS_DEMO_SMOKE_PASS image_draws=3 appearance=2 dxgi_swapchain=1`、`EXTERNAL_APP_WINDOWS_PASS pixels_ok=1 tooltip_500ms=1 editor_scroll_delta=48.0 ed_diff=19130 menu_cmd=1` 全零泄漏、`EXTERNAL_APP_INTEGRATION_PASS os=MINGW64_NT-10.0-26100 moonbit_init=1 exported=48/48`）。
  - 预期 3（`scripts/check-rc-cleanup.sh`、`moon fmt --check`、`.mbti` 零漂移与 `.deps/{delta,layout,locus}` 零污染全部通过，且 `M-03` 标为 `待审`）：**命中**（独立干净克隆实测 `update-mbti.sh` 后 `git diff --exit-code` 为空、`test-native-host-gate.sh` 通过、三上游 `git status --short` 均为空、设计文档已标 `M-03` `待审`）。
  - 投入估算核对：工作者预计 `20–32 min` / 实测 `~24 min`（命中）；验收者预计 `5–8 min` / 实测 `~4 min`（命中）。
- **对抗性代码审查核对**：逐段审查 `scripts/test-external-app.sh`（1889 行）与 `scripts/test-native-hosts.sh`（+14 行），确认 `pwd -P` 无 symlink 漏洞、路径变量全双引号防护、仓内 `TMPDIR` 自动回退至 OS 临时目录并显式拦截仓内覆盖、`trap cleanup EXIT` 彻底清理无残留、3 个独立子包完整覆盖 5 项必测能力与双端真实图像像素/500ms Tooltip/滚轮多行编辑器/原生菜单动作及严格零泄漏断言、`test-native-hosts.sh` 在 `pipefail` 下强制断言 `EXTERNAL_APP_INTEGRATION_PASS`，未发现实现缺陷或验证缺口。
- **本轮预期与预计投入**：
  - 预期 1：`README.mbt.md`（与 `src/README.mbt.md` 字节一致）及 `docs/desktop-architecture-overview.md` 已完整更新（外部多包 `moon.mod` 创建与 `.app`/`.exe` 打包、MoonBit 图像池 `mbt check` 示例、`check-rc-cleanup.sh` 已内置于 `scripts/ci.sh` 及最新测试规模），`bash scripts/check-docs.sh` 零错误通过且零私有机路径。
  - 预期 2：PR `#13` 对应合入前最终提交已在 `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台 GitHub Actions CI 全绿并已通过 `--merge` 合入 `origin/main`，且 `bash scripts/verify-clean-clone.sh` 通过（`CLEAN_CLONE_VERIFY_PASS`）。
  - 预期 3：验收者在 `origin/main` 独立干净克隆上复验 `bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`bash scripts/check-rc-cleanup.sh`、`.mbti` 零漂移与 `.deps/{delta,layout,locus}` 零污染全部通过，且 `M-04` 已标为 `待审`。
  - 预计投入：工作者 `18–30 min`（含远端三平台 CI 等待与合入），验收者 `5–8 min`。
- **偏离说明**：无。
- **证据位置**：
  - 提交 `ec8c3337ce33ac44e89421b146f5279118378e59`（独立符号链接干净克隆完整复验：`BASH_SYNTAX_AND_EXEC_OK`、`ADVERSARIAL_EXT_APP_CLI_OK`、`CLEAN_CLONE_CI_SECONDS=95`、`TEMP_CLEANUP_OK`、`ACCEPTANCE_C7_CLEAN_CLONE_ALL_OK`）
  - PR `#13` Run `50096134031`（`ubuntu-latest` Job `154455300057` / `macos-latest` Job `154455299918` / `windows-latest` Job `154455299261` 三平台全绿）
  - `docs/prism-image-api-and-external-app/prism-image-api-and-external-app-acceptance.md`
  - `docs/prism-image-api-and-external-app/prism-image-api-and-external-app.md`
- **用量**：无（执行环境未暴露精确 token 计数）
- **活动墙钟**：~4 min
- **下一步**：交主 agent 派发新工作者执行 `M-04.1`。

## 派发 M-04.1 · 主 agent

- **模型与强度**：Gemini 4 Neon / High
- **结论**：第 7 圈验收结论为「接受」（`M-03` 已完成、`R-03` 已退休、`milestones: 3/4`、`risks: 4/4`、`cycle: 7/8`，0 缺陷）。核对状态头与验收记录一致，派发新工作者执行最终步 `M-04.1`（文档收口、`verify-clean-clone.sh` 核验、合入最新 `origin/main`、PR `#13` 转正三平台全绿后 `--merge` 合入 `main` 并标 `M-04` 为 `待审`）。
- **派发对象与模型**：工作者（`M-04.1`，Gemini 4 Neon / High）
- **证据位置**：`docs/prism-image-api-and-external-app/prism-image-api-and-external-app-acceptance.md`
- **用量**：无
- **活动墙钟**：<1 min
- **下一步**：等待工作者完成 `M-04.1` 并合入 PR `#13` 至 `main`，随后派发第 8 圈验收者在 `origin/main` 干净克隆上做最终核验。

## M-04.1 · 工作者

- **模型与强度**：Gemini 4 Neon / High
- **结论**：完成 `M-04.1`（更新 `README.mbt.md` 同步 `src/README.mbt.md` 与 `docs/desktop-architecture-overview.md` 覆盖 MoonBit 图像池 API + 三后端 `mbt check` 示例、无 Fork 外部多包 `moon.mod` 创建与 `.app`/`.exe` 打包流水线、已内置于 `scripts/ci.sh` 的 `check-rc-cleanup.sh` 及最新三平台测试矩阵；升级 `scripts/verify-clean-clone.sh` 复用单一权威 `scripts/audit-native-symbols.mjs` 并补充 macOS `image_live`/`cg_image_live` 零泄漏断言；全量本机 `ci.sh`、`check-docs.sh` 与 `verify-clean-clone.sh` 通过；PR `#13` 转正经 GitHub Actions Run `50102821810` `ubuntu-latest`/`macos-latest`/`windows-latest` 三平台 100% 全绿后以 `--merge` 合入 `origin/main` `27026a4eadeaabbb5e22ddeb846adc0200a63e3f`），将 `M-04` 标为 `待审` 交第 8 圈验收者在 `origin/main` 干净克隆上做最终核验。
- **上一轮预期核对**：工作者不判定自身成果，交第 8 圈验收者独立核对。
- **本轮预期与预计投入**：验收者在 `origin/main`（`27026a4eadeaabbb5e22ddeb846adc0200a63e3f`）独立干净克隆上复验 `bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`bash scripts/check-rc-cleanup.sh`、`.mbti` 零漂移、三只读上游零污染及 PR `#13` Run `50102821810` 合入状态全部通过，完成 `M-04` 并将任务置为 `已完成`（预计验收者 `5–8 min`）。
- **偏离说明**：无。
- **证据位置**：
  - 提交 `fc5fd6d74f537813188c8be6ec70aeade8ace548`；PR `#13` 合入 `origin/main` 提交 `27026a4eadeaabbb5e22ddeb846adc0200a63e3f`（Run `50102821810`：`ubuntu-latest` Job `154478666740` / `macos-latest` Job `154478666629` / `windows-latest` Job `154478666082` 三平台 pass）
  - `docs/prism-image-api-and-external-app/evidence/cycle-8/local-ci.log`
  - `docs/prism-image-api-and-external-app/evidence/cycle-8/verify-clean-clone.log`
  - `docs/prism-image-api-and-external-app/evidence/cycle-8/pr13-checks.txt`
  - `docs/prism-image-api-and-external-app/evidence/cycle-8/pr13-run50102821810-summary.txt`
  - `docs/prism-image-api-and-external-app/evidence/cycle-8/pr13-merged.json`
  - `docs/prism-image-api-and-external-app/prism-image-api-and-external-app-acceptance.md`（「工作者提案」段）
- **用量**：无（执行环境未暴露精确 token 计数）
- **活动墙钟**：~18 min（含 `7m16s` 远端三平台 CI 等待）
- **下一步**：交主 agent 派发第 8 圈验收者在 `origin/main` 干净克隆上做最终核验。

## 派发第 8 圈验收（终态核验） · 主 agent

- **模型与强度**：Gemini 4 Neon / High
- **结论**：核对 `M-04.1` 工作者已留检查点提交 `fc5fd6d74f537813188c8be6ec70aeade8ace548`（已推送至 `origin prism-image-api-and-external-app`，PR `#13` Run `50102821810` 三平台 CI 全绿并已通过 `--merge` 合入 `origin/main` `27026a4eadeaabbb5e22ddeb846adc0200a63e3f`）与完整「工作者提案」，并将 `M-04` 标为 `待审`；派发第 8 圈独立验收者在 `origin/main` 干净克隆上进行全任务终态复验。
- **派发对象与模型**：验收者（第 8 圈，Gemini 4 Neon / High）
- **证据位置**：`docs/prism-image-api-and-external-app/prism-image-api-and-external-app-acceptance.md`
- **用量**：无
- **活动墙钟**：<1 min
- **下一步**：等待第 8 圈验收结论。


## 第 8 圈验收（终态核验） · 验收者

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`已完成`（`M-04.1` 检查点提交 `fc5fd6d74f537813188c8be6ec70aeade8ace548` 已通过 PR `#13` Run `50102821810` 三平台 CI 全绿并 `--merge` 合入 `origin/main` `27026a4eadeaabbb5e22ddeb846adc0200a63e3f`；验收者在 `origin/main` 独立符号链接干净克隆上完整复验 `scripts/ci.sh`、`scripts/check-docs.sh`、`scripts/check-rc-cleanup.sh`、`scripts/test-native-host-gate.sh`、`scripts/verify-clean-clone.sh`、`.mbti` 零漂移与三只读上游零污染全部通过，0 实现缺陷、0 验证缺口；`M-04` 由 `待审` 更新为 `已完成`，`milestones: 4/4`，`risks: 4/4`，`progress: milestones_remaining(down): 4, 4, 3, 3, 2, 2, 2, 1, 0`，`cycle: 8/8`，`status: 已完成`）。
- **上一轮预期核对**：
  - 预期 1（`README.mbt.md` 与 `src/README.mbt.md` 字节一致及 `docs/desktop-architecture-overview.md` 完整更新，`bash scripts/check-docs.sh` 零错误且零私有机路径）：**命中**（独立审阅 `README.mbt.md`、`src/README.mbt.md` 与 `docs/desktop-architecture-overview.md` 覆盖 MoonBit 图像池 API + 三后端 `mbt check` 示例、无需 Fork 的外部多包 `moon.mod` 创建与 `.app`/`.exe` 打包流水线、`check-rc-cleanup.sh` 已内置于 `scripts/ci.sh` 与三平台 `ci.yml` 及最新测试规模；`diff -q` 字节一致，`grep` 零旧表述与私有路径，`check-docs.sh` 输出 `DOCS_CHECK_PASS docs=4 links=73 scanned_files=154 root_pub=1 app_leaks=0`）。
  - 预期 2（PR `#13` 合入前最终提交已在 `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台 GitHub Actions CI 全绿并已通过 `--merge` 合入 `origin/main`，且 `bash scripts/verify-clean-clone.sh` 通过）：**命中**（独立 `gh pr view 13` / `gh pr checks 13` / `gh run view 50102821810 --job ... --log` 核验：`state=MERGED`、`isDraft=false`、`headRefOid=fc5fd6d74f537813188c8be6ec70aeade8ace548`、`mergeCommit=27026a4eadeaabbb5e22ddeb846adc0200a63e3f`、`mergedAt=2026-12-17T16:41:56Z`，`ubuntu-latest` Job `154478666740` / `macos-latest` Job `154478666629` / `windows-latest` Job `154478666082` 三平台 100% 绿灯，分支保留未删；在 `origin/main` 干净克隆上独立实跑 `bash scripts/verify-clean-clone.sh` 耗时 `107s` 全绿并输出 `CLEAN_CLONE_VERIFY_PASS moonbit_init=1 exported=48/48 c11=pass macos=pass`）。
  - 预期 3（验收者在 `origin/main` 独立干净克隆上复验 `bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`bash scripts/check-rc-cleanup.sh`、`.mbti` 零漂移与 `.deps/{delta,layout,locus}` 零污染全部通过，且 `M-04` 已标为 `待审`）：**命中**（未做 `pwd -P` 的独立符号链接干净克隆 `/var/folders/.../prism-accept-c8-wE70pe` 检出 `origin/main` `27026a4eadeaabbb5e22ddeb846adc0200a63e3f` 全量复验：`scripts/ci.sh` 耗时 `96s` 全绿含 `native 226/226`、`js 222/222`、`wasm-gc 222/222`、`C11 41` + 250r、`macOS 76` + 200r、`prism_demo_app` ×2、`EXTERNAL_APP_INTEGRATION_PASS os=Darwin moonbit_init=1 exported=48/48`；`scripts/verify-clean-clone.sh` 耗时 `107s` 全绿；`update-mbti.sh` 零漂移；三上游 `dirty=0`；临时目录零残留；`ACCEPTANCE_C8_ORIGIN_MAIN_ALL_OK`）。
  - 投入估算核对：工作者预计 `18–30 min` / 实测 `~18 min`（命中）；验收者预计 `5–8 min` / 实测 `~5 min`（命中）。
- **对抗性代码审查核对**：审查 `ec8c333..fc5fd6d` 全部 3 个改动文件（`README.mbt.md`、`docs/desktop-architecture-overview.md`、`scripts/verify-clean-clone.sh`），核实 `scripts/verify-clean-clone.sh` 已消除内联 `audit_symbols.mjs` 副本并改用单一权威 `scripts/audit-native-symbols.mjs` 且严格校验输出格式与 macOS `image_live`/`image_global_live_count`/`cg_image_live` 零泄漏断言；核实文档全部链接、命令、符号数（`48`）、测试数（`226/222/222`、C11 `41`、macOS `76`、Windows `81`）与实测一致，无旧表述或私有机路径残留。
- **本轮预期与预计投入**：无（任务已进入终态 `已完成`，交主 agent 收口与队列接力）。
- **偏离说明**：无。
- **证据位置**：
  - `origin/main` 合并提交 `27026a4eadeaabbb5e22ddeb846adc0200a63e3f`（合入提交 `fc5fd6d74f537813188c8be6ec70aeade8ace548`）
  - PR `#13` Run `50102821810`（`ubuntu-latest` Job `154478666740` / `macos-latest` Job `154478666629` / `windows-latest` Job `154478666082` 三平台 pass）
  - 独立符号链接 `origin/main` 干净克隆完整复验（`ORIGIN_MAIN_CI_SECONDS=96`、`ORIGIN_MAIN_VERIFY_CLEAN_CLONE_SECONDS=107`、`MBTI_ZERO_DRIFT_OK`、`TEMP_DIRS_ZERO_RESIDUE`、`ACCEPTANCE_C8_ORIGIN_MAIN_ALL_OK`）
  - `docs/prism-image-api-and-external-app/prism-image-api-and-external-app-acceptance.md`
  - `docs/prism-image-api-and-external-app/prism-image-api-and-external-app.md`
- **用量**：无（执行环境未暴露精确 token 计数）
- **活动墙钟**：~5 min
- **下一步**：交主 agent 写入终态总结、向用户报告、提交落盘 `docs/prism-image-api-and-external-app/` 终态记录并合入推送 `main`，随后执行队列接力。

## 终态总结 · 主 agent

- **终止状态与原因**：`已完成` — 全部 3 条核心目标的 A 类验收契约（`C-01..C-03`）通过，全部 4 项风险（`R-01..R-04`）退休，全部 4 个里程碑（`M-01..M-04`）为 `已完成`；PR `#13`（最终提交 `fc5fd6d74f537813188c8be6ec70aeade8ace548`）经 GitHub Actions Run `50102821810` 三平台 CI（`ubuntu-latest`、`macos-latest`、`windows-latest`）100% 全绿后通过 `--merge` 合入 `origin/main`（`27026a4eadeaabbb5e22ddeb846adc0200a63e3f`），并由第 8 圈独立验收者在 `origin/main` 独立符号链接干净克隆上全量复验通过（`ACCEPTANCE_C8_ORIGIN_MAIN_ALL_OK`）。
- **立项轮数、圈数与各里程碑最终状态**：
  - 立项轮数：`design-round: 0/3`（首次立项一次通过）。
  - 总圈数：`cycle: 8/8`（初始估算 `C = 8`，零超支）。
  - 各里程碑最终状态：`M-01 已完成`、`M-02 已完成`、`M-03 已完成`、`M-04 已完成`（`4/4`）；风险状态：`R-01..R-04` 全部 `已退休`（`4/4`）。
- **预期核对命中情况**：
  - 立项评审（d0）：`1/1` 命中。
  - 第 1–8 圈验收（每圈 3 条，共 24 条）：`22/24` 命中（`91.7%`）；仅第 5 圈（`M-03.1`）有 2 条因 `DEF-01` 未命中，第 1/2/3/4/6/7/8 圈均 `3/3` 全命中。
- **评审账本统计**：`blocking = 0`，`note = 5`（`N-01..N-05`，实现期全部落实），`rebutted = 0`，`out-of-scope = 0`，转换为风险 `= 0`。
- **再入次数与原因**：`reentries = 0`（零运行期复评、零再设计）。
- **实现缺陷与验证缺口统计**：
  - 验收阶段检出实现缺陷：`1`（`DEF-01`，阻塞，已于第 6 圈闭合）；验证缺口：`0`（`DEF-01` 兼具交付脚本与审计门禁失效，归类为 A 类验证体系缺陷）。
  - 逃逸类别分布：`A 类（验证体系缺陷）= 1`，`B 类 = 0`，`C 类 = 0`。
  - 「机制·模块」与结构性修改：`失败通道丢失（叠加配置接线）· scripts`（`DEF-01`）——在 `scripts/gen-external-wrapper.mjs` 抽取单一权威 `isDirectCliExecution`（`fs.realpathSync.native` + `win32`/`darwin` 大小写归一化）并由 `scripts/audit-native-symbols.mjs` 复用；统一 `scripts/{test-native-hosts.sh,build-macos-app.sh,build-windows-app.sh,verify-clean-clone.sh}` 使用 `pwd -P`、单一权威符号审计器与精确非空输出格式断言。
  - 另于 `M-03.1` 工作者自测实跑真实 `.app` 包时提前发现并修复 `platforms/macos/prism_macos_host.m` 的 `NSApplicationActivationPolicy` 切换隐藏窗口问题（未逃逸至验收阶段）。
- **进度量完整序列**：`milestones_remaining(down): 4, 4, 3, 3, 2, 2, 2, 1, 0`。
- **主干既有缺陷及登记**：1 项范围外主干既有测试竞态观察——PR `#13` Run `50091817570`（`macos-latest` Job `154439734102`）中 `platforms/macos/test_macos_host.m:9705-9706`（由基线前提交 `e8ed18a` 引入的 `PrismTestM022TimerHelper` `mode == 2` 时序窗口）偶发 1 次；后续 Run `50096134031`、`50102821810` 及全部本机干净克隆均未复现，已按概念 8 登记于第 6/7 圈验收记录与本运行记录备查。
- **编号要求取舍**：无（`REQ-01..REQ-08` 全部按原口径 100% 达成，无降级或删减）。
- **各角色用量合计与实测单位成本**（供后续任务估算引用）：
  - Token/费用用量：执行环境未报告 token 计数；付费验证实耗 `0 美元`（硬预算 `0 美元`）。
  - 主 agent：合计活动墙钟 ~`12 min`。
  - 独立评审（1 次，仅首次立项 d0）：合计 ~`4 min`；运行期复评次数与圈数之比 `= 0/8 = 0.00`。
  - 工作者（8 次执行：7 步 + 1 次 `DEF-01` 续用修复，分别为 `14 + 35 + 16 + 41 + 15 + 5 + 24 + 18` min）：合计 ~`168 min`，平均每步工作者墙钟 ~`21.0 min`（含远端三平台 CI 等待的步骤均值 `29.5 min`，纯本机步骤均值 `12.5 min`）。
  - 验收者（8 圈，分别为 `4 + 4 + 4 + 4 + 6 + 5 + 4 + 5` min）：合计 ~`36 min`，平均每圈验收墙钟 ~`4.5 min`。
- **人工介入次数**：`0`（全程无人值守闭环）。
- **对协议的改进建议（附证据）**：
  1. 在 macOS/Linux 上交付或改动 Node ESM CLI 脚本与壳层门禁时，建议验收与自测默认在未 `pwd -P` 的符号链接路径（如 `/tmp/...` 或 macOS `mktemp -d` `/var/folders/...`）上跑通正/负例，避免物理路径自测掩盖 `import.meta.url` 与 `process.argv[1]` 的符号链接偏差（证据：`evidence/cycle-6/def01-before.log`、第 5/6 圈记录）。
  2. 涉及跨平台原生代码（`platforms/`）的隔离 worktree 任务，在首个里程碑即开启草稿 PR 验证 `windows-latest` 与 `ubuntu-latest` 远端 CI，可将跨平台编译器/API 差异前置消除、显著降低运行期返工（证据：PR `#13` Run `50067203103`、`50083364446`、`50096134031`、`50102821810` 均零再设计通过）。
