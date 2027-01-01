# 任务

status: 已完成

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

0. 在主仓库根执行 `git pull --ff-only`，然后读本文开头 `status` 与「队列」表。本文的每次改动在标记后立即同步。下文的「同步」指：在主仓库根执行 `git add docs/prism-v11/prism-v11.md && (git diff --cached --quiet || git commit -m "queue(prism-v11): sync status") && git push origin main`；推送被拒绝时 `git pull --ff-only`，从第 0 步重新执行一次。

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

4. 如果完成第 2、3 步后，表中已经没有 `未修复` 也没有 `修复中` 的行：将本文开头 `status` 改为 `已完成`，同步。同步成功后，仅当「队列」表中**全部行状态均为 `已修复`**（零 `已终止` 行）且本机存在下游队列 `/Users/draco/Work/danwan/client-mbt-wt/main/docs/danwan-client-mbt-v7/danwan-client-mbt-v7.md` 时，在主仓库根确认 `git pull --ff-only` 最新后执行一次跨仓下游接力：`bash /Users/draco/Work/danwan/client-mbt-wt/main/prompt/skill/new_antigravity_session.sh -w /Users/draco/Work/danwan/client-mbt-wt/main --model gemini-4-neon-high 'Please execute /Users/draco/Work/danwan/client-mbt-wt/main/docs/danwan-client-mbt-v7/danwan-client-mbt-v7.md'`（若本队列含任何 `已终止` 行则严禁触发下游接力，留到第 5 步报告）。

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
使用全局 skill orchestrated-task（阅读 `/Users/draco/.agents/skills/orchestrated-task/SKILL.md`）生成任务文件，然后在本 session 里作为主 agent 执行它。需求：${范围}（含队列文档中的「各项共同约定」），以其中描述的事项为任务需求。特别注意：`fluxionlab/delta`、`fluxionlab/layout`、`fluxionlab/locus`、`fluxionlab/headless` 是我们自己的框架，如果是因为上游框架原因导致问题无法解决，应该直接提出需求，我们可以修改框架来支持，不能用其他方法强行绕过。如果发现对上游框架有需求，你应该立即停止生成任务，到主仓库根队列文档 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v11/prism-v11.md`「队列」表中将 `${任务名}` 状态改为 `已终止` 并按队列文档第 0 步同步，然后使用 `Please execute /Users/draco/Work/fluxionlab/prism/main/docs/prism-v11/prism-v11.md` 作为 prompt 启动一个新的 chat，只要启动就可以结束。**使用 `/Users/draco/Work/fluxionlab/prism/main/prompt/skill/new-antigravity-session.md` 中的方法来启动新的 chat，启动参数 `-w /Users/draco/Work/fluxionlab/prism/main`。**

注意：
1. 一定使用 ${任务名} 作为任务 slug（任务文件 docs/${任务名}/${任务名}-task.md）。范围中的「本文」指队列文档 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v11/prism-v11.md`（请从该绝对路径或当次检出的 `docs/prism-v11/prism-v11.md` 读取「各项共同约定」及对应的 Q-xx 正文）。
2. 模型放置：主 agent Gemini 4 Neon / High；独立评审 Gemini 4 Neon / High；工作者 Gemini 4 Neon / High；验收者 Gemini 4 Neon / High。在 Antigravity 内派发子角色时使用 `invoke_subagent`（`TypeName: "self"`, `Model: "inherit"`，brief 中写明本任务执行目录 `${执行目录}` 以便子角色每次 `run_command` 先 `cd "${执行目录}"`），并用 `send_message` 实现同一步续用与双工问答。
3. 本任务属于队列 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v11/prism-v11.md`。生成任务文件时，在「任务」一节的「任务特定说明」里写入下面这段接力条款（原文），并在 retro.md 的运行标题之后重复一次：「本任务属于队列 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v11/prism-v11.md`。主 agent 在任何终止出口（状态头 status 为 已完成、停止尝试、不可实现 或 协议失败）写入终态总结并向用户报告之后、启动接力会话之前，必须先把 `docs/${任务名}/` 的终态记录提交落盘（执行 `git add -A docs/${任务名} && (git diff --cached --quiet || git commit -m "docs(${任务名}): record terminal status")` 并确认 `git status --porcelain` 为空；若本任务直接在 `main` 分支执行，紧接着执行 `git fetch origin && git merge --no-edit origin/main && git push origin main` 将该纯文档终态记录推送至远端，无需重跑 CI；若本任务在隔离 worktree 执行，仅当终态 status 为 `已完成` 时按第 6 条将终态记录合入并推送 `main`，当终态 status 为 `停止尝试`、`不可实现` 或 `协议失败` 时只执行 `git push -u origin ${任务名}` 保留分支与 worktree 现场，严禁将未验收通过的分支推送至 `main`）。完成上述终态记录同步后，使用 `/Users/draco/Work/fluxionlab/prism/main/prompt/skill/new-antigravity-session.md` 中的方法启动一个新的 chat（执行 `bash /Users/draco/Work/fluxionlab/prism/main/prompt/skill/new_antigravity_session.sh -w /Users/draco/Work/fluxionlab/prism/main --model gemini-4-neon-high 'Please execute /Users/draco/Work/fluxionlab/prism/main/docs/prism-v11/prism-v11.md'`），只要启动并确认输出 conversationId 就可以结束，不要自己执行队列文档。主会话中断后恢复的主 agent 到终态时同样执行本条。」
4. 生成后不要停下等待用户：立即按任务文件「主 agent」段的「首次进入」开始立项，并全程作为主 agent 运行到终态，终态后按第 3 条接力。若 docs/${任务名}/${任务名}-task.md 已经存在（上一个主会话中断），不要重新生成，按「主会话中断后的恢复」继续。
5. 生成阶段无法完成（准入分类或价值判断写不出、前置资源不满足等需要用户决定的情况）时不要向用户提问：把原因写进 docs/${任务名}/retro.md（目录不存在则创建；不要写任务文件和方案文档），到主仓库根的队列文档 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v11/prism-v11.md`「队列」表中把任务名为 ${任务名} 的一行状态改为`已终止`并按队列文档第 0 步同步改动，然后用第 3 条的方法启动 `Please execute /Users/draco/Work/fluxionlab/prism/main/docs/prism-v11/prism-v11.md`，启动即结束。重新派发时沿用同一 slug 与目录（只留下 retro.md、没有任务文件的目录不算已有任务），不改用 -v2 等新 slug。
6. 本任务在隔离 worktree `${执行目录}`（分支 `${任务名}`，从 `main` 切出）上执行，不直接改动 `main`：检查点提交推送到 `origin ${任务名}`。生成任务文件时把本条写进「任务特定说明」，并把「合入 main」作为最后一个里程碑的完成条件：工作者把最新 `origin/main` 合并进分支（`git fetch origin && git merge --no-edit origin/main`，不用 rebase；冲突按仓库规则解决，共享的台账与清单取并集），`bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`bash scripts/check-rc-cleanup.sh`、`bash scripts/test-external-app.sh` 与 `bash scripts/verify-clean-clone.sh` 通过后先 `git push -u origin ${任务名}`，再创建或转正 PR（`gh pr create --base main --head ${任务名} --fill` 或 `gh pr ready ${任务名}`），轮询确认检查已注册（`until [ "$(gh pr checks ${任务名} --json name --jq 'length' 2>/dev/null || echo 0)" -gt 0 ]; do sleep 3; done`；严禁直接 `until gh pr checks ${任务名}`，因 pending 返回退出码 8、失败返回 1 会死循环）后执行 `gh pr checks ${任务名} --watch`（确认 `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台全绿），全绿后 `gh pr merge ${任务名} --merge`（不要传 `--delete-branch` 以免 worktree 内切回 `main` 报错）；验收者在 `origin/main` 的干净克隆上核验该里程碑及三平台 CI 运行记录。终态之后、接力之前，主 agent 先执行 `git add -A docs/${任务名} && (git diff --cached --quiet || git commit -m "docs(${任务名}): record terminal status")` 并确认 `git status --porcelain` 为空；仅当终态 status 为 `已完成` 时执行 `git fetch origin && git merge --no-edit origin/main && git push origin HEAD:main`（若推送被拒则重新 `git fetch origin && git merge --no-edit origin/main` 后重试直至成功）；非 `已完成` 终态只执行 `git push -u origin ${任务名}`，严禁推送 `main`。`.deps/{delta,layout,locus,headless}` 为只读上游符号链接，严禁修改其内任何文件或无路径裸跑 `moon info`（统一运行 `bash scripts/update-mbti.sh`）。队列文档本身只在主仓库根改动，不在本 worktree 改动。
```

## 队列

来源：针对 `prism-v10` 全栈 Perceus 引用计数与长寿多窗口驻留内存专审检出的 **MoonBit `1.0` `Array::clear()` / `remove()` / `pop()` 后备缓冲 `[new_len .. capacity)` 强引用滞留导致的跨窗口 `AppCore` 整窗引用环（`[P0-PRISM-01..03]`、`[P1-PRISM-04..06]`）、静态 RC 门禁 `scripts/check-rc-cleanup.sh` 对 `Array`/`Deque` 裸 `.clear()` 放行与条目裸闭包/被动包装结构体的 3 处盲区（`G1..G3`）、`ButtonBuilder` 单行标签可选裁剪与内部排版能力及 `ViewCtx::child_ctx` 焦点场景节点自动绑定（`[P2-INFO-A01]`）**，同步升级已完成槽位释放修复的上游 `delta`/`headless` 锁定 SHA，一次性完成框架级 Perceus 内存清零与真堆多窗口稳态门禁封版。

| id | 优先级 | 状态 | 类型 | 任务名 | 依赖 | 隔离 | 范围 |
|---|---|---|---|---|---|---|---|
| Q-01 | P0 | 已修复 | 编排 | prism-perceus-array-retention-and-rc-gate-v2 | 无 | worktree | 阅读本文 Q-01 正文 |

---

### 各项共同约定

- **环境、只读边界与文档/RC 门禁铁律**：
  - 执行命令前确保 `export PATH="$HOME/.moon/bin:$PATH"`（需要 `node` 时自动纳入 `$HOME/.nvm/versions/node` 下最新 `bin`）。
  - `.deps/{delta,layout,locus,headless}` 为指向只读上游的依赖目录，**严禁**修改其内任何文件，**严禁**无包路径裸跑 `moon info` 或裸跑 `moon fmt`（统一使用 `bash scripts/update-mbti.sh`，格式化显式指定 `moon fmt ./src README.mbt.md src/guide.mbt.md` 或对应 `.mbt` 包）。
  - **框架纯粹性红线**：`fluxionlab/prism` 是跨桌面应用的通用 L3 框架，所有源码、注释、测试与文档必须完全使用通用 UI 框架术语，**绝对禁止**出现任何特定下游业务产品名或嵌入式引擎名。
  - **严格遵守 `scripts/check-docs.sh`、`scripts/check-rc-cleanup.sh` 与向后兼容铁律**：
    1. 5 份公开开发文档及 `src/`、`scripts/`、`platforms/`、`.github/` 中**绝对禁止出现任何机器私有用户主目录绝对路径**（如 `/Users/...`、`/home/...`、`C:\Users\...`）；
    2. 根包 `src/` 只暴露 `pub fn version() -> String`（`root_pub == 1`），业务构建器 API 一律放在 `@app`，线协议常量不泄漏至 `src/app/`（`app_leaks == 0`），既有公开 API 与 C-ABI 结构体二进制布局 100% 向后兼容；
    3. 凡在 `src/` 改动或新增结构体字段，必须在升级后的 `bash scripts/check-rc-cleanup.sh` v2 下保持 `violations=0 unknown=0` 且 `--self-test` 全绿；
    4. 每个实现步与每个里程碑均须运行 `bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`bash scripts/check-rc-cleanup.sh`（含 `--self-test`）、`bash scripts/test-external-app.sh` 与 `bash scripts/verify-clean-clone.sh` 零警告全绿。
- **准入分类与价值判断（无人值守必填项，按性质拆分 `A + B` 类，零 C 类）**：
  - **准入分类**：
    - **A 类（上游 `delta`/`headless` 锁定升级、`AppCore` 与全子系统 `Array`/`Deque` Perceus 槽位释放、`ButtonBuilder::{label_style, clip}` 与 `ViewCtx::child_ctx` 场景焦点绑定、以及多窗口含 `@app.text_editor` 反复建毁真进程驻留内存稳态回归）**：由 `native`/`js`/`wasm-gc` 三后端同构单测、C11 桥接测试、macOS AppKit/Metal 宿主测试、Windows Win32/IMM32 宿主测试、`test-external-app.sh`、`verify-clean-clone.sh` 及 GitHub Actions 三平台（`ubuntu-latest`、`macos-latest`、`windows-latest`）CI 直接判定。
    - **B 类（全仓确定性结构不变量——复用并强化既有 `scripts/` 门禁并输出非零分母计数）**：`scripts/check-docs.sh`、升级后的 `scripts/check-rc-cleanup.sh` v2（`G1..G3` 全量启用下 `violations=0 unknown=0` 且 `--self-test` 正反例全过）与 `scripts/audit-native-symbols.mjs`。
  - **信任基允许范围**：MoonBit `1.0` 编译器与标准库（`Array::shrink_to_fit` / `Array::release_unused`）、`clang`/`cl.exe`/`nm`/`dumpbin.exe`、POSIX/macOS Mach `mach_task_basic_info` / Linux `/proc/self/statm` 及本仓三平台门禁脚本。
  - **残余容忍**：`0`。
  - **付费外部验证上限**：`0` 美元。
  - **范围判定与降级分支**：范围严格限定于 `Q-01` 所列 4 项工程要求；无降级裁剪分支。

### Q-01 正文

- **目标**：升级已完成 Perceus 槽位释放修复的上游 `fluxionlab/delta` 与 `fluxionlab/headless` 锁定 SHA，彻底消除 `AppCore`、`FocusManager`、`UndoStack`、动态槽位与虚拟容器中因 MoonBit `1.0` `Array::clear()` / `remove()` / `pop()` 保留底层容量槽位强引用而引发的跨窗口 `AppCore` 与组件引用环滞留，将 `G1..G3` 三项规则固化进静态门禁 `scripts/check-rc-cleanup.sh` v2 并补齐真进程驻留内存多窗口 `@app.text_editor` 建毁稳态回归测试，同时补齐向后兼容的 `ButtonBuilder::{label_style, clip}` 与 `ViewCtx::child_ctx` 焦点场景绑定。
- **边界与编号要求**：
  1. **上游 `delta` 与 `headless` 锁定 SHA 同步升级（`.github/workflows/ci.yml`）**：
     - 将 `.github/workflows/ci.yml` 中 `fluxionlab/delta` 的锁定 `ref`（`#L32`）升级为 `dec716c9eaa484440bccf9867e02e0cef50c898e`，将 `fluxionlab/headless` 的锁定 `ref`（`#L53`）升级为 `8efb817aed10ddbfd89774b3b1314c1ad2e34e26`，运行 `bash scripts/ensure-deps.sh` 确认本地 `.deps/{delta,layout,locus,headless}` 与 `ci.yml` 完全对齐。
  2. **彻底切断 `AppCore` 与全部子系统的 MoonBit `1.0` Perceus `Array` 后备缓冲槽位滞留环（闭合 `[P0-PRISM-01..03]` 与 `[P1-PRISM-04..06]`）**：
     - **`[P0-PRISM-01]` `HookEntry` / `ProbeHookEntry` / `WorkspaceHookEntry` 作用域化封装与双路径擦除（`src/app/blueprint.mbt`、`src/app/session.mbt`）**：
       - 对齐 `CloseInterceptorEntry` / `ChildPopupDismissEntry` 的零滞留设计，将 `src/app/blueprint.mbt:2-18` 的三个裸闭包结构体升级为 `@delta.Scoped*` 封装：`HookEntry.cb : @delta.ScopedAction`、`ProbeHookEntry.cb : @delta.ScopedCallback[Int32, Unit]`、`WorkspaceHookEntry.cb : @delta.ScopedCell[(Int32, Int32, Int32) -> Unit]`（或 `@delta.ScopedCallback[(Int32, Int32, Int32), Unit]`，同步适配全部调用点如 `run()` / `get()`）；
       - 在 `register_pre_a11y_hook`、`register_workspace_hook`、`register_clear_hook`、`register_visual_hook`、`register_probe_hook`（`blueprint.mbt:1314-1400, 1700-1725`）中统一守卫 `if !scope.is_alive() || self.disposed { return }` 并显式绑定 `owner=scope`；在 `scope.on_cleanup` 移除钩子时**先调 `cb.clear()`**，从数组 `.remove(i)` 后立即调用统一的尾部空槽擦除辅助函数（例如 `fn[T] scrub_removed_array_tail(arr : Array[T]) -> Unit`：当 `arr.is_empty()` 或 `(arr.capacity() > 16 && arr.length() * 4 <= arr.capacity())` 时调 `arr.shrink_to_fit()`，非空时调 `arr.release_unused(placeholder=arr[0])` 擦除 `[len .. capacity)` 残留强引用）；
       - 在 `AppSession::destroy_wire`（`src/app/session.mbt:1959-1992`）中先遍历 `clear_hooks`、`visual_hooks`、`probe_hooks`、`workspace_hooks`、`pre_a11y_hooks` 逐项调用 `entry.cb.clear()`，再分别调用 `.clear()` 与 `.shrink_to_fit()`；
     - **`[P0-PRISM-02]` `FocusManager` 待派发卸载失焦回调与内部 `Array` 容器销毁收缩（`src/focus/manager.mbt`）**：
       - 在 `pending_removal_blur_callbacks` 的全部 5 处 `.clear()`（`#L422`、`#L943`、`#L957`、`#L1477`、`#L3636`）后紧跟 `.shrink_to_fit()`，确保卸载阶段暂存的 `(FocusListenerId, (FocusChangeKind) -> Unit)` 闭包在派发或取消后零槽位残留；
       - 在 `FocusManager::dispose`（`#L3540-L3638`）对 `root_children`、`trap_stack`、`global_focus_listeners`、`deferred_slot_roots` 的 `.clear()` 后一并补齐 `.shrink_to_fit()`；
     - **`[P0-PRISM-03]` `AppCore` 其余全部 `Array` 注册表在动态卸载与 `destroy_wire` 销毁时的槽位释放（`src/app/blueprint.mbt`、`src/app/facade.mbt`、`src/app/timers.mbt`、`src/app/session.mbt`）**：
       - 在 `AppSession::destroy_wire`（`src/app/session.mbt:1959-1996`）中对 `editors`、`overlay_layers`、`scroll_views`、`tooltips`、`virtual_containers`、`close_interceptors`、`child_popup_dismiss_handlers`、`user_timers`、`lifecycle_requests`、`captured_pointer_ids` 的每一次 `.clear()` 紧跟 `.shrink_to_fit()`（并在 `drain_lifecycle_requests` `#L2132` 及 `emit_lifecycle_request` 排空至空时同步 `shrink_to_fit()`）；
       - 在长寿窗口运行期动态 `.remove(...)` 的全部点位——包括 `editors`、`overlay_layers`、`scroll_views`、`tooltips`、`virtual_containers`、`close_interceptors`、`child_popup_dismiss_handlers` 的组件 `on_cleanup` 移除分支，以及 `src/app/timers.mbt:216,311,330,386,409` 的 `user_timers.remove(...)` 与 `prune_captured_pointers`——统一调用 `scrub_removed_array_tail(...)`，确保已卸载的 `RegisteredEditor -> TextEditorView`、`OverlayLayer`、`ScrollView`、`Tooltip` 绝不被宿主数组尾部空槽强持有；
     - **`[P1-PRISM-04..06]` 动态槽位树、文本撤销栈、虚拟表/列表/树与列表焦点绑定的 `Array` 槽位清零**：
       - `src/app/dynamic_slots.mbt:421,476,508,581`（`TreeSlotNode::Group(children)` 的 `.remove` / `.clear`）与 `src/app/blueprint.mbt:2484`（`BoxBuilder` `on_cleanup` 的 `child_a11y_groups.clear()`）：补齐 `scrub_removed_array_tail` / `.shrink_to_fit()`；
       - `src/editor/undo.mbt:20-26, 63, 68-75, 89, 103-121, 133, 149`（`@editor.UndoStack`）与 `src/editor/view.mbt`：鉴于 `UndoStack::record` 存在连续输入原地覆写（`self.undo[top_idx] = ...`）与 `self.undo_head` 惰性滑窗前缀（**不可**套用 `placeholder=arr[0]`），定义零捕获静态空哑元 `empty_undo_entry`（`before_text: ""`, `after_text: ""`）——每次 `self.undo_head` 递增淘汰旧记录时立即写入 `self.undo[old_head] = empty_undo_entry` 释放前缀历史全文 `String`，在 `self.undo.pop()` / `self.redo.pop()` 后当数组为空或稀疏时重置/`shrink_to_fit()`、非空时调用 `release_unused(placeholder=empty_undo_entry)`，并在 `self.redo.clear()` 与 `UndoStack::clear()` 后紧跟 `.shrink_to_fit()`；`TextEditorView` 销毁清理 `selection_nodes` / `ime_underline_nodes` / `pointer_listeners` 时同步 `.shrink_to_fit()`；
       - `src/virtual/virtual_table.mbt:674-677`、`src/virtual/virtual_list.mbt`、`src/virtual/virtual_tree.mbt`、`src/focus/list_binding.mbt:278,288,293,303,557` 以及 `src/a11y/tree.mbt:1653,1662`、`src/shell/menu.mbt:1304,1313,1318`、`src/focus/handles.mbt:349`：`VirtualTable` `on_cleanup` 对 `header_cell_layouts`、`header_cell_scenes`、`column_width_atoms`、`columns` 的 `.clear()` 后紧跟 `.shrink_to_fit()`；核查 `VirtualList`（`items_mirror`、`keys`）与 `VirtualTree`（`root_keys`）在 `on_cleanup`/`dispose` 中重置为 `[]` 并在原地截断/移除后擦除尾部业务对象 `T`/`K` 槽位；鉴于 `ListBindingState.keys` 的 `SetAt` 分支存在 `state.keys[index] = k` 原地覆写，对 `#L278, 293, 303, 557` 全部 4 处 `.clear()` 直接紧跟 `.shrink_to_fit()`（`RemoveAt` 在为空或稀疏时 `shrink_to_fit()`，避免使用可能被 `SetAt(0)` 覆写的旧 `placeholder`）；顺手在 `A11yTree::dispose`、`MenuBar::dispose` 与 `SlotPool::clear`（容器本身销毁处）补齐纯值缓冲 `.shrink_to_fit()`。
  3. **`ButtonBuilder::{label_style, clip}`、`A11yTree::scene_node` 只读查询，以及 `ViewCtx::child_ctx` 焦点场景节点自动绑定（闭合单行紧凑按钮防溢出、几何审计关联与 `[P2-INFO-A01]`）**：
     - 在 `src/app/blueprint.mbt` `ButtonBuilder` 上新增两个 100% 向后兼容的 `-> Unit` 级联方法：
       1. `pub fn ButtonBuilder::label_style(self : ButtonBuilder, s : @layout.BoxStyle) -> Unit`：转发设置内部 `self.label_builder.style(s)`，使固定窄宽单行 `TextWrap::NoWrap` 按钮可显式声明 `min_width(px(0.0)) + max_width(percent(1.0)) + overflow(Hidden)` 而不被 Flexbox 默认 `min-width: auto` 撑出按钮右边界；
       2. `pub fn ButtonBuilder::clip(self : ButtonBuilder, enabled : Bool) -> Unit`（默认 `false`，既有渲染与命中测试 100% 不变）：鉴于 `@seam.apply_layout_patches` 只更新 `scene_node` 的 `rect` 而不重跑 `scene.bind_visual`、且无布局补丁帧上 `hover`/`pressed` 重跑 `bind_visual` 又会覆写 `NodeVisual`，**必须双路径协同维护同一 `desired_button_clip(scene, scene_node, clip_enabled_ref.val, radii_ref.val)`**（当 `clip_enabled` 为真且 `scene.rect(scene_node)` 宽高均 `> 0.0` 时，按 `!radii.is_zero()` 返回 `ClipShape::rounded_rect` 或 `ClipShape::rect(0.0, 0.0, w, h)`，否则返回 `ClipShape::none()`）：① `ButtonBuilder::install_visual_binding` 的 `scene.bind_visual` 闭包统一传入 `clip=desired_button_clip(...)`，确保 `hover`/`pressed`/`disabled`/`radii`/颜色更新绝不冲掉当前裁剪框；② 当启用 `clip(true)` 时通过绑定按钮 `scope` 的布局后视觉同步钩子（严格遵守 `G1..G2` 使用 `@delta.ScopedAction` 并在卸载与 `destroy_wire` 时擦除槽位）在 `AppSession::render_frame_wire` 布局补丁应用后同步刷新 `scene_node` 的 `NodeVisual.clip`；单测须同时覆盖 Frame 0 未悬停首帧裁剪生效、视口缩放刷新裁剪框尺寸、以及无布局变动的空闲帧 `Enter`/`Down` 悬停按压不丢失 `ClipShape`；
     - 在 `src/a11y/tree.mbt` 新增零破坏只读访问器 `pub fn A11yTree::scene_node(self : A11yTree, id : A11yNodeId) -> @locus.SceneNodeId?`（节点存活且关联有效 `scene_node` 时返回 `Some(sn)`，否则返回 `None`），供无障碍语义节点与 `SceneGraph` 几何测试精确双向反查；
     - 在 `src/app/facade.mbt:741-745` `ViewCtx::child_ctx` 创建子焦点容器 `next_focus_parent` 后，当 `scene_parent.is_valid()` 时自动调用 `ignore(self.core.focus.set_scene_node(next_focus_parent, Some(scene_parent)))`（闭合 `[P2-INFO-A01]`）；**与此同时**，在 `src/focus/manager.mbt:1092-1106` `FocusManager::find_by_scene_node` 中，当同一 `SceneNodeId` 同时绑定了可聚焦节点（`entry.focusable == true`）与 `child_ctx` 创建的被动分组节点（`entry.focusable == false`）时，**必须优先返回 `entry.focusable == true` 的首个存活节点**（仅当不存在 `focusable == true` 匹配节点时才回退返回被动分组节点），防止低槽位被动组遮蔽 `BoxBuilder::focusable(true)` 等宿主节点；补充单测验证两项契约。
  4. **静态 RC 门禁 `scripts/check-rc-cleanup.sh` v2 升级（`G1..G3`）+ 真进程驻留内存多窗口 `@app.text_editor` 建毁稳态回归测试**：
     - **升级 `scripts/check-rc-cleanup.sh`（严守零硬编码结构体白名单，保持 `violations=0 unknown=0`）**：
       - **`G1`（`Array` / `Deque` 严禁仅凭裸 `.clear()` 判绿）**：在 `isFieldClearedInCode`（`#L1059-L1135`）中将 `Array` 与 `Deque` 从 `Map` / `SlotPool` 分支拆出——对 `Array` 或 `Deque`（含 `Ref[Array[...]]` / `Ref[Deque[...]]`）字段，仅有 `${target}.clear()` 而无同清理执行单元内的 `${target}.shrink_to_fit()` **必须判定为未清理（`[VIOLATION]`）**；合法清理仅接受：① 可重绑定字段（`mut` 或 `Ref[...]`）重赋空容器（`${target} = []` / `Array::new()` / `Deque::new()`，或可选类型 `= None`）；② 同一清理单元（`on_cleanup` 展开单元或 `dispose`/`destroy_wire` 展开单元）内**同时**执行 `${target}.clear()` 与 `${target}.shrink_to_fit()`；
       - **`G2`（`Array` / `Deque` 承载的 `container-owned-entry` 严禁持有裸不可变闭包）**：对由 `Array` 或 `Deque` 容器字段持有的非 `pub` `container-owned-entry` 结构体（如 `HookEntry`、`ProbeHookEntry`、`WorkspaceHookEntry`、`CloseInterceptorEntry`、`ChildPopupDismissEntry`、`RegisteredEditor`、`RegisteredVirtualSync`、`UserTimerEntry`），若该条目结构体含有不可变裸箭头闭包字段或不可变非 `@delta.Scoped*` 闭包枚举字段，直接判 `[VIOLATION]`（要求必须采用 `@delta.Scoped*`、可变 `Option` 或 `Ref[Option]`；而仅由 `Map` 或 `SlotPool` 持有的条目如 `DropTargetEntry`、`FocusListenerEntry` 因容器删除即写 `None` 不误报）；
       - **`G3`（非 `pub` 被动包装条目结构体的传递闭包传播——严格按 `entryOwners.has(s.name)` 门控入审）**：在 `4c` `while (containerChanged)` 不动点发现循环中，对无 `OwnerScope`、无自有 `dispose`/`destroy_wire`/`clear_roots` 且不创建根 `Runtime` 的非 `pub` 被动包装结构体（如 `RegisteredOverlayLayer`、`RegisteredScrollView`、`RegisteredTooltip`），若其非可选非集合字段持有本包 `closureHoldingStructs` 或跨包 `publicClosureStructs`，先将其加入 `closureHoldingStructs`（以便持有 `Array[RegisteredOverlayLayer]` 等集合字段的宿主容器自动匹配并登记 `entryOwners` 与 `containerEntryFields`）；**不动点收敛后，仅当 `entryOwners.has(s.name) == true`（即该被动包装结构体确实作为某个集合字段的元素类型出现）时才将其并入 `auditStructNames`**（随后由既有 `#L1808` 分支自然归入 `deferredEntries` 审计，严禁把无集合宿主的顶层单例包装如 `SpineRegistry` 或局部栈值如 `ReconcileBatchScheduler`、`ViewCtx`、`TimerHandle`、`BoxBuilder`、`WindowSlot` 误推入 `deferredEntries` 引发 `unknown > 0`）；
       - **扩充 `bash scripts/check-rc-cleanup.sh --self-test`**：同步更新既有自检夹具（含在 `neg3_cross_file_partial_dispose` 中补齐 `m.hooks.shrink_to_fit()` 保持其跨文件漏清 `cb2` 的单一测试职责），并为 `G1`（裸 `Array::clear()` 必败、`.clear() + .shrink_to_fit()` 必过）、`G2`（`Array[RawHookEntry]` 含裸不可变 `cb : () -> Unit` 必败、改 `@delta.ScopedAction` 必过）与 `G3`（`Array[PassiveWrapper]` 包装跨包 `pub` 闭包组件漏 `shrink_to_fit()` 必败，同时顶层非集合 `SingletonWrapper` 持有跨包 `pub` 闭包组件不误报 `unknown`）各新增独立正反例自检；
     - **多窗口含 `@app.text_editor` 反复建毁真堆/驻留内存稳态回归测试**：
       - 在 `src/app/` 新增同构多窗口耐久测试：在单个共享 `DesktopRuntime` 上循环建毁 `>= 120` 个同时挂载带 `a11y_id` 的 `@app.text_editor`（覆盖 `pre_a11y_hooks` 与 `UndoStack`）、`OverlayLayer`、`ScrollView`、`Tooltip`、`SplitPane`、`VirtualList`、`ButtonBuilder(..clip(true))` 与动态槽位的窗口，驱动输入、IME 组字、撤销重做、焦点移除与帧提交后销毁，断言每轮销毁后调度器与各子系统严格归零；
       - 在 `platforms/c11/test_bridge.c` 与 `platforms/macos/test_macos_host.m` 中新增真进程驻留内存（RSS / `mach_task_basic_info.resident_size`）稳态耐久测试：预热 20 轮后，分 4 段（每段 40 轮，共 160 轮）反复创建、交互渲染并彻底关闭挂载含 `@app.text_editor` 根视图的窗口，断言 4 段总驻留增长 `< 8 MiB` 且不出现连续 4 段每段 `> 1.5 MiB` 的单调爬坡（彻底封死跨窗口 `AppCore` 线性驻留泄漏）。
- **验收约束与价值判断**：完全遵循上文「各项共同约定」；最后里程碑须通过本地全套五道门禁（`ci.sh`、`check-docs.sh`、`check-rc-cleanup.sh` 含 `--self-test`、`test-external-app.sh`、`verify-clean-clone.sh`）及 GitHub PR 三平台 CI 全绿后合入 `main`。
