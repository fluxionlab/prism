# 任务

status: 进行中

会话后端：Antigravity（独立顶层会话，绑定 Antigravity `prism` 项目 ID `117c1de5-5b9e-4ebc-b62d-96cb05dcc34d`；编排任务内部子角色使用 Antigravity 原生 `invoke_subagent` 隔离执行）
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

   3.3. **渲染与启动**：按该行 `类型` 选用对应派发模板（`编排` / `循环` / `并列`），把模板中的 `${任务名}` 换成该行任务名、`${范围}` 换成该行范围原文、`${执行目录}` 换成该行执行目录；仅 `隔离`=`worktree` 的 `编排` 项保留「编排派发模板」第 6 条，其它情况删去第 6 条。用「会话启动」中的方法启动新 session（必须执行 `bash /Users/draco/Work/fluxionlab/prism/main/prompt/skill/new_antigravity_session.sh -w "${执行目录}" --model gemini-4-neon-high --stdin <<'PROMPT_EOF'` 原样传入填好的多行模板，严禁用当前会话的 `invoke_subagent` 代替独立顶层会话）。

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
1. 一定使用 ${任务名} 作为任务 slug（任务文件 docs/${任务名}/${任务名}-task.md）。范围中的「本文」指队列文档 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v2/prism-v2.md`（请从该绝对路径或当次检出的 `docs/prism-v2/prism-v2.md` 读取「各项共同约定」及对应的 Q-xx 正文）。
2. 模型放置：主 agent Gemini 4 Neon / High；独立评审 Gemini 4 Neon / High；工作者 Gemini 4 Neon / High；验收者 Gemini 4 Neon / High。在 Antigravity 内派发子角色时使用 `invoke_subagent`（`TypeName: "self"`, `Model: "inherit"`，brief 中写明本任务执行目录 `${执行目录}` 以便子角色每次 `run_command` 先 `cd "${执行目录}"`），并用 `send_message` 实现同一步续用与双工问答。
3. 本任务属于队列 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v2/prism-v2.md`。生成任务文件时，在「任务」一节的「任务特定说明」里写入下面这段接力条款（原文），并在 retro.md 的运行标题之后重复一次：「本任务属于队列 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v2/prism-v2.md`。主 agent 在任何终止出口（状态头 status 为 已完成、停止尝试、不可实现 或 协议失败）写入终态总结并向用户报告之后、启动接力会话之前，必须先把 `docs/${任务名}/` 的终态记录提交落盘（执行 `git add -A docs/${任务名} && (git diff --cached --quiet || git commit -m "docs(${任务名}): record terminal status")` 并确认 `git status --porcelain` 为空；若本任务直接在 `main` 分支执行，紧接着执行 `git pull --rebase origin main && git push origin main` 将该纯文档终态记录推送至远端，无需重跑 CI；若本任务在隔离 worktree 执行，仅当终态 status 为 `已完成` 时按第 6 条将终态记录合入并推送 `main`，当终态 status 为 `停止尝试`、`不可实现` 或 `协议失败` 时只执行 `git push -u origin ${任务名}` 保留分支与 worktree 现场，严禁将未验收通过的分支推送至 `main`）。完成上述终态记录同步后，使用 `/Users/draco/Work/fluxionlab/prism/main/prompt/skill/new-antigravity-session.md` 中的方法启动一个新的 chat（执行 `bash /Users/draco/Work/fluxionlab/prism/main/prompt/skill/new_antigravity_session.sh -w /Users/draco/Work/fluxionlab/prism/main --model gemini-4-neon-high 'Please execute /Users/draco/Work/fluxionlab/prism/main/docs/prism-v2/prism-v2.md'`），只要启动并确认输出 conversationId 就可以结束，不要自己执行队列文档。主会话中断后恢复的主 agent 到终态时同样执行本条。」
4. 生成后不要停下等待用户：立即按任务文件「主 agent」段的「首次进入」开始立项，并全程作为主 agent 运行到终态，终态后按第 3 条接力。若 docs/${任务名}/${任务名}-task.md 已经存在（上一个主会话中断），不要重新生成，按「主会话中断后的恢复」继续。
5. 生成阶段无法完成（准入分类或价值判断写不出、前置资源不满足等需要用户决定的情况）时不要向用户提问：把原因写进 docs/${任务名}/retro.md（目录不存在则创建；不要写任务文件和方案文档），到主仓库根的队列文档 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v2/prism-v2.md`「队列」表中把任务名为 ${任务名} 的一行状态改为`已终止`并按队列文档第 0 步同步改动，然后用第 3 条的方法启动 `Please execute /Users/draco/Work/fluxionlab/prism/main/docs/prism-v2/prism-v2.md`，启动即结束。重新派发时沿用同一 slug 与目录（只留下 retro.md、没有任务文件的目录不算已有任务），不改用 -v2 等新 slug。
6. 本任务在隔离 worktree `${执行目录}`（分支 `${任务名}`，从 `main` 切出）上执行，不直接改动 `main`：检查点提交推送到 `origin ${任务名}`（若修改了 `platforms/`，建议在首个里程碑推送后开启草稿 PR `gh pr create --draft --base main --head ${任务名} --fill` 尽早验证 `windows-latest` 与 `ubuntu-latest` CI）。生成任务文件时把本条写进「任务特定说明」，并把「合入 main」作为最后一个里程碑的完成条件：工作者把最新 `origin/main` 合并进分支（`git fetch origin && git merge --no-edit origin/main`，不用 rebase），`bash scripts/ci.sh` 与 `bash scripts/check-docs.sh` 通过后先 `git push -u origin ${任务名}`，创建或转正 PR（`gh pr create --base main --head ${任务名} --fill` 或 `gh pr ready ${任务名}`），轮询确认检查已注册（`until gh pr checks ${任务名} >/dev/null 2>&1; do sleep 3; done`）后执行 `gh pr checks ${任务名} --watch`（确认 `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台全绿）后 `gh pr merge ${任务名} --merge`（不要传 `--delete-branch`）；验收者在 `origin/main` 的干净克隆上核验。终态之后、接力之前，主 agent 先执行 `git add -A docs/${任务名} && (git diff --cached --quiet || git commit -m "docs(${任务名}): record terminal status")` 并确认 `git status --porcelain` 为空；仅当终态 status 为 `已完成` 时执行 `git fetch origin && git merge --no-edit origin/main && git push origin HEAD:main`；非 `已完成` 终态只执行 `git push -u origin ${任务名}`，严禁推送 `main`。`.deps/{delta,layout,locus}` 为只读上游符号链接，严禁修改其内任何文件或无路径裸跑 `moon info`（统一运行 `bash scripts/update-mbti.sh`）。队列文档本身只在主仓库根改动，不在本 worktree 改动。
```

## 循环派发模板

```
生成循环任务：
${范围}，深度求证其中指出的所有问题，如果问题存在就进行修复。

注意：
1. 一定使用 ${任务名} 作为任务名.
2. 启动新 session 的部分使用 `/Users/draco/Work/fluxionlab/prism/main/prompt/skill/new-antigravity-session.md` 的版本.
3. 如果正常生成任务，完成后应该直接启动新 session 执行 Task 1.
4. 本循环任务属于队列 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v2/prism-v2.md`。生成任务文件时必须把该路径写入任务文件头部 `queue:` 字段，并把所有终止出口写成启动 `Please execute /Users/draco/Work/fluxionlab/prism/main/docs/prism-v2/prism-v2.md`。
```

## 并列派发模板

```
建立并行监督（队列内嵌模式）：
使用全局 skill parallel-supervisor 的队列内嵌模式建立并行监督。${范围}，按该正文小节中的子项表建立，不要重新拆分、不要合并子项，也不要重新判定改动面。

注意：
1. 一定使用 ${任务名} 作为监督名，并列文档为 prompt/${任务名}.md。范围中的「本文」指队列文档 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v2/prism-v2.md`。
2. 本批次属于队列 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v2/prism-v2.md`：建立时必须把 `queue: /Users/draco/Work/fluxionlab/prism/main/docs/prism-v2/prism-v2.md` 写入并列文档头部，汇合终止句写成启动 `Please execute /Users/draco/Work/fluxionlab/prism/main/docs/prism-v2/prism-v2.md`。
3. 全部扇出即完成，不要等待，不要自己执行 Task 1，也不要自己执行「分支」或「汇合」一节。
```

## 队列

来源：依据 [`docs/agent-project-profile.md`](../agent-project-profile.md)、[`docs/desktop-architecture-overview.md`](../desktop-architecture-overview.md) 以及第一阶段完工后独立代码审计检出的 6 项生产化差距，在保持既有 170 项同构测试、29 项 C11 往返、33 项 macOS 宿主测试、32 项 Windows 宿主测试与 200+ 轮零泄漏门禁 100% 通过的基础上，推进 `fluxionlab/prism` Phase 2 生产化收尾（同构接缝去重与 `.mount()` 优雅 DSL + 浮层/菜单可见 `@layout` 文字与编辑器增强、无损解码与光栅化 `@locus` 全部 17 类绘制指令及首帧 `platform_tag` 修复、双模式屏幕可见 VSync 交换链交互窗口主循环 + 独立可运行桌面 Demo 程序，以及全图元长稳验收）。

| id | 优先级 | 状态 | 类型 | 任务名 | 依赖 | 隔离 | 范围 |
|---|---|---|---|---|---|---|---|
| Q-01 | P0 | 已修复 | 编排 | seam-ergonomics-and-overlay-text | 无 | worktree | 阅读本文 Q-01 正文 |
| Q-02 | P0 | 已修复 | 编排 | lossless-locus-wire-and-rasterizer | 无 | worktree | 阅读本文 Q-02 正文 |
| Q-03 | P0 | 已修复 | 编排 | onscreen-vsync-interactive-shell | Q-01, Q-02 | worktree | 阅读本文 Q-03 正文 |
| Q-04 | P1 | 已修复 | 编排 | prism-v2-showcase-and-acceptance | Q-03 | main | 阅读本文 Q-04 正文 |
| Q-05 | P0 | 修复中 | 编排 | prism-v2-hotfix | Q-04 | worktree | 阅读本文 Q-05 正文 |

### 各项共同约定

- **环境与门禁**：
  - 执行命令前设置 `export PATH="$HOME/.moon/bin:/Users/draco/.nvm/versions/node/v26.13.0/bin:$PATH"`。
  - `.deps/{delta,layout,locus}` 严格只读，严禁修改本仓外任何文件；干净克隆复验使用 `DELTA_DIR=/Users/draco/Work/fluxionlab/delta LAYOUT_DIR=/Users/draco/Work/fluxionlab/layout/main LOCUS_DIR=/Users/draco/Work/fluxionlab/locus/main bash scripts/ensure-deps.sh`。
  - 注意遵守 `scripts/check-docs.sh` 规范：`README.mbt.md`（须同步保持 `src/README.mbt.md` 一致）、`AGENTS.md`、`docs/agent-project-profile.md`、`docs/desktop-architecture-overview.md` 及 `src/`、`scripts/`、`platforms/`、`.github/` 中**严禁写入任何机器私有绝对路径**（如本机用户主目录路径），根包 `src/` 只暴露 `version()`，且 `src/app/` 保留全部既有必需门面符号、零内部钩子与协议偏移常量泄漏。
  - 每步与每个里程碑均须运行 `bash scripts/ci.sh` 与 `bash scripts/check-docs.sh` 零警告通过。
- **准入分类与价值判断（无人值守必填项）**：
  - **准入分类**：全部为 **A 类**（由三后端同构测试、C11/macOS/Windows 离屏像素回读、独立可执行桌面 Demo 构建与无头启动/退出烟测、静态 Perceus RC 防环扫描及三平台 GitHub Actions CI 客观判定）。
  - **残余容忍**：`0`（`prism_wire.c` 静默丢弃 `@locus` 渐变/路径/图像/阴影参数、`ContextMenu`/`Tooltip` 漏画可见文字、`ignore(...)` 文档样板噪音、首帧 Windows 误读 `MacOS` 平台、Perceus RC 回调未清理、编译警告与 CI 失败容忍度均为 `0`）。
  - **抽样策略**：三后端与三平台宿主 100% 全量执行。
  - **付费验证上限**：`0 美元`。
  - **范围判定与降级分支**：首波并行的 `Q-01`（纯同构 MoonBit 层）与 `Q-02`（原生 `src/spine_native/` + `platforms/` 层）**严格遵守零交集文件边界**，杜绝并行 PR 合入冲突；核心不变量无降级分支。

### Q-01 正文

**目标**：在纯同构 MoonBit 层统一 `@layout -> @locus` 补丁交接接缝、补齐浮层/右键菜单/提示框/弹窗的 `@layout` 真实可见文字排版与自绘编辑器交互细节、引入零 `ignore(...)` 噪音的 `.mount() -> Unit` 构建器终结规范，并固化 Perceus RC 控件回调清理门禁。

**边界（与并行 `Q-02` 零文件交集强隔离）**：
- **只允许新建/修改 `src/seam/`、`src/virtual/`、`src/widgets/`、`src/editor/`、`src/app/`、`scripts/check-rc-cleanup.sh`（可由新单测或独立脚本验证，暂不改动 `scripts/test-native-hosts.sh`）及 `docs/seam-ergonomics-and-overlay-text/`**；**严禁修改 `platforms/`、`src/spine_native/`、`src/wire/` 或 `src/moon.pkg`**，确保与并行运行的 `Q-02` 合入 `main` 100% 零冲突。
- 具体实现：
  1. 新建内部同构叶子包 `src/seam/`（仅依赖 `@layout` 与 `@locus`），提供唯一的 `apply_layout_patches` 与 `Display::None` 隐藏清文本桥接函数，替换消除 `src/app/`、`src/editor/`、`src/virtual/`、`src/widgets/` 中的重复粘贴实现。
  2. **补齐浮层与弹窗 `@layout` 文本排版渲染**：修复 `ContextMenu` 丢弃 `label` 的缺陷（菜单项完整创建 `@layout` 盒与文本节点并同步至 `@locus` `TextRun`，渲染可见标签、快捷键提示、勾选标记与分隔线，支持内容自适应宽度与视口翻转），为 `Tooltip` 和工作台确认弹窗按钮挂载真实 `@layout` + `@locus` 可见文字节点。
  3. **自绘编辑器 `TextEditorView` 增强**：增加单行横向与多行纵向内部滚动偏移自动跟随光标（基于 `@locus` 裁剪盒与 `W_children` `scroll_offset`，超长文本绝不溢出输入框边界）、鼠标 `click_count == 2` 双击选词与 `click_count == 3` 三击选行，以及扩展字素簇（含 ZWJ 复合 Emoji 与组合变音符）光标移动。
  4. **`.mount() -> Unit` 优雅构建器与 Perceus RC 清理校验**：在保持现有公开方法兼容的基础上，为 `BoxBuilder`、`TextBuilder`、`ButtonBuilder` 等统一提供 `.mount(Self) -> Unit`（及按需 `.handle(Self)`），使级联构建器零 `ignore(...)` 通过 `--deny-warn`；同时编写静态/白盒校验确认所有持有用户闭包的控件结构体均在 `OwnerScope::on_cleanup` 中置空回调槽位。

**验收约束**：`bash scripts/ci.sh` 与 `bash scripts/check-docs.sh` 三后端零警告全绿；单测断言打开 `ContextMenu`、`Tooltip` 与确认弹窗后 `DisplayFrame::ops()` 中产出对应的 `DrawTextRun` 且 `shaped_text` 有效、超长编辑文本输入时光标始终保持在可见视口内且双击/三击/ZWJ Emoji 选区精确、`.mount()` 风格构建复合界面零警告；通过 `PR+CI` 三平台全绿合入 `main`。
**价值判断**：遵循「各项共同约定」。

### Q-02 正文

**目标**：在 C11 共享协议层与 macOS / Windows 双端原生宿主实现 `@locus` 全部 17 类绘制指令的**无损解码与真实光栅化**，并修复 C-ABI 首帧挂载时的 `PlatformKind` 时序缺陷、DirectWrite 硬编码 Locale 与 macOS `characterIndexForPoint:` 命中桩。

**边界（与并行 `Q-01` 零文件交集强隔离）**：
- **只允许修改 `src/spine_native/`、`platforms/shared/`、`platforms/macos/`、`platforms/windows/`、`scripts/test-native-hosts.sh` 及 `docs/lossless-locus-wire-and-rasterizer/`**；**严禁修改 `src/{app,widgets,editor,virtual,focus,a11y,shell,wire}/`、`README.mbt.md` 或 `src/moon.pkg`**（注意：`src/app/facade.mbt` 与 `AppSession::new*` 已支持 `platform` 入参，`src/spine_native/` 可直接传入），确保与并行运行的 `Q-01` 合入 `main` 100% 零冲突。
- 具体实现：
  1. **无损 `@locus` 绘制流解码（`platforms/shared/prism_wire.{h,c}`）**：完整保留并暴露 `LinearGradient` / `RadialGradient` 色标数组、`VectorPath`（`MoveTo`/`LineTo`/`QuadTo`/`CubicTo`/`Close` + `FillRule` `NonZero`/`EvenOdd`）命令缓冲、`ImageId`、`BlendMode`、`StrokeAlignment`（`Center`/`Inside`/`Outside`）以及 `BoxShadow` 的 `blur_radius`、`spread_radius` 与 `inset` 标志，严禁读完即丢弃。
  2. **双端全图元真实光栅化与图像资源池**：
     - 在 `platforms/shared/` 增加 RGBA8 位图/图像句柄注册表（对接 `@locus.ImageId` 生命周期，销毁零泄漏）。
     - **macOS（`prism_macos_host.m` / `prism_macos_text.m`）**：用 `CGGradientRef` 绘制线性/径向渐变；用 `CGMutablePathRef` 实现 `DrawPathFill`（区分 `CGContextFillPath` 与 `CGContextEOFillPath`）、`DrawPathStroke` 与真正的矢量裁剪 `PushClipPath`（`CGContextClip` / `CGContextEOClip`）；修复 `DrawBoxShadow` 支持 `spread_radius`、高斯模糊与 `inset` 内阴影且**不在半透明盒内部留下黑色实心伪影**；支持 `Inside`/`Outside` 描边对齐与 `DrawImage`；实现 `characterIndexForPoint:` 屏幕坐标到 CoreText `CTLineGetStringIndexForPosition` 的真实字形命中查询。
     - **Windows（`prism_windows_host.cpp` / `prism_windows_text.cpp`）**：用 `ID2D1LinearGradientBrush` / `ID2D1RadialGradientBrush` 绘制渐变；用 `ID2D1PathGeometry`（区分 `D2D1_FILL_MODE_WINDING` 与 `ALTERNATE`）实现 `DrawPathFill`、`DrawPathStroke` 及几何蒙版 `PushClipPath`；实现真正的模糊外阴影（如 `CLSID_D2D1Shadow` / 软边模糊层）与 `inset` 内阴影（杜绝硬边无模糊矩形退化）；支持 `Inside`/`Outside` 描边对齐、`ID2D1Bitmap` 图像池 `DrawImage` 与 `BlendMode`；**缓存复用 `ID2D1SolidColorBrush`（`SetColor`）消除逐指令创建销毁 COM 抖动**；DirectWrite `CreateTextFormat` 默认读取系统 `GetUserDefaultLocaleName`（失败回退 `L"en-US"`）并提供可配置 Locale 接口以便无头测试验证中日韩 Locale。
  3. **修复 C-ABI 首帧 `PlatformKind` 时序与 Windows 自定义根对称测试**：以**纯增量兼容方式**新增带平台标识的 C-ABI 窗口创建入口（如 `prism_window_create_with_platform` / `prism_window_create_app_with_platform` 及桥接层 `prism_bridge_window_create_with_platform` / `prism_bridge_window_create_app_with_platform`，**保留既有 `prism_window_create[_app]` 与 `prism_bridge_window_create[_app]` 原签名不变以 100% 兼容 `scripts/verify-clean-clone.sh`**），并在 `prism_windows_host_create` 创建时即传入 `PRISM_PLATFORM_WINDOWS`，使自定义 `root(ctx)` 在 Run-Once 首帧挂载期间即读到正确的 `Windows` 平台；在 `test_windows_host.cpp` 补齐 `test_custom_app_root_entry_windows` 对称测试。

**验收约束**：C11、macOS 与 Windows 原生测试均新增逐像素回读断言，逐一验证线性/径向渐变过渡像素、二次/三次贝塞尔曲线 `NonZero` vs `EvenOdd` 中空路径填充与 `PushClipPath` 路径外像素零污染、半透明背景盒的模糊外阴影与内阴影、RGBA 图像绘制与销毁零泄漏、`characterIndexForPoint:` 字形命中精度，以及 Windows `root(ctx)` 首帧挂载期间 `platform == Windows`；通过 `PR+CI` 三平台全绿合入 `main`。
**价值判断**：遵循「各项共同约定」。

### Q-03 正文

**目标**：在保留无头离屏 CI 自动化测试模式 100% 兼容的前提下，为 macOS 与 Windows 原生宿主补齐**屏幕可见交互式窗口外壳、GPU 交换链呈现、输入—渲染解耦的 VSync 帧合并循环、光标闪烁系统定时器，以及可独立编译启动的原生桌面应用程序入口（`prism_demo_app`）**。

**边界**：
- 扩展 `src/wire/`、`src/app/`、`src/spine_native/`、`platforms/{shared,macos,windows}/` 与 `scripts/test-native-hosts.sh`。
- **双模式宿主架构（`Headless Offscreen Mode` vs `Onscreen Interactive GUI Mode`）**：
  - **macOS 屏幕可见交互模式**：切换 `NSApplicationActivationPolicyRegular`，创建可见带标题栏、缩放/最小化/全屏按钮的 `NSWindow`（暴露窗口标题、最小/最大尺寸与系统深浅色外观同步接口）；`PrismHostView` 绑定 `CAMetalLayer`（Live Resize 期间开启 `presentsWithTransaction = YES` 与 WindowServer 同步消除缩放黑边；无 Metal 设备环境回退 `CALayer`/`drawRect:` 位图呈现），将持久背板呈现至屏幕 Drawable；实现 **VSync 帧合并调度**（鼠标/键盘/滚轮回调仅更新状态并置 `needs_frame`，由 `NSView.displayLink` / `CADisplayLink` 或主 RunLoop 帧驱动器每帧至多提交重绘一次）与光标闪烁 `NSTimer`；提供可独立构建运行的 macOS 桌面应用二进制目标（支持 `--smoke-exit-after-frames N` 供自动化烟测验证真实窗口事件循环启动与干净退出）。
  - **Windows 屏幕可见交互模式**：支持 `WS_OVERLAPPEDWINDOW | WS_VISIBLE` 可见窗口（支持窗口标题、`WM_GETMINMAXINFO` 最小/最大尺寸钳制、`DWMWA_USE_IMMERSIVE_DARK_MODE` 深色标题栏、补齐 `WM_MBUTTON*`/`WM_XBUTTON*` 鼠标中键与侧键映射）；建立 DXGI Flip-Model 交换链（`IDXGISwapChain1`，从持久 D3D11 背板纹理拷贝并通过 `Present1` 附带 `DXGI_PRESENT_PARAMETERS` 脏矩形提示呈现）；实现标准 Win32 `GetMessageW` / `TranslateAcceleratorW` / `DispatchMessageW` + VSync/帧节流合并主循环与 `SetTimer` 光标闪烁驱动；提供可独立构建运行的 Windows 桌面应用 `.exe` 目标（同样支持 `--smoke-exit-after-frames N` 在 `windows-latest` CI 上自动验证构建、启动消息泵、呈现帧并零泄漏退出）。

**验收约束**：
1. 高频输入 VSync 帧合并实测：连续注入 `100` 次高频 `MouseMove` 事件，在 VSync 节流调度模式下验证仅触发 `1` 次 `layout -> locus -> backing render & present` 帧提交（而在 Live Resize 回调中仍当场同步完成重绘）。
2. macOS 与 Windows 独立桌面 Demo 可执行程序均在 `scripts/test-native-hosts.sh` 中实际编译链接（核验单一 `moonbit_init`），并以 `--smoke-exit-after-frames` 模式真实跑过完整原生消息泵/RunLoop 帧循环、闪烁定时器触发与关窗零泄漏退出；既有全部无头离屏回归 100% 保持通过。
3. 通过 `PR+CI` 三平台全绿合入 `main`。
**价值判断**：遵循「各项共同约定」。

### Q-04 正文

**目标**：全面收口 `fluxionlab/prism` Phase 2——将 `.mount()` 零噪音 DSL、全 17 类 `@locus` 矢量/渐变/阴影/图像渲染、带 `@layout` 可见文字的右键菜单/提示框/弹窗、带内部滚动与双击选词的 CJK 自绘编辑器及双模式桌面外壳整合进旗舰工作台应用，完成 200 轮全图元长稳压测、文档同步与干净克隆三平台终验。

**边界**：更新 `src/app/`、`README.mbt.md`（及 `src/README.mbt.md`）、`docs/agent-project-profile.md`、`docs/desktop-architecture-overview.md`、`platforms/` 测试与 `scripts/verify-clean-clone.sh`。
**验收约束**：
1. 旗舰桌面工作台样例全面升级为 `.mount()` 零 `ignore(...)` 代码风格，同屏涵盖线性/径向渐变工具栏、贝塞尔矢量图标与 `PushClipPath` 图表卡片、柔和模糊阴影浮层、带真实文字标签的右键上下文菜单与悬停 `Tooltip`、可横向/纵向内部滚动的中文 IME 编辑器、`100,000` 行虚拟表格、原生菜单栏、文件拖放与无障碍树。
2. 200/250 轮全栈长稳压力套件纳入渐变、贝塞尔路径、图像池与可见文字菜单开闭操作，验证同构三后端、Linux C11、macOS 与 Windows 宿主 RSS/PrivateUsage 稳态达标，销毁后 MoonBit 各层 `is_clean()` / `is_strictly_clean()` 及 CoreText/CGGradient/CGPath/Metal、DirectWrite/D2D/DXGI/COM/GDI 存活计数 100% 归零。
3. 本机 `bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`bash scripts/verify-clean-clone.sh` 全部零警告通过；推送最终代码检查点至 `origin main`，按 `HEAD_SHA` 轮询获取 `RUN_ID` 并执行 `gh run watch "$RUN_ID" --exit-status` 确认 `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台 CI 100% 绿色通过，随后提交归档终态记录。
**价值判断**：遵循「各项共同约定」。

### Q-05 正文

**目标**：一次性闭合 Phase 2 完工后独立对抗性代码审计检出的全部跨端交互与门禁缺陷（`P0-1`、`P1-1..4` 与 `P2-1`）——补齐 Windows 真机窗口鼠标双击/三击 `click_count` 连续点击追踪、Windows 屏幕可见模式首帧 HiDPI 自动探测、Windows 圆角胶囊盒 CSS 等比缩放统一、Perceus RC 静态清理脚本跨同包多文件聚合及 CI 门禁接入、C11 250 轮压测采样边界对称预热，以及 macOS 辅助鼠标侧键映射对称。

**边界**：更新 `platforms/windows/`、`platforms/macos/`、`platforms/shared/test_c11_roundtrip.c`、`scripts/check-rc-cleanup.sh`、`scripts/ci.sh`、`scripts/verify-clean-clone.sh` 及 `docs/prism-v2-hotfix/`。
- 具体实现：
  1. **闭合 `[P0-1]` Windows 真机鼠标连续点击（双击选词 / 三击选行）追踪**：
     - 在 `platforms/windows/prism_windows_host.cpp` 中为宿主 `WNDCLASSEXW` 开启 `CS_DBLCLKS`，并在 `PrismWindowsHost` 内实现基于消息时间戳（`GetMessageTime()`）、`GetDoubleClickTime()` 与 `GetSystemMetrics(SM_CXDOUBLECLK)` / `GetSystemMetrics(SM_CYDOUBLECLK)` 的标准 Win32 多击状态机，完整覆盖 `WM_LBUTTONDOWN`、`WM_LBUTTONDBLCLK`、`WM_RBUTTONDOWN`、`WM_RBUTTONDBLCLK`、`WM_MBUTTONDOWN`、`WM_MBUTTONDBLCLK`、`WM_XBUTTONDOWN`、`WM_XBUTTONDBLCLK` 及对应 `UP` 消息（在双击时间窗与双击容差矩形半宽/半高内同按钮连续按下时递增 `1 -> 2 -> 3 -> ...`；超时、换键、位移超界或 `WM_KILLFOCUS` 时重置为 `1`；若单测辅助函数显式设置了 `pending_win32_click_count > 0` 则保持覆盖兼容）。
     - 在 `platforms/windows/test_windows_host.cpp` 新增**不依赖 `pending_win32_click_count` 注入桩**的真实 Win32 窗口消息多击回归测试（直接通过 `SendMessageW` 向 `HWND` 发送 `WM_LBUTTONDOWN` → `WM_LBUTTONDBLCLK` → `WM_LBUTTONDOWN` 以及位移/换键/失焦重置序列），实测验证真实 Win32 鼠标消息在旗舰工作台 `TextEditorView` 中触发双击选词与三击选行。
  2. **闭合 `[P1-1]` Windows 屏幕可见窗口首帧 HiDPI 自动探测**：
     - 将 `prism_windows_host_onscreen_config` 的默认 `scale_factor` 设为 `0.0`（与 macOS `0.0 -> mainScreen.backingScaleFactor` 自动探测语义对齐；`prism_windows_host_default_config` 无头模式仍保持 `1.0`，且任何显式传入 `scale_factor > 0.0` 的配置与 CLI `--scale` 参数均原样生效）。
     - 在 `prism_windows_host_create` 中，当 `config->scale_factor <= 0.0` 时自动查询 `GetDpiForSystem()` / 创建 `HWND` 后的 `GetDpiForWindow(host->hwnd)`（除以 `96.0` 计算真实缩放倍率，若与建窗初值不同则同步调整窗口客户区物理像素尺寸与持久化背板表面），并将解析后的真实 `host->scale_factor` 传给全部 `prism_bridge_window_create*` 分支，确保高分屏首帧即按原生 HiDPI 渲染；在 `test_windows_host.cpp` 增加 `scale_factor <= 0.0` 自动 DPI 解析与显式 `scale_factor > 0.0` 覆盖单测。
  3. **闭合 `[P1-2]` Windows 圆角矩形填充/裁剪/居中描边统一采用 CSS 等比圆角缩放**：
     - 在 `platforms/windows/prism_windows_host.cpp` 的 `create_rounded_rect_geometry`、`draw_rounded_rect_fill_win` 及 `Center` 对齐 `draw_rounded_rect_stroke_aligned_win` 中统一调用已有的 `compute_effective_corner_radii(rr)`（并将单轴为零 `rx <= 0.0 || ry <= 0.0` 的角收敛为直角，与 macOS `prism_macos_host.m` 及 `@locus` 一致），消除胶囊盒（`r > min(w, h) / 2`，如 `120x36`、`r = 999`）在 Windows 上被压扁为椭圆且与阴影/外描边轮廓脱节的问题；在 `test_windows_host.cpp` 新增胶囊盒逐像素回读测试（验证上下水平直边与左右半圆端帽及阴影轮廓贴合）。
  4. **闭合 `[P1-3]` Perceus RC 静态闭包槽位清理门禁跨文件聚合与接入 CI**：
     - 升级 `scripts/check-rc-cleanup.sh` 为按每个 MoonBit 包目录聚合包内全部非测试 `.mbt` 文件联合解析结构体字段与 `dispose`/`on_cleanup`/`register_*_cleanup` 置 `None` 逻辑（消除单文件重置导致的同包跨文件漏检盲区），增加脚本负向自检（如 `--self-test` 构造临时未置空闭包字段夹具验证必失败退出非零），并在 `scripts/ci.sh` 与 `scripts/verify-clean-clone.sh` 中正式调用 `bash scripts/check-rc-cleanup.sh`。
  5. **闭合 `[P1-4]` 与 `[P2-1]` 压测采样对称化及 macOS 鼠标侧键映射对称**：
     - 在 `platforms/shared/test_c11_roundtrip.c` 的 250 轮长稳压测中，将周期性 4K（`3840x2160`）缩放闪烁探测扩展至全部 RSS 采样边界（含 `r == 24` 与 `r == 249`，同步更新 `blink_4k_samples` 预期计数），使 `r25..r250` 所有 RSS 采样点均处于相同峰值工作集热身态，消除 MSVC `r150 -> r200` 晚发页提交阶跃风险；
     - 在 `platforms/macos/prism_macos_host.m` 的 `otherMouseDown:` / `otherMouseUp:` 中将 `[event buttonNumber] == 3` 映射为 `PRISM_MOUSE_BUTTON_BACK`、`4` 映射为 `PRISM_MOUSE_BUTTON_FORWARD`（其余保持 `PRISM_MOUSE_BUTTON_MIDDLE`），并在 `platforms/macos/test_macos_host.m` 新增侧键 `3`/`4` 事件投递测试。

**验收约束**：
1. 本机 `bash scripts/check-rc-cleanup.sh --self-test`、`bash scripts/ci.sh`、`bash scripts/check-docs.sh` 全部零警告通过，静态 RC 扫描自动作为 `scripts/ci.sh` 永久步骤执行。
2. `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台 GitHub Actions CI 100% 绿色通过（Windows CI 实测通过无注入桩真实 `WM_LBUTTONDOWN` -> `WM_LBUTTONDBLCLK` -> `WM_LBUTTONDOWN` 双击选词/三击选行、`scale_factor = 0.0` 自动 DPI 解析、胶囊盒 CSS 圆角像素回读及 250 轮 C11 / 200 轮原生压测零泄漏），通过 `PR+CI` 合入 `main`，验收者在 `origin/main` 干净克隆上完成终验。
**价值判断**：遵循「各项共同约定」。
