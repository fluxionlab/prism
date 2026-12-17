# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| N-01 | d0 | note | D-01/REQ-01 & REQ-02 | 基线 src/app/blueprint.mbt:346 仍含 !mods.ctrl() && !mods.meta() && !mods.alt()（归属并行 Q-01，本任务 REQ-10 禁改 src/**）：M-01.2 中 Option+<key> 经 keyDown:->inputContext->insertText: 走 ImeInsertText 可直接写入编辑器，而 macos_dispatch_ns_key_event 直派与 M-03.1 Windows WM_CHAR AltGr（CTRL+ALT）若保留原修饰位则需在宿主派发边界断言（或在 Windows WM_CHAR 仅对 AltGr 字符事件规范化修饰位），避免依赖尚未合入的 Q-01 改动 | note | |
| N-02 | d0 | note | D-05/REQ-06 | platforms/macos/test_macos_host.m:4748-4772 无头多窗口菜单测试下 [NSApp keyWindow]==nil，prism_macos_menu_flush 需在 [NSApp keyWindow]==nil 分支保留 ([NSApp mainMenu]==nil \|\| !menu->has_attached_once) 守卫以防止 win_a 后台更新抢占 win_b；同时 sync_nsmenu_children 与 teardown 须保留/清理第 0 槽 Application Menu 保证 menu_live==0 | note | |
| N-03 | d0 | note | D-02/REQ-03 | platforms/macos/prism_macos_text.m:691 与 866 当前将 line_count 截断至 CTFrameGetLines 的 avail_lines；实现合成末尾空行时，caret_rect 与 hit_test_point 须使用 shaped->line_count 定位合成空行并仅对真实 CTLine（< ct_line_count）调用 CFArrayGetValueAtIndex | note | |


### 评审结论 · d=0（首次立项的评审）

- **结论**：`通过`
- **四项评审条件核验**：
  1. **阻塞问题归零**：0 项 `blocking`、3 项 `note`（`N-01`、`N-02`、`N-03`）、0 项 `out-of-scope`。已独立核查源码（`platforms/macos/{prism_macos_host.m,prism_macos_text.m,prism_macos_menu.m,prism_demo_app.m,test_macos_host.m}`、`platforms/windows/{prism_windows_host.cpp,prism_windows_menu.cpp,prism_demo_app.cpp,test_windows_host.cpp}`、`platforms/shared/{prism_wire.c,prism_text_pool.c,prism_menu_tree.c}`、`src/app/blueprint.mbt`、`scripts/{test-native-hosts.sh,ensure-deps.sh}`、`.github/workflows/ci.yml`）并查验最近 `macos-latest` CI Run `49875578669` 日志（`dl_api=1 dl_ticks=8..11`，证实无头 CI 下 `CADisplayLink` 真实触发，支撑 `D-06` 去除常驻 16ms 备用定时器）。
  2. **验收契约与编号要求**：核心目标 1–3 对应 `C-01`、`C-02`、`C-03`，A 类契约字段齐全，残余容忍均为 `0`（与 Task「价值判断」一致）；`REQ-01..REQ-10` 全部写明可判定确立方式。
  3. **真实切片运行与估算**：`C-01..C-03` 均在真实基线切片运行（`evidence/d0/baseline-ci.log` 62s、`evidence/d0/exp-ensure-deps.log` <1s，复核 `bash scripts/check-docs.sh` 通过），未验证远端行为均列为风险（`R-01..R-03`）；`C=6` 估算引用实测耗时并标明假设，硬预算（`0 美元`）独立列明。
  4. **风险与首里程碑竖切**：已独立核实 `.deps/{delta,layout,locus}` SHA 与 `gh auth status`（`R-04` 退休成立）；`R-01..R-03` 均排入首里程碑 `M-01` 经草稿 PR 三平台 CI 实测退休并附预决定分支；`M-01` 为真实竖切片且步划分合理。
- **状态头更新**：`status: 实现中`，`next-step: M-01.1: 实现共享 C11 溢出/OOM 不变量、MSVC 溢出保护标志、ci.yml delta ref 升级与 ensure-deps.sh _build 链接自愈`。
