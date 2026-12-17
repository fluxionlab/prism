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

   3.3. **渲染与启动**：按该行 `类型` 选用对应派发模板（`编排` / `循环` / `并列`），把模板中的 `${任务名}` 换成该行任务名、`${范围}` 换成该行范围原文、`${执行目录}` 换成该行执行目录；仅 `隔离`=`worktree` 的 `编排` 项保留「编排派发模板」第 6 条，其它情况删去第 6 条。用「会话启动」中的方法启动新 session，启动参数取「会话启动参数」并把其中的 `-w` 目录改为 `${执行目录}`，prompt 为填好的模板。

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
1. 一定使用 ${任务名} 作为任务 slug（任务文件 docs/${任务名}/${任务名}-task.md）。范围中的「本文」指队列文档 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v3/prism-v3.md`（请从该绝对路径或当次检出的 `docs/prism-v3/prism-v3.md` 读取「各项共同约定」及对应的 Q-xx 正文）。
2. 模型放置：主 agent Gemini 4 Neon / High；独立评审 Gemini 4 Neon / High；工作者 Gemini 4 Neon / High；验收者 Gemini 4 Neon / High。在 Antigravity 内派发子角色时使用 `invoke_subagent`（`TypeName: "self"`, `Model: "inherit"`，brief 中写明本任务执行目录 `${执行目录}` 以便子角色每次 `run_command` 先 `cd "${执行目录}"`），并用 `send_message` 实现同一步续用与双工问答。
3. 本任务属于队列 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v3/prism-v3.md`。生成任务文件时，在「任务」一节的「任务特定说明」里写入下面这段接力条款（原文），并在 retro.md 的运行标题之后重复一次：「本任务属于队列 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v3/prism-v3.md`。主 agent 在任何终止出口（状态头 status 为 已完成、停止尝试、不可实现 或 协议失败）写入终态总结并向用户报告之后、启动接力会话之前，必须先把 `docs/${任务名}/` 的终态记录提交落盘（执行 `git add -A docs/${任务名} && (git diff --cached --quiet || git commit -m "docs(${任务名}): record terminal status")` 并确认 `git status --porcelain` 为空；若本任务直接在 `main` 分支执行，紧接着执行 `git pull --rebase origin main && git push origin main` 将该纯文档终态记录推送至远端，无需重跑 CI；若本任务在隔离 worktree 执行，仅当终态 status 为 `已完成` 时按第 6 条将终态记录合入并推送 `main`，当终态 status 为 `停止尝试`、`不可实现` 或 `协议失败` 时只执行 `git push -u origin ${任务名}` 保留分支与 worktree 现场，严禁将未验收通过的分支推送至 `main`）。完成上述终态记录同步后，使用 `/Users/draco/Work/fluxionlab/prism/main/prompt/skill/new-antigravity-session.md` 中的方法启动一个新的 chat（执行 `bash /Users/draco/Work/fluxionlab/prism/main/prompt/skill/new_antigravity_session.sh -w /Users/draco/Work/fluxionlab/prism/main --model gemini-4-neon-high 'Please execute /Users/draco/Work/fluxionlab/prism/main/docs/prism-v3/prism-v3.md'`），只要启动并确认输出 conversationId 就可以结束，不要自己执行队列文档。主会话中断后恢复的主 agent 到终态时同样执行本条。」
4. 生成后不要停下等待用户：立即按任务文件「主 agent」段的「首次进入」开始立项，并全程作为主 agent 运行到终态，终态后按第 3 条接力。若 docs/${任务名}/${任务名}-task.md 已经存在（上一个主会话中断），不要重新生成，按「主会话中断后的恢复」继续。
5. 生成阶段无法完成（准入分类或价值判断写不出、前置资源不满足等需要用户决定的情况）时不要向用户提问：把原因写进 docs/${任务名}/retro.md（目录不存在则创建；不要写任务文件和方案文档），到主仓库根的队列文档 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v3/prism-v3.md`「队列」表中把任务名为 ${任务名} 的一行状态改为`已终止`并按队列文档第 0 步同步改动，然后用第 3 条的方法启动 `Please execute /Users/draco/Work/fluxionlab/prism/main/docs/prism-v3/prism-v3.md`，启动即结束。重新派发时沿用同一 slug 与目录（只留下 retro.md、没有任务文件的目录不算已有任务），不改用 -v2 等新 slug。
6. 本任务在隔离 worktree `${执行目录}`（分支 `${任务名}`，从 `main` 切出）上执行，不直接改动 `main`：检查点提交推送到 `origin ${任务名}`（若修改了 `platforms/`，建议在首个里程碑推送后开启草稿 PR `gh pr create --draft --base main --head ${任务名} --fill` 尽早验证 `windows-latest` 与 `ubuntu-latest` CI）。生成任务文件时把本条写进「任务特定说明」，并把「合入 main」作为最后一个里程碑的完成条件：工作者把最新 `origin/main` 合并进分支（`git fetch origin && git merge --no-edit origin/main`，不用 rebase），`bash scripts/ci.sh` 与 `bash scripts/check-docs.sh` 通过后先 `git push -u origin ${任务名}`，创建或转正 PR（`gh pr create --base main --head ${任务名} --fill` 或 `gh pr ready ${任务名}`），轮询确认检查已注册（`until [ "$(gh pr checks ${任务名} --json name --jq 'length' 2>/dev/null || echo 0)" -gt 0 ]; do sleep 3; done`）后执行 `gh pr checks ${任务名} --watch`（确认 `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台全绿）后 `gh pr merge ${任务名} --merge`（不要传 `--delete-branch`）；验收者在 `origin/main` 的干净克隆上核验。终态之后、接力之前，主 agent 先执行 `git add -A docs/${任务名} && (git diff --cached --quiet || git commit -m "docs(${任务名}): record terminal status")` 并确认 `git status --porcelain` 为空；仅当终态 status 为 `已完成` 时执行 `git fetch origin && git merge --no-edit origin/main && git push origin HEAD:main`（若因并行任务刚刚推送导致 push 被拒，重新执行 `git fetch origin && git merge --no-edit origin/main` 后重试 `git push origin HEAD:main` 直至成功）；非 `已完成` 终态只执行 `git push -u origin ${任务名}`，严禁推送 `main`。`.deps/{delta,layout,locus}` 为只读上游符号链接，严禁修改其内任何文件或无路径裸跑 `moon info`（统一运行 `bash scripts/update-mbti.sh`）。队列文档本身只在主仓库根改动，不在本 worktree 改动。
```

## 循环派发模板

```
生成循环任务：
${范围}，深度求证其中指出的所有问题，如果问题存在就进行修复。

注意：
1. 一定使用 ${任务名} 作为任务名.
2. 启动新 session 的部分使用 `/Users/draco/Work/fluxionlab/prism/main/prompt/skill/new-antigravity-session.md` 的版本.
3. 如果正常生成任务，完成后应该直接启动新 session 执行 Task 1.
4. 本循环任务属于队列 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v3/prism-v3.md`。生成任务文件时必须把该路径写入任务文件头部 `queue:` 字段，并把所有终止出口写成启动 `Please execute /Users/draco/Work/fluxionlab/prism/main/docs/prism-v3/prism-v3.md`。
```

## 并列派发模板

```
建立并行监督（队列内嵌模式）：
使用全局 skill parallel-supervisor 的队列内嵌模式建立并行监督。${范围}，按该正文小节中的子项表建立，不要重新拆分、不要合并子项，也不要重新判定改动面。

注意：
1. 一定使用 ${任务名} 作为监督名，并列文档为 prompt/${任务名}.md。范围中的「本文」指队列文档 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v3/prism-v3.md`。
2. 本批次属于队列 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v3/prism-v3.md`：建立时必须把 `queue: /Users/draco/Work/fluxionlab/prism/main/docs/prism-v3/prism-v3.md` 写入并列文档头部，汇合终止句写成启动 `Please execute /Users/draco/Work/fluxionlab/prism/main/docs/prism-v3/prism-v3.md`。
3. 全部扇出即完成，不要等待，不要自己执行 Task 1，也不要自己执行「分支」或「汇合」一节。
```

## 队列

来源：依据 [`docs/agent-project-profile.md`](../agent-project-profile.md)、[`docs/desktop-architecture-overview.md`](../desktop-architecture-overview.md) 与六仓完工后穿透审计结论，全面闭环 `fluxionlab/prism` 面向独立桌面产品开发的真窗交互与工程化接入能力：接通 macOS 真实物理键盘 `NSTextInputContext` 输入法与双端 `Option`/`AltGr` 国际键盘字符、修复 macOS CoreText 尾换行空行与 VSync 输入法候选框滞后、接通真窗 GPU 设备丢失自动恢复与单调动画时钟（驱动默认延迟 `Tooltip` 与平滑滚动）、修复 `FocusManager::bind_list` Perceus RC 自环与静态检查绕过漏洞、规范 macOS 第 0 槽应用菜单与焦点优先快捷键路由、开放 MoonBit 图片池注册解码 API，并提供无需 Fork 即可挂载外部多包 `moon.mod` 业务根视图的桌面 `.app`/`.exe` 打包链路。

| id | 优先级 | 状态 | 类型 | 任务名 | 依赖 | 隔离 | 范围 |
|---|---|---|---|---|---|---|---|
| Q-01 | P0 | 已修复 | 编排 | prism-core-clock-rc-and-widgets | 无 | worktree | 阅读本文 Q-01 正文 |
| Q-02 | P0 | 已修复 | 编排 | prism-native-ime-text-gpu-and-menu | 无 | worktree | 阅读本文 Q-02 正文 |
| Q-03 | P0 | 修复中 | 编排 | prism-image-api-and-external-app | Q-01, Q-02 | worktree | 阅读本文 Q-03 正文 |

### 各项共同约定

- **环境与门禁**：
  - 执行命令前设置 `export PATH="$HOME/.moon/bin:/Users/draco/.nvm/versions/node/v26.13.0/bin:$PATH"`。
  - `.deps/{delta,layout,locus}` 严格只读，严禁修改本仓外任何文件；干净克隆复验使用 `DELTA_DIR=/Users/draco/Work/fluxionlab/delta LAYOUT_DIR=/Users/draco/Work/fluxionlab/layout/main LOCUS_DIR=/Users/draco/Work/fluxionlab/locus/main bash scripts/ensure-deps.sh`。
  - **严格遵守 `scripts/check-docs.sh` 规范**：`README.mbt.md`（须同步保持 `src/README.mbt.md` 一致）、`AGENTS.md`、`docs/agent-project-profile.md`、`docs/desktop-architecture-overview.md` 及 `src/`、`scripts/`、`platforms/`、`.github/` 中**严禁写入任何本机用户主目录绝对路径**；根包 `src/` 只暴露 `version()`，且 `src/app/` 保留全部既有必需门面符号、零内部钩子与协议偏移常量泄漏。
  - 每步与每个里程碑均须运行 `bash scripts/ci.sh` 与 `bash scripts/check-docs.sh` 零警告通过。
- **准入分类与价值判断（无人值守必填项）**：
  - **准入分类**：全部为 **A 类**（完全由三后端同构测试、C11/macOS/Windows 原生宿主测试、独立外部多包 `moon.mod` 桌面应用构建与启动/退出烟测、静态 Perceus RC 门禁及三平台 GitHub Actions CI 客观判定）。
  - **残余容忍**：`0`（macOS 真键盘无法唤起 `NSTextInputClient`、`AltGr`/`Option` 可打印字符被吃掉、末尾 `\n` 光标停在旧行、GPU 设备丢失不自动恢复、Perceus RC 自环泄漏、外部 `moon.mod` 无法挂载自定义根或加载图片、编译警告与三平台 CI 失败容忍度均为 `0`）。
  - **抽样策略**：三后端与三平台宿主 100% 全量执行。
  - **付费验证上限**：`0 美元`。
  - **范围判定与降级分支**：首波并行的 `Q-01`（纯同构 MoonBit 核心与静态 RC 检查器）与 `Q-02`（纯 `platforms/` 原生宿主与 CI 脚本）**严格遵守零交集文件边界**，所有跨 MoonBit <-> `src/wire/` <-> `src/spine_native/` <-> `platforms/` 的接缝扩展统一放到依赖两者的 `Q-03` 完成，100% 杜绝并行合入冲突；核心不变量无降级分支。

### Q-01 正文

**目标**：在纯同构 MoonBit 层闭环国际键盘字符输入、单调时钟动画驱动、Perceus RC 零自环与静态检查加固、长会话容器内存清理及标准桌面控件滚轮/键盘交互（与并行 `Q-02` 零文件交集）：
1. **放行 `Option` / `AltGr`（`Ctrl+Alt`）国际键盘可打印字符（关闭 `[Prism-P0-1]` MoonBit 侧）**：
   - 修复 `src/app/blueprint.mbt`（`handle_editor_key_event`）及 `src/editor/`：当 `ev.text()` 含有非 ASCII 控制字符的真实可打印文本且 `!mods.meta()`、亦未命中已绑定的显式命令快捷键时，允许带 `alt`（macOS `Option+<key>`）或 `ctrl + alt`（Windows 国际键盘 `AltGr`）修饰的字符正常插入编辑器（同时继续拦截无 `alt` 的纯 `Ctrl+<key>` 控制组合以免插入乱码）。
2. **引入单调时钟步进驱动默认延迟 `Tooltip` 与平滑滚动 `ScrollView`（关闭 `[Prism-P1-5]`）**：
   - 在 `src/app/session.mbt` 及控件层打通单调时间戳推进接口（如 `AppSession::advance_clock(now_ms : Int64) -> Bool` 并在 `CaretBlink` 或帧推进中联动，同时提供 `has_active_timers_or_animations() -> Bool` 查询供 `Q-03` 宿主按需请求下一帧）：驱动已有的 `Tooltip::tick_time(now_ms)`（使默认 `delay_ms = 500L` 的 `Tooltip` 悬停到期自动打开）与 `ScrollView::step_smooth_scroll()`（使 `smooth_scroll = true` 的滚轮平滑收敛到 `target_scroll`）。
3. **消除 `FocusManager::bind_list` Perceus RC 强自环并堵住 `scripts/check-rc-cleanup.sh` 三处静态绕过（关闭 `[Prism-P1-4]`）**：
   - 重构 `src/focus/list_binding.mbt` 使 `list_bindings` 中存储的清理闭包不再反向强捕获 `FocusManager`（`self`），兑现 `FocusManager` 未调 `dispose()` 直接丢弃亦零强自环的契约。
   - 升级 `scripts/check-rc-cleanup.sh`（同步扩充 `--self-test` 正反例自检）：① 按每个构造函数路径独立核验 `on_cleanup` 清理覆盖而非跨同名类型所有函数求并集；② 覆盖 `FixedArray`、`Deque`、`Ref[Array[...]]` 及非 `priv` 的包内/公开容器条目结构体闭包字段；③ 对标记为 `subsystem-dispose` 的结构体校验其归属父结构体或作用域确实调用了 `.dispose()`（消除悬空免检漏洞）。
4. **长会话内存卫生、Windows UNC `file://` 拖拽修复、多指针捕获保护与桌面控件默认滚轮/快捷键完善（关闭 `[Prism-P1-6]`、`[Prism-P1-8]`、`[Prism-P1-10]` MoonBit 侧、`[Prism-P2-4]` 核心项）**：
   - 在 `AppSession` 每轮同步后排空或有界消费 `A11yTree.focus_notifications`（并纳入 `A11yDiagnostics::is_clean()` 断言）；在 `VirtualList` 的 `apply_splice`/`apply_set_at`/`apply_replace_all`/`apply_clear` 中同步剔除已不存在的 `pinned_keys`，消除长会话死键滞留与旧键复活。
   - 修复 `src/shell/dnd.mbt` 中 `normalize_local_path` 对标准 Windows UNC URI（`file://server/share/doc.txt` 与 `file:////server/share/doc.txt`）误剥离前缀的 Bug，并在 `Drop` / `DragLeave` 完成后及时释放 `DropRouter` 暂存载荷。
   - 修复 `src/app/session.mbt` 中副指针 `PointerMove`/`Wheel`/`Leave` 无条件覆盖 `active_pointer_id` 导致主指针拖拽捕获被提前释放的问题；修复 `src/app/facade.mbt` 中 `ViewCtx::set_menu_bar` 的 `on_cleanup` 无条件调用 `mb.clear()` 导致旧子作用域卸载时误清空新活跃作用域菜单栏的问题（按菜单栏绑定代次/所有权令牌仅在当前作用域仍为活跃持有者时 `clear`，闭合 `[Prism-P1-7]` MoonBit 侧）。
   - 为多行 `TextEditorView` 及 `VirtualList`/`VirtualTree`/`VirtualTable` 补齐默认滚轮（`Wheel`）滚动响应，为 `TextEditorView` 补齐桌面标准行首/行尾/文首/文尾与删至行首快捷键（macOS `Cmd+Left/Right/Up/Down/Backspace`、Windows `Ctrl+Home/End`、`PageUp/PageDown`），并为 `@app.button` 补齐可选 `disabled` 与键盘焦点 `Enter`/`Space` 激活支持。

**边界（与并行 `Q-02` 严格零交集）**：**只允许修改 `src/{focus,a11y,virtual,widgets,editor,shell,app}/`、`scripts/check-rc-cleanup.sh` 及 `docs/prism-core-clock-rc-and-widgets/`**；**严禁修改 `platforms/`、`src/wire/`、`src/spine_native/`、`scripts/test-native-hosts.sh`、`.github/`、`scripts/ensure-deps.sh`、`README.mbt.md` 或 `docs/desktop-architecture-overview.md`**。
**验收约束**：`bash scripts/ci.sh` 与 `bash scripts/check-docs.sh` 零警告全绿；新增测试完整覆盖 `AltGr`/`Option` 字符插入、500ms 延迟 `Tooltip` 与 `smooth_scroll=true` 收敛、`check-rc-cleanup.sh --self-test` 三类绕过反例拦截、`focus_notifications` 与 `pinned_keys` 归零、UNC `file://` 解析、多指针捕获保活及滚轮/快捷键交互；通过 `PR+CI` 合入 `main`。
**价值判断**：遵循「各项共同约定」。

### Q-02 正文

**目标**：在纯原生宿主与构建脚本层（`platforms/` + CI 脚本）闭环 macOS 真键盘 `NSTextInputContext` 输入法与双端 `Option`/`AltGr` 投递、macOS CoreText 尾换行空行对齐、VSync 合并下输入法候选框坐标同步、真窗 GPU 设备丢失自愈、macOS 应用菜单第 0 槽与焦点优先快捷键路由，以及 C11/MSVC 溢出与空闲唤醒治理（与并行 `Q-01` 零文件交集）：
1. **接通 macOS `keyDown: -> NSTextInputContext` 真窗输入法与双端 `Option`/`AltGr` 原生字符投递（关闭 `[Prism-P0-1]` 原生侧 & `[Prism-P1-10]` 原生侧）**：
   - 在 `platforms/macos/prism_macos_host.m`（`-[PrismHostView keyDown:]`）：当存在活跃文本输入目标时将按键交由 `[[self inputContext] handleEvent:event]` 处理，确保真实物理键盘能够唤起 macOS 拼音/日文/韩文候选输入法与 `Option+e` 等死键重音组合，且非组合快捷键/方向键与无输入焦点按键仍精确派发、不重复插入文本；同时在 `macos_dispatch_ns_key_event` 中允许不带 `Cmd`/`Ctrl` 的 `Option+<key>` 携带真实可打印字符。
   - 在 `platforms/windows/prism_windows_host.cpp`：允许 `AltGr`（`CTRL + ALT` 且无 `META`）产出的可打印 `WM_CHAR` 字符正常上送；在 `WM_KEYDOWN` 过滤 `VK_PROCESSKEY`（`0xE5`）组合期伪按键噪音；在 `vsync_coalescing = 1` 的 `PointerMove` 后同步检查 `SetCapture`/`ReleaseCapture` 状态变更；并在 macOS `windowDidResignKey:` / Windows `WM_KILLFOCUS` 时暂停失焦窗口的光标闪烁定时器。
2. **修复 macOS CoreText 末尾换行符 `\n` 缺失空尾行，与 Windows DirectWrite 100% 对齐（关闭 `[Prism-P1-1]`）**：
   - 修复 `platforms/macos/prism_macos_text.m`：当整形文本以 `\n`（或 `\r\n`）结尾时，合成末尾空行度量（`line_count` 加 1、`measured_height` 包含新行高、`caret_rect(utf16_len)` 落在下一行行首 `(x=0, y=last_line_y)`、`hit_test_point` 点击末尾空行返回 `utf16_len`），消除在 macOS 多行编辑器行尾按回车光标不换行及无法点击新行的缺陷。
3. **修复 `vsync_coalescing = 1` 下输入法候选窗陈旧坐标与真窗循环 GPU 设备丢失自动自愈（关闭 `[Prism-P1-2]` & `[Prism-P1-3]`）**：
   - 确保在 `vsync_coalescing = 1` 模式下，macOS `firstRectForCharacterRange:actualRange:` 同步查询时若文本排版尚脏则即时完成轻量刷新以返回最新组合区屏幕矩形，且 Windows 在 `render_frame` 完成整形后同步调用 `win_update_ime_candidate_window` 更新 `ImmSetCandidateWindow`，消除候选框滞后一拍。
   - 在 `prism_windows_host.cpp`（`win_run_loop_vsync_step` / 绘制步）与 `prism_macos_host.m`（`macos_run_loop_vsync_step`）中检查 `PRISM_ERR_WINDOWS_DEVICE_LOST` / `PRISM_ERR_MACOS_SURFACE_LOST` 返回码，自动触发 `prism_windows_host_recover_device(host)` / 表面重建并重绘当前帧，杜绝驱动 TDR 重置后窗口永久白屏/停绘。
4. **修复 macOS 第 0 槽 Application Menu、焦点优先编辑快捷键路由、MSVC/C11 OOM 不变量与空闲定时器降噪（关闭 `[Prism-P1-7]` 原生侧、`[Prism-P1-9]`、`[Prism-P2-2]`、`[Seam-P1-4]`）**：
   - 在 `platforms/macos/prism_macos_menu.m` 自动在 `[NSApp mainMenu]` 第 0 槽前置标准 macOS 应用菜单（含隐藏/退出 `Cmd+Q`），业务菜单从第 1 槽起挂载；仅在当前窗口为 `isKeyWindow`（或尚无其他活跃 key window）时切换 `mainMenu`；通过 `-performKeyEquivalent:` 准确区分 `ACCELERATOR` 与鼠标点击 `MENU` 来源并补齐 `F13..F24` 映射；在双端宿主中当焦点位于可编辑文本输入节点时，让标准编辑组合键（`Cmd/Ctrl+C/V/X/Z/Y/A`）优先交由焦点编辑器消费而非被全局菜单加速键劫持。
   - 在 `scripts/test-native-hosts.sh` 的 MSVC 编译命令补齐有符号溢出保护/受检算术，修复 `platforms/shared/prism_wire.c` 菜单/事件对齐长度上界溢出检查、`prism_text_pool.c`（`stage_candidate` OOM 失败时禁止无 `gpu_in_flight` 调 `rasterize_fn`）与 `prism_menu_tree.c`（拷贝成功后再递增 `live_count`）。
   - 消除 `CADisplayLink` 已就绪时仍常驻触发的 62.5Hz 备用定时器、Windows `needs_frame == 0` 时的空转定时器，以及无活跃焦点编辑器时 `caret_blink_timer` 触发的全帧空渲染（注意兼容既有烟测与宿主单测契约：每次事件派发后若 `query_interaction_state` 的 `has_focused_editor` 发生 `0 <-> 1` 跃迁须立即同步启停 `caret_blink_timer` 以确保 `PRISM_WORKSPACE_ACTION_FOCUS_EDITOR` 派发后 `run_loop` 前 `caret_blink_timer_active == 1` 立即可见；窗口失焦暂停闪烁须基于显式窗口焦点状态位——初始为 `1`、仅在收到 `windowDidResignKey:`/`WM_KILLFOCUS` 与 `windowDidBecomeKey:`/`WM_SETFOCUS` 时切换——切勿在无界面的 `smoke_exit_after_frames` 烟测循环中直接轮询 `[window isKeyWindow]`/`GetFocus()` 导致闪烁定时器被误停而卡死 `blink_ticks >= 1` 断言）。
   - 将 `.github/workflows/ci.yml` 中 `fluxionlab/delta` 的 `ref` 升级至 `'7a803b7c2da4c4f4e5f927fd14d47aaf78712b8e'`，并升级 `scripts/ensure-deps.sh` 自动自愈指向 `*/_build/*` 的陈旧 `.deps` 符号链接。

**边界（与并行 `Q-01` 严格零交集）**：**只允许修改 `platforms/{shared,macos,windows}/`、`scripts/test-native-hosts.sh`、`scripts/ensure-deps.sh`、`.github/workflows/ci.yml` 及 `docs/prism-native-ime-text-gpu-and-menu/`**；**严禁修改 `src/**`、`scripts/check-rc-cleanup.sh`、`README.mbt.md` 或 `docs/desktop-architecture-overview.md`**。
**验收约束**：`bash scripts/ci.sh` 与 `bash scripts/check-docs.sh` 零警告全绿；双端原生宿主测试新增验证真实 `NSEvent` `keyDown:` 经 `inputContext` 触发 `setMarkedText:`/`insertText:`、`Option`/`AltGr` 字符上送、末尾 `"hello\n"` 双行高与第 2 行光标坐标、`vsync_coalescing=1` 下候选框坐标即时同步、运行循环遇模拟 `DEVICE_LOST` 自动调用 `recover_device` 恢复画面、macOS 第 0 槽应用菜单与编辑器 `Cmd/Ctrl+C/V` 不被菜单抢占、空闲窗口 `0` 冗余帧提交；通过 `PR+CI`（`ubuntu-latest` + `macos-latest` + `windows-latest` 三平台全绿）合入 `main`。
**价值判断**：遵循「各项共同约定」。

### Q-03 正文

**目标**：在 `Q-01` 与 `Q-02` 合入后，打通跨 MoonBit <-> Wire <-> Native 的两大外部产品化关键拼图——**MoonBit 公共图像注册/解码 API** 与 **无需 Fork 的外部独立多包 `moon.mod` 应用根注册及 `.app`/`.exe` 打包流水线**，并完成单调动画时钟的宿主联动与文档收口：
1. **开放 MoonBit 侧图像池注册/解码/释放公共 API 并点亮 `prism_demo_app` 真实图标（关闭 `[Prism-P0-3]`）**：
   - 在 `src/app/`（`ViewCtx` / `AppSession`）、`src/wire/`、`src/spine_native/` 与 `platforms/`（C11 + macOS CoreGraphics/ImageIO + Windows WIC `IWICImagingFactory`）之间打通图像资源闭环：支持从 MoonBit 代码直接通过 RGBA8 内存字节或 PNG/JPEG 字节/本地文件路径注册/更新/释放 `ImageId`（在作用域销毁或显式释放时回收原生纹理/位图句柄，零泄漏），并在 `prism_demo_app`（macOS & Windows）中让 `workspace_app_root` 的工具栏示例图标真实渲染清晰非空图像。
2. **开放外部多包 `moon.mod` 自定义业务根注册与双端独立应用打包脚本（关闭 `[Prism-P0-2]`）**：
   - 在 `src/spine_native/`（及必要的公开入口包）暴露干净的公共根视图注册 API（如 `@spine_native.register_app_root((@app.ViewCtx) -> Unit)` 及初始原生窗口配置透传），并将 `Q-01` 的 `AppSession::advance_clock` / `has_active_timers_or_animations` 正式接通 `Q-02` 的 macOS/Windows 原生 VSync 帧步进循环与窗口失焦通知（**三项关键跨层联动守则**：① 双端宿主在窗口空闲唤醒派发任何输入事件如 `PointerMove`/`PointerDown` **之前**必须先调用 `advance_clock` 同步当前单调毫秒时钟，防止空闲期间冻结的旧 `clock_ms` 导致 `Tooltip` 计算出过期 `deadline_ms = old_clock + 500` 而在下一帧 16ms 即刻瞬时弹出，且当 `advance_clock` 返回 `false` 且无其它 `needs_frame` 脏位时跳过 `render_frame_wire` 以免 500ms 等待期空发 30 帧空报文；② 验证 Windows `AltGr` 组合键若被显式注册的 `Ctrl+Alt+<key>` 快捷键在 `WM_KEYDOWN` 消费，后续对应的 `WM_CHAR` 被宿主抑制而不重复插入焦点编辑器；③ 在布局补丁非零时同步已注册 `@app.scroll_view` 的自动测量内容尺寸 `sync_content_size_from_layout`）。
   - 新增可复用的外部桌面应用打包脚本（如 `scripts/build-macos-app.sh` 产出含 `Info.plist` 的标准可运行 `.app` 包，以及跨平台/Windows `.exe` 构建脚本或参数化入口，严禁在脚本或文档中硬编码任何本机私有主目录路径以遵守 `check-docs.sh`；关键编译器机制提示：MoonBit `1.0.0-rc2` C 后端仅发射当前根目标 `foreign_library` 包自身声明的 `#export_name` C 导出符号，被作为依赖导入的子包中的 `#export_name("prism_*")` 会被 DCE 裁剪，因此打包外部 `moon.mod` 工程时应由打包脚本在临时构建目录自动生成或使用薄根目标 `foreign_library` C-ABI 转发包装包调用外部业务注册函数，确保完整保留 `prism_*` 导出符号表）。
   - 在 CI 中新增仓库外（`$TMPDIR`）独立多包 `moon.mod` 业务消费者端到端集成测试：在仓库外创建拥有独立 `moon.mod` 与多个子包的桌面应用（综合使用自定义根组件、MoonBit 注册的真实图像渲染、延迟 `Tooltip`、可滚轮多行 `TextEditorView` 与菜单栏），编译链接原生宿主并在 macOS 与 Windows CI 上执行真实窗口启动、首帧渲染与零泄漏退出烟测！
3. **更新文档与架构总览（关闭 `[Prism-P2-6]`）**：
   - 更新 `README.mbt.md`（保持 `src/README.mbt.md` 一致）与 `docs/desktop-architecture-overview.md`：补齐外部 `moon.mod` 桌面工程创建与打包指南、MoonBit 图像注册示例，并修正 `check-rc-cleanup.sh` 已内置于 `ci.sh` 及最新宿主测试规模说明，确保 `bash scripts/check-docs.sh` 100% 通过。

**边界**：可修改 `src/`（遵循根包仅暴露 `version()` 与 `check-docs.sh` 门面规则）、`platforms/`、`scripts/`、`README.mbt.md`、`docs/desktop-architecture-overview.md` 及 `docs/prism-image-api-and-external-app/`。
**验收约束**：`bash scripts/ci.sh` 与 `bash scripts/check-docs.sh` 零警告通过；三平台远端 GitHub Actions CI（`ubuntu-latest`、`macos-latest`、`windows-latest`，含仓库外多包 `moon.mod` 独立桌面应用构建、MoonBit 图像渲染与真窗烟测）全绿后合入 `main`。
**价值判断**：遵循「各项共同约定」。
