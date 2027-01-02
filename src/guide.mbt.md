# prism guide

The detailed reference behind the [README](../README.mbt.md). Every `mbt check` block on this page is compiled and run by the test suite.

Prism is the FluxionLab L3 desktop UI framework for **macOS** and **Windows**. It compiles MoonBit application logic ahead-of-time to native code, drives all interior desktop controls through a unified retained 2D GPU scene graph (`@delta` + `@layout` + `@locus` + `@headless`) with lossless 17-op vector/gradient/shadow/image rasterization, and integrates directly with dual-mode (onscreen VSync swapchain interactive window + headless/offscreen CI) native OS hosts, MoonBit-managed image pools (RGBA8, PNG/JPEG, local file), monotonic VSync timers, font shaping, IME composition, menus, clipboard, drag-and-drop, and accessibility trees—without Electron, WebViews, or OS child-control trees.

## Package Architecture

`moon.mod` sets `source = "src"` with **11 MoonBit packages** (10 isomorphic packages + 1 `native`-only `foreign_library` export package) and 3 native platform directories in a strictly acyclic dependency graph:

| Location | Target | Responsibility |
| --- | --- | --- |
| [`src/`](pkg.generated.mbti) (`fluxionlab/prism`) | `native`, `js`, `wasm-gc` | Minimal isomorphic root facade exposing `version()` only (never imports native-only packages). |
| [`src/seam/`](seam/pkg.generated.mbti) | `native`, `js`, `wasm-gc` | Single authoritative `@layout -> @locus` patch bridge (`apply_layout_patches`, `hide_scene_node_and_clear_text`, `layout_shaped_text_to_locus`) shared by `editor`, `virtual`, `widgets`, and `app`. |
| [`src/wire/`](wire/pkg.generated.mbti) | `native`, `js`, `wasm-gc` | 8-byte aligned little-endian binary wire codecs (`HostEvent` including `ExternalFocusChanged`, `CloseRequested`, and `ChildPopupDismissRequested` tag `31`, `FrameCommit`, `A11yUpdate`, `MenuUpdate`, `ImageUpdate` `"PRMI"` v1, `NativeSlotUpdate` `"PRMS"` v1, `WindowHandle`). |
| [`src/focus/`](focus/pkg.generated.mbti) | `native`, `js`, `wasm-gc` | Window keyboard `FocusRing`, modal/menu `FocusTrap`, subtree-scoped (`ShortcutScope::subtree`) & two-phase (`ShortcutPhase::{BeforeCapture, AfterBubble}`) platform shortcut matching (`Cmd` on macOS / `Ctrl` on Windows). |
| [`src/editor/`](editor/pkg.generated.mbti) | `native`, `js`, `wasm-gc` | Self-drawn `TextEditorState` & `TextEditorView` with horizontal/vertical inner scrolling, double-click word / triple-click line selection, ZWJ extended grapheme cluster navigation, UTF-16 selection, blinking caret, undo/redo, clipboard, and IME marked-text protection. |
| [`src/virtual/`](virtual/pkg.generated.mbti) | `native`, `js`, `wasm-gc` | Bounded-mount variable-height `VirtualList`, multi-column `VirtualTable` (verified at 100,000 rows), and collapsible `VirtualTree`. |
| [`src/widgets/`](widgets/pkg.generated.mbti) | `native`, `js`, `wasm-gc` | Draggable `SplitPane` (symmetric `min_*`/`max_first`/`max_second` clamping), smooth `ScrollView` (with layout-synced content bounds), `OverlayLayer`, `@layout`-measured visible-text `ContextMenu` & multiline-wrapping `auto_size` `Popover` / monotonic-clock delayed hover `Tooltip` (with live re-measurement and soft blurred `BoxShadow`), and semantic `CursorRegistry`. |
| [`src/a11y/`](a11y/pkg.generated.mbti) | `native`, `js`, `wasm-gc` | Incremental accessibility semantic tree, world-rect sync, and screen-reader action routing. |
| [`src/shell/`](shell/pkg.generated.mbti) | `native`, `js`, `wasm-gc` | Declarative native `MenuBar` diffing and clip-/scroll-aware `DropRouter` with cross-platform path normalization. |
| [`src/app/`](app/pkg.generated.mbti) | `native`, `js`, `wasm-gc` | Public desktop facade (`DesktopApp`, `WindowConfig`, `ViewCtx`, 13 `.mount()` zero-`ignore(...)` Run-Once builders including `BoxBuilder::{focus_group, focusable, tab_index}`, order-independent `BoxBuilder::a11y`/`children`, `MountedTextEditor::{resync_bound_value, dispose}` with dedicated child-scope bidirectional teardown, frame-level deferred multi-slot focus fallback coalescing, `ViewCtx::register_shortcut(..., target?, phase?)`, pre-allocated `window_handle` / `spawn_token` introspection, `request_open_window(spawn_token?)` / `request_raise_window` / `request_focus_native_slot`, `native_slot` / `on_close_requested` / `on_child_popup_dismiss` scoped hooks, read-only editor collaboration, scoped MoonBit image pool `register_image_{rgba8,encoded,file}` / `update_image_*` / `release_image`, monotonic clock `advance_clock` / `has_active_timers_or_animations`), flagship `workspace_app_root` (with MoonBit-registered `WORKSPACE_SHOWCASE_IMAGE_ID` icon), multi-window `DesktopRuntime`, and deterministic `VirtualHost`. |
| [`src/spine_native/`](spine_native/pkg.generated.mbti) | `native` (`foreign_library`) | Single C-ABI export archive (**59** `#export_name` symbols) binding only portable ISO C11 vtables, public external root & initial window config registration (`register_app_root`, `set_initial_window_config`, `prism_query_initial_window_config`), token-bearing window creation (`prism_window_create_with_token`, `prism_window_create_app_with_token`), two-phase non-reentrant Run-Once first-frame lifecycle drain & backward-compatible lifecycle vtable ABI v3 (`OpenWindow(spawn_token)`, `RaiseWindow`, `FocusNativeSlot`), split overlay plane & `"PRMS"` native slot delta channels, thread-safe wake (`prism_register_wake`/`prism_request_frame`), `"PRMI"` image delta channel, monotonic clock/timer/`last_key_handled` exports, plus backward-compatible [`app_entry.mbt`](spine_native/app_entry.mbt). |
| `platforms/shared/` | ISO C11 (`-std=c11`) | Portable lossless 17-op `@locus`, `"PRMI"` image, and `"PRMS"` native slot wire decoders (`prism_wire.{h,c}`, `prism_native_slot_tree.{h,c}`), 4-party `ShapedTextId` pool (`prism_text_pool.{h,c}`), atomic-upsert RGBA8 image pool (`prism_image_pool.{h,c}`), a11y/menu mirrors, multi-window/split-overlay/wake/lifecycle ABI v3 router, unified C -> MoonBit dispatch depth guard (`prism_bridge_is_in_dispatch`), and `#borrow`/`#owned` runtime bridge (`prism_spine_bridge.c`). |
| `platforms/macos/` | macOS (Objective-C ARC) | Dual-mode (onscreen VSync `CAMetalLayer`/`CADisplayLink` interactive window + headless/offscreen CI) `NSWindow` + 3-layer flipped `NSView` sandwich (Layer 0 `PrismHostView` base plane + Layer 1 `PrismNativeSlotContainerView` per-slot clipped containers with forward slot focus, uncovered `ExternalView` cursor preservation & non-reentrant deduped `prism_macos_host_try_handle_key_equivalent` + Layer 2 transparent click-through `PrismOverlayHostView` with `hitTest:` pass-through, deduped dual-`NSTrackingArea` `mouseMoved:` dispatch and hover cursor shield) & `firstResponder` KVO focus sync (`HostEvent::ExternalFocusChanged`), read-only editor IME/caret/shortcut (`Cmd+Y` `can_redo()`) collaboration, non-activating borderless transparent child `NSPanel` (`NSWindowStyleMaskBorderless \| NSWindowStyleMaskNonactivatingPanel`, CJK IME `markedText` preservation, `HostEvent::ChildPopupDismissRequested`), zero-CG-copy hardware `VideoSurface` slots ([`prism_macos_video.h`](../platforms/macos/prism_macos_video.h): `IOSurface`-backed `CVPixelBufferPool` `'420v'`/`'420f'` + `BT.709`/`BT.601` color matrix switching with matching `CVBufferSetAttachment` + `CVMetalTextureCache` YUV→RGB shader / `IOSurface` fallback & configurable `contentsGravity`), application-level multi-window RunLoop controller ([`prism_macos_app.h`](../platforms/macos/prism_macos_app.h): `prism_macos_app_t`, four-dim `prism_macos_{host,app}_is_busy`, destroy-safe bounded-snapshot `prism_macos_app_schedule_external_drain` with same-cycle render, `CFRunLoopSourceRef` cross-thread wake, deferred lifecycle ABI v3 delegation, `CloseRequested` async interception, `applicationShouldTerminate:` & Pre/Post Tick hooks, full `HEADLESS` compatibility), `CoreText`, ImageIO (`CGImageSource`), lossless 17-op Metal/CoreGraphics persistent backing, `NSMenu`, `NSAccessibility`, `NSDraggingDestination`, and standalone [`prism_demo_app.m`](../platforms/macos/prism_demo_app.m). |
| `platforms/windows/` | Windows (MSVC C++17) | Dual-mode (onscreen VSync DXGI Flip Model `Present1`/WIC interactive window + headless/offscreen CI) Win32 Per-Monitor DPI v2 `HWND`, two-phase deferred lifecycle ABI v3 (`OpenWindow(spawn_token)`, `RaiseWindow`, `FocusNativeSlot`, `SetWindowTitle`, `CloseWindow`) & read-only/non-editor `HIMC` dynamic disassociation (`ImmAssociateContextEx`) + `Ctrl+A/C` collaboration, `DirectWrite`, WIC (`IWICImagingFactory`) PNG/JPEG/file decoding to straight RGBA8, lossless 17-op Direct2D/D3D11 (auto WARP fallback + `ClearState()/Flush()` teardown), monotonic VSync clock sync & AltGr shortcut `WM_CHAR` suppression, IMM32, `HMENU`/`HACCEL`, COM `IDropTarget`, `UIAutomation`, and standalone [`prism_demo_app.cpp`](../platforms/windows/prism_demo_app.cpp). |

## Quick Start

With compatible checkouts of `fluxionlab/delta`, `fluxionlab/layout`, `fluxionlab/locus`, and `fluxionlab/headless` placed as sibling directories (or supplied via `DELTA_DIR`, `LAYOUT_DIR`, `LOCUS_DIR`, `HEADLESS_DIR`):

```bash
# 1. Link read-only upstream workspaces into .deps/{delta,layout,locus,headless}
bash scripts/ensure-deps.sh

# 2. Run the full CI gate (fmt, .mbti drift, check-docs, check-rc-cleanup --self-test & audit,
#    native/js/wasm-gc tests, C11 & native hosts, prism_demo_app smoke tests, out-of-repo
#    external multi-package moon.mod consumer E2E tests, upstream cleanliness)
bash scripts/ci.sh

# 3. Optional: invoke the built-in static gates directly during local iteration
bash scripts/check-docs.sh
bash scripts/check-rc-cleanup.sh --self-test && bash scripts/check-rc-cleanup.sh

# 4. End-to-end clean-clone verification (full ci.sh, custom .mount() root swap, release symbol audit, C11 & macOS pixel readback)
bash scripts/verify-clean-clone.sh
```

Building the native host tests (`bash scripts/ci.sh` or `bash scripts/test-native-hosts.sh`) builds the standalone interactive desktop demo binary `prism_demo_app` (macOS) / `prism_demo_app.exe` (Windows) mounting `PRISM_APP_KIND_CUSTOM` (`workspace_app_root` by default, with its toolbar icon registered directly from MoonBit) and automatically runs [`scripts/test-external-app.sh`](../scripts/test-external-app.sh) against a standalone multi-package external `moon.mod` project created outside the repository. `prism_demo_app` reads initial window defaults from `@spine_native.set_initial_window_config(...)` while honoring explicit CLI overrides such as `--backend`, `--dark` / `--light` / `--system`, `--width` / `--height`, `--blink-ms`, and `--smoke-exit-after-frames N`.

## Public Application Facade Example

The exact same Run-Once `(ctx : @app.ViewCtx) -> Unit` root runs deterministically on `VirtualHost` (`native`, `js`, `wasm-gc`) and inside the native macOS and Windows hosts:

```mbt check
///|
test "guide: orthogonal DesktopApp facade and custom business root" {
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

## MoonBit Image Pool API (`RGBA8` / `PNG` / `JPEG` / File & Scoped Cleanup)

Applications register, update, and release images directly from MoonBit via `ViewCtx` (auto-released when the owning `@delta.OwnerScope` disposes), `AppSession`, `DesktopRuntime`, `DesktopApp`, or `VirtualHost`. Supported sources are:

- **Raw straight RGBA8 pixels**: `register_image_rgba8(width~, height~, bytes, stride?, id?)` / `update_image_rgba8(...)` (validates positive dimensions, stride alignment, overflow, and byte length).
- **Encoded PNG or JPEG bytes**: `register_image_encoded(bytes, id?)` / `update_image_encoded(...)` (decoded on macOS via ImageIO `CGImageSource` and on Windows via WIC `IWICImagingFactory` into straight RGBA8).
- **Local file path**: `register_image_file(path, id?)` / `update_image_file(...)` (UTF-16 wire-safe, rejects empty paths or embedded NULs; invalid/missing files increment host decode error counters without crashing).

Updates transmit over the 8-byte aligned `"PRMI"` v1 incremental channel ahead of `FrameCommit`, atomically replace existing GPU textures on update, and reclaim every native `CGImageRef` / `ID2D1Bitmap` on explicit `release_image`, scope disposal, or window close:

```mbt check
///|
test "guide: MoonBit image pool registration, update, scoped cleanup, and zero-leak close" {
  let show_badge : Ref[@delta.Atom[Bool]?] = Ref(None)
  let rgba_id_ref : Ref[@locus.ImageId?] = Ref(None)
  let badge_id_ref : Ref[@locus.ImageId?] = Ref(None)
  let png_id_ref : Ref[@locus.ImageId?] = Ref(None)

  let red_1x1 = Bytes::from_array([b'\xFF', b'\x20', b'\x40', b'\xFF'])
  let green_1x1 = Bytes::from_array([b'\x10', b'\xE0', b'\x50', b'\xFF'])
  let png_header = Bytes::from_array([
    b'\x89', b'\x50', b'\x4E', b'\x47', b'\x0D', b'\x0A', b'\x1A', b'\x0A', b'\x00',
  ])

  let host = @app.VirtualHost::new(
    ctx => {
      let visible = ctx.atom(true)
      show_badge.val = Some(visible)

      // 1. Register raw RGBA8 pixels and draw them on a scene node.
      let icon_id = ctx
        .register_image_rgba8(width=1, height=1, red_1x1)
        .unwrap()
      rgba_id_ref.val = Some(icon_id)

      // 2. Register encoded PNG bytes and a local asset path.
      png_id_ref.val = Some(ctx.register_image_encoded(png_header).unwrap())
      ignore(ctx.register_image_file("assets/icons/prism-logo.png").unwrap())

      @app.box(ctx)
      ..style(
        @layout.flex_column().with_size(@layout.px(200.0), @layout.px(120.0)),
      )
      ..children(c => {
        @app.box(c)
        ..style(
          @layout.block_style().with_size(@layout.px(32.0), @layout.px(32.0)),
        )
        ..visual(
          @locus.NodeVisual::from_image(@locus.ImageVisual::new(icon_id)),
        )
        .mount()

        // 3. Images registered inside a dynamic subtree auto-release when unmounted.
        c.mount_dynamic(() => visible.get(), sub => {
          let scoped_id = sub
            .register_image_rgba8(width=1, height=1, green_1x1)
            .unwrap()
          badge_id_ref.val = Some(scoped_id)
          @app.box(sub)
          ..style(
            @layout.block_style().with_size(@layout.px(16.0), @layout.px(16.0)),
          )
          ..visual(
            @locus.NodeVisual::from_image(@locus.ImageVisual::new(scoped_id)),
          )
          .mount()
        })
      })
      .mount()
    },
    width=200.0,
    height=120.0,
  )

  let icon_id = rgba_id_ref.val.unwrap()
  let badge_id = badge_id_ref.val.unwrap()
  let png_id = png_id_ref.val.unwrap()
  assert_eq(host.host_image_count(), 4)
  assert_true(host.host_has_image(icon_id))
  assert_true(host.host_has_image(badge_id))

  // Updating pixels emits a PRMI delta and forces a non-noop frame redraw.
  assert_eq(
    host.update_image_rgba8(icon_id, width=1, height=1, green_1x1),
    Ok(()),
  )
  let updated_frame = host.render_frame().unwrap()
  assert_false(updated_frame.is_noop())

  // Unmounting the dynamic subtree automatically releases its scoped image.
  show_badge.val.unwrap().set(false)
  ignore(host.render_frame().unwrap())
  assert_false(host.host_has_image(badge_id))
  assert_eq(host.host_image_count(), 3)

  // Explicit release removes the image on the next frame; close releases all remaining images.
  assert_true(host.release_image(png_id))
  ignore(host.render_frame().unwrap())
  assert_false(host.host_has_image(png_id))
  assert_eq(host.host_image_count(), 2)

  ignore(host.close().unwrap())
  assert_eq(host.image_count(), 0)
  assert_eq(host.host_image_count(), 0)
  assert_true(host.diagnostics().is_all_strictly_clean())
}
```

## External Multi-Package `moon.mod` Desktop App & Packaging Pipeline

MoonBit `1.0.0-rc2` C exports (`#export_name`) are non-transitive across packages (only `#export_name` declarations in the root `foreign_library` target package are retained; subpackage exports are pruned by DCE), and every native executable must link **exactly one** `foreign_library` archive (`moonbit_init == 1`). Prism solves this without requiring downstream apps to fork or edit Prism.

### Option A (Recommended): Standalone Multi-Package External `moon.mod` + Bundling Scripts

1. Create an external multi-package MoonBit module (for example `acme/my_desktop_app` with `src/ui/` and `src/entry/`) depending on `fluxionlab/prism` and the L0–L2 packages your module directly imports (`delta`, `layout`, `locus`; Prism's transitive `fluxionlab/headless` dependency is wired automatically into the generated `moon.work` from `.deps/headless` or `--headless-dir`).
2. In your entry package (e.g. `src/entry/entry.mbt`), configure optional initial native window settings and register your Run-Once root view via `@spine_native`:
   ```moonbit nocheck
   ///|
   pub fn init_desktop_app() -> Unit {
     @spine_native.set_initial_window_config(
       @app.WindowConfig::onscreen(
         title="Acme Studio",
         width=960.0,
         height=640.0,
         min_width=480.0,
         min_height=320.0,
         appearance=@app.WindowAppearance::Dark,
       ),
     )
     @spine_native.register_app_root(@ui.app_root)
   }
   ```
   *(If you do not need custom initial window settings, you can also pass `--root-fn <fn>` directly to a `(@app.ViewCtx) -> Unit` function instead of `--init-fn`.)*
3. Package a standalone **macOS `.app` bundle** (with validated `Info.plist`) using [`scripts/build-macos-app.sh`](../scripts/build-macos-app.sh):
   ```bash
   bash scripts/build-macos-app.sh \
     --app-dir /path/to/my_desktop_app \
     --entry-pkg acme/my_desktop_app/entry \
     --init-fn init_desktop_app \
     --app-name "Acme Studio" \
     --bundle-id com.acme.studio \
     --version 1.0.0 \
     --out-dir ./dist
   ```
   The bundler automatically:
   - invokes [`scripts/gen-external-wrapper.mjs`](../scripts/gen-external-wrapper.mjs) in an isolated temporary workspace to dynamically scan [`src/spine_native/spine_native.mbt`](spine_native/spine_native.mbt) (and any repeatable `--extra-export-pkg <pkg:dir>` packages) and generate a thin root `foreign_library` forwarding package covering all **59** Prism `#export_name` symbols plus forwarded external exports;
   - builds the single release archive and audits `moonbit_init == 1` and `59/59` (plus extra forwarded) exported C symbols via [`scripts/audit-native-symbols.mjs`](../scripts/audit-native-symbols.mjs);
   - compiles and links the macOS native host (AppKit, CoreText, CoreGraphics, CoreFoundation, CoreVideo, AVFoundation, IOSurface, ImageIO, QuartzCore, Metal) and writes a `plutil -lint`-verified `dist/Acme Studio.app/Contents/{Info.plist,MacOS/<bin>}` bundle.

   For hybrid native macOS apps (for example, apps supplying a custom `NSApplication` subclass, Objective-C++/C++20 native bridges consuming `prism_macos_app.h` / `prism_macos_video.h`, or a custom `main()` entrypoint), `scripts/build-macos-app.sh` also supports these optional native extension flags (100% compatible with `--extra-member` and `--extra-export-pkg`):
   - `--principal-class <ClassName>` — validated Objective-C class identifier (`^[A-Za-z_][A-Za-z0-9_]*$`) written to `Info.plist` `NSPrincipalClass` (default: `NSApplication`);
   - `--extra-native-src <file>` — repeatable native source file (`.c`, `.m`, `.mm`, `.cc`, `.cpp`); uses numbered object prefixes to prevent same-basename collisions and automatically links `-lc++` when any `.mm`, `.cc`, or `.cpp` file is provided;
   - `--extra-cflags <flags>` — repeatable extra compiler flags applied to `--extra-native-src` units (supports quoted tokens with spaces);
   - `--extra-cxxflags <flags>` — repeatable extra C++/ObjC++ compiler flags applied **only** to `.mm`/`.cc`/`.cpp` `--extra-native-src` units (for example `-std=c++20 -fno-exceptions -fno-rtti`), never polluting `.c`/`.m` compilation units;
   - `--extra-ldflags <flags>` — repeatable extra linker flags appended when linking the final executable (e.g., `-framework Security -lz`);
   - `--custom-main` — skips the built-in `platforms/macos/prism_demo_app.m` launcher so your `--extra-native-src` provides `main()` (requires at least one `--extra-native-src`).

   For external embedded or headless macOS hosts managed by an outside build system, [`scripts/build-macos-host-lib.sh`](../scripts/build-macos-host-lib.sh) builds a SHA-256 content-addressed cached static library (`libprism_macos_host.a`, containing all shared C11 + macOS host `.m` objects without `prism_demo_app.m`) and prints single-source compiler/linker flags:
   ```bash
   bash scripts/build-macos-host-lib.sh --out-lib ./build/libprism_macos_host.a
   HOST_CFLAGS="$(bash scripts/build-macos-host-lib.sh --print-cflags)"
   HOST_LDFLAGS="$(bash scripts/build-macos-host-lib.sh --print-ldflags)"
   ```
4. Package a standalone **Windows `.exe`** (from an MSVC Developer Command Prompt / `ilammy/msvc-dev-cmd` environment) using [`scripts/build-windows-app.sh`](../scripts/build-windows-app.sh):
   ```bash
   bash scripts/build-windows-app.sh \
     --app-dir /path/to/my_desktop_app \
     --entry-pkg acme/my_desktop_app/entry \
     --init-fn init_desktop_app \
     --app-name "Acme Studio" \
     --out-dir ./dist
   ```
   The Windows bundler uses the same [`scripts/gen-external-wrapper.mjs`](../scripts/gen-external-wrapper.mjs) wrapper generator, audits the COFF archive via [`scripts/audit-native-symbols.mjs`](../scripts/audit-native-symbols.mjs) (`dumpbin.exe`), automatically matches the MoonBit archive CRT (`/MT` vs `/MD`), and links `platforms/shared/` + `platforms/windows/` (DirectWrite, Direct2D/D3D11, WIC `windowscodecs.lib`, IMM32, UIAutomation) into `dist/AcmeStudio.exe`.
5. Run the out-of-repo multi-package integration test yourself at any time:
   ```bash
   bash scripts/test-external-app.sh
   ```
   This scaffolds a multi-package consumer strictly outside the repository in OS temp space (exercising custom root + initial `WindowConfig`, MoonBit RGBA8/PNG/file images, 500ms delayed `Tooltip`, wheel-scrollable multiline `TextEditorView`, native `MenuBar`, `--extra-export-pkg` / `--extra-member`, and on macOS full `--principal-class` + `--extra-native-src` `.mm`/`.cc`/`.cpp`/`.c`/`.m` + `--extra-cflags` + `--extra-cxxflags` + `--extra-ldflags` + `--custom-main` headless `.app` execution, headless embedder CLI builds via `scripts/build-macos-host-lib.sh`, plus negative parameter fail-fast checks) and runs full packaging, pixel readback, and zero-leak verification on Linux, macOS, and Windows (also run automatically inside `scripts/test-native-hosts.sh` and `scripts/ci.sh`).

### Option B: Replace `src/spine_native/app_entry.mbt` in-place

For in-repo prototypes or custom `prism_demo_app` builds:

1. Edit [`src/spine_native/app_entry.mbt`](spine_native/app_entry.mbt) and replace `fn custom_app_root(ctx : @app.ViewCtx) -> Unit` (used as fallback when `@spine_native.register_app_root` has not been called; defaults to `@app.workspace_app_root(ctx)`).
2. Build the single release archive via `--output-json`:
   ```bash
   moon build --target native --release --output-json ./src/spine_native
   ```
3. Audit the release archive for `moonbit_init == 1` and all **59/59** `#export_name` symbols using [`scripts/audit-native-symbols.mjs`](../scripts/audit-native-symbols.mjs):
   - **macOS / Linux**:
     ```bash
     nm -g _build/native/release/build/fluxionlab/prism/spine_native/spine_native.a > /tmp/spine.nm
     node scripts/audit-native-symbols.mjs --mode nm --symbols-file /tmp/spine.nm --spine-mbt src/spine_native/spine_native.mbt
     ```
   - **Windows (MSVC Developer Command Prompt)**:
     ```powershell
     dumpbin.exe -nologo -symbols _build\native\release\build\fluxionlab\prism\spine_native\spine_native.lib > spine.sym
     node scripts/audit-native-symbols.mjs --mode dumpbin --symbols-file spine.sym --spine-mbt src/spine_native/spine_native.mbt
     ```
4. Mount the root via `prism_bridge_window_create_app_with_platform(...)`, `prism_bridge_window_create_app(...)`, or `PRISM_APP_KIND_CUSTOM` (`100`), linking `platforms/shared/` (including `prism_image_pool.c` and `prism_native_slot_tree.c`) plus `platforms/macos/` (`-framework CoreVideo -framework AVFoundation -framework IOSurface -framework ImageIO`) or `platforms/windows/` (`windowscodecs.lib`).

## Verified Cross-Platform Support & Endurance Matrix

Verified on GitHub Actions three-platform CI ([`ci.yml`](../.github/workflows/ci.yml), `release` archive build with `--deny-warn`, `-Werror` / `-WX`):

- **Current Suite Scale**: **Native `393/393`**, **JS `387/387`**, **Wasm-GC `387/387`** (covering all 11/10 MoonBit packages plus the `README.mbt.md` counter `mbt check` doctest and the `src/guide.mbt.md` facade & image-pool `mbt check` doctests), single-archive release symbol audit **`moonbit_init=1 exported=59/59`**, C11 **`55`** roundtrip tests, macOS **`126`** native host tests (+ 2 `prism_demo_app` smoke runs), and Windows **`91`** native host tests (+ 2 `prism_demo_app.exe` smoke runs).
- **Built-In Static Gates in `scripts/ci.sh` & `ci.yml`**: Every run of `scripts/ci.sh` across `ubuntu-latest`, `macos-latest`, and `windows-latest` executes `scripts/check-docs.sh` (`DOCS_CHECK_PASS docs=5 ... root_pub=1 app_leaks=0`, validating Markdown links, HTML `href`/`src` attributes, and canonical GitHub/raw repository URL local-path mappings across `README.mbt.md`, `src/guide.mbt.md`, `AGENTS.md`, `docs/agent-project-profile.md`, and `docs/desktop-architecture-overview.md`), the Perceus RC callback-cleanup static audit `scripts/check-rc-cleanup.sh` (`42` self-test cases, `negative_rejected=30 positive_passed=12` + `42` files / `38` audited structs / `2` closure enums / `violations=0 unknown=0`), release symbol audit (`59/59` exports), and out-of-repo multi-package consumer E2E verification (`scripts/test-external-app.sh`).
- **Endurance Workload & Steady-State Memory Conditions**: Flagship `workspace_app_root` (`1000×600` primary workspace with linear/radial gradient toolbar, Bézier vector icon, `PushClipPath` chart card, MoonBit-registered `WORKSPACE_SHOWCASE_IMAGE_ID` icon, soft blurred shadow overlays, `@layout`-measured visible-text `ContextMenu` & monotonic-clock 500ms hover `Tooltip`, single-/multi-line self-drawn editors with internal scrolling, double-click word selection & Chinese IME, `100,000`-row `VirtualTable`, native `MenuBar`, file drop dock, and `A11yTree`) + `400×300@2x` companion window, `1.0x ↔ 2.0x ↔ 1.25x` DPI switching, periodic `3840×2160@1x` 4K caret-blink micro-damage sampling; offscreen automated 200/250-round endurance (steady-state RSS telemetry below recorded on three-platform CI run `50096134031`), onscreen VSync interactive `prism_demo_app` smoke tests (`1024×680`, `image_draws=1`), and out-of-repo `$TMPDIR` multi-package external `moon.mod` consumer packaging & E2E verification.

| Platform / Runner | Verified Layers & Current Suite Scale | 200/250-Round Full-Primitive Endurance & External Consumer E2E | Steady-State Memory & 100% Resource Zeroing |
| --- | --- | --- | --- |
| **Linux (`ubuntu-latest`)**<br>`PRISM_C11=required` | Native `393/393`, JS `387/387`, Wasm-GC `387/387`, `check-docs` (`docs=5`), `check-rc-cleanup` (`42` self-tests + `42` files / `38` structs / `2` closure enums), C11 `55` tests (`-std=c11 -Wall -Wextra -Werror`), `WINDOWS_STATIC_OK`, external consumer `EXTERNAL_APP_C11_PASS` (`59/59` exports) | Iso 200r: `layout_hits=179805/660455 (27%)`, `max_scene=845`, `blink4k_max_area=35 px²`, `shaped=80960/80960`, `lin_grad=200`, `rad_grad=200`, `path_fill=400`, `path_stroke=400`, `clip_path=200`, `box_shadow=600`, `image_ops=200`, `overlay_text_checks=600`<br>C11 250r: `blink4k_max_area=35.0 px²`, `shaped=101299/101299`, `images=250/250`, `overlay_text_checks=750`, `commit_bytes=45671440 B`<br>External consumer: `images=3`, `draw_image_ops=3`, `tooltip_500ms=1`, `editor_scroll_delta=48.0`, `menu_cmd=1` | `/proc/self/statm` VmRSS (`r25 → r250`): `28.91 → 28.91 MB` (`drift=0.00 MB`, `slope=0.00 KB/r`, `tail_slope=0.00 KB/r`); `bytes_rc` balanced, `text_live=0`, `image_live=0`, `a11y_live=0`, `menu_live=0`, `slot_live=0`, `runtime_clean=1` |
| **macOS (`macos-latest`)**<br>`PRISM_C11=required`<br>`PRISM_MACOS=required` | Native `393/393`, JS `387/387`, Wasm-GC `387/387`, `check-docs` (`docs=5`), `check-rc-cleanup`, C11 `55` tests, macOS `126` tests (`-fobjc-arc -Wall -Wextra -Werror`, AppKit + CoreText + ImageIO + Metal/CG + sandwich/video/popup), `prism_demo_app` ×2 smoke (`AUTO/Metal` + `CG-fallback Dark`, `image_draws=1`), external consumer `MACOS_APP_BUNDLE_OK` + `EXTERNAL_APP_MACOS_PASS` (`59/59` exports) | macOS 200r: `layout_hits=178006/630626 (28%)`, `max_scene=845`, `blink4k_max_area=28.0 px²`, `ct_shaped=80892/80892`, `grad_draws=4424`, `path_draws=8048`, `clip_paths=2012`, `shadow_draws=600`, `image_draws=2012`, `cg_images=200/200`, `overlay_text_checks=600`<br>External `.app`: `image_draws=3`, `appearance=2`, `pixels_ok=1`, `tooltip_500ms=1`, `editor_scroll_delta=48.0`, `ed_diff=24733`, `menu_cmd=1` | `mach_task_basic_info`: C11 (`r25 → r250`) `28.38 → 28.44 MB` (`drift=0.06 MB`, `slope=0.28 KB/r`); macOS (`r25 → r200`) `218.25 → 200.34 MB` (`drift=-17.91 MB`, `slope=-104.78 KB/r`); `ct_retain_anomalies=0`, `ct_live=0`, `image_live=0`, `cg_image_live=0`, `slot_clip_live=0`, `video_*_live=0`, `a11y_live=0`, `menu_live=0`, `runtime_clean=1` |
| **Windows (`windows-latest`)**<br>`PRISM_WINDOWS=required` | Native `393/393`, JS `387/387`, Wasm-GC `387/387`, `check-docs` (`docs=5`), `check-rc-cleanup`, MSVC C11 `55` tests, Windows `91` tests (`cl.exe -W4 -WX`, Win32 + DirectWrite + WIC + Direct2D/D3D11 WARP + IMM32 `HIMC` + UIA + COM DnD), `prism_demo_app.exe` ×2 smoke (`AUTO/DXGI` + `WIC/GDI Dark`, `image_draws=1`), external consumer `WINDOWS_APP_EXE_OK` (`-MT`) + `EXTERNAL_APP_WINDOWS_PASS` (`59/59` exports) | Windows 200r: `layout_hits=178006/630626 (28%)`, `max_scene=845`, `blink4k_max_area=37.2 px²`, `dw_shaped=80892/80892`, `grad_draws=4424`, `path_draws=8048`, `clip_paths=2012`, `shadow_draws=600`, `image_draws=2012`, `d2d_bitmaps=200/200`, `overlay_text_checks=600`<br>External `.exe`: `image_draws=3`, `appearance=2`, `dxgi_swapchain=1`, `pixels_ok=1`, `tooltip_500ms=1`, `editor_scroll_delta=48.0`, `ed_diff=19130`, `menu_cmd=1` | `GetProcessMemoryInfo` (`PrivateUsage`): `r25: 229.70 → r50: 230.55 → r200: 196.95 MB` (`drift=-32.75 MB`, steady-state `r50..r200` `steady_drift=-33.60 MB`, `steady_slope=-229.39 KB/r`, `tail_slope=-17.80 KB/r`); `dw_nonzero_final_release=0`, `dw_live=0`, `image_live=0`, `d2d_bitmap_live=0`, `solid_brush_live=0`, `swapchain_live=0`, `uia_live=0`, `hmenu_live=0`, `haccel_live=0`, `drop_target_live=0`, `runtime_clean=1` |

## Documentation

- [`docs/agent-project-profile.md`](../docs/agent-project-profile.md) — Authoritative project goals, non-goals, package boundaries, performance/lifecycle invariants, and CI gates.
- [`docs/desktop-architecture-overview.md`](../docs/desktop-architecture-overview.md) — Full-stack architecture, verified upstream contracts, MoonBit `"PRMI"` image pool & ImageIO/WIC decoding, monotonic VSync clock & cross-layer input rules, MoonBit C-FFI ownership, external multi-package `.app`/`.exe` packaging workflow, and verification matrix.
- [`AGENTS.md`](../AGENTS.md) — Repository conventions and contributor rules.
