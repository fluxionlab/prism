# fluxionlab/prism

Prism is the FluxionLab L3 desktop UI framework for **macOS** and **Windows**. It compiles MoonBit application logic ahead-of-time to native code, drives all interior desktop controls through a unified retained 2D GPU scene graph (`@delta` + `@layout` + `@locus`), and integrates directly with native OS windowing, font shaping, IME composition, menus, clipboard, drag-and-drop, and accessibility trees—without Electron, WebViews, or OS child-control trees.

## Package Architecture

`moon.mod` sets `source = "src"` with a strictly acyclic dependency graph:

| Location | Target | Responsibility |
| --- | --- | --- |
| [`src/`](src/pkg.generated.mbti) (`fluxionlab/prism`) | `native`, `js`, `wasm-gc` | Minimal isomorphic root facade exposing `version()` only (never imports native-only packages). |
| [`src/wire/`](src/wire/pkg.generated.mbti) | `native`, `js`, `wasm-gc` | 8-byte aligned little-endian binary wire codecs (`HostEvent`, `FrameCommit`, `A11yUpdate`, `MenuUpdate`, `WindowHandle`). |
| [`src/focus/`](src/focus/pkg.generated.mbti) | `native`, `js`, `wasm-gc` | Window keyboard `FocusRing`, modal/menu `FocusTrap`, platform shortcut matching (`Cmd` on macOS / `Ctrl` on Windows). |
| [`src/editor/`](src/editor/pkg.generated.mbti) | `native`, `js`, `wasm-gc` | Self-drawn `TextEditorState` & `TextEditorView` with UTF-16 selection, blinking caret, undo/redo, clipboard, and IME marked-text protection. |
| [`src/virtual/`](src/virtual/pkg.generated.mbti) | `native`, `js`, `wasm-gc` | Bounded-mount variable-height `VirtualList`, multi-column `VirtualTable` (verified at 100,000 rows), and collapsible `VirtualTree`. |
| [`src/widgets/`](src/widgets/pkg.generated.mbti) | `native`, `js`, `wasm-gc` | Draggable `SplitPane`, smooth `ScrollView`, `OverlayLayer`, `ContextMenu`, `Tooltip`, and semantic `CursorRegistry`. |
| [`src/a11y/`](src/a11y/pkg.generated.mbti) | `native`, `js`, `wasm-gc` | Incremental accessibility semantic tree, world-rect sync, and screen-reader action routing. |
| [`src/shell/`](src/shell/pkg.generated.mbti) | `native`, `js`, `wasm-gc` | Declarative native `MenuBar` diffing and clip-/scroll-aware `DropRouter` with cross-platform path normalization. |
| [`src/app/`](src/app/pkg.generated.mbti) | `native`, `js`, `wasm-gc` | Public desktop facade (`DesktopApp`, `WindowConfig`, `ViewCtx`, `box`/`text`/`static_text`/`button`/`split_pane`/`scroll_view`/`text_editor`/`virtual_list`/`virtual_table`/`virtual_tree`/`drop_zone`/`menu_bar`), multi-window `DesktopRuntime`, and deterministic `VirtualHost`. |
| [`src/spine_native/`](src/spine_native/pkg.generated.mbti) | `native` (`foreign_library`) | Single C-ABI export archive binding only portable ISO C11 vtables, with replaceable business entry [`app_entry.mbt`](src/spine_native/app_entry.mbt) and `prism_window_create_app`. |
| `platforms/shared/` | ISO C11 (`-std=c11`) | Portable wire decoder, 4-party `ShapedTextId` pool, a11y/menu mirrors, multi-window router, and `#borrow`/`#owned` runtime bridge (`prism_spine_bridge.c`). |
| `platforms/macos/` | macOS (Objective-C ARC) | Headless/offscreen `NSWindow` + `PrismHostView` (`NSTextInputClient`, `NSDraggingDestination`), `CoreText`, `MTLTexture`/`CGBitmapContext` persistent backing, `NSMenu`, `NSAccessibility`. |
| `platforms/windows/` | Windows (MSVC C++17) | Win32 Per-Monitor DPI v2 `HWND`, `DirectWrite`, Direct2D/D3D11 (auto WARP fallback), IMM32, `HMENU`/`HACCEL`, COM `IDropTarget`, `UIAutomation`. |

## Quick Start

With compatible checkouts of `fluxionlab/delta`, `fluxionlab/layout`, and `fluxionlab/locus` placed as sibling directories (or supplied via `DELTA_DIR`, `LAYOUT_DIR`, `LOCUS_DIR`):

```bash
# 1. Link read-only upstream workspaces into .deps/{delta,layout,locus}
bash scripts/ensure-deps.sh

# 2. Run documentation, interface, and private-path consistency gate
bash scripts/check-docs.sh

# 3. Run the full CI gate (fmt, .mbti drift, native/js/wasm-gc tests, C11 & native hosts, upstream cleanliness)
bash scripts/ci.sh

# 4. End-to-end clean-clone verification (including custom root swap, release symbol audit, C11 & macOS pixel readback)
bash scripts/verify-clean-clone.sh
```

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

1. Edit [`src/spine_native/app_entry.mbt`](src/spine_native/app_entry.mbt) and replace `fn custom_app_root(ctx : @app.ViewCtx) -> Unit` with your Run-Once root component (no internal framework or platform host edits required).
2. Build the single release archive and discover its exact path via `--output-json`:
   ```bash
   moon build --target native --release --output-json ./src/spine_native
   ```
3. Verify the archive exports **exactly 1** `moonbit_init` definition and all expected `#export_name` symbols (including `prism_window_create_app`):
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
4. Mount your custom root from C11 / macOS / Windows hosts via `prism_bridge_window_create_app(...)` or `PRISM_APP_KIND_CUSTOM` (`100`).

### Option B: Standalone downstream `foreign_library` entry package

Downstream applications importing `fluxionlab/prism/app` can define their own single `supported_targets = "native"` + `pkgtype(kind: "foreign_library")` package exporting `#export_name("prism_*")` entry points, compile it once with `moon build --target native --release`, verify `moonbit_init == 1`, and link against `platforms/shared/` plus `platforms/macos/` or `platforms/windows/`.

## Verified Cross-Platform Support & Endurance Matrix

Measured on GitHub Actions three-platform CI ([`ci.yml`](.github/workflows/ci.yml), verified baseline run **`49674383166`** at commit `92432fa`, `release` archive build, `1000x600` primary workspace with `100,000`-row `VirtualTable` + `1.0x ↔ 2.0x ↔ 1.25x` DPI switching + periodic `3840x2160` 4K caret-blink micro-damage sampling, headless/offscreen rendering):

| Platform / Runner | Verified Layers & Test Counts | 200+/250-Round Endurance Incremental Metrics | Steady-State Memory (Rounds 25..200/250) & Resource Zeroing |
| --- | --- | --- | --- |
| **Linux (`ubuntu-latest`)**<br>Job `153006766512`<br>`PRISM_C11=required` | Native `170/170`, JS `167/167`, Wasm-GC `167/167`, C11 `29` tests (`-std=c11 -Wall -Wextra -Werror`), `WINDOWS_STATIC_OK` | Iso 200r: `layout_hits=176985/648005 (27%)`, `blink4k_max_area=35 px²`, `shaped=78560/78560`<br>C11 250r: `blink4k_max_area=35.0 px²`, `shaped=98035/98035`, `commit_bytes=42.2 MB` | `/proc/self/statm` VmRSS: `35.14 → 35.14 MB` (`drift=0.00 MB`, `slope=0.00 KB/r`, `tail_slope=0.00 KB/r`); `bytes_rc=8210/8210`, `text_live=0`, `a11y_live=0`, `menu_live=0`, `runtime_clean=1` |
| **macOS (`macos-latest`)**<br>Job `153006766607`<br>`PRISM_C11=required`<br>`PRISM_MACOS=required` | Native `170/170`, JS `167/167`, Wasm-GC `167/167`, C11 `29` tests, macOS `33` tests (`-fobjc-arc -Wall -Wextra -Werror`, AppKit + CoreText + Metal/CG) | C11 250r: `shaped=98035/98035`<br>macOS 200r: `layout_hits=173785/626005 (27%)`, `max_scene=839`, `blink4k_max_area=28.0 px²`, `ct_shaped=78560/78560` | `mach_task_basic_info`: C11 `drift=0.05 MB` (`0.21 KB/r`); macOS `212.78 → 201.89 MB` (`drift=-10.89 MB`, `slope=-63.73 KB/r`); `ct_retain_anomalies=0`, `ct_live=0`, `a11y_live=0`, `menu_live=0`, `runtime_clean=1` |
| **Windows (`windows-latest`)**<br>Job `153006766180`<br>`PRISM_WINDOWS=required` | Native `170/170`, JS `167/167`, Wasm-GC `167/167`, MSVC C11 `29` tests, Windows `32` tests (`cl.exe -W4 -WX`, Win32 + DirectWrite + Direct2D/D3D11 WARP + UIA + COM DnD) | C11 250r: `shaped=98035/98035`<br>Windows 200r: `layout_hits=173785/626005 (27%)`, `max_scene=839`, `blink4k_max_area=37.2 px²`, `dw_shaped=78560/78560` | `GetProcessMemoryInfo` (`PrivateUsage`): `192.68 → 192.21 MB` (`drift=-0.47 MB`, `slope=-2.77 KB/r`); `dw_nonzero_final_release=0`, `dw_live=0`, `uia_live=0`, `hmenu_live=0`, `haccel_live=0`, `drop_target_live=0`, `runtime_clean=1` |

## Documentation

- [`docs/agent-project-profile.md`](docs/agent-project-profile.md) — Authoritative project goals, non-goals, package boundaries, performance/lifecycle invariants, and CI gates.
- [`docs/desktop-architecture-overview.md`](docs/desktop-architecture-overview.md) — Full-stack architecture, verified upstream contracts, persistent backing & DPI rules, MoonBit C-FFI ownership, replaceable root archive workflow, and verification matrix.
- [`AGENTS.md`](AGENTS.md) — Repository conventions and contributor rules.
