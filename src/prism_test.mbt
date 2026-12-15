///|
test "workspace smoke check linking @delta, @layout, and @locus" {
  let rt = @delta.Runtime::new()
  let engine = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let scope = rt.create_scope()
  scope.with_scope(() => {
    let scene_node = scene.create_node(scope~)
    assert_true(scene.contains(scene_node))
    let root = engine.create_node(
      style=@layout.flex_column(),
      user_tag=scene_node.to_u64(),
      owner=scope,
    )
    assert_true(engine.is_alive(root))
    let handle = router.on(scene_node, Down, _ => (), scope~)
    assert_true(handle.is_valid())
  })
  scope.dispose()
  router.dispose()
  scene.dispose()
  assert_eq(@prism.version(), "0.1.0")
  assert_true(engine.diagnostics().is_clean())
  assert_true(scene.diagnostics().is_strictly_clean())
  assert_true(router.diagnostics().is_strictly_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "root package test facade smoke via @app.DesktopApp" {
  let app = @app.DesktopApp::new()
  app.register_custom_root(ctx => {
    ignore(@app.static_text(ctx, "Prism " + @prism.version()))
  })
  let handle = app.open_custom().unwrap()
  assert_true(app.last_drawn_texts(handle).contains("Prism 0.1.0"))
  ignore(app.close_window(handle).unwrap())
  assert_true(app.is_runtime_clean())
}
