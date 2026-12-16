```text
status: 实现中
design-round: 0/3
cycle: 3/5
current-milestone: M-03
milestones: 2/3
risks: 5/6
progress: 未达成的编号要求项(down): 6, 6, 5, 4
reentries: 0
next-step: M-03.1: 同步更新 README.mbt.md、docs/agent-project-profile.md 与 docs/desktop-architecture-overview.md，新增 scripts/check-docs.sh 与 scripts/verify-clean-clone.sh 并在独立临时克隆完成零手工修补端到端与自定义业务根替换实测，推送最终代码检查点至 origin main 并经 gh run watch 确认三平台 CI 100% 全绿、归档完整证据矩阵后标 M-03 为待审
```

# 设计文档：`app-facade-and-acceptance`（Prism 公开应用门面、可替换业务根规范、跨平台文档与全栈长稳验收）

## 1. 背景与基线

- **任务来源**：队列 [`docs/prism/prism.md`](../prism/prism.md) 的 **Q-08（`app-facade-and-acceptance`）**，执行模式为 `隔离: main`（直接在主仓库根 `main` 分支推进，不建 worktree 与 PR）。
- **任务开始基线（实测于 `evidence/d0/e1_baseline_ci_and_symbols.txt`）**：
  - Git revision：`78fdd568cc2e1236258a276490507f74779ddc18`（`main` / `origin/main`），工作树除本任务新生成的 `docs/app-facade-and-acceptance/` 外零未提交改动。
  - 工具链：`moon 0.1.20261207 (454d7df)`、`moonc v1.0.0-rc2+ca74ebe6d`、`node v26.13.0`、`Apple clang 21.0.0 (arm64-apple-darwin27.2.0)`。
  - 只读上游工作区（全部 `dirty=0`）：`fluxionlab/delta`（`77b41bbb4c6d8ce8a9a72b0c7fe42b8c5525eb06`，与 `.github/workflows/ci.yml` 固定提交 `fdbb1a36` 文件树等价）、`fluxionlab/layout`（`c36d709db611daa51ce74a2422cce39eb9185dd3` / `aa7a0a92`）、`fluxionlab/locus`（`bb7d9189293deb9def8e8677265867bb1a46705d` / `116f929f`）。
  - 基线门禁 `bash scripts/ci.sh`（耗时 `21.0s`，全绿零警告）：
    - Native：`163/163` 通过；JS：`160/160` 通过；Wasm-GC：`160/160` 通过；
    - Release 归档 `_build/native/release/build/fluxionlab/prism/spine_native/spine_native.a`：`moonbit_init` 定义符号数 `= 1`，`prism_*` 导出符号完整；
    - C11 往返：`C11_ROUNDTRIP_PASS tests=27 moonbit_init=1 bytes_rc=184/184 active_sessions=0 active_windows=0 runtime_clean=1 a11y_live=0 menu_live=0`；
    - macOS 宿主：`MACOS_HOST_PASS tests=31 moonbit_init=1 bytes_rc=362/362 active_sessions=0 active_windows=0 menu_live=0 a11y_live=0 ct_live=0 runtime_clean=1`；
    - Windows 静态与协议边界检查：`WINDOWS_STATIC_OK`。
- **立项期实测暴露的关键现状与缺陷（`evidence/d0/e1..e3`）**：
  1. **严重内存泄漏实证（`evidence/d0/e2_workspace_perf_and_rss_probe.txt`）**：在 C11 下用真实 `spine_native.a` 运行多轮创建→首帧→关窗销毁探针，`APP_KIND_COUNTER`（200 轮）RSS 稳定（`+0.2 KB/round`）、`APP_KIND_DPI_SEAM_TEST`（200 轮）RSS 稳定（`+0.0 KB/round`），但 **`APP_KIND_WORKSPACE`（100,000 行）100 轮内 RSS 从 `3.70 MB` 线性飙升至 `233.53 MB`（`+2,317.2 KB/round`），即使 `runtime_clean=1`！** 根因经源码定位（`evidence/d0/e3_docs_audit_and_cycle_leak.txt`）：`src/app/workspace.mbt` 中的 `split_ref`、`tree_ref`、`table_scroll_ref`、`table_ref`、`menu_ref`、`overlay_ref` 与 `VirtualTable`/`VirtualList` 回调闭包形成 MoonBit Native Perceus 强引用环，且 `root_owner.on_cleanup` 未将这 6 个 `Ref` 置 `None`、未清空 100,000 行的 `table_items`，同时 `VirtualList::list_scope.on_cleanup` 仅调用 `key_to_index.clear()` 而未替换 100k 桶数组或释放持有外部闭包的回调字段。
  2. **公开门面泄漏与缺口（`evidence/d0/e3_docs_audit_and_cycle_leak.txt`）**：`src/app/pkg.generated.mbti` 仍公开了 4 个仅限内部测试根使用的 `ViewCtx` 桩方法（`on_clear_last_node`、`on_visual_only_trigger`、`on_probe_step`、`on_workspace_action`）；尚无面向外部开发者的顶层应用配置/自定义根注册门面、跨子系统构建器包装以及 `src/spine_native/` 专用可替换业务根绑定入口。
  3. **工程文档过时（`evidence/d0/e1_baseline_ci_and_symbols.txt`）**：`README.mbt.md` 与 `docs/agent-project-profile.md` 仍停留在初始骨架描述（“当前为工程骨架…尚无组件协调器、桌面宿主协议、原生导出包或 macOS / Windows 宿主工程”），缺少可替换业务根发布归档指南与三平台实测证据矩阵。

## 2. 目标与完成定义

| Task 条目 | 承重 | 确立方式与判定器 | 归属里程碑 |
|---|---|---|---|
| **核心目标 1**（正交公开应用门面与可替换业务根构建规范） | — | 契约 `C1`：`src/` 与 `src/app/` `.mbti` 静态断言 + `bash scripts/ci.sh`（三后端 + `README.mbt.md` doctest）+ `scripts/verify-clean-clone.sh` 独立干净克隆零手工修补端到端实测 | `M-01`、`M-03` |
| **核心目标 2**（200 轮全栈增量与零泄漏长稳压力闭环） | — | 契约 `C2`：`VirtualHost` 三后端 + C11 + macOS（含 `CFGetRetainCount` 与 `mach_task_basic_info`）+ Windows（含 `GetProcessMemoryInfo` 与 COM/DW/GDI 账本）`>= 200` 轮压力与 RSS 稳态断言 + 三平台 CI | `M-01`、`M-02` |
| **核心目标 3**（跨平台工程文档同步、全仓一致性与三平台最终 CI 归档） | — | 契约 `C3`：`scripts/check-docs.sh` 断链/私有路径/过时文案门禁 + `bash scripts/ci.sh` + 最终 `HEAD_SHA` 三平台 GitHub Actions 全绿实测归档 | `M-03` |
| **R1**（公开应用门面收口与可替换自定义业务根机制） | 核心目标 1 | `src/pkg.generated.mbti` 仅含 `version()`；`src/app/pkg.generated.mbti` 无 4 个内部钩子、无 wire 字节偏移常量、具备完整正交门面与构建器；`src/spine_native/app_entry.mbt` + `prism_window_create_app` 单归档可替换根编译实测 | `M-01` |
| **R2**（200+ 轮全栈增量与零泄漏长稳压力回归套件） | 核心目标 2 | 4 层（同构三后端、C11、macOS、Windows）均执行 `>= 200` 轮完整 8 阶段循环，输出 5 类分层增量指标，断言全子系统 `is_clean()`/`is_strictly_clean()`、全原生账本 `== 0`、稳态 RSS 漂移 `< 32 MB` 且斜率 `< 64 KB/round` | `M-01`（先消环）、`M-02` |
| **R3**（跨平台工程文档更新与一致性校验） | 核心目标 1、3 | `README.mbt.md`、`docs/agent-project-profile.md`、`docs/desktop-architecture-overview.md` 同步落地状态、构建规范与三平台实测矩阵；`scripts/check-docs.sh` 0 坏链、0 私有路径、0 骨架残留 | `M-03` |
| **R4**（独立干净检出端到端复现与自定义根替换实测） | 核心目标 1 | `scripts/verify-clean-clone.sh` 在 `_build/` 临时克隆上零手工修补完成 `ensure-deps.sh`、`ci.sh`、自定义业务根替换、`moon build --target native --release` 符号表核对（`moonbit_init == 1` + 全部 `#export_name`）、C11 与 macOS 原生启动回读 | `M-03` |
| **R5**（全仓 `.mbti`、编译警告、门禁与只读上游零污染校验） | 核心目标 1、2、3 | `bash scripts/update-mbti.sh` 后 `git diff --exit-code`、全量 `bash scripts/ci.sh` 零警告通过、三上游 `.deps/*` 零脏文件、无未跟踪生成物 | `M-01`、`M-02`、`M-03` |
| **R6**（`origin main` 最终代码检查点与三平台 GitHub Actions 全绿归档） | 核心目标 2、3 | 推送最终代码至 `origin main`，按 `HEAD_SHA` 轮询获取 `RUN_ID` 并经 `gh run watch "$RUN_ID" --exit-status` 确认 `ubuntu-latest`、`macos-latest`、`windows-latest` 全部 `success` 且含 200 轮长稳日志，归档实测矩阵 | `M-02`（预验）、`M-03`（终验） |

**完成定义**：全部 3 条核心目标契约（`C1..C3`）通过且残余为 `0`，全部 6 条风险（`R-01..R-06`）状态为 `已退休`，全部 3 个里程碑（`M-01..M-03`）状态为 `已完成`，且最终 `HEAD_SHA` 对应的三平台 GitHub Actions 全绿证据已归档。

## 3. 决定登记

### D-01：根包极简不变与 `src/app/` 正交公开门面收口
- **结论**：
  1. 根包 `src/` 的 `pkg.generated.mbti` 保持仅导出 `pub fn version() -> String`；`src/moon.pkg` 仅在 `for "test"` 段补充导入 `"fluxionlab/prism/app"`（与现有 `@delta`/`@layout`/`@locus` 并列，全部同构，严禁导入任何 `src/*_native`），从而使 `README.mbt.md` 的 `mbt check` 示例能在 `native`/`js`/`wasm-gc` 三后端真实编译运行 `@app` 桌面示例而不向根包生产接口引入任何额外符号。
  2. 将 `ViewCtx::on_clear_last_node`、`ViewCtx::on_visual_only_trigger`、`ViewCtx::on_probe_step`、`ViewCtx::on_workspace_action` 从 `pub fn` 降级为包内私有 `fn`（实测 `evidence/d0/e3` 仅 `src/app/roots.mbt` 与 `src/app/workspace.mbt` 调用）。核查 `src/app/pkg.generated.mbti` 不暴露任何 wire 协议字节偏移常量或内部测试桩。
  3. 新增 `src/app/facade.mbt` 提供清晰正交的公开业务层门面与构建器：
     - **应用与窗口配置门面**：`WindowConfig`（`width`/`height`/`scale_factor`/`platform`）与 `DesktopApp`（封装单 UI 线程 `DesktopRuntime` 或测试 `VirtualHost`，支持 `DesktopApp::new()`、`register_root(kind, root)` / `open_window(root, config~)` / `open_custom(kind, config~)`，无需业务代码接触原始 wire 编码字节）；同时为 `DesktopRuntime` 与 `VirtualHost` 提供自定义业务根注册表支持（`APP_KIND_CUSTOM = 100` 及可扩展 `register_root`）。
     - **跨子系统正交构建器与上下文辅助**：在保留现有 `box`/`text`/`static_text`/`button` 零破坏兼容基础上，补充面向业务组件的 Run-Once 辅助与构建器入口：`split_pane(ctx, ...)`、`scroll_view(ctx, ...)`、`text_editor(ctx, ...)`（自动完成 `TextEditorView` 挂载、焦点注册、`IBeam` 光标与无障碍节点绑定）、`virtual_list(ctx, ...)`、`virtual_table(ctx, ...)`、`virtual_tree(ctx, ...)`、`drop_zone(ctx, ...)`、`ViewCtx::register_shortcut(...)`、`ViewCtx::push_focus_trap(...)` 与 `ViewCtx::set_menu_bar(...)` / `menu_bar()` 声明式快捷入口。
- **理由**：在不破坏现有 163 项单测与三平台宿主调用的前提下，彻底清除泄漏进 `ViewCtx` 的测试钩子，并为首次使用者提供覆盖全部 L3 桌面子系统的统一正交 API。
- **证据位置**：`evidence/d0/e1_baseline_ci_and_symbols.txt`、`evidence/d0/e3_docs_audit_and_cycle_leak.txt`。
- **被否替代方案**：将所有 `src/app` 符号整体重导出到根包 `src/`——违背「根包 `src/` 仅轻量同构门面与 `version()`」的 Q-08 边界约束；或重写 `AppSession`/`DesktopRuntime` 破坏现有 ABI——无必要且返工面过大。
- **若错返工后果**：若 `src/moon.pkg` 的 `for "test"` 导入导致 `src/pkg.generated.mbti` 变动，则需立即回退该导入并改用独立同构示例测试（见风险 `R-04`）。

### D-02：可替换自定义业务根原生入口与单归档发布规范
- **结论**：
  1. 在 `src/spine_native/` 新增极简业务入口文件 `src/spine_native/app_entry.mbt`，只包含单一可替换根函数 `fn custom_app_root(ctx : @app.ViewCtx) -> Unit`（默认挂载 `@app.workspace_app_root(ctx)`，附清晰注释说明替换为任意 `(ViewCtx) -> Unit` 业务根即可）。
  2. 在 `src/spine_native/spine_native.mbt` 新增导出符号 `#export_name("prism_window_create_app")`（等价挂载 `custom_app_root`），同时在 `prism_window_create` 中支持 `PRISM_APP_KIND_CUSTOM = 100`（`spine_abi.h` 同步定义 `#define PRISM_APP_KIND_CUSTOM 100`），在 `platforms/shared/prism_spine_bridge.{h,c}` 提供 `prism_bridge_window_create_app(...)`；macOS/Windows 宿主通过 `PRISM_APP_KIND_CUSTOM` 即可无缝挂载自定义业务根。
  3. 同步在 `README.mbt.md` 与 `docs/desktop-architecture-overview.md` 规范两套发布构建路径：① 快速替换 `src/spine_native/app_entry.mbt` 并执行 `moon build --target native --release --output-json ./src/spine_native`；② 下游应用独立建立单一 `foreign_library` 入口包导入 `fluxionlab/prism/app` 并链接 `platforms/shared/` 与原生宿主，强制通过 `nm -g` / `dumpbin -symbols` 校验仅 1 个 `moonbit_init` 定义。
  4. 固化 `scripts/verify-clean-clone.sh`（支持 `DELTA_DIR`/`LAYOUT_DIR`/`LOCUS_DIR` 或同级目录自动发现，全部临时目录位于 `_build/clean-clone-verify` 并在退出时清理），在独立临时克隆上自动完成 `ensure-deps.sh` → `ci.sh` → 替换 `src/spine_native/app_entry.mbt` 为独立自定义业务根（含特定按钮与响应文本）→ `moon build --target native --release` → 符号表全量核验（单一 `moonbit_init` + 全部 `#export_name`）→ C11 ABI 往返实测与本机 macOS 原生宿主启动/点击/像素回读。
- **理由**：让外部开发者在干净克隆上真正一键替换业务根、构建 release 原生归档并验证双端宿主，无需改动任何内部框架文件或手工打补丁。
- **证据位置**：`evidence/d0/e1_baseline_ci_and_symbols.txt`（已核实现有 `spine_native.a` 符号列表）。
- **被否替代方案**：仅在文档里写口头替换步骤而不提供专用 `app_entry.mbt` 与自动化脚本——无法机械证明零手工修补可复现。
- **若错返工后果**：若自定义根替换破坏 `test-native-hosts.sh` 内置测试，则自定义根应严格隔离在 `PRISM_APP_KIND_CUSTOM` / `prism_window_create_app`，不影响 `0..4` 内置测试根。

### D-03：结构性消除 MoonBit Native 强引用环与大缓冲残留（根治 E2 2.3 MB/轮泄漏）
- **结论**：
  1. **根因修复（`src/app/workspace.mbt`）**：在 `root_owner.on_cleanup` 中将全部跨组件协调 `Ref` 置 `None`（`split_ref`、`tree_ref`、`table_scroll_ref`、`table_ref`、`menu_ref`、`overlay_ref`），调用 `table_items.clear()` 释放 100,000 行底层数组，并将 `row_mount_counts`、`row_saved_texts`、`mounted_editors`、`row_a11y_nodes`、`row_a11y_cells`、`tree_item_a11y_entries` 彻底清空。
  2. **库级结构防环（`src/virtual/` 与 `src/widgets/`）**：
     - `VirtualList`：将 `key_of`、`estimate_height`、`render_row`、`on_error` 改为可变 `Option` 字段并在 `list_scope.on_cleanup` 全部置 `None`；将 `list.key_to_index = Map([])`（替换而非仅 `.clear()`，确保 100k 哈希桶立即释放给系统）；确认 `list.heights.clear()` 置空 `heights = []` 与 `bit = [0.0]`。
     - `VirtualTable` / `VirtualTree`：在 `table_scope.on_cleanup` / `tree_scope.on_cleanup` 中置空用户回调 `Option` 字段、替换大型 `Map`/`Array` 为空实例，确保任意调用方即便未手工置空 `Ref` 也不会形成跨作用域强引用环。
     - `SplitPane` / `ScrollView` / `ContextMenu` / `OverlayLayer`（`src/widgets/`）：全面普查所有持有用户回调的 `struct`，在各自 `scope.on_cleanup` 中将回调字段置 `None` 或清空回调数组，杜绝 Perceus RC 引用环。
  3. **先红后绿验证**：在 `M-01.1` 修复前记录 E2 红证据（`APP_KIND_WORKSPACE` `+2,317.2 KB/round`），修复后用同一探针与 200 轮测试证明 RSS 稳态漂移降至 `< 64 KB/round`（接近 `0`）且全套单测 100% 通过。
- **理由**：MoonBit Native 采用确定性引用计数（无后台环回收器），任何 `Ref -> Widget -> Closure -> Ref` 强引用环都会在 200 轮窗口创建/销毁中造成数百 MB 不可回收线性泄漏，且违背画像「禁止双向强引用环」宪法规则。
- **证据位置**：`evidence/d0/e2_workspace_perf_and_rss_probe.txt`、`evidence/d0/e3_docs_audit_and_cycle_leak.txt`。
- **被否替代方案**：仅在 `workspace.mbt` 里手工置空 `Ref` 而不加固 `src/virtual/` 与 `src/widgets/`——外部业务代码用同样 `Ref` 模式构建 `VirtualTable`/`SplitPane` 仍会复发同一类 RC 泄漏。
- **若错返工后果**：改动仅影响 `src/virtual/`、`src/widgets/` 内部私有字段与清理钩子，不改变任何公开 API 签名（零 `.mbti` 破坏）。

### D-04：四层 200+ 轮全栈长稳压力与 OS 级 RSS 稳态回归架构
- **结论**：
  1. **统一 8 阶段全栈长稳循环**（每轮完整覆盖全部子系统，且无需物理外设）：
     - ① 多窗口并发创建：`APP_KIND_WORKSPACE`（100,000 行，`1000x600 @ 1.0x`）+ 伴随辅助窗口（`APP_KIND_COUNTER` 或 `APP_KIND_DPI_SEAM_TEST` `@ 2.0x`）；
     - ② 100,000 行虚拟表格滚动与同 key 重排（`WORKSPACE_ACTION_SCROLL_TABLE_TO_ROW` + `WORKSPACE_ACTION_REORDER_ROWS`，断言 `table_mounted_count <= 24`、Pinned 行作用域不重建）；
     - ③ Live Resize 与 DPI 热切换（`1.0x → 2.0x → 1.25x` / 尺寸变化）及 4K（`3840x2160`）光标闪烁微脏区抽样断言（`damage_area < 1000.0 px²`、`text_measure_calls == 0`）；
     - ④ 中文 IME 组合输入（`ImeSetMarkedText("zhongwen")` → `ImeCommitText("中文")`）+ 剪贴板复制粘贴 + `Cmd/Ctrl+Z` 撤销；
     - ⑤ 右键上下文菜单浮层（`WORKSPACE_ACTION_OPEN_CONTEXT_MENU`）与模态 `FocusTrap`（`WORKSPACE_ACTION_OPEN_MODAL` → `WORKSPACE_ACTION_CLOSE_MODAL`）开闭；
     - ⑥ 无障碍查询（读屏子树/焦点/值查询与辅助动作触发）+ 原生菜单命令（`MenuCommand` 启用/禁用切换与执行）+ 外部文件/文本拖放（`DragEnter`/`DragOver`/`Drop` 含 Unicode 路径与代理对）；
     - ⑦ 拒帧恢复（`reject_frame` 后重渲染并确认 `ack_frame` 恢复正常响应）；
     - ⑧ 无下一帧直接关窗销毁（两个窗口直接 `destroy` / `Close`），每轮核对 `active_windows == 0`、`runtime_clean == 1` 与全部原生资源账本归零。
  2. **四层全自动覆盖（全部固化进 `bash scripts/ci.sh` 与三平台 CI）**：
     - **同构 `VirtualHost` 层（`src/app/endurance_stress_test.mbt`）**：在 `native`、`js`、`wasm-gc` 三后端全部运行 `>= 200` 轮循环，记录并断言累计 5 类分层增量指标（布局缓存命中率、场景矩阵重算节点数、4K 光标闪烁微脏区面积 `< 1000 px²`、协议字节数、塑形池 alloc/release 严格相等且 `active == 0`、`violations == 0`）与 `is_all_strictly_clean()`。
     - **C11 ABI 往返层（`platforms/shared/test_c11_roundtrip.c`）**：在 macOS 与 Linux（`PRISM_C11=required`）连续执行 `200` 轮上述完整循环，输出分段 RSS（macOS `mach_task_basic_info.resident_size`、Linux `/proc/self/statm` VmRSS）与 5 类分层增量指标，断言 `bytes_rc` 平衡、`text_pool_live == 0`、`a11y_live == 0`、`menu_live == 0`、`runtime_clean == 1` 且第 `25..200` 轮稳态 RSS 漂移 `< 32 MB`、线性斜率 `< 64 KB/round`。
     - **macOS 原生宿主层（`platforms/macos/test_macos_host.m`）**：在 `platforms/macos/prism_macos_text.m` 最终 `CFRelease(shaped->frame)` 前显式调用 `CFGetRetainCount(shaped->frame)` 并记录任何 `!= 1` 的异常计数（`ct_retain_anomalies == 0`）；在 `test_macos_host.m` 连续执行 `200` 轮真实 `NSWindow` + `CoreText` + 持久背板（离屏 `MTLTexture` / `CGBitmapContext`）+ `NSTextInputClient` + `NSAccessibility` + `NSMenu` + `NSDraggingDestination` + 拒帧恢复 + 直接关窗循环（外加周期性 4K 闪烁微脏区采样），断言 `ct_alloc == ct_rel`、`ct_live == 0`、`ct_retain_anomalies == 0`、`a11y_live == 0`、`menu_live == 0`、`runtime_clean == 1` 且 `mach_task_basic_info.resident_size` 稳态无单调线性增长泄漏（`25..200` 轮漂移 `< 48 MB`、斜率 `< 128 KB/round`，留足 AppKit/CoreText/Metal 驱动缓存池合理抖动余量但远低于任何真实对象泄漏）。
     - **Windows 原生宿主层（`platforms/windows/test_windows_host.cpp`）**：在 `scripts/test-native-hosts.sh` 的 `WIN_SYS_LIBS` 补充 `psapi.lib`（使用 `GetProcessMemoryInfo` 读取 `PROCESS_MEMORY_COUNTERS_EX::PrivateUsage` 与 `WorkingSetSize`），连续执行 `200` 轮真实 Win32 `HWND` + `DirectWrite` + Direct2D/D3D(WARP) + IMM32 + `UIAutomation` + `HMENU`/`HACCEL` + COM `IDropTarget` + 拒帧恢复 + 直接关窗循环，断言 `dw_live == 0`、`uia_live == 0`、`hmenu_live == 0`、`haccel_live == 0`、`drop_target_live == 0`、`runtime_clean == 1` 及 `PrivateUsage` 稳态无线性增长泄漏（`25..200` 轮漂移 `< 48 MB`、斜率 `< 128 KB/round`）；同时在 `scripts/test-native-hosts.sh` 的非 Windows 静态门禁检查中新增对 200 轮压力测试符号与 `GetProcessMemoryInfo` 的强校验。
  3. **CI 耗时控制**：E2 实测 C11 `APP_KIND_WORKSPACE` 仅 `4.49 ms/round`（200 轮 `< 1s`）；对于 macOS/Windows 真窗口（含 OS 纹理与窗口创建），如果每轮均做 4K `3840x2160` 全纹理分配可能增加 GPU 纹理开销，因此在 200 轮主循环中以 `1000x600` + `1.0x↔2.0x↔1.25x` 驱动全部 8 阶段，并在每 50 轮（第 1、50、100、150、200 轮）附加 4K（`3840x2160`）光标闪烁微脏区实测采样，既完整覆盖全部 8 阶段与 4K 微脏区指标，又把三平台 CI 总耗时控制在数分钟内。
- **理由**：完整、严格满足 Q-08 验收约束 2 的全部子项，且基于 E2 实测数据确保执行速度与稳定性。
- **证据位置**：`evidence/d0/e2_workspace_perf_and_rss_probe.txt`。
- **被否替代方案**：仅在同构 `VirtualHost` 跑 200 轮、原生只跑 10 轮——不满足 Q-08 对 C11 / macOS (`CFGetRetainCount`) / Windows (COM/DW/GDI) 全部 200 轮长稳与 RSS 检验的要求。
- **若错返工后果**：若 `js` 或 `wasm-gc` 后端 200 轮执行超过 `45s`，在 `M-02` 根据实测剖面优化 `workspace_app_root` 100k 行初始化路径（不得减少轮次或行数，见风险 `R-05`）。

### D-05：跨平台工程文档同步与自动化一致性门禁（`scripts/check-docs.sh`）
- **结论**：
  1. 更新 `README.mbt.md`（同步确认 `src/README.mbt.md -> ../README.mbt.md`）：完整呈现项目能力概览、子包架构、一键快速开始（`ensure-deps.sh` + `ci.sh`）、可运行的三后端 `mbt check` 门面示例（演示 `@prism.version()` + `@app` 自定义业务根构建与交互断言）、可替换业务根与 `moon build --target native --release` 符号核对规范、以及带实测数据与 GitHub Actions 运行 ID 的三平台支持矩阵。
  2. 更新 `docs/agent-project-profile.md`：更新第 1 节「项目定位」的当前落地状态、第 4 节「代码职责」的实际子包清单与第 7 节「测试与分级验收门禁」的已落地门禁与长稳测试说明；完整保留第 2、3、5、6 节全部宪法性目标、非目标、性能/生命周期红线与编码原则。
  3. 更新 `docs/desktop-architecture-overview.md`：补充已落地的 10 个包依赖拓扑、`src/app/` 正交门面与 `src/spine_native/app_entry.mbt` 单归档发布规范、以及三平台双层验证与 200 轮长稳压力实测口径。
  4. 新增 `scripts/check-docs.sh`（自动校验：① `README.mbt.md`、`AGENTS.md`、`docs/agent-project-profile.md`、`docs/desktop-architecture-overview.md` 所有相对 Markdown 链接目标真实存在；② 面向开发者文档与 `src/`/`scripts/`/`platforms/` 中无开发机硬编码私有路径如 `/Users/<name>`，允许测试文件内明确跨平台路径规范化测试字面量 `C:/Users/测试/...`；③ 无过时骨架声明残留；④ `src/pkg.generated.mbti` 仅暴露 `version()` 且 `src/app/pkg.generated.mbti` 不暴露内部测试桩钩子）。
- **理由**：以机检门禁替代肉眼检查，确保文档链接、命令与公开接口 100% 与代码一致，零私有路径残留。
- **证据位置**：`evidence/d0/e1_baseline_ci_and_symbols.txt`、`evidence/d0/e3_docs_audit_and_cycle_leak.txt`。
- **被否替代方案**：仅人工通读文档而不写 `scripts/check-docs.sh`——容易遗漏断链或私有路径残留。
- **若错返工后果**：极低（纯脚本与文档检查）。

### D-06：`main` 分支直出与远端三平台 CI 非交互闭环策略
- **结论**：严格按任务特定说明第 2 条执行：`M-01` 本机全绿提交；`M-02` 在本机 `bash scripts/ci.sh` 全绿后 `git push origin main` 触发首轮三平台 200 轮压力 CI 实测（按 `HEAD_SHA` 轮询获取 `RUN_ID` 并运行 `gh run watch "$RUN_ID" --exit-status`，如有 Windows/Linux 报错用 `gh run view "$RUN_ID" --log-failed` 当步修复直至全绿）；`M-03` 完成文档与干净克隆端到端实测后推送最终代码检查点至 `origin main`，再次按最终 `HEAD_SHA` 轮询 `gh run watch "$RUN_ID" --exit-status` 确认三平台 100% 绿色通过，最后将完整实测运行 ID、指标与支持矩阵归档进 `docs/app-facade-and-acceptance/` 终态记录并推送 `origin main`。
- **理由**：`M-02` 提前在 `windows-latest` / `ubuntu-latest` 实测 200 轮压力与 `psapi.lib` / `/proc/self/statm`，避免所有跨平台风险堆积到最后一个里程碑。
- **证据位置**：`docs/prism/prism.md`「各项共同约定」与 Q-08 正文。
- **被否替代方案**：等到 `M-03` 才第一次推送触发 Windows CI——容易在收尾阶段爆发 MSVC 或 `windows-latest` 内存/耗时问题导致返工。
- **若错返工后果**：低。

## 4. 风险清单

| 编号 | 不确定的量 | 依赖它的决定 | 消除方式与分支 | 状态 |
|---|---|---|---|---|
| **R-01** | 基线 `main` 测试状态、单向包依赖与 `src/app/` 泄漏公开符号清单 | `D-01`、`D-02` | `d=0` 运行 `bash scripts/ci.sh` 与 E1/E3 静态审计：基线 `21s` 全绿，确认 4 个 `ViewCtx` 内部钩子仅在 `src/app/` 内调用，已消除 | `已退休`（`d=0`，`evidence/d0/e1`、`e3`） |
| **R-02** | `100,000` 行 `APP_KIND_WORKSPACE` 单轮耗时与原生内存稳态行为 | `D-03`、`D-04` | `d=0` 运行 E2 探针：测得 C11 `4.49 ms/round`（200 轮 `< 1s`）、MoonBit `src/app` 25 测在 `native/js/wasm-gc` 仅 `0.21s–0.43s`，同时暴露 `+2,317.2 KB/round` 强引用环泄漏，已转化为结构性修复 `D-03` | `已退休`（`d=0`，`evidence/d0/e2`、`e3`） |
| **R-03** | 实施 `D-03` 后，200 轮 `APP_KIND_WORKSPACE` 稳态 RSS 漂移是否确实归零（是否存在隐藏在 `@delta`/`@layout`/`@locus` 消费方式或 `src/app/` 其它处的第二条 RC 环） | `D-03`、`D-04` | 在 `M-01.1` 先修复 `workspace.mbt` + `src/virtual/` + `src/widgets/` 后即刻用 C11 200 轮 RSS 探针实测；若仍存在 `> 64 KB/round` 漂移，按模块二分（`VirtualTable` / `VirtualTree` / `SplitPane` / `TextEditorView` / `MenuBar` / `A11yTree`）定位并当步消除 | `已退休`（`cycle 2`，干净克隆 200 轮基础+交互 C11 RSS `drift=0.00MB` / `slope=0.00KB/r`，`alloc==rel`，`runtime_clean=1`） |
| **R-04** | `src/moon.pkg` 在 `for "test"` 段导入 `"fluxionlab/prism/app"` 供 `README.mbt.md` `mbt check` 使用时，`moon info` 是否保持 `src/pkg.generated.mbti` 仅含 `version()` 且三后端均通过 | `D-01`、`D-05` | 在 `M-01.1`（或 `M-03.1` 前置验证）实测 `bash scripts/update-mbti.sh` 与 `bash scripts/ci.sh`；若 `moon info` 受影响，分支改为在 `src/app/facade_test.mbt` 承载 `@app` 示例、`README.mbt.md` 的 `mbt check` 仅测 `@prism.version()` 并引用经测试验证的示例源码 | `已退休`（`cycle 2`，干净克隆 `update-mbti.sh` 零漂移，`src/pkg.generated.mbti` 仅保留 `pub fn version() -> String`，三后端与 `ci.sh` 全绿） |
| **R-05** | 四层 200 轮全栈压力（特别是同构 `js`/`wasm-gc` 与 `windows-latest` WARP + `GetProcessMemoryInfo` + `psapi.lib`）的耗时、MSVC `-W4 -WX` 编译与 RSS 稳态门槛 | `D-04`、`D-06` | 在 `M-02.1` 实测三后端耗时（若 `js`/`wasm-gc` 超 `45s` 则优化 100k 行初始化分配但不减轮次与行数）并推送 `origin main` 跑完 `ubuntu-latest`/`macos-latest`/`windows-latest` 全绿；若 `windows-latest` 报编译或 RSS 阈值误差，按 `gh run view --log-failed` 当步修正 | `已退休`（`cycle 3`，三后端 200 轮 `6.3s`/`6.7s`/`2.9s` 远低于 `45s`，三平台 CI `RUN_ID=49674383166` 全绿，C11/macOS/Windows 均满足全资源归零与 OS 级 RSS/PrivateUsage 稳态门槛） |
| **R-06** | 独立干净克隆上按 `README.mbt.md` 零手工修补完成自定义业务根替换、`moon build --target native --release` 符号表核对、C11/macOS 实测以及最终 `HEAD_SHA` 三平台 CI 全绿归档 | `D-02`、`D-05`、`D-06` | 在 `M-03.1` 实际执行 `bash scripts/check-docs.sh`、`bash scripts/verify-clean-clone.sh`（于 `_build/` 临时克隆）及最终 `HEAD_SHA` 的 `gh run watch "$RUN_ID" --exit-status`，全部退出码 `0` 后退休 | `开放`（`M-03` 退休） |

## 5. 验收契约

### 契约 C1（对应核心目标 1：正交公开应用门面与可替换业务根构建规范）
- **类别**：A 类（静态接口检查 + 三后端测试 + 干净克隆端到端自动化脚本）
- **适用条件、应有结果与结束依据**：适用于本仓库全部 `src/**/moon.pkg`、`src/**/pkg.generated.mbti`、`src/spine_native/app_entry.mbt` 与 `README.mbt.md`。要求：① `src/pkg.generated.mbti` 仅导出 `pub fn version() -> String` 且 `src/moon.pkg` 无任何 native 依赖；② `src/app/pkg.generated.mbti` 无 4 个内部测试钩子且无内部 wire 字节偏移常量，同时覆盖桌面应用/窗口/构建器/焦点/编辑器/虚拟列表/菜单/拖放/无障碍正交 API；③ `scripts/verify-clean-clone.sh` 在独立临时克隆上按文档步骤零手工修补通过 `ensure-deps.sh`、`ci.sh`、替换自定义业务根、`moon build --target native --release` 符号表核对（`moonbit_init == 1` + 全部 `#export_name` 含 `prism_window_create_app`）、C11 往返与本机 macOS 原生启动交互像素回读。全部断言退出码 `0` 即结束。
- **人口权威来源**：仓库内全部 `src/**/moon.pkg`、`src/**/pkg.generated.mbti`、`src/spine_native/spine_native.mbt` 中全部 `#export_name` 符号及 `moon build --target native --release --output-json` 产出的真实静态归档符号表。
- **信任基**：MoonBit `moonc v1.0.0-rc2`、`nm -g` / MSVC `dumpbin -symbols`、Apple Clang / AppKit / CoreText、仓库既有 `scripts/ci.sh` 与 `scripts/test-native-hosts.sh`。
- **未知即失败**：存在未识别的公开符号泄漏、归档缺失任一 `#export_name`、`moonbit_init != 1` 或干净克隆步骤任一命令非零退出即判失败。
- **残余容忍**：`0`（抄录自 Task「价值判断」）。
- **资格化方式**：正向验证（门面收口 + 自定义根替换全绿）与负向验证（确认被降级的 4 个 `ViewCtx` 钩子不再出现于 `src/app/pkg.generated.mbti`、非法 `app_kind` / 空句柄被拒绝、重复 `moonbit_init` 会被符号校验脚本拒绝）。
- **立项真实切片运行（`d=0`，`evidence/d0/e1_baseline_ci_and_symbols.txt`、`e3_docs_audit_and_cycle_leak.txt`）**：
  - 扫描全部 `10` 个包清单与接口文件：包依赖拓扑无环 `10/10` 通过；`src/pkg.generated.mbti` 极简 `1/1` 通过；`src/app/pkg.generated.mbti` 检出 `4` 个待收口泄漏钩子（`on_clear_last_node`、`on_visual_only_trigger`、`on_probe_step`、`on_workspace_action`）与 `0` 个 wire 偏移泄漏；归档符号 `moonbit_init = 1` 通过、缺 `prism_window_create_app`（待 `M-01` 新增）。
  - 单位成本：全量 `bash scripts/ci.sh` `21.0s`；静态包/符号审计 `< 0.5s`（`10` 个包中位 `< 0.05s/包`）。

### 契约 C2（对应核心目标 2：200 轮全栈增量与零泄漏长稳压力闭环）
- **类别**：A 类（四层自动化压力回归 + 分层增量指标 + 全原生对象与 RSS 稳态断言）
- **适用条件、应有结果与结束依据**：适用于同构 `VirtualHost`（`native`/`js`/`wasm-gc`）、C11（`ubuntu-latest`/`macos-latest`）、macOS 原生宿主（本机 + `macos-latest`）与 Windows 原生宿主（`windows-latest`）。四层均须连续执行 `>= 200` 轮完整 8 阶段全栈循环，输出并断言 5 类分层增量指标（布局缓存命中率 `> 0`、稳态光标闪烁 4K 微脏区 `< 1000 px²` 且 `text_measure_calls == 0`、场景重算节点数有界、协议字节数记录、原生塑形 alloc==release），循环结束后全部 MoonBit 诊断 `is_clean()`/`is_strictly_clean()`、全部原生对象账本严格 `== 0`（含 macOS `CFGetRetainCount` 零异常、Windows COM/DW/UIA/HMENU/HACCEL/IDropTarget 全 `0`），且 OS 级实测进程常驻内存（macOS `mach_task_basic_info.resident_size`、Linux `/proc/self/statm`、Windows `GetProcessMemoryInfo.PrivateUsage`）在 `25..200` 轮稳态区间无单调线性增长泄漏。
- **人口权威来源**：四层压力回归套件全部 `>= 200` 轮实测样本、`SessionDiagnostics`、C11/macOS/Windows 全局原子资源账本与 OS 内核进程内存 API。
- **信任基**：MoonBit 运行时与上游 `@delta`/`@layout`/`@locus` 诊断 API、macOS `mach_task_basic_info` & `CFGetRetainCount`、Linux `/proc/self/statm`、Windows `GetProcessMemoryInfo` & MSVC/CI 运行器。
- **未知即失败**：任一层未执行完整 `>= 200` 轮、缺失任一分层指标或 RSS 采样失败（返回 `0`）、任一资源计数 `!= 0` 或稳态斜率超阈值均判失败。
- **残余容忍**：`0`（抄录自 Task「价值判断」）。
- **资格化方式**：以 `d=0` E2 暴露的真实 `+2,317.2 KB/round` 泄漏作为天然负例验证 RSS 稳态检测能可靠拒绝真实内存泄漏；修复 `D-03` 后在同一探针及四层 200 轮套件上正向全绿通过。
- **立项真实切片运行（`d=0`，`evidence/d0/e2_workspace_perf_and_rss_probe.txt`）**：
  - 真实切片运行 `3` 类业务根（`APP_KIND_COUNTER` 200 轮、`APP_KIND_DPI_SEAM_TEST` 200 轮、`APP_KIND_WORKSPACE` 100 轮，合计 `500` 轮采样）：`COUNTER` 通过（`+0.2 KB/round`）、`DPI_SEAM` 通过（`+0.0 KB/round`）、`WORKSPACE` **失败（检出真实泄漏 `+2,317.2 KB/round`，证明 RSS 判定器具备真实拒错能力）**；未知 `0`。
  - 单位成本：C11 `APP_KIND_WORKSPACE` 实测 `4.49 ms/round`（`50` 轮中位约 `4.5 ms/round`，200 轮预计 `~1–3s`）；MoonBit `src/app` 25 测三后端分别 `0.21s`（native）、`0.43s`（js）、`0.23s`（wasm-gc）。

### 契约 C3（对应核心目标 3：跨平台工程文档同步、全仓一致性与三平台最终 CI 归档）
- **类别**：A 类（文档一致性机检 + 全仓门禁 + 最终 `HEAD_SHA` 三平台 CI 运行结论）
- **适用条件、应有结果与结束依据**：适用于 `README.mbt.md`、`AGENTS.md`、`docs/agent-project-profile.md`、`docs/desktop-architecture-overview.md`、全仓 `src/**/pkg.generated.mbti`、`.deps/{delta,layout,locus}` 以及 `origin main` 最终代码提交。要求 `bash scripts/check-docs.sh` 退出码 `0`（0 坏链、0 硬编码私有路径、0 骨架残留）、`bash scripts/ci.sh` 退出码 `0`（0 警告、0 `.mbti` 漂移、0 上游污染、0 未跟踪生成物）、且匹配最终代码 `HEAD_SHA` 的 GitHub Actions `ubuntu-latest`/`macos-latest`/`windows-latest` 三平台作业全部 `conclusion == "success"` 并归档运行 ID 与实测支持矩阵。
- **人口权威来源**：上述 4 份工程文档内全部相对 Markdown 链接、全仓（排除 `docs/prism/` 与 `docs/<slug>/` 任务运行目录及测试字面量）全部源码/脚本/文档文件、全仓 `src/**/pkg.generated.mbti` 与 GitHub Actions `ci.yml` 三平台矩阵。
- **信任基**：Node.js 链接与文本校验脚本、`git diff`/`git status`、`scripts/ci.sh`、GitHub Actions 官方运行记录（`gh run view`）。
- **未知即失败**：任一链接无法解析、检出开发机私有路径、CI 任一平台未完成或非 `success` 均判失败。
- **残余容忍**：`0`（抄录自 Task「价值判断」）。
- **资格化方式**：正向运行 `scripts/check-docs.sh` 与 `scripts/ci.sh`；在 `d=0` E1/E3 已用当前文档验证能精确检出 `2` 处过时骨架声明（负例命中），更新后归零通过。
- **立项真实切片运行（`d=0`，`evidence/d0/e1_baseline_ci_and_symbols.txt`、`e3_docs_audit_and_cycle_leak.txt`）**：
  - 扫描 `4` 份核心工程文档共 `18` 条相对链接：`18/18` 有效、`0` 坏链；私有路径扫描 `0` 违规（仅 `src/shell/shell_test.mbt` 5 处 `C:/Users/测试/...` 规范化单测字面量）；过时骨架声明检出 `2` 处（`README.mbt.md:5`、`docs/agent-project-profile.md:7`，待 `M-03` 归零）。
  - 单位成本：文档链接与私有路径全仓审计 `< 0.5s`（`18` 条链接中位 `< 0.02s/条`）。

## 6. 圈计划

| 里程碑 | 状态 | 前置 | 覆盖 Task 要求 | 退休风险 | 进度量与预计结束圈 |
|---|---|---|---|---|---|
| **M-01**：门面收口、结构性 RC 环消漏与可替换业务根竖切 | `已完成` | 无 | `R1`、`R2`（消漏基座）、`R5` | `R-03`、`R-04` | `未达成的编号要求项(down)`：`6 -> 5`（实测 `cycle 2` 完成） |
| **M-02**：四层 200+ 轮全栈长稳压力回归与三平台 CI 实测 | `已完成` | `M-01` | `R2`、`R5`、`R6`（预验） | `R-05` | `未达成的编号要求项(down)`：`5 -> 4`（实测 `cycle 3` 完成） |
| **M-03**：跨平台工程文档、干净克隆端到端核验与最终三平台 CI 归档 | `待审` | `M-02` | `R3`、`R4`、`R5`、`R6` | `R-06` | `未达成的编号要求项(down)`：`4 -> 0`（预计 `cycle 4–5`） |

### 里程碑详情与初始步划分

#### M-01：门面收口、结构性 RC 环消漏与可替换业务根竖切（第一里程碑 / 最高风险竖切）
- **可观察结果**：
  1. **RC 环结构性消漏落地（先红后绿）**：`src/app/workspace.mbt` 与 `src/virtual/`、`src/widgets/` 清除全部跨作用域闭包/Ref 强引用环与大缓冲保留；200 轮 `APP_KIND_WORKSPACE` C11 RSS 稳态漂移从基线 `+2,317.2 KB/round` 降至 `< 64 KB/round`（接近 `0`）。
  2. **公开门面收口**：`src/pkg.generated.mbti` 仅保留 `pub fn version() -> String`；`src/app/pkg.generated.mbti` 移除 4 个泄漏内部测试钩子（`on_clear_last_node`、`on_visual_only_trigger`、`on_probe_step`、`on_workspace_action`）且零 wire 字节偏移泄漏；新增 `src/app/facade.mbt` 正交桌面应用门面与跨子系统构建器及三后端单测（`src/app/facade_test.mbt`）。
  3. **可替换业务根原生入口**：新增 `src/spine_native/app_entry.mbt`（`custom_app_root`）与 `#export_name("prism_window_create_app")` / `PRISM_APP_KIND_CUSTOM = 100`，同步扩展 `spine_abi.h` 与 `platforms/shared/prism_spine_bridge.{h,c}`，并在 C11 与 macOS 宿主测试中验证自定义根入口可用、归档 `moonbit_init == 1`；同步验证 `src/moon.pkg` `for "test"` 导入 `@app` 对 `src/pkg.generated.mbti` 零污染（退休 `R-04`）。
- **验收命令**：`bash scripts/update-mbti.sh && git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti'`、`bash scripts/ci.sh`、以及 `M-01` RSS 200 轮消漏对照验证与 `.mbti` 泄漏符号检查。
- **进度量反映不了的完成条件**：`src/app/` 公开 API 正交可读性、零内部测试桩/字节偏移泄漏及 `src/virtual`/`src/widgets` 全组件清理普查（由验收者对照 `src/app/pkg.generated.mbti` 与代码核验）。
- **初始步划分**：
  - **步 `M-01.1`**：一次性完成 `D-03` 结构性 RC 环修复与 200 轮 RSS 消漏实证 + `D-01` `src/app/` 公开门面收口与 `facade.mbt`/`facade_test.mbt` + `D-02` `src/spine_native/app_entry.mbt` 与 `prism_window_create_app` / `PRISM_APP_KIND_CUSTOM` 桥接测试 + `R-04` 验证，更新 `.mbti` 并通过全量 `bash scripts/ci.sh` 后标 `M-01` 为 `待审`。

#### M-02：四层 200+ 轮全栈长稳压力回归与三平台 CI 实测
- **可观察结果**：
  1. 新增同构三后端 200 轮全栈长稳测试 `src/app/endurance_stress_test.mbt`（覆盖完整 8 阶段循环、5 类分层增量指标与 `is_all_strictly_clean()`），在 `native`/`js`/`wasm-gc` 三后端全部通过且单后端耗时合理。
  2. 在 `platforms/shared/test_c11_roundtrip.c`、`platforms/macos/test_macos_host.m`（含 `prism_macos_text.m` 的 `CFGetRetainCount` 零异常校验）与 `platforms/windows/test_windows_host.cpp`（含 `GetProcessMemoryInfo` 与 `psapi.lib`）均落地 `>= 200` 轮完整 8 阶段全栈长稳压力回归，打印并断言 5 类分层增量指标、全原生资源账本严格 `== 0` 及 OS 级 RSS/PrivateUsage 稳态无单调线性增长泄漏；同步强化 `scripts/test-native-hosts.sh` 静态与运行时输出断言。
  3. 本机 `bash scripts/ci.sh` 零警告全绿后 `git push origin main`，按 `HEAD_SHA` 轮询获取 `RUN_ID` 并运行 `gh run watch "$RUN_ID" --exit-status`，确认 `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台作业全部通过且日志包含三端 200 轮压力与零泄漏实测数据。
- **验收命令**：`bash scripts/ci.sh` + `gh run view "$RUN_ID"`（核实三平台全绿日志及 200 轮分层增量指标与 RSS 稳态输出）。
- **进度量反映不了的完成条件**：三平台远端 CI 日志中实际执行满 `200` 轮且 `ct_retain_anomalies=0` / `dw_live=0` / `uia_live=0` / `hmenu_live=0` / `haccel_live=0` / `drop_target_live=0` / 稳态 RSS 达标（验收者亲自用 `gh run view` 核对原始日志）。
- **初始步划分**：
  - **步 `M-02.1`**：实现四层（同构三后端 + C11 + macOS + Windows）200+ 轮全栈长稳压力与 OS 级 RSS/retain-count 校验及 `scripts/test-native-hosts.sh` 更新，本地 `bash scripts/ci.sh` 全绿并推送 `origin main`，监视 `gh run watch "$RUN_ID" --exit-status` 至三平台全绿（若 Windows/Linux CI 报错则当步修复重推至全绿），归档实测日志并标 `M-02` 为 `待审`。

#### M-03：跨平台工程文档、干净克隆端到端核验与最终三平台 CI 归档
- **可观察结果**：
  1. 同步更新 `README.mbt.md`（含三后端可运行的 `mbt check` 门面示例、快速开始、可替换业务根发布归档与符号表核验规范、实测三平台支持矩阵）、`docs/agent-project-profile.md` 与 `docs/desktop-architecture-overview.md`。
  2. 新增 `scripts/check-docs.sh`（断链、私有路径、过时骨架文案与公开接口门禁）与 `scripts/verify-clean-clone.sh`（独立临时克隆零手工修补端到端核验：执行 `ensure-deps.sh`、`ci.sh`、替换 `src/spine_native/app_entry.mbt` 为独立自定义根、`moon build --target native --release` 符号表核对、C11 往返与本机 macOS 原生启动交互像素回读）。
  3. 本机全绿通过 `bash scripts/ci.sh`、`bash scripts/check-docs.sh` 与 `bash scripts/verify-clean-clone.sh` 后推送最终代码检查点至 `origin main`，按最终 `HEAD_SHA` 轮询获取 `RUN_ID` 并通过 `gh run watch "$RUN_ID" --exit-status` 确认 `ubuntu-latest`、`macos-latest`、`windows-latest` 100% 绿色通过，产出完整可复核的三平台实测证据矩阵。
- **验收命令**：`bash scripts/ci.sh`、`bash scripts/check-docs.sh`、`bash scripts/verify-clean-clone.sh`、`gh run view "$RUN_ID"`（最终 `HEAD_SHA` 三平台全绿核验）。
- **进度量反映不了的完成条件**：干净克隆验收全程无任何手工修补、文档声称的每个命令与实测数据均与真实日志 100% 对应、三上游 `.deps/*` 零污染。
- **初始步划分**：
  - **步 `M-03.1`**：更新 3 份跨平台工程文档、新增 `scripts/check-docs.sh` 与 `scripts/verify-clean-clone.sh`、执行本地全量门禁与干净克隆端到端实测、推送最终代码检查点至 `origin main` 并等待 `gh run watch "$RUN_ID" --exit-status` 确认三平台 100% 全绿、归档完整证据矩阵并标 `M-03` 为 `待审`。

## 7. 估算与硬预算

- **单位成本依据（来自前序任务 `Q-07` `docs/native-menus-and-dnd/retro.md` 实测值）**：
  - 工作者纯开发步中位墙钟：`13m`（含远端 CI 排队与运行中位 `14m`）；
  - 独立验收者每圈中位墙钟：`3m`（含 `_build/` 干净克隆 + `ci.sh` + 远端 CI 日志核对）；
  - 历史复评频率：`0 / 5 = 0.0`。
- **预计总圈数 `C = 5`**：
  - `M-01`：核心步 `M-01.1`（预计 `1` 圈 + `0–1` 圈余量，约 `15–25m`）；
  - `M-02`：核心步 `M-02.1`（含跨平台 200 轮压力实现与 `windows-latest` 实测，预计 `1–2` 圈，约 `25–40m`）；
  - `M-03`：核心步 `M-03.1`（文档、干净克隆自动化与最终 `HEAD_SHA` 三平台 CI，预计 `1` 圈，约 `15–25m`）；
  - 合计预计 `3–5` 圈（取 `C = 5`），预计总活动墙钟 `1.2–1.8h`；下一次核对点：`cycle 1` 验收后按实测步耗时校准。
- **用户硬预算（与估算分开，不随估算上调）**：
  - 外部付费验证上限：**`0 美元`**（来源：Task「价值判断」与队列「各项共同约定」）；
  - 已用量：**`0 美元`**（仅使用本机工具链与仓库 GitHub Actions 标准免费运行器）。
