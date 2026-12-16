```text
status: 已完成
design-round: 0/3
cycle: 5/5
current-milestone: M-04
milestones: 4/4
risks: 4/4
progress: 待完成核心交付项(down): 4, 3, 2, 1, 1, 0
reentries: 0
next-step: 已完成（M-01..M-04 全部已完成，PR #8 三平台 CI 全绿合入 origin/main 5f89c1c705a4835b259cc4f19269cceab74560d8 并在干净克隆上通过全部终验）
```

# 设计文档：同构接缝统一、浮层可见文本排版、编辑器交互增强与构建器人体工学

## 1. 背景与基线

- **任务起始 Git Revision**：`cb5528280d6f67d2bab0964661de90bf2ab0db0c`（分支 `seam-ergonomics-and-overlay-text`，隔离 worktree `/Users/draco/Work/fluxionlab/prism/seam-ergonomics-and-overlay-text`，基线工作树干净）。
- **工具链与只读上游提交**：
  - `moon 0.1.20261207 (454d7df 2026-12-07)`
  - `.deps/delta`：`fdbb1a3`（clean）；`.deps/layout`：`c36d709`（clean）；`.deps/locus`：`bb7d918`（clean）。
- **基线门禁实测**（证据：`docs/seam-ergonomics-and-overlay-text/evidence/d0/baseline-ci.log`）：
  - 全量 `bash scripts/ci.sh`：通过，耗时 **59s**，0 警告。
  - `DOCS_CHECK_PASS docs=4 links=44 scanned_files=126 root_pub=1 app_leaks=0`。
  - MoonBit 测试：`native 170/170`、`js 167/167`、`wasm-gc 167/167`（均含 `ENDURANCE_200_ISO_PASS` 200 轮压测）。
  - 原生测试：`C11_ROUNDTRIP_PASS tests=29`（含 250 轮 RSS 稳态）、`MACOS_HOST_PASS tests=33`（含 200 轮 CoreText/Metal/CG 稳态，`m02_2_workspace_deterministic_replay_parity` 实测 `scopes=752, layout=279, scene=313, shaped=72`，远低于 `<900 / <350 / <400 / <120` 门槛）、`WINDOWS_STATIC_OK`。
- **基线切片审计**（证据：`docs/seam-ergonomics-and-overlay-text/evidence/d0/baseline-slice-audit.txt`）：
  - 生产包直接调用 `scene.apply_layout_by_user_tag` 的重复实现：**4 处**（`src/app/session.mbt`、`src/editor/view.mbt`、`src/virtual/virtual_list.mbt`、`src/widgets/common.mbt`）。
  - 浮层与弹窗文本：`ContextMenu` 存在 `label=_` 丢弃标签、`ContextMenu`/`Tooltip`/工作台确认弹窗均无 `create_text_node` 可见文本渲染。
  - 编辑器：`TextEditorView` 未使用 `set_scroll_offset` 内部滚动、未处理 `click_count`、未覆盖 ZWJ（`U+200D`）及组合变音符扩展字素簇。
  - 构建器与 RC 清理：`BoxBuilder`/`TextBuilder`/`ButtonBuilder` 均无 `.mount()`；全仓 `src/` 22 个含闭包字段结构体中，`TextBuilder`（`content_fn`、`color_source`）与 `ButtonBuilder`（`label_fn`、`normal_color_fn`、`click_handler`）缺少 `OwnerScope::on_cleanup` 置空。

## 2. 目标与完成定义

| Task 条目 | 对应里程碑 | 确立方式 |
|---|---|---|
| 核心目标 1 / R-01（`src/seam/` 唯一桥接，消除 4 处重复） | M-01 | 契约 C-01：三后端 `moon check --deny-warn` + `moon test` + 重复桥接扫描归 0（仅 `src/seam/` 1 处） |
| 核心目标 2 / R-02（`ContextMenu` 真实 `@layout` 文本、快捷键、勾选、自适应宽与翻转） | M-02 | 契约 C-02：`src/widgets` 与 `src/app` 单测断言 `DisplayFrame::ops()` 含有效 `DrawTextRun` 与文本池还原、自适应宽、翻转、零泄漏 |
| 核心目标 2 / R-03（`Tooltip` 与工作台确认弹窗真实 `@layout` 可见文本） | M-02 | 契约 C-02：同上，且 200 轮长稳与既有工作台坐标/节点上限全绿 |
| 核心目标 2 / R-04（`TextEditorView` 内部滚动、双击选词、三击选行、扩展字素簇） | M-03 | 契约 C-02：`src/editor` 与 `src/app` 三后端单测断言超长输入视口内光标、裁剪不溢出、4K 闪烁零 relayout、双击/三击选区、ZWJ/组合变音符边界 |
| 核心目标 3 / R-05（`.mount() -> Unit` / `.handle()` 零 `ignore(...)` 终结） | M-04 | 契约 C-03：`--deny-warn` 下无 `ignore(...)` 复合界面单测编译通过且全部既有公开方法零破坏 |
| 核心目标 3 / R-06（`scripts/check-rc-cleanup.sh` 与白盒 RC 清理验证） | M-04 | 契约 C-03：`bash scripts/check-rc-cleanup.sh` 扫描全部含闭包结构体 0 违规（含正/负例资格化）+ 白盒清理单测通过 |
| 核心目标 3 / R-07（Q-01 零交集文件边界、三平台 PR+CI 合入 `main`） | M-01..M-04 | 契约 C-03：`git diff --name-only` 边界核验、`bash scripts/ci.sh`、`bash scripts/check-docs.sh`、PR 三平台 CI 全绿合入 `main` 及 `origin/main` 干净克隆终验 |

**完成定义**：全部核心目标契约（C-01、C-02、C-03）通过且残余为 `0`，全部风险（R-00..R-03）退休，全部里程碑（M-01..M-04）状态为 `已完成`，并经 PR 三平台 CI 全绿合入 `main` 后在 `origin/main` 干净克隆上复验通过。

## 3. 决定登记

- **D-01（`src/seam/` 单一桥接签名与向后兼容委托）**：
  - 结论：新建内部同构叶子包 `src/seam/`（`moon.pkg` 仅导入 `"fluxionlab/layout"` 与 `"fluxionlab/locus"`），导出三个单一权威函数：`layout_shaped_text_to_locus(@layout.ShapedTextId) -> @locus.ShapedTextId`、`hide_scene_node_and_clear_text(@locus.SceneGraph, @locus.SceneNodeId) -> Bool` 与 `apply_layout_patches(@layout.LayoutEngine, @locus.SceneGraph, Array[@layout.LayoutPatch], on_shaped_text_applied? : (Int32) -> Unit) -> Int32`。`src/widgets/common.mbt`、`src/virtual/virtual_list.mbt`、`src/editor/view.mbt` 保留既有公开函数名并改为单行委托 `@seam.apply_layout_patches`；`src/app/session.mbt` 传入 `on_shaped_text_applied` 回调维护 `self.scene_active_ids`。
  - 理由：完全消除 4 处粘贴漂移，不改动任何外部调用签名，且无需修改禁止触碰的 `src/moon.pkg`（`src/upstream_contract_test.mbt` 属根包测试文件，不越界修改）。
  - 证据：`docs/seam-ergonomics-and-overlay-text/evidence/d0/baseline-slice-audit.txt` 及 `scripts/ci.sh` 自动枚举 `find ./src -name "moon.pkg"`。
  - 被否替代方案：删除各包既有 `apply_layout_patches*` 公开函数（会破坏既有单测和下游包接口）；直接把 `src/upstream_contract_test.mbt` 迁到 `@seam`（违反 Q-01 严禁修改 `src/moon.pkg` 边界）。
  - 若错返工后果：需调整 M-02/M-03 中对 `@seam` 的调用方式，返工限于 1 步内。

- **D-02（浮层与确认弹窗通过 `OverlayLayer` 可选 `@layout` 容器使用 `Position::Absolute` 挂载真实文本）**：
  - 结论：`OverlayLayer::try_new` 以纯增量可选参数接入 `layout? : @layout.LayoutEngine`、`parent_layout? : @layout.LayoutNodeId` 与 `on_track_text_node? : (@layout.LayoutNodeId, @delta.OwnerScope) -> Unit`（在 `layer_scope.on_cleanup` 中置空防 RC 环）。当 `layout` 存在时创建 `Position::Absolute`（`inset=(0, Auto, Auto, 0)`，`size=(vp_w, vp_h)`，`user_tag=0UL`）的 `root_layout` 挂载到 `parent_layout`（或独立持有供 `OverlayLayer::sync_layout` 在无 `AppSession` 单测中求解）。`ContextMenu`、`Tooltip` 与 `workspace.mbt` 确认弹窗打开时，在其 `open_scope`/`mscope` 下于 `root_layout` 内创建 `Position::Absolute` 面板布局节点及其子项/文本布局节点（文本场景节点设 `PointerEvents::None`），经统一布局管线与 `@seam.apply_layout_patches` 同步至 `@locus` `TextRun`。
  - 理由：`.deps/layout/src/flex/absolute.mbt` 已完整实现 W3C `Position::Absolute` 求解，绝对定位浮层不干扰主窗口 flex 流；所有浮层节点绑定 `open_scope`/`mscope`，关闭即释放，静态基线节点计数与 200 轮压测保持在既有上限内；无 `layout` 的旧 `overlay_test.mbt` 调用 100% 兼容。
  - 证据：`.deps/layout/src/flex/absolute.mbt:1-160`、`src/widgets/overlay.mbt:462-520`、`src/app/workspace.mbt:1593-1966`。
  - 被否替代方案：强制修改 `OverlayLayer::try_new` 必填 `layout`（破坏 `overlay_test.mbt` 中所有既有构造调用）；绕过 `@layout` 手写假 `ShapedTextId`（违反架构不变量与 Q-01 真实 `@layout` 文本要求）。
  - 若错返工后果：影响 M-02 全部浮层与弹窗布局同步；因 M-02 在工作台与原生宿主测试中当场实测，不会蔓延至 M-03/M-04。

- **D-03（`ContextMenu` 项扩展与内容自适应宽度策略）**：
  - 结论：扩展 `ContextMenuItem::Action` 增加 `shortcut~ : String?` 与 `checked~ : Bool`（`ContextMenuItem::action` 提供默认值 `shortcut~ = None, checked~ = false` 保持调用兼容）；扩展 `ContextMenuConfig` 增加 `max_width`、`auto_width`、`text_style`、`shortcut_text_style`、`text_color`、`disabled_text_color`、`shortcut_color`、`check_color` 等带默认值的样式字段。开启 `auto_width`（默认 `true`）时，面板宽度取 `clamp(max(cfg.width, estimated_content_width), cfg.width, cfg.max_width)`（考虑标签文本、快捷键提示、勾选槽位、CJK 宽字符估算与左右内边距），并在放置阶段直接送入 `compute_overlay_placement_coords` 参与四边视口翻转与钳制。
  - 理由：既满足短标签菜单保持默认 `width=180.0` 以 100% 兼容既有精确坐标断言（含 `overlay_test.mbt`、`workspace_test.mbt`、`test_macos_host.m` 与 `test_windows_host.cpp`），又使长标签/带快捷键/勾选标记的菜单自动扩宽并正确沿四边翻转且不截断。
  - 证据：`src/widgets/context_menu.mbt:4-124`、`src/widgets/overlay_test.mbt:386-405`、`src/app/workspace_test.mbt:463-495`。
  - 被否替代方案：仅按固定 `cfg.width` 排版（不满足内容自适应宽度要求）；去掉默认最小宽度（会破坏既有 `width=180` 精确翻转坐标断言）。
  - 若错返工后果：局部调整宽度估算公式与 `ContextMenu` 单测，限于 M-02。

- **D-04（`TextEditorView` 内部滚动、多击选区与 UAX #29 扩展字素簇）**：
  - 结论：
    1. **内部滚动**：利用 `@locus.SceneGraph` 双矩阵分裂律（`W_self` / `W_children`），在 `scene_root` 上同步与其逻辑视口匹配的矩形裁剪盒 `ClipShape::rect(...)`（当宽高 `> 0` 时启用，保留 `background_color` 与 `PointerEvents::Auto`），并通过 `scene.set_scroll_offset(self.scene_root, Vec2::new(sx, sy))` 驱动内部滚动；单行模式下为 `layout_text` 强制 `TextWrap::NoWrap`（避免单行文本软换行），在 `sync_visuals()` 阶段计算光标相对内容区边界并仅在偏移实际变化时更新 `scroll_offset`；`set_caret_visible` / `toggle_caret_blink` 严禁触碰裁剪或滚动以保持 4K 闪烁微脏区与 0 relayout。
    2. **多击选区**：在 `src/editor/utf16.mbt` 新增 `word_range_at` 与 `line_range_at`，在 `TextEditorState` 新增 `select_word_at` 与 `select_line_at`；`TextEditorView::handle_pointer_down` 按 `ev.click_count()` 分发：`2` 选词、`>= 3` 选行，拖拽移动时保留词/行粒度锚点区间不坍塌。
    3. **扩展字素簇**：升级 `src/editor/utf16.mbt` 边界判定覆盖 CRLF、代理对、组合变音符与 Extend 类、变体选择符（`U+FE0E`/`U+FE0F`）、肤色修饰符（`U+1F3FB..U+1F3FF`）、ZWJ（`U+200D`）复合 Emoji 序列与区域指示符国旗对（`U+1F1E6..U+1F1FF`），保持与既有 `editor_test.mbt` 100% 兼容。
  - 理由：复用 `@locus` `W_children` 自动同步文本、选区、IME 下划线、光标、指针命中（`world_to_local_point`）与 IME 候选框世界坐标（`local_to_world_rect`），零重复坐标加减法。
  - 证据：`src/editor/view.mbt:373-436, 789-810, 1238-1334`、`src/editor/utf16.mbt:36-130`、`docs/desktop-architecture-overview.md` §2.2。
  - 被否替代方案：手动从 `scene_text`/`scene_caret`/`selection` 坐标中减去滚动量（违反双矩阵分裂律，易导致命中与 IME 候选框漂移）。
  - 若错返工后果：仅限 `src/editor/` 包内部调整（M-03）。

- **D-05（构建器 `.mount() -> Unit` / `.handle()` 与 Perceus RC 清理门禁）**：
  - 结论：在 `src/app/blueprint.mbt` 与 `src/app/facade.mbt` 中为 `BoxBuilder`、`TextBuilder`、`ButtonBuilder` 提供 `pub fn mount(self) -> Unit` 与 `pub fn handle(self) -> Self`（同时为 `MountedDropZone`、`MountedTextEditor` 提供 `.mount(self) -> Unit`），所有既有方法签名 100% 不变；将 `TextBuilder` 与 `ButtonBuilder` 的用户闭包槽位转为可清零槽位并在各自 `scope.on_cleanup` 中置空/还原为无捕获静态值；编写独立可执行脚本 `scripts/check-rc-cleanup.sh`（使用纯相对路径，不含机器私有路径，通过 `scripts/check-docs.sh`），基于源码结构化扫描 `src/` 下所有非测试 `.mbt` 文件中的 struct 定义及其函数类型字段（含 `Ref[... -> ...]` / `Map[..., ... -> ...]`），分类判定每个结构体（自有 `OwnerScope::on_cleanup` 显式清理 / 归属父容器并在销毁路径清空 / 无主注册项失败）并带「未知即失败」分支。
  - 理由：`.mount()` 与 MoonBit `..` 级联天然配合，在 `--deny-warn` 下彻底消除 `ignore(...)`；同时修复基线审计真实检出的 `TextBuilder` / `ButtonBuilder` RC 清理遗漏，并以可机检门禁守卫后续演进。
  - 证据：`docs/seam-ergonomics-and-overlay-text/evidence/d0/baseline-slice-audit.txt`、`src/app/blueprint.mbt:1143-1635`。
  - 被否替代方案：改让所有构建器 setter 返回 `Self`（会破坏 MoonBit `..` 级联要求方法返回 `Unit` 或造成现有调用方大规模破坏性改动）；仅靠人工清单列几个 struct 检查 RC（不是有效判定器，容易漏掉新增控件）。
  - 若错返工后果：仅限 M-04。

## 4. 风险清单

| 编号 | 不确定的量 / 风险 | 依赖决定 | 状态 | 消除方式与分支 |
|---|---|---|---|---|
| R-00 | `@layout` `Position::Absolute` 支持与 `scripts/ci.sh` 自动发现新同构包 `src/seam/` 是否无需改动 `src/moon.pkg` | D-01, D-02 | 已退休 | 立项期已核查 `.deps/layout/src/flex/absolute.mbt`（完整支持 W3C `Position::Absolute`）与 `scripts/ci.sh:20-30`、`scripts/update-mbti.sh:18-20`（自动扫描 `find ./src -name "moon.pkg"`），并完成基线 `ci.sh` 实测（59s 全绿）。 |
| R-01 | `src/seam/` 新增后 `scripts/check-docs.sh`、`scripts/ci.sh` 与 `src/spine_native` 归档构建是否保持 0 警告且不触发原生宿主回归 | D-01 | 已退休 | 第 1 圈验收于提交 `81507f339a827b6ecb852212f1c9996aead30562` 干净克隆独立复验 `update-mbti.sh` 零漂移、`check-docs.sh`（0 错）、三后端 `--deny-warn` & `moon test`（174/171/171）及全量 `ci.sh`（C11 29 + macOS 33 + `WINDOWS_STATIC_OK`）全绿（`evidence/cycle-1/verifier-clean-clone.log`）。 |
| R-02 | 在工作台（`APP_KIND_WORKSPACE`）接入 `OverlayLayer` 布局文本与确认弹窗文字后，是否影响 200 轮长稳压测或既有工作台节点数上限（`scopes < 900`, `layout < 350`, `scene < 400`, `shaped < 120`）及既有点击坐标 | D-02, D-03 | 已退休 | 第 2 圈验收于提交 `77d914b95f7dfb07fd1d94527744d3ceaf6e67d3` 干净克隆独立复验 `src/app` 全部测试（含 `overlay_text_test.mbt`、`workspace_test.mbt`、`endurance_stress_test.mbt`）与全量 `ci.sh`（55s 全绿）：`m02_2_workspace_deterministic_replay_parity` 实测 `scopes=753<900, layout=280<350, scene=313<400, shaped=72<120`，确认弹窗按钮与上下文菜单点击坐标全绿，200 轮同构/250 轮 C11/200 轮 macOS 均严格零泄漏（`evidence/cycle-2/verifier-clean-clone.log`）。 |
| R-03 | 单行编辑器强制 `TextWrap::NoWrap` 及 `scene_root` 启用矩形裁剪盒是否会破坏既有 `src/editor/view_test.mbt` 或 `workspace_test.mbt`（如 4K 闪烁面积或未设显式宽高的测试用例） | D-04 | 已退休 | 第 3 圈验收于提交 `89a83dd080f4364aabbb4ba8876fbd9824481d5a` 干净克隆独立复验：`scene_root` 未布局前不施加零面积裁剪，布局后启用逻辑视口裁剪盒并经 `W_children` `scroll_offset` 跟随光标；`set_caret_visible` / `toggle_caret_blink` 保持 4K 闪烁 0 relayout、0 text measure 与单微脏区（`area=28.0..35.0 < 1000 px²`）；三后端 184/181/181 + C11 29 + macOS 33 + `WINDOWS_STATIC_OK` 全绿（`evidence/cycle-3/verifier-clean-clone.log`）。 |

## 5. 验收契约

### 契约 C-01（核心目标 1：统一 `src/seam/` 同构接缝与消除重复桥接）

- **适用条件、应有结果与结束依据**：适用于 `src/` 下全部非测试生产包（`src/seam`、`src/app`、`src/editor`、`src/virtual`、`src/widgets` 等）；要求生产包中 `scene.apply_layout_by_user_tag` 仅在 `src/seam/` 中唯一实现（重复副本数 `= 0`），`src/seam/moon.pkg` 仅依赖 `fluxionlab/layout` 与 `fluxionlab/locus`，且三后端编译测试零警告通过。
- **人口权威来源**：`find ./src -name "*.mbt" ! -name "*_test.mbt" ! -name "*_wbtest.mbt"` 派生的全部生产源码文件全集与 `find ./src -name "moon.pkg"` 派生的包全集。
- **信任基**：MoonBit 1.0 编译器/测试器（`moon check --deny-warn`、`moon test`、`moon info`、`moon fmt --check`）与仓库既有门禁脚本（`scripts/ci.sh`、`scripts/check-docs.sh`）。
- **未知即失败**：任何非 `src/seam/` 的生产源码文件直接调用 `apply_layout_by_user_tag`，或 `src/seam/moon.pkg` 出现 `@layout`/`@locus` 以外依赖，或任何包编译警告/测试失败，均判失败。
- **残余容忍**：`0`（与 Task 价值判断一致）。
- **资格化方式**：正向对照为全部非测试文件仅 `src/seam/` 1 处调用且三后端全绿；负向对照为当前基线切片（存在 4 处重复，判定器立即报失败 `4 != 1`）。
- **基线真实切片运行**：
  - 证据：`docs/seam-ergonomics-and-overlay-text/evidence/d0/baseline-slice-audit.txt`、`docs/seam-ergonomics-and-overlay-text/evidence/d0/baseline-ci.log`。
  - 计数：通过 `0`（唯一性未达标）、失败 `4`（4 处重复实现：`src/app/session.mbt`、`src/editor/view.mbt`、`src/virtual/virtual_list.mbt`、`src/widgets/common.mbt`）、未知 `0`；全量 `ci.sh` 基线 170/167/167 + C11 29 + macOS 33 均通过。
  - 实测单位成本：切片扫描 `< 1s`；受影响包 `moon test --target native ./src/widgets ./src/editor ./src/virtual ./src/app` 约 `6s`；全量 `bash scripts/ci.sh` 实测 `59s`（实测样本：全部 10 包 + 126 文档源码文件）。

### 契约 C-02（核心目标 2：浮层/弹窗真实 `@layout` 可见文本与自绘编辑器交互增强）

- **适用条件、应有结果与结束依据**：适用于 `ContextMenu`、`Tooltip`、`workspace.mbt` 确认弹窗及 `TextEditorView` / `src/editor/utf16.mbt`；要求打开 `ContextMenu`（含标签、快捷键、勾选、分隔线、自适应宽与四边翻转）、`Tooltip` 与确认弹窗后 `DisplayFrame::ops()` 均产出对应 `DrawTextRun` 且 `shaped_text` 有效、关闭与销毁零泄漏；`TextEditorView` 满足单行横向/多行纵向内部滚动跟随光标且文本不溢出裁剪盒、4K 光标闪烁零 relayout 微脏区、`click_count == 2` 双击选词、`click_count == 3` 三击选行及 ZWJ 复合 Emoji/组合变音符等扩展字素簇边界不拆裂。
- **人口权威来源**：`src/widgets`、`src/editor`、`src/app` 全部黑盒/白盒测试套件（含既有 109 项与新增确定性测试）在 `native` / `js` / `wasm-gc` 三后端上的全量测试集合，以及 `bash scripts/ci.sh` 全量 C11/macOS 回归。
- **信任基**：MoonBit 三后端运行时、`@delta`/`@layout`/`@locus` 诊断接口（`is_clean()`、`is_strictly_clean()`）、`VirtualHost` `ShapedTextPool` 与 `DisplayFrame` 解码器。
- **未知即失败**：任一目标用例缺失、失败、断言文本未出现在 `DrawTextRun` 或 `shaped_text <= 0`、销毁后任一诊断非 clean、或出现编译警告，一律失败。
- **残余容忍**：`0`（与 Task 价值判断一致）。
- **资格化方式**：对每项能力先在修改前基线上确认目标缺陷存在（`baseline-slice-audit.txt` 显示 `ContextMenu` `label=_`、`Tooltip`/弹窗无文本节点、`TextEditorView` 无 `set_scroll_offset`/`click_count`/`0x200D`），实现后在三后端全量通过。
- **基线真实切片运行**：
  - 证据：`docs/seam-ergonomics-and-overlay-text/evidence/d0/baseline-slice-audit.txt`、`docs/seam-ergonomics-and-overlay-text/evidence/d0/baseline-ci.log`。
  - 计数：基线 7 项核心能力检核通过 `0`、失败 `7`、未知 `0`；既有回归 `native 170/170`、`js 167/167`、`wasm-gc 167/167` 全部通过。
  - 实测单位成本：单包 `moon test` 约 `3–6s`；全量三后端 + 原生 `bash scripts/ci.sh` 约 `59s`。

### 契约 C-03（核心目标 3：`.mount()` 构建器、RC 清理门禁、零交集边界与三平台 PR+CI 合入 `main`）

- **适用条件、应有结果与结束依据**：适用于 `src/app/` 构建器 API、`src/` 全部含闭包结构体、Q-01 文件改动全集及远端 `origin/main` 合并结果；要求 `.mount()` 风格复合界面零 `ignore(...)` 通过 `--deny-warn`、`bash scripts/check-rc-cleanup.sh` 覆盖 `src/` 下全部含闭包结构体且违规数 `= 0`、`git diff --name-only origin/main...HEAD` 100% 落在 Q-01 允许路径内、`bash scripts/ci.sh` 与 `bash scripts/check-docs.sh` 零警告通过、PR 在 GitHub Actions `ubuntu-latest` / `macos-latest` / `windows-latest` 三平台全绿并 `--merge` 合入 `main`，最终在 `origin/main` 干净克隆上复验通过。
- **人口权威来源**：`src/` 下全部非测试 `.mbt` 源码结构体全集（由 `scripts/check-rc-cleanup.sh` 自动解析，不手写白名单）；`git diff --name-only` 变更文件全集；GitHub Actions 三平台检查全集。
- **信任基**：MoonBit `--deny-warn` 编译器、`scripts/ci.sh`、`scripts/check-docs.sh`、`scripts/verify-clean-clone.sh`、`git` 与 GitHub Actions CI。
- **未知即失败**：`scripts/check-rc-cleanup.sh` 遇到无法归类清理策略的含闭包结构体直接判未知并退出非 0；发现任何越界修改文件、机器私有绝对路径或任一平台 CI 失败均判失败。
- **残余容忍**：`0`（与 Task 价值判断一致）。
- **资格化方式**：对 `scripts/check-rc-cleanup.sh` 做正例（修复后的全仓扫描退出 0）与负例（临时在测试副本注入未清理闭包字段，脚本必须报未知/未清理并退出非 0，还原后退出 0）对照验证。
- **基线真实切片运行**：
  - 证据：`docs/seam-ergonomics-and-overlay-text/evidence/d0/baseline-slice-audit.txt`。
  - 计数：基线扫描 `src/` 共 `22` 个含闭包字段结构体（实测样本 `22 >= 5`），其中 `ButtonBuilder` 与 `TextBuilder` 缺失 `on_cleanup` 清理，`BoxBuilder`/`TextBuilder`/`ButtonBuilder` 缺少 `.mount()`（通过 `0`、失败 `5`、未知 `0`）。
  - 实测单位成本：结构体扫描 `< 1s`；`bash scripts/check-docs.sh` `< 1s`；本机全量 `bash scripts/ci.sh` `59s`；远端三平台 GitHub Actions CI 历史实测约 `2–4 min`。

## 6. 圈计划

| 里程碑 | 覆盖要求 | 前置 | 可观察结果与完成条件 | 验收命令 | 退休风险 | 进度量 | 估算圈数与步划分 |
|---|---|---|---|---|---|---|---|
| **M-01**（竖切片 · `已完成`） | R-01, R-07 | 无 | 新建 `src/seam/`（仅依赖 `@layout`/`@locus`），提供唯一 `apply_layout_patches` 与隐藏清文本桥接；`src/{widgets,virtual,editor,app}` 消除重复粘贴实现并保留兼容包装；`.mbti` 同步零漂移；仅改允许文件。 | `bash scripts/update-mbti.sh`、`bash scripts/check-docs.sh`、三后端 `moon check --deny-warn` & `moon test`（受影响包 + `src/seam`）、重复桥接扫描 `count=1 (src/seam)` | R-01 | `待完成核心交付项(down)`（4→3） | **1 圈**（1 步：`M-01.1` 建 `src/seam/`、迁移 4 包、补 `src/seam` 单测与 `.mbti` 检查点） |
| **M-02**（`已完成`） | R-02, R-03, R-07 | M-01 | `OverlayLayer` 增量接入可选 `@layout`；`ContextMenu` 完整渲染可见 `label`、快捷键提示、勾选标记、分隔线、自适应宽度与四边翻转；`Tooltip` 与工作台确认弹窗挂载真实 `@layout`+`@locus` 可见文字；单测断言 `DisplayFrame::ops()` 含有效 `DrawTextRun` 与文本池还原、关闭/销毁零泄漏；200 轮长稳与原生 C11/macOS 回归全绿。 | 受影响包三后端 `moon check --deny-warn` & `moon test`、`bash scripts/check-docs.sh`、`bash scripts/ci.sh` | R-02 | `待完成核心交付项(down)`（3→2） | **1 圈**（1 步：`M-02.1` 补齐 `OverlayLayer`/`ContextMenu`/`Tooltip`/工作台确认弹窗可见文本排版与三后端单测） |
| **M-03**（`已完成`） | R-04, R-07 | M-01 | `src/editor/utf16.mbt` 支持扩展字素簇（ZWJ 复合 Emoji、组合变音符、变体选择符、肤色、国旗）与词/行范围函数；`TextEditorState` 支持 `select_word_at`/`select_line_at`；`TextEditorView` 支持单行横向与多行纵向内部滚动自动跟随光标（基于 `@locus` 裁剪盒与 `W_children`）、`click_count == 2/3` 双击选词与三击选行；4K 闪烁零 relayout 与既有测试全绿。 | `moon check --deny-warn` & `moon test`（三后端 `./src/editor ./src/app`）、`bash scripts/check-docs.sh`、`bash scripts/ci.sh` | R-03 | `待完成核心交付项(down)`（2→1） | **1 圈**（1 步：`M-03.1` 实现扩展字素簇、双击/三击选区、内部滚动跟随光标与三后端单测） |
| **M-04**（`已完成`） | R-05, R-06, R-07 | M-02, M-03 | `BoxBuilder`/`TextBuilder`/`ButtonBuilder` 等提供 `.mount() -> Unit` 与 `.handle()` 且零 `ignore(...)` 警告；修复 `ButtonBuilder`/`TextBuilder` RC 清理；落地 `scripts/check-rc-cleanup.sh`（含正/负例资格化、无私有路径）与白盒测试；核验 Q-01 文件边界零越界；合并最新 `origin/main`（`--no-edit`），本机 `ci.sh` + `check-docs.sh` + `check-rc-cleanup.sh` 全绿后推分支创建 PR，等待 `ubuntu-latest`/`macos-latest`/`windows-latest` 三平台 CI 全绿后 `gh pr merge --merge`（不删分支）；验收者在 `origin/main` 干净克隆上完成终验。 | `bash scripts/check-rc-cleanup.sh`、`bash scripts/check-docs.sh`、`bash scripts/ci.sh`、`git diff --name-only` 边界检查、`gh pr checks --watch` 三平台全绿、干净克隆 `verify-clean-clone.sh` 与全套门禁 | 无 | `待完成核心交付项(down)`（1→0） | **2 圈**（2 步：`M-04.1` 实现 `.mount()`/`.handle()`、RC 清理修复与 `scripts/check-rc-cleanup.sh` + 单测；`M-04.2` 合并 `origin/main`、全量门禁、PR 三平台 CI 全绿并 `--merge` 合入 `main`） |

- **量反映不了的完成条件**（每圈验收逐条核对）：
  1. Q-01 文件边界严格零越界（`git diff --name-only` 绝不含 `platforms/`、`src/spine_native/`、`src/wire/`、`src/moon.pkg`、`scripts/test-native-hosts.sh`、`README.mbt.md` 或队列文档）。
  2. `.deps/{delta,layout,locus}` 工作树零污染；所有 `.mbti` 经 `bash scripts/update-mbti.sh` 更新且零漂移。
  3. 源码与脚本中零机器私有绝对路径（`bash scripts/check-docs.sh` 强制守卫）。
  4. M-04.2 最终合入 `main` 且 GitHub Actions 三平台 CI 全部绿色，并在 `origin/main` 干净克隆上复验通过。

## 7. 估算与硬预算

- **圈数估算（`C = 5`）**：
  - 依据：本机实测全量 `bash scripts/ci.sh` 为 `59s`（受影响包单测 `3–6s`），4 个核心交付项拆分为 4 个里程碑共 5 步（M-01 1 步、M-02 1 步、M-03 1 步、M-04 2 步含 PR+CI 合入）。假设每步工作者 1 次会话（约 3–6 分钟墙钟）、每圈验收约 2–3 分钟（末圈含远端三平台 CI 约 4–6 分钟），总预计 `5` 圈（下一次核对点：M-01 验收完成时依据实际步耗与验收耗核对估算）。
- **用户硬预算**（来自 Task「价值判断」）：
  - 付费验证上限：`0 美元`（已用量：`0 美元`，全程使用本机工具链与仓库 GitHub Actions，无任何付费 API/服务调用）。
  - 圈数与时间：无额外硬上限（按进展与复评机制控制）。
