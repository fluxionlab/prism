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
1. 一定使用 ${任务名} 作为任务 slug（任务文件 docs/${任务名}/${任务名}-task.md）。范围中的「本文」指队列文档 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v4/prism-v4.md`（请从该绝对路径或当次检出的 `docs/prism-v4/prism-v4.md` 读取「各项共同约定」及对应的 Q-xx 正文）。
2. 模型放置：主 agent Gemini 4 Neon / High；独立评审 Gemini 4 Neon / High；工作者 Gemini 4 Neon / High；验收者 Gemini 4 Neon / High。在 Antigravity 内派发子角色时使用 `invoke_subagent`（`TypeName: "self"`, `Model: "inherit"`，brief 中写明本任务执行目录 `${执行目录}` 以便子角色每次 `run_command` 先 `cd "${执行目录}"`），并用 `send_message` 实现同一步续用与双工问答。
3. 本任务属于队列 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v4/prism-v4.md`。生成任务文件时，在「任务」一节的「任务特定说明」里写入下面这段接力条款（原文），并在 retro.md 的运行标题之后重复一次：「本任务属于队列 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v4/prism-v4.md`。主 agent 在任何终止出口（状态头 status 为 已完成、停止尝试、不可实现 或 协议失败）写入终态总结并向用户报告之后、启动接力会话之前，必须先把 `docs/${任务名}/` 的终态记录提交落盘（执行 `git add -A docs/${任务名} && (git diff --cached --quiet || git commit -m "docs(${任务名}): record terminal status")` 并确认 `git status --porcelain` 为空；若本任务直接在 `main` 分支执行，紧接着执行 `git pull --rebase origin main && git push origin main` 将该纯文档终态记录推送至远端，无需重跑 CI；若本任务在隔离 worktree 执行，仅当终态 status 为 `已完成` 时按第 6 条将终态记录合入并推送 `main`，当终态 status 为 `停止尝试`、`不可实现` 或 `协议失败` 时只执行 `git push -u origin ${任务名}` 保留分支与 worktree 现场，严禁将未验收通过的分支推送至 `main`）。完成上述终态记录同步后，使用 `/Users/draco/Work/fluxionlab/prism/main/prompt/skill/new-antigravity-session.md` 中的方法启动一个新的 chat（执行 `bash /Users/draco/Work/fluxionlab/prism/main/prompt/skill/new_antigravity_session.sh -w /Users/draco/Work/fluxionlab/prism/main --model gemini-4-neon-high 'Please execute /Users/draco/Work/fluxionlab/prism/main/docs/prism-v4/prism-v4.md'`），只要启动并确认输出 conversationId 就可以结束，不要自己执行队列文档。主会话中断后恢复的主 agent 到终态时同样执行本条。」
4. 生成后不要停下等待用户：立即按任务文件「主 agent」段的「首次进入」开始立项，并全程作为主 agent 运行到终态，终态后按第 3 条接力。若 docs/${任务名}/${任务名}-task.md 已经存在（上一个主会话中断），不要重新生成，按「主会话中断后的恢复」继续。
5. 生成阶段无法完成（准入分类或价值判断写不出、前置资源不满足等需要用户决定的情况）时不要向用户提问：把原因写进 docs/${任务名}/retro.md（目录不存在则创建；不要写任务文件和方案文档），到主仓库根的队列文档 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v4/prism-v4.md`「队列」表中把任务名为 ${任务名} 的一行状态改为`已终止`并按队列文档第 0 步同步改动，然后用第 3 条的方法启动 `Please execute /Users/draco/Work/fluxionlab/prism/main/docs/prism-v4/prism-v4.md`，启动即结束。重新派发时沿用同一 slug 与目录（只留下 retro.md、没有任务文件的目录不算已有任务），不改用 -v2 等新 slug。
6. 本任务在隔离 worktree `${执行目录}`（分支 `${任务名}`，从 `main` 切出）上执行，不直接改动 `main`：检查点提交推送到 `origin ${任务名}`。生成任务文件时把本条写进「任务特定说明」，并把「合入 main」作为最后一个里程碑的完成条件：工作者把最新 `origin/main` 合并进分支（`git fetch origin && git merge --no-edit origin/main`，不用 rebase），`bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`bash scripts/test-external-app.sh` 与 `bash scripts/verify-clean-clone.sh` 通过后先 `git push -u origin ${任务名}`，创建或转正 PR（`gh pr create --base main --head ${任务名} --fill` 或 `gh pr ready ${任务名}`），轮询确认检查已注册（`until [ "$(gh pr checks ${任务名} --json name --jq 'length' 2>/dev/null || echo 0)" -gt 0 ]; do sleep 3; done`）后执行 `gh pr checks ${任务名} --watch`（确认 `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台全绿）后 `gh pr merge ${任务名} --merge`（不要传 `--delete-branch`）；验收者在 `origin/main` 的干净克隆上核验。终态之后、接力之前，主 agent 先执行 `git add -A docs/${任务名} && (git diff --cached --quiet || git commit -m "docs(${任务名}): record terminal status")` 并确认 `git status --porcelain` 为空；仅当终态 status 为 `已完成` 时执行 `git fetch origin && git merge --no-edit origin/main && git push origin HEAD:main`（若因并行任务刚刚推送导致 push 被拒，重新执行 `git fetch origin && git merge --no-edit origin/main` 后重试 `git push origin HEAD:main` 直至成功）；非 `已完成` 终态只执行 `git push -u origin ${任务名}`，严禁推送 `main`。`.deps/{delta,layout,locus,headless}` 为只读上游符号链接，严禁修改其内任何文件或无路径裸跑 `moon info`（统一运行 `bash scripts/update-mbti.sh`）。队列文档本身只在主仓库根改动，不在本 worktree 改动。
```

## 循环派发模板

```
生成循环任务：
${范围}，深度求证其中指出的所有问题，如果问题存在就进行修复。

注意：
1. 一定使用 ${任务名} 作为任务名.
2. 启动新 session 的部分使用 `/Users/draco/Work/fluxionlab/prism/main/prompt/skill/new-antigravity-session.md` 的版本.
3. 如果正常生成任务，完成后应该直接启动新 session 执行 Task 1.
4. 本循环任务属于队列 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v4/prism-v4.md`。生成任务文件时必须把该路径写入任务文件头部 `queue:` 字段，并把所有终止出口写成启动 `Please execute /Users/draco/Work/fluxionlab/prism/main/docs/prism-v4/prism-v4.md`。
```

## 并列派发模板

```
建立并行监督（队列内嵌模式）：
使用全局 skill parallel-supervisor 的队列内嵌模式建立并行监督。${范围}，按该正文小节中的子项表建立，不要重新拆分、不要合并子项，也不要重新判定改动面。

注意：
1. 一定使用 ${任务名} 作为监督名，并列文档为 prompt/${任务名}.md。范围中的「本文」指队列文档 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v4/prism-v4.md`。
2. 本批次属于队列 `/Users/draco/Work/fluxionlab/prism/main/docs/prism-v4/prism-v4.md`：建立时必须把 `queue: /Users/draco/Work/fluxionlab/prism/main/docs/prism-v4/prism-v4.md` 写入并列文档头部，汇合终止句写成启动 `Please execute /Users/draco/Work/fluxionlab/prism/main/docs/prism-v4/prism-v4.md`。
3. 全部扇出即完成，不要等待，不要自己执行 Task 1，也不要自己执行「分支」或「汇合」一节。
```

## 队列

来源：依据六仓 Wave 1 完工与独立审计基线（`delta` `7a803b7`、`layout` `4639a57`、`locus` `51ecabf`、`headless` `c0b970a`），执行 Wave 2 `fluxionlab/prism` 跨层统一与去重收口：正式接入 `fluxionlab/headless` 与最新 `layout`/`locus`，消除 `src/virtual/`、`src/widgets/overlay.mbt`、`src/editor/utf16.mbt` 中重复手写的 Fenwick 变高树、10 万行树展开投影、浮层翻转锚定求解器与 UAX #29 UTF-16 字素簇/分词引擎，接通 `@layout.ShapedTextId::to_pool_index` 权威接缝与 `@locus` 零拷贝 `WireEncoder::encode_view` / `decode_frame_view(BytesView)` 帧提交通道，落地 `@delta.Scoped*` 生命周期回调容器并升级 `scripts/check-rc-cleanup.sh` 静态审计，同时保持全部 11 个包公开接口、三平台原生宿主与外部多包 `moon.mod` 打包链路 100% 兼容零退化。

| id | 优先级 | 状态 | 类型 | 任务名 | 依赖 | 隔离 | 范围 |
|---|---|---|---|---|---|---|---|
| Q-01 | P0 | 修复中 | 编排 | prism-wave2-l2-and-scoped-unification | 无 | worktree | 阅读本文 Q-01 正文 |

### 各项共同约定

- **环境与门禁**：
  - 执行命令前设置 `export PATH="$HOME/.moon/bin:/Users/draco/.nvm/versions/node/v26.13.0/bin:$PATH"`。
  - `.deps/{delta,layout,locus,headless}` 严格只读，严禁修改本仓外任何文件；干净克隆复验使用 `DELTA_DIR=/Users/draco/Work/fluxionlab/delta LAYOUT_DIR=/Users/draco/Work/fluxionlab/layout/main LOCUS_DIR=/Users/draco/Work/fluxionlab/locus/main HEADLESS_DIR=/Users/draco/Work/fluxionlab/headless/main bash scripts/ensure-deps.sh`。
  - **严格遵守 `scripts/check-docs.sh` 规范**：`README.mbt.md`（须同步保持 `src/README.mbt.md` 一致）、`AGENTS.md`、`docs/agent-project-profile.md`、`docs/desktop-architecture-overview.md` 及 `src/`、`scripts/`、`platforms/`、`.github/` 中**严禁写入任何本机用户主目录绝对路径**；根包 `src/` 只暴露 `version()`，且 `src/app/` 保留全部既有必需门面符号、零内部钩子与协议偏移常量泄漏。
  - 每步与每个里程碑均须运行 `bash scripts/ci.sh` 与 `bash scripts/check-docs.sh` 零警告通过，最终合入前还须运行 `bash scripts/test-external-app.sh` 与 `bash scripts/verify-clean-clone.sh` 全绿通过。
- **准入分类与价值判断（无人值守必填项）**：
  - 准入分类：**A 类（已有外部判定器）**（`scripts/ci.sh`、`scripts/check-docs.sh`、`scripts/check-rc-cleanup.sh --self-test`、`scripts/test-native-hosts.sh`、`scripts/test-external-app.sh`、`scripts/verify-clean-clone.sh` 及 GitHub Actions 三平台 `ubuntu-latest` / `macos-latest` / `windows-latest` CI 构成完整外部判定器）。
  - 价值判断：把 L3 桌面框架内部重复维护的核心算法与协议接缝统一收敛至经过独立硬化审计的 L0/L2 权威原语（`@headless`、`@layout`、`@locus`、`@delta.Scoped*`），消除多仓算法漂移与每帧多余的显示流字节拷贝，在不破坏任何公开 API 与原生宿主行为的前提下兑现 FluxionLab L0–L3 分层复用目标。

---

### Q-01：`prism-wave2-l2-and-scoped-unification`

#### 目标与范围

将 `fluxionlab/prism` 升级并统一到 Wave 1 硬化后的四上游权威提交，完成以下 5 个方面的去重、接缝零拷贝升级、Perceus RC 容器统一与工程脚本/文档对齐：

1. **四上游固定、构建门禁与外部多包打包脚本全链路接入 `fluxionlab/headless`**：
   - `moon.mod` 新增 `"fluxionlab/headless@0.1.0"`；`moon.work` 新增 `".deps/headless"`。
   - `.github/workflows/ci.yml`：更新 `upstream_main` 说明涵盖 `delta, layout, locus, and headless`；将四个只读上游固定到 Wave 1 权威提交：
     - `fluxionlab/delta`：`7a803b7c2da4c4f4e5f927fd14d47aaf78712b8e`
     - `fluxionlab/layout`：`4639a577273d97fd9635fa73a875f631819d268f`
     - `fluxionlab/locus`：`51ecabf64e1aa16a222e028e22092f531191ebab`
     - `fluxionlab/headless`（新增检出到 `.deps/headless`）：`c0b970aba56d39059986fb3fc1bf9ca65e6ab001`
   - `scripts/ensure-deps.sh`：新增 `link_dep "headless" "${HEADLESS_DIR:-}"`。
   - `scripts/ci.sh` 与 `scripts/verify-clean-clone.sh`：在 `verify-clean-clone.sh` 中解析并导出 `HEADLESS_DIR`，并在两处脚本末尾的上游工作树零污染检查循环中纳入 `headless`（`for dep in delta layout locus headless`）。
   - **外部多包消费与打包工具链同步支持传递依赖 `fluxionlab/headless`**：
     - `scripts/gen-external-wrapper.mjs`：新增可选参数 `--headless-dir <dir>`（默认从 `<prism-root>/.deps/headless` 或环境变量 `HEADLESS_DIR` 解析并校验 `name == "fluxionlab/headless"`），将 `headlessDir` 自动写入生成的 `moon.work` `members` 列表（使外部 `acme/ext_consumer` 项目无需在自身 `moon.mod` 声明 `fluxionlab/headless` 即可零配置解析 `fluxionlab/prism` 的传递依赖）；同步更新该脚本的自测/帮助说明。
     - `scripts/build-macos-app.sh` 与 `scripts/build-windows-app.sh`：同步支持可选 `--headless-dir <dir>` 并转发给 `gen-external-wrapper.mjs`（Windows 脚本经 `to_win_path` 转换路径）。

2. **`src/virtual/` 复用 `@headless` 变高 Fenwick 索引与 100k 零行作用域 `TreeKeyProjection`**：
   - 在 `src/virtual/moon.pkg` 引入 `"fluxionlab/headless" @headless`。
   - **`src/virtual/fenwick.mbt` 去重**：删除手写的 `bit` 数组维护、幂步二分查找与排列校验重复实现，底层直接委托给 `@headless.FenwickHeights`、`@headless.sanitize_size`、`@headless.sanitize_non_negative` 与 `@headless.validate_reorder_info`（保留 `@virtual.FenwickHeights`、`sanitize_height`、`validate_reorder_info` 等既有公开类型/方法签名 100% 向后兼容；`VirtualList` 锚点滚动计算亦可复用 `@headless.compute_anchor_scroll_adjustment` 或验证语义完全一致）。
   - **`src/virtual/virtual_tree.mbt` 复用 `@headless.TreeKeyProjection[T, K]`**：
     - 用 `@headless.TreeKeyProjection[T, K]` 驱动树节点表（增删改、展开/折叠、`parent_of`、`depth_of`、`child_keys`、`has_children`、`is_expanded`）到扁平可见 key 流 `proj.target() : @delta.RxList[K]` 的增量 `ListPatch` 投影（100,000 节点零每节点 `OwnerScope` 开销），彻底删除 `virtual_tree.mbt` 内手工拼装扁平可见区间 `Splice` 索引计算的重复逻辑。
     - **兼容性与边界细节**：① 将 `prism` 的 `@virtual.TreeNodeInput[T, K]` 迭代（非递归，防深层栈溢出）转换为 `@headless.TreeNodeInput[T, K]` 或复用既有迭代校验，保持 `VirtualTreeError`（`ParentScopeDisposed` / `DuplicateKey(K)` / `NodeNotFound(K)` / `InvalidIndex(Int32)`）、`VirtualTreeStats`（含 `expand_ops`、`collapse_ops`、`rejected_ops` 等精确计数）与 `root_keys()` 查询行为 100% 一致；② `@headless.TreeKeyProjection` 的 `is_expanded(k)` / `has_children(k)` 在 key 不存在时返回 `false`、而 `prism` 的 `@virtual.VirtualTree::is_expanded(k)` / `has_children(k)` 返回 `Bool?`（`child_keys(k)` 返回 `Array[K]?`），包装时先用 `proj.contains_key(k)` 区分 `Some(...)` 与 `None`；③ **严禁回退 `prism-v3` `Q-01` 已修复的 `tree_pinned_keys` 共享集合语义**（确保 `VirtualTree::pin_key` / `unpin_key` 与内部 `VirtualList` 固定行账本保持同步）。

3. **`src/widgets/overlay.mbt` 复用 `@headless.compute_overlay_layout`**：
   - 在 `src/widgets/moon.pkg` 引入 `"fluxionlab/headless" @headless`。
   - 删除 `src/widgets/overlay.mbt` 中重复手写的轴向溢出翻转与夹紧几何求解器（`compute_overlay_placement_coords` / `overflow_1d`），委托给 `@headless.compute_overlay_layout`（传入 `main_axis_fit=@headless.MainAxisFitPolicy::Shift` 与 `flip=@headless.FlipAxisPolicy::both()`），保留 `@widgets.OverlayPlacement`、`OverlayPlacementResult`、`compute_overlay_placement`、`compute_overlay_placement_for_point`、`compute_overlay_rect`、`compute_overlay_rect_for_point` 全部公开签名不变。
   - **必须精准对齐既有测试的 3 个边界适配器细节**：
     1. 当 `viewport` 尺寸小于 `out_size + 2 * clean_pad` 时（例如 `800x600` 视口、`padding=8` 放置 `1200x900` 超大浮层），按既有语义将有效边距平滑收敛为 `if vp_len >= out_len + 2 * clean_pad { clean_pad } else if vp_len >= out_len { (vp_len - out_len) * 0.5 } else { 0.0 }` 后构造 `@headless.OverlayEdges::symmetric(horizontal=eff_pad_x, vertical=eff_pad_y)`，保证超大浮层输出 `(0, 0, 800, 600)` 而非被 `2 * padding` 挤缩为 `784x584`；
     2. 非有限锚点坐标 `raw_ax` / `raw_ay` 先以 `vp_x` / `vp_y` 为 fallback 净化，负 `offset` 先经 `@headless.sanitize_non_negative(offset)` 钳制为 `>= 0.0`；
     3. `clamped_x` / `clamped_y` 保持既有定义（位置发生夹紧偏移或输出宽高因超出视口被截断时为 `true`），确保 `src/widgets/overlay_test.mbt` 全量测试一字不改 100% 通过。

4. **`src/editor/utf16.mbt` 复用 `@headless` UAX #29 扩展字素簇与 UTF-16 分词引擎**：
   - 在 `src/editor/moon.pkg` 引入 `"fluxionlab/headless" @headless`。
   - 删除 `src/editor/utf16.mbt` 中近 800 行重复的 `GcbClass`、扩展象形文字表、字素簇同步/前向扫描与 CJK/ASCII 分词分类状态机，委托给 `@headless` 根门面权威实现（`utf16_len`、`is_high_surrogate`、`is_low_surrogate`、`clamp_offset`、`is_grapheme_boundary`、`snap_grapheme_down`、`snap_grapheme_up`、`next_grapheme_offset`、`prev_grapheme_offset`、`grapheme_count`、`slice_utf16`、`replace_utf16_range`、`sanitize_single_line`、`line_start_offset`、`line_end_offset`、`cluster_column_on_line`、`offset_at_cluster_column`、`next_word_offset`、`prev_word_offset`、`word_range_at`）。
   - **兼容性与边界细节**：① 保留 `@editor` 原有公开函数名（`clamp_utf16`、`is_cluster_boundary`、`snap_utf16_down`、`snap_utf16_up`、`next_cluster_boundary`、`prev_cluster_boundary`、`cluster_count`、`next_word_boundary`、`prev_word_boundary`、`word_range_at` -> `TextRange`、`line_range_at` -> `TextRange`）；② 在 `prev_cluster_boundary` 与 `prev_word_boundary` 中先调用 `@headless.snap_grapheme_down(text, offset)` 再调用 `@headless.prev_grapheme_offset` / `@headless.prev_word_offset`，确保当输入 `offset` 落在代理对或 ZWJ 簇中间时仍与既有测试期望一致（退到前一字素簇/词首，而非仅退到当前簇起点）；③ 核对孤立 `\r` 在 `line_start_offset` / `line_end_offset` / `line_range_at` 的既有单测语义，确保 `src/editor/` 全部测试 100% 绿灯。

5. **`@layout` / `@locus` 权威接缝零拷贝升级、`@delta.Scoped*` 落地与 `check-rc-cleanup.sh` + 文档同步**：
   - **`src/seam/seam.mbt`**：`layout_shaped_text_to_locus(id : @layout.ShapedTextId)` 改用 `@layout` Wave 1 新增的权威接缝方法 `id.to_pool_index()`（返回 `Some(pool_idx)` 范围 `1..=2147483647` 或 `None`），消除手写 `MAX_SHAPED_TEXT_ID` 魔法常量判断；在 `src/upstream_contract_test.mbt` 补充覆盖 `@layout.ShapedTextId::{from_pool_index, to_pool_index, is_locus_compatible}`、`@locus` 零拷贝视图 API 与 `@headless` 集成的跨仓契约断言。
   - **`src/wire/codec.mbt` 与 `src/app/session.mbt` 零拷贝帧编码/解码**：
     - 在 `src/wire/` 新增 `pub fn encode_frame_commit_view(frame_seq~ : Int32, is_noop~ : Bool, has_damage~ : Bool, has_ops~ : Bool, cursor~ : CursorKind, scene_acquired_ids~ : Array[Int32], scene_retired_ids~ : Array[Int32], display_frame_view~ : BytesView) -> Result[Bytes, ProtocolError]`（保留既有 `encode_frame_commit(commit : FrameCommit)` 委托调用它，100% 向后兼容）。
     - `AppSession::render_frame_wire`（含已销毁会话快速路径与常规帧路径）改用 `self.wire_encoder.encode_view(...)` 直接传入 `@wire.encode_frame_commit_view(...)`，彻底消除每帧 `WireEncoder::encode` 到 `FrameCommit` 封套之间的整段显示列表 `Bytes` 临时堆分配与二次拷贝。
     - `decode_frame_commit` 改用 `@locus.decode_frame_view(bytes[display_offset:display_offset + display_len])` 先在零拷贝 `BytesView` 上完成校验与解码（仅在校验通过构造 `DecodedFrameCommit` 时保留 `display_frame_bytes` 字段以维持结构体公开契约兼容），并为 `encode_frame_commit_view` 与非零偏移子切片解码补充单测。
   - **`@delta.Scoped*` 落地与 `scripts/check-rc-cleanup.sh` 升级**：
     - 升级 `scripts/check-rc-cleanup.sh`（并同步补充 `--self-test` 正向/负向自检用例）：识别 `@delta.ScopedCell[...]`、`@delta.ScopedCallback[...]`、`@delta.ScopedAction`（及 `@core.Scoped*`）为 `@delta.Runtime` 原生绑定 `OwnerScope` 自动置空的 Perceus RC 安全容器（同时在无作用域子系统显式 `dispose` 审计中识别 `.clear()` 调用），且确保裸 `Ref[(...) -> ...]`、`mut (...) -> ...` 或未清理集合容器的违规检出能力零削弱。
     - 在 `prism` 代表性作用域回调槽位（例如 `src/app/` 视图构建器事件回调、`pre_a11y_hooks` 或 `src/widgets/` / `src/focus/` 中原先手工 `Ref[(...) -> ...?]` + `scope.on_cleanup(() => r.val = None)` 样板）中采用 `@delta.ScopedAction` / `@delta.ScopedCallback` / `@delta.ScopedCell`，经 200 轮同构长稳与双端原生 200/250 轮长稳压测验证 `rt.diagnostics().is_clean()` 与 `bytes_rc` 100% 归零。
   - **架构文档与项目画像同步（零私有路径）**：
     - 更新 `docs/desktop-architecture-overview.md`（修正第 1 节表格中「`fluxionlab/headless` 当前仅骨架、不添加包依赖」的过时表述，写明 `prism` 对 `@headless` Fenwick/`TreeKeyProjection`/Overlay/UTF-16、`@locus` 零拷贝视图与 `@delta.Scoped*` 的真实分层复用关系，并更新第 2 节固定的四个只读上游 SHA）与 `docs/agent-project-profile.md`（同步 `.deps/{delta,layout,locus,headless}` 四只读上游与当前真实导出符号/测试套件口径），确保 `bash scripts/check-docs.sh` 零错误通过。

#### 验收要求

1. `moon.mod`、`moon.work`、`.github/workflows/ci.yml`、`scripts/ensure-deps.sh`、`scripts/ci.sh`、`scripts/verify-clean-clone.sh`、`scripts/gen-external-wrapper.mjs`、`scripts/build-macos-app.sh`、`scripts/build-windows-app.sh` 全部完成四上游（`delta` `7a803b7`、`layout` `4639a57`、`locus` `51ecabf`、`headless` `c0b970a`）固定与接入。
2. `src/virtual/fenwick.mbt`、`src/virtual/virtual_tree.mbt`、`src/widgets/overlay.mbt`、`src/editor/utf16.mbt` 重复算法实现已真正删除并委托至 `@headless`（禁止保留死代码副本），`src/seam/seam.mbt` 使用 `ShapedTextId::to_pool_index()`，`AppSession::render_frame_wire` 与 `@wire.decode_frame_commit` 使用 `@locus` 零拷贝 `BytesView` 接口，`@delta.Scoped*` 已实际落地且 `bash scripts/check-rc-cleanup.sh --self-test && bash scripts/check-rc-cleanup.sh` 零违规通过。
3. 本机 `bash scripts/ci.sh`（覆盖 `native` / `js` / `wasm-gc` 三后端检查与测试、C11 ABI 往返及 macOS 真窗宿主套件）、`bash scripts/check-docs.sh`、`bash scripts/test-external-app.sh`（仓外独立多包 `acme/ext_consumer` 构建打包与像素级实测）与 `bash scripts/verify-clean-clone.sh` 全部零警告通过，四个 `.deps/*` 只读上游 `git status --porcelain` 为空。
4. GitHub Actions PR 在 `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台全绿后合入 `main`。
