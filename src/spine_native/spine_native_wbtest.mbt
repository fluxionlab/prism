///|
test "REQ-05 / F-03 wbtest: rejected < 100 calls never overwrite built-in 0..4 roots and initial_appearance propagates to all window kinds" {
  assert_eq(probe_configure_external_app(0), 0)

  // Attempt to overwrite/unregister built-in kind 0 (counter_app_root) must be ignored.
  let mut hijacked = false
  register_app_root_for_kind(0, _ctx => hijacked = true)
  assert_false(has_registered_app_root_for_kind(0))
  assert_false(unregister_app_root_for_kind(0))
  assert_true(registry.desktop.has_root(0))
  assert_true(registry.desktop.has_root(4))

  // Default appearance when no initial_window_config is set is System.
  assert_eq(current_initial_appearance(), @app.WindowAppearance::System)

  // Configure Dark initial_window_config and verify built-in kind 0 + custom kind 101 both inherit Dark.
  set_initial_window_config(
    @app.WindowConfig::onscreen(
      width=400.0,
      height=240.0,
      appearance=@app.WindowAppearance::Dark,
    ),
  )
  assert_eq(current_initial_appearance(), @app.WindowAppearance::Dark)

  let observed_101 : Ref[@app.WindowAppearance?] = Ref(None)
  register_app_root_for_kind(101, ctx => {
    observed_101.val = Some(ctx.window_appearance())
  })

  let measurer = @app.ShapedTextPool::new()
  let h0 = registry.desktop
    .create_window_by_kind(
      0,
      width=320.0,
      height=200.0,
      scale_factor=1.0,
      appearance=current_initial_appearance(),
    )
    .unwrap()
  assert_false(hijacked)
  let h101 = registry.desktop
    .create_window_by_kind(
      101,
      width=320.0,
      height=200.0,
      scale_factor=1.0,
      platform=@focus.PlatformKind::MacOS,
      appearance=current_initial_appearance(),
    )
    .unwrap()
  assert_eq(observed_101.val, Some(@app.WindowAppearance::Dark))
  ignore(registry.desktop.destroy_window_wire(h0, measurer).unwrap())
  ignore(registry.desktop.destroy_window_wire(h101, measurer).unwrap())

  // Switch initial_window_config to Light and re-verify custom kind 101 mounts with Light.
  set_initial_window_config(
    @app.WindowConfig::onscreen(
      width=400.0,
      height=240.0,
      appearance=@app.WindowAppearance::Light,
    ),
  )
  assert_eq(current_initial_appearance(), @app.WindowAppearance::Light)
  let h101_light = registry.desktop
    .create_window_by_kind(
      101,
      width=320.0,
      height=200.0,
      scale_factor=1.0,
      platform=@focus.PlatformKind::Windows,
      appearance=current_initial_appearance(),
    )
    .unwrap()
  assert_eq(observed_101.val, Some(@app.WindowAppearance::Light))
  ignore(registry.desktop.destroy_window_wire(h101_light, measurer).unwrap())

  assert_eq(probe_configure_external_app(0), 0)
  assert_eq(current_initial_appearance(), @app.WindowAppearance::System)
  assert_eq(runtime_is_clean(), 1)
}
