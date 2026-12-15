# 运行记录：native-ime-and-workspace-host（Q-05 原生输入法闭环与高密度桌面工作台宿主集成）

<!-- generated-by: orchestrated-task | template-sha256: e585c1c01309 | generated-at: 2026-12-15 -->

> 本任务属于队列 `/Users/draco/Work/fluxionlab/prism/main/docs/prism/prism.md`。主 agent 在任何终止出口（状态头 status 为 已完成、停止尝试、不可实现 或 协议失败）写入终态总结并向用户报告之后、启动接力会话之前，必须先把 `docs/native-ime-and-workspace-host/` 的终态记录提交落盘（执行 `git add -A docs/native-ime-and-workspace-host && (git diff --cached --quiet || git commit -m "docs(native-ime-and-workspace-host): record terminal status")` 并确认 `git status --porcelain` 为空；若本任务直接在 `main` 分支执行，紧接着执行 `git pull --rebase origin main && git push origin main` 将该纯文档终态记录推送至远端，无需为此纯文档提交重跑 CI；若本任务在隔离 worktree 执行，仅当终态 status 为 `已完成` 时按第 6 条将终态记录合入并推送 `main`，当终态 status 为 `停止尝试`、`不可实现` 或 `协议失败` 时只执行 `git push -u origin native-ime-and-workspace-host` 保留分支与 worktree 现场，严禁将未验收通过的分支推送至 `main`）。完成上述终态记录同步后，使用 `/Users/draco/Work/fluxionlab/prism/main/prompt/skill/new-antigravity-session.md` 中的方法启动一个新的 chat（执行 `bash /Users/draco/Work/fluxionlab/prism/main/prompt/skill/new_antigravity_session.sh -w /Users/draco/Work/fluxionlab/prism/main --model gemini-4-neon-high 'Please execute /Users/draco/Work/fluxionlab/prism/main/docs/prism/prism.md'`），只要启动并确认输出 conversationId 就可以结束，不要自己执行队列文档。主会话中断后恢复的主 agent 到终态时同样执行本条。

## 立项（d=0）· 主 agent
- **时间**：2026-12-15 20:55–21:05 +0800
- **模型与强度**：Gemini 4 Neon / High
- **结论**：生成任务文件 `docs/native-ime-and-workspace-host/native-ime-and-workspace-host-task.md`（模板哈希 `e585c1c01309`，runner `prompt/skill/cycle.mjs`），完成基线调研与 `d=0` 立项设计 `docs/native-ime-and-workspace-host/native-ime-and-workspace-host.md`（七部分齐全，退休立项期风险 `R-01`、`R-02`，剩余 `R-03..R-06` 排入 `M-01..M-03`，`C=9`），并用 `cycle.mjs` 初始化状态头为 `status: 立项中`、`next-step: 待评审`。
- **上一轮预期核对**：无（首轮立项）。
- **本轮预期与预计投入**：预期独立评审（`d=0`）核验四条件并给出「通过」或可执行的「需要修订」阻塞清单；预计独立评审墙钟 `4–6m`。
- **方法偏离**：无（`rg` 未在默认 PATH 中，自检占位符改用 `grep -n "{{"` 达成同等零残留核验目的；Antigravity 子角色使用 `invoke_subagent(TypeName="self", Model="inherit")` 隔离执行、以 `send_message` 实现同一步续用与双工问答）。
- **证据位置**：
  - `docs/native-ime-and-workspace-host/evidence/d0/baseline_env_and_dag.txt`
  - `docs/native-ime-and-workspace-host/evidence/d0/baseline_ci.log`
  - `docs/native-ime-and-workspace-host/evidence/d0/macos_ime_coord_probe.txt`
  - `docs/native-ime-and-workspace-host/evidence/d0/gh_status.txt`
- **用量**：无
- **活动墙钟**：10m
- **下一步**：派发独立评审（进入方式：首次立项的评审）。


## 首次立项评审（d=0）· 独立评审
- **模型与强度**：Gemini 4 Neon / High
- **结论**：**通过**（0 阻塞问题，4 条非阻塞注意事项 `N-01..N-04` 记入评审账本；四项评审条件全部满足；状态头切换为 `status: 实现中`、`next-step` 指向 `M-01.1`）。
- **上一轮预期核对**：
  - 预期 1（主 agent `d=0`）：「独立评审（`d=0`）核验四条件并给出『通过』或可执行的『需要修订』阻塞清单」→ **命中**（已独立核对源码、包 DAG、`scripts/ci.sh` 实测与 `evidence/d0/*`，给出「通过」结论；证据：`docs/native-ime-and-workspace-host/native-ime-and-workspace-host-review.md`）。
  - 预期 2（主 agent `d=0`）：「预计独立评审墙钟 `4–6m`」→ **命中**（实际活动墙钟 `~4m`）。
- **本轮写下的预期与预计投入**：
  - 预期 1：`M-01.1` 落地 `src/wire/` 与 `platforms/shared/prism_wire.{h,c}` 标签 `12..22` 变长编解码，Clang `-std=c11 -Wall -Wextra -Werror` 零警告通过且既有 15 项 C11 与 16 项 macOS 回归全绿。
  - 预期 2：`M-01.1` 在 `src/app/` 聚合 `focus`/`editor`/`virtual`/`widgets` 并实现 `APP_KIND_WORKSPACE` 确定性回放，在 `native`/`js`/`wasm-gc` 三后端全部通过，实测满足 `100,000` 行窗口化上界、组合期重排与离屏滚回零丢态、4K 光标闪烁 `< 1000 px²` & `text_measure_calls == 0` 及 `is_strictly_clean() == true`。
  - 预期 3：单向无环包依赖、根包 `src/` 零 native 依赖、`.deps/{delta,layout,locus}` 零污染。
  - 预计投入：工作者 `M-01.1` 约 `15–20m` + 独立验收 `c=1` 约 `5m`。
- **方法偏离**：无。
- **证据位置**：
  - 评审账本：`docs/native-ime-and-workspace-host/native-ime-and-workspace-host-review.md`
  - 状态头与设计：`docs/native-ime-and-workspace-host/native-ime-and-workspace-host.md`
  - 验收记录（初始 `M-01.1` 预期）：`docs/native-ime-and-workspace-host/native-ime-and-workspace-host-acceptance.md`
  - 基线复跑证据：独立重跑 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` 全 7 步零警告通过（`native 130/130`、`js 127/127`、`wasm-gc 127/127`、`C11 tests=15`、`macOS tests=16`、`WINDOWS_STATIC_OK`）。
- **用量**：无
- **活动墙钟**：4m
- **下一步**：主 agent 按状态头 `status: 实现中` 与 `next-step` 派发工作者执行 `M-01.1`。

## 派发 M-01.1 · 主 agent
- **时间**：2026-12-15 21:11 +0800
- **模型与强度**：Gemini 4 Neon / High
- **结论**：接收独立评审（`d=0`）结论「通过」（`0` 阻塞项，4 条非阻塞注意 `N-01..N-04`），核对状态头（`status: 实现中`、`next-step: M-01.1`）与验收记录一致，派发工作者执行 `M-01.1`。
- **上一轮预期核对**：预期独立评审核验四条件并给出结论 → **命中**（`d=0` 一次性通过，墙钟约 `5m`）。
- **本轮预期与预计投入**：遵循验收记录中 `M-01.1` 预期；预计工作者墙钟 `15–20m`。
- **证据位置**：`docs/native-ime-and-workspace-host/native-ime-and-workspace-host-review.md`
- **用量**：无
- **活动墙钟**：1m
- **下一步**：等待工作者完成 `M-01.1` 并提交检查点。

## M-01.1 实现（cycle-1）· 工作者
- **时间**：2026-12-15 21:11–21:29 +0800
- **模型与强度**：Gemini 4 Neon / High
- **结论**：完成 `M-01.1` 全部实现与自查：`src/wire/` 与 `platforms/shared/prism_wire.{h,c}` 变长 8 字节对齐上行协议（标签 `12..22`）扩展及正负向测试（含 C11 `test_c11_roundtrip.c` 第 16 项编解码实测）；`src/app/` 单向无环聚合 `focus`/`editor`/`virtual`/`widgets`、统一 `CursorRegistry`、可委托 `TextLayoutQuery`（`N-02`）、DPI 失效覆盖全量文本与编辑器（`N-01`）、`ScrollView(delegate_scroll_offset=true)` + `100,000` 行 `VirtualTable`（`N-04`）及 `APP_KIND_WORKSPACE = 4` 工作台与三后端确定性回放测试；`PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` 全 7 步零警告通过（`native 135/135`、`js 132/132`、`wasm-gc 132/132`、`C11 tests=16 bytes_rc=59/59`、`macOS tests=16 bytes_rc=99/99`、`WINDOWS_STATIC_OK`、`.deps/*` 零污染）；保持 `M-01` 为 `开放` 并提交检查点交独立验收。
- **上一轮预期核对**：工作者不判定自身完成，交验收者独立核验；本步已对照验收记录三条预期产出全部可复验实测证据。
- **本轮预期与预计投入**：预期独立验收者（`cycle=1`）在干净克隆上复验 `M-01.1` 全部不变量通过并接受进入 `M-01.2`；预计验收墙钟 `5m`。
- **方法偏离**：无（按「交给验收前先自查」在 `M-01.1` 额外为 `platforms/shared/prism_wire.{h,c}` 新增第 16 项 C11 编解码往返与负向边界测试，使新建 C11 协议代码在本步即获真实执行验证）。
- **证据位置**：
  - `docs/native-ime-and-workspace-host/evidence/cycle-1/ci_full.txt`
  - `docs/native-ime-and-workspace-host/evidence/cycle-1/dag_and_boundary_check.txt`
  - 工作者提案：`docs/native-ime-and-workspace-host/native-ime-and-workspace-host-acceptance.md`（「工作者提案」段）
- **用量**：无
- **活动墙钟**：18m
- **下一步**：提交 `M-01.1` 检查点并移交主 agent 派发 `cycle=1` 独立验收。

## 派发验收（cycle=1）· 主 agent
- **时间**：2026-12-15 21:30 +0800
- **模型与强度**：Gemini 4 Neon / High
- **结论**：已核对工作者 `M-01.1` 留下干净检查点提交 `a2a6fc5` 与完整「工作者提案」，派发独立验收者执行 `cycle=1` 独立复验。
- **上一轮预期核对**：工作者如期在预计投入（`15–20m`）内完成 `M-01.1`（实测 `18m`），具体代码与门禁达标情况交由独立验收者判定。
- **本轮预期与预计投入**：预期独立验收者在干净克隆上复验 `a2a6fc5` 并给出 `cycle=1` 验收结论与下一步；预计验收墙钟 `5m`。
- **证据位置**：检查点 `a2a6fc5`，验收记录「工作者提案」。
- **用量**：无
- **活动墙钟**：1m
- **下一步**：等待独立验收者完成 `cycle=1`。


## 独立验收（cycle=1）· 验收者
- **时间**：2026-12-15 21:30–21:35 +0800
- **模型与强度**：Gemini 4 Neon / High
- **结论**：**不接受**（在提交 `a2a6fc5` 的干净克隆上完整复验全 7 步门禁零警告通过，但对抗性审查与实测探针发现 2 处位于 `M-01.1` 新增代码的阻塞实现缺陷 `DEF-01`、`DEF-02`；`M-01` 保持 `开放`，`next-step` 仍指向 `M-01.1`，进度量保持 `8`，`cycle` 推进至 `1/9`）。
- **上一轮预期核对**：
  - 预期 1（`src/wire/` 与 `platforms/shared/prism_wire.{h,c}` 标签 `12..22` 编解码、Clang `-std=c11 -Wall -Wextra -Werror` 零警告及 15 项 C11 + 16 项 macOS 回归通过）→ **命中**（干净克隆 `a2a6fc5` 运行 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` 通过，`C11_ROUNDTRIP_PASS tests=16 bytes_rc=59/59`、`MACOS_HOST_PASS tests=16 bytes_rc=99/99`、`WINDOWS_STATIC_OK`；额外严格 `-Wpedantic -Wshadow -Wstrict-prototypes -Wconversion -Wsign-conversion` 对 `prism_wire.c` 零警告；`PRISM_WINDOWS=required` 在 macOS 上返回退出码 `1`；证据：`docs/native-ime-and-workspace-host/evidence/cycle-1/acceptance_verify.txt`）。
  - 预期 2（`VirtualHost` 上 `APP_KIND_WORKSPACE` 确定性回放测试在 `native`/`js`/`wasm-gc` 三后端通过，验证 100k 上界、组合期重排/离屏保活、4K `< 1000 px²` & `text_measure_calls == 0`、`is_strictly_clean() == true`）→ **命中（主测试全绿，但对抗审查发现 `DEF-01`/`DEF-02` 阻塞接受）**（干净克隆三后端 `native 135/135`、`js 132/132`、`wasm-gc 132/132` 全部通过；对抗探针在 `a2a6fc5` 实测复现 `DEF-01` 与 `DEF-02`；证据：`docs/native-ime-and-workspace-host/evidence/cycle-1/acceptance_verify.txt`）。
  - 预期 3（单向无环包依赖、根包 `src/` 零 native 依赖、`.deps/{delta,layout,locus}` 零污染）→ **命中**（干净克隆核验 `src/*/moon.pkg` 与 `src/moon.pkg` 单向无环、`.deps/{delta,layout,locus}` 均 `dirty=0`；证据：`docs/native-ime-and-workspace-host/evidence/cycle-1/acceptance_verify.txt`）。
  - 工作者方法偏离核对：无（`M-01.1` 新增 C11 第 16 项编解码测试符合「交给验收前先自查」目的）。
- **缺陷检索记录**：
  - `缺陷 | 编号要求 2 / 5（协议与 NSTextInputClient 范围语义） | 跨边界丢字段·src/app | 合法大长度 len=2147483647 触发 start+len Int32 溢出反转或截断（及 decode_wire_key_event 直接调用缺 Unicode 标量校验） | DEF-01（阻塞·未闭合） | docs/native-ime-and-workspace-host/evidence/cycle-1/acceptance_verify.txt`
  - `缺陷 | D-02 / 编号要求 3（单一权威光标与快照一致） | 多副本漂移·src/app | pointer_id!=0 时 workspace.mbt:1327 硬编码 pointer_id=0 与 AppSession active_pointer_id 漂移 | DEF-02（阻塞·未闭合） | docs/native-ime-and-workspace-host/evidence/cycle-1/acceptance_verify.txt`
- **本轮预期与预计投入**：
  - 预期 1：`DEF-01` 四处 IME 范围转换（`ImeSetMarkedText`、`ImeInsertText`、`query_ime_substring`、`query_ime_rect_for_range`）在 `len = 2147483647` 下全部无溢出且不误删前文，`decode_wire_key_event` 具合法 Unicode 标量防护。
  - 预期 2：`DEF-02` 消除 `workspace.mbt` 独立硬编码 `pointer_id=0` 光标推导，`pointer_id=1` 悬停分栏分割条时三处光标一致为 `ResizeEW`。
  - 预期 3：最新检查点在干净克隆上 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` 全 7 步零警告通过且 `.deps/*` 零污染。
  - 预计投入：续用同一工作者约 `4–5m` + 独立验收（`cycle=2`）约 `4m`。
- **方法偏离**：无。
- **证据位置**：
  - `docs/native-ime-and-workspace-host/evidence/cycle-1/acceptance_verify.txt`
  - `docs/native-ime-and-workspace-host/native-ime-and-workspace-host-acceptance.md`
- **用量**：无
- **活动墙钟**：5m
- **下一步**：主 agent 续用 `M-01.1` 同一工作者修复 `DEF-01` 与 `DEF-02` 并补充先红后绿回归测试，提交新检查点后进入 `cycle=2` 验收。

## 续用工作者 M-01.1（第 1 次续用）· 主 agent
- **时间**：2026-12-15 21:37 +0800
- **模型与强度**：Gemini 4 Neon / High
- **结论**：接收 `cycle=1` 验收结论「不接受」（检出阻塞缺陷 `DEF-01`、`DEF-02`），按规则续用同一工作者（`2526de5a-4109-4217-96ff-91635a3e34de`，第 1/2 次续用）修复 `DEF-01`、`DEF-02` 并补齐回归测试与先红后绿证据。
- **上一轮预期核对**：预期独立验收者完成干净克隆复验并给出 `cycle=1` 结论 → **命中**（耗时约 `6m`，对抗探针检出 `DEF-01`/`DEF-02` 两处真实实现缺陷）。
- **本轮预期与预计投入**：遵循验收记录中 `cycle=2` 预期；预计工作者续用墙钟 `4–5m`。
- **证据位置**：`docs/native-ime-and-workspace-host/native-ime-and-workspace-host-acceptance.md`
- **用量**：无
- **活动墙钟**：1m
- **下一步**：等待续用工作者提交修复检查点。

## M-01.1 缺陷修复（cycle-2，第 1 次续用）· 工作者
- **时间**：2026-12-15 21:37–21:41 +0800
- **模型与强度**：Gemini 4 Neon / High
- **结论**：按先红后绿流程修复 `DEF-01`（`src/app/session.mbt` 引入单一权威 `saturating_range_end` 消除全部 4 处 IME `(start, len)` `Int32` 溢出，新增 `is_valid_unicode_scalar` 防护 `decode_wire_key_event`）与 `DEF-02`（`active_pointer_id` 与 `AppCore::resolve_cursor()` 收敛至 `AppCore`，消除 `src/app/workspace.mbt` 硬编码 `pointer_id=0` 的第二光标推导副本）；新增两项回归测试先红（`red_before_fix.txt`：`18/20`、`DEF-01` 报 `Some(("", 2, 0)) != Some(("llo", 2, 3))`、`DEF-02` 报 `Arrow != ResizeEW`）后绿（`green_after_fix.txt`：`20/20`），并运行完整 7 步 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` 全绿零警告（`native 137/137`、`js 134/134`、`wasm-gc 134/134`、`C11 tests=16 bytes_rc=59/59`、`macOS tests=16 bytes_rc=99/99`、`WINDOWS_STATIC_OK`、`.deps/*` 零污染）；提交新检查点交 `cycle=2` 独立验收。
- **上一轮预期核对**：工作者不判定自身完成，已对照验收记录三条预期产出先红后绿与全门禁证据交验收者复验。
- **本轮预期与预计投入**：预期 `cycle=2` 独立验收复验闭合 `DEF-01`/`DEF-02` 并接受进入 `M-01.2`；预计验收墙钟 `4m`。
- **方法偏离**：无。
- **证据位置**：
  - `docs/native-ime-and-workspace-host/evidence/cycle-2/red_before_fix.txt`
  - `docs/native-ime-and-workspace-host/evidence/cycle-2/green_after_fix.txt`
  - `docs/native-ime-and-workspace-host/evidence/cycle-2/ci_full.txt`
  - 工作者提案：`docs/native-ime-and-workspace-host/native-ime-and-workspace-host-acceptance.md`（「工作者提案」段）
- **用量**：无
- **活动墙钟**：4m
- **下一步**：提交修复检查点并移交主 agent 派发 `cycle=2` 独立验收。
