///|
fn brute_prefix(heights : Array[Double], count : Int32) -> Double {
  let mut sum = 0.0
  for i = 0; i < count; i = i + 1 {
    sum = sum + heights[i]
  }
  sum
}

///|
test "FenwickHeights handles sanitization, updates, swaps, and exact prefix sums" {
  let nan = 0.0 / 0.0
  let pos_inf = 1.0 / 0.0
  let neg_inf = -1.0 / 0.0
  assert_eq(@virtual.sanitize_height(nan), 0.0)
  assert_eq(@virtual.sanitize_height(pos_inf), 0.0)
  assert_eq(@virtual.sanitize_height(neg_inf), 0.0)
  assert_eq(@virtual.sanitize_height(-12.5), 0.0)
  assert_eq(@virtual.sanitize_height(0.0), 0.0)
  assert_eq(@virtual.sanitize_height(36.5), 36.5)

  let raw = [24.0, -5.0, nan, 48.5, 0.0, 31.5, pos_inf, 16.0]
  let expected = [24.0, 0.0, 0.0, 48.5, 0.0, 31.5, 0.0, 16.0]
  let fh = @virtual.FenwickHeights::from_heights(raw)
  assert_eq(fh.length(), 8)
  assert_false(fh.is_empty())
  for i = 0; i <= 8; i = i + 1 {
    assert_eq(fh.offset_of(i), brute_prefix(expected, i))
  }
  assert_eq(fh.total_height(), 120.0)
  assert_eq(fh.height_at(-1), None)
  assert_eq(fh.height_at(8), None)
  assert_eq(fh.height_at(3), Some(48.5))

  // Point updates (including no-op and out-of-bounds).
  assert_false(fh.update(-1, 10.0))
  assert_false(fh.update(8, 10.0))
  assert_false(fh.update(3, 48.5))
  assert_true(fh.update(1, 20.0))
  assert_true(fh.update(3, 12.5))
  expected[1] = 20.0
  expected[3] = 12.5
  for i = 0; i <= 8; i = i + 1 {
    assert_eq(fh.offset_of(i), brute_prefix(expected, i))
  }

  // Swaps.
  assert_false(fh.swap(-1, 2))
  assert_false(fh.swap(0, 9))
  assert_true(fh.swap(0, 5))
  let tmp = expected[0]
  expected[0] = expected[5]
  expected[5] = tmp
  for i = 0; i <= 8; i = i + 1 {
    assert_eq(fh.offset_of(i), brute_prefix(expected, i))
  }
}

///|
test "FenwickHeights handles zero-height rows and y == 0.0 boundaries in find_index_at_offset and visible_range" {
  // Empty table
  let empty = @virtual.FenwickHeights::new(0, 24.0)
  assert_true(empty.is_empty())
  assert_eq(empty.total_height(), 0.0)
  assert_eq(empty.find_index_at_offset(0.0), 0)
  assert_eq(empty.find_index_at_offset(100.0), 0)
  assert_eq(empty.visible_range(0.0, 100.0, overscan=2), (0, 0))

  // Leading, interior, and trailing zero-height rows
  let fh = @virtual.FenwickHeights::from_heights([0.0, 20.0, 0.0, 20.0, 0.0])
  assert_eq(fh.total_height(), 40.0)
  assert_eq(fh.find_index_at_offset(-10.0), 0)
  assert_eq(fh.find_index_at_offset(0.0 / 0.0), 0)
  assert_eq(fh.find_index_at_offset(0.0), 0)
  assert_eq(fh.find_index_at_offset(0.001), 1)
  assert_eq(fh.find_index_at_offset(19.999), 1)
  assert_eq(fh.find_index_at_offset(20.0), 3)
  assert_eq(fh.find_index_at_offset(39.999), 3)
  assert_eq(fh.find_index_at_offset(40.0), 4)
  assert_eq(fh.find_index_at_offset(1.0 / 0.0), 4)

  assert_eq(fh.visible_range(0.0, 20.0, overscan=0), (0, 2))
  assert_eq(fh.visible_range(0.0, 20.0, overscan=1), (0, 3))
  assert_eq(fh.visible_range(20.0, 20.0, overscan=0), (3, 4))
  assert_eq(fh.visible_range(20.0, 20.0, overscan=1), (2, 5))
  assert_eq(fh.visible_range(10.0, 20.0, overscan=0), (1, 4))
  assert_eq(fh.visible_range(0.0, 0.0, overscan=2), (0, 0))

  // All-zero heights
  let zeros = @virtual.FenwickHeights::from_heights([0.0, 0.0, 0.0])
  assert_eq(zeros.total_height(), 0.0)
  assert_eq(zeros.find_index_at_offset(0.0), 0)
  assert_eq(zeros.find_index_at_offset(5.0), 2)
  assert_eq(zeros.visible_range(0.0, 50.0, overscan=0), (0, 3))
}

///|
test "FenwickHeights handles splice, reorder, replace_all, clear, and defensive bounds validation" {
  let fh = @virtual.FenwickHeights::from_heights([10.0, 20.0, 30.0, 40.0])
  // Out-of-bounds splice rejected
  assert_false(fh.splice(-1, 1, [5.0]))
  assert_false(fh.splice(5, 0, [5.0]))
  assert_false(fh.splice(2, 3, [5.0]))
  assert_eq(fh.total_height(), 100.0)

  // Head insert + interior delete/insert
  assert_true(fh.splice(0, 0, [5.0, 15.0]))
  assert_eq(fh.length(), 6)
  assert_eq(fh.offset_of(2), 20.0)
  assert_eq(fh.total_height(), 120.0)

  assert_true(fh.splice(2, 2, [25.0]))
  // Heights now: [5, 15, 25, 30, 40] -> total 115
  assert_eq(fh.length(), 5)
  assert_eq(fh.total_height(), 115.0)
  assert_eq(fh.offset_of(3), 45.0)

  // Canonical swap & reposition reorder
  assert_true(fh.apply_reorder(@delta.ReorderInfo::from_swap(0, 4, 1)))
  assert_eq(fh.height_at(0), Some(40.0))
  assert_eq(fh.height_at(4), Some(5.0))
  assert_eq(fh.offset_of(1), 40.0)

  assert_true(fh.apply_reorder(@delta.ReorderInfo::from_reposition(3, 0, 2)))
  // Previous: [40, 15, 25, 30, 5] -> reposition [3..5) to 0 -> [30, 5, 40, 15, 25]
  assert_eq(fh.height_at(0), Some(30.0))
  assert_eq(fh.height_at(1), Some(5.0))
  assert_eq(fh.height_at(2), Some(40.0))
  assert_eq(fh.offset_of(3), 75.0)

  // Defensive validation rejects out-of-bounds and non-closed permutations
  let oob_swap = @delta.ReorderInfo::from_swap(0, 5, 1)
  assert_false(fh.apply_reorder(oob_swap))
  let oob_moves = @delta.ReorderInfo::from_moves(Reorder, [(0, 9), (9, 0)])
  assert_false(fh.apply_reorder(oob_moves))
  let bad_non_closed = @delta.ReorderInfo::from_moves(Reorder, [(0, 1)])
  assert_false(fh.apply_reorder(bad_non_closed))
  // State remained untouched after rejected reorders
  assert_eq(fh.height_at(0), Some(30.0))
  assert_eq(fh.total_height(), 115.0)

  fh.replace_all([12.0, 18.0])
  assert_eq(fh.length(), 2)
  assert_eq(fh.total_height(), 30.0)
  fh.clear()
  assert_true(fh.is_empty())
  assert_eq(fh.total_height(), 0.0)
}

///|
test "FenwickHeights scales to 100,000 variable-height rows with exact O(log N) lookups" {
  let n : Int32 = 100_000
  let heights : Array[Double] = Array(capacity=n)
  for i = 0; i < n; i = i + 1 {
    // Periodic variable heights: 20, 28, 36, 44, 52 (period sum = 180 over 5 rows)
    heights.push(20.0 + (i % 5).to_double() * 8.0)
  }
  let fh = @virtual.FenwickHeights::from_heights(heights)
  assert_eq(fh.length(), 100_000)
  assert_eq(fh.total_height(), 20_000.0 * 180.0)
  assert_eq(fh.offset_of(50_000), 10_000.0 * 180.0)
  assert_eq(fh.find_index_at_offset(10_000.0 * 180.0), 50_000)
  assert_eq(fh.find_index_at_offset(10_000.0 * 180.0 + 19.5), 50_000)
  assert_eq(fh.find_index_at_offset(10_000.0 * 180.0 + 20.0), 50_001)

  // Update one row near the front and check offset propagation near the end
  assert_true(fh.update(0, 120.0)) // +100.0
  assert_eq(fh.offset_of(50_000), 10_000.0 * 180.0 + 100.0)
  assert_eq(fh.total_height(), 20_000.0 * 180.0 + 100.0)
  assert_eq(fh.find_index_at_offset(10_000.0 * 180.0 + 100.0), 50_000)
}
