///|
fn assert_phys_edge_closed_h(
  left_rect : @layout.Rect,
  right_rect : @layout.Rect,
  parent_origin_x : Double,
  scale : Double,
) -> Unit raise {
  let left_right_px = ((parent_origin_x + left_rect.x() + left_rect.width()) *
  scale).round()
  let right_left_px = ((parent_origin_x + right_rect.x()) * scale).round()
  assert_eq(left_right_px, right_left_px)
}

///|
fn assert_phys_edge_closed_v(
  top_rect : @layout.Rect,
  bottom_rect : @layout.Rect,
  parent_origin_y : Double,
  scale : Double,
) -> Unit raise {
  let top_bottom_px = ((parent_origin_y + top_rect.y() + top_rect.height()) *
  scale).round()
  let bottom_top_px = ((parent_origin_y + bottom_rect.y()) * scale).round()
  assert_eq(top_bottom_px, bottom_top_px)
}

///|
test "compute_split_geometry clamps bounds, handles over-constrained containers, collapse snap, and NaN/Inf" {
  let cfg = @widgets.SplitPaneConfig::new(
    direction=Horizontal,
    width=400.0,
    height=200.0,
    initial_size=150.0,
    min_first=80.0,
    max_first=Some(260.0),
    min_second=100.0,
    divider_size=6.0,
    collapse_threshold=Some(40.0),
  )

  // Normal range.
  let g1 = @widgets.compute_split_geometry(cfg, 180.0)
  assert_eq(g1.first_size, 180.0)
  assert_eq(g1.divider_size, 6.0)
  assert_eq(g1.second_size, 214.0)
  assert_false(g1.collapsed)
  assert_eq(g1.first_size + g1.divider_size + g1.second_size, 400.0)

  // Clamped to min_first when >= collapse_threshold.
  let g2 = @widgets.compute_split_geometry(cfg, 55.0)
  assert_eq(g2.first_size, 80.0)
  assert_eq(g2.second_size, 314.0)
  assert_false(g2.collapsed)

  // Snaps to collapsed (0.0) when < collapse_threshold and allow_collapse=true.
  let g3 = @widgets.compute_split_geometry(cfg, 39.5)
  assert_eq(g3.first_size, 0.0)
  assert_eq(g3.second_size, 394.0)
  assert_true(g3.collapsed)

  // allow_collapse=false clamps to min_first instead of collapsing.
  let g4 = @widgets.compute_split_geometry(cfg, 10.0, allow_collapse=false)
  assert_eq(g4.first_size, 80.0)
  assert_false(g4.collapsed)

  // Clamped to min(max_first, available - min_second) = min(260, 294) = 260.
  let g5 = @widgets.compute_split_geometry(cfg, 999.0)
  assert_eq(g5.first_size, 260.0)
  assert_eq(g5.second_size, 134.0)
  assert_false(g5.collapsed)

  // Non-finite requested_size falls back to default_size (150.0).
  let g6 = @widgets.compute_split_geometry(cfg, 0.0 / 0.0)
  assert_eq(g6.first_size, 150.0)
  assert_false(g6.collapsed)
  let g7 = @widgets.compute_split_geometry(cfg, 1.0 / 0.0)
  assert_eq(g7.first_size, 150.0)

  // Over-constrained container: min_first + min_second > available.
  let tight = @widgets.SplitPaneConfig::new(
    direction=Vertical,
    width=200.0,
    height=100.0,
    initial_size=50.0,
    min_first=80.0,
    min_second=80.0,
    divider_size=6.0,
  )
  let gt = @widgets.compute_split_geometry(tight, 50.0)
  assert_eq(gt.first_size, 14.0)
  assert_eq(gt.divider_size, 6.0)
  assert_eq(gt.second_size, 80.0)
  assert_eq(gt.first_size + gt.divider_size + gt.second_size, 100.0)

  // Container smaller than divider_size.
  let tiny = @widgets.SplitPaneConfig::new(
    direction=Horizontal,
    width=4.0,
    height=50.0,
    initial_size=20.0,
    divider_size=6.0,
  )
  let gtiny = @widgets.compute_split_geometry(tiny, 20.0)
  assert_eq(gtiny.first_size, 0.0)
  assert_eq(gtiny.divider_size, 4.0)
  assert_eq(gtiny.second_size, 0.0)
}

///|
test "SplitPane cross-boundary negative-coord capture drag, collapse snap, double-click reset, cancel, and cursors" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let cursors = @widgets.CursorRegistry::new()
  let measurer = @layout.VirtualTextMeasurer::new()
  let owner = rt.create_scope()

  let changes : Array[Double] = []
  let cfg = @widgets.SplitPaneConfig::new(
    direction=Horizontal,
    width=500.0,
    height=300.0,
    initial_size=200.0,
    default_size=Some(180.0),
    min_first=80.0,
    max_first=Some(350.0),
    min_second=100.0,
    divider_size=6.0,
    collapse_threshold=Some(40.0),
  )
  let split = @widgets.SplitPane::try_new(
    rt,
    layout,
    scene,
    router,
    owner~,
    config=cfg,
    cursors~,
    on_change=Some(g => changes.push(g.first_size)),
  ).unwrap()
  ignore(split.sync_layout(measurer))

  assert_eq(split.divider_cursor(), @wire.CursorKind::ResizeEW)
  assert_eq(
    cursors.cursor_for_node(split.divider_scene()),
    Some(@wire.CursorKind::ResizeEW),
  )
  assert_eq(split.first_size(), 200.0)
  assert_eq(split.second_size(), 294.0)

  // Hovering divider resolves ResizeEW.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(203.0, 150.0)),
    ),
  )
  assert_eq(cursors.resolve_cursor(router, scene), @wire.CursorKind::ResizeEW)

  // Right-click on divider must NOT start dragging or capture pointer.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(
        @locus.Vec2::new(203.0, 150.0),
        button=@locus.MouseButton::Right,
      ),
    ),
  )
  assert_false(split.is_dragging())
  assert_eq(router.diagnostics().active_captures, 0)

  // Left-click down on divider starts pointer capture.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(
        @locus.Vec2::new(203.0, 150.0),
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  assert_true(split.is_dragging())
  assert_eq(router.diagnostics().active_captures, 1)
  assert_eq(router.captured_node(0), Some(split.divider_scene()))

  // Drag smoothly right by +70 (leaving divider bounds completely).
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(273.0, 420.0)),
    ),
  )
  assert_eq(split.first_size(), 270.0)
  assert_eq(split.second_size(), 224.0)
  assert_false(split.is_collapsed())
  // Cursor remains locked to ResizeEW even far outside divider bounds.
  assert_eq(cursors.resolve_cursor(router, scene), @wire.CursorKind::ResizeEW)

  // Another pointer (pointer_id=2) must NOT interfere with pointer 0's drag.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(10.0, 10.0), pointer_id=2),
    ),
  )
  assert_eq(split.first_size(), 270.0)
  assert_true(router.remove_pointer(2))

  // Drag far beyond max_first (350.0).
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(900.0, -50.0)),
    ),
  )
  assert_eq(split.first_size(), 350.0)
  assert_eq(split.second_size(), 144.0)

  // Drag into negative coordinates (-250.0, -100.0): snaps to collapsed 0.0!
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(-250.0, -100.0)),
    ),
  )
  assert_eq(split.first_size(), 0.0)
  assert_eq(split.second_size(), 494.0)
  assert_true(split.is_collapsed())
  assert_eq(cursors.resolve_cursor(router, scene), @wire.CursorKind::ResizeEW)

  // Drag back right out of negative region above collapse_threshold: recovers smoothly with zero drift!
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(103.0, 150.0)),
    ),
  )
  assert_eq(split.first_size(), 100.0)
  assert_eq(split.second_size(), 394.0)
  assert_false(split.is_collapsed())

  // Release pointer capture on Up.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::up(
        @locus.Vec2::new(103.0, 150.0),
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  assert_false(split.is_dragging())
  assert_eq(router.diagnostics().active_captures, 0)
  ignore(split.sync_layout(measurer))

  // Drag into collapsed state again, release, then double-click divider to reset to default_size (180.0).
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(
        @locus.Vec2::new(103.0, 150.0),
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(-100.0, 150.0)),
    ),
  )
  assert_true(split.is_collapsed())
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::up(
        @locus.Vec2::new(-100.0, 150.0),
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  ignore(split.sync_layout(measurer))
  // Now divider is at x in [0, 6]. Double-click at (3, 150) resets to 180.0 without capturing.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(
        @locus.Vec2::new(3.0, 150.0),
        button=@locus.MouseButton::Left,
        click_count=2,
      ),
    ),
  )
  assert_false(split.is_collapsed())
  assert_eq(split.first_size(), 180.0)
  assert_false(split.is_dragging())
  assert_eq(router.diagnostics().active_captures, 0)
  ignore(split.sync_layout(measurer))

  // Start another drag and cancel via PointerInput::cancel: capture must clear.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(
        @locus.Vec2::new(183.0, 150.0),
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  assert_true(split.is_dragging())
  assert_eq(router.diagnostics().active_captures, 1)
  ignore(router.dispatch(scene, @locus.PointerInput::cancel()))
  assert_false(split.is_dragging())
  assert_eq(router.diagnostics().active_captures, 0)
  assert_true(changes.length() >= 6)

  // Clean teardown.
  ignore(router.pointer_leave_viewport(scene, 0))
  assert_true(router.remove_pointer(0))
  owner.dispose()
  assert_true(split.is_disposed())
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
test "SplitPane releases pointer capture immediately on mid-drag dispose and rejects disposed/DISPOSING parents" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let cursors = @widgets.CursorRegistry::new()
  let measurer = @layout.VirtualTextMeasurer::new()

  // Case 1: Mid-drag explicit split.dispose() must synchronously zero active_captures.
  let owner1 = rt.create_scope()
  let split1 = @widgets.SplitPane::try_new(
    rt,
    layout,
    scene,
    router,
    owner=owner1,
    config=@widgets.SplitPaneConfig::new(
      direction=Vertical,
      width=300.0,
      height=400.0,
      initial_size=160.0,
      divider_size=8.0,
    ),
    cursors~,
  ).unwrap()
  ignore(split1.sync_layout(measurer))
  assert_eq(split1.divider_cursor(), @wire.CursorKind::ResizeNS)

  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(
        @locus.Vec2::new(100.0, 164.0),
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  assert_true(split1.is_dragging())
  assert_eq(router.diagnostics().active_captures, 1)

  // Dispose mid-drag BEFORE any Up/Cancel event!
  split1.dispose()
  assert_true(split1.is_disposed())
  assert_false(split1.is_dragging())
  assert_eq(router.diagnostics().active_captures, 0)
  assert_eq(router.captured_node(0), None)
  assert_true(cursors.is_clean())

  // Follow-up Move & Up after mid-drag unmount must stay clean and crash-free.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(-50.0, -50.0)),
    ),
  )
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::up(@locus.Vec2::new(-50.0, -50.0)),
    ),
  )
  assert_eq(router.diagnostics().active_captures, 0)
  owner1.dispose()

  // Case 2: Mid-drag parent owner.dispose() must also synchronously zero active_captures.
  let owner2 = rt.create_scope()
  let split2 = @widgets.SplitPane::try_new(
    rt,
    layout,
    scene,
    router,
    owner=owner2,
    config=@widgets.SplitPaneConfig::new(
      direction=Horizontal,
      width=300.0,
      height=200.0,
      initial_size=120.0,
      divider_size=6.0,
    ),
    cursors~,
  ).unwrap()
  ignore(split2.sync_layout(measurer))
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(
        @locus.Vec2::new(123.0, 80.0),
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  assert_eq(router.diagnostics().active_captures, 1)
  owner2.dispose()
  assert_eq(router.diagnostics().active_captures, 0)
  assert_true(split2.is_disposed())
  assert_true(cursors.is_clean())

  // Case 3: Reject already-disposed parent scope.
  let rejected_disposed = @widgets.SplitPane::try_new(
    rt,
    layout,
    scene,
    router,
    owner=owner2,
    config=@widgets.SplitPaneConfig::new(
      width=200.0,
      height=100.0,
      initial_size=80.0,
    ),
    cursors~,
  )
  assert_true(rejected_disposed is Err(ParentScopeDisposed))

  // Case 4: Reject parent scope currently DISPOSING (called inside sibling on_cleanup).
  let parent = rt.create_scope()
  let target_owner = parent.with_scope(() => rt.create_scope())
  let sibling = parent.with_scope(() => rt.create_scope())
  let mut saw_disposing_err = false
  sibling.on_cleanup(() => {
    let res = @widgets.SplitPane::try_new(
      rt,
      layout,
      scene,
      router,
      owner=target_owner,
      config=@widgets.SplitPaneConfig::new(
        width=200.0,
        height=100.0,
        initial_size=80.0,
      ),
      cursors~,
    )
    if res is Err(ParentScopeDisposed) {
      saw_disposing_err = true
    }
  })
  parent.dispose()
  assert_true(saw_disposing_err)
  assert_true(cursors.is_clean())

  ignore(router.pointer_leave_viewport(scene, 0))
  assert_true(router.remove_pointer(0))
  router.dispose()
  scene.dispose()
  measurer.assert_clean()
  assert_true(rt.diagnostics().is_clean())
  assert_true(layout.diagnostics().is_clean())
  assert_true(scene.diagnostics().is_strictly_clean())
  assert_true(router.diagnostics().is_strictly_clean())
}

///|
test "Nested SplitPanes (Horizontal -> Vertical -> Horizontal) propagate resizes, handle negative drag, and release capture on outer dispose" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let cursors = @widgets.CursorRegistry::new()
  let measurer = @layout.VirtualTextMeasurer::new()
  let owner = rt.create_scope()

  // Outer Horizontal: 600x400, left=200, divider=6, right=394.
  let outer = @widgets.SplitPane::try_new(
    rt,
    layout,
    scene,
    router,
    owner~,
    config=@widgets.SplitPaneConfig::new(
      direction=Horizontal,
      width=600.0,
      height=400.0,
      initial_size=200.0,
      min_first=100.0,
      min_second=200.0,
      divider_size=6.0,
    ),
    cursors~,
  ).unwrap()

  // Inner Vertical inside outer.pane_b: 394x400, top=150, divider=6, bottom=244.
  let inner = @widgets.SplitPane::try_new(
    rt,
    layout,
    scene,
    router,
    owner=outer.scope(),
    config=@widgets.SplitPaneConfig::new(
      direction=Vertical,
      width=outer.pane_b_width(),
      height=outer.pane_b_height(),
      initial_size=150.0,
      min_first=60.0,
      min_second=80.0,
      divider_size=6.0,
    ),
    parent_layout=outer.pane_b_layout(),
    parent_scene=outer.pane_b_scene(),
    cursors~,
  ).unwrap()
  inner.bind_container_size(() => (outer.pane_b_width(), outer.pane_b_height()))

  // Grandchild Horizontal inside inner.pane_b.
  let leaf = @widgets.SplitPane::try_new(
    rt,
    layout,
    scene,
    router,
    owner=inner.scope(),
    config=@widgets.SplitPaneConfig::new(
      direction=Horizontal,
      width=inner.pane_b_width(),
      height=inner.pane_b_height(),
      initial_size=180.0,
      min_first=50.0,
      min_second=50.0,
      divider_size=4.0,
    ),
    parent_layout=inner.pane_b_layout(),
    parent_scene=inner.pane_b_scene(),
    cursors~,
  ).unwrap()
  leaf.bind_container_size(() => (inner.pane_b_width(), inner.pane_b_height()))

  ignore(outer.sync_layout(measurer))
  inner.sync_clips()
  leaf.sync_clips()

  // Hover outer divider -> ResizeEW; hover inner divider -> ResizeNS.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(203.0, 50.0)),
    ),
  )
  assert_eq(cursors.resolve_cursor(router, scene), @wire.CursorKind::ResizeEW)
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(300.0, 153.0)),
    ),
  )
  assert_eq(cursors.resolve_cursor(router, scene), @wire.CursorKind::ResizeNS)

  // Drag outer divider right by +100 -> outer.pane_b shrinks 394 -> 294,
  // inner width becomes 294, leaf width becomes 294 (and second_size updates).
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(@locus.Vec2::new(203.0, 50.0)),
    ),
  )
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(303.0, 50.0)),
    ),
  )
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::up(@locus.Vec2::new(303.0, 50.0)),
    ),
  )
  assert_eq(outer.first_size(), 300.0)
  assert_eq(outer.second_size(), 294.0)
  assert_eq(inner.width(), 294.0)
  assert_eq(leaf.width(), 294.0)
  assert_eq(leaf.first_size(), 180.0)
  assert_eq(leaf.second_size(), 110.0)
  ignore(outer.sync_layout(measurer))
  inner.sync_clips()
  leaf.sync_clips()

  // Drag inner vertical divider into negative Y (-250.0) -> clamps to min_first (60.0),
  // then drag back to y=203 (+50 from 153) -> first_size becomes 200.0.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(@locus.Vec2::new(400.0, 153.0)),
    ),
  )
  assert_eq(router.captured_node(0), Some(inner.divider_scene()))
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(-100.0, -250.0)),
    ),
  )
  assert_eq(inner.first_size(), 60.0)
  assert_eq(leaf.height(), 334.0)
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(400.0, 203.0)),
    ),
  )
  assert_eq(inner.first_size(), 200.0)
  assert_eq(leaf.height(), 194.0)

  // Dispose OUTER while INNER divider still holds active pointer capture!
  outer.dispose()
  assert_true(outer.is_disposed())
  assert_true(inner.is_disposed())
  assert_true(leaf.is_disposed())
  assert_eq(router.diagnostics().active_captures, 0)
  assert_true(cursors.is_clean())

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
test "SplitPane guarantees zero physical pixel seams across 1.0x, 1.5x, 2.0x for odd, fractional, dragged, collapsed, and nested panes" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let owner = rt.create_scope()

  // Test matrix: odd and fractional container sizes at 1.0x, 1.5x, 2.0x.
  let scales : Array[Double] = [1.0, 1.5, 2.0]
  let widths : Array[Double] = [333.0, 335.0, 501.0, 333.3333333333333]
  let heights : Array[Double] = [201.0, 277.0, 319.0, 205.66666666666666]
  let split_sizes : Array[Double] = [0.0, 111.0, 100.0 / 3.0, 167.3, 219.7]

  let outer = @widgets.SplitPane::try_new(
    rt,
    layout,
    scene,
    router,
    owner~,
    config=@widgets.SplitPaneConfig::new(
      direction=Horizontal,
      width=333.0,
      height=201.0,
      initial_size=111.0,
      min_first=0.0,
      min_second=0.0,
      divider_size=5.0,
      collapse_threshold=Some(20.0),
    ),
  ).unwrap()

  let inner = @widgets.SplitPane::try_new(
    rt,
    layout,
    scene,
    router,
    owner=outer.scope(),
    config=@widgets.SplitPaneConfig::new(
      direction=Vertical,
      width=outer.pane_b_width(),
      height=outer.pane_b_height(),
      initial_size=67.0,
      min_first=0.0,
      min_second=0.0,
      divider_size=5.0,
      collapse_threshold=Some(20.0),
    ),
    parent_layout=outer.pane_b_layout(),
    parent_scene=outer.pane_b_scene(),
  ).unwrap()
  inner.bind_container_size(() => (outer.pane_b_width(), outer.pane_b_height()))

  for s_idx = 0; s_idx < scales.length(); s_idx = s_idx + 1 {
    let scale = scales[s_idx]
    for d_idx = 0; d_idx < widths.length(); d_idx = d_idx + 1 {
      let w = widths[d_idx]
      let h = heights[d_idx]
      outer.set_size(w, h)
      for k = 0; k < split_sizes.length(); k = k + 1 {
        let req_h = split_sizes[k]
        let req_v = if req_h > 150.0 { req_h - 80.0 } else { req_h }
        ignore(outer.set_first_size(req_h, allow_collapse=true))
        ignore(inner.set_first_size(req_v, allow_collapse=true))
        ignore(outer.sync_layout(measurer, scale_factor=scale))
        inner.sync_clips()

        // Outer Horizontal seam check.
        let r_root = layout.committed_frame(outer.root_layout()).unwrap().rect()
        let r_a = layout.committed_frame(outer.pane_a_layout()).unwrap().rect()
        let r_d = layout.committed_frame(outer.divider_layout()).unwrap().rect()
        let r_b = layout.committed_frame(outer.pane_b_layout()).unwrap().rect()
        assert_phys_edge_closed_h(r_a, r_d, 0.0, scale)
        assert_phys_edge_closed_h(r_d, r_b, 0.0, scale)
        // Outer pane_b right edge must match outer root right edge exactly.
        let root_r_px = (r_root.width() * scale).round()
        let pane_b_r_px = ((r_b.x() + r_b.width()) * scale).round()
        assert_eq(pane_b_r_px, root_r_px)

        // Inner Vertical seam check (under outer pane_b's cumulative origin).
        let ir_root = layout
          .committed_frame(inner.root_layout())
          .unwrap()
          .rect()
        let ir_a = layout.committed_frame(inner.pane_a_layout()).unwrap().rect()
        let ir_d = layout
          .committed_frame(inner.divider_layout())
          .unwrap()
          .rect()
        let ir_b = layout.committed_frame(inner.pane_b_layout()).unwrap().rect()
        assert_phys_edge_closed_v(ir_a, ir_d, 0.0, scale)
        assert_phys_edge_closed_v(ir_d, ir_b, 0.0, scale)
        let inner_root_b_px = (ir_root.height() * scale).round()
        let inner_pane_b_b_px = ((ir_b.y() + ir_b.height()) * scale).round()
        assert_eq(inner_pane_b_b_px, inner_root_b_px)
      }
    }
  }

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
test "Same-axis nested Horizontal SplitPanes maintain zero world-space physical pixel seams at 1.0x, 1.5x, 2.0x" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let owner = rt.create_scope()

  let outer = @widgets.SplitPane::try_new(
    rt,
    layout,
    scene,
    router,
    owner~,
    config=@widgets.SplitPaneConfig::new(
      direction=Horizontal,
      width=335.0,
      height=180.0,
      initial_size=100.0 / 3.0,
      divider_size=5.0,
    ),
  ).unwrap()

  let inner = @widgets.SplitPane::try_new(
    rt,
    layout,
    scene,
    router,
    owner=outer.scope(),
    config=@widgets.SplitPaneConfig::new(
      direction=Horizontal,
      width=outer.pane_b_width(),
      height=outer.pane_b_height(),
      initial_size=100.0 / 3.0,
      divider_size=5.0,
    ),
    parent_layout=outer.pane_b_layout(),
    parent_scene=outer.pane_b_scene(),
  ).unwrap()
  inner.bind_container_size(() => (outer.pane_b_width(), outer.pane_b_height()))

  let scales : Array[Double] = [1.0, 1.5, 2.0]
  let outer_splits : Array[Double] = [100.0 / 3.0, 97.5, 111.0]
  let inner_splits : Array[Double] = [50.0 / 3.0, 77.3, 121.0]

  for si = 0; si < scales.length(); si = si + 1 {
    let scale = scales[si]
    for oi = 0; oi < outer_splits.length(); oi = oi + 1 {
      ignore(outer.set_first_size(outer_splits[oi]))
      for ii = 0; ii < inner_splits.length(); ii = ii + 1 {
        ignore(inner.set_first_size(inner_splits[ii]))
        ignore(outer.sync_layout(measurer, scale_factor=scale))
        inner.sync_clips()

        let w_outer_root = scene
          .local_to_world_rect(
            outer.root_scene(),
            @locus.Rect::new(
              0.0,
              0.0,
              scene.rect(outer.root_scene()).unwrap().width(),
              scene.rect(outer.root_scene()).unwrap().height(),
            ),
          )
          .unwrap()
        let w_outer_a = scene
          .local_to_world_rect(
            outer.pane_a_scene(),
            @locus.Rect::new(
              0.0,
              0.0,
              scene.rect(outer.pane_a_scene()).unwrap().width(),
              scene.rect(outer.pane_a_scene()).unwrap().height(),
            ),
          )
          .unwrap()
        let w_outer_d = scene
          .local_to_world_rect(
            outer.divider_scene(),
            @locus.Rect::new(
              0.0,
              0.0,
              scene.rect(outer.divider_scene()).unwrap().width(),
              scene.rect(outer.divider_scene()).unwrap().height(),
            ),
          )
          .unwrap()
        let w_inner_a = scene
          .local_to_world_rect(
            inner.pane_a_scene(),
            @locus.Rect::new(
              0.0,
              0.0,
              scene.rect(inner.pane_a_scene()).unwrap().width(),
              scene.rect(inner.pane_a_scene()).unwrap().height(),
            ),
          )
          .unwrap()
        let w_inner_d = scene
          .local_to_world_rect(
            inner.divider_scene(),
            @locus.Rect::new(
              0.0,
              0.0,
              scene.rect(inner.divider_scene()).unwrap().width(),
              scene.rect(inner.divider_scene()).unwrap().height(),
            ),
          )
          .unwrap()
        let w_inner_b = scene
          .local_to_world_rect(
            inner.pane_b_scene(),
            @locus.Rect::new(
              0.0,
              0.0,
              scene.rect(inner.pane_b_scene()).unwrap().width(),
              scene.rect(inner.pane_b_scene()).unwrap().height(),
            ),
          )
          .unwrap()

        // Verify continuous world-space physical edge chain:
        // outer_a.right == outer_d.left; outer_d.right == inner_a.left;
        // inner_a.right == inner_d.left; inner_d.right == inner_b.left;
        // inner_b.right == outer_root.right.
        assert_eq(
          ((w_outer_a.x() + w_outer_a.width()) * scale).round(),
          (w_outer_d.x() * scale).round(),
        )
        assert_eq(
          ((w_outer_d.x() + w_outer_d.width()) * scale).round(),
          (w_inner_a.x() * scale).round(),
        )
        assert_eq(
          ((w_inner_a.x() + w_inner_a.width()) * scale).round(),
          (w_inner_d.x() * scale).round(),
        )
        assert_eq(
          ((w_inner_d.x() + w_inner_d.width()) * scale).round(),
          (w_inner_b.x() * scale).round(),
        )
        assert_eq(
          ((w_inner_b.x() + w_inner_b.width()) * scale).round(),
          ((w_outer_root.x() + w_outer_root.width()) * scale).round(),
        )
      }
    }
  }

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
test "DEF-04 regression: SplitPane ignores uncaptured hover after external capture release and never steals another widget's capture on dispose" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let cursors = @widgets.CursorRegistry::new()
  let measurer = @layout.VirtualTextMeasurer::new()
  let owner = rt.create_scope()

  let host_scene = scene.create_node(
    visual=@locus.NodeVisual::container(),
    rect=@locus.Rect::new(0.0, 0.0, 400.0, 450.0),
    scope=owner,
  )
  ignore(scene.append_child(scene.root(), host_scene))
  let host_layout = layout.create_node(
    style=@layout.flex_column()
      .with_size(@layout.px(400.0), @layout.px(450.0))
      .with_flex_shrink(0.0),
    user_tag=host_scene.to_u64(),
    owner~,
  )
  let split1 = @widgets.SplitPane::try_new(
    rt,
    layout,
    scene,
    router,
    owner~,
    config=@widgets.SplitPaneConfig::new(
      direction=Horizontal,
      width=400.0,
      height=200.0,
      initial_size=200.0,
      divider_size=6.0,
    ),
    parent_layout=host_layout,
    parent_scene=host_scene,
    cursors~,
  ).unwrap()
  let split2 = @widgets.SplitPane::try_new(
    rt,
    layout,
    scene,
    router,
    owner~,
    config=@widgets.SplitPaneConfig::new(
      direction=Horizontal,
      width=400.0,
      height=200.0,
      initial_size=120.0,
      divider_size=6.0,
    ),
    parent_layout=host_layout,
    parent_scene=host_scene,
    cursors~,
  ).unwrap()
  ignore(split1.sync_layout_from_root(host_layout, 400.0, 450.0, measurer))
  split2.sync_clips()

  // ADV-1A: Start drag on split1, then externally release pointer capture.
  // split1 must report !is_dragging() and ignore subsequent uncaptured hover Move over divider.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(
        @locus.Vec2::new(203.0, 100.0),
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  assert_true(split1.is_dragging())
  assert_eq(router.captured_node(0), Some(split1.divider_scene()))
  assert_true(router.release_pointer_capture(0))

  assert_false(split1.is_dragging())
  assert_eq(split1.active_drag_pointer(), None)
  // Uncaptured hover Move onto split1 divider must NOT cause ghost drag!
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(205.0, 100.0)),
    ),
  )
  assert_eq(split1.first_size(), 200.0)
  assert_false(split1.is_dragging())

  // ADV-1B: Start drag on split1, then split2 takes over pointer 0 capture.
  // Disposing split1 must NOT release split2's live capture!
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(
        @locus.Vec2::new(203.0, 100.0),
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  assert_true(split1.is_dragging())
  assert_true(router.set_pointer_capture(0, split2.divider_scene()))
  assert_false(split1.is_dragging())
  assert_eq(split1.active_drag_pointer(), None)

  split1.dispose()
  assert_eq(router.captured_node(0), Some(split2.divider_scene()))
  assert_eq(router.diagnostics().active_captures, 1)

  // Release split2's capture cleanly and tear down.
  assert_true(router.release_pointer_capture(0))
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
