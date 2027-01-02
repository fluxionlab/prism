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

0. 在主仓库根执行 `git pull --ff-only`，然后读本文开头 `status` 与「队列」表。本文的每次改动在标记后立即同步。下文的「同步」指：在主仓库根执行 `git add docs/prism-v12/prism-v12.md && (git diff --cached --quiet || git commit -m "queue(prism-v12): sync status") && git push origin main`；推送被拒绝时 `git pull --ff-only`，从第 0 步重新执行一次。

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

4. 如果完成第 2、3 步后，表中已经没有 `未修复` 也没有 `修复中` 的行：将本文开头 `status` 改为 `已完成`，同步。同步成功后，仅当「队列」表中**全部行状态均为 `已修复`**（零 `已终止` 行）且本机存在下游队列 `/Users/draco/Work/danwan/client-mbt-wt/main/docs/danwan-client-mbt-v8/danwan-client-mbt-v8.md` 时，在主仓库根确认 `git pull --ff-only` 最新后执行一次跨仓下游接力：`bash /Users/draco/Work/danwan/client-mbt-wt/main/prompt/skill/new_antigravity_session.sh -w /Users/draco/Work/danwan/client-mbt-wt/main --model gemini-4-neon-high 'Please execute /Users/draco/Work/danwan/client-mbt-wt/main/docs/danwan-client-mbt-v8/danwan-client-mbt-v8.md'`（若本队列含任何 `已终止` 行则严禁触发下游接力，留到第 5 步报告）。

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
使用全局 skill orchestrated-task（阅读 `/Users/draco/.agents/skills/orchestrated-task/SKILL.md`）生成任务文件，然后在本 session 里作为主 agent 执行它。需求：${范围}（含队列文档中的「各项共同约定」），以其中描述的事项为任务需求。特别注意：`fluxionlab/delta`、`fluxionlab/layout`、`fluxionlab/locus`、`fluxionlab/headless` 是我们自己的框架，如果是因为上游框架原因导致问题无法解决，应该直接提出需求，我们可以修改框架来支持，不能用其他方法强行绕过。如果发现对上游框架有需求，你应该立即停止生成任务，到主仓库根队列文档 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v12/prism-v12.md`「队列」表中将 `${任务名}` 状态改为 `已终止` 并按队列文档第 0 步同步，然后使用 `Please execute /Users/draco/Work/fluxionlab/prism/main/docs/prism-v12/prism-v12.md` 作为 prompt 启动一个新的 chat，只要启动就可以结束。**使用 `/Users/draco/Work/fluxionlab/prism/main/prompt/skill/new-antigravity-session.md` 中的方法来启动新的 chat，启动参数 `-w /Users/draco/Work/fluxionlab/prism/main`。**

注意：
1. 一定使用 ${任务名} 作为任务 slug（任务文件 docs/${任务名}/${任务名}-task.md）。范围中的「本文」指队列文档 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v12/prism-v12.md`（请从该绝对路径或当次检出的 `docs/prism-v12/prism-v12.md` 读取「各项共同约定」及对应的 Q-xx 正文）。
2. 模型放置：主 agent Gemini 4 Neon / High；独立评审 Gemini 4 Neon / High；工作者 Gemini 4 Neon / High；验收者 Gemini 4 Neon / High。在 Antigravity 内派发子角色时使用 `invoke_subagent`（`TypeName: "self"`, `Model: "inherit"`，brief 中写明本任务执行目录 `${执行目录}` 以便子角色每次 `run_command` 先 `cd "${执行目录}"`），并用 `send_message` 实现同一步续用与双工问答。
3. 本任务属于队列 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v12/prism-v12.md`。生成任务文件时，在「任务」一节的「任务特定说明」里写入下面这段接力条款（原文），并在 retro.md 的运行标题之后重复一次：「本任务属于队列 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v12/prism-v12.md`。主 agent 在任何终止出口（状态头 status 为 已完成、停止尝试、不可实现 或 协议失败）写入终态总结并向用户报告之后、启动接力会话之前，必须先把 `docs/${任务名}/` 的终态记录提交落盘（执行 `git add -A docs/${任务名} && (git diff --cached --quiet || git commit -m "docs(${任务名}): record terminal status")` 并确认 `git status --porcelain` 为空；若本任务直接在 `main` 分支执行，紧接着执行 `git fetch origin && git merge --no-edit origin/main && git push origin main` 将该纯文档终态记录推送至远端，无需重跑 CI；若本任务在隔离 worktree 执行，仅当终态 status 为 `已完成` 时按第 6 条将终态记录合入并推送 `main`，当终态 status 为 `停止尝试`、`不可实现` 或 `协议失败` 时只执行 `git push -u origin ${任务名}` 保留分支与 worktree 现场，严禁将未验收通过的分支推送至 `main`）。完成上述终态记录同步后，使用 `/Users/draco/Work/fluxionlab/prism/main/prompt/skill/new-antigravity-session.md` 中的方法启动一个新的 chat（执行 `bash /Users/draco/Work/fluxionlab/prism/main/prompt/skill/new_antigravity_session.sh -w /Users/draco/Work/fluxionlab/prism/main --model gemini-4-neon-high 'Please execute /Users/draco/Work/fluxionlab/prism/main/docs/prism-v12/prism-v12.md'`），只要启动并确认输出 conversationId 就可以结束，不要自己执行队列文档。主会话中断后恢复的主 agent 到终态时同样执行本条。」
4. 生成后不要停下等待用户：立即按任务文件「主 agent」段的「首次进入」开始立项，并全程作为主 agent 运行到终态，终态后按第 3 条接力。若 docs/${任务名}/${任务名}-task.md 已经存在（上一个主会话中断），不要重新生成，按「主会话中断后的恢复」继续。
5. 生成阶段无法完成（准入分类或价值判断写不出、前置资源不满足等需要用户决定的情况）时不要向用户提问：把原因写进 docs/${任务名}/retro.md（目录不存在则创建；不要写任务文件和方案文档），到主仓库根的队列文档 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v12/prism-v12.md`「队列」表中把任务名为 ${任务名} 的一行状态改为`已终止`并按队列文档第 0 步同步改动，然后用第 3 条的方法启动 `Please execute /Users/draco/Work/fluxionlab/prism/main/docs/prism-v12/prism-v12.md`，启动即结束。重新派发时沿用同一 slug 与目录（只留下 retro.md、没有任务文件的目录不算已有任务），不改用 -v2 等新 slug。
6. 本任务在隔离 worktree `${执行目录}`（分支 `${任务名}`，从 `main` 切出）上执行，不直接改动 `main`：检查点提交推送到 `origin ${任务名}`。生成任务文件时把本条写进「任务特定说明」，并把「合入 main」作为最后一个里程碑的完成条件：工作者把最新 `origin/main` 合并进分支（`git fetch origin && git merge --no-edit origin/main`，不用 rebase；冲突按仓库规则解决，共享的台账与清单取并集），`bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`bash scripts/check-rc-cleanup.sh`、`bash scripts/test-external-app.sh` 与 `bash scripts/verify-clean-clone.sh` 通过后先 `git push -u origin ${任务名}`，再创建或转正 PR（`gh pr create --base main --head ${任务名} --fill` 或 `gh pr ready ${任务名}`），轮询确认检查已注册（`until [ "$(gh pr checks ${任务名} --json name --jq 'length' 2>/dev/null || echo 0)" -gt 0 ]; do sleep 3; done`；严禁直接 `until gh pr checks ${任务名}`，因 pending 返回退出码 8、失败返回 1 会死循环）后执行 `gh pr checks ${任务名} --watch`（确认 `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台全绿），全绿后 `gh pr merge ${任务名} --merge`（不要传 `--delete-branch` 以免 worktree 内切回 `main` 报错）；验收者在 `origin/main` 的干净克隆上核验该里程碑及三平台 CI 运行记录。终态之后、接力之前，主 agent 先执行 `git add -A docs/${任务名} && (git diff --cached --quiet || git commit -m "docs(${任务名}): record terminal status")` 并确认 `git status --porcelain` 为空；仅当终态 status 为 `已完成` 时执行 `git fetch origin && git merge --no-edit origin/main && git push origin HEAD:main`（若推送被拒则重新 `git fetch origin && git merge --no-edit origin/main` 后重试直至成功）；非 `已完成` 终态只执行 `git push -u origin ${任务名}`，严禁推送 `main`。`.deps/{delta,layout,locus,headless}` 为只读上游符号链接，严禁修改其内任何文件或无路径裸跑 `moon info`（统一运行 `bash scripts/update-mbti.sh`）。队列文档本身只在主仓库根改动，不在本 worktree 改动。
```

## 队列

来源：针对 `prism-v11` 合入后四路独立终审检出的唯一上游与静态脚本收边项——**同步已完成最后 4 处派生集合尾部槽位擦除的上游 `delta`（`8f9c0c3b`）与 `headless`（`4fa3d376`）锁定 SHA、堵住静态门禁 `scripts/check-rc-cleanup.sh` v2 的 3 类防绕过盲区（`[Stack-P1-02]`：同接收者配对 `G1`、嵌套泛型容器与 `@delta.Scoped*`/二跳闭包枚举 `G2`、可选包装字段与跨包传递持闭包 `pub struct` `G3`）并刷新公开文档中的门禁测试规模数字（`[Stack-P2-02]`）**，在保持 `src/` 运行时与 `59/59` C-ABI 零改动的极低风险前提下完成 L3 框架封版。

| id | 优先级 | 状态 | 类型 | 任务名 | 依赖 | 隔离 | 范围 |
|---|---|---|---|---|---|---|---|
| Q-01 | P0 | 已修复 | 编排 | prism-rc-gate-v2-hardening-and-delta-pin-sync | 无 | worktree | 阅读本文 Q-01 正文 |

---

### 各项共同约定

- **环境、只读边界与文档/RC 门禁铁律**：
  - 执行命令前确保 `export PATH="$HOME/.moon/bin:$PATH"`（需要 `node` 时自动纳入 `$HOME/.nvm/versions/node` 下最新 `bin`）。
  - `.deps/{delta,layout,locus,headless}` 为指向只读上游的依赖目录，**严禁**修改其内任何文件，**严禁**无包路径裸跑 `moon info` 或裸跑 `moon fmt`（统一使用 `bash scripts/update-mbti.sh`，格式化显式指定 `moon fmt ./src README.mbt.md src/guide.mbt.md`）。
  - **框架纯粹性红线**：`fluxionlab/prism` 是跨桌面应用的通用 L3 框架，所有源码、注释、测试与文档必须完全使用通用 UI 框架术语，**绝对禁止**出现任何特定下游业务产品名或嵌入式引擎名。
  - **严格遵守 `scripts/check-docs.sh`、`scripts/check-rc-cleanup.sh` 与向后兼容铁律**：
    1. 5 份公开开发文档及 `src/`、`scripts/`、`platforms/`、`.github/` 中**绝对禁止出现任何机器私有用户主目录绝对路径**（如 `/Users/...`、`/home/...`、`C:\Users\...`），且修改 `README.mbt.md` 时必须保持与 `src/README.mbt.md` 字节级一致；
    2. 本任务**不改动** `src/` 下任何 `.mbt` 运行时代码或 `platforms/` 原生宿主代码（除非升级后的 `check-rc-cleanup.sh` v2.1 在现有 `src/` 中意外检出真实违例；经前置核查当前 `src/` 42 个生产文件应为 `violations=0 unknown=0`），根包 `root_pub == 1`、`app_leaks == 0`、`59/59` C-ABI 导出符号 100% 不变；
    3. 每个实现步与每个里程碑均须运行 `bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`bash scripts/check-rc-cleanup.sh --self-test && bash scripts/check-rc-cleanup.sh`、`bash scripts/test-external-app.sh` 与 `bash scripts/verify-clean-clone.sh` 零警告全绿。
- **准入分类与价值判断（无人值守必填项，按性质拆分 `A + B` 类，零 C 类）**：
  - **准入分类**：
    - **A 类（上游 `delta`/`headless` 锁定升级与三后端同构/三平台原生宿主全量回归、`check-rc-cleanup.sh --self-test` 全部正反例夹具）**：由 `scripts/ci.sh`、`check-rc-cleanup.sh --self-test`、`test-external-app.sh`、`verify-clean-clone.sh` 及 GitHub Actions 三平台（`ubuntu-latest`、`macos-latest`、`windows-latest`）CI 直接判定。
    - **B 类（全仓确定性结构不变量——输出非零分母计数）**：升级后的 `scripts/check-rc-cleanup.sh` v2.1（零硬编码结构体白名单下 `files=42, violations=0, unknown=0`）、`scripts/check-docs.sh`（`docs=5, root_pub=1, app_leaks=0`）与 `scripts/audit-native-symbols.mjs`（`moonbit_init=1, exported=59/59`）。
  - **信任基允许范围**：MoonBit `1.0` 编译器与标准库、Node.js、`clang`/`cl.exe`/`nm`/`dumpbin.exe` 及本仓三平台门禁脚本。
  - **残余容忍**：`0`。
  - **付费外部验证上限**：`0` 美元。
  - **范围判定与降级分支**：范围严格限定于 `Q-01` 所列 3 项要求；无降级裁剪分支。

### Q-01 正文

- **目标**：同步升级已完成最后 4 处派生集合尾部槽位擦除的上游 `fluxionlab/delta` 与 `fluxionlab/headless` 锁定 SHA，彻底堵住 `scripts/check-rc-cleanup.sh` v2 在同接收者配对（`G1`）、嵌套泛型容器与间接/`@delta.Scoped*` 闭包枚举（`G2`）、可选包装字段与跨包传递持闭包 `pub struct`（`G3`）上的 3 类静态审计绕过盲区，并同步刷新公开开发文档中的门禁与测试计数快照。
- **边界与编号要求**：
  1. **上游 `delta` 与 `headless` 锁定 SHA 同步升级（`.github/workflows/ci.yml`）**：
     - 将 `.github/workflows/ci.yml` 中 `fluxionlab/delta` 的锁定 `ref`（`#L32`）升级为 `8f9c0c3b87becc9a44f4f33887925f31508796d1`，将 `fluxionlab/headless` 的锁定 `ref`（`#L53`）升级为 `4fa3d376d356329b16a87aff033698e76258a66f`，运行 `bash scripts/ensure-deps.sh` 确认本地 `.deps/{delta,layout,locus,headless}` 与 `ci.yml` 完全对齐。
  2. **静态 RC 门禁 `scripts/check-rc-cleanup.sh` v2.1 判别力加固（闭合 `[Stack-P1-02]`，严守零硬编码结构体名白名单且全仓保持 `violations=0 unknown=0`）**：
     - **加固 `G1`（严格同接收者配对 `.clear()` + `.shrink_to_fit()`，堵死 `boundVars == null` 裸同名回退与跨接收者串台，`scripts/check-rc-cleanup.sh:403-414, 1049-1051, 1105-1166, 1368-1386, 1690-1770`）**：
       - 移除 `inspectFieldClearanceInCode`（`#L1049-L1051`）中 `boundVars == null` 时的 `allowDotField ? [fname] : []` 裸字段名回退（改为 `new Set(boundVars ? [...boundVars] : [])`），并在 `extractStructFieldBindings`（`#L403-L414`）中仅当函数确实构造了目标结构体字面量（或通过参数传递明确绑定了该结构体字段）时才接受绑定的局部容器变量 `<var>`，彻底堵死在 `dispose(self)` 内声明无关同名局部变量 `let hooks = []; hooks.clear(); hooks.shrink_to_fit()` 蒙混过关的后门；
       - 在 `inspectFieldClearanceInCode`、`collectReachableCalleesFromCode` 与 `isFieldClearedInUnitGroup` 中**按归一化后的具体目标接收者表达式分组追踪**（将 `self.hooks`、`w.hooks`、`other.hooks`、绑定局部变量 `hooks_var` 分别归桶，且跨辅助函数调用如 `w.dq.clear(); shrink_dq_helper(w)` 时按调用点实参→被调形参映射将 `widget.dq` 归一化回调用方接收者 `w.dq`，同时拒绝 `shrink_dq_helper(other)`）：要求**同一归一化接收者**既匹配 `.clear()` 又匹配 `.shrink_to_fit()`；
       - 对条件分支精确区分两类情况：① 含 `else` 的互斥分支 `if ... { ... } else { ... }` 要求两侧非 `abort`/`panic` 分支各自独立完成同一接收者清理（拒收 `if c { R.clear() } else { R.shrink_to_fit() }` 分拆及单侧漏清）；② 无 `else` 的单侧守卫 `if <cond> { ... }` 放行幂等析构与非空守卫（如 `!<self_or_holder>.disposed`、`!<R>.is_empty()`、`<R>.length() > 0`、`<R>.capacity() > 0`，确保 `AppSession::destroy_wire` 的顶层 `if !self.disposed { ... }` 及合法非空守卫 100% 零误报），拒收任意无关业务布尔条件（如 `if flag { R.clear(); R.shrink_to_fit() }`）；
     - **加固 `G2`（嵌套泛型容器内层 `Array`/`Deque` 识别与 `@delta.Scoped*`/多跳闭包枚举不动点识别，`scripts/check-rc-cleanup.sh:434, 509-528, 1236, 1443-1450, 2033-2036`）**：
       - 新增泛型参数递归扫描辅助函数（如 `typeContainsArrayOrDequeOf(rawType, entryTypeRe)`）：当宿主容器字段为嵌套集合（如 `Map[Int, Array[RawEntry]]`、`Ref[Map[K, Deque[RawEntry]]]`、`Array[Array[RawEntry]]`）时，同样识别出 `RawEntry` 被内层 `Array` 或 `Deque` 承载并触发 `G2` 检查（禁止 `RawEntry` 持有不可变裸箭头闭包或不可变非 `@delta.Scoped*` 闭包枚举字段；同时外层 `Map[...]` 本身的 `G1` 清理仍按外层 `Map` 规则判定，不误要求对 `Map` 调 `.shrink_to_fit()`）；
       - 将 `closureEnums` 变体识别升级为不动点迭代（并在不动点收敛后统一统计 `totalClosureEnums` 保证输出计数准确）：除变体载荷直接含 `->` 外，凡变体载荷含 `@delta.ScopedAction` / `@delta.ScopedCallback[...]` / `@delta.ScopedCell[...]`（包裹函数或闭包枚举）或引用本包/跨包已知 `closureEnums` 及 `closureHoldingStructs` 的二跳/多跳变体，一律标记 `variant.hasClosure = true`（确保含此类变体的枚举被纳入 `closureEnums` 强制清理，且二跳闭包变体绝不被误判为 `nonClosureVariants` 合法重置目标）；
     - **加固 `G3`（覆盖可选包装字段 `T?` / `Option[T]` / `Ref[T?]`，以及 `Pass 0` 跨包传递持闭包 `pub struct` 导出，`scripts/check-rc-cleanup.sh:1465-1635`）**：
       - 在 `G3` 非 `pub` 被动包装结构体字段扫描中，移除对 `T?`、`Option[T]` 及 `Ref[T?]` 的跳过（剥离 `Option[...]` / `?` / `Ref[...]` 外壳后检查内层类型是否命中本包 `closureHoldingStructs` 或跨包 `publicClosureStructs`），使 `priv struct OptWrappedOverlay { id : Int; layer : @widgets.OverlayLayer? }` 放入 `Array[OptWrappedOverlay]` 时同样纳入 `closureHoldingStructs` 并受 `G1` 约束；
       - 升级 `Pass 0` 跨包 `publicClosureStructs` 为不动点导出：除直接含闭包字段的 `pub struct` 外，凡不拥有根 `@delta.Runtime`（`!ownsRootDeltaRuntime(s)`，排除 `DesktopRuntime` 等根运行时协调器）且自身位于包内被审计闭包持有集（即直接持闭包或通过集合字段/被动包装字段持有闭包条目，如 `@shell.DropRouter` 通过 `targets : Map[Int32, DropTargetEntry]` 间接持闭包；注意无闭包字段且仅持有私有 `core : AppCore` 的根窗口会话 `AppSession` 不误导出，从而绝不误伤顶层 `SpineRegistry` 或 `DesktopRuntime.slots : Array[WindowSlot]`）的 `pub struct`，一并导出至 `publicClosureStructs`；保持 `entryOwners.has(s.name)` 入审门控，确保全仓 42 个生产文件 `RC_CLEANUP_PASS violations=0 unknown=0`；
     - **扩充 `bash scripts/check-rc-cleanup.sh --self-test`**：为上述防绕过规则各新增独立负向/正向自检夹具（① 跨接收者 `hooks.clear() + other.hooks.shrink_to_fit()` 与 `dispose` 内无关同名局部变量 `let hooks = []; hooks.clear(); hooks.shrink_to_fit()` 及任意业务单侧 `if flag { ... }` 必拒，而 `if !self.disposed { ... }` 与跨辅助函数形参重命名 `w.dq.clear(); shrink_dq_helper(w)` 必过；② `Map[Int, Array[RawEntry]]` 含裸不可变闭包必拒；③ 含 `@delta.ScopedAction` 或二跳闭包枚举变体的枚举漏清理/重置为二跳变体必拒；④ `Array[OptWrappedOverlay]` 可选字段包装漏 `shrink_to_fit()` 必拒；⑤ 跨包 `Array[WrappedDropRouter]` 包装间接持闭包 `pub struct` 漏 `shrink_to_fit()` 必拒），自检 `cases >= 36` 全绿且 `temp_cleaned=1`。
  3. **公开开发文档测试、门禁计数与上游锁定快照同步（闭合 `[Stack-P2-02]`）**：
     - 在 `docs/agent-project-profile.md`（`#L75-L86`）、`src/guide.mbt.md`（`#L325-L340`）与 `docs/desktop-architecture-overview.md`（`#L31-L35, #L184, #L214-L229`，保留历史 CI 运行快照表并标注历史运行说明）中，将旧版上游锁定 SHA、门禁与测试规模数字同步刷新为当前真实基线（`delta` `8f9c0c3b...`、`headless` `4fa3d376...`、`native 393/393`、`js 387/387`、`wasm-gc 387/387`、`check-rc-cleanup.sh` 最新 `--self-test` 用例数与 `files=42 audited_structs=38 closure_enums=2`、C11 `55` 项、macOS `126` 项、Windows `91` 项），运行 `moon test --target js README.mbt.md src/guide.mbt.md` 与 `bash scripts/check-docs.sh` 确认文档测试与链接门禁 100% 通过。
- **验收约束与价值判断**：完全遵循上文「各项共同约定」；最后里程碑须通过本地全套五道门禁（`ci.sh`、`check-docs.sh`、`check-rc-cleanup.sh --self-test && check-rc-cleanup.sh`、`test-external-app.sh`、`verify-clean-clone.sh`）及 GitHub PR 三平台 CI 全绿后合入 `main`。
