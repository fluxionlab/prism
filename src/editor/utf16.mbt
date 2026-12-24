///|
/// Returns the length of `text` in UTF-16 code units.
pub fn utf16_len(text : String) -> Int32 {
  @headless.utf16_len(text)
}

///|
/// Returns `true` if `cu` is a UTF-16 high (leading) surrogate (`0xD800..=0xDBFF`).
pub fn is_high_surrogate(cu : Int32) -> Bool {
  @headless.is_high_surrogate(cu)
}

///|
/// Returns `true` if `cu` is a UTF-16 low (trailing) surrogate (`0xDC00..=0xDFFF`).
pub fn is_low_surrogate(cu : Int32) -> Bool {
  @headless.is_low_surrogate(cu)
}

///|
/// Clamps a UTF-16 code-unit offset to `[0, text.length()]`.
pub fn clamp_utf16(text : String, offset : Int32) -> Int32 {
  @headless.clamp_offset(text, offset)
}

///|
/// Returns `true` when `offset` is a valid UAX #29 Extended Grapheme Cluster
/// boundary in `text`, never splitting surrogate pairs, `\r\n`, combining
/// marks, variation selectors, skin tone modifiers, ZWJ Emoji sequences, or
/// Regional Indicator flag pairs.
pub fn is_cluster_boundary(text : String, offset : Int32) -> Bool {
  @headless.is_grapheme_boundary(text, offset)
}

///|
/// Clamps `offset` into `[0, text.length()]` and snaps it downward to the start
/// of the enclosing Extended Grapheme Cluster if it falls inside a multi-unit
/// cluster (surrogate pair, `\r\n`, combining mark, ZWJ Emoji, flag pair, etc.).
pub fn snap_utf16_down(text : String, offset : Int32) -> Int32 {
  @headless.snap_grapheme_down(text, offset)
}

///|
/// Clamps `offset` into `[0, text.length()]` and snaps it upward to the end of
/// the enclosing Extended Grapheme Cluster if it falls inside a multi-unit
/// cluster.
pub fn snap_utf16_up(text : String, offset : Int32) -> Int32 {
  @headless.snap_grapheme_up(text, offset)
}

///|
/// Advances one Extended Grapheme Cluster forward from `offset` (snapping
/// downward first if `offset` falls inside a multi-unit cluster). Returns
/// `text.length()` at EOF.
pub fn next_cluster_boundary(text : String, offset : Int32) -> Int32 {
  @headless.next_grapheme_offset(text, offset)
}

///|
/// Moves one Extended Grapheme Cluster backward from `offset` (snapping
/// downward first if `offset` falls inside a multi-unit cluster). Returns `0`
/// at BOF.
pub fn prev_cluster_boundary(text : String, offset : Int32) -> Int32 {
  @headless.prev_grapheme_offset(
    text,
    @headless.snap_grapheme_down(text, offset),
  )
}

///|
/// Counts the number of indivisible UTF-16 clusters in `text`.
pub fn cluster_count(text : String) -> Int32 {
  @headless.grapheme_count(text)
}

///|
/// Safely extracts a cluster-aligned UTF-16 slice `[start, end)` from `text`.
/// Out-of-bounds offsets are clamped; `start` snaps downward and `end` snaps
/// upward so surrogate pairs and `\r\n` are never split.
pub fn slice_utf16(text : String, start : Int32, end : Int32) -> String {
  @headless.slice_utf16(text, start, end)
}

///|
/// Replaces the UTF-16 range `[start, end)` in `text` with `replacement` while
/// keeping all UTF-16 clusters intact.
pub fn replace_utf16_range(
  text : String,
  start : Int32,
  end : Int32,
  replacement : String,
) -> String {
  @headless.replace_utf16_range(text, start, end, replacement)
}

///|
/// Filters out all hard newline code units (`\r\n`, `\n`, and lone `\r`) while
/// preserving all other UTF-16 code units and surrogate pairs verbatim.
pub fn sanitize_single_line(text : String) -> String {
  @headless.sanitize_single_line(text)
}

///|
fn is_hard_newline_at(text : String, offset : Int32) -> Bool {
  let len = text.length()
  if offset < 0 || offset >= len {
    return false
  }
  let cu = text.code_unit_at(offset).to_int()
  cu == 0x000A || cu == 0x000D
}

///|
/// Returns the UTF-16 offset of the start of the logical line containing
/// `offset` (aligned immediately after the preceding `\r\n`, `\n`, or lone
/// `\r`, or `0`).
pub fn line_start_offset(text : String, offset : Int32) -> Int32 {
  @headless.line_start_offset(text, offset)
}

///|
/// Returns the UTF-16 offset of the end of the logical line containing `offset`
/// (positioned immediately before the trailing `\r\n`, `\n`, or lone `\r`, or
/// at EOF).
pub fn line_end_offset(text : String, offset : Int32) -> Int32 {
  @headless.line_end_offset(text, offset)
}

///|
/// Counts the number of UTF-16 clusters from the start of the logical line
/// containing `offset` to `snap_utf16_down(text, offset)`.
pub fn cluster_column_on_line(text : String, offset : Int32) -> Int32 {
  @headless.cluster_column_on_line(text, offset)
}

///|
/// Resolves the UTF-16 cluster boundary on `[line_start, line_end]` that is
/// `target_col` clusters from `line_start` (clamped to `line_end`).
pub fn offset_at_cluster_column(
  text : String,
  line_start : Int32,
  line_end : Int32,
  target_col : Int32,
) -> Int32 {
  @headless.offset_at_cluster_column(text, line_start, line_end, target_col)
}

///|
/// Advances to the next word boundary from `offset`, distinguishing ASCII
/// alphanumeric runs, CJK character runs, punctuation/symbols (including
/// Emoji), horizontal whitespace, and hard newlines while keeping all UTF-16
/// clusters intact.
pub fn next_word_boundary(text : String, offset : Int32) -> Int32 {
  @headless.next_word_offset(text, offset)
}

///|
/// Moves backward to the previous word boundary from `offset`, distinguishing
/// ASCII alphanumeric runs, CJK character runs, punctuation/symbols (including
/// Emoji), horizontal whitespace, and hard newlines while keeping all UTF-16
/// clusters intact.
pub fn prev_word_boundary(text : String, offset : Int32) -> Int32 {
  @headless.prev_word_offset(text, @headless.snap_grapheme_down(text, offset))
}

///|
/// Returns the cluster-aligned UTF-16 word range enclosing `offset`,
/// distinguishing ASCII word runs (`[A-Za-z0-9_]`), CJK character runs,
/// punctuation/symbol runs (including Emoji), and horizontal whitespace runs.
///
/// At EOF or immediately before a hard newline, falls back to the preceding
/// non-newline run on the same line; on an empty line or empty text, returns
/// an empty `TextRange` at the snapped offset.
pub fn word_range_at(text : String, offset : Int32) -> TextRange {
  let (start, end) = @headless.word_range_at(text, offset)
  TextRange::new(start, end)
}

///|
/// Returns the cluster-aligned UTF-16 logical line range containing `offset`.
///
/// By default (`include_newline=false`) stops immediately before any trailing
/// `\r\n`, `\n`, or lone `\r`; pass `include_newline=true` to include the line
/// terminator.
pub fn line_range_at(
  text : String,
  offset : Int32,
  include_newline~ : Bool = false,
) -> TextRange {
  let start = line_start_offset(text, offset)
  let mut end = line_end_offset(text, offset)
  if include_newline && end < text.length() && is_hard_newline_at(text, end) {
    end = next_cluster_boundary(text, end)
  }
  TextRange::new(start, end)
}

///|
fn is_whitespace_or_newline_at(text : String, offset : Int32) -> Bool {
  let len = text.length()
  if offset < 0 || offset >= len {
    return true
  }
  let cu = text.code_unit_at(offset).to_int()
  cu == 0x0009 ||
  cu == 0x000A ||
  cu == 0x000B ||
  cu == 0x000C ||
  cu == 0x000D ||
  cu == 0x0020 ||
  cu == 0x00A0 ||
  cu == 0x1680 ||
  (cu >= 0x2000 && cu <= 0x200A) ||
  cu == 0x202F ||
  cu == 0x205F ||
  cu == 0x3000
}

///|
fn mask_text_for_secure(text : String) -> String {
  let len = text.length()
  if len == 0 {
    return ""
  }
  let buf = StringBuilder(capacity=len)
  for i = 0; i < len; i = i + 1 {
    let cu = text.code_unit_at(i).to_int()
    if cu == 0x000A {
      buf.write_char('\n')
    } else if cu == 0x000D {
      buf.write_char('\r')
    } else {
      buf.write_char('\u{2022}')
    }
  }
  buf.to_string()
}

///|
fn secure_prev_word_boundary(text : String, offset : Int32) -> Int32 {
  let pos = snap_utf16_down(text, offset)
  if pos <= 0 {
    return 0
  }
  let ls = line_start_offset(text, pos)
  if pos > ls {
    ls
  } else {
    prev_cluster_boundary(text, pos)
  }
}

///|
fn secure_next_word_boundary(text : String, offset : Int32) -> Int32 {
  let pos = snap_utf16_down(text, offset)
  let len = text.length()
  if pos >= len {
    return len
  }
  let le = line_end_offset(text, pos)
  if pos < le {
    le
  } else {
    next_cluster_boundary(text, pos)
  }
}

///|
fn is_single_coalesceable_cluster(text : String) -> Bool {
  let len = text.length()
  if len == 0 {
    return false
  }
  let next = next_cluster_boundary(text, 0)
  if next != len {
    return false
  }
  !is_whitespace_or_newline_at(text, 0)
}
