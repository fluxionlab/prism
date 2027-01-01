///|
#derive(Eq)
priv enum EditCoalesceKind {
  InsertChar
  Backspace
  DeleteForward
  Atomic
}

///|
priv struct UndoEntry {
  before_text : String
  before_selection : TextSelection
  after_text : String
  after_selection : TextSelection
  kind : EditCoalesceKind
}

///|
let empty_undo_entry : UndoEntry = {
  before_text: "",
  before_selection: TextSelection::caret(0),
  after_text: "",
  after_selection: TextSelection::caret(0),
  kind: EditCoalesceKind::Atomic,
}

///|
fn scrub_undo_array_tail(arr : Array[UndoEntry]) -> Unit {
  if arr.is_empty() ||
    (arr.capacity() > 16 && arr.length() * 4 <= arr.capacity()) {
    arr.shrink_to_fit()
  } else {
    arr.release_unused(placeholder=empty_undo_entry)
  }
}

///|
priv struct UndoStack {
  max_history : Int32
  mut undo : Array[UndoEntry]
  mut undo_head : Int32
  redo : Array[UndoEntry]
  mut can_coalesce : Bool
}

///|
fn UndoStack::new(max_history : Int32) -> UndoStack {
  let limit = if max_history < 0 { 0 } else { max_history }
  { max_history: limit, undo: [], undo_head: 0, redo: [], can_coalesce: false }
}

///|
fn UndoStack::undo_len(self : UndoStack) -> Int32 {
  self.undo.length() - self.undo_head
}

///|
fn UndoStack::redo_len(self : UndoStack) -> Int32 {
  self.redo.length()
}

///|
fn UndoStack::can_undo(self : UndoStack) -> Bool {
  self.undo_len() > 0
}

///|
fn UndoStack::can_redo(self : UndoStack) -> Bool {
  !self.redo.is_empty()
}

///|
fn UndoStack::break_group(self : UndoStack) -> Unit {
  self.can_coalesce = false
}

///|
fn UndoStack::clear(self : UndoStack) -> Unit {
  self.undo = []
  self.undo_head = 0
  self.redo.clear()
  self.redo.shrink_to_fit()
  self.can_coalesce = false
}

///|
fn UndoStack::compact_if_needed(self : UndoStack) -> Unit {
  if self.undo_head > 0 &&
    (self.undo_head >= self.max_history || self.undo_head * 2 >= self.undo.length()) {
    let compacted : Array[UndoEntry] = []
    for i = self.undo_head; i < self.undo.length(); i = i + 1 {
      compacted.push(self.undo[i])
    }
    self.undo = compacted
    self.undo_head = 0
  }
}

///|
fn UndoStack::record(
  self : UndoStack,
  before_text : String,
  before_selection : TextSelection,
  after_text : String,
  after_selection : TextSelection,
  kind : EditCoalesceKind,
) -> Unit {
  self.redo.clear()
  self.redo.shrink_to_fit()
  if self.max_history <= 0 {
    self.can_coalesce = false
    return
  }
  if self.can_coalesce && kind != EditCoalesceKind::Atomic && self.undo_len() > 0 {
    let top_idx = self.undo.length() - 1
    let top = self.undo[top_idx]
    let adjacent = top.kind == kind &&
      top.after_selection.is_collapsed() &&
      before_selection.is_collapsed() &&
      top.after_selection.focus == before_selection.focus
    if adjacent {
      self.undo[top_idx] = {
        before_text: top.before_text,
        before_selection: top.before_selection,
        after_text,
        after_selection,
        kind,
      }
      self.can_coalesce = true
      return
    }
  }
  self.undo.push({
    before_text,
    before_selection,
    after_text,
    after_selection,
    kind,
  })
  if self.undo_len() > self.max_history {
    let old_head = self.undo_head
    self.undo[old_head] = empty_undo_entry
    self.undo_head = old_head + 1
    self.compact_if_needed()
  }
  self.can_coalesce = kind != EditCoalesceKind::Atomic
}

///|
fn UndoStack::pop_undo(self : UndoStack) -> UndoEntry? {
  if !self.can_undo() {
    return None
  }
  self.can_coalesce = false
  match self.undo.pop() {
    Some(entry) => {
      if self.undo.length() == self.undo_head {
        self.undo = []
        self.undo_head = 0
      } else {
        scrub_undo_array_tail(self.undo)
      }
      self.redo.push(entry)
      Some(entry)
    }
    None => None
  }
}

///|
fn UndoStack::pop_redo(self : UndoStack) -> UndoEntry? {
  self.can_coalesce = false
  match self.redo.pop() {
    Some(entry) => {
      scrub_undo_array_tail(self.redo)
      if self.max_history > 0 {
        self.undo.push(entry)
        if self.undo_len() > self.max_history {
          let old_head = self.undo_head
          self.undo[old_head] = empty_undo_entry
          self.undo_head = old_head + 1
          self.compact_if_needed()
        }
      }
      Some(entry)
    }
    None => None
  }
}
