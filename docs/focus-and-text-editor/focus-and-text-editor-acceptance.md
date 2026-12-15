# 验收记录：focus-and-text-editor（Q-03）

## 未闭合缺陷

无（立项刚通过，尚未进入实现圈）。

## 根因与范围

无（尚无实现缺陷）。

## 下一步要达成的结果

- **目标里程碑与步**：`M-01` / `M-01.1`（`next-step: M-01.1：实现 src/focus/ 全部核心模块、更新 .mbti 并通过三后端全覆盖单测与 bash scripts/ci.sh`）
- **要成立的不变量与覆盖范围**：
  1. **强隔离与单向无环边界（R8 / D-01）**：仅新建/修改 `src/focus/` 与 `docs/focus-and-text-editor/`（工作证据/提案），严禁修改 `src/app/`、`src/wire/`、`src/spine_native/`、`src/moon.pkg`、`platforms/`、`scripts/` 或 `.deps/*`；`src/focus/moon.pkg` 严禁导入 `fluxionlab/prism/app`、`src/*_native`、`src/ffi` 或 `fluxionlab/headless`。
  2. **作用域绑定与代数安全清零（R1 / D-02）**：可聚焦节点、焦点陷阱、漫游组、监听器/快捷键与列表绑定全部采用代数安全句柄，挂靠 `@delta.OwnerScope` 时经 `rt.try_create_child_scope(owner~)` 挂载幂等清理；父作用域 `DISPOSING` 期间拒绝新注册且零状态分配；全部作用域销毁后 `FocusDiagnostics::is_clean()` 与 `@delta.Runtime::diagnostics().is_clean()` 均为 `true`（无强引用环）。
  3. **焦点环、多层嵌套焦点陷阱与方向键漫游（R2 / D-03）**：
     - `Tab` / `Shift+Tab` 在当前有效域内按 `tab_index > 0` 升序 + `tab_index == 0` 逻辑前序 DFS 闭环循环，跳过不可聚焦/禁用/不可见（含祖先禁用/不可见）与 `tab_index < 0` 节点；
     - 多层嵌套 `FocusTrap` 压栈保存触发前焦点并限制焦点在栈顶陷阱子树内，支持栈顶弹栈与非栈顶陷阱中途销毁；原触发节点存活时归还焦点，原触发节点已卸载时按确定性邻近回退顺序迁移至有效邻近可聚焦节点或 `None`；
     - `RovingGroup` 支持 `Horizontal`、`Vertical`、`Grid(columns)`、`wrap: Bool` 与 `Home`/`End`，并在活跃项卸载时安全迁移至邻近有效项。
  4. **平台敏感快捷键与冒泡拦截（R3 / D-04）**：支持 `PlatformKind`（`MacOS` vs `Windows`）下 `Primary`（macOS 匹配 `Cmd`/Meta 且非 `Ctrl`，Windows 匹配 `Ctrl` 且非 `Meta`）及显式 `Cmd`/`Ctrl`/`Shift`/`Alt` 组合与优先级解析；快捷键在受当前 `FocusTrap` 截断的有效域内按优先级/特异性匹配，背景节点快捷键被严格拦截；未消费按键发往当前焦点节点并沿有效域祖先链冒泡，严格尊重 `stop_immediate_propagation()`、`stop_propagation()` 与 `prevent_default()`。
  5. **`RxList` 全量 `ListPatch` 保焦（R4 / D-05）**：消费 `@delta.RxList` 全部 5 种 `ListPatch`（`Reorder`、`Splice`、`SetAt`、`ReplaceAll`、`Clear`）；同业务 key `Reorder` 及前缀插删（`Splice`）或含存续 key 的 `SetAt`/`ReplaceAll` 中存续焦点身份与聚焦态零丢失、零虚假失焦/获焦抖动；仅当持有焦点的业务 key 被真正移除时，在批次末尾按邻近策略迁移焦点；局部解绑列表绑定后 `@delta` 订阅与作用域全部归零。
- **完成条件**：
  - `src/focus/` 源码与测试实现完毕，运行 `bash scripts/update-mbti.sh` 产出并纳入 `src/focus/pkg.generated.mbti`；
  - `C-1` 全部三后端类型检查（`--deny-warn`）与单元测试 100% 通过，且留存至少 1 处负向资格化证据（定向破坏后测试失败、还原后通过）至 `docs/focus-and-text-editor/evidence/cycle-1/`；
  - `C-3` 本地变更边界检查（0 越界）、单向依赖检查（0 禁止导入）与全仓 `bash scripts/ci.sh` 全 7 步零警告通过；
  - 提交检查点、写入「工作者提案」并将里程碑 `M-01` 标为 `待审`（不标 `已完成`）。
- **下一圈可二元判定的预期（供 `cycle 1` 验收者逐条核对）**：
  1. `moon check --deny-warn` 与 `moon test` 在 `native`、`js`、`wasm-gc` 三后端对 `./src/focus` 全部零警告、0 失败通过，覆盖 R1–R4 全部约定场景及清理归零诊断。
  2. `git diff --name-only origin/main...HEAD` 越界文件数为 `0`，`src/focus/moon.pkg` 禁止导入数为 `0`，全仓 `bash scripts/ci.sh` 退出码 `0`（含 `.mbti` 零漂移与 `.deps/*` 零污染）。
  3. 进度量 `未达成的编号要求项(down)` 由 `8` 降至 `4`（R1–R4 全部达成），且留存至少 1 条负向资格化证据于 `docs/focus-and-text-editor/evidence/cycle-1/`。
- **预计投入**：工作者活动墙钟 `12–18m`，独立验收者 `4–5m`（参考 `docs/window-dpi-and-recovery/retro.md` 实测值）。

## 门禁

- **当前应红（本步新建待转绿）**：`./src/focus` 包尚不存在，`moon check --deny-warn --target native ./src/focus` 与 `moon test --target native ./src/focus` 尚未通过。
- **完成应绿**：
  - `moon check --deny-warn --target native ./src/focus && moon check --deny-warn --target js ./src/focus && moon check --deny-warn --target wasm-gc ./src/focus`
  - `moon test --target native ./src/focus && moon test --target js ./src/focus && moon test --target wasm-gc ./src/focus`
  - `git diff --name-only origin/main...HEAD | grep -vE '^(src/focus/|src/editor/|docs/focus-and-text-editor/|$)'`（空输出，0 条越界）
  - `grep -E '"fluxionlab/prism/(app|[^"]*_native|ffi)|"fluxionlab/headless' src/focus/moon.pkg`（空输出，0 条禁止导入）
  - `bash scripts/ci.sh`
- **不得退化**：基线 `bash scripts/ci.sh` 全 7 步（含既有 `native 36/36`、`js 33/33`、`wasm-gc 33/33`、`C11_ROUNDTRIP_PASS tests=15`、`MACOS_HOST_PASS tests=16`、`WINDOWS_STATIC_OK` 及 `.deps/{delta,layout,locus}` 零污染）。

## 工作者提案

- **执行步与检查点提交**：`M-01.1`，代码检查点提交 `98a86e9`（`feat(focus): implement window focus ring, nested traps, roving focus, shortcuts, and RxList binding`）。里程碑 `M-01` 已自查通过并标为 `待审`。
- **本步完成内容**：
  - 新建纯同构子包 `src/focus/`（`fluxionlab/prism/focus`），`src/focus/moon.pkg` 仅导入 `fluxionlab/delta` 与 `fluxionlab/locus`（零禁止导入、零越界文件修改）：
    - `src/focus/handles.mbt`：实现 7 类代数安全值类型句柄（`FocusId`、`TrapId`、`RovingGroupId`、`FocusListenerId`、`KeyListenerId`、`ShortcutId`、`ListBindingId`）与内部防 ABA `SlotPool[T]`。
    - `src/focus/types.mbt`：实现 `PlatformKind`、`KeyCode`（ASCII 大小写规范化）、`KeyEventKind`、`KeyEvent`、`ShortcutModifiers`（`MacOS` `Primary` -> `Meta && !Ctrl`，`Windows` `Primary` -> `Ctrl && !Meta`）、`ShortcutCombo`、`ShortcutScope`、`KeyEventContext`、`ShortcutContext`、`KeyDispatchResult`、`FocusChangeKind`、`FocusReason`、`FocusChangeEvent`、`RovingOrientation`、`FocusNodeOptions`、`FocusDiagnostics`。
    - `src/focus/manager.mbt`：实现无强引用环 `FocusManager`（仅持 `@delta.Runtime` 与子 `ScopeId?`，通过 `rt.try_create_child_scope(owner~)` 拒绝 dead/foreign/`DISPOSING` 作用域且零分配）、`FocusRing`（`tab_index > 0` 升序 + `tab_index == 0` 逻辑前序 DFS + 祖先禁用/隐藏裁剪）、多层嵌套 `FocusTrap` 栈（原触发节点销毁后确定性邻近回退：剩余兄弟后继→前驱→逐级祖先邻近兄弟→新域焦点环同位邻近索引→首项→`None`，及非栈顶陷阱摘除快照继承）、`RovingGroup`（`Horizontal`/`Vertical`/`Grid(columns)`、`wrap`/钳制、`Home`/`End`、单次 Tab 进出与活跃项卸载邻近迁移）、平台敏感快捷键解析（陷阱域截断、背景节点严格拦截、显式 `block_global_shortcuts` 控制 `Global` 语义、按 `(priority 降序, specificity 降序, 注册序升序)` 裁决与 `pass_through`）及祖先冒泡（`stop_immediate_propagation`、`stop_propagation`、`prevent_default`、`consume`）。
    - `src/focus/list_binding.mbt`：实现 `FocusListBinding[T, K]`，在绑定子 `OwnerScope::with_scope` 内订阅 `@delta.RxList::on_change`（无作用域时显式保存并释放 `PatchSubscription`），消费全部 5 种 `ListPatch`（`Reorder`/`Splice`/`SetAt`/`ReplaceAll`/`Clear`），存续 key 零失焦/获焦抖动，真删除在批次末尾按邻近策略迁移焦点，局部解绑后 `@delta` 订阅数与作用域全归零。
    - `src/focus/focus_test.mbt`：新增 11 条确定性黑盒测试覆盖 R1–R4 全部约定场景、负向/边界输入（`DISPOSING`/foreign/dead 作用域、ABA 句柄复用、循环 `reparent`、不完整 Grid 行、空陷阱、`N-03` 陷阱内 `Global` 语义与局部解绑清零）及全量 `is_clean()`。
    - 运行 `bash scripts/update-mbti.sh` 生成并纳入 `src/focus/pkg.generated.mbti`。
- **实际投入**：活动墙钟约 `12` 分钟（对照预计 `12–18m` 落在下沿）。
- **对照预期的完成情况**：
  1. `C-1` 三后端类型检查与测试：`native` / `js` / `wasm-gc` 全部 `moon check --deny-warn` 0 警告、`moon test` 11/11 通过（证据：`docs/focus-and-text-editor/evidence/cycle-1/c1_focus_tests.log`）。
  2. `C-3` 强隔离边界与全仓门禁：`git diff --name-only origin/main...HEAD` 越界文件数为 `0`，`src/focus/moon.pkg` 禁止导入数为 `0`（证据：`docs/focus-and-text-editor/evidence/cycle-1/c3_boundary_and_deps.log`）；全仓 `bash scripts/ci.sh` 全 7 步零警告通过（`native 47/47`、`js 44/44`、`wasm-gc 44/44`、`C11 15/15`、`macOS 16/16`、`WINDOWS_STATIC_OK`、`.deps/*` 零污染；证据：`docs/focus-and-text-editor/evidence/cycle-1/ci_full.log`）。
  3. 负向资格化证据：执行 2 组定向破坏（A：绕过 `try_create_child_scope` 拒绝使 `R1` 测试失败退出码 `2`；B：`Reorder` 时清空重建节点使 `R4` 两条测试失败退出码 `2`），还原后 11/11 全绿（证据：`docs/focus-and-text-editor/evidence/cycle-1/negative_qualification.log`）。
- **进度量本步值及来源**：建议值 `4`（`未达成的编号要求项(down)` 由 `8` 降至 `4`；R1–R4 已交付待验收，剩余 R5–R7 在 `M-02`、R8 远端合入在 `M-03`；最终数值以验收者独立复跑为准）。
- **下一步提案及理由**：若 `M-01` 验收通过，进入 `M-02.1`——在 `src/editor/` 实现 UTF-16 簇安全文本缓冲（不劈裂 Emoji 代理对与 `\r\n`）、单/多行导航与 `preferred_x`、Shift 选区、有界可合并 Undo/Redo、剪贴板纯数据命令及完整双平台 IME 组合状态机（含版本锁与暂存重验），并附三后端全覆盖单测（理由：按 `D-06`/`D-07` 与圈计划先立稳纯数据编辑与 IME 状态机内核，再在 `M-02.2` 接入 `@layout`+`@locus` 场景图与 `RxList` 复合回归）。
- **复评或换量提案**：无（当前进度量、估算与设计决定均与实测高度一致，无需复评或换量）。
- **向主 agent 提过的问题及回答**：无（设计文档 `D-01..D-05` 与评审注记 `N-03` 已清晰无歧义）。
