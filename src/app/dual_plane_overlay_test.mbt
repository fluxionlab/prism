///|
fn collect_drawn_texts(
  frame : @wire.DecodedFrameCommit,
  pool : @app.ShapedTextPool,
) -> Array[String] {
  let out : Array[String] = []
  for op in frame.display_frame.ops() {
    match op {
      @locus.RenderOp::DrawTextRun(shaped_text~, ..) =>
        match pool.text_of(shaped_text.to_raw()) {
          Some(t) => out.push(t)
          None => ()
        }
      _ => ()
    }
  }
  out
}

///|
fn contains_str(arr : Array[String], needle : String) -> Bool {
  for s in arr {
    if s == needle {
      return true
    }
  }
  false
}

///|
test "M-01.1: dual-plane overlay separation, noop alignment, live toggle & dynamic OverlayLayer inheritance" {
  let rt = @app.DesktopRuntime::new()
  let popup_ref : Ref[@widgets.Popover?] = Ref(None)
  let base_atom_ref : Ref[@delta.Atom[String]?] = Ref(None)
  let dyn_atom_ref : Ref[@delta.Atom[Bool]?] = Ref(None)

  let root = (ctx : @app.ViewCtx) => {
    let base_a = ctx.atom("BaseInitial")
    let dyn_a = ctx.atom(false)
    base_atom_ref.val = Some(base_a)
    dyn_atom_ref.val = Some(dyn_a)

    let layer = @app.overlay_layer(ctx).unwrap()
    let pop = @widgets.Popover::try_new(
      layer,
      owner=ctx.scope(),
      config=@widgets.PopoverConfig::new(
        width=140.0,
        height=60.0,
        backdrop=@widgets.BackdropPolicy::PassThroughBoxNone,
        dismiss_on_outside_click=false,
      ),
    ).unwrap()
    popup_ref.val = Some(pop)

    @app.box(ctx)
    ..style(
      @layout.flex_column()
      .with_size(
        @layout.px(ctx.viewport_width()),
        @layout.px(ctx.viewport_height()),
      )
      .with_padding(@layout.edges_uniform(12.0)),
    )
    ..background(@locus.Color::from_rgb8(245, 247, 250))
    ..children(body => {
      @app.text(body, () => base_a.get())
      ..style(@layout.block_style().with_size(@layout.px(200.0), @layout.px(28.0)))
      .mount()

      // Dynamic OverlayLayer mounted AFTER split_overlay_plane is enabled.
      body.mount_dynamic(() => dyn_a.get(), dyn_ctx => {
        let dyn_layer = @app.overlay_layer(dyn_ctx).unwrap()
        let dyn_pop = @widgets.Popover::try_new(
          dyn_layer,
          owner=dyn_ctx.scope(),
          config=@widgets.PopoverConfig::new(
            width=120.0,
            height=44.0,
            backdrop=@widgets.BackdropPolicy::PassThroughBoxNone,
            dismiss_on_outside_click=false,
          ),
        ).unwrap()
        ignore(
          dyn_pop.open_at_anchor(
            @locus.Rect::new(220.0, 20.0, 40.0, 20.0),
            mount_content=(scope, panel, _rect) => {
              let child_ctx = dyn_ctx.child_ctx(
                layout_parent=dyn_layer.root_layout().unwrap(),
                scene_parent=panel,
                scope~,
              )
              @app.static_text(child_ctx, "DynOverlayText").mount()
            },
          ),
        )
      })
    })
    .mount()
  }

  // Create window in default single-plane mode (100% backward compat).
  let handle = rt
    .create_window(root, width=480.0, height=320.0, scale_factor=1.0)
    .unwrap()
  assert_eq(rt.split_overlay_plane(handle), Ok(false))
  let pool = @app.ShapedTextPool::new()

  // Single-plane Frame 0: no overlay commit emitted, ack_overlay_frame rejected.
  let f0_bytes = rt.render_frame_wire(handle, pool).unwrap()
  assert_eq(rt.take_pending_overlay_commit_wire(handle), Ok(None))
  assert_eq(
    rt.ack_overlay_frame(handle, 0),
    Err(@app.WindowError::FrameAck(@app.FrameAckError::NoPendingCommit)),
  )
  assert_eq(
    rt.reject_overlay_frame(handle, 0),
    Err(@app.WindowError::FrameAck(@app.FrameAckError::NoPendingCommit)),
  )
  let f0 = @wire.decode_frame_commit(f0_bytes).unwrap()
  pool.apply_commit(f0)
  assert_eq(rt.ack_frame(handle, f0.frame_seq), Ok(()))

  // Dynamically enable split_overlay_plane mid-session (retroactive set_plane).
  assert_eq(rt.set_split_overlay_plane(handle, true), Ok(()))
  assert_eq(rt.split_overlay_plane(handle), Ok(true))

  // Open popup on the existing overlay_layer and mount a dynamic OverlayLayer AFTER enabling split_overlay_plane.
  let pop = popup_ref.val.unwrap()
  let scene = rt.window_session(handle).unwrap().scene_graph()
  ignore(
    pop.open_at_anchor(
      @locus.Rect::new(20.0, 40.0, 60.0, 24.0),
      mount_content=(scope, panel, _rect) => {
        let badge = scene.create_node(
          visual=@locus.NodeVisual::from_box(
            @locus.BoxVisual::new(
              fill=@locus.Paint::solid(@locus.Color::from_rgb8(37, 99, 235)),
            ),
            pointer_events=@locus.PointerEvents::Auto,
          ),
          rect=@locus.Rect::new(8.0, 8.0, 80.0, 24.0),
          scope~,
        )
        ignore(scene.append_child(panel, badge))
      },
    ),
  )
  dyn_atom_ref.val.unwrap().set(true)

  // Render Frame 1 in dual-plane mode: base has BaseInitial, overlay has DynOverlayText!
  let f1_base_bytes = rt.render_frame_wire(handle, pool).unwrap()
  let f1_ov_bytes = rt.take_pending_overlay_commit_wire(handle).unwrap().unwrap()
  let f1_base = @wire.decode_frame_commit(f1_base_bytes).unwrap()
  let f1_ov = @wire.decode_frame_commit(f1_ov_bytes).unwrap()
  assert_eq(f1_base.frame_seq, f1_ov.frame_seq)
  assert_eq(f1_ov.scene_acquired_ids.length(), 0)
  assert_eq(f1_ov.scene_retired_ids.length(), 0)
  assert_false(f1_base.is_noop())
  assert_false(f1_ov.is_noop())
  let base_texts1 = collect_drawn_texts(f1_base, pool)
  let ov_texts1 = collect_drawn_texts(f1_ov, pool)
  assert_true(contains_str(base_texts1, "BaseInitial"))
  assert_false(contains_str(base_texts1, "DynOverlayText"))
  assert_true(contains_str(ov_texts1, "DynOverlayText"))
  assert_false(contains_str(ov_texts1, "BaseInitial"))

  // Stage both, commit overlay then base, ack both!
  let sb1 = pool.stage_candidate(f1_base)
  let so1 = pool.stage_candidate(f1_ov)
  pool.commit_candidate_sync(so1, f1_ov)
  pool.commit_candidate_sync(sb1, f1_base)
  assert_eq(rt.ack_overlay_frame(handle, f1_ov.frame_seq), Ok(()))
  assert_eq(rt.ack_frame(handle, f1_base.frame_seq), Ok(()))

  // Frame 2: Base-only text update -> base redraws, overlay STILL emits matching noop!
  base_atom_ref.val.unwrap().set("BaseUpdated")
  let f2_base_bytes = rt.render_frame_wire(handle, pool).unwrap()
  let f2_ov_bytes = rt.take_pending_overlay_commit_wire(handle).unwrap().unwrap()
  let f2_base = @wire.decode_frame_commit(f2_base_bytes).unwrap()
  let f2_ov = @wire.decode_frame_commit(f2_ov_bytes).unwrap()
  assert_eq(f2_base.frame_seq, f2_ov.frame_seq)
  assert_false(f2_base.is_noop())
  assert_true(f2_ov.is_noop())
  assert_false(f2_ov.has_damage())
  assert_false(f2_ov.has_ops())
  assert_eq(f2_ov.scene_acquired_ids.length(), 0)
  assert_eq(f2_ov.scene_retired_ids.length(), 0)
  assert_true(contains_str(collect_drawn_texts(f2_base, pool), "BaseUpdated"))
  let sb2 = pool.stage_candidate(f2_base)
  let so2 = pool.stage_candidate(f2_ov)
  pool.commit_candidate_sync(so2, f2_ov)
  pool.commit_candidate_sync(sb2, f2_base)
  assert_eq(rt.ack_frame(handle, f2_base.frame_seq), Ok(()))
  assert_eq(rt.ack_overlay_frame(handle, f2_ov.frame_seq), Ok(()))

  // Frame 3: Idle tick -> BOTH base and overlay emit matching noop frames!
  let f3_base_bytes = rt.render_frame_wire(handle, pool).unwrap()
  let f3_ov_bytes = rt.take_pending_overlay_commit_wire(handle).unwrap().unwrap()
  let f3_base = @wire.decode_frame_commit(f3_base_bytes).unwrap()
  let f3_ov = @wire.decode_frame_commit(f3_ov_bytes).unwrap()
  assert_eq(f3_base.frame_seq, f3_ov.frame_seq)
  assert_true(f3_base.is_noop())
  assert_true(f3_ov.is_noop())
  assert_eq(rt.ack_overlay_frame(handle, f3_ov.frame_seq), Ok(()))
  assert_eq(rt.ack_frame(handle, f3_base.frame_seq), Ok(()))

  // Toggle back to single-plane mode: base receives BOTH texts again, no overlay wire.
  assert_eq(rt.set_split_overlay_plane(handle, false), Ok(()))
  let f4_bytes = rt.render_frame_wire(handle, pool).unwrap()
  assert_eq(rt.take_pending_overlay_commit_wire(handle), Ok(None))
  let f4 = @wire.decode_frame_commit(f4_bytes).unwrap()
  let f4_texts = collect_drawn_texts(f4, pool)
  assert_true(contains_str(f4_texts, "BaseUpdated"))
  assert_true(contains_str(f4_texts, "DynOverlayText"))
  pool.apply_commit(f4)
  assert_eq(rt.ack_frame(handle, f4.frame_seq), Ok(()))

  // Toggle back to dual-plane and teardown cleanly!
  assert_eq(rt.set_split_overlay_plane(handle, true), Ok(()))
  let td_base_bytes = rt.destroy_window_wire(handle, pool).unwrap()
  let td_ov_bytes = rt.take_pending_overlay_commit_wire(handle).unwrap().unwrap()
  let td_base = @wire.decode_frame_commit(td_base_bytes).unwrap()
  let td_ov = @wire.decode_frame_commit(td_ov_bytes).unwrap()
  assert_eq(td_base.frame_seq, td_ov.frame_seq)
  assert_true(td_base.is_noop())
  assert_true(td_ov.is_noop())
  assert_eq(td_ov.scene_acquired_ids.length(), 0)
  assert_eq(td_ov.scene_retired_ids.length(), 0)
  pool.apply_commit(td_ov)
  pool.apply_commit(td_base)
  assert_eq(pool.active_count(), 0)
  assert_eq(pool.violation_count(), 0)
  assert_true(rt.query_diagnostics(handle).unwrap().is_strictly_clean())
  assert_true(rt.is_runtime_clean())
}

///|
test "M-01.1: dual-plane two-phase ack/reject state machine & shared text pool atomic retirement" {
  let rt = @app.DesktopRuntime::new()
  let overlay_text_atom : Ref[@delta.Atom[String]?] = Ref(None)
  let show_overlay_atom : Ref[@delta.Atom[Bool]?] = Ref(None)

  let root = (ctx : @app.ViewCtx) => {
    let ov_text = ctx.atom("OverlayAlpha")
    let show_ov = ctx.atom(true)
    overlay_text_atom.val = Some(ov_text)
    show_overlay_atom.val = Some(show_ov)

    let layer = @app.overlay_layer(ctx).unwrap()
    @app.box(ctx)
    ..style(
      @layout.flex_column().with_size(
        @layout.px(ctx.viewport_width()),
        @layout.px(ctx.viewport_height()),
      ),
    )
    ..children(body => {
      @app.static_text(body, "BaseFixed").mount()
      body.mount_dynamic(() => show_ov.get(), ov_dyn => {
        let ov_ctx = ov_dyn.child_ctx(
          layout_parent=layer.root_layout().unwrap(),
          scene_parent=layer.root_scene(),
          scope=ov_dyn.scope(),
        )
        @app.box(ov_ctx)
        ..style(@layout.flex_row().with_size(@layout.px(180.0), @layout.px(32.0)))
        ..background(@locus.Color::from_rgb8(255, 255, 255))
        ..children(inner => {
          @app.text(inner, () => ov_text.get())
          ..style(
            @layout.block_style().with_size(@layout.px(160.0), @layout.px(24.0)),
          )
          .mount()
        })
        .mount()
      })
    })
    .mount()
  }

  let handle = rt
    .create_window(
      root,
      width=400.0,
      height=300.0,
      scale_factor=1.0,
      split_overlay_plane=true,
    )
    .unwrap()
  let pool = @app.ShapedTextPool::new()
  let session = rt.window_session(handle).unwrap()

  // Frame 0: Order A (ack_overlay_frame first, then ack_frame).
  let f0_b = @wire.decode_frame_commit(rt.render_frame_wire(handle, pool).unwrap()).unwrap()
  let f0_o = @wire.decode_frame_commit(
    rt.take_pending_overlay_commit_wire(handle).unwrap().unwrap(),
  ).unwrap()
  assert_eq(f0_b.frame_seq, 0)
  assert_eq(f0_o.frame_seq, 0)
  assert_eq(session.confirmed_shaped_text_count(), 0)
  assert_true(session.has_pending_commit())

  // Wrong seq rejected before ack.
  assert_eq(
    rt.ack_overlay_frame(handle, 99),
    Err(
      @app.WindowError::FrameAck(
        @app.FrameAckError::FrameSeqMismatch(expected=0, actual=99),
      ),
    ),
  )

  let sb0 = pool.stage_candidate(f0_b)
  let so0 = pool.stage_candidate(f0_o)
  pool.commit_candidate_sync(so0, f0_o)
  assert_eq(rt.ack_overlay_frame(handle, 0), Ok(()))
  // Still pending until base is also acked!
  assert_true(session.has_pending_commit())
  assert_eq(session.confirmed_shaped_text_count(), 0)
  // Duplicate overlay ack returns NoPendingCommit!
  assert_eq(
    rt.ack_overlay_frame(handle, 0),
    Err(@app.WindowError::FrameAck(@app.FrameAckError::NoPendingCommit)),
  )
  pool.commit_candidate_sync(sb0, f0_b)
  assert_eq(rt.ack_frame(handle, 0), Ok(()))
  assert_false(session.has_pending_commit())
  assert_eq(session.confirmed_shaped_text_count(), 2)
  assert_eq(
    rt.ack_frame(handle, 0),
    Err(@app.WindowError::FrameAck(@app.FrameAckError::NoPendingCommit)),
  )

  // Frame 1: Mutate overlay text -> base has acquired=[new], retired=[old]; overlay draws new.
  // Order B: ack_frame first, then REJECT overlay -> host_confirmed_ids must NOT advance!
  overlay_text_atom.val.unwrap().set("OverlayBeta")
  let f1_b = @wire.decode_frame_commit(rt.render_frame_wire(handle, pool).unwrap()).unwrap()
  let f1_o = @wire.decode_frame_commit(
    rt.take_pending_overlay_commit_wire(handle).unwrap().unwrap(),
  ).unwrap()
  assert_eq(f1_b.scene_acquired_ids.length(), 1)
  assert_eq(f1_b.scene_retired_ids.length(), 1)
  let sb1 = pool.stage_candidate(f1_b)
  let so1 = pool.stage_candidate(f1_o)
  assert_eq(rt.ack_frame(handle, f1_b.frame_seq), Ok(()))
  // Duplicate base ack rejected while overlay still pending.
  assert_eq(
    rt.ack_frame(handle, f1_b.frame_seq),
    Err(@app.WindowError::FrameAck(@app.FrameAckError::NoPendingCommit)),
  )
  assert_true(session.has_pending_commit())
  // Reject overlay: cancel both staged candidates, baseline stays at Frame 0!
  pool.cancel_candidate(so1)
  pool.cancel_candidate(sb1)
  assert_eq(rt.reject_overlay_frame(handle, f1_o.frame_seq), Ok(()))
  assert_false(session.has_pending_commit())
  assert_eq(pool.violation_count(), 0)

  // Frame 2: Resync re-emits the exact acquired=[new] & retired=[old] and full damage on BOTH planes!
  let f2_b = @wire.decode_frame_commit(rt.render_frame_wire(handle, pool).unwrap()).unwrap()
  let f2_o = @wire.decode_frame_commit(
    rt.take_pending_overlay_commit_wire(handle).unwrap().unwrap(),
  ).unwrap()
  assert_false(f2_b.is_noop())
  assert_false(f2_o.is_noop())
  assert_eq(f2_b.scene_acquired_ids, f1_b.scene_acquired_ids)
  assert_eq(f2_b.scene_retired_ids, f1_b.scene_retired_ids)
  // Now test overlay ack succeeds, then base reject!
  let sb2 = pool.stage_candidate(f2_b)
  let so2 = pool.stage_candidate(f2_o)
  pool.commit_candidate_sync(so2, f2_o)
  assert_eq(rt.ack_overlay_frame(handle, f2_o.frame_seq), Ok(()))
  // Base fails -> cancel base, reject_frame!
  pool.cancel_candidate(sb2)
  assert_eq(rt.reject_frame(handle, f2_b.frame_seq), Ok(()))
  assert_false(session.has_pending_commit())
  assert_eq(pool.violation_count(), 0)

  // Frame 3: Resync succeeds on both planes (Order B: ack_frame then ack_overlay_frame).
  let f3_b = @wire.decode_frame_commit(rt.render_frame_wire(handle, pool).unwrap()).unwrap()
  let f3_o = @wire.decode_frame_commit(
    rt.take_pending_overlay_commit_wire(handle).unwrap().unwrap(),
  ).unwrap()
  assert_eq(f3_b.scene_acquired_ids, f1_b.scene_acquired_ids)
  assert_eq(f3_b.scene_retired_ids, f1_b.scene_retired_ids)
  let sb3 = pool.stage_candidate(f3_b)
  let so3 = pool.stage_candidate(f3_o)
  pool.commit_candidate_sync(so3, f3_o)
  pool.commit_candidate_sync(sb3, f3_b)
  assert_eq(rt.ack_frame(handle, f3_b.frame_seq), Ok(()))
  assert_eq(rt.ack_overlay_frame(handle, f3_o.frame_seq), Ok(()))
  assert_eq(pool.violation_count(), 0)
  assert_eq(pool.active_count(), 2)

  // Frame 4: Unmount overlay text completely -> base retires overlay text while overlay clears!
  show_overlay_atom.val.unwrap().set(false)
  let f4_b = @wire.decode_frame_commit(rt.render_frame_wire(handle, pool).unwrap()).unwrap()
  let f4_o = @wire.decode_frame_commit(
    rt.take_pending_overlay_commit_wire(handle).unwrap().unwrap(),
  ).unwrap()
  assert_eq(f4_b.scene_retired_ids.length(), 1)
  assert_true(f4_o.has_damage())
  assert_false(f4_o.has_ops())
  let sb4 = pool.stage_candidate(f4_b)
  let so4 = pool.stage_candidate(f4_o)
  pool.commit_candidate_sync(so4, f4_o)
  pool.commit_candidate_sync(sb4, f4_b)
  assert_eq(rt.ack_overlay_frame(handle, f4_o.frame_seq), Ok(()))
  assert_eq(rt.ack_frame(handle, f4_b.frame_seq), Ok(()))
  assert_eq(pool.active_count(), 1)
  assert_eq(pool.violation_count(), 0)

  // Teardown while another commit is pending -> pending_commit cleared cleanly, zero leaks!
  let _ = rt.render_frame_wire(handle, pool).unwrap()
  let _ = rt.take_pending_overlay_commit_wire(handle).unwrap()
  assert_true(session.has_pending_commit())
  let td_b = @wire.decode_frame_commit(rt.destroy_window_wire(handle, pool).unwrap()).unwrap()
  let td_o = @wire.decode_frame_commit(
    rt.take_pending_overlay_commit_wire(handle).unwrap().unwrap(),
  ).unwrap()
  assert_eq(td_b.frame_seq, td_o.frame_seq)
  assert_eq(td_b.scene_retired_ids.length(), 1)
  assert_eq(td_o.scene_retired_ids.length(), 0)
  pool.apply_commit(td_o)
  pool.apply_commit(td_b)
  assert_eq(pool.active_count(), 0)
  assert_eq(pool.violation_count(), 0)
  assert_true(rt.query_diagnostics(handle).unwrap().is_strictly_clean())
  assert_true(rt.is_runtime_clean())
}

///|
test "M-01.1: hit_test_overlay (dual-plane & single-plane) across PassThroughBoxNone, DismissScrim, Tooltip & non-finite coords" {
  for split in [true, false] {
    let pop_ref : Ref[@widgets.Popover?] = Ref(None)
    let menu_ref : Ref[@widgets.ContextMenu?] = Ref(None)
    let tip_ref : Ref[@widgets.Tooltip?] = Ref(None)

    let host = @app.VirtualHost::new(
      ctx => {
        let layer = @app.overlay_layer(ctx).unwrap()
        let pop = @widgets.Popover::try_new(
          layer,
          owner=ctx.scope(),
          config=@widgets.PopoverConfig::new(
            width=120.0,
            height=60.0,
            placement=@widgets.OverlayPlacement::BottomStart,
            backdrop=@widgets.BackdropPolicy::PassThroughBoxNone,
            dismiss_on_outside_click=false,
          ),
        ).unwrap()
        pop_ref.val = Some(pop)

        let menu = @widgets.ContextMenu::try_new(
          layer,
          owner=ctx.scope(),
          config=@widgets.ContextMenuConfig::new(
            width=140.0,
            item_height=28.0,
            backdrop=@widgets.BackdropPolicy::DismissScrim,
          ),
        ).unwrap()
        menu_ref.val = Some(menu)

        let tip = @widgets.Tooltip::try_new(
          layer,
          owner=ctx.scope(),
          config=@widgets.TooltipConfig::new(delay_ms=0L, width=100.0, height=24.0),
        ).unwrap()
        tip_ref.val = Some(tip)

        @app.box(ctx)
        ..style(
          @layout.flex_column().with_size(
            @layout.px(ctx.viewport_width()),
            @layout.px(ctx.viewport_height()),
          ),
        )
        ..background(@locus.Color::from_rgb8(240, 240, 245))
        ..children(body => {
          let trig = @app.box(body)
          ..style(@layout.flex_row().with_size(@layout.px(80.0), @layout.px(30.0)))
          ..background(@locus.Color::from_rgb8(60, 120, 220))
          .handle()
          ignore(tip.bind_trigger(trig.scene_node(), text="Hint"))
        })
        .mount()
      },
      width=400.0,
      height=300.0,
      split_overlay_plane=split,
    )

    // 1. No active overlay -> false everywhere (even over base box!).
    assert_false(host.hit_test_overlay(20.0, 15.0))
    assert_false(host.hit_test_overlay(200.0, 150.0))

    // 2. Non-finite coordinates -> always false.
    let nan = 0.0 / 0.0
    let pos_inf = 1.0 / 0.0
    let neg_inf = -1.0 / 0.0
    assert_false(host.hit_test_overlay(nan, 10.0))
    assert_false(host.hit_test_overlay(10.0, pos_inf))
    assert_false(host.hit_test_overlay(neg_inf, 10.0))

    // 3. Hover trigger -> Tooltip opens (PointerEvents::None) -> still pass-through (false)!
    ignore(
      host.send_event(
        @wire.HostEvent::PointerMove(pointer_id=1, x=20.0, y=15.0, modifiers=0),
      ),
    )
    assert_true(tip_ref.val.unwrap().is_open())
    assert_false(host.hit_test_overlay(20.0, 40.0))

    // 4. Open PassThroughBoxNone Popover at anchor (40, 50, 40, 20) -> panel at ~(40, 70, 120, 60).
    let pop = pop_ref.val.unwrap()
    let pop_res = pop
      .open_at_anchor(@locus.Rect::new(40.0, 50.0, 40.0, 20.0))
      .unwrap()
    let pop_rect = pop_res.rect
    ignore(host.render_frame())
    let px = pop_rect.x() + pop_rect.width() * 0.5
    let py = pop_rect.y() + pop_rect.height() * 0.5
    assert_true(host.hit_test_overlay(px, py))
    // Outside panel -> click-through (false)!
    assert_false(host.hit_test_overlay(380.0, 280.0))
    ignore(pop.close())
    ignore(host.render_frame())
    assert_false(host.hit_test_overlay(px, py))

    // 5. Open DismissScrim ContextMenu -> intercepts BOTH panel AND scrim outside panel!
    let menu = menu_ref.val.unwrap()
    let menu_res = menu
      .open_at_point(
        @locus.Vec2::new(60.0, 60.0),
        [@widgets.ContextMenuItem::action("a", "Action A")],
      )
      .unwrap()
    let menu_rect = menu_res.rect
    ignore(host.render_frame())
    assert_true(
      host.hit_test_overlay(menu_rect.x() + 20.0, menu_rect.y() + 14.0),
    )
    assert_true(host.hit_test_overlay(380.0, 280.0))
    ignore(menu.close())
    ignore(host.render_frame())
    assert_false(host.hit_test_overlay(380.0, 280.0))

    ignore(host.close())
    assert_false(host.hit_test_overlay(20.0, 20.0))
    assert_true(host.diagnostics().is_all_strictly_clean())
  }
}

///|
test "M-01.1: HostEvent::ExternalFocusChanged cleanly blurs editor, cancels uncommitted IME & stops caret blink" {
  let ed_ref : Ref[@editor.TextEditorView?] = Ref(None)
  let host = @app.VirtualHost::new(
    ctx => {
      @app.box(ctx)
      ..style(
        @layout.flex_column()
        .with_size(
          @layout.px(ctx.viewport_width()),
          @layout.px(ctx.viewport_height()),
        )
        .with_padding(@layout.edges_uniform(12.0)),
      )
      ..children(body => {
        let ed = @app.text_editor(
          body,
          initial_text="Hello",
          config=@editor.EditorConfig::new(single_line=true),
          style=@editor.EditorViewStyle::new(
            box_style=@layout.flex_column()
              .with_size(@layout.px(240.0), @layout.px(32.0)),
            text_style=@layout.TextStyle::new(font_size=14.0),
            caret_width=2.0,
            blur_policy=@editor.BlurPolicy::CommitComposition,
          ),
          focused=true,
          a11y_name="Editor",
        )
        .handle()
        ed_ref.val = Some(ed.view)
      })
      .mount()
    },
    width=360.0,
    height=120.0,
    split_overlay_plane=true,
  )

  let ed = ed_ref.val.unwrap()
  let scene = host.app_session().scene_graph()
  let st0 = host.query_interaction_state()
  assert_true(st0.has_focused_editor)
  assert_true(ed.is_focused())
  assert_eq(scene.visible(ed.scene_caret()), Some(true))

  // Start uncommitted IME marked composition ("nihao").
  ignore(
    host.send_event(
      @wire.HostEvent::ImeSetMarkedText(
        text="nihao",
        sub_sel_start=5,
        sub_sel_len=0,
        rep_start=-1,
        rep_len=0,
      ),
    ),
  )
  let st1 = host.query_interaction_state()
  assert_true(st1.has_marked_text)
  assert_eq(ed.state().display_text(), "Hellonihao")

  // ExternalFocusChanged(focused=false) must NOT steal focus.
  ignore(
    host.send_event(
      @wire.HostEvent::ExternalFocusChanged(slot_id=5, focused=false),
    ),
  )
  assert_true(host.query_interaction_state().has_focused_editor)
  assert_true(host.query_interaction_state().has_marked_text)

  // ExternalFocusChanged(focused=true) MUST blur FocusManager, CANCEL marked text (NOT commit!), and hide caret.
  ignore(
    host.send_event(
      @wire.HostEvent::ExternalFocusChanged(slot_id=5, focused=true),
    ),
  )
  let st2 = host.query_interaction_state()
  assert_eq(st2.focused_key, "")
  assert_false(st2.has_focused_editor)
  assert_false(st2.has_marked_text)
  assert_false(ed.is_focused())
  assert_eq(ed.state().display_text(), "Hello")
  assert_eq(scene.visible(ed.scene_caret()), Some(false))

  // Subsequent CaretBlinkTick must be a strict noop (caret stays hidden & stopped).
  let blink_frame = host
    .send_event(@wire.HostEvent::CaretBlinkTick)
    .unwrap()
  assert_true(blink_frame.is_noop())
  assert_eq(scene.visible(ed.scene_caret()), Some(false))

  ignore(host.close())
  assert_true(host.diagnostics().is_all_strictly_clean())
}

///|
test "M-01.1: 200-round dual-plane dynamic overlay create/destroy/text/reject endurance stress" {
  let rt = @app.DesktopRuntime::new()
  let round_atom_ref : Ref[@delta.Atom[Int32]?] = Ref(None)
  let open_atom_ref : Ref[@delta.Atom[Bool]?] = Ref(None)

  let root = (ctx : @app.ViewCtx) => {
    let round_a = ctx.atom(0)
    let open_a = ctx.atom(false)
    round_atom_ref.val = Some(round_a)
    open_atom_ref.val = Some(open_a)

    @app.box(ctx)
    ..style(
      @layout.flex_column().with_size(
        @layout.px(ctx.viewport_width()),
        @layout.px(ctx.viewport_height()),
      ),
    )
    ..background(@locus.Color::from_rgb8(248, 250, 252))
    ..children(body => {
      @app.text(body, () => "BaseRound-" + round_a.get().to_string())
      ..style(@layout.block_style().with_size(@layout.px(200.0), @layout.px(24.0)))
      .mount()

      body.mount_dynamic(() => open_a.get(), dyn_ctx => {
        let layer = @app.overlay_layer(dyn_ctx).unwrap()
        let ov_ctx = dyn_ctx.child_ctx(
          layout_parent=layer.root_layout().unwrap(),
          scene_parent=layer.root_scene(),
          scope=dyn_ctx.scope(),
        )
        @app.box(ov_ctx)
        ..style(@layout.flex_row().with_size(@layout.px(180.0), @layout.px(36.0)))
        ..background(@locus.Color::from_rgb8(255, 255, 255))
        ..children(inner => {
          @app.text(inner, () => "OverlayRound-" + round_a.get().to_string())
          ..style(
            @layout.block_style().with_size(@layout.px(160.0), @layout.px(24.0)),
          )
          .mount()
        })
        .mount()
      })
    })
    .mount()
  }

  let handle = rt
    .create_window(
      root,
      width=480.0,
      height=320.0,
      scale_factor=1.0,
      split_overlay_plane=true,
    )
    .unwrap()
  let pool = @app.ShapedTextPool::new()
  let round_a = round_atom_ref.val.unwrap()
  let open_a = open_atom_ref.val.unwrap()

  // Initial frame
  let f0_b = @wire.decode_frame_commit(rt.render_frame_wire(handle, pool).unwrap()).unwrap()
  let f0_o = @wire.decode_frame_commit(
    rt.take_pending_overlay_commit_wire(handle).unwrap().unwrap(),
  ).unwrap()
  let sb0 = pool.stage_candidate(f0_b)
  let so0 = pool.stage_candidate(f0_o)
  pool.commit_candidate_sync(so0, f0_o)
  pool.commit_candidate_sync(sb0, f0_b)
  assert_eq(rt.ack_overlay_frame(handle, f0_o.frame_seq), Ok(()))
  assert_eq(rt.ack_frame(handle, f0_b.frame_seq), Ok(()))

  for r = 1; r <= 200; r = r + 1 {
    round_a.set(r)
    open_a.set(r % 2 == 1)
    let fb = @wire.decode_frame_commit(rt.render_frame_wire(handle, pool).unwrap()).unwrap()
    let fo = @wire.decode_frame_commit(
      rt.take_pending_overlay_commit_wire(handle).unwrap().unwrap(),
    ).unwrap()
    assert_eq(fb.frame_seq, fo.frame_seq)
    assert_eq(fo.scene_acquired_ids.length(), 0)
    assert_eq(fo.scene_retired_ids.length(), 0)

    let sb = pool.stage_candidate(fb)
    let so = pool.stage_candidate(fo)
    if r % 20 == 0 {
      // Simulate overlay reject every 20th round and verify clean resync!
      pool.cancel_candidate(so)
      pool.cancel_candidate(sb)
      assert_eq(rt.reject_overlay_frame(handle, fo.frame_seq), Ok(()))
      let rb = @wire.decode_frame_commit(
        rt.render_frame_wire(handle, pool).unwrap(),
      ).unwrap()
      let ro = @wire.decode_frame_commit(
        rt.take_pending_overlay_commit_wire(handle).unwrap().unwrap(),
      ).unwrap()
      let rsb = pool.stage_candidate(rb)
      let rso = pool.stage_candidate(ro)
      pool.commit_candidate_sync(rso, ro)
      pool.commit_candidate_sync(rsb, rb)
      assert_eq(rt.ack_overlay_frame(handle, ro.frame_seq), Ok(()))
      assert_eq(rt.ack_frame(handle, rb.frame_seq), Ok(()))
    } else if r % 20 == 10 {
      // Simulate overlay ack followed by base reject every 20th+10 round!
      pool.commit_candidate_sync(so, fo)
      assert_eq(rt.ack_overlay_frame(handle, fo.frame_seq), Ok(()))
      pool.cancel_candidate(sb)
      assert_eq(rt.reject_frame(handle, fb.frame_seq), Ok(()))
      let rb = @wire.decode_frame_commit(
        rt.render_frame_wire(handle, pool).unwrap(),
      ).unwrap()
      let ro = @wire.decode_frame_commit(
        rt.take_pending_overlay_commit_wire(handle).unwrap().unwrap(),
      ).unwrap()
      let rsb = pool.stage_candidate(rb)
      let rso = pool.stage_candidate(ro)
      pool.commit_candidate_sync(rso, ro)
      pool.commit_candidate_sync(rsb, rb)
      assert_eq(rt.ack_frame(handle, rb.frame_seq), Ok(()))
      assert_eq(rt.ack_overlay_frame(handle, ro.frame_seq), Ok(()))
    } else {
      pool.commit_candidate_sync(so, fo)
      pool.commit_candidate_sync(sb, fb)
      assert_eq(rt.ack_overlay_frame(handle, fo.frame_seq), Ok(()))
      assert_eq(rt.ack_frame(handle, fb.frame_seq), Ok(()))
    }
    assert_eq(pool.violation_count(), 0)
  }

  let td_b = @wire.decode_frame_commit(rt.destroy_window_wire(handle, pool).unwrap()).unwrap()
  let td_o = @wire.decode_frame_commit(
    rt.take_pending_overlay_commit_wire(handle).unwrap().unwrap(),
  ).unwrap()
  pool.apply_commit(td_o)
  pool.apply_commit(td_b)
  assert_eq(pool.active_count(), 0)
  assert_eq(pool.violation_count(), 0)
  assert_true(rt.query_diagnostics(handle).unwrap().is_strictly_clean())
  assert_true(rt.is_runtime_clean())
}
