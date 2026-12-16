# Phase 2 M-03.1 最终主干三平台 GitHub Actions CI 终验归档

- **GitHub Actions Run ID**：`49792453491`
- **Workflow**：`CI` (`.github/workflows/ci.yml`)
- **Commit SHA**：`a3e58c13447c0a625546d2299baafaeb87ca11ce` (`main`)
- **URL**：`https://github.com/fluxionlab/prism/actions/runs/49792453491`
- **总结论**：`success`（`gh run watch 49792453491 --exit-status` 退出码 `0`，3/3 作业全部 `success`）
- **文档与静态门禁区分**：三平台 GitHub Actions `scripts/ci.sh` 内置并实测 `scripts/check-docs.sh`（`DOCS_CHECK_PASS docs=4 links=55 scanned_files=142 root_pub=1 app_leaks=0`）；独立静态门禁 `scripts/check-rc-cleanup.sh`（`RC_CLEANUP_PASS files=38 audited_structs=25 closure_enums=2 violations=0 unknown=0`）与 `reference/check-builder-ignore.mjs`（`BUILDER_IGNORE_PASS builders=13 violations=0 unknown=0`）于本机独立执行通过。

## 三平台终验矩阵（零退化核验）

| 作业 / 平台 | Job ID | 耗时 | 结论 | 同构测试（Native / JS / Wasm-GC） | C11 往返 | 原生宿主测试 | 屏幕可见 Demo 烟测 | CI 内置文档门禁 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `check (ubuntu-latest)` | `153403244186` | `2m2s` | `success` | `192` / `189` / `189` | `33` (`bytes_rc=8827/8827`) | `WINDOWS_STATIC_OK` | — | `DOCS_CHECK_PASS` (`docs=4 links=55 scanned_files=142 root_pub=1 app_leaks=0`) |
| `check (macos-latest)` | `153403243378` | `4m17s` | `success` | `192` / `189` / `189` | `33` (`bytes_rc=8827/8827`) | `59` (`MACOS_HOST_PASS`, `bytes_rc=7551/7551`) | `MACOS_DEMO_SMOKE_PASS` ×2（`AUTO/Metal` + `CG-fallback Dark`） | `DOCS_CHECK_PASS` (`docs=4 links=55`) |
| `check (windows-latest)` | `153403244037` | `4m15s` | `success` | `192` / `189` / `189` | `33` (`bytes_rc=8827/8827`) | `64` (`WINDOWS_HOST_PASS`, `bytes_rc=7805/7805`) | `WINDOWS_DEMO_SMOKE_PASS` ×2（`AUTO/DXGI` + `WIC/GDI Dark`） | `DOCS_CHECK_PASS` (`docs=4 links=55`) |

## 终验四层 200/250 轮全图元长稳零泄漏复验

- **同构三后端（200r）**：`ENDURANCE_200_ISO_PASS rounds=200 layout_hits=179805/660455 (27%) max_scene=845 blink4k_max_area=35 shaped=80960/80960 lin_grad=200 rad_grad=200 path_fill=400 path_stroke=400 clip_path=200 box_shadow=600 image_ops=200 overlay_text_checks=600 runtime_clean=true`
- **C11 桥接（250r）**：
  - `ubuntu-latest`：`drift_mb=0.01 slope_kb_r=0.05 tail_slope_kb_r=0.00 image_live=0 a11y_live=0 menu_live=0 text_live=0 runtime_clean=1`
  - `macos-latest`：`drift_mb=0.08 slope_kb_r=0.36 tail_slope_kb_r=0.16 image_live=0 a11y_live=0 menu_live=0 text_live=0 runtime_clean=1`
  - `windows-latest`：`drift_mb=0.19 slope_kb_r=0.85 tail_slope_kb_r=-110.36 image_live=0 a11y_live=0 menu_live=0 text_live=0 runtime_clean=1`
- **macOS 原生宿主（200r）**：`ENDURANCE_200_MACOS_PASS rss_mb=[r0:210.25,r25:220.55,r50:220.61,r100:220.67,r150:220.66,r200:220.69] drift_mb=0.14 slope_kb_r=0.82 ct_retain_anomalies=0 ct_live=0 image_live=0 cg_image_live=0 a11y_live=0 menu_live=0 runtime_clean=1`
- **Windows 原生宿主（200r）**：`ENDURANCE_200_WINDOWS_PASS private_mb=[r0:111.03,r25:196.76,r50:198.13,r100:168.76,r150:198.57,r200:193.95] drift_mb=-2.81 steady_drift_mb=-4.18 steady_slope_kb_r=-28.56 dw_nonzero_final_release=0 dw_live=0 image_live=0 d2d_bitmap_live=0 uia_live=0 hmenu_live=0 haccel_live=0 drop_target_live=0 solid_brush_live=0 swapchain_live=0 runtime_clean=1`

## 原始证据文件

- `docs/prism-v2-showcase-and-acceptance/evidence/cycle-3/check-builder-ignore.log`
- `docs/prism-v2-showcase-and-acceptance/evidence/cycle-3/check-docs.log`
- `docs/prism-v2-showcase-and-acceptance/evidence/cycle-3/check-rc-cleanup.log`
- `docs/prism-v2-showcase-and-acceptance/evidence/cycle-3/update-mbti.log`
- `docs/prism-v2-showcase-and-acceptance/evidence/cycle-3/ci.log`
- `docs/prism-v2-showcase-and-acceptance/evidence/cycle-3/verify-clean-clone.log`
- `docs/prism-v2-showcase-and-acceptance/evidence/cycle-3/run-id.txt`
- `docs/prism-v2-showcase-and-acceptance/evidence/cycle-3/gh-run-49792453491.json`
- `docs/prism-v2-showcase-and-acceptance/evidence/cycle-3/gh-ubuntu-latest.log`
- `docs/prism-v2-showcase-and-acceptance/evidence/cycle-3/gh-macos-latest.log`
- `docs/prism-v2-showcase-and-acceptance/evidence/cycle-3/gh-windows-latest.log`
