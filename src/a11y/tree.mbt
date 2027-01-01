///|
priv enum ScopeAcquire {
  Attached(@delta.OwnerScope)
  Detached
  Rejected
}

///|
priv struct A11yNodeEntry {
  id : A11yNodeId
  mut parent_id : A11yNodeId
  role : A11yRole
  mut name : String
  mut value : String
  mut identifier : String
  mut state_flags : Int32
  mut action_mask : Int32
  mut selection_start : Int32
  mut selection_end : Int32
  mut row_count : Int32
  mut row_index : Int32
  mut col_count : Int32
  mut col_index : Int32
  mut tree_level : Int32
  mut scene_node : @locus.SceneNodeId?
  mut focus_node : @focus.FocusId?
  mut bounds : @locus.Rect
  children : Array[A11yNodeId]
  mut scope_id : @delta.ScopeId?
}

///|
fn is_finite_double(v : Double) -> Bool {
  !v.is_nan() && !v.is_inf()
}

///|
fn sanitize_rect(r : @locus.Rect) -> @locus.Rect {
  let x = r.x()
  let y = r.y()
  let w = r.width()
  let h = r.height()
  if !is_finite_double(x) ||
    !is_finite_double(y) ||
    !is_finite_double(w) ||
    !is_finite_double(h) {
    @locus.Rect::empty()
  } else {
    let cw = if w < 0.0 { 0.0 } else { w }
    let ch = if h < 0.0 { 0.0 } else { h }
    @locus.Rect::new(x, y, cw, ch)
  }
}

///|
fn rect_approx_eq(a : @locus.Rect, b : @locus.Rect) -> Bool {
  (a.x() - b.x()).abs() <= 1.0e-6 &&
  (a.y() - b.y()).abs() <= 1.0e-6 &&
  (a.width() - b.width()).abs() <= 1.0e-6 &&
  (a.height() - b.height()).abs() <= 1.0e-6
}

///|
fn snapshot_approx_eq(a : A11yNodeSnapshot, b : A11yNodeSnapshot) -> Bool {
  a.id == b.id &&
  a.parent_id == b.parent_id &&
  a.role == b.role &&
  a.state_flags == b.state_flags &&
  a.action_mask == b.action_mask &&
  a.selection_start == b.selection_start &&
  a.selection_end == b.selection_end &&
  a.row_count == b.row_count &&
  a.row_index == b.row_index &&
  a.col_count == b.col_count &&
  a.col_index == b.col_index &&
  a.tree_level == b.tree_level &&
  a.children == b.children &&
  a.name == b.name &&
  a.value == b.value &&
  a.identifier == b.identifier &&
  rect_approx_eq(a.bounds, b.bounds)
}

///|
fn compute_scene_world_bounds(
  scene : @locus.SceneGraph,
  sid : @locus.SceneNodeId,
) -> @locus.Rect {
  match scene.rect(sid) {
    Some(local_r) =>
      match
        scene.local_to_world_rect(
          sid,
          @locus.Rect::new(0.0, 0.0, local_r.width(), local_r.height()),
        ) {
        Some(world_r) => sanitize_rect(world_r)
        None => @locus.Rect::empty()
      }
    None => @locus.Rect::empty()
  }
}

///|
fn clamp_non_negative(v : Int32) -> Int32 {
  if v < 0 {
    0
  } else {
    v
  }
}

///|
fn clamp_index_or_unset(v : Int32) -> Int32 {
  if v < -1 {
    -1
  } else {
    v
  }
}

///|
fn clamp_selection(offset : Int32, value_utf16_len : Int32) -> Int32 {
  if offset < 0 {
    0
  } else if offset > value_utf16_len {
    value_utf16_len
  } else {
    offset
  }
}

///|
fn remove_id_from_array(arr : Array[A11yNodeId], target : A11yNodeId) -> Bool {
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
/// Retained incremental accessibility tree synchronized with `@locus.SceneGraph`
/// world coordinates, `@focus.FocusManager` focus & modal traps, and `@delta.OwnerScope`
/// automatic cleanup.
pub struct A11yTree {
  priv rt : @delta.Runtime
  priv mut root_id : A11yNodeId
  priv mut next_id : Int32
  priv mut seq : Int32
  priv nodes : Map[Int32, A11yNodeEntry]
  priv action_handlers : Map[Int32, (A11yAction) -> Bool]
  priv focus_to_a11y : Map[@focus.FocusId, A11yNodeId]
  priv scene_linked_nodes : Map[Int32, @locus.SceneNodeId]
  priv modal_stack : Array[A11yNodeId]
  priv mut trap_modal_root : A11yNodeId?
  priv mut published_modal_root : A11yNodeId?
  priv mut manual_focused_id : A11yNodeId
  priv mut published_focused_id : A11yNodeId
  priv published : Map[Int32, A11yNodeSnapshot]
  priv dirty_nodes : Map[Int32, Unit]
  priv pending_removed : Map[Int32, Unit]
  priv mut needs_full_reset : Bool
  priv mut active_child_scopes : Int32
  priv focus_notifications : Array[A11yFocusNotification]
  priv mut last_patch : A11yPatch?
  priv mut disposed : Bool
}

///|
/// Creates a new `A11yTree` with a root `Window` node (`id = 1`).
pub fn A11yTree::new(
  rt : @delta.Runtime,
  name? : String = "Window",
  bounds? : @locus.Rect = @locus.Rect::empty(),
) -> A11yTree {
  let root_id : A11yNodeId = { raw: 1 }
  let root_entry : A11yNodeEntry = {
    id: root_id,
    parent_id: A11yNodeId::none(),
    role: A11yRole::Window,
    name,
    value: "",
    identifier: "",
    state_flags: 0,
    action_mask: 0,
    selection_start: 0,
    selection_end: 0,
    row_count: 0,
    row_index: -1,
    col_count: 0,
    col_index: -1,
    tree_level: -1,
    scene_node: None,
    focus_node: None,
    bounds: sanitize_rect(bounds),
    children: [],
    scope_id: None,
  }
  let nodes : Map[Int32, A11yNodeEntry] = Map([])
  nodes[root_id.raw] = root_entry
  let dirty_nodes : Map[Int32, Unit] = Map([])
  dirty_nodes[root_id.raw] = ()
  {
    rt,
    root_id,
    next_id: 2,
    seq: 0,
    nodes,
    action_handlers: Map([]),
    focus_to_a11y: Map([]),
    scene_linked_nodes: Map([]),
    modal_stack: [],
    trap_modal_root: None,
    published_modal_root: None,
    manual_focused_id: A11yNodeId::none(),
    published_focused_id: A11yNodeId::none(),
    published: Map([]),
    dirty_nodes,
    pending_removed: Map([]),
    needs_full_reset: true,
    active_child_scopes: 0,
    focus_notifications: [],
    last_patch: None,
    disposed: false,
  }
}

///|
/// Returns the root `Window` node identifier (or `A11yNodeId::none()` once disposed).
pub fn A11yTree::root_id(self : A11yTree) -> A11yNodeId {
  self.root_id
}

///|
/// Returns `true` when `dispose()` has been called.
pub fn A11yTree::is_disposed(self : A11yTree) -> Bool {
  self.disposed
}

///|
/// Returns `true` iff `id` is currently registered and alive in this tree.
pub fn A11yTree::is_alive(self : A11yTree, id : A11yNodeId) -> Bool {
  !self.disposed && id.is_valid() && self.nodes.contains(id.raw)
}

///|
/// Returns total number of live nodes (including root `Window`).
pub fn A11yTree::node_count(self : A11yTree) -> Int32 {
  self.nodes.length()
}

///|
/// Returns the current sequence number of the last non-empty published patch.
pub fn A11yTree::seq(self : A11yTree) -> Int32 {
  self.seq
}

///|
/// Returns the last non-empty or empty patch emitted by `sync()`, if any.
pub fn A11yTree::last_patch(self : A11yTree) -> A11yPatch? {
  self.last_patch
}

///|
/// Returns the currently focused published accessibility node (`none()` if unfocused).
pub fn A11yTree::focused_id(self : A11yTree) -> A11yNodeId {
  self.published_focused_id
}

///|
/// Returns the currently active modal root, if any.
pub fn A11yTree::active_modal_root(self : A11yTree) -> A11yNodeId? {
  self.resolve_active_modal(None)
}

///|
/// Returns a copy of ordered focus change notifications recorded by `sync()`.
pub fn A11yTree::focus_notifications(
  self : A11yTree,
) -> Array[A11yFocusNotification] {
  self.focus_notifications.copy()
}

///|
/// Drains and returns all recorded focus change notifications in order.
pub fn A11yTree::drain_focus_notifications(
  self : A11yTree,
) -> Array[A11yFocusNotification] {
  let out = self.focus_notifications.copy()
  self.focus_notifications.clear()
  self.focus_notifications.shrink_to_fit()
  out
}

///|
fn A11yTree::record_focus_notification(
  self : A11yTree,
  notif : A11yFocusNotification,
) -> Unit {
  let max_cap = A11Y_MAX_FOCUS_NOTIFICATIONS
  if max_cap <= 0 {
    return
  }
  while self.focus_notifications.length() >= max_cap {
    ignore(self.focus_notifications.remove(0))
  }
  self.focus_notifications.push(notif)
}

///|
/// Returns the published snapshot of `id` as of the most recent `sync()`.
pub fn A11yTree::published_snapshot(
  self : A11yTree,
  id : A11yNodeId,
) -> A11yNodeSnapshot? {
  self.published.get(id.raw)
}

///|
/// Looks up the live accessibility node linked to `focus_id`, if any.
pub fn A11yTree::find_by_focus_node(
  self : A11yTree,
  focus_id : @focus.FocusId,
) -> A11yNodeId? {
  self.focus_to_a11y.get(focus_id)
}

///|
/// Returns the valid `@locus.SceneNodeId` linked to live accessibility node `id`,
/// or `None` if the tree is disposed, `id` is invalid/unregistered, or no valid
/// scene node is linked.
pub fn A11yTree::scene_node(
  self : A11yTree,
  id : A11yNodeId,
) -> @locus.SceneNodeId? {
  if self.disposed || !id.is_valid() {
    return None
  }
  match self.nodes.get(id.raw) {
    Some(entry) =>
      match entry.scene_node {
        Some(sn) if sn.is_valid() => Some(sn)
        _ => None
      }
    None => None
  }
}

///|
/// Forces the next `sync()` to emit a `full_reset` patch containing all alive nodes.
pub fn A11yTree::request_full_reset(self : A11yTree) -> Unit {
  if !self.disposed {
    self.needs_full_reset = true
  }
}

///|
/// Sets manual focus (used when `sync()` is invoked without a `@focus.FocusManager`).
pub fn A11yTree::set_focused(self : A11yTree, id : A11yNodeId?) -> Bool {
  if self.disposed {
    return false
  }
  match id {
    None => {
      self.manual_focused_id = A11yNodeId::none()
      true
    }
    Some(target) =>
      if self.is_alive(target) {
        self.manual_focused_id = target
        true
      } else {
        false
      }
  }
}

///|
fn A11yTree::acquire_child_scope(
  self : A11yTree,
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
fn A11yTree::mark_dirty(self : A11yTree, id : A11yNodeId) -> Unit {
  if !self.disposed && id.is_valid() && self.nodes.contains(id.raw) {
    self.dirty_nodes[id.raw] = ()
  }
}

///|
fn A11yTree::is_node_visible_for_modal(
  self : A11yTree,
  id : A11yNodeId,
) -> Bool {
  if !id.is_valid() || id == self.root_id {
    return false
  }
  match self.nodes.get(id.raw) {
    None => false
    Some(entry) => (entry.state_flags & A11Y_STATE_HIDDEN) == 0
  }
}

///|
fn A11yTree::resolve_active_modal(
  self : A11yTree,
  focus : @focus.FocusManager?,
) -> A11yNodeId? {
  if self.disposed {
    return None
  }
  match focus {
    Some(fm) =>
      match fm.active_domain_root() {
        Some(domain_fid) =>
          match self.focus_to_a11y.get(domain_fid) {
            Some(aid) => if self.is_node_visible_for_modal(aid) {
              return Some(aid)
            }
            None => ()
          }
        None => ()
      }
    None =>
      match self.trap_modal_root {
        Some(aid) => if self.is_node_visible_for_modal(aid) {
          return Some(aid)
        }
        None => ()
      }
  }
  let mut i = self.modal_stack.length() - 1
  while i >= 0 {
    let aid = self.modal_stack[i]
    if self.is_node_visible_for_modal(aid) {
      return Some(aid)
    }
    i = i - 1
  }
  None
}

///|
fn A11yTree::is_descendant_or_self_without_hidden(
  self : A11yTree,
  node_id : A11yNodeId,
  ancestor_id : A11yNodeId,
) -> Bool {
  let mut cur = node_id
  let mut steps : Int32 = 0
  let max_steps = self.nodes.length() + 1
  while cur.is_valid() && steps <= max_steps {
    match self.nodes.get(cur.raw) {
      None => return false
      Some(entry) => {
        if (entry.state_flags & A11Y_STATE_HIDDEN) != 0 {
          return false
        }
        if cur == ancestor_id {
          return true
        }
        cur = entry.parent_id
        steps = steps + 1
      }
    }
  }
  false
}

///|
/// Single authoritative exposure predicate: returns `true` iff `id` is alive,
/// not hidden (nor under a hidden ancestor), and not occluded behind an active modal.
pub fn A11yTree::is_exposed(
  self : A11yTree,
  id : A11yNodeId,
  focus? : @focus.FocusManager,
) -> Bool {
  if !self.is_alive(id) {
    return false
  }
  let modal = self.resolve_active_modal(focus)
  match modal {
    Some(modal_id) =>
      if id == self.root_id {
        true
      } else {
        self.is_descendant_or_self_without_hidden(id, modal_id)
      }
    None => self.is_descendant_or_self_without_hidden(id, self.root_id)
  }
}

///|
/// Returns the effective readable children of `id`, accounting for active modal
/// isolation on `root_id` and `A11Y_STATE_HIDDEN` filtering.
pub fn A11yTree::effective_children(
  self : A11yTree,
  id : A11yNodeId,
  focus? : @focus.FocusManager,
) -> Array[A11yNodeId] {
  if !self.is_alive(id) {
    return []
  }
  let modal = self.resolve_active_modal(focus)
  if id == self.root_id {
    match modal {
      Some(modal_id) => return [modal_id]
      None => ()
    }
  }
  match self.nodes.get(id.raw) {
    None => []
    Some(entry) => {
      let out : Array[A11yNodeId] = []
      for child_id in entry.children {
        match self.nodes.get(child_id.raw) {
          Some(ce) =>
            if (ce.state_flags & A11Y_STATE_HIDDEN) == 0 {
              out.push(child_id)
            }
          None => ()
        }
      }
      out
    }
  }
}

///|
/// Returns all currently exposed node IDs in deterministic pre-order starting from `root_id`.
pub fn A11yTree::exposed_nodes(
  self : A11yTree,
  focus? : @focus.FocusManager,
) -> Array[A11yNodeId] {
  if self.disposed || !self.root_id.is_valid() {
    return []
  }
  let out : Array[A11yNodeId] = []
  let stack : Array[A11yNodeId] = [self.root_id]
  while !stack.is_empty() {
    let cur = stack.pop().unwrap()
    out.push(cur)
    let kids = self.effective_children(cur, focus?)
    let mut i = kids.length() - 1
    while i >= 0 {
      stack.push(kids[i])
      i = i - 1
    }
  }
  out
}

///|
/// Returns the number of currently exposed accessibility nodes reachable from `root_id`.
pub fn A11yTree::exposed_node_count(
  self : A11yTree,
  focus? : @focus.FocusManager,
) -> Int32 {
  self.exposed_nodes(focus?).length()
}

///|
/// Registers a new accessibility node under `parent` (defaults to `root_id`).
/// Returns `A11yNodeId::none()` if disposed, parent is invalid/dead, or `scope`
/// is dead/foreign/`DISPOSING` (without leaking state or scopes).
pub fn A11yTree::register_node(
  self : A11yTree,
  options : A11yNodeOptions,
  parent? : A11yNodeId,
  index? : Int32,
  on_action? : (A11yAction) -> Bool,
  scope? : @delta.OwnerScope,
) -> A11yNodeId {
  if self.disposed {
    return A11yNodeId::none()
  }
  let target_parent = match parent {
    Some(p) => p
    None => self.root_id
  }
  if !self.is_alive(target_parent) {
    return A11yNodeId::none()
  }
  let child_scope : @delta.OwnerScope? = match self.acquire_child_scope(scope) {
    Attached(cs) => Some(cs)
    Detached => None
    Rejected => return A11yNodeId::none()
  }
  let id : A11yNodeId = { raw: self.next_id }
  self.next_id = self.next_id + 1
  let mut state_flags = options.state_flags &
    (A11Y_STATE_VALID_MASK & A11Y_STATE_FOCUSED.lnot())
  let is_modal = options.is_modal || (state_flags & A11Y_STATE_MODAL) != 0
  if is_modal {
    state_flags = state_flags | A11Y_STATE_MODAL
  }
  if options.secure {
    state_flags = state_flags | A11Y_STATE_SECURE
  }
  let scope_id = match child_scope {
    Some(cs) => Some(cs.id())
    None => None
  }
  let entry : A11yNodeEntry = {
    id,
    parent_id: target_parent,
    role: options.role,
    name: options.name,
    value: options.value,
    identifier: options.identifier,
    state_flags,
    action_mask: options.action_mask & A11Y_ACTION_MASK_VALID,
    selection_start: clamp_non_negative(options.selection_start),
    selection_end: clamp_non_negative(options.selection_end),
    row_count: clamp_non_negative(options.row_count),
    row_index: clamp_index_or_unset(options.row_index),
    col_count: clamp_non_negative(options.col_count),
    col_index: clamp_index_or_unset(options.col_index),
    tree_level: clamp_index_or_unset(options.tree_level),
    scene_node: options.scene_node,
    focus_node: options.focus_node,
    bounds: sanitize_rect(options.bounds),
    children: [],
    scope_id,
  }
  self.nodes[id.raw] = entry
  match self.nodes.get(target_parent.raw) {
    Some(pe) =>
      match index {
        Some(idx) if idx >= 0 && idx < pe.children.length() =>
          pe.children.insert(idx, id)
        _ => pe.children.push(id)
      }
    None => ()
  }
  match options.scene_node {
    Some(sid) => self.scene_linked_nodes[id.raw] = sid
    None => ()
  }
  match options.focus_node {
    Some(fid) => {
      match self.focus_to_a11y.get(fid) {
        Some(prev_aid) =>
          match self.nodes.get(prev_aid.raw) {
            Some(prev_entry) => prev_entry.focus_node = None
            None => ()
          }
        None => ()
      }
      self.focus_to_a11y[fid] = id
    }
    None => ()
  }
  match on_action {
    Some(cb) => self.action_handlers[id.raw] = cb
    None => ()
  }
  if is_modal {
    self.modal_stack.push(id)
    self.mark_dirty(self.root_id)
  }
  self.mark_dirty(id)
  self.mark_dirty(target_parent)
  match child_scope {
    Some(cs) => {
      self.active_child_scopes = self.active_child_scopes + 1
      cs.on_cleanup(() => ignore(self.unregister_node_internal(id, true)))
    }
    None => ()
  }
  id
}

///|
fn A11yTree::collect_subtree(
  self : A11yTree,
  root : A11yNodeId,
  out : Array[A11yNodeId],
) -> Unit {
  match self.nodes.get(root.raw) {
    None => ()
    Some(entry) => {
      for child_id in entry.children {
        self.collect_subtree(child_id, out)
      }
      out.push(root)
    }
  }
}

///|
fn A11yTree::unregister_node_internal(
  self : A11yTree,
  id : A11yNodeId,
  from_scope_cleanup : Bool,
) -> Bool {
  if self.disposed || !id.is_valid() || id == self.root_id {
    return false
  }
  let parent_id = match self.nodes.get(id.raw) {
    None => return false
    Some(entry) => entry.parent_id
  }
  // Detach root of removed subtree from its surviving parent.
  match self.nodes.get(parent_id.raw) {
    Some(pe) => {
      if remove_id_from_array(pe.children, id) {
        self.mark_dirty(parent_id)
      }
    }
    None => ()
  }
  let subtree : Array[A11yNodeId] = []
  self.collect_subtree(id, subtree)
  let scopes_to_dispose : Array[@delta.ScopeId] = []
  let mut modal_affected = false
  for nid in subtree {
    match self.nodes.get(nid.raw) {
      None => ()
      Some(entry) => {
        match entry.scope_id {
          Some(sid) => {
            entry.scope_id = None
            self.active_child_scopes = self.active_child_scopes - 1
            if !(from_scope_cleanup && nid == id) {
              scopes_to_dispose.push(sid)
            }
          }
          None => ()
        }
        match entry.focus_node {
          Some(fid) => {
            match self.focus_to_a11y.get(fid) {
              Some(mapped) if mapped == nid => self.focus_to_a11y.remove(fid)
              _ => ()
            }
            entry.focus_node = None
          }
          None => ()
        }
        self.scene_linked_nodes.remove(nid.raw)
        self.action_handlers.remove(nid.raw)
        self.dirty_nodes.remove(nid.raw)
        if remove_id_from_array(self.modal_stack, nid) {
          modal_affected = true
        }
        match self.trap_modal_root {
          Some(tm) if tm == nid => {
            self.trap_modal_root = None
            modal_affected = true
          }
          _ => ()
        }
        if self.manual_focused_id == nid {
          self.manual_focused_id = A11yNodeId::none()
        }
        self.nodes.remove(nid.raw)
        if self.published.contains(nid.raw) {
          self.pending_removed[nid.raw] = ()
        }
      }
    }
  }
  if modal_affected {
    self.mark_dirty(self.root_id)
  }
  for sid in scopes_to_dispose {
    if self.rt.is_scope_alive(sid) {
      self.rt.dispose_scope(sid)
    }
  }
  true
}

///|
/// Unregisters `id` and all its descendants, detaching from parent and scheduling
/// removal for any previously published nodes. Cannot unregister `root_id` directly.
pub fn A11yTree::unregister_node(self : A11yTree, id : A11yNodeId) -> Bool {
  self.unregister_node_internal(id, false)
}

///|
/// Moves `id` under `new_parent` (rejecting cycles and attempts to move `root_id`).
pub fn A11yTree::reparent_node(
  self : A11yTree,
  id : A11yNodeId,
  new_parent : A11yNodeId,
  index? : Int32,
) -> Bool {
  if !self.is_alive(id) || !self.is_alive(new_parent) || id == self.root_id {
    return false
  }
  // Reject cycles: new_parent cannot be id or a descendant of id.
  let mut cur = new_parent
  let mut steps : Int32 = 0
  let max_steps = self.nodes.length() + 1
  while cur.is_valid() && steps <= max_steps {
    if cur == id {
      return false
    }
    match self.nodes.get(cur.raw) {
      Some(e) => cur = e.parent_id
      None => break
    }
    steps = steps + 1
  }
  let old_parent = match self.nodes.get(id.raw) {
    Some(e) => e.parent_id
    None => return false
  }
  match self.nodes.get(old_parent.raw) {
    Some(ope) => ignore(remove_id_from_array(ope.children, id))
    None => ()
  }
  match self.nodes.get(new_parent.raw) {
    Some(npe) =>
      match index {
        Some(idx) if idx >= 0 && idx < npe.children.length() =>
          npe.children.insert(idx, id)
        _ => npe.children.push(id)
      }
    None => return false
  }
  match self.nodes.get(id.raw) {
    Some(e) => e.parent_id = new_parent
    None => ()
  }
  self.mark_dirty(old_parent)
  self.mark_dirty(new_parent)
  self.mark_dirty(id)
  true
}

///|
/// Returns a copy of `id`'s raw direct child accessibility node ids in tree order
/// (empty array if `id` is not alive).
pub fn A11yTree::children(
  self : A11yTree,
  id : A11yNodeId,
) -> Array[A11yNodeId] {
  match self.nodes.get(id.raw) {
    Some(entry) => entry.children.copy()
    None => []
  }
}

///|
/// Reorders the children of `parent` to match `ordered_children` (must be an exact
/// permutation of `parent`'s current children). Only marks `parent` dirty when order changes.
pub fn A11yTree::reorder_children(
  self : A11yTree,
  parent : A11yNodeId,
  ordered_children : Array[A11yNodeId],
) -> Bool {
  match self.nodes.get(parent.raw) {
    None => false
    Some(pe) => {
      if ordered_children.length() != pe.children.length() {
        return false
      }
      let seen : Map[Int32, Unit] = Map([])
      for cid in ordered_children {
        if seen.contains(cid.raw) {
          return false
        }
        match self.nodes.get(cid.raw) {
          Some(ce) if ce.parent_id == parent => seen[cid.raw] = ()
          _ => return false
        }
      }
      if pe.children == ordered_children {
        return true
      }
      pe.children.clear()
      for cid in ordered_children {
        pe.children.push(cid)
      }
      self.mark_dirty(parent)
      true
    }
  }
}

///|
/// Updates a node's accessible name (`O(1)` dirty marking only on actual change).
pub fn A11yTree::set_name(
  self : A11yTree,
  id : A11yNodeId,
  name : String,
) -> Bool {
  match self.nodes.get(id.raw) {
    None => false
    Some(entry) => {
      if entry.name != name {
        entry.name = name
        self.mark_dirty(id)
      }
      true
    }
  }
}

///|
/// Updates a node's accessible value (`O(1)` dirty marking only on actual change).
pub fn A11yTree::set_value(
  self : A11yTree,
  id : A11yNodeId,
  value : String,
) -> Bool {
  match self.nodes.get(id.raw) {
    None => false
    Some(entry) => {
      if entry.value != value {
        entry.value = value
        self.mark_dirty(id)
      }
      true
    }
  }
}

///|
/// Updates a node's stable accessibility identifier (`O(1)` dirty marking only on actual change).
pub fn A11yTree::set_identifier(
  self : A11yTree,
  id : A11yNodeId,
  identifier : String,
) -> Bool {
  match self.nodes.get(id.raw) {
    None => false
    Some(entry) => {
      if entry.identifier != identifier {
        entry.identifier = identifier
        self.mark_dirty(id)
      }
      true
    }
  }
}

///|
/// Updates UTF-16 selection anchor and caret (`selection_end`) offsets (`O(1)` dirty marking).
pub fn A11yTree::set_selection(
  self : A11yTree,
  id : A11yNodeId,
  selection_start : Int32,
  selection_end : Int32,
) -> Bool {
  match self.nodes.get(id.raw) {
    None => false
    Some(entry) => {
      let s = clamp_non_negative(selection_start)
      let e = clamp_non_negative(selection_end)
      if entry.selection_start != s || entry.selection_end != e {
        entry.selection_start = s
        entry.selection_end = e
        self.mark_dirty(id)
      }
      true
    }
  }
}

///|
/// Updates non-focused state flags on `id`, synchronizing modal stack and parent
/// exposure when `A11Y_STATE_MODAL` or `A11Y_STATE_HIDDEN` toggles.
pub fn A11yTree::set_state_flags(
  self : A11yTree,
  id : A11yNodeId,
  flags : Int32,
) -> Bool {
  match self.nodes.get(id.raw) {
    None => false
    Some(entry) => {
      let masked = flags & (A11Y_STATE_VALID_MASK & A11Y_STATE_FOCUSED.lnot())
      if entry.state_flags == masked {
        return true
      }
      let old_flags = entry.state_flags
      entry.state_flags = masked
      let old_modal = (old_flags & A11Y_STATE_MODAL) != 0
      let new_modal = (masked & A11Y_STATE_MODAL) != 0
      if old_modal != new_modal && id != self.root_id {
        if new_modal {
          ignore(remove_id_from_array(self.modal_stack, id))
          self.modal_stack.push(id)
        } else {
          ignore(remove_id_from_array(self.modal_stack, id))
        }
        self.mark_dirty(self.root_id)
      }
      let old_hidden = (old_flags & A11Y_STATE_HIDDEN) != 0
      let new_hidden = (masked & A11Y_STATE_HIDDEN) != 0
      if old_hidden != new_hidden {
        if entry.parent_id.is_valid() {
          self.mark_dirty(entry.parent_id)
        }
        if new_modal || old_modal {
          self.mark_dirty(self.root_id)
        }
      }
      self.mark_dirty(id)
      true
    }
  }
}

///|
/// Toggles a single non-focused state bit (`A11Y_STATE_*`) on `id`.
pub fn A11yTree::set_state_flag(
  self : A11yTree,
  id : A11yNodeId,
  flag : Int32,
  enabled : Bool,
) -> Bool {
  match self.nodes.get(id.raw) {
    None => false
    Some(entry) => {
      let clean_flag = flag &
        (A11Y_STATE_VALID_MASK & A11Y_STATE_FOCUSED.lnot())
      let next = if enabled {
        entry.state_flags | clean_flag
      } else {
        entry.state_flags & clean_flag.lnot()
      }
      self.set_state_flags(id, next)
    }
  }
}

///|
pub fn A11yTree::set_checked(
  self : A11yTree,
  id : A11yNodeId,
  checked : Bool,
) -> Bool {
  self.set_state_flag(id, A11Y_STATE_CHECKED, checked)
}

///|
pub fn A11yTree::set_expanded(
  self : A11yTree,
  id : A11yNodeId,
  expanded : Bool,
) -> Bool {
  self.set_state_flag(id, A11Y_STATE_EXPANDED, expanded)
}

///|
pub fn A11yTree::set_expandable(
  self : A11yTree,
  id : A11yNodeId,
  expandable : Bool,
) -> Bool {
  self.set_state_flag(id, A11Y_STATE_EXPANDABLE, expandable)
}

///|
pub fn A11yTree::set_disabled(
  self : A11yTree,
  id : A11yNodeId,
  disabled : Bool,
) -> Bool {
  self.set_state_flag(id, A11Y_STATE_DISABLED, disabled)
}

///|
pub fn A11yTree::set_hidden(
  self : A11yTree,
  id : A11yNodeId,
  hidden : Bool,
) -> Bool {
  self.set_state_flag(id, A11Y_STATE_HIDDEN, hidden)
}

///|
pub fn A11yTree::set_modal(
  self : A11yTree,
  id : A11yNodeId,
  is_modal : Bool,
) -> Bool {
  if id == self.root_id {
    return false
  }
  self.set_state_flag(id, A11Y_STATE_MODAL, is_modal)
}

///|
pub fn A11yTree::set_secure(
  self : A11yTree,
  id : A11yNodeId,
  secure : Bool,
) -> Bool {
  self.set_state_flag(id, A11Y_STATE_SECURE, secure)
}

///|
/// Updates supported assistive action capability bitmask on `id`.
pub fn A11yTree::set_action_mask(
  self : A11yTree,
  id : A11yNodeId,
  action_mask : Int32,
) -> Bool {
  match self.nodes.get(id.raw) {
    None => false
    Some(entry) => {
      let masked = action_mask & A11Y_ACTION_MASK_VALID
      if entry.action_mask != masked {
        entry.action_mask = masked
        self.mark_dirty(id)
      }
      true
    }
  }
}

///|
/// Installs or removes the assistive action handler callback for `id`.
pub fn A11yTree::set_on_action(
  self : A11yTree,
  id : A11yNodeId,
  handler : ((A11yAction) -> Bool)?,
) -> Bool {
  if !self.is_alive(id) {
    return false
  }
  match handler {
    Some(cb) => self.action_handlers[id.raw] = cb
    None => self.action_handlers.remove(id.raw)
  }
  true
}

///|
/// Updates container logical row/column scale and item index/tree-level metadata.
pub fn A11yTree::set_table_metrics(
  self : A11yTree,
  id : A11yNodeId,
  row_count? : Int32,
  row_index? : Int32,
  col_count? : Int32,
  col_index? : Int32,
  tree_level? : Int32,
) -> Bool {
  match self.nodes.get(id.raw) {
    None => false
    Some(entry) => {
      let mut changed = false
      match row_count {
        Some(v) => {
          let cv = clamp_non_negative(v)
          if entry.row_count != cv {
            entry.row_count = cv
            changed = true
          }
        }
        None => ()
      }
      match row_index {
        Some(v) => {
          let cv = clamp_index_or_unset(v)
          if entry.row_index != cv {
            entry.row_index = cv
            changed = true
          }
        }
        None => ()
      }
      match col_count {
        Some(v) => {
          let cv = clamp_non_negative(v)
          if entry.col_count != cv {
            entry.col_count = cv
            changed = true
          }
        }
        None => ()
      }
      match col_index {
        Some(v) => {
          let cv = clamp_index_or_unset(v)
          if entry.col_index != cv {
            entry.col_index = cv
            changed = true
          }
        }
        None => ()
      }
      match tree_level {
        Some(v) => {
          let cv = clamp_index_or_unset(v)
          if entry.tree_level != cv {
            entry.tree_level = cv
            changed = true
          }
        }
        None => ()
      }
      if changed {
        self.mark_dirty(id)
      }
      true
    }
  }
}

///|
/// Sets explicit window-local bounds (for logical nodes not backed by a scene node).
pub fn A11yTree::set_bounds(
  self : A11yTree,
  id : A11yNodeId,
  bounds : @locus.Rect,
) -> Bool {
  match self.nodes.get(id.raw) {
    None => false
    Some(entry) => {
      let clean = sanitize_rect(bounds)
      if !rect_approx_eq(entry.bounds, clean) {
        entry.bounds = clean
        self.mark_dirty(id)
      }
      true
    }
  }
}

///|
/// Links or unlinks a `@locus.SceneNodeId` for dynamic `local_to_world_rect` tracking.
pub fn A11yTree::set_scene_node(
  self : A11yTree,
  id : A11yNodeId,
  scene_node : @locus.SceneNodeId?,
) -> Bool {
  match self.nodes.get(id.raw) {
    None => false
    Some(entry) => {
      if entry.scene_node != scene_node {
        entry.scene_node = scene_node
        match scene_node {
          Some(sid) => self.scene_linked_nodes[id.raw] = sid
          None => self.scene_linked_nodes.remove(id.raw)
        }
        self.mark_dirty(id)
      }
      true
    }
  }
}

///|
/// Links or unlinks a `@focus.FocusId` for automatic focus & modal-trap synchronization.
pub fn A11yTree::set_focus_node(
  self : A11yTree,
  id : A11yNodeId,
  focus_node : @focus.FocusId?,
) -> Bool {
  match self.nodes.get(id.raw) {
    None => false
    Some(entry) => {
      if entry.focus_node == focus_node {
        return true
      }
      match entry.focus_node {
        Some(old_fid) =>
          match self.focus_to_a11y.get(old_fid) {
            Some(mapped) if mapped == id => self.focus_to_a11y.remove(old_fid)
            _ => ()
          }
        None => ()
      }
      entry.focus_node = focus_node
      match focus_node {
        Some(new_fid) => {
          match self.focus_to_a11y.get(new_fid) {
            Some(prev_aid) =>
              match self.nodes.get(prev_aid.raw) {
                Some(prev_entry) => prev_entry.focus_node = None
                None => ()
              }
            None => ()
          }
          self.focus_to_a11y[new_fid] = id
        }
        None => ()
      }
      self.mark_dirty(id)
      true
    }
  }
}

///|
/// Dispatches an assistive action to `id`, enforcing exposure (rejecting hidden and
/// modal-occluded background nodes), enabled state, and declared capability mask.
pub fn A11yTree::dispatch_action(
  self : A11yTree,
  id : A11yNodeId,
  action : A11yAction,
  focus? : @focus.FocusManager,
) -> Bool {
  if !self.is_exposed(id, focus?) {
    return false
  }
  let entry = match self.nodes.get(id.raw) {
    Some(e) => e
    None => return false
  }
  if (entry.state_flags & A11Y_STATE_DISABLED) != 0 {
    return false
  }
  let needed_bit = action.kind().to_mask_bit()
  if (entry.action_mask & needed_bit) == 0 {
    return false
  }
  match self.action_handlers.get(id.raw) {
    Some(handler) => handler(action)
    None =>
      match (action, focus, entry.focus_node) {
        (Focus, Some(fm), Some(fid)) => fm.focus(fid)
        _ => false
      }
  }
}

///|
fn A11yTree::build_snapshot(
  self : A11yTree,
  entry : A11yNodeEntry,
  active_modal : A11yNodeId?,
  focused_id : A11yNodeId,
  focus : @focus.FocusManager?,
) -> A11yNodeSnapshot {
  let effective_parent_id = match active_modal {
    Some(modal_id) if entry.id == modal_id => self.root_id
    _ => entry.parent_id
  }
  let mut eff_state = entry.state_flags & A11Y_STATE_FOCUSED.lnot()
  if entry.id == focused_id {
    eff_state = eff_state | A11Y_STATE_FOCUSED
  }
  match active_modal {
    Some(modal_id) if entry.id == modal_id =>
      eff_state = eff_state | A11Y_STATE_MODAL
    _ => ()
  }
  let value_len = entry.value.length()
  let sel_start = clamp_selection(entry.selection_start, value_len)
  let sel_end = clamp_selection(entry.selection_end, value_len)
  let children = self.effective_children(entry.id, focus?)
  {
    id: entry.id,
    parent_id: effective_parent_id,
    role: entry.role,
    state_flags: eff_state,
    action_mask: entry.action_mask,
    selection_start: sel_start,
    selection_end: sel_end,
    row_count: entry.row_count,
    row_index: entry.row_index,
    col_count: entry.col_count,
    col_index: entry.col_index,
    tree_level: entry.tree_level,
    children,
    name: entry.name,
    value: entry.value,
    identifier: entry.identifier,
    bounds: entry.bounds,
  }
}

///|
/// Synchronizes accessibility state against optional `@locus.SceneGraph` and
/// `@focus.FocusManager`, emitting an `O(|Δ_a11y|)` incremental `A11yPatch`.
///
/// Only refreshes `local_to_world_rect` across `scene_linked_nodes` when
/// `geometry_changed == true` (or on initial/full-reset sync); otherwise touches
/// strictly `dirty_nodes`.
pub fn A11yTree::sync(
  self : A11yTree,
  scene? : @locus.SceneGraph,
  focus? : @focus.FocusManager,
  geometry_changed? : Bool = false,
) -> A11yPatch {
  if self.disposed {
    let empty : A11yPatch = {
      seq: self.seq,
      root_id: A11yNodeId::none(),
      focused_id: A11yNodeId::none(),
      active_modal_id: A11yNodeId::none(),
      full_reset: false,
      focus_changed: false,
      modal_changed: false,
      upserts: [],
      removed: [],
    }
    self.last_patch = Some(empty)
    return empty
  }
  // 1. Reconcile active modal root from FocusManager trap or explicit modal stack.
  match focus {
    Some(fm) =>
      self.trap_modal_root = match fm.active_domain_root() {
        Some(domain_fid) =>
          match self.focus_to_a11y.get(domain_fid) {
            Some(aid) =>
              if self.is_node_visible_for_modal(aid) {
                Some(aid)
              } else {
                None
              }
            None => None
          }
        None => None
      }
    None => ()
  }
  let new_modal = self.resolve_active_modal(focus)
  let modal_changed = new_modal != self.published_modal_root
  if modal_changed {
    self.mark_dirty(self.root_id)
    match self.published_modal_root {
      Some(old_m) => self.mark_dirty(old_m)
      None => ()
    }
    match new_modal {
      Some(new_m) => self.mark_dirty(new_m)
      None => ()
    }
  }
  // 2. Reconcile effective focused accessibility node (must be exposed!).
  let raw_focused : A11yNodeId = match focus {
    Some(fm) =>
      match fm.focused() {
        Some(fid) =>
          match self.focus_to_a11y.get(fid) {
            Some(aid) => aid
            None => A11yNodeId::none()
          }
        None => A11yNodeId::none()
      }
    None => self.manual_focused_id
  }
  let new_focused = if raw_focused.is_valid() &&
    self.is_exposed(raw_focused, focus?) {
    raw_focused
  } else {
    A11yNodeId::none()
  }
  let focus_changed = new_focused != self.published_focused_id
  if focus_changed {
    if self.published_focused_id.is_valid() {
      self.mark_dirty(self.published_focused_id)
    }
    if new_focused.is_valid() {
      self.mark_dirty(new_focused)
    }
  }
  // 3. Refresh world bounds via SceneGraph::local_to_world_rect only when needed.
  match scene {
    Some(sg) =>
      if geometry_changed || self.needs_full_reset {
        for raw_id, sid in self.scene_linked_nodes {
          match self.nodes.get(raw_id) {
            Some(entry) => {
              let wb = compute_scene_world_bounds(sg, sid)
              if !rect_approx_eq(entry.bounds, wb) {
                entry.bounds = wb
                self.dirty_nodes[raw_id] = ()
              }
            }
            None => ()
          }
        }
      } else {
        for raw_id, _ in self.dirty_nodes {
          match self.nodes.get(raw_id) {
            Some(entry) =>
              match entry.scene_node {
                Some(sid) => {
                  let wb = compute_scene_world_bounds(sg, sid)
                  entry.bounds = wb
                }
                None => ()
              }
            None => ()
          }
        }
      }
    None => ()
  }
  let active_modal_id = match new_modal {
    Some(m) => m
    None => A11yNodeId::none()
  }
  // 4. Emit either full_reset or incremental diff patch.
  if self.needs_full_reset {
    self.needs_full_reset = false
    self.pending_removed.clear()
    self.dirty_nodes.clear()
    self.published.clear()
    let all_ids : Array[Int32] = []
    for raw_id, _ in self.nodes {
      all_ids.push(raw_id)
    }
    sort_i32_asc(all_ids)
    let upserts : Array[A11yNodeSnapshot] = Array(capacity=all_ids.length())
    for raw_id in all_ids {
      match self.nodes.get(raw_id) {
        Some(entry) => {
          let snap = self.build_snapshot(entry, new_modal, new_focused, focus)
          self.published[raw_id] = snap
          upserts.push(snap)
        }
        None => ()
      }
    }
    let prev_focused = self.published_focused_id
    self.published_focused_id = new_focused
    self.published_modal_root = new_modal
    self.seq = self.seq + 1
    if focus_changed {
      self.record_focus_notification({
        seq: self.seq,
        previous: prev_focused,
        current: new_focused,
      })
    }
    let patch : A11yPatch = {
      seq: self.seq,
      root_id: self.root_id,
      focused_id: new_focused,
      active_modal_id,
      full_reset: true,
      focus_changed,
      modal_changed,
      upserts,
      removed: [],
    }
    self.last_patch = Some(patch)
    return patch
  }
  // Incremental path: collect removed IDs and dirty candidates in deterministic ID order.
  let removed_raw : Array[Int32] = []
  for raw_id, _ in self.pending_removed {
    if self.published.contains(raw_id) {
      removed_raw.push(raw_id)
    }
  }
  self.pending_removed.clear()
  sort_i32_asc(removed_raw)
  let removed : Array[A11yNodeId] = Array(capacity=removed_raw.length())
  for raw_id in removed_raw {
    self.published.remove(raw_id)
    removed.push({ raw: raw_id })
  }
  let dirty_raw : Array[Int32] = []
  for raw_id, _ in self.dirty_nodes {
    if self.nodes.contains(raw_id) {
      dirty_raw.push(raw_id)
    }
  }
  self.dirty_nodes.clear()
  sort_i32_asc(dirty_raw)
  let upserts : Array[A11yNodeSnapshot] = []
  for raw_id in dirty_raw {
    match self.nodes.get(raw_id) {
      Some(entry) => {
        let snap = self.build_snapshot(entry, new_modal, new_focused, focus)
        let changed = match self.published.get(raw_id) {
          None => true
          Some(old_snap) => !snapshot_approx_eq(old_snap, snap)
        }
        if changed {
          self.published[raw_id] = snap
          upserts.push(snap)
        }
      }
      None => ()
    }
  }
  let prev_focused = self.published_focused_id
  self.published_focused_id = new_focused
  self.published_modal_root = new_modal
  let has_changes = !upserts.is_empty() ||
    !removed.is_empty() ||
    focus_changed ||
    modal_changed
  if has_changes {
    self.seq = self.seq + 1
    if focus_changed {
      self.record_focus_notification({
        seq: self.seq,
        previous: prev_focused,
        current: new_focused,
      })
    }
  }
  let patch : A11yPatch = {
    seq: self.seq,
    root_id: self.root_id,
    focused_id: new_focused,
    active_modal_id,
    full_reset: false,
    focus_changed,
    modal_changed,
    upserts,
    removed,
  }
  self.last_patch = Some(patch)
  patch
}

///|
/// Returns retained diagnostics for strict teardown and leak checks.
pub fn A11yTree::diagnostics(self : A11yTree) -> A11yDiagnostics {
  {
    active_nodes: self.nodes.length(),
    active_action_handlers: self.action_handlers.length(),
    active_focus_links: self.focus_to_a11y.length(),
    active_scene_links: self.scene_linked_nodes.length(),
    active_modals: self.modal_stack.length(),
    active_child_scopes: self.active_child_scopes,
    published_nodes: self.published.length(),
    dirty_nodes: self.dirty_nodes.length(),
    pending_removed: self.pending_removed.length(),
    focus_notifications: self.focus_notifications.length(),
    disposed: self.disposed,
  }
}

///|
/// Disposes the accessibility tree, clearing all nodes, handlers, links, scopes,
/// and caches so `diagnostics().is_clean() == true`.
pub fn A11yTree::dispose(self : A11yTree) -> Unit {
  if self.disposed {
    return
  }
  let scopes_to_dispose : Array[@delta.ScopeId] = []
  for _, entry in self.nodes {
    match entry.scope_id {
      Some(sid) => {
        entry.scope_id = None
        scopes_to_dispose.push(sid)
      }
      None => ()
    }
  }
  self.disposed = true
  self.root_id = A11yNodeId::none()
  self.nodes.clear()
  self.action_handlers.clear()
  self.focus_to_a11y.clear()
  self.scene_linked_nodes.clear()
  self.modal_stack.clear()
  self.modal_stack.shrink_to_fit()
  self.trap_modal_root = None
  self.published_modal_root = None
  self.manual_focused_id = A11yNodeId::none()
  self.published_focused_id = A11yNodeId::none()
  self.published.clear()
  self.dirty_nodes.clear()
  self.pending_removed.clear()
  self.needs_full_reset = false
  self.active_child_scopes = 0
  self.focus_notifications.clear()
  self.focus_notifications.shrink_to_fit()
  self.last_patch = None
  for sid in scopes_to_dispose {
    if self.rt.is_scope_alive(sid) {
      self.rt.dispose_scope(sid)
    }
  }
}
