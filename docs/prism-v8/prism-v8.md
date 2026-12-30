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

0. 在主仓库根执行 `git pull --ff-only`，然后读本文开头 `status` 与「队列」表。本文的每次改动在标记后立即同步。下文的「同步」指：在主仓库根执行 `git add docs/prism-v8/prism-v8.md && (git diff --cached --quiet || git commit -m "queue(prism-v8): sync status") && git push origin main`；推送被拒绝时 `git pull --ff-only`，从第 0 步重新执行一次。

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

4. 如果完成第 2、3 步后，表中已经没有 `未修复` 也没有 `修复中` 的行：将本文开头 `status` 改为 `已完成`，同步。同步成功后，仅当「队列」表中**全部行状态均为 `已修复`**（零 `已终止` 行）且本机存在下游队列 `/Users/draco/Work/danwan/client-mbt-wt/main/docs/danwan-client-mbt-v4/danwan-client-mbt-v4.md` 时，在主仓库根确认 `git pull --ff-only` 最新后执行一次跨仓下游接力：`bash /Users/draco/Work/danwan/client-mbt-wt/main/prompt/skill/new_antigravity_session.sh -w /Users/draco/Work/danwan/client-mbt-wt/main --model gemini-4-neon-high 'Please execute /Users/draco/Work/danwan/client-mbt-wt/main/docs/danwan-client-mbt-v4/danwan-client-mbt-v4.md'`（若本队列含任何 `已终止` 行则严禁触发下游接力，留到第 5 步报告）。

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
使用全局 skill orchestrated-task（阅读 `/Users/draco/.agents/skills/orchestrated-task/SKILL.md`）生成任务文件，然后在本 session 里作为主 agent 执行它。需求：${范围}（含队列文档中的「各项共同约定」），以其中描述的事项为任务需求。特别注意：`fluxionlab/delta`、`fluxionlab/layout`、`fluxionlab/locus`、`fluxionlab/headless` 是我们自己的框架，如果是因为上游框架原因导致问题无法解决，应该直接提出需求，我们可以修改框架来支持，不能用其他方法强行绕过。如果发现对上游框架有需求，你应该立即停止生成任务，到主仓库根队列文档 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v8/prism-v8.md`「队列」表中将 `${任务名}` 状态改为 `已终止` 并按队列文档第 0 步同步，然后使用 `Please execute /Users/draco/Work/fluxionlab/prism/main/docs/prism-v8/prism-v8.md` 作为 prompt 启动一个新的 chat，只要启动就可以结束。**使用 `/Users/draco/Work/fluxionlab/prism/main/prompt/skill/new-antigravity-session.md` 中的方法来启动新的 chat，启动参数 `-w /Users/draco/Work/fluxionlab/prism/main`。**

注意：
1. 一定使用 ${任务名} 作为任务 slug（任务文件 docs/${任务名}/${任务名}-task.md）。范围中的「本文」指队列文档 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v8/prism-v8.md`（请从该绝对路径或当次检出的 `docs/prism-v8/prism-v8.md` 读取「各项共同约定」及对应的 Q-xx 正文）。
2. 模型放置：主 agent Gemini 4 Neon / High；独立评审 Gemini 4 Neon / High；工作者 Gemini 4 Neon / High；验收者 Gemini 4 Neon / High。在 Antigravity 内派发子角色时使用 `invoke_subagent`（`TypeName: "self"`, `Model: "inherit"`，brief 中写明本任务执行目录 `${执行目录}` 以便子角色每次 `run_command` 先 `cd "${执行目录}"`），并用 `send_message` 实现同一步续用与双工问答。
3. 本任务属于队列 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v8/prism-v8.md`。生成任务文件时，在「任务」一节的「任务特定说明」里写入下面这段接力条款（原文），并在 retro.md 的运行标题之后重复一次：「本任务属于队列 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v8/prism-v8.md`。主 agent 在任何终止出口（状态头 status 为 已完成、停止尝试、不可实现 或 协议失败）写入终态总结并向用户报告之后、启动接力会话之前，必须先把 `docs/${任务名}/` 的终态记录提交落盘（执行 `git add -A docs/${任务名} && (git diff --cached --quiet || git commit -m "docs(${任务名}): record terminal status")` 并确认 `git status --porcelain` 为空；若本任务直接在 `main` 分支执行，紧接着执行 `git fetch origin && git merge --no-edit origin/main && git push origin main` 将该纯文档终态记录推送至远端，无需重跑 CI；若本任务在隔离 worktree 执行，仅当终态 status 为 `已完成` 时按第 6 条将终态记录合入并推送 `main`，当终态 status 为 `停止尝试`、`不可实现` 或 `协议失败` 时只执行 `git push -u origin ${任务名}` 保留分支与 worktree 现场，严禁将未验收通过的分支推送至 `main`）。完成上述终态记录同步后，使用 `/Users/draco/Work/fluxionlab/prism/main/prompt/skill/new-antigravity-session.md` 中的方法启动一个新的 chat（执行 `bash /Users/draco/Work/fluxionlab/prism/main/prompt/skill/new_antigravity_session.sh -w /Users/draco/Work/fluxionlab/prism/main --model gemini-4-neon-high 'Please execute /Users/draco/Work/fluxionlab/prism/main/docs/prism-v8/prism-v8.md'`），只要启动并确认输出 conversationId 就可以结束，不要自己执行队列文档。主会话中断后恢复的主 agent 到终态时同样执行本条。」
4. 生成后不要停下等待用户：立即按任务文件「主 agent」段的「首次进入」开始立项，并全程作为主 agent 运行到终态，终态后按第 3 条接力。若 docs/${任务名}/${任务名}-task.md 已经存在（上一个主会话中断），不要重新生成，按「主会话中断后的恢复」继续。
5. 生成阶段无法完成（准入分类或价值判断写不出、前置资源不满足等需要用户决定的情况）时不要向用户提问：把原因写进 docs/${任务名}/retro.md（目录不存在则创建；不要写任务文件和方案文档），到主仓库根的队列文档 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v8/prism-v8.md`「队列」表中把任务名为 ${任务名} 的一行状态改为`已终止`并按队列文档第 0 步同步改动，然后用第 3 条的方法启动 `Please execute /Users/draco/Work/fluxionlab/prism/main/docs/prism-v8/prism-v8.md`，启动即结束。重新派发时沿用同一 slug 与目录（只留下 retro.md、没有任务文件的目录不算已有任务），不改用 -v2 等新 slug。
6. 本任务在隔离 worktree `${执行目录}`（分支 `${任务名}`，从 `main` 切出）上执行，不直接改动 `main`：检查点提交推送到 `origin ${任务名}`。生成任务文件时把本条写进「任务特定说明」，并把「合入 main」作为最后一个里程碑的完成条件：工作者把最新 `origin/main` 合并进分支（`git fetch origin && git merge --no-edit origin/main`，不用 rebase；冲突按仓库规则解决，共享的台账与清单取并集），`bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`bash scripts/check-rc-cleanup.sh`、`bash scripts/test-external-app.sh` 与 `bash scripts/verify-clean-clone.sh` 通过后先 `git push -u origin ${任务名}`，再创建或转正 PR（`gh pr create --base main --head ${任务名} --fill` 或 `gh pr ready ${任务名}`），轮询确认检查已注册（`until [ "$(gh pr checks ${任务名} --json name --jq 'length' 2>/dev/null || echo 0)" -gt 0 ]; do sleep 3; done`；严禁直接 `until gh pr checks ${任务名}`，因 pending 返回退出码 8、失败返回 1 会死循环）后执行 `gh pr checks ${任务名} --watch`（确认 `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台全绿），全绿后 `gh pr merge ${任务名} --merge`（不要传 `--delete-branch` 以免 worktree 内切回 `main` 报错）；验收者在 `origin/main` 的干净克隆上核验该里程碑及三平台 CI 运行记录。终态之后、接力之前，主 agent 先执行 `git add -A docs/${任务名} && (git diff --cached --quiet || git commit -m "docs(${任务名}): record terminal status")` 并确认 `git status --porcelain` 为空；仅当终态 status 为 `已完成` 时执行 `git fetch origin && git merge --no-edit origin/main && git push origin HEAD:main`（若推送被拒则重新 `git fetch origin && git merge --no-edit origin/main` 后重试直至成功）；非 `已完成` 终态只执行 `git push -u origin ${任务名}`，严禁推送 `main`。`.deps/{delta,layout,locus,headless}` 为只读上游符号链接，严禁修改其内任何文件或无路径裸跑 `moon info`（统一运行 `bash scripts/update-mbti.sh`）。队列文档本身只在主仓库根改动，不在本 worktree 改动。
```

## 队列

来源：针对 `prism-v7` 合入后终审深度复查发现的 **`MountedTextEditor::bind_value` 与 `on_input` 绑定同一响应式状态源时跨帧取消 CJK IME 预编辑（`Escape`/退格删空）将未提交回声误作外部覆盖提交并清空 Undo 栈的受控输入陷阱（`2B` 防呆护栏），以及 4 项轻量边界打磨项（`AppCore::emit_lifecycle_request` 挂载交接期严格 FIFO 保序、macOS 三明治浮层原地关闭后 `ExternalView` 光标即时刷新、`BoxBuilder::focusable` 与 `.a11y` 顺序同步及同子树交互控件点击不抢编辑器焦点、双可编辑 `TextEditor` 直接点击切焦时的原生 OS IME 组合缓冲清理）**，在保持 11 包无环架构、零下游业务词汇泄漏与三平台 100% 向后兼容的前提下完成封版前最小外科热修。

| id | 优先级 | 状态 | 类型 | 任务名 | 依赖 | 隔离 | 范围 |
|---|---|---|---|---|---|---|---|
| Q-01 | P0 | 已修复 | 编排 | prism-ime-bound-value-echo-guard-and-host-polish | 无 | worktree | 阅读本文 Q-01 正文 |

---

### 各项共同约定

- **环境、只读边界与文档/RC 门禁铁律**：
  - 执行命令前确保 `export PATH="$HOME/.moon/bin:$PATH"`（需要 `node` 时自动纳入 `$HOME/.nvm/versions/node` 下最新 `bin`）。
  - `.deps/{delta,layout,locus,headless}` 为指向只读上游的依赖目录，**严禁**修改其内任何文件，**严禁**无包路径裸跑 `moon info` 或裸跑 `moon fmt`（统一使用 `bash scripts/update-mbti.sh`，格式化显式指定 `moon fmt ./src README.mbt.md src/guide.mbt.md` 或对应 `.mbt` 包）。
  - **框架纯粹性红线**：`fluxionlab/prism` 是跨桌面应用的通用 L3 框架，所有行为、注释、测试与文档必须完全使用通用 UI 框架术语（如“受控输入绑定”“内嵌原生视图槽”），**绝对禁止**出现任何特定下游业务产品名或嵌入式引擎名。
  - **严格遵守 `scripts/check-docs.sh`、`scripts/check-rc-cleanup.sh` 与向后兼容铁律**：
    1. `README.mbt.md`（须保持与 `src/README.mbt.md` 一致）、`src/guide.mbt.md`、`AGENTS.md`、`docs/agent-project-profile.md`、`docs/desktop-architecture-overview.md` 及 `src/`、`scripts/`、`platforms/`、`.github/` 中**绝对禁止出现任何机器私有用户主目录绝对路径**（如 `/Users/...`、`/home/...`、`C:\Users\...`）；
    2. 根包 `src/` 只暴露 `pub fn version() -> String`（`root_pub == 1`），业务构建器 API 一律放在 `@app`（`fluxionlab/prism/app`）；线协议常量只暴露在 `src/wire/`，**严禁**在 `src/app/` 中暴露（保持 `app_leaks == 0`）；既有公开 API 签名 100% 向后兼容；
    3. 凡在 `src/` 新增持有闭包或状态的结构体字段，必须遵守 Perceus RC 双路径对称清理并在 `bash scripts/check-rc-cleanup.sh` 下保持 `violations=0 unknown=0`；
    4. 每个实现步与每个里程碑均须运行 `bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`bash scripts/check-rc-cleanup.sh`、`bash scripts/test-external-app.sh` 与 `bash scripts/verify-clean-clone.sh` 零警告全绿。
- **准入分类与价值判断（无人值守必填项，按性质拆分 `A + B` 类，零 C 类）**：
  - **准入分类**：
    - **A 类（具体受控编辑器跨帧 IME 组合取消/外部重置行为、生命周期 FIFO 保序、容器焦点与三端原生宿主行为）**：由 `native`/`js`/`wasm-gc` 三后端同构单测、C11 桥接测试、macOS AppKit/Metal 宿主测试、Windows Win32/IMM32 宿主测试、`test-external-app.sh`、`verify-clean-clone.sh` 及 GitHub Actions 三平台（`ubuntu-latest`、`macos-latest`、`windows-latest`）CI 直接判定。
    - **B 类（全仓确定性结构不变量——复用既有 `scripts/` 门禁并输出非零分母计数）**：
      1. 公开文档全集零死链、零私有路径、`root_pub == 1` 与 `app_leaks == 0`：`scripts/check-docs.sh`；
      2. 全仓 Perceus RC 闭包字段双路径对称清零：`scripts/check-rc-cleanup.sh`（`violations=0 unknown=0`）；
      3. 唯一根 `foreign_library` 归档 C-ABI 导出符号完备性：`scripts/audit-native-symbols.mjs`。
  - **信任基允许范围**：MoonBit `1.0` 编译器与标准库、`clang`/`cl.exe`/`nm`/`dumpbin.exe` 工具链、AppKit（`NSTextInputContext`/`NSCursor`）、Win32 IMM32（`ImmGetContext`/`ImmNotifyIME`/`ImmReleaseContext`）及本仓三平台门禁脚本。
  - **残余容忍**：`0`（`unknown = 0`、受控输入跨帧取消 IME 误提交拼音或丢失 Undo 历史、生命周期乱序、文档/RC 门禁告警容忍度均为 `0`）。
  - **付费外部验证上限**：`0` 美元。
  - **范围判定与降级分支**：范围严格限定于 `Q-01` 所列 5 项框架外科热修；不新增业务专有概念，不破坏既有 C-ABI 二进制/源码向后兼容；无降级裁剪分支。

### Q-01 正文

- **目标**：在不改变既有 `@app.MountedTextEditor::bind_value` 公开签名与非组合态行为的前提下，从框架底层根除「`bind_value` 与 `on_input` 绑定同一 `Atom` 时跨帧取消 CJK IME 预编辑误将未提交拼音写入 `committed_text` 并清空 Undo 栈」的受控输入陷阱，并一并收口 4 项轻量边界打磨项。
- **边界与编号要求**：
  1. **`MountedTextEditor::bind_value` 在活跃 IME 组合态下对自身 `on_input` 未提交显示文本回声的精确过滤（核心 `2B` 防呆护栏）**：
     - 在 `src/app/blueprint.mbt`（`RegisteredEditor`、`AppCore::with_editor_user_edit`、`AppCore::sync_editor_internal_text_changes` 及销毁/重绑路径）与 `src/app/facade.mbt`（`MountedTextEditor::bind_value`）记录组合态回声快照（例如 `last_ime_on_input_echo : (Int64, String)?`）：
       1. 每当编辑器处于活跃 IME 组合态（`ed.view.state().has_marked_text() == true`）且即将向外触发 `ed.on_input.call(after_display)` 时，**必须在调用 `ed.on_input.call(after_display)` 之前**（覆盖 `AppCore::with_editor_user_edit` 与 `AppCore::sync_editor_internal_text_changes` 双路径，防止用户 `on_input` 回调内同步触发 `scheduler.flush()` 时读到旧快照）先记录 `ed.last_ime_on_input_echo = Some((ed.view.state().edit_version(), after_display))`；每当 `!ed.view.state().has_marked_text()`（**须在 `!committed_changed && !display_changed` 提前返回之前无条件清理**，覆盖 `unmarkText` 原样确认 ASCII 串时 `display_changed == false` 的分支）、`bind_value` 重新绑定或编辑器销毁时将其清空为 `None`；
       2. 在 `MountedTextEditor::bind_value` 的 `autorun` 中求值 `let next_text = getter()` 后：若 `view.state().has_marked_text()` 为 `true` 且 `ed.last_ime_on_input_echo == Some((view.state().edit_version(), next_text))`，**跳过 `view.apply_external_text`**（绝不将自身刚发出的未提交预编辑回声排入 `pending_external_sync`）；反之若外部模型在组合期间主动写入了**不同**的字符串（如外部按钮清空 `atom.set("")` 或外部推送 `atom.set("override")`），则先将 `ed.last_ime_on_input_echo` 清为 `None`（确保即便外部随后又将 `atom` 改回原回声串即 `A -> B -> A` 振荡也能正常覆盖排队），再正常调用 `view.apply_external_text(next_text, view.state().edit_version())`；
     - 在 `src/app` 新增跨帧受控输入 IME 专项单测，同时覆盖：
       - **跨帧 `Escape` 取消组合**：初始已提交文本 `"hello"`（含可撤销的编辑历史）→ `Frame 1` 发送 `ImeSetMarkedText("ni")` 并执行完整 `render_frame` / `scheduler.flush()`（此时共享 `Atom` 因 `on_input` 暂为 `"helloni"`）→ `Frame 2` 发送 `Escape`（及另一用例通过退格把 marked text 删空取消组合）并 `render_frame` → 断言 `ed.text() == "hello"`、共享 `Atom` 通过 `on_input` 自动回退至 `"hello"`、`on_change` 全程 **0 次**误触发、且后续 `Cmd+Z` / `Ctrl+Z` **仍可正常撤销初始 `"hello"` 编辑历史**；
       - **组合期间真实外部覆盖不丢失**：`Frame 1` `ImeSetMarkedText("ni")` 并 `flush` → 外部主动执行 `atom.set("reset")`（以及 `atom.set("reset")` 后再 `atom.set("helloni")` 的 `A -> B -> A` 用例）→ `Frame 2` 结束或取消组合后编辑器准确收敛到最新外部指定值。
  2. **`AppCore::emit_lifecycle_request` 挂载交接期非重入严格 FIFO 保序（修复 `PRISM-V7-P2-01`）**：
     - 在 `src/app/blueprint.mbt` `AppCore` 增加非重入排空守卫（如 `mut draining_lifecycle : Bool`）：当 `self.lifecycle_hook.val is Some(_)` 时，同样先将新请求 `req` 推入 `self.lifecycle_requests` 队尾；若 `self.draining_lifecycle` 已为 `true`（重入调用）则直接返回 `true`，否则置 `self.draining_lifecycle = true`，在单层循环中按 FIFO 顺序从队首取出请求并实时检查 `!self.disposed` 与 `self.lifecycle_hook.val` 逐条回调（若中途 `lifecycle_hook` 被清空则保留剩余未派发项，循环退出时复位 `self.draining_lifecycle = false`），补充单测同时实证「`attach_window_handle` 安装 `lifecycle_hook` 后、`take_lifecycle_requests` 前的新请求不插队」以及「`lifecycle_hook` 回调内重入发出嵌套生命周期请求时严格保持外层先于内层的 FIFO 顺序且零无限递归」。
  3. **macOS 三明治浮层在 `ExternalView` 上方原地关闭后的光标即时恢复（修复 `PRISM-V7-P2-02`）**：
     - 在 `platforms/macos/prism_macos_host.m`（`macos_apply_cursor` 及宿主状态）追踪上一次光标应用是否处于裸露原生槽保护态（`was_preserving_external`）：当浮层在 `ExternalView` 上方原地关闭（例如指针不动按 `Escape` 关闭带 `Pointer` 手型光标的浮层，使 `was_preserving_external` 从 `0` 跃迁为 `preserve_external == 1`）时，在 `0 -> 1` 跃迁当帧先执行一次 `[target set]` 清除刚关闭浮层残留的系统手型/特殊光标，紧接着对命中槽位记录 `PrismSlotRecord` 的 `externalView`（非空时）调用 `[host->window invalidateCursorRectsForView:slot_view]` 通知原生子视图刷新光标（而后续 `1 -> 1` 稳态帧继续完全跳过 `[target set]`，绝不干扰 `ExternalView` 动态光标）；在 `platforms/macos/test_macos_host.m` 补齐 `0 -> 1 -> 1` 跃迁与稳态行为断言。
  4. **`BoxBuilder::focusable` 与 `.a11y` 双向焦点关联同步及同子树交互子控件点击不抢编辑器焦点（修复 `PRISM-V7-P2-03`）**：
     - 在 `src/app/blueprint.mbt` 中记录 `.a11y(...)` 是否显式传入了自定义 `action_mask` 与自定义 `focus_node`（与 `ButtonBuilder::a11y` 对称）：
       1. 在 `BoxBuilder::a11y` 中，当调用者未显式传入 `focus_node` 且当前 `self.core.focus.is_intrinsically_focusable(self.box_focus_group)` 为真时，自动将 `focus_node` 解析为 `Some(self.box_focus_group)` 并赋默认 `A11Y_ACTION_MASK_FOCUS`；
       2. 在 `BoxBuilder::focusable(enabled)` 中，若 `self.a11y_node_ref.val.is_valid()`，同步调用 `self.core.a11y.set_focus_node(aid, if enabled { Some(self.box_focus_group) } else { None })`（未显式锁死自定义 `focus_node` 时）并同步更新 `A11Y_ACTION_MASK_FOCUS` 位（未显式锁死 `action_mask` 时），确保 `.a11y()..focusable(true)`、`.a11y_id("..")..focusable(true)` 与 `.focusable(true)..a11y()` 三种写法均具备完全等价的无障碍焦点节点绑定、`A11Y_STATE_FOCUSED` 状态同步与 `A11yAction::Focus` 派发能力；
     - 在 `BoxBuilder::focusable(true)` 的冒泡 `PointerDown` 监听器中，**100% 保持既有 `subtree_shortcut_and_box_focus_test.mbt` 全部 7 组断言不变**（含点击空白背景或纯装饰 `static_text` 将焦点落到 `panel.focus_group()`，以及当前焦点在 `box_focus` 子树之外时点击面板内任意非可聚焦区域将焦点移入 `box_focus`），同时修复「当焦点**已经**位于 `box_focus` 子树内部的可聚焦后代（如面板内正在输入的 `TextEditor`）时，用户点击同一面板内的不可聚焦交互点击控件（如默认 `focusable=false` 的 `@app.button` 工具栏/发送按钮）会误把焦点从 `TextEditor` 抢到 `box_focus`」的边界：**注意**检查 `[ev.event().target() .. box_scene)` 路径上的交互监听器时，必须精确识别交互点击节点或显式排除 `core.scroll_views` 中注册了被动 `Enter`/`Move`/`Leave`/`Wheel` 监听器的滚动容器根节点 `sv.root_scene()`（切勿把 `ScrollView` 内部空白背景或装饰 `static_text` 误判为交互按钮），补齐单测同时断言「`ScrollView` 内点击不可聚焦 `@app.button` 时兄弟 `TextEditor` 保持聚焦」「`ScrollView` 内点击装饰 `static_text` / 空白背景时焦点正常落到 `box_focus`」以及「焦点在面板外时点击该按钮或装饰文本正常将焦点移入 `box_focus`」。
  5. **两个可编辑 `TextEditor` 之间直接点击切焦时的原生 OS IME 组合缓冲重置（修复 `PRISM-V7-P2-04`）**：
     - 在 `src/app/session.mbt` `query_interaction_state` 中，当 `focus.focused()` 命中某个存活 `RegisteredEditor` 且 `focus.node_key(fid)` 为 `None`（未显式设置自定义 focus key）时，仅在 `prism_interaction_state_t.focused_key_utf16` 输出合成稳定编辑器标识（如 `"__prism_editor_\{ed.id}"`，不改动 `FocusManager::node_key(fid) == None` 本身，失焦 `focused() == None` 时仍严格输出空串 `focused_key_utf16_len == 0`，保持 `prism_interaction_state_t` C 结构体二进制布局零改动）；在 macOS 原生宿主（`platforms/macos/prism_macos_host.m`）与 Windows 原生宿主（`platforms/windows/prism_windows_host.cpp`，扩展既有可注入 `imm_ops` 测试钩子支持 `notify_ime` / `ImmNotifyIME(himc, NI_COMPOSITIONSTR, CPS_CANCEL, 0)`）跟踪上一次聚焦编辑器的标识：当 `has_focused_editor` 保持 `1 -> 1` 但聚焦编辑器标识从 `ed_a` 变为另一个可编辑编辑器 `ed_b`（且切换前宿主处于活跃 IME 组合态）时，主动取消操作系统输入法未提交缓冲（macOS 调用 `[[view inputContext] discardMarkedText]` 并清理宿主 marked 追踪，Windows 调用 `ImmNotifyIME(..., NI_COMPOSITIONSTR, CPS_CANCEL, 0)` 并重置 `host->ime_composing = 0`），防止旧编辑器的残留系统候选串串入新编辑器；在 macOS 与 Windows 宿主测试中补齐双无 key 可编辑编辑器组合态直接切焦断言（完成涉及 `prism_windows_host.cpp` 的代码步后即可提前推分支建 Draft PR 预跑 `windows-latest` CI 验证 MSVC 编译与单测）。
- **验收约束与价值判断**：完全遵循上文「各项共同约定」；最后里程碑须通过本地全套五道门禁（`ci.sh`、`check-docs.sh`、`check-rc-cleanup.sh`、`test-external-app.sh`、`verify-clean-clone.sh`）及 GitHub PR 三平台 CI 全绿后合入 `main`。
