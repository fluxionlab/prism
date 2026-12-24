///|
priv struct RecordingTextMeasurer {
  inner : @layout.VirtualTextMeasurer
  measured_texts : Array[String]
}

///|
fn RecordingTextMeasurer::new() -> RecordingTextMeasurer {
  { inner: @layout.VirtualTextMeasurer::new(), measured_texts: [] }
}

///|
impl @layout.TextMeasurer for RecordingTextMeasurer with fn measure(
  self,
  text,
  style,
  avail_w,
  avail_h,
) {
  self.measured_texts.push(text)
  self.inner.measure(text, style, avail_w, avail_h)
}

///|
impl @layout.TextMeasurer for RecordingTextMeasurer with fn release(self, id) {
  self.inner.release(id)
}

///|
impl @layout.TextLayoutQuery for RecordingTextMeasurer with fn caret_rect(
  self,
  id,
  offset_utf16,
) {
  self.inner.caret_rect(id, offset_utf16)
}

///|
impl @layout.TextLayoutQuery for RecordingTextMeasurer with fn selection_rects(
  self,
  id,
  start_utf16,
  end_utf16,
) {
  self.inner.selection_rects(id, start_utf16, end_utf16)
}

///|
impl @layout.TextLayoutQuery for RecordingTextMeasurer with fn hit_test_point(
  self,
  id,
  local_point,
) {
  self.inner.hit_test_point(id, local_point)
}

///|
fn repeat_bullet(n : Int32) -> String {
  let buf = StringBuilder(capacity=n)
  for _i = 0; _i < n; _i = _i + 1 {
    buf.write_char('\u{2022}')
  }
  buf.to_string()
}

///|
test "M-02.1 EditorConfig & TextEditorState secure API, clipboard block, and word-boundary side-channel elimination" {
  // 1. EditorConfig constructors & accessors.
  let cfg_default = @editor.EditorConfig::default()
  assert_false(cfg_default.is_secure())
  assert_false(cfg_default.single_line)

  let cfg_sec_default = @editor.EditorConfig::secure()
  assert_true(cfg_sec_default.is_secure())
  assert_true(cfg_sec_default.single_line)
  assert_eq(cfg_sec_default.max_undo_history, 256)

  let cfg_sec_multi = @editor.EditorConfig::secure(
    single_line=false,
    max_undo_history=64,
  )
  assert_true(cfg_sec_multi.is_secure())
  assert_false(cfg_sec_multi.single_line)
  assert_eq(cfg_sec_multi.max_undo_history, 64)

  let cfg_new = @editor.EditorConfig::new(single_line=false, secure=true)
  assert_true(cfg_new.is_secure())
  assert_false(cfg_new.single_line)

  // 2. Single-line secure API key with spaces, hyphens, and punctuation.
  let secret = "sk-live 1234-abcd!"
  let st = @editor.TextEditorState::new(
    initial_text=secret,
    config=@editor.EditorConfig::secure(),
  )
  assert_true(st.is_secure())
  assert_true(st.is_single_line())
  assert_eq(st.committed_text(), secret)
  assert_eq(st.display_text(), secret)
  assert_false(st.set_secure(true))
  assert_true(st.set_secure(false))
  assert_true(st.is_single_line())
  assert_false(st.is_secure())
  assert_true(st.set_secure(true))
  assert_true(st.is_single_line())

  // 3. Word selection & movement must treat entire line as one indivisible chunk.
  let full_range = @editor.TextRange::new(0, secret.length())
  assert_eq(st.select_word_at(0), full_range)
  assert_eq(st.select_word_at(5), full_range)
  assert_eq(st.select_word_at(8), full_range)
  assert_eq(st.select_word_at(14), full_range)

  // move_word_left / move_word_right never stop at hyphens or spaces.
  st.set_caret(secret.length())
  assert_true(st.move_word_left())
  assert_eq(st.caret_offset(), 0)
  assert_false(st.move_word_left())
  assert_true(st.move_word_right())
  assert_eq(st.caret_offset(), secret.length())
  assert_false(st.move_word_right())

  // From middle of line, move_word_left jumps to 0 and move_word_right jumps to end.
  st.set_caret(9)
  assert_true(st.move_word_left(extend_selection=true))
  assert_eq(st.selection(), @editor.TextSelection::new(9, 0))
  st.set_caret(9)
  assert_true(st.move_word_right(extend_selection=true))
  assert_eq(st.selection(), @editor.TextSelection::new(9, secret.length()))

  // 4. Copy & cut strictly disabled in secure mode (no clipboard, no edit, no Undo, no version bump).
  st.select_all()
  let ver_before = st.edit_version()
  let undo_before = st.undo_depth()
  assert_eq(st.copy(), None)
  assert_eq(st.cut(), None)
  assert_eq(st.committed_text(), secret)
  assert_eq(st.selected_range(), full_range)
  assert_eq(st.edit_version(), ver_before)
  assert_eq(st.undo_depth(), undo_before)

  // Composition active during cut() still returns None without finalizing or mutating.
  st.set_caret(secret.length())
  st.set_marked_text("xyz", 0, 3)
  assert_true(st.has_marked_text())
  assert_eq(st.copy(), None)
  assert_eq(st.cut(), None)
  assert_true(st.has_marked_text())
  assert_eq(st.marked_text(), "xyz")
  ignore(st.cancel_composition())

  // 5. Paste, Backspace, Delete, and delete_word_* still work normally.
  st.select_all()
  assert_true(st.paste("ab-cd ef"))
  assert_eq(st.committed_text(), "ab-cd ef")
  assert_true(st.delete_backward())
  assert_eq(st.committed_text(), "ab-cd e")
  st.set_caret(0)
  assert_true(st.delete_forward())
  assert_eq(st.committed_text(), "b-cd e")

  // delete_word_backward / delete_word_forward preserve non-collapsed selection semantics.
  st.set_selection(1, 4)
  assert_true(st.delete_word_backward())
  assert_eq(st.committed_text(), "b e")
  st.set_selection(0, 2)
  assert_true(st.delete_word_forward())
  assert_eq(st.committed_text(), "e")

  // delete_word_backward from end clears whole line in one step; delete_word_forward from start clears whole line.
  st.set_text("foo-bar baz")
  assert_true(st.delete_word_backward())
  assert_eq(st.committed_text(), "")
  st.set_text("foo-bar baz")
  st.set_caret(0)
  assert_true(st.delete_word_forward())
  assert_eq(st.committed_text(), "")

  // Composition finalization preserved on move_word_* and delete_word_* (REV-02).
  st.set_text("abc def")
  st.set_marked_text("ghi", 3, 3)
  assert_true(st.move_word_left())
  assert_false(st.has_marked_text())
  assert_eq(st.committed_text(), "abc defghi")
  assert_eq(st.caret_offset(), 0)

  st.set_caret(st.utf16_len())
  st.set_marked_text("!", 1, 1)
  assert_true(st.delete_word_backward())
  assert_false(st.has_marked_text())
  assert_eq(st.committed_text(), "")

  // 6. Multi-line secure word movement & deletion cross \r\n and \n cleanly without getting stuck.
  let multi = @editor.TextEditorState::new(
    initial_text="ab cd\r\nef-gh\n\nij kl",
    config=@editor.EditorConfig::secure(single_line=false),
  )
  // Layout offsets:
  // "ab cd" -> [0, 5), "\r\n" -> [5, 7), "ef-gh" -> [7, 12), "\n" -> [12, 13), "" -> [13, 13), "\n" -> [13, 14), "ij kl" -> [14, 19)
  assert_eq(multi.select_word_at(2), @editor.TextRange::new(0, 5))
  assert_eq(multi.select_word_at(9), @editor.TextRange::new(7, 12))
  assert_eq(multi.select_word_at(13), @editor.TextRange::new(13, 13))
  assert_eq(multi.select_word_at(16), @editor.TextRange::new(14, 19))

  // Walk backward from end to BOF: 19 -> 14 -> 13 -> 12 -> 7 -> 5 -> 0
  multi.set_caret(19)
  assert_true(multi.move_word_left())
  assert_eq(multi.caret_offset(), 14)
  assert_true(multi.move_word_left())
  assert_eq(multi.caret_offset(), 13)
  assert_true(multi.move_word_left())
  assert_eq(multi.caret_offset(), 12)
  assert_true(multi.move_word_left())
  assert_eq(multi.caret_offset(), 7)
  assert_true(multi.move_word_left())
  assert_eq(multi.caret_offset(), 5)
  assert_true(multi.move_word_left())
  assert_eq(multi.caret_offset(), 0)
  assert_false(multi.move_word_left())

  // Walk forward from BOF to EOF: 0 -> 5 -> 7 -> 12 -> 13 -> 14 -> 19
  assert_true(multi.move_word_right())
  assert_eq(multi.caret_offset(), 5)
  assert_true(multi.move_word_right())
  assert_eq(multi.caret_offset(), 7)
  assert_true(multi.move_word_right())
  assert_eq(multi.caret_offset(), 12)
  assert_true(multi.move_word_right())
  assert_eq(multi.caret_offset(), 13)
  assert_true(multi.move_word_right())
  assert_eq(multi.caret_offset(), 14)
  assert_true(multi.move_word_right())
  assert_eq(multi.caret_offset(), 19)
  assert_false(multi.move_word_right())

  // delete_word_backward at line start (7) deletes the \r\n cluster [5, 7).
  multi.set_caret(7)
  assert_true(multi.delete_word_backward())
  assert_eq(multi.committed_text(), "ab cdef-gh\n\nij kl")
  assert_eq(multi.caret_offset(), 5)

  // delete_word_forward at line end (10) deletes the \n cluster [10, 11).
  multi.set_caret(10)
  assert_true(multi.delete_word_forward())
  assert_eq(multi.committed_text(), "ab cdef-gh\nij kl")
  assert_eq(multi.caret_offset(), 10)
}

///|
test "M-02.1 TextEditorView UTF-16 1:1 masking, zero plaintext to LayoutEngine, runtime toggle, drag & vertical navigation" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let measurer = RecordingTextMeasurer::new()
  let scope = rt.create_scope()

  // Initial text contains ASCII, spaces, hyphen, Emoji surrogate pair (2 UTF-16), ZWJ Emoji (11 UTF-16), \r\n and \n.
  let emoji_zwj = "👨\u{200D}👩\u{200D}👧\u{200D}👦"
  assert_eq(emoji_zwj.length(), 11)
  let initial_secret = "sk-12 😀\r\n" + emoji_zwj + "\nend-99"
  let expected_masked = repeat_bullet(8) +
    "\r\n" +
    repeat_bullet(11) +
    "\n" +
    repeat_bullet(6)
  assert_eq(initial_secret.length(), expected_masked.length())

  let style = @editor.EditorViewStyle::new(
    box_style=@layout.flex_column().with_size(
      @layout.px(320.0),
      @layout.px(120.0),
    ),
    text_style=@layout.TextStyle::new(font_size=14.0),
  )
  let view = @editor.TextEditorView::new(
    rt,
    layout,
    scene,
    router,
    measurer,
    state=@editor.TextEditorState::new(
      initial_text=initial_secret,
      config=@editor.EditorConfig::secure(single_line=false),
    ),
    style~,
    scene_parent=scene.root(),
    scope~,
  )
  assert_true(view.is_valid())
  assert_true(view.is_secure())
  assert_eq(view.committed_text(), initial_secret)
  assert_eq(view.display_text(), initial_secret)
  assert_eq(view.rendered_display_text(), expected_masked)

  // Initial mount layout compute: measurer must NEVER receive any plaintext.
  ignore(
    view.compute_and_sync(
      @layout.AvailableSpace::definite(320.0),
      @layout.AvailableSpace::definite(120.0),
      measurer,
    ),
  )
  assert_true(measurer.measured_texts.length() > 0)
  for s in measurer.measured_texts {
    assert_eq(s, expected_masked)
    assert_false(s.contains("sk-12"))
    assert_false(s.contains("end-99"))
  }

  // set_style changing font_size must still write masked text (site 2).
  measurer.measured_texts.clear()
  let bigger_style = @editor.EditorViewStyle::new(
    box_style=@layout.flex_column().with_size(
      @layout.px(320.0),
      @layout.px(120.0),
    ),
    text_style=@layout.TextStyle::new(font_size=18.0),
  )
  view.set_style(bigger_style)
  ignore(
    view.compute_and_sync(
      @layout.AvailableSpace::definite(320.0),
      @layout.AvailableSpace::definite(120.0),
      measurer,
    ),
  )
  assert_true(measurer.measured_texts.length() > 0)
  for s in measurer.measured_texts {
    assert_eq(s, expected_masked)
  }

  // Vertical movement (move_up / move_down / move_page_up / move_page_down) uses layout query (preferred_x set).
  view.set_caret(initial_secret.length())
  assert_true(view.move_up())
  assert_true(view.state().preferred_x() is Some(_))
  assert_true(view.move_up())
  assert_true(view.state().preferred_x() is Some(_))
  assert_true(view.move_down())
  assert_true(view.move_page_up())
  assert_true(view.move_page_down())

  // Double-click, Shift+double-click, and double-click drag in secure mode never split at hyphen/space.
  ignore(scene.flush_frame(viewport=@locus.Rect::new(0.0, 0.0, 800.0, 600.0)))
  let c_line0 = view.ime_candidate_world_rect(offset=2).unwrap()
  let c_line2 = view
    .ime_candidate_world_rect(offset=initial_secret.length() - 2)
    .unwrap()
  // Double-click on line 0 ("sk-12 😀") selects entire line 0 [0, 8), not "sk".
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(
        @locus.Vec2::new(c_line0.min_x() + 1.0, c_line0.min_y() + 4.0),
        pointer_id=1,
        button=@locus.MouseButton::Left,
        click_count=2,
      ),
    ),
  )
  assert_eq(view.state().selected_range(), @editor.TextRange::new(0, 8))
  // Drag across to line 2 while in Word drag granularity selects [0, len] (no stale drag!).
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(
        @locus.Vec2::new(c_line2.min_x() + 1.0, c_line2.min_y() + 4.0),
        pointer_id=1,
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  assert_eq(
    view.state().selected_range(),
    @editor.TextRange::new(0, initial_secret.length()),
  )
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::up(
        @locus.Vec2::new(c_line2.min_x() + 1.0, c_line2.min_y() + 4.0),
        pointer_id=1,
        button=@locus.MouseButton::Left,
      ),
    ),
  )

  // Shift + double-click from anchor inside line 0 to line 2 selects whole lines [0, len].
  view.set_caret(1)
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(
        @locus.Vec2::new(c_line2.min_x() + 1.0, c_line2.min_y() + 4.0),
        pointer_id=2,
        button=@locus.MouseButton::Left,
        click_count=2,
        modifiers=@locus.KeyModifiers::new(shift=true),
      ),
    ),
  )
  assert_eq(
    view.state().selected_range(),
    @editor.TextRange::new(0, initial_secret.length()),
  )
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::up(
        @locus.Vec2::new(c_line2.min_x() + 1.0, c_line2.min_y() + 4.0),
        pointer_id=2,
        button=@locus.MouseButton::Left,
      ),
    ),
  )

  // Single-click + drag selects exact character range (proves is_drag_state_stale == false).
  let c0 = view.ime_candidate_world_rect(offset=0).unwrap()
  let c5 = view.ime_candidate_world_rect(offset=5).unwrap()
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(
        @locus.Vec2::new(c0.min_x() + 0.5, c0.min_y() + 4.0),
        pointer_id=3,
        button=@locus.MouseButton::Left,
        click_count=1,
      ),
    ),
  )
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(
        @locus.Vec2::new(c5.min_x() + 0.5, c5.min_y() + 4.0),
        pointer_id=3,
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  assert_eq(view.state().selected_range(), @editor.TextRange::new(0, 5))
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::up(
        @locus.Vec2::new(c5.min_x() + 0.5, c5.min_y() + 4.0),
        pointer_id=3,
        button=@locus.MouseButton::Left,
      ),
    ),
  )

  // Runtime toggle set_secure(false) clears preferred_x, writes plaintext to layout, marks visuals dirty.
  view.set_caret(initial_secret.length())
  ignore(view.move_up())
  assert_true(view.state().preferred_x() is Some(_))
  measurer.measured_texts.clear()
  assert_true(view.set_secure(false))
  assert_false(view.is_secure())
  assert_eq(view.state().preferred_x(), None)
  assert_true(view.needs_visual_sync())
  assert_eq(view.rendered_display_text(), initial_secret)
  ignore(
    view.compute_and_sync(
      @layout.AvailableSpace::definite(320.0),
      @layout.AvailableSpace::definite(120.0),
      measurer,
    ),
  )
  assert_true(measurer.measured_texts.contains(initial_secret))

  // Toggle back to secure(true) immediately re-masks layout.
  measurer.measured_texts.clear()
  assert_true(view.set_secure(true))
  assert_true(view.is_secure())
  assert_true(view.needs_visual_sync())
  ignore(
    view.compute_and_sync(
      @layout.AvailableSpace::definite(320.0),
      @layout.AvailableSpace::definite(120.0),
      measurer,
    ),
  )
  for s in measurer.measured_texts {
    assert_eq(s, expected_masked)
  }

  // Rejected view on dead scope returns !is_valid() cleanly without leaking.
  let dead_scope = rt.create_scope()
  dead_scope.dispose()
  let rejected = @editor.TextEditorView::new(
    rt,
    layout,
    scene,
    router,
    measurer,
    state=@editor.TextEditorState::new(
      initial_text="nope",
      config=@editor.EditorConfig::secure(),
    ),
    scope=dead_scope,
  )
  assert_false(rejected.is_valid())
  assert_false(rejected.set_secure(false))

  scope.dispose()
  cleanup_full_stack(rt, layout, scene, router, measurer.inner)
}
