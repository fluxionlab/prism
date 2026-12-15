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

## 派发验收（cycle=2）· 主 agent
- **时间**：2026-12-15 21:40 +0800
- **模型与强度**：Gemini 4 Neon / High
- **结论**：核对续用工作者留下干净检查点 `02451c3` 与完整「工作者提案」（含先红后绿证据），派发新独立验收者执行 `cycle=2`。
- **上一轮预期核对**：工作者在 `~3m`（低于预计 `4–5m`）内提交 `DEF-01`/`DEF-02` 修复，是否闭合交独立验收者判定。
- **本轮预期与预计投入**：预期独立验收者在 `02451c3` 干净克隆复验 `DEF-01`/`DEF-02` 并给出 `cycle=2` 结论；预计验收墙钟 `4m`。
- **证据位置**：检查点 `02451c3`。
- **用量**：无
- **活动墙钟**：1m
- **下一步**：等待独立验收者完成 `cycle=2`。


## 独立验收（cycle=2）· 验收者
- **时间**：2026-12-15 21:40–21:44 +0800
- **模型与强度**：Gemini 4 Neon / High
- **结论**：**接受**（在最后代码提交 `02451c3` 的干净克隆 `_build/verify-cycle-2` 上独立完成全 7 步门禁复验、独立先红后绿复现与极端边界对抗探针；`DEF-01` 与 `DEF-02` 全部闭合，无新增实现缺陷或验证缺口；`M-01` 保持 `开放`，进度量记 `8`（`8, 8, 8`），`cycle` 推进至 `2/9`，`next-step` 推进至 `M-01.2`）。
- **上一轮预期核对**：
  - 预期 1（`DEF-01` 四处 IME 范围转换在 `len = 2147483647` 下无溢出且不破坏前文，`decode_wire_key_event` 拒绝非法 `key_arg` 标量）→ **命中**（在干净克隆独立将 prod 文件临时回退至 `a2a6fc5` 复现 `18/20` 失败 `Some(("", 2, 0)) != Some(("llo", 2, 3))`，恢复 `02451c3` 后 `20/20` 通过；独立对抗探针覆盖 `(INT32_MIN, INT32_MIN)`、`(INT32_MIN, INT32_MAX)`、`(INT32_MAX, INT32_MAX)`、负 `len`、wire 拒绝 `rep_start < -1` 及非法代理码位 `0xDFFF`/`0`/`-2147483648`，三后端 `21/21` 全绿；证据：`docs/native-ime-and-workspace-host/evidence/cycle-2/acceptance_verify.txt`）。
  - 预期 2（`DEF-02` 消除 `workspace.mbt` 硬编码 `pointer_id=0`，`pointer_id=1` 悬停分栏分割条时三处光标同为 `ResizeEW`）→ **命中**（独立回退至 `a2a6fc5` 复现 `Arrow != ResizeEW`，恢复 `02451c3` 后通过；全量 grep 确认 `src/app/` 非测试源码仅单一权威 `AppCore::resolve_cursor()`，对抗探针覆盖 `pointer_id=7 -> 2 -> leave` 三后端 `21/21` 全绿；证据：`docs/native-ime-and-workspace-host/evidence/cycle-2/acceptance_verify.txt`）。
  - 预期 3（干净克隆 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` 全 7 步零警告通过且 `.deps/*` 零污染）→ **命中**（干净克隆 `02451c3` 全 7 步 `18s` 零警告通过：`native 137/137`、`js 134/134`、`wasm-gc 134/134`、`moonbit_init=1`、`C11_ROUNDTRIP_PASS tests=16 bytes_rc=59/59 runtime_clean=1`、`MACOS_HOST_PASS tests=16 bytes_rc=99/99 runtime_clean=1`、`WINDOWS_STATIC_OK`、`.deps/{delta,layout,locus}` 均 `dirty=0`，负向门禁 `PRISM_WINDOWS=required` 退出码 `1`；证据：`docs/native-ime-and-workspace-host/evidence/cycle-2/acceptance_verify.txt`）。
  - 投入与偏离核对：上一圈预计续用工作者 `4–5m` + 验收 `4m`，实测工作者 `4m`、验收 `4m`（命中）；工作者无方法偏离。
- **缺陷检索记录**：
  - `缺陷 | 编号要求 2 / 5（协议与 NSTextInputClient 范围语义） | 跨边界丢字段·src/app | 合法大长度 len=2147483647 触发 start+len Int32 溢出及 key_arg 缺 Unicode 标量校验 | DEF-01（已闭合） | 02451c3 / docs/native-ime-and-workspace-host/evidence/cycle-2/acceptance_verify.txt`
  - `缺陷 | D-02 / 编号要求 3（单一权威光标与快照一致） | 多副本漂移·src/app | pointer_id!=0 时 workspace.mbt 硬编码 pointer_id=0 与 AppSession active_pointer_id 漂移 | DEF-02（已闭合） | 02451c3 / docs/native-ime-and-workspace-host/evidence/cycle-2/acceptance_verify.txt`
- **本轮预期与预计投入**：
  - 预期 1：`src/spine_native/` 与 `platforms/shared/prism_spine_bridge.{h,c}` 交付 `D-03` 可选交互回调表与非重入查询导出符号，既有 v2 vtable 与 16 项 macOS 回归零破坏，`moonbit_init == 1`，C11/C++17 零警告且零 OS 头文件 `#include`。
  - 预期 2：`test_c11_roundtrip.c` 新增并全部通过 `APP_KIND_WORKSPACE` 确定性回放、100k 上界、同步 `TextLayoutQuery`/剪贴板回调、IME 组合重排与离屏保活、4K 光标闪烁 `< 1000 px²` & `text_measure_calls == 0` 及销毁 `bytes_rc` 配平 / `runtime_clean=1`，干净克隆全 7 步门禁零警告通过。
  - 预期 3：草稿 PR 已推送并取得三平台 GitHub Actions（`ubuntu-latest`/`macos-latest`/`windows-latest`）全绿证据（关闭 `R-03`/`R-04`），`M-01` 已标 `待审`。
  - 预计投入：工作者 `M-01.2` 约 `15–20m` + 草稿 PR 三平台 CI 约 `6–8m` + 独立验收（`cycle=3`）约 `6m`。
- **方法偏离**：无。
- **证据位置**：
  - `docs/native-ime-and-workspace-host/evidence/cycle-2/acceptance_verify.txt`
  - `docs/native-ime-and-workspace-host/native-ime-and-workspace-host-acceptance.md`
- **用量**：无
- **活动墙钟**：4m
- **下一步**：主 agent 派发新工作者执行 `M-01.2`（`src/spine_native` 与 `platforms/shared` 交互桥接扩展、C11 工作台回放与 4K 微脏区/零泄漏实测、推送开草稿 PR 并标 `M-01` 为 `待审`）。

## 派发 M-01.2 · 主 agent
- **时间**：2026-12-15 21:44 +0800
- **模型与强度**：Gemini 4 Neon / High
- **结论**：接收 `cycle=2` 验收结论「接受」（`DEF-01`、`DEF-02` 均已闭合，`M-01.1` 通过），核对状态头（`cycle: 2/9`、`next-step: M-01.2`）与验收记录一致，派发新工作者执行 `M-01.2`。
- **上一轮预期核对**：预期独立验收者在 `02451c3` 干净克隆复验 `DEF-01`/`DEF-02` 并给出 `cycle=2` 结论 → **命中**（约 `3m` 独立完成先红后绿与极端边界对抗探针，结论「接受」）。
- **本轮预期与预计投入**：遵循验收记录中 `M-01.2` 预期；预计工作者墙钟 `15–20m`（含草稿 PR 三平台 CI `~6–8m`）。
- **证据位置**：`docs/native-ime-and-workspace-host/evidence/cycle-2/acceptance_verify.txt`
- **用量**：无
- **活动墙钟**：1m
- **下一步**：等待工作者完成 `M-01.2`、开启草稿 PR 验证三平台早期 CI 并提交检查点。

## M-01.2 实现（cycle-3）· 工作者
- **时间**：2026-12-15 21:44–22:25 +0800
- **模型与强度**：Gemini 4 Neon / High
- **结论**：完成 `M-01.2` 全部实现、自查与草稿 PR 三平台 CI 实测：在 `src/spine_native/` 与 `platforms/shared/prism_spine_bridge.{h,c}` 落地向后兼容的 `prism_window_interaction_vtable_t`（v1，按 64 位 `window_handle` 路由同步 `caret_rect`/`selection_rects`/`hit_test_point`/`clipboard_write_utf16`/`clipboard_read_utf16`）、5 个非回调期查询/配置导出符号（`prism_window_set_platform`/`prism_window_query_interaction_state`/`prism_window_query_ime_rect_for_range`/`prism_window_query_ime_substring`/`prism_window_query_workspace_snapshot`，均带重入与代际/销毁句柄防护）、变长 `HostEvent` 派发与 `.mbti` 同步；在 `platforms/shared/test_c11_roundtrip.c` 新增 Test 17–19（C11 总数 `19/19`），实测覆盖 `APP_KIND_WORKSPACE` 24 步确定性轨迹与 `VirtualHost` 逐字段一致、100k 窗口化常数上界、同步 `TextLayoutQuery` 与剪贴板回调往返、IME 组合滚动坐标与重排/离屏保活、4K `< 1000 px²` & `text_measure_calls==0` 及零泄漏销毁；本地全 7 步 CI 与 Clang 严格 `-Wpedantic -Wshadow -Wstrict-prototypes -Wconversion -Wsign-conversion` 零警告通过，推送代码提交 `852bd66` 开草稿 PR `#4` 并经 GitHub Actions Run `49556564375` 取得 `ubuntu-latest`/`macos-latest`/`windows-latest`（MSVC `-std:c11 -W4 -WX`）三平台全绿证据，标 `M-01` 为 `待审` 并提交检查点交 `cycle=3` 独立验收。
- **上一轮预期核对**：工作者不判定自身完成，已对照验收记录 `M-01.2` 三条预期产出全部本地与远端三平台可复验实测证据。
- **本轮预期与预计投入**：预期独立验收者（`cycle=3`）在干净克隆复验 `M-01` 全部验收命令与三平台 CI 证据后接受闭合 `M-01`（退休 `R-03`/`R-04`）并推进至 `M-02.1`；预计验收墙钟 `6m`。
- **方法偏离**：无（首次 `macos-latest` CI 作业因 GitHub Actions 队列 15m 被取消，严格遵循「资源等待不结束轮次」在当前会话内重跑 `gh run rerun 49556564375 --failed` 并等待三平台全绿后结束）。
- **证据位置**：
  - `docs/native-ime-and-workspace-host/evidence/cycle-3/ci_full.txt`
  - `docs/native-ime-and-workspace-host/evidence/cycle-3/self_audit.txt`
  - `docs/native-ime-and-workspace-host/evidence/cycle-3/ci_three_platform.txt`
  - 草稿 PR：`https://github.com/fluxionlab/prism/pull/4`，CI Run：`49556564375`（`https://github.com/fluxionlab/prism/actions/runs/49556564375`）
  - 工作者提案：`docs/native-ime-and-workspace-host/native-ime-and-workspace-host-acceptance.md`（「工作者提案」段）
- **用量**：无
- **活动墙钟**：38m（实现与本地自查 `12m` + 三平台 CI 排队等待与重跑 `26m`）
- **下一步**：提交最终检查点并移交主 agent 派发 `cycle=3` 独立验收。

## 派发验收（cycle=3）· 主 agent
- **时间**：2026-12-15 22:25 +0800
- **模型与强度**：Gemini 4 Neon / High
- **结论**：核对工作者 `M-01.2` 留下干净检查点 `3b257f9`（代码提交 `852bd66`，草稿 PR `#4`、CI Run `49556564375`）、`M-01` 已标 `待审` 且「工作者提案」齐全，派发新独立验收者执行 `cycle=3`（含 `M-01` 整里程碑完整验收）。
- **上一轮预期核对**：工作者如期完成 `M-01.2` 代码、本机全门禁与草稿 PR 三平台 CI（实现约 `12m` + CI 等待约 `26m`，受 `macos-latest` 首次排队取消重跑影响），具体质量与里程碑达标交由独立验收者判定。
- **本轮预期与预计投入**：预期独立验收者在 `3b257f9` 干净克隆上完成 `M-01` 全套验收命令、契约核验、三平台 CI 记录审计与对抗审查并给出 `cycle=3` 结论；预计验收墙钟 `6m`。
- **证据位置**：检查点 `3b257f9`、PR `#4`、Run `49556564375`。
- **用量**：无
- **活动墙钟**：1m
- **下一步**：等待独立验收者完成 `cycle=3`。


## 独立验收（cycle=3）· 验收者
- **时间**：2026-12-15 22:25–22:30 +0800
- **模型与强度**：Gemini 4 Neon / High
- **结论**：**接受**（在最后提交 `3b257f9` 的干净克隆 `_build/verify-cycle-3` 上独立完成 `M-01` 整里程碑完整复验、三平台远端 GitHub Actions 日志核验及 ASan+UBSan 对抗探针；0 阻塞实现缺陷，0 验证缺口；`M-01` 标为 `已完成`，`milestones` 更新为 `1/3`，风险 `R-03`/`R-04` 标为 `已退休`、`risks` 更新为 `4/6`，进度量 `未达成的编号要求项(down)` 记 `5`（`8, 8, 8, 5`），`current-milestone` 切换至 `M-02`，`cycle` 推进至 `3/9`，`next-step` 推进至 `M-02.1`）。
- **上一轮预期核对**：
  - 预期 1（`src/spine_native/` 与 `platforms/shared/prism_spine_bridge.{h,c}` 交付 `D-03` 可选交互回调表与 5 个非重入查询导出符号，既有 v2 vtable 与 16 项 macOS 回归零破坏，`moonbit_init == 1`，C11/C++17 零警告且零 OS 头文件 `#include`）→ **命中**（干净克隆 `3b257f9` 实测 `moonbit_init == 1`，`clang -std=c11 -Wall -Wextra -Werror -Wpedantic -Wshadow -Wstrict-prototypes -Wconversion -Wsign-conversion` 与 C++17 `extern "C"` 零警告，`src/spine_native` 与 `platforms/shared` 零 OS 头文件、零块作用域 `extern`，既有 16 项 macOS 与 16 项 Windows 回归零修改通过；证据：`docs/native-ime-and-workspace-host/evidence/cycle-3/acceptance_verify.txt`）。
  - 预期 2（`test_c11_roundtrip.c` 新增并全部通过 `APP_KIND_WORKSPACE` 确定性回放、100k 上界、同步 `TextLayoutQuery`/剪贴板回调、IME 组合重排与离屏保活、4K 光标闪烁 `< 1000 px²` & `text_measure_calls == 0` 及销毁 `bytes_rc` 配平 / `runtime_clean=1`，干净克隆全 7 步门禁零警告通过）→ **命中**（干净克隆 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` `17s` 全 7 步零警告通过：`native 137/137`、`js 134/134`、`wasm-gc 134/134`、`C11_ROUNDTRIP_PASS tests=19 bytes_rc=135/135 runtime_clean=1`、`MACOS_HOST_PASS tests=16 bytes_rc=99/99 runtime_clean=1`、`WINDOWS_STATIC_OK`、`.deps/{delta,layout,locus}` 均 `dirty=0`；负向 `PRISM_WINDOWS=required` 退出码 `1`；额外以 `-fsanitize=address,undefined -fno-sanitize-recover=all` 编译运行全部 19 项 C11 测试与独立对抗探针——覆盖无回调内存剪贴板回退、1200 UTF-16 超长剪贴板/IME 子串堆扩容与释放后防 UAF、80 矩形 `selection_rects` 重试、`>512B` 变长事件堆派发、恶意回调返回 `NaN`/越界计数及双窗口平台隔离——全部零错误通过；证据：`docs/native-ime-and-workspace-host/evidence/cycle-3/acceptance_verify.txt`）。
  - 预期 3（草稿 PR 已推送并取得三平台 GitHub Actions 全绿证据关闭 `R-03`/`R-04`，`M-01` 已标 `待审`）→ **命中**（`gh pr view 4` 与 `gh run view` 核验草稿 PR `#4` 存在，代码提交 `852bd66` 对应 Run `49556564375` 与文档提交 `3b257f9` 对应 Run `49562319908` 均在 `ubuntu-latest`/`macos-latest`/`windows-latest`（MSVC `-std:c11 -W4 -WX`）三平台全绿；`diff 852bd66..3b257f9` 仅含文档文件；证据：`docs/native-ime-and-workspace-host/evidence/cycle-3/acceptance_verify.txt`）。
  - 估算核对点（`M-01` 完成验收后）：设计预计 `M-01` 需 `3` 圈（2 主步 + 1 修复余量），实测恰为 `3` 圈（`cycle=1..3`）；工作者 `M-01.2` 实现耗时 `12m`（预计 `15–20m`），CI 等待 `26m`（因 `macos-latest` 队列取消重跑，合规遵循「资源等待不结束轮次」），总估算 `C = 9` 保持可信，无需调整或复评。工作者无方法偏离。
- **缺陷检索记录**：本圈无新增或复发缺陷。
- **本轮预期与预计投入**：
  - 预期 1：`platforms/macos/prism_macos_text.{h,m}` 基于缓存 `CTFrameRef`/行数组实现零重塑形 `caret_rect`/`selection_rects`/`hit_test_point`（覆盖空串、CJK、Emoji 代理对、多行与左上角 Y-flip），实测重塑形增量 `== 0` 且 `ct_live == 0`。
  - 预期 2：`platforms/macos/prism_macos_host.{h,m}` 完成 `PrismHostView <NSTextInputClient>` 全套方法、屏幕左下角坐标换算、`keyDown:`/`keyUp:`、`scrollWheel:`、真实 `NSPasteboard` 读写、跨界拖拽、`mouseExited:`、5 种 `NSCursor` 映射与 `N-03` 文本追踪扩容，且零 `NSTextField`/`NSTextView` 引用。
  - 预期 3：干净克隆运行 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` 全 7 步零警告通过（`MACOS_HOST_PASS` 既有 16 项 + 新增自测全绿，`bytes_rc` 严格配平，`ct_live == 0`，`runtime_clean == 1`，`.deps/*` 零污染）。
  - 预计投入：工作者 `M-02.1` 约 `15–20m` + 独立验收（`cycle=4`）约 `5m`。
- **方法偏离**：无（`M-02` 沿用同一进度量 `未达成的编号要求项(down)`，直接 `progress append 5` 保持同口径连续序列）。
- **证据位置**：
  - `docs/native-ime-and-workspace-host/evidence/cycle-3/acceptance_verify.txt`
  - `docs/native-ime-and-workspace-host/native-ime-and-workspace-host-acceptance.md`
  - `docs/native-ime-and-workspace-host/native-ime-and-workspace-host.md`
- **用量**：无
- **活动墙钟**：5m
- **下一步**：主 agent 派发新工作者执行 `M-02.1`（`platforms/macos/prism_macos_text.{h,m}` 同步 CoreText 零重塑形查询与 `platforms/macos/prism_macos_host.{h,m}` `NSTextInputClient`/键盘/滚轮/`NSPasteboard`/跨界拖拽/`mouseExited`/5 光标桥接）。

## 派发 M-02.1 · 主 agent
- **时间**：2026-12-15 22:32 +0800
- **模型与强度**：Gemini 4 Neon / High
- **结论**：接收 `cycle=3` 验收结论「接受」（`M-01` 标为 `已完成`，`milestones: 1/3`，风险 `R-03`/`R-04` 退休，`risks: 4/6`，进度量 `8 → 5`，`cycle: 3/9` 命中 `M-01` 3 圈估算核对点），核对状态头与验收记录一致，派发新工作者执行 `M-02.1`。
- **上一轮预期核对**：预期独立验收者在 `3b257f9` 干净克隆完成 `M-01` 全套验收、三平台 CI 核验与对抗审查并给出 `cycle=3` 结论 → **命中**（约 `5m` 完成，含 ASan+UBSan 全套与独立对抗探针，结论「接受」）。
- **本轮预期与预计投入**：遵循验收记录中 `M-02.1` 预期；预计工作者墙钟 `15–20m`。
- **证据位置**：`docs/native-ime-and-workspace-host/evidence/cycle-3/acceptance_verify.txt`
- **用量**：无
- **活动墙钟**：1m
- **下一步**：等待工作者完成 `M-02.1` 并提交检查点。

## M-02.1 实现（cycle-4）· 工作者
- **时间**：2026-12-15 22:32–22:53 +0800
- **模型与强度**：Gemini 4 Neon / High
- **结论**：完成 `M-02.1` 全部实现与自查：在 `platforms/macos/prism_macos_text.{h,m}` 基于缓存 `CTFrameRef`/行数组实现零重塑形的 `caret_rect`/`selection_rects`/`hit_test_point`（覆盖空串、CJK、四字节 Emoji 代理对不劈裂、内嵌 `\0`、多行硬/软换行与左上角 Y-flip，重塑形增量 `== 0`，`ct_live == 0`）；在 `platforms/macos/prism_macos_host.{h,m}` 接入每窗口交互回调表与 `PRISM_PLATFORM_MACOS`、`PrismHostView <NSTextInputClient>` 全套方法与 `firstRectForCharacterRange:` 屏幕左下角坐标换算、`keyDown:`/`keyUp:`（`Cmd` 修饰键）、`scrollWheel:`（精确像素与非精确滚轮）、真实 `NSPasteboard`（含测试隔离 `pasteboardWithUniqueName` + `releaseGlobally`）、跨界负坐标 `mouseDragged:`、`mouseExited:`、`windowDidResignKey:` 失焦取消捕获、5 种 `NSCursor` 动态切换与 `N-03` 动态数组扩容（移除 `PRISM_MACOS_MAX_TRACKED_IDS = 64` 截断上限，实测工作台首帧追踪 `91` 个文本运行）；在 `platforms/macos/test_macos_host.m` 新增 Test 17–18 自测（`MACOS_HOST_PASS tests=18 bytes_rc=115/115 runtime_clean=1`），通过全 7 步 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` 与 ASan+UBSan 18/18 零错误验证；保持 `M-02` 为 `开放` 并提交检查点交 `cycle=4` 独立验收。
- **上一轮预期核对**：工作者不判定自身完成，已对照验收记录 `M-02.1` 三条预期产出完整可复验实测证据交验收者核验。
- **本轮预期与预计投入**：预期 `cycle=4` 独立验收在干净克隆上复验 `M-02.1` 全部不变量通过并接受推进至 `M-02.2`；预计验收墙钟 `5m`。
- **方法偏离**：无。
- **证据位置**：
  - `docs/native-ime-and-workspace-host/evidence/cycle-4/ci_full.txt`
  - `docs/native-ime-and-workspace-host/evidence/cycle-4/self_audit.txt`
  - 工作者提案：`docs/native-ime-and-workspace-host/native-ime-and-workspace-host-acceptance.md`（「工作者提案」段）
- **用量**：无
- **活动墙钟**：20m
- **下一步**：提交 `M-02.1` 检查点并移交主 agent 派发 `cycle=4` 独立验收。

## 派发验收（cycle=4）· 主 agent
- **时间**：2026-12-15 22:56 +0800
- **模型与强度**：Gemini 4 Neon / High
- **结论**：核对工作者 `M-02.1` 留下干净检查点 `9c026b1` 与完整「工作者提案」（保持 `M-02` 为 `开放`），派发新独立验收者执行 `cycle=4` 独立复验与对抗审查。
- **上一轮预期核对**：工作者在预计 `15–20m` 内（实测 `~20m`）提交 `M-02.1`，具体代码与门禁达标交独立验收者判定。
- **本轮预期与预计投入**：预期独立验收者在 `9c026b1` 干净克隆上复验 `M-02.1` 并给出 `cycle=4` 结论；预计验收墙钟 `5m`。
- **证据位置**：检查点 `9c026b1`。
- **用量**：无
- **活动墙钟**：1m
- **下一步**：等待独立验收者完成 `cycle=4`。


## 独立验收（cycle=4）· 验收者
- **时间**：2026-12-15 22:55–23:02 +0800
- **模型与强度**：Gemini 4 Neon / High
- **结论**：**不接受**（在最后代码提交 `9c026b1` 的干净克隆 `_build/verify-cycle-4` 上独立完成全 7 步门禁、ASan+UBSan 18/18 与多组对抗探针复验；门禁全绿，但独立对抗审查与实测探针在 `M-02.1` 新建产品代码中检出 2 处阻塞实现缺陷 `DEF-03`、`DEF-04`；`M-02` 保持 `开放`，`next-step` 维持 `M-02.1`，进度量记 `5`（`8, 8, 8, 5, 5`），`cycle` 推进至 `4/9`）。
- **上一轮预期核对**：
  - 预期 1（`platforms/macos/prism_macos_text.{h,m}` 基于缓存 `CTFrameRef`/行数组实现零重塑形 `caret_rect`/`selection_rects`/`hit_test_point`，覆盖空串/CJK/Emoji/多行/Y-flip，重塑形增量 `== 0` 且 `ct_live == 0`）→ **未命中（检出 `DEF-03`）**（主路径零重塑形、`ct_live == 0` 及多行/截断/越界均通过，但对 `"A你好😀B"` 折叠中代理选区 `[4, 4)` 调用 `prism_macos_text_selection_rects` 返回 `count == 1` 而非 `0`；证据：`docs/native-ime-and-workspace-host/evidence/cycle-4/acceptance_verify.txt`）。
  - 预期 2（`platforms/macos/prism_macos_host.{h,m}` 完成 `<NSTextInputClient>`、屏幕左下角坐标换算、`keyDown:`/`keyUp:`、`scrollWheel:`、真实 `NSPasteboard`、跨界拖拽、`mouseExited:`、5 种 `NSCursor`、`N-03` 动态扩容且零 `NSTextField`/`NSTextView`）→ **未命中（检出 `DEF-04`）**（`<NSTextInputClient>`、Retina 2x 屏幕 Y-flip、`scrollWheel:` 坐标路由、600 UTF-16 `NSPasteboard`、`mouseExited:`、4K `CaretBlinkTick` `28.0 px²` & `0` 重测、`N-03` `drawn_f0=91` 与 0 禁用符号均通过，但 `macos_dispatch_ns_key_event` 无条件回退 `event.characters` 导致真实 AppKit `Ctrl+H` 误判为 `Backspace` 删除字符、`Ctrl+C` 误判为 `Enter` 确认关闭模态窗；证据：`docs/native-ime-and-workspace-host/evidence/cycle-4/acceptance_verify.txt`）。
  - 预期 3（干净克隆运行 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` 全 7 步零警告通过，`MACOS_HOST_PASS`、`bytes_rc` 配平、`ct_live == 0`、`runtime_clean == 1`、`.deps/*` 零污染）→ **命中**（干净克隆 `9c026b1` 耗时 `17.9s` 全 7 步零警告通过：`native 137/137`、`js 134/134`、`wasm-gc 134/134`、`C11 tests=19 bytes_rc=135/135`、`MACOS tests=18 bytes_rc=115/115 runtime_clean=1`、`WINDOWS_STATIC_OK`、负向 `PRISM_WINDOWS=required` 退出码 `1`、严苛 clang `-Wshadow -Wstrict-prototypes` 零警告、ASan+UBSan 18/18 零错误、`.deps/*` 均 `dirty=0`；证据：`docs/native-ime-and-workspace-host/evidence/cycle-4/acceptance_verify.txt`）。
  - 投入与偏离核对：工作者 `M-02.1` 耗时 `20m`（预计 `15–20m`）、本次验收 `7m`（预计 `5m`）；工作者无方法偏离。
- **缺陷检索记录**：
  - `缺陷 | 编号要求 4（CoreText UTF-16 代理对与选区查询） | 状态模型缺维度·platforms/macos | 折叠选区 start==end 落在低代理偏移（[4,4)）时未先判空，经非对称 snap_down/snap_up 误扩为 [3,5) 返回 count=1 | DEF-03（阻塞·未闭合） | docs/native-ime-and-workspace-host/evidence/cycle-4/acceptance_verify.txt`
  - `缺陷 | 编号要求 5（macOS keyDown/keyUp 修饰键与键值映射） | 跨边界丢字段·platforms/macos | AppKit Ctrl+<key> 产生 ASCII 控制码 characters（Ctrl+C=0x03/Ctrl+H=0x08/Ctrl+I/J/M/Y/[）时，chars_ign 非空仍回退 chars 匹配特殊键，导致 Ctrl+H 误删字、Ctrl+C 误确认模态窗 | DEF-04（阻塞·未闭合） | docs/native-ime-and-workspace-host/evidence/cycle-4/acceptance_verify.txt`
- **本轮预期与预计投入**：
  - 预期 1：`DEF-03` 闭合——`prism_macos_text_selection_rects` 对折叠中代理 `[4, 4)` 等任意 `start == end` 返回 `PRISM_OK` 且 `count == 0`，非空半代理 `[3, 4)`/`[4, 5)`/`[5, 4)` 仍覆盖 `[3, 5)`，具先红后绿回归证据。
  - 预期 2：`DEF-04` 闭合——`PrismHostView::keyDown:`/`keyUp:` 对全部同类 AppKit `Ctrl+C/H/I/J/M/Y/[` 按字符键 + `CTRL` 派发（实测 `Ctrl+H` 不删字、`Ctrl+C`/`Ctrl+M`/`Ctrl+J` 不误确认模态窗），且真实特殊键与 `Cmd+A/C/V/Z` 全绿。
  - 预期 3：最新检查点在干净克隆上全 7 步 `ci.sh` 零警告通过、ASan+UBSan 全绿、`ct_live == 0`、`bytes_rc` 配平且 `.deps/*` 零污染。
  - 预计投入：续用同一工作者约 `4–5m` + 独立验收（`cycle=5`）约 `4m`。
- **方法偏离**：无。
- **证据位置**：
  - `docs/native-ime-and-workspace-host/evidence/cycle-4/acceptance_verify.txt`
  - `docs/native-ime-and-workspace-host/native-ime-and-workspace-host-acceptance.md`
  - `docs/native-ime-and-workspace-host/native-ime-and-workspace-host.md`
- **用量**：无
- **活动墙钟**：7m
- **下一步**：主 agent 续用 `M-02.1` 同一工作者修复 `DEF-03` 与 `DEF-04` 并补充先红后绿回归测试，提交新检查点后进入 `cycle=5` 独立验收。

## 续用工作者 M-02.1（第 1 次续用）· 主 agent
- **时间**：2026-12-15 23:04 +0800
- **模型与强度**：Gemini 4 Neon / High
- **结论**：接收 `cycle=4` 验收结论「不接受」（检出阻塞缺陷 `DEF-03`、`DEF-04`），按规则续用同一工作者（`53964610-3586-4263-a5d8-8ba080966fe2`，第 1/2 次续用）修复 `DEF-03`、`DEF-04` 并补齐同类矩阵先红后绿回归证据。
- **上一轮预期核对**：预期独立验收者在 `9c026b1` 干净克隆复验 `M-02.1` 并给出 `cycle=4` 结论 → **命中**（约 `7m` 完成全门禁+ASan/UBSan+对抗审查，检出 `DEF-03`/`DEF-04` 两处真实实现缺陷）。
- **本轮预期与预计投入**：遵循验收记录中 `cycle=5` 预期；预计工作者续用墙钟 `4–5m`。
- **证据位置**：`docs/native-ime-and-workspace-host/native-ime-and-workspace-host-acceptance.md`
- **用量**：无
- **活动墙钟**：1m
- **下一步**：等待续用工作者提交修复检查点。

## M-02.1 缺陷修复（cycle-5，第 1 次续用）· 工作者
- **时间**：2026-12-15 23:04–23:08 +0800
- **模型与强度**：Gemini 4 Neon / High
- **结论**：按先红后绿流程修复 `DEF-03`（`platforms/macos/prism_macos_text.m` 在 `prism_macos_text_selection_rects` 优先拦截全部折叠区间 `start_utf16 == end_utf16`，确保中代理 `[4, 4)`/高代理 `[3, 3)`/越界相同端点一律返回 `PRISM_OK` 且 `count == 0`，同时保留 `[3, 4)`/`[4, 5)`/`[4, 3)`/`[5, 4)` 完整覆盖 `[3, 5)` 与零重塑形）与 `DEF-04`（`platforms/macos/prism_macos_host.m` 在 `macos_dispatch_ns_key_event` 仅于 `charactersIgnoringModifiers` 为空时回退 `characters` 特殊字符映射，一次性消除全部 8 组 AppKit `Ctrl+<key>` 控制码碰撞并保留全部真实特殊键及合成回退）；回归测试先红（`red_before_fix.txt`：`DEF-03` `actual=1 expected=0`、`DEF-04` `actual=4 expected=5`）后绿（`ci_full.txt` 全 7 步零警告、`MACOS_HOST_PASS tests=19 bytes_rc=151/151 runtime_clean=1`、`self_audit.txt` ASan+UBSan 19/19 零错误、`.deps/*` 零污染）；保持 `M-02` 为 `开放` 并提交检查点交 `cycle=5` 独立验收。
- **上一轮预期核对**：工作者不判定自身完成，已对照 `cycle=5` 验收记录三条预期产出先红后绿、全门禁与 ASan+UBSan 证据交验收者独立核验。
- **本轮预期与预计投入**：预期 `cycle=5` 独立验收闭合 `DEF-03`/`DEF-04` 并接受推进至 `M-02.2`；预计验收墙钟 `4m`。
- **方法偏离**：无。
- **证据位置**：
  - `docs/native-ime-and-workspace-host/evidence/cycle-5/red_before_fix.txt`
  - `docs/native-ime-and-workspace-host/evidence/cycle-5/ci_full.txt`
  - `docs/native-ime-and-workspace-host/evidence/cycle-5/self_audit.txt`
  - 工作者提案：`docs/native-ime-and-workspace-host/native-ime-and-workspace-host-acceptance.md`（「工作者提案」段）
- **用量**：无
- **活动墙钟**：4m
- **下一步**：提交修复检查点并移交主 agent 派发 `cycle=5` 独立验收。

## 派发验收（cycle=5）· 主 agent
- **时间**：2026-12-15 23:10 +0800
- **模型与强度**：Gemini 4 Neon / High
- **结论**：核对续用工作者留下干净检查点 `0e420c2` 与完整「工作者提案」（含先红后绿证据与 ASan+UBSan 19/19），派发新独立验收者执行 `cycle=5`。
- **上一轮预期核对**：续用工作者在预计 `4–5m` 内（实测 `4m`）提交 `DEF-03`/`DEF-04` 修复，是否闭合交独立验收者判定。
- **本轮预期与预计投入**：预期独立验收者在 `0e420c2` 干净克隆复验 `DEF-03`/`DEF-04` 并给出 `cycle=5` 结论；预计验收墙钟 `4m`。
- **证据位置**：检查点 `0e420c2`。
- **用量**：无
- **活动墙钟**：1m
- **下一步**：等待独立验收者完成 `cycle=5`。


## 独立验收（cycle=5）· 验收者
- **时间**：2026-12-15 23:10–23:14 +0800
- **模型与强度**：Gemini 4 Neon / High
- **结论**：**接受**（在最后代码提交 `0e420c2` 的干净克隆 `_build/verify-cycle-5` 上独立完成全 7 步门禁复验、独立先红后绿复现、严格警告 + ASan/UBSan 19/19 复验及独立对抗探针；`DEF-03` 与 `DEF-04` 全部闭合，无新增实现缺陷或验证缺口；`M-02` 保持 `开放`，进度量记 `5`（`8, 8, 8, 5, 5, 5`），`cycle` 推进至 `5/9`，`next-step` 推进至 `M-02.2`）。
- **上一轮预期核对**：
  - 预期 1（`DEF-03` 闭合：`prism_macos_text_selection_rects` 对折叠中代理 `[4, 4)` 等任意 `start == end` 返回 `PRISM_OK` 且 `count == 0`，非空半代理 `[3, 4)`/`[4, 5)`/`[5, 4)` 仍覆盖 `[3, 5)`，具先红后绿回归证据）→ **命中**（干净克隆临时回退 prod 至 `9c026b1` 实测 `RED_RC=1`，目标断言 `test_macos_host.m:2004` 报 `actual=1 expected=0`；恢复 `0e420c2` 后 `MACOS_HOST_PASS tests=19`；独立 ASan+UBSan 对抗探针进一步覆盖 `"😀"` `INT32_MIN..INT32_MAX` 折叠（含 `NULL/0`）、越界空区间、`max_rects=0` 部分代理 `BUFFER_TOO_SMALL` 与多行跨行部分代理 `[2,6)`，全部零重塑形且 `ct_live == 0`；证据：`docs/native-ime-and-workspace-host/evidence/cycle-5/acceptance_verify.txt`）。
  - 预期 2（`DEF-04` 闭合：`PrismHostView::keyDown:`/`keyUp:` 对全部同类 AppKit `Ctrl+C/H/I/J/M/Y/[` 不再误判为 `Enter`/`Backspace`/`Tab`/`Escape`，且真实特殊键与 `Cmd+A/C/V/Z` 全绿）→ **命中**（干净克隆临时回退 prod 至 `9c026b1` 实测目标断言 `test_macos_host.m:2480` 报 `actual=4 expected=5`；恢复 `0e420c2` 后 `Test 19` 全绿；独立 ASan+UBSan 对抗探针进一步覆盖大写 `Ctrl+Shift+C/H/I/J/M/Y/{`（含 `keyDown`/`keyUp`）、`Ctrl+Space`、`Ctrl+A`、`kVK_ANSI_A (0x00)` 普通 `'a'`、`Cmd+Z` 及双形态 `Shift+Tab`（`ign='\t'` 与 `0x0019`），`ADVERSARIAL_CYCLE5_PASS bytes_rc=29/29 ct_live=0`；证据：`docs/native-ime-and-workspace-host/evidence/cycle-5/acceptance_verify.txt`）。
  - 预期 3（干净克隆全 7 步 `ci.sh` 零警告通过、ASan+UBSan 全绿、`ct_live == 0`、`bytes_rc` 配平且 `.deps/*` 零污染）→ **命中**（干净克隆 `0e420c2` 全 7 步 `19s` 零警告通过：`native 137/137`、`js 134/134`、`wasm-gc 134/134`、`C11 tests=19 bytes_rc=135/135`、`MACOS tests=19 bytes_rc=151/151 runtime_clean=1`、`WINDOWS_STATIC_OK`；严格 `-Wshadow -Wstrict-prototypes` + ASan/UBSan 19/19 零错误；负向 `PRISM_WINDOWS=required` 退出码 `1`；禁用符号 `0`；`.deps/{delta,layout,locus}` 均 `dirty=0`；证据：`docs/native-ime-and-workspace-host/evidence/cycle-5/acceptance_verify.txt`）。
  - 投入与偏离核对：上一圈预计续用工作者 `4–5m` + 验收 `4m`，实测工作者 `4m`、本次验收 `4m`（命中）；工作者无方法偏离。
- **缺陷检索记录**：
  - `缺陷 | 编号要求 4（CoreText UTF-16 代理对与选区查询） | 状态模型缺维度·platforms/macos | 折叠选区 start==end 落在低代理偏移（[4,4)）时未先判空，经非对称 snap_down/snap_up 误扩为 [3,5) 返回 count=1 | DEF-03（已闭合） | 0e420c2 / docs/native-ime-and-workspace-host/evidence/cycle-5/acceptance_verify.txt`
  - `缺陷 | 编号要求 5（macOS keyDown/keyUp 修饰键与键值映射） | 跨边界丢字段·platforms/macos | AppKit Ctrl+<key> 产生 ASCII 控制码 characters 时 chars_ign 非空仍回退 chars 匹配特殊键，导致 Ctrl+H 误删字、Ctrl+C 误确认模态窗 | DEF-04（已闭合） | 0e420c2 / docs/native-ime-and-workspace-host/evidence/cycle-5/acceptance_verify.txt`
- **本轮预期与预计投入**：
  - 预期 1：`platforms/macos/test_macos_host.m` 固化并通过工作台三端一致轨迹回放（含 100k 窗口化上界）、嵌套滚动中文 IME 离屏下划线像素回读与滚动/2x DPI 屏幕坐标换算、组合期同 key 重排与离屏滚回保活、提交/Emoji/`NSPasteboard`/`Cmd+Z` 及 4K（`3840 × 2160`）光标闪烁 `< 1000 px²` & `text_measure_calls == 0`。
  - 预期 2：`platforms/macos/test_macos_host.m` 实测通过分栏越界负坐标拖拽松开、`Tab` 与模态 `FocusTrap`、滚轮静止指针 `IBeam` ↔ `PointingHand` `NSCursor` 实时切换与 `mouseExited:` 清理，且零 `NSTextField`/`NSTextView` 引用。
  - 预期 3：最新检查点在干净克隆上运行 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` 全 7 步零警告通过、ASan+UBSan 零错误、`ct_live == 0`、`bytes_rc` 配平、`runtime_clean == 1`、`.deps/*` 零污染，且 `M-02` 已标 `待审`。
  - 预计投入：工作者 `M-02.2` 约 `12–16m` + 独立验收（`cycle=6`，含 `M-02` 整里程碑验收）约 `5–6m`。
- **方法偏离**：无。
- **证据位置**：
  - `docs/native-ime-and-workspace-host/evidence/cycle-5/acceptance_verify.txt`
  - `docs/native-ime-and-workspace-host/native-ime-and-workspace-host-acceptance.md`
  - `docs/native-ime-and-workspace-host/native-ime-and-workspace-host.md`
- **用量**：无
- **活动墙钟**：4m
- **下一步**：主 agent 派发新工作者执行 `M-02.2`（扩展 `platforms/macos/test_macos_host.m` 固化工作台端到端三端一致回放与全部 macOS IME/像素/4K 微脏区/拖拽/焦点陷阱/光标切换/零泄漏实测，标 `M-02` 为 `待审`）。

## 派发 M-02.2 · 主 agent
- **时间**：2026-12-15 23:16 +0800
- **模型与强度**：Gemini 4 Neon / High
- **结论**：接收 `cycle=5` 验收结论「接受」（`DEF-03`、`DEF-04` 均已闭合，`M-02.1` 通过），核对状态头（`cycle: 5/9`、`next-step: M-02.2`）与验收记录一致，派发新工作者执行 `M-02.2`。
- **上一轮预期核对**：预期独立验收者在 `0e420c2` 干净克隆复验 `DEF-03`/`DEF-04` 并给出 `cycle=5` 结论 → **命中**（约 `5m` 完成，含独立先红后绿与 ASan+UBSan 对抗探针，结论「接受」）。
- **本轮预期与预计投入**：遵循验收记录中 `M-02.2` 预期；预计工作者墙钟 `12–16m`。
- **证据位置**：`docs/native-ime-and-workspace-host/evidence/cycle-5/acceptance_verify.txt`
- **用量**：无
- **活动墙钟**：1m
- **下一步**：等待工作者完成 `M-02.2`、标 `M-02` 为 `待审` 并提交检查点。

## M-02.2 实现（cycle-6）· 工作者
- **时间**：2026-12-15 23:16–23:24 +0800
- **模型与强度**：Gemini 4 Neon / High
- **结论**：完成 `M-02.2` 全部端到端实测固化与自查：在 `platforms/macos/test_macos_host.m` 新增 Test 20–24（总数 `19 -> 24`），完整覆盖 `APP_KIND_WORKSPACE` 24 步确定性轨迹与 `VirtualHost`/C11 逐字段一致及 100k 窗口化常数上界（`mounted=16`、`scopes=807`、`layout=306`、`scene=337`、`shaped=79`）、`AUTO/Metal` 与 `CG-fallback` 双后端中文组合下划线离屏像素回读（`sub_1x=84`、`base_1x=56`、`sub_scroll=84`、`sub_2x=336`，提交后归零）、滚动与 Retina `2.0x` 左下角屏幕候选窗坐标精确平移且零 CoreText 重塑形、组合期同 key 重排（`-72px`）与第 `5000` 行离屏滚回零丢态、提交/Emoji 代理对不劈裂/真实隔离 `NSPasteboard`/`Cmd+Z`、`3840×2160` 4K 光标闪烁单帧重绘面积 `28.0 px² < 1000 px²`（Metal 上传 `45 px`、0 重测、离屏光标像素 `12 -> 40`）、分栏越界负坐标窗外松开、`Tab`/`Shift+Tab`/模态 `FocusTrap`（含窗外点击拦截）、滚轮静止指针 `IBeam` ↔ `PointingHand` `NSCursor` 实时切换与 `mouseExited:` 清理、右键 `ContextMenu` 及严格零泄漏销毁；并在 `scripts/test-native-hosts.sh` 固化 macOS 禁止 AppKit 控件（`NSTextField`/`NSTextView`/`NSButton`/`NSControl`/`NSScrollView`/`NSTableView`）扫描门禁（正负向资格化通过）。全 7 步 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` 零警告通过（`native 137/137`、`js 134/134`、`wasm-gc 134/134`、`C11 tests=19 bytes_rc=135/135`、`MACOS tests=24 bytes_rc=260/260 runtime_clean=1`、`WINDOWS_STATIC_OK`）、严苛 `-Wshadow -Wstrict-prototypes` + ASan/UBSan 24/24 全绿、负向 `PRISM_WINDOWS=required` 退出码 `1`、`.deps/*` 零污染；将 `M-02` 标为 `待审` 并提交检查点交 `cycle=6` 独立验收。
- **上一轮预期核对**：工作者不判定自身完成，已对照验收记录 `M-02.2` 三条预期产出全部可复验实测证据交验收者独立核验。
- **本轮预期与预计投入**：预期 `cycle=6` 独立验收者在干净克隆上复验 `M-02` 全部验收命令与契约通过、闭合 `M-02`（退休 `R-05`）并推进至 `M-03.1`；预计验收墙钟 `5–6m`。
- **方法偏离**：无。
- **证据位置**：
  - `docs/native-ime-and-workspace-host/evidence/cycle-6/ci_full.txt`
  - `docs/native-ime-and-workspace-host/evidence/cycle-6/self_audit.txt`
  - 工作者提案：`docs/native-ime-and-workspace-host/native-ime-and-workspace-host-acceptance.md`（「工作者提案」段）
- **用量**：无
- **活动墙钟**：8m
- **下一步**：提交 `M-02.2` 检查点并移交主 agent 派发 `cycle=6` 独立验收。

## 派发验收（cycle=6）· 主 agent
- **时间**：2026-12-15 23:29 +0800
- **模型与强度**：Gemini 4 Neon / High
- **结论**：核对工作者 `M-02.2` 留下干净检查点 `7bef1b0`、`M-02` 已标 `待审` 且「工作者提案」齐全，派发新独立验收者执行 `cycle=6`（含 `M-02` 整里程碑完整验收）。
- **上一轮预期核对**：工作者在 `~8m`（低于预计 `12–16m`）内提交 `M-02.2` 全部端到端 macOS 实测并标 `M-02` `待审`，是否满足 `M-02` 整里程碑交由独立验收者判定。
- **本轮预期与预计投入**：预期独立验收者在 `7bef1b0` 干净克隆上完成 `M-02` 全套验收命令、契约核验、ASan+UBSan 与对抗审查并给出 `cycle=6` 结论；预计验收墙钟 `5–6m`。
- **证据位置**：检查点 `7bef1b0`。
- **用量**：无
- **活动墙钟**：1m
- **下一步**：等待独立验收者完成 `cycle=6`。


## 独立验收（cycle=6）· 验收者
- **时间**：2026-12-15 23:29–23:35 +0800
- **模型与强度**：Gemini 4 Neon / High
- **结论**：**接受**（在最后代码提交 `7bef1b0` 的干净克隆 `_build/verify-cycle-6` 上独立完成 `M-02` 整里程碑全套验收命令、严格警告 + ASan/UBSan 24/24、负向门禁资格化与 4 组独立对抗探针；0 实现缺陷，0 验证缺口；`M-02` 标为 `已完成`，`milestones` 更新为 `2/3`，风险 `R-05` 标为 `已退休`、`risks` 更新为 `5/6`，进度量 `未达成的编号要求项(down)` 记 `3`（`8, 8, 8, 5, 5, 5, 3`），`current-milestone` 切换至 `M-03`，`cycle` 推进至 `6/9`，`next-step` 推进至 `M-03.1`）。
- **上一轮预期核对**：
  - 预期 1（`platforms/macos/test_macos_host.m` 固化并通过工作台三端一致轨迹回放与 100k 上界、嵌套滚动中文 IME 离屏下划线像素与滚动/2x DPI 屏幕坐标、组合期重排与离屏滚回保活、提交/Emoji/`NSPasteboard`/`Cmd+Z` 及 4K 光标闪烁 `< 1000 px²` & `text_measure_calls == 0`）→ **命中**（干净克隆 `7bef1b0` 运行 `test_macos_host` Test 20–23 全绿：24 步轨迹逐项与 `src/app/workspace_test.mbt` 及 `test_c11_roundtrip.c` Test 18 1:1 吻合，`mounted=16`/`scopes=807`/`layout=306`/`scene=337`/`shaped=79`；`AUTO/Metal` 与 `CG-fallback` 双后端下划线像素 `sub_1x=84`/`base_1x=56`/`sub_scroll=84`/`sub_2x=336` 且提交后归零；4K 视口 `area_off=28.0`/`area_on=28.0 < 1000`、`metal_px=45`、`0` 重测、`caret_dark=12->40`；证据：`docs/native-ime-and-workspace-host/evidence/cycle-6/acceptance_verify.txt`）。
  - 预期 2（`platforms/macos/test_macos_host.m` 实测通过分栏越界负坐标拖拽松开、`Tab` 与模态 `FocusTrap`、滚轮静止指针 `IBeam` ↔ `PointingHand` `NSCursor` 实时切换与 `mouseExited:` 清理，且零 `NSTextField`/`NSTextView` 引用）→ **命中**（Test 24 全绿 `cursor_changes=13`、`hit_tests=2`、`ct_live=0`；`scripts/test-native-hosts.sh` 固化禁止 AppKit 控件扫描门禁，在干净克隆注入 `NSTextField` 负向探针确以退出码 `1` 拦截；证据：`docs/native-ime-and-workspace-host/evidence/cycle-6/acceptance_verify.txt`）。
  - 预期 3（干净克隆全 7 步 `ci.sh` 零警告通过、ASan+UBSan 零错误、`ct_live == 0`、`bytes_rc` 配平、`runtime_clean == 1`、`.deps/*` 零污染且 `M-02` 已标 `待审`）→ **命中**（干净克隆 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` `18.6s` 全 7 步零警告通过：`native 137/137`、`js 134/134`、`wasm-gc 134/134`、`moonbit_init=1`、`C11 tests=19 bytes_rc=135/135`、`MACOS tests=24 bytes_rc=260/260 runtime_clean=1`、`WINDOWS_STATIC_OK`、`.deps/{delta,layout,locus}` 均 `dirty=0`；负向 `PRISM_WINDOWS=required` 退出码 `1`；严格 `-Wshadow -Wstrict-prototypes` + ASan/UBSan 24/24 全绿；4 组独立对抗探针——直接 `<NSTextInputClient>` `NSAttributedString`/空串取消与非空 `replacementRange`/`unmarkText`/`>256` 堆路径/`doCommandBySelector:`、非零原点+Live Resize+1.25x DPI+非精确滚轮、双工作台多窗并发隔离、CoreText 尾随 `\n` 与 `max_lines=1`——`ADV_CYCLE6_PASS bytes_rc=28/28 runtime_clean=1`；证据：`docs/native-ime-and-workspace-host/evidence/cycle-6/acceptance_verify.txt`）。
  - 估算核对点（`M-02` 完成验收后）：设计预计 `M-02` 需 `3` 圈（2 主步 + 1 修复余量），实测恰为 `3` 圈（`cycle=4..6`）；`M-02.2` 工作者耗时 `8m`（预计 `12–16m`），本次验收 `6m`（预计 `5–6m`）；累计 `6/9` 圈完成 `2/3` 里程碑，总估算 `C = 9` 高度精准，无需调整或复评。工作者无方法偏离。
- **缺陷检索记录**：本圈无新增或复发缺陷。
- **本轮预期与预计投入**：
  - 预期 1：`platforms/windows/{prism_windows_text,prism_windows_host,test_windows_host}.{h,cpp}` 与 `scripts/test-native-hosts.sh`（链接 `imm32.lib` + 扩展非 Windows 静态与禁用子控件检查）落地，本机干净克隆运行 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` 全 7 步零警告通过（`WINDOWS_STATIC_OK`、`PRISM_WINDOWS=required` 退出码非零、`.deps/*` 零污染）。
  - 预期 2：推送至草稿 PR `#4` 的最新提交在 GitHub Actions 取得 `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台全绿，且 `windows-latest` 日志证实 `WINDOWS_HOST_PASS`、24 步工作台一致与 100k 上界、IMM32 下划线离屏像素与物理 DPI 候选框坐标、重排/离屏保活、Emoji/`CF_UNICODETEXT`/`Ctrl+Z`、4K `< 1000 px²` & `0` 重测、跨界拖拽/`WM_CAPTURECHANGED`/`FocusTrap`/滚轮光标/`WM_MOUSELEAVE` 及 `dw_live == 0` / `bytes_rc` 配平 / `runtime_clean == 1`（提供关闭 `R-06` 的全部实测证据）。
  - 预期 3：保持单向无环包依赖、根包 `src/` 零 native 依赖、`src/spine_native` 与 `platforms/shared` 零 OS 头文件，且零 Win32 `EDIT`/`BUTTON` 子窗口偷换。
  - 预计投入：工作者 `M-03.1` 实现约 `18–25m` + 草稿 PR 三平台 CI 实测约 `8–15m` + 独立验收（`cycle=7`）约 `6m`。
- **方法偏离**：无（`M-03` 沿用同一进度量 `未达成的编号要求项(down)`，直接 `progress append 3` 保持同口径连续序列）。
- **证据位置**：
  - `docs/native-ime-and-workspace-host/evidence/cycle-6/acceptance_verify.txt`
  - `docs/native-ime-and-workspace-host/native-ime-and-workspace-host-acceptance.md`
  - `docs/native-ime-and-workspace-host/native-ime-and-workspace-host.md`
- **用量**：无
- **活动墙钟**：6m
- **下一步**：主 agent 派发新工作者执行 `M-03.1`（Windows 原生外骨骼 DirectWrite/IMM32/`SetCapture`/`TrackMouseEvent`/`CF_UNICODETEXT` 实现、端到端测试、`scripts/test-native-hosts.sh` 更新及推送草稿 PR `#4` 触发三平台 CI 实测）。

## 派发 M-03.1 · 主 agent
- **时间**：2026-12-15 23:36 +0800
- **模型与强度**：Gemini 4 Neon / High
- **结论**：接收 `cycle=6` 验收结论「接受」（`M-02` 标为 `已完成`，`milestones: 2/3`，风险 `R-05` 退休，`risks: 5/6`，进度量 `5 → 3`，`cycle: 6/9`），核对状态头与验收记录一致，派发新工作者执行 `M-03.1`。
- **上一轮预期核对**：预期独立验收者在 `7bef1b0` 干净克隆完成 `M-02` 全套验收、ASan+UBSan 与对抗审查并给出 `cycle=6` 结论 → **命中**（约 `6m` 完成，含 4 组独立 ASan+UBSan 对抗探针与 `NSTextField` 注入拦截测试，结论「接受」）。
- **本轮预期与预计投入**：遵循验收记录中 `M-03.1` 预期；预计工作者实现 `18–25m` + 草稿 PR 三平台 CI `8–15m`。
- **证据位置**：`docs/native-ime-and-workspace-host/evidence/cycle-6/acceptance_verify.txt`
- **用量**：无
- **活动墙钟**：1m
- **下一步**：等待工作者完成 `M-03.1`、推草稿 PR 取得三平台全绿 CI 实测并提交检查点。

## M-03.1 实现（cycle-7）· 工作者
- **时间**：2026-12-15 23:36–2026-12-16 01:02 +0800
- **模型与强度**：Gemini 4 Neon / High
- **结论**：完成 `M-03.1` 全部 Windows 原生外骨骼实现、端到端测试、构建脚本扩展与草稿 PR `#4` 三平台 CI 实测：在 `platforms/windows/prism_windows_text.{h,cpp}` 基于缓存 `IDWriteTextLayout` 实现零重塑形 `caret_rect`/`selection_rects`（含 `DEF-03` 折叠中代理返回 `0` 与 `PRISM_ERR_BUFFER_TOO_SMALL`）/`hit_test_point`（不劈裂代理对、拒绝非有限浮点）；在 `platforms/windows/prism_windows_host.{h,cpp}` 接入每窗口交互回调表与 `PRISM_PLATFORM_WINDOWS`、移除 `PRISM_WIN_MAX_TRACKED_IDS=64` 固定上限（`N-03` 动态扩容）、封装默认绑定真实 `imm32.lib` 且可注入测试的 `prism_win_imm_ops_t`、完整接入 `WM_KEYDOWN`/`WM_KEYUP`/`WM_CHAR`（`Ctrl` 快捷键、防控制码劫持、代理对双 `WM_CHAR` 拼合）、`WM_IME_STARTCOMPOSITION`/`WM_IME_COMPOSITION`/`WM_IME_ENDCOMPOSITION` 与物理 DPI `ImmSetCandidateWindow`、非回调期 `SetCapture`/`ReleaseCapture` + `WM_CAPTURECHANGED`、`TrackMouseEvent(TME_LEAVE)` + `WM_MOUSELEAVE`、`WM_MOUSEWHEEL`/`WM_MOUSEHWHEEL`、5 种 `LoadCursorW` 与真实 Win32 `CF_UNICODETEXT` 剪贴板；在 `platforms/windows/test_windows_host.cpp` 新增 Test 17–24（总数 `24/24`）并在 `scripts/test-native-hosts.sh` 链接 `imm32.lib`、固化禁用 Win32 控件扫描与扩展非 Windows 静态校验。本地全 7 步 CI 与负向自查零警告通过；代码提交 `db04803` 推送草稿 PR `#4` 经 GitHub Actions Run `49581187704` 取得 `ubuntu-latest`、`macos-latest`、`windows-latest`（MSVC `-std:c11/-std:c++17 -MT -W4 -WX` + `imm32.lib` + WARP，`WINDOWS_HOST_PASS tests=24 moonbit_init=1 bytes_rc=249/249 runtime_clean=1`、4K `37.2 px² < 1000 px²`、`dw_live=0`）三平台全绿；保持 `M-03` 为 `开放` 并提交检查点交 `cycle=7` 独立验收。
- **上一轮预期核对**：工作者不判定自身完成，已对照验收记录 `M-03.1` 三条预期产出全部本机与三平台 CI 可复验实测证据交验收者独立核验。
- **本轮预期与预计投入**：预期 `cycle=7` 独立验收者在干净克隆上复验本地门禁并审计 Run `49581187704` 三平台实测日志，接受 `M-03.1`（提供关闭 `R-06` 证据）并推进至 `M-03.2`；预计验收墙钟 `6m`。
- **方法偏离**：无（`windows-latest` 与 `ubuntu-latest` 首次即一次全绿，但 GitHub Actions `macos-latest` arm64 runner 因容量紧张排队取消 4 次，严格遵循「资源等待不结束轮次」在当前会话内自动重排队直至第 5 次 `1m52s` 全绿后结束）。
- **证据位置**：
  - `docs/native-ime-and-workspace-host/evidence/cycle-7/ci_local.txt`
  - `docs/native-ime-and-workspace-host/evidence/cycle-7/self_audit.txt`
  - `docs/native-ime-and-workspace-host/evidence/cycle-7/ci_three_platform.txt`
  - 代码提交：`db048039dd3d3771478799bf22991d13d34076be`，草稿 PR `#4`（`https://github.com/fluxionlab/prism/pull/4`），CI Run `49581187704`（`https://github.com/fluxionlab/prism/actions/runs/49581187704`）
  - 工作者提案：`docs/native-ime-and-workspace-host/native-ime-and-workspace-host-acceptance.md`（「工作者提案」段）
- **用量**：无
- **活动墙钟**：85m（实现与本地自查 `15m` + GitHub Actions `macos-latest` 容量排队与重跑等待 `70m`）
- **下一步**：提交最终检查点并移交主 agent 派发 `cycle=7` 独立验收。

## 派发验收（cycle=7）· 主 agent
- **时间**：2026-12-16 01:02 +0800
- **模型与强度**：Gemini 4 Neon / High
- **结论**：核对工作者 `M-03.1` 留下干净检查点 `76e5f2e`（代码提交 `db04803`，草稿 PR `#4`、三平台 CI Run `49581187704` 全绿，`M-03` 保持 `开放`）与完整「工作者提案」，派发新独立验收者执行 `cycle=7` 独立复验与对抗审查。
- **上一轮预期核对**：工作者如期完成 `M-03.1` 实现（约 `15m`，低于预计 `18–25m`）并在草稿 PR `#4` 一次取得 `windows-latest`/`ubuntu-latest`/`macos-latest` 三平台全绿（因 GitHub `macos-latest` runner 排队拥堵耗时约 `69m`，按「资源等待不结束轮次」正确续等），具体质量与是否达成交由独立验收者判定。
- **本轮预期与预计投入**：预期独立验收者在 `76e5f2e` 干净克隆上复验本机全门禁、负向/静态边界与 Run `49581187704` 三平台实测日志并给出 `cycle=7` 结论；预计验收墙钟 `6m`。
- **证据位置**：检查点 `76e5f2e`、Run `49581187704`。
- **用量**：无
- **活动墙钟**：1m
- **下一步**：等待独立验收者完成 `cycle=7`。

## M-03.1 独立验收（cycle=7）· 验收者
- **时间**：2026-12-16 01:02–01:07 +0800
- **模型与强度**：Gemini 4 Neon / High
- **结论**：**接受**（在检查点 `76e5f2e`（代码提交 `db04803`）的干净克隆 `_build/verify-cycle-7` 上独立复验全 7 步本地门禁、负向/静态边界资格化、Windows 跨平台头文件 `-Wpedantic -Werror`、GitHub Actions Run `49581187704` 三平台原始日志审计与对抗性代码审查；0 实现缺陷，0 验证缺口；风险 `R-06` 标为 `已退休（M-03.1）`、`risks` 更新为 `6/6`，`M-03` 保持 `开放`、`milestones` 保持 `2/3`，进度量 `未达成的编号要求项(down)` 记 `1`（`8, 8, 8, 5, 5, 5, 3, 1`，仅剩编号要求 8 合入 `main`），`cycle` 推进至 `7/9`，`next-step` 推进至 `M-03.2`）。
- **上一轮预期核对**：
  - 预期 1（Windows 实现 + `imm32.lib` + 扩展静态/禁用子控件检查落地，干净克隆运行 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` 全 7 步零警告通过、`WINDOWS_STATIC_OK`、`PRISM_WINDOWS=required` 退出码非零、`.deps/*` 零污染）→ **命中**（`_build/verify-cycle-7` 全 7 步 `ci.sh` `18s` 零警告通过：`native 137/137`、`js 134/134`、`wasm-gc 134/134`、`moonbit_init == 1`、`C11_ROUNDTRIP_PASS tests=19 bytes_rc=135/135`、`MACOS_HOST_PASS tests=24 bytes_rc=260/260`、`WINDOWS_STATIC_OK`、`.deps/{delta,layout,locus}` `dirty=0`；负向验证 `PRISM_WINDOWS=required` 退出码 `1`，注入 `L"EDIT"` / `WC_TREEVIEW` / `PRISM_WIN_MAX_TRACKED_IDS` 均被门禁真实拦截退出码 `1`；证据：`evidence/cycle-7/acceptance_verify.txt`）。
  - 预期 2（草稿 PR `#4` 最新代码提交在 GitHub Actions 取得 `ubuntu-latest` / `macos-latest` / `windows-latest` 三平台矩阵全绿，且 `windows-latest` 实测日志逐项证实 `WINDOWS_HOST_PASS` 及 7 组核心实测项与零泄漏，提供关闭 `R-06` 证据）→ **命中**（直接经 `gh run view 49581187704` 与各 Job 原始日志核实：`headSha = db048039dd3d3771478799bf22991d13d34076be`，`git diff db04803..76e5f2e` 仅含文档；`ubuntu-latest` Job `152722028499`、`macos-latest` Job `152722025071`、`windows-latest` Job `152722027627` 全部 `success`；`windows-latest` 零 MSVC 警告、`Windows COFF archive moonbit_init == 1`、`C11_ROUNDTRIP_PASS tests=19`、`WINDOWS_HOST_PASS tests=24 bytes_rc=249/249 active_sessions=0 active_windows=0 runtime_clean=1`，Test 17–24 实测证实零重塑形查询、24 步工作台一致与 100k 上界、`AUTO`/`D3D11-WARP` 下划线像素 `1x=108`/`2x=432` 与 DPI 候选窗坐标、真实 OS `CF_UNICODETEXT` `os_clip=3/5`、4K WARP 光标闪烁 `37.2 px² < 1000 px²` & `0` 重测、跨界拖拽/`SetCapture`/`WM_CAPTURECHANGED`/`TrackMouseEvent`/`WM_MOUSELEAVE`/`FocusTrap`/滚轮光标切换与 `dw_live=0`；证据：`evidence/cycle-7/acceptance_verify.txt`）。
  - 预期 3（保持单向无环包依赖、根包 `src/` 零 native 依赖、`src/spine_native` 与 `platforms/shared` 零 OS 头文件、零 Win32 子控件偷换）→ **命中**（`git diff --name-only 7bef1b0..db04803` 严格仅改 `platforms/windows/*` 与 `scripts/test-native-hosts.sh`；`src/*/moon.pkg` 无环、根包零 native 依赖、跨平台头文件 `-Wpedantic -Werror` 零警告、零 Win32 子控件偷换；证据：`evidence/cycle-7/acceptance_verify.txt`）。
- **方法偏离核对**：工作者在 `macos-latest` runner 容量排队取消 4 次后按「资源等待不结束轮次」在同会话内自动重排至第 5 次全绿，合乎规范，目的完全满足。
- **本轮预期与预计投入**：预期 `M-03.2` 合并 `origin/main`（非 rebase）、转正 PR `#4` 并在最新提交上取得三平台 CI 全绿后经 `gh pr merge native-ime-and-workspace-host --merge` 合入 `main`、标 `M-03` 为 `待审`，且 `cycle=8` 最终验收者在 `origin/main` 干净克隆上完成整任务终验全绿；预计投入工作者 `10–20m`（不含 runner 排队）+ 最终验收 `6–8m`。
- **证据位置**：
  - `docs/native-ime-and-workspace-host/evidence/cycle-7/acceptance_verify.txt`
  - `docs/native-ime-and-workspace-host/native-ime-and-workspace-host-acceptance.md`
  - GitHub Actions Run `49581187704`（`https://github.com/fluxionlab/prism/actions/runs/49581187704`）
- **用量**：无
- **活动墙钟**：5m
- **下一步**：交主 agent 派发 `M-03.2`（合并 `origin/main`、转正 PR `#4`、最终三平台 CI 全绿、合入 `main` 并标 `M-03` `待审`）。

## 派发 M-03.2 · 主 agent
- **时间**：2026-12-16 01:08 +0800
- **模型与强度**：Gemini 4 Neon / High
- **结论**：接收 `cycle=7` 验收结论「接受」（`M-03.1` 验收通过，风险 `R-06` 退休，`risks: 6/6`，进度量 `3 → 1`，`cycle: 7/9`），核对状态头与验收记录一致，派发新工作者执行最终步 `M-03.2`。
- **上一轮预期核对**：预期独立验收者在 `76e5f2e` 干净克隆复验本机全门禁、负向边界与 Run `49581187704` 三平台实测日志并给出 `cycle=7` 结论 → **命中**（约 `5m` 完成，结论「接受」）。
- **本轮预期与预计投入**：遵循验收记录中 `M-03.2` 预期；预计工作者墙钟 `10–20m`（不含可能的 GitHub runner 容量排队等待）。
- **证据位置**：`docs/native-ime-and-workspace-host/evidence/cycle-7/acceptance_verify.txt`
- **用量**：无
- **活动墙钟**：1m
- **下一步**：等待工作者完成 `M-03.2`（合并 `origin/main`、转正 PR `#4`、最终三平台 CI 全绿、`gh pr merge` 合入 `main`、标 `M-03` 为 `待审` 并提交检查点）。

## M-03.2 实现（cycle-8）· 工作者
- **时间**：2026-12-16 01:08–2026-12-16 01:36 +0800
- **模型与强度**：Gemini 4 Neon / High
- **结论**：完成 `M-03.2` 全部合流、PR 转正、三平台最终 CI 实测与合入 `main` 工作：执行 `git fetch origin && git merge --no-edit origin/main` 确认与 `origin/main`（`8832106`）无分歧；本地全 7 步 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh`（`5.15s`）与负向/边界自查零警告全绿；推送分支并执行 `gh pr ready native-ime-and-workspace-host` 转正 PR `#4`；在最新 PR HEAD `76e5f2e283874fe9935200cfced7f7e0d482bac5` 对应的 GitHub Actions Run `49596902011` 上取得 `ubuntu-latest`（Job `152753236051`）、`macos-latest`（Job `152753233921`）、`windows-latest`（Job `152753236550`）三平台矩阵全绿（`C11 tests=19`、`MACOS tests=24`、`WINDOWS tests=24`、4K `< 1000 px²`、`ct_live=0`、`dw_live=0`、`runtime_clean=1`）；随后执行 `gh pr merge native-ime-and-workspace-host --merge` 合入 `main`（合并提交 `d942662e5d9e319d9057a62d717454073129626f`，`PR #4` `state=MERGED`），将设计文档 `M-03` 标为 `待审` 并提交分支检查点交 `cycle=8` 最终验收者在 `origin/main` 干净克隆上独立终验。
- **上一轮预期核对**：工作者不判定自身完成，已对照 `M-03.2` 全部预期产出本地全门禁、转正后三平台 CI Run `49596902011` 与 `origin/main` 合入（`d942662`）实测证据交验收者独立核验。
- **本轮预期与预计投入**：预期 `cycle=8` 独立验收者在 `origin/main`（`d942662e5d9e319d9057a62d717454073129626f`）干净克隆上完成全部 7 步本地门禁、负向门禁、Run `49596902011` 审计与全任务 3 条核心目标/8 条编号要求核对，验收通过并标 `M-03` 为 `已完成`、任务终态 `已完成`；预计验收墙钟 `6–8m`。
- **方法偏离**：无（`ubuntu-latest` 与 `windows-latest` 首次即绿，`macos-latest` 因 GitHub runner 容量排队 15m 超时取消 2 次，严格遵循「资源等待不结束轮次」在同会话内 `gh run rerun 49596902011 --failed` 至第 3 次 `1m31s` 全绿后合并）。
- **证据位置**：
  - `docs/native-ime-and-workspace-host/evidence/cycle-8/ci_local.txt`
  - `docs/native-ime-and-workspace-host/evidence/cycle-8/self_audit.txt`
  - `docs/native-ime-and-workspace-host/evidence/cycle-8/ci_three_platform.txt`
  - `docs/native-ime-and-workspace-host/evidence/cycle-8/pr_merge.txt`
  - PR `#4`（`https://github.com/fluxionlab/prism/pull/4`，`MERGED`），三平台 CI Run `49596902011`（`https://github.com/fluxionlab/prism/actions/runs/49596902011`），`origin/main` 合并提交 `d942662e5d9e319d9057a62d717454073129626f`
  - 工作者提案：`docs/native-ime-and-workspace-host/native-ime-and-workspace-host-acceptance.md`（「工作者提案」段）
- **用量**：无
- **活动墙钟**：28m（本地门禁与自查 `2m` + GitHub Actions `macos-latest` 排队与重跑等待 `24m` + 合并与文档落盘 `2m`）
- **下一步**：提交分支检查点并移交主 agent 派发 `cycle=8` 最终独立验收（`origin/main` 干净克隆）。

## 派发验收（cycle=8，最终验收）· 主 agent
- **时间**：2026-12-16 01:37 +0800
- **模型与强度**：Gemini 4 Neon / High
- **结论**：核对工作者 `M-03.2` 留下干净检查点 `304c8ab`、PR `#4` 已转正并经三平台 CI（Run `49596902011`）全绿合入 `origin/main`（`d942662`）、`M-03` 已标 `待审` 且「工作者提案」齐全，派发新独立验收者执行 `cycle=8`（在 `origin/main` 干净克隆上进行 `M-03` 及全任务最终独立复验）。
- **上一轮预期核对**：工作者完成 `M-03.2` 全部合入与三平台 CI 闭环（活动操作约 `4m` + GitHub `macos-latest` runner 容量排队重跑约 `24m`），是否满足 `M-03` 及整任务终验交由独立验收者判定。
- **本轮预期与预计投入**：预期独立验收者在 `origin/main`（`d942662`）干净克隆上完成全部里程碑命令、契约、核心目标、编号要求与三平台 CI 独立核验并给出 `cycle=8` 结论；预计验收墙钟 `6–8m`。
- **证据位置**：检查点 `304c8ab`、PR `#4`、`origin/main` `d942662`、Run `49596902011`。
- **用量**：无
- **活动墙钟**：1m
- **下一步**：等待独立验收者完成 `cycle=8`。

## 独立验收（cycle=8，最终验收）· 验收者
- **时间**：2026-12-16 01:36–01:40 +0800
- **模型与强度**：Gemini 4 Neon / High
- **结论**：**已完成**（在 `origin/main` 合并提交 `d942662e5d9e319d9057a62d717454073129626f` 的干净克隆 `_build/verify-cycle-8-main` 上独立完成 `M-03` 与全任务最终验收：全部 7 步本地门禁、门禁自测、负向资格化验证、C11/macOS ASan+UBSan、包 DAG/头文件/禁用控件/范围/上游只读隔离检查，以及 PR `#4` 与 GitHub Actions Run `49596902011` 三平台原始日志审计全部通过，0 实现缺陷、0 验证缺口；`M-03` 标为 `已完成`，`milestones` 更新为 `3/3`，`risks` 为 `6/6`，进度量 `未达成的编号要求项(down)` 记 `0`（`8, 8, 8, 5, 5, 5, 3, 1, 0`），`cycle` 推进至 `8/9`，`status` 更新为 `已完成`）。
- **上一轮预期核对**：
  - 预期 1（PR `#4` 已转正并在最新合并前代码提交上取得 GitHub Actions `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台矩阵全绿，`C11 tests=19`、`MACOS tests=24`、`WINDOWS tests=24`、零警告、零泄漏）→ **命中**（`gh pr view 4` 与 `gh run view 49596902011` 核实：`isDraft=false`，`headSha=76e5f2e`，Run `49596902011` `attempt=3` 三平台全 `success`：`ubuntu-latest` Job `152753236051`、`macos-latest` Job `152753233921`、`windows-latest` Job `152753236550` 全通过，零编译警告、`C11 tests=19 bytes_rc=135/135`、`MACOS tests=24 bytes_rc=260/260 ct_live=0 4K=28.0 px²`、`WINDOWS tests=24 bytes_rc=249/249 dw_live=0 os_clip=3/5 4K WARP=37.2 px²`、`runtime_clean=1`；附加核实 `main` push Run `49604127568` `ubuntu-latest` 与 `windows-latest` 亦已 `success`；证据：`docs/native-ime-and-workspace-host/evidence/cycle-8/acceptance_verify.txt`）。
  - 预期 2（PR `#4` 已通过 `gh pr merge native-ime-and-workspace-host --merge` 成功合入 `main`，`state == "MERGED"`，`origin/main` 包含完整 `Q-05` 交付代码）→ **命中**（`gh pr view 4` 核实 `state=MERGED`、`mergedAt=2026-12-15T17:34:44Z`、`mergeCommit.oid=d942662e5d9e319d9057a62d717454073129626f`；`git log --parents` 核实两父非变基合并 `8832106 + 76e5f2e`；`git diff --stat origin/main..HEAD` 仅含 `docs/native-ime-and-workspace-host/` 文档与证据，0 未合入代码；`8832106..origin/main` 全部 67 个变更文件严格处于允许范围，根包 `src/moon.pkg` 与 `src/{focus,editor,virtual,widgets}` 零修改；证据：`docs/native-ime-and-workspace-host/evidence/cycle-8/acceptance_verify.txt`）。
  - 预期 3（最终验收者在 `origin/main` 干净克隆上独立运行完整本地门禁及负向门禁全部零警告通过、`.deps/*` 零污染，满足全部 3 条核心目标与 8 条编号要求）→ **命中**（`_build/verify-cycle-8-main` 检出 `d942662` 运行 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` `18s` 全 7 步零警告通过：`native 137/137`、`js 134/134`、`wasm-gc 134/134`、`moonbit_init=1`、`C11 tests=19`、`MACOS tests=24`、`WINDOWS_STATIC_OK`；`test-native-host-gate.sh` 退出码 `0`；负向 `PRISM_WINDOWS=required` 与注入 `NSTextField`/`L"EDIT"` 均返回退出码 `1`；C11 `-Wpedantic` + ASan/UBSan 19/19 与 macOS ASan/UBSan 24/24 全绿；`.deps/{delta,layout,locus}` 均 `dirty=0`；全任务 3 核心目标、8 编号要求（0 取舍）、3 份契约 `C-01..C-03`、6 风险与硬预算 `$0/$0` 全数达标；证据：`docs/native-ime-and-workspace-host/evidence/cycle-8/acceptance_verify.txt`）。
  - 工作者方法偏离核查：无偏离（`macos-latest` runner 容量排队重跑遵循「资源等待不结束轮次」）。
- **缺陷检索记录**：本圈无新增或复发缺陷。
- **本轮预期与预计投入**：无（任务终态 `已完成`，交主 agent 补充终态总结、同步终态文档至 `main` 并执行队列接力；本次实际完成 `8/9` 圈，未超总估算 `C = 9`）。
- **方法偏离**：无。
- **证据位置**：
  - `docs/native-ime-and-workspace-host/evidence/cycle-8/acceptance_verify.txt`
  - `docs/native-ime-and-workspace-host/native-ime-and-workspace-host-acceptance.md`
  - `docs/native-ime-and-workspace-host/native-ime-and-workspace-host.md`
- **用量**：无
- **活动墙钟**：4m
- **下一步**：移交主 agent 补充 `retro.md` 终态总结、向用户报告、落盘并同步终态文档至 `main` 后执行队列接力。

## 终态总结 · 主 agent
- **时间**：2026-12-16 01:41 +0800
- **模型与强度**：Gemini 4 Neon / High
- **终止状态与原因**：**`已完成`**——全部 3 条核心目标、8 条编号要求（全部承重，0 取舍）、3 份 A 类验收契约（`C-01..C-03`，残余 `0`）、6 条风险（`R-01..R-06` 全部退休）、3 个里程碑（`M-01..M-03` 全部 `已完成`）均通过独立验收；PR `#4` 已在 GitHub Actions `ubuntu-latest` / `macos-latest` / `windows-latest` 三平台矩阵全绿（Run `49596902011`）后经 `gh pr merge native-ime-and-workspace-host --merge` 合入 `origin/main`（`d942662e5d9e319d9057a62d717454073129626f`），并由 `cycle=8` 独立验收者在 `origin/main` 干净克隆上完成最终全量复验（证据：`docs/native-ime-and-workspace-host/evidence/cycle-8/acceptance_verify.txt`）。
- **立项轮数、圈数与各里程碑最终状态**：
  - 立项轮数：`design-round: 0/3`（`d=0` 一次性通过独立评审）。
  - 圈数：`cycle: 8/9`（初始估算 `C = 9`，实际 `8` 圈达成，无需修正 `C`）。
  - 里程碑最终状态：`milestones: 3/3`——`M-01`（`已完成`，`cycle=3`）、`M-02`（`已完成`，`cycle=6`）、`M-03`（`已完成`，`cycle=8`）。
  - 风险最终状态：`risks: 6/6`——`R-01`/`R-02`（立项期 `d=0` 退休）、`R-03`/`R-04`（`M-01` 退休）、`R-05`（`M-02` 退休）、`R-06`（`M-03.1` 退休）。
- **预期核对的命中情况**：
  - 全部 8 圈验收（`cycle=1..8`）共 24 条可二元判定预期，**22/24 命中**，2 圈因对抗审查发现真实实现缺陷而退回修复（`cycle=1` 检出 `DEF-01`/`DEF-02`，`cycle=4` 检出 `DEF-03`/`DEF-04`），续用同一工作者各 1 次（均 `~4m`）即先红后绿一次性闭合（`cycle=2`、`cycle=5` 全部命中）。
- **账本统计**：阻塞问题 `0`、注意事项 `4`（`N-01..N-04`，均在实现中落实：`N-01` DPI 文本失效、`N-02` 可委托 `TextLayoutQuery` 包装、`N-03` 移除 macOS/Windows `64` 上限动态追踪、`N-04` `ScrollView` `delegate_scroll_offset`）、驳回 `0`、转换为风险 `0`、范围外 `0`。
- **再入次数与原因**：`reentries: 0`（无运行期复评或再设计）。
- **实现缺陷与验证缺口统计**：
  - 实现缺陷 `4` 个（已全部闭合，残余 `0`），验证缺口 `0` 个。
  - 逃逸类别分布：全部 4 个均为 **B 用例不足**（基础门禁全绿，均由独立验收者的高强度边界对抗探针检出）。
  - 各「机制·模块」与完成的结构性修改：
    - `跨边界丢字段 · src/app`（`DEF-01`，修复提交 `02451c3`）：在 `src/app/session.mbt` 收敛单一权威 `saturating_range_end`（`Int64` 饱和钳位，覆盖全部 4 处 IME `(start, len)` 入口）与 `is_valid_unicode_scalar` 标量防护。
    - `多副本漂移 · src/app`（`DEF-02`，修复提交 `02451c3`）：将 `active_pointer_id` 与 `AppCore::resolve_cursor()` 收敛至 `AppCore` 单一权威，消除 `src/app/workspace.mbt` 硬编码 `pointer_id=0` 的第二光标推导副本。
    - `状态模型缺维度 · platforms/macos`（`DEF-03`，修复提交 `0e420c2`）：在 `platforms/macos/prism_macos_text.m` 优先拦截全部折叠区间 `start_utf16 == end_utf16`（含低代理中点 `[4, 4)`）返回 `count == 0`，并在 `platforms/windows/prism_windows_text.cpp` 同步复用同一防御不变量。
    - `跨边界丢字段 · platforms/macos`（`DEF-04`，修复提交 `0e420c2`）：在 `platforms/macos/prism_macos_host.m` 仅当 `charactersIgnoringModifiers` 为空时回退 `characters` 特殊键映射，一次消除全部 8 组 `Ctrl+<key>` 控制码劫持，并在 `platforms/windows/prism_windows_host.cpp` 同步执行控制码免疫。
- **进度量完整序列**：`未达成的编号要求项(down): 8, 8, 8, 5, 5, 5, 3, 1, 0`（单调非增，无换量）。
- **主干既有缺陷及登记**：`0`（基线 `8832106` 及只读上游 `.deps/{delta,layout,locus}` 零既有失败）。
- **对编号要求的全部取舍、理由与证据位置**：无取舍——3 条核心目标与 8 条编号要求全部按原文 100% 达成，残余为 `0`（证据：`docs/native-ime-and-workspace-host/evidence/cycle-8/acceptance_verify.txt`）。
- **各角色用量合计与实测单位成本（供 `Q-06..Q-08` 估算引用）**：
  - Token / 费用用量：执行环境不向工具直接返回 token/费用数值，均记「无」；外部付费验证实际支出 **`0 美元`**（硬预算上限 `0 美元`）。
  - **实测活动墙钟**：
    - 主 agent：立项 `10m` + 16 次派发/续用/终态收口约 `16m`（总计约 `26m`）。
    - 独立评审：1 次（`d=0`），约 `5m`。
    - 工作者：8 次执行（6 个主步：`M-01.1` `18m`、`M-01.2` 纯开发 `12m` + CI 等待 `26m`、`M-02.1` `20m`、`M-02.2` `8m`、`M-03.1` 纯开发 `15m` + CI 等待 `70m`、`M-03.2` 纯操作 `4m` + CI 等待 `24m`；2 次缺陷修复续用：`DEF-01/02` `4m`、`DEF-03/04` `4m`）。**纯本机单步主开发工作者中位墙钟约 `15m`，单次缺陷修复续用中位墙钟 `4m`，含远端三平台 CI 等待（受 GitHub `macos-latest` arm64 runner 容量拥堵影响）每轮约 `24–70m`**。
    - 验收者：8 圈（`cycle 1..8` 分别为 `6m`/`3m`/`5m`/`7m`/`5m`/`6m`/`5m`/`4m`），合计约 `41m`；**每圈独立验收（含干净克隆 + 全量 `ci.sh` + ASan/UBSan 对抗探针）中位墙钟 `5m`**。
    - 复评次数与圈数之比：`0 / 8 = 0.0`。
    - 全任务端到端总墙钟：约 `4 小时 46 分钟`（`2026-12-15 20:55` 至 `2026-12-16 01:41 +0800`，其中约 `2 小时` 为 GitHub Actions `macos-latest` runner 排队等待）。
- **人工介入次数**：`0`（全程无人值守闭环）。
- **对协议的改进建议（附证据）**：
  1. **跨平台实现中将前序平台已检出的对抗缺陷模式直接纳入后序平台初始步验收清单**：`M-02` 对抗审查检出的 `DEF-03`（折叠中代理选区）与 `DEF-04`（`Ctrl+<key>` 控制码劫持）被 `M-03.1` 主动继承为 Windows 侧设计不变量，使 `M-03.1` 在 `windows-latest` 上一次零缺陷通过（证据：`evidence/cycle-7/acceptance_verify.txt`），大幅节省跨平台调试圈数。
  2. **在远端 CI 拥堵场景下坚持「按需触发三平台 CI，避免纯文档推送反复排队」**：`M-01.2`/`M-03.1`/`M-03.2` 均因 GitHub `macos-latest` arm64 runner 容量拥堵出现 15m 排队取消（累计等待约 `120m`）；按「资源等待不结束轮次」使用 `gh run rerun --failed` 仅重跑失败作业可避免重复消耗 `ubuntu-latest`/`windows-latest` 并显著缩短收敛时间（证据：`evidence/cycle-7/ci_three_platform.txt`、`evidence/cycle-8/ci_three_platform.txt`）。
  3. **将禁止原生子控件偷换扫描与 ASan+UBSan 对抗探针固化为 L3 桌面框架后续任务（`Q-06`/`Q-07`）的标准验收动作**：`scripts/test-native-hosts.sh` 现已对 macOS（`NSTextField`/`NSTextView`/`NSButton` 等）与 Windows（`EDIT`/`BUTTON`/`WC_TREEVIEW` 等）双端自动拦截且通过注入负向资格化验证，有效防回归（证据：`evidence/cycle-6/acceptance_verify.txt`、`evidence/cycle-7/acceptance_verify.txt`、`evidence/cycle-8/acceptance_verify.txt`）。
