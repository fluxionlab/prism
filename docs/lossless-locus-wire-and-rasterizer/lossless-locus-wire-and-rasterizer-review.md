# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| B-01 | d0 | blocking | D-02 | scripts/verify-clean-clone.sh L561-589 编译 platforms/macos/prism_macos_host.m 时硬编码仅链接原有 5 个共享 C 文件（不含 prism_image_pool.c），而 R-07 明文禁止修改 scripts/verify-clean-clone.sh，R-08 与 C-03 要求 verify-clean-clone.sh 零手工修补通过。若按当前 D-02 将 prism_image_pool_* 实现置于独立编译单元 prism_image_pool.c 并由 prism_macos_host.m 直接调用其外部符号，将在 M-02/M-04 触发未定义符号链接失败，导致核心目标 3 不可达并返工已完成的 M-01/M-02 跨里程碑接口。须在立项期修订 D-02 并以最小编译链接实验证明：在不改动 scripts/verify-clean-clone.sh 且仅链接原有 5 个共享 C 文件时 prism_macos_host.m 可零报错链接运行，同时满足 R-02 在 scripts/test-native-hosts.sh 纳入 prism_image_pool.{h,c}（C11/macOS/Windows 与 C++17 头文件探测）无重复符号与零警告。 | closed | d1: 修订 D-02 采用单符号归属+双链接拓扑兼容（prism_image_pool.h + prism_image_pool_impl.h 经 prism_text_pool.c 编译 + prism_image_pool.c 独立 ABI 探针），经 evidence/d1/exp-b01-dual-link.log 实证 5 文件与 6 文件拓扑及 C++17 探测均零错零警告通过 |
| N-01 | d0 | note | D-04 | Windows 静态门禁 scripts/test-native-hosts.sh L552 禁止在 rasterize_commit_to_backing 函数体内出现 ->Clear(，且 Direct2D 禁止在 BeginDraw 期间对同一 ID2D1DeviceContext 调用 SetTarget；Windows 离屏阴影/混合模式辅助绘制函数须置于 rasterize_commit_to_backing 之外并使用独立 ID2D1DeviceContext 或 CreateCompatibleRenderTarget（且永不对持久背板调用 Clear）。 | note | |
| N-02 | d0 | note | D-04 | macOS rasterize_commit_to_backing 使用翻转 CTM（scale_y = -scale_factor），CGContextDrawImage 在翻转坐标系下默认上下颠倒；实现 DrawImage 时须局部反翻 Y 轴，且 M-02 像素回读测试应使用上下异色非对称 RGBA8 图像验证正向绘制。 | note | |
| N-03 | d0 | note | D-03 | R-05 要求验证首帧挂载期间 platform == Windows 及首帧菜单/快捷键平台语义正确（Ctrl vs Cmd）；若 prism_windows_host_create 改用 prism_bridge_window_create_with_platform 移除原 prism_bridge_window_set_platform 调用，须同步核对更新 scripts/test-native-hosts.sh L608 的静态符号检查列表。 | note | |
| N-04 | d0 | note | R-01 | 设计文档第 4 节风险编号 R-01..R-05 与 Task 编号要求 R-01..R-08 重名，易在验收与运行记录中混淆（如 R-05 兼具两义），建议修订时区分前缀（非阻塞）。 | note | |

---

## 评审结论：立项 d=0（首次立项的评审）

- **结论**：`需要修订`（`design-round` 已推进至 `1/3`，`status` 保持 `立项中`）
- **四条件逐项核验**：
  1. **无未反驳阻塞问题（概念 6）**：**不满足**。存在 1 项阻塞问题 `B-01`（攻击 `D-02`）：`scripts/verify-clean-clone.sh` L561–589 仅硬编码链接原有 5 个 `platforms/shared/*.c`（不含 `prism_image_pool.c`），与 `R-07`（禁改 `scripts/verify-clean-clone.sh`）及 `R-08`/`C-03`（`verify-clean-clone.sh` 零修补通过）存在直接链接冲突，若不在立项期修订 `D-02` 并以最小实验验证，将在 `M-02`/`M-04` 导致未定义符号失败并返工 `M-01`/`M-02`。
  2. **核心目标契约与编号要求确立方式**：**满足**。`C-01`、`C-02`、`C-03` 字段齐全、残余容忍与 Task 一致（`0`），`R-01..R-08` 均有明确确立方式；经源码核验，`.deps/locus/src/display_list/wire_encode.mbt`、`src/app/desktop_runtime.mbt`、`src/app/session.mbt`、`src/editor/view.mbt`、`platforms/macos/prism_macos_text.m` 均支撑 `D-01`、`D-03`、`D-05`、`D-06` 的技术主张。
  3. **真实切片运行、单位成本、估算与硬预算**：**满足**。`evidence/d0/baseline-ci.log` 实证全量基线通过（`ci.sh` 58.1s、C11 29/29、macOS 33/33、Windows 静态 `WINDOWS_STATIC_OK`、`DOCS_CHECK_PASS`），`C = 6` 估算与 `0 美元` 硬预算分开列明。
  4. **风险消除与竖切片**：**满足（除 `B-01` 涉及的 `D-02` 链接兼容义务需在立项期关闭外）**。`R-01`、`R-02` 经源码复核确认已退休，`R-03..R-05` 消除方式与分支明确，`M-01` 为端到端可验收竖切片。
- **修订要求**：主 agent 须先执行 `snapshot design-d0`，针对 `B-01` 修订 `D-02`（并在 `evidence/d1/` 记录最小编译链接实验证据，证明在同时满足 `R-02` 与不改 `scripts/verify-clean-clone.sh` 的双重链接拓扑下均零错误零警告），用 `ledger set B-01 closed ...` 记明处置后再起 `d=1` 独立评审。注意事项 `N-01..N-04` 不阻塞通过，无需写入设计。

---

## 评审结论：立项 d=1（首次立项的评审）

- **结论**：`通过`（`status` 更新为 `实现中`，`next-step` 设定为 `M-01.1`，并初始化验收记录「下一步要达成的结果」）
- **上一轮 `open` 项核验（基于 `diff design-d0`）**：
  - `B-01`（攻击 `D-02`）：**确认 `closed` 成立**。
    - `diff design-d0` 核实主 agent 仅修订了 `D-02`，采用单符号归属 + 双链接拓扑兼容组织：`platforms/shared/prism_image_pool.h` 声明完整公开 API；`platforms/shared/prism_image_pool_impl.h` 保存全部核心 `prism_image_pool_*` 外部符号实现并仅由已纳入 `scripts/verify-clean-clone.sh` L428 & L565 原 5 文件列表的 `platforms/shared/prism_text_pool.c` 编入单一目标文件；`platforms/shared/prism_image_pool.c` 仅定义独立 ABI 探针符号 `prism_image_pool_abi_version(void)`（供 `test_c11_roundtrip.c` 调用，不被 `prism_macos_host.m` 或 `prism_windows_host.cpp` 调用）并纳入 `scripts/test-native-hosts.sh` 的 C11/macOS/Windows 编译与 C++17 头文件探测。
    - 独立评审亲自核验 `scripts/verify-clean-clone.sh` L423–433 & L561–590、`scripts/test-native-hosts.sh` L46 & L176–484 及 `platforms/shared/prism_text_pool.c`，并在临时目录独立复现了 5 文件拓扑（`verify-clean-clone.sh`）、6 文件拓扑（`test-native-hosts.sh` C11 与 macOS）以及 `-std=c++17 -Wall -Wextra -Werror` 头文件探测，均零错误零警告通过（`IND_TOPO_A_PASS`、`IND_TOPO_B_MACOS_PASS`、`IND_TOPO_B_C11_PASS`、`IND_CXX17_PASS`），与 `evidence/d1/exp-b01-dual-link.log` 一致。
    - 该方案同时满足 `R-02`、`R-07`（不改动 `scripts/verify-clean-clone.sh`）与 `R-08`/`C-03`，且在 MSVC `-std:c11 -W4 -WX` 下无空翻译单元与重复符号隐患，未引入新的阻塞问题。
- **四条件逐项核验**：
  1. **无未反驳阻塞问题（概念 6）**：**满足**。`B-01` 已按证据闭合；其余未改动决定 `D-01`、`D-03`、`D-04`、`D-05`、`D-06` 无推翻性的新证据；`N-01..N-04` 为注意事项，不阻塞通过。
  2. **核心目标契约与编号要求确立方式**：**满足**。`C-01`、`C-02`、`C-03` 字段齐全、残余容忍为 `0` 与 Task「价值判断」一致；`R-01..R-08` 均已逐项写明确立方式与覆盖里程碑。
  3. **真实切片运行、单位成本、估算与硬预算**：**满足**。三份契约均在 `evidence/d0/baseline-ci.log` 基线切片上运行并记录计数与单位成本；`C = 6` 标明假设，硬预算 `0 美元` 独立列明。
  4. **风险消除与竖切片**：**满足**。`R-01`、`R-02` 已在立项期退休，`D-02` 链接兼容义务已在立项期实验关闭；`R-03..R-05` 消除方式、里程碑与回退分支明确；`M-01` 为端到端可运行可验收的竖切片。
