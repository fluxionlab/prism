///|
/// Returns the length of `text` in UTF-16 code units.
pub fn utf16_len(text : String) -> Int32 {
  text.length()
}

///|
/// Returns `true` if `cu` is a UTF-16 high (leading) surrogate (`0xD800..=0xDBFF`).
pub fn is_high_surrogate(cu : Int32) -> Bool {
  cu >= 0xD800 && cu <= 0xDBFF
}

///|
/// Returns `true` if `cu` is a UTF-16 low (trailing) surrogate (`0xDC00..=0xDFFF`).
pub fn is_low_surrogate(cu : Int32) -> Bool {
  cu >= 0xDC00 && cu <= 0xDFFF
}

///|
/// Clamps a UTF-16 code-unit offset to `[0, text.length()]`.
pub fn clamp_utf16(text : String, offset : Int32) -> Int32 {
  let len = text.length()
  if offset < 0 {
    0
  } else if offset > len {
    len
  } else {
    offset
  }
}

///|
/// Returns `true` when `offset` is a valid UTF-16 cluster boundary in `text`,
/// never splitting a valid surrogate pair (`0xD800..=0xDBFF` + `0xDC00..=0xDFFF`)
/// or a `\r\n` sequence.
pub fn is_cluster_boundary(text : String, offset : Int32) -> Bool {
  let len = text.length()
  if offset < 0 || offset > len {
    return false
  }
  if offset == 0 || offset == len {
    return true
  }
  let prev = text.code_unit_at(offset - 1).to_int()
  let curr = text.code_unit_at(offset).to_int()
  if is_high_surrogate(prev) && is_low_surrogate(curr) {
    return false
  }
  if prev == 0x000D && curr == 0x000A {
    return false
  }
  true
}

///|
/// Clamps `offset` into `[0, text.length()]` and snaps it downward to the start
/// of the enclosing UTF-16 cluster if it falls inside a surrogate pair or `\r\n`.
pub fn snap_utf16_down(text : String, offset : Int32) -> Int32 {
  let off = clamp_utf16(text, offset)
  if is_cluster_boundary(text, off) {
    off
  } else {
    off - 1
  }
}

///|
/// Clamps `offset` into `[0, text.length()]` and snaps it upward to the end of
/// the enclosing UTF-16 cluster if it falls inside a surrogate pair or `\r\n`.
pub fn snap_utf16_up(text : String, offset : Int32) -> Int32 {
  let off = clamp_utf16(text, offset)
  if is_cluster_boundary(text, off) {
    off
  } else {
    off + 1
  }
}

///|
/// Advances one UTF-16 cluster forward from `offset` (snapping inward first if
/// `offset` falls inside a multi-unit cluster). Returns `text.length()` at EOF.
pub fn next_cluster_boundary(text : String, offset : Int32) -> Int32 {
  let len = text.length()
  let off = snap_utf16_down(text, offset)
  if off >= len {
    return len
  }
  let cu = text.code_unit_at(off).to_int()
  if off + 1 < len {
    let next_cu = text.code_unit_at(off + 1).to_int()
    if (is_high_surrogate(cu) && is_low_surrogate(next_cu)) ||
      (cu == 0x000D && next_cu == 0x000A) {
      return off + 2
    }
  }
  off + 1
}

///|
/// Moves one UTF-16 cluster backward from `offset` (snapping downward first if
/// `offset` falls inside a multi-unit cluster). Returns `0` at BOF.
pub fn prev_cluster_boundary(text : String, offset : Int32) -> Int32 {
  let off = snap_utf16_down(text, offset)
  if off <= 0 {
    return 0
  }
  if off >= 2 {
    let prev2 = text.code_unit_at(off - 2).to_int()
    let prev1 = text.code_unit_at(off - 1).to_int()
    if (is_high_surrogate(prev2) && is_low_surrogate(prev1)) ||
      (prev2 == 0x000D && prev1 == 0x000A) {
      return off - 2
    }
  }
  off - 1
}

///|
/// Counts the number of indivisible UTF-16 clusters in `text`.
pub fn cluster_count(text : String) -> Int32 {
  let len = text.length()
  let mut i : Int32 = 0
  let mut count : Int32 = 0
  while i < len {
    i = next_cluster_boundary(text, i)
    count = count + 1
  }
  count
}

///|
/// Safely extracts a cluster-aligned UTF-16 slice `[start, end)` from `text`.
/// Out-of-bounds offsets are clamped; `start` snaps downward and `end` snaps
/// upward so surrogate pairs and `\r\n` are never split.
pub fn slice_utf16(text : String, start : Int32, end : Int32) -> String {
  let a = clamp_utf16(text, start)
  let b = clamp_utf16(text, end)
  if a >= b {
    return ""
  }
  let s = snap_utf16_down(text, a)
  let e = snap_utf16_up(text, b)
  if s >= e {
    ""
  } else {
    text.unsafe_substring(start=s, end=e)
  }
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
  let len = text.length()
  let a = clamp_utf16(text, start)
  let b = clamp_utf16(text, end)
  let (s, e) = if a >= b {
    let p = snap_utf16_down(text, a)
    (p, p)
  } else {
    (snap_utf16_down(text, a), snap_utf16_up(text, b))
  }
  let prefix = if s > 0 { text.unsafe_substring(start=0, end=s) } else { "" }
  let suffix = if e < len {
    text.unsafe_substring(start=e, end=len)
  } else {
    ""
  }
  prefix + replacement + suffix
}

///|
/// Filters out all hard newline code units (`\r\n`, `\n`, and lone `\r`) while
/// preserving all other UTF-16 code units and surrogate pairs verbatim.
pub fn sanitize_single_line(text : String) -> String {
  let len = text.length()
  let mut has_newline = false
  let mut i : Int32 = 0
  while i < len {
    let cu = text.code_unit_at(i).to_int()
    if cu == 0x000A || cu == 0x000D {
      has_newline = true
      break
    }
    i = i + 1
  }
  if !has_newline {
    return text
  }
  let buf = StringBuilder()
  let mut seg_start : Int32 = 0
  let mut idx : Int32 = 0
  while idx < len {
    let cu = text.code_unit_at(idx).to_int()
    if cu == 0x000A || cu == 0x000D {
      if idx > seg_start {
        buf.write_string(text.unsafe_substring(start=seg_start, end=idx))
      }
      idx = idx + 1
      seg_start = idx
    } else {
      idx = idx + 1
    }
  }
  if seg_start < len {
    buf.write_string(text.unsafe_substring(start=seg_start, end=len))
  }
  buf.to_string()
}

///|
fn is_hard_newline_at(text : String, offset : Int32) -> Bool {
  let len = text.length()
  if offset < 0 || offset >= len {
    return false
  }
  let cu = text.code_unit_at(offset).to_int()
  if cu == 0x000A {
    true
  } else if cu == 0x000D {
    offset + 1 < len && text.code_unit_at(offset + 1).to_int() == 0x000A
  } else {
    false
  }
}

///|
fn is_hard_newline_ending_at(text : String, offset : Int32) -> Bool {
  if offset <= 0 || offset > text.length() {
    return false
  }
  text.code_unit_at(offset - 1).to_int() == 0x000A
}

///|
/// Returns the UTF-16 offset of the start of the logical line containing
/// `offset` (aligned immediately after the preceding `\n` or `\r\n`, or `0`).
pub fn line_start_offset(text : String, offset : Int32) -> Int32 {
  let mut pos = snap_utf16_down(text, offset)
  while pos > 0 {
    if is_hard_newline_ending_at(text, pos) {
      return pos
    }
    pos = prev_cluster_boundary(text, pos)
  }
  0
}

///|
/// Returns the UTF-16 offset of the end of the logical line containing `offset`
/// (positioned immediately before the trailing `\n` or `\r\n`, or at EOF).
pub fn line_end_offset(text : String, offset : Int32) -> Int32 {
  let len = text.length()
  let mut pos = snap_utf16_down(text, offset)
  while pos < len {
    if is_hard_newline_at(text, pos) {
      return pos
    }
    pos = next_cluster_boundary(text, pos)
  }
  len
}

///|
/// Counts the number of UTF-16 clusters from the start of the logical line
/// containing `offset` to `snap_utf16_down(text, offset)`.
pub fn cluster_column_on_line(text : String, offset : Int32) -> Int32 {
  let target = snap_utf16_down(text, offset)
  let mut pos = line_start_offset(text, target)
  let mut col : Int32 = 0
  while pos < target {
    pos = next_cluster_boundary(text, pos)
    col = col + 1
  }
  col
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
  let start = snap_utf16_down(text, line_start)
  let end = snap_utf16_down(text, line_end)
  if target_col <= 0 || start >= end {
    return start
  }
  let mut pos = start
  let mut col : Int32 = 0
  while col < target_col && pos < end {
    let next = next_cluster_boundary(text, pos)
    if next > end {
      break
    }
    pos = next
    col = col + 1
  }
  pos
}

///|
#derive(Eq)
priv enum WordCharClass {
  Newline
  Whitespace
  AsciiWord
  CjkWord
  PunctOrSymbol
}

///|
fn is_cjk_word_bmp(cp : Int32) -> Bool {
  (cp >= 0x3040 && cp <= 0x30FF) || // Hiragana & Katakana
  (cp >= 0x3400 && cp <= 0x4DBF) || // CJK Unified Ideographs Ext A
  (cp >= 0x4E00 && cp <= 0x9FFF) || // CJK Unified Ideographs
  (cp >= 0xAC00 && cp <= 0xD7AF) || // Hangul Syllables
  (cp >= 0xF900 && cp <= 0xFAFF) // CJK Compatibility Ideographs
}

///|
fn is_cjk_non_bmp(cp : Int32) -> Bool {
  (cp >= 0x20000 && cp <= 0x2FA1F) || (cp >= 0x30000 && cp <= 0x323AF)
}

///|
fn is_ascii_word_unit(cu : Int32) -> Bool {
  (cu >= 0x0030 && cu <= 0x0039) || // '0'..'9'
  (cu >= 0x0041 && cu <= 0x005A) || // 'A'..'Z'
  (cu >= 0x0061 && cu <= 0x007A) || // 'a'..'z'
  cu == 0x005F // '_'
}

///|
fn classify_cluster_at(text : String, offset : Int32) -> WordCharClass {
  let len = text.length()
  if offset < 0 || offset >= len {
    return WordCharClass::Whitespace
  }
  if is_hard_newline_at(text, offset) {
    return WordCharClass::Newline
  }
  let cu = text.code_unit_at(offset).to_int()
  if cu == 0x0020 ||
    cu == 0x0009 ||
    cu == 0x000D ||
    cu == 0x00A0 ||
    cu == 0x3000 {
    return WordCharClass::Whitespace
  }
  if is_high_surrogate(cu) && offset + 1 < len {
    let lo = text.code_unit_at(offset + 1).to_int()
    if is_low_surrogate(lo) {
      let cp = 0x10000 + ((cu - 0xD800) << 10) + (lo - 0xDC00)
      if is_cjk_non_bmp(cp) {
        return WordCharClass::CjkWord
      } else {
        return WordCharClass::PunctOrSymbol
      }
    }
  }
  if is_ascii_word_unit(cu) {
    WordCharClass::AsciiWord
  } else if is_cjk_word_bmp(cu) {
    WordCharClass::CjkWord
  } else {
    WordCharClass::PunctOrSymbol
  }
}

///|
/// Advances to the next word boundary from `offset`, distinguishing ASCII
/// alphanumeric runs, CJK character runs, punctuation/symbols (including
/// Emoji), horizontal whitespace, and hard newlines while keeping all UTF-16
/// clusters intact.
pub fn next_word_boundary(text : String, offset : Int32) -> Int32 {
  let len = text.length()
  let mut pos = snap_utf16_down(text, offset)
  if pos >= len {
    return len
  }
  if classify_cluster_at(text, pos) == WordCharClass::Newline {
    return next_cluster_boundary(text, pos)
  }
  while pos < len && classify_cluster_at(text, pos) == WordCharClass::Whitespace {
    pos = next_cluster_boundary(text, pos)
  }
  if pos >= len || classify_cluster_at(text, pos) == WordCharClass::Newline {
    return pos
  }
  let cls = classify_cluster_at(text, pos)
  while pos < len && classify_cluster_at(text, pos) == cls {
    pos = next_cluster_boundary(text, pos)
  }
  pos
}

///|
/// Moves backward to the previous word boundary from `offset`, distinguishing
/// ASCII alphanumeric runs, CJK character runs, punctuation/symbols (including
/// Emoji), horizontal whitespace, and hard newlines while keeping all UTF-16
/// clusters intact.
pub fn prev_word_boundary(text : String, offset : Int32) -> Int32 {
  let mut pos = snap_utf16_down(text, offset)
  if pos <= 0 {
    return 0
  }
  let before = prev_cluster_boundary(text, pos)
  if classify_cluster_at(text, before) == WordCharClass::Newline {
    return before
  }
  while pos > 0 {
    let p = prev_cluster_boundary(text, pos)
    if classify_cluster_at(text, p) == WordCharClass::Whitespace {
      pos = p
    } else {
      break
    }
  }
  if pos <= 0 {
    return 0
  }
  let first = prev_cluster_boundary(text, pos)
  let cls = classify_cluster_at(text, first)
  if cls == WordCharClass::Newline {
    return pos
  }
  pos = first
  while pos > 0 {
    let p = prev_cluster_boundary(text, pos)
    if classify_cluster_at(text, p) == cls {
      pos = p
    } else {
      break
    }
  }
  pos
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
  let cls = classify_cluster_at(text, 0)
  cls != WordCharClass::Whitespace && cls != WordCharClass::Newline
}
