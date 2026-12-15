# 验收记录：native-ime-and-workspace-host

## 未闭合缺陷

无未闭合阻塞缺陷（当前里程碑 `M-03` 尚无已发现缺陷；上一里程碑 `M-02` 已在 `cycle=6` 独立验收通过并标为 `已完成`，`R-05` 已退休，`DEF-03`/`DEF-04` 历史已归档于 `retro.md`）。

## 根因与范围

- **本圈复验结论（`cycle=6`）**：在最后一个代码提交 `7bef1b0` 的干净克隆上完整执行 `M-02` 整里程碑验收命令、ASan+UBSan 24/24、负向门禁（`PRISM_WINDOWS=required` 与注入 `NSTextField` 拦截）及 4 组独立对抗探针（直接 `<NSTextInputClient>` `NSAttributedString` / 空串取消与非空 `replacementRange` / `unmarkText` / `>256` 堆扩容 / `doCommandBySelector:` / 非零原点+Live Resize+1.25x DPI+非精确滚轮 / 双工作台多窗并发隔离 / CoreText 尾随 `\n` 与 `max_lines=1`），0 实现缺陷、0 验证缺口，接受闭合 `M-02` 并进入 `M-03`。
- **逃逸与复发判断**：本圈无新增或复发缺陷，无待执行的结构性修改。
- **阻塞判断**：当前无阻塞缺陷。

## 下一步要达成的结果

- **所属里程碑与步**：`M-03` / `M-03.1`（完成本步后保持 `M-03` 为 `开放`；待 `M-03.2` 合并 `origin/main`、三平台 CI 全绿并完成 `gh pr merge` 合入 `main` 后再标 `M-03` `待审`）
- **要成立的不变量**：
  1. **DirectWrite 零重塑形同步布局查询（核心目标 2 / 编号要求 4，D-06）**：
     - `platforms/windows/prism_windows_text.{h,cpp}` 基于 `ShapedTextId` 已缓存的 `IDWriteTextLayout` 实现同步 `caret_rect`、`selection_rects`（折叠区间含中代理 `[k, k)` 一律返回 `count == 0`、非空半代理扩展覆盖完整代理对、支持 `max_rects` 截断返回 `PRISM_ERR_BUFFER_TOO_SMALL`）与 `hit_test_point`（不劈裂 UTF-16 代理对、拒绝非有限浮点），全部查询期间 `dw_measure_calls` 增量为 `0` 且销毁后 `dw_live_count == 0`。
  2. **Windows 原生外骨骼完整接入与可注入 `imm32.lib` 薄层（核心目标 2、3 / 编号要求 6，D-06）**：
     - `platforms/windows/prism_windows_host.{h,cpp}` 接入每窗口交互回调表与 `PRISM_PLATFORM_WINDOWS`（`Ctrl` 主快捷键）；
     - `prism_win_wndproc` 完整处理：`WM_KEYDOWN` / `WM_KEYUP` / `WM_CHAR`（正确区分 `Ctrl+<key>` 组合快捷键与普通文本输入，不发生控制码误触发特殊键或重复插字）、`WM_IME_STARTCOMPOSITION` / `WM_IME_COMPOSITION`（读取 `GCS_COMPSTR` / `GCS_CURSORPOS` / `GCS_RESULTSTR`） / `WM_IME_ENDCOMPOSITION` 及按窗口物理 DPI 换算客户区坐标的 `ImmSetCandidateWindow`（经默认绑定真实 `imm32.lib` API、无头测试可注入确定性组合串表并记录 `CANDIDATEFORM` 的薄层函数表 `prism_win_imm_ops_t`）、`SetCapture` / `ReleaseCapture`（在事件派发返回、退出回调期后同步，严禁在回调内重入）与 `WM_CAPTURECHANGED` 失焦安全释放、`TrackMouseEvent(TME_LEAVE)` + `WM_MOUSELEAVE` 移出清空悬停、`WM_MOUSEWHEEL` / `WM_MOUSEHWHEEL`、`LoadCursorW` 五种光标（`Arrow`/`PointingHand`/`IBeam`/`ResizeEW`/`ResizeNS`）动态切换与 `WM_SETCURSOR` 同步，以及 Win32 `CF_UNICODETEXT` 剪贴板读写（含无头 CI 瞬时锁忙有界重试保护）；
     - `platforms/windows/` 严禁使用 Win32 `EDIT` / `BUTTON` / `LISTBOX` / `COMBOBOX` / `RICHEDIT` 子窗口偷换自绘场景图控件，并保持 `N-03` 动态数组跟踪无固定上限截断。
  3. **Windows 端到端测试、构建脚本与三平台草稿 PR 实测（核心目标 1、2、3 / 编号要求 3、7，关闭 `R-06` 证据）**：
     - `platforms/windows/test_windows_host.cpp` 固化并通过：① 与 `VirtualHost` / C11 / macOS 相同的 `APP_KIND_WORKSPACE` 24 步确定性轨迹回放（使用 `Ctrl` 主快捷键）与 `100,000` 行窗口化常数上界逐字段一致；② 嵌套滚动容器内经 `SendMessageW(WM_IME_*)` 驱动中文组合串输入、离屏 D2D/WARP 持久背板像素回读证实下划线真实绘制且提交后擦除、`ImmSetCandidateWindow` 物理 DPI 客户区坐标随滚动偏移与 DPI 热切换（如 `1.0x -> 1.5x/2.0x`）精确平移且 `dw_measure_calls` 增量 `== 0`；③ 组合期间列表同 key `Reorder` 及焦点行滚出至第 `5000` 行再滚回零丢态不断词；④ 提交候选词、四字节 Emoji 代理对输入（不劈裂）、`CF_UNICODETEXT` 剪贴板复制粘贴与 `Ctrl+Z` 撤销一致；⑤ 4K 视口（`3840 × 2160`）仅 `CaretBlinkTick` 光标闪烁单帧重绘面积 `< 1000 px²`、`text_measure_calls == 0`、`dw_measure_calls` 增量 `== 0` 且光标像素真实翻转；⑥ 拖拽分栏越界负坐标移出窗外再松开与 `WM_CAPTURECHANGED` 失焦释放、`Tab`/模态 `FocusTrap`、滚轮静止指针 `IBeam` ↔ `PointingHand` 光标切换与 `WM_MOUSELEAVE` 清理、右键 `ContextMenu`；⑦ 全部关闭销毁后 `@delta`/`@layout`/`@focus`/`@locus` 严格清零、`dw_live == 0`、`bytes_rc` 严格配平、`runtime_clean == 1`；
     - `scripts/test-native-hosts.sh` 在 `WIN_SYS_LIBS` 链接 `imm32.lib`，扩展非 Windows 静态边界检查覆盖 Q-05 新增 DirectWrite/IMM32/`SetCapture`/`TrackMouseEvent`/`CF_UNICODETEXT` 符号并禁止 Win32 子控件偷换，且本机全 7 步 CI 与草稿 PR `#4` 推送后的 GitHub Actions `ubuntu-latest` / `macos-latest` / `windows-latest` 三平台矩阵全绿。
- **输入范围与判定标准**：
  - 本机（macOS）运行 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` 全 7 步零警告通过（含扩展后的 `WINDOWS_STATIC_OK` 与负向 `PRISM_WINDOWS=required` 退出码非零）；
  - 推送 `native-ime-and-workspace-host` 更新草稿 PR `#4`，经 `gh run list --branch native-ime-and-workspace-host --commit "$(git rev-parse HEAD)"` + `gh run watch --exit-status` 等待并取得 `ubuntu-latest`（`PRISM_C11=required`）、`macos-latest`（`PRISM_MACOS=required`）、`windows-latest`（`PRISM_WINDOWS=required`）三平台全绿日志（含 `WINDOWS_HOST_PASS` 及全部新增实测项输出）。
- **本步完成条件**：
  1. 完成 `platforms/windows/prism_windows_text.{h,cpp}`、`platforms/windows/prism_windows_host.{h,cpp}`、`platforms/windows/test_windows_host.cpp` 与 `scripts/test-native-hosts.sh` 改动，不破坏 `src/focus`/`editor`/`virtual`/`widgets` 单向无环边界与任何既有 C11/macOS 测试。
  2. 本地运行 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` 零警告通过、`.deps/{delta,layout,locus}` 零污染。
  3. 提交代码检查点并 `git push origin native-ime-and-workspace-host` 触发草稿 PR `#4` 三平台 CI，等待三平台全部变绿（遇 Windows 编译/测试实测问题在本步内修复并重新推绿），将本机与三平台 CI 实测日志存至 `docs/native-ime-and-workspace-host/evidence/cycle-7/`，保持 `M-03` 为 `开放` 并填写「工作者提案」。
- **下一圈可二元判定的预期**：
  1. `platforms/windows/{prism_windows_text,prism_windows_host,test_windows_host}.{h,cpp}` 与 `scripts/test-native-hosts.sh`（链接 `imm32.lib` + 扩展非 Windows 静态与禁用子控件检查）落地，本机干净克隆运行 `PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh` 全 7 步零警告通过（`WINDOWS_STATIC_OK`、`PRISM_WINDOWS=required` 退出码非零、`.deps/*` 零污染）。
  2. 推送至草稿 PR `#4` 的最新代码提交在 GitHub Actions 取得 `ubuntu-latest`、`macos-latest`、`windows-latest`（MSVC `-std:c11 -W4 -WX` + WARP + `imm32.lib`）三平台矩阵全绿，且 `windows-latest` 实测日志明确证实 `WINDOWS_HOST_PASS`、24 步工作台四端一致与 100k 上界、IMM32 组合下划线离屏像素与物理 DPI 候选框坐标、重排/离屏保活、Emoji/`CF_UNICODETEXT`/`Ctrl+Z`、4K `< 1000 px²` & `0` 重测、跨界拖拽/`WM_CAPTURECHANGED`/`FocusTrap`/滚轮光标切换/`WM_MOUSELEAVE` 及 `dw_live == 0` / `bytes_rc` 配平 / `runtime_clean == 1`（提供关闭 `R-06` 的全部实测证据）。
  3. 保持单向无环包依赖、根包 `src/` 零 native 依赖、`src/spine_native` 与 `platforms/shared` 零 OS 头文件，且零 Win32 `EDIT`/`BUTTON` 子窗口偷换。
- **预计投入**：工作者 `M-03.1` 实现与本地自查约 `18–25m` + 草稿 PR 三平台 CI 实测（含可能 1 次 MSVC/Win32 调试回环）约 `8–15m` + 独立验收（`cycle=7`）约 `6m`。

## 门禁

- **完成应绿且不得退化**：
  - 本机：`PRISM_C11=required PRISM_MACOS=required bash scripts/ci.sh`（全 7 步零警告：`native 137/137`、`js 134/134`、`wasm-gc 134/134`、`moonbit_init == 1`、`C11_ROUNDTRIP_PASS tests=19`、`MACOS_HOST_PASS tests=24`、扩展后 `WINDOWS_STATIC_OK`、`.deps/*` 零污染）；
  - 本机负向：`PRISM_WINDOWS=required bash scripts/test-native-hosts.sh` 在 macOS 上返回非零退出码；
  - 远端三平台 CI（草稿 PR `#4`）：GitHub Actions `ubuntu-latest`（`PRISM_C11=required`）、`macos-latest`（`PRISM_MACOS=required`）、`windows-latest`（`PRISM_WINDOWS=required`，含 `WINDOWS_HOST_PASS`、`dw_live=0`、`bytes_rc` 配平、`runtime_clean=1`）全部 `success`。

## 工作者提案

- **本步完成内容（`M-03.1`，保持 `M-03` 为 `开放`）**：
  1. **DirectWrite 零重塑形同步布局查询（`platforms/windows/prism_windows_text.{h,cpp}`）**：
     - 扩展 `prism_windows_shaped_text_t` 缓存 `default_line_height`、`line_tops`、`line_heights`、`line_start_utf16`、`line_len_utf16`（在 `prism_windows_text_destroy_callback` 与 OOM 路径全量释放），并新增 `caret_rect_calls` / `selection_rects_calls` / `hit_test_calls` 统计计数；
     - 基于缓存 `IDWriteTextLayout` 实现零重塑形的 `prism_windows_text_caret_rect`（`HitTestTextPosition` + 中代理向下对齐 + `max_lines` 截断夹紧）、`prism_windows_text_selection_rects`（`HitTestTextRange` + 折叠选区含中代理 `[4, 4)` 优先返回 `PRISM_OK` 且 `count == 0` 的 `DEF-03` 跨端免疫 + 非空半代理扩展覆盖完整代理对 + 同行多字体回退盒合并 + `max_rects` 截断返回 `PRISM_ERR_BUFFER_TOO_SMALL`）与 `prism_windows_text_hit_test_point`（`HitTestPoint` + 拒绝 `NaN`/`Inf` 返回 `PRISM_ERR_NON_FINITE_FLOAT` + 代理对不劈裂 + 行尾换行符夹紧）。
  2. **Windows 原生外骨骼完整接入与可注入 `imm32.lib` 薄层（`platforms/windows/prism_windows_host.{h,cpp}`）**：
     - 在 `prism_windows_host_create` 注册每窗口交互回调表（`prism_bridge_window_set_interaction_callbacks`）并设置 `prism_bridge_window_set_platform(handle, PRISM_PLATFORM_WINDOWS)`（`Ctrl` 主快捷键），移除 `PRISM_WIN_MAX_TRACKED_IDS = 64` 固定上限改为动态扩容（`N-03`）；
     - 封装默认绑定真实 Win32 `imm32.lib` API（`ImmGetContext`/`ImmReleaseContext`/`ImmGetCompositionStringW`/`ImmSetCandidateWindow`）、无头测试可经 `prism_windows_host_set_imm_ops` 注入确定性组合串表并记录物理 DPI `CANDIDATEFORM`（`CFS_EXCLUDE`）的薄层函数表 `prism_win_imm_ops_t`；
     - `prism_win_wndproc` 完整处理：`WM_KEYDOWN`/`WM_SYSKEYDOWN`/`WM_KEYUP`/`WM_SYSKEYUP`/`WM_CHAR`（`Ctrl` 组合快捷键、`VK_SPACE` + `WM_CHAR(' ')` 防双插、屏蔽 ASCII 控制码与快捷组合字符杜绝 `DEF-04` 类劫持、UTF-16 高低代理双 `WM_CHAR` 拼合四字节 Emoji）、`WM_IME_STARTCOMPOSITION`/`WM_IME_COMPOSITION`（`GCS_RESULTSTR`/`GCS_COMPSTR`/`GCS_CURSORPOS`）/`WM_IME_ENDCOMPOSITION` 及事件派发与 `WM_DPICHANGED`/`WM_SIZE` 后自动按窗口物理 DPI 换算客户区坐标刷新 `ImmSetCandidateWindow`、`SetCapture`/`ReleaseCapture`（严格在事件派发返回、退出回调期后同步防重入）+ `WM_CAPTURECHANGED` 失焦安全释放、`TrackMouseEvent(TME_LEAVE)` + `WM_MOUSELEAVE` 移出清空悬停、`WM_MOUSEWHEEL`/`WM_MOUSEHWHEEL`（`ScreenToClient` 坐标转换）、`LoadCursorW` 五种系统光标与 `WM_SETCURSOR` 同步，以及真实 Win32 `CF_UNICODETEXT` 剪贴板读写（含 8 次有界重试与无头受限环境回退保护）。
  3. **Windows 端到端实测与构建门禁更新（`platforms/windows/test_windows_host.cpp`、`scripts/test-native-hosts.sh`）**：
     - 在 `test_windows_host.cpp` 新增 Test 17–24（总数 `16 -> 24`），逐项覆盖 DirectWrite 零重塑形查询与 `DEF-03` 折叠中代理、Win32 键盘控制码免疫与代理对 `WM_CHAR`、`APP_KIND_WORKSPACE` 24 步确定性轨迹四端一致回放与 100k 窗口化上界、`AUTO` 与 `D3D11-WARP` 双后端 IMM32 组合下划线离屏像素（`1x=108`、滚动 `108`、`2x=432`，提交后归 `0`）与 `1.0x -> 1.5x -> 2.0x` 物理 DPI `ImmSetCandidateWindow` 坐标平移、组合期同 key 重排（`+72px`）与第 `5000` 行离屏滚回零丢态、提交/Emoji/`CF_UNICODETEXT`/`Ctrl+Z`、`3840×2160` 4K WARP 光标闪烁单帧重绘面积 `37.2 px² < 1000 px²` & `0` 重测 & 光标像素 `6 -> 44`、分栏跨界负坐标拖拽/`SetCapture`/`ReleaseCapture`/`WM_CAPTURECHANGED`/`TrackMouseEvent(TME_LEAVE)`/`WM_MOUSELEAVE`/`Tab`+模态 `FocusTrap`/滚轮静止指针 `IBeam`↔`PointingHand`/右键 `ContextMenu`、默认 `imm32.lib` 烟测与全 5 种 `HCURSOR` 核验，以及严格零泄漏销毁；
     - 在 `scripts/test-native-hosts.sh` 中将 `imm32.lib` 加入 `WIN_SYS_LIBS`，添加禁止 Win32 `EDIT`/`BUTTON`/`LISTBOX`/`COMBOBOX`/`RICHEDIT`/`WC_LISTVIEW`/`WC_TREEVIEW` 子控件偷换扫描（双端均执行），并扩展非 Windows 静态符号与 `N-03` 无 64 截断检查。
- **实际投入**：实现与本地自查约 `15m` + GitHub Actions 三平台 CI 实测（`windows-latest` `1m46s` 与 `ubuntu-latest` `1m19s` 一次通过；因 GitHub `macos-latest` arm64 runner 容量拥堵排队取消 4 次，按「资源等待不结束轮次」自动重排队最终第 5 次 `1m52s` 全绿，总等待约 `69m`）。
- **对照预期的完成情况**：
  - 预期 1（Windows 实现 + `imm32.lib` + 扩展静态/禁用子控件检查，本机全 7 步零警告通过、`PRISM_WINDOWS=required` 非零退出、`.deps/*` 零污染）：已完成自测（`docs/native-ime-and-workspace-host/evidence/cycle-7/ci_local.txt`、`docs/native-ime-and-workspace-host/evidence/cycle-7/self_audit.txt`），待验收者干净克隆独立复验。
  - 预期 2（草稿 PR `#4` 三平台 CI 全绿及 `windows-latest` 实测证据关闭 `R-06`）：代码提交 `db048039dd3d3771478799bf22991d13d34076be` 对应 GitHub Actions Run `49581187704`（`https://github.com/fluxionlab/prism/actions/runs/49581187704`）三平台全绿：`ubuntu-latest`（Job `152722028499`，`C11_ROUNDTRIP_PASS tests=19`、`WINDOWS_STATIC_OK`）、`macos-latest`（Job `152722025071`，`MACOS_HOST_PASS tests=24`、`WINDOWS_STATIC_OK`）、`windows-latest`（Job `152722027627`，MSVC `-std:c11/-std:c++17 -MT -W4 -WX` + `imm32.lib` + WARP，`C11_ROUNDTRIP_PASS tests=19`、`WINDOWS_HOST_PASS tests=24 moonbit_init=1 bytes_rc=249/249 active_sessions=0 active_windows=0 runtime_clean=1`、`os_clip=3/5`、`area=37.2 px² < 1000 px²`、`dw_live=0`；证据：`docs/native-ime-and-workspace-host/evidence/cycle-7/ci_three_platform.txt`）。
  - 预期 3（单向无环包依赖、根包 `src/` 零 native 依赖、`src/spine_native` 与 `platforms/shared` 零 OS 头文件、零 Win32 子控件偷换）：已通过正负向自查（`evidence/cycle-7/self_audit.txt`）。
- **进度量的本步值及来源**：`未达成的编号要求项(down)` 仍由验收者独立核定（当前保留 `3`，待 `M-03.2` 合并 `origin/main` 与 `gh pr merge` 合入 `main` 后整体归 `0`）。
- **下一步提案及理由**：建议 `cycle=7` 独立验收接受 `M-03.1`（并依据 Run `49581187704` `windows-latest` 全绿日志退休风险 `R-06`），推进至 `M-03.2`：合并最新 `origin/main`（`git fetch origin && git merge --no-edit origin/main`）、转正 PR `#4`（`gh pr ready`）、确认最终三平台 CI 全绿后执行 `gh pr merge native-ime-and-workspace-host --merge`，标 `M-03` 为 `待审` 交最终验收者在 `origin/main` 干净克隆上完成闭环复验。
- **复评或换量提案**：无（`M-03.1` 一次通过 `windows-latest` MSVC/WARP/IMM32 实测，`R-06` 关键未知项已消除，总估算 `C = 9` 保持充裕）。
- **向主 agent 提过的问题及得到的回答**：无（本步所有设计细节与不变量均已在 Task 与设计文档 `D-03`/`D-04`/`D-06` 中明确）。
