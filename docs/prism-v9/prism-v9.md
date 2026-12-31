# 任务

status: 进行中

会话后端：Antigravity（独立顶层会话，绑定 Antigravity `prism` 项目 ID `117c1de5-5b9e-4ebc-b62d-96cb05dcc34d`；编排任务内部子角色使用 Antigravity 原生 `invoke_subagent` 隔离执行）
会话启动：`/Users/draco/Work/fluxionlab/prism/main/prompt/skill/new-antigravity-session.md`（派发多行模板时必须经 `--stdin <<'PROMPT_EOF'` 传入 `bash /Users/draco/Work/fluxionlab/prism/main/prompt/skill/new_antigravity_session.sh -w <执行目录> --model gemini-4-neon-high --stdin <<'PROMPT_EOF'`，严禁将含反引号的多行模板置于双引号参数内）
会话启动参数：`-w /Users/draco/Work/fluxionlab/prism/main --model gemini-4-neon-high`
主仓库根：`/Users/draco/Work/fluxionlab/prism/main`（检出主分支 `main`，远端 `origin`）
hub：`/Users/draco/Work/fluxionlab/prism`（隔离 worktree 建在 `<hub>/<任务名>`）
并发上限：1（同时处于`修复中`的行数上限）
模型放置（编排项）：主 agent Gemini 4 Neon / High；独立评审 Gemini 4 Neon / High；工作者 Gemini 4 Neon / High；验收者 Gemini 4 Neon / High

你的任务是：作为**队列调度者**检查一次本文「队列」表，严格按下方「分支」完成状态更新与新 session 派发；处理完立即结束，不向用户提问，不等待下游任务完成。

职责红线：你只做按第 0 步拉取与同步本文改动、按「建立 worktree」与「收尾 worktree」执行 git 命令、按模板启动新 session。**严禁**自己调用任务生成 skill、自己当主 agent、自己建立并行监督或执行汇合、自己执行 Task 1、自己修复业务代码、修改来源文档或改写队列项的范围与正文。

## 分支

0. 在主仓库根执行 `git pull --ff-only`，然后读本文开头 `status` 与「队列」表。本文的每次改动在标记后立即同步。下文的「同步」指：在主仓库根执行 `git add docs/prism-v9/prism-v9.md && (git diff --cached --quiet || git commit -m "queue(prism-v9): sync status") && git push origin main`；推送被拒绝时 `git pull --ff-only`，从第 0 步重新执行一次。

1. 如果本文开头 `status` 为 `已解除` 或 `已完成`：直接结束，不启动新 session。

2. 对每一个 `修复中` 的任务，按该行 `类型` 检查进度：`编排` 项与 `循环` 项读 `<执行目录>/docs/${任务名}/${任务名}.md`（按 2.1–2.3）；`并列` 项读主仓库根下的 `prompt/${任务名}.md`（按 2.4–2.6）。`执行目录` 由该行 `隔离` 列决定：`main` 为主仓库根，`worktree` 为 `/Users/draco/Work/fluxionlab/prism/${任务名}`。

   2.1. 如果 status 为 `已完成`：`隔离`=`worktree` 时先按「收尾 worktree」执行；收尾成立后（或 `隔离`=`main`）将该行状态改为 `已修复`，同步。收尾不成立时该行保持 `修复中`，在结束前报告。

   2.2. 如果 status 为 `停止尝试`、`不可实现` 或 `协议失败`：将该行状态改为 `已终止`，同步。worktree 与分支保留给用户，本文不处理。

   2.3. 如果没有该文件，或 status 为 `立项中` 或 `实现中`：该行不动。

   2.4. 如果 status 为 `已完成`：将该行状态改为 `已修复`，同步。

   2.5. 如果 status 为 `部分完成` 或 `已解除`：将该行状态改为 `已终止`，同步。汇合残留的 worktree 与分支保留给用户，本文不处理。

   2.6. 如果没有该文件，或 status 为 `进行中` 或 `汇合中`：该行不动。

3. 当 `修复中` 的行数少于 `并发上限` 时，循环派发可运行的任务，直到 `修复中` 行数达到 `并发上限` 或没有可派发的行：

   3.1. **选行**：按优先级（`P0` → `P1` → `P2`，优先级相同取表中更靠前的一行）选取第一行满足以下全部条件的任务：
        - `状态` 为 `未修复`；
        - `依赖` 为 `无`，或所列每个 `id` 的状态都为 `已修复`（`依赖` 中含 `已终止` 任务的行不可派发，留到第 5 步报告）；
        - 若该行 `隔离`=`main`，当前没有其它 `隔离`=`main` 的 `修复中` 行。

   3.2. **占槽与建环境**：先把该行状态改为 `修复中` 并同步；若该行 `隔离`=`worktree`，按「建立 worktree」执行。

   3.3. **渲染与启动**：按该行 `类型` 选用对应派发模板（`编排` / `循环` / `并列`），把模板中的 `${任务名}` 换成该行任务名、`${范围}` 换成该行范围原文、`${执行目录}` 换成该行执行目录；仅 `隔离`=`worktree` 的 `编排` 项保留「编排派发模板」第 6 条，其它情况删去第 6 条。用「会话启动」中的方法启动新 session（必须执行 `bash /Users/draco/Work/fluxionlab/prism/main/prompt/skill/new_antigravity_session.sh -w "${执行目录}" --model gemini-4-neon-high --stdin <<'PROMPT_EOF'` 以单引号 heredoc 原样传入填好的多行模板，防止当前 shell 误展开模板中的反引号与 `$`，且严禁用当前会话的 `invoke_subagent` 代替独立顶层会话）。

4. 如果完成第 2、3 步后，表中已经没有 `未修复` 也没有 `修复中` 的行：将本文开头 `status` 改为 `已完成`，同步。同步成功后，仅当「队列」表中**全部行状态均为 `已修复`**（零 `已终止` 行）且本机存在下游队列 `/Users/draco/Work/danwan/client-mbt-wt/main/docs/danwan-client-mbt-v5/danwan-client-mbt-v5.md` 时，在主仓库根确认 `git pull --ff-only` 最新后执行一次跨仓下游接力：`bash /Users/draco/Work/danwan/client-mbt-wt/main/prompt/skill/new_antigravity_session.sh -w /Users/draco/Work/danwan/client-mbt-wt/main --model gemini-4-neon-high 'Please execute /Users/draco/Work/danwan/client-mbt-wt/main/docs/danwan-client-mbt-v5/danwan-client-mbt-v5.md'`（若本队列含任何 `已终止` 行则严禁触发下游接力，留到第 5 步报告）。

5. 结束前报告：本轮改动的行、启动的 session、因依赖未满足（含依赖 `已终止`）或收尾不成立而未处理的行。本轮没有任何改动时只报告一句。

## 建立 worktree

在主仓库根执行；`git status --porcelain` 非空时先 `git add -A && git commit -m "queue: 派发前提交" && git push origin main`。

```bash
git worktree add -b ${任务名} /Users/draco/Work/fluxionlab/prism/${任务名} main
bash /Users/draco/Work/fluxionlab/prism/${任务名}/scripts/ensure-deps.sh /Users/draco/Work/fluxionlab/prism/${任务名}
```

## 收尾 worktree

在主仓库根执行。成立条件：`git fetch origin && git merge-base --is-ancestor ${任务名} origin/main` 退出 0（任务的分支已合入 `main`）。成立时按以下幂等顺序清理：

```bash
[[ ! -d "/Users/draco/Work/fluxionlab/prism/${任务名}" ]] || git worktree remove "/Users/draco/Work/fluxionlab/prism/${任务名}"
git push origin --delete ${任务名} 2>/dev/null || true
git branch -D ${任务名}
```

不成立时不执行任何删除，该行保持 `修复中`。

## 编排派发模板

```
生成主从编排任务并执行：
使用全局 skill orchestrated-task（阅读 `/Users/draco/.agents/skills/orchestrated-task/SKILL.md`）生成任务文件，然后在本 session 里作为主 agent 执行它。需求：${范围}（含队列文档中的「各项共同约定」），以其中描述的事项为任务需求。特别注意：`fluxionlab/delta`、`fluxionlab/layout`、`fluxionlab/locus`、`fluxionlab/headless` 是我们自己的框架，如果是因为上游框架原因导致问题无法解决，应该直接提出需求，我们可以修改框架来支持，不能用其他方法强行绕过。如果发现对上游框架有需求，你应该立即停止生成任务，到主仓库根队列文档 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v9/prism-v9.md`「队列」表中将 `${任务名}` 状态改为 `已终止` 并按队列文档第 0 步同步，然后使用 `Please execute /Users/draco/Work/fluxionlab/prism/main/docs/prism-v9/prism-v9.md` 作为 prompt 启动一个新的 chat，只要启动就可以结束。**使用 `/Users/draco/Work/fluxionlab/prism/main/prompt/skill/new-antigravity-session.md` 中的方法来启动新的 chat，启动参数 `-w /Users/draco/Work/fluxionlab/prism/main`。**

注意：
1. 一定使用 ${任务名} 作为任务 slug（任务文件 docs/${任务名}/${任务名}-task.md）。范围中的「本文」指队列文档 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v9/prism-v9.md`（请从该绝对路径或当次检出的 `docs/prism-v9/prism-v9.md` 读取「各项共同约定」及对应的 Q-xx 正文）。
2. 模型放置：主 agent Gemini 4 Neon / High；独立评审 Gemini 4 Neon / High；工作者 Gemini 4 Neon / High；验收者 Gemini 4 Neon / High。在 Antigravity 内派发子角色时使用 `invoke_subagent`（`TypeName: "self"`, `Model: "inherit"`，brief 中写明本任务执行目录 `${执行目录}` 以便子角色每次 `run_command` 先 `cd "${执行目录}"`），并用 `send_message` 实现同一步续用与双工问答。
3. 本任务属于队列 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v9/prism-v9.md`。生成任务文件时，在「任务」一节的「任务特定说明」里写入下面这段接力条款（原文），并在 retro.md 的运行标题之后重复一次：「本任务属于队列 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v9/prism-v9.md`。主 agent 在任何终止出口（状态头 status 为 已完成、停止尝试、不可实现 或 协议失败）写入终态总结并向用户报告之后、启动接力会话之前，必须先把 `docs/${任务名}/` 的终态记录提交落盘（执行 `git add -A docs/${任务名} && (git diff --cached --quiet || git commit -m "docs(${任务名}): record terminal status")` 并确认 `git status --porcelain` 为空；若本任务直接在 `main` 分支执行，紧接着执行 `git fetch origin && git merge --no-edit origin/main && git push origin main` 将该纯文档终态记录推送至远端，无需重跑 CI；若本任务在隔离 worktree 执行，仅当终态 status 为 `已完成` 时按第 6 条将终态记录合入并推送 `main`，当终态 status 为 `停止尝试`、`不可实现` 或 `协议失败` 时只执行 `git push -u origin ${任务名}` 保留分支与 worktree 现场，严禁将未验收通过的分支推送至 `main`）。完成上述终态记录同步后，使用 `/Users/draco/Work/fluxionlab/prism/main/prompt/skill/new-antigravity-session.md` 中的方法启动一个新的 chat（执行 `bash /Users/draco/Work/fluxionlab/prism/main/prompt/skill/new_antigravity_session.sh -w /Users/draco/Work/fluxionlab/prism/main --model gemini-4-neon-high 'Please execute /Users/draco/Work/fluxionlab/prism/main/docs/prism-v9/prism-v9.md'`），只要启动并确认输出 conversationId 就可以结束，不要自己执行队列文档。主会话中断后恢复的主 agent 到终态时同样执行本条。」
4. 生成后不要停下等待用户：立即按任务文件「主 agent」段的「首次进入」开始立项，并全程作为主 agent 运行到终态，终态后按第 3 条接力。若 docs/${任务名}/${任务名}-task.md 已经存在（上一个主会话中断），不要重新生成，按「主会话中断后的恢复」继续。
5. 生成阶段无法完成（准入分类或价值判断写不出、前置资源不满足等需要用户决定的情况）时不要向用户提问：把原因写进 docs/${任务名}/retro.md（目录不存在则创建；不要写任务文件和方案文档），到主仓库根的队列文档 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v9/prism-v9.md`「队列」表中把任务名为 ${任务名} 的一行状态改为`已终止`并按队列文档第 0 步同步改动，然后用第 3 条的方法启动 `Please execute /Users/draco/Work/fluxionlab/prism/main/docs/prism-v9/prism-v9.md`，启动即结束。重新派发时沿用同一 slug 与目录（只留下 retro.md、没有任务文件的目录不算已有任务），不改用 -v2 等新 slug。
6. 本任务在隔离 worktree `${执行目录}`（分支 `${任务名}`，从 `main` 切出）上执行，不直接改动 `main`：检查点提交推送到 `origin ${任务名}`。生成任务文件时把本条写进「任务特定说明」，并把「合入 main」作为最后一个里程碑的完成条件：工作者把最新 `origin/main` 合并进分支（`git fetch origin && git merge --no-edit origin/main`，不用 rebase；冲突按仓库规则解决，共享的台账与清单取并集），`bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`bash scripts/check-rc-cleanup.sh`、`bash scripts/test-external-app.sh` 与 `bash scripts/verify-clean-clone.sh` 通过后先 `git push -u origin ${任务名}`，再创建或转正 PR（`gh pr create --base main --head ${任务名} --fill` 或 `gh pr ready ${任务名}`），轮询确认检查已注册（`until [ "$(gh pr checks ${任务名} --json name --jq 'length' 2>/dev/null || echo 0)" -gt 0 ]; do sleep 3; done`；严禁直接 `until gh pr checks ${任务名}`，因 pending 返回退出码 8、失败返回 1 会死循环）后执行 `gh pr checks ${任务名} --watch`（确认 `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台全绿），全绿后 `gh pr merge ${任务名} --merge`（不要传 `--delete-branch` 以免 worktree 内切回 `main` 报错）；验收者在 `origin/main` 的干净克隆上核验该里程碑及三平台 CI 运行记录。终态之后、接力之前，主 agent 先执行 `git add -A docs/${任务名} && (git diff --cached --quiet || git commit -m "docs(${任务名}): record terminal status")` 并确认 `git status --porcelain` 为空；仅当终态 status 为 `已完成` 时执行 `git fetch origin && git merge --no-edit origin/main && git push origin HEAD:main`（若推送被拒则重新 `git fetch origin && git merge --no-edit origin/main` 后重试直至成功）；非 `已完成` 终态只执行 `git push -u origin ${任务名}`，严禁推送 `main`。`.deps/{delta,layout,locus,headless}` 为只读上游符号链接，严禁修改其内任何文件或无路径裸跑 `moon info`（统一运行 `bash scripts/update-mbti.sh`）。队列文档本身只在主仓库根改动，不在本 worktree 改动。
```

## 队列

来源：针对 `prism-v8` 合入后四路终审深度复查检出的 **活跃 CJK IME 组合期间编辑器失焦至非编辑区/空白背景/只读编辑器（`has_focused_editor: 1 -> 0`）未清理操作系统 IME 预编辑缓冲（`[P1-01]`）、跨分栏点击不自获焦的可聚焦子控件（如 `ButtonBuilder::focusable`）时外层 `BoxBuilder::focusable(true)` 容器漏将焦点迁入本容器子树（`[P1-02]` `2B` 共因），以及 3 项轻量防呆/一致性打磨项（`on_input` 内同步格式化/截断写回的组合期回声兼容、独立 `VirtualList`/`VirtualTable`/`VirtualTree` 被动滚轮根在 `BoxBuilder::focusable` 下的点击豁免、未挂载 `externalView == nil` 空原生槽光标过滤与显式空串 `focus_key=""` 合成标识兜底）**，在保持 11 包无环架构、零下游业务词汇泄漏与三平台 100% 向后兼容的前提下完成最小外科热修。

| id | 优先级 | 状态 | 类型 | 任务名 | 依赖 | 隔离 | 范围 |
|---|---|---|---|---|---|---|---|
| Q-01 | P0 | 修复中 | 编排 | prism-ime-blur-discard-and-cross-pane-button-focus | 无 | worktree | 阅读本文 Q-01 正文 |

---

### 各项共同约定

- **环境、只读边界与文档/RC 门禁铁律**：
  - 执行命令前确保 `export PATH="$HOME/.moon/bin:$PATH"`（需要 `node` 时自动纳入 `$HOME/.nvm/versions/node` 下最新 `bin`）。
  - `.deps/{delta,layout,locus,headless}` 为指向只读上游的依赖目录，**严禁**修改其内任何文件，**严禁**无包路径裸跑 `moon info` 或裸跑 `moon fmt`（统一使用 `bash scripts/update-mbti.sh`，格式化显式指定 `moon fmt ./src README.mbt.md src/guide.mbt.md` 或对应 `.mbt` 包）。
  - **框架纯粹性红线**：`fluxionlab/prism` 是跨桌面应用的通用 L3 框架，所有源码、注释、测试与文档必须完全使用通用 UI 框架术语，**绝对禁止**出现任何特定下游业务产品名或嵌入式引擎名。
  - **严格遵守 `scripts/check-docs.sh`、`scripts/check-rc-cleanup.sh` 与向后兼容铁律**：
    1. 5 份公开开发文档及 `src/`、`scripts/`、`platforms/`、`.github/` 中**绝对禁止出现任何机器私有用户主目录绝对路径**（如 `/Users/...`、`/home/...`、`C:\Users\...`）；
    2. 根包 `src/` 只暴露 `pub fn version() -> String`（`root_pub == 1`），业务构建器 API 一律放在 `@app`，线协议常量不泄漏至 `src/app/`（`app_leaks == 0`），既有公开 API 与 C-ABI 结构体二进制布局 100% 向后兼容；
    3. 凡在 `src/` 改动或新增结构体字段，必须在 `bash scripts/check-rc-cleanup.sh` 下保持 `violations=0 unknown=0`；
    4. 每个实现步与每个里程碑均须运行 `bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`bash scripts/check-rc-cleanup.sh`、`bash scripts/test-external-app.sh` 与 `bash scripts/verify-clean-clone.sh` 零警告全绿。
- **准入分类与价值判断（无人值守必填项，按性质拆分 `A + B` 类，零 C 类）**：
  - **准入分类**：
    - **A 类（组合态 `1 -> 0` 失焦与 `1 -> 1` 切焦 OS IME 清理、跨分栏点击可聚焦按钮焦点归入、同步格式化受控 `on_input` 回声保护、独立虚拟列表点击落焦及三端原生宿主行为）**：由 `native`/`js`/`wasm-gc` 三后端同构单测、C11 桥接测试、macOS AppKit/Metal 宿主测试、Windows Win32/IMM32 宿主测试、`test-external-app.sh`、`verify-clean-clone.sh` 及 GitHub Actions 三平台（`ubuntu-latest`、`macos-latest`、`windows-latest`）CI 直接判定。
    - **B 类（全仓确定性结构不变量——复用既有 `scripts/` 门禁并输出非零分母计数）**：`scripts/check-docs.sh`、`scripts/check-rc-cleanup.sh`（`violations=0 unknown=0`）与 `scripts/audit-native-symbols.mjs`。
  - **信任基允许范围**：MoonBit `1.0` 编译器与标准库、`clang`/`cl.exe`/`nm`/`dumpbin.exe`、AppKit（`NSTextInputContext`/`NSCursor`）、Win32 IMM32 及本仓三平台门禁脚本。
  - **残余容忍**：`0`。
  - **付费外部验证上限**：`0` 美元。
  - **范围判定与降级分支**：范围严格限定于 `Q-01` 所列 5 项微补丁；无降级裁剪分支。

### Q-01 正文

- **目标**：彻底闭合活跃 CJK IME 组合期间编辑器 `1 -> 0` 失焦残留系统候选缓冲以及跨容器点击不自获焦的可聚焦按钮时焦点悬留在旧容器的两项边界缺陷，并一并收口 3 项框架防呆与一致性细节。
- **边界与编号要求**：
  1. **活跃 IME 组合态编辑器失焦至非编辑区/只读编辑器（`has_focused_editor: 1 -> 0`）时立即清理原生 OS IME 预编辑缓冲（修复 `[P1-01]`）**：
     - 在 `platforms/macos/prism_macos_host.m`（`macos_sync_editor_focus_state`，`#L7735-L7779`）与 `platforms/windows/prism_windows_host.cpp`（`win_apply_focused_editor_state`，`#L2557-L2593`）中，将原生输入法未提交组合缓冲的清理触发条件从仅 `editor_switched && prev_ime_active`（`1 -> 1`）扩展为 **`(editor_switched || (prev_has_ed && !next_has_ed)) && prev_ime_active`**（Windows 须在 `win_sync_ime_context` 解绑 `HIMC` 之前先执行 `win_cancel_os_ime_composition(host)`）：
       - 确保当可编辑编辑器在活跃组合期间失焦至 `BoxBuilder::focusable(true)` 面板空白、可聚焦按钮、只读编辑器或 `clear_focus()`（`1 -> 0`）时，宿主当拍即调用 `[[host->view inputContext] discardMarkedText]`（macOS，带既有 `!host->in_host_callback && !host->in_ime_discard_marked_text` 重入守卫）与 `ImmNotifyIME(himc, NI_COMPOSITIONSTR, CPS_CANCEL, 0)`（Windows），消除残留系统候选浮窗及后续 `0 -> 1` 重新聚焦时的二次重入重复上屏；
       - 同时因 `1 -> 0` 当拍已将 `ime_marked_active` / `ime_composing` 归零，后续 `0 -> 1` 聚焦新编辑器时绝不二次误触发；同步更新 `platforms/macos/test_macos_host.m:18245-18262` 与 `platforms/windows/test_windows_host.cpp:12785-12802` 第 6 步断言（`1 -> 0` 失焦当拍计数由 `1` 增至 `2`，随后 `0 -> 1` 聚焦 Editor B 保持 `2` 不再递增），并新增“单可编辑编辑器组合态点击 `focusable(true)` 面板空白失焦 → 取消 OS IME → 再点回该编辑器输入普通字符零残留预编辑串”宿主回归测试（涉及 `prism_windows_host.cpp` 改动后可提前建 Draft PR 预跑 `windows-latest` CI 验证）。
  2. **跨分栏点击不自获焦的可聚焦子控件（如 `ButtonBuilder::focusable`）时外层 `BoxBuilder::focusable(true)` 自动接管容器焦点（修复 `[P1-02]` `2B`）**：
     - 在 `src/app/blueprint.mbt:2803-2836` `BoxBuilder::focusable(true)` 的冒泡 `PointerDown` 监听器中：鉴于 `@locus.PointerRouter` 先执行目标及深层子节点的 `PointerDown` 监听器再冒泡至外层 `box_scene`，任何在 `PointerDown` 自获焦的可聚焦后代（如 `TextEditorView` 或嵌套内层 `BoxBuilder..focusable(true)`）在事件冒泡到达 `box_scene` 时**已经**使 `core.focus.focused()` 落入 `box_focus` 子树（即 `already_in_box_subtree == true`）；而 `ButtonBuilder::focusable` 在 `PointerDown` 上不自获焦，若点击前焦点位于**另一侧兄弟分栏或 `None`**，冒泡到达 `box_scene` 时 `already_in_box_subtree` 仍为 `false`（且 `core.focus.focused() != Some(box_focus)`）；
     - 因此将第 2816–2822 行 `find_by_scene_node(sn)` 置 `skip_box_focus = true` 的分支同样纳入 `already_in_box_subtree` 守卫（即仅当事件到达 `box_scene` 时焦点**已经**位于 `box_focus` 真后代子树内时才跳过 `core.focus.focus(box_focus)`）：
       - **严格保持全部既有行为零回退**：① 点击面板内 `TextEditor`（无论原焦点在面板内外）保持聚焦 `TextEditor`；② 点击嵌套内层 `focusable(true)` 子 `Box`（`subtree_shortcut_and_box_focus_test.mbt` 第 6 步）保持聚焦内层 `inner_panel.focus_group()`；③ 原焦点已在面板内兄弟控件（如 `TextEditor`，第 4 步）时点击面板内可聚焦/不可聚焦 `ButtonBuilder`，`PointerDown` 不抢走 `TextEditor` 焦点（`PointerUp` `on_click` 照常执行）；
       - **新增闭环**：当原焦点位于面板外（另一侧分栏 `Panel A` 的编辑器或 `None`）时，用鼠标点击 `Panel B`（`focusable(true)`）内的 `ButtonBuilder..focusable(...)`，`Panel B` 在 `PointerDown` 即把焦点迁入 `Panel B.focus_group()`（若该按钮 `on_click` 在 `PointerUp` 主动聚焦自身或弹窗控件亦照常覆盖），彻底消除跨分栏点按钮后焦点悬留在旧分栏的死锁；补充双分栏 `ShortcutScope::subtree` + `ButtonBuilder::focusable` 跨栏点击与 `Escape` 路由单测。
  3. **受控 `bind_value` 搭配同步转换/截断型 `on_input` 的组合期回声保护（修复 `PRISM-V8-P2-01`）**：
     - 在 `src/app/blueprint.mbt`（`sync_editor_internal_text_changes` 与 `with_editor_user_edit`）、`src/app/session.mbt` 及 `src/app/facade.mbt`（`MountedTextEditor::bind_value`）以两道紧约束扩展 `last_ime_on_input_echo` 匹配，兼顾同步格式化写回与单向受控输入（如 `on_input` 不写回绑定源的场景）：
       1. **调用前后无追踪快照比对**：当活跃 IME 组合期间调用 `ed.on_input.call(after_display)` 时，调用前先记录主回声 `(ver, after_display)`，并在绑定了 `bind_value_getter` 时无追踪读取 `pre_bound = self.rt.untrack(getter)`；`ed.on_input.call` 返回后（若编辑器仍存活且仍处于 `has_marked_text()`），再无追踪读取 `post_bound = self.rt.untrack(getter)`——**仅当 `post_bound != pre_bound` 时**（证明业务确实在 `on_input` 内部同步改写了受控状态源，如 `max_len` 截断或大小写转换），才将同步派生值 `(ver, post_bound)` 一并纳入当前 `edit_version` 的回声白名单（单向受控输入框 `post_bound == pre_bound` 绝不将旧绑定值塞入白名单）；
       2. **单次消费与当轮 `scheduler.flush()` 后即时失效**：`bind_value` 的 `autorun` 命中回声白名单时立即消费清除对应项，并在当轮事件/帧 `scheduler.flush()` 结束时清空未消费的瞬时回声项（绝不跨帧悬留误吞下一帧的真实外部同值重置），而 `on_input` 之外由外部按钮/异步回调触发的 `atom.set(...)` 仍正常排入 `pending_external_sync` 并在组合结束/取消时生效；
     - 补充单测同时覆盖正向「`max_len` 同步截断型受控 `on_input` 跨多拍输入拼音并按 `Escape` 取消组合完整保留原 `committed_text` 与 Undo 栈」与反向「单向受控 `on_input` 不写 `Atom`、下一帧组合期外部主动重置回原绑定值仍正常排入 `pending_external_sync` 并在取消组合后生效」。
  4. **独立 `VirtualList` / `VirtualTable` / `VirtualTree` 被动滚轮根在 `BoxBuilder::focusable` 下的点击落焦一致性（修复 `PRISM-V8-P2-02`）**：
     - 在 `src/app/blueprint.mbt`（`RegisteredVirtualSync` 与 `AppCore::is_passive_scroll_root_scene`）记录并纳入独立挂载的 `@app.virtual_list`（`list.viewport_scene()`）、`@app.virtual_table`（`table.root_scene()`）与 `@app.virtual_tree`（`tree.viewport_scene()`）被动滚轮视口根节点，使 `focusable(true)` 面板内点击独立虚拟列表的空白区或纯装饰行与包裹在 `ScrollView` 内时行为一致（正常将焦点从兄弟 `TextEditor` 归位至 `box_focus`，而点击行内不可聚焦交互 `@app.button` 仍保持 `TextEditor` 焦点），补齐对应单测。
  5. **macOS 未挂载 `externalView == nil` 空原生槽光标过滤与显式空串 `focus_key=""` 合成标识兜底（修复 `PRISM-V8-P2-03`）**：
     - 在 `platforms/macos/prism_macos_host.m` 的 `macos_hit_uncovered_native_slot` 与紧邻的 `macos_has_visible_external_slot` 中统一跳过 `(rec.clipView != nil && [rec.clipView isHidden]) || rec.externalView == nil || [rec.externalView isHidden]` 的空槽位（与 `PrismSlotClipView::hitTest:` 透传语义严格一致，保证未挂载真实 `externalView` 时 Layer 0 光标更新与 AppKit `cursorRect` 均正常生效）；在 `src/app/session.mbt` `query_interaction_state` 中将编辑器焦点键匹配收紧为 `Some(k) if k.length() > 0 => k`，防止调用方显式传 `focus_key=""` 时退化为空标识；补充对应单测。
- **验收约束与价值判断**：完全遵循上文「各项共同约定」；最后里程碑须通过本地全套五道门禁（`ci.sh`、`check-docs.sh`、`check-rc-cleanup.sh`、`test-external-app.sh`、`verify-clean-clone.sh`）及 GitHub PR 三平台 CI 全绿后合入 `main`。
