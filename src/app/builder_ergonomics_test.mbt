///|
test "ergonomics: .mount() and .handle() build composite UI with zero ignore(...) and clean teardown" {
  let app = @app.DesktopApp::new(platform=@focus.PlatformKind::MacOS)
  let action_btn_ref : Ref[@app.ButtonBuilder?] = Ref(None)
  let status_box_ref : Ref[@app.BoxBuilder?] = Ref(None)
  let subtitle_ref : Ref[@app.TextBuilder?] = Ref(None)
  let editor_ref : Ref[@app.MountedTextEditor?] = Ref(None)
  let drop_ref : Ref[@app.MountedDropZone?] = Ref(None)
  let clicks_ref : Ref[Int32] = Ref(0)
  let accent_ref : Ref[@delta.Atom[Bool]?] = Ref(None)

  let composite_root : (@app.ViewCtx) -> Unit = ctx => {
    let clicks = ctx.atom(0)
    let accent = ctx.atom(false)
    accent_ref.val = Some(accent)

    @app.box(ctx)
    ..style(
      @layout.flex_column()
      .with_size(@layout.px(480.0), @layout.px(320.0))
      .with_padding(@layout.edges_uniform(12.0))
      .with_gap(@layout.lp_px(8.0), @layout.lp_px(8.0)),
    )
    ..background(@locus.Color::from_rgb8(248, 250, 252))
    ..children(root_col => {
      // Zero-ignore static text via .mount()
      @app.static_text(root_col, "Composite Panel")
      ..style(@layout.block_style().with_height(@layout.px(24.0)))
      ..color(@locus.Color::from_rgb8(15, 23, 42))
      .mount()

      // Explicit handle capture via .handle() on BoxBuilder + nested TextBuilder
      let status_box = @app.box(root_col)
      ..style(
        @layout.flex_row()
        .with_height(@layout.px(28.0))
        .with_align_items(@layout.AlignItems::Center)
        .with_gap(@layout.lp_px(8.0), @layout.lp_px(0.0)),
      )
      ..background(@locus.Color::from_rgb8(226, 232, 240))
      ..children(row => {
        let subtitle = @app.text(row, () => "Clicks: " + clicks.get().to_string())
        ..bind_color(() => {
          if accent.get() {
            @locus.Color::from_rgb8(220, 38, 38)
          } else {
            @locus.Color::from_rgb8(30, 41, 59)
          }
        })
        ..a11y(name="Click Counter")
        .handle()
        subtitle_ref.val = Some(subtitle)
      })
      .handle()
      status_box_ref.val = Some(status_box)

      // Zero-ignore interactive button via .mount()
      @app.button(root_col, () => "Primary Mount")
      ..style(
        @layout.block_style().with_size(@layout.px(160.0), @layout.px(32.0)),
      )
      ..colors(
        normal=@locus.Color::from_rgb8(37, 99, 235),
        hover=@locus.Color::from_rgb8(59, 130, 246),
        pressed=@locus.Color::from_rgb8(29, 78, 216),
      )
      ..on_click(() => {
        clicks.set(clicks.peek() + 1)
        clicks_ref.val = clicks.peek()
      })
      .mount()

      // Explicit handle capture via .handle() on ButtonBuilder with reactive normal color + a11y
      let action_btn = @app.button(root_col, () => {
        if accent.get() {
          "Accent On"
        } else {
          "Accent Off"
        }
      })
      ..style(
        @layout.block_style().with_size(@layout.px(160.0), @layout.px(32.0)),
      )
      ..bind_normal_color(() => {
        if accent.get() {
          @locus.Color::from_rgb8(22, 163, 74)
        } else {
          @locus.Color::from_rgb8(71, 85, 105)
        }
      })
      ..on_click(() => accent.set(!accent.peek()))
      ..a11y()
      .handle()
      action_btn_ref.val = Some(action_btn)

      // Zero-ignore drop_zone and text_editor via .mount() and .handle()
      @app.drop_zone(root_col, on_drop=_ev => @shell.DropEffect::Copy).mount()
      let dz = @app.drop_zone(root_col, on_drop=_ev => @shell.DropEffect::Move).handle()
      drop_ref.val = Some(dz)

      @app.text_editor(root_col, initial_text="Note A").mount()
      let ed = @app.text_editor(root_col, initial_text="Note B").handle()
      editor_ref.val = Some(ed)
    })
    .mount()
  }

  app.register_custom_root(composite_root)
  let handle = app
    .open_custom(
      config=@app.WindowConfig::new(
        width=480.0,
        height=320.0,
        scale_factor=2.0,
        platform=@focus.PlatformKind::MacOS,
      ),
    )
    .unwrap()

  // Verify captured handles are valid
  assert_true(status_box_ref.val.unwrap().layout_node().is_valid())
  assert_true(status_box_ref.val.unwrap().scene_node().is_valid())
  assert_true(subtitle_ref.val.unwrap().a11y_node().is_valid())
  assert_true(action_btn_ref.val.unwrap().a11y_node().is_valid())
  assert_true(drop_ref.val.unwrap().target_id.is_valid())
  assert_true(editor_ref.val.unwrap().view.is_alive())

  let texts0 = app.last_drawn_texts(handle)
  assert_true(texts0.contains("Composite Panel"))
  assert_true(texts0.contains("Clicks: 0"))
  assert_true(texts0.contains("Primary Mount"))
  assert_true(texts0.contains("Accent Off"))

  // Click the .mount()-terminated button:
  // padding=12, title=24, gap=8, status_box=28, gap=8 => y = 12 + 24 + 8 + 28 + 8 = 80..112
  ignore(
    app
    .dispatch_event(
      handle,
      @wire.HostEvent::PointerMove(
        pointer_id=1,
        x=40.0,
        y=92.0,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  ignore(
    app
    .dispatch_event(
      handle,
      @wire.HostEvent::PointerDown(
        pointer_id=1,
        x=40.0,
        y=92.0,
        button=@locus.MouseButton::Left,
        click_count=1,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  ignore(
    app
    .dispatch_event(
      handle,
      @wire.HostEvent::PointerUp(
        pointer_id=1,
        x=40.0,
        y=92.0,
        button=@locus.MouseButton::Left,
        click_count=1,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  assert_eq(clicks_ref.val, 1)
  assert_true(app.last_drawn_texts(handle).contains("Clicks: 1"))

  // Trigger the .handle()-captured button via A11y Press action (toggles accent)
  let btn_a11y = action_btn_ref.val.unwrap().a11y_node()
  ignore(
    app
    .send_a11y_action(handle, btn_a11y, @a11y.A11yAction::Press)
    .unwrap(),
  )
  assert_true(app.last_drawn_texts(handle).contains("Accent On"))

  // Close window and verify strict zero-leak cleanup & active_shaped_texts == 0
  let pool = app.host().pool_of(handle).unwrap()
  assert_true(pool.active_count() > 0)
  ignore(app.close_window(handle).unwrap())
  app.clear_roots()
  assert_false(app.runtime().has_root(@app.APP_KIND_CUSTOM))
  assert_eq(app.active_window_count(), 0)
  let diag = app.window_diagnostics(handle).unwrap()
  assert_true(diag.is_strictly_clean())
  assert_true(app.is_runtime_clean())
  assert_eq(pool.active_count(), 0)

  // Also verify single-window VirtualHost::diagnostics().is_all_strictly_clean()
  let vh = @app.VirtualHost::new(composite_root, width=480.0, height=320.0)
  assert_true(vh.last_drawn_texts().contains("Composite Panel"))
  ignore(vh.close().unwrap())
  let vdiag = vh.diagnostics()
  assert_true(vdiag.is_all_strictly_clean())
  assert_eq(vdiag.pool_active_count, 0)
}
