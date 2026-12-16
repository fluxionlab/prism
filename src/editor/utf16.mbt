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
#derive(Eq)
priv enum GcbClass {
  CR
  LF
  Control
  Extend
  ZWJ
  RegionalIndicator
  Prepend
  SpacingMark
  L
  V
  T
  LV
  LVT
  Other
}

///|
fn decode_code_point_at(text : String, offset : Int32) -> (Int32, Int32) {
  let len = text.length()
  let cu = text.code_unit_at(offset).to_int()
  if is_high_surrogate(cu) && offset + 1 < len {
    let lo = text.code_unit_at(offset + 1).to_int()
    if is_low_surrogate(lo) {
      let cp = 0x10000 + ((cu - 0xD800) << 10) + (lo - 0xDC00)
      return (cp, offset + 2)
    }
  }
  (cu, offset + 1)
}

///|
fn decode_code_point_before(text : String, offset : Int32) -> (Int32, Int32) {
  let cu = text.code_unit_at(offset - 1).to_int()
  if is_low_surrogate(cu) && offset >= 2 {
    let hi = text.code_unit_at(offset - 2).to_int()
    if is_high_surrogate(hi) {
      let cp = 0x10000 + ((hi - 0xD800) << 10) + (cu - 0xDC00)
      return (cp, offset - 2)
    }
  }
  (cu, offset - 1)
}

///|
fn is_gcb_control(cp : Int32) -> Bool {
  (cp >= 0x0000 && cp <= 0x0009) ||
  cp == 0x000B ||
  cp == 0x000C ||
  (cp >= 0x000E && cp <= 0x001F) ||
  (cp >= 0x007F && cp <= 0x009F) ||
  cp == 0x00AD ||
  cp == 0x061C ||
  cp == 0x200E ||
  cp == 0x200F ||
  cp == 0x2028 ||
  cp == 0x2029 ||
  (cp >= 0x202A && cp <= 0x202E) ||
  (cp >= 0x2060 && cp <= 0x2064) ||
  (cp >= 0x2066 && cp <= 0x206F) ||
  cp == 0xFEFF ||
  (cp >= 0xFFF9 && cp <= 0xFFFB)
}

///|
fn is_gcb_extend(cp : Int32) -> Bool {
  (cp >= 0x0300 && cp <= 0x036F) || // Combining Diacritical Marks
  (cp >= 0x0483 && cp <= 0x0489) ||
  (cp >= 0x0591 && cp <= 0x05BD) ||
  cp == 0x05BF ||
  cp == 0x05C1 ||
  cp == 0x05C2 ||
  cp == 0x05C4 ||
  cp == 0x05C5 ||
  cp == 0x05C7 ||
  (cp >= 0x0610 && cp <= 0x061A) ||
  (cp >= 0x064B && cp <= 0x065F) ||
  cp == 0x0670 ||
  (cp >= 0x06D6 && cp <= 0x06DC) ||
  (cp >= 0x06DF && cp <= 0x06E4) ||
  cp == 0x06E7 ||
  cp == 0x06E8 ||
  (cp >= 0x06EA && cp <= 0x06ED) ||
  cp == 0x0711 ||
  (cp >= 0x0730 && cp <= 0x074A) ||
  (cp >= 0x07A6 && cp <= 0x07B0) ||
  (cp >= 0x07EB && cp <= 0x07F3) ||
  cp == 0x07FD ||
  cp == 0x0901 ||
  cp == 0x0902 ||
  cp == 0x093C ||
  (cp >= 0x0941 && cp <= 0x0948) ||
  cp == 0x094D ||
  (cp >= 0x0951 && cp <= 0x0957) ||
  cp == 0x0962 ||
  cp == 0x0963 ||
  cp == 0x0E31 ||
  (cp >= 0x0E34 && cp <= 0x0E3A) ||
  (cp >= 0x0E47 && cp <= 0x0E4E) ||
  (cp >= 0x1AB0 && cp <= 0x1AFF) || // Combining Diacritical Marks Extended
  (cp >= 0x1DC0 && cp <= 0x1DFF) || // Combining Diacritical Marks Supplement
  cp == 0x200C || // ZWNJ
  (cp >= 0x20D0 && cp <= 0x20FF) || // Combining Marks for Symbols (incl. U+20E3 keycap)
  (cp >= 0x302A && cp <= 0x302F) ||
  cp == 0x3099 ||
  cp == 0x309A ||
  (cp >= 0xFE00 && cp <= 0xFE0F) || // Variation Selectors (FE0E / FE0F)
  (cp >= 0xFE20 && cp <= 0xFE2F) || // Combining Half Marks
  cp == 0xFF9E ||
  cp == 0xFF9F ||
  (cp >= 0x1F3FB && cp <= 0x1F3FF) || // Emoji Fitzpatrick skin tone modifiers
  (cp >= 0xE0020 && cp <= 0xE007F) || // Subdivision flag tag characters
  (cp >= 0xE0100 && cp <= 0xE01EF) // Variation Selectors Supplement
}

///|
fn is_gcb_spacing_mark(cp : Int32) -> Bool {
  cp == 0x0903 ||
  (cp >= 0x093E && cp <= 0x0940) ||
  (cp >= 0x0949 && cp <= 0x094C) ||
  cp == 0x094E ||
  cp == 0x094F
}

///|
fn is_gcb_prepend(cp : Int32) -> Bool {
  (cp >= 0x0600 && cp <= 0x0605) ||
  cp == 0x06DD ||
  cp == 0x070F ||
  cp == 0x0890 ||
  cp == 0x0891 ||
  cp == 0x08E2 ||
  cp == 0x110BD ||
  cp == 0x110CD
}

///|
fn is_extended_pictographic(cp : Int32) -> Bool {
  if cp >= 0x1F000 && cp <= 0x1FAFF {
    return !(cp >= 0x1F1E6 && cp <= 0x1F1FF) &&
      !(cp >= 0x1F3FB && cp <= 0x1F3FF)
  }
  if cp >= 0x1FC00 && cp <= 0x1FFFD {
    return true
  }
  (cp >= 0x2600 && cp <= 0x27BF) ||
  cp == 0x00A9 ||
  cp == 0x00AE ||
  cp == 0x203C ||
  cp == 0x2049 ||
  cp == 0x2122 ||
  cp == 0x2139 ||
  (cp >= 0x2194 && cp <= 0x2199) ||
  cp == 0x21A9 ||
  cp == 0x21AA ||
  cp == 0x231A ||
  cp == 0x231B ||
  cp == 0x2328 ||
  cp == 0x23CF ||
  (cp >= 0x23E9 && cp <= 0x23F3) ||
  (cp >= 0x23F8 && cp <= 0x23FA) ||
  cp == 0x24C2 ||
  cp == 0x25AA ||
  cp == 0x25AB ||
  cp == 0x25B6 ||
  cp == 0x25C0 ||
  (cp >= 0x25FB && cp <= 0x25FE) ||
  cp == 0x2934 ||
  cp == 0x2935 ||
  (cp >= 0x2B05 && cp <= 0x2B07) ||
  cp == 0x2B1B ||
  cp == 0x2B1C ||
  cp == 0x2B50 ||
  cp == 0x2B55 ||
  cp == 0x3030 ||
  cp == 0x303D ||
  cp == 0x3297 ||
  cp == 0x3299
}

///|
fn classify_gcb(cp : Int32) -> GcbClass {
  if cp == 0x000D {
    return GcbClass::CR
  }
  if cp == 0x000A {
    return GcbClass::LF
  }
  if cp == 0x200D {
    return GcbClass::ZWJ
  }
  if cp >= 0x1F1E6 && cp <= 0x1F1FF {
    return GcbClass::RegionalIndicator
  }
  if is_gcb_extend(cp) {
    return GcbClass::Extend
  }
  if is_gcb_control(cp) {
    return GcbClass::Control
  }
  if is_gcb_spacing_mark(cp) {
    return GcbClass::SpacingMark
  }
  if is_gcb_prepend(cp) {
    return GcbClass::Prepend
  }
  if (cp >= 0x1100 && cp <= 0x115F) || (cp >= 0xA960 && cp <= 0xA97C) {
    return GcbClass::L
  }
  if (cp >= 0x1160 && cp <= 0x11A7) || (cp >= 0xD7B0 && cp <= 0xD7C6) {
    return GcbClass::V
  }
  if (cp >= 0x11A8 && cp <= 0x11FF) || (cp >= 0xD7CB && cp <= 0xD7FB) {
    return GcbClass::T
  }
  if cp >= 0xAC00 && cp <= 0xD7A3 {
    if (cp - 0xAC00) % 28 == 0 {
      return GcbClass::LV
    } else {
      return GcbClass::LVT
    }
  }
  GcbClass::Other
}

///|
/// Scans one UAX #29 Extended Grapheme Cluster forward starting at a known
/// cluster boundary `start` (`0 <= start < text.length()`).
fn scan_next_cluster_from_boundary(text : String, start : Int32) -> Int32 {
  let len = text.length()
  if start >= len {
    return len
  }
  let (cp0, next0) = decode_code_point_at(text, start)
  let mut pos = next0
  let mut prev_gcb = classify_gcb(cp0)
  let mut in_ext_pict = is_extended_pictographic(cp0)
  let mut after_ext_pict_zwj = false
  let mut ri_odd = prev_gcb == GcbClass::RegionalIndicator
  while pos < len {
    let (cp, next_p) = decode_code_point_at(text, pos)
    let curr_gcb = classify_gcb(cp)
    let curr_ext_pict = is_extended_pictographic(cp)
    let join = if prev_gcb == GcbClass::CR && curr_gcb == GcbClass::LF {
      true
    } else if prev_gcb == GcbClass::Control ||
      prev_gcb == GcbClass::CR ||
      prev_gcb == GcbClass::LF {
      false
    } else if curr_gcb == GcbClass::Control ||
      curr_gcb == GcbClass::CR ||
      curr_gcb == GcbClass::LF {
      false
    } else if prev_gcb == GcbClass::L &&
      (
        curr_gcb == GcbClass::L ||
        curr_gcb == GcbClass::V ||
        curr_gcb == GcbClass::LV ||
        curr_gcb == GcbClass::LVT
      ) {
      true
    } else if (prev_gcb == GcbClass::LV || prev_gcb == GcbClass::V) &&
      (curr_gcb == GcbClass::V || curr_gcb == GcbClass::T) {
      true
    } else if (prev_gcb == GcbClass::LVT || prev_gcb == GcbClass::T) &&
      curr_gcb == GcbClass::T {
      true
    } else if curr_gcb == GcbClass::Extend || curr_gcb == GcbClass::ZWJ {
      true
    } else if curr_gcb == GcbClass::SpacingMark {
      true
    } else if prev_gcb == GcbClass::Prepend {
      true
    } else if after_ext_pict_zwj && curr_ext_pict {
      true
    } else if ri_odd && curr_gcb == GcbClass::RegionalIndicator {
      true
    } else {
      false
    }
    if !join {
      return pos
    }
    pos = next_p
    if curr_gcb == GcbClass::Extend {
      after_ext_pict_zwj = false
    } else if curr_gcb == GcbClass::ZWJ {
      after_ext_pict_zwj = in_ext_pict
      in_ext_pict = false
    } else if curr_ext_pict {
      in_ext_pict = true
      after_ext_pict_zwj = false
    } else {
      in_ext_pict = false
      after_ext_pict_zwj = false
    }
    if curr_gcb == GcbClass::RegionalIndicator {
      ri_odd = !ri_odd
    } else {
      ri_odd = false
    }
    prev_gcb = curr_gcb
  }
  pos
}

///|
/// Finds a guaranteed cluster boundary `<= pos` so forward cluster scanning
/// runs in O(1) amortized time with exact UAX #29 parity for ZWJ and
/// Regional Indicator sequences.
fn find_sync_boundary_at_or_before(text : String, pos : Int32) -> Int32 {
  let len = text.length()
  let mut p = clamp_utf16(text, pos)
  if p > 0 &&
    p < len &&
    is_high_surrogate(text.code_unit_at(p - 1).to_int()) &&
    is_low_surrogate(text.code_unit_at(p).to_int()) {
    p = p - 1
  }
  while p > 0 {
    let (prev_cp, prev_start) = decode_code_point_before(text, p)
    let prev_gcb = classify_gcb(prev_cp)
    if prev_gcb == GcbClass::LF || prev_gcb == GcbClass::Control {
      return p
    }
    if prev_gcb == GcbClass::Other && !is_extended_pictographic(prev_cp) {
      if p >= len {
        return p
      }
      let (curr_cp, _) = decode_code_point_at(text, p)
      let curr_gcb = classify_gcb(curr_cp)
      if curr_gcb != GcbClass::Extend &&
        curr_gcb != GcbClass::ZWJ &&
        curr_gcb != GcbClass::SpacingMark {
        return p
      }
    }
    p = prev_start
  }
  0
}

///|
/// Returns `true` when `offset` is a valid UAX #29 Extended Grapheme Cluster
/// boundary in `text`, never splitting surrogate pairs, `\r\n`, combining
/// marks, variation selectors, skin tone modifiers, ZWJ Emoji sequences, or
/// Regional Indicator flag pairs.
pub fn is_cluster_boundary(text : String, offset : Int32) -> Bool {
  let len = text.length()
  if offset < 0 || offset > len {
    return false
  }
  if offset == 0 || offset == len {
    return true
  }
  let sync = find_sync_boundary_at_or_before(text, offset)
  let mut cur = sync
  while cur < offset {
    cur = scan_next_cluster_from_boundary(text, cur)
  }
  cur == offset
}

///|
/// Clamps `offset` into `[0, text.length()]` and snaps it downward to the start
/// of the enclosing Extended Grapheme Cluster if it falls inside a multi-unit
/// cluster (surrogate pair, `\r\n`, combining mark, ZWJ Emoji, flag pair, etc.).
pub fn snap_utf16_down(text : String, offset : Int32) -> Int32 {
  let len = text.length()
  let off = clamp_utf16(text, offset)
  if off == 0 || off == len {
    return off
  }
  let sync = find_sync_boundary_at_or_before(text, off)
  let mut cur = sync
  while cur < off {
    let next = scan_next_cluster_from_boundary(text, cur)
    if next > off {
      return cur
    }
    cur = next
  }
  cur
}

///|
/// Clamps `offset` into `[0, text.length()]` and snaps it upward to the end of
/// the enclosing Extended Grapheme Cluster if it falls inside a multi-unit
/// cluster.
pub fn snap_utf16_up(text : String, offset : Int32) -> Int32 {
  let len = text.length()
  let off = clamp_utf16(text, offset)
  if off == 0 || off == len {
    return off
  }
  let sync = find_sync_boundary_at_or_before(text, off)
  let mut cur = sync
  while cur < off {
    cur = scan_next_cluster_from_boundary(text, cur)
  }
  cur
}

///|
/// Advances one Extended Grapheme Cluster forward from `offset` (snapping
/// downward first if `offset` falls inside a multi-unit cluster). Returns
/// `text.length()` at EOF.
pub fn next_cluster_boundary(text : String, offset : Int32) -> Int32 {
  let len = text.length()
  let off = snap_utf16_down(text, offset)
  if off >= len {
    return len
  }
  scan_next_cluster_from_boundary(text, off)
}

///|
/// Moves one Extended Grapheme Cluster backward from `offset` (snapping
/// downward first if `offset` falls inside a multi-unit cluster). Returns `0`
/// at BOF.
pub fn prev_cluster_boundary(text : String, offset : Int32) -> Int32 {
  let off = snap_utf16_down(text, offset)
  if off <= 0 {
    return 0
  }
  let sync = find_sync_boundary_at_or_before(text, off - 1)
  let mut cur = sync
  let mut prev = sync
  while cur < off {
    prev = cur
    cur = scan_next_cluster_from_boundary(text, cur)
  }
  prev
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
/// Returns the cluster-aligned UTF-16 word range enclosing `offset`,
/// distinguishing ASCII word runs (`[A-Za-z0-9_]`), CJK character runs,
/// punctuation/symbol runs (including Emoji), and horizontal whitespace runs.
///
/// At EOF or immediately before a hard newline, falls back to the preceding
/// non-newline run on the same line; on an empty line or empty text, returns
/// an empty `TextRange` at the snapped offset.
pub fn word_range_at(text : String, offset : Int32) -> TextRange {
  let len = text.length()
  if len == 0 {
    return TextRange::empty(0)
  }
  let mut pos = snap_utf16_down(text, offset)
  if pos >= len {
    let prev = prev_cluster_boundary(text, len)
    if classify_cluster_at(text, prev) == WordCharClass::Newline {
      return TextRange::empty(len)
    }
    pos = prev
  } else if classify_cluster_at(text, pos) == WordCharClass::Newline {
    if pos > 0 {
      let prev = prev_cluster_boundary(text, pos)
      if classify_cluster_at(text, prev) != WordCharClass::Newline {
        pos = prev
      } else {
        return TextRange::empty(pos)
      }
    } else {
      return TextRange::empty(pos)
    }
  }
  let cls = classify_cluster_at(text, pos)
  let mut start = pos
  while start > 0 {
    let p = prev_cluster_boundary(text, start)
    if classify_cluster_at(text, p) == cls {
      start = p
    } else {
      break
    }
  }
  let mut end = next_cluster_boundary(text, pos)
  while end < len && classify_cluster_at(text, end) == cls {
    end = next_cluster_boundary(text, end)
  }
  TextRange::new(start, end)
}

///|
/// Returns the cluster-aligned UTF-16 logical line range containing `offset`.
///
/// By default (`include_newline=false`) stops immediately before any trailing
/// `\n` or `\r\n`; pass `include_newline=true` to include the line terminator.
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
