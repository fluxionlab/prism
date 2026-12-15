# 验收记录：`app-facade-and-acceptance`（Q-08）

## 未闭合缺陷

### DEF-01（阻塞，`M-01` 恢复为 `开放`）
- **现象**：通过 `DesktopApp::new(platform=@focus.PlatformKind::Windows)` 或 `WindowConfig::new(platform=@focus.PlatformKind::Windows)` 调用 `DesktopApp::open_window` 或 `DesktopApp::open_custom` 创建窗口时：
  1. Run-Once 根函数 `root(ctx)` 挂载期读取 `ctx.focus_manager().platform()` 得到 `MacOS` 而非配置的 `Windows`；
  2. 首帧（Frame 0）同步生成的 `MenuPatch`（及 `last_menu_update_wire`）将 `ShortcutCombo::primary(...)` 编码为 `MODIFIER_META`（`8`，macOS `Cmd`）而非 `MODIFIER_CTRL`（`2`，Windows `Ctrl`）。
- **证据**：在提交 `f4687c4db44bfe4ac50c1741c8f7a464a5cd9117` 干净克隆上运行独立复现测试：
  - 实测输出：`mount_platform=MacOS session_platform=Windows frame0_save_mods=8 expected_ctrl=2 meta=8`
  - 断言失败：`FAILED: MacOS != Windows`（随后 `assert_eq(save_mods, @wire.MODIFIER_CTRL)` 同样失败，`8 != 2`）。
  - 代码位置：`src/app/facade.mbt` `DesktopApp::open_window`（L112–L130）与 `DesktopApp::open_custom`（L135–L153）在 `self.host.open_window(...)` / `self.host.open_window_by_kind(...)` 已执行完 `root(ctx)` 并完成 Frame 0 渲染与确认后，才后置调用 `self.host.runtime().set_window_platform(handle, cfg.platform)`。
- **根因机制与模块**：`跨边界丢字段` · `src/app`
- **能否在任务基线复现**：否（`DesktopApp` 与 `WindowConfig` 为本步 `M-01.1` 新增公开门面，任务基线 `78fdd568` 上不存在）。
- **逃逸证明**：在修复前代码 `f4687c4` 上运行工作者声称通过的 `bash scripts/ci.sh`（含 `src/app/facade_test.mbt`）：测试全绿通过，因为 `facade_test.mbt` 中打开窗口的两个用例均使用默认平台 `PlatformKind::MacOS`（恰好与 `FocusManager::new()` 默认值重合），唯一出现 `PlatformKind::Windows` 的测试仅校验 `WindowConfig` 结构体字段而未打开窗口，故未覆盖非默认平台开窗路径。
- **逃逸类别与补救**：**B 用例不足**。补救：消除窗口创建边界丢失 `platform` 的问题，并在三后端单测中覆盖 `MacOS` 与 `Windows` 两种平台下全部公开开窗入口（含 `DesktopApp::open_window` 与 `DesktopApp::open_custom`，以及显式 `WindowConfig` 覆盖与默认 `DesktopApp::new(platform=...)` 继承）的挂载期平台可见性与首帧 `MenuPatch` 修饰键校验。
- **同类普查**：核查 `src/app/` 全部窗口创建与托管入口：`DesktopApp::open_window`、`DesktopApp::open_custom`（均直接丢失 `cfg.platform` 直到 Frame 0 之后）、以及底层 `AppSession::new` / `new_with_runtime` / `new_by_kind`、`DesktopRuntime::create_window` / `create_window_by_kind`、`MultiWindowVirtualHost::open_window` / `open_window_by_kind`、`VirtualHost::new` / `new_by_kind`（均在 `root(ctx)` 执行与首帧提交前无平台透传通道，默认硬编码 `MacOS`）。
- **复发判断**：首次发现，非复发。
- **阻塞判断与依据**：**阻塞（范围内）**。依据概念 8：`src/app/facade.mbt` 是 `M-01` 为满足核心目标 1 与编号要求 `R1` 新建的公开应用门面产品代码；其公开契约明确声明按 `DesktopApp::new(platform=...)` / `WindowConfig.platform` 应用平台快捷键与菜单惯例并渲染首帧，当前实现在 Windows 平台下违反该契约，必须在本步闭合后 `M-01` 方可验收通过。

## 根因与范围

- **Cycle 1 独立干净克隆核验摘要（提交 `f4687c4db44bfe4ac50c1741c8f7a464a5cd9117`，克隆于 `_build/verify-cycle-1`，验收后已清理）**：
  - **已通过且无须重做的成果**：
    1. **全量门禁与接口检查**：`bash scripts/update-mbti.sh && git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti'` 通过；`bash scripts/ci.sh` 全绿零警告（耗时 `23s`，Native `167/167`、JS `164/164`、Wasm-GC `164/164`、C11 `tests=28`、macOS `tests=32`、`WINDOWS_STATIC_OK`，三上游 `.deps/{delta,layout,locus}` 全部 `dirty=0`）。
    2. **D-03 结构性 RC 环消漏与 `R-03` 实证**：独立编译运行 200 轮基础 + 200 轮全交互 C11 RSS 探针（含滚动 50,000 行、重排、右键菜单、模态窗、IME 组合与提交、缩放 2x、拒帧恢复、无下一帧销毁）：
       - `workspace_200_basic`：`r0=2.59MB`, `r25..r200=16.45MB`, `drift_25_200=0.00MB`, `slope=0.00KB/r`, `alloc=13400/rel=13400`, `active_w=0`, `rt_clean=1`；
       - `custom_200_interactive`：`r25..r200=16.86MB`, `drift_25_200=0.00MB`, `slope=0.00KB/r`, `alloc=41600/rel=41600`, `active_w=0`, `rt_clean=1`, `BYTES_RC 1600/1600`；
       - 源码普查 `src/virtual/`、`src/widgets/`、`src/app/` 全部结构体回调字段与 `Ref`，确认清理闭合（`R-03` 实证已满足，待 `M-01` 整体验收通过后正式标 `已退休`）。
    3. **根包极简（`R-04`）与 `src/app/` 内部钩子清零**：`src/pkg.generated.mbti` 仅保留 `pub fn version() -> String`；`src/app/pkg.generated.mbti` 0 个泄漏 `ViewCtx::on_*` 内部钩子、0 个 wire 字节偏移常量（`R-04` 实证已满足，待 `M-01` 整体验收通过后正式标 `已退休`）。
    4. **D-02 可替换业务根入口与归档符号实测**：release `spine_native.a` 独立 `nm -g` 核对 `moonbit_init = 1` 且 `29/29` 个 `#export_name` 符号齐全（含 `prism_window_create_app`）；在干净克隆上独立替换 `src/spine_native/app_entry.mbt` 重编译并经 `prism_bridge_window_create_app` 运行，实测 `REPLACED_CUSTOM_ROOT found_marker=1 live=0 rt_clean=1`、`moonbit_init=1`。
  - **唯一阻塞项**：`DEF-01`（`src/app/facade.mbt` `DesktopApp::open_window` 与 `open_custom` 在创建与首帧渲染时丢失 `platform`，详见「未闭合缺陷」）。

## 下一步要达成的结果

- **目标步**：续做 `M-01.1`（仅修复阻塞缺陷 `DEF-01` 并补齐回归验证，不重做已验证通过的 `D-03`、`D-02`、`R-04` 及已通过门面测试）。
- **必须成立的不变量与完成条件**：
  1. **平台创建期一致性不变量**：通过 `DesktopApp::open_window` 或 `DesktopApp::open_custom` 打开窗口时（无论是继承 `DesktopApp::new(platform=...)` 默认平台，还是通过 `config=WindowConfig::new(platform=...)` 显式覆盖平台），配置的 `PlatformKind`（涵盖 `MacOS` 与 `Windows`）必须：
     - 在 Run-Once `root(ctx)` 执行期间即已生效（`ctx.focus_manager().platform() == expected_platform`）；
     - 在首帧（Frame 0）同步与提交时即已生效（例如声明带 `ShortcutCombo::primary(...)` 的菜单项时，首帧 `MenuPatch` 中 `shortcut_modifiers` 在 `MacOS` 下为 `@wire.MODIFIER_META`、在 `Windows` 下为 `@wire.MODIFIER_CTRL`）；
     - 在首帧之后的键盘快捷键分发与 `AppSession::platform()` 查询中保持一致。
  2. **同类入口一致性与向后兼容**：不破坏既有调用方签名与行为（默认仍为 `PlatformKind::MacOS`），且 `src/app/` 内所有接受平台配置的开窗路径满足上述同一不变量。
  3. **先红后绿回归验证（三后端）**：在 `src/app/facade_test.mbt` 中补充 `Windows` 平台下的 `open_window`（默认平台继承 + 显式 `WindowConfig` 覆盖）与 `open_custom` 回归测试，同时断言 `root(ctx)` 挂载期 `ctx.focus_manager().platform()`、首帧 `MenuPatch` 的 `MODIFIER_CTRL` 修饰键、以及后续 `Ctrl+<key>` 主快捷键分发与严格清零；在提案中提供先红后绿证据。
  4. **接口、格式与全量门禁**：若修改触及公开签名（如新增带默认值可选参数），运行 `moon fmt ./src README.mbt.md` 与 `bash scripts/update-mbti.sh` 并核对 `src/pkg.generated.mbti` 仍仅暴露 `pub fn version() -> String`、`src/app/pkg.generated.mbti` 无泄漏钩子；运行全量 `bash scripts/ci.sh` 零警告通过，提交新检查点并将 `M-01` 重新标为 `待审`。
- **输入范围与判定标准**：`PlatformKind::{MacOS, Windows}` × `{DesktopApp::open_window, DesktopApp::open_custom}` × `{默认平台继承, 显式 WindowConfig 覆盖}`；在 `native`/`js`/`wasm-gc` 三后端全部通过，且既有 200 轮 RSS、归档符号与 C11/macOS 测试零退化。
- **下一圈可二元判定的预期**：
  1. `DEF-01` 在 `open_window` 与 `open_custom` 的 `Windows` 挂载期平台与首帧 `MenuPatch` 回归测试上完成先红后绿闭合，且在 `native`/`js`/`wasm-gc` 三后端全绿。
  2. `bash scripts/update-mbti.sh` 零漂移、`src/pkg.generated.mbti` 仅含 `version()`、`src/app/pkg.generated.mbti` 0 泄漏钩子，且全量 `bash scripts/ci.sh` 零警告通过，`M-01` 可验收通过并退休 `R-03`、`R-04`。
- **预计投入**：`5–10m`（定向修复 `DEF-01`、补齐回归测试与复跑 `ci.sh`）。

## 门禁

- **当前应红（修复前对照）**：`DesktopApp::new(platform=Windows)` 开窗挂载期断言 `ctx.focus_manager().platform() == Windows` 与首帧 `MenuPatch` 主快捷键修饰键 `== @wire.MODIFIER_CTRL`（修复前实测 `MacOS` 与 `MODIFIER_META=8`）。
- **本步完成应绿**：
  - 上述 `DEF-01` 回归测试在 `native`、`js`、`wasm-gc` 三后端全绿；
  - `bash scripts/update-mbti.sh && git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti'`；
  - `src/pkg.generated.mbti` 仅含 `pub fn version() -> String`；
  - `grep -E 'on_(clear_last_node|probe_step|visual_only_trigger|workspace_action)' src/app/pkg.generated.mbti` 返回空；
  - `bash scripts/ci.sh` 零警告全绿且 `.deps/{delta,layout,locus}` 零污染。
- **不得退化**：200 轮 `APP_KIND_WORKSPACE` / `PRISM_APP_KIND_CUSTOM` C11 RSS `0.00 KB/round` 稳态零泄漏、`spine_native.a` `moonbit_init == 1` 与 29/29 导出符号、既有 `167+` Native / `164+` JS / `164+` Wasm-GC 单测、C11 `28` 项、macOS `32` 项与 `WINDOWS_STATIC_OK`。

## 工作者提案

- **新检查点代码提交**：`1a9809eef6b5fcf64d6c28aba4ba172904e39f3f`（`1a9809e`，`fix(app): propagate PlatformKind before root mount and Frame 0 across all window entry points (DEF-01)`）；已将设计文档 Section 6 中 `M-01` 重新标为 `待审`。
- **本步做了什么（定向闭合 `DEF-01` 同类问题）**：
  1. **同类范围普查与排除依据**：普查 `src/app/` 全部窗口创建与托管入口，共 9 处：
     - `AppSession::new_with_runtime` / `AppSession::new` / `AppSession::new_by_kind`（`src/app/session.mbt`）
     - `DesktopRuntime::create_window` / `DesktopRuntime::create_window_by_kind`、`MultiWindowVirtualHost::open_window` / `MultiWindowVirtualHost::open_window_by_kind`（`src/app/desktop_runtime.mbt`）
     - `VirtualHost::new` / `VirtualHost::new_by_kind`（`src/app/virtual_host.mbt`）
     - `DesktopApp::open_window` / `DesktopApp::open_custom`（`src/app/facade.mbt`）
     - 排除：`src/spine_native/` C-ABI 入口（`prism_window_create` / `prism_window_create_app`）不接收平台参数，由宿主通过既有 `prism_window_set_platform` 在首帧前设置；因此本次修改严格收敛于 `src/app/` 全部同构开窗路径，保持 C-ABI 签名不变。
  2. **结构性修复**：为上述全部 9 个同构开窗入口补充向后兼容可选带默认值参数 `platform~ : @focus.PlatformKind = @focus.PlatformKind::MacOS`，并在 `AppSession::new_with_runtime` 中于 `root(ctx)` 执行前直接传给 `@focus.FocusManager::new(rt, platform~)`；`DesktopApp::open_window` 与 `DesktopApp::open_custom` 改为直接透传 `platform=cfg.platform`，彻底移除首帧后的延迟 `set_window_platform`。
  3. **先红后绿证据（`evidence/cycle-2/`）**：
     - **先红**（修复前运行新增 `DEF-01` 回归测试，`evidence/cycle-2/def01_red_before_fix.txt`）：`test app/facade_test.mbt:491` 在目标断言精确失败：`FAILED: Some(MacOS) != Some(Windows)`（`28 passed, 1 failed`）。
     - **后绿**（修复后运行 `evidence/cycle-2/def01_green_after_fix.txt`）：`src/app` 全部 `30/30` 测试（含 `PlatformKind::{MacOS, Windows}` × `{DesktopApp::open_window, DesktopApp::open_custom}` × `{默认继承, 显式 WindowConfig 覆盖}` 挂载期平台、首帧 `MenuPatch`/`MenuUpdateWire` 修饰键 `MODIFIER_CTRL`/`MODIFIER_META`、主快捷键与错误平台修饰键拒绝、以及 `VirtualHost::new` / `MultiWindowVirtualHost::open_window` 直传 `platform=Windows` 校验）在 `native`、`js`、`wasm-gc` 三后端全部通过。
  4. **接口、格式与全量门禁**：`moon fmt ./src README.mbt.md` 与 `bash scripts/update-mbti.sh` 核对 `src/pkg.generated.mbti` 仅暴露 `pub fn version() -> String`、`src/app/pkg.generated.mbti` 0 泄漏钩子；全量 `bash scripts/ci.sh`（`evidence/cycle-2/ci_full_m01_cycle2.txt`）零警告全绿（Native `169/169`、JS `166/166`、Wasm-GC `166/166`、C11 `tests=28`、macOS `tests=32`、`WINDOWS_STATIC_OK`、`moonbit_init=1`）。
- **实际投入**：活动墙钟 `2m`（`06:44`–`06:46 +0800`，低于预计 `5–10m`）。
- **对照预期的完成情况**：
  1. `DEF-01` 在 `open_window`、`open_custom` 及底层同类入口完成先红后绿闭合且三后端全绿：已达成（证据 `evidence/cycle-2/def01_red_before_fix.txt`、`def01_green_after_fix.txt`）。
  2. `bash scripts/update-mbti.sh` 零漂移、`src/pkg.generated.mbti` 仅含 `version()`、`src/app/pkg.generated.mbti` 0 泄漏钩子，全量 `bash scripts/ci.sh` 零警告通过：已达成（证据 `evidence/cycle-2/ci_full_m01_cycle2.txt`）。
- **进度量的本步值及来源**：建议验收者复验 `M-01` 通过后记 `未达成的编号要求项(down) = 5`（`R1` 达成，剩余 `R2..R6` 共 `5` 项）并退休 `R-03`、`R-04`（风险 `4/6`）。
- **下一步提案及理由**：`M-01` 验收通过后推进至 `M-02.1`（四层 200+ 轮全栈长稳压力与 OS 级 RSS/retain-count 回归套件 + 推送 `origin main` 跑完三平台 CI 实测，退休 `R-05`）。
- **复评或换量提案**：无。
- **向主 agent 提过的问题及得到的回答**：无。
