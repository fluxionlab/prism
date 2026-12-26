///|
/// Half-open UTF-16 code-unit range `[start, end)` with invariant
/// `0 <= start <= end`.
#valtype
#derive(Eq, Hash, Debug)
pub struct TextRange {
  start : Int32
  end : Int32
}

///|
pub fn TextRange::new(start : Int32, end : Int32) -> TextRange {
  let a = if start < 0 { 0 } else { start }
  let b = if end < 0 { 0 } else { end }
  if a <= b {
    { start: a, end: b }
  } else {
    { start: b, end: a }
  }
}

///|
pub fn TextRange::empty(offset : Int32) -> TextRange {
  let p = if offset < 0 { 0 } else { offset }
  { start: p, end: p }
}

///|
pub fn TextRange::len(self : TextRange) -> Int32 {
  self.end - self.start
}

///|
pub fn TextRange::is_empty(self : TextRange) -> Bool {
  self.start == self.end
}

///|
/// Directional UTF-16 selection defined by `anchor` (fixed origin) and `focus`
/// (moving caret end). When `anchor == focus`, the selection is a collapsed caret.
#valtype
#derive(Eq, Hash, Debug)
pub struct TextSelection {
  anchor : Int32
  focus : Int32
}

///|
pub fn TextSelection::caret(offset : Int32) -> TextSelection {
  let p = if offset < 0 { 0 } else { offset }
  { anchor: p, focus: p }
}

///|
pub fn TextSelection::new(anchor : Int32, focus : Int32) -> TextSelection {
  let a = if anchor < 0 { 0 } else { anchor }
  let f = if focus < 0 { 0 } else { focus }
  { anchor: a, focus: f }
}

///|
pub fn TextSelection::start(self : TextSelection) -> Int32 {
  if self.anchor <= self.focus {
    self.anchor
  } else {
    self.focus
  }
}

///|
pub fn TextSelection::end(self : TextSelection) -> Int32 {
  if self.anchor >= self.focus {
    self.anchor
  } else {
    self.focus
  }
}

///|
pub fn TextSelection::range(self : TextSelection) -> TextRange {
  { start: self.start(), end: self.end() }
}

///|
pub fn TextSelection::is_collapsed(self : TextSelection) -> Bool {
  self.anchor == self.focus
}

///|
pub fn TextSelection::is_backward(self : TextSelection) -> Bool {
  self.focus < self.anchor
}

///|
pub fn TextSelection::len(self : TextSelection) -> Int32 {
  self.end() - self.start()
}

///|
/// Snapshot of an active IME composition (marked text) session covering both
/// macOS `NSTextInputClient` and Windows `TSF`/`IMM32` semantics.
#derive(Eq, Debug)
pub struct CompositionState {
  replace_start : Int32
  original_replaced_text : String
  original_selection : TextSelection
  marked_text : String
  sub_selection_start : Int32
  sub_selection_end : Int32
  priv display_marked_range : TextRange
  priv display_selected_range : TextRange
}

///|
/// Returns the cluster-aligned marked-text UTF-16 range in `display_text()`
/// coordinates.
pub fn CompositionState::marked_range(self : CompositionState) -> TextRange {
  self.display_marked_range
}

///|
/// Returns the cluster-aligned active IME sub-selection UTF-16 range in
/// `display_text()` coordinates.
pub fn CompositionState::selected_range(self : CompositionState) -> TextRange {
  self.display_selected_range
}

///|
/// Returns the cluster-aligned active IME caret UTF-16 offset in
/// `display_text()` coordinates.
pub fn CompositionState::caret_offset(self : CompositionState) -> Int32 {
  self.display_selected_range.end
}

///|
/// Outcome of `TextEditorState::apply_external_text(text, expected_version)`.
#derive(Eq, Hash, Debug)
pub(all) enum ExternalSyncResult {
  Applied
  NoChange
  IgnoredStale
  DeferredDuringComposition
}

///|
/// Policy controlling how an active IME composition is finalized when the
/// editor loses keyboard focus (`on_blur`).
#derive(Eq, Hash, Debug)
pub(all) enum BlurPolicy {
  CommitComposition
  CancelComposition
}

///|
/// Configuration for `TextEditorState`.
#derive(Eq, Debug)
pub struct EditorConfig {
  single_line : Bool
  max_undo_history : Int32
  secure : Bool
  read_only : Bool
}

///|
pub fn EditorConfig::default() -> EditorConfig {
  { single_line: false, max_undo_history: 256, secure: false, read_only: false }
}

///|
pub fn EditorConfig::new(
  single_line? : Bool = false,
  max_undo_history? : Int32 = 256,
  secure? : Bool = false,
  read_only? : Bool = false,
) -> EditorConfig {
  let limit = if max_undo_history < 0 { 0 } else { max_undo_history }
  { single_line, max_undo_history: limit, secure, read_only }
}

///|
/// Convenience constructor for a secure (password-masked) editor configuration.
/// Defaults to `single_line = true`.
pub fn EditorConfig::secure(
  single_line? : Bool = true,
  max_undo_history? : Int32 = 256,
) -> EditorConfig {
  EditorConfig::new(single_line~, max_undo_history~, secure=true)
}

///|
/// Convenience constructor for a read-only (selectable/copyable, non-editable)
/// editor configuration. Defaults to `single_line = false`.
pub fn EditorConfig::read_only(
  single_line? : Bool = false,
) -> EditorConfig {
  EditorConfig::new(single_line~, read_only=true)
}

///|
/// Returns `true` when rendered text is masked in secure (password) mode.
pub fn EditorConfig::is_secure(self : EditorConfig) -> Bool {
  self.secure
}

///|
/// Returns `true` when user editing and IME composition mutations are disabled
/// while selection, navigation, copying, and programmatic text updates remain enabled.
pub fn EditorConfig::is_read_only(self : EditorConfig) -> Bool {
  self.read_only
}

///|
/// Pure-data diagnostic snapshot of `TextEditorState`.
#derive(Eq, Debug)
pub struct EditorDiagnostics {
  utf16_len : Int32
  undo_depth : Int32
  redo_depth : Int32
  has_marked_text : Bool
  has_pending_external_sync : Bool
  edit_version : Int64
}
