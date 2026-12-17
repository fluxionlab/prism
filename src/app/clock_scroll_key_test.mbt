///|
test "REQ-04 rule 3: declarative @app.scroll_view auto-syncs content size on layout patches and cleans up on unmount" {
  let sv_ref : Ref[@widgets.ScrollView?] = Ref(None)
  let show_extra_ref : Ref[@delta.Atom[Bool]?] = Ref(None)
  let base_height_ref : Ref[@delta.Atom[Double]?] = Ref(None)
  let show_dyn_ref : Ref[@delta.Atom[Bool]?] = Ref(None)
  let dyn_sv_ref : Ref[@widgets.ScrollView?] = Ref(None)

  let host = @app.VirtualHost::new(width=400.0, height=320.0, ctx => {
    let show_extra = ctx.atom(false)
    let base_height = ctx.atom(80.0)
    let show_dyn = ctx.atom(true)
    show_extra_ref.val = Some(show_extra)
    base_height_ref.val = Some(base_height)
    show_dyn_ref.val = Some(show_dyn)

    @app.box(ctx)
    ..style(
      @layout.flex_column()
      .with_size(@layout.px(400.0), @layout.px(320.0))
      .with_padding(@layout.edges_uniform(12.0))
      .with_row_gap(@layout.lp_px(12.0)),
    )
    ..children(body => {
      // Auto-measured vertical ScrollView (`content_height=None`) at (12, 12, 260, 120).
      let sv = @app.scroll_view(
        body,
        config=@widgets.ScrollViewConfig::new(
          viewport_width=260.0,
          viewport_height=120.0,
          content_width=None,
          content_height=None,
          smooth_scroll=false,
          wheel_step_y=40.0,
        ),
        content=sc => {
          @app.box(sc)
          ..bind_style(() => {
            @layout.flex_row()
            .with_size(@layout.px(240.0), @layout.px(base_height.get()))
            .with_flex_shrink(0.0)
          })
          ..background(@locus.Color::from_rgb8(230, 236, 248))
          ..children(rc => @app.static_text(rc, "BaseSection").mount())
          .mount()

          sc.mount_dynamic(() => show_extra.get(), extra_ctx => {
            for i = 0; i < 8; i = i + 1 {
              @app.box(extra_ctx)
              ..style(
                @layout.flex_row()
                .with_size(@layout.px(240.0), @layout.px(40.0))
                .with_flex_shrink(0.0),
              )
              ..background(@locus.Color::from_rgb8(220, 230, 244))
              ..children(rc => {
                @app.static_text(rc, "ExtraRow-" + i.to_string()).mount()
              })
              .mount()
            }
          })
        },
      ).unwrap()
      sv_ref.val = Some(sv)

      // Dynamically unmountable auto-measured ScrollView to ensure disposed entries never linger.
      body.mount_dynamic(() => show_dyn.get(), dyn_ctx => {
        let dsv = @app.scroll_view(
          dyn_ctx,
          config=@widgets.ScrollViewConfig::new(
            viewport_width=200.0,
            viewport_height=60.0,
            content_width=None,
            content_height=None,
            smooth_scroll=false,
          ),
          content=dsc => {
            @app.box(dsc)
            ..style(
              @layout.block_style().with_size(
                @layout.px(180.0),
                @layout.px(150.0),
              ),
            )
            .mount()
          },
        ).unwrap()
        dyn_sv_ref.val = Some(dsv)
      })
    })
    .mount()
  })

  let sv = sv_ref.val.unwrap()
  let show_extra = show_extra_ref.val.unwrap()
  let base_height = base_height_ref.val.unwrap()
  let show_dyn = show_dyn_ref.val.unwrap()
  let dyn_sv = dyn_sv_ref.val.unwrap()

  // Initial Frame 0: 80px <= 120px viewport -> auto-synced, not scrollable.
  assert_eq(sv.content_height(), 80.0)
  assert_eq(sv.max_scroll_y(), 0.0)
  assert_eq(dyn_sv.content_height(), 150.0)
  assert_eq(dyn_sv.max_scroll_y(), 90.0)

  // Wheel scroll while content <= viewport keeps scroll_y at 0.
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerWheel(
        pointer_id=0,
        x=80.0,
        y=60.0,
        delta_x=0.0,
        delta_y=80.0,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  assert_eq(sv.scroll_y(), 0.0)

  // Mount dynamic extra children (+320px -> total 400px > 120px) -> layout patch triggers auto-sync.
  show_extra.set(true)
  let grow_commit = host.render_frame().unwrap()
  assert_false(grow_commit.is_noop())
  assert_true(host.last_stats().layout_patches > 0)
  assert_eq(sv.content_height(), 400.0)
  assert_eq(sv.max_scroll_y(), 280.0)

  // Idle frame: 0 layout patches, strictly no-op.
  let idle_commit = host.send_event(@wire.HostEvent::IdleTick).unwrap()
  assert_eq(host.last_stats().layout_patches, 0)
  assert_true(idle_commit.is_noop())

  // Now wheel scrolling works across the updated 280px range without manual sync calls
  // (`delta_y = 5.0 * wheel_step_y 40.0 = 200.0`).
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerWheel(
        pointer_id=0,
        x=80.0,
        y=60.0,
        delta_x=0.0,
        delta_y=5.0,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  assert_eq(sv.scroll_y(), 200.0)

  // Unmount extra children and resize base_height to 160px (max_scroll_y = 40px):
  // auto-sync updates content_height and clamps scroll_y from 200 -> 40 cleanly.
  show_extra.set(false)
  base_height.set(160.0)
  ignore(host.render_frame().unwrap())
  assert_true(host.last_stats().layout_patches > 0)
  assert_eq(sv.content_height(), 160.0)
  assert_eq(sv.max_scroll_y(), 40.0)
  assert_eq(sv.scroll_y(), 40.0)

  // Dispose dynamic child ScrollView, then trigger another layout patch -> no panic, no stale ref.
  show_dyn.set(false)
  ignore(host.render_frame().unwrap())
  assert_true(dyn_sv.is_disposed())
  base_height.set(200.0)
  ignore(host.render_frame().unwrap())
  assert_eq(sv.content_height(), 200.0)
  assert_eq(sv.max_scroll_y(), 80.0)

  ignore(host.close().unwrap())
  assert_true(host.diagnostics().is_all_strictly_clean())
  assert_eq(host.text_pool().active_count(), 0)
}

///|
test "REQ-04: last_key_handled distinguishes FocusManager/MenuBar shortcuts, unbound AltGr keydown, editor char input, and non-key reset" {
  let focus_hits = Ref(0)
  let menu_hits = Ref(0)
  let editor_ref : Ref[@editor.TextEditorView?] = Ref(None)

  let app = @app.DesktopApp::new(platform=@focus.PlatformKind::Windows)
  let win = app
    .open_window(
      ctx => {
        // Explicit Ctrl+Alt+k shortcut on FocusManager (AltGr chord consumed).
        ignore(
          ctx.register_shortcut(
            @focus.ShortcutCombo::new(
              @focus.KeyCode::char("k"),
              modifiers=@focus.ShortcutModifiers::new(ctrl=true, alt=true),
            ),
            sc => {
              focus_hits.val = focus_hits.val + 1
              sc.consume()
            },
          ),
        )
        // Explicit MenuBar shortcut Ctrl+Shift+m.
        ctx.set_menu_bar((bar, scope) => {
          let m = bar.add_submenu("Tools", scope~)
          let cmd = @shell.MenuCommandId::from_raw(920).unwrap()
          ignore(
            bar.add_action(
              "RunTool",
              cmd,
              parent=m,
              shortcut=@focus.ShortcutCombo::new(
                @focus.KeyCode::char("m"),
                modifiers=@focus.ShortcutModifiers::new(ctrl=true, shift=true),
              ),
              on_command=() => menu_hits.val = menu_hits.val + 1,
              scope~,
            ),
          )
        })
        @app.box(ctx)
        ..style(
          @layout.flex_column().with_size(@layout.px(400.0), @layout.px(200.0)),
        )
        ..children(body => {
          let mounted = @app.text_editor(
            body,
            initial_text="",
            config=@editor.EditorConfig::new(single_line=true),
            style=@editor.EditorViewStyle::new(
              box_style=@layout.flex_column().with_size(
                @layout.px(240.0),
                @layout.px(32.0),
              ),
              text_style=@layout.TextStyle::new(font_size=14.0),
            ),
            focused=true,
            a11y_name="AltGr Key Editor",
          ).handle()
          editor_ref.val = Some(mounted.view)
        })
        .mount()
      },
      config=@app.WindowConfig::new(
        width=400.0,
        height=200.0,
        platform=@focus.PlatformKind::Windows,
      ),
    )
    .unwrap()

  let ed = editor_ref.val.unwrap()
  let altgr_mods = @wire.MODIFIER_CTRL | @wire.MODIFIER_ALT

  // Initial state before any key event: false.
  assert_eq(app.last_key_handled(win), Ok(false))

  // 1. Registered Ctrl+Alt+k shortcut (WM_KEYDOWN with empty text) -> consumed (true).
  ignore(
    app
    .dispatch_event(
      win,
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_CHAR,
        key_arg='k'.to_int(),
        modifiers=altgr_mods,
        text="",
      ),
    )
    .unwrap(),
  )
  assert_eq(focus_hits.val, 1)
  assert_eq(app.last_key_handled(win), Ok(true))

  // 2. Non-key event resets last_key_handled deterministically to false.
  ignore(
    app
    .dispatch_event(
      win,
      @wire.HostEvent::PointerMove(
        pointer_id=0,
        x=10.0,
        y=10.0,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  assert_eq(app.last_key_handled(win), Ok(false))

  // 3. MenuBar shortcut via VSync coalescing path (`dispatch_event_only`) -> consumed (true).
  ignore(
    app
    .dispatch_event_only(
      win,
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_CHAR,
        key_arg='m'.to_int(),
        modifiers=@wire.MODIFIER_CTRL | @wire.MODIFIER_SHIFT,
        text="",
      ),
    )
    .unwrap(),
  )
  assert_eq(menu_hits.val, 1)
  assert_eq(app.last_key_handled(win), Ok(true))
  // Subsequent render_frame must preserve last_key_handled from the key event.
  ignore(app.render_frame(win).unwrap())
  assert_eq(app.last_key_handled(win), Ok(true))

  // 4. Unbound AltGr WM_KEYDOWN (Ctrl+Alt+q, empty text) -> NOT consumed (false),
  // allowing Windows WM_CHAR to deliver '@' into the focused editor.
  ignore(
    app
    .dispatch_event(
      win,
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_CHAR,
        key_arg='q'.to_int(),
        modifiers=altgr_mods,
        text="",
      ),
    )
    .unwrap(),
  )
  assert_eq(app.last_key_handled(win), Ok(false))
  assert_eq(ed.state().committed_text(), "")

  // 5. Subsequent WM_CHAR '@' (printable text) -> consumed by focused editor (true).
  ignore(
    app
    .dispatch_event(
      win,
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_CHAR,
        key_arg='@'.to_int(),
        modifiers=0,
        text="@",
      ),
    )
    .unwrap(),
  )
  assert_eq(app.last_key_handled(win), Ok(true))
  assert_eq(ed.state().committed_text(), "@")

  // 6. Unbound function key F9 -> NOT consumed (false).
  ignore(
    app
    .dispatch_event(
      win,
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_F,
        key_arg=9,
        modifiers=0,
        text="",
      ),
    )
    .unwrap(),
  )
  assert_eq(app.last_key_handled(win), Ok(false))

  // 7. Closed/stale window handle returns Err(StaleWindowHandle).
  ignore(app.close_window(win).unwrap())
  assert_eq(app.last_key_handled(win), Err(@app.WindowError::StaleWindowHandle))
  assert_true(app.is_runtime_clean())
}

///|
test "REQ-04 rule 1: idle wakeup syncs monotonic clock before input so 500ms Tooltip never pops at 16ms and skips empty wait frames" {
  let tip_ref : Ref[@widgets.Tooltip?] = Ref(None)

  let host = @app.VirtualHost::new(width=400.0, height=200.0, ctx => {
    let layer = @app.overlay_layer(ctx).unwrap()
    let tip = @widgets.Tooltip::try_new(layer, owner=ctx.scope()).unwrap()
    tip_ref.val = Some(tip)

    @app.box(ctx)
    ..style(
      @layout.flex_column()
      .with_size(@layout.px(400.0), @layout.px(200.0))
      .with_padding(@layout.edges_uniform(16.0)),
    )
    ..children(body => {
      let trigger = @app.box(body)
      ..style(@layout.flex_row().with_size(@layout.px(120.0), @layout.px(36.0)))
      ..background(@locus.Color::from_rgb8(48, 96, 180))
      .handle()
      ignore(tip.bind_trigger(trigger.scene_node(), text="Idle Wakeup 500ms Tip"))
    })
    .mount()
  })

  let tip = tip_ref.val.unwrap()
  assert_eq(host.clock_ms(), 0L)
  assert_false(host.has_active_timers_or_animations())

  // Simulate 10 seconds of true OS idle (0Hz, clock_ms frozen at 0L).
  // Rule 1: On wakeup at t = 10_000ms, host MUST sync clock BEFORE dispatching PointerMove.
  assert_false(host.advance_clock(10_000L))
  assert_eq(host.clock_ms(), 10_000L)
  assert_false(host.has_active_timers_or_animations())

  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerMove(
        pointer_id=0,
        x=60.0,
        y=30.0,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  assert_eq(
    tip.phase(),
    @widgets.TooltipPhase::PendingOpen(deadline_ms=10_500L),
  )
  assert_true(host.has_active_timers_or_animations())
  assert_false(tip.is_open())

  // Simulate 30 VSync ticks (~16ms each) across the 500ms hover delay:
  // every advance_clock returns false (so host skips render_frame_wire completely),
  // has_active_timers_or_animations remains true, and Tooltip does NOT pop at 16ms.
  let mut t = 10_016L
  let mut skipped_frames = 0
  while t < 10_500L {
    assert_false(host.advance_clock(t))
    assert_true(host.has_active_timers_or_animations())
    assert_false(tip.is_open())
    skipped_frames = skipped_frames + 1
    t = t + 16L
  }
  assert_true(skipped_frames >= 30)
  assert_false(host.advance_clock(10_499L))
  assert_false(tip.is_open())

  // At t = 10_500ms, advance_clock returns true -> host renders once and timers converge to false.
  assert_true(host.advance_clock(10_500L))
  assert_true(tip.is_open())
  assert_false(host.has_active_timers_or_animations())
  let open_frame = host.render_frame().unwrap()
  assert_false(open_frame.is_noop())
  assert_true(host.last_drawn_texts().contains("Idle Wakeup 500ms Tip"))

  // Backward timestamp is ignored monotonically.
  assert_false(host.advance_clock(9_000L))
  assert_eq(host.clock_ms(), 10_500L)

  ignore(host.close().unwrap())
  assert_true(host.diagnostics().is_all_strictly_clean())
  assert_eq(host.text_pool().active_count(), 0)
}
