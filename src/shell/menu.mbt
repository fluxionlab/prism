///|
priv enum ScopeAcquire {
  Attached(@delta.OwnerScope)
  Detached
  Rejected
}

///|
priv struct MenuItemEntry {
  id : MenuItemId
  parent_id : MenuItemId
  kind : MenuItemKind
  command_id : MenuCommandId
  mut title : String
  mut shortcut : @focus.ShortcutCombo?
  mut enabled : Bool
  mut checked : Bool
  mut disable_in_modal : Bool
  children : Array[MenuItemId]
  mut scope_id : @delta.ScopeId?
  binding_scope_ids : Array[@delta.ScopeId]
}

///|
fn sort_i32_asc(arr : Array[Int32]) -> Unit {
  let n = arr.length()
  for i = 1; i < n; i = i + 1 {
    let key = arr[i]
    let mut j = i - 1
    while j >= 0 && arr[j] > key {
      arr[j + 1] = arr[j]
      j = j - 1
    }
    arr[j + 1] = key
  }
}

///|
fn remove_menu_id_from_array(
  arr : Array[MenuItemId],
  target : MenuItemId,
) -> Bool {
  let len = arr.length()
  for i = 0; i < len; i = i + 1 {
    if arr[i] == target {
      ignore(arr.remove(i))
      return true
    }
  }
  false
}

///|
fn remove_scope_id_from_array(
  arr : Array[@delta.ScopeId],
  target : @delta.ScopeId,
) -> Bool {
  let len = arr.length()
  for i = 0; i < len; i = i + 1 {
    if arr[i] == target {
      ignore(arr.remove(i))
      return true
    }
  }
  false
}

///|
fn ascii_upper_string(s : String) -> String {
  let buf = StringBuilder()
  for ch in s {
    if ch >= 'a' && ch <= 'z' {
      buf.write_char((ch.to_int() - 32).unsafe_to_char())
    } else {
      buf.write_char(ch)
    }
  }
  buf.to_string()
}

///|
/// Encodes a `@focus.KeyCode` into `(wire_key_code_tag, wire_key_arg, display_key)`.
/// Returns `None` if `KeyCode::Char("")` or out-of-range `KeyCode::F(n)` (`n < 1 || n > 24`).
fn encode_shortcut_key(key : @focus.KeyCode) -> (Int32, Int32, String)? {
  match key.normalize() {
    Char(s) => {
      let mut first_cp : Int32 = -1
      for ch in s {
        first_cp = ch.to_int()
        break
      }
      if first_cp < 0 ||
        first_cp > 0x10FFFF ||
        (first_cp >= 0xD800 && first_cp <= 0xDFFF) {
        None
      } else {
        Some((@wire.KEY_CODE_CHAR, first_cp, ascii_upper_string(s)))
      }
    }
    Tab => Some((@wire.KEY_CODE_TAB, 0, "Tab"))
    Enter => Some((@wire.KEY_CODE_ENTER, 0, "Enter"))
    Escape => Some((@wire.KEY_CODE_ESCAPE, 0, "Esc"))
    Space => Some((@wire.KEY_CODE_SPACE, 0, "Space"))
    Backspace => Some((@wire.KEY_CODE_BACKSPACE, 0, "Backspace"))
    Delete => Some((@wire.KEY_CODE_DELETE, 0, "Delete"))
    ArrowUp => Some((@wire.KEY_CODE_ARROW_UP, 0, "Up"))
    ArrowDown => Some((@wire.KEY_CODE_ARROW_DOWN, 0, "Down"))
    ArrowLeft => Some((@wire.KEY_CODE_ARROW_LEFT, 0, "Left"))
    ArrowRight => Some((@wire.KEY_CODE_ARROW_RIGHT, 0, "Right"))
    Home => Some((@wire.KEY_CODE_HOME, 0, "Home"))
    End => Some((@wire.KEY_CODE_END, 0, "End"))
    PageUp => Some((@wire.KEY_CODE_PAGE_UP, 0, "PageUp"))
    PageDown => Some((@wire.KEY_CODE_PAGE_DOWN, 0, "PageDown"))
    F(n) =>
      if n < 1 || n > 24 {
        None
      } else {
        Some((@wire.KEY_CODE_F, n, "F" + n.to_string()))
      }
    Named(name) => Some((@wire.KEY_CODE_NAMED, 0, name))
  }
}

///|
/// Resolves a `@focus.ShortcutCombo` for `platform` into wire fields
/// `(key_code_tag, key_arg, modifiers_mask, formatted_shortcut_text)`.
pub fn resolve_shortcut_for_platform(
  combo : @focus.ShortcutCombo,
  platform : @focus.PlatformKind,
) -> (Int32, Int32, Int32, String)? {
  let (tag, arg, key_label) = match encode_shortcut_key(combo.key) {
    Some(parts) => parts
    None => return None
  }
  let mods = combo.modifiers
  let eff_meta = match platform {
    MacOS => mods.primary || mods.meta
    Windows => mods.meta
  }
  let eff_ctrl = match platform {
    MacOS => mods.ctrl
    Windows => mods.primary || mods.ctrl
  }
  let eff_alt = mods.alt
  let eff_shift = mods.shift
  let mut mask : Int32 = 0
  if eff_shift {
    mask = mask | @wire.MODIFIER_SHIFT
  }
  if eff_ctrl {
    mask = mask | @wire.MODIFIER_CTRL
  }
  if eff_alt {
    mask = mask | @wire.MODIFIER_ALT
  }
  if eff_meta {
    mask = mask | @wire.MODIFIER_META
  }
  let parts : Array[String] = []
  if eff_ctrl {
    parts.push("Ctrl")
  }
  if eff_alt {
    match platform {
      MacOS => parts.push("Option")
      Windows => parts.push("Alt")
    }
  }
  if eff_shift {
    parts.push("Shift")
  }
  if eff_meta {
    match platform {
      MacOS => parts.push("Cmd")
      Windows => parts.push("Win")
    }
  }
  parts.push(key_label)
  let buf = StringBuilder()
  for i = 0; i < parts.length(); i = i + 1 {
    if i > 0 {
      buf.write_char('+')
    }
    buf.write_string(parts[i])
  }
  Some((tag, arg, mask, buf.to_string()))
}

///|
/// Declarative reactive native menu bar with `O(|Δ_menu|)` incremental diffing,
/// ancestor/modal `effective_enabled` propagation, platform shortcut resolution,
/// disabled command interception, and `@delta.OwnerScope` automatic cleanup.
pub struct MenuBar {
  priv rt : @delta.Runtime
  priv default_scheduler : &@delta.Scheduler?
  priv mut next_item_id : Int32
  priv mut next_command_id : Int32
  priv mut seq : Int32
  priv roots : Array[MenuItemId]
  priv items : Map[Int32, MenuItemEntry]
  priv command_to_item : Map[Int32, MenuItemId]
  priv handlers : Map[Int32, () -> Unit]
  priv published : Map[Int32, MenuItemSnapshot]
  priv mut published_roots : Array[MenuItemId]
  priv mut published_modal_active : Bool
  priv mut published_platform : @focus.PlatformKind?
  priv dirty_items : Map[Int32, Unit]
  priv pending_removed : Map[Int32, Unit]
  priv mut needs_full_reset : Bool
  priv mut active_child_scopes : Int32
  priv mut active_binding_scopes : Int32
  priv mut last_patch : MenuPatch?
  priv mut disposed : Bool
}

///|
/// Creates a new empty `MenuBar` attached to `@delta.Runtime`.
pub fn MenuBar::new(
  rt : @delta.Runtime,
  scheduler? : &@delta.Scheduler,
) -> MenuBar {
  {
    rt,
    default_scheduler: scheduler,
    next_item_id: 1,
    next_command_id: 1,
    seq: 0,
    roots: [],
    items: Map([]),
    command_to_item: Map([]),
    handlers: Map([]),
    published: Map([]),
    published_roots: [],
    published_modal_active: false,
    published_platform: None,
    dirty_items: Map([]),
    pending_removed: Map([]),
    needs_full_reset: true,
    active_child_scopes: 0,
    active_binding_scopes: 0,
    last_patch: None,
    disposed: false,
  }
}

///|
/// Allocates a fresh positive 31-bit `MenuCommandId` guaranteed unused in this `MenuBar`.
pub fn MenuBar::allocate_command_id(self : MenuBar) -> MenuCommandId {
  let mut candidate = self.next_command_id
  while self.command_to_item.contains(candidate) {
    candidate = candidate + 1
  }
  self.next_command_id = candidate + 1
  { raw: candidate }
}

///|
/// Returns `true` when `dispose()` has been called.
pub fn MenuBar::is_disposed(self : MenuBar) -> Bool {
  self.disposed
}

///|
/// Returns `true` iff `id` is currently registered and alive.
pub fn MenuBar::is_alive(self : MenuBar, id : MenuItemId) -> Bool {
  !self.disposed && id.is_valid() && self.items.contains(id.raw)
}

///|
/// Returns the number of live menu items across all levels.
pub fn MenuBar::item_count(self : MenuBar) -> Int32 {
  self.items.length()
}

///|
/// Returns a defensive copy of the top-level root menu item IDs in display order.
pub fn MenuBar::root_ids(self : MenuBar) -> Array[MenuItemId] {
  self.roots.copy()
}

///|
/// Returns the current sequence number of the last non-empty published patch.
pub fn MenuBar::seq(self : MenuBar) -> Int32 {
  self.seq
}

///|
/// Returns the last patch emitted by `sync()`, if any.
pub fn MenuBar::last_patch(self : MenuBar) -> MenuPatch? {
  self.last_patch
}

///|
/// Returns the published snapshot of `id` as of the most recent `sync()`.
pub fn MenuBar::published_snapshot(
  self : MenuBar,
  id : MenuItemId,
) -> MenuItemSnapshot? {
  self.published.get(id.raw)
}

///|
/// Looks up the live `MenuItemId` bound to `command_id`, if any.
pub fn MenuBar::find_by_command(
  self : MenuBar,
  command_id : MenuCommandId,
) -> MenuItemId? {
  if self.disposed || !command_id.is_valid() {
    None
  } else {
    self.command_to_item.get(command_id.raw)
  }
}

///|
/// Forces the next `sync()` to emit a `full_reset` patch containing all alive items.
pub fn MenuBar::request_full_reset(self : MenuBar) -> Unit {
  if !self.disposed {
    self.needs_full_reset = true
  }
}

///|
fn MenuBar::acquire_child_scope(
  self : MenuBar,
  scope : @delta.OwnerScope?,
) -> ScopeAcquire {
  match scope {
    Some(owner) =>
      match self.rt.try_create_child_scope(owner~) {
        Some(cs) => ScopeAcquire::Attached(cs)
        None => ScopeAcquire::Rejected
      }
    None => ScopeAcquire::Detached
  }
}

///|
fn MenuBar::mark_dirty(self : MenuBar, id : MenuItemId) -> Unit {
  if !self.disposed && id.is_valid() && self.items.contains(id.raw) {
    self.dirty_items[id.raw] = ()
  }
}

///|
fn MenuBar::mark_subtree_dirty(self : MenuBar, id : MenuItemId) -> Unit {
  if self.disposed || !id.is_valid() {
    return
  }
  let stack : Array[MenuItemId] = [id]
  while !stack.is_empty() {
    let cur = stack.pop().unwrap()
    match self.items.get(cur.raw) {
      Some(entry) => {
        self.dirty_items[cur.raw] = ()
        for child in entry.children {
          stack.push(child)
        }
      }
      None => ()
    }
  }
}

///|
/// Single authoritative effective-enabled predicate: returns `true` iff `id` is
/// alive, not a `Separator`, intrinsically enabled, not modal-disabled when
/// `modal_active == true`, and every ancestor submenu up to root is also
/// effectively enabled.
pub fn MenuBar::is_effectively_enabled(
  self : MenuBar,
  id : MenuItemId,
  modal_active? : Bool = false,
) -> Bool {
  if !self.is_alive(id) {
    return false
  }
  let mut cur = id
  let mut steps : Int32 = 0
  let max_steps = self.items.length() + 1
  while cur.is_valid() && steps <= max_steps {
    match self.items.get(cur.raw) {
      None => return false
      Some(entry) => {
        if entry.kind == MenuItemKind::Separator {
          return false
        }
        if !entry.enabled {
          return false
        }
        if modal_active && entry.disable_in_modal {
          return false
        }
        cur = entry.parent_id
        steps = steps + 1
      }
    }
  }
  steps <= max_steps
}

///|
/// Returns `true` iff `command_id` resolves to an alive actionable menu item
/// whose `is_effectively_enabled(modal_active~)` is `true`.
pub fn MenuBar::can_invoke_command(
  self : MenuBar,
  command_id : MenuCommandId,
  modal_active? : Bool = false,
) -> Bool {
  match self.find_by_command(command_id) {
    None => false
    Some(id) =>
      match self.items.get(id.raw) {
        None => false
        Some(entry) =>
          (entry.kind == MenuItemKind::Action ||
            entry.kind == MenuItemKind::Checkbox) &&
          self.is_effectively_enabled(id, modal_active~)
      }
  }
}

///|
/// Registers a new declarative menu item (top-level if `parent` is omitted, or
/// nested inside a `Submenu`). Returns `MenuItemId::none()` on invalid parent,
/// duplicate/invalid `command_id`, invalid shortcut, or dead/foreign/`DISPOSING` scope.
pub fn MenuBar::add_item(
  self : MenuBar,
  options : MenuItemOptions,
  parent? : MenuItemId,
  index? : Int32,
  on_command? : () -> Unit,
  scope? : @delta.OwnerScope,
) -> MenuItemId {
  if self.disposed {
    return MenuItemId::none()
  }
  let parent_id = match parent {
    Some(p) => {
      match self.items.get(p.raw) {
        Some(pe) if pe.kind == MenuItemKind::Submenu => p
        _ => return MenuItemId::none()
      }
    }
    None => MenuItemId::none()
  }
  match options.kind {
    Action | Checkbox => {
      if !options.command_id.is_valid() {
        return MenuItemId::none()
      }
      if self.command_to_item.contains(options.command_id.raw) {
        return MenuItemId::none()
      }
      match options.shortcut {
        Some(combo) =>
          if resolve_shortcut_for_platform(combo, @focus.PlatformKind::MacOS)
            is None {
            return MenuItemId::none()
          }
        None => ()
      }
    }
    Submenu | Separator => {
      if options.command_id.is_valid() {
        return MenuItemId::none()
      }
      if options.shortcut is Some(_) {
        return MenuItemId::none()
      }
    }
  }
  let child_scope : @delta.OwnerScope? = match self.acquire_child_scope(scope) {
    Attached(cs) => Some(cs)
    Detached => None
    Rejected => return MenuItemId::none()
  }
  let id : MenuItemId = { raw: self.next_item_id }
  self.next_item_id = self.next_item_id + 1
  let scope_id = match child_scope {
    Some(cs) => Some(cs.id())
    None => None
  }
  let enabled = match options.kind {
    Separator => false
    _ => options.enabled
  }
  let checked = match options.kind {
    Checkbox => options.checked
    _ => false
  }
  let disable_in_modal = match options.kind {
    Separator => false
    _ => options.disable_in_modal
  }
  let title = match options.kind {
    Separator => ""
    _ => options.title
  }
  let entry : MenuItemEntry = {
    id,
    parent_id,
    kind: options.kind,
    command_id: options.command_id,
    title,
    shortcut: options.shortcut,
    enabled,
    checked,
    disable_in_modal,
    children: [],
    scope_id,
    binding_scope_ids: [],
  }
  self.items[id.raw] = entry
  if options.command_id.is_valid() {
    self.command_to_item[options.command_id.raw] = id
    if options.command_id.raw >= self.next_command_id {
      self.next_command_id = options.command_id.raw + 1
    }
  }
  match on_command {
    Some(cb) =>
      if options.kind == MenuItemKind::Action ||
        options.kind == MenuItemKind::Checkbox {
        self.handlers[id.raw] = cb
      }
    None => ()
  }
  if parent_id.is_valid() {
    match self.items.get(parent_id.raw) {
      Some(pe) =>
        match index {
          Some(idx) if idx >= 0 && idx < pe.children.length() =>
            pe.children.insert(idx, id)
          _ => pe.children.push(id)
        }
      None => ()
    }
    self.mark_dirty(parent_id)
  } else {
    match index {
      Some(idx) if idx >= 0 && idx < self.roots.length() =>
        self.roots.insert(idx, id)
      _ => self.roots.push(id)
    }
  }
  self.mark_dirty(id)
  match child_scope {
    Some(cs) => {
      self.active_child_scopes = self.active_child_scopes + 1
      cs.on_cleanup(() => {
        if !self.disposed && self.active_child_scopes > 0 {
          self.active_child_scopes = self.active_child_scopes - 1
        }
        ignore(self.remove_item_internal(id, true))
      })
    }
    None => ()
  }
  id
}

///|
/// Convenience helper to add a `Submenu` container item.
pub fn MenuBar::add_submenu(
  self : MenuBar,
  title : String,
  parent? : MenuItemId,
  index? : Int32,
  enabled? : Bool = true,
  disable_in_modal? : Bool = false,
  scope? : @delta.OwnerScope,
) -> MenuItemId {
  self.add_item(
    MenuItemOptions::submenu(title, enabled~, disable_in_modal~),
    parent?,
    index?,
    scope?,
  )
}

///|
/// Convenience helper to add a standard `Action` menu item.
pub fn MenuBar::add_action(
  self : MenuBar,
  title : String,
  command_id : MenuCommandId,
  parent? : MenuItemId,
  index? : Int32,
  shortcut? : @focus.ShortcutCombo,
  enabled? : Bool = true,
  disable_in_modal? : Bool = true,
  on_command? : () -> Unit,
  scope? : @delta.OwnerScope,
) -> MenuItemId {
  self.add_item(
    MenuItemOptions::action(
      title,
      command_id,
      shortcut?,
      enabled~,
      disable_in_modal~,
    ),
    parent?,
    index?,
    on_command?,
    scope?,
  )
}

///|
/// Convenience helper to add a checkable `Checkbox` menu item.
pub fn MenuBar::add_checkbox(
  self : MenuBar,
  title : String,
  command_id : MenuCommandId,
  parent? : MenuItemId,
  index? : Int32,
  shortcut? : @focus.ShortcutCombo,
  enabled? : Bool = true,
  checked? : Bool = false,
  disable_in_modal? : Bool = true,
  on_command? : () -> Unit,
  scope? : @delta.OwnerScope,
) -> MenuItemId {
  self.add_item(
    MenuItemOptions::checkbox(
      title,
      command_id,
      shortcut?,
      enabled~,
      checked~,
      disable_in_modal~,
    ),
    parent?,
    index?,
    on_command?,
    scope?,
  )
}

///|
/// Convenience helper to add a visual `Separator` item.
pub fn MenuBar::add_separator(
  self : MenuBar,
  parent? : MenuItemId,
  index? : Int32,
  scope? : @delta.OwnerScope,
) -> MenuItemId {
  self.add_item(MenuItemOptions::separator(), parent?, index?, scope?)
}

///|
fn MenuBar::remove_item_internal(
  self : MenuBar,
  id : MenuItemId,
  from_cleanup : Bool,
) -> Bool {
  if self.disposed {
    return false
  }
  let entry = match self.items.get(id.raw) {
    Some(e) => e
    None => return false
  }
  // Remove from parent or roots list first
  if entry.parent_id.is_valid() {
    match self.items.get(entry.parent_id.raw) {
      Some(pe) => {
        ignore(remove_menu_id_from_array(pe.children, id))
        self.mark_dirty(entry.parent_id)
      }
      None => ()
    }
  } else {
    ignore(remove_menu_id_from_array(self.roots, id))
  }
  // Collect entire subtree iteratively
  let subtree : Array[MenuItemEntry] = []
  let stack : Array[MenuItemId] = [id]
  while !stack.is_empty() {
    let cur = stack.pop().unwrap()
    match self.items.get(cur.raw) {
      Some(ce) => {
        subtree.push(ce)
        for child in ce.children {
          stack.push(child)
        }
      }
      None => ()
    }
  }
  let scopes_to_dispose : Array[@delta.ScopeId] = []
  for node in subtree {
    self.items.remove(node.id.raw)
    if node.command_id.is_valid() {
      self.command_to_item.remove(node.command_id.raw)
    }
    self.handlers.remove(node.id.raw)
    self.dirty_items.remove(node.id.raw)
    self.pending_removed[node.id.raw] = ()
    let bscopes = node.binding_scope_ids.copy()
    node.binding_scope_ids.clear()
    node.binding_scope_ids.shrink_to_fit()
    for bsid in bscopes {
      scopes_to_dispose.push(bsid)
    }
    match node.scope_id {
      Some(sid) => {
        node.scope_id = None
        if !(node.id == id && from_cleanup) {
          scopes_to_dispose.push(sid)
        }
      }
      None => ()
    }
  }
  for sid in scopes_to_dispose {
    if self.rt.is_scope_alive(sid) {
      self.rt.dispose_scope(sid)
    }
  }
  true
}

///|
/// Removes `id` and any descendants under it, disposing all owned scopes and
/// reactive bindings cleanly.
pub fn MenuBar::remove_item(self : MenuBar, id : MenuItemId) -> Bool {
  self.remove_item_internal(id, false)
}

///|
/// Removes all menu items (for menu bar rebuilds), disposing all owned scopes
/// and bindings while keeping `MenuBar` usable for subsequent registrations.
pub fn MenuBar::clear(self : MenuBar) -> Unit {
  if self.disposed {
    return
  }
  let roots_copy = self.roots.copy()
  for r in roots_copy {
    ignore(self.remove_item_internal(r, false))
  }
  self.needs_full_reset = true
}

///|
/// Updates the display title of a non-separator menu item.
pub fn MenuBar::set_title(
  self : MenuBar,
  id : MenuItemId,
  title : String,
) -> Bool {
  match self.items.get(id.raw) {
    None => false
    Some(entry) => {
      if entry.kind == MenuItemKind::Separator {
        return false
      }
      if entry.title != title {
        entry.title = title
        self.mark_dirty(id)
      }
      true
    }
  }
}

///|
/// Updates the intrinsic `enabled` flag of a non-separator menu item, propagating
/// dirty state to all descendants when `id` is a `Submenu`.
pub fn MenuBar::set_enabled(
  self : MenuBar,
  id : MenuItemId,
  enabled : Bool,
) -> Bool {
  match self.items.get(id.raw) {
    None => false
    Some(entry) => {
      if entry.kind == MenuItemKind::Separator {
        return false
      }
      if entry.enabled != enabled {
        entry.enabled = enabled
        self.mark_subtree_dirty(id)
      }
      true
    }
  }
}

///|
/// Updates the `checked` state of a `Checkbox` menu item.
pub fn MenuBar::set_checked(
  self : MenuBar,
  id : MenuItemId,
  checked : Bool,
) -> Bool {
  match self.items.get(id.raw) {
    None => false
    Some(entry) => {
      if entry.kind != MenuItemKind::Checkbox {
        return false
      }
      if entry.checked != checked {
        entry.checked = checked
        self.mark_dirty(id)
      }
      true
    }
  }
}

///|
/// Updates the `disable_in_modal` policy of a non-separator menu item, propagating
/// dirty state to descendants when `id` is a `Submenu`.
pub fn MenuBar::set_disable_in_modal(
  self : MenuBar,
  id : MenuItemId,
  disable_in_modal : Bool,
) -> Bool {
  match self.items.get(id.raw) {
    None => false
    Some(entry) => {
      if entry.kind == MenuItemKind::Separator {
        return false
      }
      if entry.disable_in_modal != disable_in_modal {
        entry.disable_in_modal = disable_in_modal
        self.mark_subtree_dirty(id)
      }
      true
    }
  }
}

///|
/// Updates or clears the platform-aware keyboard shortcut on an `Action` or `Checkbox`.
pub fn MenuBar::set_shortcut(
  self : MenuBar,
  id : MenuItemId,
  shortcut : @focus.ShortcutCombo?,
) -> Bool {
  match self.items.get(id.raw) {
    None => false
    Some(entry) => {
      if entry.kind != MenuItemKind::Action &&
        entry.kind != MenuItemKind::Checkbox {
        return false
      }
      match shortcut {
        Some(combo) =>
          if resolve_shortcut_for_platform(combo, @focus.PlatformKind::MacOS)
            is None {
            return false
          }
        None => ()
      }
      if entry.shortcut != shortcut {
        entry.shortcut = shortcut
        self.mark_dirty(id)
      }
      true
    }
  }
}

///|
/// Installs or removes the command handler callback on an `Action` or `Checkbox`.
pub fn MenuBar::set_on_command(
  self : MenuBar,
  id : MenuItemId,
  handler : (() -> Unit)?,
) -> Bool {
  match self.items.get(id.raw) {
    None => false
    Some(entry) => {
      if entry.kind != MenuItemKind::Action &&
        entry.kind != MenuItemKind::Checkbox {
        return false
      }
      match handler {
        Some(cb) => self.handlers[id.raw] = cb
        None => self.handlers.remove(id.raw)
      }
      true
    }
  }
}

///|
fn MenuBar::attach_reactive_binding(
  self : MenuBar,
  id : MenuItemId,
  scope : @delta.OwnerScope?,
  scheduler : &@delta.Scheduler?,
  run_effect : () -> Unit,
) -> Bool {
  if !self.is_alive(id) {
    return false
  }
  let binding_scope = match scope {
    Some(owner) =>
      match self.rt.try_create_child_scope(owner~) {
        Some(cs) => cs
        None => return false
      }
    None => self.rt.create_scope()
  }
  let bsid = binding_scope.id()
  match self.items.get(id.raw) {
    Some(entry) => entry.binding_scope_ids.push(bsid)
    None => {
      binding_scope.dispose()
      return false
    }
  }
  self.active_binding_scopes = self.active_binding_scopes + 1
  binding_scope.on_cleanup(() => {
    if self.active_binding_scopes > 0 {
      self.active_binding_scopes = self.active_binding_scopes - 1
    }
    match self.items.get(id.raw) {
      Some(entry) => ignore(remove_scope_id_from_array(entry.binding_scope_ids, bsid))
      None => ()
    }
  })
  let eff_scheduler = match scheduler {
    Some(s) => Some(s)
    None => self.default_scheduler
  }
  binding_scope.with_scope(() => {
    match eff_scheduler {
      Some(s) =>
        ignore(
          @delta.autorun_with_options(self.rt, scheduler=s, _ctx => run_effect()),
        )
      None => ignore(@delta.autorun(self.rt, () => run_effect()))
    }
  })
  true
}

///|
/// Reactively binds `enabled` of `id` to `reader`, automatically unsubscribing
/// when `scope` or `id` is disposed.
pub fn MenuBar::bind_enabled(
  self : MenuBar,
  id : MenuItemId,
  reader : () -> Bool,
  scope? : @delta.OwnerScope,
  scheduler? : &@delta.Scheduler,
) -> Bool {
  match self.items.get(id.raw) {
    None => return false
    Some(entry) =>
      if entry.kind == MenuItemKind::Separator {
        return false
      }
  }
  self.attach_reactive_binding(id, scope, scheduler, () => {
    ignore(self.set_enabled(id, reader()))
  })
}

///|
/// Reactively binds `checked` of a `Checkbox` item `id` to `reader`, automatically
/// unsubscribing when `scope` or `id` is disposed.
pub fn MenuBar::bind_checked(
  self : MenuBar,
  id : MenuItemId,
  reader : () -> Bool,
  scope? : @delta.OwnerScope,
  scheduler? : &@delta.Scheduler,
) -> Bool {
  match self.items.get(id.raw) {
    None => return false
    Some(entry) =>
      if entry.kind != MenuItemKind::Checkbox {
        return false
      }
  }
  self.attach_reactive_binding(id, scope, scheduler, () => {
    ignore(self.set_checked(id, reader()))
  })
}

///|
/// Reactively binds `title` of a non-separator item `id` to `reader`, automatically
/// unsubscribing when `scope` or `id` is disposed.
pub fn MenuBar::bind_title(
  self : MenuBar,
  id : MenuItemId,
  reader : () -> String,
  scope? : @delta.OwnerScope,
  scheduler? : &@delta.Scheduler,
) -> Bool {
  match self.items.get(id.raw) {
    None => return false
    Some(entry) =>
      if entry.kind == MenuItemKind::Separator {
        return false
      }
  }
  self.attach_reactive_binding(id, scope, scheduler, () => {
    ignore(self.set_title(id, reader()))
  })
}

///|
/// Dispatches `command_id` strictly gated by liveness and `effective_enabled`
/// (including modal policy and disabled-ancestor propagation). Disabled, missing,
/// or modal-blocked items are reliably intercepted with zero side effects.
pub fn MenuBar::dispatch_command(
  self : MenuBar,
  command_id : MenuCommandId,
  modal_active? : Bool = false,
  source? : MenuCommandSource = MenuCommandSource::Menu,
) -> Bool {
  ignore(source)
  if !self.can_invoke_command(command_id, modal_active~) {
    return false
  }
  match self.find_by_command(command_id) {
    None => false
    Some(id) =>
      match self.handlers.get(id.raw) {
        Some(cb) => {
          cb()
          true
        }
        None => false
      }
  }
}

///|
/// Finds the first effectively enabled command whose platform shortcut matches
/// `event` in deterministic pre-order traversal. Disabled or modal-blocked items
/// are never returned.
pub fn MenuBar::match_shortcut(
  self : MenuBar,
  platform : @focus.PlatformKind,
  event : @focus.KeyEvent,
  modal_active? : Bool = false,
) -> MenuCommandId? {
  if self.disposed || !event.is_down_or_repeat() {
    return None
  }
  let stack : Array[MenuItemId] = []
  let mut ri = self.roots.length() - 1
  while ri >= 0 {
    stack.push(self.roots[ri])
    ri = ri - 1
  }
  while !stack.is_empty() {
    let cur = stack.pop().unwrap()
    match self.items.get(cur.raw) {
      Some(entry) => {
        match entry.shortcut {
          Some(combo) =>
            if entry.command_id.is_valid() &&
              combo.matches(platform, event) &&
              self.is_effectively_enabled(cur, modal_active~) {
              return Some(entry.command_id)
            }
          None => ()
        }
        let mut ci = entry.children.length() - 1
        while ci >= 0 {
          stack.push(entry.children[ci])
          ci = ci - 1
        }
      }
      None => ()
    }
  }
  None
}

///|
/// Matches `event` against registered platform shortcuts and dispatches the
/// command if and only if the matched item is effectively enabled.
pub fn MenuBar::dispatch_shortcut(
  self : MenuBar,
  platform : @focus.PlatformKind,
  event : @focus.KeyEvent,
  modal_active? : Bool = false,
) -> Bool {
  match self.match_shortcut(platform, event, modal_active~) {
    Some(cmd) =>
      self.dispatch_command(
        cmd,
        modal_active~,
        source=MenuCommandSource::Accelerator,
      )
    None => false
  }
}

///|
fn MenuBar::build_snapshot(
  self : MenuBar,
  entry : MenuItemEntry,
  platform : @focus.PlatformKind,
  modal_active : Bool,
) -> MenuItemSnapshot {
  let effective_enabled = self.is_effectively_enabled(entry.id, modal_active~)
  let (key_tag, key_arg, key_mods, shortcut_text) = match entry.shortcut {
    Some(combo) =>
      match resolve_shortcut_for_platform(combo, platform) {
        Some(parts) => parts
        None => (@wire.MENU_SHORTCUT_KEY_NONE, 0, 0, "")
      }
    None => (@wire.MENU_SHORTCUT_KEY_NONE, 0, 0, "")
  }
  {
    id: entry.id,
    parent_id: entry.parent_id,
    kind: entry.kind,
    command_id: entry.command_id,
    enabled: entry.enabled,
    checked: entry.checked,
    disable_in_modal: entry.disable_in_modal,
    effective_enabled,
    shortcut_key_code_tag: key_tag,
    shortcut_key_arg: key_arg,
    shortcut_modifiers: key_mods,
    children: entry.children.copy(),
    title: entry.title,
    shortcut_text,
  }
}

///|
/// Synchronizes menu state for `platform` and `modal_active`, emitting an
/// `O(|Δ_menu|)` incremental `MenuPatch` (empty when nothing changed).
pub fn MenuBar::sync(
  self : MenuBar,
  platform? : @focus.PlatformKind = @focus.PlatformKind::MacOS,
  modal_active? : Bool = false,
) -> MenuPatch {
  if self.disposed {
    let empty : MenuPatch = {
      seq: self.seq,
      full_reset: false,
      modal_active: false,
      modal_changed: false,
      roots_changed: false,
      root_ids: [],
      removed: [],
      upserts: [],
    }
    self.last_patch = Some(empty)
    return empty
  }
  let modal_changed = modal_active != self.published_modal_active
  let platform_changed = match self.published_platform {
    Some(prev_p) => prev_p != platform
    None => true
  }
  if modal_changed && !self.needs_full_reset {
    let modal_affected : Array[MenuItemId] = []
    for _, entry in self.items {
      if entry.disable_in_modal {
        modal_affected.push(entry.id)
      }
    }
    for mid in modal_affected {
      self.mark_subtree_dirty(mid)
    }
  }
  if platform_changed && !self.needs_full_reset {
    for raw_id, entry in self.items {
      if entry.shortcut is Some(_) {
        self.dirty_items[raw_id] = ()
      }
    }
  }
  let roots_changed = self.roots != self.published_roots
  if self.needs_full_reset {
    self.needs_full_reset = false
    self.pending_removed.clear()
    self.dirty_items.clear()
    self.published.clear()
    let all_ids : Array[Int32] = []
    for raw_id, _ in self.items {
      all_ids.push(raw_id)
    }
    sort_i32_asc(all_ids)
    let upserts : Array[MenuItemSnapshot] = Array(capacity=all_ids.length())
    for raw_id in all_ids {
      match self.items.get(raw_id) {
        Some(entry) => {
          let snap = self.build_snapshot(entry, platform, modal_active)
          self.published[raw_id] = snap
          upserts.push(snap)
        }
        None => ()
      }
    }
    self.published_roots = self.roots.copy()
    self.published_modal_active = modal_active
    self.published_platform = Some(platform)
    self.seq = self.seq + 1
    let patch : MenuPatch = {
      seq: self.seq,
      full_reset: true,
      modal_active,
      modal_changed,
      roots_changed,
      root_ids: self.roots.copy(),
      removed: [],
      upserts,
    }
    self.last_patch = Some(patch)
    return patch
  }
  let removed_raw : Array[Int32] = []
  for raw_id, _ in self.pending_removed {
    if self.published.contains(raw_id) {
      removed_raw.push(raw_id)
    }
  }
  self.pending_removed.clear()
  sort_i32_asc(removed_raw)
  let removed : Array[MenuItemId] = Array(capacity=removed_raw.length())
  for raw_id in removed_raw {
    self.published.remove(raw_id)
    removed.push({ raw: raw_id })
  }
  let dirty_raw : Array[Int32] = []
  for raw_id, _ in self.dirty_items {
    if self.items.contains(raw_id) {
      dirty_raw.push(raw_id)
    }
  }
  self.dirty_items.clear()
  sort_i32_asc(dirty_raw)
  let upserts : Array[MenuItemSnapshot] = []
  for raw_id in dirty_raw {
    match self.items.get(raw_id) {
      Some(entry) => {
        let snap = self.build_snapshot(entry, platform, modal_active)
        let changed = match self.published.get(raw_id) {
          None => true
          Some(old_snap) => old_snap != snap
        }
        if changed {
          self.published[raw_id] = snap
          upserts.push(snap)
        }
      }
      None => ()
    }
  }
  self.published_roots = self.roots.copy()
  self.published_modal_active = modal_active
  self.published_platform = Some(platform)
  let has_changes = !upserts.is_empty() ||
    !removed.is_empty() ||
    modal_changed ||
    roots_changed
  if has_changes {
    self.seq = self.seq + 1
  }
  let patch : MenuPatch = {
    seq: self.seq,
    full_reset: false,
    modal_active,
    modal_changed,
    roots_changed,
    root_ids: self.roots.copy(),
    removed,
    upserts,
  }
  self.last_patch = Some(patch)
  patch
}

///|
/// Returns retained lifecycle diagnostics for `MenuBar`.
pub fn MenuBar::diagnostics(self : MenuBar) -> MenuDiagnostics {
  {
    active_items: self.items.length(),
    active_commands: self.command_to_item.length(),
    active_handlers: self.handlers.length(),
    active_child_scopes: self.active_child_scopes,
    active_binding_scopes: self.active_binding_scopes,
    published_items: self.published.length(),
    dirty_items: self.dirty_items.length(),
    pending_removed: self.pending_removed.length(),
    disposed: self.disposed,
  }
}

///|
/// Disposes `MenuBar`, cleaning up all owned scopes, reactive bindings, items,
/// handlers, and caches so `diagnostics().is_clean() == true`.
pub fn MenuBar::dispose(self : MenuBar) -> Unit {
  if self.disposed {
    return
  }
  let scopes_to_dispose : Array[@delta.ScopeId] = []
  for _, entry in self.items {
    for bsid in entry.binding_scope_ids {
      scopes_to_dispose.push(bsid)
    }
    entry.binding_scope_ids.clear()
    entry.binding_scope_ids.shrink_to_fit()
    match entry.scope_id {
      Some(sid) => {
        entry.scope_id = None
        scopes_to_dispose.push(sid)
      }
      None => ()
    }
  }
  self.disposed = true
  self.roots.clear()
  self.roots.shrink_to_fit()
  self.items.clear()
  self.command_to_item.clear()
  self.handlers.clear()
  self.published.clear()
  self.published_roots.clear()
  self.published_roots.shrink_to_fit()
  self.dirty_items.clear()
  self.pending_removed.clear()
  self.needs_full_reset = false
  self.active_child_scopes = 0
  self.active_binding_scopes = 0
  self.last_patch = None
  for sid in scopes_to_dispose {
    if self.rt.is_scope_alive(sid) {
      self.rt.dispose_scope(sid)
    }
  }
}
