# 验收记录：native-menus-and-dnd

## 未闭合缺陷

无未闭合缺陷（首次立项评审 `d=0` 已通过，尚未开始实现圈）。

## 根因与范围

首次立项评审（`d=0`）已确认设计满足全部四项评审条件，无未反驳阻塞问题（账本 `blocking=0`，非阻塞注意事项 `N-01..N-05` 供实现期参考，不作为阻塞条件）。

## 下一步要达成的结果

- **目标步**：**`M-01.1`**（里程碑 `M-01` 第一步：新建同构子包 `src/shell/` 与扩展 `src/wire/` 协议编解码并通过三后端测试；完成后保持 `M-01` 为 `开放`，等待 `M-01.2` 完成全部集成与草稿 PR 后标 `待审`）。
- **必须成立的不变量与覆盖范围**：
  1. **包依赖边界与同构三后端（R1）**：
     - `src/shell/moon.pkg`（含测试依赖）严禁导入 `fluxionlab/prism/app` 或任何 `src/*_native`，仅向下依赖 `@delta`、`@layout`、`@locus` 及底层叶子包（如 `@focus`、`@wire`）。
     - `src/shell/` 与 `src/wire/` 在 `native`、`js`、`wasm-gc` 三后端全部 `--deny-warn` 零警告通过类型检查与测试，且已通过 `bash scripts/update-mbti.sh` 同步本仓 `pkg.generated.mbti`、`.deps/{delta,layout,locus}` 零污染。
  2. **`src/shell/` 声明式菜单与增量差分（核心目标 1、R1）**：
     - 支持正 31 位 `MenuItemId`、唯一正 `MenuCommandId`、`Action` / `Checkbox` / `Submenu` / `Separator` 多级嵌套、平台快捷键（`@focus.ShortcutCombo?`）、挂接 `@delta.OwnerScope` 的响应式 `enabled` / `checked` / `title` 绑定与 `disable_in_modal` 标志。
     - `sync(platform~, modal_active~)` 输出 O(|Δ_menu|) 增量补丁（仅包含变更/增删项，无变化时输出空补丁），正确计算 `effective_enabled`（含模态禁用与禁用祖先传播）与按平台（macOS/Windows）解析后的快捷键描述。
     - `dispatch_command(command_id, modal_active~)` 对存活且有效启用项触发回调，对禁用项、禁用祖先下的子项、模态期间受控禁用项及已卸载/不存在命令 ID 均可靠拦截（0 误触发）。
  3. **`src/shell/` 裁剪与滚动感知拖放路由（核心目标 2、R1）**：
     - `DropTarget` 注册表绑定 `@delta.OwnerScope`，作用域销毁后自动摘除且无悬挂状态。
     - 拖放路由直接调用 `@locus.hit_test` 进行命中查询并结合模态隔离过滤：在带 `ClipShape::RoundedRect` 圆角裁剪与滚动偏移的场景图中，验证可见投放区命中、圆角裁剪角外零误命中、滚动裁剪滚出隐藏区零误命中、滚入后恢复命中；按新旧投放目标链的 LCA 逆序派发 `DragLeave`、正序派发 `DragEnter`、自深向浅派发 `DragOver` 仲裁 `DropEffect`（`None`/`Copy`/`Move`/`Link`），`DragLeave` / 移出投放区立即清除活跃目标状态。
     - `normalize_local_paths` 确定性规范化本地路径（处理 `file://` 前缀、分隔符与多余/尾随非根斜杠）并无损保留中文与含四字节 Emoji 代理对的 UTF-16 文本与路径。
     - `ShellDiagnostics::is_clean()` 在全部菜单作用域、投放目标及拖放状态卸载排空后严格返回 `true`。
  4. **`src/wire/` 二进制协议扩展与正负向验证（R2）**：
     - 保持 `PROTOCOL_VERSION = 1` 及既有 `HostEvent` `1..23`、`FrameCommit`、`A11yUpdate` 100% 向后兼容。
     - 新增 8 字节对齐小端 `MenuUpdate`（`"PRMM"` v1，32B 头 + 8B 对齐索引区 + 48B 固定头 `MenuNodeRecord` + 变长子列表与 UTF-16 LE 串 + 零填充）编解码与全套正负向拒绝用例（截断、魔数/版本错误、非 8B 对齐、非零填充、非法标志/枚举、重复/非法 ID、超长计数、尾随字节）。
     - 新增 `HostEvent` 标签 `24..28`（`MenuCommand`、`DragEnter`、`DragOver`、`DragLeave`、`DragDrop`）编解码与正负向校验，覆盖空文本/空路径、中文多路径、含内嵌 `\0` 与 Emoji 代理对文本、非有限坐标、非零填充与截断载荷拒绝。
- **本步（`M-01.1`）可二元判定的预期**：
  1. `moon check --deny-warn --target native`、`moon check --deny-warn --target js ./src ./src/wire ./src/focus ./src/editor ./src/virtual ./src/widgets ./src/a11y ./src/shell ./src/app`、`moon check --deny-warn --target wasm-gc ./src ./src/wire ./src/focus ./src/editor ./src/virtual ./src/widgets ./src/a11y ./src/shell ./src/app` 与三后端 `moon test`（含 `src/shell` 与 `src/wire` 新增正负向用例）全部 `0` 警告、`0` 失败通过。
  2. `src/shell/moon.pkg` 无 `fluxionlab/prism/app` 或 `*_native` 导入，且 `bash scripts/ci.sh` 全绿、`.deps/{delta,layout,locus}` 零污染。
  3. 检查点已提交至分支 `native-menus-and-dnd`，并在 `docs/native-menus-and-dnd/evidence/cycle-1/` 留存本步三后端测试与 `ci.sh` 输出证据。
- **预计投入**：工作者活动墙钟约 `12–18m`（参照 `Q-06` `M-01.1` 实测 `11m`，本步含 `MenuBar` + `DropRouter` + `wire` 双协议编解码）。

## 门禁

- **当前基线应绿（不得退化）**：
  - `bash scripts/ci.sh`（当前基线 `native 150/150`、`js 147/147`、`wasm-gc 147/147`、`C11 23/23`、`macOS 27/27`、`WINDOWS_STATIC_OK`）
- **本步（`M-01.1`）完成应绿**：
  - `moon fmt --check ./src README.mbt.md`
  - `bash scripts/update-mbti.sh` 且 `git diff --exit-code -- 'src/**/pkg.generated.mbti'`（提交后零漂移）
  - `moon test --target native ./src/shell ./src/wire`
  - `moon test --target js ./src/shell ./src/wire`
  - `moon test --target wasm-gc ./src/shell ./src/wire`
  - `bash scripts/ci.sh`（全量零警告全绿且 `.deps/{delta,layout,locus}` 零污染）

## 工作者提案

- **本步（`M-01.1`）完成内容**：
  1. **新建同构子包 `src/shell/`（R1、D-01）**：
     - [`src/shell/moon.pkg`](../../src/shell/moon.pkg)：仅导入 `fluxionlab/delta`、`fluxionlab/locus`、`fluxionlab/prism/focus` 与 `fluxionlab/prism/wire`（零 `fluxionlab/prism/app` 或 `*_native` 导入）。
     - [`src/shell/types.mbt`](../../src/shell/types.mbt) 与 [`src/shell/menu.mbt`](../../src/shell/menu.mbt)：实现 `MenuBar`（正 31 位单调非复用 `MenuItemId`、唯一正 `MenuCommandId`、`Action`/`Checkbox`/`Submenu`/`Separator` 多级嵌套、平台快捷键解析 `resolve_shortcut_for_platform`、挂接 `@delta.OwnerScope` 的 `bind_enabled`/`bind_checked`/`bind_title` 响应式绑定、含祖先与模态传播的 `is_effectively_enabled`、`O(|Δ_menu|)` 增量 `sync(platform~, modal_active~) -> MenuPatch` 与 `MenuPatch::to_wire()`、禁用/模态/祖先禁用拦截的 `dispatch_command`/`match_shortcut`/`dispatch_shortcut`、`clear()` 重建与 `MenuDiagnostics::is_clean()`）。
     - [`src/shell/dnd.mbt`](../../src/shell/dnd.mbt)：实现 `normalize_local_path`/`normalize_local_paths`（去 `file://` 与 `localhost` 前缀、安全 UTF-8 percent-decode、统一 `\`→`/`、合并多余斜杠保留 Windows UNC 与根路径、无损保留中文与 UTF-16 Emoji 代理对）与 `DropRouter`（`@delta.OwnerScope` 自动摘除、`@locus.hit_test` 直接命中查询、模态隔离过滤、LCA 逆序 `DragLeave` / 正序 `DragEnter` / 自深向浅 `DragOver` 与 `Drop` 仲裁、`handle_drag_*_xy` 非有限坐标拒绝、`DragFeedback` 快照与 `DropDiagnostics::is_clean()`/`ShellDiagnostics::is_clean()`）。
     - [`src/shell/shell_test.mbt`](../../src/shell/shell_test.mbt)：新增 5 组覆盖多级菜单增量差分、响应式绑定、跨平台快捷键、禁用/祖先/模态拦截、反复 `clear()` 重建、圆角裁剪（`ClipShape::RoundedRect` 半径 24px）角外零误命中、滚动 `W_children` 偏移滚入恢复、嵌套 LCA 顺序、模态遮蔽、非有限坐标及全量 `is_clean()` 断言的确定性测试。
  2. **扩展 `src/wire/` 协议编解码（R2、D-02、N-01）**：
     - [`src/wire/types.mbt`](../../src/wire/types.mbt) 与 [`src/wire/codec.mbt`](../../src/wire/codec.mbt)：保持 `PROTOCOL_VERSION = 1` 与既有 `1..23` 事件、`FrameCommit`、`A11yUpdate` 向后兼容；新增 8B 对齐小端 `MenuUpdateWire`（`"PRMM"` v1，32B 头 + 8B 对齐 `root_ids`/`removed_ids` + 48B 固定头 `MenuNodeRecordWire`，采用 `N-01` 建议的 `MENU_SHORTCUT_KEY_NONE = -1` 独立哨兵并校验无快捷键时 `arg=0, mods=0, shortcut_text=""`）与 `HostEvent` 标签 `24..28`（`MenuCommand`、`DragEnter`、`DragOver`、`DragLeave`、`DragDrop`，4B/8B 严格零填充与防 OOM 边界检查）；在 [`src/app/session.mbt`](../../src/app/session.mbt) 增加 5 个新事件标签的临时无操作匹配臂以保持全仓三后端零警告编译。
     - [`src/wire/wire_test.mbt`](../../src/wire/wire_test.mbt)：新增 5 组正负向协议单测，覆盖全 4 种菜单节点、`N-01` 哨兵、重复/冲突 ID、截断/非对齐/非零填充/内部松弛、空文本/空路径/中文多路径/内嵌 `\0`/Emoji 代理对与非有限坐标拒绝。
  3. **接口同步与门禁验证**：运行 `bash scripts/update-mbti.sh` 同步生成 [`src/shell/pkg.generated.mbti`](../../src/shell/pkg.generated.mbti) 与 [`src/wire/pkg.generated.mbti`](../../src/wire/pkg.generated.mbti)；保持里程碑 `M-01` 为 `开放`（待 `M-01.2` 完成 `src/app/` + `src/spine_native/` + `platforms/shared/` 集成与草稿 PR 后再标 `待审`）。
- **实际投入**：活动墙钟约 `15m`（`04:06`–`04:21 +0800`，在预计 `12–18m` 区间内）；外部付费 `0 美元`。
- **对照预期的完成情况**：
  1. 三后端 `--deny-warn` 检查与测试全绿 → **达成**（`src/shell` + `src/wire` 共 `26/26` 在 `native`/`js`/`wasm-gc` 全部 0 警告 0 失败，证据见 `docs/native-menus-and-dnd/evidence/cycle-1/m01_1_three_targets.txt`）。
  2. `src/shell/moon.pkg` 无反向依赖、`bash scripts/ci.sh` 全绿、`.deps/*` 零污染 → **达成**（`bash scripts/ci.sh` 退出码 `0`：Native `160/160`、JS `157/157`、Wasm-GC `157/157`、C11 `23/23`、macOS `27/27`、`WINDOWS_STATIC_OK`，证据见 `docs/native-menus-and-dnd/evidence/cycle-1/m01_1_ci.txt`）。
  3. 检查点已提交至分支 `native-menus-and-dnd` 并留存 `evidence/cycle-1/` 证据 → **达成**（见下述提交哈希）。
- **进度量的本步值及来源**：`未达成的编号要求项(down) = 5`（`R1` 的 `src/shell/` 与 `R2` 的 `src/wire/` 部分已落地，其中 `R1` 已达成全部验收条件；`R2` 的 C11 ABI / `prism_menu_tree.{h,c}` 与 `R3..R6` 尚待后续步完成；最终取值由验收者复核后用 `progress append` 记账）。
- **下一步提案及理由**：按设计圈计划推进 **`M-01.2`**——在 `src/app/`（`AppSession`/`DesktopRuntime`/`VirtualHost`/`workspace.mbt`）集成 `MenuBar` 与左分栏 `DropDock`（按 `N-03` 确保顶部卡片与 24px 圆角外裁切区真实重叠且快捷键避开编辑器 `Cmd/Ctrl+A/C/V/Z`），扩展 `src/spine_native/` 与 `platforms/shared/`（含 `prism_menu_tree.{h,c}`、`prism_wire.{h,c}`、按 `N-02` 暴露完整规范化 `dropped_paths` 回读接口、`test_c11_roundtrip.c` 与按 `N-05` 更新 `scripts/test-native-hosts.sh`），通过本机 `bash scripts/ci.sh` 并开启草稿 PR 触发 `ubuntu-latest`/`macos-latest`/`windows-latest` CI 验证以退休 `R-03` 与 `R-06`。
- **复评或换量提案**：无（进度、估算与技术决定均按预期推进，无异常）。
- **向主 agent 提过的问题及得到的回答**：无（设计文档 `D-01`/`D-02` 与账本 `N-01` 已充分明确本步边界）。
- **自查与修正记录**：自查阶段发现并即时修复两处边界问题：① 手动调用 `MenuBar::remove_item` / `DropRouter::unregister_target` 时，因先从表摘除再释放子作用域导致 `on_cleanup` 提前返回未递减 `active_child_scopes`，已将计数器递减前移至 `on_cleanup` 入口并在 `shell_test.mbt` 中对「手动移除 + 作用域移除 + 脱离作用域绑定 + `dispose()`」四种顺序全部断言 `is_clean()` 与 `@delta.Runtime::diagnostics().is_clean()`；② `@locus.Vec2::new` 会将 `NaN` 归零为 `0.0`，为此增补 `DropRouter::handle_drag_{enter,over,drop}_xy` 直接调用 `@locus.Vec2::try_new(x, y)` 严格拒绝非有限坐标并由单测验证。
