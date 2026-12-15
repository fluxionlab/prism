///|
fn click_at(
  host : @app.VirtualHost,
  x : Double,
  y : Double,
) -> Result[@wire.DecodedFrameCommit, @wire.ProtocolError] {
  ignore(
    host
    .send_event(@wire.HostEvent::PointerMove(pointer_id=0, x~, y~, modifiers=0))
    .unwrap(),
  )
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerDown(
        pointer_id=0,
        x~,
        y~,
        button=@locus.MouseButton::Left,
        click_count=1,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  host.send_event(
    @wire.HostEvent::PointerUp(
      pointer_id=0,
      x~,
      y~,
      button=@locus.MouseButton::Left,
      click_count=1,
      modifiers=0,
    ),
  )
}

///|
test "counter_app_root vertical spine: mount, hover/cursor, click, visual-only 0-layout, idle noop, clear-last-node, teardown" {
  let host = @app.VirtualHost::new_by_kind(
    @app.APP_KIND_COUNTER,
    width=400.0,
    height=300.0,
    scale_factor=1.0,
  ).unwrap()

  // 1. Initial frame rendered with real text measurement and 8-byte aligned embedded display frame.
  let first = host.last_frame().unwrap()
  assert_false(first.is_noop())
  assert_true(first.has_damage())
  assert_true(first.has_ops())
  assert_eq(first.display_frame_offset % @wire.WIRE_ALIGNMENT, 0)
  assert_eq(host.current_cursor(), @wire.CursorKind::Arrow)
  assert_eq(host.backing_draw_count(), 1)
  assert_true(host.text_pool().active_count() >= 3)
  assert_eq(host.text_pool().violation_count(), 0)
  let first_texts = host.last_drawn_texts()
  assert_true(first_texts.contains("Count: 0"))
  assert_true(first_texts.contains("Increment"))
  assert_true(first_texts.contains("Theme"))

  // 2. Pointer moves onto Increment button (16..176, 56..96) -> hover highlight + PointingHand, 0 layout, 0 measure.
  let measures_before_hover = host.text_pool().measure_calls()
  let hover_frame = host
    .send_event(
      @wire.HostEvent::PointerMove(pointer_id=0, x=96.0, y=76.0, modifiers=0),
    )
    .unwrap()
  assert_false(hover_frame.is_noop())
  assert_true(hover_frame.has_damage())
  assert_true(hover_frame.has_ops())
  assert_eq(host.current_cursor(), @wire.CursorKind::PointingHand)
  assert_eq(host.last_stats().layout_patches, 0)
  assert_eq(host.last_stats().text_measure_calls, 0)
  assert_eq(host.text_pool().measure_calls(), measures_before_hover)
  // Damage must be strictly local to the button, far smaller than the 400x300 (120,000 px^2) viewport.
  assert_true(host.last_stats().damage_area > 0.0)
  assert_true(host.last_stats().damage_area < 20000.0)

  // 3. Pointer leaves viewport -> default state + Arrow cursor, 0 layout, 0 measure.
  let leave_frame = host
    .send_event(@wire.HostEvent::PointerLeaveViewport(pointer_id=0))
    .unwrap()
  assert_false(leave_frame.is_noop())
  assert_eq(host.current_cursor(), @wire.CursorKind::Arrow)
  assert_eq(host.last_stats().layout_patches, 0)
  assert_eq(host.last_stats().text_measure_calls, 0)

  // 4. Click Increment button -> label updates to "Count: 1", local damage, old text retired cleanly.
  let click_frame = click_at(host, 96.0, 76.0).unwrap()
  assert_false(click_frame.is_noop())
  assert_true(click_frame.has_damage())
  assert_true(click_frame.has_ops())
  assert_eq(host.current_cursor(), @wire.CursorKind::PointingHand)
  assert_true(click_frame.scene_retired_ids.length() >= 1)
  assert_true(host.last_drawn_texts().contains("Count: 1"))
  assert_true(host.last_stats().damage_area < 40000.0)

  // Move pointer away from buttons so TriggerVisualOnlyUpdate changes normal button fill.
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerMove(pointer_id=0, x=320.0, y=240.0, modifiers=0),
    )
    .unwrap(),
  )
  assert_eq(host.current_cursor(), @wire.CursorKind::Arrow)

  // 5. Pure button background color change -> 0 layout patches & 0 text measure calls!
  let measures_before_visual = host.text_pool().measure_calls()
  let visual_frame = host
    .send_event(@wire.HostEvent::TriggerVisualOnlyUpdate)
    .unwrap()
  assert_false(visual_frame.is_noop())
  assert_true(visual_frame.has_damage())
  assert_true(visual_frame.has_ops())
  assert_eq(host.last_stats().layout_patches, 0)
  assert_eq(host.last_stats().text_measure_calls, 0)
  assert_eq(host.text_pool().measure_calls(), measures_before_visual)
  assert_true(host.last_stats().damage_area < 30000.0)

  // Clicking the Theme button itself also performs a pure visual update (0 layout, 0 measure).
  let measures_before_theme_click = host.text_pool().measure_calls()
  let theme_click = click_at(host, 96.0, 126.0).unwrap()
  assert_false(theme_click.is_noop())
  assert_eq(host.last_stats().layout_patches, 0)
  assert_eq(host.last_stats().text_measure_calls, 0)
  assert_eq(host.text_pool().measure_calls(), measures_before_theme_click)

  // 6. Idle frame -> DisplayFrame::is_noop() == true, skips backing draw!
  let draws_before_idle = host.backing_draw_count()
  let skips_before_idle = host.skipped_noop_frames()
  let idle_frame = host.send_event(@wire.HostEvent::IdleTick).unwrap()
  assert_true(idle_frame.is_noop())
  assert_false(idle_frame.has_damage())
  assert_false(idle_frame.has_ops())
  assert_eq(host.last_stats().layout_patches, 0)
  assert_eq(host.last_stats().text_measure_calls, 0)
  assert_eq(host.backing_draw_count(), draws_before_idle)
  assert_eq(host.skipped_noop_frames(), skips_before_idle + 1)

  // 7. Delete last visible nodes -> has_damage() && !has_ops() && !is_noop(), backing cleared!
  let draws_before_clear = host.backing_draw_count()
  let clear_frame = host
    .send_event(@wire.HostEvent::TriggerClearLastNode)
    .unwrap()
  assert_false(clear_frame.is_noop())
  assert_true(clear_frame.has_damage())
  assert_false(clear_frame.has_ops())
  assert_eq(host.backing_draw_count(), draws_before_clear + 1)
  assert_eq(host.clear_only_frames(), 1)
  assert_eq(host.current_cursor(), @wire.CursorKind::Arrow)
  assert_eq(host.text_pool().active_count(), 0)

  // 8. Window close -> strict cleanliness across all subsystems and pool.
  let close_frame = host.close().unwrap()
  assert_true(close_frame.is_noop())
  let diag = host.diagnostics()
  assert_true(diag.is_all_strictly_clean())
  assert_eq(diag.pool_active_count, 0)
  assert_eq(diag.pool_violations, 0)
}

///|
test "toggle_banner_root proves replaceable business root and no-next-frame close drains live shaped texts" {
  let host = @app.VirtualHost::new_by_kind(
    @app.APP_KIND_TOGGLE_BANNER,
    width=400.0,
    height=300.0,
  ).unwrap()
  assert_true(host.last_drawn_texts().contains("Status: Standby"))
  assert_true(host.last_drawn_texts().contains("Toggle Mode"))

  // Hover Toggle Mode button at (106, 92) -> PointingHand, 0 layout, 0 measure.
  let hover = host
    .send_event(
      @wire.HostEvent::PointerMove(pointer_id=0, x=106.0, y=92.0, modifiers=0),
    )
    .unwrap()
  assert_false(hover.is_noop())
  assert_eq(host.current_cursor(), @wire.CursorKind::PointingHand)
  assert_eq(host.last_stats().layout_patches, 0)
  assert_eq(host.last_stats().text_measure_calls, 0)

  // Click Toggle Mode -> updates banner text to "Status: Active".
  let toggled = click_at(host, 106.0, 92.0).unwrap()
  assert_false(toggled.is_noop())
  assert_true(host.last_drawn_texts().contains("Status: Active"))
  assert_true(host.text_pool().active_count() >= 2)

  // Close directly WITHOUT clearing nodes and WITHOUT pointer_leave_viewport (no-next-frame path!).
  let close_frame = host.close().unwrap()
  assert_true(close_frame.is_noop())
  assert_true(close_frame.scene_retired_ids.length() >= 2)
  let diag = host.diagnostics()
  assert_true(diag.is_all_strictly_clean())
  assert_eq(diag.pool_active_count, 0)
  assert_eq(diag.pool_violations, 0)
}

///|
test "Run-Once construction invariant and Display::None hide vs dynamic destroy distinction" {
  let root_builds = Ref(0)
  let child_builds = Ref(0)
  let hidden_atom_ref : Ref[@delta.Atom[Bool]?] = Ref(None)
  let mounted_atom_ref : Ref[@delta.Atom[Bool]?] = Ref(None)
  let label_atom_ref : Ref[@delta.Atom[String]?] = Ref(None)
  let hide_layout_ref : Ref[@layout.LayoutNodeId] = Ref(
    @layout.LayoutNodeId::invalid(),
  )
  let hide_scene_ref : Ref[@locus.SceneNodeId] = Ref(@locus.SceneNodeId::none())
  let dyn_layout_ref : Ref[@layout.LayoutNodeId] = Ref(
    @layout.LayoutNodeId::invalid(),
  )
  let dyn_scene_ref : Ref[@locus.SceneNodeId] = Ref(@locus.SceneNodeId::none())

  let custom_root = fn(ctx : @app.ViewCtx) -> Unit {
    root_builds.val = root_builds.val + 1
    let hidden = ctx.atom(false)
    let mounted = ctx.atom(true)
    let label = ctx.atom("Alpha")
    hidden_atom_ref.val = Some(hidden)
    mounted_atom_ref.val = Some(mounted)
    label_atom_ref.val = Some(label)
    ignore(
      @app.box(ctx)
      ..style(
        @layout.flex_column().with_size(
          @layout.px(ctx.viewport_width()),
          @layout.px(ctx.viewport_height()),
        ),
      )
      ..children(c => {
        c.component(sub => {
          child_builds.val = child_builds.val + 1
          let tb = @app.text(sub, () => label.get())..bind_style(() => {
            if hidden.get() {
              @layout.block_style().with_display(@layout.Display::None)
            } else {
              @layout.block_style().with_display(@layout.Display::Block)
            }
          })
          hide_layout_ref.val = tb.layout_node()
          hide_scene_ref.val = tb.scene_node()
        })
        c.mount_dynamic(() => mounted.get(), branch => {
          let b = @app.box(branch)
            ..style(
              @layout.block_style().with_size(
                @layout.px(40.0),
                @layout.px(20.0),
              ),
            )
            ..background(@locus.Color::from_rgb8(200, 50, 50))
          dyn_layout_ref.val = b.layout_node()
          dyn_scene_ref.val = b.scene_node()
        })
      }),
    )
  }

  let host = @app.VirtualHost::new(custom_root, width=320.0, height=200.0)
  assert_eq(root_builds.val, 1)
  assert_eq(child_builds.val, 1)
  let session = host.app_session()
  let layout = session.layout_engine()
  let scene = session.scene_graph()

  // Update text signal -> Run-Once builders MUST NOT re-run.
  label_atom_ref.val.unwrap().set("Beta")
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  assert_eq(root_builds.val, 1)
  assert_eq(child_builds.val, 1)
  assert_true(host.last_drawn_texts().contains("Beta"))

  // Display::None hides node while keeping layout/scene node alive and retiring its shaped text.
  hidden_atom_ref.val.unwrap().set(true)
  let hidden_frame = host.send_event(@wire.HostEvent::IdleTick).unwrap()
  assert_true(layout.is_alive(hide_layout_ref.val))
  assert_true(scene.contains(hide_scene_ref.val))
  assert_eq(scene.visible(hide_scene_ref.val), Some(false))
  assert_eq(
    scene.shaped_text(hide_scene_ref.val),
    Some(@locus.ShapedTextId::none()),
  )
  assert_eq(hidden_frame.scene_retired_ids.length(), 1)
  assert_eq(host.text_pool().active_count(), 0)

  // Restoring Display::Block makes node visible again with a live shaped text.
  hidden_atom_ref.val.unwrap().set(false)
  let shown_frame = host.send_event(@wire.HostEvent::IdleTick).unwrap()
  assert_eq(scene.visible(hide_scene_ref.val), Some(true))
  assert_eq(shown_frame.scene_acquired_ids.length(), 1)
  assert_eq(host.text_pool().active_count(), 1)

  // Unmounting dynamic subtree disposes its scope -> both layout & scene nodes removed.
  assert_true(layout.is_alive(dyn_layout_ref.val))
  assert_true(scene.contains(dyn_scene_ref.val))
  mounted_atom_ref.val.unwrap().set(false)
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  assert_false(layout.is_alive(dyn_layout_ref.val))
  assert_false(scene.contains(dyn_scene_ref.val))

  assert_eq(root_builds.val, 1)
  assert_eq(child_builds.val, 1)
  ignore(host.close().unwrap())
  assert_true(host.diagnostics().is_all_strictly_clean())
}

///|
test "malformed raw event wire bytes are rejected without corrupting live VirtualHost state" {
  let host = @app.VirtualHost::new_by_kind(@app.APP_KIND_COUNTER).unwrap()
  let bad_short = Bytes::from_array([b'\x50', b'\x52', b'\x4D', b'\x45'])
  assert_eq(
    host.send_raw_event_wire(bad_short),
    Err(@wire.ProtocolError::TruncatedHeader),
  )
  let valid = @wire.encode_host_event(@wire.HostEvent::IdleTick).unwrap()
  let arr = valid.to_array()
  arr[0] = b'\xFF'
  assert_true(host.send_raw_event_wire(Bytes::from_array(arr)) is Err(_))

  // Session remains healthy and processes valid click + close cleanly.
  ignore(click_at(host, 96.0, 76.0).unwrap())
  assert_true(host.last_drawn_texts().contains("Count: 1"))
  ignore(host.close().unwrap())
  assert_true(host.diagnostics().is_all_strictly_clean())
}

///|
test "ShapedTextPool enforces positive 31-bit wraparound and defers release while in_flight_frames > 0" {
  let pool = @app.ShapedTextPool::new(start_id=@wire.SHAPED_TEXT_ID_MAX)
  let style = @layout.TextStyle::default()
  let space = @layout.AvailableSpace::max_content()
  let r1 = pool.measure("A", style, space, space)
  let r2 = pool.measure("B", style, space, space)
  let r3 = pool.measure("C", style, space, space)
  assert_eq(r1.shaped_text_id().to_u64(), 2147483647UL)
  assert_eq(r2.shaped_text_id().to_u64(), 1UL)
  assert_eq(r3.shaped_text_id().to_u64(), 2UL)
  assert_eq(pool.active_count(), 3)

  // Hold id=1 across layout, scene, AND in_flight_frames.
  pool.scene_acquire(1)
  pool.begin_in_flight(1)
  pool.release(r2.shaped_text_id())
  assert_true(pool.is_live(1))
  pool.scene_retire(1)
  assert_true(pool.is_live(1))
  // Only when in_flight_frames returns to 0 does physical release happen.
  pool.end_in_flight(1)
  assert_false(pool.is_live(1))

  // Release remaining layout-only probes.
  pool.release(r1.shaped_text_id())
  pool.release(r3.shaped_text_id())
  assert_eq(pool.active_count(), 0)
  assert_eq(pool.physical_release_calls(), 3)
  assert_eq(pool.violation_count(), 0)
}

///|
test "Resize updates viewport and DPI scale, marks full viewport dirty, then settles to noop" {
  let host = @app.VirtualHost::new_by_kind(
    @app.APP_KIND_COUNTER,
    width=400.0,
    height=300.0,
    scale_factor=1.0,
  ).unwrap()
  let resized = host
    .send_event(
      @wire.HostEvent::Resize(width=800.0, height=600.0, scale_factor=2.0),
    )
    .unwrap()
  assert_false(resized.is_noop())
  assert_true(resized.has_damage())
  assert_true(resized.has_ops())
  assert_eq(host.app_session().viewport_width(), 800.0)
  assert_eq(host.app_session().viewport_height(), 600.0)
  assert_eq(host.app_session().scale_factor(), 2.0)

  let idle = host.send_event(@wire.HostEvent::IdleTick).unwrap()
  assert_true(idle.is_noop())
  ignore(host.close().unwrap())
  assert_true(host.diagnostics().is_all_strictly_clean())
}

///|
test "button pointer edge cases: drag-out cancel, right-click ignored, invalid kind, idempotent close" {
  assert_true(@app.root_by_kind(99) is None)
  assert_true(@app.VirtualHost::new_by_kind(99) is None)

  let host = @app.VirtualHost::new_by_kind(
    @app.APP_KIND_COUNTER,
    width=400.0,
    height=300.0,
  ).unwrap()

  // Press left inside button, drag outside button, release outside -> must NOT click!
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerMove(pointer_id=0, x=96.0, y=76.0, modifiers=0),
    )
    .unwrap(),
  )
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerDown(
        pointer_id=0,
        x=96.0,
        y=76.0,
        button=@locus.MouseButton::Left,
        click_count=1,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerMove(pointer_id=0, x=350.0, y=250.0, modifiers=0),
    )
    .unwrap(),
  )
  assert_eq(host.current_cursor(), @wire.CursorKind::Arrow)
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerUp(
        pointer_id=0,
        x=350.0,
        y=250.0,
        button=@locus.MouseButton::Left,
        click_count=1,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  // Right-click inside button -> must NOT click!
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerMove(pointer_id=0, x=96.0, y=76.0, modifiers=0),
    )
    .unwrap(),
  )
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerDown(
        pointer_id=0,
        x=96.0,
        y=76.0,
        button=@locus.MouseButton::Right,
        click_count=1,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerUp(
        pointer_id=0,
        x=96.0,
        y=76.0,
        button=@locus.MouseButton::Right,
        click_count=1,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  // Trigger a redraw of counter? Wait: counter never changed, so no "Count: 1" ever appeared.
  assert_false(host.last_drawn_texts().contains("Count: 1"))

  // Idempotent double close remains strictly clean.
  ignore(host.close().unwrap())
  let second_close = host.close().unwrap()
  assert_true(second_close.is_noop())
  assert_true(host.diagnostics().is_all_strictly_clean())
}

///|
priv struct SharedIdMeasurer {
  fixed_id : Int32
  layout_releases : Array[UInt64]
}

///|
impl @layout.TextMeasurer for SharedIdMeasurer with fn measure(
  self,
  _text,
  _style,
  _w,
  _h,
) {
  @layout.TextMeasureResult::new(
    size=@layout.Size::new(40.0, 16.0),
    first_baseline=12.0,
    last_baseline=12.0,
    line_count=1,
    shaped_text_id=@layout.ShapedTextId::from_u64(self.fixed_id.to_uint64()),
  )
}

///|
impl @layout.TextMeasurer for SharedIdMeasurer with fn release(self, id) {
  self.layout_releases.push(id.to_u64())
}

///|
test "AppSession deduplicates shared ShapedTextId acquisition and defers scene retirement until last holder leaves" {
  let show_first : Ref[@delta.Atom[Bool]?] = Ref(None)
  let show_second : Ref[@delta.Atom[Bool]?] = Ref(None)
  let root = fn(ctx : @app.ViewCtx) -> Unit {
    let a = ctx.atom(true)
    let b = ctx.atom(true)
    show_first.val = Some(a)
    show_second.val = Some(b)
    ignore(
      @app.box(ctx)
      ..style(
        @layout.flex_column().with_size(
          @layout.px(ctx.viewport_width()),
          @layout.px(ctx.viewport_height()),
        ),
      )
      ..children(c => {
        c.mount_dynamic(() => a.get(), sub => {
          ignore(@app.static_text(sub, "Shared"))
        })
        c.mount_dynamic(() => b.get(), sub => {
          ignore(@app.static_text(sub, "Shared"))
        })
      }),
    )
  }
  let measurer : SharedIdMeasurer = { fixed_id: 77, layout_releases: [], }
  let session = @app.AppSession::new(root, width=200.0, height=100.0)

  // Mount: both labels share ShapedTextId 77 -> acquired ONCE; must explicitly ack to advance baseline.
  let f0 = @wire.decode_frame_commit(session.render_frame_wire(measurer)).unwrap()
  assert_eq(f0.scene_acquired_ids, [77])
  assert_eq(f0.scene_retired_ids, [])
  assert_eq(session.confirmed_shaped_text_count(), 0)
  assert_eq(session.ack_frame(f0.frame_seq), Ok(()))
  assert_eq(session.confirmed_shaped_text_count(), 1)

  // Unmount first label -> second label still holds 77 -> NOT retired yet.
  show_first.val.unwrap().set(false)
  let f1 = @wire.decode_frame_commit(session.render_frame_wire(measurer)).unwrap()
  assert_eq(f1.scene_acquired_ids, [])
  assert_eq(f1.scene_retired_ids, [])
  assert_eq(measurer.layout_releases, [])
  assert_eq(session.ack_frame(f1.frame_seq), Ok(()))

  // Unmount second label -> last holder leaves -> retired ONCE & clear-only frame emitted!
  show_second.val.unwrap().set(false)
  let f2 = @wire.decode_frame_commit(session.render_frame_wire(measurer)).unwrap()
  assert_eq(f2.scene_acquired_ids, [])
  assert_eq(f2.scene_retired_ids, [77])
  assert_eq(measurer.layout_releases, [77UL])
  assert_true(f2.has_damage())
  assert_false(f2.has_ops())
  assert_false(f2.is_noop())
  assert_eq(session.ack_frame(f2.frame_seq), Ok(()))
  assert_eq(session.confirmed_shaped_text_count(), 0)

  ignore(session.destroy_wire(measurer))
  assert_true(session.diagnostics().is_strictly_clean())
}

///|
fn extract_text_run_colors(
  frame : @wire.DecodedFrameCommit,
) -> Array[@locus.Color] {
  let out : Array[@locus.Color] = []
  for op in frame.display_frame.ops() {
    match op {
      @locus.RenderOp::DrawTextRun(style~, ..) => out.push(style.color())
      _ => ()
    }
  }
  out
}

///|
fn extract_box_fill_colors(
  frame : @wire.DecodedFrameCommit,
) -> Array[@locus.Color] {
  let out : Array[@locus.Color] = []
  for op in frame.display_frame.ops() {
    match op {
      @locus.RenderOp::DrawRectFill(_, @locus.Paint::Solid(c))
      | @locus.RenderOp::DrawRoundedRectFill(_, @locus.Paint::Solid(c)) =>
        out.push(c)
      _ => ()
    }
  }
  out
}

///|
test "DEF-01 regression: TextBuilder bind_color and pointer_events cascade in either order preserves bound color and pointer_events" {
  let red = @locus.Color::from_rgb8(255, 0, 0)
  let green = @locus.Color::from_rgb8(0, 200, 0)
  let color_atom_ref : Ref[@delta.Atom[@locus.Color]?] = Ref(None)
  let node_a_ref : Ref[@locus.SceneNodeId] = Ref(@locus.SceneNodeId::none())
  let node_b_ref : Ref[@locus.SceneNodeId] = Ref(@locus.SceneNodeId::none())
  let root = fn(ctx : @app.ViewCtx) -> Unit {
    let col = ctx.atom(red)
    color_atom_ref.val = Some(col)
    ignore(
      @app.box(ctx)
      ..style(
        @layout.flex_column().with_size(
          @layout.px(ctx.viewport_width()),
          @layout.px(ctx.viewport_height()),
        ),
      )
      ..children(c => {
        // Order 1: bind_color followed by pointer_events
        let t_a = @app.static_text(c, "OrderA")
          ..bind_color(() => col.get())
          ..pointer_events(@locus.PointerEvents::None)
        node_a_ref.val = t_a.scene_node()
        // Order 2: pointer_events followed by bind_color
        let t_b = @app.static_text(c, "OrderB")
          ..pointer_events(@locus.PointerEvents::None)
          ..bind_color(() => col.get())
        node_b_ref.val = t_b.scene_node()
      }),
    )
  }
  let host = @app.VirtualHost::new(root, width=300.0, height=200.0)
  let first = host.last_frame().unwrap()
  let first_colors = extract_text_run_colors(first)
  assert_eq(first_colors, [red, red])
  let scene = host.app_session().scene_graph()
  assert_eq(
    scene.visual(node_a_ref.val).unwrap().pointer_events(),
    @locus.PointerEvents::None,
  )
  assert_eq(
    scene.visual(node_b_ref.val).unwrap().pointer_events(),
    @locus.PointerEvents::None,
  )

  // Reactive color update must propagate to BOTH text runs and keep PointerEvents::None.
  color_atom_ref.val.unwrap().set(green)
  let updated = host.send_event(@wire.HostEvent::IdleTick).unwrap()
  assert_eq(extract_text_run_colors(updated), [green, green])
  assert_eq(host.last_stats().layout_patches, 0)
  assert_eq(host.last_stats().text_measure_calls, 0)
  assert_eq(
    scene.visual(node_a_ref.val).unwrap().pointer_events(),
    @locus.PointerEvents::None,
  )
  assert_eq(
    scene.visual(node_b_ref.val).unwrap().pointer_events(),
    @locus.PointerEvents::None,
  )

  ignore(host.close().unwrap())
  assert_true(host.diagnostics().is_all_strictly_clean())
}

///|
test "DEF-01 sibling regression: static setters override prior reactive bindings across BoxBuilder, TextBuilder, and ButtonBuilder" {
  let c_dyn_1 = @locus.Color::from_rgb8(220, 38, 38)
  let c_dyn_2 = @locus.Color::from_rgb8(234, 179, 8)
  let c_static_box = @locus.Color::from_rgb8(16, 185, 129)
  let c_static_text = @locus.Color::from_rgb8(37, 99, 235)
  let c_static_btn = @locus.Color::from_rgb8(124, 58, 237)
  let color_atom_ref : Ref[@delta.Atom[@locus.Color]?] = Ref(None)
  let width_atom_ref : Ref[@delta.Atom[Double]?] = Ref(None)
  let box_layout_ref : Ref[@layout.LayoutNodeId] = Ref(
    @layout.LayoutNodeId::invalid(),
  )
  let text_layout_ref : Ref[@layout.LayoutNodeId] = Ref(
    @layout.LayoutNodeId::invalid(),
  )
  let btn_layout_ref : Ref[@layout.LayoutNodeId] = Ref(
    @layout.LayoutNodeId::invalid(),
  )

  let root = fn(ctx : @app.ViewCtx) -> Unit {
    let dyn_col = ctx.atom(c_dyn_1)
    let dyn_w = ctx.atom(50.0)
    color_atom_ref.val = Some(dyn_col)
    width_atom_ref.val = Some(dyn_w)
    ignore(
      @app.box(ctx)
      ..style(
        @layout.flex_column().with_size(
          @layout.px(ctx.viewport_width()),
          @layout.px(ctx.viewport_height()),
        ),
      )
      ..children(c => {
        // BoxBuilder: bind_style -> style, bind_background -> background
        let b = @app.box(c)
          ..bind_style(() => {
            @layout.block_style().with_size(
              @layout.px(dyn_w.get()),
              @layout.px(24.0),
            )
          })
          ..style(
            @layout.block_style().with_size(@layout.px(120.0), @layout.px(24.0)),
          )
          ..bind_background(() => dyn_col.get())
          ..background(c_static_box)
        box_layout_ref.val = b.layout_node()

        // BoxBuilder: bind_visual -> visual
        ignore(
          @app.box(c)
          ..style(
            @layout.block_style().with_size(@layout.px(60.0), @layout.px(16.0)),
          )
          ..bind_visual(() => {
            @locus.NodeVisual::from_box(@locus.BoxVisual::solid(dyn_col.get()))
          })
          ..visual(
            @locus.NodeVisual::from_box(@locus.BoxVisual::solid(c_static_box)),
          ),
        )

        // TextBuilder: bind_style -> style, bind_color -> color
        let t = @app.static_text(c, "StaticOverReactive")
          ..bind_style(() => {
            @layout.block_style().with_size(
              @layout.px(dyn_w.get()),
              @layout.px(20.0),
            )
          })
          ..style(
            @layout.block_style().with_size(@layout.px(140.0), @layout.px(20.0)),
          )
          ..bind_color(() => dyn_col.get())
          ..color(c_static_text)
        text_layout_ref.val = t.layout_node()

        // ButtonBuilder: bind_style -> style, bind_normal_color -> colors
        let btn = @app.button(c, () => "Btn")
          ..bind_style(() => {
            @layout.flex_row().with_size(
              @layout.px(dyn_w.get()),
              @layout.px(32.0),
            )
          })
          ..style(
            @layout.flex_row().with_size(@layout.px(100.0), @layout.px(32.0)),
          )
          ..bind_normal_color(() => dyn_col.get())
          ..colors(
            normal=c_static_btn,
            hover=c_static_btn,
            pressed=c_static_btn,
          )
        btn_layout_ref.val = btn.layout_node()
      }),
    )
  }

  let host = @app.VirtualHost::new(root, width=320.0, height=240.0)
  let first = host.last_frame().unwrap()
  let layout = host.app_session().layout_engine()
  assert_eq(
    layout.committed_frame(box_layout_ref.val).unwrap().rect().width(),
    120.0,
  )
  assert_eq(
    layout.committed_frame(text_layout_ref.val).unwrap().rect().width(),
    140.0,
  )
  assert_eq(
    layout.committed_frame(btn_layout_ref.val).unwrap().rect().width(),
    100.0,
  )
  assert_true(extract_box_fill_colors(first).contains(c_static_box))
  assert_true(extract_box_fill_colors(first).contains(c_static_btn))
  assert_true(extract_text_run_colors(first).contains(c_static_text))

  // Mutate old reactive signals: static overrides MUST NOT be overwritten (next frame must be NO-OP!).
  color_atom_ref.val.unwrap().set(c_dyn_2)
  width_atom_ref.val.unwrap().set(220.0)
  let after_signal = host.send_event(@wire.HostEvent::IdleTick).unwrap()
  assert_true(after_signal.is_noop())
  assert_eq(
    layout.committed_frame(box_layout_ref.val).unwrap().rect().width(),
    120.0,
  )
  assert_eq(
    layout.committed_frame(text_layout_ref.val).unwrap().rect().width(),
    140.0,
  )
  assert_eq(
    layout.committed_frame(btn_layout_ref.val).unwrap().rect().width(),
    100.0,
  )

  ignore(host.close().unwrap())
  assert_true(host.diagnostics().is_all_strictly_clean())
}
