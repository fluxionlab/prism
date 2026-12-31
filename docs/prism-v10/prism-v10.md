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

0. 在主仓库根执行 `git pull --ff-only`，然后读本文开头 `status` 与「队列」表。本文的每次改动在标记后立即同步。下文的「同步」指：在主仓库根执行 `git add docs/prism-v10/prism-v10.md && (git diff --cached --quiet || git commit -m "queue(prism-v10): sync status") && git push origin main`；推送被拒绝时 `git pull --ff-only`，从第 0 步重新执行一次。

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

4. 如果完成第 2、3 步后，表中已经没有 `未修复` 也没有 `修复中` 的行：将本文开头 `status` 改为 `已完成`，同步。同步成功后，仅当「队列」表中**全部行状态均为 `已修复`**（零 `已终止` 行）且本机存在下游队列 `/Users/draco/Work/danwan/client-mbt-wt/main/docs/danwan-client-mbt-v6/danwan-client-mbt-v6.md` 时，在主仓库根确认 `git pull --ff-only` 最新后执行一次跨仓下游接力：`bash /Users/draco/Work/danwan/client-mbt-wt/main/prompt/skill/new_antigravity_session.sh -w /Users/draco/Work/danwan/client-mbt-wt/main --model gemini-4-neon-high 'Please execute /Users/draco/Work/danwan/client-mbt-wt/main/docs/danwan-client-mbt-v6/danwan-client-mbt-v6.md'`（若本队列含任何 `已终止` 行则严禁触发下游接力，留到第 5 步报告）。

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
使用全局 skill orchestrated-task（阅读 `/Users/draco/.agents/skills/orchestrated-task/SKILL.md`）生成任务文件，然后在本 session 里作为主 agent 执行它。需求：${范围}（含队列文档中的「各项共同约定」），以其中描述的事项为任务需求。特别注意：`fluxionlab/delta`、`fluxionlab/layout`、`fluxionlab/locus`、`fluxionlab/headless` 是我们自己的框架，如果是因为上游框架原因导致问题无法解决，应该直接提出需求，我们可以修改框架来支持，不能用其他方法强行绕过。如果发现对上游框架有需求，你应该立即停止生成任务，到主仓库根队列文档 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v10/prism-v10.md`「队列」表中将 `${任务名}` 状态改为 `已终止` 并按队列文档第 0 步同步，然后使用 `Please execute /Users/draco/Work/fluxionlab/prism/main/docs/prism-v10/prism-v10.md` 作为 prompt 启动一个新的 chat，只要启动就可以结束。**使用 `/Users/draco/Work/fluxionlab/prism/main/prompt/skill/new-antigravity-session.md` 中的方法来启动新的 chat，启动参数 `-w /Users/draco/Work/fluxionlab/prism/main`。**

注意：
1. 一定使用 ${任务名} 作为任务 slug（任务文件 docs/${任务名}/${任务名}-task.md）。范围中的「本文」指队列文档 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v10/prism-v10.md`（请从该绝对路径或当次检出的 `docs/prism-v10/prism-v10.md` 读取「各项共同约定」及对应的 Q-xx 正文）。
2. 模型放置：主 agent Gemini 4 Neon / High；独立评审 Gemini 4 Neon / High；工作者 Gemini 4 Neon / High；验收者 Gemini 4 Neon / High。在 Antigravity 内派发子角色时使用 `invoke_subagent`（`TypeName: "self"`, `Model: "inherit"`，brief 中写明本任务执行目录 `${执行目录}` 以便子角色每次 `run_command` 先 `cd "${执行目录}"`），并用 `send_message` 实现同一步续用与双工问答。
3. 本任务属于队列 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v10/prism-v10.md`。生成任务文件时，在「任务」一节的「任务特定说明」里写入下面这段接力条款（原文），并在 retro.md 的运行标题之后重复一次：「本任务属于队列 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v10/prism-v10.md`。主 agent 在任何终止出口（状态头 status 为 已完成、停止尝试、不可实现 或 协议失败）写入终态总结并向用户报告之后、启动接力会话之前，必须先把 `docs/${任务名}/` 的终态记录提交落盘（执行 `git add -A docs/${任务名} && (git diff --cached --quiet || git commit -m "docs(${任务名}): record terminal status")` 并确认 `git status --porcelain` 为空；若本任务直接在 `main` 分支执行，紧接着执行 `git fetch origin && git merge --no-edit origin/main && git push origin main` 将该纯文档终态记录推送至远端，无需重跑 CI；若本任务在隔离 worktree 执行，仅当终态 status 为 `已完成` 时按第 6 条将终态记录合入并推送 `main`，当终态 status 为 `停止尝试`、`不可实现` 或 `协议失败` 时只执行 `git push -u origin ${任务名}` 保留分支与 worktree 现场，严禁将未验收通过的分支推送至 `main`）。完成上述终态记录同步后，使用 `/Users/draco/Work/fluxionlab/prism/main/prompt/skill/new-antigravity-session.md` 中的方法启动一个新的 chat（执行 `bash /Users/draco/Work/fluxionlab/prism/main/prompt/skill/new_antigravity_session.sh -w /Users/draco/Work/fluxionlab/prism/main --model gemini-4-neon-high 'Please execute /Users/draco/Work/fluxionlab/prism/main/docs/prism-v10/prism-v10.md'`），只要启动并确认输出 conversationId 就可以结束，不要自己执行队列文档。主会话中断后恢复的主 agent 到终态时同样执行本条。」
4. 生成后不要停下等待用户：立即按任务文件「主 agent」段的「首次进入」开始立项，并全程作为主 agent 运行到终态，终态后按第 3 条接力。若 docs/${任务名}/${任务名}-task.md 已经存在（上一个主会话中断），不要重新生成，按「主会话中断后的恢复」继续。
5. 生成阶段无法完成（准入分类或价值判断写不出、前置资源不满足等需要用户决定的情况）时不要向用户提问：把原因写进 docs/${任务名}/retro.md（目录不存在则创建；不要写任务文件和方案文档），到主仓库根的队列文档 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v10/prism-v10.md`「队列」表中把任务名为 ${任务名} 的一行状态改为`已终止`并按队列文档第 0 步同步改动，然后用第 3 条的方法启动 `Please execute /Users/draco/Work/fluxionlab/prism/main/docs/prism-v10/prism-v10.md`，启动即结束。重新派发时沿用同一 slug 与目录（只留下 retro.md、没有任务文件的目录不算已有任务），不改用 -v2 等新 slug。
6. 本任务在隔离 worktree `${执行目录}`（分支 `${任务名}`，从 `main` 切出）上执行，不直接改动 `main`：检查点提交推送到 `origin ${任务名}`。生成任务文件时把本条写进「任务特定说明」，并把「合入 main」作为最后一个里程碑的完成条件：工作者把最新 `origin/main` 合并进分支（`git fetch origin && git merge --no-edit origin/main`，不用 rebase；冲突按仓库规则解决，共享的台账与清单取并集），`bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`bash scripts/check-rc-cleanup.sh`、`bash scripts/test-external-app.sh` 与 `bash scripts/verify-clean-clone.sh` 通过后先 `git push -u origin ${任务名}`，再创建或转正 PR（`gh pr create --base main --head ${任务名} --fill` 或 `gh pr ready ${任务名}`），轮询确认检查已注册（`until [ "$(gh pr checks ${任务名} --json name --jq 'length' 2>/dev/null || echo 0)" -gt 0 ]; do sleep 3; done`；严禁直接 `until gh pr checks ${任务名}`，因 pending 返回退出码 8、失败返回 1 会死循环）后执行 `gh pr checks ${任务名} --watch`（确认 `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台全绿），全绿后 `gh pr merge ${任务名} --merge`（不要传 `--delete-branch` 以免 worktree 内切回 `main` 报错）；验收者在 `origin/main` 的干净克隆上核验该里程碑及三平台 CI 运行记录。终态之后、接力之前，主 agent 先执行 `git add -A docs/${任务名} && (git diff --cached --quiet || git commit -m "docs(${任务名}): record terminal status")` 并确认 `git status --porcelain` 为空；仅当终态 status 为 `已完成` 时执行 `git fetch origin && git merge --no-edit origin/main && git push origin HEAD:main`（若推送被拒则重新 `git fetch origin && git merge --no-edit origin/main` 后重试直至成功）；非 `已完成` 终态只执行 `git push -u origin ${任务名}`，严禁推送 `main`。`.deps/{delta,layout,locus,headless}` 为只读上游符号链接，严禁修改其内任何文件或无路径裸跑 `moon info`（统一运行 `bash scripts/update-mbti.sh`）。队列文档本身只在主仓库根改动，不在本 worktree 改动。
```

## 队列

来源：针对 `prism-v9` 合入后终审深度复查检出的 **同一聚焦 `TextEditor` 内由非操作系统 IME 事件（如框内点击新光标偏移、快捷键撤销或响应式/程序化文本重置）终结 MoonBit 组合态时双端原生宿主未同步取消 OS IME 预编辑缓冲（`[Prism-P1-01]`）、`SplitPane` 拖拽越过 `collapse_threshold` 折叠为 `0px` 时未同步被折叠窗格场景可见性与焦点迁出及区分用户拖拽分隔条与容器被动缩放（`[Prism-2B-03]`）、`ButtonBuilder` 可选点击落焦声明能力（`[Prism-2B-02]`，保持默认工具栏按钮不抢焦契约 100% 兼容）以及 2 项宿主/会话销毁防御性收口（`[Prism-P2-01..02]`）**，在保持 11 包无环架构、零下游业务词汇泄漏与三平台 100% 向后兼容的前提下完成封版微型外科热修。

| id | 优先级 | 状态 | 类型 | 任务名 | 依赖 | 隔离 | 范围 |
|---|---|---|---|---|---|---|---|
| Q-01 | P0 | 已修复 | 编排 | prism-same-editor-ime-cancel-and-split-collapse-focus | 无 | worktree | 阅读本文 Q-01 正文 |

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
    - **A 类（同聚焦编辑器非 IME 事件中断组字的双端 OS IME 预编辑清理、`SplitPane` `First/Second` 折叠态场景可见性同步与焦点自动迁出及用户主动分隔条缩放判定、可选 `ButtonBuilder::focus_on_click` 与既有同栏默认不抢焦契约兼容、外部视图隐藏检查与销毁清理）**：由 `native`/`js`/`wasm-gc` 三后端同构单测、C11 桥接测试、macOS AppKit/Metal 宿主测试、Windows Win32/IMM32 宿主测试、`test-external-app.sh`、`verify-clean-clone.sh` 及 GitHub Actions 三平台（`ubuntu-latest`、`macos-latest`、`windows-latest`）CI 直接判定。
    - **B 类（全仓确定性结构不变量——复用既有 `scripts/` 门禁并输出非零分母计数）**：`scripts/check-docs.sh`、`scripts/check-rc-cleanup.sh`（`violations=0 unknown=0`）与 `scripts/audit-native-symbols.mjs`。
  - **信任基允许范围**：MoonBit `1.0` 编译器与标准库、`clang`/`cl.exe`/`nm`/`dumpbin.exe`、AppKit（`NSTextInputContext`）、Win32 IMM32 及本仓三平台门禁脚本。
  - **残余容忍**：`0`。
  - **付费外部验证上限**：`0` 美元。
  - **范围判定与降级分支**：范围严格限定于 `Q-01` 所列 4 项微补丁；无降级裁剪分支。

### Q-01 正文

- **目标**：闭合同一聚焦 `TextEditor` 内由非 OS IME 事件终结 MoonBit 组合态时 macOS / Windows 原生宿主未同步取消系统输入法预编辑缓冲的缺陷，补齐 `SplitPane` 拖拽折叠态（`collapsed == true`）的场景可见性、`FocusManager` 场景可见性感知与非对称时序焦点收拢及用户主动分隔条缩放识别能力，并提供向后兼容的可选按钮点击落焦（`-> Unit` 级联）与 2 项宿主/会话销毁细节收口。
- **边界与编号要求**：
  1. **同一聚焦 `TextEditor` 内非 OS IME 事件结束组合态时双端原生宿主同步取消系统 IME 预编辑（修复 `[Prism-P1-01]`）**：
     - **macOS（`platforms/macos/prism_macos_host.m`）**：
       - 在 `NSTextInputClient` 由操作系统输入法主动驱动的三处回调入口（`setMarkedText:selectedRange:replacementRange:`、`insertText:replacementRange:`、`unmarkText`）分发 `macos_dispatch_input_event` 期间维护重入深度计数（如 `host->in_os_ime_client_callback` 进出配对递增/递减，配合既有的 `host->in_ime_keydown_dispatch`），并在 `prism_macos_host_dispatch_event` / `prism_macos_host_dispatch_event_only` 中额外识别直接注入的 `PRISM_EVENT_TAG_IME_*` 线事件作为 `is_direct_ime_event` 豁免；
       - 在 `macos_sync_editor_focus_state`（`#L7743-L7790`）中，当 `prev_ime_active == 1` 且查询到 `istate->has_marked_text == 0` 时，除既有的 `editor_switched`（`1 -> 1` 不同 `focus_key`）与 `blurred_editable_editor`（`1 -> 0` 失焦）外，纳入**同编辑器非 OS IME 终结分支** `same_editor_non_ime_end = (prev_has_ed && next_has_ed && !editor_switched && istate->has_marked_text == 0 && !host->in_os_ime_client_callback && !host->in_ime_keydown_dispatch && !is_direct_ime_event)`：
         - 确保当用户在活跃 IME 组合期间用鼠标点击**同一个 `TextEditor` 内另一处光标偏移**（`mouseDown:` → `finalize_composition_for_edit()`）、按下未经 `NSTextInputContext` 消费的快捷键（如 `Cmd+Z` 或回退 `Escape`），或经由同栏不抢焦清空按钮/定时器/`bind_value` 外部重置清空文本时，宿主当拍即在 `!host->in_host_callback && host->view != nil && !host->in_ime_discard_marked_text` 守卫下调用 `[[host->view inputContext] discardMarkedText]` 并将 `host->ime_marked_active` 归零（递增 `host->stats.ime_editor_switch_discard_count`）；
         - 同时严格保证当 OS IME 自身调用 `insertText:` 提交上屏、`unmarkText` 确认、`setMarkedText:@""` 清空预编辑或测试直接派发 `PRISM_EVENT_TAG_IME_*` 线事件时，**绝不**反向重入调用 `discardMarkedText`；
         - **既有测试同步更新**：在 `platforms/macos/test_macos_host.m:18231-18260`（`run_m02_1_req05_dual_keyless_editors_ime_discard_body` Step 5b–6）中，先保留一条**非组字态**同框点击 `(80.0, 28.0)` 断言 `g_m02_1_discard_marked_text_calls == 1`（继续验证无显式 `focus_key` 编辑器的合成 key 稳定性与零误触发），再对**活跃组字态（`"ni"`）**同框点击断言触发 `+1` 次 `discardMarkedText`（计数由 `1` 增至 `2`，随后 Step 6 `1 -> 0` 失焦累计计数由 `2` 更新为 `3`，`0 -> 1` 聚焦 Editor B 保持 `3`）。
     - **Windows（`platforms/windows/prism_windows_host.cpp`）**：
       - 在 `prism_windows_host_t` 中独立新增 `int32_t ime_marked_active`（与 `host->ime_composing` 区分：鉴于 `WM_IME_STARTCOMPOSITION` 先置 `ime_composing = 1` 时尚未派发预编辑文本、`ist->has_marked_text` 仍为 `0`，`ime_marked_active` 仅跟踪上一次同步时 MoonBit `ist->has_marked_text != 0` 的真实预编辑激活态，并在 `win_reset_focused_editor_tracking`、`win_cancel_os_ime_composition` 及 `!next_has_ed` 时一并归零），同时在 `WM_IME_STARTCOMPOSITION`、`WM_IME_COMPOSITION`、`WM_IME_ENDCOMPOSITION` 消息处理作用域内维护 `host->in_os_ime_message` 进出配对计数（保护 `WM_IME_COMPOSITION` 同时携带 `GCS_RESULTSTR | GCS_COMPSTR` 分句连续提交以及 `WM_IME_STARTCOMPOSITION` 与首条 `GCS_COMPSTR` 之间穿插 `WM_TIMER` / `WM_MOUSEMOVE` / `WM_KEYUP` 绝不误取消新启动的组字会话），并在 `prism_windows_host_dispatch_event[_only]` 中豁免直接注入的 `PRISM_EVENT_TAG_IME_*` 线事件；
       - 在 `win_apply_focused_editor_state`（`#L2552-L2595`）中：
         1. 跨编辑器切焦或失焦 `(editor_switched || blurred_editable_editor)`：当 `(prev_composing || prev_marked_active)` 为真时调用 `win_cancel_os_ime_composition(host)`；
         2. 同聚焦编辑器非 OS IME 终结 `same_editor_non_ime_end`：**仅当 `prev_marked_active == 1 && prev_has_ed && next_has_ed && !editor_switched && ist->has_marked_text == 0 && !host->in_os_ime_message && !is_direct_ime_event`** 时，将 `host->ime_composing` 与 `host->ime_marked_active` 归零并调用 `win_cancel_os_ime_composition(host)`（触发 `ImmNotifyIME(himc, NI_COMPOSITIONSTR, CPS_CANCEL, 0)` 并递增 `ime_editor_switch_cancel_count`）。
     - **双端宿主回归测试**：在 `platforms/macos/test_macos_host.m` 与 `platforms/windows/test_windows_host.cpp` 分别新增实测：① 同一聚焦 `TextEditor` 处于活跃组字（`"ni"`）时在框内另一字符偏移发送 `PointerDown` 固化文本 → 断言宿主立即触发 1 次 `discardMarkedText` / `CPS_CANCEL`；② OS IME 自身正常 `insertText` / `WM_IME_COMPOSITION(GCS_RESULTSTR)`（含 `GCS_RESULTSTR | GCS_COMPSTR` 连续分句组字）以及 Win32 `WM_IME_STARTCOMPOSITION` 后穿插 `WM_MOUSEMOVE` + `render_frame` 再发首条 `GCS_COMPSTR` → 断言 `ime_editor_switch_discard_count` / `ime_editor_switch_cancel_count` **零误增**（涉及 `prism_windows_host.cpp` 改动后可提前建 Draft PR 预跑 `windows-latest` CI 验证）。
  2. **`SplitPane` 拖拽折叠态（`collapsed == true`）的场景可见性、`FocusManager` 场景可见性集成与非对称时序焦点收拢及用户主动分隔条缩放判定（修复 `[Prism-2B-03]`）**：
     - **被折叠 `0px` 窗格的场景可见性同步（`@widgets.SplitPane`，`src/widgets/split_pane.mbt`）**：
       - 在 `SplitPane::try_new`、`SplitPane::apply_geometry` 与 `SplitPane::set_second_visible` 中统一维护两个子窗格根场景节点的可见性（同时保持 `self.config.second_visible == true` 时 `divider_scene` 恒为 `visible = true` 以便用户拖拽或双击分隔条恢复展开）：
         - 当 `!self.config.second_visible` 时：`pane_a_scene` 为 `visible = true`，`divider_scene` 与 `pane_b_scene` 为 `visible = false`（与既有语义一致）；
         - 当 `self.config.second_visible` 时：按 `self.config.sized_pane` 精确隐藏被折叠为 `0px` 的那一侧窗格——`pane_a_scene` 可见性为 `!(geom.collapsed && self.config.sized_pane == First)`，`pane_b_scene` 可见性为 `!(geom.collapsed && self.config.sized_pane == Second)`（严禁在 `sized_pane == First` 折叠左/上栏时误隐藏展开态的 `pane_b_scene`）；
     - **用户主动操作分隔条谓词（`SplitPane::is_user_resizing`）**：
       - 在 `SplitPane` 上新增零破坏只读查询 `pub fn SplitPane::is_user_resizing(self : SplitPane) -> Bool`：在指针拖拽分隔条（`self.is_dragging()`）以及双击分隔条触发 `reset_to_default()` 执行 `on_change` 回调期间返回 `true`，而在 `set_size` / `bind_container_size` 容器被动缩放或外部程序化 `set_first_size` / `set_second_size` 期间返回 `false`，使业务层 `on_change` 可零猜测区分“用户主动调宽”与“窗口缩窄被动夹紧”；
     - **`FocusManager` `@locus.SceneGraph` 可见性感知、`SplitPane` 可见性钩子与 `@app.split_pane` 非对称时序焦点收拢（`src/widgets/split_pane.mbt`、`src/focus/manager.mbt` 与 `src/app/facade.mbt`）**：
       - 鉴于 `src/focus/moon.pkg` 已导入 `"fluxionlab/locus"`，在 `FocusManager::new(rt, platform?, scene? : @locus.SceneGraph)` 增加向后兼容可选参数 `scene?`（由 `src/app/session.mbt` 传入 `scene=core.scene`，无新增闭包字段，`check-rc-cleanup.sh` 零影响），将 `manager.mbt` 全部 5 处节点可见性判定（`first_effectively_focusable_in_subtree`、`first_effectively_focusable_descendant`、`is_effectively_enabled_and_visible`、`collect_dfs_ring`、`first_focusable_in_subtree`）统一收口为辅助谓词 `self.is_entry_self_visible(entry)`（要求 `entry.visible` 为真，且当 `(self.scene, entry.scene_node)` 为 `(Some(sg), Some(sn))` 时满足 `sg.is_effectively_visible(sn)`），同时暴露 `pub fn FocusManager::reconcile_focus(self : FocusManager) -> Unit`（委托 `reconcile_focus_after_attr_change()`）；
       - 在 `@widgets.SplitPane`（`src/widgets/split_pane.mbt`）内部维护 `(pane_a_vis, pane_b_vis)` 快照与可选窗格可见性变化钩子（采用绑定 `scope` 的 `@delta.ScopedCallback[(Bool, Bool), Unit]`，确保 `check-rc-cleanup.sh` `violations=0`，且在 `geom == self.geometry` 仅翻转 `second_visible` 时同样触发），由 `src/app/facade.mbt:1009-1033` `@app.split_pane` 将 `a_ctx.parent_focus` / `b_ctx.parent_focus` 通过 `core_ref.focus.set_scene_node(..., Some(split.pane_{a,b}_scene()))` 绑定至对应窗格场景根并注册该可见性钩子，在 `SplitPane` 与 `@app.split_pane` 全路径严格执行以下**非对称通知时序**：
         1. 当任一窗格由隐藏/折叠变为**可见**（`vis: false -> true`）时：**先**在 `SplitPane` 中置 `scene.set_visible(pane_scene, true)` 并触发可见性钩子将对应 `pane_focus_group` 置 `visible = true`，**再**调用用户 `on_change`（允许 `on_change` 或紧随其后的同步逻辑当场聚焦刚展开窗格内的子控件）；
         2. 当任一窗格由可见变为**隐藏/折叠**（`vis: true -> false`）时：**先**在 `pane_scene` 与 `pane_focus_group` 仍保持 `visible = true` 的状态下调用用户 `on_change`（此时即使 `on_change` 内部对其它节点修改属性触发 `reconcile_focus_after_attr_change`，`FocusManager::focused()` 仍完好保留折叠前的焦点节点，供业务层精确判定 `is_in_subtree` 并主动迁焦至目标区域），待 `on_change` 返回后**立即**由 `SplitPane` 将该 `pane_scene` 置 `visible = false` 并触发可见性钩子将 `pane_focus_group` 置 `visible = false`、执行 `core_ref.focus.reconcile_focus()`（若业务层未主动迁焦，框架兜底将其清至 `None`、触发编辑器 `Blur` 并移出 `Tab` 环）；
       - 补充 `sized_pane = First` 与 `sized_pane = Second` 双向折叠及仅 `set_second_visible` 翻转（`geom` 未变）场景：`on_change` 内可观测折叠前焦点并主动迁焦、未主动迁焦时自动兜底失焦退出 `Tab` 环、展开恢复及 `is_user_resizing()` 单测。
  3. **保持 `@app.button` 同容器默认不抢焦契约，新增可选 `ButtonBuilder::focus_on_click(Bool) -> Unit` 级联声明能力（闭合 `[Prism-2B-02]`）**：
     - 严格保持 `@app.button` 默认 `focus_on_click = false`（100% 兼容桌面工具栏/查找栏/聊天发送按钮点击不打断同容器兄弟 `TextEditor` 输入焦点的架构原则，`src/app/subtree_shortcut_and_box_focus_test.mbt` 全量既有断言零改动全绿）；
     - 在 `src/app/blueprint.mbt` `ButtonBuilder` 上新增符合 MoonBit `1.0` `..` 级联规范的 `pub fn ButtonBuilder::focus_on_click(self : ButtonBuilder, enabled : Bool) -> Unit`（返回 `Unit`，零 `--deny-warn` `unused value` 警告）：当显式设为 `true` 且左键 `PointerUp` 命中有效点击（`should_click == true`）时，在执行 `click_handler.run()` 前优先若 `button_focus_node` 有效且 `core.focus.focus(button_focus_node)` 成功则聚焦按钮自身；否则从 `self.parent_focus` 起沿 `core.focus.parent(cur)` **向上逐层查找最近满足 `core.focus.focus(anc)` 的可聚焦祖先容器**（穿透中间不可聚焦的普通排版 `flex_row` / `box`）；仅当整条祖先链均无可聚焦容器时才调用 `core.focus.clear_focus()`（若 `click_handler` 内随后主动聚焦新弹窗或目标编辑器亦自然覆盖）；补充单测并保持 `check-rc-cleanup.sh` 零违规。
  4. **两项宿主与会话销毁防御性收口（修复 `[Prism-P2-01]`、`[Prism-P2-02]`）**：
     - 在 `platforms/macos/prism_macos_host.m:6812-6826` `macos_try_focus_native_slot` 的前置守卫中补齐 `|| [rec.externalView isHidden]`（与 `[rec.clipView isHidden]` 及 `macos_slot_has_active_external_view` 完全对齐）；
     - 在 `src/app/session.mbt:1932-1960` `AppSession::destroy_wire` 的 `self.core.editors` 兜底销毁循环中补齐 `ed.bind_value_getter.clear()`，与组件作用域 `on_cleanup` 完全对称。
- **验收约束与价值判断**：完全遵循上文「各项共同约定」；最后里程碑须通过本地全套五道门禁（`ci.sh`、`check-docs.sh`、`check-rc-cleanup.sh`、`test-external-app.sh`、`verify-clean-clone.sh`）及 GitHub PR 三平台 CI 全绿后合入 `main`。
