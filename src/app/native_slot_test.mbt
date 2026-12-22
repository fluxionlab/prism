///|
fn assert_near(actual : Double, expected : Double) -> Unit raise {
  if (actual - expected).abs() > 1.0e-4 {
    fail("expected \{expected}, got \{actual}")
  }
}

///|
test "M-03.1: native_slot layout, ancestor clip intersection, has_clip, zero-area/Display::None/visible hide, idle noop & unmount removal" {
  let slot1_visible_ref : Ref[@delta.Atom[Bool]?] = Ref(None)
  let slot1_none_ref : Ref[@delta.Atom[Bool]?] = Ref(None)
  let slot1_zero_ref : Ref[@delta.Atom[Bool]?] = Ref(None)
  let show_slot3_ref : Ref[@delta.Atom[Bool]?] = Ref(None)
  let scroll_ref : Ref[@widgets.ScrollView?] = Ref(None)

  let root : (@app.ViewCtx) -> Unit = ctx => {
    let slot1_vis = ctx.atom(true)
    let slot1_none = ctx.atom(false)
    let slot1_zero = ctx.atom(false)
    let show_slot3 = ctx.atom(true)
    slot1_visible_ref.val = Some(slot1_vis)
    slot1_none_ref.val = Some(slot1_none)
    slot1_zero_ref.val = Some(slot1_zero)
    show_slot3_ref.val = Some(show_slot3)

    @app.box(ctx)
    ..style(@layout.flex_column().with_size(@layout.px(400.0), @layout.px(320.0)))
    ..children(root => {
      // Slot 1: Unclipped ExternalView (has_clip == false, clip == (0,0,0,0))
      @app.native_slot(
        root,
        slot_id=1,
        kind=@app.NativeSlotKind::ExternalView,
        z_order=1,
        corner_radius=6.0,
        visible=() => slot1_vis.get(),
      )
      ..bind_style(() => {
        let w = if slot1_zero.get() { 0.0 } else { 180.0 }
        let base = @layout.block_style()
          .with_size(@layout.px(w), @layout.px(60.0))
          .with_margin(@layout.DimensionEdges::new(
            @layout.px(10.0),
            @layout.px(0.0),
            @layout.px(0.0),
            @layout.px(20.0),
          ))
        if slot1_none.get() {
          base.with_display(@layout.Display::None)
        } else {
          base
        }
      })
      .mount()

      // Slot 2: Clipped VideoSurface inside ScrollView (viewport y=[70, 170], slot at local y=40..140 -> world y=110..210)
      let sv_cfg = @widgets.ScrollViewConfig::new(
        viewport_width=200.0,
        viewport_height=100.0,
        content_width=Some(200.0),
        content_height=Some(400.0),
        smooth_scroll=false,
      )
      match
        @app.scroll_view(root, config=sv_cfg, content=sc => {
          @app.box(sc)
          ..style(@layout.block_style().with_size(@layout.px(200.0), @layout.px(40.0)))
          .mount()
          @app.native_slot(
            sc,
            slot_id=2,
            kind=@app.NativeSlotKind::VideoSurface,
            z_order=2,
            corner_radius=12.0,
          )
          ..style(@layout.block_style().with_size(@layout.px(160.0), @layout.px(100.0)))
          .mount()
          @app.box(sc)
          ..style(@layout.block_style().with_size(@layout.px(200.0), @layout.px(260.0)))
          .mount()
        }) {
        Ok(sv) => {
          scroll_ref.val = Some(sv)
          root.scope().on_cleanup(() => scroll_ref.val = None)
        }
        Err(_) => ()
      }

      // Slot 3: Dynamic OwnerScope ExternalView
      root.mount_dynamic(() => show_slot3.get(), dyn_ctx => {
        @app.native_slot(
          dyn_ctx,
          slot_id=3,
          kind=@app.NativeSlotKind::ExternalView,
          z_order=3,
          corner_radius=0.0,
        )
        ..style(@layout.block_style().with_size(@layout.px(100.0), @layout.px(40.0)))
        .mount()
      })
    })
    .mount()
  }

  let host = @app.VirtualHost::new(root, width=400.0, height=320.0)
  assert_eq(host.native_slot_count(), 3)
  assert_eq(host.host_native_slot_count(), 3)

  // Verify Frame 0 slot 1 (unclipped)
  let s1 = host.host_native_slot(1).unwrap()
  assert_eq(s1.kind, @app.NativeSlotKind::ExternalView.to_tag())
  assert_eq(s1.z_order, 1)
  assert_true(s1.is_visible())
  assert_false(s1.has_clip())
  assert_near(s1.x, 20.0)
  assert_near(s1.y, 10.0)
  assert_near(s1.width, 180.0)
  assert_near(s1.height, 60.0)
  assert_near(s1.clip_x, 0.0)
  assert_near(s1.clip_y, 0.0)
  assert_near(s1.clip_width, 0.0)
  assert_near(s1.clip_height, 0.0)
  assert_near(s1.corner_radius, 6.0)

  // Verify Frame 0 slot 2 (partially clipped by ScrollView viewport y=[70, 170])
  let s2 = host.host_native_slot(2).unwrap()
  assert_eq(s2.kind, @app.NativeSlotKind::VideoSurface.to_tag())
  assert_eq(s2.z_order, 2)
  assert_true(s2.is_visible())
  assert_true(s2.has_clip())
  assert_near(s2.x, 0.0)
  assert_near(s2.y, 110.0)
  assert_near(s2.width, 160.0)
  assert_near(s2.height, 100.0)
  assert_near(s2.clip_x, 0.0)
  assert_near(s2.clip_y, 110.0)
  assert_near(s2.clip_width, 160.0)
  assert_near(s2.clip_height, 60.0)
  assert_near(s2.corner_radius, 12.0)

  // Idle frame must NOT emit a new PRMS update
  let seq0 = host.last_native_slot_update().unwrap().seq
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  assert_eq(host.last_native_slot_update().unwrap().seq, seq0)

  // Reactive visible() == false -> effective_visible = false
  slot1_visible_ref.val.unwrap().set(false)
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  assert_false(host.host_native_slot(1).unwrap().is_visible())
  slot1_visible_ref.val.unwrap().set(true)
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  assert_true(host.host_native_slot(1).unwrap().is_visible())

  // Display::None -> effective_visible = false
  slot1_none_ref.val.unwrap().set(true)
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  assert_false(host.host_native_slot(1).unwrap().is_visible())
  slot1_none_ref.val.unwrap().set(false)
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  assert_true(host.host_native_slot(1).unwrap().is_visible())

  // Zero-area slot (width == 0.0) -> effective_visible = false
  slot1_zero_ref.val.unwrap().set(true)
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  assert_false(host.host_native_slot(1).unwrap().is_visible())
  slot1_zero_ref.val.unwrap().set(false)
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  assert_true(host.host_native_slot(1).unwrap().is_visible())

  // Scroll slot 2 completely outside ScrollView clip -> has_clip = true, clip = (0,0,0,0), visible = false
  ignore(scroll_ref.val.unwrap().set_scroll_offset(0.0, 220.0))
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  let s2_hidden = host.host_native_slot(2).unwrap()
  assert_true(s2_hidden.has_clip())
  assert_false(s2_hidden.is_visible())
  assert_near(s2_hidden.clip_width, 0.0)
  assert_near(s2_hidden.clip_height, 0.0)

  // Scroll back into view -> visible = true again
  ignore(scroll_ref.val.unwrap().set_scroll_offset(0.0, 0.0))
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  let s2_back = host.host_native_slot(2).unwrap()
  assert_true(s2_back.has_clip())
  assert_true(s2_back.is_visible())
  assert_near(s2_back.clip_height, 60.0)

  // Unmount dynamic OwnerScope -> emits incremental removal record for slot 3
  show_slot3_ref.val.unwrap().set(false)
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  assert_eq(host.native_slot_count(), 2)
  assert_eq(host.host_native_slot_count(), 2)
  assert_true(host.host_native_slot(3) is None)
  let rem_upd = host.last_native_slot_update().unwrap()
  assert_false(rem_upd.is_full_reset())
  assert_eq(rem_upd.removed_ids, [3])

  // Close window -> emits full_reset PRMS update, mirror & diagnostics strictly clean
  ignore(host.close().unwrap())
  assert_eq(host.host_native_slot_count(), 0)
  let reset_upd = host.last_native_slot_update().unwrap()
  assert_true(reset_upd.is_full_reset())
  assert_eq(reset_upd.upserts.length(), 0)
  let diag = host.diagnostics()
  assert_true(diag.session.native_slots_clean)
  assert_eq(diag.session.registered_native_slots, 0)
  assert_true(diag.is_all_strictly_clean())
}

///|
test "M-03.1: DesktopRuntime destroy_window_wire caches PRMS full_reset and works under split_overlay_plane" {
  let rt = @app.DesktopRuntime::new()
  let pool = @app.ShapedTextPool::new()
  let root : (@app.ViewCtx) -> Unit = ctx => {
    @app.box(ctx)
    ..style(@layout.flex_row().with_size(@layout.px(300.0), @layout.px(200.0)))
    ..children(row => {
      @app.native_slot(
        row,
        slot_id=42,
        kind=@app.NativeSlotKind::VideoSurface,
        z_order=5,
        corner_radius=4.0,
      )
      ..style(@layout.block_style().with_size(@layout.px(150.0), @layout.px(120.0)))
      .mount()
    })
    .mount()
  }
  let handle = rt.create_window(
    root,
    width=300.0,
    height=200.0,
    split_overlay_plane=true,
  ).unwrap()
  ignore(rt.render_frame_wire(handle, pool).unwrap())
  let wire0 = rt.take_pending_native_slot_update_wire(handle).unwrap().unwrap()
  let decoded0 = @wire.decode_native_slot_update(wire0).unwrap()
  assert_eq(decoded0.upserts.length(), 1)
  assert_eq(decoded0.upserts[0].slot_id, 42)
  assert_true(decoded0.upserts[0].is_visible())

  // Destroy window -> DesktopRuntime caches full_reset PRMS wire for post-destroy drain
  ignore(rt.destroy_window_wire(handle, pool).unwrap())
  let wire_teardown = rt.take_pending_native_slot_update_wire(handle).unwrap().unwrap()
  let decoded_td = @wire.decode_native_slot_update(wire_teardown).unwrap()
  assert_true(decoded_td.is_full_reset())
  assert_eq(decoded_td.upserts.length(), 0)
  // Second drain returns Ok(None)
  assert_true(rt.take_pending_native_slot_update_wire(handle).unwrap() is None)

  let diag = rt.query_diagnostics(handle).unwrap()
  assert_true(diag.native_slots_clean)
  assert_eq(diag.registered_native_slots, 0)
  assert_true(diag.is_strictly_clean())
}

///|
test "M-03.1: 200-round dynamic native_slot mount/move/unmount endurance stress is strictly clean" {
  let active_ref : Ref[@delta.Atom[Bool]?] = Ref(None)
  let round_ref : Ref[@delta.Atom[Int32]?] = Ref(None)

  let root : (@app.ViewCtx) -> Unit = ctx => {
    let active = ctx.atom(false)
    let round = ctx.atom(0)
    active_ref.val = Some(active)
    round_ref.val = Some(round)
    @app.box(ctx)
    ..style(@layout.flex_column().with_size(@layout.px(400.0), @layout.px(300.0)))
    ..children(col => {
      col.mount_dynamic(() => active.get(), dyn_ctx => {
        let r = round.peek()
        let kind = if (r & 1) == 0 {
          @app.NativeSlotKind::ExternalView
        } else {
          @app.NativeSlotKind::VideoSurface
        }
        @app.native_slot(
          dyn_ctx,
          slot_id=100 + r,
          kind~,
          z_order=r % 7,
          corner_radius=(r % 10).to_double(),
          visible=() => (round.get() % 3) != 0,
        )
        ..style(@layout.block_style().with_size(
          @layout.px(60.0 + (r % 50).to_double()),
          @layout.px(40.0 + (r % 30).to_double()),
        ))
        .mount()
      })
    })
    .mount()
  }

  let host = @app.VirtualHost::new(root, width=400.0, height=300.0)
  assert_eq(host.host_native_slot_count(), 0)

  let active = active_ref.val.unwrap()
  let round = round_ref.val.unwrap()
  for r = 1; r <= 200; r = r + 1 {
    round.set(r)
    active.set(true)
    ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
    assert_eq(host.native_slot_count(), 1)
    assert_eq(host.host_native_slot_count(), 1)
    let rec = host.host_native_slot(100 + r).unwrap()
    assert_eq(rec.is_visible(), (r % 3) != 0)
    assert_near(rec.width, 60.0 + (r % 50).to_double())

    active.set(false)
    ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
    assert_eq(host.native_slot_count(), 0)
    assert_eq(host.host_native_slot_count(), 0)
  }

  ignore(host.close().unwrap())
  let diag = host.diagnostics()
  assert_true(diag.session.native_slots_clean)
  assert_eq(diag.session.registered_native_slots, 0)
  assert_true(diag.is_all_strictly_clean())
}
