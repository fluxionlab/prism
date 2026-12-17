///|
/// Sanitizes a row height to a finite non-negative `Double`.
/// `NaN`, infinities, and negative values clamp to `0.0`.
pub fn sanitize_height(height : Double) -> Double {
  @headless.sanitize_size(height)
}

///|
/// Sanitizes a non-negative finite offset/dimension to `>= 0.0`.
fn sanitize_non_negative(value : Double) -> Double {
  @headless.sanitize_non_negative(value)
}

///|
/// Sanitizes a positive finite dimension, falling back to `fallback` when
/// `value` is `NaN`, infinite, or `<= 0.0`.
fn sanitize_positive(value : Double, fallback : Double) -> Double {
  let s = @headless.sanitize_size(value)
  if s <= 0.0 {
    fallback
  } else {
    s
  }
}

///|
/// Incremental prefix-sum index (1-indexed Fenwick / Binary Indexed Tree)
/// maintaining variable non-negative row heights with `O(log N)` single-row
/// height updates, prefix offset queries, and offset-to-index lookup.
///
/// Delegates to `@headless.FenwickHeights` while preserving `@virtual`'s public
/// API surface.
pub struct FenwickHeights {
  priv inner : @headless.FenwickHeights
}

///|
/// Creates a `FenwickHeights` table of `count` rows initialized to
/// `sanitize_height(default_height)`.
pub fn FenwickHeights::new(
  count : Int32,
  default_height : Double,
) -> FenwickHeights {
  { inner: @headless.FenwickHeights::new(count, default_height), }
}

///|
/// Creates a `FenwickHeights` table from an explicit height array,
/// sanitizing each entry to a finite non-negative `Double`.
pub fn FenwickHeights::from_heights(heights : Array[Double]) -> FenwickHeights {
  { inner: @headless.FenwickHeights::from_sizes(heights), }
}

///|
/// Returns the number of tracked rows.
pub fn FenwickHeights::length(self : FenwickHeights) -> Int32 {
  self.inner.length()
}

///|
/// Returns `true` iff the height table is empty.
pub fn FenwickHeights::is_empty(self : FenwickHeights) -> Bool {
  self.inner.is_empty()
}

///|
/// Returns the stored height at `index`, or `None` if out of bounds.
pub fn FenwickHeights::height_at(
  self : FenwickHeights,
  index : Int32,
) -> Double? {
  self.inner.size_at(index)
}

///|
/// Returns the cumulative top Y offset of `index` in `O(log N)` time.
/// `offset_of(0) == 0.0`, and `offset_of(length()) == total_height()`.
pub fn FenwickHeights::offset_of(
  self : FenwickHeights,
  index : Int32,
) -> Double {
  self.inner.offset_of(index)
}

///|
/// Returns the total height of all rows in `O(log N)` time.
pub fn FenwickHeights::total_height(self : FenwickHeights) -> Double {
  self.inner.total_size()
}

///|
/// Updates the height of row `index` in `O(log N)` time.
/// Returns `true` iff `index` is in bounds and the sanitized height changed.
pub fn FenwickHeights::update(
  self : FenwickHeights,
  index : Int32,
  new_height : Double,
) -> Bool {
  self.inner.set_size(index, new_height)
}

///|
/// Swaps the heights of rows `a` and `b` in `O(log N)` time.
/// Returns `true` iff both indices are valid.
pub fn FenwickHeights::swap(
  self : FenwickHeights,
  a : Int32,
  b : Int32,
) -> Bool {
  self.inner.swap(a, b)
}

///|
/// Applies a structural splice (`delete_count` rows removed at `start`,
/// replaced by `inserted_heights`) and rebuilds the BIT in `O(N)`.
/// Returns `false` if `start` or `delete_count` is out of bounds.
pub fn FenwickHeights::splice(
  self : FenwickHeights,
  start : Int32,
  delete_count : Int32,
  inserted_heights : Array[Double],
) -> Bool {
  self.inner.splice(start, delete_count, inserted_heights)
}

///|
/// Validates that a `@delta.ReorderInfo` only references in-bounds indices
/// `[0, length)` and forms a valid bijection on moved indices.
pub fn validate_reorder_info(
  info : @delta.ReorderInfo,
  length : Int32,
) -> Result[Unit, String] {
  @headless.validate_reorder_info(info, length)
}

///|
/// Reorders stored heights according to `info`.
/// Uses `O(limit * log N)` updates for canonical swaps and `O(N)` rebuild for
/// general permutations. Returns `false` if `info` is invalid for the current length.
pub fn FenwickHeights::apply_reorder(
  self : FenwickHeights,
  info : @delta.ReorderInfo,
) -> Bool {
  self.inner.apply_reorder(info)
}

///|
/// Replaces all stored heights and rebuilds the BIT in `O(N)`.
pub fn FenwickHeights::replace_all(
  self : FenwickHeights,
  heights : Array[Double],
) -> Unit {
  self.inner.replace_all(heights)
}

///|
/// Clears all stored heights.
pub fn FenwickHeights::clear(self : FenwickHeights) -> Unit {
  self.inner.clear()
}

///|
/// Finds the 0-based row index covering vertical offset `y` in `O(log N)` time.
///
/// Edge cases:
/// - Empty table returns `0`.
/// - `y <= 0.0` (or `NaN`) returns `0` (including when row 0 has `0.0` height).
/// - For `y > 0.0`, returns the first row whose end offset strictly exceeds `y`,
///   clamped to `length() - 1` when `y >= total_height()`.
pub fn FenwickHeights::find_index_at_offset(
  self : FenwickHeights,
  y : Double,
) -> Int32 {
  self.inner.index_at_offset(y)
}

///|
/// Computes the half-open materialized index range `[start, end)` for a
/// viewport `[scroll_y, scroll_y + viewport_height)` expanded by `overscan`
/// rows on each side, clamped to `[0, length()]`.
pub fn FenwickHeights::visible_range(
  self : FenwickHeights,
  scroll_y : Double,
  viewport_height : Double,
  overscan~ : Int32 = 0,
) -> (Int32, Int32) {
  self.inner.visible_range(scroll_y, viewport_height, overscan~)
}
