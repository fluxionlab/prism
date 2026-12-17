///|
test "spine_native rejects missing vtable, invalid args, and unknown sessions without panic" {
  assert_eq(@spine_native.spine_active_session_count(), 0)
  // Without host vtable registered, create/render/dispatch fail cleanly.
  assert_eq(@spine_native.spine_create(0, 400.0, 300.0, 1.0), -2)
  assert_eq(@spine_native.spine_create(-1, 400.0, 300.0, 1.0), -2)
  assert_eq(@spine_native.spine_create(0, 0.0, 300.0, 1.0), -1)
  assert_eq(@spine_native.spine_create(0, 400.0, -5.0, 1.0), -1)
  assert_eq(@spine_native.spine_create(0, 400.0, 300.0, 0.0 / 0.0), -1)
  assert_eq(@spine_native.spine_create_utf16_probe(400.0, 300.0, 1.0), -2)
  assert_eq(@spine_native.spine_render_frame(999), -2)
  assert_eq(@spine_native.spine_dispatch_event_wire(999, b""), -2)
  assert_eq(@spine_native.spine_destroy(999), -3)
  assert_eq(@spine_native.spine_query_diagnostics(999), -3)
  assert_eq(@spine_native.spine_query_last_stats(999), -3)
  assert_eq(@spine_native.spine_active_session_count(), 0)
}

///|
test "spine_native preserves embedded NUL and Emoji UTF-16 surrogate pairs across #borrow" {
  let units = @spine_native.inspect_utf16_units("A\u{0000}😀")
  assert_eq(units, [0x0041, 0x0000, 0xD83D, 0xDE00])
}

///|
test "spine_native multi-window exports reject missing vtable, invalid args, and stale handles without panic" {
  assert_eq(@spine_native.window_active_count(), 0)
  assert_eq(@spine_native.runtime_is_clean(), 1)
  assert_eq(@spine_native.window_create(0, 400.0, 300.0, 1.0), 0UL)
  assert_eq(@spine_native.window_create(3, 0.0, 300.0, 1.0), 0UL)
  assert_eq(@spine_native.window_create(0, 400.0, 300.0, 0.0 / 0.0), 0UL)
  assert_eq(@spine_native.window_create_utf16_probe(400.0, 300.0, 1.0), 0UL)
  assert_eq(@spine_native.window_render_frame(0UL), -2)
  assert_eq(@spine_native.window_dispatch_event_wire(0UL, b""), -2)
  assert_eq(@spine_native.window_ack_frame(0UL, 0), -32)
  assert_eq(@spine_native.window_reject_frame(0UL, 0), -32)
  assert_eq(@spine_native.window_surface_lost(0UL), -32)
  assert_eq(@spine_native.window_destroy(0UL), -32)
  assert_eq(@spine_native.window_destroy(0x0000000100000001UL), -32)
  assert_eq(@spine_native.window_query_diagnostics(0UL), -32)
  assert_eq(@spine_native.window_query_last_stats(0UL), -32)
  assert_eq(@spine_native.window_set_platform(0UL, 0), -32)
  assert_eq(@spine_native.window_set_platform(0UL, -1), -1)
  assert_eq(@spine_native.window_set_platform(0UL, 2), -1)
  assert_eq(@spine_native.window_query_interaction_state(0UL), -32)
  assert_eq(@spine_native.window_query_ime_rect_for_range(0UL, 0, 1), -32)
  assert_eq(@spine_native.window_query_ime_substring(0UL, 0, 1), -32)
  assert_eq(@spine_native.window_query_workspace_snapshot(0UL), -32)
  assert_eq(@spine_native.window_create_image_probe(400.0, 300.0, 1.0), 0UL)
  assert_eq(@spine_native.window_request_image_full_reset(0UL), -32)
  assert_eq(
    @spine_native.window_register_image_rgba8(0UL, 0, 1, 1, 4, b"\x00\x00\x00\xFF"),
    -32,
  )
  assert_eq(@spine_native.window_register_image_encoded(0UL, 0, b""), -32)
  assert_eq(@spine_native.window_register_image_file(0UL, 0, b"a\x00"), -32)
  assert_eq(
    @spine_native.window_update_image_rgba8(0UL, 1, 1, 1, 4, b"\x00\x00\x00\xFF"),
    -32,
  )
  assert_eq(@spine_native.window_update_image_rgba8(0UL, 0, 1, 1, 4, b""), -1)
  assert_eq(@spine_native.window_update_image_encoded(0UL, 1, b""), -32)
  assert_eq(@spine_native.window_update_image_file(0UL, 1, b"a\x00"), -32)
  assert_eq(@spine_native.window_release_image(0UL, 1), -32)
  assert_eq(@spine_native.window_release_image(0UL, 0), -1)
  assert_eq(@spine_native.window_advance_clock(0UL, 0L), -32)
  assert_eq(@spine_native.window_advance_clock(0UL, -1L), -1)
  assert_eq(@spine_native.window_has_active_timers(0UL), -32)
  assert_eq(@spine_native.window_last_key_handled(0UL), -32)
  assert_eq(
    @spine_native.window_create_clock_probe_with_platform(400.0, 300.0, 1.0, 0),
    0UL,
  )
  assert_eq(
    @spine_native.window_create_clock_probe_with_platform(400.0, 300.0, 1.0, 9),
    0UL,
  )
  assert_eq(@spine_native.probe_configure_external_app(-1), -1)
  assert_eq(@spine_native.window_active_count(), 0)
  assert_eq(@spine_native.runtime_is_clean(), 1)
}

///|
test "spine_native public external root and initial WindowConfig registration lifecycle" {
  @spine_native.clear_registered_app_root()
  @spine_native.clear_initial_window_config()
  assert_false(@spine_native.has_registered_app_root())
  assert_eq(@spine_native.initial_window_config(), None)
  assert_eq(@spine_native.query_initial_window_config(), 0)

  @spine_native.register_app_root(ctx => {
    @app.static_text(ctx, "PublicRegisteredRoot").mount()
  })
  assert_true(@spine_native.has_registered_app_root())

  let cfg = @app.WindowConfig::onscreen(
    width=1120.0,
    height=700.0,
    scale_factor=2.0,
    title="External App Window",
    appearance=@app.WindowAppearance::Dark,
    vsync_coalescing=true,
    caret_blink_ms=500,
  )
  @spine_native.set_initial_window_config(cfg)
  assert_eq(@spine_native.initial_window_config(), Some(cfg))
  assert_eq(@spine_native.query_initial_window_config(), 0)

  @spine_native.clear_registered_app_root()
  @spine_native.clear_initial_window_config()
  assert_false(@spine_native.has_registered_app_root())
  assert_eq(@spine_native.initial_window_config(), None)
  assert_eq(@spine_native.query_initial_window_config(), 0)
  assert_eq(@spine_native.runtime_is_clean(), 1)
}
