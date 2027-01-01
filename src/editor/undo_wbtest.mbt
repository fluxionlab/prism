///|
test "wb array-retention: UndoStack clears evicted undo_head slots with empty_undo_entry and shrinks on pop/clear" {
  let stack = UndoStack::new(4)
  for i = 0; i < 6; i = i + 1 {
    let before = "before-" + i.to_string()
    let after = "after-" + i.to_string()
    stack.record(
      before,
      TextSelection::caret(0),
      after,
      TextSelection::caret(after.length()),
      EditCoalesceKind::Atomic,
    )
  }
  assert_eq(stack.undo_len(), 4)
  // Any prefix slots before `undo_head` must hold zero-capture `empty_undo_entry`.
  for i = 0; i < stack.undo_head; i = i + 1 {
    assert_eq(stack.undo[i].before_text, "")
    assert_eq(stack.undo[i].after_text, "")
  }

  // Trigger a larger stack (> 16) then pop down to sparse and empty to verify shrink_to_fit.
  let large = UndoStack::new(40)
  for i = 0; i < 32; i = i + 1 {
    large.record(
      "b" + i.to_string(),
      TextSelection::caret(0),
      "a" + i.to_string(),
      TextSelection::caret(1),
      EditCoalesceKind::Atomic,
    )
  }
  assert_true(large.undo.capacity() >= 32)
  // Pop 25 entries -> remaining 7 entries (7 * 4 = 28 <= cap >= 32) triggers shrink_to_fit.
  for _i = 0; _i < 25; _i = _i + 1 {
    assert_true(large.pop_undo() is Some(_))
  }
  assert_eq(large.undo_len(), 7)
  assert_true(large.undo.capacity() < 32)
  assert_eq(large.redo_len(), 25)
  // Pop redo down to sparse & empty.
  for _i = 0; _i < 25; _i = _i + 1 {
    assert_true(large.pop_redo() is Some(_))
  }
  assert_eq(large.redo.length(), 0)
  assert_eq(large.redo.capacity(), 0)
  // Verify evicted slots on pop_redo overflow also use empty_undo_entry.
  let small = UndoStack::new(3)
  for i = 0; i < 3; i = i + 1 {
    small.record(
      "s" + i.to_string(),
      TextSelection::caret(0),
      "e" + i.to_string(),
      TextSelection::caret(1),
      EditCoalesceKind::Atomic,
    )
  }
  assert_true(small.pop_undo() is Some(_))
  assert_true(small.redo.capacity() > 0)
  // Recording a new edit clears and shrinks redo buffer.
  small.record(
    "x",
    TextSelection::caret(0),
    "y",
    TextSelection::caret(1),
    EditCoalesceKind::Atomic,
  )
  assert_eq(small.redo.length(), 0)
  assert_eq(small.redo.capacity(), 0)

  // Pop remaining undo entries to empty.
  while small.can_undo() {
    assert_true(small.pop_undo() is Some(_))
  }
  assert_eq(small.undo.length(), 0)
  assert_eq(small.undo.capacity(), 0)
  assert_true(small.redo.length() > 0)

  // clear() shrinks both undo and redo buffers to zero capacity.
  small.clear()
  assert_eq(small.undo.length(), 0)
  assert_eq(small.undo.capacity(), 0)
  assert_eq(small.redo.length(), 0)
  assert_eq(small.redo.capacity(), 0)
}
