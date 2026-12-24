///|
/// Required natural byte alignment for all prism binary wire packets and
/// embedded `@locus` display frames.
pub const WIRE_ALIGNMENT : Int32 = 8

///|
/// Current prism desktop wire protocol version.
pub const PROTOCOL_VERSION : Int32 = 1

///|
/// Little-endian magic for uplink `HostEvent` packets (`"PRME"`).
pub const HOST_EVENT_MAGIC : UInt32 = 0x454D5250U

///|
/// Fixed byte length of a base `HostEvent` packet (`56 % 8 == 0`).
pub const HOST_EVENT_BYTES : Int32 = 56

///|
/// Fixed byte length of a `PointerWheel` `HostEvent` packet (`64 % 8 == 0`).
pub const HOST_EVENT_WHEEL_BYTES : Int32 = 64

///|
/// Maximum UTF-16 code-unit payload length accepted in variable-length `HostEvent` packets.
pub const HOST_EVENT_MAX_UTF16_LEN : Int32 = 1048576

///|
/// Little-endian magic for downlink `FrameCommit` packets (`"PRMF"`).
pub const FRAME_COMMIT_MAGIC : UInt32 = 0x464D5250U

///|
/// Fixed header byte length of an encoded `FrameCommit` packet (`40 % 8 == 0`).
pub const FRAME_COMMIT_HEADER_BYTES : Int32 = 40

///|
/// Little-endian magic for synchronous text measurement query parameters (`"PRMQ"`).
pub const TEXT_MEASURE_QUERY_MAGIC : UInt32 = 0x514D5250U

///|
/// Fixed byte length of `TextMeasureQueryWire` (`72 % 8 == 0`).
pub const TEXT_MEASURE_QUERY_BYTES : Int32 = 72

///|
/// Little-endian magic for synchronous text measurement result (`"PRMR"`).
pub const TEXT_MEASURE_RESULT_MAGIC : UInt32 = 0x524D5250U

///|
/// Fixed byte length of `TextMeasureResultWire` (`48 % 8 == 0`).
pub const TEXT_MEASURE_RESULT_BYTES : Int32 = 48

///|
/// Minimum valid shared `ShapedTextId` (positive 31-bit integer range).
pub const SHAPED_TEXT_ID_MIN : Int32 = 1

///|
/// Maximum valid shared `ShapedTextId` (positive 31-bit integer range).
pub const SHAPED_TEXT_ID_MAX : Int32 = 2147483647

///|
/// FrameCommit flag bit: neither damage nor draw ops exist; host skips backing redraw.
pub const FRAME_FLAG_IS_NOOP : Int32 = 1

///|
/// FrameCommit flag bit: non-empty damage rects exist; host must clear damage union.
pub const FRAME_FLAG_HAS_DAMAGE : Int32 = 2

///|
/// FrameCommit flag bit: non-empty draw ops exist; host must replay ops after clearing.
pub const FRAME_FLAG_HAS_OPS : Int32 = 4

///|
/// Valid bitmask for `FrameCommit` flags.
pub const FRAME_FLAGS_VALID_MASK : Int32 = 7

///|
/// Key modifier bitmask flags for pointer events.
pub const MODIFIER_SHIFT : Int32 = 1

///|
/// Key modifier bitmask flag: Control.
pub const MODIFIER_CTRL : Int32 = 2

///|
/// Key modifier bitmask flag: Alt / Option.
pub const MODIFIER_ALT : Int32 = 4

///|
/// Key modifier bitmask flag: Meta / Command / Win.
pub const MODIFIER_META : Int32 = 8

///|
/// Valid bitmask for pointer event modifiers.
pub const MODIFIERS_VALID_MASK : Int32 = 15

///|
/// Event tag constants for `HostEvent`.
pub const EVENT_TAG_POINTER_MOVE : Int32 = 1

///|
/// Event tag: pointer button pressed.
pub const EVENT_TAG_POINTER_DOWN : Int32 = 2

///|
/// Event tag: pointer button released.
pub const EVENT_TAG_POINTER_UP : Int32 = 3

///|
/// Event tag: pointer left host window viewport.
pub const EVENT_TAG_POINTER_LEAVE_VIEWPORT : Int32 = 4

///|
/// Event tag: window logical size or DPI scale factor changed.
pub const EVENT_TAG_RESIZE : Int32 = 5

///|
/// Event tag: window closing (teardown with no next frame).
pub const EVENT_TAG_CLOSE : Int32 = 6

///|
/// Event tag: trigger business root hook to delete all remaining visible nodes.
pub const EVENT_TAG_TRIGGER_CLEAR_LAST_NODE : Int32 = 7

///|
/// Event tag: trigger business root hook for a pure visual-only color update.
pub const EVENT_TAG_TRIGGER_VISUAL_ONLY_UPDATE : Int32 = 8

///|
/// Event tag: request an idle frame tick with no state mutation.
pub const EVENT_TAG_IDLE_TICK : Int32 = 9

///|
/// Event tag: host GPU backing surface lost (requires full viewport resync).
pub const EVENT_TAG_SURFACE_LOST : Int32 = 10

///|
/// Event tag: deterministic lifecycle probe step (`1..5`) for `APP_KIND_LIFECYCLE_PROBE`.
pub const EVENT_TAG_PROBE_STEP : Int32 = 11

///|
/// Event tag: precise pixel wheel scroll (`delta_x`, `delta_y`), fixed 64 bytes.
pub const EVENT_TAG_POINTER_WHEEL : Int32 = 12

///|
/// Event tag: pointer capture cancelled (e.g. window focus loss / `WM_CAPTURECHANGED`).
pub const EVENT_TAG_POINTER_CANCEL : Int32 = 13

///|
/// Event tag: periodic caret blink heartbeat (zero layout/remeasure micro-damage).
pub const EVENT_TAG_CARET_BLINK_TICK : Int32 = 14

///|
/// Event tag: keyboard key event (variable-length UTF-16 LE text payload).
pub const EVENT_TAG_KEY_EVENT : Int32 = 15

///|
/// Event tag: macOS/unified IME `setMarkedText` (variable-length UTF-16 LE payload).
pub const EVENT_TAG_IME_SET_MARKED_TEXT : Int32 = 16

///|
/// Event tag: Windows/IMM32 IME composition update (variable-length UTF-16 LE payload).
pub const EVENT_TAG_IME_UPDATE_COMPOSITION : Int32 = 17

///|
/// Event tag: IME `unmarkText` (commits active composition in place).
pub const EVENT_TAG_IME_UNMARK_TEXT : Int32 = 18

///|
/// Event tag: IME cancel composition (reverts marked text and restores original selection).
pub const EVENT_TAG_IME_CANCEL_COMPOSITION : Int32 = 19

///|
/// Event tag: IME `insertText` / commit result string (variable-length UTF-16 LE payload).
pub const EVENT_TAG_IME_INSERT_TEXT : Int32 = 20

///|
/// Event tag: deterministic workspace test/command action (`APP_KIND_WORKSPACE`).
pub const EVENT_TAG_WORKSPACE_ACTION : Int32 = 21

///|
/// Event tag: clipboard paste payload (variable-length UTF-16 LE payload).
pub const EVENT_TAG_CLIPBOARD_PASTE : Int32 = 22

///|
/// Event tag: assistive technology action request (`node_id`, `action`, optional UTF-16 `SetValue` text).
pub const EVENT_TAG_A11Y_ACTION : Int32 = 23

///|
/// Event tag: native menu command invocation (`command_id`, `source`; fixed 56B).
pub const EVENT_TAG_MENU_COMMAND : Int32 = 24

///|
/// Event tag: OS drag entered host window (variable-length UTF-16 text + paths, 8B aligned).
pub const EVENT_TAG_DRAG_ENTER : Int32 = 25

///|
/// Event tag: OS drag moved over host window (variable-length UTF-16 text + paths, 8B aligned).
pub const EVENT_TAG_DRAG_OVER : Int32 = 26

///|
/// Event tag: OS drag exited host window (fixed 56B).
pub const EVENT_TAG_DRAG_LEAVE : Int32 = 27

///|
/// Event tag: OS drag dropped on host window (variable-length UTF-16 text + paths, 8B aligned).
pub const EVENT_TAG_DRAG_DROP : Int32 = 28

///|
/// Event tag: external native child surface gained or lost OS keyboard focus (`slot_id`, `focused`; fixed 56B).
pub const EVENT_TAG_EXTERNAL_FOCUS_CHANGED : Int32 = 29

///|
/// Event tag: host requested asynchronous window close (`on_close_requested` interceptable; fixed 56B).
pub const EVENT_TAG_CLOSE_REQUESTED : Int32 = 30

///|
/// Event tag: host requested dismissal of an active native child popup on outside click (`popup_id >= 1`; fixed 56B).
pub const EVENT_TAG_CHILD_POPUP_DISMISS_REQUESTED : Int32 = 31

///|
/// Event tag: host OS system effective appearance changed (`arg0`: `0` = light, `1` = dark; fixed 56B).
pub const EVENT_TAG_SYSTEM_APPEARANCE_CHANGED : Int32 = 32

///|
/// Menu command invocation source: activated via OS menu item.
pub const MENU_COMMAND_SOURCE_MENU : Int32 = 1

///|
/// Menu command invocation source: activated via keyboard accelerator / shortcut.
pub const MENU_COMMAND_SOURCE_ACCELERATOR : Int32 = 2

///|
/// Menu command invocation source: programmatic dispatch.
pub const MENU_COMMAND_SOURCE_PROGRAMMATIC : Int32 = 3

///|
/// Minimum valid menu command source tag.
pub const MENU_COMMAND_SOURCE_MIN : Int32 = 1

///|
/// Maximum valid menu command source tag.
pub const MENU_COMMAND_SOURCE_MAX : Int32 = 3

///|
/// Drag-and-drop effect bit: no drop accepted.
pub const DROP_EFFECT_NONE : Int32 = 0

///|
/// Drag-and-drop effect bit: copy data.
pub const DROP_EFFECT_COPY : Int32 = 1

///|
/// Drag-and-drop effect bit: move data.
pub const DROP_EFFECT_MOVE : Int32 = 2

///|
/// Drag-and-drop effect bit: create link.
pub const DROP_EFFECT_LINK : Int32 = 4

///|
/// Valid bitmask for drag-and-drop effects (`Copy | Move | Link`).
pub const DROP_EFFECT_VALID_MASK : Int32 = 7

///|
/// Drag payload data kind bitmask: no data.
pub const DRAG_DATA_NONE : Int32 = 0

///|
/// Drag payload data kind bitmask: carries UTF-16 text payload.
pub const DRAG_DATA_TEXT : Int32 = 1

///|
/// Drag payload data kind bitmask: carries local file path list payload.
pub const DRAG_DATA_FILES : Int32 = 2

///|
/// Valid bitmask for drag payload `data_kind` (`Text | Files`).
pub const DRAG_DATA_VALID_MASK : Int32 = 3

///|
/// Minimum encoded byte length of a variable-length drag `HostEvent` (`56B header + 8B counts = 64B`).
pub const HOST_EVENT_DRAG_MIN_BYTES : Int32 = 64

///|
/// Maximum number of local file paths accepted in a single drag `HostEvent`.
pub const HOST_EVENT_MAX_DRAG_PATHS : Int32 = 4096

///|
/// Little-endian magic for downlink `MenuUpdate` packets (`"PRMM"`).
pub const MENU_UPDATE_MAGIC : UInt32 = 0x4D4D5250U

///|
/// Fixed top-level header byte length of a `MenuUpdate` packet (`8 × i32 = 32B`, `32 % 8 == 0`).
pub const MENU_UPDATE_HEADER_BYTES : Int32 = 32

///|
/// Fixed per-node record header byte length inside `MenuUpdate` (`12 × i32 = 48B`, `48 % 8 == 0`).
pub const MENU_NODE_HEADER_BYTES : Int32 = 48

///|
/// Maximum UTF-16 code-unit length for `title` or `shortcut_text` inside `MenuNodeRecordWire`.
pub const MENU_MAX_UTF16_LEN : Int32 = 1048576

///|
/// `MenuUpdate` header flag bit: host clears cached mirror menu tree before applying upserts.
pub const MENU_UPDATE_FLAG_FULL_RESET : Int32 = 1

///|
/// `MenuUpdate` header flag bit: modal focus trap is currently active on the window.
pub const MENU_UPDATE_FLAG_MODAL_ACTIVE : Int32 = 2

///|
/// Valid bitmask for `MenuUpdate` header flags.
pub const MENU_UPDATE_FLAGS_VALID_MASK : Int32 = 3

///|
/// Menu item kind tag: standard command action item (`1`).
pub const MENU_ITEM_KIND_ACTION : Int32 = 1

///|
/// Menu item kind tag: checkable toggle item (`2`).
pub const MENU_ITEM_KIND_CHECKBOX : Int32 = 2

///|
/// Menu item kind tag: nested submenu container (`3`).
pub const MENU_ITEM_KIND_SUBMENU : Int32 = 3

///|
/// Menu item kind tag: visual menu separator (`4`).
pub const MENU_ITEM_KIND_SEPARATOR : Int32 = 4

///|
/// Minimum valid menu item kind wire tag.
pub const MENU_ITEM_KIND_MIN : Int32 = 1

///|
/// Maximum valid menu item kind wire tag.
pub const MENU_ITEM_KIND_MAX : Int32 = 4

///|
/// Menu node state flag bit: intrinsic `enabled` flag.
pub const MENU_STATE_ENABLED : Int32 = 1

///|
/// Menu node state flag bit: checkbox `checked` state.
pub const MENU_STATE_CHECKED : Int32 = 2

///|
/// Menu node state flag bit: item is disabled while a modal trap is active.
pub const MENU_STATE_DISABLE_IN_MODAL : Int32 = 4

///|
/// Menu node state flag bit: computed effective enabled state (intrinsic, modal & ancestor).
pub const MENU_STATE_EFFECTIVE_ENABLED : Int32 = 8

///|
/// Valid bitmask for menu node `state_flags` (`0..15`).
pub const MENU_STATE_VALID_MASK : Int32 = 15

///|
/// Sentinel value (`-1`) for `MenuNodeRecordWire::shortcut_key_code_tag` indicating
/// no accelerator is bound (distinct from `KEY_CODE_CHAR == 0`).
pub const MENU_SHORTCUT_KEY_NONE : Int32 = -1

///|
/// Computes the 8-byte aligned byte offset where the `upserts` section begins
/// inside a `MenuUpdate` wire packet given `root_count` and `remove_count`.
pub fn menu_update_upserts_offset(
  root_count : Int32,
  remove_count : Int32,
) -> Int32 {
  let rc = if root_count < 0 { 0 } else { root_count }
  let rm = if remove_count < 0 { 0 } else { remove_count }
  let total_ids = rc + rm
  let pad = if (total_ids & 1) == 1 { 4 } else { 0 }
  MENU_UPDATE_HEADER_BYTES + total_ids * 4 + pad
}

///|
/// Computes the 8-byte aligned encoded byte length of a single `MenuNodeRecordWire`.
pub fn menu_node_record_aligned_bytes(
  child_count : Int32,
  title_utf16_len : Int32,
  shortcut_text_utf16_len : Int32,
) -> Int32 {
  let cc = if child_count < 0 { 0 } else { child_count }
  let tl = if title_utf16_len < 0 { 0 } else { title_utf16_len }
  let sl = if shortcut_text_utf16_len < 0 { 0 } else { shortcut_text_utf16_len }
  let raw = MENU_NODE_HEADER_BYTES + cc * 4 + tl * 2 + sl * 2
  ((raw + 7) / WIRE_ALIGNMENT) * WIRE_ALIGNMENT
}

///|
/// Computes the 8-byte aligned encoded byte length for a variable-length drag `HostEvent`
/// (`DragEnter` / `DragOver` / `DragDrop`).
pub fn host_event_drag_aligned_bytes(
  text_utf16_len : Int32,
  path_utf16_lens : Array[Int32],
) -> Int32 {
  let tl = if text_utf16_len < 0 { 0 } else { text_utf16_len }
  let mut bytes = HOST_EVENT_DRAG_MIN_BYTES + ((tl + 1) / 2) * 4
  for pl in path_utf16_lens {
    let clamped = if pl < 0 { 0 } else { pl }
    bytes = bytes + 4 + ((clamped + 1) / 2) * 4
  }
  ((bytes + 7) / WIRE_ALIGNMENT) * WIRE_ALIGNMENT
}

///|
/// Assistive action tag: press / invoke (`1`).
pub const A11Y_ACTION_PRESS : Int32 = 1

///|
/// Assistive action tag: focus (`2`).
pub const A11Y_ACTION_FOCUS : Int32 = 2

///|
/// Assistive action tag: set editable text value (`3`, carries UTF-16 payload).
pub const A11Y_ACTION_SET_VALUE : Int32 = 3

///|
/// Assistive action tag: toggle expand / collapse (`4`).
pub const A11Y_ACTION_EXPAND_COLLAPSE : Int32 = 4

///|
/// Assistive action tag: scroll item into viewport (`5`).
pub const A11Y_ACTION_SCROLL_INTO_VIEW : Int32 = 5

///|
/// Minimum valid assistive action wire tag.
pub const A11Y_ACTION_MIN : Int32 = 1

///|
/// Maximum valid assistive action wire tag.
pub const A11Y_ACTION_MAX : Int32 = 5

///|
/// Little-endian magic for downlink `A11yUpdate` packets (`"PRMA"`).
pub const A11Y_UPDATE_MAGIC : UInt32 = 0x414D5250U

///|
/// Fixed top-level header byte length of an `A11yUpdate` packet (`10 × i32 = 40B`, `40 % 8 == 0`).
pub const A11Y_UPDATE_HEADER_BYTES : Int32 = 40

///|
/// Fixed per-node record header byte length inside `A11yUpdate` (`16 × i32 + 4 × f64 = 96B`, `96 % 8 == 0`).
pub const A11Y_NODE_HEADER_BYTES : Int32 = 96

///|
/// Maximum UTF-16 code-unit length for `name`, `value`, or `identifier` inside `A11yNodeRecordWire`.
pub const A11Y_MAX_UTF16_LEN : Int32 = 1048576

///|
/// `A11yUpdate` header flag bit: host clears cached mirror tree before applying upserts.
pub const A11Y_UPDATE_FLAG_FULL_RESET : Int32 = 1

///|
/// `A11yUpdate` header flag bit: effective focused accessibility node changed.
pub const A11Y_UPDATE_FLAG_FOCUS_CHANGED : Int32 = 2

///|
/// `A11yUpdate` header flag bit: active modal dialog root changed.
pub const A11Y_UPDATE_FLAG_MODAL_CHANGED : Int32 = 4

///|
/// Valid bitmask for `A11yUpdate` header flags.
pub const A11Y_UPDATE_FLAGS_VALID_MASK : Int32 = 7

///|
/// Wire role tags (`1..13`) matching `fluxionlab/prism/a11y::A11yRole`.
pub const A11Y_ROLE_WINDOW : Int32 = 1

///|
/// Wire role tag: Group (`2`).
pub const A11Y_ROLE_GROUP : Int32 = 2

///|
/// Wire role tag: SplitGroup (`3`).
pub const A11Y_ROLE_SPLIT_GROUP : Int32 = 3

///|
/// Wire role tag: Button (`4`).
pub const A11Y_ROLE_BUTTON : Int32 = 4

///|
/// Wire role tag: TextField (`5`).
pub const A11Y_ROLE_TEXT_FIELD : Int32 = 5

///|
/// Wire role tag: List (`6`).
pub const A11Y_ROLE_LIST : Int32 = 6

///|
/// Wire role tag: Table (`7`).
pub const A11Y_ROLE_TABLE : Int32 = 7

///|
/// Wire role tag: Row (`8`).
pub const A11Y_ROLE_ROW : Int32 = 8

///|
/// Wire role tag: Cell (`9`).
pub const A11Y_ROLE_CELL : Int32 = 9

///|
/// Wire role tag: TreeItem (`10`).
pub const A11Y_ROLE_TREE_ITEM : Int32 = 10

///|
/// Wire role tag: Menu (`11`).
pub const A11Y_ROLE_MENU : Int32 = 11

///|
/// Wire role tag: MenuItem (`12`).
pub const A11Y_ROLE_MENU_ITEM : Int32 = 12

///|
/// Wire role tag: Dialog (`13`).
pub const A11Y_ROLE_DIALOG : Int32 = 13

///|
/// Minimum valid accessibility role wire tag.
pub const A11Y_ROLE_MIN : Int32 = 1

///|
/// Maximum valid accessibility role wire tag.
pub const A11Y_ROLE_MAX : Int32 = 13

///|
/// Accessibility state flag bits (`0..255`).
pub const A11Y_STATE_FOCUSED : Int32 = 1

///|
/// State bit: checked / selected.
pub const A11Y_STATE_CHECKED : Int32 = 2

///|
/// State bit: expanded.
pub const A11Y_STATE_EXPANDED : Int32 = 4

///|
/// State bit: disabled.
pub const A11Y_STATE_DISABLED : Int32 = 8

///|
/// State bit: expandable.
pub const A11Y_STATE_EXPANDABLE : Int32 = 16

///|
/// State bit: modal.
pub const A11Y_STATE_MODAL : Int32 = 32

///|
/// State bit: hidden.
pub const A11Y_STATE_HIDDEN : Int32 = 64

///|
/// State bit: secure (password-masked text field).
pub const A11Y_STATE_SECURE : Int32 = 128

///|
/// Valid bitmask for accessibility node `state_flags`.
pub const A11Y_STATE_VALID_MASK : Int32 = 255

///|
/// Accessibility capability mask bits (`0..31`).
pub const A11Y_ACTION_MASK_PRESS : Int32 = 1

///|
/// Capability bit: Focus.
pub const A11Y_ACTION_MASK_FOCUS : Int32 = 2

///|
/// Capability bit: SetValue.
pub const A11Y_ACTION_MASK_SET_VALUE : Int32 = 4

///|
/// Capability bit: ExpandCollapse.
pub const A11Y_ACTION_MASK_EXPAND_COLLAPSE : Int32 = 8

///|
/// Capability bit: ScrollIntoView.
pub const A11Y_ACTION_MASK_SCROLL_INTO_VIEW : Int32 = 16

///|
/// Valid bitmask for accessibility node `action_mask`.
pub const A11Y_ACTION_MASK_VALID : Int32 = 31

///|
/// Computes the 8-byte aligned byte offset where the `upserts` section begins
/// inside an `A11yUpdate` wire packet given `remove_count`.
pub fn a11y_update_upserts_offset(remove_count : Int32) -> Int32 {
  let rc = if remove_count < 0 { 0 } else { remove_count }
  let pad = if (rc & 1) == 1 { 4 } else { 0 }
  A11Y_UPDATE_HEADER_BYTES + rc * 4 + pad
}

///|
/// Computes the 8-byte aligned encoded byte length of a single `A11yNodeRecordWire`.
pub fn a11y_node_record_aligned_bytes(
  child_count : Int32,
  name_utf16_len : Int32,
  value_utf16_len : Int32,
  identifier_utf16_len? : Int32 = 0,
) -> Int32 {
  let cc = if child_count < 0 { 0 } else { child_count }
  let nl = if name_utf16_len < 0 { 0 } else { name_utf16_len }
  let vl = if value_utf16_len < 0 { 0 } else { value_utf16_len }
  let il = if identifier_utf16_len < 0 { 0 } else { identifier_utf16_len }
  let raw = A11Y_NODE_HEADER_BYTES + cc * 4 + nl * 2 + vl * 2 + il * 2
  ((raw + 7) / WIRE_ALIGNMENT) * WIRE_ALIGNMENT
}

///|
/// Key event lifecycle kind tags (`0..2`).
pub const KEY_KIND_DOWN : Int32 = 0

///|
/// Key event kind: auto-repeat.
pub const KEY_KIND_REPEAT : Int32 = 1

///|
/// Key event kind: key released.
pub const KEY_KIND_UP : Int32 = 2

///|
/// Key code tags (`0..16`) mapping 1:1 to `@focus.KeyCode`.
pub const KEY_CODE_CHAR : Int32 = 0

///|
/// Key code tag: Tab.
pub const KEY_CODE_TAB : Int32 = 1

///|
/// Key code tag: Enter.
pub const KEY_CODE_ENTER : Int32 = 2

///|
/// Key code tag: Escape.
pub const KEY_CODE_ESCAPE : Int32 = 3

///|
/// Key code tag: Space.
pub const KEY_CODE_SPACE : Int32 = 4

///|
/// Key code tag: Backspace.
pub const KEY_CODE_BACKSPACE : Int32 = 5

///|
/// Key code tag: Delete.
pub const KEY_CODE_DELETE : Int32 = 6

///|
/// Key code tag: ArrowUp.
pub const KEY_CODE_ARROW_UP : Int32 = 7

///|
/// Key code tag: ArrowDown.
pub const KEY_CODE_ARROW_DOWN : Int32 = 8

///|
/// Key code tag: ArrowLeft.
pub const KEY_CODE_ARROW_LEFT : Int32 = 9

///|
/// Key code tag: ArrowRight.
pub const KEY_CODE_ARROW_RIGHT : Int32 = 10

///|
/// Key code tag: Home.
pub const KEY_CODE_HOME : Int32 = 11

///|
/// Key code tag: End.
pub const KEY_CODE_END : Int32 = 12

///|
/// Key code tag: PageUp.
pub const KEY_CODE_PAGE_UP : Int32 = 13

///|
/// Key code tag: PageDown.
pub const KEY_CODE_PAGE_DOWN : Int32 = 14

///|
/// Key code tag: Function key `F(1..24)` (`key_arg = 1..24`).
pub const KEY_CODE_F : Int32 = 15

///|
/// Key code tag: Named key (UTF-16 payload holds key name).
pub const KEY_CODE_NAMED : Int32 = 16

///|
/// Sentinel value (`-1`) indicating no explicit IME replacement range (`NSNotFound`).
pub const IME_NO_REPLACEMENT : Int32 = -1

///|
/// Workspace action tags (`1..8`) for `HostEvent::WorkspaceAction`.
pub const WORKSPACE_ACTION_REORDER_ROWS : Int32 = 1

///|
/// Workspace action: open modal confirm dialog (`FocusTrap`).
pub const WORKSPACE_ACTION_OPEN_MODAL : Int32 = 2

///|
/// Workspace action: close modal confirm dialog.
pub const WORKSPACE_ACTION_CLOSE_MODAL : Int32 = 3

///|
/// Workspace action: toggle expand/collapse on a tree folder (`arg0` = folder index).
pub const WORKSPACE_ACTION_TOGGLE_TREE_NODE : Int32 = 4

///|
/// Workspace action: scroll the 100k-row virtual table to row index `arg0`.
pub const WORKSPACE_ACTION_SCROLL_TABLE_TO_ROW : Int32 = 5

///|
/// Workspace action: programmatically focus active row's editor.
pub const WORKSPACE_ACTION_FOCUS_EDITOR : Int32 = 6

///|
/// Workspace action: reset horizontal `SplitPane` to default width.
pub const WORKSPACE_ACTION_RESET_SPLIT : Int32 = 7

///|
/// Workspace action: open context menu at `(arg0, arg1)`.
pub const WORKSPACE_ACTION_OPEN_CONTEXT_MENU : Int32 = 8

///|
/// Workspace action: scroll the rounded-clipped left-pane `DropDock` to vertical offset `arg0`.
pub const WORKSPACE_ACTION_SCROLL_DROP_DOCK : Int32 = 9

///|
/// Workspace action: tear down and rebuild the declarative application menu bar.
pub const WORKSPACE_ACTION_REBUILD_MENU : Int32 = 10

///|
/// Workspace action: toggle or set (`arg0 == 0` toggle, `> 0` true, `< 0` false) reactive `Save Workspace` enabled state.
pub const WORKSPACE_ACTION_TOGGLE_MENU_SAVE_ENABLED : Int32 = 11

///|
/// Workspace action: toggle or set (`arg0 == 0` toggle, `> 0` true, `< 0` false) reactive `Auto-Save` checkbox state.
pub const WORKSPACE_ACTION_TOGGLE_MENU_AUTO_SAVE : Int32 = 12

///|
/// Minimum valid workspace action tag.
pub const WORKSPACE_ACTION_MIN : Int32 = 1

///|
/// Maximum valid workspace action tag.
pub const WORKSPACE_ACTION_MAX : Int32 = 12

///|
/// Computes the 8-byte aligned encoded byte length for a variable-length UTF-16
/// `HostEvent` packet carrying `utf16_len` code units (`align8(56 + utf16_len * 2)`).
pub fn host_event_aligned_bytes(utf16_len : Int32) -> Int32 {
  if utf16_len <= 0 {
    HOST_EVENT_BYTES
  } else {
    HOST_EVENT_BYTES + ((utf16_len + 3) / 4) * WIRE_ALIGNMENT
  }
}

///|
/// Minimum valid step value for `HostEvent::ProbeStep`.
pub const PROBE_STEP_MIN : Int32 = 1

///|
/// Maximum valid step value for `HostEvent::ProbeStep`.
pub const PROBE_STEP_MAX : Int32 = 5

///|
/// Generational desktop window handle (`window_id >= 1`, `host_generation >= 1`)
/// packed into a 64-bit unsigned integer `((host_generation << 32) | window_id)`
/// for ABA-safe multi-window routing across isomorphic and C-ABI boundaries.
#derive(Eq, Hash, Debug)
pub(all) struct WindowHandle {
  window_id : Int32
  host_generation : Int32
}

///|
/// Constructs a `WindowHandle` from explicit `window_id` and `host_generation`.
pub fn WindowHandle::new(
  window_id~ : Int32,
  host_generation~ : Int32,
) -> WindowHandle {
  { window_id, host_generation, }
}

///|
/// Returns the canonical invalid sentinel handle (`window_id = 0, host_generation = 0`).
pub fn WindowHandle::invalid() -> WindowHandle {
  { window_id: 0, host_generation: 0, }
}

///|
/// Returns `true` iff both `window_id >= 1` and `host_generation >= 1`.
pub fn WindowHandle::is_valid(self : WindowHandle) -> Bool {
  self.window_id >= 1 && self.host_generation >= 1
}

///|
/// Packs a valid `WindowHandle` into `((host_generation << 32) | window_id)`.
/// Returns `0UL` for invalid handles.
pub fn WindowHandle::to_u64(self : WindowHandle) -> UInt64 {
  if !self.is_valid() {
    0UL
  } else {
    (self.host_generation.to_uint64() << 32) | self.window_id.to_uint64()
  }
}

///|
/// Unpacks a 64-bit generational window handle, rejecting zero or non-positive
/// 31-bit components (`window_id < 1 || host_generation < 1`).
pub fn WindowHandle::from_u64(raw : UInt64) -> WindowHandle? {
  let wid = (raw & 0xFFFFFFFFUL).to_uint().reinterpret_as_int()
  let gen = ((raw >> 32) & 0xFFFFFFFFUL).to_uint().reinterpret_as_int()
  if wid >= 1 && gen >= 1 {
    Some({ window_id: wid, host_generation: gen, })
  } else {
    None
  }
}

///|
/// Structured error returned by all wire encoders and decoders on malformed,
/// truncated, unaligned, out-of-range, or invalid binary payloads.
#derive(Eq, Debug)
pub(all) enum ProtocolError {
  TruncatedHeader
  InvalidMagic(UInt32)
  UnsupportedVersion(Int32)
  UnalignedLength(Int32)
  LengthMismatch(expected~ : Int32, actual~ : Int32)
  TruncatedPayload(offset~ : Int32)
  InvalidEnumTag(offset~ : Int32, tag~ : Int32)
  InvalidFlags(offset~ : Int32, flags~ : Int32)
  NonZeroPadding(offset~ : Int32)
  NonFiniteFloat(offset~ : Int32)
  InvalidValue(offset~ : Int32)
  NegativeCount(offset~ : Int32, value~ : Int32)
  InvalidShapedTextId(offset~ : Int32, raw_id~ : Int32)
  EmbeddedDisplayFrameError(@locus.WireError)
  TrailingBytes(offset~ : Int32)
}

///|
/// Native OS mouse cursor semantic declared by scene nodes and delivered in `FrameCommit`.
#derive(Eq, Hash, Debug)
pub(all) enum CursorKind {
  Arrow
  PointingHand
  IBeam
  ResizeEW
  ResizeNS
}

///|
/// Encodes `CursorKind` into its stable wire integer tag (`0..4`).
pub fn CursorKind::to_tag(self : CursorKind) -> Int32 {
  match self {
    Arrow => 0
    PointingHand => 1
    IBeam => 2
    ResizeEW => 3
    ResizeNS => 4
  }
}

///|
/// Decodes a wire integer tag (`0..4`) into `CursorKind`.
pub fn CursorKind::from_tag(tag : Int32) -> CursorKind? {
  match tag {
    0 => Some(Arrow)
    1 => Some(PointingHand)
    2 => Some(IBeam)
    3 => Some(ResizeEW)
    4 => Some(ResizeNS)
    _ => None
  }
}

///|
/// Uplink host-to-coordinator event message (8-byte aligned little-endian wire packet).
#derive(Eq, Debug)
pub(all) enum HostEvent {
  PointerMove(pointer_id~ : Int32, x~ : Double, y~ : Double, modifiers~ : Int32)
  PointerDown(
    pointer_id~ : Int32,
    x~ : Double,
    y~ : Double,
    button~ : @locus.MouseButton,
    click_count~ : Int32,
    modifiers~ : Int32,
  )
  PointerUp(
    pointer_id~ : Int32,
    x~ : Double,
    y~ : Double,
    button~ : @locus.MouseButton,
    click_count~ : Int32,
    modifiers~ : Int32,
  )
  PointerLeaveViewport(pointer_id~ : Int32)
  Resize(width~ : Double, height~ : Double, scale_factor~ : Double)
  Close
  TriggerClearLastNode
  TriggerVisualOnlyUpdate
  IdleTick
  SurfaceLost
  ProbeStep(step~ : Int32)
  PointerWheel(
    pointer_id~ : Int32,
    x~ : Double,
    y~ : Double,
    delta_x~ : Double,
    delta_y~ : Double,
    modifiers~ : Int32,
  )
  PointerCancel(pointer_id~ : Int32)
  CaretBlinkTick
  KeyEvent(
    key_kind~ : Int32,
    key_code_tag~ : Int32,
    key_arg~ : Int32,
    modifiers~ : Int32,
    text~ : String,
  )
  ImeSetMarkedText(
    text~ : String,
    sub_sel_start~ : Int32,
    sub_sel_len~ : Int32,
    rep_start~ : Int32,
    rep_len~ : Int32,
  )
  ImeUpdateComposition(text~ : String, cursor_pos~ : Int32)
  ImeUnmarkText
  ImeCancelComposition
  ImeInsertText(text~ : String, rep_start~ : Int32, rep_len~ : Int32)
  WorkspaceAction(action~ : Int32, arg0~ : Int32, arg1~ : Int32)
  ClipboardPaste(text~ : String)
  A11yAction(node_id~ : Int32, action~ : Int32, text~ : String)
  MenuCommand(command_id~ : Int32, source~ : Int32)
  DragEnter(
    x~ : Double,
    y~ : Double,
    allowed_effects~ : Int32,
    data_kind~ : Int32,
    modifiers~ : Int32,
    text~ : String,
    paths~ : Array[String],
  )
  DragOver(
    x~ : Double,
    y~ : Double,
    allowed_effects~ : Int32,
    data_kind~ : Int32,
    modifiers~ : Int32,
    text~ : String,
    paths~ : Array[String],
  )
  DragLeave
  DragDrop(
    x~ : Double,
    y~ : Double,
    allowed_effects~ : Int32,
    data_kind~ : Int32,
    modifiers~ : Int32,
    text~ : String,
    paths~ : Array[String],
  )
  ExternalFocusChanged(slot_id~ : Int32, focused~ : Bool)
  CloseRequested
  ChildPopupDismissRequested(popup_id~ : Int32)
  SystemAppearanceChanged(dark~ : Bool)
}

///|
/// Downlink frame commit payload produced by the coordinator for native or virtual hosts.
#derive(Eq, Debug)
pub(all) struct FrameCommit {
  frame_seq : Int32
  flags : Int32
  cursor : CursorKind
  scene_acquired_ids : Array[Int32]
  scene_retired_ids : Array[Int32]
  display_frame_bytes : Bytes
}

///|
/// Constructs a `FrameCommit` with explicit flags derived from `is_noop`/`has_damage`/`has_ops`.
pub fn FrameCommit::new(
  frame_seq~ : Int32,
  is_noop~ : Bool,
  has_damage~ : Bool,
  has_ops~ : Bool,
  cursor~ : CursorKind,
  scene_acquired_ids~ : Array[Int32],
  scene_retired_ids~ : Array[Int32],
  display_frame_bytes~ : Bytes,
) -> FrameCommit {
  let mut flags : Int32 = 0
  if is_noop {
    flags = flags | FRAME_FLAG_IS_NOOP
  }
  if has_damage {
    flags = flags | FRAME_FLAG_HAS_DAMAGE
  }
  if has_ops {
    flags = flags | FRAME_FLAG_HAS_OPS
  }
  {
    frame_seq,
    flags,
    cursor,
    scene_acquired_ids,
    scene_retired_ids,
    display_frame_bytes,
  }
}

///|
/// Returns `true` when `FRAME_FLAG_IS_NOOP` is set.
pub fn FrameCommit::is_noop(self : FrameCommit) -> Bool {
  (self.flags & FRAME_FLAG_IS_NOOP) != 0
}

///|
/// Returns `true` when `FRAME_FLAG_HAS_DAMAGE` is set.
pub fn FrameCommit::has_damage(self : FrameCommit) -> Bool {
  (self.flags & FRAME_FLAG_HAS_DAMAGE) != 0
}

///|
/// Returns `true` when `FRAME_FLAG_HAS_OPS` is set.
pub fn FrameCommit::has_ops(self : FrameCommit) -> Bool {
  (self.flags & FRAME_FLAG_HAS_OPS) != 0
}

///|
/// Validated decoded representation of a `FrameCommit` wire buffer, including
/// the decoded embedded `@locus.DisplayFrame` and its verified 8-byte aligned offset.
#derive(Eq, Debug)
pub(all) struct DecodedFrameCommit {
  frame_seq : Int32
  flags : Int32
  cursor : CursorKind
  scene_acquired_ids : Array[Int32]
  scene_retired_ids : Array[Int32]
  display_frame_offset : Int32
  display_frame_bytes : Bytes
  display_frame : @locus.DisplayFrame
}

///|
/// Returns `true` when `FRAME_FLAG_IS_NOOP` is set.
pub fn DecodedFrameCommit::is_noop(self : DecodedFrameCommit) -> Bool {
  (self.flags & FRAME_FLAG_IS_NOOP) != 0
}

///|
/// Returns `true` when `FRAME_FLAG_HAS_DAMAGE` is set.
pub fn DecodedFrameCommit::has_damage(self : DecodedFrameCommit) -> Bool {
  (self.flags & FRAME_FLAG_HAS_DAMAGE) != 0
}

///|
/// Returns `true` when `FRAME_FLAG_HAS_OPS` is set.
pub fn DecodedFrameCommit::has_ops(self : DecodedFrameCommit) -> Bool {
  (self.flags & FRAME_FLAG_HAS_OPS) != 0
}

///|
/// Wire representation of synchronous text measurement scalar style and constraints.
#derive(Eq, Debug)
pub(all) struct TextMeasureQueryWire {
  font_weight : Int32
  font_style_tag : Int32
  wrap_mode_tag : Int32
  line_height_kind : Int32
  max_lines : Int32
  avail_width_kind : Int32
  avail_height_kind : Int32
  font_size : Double
  line_height_value : Double
  avail_width_value : Double
  avail_height_value : Double
}

///|
/// Wire representation of a synchronous text measurement result returned by the host.
#derive(Eq, Debug)
pub(all) struct TextMeasureResultWire {
  line_count : Int32
  shaped_text_id : Int32
  width : Double
  height : Double
  first_baseline : Double
  last_baseline : Double
}

///|
/// Wire representation of a single accessibility node upsert record inside `A11yUpdateWire`.
/// Fixed header is 96 bytes (`16 × i32 [0..63]` + `4 × f64 [64..95]`), with offset `+60`
/// carrying `identifier_u16`, followed by `child_count × i32`, `name` UTF-16 LE,
/// `value` UTF-16 LE, `identifier` UTF-16 LE, and `0..7` zero-pad bytes.
#derive(Eq, Debug)
pub(all) struct A11yNodeRecordWire {
  node_id : Int32
  parent_id : Int32
  role_tag : Int32
  state_flags : Int32
  action_mask : Int32
  selection_start : Int32
  selection_end : Int32
  row_count : Int32
  row_index : Int32
  col_count : Int32
  col_index : Int32
  tree_level : Int32
  bounds_x : Double
  bounds_y : Double
  bounds_width : Double
  bounds_height : Double
  children : Array[Int32]
  name : String
  value : String
  identifier : String
}

///|
/// Downlink incremental accessibility update packet (`"PRMA"` v1, 8-byte aligned).
#derive(Eq, Debug)
pub(all) struct A11yUpdateWire {
  seq : Int32
  root_id : Int32
  focused_id : Int32
  active_modal_id : Int32
  flags : Int32
  removed_ids : Array[Int32]
  upserts : Array[A11yNodeRecordWire]
}

///|
/// Constructs an `A11yUpdateWire` with header flags built from boolean indicators.
pub fn A11yUpdateWire::new(
  seq~ : Int32,
  root_id~ : Int32,
  focused_id~ : Int32,
  active_modal_id~ : Int32,
  full_reset~ : Bool,
  focus_changed~ : Bool,
  modal_changed~ : Bool,
  removed_ids~ : Array[Int32],
  upserts~ : Array[A11yNodeRecordWire],
) -> A11yUpdateWire {
  let mut flags : Int32 = 0
  if full_reset {
    flags = flags | A11Y_UPDATE_FLAG_FULL_RESET
  }
  if focus_changed {
    flags = flags | A11Y_UPDATE_FLAG_FOCUS_CHANGED
  }
  if modal_changed {
    flags = flags | A11Y_UPDATE_FLAG_MODAL_CHANGED
  }
  { seq, root_id, focused_id, active_modal_id, flags, removed_ids, upserts }
}

///|
/// Returns `true` when `A11Y_UPDATE_FLAG_FULL_RESET` is set.
pub fn A11yUpdateWire::is_full_reset(self : A11yUpdateWire) -> Bool {
  (self.flags & A11Y_UPDATE_FLAG_FULL_RESET) != 0
}

///|
/// Returns `true` when `A11Y_UPDATE_FLAG_FOCUS_CHANGED` is set.
pub fn A11yUpdateWire::is_focus_changed(self : A11yUpdateWire) -> Bool {
  (self.flags & A11Y_UPDATE_FLAG_FOCUS_CHANGED) != 0
}

///|
/// Returns `true` when `A11Y_UPDATE_FLAG_MODAL_CHANGED` is set.
pub fn A11yUpdateWire::is_modal_changed(self : A11yUpdateWire) -> Bool {
  (self.flags & A11Y_UPDATE_FLAG_MODAL_CHANGED) != 0
}

///|
/// Wire representation of a single native menu node record inside `MenuUpdateWire`.
/// Fixed header is 48 bytes (`12 × i32`), followed by `child_count × i32`,
/// `title` UTF-16 LE, `shortcut_text` UTF-16 LE, and `0..7` zero-pad bytes.
#derive(Eq, Debug)
pub(all) struct MenuNodeRecordWire {
  item_id : Int32
  parent_id : Int32
  kind : Int32
  command_id : Int32
  state_flags : Int32
  shortcut_key_code_tag : Int32
  shortcut_key_arg : Int32
  shortcut_modifiers : Int32
  children : Array[Int32]
  title : String
  shortcut_text : String
}

///|
/// Returns `true` when `MENU_STATE_ENABLED` is set.
pub fn MenuNodeRecordWire::is_enabled(self : MenuNodeRecordWire) -> Bool {
  (self.state_flags & MENU_STATE_ENABLED) != 0
}

///|
/// Returns `true` when `MENU_STATE_CHECKED` is set.
pub fn MenuNodeRecordWire::is_checked(self : MenuNodeRecordWire) -> Bool {
  (self.state_flags & MENU_STATE_CHECKED) != 0
}

///|
/// Returns `true` when `MENU_STATE_DISABLE_IN_MODAL` is set.
pub fn MenuNodeRecordWire::is_disable_in_modal(
  self : MenuNodeRecordWire,
) -> Bool {
  (self.state_flags & MENU_STATE_DISABLE_IN_MODAL) != 0
}

///|
/// Returns `true` when `MENU_STATE_EFFECTIVE_ENABLED` is set.
pub fn MenuNodeRecordWire::is_effective_enabled(
  self : MenuNodeRecordWire,
) -> Bool {
  (self.state_flags & MENU_STATE_EFFECTIVE_ENABLED) != 0
}

///|
/// Returns `true` when this node binds a keyboard shortcut (`shortcut_key_code_tag != -1`).
pub fn MenuNodeRecordWire::has_shortcut(self : MenuNodeRecordWire) -> Bool {
  self.shortcut_key_code_tag != MENU_SHORTCUT_KEY_NONE
}

///|
/// Downlink incremental native menu update packet (`"PRMM"` v1, 8-byte aligned).
#derive(Eq, Debug)
pub(all) struct MenuUpdateWire {
  seq : Int32
  flags : Int32
  root_ids : Array[Int32]
  removed_ids : Array[Int32]
  upserts : Array[MenuNodeRecordWire]
}

///|
/// Constructs a `MenuUpdateWire` with header flags built from boolean indicators.
pub fn MenuUpdateWire::new(
  seq~ : Int32,
  full_reset~ : Bool,
  modal_active~ : Bool,
  root_ids~ : Array[Int32],
  removed_ids~ : Array[Int32],
  upserts~ : Array[MenuNodeRecordWire],
) -> MenuUpdateWire {
  let mut flags : Int32 = 0
  if full_reset {
    flags = flags | MENU_UPDATE_FLAG_FULL_RESET
  }
  if modal_active {
    flags = flags | MENU_UPDATE_FLAG_MODAL_ACTIVE
  }
  { seq, flags, root_ids, removed_ids, upserts }
}

///|
/// Returns `true` when `MENU_UPDATE_FLAG_FULL_RESET` is set.
pub fn MenuUpdateWire::is_full_reset(self : MenuUpdateWire) -> Bool {
  (self.flags & MENU_UPDATE_FLAG_FULL_RESET) != 0
}

///|
/// Returns `true` when `MENU_UPDATE_FLAG_MODAL_ACTIVE` is set.
pub fn MenuUpdateWire::is_modal_active(self : MenuUpdateWire) -> Bool {
  (self.flags & MENU_UPDATE_FLAG_MODAL_ACTIVE) != 0
}

///|
/// Little-endian magic for downlink `ImageUpdate` packets (`"PRMI"`).
pub const IMAGE_UPDATE_MAGIC : UInt32 = 0x494D5250U

///|
/// Fixed top-level header byte length of an `ImageUpdate` packet (`8 × i32 = 32B`, `32 % 8 == 0`).
pub const IMAGE_UPDATE_HEADER_BYTES : Int32 = 32

///|
/// Fixed per-record header byte length inside `ImageUpdate` (`8 × i32 = 32B`, `32 % 8 == 0`).
pub const IMAGE_UPSERT_HEADER_BYTES : Int32 = 32

///|
/// Minimum valid shared `ImageId` (positive 31-bit integer range).
pub const IMAGE_ID_MIN : Int32 = 1

///|
/// Maximum valid shared `ImageId` (positive 31-bit integer range).
pub const IMAGE_ID_MAX : Int32 = 2147483647

///|
/// Maximum supported RGBA8 image dimension (`width` or `height`) in pixels.
pub const IMAGE_MAX_DIMENSION : Int32 = 16384

///|
/// Maximum payload byte length accepted in a single `ImageUpsertRecordWire` (`256 MiB`).
pub const IMAGE_MAX_PAYLOAD_BYTES : Int32 = 268435456

///|
/// Maximum UTF-16 code-unit length for an image file path.
pub const IMAGE_MAX_PATH_UTF16_LEN : Int32 = 32768

///|
/// `ImageUpdate` header flag bit: host clears all cached images before applying upserts.
pub const IMAGE_UPDATE_FLAG_FULL_RESET : Int32 = 1

///|
/// Valid bitmask for `ImageUpdate` header flags.
pub const IMAGE_UPDATE_FLAGS_VALID_MASK : Int32 = 1

///|
/// Image source wire tag: straight non-premultiplied RGBA8 pixel buffer (`0`).
pub const IMAGE_SOURCE_RGBA8 : Int32 = 0

///|
/// Image source wire tag: encoded PNG/JPEG bytes (`1`).
pub const IMAGE_SOURCE_ENCODED_BYTES : Int32 = 1

///|
/// Image source wire tag: local file path UTF-16 LE (`2`).
pub const IMAGE_SOURCE_FILE_PATH : Int32 = 2

///|
/// Minimum valid image source wire tag.
pub const IMAGE_SOURCE_MIN : Int32 = 0

///|
/// Maximum valid image source wire tag.
pub const IMAGE_SOURCE_MAX : Int32 = 2

///|
/// Computes the 8-byte aligned byte offset where the `upserts` section begins
/// inside an `ImageUpdate` wire packet given `remove_count`.
pub fn image_update_upserts_offset(remove_count : Int32) -> Int32 {
  let rc = if remove_count < 0 { 0 } else { remove_count }
  let pad = if (rc & 1) == 1 { 4 } else { 0 }
  IMAGE_UPDATE_HEADER_BYTES + rc * 4 + pad
}

///|
/// Computes the 8-byte aligned encoded byte length of a single `ImageUpsertRecordWire`
/// given its raw `payload_bytes` length.
pub fn image_upsert_record_aligned_bytes(payload_bytes : Int32) -> Int32 {
  let pb = if payload_bytes < 0 { 0 } else { payload_bytes }
  let raw = IMAGE_UPSERT_HEADER_BYTES + pb
  ((raw + 7) / WIRE_ALIGNMENT) * WIRE_ALIGNMENT
}

///|
/// Image data source carried inside an `ImageUpsertRecordWire`.
#derive(Eq, Debug)
pub(all) enum ImageSourceWire {
  Rgba8(width~ : Int32, height~ : Int32, stride~ : Int32, bytes~ : Bytes)
  EncodedBytes(bytes~ : Bytes)
  FilePath(path~ : String)
}

///|
/// Wire representation of a single image upsert record inside `ImageUpdateWire`.
/// Fixed header is 32 bytes (`8 × i32`), followed by `payload_len` payload bytes
/// and `0..7` zero-pad bytes to 8-byte alignment.
#derive(Eq, Debug)
pub(all) struct ImageUpsertRecordWire {
  image_id : Int32
  source : ImageSourceWire
}

///|
/// Downlink incremental image pool update packet (`"PRMI"` v1, 8-byte aligned).
#derive(Eq, Debug)
pub(all) struct ImageUpdateWire {
  seq : Int32
  flags : Int32
  removed_ids : Array[Int32]
  upserts : Array[ImageUpsertRecordWire]
}

///|
/// Constructs an `ImageUpdateWire` with header flags built from boolean indicators.
pub fn ImageUpdateWire::new(
  seq~ : Int32,
  full_reset~ : Bool,
  removed_ids~ : Array[Int32],
  upserts~ : Array[ImageUpsertRecordWire],
) -> ImageUpdateWire {
  let flags : Int32 = if full_reset { IMAGE_UPDATE_FLAG_FULL_RESET } else { 0 }
  { seq, flags, removed_ids, upserts }
}

///|
/// Returns `true` when `IMAGE_UPDATE_FLAG_FULL_RESET` is set.
pub fn ImageUpdateWire::is_full_reset(self : ImageUpdateWire) -> Bool {
  (self.flags & IMAGE_UPDATE_FLAG_FULL_RESET) != 0
}

///|
/// Returns `true` when this packet carries no reset, no removals, and no upserts.
pub fn ImageUpdateWire::is_empty(self : ImageUpdateWire) -> Bool {
  !self.is_full_reset() &&
  self.removed_ids.is_empty() &&
  self.upserts.is_empty()
}

///|
/// Little-endian magic for downlink `NativeSlotUpdate` packets (`"PRMS"`).
pub const NATIVE_SLOT_UPDATE_MAGIC : UInt32 = 0x534D5250U

///|
/// Fixed top-level header byte length of a `NativeSlotUpdate` packet (`8 × i32 = 32B`, `32 % 8 == 0`).
pub const NATIVE_SLOT_UPDATE_HEADER_BYTES : Int32 = 32

///|
/// Fixed encoded byte length of a single `NativeSlotRecordWire` (`6 × i32 + 9 × f64 = 96B`, `96 % 8 == 0`).
pub const NATIVE_SLOT_RECORD_BYTES : Int32 = 96

///|
/// Minimum valid native surface slot identifier (`slot_id >= 1`).
pub const NATIVE_SLOT_ID_MIN : Int32 = 1

///|
/// `NativeSlotUpdate` header flag bit: host clears all cached native slots before applying upserts.
pub const NATIVE_SLOT_UPDATE_FLAG_FULL_RESET : Int32 = 1

///|
/// Valid bitmask for `NativeSlotUpdate` header flags.
pub const NATIVE_SLOT_UPDATE_FLAGS_VALID_MASK : Int32 = 1

///|
/// Native surface slot kind wire tag: embedded external OS child view (e.g. CEF / WebView) (`1`).
pub const NATIVE_SLOT_KIND_EXTERNAL_VIEW : Int32 = 1

///|
/// Native surface slot kind wire tag: hardware-accelerated video surface (`2`).
pub const NATIVE_SLOT_KIND_VIDEO_SURFACE : Int32 = 2

///|
/// Minimum valid native surface slot kind wire tag.
pub const NATIVE_SLOT_KIND_MIN : Int32 = 1

///|
/// Maximum valid native surface slot kind wire tag.
pub const NATIVE_SLOT_KIND_MAX : Int32 = 2

///|
/// Native slot record flag bit: effective visibility after layout, `Display::None`,
/// ancestor clip intersection, and user `visible` closure evaluation.
pub const NATIVE_SLOT_FLAG_VISIBLE : Int32 = 1

///|
/// Native slot record flag bit: slot has an active ancestor clip rectangle (`clip_*` valid).
pub const NATIVE_SLOT_FLAG_HAS_CLIP : Int32 = 2

///|
/// Valid bitmask for native slot record flags (`VISIBLE | HAS_CLIP`).
pub const NATIVE_SLOT_FLAGS_VALID_MASK : Int32 = 3

///|
/// Computes the 8-byte aligned byte offset where upsert records start inside
/// a `NativeSlotUpdate` wire packet given `remove_count`.
pub fn native_slot_update_upserts_offset(remove_count : Int32) -> Int32 {
  let rc = if remove_count < 0 { 0 } else { remove_count }
  let pad = if (rc & 1) == 1 { 4 } else { 0 }
  NATIVE_SLOT_UPDATE_HEADER_BYTES + rc * 4 + pad
}

///|
/// Fixed-size 96-byte wire representation of a single native surface slot record
/// inside `NativeSlotUpdateWire` (`"PRMS"` v1).
#derive(Eq, Debug)
pub(all) struct NativeSlotRecordWire {
  slot_id : Int32
  kind : Int32
  z_order : Int32
  flags : Int32
  x : Double
  y : Double
  width : Double
  height : Double
  clip_x : Double
  clip_y : Double
  clip_width : Double
  clip_height : Double
  corner_radius : Double
}

///|
/// Constructs a `NativeSlotRecordWire` with `flags` built from `visible` and `has_clip`.
pub fn NativeSlotRecordWire::new(
  slot_id~ : Int32,
  kind~ : Int32,
  z_order~ : Int32 = 0,
  visible~ : Bool,
  has_clip~ : Bool,
  x~ : Double,
  y~ : Double,
  width~ : Double,
  height~ : Double,
  clip_x~ : Double = 0.0,
  clip_y~ : Double = 0.0,
  clip_width~ : Double = 0.0,
  clip_height~ : Double = 0.0,
  corner_radius~ : Double = 0.0,
) -> NativeSlotRecordWire {
  let mut flags : Int32 = 0
  if visible {
    flags = flags | NATIVE_SLOT_FLAG_VISIBLE
  }
  if has_clip {
    flags = flags | NATIVE_SLOT_FLAG_HAS_CLIP
  }
  {
    slot_id,
    kind,
    z_order,
    flags,
    x,
    y,
    width,
    height,
    clip_x,
    clip_y,
    clip_width,
    clip_height,
    corner_radius,
  }
}

///|
/// Returns `true` when `NATIVE_SLOT_FLAG_VISIBLE` is set.
pub fn NativeSlotRecordWire::is_visible(self : NativeSlotRecordWire) -> Bool {
  (self.flags & NATIVE_SLOT_FLAG_VISIBLE) != 0
}

///|
/// Returns `true` when `NATIVE_SLOT_FLAG_HAS_CLIP` is set.
pub fn NativeSlotRecordWire::has_clip(self : NativeSlotRecordWire) -> Bool {
  (self.flags & NATIVE_SLOT_FLAG_HAS_CLIP) != 0
}

///|
/// Downlink incremental native surface slot update packet (`"PRMS"` v1, 8-byte aligned).
#derive(Eq, Debug)
pub(all) struct NativeSlotUpdateWire {
  seq : Int32
  flags : Int32
  removed_ids : Array[Int32]
  upserts : Array[NativeSlotRecordWire]
}

///|
/// Constructs a `NativeSlotUpdateWire` with header flags built from `full_reset`.
pub fn NativeSlotUpdateWire::new(
  seq~ : Int32,
  full_reset~ : Bool,
  removed_ids~ : Array[Int32],
  upserts~ : Array[NativeSlotRecordWire],
) -> NativeSlotUpdateWire {
  let flags : Int32 = if full_reset {
    NATIVE_SLOT_UPDATE_FLAG_FULL_RESET
  } else {
    0
  }
  { seq, flags, removed_ids, upserts }
}

///|
/// Returns `true` when `NATIVE_SLOT_UPDATE_FLAG_FULL_RESET` is set.
pub fn NativeSlotUpdateWire::is_full_reset(self : NativeSlotUpdateWire) -> Bool {
  (self.flags & NATIVE_SLOT_UPDATE_FLAG_FULL_RESET) != 0
}

///|
/// Returns `true` when this packet carries no reset, no removals, and no upserts.
pub fn NativeSlotUpdateWire::is_empty(self : NativeSlotUpdateWire) -> Bool {
  !self.is_full_reset() &&
  self.removed_ids.is_empty() &&
  self.upserts.is_empty()
}
