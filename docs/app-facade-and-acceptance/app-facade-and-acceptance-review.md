# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| N-01 | d0 | note | D-01 | VirtualHost 包装单窗口 AppSession（VirtualHost::new 已接受任意 root 闭包），自定义根注册表宜落在 DesktopRuntime/MultiWindowVirtualHost/DesktopApp；同时建议在 facade.mbt 补齐可聚焦节点注册（FocusRing）辅助，使焦点环/陷阱/快捷键门面齐备。 | note | |
| N-02 | d0 | note | D-04 | scripts/test-native-hosts.sh 第 46 行禁止 platforms/shared/ 出现 #include <windows.h>，且第 415–433 行在 windows-latest 上同样编译运行 platforms/shared/test_c11_roundtrip.c。M-02.1 落地 C11 RSS 采样时，Linux 严格 -std=c11 下建议读取 /proc/self/status 的 VmRSS（纯 ISO C11 <stdio.h>），_WIN32 分支不得 #include <windows.h>（可用最小 extern 原型或独立测试辅助），以免触发第 46 行门禁或在 Windows 返回 0 误判失败。 | note | |
| N-03 | d0 | note | D-04 | platforms/macos/test_macos_host.m 在 -fobjc-arc 下运行 200 轮 NSWindow/CoreText/Metal/NSMenu/NSAccessibility 压力循环时，每轮循环体须包裹在独立 @autoreleasepool 块内，避免主线程自动释放池积压导致 RSS 假性线性上升。 | note | |
| N-04 | d0 | note | D-02 | M-03.1 的 scripts/verify-clean-clone.sh 替换 src/spine_native/app_entry.mbt 后，除核对 moonbit_init==1、全部 #export_name 符号与 0..4 内置回归外，须实际经 prism_window_create_app/PRISM_APP_KIND_CUSTOM 在 C11 与 macOS 宿主上验证被替换自定义根的专属文案、点击响应与像素回读。 | note | |


## 评审结论 d=0 | 独立评审

- **结论**：**`通过`**（`blocking: 0`、`note: 4`（`N-01..N-04`）、`out-of-scope: 0`）
- **四项评审条件核验**：
  1. **无未反驳阻塞问题（概念 6）**：成立。独立核查 `src/pkg.generated.mbti`、`src/app/pkg.generated.mbti`、`src/app/roots.mbt`、`src/app/workspace.mbt`、`src/app/session.mbt`、`src/virtual/virtual_list.mbt`、`src/virtual/virtual_tree.mbt`、`src/widgets/`、`src/spine_native/spine_abi.h`、`platforms/macos/prism_macos_text.m`、`platforms/windows/prism_windows_host.h`、`scripts/ci.sh`、`scripts/test-native-hosts.sh` 与 `.github/workflows/ci.yml`，并实测基线二进制 `_build/native-hosts/test_c11_roundtrip`（`0.078s`，`tests=27`）与 `_build/native-hosts/test_macos_host`（`1.470s`，`tests=31`）：
     - 4 个泄漏的 `ViewCtx::on_*` 测试钩子确实仅在 `src/app/roots.mbt` 与 `src/app/workspace.mbt` 内调用，降级无外部破坏；
     - `D-03` 定位的 `+2,317.2 KB/round` Perceus RC 强引用环根因（`workspace.mbt` 6 个跨组件 `Ref` 未置 `None`、`VirtualList` 回调字段不可变且 `key_to_index.clear()` 未替换 100k 桶、`VirtualTree`/`SplitPane`/`ScrollView`/`ContextMenu` 回调字段未在 `on_cleanup` 置空）与源码 100% 吻合；
     - `prism_frame_stats_t` 已完整暴露全部 5 类分层增量指标字段，Windows 已有 `dw_nonzero_final_release_count`，macOS 核验 `CFGetRetainCount(shaped->frame)`（非缓存字体 `CTFontRef`）技术路径合理；
     - 4 条注意事项（`N-01..N-04`）均属实现期注意细节，无概念 6 阻塞后果，不阻塞通过。
  2. **核心目标契约与编号要求确立方式完备**：成立。核心目标 1–3 分别对应 `C1`、`C2`、`C3`，字段（适用条件/应有结果/结束依据、人口权威来源、信任基、未知即失败、残余容忍 `0`、资格化方式、立项切片运行与单位成本）全部齐全，残余容忍与 Task「价值判断」（`0`）一致；编号要求 `R1..R6` 均写明确立方式、判定器与里程碑归属。
  3. **真实切片运行、单位成本、风险转化与预算分离**：成立。`C1`（10 包 + `.mbti` + `spine_native.a` + `ci.sh` `21.0s`）、`C2`（3 类根 500 轮实测、`4.49 ms/round`、且以 `+2,317.2 KB/round` 真实泄漏完成 RSS 判定器负向资格化）、`C3`（4 文档 18 链接 + 私有路径 + 2 处骨架残留负例命中）均在真实切片上运行并有实测计数与单位成本；未验证项全部登记为 `R-03..R-06`；圈数估算 `C = 5` 引用 `Q-07` 实测单位成本并标明假设与校准点，硬预算（`0 美元`，已用 `0 美元`）与估算分开。
  4. **风险清单与首个里程碑竖切**：成立。立项期义务 `R-01`、`R-02` 已在 `d=0` 用 `evidence/d0/e1..e3` 退休（`risks: 2/6`）；`R-03..R-06` 均有明确消除方式与预决分支并排入最早可行里程碑；`M-01` 为真实端到端竖切片，优先消除最高风险 `R-03`（2.3 MB/轮 RC 泄漏）与 `R-04`（根包 `for "test"` 导入 `@app`），同步落地门面收口与可替换自定义业务根原生入口。
- **状态迁移**：`status: 立项中 -> 实现中`，`next-step` 指向 `M-01.1`，并已在验收记录 `app-facade-and-acceptance-acceptance.md` 写入 `M-01.1` 的「下一步要达成的结果」、可二元判定预期与预计投入。
