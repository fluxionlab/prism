///|
fn make_stb_row(id : Int32, text : String, height : Double) -> (Int32, String, Double) {
  (id, text, height)
}

///|
fn assert_stb_all_clean(
  rt : @delta.Runtime,
  layout : @layout.LayoutEngine,
  scene : @locus.SceneGraph,
  router : @locus.PointerRouter,
  measurer : @layout.VirtualTextMeasurer,
) -> Unit raise {
  ignore(layout.release_retired_shaped_texts(measurer))
  let _ = scene.drain_retired_shaped_texts()
  assert_true(rt.diagnostics().is_clean())
  assert_true(layout.diagnostics().is_clean())
  assert_true(scene.diagnostics().is_strictly_clean())
  assert_true(router.diagnostics().is_strictly_clean())
  measurer.assert_clean()
}

///|
test "M-04 VirtualAnchorPolicy sanitization and backward compatibility with preserve_anchor_at_top" {
  let cfg_default = @virtual.VirtualListConfig::new(
    viewport_width=240.0,
    viewport_height=120.0,
  )
  assert_false(cfg_default.preserve_anchor_at_top)
  assert_eq(cfg_default.anchor_policy, @virtual.VirtualAnchorPolicy::Top)

  let cfg_ptop = @virtual.VirtualListConfig::new(
    viewport_width=240.0,
    viewport_height=120.0,
    preserve_anchor_at_top=true,
  )
  assert_true(cfg_ptop.preserve_anchor_at_top)
  assert_eq(cfg_ptop.anchor_policy, @virtual.VirtualAnchorPolicy::PreserveTop)

  let cfg_nan = @virtual.VirtualListConfig::new(
    viewport_width=240.0,
    viewport_height=120.0,
    anchor_policy=@virtual.VirtualAnchorPolicy::StickToBottom(
      threshold_px=0.0 / 0.0,
    ),
  )
  assert_eq(
    cfg_nan.anchor_policy,
    @virtual.VirtualAnchorPolicy::StickToBottom(threshold_px=0.0),
  )

  let cfg_neg = @virtual.VirtualListConfig::new(
    viewport_width=240.0,
    viewport_height=120.0,
    anchor_policy=@virtual.VirtualAnchorPolicy::StickToBottom(
      threshold_px=-18.0,
    ),
  )
  assert_eq(
    cfg_neg.anchor_policy,
    @virtual.VirtualAnchorPolicy::StickToBottom(threshold_px=0.0),
  )

  let cfg_inf = @virtual.VirtualListConfig::new(
    viewport_width=240.0,
    viewport_height=120.0,
    anchor_policy=@virtual.VirtualAnchorPolicy::StickToBottom(
      threshold_px=1.0 / 0.0,
    ),
  )
  assert_eq(
    cfg_inf.anchor_policy,
    @virtual.VirtualAnchorPolicy::StickToBottom(threshold_px=0.0),
  )
}

///|
test "M-04 VirtualList StickToBottom: initial mount, appends, viewport resize, detach/reattach, and historical anchor preservation" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let owner = rt.create_scope()

  let initial : Array[(Int32, String, Double)] = []
  for i = 0; i < 20; i = i + 1 {
    initial.push(make_stb_row(i, "Msg #\{i}", 24.0))
  }
  let items = owner.with_scope(() => @delta.rx_list(rt, initial))

  let list = @virtual.VirtualList::try_new(
    rt,
    layout,
    scene,
    items,
    owner~,
    config=@virtual.VirtualListConfig::new(
      viewport_width=240.0,
      viewport_height=120.0,
      default_row_height=24.0,
      overscan=2,
      anchor_policy=@virtual.VirtualAnchorPolicy::StickToBottom(
        threshold_px=24.0,
      ),
    ),
    key_of=r => r.0,
    estimate_height=Some(r => r.2),
    render_row=rctx => {
      let child_s = rctx.scene.create_node(
        visual=@locus.NodeVisual::container(),
        scope=rctx.scope,
      )
      let child_l = rctx.layout.create_node(
        style=@layout.block_style().with_size(
          @layout.percent(1.0),
          @layout.px(rctx.item.peek().2),
        ),
        user_tag=child_s.to_u64(),
        owner=rctx.scope,
      )
      ignore(rctx.scene.append_child(rctx.row_scene, child_s))
      ignore(rctx.layout.append_child(rctx.row_layout, child_l))
    },
    router~,
  ).unwrap()

  // 1) Initial mount aligns directly to max_scroll_y = 20*24 - 120 = 360.0.
  assert_eq(
    list.anchor_policy(),
    @virtual.VirtualAnchorPolicy::StickToBottom(threshold_px=24.0),
  )
  assert_true(list.is_stuck_to_bottom())
  assert_eq(list.max_scroll_y(), 360.0)
  assert_eq(list.scroll_y(), 360.0)
  assert_eq(
    scene.scroll_offset(list.viewport_scene()),
    Some(@locus.Vec2::new(0.0, 360.0)),
  )
  assert_true(list.mounted_row_info(19) is Some(_))

  // 2) Tail append keeps scroll_y aligned to latest max_scroll_y.
  items.push(make_stb_row(20, "Msg #20", 36.0))
  assert_true(list.is_stuck_to_bottom())
  assert_eq(list.max_scroll_y(), 396.0)
  assert_eq(list.scroll_y(), 396.0)
  assert_eq(
    scene.scroll_offset(list.viewport_scene()),
    Some(@locus.Vec2::new(0.0, 396.0)),
  )

  // 3) Viewport shrink/grow while stuck aligns to latest max_scroll_y.
  list.set_viewport_size(240.0, 96.0)
  assert_true(list.is_stuck_to_bottom())
  assert_eq(list.max_scroll_y(), 420.0)
  assert_eq(list.scroll_y(), 420.0)

  list.set_viewport_size(240.0, 120.0)
  assert_true(list.is_stuck_to_bottom())
  assert_eq(list.max_scroll_y(), 396.0)
  assert_eq(list.scroll_y(), 396.0)

  // 4) Incremental upward scroll ticks within threshold do NOT snap back,
  //    and crossing threshold detaches cleanly.
  assert_eq(list.scroll_by(-10.0), 386.0)
  assert_true(list.is_stuck_to_bottom()) // dist = 10 <= 24
  assert_eq(list.scroll_by(-10.0), 376.0)
  assert_true(list.is_stuck_to_bottom()) // dist = 20 <= 24
  assert_eq(list.scroll_by(-10.0), 366.0)
  assert_false(list.is_stuck_to_bottom()) // dist = 30 > 24

  // Scroll further up to row 5 (offset 120.0).
  assert_eq(list.set_scroll_y(120.0), 120.0)
  assert_false(list.is_stuck_to_bottom())

  // 5) While detached: tail append does NOT pull back to bottom.
  items.push(make_stb_row(21, "Msg #21", 40.0))
  assert_false(list.is_stuck_to_bottom())
  assert_eq(list.scroll_y(), 120.0)
  assert_eq(list.max_scroll_y(), 436.0)

  // 6) While detached: row above viewport growing adjusts anchor and does NOT pull to bottom.
  assert_true(list.update_row_height(0, 64.0)) // +40.0px above row 5
  assert_false(list.is_stuck_to_bottom())
  assert_eq(list.scroll_y(), 160.0)
  assert_eq(list.max_scroll_y(), 476.0)

  // 7) Viewport resize while detached does NOT accidentally re-stick.
  list.set_viewport_size(240.0, 100.0)
  assert_false(list.is_stuck_to_bottom())
  assert_eq(list.scroll_y(), 160.0)
  list.set_viewport_size(240.0, 120.0)
  assert_false(list.is_stuck_to_bottom())

  // 8) Scrolling back to exact threshold boundary re-attaches (476 - 24 = 452).
  assert_eq(list.set_scroll_y(452.0), 452.0)
  assert_true(list.is_stuck_to_bottom())

  // Next tail append snaps cleanly to latest max_scroll_y.
  items.push(make_stb_row(22, "Msg #22", 24.0))
  assert_true(list.is_stuck_to_bottom())
  assert_eq(list.max_scroll_y(), 500.0)
  assert_eq(list.scroll_y(), 500.0)

  // 9) Switching policies dynamically works cleanly.
  list.set_anchor_policy(@virtual.VirtualAnchorPolicy::PreserveTop)
  assert_false(list.is_stuck_to_bottom())
  assert_eq(list.anchor_policy(), @virtual.VirtualAnchorPolicy::PreserveTop)
  ignore(list.set_scroll_y(0.0))
  items.unshift(make_stb_row(999, "Head", 30.0))
  assert_eq(list.scroll_y(), 30.0)

  list.set_anchor_policy(
    @virtual.VirtualAnchorPolicy::StickToBottom(threshold_px=16.0),
  )
  assert_true(list.is_stuck_to_bottom())
  assert_eq(list.scroll_y(), list.max_scroll_y())

  // 10) Clear + re-append preserves stuck_to_bottom.
  items.clear()
  assert_eq(list.scroll_y(), 0.0)
  assert_true(list.is_stuck_to_bottom())
  for i = 0; i < 10; i = i + 1 {
    items.push(make_stb_row(2000 + i, "Fresh #\{i}", 30.0))
  }
  assert_true(list.is_stuck_to_bottom())
  assert_eq(list.max_scroll_y(), 180.0)
  assert_eq(list.scroll_y(), 180.0)

  list.dispose()
  owner.dispose()
  assert_stb_all_clean(rt, layout, scene, router, measurer)
}

///|
test "M-04 VirtualList StickToBottom: multi-pass variable-height layout convergence aligns to bottom in same sync" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let owner = rt.create_scope()

  let initial : Array[(Int32, String, Double)] = []
  for i = 0; i < 15; i = i + 1 {
    // True height is larger than default_row_height (20.0) to force writebacks.
    let actual_h = if i % 2 == 0 { 52.0 } else { 36.0 }
    initial.push(make_stb_row(i, "Row #\{i}", actual_h))
  }
  let items = owner.with_scope(() => @delta.rx_list(rt, initial))

  let list = @virtual.VirtualList::try_new(
    rt,
    layout,
    scene,
    items,
    owner~,
    config=@virtual.VirtualListConfig::new(
      viewport_width=240.0,
      viewport_height=140.0,
      default_row_height=20.0,
      overscan=2,
      anchor_policy=@virtual.VirtualAnchorPolicy::StickToBottom(
        threshold_px=20.0,
      ),
      max_height_convergence_passes=4,
    ),
    key_of=r => r.0,
    render_row=rctx => {
      let child_s = rctx.scene.create_node(
        visual=@locus.NodeVisual::container(),
        scope=rctx.scope,
      )
      let child_l = rctx.layout.create_node(
        style=@layout.block_style().with_size(
          @layout.percent(1.0),
          @layout.px(rctx.item.peek().2),
        ),
        user_tag=child_s.to_u64(),
        owner=rctx.scope,
      )
      ignore(rctx.scene.append_child(rctx.row_scene, child_s))
      ignore(rctx.layout.append_child(rctx.row_layout, child_l))
    },
  ).unwrap()

  let sync0 = list.sync_layout(measurer)
  assert_true(sync0.updated_row_heights > 0)
  assert_true(list.is_stuck_to_bottom())
  assert_eq(list.scroll_y(), list.max_scroll_y())
  assert_eq(
    scene.scroll_offset(list.viewport_scene()),
    Some(@locus.Vec2::new(0.0, list.max_scroll_y())),
  )

  // Appending a tall 90px row (estimated at 20px) converges in a single sync_layout call.
  items.push(make_stb_row(99, "Tall tail", 90.0))
  let sync1 = list.sync_layout(measurer)
  assert_true(sync1.updated_row_heights > 0)
  assert_true(list.is_stuck_to_bottom())
  assert_eq(list.row_height(15), Some(90.0))
  assert_eq(list.scroll_y(), list.max_scroll_y())
  assert_eq(
    scene.scroll_offset(list.viewport_scene()),
    Some(@locus.Vec2::new(0.0, list.max_scroll_y())),
  )

  // Subsequent idle sync is zero patches / zero height updates.
  let sync2 = list.sync_layout(measurer)
  assert_eq(sync2.updated_row_heights, 0)
  assert_eq(sync2.applied_patches, 0)

  list.dispose()
  owner.dispose()
  assert_stb_all_clean(rt, layout, scene, router, measurer)
}
