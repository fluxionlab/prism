# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| B-01 | d0 | blocking | D-03 | 双平面浮层分离跨层接口与状态机不完备，将导致跨层接口返工及核心目标 1 C11/宿主双平面验证不可达：(1) D-08 冻结全部既有 48 个 #export_name 签名，但 D-03 未定义原生 C-ABI（spine_native/prism_spine_bridge）启用 split_overlay_plane 的入口与生效时机（创建期还是创建后回溯已注册 overlay_layers，以及运行期动态注册 OverlayLayer 是否自动继承 OVERLAY_PLANE）；(2) 未定义 split_overlay_plane==true 时 overlay 平面 is_noop、未注册 on_overlay_frame_commit vtable、以及 destroy_wire 销毁路径上 overlay_pending 与双阶段 ack 的状态机语义（若 noop 不发射 overlay commit 而 overlay_pending=true，会永久阻塞 host_confirmed_ids 导致全窗 ShapedTextId 泄漏）。同类检查范围：src/app/session.mbt、src/app/blueprint.mbt、src/spine_native/spine_native.mbt、platforms/shared/prism_spine_bridge.{h,c}。 | open | |
| B-02 | d0 | blocking | D-04 | CloseRequested 放行关闭的跨层销毁与路由表注销契约断链，直接破坏核心目标 1 零泄漏不变量并造成跨层返工：(1) 源码核实 src/app/desktop_runtime.mbt:292-298,336-339,418-446 中 HostEvent::Close 必须由 DesktopRuntime::destroy_window_wire 统一执行（释放 slot.session、递增 generation、active_count 归零并缓存 teardown a11y/menu/image/native_slot wire），而 D-04 仅写「在 AppSession 按既有 Close 语义销毁」，遗漏 DesktopRuntime 槽位回收；(2) 源码核实 platforms/shared/prism_spine_bridge.c:1015-1019 仅在 tag==PRISM_EVENT_TAG_CLOSE 时调用 prism_bridge_window_unregister，但 CloseRequested 拦截（存活）与放行（销毁）在 dispatch_event_wire 均返回 PRISM_OK，D-04 未定义 bridge 判定窗口是否已销毁并按需注销路由表的机制，必然导致 g_routes 泄漏（registered_windows!=0）或误注销存活窗口。同类检查范围：src/app/{session,desktop_runtime}.mbt、src/spine_native/spine_native.mbt、platforms/shared/prism_spine_bridge.c。 | open | |
| B-03 | d0 | blocking | M-01 | 违反评审条件 4「第一个里程碑是竖切片」及「竖切：不接受先横向建完一层的计划」「步的大小」原则，放大整批返工风险：当前 M-01 将核心目标 1 全部 4 个子系统（R-01 跨线程唤醒、R-02 NativeSurfaceSlot+PRMS、R-03 双平面浮层+共享池退休+hit_test_overlay+ExternalFocusChanged、R-04 CloseRequested+lifecycle vtable）打包，且按语言横向切为 M-01.1（4 子系统全部 MoonBit 层，0 行 C-ABI/C11 实跑）与 M-01.2（4 子系统全部 C-ABI/C11/5 处脚本/长稳压测）。最高实现风险 R-03（双平面提交与 prism_text_pool 跨层协同退休）无法在首步端到端验证退休，且每步含 15+ 独立规则易触发合取整批返工。应将首里程碑/首批步骤重构为按能力端到端贯通 wire->app->spine_native->platforms/shared->C11 测试的竖切（首步优先竖切并退休 R-03 或按独立能力拆分为可独立编译实测的竖切步）。 | open | |
| N-01 | d0 | note | D-01 | Windows _WIN32 下无 <windows.h> 的 SRWLOCK/CONDITION_VARIABLE 及 4 个 kernel32 函数前向声明必须严格私有保留在 src/spine_native/spine_stub.c 中，绝不可写入 spine_abi.h，否则 Windows .cpp 宿主同时包含 <windows.h> 与 spine_abi.h 时会引发 C/C++ 声明冲突。 | note | |
| N-02 | d0 | note | D-06 | Windows CI 下 scripts/build-windows-app.sh 通过 to_win_path 传入的 --extra-export-pkg <pkg_import_path>:<pkg_dir> 含盘符冒号（如 acme/demo/ext:C:/...），gen-external-wrapper.mjs 与 audit-native-symbols.mjs 解析时必须按首个冒号分割（indexOf(':')）而非 split(':')；另 scripts/test-native-hosts.sh:205-213 的 C++17 extern "C" 头文件探针建议同步包含 prism_native_slot_tree.h。 | note | |
| N-03 | d0 | note | D-02 | D-02 需在实现前明确 ancestor_clip_world_aabb 返回 None（无裁剪祖先）时 PRMS 槽位裁剪框的表示（与视口求交或 has_clip=0 标志）以及 width<=0 \|\| height<=0 判定不可见的边界；另 evidence/d0/c11-wake-probe.txt 仅存手工摘要，后续最小实验建议保留原始命令与编译器输出。 | note | |

## d0 首次立项评审结论

- **结论**：`需要修订`（`design-round` 已更新为 `1/3`）
- **四项评审条件核对**：
  1. **无未反驳阻塞问题**：未通过（存在 3 项 `open` 阻塞问题：`B-01`、`B-02`、`B-03`；另有 3 项不阻塞的注意事项 `N-01`–`N-03`）。
  2. **核心目标契约与编号要求确立方式**：通过（3 份核心目标契约字段齐全，残余容忍与 Task 价值判断一致为 `0`，`R-01..R-07` 均列明确立方式；核验了 `scripts/check-docs.sh` 与 `scripts/check-rc-cleanup.sh` 实跑结果一致）。
  3. **真实切片运行、单位成本、估算与硬预算**：通过（`check-docs.sh` 154 文件 `<1s`、`check-rc-cleanup.sh` 25 结构体 `<1s`、`moon test ./src/wire ./src/a11y` 32 用例 `2s`、`audit-native-symbols.mjs` 48/48 符号 `<1s`；硬预算 `0 美元` 与估算 `C=6` 分列；注意 `M-01` 步划分调整后 `progress` 初值与 `C` 需同步更新）。
  4. **风险清单与首里程碑竖切**：未通过（风险 `R-01..R-05` 消除方式清晰且立项期义务 `R-01`/`R-02` 已退休，但首里程碑 `M-01` 打包 4 大子系统并按 MoonBit/C 横向切为 `M-01.1`/`M-01.2`，违背「第一个里程碑是竖切片」与「不接受先横向建完一层的计划」，见 `B-03`）。
- **已亲自核实的源码与门禁事实**：
  - `bash scripts/check-docs.sh`：`DOCS_CHECK_PASS docs=4 links=77 scanned_files=154 root_pub=1 app_leaks=0`。
  - `bash scripts/check-rc-cleanup.sh`：`RC_CLEANUP_PASS files=39 audited_structs=25 closure_enums=2 violations=0 unknown=0`。
  - `.deps/locus/src/` 已具备 `BASE_PLANE`、`set_plane`、`flush_frame_by_plane`、`build_display_list_for_plane`、`hit_test_plane_xy`、`hit_test_subtree_xy`、`ancestor_clip_world_aabb`、`local_to_world_rect`。
  - `src/app/desktop_runtime.mbt:292-298,336-339,418-446`、`platforms/shared/prism_spine_bridge.c:1015-1019`、`platforms/shared/prism_text_pool.c:367-603`、`src/spine_native/spine_native.mbt:1767-2300`、`src/wire/codec.mbt:2540-2592`、`scripts/gen-external-wrapper.mjs`、`scripts/audit-native-symbols.mjs`、`scripts/build-windows-app.sh`、`scripts/test-native-hosts.sh`。
- **下一步**：主 agent 存 `design-d1` 快照，按账本逐项处理 `B-01`、`B-02`、`B-03`（`修` 或附证据 `驳`），同步更新受影响的进度量初值与估算 `C`，完成后重新提请首次立项评审。
