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
