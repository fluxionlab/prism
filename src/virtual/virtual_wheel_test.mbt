///|
test "REQ-09: VirtualList default Wheel scrolling, boundary propagation, and strict PointerRouter cleanup" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.SceneGraph::new(rt)
  let router = @locus.PointerRouter::new(rt)
  let owner = rt.create_scope()

  let outer = scene.create_node(
    visual=@locus.NodeVisual::from_box(
      @locus.BoxVisual::solid(@locus.Color::white()),
    ),
    rect=@locus.Rect::new(0.0, 0.0, 300.0, 200.0),
    scope=owner,
  )
  ignore(scene.append_child(scene.root(), outer))
  let outer_wheel_hits : Ref[Int32] = Ref(0)
  ignore(
    router.on(
      outer,
      @locus.PointerEventKind::Wheel,
      _ctx => outer_wheel_hits.val = outer_wheel_hits.val + 1,
      scope=owner,
    ),
  )

  let data : Array[Int32] = []
  for i = 0; i < 40; i = i + 1 {
    data.push(i)
  }
  let items = owner.with_scope(() => @delta.rx_list(rt, data))
  let list = @virtual.VirtualList::try_new(
    rt,
    layout,
    scene,
    items,
    owner~,
    config=@virtual.VirtualListConfig::new(
      viewport_width=200.0,
      viewport_height=100.0,
      default_row_height=25.0,
      content_width=Some(400.0),
    ),
    key_of=x => x,
    render_row=_rctx => (),
    parent_scene=outer,
    router~,
  ).unwrap()
  ignore(scene.flush_frame())

  // Wheel up at top boundary (scroll_y == 0): no movement -> must bubble to outer.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::wheel(@locus.Vec2::new(50.0, 50.0), 0.0, -25.0),
    ),
  )
  assert_eq(list.scroll_y(), 0.0)
  assert_eq(outer_wheel_hits.val, 1)

  // Wheel down + right over empty viewport space -> scrolls both axes & stops propagation.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::wheel(@locus.Vec2::new(50.0, 50.0), 40.0, 75.0),
    ),
  )
  assert_eq(list.scroll_x(), 40.0)
  assert_eq(list.scroll_y(), 75.0)
  assert_eq(
    scene.scroll_offset(list.viewport_scene()),
    Some(@locus.Vec2::new(40.0, 75.0)),
  )
  assert_eq(outer_wheel_hits.val, 1)

  // Resize viewport preserves hit-testability and clamps bounds.
  list.set_viewport_size(180.0, 100.0)
  ignore(scene.flush_frame())
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::wheel(@locus.Vec2::new(50.0, 50.0), 0.0, 5000.0),
    ),
  )
  assert_eq(list.scroll_y(), list.max_scroll_y())
  assert_eq(outer_wheel_hits.val, 1)

  // Additional downward wheel at bottom boundary must bubble to outer.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::wheel(@locus.Vec2::new(50.0, 50.0), 0.0, 20.0),
    ),
  )
  assert_eq(list.scroll_y(), list.max_scroll_y())
  assert_eq(outer_wheel_hits.val, 2)

  // List without router does NOT intercept Wheel.
  let passive = @virtual.VirtualList::try_new(
    rt,
    layout,
    scene,
    items,
    owner~,
    config=@virtual.VirtualListConfig::new(
      viewport_width=100.0,
      viewport_height=60.0,
      default_row_height=20.0,
    ),
    key_of=x => x,
    render_row=_rctx => (),
    parent_scene=outer,
  ).unwrap()
  ignore(
    scene.set_rect(
      passive.viewport_scene(),
      @locus.Rect::new(200.0, 0.0, 100.0, 60.0),
    ),
  )
  ignore(scene.flush_frame())
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::wheel(@locus.Vec2::new(220.0, 20.0), 0.0, 30.0),
    ),
  )
  assert_eq(passive.scroll_y(), 0.0)
  assert_eq(outer_wheel_hits.val, 3)

  owner.dispose()
  assert_eq(router.diagnostics().active_listeners, 0)
  assert_eq(router.diagnostics().active_listener_scopes, 0)
  scene.dispose()
  router.dispose()
  assert_true(router.diagnostics().is_strictly_clean())
  assert_true(scene.diagnostics().is_strictly_clean())
  assert_true(layout.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "REQ-09 / N-04: VirtualTable default Wheel scrolling syncs header scroll_x and body scroll_y with strict cleanup" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.SceneGraph::new(rt)
  let router = @locus.PointerRouter::new(rt)
  let owner = rt.create_scope()

  let outer = scene.create_node(
    visual=@locus.NodeVisual::from_box(
      @locus.BoxVisual::solid(@locus.Color::white()),
    ),
    rect=@locus.Rect::new(0.0, 0.0, 320.0, 240.0),
    scope=owner,
  )
  ignore(scene.append_child(scene.root(), outer))
  let outer_wheel_hits : Ref[Int32] = Ref(0)
  ignore(
    router.on(
      outer,
      @locus.PointerEventKind::Wheel,
      _ctx => outer_wheel_hits.val = outer_wheel_hits.val + 1,
      scope=owner,
    ),
  )

  let data : Array[Int32] = []
  for i = 0; i < 40; i = i + 1 {
    data.push(i)
  }
  let items = owner.with_scope(() => @delta.rx_list(rt, data))
  let table = @virtual.VirtualTable::try_new(
    rt,
    layout,
    scene,
    items,
    columns=[
      @virtual.TableColumn::new(id="c0", title="Col 0", width=300.0),
      @virtual.TableColumn::new(id="c1", title="Col 1", width=300.0),
    ],
    owner~,
    config=@virtual.VirtualTableConfig::new(
      viewport_width=240.0,
      viewport_height=140.0,
      header_height=28.0,
      default_row_height=24.0,
    ),
    key_of=x => x,
    render_cell=cctx => {
      let cell_box = cctx.scene.create_node(
        visual=@locus.NodeVisual::from_box(
          @locus.BoxVisual::solid(@locus.Color::from_rgb8(245, 247, 250)),
        ),
        rect=@locus.Rect::new(0.0, 0.0, 300.0, 24.0),
        scope=cctx.scope,
      )
      ignore(cctx.scene.append_child(cctx.cell_scene, cell_box))
    },
    parent_scene=outer,
    router~,
  ).unwrap()
  ignore(scene.flush_frame())

  // Diagonal wheel over table body updates both body and header scroll_x atomically.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::wheel(@locus.Vec2::new(60.0, 60.0), 85.0, 50.0),
    ),
  )
  assert_eq(table.scroll_x(), 85.0)
  assert_eq(table.scroll_y(), 50.0)
  assert_eq(
    scene.scroll_offset(table.header_viewport_scene()),
    Some(@locus.Vec2::new(85.0, 0.0)),
  )
  assert_eq(
    scene.scroll_offset(table.viewport_scene()),
    Some(@locus.Vec2::new(85.0, 50.0)),
  )
  assert_eq(outer_wheel_hits.val, 0)

  // Resize preserves wheel hit-testing and clamps to max bounds.
  table.set_viewport_size(240.0, 160.0)
  ignore(scene.flush_frame())
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::wheel(@locus.Vec2::new(60.0, 60.0), 5000.0, 5000.0),
    ),
  )
  assert_eq(table.scroll_x(), table.max_scroll_x())
  assert_eq(table.scroll_y(), table.max_scroll_y())
  assert_eq(
    scene.scroll_offset(table.header_viewport_scene()),
    Some(@locus.Vec2::new(table.max_scroll_x(), 0.0)),
  )
  assert_eq(outer_wheel_hits.val, 0)

  // Further positive wheel at clamped corner bubbles to outer.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::wheel(@locus.Vec2::new(60.0, 60.0), 15.0, 15.0),
    ),
  )
  assert_eq(outer_wheel_hits.val, 1)

  owner.dispose()
  assert_eq(router.diagnostics().active_listeners, 0)
  assert_eq(router.diagnostics().active_listener_scopes, 0)
  scene.dispose()
  router.dispose()
  assert_true(router.diagnostics().is_strictly_clean())
  assert_true(scene.diagnostics().is_strictly_clean())
  assert_true(layout.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "REQ-09: VirtualTree default Wheel scrolling, boundary bubble-through, and strict cleanup" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.SceneGraph::new(rt)
  let router = @locus.PointerRouter::new(rt)
  let owner = rt.create_scope()

  let outer = scene.create_node(
    visual=@locus.NodeVisual::from_box(
      @locus.BoxVisual::solid(@locus.Color::white()),
    ),
    rect=@locus.Rect::new(0.0, 0.0, 260.0, 180.0),
    scope=owner,
  )
  ignore(scene.append_child(scene.root(), outer))
  let outer_wheel_hits : Ref[Int32] = Ref(0)
  ignore(
    router.on(
      outer,
      @locus.PointerEventKind::Wheel,
      _ctx => outer_wheel_hits.val = outer_wheel_hits.val + 1,
      scope=owner,
    ),
  )

  let children : Array[@virtual.TreeNodeInput[String, Int32]] = []
  for i = 1; i <= 25; i = i + 1 {
    children.push(
      @virtual.TreeNodeInput::new(key=i, data="Child " + i.to_string()),
    )
  }
  let roots = [
    @virtual.TreeNodeInput::new(key=0, data="Root", children~, expanded=true),
  ]
  let tree = @virtual.VirtualTree::try_new(
    rt,
    layout,
    scene,
    roots~,
    owner~,
    config=@virtual.VirtualTreeConfig::new(
      viewport_width=220.0,
      viewport_height=100.0,
      default_row_height=24.0,
    ),
    render_row=_rctx => (),
    parent_scene=outer,
    router~,
  ).unwrap()
  ignore(scene.flush_frame())

  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::wheel(@locus.Vec2::new(40.0, 40.0), 0.0, 48.0),
    ),
  )
  assert_eq(tree.scroll_y(), 48.0)
  assert_eq(outer_wheel_hits.val, 0)

  // Scroll to top then wheel further up -> bubbles to outer.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::wheel(@locus.Vec2::new(40.0, 40.0), 0.0, -100.0),
    ),
  )
  assert_eq(tree.scroll_y(), 0.0)
  assert_eq(outer_wheel_hits.val, 0)

  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::wheel(@locus.Vec2::new(40.0, 40.0), 0.0, -20.0),
    ),
  )
  assert_eq(outer_wheel_hits.val, 1)

  owner.dispose()
  assert_eq(router.diagnostics().active_listeners, 0)
  assert_eq(router.diagnostics().active_listener_scopes, 0)
  scene.dispose()
  router.dispose()
  assert_true(router.diagnostics().is_strictly_clean())
  assert_true(scene.diagnostics().is_strictly_clean())
  assert_true(layout.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}
