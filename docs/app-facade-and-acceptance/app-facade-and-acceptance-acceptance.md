# 验收记录：`app-facade-and-acceptance`（Q-08）

## 未闭合缺陷

无（首次立项评审 `d=0` 通过，尚未进入实现圈）。

## 根因与范围

- 立项期基线实证（`evidence/d0/e2_workspace_perf_and_rss_probe.txt`、`e3_docs_audit_and_cycle_leak.txt`）已确认前置既有内存泄漏根因：`APP_KIND_WORKSPACE`（100,000 行）存在 MoonBit Native Perceus 强引用环与 100k 哈希桶残留（`+2,317.2 KB/round`），由 `M-01.1` 按 `D-03` 结构性消除并用 200 轮 RSS 探针先红后绿验证。
- 独立评审 `d=0` 登记 4 条非阻塞注意事项（`N-01..N-04`，见 `app-facade-and-acceptance-review.md`）供各对应里程碑实现时避坑，不构成阻塞缺陷。

## 下一步要达成的结果

- **目标步**：`M-01.1`（里程碑 `M-01`：门面收口、结构性 RC 环消漏与可替换业务根竖切；目标状态：完成后标 `M-01` 为 `待审`）。
- **必须成立的不变量与完成条件**：
  1. **结构性 RC 环消漏与 `R-03` 退休**：`src/app/workspace.mbt`、`src/virtual/`（`VirtualList` / `VirtualTable` / `VirtualTree`）与 `src/widgets/`（所有持有用户回调的组件）在 `on_cleanup` 中彻底断开闭包/引用环并释放大型集合缓冲；以 C11 200 轮 `APP_KIND_WORKSPACE`（100,000 行）RSS 探针复测（与 `e2` 负例 `+2,317.2 KB/round` 形成先红后绿对照），稳态区间（第 `25..200` 轮）RSS 漂移 `< 32 MB`、线性斜率 `< 64 KB/round` 且 `runtime_clean=1`、全原生资源账本归零。
  2. **根包极简与 `src/app/` 正交公开门面收口（`R1`、`R-04` 退休）**：
     - `src/pkg.generated.mbti` 仅暴露 `pub fn version() -> String` 且 `src/moon.pkg` 无任何 native 依赖（同步验证 `src/moon.pkg` `for "test"` 导入 `"fluxionlab/prism/app"` 是否保持 `src/pkg.generated.mbti` 零变化且三后端全绿；若受影响则按 `R-04` 预设分支执行并记录）；
     - `src/app/pkg.generated.mbti` 移除 4 个内部测试钩子（`ViewCtx::on_clear_last_node`、`on_visual_only_trigger`、`on_probe_step`、`on_workspace_action`）且零 wire 字节偏移常量泄漏；
     - 提供 `src/app/facade.mbt` 正交公开门面与跨子系统构建器（`WindowConfig`、`DesktopApp`、自定义业务根注册/挂载、`box`/`text`/`static_text`/`button`、`split_pane`、`scroll_view`、`text_editor`、`virtual_list`、`virtual_table`、`virtual_tree`、`drop_zone`、焦点环/陷阱/快捷键、菜单栏、无障碍，兼顾 `N-01`），并由 `src/app/facade_test.mbt` 在 `native`/`js`/`wasm-gc` 三后端全部通过。
  3. **可替换自定义业务根原生入口与单归档桥接实测（`D-02`）**：
     - 新增 `src/spine_native/app_entry.mbt`（单一可替换 `custom_app_root`）、导出 `#export_name("prism_window_create_app")` 并在 `prism_window_create` / `src/spine_native/spine_abi.h` / `platforms/shared/prism_spine_bridge.{h,c}` 接入 `PRISM_APP_KIND_CUSTOM = 100` 与 `prism_bridge_window_create_app(...)`；
     - `moon build --target native --release` 单一归档满足 `moonbit_init == 1` 且包含 `prism_window_create_app` 与全部既有 `#export_name` 符号；C11 与 macOS 原生宿主测试验证自定义根入口挂载、交互与销毁清零（不破坏内置 `0..4` 回归）。
  4. **接口、格式、门禁与上游零污染（`R5`）**：经 `moon fmt ./src README.mbt.md` 与 `bash scripts/update-mbti.sh` 更新并核对全部 `pkg.generated.mbti`，全量 `bash scripts/ci.sh` 零警告通过，`.deps/{delta,layout,locus}` 零污染，并留下清晰检查点提交与 `evidence/cycle-1/` 证据。
- **输入范围与判定标准**：覆盖本仓全部 `src/**/moon.pkg` 与 `src/**/pkg.generated.mbti`、`src/virtual/` 与 `src/widgets/` 全部持有用户回调的结构体、`APP_KIND_WORKSPACE` 200 轮 C11 RSS 探针、三后端 `moon check`/`moon test` 与 C11/macOS 真实宿主往返。
- **下一圈可二元判定的预期**：
  1. `M-01.1` 产出先红后绿 200 轮 `APP_KIND_WORKSPACE` C11 RSS 实测证据，稳态斜率 `< 64 KB/round` 且 `runtime_clean=1`（`R-03` 可退休）。
  2. `src/pkg.generated.mbti` 仅保留 `pub fn version() -> String`、`src/app/pkg.generated.mbti` 不再包含 4 个内部 `ViewCtx::on_*` 钩子且具备完整正交门面与三后端单测通过（`R-04` 可退休）。
  3. `spine_native` release 归档存在恰好 1 个 `moonbit_init` 与 `prism_window_create_app` 导出符号，且全量 `bash scripts/ci.sh` 零警告全绿、`M-01` 标记为 `待审`。
- **预计投入**：`15–25m`（参考 `Q-07` 纯开发步中位 `13m`，本步包含结构性 RC 消漏普查 + 门面与原生入口收口）。

## 门禁

- **当前应红（修复前对照）**：`evidence/d0/e2_workspace_perf_and_rss_probe.txt`（`APP_KIND_WORKSPACE` RSS `+2,317.2 KB/round`）；`grep -E 'on_(clear_last_node|probe_step|visual_only_trigger|workspace_action)' src/app/pkg.generated.mbti` 当前命中 4 行；`nm -g` 当前无 `prism_window_create_app`。
- **本步完成应绿**：
  - `APP_KIND_WORKSPACE` 200 轮 C11 RSS 探针稳态漂移 `< 32 MB`、斜率 `< 64 KB/round`、`runtime_clean=1`；
  - `grep -E 'on_(clear_last_node|probe_step|visual_only_trigger|workspace_action)' src/app/pkg.generated.mbti` 返回空（0 命中）；
  - `src/pkg.generated.mbti` 仅含 `pub fn version() -> String`；
  - `nm -g _build/native/release/build/fluxionlab/prism/spine_native/spine_native.a` 含恰好 1 个 `moonbit_init` 与 `prism_window_create_app`；
  - `bash scripts/update-mbti.sh && git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti'`；
  - `bash scripts/ci.sh` 零警告全绿且 `.deps/{delta,layout,locus}` 零污染。
- **不得退化**：全部既有 `163` Native / `160` JS / `160` Wasm-GC 单测、C11 `27` 项、macOS `31` 项与 Windows 静态边界检查（`WINDOWS_STATIC_OK`）。

## 工作者提案

- **检查点代码提交**：`f4687c4db44bfe4ac50c1741c8f7a464a5cd9117`（`f4687c4`，`feat(app,spine_native): close public facade, eliminate RC cycles, and add replaceable custom root entry (M-01.1)`）；已将设计文档 Section 6 中 `M-01` 状态标为 `待审`。
- **本步完成了什么**：
  1. **D-03 结构性 RC 环消漏与 `R-03` 先红后绿实证**：
     - 普查范围：全量核查 `src/virtual/`（`VirtualList`、`VirtualTable`、`VirtualTree`）、`src/widgets/`（`SplitPane`、`ScrollView`、`OverlayLayer`、`Popover`、`ContextMenu`、`Tooltip`、`CursorRegistry`）及 `src/app/`（`workspace.mbt`、`roots.mbt`、`session.mbt`、`blueprint.mbt`、`desktop_runtime.mbt`）中所有持有用户回调闭包、跨组件 `Ref` 或大型 `Map`/`Array` 的结构体与 `on_cleanup` 钩子；排除无回调字段的纯数据/状态句柄（如 `FenwickHeights`、`CursorRegistry` 仅存 ID/枚举无闭包）。
     - 修复内容：`VirtualList` 将 `key_of`/`estimate_height`/`render_row`/`on_error` 改为可变 `Option` 并在 `list_scope.on_cleanup` 全部置 `None` 且将 `key_to_index`/`mounted_rows`/`pinned_keys`/`pending_item_updates` 替换为 `Map([])`（释放 100k 哈希桶，同期 `apply_clear` 同步替换为 `Map([])`）；`VirtualTable` 与 `VirtualTree` 在各自 `on_cleanup` 中清空并替换大型 `Map`/`Array` 及回调字段；`SplitPane`/`ScrollView`/`Popover`/`ContextMenu`/`Tooltip` 全部将私有回调字段改为可变并在 `scope.on_cleanup` 置 `None`；`src/app/workspace.mbt` 在 `root_owner.on_cleanup` 将全部 14 个 `Ref` 置 `None` 并调用 `table_items.clear()`；`src/app/roots.mbt` 在 `body_owner.on_cleanup` 将 3 个 scope `Ref` 置 `None`。
     - 先红后绿证据：修复前 `evidence/d0/e2_workspace_perf_and_rss_probe.txt` 实测 `APP_KIND_WORKSPACE(100k)` 100 轮 RSS 从 `3.70 MB` 线性上升至 `233.53 MB`（`+2,317.2 KB/round`）；修复后在最终归档上实测 `evidence/cycle-1/rss_probe_after_d03.txt` 连续 200 轮 `APP_KIND_WORKSPACE(100k)`：`r0=2.59 MB`、`r25=16.80 MB`、`r50=16.80 MB`、`r100=16.80 MB`、`r150=16.80 MB`、`r200=16.80 MB`，稳态区间（`25..200` 轮）**`drift_25_200=0.00 MB`、`slope=0.00 KB/round`**，`active_windows=0`、`runtime_clean=1`、`text_live=0`、`alloc=13400`、`phys_rel=13400`、`viol=0`。
  2. **D-01 根包极简（`R-04`）与 `src/app/` 正交公开门面收口（`R1`）**：
     - 在 `src/moon.pkg` 的 `for "test"` 段新增 `"fluxionlab/prism/app"` 并在 `src/prism_test.mbt` 新增 `@app.DesktopApp` 烟测；`bash scripts/update-mbti.sh` 证实 `src/pkg.generated.mbti` 零变动（仍仅暴露 `pub fn version() -> String`）且 `native`/`js`/`wasm-gc` 三后端 `--deny-warn` 全绿，验证 `R-04` 成立。
     - 将 `src/app/blueprint.mbt` 中 4 个内部测试钩子（`ViewCtx::on_clear_last_node`、`on_visual_only_trigger`、`on_probe_step`、`on_workspace_action`）降级为包内私有；核查 `src/app/pkg.generated.mbti` 零测试钩子与零 wire 字节偏移常量泄漏（`leaked_hooks_count=0`、`wire_offset_leaks=0`）。
     - 在 `src/app/desktop_runtime.mbt` 为 `DesktopRuntime` 与 `MultiWindowVirtualHost` 补充 `register_root`/`unregister_root`/`has_root` 自定义业务根注册表（采纳 `N-01`）；新增 `src/app/facade.mbt`（`APP_KIND_CUSTOM=100`、`WindowConfig`、`DesktopApp`、`ViewCtx::{child_ctx, register_focus_node, register_shortcut, push_focus_trap, set_menu_bar}`、`menu_bar`、`split_pane`、`scroll_view`、`text_editor`/`MountedTextEditor`、`virtual_list`、`virtual_table`、`virtual_tree`、`drop_zone`/`MountedDropZone`，其中 `drop_zone` 默认设置透明背景确保开箱可命中）及三后端单测 `src/app/facade_test.mbt`。
  3. **D-02 可替换自定义业务根原生入口与桥接实测**：
     - 新增 `src/spine_native/app_entry.mbt`（`custom_app_root` 默认挂载 `@app.workspace_app_root`）；在 `src/spine_native/spine_native.mbt` 新增 `#export_name("prism_window_create_app")` 并在 `prism_window_create` 中支持 `APP_KIND_CUSTOM=100`；同步更新 `src/spine_native/spine_abi.h`（`PRISM_APP_KIND_CUSTOM 100`）、`platforms/shared/prism_spine_bridge.{h,c}`（`prism_bridge_window_create_app`）、`platforms/macos/prism_macos_host.m` 与 `platforms/windows/prism_windows_host.cpp`（`PRISM_APP_KIND_CUSTOM` 路由至 `prism_bridge_window_create_app`）；更新 `scripts/test-native-hosts.sh` 校验归档中导出 `prism_window_create_app`。
     - 在 `platforms/shared/test_c11_roundtrip.c` 新增 `test_custom_app_root_entry_and_boundaries`（覆盖 `prism_bridge_window_create_app`、`PRISM_APP_KIND_CUSTOM`、NULL/非法 `app_kind` 拒绝与严清理，`tests=28`），在 `platforms/macos/test_macos_host.m` 新增 `test_custom_app_root_entry_macos`（覆盖真 macOS 宿主创建、像素回读、滚动交互与清零，`tests=32`）。
  4. **R5 接口、格式、门禁与上游零污染**：`moon fmt ./src README.mbt.md`、`bash scripts/update-mbti.sh` 与全量 `bash scripts/ci.sh` 零警告通过（Native `167/167`、JS `164/164`、Wasm-GC `164/164`、C11 `tests=28`、macOS `tests=32`、`WINDOWS_STATIC_OK`、release 归档 `moonbit_init=1` 且 29/29 `#export_name` 符号齐全、`.deps/{delta,layout,locus}` 全 `dirty=0`）。
- **实际投入**：活动墙钟 `15m`（`06:22`–`06:37 +0800`，处于预计 `15–25m` 区间下沿）。
- **对照预期的完成情况**：
  1. 200 轮 `APP_KIND_WORKSPACE` C11 RSS 实测（先红后绿，稳态斜率 `< 64 KB/round` 且 `runtime_clean=1`）：已达成（实测 `0.00 KB/round`、`0.00 MB` 漂移、`runtime_clean=1`，证据 `evidence/cycle-1/rss_probe_after_d03.txt`）。
  2. `src/pkg.generated.mbti` 仅保留 `version()`、`src/app/pkg.generated.mbti` 移除 4 个内部钩子且具备完整正交门面与三后端单测通过：已达成（证据 `evidence/cycle-1/m01_selfcheck.txt`、`ci_full_m01.txt`）。
  3. `spine_native` release 归档含恰好 1 个 `moonbit_init` 与 `prism_window_create_app` 导出符号，全量 `bash scripts/ci.sh` 零警告全绿且 `M-01` 标为 `待审`：已达成（证据 `evidence/cycle-1/ci_full_m01.txt`、`m01_selfcheck.txt`）。
- **进度量的本步值及来源**：建议验收者核验后记 `未达成的编号要求项(down) = 5`（`R1` 已达成，剩余 `R2..R6` 共 `5` 项；同时建议退休风险 `R-03`、`R-04`，风险 `4/6`）。
- **下一步提案及理由**：若验收通过 `M-01`，推进至 `M-02.1`（落地四层 200+ 轮全栈增量与 OS 级 RSS/retain-count 压力回归套件并推送 `origin main` 跑完 `ubuntu-latest`/`macos-latest`/`windows-latest` 三平台 CI 实测，退休 `R-05`）。
- **复评或换量提案**：无（进度量与 `C = 5` 估算均贴合实测）。
- **向主 agent 提过的问题及得到的回答**：无（设计与任务规则已充分回答本步全部技术问题）。
