# 验收记录：focus-and-text-editor（Q-03）

## 未闭合缺陷

当前里程碑 `M-02`（`开放`）在代码提交 `c5432ca`（文档提交 `848bcb2`）上检出 **4 项阻塞实现缺陷（`DEF-05..DEF-08`）**，复现日志见 `docs/focus-and-text-editor/evidence/cycle-3/verify_cycle3_adversarial.log`（9/9 独立对抗复现用例失败，`native_exit=2`）：

### DEF-05：`apply_external_text(..., record_undo=true)` 经组合态延迟路径重验时丢失 `record_undo` 并清空 Undo 栈
- **现象**：处于活跃 IME 组合态时调用 `apply_external_text("external_undoable", v1, record_undo=true)` 返回 `DeferredDuringComposition`，随后调用 `cancel_composition()` 应用该暂存外部更新后，`undo_depth()` 从 `1` 跌落为 `0`（预期为 `2`，且 `undo()` 应恢复 `"hello!"`）。
- **证据**：`docs/focus-and-text-editor/evidence/cycle-3/verify_cycle3_adversarial.log`（`DEF-05-repro` 失败：`0 != 2`）；`src/editor/state.mbt#L2-L5`、`L300-L330`、`L418-L427`。
- **根因机制与模块**：`跨边界丢字段` · `src/editor/`（`PendingExternalSync` 未携带 `record_undo`，`reconcile_pending_sync_after_composition` 无条件调用 `self.undo.clear()`）。
- **能否在任务基线上复现**：否（`src/editor/` 为本任务 `M-02.1` 新建）。
- **逃逸证明**：在未修改的 `848bcb2` 干净克隆上运行工作者验收命令 `moon test --target native ./src/editor` 全部 10/10 通过；现有单测未覆盖 `record_undo=true` 与组合期延迟路径的组合。
- **逃逸类别**：`B 用例不足`。
- **同类普查**：核查 `apply_external_text` 全部 3 个输入参数（`text`、`expected_version`、`record_undo`）在立即应用路径与延迟重验路径（含 `cancel_composition` 落地以及高版本权威同步在 `commit_composition`/`unmark_text`/`undo`/`redo`/`on_blur` 落地）的一致性，并覆盖多条延迟更新同版本/更高版本覆盖时的参数传递。
- **补救**：使延迟路径与立即路径对 `record_undo` 语义保持严格一致，并在先红后绿回归单测中覆盖 `cancel_composition` 与高版本权威同步落地两条路径的 `record_undo=true` 与 `record_undo=false` 对照。
- **阻塞判断与依据**：**阻塞（范围内）**——位于本任务为 `M-02.1` 新建的产品代码中，直接破坏公开 API `apply_external_text` 契约及 R5/R7 的 Undo 保留与延迟同步重验行为（概念 8）。

### DEF-06：`set_marked_text` / `update_composition` 在 `\r` 与 `\n` 接缝处产出劈裂 `\r\n` 簇的 `marked_range` / `selected_range` / `caret_offset`
- **现象**：多行模式下，当已有文本为 `"\n"`、光标在 `0` 时调用 `set_marked_text("\r", 1, 1)`，或已有文本为 `"a\rb"`、光标在 `2` 时调用 `set_marked_text("\n", 0, 1)`，`display_text()` 形成 `"\r\n"`，但 `marked_range()`、`selected_range()`、`selection()` 与 `caret_offset()` 落在 `"\r\n"` 内部，违反 `is_cluster_boundary(display_text, offset) == true`。
- **证据**：`docs/focus-and-text-editor/evidence/cycle-3/verify_cycle3_adversarial.log`（`DEF-06a-repro` 与 `DEF-06b-repro` 均在 `is_cluster_boundary(display, ...)` 断言失败：`false is not true`）；`src/editor/state.mbt#L49-L52, L128-L155, L200-L205, L1297-L1361`、`src/editor/types.mbt#L114-L135`。
- **根因机制与模块**：`状态模型缺维度` · `src/editor/`（仅在 `marked_text` 局部做了簇边界对齐，未保证拼接进 `display_text()` 后两端的接缝不形成跨界不可分簇）。
- **能否在任务基线上复现**：否（`src/editor/` 为本任务新建）。
- **逃逸证明**：在未修改的 `848bcb2` 干净克隆上运行 `moon test --target native ./src/editor` 全部 10/10 通过；现有测试仅验证了已提交编辑 `insert_text("\r")` 在 `"\n"` 前的对齐，未测试组合态 `set_marked_text` 在 `\r`/`\n` 接缝两侧的簇边界不变量。
- **逃逸类别**：`B 用例不足`。
- **同类普查**：核查全部返回 `display_text()` 坐标偏移或范围的公开查询入口（`selection`、`caret_offset`、`selected_range`、`marked_range`、`attributed_substring` 及 `CompositionState` 快照字段/方法），覆盖前置 `\r` + 组合 `\n`、组合 `\r` + 后置 `\n` 及两端含代理对的情形，同时保证 `cancel_composition()` 仍无损恢复 `committed_text` 与 `original_selection`。
- **补救**：确保所有组合态下的 `display_text()` 范围与光标查询在任意输入下严格满足 `is_cluster_boundary(display_text, offset) == true` 且不破坏无损取消语义，补齐接缝两侧的先红后绿回归单测。
- **阻塞判断与依据**：**阻塞（范围内）**——直接违反 R5、R7 及 Task 价值判断对 `\r\n` 簇劈裂「残余容忍为 `0`」的硬约束（概念 8）。

### DEF-07：`set_marked_text` 与 `insert_text` 将未按簇边界对齐的 `replacement_range` 直接与 `comp.marked_range()` 做裸相等比较，导致组合态提前提交、双条 Undo 与取消失真
- **现象**：当活跃组合串包含四字节 Emoji（如 `committed="A"`、`marked="😀"`、`marked_range=[1, 3)`）且调用方传入落在代理对内部的 `replacement_range=TextRange::new(1, 2)` 时：
  1. `set_marked_text("好", 1, 1, replacement_range=[1, 2))` 误判为区间外，提前 `unmark_text()` 把 `"A😀"` 永久写入 `committed_text` 并压入 Undo 栈，导致后续 `cancel_composition()` 无法还原 `"A"`；
  2. `insert_text("好", replacement_range=[1, 2))` 先 `unmark_text()` 再 `apply_committed_edit`，产生 2 条 Undo 记录（`undo_depth == 2`）且版本号连增两次，单次 `undo()` 暴露未提交的 `"A😀"`；
  3. `set_marked_text("", 0, 0, replacement_range=[1, 2))` 同样误触 `unmark_text()` + 删除，产生 2 条冗余 Undo 记录而非干净取消。
- **证据**：`docs/focus-and-text-editor/evidence/cycle-3/verify_cycle3_adversarial.log`（`DEF-07a-repro` 失败 `"A😀" != "A"`、`DEF-07b-repro` 失败 `2 != 1`、`DEF-07c-repro` 失败 `2 != 0`）；`src/editor/state.mbt#L527-L533, L1254-L1268, L1292-L1315`。
- **根因机制与模块**：`多副本漂移` · `src/editor/`（3 处 `same_target` / `is_default_target` 判定对 `replacement_range` 做未对齐裸比较，与其余路径经 `clamp_utf16` + `snap_utf16_down/up` 规范化的规则漂移）。
- **能否在任务基线上复现**：否（`src/editor/` 为本任务新建）。
- **逃逸证明**：在未修改的 `848bcb2` 干净克隆上运行 `moon test --target native ./src/editor` 全部 10/10 通过；现有单测未覆盖活跃组合期内带未对齐 `replacement_range` 的 3 条分支。
- **逃逸类别**：`B 用例不足`。
- **同类普查**：普查 `src/editor/state.mbt` 中全部接收 `replacement_range?` 或区间参数的入口（`insert_text`、`set_marked_text` 空串与非空串分支、`attributed_substring`），要求**结构性修改**：由单一权威范围规范化辅助函数先在 `display_text()` 上完成越界钳制与簇边界对齐，再判定是否与 `marked_range()` 等价。
- **补救**：收束 3 处 `replacement_range` 等价判定至单一簇边界规范化入口，并补齐 Emoji 与 `\r\n` 未对齐 `replacement_range` 在 `set_marked_text`（非空/空串）与 `insert_text` 上的先红后绿回归单测。
- **阻塞判断与依据**：**阻塞（范围内）**——直接违反 R7「所有子选区与替换范围均按 UTF-16 簇边界对齐」「IME 组合中间过程不入主撤销栈、仅最终提交入一条原子记录」与无损 `cancel_composition` 要求（概念 8）。

### DEF-08：活跃 IME 组合期内存在高版本权威 `pending_external_sync` 时，`cut`、`insert_text(replacement_range)` 与 `set_marked_text(replacement_range)` 在中途 `unmark_text()` 触发缓冲替换后继续将旧坐标施用于新权威文本
- **现象**：当活跃组合期内已有高版本外部同步挂起（如 `apply_external_text("0123456789", 10L)` 或 `apply_external_text("AUTHORITATIVE", 10L)`）：
  1. 组合子选区为 `"你"`（`[5, 6)`）时调用 `cut()`，`unmark_text()` 先用 `"0123456789"` 替换缓冲，随后 `cut()` 用旧偏移 `[5, 6)` 切走并返回 `"5"`，把权威文本篡改为 `"012346789"`；
  2. 调用 `insert_text("H", replacement_range=[0, 1))`，`unmark_text()` 先落地 `"AUTHORITATIVE"`，随后旧范围 `[0, 1)` 将其篡改为 `"HUTHORITATIVE"`；
  3. 调用 `set_marked_text("", 0, 0, replacement_range=[0, 1))`，`unmark_text()` 先落地 `"AUTHORITATIVE"`，随后旧范围 `[0, 1)` 删去首字母将其篡改为 `"UTHORITATIVE"`；
  4. 同类 `set_marked_text(non_empty, ..., replacement_range)` 在 `unmark_text()` 落地新权威文本后继续用旧范围 `[rr.start, rr.end)` 在新文本上开启组合。
- **证据**：`docs/focus-and-text-editor/evidence/cycle-3/verify_cycle3_adversarial.log`（`DEF-08a-repro` 失败 `cut_res == Some("5")` 且文本被改为 `"012346789"`、`DEF-08b-repro` 失败 `"HUTHORITATIVE" != "AUTHORITATIVE"`、`DEF-08c-repro` 失败 `"UTHORITATIVE" != "AUTHORITATIVE"`）；`src/editor/state.mbt#L534-L550, L770-L799, L1268-L1286, L1314-L1360`。
- **根因机制与模块**：`异步竞态` · `src/editor/`（复合操作中途调用 `unmark_text()` 过早触发 `reconcile_pending_sync_after_composition()` 切换底层文本，后半段未感知坐标空间已失效）。
- **能否在任务基线上复现**：否（`src/editor/` 为本任务新建）。
- **逃逸证明**：在未修改的 `848bcb2` 干净克隆上运行 `moon test --target native ./src/editor` 全部 10/10 通过；现有单测仅验证了无高版本 `pending_external_sync` 时的 `cut()` 与外部 `replacement_range`，未交叉测试高版本权威暂存与组合态复合操作。
- **逃逸类别**：`B 用例不足`。
- **同类普查**：普查 `src/editor/state.mbt` 中全部在组合态下调用 `unmark_text()` 的复合操作入口（`cut`、`insert_text` 外部 `replacement_range`、`set_marked_text` 空/非空外部 `replacement_range`、`delete_*`、`insert_newline`、`set_caret`/`set_selection`/`select_all`、`move_*`），要求**结构性修改**：确保组合态内基于旧 `display_text()` 坐标的复合操作与延迟外部同步重验保持原子时序边界，绝不允许旧坐标/旧范围在权威外部同步落地后静默切改新权威文本，且保持 `!has_marked_text() ==> !has_pending_external_sync` 不变量。
- **补救**：修复上述全部 4 处组合态复合操作与高版本 `pending_external_sync` 的交错时序（含 `cut` 不得返回或篡改无关权威文本字符、外部 `replacement_range` 不得篡改权威文本），补齐覆盖全部 4 条入口的先红后绿回归单测。
- **阻塞判断与依据**：**阻塞（范围内）**——直接违反 R5 剪贴板 `cut` 语义与 R7 组合态外部回写版本锁及延迟重验完整性（概念 8）。

## 根因与范围

- **本圈（`cycle 3`）干净克隆独立复验摘要**：
  - 在最后提交 `848bcb2`（代码 `c5432ca`）的干净克隆 `_build/verify-cycle-3` 上复跑 `C-2`（`./src/editor` 三后端 `--deny-warn` 与 10/10 单测）、`M-01` 非退化（`./src/focus` 三后端 `--deny-warn` 与 16/16 单测）、`C-3` 本地边界与依赖检查（`OUT_OF_BOUNDS=[]`、`FORBIDDEN=[]`）以及全仓 `bash scripts/ci.sh` 全 7 步均零警告通过（`native 62/62`、`js 59/59`、`wasm-gc 59/59`、`C11 15/15`、`macOS 16/16`、`WINDOWS_STATIC_OK`、`.deps/*` 零污染）。
  - 独立对抗审查新增 10 条用例（`DEF-05..DEF-08` 9 条定向复现 + 1 条 `ADV3-pass` 综合压力测试涵盖 `max_undo_history=1` 压缩、非 BMP CJK/Emoji/连续换行词边界、短首行软换行 `move_up_with_layout`/`move_down_with_layout` 与反向选区跨 Emoji/CRLF 删除）；`ADV3-pass` 通过，9 条定向复现全部稳定失败（`exit=2`，日志见 `docs/focus-and-text-editor/evidence/cycle-3/verify_cycle3_adversarial.log`）。
  - 复发核查：`M-01` 历史缺陷（`DEF-01..DEF-04`）均属 `src/focus/`；本圈 `DEF-05..DEF-08` 均首次出现在新建的 `src/editor/` 中，无复发。其中 `DEF-07`（3 处 `replacement_range` 未复用统一簇边界规范化）与 `DEF-08`（4 处组合态复合操作与高版本 `pending_external_sync` 重验时序冲突）具有跨入口共性根因，已列为本步结构性修复完成条件。
  - 临时验证克隆 `_build/verify-cycle-3` 已在复验完成后彻底清理。

## 下一步要达成的结果

- **目标里程碑与步**：`M-02` / `M-02.1`（续用同一步工作者闭合阻塞缺陷 `DEF-05..DEF-08`；`M-02` 保持 `开放`，等待 `M-02.2` 完成后再标 `待审`）。
- **必须成立的不变量、输入范围与判定标准**：
  1. **不变量 1（延迟外部同步与立即路径参数一致，闭合 `DEF-05`）**：
     - **输入范围**：活跃 IME 组合期内通过 `apply_external_text(text, expected_version, record_undo=true|false)` 写入的暂存外部更新（含同版本覆盖、高版本权威更新与低版本忽略），经 `cancel_composition`、`commit_composition`、`unmark_text`、`undo`、`redo`、`on_blur` 任一出口落地。
     - **判定标准**：当暂存更新实际应用且 `record_undo=true` 时，保留既有 Undo 栈并压入 1 条原子 Undo 记录（可无损撤销回应用前文本与选区）；当 `record_undo=false` 时清空 Undo/Redo 栈；所有路径与非组合态立即应用语义严格一致。
  2. **不变量 2（组合态 `display_text()` 全量簇边界零劈裂，闭合 `DEF-06`）**：
     - **输入范围**：多行模式下任意 `committed_text` 与 `marked_text` 组合，特别包括前置 `\r` + 组合 `\n`、组合 `\r` + 后置 `\n`、代理对与 `\r\n` 紧邻接缝的各类输入。
     - **判定标准**：对任意活跃组合状态，`selection().anchor`、`selection().focus`、`caret_offset()`、`selected_range().{start,end}`、`marked_range().{start,end}` 在 `display_text()` 上均满足 `is_cluster_boundary(display_text, offset) == true`，且 `cancel_composition()` 仍无损恢复原 `committed_text` 与 `original_selection`。
  3. **不变量 3（`replacement_range` 单一簇边界规范化入口，闭合 `DEF-07`，结构性修改）**：
     - **输入范围**：活跃组合期内（含 Emoji 代理对与 `\r\n`）向 `set_marked_text`（非空串与空串）及 `insert_text` 传入越界或落在簇内部的 `replacement_range`。
     - **判定标准**：全部 `replacement_range` 经单一权威函数在 `display_text()` 上完成越界钳制与簇边界对齐后再判定是否等价 `marked_range()`；对齐后等价于 `marked_range()` 时，`set_marked_text`（非空）原地更新组合不修改 `committed_text` 且不入 Undo、`set_marked_text`（空）按既定规则取消或单次提交删除、`insert_text` 单次原子提交（仅增 `edit_version` 1 次、仅入 1 条 Undo 且撤销直接恢复组合前 `committed_text`）。
  4. **不变量 4（组合态复合操作与高版本 `pending_external_sync` 时序原子性，闭合 `DEF-08`，结构性修改）**：
     - **输入范围**：活跃组合期内挂起高版本权威 `apply_external_text(auth_text, v + k)` 后，执行 `cut()`、`insert_text(..., replacement_range=Some(rr))`、`set_marked_text("", ..., replacement_range=Some(rr))` 或 `set_marked_text(non_empty, ..., replacement_range=Some(rr))`。
     - **判定标准**：绝不将基于旧 `display_text()` 的偏移或范围施用于新落地的权威文本——`cut()` 不得切出或删除无关权威文本中的字符，`insert_text`/`set_marked_text` 的旧 `replacement_range` 不得篡改已落地的权威外部文本；操作结束后仍严格满足 `!has_marked_text() ==> !has_pending_external_sync`，且普通无高版本暂存时的 `cut()` 与外部 `replacement_range` 语义保持完好。
  5. **不变量 5（先红后绿回归、包隔离与全仓门禁，C-2 / C-3）**：
     - 在 `docs/focus-and-text-editor/evidence/cycle-4/` 留存 `DEF-05..DEF-08` 回归单测在修复前代码上稳定失败、修复后三后端（`native`、`js`、`wasm-gc`）0 警告 0 失败通过的先红后绿证据；
     - `git diff --name-only origin/main...HEAD` 越界文件数为 `0`，`src/{focus,editor}/moon.pkg` 禁止导入数为 `0`，运行 `bash scripts/update-mbti.sh` 同步 `.mbti`，全仓 `bash scripts/ci.sh` 全 7 步零警告通过且 `M-01`（`./src/focus` 三后端 16/16）零退化。
- **完成条件**：
  - 在 `src/editor/` 完成 `DEF-05..DEF-08` 修复（含 `DEF-07` 与 `DEF-08` 结构性收束）及对应先红后绿回归单测；
  - 运行 `bash scripts/update-mbti.sh` 同步 `src/editor/pkg.generated.mbti`（如有接口变化）；
  - 在 `docs/focus-and-text-editor/evidence/cycle-4/` 留存修复前红测日志、修复后 `C-2` 三后端日志、边界/依赖日志与 `bash scripts/ci.sh` 全绿日志；
  - 提交检查点并在本文件末尾更新「工作者提案」（`M-02` 继续保持 `开放`，等待 `M-02.2` 完成后再标 `待审`）。
- **下一圈可二元判定的预期（供 `cycle 4` 验收者逐条核对）**：
  1. `DEF-05..DEF-08` 全部闭合且 `docs/focus-and-text-editor/evidence/cycle-4/` 留存修复前目标断言失败、修复后通过的先红后绿证据；`./src/editor` 在 `native`、`js`、`wasm-gc` 三后端 `--deny-warn` 类型检查与全部单元测试 0 警告、0 失败通过。
  2. `git diff --name-only origin/main...HEAD` 越界文件数为 `0`，`src/{focus,editor}/moon.pkg` 禁止导入数为 `0`，全仓 `bash scripts/ci.sh` 退出码 `0`（含 `.mbti` 零漂移与 `.deps/*` 零污染，`M-01` 零退化）。
  3. 进度量 `未达成的编号要求项(down)` 由 `4` 降至 `3`（R5 完全达成，接受推进至 `M-02.2`）。
- **预计投入**：续用同一步工作者 `6–10m`，`cycle 4` 独立验收者 `4–5m`。

## 门禁

- **当前应红**：
  - 针对 `DEF-05..DEF-08` 的 9 条回归用例在修复前代码 `c5432ca` 上全部失败（`exit=2`，详见 `docs/focus-and-text-editor/evidence/cycle-3/verify_cycle3_adversarial.log`）。
- **完成应绿**：
  - `moon check --deny-warn --target native ./src/editor && moon check --deny-warn --target js ./src/editor && moon check --deny-warn --target wasm-gc ./src/editor`
  - `moon test --target native ./src/editor && moon test --target js ./src/editor && moon test --target wasm-gc ./src/editor`
  - `git diff --name-only origin/main...HEAD | grep -vE '^(src/focus/|src/editor/|docs/focus-and-text-editor/|$)'`（空输出，0 条越界）
  - `grep -E '"fluxionlab/prism/(app|[^"]*_native|ffi)|"fluxionlab/headless' src/focus/moon.pkg src/editor/moon.pkg`（空输出，0 条禁止导入）
  - `bash scripts/ci.sh`
- **不得退化**：
  - 已完成里程碑 `M-01`（`./src/focus` 三后端 `--deny-warn` 与 16/16 单测）及全仓基线 `bash scripts/ci.sh` 全 7 步（含 `C11_ROUNDTRIP_PASS tests=15`、`MACOS_HOST_PASS tests=16`、`WINDOWS_STATIC_OK`、`.deps/{delta,layout,locus}` 零污染）。

## 工作者提案

- **本步完成内容（第 1 次续用，闭合 `DEF-05..DEF-08`，代码检查点提交：`35d2e07`）**：
  1. **`DEF-05`（`跨边界丢字段`）**：在 `PendingExternalSync` 中新增 `record_undo : Bool` 并收束立即应用路径与组合态延迟重验路径至单一权威函数 `TextEditorState::apply_external_payload`，确保 `apply_external_text(..., record_undo=true|false)` 在 `cancel_composition`、`commit_composition`/`unmark_text`/`on_blur`、`undo`/`redo` 等全部出口以及同版本覆盖下与立即路径语义严格一致（`record_undo=true` 保留既有 Undo 栈并压入 1 条原子记录，`record_undo=false` 清空 Undo/Redo 栈）。
  2. **`DEF-06`（`状态模型缺维度`）**：在 `CompositionState` 内新增私有 `display_marked_range` 与 `display_selected_range` 字段，全部组合态构造统一经由单一入口 `make_composition_state` + `normalize_range_for(display, ...)` 在拼接后的 `display_text()` 上完成 UTF-16 簇边界对齐（覆盖前置 `\r` + 组合 `\n`、组合 `\r` + 后置 `\n` 及两端含代理对的情形），保证 `marked_range()`、`selected_range()`、`selection()`、`caret_offset()` 及 `CompositionState` 全部方法 100% 满足 `is_cluster_boundary(display_text, offset) == true`，同时保持 `replace_start`/`original_replaced_text` 原始提交边界不变，确保后续更新不误删 committed `\r`/`\n` 且 `cancel_composition()` 100% 无损还原。
  3. **`DEF-07`（结构性修改，`多副本漂移`）**：引入单一权威判定入口 `TextEditorState::is_replacement_matching_marked`（复用 `normalize_range_for(self.display_text(), rr) == comp.marked_range()`），收束 `insert_text`、`set_marked_text`（空串分支）与 `set_marked_text`（非空串分支）全部 3 处 `replacement_range` 等价比较，彻底消除未对齐 Emoji/`\r\n` 偏移导致的提前提交、双条 Undo 与取消失真；静态审计 `src/editor/state.mbt` 确认已无任何裸 `rr == comp.marked_range()` 比较。
  4. **`DEF-08`（结构性修改，`异步竞态`）**：引入 `commit_composition_internal`（返回 `(committed, superseded_by_external)`）与单一权威入口 `TextEditorState::finalize_composition_for_edit()`，覆盖全部组合态下基于旧 `display_text()` 坐标或范围的复合编辑入口（`cut`、`insert_text` 外部 `replacement_range`、`set_marked_text` 空/非空外部 `replacement_range`、`delete_backward`/`delete_forward`/`delete_word_backward`/`delete_word_forward`、`insert_newline`、`set_caret`/`set_selection`）；当高版本权威 `pending_external_sync` 在组合退出边界落地取代缓冲时，立即中止旧坐标后半段并严格维持 `!has_marked_text() ==> !has_pending_external_sync`，而普通陈旧响应式回写（`expected_version == base_v < new_edit_version`）仍按原语义被丢弃不阻塞正常 `cut()` 与外部 `replacement_range`。
  5. 固化 4 组覆盖 `DEF-05..DEF-08` 及同类路径的回归单测入 `src/editor/editor_test.mbt`（总计 14 组单测），运行 `bash scripts/update-mbti.sh` 同步 `src/editor/pkg.generated.mbti`（`CompositionState` 新增 `// private fields` 标记，公开方法签名零破坏）。
- **先红后绿与同类普查证据**：
  - **修复前红测**（`docs/focus-and-text-editor/evidence/cycle-4/red_before_fix.log`）：在修复前代码上运行新增的 `DEF-05..DEF-08` 回归单测，4/4 稳定在目标断言失败（`Total tests: 14, passed: 10, failed: 4`，`red_before_fix_exit=2`）。
  - **同类普查范围与排除依据**：逐行普查 `src/editor/state.mbt` 全部 `pending_external_sync` 读写点（`apply_external_text`、`reconcile_pending_sync_after_composition`、`discard_stale_pending_sync`、`set_text`）、全部 `marked_range` 比较点（仅余 `is_replacement_matching_marked` 1 处）及全部 `unmark_text` 调用点（排除只读/坐标无关的 `select_all`、纯移动 `move_*` 及 `on_blur(CommitComposition)`，其余全部 mutating/range 复合入口均收束至 `finalize_composition_for_edit()`）。
  - **修复后全绿**（`docs/focus-and-text-editor/evidence/cycle-4/c2_editor_tests_green.log`）：`./src/editor` 三后端（`native`/`js`/`wasm-gc`）`--deny-warn` 0 警告、14/14 全绿，`./src/focus` 三后端 16/16 零退化。
  - **隔离边界与全仓门禁**：`c3_boundary_and_deps.log` 确认 `OUT_OF_BOUNDS=[]`、`FORBIDDEN=[]`；`ci_full.log` 确认 `bash scripts/ci.sh` 全 7 步零警告通过（`native 66/66`、`js 63/63`、`wasm-gc 63/63`、`C11 15/15`、`macOS 16/16`、`WINDOWS_STATIC_OK`、`.deps/*` 零污染）。
- **实际投入**：本轮续用活动墙钟约 `9m`（位于预计 `6–10m` 区间内）。
- **对照预期的完成情况**：
  1. 预期 1：`DEF-05..DEF-08` 全部闭合，先红后绿证据齐备，`./src/editor` 三后端 `--deny-warn` 0 警告、14/14 全绿。
  2. 预期 2：越界文件 `0`、禁止导入 `0`、全仓 `bash scripts/ci.sh` 退出码 `0`（`.mbti` 零漂移、`.deps/*` 零污染、`M-01` 零退化）。
  3. 预期 3：进度量 `未达成的编号要求项(down)` 本步自测值 **`3`**（R5 达成，`M-02` 按约定继续保持 `开放`）。
- **下一步提案及理由**：验收者复验 `M-02.1` 闭合 `DEF-05..DEF-08` 后，推进至 `M-02.2`（实现 `@layout` + `@locus` + `@delta` 保留场景图视图控制器 `TextEditorView`、4K 光标闪烁微脏区 `< 1000 px²` 且 `text_measure_calls == 0`、鼠标跨界指针捕获拖拽与卸载自愈、嵌套滚动候选窗 `local_to_world_rect`、`RxList` 重排与 IME 复合集成回归并退休风险 `R-02`、全层 `is_clean()`/`is_strictly_clean()` 清零，完成后标 `M-02` 为 `待审`）。
- **复评或换量提案**：无。
- **向主 agent 提过的问题及回答**：无。
