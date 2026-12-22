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
git push origin --delete ${任务名} 2>/dev/null || true
```

不成立时不执行任何删除，该行保持 `修复中`。

## 编排派发模板

```
生成主从编排任务并执行：
使用全局 skill orchestrated-task（阅读 `/Users/draco/.agents/skills/orchestrated-task/SKILL.md`）生成任务文件，然后在本 session 里作为主 agent 执行它。需求：${范围}（含队列文档中的「各项共同约定」），以其中描述的事项为任务需求。特别注意：`fluxionlab/delta`、`fluxionlab/layout`、`fluxionlab/locus`、`fluxionlab/headless` 是我们自己的框架，如果是因为上游框架原因导致问题无法解决，应该直接提出需求，我们可以修改框架来支持，不能用其他方法强行绕过。如果发现对上游框架有需求，你应该立即停止生成任务，到主仓库根队列文档 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v5/prism-v5.md`「队列」表中将 `${任务名}` 状态改为 `已终止` 并按队列文档第 0 步同步，然后使用 `Please execute /Users/draco/Work/fluxionlab/prism/main/docs/prism-v5/prism-v5.md` 作为 prompt 启动一个新的 chat，只要启动就可以结束。**使用 `/Users/draco/Work/fluxionlab/prism/main/prompt/skill/new-antigravity-session.md` 中的方法来启动新的 chat，启动参数 `-w /Users/draco/Work/fluxionlab/prism/main`。**

注意：
1. 一定使用 ${任务名} 作为任务 slug（任务文件 docs/${任务名}/${任务名}-task.md）。范围中的「本文」指队列文档 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v5/prism-v5.md`（请从该绝对路径或当次检出的 `docs/prism-v5/prism-v5.md` 读取「各项共同约定」及对应的 Q-xx 正文）。
2. 模型放置：主 agent Gemini 4 Neon / High；独立评审 Gemini 4 Neon / High；工作者 Gemini 4 Neon / High；验收者 Gemini 4 Neon / High。在 Antigravity 内派发子角色时使用 `invoke_subagent`（`TypeName: "self"`, `Model: "inherit"`，brief 中写明本任务执行目录 `${执行目录}` 以便子角色每次 `run_command` 先 `cd "${执行目录}"`），并用 `send_message` 实现同一步续用与双工问答。
3. 本任务属于队列 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v5/prism-v5.md`。生成任务文件时，在「任务」一节的「任务特定说明」里写入下面这段接力条款（原文），并在 retro.md 的运行标题之后重复一次：「本任务属于队列 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v5/prism-v5.md`。主 agent 在任何终止出口（状态头 status 为 已完成、停止尝试、不可实现 或 协议失败）写入终态总结并向用户报告之后、启动接力会话之前，必须先把 `docs/${任务名}/` 的终态记录提交落盘（执行 `git add -A docs/${任务名} && (git diff --cached --quiet || git commit -m "docs(${任务名}): record terminal status")` 并确认 `git status --porcelain` 为空；若本任务直接在 `main` 分支执行，紧接着执行 `git fetch origin && git merge --no-edit origin/main && git push origin main` 将该纯文档终态记录推送至远端，无需重跑 CI；若本任务在隔离 worktree 执行，仅当终态 status 为 `已完成` 时按第 6 条将终态记录合入并推送 `main`，当终态 status 为 `停止尝试`、`不可实现` 或 `协议失败` 时只执行 `git push -u origin ${任务名}` 保留分支与 worktree 现场，严禁将未验收通过的分支推送至 `main`）。完成上述终态记录同步后，使用 `/Users/draco/Work/fluxionlab/prism/main/prompt/skill/new-antigravity-session.md` 中的方法启动一个新的 chat（执行 `bash /Users/draco/Work/fluxionlab/prism/main/prompt/skill/new_antigravity_session.sh -w /Users/draco/Work/fluxionlab/prism/main --model gemini-4-neon-high 'Please execute /Users/draco/Work/fluxionlab/prism/main/docs/prism-v5/prism-v5.md'`），只要启动并确认输出 conversationId 就可以结束，不要自己执行队列文档。主会话中断后恢复的主 agent 到终态时同样执行本条。」
4. 生成后不要停下等待用户：立即按任务文件「主 agent」段的「首次进入」开始立项，并全程作为主 agent 运行到终态，终态后按第 3 条接力。若 docs/${任务名}/${任务名}-task.md 已经存在（上一个主会话中断），不要重新生成，按「主会话中断后的恢复」继续。
5. 生成阶段无法完成（准入分类或价值判断写不出、前置资源不满足等需要用户决定的情况）时不要向用户提问：把原因写进 docs/${任务名}/retro.md（目录不存在则创建；不要写任务文件和方案文档），到主仓库根的队列文档 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v5/prism-v5.md`「队列」表中把任务名为 ${任务名} 的一行状态改为`已终止`并按队列文档第 0 步同步改动，然后用第 3 条的方法启动 `Please execute /Users/draco/Work/fluxionlab/prism/main/docs/prism-v5/prism-v5.md`，启动即结束。重新派发时沿用同一 slug 与目录（只留下 retro.md、没有任务文件的目录不算已有任务），不改用 -v2 等新 slug。
6. 本任务在隔离 worktree `${执行目录}`（分支 `${任务名}`，从 `main` 切出）上执行，不直接改动 `main`：检查点提交推送到 `origin ${任务名}`。生成任务文件时把本条写进「任务特定说明」，并把「合入 main」作为最后一个里程碑的完成条件：工作者把最新 `origin/main` 合并进分支（`git fetch origin && git merge --no-edit origin/main`，不用 rebase；冲突按仓库规则解决，共享的台账与清单取并集），`bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`bash scripts/test-external-app.sh` 与 `bash scripts/verify-clean-clone.sh` 通过后先 `git push -u origin ${任务名}`，再创建或转正 PR（`gh pr create --base main --head ${任务名} --fill` 或 `gh pr ready ${任务名}`），轮询确认检查已注册（`until [ "$(gh pr checks ${任务名} --json name --jq 'length' 2>/dev/null || echo 0)" -gt 0 ]; do sleep 3; done`；严禁直接 `until gh pr checks ${任务名}`，因 pending 返回退出码 8、失败返回 1 会死循环）后执行 `gh pr checks ${任务名} --watch`（确认 `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台全绿），全绿后 `gh pr merge ${任务名} --merge`（不要传 `--delete-branch` 以免 worktree 内切回 `main` 报错）；验收者在 `origin/main` 的干净克隆上核验该里程碑及三平台 CI 运行记录。终态之后、接力之前，主 agent 先执行 `git add -A docs/${任务名} && (git diff --cached --quiet || git commit -m "docs(${任务名}): record terminal status")` 并确认 `git status --porcelain` 为空；仅当终态 status 为 `已完成` 时执行 `git fetch origin && git merge --no-edit origin/main && git push origin HEAD:main`（若推送被拒则重新 `git fetch origin && git merge --no-edit origin/main` 后重试直至成功）；非 `已完成` 终态只执行 `git push -u origin ${任务名}`，严禁推送 `main`。`.deps/{delta,layout,locus,headless}` 为只读上游符号链接，严禁修改其内任何文件或无路径裸跑 `moon info`（统一运行 `bash scripts/update-mbti.sh`）。队列文档本身只在主仓库根改动，不在本 worktree 改动。
```

## 循环派发模板

```
生成循环任务：
${范围}，深度求证其中指出的所有问题，如果问题存在就进行修复。特别注意：`fluxionlab/delta`、`fluxionlab/layout`、`fluxionlab/locus`、`fluxionlab/headless` 是我们自己的框架，如果是因为上游框架原因导致问题无法解决，应该直接提出需求，我们可以修改框架来支持，不能用其他方法强行绕过。如果发现对上游框架有需求，你应该立即停止生成任务，到主仓库根队列文档 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v5/prism-v5.md`「队列」表中将 `${任务名}` 状态改为 `已终止` 并按队列文档第 0 步同步，然后使用 `Please execute /Users/draco/Work/fluxionlab/prism/main/docs/prism-v5/prism-v5.md` 作为 prompt 启动一个新的 chat，只要启动就可以结束。**使用 `/Users/draco/Work/fluxionlab/prism/main/prompt/skill/new-antigravity-session.md` 中的方法来启动新的 chat，启动参数 `-w /Users/draco/Work/fluxionlab/prism/main`。**

注意：
1. 一定使用 ${任务名} 作为任务名.
2. 启动新 session 的部分使用 `/Users/draco/Work/fluxionlab/prism/main/prompt/skill/new-antigravity-session.md` 的版本.
3. 如果正常生成任务，完成后应该直接启动新 session 执行 Task 1.
4. 本循环任务属于队列 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v5/prism-v5.md`。生成任务文件时必须把该路径写入任务文件头部 `queue:` 字段，并把所有终止出口写成启动 `Please execute /Users/draco/Work/fluxionlab/prism/main/docs/prism-v5/prism-v5.md`（不要写成「终止，不启动新的 chat」）。
```

## 并列派发模板

```
建立并行监督（队列内嵌模式）：
使用全局 skill parallel-supervisor 的队列内嵌模式建立并行监督。${范围}，按该正文小节中的子项表建立，不要重新拆分、不要合并子项，也不要重新判定改动面。

注意：
1. 一定使用 ${任务名} 作为监督名，并列文档为 prompt/${任务名}.md。范围中的「本文」指队列文档 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v5/prism-v5.md`。
2. 本批次属于队列 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v5/prism-v5.md`：建立时必须把 `queue: /Users/draco/Work/fluxionlab/prism/main/docs/prism-v5/prism-v5.md` 写入并列文档头部，汇合终止句写成启动 `Please execute /Users/draco/Work/fluxionlab/prism/main/docs/prism-v5/prism-v5.md`；队列接力使用 `/Users/draco/Work/fluxionlab/prism/main/prompt/skill/new-antigravity-session.md` 的版本，启动参数 `-w /Users/draco/Work/fluxionlab/prism/main`。
3. 全部扇出即完成，不要等待，不要自己执行 Task 1，也不要自己执行「分支」或「汇合」一节。
4. 扇出模板中按 parallel-supervisor 的自有框架条款示例写入自有框架条款（框架：`fluxionlab/delta`、`fluxionlab/layout`、`fluxionlab/locus`、`fluxionlab/headless`）。
```

## 队列

来源：面向重度混合桌面应用（嵌入 CEF 浏览器子视图、硬件加速 WebRTC 实时视频流、跨线程异步 IPC 驱动与多窗口动态编排，如 `danwanspace/client-mbt`），在不破坏 `fluxionlab/prism` 既有全部 11 包公开契约与三平台（Linux C11 / macOS AppKit+Metal / Windows Win32+D3D11）零警告门禁的前提下，补齐 `prism` 通用原生子视图槽位（`NativeSurfaceSlot`）、双平面浮层合成与无边框子窗口弹窗、硬件零拷贝视频槽、跨线程安全唤醒（`request_frame`）、应用级多窗口生命周期与异步关闭拦截、无障碍稳定标识符（`NSAccessibilityIdentifier` / UIA `AutomationId`），以及外部多包 `moon.mod` 工程自定义 `#export_name` 转发与原生扩展打包能力。

| id | 优先级 | 状态 | 类型 | 任务名 | 依赖 | 隔离 | 范围 |
|---|---|---|---|---|---|---|---|
| Q-01 | P0 | 修复中 | 编排 | prism-native-slots-wake-and-a11y-id | 无 | worktree | 阅读本文 Q-01 正文 |
| Q-02 | P0 | 未修复 | 编排 | prism-macos-multiwindow-sandwich-and-video-host | Q-01 | worktree | 阅读本文 Q-02 正文 |

---

### 各项共同约定

- **环境、只读边界与文档门禁**：
  - 执行命令前确保 `export PATH="$HOME/.moon/bin:$PATH"`（需要 `node` 时自动纳入 `$HOME/.nvm/versions/node` 下最新 `bin`）。
  - `.deps/{delta,layout,locus,headless}` 为指向只读上游的依赖目录，严禁修改其内任何文件，严禁无显式包路径裸跑 `moon info`（统一使用 `bash scripts/update-mbti.sh`）。
  - **严格遵守 `scripts/check-docs.sh`、`scripts/check-rc-cleanup.sh` 与多脚本同步铁律**：
    1. `README.mbt.md`（须同步保持 `src/README.mbt.md` 一致）、`AGENTS.md`、`docs/agent-project-profile.md`、`docs/desktop-architecture-overview.md` 及 `src/`、`scripts/`、`platforms/`、`.github/` 中**绝对禁止出现任何机器私有用户主目录绝对路径**（如 `/Users/...`、`/home/...`、`C:\Users\...`）；
    2. 根包 `src/` 只暴露 `pub fn version() -> String`（`root_pub == 1`），业务构建器 API 一律放在 `@app`（`fluxionlab/prism/app`）；`"PRMS"` 等线协议的 `MAGIC`、`HEADER_SIZE`、`OFFSET`、`WIRE_` 常量只暴露在 `src/wire/`，**严禁**在 `src/app/` 中暴露或重导出（否则触发 `check-docs.sh` 的 `app_leaks` 门禁失败）；`A11yNodeOptions` 新增字段须带默认值（如 `identifier? : String = ""`）以保持既有调用 100% 向后兼容；
    3. 凡在 `src/` 新增持有闭包的结构体字段或容器（如 `native_slot` 的 `visible : () -> Bool`、`on_close_requested` 拦截闭包等），必须使用 `@delta.Scoped*` 或在 `OwnerScope::on_cleanup` 与 `AppSession::destroy_wire` 两处显式清零（`= None` / `.clear()`），确保 `bash scripts/check-rc-cleanup.sh` 静态闭包审计保持 `0` 违例、`0` 未知；
    4. 新增 C 共享源文件（如 `platforms/shared/prism_native_slot_tree.c`）必须同步加入 `scripts/build-macos-app.sh`、`scripts/build-windows-app.sh`、`scripts/test-native-hosts.sh`、`scripts/test-external-app.sh` 与 `scripts/verify-clean-clone.sh` 的全部显式 `SHARED_SRCS` 列表；新增 macOS 系统框架（`-framework CoreVideo -framework AVFoundation -framework IOSurface`）必须同步加入 `scripts/build-macos-app.sh`、`scripts/test-native-hosts.sh`、`scripts/test-external-app.sh` 与 `scripts/verify-clean-clone.sh` 的全部 4 处 macOS 编译链接参数。
  - 每个实现步与每个里程碑均须运行 `bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`bash scripts/check-rc-cleanup.sh`、`bash scripts/test-external-app.sh` 与 `bash scripts/verify-clean-clone.sh` 全绿（零编译警告）。
- **准入分类与价值判断（无人值守必填项，适配按性质拆分 `A + B` 类）**：
  - **准入分类（按主张的逻辑性质分别归类，同一任务兼有 A 类与 B 类，零 C 类）**：
    - **A 类（具体功能行为、协议编解码、跨线程唤醒并发交错、AppKit/Metal 像素回读与命中测试）**：由 `native`/`js`/`wasm-gc` 三后端同构单测、C11 协议编解码与边界模糊测试、macOS `NSEvent` 命中与像素回读测试、Windows 宿主编译测试、200 轮动态增删压测及 GitHub Actions 三平台 CI 直接判定。
    - **B 类（随代码演化的全仓结构不变量与导出集合完备性——优先复用/扩展既有 `scripts/` 门禁并输出非零分母计数，严禁另造一次性冗余脚本）**：
      1. *公开文档、零私有路径、根包 `root_pub == 1` 与 `src/app` `app_leaks == 0`*：复用 `scripts/check-docs.sh`，**人口结构性权威来源**为受控公开文档、全量 `src/**/pkg.generated.mbti` 及 `src/`、`scripts/`、`platforms/`、`.github/` 跟踪文件全集；
      2. *全仓 Perceus RC 闭包字段双路径对称清零*：复用 `scripts/check-rc-cleanup.sh`，**人口结构性权威来源**为 `src/**/*.mbt` 中全部持有函数/闭包类型的结构体字段与容器全集（核验 `OwnerScope::on_cleanup` 与 `AppSession::destroy_wire` 均显式清理，无法归类即判 `unknown` 失败）；
      3. *唯一根 `foreign_library` 归档 C-ABI 导出符号全集（`Q-01.6` 扩展）*：复用并扩展 `scripts/gen-external-wrapper.mjs` + `scripts/audit-native-symbols.mjs`，**人口结构性权威来源**为 `src/spine_native/spine_native.mbt` 与全部 `--extra-export-pkg` 包目录下非测试 `.mbt` 的 `#export_name` 声明全集，对照归档 `nm -g` / `dumpbin -symbols` 实际导出表核验 `moonbit_init == 1` 且 `exported == N/N`（`N > 0`，未知语法/类型直接报错退出）。
  - **信任基允许范围**：MoonBit `1.0` 编译器与标准库、`clang`/`cl.exe`/`nm`/`dumpbin.exe` 工具链、平台有文档的 OS API 语义，以及本仓已在三平台 CI 运行且经正反对照验证的 `scripts/{ci,check-docs,check-rc-cleanup,test-native-hosts,test-external-app,verify-clean-clone}.sh` 门禁。
  - **残余容忍**：`0`（`unknown = 0`、Perceus RC 泄漏、`PRISM_ERR_REENTRANCY` 重入违例、线协议未对齐/越界、浮层遮挡/误吞点击、跨线程唤醒竞态、符号漏导出或三平台 CI 失败容忍度均为 `0`）。
  - **全查/抽样策略**：确定性门禁与全量测试套件 100% 全查执行，禁止抽样跳过。
  - **付费验证上限**：`0 美元`。
  - **范围判定与降级分支**：`Q-01` 专注跨平台同构核心、8 字节对齐二进制协议、C-ABI 契约、C11 共享层、Windows 兼容解码与 `gen-external-wrapper.mjs` / `audit-native-symbols.mjs` 自定义导出转发审计；`Q-02` 在 `Q-01` 契约之上交付 macOS AppKit 三层 `NSView` 三明治（含每槽位裁剪子容器）、非激活无边框子 `NSPanel`、硬件 `CVPixelBuffer`/`IOSurface` 视频槽、应用级多窗口控制器与外部扩展 `.app` 打包脚本；核心不变量无降级分支。

---

### Q-01 正文

**目标**：在 MoonBit 同构层、`wire` 协议、`spine_native` C-ABI、C11 共享解码器（`platforms/shared/`）、Windows 宿主兼容层与 `scripts/gen-external-wrapper.mjs` 中，建立原生子视图槽位（`NativeSurfaceSlot`）、双平面浮层命中与合成接缝、跨线程安全帧唤醒、MoonBit 侧多窗口与异步关闭拦截协议、无障碍稳定 `a11y_id` 标识符及外部工程自定义 `#export_name` 转发能力：

1. **跨线程安全唤醒注册表（`prism_register_wake` / `prism_unregister_wake` / `prism_request_frame`）**：
   - 对照 `fluxionlab/basis` 已验证的持久化线程安全唤醒设计，在 `src/spine_native/spine_abi.h`、`spine_stub.c` 与 `platforms/shared/prism_spine_bridge.{h,c}` 中新增按 64 位代际 `window_handle`（及全局 `0` 广播或指定句柄）注册的线程安全唤醒回调（`prism_wake_fn(void *user_data, uint64_t window_handle)`）：
     - 内部以互斥锁 + 在途回调计数（`in_flight` 条件变量排空）保护注册与注销：`unregister_wake` 校验 `expected_user_data` 并等待同槽在途回调全部返回后再退出，绝不发生悬垂指针调用；`prism_request_frame(window_handle)` 在**释放内部互斥锁之后**调用唤醒回调，使任何后台 POSIX/Win32 工作线程（如 IPC 管道读取线程、SQLite 线程、CEF 回调）或 MoonBit 主线程代码均可安全请求下一帧而不触碰非原子 Perceus RC。
     - **跨平台 C11 头文件约束（必守）**：`scripts/test-native-hosts.sh` 静态禁止 `src/spine_native` 与 `platforms/shared` 出现 `#include <windows.h>`，同时 Windows MSVC `cl.exe -std:c11` 无 `<pthread.h>`、macOS Apple Clang 无 C11 `<threads.h>`。因此在 `#if !defined(_WIN32)` 下使用 `<pthread.h>`（`PTHREAD_MUTEX_INITIALIZER` / `PTHREAD_COND_INITIALIZER`）；在 `#if defined(_WIN32)` 下**不** `#include <windows.h>`，而是直接前向声明 ABI 恒定的 `kernel32` 轻量同步原语（`typedef struct { void *Ptr; } prism_srwlock_t;` 与 `prism_condvar_t`，静态零初始化 `{0}`，配合 `__declspec(dllimport)` 声明 `AcquireSRWLockExclusive`、`ReleaseSRWLockExclusive`、`SleepConditionVariableSRW`、`WakeAllConditionVariable`），零平台头文件泄漏且三平台零初始化竞态通过。
     - 在 MoonBit `@app` 门面暴露 `ViewCtx::request_frame(self) -> Bool` 与 `DesktopRuntime::request_frame(self, WindowHandle) -> Bool`。

2. **一等公民原生外部表面槽位（`NativeSurfaceSlot`）与 `"PRMS"` 增量二进制下行协议**：
   - 在 `@app`（及底层会话表）新增声明式槽位绑定 API（如 `pub fn native_slot(ctx : ViewCtx, slot_id~ : Int32, kind? : NativeSlotKind, z_order? : Int32, corner_radius? : Double, visible? : () -> Bool) -> BoxBuilder`，其中 `NativeSlotKind` 含 `ExternalView` [编码 `1`，用于 CEF `NSView`/`HWND` 等外部原生控件] 与 `VideoSurface` [编码 `2`，用于硬件加速视频帧槽]）：
     - 槽位复用常规 `@layout` 节点参与 Flexbox/Grid 排版；每帧排版与 `@locus.SceneGraph` 提交后，自动读取该节点的世界坐标矩形 `(x, y, width, height)`、祖先裁剪矩形（含 `ScrollView` / `SplitPane` 裁剪交集，若完全裁掉或 `Display::None` 则有效可见性为隐藏）及有效显隐状态。
     - 当所属 `@delta.OwnerScope` 卸载或窗口销毁时，`on_cleanup` 自动注销槽位并在下一批 `"PRMS"` 更新中发出移除记录，纳入 `SessionDiagnostics::is_strictly_clean()` 审计。
   - 在 `src/wire/` 与 `platforms/shared/` 新增 8 字节对齐小端 `"PRMS"` v1（`NativeSlotUpdate`，magic `0x534D5250`）编解码器与 C11 镜像表（`prism_native_slot_tree.{h,c}`），并通过可选 vtable `prism_window_native_slot_vtable_t`（`on_native_slot_update`）在 `window_render_frame` / `window_dispatch_event_wire` 中下发（严守 `in_host_callback` 非重入保护）。

3. **双平面浮层分离（`Base` vs `Overlay`）与 O(1)/O(K) 浮层点击穿透查询接缝**：
   - 直接复用上游 `fluxionlab/locus`（`d160a940a47f9b01c1176d46c8dadd35060de174`）已就绪的一等渲染平面分区与子树/平面命中原语（`@locus.{BASE_PLANE, SceneGraph::set_plane, SceneGraph::flush_frame_by_plane, SceneGraph::mark_plane_full_viewport_dirty, build_display_list_for_plane, build_display_list_with_stats_for_plane, hit_test_subtree, hit_test_subtree_xy, hit_test_plane, hit_test_plane_xy}`），解决单画布宿主中「原生子视图（如 CEF `NSView`）盖住同画布内自绘浮层（`OverlayLayer`：`Popover`、`ContextMenu`、HUD、模态遮罩）」的合成遮挡问题，支持可选的 **双平面帧提交模式**（`DesktopRuntime` / `AppSession` 可按窗口配置开启 `split_overlay_plane : Bool`，默认 `false` 保持 100% 既有单画布行为兼容）：
     - 当 `split_overlay_plane == true` 时，主画布 `"PRMF"` `on_frame_commit` 仅光栅化 `OverlayLayer` 根子树之外的常规基底图元，而 `OverlayLayer` 根子树单独增量生成一份标准 `"PRMF"` `FrameCommit` 经可选回调 `on_overlay_frame_commit` 下发（共享同一四方文本句柄池与图片池引用计数，两平面都确认/拒绝后统一推进句柄退休，严防文本或图片提前释放！）。
     - 同时暴露非重入查询接口 `prism_window_hit_test_overlay(uint64_t window_handle, double logical_x, double logical_y) -> int32_t`（返回 `1` 表示该点命中活跃浮层面板或启用了拦截背景的 `DismissScrim`/模态遮罩，返回 `0` 表示浮层透明空白区应直接穿透到底层原生子视图），以及 `HostEvent::ExternalFocusChanged(slot_id, focused)`（供原生宿主在用户点击外部子视图使 `firstResponder` 移入外部控件时，通知 `Prism` `FocusManager` 与当前 `TextEditorView` 干净失焦并停止光标闪烁）。

4. **MoonBit 驱动的多窗口 / 无边框子弹窗生命周期 vtable 与异步关闭拦截（`CloseRequested`）**：
   - 新增 `HostEvent::CloseRequested`（编码新 `EVENT_TAG_CLOSE_REQUESTED`）：允许应用通过 `ViewCtx::on_close_requested((() -> Bool))` 注册关闭拦截器——若未注册或返回 `true` 则立即按既有语义关闭窗口；若返回 `false`（例如浏览器需先异步通知所有 CEF 标签 `CloseBrowser` 并等待 `on_before_close` 排空），窗口保持存活并在异步排空完成后由 MoonBit 调用新增的宿主生命周期请求关闭该窗口。
   - 新增可选 `prism_window_lifecycle_vtable_t`（从 MoonBit 请求宿主：① 新建顶级原生窗口 `request_open_window`；② 新建锚定在父窗口指定逻辑矩形上的无边框透明子弹窗 `request_open_child_popup` 及更新锚点矩形 `request_update_child_popup_frame`；③ 动态更新窗口标题 `request_set_window_title` 与确认关闭窗口 `request_close_window`）。注意：vtable 回调内严禁同步重入 MoonBit，宿主应入队在当前帧/事件返回后执行原生窗口创建或销毁。

5. **无障碍稳定标识符 `a11y_id`（`NSAccessibilityIdentifier` / UIA `AutomationId`）**：
   - 在 `src/a11y/`（`A11yNodeOptions`、`A11yTree::set_identifier`）、`@app` 构建器（`BoxBuilder::a11y_id`、`ButtonBuilder::a11y_id`、`TextBuilder::a11y_id`、`text_editor(..., a11y_id?)`）与 `"PRMA"` 线协议（及 `platforms/shared/prism_a11y_tree.{h,c}`、`platforms/macos/prism_macos_a11y.m` `-[PrismA11yElement accessibilityIdentifier]`、`platforms/windows/` UIA `UIA_AutomationIdPropertyId`）中完整打通 UTF-16 `identifier` 字符串增量同步与单测验证。

6. **`scripts/gen-external-wrapper.mjs`、`scripts/audit-native-symbols.mjs`（及 `build-macos-app.sh` / `build-windows-app.sh`）支持转发与审计外部业务工程自定义 `#export_name`**：
   - 扩展 `scripts/gen-external-wrapper.mjs` 支持可选重复参数 `--extra-export-pkg <pkg_import_path>:<pkg_dir>`（并透传接入 `scripts/build-macos-app.sh` 与 `scripts/build-windows-app.sh`）：
     - 扫描 `<pkg_dir>` 下全部非测试 `.mbt` 文件（注意：**多文件包中允许部分辅助 `.mbt` 文件不含 `#export_name`**，按整包汇总后若显式指定的 `--extra-export-pkg` 整包导出数为 `0` 才报错；`spine_native.mbt` 仍要求 `>= 1`）；
     - 为每个外部导出包在生成的 `wrapper/moon.pkg` 中分配唯一下游导入别名（如 `@ext_export_0`、`@ext_export_1`，不硬编码 `@spine_native`），并在该包归属 `--extra-member` 模块时自动将其模块名补入 `wrapper/moon.mod` 的 `deps`，生成参数/返回类型与 `#borrow`/`#owned` 属性完全一致的转发函数；若与 `prism_*` 或业务符号自身重名、含未知 ABI 类型或非 `pub` 声明，立即报错退出（`unknown = fail`）；
     - 同步扩展 `scripts/audit-native-symbols.mjs`（及 `build-macos-app.sh`、`build-windows-app.sh`、`test-external-app.sh` 中的归档符号审计调用），同时校验 `spine_native.mbt` 与全部 `--extra-export-pkg` 声明的自定义 C 符号均已真实导出到唯一 `.a`/`.lib` 归档中（`moonbit_init == 1` 且无任何自定义导出被 DCE 裁掉），并在 `scripts/test-external-app.sh` 中增加多文件包自定义 `ext_app_ping` / `ext_app_push_bytes` `#export_name` 的端到端测试。

**边界**：保持 `platforms/macos/` 与 `platforms/windows/` 既有全部测试 100% 编译与运行通过（本任务在 `platforms/macos/` 只补 `accessibilityIdentifier` 一处属性与新共享桥接字段的默认兼容初始化；复杂的 macOS 三层 `NSView` 三明治、子 `NSPanel`、硬件视频槽与多窗口控制器留给 `Q-02`）。
**验收约束**：`bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`bash scripts/check-rc-cleanup.sh`、`bash scripts/test-external-app.sh` 与 `bash scripts/verify-clean-clone.sh` 全部零警告通过，且 PR 在 GitHub Actions `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台全绿合入 `main`。
**价值判断**：遵循「各项共同约定」。

---

### Q-02 正文

**目标**：基于 `Q-01` 落地的协议与 C-ABI，在 `platforms/macos/` 与 `scripts/build-macos-app.sh` 中完整实现 macOS 三层 `NSView` 三明治合成（原生外部 `NSView` 槽位 + 透明点击穿透顶层浮层画布）、无边框透明子 `NSPanel` 跨窗边缘弹窗、`CVPixelBuffer`/`IOSurface` 零 CPU 拷贝硬件视频渲染槽、应用级多窗口 AppKit 运行循环控制器与外部原生扩展打包能力，并通过真实像素、命中与 200 轮零泄漏测试验证：

1. **三层翻转 `NSView` 三明治合成、每槽位独立裁剪容器、帧后 `NativeSurfaceSlot` 几何同步与 `firstResponder` 焦点协调**：
   - 在 `platforms/macos/prism_macos_host.{h,m}` 中支持开启双平面与原生槽位宿主模式：
     - **Layer 0（底层基底面 `PrismHostView`）**：渲染窗口主壳层、分栏、工具栏与侧边栏。
     - **Layer 1（中层 `PrismNativeSlotContainerView`，`isFlipped == YES`）**：为每个 `slot_id` 维护一个专属的**每槽位裁剪子容器 `NSView`**（`isFlipped == YES`、`wantsLayer = YES`、`masksToBounds = YES`，定位在该槽位的翻转逻辑矩形 `(x, y, w, h)` 并承载祖先裁剪交集与 `cornerRadius`，不直接污染外部子视图自身的 `CALayer`）：
       - 暴露 `NSView *prism_macos_host_ensure_slot_view(prism_macos_host_t *host, int32_t slot_id)`（供 CEF 等外部引擎在 `OnAfterCreated` 之前即可拿到已挂入窗口层树的父容器 `NSView*` 传入 `CefWindowInfo::SetAsChild(slot_view, CefRect(0, 0, w, h))`）以及 `prism_macos_host_attach_external_view(host, slot_id, NSView *view)` / `detach_external_view(host, slot_id)`（挂载的外部 `view` 始终填满槽位子容器本地 `(0, 0, w, h)`，从而彻底消除 `isFlipped` 与 AppKit 左下角坐标系的上下翻转错位！）；
       - **严格在 `on_frame_commit` / `on_overlay_frame_commit` 回调全部返回并完成帧确认之后**（零 `PRISM_ERR_REENTRANCY` 重入风险），按 `"PRMS"` 最新槽位镜像同步各槽位容器与外部子视图的 `frame`、裁剪与 `hidden` 状态，并支持注册可选的帧后槽位可见性/尺寸变更 C 观察回调（供外部宿主同步调用如 CEF `WasHidden(!effective_visible)` / `NotifyScreenInfoChanged()`）。
     - **Layer 2（顶层透明浮层面 `PrismOverlayHostView`，`isFlipped == YES`）**：采用预乘 Alpha `bg_a = 0` 与 `CAMetalLayer.opaque = NO`（及 CG 回退透明绘制），以 `NSWindowAbove` 锚定在 Layer 1 之上，专门光栅化 `on_overlay_frame_commit` 下发的浮层指令（无浮层变更时 `is_noop` 零绘制、0 Hz 空闲）；重写 `-[PrismOverlayHostView hitTest:]`，调用 `prism_window_hit_test_overlay`——未命中活跃浮层/遮罩时返回 `nil`，使鼠标点击、悬停、滚轮与触控手势无损直通 Layer 1 的外部原生 `NSView` 或 Layer 0 的基底控件！
     - **焦点协调**：KVO/通知监听 `NSWindow.firstResponder`——当 `firstResponder` 进入 Layer 1 内某个已挂载的外部 `NSView`（或其后代视图）时，自动向 MoonBit 派发 `HostEvent::ExternalFocusChanged(slot_id, true)` 使 `Prism` 内部编辑器失焦停闪；当 MoonBit 侧重新聚焦 `Prism` 编辑器/控件或收到焦点拉回请求时，自动调用 `[window makeFirstResponder:baseHostView]`。

2. **非激活无边框透明子 `NSPanel` 弹窗宿主（`addChildWindow:ordered:NSWindowAbove` + IME 焦点保持 + 外部点击收起）**：
   - 接入 `Q-01` 的 `request_open_child_popup` / `request_update_child_popup_frame`：创建 `NSPanel`（默认 `NSWindowStyleMaskBorderless | NSWindowStyleMaskNonActivatingPanel`、`becomesKeyOnlyIfNeeded = YES`、`opaque = NO`、`backgroundColor = clearColor`、`bg_a = 0`、`hasShadow = YES`）并通过 `[parentWindow addChildWindow:childPanel ordered:NSWindowAbove]` 挂载在父窗口之上——确保父窗口地址栏/编辑器正在进行中日韩输入法（`markedText`）组合输入并弹出下拉建议面板时，**绝不抢夺父窗口 `keyWindow` 或打断 IME 组合态**；
   - 将父窗口逻辑锚点矩形精确转换为全局屏幕坐标（支持超出父窗口边界展开，父窗口移动/缩放/关闭时自动联动跟随或清理），并通过窗口内本地鼠标事件监听（覆盖点击 Layer 1 外部原生 `NSView` 的情形）在用户点击子弹窗与锚点之外区域时向 MoonBit 派发外部点击收起事件。

3. **硬件加速视频表面槽（`NativeSlotKind::VideoSurface` -> `IOSurface` / `CVPixelBuffer` GPU 渲染）**：
   - 在 `platforms/macos/` 提供零 CPU CoreGraphics 位图拷贝的视频帧投递 C API：
     - `prism_macos_host_submit_video_cvpixelbuffer(host, slot_id, CVPixelBufferRef pixel_buffer)`；
     - `prism_macos_host_submit_video_nv12(host, slot_id, int32_t width, int32_t height, const uint8_t *y_plane, int32_t y_stride, const uint8_t *uv_plane, int32_t uv_stride, int32_t full_range)`（内部基于 `IOSurface` 支持的 `CVPixelBufferPool` 区分 `full_range == 0` -> `kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange` `'420v'` [ITU-R BT.601/709 视频有限范围 `Y` `16..=235`] 与 `full_range != 0` -> `kCVPixelFormatType_420YpCbCr8BiPlanarFullRange` `'420f'`，经 `AVSampleBufferDisplayLayer` 或轻量 Metal YUV->RGB 图层在 Layer 1 对应 `VideoSurface` 槽位直接由 GPU 合成显示，`contentsGravity = kCAGravityResizeAspect` 可配）。

4. **应用级多窗口 AppKit 运行循环控制器（`prism_macos_app_t`）、`HEADLESS` 离屏保证与异步关闭/外部泵接缝**：
   - 新增应用级协调器 API（保留既有单窗口 `prism_macos_host_run_loop` 100% 兼容）：
     - 管理同一进程内多个并发 `prism_macos_host_t*` 窗口的创建、挂载 `CADisplayLink`/回退定时器、菜单栏随 `keyWindow` 切换与独立销毁（关闭非最后一个窗口不会提前终止 `[NSApp run]`）；
     - **完整兼容 `PRISM_MACOS_WINDOW_MODE_HEADLESS`**：在无头离屏测试模式下，`prism_macos_app_t`、`request_open_window`、`request_open_child_popup`、`ensure_slot_view` / `attach_external_view` 与 `submit_video_nv12` 均确定性运行且绝不将可见窗口推上物理桌面或抢占屏幕焦点；
     - 完整对接 `Q-01` 的 `prism_register_wake`（使用线程安全 `CFRunLoopSourceRef` 注册于 `kCFRunLoopCommonModes` 或 `dispatch_async_f(dispatch_get_main_queue(), ...)` 合并唤醒目标窗口重绘）、`prism_window_lifecycle_vtable_t`（延迟到帧/事件回调返回后安全执行原生开窗/关窗/改标题）以及 `windowShouldClose:` -> `HostEvent::CloseRequested` 异步关闭拦截与 `applicationShouldTerminate:` 外部退出钩子、可选外部 RunLoop Pre/Post Tick 钩子（供 CEF `external_message_pump` 协同泵送）。

5. **升级 `scripts/build-macos-app.sh` 原生扩展打包选项与全链路实证门禁**：
   - 在保留 `Q-01.6` `--extra-export-pkg` 与既有必选/可选参数 100% 兼容的前提下，为 `scripts/build-macos-app.sh` 增加可选扩展开关：
     - `--principal-class <ClassName>`（写入 `Info.plist` `NSPrincipalClass`，默认仍为 `NSApplication`）；
     - `--extra-native-src <file>`（可重复传入业务自定义 `.c` / `.m` / `.mm` / `.cc` 源文件一并编译链接，自动在含 `.mm`/`.cc` 时链接 `-lc++`）；
     - `--extra-cflags <flags>` 与 `--extra-ldflags <flags>`；
     - `--custom-main`（当业务提供自定义 `main.m`/`main.mm` 驱动 `prism_macos_app_t` 与 CEF `CefScopedLibraryLoader` 时，跳过默认内置 `prism_demo_app.m` 入口）。
   - **实证测试（写入 `platforms/macos/test_macos_host.m` 与 `scripts/test-external-app.sh`）**：
     - 真实挂载一个自定义点击计数 `NSView` 到 Layer 1 `NativeSurfaceSlot`：验证 Layer 2 透明浮层打开时浮层区域像素正确覆盖在子 `NSView` 之上且点击命中浮层，而点击浮层外子 `NSView` 区域直接触发子 `NSView` 的 `mouseDown:` 且触发 `ExternalFocusChanged` 失焦协调；
     - 验证无边框子 `NSPanel` 超出父窗口底边展开、坐标转换精确且随父窗关闭零泄漏回收；
     - 验证向 `VideoSurface` 槽投递合成 NV12（如纯红/纯绿/棋盘格 YUV420）帧后层树正常挂载且 200 轮槽位动态增删/视频投递后 `CVPixelBuffer`/图层/四方池/Perceus RC 计数严格清零；
     - 验证后台 `pthread` 连续调用 `prism_request_frame` 唤醒 0Hz 空闲窗口完成帧提交，以及多窗口 `CloseRequested` 首次拦截返回 `NO`、异步确认后干净关闭；
     - 同步更新 `README.mbt.md`（及 `src/README.mbt.md`）与 `docs/desktop-architecture-overview.md`（确保 `scripts/check-docs.sh` 零私有路径、零断链通过）。

**边界**：不引入任何第三方 C/ObjC 依赖（仅使用 macOS 系统自带 `Cocoa`/`QuartzCore`/`Metal`/`CoreVideo`/`AVFoundation`/`IOSurface` 框架），不破坏 `platforms/windows/` 与 C11 既有全部门禁。
**验收约束**：`bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`bash scripts/check-rc-cleanup.sh`、`bash scripts/test-external-app.sh` 与 `bash scripts/verify-clean-clone.sh` 全部零警告通过，且 PR 在 GitHub Actions `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台全绿合入 `main`。
**价值判断**：遵循「各项共同约定」。
