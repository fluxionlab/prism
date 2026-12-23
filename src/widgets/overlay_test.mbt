///|
fn assert_overlay_rect_inside_viewport(
  rect : @locus.Rect,
  viewport : @locus.Rect,
) -> Unit raise {
  assert_true(!rect.x().is_nan() && !rect.x().is_inf())
  assert_true(!rect.y().is_nan() && !rect.y().is_inf())
  assert_true(!rect.width().is_nan() && !rect.width().is_inf())
  assert_true(!rect.height().is_nan() && !rect.height().is_inf())
  assert_true(rect.width() >= 0.0)
  assert_true(rect.height() >= 0.0)
  assert_true(rect.min_x() >= viewport.min_x() - 0.0001)
  assert_true(rect.min_y() >= viewport.min_y() - 0.0001)
  assert_true(rect.max_x() <= viewport.max_x() + 0.0001)
  assert_true(rect.max_y() <= viewport.max_y() + 0.0001)
}

///|
fn assert_all_widgets_clean(
  rt : @delta.Runtime,
  layout : @layout.LayoutEngine,
  scene : @locus.SceneGraph,
  router : @locus.PointerRouter,
  cursors : @widgets.CursorRegistry,
) -> Unit raise {
  assert_true(cursors.is_clean())
  assert_eq(cursors.active_count(), 0)
  assert_true(router.diagnostics().is_strictly_clean())
  assert_true(scene.diagnostics().is_strictly_clean())
  assert_true(layout.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "compute_overlay_rect: four corners, four edges, oversized, and NaN sanitization" {
  let vp = @locus.Rect::new(0.0, 0.0, 800.0, 600.0)
  let menu_size = @locus.Size::new(180.0, 120.0)

  // 1. Center open space: no flip, no clamp.
  let center = @widgets.compute_overlay_placement(
    @locus.Rect::new(200.0, 200.0, 40.0, 24.0),
    menu_size,
    vp,
    placement=@widgets.OverlayPlacement::BottomStart,
    offset=4.0,
    padding=4.0,
  )
  assert_eq(center.resolved_placement, @widgets.OverlayPlacement::BottomStart)
  assert_false(center.flipped_main)
  assert_false(center.flipped_cross)
  assert_false(center.clamped_x)
  assert_false(center.clamped_y)
  assert_eq(center.rect, @locus.Rect::new(200.0, 228.0, 180.0, 120.0))
  assert_overlay_rect_inside_viewport(center.rect, vp)

  // 2. Bottom-right corner right-click: flips both axes to TopEnd (top-left of click).
  let br = @widgets.compute_overlay_placement_for_point(
    @locus.Vec2::new(780.0, 580.0),
    menu_size,
    vp,
    placement=@widgets.OverlayPlacement::BottomStart,
    offset=0.0,
    padding=4.0,
  )
  assert_eq(br.resolved_placement, @widgets.OverlayPlacement::TopEnd)
  assert_true(br.flipped_main)
  assert_true(br.flipped_cross)
  assert_eq(br.rect, @locus.Rect::new(600.0, 460.0, 180.0, 120.0))
  assert_overlay_rect_inside_viewport(br.rect, vp)

  // 3. Top-left corner with TopEnd -> flips to BottomStart.
  let tl = @widgets.compute_overlay_placement_for_point(
    @locus.Vec2::new(12.0, 12.0),
    menu_size,
    vp,
    placement=@widgets.OverlayPlacement::TopEnd,
    offset=0.0,
    padding=4.0,
  )
  assert_eq(tl.resolved_placement, @widgets.OverlayPlacement::BottomStart)
  assert_true(tl.flipped_main)
  assert_true(tl.flipped_cross)
  assert_eq(tl.rect, @locus.Rect::new(12.0, 12.0, 180.0, 120.0))
  assert_overlay_rect_inside_viewport(tl.rect, vp)

  // 4. Top-right corner with TopStart -> flips to BottomEnd.
  let tr = @widgets.compute_overlay_placement_for_point(
    @locus.Vec2::new(780.0, 12.0),
    menu_size,
    vp,
    placement=@widgets.OverlayPlacement::TopStart,
    offset=0.0,
    padding=4.0,
  )
  assert_eq(tr.resolved_placement, @widgets.OverlayPlacement::BottomEnd)
  assert_true(tr.flipped_main)
  assert_true(tr.flipped_cross)
  assert_eq(tr.rect, @locus.Rect::new(600.0, 12.0, 180.0, 120.0))
  assert_overlay_rect_inside_viewport(tr.rect, vp)

  // 5. Bottom-left corner with BottomEnd -> flips to TopStart.
  let bl = @widgets.compute_overlay_placement_for_point(
    @locus.Vec2::new(12.0, 580.0),
    menu_size,
    vp,
    placement=@widgets.OverlayPlacement::BottomEnd,
    offset=0.0,
    padding=4.0,
  )
  assert_eq(bl.resolved_placement, @widgets.OverlayPlacement::TopStart)
  assert_true(bl.flipped_main)
  assert_true(bl.flipped_cross)
  assert_eq(bl.rect, @locus.Rect::new(12.0, 460.0, 180.0, 120.0))
  assert_overlay_rect_inside_viewport(bl.rect, vp)

  // 6. Right and left edges for horizontal placements.
  let right_edge = @widgets.compute_overlay_placement(
    @locus.Rect::new(740.0, 260.0, 40.0, 30.0),
    menu_size,
    vp,
    placement=@widgets.OverlayPlacement::RightStart,
    offset=6.0,
    padding=4.0,
  )
  assert_eq(right_edge.resolved_placement, @widgets.OverlayPlacement::LeftStart)
  assert_true(right_edge.flipped_main)
  assert_false(right_edge.flipped_cross)
  assert_eq(right_edge.rect, @locus.Rect::new(554.0, 260.0, 180.0, 120.0))
  assert_overlay_rect_inside_viewport(right_edge.rect, vp)

  let left_edge = @widgets.compute_overlay_placement(
    @locus.Rect::new(10.0, 260.0, 40.0, 30.0),
    menu_size,
    vp,
    placement=@widgets.OverlayPlacement::LeftEnd,
    offset=6.0,
    padding=4.0,
  )
  assert_eq(left_edge.resolved_placement, @widgets.OverlayPlacement::RightEnd)
  assert_true(left_edge.flipped_main)
  assert_overlay_rect_inside_viewport(left_edge.rect, vp)

  // 7. Non-zero viewport origin + centered tooltip near top edge flips to BottomCenter & clamps.
  let offset_vp = @locus.Rect::new(100.0, 50.0, 400.0, 300.0)
  let tip_rect = @widgets.compute_overlay_rect(
    @locus.Rect::new(105.0, 56.0, 20.0, 20.0),
    @locus.Size::new(160.0, 28.0),
    offset_vp,
    placement=@widgets.OverlayPlacement::TopCenter,
    offset=6.0,
    padding=8.0,
  )
  assert_eq(tip_rect, @locus.Rect::new(108.0, 82.0, 160.0, 28.0))
  assert_overlay_rect_inside_viewport(tip_rect, offset_vp)

  // 8. Oversized overlay wider & taller than viewport clamps flush with zero overflow.
  let oversized = @widgets.compute_overlay_placement(
    @locus.Rect::new(700.0, 500.0, 20.0, 20.0),
    @locus.Size::new(1200.0, 900.0),
    vp,
    placement=@widgets.OverlayPlacement::BottomStart,
    offset=8.0,
    padding=8.0,
  )
  assert_true(oversized.clamped_x)
  assert_true(oversized.clamped_y)
  assert_eq(oversized.rect, @locus.Rect::new(0.0, 0.0, 800.0, 600.0))
  assert_overlay_rect_inside_viewport(oversized.rect, vp)

  // 9. NaN / Inf / negative sanitization never produces NaN or overflow.
  let nan = 0.0 / 0.0
  let inf = 1.0 / 0.0
  let dirty = @widgets.compute_overlay_rect(
    @locus.Rect::new(nan, -inf, -10.0, nan),
    @locus.Size::new(nan, -5.0),
    @locus.Rect::new(nan, 0.0, 300.0, 200.0),
    placement=@widgets.OverlayPlacement::BottomStart,
    offset=nan,
    padding=-4.0,
  )
  assert_overlay_rect_inside_viewport(
    dirty,
    @locus.Rect::new(0.0, 0.0, 300.0, 200.0),
  )
}

///|
test "OverlayLayer: BoxNone idle pass-through, high z_index, and DISPOSING parent guards" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let cursors = @widgets.CursorRegistry::new()

  let root_scope = rt.create_scope()
  let vp = @locus.Rect::new(0.0, 0.0, 800.0, 600.0)

  // Underlying control at z_index = 0
  let base_btn = scene.create_node(
    visual=@locus.NodeVisual::from_box(
      @locus.BoxVisual::solid(@locus.Color::from_rgb8(90, 120, 200)),
    ),
    rect=@locus.Rect::new(50.0, 50.0, 120.0, 40.0),
    z_index=0,
    scope=root_scope,
  )
  ignore(scene.append_child(scene.root(), base_btn))
  let mut base_clicks : Int32 = 0
  ignore(
    router.on(
      base_btn,
      @locus.PointerEventKind::Down,
      _ => base_clicks = base_clicks + 1,
      scope=root_scope,
    ),
  )

  let layer = @widgets.OverlayLayer::try_new(
    rt,
    scene,
    router,
    owner=root_scope,
    viewport=vp,
    cursors~,
  ).unwrap()
  assert_true(layer.base_z_index() >= 10_000)
  assert_eq(
    scene.visual(layer.root_scene()).map(v => v.pointer_events()),
    Some(@locus.PointerEvents::BoxNone),
  )

  // Idle OverlayLayer must never intercept hits on underlying controls.
  let hit_res = router.dispatch(
    scene,
    @locus.PointerInput::down(@locus.Vec2::new(80.0, 70.0)),
  )
  assert_eq(hit_res.target(), Some(base_btn))
  assert_eq(base_clicks, 1)

  // Disposed parent scope guard for OverlayLayer, Popover, ContextMenu, Tooltip.
  let dead_scope = rt.create_scope()
  dead_scope.dispose()
  assert_true(
    @widgets.OverlayLayer::try_new(
      rt,
      scene,
      router,
      owner=dead_scope,
      viewport=vp,
    )
    is Err(@widgets.WidgetError::ParentScopeDisposed),
  )
  assert_true(
    @widgets.Popover::try_new(
      layer,
      owner=dead_scope,
      config=@widgets.PopoverConfig::new(width=120.0, height=80.0),
    )
    is Err(@widgets.WidgetError::ParentScopeDisposed),
  )
  assert_true(
    @widgets.ContextMenu::try_new(layer, owner=dead_scope)
    is Err(@widgets.WidgetError::ParentScopeDisposed),
  )
  assert_true(
    @widgets.Tooltip::try_new(layer, owner=dead_scope)
    is Err(@widgets.WidgetError::ParentScopeDisposed),
  )

  // DISPOSING parent scope guard: attempting construction inside on_cleanup must fail cleanly.
  let disposing_scope = rt.create_scope()
  let mut rejected_layer = false
  let mut rejected_popover = false
  let mut rejected_menu = false
  let mut rejected_tooltip = false
  disposing_scope.on_cleanup(() => {
    rejected_layer = @widgets.OverlayLayer::try_new(
        rt,
        scene,
        router,
        owner=disposing_scope,
        viewport=vp,
      )
      is Err(@widgets.WidgetError::ParentScopeDisposed)
    rejected_popover = @widgets.Popover::try_new(
        layer,
        owner=disposing_scope,
        config=@widgets.PopoverConfig::new(width=100.0, height=60.0),
      )
      is Err(@widgets.WidgetError::ParentScopeDisposed)
    rejected_menu = @widgets.ContextMenu::try_new(layer, owner=disposing_scope)
      is Err(@widgets.WidgetError::ParentScopeDisposed)
    rejected_tooltip = @widgets.Tooltip::try_new(layer, owner=disposing_scope)
      is Err(@widgets.WidgetError::ParentScopeDisposed)
  })
  disposing_scope.dispose()
  assert_true(rejected_layer)
  assert_true(rejected_popover)
  assert_true(rejected_menu)
  assert_true(rejected_tooltip)

  // Disposing layer rejects new widgets even when owner is still live.
  layer.dispose()
  assert_true(layer.is_disposed())
  assert_true(
    @widgets.Popover::try_new(
      layer,
      owner=root_scope,
      config=@widgets.PopoverConfig::new(width=100.0, height=60.0),
    )
    is Err(@widgets.WidgetError::ParentScopeDisposed),
  )
  assert_true(
    @widgets.ContextMenu::try_new(layer, owner=root_scope)
    is Err(@widgets.WidgetError::ParentScopeDisposed),
  )
  assert_true(
    @widgets.Tooltip::try_new(layer, owner=root_scope)
    is Err(@widgets.WidgetError::ParentScopeDisposed),
  )

  root_scope.dispose()
  router.dispose()
  scene.dispose()
  assert_all_widgets_clean(rt, layout, scene, router, cursors)
}

///|
test "ContextMenu DismissScrim: bottom-right flip, inkless zero-fullscreen-damage scrim, hover/select/disabled, and outside click blocking" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let cursors = @widgets.CursorRegistry::new()

  let root_scope = rt.create_scope()
  let vp = @locus.Rect::new(0.0, 0.0, 800.0, 600.0)

  // Full canvas target & an underlying button to prove DismissScrim blocks clicks.
  let canvas = scene.create_node(
    visual=@locus.NodeVisual::from_box(
      @locus.BoxVisual::solid(@locus.Color::from_rgb8(240, 242, 245)),
    ),
    rect=vp,
    z_index=0,
    scope=root_scope,
  )
  ignore(scene.append_child(scene.root(), canvas))

  let under_btn = scene.create_node(
    visual=@locus.NodeVisual::from_box(
      @locus.BoxVisual::solid(@locus.Color::from_rgb8(80, 130, 220)),
    ),
    rect=@locus.Rect::new(40.0, 40.0, 140.0, 40.0),
    z_index=1,
    scope=root_scope,
  )
  ignore(scene.append_child(scene.root(), under_btn))
  ignore(
    cursors.set_cursor(under_btn, @wire.CursorKind::IBeam, scope=root_scope),
  )
  let mut under_btn_clicks : Int32 = 0
  ignore(
    router.on(
      under_btn,
      @locus.PointerEventKind::Down,
      _ => under_btn_clicks = under_btn_clicks + 1,
      scope=root_scope,
    ),
  )

  let layer = @widgets.OverlayLayer::try_new(
    rt,
    scene,
    router,
    owner=root_scope,
    viewport=vp,
    cursors~,
  ).unwrap()

  let selected : Array[String] = []
  let closed_reasons : Array[@widgets.OverlayDismissReason] = []
  let menu = @widgets.ContextMenu::try_new(
    layer,
    owner=root_scope,
    config=@widgets.ContextMenuConfig::new(
      width=180.0,
      item_height=28.0,
      separator_height=9.0,
      padding_x=4.0,
      padding_y=4.0,
      viewport_padding=4.0,
      backdrop=@widgets.BackdropPolicy::DismissScrim,
    ),
    on_select=Some(id => selected.push(id)),
    on_close=Some(reason => closed_reasons.push(reason)),
  ).unwrap()

  let sample_items = [
    @widgets.ContextMenuItem::action("copy", "Copy"),
    @widgets.ContextMenuItem::action("cut", "Cut", disabled=true),
    @widgets.ContextMenuItem::separator(),
    @widgets.ContextMenuItem::action("paste", "Paste"),
  ]
  ignore(menu.bind_right_click_trigger(canvas, _ => sample_items))

  // Establish clean baseline frame before opening menu.
  ignore(scene.flush_frame(viewport=vp))

  // Right-click near bottom-right corner (785, 585): menu must flip to TopEnd!
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(
        @locus.Vec2::new(785.0, 585.0),
        button=@locus.MouseButton::Right,
      ),
    ),
  )
  assert_true(menu.is_open())
  assert_eq(menu.current_placement(), Some(@widgets.OverlayPlacement::TopEnd))
  let mrect = menu.current_rect().unwrap()
  assert_overlay_rect_inside_viewport(mrect, vp)
  // Flipped to top-left of click point: max_x == 785, max_y == 585.
  assert_eq(mrect.max_x(), 785.0)
  assert_eq(mrect.max_y(), 585.0)
  // Total height = 4 + 28 + 28 + 9 + 28 + 4 = 101.0
  assert_eq(mrect.height(), 101.0)

  // Verify DismissScrim is an inkless box (`local_ink_bounds == Rect::empty()`),
  // producing ZERO full-screen damage and ZERO full-viewport render ops.
  let scrim_id = menu.scrim_scene().unwrap()
  let scrim_vis = scene.visual(scrim_id).unwrap()
  assert_eq(scrim_vis.pointer_events(), @locus.PointerEvents::Auto)
  assert_true(scrim_vis.local_ink_bounds(vp.size()).is_empty())

  let open_damage = scene.flush_frame(viewport=vp)
  assert_true(!open_damage.is_empty())
  let mut total_damage_area = 0.0
  for i = 0; i < open_damage.length(); i = i + 1 {
    total_damage_area = total_damage_area + open_damage[i].area()
  }
  // Full viewport is 480_000 px^2; panel is ~180*101 = 18_180 px^2 (+1px stroke).
  // Inkless scrim MUST NOT cause a full-screen 480_000 px^2 repaint!
  assert_true(total_damage_area < 30_000.0)
  let open_frame = @locus.build_display_list(scene, open_damage)
  assert_true(open_frame.is_stack_balanced())
  // Verify scrim produced no full-viewport 800x600 DrawRectFill/DrawRectStroke
  // (canvas itself is clipped to small panel damage, and scrim has Paint::None).
  let ops = open_frame.ops()
  let mut saw_none_paint = false
  for i = 0; i < ops.length(); i = i + 1 {
    match ops[i] {
      DrawRectFill(_, @locus.Paint::None)
      | DrawRoundedRectFill(_, @locus.Paint::None) => saw_none_paint = true
      _ => ()
    }
  }
  assert_false(saw_none_paint)

  // Hovering "copy" updates hovered_item_id and resolves PointingHand cursor.
  let copy_node = menu.item_scene("copy").unwrap()
  let copy_world = @widgets.anchor_world_rect(scene, copy_node).unwrap()
  ignore(
    router.dispatch(scene, @locus.PointerInput::move_to(copy_world.center())),
  )
  assert_eq(menu.hovered_item_id(), Some("copy"))
  assert_eq(
    cursors.resolve_cursor(router, scene),
    @wire.CursorKind::PointingHand,
  )

  // Clicking disabled item "cut" increments disabled_click_count and keeps menu OPEN.
  let cut_node = menu.item_scene("cut").unwrap()
  let cut_world = @widgets.anchor_world_rect(scene, cut_node).unwrap()
  ignore(router.dispatch(scene, @locus.PointerInput::down(cut_world.center())))
  assert_true(menu.is_open())
  assert_eq(menu.stats().disabled_click_count, 1)
  assert_eq(selected.length(), 0)
  assert_eq(cursors.resolve_cursor(router, scene), @wire.CursorKind::Arrow)

  // Clicking over separator hits panel_scene and keeps menu OPEN.
  let sep_y = mrect.y() + 4.0 + 28.0 + 28.0 + 4.5
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(@locus.Vec2::new(mrect.x() + 50.0, sep_y)),
    ),
  )
  assert_true(menu.is_open())

  // Clicking directly on underlying button (60, 60) while menu is open:
  // DismissScrim intercepts click, closes menu, and blocks underlying button!
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(@locus.Vec2::new(60.0, 60.0)),
    ),
  )
  assert_false(menu.is_open())
  assert_eq(under_btn_clicks, 0)
  assert_eq(menu.stats().outside_dismiss_count, 1)
  assert_eq(closed_reasons, [@widgets.OverlayDismissReason::OutsideClick])
  // Hover immediately synced to live underlying button (not stale dead scrim!).
  assert_eq(router.hover_target(0), Some(under_btn))
  assert_eq(cursors.resolve_cursor(router, scene), @wire.CursorKind::IBeam)

  // Closing damage is also strictly bounded to old panel area (no full-screen damage).
  let close_damage = scene.flush_frame(viewport=vp)
  let mut close_area = 0.0
  for i = 0; i < close_damage.length(); i = i + 1 {
    close_area = close_area + close_damage[i].area()
  }
  assert_true(close_area < 30_000.0)

  // Reopen twice in a row (verifying clean replacement), then select "paste".
  ignore(menu.open_at_point(@locus.Vec2::new(100.0, 100.0), sample_items))
  let first_panel = menu.panel_scene().unwrap()
  ignore(menu.open_at_point(@locus.Vec2::new(200.0, 120.0), sample_items))
  let second_panel = menu.panel_scene().unwrap()
  assert_true(first_panel != second_panel)
  assert_false(scene.contains(first_panel))
  assert_true(scene.contains(second_panel))

  let paste_node = menu.item_scene("paste").unwrap()
  let paste_world = @widgets.anchor_world_rect(scene, paste_node).unwrap()
  ignore(
    router.dispatch(scene, @locus.PointerInput::down(paste_world.center())),
  )
  assert_false(menu.is_open())
  assert_eq(selected, ["paste"])
  assert_eq(menu.last_selected_id(), Some("paste"))
  assert_eq(closed_reasons, [
    @widgets.OverlayDismissReason::OutsideClick,
    @widgets.OverlayDismissReason::Reopened,
    @widgets.OverlayDismissReason::ItemSelected,
  ])

  root_scope.dispose()
  router.dispose()
  scene.dispose()
  assert_all_widgets_clean(rt, layout, scene, router, cursors)
}

///|
test "Popover & ContextMenu PassThroughBoxNone: BoxNone scrim passes outside clicks through while dismissing, internal clicks never dismiss" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let cursors = @widgets.CursorRegistry::new()

  let root_scope = rt.create_scope()
  let vp = @locus.Rect::new(0.0, 0.0, 800.0, 600.0)

  let trigger_btn = scene.create_node(
    visual=@locus.NodeVisual::from_box(
      @locus.BoxVisual::solid(@locus.Color::from_rgb8(100, 140, 210)),
    ),
    rect=@locus.Rect::new(40.0, 40.0, 100.0, 32.0),
    z_index=0,
    scope=root_scope,
  )
  ignore(scene.append_child(scene.root(), trigger_btn))

  let outside_btn = scene.create_node(
    visual=@locus.NodeVisual::from_box(
      @locus.BoxVisual::solid(@locus.Color::from_rgb8(120, 190, 130)),
    ),
    rect=@locus.Rect::new(500.0, 40.0, 120.0, 40.0),
    z_index=0,
    scope=root_scope,
  )
  ignore(scene.append_child(scene.root(), outside_btn))
  let mut outside_clicks : Int32 = 0
  ignore(
    router.on(
      outside_btn,
      @locus.PointerEventKind::Down,
      _ => outside_clicks = outside_clicks + 1,
      scope=root_scope,
    ),
  )

  let layer = @widgets.OverlayLayer::try_new(
    rt,
    scene,
    router,
    owner=root_scope,
    viewport=vp,
    cursors~,
  ).unwrap()

  let mut inner_btn_clicks : Int32 = 0
  let mut self_removing_clicks : Int32 = 0
  let pop_reasons : Array[@widgets.OverlayDismissReason] = []
  let popover = @widgets.Popover::try_new(
    layer,
    owner=root_scope,
    config=@widgets.PopoverConfig::new(
      width=200.0,
      height=120.0,
      placement=@widgets.OverlayPlacement::BottomStart,
      offset=6.0,
      padding=4.0,
      backdrop=@widgets.BackdropPolicy::PassThroughBoxNone,
    ),
    on_close=Some(r => pop_reasons.push(r)),
  ).unwrap()

  let inner_btn_ref : Ref[@locus.SceneNodeId?] = Ref(None)
  let self_rm_ref : Ref[@locus.SceneNodeId?] = Ref(None)
  let mount_fn = (
    open_scope : @delta.OwnerScope,
    panel : @locus.SceneNodeId,
    _rect : @locus.Rect,
  ) => {
    let ib = scene.create_node(
      visual=@locus.NodeVisual::from_box(
        @locus.BoxVisual::solid(@locus.Color::from_rgb8(210, 220, 240)),
      ),
      rect=@locus.Rect::new(10.0, 10.0, 80.0, 30.0),
      scope=open_scope,
    )
    ignore(scene.append_child(panel, ib))
    ignore(
      router.on(
        ib,
        @locus.PointerEventKind::Down,
        _ => inner_btn_clicks = inner_btn_clicks + 1,
        scope=open_scope,
      ),
    )
    inner_btn_ref.val = Some(ib)

    // Child button that removes itself during its own Down handler!
    let srm = scene.create_node(
      visual=@locus.NodeVisual::from_box(
        @locus.BoxVisual::solid(@locus.Color::from_rgb8(240, 210, 210)),
      ),
      rect=@locus.Rect::new(100.0, 10.0, 80.0, 30.0),
      scope=open_scope,
    )
    ignore(scene.append_child(panel, srm))
    ignore(
      router.on(
        srm,
        @locus.PointerEventKind::Down,
        _ => {
          self_removing_clicks = self_removing_clicks + 1
          ignore(scene.remove_node(srm))
        },
        scope=open_scope,
      ),
    )
    self_rm_ref.val = Some(srm)
  }

  ignore(popover.bind_trigger(trigger_btn, toggle=true, mount_content=mount_fn))

  // 1. Click trigger_btn: opens popover and opening Down does NOT immediately dismiss it!
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(@locus.Vec2::new(80.0, 56.0)),
    ),
  )
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::up(@locus.Vec2::new(80.0, 56.0)),
    ),
  )
  assert_true(popover.is_open())
  let scrim = popover.scrim_scene().unwrap()
  assert_eq(
    scene.visual(scrim).map(v => v.pointer_events()),
    Some(@locus.PointerEvents::BoxNone),
  )
  assert_eq(
    popover.current_rect(),
    Some(@locus.Rect::new(40.0, 78.0, 200.0, 120.0)),
  )

  // 2. Click inside popover on inner_btn: fires inner handler & stays OPEN!
  let ib_world = @widgets.anchor_world_rect(scene, inner_btn_ref.val.unwrap()).unwrap()
  ignore(router.dispatch(scene, @locus.PointerInput::down(ib_world.center())))
  assert_eq(inner_btn_clicks, 1)
  assert_true(popover.is_open())

  // 3. Click self-removing button inside popover: fires handler & STILL stays OPEN!
  let srm_world = @widgets.anchor_world_rect(scene, self_rm_ref.val.unwrap()).unwrap()
  ignore(router.dispatch(scene, @locus.PointerInput::down(srm_world.center())))
  assert_eq(self_removing_clicks, 1)
  assert_true(popover.is_open())

  // 4. Resize viewport while open updates scrim rect; reposition updates panel rect.
  layer.set_viewport(@locus.Rect::new(0.0, 0.0, 640.0, 480.0))
  assert_eq(scene.rect(scrim), Some(@locus.Rect::new(0.0, 0.0, 640.0, 480.0)))
  ignore(popover.reposition(@locus.Rect::new(600.0, 440.0, 20.0, 20.0)))
  let rep_rect = popover.current_rect().unwrap()
  assert_overlay_rect_inside_viewport(
    rep_rect,
    @locus.Rect::new(0.0, 0.0, 640.0, 480.0),
  )

  // 5. Click outside_btn: passes through BoxNone scrim to outside_btn AND dismisses popover!
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(@locus.Vec2::new(550.0, 60.0)),
    ),
  )
  assert_eq(outside_clicks, 1)
  assert_false(popover.is_open())
  assert_eq(popover.stats().outside_dismiss_count, 1)
  assert_eq(pop_reasons, [@widgets.OverlayDismissReason::OutsideClick])

  // 6. ContextMenu with PassThroughBoxNone:
  //    - right-click trigger opens & stays open;
  //    - clicking enabled item selects & closes once (ItemSelected, NOT OutsideClick);
  //    - reopening & clicking outside_btn passes click through AND closes (OutsideClick).
  layer.set_viewport(vp)
  let menu_selected : Array[String] = []
  let menu_reasons : Array[@widgets.OverlayDismissReason] = []
  let pt_menu = @widgets.ContextMenu::try_new(
    layer,
    owner=root_scope,
    config=@widgets.ContextMenuConfig::new(
      width=160.0,
      backdrop=@widgets.BackdropPolicy::PassThroughBoxNone,
    ),
    on_select=Some(id => menu_selected.push(id)),
    on_close=Some(r => menu_reasons.push(r)),
  ).unwrap()
  let items = [@widgets.ContextMenuItem::action("inspect", "Inspect")]
  ignore(pt_menu.bind_right_click_trigger(trigger_btn, _ => items))

  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(
        @locus.Vec2::new(60.0, 56.0),
        button=@locus.MouseButton::Right,
      ),
    ),
  )
  assert_true(pt_menu.is_open())
  let inspect_world = @widgets.anchor_world_rect(
    scene,
    pt_menu.item_scene("inspect").unwrap(),
  ).unwrap()
  ignore(
    router.dispatch(scene, @locus.PointerInput::down(inspect_world.center())),
  )
  assert_false(pt_menu.is_open())
  assert_eq(menu_selected, ["inspect"])
  assert_eq(pt_menu.stats().outside_dismiss_count, 0)
  assert_eq(menu_reasons, [@widgets.OverlayDismissReason::ItemSelected])

  // Reopen via right-click, then click outside_btn -> pass-through + dismiss!
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(
        @locus.Vec2::new(60.0, 56.0),
        button=@locus.MouseButton::Right,
      ),
    ),
  )
  assert_true(pt_menu.is_open())
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(@locus.Vec2::new(550.0, 60.0)),
    ),
  )
  assert_eq(outside_clicks, 2)
  assert_false(pt_menu.is_open())
  assert_eq(pt_menu.stats().outside_dismiss_count, 1)
  assert_eq(menu_reasons, [
    @widgets.OverlayDismissReason::ItemSelected,
    @widgets.OverlayDismissReason::OutsideClick,
  ])

  root_scope.dispose()
  router.dispose()
  scene.dispose()
  assert_all_widgets_clean(rt, layout, scene, router, cursors)
}

///|
test "Popover & OverlayLayer anchored inside ScrollView via local_to_world_rect (with W_children scroll offset and translated parent)" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let cursors = @widgets.CursorRegistry::new()

  let root_scope = rt.create_scope()
  let vp = @locus.Rect::new(0.0, 0.0, 800.0, 600.0)

  // Place ScrollView inside a translated wrapper at (100, 60).
  let wrapper = scene.create_node(
    visual=@locus.NodeVisual::container(),
    rect=@locus.Rect::new(100.0, 60.0, 500.0, 400.0),
    scope=root_scope,
  )
  ignore(scene.append_child(scene.root(), wrapper))

  let sv = @widgets.ScrollView::try_new(
    rt,
    layout,
    scene,
    router,
    owner=root_scope,
    config=@widgets.ScrollViewConfig::new(
      viewport_width=500.0,
      viewport_height=400.0,
      content_width=Some(500.0),
      content_height=Some(1600.0),
    ),
    parent_scene=wrapper,
    cursors~,
  ).unwrap()

  // Anchor button at local (40, 320, 120, 32) inside ScrollView content_scene.
  let anchor_btn = scene.create_node(
    visual=@locus.NodeVisual::from_box(
      @locus.BoxVisual::solid(@locus.Color::from_rgb8(90, 150, 220)),
    ),
    rect=@locus.Rect::new(40.0, 320.0, 120.0, 32.0),
    scope=root_scope,
  )
  ignore(scene.append_child(sv.content_scene(), anchor_btn))

  // Scroll down by 200px (do NOT call scene.flush_frame; live local_to_world_rect must work!).
  ignore(sv.set_scroll_offset(0.0, 200.0))
  // World position of anchor_btn:
  // x = 100 (wrapper) + 40 = 140
  // y = 60 (wrapper) + 320 - 200 (W_children scroll) = 180
  let expected_anchor = @locus.Rect::new(140.0, 180.0, 120.0, 32.0)
  assert_eq(
    @widgets.anchor_world_rect(scene, anchor_btn),
    Some(expected_anchor),
  )

  let layer = @widgets.OverlayLayer::try_new(
    rt,
    scene,
    router,
    owner=root_scope,
    viewport=vp,
    cursors~,
  ).unwrap()
  let pop = @widgets.Popover::try_new(
    layer,
    owner=root_scope,
    config=@widgets.PopoverConfig::new(
      width=180.0,
      height=140.0,
      placement=@widgets.OverlayPlacement::BottomStart,
      offset=4.0,
      padding=4.0,
    ),
  ).unwrap()

  let placed = pop.open_for_node(anchor_btn).unwrap()
  assert_eq(placed.resolved_placement, @widgets.OverlayPlacement::BottomStart)
  // Below anchor: y = 180 + 32 + 4 = 216.
  assert_eq(placed.rect, @locus.Rect::new(140.0, 216.0, 180.0, 140.0))
  assert_overlay_rect_inside_viewport(placed.rect, vp)

  // Move anchor near bottom edge (scroll back so y = 60 + 480 = 540): must flip to TopStart!
  ignore(sv.set_scroll_offset(0.0, 0.0))
  ignore(scene.set_rect(anchor_btn, @locus.Rect::new(40.0, 480.0, 120.0, 32.0)))
  let flipped = pop.open_for_node(anchor_btn).unwrap()
  assert_eq(flipped.resolved_placement, @widgets.OverlayPlacement::TopStart)
  assert_true(flipped.flipped_main)
  // World anchor y = 60 + 480 = 540 -> flipped above: y = 540 - 4 - 140 = 396.
  assert_eq(flipped.rect, @locus.Rect::new(140.0, 396.0, 180.0, 140.0))
  assert_overlay_rect_inside_viewport(flipped.rect, vp)

  root_scope.dispose()
  router.dispose()
  scene.dispose()
  assert_all_widgets_clean(rt, layout, scene, router, cursors)
}

///|
test "Tooltip deterministic clock: delay, edge flip, PointerEvents::None, and all cancel/teardown paths" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let cursors = @widgets.CursorRegistry::new()

  let root_scope = rt.create_scope()
  let vp = @locus.Rect::new(0.0, 0.0, 800.0, 600.0)

  let layer = @widgets.OverlayLayer::try_new(
    rt,
    scene,
    router,
    owner=root_scope,
    viewport=vp,
    cursors~,
  ).unwrap()

  // Trigger 1: near top edge so TopCenter flips to BottomCenter.
  let top_btn = scene.create_node(
    visual=@locus.NodeVisual::from_box(
      @locus.BoxVisual::solid(@locus.Color::from_rgb8(100, 140, 200)),
    ),
    rect=@locus.Rect::new(350.0, 6.0, 100.0, 26.0),
    scope=root_scope,
  )
  ignore(scene.append_child(scene.root(), top_btn))

  // Trigger 2: in an independent disposable child scope.
  let trig2_scope = rt.try_create_child_scope(owner=root_scope).unwrap()
  let mid_btn = scene.create_node(
    visual=@locus.NodeVisual::from_box(
      @locus.BoxVisual::solid(@locus.Color::from_rgb8(100, 180, 140)),
    ),
    rect=@locus.Rect::new(200.0, 260.0, 120.0, 32.0),
    scope=trig2_scope,
  )
  ignore(scene.append_child(scene.root(), mid_btn))

  let clock_ms = Ref(1000L)
  let opened_texts : Array[String] = []
  let cancel_reasons : Array[@widgets.TooltipCancelReason] = []
  let tip = @widgets.Tooltip::try_new(
    layer,
    owner=root_scope,
    config=@widgets.TooltipConfig::new(
      delay_ms=500L,
      width=160.0,
      height=28.0,
      placement=@widgets.OverlayPlacement::TopCenter,
      offset=6.0,
      padding=4.0,
    ),
    clock=Some(() => clock_ms.val),
    on_open=Some((txt, _, _) => opened_texts.push(txt)),
    on_close=Some(r => cancel_reasons.push(r)),
  ).unwrap()

  assert_true(tip.bind_trigger(top_btn, text="Top action"))
  assert_true(tip.bind_trigger(mid_btn, text="Mid action", scope=trig2_scope))

  // 1. Hover top_btn at t=1000 -> PendingOpen(1500), popup not mounted yet.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(400.0, 18.0)),
    ),
  )
  assert_eq(tip.phase(), @widgets.TooltipPhase::PendingOpen(deadline_ms=1500L))
  assert_true(tip.is_pending())
  assert_false(tip.is_open())
  assert_eq(tip.popup_scene(), None)

  // Tick before deadline (including backward tick): must stay PendingOpen, not mounted.
  clock_ms.val = 900L
  assert_eq(
    tip.tick(900L),
    @widgets.TooltipPhase::PendingOpen(deadline_ms=1500L),
  )
  clock_ms.val = 1499L
  assert_eq(
    tip.tick(1499L),
    @widgets.TooltipPhase::PendingOpen(deadline_ms=1500L),
  )
  assert_eq(tip.popup_scene(), None)

  // Tick at exact deadline: opens flipped to BottomCenter with PointerEvents::None!
  clock_ms.val = 1500L
  assert_eq(tip.tick(1500L), @widgets.TooltipPhase::Open)
  assert_true(tip.is_open())
  assert_eq(tip.active_text(), Some("Top action"))
  assert_eq(
    tip.current_placement(),
    Some(@widgets.OverlayPlacement::BottomCenter),
  )
  let trect = tip.current_rect().unwrap()
  assert_overlay_rect_inside_viewport(trect, vp)
  // Below top_btn: y = 6 + 26 + 6 = 38.
  assert_eq(trect.y(), 38.0)
  let popup_id = tip.popup_scene().unwrap()
  assert_eq(
    scene.visual(popup_id).map(v => v.pointer_events()),
    Some(@locus.PointerEvents::None),
  )
  // Hit-testing over the tooltip popup never hits the tooltip itself.
  assert_eq(@locus.hit_test(scene, trect.center()), None)

  // 2. Leave cancels Open tooltip immediately and removes popup node.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(10.0, 10.0)),
    ),
  )
  assert_eq(tip.phase(), @widgets.TooltipPhase::Hidden)
  assert_eq(tip.popup_scene(), None)
  assert_false(scene.contains(popup_id))

  // 3. Leave while PendingOpen cancels before deadline; ticking past deadline stays Hidden!
  clock_ms.val = 2000L
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(400.0, 18.0)),
    ),
  )
  assert_eq(tip.phase(), @widgets.TooltipPhase::PendingOpen(deadline_ms=2500L))
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(10.0, 10.0)),
    ),
  )
  assert_eq(tip.phase(), @widgets.TooltipPhase::Hidden)
  assert_eq(tip.tick(3000L), @widgets.TooltipPhase::Hidden)
  assert_eq(tip.popup_scene(), None)

  // 4. Down cancels PendingOpen AND cancels Open.
  clock_ms.val = 3000L
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(400.0, 18.0)),
    ),
  )
  assert_true(tip.is_pending())
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(@locus.Vec2::new(400.0, 18.0)),
    ),
  )
  assert_eq(tip.phase(), @widgets.TooltipPhase::Hidden)
  assert_eq(tip.tick(4000L), @widgets.TooltipPhase::Hidden)

  // 5. pointer_leave_viewport cancels Open tooltip.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(10.0, 10.0)),
    ),
  )
  clock_ms.val = 4000L
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(400.0, 18.0)),
    ),
  )
  assert_eq(tip.tick(4500L), @widgets.TooltipPhase::Open)
  ignore(router.pointer_leave_viewport(scene, 0))
  assert_eq(tip.phase(), @widgets.TooltipPhase::Hidden)

  // 6. Cancel event cancels PendingOpen.
  clock_ms.val = 5000L
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(400.0, 18.0)),
    ),
  )
  assert_true(tip.is_pending())
  ignore(router.dispatch(scene, @locus.PointerInput::cancel()))
  assert_eq(tip.phase(), @widgets.TooltipPhase::Hidden)

  // 7. Trigger scope disposal while Open immediately cancels and cleans popup node.
  clock_ms.val = 6000L
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(260.0, 276.0)),
    ),
  )
  assert_eq(tip.tick(6500L), @widgets.TooltipPhase::Open)
  let mid_popup = tip.popup_scene().unwrap()
  assert_true(scene.contains(mid_popup))
  trig2_scope.dispose()
  assert_eq(tip.phase(), @widgets.TooltipPhase::Hidden)
  assert_false(scene.contains(mid_popup))
  assert_eq(tip.tick(7500L), @widgets.TooltipPhase::Hidden)

  // 8. Hiding trigger while PendingOpen cancels on tick without opening orphan popup.
  clock_ms.val = 8000L
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(400.0, 18.0)),
    ),
  )
  assert_true(tip.is_pending())
  ignore(scene.set_visible(top_btn, false))
  assert_eq(tip.tick(9000L), @widgets.TooltipPhase::Hidden)
  assert_eq(tip.popup_scene(), None)
  assert_eq(opened_texts.length(), 3)
  assert_true(cancel_reasons.length() >= 6)

  root_scope.dispose()
  router.dispose()
  scene.dispose()
  assert_all_widgets_clean(rt, layout, scene, router, cursors)
}

///|
test "Tooltip inside ScrollView: stationary wheel scroll moving trigger away cancels PendingOpen; zero-delay tooltip opens immediately" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let cursors = @widgets.CursorRegistry::new()

  let root_scope = rt.create_scope()
  let vp = @locus.Rect::new(0.0, 0.0, 800.0, 600.0)

  let sv = @widgets.ScrollView::try_new(
    rt,
    layout,
    scene,
    router,
    owner=root_scope,
    config=@widgets.ScrollViewConfig::new(
      viewport_width=400.0,
      viewport_height=300.0,
      content_width=Some(400.0),
      content_height=Some(1200.0),
    ),
    cursors~,
  ).unwrap()

  let row_btn = scene.create_node(
    visual=@locus.NodeVisual::from_box(
      @locus.BoxVisual::solid(@locus.Color::from_rgb8(120, 150, 210)),
    ),
    rect=@locus.Rect::new(20.0, 40.0, 180.0, 30.0),
    scope=root_scope,
  )
  ignore(scene.append_child(sv.content_scene(), row_btn))

  let layer = @widgets.OverlayLayer::try_new(
    rt,
    scene,
    router,
    owner=root_scope,
    viewport=vp,
    cursors~,
  ).unwrap()

  let tip = @widgets.Tooltip::try_new(
    layer,
    owner=root_scope,
    config=@widgets.TooltipConfig::new(delay_ms=400L),
    initial_time_ms=100L,
  ).unwrap()
  assert_true(tip.bind_trigger(row_btn, text="Row tooltip"))

  // Hover row_btn at (80, 55) -> PendingOpen(500).
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(80.0, 55.0)),
    ),
  )
  assert_eq(tip.phase(), @widgets.TooltipPhase::PendingOpen(deadline_ms=500L))

  // Stationary wheel scroll moves row_btn out from under (80, 55) -> ScrollView::sync_hover
  // emits Leave on row_btn -> Tooltip immediately cancels!
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::wheel(@locus.Vec2::new(80.0, 55.0), 0.0, 120.0),
    ),
  )
  assert_eq(tip.phase(), @widgets.TooltipPhase::Hidden)
  assert_eq(tip.tick(1000L), @widgets.TooltipPhase::Hidden)

  // Zero-delay tooltip opens immediately on Enter and cleans up when layer disposes first.
  let instant_tip = @widgets.Tooltip::try_new(
    layer,
    owner=root_scope,
    config=@widgets.TooltipConfig::new(delay_ms=0L),
  ).unwrap()
  let other_btn = scene.create_node(
    visual=@locus.NodeVisual::from_box(
      @locus.BoxVisual::solid(@locus.Color::from_rgb8(160, 160, 180)),
    ),
    rect=@locus.Rect::new(500.0, 200.0, 100.0, 30.0),
    scope=root_scope,
  )
  ignore(scene.append_child(scene.root(), other_btn))
  assert_true(instant_tip.bind_trigger(other_btn, text="Instant"))
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(550.0, 215.0)),
    ),
  )
  assert_eq(instant_tip.phase(), @widgets.TooltipPhase::Open)
  assert_true(instant_tip.popup_scene() is Some(_))

  // Disposing layer BEFORE root_scope cleanly tears down both tooltips and popup nodes.
  layer.dispose()
  assert_true(instant_tip.is_disposed())
  assert_eq(instant_tip.phase(), @widgets.TooltipPhase::Hidden)
  assert_true(tip.is_disposed())

  root_scope.dispose()
  router.dispose()
  scene.dispose()
  assert_all_widgets_clean(rt, layout, scene, router, cursors)
}

///|
test "Overlays adversarial: translated OverlayLayer parent, stacked overlays, dual-lifetime trigger cleanup, and multi-pointer Tooltip stability" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let cursors = @widgets.CursorRegistry::new()

  let root_scope = rt.create_scope()
  let vp = @locus.Rect::new(0.0, 0.0, 800.0, 600.0)

  // Mount OverlayLayer inside a translated parent at (100, 50): world rects must still match exact viewport coordinates.
  let translated_parent = scene.create_node(
    visual=@locus.NodeVisual::container(
      pointer_events=@locus.PointerEvents::BoxNone,
    ),
    rect=@locus.Rect::new(100.0, 50.0, 800.0, 600.0),
    z_index=10_000,
    scope=root_scope,
  )
  ignore(scene.append_child(scene.root(), translated_parent))

  let layer = @widgets.OverlayLayer::try_new(
    rt,
    scene,
    router,
    owner=root_scope,
    viewport=vp,
    parent_scene=translated_parent,
    cursors~,
  ).unwrap()

  // Stacked overlays: Popover (DismissScrim) + ContextMenu (DismissScrim) on top.
  let pop = @widgets.Popover::try_new(
    layer,
    owner=root_scope,
    config=@widgets.PopoverConfig::new(
      width=220.0,
      height=140.0,
      backdrop=@widgets.BackdropPolicy::DismissScrim,
    ),
  ).unwrap()
  let menu = @widgets.ContextMenu::try_new(
    layer,
    owner=root_scope,
    config=@widgets.ContextMenuConfig::new(
      width=150.0,
      backdrop=@widgets.BackdropPolicy::DismissScrim,
    ),
  ).unwrap()

  let pop_placed = pop
    .open_at_anchor(@locus.Rect::new(200.0, 150.0, 40.0, 24.0))
    .unwrap()
  let pop_panel = pop.panel_scene().unwrap()
  assert_eq(@widgets.anchor_world_rect(scene, pop_panel), Some(pop_placed.rect))
  let pop_scrim = pop.scrim_scene().unwrap()
  assert_eq(@widgets.anchor_world_rect(scene, pop_scrim), Some(vp))

  ignore(
    menu.open_at_point(@locus.Vec2::new(780.0, 580.0), [
      @widgets.ContextMenuItem::action("a", "A"),
    ]),
  )
  let menu_panel = menu.panel_scene().unwrap()
  assert_eq(@widgets.anchor_world_rect(scene, menu_panel), menu.current_rect())

  // Clicking outside ContextMenu dismisses ONLY the top ContextMenu; Popover underneath stays OPEN!
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(@locus.Vec2::new(250.0, 220.0)),
    ),
  )
  assert_false(menu.is_open())
  assert_true(pop.is_open())

  // Next outside click dismisses Popover.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(@locus.Vec2::new(10.0, 10.0)),
    ),
  )
  assert_false(pop.is_open())

  // Dual-lifetime trigger binding: disposing widget BEFORE external trigger_scope
  // immediately removes all listeners from router!
  let trig_scope = rt.try_create_child_scope(owner=root_scope).unwrap()
  let trig_node = scene.create_node(
    visual=@locus.NodeVisual::from_box(
      @locus.BoxVisual::solid(@locus.Color::from_rgb8(100, 120, 160)),
    ),
    rect=@locus.Rect::new(300.0, 300.0, 100.0, 30.0),
    scope=trig_scope,
  )
  ignore(scene.append_child(scene.root(), trig_node))

  let temp_scope = rt.try_create_child_scope(owner=root_scope).unwrap()
  let temp_pop = @widgets.Popover::try_new(
    layer,
    owner=temp_scope,
    config=@widgets.PopoverConfig::new(width=100.0, height=60.0),
  ).unwrap()
  let temp_menu = @widgets.ContextMenu::try_new(layer, owner=temp_scope).unwrap()
  let temp_tip = @widgets.Tooltip::try_new(
    layer,
    owner=temp_scope,
    config=@widgets.TooltipConfig::new(delay_ms=200L),
  ).unwrap()

  ignore(temp_pop.bind_trigger(trig_node, scope=trig_scope))
  ignore(
    temp_menu.bind_right_click_trigger(
      trig_node,
      _ => [@widgets.ContextMenuItem::action("x", "X")],
      scope=trig_scope,
    ),
  )
  assert_true(temp_tip.bind_trigger(trig_node, text="Tip", scope=trig_scope))
  assert_true(router.listener_count(trig_node) > 0)

  // Disposing temp_scope while trig_scope is STILL ALIVE removes all listeners on trig_node!
  temp_scope.dispose()
  assert_eq(router.listener_count(trig_node), 0)

  // Multi-pointer Tooltip stability: pid=0 hovers and opens, pid=1 enters & leaves same trigger -> stays Open for pid=0!
  let mp_tip = @widgets.Tooltip::try_new(
    layer,
    owner=root_scope,
    config=@widgets.TooltipConfig::new(delay_ms=300L),
    initial_time_ms=100L,
  ).unwrap()
  assert_true(mp_tip.bind_trigger(trig_node, text="Stable"))
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(350.0, 315.0), pointer_id=0),
    ),
  )
  assert_eq(mp_tip.tick(400L), @widgets.TooltipPhase::Open)
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(350.0, 315.0), pointer_id=1),
    ),
  )
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(10.0, 10.0), pointer_id=1),
    ),
  )
  assert_eq(mp_tip.phase(), @widgets.TooltipPhase::Open)
  // Leaving with pid=0 closes it cleanly.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(10.0, 10.0), pointer_id=0),
    ),
  )
  assert_eq(mp_tip.phase(), @widgets.TooltipPhase::Hidden)

  root_scope.dispose()
  router.dispose()
  scene.dispose()
  assert_all_widgets_clean(rt, layout, scene, router, cursors)
}

///|
test "DEF-06 regression: negative-origin and cross-zero viewports clamp against relative span [safe_min, safe_max - out_len]" {
  let menu_size = @locus.Size::new(180.0, 120.0)

  // 1. Left secondary monitor: pure negative X viewport (-800, 0, 800, 600).
  let left_vp = @locus.Rect::new(-800.0, 0.0, 800.0, 600.0)
  let mid_left = @widgets.compute_overlay_placement(
    @locus.Rect::new(-400.0, 200.0, 40.0, 24.0),
    menu_size,
    left_vp,
    placement=@widgets.OverlayPlacement::BottomStart,
    offset=4.0,
    padding=4.0,
  )
  assert_eq(mid_left.resolved_placement, @widgets.OverlayPlacement::BottomStart)
  assert_false(mid_left.flipped_main)
  assert_false(mid_left.flipped_cross)
  assert_false(mid_left.clamped_x)
  assert_false(mid_left.clamped_y)
  assert_eq(mid_left.rect, @locus.Rect::new(-400.0, 228.0, 180.0, 120.0))
  assert_overlay_rect_inside_viewport(mid_left.rect, left_vp)

  // 2. Top-left secondary monitor: pure negative X & Y viewport (-800, -600, 800, 600).
  let tl_vp = @locus.Rect::new(-800.0, -600.0, 800.0, 600.0)
  let tl_center = @widgets.compute_overlay_placement(
    @locus.Rect::new(-500.0, -350.0, 40.0, 24.0),
    menu_size,
    tl_vp,
    placement=@widgets.OverlayPlacement::BottomStart,
    offset=4.0,
    padding=4.0,
  )
  assert_false(tl_center.clamped_x)
  assert_false(tl_center.clamped_y)
  assert_eq(tl_center.rect, @locus.Rect::new(-500.0, -322.0, 180.0, 120.0))
  assert_overlay_rect_inside_viewport(tl_center.rect, tl_vp)

  // Bottom-right corner of top-left monitor (-20, -20): flips both axes to TopEnd without clamping!
  let tl_br = @widgets.compute_overlay_placement_for_point(
    @locus.Vec2::new(-20.0, -20.0),
    menu_size,
    tl_vp,
    placement=@widgets.OverlayPlacement::BottomStart,
    offset=0.0,
    padding=4.0,
  )
  assert_eq(tl_br.resolved_placement, @widgets.OverlayPlacement::TopEnd)
  assert_true(tl_br.flipped_main)
  assert_true(tl_br.flipped_cross)
  assert_false(tl_br.clamped_x)
  assert_false(tl_br.clamped_y)
  assert_eq(tl_br.rect, @locus.Rect::new(-200.0, -140.0, 180.0, 120.0))
  assert_overlay_rect_inside_viewport(tl_br.rect, tl_vp)

  // Flush right/bottom clamp in negative-origin viewport respects safe_max - out_len (-184, -124).
  let tl_edge = @widgets.compute_overlay_placement_for_point(
    @locus.Vec2::new(-1.0, -1.0),
    menu_size,
    tl_vp,
    placement=@widgets.OverlayPlacement::BottomStart,
    offset=0.0,
    padding=4.0,
  )
  assert_eq(tl_edge.rect, @locus.Rect::new(-184.0, -124.0, 180.0, 120.0))
  assert_true(tl_edge.clamped_x)
  assert_true(tl_edge.clamped_y)
  assert_overlay_rect_inside_viewport(tl_edge.rect, tl_vp)

  // 3. Cross-zero viewport (-100, -50, 300, 200) where safe_max (196, 146) <= overlay (220, 160).
  let cross_vp = @locus.Rect::new(-100.0, -50.0, 300.0, 200.0)
  let cross_res = @widgets.compute_overlay_placement(
    @locus.Rect::new(-40.0, -34.0, 10.0, 10.0),
    @locus.Size::new(220.0, 160.0),
    cross_vp,
    placement=@widgets.OverlayPlacement::BottomStart,
    offset=4.0,
    padding=4.0,
  )
  assert_false(cross_res.clamped_x)
  assert_false(cross_res.clamped_y)
  assert_eq(cross_res.rect, @locus.Rect::new(-40.0, -20.0, 220.0, 160.0))
  assert_overlay_rect_inside_viewport(cross_res.rect, cross_vp)
}

///|
test "DEF-07 regression: Tooltip::reposition cancels with TriggerDisposed when trigger or its ancestor is hidden (Open and PendingOpen)" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let cursors = @widgets.CursorRegistry::new()

  let root_scope = rt.create_scope()
  let vp = @locus.Rect::new(0.0, 0.0, 800.0, 600.0)
  let layer = @widgets.OverlayLayer::try_new(
    rt,
    scene,
    router,
    owner=root_scope,
    viewport=vp,
    cursors~,
  ).unwrap()

  // Ancestor container -> trigger button.
  let ancestor = scene.create_node(
    visual=@locus.NodeVisual::container(),
    rect=@locus.Rect::new(100.0, 100.0, 300.0, 200.0),
    scope=root_scope,
  )
  ignore(scene.append_child(scene.root(), ancestor))
  let trigger = scene.create_node(
    visual=@locus.NodeVisual::from_box(
      @locus.BoxVisual::solid(@locus.Color::from_rgb8(90, 140, 210)),
    ),
    rect=@locus.Rect::new(20.0, 100.0, 100.0, 30.0),
    scope=root_scope,
  )
  ignore(scene.append_child(ancestor, trigger))

  let close_reasons : Array[@widgets.TooltipCancelReason] = []
  let tip = @widgets.Tooltip::try_new(
    layer,
    owner=root_scope,
    config=@widgets.TooltipConfig::new(delay_ms=200L),
    initial_time_ms=100L,
    on_close=Some(r => close_reasons.push(r)),
  ).unwrap()
  assert_true(tip.bind_trigger(trigger, text="Info"))

  // 1. Open tooltip, hide trigger directly -> reposition() must return None & cancel to Hidden!
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(160.0, 215.0)),
    ),
  )
  assert_eq(tip.tick(300L), @widgets.TooltipPhase::Open)
  let popup1 = tip.popup_scene().unwrap()
  assert_true(scene.contains(popup1))
  ignore(scene.set_visible(trigger, false))
  assert_eq(tip.reposition(), None)
  assert_eq(tip.phase(), @widgets.TooltipPhase::Hidden)
  assert_eq(tip.popup_scene(), None)
  assert_false(scene.contains(popup1))
  assert_eq(close_reasons, [@widgets.TooltipCancelReason::TriggerDisposed])

  // 2. Restore trigger, reopen tooltip, hide ANCESTOR -> reposition() must return None & cancel to Hidden!
  ignore(scene.set_visible(trigger, true))
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(10.0, 10.0)),
    ),
  )
  tip.set_time_ms(500L)
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(160.0, 215.0)),
    ),
  )
  assert_eq(tip.tick(700L), @widgets.TooltipPhase::Open)
  let popup2 = tip.popup_scene().unwrap()
  assert_true(scene.contains(popup2))
  ignore(scene.set_visible(ancestor, false))
  assert_eq(tip.reposition(), None)
  assert_eq(tip.phase(), @widgets.TooltipPhase::Hidden)
  assert_eq(tip.popup_scene(), None)
  assert_false(scene.contains(popup2))
  assert_eq(close_reasons, [
    @widgets.TooltipCancelReason::TriggerDisposed,
    @widgets.TooltipCancelReason::TriggerDisposed,
  ])

  // 3. Restore ancestor, enter PendingOpen, hide ancestor -> reposition() cancels PendingOpen cleanly!
  ignore(scene.set_visible(ancestor, true))
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(10.0, 10.0)),
    ),
  )
  tip.set_time_ms(900L)
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(160.0, 215.0)),
    ),
  )
  assert_eq(tip.phase(), @widgets.TooltipPhase::PendingOpen(deadline_ms=1100L))
  ignore(scene.set_visible(ancestor, false))
  assert_eq(tip.reposition(), None)
  assert_eq(tip.phase(), @widgets.TooltipPhase::Hidden)
  assert_eq(close_reasons, [
    @widgets.TooltipCancelReason::TriggerDisposed,
    @widgets.TooltipCancelReason::TriggerDisposed,
    @widgets.TooltipCancelReason::TriggerDisposed,
  ])

  root_scope.dispose()
  router.dispose()
  scene.dispose()
  assert_all_widgets_clean(rt, layout, scene, router, cursors)
}

///|
priv struct OverlayTestMeasurer {
  entries : Map[Int32, String]
  mut next_id : Int32
  mut measure_calls : Int32
  mut release_calls : Int32
}

///|
fn OverlayTestMeasurer::new() -> OverlayTestMeasurer {
  { entries: Map([]), next_id: 1, measure_calls: 0, release_calls: 0, }
}

///|
impl @layout.TextMeasurer for OverlayTestMeasurer with fn measure(
  self,
  text,
  style,
  _available_width,
  _available_height,
) {
  self.measure_calls = self.measure_calls + 1
  let fs = style.font_size()
  let lh = style.line_height().resolve(fs)
  let w = text.length().to_double() * fs * 0.6
  let id = self.next_id
  self.next_id = id + 1
  self.entries.set(id, text)
  @layout.TextMeasureResult::new(
    size=@layout.Size::new(w, lh),
    first_baseline=fs * 0.8,
    last_baseline=fs * 0.8,
    line_count=1,
    shaped_text_id=@layout.ShapedTextId::from_u64(id.to_uint64()),
  )
}

///|
impl @layout.TextMeasurer for OverlayTestMeasurer with fn release(self, id) {
  self.release_calls = self.release_calls + 1
  let raw = id.to_u64().to_int()
  self.entries.remove(raw)
}

///|
fn collect_drawn_overlay_texts(
  frame : @locus.DisplayFrame,
  measurer : OverlayTestMeasurer,
) -> Array[String] raise {
  let out : Array[String] = []
  for op in frame.ops() {
    match op {
      @locus.RenderOp::DrawTextRun(shaped_text~, ..) => {
        assert_true(shaped_text.is_valid())
        let raw = shaped_text.to_raw()
        assert_true(raw > 0)
        match measurer.entries.get(raw) {
          Some(s) => out.push(s)
          None => assert_true(false)
        }
      }
      _ => ()
    }
  }
  out
}

///|
test "M-02.1 ContextMenu with @layout: visible labels, shortcuts, checkmarks, separator, auto-width (ASCII + CJK), 4-edge flip, DPI reshape, and zero-leak teardown" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let cursors = @widgets.CursorRegistry::new()
  let measurer = OverlayTestMeasurer::new()

  let root_scope = rt.create_scope()
  let vp = @locus.Rect::new(0.0, 0.0, 800.0, 600.0)
  let tracked_nodes : Array[@layout.LayoutNodeId] = []
  let layer = @widgets.OverlayLayer::try_new(
    rt,
    scene,
    router,
    owner=root_scope,
    viewport=vp,
    cursors~,
    layout~,
    on_track_text_node=(node, _scope) => tracked_nodes.push(node),
  ).unwrap()
  assert_true(layer.layout() is Some(_))
  assert_true(layer.root_layout() is Some(_))

  let selected : Array[String] = []
  let menu = @widgets.ContextMenu::try_new(
    layer,
    owner=root_scope,
    config=@widgets.ContextMenuConfig::new(
      width=180.0,
      max_width=420.0,
      auto_width=true,
      item_height=28.0,
      separator_height=9.0,
    ),
    on_select=Some(id => selected.push(id)),
  ).unwrap()

  let rich_items = [
    @widgets.ContextMenuItem::action(
      "auto-save",
      "Auto Save Workspace",
      shortcut=Some("Cmd+S"),
      checked=true,
    ),
    @widgets.ContextMenuItem::action(
      "export-cjk",
      "导出当前选中的所有工作台数据行",
      shortcut=Some("⌘⇧E"),
    ),
    @widgets.ContextMenuItem::separator(),
    @widgets.ContextMenuItem::action(
      "disabled-item",
      "Disabled Action",
      shortcut=Some("Cmd+D"),
      disabled=true,
    ),
  ]

  // 1. Open near all four corners and verify auto-width > 180 and 4-edge flipping.
  let br = menu
    .open_at_point(
      @locus.Vec2::new(785.0, 585.0),
      rich_items,
      placement=@widgets.OverlayPlacement::BottomStart,
    )
    .unwrap()
  assert_eq(br.resolved_placement, @widgets.OverlayPlacement::TopEnd)
  assert_true(br.flipped_main && br.flipped_cross)
  assert_true(br.rect.width() > 180.0)
  assert_true(br.rect.width() <= 420.0)
  assert_overlay_rect_inside_viewport(br.rect, vp)

  let tr = menu
    .open_at_point(
      @locus.Vec2::new(785.0, 10.0),
      rich_items,
      placement=@widgets.OverlayPlacement::TopStart,
    )
    .unwrap()
  assert_eq(tr.resolved_placement, @widgets.OverlayPlacement::BottomEnd)
  assert_true(tr.flipped_main && tr.flipped_cross)
  assert_overlay_rect_inside_viewport(tr.rect, vp)

  let bl = menu
    .open_at_point(
      @locus.Vec2::new(10.0, 585.0),
      rich_items,
      placement=@widgets.OverlayPlacement::BottomEnd,
    )
    .unwrap()
  assert_eq(bl.resolved_placement, @widgets.OverlayPlacement::TopStart)
  assert_true(bl.flipped_main && bl.flipped_cross)
  assert_overlay_rect_inside_viewport(bl.rect, vp)

  let tl = menu
    .open_at_point(
      @locus.Vec2::new(10.0, 10.0),
      rich_items,
      placement=@widgets.OverlayPlacement::TopEnd,
    )
    .unwrap()
  assert_eq(tl.resolved_placement, @widgets.OverlayPlacement::BottomStart)
  assert_true(tl.flipped_main && tl.flipped_cross)
  assert_overlay_rect_inside_viewport(tl.rect, vp)

  // Verify label / shortcut / checkmark text scenes are mounted with PointerEvents::None.
  let lbl_scene = menu.item_label_scene("auto-save").unwrap()
  let sc_scene = menu.item_shortcut_scene("auto-save").unwrap()
  let chk_scene = menu.item_check_scene("auto-save").unwrap()
  assert_eq(
    scene.visual(lbl_scene).map(v => v.pointer_events()),
    Some(@locus.PointerEvents::None),
  )
  assert_eq(
    scene.visual(sc_scene).map(v => v.pointer_events()),
    Some(@locus.PointerEvents::None),
  )
  assert_eq(
    scene.visual(chk_scene).map(v => v.pointer_events()),
    Some(@locus.PointerEvents::None),
  )
  assert_eq(menu.item_check_scene("export-cjk"), None)

  // 2. Sync layout -> flush frame -> verify DisplayFrame::ops() has valid DrawTextRun for all visible texts!
  assert_true(layer.sync_layout(measurer, scale_factor=1.0) > 0)
  let damage = scene.flush_frame(viewport=vp)
  assert_true(!damage.is_empty())
  let frame = @locus.build_display_list(scene, damage)
  assert_true(frame.is_stack_balanced())
  let drawn = collect_drawn_overlay_texts(frame, measurer)
  assert_true(drawn.contains("✓"))
  assert_true(drawn.contains("Auto Save Workspace"))
  assert_true(drawn.contains("Cmd+S"))
  assert_true(drawn.contains("导出当前选中的所有工作台数据行"))
  assert_true(drawn.contains("⌘⇧E"))
  assert_true(drawn.contains("Disabled Action"))
  assert_true(drawn.contains("Cmd+D"))
  assert_true(tracked_nodes.length() >= 7)

  // 3. DPI scale_factor change invalidates & re-shapes tracked menu text nodes.
  let measures_before_dpi = measurer.measure_calls
  assert_true(layer.sync_layout(measurer, scale_factor=2.0) > 0)
  assert_true(measurer.measure_calls > measures_before_dpi)

  // 4. Viewport resize updates root_layout cleanly.
  layer.set_viewport(@locus.Rect::new(0.0, 0.0, 1024.0, 768.0))
  assert_eq(layer.viewport(), @locus.Rect::new(0.0, 0.0, 1024.0, 768.0))

  // 5. Clicking directly over the label text selects the item (text has PointerEvents::None).
  let lbl_world = @widgets.anchor_world_rect(scene, lbl_scene).unwrap()
  ignore(router.dispatch(scene, @locus.PointerInput::down(lbl_world.center())))
  assert_false(menu.is_open())
  assert_eq(selected, ["auto-save"])

  // 6. After close, syncing layout & releasing retired shaped texts reclaims all menu entries to 0!
  ignore(layer.sync_layout(measurer, scale_factor=2.0))
  ignore(layout.release_retired_shaped_texts(measurer))
  ignore(scene.drain_retired_shaped_texts())
  assert_eq(measurer.entries.length(), 0)
  assert_eq(scene.diagnostics().active_shaped_texts, 0)

  // 7. Verify auto_width=false respects fixed cfg.width even for long labels,
  //    and ContextMenuConfig::with_text customizes typography & sanitizes check_mark.
  let custom_text_cfg = @widgets.ContextMenuConfig::new(
    width=160.0,
    auto_width=false,
  ).with_text(text_color=@locus.Color::from_rgb8(10, 20, 30), check_mark="")
  assert_eq(custom_text_cfg.text_color, @locus.Color::from_rgb8(10, 20, 30))
  assert_eq(custom_text_cfg.check_mark, "✓")
  let fixed_menu = @widgets.ContextMenu::try_new(
    layer,
    owner=root_scope,
    config=custom_text_cfg,
  ).unwrap()
  let fixed_placed = fixed_menu
    .open_at_point(@locus.Vec2::new(50.0, 50.0), rich_items)
    .unwrap()
  assert_eq(fixed_placed.rect.width(), 160.0)
  assert_true(fixed_menu.close())

  root_scope.dispose()
  ignore(layout.release_retired_shaped_texts(measurer))
  router.dispose()
  scene.dispose()
  ignore(scene.drain_retired_shaped_texts())
  assert_eq(measurer.entries.length(), 0)
  assert_all_widgets_clean(rt, layout, scene, router, cursors)
}

///|
test "M-02.1 Tooltip with @layout: visible DrawTextRun text, PointerEvents::None, reposition, DPI reshape, and zero-leak teardown" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let cursors = @widgets.CursorRegistry::new()
  let measurer = OverlayTestMeasurer::new()

  let root_scope = rt.create_scope()
  let vp = @locus.Rect::new(0.0, 0.0, 800.0, 600.0)
  let layer = @widgets.OverlayLayer::try_new(
    rt,
    scene,
    router,
    owner=root_scope,
    viewport=vp,
    cursors~,
    layout~,
  ).unwrap()

  let trigger = scene.create_node(
    visual=@locus.NodeVisual::from_box(
      @locus.BoxVisual::solid(@locus.Color::from_rgb8(90, 140, 210)),
    ),
    rect=@locus.Rect::new(220.0, 200.0, 120.0, 32.0),
    scope=root_scope,
  )
  ignore(scene.append_child(scene.root(), trigger))

  let tip = @widgets.Tooltip::try_new(
    layer,
    owner=root_scope,
    config=@widgets.TooltipConfig::new(
      delay_ms=0L,
      width=180.0,
      height=28.0,
      placement=@widgets.OverlayPlacement::TopCenter,
    ),
  ).unwrap()
  assert_true(tip.bind_trigger(trigger, text="Inspect Selected Row"))

  // Hover trigger -> tooltip opens immediately with real @layout text node.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(280.0, 216.0)),
    ),
  )
  assert_true(tip.is_open())
  let popup_id = tip.popup_scene().unwrap()
  let text_id = tip.text_scene().unwrap()
  assert_eq(
    scene.visual(popup_id).map(v => v.pointer_events()),
    Some(@locus.PointerEvents::None),
  )
  assert_eq(
    scene.visual(text_id).map(v => v.pointer_events()),
    Some(@locus.PointerEvents::None),
  )

  // Layout sync -> flush -> DisplayFrame::ops() emits DrawTextRun with exact tooltip text!
  assert_true(layer.sync_layout(measurer, scale_factor=1.0) > 0)
  let damage = scene.flush_frame(viewport=vp)
  assert_true(!damage.is_empty())
  let frame = @locus.build_display_list(scene, damage)
  assert_true(frame.is_stack_balanced())
  let drawn = collect_drawn_overlay_texts(frame, measurer)
  assert_eq(drawn, ["Inspect Selected Row"])

  // Tooltip and its text node never intercept pointer hits.
  let trect = tip.current_rect().unwrap()
  assert_eq(@locus.hit_test(scene, trect.center()), None)

  // Reposition after trigger moves updates popup & keeps text world rect aligned.
  ignore(scene.set_rect(trigger, @locus.Rect::new(360.0, 260.0, 120.0, 32.0)))
  let moved = tip.reposition().unwrap()
  let text_world = @widgets.anchor_world_rect(scene, text_id).unwrap()
  assert_true(text_world.min_x() >= moved.rect.min_x())
  assert_true(text_world.min_y() >= moved.rect.min_y())

  // DPI scale_factor change invalidates & re-shapes tooltip text.
  let before_dpi = measurer.measure_calls
  assert_true(layer.sync_layout(measurer, scale_factor=2.0) > 0)
  assert_true(measurer.measure_calls > before_dpi)

  // Cancel tooltip -> all text/layout/scene resources released to 0.
  assert_true(tip.cancel())
  assert_eq(tip.text_scene(), None)
  ignore(layer.sync_layout(measurer, scale_factor=2.0))
  ignore(layout.release_retired_shaped_texts(measurer))
  ignore(scene.drain_retired_shaped_texts())
  assert_eq(measurer.entries.length(), 0)
  assert_eq(scene.diagnostics().active_shaped_texts, 0)

  root_scope.dispose()
  ignore(layout.release_retired_shaped_texts(measurer))
  router.dispose()
  scene.dispose()
  ignore(scene.drain_retired_shaped_texts())
  assert_eq(measurer.entries.length(), 0)
  assert_all_widgets_clean(rt, layout, scene, router, cursors)
}

///|
test "REQ-02 OverlayLayer monotonic clock & tooltip timer registry (with explicit initial_time_ms compatibility)" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let cursors = @widgets.CursorRegistry::new()
  let root_scope = rt.create_scope()
  let vp = @locus.Rect::new(0.0, 0.0, 800.0, 600.0)

  let trigger_a = scene.create_node(
    visual=@locus.NodeVisual::from_box(
      @locus.BoxVisual::solid(@locus.Color::from_rgb8(90, 140, 210)),
    ),
    rect=@locus.Rect::new(60.0, 120.0, 120.0, 32.0),
    scope=root_scope,
  )
  ignore(scene.append_child(scene.root(), trigger_a))

  let trigger_b = scene.create_node(
    visual=@locus.NodeVisual::from_box(
      @locus.BoxVisual::solid(@locus.Color::from_rgb8(140, 180, 110)),
    ),
    rect=@locus.Rect::new(260.0, 120.0, 120.0, 32.0),
    scope=root_scope,
  )
  ignore(scene.append_child(scene.root(), trigger_b))

  let layer = @widgets.OverlayLayer::try_new(
    rt,
    scene,
    router,
    owner=root_scope,
    viewport=vp,
    cursors~,
  ).unwrap()

  // Layer starts clock_ms == 0 and no pending timers.
  assert_eq(layer.clock_ms(), 0L)
  assert_false(layer.has_pending_timers())

  // Enable monotonic clock on layer at t = 1000L.
  layer.set_clock_ms(1000L)
  assert_eq(layer.clock_ms(), 1000L)
  // Backward timestamp must not regress monotonic clock.
  layer.set_clock_ms(500L)
  assert_eq(layer.clock_ms(), 1000L)

  // Default delay_ms = 500L tooltip mounted after set_clock_ms inherits layer clock.
  let tip = @widgets.Tooltip::try_new(layer, owner=root_scope).unwrap()
  assert_true(tip.bind_trigger(trigger_a, text="Delayed Tip"))

  // Hover trigger_a at t = 1000L -> PendingOpen(1500L), layer.has_pending_timers() == true.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(100.0, 136.0)),
    ),
  )
  assert_eq(tip.phase(), @widgets.TooltipPhase::PendingOpen(deadline_ms=1500L))
  assert_true(layer.has_pending_timers())

  // Tick before deadline (and backward tick) keeps tooltip closed.
  assert_false(layer.tick(1499L))
  assert_eq(layer.clock_ms(), 1499L)
  assert_false(tip.is_open())
  assert_true(layer.has_pending_timers())
  assert_false(layer.tick(1200L))
  assert_eq(layer.clock_ms(), 1499L)
  assert_false(tip.is_open())

  // Tick at exact deadline opens tooltip and clears pending timers.
  assert_true(layer.tick(1500L))
  assert_eq(layer.clock_ms(), 1500L)
  assert_true(tip.is_open())
  assert_false(layer.has_pending_timers())
  // Subsequent tick while already Open reports no state change.
  assert_false(layer.tick(1600L))

  // Disposing a child Tooltip scope while PendingOpen immediately clears has_pending_timers().
  let child_scope = rt.try_create_child_scope(owner=root_scope).unwrap()
  let child_tip = @widgets.Tooltip::try_new(layer, owner=child_scope).unwrap()
  assert_true(child_tip.bind_trigger(trigger_b, text="Child Tip"))
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(300.0, 136.0)),
    ),
  )
  assert_eq(
    child_tip.phase(),
    @widgets.TooltipPhase::PendingOpen(deadline_ms=2100L),
  )
  assert_true(layer.has_pending_timers())
  child_scope.dispose()
  assert_false(layer.has_pending_timers())

  // Standalone OverlayLayer without set_clock_ms preserves explicit initial_time_ms & set_time_ms (N-02).
  let legacy_layer = @widgets.OverlayLayer::try_new(
    rt,
    scene,
    router,
    owner=root_scope,
    viewport=vp,
    cursors~,
  ).unwrap()
  let legacy_tip = @widgets.Tooltip::try_new(
    legacy_layer,
    owner=root_scope,
    config=@widgets.TooltipConfig::new(delay_ms=400L),
    initial_time_ms=100L,
  ).unwrap()
  assert_true(legacy_tip.bind_trigger(trigger_b, text="Legacy"))
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(10.0, 10.0)),
    ),
  )
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(300.0, 136.0)),
    ),
  )
  assert_eq(
    legacy_tip.phase(),
    @widgets.TooltipPhase::PendingOpen(deadline_ms=500L),
  )
  legacy_tip.set_time_ms(250L)
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(10.0, 10.0)),
    ),
  )
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(300.0, 136.0)),
    ),
  )
  assert_eq(
    legacy_tip.phase(),
    @widgets.TooltipPhase::PendingOpen(deadline_ms=650L),
  )

  root_scope.dispose()
  router.dispose()
  scene.dispose()
  assert_all_widgets_clean(rt, layout, scene, router, cursors)
}


///|
fn box_fill_color(
  scene : @locus.SceneGraph,
  node : @locus.SceneNodeId,
) -> @locus.Color? {
  match scene.visual(node) {
    Some(vis) =>
      match vis.kind() {
        @locus.VisualKind::Box(b) =>
          match b.fill() {
            @locus.Paint::Solid(c) => Some(c)
            _ => None
          }
        _ => None
      }
    None => None
  }
}

///|
test "M-03.1 E-02 ContextMenu keyboard navigation, highlight query, pointer hover coordination, Enter/Space/Escape, and degenerate menus" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let cursors = @widgets.CursorRegistry::new()

  let root_scope = rt.create_scope()
  let vp = @locus.Rect::new(0.0, 0.0, 800.0, 600.0)
  let layer = @widgets.OverlayLayer::try_new(
    rt,
    scene,
    router,
    owner=root_scope,
    viewport=vp,
    cursors~,
    layout~,
  ).unwrap()

  let hover_col = @locus.Color::from_rgb8(210, 230, 255)
  let item_col = @locus.Color::from_rgb8(245, 246, 248)
  let selected : Array[String] = []
  let close_reasons : Array[@widgets.OverlayDismissReason] = []
  let menu = @widgets.ContextMenu::try_new(
    layer,
    owner=root_scope,
    config=@widgets.ContextMenuConfig::new(
      width=180.0,
      item_height=28.0,
      separator_height=9.0,
      item_color=item_col,
      hover_color=hover_col,
      close_on_select=true,
    ),
    on_select=Some(id => selected.push(id)),
    on_close=Some(reason => close_reasons.push(reason)),
  ).unwrap()

  let items = [
    @widgets.ContextMenuItem::action("dis-top", "Disabled Top", disabled=true),
    @widgets.ContextMenuItem::separator(),
    @widgets.ContextMenuItem::action("cut", "Cut"),
    @widgets.ContextMenuItem::action("dis-mid", "Disabled Mid", disabled=true),
    @widgets.ContextMenuItem::separator(),
    @widgets.ContextMenuItem::action("copy", "Copy"),
    @widgets.ContextMenuItem::action("paste", "Paste"),
    @widgets.ContextMenuItem::action("dis-end", "Disabled End", disabled=true),
  ]

  // 1) Closed menu ignores key events and set_highlighted_item.
  assert_eq(menu.highlighted_item_id(), None)
  assert_false(menu.set_highlighted_item(Some("cut")))
  assert_false(menu.set_highlighted_item(None))
  assert_false(menu.handle_key_event(@focus.KeyEvent::down(@focus.KeyCode::ArrowDown)))
  assert_false(menu.handle_key_event(@focus.KeyEvent::down(@focus.KeyCode::Escape)))

  // 2) Open menu: ArrowDown / ArrowUp skip leading/middle/trailing disabled items & separators and wrap cleanly.
  assert_true(menu.open_at_point(@locus.Vec2::new(60.0, 60.0), items) is Some(_))
  assert_eq(menu.highlighted_item_id(), None)
  assert_eq(menu.hovered_item_id(), None)

  // KeyUp and modifier combinations are not consumed.
  assert_false(menu.handle_key_event(@focus.KeyEvent::up(@focus.KeyCode::ArrowDown)))
  assert_false(
    menu.handle_key_event(
      @focus.KeyEvent::down(
        @focus.KeyCode::ArrowDown,
        modifiers=@locus.KeyModifiers::new(meta=true),
      ),
    ),
  )
  assert_false(
    menu.handle_key_event(
      @focus.KeyEvent::down(
        @focus.KeyCode::Enter,
        modifiers=@locus.KeyModifiers::new(ctrl=true),
      ),
    ),
  )
  assert_false(
    menu.handle_key_event(@focus.KeyEvent::down(@focus.KeyCode::Char("a"))),
  )
  assert_eq(menu.highlighted_item_id(), None)

  // Enter/Space with no highlight does not trigger on_select or close.
  assert_true(menu.handle_key_event(@focus.KeyEvent::down(@focus.KeyCode::Enter)))
  assert_true(menu.handle_key_event(@focus.KeyEvent::down(@focus.KeyCode::Space)))
  assert_eq(selected, [])
  assert_true(menu.is_open())

  // ArrowDown from None -> first enabled ("cut").
  assert_true(menu.handle_key_event(@focus.KeyEvent::down(@focus.KeyCode::ArrowDown)))
  assert_eq(menu.highlighted_item_id(), Some("cut"))
  let cut_node = menu.item_scene("cut").unwrap()
  let copy_node = menu.item_scene("copy").unwrap()
  let paste_node = menu.item_scene("paste").unwrap()
  assert_eq(box_fill_color(scene, cut_node), Some(hover_col))
  assert_eq(box_fill_color(scene, copy_node), Some(item_col))

  // Repeat ArrowDown skips "dis-mid" + separator -> "copy".
  assert_true(menu.handle_key_event(@focus.KeyEvent::repeat(@focus.KeyCode::ArrowDown)))
  assert_eq(menu.highlighted_item_id(), Some("copy"))
  assert_eq(box_fill_color(scene, cut_node), Some(item_col))
  assert_eq(box_fill_color(scene, copy_node), Some(hover_col))

  // ArrowDown -> "paste", then ArrowDown wraps past "dis-end" & "dis-top" -> "cut".
  assert_true(menu.handle_key_event(@focus.KeyEvent::down(@focus.KeyCode::ArrowDown)))
  assert_eq(menu.highlighted_item_id(), Some("paste"))
  assert_true(menu.handle_key_event(@focus.KeyEvent::down(@focus.KeyCode::ArrowDown)))
  assert_eq(menu.highlighted_item_id(), Some("cut"))

  // ArrowUp from "cut" wraps backward -> "paste", then -> "copy", then -> "cut".
  assert_true(menu.handle_key_event(@focus.KeyEvent::down(@focus.KeyCode::ArrowUp)))
  assert_eq(menu.highlighted_item_id(), Some("paste"))
  assert_true(menu.handle_key_event(@focus.KeyEvent::repeat(@focus.KeyCode::ArrowUp)))
  assert_eq(menu.highlighted_item_id(), Some("copy"))

  // Home -> "cut", End -> "paste".
  assert_true(menu.handle_key_event(@focus.KeyEvent::down(@focus.KeyCode::Home)))
  assert_eq(menu.highlighted_item_id(), Some("cut"))
  assert_true(menu.handle_key_event(@focus.KeyEvent::down(@focus.KeyCode::End)))
  assert_eq(menu.highlighted_item_id(), Some("paste"))

  // set_highlighted_item rejects unknown/disabled without disturbing existing highlight.
  assert_false(menu.set_highlighted_item(Some("missing")))
  assert_false(menu.set_highlighted_item(Some("dis-mid")))
  assert_eq(menu.highlighted_item_id(), Some("paste"))
  assert_true(menu.set_highlighted_item(None))
  assert_eq(menu.highlighted_item_id(), None)
  assert_eq(box_fill_color(scene, paste_node), Some(item_col))

  // ArrowUp from None jumps directly to last enabled ("paste").
  assert_true(menu.handle_key_event(@focus.KeyEvent::down(@focus.KeyCode::ArrowUp)))
  assert_eq(menu.highlighted_item_id(), Some("paste"))

  // 3) Bidirectional coordination between pointer hover and keyboard highlight.
  let cut_rect = @widgets.anchor_world_rect(scene, cut_node).unwrap()
  let copy_rect = @widgets.anchor_world_rect(scene, copy_node).unwrap()
  ignore(router.dispatch(scene, @locus.PointerInput::move_to(cut_rect.center())))
  assert_eq(menu.hovered_item_id(), Some("cut"))
  assert_eq(menu.highlighted_item_id(), Some("cut"))
  assert_eq(box_fill_color(scene, cut_node), Some(hover_col))
  assert_eq(box_fill_color(scene, paste_node), Some(item_col))

  // Move keyboard highlight away while pointer still rests on "cut".
  assert_true(menu.handle_key_event(@focus.KeyEvent::down(@focus.KeyCode::ArrowDown)))
  assert_eq(menu.highlighted_item_id(), Some("copy"))
  assert_eq(box_fill_color(scene, cut_node), Some(item_col))
  assert_eq(box_fill_color(scene, copy_node), Some(hover_col))

  // Moving pointer out of "cut" clears hovered_item_id without clobbering keyboard highlight on "copy"!
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(5.0, 5.0)),
    ),
  )
  assert_eq(menu.hovered_item_id(), None)
  assert_eq(menu.highlighted_item_id(), Some("copy"))
  assert_eq(box_fill_color(scene, copy_node), Some(hover_col))

  // Hovering "copy" then leaving clears both hover and highlight.
  ignore(router.dispatch(scene, @locus.PointerInput::move_to(copy_rect.center())))
  assert_eq(menu.hovered_item_id(), Some("copy"))
  assert_eq(menu.highlighted_item_id(), Some("copy"))
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(5.0, 5.0)),
    ),
  )
  assert_eq(menu.hovered_item_id(), None)
  assert_eq(menu.highlighted_item_id(), None)
  assert_eq(box_fill_color(scene, copy_node), Some(item_col))

  // 4) Enter activates highlighted item and closes when close_on_select=true.
  assert_true(menu.set_highlighted_item(Some("copy")))
  assert_false(menu.handle_key_event(@focus.KeyEvent::repeat(@focus.KeyCode::Enter)))
  assert_true(menu.handle_key_event(@focus.KeyEvent::down(@focus.KeyCode::Enter)))
  assert_false(menu.is_open())
  assert_eq(menu.highlighted_item_id(), None)
  assert_eq(selected, ["copy"])
  assert_eq(menu.last_selected_id(), Some("copy"))
  assert_eq(close_reasons, [@widgets.OverlayDismissReason::ItemSelected])

  // 5) Escape closes open menu with OverlayDismissReason::Programmatic.
  assert_true(menu.open_at_point(@locus.Vec2::new(60.0, 60.0), items) is Some(_))
  assert_true(menu.handle_key_event(@focus.KeyEvent::down(@focus.KeyCode::ArrowDown)))
  assert_eq(menu.highlighted_item_id(), Some("cut"))
  assert_true(menu.handle_key_event(@focus.KeyEvent::down(@focus.KeyCode::Escape)))
  assert_false(menu.is_open())
  assert_eq(menu.highlighted_item_id(), None)
  assert_eq(
    close_reasons,
    [
      @widgets.OverlayDismissReason::ItemSelected,
      @widgets.OverlayDismissReason::Programmatic,
    ],
  )

  // 6) close_on_select=false keeps menu open on Space activation.
  let stay_selected : Array[String] = []
  let stay_menu = @widgets.ContextMenu::try_new(
    layer,
    owner=root_scope,
    config=@widgets.ContextMenuConfig::new(close_on_select=false),
    on_select=Some(id => stay_selected.push(id)),
  ).unwrap()
  assert_true(
    stay_menu.open_at_point(
      @locus.Vec2::new(100.0, 100.0),
      [@widgets.ContextMenuItem::action("only", "Only Action")],
    )
    is Some(_),
  )
  assert_true(stay_menu.handle_key_event(@focus.KeyEvent::down(@focus.KeyCode::ArrowDown)))
  assert_eq(stay_menu.highlighted_item_id(), Some("only"))
  assert_true(stay_menu.handle_key_event(@focus.KeyEvent::down(@focus.KeyCode::ArrowUp)))
  assert_eq(stay_menu.highlighted_item_id(), Some("only"))
  assert_true(stay_menu.handle_key_event(@focus.KeyEvent::down(@focus.KeyCode::Space)))
  assert_true(stay_menu.is_open())
  assert_eq(stay_menu.highlighted_item_id(), Some("only"))
  assert_eq(stay_selected, ["only"])
  assert_true(stay_menu.close())

  // 7) Empty menu and all-disabled/separator-only menus handle navigation safely without crashing.
  for degenerate in [
    [],
    [@widgets.ContextMenuItem::separator()],
    [
      @widgets.ContextMenuItem::action("d1", "Disabled 1", disabled=true),
      @widgets.ContextMenuItem::separator(),
      @widgets.ContextMenuItem::action("d2", "Disabled 2", disabled=true),
    ],
  ] {
    assert_true(
      menu.open_at_point(@locus.Vec2::new(80.0, 80.0), degenerate) is Some(_),
    )
    assert_true(menu.handle_key_event(@focus.KeyEvent::down(@focus.KeyCode::ArrowDown)))
    assert_true(menu.handle_key_event(@focus.KeyEvent::down(@focus.KeyCode::ArrowUp)))
    assert_true(menu.handle_key_event(@focus.KeyEvent::down(@focus.KeyCode::Home)))
    assert_true(menu.handle_key_event(@focus.KeyEvent::down(@focus.KeyCode::End)))
    assert_true(menu.handle_key_event(@focus.KeyEvent::down(@focus.KeyCode::Enter)))
    assert_true(menu.handle_key_event(@focus.KeyEvent::down(@focus.KeyCode::Space)))
    assert_eq(menu.highlighted_item_id(), None)
    assert_true(menu.handle_key_event(@focus.KeyEvent::down(@focus.KeyCode::Escape)))
    assert_false(menu.is_open())
  }
  assert_eq(selected, ["copy"])

  root_scope.dispose()
  router.dispose()
  scene.dispose()
  assert_all_widgets_clean(rt, layout, scene, router, cursors)
}

///|
test "M-03.1 E-02 ContextMenu::bind_key_navigation integrates with FocusManager bubbling, target resolution, and zero-leak cleanup" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let cursors = @widgets.CursorRegistry::new()
  let focus = @focus.FocusManager::new(rt)

  let root_scope = rt.create_scope()
  let vp = @locus.Rect::new(0.0, 0.0, 800.0, 600.0)
  let layer = @widgets.OverlayLayer::try_new(
    rt,
    scene,
    router,
    owner=root_scope,
    viewport=vp,
    cursors~,
    layout~,
  ).unwrap()

  let selected : Array[String] = []
  let menu = @widgets.ContextMenu::try_new(
    layer,
    owner=root_scope,
    on_select=Some(id => selected.push(id)),
  ).unwrap()

  // Binding against an empty FocusManager (no nodes) safely returns none with 0 listeners.
  assert_true(menu.bind_key_navigation(focus, scope=root_scope).is_none())
  assert_eq(focus.diagnostics().active_key_listeners, 0)

  let root_node = focus.register_node(focusable=true, scope=root_scope)
  let child_node = focus.register_node(
    parent=root_node,
    focusable=true,
    scope=root_scope,
  )
  assert_true(focus.focus(child_node))

  let root_fallthrough : Ref[Int32] = { val: 0 }
  let child_binding_scope = rt.try_create_child_scope(owner=root_scope).unwrap()
  // Bind without explicit target -> resolves root ancestor of focused node.
  let lid = menu.bind_key_navigation(focus, scope=child_binding_scope)
  assert_true(lid.is_valid())
  assert_eq(focus.diagnostics().active_key_listeners, 1)

  // Listener registered after bind_key_navigation on root_node observes whether propagation was stopped.
  ignore(
    focus.on_key(
      root_node,
      kctx => {
        if !kctx.is_consumed() {
          root_fallthrough.val += 1
        }
      },
      scope=root_scope,
    ),
  )

  // Menu closed: key event passes through untouched.
  let closed_res = focus.dispatch_key(
    @focus.KeyEvent::down(@focus.KeyCode::ArrowDown),
  )
  assert_false(closed_res.handled)
  assert_eq(root_fallthrough.val, 1)

  // Menu open: ArrowDown + ArrowDown + Enter handled & consumed, blocking fallthrough.
  assert_true(
    menu.open_at_point(
      @locus.Vec2::new(50.0, 50.0),
      [
        @widgets.ContextMenuItem::action("a", "Alpha"),
        @widgets.ContextMenuItem::separator(),
        @widgets.ContextMenuItem::action("b", "Beta"),
      ],
    )
    is Some(_),
  )
  let d1 = focus.dispatch_key(@focus.KeyEvent::down(@focus.KeyCode::ArrowDown))
  assert_true(d1.handled)
  assert_true(d1.propagation_stopped)
  assert_eq(menu.highlighted_item_id(), Some("a"))
  let d2 = focus.dispatch_key(@focus.KeyEvent::down(@focus.KeyCode::ArrowDown))
  assert_true(d2.handled)
  assert_eq(menu.highlighted_item_id(), Some("b"))
  let d3 = focus.dispatch_key(@focus.KeyEvent::down(@focus.KeyCode::Enter))
  assert_true(d3.handled)
  assert_false(menu.is_open())
  assert_eq(selected, ["b"])
  assert_eq(root_fallthrough.val, 1)

  // Disposing binding scope automatically unregisters the key listener.
  child_binding_scope.dispose()
  assert_eq(focus.diagnostics().active_key_listeners, 1) // only the root_fallthrough listener remains

  // Disposing ContextMenu before an outer binding scope also cleans up its key listener.
  let menu_scope = rt.try_create_child_scope(owner=root_scope).unwrap()
  let menu2 = @widgets.ContextMenu::try_new(layer, owner=menu_scope).unwrap()
  let lid2 = menu2.bind_key_navigation(
    focus,
    target=root_node,
    scope=root_scope,
  )
  assert_true(lid2.is_valid())
  assert_eq(focus.diagnostics().active_key_listeners, 2)
  menu_scope.dispose()
  assert_eq(focus.diagnostics().active_key_listeners, 1)

  // Unfocused manager falls back to root_children[0], and active trap resolves active_domain_root.
  ignore(focus.clear_focus())
  let fallback_scope = rt.try_create_child_scope(owner=root_scope).unwrap()
  let lid_root_fallback = menu.bind_key_navigation(focus, scope=fallback_scope)
  assert_true(lid_root_fallback.is_valid())
  fallback_scope.dispose()

  let trap_container = focus.register_node(focusable=true, scope=root_scope)
  let trap_child = focus.register_node(
    parent=trap_container,
    focusable=true,
    scope=root_scope,
  )
  let trap_id = focus.push_trap(
    trap_container,
    initial_focus=trap_child,
    scope=root_scope,
  )
  assert_true(trap_id.is_valid())
  let trap_bind_scope = rt.try_create_child_scope(owner=root_scope).unwrap()
  let lid_trap = menu.bind_key_navigation(focus, scope=trap_bind_scope)
  assert_true(lid_trap.is_valid())
  assert_true(
    menu.open_at_point(
      @locus.Vec2::new(40.0, 40.0),
      [@widgets.ContextMenuItem::action("trap-act", "Trap Action")],
    )
    is Some(_),
  )
  assert_true(
    focus.dispatch_key(@focus.KeyEvent::down(@focus.KeyCode::ArrowDown)).handled,
  )
  assert_eq(menu.highlighted_item_id(), Some("trap-act"))
  assert_true(
    focus.dispatch_key(@focus.KeyEvent::down(@focus.KeyCode::Escape)).handled,
  )
  assert_false(menu.is_open())
  trap_bind_scope.dispose()
  ignore(focus.pop_trap(trap_id))

  root_scope.dispose()
  focus.dispose()
  router.dispose()
  scene.dispose()
  assert_true(focus.diagnostics().is_clean())
  assert_all_widgets_clean(rt, layout, scene, router, cursors)
}
