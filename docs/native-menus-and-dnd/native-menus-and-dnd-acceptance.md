# 验收记录：native-menus-and-dnd

## 未闭合缺陷

无未闭合缺陷（`cycle=1` 独立复验 `M-01.1` 检查点 `6e889ccbfcddaff83ceb5a7a3635f9798891ee4b` **接受**；`M-01` 维持 `开放`，等待 `M-01.2` 完成全部集成与草稿 PR 后标 `待审`）。

## 根因与范围

- **本圈（`cycle=1`，核验 `M-01.1` @ `6e889cc`）独立复验结果**：在 `_build/verify-cycle-1` 干净克隆（显式传入只读上游路径执行 `ensure-deps.sh`，复验后已删除）上全量独立复验通过：
  - `src/shell/moon.pkg` 仅导入 `fluxionlab/delta`、`fluxionlab/locus`、`fluxionlab/prism/focus`、`fluxionlab/prism/wire`（零 `src/app` 或 `*_native` 反向依赖），`R1` 全部验收条件已达成。
  - `moon fmt --check ./src README.mbt.md` 与 `bash scripts/update-mbti.sh` 零漂移；`moon check --deny-warn` 在 `native`/`js`/`wasm-gc` 三后端零警告；`moon test ./src/shell ./src/wire` 在三后端均 `26 passed / 0 failed`。
  - `bash scripts/ci.sh` 全绿（退出码 `0`）：Native `160/160`、JS `157/157`、Wasm-GC `157/157`、C11 `23/23`（`bytes_rc=158/158`、`a11y_live=0`、`runtime_clean=1`）、macOS `27/27`（`bytes_rc=290/290`、`a11y_live=0`、`ct_live=0`、`runtime_clean=1`）、`WINDOWS_STATIC_OK`，只读上游 `.deps/{delta,layout,locus}` 零污染。
- **对抗性审查与非阻塞提示**：逐行核查 `MenuBar` 增量差分/作用域清理/祖先与模态禁用门控、`DropRouter` `@locus.hit_test` 裁剪与 LCA 派发、`normalize_local_paths` 与 `src/wire` `"PRMM"` v1 / `HostEvent 24..28` 对齐与防 OOM 边界，未发现阻塞性实现缺陷或验证缺口。一项非阻塞接口细节供 `M-01.2` 集成注意：`DropRouter::resolve_hit_chain` 当前在 `modal_root` 为 `Some(_)` 时即使 `modal_active == false` 也会按 `modal_root` 过滤；在 `M-01.2` 接入 `AppSession` 时须确保仅在模态激活时传入 `modal_root`（或在 `DropRouter` 内以 `modal_active` 门控 `modal_root`）。

## 下一步要达成的结果

- **目标步**：**`M-01.2`**（里程碑 `M-01` 收口步：集成 `src/app/` 工作台菜单与圆角滚动 `DropDock`、扩展 `src/spine_native/` 与 `platforms/shared/` C11 ABI 及 `prism_menu_tree.{h,c}`、扩充 `test_c11_roundtrip.c` 并开启草稿 PR 确认三平台 CI 全绿，退休 `R-03` 与 `R-06`，完成后将 `M-01` 标为 `待审`）。
- **必须成立的不变量与覆盖范围**：
  1. **`src/app/` 菜单栏与圆角裁剪滚动 `DropDock` 集成（R3、退休 R-03）**：
     - `AppSession`、`DesktopRuntime`、`VirtualHost` 与 `workspace_app_root`（`APP_KIND_WORKSPACE`）完整集成 `src/shell/`（替换 `src/app/session.mbt` 中 `HostEvent 24..28` 的临时无操作分支），并在 `SessionDiagnostics` 中汇总 `shell_clean` 纳入 `is_strictly_clean()`。
     - `APP_KIND_WORKSPACE` 挂载声明式响应式多级应用菜单栏（含 `File`/`View`/`Window` 与二级子菜单 `Export`、分隔线、绑定响应式 `enabled`/`checked` 信号与模态禁用/豁免策略；快捷键避开既有编辑器 `Cmd/Ctrl+A/C/V/Z`），并在左分栏底部划分带 `ClipShape::RoundedRect`（半径 `24px`）的滚动投放容器 `DropDock`（`DropDock` 容器本身不注册为 `DropTarget`；内含接受文件、接受文本与初始滚动隐藏的 3 个投放卡片，顶部卡片矩形须与 `24px` 圆角外裁切区存在真实整数坐标重叠；卡片高亮绑定仅产生单个卡片微脏区且 0 布局重算与 0 文本重测量；提供确定性工作台动作驱动 `DropDock` 滚动、菜单重建及响应式菜单状态切换）。
     - 保持既有 `APP_KIND_WORKSPACE` 右分栏坐标、节点规模上限（`active_scopes < 900`、`active_layout_nodes < 350`、`active_scene_nodes < 400`、`a11y peak_elems <= 160`）以及既有 `workspace_test.mbt`、`a11y_integration_test.mbt`、`test_macos_host.m` 断言零退化。
     - 在 `VirtualHost`（`native`/`js`/`wasm-gc` 三后端）单测中验证：菜单响应式增量同步与禁用/模态拦截、圆角裁剪角外整数坐标零误命中、滚动裁剪隐藏区零误命中与滚入恢复命中、移出与投放后高亮立即清除且高亮脏区面积远小于全窗口、中文路径与含四字节 Emoji 代理对 Unicode 文本无损回读、反复重建菜单与关窗后 `is_strictly_clean() == true` 且 `shell_clean == true`。
  2. **`src/spine_native/` 与 `platforms/shared/` 跨语言 C11 ABI 与单一权威菜单镜像（R2、退休 R-06）**：
     - `platforms/shared/` 严格遵守纯 ISO C11（零平台 OS 头文件）且通过 C++17 `extern "C"` 兼容探针：新增 `platforms/shared/prism_menu_tree.{h,c}` 实现 `"PRMM"` v1 事务性解码、增量镜像状态机与单一权威 `can_invoke_command`（启用/祖先/模态门控）；扩展 `platforms/shared/prism_wire.{h,c}` 与 `src/spine_native/` 支持窗口 `on_menu_update` 回调、`request_menu_full_reset`、`HostEvent 24..28` 编解码、非重入拖放反馈与全部规范化 `dropped_paths` UTF-16 回读，以及 `prism_session_diagnostics_t::shell_clean`。
     - 严守 `#borrow`/`#owned`、`moonbit_make_bytes_raw`/`moonbit_decref` 全路径配对、`in_host_callback` 防重入保护及畸形/截断/越界/非法标签拒绝。
     - 更新 `scripts/test-native-hosts.sh` 将新增共享 C11 源文件与头文件纳入 C11/macOS/Windows 构建清单与 C++17 头文件探针；扩充 `platforms/shared/test_c11_roundtrip.c` 覆盖菜单响应式同步、禁用与模态拦截、畸形 `"PRMM"` 事务拒绝、拖放命中/圆角与滚动裁剪零误命中/中文路径与 Emoji 文本跨 ABI 回读、反复重建菜单与关窗后 `bytes_rc` 全配对、菜单镜像存活计数归零、`a11y_live=0`、`runtime_clean=1`。
  3. **接口同步、草稿 PR 与三平台 CI 实测（退休 R-06）**：
     - 仅使用 `bash scripts/update-mbti.sh` 同步本仓所有 `.mbti`，`.deps/{delta,layout,locus}` 零污染，本机 `bash scripts/ci.sh` 全绿。
     - 推送 `native-menus-and-dnd` 分支并开启草稿 PR（`gh pr create --draft --base main --head native-menus-and-dnd --fill`），等待并确认当前提交在 GitHub Actions `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台矩阵全部通过（验证共享 C11 在 Linux GCC/Clang `-std=c11 -Wall -Wextra -Werror` 与 Windows MSVC `-W4 -WX` 全绿），将 CI 运行 ID 与结论写入 `evidence/cycle-2/`，并留存本步完整证据后标 `M-01` 为 `待审`。
- **下一圈（`cycle=2`）可二元判定的预期**：
  1. 在干净克隆上执行 `bash scripts/ci.sh` 全部零警告通过（含 `src/app/` 新增三后端测试、`test_c11_roundtrip` 新增菜单/拖放用例及零泄漏断言、既有 `test_macos_host` 27/27 零退化、`WINDOWS_STATIC_OK`、`.mbti` 零漂移与 `.deps/*` 零污染），且 `APP_KIND_WORKSPACE` 满足全部节点规模上限（证明 `R-03` 可退休）。
  2. 分支 `native-menus-and-dnd` 已推送并开启草稿 PR，当前提交对应的 GitHub Actions `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台矩阵全部 `conclusion=success`（证明 `R-06` 可退休）。
  3. 检查点已提交，工作者已留存 `docs/native-menus-and-dnd/evidence/cycle-2/` 证据并将 `M-01` 标为 `待审`。
- **预计投入**：工作者活动墙钟约 `20–30m`（含 `src/app/` + `src/spine_native/` + `platforms/shared/` 集成与草稿 PR 三平台 CI 实测等待）。

## 门禁

- **当前应绿（不得退化）**：
  - `moon fmt --check ./src README.mbt.md`
  - `bash scripts/update-mbti.sh` 且 `git diff --exit-code -- 'src/**/pkg.generated.mbti'`
  - `moon test --target native ./src/shell ./src/wire`（`26/26`）
  - `moon test --target js ./src/shell ./src/wire`（`26/26`）
  - `moon test --target wasm-gc ./src/shell ./src/wire`（`26/26`）
  - `bash scripts/ci.sh`（当前基线 `native 160/160`、`js 157/157`、`wasm-gc 157/157`、`C11 23/23`、`macOS 27/27`、`WINDOWS_STATIC_OK`，`.deps/*` 零污染）
- **本步（`M-01.2`）完成应绿**：
  - `bash scripts/ci.sh`（全量零警告通过，含 `src/app/` 新增菜单与圆角滚动拖放三后端单测、`test_c11_roundtrip` 新增菜单/拖放与 `menu_live=0` / `bytes_rc` 配对 / `runtime_clean=1`、C++17 头文件探针含 `prism_menu_tree.h`、`WINDOWS_STATIC_OK`）
  - 草稿 PR 在 GitHub Actions `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台矩阵全部 `conclusion=success`

## 工作者提案

- **目标步与里程碑状态**：完成 **`M-01.2`**，已在 [`docs/native-menus-and-dnd/native-menus-and-dnd.md`](native-menus-and-dnd.md) 将里程碑 **`M-01`** 标为 **`待审`**，交独立验收者判定。
- **检查点提交**：
  - 代码检查点（已推送 `origin/native-menus-and-dnd`、草稿 PR `#6` 实测三平台全绿）：`aa3a8195622b02b486372e505920aa7f3d257500`（`feat(app,spine,shared): integrate workspace menu/DropDock and C11 menu mirror/drag ABI (M-01.2)`）。
  - 本步文档与证据提交：紧随 `aa3a819` 的纯 `docs/native-menus-and-dnd/` 提交（与 `aa3a819` 相比产品代码、测试、`.mbti` 与脚本零差异，保留 PR `#6` 远端 `aa3a819` 三平台绿色检查状态）。
- **本步完成了什么**：
  1. **`src/shell/` 与 `src/wire/` 收口细节**：
     - 响应 `cycle=1` 验收非阻塞提示：在 [`src/shell/dnd.mbt`](../../src/shell/dnd.mbt) 的 `DropRouter::resolve_hit_chain` 中以 `if modal_active` 门控 `modal_root` 过滤，确保非模态时即使传入 `modal_root` 亦不会误裁。
     - 在 [`src/wire/types.mbt`](../../src/wire/types.mbt) 与 [`src/wire/wire_test.mbt`](../../src/wire/wire_test.mbt) 扩充 `WORKSPACE_ACTION_SCROLL_DROP_DOCK (9)`、`WORKSPACE_ACTION_REBUILD_MENU (10)`、`WORKSPACE_ACTION_TOGGLE_MENU_SAVE_ENABLED (11)`、`WORKSPACE_ACTION_TOGGLE_MENU_AUTO_SAVE (12)`（`WORKSPACE_ACTION_MAX = 12`）。
  2. **`src/app/` 完整集成（R3、退休 R-03）**：
     - [`src/app/moon.pkg`](../../src/app/moon.pkg) 导入 `fluxionlab/prism/shell`；[`src/app/blueprint.mbt`](../../src/app/blueprint.mbt)、[`src/app/session.mbt`](../../src/app/session.mbt)、[`src/app/desktop_runtime.mbt`](../../src/app/desktop_runtime.mbt)、[`src/app/virtual_host.mbt`](../../src/app/virtual_host.mbt) 完整接入 `@shell.MenuBar` 与 `@shell.DropRouter`（替换 `HostEvent 24..28` 临时空臂，在 `KeyEvent` 未被焦点消费时路由平台快捷键，每帧同步增量 `MenuUpdateWire`、关窗发送空 `full_reset` `MenuUpdateWire`，汇总 `SessionDiagnostics::shell_clean` 纳入 `is_window_strictly_clean()` / `is_strictly_clean()`，扩充 `WorkspaceSnapshot` 菜单与拖放字段）。
     - [`src/app/workspace.mbt`](../../src/app/workspace.mbt) 在 `APP_KIND_WORKSPACE` 挂载声明式响应式多级应用菜单栏（`File` -> `New Item`/`Save Workspace`[绑定 `menu_can_save`]/分隔线/`Export` -> `Export CSV`；`View` -> `Toggle Auto-Save`[Checkbox，绑定 `menu_auto_save_checked`]/`Toggle Save Enabled`/`Reset Split Pane`；`Window` -> `Open Confirm Dialog`[模态禁用]/`Dismiss Modal`[模态豁免]；全部快捷键避开编辑器 `Cmd/Ctrl+A/C/X/V/Z/Y`；支持 `WORKSPACE_ACTION_REBUILD_MENU` 反复重建），并在左分栏底部划分高 `180px`、`ClipShape::RoundedRect` 半径 `24px` 的滚动投放面板 `DropDock`（`DropDock` 本身不注册为 `DropTarget`；内含 `drop-files`/`drop-text`/`drop-hidden` 3 个无自身圆角的投放卡片，使 `(6,390)`/`(214,390)`/`(6,562)` 严格落于卡片自身矩形且严格位于 `24px` 圆角裁切弧外；高亮通过响应式 `Atom[Bool]` 仅更新单卡片 `NodeVisual`，0 布局求解与 0 文本重测量）。
     - 新增 [`src/app/shell_integration_test.mbt`](../../src/app/shell_integration_test.mbt)（3 个端到端单测覆盖菜单响应式同步/快捷键/禁用与模态门控/5 次重建、圆角与滚动裁剪零误命中/微脏区高亮/中文路径与 Emoji 代理对/模态遮挡、多窗口隔离与严格归零），在 `native`/`js`/`wasm-gc` 三后端全部通过，且 `APP_KIND_WORKSPACE` 实测规模 `scopes=752 (<900)`、`layout=279 (<350)`、`scene=313 (<400)`、`a11y peak_elems=118 (<=160)`，既有 `workspace_test.mbt`、`a11y_integration_test.mbt`、`test_macos_host.m` 零退化。
  3. **`src/spine_native/` 与 `platforms/shared/` 跨语言 C11 ABI 与单一权威菜单镜像（R2、退休 R-06）**：
     - 扩展 [`src/spine_native/spine_abi.h`](../../src/spine_native/spine_abi.h)、[`src/spine_native/spine_stub.c`](../../src/spine_native/spine_stub.c)、[`src/spine_native/spine_native.mbt`](../../src/spine_native/spine_native.mbt) 新增 `prism_window_shell_vtable_t`（`on_menu_update`）、`prism_window_request_menu_full_reset`、`prism_window_query_drag_feedback`、`prism_spine_read_last_drag_feedback`、`prism_spine_read_last_dropped_path`（满足 `N-02` 完整 UTF-16 路径回读）与 `prism_session_diagnostics_t::shell_clean`，全路径保持 `in_host_callback` 防重入保护。
     - 扩展 [`platforms/shared/prism_wire.h`](../../platforms/shared/prism_wire.h) / [`platforms/shared/prism_wire.c`](../../platforms/shared/prism_wire.c) 实现 `HostEvent 24..28` 编解码与 `"PRMM"` v1 单遍严格解码器；新建纯 ISO C11 [`platforms/shared/prism_menu_tree.h`](../../platforms/shared/prism_menu_tree.h) / [`platforms/shared/prism_menu_tree.c`](../../platforms/shared/prism_menu_tree.c) 实现事务性增量菜单镜像与单一权威 `prism_menu_tree_can_invoke_command`；扩展 [`platforms/shared/prism_spine_bridge.h`](../../platforms/shared/prism_spine_bridge.h) / [`platforms/shared/prism_spine_bridge.c`](../../platforms/shared/prism_spine_bridge.c)（并将 `prism_bridge_window_register` 槽位初始化结构性改为全结构体 `memset(..., 0)`，根治新增可选回调字段漏清零隐患，由本地 ASan+UBSan 先红后绿实证）。
     - 更新 [`scripts/test-native-hosts.sh`](../../scripts/test-native-hosts.sh) 纳入 `prism_menu_tree.c`（`C11_SRCS`/`MACOS_SHARED_SRCS`/`WIN_SHARED_SRCS`）及 C++17 `extern "C"` 头文件探针（`N-05`），扩充 [`platforms/shared/test_c11_roundtrip.c`](../../platforms/shared/test_c11_roundtrip.c) 至 `27` 项用例并输出 `menu_live=0`。
  4. **草稿 PR 与三平台 CI 实测**：
     - 同步更新 `src/{app,spine_native,wire}/pkg.generated.mbti`（仅用 `bash scripts/update-mbti.sh`），推送 `native-menus-and-dnd` 并创建草稿 PR `#6`（`https://github.com/fluxionlab/prism/pull/6`）；GitHub Actions 运行 `49643359226`（`https://github.com/fluxionlab/prism/actions/runs/49643359226`）在 `ubuntu-latest`（`152906879522`）、`windows-latest`（`152906984051`）与 `macos-latest`（`152906875556`）三平台矩阵全部 `conclusion=success`。
- **实际投入**：活动开发墙钟约 `18m`（另含 GitHub Actions macOS runner 排队等待 `~22m`：首次 `macos-latest` 排队 `15m` 触发 workflow 超时自动取消后 `gh run rerun --failed` 重排，实际运行 `1m56s` 一次通过）。
- **对照上一圈预期的完成情况**：
  1. 本机 `bash scripts/ci.sh` 全绿（Native `163/163`、JS `160/160`、Wasm-GC `160/160`、C11 `27/27` `bytes_rc=184/184` `a11y_live=0` `menu_live=0` `runtime_clean=1`、macOS `27/27` `a11y_live=0` `ct_live=0` `runtime_clean=1`、`WINDOWS_STATIC_OK`、`.mbti` 零漂移、`.deps/*` 零污染）且 C11 ASan+UBSan 全绿 → 证据：[`evidence/cycle-2/m01_2_ci.txt`](evidence/cycle-2/m01_2_ci.txt)、[`evidence/cycle-2/m01_2_asan.txt`](evidence/cycle-2/m01_2_asan.txt)。
  2. 草稿 PR `#6` 对应提交 `aa3a8195622b02b486372e505920aa7f3d257500` 在 GitHub Actions `ubuntu-latest`、`macos-latest`、`windows-latest` 三平台矩阵全部 `conclusion=success`（含 `windows-latest` MSVC `-std:c11 -W4 -WX` `C11_ROUNDTRIP_PASS tests=27 menu_live=0` 与 `WINDOWS_HOST_PASS tests=27`） → 证据：[`evidence/cycle-2/m01_2_draft_pr_ci.txt`](evidence/cycle-2/m01_2_draft_pr_ci.txt)。
  3. 检查点已提交，证据已落盘于 `docs/native-menus-and-dnd/evidence/cycle-2/`，设计文档已将 `M-01` 标为 `待审`。
- **进度量的本步值及来源**：建议待验收者复验后将 `未达成的编号要求项(down)` 由 `5` 更新为 `3`（`R1`、`R2`、`R3` 全部达成，同时退休 `R-03` 与 `R-06`，`milestones: 1/3`、`risks: 4/6`）。
- **本步自查与先红后绿结构性修复记录**：
  - 首次运行 `test-native-hosts.sh` 时 `test_macos_host` 偶发 `Bus error: 10`；立即使用 Clang ASan+UBSan 对 `test_c11_roundtrip` 定位，在 `test_wire_surface_lost_and_probe_step_codec`（`prism_window_destroy` -> `emit_window_menu_guarded`）100% 稳定复现未初始化 `entry->has_shell` / `entry->shell` 函数指针解引用（`0xbebebebebebebebe`）。
  - 根因属「手工注册表遗漏」：`prism_bridge_window_register` 仅逐字段清零 `has_interaction`/`has_a11y`，新增 `has_shell` 漏清零。结构性修复为在写入 `window_handle`/`callbacks` 前对整个 `g_routes[g_route_count]` 执行 `memset(..., 0, sizeof(...))`；修复后 ASan+UBSan、`test_c11_roundtrip`、`test_macos_host` 与三平台 CI 100% 零错误通过。
- **下一步提案及理由**：若验收者复验通过并关闭 `M-01`（退休 `R-03`、`R-06`），建议推进至 **`M-02.1`**（macOS 原生菜单同步 `platforms/macos/prism_macos_menu.{h,m}`、`PrismHostView <NSDraggingDestination>` 接入、`platforms/macos/test_macos_host.m` 像素/载荷/禁用加速键/模态/零泄漏实测与 `scripts/test-native-hosts.sh` 更新）。
- **复评或换量提案**：无（进度量与 `C = 6` 估算准确，无需复评或换量）。
- **向主 agent 提过的问题与回答**：无。
