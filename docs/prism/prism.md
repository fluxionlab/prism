# 任务

status: 进行中

会话后端：Antigravity（独立顶层会话；编排任务内部子角色使用 Antigravity 原生 `invoke_subagent` 隔离执行）
会话启动：`/Users/draco/Work/fluxionlab/prism/main/prompt/skill/new-antigravity-session.md`（派发多行模板时必须经 `--stdin <<'PROMPT_EOF'` 传入 `bash /Users/draco/Work/fluxionlab/prism/main/prompt/skill/new_antigravity_session.sh -w <执行目录> --model gemini-4-neon-high --stdin <<'PROMPT_EOF'`，严禁将含反引号的多行模板置于双引号参数内）
会话启动参数：`-w /Users/draco/Work/fluxionlab/prism/main --model gemini-4-neon-high`
主仓库根：`/Users/draco/Work/fluxionlab/prism/main`（检出主分支 `main`，远端 `origin`）
hub：`/Users/draco/Work/fluxionlab/prism`（隔离 worktree 建在 `<hub>/<任务名>`）
并发上限：2（同时处于`修复中`的行数上限）
模型放置（编排项）：主 agent Gemini 4 Neon / High；独立评审 Gemini 4 Neon / High；工作者 Gemini 4 Neon / High；验收者 Gemini 4 Neon / High

你的任务是：作为**队列调度者**检查一次本文「队列」表，严格按下方「分支」完成状态更新与新 session 派发；处理完立即结束，不向用户提问，不等待下游任务完成。

职责红线：你只做按第 0 步拉取与同步本文改动、按「建立 worktree」与「收尾 worktree」执行 git 命令、按模板启动新 session。**严禁**自己调用任务生成 skill、自己当主 agent、自己建立并行监督或执行汇合、自己执行 Task 1、自己修复业务代码、修改来源文档或改写队列项的范围与正文。

## 分支

0. 在主仓库根执行 `git pull --ff-only`，然后读本文开头 `status` 与「队列」表。本文的每次改动在标记后立即同步。下文的「同步」指：在主仓库根提交本文的改动并 `git push origin main`；推送被拒绝时 `git pull --ff-only`，从第 0 步重新执行一次。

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

4. 如果完成第 2、3 步后，表中已经没有 `未修复` 也没有 `修复中` 的行：将本文开头 `status` 改为 `已完成`，同步。

5. 结束前报告：本轮改动的行、启动的 session、因依赖未满足（含依赖 `已终止`）或收尾不成立而未处理的行。本轮没有任何改动时只报告一句。

## 建立 worktree

在主仓库根执行；`git status --porcelain` 非空时先 `git add -A && git commit -m "queue: 派发前提交" && git push origin main`。

```bash
git worktree add -b ${任务名} /Users/draco/Work/fluxionlab/prism/${任务名} main
bash /Users/draco/Work/fluxionlab/prism/${任务名}/scripts/ensure-deps.sh /Users/draco/Work/fluxionlab/prism/${任务名}
```

## 收尾 worktree

在主仓库根执行。成立条件：`git fetch origin && git merge-base --is-ancestor ${任务名} origin/main` 退出 0（任务的分支已合入 `main`）。成立时（远端分支已不存在时跳过最后一条）：

```bash
git worktree remove /Users/draco/Work/fluxionlab/prism/${任务名}
git branch -d ${任务名}
git push origin --delete ${任务名}
```

不成立时不执行任何删除，该行保持 `修复中`。

## 编排派发模板

```
生成主从编排任务并执行：
使用全局 skill orchestrated-task（阅读 `/Users/draco/.agents/skills/orchestrated-task/SKILL.md`）生成任务文件，然后在本 session 里作为主 agent 执行它。需求：${范围}（含队列文档中的「各项共同约定」），以其中描述的事项为任务需求。

注意：
1. 一定使用 ${任务名} 作为任务 slug（任务文件 docs/${任务名}/${任务名}-task.md）。范围中的「本文」指队列文档 `/Users/draco/Work/fluxionlab/prism/main/docs/prism/prism.md`（请从该绝对路径或当次检出的 `docs/prism/prism.md` 读取「各项共同约定」及对应的 Q-xx 正文）。
2. 模型放置：主 agent Gemini 4 Neon / High；独立评审 Gemini 4 Neon / High；工作者 Gemini 4 Neon / High；验收者 Gemini 4 Neon / High。在 Antigravity 内派发子角色时使用 `invoke_subagent`（`TypeName: "self"`, `Model: "inherit"`，继承当前主会话 Gemini 4 Neon High 模型；brief 中写明本任务执行目录 `${执行目录}` 以便子角色每次 `run_command` 先 `cd "${执行目录}"`），并用 `send_message` 实现同一步续用与双工问答。
3. 本任务属于队列 `/Users/draco/Work/fluxionlab/prism/main/docs/prism/prism.md`。生成任务文件时，在「任务」一节的「任务特定说明」里写入下面这段接力条款（原文），并在 retro.md 的运行标题之后重复一次：「本任务属于队列 `/Users/draco/Work/fluxionlab/prism/main/docs/prism/prism.md`。主 agent 在任何终止出口（状态头 status 为 已完成、停止尝试、不可实现 或 协议失败）写入终态总结并向用户报告之后、启动接力会话之前，必须先把 `docs/${任务名}/` 的终态记录提交落盘（执行 `git add -A docs/${任务名} && (git diff --cached --quiet || git commit -m "docs(${任务名}): record terminal status")` 并确认 `git status --porcelain` 为空；若本任务直接在 `main` 分支执行，紧接着执行 `git pull --rebase origin main && git push origin main` 将该纯文档终态记录推送至远端，无需为此纯文档提交重跑 CI；若本任务在隔离 worktree 执行，仅当终态 status 为 `已完成` 时按第 6 条将终态记录合入并推送 `main`，当终态 status 为 `停止尝试`、`不可实现` 或 `协议失败` 时只执行 `git push -u origin ${任务名}` 保留分支与 worktree 现场，严禁将未验收通过的分支推送至 `main`）。完成上述终态记录同步后，使用 `/Users/draco/Work/fluxionlab/prism/main/prompt/skill/new-antigravity-session.md` 中的方法启动一个新的 chat（执行 `bash /Users/draco/Work/fluxionlab/prism/main/prompt/skill/new_antigravity_session.sh -w /Users/draco/Work/fluxionlab/prism/main --model gemini-4-neon-high 'Please execute /Users/draco/Work/fluxionlab/prism/main/docs/prism/prism.md'`），只要启动并确认输出 conversationId 就可以结束，不要自己执行队列文档。主会话中断后恢复的主 agent 到终态时同样执行本条。」
4. 生成后不要停下等待用户：立即按任务文件「主 agent」段的「首次进入」开始立项，并全程作为主 agent 运行到终态，终态后按第 3 条接力。若 docs/${任务名}/${任务名}-task.md 已经存在（上一个主会话中断），不要重新生成，按「主会话中断后的恢复」继续。
5. 生成阶段无法完成（准入分类或价值判断写不出、前置资源不满足等需要用户决定的情况）时不要向用户提问：把原因写进 docs/${任务名}/retro.md（目录不存在则创建；不要写任务文件和方案文档），到主仓库根的队列文档 `/Users/draco/Work/fluxionlab/prism/main/docs/prism/prism.md`「队列」表中把任务名为 ${任务名} 的一行状态改为`已终止`并按队列文档第 0 步同步改动，然后用第 3 条的方法启动 `Please execute /Users/draco/Work/fluxionlab/prism/main/docs/prism/prism.md`，启动即结束。重新派发时沿用同一 slug 与目录（只留下 retro.md、没有任务文件的目录不算已有任务），不改用 -v2 等新 slug。
6. 本任务在隔离 worktree `${执行目录}`（分支 `${任务名}`，从 `main` 切出）上执行，不直接改动 `main`：检查点提交推送到 `origin ${任务名}`（若本任务修改了 `platforms/` 或原生构建脚本，建议在首个里程碑推送后即开启草稿 PR `gh pr create --draft --base main --head ${任务名} --fill` 或触发 `gh workflow run ci.yml --ref ${任务名}`，以便尽早获得 `windows-latest` 与 `ubuntu-latest` 实测反馈）。生成任务文件时把本条写进「任务特定说明」，并把「合入 main」作为最后一个里程碑的完成条件：工作者把最新 `origin/main` 合并进分支（`git fetch origin && git merge --no-edit origin/main`，不用 rebase；冲突按仓库规则解决，共享的台账与清单取并集），`bash scripts/ci.sh` 通过后先 `git push -u origin ${任务名}`，再创建或转正 PR（未建 PR 时执行 `gh pr create --base main --head ${任务名} --fill`，若已是草稿 PR 则执行 `gh pr ready ${任务名}`），轮询确认检查已注册（`until [ "$(gh pr checks ${任务名} --json name --jq 'length' 2>/dev/null || echo 0)" -gt 0 ]; do sleep 3; done`；严禁直接 `until gh pr checks ${任务名}`，因 pending 返回退出码 8、失败返回 1 会死循环）后执行 `gh pr checks ${任务名} --watch`（或按当前提交 SHA 轮询 `gh run list --branch ${任务名} --commit "$(git rev-parse HEAD)" --limit 1 --json databaseId --jq '.[0].databaseId // empty'` 后执行 `gh run watch "$RUN_ID" --exit-status`，确认 `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台矩阵全部通过），全绿后执行 `gh pr merge ${任务名} --merge`（不要传 `--delete-branch` 以免 worktree 内切回 `main` 报错）；验收者在 `origin/main` 的干净克隆上核验该里程碑及三平台 CI 运行记录。终态之后、接力之前，主 agent 先执行 `git add -A docs/${任务名} && (git diff --cached --quiet || git commit -m "docs(${任务名}): record terminal status")` 并确认工作区 `git status --porcelain` 为空（确保后续调度者 `git worktree remove` 不会因未提交文件失败）；仅当终态 status 为 `已完成`（即最后一个里程碑已通过 PR+CI 合入 `main`）时，再把该终态记录提交合入 `main`：`git fetch origin && git merge --no-edit origin/main && git push origin HEAD:main`（若因并发推送被拒绝则重做 `git fetch origin && git merge --no-edit origin/main && git push origin HEAD:main`；此时分支领先 `main` 的只有 `docs/${任务名}/` 的记录提交，不重跑合入前检查）；若终态为 `停止尝试`、`不可实现` 或 `协议失败`，只执行 `git push -u origin ${任务名}` 保留分支与 worktree 现场，严禁推送 `main`。`.deps/delta`、`.deps/layout`、`.deps/locus` 为指向同级只读上游工作区的符号链接，严禁修改其内任何文件，亦严禁不带包路径裸跑 `moon info`（统一使用 `bash scripts/update-mbti.sh`）；所有构建与测试临时目录均位于本 worktree `_build/` 内且无固定端口占用，支持多 worktree 并行运行 `bash scripts/ci.sh`。队列文档本身只在主仓库根改动，不在本 worktree 改动。
```

## 循环派发模板

```
生成循环任务：
${范围}，深度求证其中指出的所有问题，如果问题存在就进行修复。

注意：
1. 一定使用 ${任务名} 作为任务名.
2. 启动新 session 的部分使用 `/Users/draco/Work/fluxionlab/prism/main/prompt/skill/new-antigravity-session.md` 的版本（参数 `-w <目录> --model gemini-4-neon-high`）.
3. 如果正常生成任务，完成后应该直接启动新 session 执行 Task 1.
4. 本循环任务属于队列 `/Users/draco/Work/fluxionlab/prism/main/docs/prism/prism.md`。生成任务文件时必须把该路径写入任务文件头部 `queue:` 字段，并把所有终止出口写成启动 `Please execute /Users/draco/Work/fluxionlab/prism/main/docs/prism/prism.md`（不要写成「终止，不启动新的 chat」）。
```

## 并列派发模板

```
建立并行监督（队列内嵌模式）：
使用全局 skill parallel-supervisor 的队列内嵌模式建立并行监督。${范围}，按该正文小节中的子项表建立，不要重新拆分、不要合并子项，也不要重新判定改动面。

注意：
1. 一定使用 ${任务名} 作为监督名，并列文档为 prompt/${任务名}.md。范围中的「本文」指队列文档 `/Users/draco/Work/fluxionlab/prism/main/docs/prism/prism.md`。
2. 本批次属于队列 `/Users/draco/Work/fluxionlab/prism/main/docs/prism/prism.md`：建立时必须把 `queue: /Users/draco/Work/fluxionlab/prism/main/docs/prism/prism.md` 写入并列文档头部，汇合终止句写成启动 `Please execute /Users/draco/Work/fluxionlab/prism/main/docs/prism/prism.md`；队列接力使用 `/Users/draco/Work/fluxionlab/prism/main/prompt/skill/new-antigravity-session.md`，启动参数 `-w /Users/draco/Work/fluxionlab/prism/main --model gemini-4-neon-high`。
3. 全部扇出即完成，不要等待，不要自己执行 Task 1，也不要自己执行「分支」或「汇合」一节。
```

## 队列

来源：依据仓库权威画像 [`docs/agent-project-profile.md`](../agent-project-profile.md)、桌面架构指南 [`docs/desktop-architecture-overview.md`](../desktop-architecture-overview.md)、[`AGENTS.md`](../../AGENTS.md) 以及只读上游 `@delta`、`@layout`、`@locus` 的 `.mbti` 契约，在 MoonBit 1.0 下完整构建 FluxionLab L3 桌面框架 `fluxionlab/prism`（macOS + Windows：统一保留模式 2D GPU 场景图控件内胆 + 原生窗口/高刷持久背板/CoreText 与 DirectWrite 塑形/NSTextInputClient 与 Windows IME 输入法/焦点环与快捷键/分栏与十万行虚拟化列表表格/原生菜单拖放与双端无障碍树外壳）。

| id | 优先级 | 状态 | 类型 | 任务名 | 依赖 | 隔离 | 范围 |
|---|---|---|---|---|---|---|---|
| Q-01 | P0 | 已修复 | 编排 | desktop-window-spine | 无 | main | 阅读本文 Q-01 正文 |
| Q-02 | P0 | 已修复 | 编排 | window-dpi-and-recovery | Q-01 | worktree | 阅读本文 Q-02 正文 |
| Q-03 | P0 | 已修复 | 编排 | focus-and-text-editor | Q-02 | worktree | 阅读本文 Q-03 正文 |
| Q-04 | P1 | 已修复 | 编排 | split-and-virtual-table | Q-02 | worktree | 阅读本文 Q-04 正文 |
| Q-05 | P1 | 已修复 | 编排 | native-ime-and-workspace-host | Q-03, Q-04 | worktree | 阅读本文 Q-05 正文 |
| Q-06 | P1 | 未修复 | 编排 | native-accessibility | Q-05 | worktree | 阅读本文 Q-06 正文 |
| Q-07 | P2 | 未修复 | 编排 | native-menus-and-dnd | Q-06 | worktree | 阅读本文 Q-07 正文 |
| Q-08 | P2 | 未修复 | 编排 | app-facade-and-acceptance | Q-07 | main | 阅读本文 Q-08 正文 |

### 各项共同约定

每项立项时将本节与本项正文一并纳入任务需求。先读 [`AGENTS.md`](../../AGENTS.md)、[`docs/agent-project-profile.md`](../agent-project-profile.md) 与 [`docs/desktop-architecture-overview.md`](../desktop-architecture-overview.md)，再核对 `.deps/{delta,layout,locus}/src/**/pkg.generated.mbti` 与 `.deps/layout/docs/l2-architecture-and-seam-contract.md`。从最小桌面窗口主干到多窗口 DPI/拒帧恢复、焦点与自绘 IME 编辑器、十万行虚拟化工作台及双端外壳，全程沿用同一套可替换业务根入口、增量帧管线与真实原生宿主门禁。

#### 基线与环境事实

- **上游与工具链**：
  - `.github/workflows/ci.yml` 固定验证上游 `origin/main` 合并提交：`fluxionlab/delta`（`fdbb1a366ce3d6f0c14a609d1eaed7fb3daeab03`）、`fluxionlab/layout`（`aa7a0a9256890d2c204b3a7a5b3a4c9bd69b9bea`）、`fluxionlab/locus`（`116f929ff7db6be05f254072a23500578aa8f9cd`）——本机同级只读上游工作区（`77b41bb`、`c36d709`、`bb7d918`）为对应 PR 合入前的完全等价 Git 文件树；`fluxionlab/headless` 尚未实现，严禁引入包依赖。
  - 本机环境为 `macOS arm64`：MoonBit `moonc v1.0.0-rc2+ca74ebe6d`（`$HOME/.moon/bin`）、Node `v26.13.0`、Apple Clang 21、Xcode AppKit/CoreText/Metal/CoreGraphics SDK、`cmake`、`ninja`、`gh`（已登录 GitHub SSH）均已就绪；`prompt/skill/cycle.mjs` 与 `prompt/skill/new_antigravity_session.sh` 已在仓库内就绪。
  - 本机无本地 Windows 运行时，**真实 Windows 编译与无头宿主实测由 GitHub Actions `windows-latest`（`PRISM_WINDOWS=required`）提供**；同时 GitHub Actions `macos-latest`（`PRISM_MACOS=required`）与 `ubuntu-latest`（`PRISM_C11=required`）提供跨平台原生对照。
- **工作区纪律与统一门禁**：
  - 执行任何 shell 命令前确保 `export PATH="$HOME/.moon/bin:/Users/draco/.nvm/versions/node/v26.13.0/bin:$PATH"`。
  - `.deps/delta`、`.deps/layout`、`.deps/locus` 严格只读，严禁修改仓库外任何文件；干净克隆独立复验时在 `_build/` 下新建临时目录克隆当前检查点，显式执行 `DELTA_DIR=/Users/draco/Work/fluxionlab/delta LAYOUT_DIR=/Users/draco/Work/fluxionlab/layout/main LOCUS_DIR=/Users/draco/Work/fluxionlab/locus/main bash scripts/ensure-deps.sh`。
  - **单向无环包依赖铁律**：根包 `src/` 保持极简同构门面；底层协议与公共基础值类型放在叶子子包（如 `src/wire/`）；领域能力子包 `src/focus/`、`src/editor/`（`Q-03`）、`src/virtual/`、`src/widgets/`（`Q-04`）、`src/a11y/`（`Q-06`）、`src/shell/`（`Q-07`）的 `moon.pkg`（含测试依赖）**严禁反向导入上层应用组装包 `fluxionlab/prism/app` 或任何 `src/*_native`**，只能向下依赖 `@delta`、`@layout`、`@locus` 及底层叶子类型包，从而保证 `src/app/` 在 `Q-05`–`Q-08` 单向无环聚合全部子系统。
  - 代码改动后必须运行 `bash scripts/update-mbti.sh` 更新并核对本仓 `pkg.generated.mbti` 纳入 Git，严禁手改 `.mbti` 或无路径裸跑 `moon info`。
  - **每个工作步检查点与每个里程碑验收均须运行 `bash scripts/ci.sh` 零警告全绿**。根包 `src/`、所有同构子包与 `README.mbt.md` 必须在 `native`、`js`、`wasm-gc` 三后端全部通过类型检查与测试；只有 `src/ffi` 或 `src/*_native` 可声明 `supported_targets = "native"` 与 `pkgtype(kind: "foreign_library")` 并仅绑定可移植 ISO C11 函数表桩；平台 SDK 头文件与实现一律放在 `platforms/{shared,macos,windows}/`。
  - 自 `Q-01` 首次落地原生产物起，必须同步提供并维护非空的 `scripts/test-native-hosts.sh`（由 `scripts/check-native-hosts.sh` 自动调用）：
    - 在 macOS 与 Linux（`PRISM_C11=required`）用 `-std=c11 -Wall -Wextra -Werror` 编译、链接真实 `moon build --target native` 归档并运行 C11 ABI 往返测试；
    - 在本机 macOS 与 `macos-latest`（`PRISM_MACOS=required`）编译并运行无头/离屏 AppKit + CoreText + 离屏 `MTLTexture`（无外接显示器或无 GPU 虚拟化环境自动回退 `CGBitmapContext` 持久位图背板，不阻塞于 `CAMetalLayer.nextDrawable`）真实宿主测试；
    - 在 `windows-latest`（`PRISM_WINDOWS=required`，已通过 `ilammy/msvc-dev-cmd@v1` 预置 MSVC 编译环境）用 MSVC ABI（`cl.exe` / `clang-cl` / CMake，严禁混用 MinGW `gcc` 链接 MoonBit 产出的 COFF `<pkg>.lib`）编译并运行无头/离屏 Win32 + DirectWrite + Direct2D/D3D（自动支持硬件适配器与 `D3D_DRIVER_TYPE_WARP` 回退）真实宿主测试；在本机 macOS 上至少对 `platforms/windows/` 执行共享协议检查与静态头文件/语法边界检查。
  - **`隔离`=`main` 的任务（`Q-01`、`Q-08`）非交互跨平台 CI 闭环要求**：完成本地 `bash scripts/ci.sh` 并 `git push origin main` 后，必须按当前 `HEAD_SHA=$(git rev-parse HEAD)` 轮询获取匹配的运行 ID（`RUN_ID=$(gh run list --branch main --commit "$HEAD_SHA" --limit 1 --json databaseId --jq '.[0].databaseId')`，未注册时每 3 秒重试），再显式传入 `gh run watch "$RUN_ID" --exit-status`（切勿不带 `<run-id>` 裸跑 `gh run watch` 以免非 TTY 交互报错），确认远端 `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台作业全部绿色通过；若任一平台报错，通过 `gh run view "$RUN_ID" --log-failed` 排障修复直至三平台全绿后方可判定里程碑完成。

#### 准入分类与价值判断通用口径（无人值守生成必填项）

- **准入分类**：全部为 **A 类**（所有功能闭环、分层增量复杂度、局部脏矩形像素对照、C-FFI 引用计数平衡、双端原生宿主行为及生命周期清零均由确定性单元/回放测试、`scripts/test-native-hosts.sh` 离屏像素与状态回读及三平台 CI 门禁客观判定；无需要人工肉眼打分的 C 类主观项）。
- **残余容忍**：`0`（范围内功能错误、伪增量整树重建、全窗口重绘退化、幽灵残影、重叠脏区重复混合、跨调用悬垂借用指针、ABA 过期句柄误写、`is_clean()` / `is_strictly_clean()` 未归零、原生 CF/COM/GDI/GPU 对象泄漏、编译警告与 CI 失败容忍度均为 `0`）。
- **抽样策略**：同构确定性测试在 `native`、`js`、`wasm-gc` 三后端 100% 全量执行；多步交互状态机（窗口缩放、DPI 切换、拒帧、中文组合输入交错列表重排、滚轮与拖拽抢占）在立项时冻结覆盖边界与取消路径的确定性事件序列，在 `VirtualHost` 与双端原生宿主上执行一致回放比对。
- **付费验证上限**：`0 美元`（仅使用本机开发工具链与本仓库 GitHub Actions 标准 CI 运行器，不调用任何外部付费 API、云真机或商业签名服务）。
- **范围判定**：严格遵守各任务「边界」列出的包目录与职责；特别是可并行运行的 `worktree` 任务（如 `Q-03` 与 `Q-04`）**绝对禁止跨界修改对方子包、根包 `src/moon.pkg`、`platforms/` 或共享脚本**，确保并行 PR 合入 `main` 零冲突。范围外扩展想法记入 `retro.md`，不擅自扩圈。
- **降级分支**：核心架构不变量（窗内控件统一经 `@layout` + `@locus` 保留场景图绘制命中、持久背板局部脏区更新、正 31 位共享 `ShapedTextId` 多持有者记账、`#borrow`/`#owned` 零越界、严格清零诊断及三平台 CI 实测全绿）无降级分支；仅在不影响外部行为与复杂度的内部辅助类型/模块组织以及 Windows Headless CI 下 GPU 硬件适配器自动回退 `WARP` 软件光栅化路径上，允许按实测选择最稳健实现并登记设计决定 `D-n`。

---

### Q-01 正文

**目标**：打通 `fluxionlab/prism` 最小端到端桌面核心竖切主干（Vertical Spine）。让调用方传入一个可替换的 MoonBit 根组件（使用静态函数与 `..` 级联构建器描述带显式窗口尺寸的弹性容器、响应式文本标签及带鼠标悬停/按下视觉态与手型光标声明的按钮），即可同时在内存测试宿主（`VirtualHost`）、C11 ABI 往返程序、macOS 原生窗口宿主（`NSWindow` + `CoreText` + Metal/CoreGraphics 持久背板）以及 Windows 原生窗口宿主（Win32 `HWND` + `DirectWrite` + Direct2D/D3D 持久背板）上启动、完成文本测量与首帧渲染、响应鼠标移入悬停（`Enter`/`Leave` + 光标切换）与点击计数更新，并在仅局部脏区重绘后回读核实画面像素与文本变化，关闭窗口后全部资源严格清零。

**边界**：
- 建立最小同构协议子包（如 `src/wire/`：连续对齐二进制事件上行、同步测量回调与下行帧/光标/窗口状态提交协议，无堆指针）、最小同构应用与内存宿主子包（如 `src/app/`：每个持续挂载实例在独立 `@delta.OwnerScope` 中 Run-Once 构建一次，通过 `rt.batch(...)`、`QueueScheduler::flush()`、`@layout.LayoutEngine`、`@locus.SceneGraph` 与 `@locus.PointerRouter` 驱动，支持替换任意同签名业务根函数）、单一最终导出入口包（如 `src/spine_native/`：`supported_targets = "native"`、`pkgtype(kind: "foreign_library"`、`#export_name` 导出平面 C 符号，仅绑定可移植 ISO C11 函数表桩）。
- 建立 `platforms/shared/`（ISO C11 协议校验、`moonbit_make_bytes_raw` + `moonbit_decref` 事件封装、塑形资源引用初版账本）、`platforms/macos/`（离屏/无头可测的 `NSWindow`/`NSView`、`CoreText` UTF-16 同步测量与 Y 轴翻转字形绘制、Metal/CoreGraphics 持久背板脏区并集裁剪合成与鼠标/光标桥接）、`platforms/windows/`（离屏/无头可测的 Win32 `HWND`、`DirectWrite` UTF-16 `IDWriteTextLayout` 同步测量与绘制、Direct2D/D3D 含 WARP 回退的持久背板脏区并集裁剪合成与鼠标/光标桥接），以及 `scripts/test-native-hosts.sh` 统一驱动 C11、macOS 与 Windows 宿主测试。
- 多窗口、实时拖拽缩放与 DPI 热切换容灾、键盘焦点环、自绘文本编辑器、虚拟列表、菜单和无障碍留给后续队列项。

**验收约束**：
1. 两份不同业务根组件通过同一原生入口编译出单一 `moon build --target native --release` 归档，核对符号表无重复 `moonbit_init`；UI 线程首次调用前仅初始化一次运行时。
2. C11 往返测试（`-std=c11 -Wall -Wextra -Werror`，macOS 与 Linux 均必跑）完整验证 `moonbit_make_bytes_raw` + `#borrow` + `moonbit_decref`（含内嵌零、Emoji 代理对、截断/越界非法帧拒绝与失败分支引用释放）、同步文本测量、悬停光标变化、点击局部帧提交与销毁。
3. macOS 与 Windows 原生宿主测试实际加载 MoonBit 原生归档并回读离屏持久背板像素与宿主观测计数：验证首帧文本字形非空渲染、鼠标移入按钮触发 `Enter` 高亮与 `PointingHand` 光标且移出窗口（`pointer_leave_viewport`）恢复默认态与 `Arrow` 光标、点击按钮后文字更新且仅按钮/文字所在局部脏区发生像素重绘（窗口其余背景区域未重绘、只改按钮背景色时 `0` 次布局求解与 `0` 次原生重测量）、空闲帧 `DisplayFrame::is_noop()` 跳过背板重绘，以及删除末个可见节点时（`has_damage() && !has_ops()`）持久背板旧像素被彻底擦除无残影。
4. 销毁窗口后验证 `@delta` 与 `@layout` `is_clean()`、`@locus` 场景图与指针路由 `is_strictly_clean()`，且 C11 / CoreText (`CFRelease`) / DirectWrite (`IUnknown::Release`) 存活塑形对象数为 `0`。推送 `origin main` 并确认 GitHub Actions `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台矩阵全绿。

**价值判断**：遵循「各项共同约定」；必须打通真实的「MoonBit 响应式状态 → `@layout` 原生测量 → `@locus` 脏区绘制流 → 双端持久背板局部光栅化像素回读」闭环；宿主自行硬编码文字/固定假字宽、每帧全屏清除重绘或仅输出链接日志均判不通过。

---

### Q-02 正文

**目标**：在 `Q-01` 竖切主干之上夯实桌面端高风险窗口与资源容灾底座——支持单 UI 线程下多窗口独立挂载与销毁、窗口实时拖拽缩放（Live Resize）同步重绘无黑边、跨显示器 Per-Monitor DPI `scale_factor` 热切换与像素网格无缝对齐，以及宿主拒帧/半途失败、GPU 背板表面丢失（如 `DXGI_ERROR_DEVICE_REMOVED`）与多持有者 `ShapedTextId` 延迟退役的完整恢复闭环。

**边界**：
- 扩展 `src/wire/`、`src/app/`（`VirtualHost` 与窗口协调器）、`src/spine_native/`、`platforms/{shared,macos,windows}/` 与 `scripts/test-native-hosts.sh`。
- 引入带代数的窗口实例句柄（`WindowId` + `host_generation`），隔离各窗口独立的 `@layout.LayoutEngine`、`@locus.SceneGraph`、`@locus.PointerRouter`、视口尺寸、`scale_factor` 与持久背板。
- 完整实现 `1..2147483647` 共享 `ShapedTextId` 的四方独立引用账本（布局树持有、场景图持有、待确认候选帧持有、在途 GPU 绘制持有），以及拒帧回退、表面重建 `mark_full_viewport_dirty()` 与「关闭窗口后不再有下一帧」的直接排空销毁路径。

**验收约束**：
1. 多窗口隔离：同一运行时并发打开两个不同尺寸与不同 `scale_factor`（如 `1.0x` 与 `2.0x`）的窗口，独立点击、悬停与关闭其中一个窗口绝不影响另一窗口的状态、字形池与帧序号；向已关闭窗口的旧代数句柄注入迟到事件或回调被安全丢弃。
2. 实时缩放与 DPI 热切换：模拟连续 Live Resize（macOS `setFrameSize:` / Windows `WM_SIZE` 模态尺寸序列）及 DPI 比例切换（`1.0x → 2.0x → 1.25x`，macOS `windowDidChangeBackingProperties:` / Windows `WM_DPICHANGED`），触发受影响文本 `invalidate_text_measurement`、更新 `DisplayListConfig::with_pixel_snap(scale)` 并重建匹配物理分辨率的持久背板当场同步重绘一帧；像素与几何核验确认相邻 `50.5px` 盒边界在各缩放比下闭合无 `1px` 亚像素裂缝，恢复稳态后重新回到局部微脏区更新。
3. 共享字形生命周期与故障恢复：完整覆盖两个节点共享同一 `ShapedTextId` 分帧删除、同帧 `A → B → A` 换回、只改 `user_tag` 零重测量换绑、宿主拒收候选帧后继续接收点击事件、GPU 背板丢失（注入表面失效 / `DXGI_ERROR_DEVICE_REMOVED` 模拟路径）后重建背板并与从头冷渲染快照逐像素一致，以及在途 GPU 绘制尚未完成时提前关闭窗口的延迟物理释放与最终零泄漏。
4. 通过 `PR+CI`（`ubuntu-latest`、`macos-latest`、`windows-latest` 全绿）合入 `main` 并在干净克隆上复验通过。

**价值判断**：遵循「各项共同约定」；未经宿主确认不得推进基准或提前释放仍在展示/在途绘制的原生字形对象；正常交互禁止退化为全视口重绘，只有尺寸/DPI 变更、表面丢失或明确拒帧恢复才允许触发 `mark_full_viewport_dirty()`。

---

### Q-03 正文

**目标**：在独立同构子包中建成桌面窗口级键盘焦点与快捷键路由系统（`src/focus/`）以及基于 `@layout.TextLayoutQuery` 与 `@locus` 保留场景图的 UTF-16 自绘文本编辑与原生 IME 组合输入内核（`src/editor/`）。

**边界（并行 worktree 强隔离）**：
- **只允许新建与修改 `src/focus/`、`src/editor/` 及 `docs/focus-and-text-editor/`**；严禁修改 `src/app/`、`src/wire/`、`src/spine_native/`、`src/moon.pkg`、`platforms/` 或 `scripts/`，且 `src/focus/moon.pkg` 与 `src/editor/moon.pkg` **严禁导入 `fluxionlab/prism/app` 或 `src/*_native`**（遵守单向无环包依赖铁律），确保与并行运行的 `Q-04`（`src/virtual/`、`src/widgets/`）合入 `main` 零冲突且 `Q-05` 聚合零环路。
- `src/focus/` 实现：可聚焦节点注册与 `@delta.OwnerScope` 自动摘除、`Tab` / `Shift+Tab` 确定性焦点环（`FocusRing`）、模态层/弹出菜单焦点陷阱栈（`FocusTrap`，关闭时自动归还触发前焦点，若原节点已卸载则安全回退邻近可聚焦节点）、列表/工具栏方向键漫游（Roving Focus）、按平台惯例（macOS `Cmd` vs Windows `Ctrl`，含 `Shift`/`Alt`）匹配的快捷键组合表与祖先冒泡拦截，以及焦点所在列表行发生同业务 key `Reorder` / `Splice` 时的焦点身份无损保持。
- `src/editor/` 实现：UTF-16 代码单元（`Int32`）安全文本缓冲（严格不劈裂 Emoji 代理对与 CRLF）、单行与多行光标移动（字符/词/行首行尾/上下行保持理想 X 坐标）、Shift 扩展选区、基于 `@layout.LayoutEngine::hit_test_point` / `caret_rect` / `selection_rects` 的鼠标点击定位与拖拽划选（配合 `@locus.PointerRouter` 指针捕获）、独立的 `2px` 闪烁光标场景节点（4K 视口下闪烁仅产生光标微脏矩形，不触发文本重测量或整框重绘）、有界合并撤销/重做栈（Undo/Redo）、剪贴板剪切/复制/粘贴纯数据命令接口，以及**完整覆盖 macOS `NSTextInputClient` 与 Windows `TSF`/`IMM32` 的 IME 组合状态机**（`set_marked_text` / `update_composition` 组合串与内部子选区下划线渲染、组合期间锁定编辑版本号阻断外部陈旧响应式回写覆盖拼音/假名、`insert_text` / `commit_composition` 与 `unmark_text` / `cancel_composition` 后的暂存版本重验，以及经 `LayoutEngine::caret_rect` + `SceneGraph::local_to_world_rect` 计算嵌套滚动/变换容器内的候选词世界矩形）。

**验收约束**：
1. `bash scripts/ci.sh` 在 `native`、`js`、`wasm-gc` 三后端零警告全绿。
2. 焦点与快捷键单测：覆盖多层嵌套 `FocusTrap` 压栈/弹栈与原焦点节点中途销毁回退、`Cmd`（macOS 模式）与 `Ctrl`（Windows 模式）快捷键优先级与 `stop_propagation`、以及动态 `RxList` 执行 `Reorder`/`Splice` 时存续焦点零丢失。
3. 编辑器与 IME 状态机单测：覆盖含四字节 Emoji 代理对与中英文混排多行段落的光标移动、鼠标跨界拖拽划选、Undo/Redo、4K 视口下光标闪烁仅输出单个微小脏矩形且 `text_measure_calls == 0`、**中文拼音组合态进行中发生列表同 key 重排与外部迟到信号更新时不吞词不断词**、外层容器滚动后 IME 候选词 `local_to_world_rect` 坐标精确随 `W_children` 平移，以及 `OwnerScope::dispose()` 后全部监听器与场景节点严格 `is_strictly_clean()`。
4. 通过 `PR+CI` 全绿合入 `main` 并在干净克隆核验通过。

**价值判断**：遵循「各项共同约定」；UTF-16 代理对劈裂、IME 组合串被外部回写覆盖、光标闪烁引发重排版或跨子包越界修改容忍度均为 `0`。

---

### Q-04 正文

**目标**：在独立同构子包中建成桌面端高密度交互容器与十万行级窗口化数据投影体系（`src/virtual/` 与 `src/widgets/`），覆盖指针捕获可拖拽分栏（`SplitPane`）、平滑滚轮与滚动条拖拽容器、可变行高窗口化列表/多列表格/可折叠树（`VirtualList` / `VirtualTable` / `VirtualTree`），以及桌面浮动层（`Popover`、右键 `ContextMenu`、延迟悬停 `Tooltip`）。

**边界（并行 worktree 强隔离）**：
- **只允许新建与修改 `src/virtual/`、`src/widgets/` 及 `docs/split-and-virtual-table/`**；严禁修改 `src/focus/`、`src/editor/`、`src/app/`、`src/wire/`、`src/spine_native/`、`src/moon.pkg`、`platforms/` 或 `scripts/`，且 `src/virtual/moon.pkg` 与 `src/widgets/moon.pkg` **严禁导入 `fluxionlab/prism/app` 或 `src/*_native`**（遵守单向无环包依赖铁律），确保与并行运行的 `Q-03` 合入 `main` 零冲突且 `Q-05` 聚合零环路。
- `src/virtual/` 实现：严格消费 `RxList` 全量 `ListPatch`（`Splice`、`SetAt`、`Reorder`、`ReplaceAll`、`Clear` 且明确拒绝重复业务 key），统一使用 `rt.try_create_child_scope(owner=parent)` 仅为当前可见视口、上下预取区（Overscan）及**显式声明保留（Pinned，如当前持有焦点或正在 IME 输入）的业务 key** 物化布局节点与场景子树；实现可变行高增量前缀和/芬威克树定位、头部插入与上方行变高时的视觉滚动锚点保持（Anchor Preservation）、未滚动父内容框与 `SceneGraph::set_scroll_offset`（`W_children`）精确对接（严禁二次扣除滚动偏移），以及多列表格列宽联动与树节点展开/折叠投影。
- `src/widgets/` 实现：支持水平/垂直嵌套与指针捕获跨界拖拽的 `SplitPane`（最小/最大尺寸钳制、折叠吸附、双击复位、`ResizeEW`/`ResizeNS` 光标声明与像素网格对齐无裂缝分隔线）、带滚动条滑块拖拽捕获且在滚轮滚动后自动调用 `PointerRouter::sync_hover` 更新静止鼠标下方行悬停态的 `ScrollView`，以及高 `z_index` 浮层定位器（支持触发锚点世界包围盒对齐、靠近窗口四边自动翻转/钳制防裁切的右键 `ContextMenu`、`Popover` 与 `BoxNone` 遮罩点击关闭、`Tooltip` 进出启停状态机）。

**验收约束**：
1. `bash scripts/ci.sh` 在 `native`、`js`、`wasm-gc` 三后端零警告全绿。
2. 窗口化规模上界与增量不变量验证：固定视口与预取范围，对比 `1,000` 行与 `100,000` 行数据集——逐帧断言实际存活的 `@delta.OwnerScope`、`@layout` 节点、`@locus` 场景节点与塑形段落数严格受 `window + overscan + pinned` 常数上界约束（绝不全量挂载后隐藏）；在小规模全挂载对照集上逐框比对窗口化求解坐标与内容总尺寸 100% 一致；完整回放头插、首行高度变化、跨窗口 `Reorder`、快速反向滚动、Pinned 焦点行滚出视口再滚回时实例作用域零销毁重建，以及静止鼠标下滚轮滚动精确触发旧行 `Leave` 与新行 `Enter`。
3. 分栏与浮层单测：验证 `SplitPane` 指针捕获移出分隔线乃至负坐标区域仍连续平滑调整并在节点中途卸载时安全释放捕获、分栏左右相邻边缘在 `1.0x`/`1.5x`/`2.0x` 下零像素裂缝，以及窗口右下角右键点击时 `ContextMenu` 自动向左上翻转不超出视口裁剪区。
4. 通过 `PR+CI` 全绿合入 `main` 并在干净克隆核验通过。

**价值判断**：遵循「各项共同约定」；全量挂载伪虚拟化、二次扣除滚动偏移、Pinned 行滚出视口丢失实例或跨子包越界修改容忍度均为 `0`。

---

### Q-05 正文

**目标**：将 `Q-03`（焦点环、快捷键、自绘编辑器与 IME 状态机）与 `Q-04`（可拖拽分栏、十万行窗口化列表/表格/树与右键菜单浮层）完整集成进 `src/app/`、原生导出入口与 macOS / Windows 双端原生宿主，打通真实的 macOS `NSTextInputClient` 与 Windows `IMM32`/`TSF` 中文输入法组合输入、候选词窗口世界坐标定位、系统剪贴板、鼠标捕获与多种原生光标切换闭环。

**边界**：
- 更新 `src/wire/`、`src/app/`、原生导出入口包、`platforms/{shared,macos,windows}/` 与 `scripts/test-native-hosts.sh`。
- **macOS 原生接入**：宿主视图完整实现 `NSTextInputClient`（`setMarkedText:selectedRange:replacementRange:`、`insertText:replacementRange:`、`unmarkText`、`hasMarkedText`、`markedRange`、`selectedRange`、`attributedSubstringForProposedRange:actualRange:`，以及由场景图左上角世界矩形精确换算为 macOS 屏幕左下角全局坐标的 `firstRectForCharacterRange:actualRange:`）、键盘按键与 `Cmd` 修饰键映射、`NSPasteboard` UTF-8/UTF-16 剪贴板读写、滚轮/触控板精确像素增量、`NSCursor`（`arrow`、`IBeam`、`resizeLeftRight`、`resizeUpDown`、`pointingHand`）动态切换与客户区移出通知。
- **Windows 原生接入**：`WndProc` 完整接入键盘按键与 `Ctrl` 修饰键映射、输入法组合消息与候选窗定位（`WM_IME_STARTCOMPOSITION`、`WM_IME_COMPOSITION` 的 `GCS_COMPSTR`/`GCS_CURSORPOS`/`GCS_RESULTSTR`、`WM_IME_ENDCOMPOSITION` 及 `ImmSetCandidateWindow` / TSF 文本矩形同步，按窗口物理 DPI 精确换算客户区坐标；`platforms/windows/` 将 `ImmGetCompositionStringW` / `ImmSetCandidateWindow` 封装为默认走真实 Win32 IMM32、无头测试可注入组合串查询表的薄层，使 `en-US` 无头 `windows-latest` CI 无需交互式桌面登录即可确定性驱动完整中文组合与候选框坐标断言）、`SetCapture`/`ReleaseCapture` 与 `WM_CAPTURECHANGED` 失焦安全释放、`TrackMouseEvent(TME_LEAVE)` 移出清除悬停、`WM_MOUSEWHEEL` / `WM_MOUSEHWHEEL`、`LoadCursorW` 系统光标切换，以及 Win32 `CF_UNICODETEXT` 剪贴板读写。

**验收约束**：
1. 交付统一的桌面高密度工作台样例组件（左侧可拖拽 `SplitPane` 导航树 + 右侧 `100,000` 行窗口化可编辑表格/列表 + 右键上下文菜单/模态 `FocusTrap` 弹窗 + 底部状态栏），同一份确定性事件轨迹可在 `VirtualHost`、macOS 原生宿主与 Windows 原生宿主回放并比对业务状态、焦点身份、文本内容、选区及存活资源计数。
2. 双端原生输入法与光标实测（固化入 `scripts/test-native-hosts.sh` 并在 macOS 与 Windows CI 自动执行）：在嵌套滚动容器内的自绘编辑框中驱动真实的 `NSTextInputClient` 方法序列（macOS）与 Win32 IME 组合/提交序列（Windows），核验：① 拼写中文组合串期间带下划线渲染且候选窗返回的世界/屏幕矩形随滚动偏移精确移动；② 组合进行中触发列表同 key 重排或焦点行滚出视口再滚回，组合串、光标与焦点不丢失；③ 提交候选词、Emoji 代理对输入、系统剪贴板复制粘贴与 `Cmd+Z` / `Ctrl+Z` 撤销结果完全一致；④ 4K 视口下仅光标闪烁时双端宿主单帧重绘面积 `< 1000 px²`。
3. 拖拽分栏移出窗口边界再松开、`Tab` 遍历与弹窗 `FocusTrap` 拦截、滚轮滚动下静止鼠标触发 `IBeam` ↔ `PointingHand` 光标实时切换全部实测通过；关闭窗口后严格清零（`is_clean()` + `is_strictly_clean()` + 原生资源 `0` 泄漏）。通过 `PR+CI` 三平台全绿合入 `main`。

**价值判断**：遵循「各项共同约定」；严禁偷换为系统原生 `NSTextField` 或 Win32 `EDIT` 子窗口绕过自绘场景图编辑器；IME 候选框坐标未计入滚动/缩放变换或组合态断词均阻塞验收。

---

### Q-06 正文

**目标**：为保留场景图内绘制的桌面控件建立增量无障碍语义树（`src/a11y/`），并打通 macOS `NSAccessibility` 与 Windows `UIAutomation` 原生读屏暴露与辅助动作回调闭环。

**边界**：
- 新建同构子包 `src/a11y/`，并扩展 `src/wire/`、`src/app/`、原生导出入口、`platforms/{shared,macos,windows}/` 与 `scripts/test-native-hosts.sh`。
- 同构无障碍投影与增量差分：为场景/组件节点声明无障碍角色（`Window`、`Group`、`SplitGroup`、`Button`、`TextField`、`List`、`Table`、`Row`、`Cell`、`TreeItem`、`Menu`、`MenuItem`、`Dialog`）、名称/标签、文本值、UTF-16 选区与光标偏移、`Focused`/`Checked`/`Expanded`/`Disabled` 状态及辅助动作（`Press`、`Focus`、`SetValue`、`ExpandCollapse`、`ScrollIntoView`）；节点屏幕/窗口包围盒统一经 `@locus.SceneGraph::local_to_world_rect` 动态映射；当模态 `FocusTrap` 激活时自动对读屏隐藏背景层子树；每帧仅向原生宿主提交发生语义或几何变更的 `O(|Δ_a11y|)` 增量无障碍补丁（窗口化列表仅暴露视口活跃节点及容器总行数语义，绝不物化十万个原生无障碍对象）。
- **macOS 原生接入**：基于 `NSAccessibilityElement` / `NSAccessibilityProtocol` 挂载窗口级无障碍子树，同步角色、标题、值、选中文本范围、屏幕左下角翻转后的 `accessibilityFrame`、焦点变更通知（`NSAccessibilityFocusedUIElementChangedNotification`）及 `accessibilityPerformPress` 等动作回传。
- **Windows 原生接入**：基于 `UIAutomation` Server-Side Provider（`IRawElementProviderSimple`、`IRawElementProviderFragment`、`IRawElementProviderFragmentRoot`、`IInvokeProvider` / `IValueProvider` 及 `WM_GETOBJECT` `UiaReturnRawElementProvider`）暴露无障碍片段树、屏幕物理像素 `BoundingRectangle`、`UiaRaiseAutomationEvent` 焦点通知与动作回传，严格配对 COM 引用计数 `AddRef`/`Release`。

**验收约束**：
1. `VirtualHost` 与三后端单测验证：局部修改单个按钮标签或移动焦点仅产出常数级无障碍补丁；`100,000` 行窗口化表格的无障碍存活节点数严格受窗口上界约束；模态对话框开启期间背景按钮从可读无障碍子列表中隔离，关闭后自动恢复且焦点通知顺序精确。
2. 双端原生宿主无障碍实测（接入 `scripts/test-native-hosts.sh`）：在 macOS 测试中通过 `NSAccessibility` 接口树遍历查询窗口内的分栏、按钮、虚拟列表可见行与自绘输入框的角色、文本值、翻转后屏幕包围盒及焦点元素，触发 `accessibilityPerformPress` 使 MoonBit 按钮计数递增并同步回读新无障碍值；在 Windows 测试中通过 `WM_GETOBJECT` / UIAutomation Provider 接口遍历片段树、校验 `BoundingRectangle` 与焦点属性、调用 `IInvokeProvider::Invoke` / `IValueProvider::SetValue` 驱动业务状态变更，并在窗口销毁后断言全部自定义 COM Provider 对象存活计数归零（`0` COM 泄漏）。
3. 通过 `PR+CI` 三平台全绿合入 `main` 并在干净克隆核验通过。

**价值判断**：遵循「各项共同约定」；无障碍包围盒与实际场景渲染位置错位、十万行列表全量创建原生无障碍对象或 Windows COM Provider 引用泄漏容忍度均为 `0`。

---

### Q-07 正文

**目标**：补齐桌面原生外壳外围能力——声明式应用全局菜单栏与原生菜单快捷键同步（macOS `NSMenu` / Windows `HMENU` & 加速键表），以及操作系统级外部文件与文本拖放（Drag-and-Drop）经 `@locus.SceneGraph` 精确命中路由闭环。

**边界**：
- 新建同构子包 `src/shell/`，并扩展 `src/wire/`、`src/app/`、原生导出入口、`platforms/{shared,macos,windows}/` 与 `scripts/test-native-hosts.sh`。
- 原生菜单与命令模型：用响应式状态声明多级应用菜单（菜单项标题、平台快捷键组合、响应式 `enabled` 与 `checked` 绑定、触发动作 ID），增量同步至 macOS `NSApp.mainMenu` / 原生弹出 `NSMenu` 与 Windows 窗口 `HMENU` + `CreateAcceleratorTableW`（销毁时配对 `DestroyMenu` / `DestroyAcceleratorTable`）。
- 原生拖放路由：接入 macOS `NSDraggingDestination`（`draggingEntered:`、`draggingUpdated:`、`draggingExited:`、`performDragOperation:`）与 Windows 拖放协议（`IDropTarget` 或无阻塞文件/文本拖放桥接），将操作系统拖放悬停坐标实时送入 `@locus.hit_test` 解析目标投放区域节点，按 LCA 派发 `DragEnter` / `DragOver`（返回允许的复制/移动光标反馈并在场景图中高亮目标区域） / `DragLeave` / `Drop`（携带 UTF-16 文本或规范化本地文件路径列表）。

**验收约束**：
1. 菜单与加速键实测：响应式切换菜单项 `enabled: true ↔ false` 与 `checked: false ↔ true` 时，双端原生 `NSMenuItem` 与 Win32 `MENUITEMINFOW` 状态增量同步；触发已启用菜单命令与加速键成功驱动业务状态更新，触发已禁用（`enabled == false`）命令被可靠拦截；模态期间菜单状态与窗口焦点协同正确。
2. 拖放命中实测：在带圆角裁剪的滚动分栏工作台中，将文件列表与 Unicode 文本（含中文路径与代理对字符）拖入投放目标区、滑过被裁剪滚出的隐藏区（零误命中）、移出投放区（高亮立即清除）及最终释放投放（`Drop`），在 `VirtualHost`、macOS 宿主测试与 Windows 宿主测试中均验证命中目标、局部高亮脏区及接收到的路径/文本负载 100% 一致。
3. 反复重建菜单与关闭窗口后断言原生菜单句柄、加速键表、COM `IDropTarget` 引用与 MoonBit 诊断全部归零。通过 `PR+CI` 三平台全绿合入 `main`。

**价值判断**：遵循「各项共同约定」；禁用菜单项仍能被快捷键误触发、裁剪区外节点误接收投放或原生菜单/COM 句柄泄漏容忍度均为 `0`。

---

### Q-08 正文

**目标**：收口 `fluxionlab/prism` 公开应用门面（Facade）、可替换业务根构建与发布归档规范、跨平台工程文档与多轮挂载/卸载压力回归，使首次使用者能从干净检出按文档一键运行三后端示例、替换业务根编译双端桌面应用，并获得完整可复核的三平台实测证据矩阵。

**边界**：
- 整理并收口公开包接口（保持根包 `src/` 仅轻量同构门面与 `version()`，在 `src/app/` 提供清晰正交的桌面应用挂载、组件构建器、窗口/焦点/编辑器/虚拟列表/菜单/无障碍公开 API，绝不向业务层泄漏内部协议字节偏移或测试桩），同步更新 `README.mbt.md`、`docs/agent-project-profile.md` 与 `docs/desktop-architecture-overview.md` 中的落地状态与运行指南。
- 增补跨子系统综合压力与长稳泄漏回归套件（无需外部物理外设，全部在 `VirtualHost`、C11、本机 macOS 与三平台 GitHub Actions CI 上可 100% 自动复跑）。

**验收约束**：
1. 干净检出端到端核验：在独立临时克隆目录中仅按 `README.mbt.md` 与运行指南执行 `bash scripts/ensure-deps.sh`、`bash scripts/ci.sh`、替换自定义业务根组件、`moon build --target native --release` 符号表核对（确认单一 `moonbit_init` 与全部 `#export_name` 符号）、C11 ABI 往返及本机 macOS 原生工作台启动与回放测试。
2. 全栈增量与零泄漏长稳压力实测：连续执行不少于 `200` 轮「多窗口创建 → 100,000 行虚拟表格滚动与重排 → Live Resize 与 DPI 切换 → 中文 IME 组合输入与剪贴板撤销 → 右键浮层与 FocusTrap 开闭 → 无障碍查询与菜单拖放 → 拒帧恢复 → 无下一帧直接关窗销毁」循环，记录分层增量指标（布局缓存命中率、场景矩阵重算节点数、4K 微脏区重绘像素面积、协议字节数、原生塑形分配/释放配对数），断言循环结束后 `@delta`、`@layout` `is_clean()`、`@locus` 场景图与指针路由 `is_strictly_clean()`，且 C11 / macOS (`CFGetRetainCount` / 字形与菜单账本) / Windows (COM / DirectWrite / GDI 菜单账本) 存活资源严格回到 `0`，进程常驻内存无单调线性增长泄漏。
3. 核查全仓所有 `pkg.generated.mbti`、文档链接、编译警告与上游 `.deps/*` 零污染；推送最终代码检查点至 `origin main`，按 `HEAD_SHA` 轮询获取 `RUN_ID` 并通过 `gh run watch "$RUN_ID" --exit-status` 确认匹配最终代码检查点 SHA 的 `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台 CI 100% 绿色通过，随后将完整证据与支持矩阵归档进终态记录提交并同步至 `origin main`。

**价值判断**：遵循「各项共同约定」；以外部开发者在干净克隆上可零手工修补复现为准，消除任何开发机硬编码私有路径（队列调度元数据除外）、未跟踪生成物或无实测支撑的性能断言。
