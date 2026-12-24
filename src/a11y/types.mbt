///|
/// Minimum valid accessibility role wire tag (`Window`).
pub const A11Y_ROLE_MIN : Int32 = 1

///|
/// Maximum valid accessibility role wire tag (`Dialog`).
pub const A11Y_ROLE_MAX : Int32 = 13

///|
/// State bitmask: node currently holds keyboard/accessibility focus.
pub const A11Y_STATE_FOCUSED : Int32 = 1

///|
/// State bitmask: node is checked / selected.
pub const A11Y_STATE_CHECKED : Int32 = 2

///|
/// State bitmask: expandable node is currently expanded.
pub const A11Y_STATE_EXPANDED : Int32 = 4

///|
/// State bitmask: node is disabled and refuses assistive actions.
pub const A11Y_STATE_DISABLED : Int32 = 8

///|
/// State bitmask: node supports expand/collapse state (e.g. `TreeItem`).
pub const A11Y_STATE_EXPANDABLE : Int32 = 16

///|
/// State bitmask: node is a modal dialog isolating background subtrees.
pub const A11Y_STATE_MODAL : Int32 = 32

///|
/// State bitmask: node (and its subtree) is hidden from assistive technologies.
pub const A11Y_STATE_HIDDEN : Int32 = 64

///|
/// State bitmask: node is a secure/password text input whose value is masked.
pub const A11Y_STATE_SECURE : Int32 = 128

///|
/// Valid bitmask covering all defined `A11Y_STATE_*` flags.
pub const A11Y_STATE_VALID_MASK : Int32 = 255

///|
/// Action tag: activate / press (`Button`, `MenuItem`, etc.).
pub const A11Y_ACTION_TAG_PRESS : Int32 = 1

///|
/// Action tag: move keyboard/accessibility focus to the node.
pub const A11Y_ACTION_TAG_FOCUS : Int32 = 2

///|
/// Action tag: replace editable text value (`TextField`).
pub const A11Y_ACTION_TAG_SET_VALUE : Int32 = 3

///|
/// Action tag: toggle expanded/collapsed state (`TreeItem`, etc.).
pub const A11Y_ACTION_TAG_EXPAND_COLLAPSE : Int32 = 4

///|
/// Action tag: scroll an item into the visible viewport (`Row`, `TreeItem`, etc.).
pub const A11Y_ACTION_TAG_SCROLL_INTO_VIEW : Int32 = 5

///|
/// Capability bitmask: node supports `Press`.
pub const A11Y_ACTION_MASK_PRESS : Int32 = 1

///|
/// Capability bitmask: node supports `Focus`.
pub const A11Y_ACTION_MASK_FOCUS : Int32 = 2

///|
/// Capability bitmask: node supports `SetValue`.
pub const A11Y_ACTION_MASK_SET_VALUE : Int32 = 4

///|
/// Capability bitmask: node supports `ExpandCollapse`.
pub const A11Y_ACTION_MASK_EXPAND_COLLAPSE : Int32 = 8

///|
/// Capability bitmask: node supports `ScrollIntoView`.
pub const A11Y_ACTION_MASK_SCROLL_INTO_VIEW : Int32 = 16

///|
/// Valid bitmask covering all defined `A11Y_ACTION_MASK_*` bits.
pub const A11Y_ACTION_MASK_VALID : Int32 = 31

///|
/// Maximum retained focus change notifications in `A11yTree` before oldest
/// entries are evicted in long-running sessions without explicit draining.
pub const A11Y_MAX_FOCUS_NOTIFICATIONS : Int32 = 64

///|
/// Monotonic positive 31-bit non-reused accessibility node identifier (`>= 1`).
/// `0` is the canonical invalid sentinel (`A11yNodeId::none()`), eliminating
/// ABA mis-targeting when rows or dialogs unmount and remount.
#derive(Eq, Hash, Debug)
pub struct A11yNodeId {
  priv raw : Int32
}

///|
/// Returns the canonical invalid sentinel `A11yNodeId` (`0`).
pub fn A11yNodeId::none() -> A11yNodeId {
  { raw: 0 }
}

///|
/// Constructs a validated positive 31-bit `A11yNodeId`, rejecting `<= 0`.
pub fn A11yNodeId::from_raw(raw : Int32) -> A11yNodeId? {
  if raw >= 1 {
    Some({ raw, })
  } else {
    None
  }
}

///|
/// Returns the underlying integer value (`0` for `none()`, `>= 1` for valid IDs).
pub fn A11yNodeId::raw(self : A11yNodeId) -> Int32 {
  self.raw
}

///|
/// Returns `true` iff this identifier is a valid positive node ID (`>= 1`).
pub fn A11yNodeId::is_valid(self : A11yNodeId) -> Bool {
  self.raw >= 1
}

///|
/// Returns `true` iff this identifier is the invalid sentinel (`0`).
pub fn A11yNodeId::is_none(self : A11yNodeId) -> Bool {
  self.raw <= 0
}

///|
/// Canonical 13 desktop accessibility roles exposed across macOS `NSAccessibility`
/// and Windows `UIAutomation`.
#derive(Eq, Hash, Debug)
pub(all) enum A11yRole {
  Window
  Group
  SplitGroup
  Button
  TextField
  List
  Table
  Row
  Cell
  TreeItem
  Menu
  MenuItem
  Dialog
}

///|
/// Returns the stable positive wire tag (`1..13`) for `self`.
pub fn A11yRole::to_tag(self : A11yRole) -> Int32 {
  match self {
    Window => 1
    Group => 2
    SplitGroup => 3
    Button => 4
    TextField => 5
    List => 6
    Table => 7
    Row => 8
    Cell => 9
    TreeItem => 10
    Menu => 11
    MenuItem => 12
    Dialog => 13
  }
}

///|
/// Decodes a wire role tag (`1..13`) into `A11yRole`, rejecting unknown tags.
pub fn A11yRole::from_tag(tag : Int32) -> A11yRole? {
  match tag {
    1 => Some(Window)
    2 => Some(Group)
    3 => Some(SplitGroup)
    4 => Some(Button)
    5 => Some(TextField)
    6 => Some(List)
    7 => Some(Table)
    8 => Some(Row)
    9 => Some(Cell)
    10 => Some(TreeItem)
    11 => Some(Menu)
    12 => Some(MenuItem)
    13 => Some(Dialog)
    _ => None
  }
}

///|
/// Returns all 13 canonical accessibility roles in tag order (`1..13`).
pub fn A11yRole::all() -> Array[A11yRole] {
  [
    Window,
    Group,
    SplitGroup,
    Button,
    TextField,
    List,
    Table,
    Row,
    Cell,
    TreeItem,
    Menu,
    MenuItem,
    Dialog,
  ]
}

///|
/// Canonical 5 assistive action kinds supported by `A11yTree`.
#derive(Eq, Hash, Debug)
pub(all) enum A11yActionKind {
  Press
  Focus
  SetValue
  ExpandCollapse
  ScrollIntoView
}

///|
/// Returns the stable wire tag (`1..5`) for `self`.
pub fn A11yActionKind::to_tag(self : A11yActionKind) -> Int32 {
  match self {
    Press => A11Y_ACTION_TAG_PRESS
    Focus => A11Y_ACTION_TAG_FOCUS
    SetValue => A11Y_ACTION_TAG_SET_VALUE
    ExpandCollapse => A11Y_ACTION_TAG_EXPAND_COLLAPSE
    ScrollIntoView => A11Y_ACTION_TAG_SCROLL_INTO_VIEW
  }
}

///|
/// Decodes a wire action tag (`1..5`) into `A11yActionKind`, rejecting unknown tags.
pub fn A11yActionKind::from_tag(tag : Int32) -> A11yActionKind? {
  match tag {
    1 => Some(Press)
    2 => Some(Focus)
    3 => Some(SetValue)
    4 => Some(ExpandCollapse)
    5 => Some(ScrollIntoView)
    _ => None
  }
}

///|
/// Returns the capability bit (`A11Y_ACTION_MASK_*`) corresponding to `self`.
pub fn A11yActionKind::to_mask_bit(self : A11yActionKind) -> Int32 {
  match self {
    Press => A11Y_ACTION_MASK_PRESS
    Focus => A11Y_ACTION_MASK_FOCUS
    SetValue => A11Y_ACTION_MASK_SET_VALUE
    ExpandCollapse => A11Y_ACTION_MASK_EXPAND_COLLAPSE
    ScrollIntoView => A11Y_ACTION_MASK_SCROLL_INTO_VIEW
  }
}

///|
/// Returns all 5 canonical assistive action kinds in tag order (`1..5`).
pub fn A11yActionKind::all() -> Array[A11yActionKind] {
  [Press, Focus, SetValue, ExpandCollapse, ScrollIntoView]
}

///|
/// Concrete assistive action request dispatched from a screen reader or test host.
#derive(Eq, Debug)
pub(all) enum A11yAction {
  Press
  Focus
  SetValue(String)
  ExpandCollapse
  ScrollIntoView
}

///|
/// Returns the `A11yActionKind` discriminant for `self`.
pub fn A11yAction::kind(self : A11yAction) -> A11yActionKind {
  match self {
    Press => A11yActionKind::Press
    Focus => A11yActionKind::Focus
    SetValue(_) => A11yActionKind::SetValue
    ExpandCollapse => A11yActionKind::ExpandCollapse
    ScrollIntoView => A11yActionKind::ScrollIntoView
  }
}

///|
/// Constructs an `A11yAction` from wire tag (`1..5`) and UTF-16 text payload.
/// Rejects unknown tags and non-empty text for non-`SetValue` actions.
pub fn A11yAction::from_wire_parts(
  action_tag : Int32,
  text : String,
) -> A11yAction? {
  match action_tag {
    1 => if text.length() == 0 { Some(Press) } else { None }
    2 => if text.length() == 0 { Some(Focus) } else { None }
    3 => Some(SetValue(text))
    4 => if text.length() == 0 { Some(ExpandCollapse) } else { None }
    5 => if text.length() == 0 { Some(ScrollIntoView) } else { None }
    _ => None
  }
}

///|
/// Declarative registration options for an accessibility node.
#derive(Eq, Debug)
pub(all) struct A11yNodeOptions {
  role : A11yRole
  name : String
  value : String
  state_flags : Int32
  action_mask : Int32
  selection_start : Int32
  selection_end : Int32
  row_count : Int32
  row_index : Int32
  col_count : Int32
  col_index : Int32
  tree_level : Int32
  scene_node : @locus.SceneNodeId?
  focus_node : @focus.FocusId?
  bounds : @locus.Rect
  is_modal : Bool
  identifier : String
  secure : Bool
}

///|
/// Constructs `A11yNodeOptions` with safe defaults (`row_index = col_index = tree_level = -1`).
pub fn A11yNodeOptions::new(
  role : A11yRole,
  name? : String = "",
  value? : String = "",
  state_flags? : Int32 = 0,
  action_mask? : Int32 = 0,
  selection_start? : Int32 = 0,
  selection_end? : Int32 = 0,
  row_count? : Int32 = 0,
  row_index? : Int32 = -1,
  col_count? : Int32 = 0,
  col_index? : Int32 = -1,
  tree_level? : Int32 = -1,
  scene_node? : @locus.SceneNodeId,
  focus_node? : @focus.FocusId,
  bounds? : @locus.Rect = @locus.Rect::empty(),
  is_modal? : Bool = false,
  identifier? : String = "",
  secure? : Bool = false,
) -> A11yNodeOptions {
  {
    role,
    name,
    value,
    state_flags,
    action_mask,
    selection_start,
    selection_end,
    row_count,
    row_index,
    col_count,
    col_index,
    tree_level,
    scene_node,
    focus_node,
    bounds,
    is_modal,
    identifier,
    secure,
  }
}

///|
/// Immutable published snapshot of a single accessibility node emitted in an `A11yPatch`.
#derive(Eq, Debug)
pub(all) struct A11yNodeSnapshot {
  id : A11yNodeId
  parent_id : A11yNodeId
  role : A11yRole
  state_flags : Int32
  action_mask : Int32
  selection_start : Int32
  selection_end : Int32
  row_count : Int32
  row_index : Int32
  col_count : Int32
  col_index : Int32
  tree_level : Int32
  children : Array[A11yNodeId]
  name : String
  value : String
  identifier : String
  bounds : @locus.Rect
}

///|
/// Returns `true` when `A11Y_STATE_FOCUSED` is set on this snapshot.
pub fn A11yNodeSnapshot::is_focused(self : A11yNodeSnapshot) -> Bool {
  (self.state_flags & A11Y_STATE_FOCUSED) != 0
}

///|
/// Returns `true` when `A11Y_STATE_DISABLED` is set on this snapshot.
pub fn A11yNodeSnapshot::is_disabled(self : A11yNodeSnapshot) -> Bool {
  (self.state_flags & A11Y_STATE_DISABLED) != 0
}

///|
/// Returns `true` when `A11Y_STATE_EXPANDED` is set on this snapshot.
pub fn A11yNodeSnapshot::is_expanded(self : A11yNodeSnapshot) -> Bool {
  (self.state_flags & A11Y_STATE_EXPANDED) != 0
}

///|
/// Returns `true` when `A11Y_STATE_CHECKED` is set on this snapshot.
pub fn A11yNodeSnapshot::is_checked(self : A11yNodeSnapshot) -> Bool {
  (self.state_flags & A11Y_STATE_CHECKED) != 0
}

///|
/// Returns `true` when `A11Y_STATE_MODAL` is set on this snapshot.
pub fn A11yNodeSnapshot::is_modal(self : A11yNodeSnapshot) -> Bool {
  (self.state_flags & A11Y_STATE_MODAL) != 0
}

///|
/// Returns `true` when `A11Y_STATE_SECURE` is set on this snapshot.
pub fn A11yNodeSnapshot::is_secure(self : A11yNodeSnapshot) -> Bool {
  (self.state_flags & A11Y_STATE_SECURE) != 0
}

///|
/// Frame-level incremental accessibility diff emitted by `A11yTree::sync`.
#derive(Eq, Debug)
pub(all) struct A11yPatch {
  seq : Int32
  root_id : A11yNodeId
  focused_id : A11yNodeId
  active_modal_id : A11yNodeId
  full_reset : Bool
  focus_changed : Bool
  modal_changed : Bool
  upserts : Array[A11yNodeSnapshot]
  removed : Array[A11yNodeId]
}

///|
/// Returns `true` iff this patch carries no changes and can be skipped by hosts.
pub fn A11yPatch::is_empty(self : A11yPatch) -> Bool {
  self.upserts.is_empty() &&
  self.removed.is_empty() &&
  !self.full_reset &&
  !self.focus_changed &&
  !self.modal_changed
}

///|
/// Ordered accessibility focus change notification emitted upon each `sync`
/// whose effective focused accessibility node changed.
#derive(Eq, Debug)
pub(all) struct A11yFocusNotification {
  seq : Int32
  previous : A11yNodeId
  current : A11yNodeId
}

///|
/// Retained diagnostics snapshot for strict leak and teardown verification.
#derive(Eq, Debug)
pub(all) struct A11yDiagnostics {
  active_nodes : Int32
  active_action_handlers : Int32
  active_focus_links : Int32
  active_scene_links : Int32
  active_modals : Int32
  active_child_scopes : Int32
  published_nodes : Int32
  dirty_nodes : Int32
  pending_removed : Int32
  focus_notifications : Int32
  disposed : Bool
}

///|
/// Returns `true` iff all retained nodes, handlers, links, scopes, and caches are zero.
pub fn A11yDiagnostics::is_clean(self : A11yDiagnostics) -> Bool {
  self.active_nodes == 0 &&
  self.active_action_handlers == 0 &&
  self.active_focus_links == 0 &&
  self.active_scene_links == 0 &&
  self.active_modals == 0 &&
  self.active_child_scopes == 0 &&
  self.published_nodes == 0 &&
  self.dirty_nodes == 0 &&
  self.pending_removed == 0 &&
  self.focus_notifications == 0
}
