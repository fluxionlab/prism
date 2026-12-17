///|
fn assert_no_lone_surrogates(text : String) -> Unit raise {
  let len = text.length()
  let mut i : Int32 = 0
  while i < len {
    let cu = text.code_unit_at(i).to_int()
    if @editor.is_high_surrogate(cu) {
      assert_true(i + 1 < len)
      let lo = text.code_unit_at(i + 1).to_int()
      assert_true(@editor.is_low_surrogate(lo))
      i = i + 2
    } else {
      assert_false(@editor.is_low_surrogate(cu))
      i = i + 1
    }
  }
}

///|
fn assert_state_boundaries(state : @editor.TextEditorState) -> Unit raise {
  let committed = state.committed_text()
  let display = state.display_text()
  assert_no_lone_surrogates(committed)
  assert_no_lone_surrogates(display)
  let sel = state.selection()
  assert_true(@editor.is_cluster_boundary(display, sel.anchor))
  assert_true(@editor.is_cluster_boundary(display, sel.focus))
  match state.marked_range() {
    Some(r) => {
      assert_true(@editor.is_cluster_boundary(display, r.start))
      assert_true(@editor.is_cluster_boundary(display, r.end))
    }
    None => ()
  }
}

///|
test "R5: UTF-16 cluster boundaries preserve Emoji surrogate pairs, CRLF, and lone CR" {
  // "a" [0..1), "😀" [1..3), "\r\n" [3..5), "中" [5..6), "\r" [6..7), "🚀" [7..9)
  let s = "a😀\r\n中\r🚀"
  assert_eq(@editor.utf16_len(s), 9)
  assert_eq(@editor.cluster_count(s), 6)

  // Boundary predicate: interior of "😀" (2) and "\r\n" (4) are NOT boundaries.
  assert_true(@editor.is_cluster_boundary(s, 0))
  assert_true(@editor.is_cluster_boundary(s, 1))
  assert_false(@editor.is_cluster_boundary(s, 2))
  assert_true(@editor.is_cluster_boundary(s, 3))
  assert_false(@editor.is_cluster_boundary(s, 4))
  assert_true(@editor.is_cluster_boundary(s, 5))
  assert_true(@editor.is_cluster_boundary(s, 6))
  assert_true(@editor.is_cluster_boundary(s, 7))
  assert_false(@editor.is_cluster_boundary(s, 8))
  assert_true(@editor.is_cluster_boundary(s, 9))
  assert_false(@editor.is_cluster_boundary(s, -1))
  assert_false(@editor.is_cluster_boundary(s, 10))

  // Snapping downward & upward with out-of-bounds clamping.
  assert_eq(@editor.snap_utf16_down(s, -5), 0)
  assert_eq(@editor.snap_utf16_down(s, 2), 1)
  assert_eq(@editor.snap_utf16_down(s, 4), 3)
  assert_eq(@editor.snap_utf16_down(s, 8), 7)
  assert_eq(@editor.snap_utf16_down(s, 99), 9)

  assert_eq(@editor.snap_utf16_up(s, -5), 0)
  assert_eq(@editor.snap_utf16_up(s, 2), 3)
  assert_eq(@editor.snap_utf16_up(s, 4), 5)
  assert_eq(@editor.snap_utf16_up(s, 8), 9)
  assert_eq(@editor.snap_utf16_up(s, 99), 9)

  // Forward and backward stepping across every cluster.
  assert_eq(@editor.next_cluster_boundary(s, 0), 1)
  assert_eq(@editor.next_cluster_boundary(s, 1), 3)
  assert_eq(@editor.next_cluster_boundary(s, 2), 3)
  assert_eq(@editor.next_cluster_boundary(s, 3), 5)
  assert_eq(@editor.next_cluster_boundary(s, 4), 5)
  assert_eq(@editor.next_cluster_boundary(s, 5), 6)
  assert_eq(@editor.next_cluster_boundary(s, 6), 7)
  assert_eq(@editor.next_cluster_boundary(s, 7), 9)
  assert_eq(@editor.next_cluster_boundary(s, 9), 9)

  assert_eq(@editor.prev_cluster_boundary(s, 9), 7)
  assert_eq(@editor.prev_cluster_boundary(s, 8), 6)
  assert_eq(@editor.prev_cluster_boundary(s, 7), 6)
  assert_eq(@editor.prev_cluster_boundary(s, 6), 5)
  assert_eq(@editor.prev_cluster_boundary(s, 5), 3)
  assert_eq(@editor.prev_cluster_boundary(s, 3), 1)
  assert_eq(@editor.prev_cluster_boundary(s, 1), 0)
  assert_eq(@editor.prev_cluster_boundary(s, 0), 0)

  // Slicing with unaligned interior offsets expands to whole clusters.
  assert_eq(@editor.slice_utf16(s, 2, 4), "😀\r\n")
  assert_eq(@editor.slice_utf16(s, 1, 2), "😀")
  assert_eq(@editor.slice_utf16(s, 3, 4), "\r\n")
  assert_eq(@editor.slice_utf16(s, 8, 9), "🚀")
  assert_eq(@editor.slice_utf16(s, 4, 4), "")

  // Editor state enforces cluster boundaries on unaligned set_caret / set_selection / delete.
  let ed = @editor.TextEditorState::new(initial_text=s)
  ed.set_caret(2)
  assert_eq(ed.caret_offset(), 1)
  assert_state_boundaries(ed)

  ed.set_selection(2, 4)
  assert_eq(ed.selection(), @editor.TextSelection::new(1, 5))
  assert_eq(ed.selected_text(), "😀\r\n")
  assert_state_boundaries(ed)

  // Backspace deletes entire Emoji & entire CRLF in one press.
  ed.set_caret(9)
  assert_true(ed.delete_backward())
  assert_eq(ed.committed_text(), "a😀\r\n中\r")
  assert_state_boundaries(ed)
  assert_true(ed.delete_backward()) // lone CR
  assert_eq(ed.committed_text(), "a😀\r\n中")
  assert_true(ed.delete_backward()) // 中
  assert_eq(ed.committed_text(), "a😀\r\n")
  assert_true(ed.delete_backward()) // entire \r\n
  assert_eq(ed.committed_text(), "a😀")
  assert_true(ed.delete_backward()) // entire 😀
  assert_eq(ed.committed_text(), "a")
  assert_state_boundaries(ed)

  // Delete forward deletes entire Emoji & CRLF in one press.
  let ed2 = @editor.TextEditorState::new(initial_text="😀\r\nb")
  ed2.set_caret(0)
  assert_true(ed2.delete_forward())
  assert_eq(ed2.committed_text(), "\r\nb")
  assert_true(ed2.delete_forward())
  assert_eq(ed2.committed_text(), "b")
  assert_state_boundaries(ed2)

  // Inserting \r immediately before \n snaps caret onto a valid cluster boundary.
  let ed3 = @editor.TextEditorState::new(initial_text="\n")
  ed3.set_caret(0)
  assert_true(ed3.insert_text("\r"))
  assert_eq(ed3.committed_text(), "\r\n")
  assert_state_boundaries(ed3)
}

///|
test "R5: single-line mode filters newlines across all edit and IME paths" {
  let cfg = @editor.EditorConfig::new(single_line=true)
  let ed = @editor.TextEditorState::new(
    initial_text="a😀\r\nb\nc\rd",
    config=cfg,
  )
  assert_true(ed.is_single_line())
  assert_eq(ed.committed_text(), "a😀bcd")
  assert_state_boundaries(ed)

  assert_false(ed.insert_newline())
  assert_eq(ed.committed_text(), "a😀bcd")

  assert_true(ed.insert_text("\nX\r\n"))
  assert_eq(ed.committed_text(), "a😀bcdX")

  assert_true(ed.paste("1\r\n2\n3"))
  assert_eq(ed.committed_text(), "a😀bcdX123")

  ed.set_marked_text("你\n好\r\n", 1, 2)
  assert_eq(ed.marked_text(), "你好")
  assert_true(ed.commit_composition(text="世\r\n界"))
  assert_eq(ed.committed_text(), "a😀bcdX123世界")

  let ver = ed.edit_version()
  assert_eq(
    ed.apply_external_text("ext\r\nline", ver),
    @editor.ExternalSyncResult::Applied,
  )
  assert_eq(ed.committed_text(), "extline")
  assert_state_boundaries(ed)
}

///|
test "R5: character, word, line, document navigation and Shift directional selection" {
  // Mixed ASCII, punctuation, whitespace, CJK, Emoji, and CRLF.
  let text = "hello, 世界! 😀\r\nfoo_123  bar"
  let ed = @editor.TextEditorState::new(initial_text=text)

  // Doc start & Shift+Right across clusters.
  assert_true(ed.move_doc_start())
  assert_eq(ed.caret_offset(), 0)
  assert_true(ed.move_right(extend_selection=true))
  assert_true(ed.move_right(extend_selection=true))
  assert_eq(ed.selection(), @editor.TextSelection::new(0, 2))
  assert_false(ed.selection().is_backward())
  assert_eq(ed.selected_text(), "he")

  // Unshifted move_left collapses to start, unshifted move_right collapses to end.
  assert_true(ed.move_left())
  assert_eq(ed.selection(), @editor.TextSelection::caret(0))
  ed.set_selection(0, 5)
  assert_true(ed.move_right())
  assert_eq(ed.selection(), @editor.TextSelection::caret(5))

  // Word navigation right across ASCII -> punct -> CJK -> punct -> Emoji -> CRLF -> ASCII -> ASCII.
  ed.set_caret(0)
  let stops_right : Array[Int32] = []
  while ed.move_word_right() {
    stops_right.push(ed.caret_offset())
    assert_state_boundaries(ed)
  }
  // "hello" (5), "," (6), " 世界" (9), "!" (10), " 😀" (13), "\r\n" (15), "foo_123" (22), "  bar" (27)
  assert_eq(stops_right, [5, 6, 9, 10, 13, 15, 22, 27])

  // Word navigation left back to 0.
  let stops_left : Array[Int32] = []
  while ed.move_word_left() {
    stops_left.push(ed.caret_offset())
    assert_state_boundaries(ed)
  }
  // "bar" (24), "foo_123" (15), "\r\n" (13), "😀" (11), "!" (9), "世界" (7), "," (5), "hello" (0)
  assert_eq(stops_left, [24, 15, 13, 11, 9, 7, 5, 0])

  // Backward selection crossing anchor flips direction cleanly.
  ed.set_caret(5)
  assert_true(ed.move_left(extend_selection=true))
  assert_true(ed.move_left(extend_selection=true))
  assert_eq(ed.selection(), @editor.TextSelection::new(5, 3))
  assert_true(ed.selection().is_backward())
  assert_eq(ed.selected_text(), "lo")
  // Extending right past anchor flips to forward selection.
  assert_true(ed.move_word_right(extend_selection=true))
  assert_true(ed.move_word_right(extend_selection=true))
  assert_false(ed.selection().is_backward())
  assert_eq(ed.selection(), @editor.TextSelection::new(5, 6))
  assert_eq(ed.selected_text(), ",")

  // Line start / line end with CRLF.
  ed.set_caret(2)
  assert_true(ed.move_line_end())
  assert_eq(ed.caret_offset(), 13) // immediately before \r\n
  assert_true(ed.move_line_start(extend_selection=true))
  assert_eq(ed.selected_text(), "hello, 世界! 😀")

  ed.set_caret(20)
  assert_true(ed.move_line_start())
  assert_eq(ed.caret_offset(), 15) // immediately after \r\n
  assert_true(ed.move_line_end(extend_selection=true))
  assert_eq(ed.selected_text(), "foo_123  bar")

  // delete_word_backward / delete_word_forward.
  let ed_del = @editor.TextEditorState::new(initial_text="hello 世界 😀")
  assert_true(ed_del.delete_word_backward())
  assert_eq(ed_del.committed_text(), "hello 世界 ")
  assert_true(ed_del.delete_word_backward())
  assert_eq(ed_del.committed_text(), "hello ")
  ed_del.set_caret(0)
  assert_true(ed_del.delete_word_forward())
  assert_eq(ed_del.committed_text(), " ")
  assert_state_boundaries(ed_del)
}

///|
test "R5: multi-line vertical navigation preserves preferred_column and visual preferred_x" {
  // 1. Pure-data logical line mode across Emoji + short line + empty line + CRLF.
  // "a"(0..1) "😀"(1..3) "b"(3..4) "c"(4..5) "d"(5..6) "e"(6..7) "\r\n"(7..9)
  // "xy"(9..11) "\n"(11..12) ""(12..12) "\n"(12..13) "123456"(13..19)
  let logical = "a😀bcde\r\nxy\n\n123456"
  let ed = @editor.TextEditorState::new(initial_text=logical)
  // Start at cluster col 4 on line 0: caret at 5 (before 'd').
  ed.set_caret(5)
  assert_true(ed.move_down())
  // Line 1 is "xy" at [9..11), clamped to end = 11.
  assert_eq(ed.caret_offset(), 11)
  assert_true(ed.move_down())
  // Line 2 is empty at [12..12).
  assert_eq(ed.caret_offset(), 12)
  assert_true(ed.move_down())
  // Line 3 is "123456" at [13..19), restored to col 4 -> offset 17.
  assert_eq(ed.caret_offset(), 17)
  // Moving down on last line goes to EOF (19).
  assert_true(ed.move_down())
  assert_eq(ed.caret_offset(), 19)
  // Moving up from line 3 back to line 0 with Shift extends selection.
  ed.set_caret(17)
  assert_true(ed.move_up(extend_selection=true))
  assert_eq(ed.selection(), @editor.TextSelection::new(17, 12))
  assert_true(ed.move_up(extend_selection=true))
  assert_eq(ed.selection(), @editor.TextSelection::new(17, 11))
  assert_true(ed.move_up(extend_selection=true))
  assert_eq(ed.selection(), @editor.TextSelection::new(17, 5))
  // Up on line 0 extends to BOF (0).
  assert_true(ed.move_up(extend_selection=true))
  assert_eq(ed.selection(), @editor.TextSelection::new(17, 0))

  // 2. Layout-assisted visual preferred_x using @layout.VirtualTextMeasurer.
  let measurer = @layout.VirtualTextMeasurer::new()
  let style = @layout.TextStyle::new(
    font_size=16.0,
    wrap=@layout.TextWrap::Wrap,
  )

  // Hard-wrapped mixed-width text: line 0 "abcdef" (48px), line 1 "ab" (16px), line 2 "中文测试" (64px)
  let text_hard = "abcdef\nab\n中文测试"
  let m_hard = measurer.measure(
    text_hard,
    style,
    @layout.AvailableSpace::max_content(),
    @layout.AvailableSpace::max_content(),
  )
  let sid_hard = m_hard.shaped_text_id()
  let ed_vis = @editor.TextEditorState::new(initial_text=text_hard)
  ed_vis.set_caret(5) // x = 40.0 on line 0
  assert_eq(ed_vis.preferred_x(), None)

  assert_true(ed_vis.move_down_with_layout(sid_hard, measurer))
  assert_eq(ed_vis.preferred_x(), Some(40.0))
  assert_eq(ed_vis.caret_offset(), 9) // end of "ab"

  assert_true(ed_vis.move_down_with_layout(sid_hard, measurer))
  assert_eq(ed_vis.preferred_x(), Some(40.0))
  // On line 2 ("中文测试", 16px per CJK char): x=40 hits middle of '测' (32..48) -> leading/trailing at 12 or 13.
  let line2_pos = ed_vis.caret_offset()
  assert_true(line2_pos >= 12 && line2_pos <= 13)

  assert_true(ed_vis.move_up_with_layout(sid_hard, measurer))
  assert_eq(ed_vis.caret_offset(), 9)
  assert_true(ed_vis.move_up_with_layout(sid_hard, measurer))
  assert_eq(ed_vis.caret_offset(), 5)
  assert_eq(ed_vis.preferred_x(), Some(40.0))

  // Horizontal move clears preferred_x.
  assert_true(ed_vis.move_left())
  assert_eq(ed_vis.preferred_x(), None)

  // Soft-wrapped paragraph: ensure Up/Down never stalls on soft-wrap boundaries.
  let text_soft = "abcdef ab abcdef"
  // font_size=16 -> narrow=8px. Width 56px wraps: "abcdef " (56px) / "ab " (24px) / "abcdef" (48px).
  let m_soft = measurer.measure(
    text_soft,
    style,
    @layout.AvailableSpace::definite(56.0),
    @layout.AvailableSpace::max_content(),
  )
  let sid_soft = m_soft.shaped_text_id()
  assert_eq(m_soft.line_count(), 3)
  let ed_soft = @editor.TextEditorState::new(initial_text=text_soft)
  ed_soft.set_caret(5) // x=40.0 on visual line 0
  assert_true(ed_soft.move_down_with_layout(sid_soft, measurer))
  let after_down1 = ed_soft.caret_offset()
  assert_true(after_down1 >= 7 && after_down1 < 10) // stays on visual line 1, not bounced to line 2
  assert_true(ed_soft.move_down_with_layout(sid_soft, measurer))
  let after_down2 = ed_soft.caret_offset()
  assert_eq(after_down2, 15) // col 5 ("abcde|f") on visual line 2
  assert_true(ed_soft.move_up_with_layout(sid_soft, measurer))
  let after_up1 = ed_soft.caret_offset()
  assert_true(after_up1 >= 7 && after_up1 < 10) // lands on visual line 1, not stuck on line 2
  assert_true(ed_soft.move_up_with_layout(sid_soft, measurer))
  assert_eq(ed_soft.caret_offset(), 5) // back on visual line 0 at col 5

  // Trailing newline layout navigation + none ShapedTextId fallback.
  let text_trail = "abc\n"
  let m_trail = measurer.measure(
    text_trail,
    style,
    @layout.AvailableSpace::max_content(),
    @layout.AvailableSpace::max_content(),
  )
  let sid_trail = m_trail.shaped_text_id()
  let ed_trail = @editor.TextEditorState::new(initial_text=text_trail)
  ed_trail.set_caret(2)
  assert_true(ed_trail.move_down_with_layout(sid_trail, measurer))
  assert_eq(ed_trail.caret_offset(), 4)
  assert_true(ed_trail.move_up_with_layout(sid_trail, measurer))
  assert_eq(ed_trail.caret_offset(), 2)
  // Fallback when shaped_id is invalid:
  assert_true(
    ed_trail.move_down_with_layout(@layout.ShapedTextId::none(), measurer),
  )
  assert_eq(ed_trail.caret_offset(), 4)

  measurer.release(sid_hard)
  measurer.release(sid_soft)
  measurer.release(sid_trail)
  measurer.assert_clean()
}

///|
test "R5: bounded coalescing Undo/Redo stack and selection restoration" {
  let ed = @editor.TextEditorState::new()

  // 1. Contiguous character typing coalesces into 1 group (including Emoji).
  for ch in ["h", "e", "l", "l", "o", "😀"] {
    assert_true(ed.insert_text(ch))
  }
  assert_eq(ed.committed_text(), "hello😀")
  assert_eq(ed.undo_depth(), 1)

  // Space breaks coalescing into its own group.
  assert_true(ed.insert_text(" "))
  assert_eq(ed.undo_depth(), 2)

  // Next word coalesces into 1 group.
  for ch in ["w", "o", "r", "l", "d"] {
    assert_true(ed.insert_text(ch))
  }
  assert_eq(ed.committed_text(), "hello😀 world")
  assert_eq(ed.undo_depth(), 3)

  // Explicit break_undo_group separates adjacent typing.
  ed.break_undo_group()
  assert_true(ed.insert_text("!"))
  assert_eq(ed.undo_depth(), 4)

  // Contiguous backspaces coalesce into 1 group.
  assert_true(ed.delete_backward())
  assert_true(ed.delete_backward())
  assert_true(ed.delete_backward())
  assert_eq(ed.committed_text(), "hello😀 wor")
  assert_eq(ed.undo_depth(), 5)

  // Undo & Redo step through all 5 groups with exact text and caret restoration.
  assert_true(ed.undo())
  assert_eq(ed.committed_text(), "hello😀 world!")
  assert_eq(ed.caret_offset(), 14)
  assert_true(ed.undo())
  assert_eq(ed.committed_text(), "hello😀 world")
  assert_true(ed.undo())
  assert_eq(ed.committed_text(), "hello😀 ")
  assert_true(ed.undo())
  assert_eq(ed.committed_text(), "hello😀")
  assert_true(ed.undo())
  assert_eq(ed.committed_text(), "")
  assert_false(ed.can_undo())
  assert_false(ed.undo())
  assert_eq(ed.redo_depth(), 5)

  // Redo 2 steps then branch with a new edit -> truncates remaining Redo stack.
  assert_true(ed.redo())
  assert_eq(ed.committed_text(), "hello😀")
  assert_true(ed.redo())
  assert_eq(ed.committed_text(), "hello😀 ")
  assert_eq(ed.redo_depth(), 3)

  assert_true(ed.insert_text("Z"))
  assert_false(ed.can_redo())
  assert_eq(ed.redo_depth(), 0)

  // Backward selection replacement restores exact backward anchor/focus on Undo.
  ed.set_selection(7, 1) // backward selection "ello😀"
  assert_true(ed.insert_text("i"))
  assert_eq(ed.committed_text(), "hi Z")
  assert_true(ed.undo())
  assert_eq(ed.committed_text(), "hello😀 Z")
  assert_eq(ed.selection(), @editor.TextSelection::new(7, 1))
  assert_true(ed.selection().is_backward())

  // 2. Bounded max_undo_history evicts oldest entries cleanly without leaking.
  let bounded = @editor.TextEditorState::new(
    config=@editor.EditorConfig::new(max_undo_history=5),
  )
  for i = 0; i < 20; i = i + 1 {
    bounded.break_undo_group()
    assert_true(bounded.insert_text("a"))
    assert_true(bounded.undo_depth() <= 5)
  }
  assert_eq(bounded.utf16_len(), 20)
  assert_eq(bounded.undo_depth(), 5)
  for _ in 0..<5 {
    assert_true(bounded.undo())
  }
  assert_eq(bounded.utf16_len(), 15)
  assert_false(bounded.can_undo())
  for _ in 0..<5 {
    assert_true(bounded.redo())
  }
  assert_eq(bounded.utf16_len(), 20)

  // 3. max_undo_history = 0 disables history cleanly.
  let no_hist = @editor.TextEditorState::new(
    config=@editor.EditorConfig::new(max_undo_history=0),
  )
  assert_true(no_hist.insert_text("x"))
  assert_eq(no_hist.undo_depth(), 0)
  assert_false(no_hist.can_undo())
}

///|
test "R5: clipboard copy, cut, and paste pure-data commands" {
  let ed = @editor.TextEditorState::new(initial_text="hello 😀 世界")

  // Collapsed caret: copy & cut return None without mutating version or undo.
  let v0 = ed.edit_version()
  assert_eq(ed.copy(), None)
  assert_eq(ed.cut(), None)
  assert_eq(ed.edit_version(), v0)
  assert_eq(ed.undo_depth(), 0)

  // Forward selection copy & cut.
  ed.set_selection(6, 8) // "😀"
  assert_eq(ed.copy(), Some("😀"))
  assert_eq(ed.committed_text(), "hello 😀 世界")
  assert_eq(ed.cut(), Some("😀"))
  assert_eq(ed.committed_text(), "hello  世界")
  assert_eq(ed.caret_offset(), 6)
  assert_eq(ed.undo_depth(), 1)

  // Paste is atomic and breaks undo group.
  assert_true(ed.paste("🚀!"))
  assert_eq(ed.committed_text(), "hello 🚀! 世界")
  assert_eq(ed.undo_depth(), 2)
  assert_true(ed.undo())
  assert_eq(ed.committed_text(), "hello  世界")
  assert_true(ed.undo())
  assert_eq(ed.committed_text(), "hello 😀 世界")
  assert_eq(ed.selection(), @editor.TextSelection::new(6, 8))

  // Clipboard interaction during active IME composition:
  // Collapsed sub-selection cut is a no-op; non-empty sub-selection copy reads marked text without mutating.
  ed.set_caret(0)
  ed.set_marked_text("你hao", 1, 1)
  assert_eq(ed.copy(), None)
  assert_eq(ed.cut(), None)
  assert_true(ed.has_marked_text()) // untouched

  ed.set_marked_text("你hao", 0, 1) // clause "你" selected inside marked text
  assert_eq(ed.copy(), Some("你"))
  assert_true(ed.has_marked_text())
  assert_eq(ed.cut(), Some("你"))
  assert_false(ed.has_marked_text())
  assert_eq(ed.committed_text(), "haohello 😀 世界")
  assert_state_boundaries(ed)
}

///|
test "R7: macOS NSTextInputClient marked text, sub-selection, replacement_range, unmark_text, and attributed_substring" {
  let ed = @editor.TextEditorState::new(initial_text="A😀B")
  ed.set_caret(3) // after "A😀"
  let v0 = ed.edit_version()

  // Intermediate marked-text updates with unaligned Emoji sub-selection offsets.
  ed.set_marked_text("ni", 2, 2)
  assert_true(ed.has_marked_text())
  assert_eq(ed.committed_text(), "A😀B")
  assert_eq(ed.display_text(), "A😀niB")
  assert_eq(ed.marked_range(), Some(@editor.TextRange::new(3, 5)))
  assert_eq(ed.selected_range(), @editor.TextRange::new(5, 5))
  assert_eq(ed.undo_depth(), 0)
  assert_eq(ed.edit_version(), v0)

  // Marked text with Emoji and unaligned sub-selection (1..2 inside "😀" at 0..2).
  ed.set_marked_text("😀hao", 1, 2)
  assert_eq(ed.display_text(), "A😀😀haoB")
  assert_eq(ed.marked_range(), Some(@editor.TextRange::new(3, 8)))
  assert_eq(ed.selected_range(), @editor.TextRange::new(3, 5)) // snapped to full "😀"
  assert_state_boundaries(ed)

  // attributed_substring clamps & snaps across display_text cluster boundaries.
  let (sub1, range1) = ed.attributed_substring(2, 4)
  assert_eq(sub1, "😀😀")
  assert_eq(range1, @editor.TextRange::new(1, 5))
  let (sub2, range2) = ed.attributed_substring(-3, 2)
  assert_eq(sub2, "A😀")
  assert_eq(range2, @editor.TextRange::new(0, 3))

  // insert_text commits the composition atomically.
  assert_true(ed.insert_text("你好"))
  assert_false(ed.has_marked_text())
  assert_eq(ed.marked_range(), None)
  assert_eq(ed.committed_text(), "A😀你好B")
  assert_eq(ed.display_text(), "A😀你好B")
  assert_eq(ed.caret_offset(), 5)
  assert_eq(ed.edit_version(), v0 + 1L)
  assert_eq(ed.undo_depth(), 1)
  assert_true(ed.undo())
  assert_eq(ed.committed_text(), "A😀B")

  // unmark_text confirms current marked_text as committed text (Apple semantics).
  ed.set_caret(3)
  let v1 = ed.edit_version()
  ed.set_marked_text("pinyin", 6, 6)
  assert_true(ed.unmark_text())
  assert_false(ed.has_marked_text())
  assert_eq(ed.committed_text(), "A😀pinyinB")
  assert_eq(ed.edit_version(), v1 + 1L)

  // Explicit replacement_range (unaligned inside Emoji at 1..2 snaps to 1..3).
  ed.set_marked_text(
    "测",
    1,
    1,
    replacement_range=@editor.TextRange::new(1, 2),
  )
  assert_eq(ed.display_text(), "A测pinyinB")
  assert_eq(ed.committed_text(), "A😀pinyinB")
  assert_true(ed.cancel_composition())
  assert_eq(ed.display_text(), "A😀pinyinB")

  // Backspace to empty marked text: empty original_replaced_text -> cancels cleanly.
  ed.set_caret(0)
  let v2 = ed.edit_version()
  let u2 = ed.undo_depth()
  ed.set_marked_text("n", 1, 1)
  ed.set_marked_text("", 0, 0)
  assert_false(ed.has_marked_text())
  assert_eq(ed.committed_text(), "A😀pinyinB")
  assert_eq(ed.edit_version(), v2)
  assert_eq(ed.undo_depth(), u2)

  // Backspace to empty marked text when replacing non-empty selection commits deletion.
  ed.set_selection(0, 1) // "A"
  ed.set_marked_text("n", 1, 1)
  ed.set_marked_text("", 0, 0)
  assert_false(ed.has_marked_text())
  assert_eq(ed.committed_text(), "😀pinyinB")
  assert_eq(ed.edit_version(), v2 + 1L)
  assert_state_boundaries(ed)
}

///|
test "R7: Windows TSF/IMM32 composition, lossless cancel_composition, and blur policies" {
  let ed = @editor.TextEditorState::new(initial_text="Hello World")
  // Backward selection of "World" (anchor=11, focus=6).
  ed.set_selection(11, 6)
  let v0 = ed.edit_version()

  ed.update_composition("ni", 2)
  assert_true(ed.has_marked_text())
  assert_eq(ed.display_text(), "Hello ni")
  assert_eq(ed.committed_text(), "Hello World")
  assert_eq(ed.caret_offset(), 8)

  ed.update_composition("nihao", 3)
  assert_eq(ed.display_text(), "Hello nihao")
  assert_eq(ed.caret_offset(), 9)
  assert_eq(ed.undo_depth(), 0)

  // Lossless cancel_composition restores original text & backward selection without touching Undo or edit_version.
  assert_true(ed.cancel_composition())
  assert_false(ed.has_marked_text())
  assert_eq(ed.committed_text(), "Hello World")
  assert_eq(ed.display_text(), "Hello World")
  assert_eq(ed.selection(), @editor.TextSelection::new(11, 6))
  assert_eq(ed.undo_depth(), 0)
  assert_eq(ed.edit_version(), v0)

  // Start again and commit_composition with final Chinese text.
  ed.update_composition("shijie", 6)
  assert_true(ed.commit_composition(text="世界"))
  assert_false(ed.has_marked_text())
  assert_eq(ed.committed_text(), "Hello 世界")
  assert_eq(ed.caret_offset(), 8)
  assert_eq(ed.edit_version(), v0 + 1L)
  assert_eq(ed.undo_depth(), 1)
  assert_true(ed.undo())
  assert_eq(ed.committed_text(), "Hello World")
  assert_eq(ed.selection(), @editor.TextSelection::new(11, 6))

  // on_blur policies (N-02).
  ed.set_caret(11)
  ed.update_composition("abc", 3)
  assert_true(ed.on_blur(policy=@editor.BlurPolicy::CancelComposition))
  assert_false(ed.has_marked_text())
  assert_eq(ed.committed_text(), "Hello World")

  ed.update_composition("xyz", 3)
  assert_true(ed.on_blur(policy=@editor.BlurPolicy::CommitComposition))
  assert_false(ed.has_marked_text())
  assert_eq(ed.committed_text(), "Hello Worldxyz")
  assert_false(ed.on_blur())
}

///|
test "R7: external reactive version lock protects active IME composition on commit and re-applies on cancel" {
  let ed = @editor.TextEditorState::new(initial_text="Hello")
  assert_true(ed.insert_text("!"))
  // committed="Hello!", edit_version=1L
  assert_eq(ed.edit_version(), 1L)

  // 1. Non-composing: stale version rejected, identical text -> NoChange, matching version -> Applied.
  assert_eq(
    ed.apply_external_text("stale", 0L),
    @editor.ExternalSyncResult::IgnoredStale,
  )
  assert_eq(ed.committed_text(), "Hello!")
  assert_eq(ed.edit_version(), 1L)

  assert_eq(
    ed.apply_external_text("Hello!", 1L),
    @editor.ExternalSyncResult::NoChange,
  )
  assert_eq(ed.edit_version(), 1L)

  assert_eq(
    ed.apply_external_text("A😀", 1L),
    @editor.ExternalSyncResult::Applied,
  )
  assert_eq(ed.committed_text(), "A😀")
  assert_eq(ed.edit_version(), 2L)
  assert_state_boundaries(ed)

  // 2. Path A: External回写 arriving during composition is deferred, and DISCARDED when composition commits.
  let base_v = ed.edit_version() // 2L
  ed.set_marked_text("nihao", 5, 5)
  assert_eq(ed.display_text(), "A😀nihao")

  // Stale external write rejected even during composition.
  assert_eq(
    ed.apply_external_text("very_old", base_v - 1L),
    @editor.ExternalSyncResult::IgnoredStale,
  )
  assert_eq(ed.pending_external_sync_version(), None)

  // Late external write from base_v deferred without touching composition.
  assert_eq(
    ed.apply_external_text("stale_reactive_echo_1", base_v),
    @editor.ExternalSyncResult::DeferredDuringComposition,
  )
  assert_eq(
    ed.apply_external_text("stale_reactive_echo_2", base_v),
    @editor.ExternalSyncResult::DeferredDuringComposition,
  )
  assert_eq(ed.pending_external_sync_version(), Some(base_v))
  assert_eq(ed.display_text(), "A😀nihao")
  assert_eq(ed.marked_text(), "nihao")
  assert_eq(ed.committed_text(), "A😀")

  // Commit Chinese phrase -> edit_version becomes 3L -> pending (version 2L < 3L) automatically discarded!
  assert_true(ed.commit_composition(text="你好"))
  assert_false(ed.has_marked_text())
  assert_eq(ed.committed_text(), "A😀你好")
  assert_eq(ed.display_text(), "A😀你好")
  assert_eq(ed.edit_version(), base_v + 1L)
  assert_eq(ed.pending_external_sync_version(), None)
  assert_eq(ed.diagnostics().has_pending_external_sync, false)

  // Same guarantee for unmark_text() and insert_text().
  let v_unmark = ed.edit_version()
  ed.set_marked_text("ceshi", 5, 5)
  assert_eq(
    ed.apply_external_text("would_clobber", v_unmark),
    @editor.ExternalSyncResult::DeferredDuringComposition,
  )
  assert_true(ed.unmark_text())
  assert_eq(ed.committed_text(), "A😀你好ceshi")
  assert_eq(ed.pending_external_sync_version(), None)

  // 3. Path B: When composition is CANCELLED, non-stale pending external sync IS safely applied.
  let v_cancel = ed.edit_version()
  ed.set_marked_text("quxiao", 6, 6)
  assert_eq(
    ed.apply_external_text("external_after_cancel😀", v_cancel),
    @editor.ExternalSyncResult::DeferredDuringComposition,
  )
  assert_eq(ed.display_text(), "A😀你好ceshiquxiao")
  assert_true(ed.cancel_composition())
  assert_false(ed.has_marked_text())
  assert_eq(ed.committed_text(), "external_after_cancel😀")
  assert_eq(ed.display_text(), "external_after_cancel😀")
  assert_eq(ed.edit_version(), v_cancel + 1L)
  assert_eq(ed.pending_external_sync_version(), None)
  assert_state_boundaries(ed)

  // 4. Path C: Higher-version authoritative external sync still stays deferred during live composition
  // and applies cleanly once composition finishes.
  let v_hi = ed.edit_version()
  ed.set_marked_text("pinyin", 6, 6)
  assert_eq(
    ed.apply_external_text("authoritative_v10", v_hi + 10L),
    @editor.ExternalSyncResult::DeferredDuringComposition,
  )
  // Older base version cannot overwrite the newer pending version.
  assert_eq(
    ed.apply_external_text("older_pending", v_hi),
    @editor.ExternalSyncResult::DeferredDuringComposition,
  )
  assert_eq(ed.pending_external_sync_version(), Some(v_hi + 10L))
  assert_eq(ed.marked_text(), "pinyin")
  assert_true(ed.commit_composition(text="拼音"))
  assert_eq(ed.committed_text(), "authoritative_v10")
  assert_eq(ed.edit_version(), v_hi + 11L)
  assert_state_boundaries(ed)
}

///|
test "R5/R7: adversarial cross-feature edge cases (empty buffer, delete coalescing, undo during IME+pending, blur+pending, replacement_range)" {
  // 1. Empty buffer operations are safe no-ops.
  let empty = @editor.TextEditorState::new()
  assert_false(empty.move_left())
  assert_false(empty.move_right())
  assert_false(empty.move_word_left())
  assert_false(empty.move_word_right())
  assert_false(empty.move_line_start())
  assert_false(empty.move_line_end())
  assert_false(empty.move_doc_start())
  assert_false(empty.move_doc_end())
  assert_false(empty.move_up())
  assert_false(empty.move_down())
  assert_false(empty.delete_backward())
  assert_false(empty.delete_forward())
  assert_false(empty.delete_word_backward())
  assert_false(empty.delete_word_forward())
  assert_false(empty.undo())
  assert_false(empty.redo())
  assert_false(empty.unmark_text())
  assert_false(empty.cancel_composition())
  assert_false(empty.commit_composition())
  assert_eq(empty.copy(), None)
  assert_eq(empty.cut(), None)
  assert_eq(
    empty.attributed_substring(-5, 10),
    ("", @editor.TextRange::empty(0)),
  )

  // 2. DeleteForward & Backspace coalescing breaks symmetrically on whitespace/newline & direction switch.
  let ed = @editor.TextEditorState::new(initial_text="ab cd\nef")
  ed.set_caret(0)
  assert_true(ed.delete_forward()) // 'a'
  assert_true(ed.delete_forward()) // 'b' -> coalesced with 'a'
  assert_eq(ed.undo_depth(), 1)
  assert_true(ed.delete_forward()) // ' ' -> atomic whitespace boundary
  assert_eq(ed.undo_depth(), 2)
  assert_true(ed.delete_forward()) // 'c' -> fresh DeleteForward group
  assert_true(ed.delete_forward()) // 'd' -> coalesced with 'c'
  assert_eq(ed.undo_depth(), 3)
  assert_true(ed.delete_forward()) // '\n' -> atomic newline boundary
  assert_eq(ed.undo_depth(), 4)
  assert_eq(ed.committed_text(), "ef")

  // 3. Undo while composing + pending external sync leaves zero orphaned pending_external_sync.
  let ed2 = @editor.TextEditorState::new(initial_text="init")
  assert_true(ed2.insert_text("_1"))
  let v1 = ed2.edit_version()
  ed2.set_marked_text("ni", 2, 2)
  assert_eq(
    ed2.apply_external_text("stale_while_composing", v1),
    @editor.ExternalSyncResult::DeferredDuringComposition,
  )
  assert_true(ed2.undo())
  assert_false(ed2.has_marked_text())
  assert_eq(ed2.pending_external_sync_version(), None)
  assert_eq(ed2.committed_text(), "init")

  // Higher-version pending sync during composition + undo reconciles without orphan.
  let v2 = ed2.edit_version()
  assert_true(ed2.redo())
  let v3 = ed2.edit_version()
  assert_true(v3 > v2)
  ed2.set_marked_text("hao", 3, 3)
  assert_eq(
    ed2.apply_external_text("override_v100", v3 + 100L),
    @editor.ExternalSyncResult::DeferredDuringComposition,
  )
  assert_true(ed2.undo())
  assert_false(ed2.has_marked_text())
  assert_eq(ed2.pending_external_sync_version(), None)
  assert_eq(ed2.committed_text(), "override_v100")

  // 4. on_blur with pending external sync: Commit discards stale pending; Cancel applies valid pending.
  let ed3 = @editor.TextEditorState::new(initial_text="base")
  let vb = ed3.edit_version()
  ed3.set_marked_text("py", 2, 2)
  assert_eq(
    ed3.apply_external_text("stale_ext", vb),
    @editor.ExternalSyncResult::DeferredDuringComposition,
  )
  assert_true(ed3.on_blur(policy=@editor.BlurPolicy::CommitComposition))
  assert_eq(ed3.committed_text(), "basepy")
  assert_eq(ed3.pending_external_sync_version(), None)

  let vc = ed3.edit_version()
  ed3.set_marked_text("draft", 5, 5)
  assert_eq(
    ed3.apply_external_text("fresh_ext", vc),
    @editor.ExternalSyncResult::DeferredDuringComposition,
  )
  assert_true(ed3.on_blur(policy=@editor.BlurPolicy::CancelComposition))
  assert_eq(ed3.committed_text(), "fresh_ext")
  assert_eq(ed3.pending_external_sync_version(), None)

  // 5. insert_text with explicit replacement_range outside marked_range commits marked text then replaces range.
  let ed4 = @editor.TextEditorState::new(initial_text="hello")
  ed4.set_marked_text("!", 1, 1)
  assert_eq(ed4.display_text(), "hello!")
  assert_true(
    ed4.insert_text("H", replacement_range=@editor.TextRange::new(0, 1)),
  )
  assert_false(ed4.has_marked_text())
  assert_eq(ed4.committed_text(), "Hello!")

  // 6. set_text resets composition, pending sync, undo/redo, and advances version cleanly.
  let vs = ed4.edit_version()
  ed4.set_marked_text("zz", 2, 2)
  ignore(ed4.apply_external_text("pending", vs))
  ed4.set_text("clean😀")
  assert_false(ed4.has_marked_text())
  assert_eq(ed4.pending_external_sync_version(), None)
  assert_eq(ed4.undo_depth(), 0)
  assert_eq(ed4.redo_depth(), 0)
  assert_eq(ed4.committed_text(), "clean😀")
  assert_eq(ed4.caret_offset(), 7)
  assert_state_boundaries(ed4)
}

///|
test "DEF-05: deferred apply_external_text preserves record_undo across cancel and authoritative exits" {
  // 1. Deferred record_undo=true landed via cancel_composition preserves Undo stack and pushes 1 atomic entry.
  let ed = @editor.TextEditorState::new(initial_text="hello")
  assert_true(ed.insert_text("!")) // committed="hello!", undo_depth=1, edit_version=1
  let v1 = ed.edit_version()
  assert_eq(ed.undo_depth(), 1)
  ed.set_marked_text("ni", 2, 2)
  assert_eq(
    ed.apply_external_text("external_undoable", v1, record_undo=true),
    @editor.ExternalSyncResult::DeferredDuringComposition,
  )
  assert_true(ed.cancel_composition())
  assert_eq(ed.committed_text(), "external_undoable")
  assert_eq(ed.undo_depth(), 2)
  assert_true(ed.undo())
  assert_eq(ed.committed_text(), "hello!")
  assert_true(ed.undo())
  assert_eq(ed.committed_text(), "hello")
  assert_true(ed.redo())
  assert_eq(ed.committed_text(), "hello!")
  assert_true(ed.redo())
  assert_eq(ed.committed_text(), "external_undoable")

  // 2. Deferred record_undo=false clears Undo/Redo stack on cancel_composition.
  let v2 = ed.edit_version()
  ed.set_marked_text("draft", 5, 5)
  assert_eq(
    ed.apply_external_text("external_reset", v2, record_undo=false),
    @editor.ExternalSyncResult::DeferredDuringComposition,
  )
  assert_true(ed.cancel_composition())
  assert_eq(ed.committed_text(), "external_reset")
  assert_eq(ed.undo_depth(), 0)
  assert_eq(ed.redo_depth(), 0)

  // 3. Same-version overwrite preserves the latest call's record_undo flag.
  let ed2 = @editor.TextEditorState::new(initial_text="a")
  assert_true(ed2.insert_text("b"))
  let vb = ed2.edit_version()
  ed2.set_marked_text("x", 1, 1)
  assert_eq(
    ed2.apply_external_text("first", vb, record_undo=false),
    @editor.ExternalSyncResult::DeferredDuringComposition,
  )
  assert_eq(
    ed2.apply_external_text("second", vb, record_undo=true),
    @editor.ExternalSyncResult::DeferredDuringComposition,
  )
  assert_true(ed2.cancel_composition())
  assert_eq(ed2.committed_text(), "second")
  assert_eq(ed2.undo_depth(), 2)
  assert_true(ed2.undo())
  assert_eq(ed2.committed_text(), "ab")

  // 4. High-version authoritative sync with record_undo=true landed via commit_composition / on_blur / undo.
  let ed3 = @editor.TextEditorState::new(initial_text="base")
  let v3 = ed3.edit_version()
  ed3.set_marked_text("py", 2, 2)
  assert_eq(
    ed3.apply_external_text("auth_undoable", v3 + 10L, record_undo=true),
    @editor.ExternalSyncResult::DeferredDuringComposition,
  )
  assert_true(ed3.commit_composition(text="拼"))
  assert_eq(ed3.committed_text(), "auth_undoable")
  assert_eq(ed3.undo_depth(), 2) // 1 for commit "base拼", 1 for authoritative "auth_undoable"
  assert_true(ed3.undo())
  assert_eq(ed3.committed_text(), "base拼")
  assert_true(ed3.undo())
  assert_eq(ed3.committed_text(), "base")

  // Authoritative sync with record_undo=true landed via undo() also records undo cleanly.
  assert_true(ed3.insert_text("1"))
  let v4 = ed3.edit_version()
  ed3.set_marked_text("m", 1, 1)
  assert_eq(
    ed3.apply_external_text("auth_after_undo", v4 + 5L, record_undo=true),
    @editor.ExternalSyncResult::DeferredDuringComposition,
  )
  assert_true(ed3.undo())
  assert_eq(ed3.committed_text(), "auth_after_undo")
  assert_eq(ed3.undo_depth(), 1)
  assert_true(ed3.undo())
  assert_eq(ed3.committed_text(), "base")
}

///|
test "DEF-06: composition at CR/LF seams preserves display_text cluster boundaries and lossless cancel" {
  // 1. Right seam: marked "\r" inserted immediately before committed "\n" -> display_text "\r\n".
  let ed1 = @editor.TextEditorState::new(initial_text="\n")
  ed1.set_caret(0)
  ed1.set_marked_text("\r", 1, 1)
  assert_eq(ed1.display_text(), "\r\n")
  assert_state_boundaries(ed1)
  match ed1.composition() {
    Some(comp) => {
      let disp = ed1.display_text()
      assert_true(@editor.is_cluster_boundary(disp, comp.marked_range().start))
      assert_true(@editor.is_cluster_boundary(disp, comp.marked_range().end))
      assert_true(
        @editor.is_cluster_boundary(disp, comp.selected_range().start),
      )
      assert_true(@editor.is_cluster_boundary(disp, comp.selected_range().end))
      assert_true(@editor.is_cluster_boundary(disp, comp.caret_offset()))
    }
    None => fail("expected active composition")
  }
  assert_true(
    @editor.is_cluster_boundary(ed1.display_text(), ed1.caret_offset()),
  )
  // Updating marked text does NOT lose the committed "\n".
  ed1.set_marked_text("X", 1, 1)
  assert_eq(ed1.display_text(), "X\n")
  assert_state_boundaries(ed1)
  // Cancelling losslessly restores committed "\n" and caret(0).
  assert_true(ed1.cancel_composition())
  assert_eq(ed1.committed_text(), "\n")
  assert_eq(ed1.selection(), @editor.TextSelection::caret(0))

  // 2. Left seam: marked "\n" inserted immediately after committed "a\r" -> display_text "a\r\nb".
  let ed2 = @editor.TextEditorState::new(initial_text="a\rb")
  ed2.set_caret(2)
  ed2.set_marked_text("\n", 0, 1)
  assert_eq(ed2.display_text(), "a\r\nb")
  assert_state_boundaries(ed2)
  match ed2.composition() {
    Some(comp) => {
      let disp = ed2.display_text()
      assert_true(@editor.is_cluster_boundary(disp, comp.marked_range().start))
      assert_true(@editor.is_cluster_boundary(disp, comp.marked_range().end))
      assert_true(
        @editor.is_cluster_boundary(disp, comp.selected_range().start),
      )
      assert_true(@editor.is_cluster_boundary(disp, comp.selected_range().end))
      assert_true(@editor.is_cluster_boundary(disp, comp.caret_offset()))
    }
    None => fail("expected active composition")
  }
  assert_true(
    @editor.is_cluster_boundary(ed2.display_text(), ed2.caret_offset()),
  )
  // Collapsed cursor update at left seam also stays on cluster boundary.
  ed2.update_composition("\n", 0)
  assert_state_boundaries(ed2)
  assert_true(
    @editor.is_cluster_boundary(ed2.display_text(), ed2.caret_offset()),
  )
  // Updating marked text does NOT lose committed "\r".
  ed2.set_marked_text("Y", 1, 1)
  assert_eq(ed2.display_text(), "a\rYb")
  assert_state_boundaries(ed2)
  // Cancelling losslessly restores "a\rb" and caret(2).
  assert_true(ed2.cancel_composition())
  assert_eq(ed2.committed_text(), "a\rb")
  assert_eq(ed2.selection(), @editor.TextSelection::caret(2))
}

///|
test "DEF-07: unaligned replacement_range inside Emoji or CRLF marked_range matches marked_range" {
  // 1. set_marked_text (non-empty) with unaligned replacement_range inside Emoji marked_range updates in-place.
  let ed1 = @editor.TextEditorState::new(initial_text="A")
  ed1.set_marked_text("😀", 2, 2)
  ed1.set_marked_text(
    "好",
    1,
    1,
    replacement_range=@editor.TextRange::new(1, 2),
  )
  assert_true(ed1.has_marked_text())
  assert_eq(ed1.committed_text(), "A")
  assert_eq(ed1.display_text(), "A好")
  assert_eq(ed1.undo_depth(), 0)
  assert_true(ed1.cancel_composition())
  assert_eq(ed1.committed_text(), "A")

  // 2. insert_text with unaligned replacement_range inside Emoji marked_range performs single atomic commit.
  let ed2 = @editor.TextEditorState::new(initial_text="A")
  let v0 = ed2.edit_version()
  ed2.set_marked_text("😀", 2, 2)
  assert_true(
    ed2.insert_text("好", replacement_range=@editor.TextRange::new(1, 2)),
  )
  assert_false(ed2.has_marked_text())
  assert_eq(ed2.committed_text(), "A好")
  assert_eq(ed2.undo_depth(), 1)
  assert_eq(ed2.edit_version(), v0 + 1L)
  assert_true(ed2.undo())
  assert_eq(ed2.committed_text(), "A")

  // 3. set_marked_text (empty) with unaligned replacement_range inside Emoji marked_range cancels cleanly.
  let ed3 = @editor.TextEditorState::new(initial_text="A")
  let v3 = ed3.edit_version()
  ed3.set_marked_text("😀", 2, 2)
  ed3.set_marked_text("", 0, 0, replacement_range=@editor.TextRange::new(1, 2))
  assert_false(ed3.has_marked_text())
  assert_eq(ed3.committed_text(), "A")
  assert_eq(ed3.undo_depth(), 0)
  assert_eq(ed3.edit_version(), v3)

  // 4. Same check for CRLF marked_range and clamped out-of-bounds replacement_range.
  let ed4 = @editor.TextEditorState::new(initial_text="A")
  ed4.set_marked_text("\r\n", 2, 2)
  ed4.set_marked_text("Z", 1, 1, replacement_range=@editor.TextRange::new(1, 2))
  assert_eq(ed4.committed_text(), "A")
  assert_eq(ed4.display_text(), "AZ")
  assert_true(
    ed4.insert_text("OK", replacement_range=@editor.TextRange::new(1, 99)),
  )
  assert_eq(ed4.committed_text(), "AOK")
  assert_eq(ed4.undo_depth(), 1)
  assert_state_boundaries(ed4)
}

///|
test "DEF-08: composite ops during composition never apply stale coordinates onto authoritative pending_external_sync" {
  // 1. cut() during composition with authoritative pending sync does NOT slice or corrupt authoritative text.
  let ed1 = @editor.TextEditorState::new(initial_text="hello")
  ed1.set_marked_text("你hao", 0, 1) // sub-selection [5, 6) = "你"
  assert_eq(
    ed1.apply_external_text("0123456789", 10L),
    @editor.ExternalSyncResult::DeferredDuringComposition,
  )
  let cut_res = ed1.cut()
  assert_true(cut_res != Some("5"))
  assert_eq(cut_res, None)
  assert_eq(ed1.committed_text(), "0123456789")
  assert_false(ed1.has_marked_text())
  assert_eq(ed1.pending_external_sync_version(), None)

  // 2. insert_text(..., external replacement_range) does NOT corrupt authoritative text.
  let ed2 = @editor.TextEditorState::new(initial_text="hello")
  ed2.set_marked_text("!", 1, 1)
  assert_eq(
    ed2.apply_external_text("AUTHORITATIVE", 10L),
    @editor.ExternalSyncResult::DeferredDuringComposition,
  )
  ignore(ed2.insert_text("H", replacement_range=@editor.TextRange::new(0, 1)))
  assert_eq(ed2.committed_text(), "AUTHORITATIVE")
  assert_false(ed2.has_marked_text())
  assert_eq(ed2.pending_external_sync_version(), None)

  // 3. set_marked_text("", ..., external replacement_range) does NOT corrupt authoritative text.
  let ed3 = @editor.TextEditorState::new(initial_text="hello")
  ed3.set_marked_text("!", 1, 1)
  assert_eq(
    ed3.apply_external_text("AUTHORITATIVE", 10L),
    @editor.ExternalSyncResult::DeferredDuringComposition,
  )
  ed3.set_marked_text("", 0, 0, replacement_range=@editor.TextRange::new(0, 1))
  assert_eq(ed3.committed_text(), "AUTHORITATIVE")
  assert_false(ed3.has_marked_text())
  assert_eq(ed3.pending_external_sync_version(), None)

  // 4. set_marked_text(non-empty, ..., external replacement_range) does NOT start stale composition on authoritative text.
  let ed4 = @editor.TextEditorState::new(initial_text="hello")
  ed4.set_marked_text("!", 1, 1)
  assert_eq(
    ed4.apply_external_text("AUTHORITATIVE", 10L),
    @editor.ExternalSyncResult::DeferredDuringComposition,
  )
  ed4.set_marked_text("X", 1, 1, replacement_range=@editor.TextRange::new(0, 1))
  assert_eq(ed4.committed_text(), "AUTHORITATIVE")
  assert_eq(ed4.display_text(), "AUTHORITATIVE")
  assert_false(ed4.has_marked_text())
  assert_eq(ed4.pending_external_sync_version(), None)

  // 5. delete_backward / delete_forward / insert_newline during composition + authoritative sync do NOT mutate authoritative text.
  let ed5 = @editor.TextEditorState::new(initial_text="hello")
  ed5.set_marked_text("!", 1, 1)
  assert_eq(
    ed5.apply_external_text("AUTHORITATIVE", 10L),
    @editor.ExternalSyncResult::DeferredDuringComposition,
  )
  assert_false(ed5.delete_backward())
  assert_eq(ed5.committed_text(), "AUTHORITATIVE")
  assert_false(ed5.has_marked_text())
  assert_eq(ed5.pending_external_sync_version(), None)

  // 6. Normal stale reactive echo (expected_version == base_v) does NOT block cut() or external replacement_range.
  let ed6 = @editor.TextEditorState::new(initial_text="hello")
  let base_v = ed6.edit_version()
  ed6.set_marked_text("你hao", 0, 1)
  assert_eq(
    ed6.apply_external_text("stale_echo", base_v),
    @editor.ExternalSyncResult::DeferredDuringComposition,
  )
  assert_eq(ed6.cut(), Some("你"))
  assert_eq(ed6.committed_text(), "hellohao")
  assert_false(ed6.has_marked_text())
  assert_eq(ed6.pending_external_sync_version(), None)
}

///|
test "M-03: Extended Grapheme Clusters (ZWJ emoji, variation selectors, skin tones, flag pairs, combining marks) never split on navigation or deletion" {
  // Build a composite string containing every required Extended Grapheme Cluster category:
  // 0: "e\u{0301}" (combining acute accent, UTF-16 len 2)
  // 1: "a\u{0301}\u{0327}" (stacked combining marks, UTF-16 len 3)
  // 2: "\u{2764}\u{FE0F}" (heart + variation selector FE0F, UTF-16 len 2)
  // 3: "\u{2600}\u{FE0E}" (sun + text variation selector FE0E, UTF-16 len 2)
  // 4: "1\u{FE0F}\u{20E3}" (keycap 1, UTF-16 len 3)
  // 5: "\u{1F44B}\u{1F3FD}" (waving hand + medium skin tone, UTF-16 len 4)
  // 6: "\u{1F468}\u{200D}\u{1F469}\u{200D}\u{1F467}\u{200D}\u{1F466}" (ZWJ family, UTF-16 len 11)
  // 7: "\u{1F469}\u{1F3FD}\u{200D}\u{1F4BB}" (skin tone + ZWJ profession, UTF-16 len 7)
  // 8: "\u{1F3F3}\u{FE0F}\u{200D}\u{1F308}" (FE0F + ZWJ rainbow flag, UTF-16 len 6)
  // 9: "\u{1F469}\u{200D}\u{2695}\u{FE0F}" (ZWJ + BMP symbol + FE0F doctor, UTF-16 len 5)
  // 10: "\u{1F1FA}\u{1F1F8}" (US flag pair, UTF-16 len 4)
  // 11: "\u{1F1E8}\u{1F1F3}" (CN flag pair immediately adjacent, UTF-16 len 4)
  // 12: "\r\n" (CRLF, UTF-16 len 2)
  // 13: "x" (plain ASCII, UTF-16 len 1)
  let c0 = "e\u{0301}"
  let c1 = "a\u{0301}\u{0327}"
  let c2 = "\u{2764}\u{FE0F}"
  let c3 = "\u{2600}\u{FE0E}"
  let c4 = "1\u{FE0F}\u{20E3}"
  let c5 = "\u{1F44B}\u{1F3FD}"
  let c6 = "\u{1F468}\u{200D}\u{1F469}\u{200D}\u{1F467}\u{200D}\u{1F466}"
  let c7 = "\u{1F469}\u{1F3FD}\u{200D}\u{1F4BB}"
  let c8 = "\u{1F3F3}\u{FE0F}\u{200D}\u{1F308}"
  let c9 = "\u{1F469}\u{200D}\u{2695}\u{FE0F}"
  let c10 = "\u{1F1FA}\u{1F1F8}"
  let c11 = "\u{1F1E8}\u{1F1F3}"
  let c12 = "\r\n"
  let c13 = "x"
  let clusters = [c0, c1, c2, c3, c4, c5, c6, c7, c8, c9, c10, c11, c12, c13]
  let buf = StringBuilder()
  let expected_starts : Array[Int32] = [0]
  let mut acc : Int32 = 0
  for c in clusters {
    buf.write_string(c)
    acc = acc + c.length()
    expected_starts.push(acc)
  }
  let text = buf.to_string()
  assert_eq(@editor.utf16_len(text), acc)
  assert_eq(@editor.cluster_count(text), clusters.length())

  // Exhaustively check every UTF-16 offset [0..=len]: boundary predicate, snap_down, snap_up.
  for k = 0; k < clusters.length(); k = k + 1 {
    let s = expected_starts[k]
    let e = expected_starts[k + 1]
    assert_true(@editor.is_cluster_boundary(text, s))
    assert_eq(@editor.snap_utf16_down(text, s), s)
    assert_eq(@editor.snap_utf16_up(text, s), s)
    assert_eq(@editor.next_cluster_boundary(text, s), e)
    assert_eq(@editor.prev_cluster_boundary(text, e), s)
    for inner = s + 1; inner < e; inner = inner + 1 {
      assert_false(@editor.is_cluster_boundary(text, inner))
      assert_eq(@editor.snap_utf16_down(text, inner), s)
      assert_eq(@editor.snap_utf16_up(text, inner), e)
      assert_eq(@editor.next_cluster_boundary(text, inner), e)
      assert_eq(
        @editor.prev_cluster_boundary(text, inner),
        if k == 0 {
          0
        } else {
          expected_starts[k - 1]
        },
      )
    }
  }
  assert_true(@editor.is_cluster_boundary(text, acc))

  // Non-pictograph + ZWJ + Emoji must break after ZWJ per UAX #29 GB11 ("a\u{200D}" | "😀").
  let non_pict = "a\u{200D}\u{1F600}"
  assert_eq(@editor.cluster_count(non_pict), 2)
  assert_eq(@editor.next_cluster_boundary(non_pict, 0), 2)
  assert_eq(@editor.next_cluster_boundary(non_pict, 2), 4)
  assert_eq(@editor.prev_cluster_boundary(non_pict, 4), 2)

  // Three consecutive Regional Indicators pair first two, leaving third separate.
  let three_ri = "\u{1F1FA}\u{1F1F8}\u{1F1E8}"
  assert_eq(@editor.cluster_count(three_ri), 2)
  assert_eq(@editor.next_cluster_boundary(three_ri, 0), 4)
  assert_eq(@editor.next_cluster_boundary(three_ri, 4), 6)
  assert_eq(@editor.prev_cluster_boundary(three_ri, 6), 4)
  assert_eq(@editor.prev_cluster_boundary(three_ri, 4), 0)

  // TextEditorState: move_right / move_left visit exact cluster boundaries, never interior offsets.
  let ed = @editor.TextEditorState::new(initial_text=text)
  assert_true(ed.move_doc_start())
  let visited_right : Array[Int32] = [0]
  while ed.move_right() {
    visited_right.push(ed.caret_offset())
    assert_state_boundaries(ed)
  }
  assert_eq(visited_right, expected_starts)

  let visited_left : Array[Int32] = [ed.caret_offset()]
  while ed.move_left() {
    visited_left.push(ed.caret_offset())
    assert_state_boundaries(ed)
  }
  assert_eq(visited_left.length(), expected_starts.length())
  for i = 0; i < expected_starts.length(); i = i + 1 {
    assert_eq(
      visited_left[i],
      expected_starts[expected_starts.length() - 1 - i],
    )
  }

  // Interior set_caret / set_selection snap cleanly onto enclosing clusters (e.g. inside ZWJ family).
  let fam_start = expected_starts[6]
  let fam_end = expected_starts[7]
  ed.set_caret(fam_start + 5)
  assert_eq(ed.caret_offset(), fam_start)
  ed.set_selection(fam_start + 3, fam_start + 6)
  assert_eq(ed.selection(), @editor.TextSelection::new(fam_start, fam_end))
  assert_eq(ed.selected_text(), c6)

  // Backspace deletes exactly one Extended Grapheme Cluster per press from end to start.
  ed.set_caret(acc)
  let mut remaining = clusters.length()
  while remaining > 0 {
    assert_true(ed.delete_backward())
    remaining = remaining - 1
    assert_eq(@editor.cluster_count(ed.committed_text()), remaining)
    assert_state_boundaries(ed)
  }
  assert_eq(ed.committed_text(), "")

  // Delete forward deletes exactly one Extended Grapheme Cluster per press from start to end.
  let ed2 = @editor.TextEditorState::new(initial_text=text)
  ed2.set_caret(0)
  let mut rem2 = clusters.length()
  while rem2 > 0 {
    assert_true(ed2.delete_forward())
    rem2 = rem2 - 1
    assert_eq(@editor.cluster_count(ed2.committed_text()), rem2)
    assert_state_boundaries(ed2)
  }
  assert_eq(ed2.committed_text(), "")
}

///|
test "M-03: word_range_at, line_range_at, select_word_at, and select_line_at cover ASCII, CJK, punctuation, whitespace, and line/EOF edges" {
  let text = "hello, 世界! foo_123  cafe\u{0301}\r\nsecond line\n\nlast"

  // ASCII word
  assert_eq(
    @editor.slice_utf16(
      text,
      @editor.word_range_at(text, 0).start,
      @editor.word_range_at(text, 0).end,
    ),
    "hello",
  )
  assert_eq(@editor.word_range_at(text, 4), @editor.TextRange::new(0, 5))

  // Punctuation
  assert_eq(@editor.word_range_at(text, 5), @editor.TextRange::new(5, 6))
  assert_eq(@editor.slice_utf16(text, 5, 6), ",")

  // Whitespace
  assert_eq(@editor.word_range_at(text, 6), @editor.TextRange::new(6, 7))
  assert_eq(@editor.slice_utf16(text, 6, 7), " ")

  // CJK contiguous run
  let cjk_r = @editor.word_range_at(text, 7)
  assert_eq(cjk_r, @editor.TextRange::new(7, 9))
  assert_eq(@editor.slice_utf16(text, cjk_r.start, cjk_r.end), "世界")
  assert_eq(@editor.word_range_at(text, 8), cjk_r)

  // Underscore ASCII identifier & multi-space whitespace run
  let id_r = @editor.word_range_at(text, 14)
  assert_eq(@editor.slice_utf16(text, id_r.start, id_r.end), "foo_123")
  let ws_r = @editor.word_range_at(text, 18)
  assert_eq(@editor.slice_utf16(text, ws_r.start, ws_r.end), "  ")

  // Decomposed combining accent inside ASCII word ("cafe\u{0301}")
  let cafe_r = @editor.word_range_at(text, 24) // interior between 'e' and U+0301
  assert_eq(@editor.slice_utf16(text, cafe_r.start, cafe_r.end), "cafe\u{0301}")

  // Right before \r\n falls back to preceding word on the same line ("cafe\u{0301}").
  assert_eq(@editor.word_range_at(text, 25), cafe_r)

  // Empty line returns empty range; EOF returns last word ("last").
  let empty_line_off : Int32 = 39 // between first \n and second \n
  assert_eq(
    @editor.word_range_at(text, empty_line_off),
    @editor.TextRange::empty(empty_line_off),
  )
  let eof_r = @editor.word_range_at(text, text.length())
  assert_eq(@editor.slice_utf16(text, eof_r.start, eof_r.end), "last")

  // Empty text and trailing newline edge cases.
  assert_eq(@editor.word_range_at("", 0), @editor.TextRange::empty(0))
  assert_eq(@editor.word_range_at("\nhello", 0), @editor.TextRange::empty(0))
  assert_eq(@editor.word_range_at("abc\n", 4), @editor.TextRange::empty(4))

  // line_range_at (default exclude newline vs include_newline=true).
  let l0 = @editor.line_range_at(text, 7)
  assert_eq(
    @editor.slice_utf16(text, l0.start, l0.end),
    "hello, 世界! foo_123  cafe\u{0301}",
  )
  let l0_nl = @editor.line_range_at(text, 7, include_newline=true)
  assert_eq(
    @editor.slice_utf16(text, l0_nl.start, l0_nl.end),
    "hello, 世界! foo_123  cafe\u{0301}\r\n",
  )
  let l1 = @editor.line_range_at(text, 30)
  assert_eq(@editor.slice_utf16(text, l1.start, l1.end), "second line")
  let l2 = @editor.line_range_at(text, empty_line_off)
  assert_eq(l2, @editor.TextRange::empty(empty_line_off))
  let l3 = @editor.line_range_at(text, text.length())
  assert_eq(@editor.slice_utf16(text, l3.start, l3.end), "last")

  // TextEditorState::select_word_at / select_line_at finalize composition & update selection.
  let ed = @editor.TextEditorState::new(initial_text="alpha beta\ngamma delta")
  let wr = ed.select_word_at(2)
  assert_eq(wr, @editor.TextRange::new(0, 5))
  assert_eq(ed.selected_text(), "alpha")
  let lr = ed.select_line_at(14)
  assert_eq(lr, @editor.TextRange::new(11, 22))
  assert_eq(ed.selected_text(), "gamma delta")
  assert_state_boundaries(ed)
}

///|
test "Wave 2 R-04: headless UTF-16 delegation preserves interior-cluster backward snapping and lone CR line parity" {
  // 1. Interior offsets inside surrogate pair, ZWJ emoji, combining accent, and CRLF.
  // "hi"(0..2) " "(2..3) "😀"(3..5) " "(5..6) "👨‍👩‍👧"(6..14) "\r\n"(14..16) "e\u{0301}"(16..18)
  let s = "hi 😀 👨‍👩‍👧\r\ne\u{0301}"
  assert_eq(@editor.snap_utf16_down(s, 4), 3)
  assert_eq(@editor.prev_cluster_boundary(s, 4), 2)
  assert_eq(@editor.prev_word_boundary(s, 4), 0)
  // Interior of ZWJ family emoji [6..14) snaps down to 6 before stepping back.
  assert_eq(@editor.snap_utf16_down(s, 10), 6)
  assert_eq(@editor.prev_cluster_boundary(s, 10), 5)
  assert_eq(@editor.prev_word_boundary(s, 10), 3)
  // Interior of "\r\n" [14..16) snaps down to 14 before stepping back.
  assert_eq(@editor.prev_cluster_boundary(s, 15), 6)
  assert_eq(@editor.prev_word_boundary(s, 15), 6)
  // Interior of "e\u{0301}" [16..18) snaps down to 16 before stepping back across "\r\n".
  assert_eq(@editor.prev_cluster_boundary(s, 17), 14)
  assert_eq(@editor.prev_word_boundary(s, 17), 14)

  // 2. Line boundaries across CRLF, LF, and lone CR match @headless consistently.
  // "ab"(0..2) "\r"(2..3) "cd"(3..5) "\r\n"(5..7) "ef"(7..9) "\n"(9..10) "g"(10..11)
  let lines = "ab\rcd\r\nef\ng"
  assert_eq(@editor.line_start_offset(lines, 1), 0)
  assert_eq(@editor.line_end_offset(lines, 1), 2)
  assert_eq(@editor.line_range_at(lines, 1), @editor.TextRange::new(0, 2))
  assert_eq(
    @editor.line_range_at(lines, 1, include_newline=true),
    @editor.TextRange::new(0, 3),
  )
  assert_eq(@editor.line_start_offset(lines, 3), 3)
  assert_eq(@editor.line_end_offset(lines, 3), 5)
  assert_eq(@editor.cluster_column_on_line(lines, 4), 1)
  assert_eq(
    @editor.line_range_at(lines, 4, include_newline=true),
    @editor.TextRange::new(3, 7),
  )
  assert_eq(@editor.line_start_offset(lines, 8), 7)
  assert_eq(@editor.line_end_offset(lines, 8), 9)
  assert_eq(
    @editor.line_range_at(lines, 8, include_newline=true),
    @editor.TextRange::new(7, 10),
  )
}
