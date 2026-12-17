///|
test "wb rc-cleanup: OverlayLayer, ContextMenu, Popover, Tooltip, SplitPane, and ScrollView clear all closure slots on OwnerScope::dispose" {
  let rt = @delta.Runtime::new()
  let root_scope = rt.create_scope()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.SceneGraph::new(rt)
  let router = @locus.PointerRouter::new(rt)

  let layer = OverlayLayer::try_new(
    rt,
    scene,
    router,
    owner=root_scope,
    viewport=@locus.Rect::new(0.0, 0.0, 800.0, 600.0),
    layout~,
    on_track_text_node=(_n, _s) => (),
  ).unwrap()

  let menu = ContextMenu::try_new(
    layer,
    owner=root_scope,
    on_select=Some(_id => ()),
    on_open=Some((_r, _p) => ()),
    on_close=Some(_reason => ()),
  ).unwrap()

  let popover = Popover::try_new(
    layer,
    owner=root_scope,
    config=PopoverConfig::new(width=120.0, height=80.0),
    on_open=Some((_r, _p) => ()),
    on_close=Some(_reason => ()),
  ).unwrap()

  let tooltip = Tooltip::try_new(
    layer,
    owner=root_scope,
    clock=Some(() => 42L),
    on_open=Some((_t, _r, _p) => ()),
    on_close=Some(_reason => ()),
  ).unwrap()

  let split = SplitPane::try_new(
    rt,
    layout,
    scene,
    router,
    owner=root_scope,
    config=SplitPaneConfig::new(width=400.0, height=300.0, initial_size=150.0),
    on_change=Some(_geom => ()),
  ).unwrap()

  let scroll = ScrollView::try_new(
    rt,
    layout,
    scene,
    router,
    owner=root_scope,
    config=ScrollViewConfig::new(viewport_width=400.0, viewport_height=200.0),
    on_scroll=Some((_x, _y) => ()),
    on_cursor_change=Some(_c => ()),
  ).unwrap()

  // Before scope disposal: all callback slots are populated.
  assert_true(layer.on_track_text_node is Some(_))
  assert_true(menu.on_select is Some(_))
  assert_true(menu.on_open is Some(_))
  assert_true(menu.on_close is Some(_))
  assert_true(popover.on_open is Some(_))
  assert_true(popover.on_close is Some(_))
  assert_true(tooltip.clock is Some(_))
  assert_true(tooltip.on_open is Some(_))
  assert_true(tooltip.on_close is Some(_))
  assert_true(split.on_change is Some(_))
  assert_true(scroll.on_scroll is Some(_))
  assert_true(scroll.on_cursor_change is Some(_))

  // Disposing root_scope triggers OwnerScope::on_cleanup for every widget.
  root_scope.dispose()

  assert_true(layer.on_track_text_node is None)
  assert_true(layer.child_disposers.is_empty())
  assert_true(layer.viewport_listeners.is_empty())
  assert_true(layer.tooltip_tickers.is_empty())
  assert_true(layer.tooltip_pending_checks.is_empty())
  assert_true(menu.on_select is None)
  assert_true(menu.on_open is None)
  assert_true(menu.on_close is None)
  assert_true(menu.binding_disposers.is_empty())
  assert_true(popover.on_open is None)
  assert_true(popover.on_close is None)
  assert_true(popover.binding_disposers.is_empty())
  assert_true(tooltip.clock is None)
  assert_true(tooltip.on_open is None)
  assert_true(tooltip.on_close is None)
  assert_true(tooltip.binding_disposers.is_empty())
  assert_true(split.on_change is None)
  assert_true(scroll.on_scroll is None)
  assert_true(scroll.on_cursor_change is None)

  router.dispose()
  scene.dispose()
  assert_true(layout.diagnostics().is_clean())
  assert_true(scene.diagnostics().is_strictly_clean())
  assert_true(router.diagnostics().is_strictly_clean())
  assert_true(rt.diagnostics().is_clean())
}
