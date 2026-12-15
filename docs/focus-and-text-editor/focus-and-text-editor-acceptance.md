# 验收记录：focus-and-text-editor（Q-03）

## 未闭合缺陷

当前未闭合阻塞缺陷：**`0` 项**（`M-02` 保持 `开放`，`M-02.1` 已在 `cycle 4` 验收通过并推进至 `M-02.2`）。

### 当前里程碑（`M-02`）已闭合缺陷卡片汇总（均已于提交 `35d2e07` 闭合并在 `cycle 4` 独立复验通过）

- **`DEF-05`（已闭合 @ `35d2e07`，原阻塞）**：`apply_external_text(..., record_undo=true)` 经组合态延迟路径重验时丢失 `record_undo` 并清空 Undo 栈（`跨边界丢字段` · `src/editor/`，基线不可复现，逃逸类别 `B 用例不足`）。闭合证据：统一经 `apply_external_payload` 传递 `record_undo`，`DEF-05` 回归测试与独立对抗 `ADV4-1`（`on_blur`、`redo`、乱序版本、`NoChange`）三后端全绿。
- **`DEF-06`（已闭合 @ `35d2e07`，原阻塞）**：`set_marked_text` / `update_composition` 在 `\r` 与 `\n` 接缝处产出劈裂 `\r\n` 簇的 `marked_range` / `selected_range` / `caret_offset`（`状态模型缺维度` · `src/editor/`，基线不可复现，逃逸类别 `B 用例不足`）。闭合证据：`CompositionState` 经单一入口 `make_composition_state` 在 `display_text()` 上对齐并保留原始提交边界，`DEF-06` 回归测试与独立对抗 `ADV4-2` 三后端全绿。
- **`DEF-07`（已闭合 @ `35d2e07`，原阻塞，已完成结构性修改）**：`set_marked_text` 与 `insert_text` 将未对齐 `replacement_range` 直接与 `comp.marked_range()` 裸比较导致提前提交、双条 Undo 与取消失真（`多副本漂移` · `src/editor/`，基线不可复现，逃逸类别 `B 用例不足`）。闭合证据：3 处比较收束至单一 `is_replacement_matching_marked`，静态审计全文件仅 1 处比较点，负向变异稳定失败（`mut_def07_exit=2`），`DEF-07` 回归测试与 `ADV4-3` 三后端全绿。
- **`DEF-08`（已闭合 @ `35d2e07`，原阻塞，已完成结构性修改）**：活跃组合期存在高版本 `pending_external_sync` 时，`cut`/`insert_text`/`set_marked_text` 等复合操作在 `unmark_text()` 触发缓冲替换后继续将旧坐标施用于新权威文本（`异步竞态` · `src/editor/`，基线不可复现，逃逸类别 `B 用例不足`）。闭合证据：全部组合态变更/范围复合入口收束至 `finalize_composition_for_edit()`，负向变异稳定失败（`mut_def08_exit=2`），`DEF-08` 回归测试与 `ADV4-4` 覆盖全部剩余入口三后端全绿。

## 根因与范围

- **本圈（`cycle 4`）干净克隆独立复验摘要**（证据：`docs/focus-and-text-editor/evidence/cycle-4/verify_cycle4_independent.log`）：
  - 在最后提交 `d2678bc`（代码 `35d2e07`）的干净克隆 `_build/verify-cycle-4` 上复跑 `C-2`（`./src/editor` 三后端 `--deny-warn` 0 警告、14/14 全绿）、`M-01` 非退化（`./src/focus` 三后端 `--deny-warn` 0 警告、16/16 全绿）、`C-3` 本地边界与依赖检查（`OUT_OF_BOUNDS=[]`、`FORBIDDEN=[]`）以及全仓 `bash scripts/ci.sh` 全 7 步零警告通过（`native 66/66`、`js 63/63`、`wasm-gc 63/63`、`C11_ROUNDTRIP_PASS tests=15`、`MACOS_HOST_PASS tests=16`、`WINDOWS_STATIC_OK`、`.deps/*` 零污染）。
  - 独立深化对抗审查新增 4 组测试（`ADV4-1..ADV4-4`，覆盖 `on_blur`/`redo`/乱序版本/`NoChange`、`CR/LF` 接缝全子选区与回传 `marked_range`、`😀\r\n🚀` 多簇未对齐范围及非空原选区原子删除、`delete_forward`/`delete_word_*`/`insert_newline`/`set_caret`/`set_selection`/`paste` 与高版本同文本 `cut()`），在三后端 `18/18` 全绿。
  - 独立复核先红后绿（`c5432ca` 实现 + `35d2e07` 测试：`10/14`，`DEF-05..DEF-08` 4/4 在目标断言失败，`neg_pre_fix_exit=2`）及两项结构性负向变异（破坏 `DEF-07` 单一规范化器与破坏 `DEF-08` 原子收口入口均精准报错 `exit=2`）。
  - 复发核查：`DEF-05..DEF-08` 均已闭合且无新发现阻塞缺陷；所有临时克隆 `_build/verify-cycle-4*` 均已清理完毕。

## 下一步要达成的结果

- **目标里程碑与步**：`M-02` / `M-02.2`（新起工作者执行；全部完成且自查与全量 `M-02` 门禁通过后将 `M-02` 标为 `待审`）。
- **必须成立的不变量、输入范围与判定标准**：
  1. **不变量 1（`@layout` + `@locus` + `@delta` 保留场景图编辑视图控制器与像素对齐，R6 / D-08）**：
     - **输入范围**：单行与多行、无 padding 与带非零 padding 编辑框容器，结合 `@layout.LayoutEngine`（配合 `VirtualTextMeasurer` / `&@layout.TextLayoutQuery`）、`@locus.SceneGraph`、`@locus.PointerRouter` 与 `@delta.OwnerScope`（含父作用域处于 `DISPOSING` 时的拒绝构造/绑定路径）。
     - **判定标准**：布局容器、文本布局节点、场景图根/选区层/文本节点/组合下划线层/独立 `2px` 宽光标节点同步一致；带非零 padding 或内部偏移时，`scene_caret`、选区高亮矩形与组合下划线在 `scene_root` 坐标系中与 `scene_text` 几何精确对齐；不强持有 `@delta.OwnerScope`（遵循无环 `try_create_child_scope` + `ScopeId` 清理）。
  2. **不变量 2（4K 光标闪烁单微脏区与零文本重测量，R6 / D-08）**：
     - **输入范围**：`3840x2160`（4K）视口下已稳定排版并完成首帧 `flush_frame()` 的编辑视图，连续执行光标显示/隐藏闪烁切换（`set_caret_visible` / `toggle_caret_blink`）以及失焦隐藏光标。
     - **判定标准**：每次光标闪烁仅输出 **`1` 个** 微小脏矩形（面积 `< 1000 px²`，不触发全框或文本重绘），且布局求解补丁数为 `0`、文本测量调用增量 `text_measure_calls == 0`。
  3. **不变量 3（鼠标点击、`Shift+Click` 与跨界负坐标指针捕获拖拽及卸载自愈，R6 / D-08）**：
     - **输入范围**：指针按下编辑框内任意位置（含 Emoji 代理对、`\r\n` 与多行位置）、`Shift+Click` 扩展选区、按下后拖拽跨出编辑框右/下边界及负坐标区域（`< 0`）、松开（`Up`）、系统取消（`Cancel`），以及捕获进行中途主动销毁编辑器作用域（`OwnerScope::dispose()`）。
     - **判定标准**：点击与拖拽经 `world_to_local_point` + `hit_test_point` 精准对齐 UTF-16 簇边界并实时更新选区高亮节点与光标节点；按下获取 `set_pointer_capture`、跨出边界/负坐标持续划选；`Up`/`Cancel` 及捕获中途 `dispose()` 均可靠释放指针捕获，绝不残留悬空捕获或监听器。
  4. **不变量 4（IME 组合下划线/子选区渲染、嵌套滚动候选窗世界坐标与风险 `R-02` 退休，R7 / D-07 / D-08 / R-02）**：
     - **输入范围**：中文拼音组合态（含组合区间与内部子选区）处于外层嵌套滚动容器（动态修改 `set_scroll_offset` 与仿射变换）内，同时交错发生外层 `@delta.RxList` 同业务 key `Reorder`（联动 `src/focus/` 保焦）与外部迟到响应式文本回写；分别覆盖提前 `scene.flush_frame()` 与修改滚动偏移后未提前 `flush_frame()` 两种时序对照。
     - **判定标准**：组合期间场景图正确渲染组合下划线与子选区高亮，不吞词不断词、焦点与组合态零丢失、外部陈旧回写被版本锁拦截不覆盖拼音串；提交/取消后组合下划线清除且暂存外部同步按规则重验；`ime_candidate_world_rect`（及 `ime_marked_world_rects`）经 `caret_rect` + `local_to_world_rect` 随嵌套滚动 `W_children` 与变换精确平移，并明确覆盖/验证未提前 `flush_frame()` 时序分支以退休风险 `R-02`。
  5. **不变量 5（全层严格生命周期清零，R6 / D-08）**：
     - **输入范围**：正常退出、活跃 IME 组合态中途销毁、活跃指针捕获拖拽中途销毁、以及父 `OwnerScope` 处于 `DISPOSING` 期间尝试创建编辑视图。
     - **判定标准**：调用 `dispose()` 或外层 `OwnerScope::dispose()` 并排空退役文本后，编辑器自身诊断、`@delta.Runtime::diagnostics().is_clean()`、`@layout.LayoutEngine::is_clean()`、`VirtualTextMeasurer::assert_clean()`、`@locus.SceneGraph::is_strictly_clean()` 与 `@locus.PointerRouter::is_strictly_clean()` 全部为真。
  6. **不变量 6（负向资格化、并行强隔离边界与三后端全仓门禁，C-2 / C-3）**：
     - 在 `docs/focus-and-text-editor/evidence/cycle-5/` 留存至少 1 处针对 `M-02.2` 核心不变量（如光标闪烁零重测量或嵌套滚动世界坐标/指针捕获清理）的负向资格化证据（定向破坏稳定失败，还原通过）；
     - `git diff --name-only origin/main...HEAD` 越界文件数为 `0`，`src/{focus,editor}/moon.pkg` 禁止导入数为 `0`，使用 `bash scripts/update-mbti.sh` 同步 `.mbti`，`./src/editor` 三后端 `--deny-warn` 与全量单测 0 警告 0 失败，`bash scripts/ci.sh` 全 7 步零警告通过且 `M-01` 零退化。
- **完成条件**：
  - 在 `src/editor/` 完成保留场景图视图控制器 `TextEditorView` 及与 `src/focus/` + `RxList` 的复合集成回归单测，退休风险 `R-02`；
  - 运行 `bash scripts/update-mbti.sh` 同步 `src/editor/pkg.generated.mbti`；
  - 执行当前里程碑 `M-02` 全部验收命令（`C-2` 三后端 + `C-3` 边界/依赖 + 全仓 `bash scripts/ci.sh`）并留存日志与负向资格化日志于 `docs/focus-and-text-editor/evidence/cycle-5/`；
  - 自查全部通过后在设计文档将里程碑 `M-02` 标为 `待审`，提交检查点并在本文件末尾更新「工作者提案」。
- **下一圈可二元判定的预期（供 `cycle 5` 验收者逐条核对）**：
  1. `./src/editor` 在 `native`、`js`、`wasm-gc` 三后端 `--deny-warn` 类型检查与全部单测 0 警告、0 失败通过，完整覆盖 R5–R7（含 4K 闪烁单微脏区 `< 1000 px²` 且 `text_measure_calls == 0`、跨界负坐标指针捕获拖拽与卸载自愈、组合下划线与嵌套滚动候选窗世界坐标、中文 IME 交错 `RxList` 同 key `Reorder` 与外部迟到信号回写、全层 `is_clean()`/`is_strictly_clean()`），且 `evidence/cycle-5/` 留存有效负向资格化证据。
  2. `git diff --name-only origin/main...HEAD` 越界文件数为 `0`，`src/{focus,editor}/moon.pkg` 禁止导入数为 `0`，全仓 `bash scripts/ci.sh` 退出码 `0`（含 `.mbti` 零漂移、`.deps/*` 零污染及 `M-01` 零退化）。
  3. 进度量 `未达成的编号要求项(down)` 由 `3` 降至 `1`（R6 与 R7 全部达成），风险 `R-02` 退休（`risks: 2/3`），里程碑 `M-02` 验收通过转为 `已完成`（`milestones: 2/3`）。
- **预计投入**：新起工作者 `M-02.2` 活动墙钟 `12–18m`，`cycle 5` 独立验收者 `4–6m`。

## 门禁

- **当前应红**：
  - `src/editor/` 尚无保留场景图编辑视图控制器 `TextEditorView`、4K 光标闪烁单微脏区测试、跨界指针捕获拖拽测试、嵌套滚动候选窗世界坐标及 `RxList` 重排 + IME 集成回归测试（`R6`、视图层 `R7` 与风险 `R-02` 尚未落地）。
- **完成应绿**：
  - `moon check --deny-warn --target native ./src/editor && moon check --deny-warn --target js ./src/editor && moon check --deny-warn --target wasm-gc ./src/editor`
  - `moon test --target native ./src/editor && moon test --target js ./src/editor && moon test --target wasm-gc ./src/editor`
  - `git diff --name-only origin/main...HEAD | grep -vE '^(src/focus/|src/editor/|docs/focus-and-text-editor/|$)'`（空输出，0 条越界）
  - `grep -E '"fluxionlab/prism/(app|[^"]*_native|ffi)|"fluxionlab/headless' src/focus/moon.pkg src/editor/moon.pkg`（空输出，0 条禁止导入）
  - `bash scripts/ci.sh`
- **不得退化**：
  - 已完成里程碑 `M-01`（`./src/focus` 三后端 `--deny-warn` 与 16/16 单测）、已通过 `M-02.1`（`./src/editor` 现有 14/14 单测含 `DEF-05..DEF-08` 回归）及全仓基线 `bash scripts/ci.sh` 全 7 步（含 `C11_ROUNDTRIP_PASS tests=15`、`MACOS_HOST_PASS tests=16`、`WINDOWS_STATIC_OK`、`.deps/{delta,layout,locus}` 零污染）。

## 工作者提案

- **本步完成内容**（代码检查点提交：`c6e413c`）：
  1. 更新 `src/editor/moon.pkg`（仅依赖 `fluxionlab/delta`、`fluxionlab/layout`、`fluxionlab/locus`、`fluxionlab/prism/focus`，零禁止导入）。
  2. 新增 `src/editor/view.mbt`：
     - 实现 `EditorViewStyle`（全部 `Double` 尺寸均经正有限值消毒，杜绝 `NaN`）、`EditorViewDiagnostics`（含 `is_clean()`）、`apply_layout_patches` / `apply_layout_wire` 与保留模式自绘编辑视图控制器 `TextEditorView`。
     - **分层拓扑与像素对齐（不变量 1）**：`layout_box -> layout_text` 映射到 `scene_root -> [scene_selection_layer, scene_text, scene_ime_underline_layer, scene_caret]`；全部覆盖层与文本节点设 `PointerEvents::None` 保障命中直达 `scene_root`；`sync_visuals` 按 `scene_text` 在 `scene_root` 内的原点偏移对齐 `scene_caret`、选区高亮池与 IME 下划线/子选区加粗下划线池，完美支持非零不对称 padding。无环所有权模型仅持 `@delta.ScopeId?`，拒绝 `DISPOSING`/已销毁作用域并保证零状态分配。
     - **4K 光标闪烁单微脏区与零重测量（不变量 2）**：`set_caret_visible` / `toggle_caret_blink` 与无组合态下的 `set_focused` 仅调用 `scene.set_visible(self.scene_caret, ...)`，零布局标脏、零 `layout.set_text`，4K（`3840x2160`）视口下每次闪烁仅输出 `1` 个微脏矩形（宽度 `2.0px`，面积 `< 1000 px²`）且 `text_measure_calls == 0`；失焦期间闪烁定时不会复活光标。
     - **鼠标点击、跨界负坐标指针捕获拖拽与卸载自愈（不变量 3）**：通过 `PointerRouter::on(scene_root, Down/Move/Up/Cancel)` 与 `world_to_local_point(scene_text, ...)` + `hit_test_point` 精准对齐 Emoji 代理对与 `\r\n` 簇边界；支持 `Shift+Click`、`set_pointer_capture` 跨界/负坐标划选、多指针捕获交接、模态 `FocusTrap` 拒焦拦截、右键不扰动选区，以及 `Up`/`Cancel`/`set_focused(false)`/拖拽中途 `dispose()` 可靠释放指针捕获与监听器。
     - **IME 下划线、嵌套滚动候选窗世界坐标与 `R-02` 复合验证（不变量 4）**：通过 `LayoutEngine::caret_rect` / `selection_rects` + `SceneGraph::local_to_world_rect` 提供 `ime_candidate_world_rect` 与 `ime_marked_world_rects`；经源码核验与实测证实 `SceneGraph::world_self_transform` 在未提前 `flush_frame()` 时自动实时沿祖先链计算 `W_children` 与仿射 `Transform2D`，修改嵌套滚动与变换后 **未 flush 与 flush 后坐标逐位一致**，满足 `R-02` 退休证据。
     - **全层严格清零与编辑视图封装（不变量 5）**：补齐视图同步编辑/导航/IME/外部同步封装（含脏布局期 `move_up`/`move_down` 自动回退逻辑行防止读取过期塑形帧），在 `OwnerScope::dispose()` 或手动 `dispose()` 后全层诊断归零。
  3. 新增 `src/editor/view_test.mbt`（8 组综合回归测试，包内累计 `22/22`），完整覆盖不变量 1–6、`R-02` 复合场景（中文 IME 组合态 + `RxList` 同 key `Reorder` + 迟到陈旧/并发外部回写 + 嵌套滚动前后时序对照 + 提交/取消双分支）与边缘场景；运行 `bash scripts/update-mbti.sh` 同步 `src/editor/pkg.generated.mbti`。
- **实际投入**：约 `13` 分钟（在预计 `12–18m` 区间内）。
- **对照预期的完成情况**：
  1. **预期 1（`C-2` 三后端与负向资格化）**：自查全部通过 — `./src/editor` 在 `native`/`js`/`wasm-gc` 三后端 `--deny-warn` 0 警告、`22/22` 全绿（`evidence/cycle-5/c2_editor_tests.log`）；2 组针对 4K 闪烁零重测量与拖拽中途 `dispose()` 释放捕获的定向负向变异均在目标断言精准失败（`NEG1_EXIT=2`、`NEG2_EXIT=2`），还原后 `22/22` 通过（`evidence/cycle-5/negative_qualification.log`）。
  2. **预期 2（`C-3` 隔离边界与全仓 CI）**：自查全部通过 — `OUT_OF_BOUNDS=[]`、`FORBIDDEN=[]`（`evidence/cycle-5/c3_boundary_and_deps.log`）；全仓 `bash scripts/ci.sh` 全 7 步零警告通过（`native 74/74`、`js 71/71`、`wasm-gc 71/71`、`C11_ROUNDTRIP_PASS tests=15`、`MACOS_HOST_PASS tests=16`、`WINDOWS_STATIC_OK`、`.deps/*` 零污染；`evidence/cycle-5/ci_full.log`）；`M-01`（`./src/focus` `16/16`）与 `M-02.1`（`14/14`）零退化。
  3. **预期 3（进度量与里程碑状态）**：已在设计文档将里程碑 `M-02` 标为 `待审`，交由 `cycle 5` 独立验收者复验并决定是否退休 `R-02`、将 `M-02` 转为 `已完成` 及推进进度量至 `1`。
- **进度量本步自测值及来源**：`1`（R1–R7 全部具备本地三后端可执行通过证据，仅剩 `M-03` 的 R8 远端三平台 PR+CI 合入 `origin/main`；来源：`evidence/cycle-5/{c2_editor_tests,negative_qualification,c3_boundary_and_deps,ci_full}.log`；正式值由 `cycle 5` 验收者独立判定）。
- **下一步提案及理由**：建议 `cycle 5` 独立验收者验收 `M-02` 通过后，推进至 `M-03` / `M-03.1`（合并最新 `origin/main`、复跑 `bash scripts/ci.sh`、推送分支建 PR、按 `D-09` 轮询 `ubuntu-latest`/`macos-latest`/`windows-latest` 三平台矩阵全绿后合入 `origin/main`）。
- **复评或换量提案**：无（进度量与 `C=5` 估算匹配，未发现决定被证伪）。
- **向主 agent 提过的问题及得到的回答**：
  - **问题**：提交前误执行不带路径参数的裸 `moon fmt`，顺符号链接对只读上游 `.deps/layout`（19 文件）与 `.deps/locus`（23 文件）造成纯空白格式化污染，请示处理方式。
  - **回答**：主 agent 核实后立即在宿主侧执行 `git -C .deps/layout checkout -- . && git -C .deps/locus checkout -- .` 无损复原两处上游至基线 `HEAD`（`ALL_DEPS_CLEAN=1`），重申严禁不带路径裸跑 `moon fmt`/`moon info`，指示重跑 `bash scripts/ci.sh` 落盘证据并结束本步。
- **证据位置**：
  - 代码检查点提交：`c6e413c`
  - 证据目录：`docs/focus-and-text-editor/evidence/cycle-5/c2_editor_tests.log`、`negative_qualification.log`、`c3_boundary_and_deps.log`、`ci_full.log`
