///|
test "compute_scrollbar_metrics computes accurate proportions, min thumb clamping, policies, and degenerate bounds" {
  // Auto policy hides scrollbar when content fits within viewport.
  let hidden = @widgets.compute_scrollbar_metrics(
    viewport_len=200.0,
    content_len=180.0,
    scroll_offset=0.0,
    track_len=200.0,
    min_thumb_len=24.0,
    policy=Auto,
  )
  assert_false(hidden.visible)
  assert_eq(hidden.max_scroll, 0.0)

  // Always policy shows full-track thumb when content fits.
  let always_fit = @widgets.compute_scrollbar_metrics(
    viewport_len=200.0,
    content_len=150.0,
    scroll_offset=0.0,
    track_len=200.0,
    policy=Always,
  )
  assert_true(always_fit.visible)
  assert_eq(always_fit.thumb_length, 200.0)
  assert_eq(always_fit.thumb_offset, 0.0)

  // Never policy hides even when content overflows.
  let never_ov = @widgets.compute_scrollbar_metrics(
    viewport_len=100.0,
    content_len=1000.0,
    scroll_offset=200.0,
    track_len=100.0,
    policy=Never,
  )
  assert_false(never_ov.visible)
  assert_eq(never_ov.max_scroll, 900.0)

  // Exact proportional thumb: viewport=200, content=800 -> ratio 0.25 -> thumb=50 on track=200.
  let mid = @widgets.compute_scrollbar_metrics(
    viewport_len=200.0,
    content_len=800.0,
    scroll_offset=300.0,
    track_len=200.0,
    min_thumb_len=24.0,
    policy=Auto,
  )
  assert_true(mid.visible)
  assert_eq(mid.max_scroll, 600.0)
  assert_eq(mid.thumb_length, 50.0)
  assert_eq(mid.max_thumb_offset, 150.0)
  assert_eq(mid.thumb_offset, 75.0)

  // At max scroll, thumb reaches track end exactly.
  let bottom = @widgets.compute_scrollbar_metrics(
    viewport_len=200.0,
    content_len=800.0,
    scroll_offset=9999.0,
    track_len=200.0,
    min_thumb_len=24.0,
    policy=Auto,
  )
  assert_eq(bottom.thumb_offset + bottom.thumb_length, 200.0)

  // Huge content clamps thumb to min_thumb_len.
  let huge = @widgets.compute_scrollbar_metrics(
    viewport_len=100.0,
    content_len=100000.0,
    scroll_offset=0.0,
    track_len=100.0,
    min_thumb_len=24.0,
    policy=Auto,
  )
  assert_eq(huge.thumb_length, 24.0)
  assert_eq(huge.max_thumb_offset, 76.0)

  // Degenerate NaN/negative inputs produce safe non-NaN metrics.
  let deg = @widgets.compute_scrollbar_metrics(
    viewport_len=0.0 / 0.0,
    content_len=-50.0,
    scroll_offset=1.0 / 0.0,
    track_len=-10.0,
  )
  assert_false(deg.visible)
  assert_eq(deg.thumb_offset, 0.0)
  assert_eq(deg.thumb_length, 0.0)
}

///|
test "ScrollView applies single W_children scroll offset, syncs stationary hover & cursor on wheel without flushing scene damage" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let cursors = @widgets.CursorRegistry::new()
  let measurer = @layout.VirtualTextMeasurer::new()
  let owner = rt.create_scope()

  let cursor_log : Array[@wire.CursorKind] = []
  let sv = @widgets.ScrollView::try_new(
    rt,
    layout,
    scene,
    router,
    owner~,
    config=@widgets.ScrollViewConfig::new(
      viewport_width=220.0,
      viewport_height=90.0,
      vertical_scrollbar=Auto,
      horizontal_scrollbar=Never,
      scrollbar_thickness=10.0,
    ),
    cursors~,
    on_cursor_change=Some(c => cursor_log.push(c)),
  ).unwrap()

  // Mount 10 rows (each 30px tall -> 300px auto-measured content height) inside content_layout/content_scene.
  let row_scenes : Array[@locus.SceneNodeId] = []
  let hover_log : Array[(String, Int32)] = []
  let row_cursors : Array[@wire.CursorKind] = [
    @wire.CursorKind::PointingHand,
    @wire.CursorKind::IBeam,
    @wire.CursorKind::ResizeEW,
    @wire.CursorKind::Arrow,
  ]
  for i = 0; i < 10; i = i + 1 {
    let idx = i
    let row_s = scene.create_node(
      visual=@locus.NodeVisual::from_box(
        @locus.BoxVisual::solid(@locus.Color::white()),
      ),
      scope=sv.scope(),
    )
    ignore(scene.append_child(sv.content_scene(), row_s))
    let row_l = layout.create_node(
      style=@layout.block_style()
        .with_size(@layout.px(220.0), @layout.px(30.0))
        .with_flex_shrink(0.0),
      user_tag=row_s.to_u64(),
      owner=sv.scope(),
    )
    ignore(layout.append_child(sv.content_layout(), row_l))
    let row_cursor = row_cursors[idx % row_cursors.length()]
    ignore(cursors.set_cursor(row_s, row_cursor, scope=sv.scope()))
    ignore(
      router.on(
        row_s,
        Enter,
        _ => hover_log.push(("enter", idx)),
        scope=sv.scope(),
      ),
    )
    ignore(
      router.on(
        row_s,
        Leave,
        _ => hover_log.push(("leave", idx)),
        scope=sv.scope(),
      ),
    )
    row_scenes.push(row_s)
  }

  ignore(sv.sync_layout(measurer))
  assert_eq(sv.content_height(), 300.0)
  assert_eq(sv.max_scroll_y(), 210.0)
  assert_true(sv.vertical_metrics().visible)

  // Initial host render clears pending damage so we can verify wheel does NOT flush damage!
  let viewport = @locus.Rect::new(0.0, 0.0, 220.0, 90.0)
  let init_frame = @locus.render_frame(scene, viewport~)
  assert_false(init_frame.is_noop())
  assert_false(scene.is_dirty())

  // Position stationary pointer at (50, 15) over row 0 (PointingHand).
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(50.0, 15.0)),
    ),
  )
  assert_eq(hover_log, [("enter", 0)])
  assert_eq(sv.current_cursor(), @wire.CursorKind::PointingHand)
  assert_eq(cursor_log, [@wire.CursorKind::PointingHand])

  // Wheel down +30px: row 0 scrolls to [-30, 0), row 1 moves under stationary pointer at [0, 30).
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::wheel(@locus.Vec2::new(50.0, 15.0), 0.0, 30.0),
    ),
  )
  assert_eq(sv.scroll_y(), 30.0)
  assert_eq(
    scene.scroll_offset(sv.viewport_scene()),
    Some(@locus.Vec2::new(0.0, 30.0)),
  )
  // Verify ZERO double subtraction: content_scene stays at y=0, row 1 local y=30, world y = 30 - 30 = 0!
  assert_eq(scene.rect(sv.content_scene()).unwrap().y(), 0.0)
  assert_eq(scene.rect(row_scenes[1]).unwrap().y(), 30.0)
  let row1_world = scene
    .local_to_world_rect(row_scenes[1], @locus.Rect::new(0.0, 0.0, 220.0, 30.0))
    .unwrap()
  assert_eq(row1_world.y(), 0.0)

  // Stationary hover Leave/Enter & cursor update already fired synchronously!
  assert_eq(hover_log, [("enter", 0), ("leave", 0), ("enter", 1)])
  assert_eq(sv.current_cursor(), @wire.CursorKind::IBeam)
  assert_eq(cursor_log, [
    @wire.CursorKind::PointingHand,
    @wire.CursorKind::IBeam,
  ])

  // CRITICAL (N-02): ScrollView must NOT have called scene.flush_frame();
  // pending scene damage must still be present for the host's single per-frame render!
  assert_true(scene.is_dirty())
  let after_wheel_frame = @locus.render_frame(scene, viewport~)
  assert_false(after_wheel_frame.is_noop())
  assert_true(after_wheel_frame.has_damage())
  assert_false(scene.is_dirty())

  // Wheel down another +30px -> enters row 2 (ResizeEW).
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::wheel(@locus.Vec2::new(50.0, 15.0), 0.0, 30.0),
    ),
  )
  assert_eq(sv.scroll_y(), 60.0)
  assert_eq(hover_log, [
    ("enter", 0),
    ("leave", 0),
    ("enter", 1),
    ("leave", 1),
    ("enter", 2),
  ])
  assert_eq(sv.current_cursor(), @wire.CursorKind::ResizeEW)
  assert_true(scene.is_dirty())

  // Wheel past bottom clamps to max_scroll_y (210.0) -> row 7 (210..240) at world y=0..30 -> index 7 % 4 = 3 (Arrow).
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::wheel(@locus.Vec2::new(50.0, 15.0), 0.0, 900.0),
    ),
  )
  assert_eq(sv.scroll_y(), 210.0)
  assert_eq(sv.current_cursor(), @wire.CursorKind::Arrow)

  // Shrinking content height re-clamps scroll_y and re-syncs hover!
  sv.set_content_size(220.0, 120.0)
  assert_eq(sv.max_scroll_y(), 30.0)
  assert_eq(sv.scroll_y(), 30.0)
  assert_eq(sv.current_cursor(), @wire.CursorKind::IBeam)

  // Clean teardown.
  ignore(router.pointer_leave_viewport(scene, 0))
  assert_true(router.remove_pointer(0))
  owner.dispose()
  assert_true(sv.is_disposed())
  assert_true(cursors.is_clean())
  router.dispose()
  scene.dispose()
  measurer.assert_clean()
  assert_true(rt.diagnostics().is_clean())
  assert_true(layout.diagnostics().is_clean())
  assert_true(scene.diagnostics().is_strictly_clean())
  assert_true(router.diagnostics().is_strictly_clean())
}

///|
test "ScrollView smooth wheel stepping interpolates monotonically, triggers hover sync, converges cleanly, and yields to direct scroll" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let cursors = @widgets.CursorRegistry::new()
  let measurer = @layout.VirtualTextMeasurer::new()
  let owner = rt.create_scope()

  let sv = @widgets.ScrollView::try_new(
    rt,
    layout,
    scene,
    router,
    owner~,
    config=@widgets.ScrollViewConfig::new(
      viewport_width=200.0,
      viewport_height=60.0,
      content_width=Some(200.0),
      content_height=Some(300.0),
      smooth_scroll=true,
      smooth_factor=0.4,
      smooth_snap_epsilon=0.5,
      vertical_scrollbar=Auto,
      horizontal_scrollbar=Never,
    ),
    cursors~,
  ).unwrap()

  let hover_log : Array[(String, Int32)] = []
  for i = 0; i < 10; i = i + 1 {
    let idx = i
    let row_s = scene.create_node(
      visual=@locus.NodeVisual::from_box(
        @locus.BoxVisual::solid(@locus.Color::white()),
      ),
      scope=sv.scope(),
    )
    ignore(scene.append_child(sv.content_scene(), row_s))
    let row_l = layout.create_node(
      style=@layout.block_style()
        .with_size(@layout.px(200.0), @layout.px(30.0))
        .with_flex_shrink(0.0),
      user_tag=row_s.to_u64(),
      owner=sv.scope(),
    )
    ignore(layout.append_child(sv.content_layout(), row_l))
    let cur = if idx % 2 == 0 {
      @wire.CursorKind::PointingHand
    } else {
      @wire.CursorKind::IBeam
    }
    ignore(cursors.set_cursor(row_s, cur, scope=sv.scope()))
    ignore(
      router.on(
        row_s,
        Enter,
        _ => hover_log.push(("enter", idx)),
        scope=sv.scope(),
      ),
    )
    ignore(
      router.on(
        row_s,
        Leave,
        _ => hover_log.push(("leave", idx)),
        scope=sv.scope(),
      ),
    )
  }

  ignore(sv.sync_layout(measurer))
  ignore(
    @locus.render_frame(scene, viewport=@locus.Rect::new(0.0, 0.0, 200.0, 60.0)),
  )

  // Stationary pointer over row 0 at (40, 15).
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(40.0, 15.0)),
    ),
  )
  assert_eq(hover_log, [("enter", 0)])
  assert_eq(sv.current_cursor(), @wire.CursorKind::PointingHand)

  // Wheel down +90px in smooth mode: accumulates target without jumping immediately.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::wheel(@locus.Vec2::new(40.0, 15.0), 0.0, 90.0),
    ),
  )
  assert_eq(sv.scroll_y(), 0.0)
  assert_eq(sv.target_scroll_y(), 90.0)
  assert_true(sv.has_pending_smooth_scroll())

  // Step until convergence: verify strictly monotonic progression and finite convergence.
  let mut steps : Int32 = 0
  let mut prev = 0.0
  while sv.has_pending_smooth_scroll() && steps < 40 {
    assert_true(sv.step_smooth_scroll())
    assert_true(sv.scroll_y() > prev)
    prev = sv.scroll_y()
    steps = steps + 1
  }
  assert_false(sv.has_pending_smooth_scroll())
  assert_eq(sv.scroll_y(), 90.0)
  assert_true(steps > 1 && steps < 25)
  // Stationary pointer moved through row 0 -> 1 -> 2 -> 3 (at y=90..120, world 0..30).
  assert_eq(hover_log[hover_log.length() - 1], ("enter", 3))
  assert_eq(sv.current_cursor(), @wire.CursorKind::IBeam)
  assert_true(scene.is_dirty())

  // Queue another smooth scroll, then cancel it via explicit set_scroll_offset.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::wheel(@locus.Vec2::new(40.0, 15.0), 0.0, 120.0),
    ),
  )
  assert_true(sv.has_pending_smooth_scroll())
  let (_, sy) = sv.set_scroll_offset(0.0, 30.0)
  assert_eq(sy, 30.0)
  assert_false(sv.has_pending_smooth_scroll())
  assert_false(sv.step_smooth_scroll())

  ignore(router.pointer_leave_viewport(scene, 0))
  assert_true(router.remove_pointer(0))
  owner.dispose()
  assert_true(cursors.is_clean())
  router.dispose()
  scene.dispose()
  measurer.assert_clean()
  assert_true(rt.diagnostics().is_clean())
  assert_true(layout.diagnostics().is_clean())
  assert_true(scene.diagnostics().is_strictly_clean())
  assert_true(router.diagnostics().is_strictly_clean())
}

///|
test "ScrollView scrollbar thumb capture drag (negative coords, cancel, mid-drag dispose) and track paging" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let cursors = @widgets.CursorRegistry::new()
  let measurer = @layout.VirtualTextMeasurer::new()
  let owner = rt.create_scope()

  // Viewport 200x200, content 600x800, scrollbar_thickness 10 -> both tracks visible (length 190 each).
  let sv = @widgets.ScrollView::try_new(
    rt,
    layout,
    scene,
    router,
    owner~,
    config=@widgets.ScrollViewConfig::new(
      viewport_width=200.0,
      viewport_height=200.0,
      content_width=Some(600.0),
      content_height=Some(800.0),
      vertical_scrollbar=Auto,
      horizontal_scrollbar=Auto,
      scrollbar_thickness=10.0,
      min_thumb_length=24.0,
    ),
    cursors~,
    cursor_pointer_id=1,
  ).unwrap()

  // Add rows so stationary pointer 1 can observe hover transitions during thumb drag by pointer 0!
  let p1_events : Array[(String, Int32)] = []
  for i = 0; i < 8; i = i + 1 {
    let idx = i
    let row_s = scene.create_node(
      visual=@locus.NodeVisual::from_box(
        @locus.BoxVisual::solid(@locus.Color::white()),
      ),
      scope=sv.scope(),
    )
    ignore(scene.append_child(sv.content_scene(), row_s))
    let row_l = layout.create_node(
      style=@layout.block_style()
        .with_size(@layout.px(600.0), @layout.px(100.0))
        .with_flex_shrink(0.0),
      user_tag=row_s.to_u64(),
      owner=sv.scope(),
    )
    ignore(layout.append_child(sv.content_layout(), row_l))
    let cur = if idx % 2 == 0 {
      @wire.CursorKind::PointingHand
    } else {
      @wire.CursorKind::IBeam
    }
    ignore(cursors.set_cursor(row_s, cur, scope=sv.scope()))
    ignore(
      router.on(
        row_s,
        Enter,
        ctx => {
          if ctx.event().pointer_id() == 1 {
            p1_events.push(("enter", idx))
          }
        },
        scope=sv.scope(),
      ),
    )
    ignore(
      router.on(
        row_s,
        Leave,
        ctx => {
          if ctx.event().pointer_id() == 1 {
            p1_events.push(("leave", idx))
          }
        },
        scope=sv.scope(),
      ),
    )
  }

  ignore(sv.sync_layout(measurer))
  let vm = sv.vertical_metrics()
  let hm = sv.horizontal_metrics()
  assert_true(vm.visible)
  assert_true(hm.visible)
  assert_eq(vm.track_length, 190.0)
  assert_eq(hm.track_length, 190.0)
  // Vertical ratio = 200/800 = 0.25 -> thumb_length = 47.5, max_thumb_offset = 142.5, max_scroll = 600.
  assert_eq(vm.thumb_length, 47.5)
  assert_eq(vm.max_thumb_offset, 142.5)

  // Park stationary pointer 1 over row 0 at (40, 20).
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(40.0, 20.0), pointer_id=1),
    ),
  )
  assert_eq(p1_events, [("enter", 0)])
  assert_eq(sv.current_cursor(), @wire.CursorKind::PointingHand)

  // Track click below vertical thumb (at x=195, y=150) pages down by viewport_height (200.0).
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(@locus.Vec2::new(195.0, 150.0), pointer_id=0),
    ),
  )
  assert_eq(sv.scroll_y(), 200.0)
  assert_eq(sv.stats().track_pages, 1)
  assert_eq(p1_events, [("enter", 0), ("leave", 0), ("enter", 2)])
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::up(@locus.Vec2::new(195.0, 150.0), pointer_id=0),
    ),
  )

  // Track click above vertical thumb (at x=195, y=5) pages back up to 0.0.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(@locus.Vec2::new(195.0, 5.0), pointer_id=0),
    ),
  )
  assert_eq(sv.scroll_y(), 0.0)
  assert_eq(sv.stats().track_pages, 2)
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::up(@locus.Vec2::new(195.0, 5.0), pointer_id=0),
    ),
  )

  // Horizontal track click right of thumb (x=150, y=195) pages right by 200.0.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(@locus.Vec2::new(150.0, 195.0), pointer_id=0),
    ),
  )
  assert_eq(sv.scroll_x(), 200.0)
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::up(@locus.Vec2::new(150.0, 195.0), pointer_id=0),
    ),
  )

  // Grab vertical thumb (y in [0, 47.5], x in [190, 200]) with pointer 0: must capture and NOT trigger track page!
  let pages_before = sv.stats().track_pages
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(@locus.Vec2::new(195.0, 20.0), pointer_id=0),
    ),
  )
  assert_true(sv.is_dragging_thumb())
  assert_eq(sv.active_drag_axis(), Some(@widgets.ScrollAxis::Vertical))
  assert_eq(sv.stats().track_pages, pages_before)
  assert_eq(router.diagnostics().active_captures, 1)
  assert_eq(router.captured_node(0), Some(sv.v_thumb_scene()))

  // Drag vertical thumb outside track to (x=-250, y=20 + 71.25 = 91.25) -> half max_thumb_offset -> scroll_y = 300.0!
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(
        @locus.Vec2::new(-250.0, 91.25),
        pointer_id=0,
      ),
    ),
  )
  assert_eq(sv.scroll_y(), 300.0)
  // Stationary pointer 1 at y=20 now sits over row 3 (300..400) -> IBeam!
  assert_eq(p1_events[p1_events.length() - 1], ("enter", 3))
  assert_eq(sv.current_cursor(), @wire.CursorKind::IBeam)

  // Drag into deep negative coords (-250, -300) -> clamps to 0.0.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(
        @locus.Vec2::new(-250.0, -300.0),
        pointer_id=0,
      ),
    ),
  )
  assert_eq(sv.scroll_y(), 0.0)

  // Drag far beyond bottom (900, 900) -> clamps to max_scroll_y (600.0).
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(900.0, 900.0), pointer_id=0),
    ),
  )
  assert_eq(sv.scroll_y(), 600.0)

  // Cancel releases capture cleanly.
  ignore(router.dispatch(scene, @locus.PointerInput::cancel(pointer_id=0)))
  assert_false(sv.is_dragging_thumb())
  assert_eq(router.diagnostics().active_captures, 0)

  // Start dragging horizontal thumb, then DISPOSE ScrollView mid-drag -> active_captures must immediately hit 0!
  let hm_cur = sv.horizontal_metrics()
  let hx = hm_cur.thumb_offset + 5.0
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(@locus.Vec2::new(hx, 195.0), pointer_id=0),
    ),
  )
  assert_true(sv.is_dragging_thumb())
  assert_eq(sv.active_drag_axis(), Some(@widgets.ScrollAxis::Horizontal))
  assert_eq(router.diagnostics().active_captures, 1)

  sv.dispose()
  assert_true(sv.is_disposed())
  assert_false(sv.is_dragging_thumb())
  assert_eq(router.diagnostics().active_captures, 0)
  assert_eq(router.captured_node(0), None)
  assert_true(cursors.is_clean())

  // Reject disposed parent scope.
  owner.dispose()
  let rej = @widgets.ScrollView::try_new(
    rt,
    layout,
    scene,
    router,
    owner~,
    config=@widgets.ScrollViewConfig::new(
      viewport_width=100.0,
      viewport_height=100.0,
    ),
  )
  assert_true(rej is Err(ParentScopeDisposed))

  ignore(router.pointer_leave_viewport(scene, 0))
  ignore(router.pointer_leave_viewport(scene, 1))
  assert_true(router.remove_pointer(0))
  assert_true(router.remove_pointer(1))
  router.dispose()
  scene.dispose()
  measurer.assert_clean()
  assert_true(rt.diagnostics().is_clean())
  assert_true(layout.diagnostics().is_clean())
  assert_true(scene.diagnostics().is_strictly_clean())
  assert_true(router.diagnostics().is_strictly_clean())
}

///|
test "ScrollView + VirtualList integration: single W_children offset, stationary hover sync across virtualized rows, bounded mounts, and strict cleanup" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let cursors = @widgets.CursorRegistry::new()
  let measurer = @layout.VirtualTextMeasurer::new()
  let owner = rt.create_scope()

  // Build 1,000 rows (each 30px tall -> 30,000px total height).
  let initial : Array[Int32] = []
  for i = 0; i < 1000; i = i + 1 {
    initial.push(i)
  }
  let items = owner.with_scope(() => @delta.rx_list(rt, initial))

  let vl_ref : Ref[@virtual.VirtualList[Int32, Int32]?] = { val: None, }
  let sv_root_ref : Ref[@layout.LayoutNodeId?] = { val: None, }
  let hover_events : Array[(String, Int32)] = []
  let cursor_changes : Array[@wire.CursorKind] = []

  // ScrollView wraps VirtualList with delegate_scroll_offset=true so ScrollView
  // forwards scroll offset to VirtualList without double-subtracting W_children!
  let sv = @widgets.ScrollView::try_new(
    rt,
    layout,
    scene,
    router,
    owner~,
    config=@widgets.ScrollViewConfig::new(
      viewport_width=240.0,
      viewport_height=90.0, // 3 visible rows * 30px
      content_width=Some(240.0),
      content_height=Some(30000.0),
      vertical_scrollbar=Auto,
      horizontal_scrollbar=Never,
      scrollbar_thickness=10.0,
      delegate_scroll_offset=true,
    ),
    cursors~,
    on_scroll=Some((sx, sy) => {
      match (vl_ref.val, sv_root_ref.val) {
        (Some(vl), Some(root_l)) => {
          ignore(vl.set_scroll_offset(sx, sy))
          ignore(vl.sync_layout_from_root(root_l, 240.0, 90.0, measurer))
        }
        _ => ()
      }
    }),
    on_cursor_change=Some(c => cursor_changes.push(c)),
  ).unwrap()

  let vl = @virtual.VirtualList::try_new(
    rt,
    layout,
    scene,
    items,
    owner=sv.scope(),
    config=@virtual.VirtualListConfig::new(
      viewport_width=240.0,
      viewport_height=90.0,
      default_row_height=30.0,
      overscan=1,
    ),
    key_of=k => k,
    parent_layout=sv.content_layout(),
    parent_scene=sv.content_scene(),
    render_row=ctx => {
      let key = ctx.key
      let box_s = ctx.scene.create_node(
        visual=@locus.NodeVisual::from_box(
          @locus.BoxVisual::solid(@locus.Color::white()),
        ),
        scope=ctx.scope,
      )
      ignore(ctx.scene.append_child(ctx.row_scene, box_s))
      let box_l = ctx.layout.create_node(
        style=@layout.block_style()
          .with_size(@layout.px(240.0), @layout.px(30.0))
          .with_flex_shrink(0.0),
        user_tag=box_s.to_u64(),
        owner=ctx.scope,
      )
      ignore(ctx.layout.append_child(ctx.row_layout, box_l))
      let row_cur = if key % 2 == 0 {
        @wire.CursorKind::PointingHand
      } else {
        @wire.CursorKind::IBeam
      }
      ignore(cursors.set_cursor(box_s, row_cur, scope=ctx.scope))
      ignore(
        router.on(
          box_s,
          Enter,
          _ => hover_events.push(("enter", key)),
          scope=ctx.scope,
        ),
      )
      ignore(
        router.on(
          box_s,
          Leave,
          _ => hover_events.push(("leave", key)),
          scope=ctx.scope,
        ),
      )
    },
  ).unwrap()
  sv_root_ref.val = Some(sv.root_layout())
  vl_ref.val = Some(vl)

  ignore(vl.sync_layout_from_root(sv.root_layout(), 240.0, 90.0, measurer))
  assert_eq(vl.mounted_count(), 4) // 3 visible + 1 bottom overscan

  let viewport = @locus.Rect::new(0.0, 0.0, 240.0, 90.0)
  ignore(@locus.render_frame(scene, viewport~))
  assert_false(scene.is_dirty())

  // Stationary cursor hovers over row 0 (PointingHand) at (50, 15).
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(50.0, 15.0)),
    ),
  )
  assert_eq(hover_events, [("enter", 0)])
  assert_eq(sv.current_cursor(), @wire.CursorKind::PointingHand)

  // Step 1: Wheel down +30px (row 0 stays mounted in top overscan, row 1 moves under stationary pointer).
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::wheel(@locus.Vec2::new(50.0, 15.0), 0.0, 30.0),
    ),
  )
  assert_eq(sv.scroll_y(), 30.0)
  assert_eq(vl.scroll_y(), 30.0)
  assert_eq(hover_events, [("enter", 0), ("leave", 0), ("enter", 1)])
  assert_eq(sv.current_cursor(), @wire.CursorKind::IBeam)
  assert_eq(cursor_changes, [
    @wire.CursorKind::PointingHand,
    @wire.CursorKind::IBeam,
  ])

  // Step 2: Pin row 1 and wheel down +300px to y=330 (row 1 stays mounted offscreen, row 11 mounts fresh).
  assert_true(vl.pin_key(1))
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::wheel(@locus.Vec2::new(50.0, 15.0), 0.0, 300.0),
    ),
  )
  assert_eq(sv.scroll_y(), 330.0)
  assert_eq(vl.scroll_y(), 330.0)
  // Verify ZERO double subtraction: sv.viewport_scene stays at (0,0), vl.viewport_scene has (0,330)!
  assert_eq(
    scene.scroll_offset(sv.viewport_scene()),
    Some(@locus.Vec2::new(0.0, 0.0)),
  )
  assert_eq(
    scene.scroll_offset(vl.viewport_scene()),
    Some(@locus.Vec2::new(0.0, 330.0)),
  )
  let row11_info = vl.mounted_row_info(11).unwrap()
  assert_eq(row11_info.top, 330.0)
  let row11_world = scene
    .local_to_world_rect(
      row11_info.row_scene,
      @locus.Rect::new(0.0, 0.0, 240.0, 30.0),
    )
    .unwrap()
  assert_eq(row11_world.y(), 0.0)

  // Stationary hover synchronously left pinned row 1 and entered newly materialized row 11!
  assert_eq(hover_events, [
    ("enter", 0),
    ("leave", 0),
    ("enter", 1),
    ("leave", 1),
    ("enter", 11),
  ])
  assert_eq(sv.current_cursor(), @wire.CursorKind::IBeam)
  // Virtualization bound strictly preserved: 3 visible + 2 overscan + 1 pinned = 6!
  assert_eq(vl.mounted_count(), 6)
  assert_true(vl.unpin_key(1))
  assert_eq(vl.mounted_count(), 5)

  // Step 3: Jump another +270px to y=600 (row 11 unmounts cleanly, even row 20 mounts with PointingHand).
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::wheel(@locus.Vec2::new(50.0, 15.0), 0.0, 270.0),
    ),
  )
  assert_eq(sv.scroll_y(), 600.0)
  assert_eq(hover_events[hover_events.length() - 1], ("enter", 20))
  assert_eq(sv.current_cursor(), @wire.CursorKind::PointingHand)
  assert_true(sv.stats().last_sync_hover_events >= 2)
  assert_eq(vl.mounted_count(), 5)
  // Pending scene damage preserved for host render_frame!
  assert_true(scene.is_dirty())
  let frame_after = @locus.render_frame(scene, viewport~)
  assert_false(frame_after.is_noop())
  assert_true(frame_after.has_damage())

  // Drag vertical scrollbar thumb all the way to the bottom -> jumps to row 997..999 while keeping mounts bounded!
  let vm = sv.vertical_metrics()
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(
        @locus.Vec2::new(235.0, vm.thumb_offset + 5.0),
        pointer_id=2,
      ),
    ),
  )
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(
        @locus.Vec2::new(-100.0, 500.0),
        pointer_id=2,
      ),
    ),
  )
  assert_eq(sv.scroll_y(), 29910.0)
  assert_eq(vl.scroll_y(), 29910.0)
  assert_true(vl.mounted_count() <= 5)
  // Stationary pointer 0 at (50, 15) now sits over row 997 (odd -> IBeam; 997*30 = 29910).
  assert_eq(hover_events[hover_events.length() - 1], ("enter", 997))
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::up(@locus.Vec2::new(-100.0, 500.0), pointer_id=2),
    ),
  )
  assert_eq(router.diagnostics().active_captures, 0)

  // Clean teardown across VirtualList, ScrollView, CursorRegistry, PointerRouter, SceneGraph, LayoutEngine, Runtime.
  ignore(router.pointer_leave_viewport(scene, 0))
  ignore(router.pointer_leave_viewport(scene, 2))
  assert_true(router.remove_pointer(0))
  assert_true(router.remove_pointer(2))
  owner.dispose()
  assert_true(sv.is_disposed())
  assert_true(vl.is_disposed())
  assert_true(cursors.is_clean())
  router.dispose()
  scene.dispose()
  measurer.assert_clean()
  assert_true(rt.diagnostics().is_clean())
  assert_true(layout.diagnostics().is_clean())
  assert_true(scene.diagnostics().is_strictly_clean())
  assert_true(router.diagnostics().is_strictly_clean())
}

///|
test "ScrollView hosted inside SplitPane resizes reactively, handles translated thumb drag, rejects DISPOSING parent, and cleans up on outer dispose" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let cursors = @widgets.CursorRegistry::new()
  let measurer = @layout.VirtualTextMeasurer::new()
  let owner = rt.create_scope()

  let split = @widgets.SplitPane::try_new(
    rt,
    layout,
    scene,
    router,
    owner~,
    config=@widgets.SplitPaneConfig::new(
      direction=Horizontal,
      width=500.0,
      height=200.0,
      initial_size=200.0,
      divider_size=6.0,
    ),
    cursors~,
  ).unwrap()

  // ScrollView sits in split.pane_b (world x = 206, width = 294, height = 200).
  let sv = @widgets.ScrollView::try_new(
    rt,
    layout,
    scene,
    router,
    owner=split.scope(),
    config=@widgets.ScrollViewConfig::new(
      viewport_width=split.pane_b_width(),
      viewport_height=split.pane_b_height(),
      content_width=Some(350.0),
      content_height=Some(600.0),
      vertical_scrollbar=Auto,
      horizontal_scrollbar=Auto,
      scrollbar_thickness=10.0,
    ),
    parent_layout=split.pane_b_layout(),
    parent_scene=split.pane_b_scene(),
    cursors~,
  ).unwrap()
  sv.bind_viewport_size(() => (split.pane_b_width(), split.pane_b_height()))

  ignore(split.sync_layout(measurer))
  assert_eq(sv.viewport_width(), 294.0)
  assert_eq(sv.max_scroll_x(), 56.0)
  assert_true(sv.horizontal_metrics().visible)

  // Scroll to max_scroll_x (56.0), then shrink left pane so right pane widens to 394 (> 350):
  // horizontal scrollbar must hide and scroll_x must re-clamp to 0.0!
  let (sx, _) = sv.set_scroll_offset(56.0, 120.0)
  assert_eq(sx, 56.0)
  ignore(split.set_first_size(100.0))
  ignore(split.sync_layout(measurer))
  assert_eq(sv.viewport_width(), 394.0)
  assert_eq(sv.max_scroll_x(), 0.0)
  assert_eq(sv.scroll_x(), 0.0)
  assert_false(sv.horizontal_metrics().visible)

  // Drag vertical thumb at translated world x = 100 + 6 + 394 - 5 = 495.0!
  let vm = sv.vertical_metrics()
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(
        @locus.Vec2::new(495.0, vm.thumb_offset + 5.0),
        pointer_id=0,
      ),
    ),
  )
  assert_true(sv.is_dragging_thumb())
  assert_eq(router.diagnostics().active_captures, 1)
  // Drag outside into negative coordinates -> clamps scroll_y to 0.0.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(
        @locus.Vec2::new(-250.0, -100.0),
        pointer_id=0,
      ),
    ),
  )
  assert_eq(sv.scroll_y(), 0.0)

  // Dispose OUTER SplitPane mid-drag of INNER ScrollView thumb -> capture must zero immediately!
  split.dispose()
  assert_true(sv.is_disposed())
  assert_eq(router.diagnostics().active_captures, 0)
  assert_true(cursors.is_clean())

  // Reject ScrollView::try_new when parent scope is currently DISPOSING.
  let parent = rt.create_scope()
  let target_owner = parent.with_scope(() => rt.create_scope())
  let sibling = parent.with_scope(() => rt.create_scope())
  let mut saw_disposing_err = false
  sibling.on_cleanup(() => {
    let res = @widgets.ScrollView::try_new(
      rt,
      layout,
      scene,
      router,
      owner=target_owner,
      config=@widgets.ScrollViewConfig::new(
        viewport_width=100.0,
        viewport_height=100.0,
      ),
      cursors~,
    )
    if res is Err(ParentScopeDisposed) {
      saw_disposing_err = true
    }
  })
  parent.dispose()
  assert_true(saw_disposing_err)

  ignore(router.pointer_leave_viewport(scene, 0))
  assert_true(router.remove_pointer(0))
  owner.dispose()
  router.dispose()
  scene.dispose()
  measurer.assert_clean()
  assert_true(rt.diagnostics().is_clean())
  assert_true(layout.diagnostics().is_clean())
  assert_true(scene.diagnostics().is_strictly_clean())
  assert_true(router.diagnostics().is_strictly_clean())
}

///|
test "DEF-04 regression: ScrollView guards vertical and horizontal thumb capture ownership against external release, takeover dispose, and scrollbar hiding" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let cursors = @widgets.CursorRegistry::new()
  let measurer = @layout.VirtualTextMeasurer::new()
  let owner = rt.create_scope()

  // sv1: verify external capture release prevents ghost scroll on both V and H thumbs,
  // and takeover + dispose never releases another node's capture.
  let sv1 = @widgets.ScrollView::try_new(
    rt,
    layout,
    scene,
    router,
    owner~,
    config=@widgets.ScrollViewConfig::new(
      viewport_width=200.0,
      viewport_height=200.0,
      content_width=Some(600.0),
      content_height=Some(800.0),
      vertical_scrollbar=Auto,
      horizontal_scrollbar=Auto,
      scrollbar_thickness=10.0,
    ),
    cursors~,
  ).unwrap()
  ignore(sv1.sync_layout(measurer))

  // ADV-1C (Vertical): grab v_thumb, externally release capture, hover Move over v_thumb -> no ghost scroll!
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(@locus.Vec2::new(195.0, 20.0), pointer_id=0),
    ),
  )
  assert_true(sv1.is_dragging_thumb())
  assert_true(router.release_pointer_capture(0))
  assert_false(sv1.is_dragging_thumb())
  assert_eq(sv1.active_drag_axis(), None)
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(195.0, 35.0), pointer_id=0),
    ),
  )
  assert_eq(sv1.scroll_y(), 0.0)

  // ADV-1C (Horizontal): grab h_thumb, externally release capture, hover Move over h_thumb -> no ghost scroll!
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(@locus.Vec2::new(20.0, 195.0), pointer_id=0),
    ),
  )
  assert_true(sv1.is_dragging_thumb())
  assert_eq(sv1.active_drag_axis(), Some(@widgets.ScrollAxis::Horizontal))
  assert_true(router.release_pointer_capture(0))
  assert_false(sv1.is_dragging_thumb())
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(35.0, 195.0), pointer_id=0),
    ),
  )
  assert_eq(sv1.scroll_x(), 0.0)

  // Takeover + dispose: sv1 captures pointer 0, then other_node takes capture; sv1.dispose() must not clear other_node!
  let other_node = scene.create_node(
    visual=@locus.NodeVisual::from_box(
      @locus.BoxVisual::solid(@locus.Color::white()),
    ),
    rect=@locus.Rect::new(300.0, 0.0, 50.0, 50.0),
    scope=owner,
  )
  ignore(scene.append_child(scene.root(), other_node))
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(@locus.Vec2::new(195.0, 20.0), pointer_id=0),
    ),
  )
  assert_true(sv1.is_dragging_thumb())
  assert_true(router.set_pointer_capture(0, other_node))
  assert_false(sv1.is_dragging_thumb())
  sv1.dispose()
  assert_eq(router.captured_node(0), Some(other_node))
  assert_eq(router.diagnostics().active_captures, 1)
  assert_true(router.release_pointer_capture(0))

  // ADV-1D (Vertical & Horizontal hide mid-drag): hiding a scrollbar while its thumb is captured
  // must immediately release capture and clear dragging state.
  let sv2 = @widgets.ScrollView::try_new(
    rt,
    layout,
    scene,
    router,
    owner~,
    config=@widgets.ScrollViewConfig::new(
      viewport_width=200.0,
      viewport_height=200.0,
      content_width=Some(600.0),
      content_height=Some(800.0),
      vertical_scrollbar=Auto,
      horizontal_scrollbar=Auto,
      scrollbar_thickness=10.0,
    ),
    cursors~,
  ).unwrap()
  ignore(sv2.sync_layout(measurer))

  // Drag vertical thumb, then shrink content_height so vertical scrollbar hides.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(@locus.Vec2::new(195.0, 20.0), pointer_id=0),
    ),
  )
  assert_true(sv2.is_dragging_thumb())
  assert_eq(router.diagnostics().active_captures, 1)
  sv2.set_content_size(600.0, 100.0)
  assert_false(sv2.vertical_metrics().visible)
  assert_false(sv2.is_dragging_thumb())
  assert_eq(sv2.active_drag_axis(), None)
  assert_eq(router.captured_node(0), None)
  assert_eq(router.diagnostics().active_captures, 0)

  // Drag horizontal thumb, then widen viewport so horizontal scrollbar hides.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(@locus.Vec2::new(20.0, 195.0), pointer_id=0),
    ),
  )
  assert_true(sv2.is_dragging_thumb())
  assert_eq(sv2.active_drag_axis(), Some(@widgets.ScrollAxis::Horizontal))
  assert_eq(router.diagnostics().active_captures, 1)
  sv2.set_viewport_size(700.0, 200.0)
  assert_false(sv2.horizontal_metrics().visible)
  assert_false(sv2.is_dragging_thumb())
  assert_eq(sv2.active_drag_axis(), None)
  assert_eq(router.captured_node(0), None)
  assert_eq(router.diagnostics().active_captures, 0)

  ignore(router.pointer_leave_viewport(scene, 0))
  assert_true(router.remove_pointer(0))
  owner.dispose()
  assert_true(cursors.is_clean())
  router.dispose()
  scene.dispose()
  measurer.assert_clean()
  assert_true(rt.diagnostics().is_clean())
  assert_true(layout.diagnostics().is_clean())
  assert_true(scene.diagnostics().is_strictly_clean())
  assert_true(router.diagnostics().is_strictly_clean())
}

///|
test "DEF-05 regression: ScrollView synchronizes hover cursor on Leave (including custom root cursor), viewport leave, and thumb drag release/cancel/hide" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let cursors = @widgets.CursorRegistry::new()
  let measurer = @layout.VirtualTextMeasurer::new()
  let owner = rt.create_scope()

  let cursor_log : Array[@wire.CursorKind] = []
  let sv = @widgets.ScrollView::try_new(
    rt,
    layout,
    scene,
    router,
    owner~,
    config=@widgets.ScrollViewConfig::new(
      viewport_width=200.0,
      viewport_height=90.0,
      content_width=Some(200.0),
      content_height=Some(300.0),
      vertical_scrollbar=Auto,
      horizontal_scrollbar=Never,
      scrollbar_thickness=10.0,
    ),
    cursors~,
    on_cursor_change=Some(c => cursor_log.push(c)),
  ).unwrap()

  // Register custom cursor on ScrollView's root_scene AND on v_thumb_scene AND on an external sibling!
  ignore(
    cursors.set_cursor(
      sv.root_scene(),
      @wire.CursorKind::PointingHand,
      scope=sv.scope(),
    ),
  )
  ignore(
    cursors.set_cursor(
      sv.v_thumb_scene(),
      @wire.CursorKind::ResizeNS,
      scope=sv.scope(),
    ),
  )
  let external_sibling = scene.create_node(
    visual=@locus.NodeVisual::from_box(
      @locus.BoxVisual::solid(@locus.Color::white()),
    ),
    rect=@locus.Rect::new(260.0, 0.0, 80.0, 90.0),
    scope=owner,
  )
  ignore(scene.append_child(scene.root(), external_sibling))
  ignore(
    cursors.set_cursor(
      external_sibling,
      @wire.CursorKind::ResizeEW,
      scope=owner,
    ),
  )

  for i = 0; i < 10; i = i + 1 {
    let row_s = scene.create_node(
      visual=@locus.NodeVisual::from_box(
        @locus.BoxVisual::solid(@locus.Color::white()),
      ),
      scope=sv.scope(),
    )
    ignore(scene.append_child(sv.content_scene(), row_s))
    let row_l = layout.create_node(
      style=@layout.block_style()
        .with_size(@layout.px(200.0), @layout.px(30.0))
        .with_flex_shrink(0.0),
      user_tag=row_s.to_u64(),
      owner=sv.scope(),
    )
    ignore(layout.append_child(sv.content_layout(), row_l))
    let cur = if i == 0 {
      @wire.CursorKind::IBeam
    } else {
      @wire.CursorKind::PointingHand
    }
    ignore(cursors.set_cursor(row_s, cur, scope=sv.scope()))
  }

  ignore(sv.sync_layout(measurer))
  let viewport = @locus.Rect::new(0.0, 0.0, 400.0, 120.0)
  ignore(@locus.render_frame(scene, viewport~))
  assert_false(scene.is_dirty())

  // ADV-5: Hover IBeam row 0, then move pointer to empty space outside ScrollView (220, 20).
  // Even though root_scene itself has PointingHand registered, leaving root_scene must reset to Arrow!
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(50.0, 15.0)),
    ),
  )
  assert_eq(sv.current_cursor(), @wire.CursorKind::IBeam)
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(220.0, 20.0)),
    ),
  )
  assert_eq(sv.current_cursor(), @wire.CursorKind::Arrow)
  assert_eq(cursor_log[cursor_log.length() - 1], @wire.CursorKind::Arrow)

  // Move from IBeam row directly onto external sibling (ResizeEW) -> cursor updates to ResizeEW.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(50.0, 15.0)),
    ),
  )
  assert_eq(sv.current_cursor(), @wire.CursorKind::IBeam)
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(280.0, 20.0)),
    ),
  )
  assert_eq(sv.current_cursor(), @wire.CursorKind::ResizeEW)

  // Move back to IBeam row, then pointer_leave_viewport -> resets to Arrow!
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(50.0, 15.0)),
    ),
  )
  assert_eq(sv.current_cursor(), @wire.CursorKind::IBeam)
  ignore(router.pointer_leave_viewport(scene, 0))
  assert_eq(sv.current_cursor(), @wire.CursorKind::Arrow)

  // Thumb drag Down -> locks ResizeNS -> Up outside ScrollView resets to Arrow.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(@locus.Vec2::new(195.0, 10.0)),
    ),
  )
  assert_eq(sv.current_cursor(), @wire.CursorKind::ResizeNS)
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::up(@locus.Vec2::new(-50.0, -50.0)),
    ),
  )
  assert_eq(sv.current_cursor(), @wire.CursorKind::Arrow)

  // Thumb drag Down -> locks ResizeNS -> Up over row 0 (IBeam) synchronizes to IBeam!
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(@locus.Vec2::new(195.0, 10.0)),
    ),
  )
  assert_eq(sv.current_cursor(), @wire.CursorKind::ResizeNS)
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::up(@locus.Vec2::new(50.0, 15.0)),
    ),
  )
  assert_eq(sv.current_cursor(), @wire.CursorKind::IBeam)

  // Thumb drag Down -> Cancel resets cursor to Arrow.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(@locus.Vec2::new(195.0, 10.0)),
    ),
  )
  assert_eq(sv.current_cursor(), @wire.CursorKind::ResizeNS)
  ignore(router.dispatch(scene, @locus.PointerInput::cancel()))
  assert_eq(sv.current_cursor(), @wire.CursorKind::Arrow)

  // Thumb drag Down -> Move over row 0 (IBeam) -> hide scrollbar mid-drag -> releases capture,
  // syncs hover cursor to IBeam, AND preserves scene.is_dirty() (never calls flush_frame)!
  ignore(@locus.render_frame(scene, viewport~))
  assert_false(scene.is_dirty())
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(@locus.Vec2::new(195.0, 10.0)),
    ),
  )
  assert_eq(sv.current_cursor(), @wire.CursorKind::ResizeNS)
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(50.0, 15.0)),
    ),
  )
  sv.set_content_size(200.0, 60.0)
  assert_false(sv.vertical_metrics().visible)
  assert_eq(router.diagnostics().active_captures, 0)
  assert_eq(sv.current_cursor(), @wire.CursorKind::IBeam)
  assert_true(scene.is_dirty())

  ignore(router.pointer_leave_viewport(scene, 0))
  assert_true(router.remove_pointer(0))
  owner.dispose()
  assert_true(cursors.is_clean())
  router.dispose()
  scene.dispose()
  measurer.assert_clean()
  assert_true(rt.diagnostics().is_clean())
  assert_true(layout.diagnostics().is_clean())
  assert_true(scene.diagnostics().is_strictly_clean())
  assert_true(router.diagnostics().is_strictly_clean())
}

///|
test "DEF-05 residual regression: cross-boundary V/H thumb Cancel and hidden-root pointer_leave_viewport reliably reset cursor to Arrow without stale flags" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let cursors = @widgets.CursorRegistry::new()
  let measurer = @layout.VirtualTextMeasurer::new()
  let owner = rt.create_scope()

  // Host parent with PointingHand cursor + external sibling with ResizeEW cursor.
  let parent_scene = scene.create_node(
    visual=@locus.NodeVisual::from_box(
      @locus.BoxVisual::solid(@locus.Color::white()),
    ),
    rect=@locus.Rect::new(0.0, 0.0, 400.0, 260.0),
    scope=owner,
  )
  ignore(scene.append_child(scene.root(), parent_scene))
  ignore(
    cursors.set_cursor(
      parent_scene,
      @wire.CursorKind::PointingHand,
      scope=owner,
    ),
  )

  let external_sibling = scene.create_node(
    visual=@locus.NodeVisual::from_box(
      @locus.BoxVisual::solid(@locus.Color::white()),
    ),
    rect=@locus.Rect::new(240.0, 0.0, 120.0, 200.0),
    scope=owner,
  )
  ignore(scene.append_child(parent_scene, external_sibling))
  ignore(
    cursors.set_cursor(
      external_sibling,
      @wire.CursorKind::ResizeEW,
      scope=owner,
    ),
  )

  let cursor_log : Array[@wire.CursorKind] = []
  let sv = @widgets.ScrollView::try_new(
    rt,
    layout,
    scene,
    router,
    owner~,
    config=@widgets.ScrollViewConfig::new(
      viewport_width=200.0,
      viewport_height=200.0,
      content_width=Some(600.0),
      content_height=Some(800.0),
      vertical_scrollbar=Auto,
      horizontal_scrollbar=Auto,
      scrollbar_thickness=10.0,
    ),
    parent_scene~,
    cursors~,
    on_cursor_change=Some(c => cursor_log.push(c)),
  ).unwrap()
  ignore(
    cursors.set_cursor(
      sv.v_thumb_scene(),
      @wire.CursorKind::ResizeNS,
      scope=sv.scope(),
    ),
  )
  ignore(
    cursors.set_cursor(
      sv.h_thumb_scene(),
      @wire.CursorKind::ResizeEW,
      scope=sv.scope(),
    ),
  )

  let row_s = scene.create_node(
    visual=@locus.NodeVisual::from_box(
      @locus.BoxVisual::solid(@locus.Color::white()),
    ),
    scope=sv.scope(),
  )
  ignore(scene.append_child(sv.content_scene(), row_s))
  let row_l = layout.create_node(
    style=@layout.block_style()
      .with_size(@layout.px(600.0), @layout.px(800.0))
      .with_flex_shrink(0.0),
    user_tag=row_s.to_u64(),
    owner=sv.scope(),
  )
  ignore(layout.append_child(sv.content_layout(), row_l))
  ignore(cursors.set_cursor(row_s, @wire.CursorKind::IBeam, scope=sv.scope()))
  ignore(sv.sync_layout(measurer))

  // C6-ADV-3: Drag vertical thumb out onto external_sibling (ResizeEW), then Cancel!
  // Must end with Arrow (NOT ResizeEW) and must NOT emit ResizeEW into cursor_log during Cancel.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(@locus.Vec2::new(195.0, 20.0)),
    ),
  )
  assert_eq(sv.current_cursor(), @wire.CursorKind::ResizeNS)
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(280.0, 60.0)),
    ),
  )
  assert_eq(sv.current_cursor(), @wire.CursorKind::ResizeNS)
  let log_len_before_v_cancel = cursor_log.length()
  ignore(router.dispatch(scene, @locus.PointerInput::cancel()))
  assert_eq(router.captured_node(0), None)
  assert_eq(router.hover_path(0).length(), 0)
  assert_eq(cursors.resolve_cursor(router, scene), @wire.CursorKind::Arrow)
  assert_eq(sv.current_cursor(), @wire.CursorKind::Arrow)
  assert_eq(cursor_log.length(), log_len_before_v_cancel + 1)
  assert_eq(cursor_log[cursor_log.length() - 1], @wire.CursorKind::Arrow)

  // Verify no stale cancel flag: re-enter ScrollView (IBeam) and normally move onto external_sibling (ResizeEW).
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(50.0, 50.0)),
    ),
  )
  assert_eq(sv.current_cursor(), @wire.CursorKind::IBeam)
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(280.0, 60.0)),
    ),
  )
  assert_eq(sv.current_cursor(), @wire.CursorKind::ResizeEW)

  // C6-ADV-3B: Drag horizontal thumb out onto parent_scene (PointingHand at (50, 230)), then Cancel!
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(@locus.Vec2::new(20.0, 195.0)),
    ),
  )
  assert_eq(sv.current_cursor(), @wire.CursorKind::ResizeEW)
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(50.0, 230.0)),
    ),
  )
  let log_len_before_h_cancel = cursor_log.length()
  ignore(router.dispatch(scene, @locus.PointerInput::cancel()))
  assert_eq(router.captured_node(0), None)
  assert_eq(router.hover_path(0).length(), 0)
  assert_eq(cursors.resolve_cursor(router, scene), @wire.CursorKind::Arrow)
  assert_eq(sv.current_cursor(), @wire.CursorKind::Arrow)
  assert_eq(cursor_log.length(), log_len_before_h_cancel + 1)
  assert_eq(cursor_log[cursor_log.length() - 1], @wire.CursorKind::Arrow)

  // Verify no stale cancel flag after H-thumb Cancel: re-enter ScrollView then move onto parent_scene -> PointingHand.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(50.0, 50.0)),
    ),
  )
  assert_eq(sv.current_cursor(), @wire.CursorKind::IBeam)
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(50.0, 230.0)),
    ),
  )
  assert_eq(sv.current_cursor(), @wire.CursorKind::PointingHand)

  // C6-ADV-3C: Hover ScrollView (IBeam), hide sv.root_scene() while parent_scene (PointingHand) sits behind,
  // then call pointer_leave_viewport -> router.last_world_pos(0) == None -> must reset to Arrow!
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(50.0, 50.0)),
    ),
  )
  assert_eq(sv.current_cursor(), @wire.CursorKind::IBeam)
  assert_true(scene.set_visible(sv.root_scene(), false))
  ignore(router.pointer_leave_viewport(scene, 0))
  assert_eq(router.last_world_pos(0), None)
  assert_eq(router.hover_path(0).length(), 0)
  assert_eq(cursors.resolve_cursor(router, scene), @wire.CursorKind::Arrow)
  assert_eq(sv.current_cursor(), @wire.CursorKind::Arrow)

  assert_true(router.remove_pointer(0))
  owner.dispose()
  assert_true(cursors.is_clean())
  router.dispose()
  scene.dispose()
  measurer.assert_clean()
  assert_true(rt.diagnostics().is_clean())
  assert_true(layout.diagnostics().is_clean())
  assert_true(scene.diagnostics().is_strictly_clean())
  assert_true(router.diagnostics().is_strictly_clean())
}
