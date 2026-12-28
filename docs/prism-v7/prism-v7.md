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

0. 在主仓库根执行 `git pull --ff-only`，然后读本文开头 `status` 与「队列」表。本文的每次改动在标记后立即同步。下文的「同步」指：在主仓库根执行 `git add docs/prism-v7/prism-v7.md && (git diff --cached --quiet || git commit -m "queue(prism-v7): sync status") && git push origin main`；推送被拒绝时 `git pull --ff-only`，从第 0 步重新执行一次。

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

4. 如果完成第 2、3 步后，表中已经没有 `未修复` 也没有 `修复中` 的行：将本文开头 `status` 改为 `已完成`，同步。同步成功后，仅当「队列」表中**全部行状态均为 `已修复`**（零 `已终止` 行）且本机存在下游队列 `/Users/draco/Work/danwan/client-mbt-wt/main/docs/danwan-client-mbt-v3/danwan-client-mbt-v3.md` 时，在主仓库根确认 `git pull --ff-only` 最新后执行一次跨仓下游接力：`bash /Users/draco/Work/danwan/client-mbt-wt/main/prompt/skill/new_antigravity_session.sh -w /Users/draco/Work/danwan/client-mbt-wt/main --model gemini-4-neon-high 'Please execute /Users/draco/Work/danwan/client-mbt-wt/main/docs/danwan-client-mbt-v3/danwan-client-mbt-v3.md'`（若本队列含任何 `已终止` 行则严禁触发下游接力，留到第 5 步报告）。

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
使用全局 skill orchestrated-task（阅读 `/Users/draco/.agents/skills/orchestrated-task/SKILL.md`）生成任务文件，然后在本 session 里作为主 agent 执行它。需求：${范围}（含队列文档中的「各项共同约定」），以其中描述的事项为任务需求。特别注意：`fluxionlab/delta`、`fluxionlab/layout`、`fluxionlab/locus`、`fluxionlab/headless` 是我们自己的框架，如果是因为上游框架原因导致问题无法解决，应该直接提出需求，我们可以修改框架来支持，不能用其他方法强行绕过。如果发现对上游框架有需求，你应该立即停止生成任务，到主仓库根队列文档 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v7/prism-v7.md`「队列」表中将 `${任务名}` 状态改为 `已终止` 并按队列文档第 0 步同步，然后使用 `Please execute /Users/draco/Work/fluxionlab/prism/main/docs/prism-v7/prism-v7.md` 作为 prompt 启动一个新的 chat，只要启动就可以结束。**使用 `/Users/draco/Work/fluxionlab/prism/main/prompt/skill/new-antigravity-session.md` 中的方法来启动新的 chat，启动参数 `-w /Users/draco/Work/fluxionlab/prism/main`。**

注意：
1. 一定使用 ${任务名} 作为任务 slug（任务文件 docs/${任务名}/${任务名}-task.md）。范围中的「本文」指队列文档 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v7/prism-v7.md`（请从该绝对路径或当次检出的 `docs/prism-v7/prism-v7.md` 读取「各项共同约定」及对应的 Q-xx 正文）。
2. 模型放置：主 agent Gemini 4 Neon / High；独立评审 Gemini 4 Neon / High；工作者 Gemini 4 Neon / High；验收者 Gemini 4 Neon / High。在 Antigravity 内派发子角色时使用 `invoke_subagent`（`TypeName: "self"`, `Model: "inherit"`，brief 中写明本任务执行目录 `${执行目录}` 以便子角色每次 `run_command` 先 `cd "${执行目录}"`），并用 `send_message` 实现同一步续用与双工问答。
3. 本任务属于队列 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v7/prism-v7.md`。生成任务文件时，在「任务」一节的「任务特定说明」里写入下面这段接力条款（原文），并在 retro.md 的运行标题之后重复一次：「本任务属于队列 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v7/prism-v7.md`。主 agent 在任何终止出口（状态头 status 为 已完成、停止尝试、不可实现 或 协议失败）写入终态总结并向用户报告之后、启动接力会话之前，必须先把 `docs/${任务名}/` 的终态记录提交落盘（执行 `git add -A docs/${任务名} && (git diff --cached --quiet || git commit -m "docs(${任务名}): record terminal status")` 并确认 `git status --porcelain` 为空；若本任务直接在 `main` 分支执行，紧接着执行 `git fetch origin && git merge --no-edit origin/main && git push origin main` 将该纯文档终态记录推送至远端，无需重跑 CI；若本任务在隔离 worktree 执行，仅当终态 status 为 `已完成` 时按第 6 条将终态记录合入并推送 `main`，当终态 status 为 `停止尝试`、`不可实现` 或 `协议失败` 时只执行 `git push -u origin ${任务名}` 保留分支与 worktree 现场，严禁将未验收通过的分支推送至 `main`）。完成上述终态记录同步后，使用 `/Users/draco/Work/fluxionlab/prism/main/prompt/skill/new-antigravity-session.md` 中的方法启动一个新的 chat（执行 `bash /Users/draco/Work/fluxionlab/prism/main/prompt/skill/new_antigravity_session.sh -w /Users/draco/Work/fluxionlab/prism/main --model gemini-4-neon-high 'Please execute /Users/draco/Work/fluxionlab/prism/main/docs/prism-v7/prism-v7.md'`），只要启动并确认输出 conversationId 就可以结束，不要自己执行队列文档。主会话中断后恢复的主 agent 到终态时同样执行本条。」
4. 生成后不要停下等待用户：立即按任务文件「主 agent」段的「首次进入」开始立项，并全程作为主 agent 运行到终态，终态后按第 3 条接力。若 docs/${任务名}/${任务名}-task.md 已经存在（上一个主会话中断），不要重新生成，按「主会话中断后的恢复」继续。
5. 生成阶段无法完成（准入分类或价值判断写不出、前置资源不满足等需要用户决定的情况）时不要向用户提问：把原因写进 docs/${任务名}/retro.md（目录不存在则创建；不要写任务文件和方案文档），到主仓库根的队列文档 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v7/prism-v7.md`「队列」表中把任务名为 ${任务名} 的一行状态改为`已终止`并按队列文档第 0 步同步改动，然后用第 3 条的方法启动 `Please execute /Users/draco/Work/fluxionlab/prism/main/docs/prism-v7/prism-v7.md`，启动即结束。重新派发时沿用同一 slug 与目录（只留下 retro.md、没有任务文件的目录不算已有任务），不改用 -v2 等新 slug。
6. 本任务在隔离 worktree `${执行目录}`（分支 `${任务名}`，从 `main` 切出）上执行，不直接改动 `main`：检查点提交推送到 `origin ${任务名}`。生成任务文件时把本条写进「任务特定说明」，并把「合入 main」作为最后一个里程碑的完成条件：工作者把最新 `origin/main` 合并进分支（`git fetch origin && git merge --no-edit origin/main`，不用 rebase；冲突按仓库规则解决，共享的台账与清单取并集），`bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`bash scripts/check-rc-cleanup.sh`、`bash scripts/test-external-app.sh` 与 `bash scripts/verify-clean-clone.sh` 通过后先 `git push -u origin ${任务名}`，再创建或转正 PR（`gh pr create --base main --head ${任务名} --fill` 或 `gh pr ready ${任务名}`），轮询确认检查已注册（`until [ "$(gh pr checks ${任务名} --json name --jq 'length' 2>/dev/null || echo 0)" -gt 0 ]; do sleep 3; done`；严禁直接 `until gh pr checks ${任务名}`，因 pending 返回退出码 8、失败返回 1 会死循环）后执行 `gh pr checks ${任务名} --watch`（确认 `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台全绿），全绿后 `gh pr merge ${任务名} --merge`（不要传 `--delete-branch` 以免 worktree 内切回 `main` 报错）；验收者在 `origin/main` 的干净克隆上核验该里程碑及三平台 CI 运行记录。终态之后、接力之前，主 agent 先执行 `git add -A docs/${任务名} && (git diff --cached --quiet || git commit -m "docs(${任务名}): record terminal status")` 并确认 `git status --porcelain` 为空；仅当终态 status 为 `已完成` 时执行 `git fetch origin && git merge --no-edit origin/main && git push origin HEAD:main`（若推送被拒则重新 `git fetch origin && git merge --no-edit origin/main` 后重试直至成功）；非 `已完成` 终态只执行 `git push -u origin ${任务名}`，严禁推送 `main`。`.deps/{delta,layout,locus,headless}` 为只读上游符号链接，严禁修改其内任何文件或无路径裸跑 `moon info`（统一运行 `bash scripts/update-mbti.sh`）。队列文档本身只在主仓库根改动，不在本 worktree 改动。
```

## 循环派发模板

```
生成循环任务：
${范围}，深度求证其中指出的所有问题，如果问题存在就进行修复。特别注意：`fluxionlab/delta`、`fluxionlab/layout`、`fluxionlab/locus`、`fluxionlab/headless` 是我们自己的框架，如果是因为上游框架原因导致问题无法解决，应该直接提出需求，我们可以修改框架来支持，不能用其他方法强行绕过。如果发现对上游框架有需求，你应该立即停止生成任务，到主仓库根队列文档 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v7/prism-v7.md`「队列」表中将 `${任务名}` 状态改为 `已终止` 并按队列文档第 0 步同步，然后使用 `Please execute /Users/draco/Work/fluxionlab/prism/main/docs/prism-v7/prism-v7.md` 作为 prompt 启动一个新的 chat，只要启动就可以结束。**使用 `/Users/draco/Work/fluxionlab/prism/main/prompt/skill/new-antigravity-session.md` 中的方法来启动新的 chat，启动参数 `-w /Users/draco/Work/fluxionlab/prism/main --model gemini-4-neon-high`。**

注意：
1. 一定使用 ${任务名} 作为任务名.
2. 启动新 session 的部分使用 `/Users/draco/Work/fluxionlab/prism/main/prompt/skill/new-antigravity-session.md` 的版本（参数 `-w <目录> --model gemini-4-neon-high`）.
3. 如果正常生成任务，完成后应该直接启动新 session 执行 Task 1.
4. 本循环任务属于队列 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v7/prism-v7.md`。生成任务文件时必须把该路径写入任务文件头部 `queue:` 字段，并把所有终止出口写成启动 `Please execute /Users/draco/Work/fluxionlab/prism/main/docs/prism-v7/prism-v7.md`（不要写成「终止，不启动新的 chat」）。
```

## 并列派发模板

```
建立并行监督（队列内嵌模式）：
使用全局 skill parallel-supervisor 的队列内嵌模式建立并行监督。${范围}，按该正文小节中的子项表建立，不要重新拆分、不要合并子项，也不要重新判定改动面。

注意：
1. 一定使用 ${任务名} 作为监督名，并列文档为 prompt/${任务名}.md。范围中的「本文」指队列文档 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v7/prism-v7.md`。
2. 本批次属于队列 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v7/prism-v7.md`：建立时必须把 `queue: /Users/draco/Work/fluxionlab/prism/main/docs/prism-v7/prism-v7.md` 写入并列文档头部，汇合终止句写成启动 `Please execute /Users/draco/Work/fluxionlab/prism/main/docs/prism-v7/prism-v7.md`；队列接力使用 `/Users/draco/Work/fluxionlab/prism/main/prompt/skill/new-antigravity-session.md` 的版本，启动参数 `-w /Users/draco/Work/fluxionlab/prism/main --model gemini-4-neon-high`。
3. 全部扇出即完成，不要等待，不要自己执行 Task 1，也不要自己执行「分支」或「汇合」一节。
4. 扇出模板中按 parallel-supervisor 的自有框架条款示例写入自有框架条款（框架：`fluxionlab/delta`、`fluxionlab/layout`、`fluxionlab/locus`、`fluxionlab/headless`）。
```

## 队列

来源：针对 `prism-v6` 合入后二次深度架构审计发现的 **Run-Once `root(ctx)` 首帧原生宿主生命周期请求漏排空、Windows 只读编辑器未解绑 `HIMC` 输入上下文、子树焦点作用域构造器与冒泡后兜底快捷键阶段（`ShortcutScope::subtree` + `ShortcutPhase::AfterBubble` + `BoxBuilder::focus_group`）原语缺失、`SplitPane` `max_second` 对称限宽缺失、`MountedTextEditor::resync_bound_value` 与独立子作用域双向销毁联动、`Popover`/`Tooltip` `auto_size` 多行折行限高误锁、`BoxBuilder::a11y` 与 `children` 链式顺序鲁棒性、多动态槽同帧刷新焦点回退合并、macOS 三明治双层 `NSTrackingArea` 双发与原生槽光标保护，以及 `src/guide.mbt.md` 与 `README.mbt.md` 规范 URL 本地映射文档门禁闭环**，在保持 11 包无环架构、零下游业务词汇泄漏与三平台 100% 向后兼容的前提下完成框架级收官闭环。

| id | 优先级 | 状态 | 类型 | 任务名 | 依赖 | 隔离 | 范围 |
|---|---|---|---|---|---|---|---|
| Q-01 | P0 | 未修复 | 编排 | prism-lifecycle-drain-subtree-shortcuts-and-host-polish | 无 | worktree | 阅读本文 Q-01 正文 |

---

### 各项共同约定

- **环境、只读边界与文档/RC 门禁铁律**：
  - 执行命令前确保 `export PATH="$HOME/.moon/bin:$PATH"`（需要 `node` 时自动纳入 `$HOME/.nvm/versions/node` 下最新 `bin`）。
  - `.deps/{delta,layout,locus,headless}` 为指向只读上游的依赖目录，**严禁**修改其内任何文件，**严禁**无包路径裸跑 `moon info` 或裸跑 `moon fmt`（统一使用 `bash scripts/update-mbti.sh`，格式化显式指定 `moon fmt ./src README.mbt.md src/guide.mbt.md` 或对应 `.mbt` 包）。
  - **框架纯粹性红线**：`fluxionlab/prism` 是跨桌面应用的通用 L3 框架，所有新增 API 必须与 `fluxionlab/delta` Run-Once 哲学及姊妹 L3 `fluxionlab/basis` 保持正交对称，**绝对禁止**在源码、注释、测试或文档中出现任何特定下游业务名（如浏览器产品名、嵌入式引擎名等）。
  - **严格遵守 `scripts/check-docs.sh`、`scripts/check-rc-cleanup.sh` 与向后兼容铁律**：
    1. `README.mbt.md`（须保持与 `src/README.mbt.md` 一致）、`src/guide.mbt.md`、`AGENTS.md`、`docs/agent-project-profile.md`、`docs/desktop-architecture-overview.md` 及 `src/`、`scripts/`、`platforms/`、`.github/` 中**绝对禁止出现任何机器私有用户主目录绝对路径**（如 `/Users/...`、`/home/...`、`C:\Users\...`）；
    2. 根包 `src/` 只暴露 `pub fn version() -> String`（`root_pub == 1`），业务构建器 API 一律放在 `@app`（`fluxionlab/prism/app`）；线协议常量只暴露在 `src/wire/`，**严禁**在 `src/app/` 中暴露（保持 `app_leaks == 0`）；既有公开函数新增参数一律采用带默认值的可选参数以保持既有调用点 100% 向后兼容；
    3. 凡在 `src/` 新增持有闭包的结构体字段或容器，必须使用 `@delta.Scoped*`（显式绑定对应组件/会话 `OwnerScope`）或在 `OwnerScope::on_cleanup` 与 `AppSession::destroy_wire` 双路径显式清零（`= None` / `.clear()`），确保 `bash scripts/check-rc-cleanup.sh` 保持 `violations=0 unknown=0`；
    4. 每个实现步与每个里程碑均须运行 `bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`bash scripts/check-rc-cleanup.sh`、`bash scripts/test-external-app.sh` 与 `bash scripts/verify-clean-clone.sh` 零警告全绿。
- **准入分类与价值判断（无人值守必填项，按性质拆分 `A + B` 类，零 C 类）**：
  - **准入分类**：
    - **A 类（具体焦点/快捷键/控件/编辑器行为与跨平台原生宿主行为）**：由 `native`/`js`/`wasm-gc` 三后端同构单测、C11 桥接测试、macOS AppKit/Metal 宿主测试、Windows Win32/IMM32 宿主编译与行为测试、`test-external-app.sh`、`verify-clean-clone.sh` 及 GitHub Actions 三平台（`ubuntu-latest`、`macos-latest`、`windows-latest`）CI 直接判定。
    - **B 类（全仓确定性结构不变量——复用并补强既有 `scripts/` 门禁并输出非零分母计数）**：
      1. *公开文档全集（含 `src/guide.mbt.md` 与 HTML `<a href="...">` 链接）、零私有路径、`root_pub == 1` 与 `app_leaks == 0`*：由增强后的 `scripts/check-docs.sh` 覆盖全体开发文档；
      2. *全仓 Perceus RC 闭包字段双路径对称清零*：复用 `scripts/check-rc-cleanup.sh`（`violations=0 unknown=0`）；
      3. *唯一根 `foreign_library` 归档 C-ABI 导出符号完备性*：复用 `scripts/audit-native-symbols.mjs`。
  - **信任基允许范围**：MoonBit `1.0` 编译器与标准库、`clang`/`cl.exe`/`nm`/`dumpbin.exe` 工具链、平台有文档的 OS API（AppKit `NSTrackingArea`/`NSCursor`、Win32 IMM32 `ImmAssociateContextEx`）及本仓三平台门禁脚本。
  - **残余容忍**：`0`（`unknown = 0`、Perceus RC 泄漏、`root(ctx)` 首帧生命周期请求丢失、Windows 只读文本唤起 IME、快捷键跨子树误劫持或文档死链容忍度均为 `0`）。
  - **付费外部验证上限**：`0` 美元。
  - **范围判定与降级分支**：范围严格限定于 `Q-01` 所列框架原语与原生宿主/文档门禁收口；不引入特定下游业务概念；各项均为核心框架质量要求，无降级裁剪分支。

### Q-01 正文

- **目标**：一次性补齐并硬化 `fluxionlab/prism` 在二次深度复审中定位的 2 项原生宿主 `P1` 缺陷、4 项 `P2` 边界缺陷及 4 项桌面容器/焦点人体工学原语，使多窗格桌面应用无需任何全局快捷键绕行、假计数器 `Atom` 或外部延迟建窗队列即可声明式表达复杂面板交互。
- **边界与编号要求**：
  1. **Run-Once `root(ctx)` 首帧 `WindowLifecycleRequest` 两阶段非重入安全点零丢失排空（修复 `[PRISM-P1-01]`）**：
     - **严禁**在 `attach_window_handle`（此时 C 侧 `entry->has_lifecycle == 0`）或 `prism_macos_host_create` / `prism_windows_host_create` 内部刚调 `set_lifecycle_callbacks` 时提前执行宿主生命周期队列（此时 `enable_native_slots`、`prism_macos_app_attach_window` 与外部嵌入层槽位观察者尚未完成绑定）；必须严格遵循**两阶段非重入安全点**：
       1. *第一阶段（MoonBit `AppCore.lifecycle_requests` -> C `lcbs` 入队）*：在 `src/spine_native/spine_native.mbt` 的 `window_render_frame`（紧随 `emit_window_native_slot_guarded` 之后）以及 `window_dispatch_event*` 末尾（兜底首帧渲染前先派发事件的 C11 桥接测试），调用 `registry.desktop.drain_window_lifecycle_requests(handle)` 并逐条转发至 `window_lifecycle_request_guarded`（此时 `entry->has_lifecycle == 1`，C11 桥接测试在首帧 `render_frame` 即收到 `lcbs`，而 macOS/Windows 宿主的 `lcbs` 安全推入 `host->lifecycle_queue` 且首帧 `native_slots_dirty` 已就绪）；
       2. *第二阶段（C 宿主 `host->lifecycle_queue` 真正执行）*：保持在首帧 `ack_frame` 与原生槽同步之后的既有非重入安全点（macOS 为 `prism_macos_host_commit_pending_frame` 的 `macos_drain_deferred_lifecycle(host)`，Windows 为 `prism_windows_host_render_frame -> win_sync_post_dispatch_state` 的 `win_drain_pending_lifecycle(host)`）；
     - 在 `platforms/windows/prism_windows_host.cpp` 同步补齐 `lcbs.request_set_window_title`（复用 `SetWindowTextW`）与 `lcbs.request_close_window`（延迟投递 `PostMessageW(hwnd, WM_CLOSE, 0, 0)` / 宿主关闭钩子），确保业务在 `root(ctx)` 首帧同步调用 `request_set_window_title`、`request_set_appearance`、`request_open_window`、`request_raise_window`、`request_focus_native_slot`、`request_close_window` 时在 C11 桥接、macOS 与 Windows 原生宿主上 100% 精确执行一次（`request_open_child_popup` / `request_update_child_popup_frame` 在 C11 桥接与 macOS 原生宿主上 100% 精确执行一次，不在本任务为 Windows 从零新建子 `HWND` 浮层系统）。
  2. **Windows 原生宿主 `EditorConfig.read_only` 与非编辑焦点 `HIMC` 动态解绑（修复 `[PRISM-P1-02]`）**：
     - 在 `platforms/windows/prism_windows_host.cpp`（`win_sync_focused_editor_and_blink`、`WM_SETFOCUS`、`WM_IME_STARTCOMPOSITION` 及销毁清理路径）根据 `has_focused_editor` 同步管理 Win32 IMM32 输入上下文（当 `has_focused_editor == 0`，含聚焦 `read_only` 编辑器或普通按钮/无焦点时，通过 `ImmAssociateContextEx(hwnd, nullptr, 0)` 与可注入 `imm_ops` 测试钩子解绑 `HIMC` 并拒绝启动 IME 组合；当 `has_focused_editor != 0` 时恢复 `IACE_DEFAULT`；窗口销毁前恢复默认关联），核对 Windows 构建/测试脚本的 `imm32.lib` 链接，并在 Windows 宿主测试中断言聚焦 `read_only` 编辑器与可编辑编辑器切换时 `HIMC` 解绑/恢复次数及字母键零误触发 IME 组合（**增效提示**：本机为 macOS，完成第 1、2 项涉及 `prism_windows_host.cpp` 的中间里程碑后即可提前推送分支建立 Draft PR 预跑一次 `windows-latest` CI 编译与单测验证，避免留到最后里程碑才首次跑 MSVC）。
  3. **子树焦点作用域构造器、`BoxBuilder` 容器焦点能力与冒泡后兜底快捷键阶段（补齐 `[2B-03]`）**：
     - 鉴于 `src/focus` 中既有 `ShortcutScope::Node(FocusId)` 已天然沿 `build_bubble_path` 匹配 `FocusId` 整个后代焦点子树（含 `focusable=false` 的分组节点），**保持 `pub(all) enum ShortcutScope { Node(FocusId); Trap(TrapId); Global }` 变体集合不变**（不引入重复变体破坏穷举匹配），新增语义化构造辅助函数 `pub fn ShortcutScope::subtree(root : FocusId) -> ShortcutScope`（返回 `ShortcutScope::Node(root)`）；
     - 新增 `pub(all) enum ShortcutPhase { BeforeCapture; AfterBubble }`，并在 `FocusManager::register_shortcut` 新增可选参数 `phase? : ShortcutPhase = BeforeCapture`：
       - `BeforeCapture`（默认，100% 保持现有行为）：在 Phase 1（捕获/目标/冒泡 `on_key` 之前）匹配执行；
       - `AfterBubble`：仅当 Phase 1 `BeforeCapture` 与 Phase 2（捕获 → 目标 → 冒泡 `on_key` 及编辑器内建按键——无 IME 预编辑的 `Escape` 在编辑器内天然不消费）均未消费该按键时，在进入 Phase 3（`Tab`/`Shift+Tab`/方向键漫游）之前按路径特异性与优先级匹配执行；同样严格遵守 `ignore_during_ime`、`editor_filter` 与活跃焦点陷阱 `block_global_shortcuts` 规则；
     - 在 `src/app` 的 `ViewCtx::register_shortcut` 与 `ViewCtx::register_command_shortcut` 透传可选 `target? : @focus.ShortcutScope` 与 `phase? : @focus.ShortcutPhase`（默认 `Global` 与 `BeforeCapture`），并在 `@app.BoxBuilder` 暴露 `pub fn BoxBuilder::focus_group(self) -> @focus.FocusId` 以及可选容器可聚焦配置（支持将面板根容器设为 `focusable=true, tab_index=-1`：既不进入 `Tab` 环，又能在点击面板空白背景或子浮层卸载触发 `NodeRemoved` 回退时接住焦点而不掉回 `None`），实证「面板内嵌套可编辑 `TextEditor` + 二级子浮层时：IME 组合按 `Escape` 只消预编辑；二级子浮层 Phase 2 `on_key` 优先关子浮层且卸载后焦点回落面板容器根；再次按 `Escape` 或焦点在面板内 `TextEditor`（无 IME）按 `Escape` 命中 `ShortcutScope::subtree(panel_focus_id) + AfterBubble` 收起面板；焦点在兄弟窗格按 `Escape` 绝不误关该面板」。
  4. **`SplitPane` `max_second` 对称限宽与 `Popover`/`Tooltip` `auto_size` 多行折行高度修复（补齐 `[2B-04]` + 修复 `[PRISM-P2-03]`）**：
     - 在 `src/widgets` `SplitPaneConfig`（及 `@app.split_pane`）新增可选参数 `max_second? : Double? = None`，与 `max_first : Double?` 完全对称地在 `compute_split_geometry`、拖拽分割条、`set_first_size`/`set_second_size` 与容器缩放时原生夹紧第二窗格最大尺寸（无需外部 `on_change` 重入回写）；
     - 修复 `src/widgets/popover.mbt` 与 `src/widgets/tooltip.mbt` 中 `auto_size = true` 在首趟超宽触发宽度收紧重测时误将未折行单行高度锁为 `max_height` 的缺陷（收紧宽度后交叉轴上限须遵循 `config.max_height` 与视口可用高度，使多行折行文本完整展开不截断），并在浮层打开期间内部响应式文本触发测量失效时自动重放宽重测。
  5. **`MountedTextEditor` 绑定值重同步/独立子作用域双向销毁联动、`BoxBuilder::a11y` 顺序鲁棒性与同帧多槽焦点回退合并（补齐 `[2B-05]`、`[2B-06]` + 修复 `[PRISM-P2-02]`）**：
     - 为 `@app.MountedTextEditor` 新增 `pub fn MountedTextEditor::resync_bound_value(self) -> Bool`（在编辑器存活且未处于活跃 IME 预编辑时，重新求值 `bind_value` 绑定的 getter 并将编辑器显示文本重置为模型规范值，无需业务侧维护假 `tick` `Atom`）；同时将 `@app.text_editor` 的 `TreeSlotNode` 叶子挂载、`focus_id`、`a11y_id` 与编辑器注册统一绑定在专属子 `OwnerScope`（`ed_scope`）上，**既**提供 `pub fn MountedTextEditor::dispose(self) -> Unit`，**又**与 `TextEditorView::dispose()` 建立双向幂等销毁联动（无论调用 `ed.dispose()` 还是 `ed.view.dispose()` 均完整销毁 `ed_scope` 并拆卸槽位叶子与焦点/无障碍节点），确保命令式销毁单个编辑器绝不破坏父容器后续 `for_each`/`mount_keyed` 槽位偏移或残留孤儿焦点节点；
     - 在 `AppSession::render_frame_wire` 执行 `self.core.scheduler.flush()` 外层包裹 `self.core.focus.with_deferred_focus_fallback(...)`，确保同一帧内跨多个独立 `mount_dynamic`/`mount_keyed` 槽位迁移焦点时合并结算回退；
     - 消除 `BoxBuilder` 中 `..children(...)` 先于 `..a11y(...)` 调用时子节点（含内部动态槽锚点）无障碍父节点越级挂到外层祖先的顺序陷阱，使两种链式顺序生成等价的无障碍父子树。
  6. **macOS 三明治层 `NSTrackingArea` 去重、原生槽光标保护与 `check-docs.sh` 规范 URL 本地映射门禁闭环（修复 `[PRISM-P2-04]`、`[PRISM-P2-01]`）**：
     - 在 `platforms/macos/prism_macos_host.m` 统一 `PrismHostView` 与 `PrismOverlayHostView` 的 `mouseMoved:` 追踪与派发归属：活跃浮层命中时每次真实鼠标移动仅向 MoonBit 派发 **1 次** `PointerMove`（消除双重派发），且当鼠标位于无浮层遮挡的活跃 `NativeSurfaceSlot`（`ExternalView`）矩形上方时，`macos_apply_cursor` 不以底板空白 `Arrow` 覆盖 `ExternalView` 自维护的原生光标（有浮层遮挡时则由浮层光标接管）；
     - 更新 `README.mbt.md` 与 `scripts/check-docs.sh`：为兼顾 `src/README.mbt.md -> ../README.mbt.md` 软链逐字节一致、GitHub 根视图与 `src/` 视图及 `mooncakes.io` 可达性，与 `README.mbt.md` 既有 `https://raw.githubusercontent.com/fluxionlab/prism/refs/heads/main/...` 规范一致，将 `README.mbt.md` 中的跨目录仓库链接统一改写为规范 URL `https://github.com/fluxionlab/prism/blob/main/<repo-rel-path>`；将 `src/guide.mbt.md` 纳入 `scripts/check-docs.sh` 的 `developerDocs` 扫描全集，扩展链接检查同时覆盖 Markdown `[...](...)`、HTML `href="..."`/`src="..."` 以及 `https://github.com/fluxionlab/prism/blob/main/<path>` / `https://raw.githubusercontent.com/fluxionlab/prism/refs/heads/main/<path>` 前缀的本地磁盘路径存在性映射校验（剥离前缀与 `#anchor` 后断言 `<rootDir>/<path>` 真实存在），并刷新 `src/guide.mbt.md` 与 `docs/agent-project-profile.md` 中过时的历史测试断言计数与新增原语说明。
- **验收约束与价值判断**：完全遵循上文「各项共同约定」；最后里程碑须通过本地全套五道门禁（`ci.sh`、`check-docs.sh`、`check-rc-cleanup.sh`、`test-external-app.sh`、`verify-clean-clone.sh`）及 GitHub PR 三平台 CI 全绿后合入 `main`。
