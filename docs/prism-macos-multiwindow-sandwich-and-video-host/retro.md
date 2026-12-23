# 运行记录：prism-macos-multiwindow-sandwich-and-video-host

<!-- generated-by: orchestrated-task | template-sha256: b5f663485901 | generated-at: 2026-12-23 -->

> **队列接力条款（原文重复）**：本任务属于队列 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v5/prism-v5.md`。主 agent 在任何终止出口（状态头 status 为 已完成、停止尝试、不可实现 或 协议失败）写入终态总结并向用户报告之后、启动接力会话之前，必须先把 `docs/prism-macos-multiwindow-sandwich-and-video-host/` 的终态记录提交落盘（执行 `git add -A docs/prism-macos-multiwindow-sandwich-and-video-host && (git diff --cached --quiet || git commit -m "docs(prism-macos-multiwindow-sandwich-and-video-host): record terminal status")` 并确认 `git status --porcelain` 为空；若本任务直接在 `main` 分支执行，紧接着执行 `git fetch origin && git merge --no-edit origin/main && git push origin main` 将该纯文档终态记录推送至远端，无需重跑 CI；若本任务在隔离 worktree 执行，仅当终态 status 为 `已完成` 时按第 6 条将终态记录合入并推送 `main`，当终态 status 为 `停止尝试`、`不可实现` 或 `协议失败` 时只执行 `git push -u origin prism-macos-multiwindow-sandwich-and-video-host` 保留分支与 worktree 现场，严禁将未验收通过的分支推送至 `main`）。完成上述终态记录同步后，使用 `/Users/draco/Work/fluxionlab/prism/main/prompt/skill/new-antigravity-session.md` 中的方法启动一个新的 chat（执行 `bash /Users/draco/Work/fluxionlab/prism/main/prompt/skill/new_antigravity_session.sh -w /Users/draco/Work/fluxionlab/prism/main --model gemini-4-neon-high 'Please execute /Users/draco/Work/fluxionlab/prism/main/docs/prism-v5/prism-v5.md'`），只要启动并确认输出 conversationId 就可以结束，不要自己执行队列文档。主会话中断后恢复的主 agent 到终态时同样执行本条。

---

## d0 · 主 agent（任务生成与首次立项）

- **模型与强度**：Gemini 4 Neon / High（Antigravity 主会话；子角色通过 `invoke_subagent` `TypeName: "self"`, `Model: "inherit"` 隔离派发，并经 `send_message` 实现同一步续用与双工问答）
- **结论**：完成 `prism-macos-multiwindow-sandwich-and-video-host-task.md` 生成自检、基线 `scripts/ci.sh` 全量实测（`121s` 全绿）、macOS 无头三明治/KVO/子 `NSPanel`/`IOSurface` NV12/Metal 着色器立项期最小实验（退休 `R-01`），产出七部分设计文档并初始化状态头为 `status: 立项中`、`design-round: 0/3`、`cycle: 0/7`、`milestones: 0/5`、`risks: 1/4`、`progress: remaining_steps(down): 6`、`next-step: 待评审`。
- **上一轮预期核对**：无（首轮立项）。
- **本轮写下的预期与预计投入**：
  1. 独立评审核验四条件（零未反驳阻塞问题、3 份契约字段齐全且残余 `0`、基线切片与能力探针证据真实可复核、`M-01` 竖切合理且 `R-01` 已实证退休）后给出 `通过` 或聚焦具体对象的结构化阻塞项；预计独立评审墙钟 `~3–5 min`。
- **偏离说明**：无。
- **证据位置**：
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/prism-macos-multiwindow-sandwich-and-video-host-task.md`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/prism-macos-multiwindow-sandwich-and-video-host.md`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/d0/baseline-ci.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/d0/baseline-check-docs.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/d0/baseline-rc-selftest.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/d0/baseline-rc-audit.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/d0/macos-capability-probe.log`
- **本轮用量**：无（执行环境未上报 token/费用；付费验证已用 `0 美元`）
- **活动墙钟**：约 `6 min`（含基线 `scripts/ci.sh` `121s`）
- **下一步**：派发独立评审（进入方式：首次立项的评审）。

---

## d0 · 独立评审（首次立项评审）

- **模型与强度**：Gemini 4 Neon / High（Antigravity 独立评审子会话）
- **结论**：`需要修订`（记入 3 项阻塞问题 `B-01`、`B-02`、`B-03` 与 3 项注意事项 `N-01`–`N-03`；`design-round` 更新为 `1/3`，`status` 维持 `立项中`）。
- **上一轮预期核对（对照 `d0 · 主 agent`）**：
  1. `独立评审核验四条件（零未反驳阻塞问题、3 份契约字段齐全且残余 0、基线切片与能力探针证据真实可复核、M-01 竖切合理且 R-01 已实证退休）后给出通过或聚焦具体对象的结构化阻塞项`：**命中**（核验四条件与源码事实后精准定位 3 项跨里程碑/核心目标阻塞项并记入评审账本；证据：`docs/prism-macos-multiwindow-sandwich-and-video-host/prism-macos-multiwindow-sandwich-and-video-host-review.md`）。
- **本轮写下的预期与预计投入**：
  - 预期 1：主 agent 在 `d1` 再设计中一次闭合 `B-01`（用经源码或最小实验证实可工作的外部点击收起与锚点/子 `NSPanel` 内容归属机制替换 `PointerDown(-1.0,-1.0)` 伪路径）、`B-02`（明确 `prism_macos_host_t` 单一 `lifecycle_callbacks` 注册权威与 `host -> app` 委托接缝，及 `CloseRequested` 批准销毁后宿主同步 `apply_teardown_staged` / `a11y` / `menu` 收口）与 `B-03`（明确 `split_overlay_plane` 启用与既有 77 项测试/`EXTERNAL_APP_MACOS_PASS` 兼容边界、`HEADLESS` 下 Layer 2 像素覆盖判定载体、双平面共享池/生命周期协同及焦点拉回防振荡规则）。
  - 预期 2：`d1` 独立评审复核 `B-01`–`B-03` 全部闭合且无新增阻塞项，一次 `通过` 进入 `实现中`。
  - 预计投入：主 agent 再设计 1 轮（约 `3–5 min`）+ 独立评审 `d1` 复核 1 次（约 `2–3 min`）。
- **偏离说明**：无。
- **证据位置**：
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/prism-macos-multiwindow-sandwich-and-video-host-review.md`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/prism-macos-multiwindow-sandwich-and-video-host.md`（状态头 `design-round: 1/3`）
  - 源码核实：`.deps/locus/src/input/router.mbt:762-774`、`src/widgets/overlay.mbt:925-990`、`src/spine_native/spine_abi.h:416-424,539-554`、`platforms/shared/prism_spine_bridge.c:385-475`、`platforms/shared/test_c11_roundtrip.c:8902-8918`、`platforms/macos/prism_macos_host.m:1146-1158,4527-4544,5223-5285,5643-5658,5693-5701,7341-7362`、`platforms/macos/test_macos_host.m:5459-5478`、`scripts/test-external-app.sh:1352`、`scripts/test-native-hosts.sh:276`。
- **本轮用量**：无（执行环境未上报 token/费用；付费验证已用 `0 美元`）
- **活动墙钟**：约 `3 min`
- **下一步**：主 agent 进入「再设计」（先 `snapshot design-d1`，逐项修/驳 `B-01`–`B-03` 后再次提请首次立项评审）。

---

## d1 · 主 agent（再设计：闭环 `B-01`–`B-03`）

- **模型与强度**：Gemini 4 Neon / High（Antigravity 主会话）
- **结论**：已先执行 `snapshot design-d1`，逐项修正 `B-01`、`B-02`、`B-03` 并通过 `ledger set` 闭合，附真实离屏三层合成最小实验（`evidence/d1/headless-composite-probe.log`：`HEADLESS_COMPOSITE overlap=(209,0,5) ext_only=(0,0,211) base_only=(25,194,4)`）及 Windows 宿主无穷举 `PRISM_EVENT_TAG_*` `switch` 源码核实，同步吸纳 `N-01`–`N-03` 工程约束。
- **上一轮预期核对**：`d0` 预期（独立评审核验四条件并给出聚焦具体对象的结构化阻塞项）：**命中**（独立评审定位了 `B-01`–`B-03` 三项高质量阻塞项）。
- **本轮写下的预期与预计投入**：
  1. 独立评审通过 `diff design-d1` 核验 `B-01`–`B-03` 已全部闭合、离屏合成最小实验可复核且四项评审条件全部成立，判 `通过` 并将 `status` 置为 `实现中`、`next-step` 置为 `M-01.1`；预计独立评审墙钟 `~3 min`。
- **偏离说明**：无。
- **证据位置**：
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/snapshots/design-d1`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/d1/headless-composite-probe.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/prism-macos-multiwindow-sandwich-and-video-host.md`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/prism-macos-multiwindow-sandwich-and-video-host-review.md`
- **本轮用量**：无（付费验证已用 `0 美元`）
- **活动墙钟**：约 `4 min`
- **下一步**：派发独立评审（进入方式：首次立项的评审，`d = 1`）。

---

## d1 · 独立评审（首次立项评审）

- **模型与强度**：Gemini 4 Neon / High（Antigravity 独立评审子会话）
- **结论**：`通过`（`status` 置为 `实现中`，`next-step` 置为 `M-01.1`，已留存 `snapshot approved-d1`；记入 1 条不阻塞注意事项 `N-04`）。
- **上一轮预期核对（对照 `d1 · 主 agent`）**：
  1. `独立评审通过 diff design-d1 核验 B-01–B-03 已全部闭合、离屏合成最小实验可复核且四项评审条件全部成立，判通过并将 status 置为实现中、next-step 置为 M-01.1；预计独立评审墙钟 ~3 min`：**命中**（经 `diff design-d1` 与源码/实验证据复核，`B-01`–`B-03` 全部有效闭合，四项评审条件均满足，判 `通过` 并落盘 `approved-d1` 与 `acceptance.md`；证据：`docs/prism-macos-multiwindow-sandwich-and-video-host/prism-macos-multiwindow-sandwich-and-video-host-review.md`）。
- **本轮写下的预期与预计投入**：
  - 预期 1：`M-01.1` 完成 `sandwich_probe_root`、三层翻转 `NSView` 三明治（Layer 0/1/2）与帧后 `"PRMS"` 裁剪容器同步、`PrismOverlayHostView` 透明光栅化与 `hitTest:` 穿透、`HEADLESS` 三层合成像素读回及 `firstResponder` KVO 焦点双向协调，在 `test_macos_host.m` 实证通过且干净克隆执行 `bash scripts/ci.sh` 全绿（`reentrancy_errors=0`、`runtime_clean=1`、原生资源全归零）。
  - 预期 2：`M-01` 于 `c = 1` 验收通过标为 `已完成`，`remaining_steps(down)` 由 `6` 降至 `5`，`C = 7` 估算在 `c = 1` 核对点保持合理。
  - 预计投入：工作者 `M-01.1` 1 步（约 `15–20 min`）+ 验收者 `c = 1` 1 圈（约 `5 min`）。
- **偏离说明**：无。
- **证据位置**：
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/prism-macos-multiwindow-sandwich-and-video-host-review.md`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/prism-macos-multiwindow-sandwich-and-video-host-acceptance.md`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/snapshots/approved-d1`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/d1/headless-composite-probe.log`
  - 源码核实：`src/wire/types.mbt:961-962`、`platforms/shared/prism_wire.h:40-69`、`platforms/windows/prism_windows_host.cpp:2403,6710-6796`、`platforms/shared/prism_spine_bridge.c:1280-1373`、`src/app/desktop_runtime.mbt:305-372,558-647`、`src/spine_native/spine_abi.h:374-554`、`.deps/delta/src/core/scoped.mbt:127`、`scripts/check-docs.sh:224-274`、`scripts/test-native-hosts.sh:255-310`。
- **本轮用量**：无（执行环境未上报 token/费用；付费验证已用 `0 美元`）
- **活动墙钟**：约 `3 min`
- **下一步**：主 agent 按「派发一步」启动 `M-01.1` 工作者。

---

## c1 · 主 agent（派发工作者 · M-01.1）

- **模型与强度**：Gemini 4 Neon / High（Antigravity 主会话；派发工作者 `Worker M-01.1` 使用 Gemini 4 Neon / High）
- **结论**：`d1` 独立评审已判 `通过`（`status: 实现中`，`approved-d1` 已落盘），核对状态头与 `acceptance.md`「下一步要达成的结果」完全一致，派发 `Worker M-01.1` 执行首里程碑竖切 `M-01.1`。
- **交底核实事实线索**：
  - `src/spine_native/spine_native.mbt:1921-2162`（`wake_lifecycle_probe_root` / `native_slot_probe_root` 写法参考；改完 MoonBit 须运行 `bash scripts/update-mbti.sh` 严禁裸跑 `moon info`）；
  - `platforms/shared/prism_spine_bridge.h:269-376,475-487` 与 `platforms/shared/prism_native_slot_tree.h`（双平面 overlay / `"PRMS"` 桥接接口）；
  - `platforms/macos/prism_macos_host.m:929-1050,4135-4260,4987-5250,5630-5715,7557-7619`（`PrismHostView`、commit 暂存、创建/派发/销毁入口）；
  - 已证实陷阱：① Layer 1 容器与裁剪容器必须重写 `-hitTest:` 在命中自身时返回 `nil`；② `platforms/macos/` 严禁出现 `test-native-hosts.sh:276` 禁令列表的 6 个系统控件标识符（含注释与测试）；③ `M-01.1` 暂不依赖 `M-02.1` 的 `on_child_popup_dismiss`（符合 `N-04`）。
- **本轮用量**：无
- **活动墙钟**：约 `1 min`
- **下一步**：等待 `Worker M-01.1` 完成检查点提交与「工作者提案」。

---

## c1 · 工作者（M-01.1）

- **模型与强度**：Gemini 4 Neon / High（Antigravity 工作者子会话）
- **结论**：完成 `M-01.1` 全部实现与实证测试，提交检查点 `41da9300691cb21a3c496de01cbe9172991c62a9` 并推送 `origin prism-macos-multiwindow-sandwich-and-video-host`，提案将 `M-01` 标为 `待审`。
- **上一轮预期核对（对照 `d1 · 独立评审`）**：由下一独立角色（`c = 1` 验收者）核对。
- **本轮写下的预期与预计投入**：由验收者独立复验并写下下一圈预期。
- **偏离说明**：无（`capture_composited_sandwich_pixels` 在 `cacheDisplayInRect:toBitmapImageRep:` 前对 `NSBitmapImageRep` 显式 retag `[NSColorSpace sRGBColorSpace]`，以消除广色域物理显示器 ICC profile 引起的 G 通道偏移，满足跨机器确定性 sRGB 像素判定目的）。
- **证据位置**：
  - 提交：`41da9300691cb21a3c496de01cbe9172991c62a9`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-1/ci.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-1/native-hosts.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-1/native-host-gate.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/prism-macos-multiwindow-sandwich-and-video-host-acceptance.md`（「工作者提案」）
- **本轮用量**：无（执行环境未上报 token/费用；付费验证已用 `0 美元`）
- **活动墙钟**：约 `26 min`
- **下一步**：交 `c = 1` 验收者在干净克隆上独立复验 `M-01`。

---

## c1 · 主 agent（派发验收 · M-01.1）

- **模型与强度**：Gemini 4 Neon / High（Antigravity 主会话；派发独立验收者 `Verifier c1` 使用 Gemini 4 Neon / High）
- **结论**：核对 `Worker M-01.1` 已提交并推送检查点 `41da9300691cb21a3c496de01cbe9172991c62a9`、代码工作树干净且已填写 `acceptance.md`「工作者提案」（`M-01` -> `待审`），派发独立验收者执行 `c = 1` 干净克隆独立复验。
- **本轮用量**：无
- **活动墙钟**：约 `0.5 min`
- **下一步**：等待 `Verifier c1` 返回验收结论。


---

## c1 · 验收者（M-01.1）

- **模型与强度**：Gemini 4 Neon / High（Antigravity 独立验收者子会话）
- **结论**：`不接受`（`M-01` 恢复为 `开放`，`next-step` 保持 `M-01.1` 局部返工；本步为首次验收 `不接受`，按「何时复评」不提请运行期独立复评）。
- **设计快照核对**：执行 `diff approved-d1` 输出 `(no differences)`，未越过固定约束 6 冻结项。
- **上一轮预期逐条核对（对照 `d1 · 独立评审` 为 `c = 1` 写下的预期）**：
  1. **预期 1**（`M-01.1` 新增三明治像素覆盖/点击穿透/帧后 `"PRMS"` 裁剪/`ExternalFocusChanged` 失焦停闪/焦点拉回测试，干净克隆 `bash scripts/ci.sh` 零警告全绿）：**命中** — 在 commit `41da9300691cb21a3c496de01cbe9172991c62a9` 的独立临时干净克隆上运行 `bash scripts/ci.sh` 与 `bash scripts/test-native-host-gate.sh` 全部退出码 `0`（`native 249/249`、`js 245/245`、`wasm-gc 245/245`、`C11_ROUNDTRIP_PASS tests=48`、`MACOS_HOST_PASS tests=81`、`DOCS_CHECK_PASS root_pub=1 app_leaks=0`、`RC_CLEANUP_PASS violations=0 unknown=0`、`EXTERNAL_APP_INTEGRATION_PASS exported=57/57 extra_exports=60/60`，证据：`evidence/cycle-1/acceptor-clean-clone-ci.log`）。
  2. **预期 2**（`M-01` 在 `c = 1` 验收通过标为 `已完成`，`remaining_steps(down)` 由 `6` 降至 `5`，`C = 7` 估算假设仍成立）：**未命中** — 独立对抗审查在干净克隆上实证复现 2 项阻塞实现缺陷（`DEF-01`、`DEF-02`，证据：`evidence/cycle-1/acceptor-adv-repro.log`），`M-01` 保持 `开放`，`remaining_steps(down)` 仍为 `6`；首圈实测工作者墙钟约 `26 min`（预计 `15–20 min`）、验收者墙钟约 `8 min`（预计 `5 min`），本次局部返工消耗 `C = 7` 中预留的 `1` 圈返工缓冲，`C = 7` 暂保持不变，待 `c = 2` 复核。
- **缺陷检索行**：
  - `缺陷 | D-02 §1/§3、不变量 2/3 | 生命周期未闭合·platforms/macos | set_split_overlay_plane(1->0) 后经 resize/DPI 变更再切回 (1) 时未释放/重建 overlay_backing 与 overlay_mtl_layer 致 AGX Region width OOB 且浮层像素全零 | DEF-01（阻塞，B 类用例不足） | evidence/cycle-1/acceptor-adv-repro.log`
  - `缺陷 | D-02 §3、不变量 3 | 生命周期未闭合·platforms/macos | commit_pending_frame 先提交修改 scene_held 的 base 再提交 overlay 失败并调用 reject_overlay_frame，导致下帧 resync 触发 PRISM_ERR_POOL_VIOLATION 与文本泄漏 | DEF-02（阻塞，B 类用例不足） | evidence/cycle-1/acceptor-adv-repro.log`
- **本轮写下的预期与预计投入（供 `c = 2` 核对）**：
  1. 预期 1：`DEF-01` 与 `DEF-02` 在 `platforms/macos/prism_macos_host.m` 彻底闭合，且 `platforms/macos/test_macos_host.m` 新增的两类回归用例在干净克隆 `bash scripts/ci.sh` 下双后端零警告全绿（`MACOS_HOST_PASS tests>=83`、零 AGX OOB 断言、`pool_violation_count == 0`、`leaked == 0`、`runtime_clean == 1`）。
  2. 预期 2：`M-01` 在 `c = 2` 验收通过标为 `已完成`，`remaining_steps(down)` 由 `6` 降至 `5`。
  3. 预计投入：工作者局部返工 1 步（约 `10–15 min`）+ 验收者局部续验 1 圈（约 `4–5 min`）。
- **偏离说明**：无。
- **证据位置**：
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-1/acceptor-clean-clone-ci.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-1/acceptor-adv-repro.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/prism-macos-multiwindow-sandwich-and-video-host-acceptance.md`
- **本轮用量**：无（执行环境未上报 token/费用；付费验证已用 `0 美元`）
- **活动墙钟**：约 `8 min`
- **下一步**：主 agent 续用（或重起）`M-01.1` 工作者按 `acceptance.md` 闭合 `DEF-01`、`DEF-02` 并补齐回归测试后交 `c = 2` 验收。

---

## c2 · 主 agent（续用工作者局部返工 · M-01.1）

- **模型与强度**：Gemini 4 Neon / High（Antigravity 主会话；续用同一步工作者 `Worker M-01.1` 第 1/2 次续用，Gemini 4 Neon / High）
- **结论**：`c = 1` 独立验收判 `不接受`（`M-01` 恢复为 `开放`，首次验收不接受不触发复评），定位两项阻塞实现缺陷 `DEF-01`（`set_split_overlay_plane(1 -> 0)` 后 `resize`/DPI 再切回 `1` 时 `overlay_backing_*` 尺寸错配/未清零，触发 AGX OOB 断言与像素全零）与 `DEF-02`（`commit_pending_frame` 在 overlay 失败前已提交 base candidate 修改 `text_pool.scene_held`，导致下帧 resync 触发 `PRISM_ERR_POOL_VIOLATION` 与 `leaked=2`）。按「派发一步」续用 `Worker M-01.1`（`aff99ad9-9b92-47df-9b09-ef8135486771`）转述 `acceptance.md`「未闭合缺陷」与「下一步要达成的结果」做局部返工。
- **本轮用量**：无
- **活动墙钟**：约 `0.5 min`
- **下一步**：等待 `Worker M-01.1` 闭合 `DEF-01`/`DEF-02`、提交新检查点并更新「工作者提案」。

---

## c2 · 工作者（M-01.1 返工）

- **模型与强度**：Gemini 4 Neon / High（Antigravity 工作者子会话，同一步续用）
- **结论**：闭合 `DEF-01`（全入口 `overlay_backing_*` 生命周期与 `overlay_phys_width/height` / Metal 纹理尺寸守卫，关闭双平面立即释放清零、重开/resize/DPI/丢面恢复严格重建同步）与 `DEF-02`（`commit_pending_frame` 预留 `gpu_flights` 容量并先提交不修改 `scene_held` 的 overlay 平面再提交 base 平面，任一平面失败保持 `scene_held` 与 `gpu_flights` 零偏移），补齐 `DEF-01`（AUTO/Metal + CG-fallback）与 `DEF-02`（`async_gpu_flight_mode == 1/0` 含 `scene_retired`）自动化回归测试，先证修复前红、后证修复后全量门禁绿；提交检查点 `a94a088105b464f01f536aa6ebc641be31b174d6` 并推送 `origin prism-macos-multiwindow-sandwich-and-video-host`，提案将 `M-01` 标为 `待审`。
- **上一轮预期核对（对照 `c1 · 验收者`）**：由下一独立角色（`c = 2` 验收者）核对。
- **本轮写下的预期与预计投入**：由验收者独立复验并写下下一圈预期。
- **偏离说明**：无。
- **证据位置**：
  - 提交：`a94a088105b464f01f536aa6ebc641be31b174d6`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-2/def01-def02-before-fix.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-2/def01-def02-after-fix.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-2/ci.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-2/native-host-gate.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/prism-macos-multiwindow-sandwich-and-video-host-acceptance.md`（「工作者提案」）
- **本轮用量**：无（执行环境未上报 token/费用；付费验证已用 `0 美元`）
- **活动墙钟**：约 `11 min`
- **下一步**：交 `c = 2` 验收者在干净克隆上独立复验 `M-01` 与 `DEF-01`/`DEF-02` 闭合情况。

---

## c2 · 主 agent（派发验收 · M-01.1 返工续验）

- **模型与强度**：Gemini 4 Neon / High（Antigravity 主会话；派发独立验收者 `Verifier c2` 使用 Gemini 4 Neon / High）
- **结论**：核对 `Worker M-01.1` 已提交并推送返工检查点 `a94a088105b464f01f536aa6ebc641be31b174d6`、代码工作树干净且已覆盖填写 `acceptance.md`「工作者提案」（`M-01` -> `待审`），派发全新独立验收者 `Verifier c2` 在独立干净克隆上复验 `c = 2`。
- **本轮用量**：无
- **活动墙钟**：约 `0.5 min`
- **下一步**：等待 `Verifier c2` 返回验收结论。


---

## c2 · 验收者（M-01.1 返工续验）

- **模型与强度**：Gemini 4 Neon / High（Antigravity 独立验收者子会话）
- **结论**：`提请复评`（`M-01` 保持 `开放`，`cycle` 推进至 `2/7`，`remaining_steps(down)` 为 `6, 6, 6`；因同一步 `M-01.1` 连续第二次验收未通过且进度量连续两圈零推进，按「何时复评」①②提请运行期独立评审）。
- **设计快照核对**：执行 `diff approved-d1` 仅见状态头 `cycle`/`progress`/`next-step` 更新，设计正文零改动（未越过固定约束 6 冻结项）。
- **上一轮预期逐条核对（对照 `c1 · 验收者` 为 `c = 2` 写下的预期）**：
  1. **预期 1**（`DEF-01` 与 `DEF-02` 在 `platforms/macos/prism_macos_host.m` 彻底闭合，新增回归用例在干净克隆 `bash scripts/ci.sh` 下双后端零警告全绿，`MACOS_HOST_PASS tests>=83`、零 AGX OOB、`pool_violation_count == 0`、`leaked == 0`、`runtime_clean == 1`）：**命中** — 在提交 `a94a088105b464f01f536aa6ebc641be31b174d6` 独立临时干净克隆上运行 `bash scripts/ci.sh` 与 `bash scripts/test-native-host-gate.sh` 全部退出码 `0`（`native 249/249`、`js 245/245`、`wasm-gc 245/245`、`DOCS_CHECK_PASS root_pub=1 app_leaks=0`、`RC_CLEANUP_PASS violations=0 unknown=0`、`C11_ROUNDTRIP_PASS tests=48`、`MACOS_HOST_PASS tests=84`、`WINDOWS_STATIC_OK`、`EXTERNAL_APP_INTEGRATION_PASS exported=57/57 extra_exports=60/60`，零 `AGX:` 断言，四只读上游 `dirty=0`，禁用控件 `0` 命中；另经 `PROBE1_ONSCREEN_TOGGLE_RESIZE` 与 `PROBE2_COMPOSITED_AFTER_TOGGLE` 独立验证 ONSCREEN 与 `capture_composited_sandwich_pixels` 路径均返回 `ok=1 px=(209,0,5,255)`；证据：`evidence/cycle-2/acceptor-clean-clone-ci.log`、`evidence/cycle-2/acceptor-adv-check.log`）。
  2. **预期 2**（`M-01` 在 `c = 2` 验收通过标为 `已完成`，`remaining_steps(down)` 由 `6` 降至 `5`）：**未命中** — 独立对抗审查在干净克隆上实证 `DEF-03`（`platforms/macos/prism_macos_host.m:8890-8907` 在 `defer_frame_commit == 1` 双平面候选暂存时调用 `set_split_overlay_plane(0)` 仅取消 `staged_overlay_commit` 未配对取消/拒绝 `staged_commit`，致 `commit_pending_frame` 返回 `0` 后下帧触发 `PRISM_ERR_POOL_VIOLATION=-33` 且销毁泄漏 3 项，证据：`evidence/cycle-2/acceptor-adv-check.log`），`M-01` 仍保持 `开放`、`remaining_steps(down)` 仍为 `6`。工作者墙钟约 `11 min`（预计 `10–15 min`）、验收者墙钟约 `5 min`（预计 `4–5 min`），但因核心预期未命中，整体推进未达预期。
- **缺陷检索行**：
  - `缺陷 | D-02 §1/§3、不变量 2/3 | 生命周期未闭合·platforms/macos | set_split_overlay_plane(1->0) 后经 resize/DPI 再切回 (1) 未释放/重建 overlay_backing 与 layer | DEF-01（已闭合） | a94a088105b464f01f536aa6ebc641be31b174d6, evidence/cycle-2/acceptor-clean-clone-ci.log, evidence/cycle-2/acceptor-adv-check.log`
  - `缺陷 | D-02 §3、不变量 3 | 生命周期未闭合·platforms/macos | commit_pending_frame 先提交 base 再提交 overlay 失败破坏 scene_held 与 gpu_flights 原子性 | DEF-02（已闭合） | a94a088105b464f01f536aa6ebc641be31b174d6, evidence/cycle-2/acceptor-clean-clone-ci.log`
  - `缺陷 | D-02 §3、Task 残余容忍 0 | 生命周期未闭合·platforms/macos | defer_frame_commit==1 双平面候选已暂存时调用 set_split_overlay_plane(0) 仅取消 staged_overlay_commit 未配对取消/拒绝 staged_commit，致 commit_pending_frame 后 text_pool.scene_held 与 MoonBit host_confirmed_ids 脱节并在下帧触发 PRISM_ERR_POOL_VIOLATION(-33) 与销毁泄漏 3 项 | DEF-03（阻塞，B 类用例不足，非同因复发） | evidence/cycle-2/acceptor-adv-check.log`
- **本轮写下的预期与预计投入（供 `c = 3` 独立评审核对）**：
  1. 预期 1：独立评审核实 `DEF-01`/`DEF-02` 已闭合且仅余单点、确定、有界的 `DEF-03`，判 `继续` 并按实测修正估算 `C`（预计 `C = 9`），签发下一步指向 `M-01.1` 局部闭合 `DEF-03` 与回归测试。
  2. 预计投入：运行期独立评审 1 次（约 `3 min`）；获判 `继续` 后工作者局部闭合 `DEF-03` 约 `5–8 min` + 验收者干净克隆续验约 `4 min`。
- **偏离说明**：无。
- **证据位置**：
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-2/acceptor-clean-clone-ci.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-2/acceptor-adv-check.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/prism-macos-multiwindow-sandwich-and-video-host-acceptance.md`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/prism-macos-multiwindow-sandwich-and-video-host.md`（状态头 `cycle: 2/7`、`progress: remaining_steps(down): 6, 6, 6`、`next-step: 复评：...`）
- **本轮用量**：无（执行环境未上报 token/费用；付费验证已用 `0 美元`）
- **活动墙钟**：约 `5 min`
- **下一步**：主 agent 派发运行期独立评审（进入方式：运行期复评）。

---

## c3 · 主 agent（派发运行期独立评审）

- **模型与强度**：Gemini 4 Neon / High（Antigravity 主会话；派发独立评审 `Independent Reviewer c3` 使用 Gemini 4 Neon / High）
- **结论**：`c = 2` 独立验收确认 `DEF-01`、`DEF-02` 已彻底闭合，另在对抗复验中检出 `DEF-03`（`defer_frame_commit == 1` 下 `set_split_overlay_plane(0)` 未配对取消/拒绝 `staged_commit`），因同一步连续第二次未通过且进度量两圈零推进（`6, 6, 6`）判 `提请复评`。按协议执行验收结论，派发全新独立评审进行运行期复评。
- **本轮用量**：无
- **活动墙钟**：约 `0.5 min`
- **下一步**：等待 `Independent Reviewer c3` 返回运行期复评结论。

---

## c3 · 独立评审（运行期复评）

- **模型与强度**：Gemini 4 Neon / High（Antigravity 独立评审子会话）
- **结论**：`继续`（`cycle` 修正估算并推进至 `3/10`，保留旧值 `C = 7`；`status` 维持 `实现中`；`next-step` 置为 `M-01.1` 局部收口 `DEF-03`；已存 `snapshot review-c2` 与 `snapshot approved-c3`，记入工程注意事项 `N-05`）。
- **设计快照与偏离核对**：
  - `diff approved-d1` 仅见状态头推进字段，设计正文零改动，未越过固定约束 6 冻结项。
  - `c = 1` 工作者唯一偏离说明（`capture_composited_sandwich_pixels` 显式 sRGB retag）满足跨机器确定性像素判定目的且经双圈干净克隆复验成立；无其它偏离或未登记决定。
- **上一轮预期逐条核对（对照 `c2 · 验收者` 为 `c = 3` 写下的预期）**：
  1. **预期 1**（`独立评审核实 DEF-01/DEF-02 已闭合且仅余单点、确定、有界的 DEF-03，判继续并按实测修正估算 C（预计 C = 9），签发下一步指向 M-01.1 局部闭合 DEF-03 与回归测试`）：**命中**（独立核查源码 `platforms/macos/prism_macos_host.m:4845-5045,6630-6920,8834-8909,9439-9547`、`src/app/session.mbt:625-774` 与 `evidence/cycle-2/acceptor-{clean-clone-ci,adv-check}.log`，确认 `DEF-01`/`DEF-02` 已闭合、`D-01..D-07` 无假设被证伪、仅余 `DEF-03` 单点状态不对称，判 `继续` 并签发 `M-01.1` 局部收口；估算 `C` 修正为 `10` 而非 `9`，因显式计入本次复评消耗的 1 圈，保留 1 圈后续返工缓冲；证据：`prism-macos-multiwindow-sandwich-and-video-host-review.md`、`prism-macos-multiwindow-sandwich-and-video-host.md` §7）。
- **本轮写下的预期与预计投入（供 `c = 4` 验收核对）**：
  1. **预期 1**：`DEF-03` 及双平面模式切换（`1 -> 0`、`0 -> 1`）× 待提交候选（`has_staged_commit`/`has_staged_overlay_commit`）锁步配对不变量在 `platforms/macos/prism_macos_host.m` 彻底闭合，新增回归用例在 `test_macos_host.m` 先红后绿，干净克隆 `bash scripts/ci.sh` 与 `bash scripts/test-native-host-gate.sh` 零警告全绿（`MACOS_HOST_PASS tests>=85`、`pool_violation_count == 0`、`leaked == 0`、`runtime_clean == 1`）。
  2. **预期 2**：`M-01` 于 `c = 4` 验收通过标为 `已完成`，`remaining_steps(down)` 由 `6` 降至 `5`，`C = 10` 估算在 `c = 4` 核对点成立并解锁 `M-02.1`。
  3. **预计投入**：工作者局部收口 1 步（约 `5–8 min`）+ 验收者干净克隆续验 1 圈（约 `4–5 min`）。
- **偏离说明**：无。
- **证据位置**：
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/prism-macos-multiwindow-sandwich-and-video-host-review.md`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/prism-macos-multiwindow-sandwich-and-video-host.md`（状态头 `cycle: 3/10`、§7 估算修正）
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/prism-macos-multiwindow-sandwich-and-video-host-acceptance.md`（「下一步要达成的结果」）
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/snapshots/review-c2`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/snapshots/approved-c3`
  - 源码核实：`platforms/macos/prism_macos_host.m:4845-5045,6630-6920,8834-8909,9053-9093,9439-9547`、`src/app/session.mbt:625-774`。
- **本轮用量**：无（执行环境未上报 token/费用；付费验证已用 `0 美元`）
- **活动墙钟**：约 `3 min`
- **下一步**：主 agent 按「派发一步」派发（续用或新起）工作者执行 `M-01.1` 局部收口 `DEF-03` 及回归测试后交 `c = 4` 验收。

---

## c4 · 主 agent（续用工作者收口 · M-01.1 `DEF-03`）

- **模型与强度**：Gemini 4 Neon / High（Antigravity 主会话；续用同一步工作者 `Worker M-01.1` 第 2/2 次续用，Gemini 4 Neon / High）
- **结论**：`c = 3` 运行期独立评审已判 `继续`（`cycle: 3/10`，`approved-c3` 已留存），确认 `D-01..D-07` 与 `M-01` 主体无架构失真，仅余 `DEF-03`（`set_split_overlay_plane` × `defer_frame_commit` 待提交候选锁步配对）。按「派发一步」续用 `Worker M-01.1`（`aff99ad9-9b92-47df-9b09-ef8135486771`）转述 `acceptance.md`「未闭合缺陷」与「下一步要达成的结果」做最终收口。
- **本轮用量**：无
- **活动墙钟**：约 `0.5 min`
- **下一步**：等待 `Worker M-01.1` 闭合 `DEF-03`、提交检查点并更新「工作者提案」。

---

## c4 · 工作者（M-01.1 收口 `DEF-03`）

- **模型与强度**：Gemini 4 Neon / High（Antigravity 工作者子会话，同一步续用）
- **结论**：闭合 `DEF-03`（在 `prism_macos_host_set_split_overlay_plane(0/1)` 中通过 `macos_reject_staged_candidates_for_mode_change` 对任意待提交 `has_staged_commit`/`has_staged_overlay_commit` 成对取消并调用桥接拒绝，保持宿主 `text_pool.scene_held` 与 MoonBit `host_confirmed_ids`/`pending_commit` 锁步一致），补齐 `test_m01_def03_macos_deferred_split_overlay_toggle_lockstep_and_resync`（`sync` 与 `async_gpu` 覆盖 `1->0`/`0->0`/`0->1`/`ensure_slot_view`/`1->1` 全部组合），先证修复前红、后证全量门禁绿（`MACOS_HOST_PASS tests=86`）；提交检查点 `2fc595f01c6b4116563a365805b450cdb29af1fb` 并推送 `origin prism-macos-multiwindow-sandwich-and-video-host`，提案将 `M-01` 标为 `待审`。
- **上一轮预期核对（对照 `c3 · 独立评审`）**：由下一独立角色（`c = 4` 验收者）核对。
- **本轮写下的预期与预计投入**：由验收者独立复验并写下下一圈预期。
- **偏离说明**：无。
- **证据位置**：
  - 提交：`2fc595f01c6b4116563a365805b450cdb29af1fb`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-4/def03-before-fix.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-4/ci.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-4/native-host-gate.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/prism-macos-multiwindow-sandwich-and-video-host-acceptance.md`（「工作者提案」）
- **本轮用量**：无（执行环境未上报 token/费用；付费验证已用 `0 美元`）
- **活动墙钟**：约 `6 min`
- **下一步**：交 `c = 4` 验收者在干净克隆上独立复验 `M-01` 与 `DEF-03` 闭合情况。

---

## c4 · 主 agent（派发验收 · M-01.1 `DEF-03` 续验）

- **模型与强度**：Gemini 4 Neon / High（Antigravity 主会话；派发全新独立验收者 `Verifier c4` 使用 Gemini 4 Neon / High）
- **结论**：核对 `Worker M-01.1` 已提交并推送检查点 `2fc595f01c6b4116563a365805b450cdb29af1fb`、代码工作树干净且已覆盖填写 `acceptance.md`「工作者提案」（`M-01` -> `待审`），派发全新独立验收者 `Verifier c4` 在独立干净克隆上复验 `c = 4`。
- **本轮用量**：无
- **活动墙钟**：约 `0.5 min`
- **下一步**：等待 `Verifier c4` 返回验收结论。


---

## c4 · 验收者（M-01.1 收口与 M-01 里程碑验收）

- **模型与强度**：Gemini 4 Neon / High（Antigravity 独立验收者子会话）
- **结论**：`接受`（`M-01` 标为 `已完成`，`milestones: 1/5`，`current-milestone: M-02`，`cycle: 4/10`，`progress: remaining_steps(down): 6, 6, 6, 5`，`next-step` 推进至 `M-02.1`）。
- **设计快照核对**：执行 `diff approved-c3` 验收前输出 `(no differences)`，未越过固定约束 6 冻结项。
- **上一轮预期逐条核对（对照 `c3 · 独立评审` 为 `c = 4` 写下的预期）**：
  1. **预期 1**（`DEF-03` 及双平面模式切换 `1 -> 0`、`0 -> 1` × 待提交候选 `has_staged_commit`/`has_staged_overlay_commit` 锁步配对不变量在 `platforms/macos/prism_macos_host.m` 彻底闭合，新增回归用例先红后绿，干净克隆 `bash scripts/ci.sh` 与 `bash scripts/test-native-host-gate.sh` 零警告全绿，`MACOS_HOST_PASS tests>=85`、`pool_violation_count == 0`、`leaked == 0`、`runtime_clean == 1`）：**命中** — 核验修复前红证 `evidence/cycle-4/def03-before-fix.log`（`EXIT_CODE=1`，`sync` 与 `async_gpu` 均命中 `def03 combo A paired-rejected base staged commit (actual=1 expected=0)`）；在提交 `2fc595f01c6b4116563a365805b450cdb29af1fb` 的独立临时干净克隆上运行 `bash scripts/ci.sh` 与 `bash scripts/test-native-host-gate.sh` 全部退出码 `0`（`native 249/249`、`js 245/245`、`wasm-gc 245/245`、`DOCS_CHECK_PASS docs=4 links=77 scanned_files=160 root_pub=1 app_leaks=0`、`RC_CLEANUP_SELF_TEST_PASS cases=24`、`RC_CLEANUP_PASS files=40 audited_structs=28 violations=0 unknown=0`、`C11_ROUNDTRIP_PASS tests=48`、`MACOS_HOST_PASS tests=86 moonbit_init=1 bytes_rc=7988/7988 menu_live=0 a11y_live=0 ct_live=0 ct_retain_anomalies=0 image_live=0 runtime_clean=1`、`WINDOWS_STATIC_OK`、`EXTERNAL_APP_INTEGRATION_PASS exported=57/57 extra_exports=60/60`，零 `warning:`/`AGX:`/`FAIL`；禁用 AppKit 控件 `git grep` `0` 命中；四只读上游 `dirty=0`）；独立对抗探针（`evidence/cycle-4/acceptor-adv-check.log`）验证暂存态禁用后立即销毁、单平面暂存+丢面+重开+恢复、双平面暂存+关切+2x DPI 缩放+重开+三层真实合成 3/3 全绿（`fails=0 clips=0`）。
  2. **预期 2**（`M-01` 于 `c = 4` 验收通过标为 `已完成`，`remaining_steps(down)` 由 `6` 降至 `5`，`C = 10` 估算在 `c = 4` 核对点成立并解锁 `M-02.1`）：**命中** — `M-01` 已标为 `已完成`（`milestones: 1/5`），`remaining_steps(down)` 降至 `5`，`C = 10` 估算准确成立（实测投入：工作者 `~6 min` vs 预计 `5–8 min`，验收者 `~5 min` vs 预计 `4–5 min`）。
- **缺陷检索行**：
  - `缺陷 | D-02 §3、Task 残余容忍 0 | 生命周期未闭合·platforms/macos | defer_frame_commit==1 双平面候选暂存期间 set_split_overlay_plane(0/1) 单侧取消 staged_overlay_commit 撕裂双平面锁步配对 | DEF-03（已闭合） | 2fc595f01c6b4116563a365805b450cdb29af1fb, evidence/cycle-4/acceptor-clean-clone-ci.log, evidence/cycle-4/acceptor-adv-check.log`
- **本轮写下的预期与预计投入（供 `c = 5` 验收核对）**：
  1. 预期 1：`M-02.1` 完成 `HostEvent::ChildPopupDismissRequested`（tag `31`）、`ViewCtx::on_child_popup_dismiss`、单一权威延迟生命周期队列与非激活无边框透明子 `NSPanel`（超底边坐标、IME `markedText` 不中断、锚点豁免、Layer 1/父窗外点击收起、父窗联动与零泄漏），独立干净克隆全跑 `bash scripts/ci.sh` 与 `bash scripts/test-native-host-gate.sh` 零警告全绿（`MACOS_HOST_PASS tests>=89`、`C11_ROUNDTRIP_PASS tests>=49`、`RC_CLEANUP_PASS violations=0 unknown=0`、`DOCS_CHECK_PASS root_pub=1 app_leaks=0`、`runtime_clean == 1`）。
  2. 预期 2：`M-02` 于 `c = 5` 验收通过标为 `已完成`，`R-02` 标为 `已退休`（`risks: 2/4`），`remaining_steps(down)` 由 `5` 降至 `4`。
  3. 预计投入：工作者 `M-02.1` 1 步（约 `15–22 min`）+ 验收者干净克隆复验 1 圈（约 `5–7 min`）。
- **偏离说明**：无（`M-01` 与 `M-02` 共用同一任务级进度量 `remaining_steps(down)`，按 `progress append 5` 续记同一序列而非重定义同口径新序列）。
- **证据位置**：
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-4/acceptor-clean-clone-ci.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-4/acceptor-clean-clone-gate.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-4/acceptor-adv-check.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/prism-macos-multiwindow-sandwich-and-video-host-acceptance.md`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/prism-macos-multiwindow-sandwich-and-video-host.md`（状态头 `cycle: 4/10`、`current-milestone: M-02`、`milestones: 1/5`、`progress: remaining_steps(down): 6, 6, 6, 5`）
- **本轮用量**：无（执行环境未上报 token/费用；付费验证已用 `0 美元`）
- **活动墙钟**：约 `5 min`
- **下一步**：主 agent 派发新工作者执行 `M-02.1`（见 `acceptance.md`「下一步要达成的结果」）。

---

## c5 · 主 agent（派发工作者 · M-02.1）

- **模型与强度**：Gemini 4 Neon / High（Antigravity 主会话；派发新工作者 `Worker M-02.1` 使用 Gemini 4 Neon / High）
- **结论**：`c = 4` 独立验收已判 `接受`（`M-01` 标为 `已完成`，`milestones: 1/5`，`remaining_steps(down): 5`，`current-milestone: M-02`），核对状态头与 `acceptance.md`「下一步要达成的结果」完全一致，派发全新工作者 `Worker M-02.1` 执行 `M-02.1`（覆盖 `REQ-02`、`REQ-06(部分)`，退休 `R-02`）。
- **交底核实事实线索**：
  - `src/wire/types.mbt:211-212,961-962`、`src/wire/codec.mbt:811-835,923,1631-1665`、`platforms/shared/prism_wire.{h,c}:69,456,620,696,1118,1224`（新增固定 56B `EVENT_TAG_CHILD_POPUP_DISMISS_REQUESTED = 31` 参照位置）；
  - `src/app/blueprint.mbt:20,169,1151`、`src/app/session.mbt:1496-1520,1763`（参照 `CloseInterceptorEntry` / `on_close_requested`；按 `N-04` 使用 `@delta.ScopedCallback[Int32, Unit]` 并在 `OwnerScope::on_cleanup` 与 `AppCore::dispose` 双路径清零，改完运行 `bash scripts/update-mbti.sh`）；
  - 已证实陷阱：① AppKit 常量拼写为 `NSWindowStyleMaskNonactivatingPanel`（小写 `a`）；② `platforms/macos/` 严禁出现 `test-native-hosts.sh:276` 禁令 6 词；③ 按 `N-05` 交验前自查跨 API 状态组合（延迟生命周期队列入队后未排空即关闭/销毁、多弹窗并发、父窗移动/2x 缩放/关闭、锚点设置与清除、Layer 1 外部视图与父窗外真实事件点击）。
- **本轮用量**：无
- **活动墙钟**：约 `0.5 min`
- **下一步**：等待 `Worker M-02.1` 完成检查点提交与「工作者提案」。

---

## c5 · 工作者（M-02.1）

- **模型与强度**：Gemini 4 Neon / High（Antigravity 工作者子会话）
- **结论**：完成 `M-02.1` 全部实现与实证回归，提交检查点 `c217bee1eb964b78bab2719d8948ff25d7460381` 并推送至 `origin prism-macos-multiwindow-sandwich-and-video-host`，提案将 `M-02` 标为 `待审`。
- **上一轮预期核对（对照 `c4 · 验收者`）**：由下一独立角色（`c = 5` 验收者）核对。
- **本轮写下的预期与预计投入**：由验收者独立复验并写下下一圈预期。
- **偏离说明**：无（`PrismChildPopupPanel` 重写 `-constrainFrameRect:toScreen:` 返回原矩形，确保无头与跨显示器场景下超父窗底边展开屏幕坐标不被 AppKit 静默钳制；在 `defer_frame_commit != 0 || has_staged_commit != 0` 下外部点击多弹窗收起走 `dispatch_event_only` 避免覆盖未提交候选帧引发 `PRISM_ERR_POOL_VIOLATION`）。
- **证据位置**：
  - 提交：`c217bee1eb964b78bab2719d8948ff25d7460381`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-5/ci.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-5/native-hosts.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-5/native-host-gate.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/prism-macos-multiwindow-sandwich-and-video-host-acceptance.md`（「工作者提案」）
- **本轮用量**：无（执行环境未上报 token/费用；付费验证已用 `0 美元`）
- **活动墙钟**：约 `22 min`
- **下一步**：交 `c = 5` 验收者在干净克隆上独立复验 `M-02` 与 `R-02` 退休。

---

## c5 · 主 agent（派发验收 · M-02.1）

- **模型与强度**：Gemini 4 Neon / High（Antigravity 主会话；派发全新独立验收者 `Verifier c5` 使用 Gemini 4 Neon / High）
- **结论**：核对 `Worker M-02.1` 已提交并推送检查点 `c217bee1eb964b78bab2719d8948ff25d7460381`、代码工作树干净且已填写 `acceptance.md`「工作者提案」（`M-02` -> `待审`），派发全新独立验收者 `Verifier c5` 在独立干净克隆上复验 `c = 5`。
- **本轮用量**：无
- **活动墙钟**：约 `0.5 min`
- **下一步**：等待 `Verifier c5` 返回验收结论。

---

## c5 · 验收者（M-02.1 与 M-02 里程碑验收）

- **模型与强度**：Gemini 4 Neon / High（Antigravity 独立验收者子会话）
- **结论**：`接受`（`M-02` 标为 `已完成`，`R-02` 标为 `已退休`，`milestones: 2/5`，`risks: 2/4`，`current-milestone: M-03`，`cycle: 5/10`，`progress: remaining_steps(down): 6, 6, 6, 5, 4`，`next-step` 推进至 `M-03.1`；对抗审查检出的双顶层重叠窗口归属缺陷 `DEF-04` 按概念 8「分配」指派为 `M-04` 必达完成条件）。
- **设计快照核对**：执行 `diff approved-c3` 验收前仅含 `c = 4` 状态头推进字段，正文零改动，未越过固定约束 6 冻结项。
- **上一轮预期逐条核对（对照 `c4 · 验收者` 为 `c = 5` 写下的预期）**：
  1. **预期 1**（`M-02.1` 完成 `HostEvent::ChildPopupDismissRequested`（tag `31`）、`ViewCtx::on_child_popup_dismiss`、单一权威延迟生命周期队列与非激活无边框透明子 `NSPanel` 实现与实证测试，独立干净克隆全跑 `bash scripts/ci.sh` 与 `bash scripts/test-native-host-gate.sh` 零警告全绿，`MACOS_HOST_PASS tests>=89`、`C11_ROUNDTRIP_PASS tests>=49`、`RC_CLEANUP_PASS violations=0 unknown=0`、`DOCS_CHECK_PASS root_pub=1 app_leaks=0`、`runtime_clean == 1`）：**命中** — 在提交 `c217bee1eb964b78bab2719d8948ff25d7460381` 的独立临时干净克隆上实跑 `bash scripts/ci.sh`（耗时 `2m8s`）与 `bash scripts/test-native-host-gate.sh`，均退出码 `0` 且零警告/零 `AGX:` 断言：`DOCS_CHECK_PASS docs=4 links=77 scanned_files=160 root_pub=1 app_leaks=0`、`RC_CLEANUP_SELF_TEST_PASS cases=24`、`RC_CLEANUP_PASS files=40 audited_structs=29 closure_enums=2 violations=0 unknown=0`、`native 251/251`、`js 247/247`、`wasm-gc 247/247`、`C11_ROUNDTRIP_PASS tests=49`、`MACOS_HOST_PASS tests=90 moonbit_init=1 bytes_rc=8036/8036 active_sessions=0 active_windows=0 menu_live=0 a11y_live=0 ct_live=0 ct_retain_anomalies=0 image_live=0 runtime_clean=1`、`WINDOWS_STATIC_OK`、`EXTERNAL_APP_INTEGRATION_PASS os=Darwin moonbit_init=1 exported=57/57 extra_exports=60/60`；禁用 AppKit 控件词边界扫描 `0` 命中；四只读上游 `dirty=0`；独立对抗探针实证通过直接 AppKit 移动同步、延迟双平面 `CloseRequested` 放行收口、Layer 0 单次点击不重投及监控回调内重入销毁 50 轮压测（同时检出双顶层重叠窗口外部点击归属缺口 `DEF-04`，分配至 `M-04`）。
  2. **预期 2**（`M-02` 于 `c = 5` 验收通过标为 `已完成`，`R-02` 标为 `已退休`（`risks: 2/4`），`remaining_steps(down)` 由 `5` 降至 `4`）：**命中** — `M-02` 标为 `已完成`（`milestones: 2/5`），`R-02` 标为 `已退休`（`risks: 2/4`），`remaining_steps(down)` 降至 `4`；实测投入（工作者 `~22 min` vs 预计 `15–22 min`，验收者 `~7 min` vs 预计 `5–7 min`）与 `C = 10` 估算吻合。
- **缺陷检索行**：
  - `缺陷 | D-03 §4、REQ-02/REQ-04 | 状态模型缺维度·platforms/macos | macos_handle_child_popup_outside_mouse_event 仅做 2D NSPointInRect 未校验 [event window] 归属，导致双顶层重叠窗口点击另一窗口重叠区域时未收起子弹窗 | DEF-04（开放，分配至 M-04） | c217bee1eb964b78bab2719d8948ff25d7460381, evidence/cycle-5/acceptor-adv-check-v2.log`
- **本轮写下的预期与预计投入（供 `c = 6` 验收核对）**：
  1. 预期 1：`M-03.1` 完成 `platforms/macos/prism_macos_video.{h,m}`、4 处 macOS 脚本同步及 `test_macos_host.m` 硬件视频槽实证测试（红/绿/棋盘格、`'420v'` vs `'420f'` 色彩差异、`contentsGravity`、零 CG 拷贝与 200 轮动态槽位增删/投递压测），独立干净克隆全跑 `bash scripts/ci.sh` 与 `bash scripts/verify-clean-clone.sh` 零警告全绿（`MACOS_HOST_PASS tests>=93`、`VIDEO_ENDURANCE_200_PASS`、`video_slots_live=0`、`video_pools_live=0`、`video_buffers_live=0`、`runtime_clean=1`）。
  2. 预期 2：`M-03` 于 `c = 6` 验收通过标为 `已完成`，`R-03` 标为 `已退休`（`risks: 3/4`），`remaining_steps(down)` 由 `4` 降至 `3`。
  3. 预计投入：工作者 `M-03.1` 1 步（约 `18–25 min`）+ 验收者干净克隆复验 1 圈（约 `6–8 min`）。
- **偏离说明**：无（`M-02` 与 `M-03` 共用任务级进度量 `remaining_steps(down)`，沿用 `c = 4` 做法以 `progress append 4` 续记同一序列；工作者关于 `constrainFrameRect:toScreen:` 与 `defer_frame_commit` 下 `dispatch_event_only` 的两处实现细节经核验均直接满足 `REQ-02` 与 `D-02` 不变量）。
- **证据位置**：
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-5/acceptor-clean-clone-ci.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-5/acceptor-clean-clone-gate.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-5/acceptor-adv-check.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-5/acceptor-adv-check-v2.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/prism-macos-multiwindow-sandwich-and-video-host-acceptance.md`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/prism-macos-multiwindow-sandwich-and-video-host.md`（状态头 `cycle: 5/10`、`current-milestone: M-03`、`milestones: 2/5`、`risks: 2/4`、`progress: remaining_steps(down): 6, 6, 6, 5, 4`）
- **本轮用量**：无（执行环境未上报 token/费用；付费验证已用 `0 美元`）
- **活动墙钟**：约 `7 min`
- **下一步**：主 agent 派发新工作者执行 `M-03.1`（见 `acceptance.md`「下一步要达成的结果」）。

---

## c6 · 主 agent（派发工作者 · M-03.1）

- **模型与强度**：Gemini 4 Neon / High（Antigravity 主会话；派发新工作者 `Worker M-03.1` 使用 Gemini 4 Neon / High）
- **结论**：`c = 5` 独立验收已判 `接受`（`M-02` 标为 `已完成`，`R-02` 标为 `已退休`，`milestones: 2/5`，`risks: 2/4`，`remaining_steps(down): 4`，`current-milestone: M-03`；检出的跨多窗口重叠点击缺陷 `DEF-04` 已结转分配至 `M-04`），核对状态头与 `acceptance.md`「下一步要达成的结果」一致，派发全新工作者 `Worker M-03.1` 执行 `M-03.1`（覆盖 `REQ-03`、`REQ-06(部分)`，退休 `R-03`）。
- **交底核实事实线索**：
  - 4 处 macOS 源文件与框架同步位置：`scripts/build-macos-app.sh:372-408`、`scripts/test-native-hosts.sh:261-303`、`scripts/test-external-app.sh:1471-1493`、`scripts/verify-clean-clone.sh:531-551`（新增 `platforms/macos/prism_macos_video.m` 与 `-framework CoreVideo -framework AVFoundation -framework IOSurface`，禁加 `-framework CoreMedia`）；
  - `platforms/macos/prism_macos_host.h:47,292,736,839-895`（已有 `use_sandwich_probe`、`ensure_slot_view`/`attach_external_view`/`detach_external_view` 与 C/ObjC 条件声明惯例）；
  - `evidence/d0/macos-capability-probe.log` 已实证本机 `IOSurface`-backed `CVPixelBufferPool` (`'420v'`/`'420f'`) + `CVMetalTextureCache` (`R8Unorm` + `RG8Unorm`) + 运行时 MSL NV12->RGB 着色器可用；
  - 已证实陷阱：① `prism_macos_video.h` 须带 `#ifdef __cplusplus extern "C"`（`N-01`），且严禁出现 6 个禁用 AppKit 控件词；② `N-02` 注意 `CAMetalLayer.contentsGravity` 与非等比槽位缩放一致性，并实证 `'420v'` 有限范围与 `'420f'` 全范围色彩差异；③ `N-05` 交验前自查跨 API 状态组合（格式/分辨率热切换、`stride > width` 填充、槽位卸载/重建、窗口缩放/2x DPI、延迟/未渲染直接销毁、非法槽位/空指针/奇数宽高边界、Metal 不可用回退路径）。
- **本轮用量**：无
- **活动墙钟**：约 `0.5 min`
- **下一步**：等待 `Worker M-03.1` 完成检查点提交与「工作者提案」。

---

## c6 · 工作者（M-03.1）

- **模型与强度**：Gemini 4 Neon / High（Antigravity 工作者子会话）
- **结论**：完成 `M-03.1` 全部实现与实证回归，提交检查点 `c00f1a6d515c0091022d1ce113bb2658978600da` 并推送至 `origin prism-macos-multiwindow-sandwich-and-video-host`，提案将 `M-03` 标为 `待审`。
- **上一轮预期核对（对照 `c5 · 验收者`）**：由下一独立角色（`c = 6` 验收者）核对。
- **本轮写下的预期与预计投入**：由验收者独立复验并写下下一圈预期。
- **偏离说明**：无（Metal 路径下同时设置 `CALayer.contentsGravity` 并在着色器按 `ResizeAspect` / `ResizeAspectFill` / `Resize` 计算 NDC/UV 投影，使 `drawableSize` 与非等比槽位缩放语义在离屏读回与在屏渲染严格一致；`PrismVideoHostView::drawRect:` 仅在测试 `in_headless_composite_capture != 0` 下读取 GPU 纹理供 `capture_composited_sandwich_pixels` 合成断言，常规视频投递路径零 CoreGraphics 位图拷贝；另记录一次自查修复：首次编辑误在 `ensure_slot_view` 重复插入 `on_slot_geometry_changed` 导致递归栈溢出，已删除重复调用并加 `in_present` 守卫彻底消除）。
- **证据位置**：
  - 提交：`c00f1a6d515c0091022d1ce113bb2658978600da`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-6/header-and-guards.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-6/native-hosts.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-6/native-host-gate.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-6/ci.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-6/verify-clean-clone.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/prism-macos-multiwindow-sandwich-and-video-host-acceptance.md`（「工作者提案」）
- **本轮用量**：无（执行环境未上报 token/费用；付费验证已用 `0 美元`）
- **活动墙钟**：约 `18 min`（主动工作时间；另经历一次 `lldb` 交互退出阻塞由主 agent 清理）
- **下一步**：交 `c = 6` 验收者在干净克隆上独立复验 `M-03` 与 `R-03` 退休。

---

## c6 · 主 agent（派发验收 · M-03.1）

- **模型与强度**：Gemini 4 Neon / High（Antigravity 主会话；派发全新独立验收者 `Verifier c6` 使用 Gemini 4 Neon / High）
- **结论**：期间因用户提醒排查到 `Worker M-03.1` 调试 `lldb` 卡在 `quit` 交互确认提示，主 agent 强制终止挂起 `lldb` 进程并通知其恢复（记为 1 次人工提示介入）；随后 `Worker M-03.1` 已修复递归并提交推送检查点 `c00f1a6d515c0091022d1ce113bb2658978600da`、代码工作树干净且已填写 `acceptance.md`「工作者提案」（`M-03` -> `待审`）。派发全新独立验收者 `Verifier c6` 在独立干净克隆上复验 `c = 6`。
- **本轮用量**：无
- **活动墙钟**：约 `1 min`
- **下一步**：等待 `Verifier c6` 返回验收结论。

---

## c6 · 验收者（M-03.1 与 M-03 里程碑验收）

- **模型与强度**：Gemini 4 Neon / High（Antigravity 独立验收者子会话）
- **结论**：`接受`（`M-03` 标为 `已完成`，`R-03` 标为 `已退休`，`milestones: 3/5`，`risks: 3/4`，`current-milestone: M-04`，`cycle: 6/10`，`progress: remaining_steps(down): 6, 6, 6, 5, 4, 3`，`next-step` 推进至 `M-04.1` 并结转 `DEF-04` 为 `M-04` 必达完成条件）。
- **设计快照核对**：执行 `diff approved-c3` 验收前仅含 `c = 4`/`c = 5` 状态头推进字段及 `c = 5` 验收者标注 `R-02` 已退休，正文无越界自治修改，未越过固定约束 6 冻结项。
- **上一轮预期逐条核对（对照 `c5 · 验收者` 为 `c = 6` 写下的预期）**：
  1. **预期 1**（`M-03.1` 完成 `platforms/macos/prism_macos_video.{h,m}`、4 处 macOS 脚本同步及 `test_macos_host.m` 硬件视频槽实证测试，独立干净克隆全跑 `bash scripts/ci.sh` 与 `bash scripts/verify-clean-clone.sh` 零警告全绿，`MACOS_HOST_PASS tests>=93`、`VIDEO_ENDURANCE_200_PASS`、`video_slots_live=0`、`video_pools_live=0`、`video_buffers_live=0`、`runtime_clean=1`）：**命中** — 在提交 `c00f1a6d515c0091022d1ce113bb2658978600da` 的独立临时干净克隆上实跑 `bash scripts/ci.sh`、`bash scripts/test-native-host-gate.sh` 与 `bash scripts/verify-clean-clone.sh`（合计耗时 `4m26s`），全部退出码 `0` 且零警告/零 `AGX:` 断言：`DOCS_CHECK_PASS docs=4 links=77 scanned_files=162 root_pub=1 app_leaks=0`、`RC_CLEANUP_SELF_TEST_PASS cases=24`、`RC_CLEANUP_PASS files=40 audited_structs=29 closure_enums=2 violations=0 unknown=0`、`native 251/251`、`js 247/247`、`wasm-gc 247/247`、`C11_ROUNDTRIP_PASS tests=49`、`ENDURANCE_200_MACOS_PASS`、`VIDEO_ENDURANCE_200_PASS rounds=200 frames=400 pool_recreates=350 video_slots_live=0 video_pools_live=0 video_buffers_live=0 video_layers_live=0 cg_image_live=0 runtime_clean=1 rss_delta_kb=13088`、`MACOS_HOST_PASS tests=94 moonbit_init=1 bytes_rc=8442/8442 active_sessions=0 active_windows=0 menu_live=0 a11y_live=0 ct_live=0 ct_retain_anomalies=0 image_live=0 video_slots_live=0 video_pools_live=0 video_buffers_live=0 runtime_clean=1`、`WINDOWS_STATIC_OK`、`EXTERNAL_APP_INTEGRATION_PASS os=Darwin moonbit_init=1 exported=57/57 extra_exports=60/60`、`CLEAN_CLONE_VERIFY_PASS moonbit_init=1 exported=57/57 c11=pass macos=pass`。静态护栏独立复验：`clang++ -x c++`/`-x objective-c++ -std=c++17 -fsyntax-only -Wall -Wextra -Werror` 含 `prism_macos_video.h` 全过、`CoreMedia` `0` 命中、禁用 AppKit 控件 `0` 命中、`prism_macos_video.{h,m}` 零 `CGImage`/`CGBitmapContext`/`CGContext` 调用、4 处 macOS 脚本全部同步、四只读上游 `dirty=0`；独立 8 场景对抗探针（`evidence/cycle-6/acceptor-adv-check.log`）全绿（`ADV_PROBE_SUMMARY fail=0`），实证竖屏视频 `40x160` 三档 `contentsGravity`、`ScrollSlot2Partial` 半裁剪无越界溢出 + `ShiftSlot1` 1x 逻辑尺寸热变更重绘、隐式激活三明治、post-frame `slot_observer` 投递/清理零重入、同 `CVPixelBufferRef` 重复自投递 `CFGetRetainCount` 守恒 + `2x2` NV12 + `clear_video_slot` 复位重力、批准 `CloseRequested` 双路径即时清零视频资源与 `PRISM_ERR_STALE_WINDOW` 拒收、CG/IOSurface 回退 100 轮动态增删压测零泄漏及强切回退后重力切换图层无缝衔接。
  2. **预期 2**（`M-03` 于 `c = 6` 验收通过标为 `已完成`，`R-03` 标为 `已退休`（`risks: 3/4`），`remaining_steps(down)` 由 `4` 降至 `3`）：**命中** — `M-03` 标为 `已完成`（`milestones: 3/5`），`R-03` 标为 `已退休`（`risks: 3/4`），`remaining_steps(down)` 降至 `3`；实测投入（工作者主动约 `18 min` vs 预计 `18–25 min`，验收者约 `9 min` vs 预计 `6–8 min`）与 `C = 10` 估算吻合。
- **缺陷检索行**：本圈无新增、复发或关闭缺陷（`DEF-04` 维持开放，结转至 `M-04` 必达完成条件）。
- **本轮写下的预期与预计投入（供 `c = 7` 验收核对）**：
  1. 预期 1：`M-04.1` 完成 `platforms/macos/prism_macos_app.{h,m}`、4 处 macOS 脚本同步、`CloseRequested` 统一收口、闭合 `DEF-04`（先红后绿）及 `test_macos_host.m` 多窗口/后台 `pthread` 唤醒/异步关闭/双窗重叠点击实证测试，独立干净克隆全跑 `bash scripts/ci.sh`、`bash scripts/test-native-host-gate.sh` 与 `bash scripts/verify-clean-clone.sh` 零警告全绿（`MACOS_HOST_PASS tests>=98`、`VIDEO_ENDURANCE_200_PASS`、全部全局活对象计数为 `0`、`runtime_clean == 1`）。
  2. 预期 2：`M-04` 于 `c = 7` 验收通过标为 `已完成`（`milestones: 4/5`），`DEF-04` 闭合，`remaining_steps(down)` 由 `3` 降至 `2`。
  3. 预计投入：工作者 `M-04.1` 1 步（约 `20–28 min`）+ 验收者干净克隆复验与对抗审查 1 圈（约 `6–9 min`）。
- **偏离说明**：无（`M-03` 与 `M-04` 共用任务级进度量 `remaining_steps(down)`，沿用 `c = 4`/`c = 5` 做法以 `progress append 3` 续记同一序列；工作者关于着色器与 `CALayer.contentsGravity` 一致投影及仅测试期 `in_headless_composite_capture != 0` 触发 `PrismVideoHostView::drawRect:` 读回的实现细节经独立对抗验证均满足 `REQ-03` 与 `D-04` 零 CPU CG 拷贝不变量）。
- **证据位置**：
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-6/acceptor-clean-clone-ci.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-6/acceptor-clean-clone-gate.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-6/acceptor-clean-clone-verify.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-6/acceptor-adv-check.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/prism-macos-multiwindow-sandwich-and-video-host-acceptance.md`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/prism-macos-multiwindow-sandwich-and-video-host.md`（状态头 `cycle: 6/10`、`current-milestone: M-04`、`milestones: 3/5`、`risks: 3/4`、`progress: remaining_steps(down): 6, 6, 6, 5, 4, 3`）
- **本轮用量**：无（执行环境未上报 token/费用；付费验证已用 `0 美元`）
- **活动墙钟**：约 `9 min`
- **下一步**：主 agent 派发新工作者执行 `M-04.1`（见 `acceptance.md`「下一步要达成的结果」，含 `DEF-04` 闭合）。

---

## c7 · 主 agent（派发工作者 · M-04.1）

- **模型与强度**：Gemini 4 Neon / High（Antigravity 主会话；派发新工作者 `Worker M-04.1` 使用 Gemini 4 Neon / High）
- **结论**：`c = 6` 独立验收已判 `接受`（`M-03` 标为 `已完成`，`R-03` 标为 `已退休`，`milestones: 3/5`，`risks: 3/4`，`remaining_steps(down): 3`，`current-milestone: M-04`），核对状态头与 `acceptance.md`「下一步要达成的结果」完全一致，派发全新工作者 `Worker M-04.1` 执行 `M-04.1`（覆盖 `REQ-04`、`REQ-06(部分)` 及结转缺陷 `DEF-04`）。
- **交底核实事实线索**：
  - `platforms/macos/prism_macos_host.h:310-324,783-785` 与 `platforms/macos/prism_macos_host.m:248,5878-5904,10366`：`M-02` 已预置的 `prism_macos_host_lifecycle_delegate_t` 与 `prism_macos_host_set_lifecycle_delegate` 委托接缝（`prism_macos_app` 严禁调用 `prism_bridge_window_set_lifecycle_callbacks` 覆写宿主单槽注册）；
  - `platforms/macos/prism_macos_host.m:993`（`windowShouldClose:`）、`platforms/macos/prism_macos_host.m:5509`（`macos_handle_child_popup_outside_mouse_event`，闭合 `DEF-04` 的位置，须先证修复前红、后证修复后绿）、`platforms/macos/prism_macos_host.m:8261`（单窗 `prism_macos_host_run_loop`，100% 向后兼容）；
  - `platforms/shared/prism_spine_bridge.h:269-286`（`prism_bridge_register_wake` / `unregister_wake` / `request_frame` / `window_is_alive`）；
  - 4 处 macOS 脚本同步位置：`scripts/build-macos-app.sh`、`scripts/test-native-hosts.sh`、`scripts/test-external-app.sh`、`scripts/verify-clean-clone.sh`（同步加入 `platforms/macos/prism_macos_app.m`）；
  - 已证实陷阱：① `prism_macos_app.h` 须带 `#ifdef __cplusplus extern "C"`（`N-01`），且严禁在 `platforms/macos/` 出现 6 个禁用系统控件词；② 窗口/应用销毁前须先 `prism_bridge_unregister_wake` 排空在途回调；③ `CloseRequested` 放行后（`window_is_alive == 0`）须统一走收口清理并跳过 `ack`/`query` 杜绝 `PRISM_ERR_STALE_WINDOW`；④ 如需任何调试命令必须非交互并包裹硬超时，严禁裸跑交互 `lldb`。
- **本轮用量**：无
- **活动墙钟**：约 `0.5 min`
- **下一步**：等待 `Worker M-04.1` 完成检查点提交与「工作者提案」。

---

## c7 · 工作者（M-04.1）

- **模型与强度**：Gemini 4 Neon / High（Antigravity 工作者子会话）
- **结论**：完成 `M-04.1` 全部实现、闭合结转缺陷 `DEF-04`（先红后绿）及 5 项实证回归测试，提交检查点 `675acb21e03c22ab91e217010b54ff838d982d7c` 并推送至 `origin prism-macos-multiwindow-sandwich-and-video-host`，提案将 `M-04` 标为 `待审`。
- **上一轮预期核对（对照 `c6 · 验收者`）**：由下一独立角色（`c = 7` 验收者）核对。
- **本轮写下的预期与预计投入**：由验收者独立复验并写下下一圈预期。
- **偏离说明**：无（`prism_macos_host_destroy` 新增 `on_window_will_destroy` 内部回调以在非托管 `take_ownership == 0` 窗口被调用方直接销毁时同步移除 `prism_macos_app_t` 表项防悬垂指针；`PrismMacosAppDelegate` 实现 `applicationShouldTerminateAfterLastWindowClosed:` 返回 `NO` 由控制器经 `[NSApp stop:nil]` 干净退出而非触发进程 `exit(0)`）。
- **证据位置**：
  - 提交：`675acb21e03c22ab91e217010b54ff838d982d7c`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-7/def04-before-fix.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-7/header-and-guards.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-7/native-host-gate.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-7/ci.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-7/verify-clean-clone.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/prism-macos-multiwindow-sandwich-and-video-host-acceptance.md`（「工作者提案」）
- **本轮用量**：无（执行环境未上报 token/费用；付费验证已用 `0 美元`）
- **活动墙钟**：约 `18 min`
- **下一步**：交 `c = 7` 验收者在干净克隆上独立复验 `M-04` 与 `DEF-04` 闭合情况。

---

## c7 · 主 agent（派发验收 · M-04.1）

- **模型与强度**：Gemini 4 Neon / High（Antigravity 主会话；派发全新独立验收者 `Verifier c7` 使用 Gemini 4 Neon / High）
- **结论**：核对 `Worker M-04.1` 已提交并推送检查点 `675acb21e03c22ab91e217010b54ff838d982d7c`、代码工作树干净且已填写 `acceptance.md`「工作者提案」（`M-04` -> `待审`），派发全新独立验收者 `Verifier c7` 在独立干净克隆上复验 `c = 7`。
- **本轮用量**：无
- **活动墙钟**：约 `0.5 min`
- **下一步**：等待 `Verifier c7` 返回验收结论。

---

## c7 · 验收者（M-04.1、DEF-04 闭合与 M-04 里程碑验收）

- **模型与强度**：Gemini 4 Neon / High（Antigravity 独立验收者子会话）
- **结论**：`接受`（`M-04` 标为 `已完成`，`DEF-04` 标为 `已闭合`，`milestones: 4/5`，`risks: 3/4`，`current-milestone: M-05`，`cycle: 7/10`，`progress: remaining_steps(down): 6, 6, 6, 5, 4, 3, 2`，`next-step` 推进至 `M-05.1`）。
- **设计快照核对**：执行 `diff approved-c3` 验收前仅含 `c = 4`/`c = 5`/`c = 6` 状态头推进字段及 `c = 5`/`c = 6` 验收者标注 `R-02`/`R-03` 已退休，设计正文零越界自治改动，未越过固定约束 6 冻结项。
- **上一轮预期逐条核对（对照 `c6 · 验收者` 为 `c = 7` 写下的预期）**：
  1. **预期 1**（`M-04.1` 完成 `platforms/macos/prism_macos_app.{h,m}`、4 处 macOS 脚本同步、`CloseRequested` 统一收口、闭合 `DEF-04`（先红后绿）及 `test_macos_host.m` 多窗口/后台 `pthread` 唤醒/异步关闭/双窗重叠点击实证测试，独立干净克隆全跑 `bash scripts/ci.sh`、`bash scripts/test-native-host-gate.sh` 与 `bash scripts/verify-clean-clone.sh` 零警告全绿，`MACOS_HOST_PASS tests>=98`、`VIDEO_ENDURANCE_200_PASS`、全部资源活对象归零、`runtime_clean=1`）：**命中** — 核验 `DEF-04` 修复前红证 `evidence/cycle-7/def04-before-fix.log`（`BEFORE_FIX_EXIT_CODE=1`，精准命中 `def04: clicking hostB over hostA anchor MUST dismiss hostA popup 1`）；在提交 `675acb21e03c22ab91e217010b54ff838d982d7c` 的独立临时干净克隆上运行 `bash scripts/ci.sh`、`bash scripts/test-native-host-gate.sh` 与 `bash scripts/verify-clean-clone.sh` 全部退出码 `0`（总耗时 `4m33s`，零编译警告、零 `AGX:` 断言）：`DOCS_CHECK_PASS docs=4 links=77 scanned_files=164 root_pub=1 app_leaks=0`、`RC_CLEANUP_SELF_TEST_PASS cases=24`、`RC_CLEANUP_PASS files=40 audited_structs=29 closure_enums=2 violations=0 unknown=0`、`native 251/251`、`js 247/247`、`wasm-gc 247/247`、`C11_ROUNDTRIP_PASS tests=49`、`ENDURANCE_200_MACOS_PASS`、`VIDEO_ENDURANCE_200_PASS rounds=200 frames=400 pool_recreates=350 video_slots_live=0 video_pools_live=0 video_buffers_live=0 video_layers_live=0 cg_image_live=0 runtime_clean=1 rss_delta_kb=12912`、`MACOS_HOST_PASS tests=99 moonbit_init=1 bytes_rc=8477/8477 active_sessions=0 active_windows=0 menu_live=0 a11y_live=0 ct_live=0 ct_retain_anomalies=0 image_live=0 video_slots_live=0 video_pools_live=0 video_buffers_live=0 runtime_clean=1`、`WINDOWS_STATIC_OK`、`EXTERNAL_APP_INTEGRATION_PASS os=Darwin moonbit_init=1 exported=57/57 extra_exports=60/60`、`CLEAN_CLONE_VERIFY_PASS moonbit_init=1 exported=57/57 c11=pass macos=pass`；静态护栏全绿（`CPP17_HEADER_OK=1`、`OBJCPP17_HEADER_OK=1`、`prism_macos_app.m` 零调用 `prism_bridge_window_set_lifecycle_callbacks`、`CoreMedia` `0` 命中、禁用系统控件 `0` 命中、4 处 macOS 脚本同步、四只读上游 `dirty=0`）；独立 7 场景对抗探针（`evidence/cycle-7/acceptor-adv-check.log`）`ADV_PROBE_SUMMARY fail=0`（覆盖双窗重叠子 `NSPanel` 点击归属、未首帧渲染窗口后台 `pthread` 唤醒及 20 轮连续唤醒、`exit_on_last_window_closed=0/1` 与 0 窗 `app_run`、`enable_close_interception=0` 与绕过 `windowShouldClose:` 直接 `[nsWin close]`、自定义 `open_window_hook` + 延迟队列内批准软关闭 + 双平面同时暂存态批准 `CloseRequested`、非托管附着关闭后调用方销毁零双释放 + `app_run` 回退定时器、以及空指针/负超时/已关闭附着与重入守卫；另记录 2 项非阻塞边界观察于 `acceptance.md`）。
  2. **预期 2**（`M-04` 于 `c = 7` 验收通过标为 `已完成`（`milestones: 4/5`），`DEF-04` 闭合，`remaining_steps(down)` 由 `3` 降至 `2`）：**命中** — `M-04` 标为 `已完成`（`milestones: 4/5`），`DEF-04` 闭合，`remaining_steps(down)` 降至 `2`；实测投入（工作者 `~18 min` vs 预计 `20–28 min`，验收者 `~8 min` vs 预计 `6–9 min`）符合 `C = 10` 估算（剩余 `M-05.1`、`M-05.2` 2 步，余量 3 圈）。
- **缺陷检索行**：
  - `缺陷 | D-03 §4、REQ-02/REQ-04 | 状态模型缺维度·platforms/macos | macos_handle_child_popup_outside_mouse_event 仅做 2D NSPointInRect 未校验 [event window] 归属，导致双顶层重叠窗口点击另一窗口重叠区域时未收起子弹窗 | DEF-04（已闭合） | 675acb21e03c22ab91e217010b54ff838d982d7c, evidence/cycle-7/def04-before-fix.log, evidence/cycle-7/acceptor-clean-clone-ci.log, evidence/cycle-7/acceptor-adv-check.log`
- **本轮写下的预期与预计投入（供 `c = 8` 验收核对）**：
  1. 预期 1：`M-05.1` 完成 `scripts/build-macos-app.sh` 5 项新参数、`scripts/test-external-app.sh` 端到端真 `.app` 打包/运行与非法参数负向对照、以及 `README.mbt.md`/`src/README.mbt.md`/`docs/desktop-architecture-overview.md` 同步，独立干净克隆全跑 `bash scripts/check-docs.sh`、`bash scripts/ci.sh`、`bash scripts/test-native-host-gate.sh`、`bash scripts/test-external-app.sh` 与 `bash scripts/verify-clean-clone.sh` 零警告全绿（`DOCS_CHECK_PASS root_pub=1 app_leaks=0`、`RC_CLEANUP_PASS violations=0 unknown=0`、`MACOS_HOST_PASS tests>=99`、`EXTERNAL_APP_INTEGRATION_PASS` 含自定义 `NSPrincipalClass` + `.mm` + `--custom-main` 实测、`CLEAN_CLONE_VERIFY_PASS`）。
  2. 预期 2：`M-05.1` 于 `c = 8` 验收通过（`M-05` 保持 `开放`），`remaining_steps(down)` 由 `2` 降至 `1`，解锁终步 `M-05.2`（合并 `origin/main` + 三平台 CI 全绿退休 `R-04` + PR 合入 `origin/main`）。
  3. 预计投入：工作者 `M-05.1` 1 步（约 `15–22 min`）+ 验收者干净克隆复验与对抗审查 1 圈（约 `6–8 min`）。
- **偏离说明**：无（`M-04` 与 `M-05` 共用任务级进度量 `remaining_steps(down)`，沿用 `c = 4`..`c = 6` 做法以 `progress append 2` 续记同一序列）。
- **证据位置**：
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-7/acceptor-clean-clone-ci.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-7/acceptor-clean-clone-gate.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-7/acceptor-clean-clone-verify.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-7/acceptor-static-guards.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-7/acceptor-adv-check.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/prism-macos-multiwindow-sandwich-and-video-host-acceptance.md`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/prism-macos-multiwindow-sandwich-and-video-host.md`（状态头 `cycle: 7/10`、`current-milestone: M-05`、`milestones: 4/5`、`risks: 3/4`、`progress: remaining_steps(down): 6, 6, 6, 5, 4, 3, 2`）
- **本轮用量**：无（执行环境未上报 token/费用；付费验证已用 `0 美元`）
- **活动墙钟**：约 `8 min`
- **下一步**：主 agent 派发新工作者执行 `M-05.1`（见 `acceptance.md`「下一步要达成的结果」）。

---

## c8 · 主 agent（派发工作者 · M-05.1）

- **模型与强度**：Gemini 4 Neon / High（Antigravity 主会话；派发新工作者 `Worker M-05.1` 使用 Gemini 4 Neon / High）
- **结论**：`c = 7` 独立验收已判 `接受`（`M-04` 标为 `已完成`，`DEF-04` 标为 `已闭合`，`milestones: 4/5`，`risks: 3/4`，`remaining_steps(down): 2`，`current-milestone: M-05`），核对状态头与 `acceptance.md`「下一步要达成的结果」完全一致，派发全新工作者 `Worker M-05.1` 执行 `M-05.1`（`scripts/build-macos-app.sh` 5 项新参数、`scripts/test-external-app.sh` 端到端真 `.app` 打包/运行与负向参数对照、同步双 README 与 `docs/desktop-architecture-overview.md`，本地 5 大门禁全绿）。
- **交底核实事实线索**：
  - `scripts/build-macos-app.sh:15-208,363-498`（参数解析、编译链接与 `Info.plist` `NSPrincipalClass` 生成位置）；
  - `scripts/test-external-app.sh:1125-1145,2700-2735`（macOS `.app` 打包与 `--extra-export-pkg` 测试落点；新增 macOS 扩展打包测试须置于 `if [[ "$IS_MACOS" -eq 1 ]]; then` 块内保 Linux/Windows 兼容）；
  - `README.mbt.md`、`src/README.mbt.md`（须保持字节级一致）与 `docs/desktop-architecture-overview.md`；
  - 已证实陷阱：① macOS 默认 `bash 3.2` + `set -u` 空数组必须使用 `${ARR[@]+"${ARR[@]}"}`（`N-03`）；② `--extra-native-src` 目标文件使用序号前缀防不同目录同名文件覆盖，且 `.mm`/`.cc`/`.cpp` 自动追加 `-lc++`；③ 公开文档与脚本中严禁出现任何机器私有绝对路径，须通过 `bash scripts/check-docs.sh` 与 `moon fmt --check ./src README.mbt.md`；④ 本步完成后保持 `M-05` 为 `开放`（`M-05.2` 合入 `main` 与三平台 CI 完成后再标 `待审`）。
- **本轮用量**：无
- **活动墙钟**：约 `0.5 min`
- **下一步**：等待 `Worker M-05.1` 完成检查点提交与「工作者提案」。

---

## c8 · 工作者（M-05.1）

- **模型与强度**：Gemini 4 Neon / High（Antigravity 工作者子会话）
- **结论**：完成 `M-05.1` 全部实现、端到端与负向测试及文档同步，提交检查点 `07084564ec15237a604fa5b06c85420dd8a2f1a4` 并推送至 `origin prism-macos-multiwindow-sandwich-and-video-host`，按计划保持 `M-05` 为 `开放`（待 `M-05.2` 合入 `origin/main` 与三平台 CI 完成后再标 `待审`）。
- **上一轮预期核对（对照 `c7 · 验收者`）**：由下一独立角色（`c = 8` 验收者）核对。
- **本轮写下的预期与预计投入**：由验收者独立复验并写下下一圈预期。
- **偏离说明**：无（`--extra-cflags` / `--extra-ldflags` 使用经 `--` 隔离参数的 Node 确定性 POSIX 引号/转义分词器，规避未加引号展开引发的 glob 扩展与 `eval` 注入并支持含空格路径，满足 `D-07`/`N-03` 安全展开目的；另 `src/README.mbt.md` 为指向 `../README.mbt.md` 的符号链接，编辑 `README.mbt.md` 后保持符号链接完整与字节级一致）。
- **证据位置**：
  - 提交：`07084564ec15237a604fa5b06c85420dd8a2f1a4`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-8/check-docs.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-8/check-rc-cleanup.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-8/native-host-gate.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-8/test-external-app.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-8/ci.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-8/verify-clean-clone.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/prism-macos-multiwindow-sandwich-and-video-host-acceptance.md`（「工作者提案」）
- **本轮用量**：无（执行环境未上报 token/费用；付费验证已用 `0 美元`）
- **活动墙钟**：约 `16 min`
- **下一步**：交 `c = 8` 验收者在干净克隆上独立复验 `M-05.1`。

---

## c8 · 主 agent（派发验收 · M-05.1）

- **模型与强度**：Gemini 4 Neon / High（Antigravity 主会话；派发全新独立验收者 `Verifier c8` 使用 Gemini 4 Neon / High）
- **结论**：核对 `Worker M-05.1` 已提交并推送检查点 `07084564ec15237a604fa5b06c85420dd8a2f1a4`、代码工作树干净且已填写 `acceptance.md`「工作者提案」（`M-05` 保持 `开放`），派发全新独立验收者 `Verifier c8` 在独立干净克隆上复验 `c = 8`。
- **本轮用量**：无
- **活动墙钟**：约 `0.5 min`
- **下一步**：等待 `Verifier c8` 返回验收结论。

---

## c8 · 验收者（M-05.1 独立验收）

- **模型与强度**：Gemini 4 Neon / High（Antigravity 独立验收者子会话）
- **结论**：`接受`（`M-05.1` 通过，`M-05` 按计划保持 `开放`，`milestones: 4/5`，`risks: 3/4`，`current-milestone: M-05`，`cycle: 8/10`，`progress: remaining_steps(down): 6, 6, 6, 5, 4, 3, 2, 1`，`next-step` 推进至 `M-05.2`）。
- **设计快照核对**：执行 `diff approved-c3` 验收前仅含 `c = 4`–`c = 7` 状态头推进字段及 `c = 5`/`c = 6` 验收者标注 `R-02`/`R-03` 已退休，设计正文零越界自治改动，未越过固定约束 6 冻结项。
- **上一轮预期逐条核对（对照 `c7 · 验收者` 为 `c = 8` 写下的预期）**：
  1. **预期 1**（`M-05.1` 完成 `scripts/build-macos-app.sh` 5 项新参数、`scripts/test-external-app.sh` 端到端真 `.app` 打包/运行与非法参数负向对照及双 README/`docs/desktop-architecture-overview.md` 同步，独立干净克隆全跑 5 大本地门禁零警告全绿）：**命中** — 在提交 `07084564ec15237a604fa5b06c85420dd8a2f1a4` 的独立临时干净克隆上执行 `check-docs.sh`、`check-rc-cleanup.sh --self-test && check-rc-cleanup.sh`、`test-native-host-gate.sh`、`ci.sh`（内置 `test-external-app.sh`）与 `verify-clean-clone.sh` 全部退出码 `0`（总耗时 `5m8s`，零编译警告、零 `AGX:` 断言）：`DOCS_CHECK_PASS docs=4 links=81 scanned_files=164 root_pub=1 app_leaks=0`、`RC_CLEANUP_SELF_TEST_PASS cases=24 negative_rejected=19 positive_passed=5 temp_cleaned=1`、`RC_CLEANUP_PASS files=40 audited_structs=29 closure_enums=2 violations=0 unknown=0`、`native 251/251`、`js 247/247`、`wasm-gc 247/247`、`C11_ROUNDTRIP_PASS tests=49`、`ENDURANCE_200_MACOS_PASS`、`VIDEO_ENDURANCE_200_PASS rounds=200 frames=400 pool_recreates=350 video_slots_live=0 video_pools_live=0 video_buffers_live=0 video_layers_live=0 cg_image_live=0 runtime_clean=1 rss_delta_kb=12992`、`MACOS_HOST_PASS tests=99 moonbit_init=1 bytes_rc=8475/8475 active_sessions=0 active_windows=0 menu_live=0 a11y_live=0 ct_live=0 ct_retain_anomalies=0 image_live=0 video_slots_live=0 video_pools_live=0 video_buffers_live=0 runtime_clean=1`、`WINDOWS_STATIC_OK`、`EXTERNAL_MACOS_CUSTOM_APP_PASS principal_class=AcmeCustomApplication ping=70 cxx=1 custom_main=1 extra_cflags=1 extra_ldflags=1 video_live=0 app_live=0 moonbit_init=1 bytes_rc=0/0 runtime_clean=1`、`EXTERNAL_MACOS_BUILD_NEG_PASS cases=8`、`EXTERNAL_APP_INTEGRATION_PASS os=Darwin moonbit_init=1 exported=57/57 extra_exports=moonbit_init=1 exported=60/60`、`CLEAN_CLONE_VERIFY_PASS moonbit_init=1 exported=57/57 c11=pass macos=pass`；静态护栏全绿（`BASH32_SYNTAX_OK=1`、`README_SYNC_OK=1`、`FORBIDDEN_MACOS_CONTROLS=0`、`COREMEDIA_HITS=0`、4 处 macOS 脚本同步、4 只读上游 `dirty=0`、文档 API 名称与 `.mbti` 一致）；独立 4 场景 + 8 项扩展负向边界对抗探针（`evidence/cycle-8/acceptor-adv-check.log`）`ADV_PROBE_SUMMARY pass=4 fail=0 neg_cases=8`（覆盖含空格目录与文件名/相对路径/单引号 `-I`/`-Wno-unused-parameter`/转义宏/重复 `--extra-ldflags`/`_Adv_App_2`、纯 `.m` `--custom-main`（无 `-lc++`）+ Node `-v` 选项碰撞、`--extra-native-src` `.cc` 不带 `--custom-main` 保留内置启动器自动 `-lc++` 烟测，及空值/换行/XML/尾斜杠/空引号/`.swift`/不可读文件 8 项负向拒收）。
  2. **预期 2**（`M-05.1` 于 `c = 8` 验收通过并保持 `M-05` 为 `开放`，`remaining_steps(down)` 由 `2` 降至 `1`，解锁 `M-05.2`）：**命中** — `remaining_steps(down)` 降至 `1`，解锁终步 `M-05.2`；本圈实测投入（工作者 `~16 min` vs 预计 `15–22 min`，验收者 `~8 min` vs 预计 `6–8 min`）准确匹配估算（`C = 10`，余 2 圈缓冲覆盖终步 `M-05.2`）。
- **缺陷检索行**：无新增、复发或关闭缺陷（另记录 1 条非阻塞编辑观察于 `acceptance.md`：`docs/desktop-architecture-overview.md` `### 3.4` 排在 `### 3.3` 前）。
- **本轮写下的预期与预计投入（供 `c = 9` 终验核对）**：
  1. `M-05.2` 合并最新 `origin/main`、推送分支并开 PR，GitHub Actions `ubuntu-latest`/`macos-latest`/`windows-latest` 三平台 CI 零警告全绿并 `gh pr merge --merge` 合入 `origin/main`，标 `M-05` 为 `待审`。
  2. `c = 9` 验收者在 `origin/main` 独立干净克隆上复验三平台 CI 记录与全量门禁通过，退休 `R-04`（`risks: 4/4`）、将 `M-05` 标为 `已完成`（`milestones: 5/5`）、`remaining_steps(down)` 降至 `0` 并判任务 `已完成`。
  3. 预计投入：工作者 `M-05.2` 1 步（约 `12–20 min`）+ 验收者 `origin/main` 终验 1 圈（约 `6–8 min`）。
- **偏离说明**：无（工作者采用 Node `--` 隔离 POSIX 分词器，经 `ADV-1`..`ADV-4` 实测满足 `D-07`/`N-03` 全部安全展开与含空格参数目的）。
- **证据位置**：
  - 审验提交：`07084564ec15237a604fa5b06c85420dd8a2f1a4`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-8/acceptor-check-docs.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-8/acceptor-check-rc-cleanup.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-8/acceptor-native-host-gate.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-8/acceptor-clean-clone-ci.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-8/acceptor-clean-clone-verify.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-8/acceptor-static-guards.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-8/acceptor-adv-check.log`
- **本轮用量**：无（执行环境未上报 token/费用；付费验证已用 `0 美元`）
- **活动墙钟**：约 `8 min`
- **下一步**：主 agent 派发新工作者执行终步 `M-05.2`（见 `acceptance.md`「下一步要达成的结果」）。

---

## c9 · 主 agent（派发工作者 · M-05.2 合入 `main` 与三平台 CI）

- **模型与强度**：Gemini 4 Neon / High（Antigravity 主会话；派发新工作者 `Worker M-05.2` 使用 Gemini 4 Neon / High）
- **结论**：`c = 8` 独立验收已判 `接受`（`M-05.1` 通过，`remaining_steps(down): 1`，`M-05` 保持 `开放`），核对状态头与 `acceptance.md`「下一步要达成的结果」完全一致，派发全新工作者 `Worker M-05.2` 执行终步 `M-05.2`（合并最新 `origin/main`、本地 5 门禁复验、推分支开 PR、`ubuntu-latest`/`macos-latest`/`windows-latest` 三平台 CI 全绿退休 `R-04` 并 `gh pr merge --merge` 合入 `origin/main`）。
- **交底核实事实线索**：
  - 严禁把未跟踪的 `docs/prism-macos-multiwindow-sandwich-and-video-host/` 流程目录提交进业务 PR（留待终态由主 agent 落盘同步）；
  - 严格按任务特定说明第 2 条顺序执行：`git fetch origin && git merge --no-edit origin/main`（禁用 rebase） -> 5 大门禁全绿 -> `git push -u origin prism-macos-multiwindow-sandwich-and-video-host` -> `gh pr create --base main --head prism-macos-multiwindow-sandwich-and-video-host --fill`（或 `gh pr ready`） -> `until [ "$(gh pr checks ... --json name --jq 'length' 2>/dev/null || echo 0)" -gt 0 ]; do sleep 3; done` -> `gh pr checks ... --watch`（三平台全绿） -> `gh pr merge prism-macos-multiwindow-sandwich-and-video-host --merge`（严禁传 `--delete-branch`） -> `git fetch origin` 核实 `origin/main` 含合并提交；
  - 若远端 `ubuntu-latest` / `windows-latest` / `macos-latest` CI 发现任何警告或失败（例如 MSVC `-std:c11 -W4 -WX` 或 Linux `-Werror`），在本步内原地修复、重跑本地门禁并推送至三平台全绿后再合入。
- **本轮用量**：无
- **活动墙钟**：约 `0.5 min`
- **下一步**：等待 `Worker M-05.2` 完成三平台 CI 全绿合入 `origin/main` 与「工作者提案」。

---

## c9 · 工作者（M-05.2）

- **模型与强度**：Gemini 4 Neon / High（Antigravity 工作者子会话）
- **结论**：完成 `M-05.2` 全部流程：合并最新 `origin/main`（`Already up to date.`），本地 6 项门禁零警告全绿且 `.deps/{delta,layout,locus,headless}` 保持 `dirty=0`，推送分支并创建 PR `#17`（`https://github.com/fluxionlab/prism/pull/17`），GitHub Actions Run `51244041995`（`ubuntu-latest` `158287146392` / `macos-latest` `158287145945` / `windows-latest` `158287146241`）三平台一次零警告全绿，执行 `gh pr merge prism-macos-multiwindow-sandwich-and-video-host --merge` 合入 `origin/main`（合并提交 `f4a8e70b15a87c34f814cf6e333be170c270d939`，业务 PR 未含流程目录），标 `M-05` 为 `待审`。
- **上一轮预期核对（对照 `c8 · 验收者`）**：由下一独立角色（`c = 9` 验收者）核对。
- **本轮写下的预期与预计投入**：由验收者在 `origin/main` 独立干净克隆上复验并裁定终态。
- **偏离说明**：无。
- **证据位置**：
  - 分支检查点提交：`07084564ec15237a604fa5b06c85420dd8a2f1a4`
  - PR 与合并提交：PR `#17`（`https://github.com/fluxionlab/prism/pull/17`），`origin/main` `f4a8e70b15a87c34f814cf6e333be170c270d939`
  - 三平台 CI Run：`51244041995`（`https://github.com/fluxionlab/prism/actions/runs/51244041995`；Jobs `158287146392` / `158287145945` / `158287146241`）
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-9/merge-and-env.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-9/check-docs.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-9/check-rc-cleanup.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-9/native-host-gate.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-9/ci.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-9/test-external-app.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-9/verify-clean-clone.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-9/deps-post-check.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-9/pr-create.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-9/pr-checks-watch.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-9/pr-checks.json`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-9/ci-run-51244041995.json`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-9/ci-remote-summary.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-9/pr-merge.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-9/pr-view.json`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-9/merged-diff-stat.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/prism-macos-multiwindow-sandwich-and-video-host-acceptance.md`（「工作者提案」）
- **本轮用量**：无（执行环境未上报 token/费用；付费验证已用 `0 美元`）
- **活动墙钟**：约 `21 min`
- **下一步**：交 `c = 9` 验收者在 `origin/main`（`f4a8e70b15a87c34f814cf6e333be170c270d939`）干净克隆上终验 `M-05` 与三平台 CI 记录。

---

## c9 · 主 agent（派发终验 · M-05.2 / `origin/main`）

- **模型与强度**：Gemini 4 Neon / High（Antigravity 主会话；派发全新独立验收者 `Verifier c9` 使用 Gemini 4 Neon / High）
- **结论**：核对 `Worker M-05.2` 已完成 PR `#17` 三平台 CI 一次全绿（Run `51244041995`：`ubuntu-latest` / `macos-latest` / `windows-latest`）并已 `gh pr merge --merge` 合入 `origin/main`（`f4a8e70b15a87c34f814cf6e333be170c270d939`），且已填写 `acceptance.md`「工作者提案」（`M-05` -> `待审`）。派发全新独立验收者 `Verifier c9` 在 `origin/main` 独立干净克隆上复验 `M-05`、三平台 CI 记录及全任务终验。
- **本轮用量**：无
- **活动墙钟**：约 `0.5 min`
- **下一步**：等待 `Verifier c9` 返回终验结论。

---

## c9 · 验收者（独立终验 · M-05.2 / `origin/main` `f4a8e70`）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：**`已完成`**（`M-05` 标为 `已完成`，`milestones: 5/5`；退休 `R-04`，`risks: 4/4`；`remaining_steps(down)` 追加 `0`；`cycle` 推进至 `9/10`；`status` 置为 `已完成`）。
- **设计快照核对**：执行 `diff approved-c3`，仅含 `c = 4`–`c = 8` 状态头推进及 `R-02`/`R-03` 退休标注，设计正文零越界改动，未越过固定约束 6 冻结项。
- **对上一圈（`c = 8`）预期的逐条核对**：
  1. 预期 1（`M-05.2` 合并最新 `origin/main`、推送开 PR、三平台 CI 零警告全绿并 `gh pr merge --merge` 合入 `origin/main`，标 `M-05` 为 `待审`）：**命中** — `gh pr view 17` 证实 `state=MERGED`、`mergeCommit=f4a8e70b15a87c34f814cf6e333be170c270d939`（parents `8cadcb8 0708456`，`git diff 0708456 origin/main` 为空，`origin/main` 流程目录文件数 `0`）；独立审计 Run `51244041995` 三平台日志（`evidence/cycle-9/acceptor-ci-run-51244041995-audit.log`）证实 `ubuntu-latest` / `macos-latest` / `windows-latest` 全部 `SUCCESS` 且 `0` 编译警告（含 `WINDOWS_HOST_PASS tests=82`、`MACOS_HOST_PASS tests=99`、`VIDEO_ENDURANCE_200_PASS`、`C11_ROUNDTRIP_PASS tests=49`、三平台 `EXTERNAL_APP_INTEGRATION_PASS exported=57/57 extra_exports=60/60`）。
  2. 预期 2（`c = 9` 验收者在 `origin/main` 独立临时干净克隆上复验三平台 CI 与全量门禁零警告通过，退休 `R-04`、`M-05` 完成、`remaining_steps=0` 并判 `已完成`）：**命中** — 独立临时干净克隆（`origin/main` `f4a8e70b15a87c34f814cf6e333be170c270d939`）运行 `check-docs.sh`、`check-rc-cleanup.sh --self-test && check-rc-cleanup.sh`、`test-native-host-gate.sh`、`ci.sh`（含 `test-external-app.sh`）与 `verify-clean-clone.sh` 全部退出码 `0`、零警告、零泄漏、四只读上游 `dirty=0`。
  3. 投入核对：预计工作者 `12–20 min` + 验收者 `6–8 min`；实测工作者约 `21 min`（含 CI 等待），验收者约 `6.5 min`，吻合预期。
- **本轮写下的预期与预计投入**：无（任务已达终态 `已完成`，进入主 agent 终态总结、终态文档落盘与队列接力）。
- **同类缺陷检索行**：无（本圈零新增、复发或关闭缺陷）。
- **偏离说明**：无。
- **证据位置**：
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-9/acceptor-ci-run-51244041995-audit.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-9/acceptor-origin-main-setup.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-9/acceptor-static-guards.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-9/acceptor-check-docs.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-9/acceptor-check-rc-cleanup.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-9/acceptor-native-host-gate.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-9/acceptor-clean-clone-ci.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-9/acceptor-clean-clone-verify.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/evidence/cycle-9/acceptor-summary.log`
  - `docs/prism-macos-multiwindow-sandwich-and-video-host/prism-macos-multiwindow-sandwich-and-video-host-acceptance.md`
- **本轮用量**：无（执行环境未上报 token/费用；付费验证已用 `0 美元`）
- **活动墙钟**：约 `6.5 min`
- **下一步**：主 agent 补充任务终止总结并向用户报告，随后提交并合入推送终态流程文档至 `main` 并启动队列接力会话。

---

## 终态总结（主 agent）

- **终止状态与原因**：`已完成` — 全部 3 条核心目标验收契约通过（残余 `0`）、全部 5 个里程碑（`M-01..M-05`）经独立验收者干净克隆复验标 `已完成`（`5/5`）、全部 4 条风险（`R-01..R-04`）实证退休（`4/4`）；PR `#17`（`https://github.com/fluxionlab/prism/pull/17`）在 GitHub Actions `ubuntu-latest` / `macos-latest` / `windows-latest` 三平台零警告一次全绿（Run `51244041995`：`ubuntu-latest` Job `158287146392`、`macos-latest` Job `158287145945`、`windows-latest` Job `158287146241`）并已 `gh pr merge --merge` 合入 `origin/main`（合并提交 `f4a8e70b15a87c34f814cf6e333be170c270d939`），经 `c = 9` 验收者在 `origin/main` 独立临时干净克隆上全量终验通过。
- **立项轮数、圈数与里程碑最终状态**：
  - 立项轮数：`design-round = 1/3`（`d0` 需修订 → `d1` 通过，保存 `approved-d1`）。
  - 实现圈数：`cycle = 9/10`（初始估算 `C = 7`，`c = 3` 运行期复评修正为 `C = 10` 并留存 `approved-c3`，实际 9 圈收口：其中 1 圈为 `c = 3` 运行期复评，8 个实现/验收圈含 `M-01` 2 次局部返工，`M-02`、`M-03`、`M-04`、`M-05.1`、`M-05.2` 连续 5 步全部首验一次通过）。
  - 里程碑最终状态：`M-01` 已完成、`M-02` 已完成、`M-03` 已完成、`M-04` 已完成、`M-05` 已完成（`5/5`）；风险 `R-01..R-04` 全部 `已退休`（`4/4`）。
- **预期核对命中情况**：立项 `d0`/`d1` 预期 `2/2` 命中；实现圈 `c = 1..9` 共 16 条可二元判定预期，13 条命中、3 条未命中（均集中在 `c = 1`/`c = 2` `M-01` 首次/二次验收未立即标 `已完成` 上，`c = 4..9` 连续 6 圈 12/12 全部命中）。
- **评审账本统计**：阻塞问题 `3` 项（`B-01`、`B-02`、`B-03`，全部在 `d1` 闭合 `closed`）、注意事项 `5` 项（`N-01`–`N-05`，全部吸纳）、驳回 `0` 项、转换为风险 `0` 项、范围外 `0` 项。
- **再入次数与原因**：`reentries = 0`（无运行期再设计；`c = 3` 运行期独立复评 1 次，因 `M-01.1` 连续两次未通过与进度两圈零推进触发，结论为 `继续` 并修正 `C: 7 -> 10`）。
- **实现缺陷与验证缺口**：
  - 实现缺陷共 `4` 张（全部已闭合，验证缺口 `0` 个）：
    - `DEF-01`（`生命周期未闭合 · platforms/macos`，逃逸类别 B 用例不足）：`set_split_overlay_plane(1 -> 0 -> resize/DPI -> 1)` 未重建/清零 `overlay_backing_*`；修复提交 `a94a088` 并增双后端回归用例。
    - `DEF-02`（`生命周期未闭合 · platforms/macos`，逃逸类别 B 用例不足）：`commit_pending_frame` 在 overlay 失败前已提交 base 修改 `text_pool.scene_held`；修复提交 `a94a088` 改为先预留容量并先提交 overlay 后提交 base。
    - `DEF-03`（`生命周期未闭合 · platforms/macos`，逃逸类别 B 用例不足）：`defer_frame_commit == 1` 时 `set_split_overlay_plane(0)` 仅取消 `staged_overlay_commit` 撕裂双平面锁步；修复提交 `2fc595f` 统一成对拒绝待提交候选。
    - `DEF-04`（`状态模型缺维度 · platforms/macos`，逃逸类别 B 用例不足）：双顶层重叠窗口时 `macos_handle_child_popup_outside_mouse_event` 未校验 `[event window]` 归属；分配至 `M-04` 并在提交 `675acb2` 闭合与回归锁入。
  - 逃逸类别分布：A 类 `0`、B 类 `4`、C 类 `0`；4 张卡片具体失效因果均不同，零同因复发。
- **进度量完整序列**：`remaining_steps(down): 6, 6, 6, 5, 4, 3, 2, 1, 0`（零换量）。
- **主干既有缺陷及登记**：无（范围外缺陷 `0`；验收记录保留 3 条非阻塞工程观察供后续参考）。
- **对编号要求的取舍**：`REQ-01..REQ-06` 全部按原口径 100% 交付，无取舍或降级。
- **各角色用量合计与实测单位成本**：
  - 执行环境未上报 token/费用（记「无」）；付费验证已用 `0 美元`（硬预算上限 `0 美元`）。
  - 主 agent：约 `16 min` 累计活动墙钟（生成 + `d0`/`d1` 立项与最小实验 + 9 圈派发与终态收口）。
  - 独立评审：2 次首次立项评审（`d0`/`d1`）+ 1 次运行期复评（`c = 3`），复评次数与圈数之比 = `1/9 ≈ 0.11`。
  - 工作者：8 次工作会话（6 个业务步 + `M-01.1` 2 次局部返工：`M-01.1` `26m`+`11m`+`6m`、`M-02.1` `23m`、`M-03.1` 有效活动约 `20m`（不含 `lldb` 挂起等待）、`M-04.1` `18m`、`M-05.1` `16m`、`M-05.2` `21m` 含远程三平台 CI 等待），常规业务步中位工作者墙钟约 `20 min/步`。
  - 验收者：8 圈干净克隆独立复验与对抗审查（`c = 1, 2, 4, 5, 6, 7, 8, 9`），中位每圈验收墙钟约 `7 min/圈`。
- **人工介入次数**：`1` 次（用户询问是否卡住，触发排查并强制终止 `Worker M-03.1` 在 `lldb quit` 交互确认提示上挂起的进程，随后全程恢复无人值守直达终态）。
- **对协议的改进建议**：
  1. 在「资源等待不结束轮次」中将 `lldb` 等调试器纳入显式非交互/硬超时约束清单（如禁止直接 `lldb --batch -o quit` 停在运行中子进程的 `[Y/n]` 确认提示，必须 `-k "process kill" -k "quit"` 并包裹硬超时；证据：`M-03.1` `task-95` 挂起事件）。
  2. 将账本 `N-05` 沉淀为「交给验收前先自查」的一条常态检查项：涉及状态切换/双平面/延迟队列/异步资源的工作者在交验前主动跑一遍「模式切换 × 延迟提交 × 销毁/错误回滚」组合矩阵（本任务 `c = 3` 记入 `N-05` 后，`M-02`–`M-05` 连续 5 步零阻塞首验全过）。
