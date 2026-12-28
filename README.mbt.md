<h1 align="center">prism</h1>

<p align="center"><strong>Desktop apps without a browser inside.</strong></p>

<p align="center">
  Build for macOS and Windows from one MoonBit codebase.<br>
  Compiled to machine code. No Electron, no web view.
</p>

<p align="center">
  <a href="#see-it-work">See it work</a> ·
  <a href="#what-you-get">What you get</a> ·
  <a href="#ship-an-app">Ship an app</a> ·
  <a href="https://github.com/fluxionlab/prism/blob/main/src/guide.mbt.md">Guide</a>
</p>

---

<p align="center">
  <img src="https://raw.githubusercontent.com/fluxionlab/prism/refs/heads/main/docs/brand/workspace.png" alt="The prism demo workspace on macOS: a file tree, a toolbar and an editable table with 100,000 rows" width="836">
</p>
<p align="center"><sub>The demo app that ships with prism, rendered on macOS. The table has 100,000 rows.</sub></p>

Desktop frameworks usually ask you to choose. Bundle a whole browser and get one codebase, or write the app twice and get something that feels right.

prism is a third option. You write the interface once in MoonBit. prism draws it with the GPU and plugs into the real thing on each system: its fonts, its input methods, its menus, its clipboard, its screen readers.

## See it work

```mbt check
///|
fn counter(ctx : @app.ViewCtx) -> Unit {
  let count = ctx.atom(0)
  @app.box(ctx)
  ..style(
    @layout.flex_column()
    .with_size(@layout.px(360.0), @layout.px(180.0))
    .with_padding(@layout.edges_uniform(12.0))
    .with_gap(@layout.lp_px(8.0), @layout.lp_px(8.0)),
  )
  ..children(c => {
    @app.text(c, () => "Count: " + count.get().to_string())
    ..style(@layout.block_style().with_height(@layout.px(24.0)))
    .mount()
    @app.button(c, () => "Add one")
    ..style(
      @layout.block_style().with_size(@layout.px(140.0), @layout.px(36.0)),
    )
    ..on_click(() => count.set(count.peek() + 1))
    .mount()
  })
  .mount()
}
```

That function is the whole app, and it runs in a real window on both systems. It also runs in memory, so a test can click the button with no window and no flaky UI driver.

<details>
<summary><strong>Show the test</strong></summary>

```mbt check
///|
test "readme: click the button without opening a window" {
  let app = @app.DesktopApp::new()
  app.register_custom_root(counter)
  let window = app
    .open_custom(config=@app.WindowConfig::new(width=360.0, height=180.0))
    .unwrap()
  assert_true(app.last_drawn_texts(window).contains("Count: 0"))

  let (x, y) = (48.0, 60.0)
  let _ = app
    .dispatch_event(
      window,
      @wire.HostEvent::PointerDown(
        pointer_id=1,
        x~,
        y~,
        button=@locus.MouseButton::Left,
        click_count=1,
        modifiers=0,
      ),
    )
    .unwrap()
  let _ = app
    .dispatch_event(
      window,
      @wire.HostEvent::PointerUp(
        pointer_id=1,
        x~,
        y~,
        button=@locus.MouseButton::Left,
        click_count=1,
        modifiers=0,
      ),
    )
    .unwrap()
  assert_true(app.last_drawn_texts(window).contains("Count: 1"))
  let _ = app.close_window(window).unwrap()
}
```

</details>

## What you get

- **Components for serious apps.** Resizable split panes, smooth scrolling, tables and lists tested with 100,000 rows, collapsible trees, context menus, tooltips and modals.
- **A real text editor.** Selection, double-click for a word, undo, copy and paste, emoji, and full input-method support for Chinese, Japanese and Korean.
- **A good desktop citizen.** Native menu bar, Cmd shortcuts on Mac and Ctrl on Windows, drag and drop, dark mode, several windows, and sharp text on every display.
- **Accessible.** Your interface is exposed to screen readers through each system's own accessibility API.
- **Quiet when idle.** Only the part of the window that changed is redrawn. A blinking cursor repaints a cursor, even on a 4K screen.
- **Open to native code.** Embed a native view or video in your window, or add your own Objective-C and C++ to the build on macOS.

## Try the demo

You need the MoonBit toolchain ([the version our CI uses](https://github.com/fluxionlab/prism/blob/main/.github/workflows/ci.yml)), Node.js, and Xcode's command line tools on macOS or Visual Studio's C++ tools on Windows. prism and its four libraries are not on mooncakes.io yet, so check them out side by side:

```bash
for repo in prism delta layout locus headless; do
  git clone https://github.com/fluxionlab/$repo
done
```

```bash
cd prism && bash scripts/ensure-deps.sh && bash scripts/test-native-hosts.sh
```

That runs the native test suite and leaves the demo app from the picture behind. On macOS:

```bash
./_build/native-hosts/prism_demo_app
```

## Ship an app

Keep your app in its own repository. One command turns it into a macOS app bundle:

```bash
bash scripts/build-macos-app.sh \
  --app-dir /path/to/my_app \
  --entry-pkg acme/my_app/entry \
  --init-fn init_desktop_app \
  --app-name "Acme Studio" \
  --bundle-id com.acme.studio \
  --version 1.0.0 \
  --out-dir ./dist
```

`scripts/build-windows-app.sh` does the same for a Windows `.exe`. The [guide](https://github.com/fluxionlab/prism/blob/main/src/guide.mbt.md#external-multi-package-moonmod-desktop-app--packaging-pipeline) shows the project layout and every option.

## Status

Version 0.1.0, under active development. Every push is built and tested on real macOS and Windows machines, including packaging a separate app. The API can still change before 1.0, and Linux desktops are not supported. [Tell us what you want to build](https://github.com/fluxionlab/prism/issues).

More detail: [guide](https://github.com/fluxionlab/prism/blob/main/src/guide.mbt.md) · [architecture](https://github.com/fluxionlab/prism/blob/main/docs/desktop-architecture-overview.md) · [contributor rules](https://github.com/fluxionlab/prism/blob/main/AGENTS.md)

## Part of FluxionLab

One language, [MoonBit](https://www.moonbitlang.com), from the database to the screen. Each project works on its own.

| Project | What it gives you |
| --- | --- |
| [delta](https://github.com/fluxionlab/delta) | State that updates itself, for values and collections |
| [facet](https://github.com/fluxionlab/facet) | Web apps, without a virtual DOM |
| [basis](https://github.com/fluxionlab/basis) | iOS and Android apps with real native views |
| **prism** (you are here) | macOS and Windows desktop apps |
| [axiom](https://github.com/fluxionlab/axiom) | Backends: declare the business rules, keep the data right |
| [layout](https://github.com/fluxionlab/layout) | Flexbox and Grid anywhere, no browser needed |
| [locus](https://github.com/fluxionlab/locus) | 2D scenes that redraw only what changed |
| [headless](https://github.com/fluxionlab/headless) | The hard logic behind lists, trees, text and popovers |
| [facet-benchmark](https://github.com/fluxionlab/facet-benchmark) | facet measured against Solid, Vue and Svelte |

## License

Apache-2.0
