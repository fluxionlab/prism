///|
/// Sanitizes a row height to a finite non-negative `Double`.
/// `NaN`, infinities, and negative values clamp to `0.0`.
pub fn sanitize_height(height : Double) -> Double {
  if height.is_nan() || height.is_inf() || height <= 0.0 {
    0.0
  } else {
    height
  }
}

///|
/// Sanitizes a non-negative finite offset/dimension to `>= 0.0`.
fn sanitize_non_negative(value : Double) -> Double {
  if value.is_nan() || value.is_inf() || value <= 0.0 {
    0.0
  } else {
    value
  }
}

///|
/// Sanitizes a positive finite dimension, falling back to `fallback` when
/// `value` is `NaN`, infinite, or `<= 0.0`.
fn sanitize_positive(value : Double, fallback : Double) -> Double {
  if value.is_nan() || value.is_inf() || value <= 0.0 {
    fallback
  } else {
    value
  }
}

///|
/// Returns the largest power of two `<= n` (requires `n >= 1`).
fn max_power_of_two(n : Int32) -> Int32 {
  let mut step : Int32 = 1
  let half = n / 2
  while step <= half {
    step = step << 1
  }
  step
}

///|
/// Incremental prefix-sum index (1-indexed Fenwick / Binary Indexed Tree)
/// maintaining variable non-negative row heights with `O(log N)` single-row
/// height updates, prefix offset queries, and offset-to-index lookup.
pub struct FenwickHeights {
  priv mut heights : Array[Double]
  priv mut bit : Array[Double]
}

///|
/// Creates a `FenwickHeights` table of `count` rows initialized to
/// `sanitize_height(default_height)`.
pub fn FenwickHeights::new(
  count : Int32,
  default_height : Double,
) -> FenwickHeights {
  let n = if count < 0 { 0 } else { count }
  let h = sanitize_height(default_height)
  let heights : Array[Double] = Array::make(n, h)
  let bit : Array[Double] = Array::make(n + 1, 0.0)
  let tree : FenwickHeights = { heights, bit }
  tree.rebuild()
  tree
}

///|
/// Creates a `FenwickHeights` table from an explicit height array,
/// sanitizing each entry to a finite non-negative `Double`.
pub fn FenwickHeights::from_heights(heights : Array[Double]) -> FenwickHeights {
  let n = heights.length()
  let sanitized : Array[Double] = Array(capacity=n)
  for i = 0; i < n; i = i + 1 {
    sanitized.push(sanitize_height(heights[i]))
  }
  let bit : Array[Double] = Array::make(n + 1, 0.0)
  let tree : FenwickHeights = { heights: sanitized, bit }
  tree.rebuild()
  tree
}

///|
/// Rebuilds the internal 1-indexed BIT in `O(N)` time using pure non-negative
/// additions.
fn FenwickHeights::rebuild(self : FenwickHeights) -> Unit {
  let n = self.heights.length()
  if self.bit.length() != n + 1 {
    self.bit = Array::make(n + 1, 0.0)
  } else {
    self.bit[0] = 0.0
  }
  for i = 0; i < n; i = i + 1 {
    self.bit[i + 1] = self.heights[i]
  }
  for i = 1; i <= n; i = i + 1 {
    let parent = i + (i & -i)
    if parent <= n {
      self.bit[parent] = self.bit[parent] + self.bit[i]
    }
  }
}

///|
/// Applies a point delta at 0-based `index` in `O(log N)` time.
fn FenwickHeights::add_delta(
  self : FenwickHeights,
  index : Int32,
  delta : Double,
) -> Unit {
  let n = self.heights.length()
  let mut i = index + 1
  while i <= n {
    let next = self.bit[i] + delta
    self.bit[i] = if next < 0.0 { 0.0 } else { next }
    i = i + (i & -i)
  }
}

///|
/// Returns the number of tracked rows.
pub fn FenwickHeights::length(self : FenwickHeights) -> Int32 {
  self.heights.length()
}

///|
/// Returns `true` iff the height table is empty.
pub fn FenwickHeights::is_empty(self : FenwickHeights) -> Bool {
  self.heights.is_empty()
}

///|
/// Returns the stored height at `index`, or `None` if out of bounds.
pub fn FenwickHeights::height_at(
  self : FenwickHeights,
  index : Int32,
) -> Double? {
  if index < 0 || index >= self.heights.length() {
    None
  } else {
    Some(self.heights[index])
  }
}

///|
/// Returns the prefix sum of heights for `[0, count)` clamped to `[0, length]`.
fn FenwickHeights::prefix_sum(self : FenwickHeights, count : Int32) -> Double {
  let n = self.heights.length()
  if count <= 0 || n == 0 {
    return 0.0
  }
  let mut i = if count > n { n } else { count }
  let mut sum = 0.0
  while i > 0 {
    sum = sum + self.bit[i]
    i = i - (i & -i)
  }
  if sum < 0.0 {
    0.0
  } else {
    sum
  }
}

///|
/// Returns the cumulative top Y offset of `index` in `O(log N)` time.
/// `offset_of(0) == 0.0`, and `offset_of(length()) == total_height()`.
pub fn FenwickHeights::offset_of(
  self : FenwickHeights,
  index : Int32,
) -> Double {
  self.prefix_sum(index)
}

///|
/// Returns the total height of all rows in `O(log N)` time.
pub fn FenwickHeights::total_height(self : FenwickHeights) -> Double {
  self.prefix_sum(self.heights.length())
}

///|
/// Updates the height of row `index` in `O(log N)` time.
/// Returns `true` iff `index` is in bounds and the sanitized height changed.
pub fn FenwickHeights::update(
  self : FenwickHeights,
  index : Int32,
  new_height : Double,
) -> Bool {
  if index < 0 || index >= self.heights.length() {
    return false
  }
  let h = sanitize_height(new_height)
  let old = self.heights[index]
  if h == old {
    return false
  }
  self.heights[index] = h
  self.add_delta(index, h - old)
  true
}

///|
/// Swaps the heights of rows `a` and `b` in `O(log N)` time.
/// Returns `true` iff both indices are valid.
pub fn FenwickHeights::swap(
  self : FenwickHeights,
  a : Int32,
  b : Int32,
) -> Bool {
  let n = self.heights.length()
  if a < 0 || a >= n || b < 0 || b >= n {
    return false
  }
  if a == b {
    return true
  }
  let ha = self.heights[a]
  let hb = self.heights[b]
  if ha != hb {
    self.heights[a] = hb
    self.heights[b] = ha
    self.add_delta(a, hb - ha)
    self.add_delta(b, ha - hb)
  }
  true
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
  let n = self.heights.length()
  if start < 0 || delete_count < 0 || start > n || delete_count > n - start {
    return false
  }
  let ins_len = inserted_heights.length()
  if delete_count == 0 && ins_len == 0 {
    return true
  }
  let new_len = n - delete_count + ins_len
  let next : Array[Double] = Array(capacity=new_len)
  for i = 0; i < start; i = i + 1 {
    next.push(self.heights[i])
  }
  for i = 0; i < ins_len; i = i + 1 {
    next.push(sanitize_height(inserted_heights[i]))
  }
  let tail_start = start + delete_count
  for i = tail_start; i < n; i = i + 1 {
    next.push(self.heights[i])
  }
  self.heights = next
  self.rebuild()
  true
}

///|
/// Validates that a `@delta.ReorderInfo` only references in-bounds indices
/// `[0, length)` and forms a valid bijection on moved indices.
pub fn validate_reorder_info(
  info : @delta.ReorderInfo,
  length : Int32,
) -> Result[Unit, String] {
  if length < 0 {
    return Err("negative list length")
  }
  if info.moved_count == 0 {
    return Ok(())
  }
  if length == 0 {
    return Err("reorder on empty list")
  }
  match info.affected_range {
    Some((lo, hi)) =>
      if lo < 0 || hi < lo || hi >= length {
        return Err("reorder affected_range out of bounds")
      }
    None => ()
  }
  if info.is_permutation() {
    let plen = info.permutation_length()
    if plen < 0 || plen > length {
      return Err("reorder permutation length exceeds list length")
    }
    return Ok(())
  }
  if info.is_canonical_swap() || info.is_canonical_reposition() {
    match (info.start, info.new_start, info.limit) {
      (Some(s), Some(ns), Some(lim)) => {
        if lim < 0 {
          return Err("reorder limit is negative")
        }
        if lim > 0 {
          if s < 0 || ns < 0 || s > length - lim || ns > length - lim {
            return Err("reorder block range out of bounds")
          }
          if info.is_canonical_swap() {
            let dist = if s > ns { s - ns } else { ns - s }
            if dist < lim {
              return Err("swap ranges overlap")
            }
          }
        }
        return Ok(())
      }
      _ => return Err("malformed canonical reorder metadata")
    }
  }
  let moves = info.moves()
  let seen_src : Map[Int32, Unit] = Map([], capacity=moves.length())
  let seen_dst : Map[Int32, Unit] = Map([], capacity=moves.length())
  for pair in moves {
    let (old_idx, new_idx) = pair
    if old_idx < 0 || old_idx >= length || new_idx < 0 || new_idx >= length {
      return Err("reorder move index out of bounds")
    }
    if seen_src.contains(old_idx) {
      return Err("reorder contains duplicate source index")
    }
    if seen_dst.contains(new_idx) {
      return Err("reorder contains duplicate destination index")
    }
    seen_src.set(old_idx, ())
    seen_dst.set(new_idx, ())
  }
  for src, _ in seen_src {
    if !seen_dst.contains(src) {
      return Err("reorder move set is not a closed permutation")
    }
  }
  Ok(())
}

///|
/// Reorders stored heights according to `info`.
/// Uses `O(limit * log N)` updates for canonical swaps and `O(N)` rebuild for
/// general permutations. Returns `false` if `info` is invalid for the current length.
pub fn FenwickHeights::apply_reorder(
  self : FenwickHeights,
  info : @delta.ReorderInfo,
) -> Bool {
  let n = self.heights.length()
  match validate_reorder_info(info, n) {
    Err(_) => return false
    Ok(_) => ()
  }
  if info.moved_count == 0 {
    return true
  }
  if info.is_canonical_swap() {
    match (info.start, info.new_start, info.limit) {
      (Some(start), Some(new_start), Some(limit)) => {
        if limit <= 64 {
          for i = 0; i < limit; i = i + 1 {
            ignore(self.swap(start + i, new_start + i))
          }
          return true
        }
      }
      _ => ()
    }
  }
  info.apply_to_array(self.heights)
  self.rebuild()
  true
}

///|
/// Replaces all stored heights and rebuilds the BIT in `O(N)`.
pub fn FenwickHeights::replace_all(
  self : FenwickHeights,
  heights : Array[Double],
) -> Unit {
  let n = heights.length()
  let next : Array[Double] = Array(capacity=n)
  for i = 0; i < n; i = i + 1 {
    next.push(sanitize_height(heights[i]))
  }
  self.heights = next
  self.rebuild()
}

///|
/// Clears all stored heights.
pub fn FenwickHeights::clear(self : FenwickHeights) -> Unit {
  self.heights = []
  self.bit = [0.0]
}

///|
/// Largest `pos` in `[0, n]` such that `prefix_sum(pos) <= target`.
fn FenwickHeights::upper_bound_le(
  self : FenwickHeights,
  target : Double,
) -> Int32 {
  let n = self.heights.length()
  if n == 0 || target < 0.0 {
    return 0
  }
  let mut pos : Int32 = 0
  let mut acc = 0.0
  let mut step = max_power_of_two(n)
  while step > 0 {
    let next = pos + step
    if next <= n && acc + self.bit[next] <= target {
      pos = next
      acc = acc + self.bit[next]
    }
    step = step >> 1
  }
  pos
}

///|
/// Largest `pos` in `[0, n]` such that `prefix_sum(pos) < target`.
fn FenwickHeights::lower_bound_lt(
  self : FenwickHeights,
  target : Double,
) -> Int32 {
  let n = self.heights.length()
  if n == 0 || target <= 0.0 {
    return 0
  }
  let mut pos : Int32 = 0
  let mut acc = 0.0
  let mut step = max_power_of_two(n)
  while step > 0 {
    let next = pos + step
    if next <= n && acc + self.bit[next] < target {
      pos = next
      acc = acc + self.bit[next]
    }
    step = step >> 1
  }
  pos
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
  let n = self.heights.length()
  if n == 0 {
    return 0
  }
  if y.is_nan() || y <= 0.0 {
    return 0
  }
  if y.is_inf() {
    return n - 1
  }
  let pos = self.upper_bound_le(y)
  if pos >= n {
    n - 1
  } else {
    pos
  }
}

///|
/// Computes the half-open materialized index range `[start, end)` for a
/// viewport `[scroll_y, scroll_y + viewport_height)` expanded by `overscan`
/// rows on each side, clamped to `[0, length()]`.
pub fn FenwickHeights::visible_range(
  self : FenwickHeights,
  scroll_y : Double,
  viewport_height : Double,
  overscan? : Int32 = 0,
) -> (Int32, Int32) {
  let n = self.heights.length()
  if n == 0 {
    return (0, 0)
  }
  let vh = sanitize_non_negative(viewport_height)
  if vh <= 0.0 {
    return (0, 0)
  }
  let sy = sanitize_non_negative(scroll_y)
  let ov = if overscan < 0 { 0 } else { overscan }
  let total = self.total_height()
  if total > 0.0 && sy >= total {
    let start = if n > ov { n - ov } else { 0 }
    return (start, n)
  }
  let vis_start = self.find_index_at_offset(sy)
  let bottom = sy + vh
  let pos = self.lower_bound_lt(bottom)
  let raw_end = if pos < n { pos + 1 } else { n }
  let vis_end = if raw_end < vis_start { vis_start } else { raw_end }
  let start = if vis_start > ov { vis_start - ov } else { 0 }
  let end = if n - vis_end > ov { vis_end + ov } else { n }
  (start, end)
}
