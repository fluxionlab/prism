```text
status: 已完成
design-round: 0/3
cycle: 4/4
current-milestone: M-03
milestones: 3/3
risks: 3/3
progress: open_deliverables(down): 6, 4, 2, 1, 0
reentries: 0
next-step: 无（全部里程碑与核心目标已于 origin/main 终验通过）
```

# 设计文档：RC 门禁 v2.1 判别力加固、上游 delta/headless 锁定同步与文档计数刷新

## 1. 背景与基线

- **任务基线**：
  - Git 分支：`prism-rc-gate-v2-hardening-and-delta-pin-sync`（从 `main` 切出的隔离 worktree），基线提交 `479fb48cb24bddec8f936b3e44bc78047bd6e176`，初始工作树干净。
  - 本地只读上游 `.deps/` 实际检出提交与 `.github/workflows/ci.yml` 锁定对照：
    - `fluxionlab/delta`：本地 `8f9c0c3b87becc9a44f4f33887925f31508796d1`（`fix(set,map,patch,selection): scrub vacated Array tail slots on non-sparse shrinks`），`ci.yml:32` 旧锁定 `dec716c9eaa484440bccf9867e02e0cef50c898e`。
    - `fluxionlab/layout`：本地与 `ci.yml:39` 均为 `4639a577273d97fd9635fa73a875f631819d268f`。
    - `fluxionlab/locus`：本地与 `ci.yml:46` 均为 `d160a940a47f9b01c1176d46c8dadd35060de174`。
    - `fluxionlab/headless`：本地 `4fa3d376d356329b16a87aff033698e76258a66f`（`chore(deps): bump pinned fluxionlab/delta SHA to 8f9c0c3`），`ci.yml:53` 旧锁定 `8efb817aed10ddbfd89774b3b1314c1ad2e34e26`。
  - 既有基线实测（见 `evidence/d0/baseline-ci.log` 与 `evidence/d0/slice-unit-costs.txt`）：
    - `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh`：退出码 `0`（3m29s）；Native `393/393`、JS `387/387`、Wasm-GC `387/387`、单一发布归档 `moonbit_init=1 exported=59/59`、C11 `55` 项、macOS `126` 项 + 2 组 `prism_demo_app` 烟测、`WINDOWS_STATIC_OK`、`EXTERNAL_APP_INTEGRATION_PASS`。
    - `bash scripts/check-docs.sh`：`DOCS_CHECK_PASS docs=5 links=86 canonical_urls=7 scanned_files=205 root_pub=1 app_leaks=0`（5 次中位 `71.5 ms`）。
    - `bash scripts/check-rc-cleanup.sh --self-test`：`RC_CLEANUP_SELF_TEST_PASS cases=30 negative_rejected=22 positive_passed=8 temp_cleaned=1`（5 次中位 `74.8 ms`）。
    - `bash scripts/check-rc-cleanup.sh`：`RC_CLEANUP_PASS files=42 audited_structs=38 closure_enums=2 violations=0 unknown=0`（5 次中位 `436.7 ms`）。
    - 最近 `main` 实测 Windows CI（GitHub Actions 运行 `53167174556` job `164640757936`）：Native `393/393`、JS `387/387`、Wasm-GC `387/387`、C11 `55` 项、Windows `91` 项全绿。
  - 无上游框架阻塞需求：`.deps/delta`（`8f9c0c3b`）与 `.deps/headless`（`4fa3d376`）已到位并通过全量本地 CI。

## 2. 目标与完成定义

| 要求 | 承重目标 | 确立方式 |
|---|---|---|
| `REQ-01` | 核心目标 1 | 修改 `.github/workflows/ci.yml` 中 `delta`/`headless` `ref`，经 `ensure-deps.sh` 对齐核验、本地 `ci.sh` 与 GitHub 三平台 CI 实跑确立 |
| `REQ-02` | 核心目标 2 | 改造 `scripts/check-rc-cleanup.sh` `G1` 逻辑（见 `D-02`），经新增 `--self-test` 负/正对照夹具与全仓 42 文件零误报审计确立 |
| `REQ-03` | 核心目标 2 | 改造 `scripts/check-rc-cleanup.sh` `G2` 逻辑（见 `D-03`），经新增 `--self-test` 嵌套泛型容器与 `@delta.Scoped*`/二跳枚举夹具及全仓审计确立 |
| `REQ-04` | 核心目标 2 | 改造 `scripts/check-rc-cleanup.sh` `G3` 逻辑（见 `D-04`），经新增 `--self-test` 可选字段包装与跨包间接持闭包 `pub struct` 夹具及全仓审计确立 |
| `REQ-05` | 核心目标 2 | 扩充 `scripts/check-rc-cleanup.sh --self-test` 至 `cases >= 36` 全绿且 `temp_cleaned=1` 确立 |
| `REQ-06` | 核心目标 3 | 同步刷新 3 份公开文档（见 `D-05`），经 `moon test --target js README.mbt.md src/guide.mbt.md` 与 `bash scripts/check-docs.sh` 确立 |
| `REQ-07` | 核心目标 1–3 | 全程保持 `src/` 与 `platforms/` 零运行时改动（`git diff --stat` 核验）、`59/59` 符号审计、五道本地门禁与 PR 三平台 CI 全绿合入 `main` 并在 `origin/main` 干净克隆上终验 |

**完成定义**：3 份核心目标验收契约全部通过，全部 3 项风险（`R-01..R-03`）已退休，全部 3 个里程碑（`M-01..M-03`）状态为 `已完成`。

## 3. 决定登记

### D-01：同步 `.github/workflows/ci.yml` 中 `delta` 与 `headless` 锁定 SHA
- **结论**：将 `.github/workflows/ci.yml` 第 32 行 `fluxionlab/delta` `ref` 更新为 `8f9c0c3b87becc9a44f4f33887925f31508796d1`，第 53 行 `fluxionlab/headless` `ref` 更新为 `4fa3d376d356329b16a87aff033698e76258a66f`；保持 `layout` 与 `locus` 锁定不变。
- **理由**：与本地已验证的 `.deps/{delta,headless}` 保持精确一致，使三平台 CI 锁定已完成尾部槽位擦除的上游提交。
- **证据**：`evidence/d0/baseline-ci.log`（本地已在该组合下全量通过）。
- **被否替代方案**：改用浮动 `main` 分支（会丧失 CI 可复现性）。
- **若错了的返工后果**：仅需修改 `ci.yml` 两行并重跑 PR CI（单里程碑内低成本修复）。

### D-02：`G1` 严格同接收者配对、结构体字面量绑定收敛与条件分支语义
- **结论**：在 `scripts/check-rc-cleanup.sh` 中对 `G1` 做三项结构加固（零硬编码结构体名白名单）：
  1. **移除裸同名字段回退并收紧绑定提取**：`inspectFieldClearanceInCode` 中将 `varsToCheck` 改为 `new Set(boundVars ? [...boundVars] : [])`，彻底删去 `allowDotField ? [fname] : []`；将 `extractStructFieldBindings(fnBody, structDecl, fieldNames)` 改为只从 `extractStructLiterals(fnBody, structDecl)` 提取实际绑定到该结构体字面量字段的局部标识符（`fname: varName` 或 shorthand `fname`），函数内未构造目标结构体字面量时返回空绑定，杜绝 `dispose(self)` 内声明无关同名局部 `let hooks = []; hooks.clear(); hooks.shrink_to_fit()` 绕过；同时忽略清理体自身 `let` 重新遮蔽的同名局部容器变量。
  2. **按归一化接收者分桶与跨辅助函数形参→实参还原**：新增接收者收集器，对所有匹配的 `.clear()`、`.shrink_to_fit()`、重绑清空提取完整归一化接收者路径（例如 `self.hooks`、`self.core.editors`、`w.dq`、`other.hooks` 或绑定的 `hooks_var`）。在 `collectReachableCalleesFromCode` 中传播形参→调用方实参映射（`receiverMap`，例如调用 `shrink_dq_helper(w)` 对应形参 `widget : GoodG1Widget`，则在被调内将 `widget.<field>` 归一化回 `w.<field>`；调用 `shrink_dq_helper(other)` 归一化为 `other.<field>`；方法调用 `self.helper()` 保留调用方接收者）。在 `isFieldClearedInUnitGroup` 中严格要求**同一归一化合法接收者键**既完成 `.clear()` 又完成 `.shrink_to_fit()`（或完成等价重绑清空），且该接收者根必须属于受信任的目标实例根（`self`、构造函数构造并绑定的结构体变量、或经调用链合法传递的参数），禁止把无关接收者（如 `other.hooks`）的 `.shrink_to_fit()` 与目标接收者（`w.hooks`）的 `.clear()` 交叉配对。
  3. **结构化条件分支分析**：对每个清理单元的代码块做顶层语句/控制流扫描（不依赖手写正则跨花括号盲搜）：
     - 无条件顶层语句及循环体外的顺序调用直接并入当前块的 `(clearSet, shrinkSet, fullClearedSet)`；
     - 含 `else` 的互斥分支 `if <cond> { <then> } else { <else> }`（支持 `else if` 链）：递归求每条分支结果；跳过显式发散分支（如 `abort(...)` / `panic(...)`）；其余互斥分支按接收者取**交集**（每条非发散分支须各自完成同一接收者的清理，或在与外层无条件操作合并后对同一接收者同时满足 `clear` + `shrink_to_fit`），从而拒收 `if c { R.clear() } else { R.shrink_to_fit() }` 与单侧漏清；
     - 无 `else` 的单侧守卫 `if <cond> { <then> }`：仅当 `<cond>` 匹配合法**幂等析构守卫**（`!<recv>.disposed`、`not(<recv>.disposed)`、`<recv>.disposed == false`、`!<recv>.is_disposed()`、`<recv>.is_disposed() == false`，其中 `<recv>` 为合法结构体/持有者接收者）或**同接收者非空/有容量守卫**（`!<target>.is_empty()`、`<target>.length() > 0`、`<target>.len() > 0`、`<target>.capacity() > 0`，其中 `<target>` 对应同一目标字段接收者）时，才把 `<then>` 内的清理效果提升至外层；任意业务布尔守卫（如 `if flag { R.clear(); R.shrink_to_fit() }`）不提升，必拒。
- **理由**：直接闭合 `[Stack-P1-02]` `G1` 全部已知绕过路径，同时兼容 `AppSession::destroy_wire` 的 `if !self.disposed { ... }`（已核查 `src/app/session.mbt:1870-2040`）与 `pos6` 跨辅助函数 `shrink_dq_helper(w)`。
- **证据**：`scripts/check-rc-cleanup.sh:403-414, 1049-1166, 1368-1386, 1690-1770` 与 `src/app/session.mbt:1870-2040`。
- **被否替代方案**：仅加局部正则黑名单过滤 `if`（无法处理嵌套块、跨函数参数重命名与多接收者别名）。
- **若错了的返工后果**：局限于 `scripts/check-rc-cleanup.sh` 单个脚本内修正并重跑自检（M-01 内可闭合）。

### D-03：`G2` 嵌套泛型容器扫描与 `@delta.Scoped*`/多跳闭包枚举不动点识别
- **结论**：在 `scripts/check-rc-cleanup.sh` 中对 `G2` 做两项升级：
  1. 新增 `typeContainsArrayOrDequeOf(rawType, entryTypeRe)`，基于平衡 `[...]` 递归解析泛型参数：凡任意嵌套层存在 `(?:@[A-Za-z0-9_]+\.)?(?:Array|Deque)[<inner>]` 且 `<inner>` 匹配 `entryTypeRe`（覆盖 `Map[Int, Array[RawEntry]]`、`Ref[Map[K, Deque[RawEntry]]]`、`Array[Array[RawEntry]]` 等），均将对应宿主字段纳入 `arrayOrDequeOwners` 触发 `G2` 条目不可变裸闭包检查；外层容器的 `G1` 清理规则仍只看最外层 `getCollectionKind(field.rawType)`，确保外层 `Map` 不被误要求 `.shrink_to_fit()`。
  2. 将闭包枚举识别升级为跨包不动点（在所有包解析后、逐包审计前统一收敛）：
     - 变体载荷提取为去除首标识符变体名后的剩余文本；初始即标记直接含 `->`、含 `ScopedAction` / `ScopedCallback[...]`、或含包裹 `->`/`ScopedAction`/`ScopedCallback` 的 `ScopedCell[...]` 的变体为 `hasClosure = true`；
     - 不动点迭代中，凡变体载荷引用任一已知本包/跨包闭包枚举（含 `@delta.ScopedCell[...]` 包装）、或引用本包/跨包 `closureHoldingStructs`（含直接与间接持闭包结构体）的，一律标记 `variant.hasClosure = true` 并更新 `publicClosureEnums`；
     - 在不动点收敛后统一计算 `totalClosureEnums`，确保统计准确且 `nonClosureVariants` 自动排除所有 `@delta.Scoped*` 与二跳/多跳闭包变体。
- **理由**：彻底消除 `Map[K, Array[RawEntry]]` 嵌套隐藏不可变闭包与二跳/Scoped 闭包枚举漏审或误判为安全重置变体的漏洞。
- **证据**：`scripts/check-rc-cleanup.sh:244-279, 434-528, 1236-1260, 1443-1460, 2248-2270`。
- **被否替代方案**：仅匹配一层 `Map[_, Array[_]]` 字符串与仅查一跳变体（会被 `Ref[Map[K, Deque[E]]]` 或三跳枚举绕过）。
- **若错了的返工后果**：局限于 `scripts/check-rc-cleanup.sh`（M-01 内可闭合）。

### D-04：`G3` 可选包装字段剥离与 `Pass 0` 跨包传递持闭包 `pub struct` 不动点导出
- **结论**：在 `scripts/check-rc-cleanup.sh` 中对 `G3` 做两项升级：
  1. 新增 `unwrapOptionalAndRefType(rawType)` 循环剥离外层 `Ref[...]`、`Option[...]` 与尾缀 `?`；在非 `pub` 被动包装结构体字段扫描中移除对 `?` / `Ref[T?]` / `Option[T]` 的跳过，改为对剥离后的内层类型检查是否命中本包 `closureHoldingStructs` 或跨包 `publicClosureStructs`（仍跳过集合类型字段，由集合通道处理）。
  2. 将 `Pass 0` 跨包 `publicClosureStructs` 升级为跨包不动点（与 `D-03` 闭包枚举不动点协同运行直至联合不动点收敛）：
     - 每包按相同规则迭代收敛包内 `closureHoldingStructs`（直接持闭包结构体 + 通过集合字段持有闭包条目的结构体 + 非 `pub` 被动包装结构体）；
     - 对每个 `pub` 结构体 `s`，若 `!ownsRootDeltaRuntime(s)` 且 `closureHoldingStructs.has(s.name)`，则将 `@pkgShortName.${s.name}` 导出至 `publicClosureStructs`；
     - 核查边界：`@shell.DropRouter` 因持 `targets : Map[Int32, DropTargetEntry]` 位于 `src/shell` 的 `closureHoldingStructs` 且不拥有根 `@delta.Runtime`，因而被导出；`AppSession` 无直接闭包字段、无闭包集合字段且为 `pub`（不被 `G3` 归为非 `pub` 被动包装，只通过持有私有 `core : AppCore` 承接 `destroy_wire`），故不进入 `closureHoldingStructs`、不误导出，从而绝不误伤 `DesktopRuntime.slots : Array[WindowSlot]` 或 `SpineRegistry`；继续保持 `entryOwners.has(s.name)` 入审门控，防止非集合单值包装触发 `unknown > 0`。
- **理由**：闭合可选包装字段 `Array[OptWrappedOverlay]` 与跨包间接持闭包 `pub struct`（如 `Array[WrappedDropRouter]`）的 `G3` 逃逸盲区，同时保持全仓零误报与零白名单。
- **证据**：`scripts/check-rc-cleanup.sh:1465-1635`，`src/app/desktop_runtime.mbt:15-55`，`src/spine_native/spine_native.mbt:496-515`，`src/shell/dnd.mbt:324-357`。
- **被否替代方案**：把持有私有非 `pub` 闭包成员的所有 `pub struct` 无条件导出（会错误导出 `AppSession` 并导致 `DesktopRuntime.slots` 误报）。
- **若错了的返工后果**：在 `M-01` 运行全仓 `check-rc-cleanup.sh` 立即暴露，局限于脚本内部调整。

### D-05：公开文档基线计数与上游锁定快照刷新策略
- **结论**：在 `M-01` 全部实测稳定后，统一更新三份公开文档中的旧版上游锁定 SHA、测试规模与门禁计数：
  1. `docs/agent-project-profile.md`（`#L75-L86`）：同步 `native 393/393`、`js 387/387`、`wasm-gc 387/387`、`check-rc-cleanup.sh` 最新 `--self-test` 用例数与全仓 `files=42 audited_structs=38 closure_enums=2 violations=0 unknown=0`、C11 `55` 项、macOS `126` 项、Windows `91` 项；
  2. `src/guide.mbt.md`（`#L325-L340`）：同步 `Current Suite Scale`、`Built-In Static Gates` 及支持矩阵表中的 `Native 393/393`、`JS 387/387`、`Wasm-GC 387/387`、C11 `55` 项、macOS `126` 项、Windows `91` 项与 `check-rc-cleanup` 最新用例数；
  3. `docs/desktop-architecture-overview.md`（`#L31-L35, #L184, #L214-L229`）：更新第 2 节上游锁定 SHA 为 `delta 8f9c0c3b87becc9a44f4f33887925f31508796d1`、`headless 4fa3d376d356329b16a87aff033698e76258a66f`；更新第 6.2 节与第 7 节当前门禁与测试规模计数；完整保留末尾历史运行 `50096134031` 的 CI 实测遥测表并在表头补充「历史运行快照」说明。
- **理由**：彻底消除 `[Stack-P2-02]` 文档计数漂移，同时保留真实历史遥测记录不造假。
- **证据**：`docs/agent-project-profile.md:75-86`、`src/guide.mbt.md:325-340`、`docs/desktop-architecture-overview.md:31-35, 184, 214-229` 及 `evidence/d0/baseline-ci.log`。
- **被否替代方案**：覆写历史运行 `50096134031` 表格里的旧数字为新总数（会造成运行 ID 与历史日志不符）。
- **若错了的返工后果**：纯文档调整（M-02 内闭合）。

## 4. 风险清单

| 编号 | 状态 | 不确定的量 | 依赖它的决定 | 消除方式与分支 |
|---|---|---|---|---|
| `R-01` | 已退休 | 升级 `delta`（`8f9c0c3b`）与 `headless`（`4fa3d376`）后本仓三后端及原生宿主是否出现回归 | `D-01` | 立项期 `d0` 已在本机执行全量 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh`，退出码 `0`（Native `393/393`、JS `387/387`、Wasm-GC `387/387`、C11 `55`、macOS `126`），详见 `evidence/d0/baseline-ci.log`。 |
| `R-02` | 已退休 | `G1`/`G2`/`G3` 加固后是否对现存 42 个 `src/` 生产文件产生误报（`violations > 0` 或 `unknown > 0`）或意外暴露真实 RC 违例 | `D-02`、`D-03`、`D-04` | `c2` 验收者于检查点 `30b580d` 干净克隆独立实跑 `bash scripts/check-rc-cleanup.sh --self-test`（`cases=42 negative_rejected=30 positive_passed=12 temp_cleaned=1`）、`bash scripts/check-rc-cleanup.sh`（`RC_CLEANUP_PASS files=42 audited_structs=38 closure_enums=2 violations=0 unknown=0`）与 27 项独立 `G2`/`G3`/`G1` 对抗探针（27/27 通过），零结构体名白名单且 `src/` 与 `platforms/` 零改动。 |
| `R-03` | 已退休 | GitHub Actions `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台 CI 在新 `delta`/`headless` 锁定 SHA 与 `check-rc-cleanup.sh` v2.1 下是否全绿 | `D-01`–`D-04` | `c4` 验收者独立核验 PR #30（`MERGED`）三平台 GitHub Actions Run `53248025630` 原始日志全绿（`ubuntu-latest` `164898550196`、`macos-latest` `164898549928`、`windows-latest` `164898550100` 均锁定 `delta=8f9c0c3`、`headless=4fa3d37`，`cases=42`、`violations=0 unknown=0`、`393`/`387`/`387`、`moonbit_init=1 exported=59/59`、C11 `55`、macOS `126`、Windows `91` 与三平台外部多包集成全绿），并在 `origin/main`（`16f068029c0ec74828fe76e8cfa286c26f500906`）干净克隆实跑全量门禁与 `verify-clean-clone.sh` 退出码 `0`。 |

## 5. 验收契约

### 契约 C-01（对应核心目标 1：上游锁定同步与三平台全栈零退化）
- **性质**：A 类（CI 回归与三平台合并）+ B 类（发布归档符号与上游工作树零污染）。
- **人口权威来源**：`.github/workflows/ci.yml` 依赖锁定表、本仓全部 11 个 MoonBit 包（`src/**/moon.pkg`）、`platforms/{shared,macos,windows}` 测试套件、仓库外临时目录多包外部消费者、单一发布归档全符号表（`nm -g` / `dumpbin`）。
- **信任基**：MoonBit `1.0` 工具链、Node.js、`clang`/`cl.exe`/`nm`/`dumpbin`、`git`/`gh`、GitHub Actions 三平台 runner、本仓既有门禁脚本。
- **未知即失败**：任何缺失符号、测试失败、上游工作树脏文件或 CI 未通过均判失败。
- **残余容忍**：`0`（抄自 Task 价值判断）。
- **资格化方式**：`ci.yml` 精确包含目标 SHA 且与本地 `.deps/{delta,layout,locus,headless}` 一致；本地五道门禁（`ci.sh`、`check-docs.sh`、`check-rc-cleanup.sh --self-test && check-rc-cleanup.sh`、`test-external-app.sh`、`verify-clean-clone.sh`）退出码 `0`；`audit-native-symbols.mjs` 输出 `moonbit_init=1 exported=59/59`；GitHub PR 三平台 CI 全绿并合入 `main`，在 `origin/main` 干净克隆上复验通过。
- **探索边界**：覆盖本地 macOS/C11、干净克隆、外部多包消费者及三平台 GitHub Actions；全部检查退出码 0 且 `origin/main` 含合并提交即结束。
- **立项真实切片运行（`d0`）**：`evidence/d0/baseline-ci.log`（完整运行 1 次，耗时 `209s`）：通过 `393/393` native、`387/387` js、`387/387` wasm-gc、`55/55` C11、`126/126` macOS、`59/59` 导出符号、失败 `0`、未知 `0`；待验证项为 `ci.yml` 改写后的三平台远程 CI（记为 `R-03`）。

### 契约 C-02（对应核心目标 2：静态 RC 门禁 v2.1 判别力加固与全仓零误报）
- **性质**：A 类（`--self-test` 正反例资格化夹具）+ B 类（全仓 42 个生产 `.mbt` 文件结构审计）。
- **人口权威来源**：① `--self-test` 全部正反例夹具（覆盖既有 30 项 + `G1`/`G2`/`G3` 新增独立正反例，总计 `cases >= 36`）；② `scripts/check-rc-cleanup.sh` 按磁盘自动枚举的 `src/**/*.mbt`（排除 `*_test.mbt`/`*_wbtest.mbt`，当前 `files=42`）。
- **信任基**：Node.js、`scripts/check-rc-cleanup.sh` 无白名单静态解析器。
- **未知即失败**：`unknown > 0` 或 `violations > 0` 或任一 `--self-test` 夹具失败均判失败。
- **残余容忍**：`0`（抄自 Task 价值判断）。
- **资格化方式**：
  - 判别力正反对照：`bash scripts/check-rc-cleanup.sh --self-test` 中每条新增绕过场景（跨接收者 `clear`+`shrink_to_fit`、无关同名局部变量 `let hooks = []`、`if/else` 拆分或单侧漏清、任意业务单侧 `if flag`、`Map[Int, Array[RawEntry]]` 嵌套不可变闭包、含 `@delta.ScopedAction` 或二跳闭包枚举变体漏清/误重置为二跳变体、`Array[OptWrappedOverlay]` 可选字段包装漏 `shrink_to_fit`、跨包 `Array[WrappedDropRouter]` 间接持闭包 `pub struct` 漏 `shrink_to_fit`）均被精确拒收，对应合法正向形态（`if !self.disposed`、非空守卫、跨辅助函数形参重命名 `w.dq.clear(); shrink_dq_helper(w)`、合规嵌套/可选/跨包清理）均通过，且 `cases >= 36`、`temp_cleaned=1`；
  - 全仓零硬编码结构体名白名单核验（核查脚本 diff 零结构体名特判）且 `bash scripts/check-rc-cleanup.sh` 输出 `RC_CLEANUP_PASS files=42 audited_structs>=38 closure_enums=2 violations=0 unknown=0`。
- **探索边界**：覆盖 `REQ-02`–`REQ-05` 所列全部 `G1`/`G2`/`G3` 场景及全仓 42 个生产文件；全部自检正反例与全仓审计通过后结束。
- **立项真实切片运行（`d0`）**：`evidence/d0/slice-unit-costs.txt`（5 次实测中位）：
  - `--self-test`：`74.8 ms`（30 项：通过 `30`，失败 `0`，未知 `0`，单位成本 `~2.5 ms/case`）；
  - 全仓审计：`436.7 ms`（42 文件 / 38 结构体 / 2 闭包枚举：通过 `38`，失败 `0`，未知 `0`，单位成本 `~10.4 ms/file`）。

### 契约 C-03（对应核心目标 3：公开开发文档刷新与门禁通过）
- **性质**：A 类（`README.mbt.md` 与 `src/guide.mbt.md` doctest）+ B 类（5 份公开开发文档及全仓 205 个文本文件静态文档门禁）。
- **人口权威来源**：`scripts/check-docs.sh` 枚举的 5 份公开开发文档（`README.mbt.md`、`src/guide.mbt.md`、`AGENTS.md`、`docs/agent-project-profile.md`、`docs/desktop-architecture-overview.md`）与 `src/`、`scripts/`、`platforms/`、`.github/` 全部文本文件（基线 `scanned_files=205`）。
- **信任基**：MoonBit `1.0` doctest（`moon test --target js README.mbt.md src/guide.mbt.md`）、Node.js、`scripts/check-docs.sh`。
- **未知即失败**：任何坏链、私有绝对路径、骨架残留、文档计数与实测不符、`root_pub != 1`、`app_leaks != 0` 或 doctest 失败均判失败。
- **残余容忍**：`0`（抄自 Task 价值判断）。
- **资格化方式**：`bash scripts/check-docs.sh` 输出 `DOCS_CHECK_PASS docs=5 ... root_pub=1 app_leaks=0`；`moon test --target js README.mbt.md src/guide.mbt.md` 退出码 `0`；人工抽查 3 份目标文档的 SHA 与计数与实际门禁输出逐项一致且历史 CI 表保留原标注。
- **探索边界**：限定于 `REQ-06` 指定的 3 份文档及 `check-docs.sh` 覆盖全集；门禁与核对通过即结束。
- **立项真实切片运行（`d0`）**：`evidence/d0/slice-unit-costs.txt`（5 次实测中位）：`check-docs.sh` `71.5 ms`（`docs=5 links=86 canonical_urls=7 scanned_files=205`，失败 `0`，未知 `0`）。

## 6. 圈计划

| 里程碑 | 状态 | 前置 | 覆盖要求 | 退休风险 | 进度量 | 估算圈数 | 可观察结果与验收命令 |
|---|---|---|---|---|---|---|---|
| `M-01` | 已完成 | 无 | `REQ-01`–`REQ-05` | `R-02` | `open_deliverables(down)` (`6 -> 2`) | 2 圈 | `.github/workflows/ci.yml` 锁定新 SHA；`scripts/check-rc-cleanup.sh` v2.1 完成 `G1`/`G2`/`G3` 加固及 `--self-test` (`cases >= 36`) 全绿，全仓 42 文件 `violations=0 unknown=0`，`src/` 与 `platforms/` 零改动。验收命令：`bash scripts/ensure-deps.sh && bash scripts/check-rc-cleanup.sh --self-test && bash scripts/check-rc-cleanup.sh && PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` |
| `M-02` | 已完成 | `M-01` | `REQ-06` | 无 | `open_deliverables(down)` (`2 -> 1`) | 1 圈 | 3 份公开开发文档的上游 SHA、门禁与测试规模计数同步为最新实测值，保留历史 CI 快照表标注；文档 doctest 与链接门禁全绿。验收命令：`moon test --target js README.mbt.md src/guide.mbt.md && bash scripts/check-docs.sh && PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` |
| `M-03` | 已完成 | `M-02` | `REQ-07`（含合入 `main`） | `R-03` | `open_deliverables(down)` (`1 -> 0`) | 1 圈 | 合并最新 `origin/main`；本地五道门禁（`ci.sh`、`check-docs.sh`、`check-rc-cleanup.sh --self-test && check-rc-cleanup.sh`、`test-external-app.sh`、`verify-clean-clone.sh`）全绿；推送分支、PR 三平台 CI（`ubuntu-latest`/`macos-latest`/`windows-latest`）全绿后 `--merge` 合入 `main`；验收者在 `origin/main` 干净克隆上复验通过并核对三平台 CI 运行记录。 |

### 初始步划分

- **`M-01 / Step 1`（竖切片：上游锁定同步 + `G1` 同接收者配对与条件分支加固）**：
  - 完成 `REQ-01`（更新 `.github/workflows/ci.yml` 中 `delta`/`headless` `ref` 并核验本地 `.deps/` 一致）；
  - 完成 `REQ-02`（`scripts/check-rc-cleanup.sh` 移除裸同名回退、基于 `extractStructLiterals` 收紧绑定、按归一化接收者分桶与跨辅助函数实参→形参映射、结构化 `if/else` 交集与单侧守卫白名单）；
  - 完成 `REQ-05` 中 `G1` 对应负向/正向 `--self-test` 夹具；
  - 验证：`bash scripts/check-rc-cleanup.sh --self-test && bash scripts/check-rc-cleanup.sh`（全仓 `files=42 violations=0 unknown=0`，`cases >= 34`）。
- **`M-01 / Step 2`（`G2` 嵌套泛型容器与多跳闭包枚举 + `G3` 可选包装字段与跨包不动点导出 + 完整 M-01 门禁）**：
  - 完成 `REQ-03`（`typeContainsArrayOrDequeOf` 递归泛型扫描 + 跨包不动点多跳/`@delta.Scoped*` 闭包枚举识别与 `totalClosureEnums` 收敛后统计）；
  - 完成 `REQ-04`（剥离 `T?`/`Option[T]`/`Ref[T?]` 的 `G3` 扫描 + `Pass 0` 跨包 `publicClosureStructs` 不动点导出且不误伤 `AppSession`/`WindowSlot`/`SpineRegistry`）；
  - 完成 `REQ-05` 中 `G2`/`G3` 全部新增负向/正向 `--self-test` 夹具（总计 `cases >= 36` 全绿、`temp_cleaned=1`）；
  - 跑完 `M-01` 全套验收命令（含 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh`），确认 `src/` 与 `platforms/` 零修改并标 `M-01` 为 `待审`。
- **`M-02 / Step 1`（公开开发文档基线刷新与 doctest/文档门禁）**：
  - 完成 `REQ-06`（刷新 `docs/agent-project-profile.md`、`src/guide.mbt.md`、`docs/desktop-architecture-overview.md`，保留历史 CI 运行表标注）；
  - 运行 `moon test --target js README.mbt.md src/guide.mbt.md && bash scripts/check-docs.sh && PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh`，标 `M-02` 为 `待审`。
- **`M-03 / Step 1`（五道本地门禁、PR 三平台 CI 全绿与合入 `main`）**：
  - 合并最新 `origin/main`（`git fetch origin && git merge --no-edit origin/main`）；
  - 运行本地五道门禁：`PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`bash scripts/check-rc-cleanup.sh --self-test && bash scripts/check-rc-cleanup.sh`、`bash scripts/test-external-app.sh`、`bash scripts/verify-clean-clone.sh`；
  - 推送分支 `origin prism-rc-gate-v2-hardening-and-delta-pin-sync`，创建/转正 PR，轮询确认检查已注册后执行 `gh pr checks prism-rc-gate-v2-hardening-and-delta-pin-sync --watch` 确认三平台全绿，执行 `gh pr merge prism-rc-gate-v2-hardening-and-delta-pin-sync --merge` 合入 `main`，标 `M-03` 为 `待审`（由验收者在 `origin/main` 干净克隆上终验）。

### 量反映不了的完成条件（每圈逐条核对）
- `scripts/check-rc-cleanup.sh` 零硬编码结构体名白名单；
- `src/` 运行时代码与 `platforms/` 原生宿主代码零改动（除非 `R-02` 分支 B 经复评确认）；
- 5 份开发文档与全仓无机器私有路径、无下游业务产品名或嵌入式引擎名、`.deps/*` 零污染；
- `docs/desktop-architecture-overview.md` 保留历史 CI 运行 `50096134031` 快照表及历史标注；
- PR 三平台 CI 运行记录全部绿灯且已合入 `origin/main`。

## 7. 估算与硬预算

- **预计总圈数 `C = 4`**（`M-01`: 2 圈，`M-02`: 1 圈，`M-03`: 1 圈）。
- **单位成本假设与实测依据**：
  - 静态门禁实测中位耗时极低（`check-docs.sh` `71.5 ms`、`check-rc-cleanup.sh --self-test` `74.8 ms`、`check-rc-cleanup.sh` `436.7 ms`），完整本地 `ci.sh` 实测 `~3.5 min`，远程三平台 PR CI 历史参考 `~5–8 min`（见 `docs/desktop-architecture-overview.md` 历史表）。
  - 工作者单步预计墙钟：`M-01` 每步 `5–10 min`，`M-02` `3–5 min`，`M-03` `12–18 min`（含 `verify-clean-clone.sh` 与三平台 PR CI 等待）；验收者单圈预计 `3–8 min`（按「验收的范围与局部保留续验」，`M-01 Step 1` 仅运行受影响的静态门禁，标 `待审` 时跑完整里程碑命令）。
  - 下一次核对点：`M-01` 完成时核对实际圈数与单步墙钟。
- **硬预算**：付费外部验证上限 `0` 美元（来自 Task 价值判断，当前已用量 `0` 美元）；无额外用户指定的时间或圈数硬上限。
