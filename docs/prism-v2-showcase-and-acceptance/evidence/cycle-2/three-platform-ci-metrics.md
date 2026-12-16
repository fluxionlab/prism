# Phase 2 M-02.1 三平台 GitHub Actions CI 实测数据归档

- **GitHub Actions Run ID**：`49788769892`
- **Workflow**：`CI` (`.github/workflows/ci.yml`)
- **Commit SHA**：`d91211c6803f77d938c3166160a48426bc738528` (`main`)
- **URL**：`https://github.com/fluxionlab/prism/actions/runs/49788769892`
- **总结论**：`success`（`gh run watch 49788769892 --exit-status` 退出码 `0`，3/3 作业全部 `success`）
- **构建模式**：MoonBit `native` `--release` 单一归档 + 三后端（`native`/`js`/`wasm-gc`）`--deny-warn` + C11 `-std=c11 -Wall -Wextra -Werror` / MSVC `-std:c11 -W4 -WX` + macOS `-fobjc-arc -Wall -Wextra -Werror` + Windows MSVC `-std:c++17 -W4 -WX`

## 三平台作业与测试矩阵

| 作业 / 平台 | Job ID | 耗时 | 结论 | 同构测试（Native / JS / Wasm-GC） | C11 往返 | 原生宿主测试 | 屏幕可见 Demo 烟测 | 文档 / RC 门禁 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `check (ubuntu-latest)` | `153390631757` | `2m32s` | `success` | `192` / `189` / `189` | `33` (`bytes_rc=8827/8827`) | `WINDOWS_STATIC_OK` | — | `DOCS_CHECK_PASS` (`docs=4 links=44 scanned_files=142 root_pub=1 app_leaks=0`) / `RC_CLEANUP_PASS` |
| `check (macos-latest)` | `153390631427` | `2m27s` | `success` | `192` / `189` / `189` | `33` (`bytes_rc=8827/8827`) | `59` (`MACOS_HOST_PASS`, `bytes_rc=7550/7550`) | `MACOS_DEMO_SMOKE_PASS` ×2（`AUTO/Metal` + `CG-fallback Dark`） | `DOCS_CHECK_PASS` / `RC_CLEANUP_PASS` |
| `check (windows-latest)` | `153390631930` | `3m18s` | `success` | `192` / `189` / `189` | `33` (`bytes_rc=8827/8827`) | `64` (`WINDOWS_HOST_PASS`, `bytes_rc=7808/7808`) | `WINDOWS_DEMO_SMOKE_PASS` ×2（`AUTO/DXGI` + `WIC/GDI Dark`） | `DOCS_CHECK_PASS` / `RC_CLEANUP_PASS` |

## 四层 200/250 轮全图元全栈长稳实测数据

### 1. 同构三后端（200 轮，`1000×600` + `400×300@2x` + 周期 `3840×2160@1x` 4K 采样）
- `ENDURANCE_200_ISO_PASS rounds=200 layout_hits=179805/660455 (27%) scene_recomp=347810 max_scene=845 blink4k_max_area=35 commit_bytes=59513616 shaped=80960/80960 lin_grad=200 rad_grad=200 path_fill=400 path_stroke=400 clip_path=200 box_shadow=600 image_ops=200 overlay_text_checks=600 runtime_clean=true`

### 2. C11 桥接与共享池（250 轮，`1000×600` + `400×300@2x` + 周期 `3840×2160@1x` 4K 采样）
- **Ubuntu (`ubuntu-latest`)**：`rounds=250 layout_hits=203755/783355 (26%) scene_recomp=417585 max_scene=845 blink4k_max_area=35.0 commit_bytes=45463920 shaped=101035/101035 lin_grad=250 rad_grad=250 path_fill=500 path_stroke=500 clip_path=250 box_shadow=750 image_ops=250 images=250/250 overlay_text_checks=750 rss_mb=[r0:28.90,r25:35.94,r50:35.94,r100:35.94,r150:35.95,r200:35.95,r250:35.95] drift_mb=0.01 slope_kb_r=0.05 tail_slope_kb_r=0.00 image_live=0 a11y_live=0 menu_live=0 text_live=0 runtime_clean=1`
- **macOS (`macos-latest`)**：`rss_mb=[r0:27.77,r25:35.25,r50:35.30,r100:35.30,r150:35.31,r200:35.31,r250:35.31] drift_mb=0.06 slope_kb_r=0.28 tail_slope_kb_r=0.00 image_live=0 a11y_live=0 menu_live=0 text_live=0 runtime_clean=1`
- **Windows (`windows-latest`, MSVC)**：`rss_mb=[r0:11.03,r25:10.74,r50:10.78,r100:10.79,r150:11.09,r200:11.01,r250:20.99] drift_mb=10.25 slope_kb_r=46.65 tail_slope_kb_r=101.32 image_live=0 a11y_live=0 menu_live=0 text_live=0 runtime_clean=1`

### 3. macOS 真实原生宿主（200 轮，AppKit + CoreText + Metal/CoreGraphics，`1000×600@1x/1.25x/2x` + 6 次 `3840×2160@1x` 4K 采样）
- **`macos-latest` CI**：`ENDURANCE_200_MACOS_PASS rounds=200 layout_hits=178006/630626 (28%) scene_recomp=383552 max_scene=845 blink4k_max_area=28.0 commit_bytes=47082272 ct_shaped=80892/80892 ct_retain_anomalies=0 grad_draws=4424 path_draws=8048 clip_paths=2012 shadow_draws=600 image_draws=2012 cg_images=200/200 overlay_text_checks=600 rss_mb=[r0:209.95,r25:220.38,r50:220.38,r100:198.08,r150:198.08,r200:198.06] drift_mb=-22.31 slope_kb_r=-130.56 ct_live=0 image_live=0 cg_image_live=0 a11y_live=0 menu_live=0 runtime_clean=1`
- **旗舰工作台像素与交互实测**：`m01_macos_workspace_phase2_showcase_pixels_and_interactions[AUTO/Metal]` 与 `[CG-fallback]` 均通过（`clean=1`）。

### 4. Windows 真实原生宿主（200 轮，Win32 DPI v2 + DirectWrite + Direct2D/D3D11 WARP，`1000×600@1x/1.25x/2x` + 6 次 `3840×2160@1x` 4K 采样）
- **`windows-latest` CI**：`ENDURANCE_200_WINDOWS_PASS rounds=200 layout_hits=178006/630626 (28%) scene_recomp=383552 max_scene=845 blink4k_max_area=37.2 commit_bytes=47082272 dw_shaped=80892/80892 dw_nonzero_final_release=0 solid_brushes=600/600 max_brush_per_host=2 grad_draws=4424 path_draws=8048 clip_paths=2012 shadow_draws=600 image_draws=2012 d2d_bitmaps=200/200 overlay_text_checks=600 private_mb=[r0:111.66,r25:180.13,r50:232.31,r100:200.00,r150:202.20,r200:203.72] ws_mb=[r25:170.33,r200:195.51] drift_mb=23.59 steady_drift_mb=-28.59 steady_slope_kb_r=-195.17 tail_slope_kb_r=38.08 dw_live=0 image_live=0 d2d_bitmap_live=0 uia_live=0 hmenu_live=0 haccel_live=0 drop_target_live=0 solid_brush_live=0 swapchain_live=0 runtime_clean=1`
- **旗舰工作台像素与交互实测（闭合 `C-01` 第 6 项）**：`m01_windows_workspace_phase2_showcase_pixels_and_interactions[AUTO]` 与 `[D3D11-WARP]` 均通过（`clean=1`）。
- **`OOS-01` 闭合结果**：`teardown_graphics_device_and_backing` `ClearState()+Flush()` 与 `allocate_backing_surface` `Flush()` 生效，稳态平台 `r50..r200` 净下降 `-28.59 MB`（`steady_slope_kb_r=-195.17 KB/r < 64.0`），全部 10 项原生与 COM 存活计数为 `0`。

## 原始日志文件位置

- `docs/prism-v2-showcase-and-acceptance/evidence/cycle-2/gh-run-49788769892.json`
- `docs/prism-v2-showcase-and-acceptance/evidence/cycle-2/gh-ubuntu-latest.log`
- `docs/prism-v2-showcase-and-acceptance/evidence/cycle-2/gh-macos-latest.log`
- `docs/prism-v2-showcase-and-acceptance/evidence/cycle-2/gh-windows-latest.log`
- `docs/prism-v2-showcase-and-acceptance/evidence/cycle-2/{check-builder-ignore,check-rc-cleanup,check-docs,ci}.log`
