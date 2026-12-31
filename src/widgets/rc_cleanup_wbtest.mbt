///|
test "wb rc-cleanup: OverlayLayer, ContextMenu, Popover, Tooltip, SplitPane, and ScrollView clear all closure slots on OwnerScope::dispose" {
  let rt = @delta.Runtime::new()
  let root_scope = rt.create_scope()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.SceneGraph::new(rt)
  let router = @locus.PointerRouter::new(rt)
  let focus = @focus.FocusManager::new(rt)
  let root_focus = focus.register_node(focusable=true, scope=root_scope)
  let external_key_scope = rt.create_scope()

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
  let key_lid = menu.bind_key_navigation(
    focus,
    target=root_focus,
    scope=external_key_scope,
  )
  assert_true(key_lid.is_valid())
  assert_eq(focus.diagnostics().active_key_listeners, 1)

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
  split.set_on_pane_visibility_change(Some((_a, _b) => ()))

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

  // Before scope disposal: all callback slots are populated and scope-bound.
  assert_true(layer.on_track_text_node.get() is Some(_))
  assert_true(menu.on_select.is_alive())
  assert_true(menu.on_open.get() is Some(_))
  assert_true(menu.on_close.is_alive())
  assert_true(popover.on_open.get() is Some(_))
  assert_true(popover.on_close.is_alive())
  assert_true(tooltip.clock.get() is Some(_))
  assert_true(tooltip.on_open.get() is Some(_))
  assert_true(tooltip.on_close.is_alive())
  assert_true(split.on_change.is_alive())
  assert_true(split.on_pane_visibility_change.is_alive())
  assert_true(scroll.on_scroll.get() is Some(_))
  assert_true(scroll.on_cursor_change.is_alive())

  // Disposing root_scope triggers OwnerScope::on_cleanup and automatic @delta.Scoped* clearing.
  root_scope.dispose()

  assert_true(layer.on_track_text_node.get() is None)
  assert_false(layer.on_track_text_node.is_alive())
  assert_true(layer.child_disposers.is_empty())
  assert_true(layer.viewport_listeners.is_empty())
  assert_true(layer.tooltip_tickers.is_empty())
  assert_true(layer.tooltip_pending_checks.is_empty())
  assert_true(layer.auto_size_hooks.is_empty())
  assert_true(layer.auto_size_pending_checks.is_empty())
  assert_false(menu.on_select.is_alive())
  assert_true(menu.on_select.call("x") is None)
  assert_true(menu.on_open.get() is None)
  assert_false(menu.on_close.is_alive())
  assert_true(menu.on_close.call(Disposed) is None)
  assert_true(menu.binding_disposers.is_empty())
  assert_eq(focus.diagnostics().active_key_listeners, 0)
  assert_true(popover.on_open.get() is None)
  assert_false(popover.on_close.is_alive())
  assert_true(popover.on_close.call(Disposed) is None)
  assert_true(popover.binding_disposers.is_empty())
  assert_true(tooltip.clock.get() is None)
  assert_true(tooltip.on_open.get() is None)
  assert_false(tooltip.on_close.is_alive())
  assert_true(tooltip.on_close.call(Disposed) is None)
  assert_true(tooltip.binding_disposers.is_empty())
  assert_false(split.on_change.is_alive())
  assert_false(split.on_pane_visibility_change.is_alive())
  assert_true(split.on_pane_visibility_change.call((true, true)) is None)
  assert_true(scroll.on_scroll.get() is None)
  assert_false(scroll.on_scroll.is_alive())
  assert_false(scroll.on_cursor_change.is_alive())
  assert_true(scroll.on_cursor_change.call(@wire.CursorKind::Arrow) is None)

  external_key_scope.dispose()
  focus.dispose()
  router.dispose()
  scene.dispose()
  assert_true(focus.diagnostics().is_clean())
  assert_true(layout.diagnostics().is_clean())
  assert_true(scene.diagnostics().is_strictly_clean())
  assert_true(router.diagnostics().is_strictly_clean())
  assert_true(rt.diagnostics().is_clean())
}
