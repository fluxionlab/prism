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

0. 在主仓库根执行 `git pull --ff-only`，然后读本文开头 `status` 与「队列」表。本文的每次改动在标记后立即同步。下文的「同步」指：在主仓库根执行 `git add docs/prism-v6/prism-v6.md && (git diff --cached --quiet || git commit -m "queue(prism-v6): sync status") && git push origin main`；推送被拒绝时 `git pull --ff-only`，从第 0 步重新执行一次。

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

4. 如果完成第 2、3 步后，表中已经没有 `未修复` 也没有 `修复中` 的行：将本文开头 `status` 改为 `已完成`，同步。同步成功后，仅当「队列」表中**全部行状态均为 `已修复`**（零 `已终止` 行）且本机存在下游队列 `/Users/draco/Work/danwan/client-mbt-wt/main/docs/danwan-client-mbt-v2/danwan-client-mbt-v2.md` 时，在主仓库根确认 `git pull --ff-only` 最新后执行一次跨仓下游接力：`bash /Users/draco/Work/danwan/client-mbt-wt/main/prompt/skill/new_antigravity_session.sh -w /Users/draco/Work/danwan/client-mbt-wt/main --model gemini-4-neon-high 'Please execute /Users/draco/Work/danwan/client-mbt-wt/main/docs/danwan-client-mbt-v2/danwan-client-mbt-v2.md'`（若本队列含任何 `已终止` 行则严禁触发下游接力，留到第 5 步报告）。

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
使用全局 skill orchestrated-task（阅读 `/Users/draco/.agents/skills/orchestrated-task/SKILL.md`）生成任务文件，然后在本 session 里作为主 agent 执行它。需求：${范围}（含队列文档中的「各项共同约定」），以其中描述的事项为任务需求。特别注意：`fluxionlab/delta`、`fluxionlab/layout`、`fluxionlab/locus`、`fluxionlab/headless` 是我们自己的框架，如果是因为上游框架原因导致问题无法解决，应该直接提出需求，我们可以修改框架来支持，不能用其他方法强行绕过。如果发现对上游框架有需求，你应该立即停止生成任务，到主仓库根队列文档 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v6/prism-v6.md`「队列」表中将 `${任务名}` 状态改为 `已终止` 并按队列文档第 0 步同步，然后使用 `Please execute /Users/draco/Work/fluxionlab/prism/main/docs/prism-v6/prism-v6.md` 作为 prompt 启动一个新的 chat，只要启动就可以结束。**使用 `/Users/draco/Work/fluxionlab/prism/main/prompt/skill/new-antigravity-session.md` 中的方法来启动新的 chat，启动参数 `-w /Users/draco/Work/fluxionlab/prism/main`。**

注意：
1. 一定使用 ${任务名} 作为任务 slug（任务文件 docs/${任务名}/${任务名}-task.md）。范围中的「本文」指队列文档 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v6/prism-v6.md`（请从该绝对路径或当次检出的 `docs/prism-v6/prism-v6.md` 读取「各项共同约定」及对应的 Q-xx 正文）。
2. 模型放置：主 agent Gemini 4 Neon / High；独立评审 Gemini 4 Neon / High；工作者 Gemini 4 Neon / High；验收者 Gemini 4 Neon / High。在 Antigravity 内派发子角色时使用 `invoke_subagent`（`TypeName: "self"`, `Model: "inherit"`，brief 中写明本任务执行目录 `${执行目录}` 以便子角色每次 `run_command` 先 `cd "${执行目录}"`），并用 `send_message` 实现同一步续用与双工问答。
3. 本任务属于队列 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v6/prism-v6.md`。生成任务文件时，在「任务」一节的「任务特定说明」里写入下面这段接力条款（原文），并在 retro.md 的运行标题之后重复一次：「本任务属于队列 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v6/prism-v6.md`。主 agent 在任何终止出口（状态头 status 为 已完成、停止尝试、不可实现 或 协议失败）写入终态总结并向用户报告之后、启动接力会话之前，必须先把 `docs/${任务名}/` 的终态记录提交落盘（执行 `git add -A docs/${任务名} && (git diff --cached --quiet || git commit -m "docs(${任务名}): record terminal status")` 并确认 `git status --porcelain` 为空；若本任务直接在 `main` 分支执行，紧接着执行 `git fetch origin && git merge --no-edit origin/main && git push origin main` 将该纯文档终态记录推送至远端，无需重跑 CI；若本任务在隔离 worktree 执行，仅当终态 status 为 `已完成` 时按第 6 条将终态记录合入并推送 `main`，当终态 status 为 `停止尝试`、`不可实现` 或 `协议失败` 时只执行 `git push -u origin ${任务名}` 保留分支与 worktree 现场，严禁将未验收通过的分支推送至 `main`）。完成上述终态记录同步后，使用 `/Users/draco/Work/fluxionlab/prism/main/prompt/skill/new-antigravity-session.md` 中的方法启动一个新的 chat（执行 `bash /Users/draco/Work/fluxionlab/prism/main/prompt/skill/new_antigravity_session.sh -w /Users/draco/Work/fluxionlab/prism/main --model gemini-4-neon-high 'Please execute /Users/draco/Work/fluxionlab/prism/main/docs/prism-v6/prism-v6.md'`），只要启动并确认输出 conversationId 就可以结束，不要自己执行队列文档。主会话中断后恢复的主 agent 到终态时同样执行本条。」
4. 生成后不要停下等待用户：立即按任务文件「主 agent」段的「首次进入」开始立项，并全程作为主 agent 运行到终态，终态后按第 3 条接力。若 docs/${任务名}/${任务名}-task.md 已经存在（上一个主会话中断），不要重新生成，按「主会话中断后的恢复」继续。
5. 生成阶段无法完成（准入分类或价值判断写不出、前置资源不满足等需要用户决定的情况）时不要向用户提问：把原因写进 docs/${任务名}/retro.md（目录不存在则创建；不要写任务文件和方案文档），到主仓库根的队列文档 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v6/prism-v6.md`「队列」表中把任务名为 ${任务名} 的一行状态改为`已终止`并按队列文档第 0 步同步改动，然后用第 3 条的方法启动 `Please execute /Users/draco/Work/fluxionlab/prism/main/docs/prism-v6/prism-v6.md`，启动即结束。重新派发时沿用同一 slug 与目录（只留下 retro.md、没有任务文件的目录不算已有任务），不改用 -v2 等新 slug。
6. 本任务在隔离 worktree `${执行目录}`（分支 `${任务名}`，从 `main` 切出）上执行，不直接改动 `main`：检查点提交推送到 `origin ${任务名}`。生成任务文件时把本条写进「任务特定说明」，并把「合入 main」作为最后一个里程碑的完成条件：工作者把最新 `origin/main` 合并进分支（`git fetch origin && git merge --no-edit origin/main`，不用 rebase；冲突按仓库规则解决，共享的台账与清单取并集），`bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`bash scripts/check-rc-cleanup.sh`、`bash scripts/test-external-app.sh` 与 `bash scripts/verify-clean-clone.sh` 通过后先 `git push -u origin ${任务名}`，再创建或转正 PR（`gh pr create --base main --head ${任务名} --fill` 或 `gh pr ready ${任务名}`），轮询确认检查已注册（`until [ "$(gh pr checks ${任务名} --json name --jq 'length' 2>/dev/null || echo 0)" -gt 0 ]; do sleep 3; done`；严禁直接 `until gh pr checks ${任务名}`，因 pending 返回退出码 8、失败返回 1 会死循环）后执行 `gh pr checks ${任务名} --watch`（确认 `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台全绿），全绿后 `gh pr merge ${任务名} --merge`（不要传 `--delete-branch` 以免 worktree 内切回 `main` 报错）；验收者在 `origin/main` 的干净克隆上核验该里程碑及三平台 CI 运行记录。终态之后、接力之前，主 agent 先执行 `git add -A docs/${任务名} && (git diff --cached --quiet || git commit -m "docs(${任务名}): record terminal status")` 并确认 `git status --porcelain` 为空；仅当终态 status 为 `已完成` 时执行 `git fetch origin && git merge --no-edit origin/main && git push origin HEAD:main`（若推送被拒则重新 `git fetch origin && git merge --no-edit origin/main` 后重试直至成功）；非 `已完成` 终态只执行 `git push -u origin ${任务名}`，严禁推送 `main`。`.deps/{delta,layout,locus,headless}` 为只读上游符号链接，严禁修改其内任何文件或无路径裸跑 `moon info`（统一运行 `bash scripts/update-mbti.sh`）。队列文档本身只在主仓库根改动，不在本 worktree 改动。
```

## 循环派发模板

```
生成循环任务：
${范围}，深度求证其中指出的所有问题，如果问题存在就进行修复。特别注意：`fluxionlab/delta`、`fluxionlab/layout`、`fluxionlab/locus`、`fluxionlab/headless` 是我们自己的框架，如果是因为上游框架原因导致问题无法解决，应该直接提出需求，我们可以修改框架来支持，不能用其他方法强行绕过。如果发现对上游框架有需求，你应该立即停止生成任务，到主仓库根队列文档 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v6/prism-v6.md`「队列」表中将 `${任务名}` 状态改为 `已终止` 并按队列文档第 0 步同步，然后使用 `Please execute /Users/draco/Work/fluxionlab/prism/main/docs/prism-v6/prism-v6.md` 作为 prompt 启动一个新的 chat，只要启动就可以结束。**使用 `/Users/draco/Work/fluxionlab/prism/main/prompt/skill/new-antigravity-session.md` 中的方法来启动新的 chat，启动参数 `-w /Users/draco/Work/fluxionlab/prism/main`。**

注意：
1. 一定使用 ${任务名} 作为任务名.
2. 启动新 session 的部分使用 `/Users/draco/Work/fluxionlab/prism/main/prompt/skill/new-antigravity-session.md` 的版本.
3. 如果正常生成任务，完成后应该直接启动新 session 执行 Task 1.
4. 本循环任务属于队列 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v6/prism-v6.md`。生成任务文件时必须把该路径写入任务文件头部 `queue:` 字段，并把所有终止出口写成启动 `Please execute /Users/draco/Work/fluxionlab/prism/main/docs/prism-v6/prism-v6.md`（不要写成「终止，不启动新的 chat」）。
```

## 并列派发模板

```
建立并行监督（队列内嵌模式）：
使用全局 skill parallel-supervisor 的队列内嵌模式建立并行监督。${范围}，按该正文小节中的子项表建立，不要重新拆分、不要合并子项，也不要重新判定改动面。

注意：
1. 一定使用 ${任务名} 作为监督名，并列文档为 prompt/${任务名}.md。范围中的「本文」指队列文档 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v6/prism-v6.md`。
2. 本批次属于队列 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v6/prism-v6.md`：建立时必须把 `queue: /Users/draco/Work/fluxionlab/prism/main/docs/prism-v6/prism-v6.md` 写入并列文档头部，汇合终止句写成启动 `Please execute /Users/draco/Work/fluxionlab/prism/main/docs/prism-v6/prism-v6.md`；队列接力使用 `/Users/draco/Work/fluxionlab/prism/main/prompt/skill/new-antigravity-session.md` 的版本，启动参数 `-w /Users/draco/Work/fluxionlab/prism/main`。
3. 全部扇出即完成，不要等待，不要自己执行 Task 1，也不要自己执行「分支」或「汇合」一节。
4. 扇出模板中按 parallel-supervisor 的自有框架条款示例写入自有框架条款（框架：`fluxionlab/delta`、`fluxionlab/layout`、`fluxionlab/locus`、`fluxionlab/headless`）。
```

## 队列

来源：面向重度生产力桌面应用在实战检验中暴露出的 `fluxionlab/prism` L3 响应式组合原语与跨语言宿主桥接缺口，在不引入任何业务专属概念、保持 11 包无环架构与三平台（`ubuntu-latest` C11 / `macos-latest` AppKit+Metal / `windows-latest` Win32+D3D11）零警告门禁 100% 向后兼容的前提下，系统补齐：非虚拟化流式 Keyed 动态子列表（`ViewCtx::for_each`）与多分支路由切换（`ViewCtx::mount_keyed`）、编辑器/IME 焦点自省与快捷键自动防护、卸载期确定性焦点回退、全组件运行时响应式主题热切换、只读可划词复制文本模式、`VirtualList` 底部吸附（`StickToBottom`）、`SplitPane` 尾窗格定宽与动态折叠、自适应内容测量 `Popover`/`Tooltip`、多窗口句柄自省与 `spawn_token` 类型安全上下文透传、非重入安全点（Safe Point）外部异步队列排空、`NativeSurfaceSlot` 预按键快捷键询问/正向聚焦/浮层悬停光标屏蔽、`BT.601`/`BT.709` 硬件视频色彩矩阵，以及面向外部嵌入式宿主的官方无头静态库与编译标志导出入口。

| id | 优先级 | 状态 | 类型 | 任务名 | 依赖 | 隔离 | 范围 |
|---|---|---|---|---|---|---|---|
| Q-01 | P0 | 未修复 | 编排 | prism-reactive-lists-focus-theme-and-widgets | 无 | worktree | 阅读本文 Q-01 正文 |
| Q-02 | P0 | 未修复 | 编排 | prism-multiwindow-context-external-drain-and-embedder-host | Q-01 | worktree | 阅读本文 Q-02 正文 |

---

### 各项共同约定

- **环境、只读边界与文档/RC 门禁铁律**：
  - 执行命令前确保 `export PATH="$HOME/.moon/bin:$PATH"`（需要 `node` 时自动纳入 `$HOME/.nvm/versions/node` 下最新 `bin`）。
  - `.deps/{delta,layout,locus,headless}` 为指向只读上游的依赖目录，**严禁**修改其内任何文件，**严禁**无包路径裸跑 `moon info` 或裸跑 `moon fmt`（统一使用 `bash scripts/update-mbti.sh`，格式化显式指定 `moon fmt ./src README.mbt.md`）。
  - **框架纯粹性红线**：`fluxionlab/prism` 是跨桌面应用的通用 L3 框架，所有新增 API 必须与 `fluxionlab/delta` Run-Once 哲学及姊妹 L3 `fluxionlab/basis` 保持正交对称，**绝对禁止**在源码、注释、测试或文档中出现任何特定下游业务名（如 `danwan`、`CEF` 等）。
  - **严格遵守 `scripts/check-docs.sh`、`scripts/check-rc-cleanup.sh` 与多脚本同步铁律**：
    1. `README.mbt.md`（须同步保持 `src/README.mbt.md` 逐字节一致）、`AGENTS.md`、`docs/agent-project-profile.md`、`docs/desktop-architecture-overview.md` 及 `src/`、`scripts/`、`platforms/`、`.github/` 中**绝对禁止出现任何机器私有用户主目录绝对路径**（如 `/Users/...`、`/home/...`、`C:\Users\...`）；
    2. 根包 `src/` 只暴露 `pub fn version() -> String`（`root_pub == 1`），业务构建器 API 一律放在 `@app`（`fluxionlab/prism/app`）；线协议的 `MAGIC`、`HEADER_SIZE`、`OFFSET`、`WIRE_` 常量只暴露在 `src/wire/`，**严禁**在 `src/app/` 中暴露或重导出（否则触发 `check-docs.sh` `app_leaks` 失败）；既有公开函数新增参数一律采用带默认值的可选参数以保持既有调用点 100% 向后兼容；
    3. 凡在 `src/` 新增持有闭包的结构体字段或容器，必须使用 `@delta.Scoped*`（显式绑定对应组件/会话 `OwnerScope`）或在 `OwnerScope::on_cleanup` 与 `AppSession::destroy_wire` 双路径显式清零（`= None` / `.clear()`），确保 `bash scripts/check-rc-cleanup.sh` 保持 `violations=0 unknown=0`；
    4. 新增任何 C 共享源文件或平台编译开关，必须同步更新 `scripts/build-macos-app.sh`、`scripts/build-windows-app.sh`、`scripts/test-native-hosts.sh`、`scripts/test-external-app.sh` 与 `scripts/verify-clean-clone.sh` 的全部对应列表；同时为防范 MoonBit `native-stub` C 编译不追踪 `#include` 头文件改动的工具链盲区（`2B-10`），在 `scripts/ci.sh`（及原生构建脚本）中按 `src/**/*.h` 与 `platforms/**/*.h` 内容哈希自动失效/清理陈旧 `native-stub` `.o` 缓存（或触摸 `src/spine_native/spine_stub.c`），杜绝头文件结构体变更后复用旧目标文件引发 ABI 错位。
  - 每个实现步与每个里程碑均须运行 `bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`bash scripts/check-rc-cleanup.sh`、`bash scripts/test-external-app.sh` 与 `bash scripts/verify-clean-clone.sh` 零警告全绿。
- **准入分类与价值判断（无人值守必填项，按性质拆分 `A + B` 类，零 C 类）**：
  - **准入分类**：
    - **A 类（具体响应式/控件交互行为、协议编解码、跨线程安全点排空、macOS AppKit/Metal 像素回读与三平台宿主测试）**：由 `native`/`js`/`wasm-gc` 三后端同构单测（含 $O(|\Delta|)$ 增量挂载/更新计数断言）、C11 协议往返测试、macOS 真实/离屏宿主交互与 GPU 像素回读测试、Windows 宿主编译与行为测试、200 轮零泄漏长稳压测及 GitHub Actions 三平台 CI 直接判定。
    - **B 类（全仓确定性结构不变量与导出集合完备性——复用既有 `scripts/` 门禁并输出非零分母计数）**：
      1. *公开文档、零私有路径、`root_pub == 1` 与 `app_leaks == 0`*：复用 `scripts/check-docs.sh`；
      2. *全仓 Perceus RC 闭包字段双路径对称清零*：复用 `scripts/check-rc-cleanup.sh`（`violations=0 unknown=0`）；
      3. *唯一根 `foreign_library` 归档 C-ABI 导出符号完备性*：复用 `scripts/audit-native-symbols.mjs`（`moonbit_init == 1` 且 `exported == N/N`）。
  - **信任基允许范围**：MoonBit `1.0` 编译器与标准库、`clang`/`cl.exe`/`nm`/`dumpbin.exe` 工具链、平台有文档的 OS API 语义，以及本仓三平台门禁脚本。
  - **残余容忍**：`0`（`unknown = 0`、Perceus RC 泄漏、重入违例、线协议越界、焦点悬空/误吞按键、符号漏导出或三平台 CI 失败容忍度均为 `0`）。
  - **全查/抽样策略**：确定性门禁与全量测试套件 100% 全查执行，禁止抽样跳过。
  - **付费验证上限**：`0 美元`。
  - **范围判定与降级分支**：`Q-01` 专注 10 个同构包内的响应式动态列表/多分支组合、焦点/IME/快捷键防护、全组件主题响应式绑定与桌面控件人体工学；`Q-02` 交付多窗口 `window_handle`/`spawn_token` 跨语言生命周期协议、只读编辑器双端原生宿主 IME/光标协同、非重入安全点外部异步排空、`NativeSurfaceSlot` 预按键/正向聚焦/悬停遮挡增强、`BT.601`/`BT.709` 视频色彩矩阵与无头嵌入式宿主库构建入口。需跨越只读上游 `.deps/{layout,locus}` 的 L2 富文本行内多样式 `TextSpan`、跨窗口同源视频共享 `MTLTexture` 与 `A11yRole` 13 种以外的细粒度角色扩展明确归属后续独立演进范围（本轮严格不触碰 `.deps/{delta,layout,locus,headless}`）；本队列核心不变量无降级分支。

---

### Q-01 正文

**目标**：在 `fluxionlab/prism` 同构层（`src/focus`、`src/editor`、`src/virtual`、`src/widgets`、`src/a11y`、`src/app`）补齐重度桌面应用所需的 Run-Once 响应式结构组合原语、编辑器/IME 焦点自省与快捷键自动防护、子树卸载期确定性焦点回退、全组件运行时主题热切换绑定及高频桌面控件人体工学能力：

1. **流式自适应容器内的 Keyed 动态子列表（`ViewCtx::for_each`）、多分支切换（`ViewCtx::mount_keyed` / `mount_when_some`）与 `VirtualTree::bind_roots`**：
   - 在 `src/app/` 基于 `@headless.KeyedReconciler`（绑定帧调度器或确定性结构刷新层）新增 `ViewCtx::for_each[T, K : Hash + Eq](self, @list.RxList[T], key_of~ : (T) -> K, render_item~ : (ViewCtx, @core.Atom[T], @core.Atom[Int32]) -> Unit, item_eq? : (T, T) -> Bool, on_error? : ((@headless.ReconcileError[K]) -> Unit)?) -> Unit`（并提供返回控制器句柄或统计查询的配套重载）：
     - **四棵树混排兄弟锚点契约（严禁插入破坏 Flexbox/Grid 的外层包装盒）**：由于 `@layout` 无 CSS `display: contents`，**严禁**在 `for_each`（或 `mount_keyed`/`mount_dynamic`）整个动态区外包一层中间 `LayoutNodeId`；每个列表项在父容器下直接挂载该项根槽位，同时在父容器上下文按声明顺序维护动态区域区段锚点（region span），利用 `insert_child_at` / 精确区间重排，确保同一父 `box` 内「静态前缀子节点 + `for_each` + `mount_keyed`/`mount_dynamic` + 静态后缀子节点」任意混排时，`LayoutEngine`、`SceneGraph` 与 `A11yTree` 子节点次序 100% 精确且绝不冲掉前后静态兄弟；在焦点树上，为 `ViewCtx` 增加 `parent_focus : @focus.FocusId` 层级上下文传播（`box` 与动态区段创建不可聚焦的结构分组 `FocusId`，列表每项对应子分组 `FocusId`），在 `ListPatch` 增删重排时对该动态区段分组执行 `FocusManager::reorder_children`，确保 `Tab` 焦点环 DFS 顺序与 `RxList` 及静态兄弟严格一致；
     - 单项插入、删除、原地更新或同 key 重排时，挂载/卸载回调次数严格正比于变更规模 $O(|\Delta|)$，**存续 key 的子 `OwnerScope`、内部 `MountedTextEditor` 焦点/光标/Undo 栈/IME 预编辑串及 `NativeSurfaceSlot` 100% 原地保留不重建**；
   - 新增 `ViewCtx::mount_keyed[K : Eq](self, () -> K, (ViewCtx, K) -> Unit) -> Unit` 与 `ViewCtx::mount_when_some[T : Eq](self, () -> T?, (ViewCtx, T) -> Unit) -> Unit`：同样遵守同一父 `box` 内静态/动态兄弟混排锚点顺序，仅当键值 `K`（或 `Some(v)`）发生不等变化时才对称 `dispose()` 旧分支子 `OwnerScope` 并挂载新分支，同一帧多次写入同一状态只挂载最终稳定分支；
   - 在 `src/virtual/` 与 `src/app/` 为 `VirtualTree` 新增响应式根绑定 `VirtualTree::bind_roots(self, () -> Array[TreeNodeInput[T, K]]) -> Unit`（及 `@app.virtual_tree` 可选 `bind_roots? : (() -> Array[TreeNodeInput[T, K]])?`），变化时保留既有 `expanded_keys` 同步更新投影。

2. **编辑器/IME 焦点自省、100% 向后兼容的窗口快捷键输入防护策略、批末确定性焦点回退与 `BoxBuilder::a11y` 默认 `FOCUS` 掩码**：
   - 在 `ViewCtx`（及 `AppSession` / `VirtualHost`）公开当前聚焦编辑器自省 API：`focused_text_editor(self) -> @editor.TextEditorView?`、`has_focused_text_editor(self) -> Bool`、`has_focused_editable_text_editor(self) -> Bool`（区分可编辑输入框与 `read_only` 文本节点）以及 `has_active_ime_composition(self) -> Bool`；
   - 在 `src/focus/`（注意：**严格遵守 `src/focus` 只依赖 `@delta, @locus`、绝不反向导入 `@editor` 的包边界**，通过由 `AppCore` 注入的无环状态查询回调谓词获取 `(has_focused_editable_editor, has_active_ime_composition)`）与 `ViewCtx::register_shortcut` 增加 100% 向后兼容的可选输入防护参数：`ignore_during_ime? : Bool = true` 与 `editor_filter? : @focus.EditorShortcutFilter = AllowAll`（并提供便捷包装 `ViewCtx::register_command_shortcut` 默认设为 `AllowPrimaryCommandOnly`）：
     - **`editor_filter` 默认值必须保持 `AllowAll`**，确保既有未传参调用点（如 Modal `ShortcutScope::Trap` 上的 `Escape` 以及 `editor_interaction_test.mbt` 中显式注册的 `Option+E` 测试）语义 100% 不变；
     - 当处于活跃 IME 组合态（`has_marked_text() == true`）且 `ignore_during_ime == true` 时，自动挂起窗口级快捷键（让 IME 优先处理 `Escape`/`Enter`/方向键）；
     - 当**可编辑** `TextEditorView`（`read_only == false`）持有焦点且快捷键显式选用 `AllowPrimaryCommandOnly` 时，仅放行纯平台主命令组合键——macOS 判定为 `mods.meta && !mods.ctrl`，Windows/Linux 判定为 `mods.ctrl && !mods.alt && !mods.meta`（**显式排除 Windows 国际键盘 `AltGr = ctrl && alt` 可打印字符组合**，与既有 `AltGr` `WM_CHAR` 测试严格对齐），自动阻断非主命令的 `Alt+Arrow`、`Backspace`、`Escape` 等按键抢夺文本编辑；同时在 macOS 平台上当可编辑编辑器收到 `Cmd+Y` 且 `!view.state().can_redo()` 时，`AppCore::handle_editor_key_event` 不消费该键（放行给应用层快捷键），有 Redo 历史时则由编辑器执行 Redo；
   - **批末/结构刷新末尾确定性焦点回退（解决同 batch 先聚焦后卸载与 `mount_keyed` 先卸后装悬空）**：在 `FocusNodeOptions` / `ViewCtx::register_focus_node` 增加可选 `fallback? : @focus.FocusId`；当 `@delta.batch` 或 `mount_dynamic`/`mount_keyed`/`for_each` 结构更新卸载了持有焦点的 `FocusId` 时，将 `FocusReason::NodeRemoved` 回退结算**推迟至当前结构刷新/batch 末尾**：若同批次新挂载分支或其它回调已显式建立存活有效的新焦点则直接保留；否则按「显式 `fallback` -> 同动态槽位新挂载子树内首个 `is_effectively_focusable` 后代 -> 最近存活且 `is_effectively_focusable` 的祖先节点」顺序确定性恢复焦点；
   - 修复 `BoxBuilder::a11y`：当调用方显式传入 `focus_node? : @focus.FocusId`（且该焦点节点有效可聚焦）但未显式传入 `action_mask` 时，默认合并 `@a11y.A11Y_ACTION_MASK_FOCUS`（显式传入 `action_mask` 时尊重显式值），消除无障碍树 `setAccessibilityFocused:` 因漏传掩码被静默拒绝的易错点。

3. **全组件运行时响应式主题热切换绑定与只读可划词复制文本模式（`EditorConfig.read_only`）**：
   - 补齐 `ButtonBuilder` 的完整响应式外观绑定：`bind_text_color(self, () -> @math.Color) -> Unit`、`bind_colors(self, normal~ : () -> @math.Color, hover~ : () -> @math.Color, pressed~ : () -> @math.Color, disabled? : () -> @math.Color) -> Unit`（切换亮暗主题信号时按钮背景、悬停/按下态与文字颜色在同一帧同步刷新，零子树重建）；
   - 完善 `@editor` 既有 `TextEditorView::set_style(self, EditorViewStyle) -> Unit`（修复仅颜色变化而字号/排版尺寸未变时也无条件置 `scroll_to_caret_pending = true` 导致多行阅读位置跳回光标处的瑕疵）并新增 `@app` `MountedTextEditor::bind_style(self, () -> EditorViewStyle) -> Unit`：**100% 保留当前文本、滚动位置、光标/选区、Undo/Redo 历史与进行中的 IME 组合态**；
   - 在 `@editor.EditorConfig` 新增可选字段 `read_only : Bool`（默认 `false`，`EditorConfig::new(..., read_only? : Bool = false)` 与 `EditorConfig::read_only(single_line? : Bool = false)`）：
     - `read_only == true` 时保留鼠标单击/拖拽/双击选词/三击选行、键盘方向键/`Home`/`End`/`PageUp`/`PageDown` 选区移动、`Primary+A` 全选、`Primary+C` 复制到剪贴板及内部滚轮滚动，默认隐藏插入符闪烁（仅渲染选区高亮），无障碍节点省略 `A11Y_ACTION_MASK_SET_VALUE`；
     - **关键按键冒泡与 `InteractionState` 契约**：`AppCore::handle_editor_key_event` 在 `read_only == true` 时**仅消费 `Primary+A`、`Primary+C` 与光标/选区导航键**，对 `Primary+X/V/Z/Shift+Z/Y`、`Backspace`、`Delete`、`Enter`、`Escape` 及普通字符**绝不调用 `consume()` / `stop_propagation()`**（原样放行给快捷键与外层容器），且 `InteractionState.has_focused_editor` 仅在聚焦**可编辑**（`!read_only`）编辑器时置 `1`（防止原生宿主在只读文本上唤起系统输入法候选框或启动光标闪烁定时器；原生宿主的只读 `Cmd/Ctrl+C/A` 协同在 `Q-02` 双端宿主测试中一并闭环）；
   - 为 `@widgets.{Popover, ContextMenu, Tooltip, SplitPane, ScrollView}` 补齐运行时主题颜色更新与响应式绑定方法（`set_theme_colors` / `bind_theme_colors`）。

4. **桌面高频控件人体工学（`VirtualList` `StickToBottom`、`SplitPane` 尾窗格定宽与动态折叠、自适应尺寸 `Popover`/`Tooltip`）**：
   - 在 `@virtual.VirtualListConfig` 与 `VirtualList` 新增 `anchor_policy : VirtualAnchorPolicy`（`PreserveTop` [默认，兼容既有 `preserve_anchor_at_top`]、`Top`、`StickToBottom(threshold_px~ : Double)`）及运行时 `set_anchor_policy`：启用 `StickToBottom` 时，若列表初始挂载或当前处于距底部 `<= threshold_px` 的贴底态，尾部追加新行或 `render_frame_wire` 多趟不等高行高实测收敛完成时，**在同一帧内自动将 `scroll_y` 精确对齐至最新 `max_scroll_y`**（零视觉跳帧）；当用户主动上滚超过 `threshold_px` 阅读历史消息时自动解除贴底并保持历史阅读锚点不跳动，滚回底部阈值内自动恢复贴底；
   - 在 `@widgets.SplitPaneConfig` 与 `SplitPane` 新增 `sized_pane : SplitSizedPane`（`First` [默认] | `Second`，设为 `Second` 时窗口缩放保持右侧/底部尾窗格尺寸恒定、主内容区 `pane_a` 自适应伸缩）以及受控尾窗格显隐 `set_second_visible(Bool)` / `bind_second_visible(() -> Bool)`（隐藏时分割条占宽归 `0` 且 `pane_a` 占满全宽，重新展开时恢复原保存的窗格宽度）；同时在 `@app.scroll_view` 与 `@app.split_pane` 门面函数直接暴露可选 `viewport_size? : () -> (Double, Double)` 与 `container_size? : () -> (Double, Double)` 响应式尺寸参数；
   - 在 `@widgets.{PopoverConfig, Popover, TooltipConfig, Tooltip}` 支持内容自适应测量定位（如 `auto_size? : Bool = false` 配合可选 `max_width` / `max_height`）：开启 `auto_size` 时，先对挂载的浮层内容盒执行 `LayoutEngine` 测量求得真实内容宽高，再在同一帧调用 `@headless.compute_overlay_layout` 完成视口碰撞翻转与安全边距钳制。

**边界**：本任务聚焦同构核心包与 `VirtualHost` / `MultiWindowVirtualHost` 验证，不改动 `spine_native` C 导出符号表与原生平台宿主 ABI（跨语言多窗口 `spawn_token`、外部安全点排空与 macOS 原生桥增强留给 `Q-02`）。
**验收约束**：`bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`bash scripts/check-rc-cleanup.sh`、`bash scripts/test-external-app.sh` 与 `bash scripts/verify-clean-clone.sh` 全部零警告通过，且 PR 在 GitHub Actions `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台全绿合入 `main`。
**价值判断**：遵循「各项共同约定」。

---

### Q-02 正文

**目标**：在 `Q-01` 基础上，打通 `fluxionlab/prism` 多窗口句柄自省与 `spawn_token` 上下文透传协议、非重入安全点（Safe Point）外部异步队列排空机制、`NativeSurfaceSlot` 外部重量级子视图预按键快捷键询问/正向聚焦/浮层悬停光标屏蔽、`BT.601`/`BT.709` 硬件视频色彩矩阵切换，以及面向外部嵌入式宿主的官方无头宿主静态库与编译参数导出工具链：

1. **多窗口句柄自省（`ViewCtx::window_handle` / `spawn_token`）、Run-Once 挂载前预分配时序与带令牌开窗/置顶协议**：
   - **挂载前预分配生命周期不变量（关键）**：重构 `DesktopRuntime::create_window`、`MultiWindowVirtualHost` 及 `spine_native` C-ABI 窗口创建入口，**必须在执行 Run-Once `root(ctx)` 之前完成窗口槽位 `(window_id, host_generation)` 预分配并将真实非零 `@wire.WindowHandle` 与 `spawn_token : UInt64` 注入 `AppSession`**，确保 `root(ctx)` 首行即可读取有效的 `ctx.window_handle()` 与 `ctx.spawn_token()`（单窗口 `VirtualHost` 返回默认有效句柄与 `0UL` 令牌）；
   - 扩展 `ViewCtx::request_open_window` 与 `WindowLifecycleRequest::OpenWindow` 支持可选 `spawn_token? : UInt64 = 0UL`，并新增 `ViewCtx::request_raise_window(self, @wire.WindowHandle) -> Bool`（`WindowLifecycleRequest::RaiseWindow`）；
   - 在 `src/spine_native/spine_abi.h`、`platforms/shared/prism_spine_bridge.{h,c}`、`platforms/macos/prism_macos_{host,app}.{h,m}`（含 `prism_macos_host_config_t.spawn_token` 与保留旧钩子兼容的 `prism_macos_app_set_open_window_with_token_hook`）以及 **`platforms/windows/prism_windows_host.cpp` + `test_windows_host.cpp`**（同步适配全部新增 `WindowLifecycleRequest` 分支、Win32 `BringWindowToTop`/`SetForegroundWindow` 置顶与只读编辑器 `Cmd/Ctrl+A/C` 协同）中按 `abi_version` + `struct_size` 向后兼容规则扩展 `prism_window_lifecycle_vtable_t`，彻底消除下游应用通过进程全局可变 FIFO 队列偷渡新窗口上下文或劫持 `flags` 置顶窗口的绕弯模式；同时在 macOS `prism_macos_host.m` 同步核验 `read_only` 文本节点聚焦时不激活 `NSTextInputContext` 候选框、不启动 530ms 光标闪烁、不劫持 `Cmd+X/V/Z/Shift+Z`（且 macOS `Cmd+Y` 仅在可编辑编辑器 `can_redo()` 为真时走编辑重做，否则放行应用菜单/快捷键），同时支持只读选区的 `Cmd+A` / `Cmd+C`。

2. **统一 Spine 调用深度忙态守卫、单轮有界快照排空与析构线程安全的外部异步调度（`prism_macos_app_schedule_external_drain`）**：
   - 在 `platforms/shared/prism_spine_bridge.{h,c}` 围绕全部 C -> MoonBit 导出入口维护主线程调用深度计数 `in_spine_call_depth`，公开 `prism_bridge_is_in_dispatch(void)`，并在 `platforms/macos/prism_macos_{host,app}.{h,m}` 公开完备忙态谓词 `prism_macos_host_is_busy(host)` 与 `prism_macos_app_is_busy(app)`（同时覆盖 C -> MoonBit 正向执行栈、MoonBit -> C vtable `in_host_callback`、`in_lifecycle_drain` 与 `in_window_close_delegate` 四个维度）；
   - 在 `prism_macos_app.{h,m}` 新增**跨线程安全且防析构 UAF** 的外部异步排空调度原语 `int32_t prism_macos_app_schedule_external_drain(prism_macos_app_t *app, prism_macos_app_tick_fn fn, void *user_data)`，并修正 `app_wake_source_perform` 的执行顺序：
     - **析构排空防 UAF**：底层通过全局互斥锁保护的活跃 `app` 存活表与 `in_flight` 计数条件变量（对齐 `prism_register_wake` / `unregister_wake` 安全模型）校验 `app` 存活后再入队并 `CFRetain` `wake_source` 触发 `CFRunLoopSourceSignal`；`prism_macos_app_destroy` 先在锁内注销存活态、等待 `in_flight == 0` 并清空未执行队列后再释放 RunLoop 源与 `free(app)`，确保后台工作线程并发调用零悬垂指针风险；
     - **单轮快照有界排空**：主循环在每次唤醒准备渲染脏窗口**之前**，先在 `prism_macos_app_is_busy(app) == 0` 的安全点执行 `pre_tick_fn` 并**原子摘取当前已排队的 `external_drain` 快照批次有界执行**（回调执行期间再次调用 `schedule_external_drain` 新入队的项留待下一轮 RunLoop 唤醒并保持 source 置位，杜绝单轮自重入死循环），随后在**同一次唤醒周期内**直接渲染由排空事件标脏的窗口，彻底消除双周期空转与下游手工 60ms 退避轮询。

3. **`NativeSurfaceSlot` 重量级原生子视图正向聚焦、非重入去重预按键快捷键询问 C-ABI 与 Layer-2 浮层悬停光标屏蔽**：
   - **正向聚焦原生槽位（彻底清空内部焦点防拉回震荡）**：在 `ViewCtx` 新增 `request_focus_native_slot(self, Int32) -> Bool`（同步在 Windows 宿主做无操作/子窗口兼容匹配）：当指定 `slot_id` 处于有效可见且已挂载外部 `NSView` 时，MoonBit 侧调用 `FocusManager::clear_focus()` **清除全部内部焦点节点**（确保 `has_focused_editor == 0` 且 `focused_key_utf16_len == 0`，防止下一帧 `macos_apply_interaction_state_focus_pullback` 把焦点抢回 `PrismHostView`），宿主在帧后非重入安全点将 `NSWindow.firstResponder` 交还该 `externalView`；
   - **嵌入式子视图预按键快捷键询问 C-ABI（防双重派发 + 延迟副作用防栈内重入）**：在 `platforms/macos/prism_macos_host.{h,m}` 新增 `int32_t prism_macos_host_try_handle_key_equivalent(prism_macos_host_t *host, NSEvent *event)`：
     1. 入口首先检查并消费 `key_equiv_dedup` 去重记录——若该 `NSEvent` 刚刚已被 `[PrismHostWindow/PrismHostView performKeyEquivalent:]` 询问过且未消费，则立即返回 `0` 绝不二次送入 MoonBit `FocusManager`；若宿主当前 `prism_macos_host_is_busy(host) != 0` 亦安全返回 `0`；
     2. 对尚未询问过的 `NSEventTypeKeyDown`（如 `ExternalView` 持有 `firstResponder` 时的 `Ctrl+Tab`、`F1..F12`、`Alt+Arrow`、`Escape` 及未被窗口菜单消费的快捷键），经 `Prism` `UCKeyTranslate` 键位归一化调用 `dispatch_event_only_wire` 判定 `last_key_handled`：**若被 `Prism` 消费，仅标记窗口脏并触发主循环异步唤醒（将 `[window makeFirstResponder:host->view]` 焦点拉回、原生槽显隐/几何同步、生命周期关窗排空与 Metal 渲染全部推迟至调用方退栈后的下一个非重入安全点执行），当场同步返回 `1` 阻止子视图吞键**；未消费则返回 `0`；
   - **Layer-2 `PrismOverlayHostView` 悬停与光标遮挡**：在 `PrismOverlayHostView` 维护 `NSTrackingMouseMoved | NSTrackingCursorUpdate | NSTrackingActiveInKeyWindow | NSTrackingInVisibleRect` 追踪区——当指针位于 `prism_window_hit_test_overlay == 1` 的活跃浮层/遮罩上方时，拦截 `mouseMoved:` / `cursorUpdate:` 并强制应用 `Prism` 当前浮层光标，防止底层 `ExternalView` 的 `NSTrackingArea` 穿透浮层将鼠标光标篡改为 `IBeam` 或手型。

4. **硬件视频槽 `BT.601` / `BT.709` 色彩矩阵支持、官方嵌入式/无头宿主静态库构建入口与权威文档同步**：
   - 在 `platforms/macos/prism_macos_video.{h,m}` 新增 `prism_macos_video_color_matrix_t`（`PRISM_MACOS_VIDEO_COLOR_MATRIX_BT709 = 0` [默认，100% 兼容既有行为]、`PRISM_MACOS_VIDEO_COLOR_MATRIX_BT601 = 1`），提供 `prism_macos_host_set_video_color_matrix(host, slot_id, matrix)` / `get_video_color_matrix` 及 `prism_macos_host_submit_video_nv12_with_matrix(...)`，将矩阵系数传入 Metal 片段着色器 `prism_video_nv12_fs`（并写入 `CVBufferSetAttachment` 供 IOSurface 回退层一致识别），通过 GPU 像素回读单测验证 `BT.601` 有限范围与全范围 NV12 纯色/彩条零色偏；
   - 新增官方嵌入构建辅助脚本 `scripts/build-macos-host-lib.sh`（支持 `--out-lib <libprism_macos_host.a>` 内容寻址缓存构建，以及 `--print-cflags`、`--print-ldflags` 单一真源输出 `Prism` 所需的全部头文件路径与 macOS `-framework` 链接标志），同时为 `scripts/build-macos-app.sh` 增补可选 `--extra-cxxflags <flags>`（仅作用于 `.mm`/`.cc`/`.cpp` 编译单元，允许外部宿主使用 `-std=c++20 -fno-exceptions -fno-rtti` 而不污染 `.c`/`.m` 的 C11 编译）；在 `scripts/test-external-app.sh` 中增加外部无头 CLI 测试程序直接调用 `build-macos-host-lib.sh` 编译运行的端到端契约测试；
   - 同步更新 `README.mbt.md`（及 `src/README.mbt.md`）、`docs/agent-project-profile.md` 与 `docs/desktop-architecture-overview.md`（若 `src/spine_native` `#export_name` C-ABI 导出符号总数自 `48` 有新增，必须同步更新上述两份架构文档中的精确符号计数并确保 `scripts/check-docs.sh` 全绿）。

**边界**：严格保持 `platforms/shared/` 与 `src/spine_native/` 零 `<windows.h>` 纯 C11 可移植性，保持 `platforms/windows/` 与 Linux C11 门禁全绿。
**验收约束**：`bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`bash scripts/check-rc-cleanup.sh`、`bash scripts/test-external-app.sh` 与 `bash scripts/verify-clean-clone.sh` 全部零警告通过，且 PR 在 GitHub Actions `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台全绿合入 `main`。
**价值判断**：遵循「各项共同约定」。
