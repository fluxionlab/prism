///|
/// Monotonic positive 31-bit non-reused native menu item identifier (`>= 1`).
/// `0` is the canonical invalid sentinel (`MenuItemId::none()`), eliminating ABA
/// mis-targeting across menu rebuilds and scope disposal.
#derive(Eq, Hash, Debug)
pub struct MenuItemId {
  priv raw : Int32
}

///|
/// Returns the canonical invalid sentinel `MenuItemId` (`0`).
pub fn MenuItemId::none() -> MenuItemId {
  { raw: 0 }
}

///|
/// Constructs a validated positive 31-bit `MenuItemId`, rejecting `<= 0`.
pub fn MenuItemId::from_raw(raw : Int32) -> MenuItemId? {
  if raw >= 1 {
    Some({ raw, })
  } else {
    None
  }
}

///|
/// Returns the underlying integer value (`0` for `none()`, `>= 1` for valid IDs).
pub fn MenuItemId::raw(self : MenuItemId) -> Int32 {
  self.raw
}

///|
/// Returns `true` iff this identifier is valid (`>= 1`).
pub fn MenuItemId::is_valid(self : MenuItemId) -> Bool {
  self.raw >= 1
}

///|
/// Returns `true` iff this identifier is the invalid sentinel (`0`).
pub fn MenuItemId::is_none(self : MenuItemId) -> Bool {
  self.raw <= 0
}

///|
/// Positive 31-bit command identifier (`>= 1`) dispatched by actionable native menu
/// items (`Action` and `Checkbox`). `0` is the canonical invalid sentinel (`none()`).
#derive(Eq, Hash, Debug)
pub struct MenuCommandId {
  priv raw : Int32
}

///|
/// Returns the canonical invalid sentinel `MenuCommandId` (`0`).
pub fn MenuCommandId::none() -> MenuCommandId {
  { raw: 0 }
}

///|
/// Constructs a validated positive 31-bit `MenuCommandId`, rejecting `<= 0`.
pub fn MenuCommandId::from_raw(raw : Int32) -> MenuCommandId? {
  if raw >= 1 {
    Some({ raw, })
  } else {
    None
  }
}

///|
/// Returns the underlying integer value (`0` for `none()`, `>= 1` for valid IDs).
pub fn MenuCommandId::raw(self : MenuCommandId) -> Int32 {
  self.raw
}

///|
/// Returns `true` iff this command identifier is valid (`>= 1`).
pub fn MenuCommandId::is_valid(self : MenuCommandId) -> Bool {
  self.raw >= 1
}

///|
/// Returns `true` iff this command identifier is the invalid sentinel (`0`).
pub fn MenuCommandId::is_none(self : MenuCommandId) -> Bool {
  self.raw <= 0
}

///|
/// Kind of a declarative native menu node.
#derive(Eq, Hash, Debug)
pub(all) enum MenuItemKind {
  Action
  Checkbox
  Submenu
  Separator
}

///|
/// Returns the stable wire tag (`1..4`) matching `@wire.MENU_ITEM_KIND_*`.
pub fn MenuItemKind::to_tag(self : MenuItemKind) -> Int32 {
  match self {
    Action => @wire.MENU_ITEM_KIND_ACTION
    Checkbox => @wire.MENU_ITEM_KIND_CHECKBOX
    Submenu => @wire.MENU_ITEM_KIND_SUBMENU
    Separator => @wire.MENU_ITEM_KIND_SEPARATOR
  }
}

///|
/// Decodes a wire tag (`1..4`) into `MenuItemKind`, rejecting unknown tags.
pub fn MenuItemKind::from_tag(tag : Int32) -> MenuItemKind? {
  match tag {
    1 => Some(Action)
    2 => Some(Checkbox)
    3 => Some(Submenu)
    4 => Some(Separator)
    _ => None
  }
}

///|
/// Source of a native menu command invocation.
#derive(Eq, Hash, Debug)
pub(all) enum MenuCommandSource {
  Menu
  Accelerator
  Programmatic
}

///|
/// Returns the stable wire tag (`1..3`) matching `@wire.MENU_COMMAND_SOURCE_*`.
pub fn MenuCommandSource::to_tag(self : MenuCommandSource) -> Int32 {
  match self {
    Menu => @wire.MENU_COMMAND_SOURCE_MENU
    Accelerator => @wire.MENU_COMMAND_SOURCE_ACCELERATOR
    Programmatic => @wire.MENU_COMMAND_SOURCE_PROGRAMMATIC
  }
}

///|
/// Decodes a wire tag (`1..3`) into `MenuCommandSource`.
pub fn MenuCommandSource::from_tag(tag : Int32) -> MenuCommandSource? {
  match tag {
    1 => Some(Menu)
    2 => Some(Accelerator)
    3 => Some(Programmatic)
    _ => None
  }
}

///|
/// Declarative registration options for a native menu item.
#derive(Eq, Debug)
pub(all) struct MenuItemOptions {
  kind : MenuItemKind
  title : String
  command_id : MenuCommandId
  shortcut : @focus.ShortcutCombo?
  enabled : Bool
  checked : Bool
  disable_in_modal : Bool
}

///|
/// Constructs declarative options for a standard `Action` menu item.
pub fn MenuItemOptions::action(
  title : String,
  command_id : MenuCommandId,
  shortcut? : @focus.ShortcutCombo,
  enabled? : Bool = true,
  disable_in_modal? : Bool = true,
) -> MenuItemOptions {
  {
    kind: MenuItemKind::Action,
    title,
    command_id,
    shortcut,
    enabled,
    checked: false,
    disable_in_modal,
  }
}

///|
/// Constructs declarative options for a checkable `Checkbox` menu item.
pub fn MenuItemOptions::checkbox(
  title : String,
  command_id : MenuCommandId,
  shortcut? : @focus.ShortcutCombo,
  enabled? : Bool = true,
  checked? : Bool = false,
  disable_in_modal? : Bool = true,
) -> MenuItemOptions {
  {
    kind: MenuItemKind::Checkbox,
    title,
    command_id,
    shortcut,
    enabled,
    checked,
    disable_in_modal,
  }
}

///|
/// Constructs declarative options for a nested `Submenu` container.
pub fn MenuItemOptions::submenu(
  title : String,
  enabled? : Bool = true,
  disable_in_modal? : Bool = false,
) -> MenuItemOptions {
  {
    kind: MenuItemKind::Submenu,
    title,
    command_id: MenuCommandId::none(),
    shortcut: None,
    enabled,
    checked: false,
    disable_in_modal,
  }
}

///|
/// Constructs declarative options for a visual `Separator` item.
pub fn MenuItemOptions::separator() -> MenuItemOptions {
  {
    kind: MenuItemKind::Separator,
    title: "",
    command_id: MenuCommandId::none(),
    shortcut: None,
    enabled: false,
    checked: false,
    disable_in_modal: false,
  }
}

///|
/// Immutable published snapshot of a single menu node emitted in a `MenuPatch`.
#derive(Eq, Debug)
pub(all) struct MenuItemSnapshot {
  id : MenuItemId
  parent_id : MenuItemId
  kind : MenuItemKind
  command_id : MenuCommandId
  enabled : Bool
  checked : Bool
  disable_in_modal : Bool
  effective_enabled : Bool
  shortcut_key_code_tag : Int32
  shortcut_key_arg : Int32
  shortcut_modifiers : Int32
  children : Array[MenuItemId]
  title : String
  shortcut_text : String
}

///|
/// Encodes the snapshot's state flags bitmask matching `@wire.MENU_STATE_*`.
pub fn MenuItemSnapshot::state_flags(self : MenuItemSnapshot) -> Int32 {
  let mut flags : Int32 = 0
  if self.enabled {
    flags = flags | @wire.MENU_STATE_ENABLED
  }
  if self.checked {
    flags = flags | @wire.MENU_STATE_CHECKED
  }
  if self.disable_in_modal {
    flags = flags | @wire.MENU_STATE_DISABLE_IN_MODAL
  }
  if self.effective_enabled {
    flags = flags | @wire.MENU_STATE_EFFECTIVE_ENABLED
  }
  flags
}

///|
/// Converts this snapshot into a `@wire.MenuNodeRecordWire` record.
pub fn MenuItemSnapshot::to_wire(
  self : MenuItemSnapshot,
) -> @wire.MenuNodeRecordWire {
  let child_ids : Array[Int32] = Array(capacity=self.children.length())
  for c in self.children {
    child_ids.push(c.raw)
  }
  {
    item_id: self.id.raw,
    parent_id: self.parent_id.raw,
    kind: self.kind.to_tag(),
    command_id: self.command_id.raw,
    state_flags: self.state_flags(),
    shortcut_key_code_tag: self.shortcut_key_code_tag,
    shortcut_key_arg: self.shortcut_key_arg,
    shortcut_modifiers: self.shortcut_modifiers,
    children: child_ids,
    title: self.title,
    shortcut_text: self.shortcut_text,
  }
}

///|
/// Frame-level incremental native menu diff emitted by `MenuBar::sync`.
#derive(Eq, Debug)
pub(all) struct MenuPatch {
  seq : Int32
  full_reset : Bool
  modal_active : Bool
  modal_changed : Bool
  roots_changed : Bool
  root_ids : Array[MenuItemId]
  removed : Array[MenuItemId]
  upserts : Array[MenuItemSnapshot]
}

///|
/// Returns `true` iff this patch carries no changes and can be skipped by hosts.
pub fn MenuPatch::is_empty(self : MenuPatch) -> Bool {
  !self.full_reset &&
  !self.modal_changed &&
  !self.roots_changed &&
  self.removed.is_empty() &&
  self.upserts.is_empty()
}

///|
/// Converts this incremental `MenuPatch` into a `@wire.MenuUpdateWire` packet.
pub fn MenuPatch::to_wire(self : MenuPatch) -> @wire.MenuUpdateWire {
  let roots : Array[Int32] = Array(capacity=self.root_ids.length())
  for r in self.root_ids {
    roots.push(r.raw)
  }
  let removed_ids : Array[Int32] = Array(capacity=self.removed.length())
  for r in self.removed {
    removed_ids.push(r.raw)
  }
  let upserts : Array[@wire.MenuNodeRecordWire] = Array(
    capacity=self.upserts.length(),
  )
  for u in self.upserts {
    upserts.push(u.to_wire())
  }
  @wire.MenuUpdateWire::new(
    seq=self.seq,
    full_reset=self.full_reset,
    modal_active=self.modal_active,
    root_ids=roots,
    removed_ids~,
    upserts~,
  )
}

///|
/// Retained lifecycle diagnostics snapshot for `MenuBar`.
#derive(Eq, Debug)
pub(all) struct MenuDiagnostics {
  active_items : Int32
  active_commands : Int32
  active_handlers : Int32
  active_child_scopes : Int32
  active_binding_scopes : Int32
  published_items : Int32
  dirty_items : Int32
  pending_removed : Int32
  disposed : Bool
}

///|
/// Returns `true` iff all retained menu items, handlers, scopes, and caches are zero.
pub fn MenuDiagnostics::is_clean(self : MenuDiagnostics) -> Bool {
  self.active_items == 0 &&
  self.active_commands == 0 &&
  self.active_handlers == 0 &&
  self.active_child_scopes == 0 &&
  self.active_binding_scopes == 0 &&
  self.published_items == 0 &&
  self.dirty_items == 0 &&
  self.pending_removed == 0
}

///|
/// Monotonic positive 31-bit non-reused drop target identifier (`>= 1`).
/// `0` is the canonical invalid sentinel (`DropTargetId::none()`).
#derive(Eq, Hash, Debug)
pub struct DropTargetId {
  priv raw : Int32
}

///|
/// Returns the canonical invalid sentinel `DropTargetId` (`0`).
pub fn DropTargetId::none() -> DropTargetId {
  { raw: 0 }
}

///|
/// Constructs a validated positive 31-bit `DropTargetId`, rejecting `<= 0`.
pub fn DropTargetId::from_raw(raw : Int32) -> DropTargetId? {
  if raw >= 1 {
    Some({ raw, })
  } else {
    None
  }
}

///|
/// Returns the underlying integer value (`0` for `none()`, `>= 1` for valid IDs).
pub fn DropTargetId::raw(self : DropTargetId) -> Int32 {
  self.raw
}

///|
/// Returns `true` iff this identifier is valid (`>= 1`).
pub fn DropTargetId::is_valid(self : DropTargetId) -> Bool {
  self.raw >= 1
}

///|
/// Returns `true` iff this identifier is the invalid sentinel (`0`).
pub fn DropTargetId::is_none(self : DropTargetId) -> Bool {
  self.raw <= 0
}

///|
/// Negotiated OS drag-and-drop operation effect returned to native hosts.
#derive(Eq, Hash, Debug)
pub(all) enum DropEffect {
  None
  Copy
  Move
  Link
}

///|
/// Returns the `@wire.DROP_EFFECT_*` bitmask for this effect (`0, 1, 2, 4`).
pub fn DropEffect::to_mask(self : DropEffect) -> Int32 {
  match self {
    None => @wire.DROP_EFFECT_NONE
    Copy => @wire.DROP_EFFECT_COPY
    Move => @wire.DROP_EFFECT_MOVE
    Link => @wire.DROP_EFFECT_LINK
  }
}

///|
/// Decodes a single-bit effect mask (`0, 1, 2, 4`) into `DropEffect`.
pub fn DropEffect::from_mask_single(mask : Int32) -> DropEffect? {
  match mask {
    0 => Some(None)
    1 => Some(Copy)
    2 => Some(Move)
    4 => Some(Link)
    _ => None
  }
}

///|
/// Returns `true` iff this effect is `None` or allowed by `allowed_mask`.
pub fn DropEffect::is_allowed(self : DropEffect, allowed_mask : Int32) -> Bool {
  match self {
    None => true
    _ => (self.to_mask() & allowed_mask) != 0
  }
}

///|
/// Lifecycle phase of a routed drag-and-drop event.
#derive(Eq, Hash, Debug)
pub(all) enum DragPhase {
  Enter
  Over
  Leave
  Drop
}

///|
/// Normalized drag-and-drop payload carrying UTF-16 text and/or normalized local paths.
#derive(Eq, Debug)
pub(all) struct DragPayload {
  data_kind : Int32
  text : String
  paths : Array[String]
}

///|
/// Constructs an empty `DragPayload`.
pub fn DragPayload::empty() -> DragPayload {
  { data_kind: @wire.DRAG_DATA_NONE, text: "", paths: [] }
}

///|
/// Constructs a UTF-16 text `DragPayload`.
pub fn DragPayload::text(text : String) -> DragPayload {
  { data_kind: @wire.DRAG_DATA_TEXT, text, paths: [] }
}

///|
/// Constructs a local file list `DragPayload`, normalizing all paths deterministically.
pub fn DragPayload::files(paths : Array[String]) -> DragPayload {
  {
    data_kind: @wire.DRAG_DATA_FILES,
    text: "",
    paths: normalize_local_paths(paths),
  }
}

///|
/// Constructs a `DragPayload` from raw wire parts, sanitizing `data_kind` and
/// normalizing all paths deterministically.
pub fn DragPayload::new(
  data_kind~ : Int32,
  text~ : String,
  paths~ : Array[String],
) -> DragPayload {
  let clean_kind = data_kind & @wire.DRAG_DATA_VALID_MASK
  let clean_text = if (clean_kind & @wire.DRAG_DATA_TEXT) != 0 {
    text
  } else {
    ""
  }
  let clean_paths = if (clean_kind & @wire.DRAG_DATA_FILES) != 0 {
    normalize_local_paths(paths)
  } else {
    []
  }
  { data_kind: clean_kind, text: clean_text, paths: clean_paths }
}

///|
/// Returns `true` iff this payload advertises UTF-16 text data.
pub fn DragPayload::has_text(self : DragPayload) -> Bool {
  (self.data_kind & @wire.DRAG_DATA_TEXT) != 0
}

///|
/// Returns `true` iff this payload advertises local file path data.
pub fn DragPayload::has_files(self : DragPayload) -> Bool {
  (self.data_kind & @wire.DRAG_DATA_FILES) != 0
}

///|
/// Context delivered to `DropTarget` enter/over/leave/drop handlers.
#derive(Eq, Debug)
pub(all) struct DragEvent {
  phase : DragPhase
  target_id : DropTargetId
  scene_node : @locus.SceneNodeId
  world_pos : @locus.Vec2
  local_pos : @locus.Vec2
  allowed_effects : Int32
  modifiers : Int32
  payload : DragPayload
}

///|
/// Non-reentrant drag-and-drop feedback snapshot queried by native hosts after
/// `DragEnter`/`DragOver`/`DragLeave`/`DragDrop` dispatch.
#derive(Eq, Debug)
pub(all) struct DragFeedback {
  drag_active : Bool
  drop_effect : DropEffect
  active_target_id : DropTargetId
  last_drop_accepted : Bool
  last_drop_effect : DropEffect
  last_drop_target_id : DropTargetId
  last_dropped_text : String
  last_dropped_paths : Array[String]
}

///|
/// Returns an idle, empty `DragFeedback`.
pub fn DragFeedback::idle() -> DragFeedback {
  {
    drag_active: false,
    drop_effect: DropEffect::None,
    active_target_id: DropTargetId::none(),
    last_drop_accepted: false,
    last_drop_effect: DropEffect::None,
    last_drop_target_id: DropTargetId::none(),
    last_dropped_text: "",
    last_dropped_paths: [],
  }
}

///|
/// Retained lifecycle diagnostics snapshot for `DropRouter`.
#derive(Eq, Debug)
pub(all) struct DropDiagnostics {
  active_targets : Int32
  active_child_scopes : Int32
  active_chain_len : Int32
  drag_active : Bool
  disposed : Bool
}

///|
/// Returns `true` iff all retained drop targets, scopes, and active drag chains are zero.
pub fn DropDiagnostics::is_clean(self : DropDiagnostics) -> Bool {
  self.active_targets == 0 &&
  self.active_child_scopes == 0 &&
  self.active_chain_len == 0 &&
  !self.drag_active
}

///|
/// Aggregated shell subsystem diagnostics (`MenuBar` + `DropRouter`).
#derive(Eq, Debug)
pub(all) struct ShellDiagnostics {
  menu : MenuDiagnostics
  drop : DropDiagnostics
  menu_clean : Bool
  drop_clean : Bool
}

///|
/// Builds a `ShellDiagnostics` summary from `MenuDiagnostics` and `DropDiagnostics`.
pub fn ShellDiagnostics::from_parts(
  menu : MenuDiagnostics,
  drop : DropDiagnostics,
) -> ShellDiagnostics {
  let menu_clean = menu.is_clean()
  let drop_clean = drop.is_clean()
  { menu, drop, menu_clean, drop_clean }
}

///|
/// Returns `true` iff both `MenuBar` and `DropRouter` are strictly clean.
pub fn ShellDiagnostics::is_clean(self : ShellDiagnostics) -> Bool {
  self.menu_clean && self.drop_clean
}
