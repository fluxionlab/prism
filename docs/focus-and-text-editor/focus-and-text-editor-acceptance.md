# 验收记录：focus-and-text-editor（Q-03）

## 未闭合缺陷

无。（当前里程碑已切换至 `M-02`；`M-01` 的全部 4 项阻塞缺陷 `DEF-01..DEF-04` 已在代码提交 `ae4f92a` 修复并通过 `cycle 2` 干净克隆独立复验与对抗审查闭合，详见 `docs/focus-and-text-editor/evidence/cycle-2/verify_cycle2_independent.log` 与 `retro.md`。）

## 根因与范围

- **本圈（`cycle 2`）闭合核验摘要**：
  - 在 `28170b5`（代码 `ae4f92a`）干净克隆 `_build/verify-cycle-2` 复跑 `C-1`（三后端 `--deny-warn` 与 16/16 单测）及全仓 `bash scripts/ci.sh` 全 7 步零警告通过，边界越界 `0`、禁止导入 `0`、`.deps/*` 零污染。
  - 独立派生 5 组深化对抗用例 `ADV2-1..ADV2-5`（覆盖全禁用再启用、4 层交错陷阱移除与 `restore_on_pop=false` 快照转发、多无关漫游组与跨陷阱域约束、非聚焦行容器后代聚焦单次迁移、`DISPOSING` 全 8 入口拦截及双平台修饰键消歧），三后端 `21/21` 全绿。
  - 逐行普查 `src/focus/*.mbt` 全部 27 处 `is_intrinsically_focusable` / `is_effectively_focusable` 调用点，确认 `RovingGroup` 持久化元数据路径与活跃陷阱域约束已彻底拆分；负向还原 `sync_roving_tab_indices` 稳定触发 `DEF-01` 断言失败（`exit=2`）。
- **当前里程碑（`M-02`）无未闭合缺陷**。

## 下一步要达成的结果

- **目标里程碑与步**：`M-02` / `M-02.1`（起新工作者实现 `src/editor/` 纯数据编辑内核与双平台 IME 组合状态机；`M-02` 当前保持 `开放`，`M-02.2` 再补齐 `@layout`+`@locus` 视图控制器与复合集成后标 `待审`）。
- **必须成立的不变量、输入范围与判定标准**：
  1. **不变量 1（包隔离与单向依赖，R8 / D-01）**：新建 `src/editor/`（包名 `fluxionlab/prism/editor`），`src/editor/moon.pkg` 仅依赖白名单允许包（`fluxionlab/delta`、`fluxionlab/layout`、`fluxionlab/locus`、`fluxionlab/prism/focus` 中实际需要的包），严禁导入 `fluxionlab/prism/app`、`src/*_native`、`src/ffi` 或 `fluxionlab/headless`；严禁修改 `src/focus/`、`src/editor/`、`docs/focus-and-text-editor/` 以外的任何仓库文件；运行 `bash scripts/update-mbti.sh` 生成并纳入 `src/editor/pkg.generated.mbti`。
  2. **不变量 2（UTF-16 簇边界安全与纯数据编辑内核，R5 / D-06）**：
     - **输入范围**：空串、ASCII、中文/CJK、混合四字节 Emoji 代理对（如 `"😀"`、`0xD800..0xDBFF` + `0xDC00..0xDFFF`）、`\r\n` / `\n` / 孤立 `\r`、单行模式（`single_line=true`，过滤或规范化换行）与多行文本、任意越界或落在代理对/`\r\n` 中间的 `Int32` UTF-16 偏移输入。
     - **判定标准**：所有偏移钳制、光标移动、选区设置、插入、退格（Backspace）、前删（Delete）与范围切片严格保持 UTF-16 簇完整性，绝不产生孤立代理码元或劈裂 `\r\n`；完整支持字符左/右、词左/右（区分 ASCII 字母数字、CJK、标点、空白）、行首/行尾、文档首/尾、上下行移动（支持传入 `@layout.TextLayoutQuery` 时维持视觉 `preferred_x` 及纯数据逻辑行回退）与 `Shift` 扩展选区（保留 `anchor`/`focus` 方向性）。
  3. **不变量 3（有界可合并 Undo/Redo 栈与剪贴板命令，R5 / D-06）**：
     - **输入范围**：连续单字符键入、连续退格、空白/换行/光标跳转/粘贴/IME 提交/显式分组断开、超 `max_history`（默认 256）次操作、新编辑截断 Redo 历史、选区/空选区下的 `copy`/`cut`/`paste`。
     - **判定标准**：相邻同向键入/退格按规则合并，分组边界清晰；Undo/Redo 完整无损还原文本与 `TextSelection`；超过 `max_history` 时准确淘汰最旧记录且历史长度严格受界；IME 组合中间步骤不污染 Undo 栈，仅最终提交产生单条原子记录；`copy`/`cut`/`paste` 在有选区与空选区下语义精确且维护簇边界。
  4. **不变量 4（双平台 IME 组合状态机与外部回写版本锁，R7 / D-07）**：
     - **输入范围**：macOS `NSTextInputClient` 语义（`set_marked_text` 含内部子选区与可选 `replacement_range`、`insert_text`、`unmark_text` 确认提交）与 Windows `TSF`/`IMM32` 语义（`update_composition` 含 `cursor_pos`、`commit_composition`、`cancel_composition` 撤销并还原 `original_replaced_text` 与原选区），查询接口（`display_text`、`has_marked_text`、`marked_range`、`selected_range`、`attributed_substring`），以及失焦收口（参考评审注意事项 `N-02`）；外部信号通过 `apply_external_text(text, expected_version)` 在组合前、组合中、提交后、取消后携带陈旧/当前/更新版本号回写。
     - **判定标准**：`expected_version < edit_version` 一律返回陈旧忽略且零状态变更；组合期间任何非陈旧外部回写一律暂存（不覆写组合串、不破坏子选区、不改变 `display_text()`）；组合提交（`commit_composition`/`insert_text`/`unmark_text`）推进 `edit_version += 1` 后，组合期暂存的旧版外部快照因版本号落后自动失效丢弃（绝不吞词）；组合取消（`cancel_composition`）还原原文本后，若暂存快照版本 `>= edit_version` 则安全应用并推进版本号；所有子选区与替换范围均按 UTF-16 簇边界对齐。
  5. **不变量 5（负向资格化与三后端门禁，C-2 / C-3）**：留存至少 1 处负向资格化证据（如破坏代理对边界对齐或移除组合期版本锁在单测中稳定失败、还原后通过），`./src/editor` 与 `./src/focus` 在 `native`、`js`、`wasm-gc` 三后端 `--deny-warn` 类型检查与全部单测零警告通过，全仓 `bash scripts/ci.sh` 全 7 步零警告通过。
- **完成条件**：
  - 实现 `src/editor/` 纯数据 UTF-16 编辑缓冲、导航/选区/Undo-Redo/剪贴板与双平台 IME 状态机及三后端全覆盖单元测试；
  - 运行 `bash scripts/update-mbti.sh` 同步 `src/editor/pkg.generated.mbti`；
  - 在 `docs/focus-and-text-editor/evidence/cycle-3/` 留存 `C-2` 三后端检查与单测日志、负向资格化日志、边界/依赖检查日志与 `bash scripts/ci.sh` 日志；
  - 提交检查点并在本文件末尾写明「工作者提案」（`M-02` 保持 `开放`，等待 `M-02.2` 完成视图层与 `R-02` 复合回归后再标 `待审`）。
- **下一圈可二元判定的预期（供 `cycle 3` 验收者逐条核对）**：
  1. `./src/editor` 在 `native`、`js`、`wasm-gc` 三后端 `--deny-warn` 类型检查与全部单元测试 0 警告、0 失败通过，完整覆盖 R5 全部编辑/导航/Undo-Redo/剪贴板能力与 R7 纯状态机 IME 语义（含版本锁与取消/提交重验），且 `docs/focus-and-text-editor/evidence/cycle-3/` 留存至少 1 处负向资格化证据。
  2. `git diff --name-only origin/main...HEAD` 越界文件数为 `0`，`src/focus/moon.pkg` 与 `src/editor/moon.pkg` 禁止导入数为 `0`，全仓 `bash scripts/ci.sh` 退出码 `0`（含 `.mbti` 零漂移与 `.deps/*` 零污染）。
  3. 进度量 `未达成的编号要求项(down)` 由 `4` 降至 `3`（R5 达成，剩余 R6、R7 视图/复合部分在 `M-02.2`，R8 远端合入在 `M-03`）。
- **预计投入**：工作者 `M-02.1` 活动墙钟 `12–18m`，`cycle 3` 独立验收者 `4–5m`。

## 门禁

- **当前应红**：
  - `src/editor/` 尚未创建，`moon test --target native ./src/editor` 当前无目标包。
- **完成应绿**：
  - `moon check --deny-warn --target native ./src/editor && moon check --deny-warn --target js ./src/editor && moon check --deny-warn --target wasm-gc ./src/editor`
  - `moon test --target native ./src/editor && moon test --target js ./src/editor && moon test --target wasm-gc ./src/editor`
  - `git diff --name-only origin/main...HEAD | grep -vE '^(src/focus/|src/editor/|docs/focus-and-text-editor/|$)'`（空输出，0 条越界）
  - `grep -E '"fluxionlab/prism/(app|[^"]*_native|ffi)|"fluxionlab/headless' src/focus/moon.pkg src/editor/moon.pkg`（空输出，0 条禁止导入）
  - `bash scripts/ci.sh`
- **不得退化**：
  - 已完成里程碑 `M-01`（`./src/focus` 三后端 `--deny-warn` 与 16/16 单测）及全仓基线 `bash scripts/ci.sh` 全 7 步（含 `C11_ROUNDTRIP_PASS tests=15`、`MACOS_HOST_PASS tests=16`、`WINDOWS_STATIC_OK`、`.deps/{delta,layout,locus}` 零污染）。

## 工作者提案

- **本步完成内容**（代码检查点提交：`c5432ca`）：
  1. 新建纯同构子包 `src/editor/`（`fluxionlab/prism/editor`），`src/editor/moon.pkg` 仅导入白名单依赖 `"fluxionlab/layout"`，严禁反向导入 `app`/`*_native`/`ffi`/`headless`，零越界修改。
  2. 实现 `src/editor/utf16.mbt`：UTF-16 簇边界判定、向下/向上对齐、前/后簇步进、簇安全切片与范围替换、单行模式换行过滤（保留代理对）、逻辑行首/尾与簇列定位、区分 ASCII 字母数字/CJK/标点与 Emoji/空白/换行的前后词边界计算，绝不劈裂代理对（`0xD800..=0xDBFF` + `0xDC00..=0xDFFF`）与 `\r\n`。
  3. 实现 `src/editor/types.mbt` 与 `src/editor/undo.mbt`：`TextRange`、`TextSelection`（保持 `anchor`/`focus` 方向性）、`CompositionState`、`ExternalSyncResult`、`BlurPolicy`、`EditorConfig`、`EditorDiagnostics`，以及 O(1) 均摊有界可合并 `UndoStack`（默认 `max_undo_history = 256`，相邻单字符键入/退格/前删按同向合并并在空白/换行/光标移动/粘贴/IME 提交/显式 `break_undo_group` 断开，超界淘汰最旧记录，新编辑截断 Redo 栈）。
  4. 实现 `src/editor/state.mbt`（`TextEditorState`）：单/多行编辑与导航（含纯数据 `move_up`/`move_down` 逻辑列保持与接入 `@layout.TextLayoutQuery` 的 `move_up_with_layout`/`move_down_with_layout` 视觉 `preferred_x` 保持及软换行防反弹保护）、`Shift` 扩展选区、剪贴板 `copy`/`cut`/`paste` 纯数据命令、完整覆盖 macOS `NSTextInputClient`（`set_marked_text` 含内部子选区与 `replacement_range`、`insert_text`、`unmark_text` 确认提交、`attributed_substring` 含实际对齐范围）与 Windows `TSF`/`IMM32`（`update_composition`、`commit_composition`、`cancel_composition` 无损还原原选区与原文本）语义的 IME 状态机、`on_blur` 失焦收口（`N-02`），以及 `apply_external_text(text, expected_version)` 版本锁（陈旧版本忽略、组合期暂存不覆写组合串、提交推进版本自动丢弃陈旧暂存、取消后按版本重验应用，且确保 `!has_marked_text() ==> !has_pending_external_sync`）。
  5. 编写 10 组覆盖 R5 与 R7 纯状态机/边界/对抗场景的单元测试（`src/editor/editor_test.mbt`），运行 `bash scripts/update-mbti.sh` 同步 `src/editor/pkg.generated.mbti` 并纳入 Git。
- **实际投入**：活动墙钟约 `12m`（位于预计 `12–18m` 区间内）。
- **对照预期的完成情况**：
  1. 预期 1：`./src/editor` 在 `native`/`js`/`wasm-gc` 三后端 `--deny-warn` 类型检查 0 警告、10/10 单测全绿，且 `src/focus/` 三后端 16/16 零退化（证据：`docs/focus-and-text-editor/evidence/cycle-3/c2_editor_tests.log`）；2 组负向资格化对照（破坏 UTF-16 代理对边界检查、破坏 `apply_external_text` 组合期暂存锁）均稳定触发目标测试失败（`exit=2`），还原后 10/10 全绿（证据：`docs/focus-and-text-editor/evidence/cycle-3/negative_qualification.log`）。
  2. 预期 2：`git diff --name-only origin/main...HEAD` 越界文件数为 `0`，`src/{focus,editor}/moon.pkg` 禁止导入数为 `0`（证据：`docs/focus-and-text-editor/evidence/cycle-3/c3_boundary_and_deps.log`）；全仓 `bash scripts/ci.sh` 全 7 步零警告通过（`native 62/62`、`js 59/59`、`wasm-gc 59/59`、`C11 15/15`、`macOS 16/16`、`WINDOWS_STATIC_OK`、`.deps/*` 零污染；证据：`docs/focus-and-text-editor/evidence/cycle-3/ci_full.log`）。
  3. 预期 3：进度量 `未达成的编号要求项(down)` 本步自测值 **`3`**（R5 达成；R6 视图层与 R7 视图/复合集成在 `M-02.2`，R8 远端 PR+CI 合入在 `M-03`），`M-02` 按约定保持 `开放`（未标 `待审`）。
- **下一步提案及理由**：验收者复验 `M-02.1` 后，推进至 `M-02.2`（在 `src/editor/` 实现 `@layout` + `@locus` + `@delta` 保留场景图视图控制器 `TextEditorView`、独立 `2px` 闪烁光标节点 4K 微脏区 `< 1000 px²` 且 `text_measure_calls == 0`、鼠标点击与跨界负坐标指针捕获拖拽及卸载自愈、嵌套滚动 `local_to_world_rect` 候选窗坐标、组合期 `RxList` 同 key `Reorder` + 外部迟到信号复合集成回归并退休风险 `R-02`、全层 `is_clean()` / `is_strictly_clean()` 清零验证，完成后标 `M-02` 为 `待审`）。
- **复评或换量提案**：无（进度量与两步拆分及估算 `C = 5` 保持一致）。
- **向主 agent 提过的问题及回答**：无。
