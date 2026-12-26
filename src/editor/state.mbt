///|
priv struct PendingExternalSync {
  text : String
  expected_version : Int64
  record_undo : Bool
}

///|
/// Pure-data UTF-16 text editor kernel with cluster-safe navigation,
/// directional selection, bounded coalescing Undo/Redo, clipboard commands,
/// and dual-platform (macOS `NSTextInputClient` + Windows `TSF`/`IMM32`)
/// IME composition state machine with external reactive version locking.
pub struct TextEditorState {
  priv mut config : EditorConfig
  priv mut committed_text : String
  priv mut selection : TextSelection
  priv mut preferred_x : Double?
  priv mut preferred_column : Int32?
  priv undo : UndoStack
  priv mut composition : CompositionState?
  priv mut cached_display_text : String?
  priv mut edit_version : Int64
  priv mut pending_external_sync : PendingExternalSync?
}

///|
fn normalize_selection_for(text : String, sel : TextSelection) -> TextSelection {
  let a = clamp_utf16(text, sel.anchor)
  let f = clamp_utf16(text, sel.focus)
  if a == f {
    let p = snap_utf16_down(text, a)
    { anchor: p, focus: p, }
  } else if a < f {
    { anchor: snap_utf16_down(text, a), focus: snap_utf16_up(text, f), }
  } else {
    { anchor: snap_utf16_up(text, a), focus: snap_utf16_down(text, f), }
  }
}

///|
fn normalize_range_for(text : String, range : TextRange) -> TextRange {
  let a = clamp_utf16(text, range.start)
  let b = clamp_utf16(text, range.end)
  if a >= b {
    TextRange::empty(snap_utf16_down(text, a))
  } else {
    TextRange::new(snap_utf16_down(text, a), snap_utf16_up(text, b))
  }
}

///|
fn sanitize_for_config(config : EditorConfig, text : String) -> String {
  if config.single_line {
    sanitize_single_line(text)
  } else {
    text
  }
}

///|
fn make_composition_state(
  committed : String,
  replace_start : Int32,
  original_replaced_text : String,
  original_selection : TextSelection,
  marked_text : String,
  sub_sel_start : Int32,
  sub_sel_end : Int32,
) -> (CompositionState, String) {
  let (ss, se) = normalize_sub_selection(
    marked_text, sub_sel_start, sub_sel_end,
  )
  let replace_end = replace_start + original_replaced_text.length()
  let display = replace_utf16_range(
    committed, replace_start, replace_end, marked_text,
  )
  let display_marked_range = normalize_range_for(
    display,
    TextRange::new(replace_start, replace_start + marked_text.length()),
  )
  let display_selected_range = normalize_range_for(
    display,
    TextRange::new(replace_start + ss, replace_start + se),
  )
  let comp : CompositionState = {
    replace_start,
    original_replaced_text,
    original_selection,
    marked_text,
    sub_selection_start: ss,
    sub_selection_end: se,
    display_marked_range,
    display_selected_range,
  }
  (comp, display)
}

///|
fn sanitize_finite(v : Double) -> Double? {
  if v.is_nan() || v.is_inf() {
    None
  } else {
    Some(v)
  }
}

///|
/// Creates a new `TextEditorState` initialized with `initial_text` and caret
/// placed at the end of the text.
pub fn TextEditorState::new(
  initial_text~ : String = "",
  config~ : EditorConfig = EditorConfig::default(),
) -> TextEditorState {
  let text = sanitize_for_config(config, initial_text)
  let end = text.length()
  {
    config,
    committed_text: text,
    selection: TextSelection::caret(end),
    preferred_x: None,
    preferred_column: None,
    undo: UndoStack::new(config.max_undo_history),
    composition: None,
    cached_display_text: None,
    edit_version: 0L,
    pending_external_sync: None,
  }
}

///|
pub fn TextEditorState::config(self : TextEditorState) -> EditorConfig {
  self.config
}

///|
pub fn TextEditorState::is_single_line(self : TextEditorState) -> Bool {
  self.config.single_line
}

///|
/// Returns `true` when this editor is in secure (password-mask) mode.
pub fn TextEditorState::is_secure(self : TextEditorState) -> Bool {
  self.config.secure
}

///|
/// Returns `true` when this editor is in read-only mode (user editing and IME
/// composition disabled; selection, copy, navigation, and programmatic updates allowed).
pub fn TextEditorState::is_read_only(self : TextEditorState) -> Bool {
  self.config.read_only
}

///|
/// Toggles secure (password-mask) mode without changing `single_line` or
/// mutating buffer contents. Returns `true` if the mode actually changed,
/// clearing remembered vertical navigation column/x state.
pub fn TextEditorState::set_secure(
  self : TextEditorState,
  secure : Bool,
) -> Bool {
  if self.config.secure == secure {
    return false
  }
  self.config = { ..self.config, secure }
  self.clear_preferred_vertical()
  true
}

///|
/// Returns the last committed text (never containing uncommitted IME marked
/// text).
pub fn TextEditorState::committed_text(self : TextEditorState) -> String {
  self.committed_text
}

///|
/// Returns the current display text including any active IME marked text.
pub fn TextEditorState::display_text(self : TextEditorState) -> String {
  match self.cached_display_text {
    Some(text) => text
    None => self.committed_text
  }
}

///|
/// Returns the current UTF-16 length of `display_text()`.
pub fn TextEditorState::utf16_len(self : TextEditorState) -> Int32 {
  self.display_text().length()
}

///|
/// Returns the monotonically increasing edit version used for external
/// reactive sync version locking.
pub fn TextEditorState::edit_version(self : TextEditorState) -> Int64 {
  self.edit_version
}

///|
/// Returns the directional selection in `display_text()` coordinates.
/// While composing, `anchor` and `focus` reflect the IME sub-selection.
pub fn TextEditorState::selection(self : TextEditorState) -> TextSelection {
  match self.composition {
    Some(comp) => {
      let r = comp.selected_range()
      TextSelection::new(r.start, r.end)
    }
    None => self.selection
  }
}

///|
/// Returns the active caret UTF-16 offset in `display_text()` coordinates.
pub fn TextEditorState::caret_offset(self : TextEditorState) -> Int32 {
  match self.composition {
    Some(comp) => comp.caret_offset()
    None => self.selection.focus
  }
}

///|
/// Returns the selected UTF-16 range in `display_text()` coordinates
/// (`NSTextInputClient::selectedRange`).
pub fn TextEditorState::selected_range(self : TextEditorState) -> TextRange {
  match self.composition {
    Some(comp) => comp.selected_range()
    None => self.selection.range()
  }
}

///|
/// Returns the currently selected substring of `display_text()`.
pub fn TextEditorState::selected_text(self : TextEditorState) -> String {
  let r = self.selected_range()
  if r.is_empty() {
    ""
  } else {
    slice_utf16(self.display_text(), r.start, r.end)
  }
}

///|
/// Returns the visual `preferred_x` coordinate remembered across consecutive
/// layout-assisted vertical cursor movements, if any.
pub fn TextEditorState::preferred_x(self : TextEditorState) -> Double? {
  self.preferred_x
}

///|
/// Returns `true` while an IME composition (marked text) session is active
/// (`NSTextInputClient::hasMarkedText`).
pub fn TextEditorState::has_marked_text(self : TextEditorState) -> Bool {
  self.composition is Some(_)
}

///|
/// Returns the active IME composition state snapshot, if composing.
pub fn TextEditorState::composition(
  self : TextEditorState,
) -> CompositionState? {
  self.composition
}

///|
/// Returns the active IME marked string, or `""` when not composing.
pub fn TextEditorState::marked_text(self : TextEditorState) -> String {
  match self.composition {
    Some(comp) => comp.marked_text
    None => ""
  }
}

///|
/// Returns the UTF-16 range of the active marked text in `display_text()`
/// coordinates (`NSTextInputClient::markedRange`), or `None` when not composing.
pub fn TextEditorState::marked_range(self : TextEditorState) -> TextRange? {
  match self.composition {
    Some(comp) => Some(comp.marked_range())
    None => None
  }
}

///|
/// Extracts a cluster-aligned substring of `display_text()` along with its
/// actual snapped UTF-16 range (`NSTextInputClient::attributedSubstringForProposedRange`).
pub fn TextEditorState::attributed_substring(
  self : TextEditorState,
  start : Int32,
  end : Int32,
) -> (String, TextRange) {
  let text = self.display_text()
  let a = clamp_utf16(text, start)
  let b = clamp_utf16(text, end)
  if a >= b {
    let p = snap_utf16_down(text, a)
    return ("", TextRange::empty(p))
  }
  let s = snap_utf16_down(text, a)
  let e = snap_utf16_up(text, b)
  if s >= e {
    ("", TextRange::empty(s))
  } else {
    (text.unsafe_substring(start=s, end=e), TextRange::new(s, e))
  }
}

///|
pub fn TextEditorState::can_undo(self : TextEditorState) -> Bool {
  !self.config.read_only && self.undo.can_undo()
}

///|
pub fn TextEditorState::can_redo(self : TextEditorState) -> Bool {
  !self.config.read_only && self.undo.can_redo()
}

///|
pub fn TextEditorState::undo_depth(self : TextEditorState) -> Int32 {
  self.undo.undo_len()
}

///|
pub fn TextEditorState::redo_depth(self : TextEditorState) -> Int32 {
  self.undo.redo_len()
}

///|
/// Returns the `expected_version` of any deferred external sync waiting for
/// the current IME composition to end.
pub fn TextEditorState::pending_external_sync_version(
  self : TextEditorState,
) -> Int64? {
  match self.pending_external_sync {
    Some(p) => Some(p.expected_version)
    None => None
  }
}

///|
pub fn TextEditorState::diagnostics(
  self : TextEditorState,
) -> EditorDiagnostics {
  {
    utf16_len: self.utf16_len(),
    undo_depth: self.undo.undo_len(),
    redo_depth: self.undo.redo_len(),
    has_marked_text: self.composition is Some(_),
    has_pending_external_sync: self.pending_external_sync is Some(_),
    edit_version: self.edit_version,
  }
}

///|
/// Breaks the active Undo coalescing group so the next edit starts a fresh
/// undo step.
pub fn TextEditorState::break_undo_group(self : TextEditorState) -> Unit {
  self.undo.break_group()
}

///|
fn TextEditorState::clear_preferred_vertical(self : TextEditorState) -> Unit {
  self.preferred_x = None
  self.preferred_column = None
}

///|
fn TextEditorState::discard_stale_pending_sync(self : TextEditorState) -> Unit {
  match self.pending_external_sync {
    Some(p) =>
      if p.expected_version < self.edit_version {
        self.pending_external_sync = None
      }
    None => ()
  }
}

///|
fn TextEditorState::apply_external_payload(
  self : TextEditorState,
  sanitized : String,
  expected_version : Int64,
  record_undo : Bool,
) -> ExternalSyncResult {
  if sanitized == self.committed_text {
    return ExternalSyncResult::NoChange
  }
  let before_text = self.committed_text
  let before_selection = self.selection
  self.committed_text = sanitized
  let after_selection = normalize_selection_for(
    self.committed_text,
    self.selection,
  )
  self.selection = after_selection
  if record_undo {
    self.undo.record(
      before_text,
      before_selection,
      sanitized,
      after_selection,
      EditCoalesceKind::Atomic,
    )
  } else {
    self.undo.clear()
  }
  self.clear_preferred_vertical()
  let next_ver = if expected_version > self.edit_version {
    expected_version + 1L
  } else {
    self.edit_version + 1L
  }
  self.edit_version = next_ver
  ExternalSyncResult::Applied
}

///|
/// Reconciles any deferred external sync after exiting IME composition.
/// Returns `true` when an authoritative non-stale external sync took
/// precedence over the pre-exit buffer (`pending.expected_version >= edit_version`).
fn TextEditorState::reconcile_pending_sync_after_composition(
  self : TextEditorState,
) -> Bool {
  match self.pending_external_sync {
    None => false
    Some(pending) => {
      self.pending_external_sync = None
      if pending.expected_version < self.edit_version {
        // Composition committed and advanced edit_version; discard stale
        // pre-composition snapshot so newly committed text is never clobbered.
        return false
      }
      ignore(
        self.apply_external_payload(
          pending.text,
          pending.expected_version,
          pending.record_undo,
        ),
      )
      true
    }
  }
}

///|
/// Single authoritative check determining whether an optional
/// `replacement_range` refers to the active `marked_range()` after clamping
/// and UTF-16 cluster-boundary alignment on `display_text()`.
fn TextEditorState::is_replacement_matching_marked(
  self : TextEditorState,
  comp : CompositionState,
  replacement_range : TextRange?,
) -> Bool {
  match replacement_range {
    None => true
    Some(rr) => {
      let normalized = normalize_range_for(self.display_text(), rr)
      normalized == comp.marked_range()
    }
  }
}

///|
/// Finalizes any active IME composition before an edit or range-targeted
/// composite operation. Returns `true` if a deferred authoritative external
/// sync superseded the buffer during finalization, meaning any coordinates or
/// edits derived from the pre-finalization `display_text()` are now stale and
/// must not be applied to the newly landed authoritative buffer.
fn TextEditorState::finalize_composition_for_edit(
  self : TextEditorState,
) -> Bool {
  if self.composition is None {
    return false
  }
  self.commit_composition_internal(None).1
}

///|
fn TextEditorState::apply_committed_edit(
  self : TextEditorState,
  start : Int32,
  end : Int32,
  replacement : String,
  kind : EditCoalesceKind,
) -> Bool {
  let a = clamp_utf16(self.committed_text, start)
  let b = clamp_utf16(self.committed_text, end)
  let (s, e) = if a >= b {
    let p = snap_utf16_down(self.committed_text, a)
    (p, p)
  } else {
    (
      snap_utf16_down(self.committed_text, a),
      snap_utf16_up(self.committed_text, b),
    )
  }
  if replacement.is_empty() && s == e {
    return false
  }
  let before_text = self.committed_text
  let before_selection = self.selection
  let after_text = replace_utf16_range(before_text, s, e, replacement)
  let caret_raw = s + replacement.length()
  let caret = snap_utf16_down(after_text, caret_raw)
  let after_selection = TextSelection::caret(caret)
  self.committed_text = after_text
  self.selection = after_selection
  self.undo.record(
    before_text, before_selection, after_text, after_selection, kind,
  )
  self.edit_version = self.edit_version + 1L
  self.clear_preferred_vertical()
  self.discard_stale_pending_sync()
  true
}

///|
/// Replaces the entire buffer directly (e.g. initial load / programmatic reset),
/// cancelling any active IME composition, clearing Undo/Redo history, advancing
/// `edit_version`, and placing the caret at the end of the new text.
pub fn TextEditorState::set_text(self : TextEditorState, text : String) -> Unit {
  let sanitized = sanitize_for_config(self.config, text)
  self.composition = None
  self.cached_display_text = None
  self.pending_external_sync = None
  self.committed_text = sanitized
  self.selection = TextSelection::caret(sanitized.length())
  self.undo.clear()
  self.clear_preferred_vertical()
  self.edit_version = self.edit_version + 1L
}

///|
/// Applies an external reactive text update guarded by `expected_version`.
///
/// Reactive callers MUST pass the base `edit_version` observed when the
/// external write originated:
/// - If `expected_version < self.edit_version()`, returns `IgnoredStale` with
///   zero mutation.
/// - If an IME composition is active (`has_marked_text() == true`), never
///   overwrites the marked text or committed buffer; stores the latest
///   non-stale snapshot as pending and returns `DeferredDuringComposition`.
///   When composition later commits (advancing `edit_version`), the pending
///   snapshot from the older base version is automatically discarded so newly
///   committed IME text is never overwritten. When composition is cancelled
///   without advancing `edit_version`, a pending snapshot with
///   `expected_version >= edit_version` is safely applied.
/// - Otherwise applies the update (clearing Undo/Redo unless `record_undo=true`)
///   and advances `edit_version`.
pub fn TextEditorState::apply_external_text(
  self : TextEditorState,
  text : String,
  expected_version : Int64,
  record_undo~ : Bool = false,
) -> ExternalSyncResult {
  if expected_version < self.edit_version {
    return ExternalSyncResult::IgnoredStale
  }
  let sanitized = sanitize_for_config(self.config, text)
  if self.composition is Some(_) {
    let should_store = match self.pending_external_sync {
      None => true
      Some(prev) => expected_version >= prev.expected_version
    }
    if should_store {
      self.pending_external_sync = Some({
        text: sanitized,
        expected_version,
        record_undo,
      })
    }
    return ExternalSyncResult::DeferredDuringComposition
  }
  self.pending_external_sync = None
  self.apply_external_payload(sanitized, expected_version, record_undo)
}

///|
/// Sets a directional UTF-16 selection, snapping both endpoints to valid
/// cluster boundaries. Finalizes any active IME composition first.
pub fn TextEditorState::set_selection(
  self : TextEditorState,
  anchor : Int32,
  focus : Int32,
) -> Unit {
  if self.finalize_composition_for_edit() {
    return
  }
  let next = normalize_selection_for(
    self.committed_text,
    TextSelection::new(anchor, focus),
  )
  if next != self.selection {
    self.selection = next
    self.undo.break_group()
  }
  self.clear_preferred_vertical()
}

///|
/// Moves the collapsed caret to `offset` (snapped to a UTF-16 cluster boundary).
pub fn TextEditorState::set_caret(
  self : TextEditorState,
  offset : Int32,
) -> Unit {
  if self.finalize_composition_for_edit() {
    return
  }
  let p = snap_utf16_down(self.committed_text, offset)
  let next = TextSelection::caret(p)
  if next != self.selection {
    self.selection = next
    self.undo.break_group()
  }
  self.clear_preferred_vertical()
}

///|
/// Selects the entire buffer `[0, utf16_len]`.
pub fn TextEditorState::select_all(self : TextEditorState) -> Unit {
  if self.composition is Some(_) {
    ignore(self.unmark_text())
  }
  let next = TextSelection::new(0, self.committed_text.length())
  if next != self.selection {
    self.selection = next
    self.undo.break_group()
  }
  self.clear_preferred_vertical()
}

///|
/// Selects the word run enclosing `offset` (snapped to Extended Grapheme
/// Cluster boundaries), finalizing any active IME composition first.
/// Returns the selected UTF-16 `TextRange`.
pub fn TextEditorState::select_word_at(
  self : TextEditorState,
  offset : Int32,
) -> TextRange {
  if self.finalize_composition_for_edit() {
    return self.selected_range()
  }
  let range = if self.config.secure {
    line_range_at(self.committed_text, offset)
  } else {
    word_range_at(self.committed_text, offset)
  }
  let next = TextSelection::new(range.start, range.end)
  if next != self.selection {
    self.selection = next
    self.undo.break_group()
  }
  self.clear_preferred_vertical()
  range
}

///|
/// Selects the logical line containing `offset` (snapped to Extended Grapheme
/// Cluster boundaries), finalizing any active IME composition first.
/// Returns the selected UTF-16 `TextRange`.
pub fn TextEditorState::select_line_at(
  self : TextEditorState,
  offset : Int32,
  include_newline~ : Bool = false,
) -> TextRange {
  if self.finalize_composition_for_edit() {
    return self.selected_range()
  }
  let range = line_range_at(self.committed_text, offset, include_newline~)
  let next = TextSelection::new(range.start, range.end)
  if next != self.selection {
    self.selection = next
    self.undo.break_group()
  }
  self.clear_preferred_vertical()
  range
}

///|
/// Inserts `text` at the current selection (or explicit `replacement_range`),
/// or commits it as the final result if an IME composition is active
/// (`NSTextInputClient::insertText:replacementRange:`).
pub fn TextEditorState::insert_text(
  self : TextEditorState,
  text : String,
  replacement_range? : TextRange,
) -> Bool {
  if self.config.read_only {
    return false
  }
  let sanitized = sanitize_for_config(self.config, text)
  match self.composition {
    Some(comp) => {
      if self.is_replacement_matching_marked(comp, replacement_range) {
        return self.commit_composition(text=sanitized)
      }
      if self.finalize_composition_for_edit() {
        return false
      }
      match replacement_range {
        Some(rr) =>
          self.apply_committed_edit(
            rr.start,
            rr.end,
            sanitized,
            EditCoalesceKind::Atomic,
          )
        None =>
          self.apply_committed_edit(
            self.selection.start(),
            self.selection.end(),
            sanitized,
            EditCoalesceKind::Atomic,
          )
      }
    }
    None =>
      match replacement_range {
        Some(rr) =>
          self.apply_committed_edit(
            rr.start,
            rr.end,
            sanitized,
            EditCoalesceKind::Atomic,
          )
        None => {
          let kind = if self.selection.is_collapsed() &&
            is_single_coalesceable_cluster(sanitized) {
            EditCoalesceKind::InsertChar
          } else {
            EditCoalesceKind::Atomic
          }
          self.apply_committed_edit(
            self.selection.start(),
            self.selection.end(),
            sanitized,
            kind,
          )
        }
      }
  }
}

///|
/// Inserts a `\n` newline in multi-line mode; returns `false` in single-line mode.
pub fn TextEditorState::insert_newline(self : TextEditorState) -> Bool {
  if self.config.read_only || self.config.single_line {
    return false
  }
  if self.finalize_composition_for_edit() {
    return false
  }
  self.apply_committed_edit(
    self.selection.start(),
    self.selection.end(),
    "\n",
    EditCoalesceKind::Atomic,
  )
}

///|
/// Deletes the current selection, or the preceding UTF-16 cluster (Backspace).
/// Never splits a surrogate pair or `\r\n`.
pub fn TextEditorState::delete_backward(self : TextEditorState) -> Bool {
  if self.config.read_only {
    return false
  }
  if self.finalize_composition_for_edit() {
    return false
  }
  if !self.selection.is_collapsed() {
    return self.apply_committed_edit(
      self.selection.start(),
      self.selection.end(),
      "",
      EditCoalesceKind::Atomic,
    )
  }
  let pos = self.selection.focus
  if pos <= 0 {
    return false
  }
  let prev = prev_cluster_boundary(self.committed_text, pos)
  let kind = if is_whitespace_or_newline_at(self.committed_text, prev) {
    EditCoalesceKind::Atomic
  } else {
    EditCoalesceKind::Backspace
  }
  self.apply_committed_edit(prev, pos, "", kind)
}

///|
/// Deletes the current selection, or the following UTF-16 cluster (Delete).
/// Never splits a surrogate pair or `\r\n`.
pub fn TextEditorState::delete_forward(self : TextEditorState) -> Bool {
  if self.config.read_only {
    return false
  }
  if self.finalize_composition_for_edit() {
    return false
  }
  if !self.selection.is_collapsed() {
    return self.apply_committed_edit(
      self.selection.start(),
      self.selection.end(),
      "",
      EditCoalesceKind::Atomic,
    )
  }
  let pos = self.selection.focus
  let len = self.committed_text.length()
  if pos >= len {
    return false
  }
  let next = next_cluster_boundary(self.committed_text, pos)
  let kind = if is_whitespace_or_newline_at(self.committed_text, pos) {
    EditCoalesceKind::Atomic
  } else {
    EditCoalesceKind::DeleteForward
  }
  self.apply_committed_edit(pos, next, "", kind)
}

///|
/// Deletes the current selection, or backward to the previous word boundary.
pub fn TextEditorState::delete_word_backward(self : TextEditorState) -> Bool {
  if self.config.read_only {
    return false
  }
  if self.finalize_composition_for_edit() {
    return false
  }
  if !self.selection.is_collapsed() {
    return self.apply_committed_edit(
      self.selection.start(),
      self.selection.end(),
      "",
      EditCoalesceKind::Atomic,
    )
  }
  let pos = self.selection.focus
  if pos <= 0 {
    return false
  }
  let prev = if self.config.secure {
    secure_prev_word_boundary(self.committed_text, pos)
  } else {
    prev_word_boundary(self.committed_text, pos)
  }
  self.apply_committed_edit(prev, pos, "", EditCoalesceKind::Atomic)
}

///|
/// Deletes the current selection, or forward to the next word boundary.
pub fn TextEditorState::delete_word_forward(self : TextEditorState) -> Bool {
  if self.config.read_only {
    return false
  }
  if self.finalize_composition_for_edit() {
    return false
  }
  if !self.selection.is_collapsed() {
    return self.apply_committed_edit(
      self.selection.start(),
      self.selection.end(),
      "",
      EditCoalesceKind::Atomic,
    )
  }
  let pos = self.selection.focus
  let len = self.committed_text.length()
  if pos >= len {
    return false
  }
  let next = if self.config.secure {
    secure_next_word_boundary(self.committed_text, pos)
  } else {
    next_word_boundary(self.committed_text, pos)
  }
  self.apply_committed_edit(pos, next, "", EditCoalesceKind::Atomic)
}

///|
/// Deletes the current selection, or backward from the caret to the start of
/// the current logical line (macOS `Cmd+Backspace`), recording an atomic Undo
/// step. Returns `false` when collapsed at column 0 of the line.
pub fn TextEditorState::delete_to_line_start(self : TextEditorState) -> Bool {
  if self.config.read_only {
    return false
  }
  if self.finalize_composition_for_edit() {
    return false
  }
  if !self.selection.is_collapsed() {
    return self.apply_committed_edit(
      self.selection.start(),
      self.selection.end(),
      "",
      EditCoalesceKind::Atomic,
    )
  }
  let pos = self.selection.focus
  let start = line_start_offset(self.committed_text, pos)
  if pos <= start {
    return false
  }
  self.apply_committed_edit(start, pos, "", EditCoalesceKind::Atomic)
}

///|
/// Deletes the current selection, or forward from the caret to the end of
/// the current logical line (macOS `Ctrl+K`), recording an atomic Undo step.
/// Returns `false` when collapsed at the end of the logical line.
pub fn TextEditorState::delete_to_line_end(self : TextEditorState) -> Bool {
  if self.config.read_only {
    return false
  }
  if self.finalize_composition_for_edit() {
    return false
  }
  if !self.selection.is_collapsed() {
    return self.apply_committed_edit(
      self.selection.start(),
      self.selection.end(),
      "",
      EditCoalesceKind::Atomic,
    )
  }
  let pos = self.selection.focus
  let end = line_end_offset(self.committed_text, pos)
  if pos >= end {
    return false
  }
  self.apply_committed_edit(pos, end, "", EditCoalesceKind::Atomic)
}

///|
/// Undoes the most recent edit group, restoring exact text and selection.
pub fn TextEditorState::undo(self : TextEditorState) -> Bool {
  if self.config.read_only || !self.undo.can_undo() {
    return false
  }
  if self.composition is Some(_) {
    self.composition = None
    self.cached_display_text = None
  }
  match self.undo.pop_undo() {
    None => false
    Some(entry) => {
      self.committed_text = entry.before_text
      self.selection = normalize_selection_for(
        self.committed_text,
        entry.before_selection,
      )
      self.edit_version = self.edit_version + 1L
      self.clear_preferred_vertical()
      ignore(self.reconcile_pending_sync_after_composition())
      true
    }
  }
}

///|
/// Re-applies the most recently undone edit group, restoring exact text and
/// selection.
pub fn TextEditorState::redo(self : TextEditorState) -> Bool {
  if self.config.read_only || !self.undo.can_redo() {
    return false
  }
  if self.composition is Some(_) {
    self.composition = None
    self.cached_display_text = None
  }
  match self.undo.pop_redo() {
    None => false
    Some(entry) => {
      self.committed_text = entry.after_text
      self.selection = normalize_selection_for(
        self.committed_text,
        entry.after_selection,
      )
      self.edit_version = self.edit_version + 1L
      self.clear_preferred_vertical()
      ignore(self.reconcile_pending_sync_after_composition())
      true
    }
  }
}

///|
/// Copies the currently selected text without modifying state. Returns `None`
/// when the selection is empty or when `is_secure()` is `true`.
pub fn TextEditorState::copy(self : TextEditorState) -> String? {
  if self.config.secure {
    return None
  }
  let r = self.selected_range()
  if r.is_empty() {
    None
  } else {
    Some(slice_utf16(self.display_text(), r.start, r.end))
  }
}

///|
/// Cuts the currently selected text into an atomic Undo step. Returns `None`
/// when `is_secure()` is `true`, when the selection is empty without mutating
/// state, or when a deferred authoritative external sync supersedes the buffer
/// on composition exit.
pub fn TextEditorState::cut(self : TextEditorState) -> String? {
  if self.config.read_only || self.config.secure {
    return None
  }
  let active_range = self.selected_range()
  if active_range.is_empty() {
    return None
  }
  if self.composition is Some(_) {
    if self.finalize_composition_for_edit() {
      return None
    }
    self.selection = normalize_selection_for(
      self.committed_text,
      TextSelection::new(active_range.start, active_range.end),
    )
  }
  if self.selection.is_collapsed() {
    return None
  }
  let copied = slice_utf16(
    self.committed_text,
    self.selection.start(),
    self.selection.end(),
  )
  ignore(
    self.apply_committed_edit(
      self.selection.start(),
      self.selection.end(),
      "",
      EditCoalesceKind::Atomic,
    ),
  )
  Some(copied)
}

///|
/// Pastes `clipboard_text` into the current selection (or replaces active IME
/// marked text) as a single atomic Undo step.
pub fn TextEditorState::paste(
  self : TextEditorState,
  clipboard_text : String,
) -> Bool {
  if self.config.read_only {
    return false
  }
  let sanitized = sanitize_for_config(self.config, clipboard_text)
  if self.composition is Some(_) {
    return self.commit_composition(text=sanitized)
  }
  self.apply_committed_edit(
    self.selection.start(),
    self.selection.end(),
    sanitized,
    EditCoalesceKind::Atomic,
  )
}

///|
fn TextEditorState::apply_horizontal_move(
  self : TextEditorState,
  target : Int32,
  extend_selection : Bool,
) -> Bool {
  let snapped = snap_utf16_down(self.committed_text, target)
  let next = if extend_selection {
    TextSelection::new(self.selection.anchor, snapped)
  } else {
    TextSelection::caret(snapped)
  }
  self.clear_preferred_vertical()
  if next != self.selection {
    self.selection = next
    self.undo.break_group()
    true
  } else {
    false
  }
}

///|
/// Moves the caret one UTF-16 cluster left (or collapses a non-empty selection
/// to its start when `extend_selection=false`).
pub fn TextEditorState::move_left(
  self : TextEditorState,
  extend_selection~ : Bool = false,
) -> Bool {
  if self.composition is Some(_) {
    ignore(self.unmark_text())
  }
  if !extend_selection && !self.selection.is_collapsed() {
    return self.apply_horizontal_move(self.selection.start(), false)
  }
  let target = prev_cluster_boundary(self.committed_text, self.selection.focus)
  self.apply_horizontal_move(target, extend_selection)
}

///|
/// Moves the caret one UTF-16 cluster right (or collapses a non-empty selection
/// to its end when `extend_selection=false`).
pub fn TextEditorState::move_right(
  self : TextEditorState,
  extend_selection~ : Bool = false,
) -> Bool {
  if self.composition is Some(_) {
    ignore(self.unmark_text())
  }
  if !extend_selection && !self.selection.is_collapsed() {
    return self.apply_horizontal_move(self.selection.end(), false)
  }
  let target = next_cluster_boundary(self.committed_text, self.selection.focus)
  self.apply_horizontal_move(target, extend_selection)
}

///|
/// Moves the caret left to the previous word boundary.
pub fn TextEditorState::move_word_left(
  self : TextEditorState,
  extend_selection~ : Bool = false,
) -> Bool {
  if self.composition is Some(_) {
    ignore(self.unmark_text())
  }
  let target = if self.config.secure {
    secure_prev_word_boundary(self.committed_text, self.selection.focus)
  } else {
    prev_word_boundary(self.committed_text, self.selection.focus)
  }
  self.apply_horizontal_move(target, extend_selection)
}

///|
/// Moves the caret right to the next word boundary.
pub fn TextEditorState::move_word_right(
  self : TextEditorState,
  extend_selection~ : Bool = false,
) -> Bool {
  if self.composition is Some(_) {
    ignore(self.unmark_text())
  }
  let target = if self.config.secure {
    secure_next_word_boundary(self.committed_text, self.selection.focus)
  } else {
    next_word_boundary(self.committed_text, self.selection.focus)
  }
  self.apply_horizontal_move(target, extend_selection)
}

///|
/// Moves the caret to the start of the current logical line.
pub fn TextEditorState::move_line_start(
  self : TextEditorState,
  extend_selection~ : Bool = false,
) -> Bool {
  if self.composition is Some(_) {
    ignore(self.unmark_text())
  }
  let target = line_start_offset(self.committed_text, self.selection.focus)
  self.apply_horizontal_move(target, extend_selection)
}

///|
/// Moves the caret to the end of the current logical line.
pub fn TextEditorState::move_line_end(
  self : TextEditorState,
  extend_selection~ : Bool = false,
) -> Bool {
  if self.composition is Some(_) {
    ignore(self.unmark_text())
  }
  let target = line_end_offset(self.committed_text, self.selection.focus)
  self.apply_horizontal_move(target, extend_selection)
}

///|
/// Moves the caret to the start of the document (`0`).
pub fn TextEditorState::move_doc_start(
  self : TextEditorState,
  extend_selection~ : Bool = false,
) -> Bool {
  if self.composition is Some(_) {
    ignore(self.unmark_text())
  }
  self.apply_horizontal_move(0, extend_selection)
}

///|
/// Moves the caret to the end of the document (`utf16_len`).
pub fn TextEditorState::move_doc_end(
  self : TextEditorState,
  extend_selection~ : Bool = false,
) -> Bool {
  if self.composition is Some(_) {
    ignore(self.unmark_text())
  }
  self.apply_horizontal_move(self.committed_text.length(), extend_selection)
}

///|
/// Moves the caret up one logical line, maintaining preferred cluster column
/// across shorter intermediate lines (pure-data mode without layout query).
pub fn TextEditorState::move_up(
  self : TextEditorState,
  extend_selection~ : Bool = false,
) -> Bool {
  if self.composition is Some(_) {
    ignore(self.unmark_text())
  }
  let text = self.committed_text
  let start_off = if !extend_selection && !self.selection.is_collapsed() {
    self.selection.start()
  } else {
    self.selection.focus
  }
  let target_col = match self.preferred_column {
    Some(c) => c
    None => {
      let c = cluster_column_on_line(text, start_off)
      self.preferred_column = Some(c)
      c
    }
  }
  let cur_start = line_start_offset(text, start_off)
  let target = if cur_start <= 0 {
    0
  } else {
    let prev_end = prev_cluster_boundary(text, cur_start)
    let prev_start = line_start_offset(text, prev_end)
    offset_at_cluster_column(text, prev_start, prev_end, target_col)
  }
  let next = if extend_selection {
    TextSelection::new(self.selection.anchor, target)
  } else {
    TextSelection::caret(target)
  }
  self.preferred_x = None
  if next != self.selection {
    self.selection = next
    self.undo.break_group()
    true
  } else {
    false
  }
}

///|
/// Moves the caret down one logical line, maintaining preferred cluster column
/// across shorter intermediate lines (pure-data mode without layout query).
pub fn TextEditorState::move_down(
  self : TextEditorState,
  extend_selection~ : Bool = false,
) -> Bool {
  if self.composition is Some(_) {
    ignore(self.unmark_text())
  }
  let text = self.committed_text
  let len = text.length()
  let start_off = if !extend_selection && !self.selection.is_collapsed() {
    self.selection.end()
  } else {
    self.selection.focus
  }
  let target_col = match self.preferred_column {
    Some(c) => c
    None => {
      let c = cluster_column_on_line(text, start_off)
      self.preferred_column = Some(c)
      c
    }
  }
  let cur_end = line_end_offset(text, start_off)
  let target = if cur_end >= len {
    len
  } else {
    let next_start = next_cluster_boundary(text, cur_end)
    let next_end = line_end_offset(text, next_start)
    offset_at_cluster_column(text, next_start, next_end, target_col)
  }
  let next = if extend_selection {
    TextSelection::new(self.selection.anchor, target)
  } else {
    TextSelection::caret(target)
  }
  self.preferred_x = None
  if next != self.selection {
    self.selection = next
    self.undo.break_group()
    true
  } else {
    false
  }
}

///|
/// Moves the caret up one visual line using `@layout.TextLayoutQuery`
/// (`caret_rect` + `hit_test_point`), preserving exact visual `preferred_x`
/// across shorter and soft-wrapped lines. Falls back to logical `move_up` if
/// `shaped_id` is unavailable in `query`.
pub fn TextEditorState::move_up_with_layout(
  self : TextEditorState,
  shaped_id : @layout.ShapedTextId,
  query : &@layout.TextLayoutQuery,
  extend_selection~ : Bool = false,
) -> Bool {
  if self.finalize_composition_for_edit() {
    return false
  }
  let text = self.committed_text
  let start_off = if !extend_selection && !self.selection.is_collapsed() {
    self.selection.start()
  } else {
    self.selection.focus
  }
  let cur_rect = match query.caret_rect(shaped_id, start_off) {
    Some(r) => r
    None => return self.move_up(extend_selection~)
  }
  let target_x = match self.preferred_x {
    Some(px) => px
    None =>
      match sanitize_finite(cur_rect.x()) {
        Some(x) => {
          self.preferred_x = Some(x)
          x
        }
        None => {
          self.preferred_x = Some(0.0)
          0.0
        }
      }
  }
  let line_h = if cur_rect.height() > 0.0 { cur_rect.height() } else { 1.0 }
  let target = if cur_rect.y() <= 1.0e-6 {
    0
  } else {
    let probe_y = cur_rect.y() - line_h * 0.5
    match
      query.hit_test_point(shaped_id, @layout.Point::new(target_x, probe_y)) {
      None => 0
      Some(hit) => {
        let mut cand = snap_utf16_down(text, hit.utf16_offset())
        match query.caret_rect(shaped_id, cand) {
          Some(cand_rect) =>
            if cand_rect.y() >= cur_rect.y() - 1.0e-6 && cand > 0 {
              let prev_c = prev_cluster_boundary(text, cand)
              match query.caret_rect(shaped_id, prev_c) {
                Some(prev_rect) =>
                  if prev_rect.y() < cur_rect.y() - 1.0e-6 {
                    cand = prev_c
                  }
                None => ()
              }
            }
          None => ()
        }
        cand
      }
    }
  }
  let next = if extend_selection {
    TextSelection::new(self.selection.anchor, target)
  } else {
    TextSelection::caret(target)
  }
  self.preferred_column = None
  if next != self.selection {
    self.selection = next
    self.undo.break_group()
    true
  } else {
    false
  }
}

///|
/// Moves the caret down one visual line using `@layout.TextLayoutQuery`
/// (`caret_rect` + `hit_test_point`), preserving exact visual `preferred_x`
/// across shorter and soft-wrapped lines. Falls back to logical `move_down` if
/// `shaped_id` is unavailable in `query`.
pub fn TextEditorState::move_down_with_layout(
  self : TextEditorState,
  shaped_id : @layout.ShapedTextId,
  query : &@layout.TextLayoutQuery,
  extend_selection~ : Bool = false,
) -> Bool {
  if self.finalize_composition_for_edit() {
    return false
  }
  let text = self.committed_text
  let len = text.length()
  let start_off = if !extend_selection && !self.selection.is_collapsed() {
    self.selection.end()
  } else {
    self.selection.focus
  }
  let cur_rect = match query.caret_rect(shaped_id, start_off) {
    Some(r) => r
    None => return self.move_down(extend_selection~)
  }
  let target_x = match self.preferred_x {
    Some(px) => px
    None =>
      match sanitize_finite(cur_rect.x()) {
        Some(x) => {
          self.preferred_x = Some(x)
          x
        }
        None => {
          self.preferred_x = Some(0.0)
          0.0
        }
      }
  }
  let line_h = if cur_rect.height() > 0.0 { cur_rect.height() } else { 1.0 }
  let on_last_line = match query.caret_rect(shaped_id, len) {
    Some(end_rect) => cur_rect.y() >= end_rect.y() - 1.0e-6
    None => false
  }
  let target = if on_last_line {
    len
  } else {
    let probe_y = cur_rect.y() + line_h * 1.5
    match
      query.hit_test_point(shaped_id, @layout.Point::new(target_x, probe_y)) {
      None => len
      Some(hit) => {
        let mut cand = snap_utf16_down(text, hit.utf16_offset())
        match query.caret_rect(shaped_id, cand) {
          Some(cand_rect) =>
            if cand_rect.y() > cur_rect.y() + line_h * 1.5 && cand > 0 {
              let prev_c = prev_cluster_boundary(text, cand)
              match query.caret_rect(shaped_id, prev_c) {
                Some(prev_rect) =>
                  if prev_rect.y() > cur_rect.y() + 1.0e-6 &&
                    prev_rect.y() <= cur_rect.y() + line_h * 1.5 {
                    cand = prev_c
                  }
                None => ()
              }
            }
          None => ()
        }
        cand
      }
    }
  }
  let next = if extend_selection {
    TextSelection::new(self.selection.anchor, target)
  } else {
    TextSelection::caret(target)
  }
  self.preferred_column = None
  if next != self.selection {
    self.selection = next
    self.undo.break_group()
    true
  } else {
    false
  }
}

///|
fn normalize_sub_selection(
  marked : String,
  start : Int32,
  end : Int32,
) -> (Int32, Int32) {
  let a = clamp_utf16(marked, start)
  let b = clamp_utf16(marked, end)
  let (lo, hi) = if a <= b { (a, b) } else { (b, a) }
  if lo == hi {
    let p = snap_utf16_down(marked, lo)
    (p, p)
  } else {
    (snap_utf16_down(marked, lo), snap_utf16_up(marked, hi))
  }
}

///|
/// Starts or updates an active IME marked-text composition session following
/// macOS `NSTextInputClient::setMarkedText:selectedRange:replacementRange:`
/// semantics.
///
/// - `sub_sel_start` and `sub_sel_end` are UTF-16 offsets relative to `marked`,
///   clamped and snapped to cluster boundaries.
/// - `replacement_range`, if supplied, specifies the UTF-16 range in
///   `display_text()` to replace.
/// - Intermediate marked-text updates never mutate `committed_text()` or push
///   entries onto the Undo stack.
pub fn TextEditorState::set_marked_text(
  self : TextEditorState,
  marked : String,
  sub_sel_start : Int32,
  sub_sel_end : Int32,
  replacement_range? : TextRange,
) -> Unit {
  if self.config.read_only {
    return
  }
  let sanitized = sanitize_for_config(self.config, marked)
  self.undo.break_group()
  self.clear_preferred_vertical()
  if sanitized.is_empty() {
    match self.composition {
      Some(comp) => {
        if self.is_replacement_matching_marked(comp, replacement_range) {
          if comp.original_replaced_text.is_empty() {
            // Backspaced out of an empty-replacement composition -> cancel cleanly.
            ignore(self.cancel_composition())
          } else {
            // Replacing a previously selected range with empty text commits the deletion.
            ignore(self.commit_composition(text=""))
          }
          return
        }
        if self.finalize_composition_for_edit() {
          return
        }
      }
      None => ()
    }
    match replacement_range {
      Some(rr) =>
        if !rr.is_empty() {
          ignore(
            self.apply_committed_edit(
              rr.start,
              rr.end,
              "",
              EditCoalesceKind::Atomic,
            ),
          )
        }
      None => ()
    }
    return
  }

  match self.composition {
    Some(comp) => {
      if self.is_replacement_matching_marked(comp, replacement_range) {
        let (updated, display) = make_composition_state(
          self.committed_text,
          comp.replace_start,
          comp.original_replaced_text,
          comp.original_selection,
          sanitized,
          sub_sel_start,
          sub_sel_end,
        )
        self.composition = Some(updated)
        self.cached_display_text = Some(display)
        return
      }
      // Explicit replacement_range outside current marked range: confirm
      // existing composition first so display_text == committed_text; abort if
      // an authoritative external sync superseded the buffer.
      if self.finalize_composition_for_edit() {
        return
      }
    }
    None => ()
  }

  let target_range = match replacement_range {
    Some(rr) => normalize_range_for(self.committed_text, rr)
    None => {
      let sel = self.selection
      if sel.is_collapsed() {
        TextRange::empty(snap_utf16_down(self.committed_text, sel.focus))
      } else {
        normalize_range_for(self.committed_text, sel.range())
      }
    }
  }
  let s = target_range.start
  let e = target_range.end
  let original_replaced_text = if s < e {
    slice_utf16(self.committed_text, s, e)
  } else {
    ""
  }
  let (comp, display) = make_composition_state(
    self.committed_text,
    s,
    original_replaced_text,
    self.selection,
    sanitized,
    sub_sel_start,
    sub_sel_end,
  )
  self.composition = Some(comp)
  self.cached_display_text = Some(display)
}

///|
/// Starts or updates an active IME composition session following Windows
/// `WM_IME_COMPOSITION` (`GCS_COMPSTR` + `GCS_CURSORPOS`) semantics.
pub fn TextEditorState::update_composition(
  self : TextEditorState,
  marked : String,
  cursor_pos : Int32,
) -> Unit {
  if self.config.read_only {
    return
  }
  self.set_marked_text(marked, cursor_pos, cursor_pos)
}

///|
fn TextEditorState::commit_composition_internal(
  self : TextEditorState,
  text : String?,
) -> (Bool, Bool) {
  match self.composition {
    None =>
      match text {
        Some(t) => {
          let sanitized = sanitize_for_config(self.config, t)
          let changed = self.apply_committed_edit(
            self.selection.start(),
            self.selection.end(),
            sanitized,
            EditCoalesceKind::Atomic,
          )
          (changed, false)
        }
        None => (false, false)
      }
    Some(comp) => {
      let final_text = match text {
        Some(t) => sanitize_for_config(self.config, t)
        None => comp.marked_text
      }
      let before_text = self.committed_text
      let before_selection = comp.original_selection
      let replace_end = comp.replace_start +
        comp.original_replaced_text.length()
      let after_text = replace_utf16_range(
        before_text,
        comp.replace_start,
        replace_end,
        final_text,
      )
      let caret = snap_utf16_down(
        after_text,
        comp.replace_start + final_text.length(),
      )
      let after_selection = TextSelection::caret(caret)
      self.composition = None
      self.cached_display_text = None
      self.committed_text = after_text
      self.selection = after_selection
      if after_text != before_text || !comp.original_replaced_text.is_empty() {
        self.undo.record(
          before_text,
          before_selection,
          after_text,
          after_selection,
          EditCoalesceKind::Atomic,
        )
      } else {
        self.undo.break_group()
      }
      self.edit_version = self.edit_version + 1L
      self.clear_preferred_vertical()
      let superseded = self.reconcile_pending_sync_after_composition()
      (true, superseded)
    }
  }
}

///|
/// Commits the active IME composition (Windows `GCS_RESULTSTR` or explicit
/// commit). If `text` is `None`, commits the current `marked_text`.
///
/// Advances `edit_version`, writes a single atomic Undo entry, clears the
/// composition, and discards any stale external sync deferred during the
/// composition.
pub fn TextEditorState::commit_composition(
  self : TextEditorState,
  text? : String,
) -> Bool {
  if self.config.read_only {
    return false
  }
  self.commit_composition_internal(text).0
}

///|
/// Confirms the active marked text as committed text, following Apple
/// `NSTextInputClient::unmarkText` semantics. Returns `false` if not composing.
pub fn TextEditorState::unmark_text(self : TextEditorState) -> Bool {
  if self.config.read_only || self.composition is None {
    return false
  }
  self.commit_composition_internal(None).0
}

///|
/// Cancels the active IME composition, losslessly restoring
/// `original_replaced_text` and `original_selection` without polluting the Undo
/// stack. If a non-stale external sync was deferred during composition, it is
/// safely applied now.
pub fn TextEditorState::cancel_composition(self : TextEditorState) -> Bool {
  if self.config.read_only {
    return false
  }
  match self.composition {
    None => false
    Some(comp) => {
      self.composition = None
      self.cached_display_text = None
      self.selection = normalize_selection_for(
        self.committed_text,
        comp.original_selection,
      )
      self.clear_preferred_vertical()
      self.undo.break_group()
      ignore(self.reconcile_pending_sync_after_composition())
      true
    }
  }
}

///|
/// Handles keyboard focus loss (`blur`): breaks Undo coalescing, clears
/// vertical movement state, and finalizes any active IME composition according
/// to `policy` (defaults to `CommitComposition`).
pub fn TextEditorState::on_blur(
  self : TextEditorState,
  policy~ : BlurPolicy = BlurPolicy::CommitComposition,
) -> Bool {
  self.undo.break_group()
  self.clear_preferred_vertical()
  if self.composition is None {
    return false
  }
  match policy {
    CommitComposition => self.unmark_text()
    CancelComposition => self.cancel_composition()
  }
}
