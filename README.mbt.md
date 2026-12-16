# fluxionlab/prism

Prism is the FluxionLab L3 desktop UI framework for **macOS** and **Windows**. It compiles MoonBit application logic ahead-of-time to native code, drives all interior desktop controls through a unified retained 2D GPU scene graph (`@delta` + `@layout` + `@locus`) with lossless 17-op vector/gradient/shadow/image rasterization, and integrates directly with dual-mode (onscreen VSync swapchain interactive window + headless/offscreen CI) native OS hosts, font shaping, IME composition, menus, clipboard, drag-and-drop, and accessibility trees—without Electron, WebViews, or OS child-control trees.

## Package Architecture

`moon.mod` sets `source = "src"` with **11 MoonBit packages** (10 isomorphic packages + 1 `native`-only `foreign_library` export package) and 3 native platform directories in a strictly acyclic dependency graph:

| Location | Target | Responsibility |
| --- | --- | --- |
| [`src/`](src/pkg.generated.mbti) (`fluxionlab/prism`) | `native`, `js`, `wasm-gc` | Minimal isomorphic root facade exposing `version()` only (never imports native-only packages). |
| [`src/seam/`](src/seam/pkg.generated.mbti) | `native`, `js`, `wasm-gc` | Single authoritative `@layout -> @locus` patch bridge (`apply_layout_patches`, `hide_scene_node_and_clear_text`, `layout_shaped_text_to_locus`) shared by `editor`, `virtual`, `widgets`, and `app`. |
| [`src/wire/`](src/wire/pkg.generated.mbti) | `native`, `js`, `wasm-gc` | 8-byte aligned little-endian binary wire codecs (`HostEvent`, `FrameCommit`, `A11yUpdate`, `MenuUpdate`, `WindowHandle`). |
| [`src/focus/`](src/focus/pkg.generated.mbti) | `native`, `js`, `wasm-gc` | Window keyboard `FocusRing`, modal/menu `FocusTrap`, platform shortcut matching (`Cmd` on macOS / `Ctrl` on Windows). |
| [`src/editor/`](src/editor/pkg.generated.mbti) | `native`, `js`, `wasm-gc` | Self-drawn `TextEditorState` & `TextEditorView` with horizontal/vertical inner scrolling, double-click word / triple-click line selection, ZWJ extended grapheme cluster navigation, UTF-16 selection, blinking caret, undo/redo, clipboard, and IME marked-text protection. |
| [`src/virtual/`](src/virtual/pkg.generated.mbti) | `native`, `js`, `wasm-gc` | Bounded-mount variable-height `VirtualList`, multi-column `VirtualTable` (verified at 100,000 rows), and collapsible `VirtualTree`. |
| [`src/widgets/`](src/widgets/pkg.generated.mbti) | `native`, `js`, `wasm-gc` | Draggable `SplitPane`, smooth `ScrollView`, `OverlayLayer`, `@layout`-measured visible-text `ContextMenu` & hover `Tooltip` (with soft blurred `BoxShadow`), and semantic `CursorRegistry`. |
| [`src/a11y/`](src/a11y/pkg.generated.mbti) | `native`, `js`, `wasm-gc` | Incremental accessibility semantic tree, world-rect sync, and screen-reader action routing. |
| [`src/shell/`](src/shell/pkg.generated.mbti) | `native`, `js`, `wasm-gc` | Declarative native `MenuBar` diffing and clip-/scroll-aware `DropRouter` with cross-platform path normalization. |
| [`src/app/`](src/app/pkg.generated.mbti) | `native`, `js`, `wasm-gc` | Public desktop facade (`DesktopApp`, `WindowConfig`, `ViewCtx`, 13 `.mount()` zero-`ignore(...)` Run-Once builders: `box`/`text`/`static_text`/`button`/`split_pane`/`scroll_view`/`overlay_layer`/`text_editor`/`virtual_list`/`virtual_table`/`virtual_tree`/`drop_zone`/`menu_bar`), flagship `workspace_app_root`, multi-window `DesktopRuntime`, and deterministic `VirtualHost`. |
| [`src/spine_native/`](src/spine_native/pkg.generated.mbti) | `native` (`foreign_library`) | Single C-ABI export archive (33 `#export_name` symbols) binding only portable ISO C11 vtables, with replaceable business entry [`app_entry.mbt`](src/spine_native/app_entry.mbt) (defaulting to `workspace_app_root`), first-frame platform init (`prism_window_create_app_with_platform`), and VSync event coalescing (`prism_window_dispatch_event_only_wire`). |
| `platforms/shared/` | ISO C11 (`-std=c11`) | Portable lossless 17-op `@locus` wire decoder (`prism_wire.{h,c}`), 4-party `ShapedTextId` pool (`prism_text_pool.{h,c}`), RGBA8 image pool (`prism_image_pool.{h,c}`), a11y/menu mirrors, multi-window router, and `#borrow`/`#owned` runtime bridge (`prism_spine_bridge.c`). |
| `platforms/macos/` | macOS (Objective-C ARC) | Dual-mode (onscreen VSync `CAMetalLayer`/`CADisplayLink` interactive window + headless/offscreen CI) `NSWindow` + `PrismHostView` (`NSTextInputClient`, `NSDraggingDestination`), `CoreText`, lossless 17-op Metal/CoreGraphics persistent backing, `NSMenu`, `NSAccessibility`, and standalone [`prism_demo_app.m`](platforms/macos/prism_demo_app.m). |
| `platforms/windows/` | Windows (MSVC C++17) | Dual-mode (onscreen VSync DXGI Flip Model `Present1`/WIC interactive window + headless/offscreen CI) Win32 Per-Monitor DPI v2 `HWND`, `DirectWrite`, lossless 17-op Direct2D/D3D11 (auto WARP fallback + `ClearState()/Flush()` teardown), IMM32, `HMENU`/`HACCEL`, COM `IDropTarget`, `UIAutomation`, and standalone [`prism_demo_app.cpp`](platforms/windows/prism_demo_app.cpp). |

## Quick Start

With compatible checkouts of `fluxionlab/delta`, `fluxionlab/layout`, and `fluxionlab/locus` placed as sibling directories (or supplied via `DELTA_DIR`, `LAYOUT_DIR`, `LOCUS_DIR`):

```bash
# 1. Link read-only upstream workspaces into .deps/{delta,layout,locus}
bash scripts/ensure-deps.sh

# 2. Run documentation, interface, and private-path consistency gate (also run inside scripts/ci.sh)
bash scripts/check-docs.sh

# 3. Run the independent Perceus RC callback-cleanup static audit gate
bash scripts/check-rc-cleanup.sh

# 4. Run the full CI gate (fmt, .mbti drift, check-docs, native/js/wasm-gc tests, C11 & native hosts, prism_demo_app smoke tests, upstream cleanliness)
bash scripts/ci.sh

# 5. End-to-end clean-clone verification (custom .mount() root swap, release symbol audit, C11 & macOS pixel readback)
bash scripts/verify-clean-clone.sh
```

Building the native host tests (`bash scripts/ci.sh` or `bash scripts/test-native-hosts.sh`) also builds the standalone interactive desktop demo binary `prism_demo_app` (macOS) / `prism_demo_app.exe` (Windows) mounting `PRISM_APP_KIND_CUSTOM` (`workspace_app_root` by default), with CLI flags such as `--backend`, `--dark` / `--light` / `--system`, `--width` / `--height`, `--blink-ms`, and `--smoke-exit-after-frames N`.

## Public Application Facade Example

The exact same Run-Once `(ctx : @app.ViewCtx) -> Unit` root runs deterministically on `VirtualHost` (`native`, `js`, `wasm-gc`) and inside the native macOS and Windows hosts:

```mbt check
///|
test "readme: orthogonal DesktopApp facade and custom business root" {
  assert_eq(@prism.version(), "0.1.0")

  let app = @app.DesktopApp::new()
  let custom_root : (@app.ViewCtx) -> Unit = ctx => {
    let clicks = ctx.atom(0)
    @app.box(ctx)
    ..style(
      @layout.flex_column()
      .with_size(@layout.px(360.0), @layout.px(180.0))
      .with_padding(@layout.edges_uniform(12.0))
      .with_gap(@layout.lp_px(8.0), @layout.lp_px(8.0)),
    )
    ..children(c => {
      @app.text(c, () => "Count: " + clicks.get().to_string())
      ..style(@layout.block_style().with_height(@layout.px(24.0)))
      .mount()
      @app.button(c, () => "Increment")
      ..style(
        @layout.block_style().with_size(@layout.px(140.0), @layout.px(36.0)),
      )
      ..on_click(() => clicks.set(clicks.peek() + 1))
      .mount()
    })
    .mount()
  }

  app.register_custom_root(custom_root)
  let win = app
    .open_custom(config=@app.WindowConfig::new(width=360.0, height=180.0))
    .unwrap()
  assert_true(app.last_drawn_texts(win).contains("Count: 0"))

  // Click inside button rect (x=12..152, y=12+24+8=44..80).
  let down = @wire.HostEvent::PointerDown(
    pointer_id=1,
    x=48.0,
    y=60.0,
    button=@locus.MouseButton::Left,
    click_count=1,
    modifiers=0,
  )
  let up = @wire.HostEvent::PointerUp(
    pointer_id=1,
    x=48.0,
    y=60.0,
    button=@locus.MouseButton::Left,
    click_count=1,
    modifiers=0,
  )
  let down_commit = app.dispatch_event(win, down).unwrap()
  assert_true(down_commit.frame_seq >= 0)
  let up_commit = app.dispatch_event(win, up).unwrap()
  assert_true(up_commit.frame_seq >= down_commit.frame_seq)
  assert_true(app.last_drawn_texts(win).contains("Count: 1"))

  // Strict no-next-frame teardown leaves zero leaked scopes, nodes, or shaped texts.
  let close_commit = app.close_window(win).unwrap()
  assert_true(close_commit.frame_seq >= up_commit.frame_seq)
  assert_eq(app.active_window_count(), 0)
  assert_true(app.window_diagnostics(win).unwrap().is_window_strictly_clean())
  assert_true(app.is_runtime_clean())
}
```

## Replaceable Custom Business Root & Release Archive Workflow

MoonBit C exports are non-transitive across packages and each native executable must link **exactly one** `foreign_library` archive (exactly one `moonbit_init` symbol). Prism supports two clean workflows:

### Option A: Replace `src/spine_native/app_entry.mbt` in-place

1. Edit [`src/spine_native/app_entry.mbt`](src/spine_native/app_entry.mbt) and replace `fn custom_app_root(ctx : @app.ViewCtx) -> Unit` (which defaults to the flagship `@app.workspace_app_root(ctx)` and drives `prism_demo_app`) with your Run-Once `.mount()` root component (no internal framework or platform host edits required).
2. Build the single release archive and discover its exact path via `--output-json`:
   ```bash
   moon build --target native --release --output-json ./src/spine_native
   ```
3. Verify the archive exports **exactly 1** `moonbit_init` definition and all **33** expected `#export_name` symbols (including `prism_window_create_app`, `prism_window_create_app_with_platform`, and `prism_window_dispatch_event_only_wire`):
   - **macOS / Linux**:
     ```bash
     nm -g _build/native/release/build/fluxionlab/prism/spine_native/spine_native.a \
       | grep -E '^[0-9a-fA-F]+[[:space:]]+[Tt][[:space:]]+_?(moonbit_init|prism_window_create_app)$'
     ```
   - **Windows (MSVC Developer Command Prompt)**:
     ```powershell
     dumpbin.exe -nologo -symbols _build\native\release\build\fluxionlab\prism\spine_native\spine_native.lib `
       | Select-String -Pattern 'External\s+\|\s+_?(moonbit_init|prism_window_create_app)\b'
     ```
4. Mount your custom root from C11 / macOS / Windows hosts via `prism_bridge_window_create_app_with_platform(...)`, `prism_bridge_window_create_app(...)`, or `PRISM_APP_KIND_CUSTOM` (`100`), linking `platforms/shared/` (including `prism_image_pool.c`) plus the target native host.

### Option B: Standalone downstream `foreign_library` entry package

Downstream applications importing `fluxionlab/prism/app` can define their own single `supported_targets = "native"` + `pkgtype(kind: "foreign_library")` package exporting `#export_name("prism_*")` entry points, compile it once with `moon build --target native --release`, verify `moonbit_init == 1`, and link against `platforms/shared/` (including `prism_image_pool.c`) plus `platforms/macos/` or `platforms/windows/`.

## Verified Cross-Platform Support & Endurance Matrix

Measured on GitHub Actions three-platform CI ([`ci.yml`](.github/workflows/ci.yml), verified Phase 2 run **`49788769892`** at commit `d91211c6803f77d938c3166160a48426bc738528` (`d91211c`), `release` archive build with `--deny-warn`, `-Werror` / `-WX`):

- **Workload & Conditions**: Flagship `workspace_app_root` (`1000×600` primary workspace with linear/radial gradient toolbar, Bézier vector icon, `PushClipPath` chart card, `WORKSPACE_SHOWCASE_IMAGE_ID` image slot, soft blurred shadow overlays, `@layout`-measured visible-text `ContextMenu` & hover `Tooltip`, single-/multi-line self-drawn editors with internal scrolling, double-click word selection & Chinese IME, `100,000`-row `VirtualTable`, native `MenuBar`, file drop dock, and `A11yTree`) + `400×300@2x` companion window, `1.0x ↔ 2.0x ↔ 1.25x` DPI switching, periodic `3840×2160@1x` 4K caret-blink micro-damage sampling; offscreen automated 200/250-round endurance plus onscreen VSync interactive `prism_demo_app` smoke tests (`1024×680`, 60Hz/ProMotion display-link/timer VSync + caret blink timer).
- **CI vs. Independent Static Audits**: `scripts/ci.sh` executes `scripts/check-docs.sh` on all three runners (`DOCS_CHECK_PASS root_pub=1 app_leaks=0`). The Perceus RC callback-cleanup static audit `scripts/check-rc-cleanup.sh` is an independent local/release gate (`RC_CLEANUP_PASS files=38 audited_structs=25 closure_enums=2 violations=0 unknown=0`) not bundled inside `scripts/ci.sh`.

| Platform / Runner | Verified Layers & Test Counts | 200/250-Round Full-Primitive Endurance Incremental Metrics | Steady-State Memory & 100% Resource Zeroing |
| --- | --- | --- | --- |
| **Linux (`ubuntu-latest`)**<br>Job `153390631757` (`2m32s`)<br>`PRISM_C11=required` | Native `192/192`, JS `189/189`, Wasm-GC `189/189`, C11 `33` tests (`-std=c11 -Wall -Wextra -Werror`), `WINDOWS_STATIC_OK` | Iso 200r: `layout_hits=179805/660455 (27%)`, `max_scene=845`, `blink4k_max_area=35 px²`, `shaped=80960/80960`, `lin_grad=200`, `rad_grad=200`, `path_fill=400`, `path_stroke=400`, `clip_path=200`, `box_shadow=600`, `image_ops=200`, `overlay_text_checks=600`<br>C11 250r: `blink4k_max_area=35.0 px²`, `shaped=101035/101035`, `images=250/250`, `overlay_text_checks=750`, `commit_bytes=45463920 B (43.4 MiB)` | `/proc/self/statm` VmRSS (`r25 → r250`): `35.94 → 35.95 MB` (`drift=0.01 MB`, `slope=0.05 KB/r`, `tail_slope=0.00 KB/r`); `bytes_rc=8827/8827`, `text_live=0`, `image_live=0`, `a11y_live=0`, `menu_live=0`, `runtime_clean=1` |
| **macOS (`macos-latest`)**<br>Job `153390631427` (`2m27s`)<br>`PRISM_C11=required`<br>`PRISM_MACOS=required` | Native `192/192`, JS `189/189`, Wasm-GC `189/189`, C11 `33` tests, macOS `59` tests (`-fobjc-arc -Wall -Wextra -Werror`, AppKit + CoreText + Metal/CG), `prism_demo_app` ×2 smoke (`AUTO/Metal` + `CG-fallback Dark`) | C11 250r: `shaped=101035/101035`, `images=250/250`<br>macOS 200r: `layout_hits=178006/630626 (28%)`, `max_scene=845`, `blink4k_max_area=28.0 px²`, `ct_shaped=80892/80892`, `grad_draws=4424`, `path_draws=8048`, `clip_paths=2012`, `shadow_draws=600`, `image_draws=2012`, `cg_images=200/200`, `overlay_text_checks=600` | `mach_task_basic_info`: C11 (`r25 → r250`) `35.25 → 35.31 MB` (`drift=0.06 MB`, `slope=0.28 KB/r`, `tail_slope=0.00 KB/r`); macOS (`r25 → r200`) `220.38 → 198.06 MB` (`drift=-22.31 MB`, `slope=-130.56 KB/r`); `bytes_rc=7550/7550`, `ct_retain_anomalies=0`, `ct_live=0`, `image_live=0`, `cg_image_live=0`, `a11y_live=0`, `menu_live=0`, `runtime_clean=1` |
| **Windows (`windows-latest`)**<br>Job `153390631930` (`3m18s`)<br>`PRISM_WINDOWS=required` | Native `192/192`, JS `189/189`, Wasm-GC `189/189`, MSVC C11 `33` tests, Windows `64` tests (`cl.exe -W4 -WX`, Win32 + DirectWrite + Direct2D/D3D11 WARP + UIA + COM DnD), `prism_demo_app.exe` ×2 smoke (`AUTO/DXGI` + `WIC/GDI Dark`) | C11 250r: `shaped=101035/101035`, `images=250/250`<br>Windows 200r: `layout_hits=178006/630626 (28%)`, `max_scene=845`, `blink4k_max_area=37.2 px²`, `dw_shaped=80892/80892`, `grad_draws=4424`, `path_draws=8048`, `clip_paths=2012`, `shadow_draws=600`, `image_draws=2012`, `d2d_bitmaps=200/200`, `overlay_text_checks=600` | `GetProcessMemoryInfo` (`PrivateUsage`): `r25: 180.13 → r50: 232.31 → r200: 203.72 MB` (`drift=23.59 MB`, steady-state `r50..r200` `steady_drift=-28.59 MB`, `steady_slope=-195.17 KB/r`, `tail_slope=38.08 KB/r`); `bytes_rc=7808/7808`, `dw_nonzero_final_release=0`, `dw_live=0`, `image_live=0`, `d2d_bitmap_live=0`, `solid_brush_live=0`, `swapchain_live=0`, `uia_live=0`, `hmenu_live=0`, `haccel_live=0`, `drop_target_live=0`, `runtime_clean=1` |

## Documentation

- [`docs/agent-project-profile.md`](docs/agent-project-profile.md) — Authoritative project goals, non-goals, package boundaries, performance/lifecycle invariants, and CI gates.
- [`docs/desktop-architecture-overview.md`](docs/desktop-architecture-overview.md) — Full-stack architecture, verified upstream contracts, persistent backing & DPI rules, MoonBit C-FFI ownership, replaceable root archive workflow, and verification matrix.
- [`AGENTS.md`](AGENTS.md) — Repository conventions and contributor rules.
