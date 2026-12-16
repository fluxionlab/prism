# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| L-01 | d0 | blocking | C-01、M-01、M-02（核心目标 1 确立方式） | 核心目标 1 可判定验收明文要求『同构三后端单测与双端原生宿主像素/交互测试验证旗舰工作台 DisplayFrame 包含上述全部绘制原语与有效 DrawTextRun 且全部交互与清理通过』。但设计文档中：(1) C-01 结束依据引用『下列命令全绿』却缺失具体命令清单与预期结果（违反设计文档要求第 5 条与评审条件 2）；(2) M-01 仅新增三后端同构单测、M-02（D-04）仅在 200 轮长稳里注册图片并渲染计数，双端原生宿主测试（test_macos_host.m、test_windows_host.cpp）均未规划对旗舰工作台 Phase 2 全部新增图元/浮层/交互（线性与径向渐变工具栏、贝塞尔矢量图标与 PushClipPath 图表卡片、模糊阴影浮层、悬停 Tooltip 与可见文字 ContextMenu、双击选词与纵向内部滚动）的像素回读与交互验收断言。后果：按现行计划实现无法满足核心目标 1 验收条件，必在验收期退回并触发跨里程碑返工。请补齐 C-01 命令清单与双端原生宿主旗舰工作台像素/交互验收条目（并在 M-01/M-02 明确归属与验证步骤）。 | closed | d1: 修：补齐 C-01 6 项明确命令清单与预期结果，并在 C-01、M-01、M-02 明确双端原生宿主（test_macos_host.m、test_windows_host.cpp）旗舰工作台 Phase 2 像素回读与交互验收条目及远端 Windows CI 闭合路径。 |
| L-02 | d0 | blocking | D-02、C-01、M-01（R-01/R-02 全称编号要求确立方式） | R-01、R-02 及价值判断对工作台、文档与干净克隆脚本的视图构建器 ignore(...) 残余容忍为 0（违反会阻塞的全称要求）。经实测 src/app/workspace.mbt 共有 127 处 ignore(...)（其中 3 处为 box/text 构建器调用，124 处为底层 scene/layout/a11y/focus 调用），README.mbt.md 有 6 处，scripts/verify-clean-clone.sh 有 5 处。设计文档 C-01 与 M-01 仅文字描述『静态审计确认 builder_ignore == 0』，未给出可执行判定器命令、权威构建器人口全集（box/text/static_text/button/split_pane/scroll_view/text_editor/virtual_list/virtual_table/virtual_tree/drop_zone/menu_bar 等）及未知分支归类规则，也未将 baseline-audit.log 的检测逻辑固化为可复验命令或脚本。后果：违反评审条件 2 与概念 2，实现者与验收者缺乏唯一权威可执行判定器，易漏检特定构建器或因口径争议返工。请在 C-01/M-01 固化可执行审计命令/脚本并标明人口全集、归类规则与负例验证（先证明能检出当前基线 11 处构建器 ignore(...)）。 | closed | d1: 修：新增可执行参考判定器 reference/check-builder-ignore.mjs（从 src/app/pkg.generated.mbti 动态派生全部 13 项 ViewCtx 构建器人口，含未知即失败分支），并在 D-02/C-01/M-01 固化命令与基线负例验证输出 evidence/d1/check-builder-ignore-baseline.log（EXIT_CODE=1, violations=17, unknown=0）。 |
| L-03 | d0 | note | D-04、C-02（macOS 原生存活计数口径） | 核心目标 2 要求销毁后 CoreText/CGGradient/CGPath/Metal/图像池/菜单/无障碍存活计数 100% 归零。经核实 platforms/macos/prism_macos_host.h 已导出 prism_macos_host_global_cg_image_live_count()，但 D-04 第 3 条漏列 cg_image_live == 0；且 CGGradient/CGPath/Metal 为按调用即时释放/ARC 管理而无全局计数器。建议修订时补齐 cg_image_live == 0 断言，并写明 CGGradient/CGPath 即时释放核验或计数口径。 | note | |
| L-04 | d0 | note | D-06、C-03（R-06 文档矩阵 SHA/Run ID 不可自指口径） | Git 提交无法自指自身 SHA 与推送后生成的 Run ID。建议在 D-06 与 C-03 显式写明：三大文档矩阵引用 M-02 最终代码检查点的三平台全绿 Run ID/SHA，随后 M-03 纯文档最终提交推送后再次执行 gh run watch 确认最终 HEAD_SHA 三平台全绿且三平台测试项数/长稳指标与文档矩阵一致，避免 M-03 验收机械比对 doc_sha == HEAD_SHA 产生僵局。 | note | |
| L-05 | d0 | note | D-01（多行编辑器纵向溢出与 prism_demo_app 图像槽位） | 经核实 src/app/workspace.mbt:1265 编辑器内容区高 24px（32px 含 4px*2 padding），key % 4 == 2 设为 single_line=false 后需确保单测/交互测试真实构造多行文本触发纵向内部滚动（同时确认既有测试不依赖 key==2 的初始单行内容）；此外若在 prism_demo_app 启动时注册 WORKSPACE_SHOWCASE_IMAGE_ID 图标像素，可使交互窗口直观呈现图像槽位。 | note | |

## d=0 首次立项评审结论（独立评审）

- **结论**：`需要修订`（`design-round` 推进为 `1/3`，保持 `status: 立项中`）。
- **四项评审条件核验**：
  1. **无未反驳阻塞问题**：**未满足**（存在 2 条 `open` 阻塞问题 `L-01`、`L-02`；另记 3 条不阻塞注意事项 `L-03`、`L-04`、`L-05`）。
  2. **核心目标契约与全称编号要求确立方式**：**未满足**（`C-01` 缺少具体命令清单及双端原生宿主旗舰工作台像素/交互验收条目；`R-01`/`R-02` 的构建器 `ignore(...) == 0` 缺少固化可执行判定器与人口/未知分支规则）。
  3. **契约真实切片运行、单位成本与估算/硬预算分离**：**已满足**（`C-01..C-03` 均有 `d=0` 真实切片运行证据 `evidence/d0/*`、计数与实测成本，`C=4` 与 `0 美元`/残余 `0` 硬预算分开列明）。
  4. **风险清单与首里程碑竖切**：**已满足**（`R-01..R-03` 均有消除方式与分支；已独立核实 `.deps/locus` `DrawBoxShadow` 在 `self.clip` 之前绘制、双端未注册 `ImageId` 安全返回 `PRISM_OK`、Windows `solid_brush` 缓存上限为 2、Tooltip `PointerEvents::None` 且 `PointerDown`/`PointerLeave` 自动关闭、`prism_image_pool.c` 链接拓扑与 `test-native-hosts.sh` 一致，无遗漏的立项期必退风险；`M-01` 为可运行可验收的竖切）。
- **修订要求**：
  - 闭合 `L-01`：补齐 `C-01` 命令清单与预期结果，并在 `C-01`、`M-01`/`M-02` 中明确双端原生宿主（macOS `test_macos_host.m`、Windows `test_windows_host.cpp`）对旗舰工作台 Phase 2 全部新增绘制原语/阴影/`Tooltip`/可见文字 `ContextMenu`/编辑器交互的像素回读与交互验收条目。
  - 闭合 `L-02`：在 `C-01` 与 `M-01` 固化构建器 `ignore(...) == 0` 的可执行静态判定器命令/脚本，明文列出全部视图构建器人口全集与未知分支规则，并用当前基线负例（检出 11 处构建器 `ignore(...)`）证明判别力。
  - 建议顺带参考 `L-03`、`L-04`、`L-05` 完善 `D-04`、`D-06`/`C-03` 与 `D-01` 细节（不阻塞通过）。

## d=1 首次立项评审结论（独立评审）

- **结论**：`通过`（状态头更新为 `status: 实现中`、`next-step: M-01.1`）。
- **上一轮 `open` 项核验（基于 `diff design-d1` 与独立复跑）**：
  - **`L-01`（保持 `closed`）**：`C-01` 已补齐 6 项明确可执行命令清单及预期输出；第 2 节、`C-01`、`M-01` 与 `M-02` 均已纳入双端原生宿主（`platforms/macos/test_macos_host.m` 与 `platforms/windows/test_windows_host.cpp`）对旗舰工作台 `PRISM_APP_KIND_WORKSPACE` Phase 2 全图元/模糊阴影/`Tooltip`/可见文字 `ContextMenu`/编辑器交互的像素回读与交互验收条目，且已核实 `scripts/test-native-hosts.sh` 的 `WINDOWS_STATIC_OK` 静态校验已覆盖 `test_windows_host.cpp`（Windows 真机运行在 `M-02` 远端 `windows-latest` CI 闭合）。
  - **`L-02`（保持 `closed`）**：已固化可执行参考判定器 `docs/prism-v2-showcase-and-acceptance/reference/check-builder-ignore.mjs` 并在 `D-02`、`C-01`、`M-01` 登记。经独立核对 `src/app/pkg.generated.mbti` 确认其自动派生的全部 13 项 `ViewCtx` 非 `Unit` 视图构建器（`box`、`button`、`drop_zone`、`menu_bar`、`overlay_layer`、`scroll_view`、`split_pane`、`static_text`、`text`、`text_editor`、`virtual_list`、`virtual_table`、`virtual_tree`）完整无遗漏；内置未知即失败分支、嵌套 `ignore(...)` 扫描、`.mount() >= 1` 断言及 `README.mbt.md` 与 `src/README.mbt.md` 字节一致性校验；独立实跑复现基线负例输出 `BUILDER_IGNORE_FAIL violations=17 unknown=0`（退出码 `1`），与 `evidence/d1/check-builder-ignore-baseline.log` 一致。同时复跑 `bash scripts/check-docs.sh` 确认 `DOCS_CHECK_PASS` 零退化。
  - 既有注意事项 `L-03`、`L-04`、`L-05` 仍保留于账本供实现与验收参考，不阻塞通过。
- **四项评审条件核验**：
  1. **无未反驳阻塞问题**：**已满足**（`L-01`、`L-02` 均已验证闭合，无新增阻塞问题）。
  2. **核心目标契约与全称编号要求确立方式**：**已满足**（`C-01..C-03` 字段齐全，残余容忍均为 `0` 且与 Task 价值判断一致；`R-01..R-06` 全部全称编号要求均有可执行判定命令与权威人口定义）。
  3. **契约真实切片运行、单位成本与估算/硬预算分离**：**已满足**（`C-01..C-03` 均有 `d=0`/`d=1` 真实切片计数与实测单位成本；未验证项已登记为 `R-01..R-03`；`C=4` 估算基于实测成本并标注假设，与 `0 美元`/残余 `0` 硬预算分离）。
  4. **风险清单与首里程碑竖切**：**已满足**（`R-01..R-03` 均有消除方式与分支，无未退休的立项期必退风险；`M-01` 为可运行、可独立验收的竖切并退休 `R-01`）。
- **状态头与验收记录更新**：
  - 状态头已设为 `status: 实现中`、`next-step: M-01.1`。
  - 已初始化 `docs/prism-v2-showcase-and-acceptance/prism-v2-showcase-and-acceptance-acceptance.md`，在「下一步要达成的结果」中写明 `M-01.1` 的不变量、判定标准、完成条件、可二元判定预期及预计投入。
