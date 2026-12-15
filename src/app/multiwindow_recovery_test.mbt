///|
fn click_window(
  host : @app.MultiWindowVirtualHost,
  handle : @wire.WindowHandle,
  x : Double,
  y : Double,
) -> Result[@wire.DecodedFrameCommit, @app.WindowError] {
  match
    host.send_event(
      handle,
      @wire.HostEvent::PointerMove(pointer_id=0, x~, y~, modifiers=0),
    ) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match
    host.send_event(
      handle,
      @wire.HostEvent::PointerDown(
        pointer_id=0,
        x~,
        y~,
        button=@locus.MouseButton::Left,
        click_count=1,
        modifiers=0,
      ),
    ) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  host.send_event(
    handle,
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
fn click_window_staged(
  host : @app.MultiWindowVirtualHost,
  handle : @wire.WindowHandle,
  x : Double,
  y : Double,
) -> Result[@wire.DecodedFrameCommit, @app.WindowError] {
  match
    host.send_event(
      handle,
      @wire.HostEvent::PointerMove(pointer_id=0, x~, y~, modifiers=0),
    ) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match
    host.send_event(
      handle,
      @wire.HostEvent::PointerDown(
        pointer_id=0,
        x~,
        y~,
        button=@locus.MouseButton::Left,
        click_count=1,
        modifiers=0,
      ),
    ) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  host.send_event_staged(
    handle,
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
fn assert_near_integer(v : Double) -> Unit raise {
  let rounded = v.round()
  assert_true((v - rounded).abs() < 1.0e-6)
}

///|
fn find_rect_by_solid_color(
  frame : @wire.DecodedFrameCommit,
  target : @locus.Color,
) -> @locus.Rect? {
  let stack : Array[@locus.Transform2D] = [@locus.Transform2D::identity()]
  for op in frame.display_frame.ops() {
    match op {
      @locus.RenderOp::PushTransform(t) => {
        let top = stack[stack.length() - 1]
        stack.push(top.mul(t))
      }
      @locus.RenderOp::PopTransform =>
        if stack.length() > 1 {
          ignore(stack.pop())
        }
      @locus.RenderOp::DrawRectFill(rect, @locus.Paint::Solid(c)) if c == target => {
        let top = stack[stack.length() - 1]
        return Some(top.transform_rect_aabb(rect))
      }
      _ => ()
    }
  }
  None
}

///|
fn find_shaped_id_by_text(
  frame : @wire.DecodedFrameCommit,
  pool : @app.ShapedTextPool,
  expected_text : String,
) -> Int32? {
  for op in frame.display_frame.ops() {
    match op {
      @locus.RenderOp::DrawTextRun(shaped_text~, ..) => {
        let raw = shaped_text.to_raw()
        match pool.text_of(raw) {
          Some(t) if t == expected_text => return Some(raw)
          _ => ()
        }
      }
      _ => ()
    }
  }
  None
}

///|
fn count_draw_text_run_for_id(
  frame : @wire.DecodedFrameCommit,
  target_id : Int32,
) -> Int32 {
  let mut count = 0
  for op in frame.display_frame.ops() {
    match op {
      @locus.RenderOp::DrawTextRun(shaped_text~, ..) if shaped_text.to_raw() ==
        target_id => count = count + 1
      _ => ()
    }
  }
  count
}

///|
test "Core Goal 1: single-UI-thread multi-window generational isolation, ABA safety, independent teardown, and shared Runtime is_clean" {
  let host = @app.MultiWindowVirtualHost::new()
  let rt = host.runtime()

  // Invalid dimensions and app kind rejected cleanly.
  assert_eq(
    rt.create_window_by_kind(99, width=400.0, height=300.0),
    Err(@app.WindowError::InvalidAppKind(99)),
  )
  assert_eq(
    rt.create_window_by_kind(
      @app.APP_KIND_COUNTER,
      width=0.0,
      height=300.0,
      scale_factor=1.0,
    ),
    Err(@app.WindowError::InvalidDimensions),
  )
  assert_eq(
    rt.create_window_by_kind(
      @app.APP_KIND_COUNTER,
      width=400.0,
      height=300.0,
      scale_factor=0.0,
    ),
    Err(@app.WindowError::InvalidDimensions),
  )
  assert_true(rt.is_runtime_clean())

  // Open two concurrent windows with distinct roots, sizes, and DPI scales (1.0x vs 2.0x).
  let w1 = host
    .open_window_by_kind(
      @app.APP_KIND_COUNTER,
      width=400.0,
      height=300.0,
      scale_factor=1.0,
    )
    .unwrap()
  let w2 = host
    .open_window_by_kind(
      @app.APP_KIND_TOGGLE_BANNER,
      width=640.0,
      height=480.0,
      scale_factor=2.0,
    )
    .unwrap()
  assert_true(w1.is_valid())
  assert_true(w2.is_valid())
  assert_true(w1 != w2)
  assert_eq(rt.active_window_count(), 2)
  assert_eq(rt.window_session(w1).unwrap().scale_factor(), 1.0)
  assert_eq(rt.window_session(w2).unwrap().scale_factor(), 2.0)
  assert_eq(rt.window_session(w1).unwrap().viewport_width(), 400.0)
  assert_eq(rt.window_session(w2).unwrap().viewport_width(), 640.0)

  // Interact with w1 only -> w2 stays untouched (idle noop, Arrow cursor, Standby).
  ignore(click_window(host, w1, 96.0, 76.0).unwrap())
  assert_true(host.last_drawn_texts_of(w1).contains("Count: 1"))
  assert_eq(host.cursor_of(w1), Some(@wire.CursorKind::PointingHand))
  assert_eq(host.cursor_of(w2), Some(@wire.CursorKind::Arrow))
  let w2_idle = host.send_event(w2, @wire.HostEvent::IdleTick).unwrap()
  assert_true(w2_idle.is_noop())

  // Interact with w2 only -> w1 stays untouched (idle noop).
  ignore(click_window(host, w2, 106.0, 92.0).unwrap())
  assert_true(host.last_drawn_texts_of(w2).contains("Status: Active"))
  assert_eq(host.cursor_of(w2), Some(@wire.CursorKind::PointingHand))
  let w1_idle = host.send_event(w1, @wire.HostEvent::IdleTick).unwrap()
  assert_true(w1_idle.is_noop())

  // Close w1 -> w1 subsystems and pool immediately clean; w2 completely unaffected!
  let w1_close = host.close_window(w1).unwrap()
  assert_true(w1_close.is_noop())
  assert_true(w1_close.scene_retired_ids.length() >= 3)
  assert_false(rt.is_window_alive(w1))
  assert_true(rt.is_window_alive(w2))
  assert_eq(rt.active_window_count(), 1)
  let w1_diag = rt.query_diagnostics(w1).unwrap()
  assert_true(w1_diag.disposed)
  assert_true(w1_diag.is_window_strictly_clean())
  assert_false(w1_diag.delta_clean) // shared Runtime still holds w2!
  assert_eq(host.pool_of(w1).unwrap().active_count(), 0)
  assert_eq(host.pool_of(w1).unwrap().violation_count(), 0)

  // Stale w1 handle rejected across EVERY runtime operation with zero pollution on w2.
  let dummy_pool = @app.ShapedTextPool::new()
  let idle_wire = @wire.encode_host_event(@wire.HostEvent::IdleTick).unwrap()
  assert_eq(
    rt.render_frame_wire(w1, dummy_pool),
    Err(@app.WindowError::StaleWindowHandle),
  )
  assert_eq(
    rt.dispatch_event(w1, @wire.HostEvent::IdleTick, dummy_pool),
    Err(@app.WindowError::StaleWindowHandle),
  )
  assert_eq(
    rt.dispatch_event_wire(w1, idle_wire, dummy_pool),
    Err(@app.WindowError::StaleWindowHandle),
  )
  assert_eq(rt.ack_frame(w1, 0), Err(@app.WindowError::StaleWindowHandle))
  assert_eq(rt.reject_frame(w1, 0), Err(@app.WindowError::StaleWindowHandle))
  assert_eq(rt.on_surface_lost(w1), Err(@app.WindowError::StaleWindowHandle))
  assert_eq(
    rt.destroy_window_wire(w1, dummy_pool),
    Err(@app.WindowError::StaleWindowHandle),
  )
  assert_eq(rt.window_diagnostics(w1), Err(@app.WindowError::StaleWindowHandle))

  // Open w3: reuses w1's window_id slot with incremented host_generation (ABA proof!).
  let w3 = host
    .open_window_by_kind(
      @app.APP_KIND_DPI_SEAM_TEST,
      width=360.0,
      height=240.0,
      scale_factor=1.25,
    )
    .unwrap()
  assert_eq(w3.window_id, w1.window_id)
  assert_eq(w3.host_generation, w1.host_generation + 1)
  assert_eq(rt.active_window_count(), 2)

  // Injecting late click / close / surface-lost to OLD w1 MUST NOT affect w3!
  assert_eq(
    click_window(host, w1, 96.0, 128.0),
    Err(@app.WindowError::StaleWindowHandle),
  )
  assert_eq(host.close_window(w1), Err(@app.WindowError::StaleWindowHandle))
  assert_eq(
    host.trigger_surface_lost(w1),
    Err(@app.WindowError::StaleWindowHandle),
  )
  assert_true(rt.is_window_alive(w3))
  assert_true(host.send_event(w3, @wire.HostEvent::IdleTick).unwrap().is_noop())

  // w2 continues operating normally until closed.
  ignore(click_window(host, w2, 106.0, 92.0).unwrap())
  assert_true(host.last_drawn_texts_of(w2).contains("Status: Standby"))

  // Close remaining windows (w2 via direct close, w3 via raw HostEvent::Close wire bytes!) -> shared @delta.Runtime clean!
  ignore(host.close_window(w2).unwrap())
  let close_wire = @wire.encode_host_event(@wire.HostEvent::Close).unwrap()
  let w3_pool = host.pool_of(w3).unwrap()
  let w3_close_bytes = rt.dispatch_event_wire(w3, close_wire, w3_pool).unwrap()
  let w3_close_dec = @wire.decode_frame_commit(w3_close_bytes).unwrap()
  w3_pool.apply_commit(w3_close_dec)
  assert_false(rt.is_window_alive(w3))
  assert_eq(
    rt.dispatch_event_wire(w3, close_wire, w3_pool),
    Err(@app.WindowError::StaleWindowHandle),
  )
  assert_eq(rt.active_window_count(), 0)
  assert_true(rt.is_runtime_clean())
  assert_true(rt.query_diagnostics(w2).unwrap().is_strictly_clean())
  assert_true(rt.query_diagnostics(w3).unwrap().is_strictly_clean())
  assert_eq(host.pool_of(w2).unwrap().active_count(), 0)
  assert_eq(host.pool_of(w2).unwrap().violation_count(), 0)
  assert_eq(w3_pool.active_count(), 0)
  assert_eq(w3_pool.violation_count(), 0)
}

///|
test "Core Goal 2: DPI hot-switch invalidate_text_measurement, Live Resize, 50.5px zero subpixel seam, and steady-state micro-damage" {
  let red = @locus.Color::from_rgb8(220, 38, 38)
  let blue = @locus.Color::from_rgb8(37, 99, 235)
  let host = @app.MultiWindowVirtualHost::new()
  let rt = host.runtime()

  // 1. Verify DPI scale change forces invalidate_text_measurement even on roots whose
  //    text strings do NOT depend on ctx.scale_factor() (counter_app_root has 3 text nodes).
  let counter_w = host
    .open_window_by_kind(
      @app.APP_KIND_COUNTER,
      width=400.0,
      height=300.0,
      scale_factor=1.0,
    )
    .unwrap()
  let counter_pool = host.pool_of(counter_w).unwrap()
  let counter_measures_before = counter_pool.measure_calls()
  let counter_dpi = host
    .send_event(
      counter_w,
      @wire.HostEvent::Resize(width=400.0, height=300.0, scale_factor=2.0),
    )
    .unwrap()
  assert_false(counter_dpi.is_noop())
  let counter_stats = rt.query_last_stats(counter_w).unwrap()
  assert_true(counter_stats.text_measure_calls >= 3)
  assert_true(counter_pool.measure_calls() >= counter_measures_before + 3)

  // Redundant Resize with identical (width, height, scale_factor) must NOT mark full dirty or remeasure!
  let counter_same = host
    .send_event(
      counter_w,
      @wire.HostEvent::Resize(width=400.0, height=300.0, scale_factor=2.0),
    )
    .unwrap()
  assert_true(counter_same.is_noop())
  assert_eq(rt.query_last_stats(counter_w).unwrap().text_measure_calls, 0)
  ignore(host.close_window(counter_w).unwrap())

  // 2. Open dpi_seam_root at 1.0x and sweep 1.0x -> 2.0x -> 1.25x -> 1.5x -> 1.25x + Live Resize.
  let seam_w = host
    .open_window_by_kind(
      @app.APP_KIND_DPI_SEAM_TEST,
      width=400.0,
      height=300.0,
      scale_factor=1.0,
    )
    .unwrap()
  let check_seam = fn(
    frame : @wire.DecodedFrameCommit,
    scale : Double,
  ) -> Unit raise {
    let r_rect = find_rect_by_solid_color(frame, red).unwrap()
    let b_rect = find_rect_by_solid_color(frame, blue).unwrap()
    // Pixel-snapped edges must land on exact integer physical coordinates.
    assert_near_integer(r_rect.x() * scale)
    assert_near_integer((r_rect.x() + r_rect.width()) * scale)
    assert_near_integer(b_rect.x() * scale)
    assert_near_integer((b_rect.x() + b_rect.width()) * scale)
    let r_right_phys = ((r_rect.x() + r_rect.width()) * scale).round().to_int()
    let b_left_phys = (b_rect.x() * scale).round().to_int()
    let r_top_phys = (r_rect.y() * scale).round().to_int()
    let b_top_phys = (b_rect.y() * scale).round().to_int()
    let r_bot_phys = ((r_rect.y() + r_rect.height()) * scale).round().to_int()
    let b_bot_phys = ((b_rect.y() + b_rect.height()) * scale).round().to_int()
    assert_eq(r_right_phys, b_left_phys) // Zero 1px subpixel seam!
    assert_eq(r_top_phys, b_top_phys)
    assert_eq(r_bot_phys, b_bot_phys)
  }

  // Initial 1.0x frame
  check_seam(host.last_frame_of(seam_w).unwrap(), 1.0)

  // Hot-switch DPI sequence: 1.0x -> 2.0x -> 1.25x -> 1.5x -> 1.25x
  let dpi_steps : Array[Double] = [2.0, 1.25, 1.5, 1.25]
  for scale in dpi_steps {
    let f = host
      .send_event(
        seam_w,
        @wire.HostEvent::Resize(width=400.0, height=300.0, scale_factor=scale),
      )
      .unwrap()
    assert_false(f.is_noop())
    assert_true(f.has_damage())
    assert_true(f.has_ops())
    let st = rt.query_last_stats(seam_w).unwrap()
    assert_true(st.text_measure_calls >= 2)
    assert_eq(st.damage_area, 400.0 * 300.0)
    check_seam(f, scale)
  }

  // Continuous Live Resize sequence at 1.25x (pure size changes)
  let resize_steps : Array[(Double, Double)] = [
    (460.0, 320.0),
    (520.0, 360.0),
    (480.0, 310.0),
  ]
  for pair in resize_steps {
    let (w, h) = pair
    let f = host
      .send_event(
        seam_w,
        @wire.HostEvent::Resize(width=w, height=h, scale_factor=1.25),
      )
      .unwrap()
    assert_false(f.is_noop())
    assert_true(f.has_damage())
    assert_true(f.has_ops())
    let st = rt.query_last_stats(seam_w).unwrap()
    assert_eq(st.damage_area, w * h)
    check_seam(f, 1.25)
  }

  // Steady-state after Live Resize & DPI switch:
  // 1) Idle tick -> noop
  let idle = host.send_event(seam_w, @wire.HostEvent::IdleTick).unwrap()
  assert_true(idle.is_noop())

  // 2) Hover Bump button at (96, 128) -> PointingHand, 0 layout, 0 measure, strictly local damage!
  let hover = host
    .send_event(
      seam_w,
      @wire.HostEvent::PointerMove(pointer_id=0, x=96.0, y=128.0, modifiers=0),
    )
    .unwrap()
  assert_false(hover.is_noop())
  assert_eq(host.cursor_of(seam_w), Some(@wire.CursorKind::PointingHand))
  let hover_st = rt.query_last_stats(seam_w).unwrap()
  assert_eq(hover_st.layout_patches, 0)
  assert_eq(hover_st.text_measure_calls, 0)
  assert_true(hover_st.damage_area > 0.0)
  assert_true(hover_st.damage_area < 20000.0)
  // Damage rect must NOT touch the top 50.5px seam boxes (y in 16..56).
  for dr in hover.display_frame.damage_rects() {
    assert_true(dr.y() >= 60.0)
  }

  // 3) Click Bump button -> label updates with local micro-damage (NOT full 480x310 = 148,800 px^2!).
  let clicked = click_window(host, seam_w, 96.0, 128.0).unwrap()
  assert_false(clicked.is_noop())
  assert_true(
    host.last_drawn_texts_of(seam_w).contains("Scale: 1.25 Clicks: 1"),
  )
  let click_st = rt.query_last_stats(seam_w).unwrap()
  assert_true(click_st.damage_area > 0.0)
  assert_true(click_st.damage_area < 30000.0)
  for dr in clicked.display_frame.damage_rects() {
    assert_true(dr.y() >= 60.0)
  }

  // 4) Pure visual-only update -> 0 layout, 0 measure, local micro-damage!
  ignore(
    host
    .send_event(
      seam_w,
      @wire.HostEvent::PointerMove(pointer_id=0, x=350.0, y=250.0, modifiers=0),
    )
    .unwrap(),
  )
  let vis = host
    .send_event(seam_w, @wire.HostEvent::TriggerVisualOnlyUpdate)
    .unwrap()
  assert_false(vis.is_noop())
  let vis_st = rt.query_last_stats(seam_w).unwrap()
  assert_eq(vis_st.layout_patches, 0)
  assert_eq(vis_st.text_measure_calls, 0)
  assert_true(vis_st.damage_area < 20000.0)

  ignore(host.close_window(seam_w).unwrap())
  assert_true(rt.is_runtime_clean())
  assert_eq(rt.query_diagnostics(seam_w).unwrap().tracked_text_nodes, 0)
  assert_eq(host.pool_of(seam_w).unwrap().active_count(), 0)
  assert_eq(host.pool_of(seam_w).unwrap().violation_count(), 0)
}

///|
test "Core Goal 3 (Scenario 4 + strict explicit ack): never advances baseline implicitly, rejects bad seqs, recovers after reject_frame with continued clicks" {
  // Part A: Strict explicit ack_frame / reject_frame whitebox invariants on DesktopRuntime.
  let rt = @app.DesktopRuntime::new()
  let pool = @app.ShapedTextPool::new()
  let h = rt
    .create_window_by_kind(@app.APP_KIND_COUNTER, width=400.0, height=300.0)
    .unwrap()
  let session = rt.window_session(h).unwrap()

  // Before any render: ack/reject must return NoPendingCommit.
  assert_eq(
    rt.ack_frame(h, 0),
    Err(@app.WindowError::FrameAck(@app.FrameAckError::NoPendingCommit)),
  )
  assert_eq(
    rt.reject_frame(h, 0),
    Err(@app.WindowError::FrameAck(@app.FrameAckError::NoPendingCommit)),
  )

  // Render candidate frame 0: baseline MUST NOT advance implicitly!
  let c0 = @wire.decode_frame_commit(rt.render_frame_wire(h, pool).unwrap()).unwrap()
  assert_eq(c0.frame_seq, 0)
  assert_true(c0.scene_acquired_ids.length() >= 3)
  assert_true(session.has_pending_commit())
  assert_eq(session.pending_frame_seq(), Some(0))
  assert_eq(session.confirmed_shaped_text_count(), 0)

  // Mismatched frame_seq rejected without advancing baseline or clearing pending_commit.
  assert_eq(
    rt.ack_frame(h, 42),
    Err(
      @app.WindowError::FrameAck(
        @app.FrameAckError::FrameSeqMismatch(expected=0, actual=42),
      ),
    ),
  )
  assert_eq(
    rt.reject_frame(h, 42),
    Err(
      @app.WindowError::FrameAck(
        @app.FrameAckError::FrameSeqMismatch(expected=0, actual=42),
      ),
    ),
  )
  assert_eq(session.confirmed_shaped_text_count(), 0)

  // Rendering frame 1 BEFORE acking frame 0 discards unacked candidate, keeps baseline at 0,
  // marks full viewport dirty, and re-emits full scene_acquired_ids.
  let c1 = @wire.decode_frame_commit(rt.render_frame_wire(h, pool).unwrap()).unwrap()
  assert_eq(c1.frame_seq, 1)
  assert_eq(c1.scene_acquired_ids, c0.scene_acquired_ids)
  assert_eq(c1.scene_retired_ids, [])
  assert_eq(rt.query_last_stats(h).unwrap().damage_area, 400.0 * 300.0)
  assert_eq(session.confirmed_shaped_text_count(), 0)

  // Explicit ack of frame 1 advances confirmed baseline and clears pending_commit.
  pool.apply_commit(c1)
  assert_eq(rt.ack_frame(h, 1), Ok(()))
  assert_false(session.has_pending_commit())
  assert_eq(
    session.confirmed_shaped_text_count(),
    c1.scene_acquired_ids.length(),
  )
  // Double-ack rejected.
  assert_eq(
    rt.ack_frame(h, 1),
    Err(@app.WindowError::FrameAck(@app.FrameAckError::NoPendingCommit)),
  )

  let close_c = @wire.decode_frame_commit(
    rt.destroy_window_wire(h, pool).unwrap(),
  ).unwrap()
  pool.apply_commit(close_c)
  assert_true(rt.is_runtime_clean())
  assert_eq(pool.active_count(), 0)
  assert_eq(pool.violation_count(), 0)

  // Part B: Scenario 4 on MultiWindowVirtualHost with APP_KIND_LIFECYCLE_PROBE:
  // reject candidate frame -> continue receiving clicks -> automatic full-viewport resync.
  let host = @app.MultiWindowVirtualHost::new()
  let pw = host
    .open_window_by_kind(
      @app.APP_KIND_LIFECYCLE_PROBE,
      width=400.0,
      height=300.0,
    )
    .unwrap()
  let p_pool = host.pool_of(pw).unwrap()
  let orig_click_id = find_shaped_id_by_text(
    host.last_frame_of(pw).unwrap(),
    p_pool,
    "ProbeClicks: 0",
  ).unwrap()

  // Click #1 staged -> host REJECTS candidate!
  let rej_frame = click_window_staged(host, pw, 96.0, 36.0).unwrap()
  let rejected_id = find_shaped_id_by_text(rej_frame, p_pool, "ProbeClicks: 1").unwrap()
  assert_true(rej_frame.scene_acquired_ids.contains(rejected_id))
  assert_true(rej_frame.scene_retired_ids.contains(orig_click_id))
  // While staged, rejected_id has candidate_held > 0 and scene_held == false.
  let (_, scene_held_staged, cand_held_staged, _) = p_pool
    .holder_counts(rejected_id)
    .unwrap()
  assert_false(scene_held_staged)
  assert_true(cand_held_staged >= 1)

  assert_eq(host.reject_staged(pw), Ok(()))
  // After reject: orig_click_id STILL scene_held == true; rejected_id STILL layout_held == true, scene_held == false, candidate_held == 0.
  let (_, orig_scene_still, _, _) = p_pool.holder_counts(orig_click_id).unwrap()
  assert_true(orig_scene_still)
  assert_eq(p_pool.violation_count(), 0)

  // Continue clicking (#2) after rejection:
  // Step 1: PointerDown after reject immediately triggers full-viewport resync with "ProbeClicks: 1"!
  let resync_down = host
    .send_event_staged(
      pw,
      @wire.HostEvent::PointerDown(
        pointer_id=0,
        x=96.0,
        y=36.0,
        button=@locus.MouseButton::Left,
        click_count=1,
        modifiers=0,
      ),
    )
    .unwrap()
  assert_eq(
    host.runtime().query_last_stats(pw).unwrap().damage_area,
    400.0 * 300.0,
  )
  assert_true(resync_down.scene_acquired_ids.contains(rejected_id))
  assert_true(resync_down.scene_retired_ids.contains(orig_click_id))
  // Reject this intermediate frame too, then complete PointerUp (#2) -> coalesces directly from orig_click_id to new_click_id!
  assert_eq(host.reject_staged(pw), Ok(()))
  let resync_up = host
    .send_event(
      pw,
      @wire.HostEvent::PointerUp(
        pointer_id=0,
        x=96.0,
        y=36.0,
        button=@locus.MouseButton::Left,
        click_count=1,
        modifiers=0,
      ),
    )
    .unwrap()
  let new_click_id = find_shaped_id_by_text(resync_up, p_pool, "ProbeClicks: 2").unwrap()
  assert_eq(
    host.runtime().query_last_stats(pw).unwrap().damage_area,
    400.0 * 300.0,
  )
  assert_true(resync_up.scene_acquired_ids.contains(new_click_id))
  assert_false(resync_up.scene_acquired_ids.contains(rejected_id))
  assert_true(resync_up.scene_retired_ids.contains(orig_click_id))
  // Rejected intermediate ID was never confirmed by host and has been released by layout -> reclaimed cleanly!
  assert_false(p_pool.is_live(rejected_id))
  assert_false(p_pool.is_live(orig_click_id))
  assert_true(p_pool.is_live(new_click_id))
  assert_true(host.last_drawn_texts_of(pw).contains("ProbeClicks: 2"))
  assert_eq(p_pool.violation_count(), 0)

  // Now test single-reject + normal click (#3) recovery end-to-end!
  let rej_click3 = click_window_staged(host, pw, 96.0, 36.0).unwrap()
  let click3_id = find_shaped_id_by_text(rej_click3, p_pool, "ProbeClicks: 3").unwrap()
  assert_eq(host.reject_staged(pw), Ok(()))
  let recovered_click4 = click_window(host, pw, 96.0, 36.0).unwrap()
  let click4_id = find_shaped_id_by_text(
    recovered_click4, p_pool, "ProbeClicks: 4",
  ).unwrap()
  assert_true(host.last_drawn_texts_of(pw).contains("ProbeClicks: 4"))
  assert_false(p_pool.is_live(click3_id))
  assert_true(p_pool.is_live(click4_id))
  assert_eq(p_pool.violation_count(), 0)

  // Move pointer away from button so TriggerVisualOnlyUpdate mutates visible normal fill,
  // then verify direct post-reject render_frame emits exact full-viewport damage!
  ignore(
    host
    .send_event(
      pw,
      @wire.HostEvent::PointerMove(pointer_id=0, x=320.0, y=240.0, modifiers=0),
    )
    .unwrap(),
  )
  let rej2 = host
    .send_event_staged(pw, @wire.HostEvent::TriggerVisualOnlyUpdate)
    .unwrap()
  assert_false(rej2.is_noop())
  assert_eq(host.reject_staged(pw), Ok(()))
  let full_resync = host.render_frame_staged(pw).unwrap()
  ignore(host.ack_staged(pw).unwrap())
  assert_eq(
    host.runtime().query_last_stats(pw).unwrap().damage_area,
    400.0 * 300.0,
  )
  assert_true(full_resync.has_ops())

  // Returns to steady-state idle noop & local micro-damage afterwards.
  assert_true(host.send_event(pw, @wire.HostEvent::IdleTick).unwrap().is_noop())
  ignore(host.close_window(pw).unwrap())
  assert_true(host.runtime().is_runtime_clean())
  assert_eq(p_pool.active_count(), 0)
  assert_eq(p_pool.violation_count(), 0)
}

///|
test "Core Goal 3 (Scenarios 1, 2, 3): lifecycle_probe_root ProbeStep(1..5) dual-node split delete, A->B->A, set_user_tag zero-remeasure" {
  let host = @app.MultiWindowVirtualHost::new()
  let rt = host.runtime()
  let pw = host
    .open_window_by_kind(
      @app.APP_KIND_LIFECYCLE_PROBE,
      width=400.0,
      height=300.0,
    )
    .unwrap()
  let pool = host.pool_of(pw).unwrap()
  let f0 = host.last_frame_of(pw).unwrap()

  let s1 = find_shaped_id_by_text(f0, pool, "Shared Paragraph").unwrap()
  let id_a = find_shaped_id_by_text(f0, pool, "ABA-Alpha").unwrap()
  let id_b = find_shaped_id_by_text(f0, pool, "ABA-Beta").unwrap()
  let r1 = find_shaped_id_by_text(f0, pool, "Rebind-Text").unwrap()
  assert_eq(count_draw_text_run_for_id(f0, s1), 1)

  // Step 1: Dual-node shared mount (node_a + node_b both hold S1).
  let f_step1 = host.send_event(pw, @wire.HostEvent::ProbeStep(step=1)).unwrap()
  assert_false(f_step1.is_noop())
  assert_false(f_step1.scene_retired_ids.contains(s1))
  assert_true(pool.is_live(s1))
  assert_eq(count_draw_text_run_for_id(f_step1, s1), 1) // node_b drawn in its new local damage rect

  // Step 2: Split-frame first delete (remove node_a + its layout node; node_b still holds S1).
  let tracked_before_step2 = rt.window_diagnostics(pw).unwrap().tracked_text_nodes
  let f_step2 = host.send_event(pw, @wire.HostEvent::ProbeStep(step=2)).unwrap()
  assert_eq(
    rt.window_diagnostics(pw).unwrap().tracked_text_nodes,
    tracked_before_step2 - 1,
  )
  assert_false(f_step2.scene_retired_ids.contains(s1))
  assert_true(pool.is_live(s1))
  // Layout has released S1, but scene STILL holds S1 via node_b!
  let (s1_layout, s1_scene, s1_cand, s1_gpu) = pool.holder_counts(s1).unwrap()
  assert_false(s1_layout)
  assert_true(s1_scene)
  assert_eq(s1_cand, 0)
  assert_eq(s1_gpu, 0)

  // Trigger full redraw via SurfaceLost to prove node_b STILL renders S1 safely with zero UAF!
  let f_still_shared = host
    .send_event(pw, @wire.HostEvent::SurfaceLost)
    .unwrap()
  assert_eq(count_draw_text_run_for_id(f_still_shared, s1), 1)
  assert_eq(pool.violation_count(), 0)

  // Step 3: Split-frame last delete (remove node_b -> S1 retires and physically reclaims!).
  let f_step3 = host.send_event(pw, @wire.HostEvent::ProbeStep(step=3)).unwrap()
  assert_true(f_step3.scene_retired_ids.contains(s1))
  assert_false(pool.is_live(s1))
  assert_eq(pool.violation_count(), 0)

  // Step 4: Same-frame A -> B -> A cancels A's pending retirement; zero premature release!
  let phys_before_aba = pool.physical_release_calls()
  let f_step4 = host.send_event(pw, @wire.HostEvent::ProbeStep(step=4)).unwrap()
  assert_eq(f_step4.scene_acquired_ids, [])
  assert_eq(f_step4.scene_retired_ids, [])
  assert_true(pool.is_live(id_a))
  assert_true(pool.is_live(id_b))
  assert_eq(pool.physical_release_calls(), phys_before_aba)
  assert_eq(pool.violation_count(), 0)

  // Step 5: set_user_tag zero-remeasure rebind -> text_measure_calls == 0, layout_upserts >= 1, R1 preserved!
  let measures_before_rebind = pool.measure_calls()
  let phys_before_rebind = pool.physical_release_calls()
  let f_step5 = host.send_event(pw, @wire.HostEvent::ProbeStep(step=5)).unwrap()
  let st5 = rt.query_last_stats(pw).unwrap()
  assert_eq(st5.text_measure_calls, 0)
  assert_true(st5.layout_upserts >= 1)
  assert_eq(pool.measure_calls(), measures_before_rebind)
  assert_eq(pool.physical_release_calls(), phys_before_rebind)
  assert_eq(f_step5.scene_acquired_ids, [])
  assert_eq(f_step5.scene_retired_ids, [])
  assert_true(pool.is_live(r1))
  assert_eq(count_draw_text_run_for_id(f_step5, r1), 1)
  assert_eq(pool.violation_count(), 0)

  // Teardown cleans everything to zero with exact measure == physical_release parity.
  ignore(host.close_window(pw).unwrap())
  assert_true(rt.is_runtime_clean())
  assert_eq(pool.active_count(), 0)
  assert_eq(pool.violation_count(), 0)
  assert_eq(pool.physical_release_calls(), pool.measure_calls())
}

///|
test "Core Goal 3 (Scenarios 5 & 6): surface-loss recovery (direct + wire) and early close while async GPU flight is active" {
  let host = @app.MultiWindowVirtualHost::new()
  let rt = host.runtime()

  // Scenario 5A: Direct trigger_surface_lost() + render_frame_staged() produces exact cold-render parity.
  let w1 = host
    .open_window_by_kind(
      @app.APP_KIND_DPI_SEAM_TEST,
      width=400.0,
      height=300.0,
      scale_factor=1.25,
    )
    .unwrap()
  ignore(click_window(host, w1, 96.0, 128.0).unwrap())
  assert_true(host.send_event(w1, @wire.HostEvent::IdleTick).unwrap().is_noop())
  let confirmed_before_sl = rt
    .window_session(w1)
    .unwrap()
    .confirmed_shaped_text_count()
  assert_eq(host.trigger_surface_lost(w1), Ok(()))
  assert_eq(
    rt.window_session(w1).unwrap().confirmed_shaped_text_count(),
    confirmed_before_sl,
  )
  let recovered = host.render_frame_staged(w1).unwrap()
  ignore(host.ack_staged(w1).unwrap())
  assert_false(recovered.is_noop())
  assert_true(recovered.has_damage())
  assert_true(recovered.has_ops())
  assert_eq(recovered.scene_acquired_ids, [])
  assert_eq(recovered.scene_retired_ids, [])
  assert_eq(rt.query_last_stats(w1).unwrap().damage_area, 400.0 * 300.0)
  assert_true(host.last_drawn_texts_of(w1).contains("Scale: 1.25 Clicks: 1"))

  // Scenario 5B: HostEvent::SurfaceLost wire event while an unacked candidate exists drops candidate & resyncs!
  let staged_before_sl = click_window_staged(host, w1, 96.0, 128.0).unwrap()
  let sl_recovered = host.send_event(w1, @wire.HostEvent::SurfaceLost).unwrap()
  assert_eq(
    rt.ack_frame(w1, staged_before_sl.frame_seq),
    Err(@app.WindowError::FrameAck(@app.FrameAckError::NoPendingCommit)),
  )
  assert_false(sl_recovered.is_noop())
  assert_eq(rt.query_last_stats(w1).unwrap().damage_area, 400.0 * 300.0)
  assert_true(host.last_drawn_texts_of(w1).contains("Scale: 1.25 Clicks: 2"))
  assert_eq(host.pool_of(w1).unwrap().violation_count(), 0)

  // Scenario 6: Early window close while async GPU flight is STILL active!
  // Open w2 alongside w1 so we also confirm w1's early close does not disturb w2.
  let w2 = host
    .open_window_by_kind(
      @app.APP_KIND_COUNTER,
      width=320.0,
      height=240.0,
      scale_factor=1.0,
    )
    .unwrap()
  // Stage a full-viewport SurfaceLost recovery frame on w1 and commit with async_gpu=true!
  ignore(host.send_event_staged(w1, @wire.HostEvent::SurfaceLost).unwrap())
  let ticket = host.ack_staged(w1, async_gpu=true).unwrap().unwrap()
  assert_true(ticket.drawn_ids.length() >= 2)
  let w1_pool = host.pool_of(w1).unwrap()

  // Close w1 BEFORE GPU flight completes!
  let close_f = host.close_window(w1).unwrap()
  assert_true(close_f.is_noop())
  assert_false(rt.is_window_alive(w1))
  assert_true(rt.query_diagnostics(w1).unwrap().is_window_strictly_clean())
  // Physical shaped-text objects MUST stay alive while gpu_in_flight > 0!
  assert_true(w1_pool.active_count() >= 2)
  for id in ticket.drawn_ids {
    assert_true(w1_pool.is_live(id))
    let (lh, sh, ch, gf) = w1_pool.holder_counts(id).unwrap()
    assert_false(lh)
    assert_false(sh)
    assert_eq(ch, 0)
    assert_true(gf >= 1)
  }
  assert_eq(w1_pool.violation_count(), 0)

  // Complete GPU flight AFTER window close -> deferred physical release drains to 0!
  assert_true(host.finish_gpu_flight(w1, ticket))
  assert_eq(w1_pool.active_count(), 0)
  assert_eq(w1_pool.violation_count(), 0)
  assert_eq(w1_pool.physical_release_calls(), w1_pool.measure_calls())

  // w2 remained healthy and now closes cleanly -> shared runtime is_clean!
  assert_true(rt.is_window_alive(w2))
  ignore(host.close_window(w2).unwrap())
  assert_true(rt.is_runtime_clean())
  assert_eq(host.pool_of(w2).unwrap().active_count(), 0)
  assert_eq(host.pool_of(w2).unwrap().violation_count(), 0)

  // Direct four-party ShapedTextPool matrix: physical release fires ONLY when all 4 reach 0.
  let p = @app.ShapedTextPool::new()
  let res = p.measure(
    "FourParty",
    @layout.TextStyle::default(),
    @layout.AvailableSpace::max_content(),
    @layout.AvailableSpace::max_content(),
  )
  let id = res.shaped_text_id().to_u64().to_int()
  p.scene_acquire(id)
  p.begin_candidate(id)
  p.begin_gpu_flight(id)
  assert_eq(p.holder_counts(id), Some((true, true, 1, 1)))
  p.release(res.shaped_text_id())
  assert_true(p.is_live(id))
  p.scene_retire(id)
  assert_true(p.is_live(id))
  p.end_candidate(id)
  assert_true(p.is_live(id))
  assert_eq(p.physical_release_calls(), 0)
  p.end_gpu_flight(id)
  assert_false(p.is_live(id))
  assert_eq(p.physical_release_calls(), 1)
  assert_eq(p.violation_count(), 0)
  // Negative: double-ending an already released ID increments violation_count.
  p.end_gpu_flight(id)
  assert_eq(p.violation_count(), 1)
}
