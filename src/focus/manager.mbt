///|
priv enum ScopeAcquire {
  Attached(@delta.OwnerScope)
  Detached
  Rejected
}

///|
priv struct FocusNodeEntry {
  mut parent : FocusId?
  children : Array[FocusId]
  mut focusable : Bool
  mut enabled : Bool
  mut visible : Bool
  mut tab_index : Int32
  mut key : String?
  mut scene_node : @locus.SceneNodeId?
  mut fallback : FocusId?
  mut scope_id : @delta.ScopeId?
}

///|
priv struct PendingRemovalFallback {
  prev_focused : FocusId?
  explicit_fallback : FocusId?
  surviving_ancestors : Array[FocusId]
  roving_fallback : FocusId?
  slot_root : FocusId?
}

///|
priv struct TrapRestoreSnapshot {
  restore_node : FocusId?
  ancestors : Array[FocusId]
  parent_child_index : Int32
  ancestor_child_indices : Array[Int32]
  ring_index : Int32
}

///|
priv struct TrapEntry {
  container : FocusId
  restore_on_pop : Bool
  block_global_shortcuts : Bool
  snapshot : TrapRestoreSnapshot
  inherited_snapshots : Array[TrapRestoreSnapshot]
  mut scope_id : @delta.ScopeId?
}

///|
priv struct RovingGroupEntry {
  orientation : RovingOrientation
  wrap : Bool
  manage_tab_index : Bool
  items : Array[FocusId]
  mut active_item : FocusId?
  mut scope_id : @delta.ScopeId?
}

///|
priv enum FocusListenerTarget {
  Global((FocusChangeEvent) -> Unit)
  Node(FocusId, (FocusChangeKind) -> Unit)
}

///|
priv struct FocusListenerEntry {
  target : FocusListenerTarget
  mut scope_id : @delta.ScopeId?
}

///|
priv struct KeyListenerEntry {
  node : FocusId
  kind : KeyEventKind?
  capture : Bool
  is_default : Bool
  callback : (KeyEventContext) -> Unit
  mut scope_id : @delta.ScopeId?
}

///|
priv struct ShortcutEntry {
  combo : ShortcutCombo
  scope : ShortcutScope
  phase : ShortcutPhase
  priority : Int32
  order : Int32
  ignore_during_ime : Bool
  editor_filter : EditorShortcutFilter
  callback : (ShortcutContext) -> Unit
  mut scope_id : @delta.ScopeId?
}

///|
priv struct ListBindingEntry {
  mut scope_id : @delta.ScopeId?
  cleanup_fn : () -> Array[FocusId]
}

///|
fn remove_focus_id_from_array(arr : Array[FocusId], target : FocusId) -> Int32 {
  let len = arr.length()
  for i = 0; i < len; i = i + 1 {
    if arr[i] == target {
      ignore(arr.remove(i))
      return i
    }
  }
  -1
}

///|
fn index_of_focus_id(arr : Array[FocusId], target : FocusId) -> Int32 {
  let len = arr.length()
  for i = 0; i < len; i = i + 1 {
    if arr[i] == target {
      return i
    }
  }
  -1
}

///|
fn remove_trap_id_from_array(arr : Array[TrapId], target : TrapId) -> Int32 {
  let len = arr.length()
  for i = 0; i < len; i = i + 1 {
    if arr[i] == target {
      ignore(arr.remove(i))
      return i
    }
  }
  -1
}

///|
fn remove_key_listener_from_array(
  arr : Array[KeyListenerId],
  target : KeyListenerId,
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
fn remove_focus_listener_from_array(
  arr : Array[FocusListenerId],
  target : FocusListenerId,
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
/// Window-level keyboard focus, focus ring, nested focus trap, roving focus,
/// platform-aware shortcut, and keyboard bubbling manager.
///
/// Follows `@locus.PointerRouter`'s cycle-free ownership model: holds only
/// `@delta.Runtime` and child `@delta.ScopeId?` handles (never strong
/// `@delta.OwnerScope` references) and rejects registrations against dead,
/// foreign, or `DISPOSING` scopes without allocating state.
pub struct FocusManager {
  priv rt : @delta.Runtime
  priv mut platform : PlatformKind
  priv scene : @locus.SceneGraph?
  priv nodes : SlotPool[FocusNodeEntry]
  priv root_children : Array[FocusId]
  priv traps : SlotPool[TrapEntry]
  priv trap_stack : Array[TrapId]
  priv roving_groups : SlotPool[RovingGroupEntry]
  priv focus_listeners : SlotPool[FocusListenerEntry]
  priv global_focus_listeners : Array[FocusListenerId]
  priv node_focus_listeners : Map[FocusId, Array[FocusListenerId]]
  priv key_listeners : SlotPool[KeyListenerEntry]
  priv node_key_listeners : Map[FocusId, Array[KeyListenerId]]
  priv node_default_key_listener : Map[FocusId, KeyListenerId]
  priv shortcuts : SlotPool[ShortcutEntry]
  priv list_bindings : SlotPool[ListBindingEntry]
  priv mut next_shortcut_order : Int32
  priv mut focused : FocusId?
  priv mut active_child_scopes : Int32
  priv mut suppress_removal_fallback : Bool
  priv mut is_editable_editor_focused_fn : (() -> Bool)?
  priv mut is_ime_composing_fn : (() -> Bool)?
  priv mut deferred_removal_depth : Int32
  priv deferred_slot_roots : Array[FocusId?]
  priv mut pending_removal_fallback : PendingRemovalFallback?
  priv pending_removal_blur_callbacks : Array[
    (FocusListenerId, (FocusChangeKind) -> Unit),
  ]
  priv mut batch_fallback_signal : @delta.SignalId?
  priv mut batch_fallback_effect : @delta.EffectId?
}

///|
/// Creates a new `FocusManager` bound to `rt` for the given desktop `platform`.
/// When `scene` is supplied, node visibility checks also require any bound
/// `@locus.SceneNodeId` to be effectively visible in `scene`.
pub fn FocusManager::new(
  rt : @delta.Runtime,
  platform? : PlatformKind = PlatformKind::MacOS,
  scene? : @locus.SceneGraph,
) -> FocusManager {
  {
    rt,
    platform,
    scene,
    nodes: SlotPool::new(),
    root_children: [],
    traps: SlotPool::new(),
    trap_stack: [],
    roving_groups: SlotPool::new(),
    focus_listeners: SlotPool::new(),
    global_focus_listeners: [],
    node_focus_listeners: Map([]),
    key_listeners: SlotPool::new(),
    node_key_listeners: Map([]),
    node_default_key_listener: Map([]),
    shortcuts: SlotPool::new(),
    list_bindings: SlotPool::new(),
    next_shortcut_order: 1,
    focused: None,
    active_child_scopes: 0,
    suppress_removal_fallback: false,
    is_editable_editor_focused_fn: None,
    is_ime_composing_fn: None,
    deferred_removal_depth: 0,
    deferred_slot_roots: [],
    pending_removal_fallback: None,
    pending_removal_blur_callbacks: [],
    batch_fallback_signal: None,
    batch_fallback_effect: None,
  }
}

///|
/// Injects cycle-free state query predicates so `FocusManager::dispatch_key`
/// can suspend shortcuts during active IME composition and apply
/// `EditorShortcutFilter` without importing `fluxionlab/prism/editor` (`D-02`).
pub fn FocusManager::set_input_guard_provider(
  self : FocusManager,
  is_editable_editor_focused~ : (() -> Bool)? = None,
  is_ime_composing~ : (() -> Bool)? = None,
) -> Unit {
  self.is_editable_editor_focused_fn = is_editable_editor_focused
  self.is_ime_composing_fn = is_ime_composing
}

///|
fn FocusManager::current_deferred_slot_root(self : FocusManager) -> FocusId? {
  let mut i = self.deferred_slot_roots.length() - 1
  while i >= 0 {
    match self.deferred_slot_roots[i] {
      Some(sr) => return Some(sr)
      None => i = i - 1
    }
  }
  None
}

///|
fn FocusManager::disarm_batch_fallback_flush(self : FocusManager) -> Unit {
  match self.batch_fallback_effect {
    Some(eid) => {
      self.batch_fallback_effect = None
      self.rt.dispose_effect(eid)
    }
    None => ()
  }
  match self.batch_fallback_signal {
    Some(sig) => {
      self.batch_fallback_signal = None
      self.rt.dispose_signal(sig)
    }
    None => ()
  }
}

///|
fn FocusManager::on_batch_fallback_flush(self : FocusManager) -> Unit {
  self.disarm_batch_fallback_flush()
  if self.deferred_removal_depth == 0 {
    self.settle_pending_removal_fallback()
  }
}

///|
fn FocusManager::arm_batch_fallback_flush(self : FocusManager) -> Unit {
  if !self.rt.in_batch() {
    return
  }
  let sig = match self.batch_fallback_signal {
    Some(s) => s
    None => {
      let (s, e) = self.rt.without_owner(() => {
        let s = self.rt.create_custom_signal()
        let e = self.rt.create_manual_effect_for_signal(s, () => {
          self.on_batch_fallback_flush()
        })
        (s, e)
      })
      self.batch_fallback_signal = Some(s)
      self.batch_fallback_effect = Some(e)
      s
    }
  }
  self.rt.notify_signal(sig)
}

///|
fn FocusManager::is_entry_self_visible(
  self : FocusManager,
  entry : FocusNodeEntry,
) -> Bool {
  if !entry.visible {
    return false
  }
  match (self.scene, entry.scene_node) {
    (Some(sg), Some(sn)) => sg.is_effectively_visible(sn)
    _ => true
  }
}

///|
fn FocusManager::first_effectively_focusable_in_subtree(
  self : FocusManager,
  node : FocusId,
) -> FocusId? {
  let entry = match self.get_node(node) {
    None => return None
    Some(e) => e
  }
  if !entry.enabled || !self.is_entry_self_visible(entry) {
    return None
  }
  if self.is_effectively_focusable(node) {
    return Some(node)
  }
  for i = 0; i < entry.children.length(); i = i + 1 {
    match self.first_effectively_focusable_in_subtree(entry.children[i]) {
      Some(found) => return Some(found)
      None => ()
    }
  }
  None
}

///|
fn FocusManager::first_effectively_focusable_descendant(
  self : FocusManager,
  root : FocusId,
) -> FocusId? {
  let entry = match self.get_node(root) {
    None => return None
    Some(e) => e
  }
  if !entry.enabled || !self.is_entry_self_visible(entry) {
    return None
  }
  for i = 0; i < entry.children.length(); i = i + 1 {
    match self.first_effectively_focusable_in_subtree(entry.children[i]) {
      Some(found) => return Some(found)
      None => ()
    }
  }
  None
}

///|
fn FocusManager::resolve_removal_fallback_target(
  self : FocusManager,
  explicit_fallback : FocusId?,
  slot_root : FocusId?,
  roving_fallback : FocusId?,
  surviving_ancestors : Array[FocusId],
) -> FocusId? {
  match explicit_fallback {
    Some(fb) if self.is_effectively_focusable(fb) => return Some(fb)
    _ => ()
  }
  match slot_root {
    Some(sr) =>
      match self.first_effectively_focusable_descendant(sr) {
        Some(found) => return Some(found)
        None => ()
      }
    None => ()
  }
  match roving_fallback {
    Some(rf) if self.is_effectively_focusable(rf) => return Some(rf)
    _ => ()
  }
  for i = 0; i < surviving_ancestors.length(); i = i + 1 {
    let anc = surviving_ancestors[i]
    if self.is_effectively_focusable(anc) {
      return Some(anc)
    }
  }
  None
}

///|
fn FocusManager::settle_pending_removal_fallback(self : FocusManager) -> Unit {
  let pending = match self.pending_removal_fallback {
    Some(p) => p
    None => return
  }
  self.pending_removal_fallback = None
  let blur_callbacks = self.pending_removal_blur_callbacks.copy()
  self.pending_removal_blur_callbacks.clear()
  self.pending_removal_blur_callbacks.shrink_to_fit()
  match self.focused {
    Some(cur) if self.is_effectively_focusable(cur) => {
      for i = 0; i < blur_callbacks.length(); i = i + 1 {
        let (_, cb) = blur_callbacks[i]
        cb(FocusChangeKind::Blur)
      }
      return
    }
    _ => ()
  }
  let target = self.resolve_removal_fallback_target(
    pending.explicit_fallback,
    pending.slot_root,
    pending.roving_fallback,
    pending.surviving_ancestors,
  )
  self.finish_removed_focus_transition(
    pending.prev_focused,
    blur_callbacks,
    target,
    FocusReason::NodeRemoved,
  )
}

///|
/// Defers `FocusReason::NodeRemoved` fallback settlement until the end of the
/// structural update (or outermost `@delta.Runtime::batch` if nested inside a
/// batch), allowing a newly mounted replacement subtree under `slot_root` or
/// programmatic focus to claim focus deterministically (`D-03`).
pub fn[T] FocusManager::with_deferred_focus_fallback(
  self : FocusManager,
  slot_root? : FocusId,
  f : () -> T,
) -> T {
  let normalized_slot_root : FocusId? = match slot_root {
    Some(sr) if sr.is_valid() => Some(sr)
    _ => None
  }
  self.deferred_removal_depth = self.deferred_removal_depth + 1
  self.deferred_slot_roots.push(normalized_slot_root)
  let result = f()
  ignore(self.deferred_slot_roots.pop())
  self.deferred_removal_depth = self.deferred_removal_depth - 1
  if self.deferred_removal_depth == 0 && !self.rt.in_batch() {
    self.settle_pending_removal_fallback()
  }
  result
}

///|
pub fn FocusManager::runtime(self : FocusManager) -> @delta.Runtime {
  self.rt
}

///|
pub fn FocusManager::platform(self : FocusManager) -> PlatformKind {
  self.platform
}

///|
pub fn FocusManager::set_platform(
  self : FocusManager,
  platform : PlatformKind,
) -> Unit {
  self.platform = platform
}

///|
/// Returns the currently focused node, if any.
pub fn FocusManager::focused(self : FocusManager) -> FocusId? {
  self.focused
}

///|
/// Returns a retained diagnostics snapshot for leak and cleanup verification.
pub fn FocusManager::diagnostics(self : FocusManager) -> FocusDiagnostics {
  {
    active_nodes: self.nodes.active,
    active_traps: self.traps.active,
    active_roving_groups: self.roving_groups.active,
    active_focus_listeners: self.focus_listeners.active,
    active_key_listeners: self.key_listeners.active,
    active_shortcuts: self.shortcuts.active,
    active_list_bindings: self.list_bindings.active,
    active_child_scopes: self.active_child_scopes,
    has_focused_node: self.focused is Some(_),
  }
}

///|
fn FocusManager::acquire_child_scope(
  self : FocusManager,
  scope : @delta.OwnerScope?,
) -> ScopeAcquire {
  match scope {
    Some(owner) =>
      match self.rt.try_create_child_scope(owner~) {
        Some(cs) => ScopeAcquire::Attached(cs)
        None => ScopeAcquire::Rejected
      }
    None =>
      match self.rt.try_create_child_scope() {
        Some(cs) => ScopeAcquire::Attached(cs)
        None => ScopeAcquire::Detached
      }
  }
}

///|
fn FocusManager::get_node(
  self : FocusManager,
  id : FocusId,
) -> FocusNodeEntry? {
  self.nodes.get(id.index, id.gen)
}

///|
/// Returns `true` when `id` refers to a currently registered live focus node.
pub fn FocusManager::is_alive(self : FocusManager, id : FocusId) -> Bool {
  self.nodes.is_alive(id.index, id.gen)
}

///|
/// Returns `true` when `id` refers to a live active focus trap.
pub fn FocusManager::is_trap_alive(self : FocusManager, id : TrapId) -> Bool {
  self.traps.is_alive(id.index, id.gen)
}

///|
/// Returns `true` when `id` refers to a live roving group.
pub fn FocusManager::is_roving_group_alive(
  self : FocusManager,
  id : RovingGroupId,
) -> Bool {
  self.roving_groups.is_alive(id.index, id.gen)
}

///|
/// Registers a new logical focus node with optional parent, attributes, and
/// `@delta.OwnerScope` automatic cleanup.
///
/// Rejects invalid/dead `parent` or dead/foreign/`DISPOSING` `scope` by
/// returning `FocusId::none()` without allocating any state or child scope.
pub fn FocusManager::register_node(
  self : FocusManager,
  parent? : FocusId,
  focusable? : Bool = true,
  enabled? : Bool = true,
  visible? : Bool = true,
  tab_index? : Int32 = 0,
  key? : String,
  scene_node? : @locus.SceneNodeId,
  fallback? : FocusId,
  scope? : @delta.OwnerScope,
) -> FocusId {
  match parent {
    Some(p) => if !self.is_alive(p) { return FocusId::none() }
    None => ()
  }
  let child_scope : @delta.OwnerScope? = match self.acquire_child_scope(scope) {
    Attached(cs) => Some(cs)
    Detached => None
    Rejected => return FocusId::none()
  }
  let scope_id = match child_scope {
    Some(cs) => Some(cs.id())
    None => None
  }
  let normalized_fallback = match fallback {
    Some(fb) if fb.is_valid() => Some(fb)
    _ => None
  }
  let entry : FocusNodeEntry = {
    parent,
    children: [],
    focusable,
    enabled,
    visible,
    tab_index,
    key,
    scene_node,
    fallback: normalized_fallback,
    scope_id,
  }
  let (index, gen) = self.nodes.alloc(entry)
  let id : FocusId = { index, gen }
  match parent {
    Some(p) =>
      match self.get_node(p) {
        Some(pe) => pe.children.push(id)
        None => ()
      }
    None => self.root_children.push(id)
  }
  match child_scope {
    Some(cs) => {
      self.active_child_scopes = self.active_child_scopes + 1
      cs.on_cleanup(() => ignore(self.remove_node_internal(id, true)))
    }
    None => ()
  }
  id
}

///|
/// Registers a node using a `FocusNodeOptions` descriptor.
pub fn FocusManager::register_node_with_options(
  self : FocusManager,
  options : FocusNodeOptions,
  parent? : FocusId,
  scope? : @delta.OwnerScope,
) -> FocusId {
  self.register_node(
    parent?,
    focusable=options.focusable,
    enabled=options.enabled,
    visible=options.visible,
    tab_index=options.tab_index,
    key?=options.key,
    scene_node?=options.scene_node,
    fallback?=options.fallback,
    scope?,
  )
}

///|
/// Internal detached node registration used by `FocusListBinding` (which owns
/// item lifetimes under its own single binding scope).
fn FocusManager::register_detached_node_with_options(
  self : FocusManager,
  options : FocusNodeOptions,
  parent : FocusId?,
) -> FocusId {
  match parent {
    Some(p) => if !self.is_alive(p) { return FocusId::none() }
    None => ()
  }
  let normalized_fallback = match options.fallback {
    Some(fb) if fb.is_valid() => Some(fb)
    _ => None
  }
  let entry : FocusNodeEntry = {
    parent,
    children: [],
    focusable: options.focusable,
    enabled: options.enabled,
    visible: options.visible,
    tab_index: options.tab_index,
    key: options.key,
    scene_node: options.scene_node,
    fallback: normalized_fallback,
    scope_id: None,
  }
  let (index, gen) = self.nodes.alloc(entry)
  let id : FocusId = { index, gen }
  match parent {
    Some(p) =>
      match self.get_node(p) {
        Some(pe) => pe.children.push(id)
        None => ()
      }
    None => self.root_children.push(id)
  }
  id
}

///|
/// Idempotently unregisters `id` and its descendant subtree, cleaning up all
/// attached listeners, shortcuts, traps, roving memberships, and child scopes.
pub fn FocusManager::unregister_node(
  self : FocusManager,
  id : FocusId,
) -> Bool {
  if !id.is_valid() {
    return false
  }
  self.remove_node_internal(id, false)
}

///|
fn FocusManager::collect_subtree_ids(
  self : FocusManager,
  root : FocusId,
  out : Array[FocusId],
) -> Unit {
  out.push(root)
  match self.get_node(root) {
    Some(entry) => {
      let len = entry.children.length()
      for i = 0; i < len; i = i + 1 {
        self.collect_subtree_ids(entry.children[i], out)
      }
    }
    None => ()
  }
}

///|
fn FocusManager::remove_node_internal(
  self : FocusManager,
  root : FocusId,
  from_scope_cleanup : Bool,
) -> Bool {
  let root_entry = match self.get_node(root) {
    None => return false
    Some(e) => e
  }
  // Detach root from parent's child list first.
  match root_entry.parent {
    Some(p) =>
      match self.get_node(p) {
        Some(pe) => ignore(remove_focus_id_from_array(pe.children, root))
        None => ()
      }
    None => ignore(remove_focus_id_from_array(self.root_children, root))
  }
  let subtree : Array[FocusId] = []
  self.collect_subtree_ids(root, subtree)
  let prev_focused = self.focused
  let mut focused_was_removed = false
  let scopes_to_dispose : Array[@delta.ScopeId] = []
  let mut popped_top_trap : TrapEntry? = None
  let mut roving_fallback : FocusId? = None

  // Collect shortcuts targeting any node in the removed subtree.
  let subtree_set : Map[FocusId, Bool] = Map([])
  for i = 0; i < subtree.length(); i = i + 1 {
    subtree_set.set(subtree[i], true)
  }

  // Remove traps whose container is inside the removed subtree.
  let traps_to_remove : Array[TrapId] = []
  for i = 0; i < self.trap_stack.length(); i = i + 1 {
    let tid = self.trap_stack[i]
    match self.traps.get(tid.index, tid.gen) {
      Some(te) => if subtree_set.contains(te.container) { traps_to_remove.push(tid) }
      None => ()
    }
  }
  // Check if the current top trap is among those being removed.
  let top_before = self.active_trap()
  for i = 0; i < traps_to_remove.length(); i = i + 1 {
    let tid = traps_to_remove[i]
    let was_top = match top_before {
      Some(top_id) => top_id == tid
      None => false
    }
    match self.remove_trap_entry_only(tid, false, scopes_to_dispose) {
      Some(te) =>
        if was_top {
          popped_top_trap = Some(te)
        }
      None => ()
    }
  }

  // Remove shortcuts targeting removed nodes.
  let shortcuts_to_remove : Array[ShortcutId] = []
  self.shortcuts.each_alive((idx, gen, se) => {
    match se.scope {
      Node(nid) =>
        if subtree_set.contains(nid) {
          shortcuts_to_remove.push({ index: idx, gen })
        }
      _ => ()
    }
  })
  for i = 0; i < shortcuts_to_remove.length(); i = i + 1 {
    ignore(self.remove_shortcut_internal(shortcuts_to_remove[i], false))
  }

  // Capture blur listeners, explicit fallback, and surviving ancestor chain
  // for the focused node before removing node entries/listeners.
  let mut blur_callbacks : Array[(FocusListenerId, (FocusChangeKind) -> Unit)] = []
  let mut explicit_fallback : FocusId? = None
  let surviving_ancestors : Array[FocusId] = []
  match prev_focused {
    Some(pf) =>
      if subtree_set.contains(pf) {
        focused_was_removed = true
        blur_callbacks = self.snapshot_node_focus_listeners(pf)
        let mut cur_id : FocusId? = Some(pf)
        while cur_id is Some(cid) {
          match self.get_node(cid) {
            Some(ce) => {
              if subtree_set.contains(cid) {
                if explicit_fallback is None {
                  match ce.fallback {
                    Some(fb) if fb.is_valid() && !subtree_set.contains(fb) =>
                      explicit_fallback = Some(fb)
                    _ => ()
                  }
                }
              } else {
                surviving_ancestors.push(cid)
              }
              cur_id = ce.parent
            }
            None => cur_id = None
          }
        }
      }
    None => ()
  }

  // Remove each node in the subtree.
  for i = 0; i < subtree.length(); i = i + 1 {
    let nid = subtree[i]
    // Clean up key listeners attached to nid.
    match self.node_key_listeners.get(nid) {
      Some(bucket) => {
        let copy = bucket.copy()
        for j = 0; j < copy.length(); j = j + 1 {
          ignore(self.remove_key_listener_internal(copy[j], false))
        }
      }
      None => ()
    }
    // Clean up default key listener attached to nid.
    match self.node_default_key_listener.get(nid) {
      Some(dlid) => ignore(self.remove_key_listener_internal(dlid, false))
      None => ()
    }
    // Clean up focus listeners attached to nid.
    match self.node_focus_listeners.get(nid) {
      Some(bucket) => {
        let copy = bucket.copy()
        for j = 0; j < copy.length(); j = j + 1 {
          ignore(self.remove_focus_listener_internal(copy[j], false))
        }
      }
      None => ()
    }
    // Remove nid from pool.
    let is_root = nid == root
    match self.nodes.remove(nid.index, nid.gen) {
      Some(ne) =>
        match ne.scope_id {
          Some(sid) => {
            ne.scope_id = None
            self.active_child_scopes = self.active_child_scopes - 1
            if !(is_root && from_scope_cleanup) {
              scopes_to_dispose.push(sid)
            }
          }
          None => ()
        }
      None => ()
    }
  }

  // Update roving groups after nodes are removed so focusability checks see
  // the post-removal state. Only a roving group that actually owned the
  // removed focused node may supply `roving_fallback`.
  self.roving_groups.each_alive((_, _, group) => {
    let mut removed_active_idx : Int32 = -1
    let mut removed_focused_idx : Int32 = -1
    let mut j : Int32 = 0
    while j < group.items.length() {
      let item = group.items[j]
      if subtree_set.contains(item) {
        if prev_focused == Some(item) {
          removed_focused_idx = j
        }
        if group.active_item == Some(item) {
          removed_active_idx = j
          group.active_item = None
        }
        ignore(group.items.remove(j))
      } else {
        j = j + 1
      }
    }
    if removed_active_idx >= 0 {
      let neighbor = self.find_roving_neighbor(group, removed_active_idx)
      group.active_item = neighbor
      self.sync_roving_tab_indices(group)
    }
    if focused_was_removed &&
      removed_focused_idx >= 0 &&
      roving_fallback is None {
      roving_fallback = self.find_roving_neighbor_in_domain(
        group,
        removed_focused_idx,
      )
    }
  })

  // Dispose collected child scopes.
  for i = 0; i < scopes_to_dispose.length(); i = i + 1 {
    self.rt.dispose_scope(scopes_to_dispose[i])
  }

  // Reconcile focus after subtree removal.
  if focused_was_removed {
    if self.suppress_removal_fallback {
      self.focused = None
    } else {
      match popped_top_trap {
        Some(te) =>
          if te.restore_on_pop {
            let target = self.find_restore_target(te)
            self.finish_removed_focus_transition(
              prev_focused,
              blur_callbacks,
              target,
              FocusReason::TrapRestore,
            )
          } else {
            self.finish_removed_focus_transition(
              prev_focused,
              blur_callbacks,
              None,
              FocusReason::NodeRemoved,
            )
          }
        None =>
          if self.rt.in_batch() || self.deferred_removal_depth > 0 {
            if self.pending_removal_fallback is Some(_) {
              let stale_blurs = self.pending_removal_blur_callbacks.copy()
              self.pending_removal_blur_callbacks.clear()
              self.pending_removal_blur_callbacks.shrink_to_fit()
              for i = 0; i < stale_blurs.length(); i = i + 1 {
                let (_, cb) = stale_blurs[i]
                cb(FocusChangeKind::Blur)
              }
            }
            self.focused = None
            self.pending_removal_fallback = Some({
              prev_focused,
              explicit_fallback,
              surviving_ancestors,
              roving_fallback,
              slot_root: self.current_deferred_slot_root(),
            })
            self.pending_removal_blur_callbacks.clear()
            self.pending_removal_blur_callbacks.shrink_to_fit()
            for i = 0; i < blur_callbacks.length(); i = i + 1 {
              self.pending_removal_blur_callbacks.push(blur_callbacks[i])
            }
            self.arm_batch_fallback_flush()
          } else {
            let target = self.resolve_removal_fallback_target(
              explicit_fallback,
              None,
              roving_fallback,
              surviving_ancestors,
            )
            self.finish_removed_focus_transition(
              prev_focused,
              blur_callbacks,
              target,
              FocusReason::NodeRemoved,
            )
          }
      }
    }
  } else {
    match popped_top_trap {
      Some(te) =>
        if te.restore_on_pop {
          let target = self.find_restore_target(te)
          ignore(self.set_focus_internal(target, FocusReason::TrapRestore))
        }
      None => ()
    }
  }
  true
}

///|
fn FocusManager::finish_removed_focus_transition(
  self : FocusManager,
  prev_focused : FocusId?,
  blur_callbacks : Array[(FocusListenerId, (FocusChangeKind) -> Unit)],
  next_focused : FocusId?,
  reason : FocusReason,
) -> Unit {
  self.focused = next_focused
  match next_focused {
    Some(nf) => self.on_node_became_focused(nf)
    None => ()
  }
  for i = 0; i < blur_callbacks.length(); i = i + 1 {
    let (_, cb) = blur_callbacks[i]
    cb(FocusChangeKind::Blur)
  }
  match next_focused {
    Some(nf) => {
      let focus_cbs = self.snapshot_node_focus_listeners(nf)
      for i = 0; i < focus_cbs.length(); i = i + 1 {
        let (lid, cb) = focus_cbs[i]
        if self.focus_listeners.is_alive(lid.index, lid.gen) {
          cb(FocusChangeKind::Focus)
        }
      }
    }
    None => ()
  }
  self.emit_global_focus_change(prev_focused, next_focused, reason)
}

///|
pub fn FocusManager::parent(self : FocusManager, id : FocusId) -> FocusId? {
  match self.get_node(id) {
    Some(e) => e.parent
    None => None
  }
}

///|
pub fn FocusManager::children(
  self : FocusManager,
  id : FocusId,
) -> Array[FocusId] {
  match self.get_node(id) {
    Some(e) => e.children.copy()
    None => []
  }
}

///|
pub fn FocusManager::root_children(self : FocusManager) -> Array[FocusId] {
  self.root_children.copy()
}

///|
pub fn FocusManager::node_key(self : FocusManager, id : FocusId) -> String? {
  match self.get_node(id) {
    Some(e) => e.key
    None => None
  }
}

///|
pub fn FocusManager::node_scene_node(
  self : FocusManager,
  id : FocusId,
) -> @locus.SceneNodeId? {
  match self.get_node(id) {
    Some(e) => e.scene_node
    None => None
  }
}

///|
pub fn FocusManager::node_fallback(
  self : FocusManager,
  id : FocusId,
) -> FocusId? {
  match self.get_node(id) {
    Some(e) => e.fallback
    None => None
  }
}

///|
pub fn FocusManager::find_by_key(
  self : FocusManager,
  key : String,
) -> FocusId? {
  let mut found : FocusId? = None
  self.nodes.each_alive((idx, gen, entry) => {
    if found is None && entry.key == Some(key) {
      found = Some({ index: idx, gen })
    }
  })
  found
}

///|
pub fn FocusManager::find_by_scene_node(
  self : FocusManager,
  scene_node : @locus.SceneNodeId,
) -> FocusId? {
  if !scene_node.is_valid() {
    return None
  }
  let mut focusable_match : FocusId? = None
  let mut fallback_match : FocusId? = None
  self.nodes.each_alive((idx, gen, entry) => {
    if entry.scene_node == Some(scene_node) {
      if entry.focusable {
        if focusable_match is None {
          focusable_match = Some({ index: idx, gen })
        }
      } else if fallback_match is None {
        fallback_match = Some({ index: idx, gen })
      }
    }
  })
  match focusable_match {
    Some(_) => focusable_match
    None => fallback_match
  }
}

///|
pub fn FocusManager::set_focusable(
  self : FocusManager,
  id : FocusId,
  focusable : Bool,
) -> Bool {
  match self.get_node(id) {
    None => false
    Some(entry) => {
      entry.focusable = focusable
      self.reconcile_focus_after_attr_change()
      true
    }
  }
}

///|
pub fn FocusManager::set_enabled(
  self : FocusManager,
  id : FocusId,
  enabled : Bool,
) -> Bool {
  match self.get_node(id) {
    None => false
    Some(entry) => {
      entry.enabled = enabled
      self.reconcile_focus_after_attr_change()
      true
    }
  }
}

///|
pub fn FocusManager::set_visible(
  self : FocusManager,
  id : FocusId,
  visible : Bool,
) -> Bool {
  match self.get_node(id) {
    None => false
    Some(entry) => {
      entry.visible = visible
      self.reconcile_focus_after_attr_change()
      true
    }
  }
}

///|
pub fn FocusManager::set_tab_index(
  self : FocusManager,
  id : FocusId,
  tab_index : Int32,
) -> Bool {
  match self.get_node(id) {
    None => false
    Some(entry) => {
      entry.tab_index = tab_index
      true
    }
  }
}

///|
pub fn FocusManager::set_key(
  self : FocusManager,
  id : FocusId,
  key : String?,
) -> Bool {
  match self.get_node(id) {
    None => false
    Some(entry) => {
      entry.key = key
      true
    }
  }
}

///|
pub fn FocusManager::set_scene_node(
  self : FocusManager,
  id : FocusId,
  scene_node : @locus.SceneNodeId?,
) -> Bool {
  match self.get_node(id) {
    None => false
    Some(entry) => {
      entry.scene_node = scene_node
      true
    }
  }
}

///|
pub fn FocusManager::set_fallback(
  self : FocusManager,
  id : FocusId,
  fallback : FocusId?,
) -> Bool {
  match self.get_node(id) {
    None => false
    Some(entry) => {
      entry.fallback = match fallback {
        Some(fb) if fb.is_valid() => Some(fb)
        _ => None
      }
      true
    }
  }
}

///|
pub fn FocusManager::reparent_node(
  self : FocusManager,
  id : FocusId,
  new_parent? : FocusId,
) -> Bool {
  let entry = match self.get_node(id) {
    None => return false
    Some(e) => e
  }
  match new_parent {
    Some(np) => {
      if !self.is_alive(np) || self.is_in_subtree(np, id) {
        return false
      }
    }
    None => ()
  }
  match entry.parent {
    Some(old_p) =>
      match self.get_node(old_p) {
        Some(pe) => ignore(remove_focus_id_from_array(pe.children, id))
        None => ()
      }
    None => ignore(remove_focus_id_from_array(self.root_children, id))
  }
  entry.parent = new_parent
  match new_parent {
    Some(np) =>
      match self.get_node(np) {
        Some(pe) => pe.children.push(id)
        None => ()
      }
    None => self.root_children.push(id)
  }
  self.reconcile_focus_after_attr_change()
  true
}

///|
/// Reorders the children of `parent` (or top-level `root_children` when
/// `parent` is `None`). Any existing children not listed in `ordered` retain
/// their relative order after the listed ones; unknown or non-child IDs are
/// ignored.
pub fn FocusManager::reorder_children(
  self : FocusManager,
  ordered : Array[FocusId],
  parent? : FocusId,
) -> Bool {
  let target_arr = match parent {
    Some(p) =>
      match self.get_node(p) {
        Some(pe) => pe.children
        None => return false
      }
    None => self.root_children
  }
  let existing : Map[FocusId, Bool] = Map([])
  for i = 0; i < target_arr.length(); i = i + 1 {
    existing.set(target_arr[i], true)
  }
  let seen : Map[FocusId, Bool] = Map([])
  let next_order : Array[FocusId] = []
  for i = 0; i < ordered.length(); i = i + 1 {
    let cid = ordered[i]
    if existing.contains(cid) && !seen.contains(cid) {
      seen.set(cid, true)
      next_order.push(cid)
    }
  }
  for i = 0; i < target_arr.length(); i = i + 1 {
    let cid = target_arr[i]
    if !seen.contains(cid) {
      next_order.push(cid)
    }
  }
  target_arr.clear()
  for i = 0; i < next_order.length(); i = i + 1 {
    target_arr.push(next_order[i])
  }
  true
}

///|
/// Returns `true` when `node` is equal to `root` or a descendant of `root`.
pub fn FocusManager::is_in_subtree(
  self : FocusManager,
  node : FocusId,
  root : FocusId,
) -> Bool {
  let mut cur : FocusId? = Some(node)
  while cur is Some(cid) {
    if cid == root {
      return true
    }
    cur = match self.get_node(cid) {
      Some(e) => e.parent
      None => None
    }
  }
  false
}

///|
/// Returns the currently active (top-of-stack) focus trap, if any.
pub fn FocusManager::active_trap(self : FocusManager) -> TrapId? {
  let len = self.trap_stack.length()
  if len == 0 {
    None
  } else {
    Some(self.trap_stack[len - 1])
  }
}

///|
/// Returns the container node of the top active trap, or `None` when no trap
/// is active.
pub fn FocusManager::active_domain_root(self : FocusManager) -> FocusId? {
  match self.active_trap() {
    Some(tid) =>
      match self.traps.get(tid.index, tid.gen) {
        Some(te) => Some(te.container)
        None => None
      }
    None => None
  }
}

///|
pub fn FocusManager::trap_depth(self : FocusManager) -> Int32 {
  self.trap_stack.length()
}

///|
fn FocusManager::is_in_active_domain(
  self : FocusManager,
  node : FocusId,
) -> Bool {
  if !self.is_alive(node) {
    return false
  }
  match self.active_domain_root() {
    Some(root) => self.is_in_subtree(node, root)
    None => true
  }
}

///|
fn FocusManager::is_effectively_enabled_and_visible(
  self : FocusManager,
  node : FocusId,
) -> Bool {
  let mut cur : FocusId? = Some(node)
  while cur is Some(cid) {
    match self.get_node(cid) {
      None => return false
      Some(entry) => {
        if !entry.enabled || !self.is_entry_self_visible(entry) {
          return false
        }
        cur = entry.parent
      }
    }
  }
  true
}

///|
/// Returns `true` when `node` is alive, `focusable`, and effectively enabled
/// and visible (including all ancestors), independent of any transient active
/// `FocusTrap` domain.
pub fn FocusManager::is_intrinsically_focusable(
  self : FocusManager,
  node : FocusId,
) -> Bool {
  match self.get_node(node) {
    None => false
    Some(entry) =>
      entry.focusable && self.is_effectively_enabled_and_visible(node)
  }
}

///|
/// Returns `true` when `node` is intrinsically focusable AND inside the current
/// active `FocusTrap` domain.
pub fn FocusManager::is_effectively_focusable(
  self : FocusManager,
  node : FocusId,
) -> Bool {
  self.is_intrinsically_focusable(node) && self.is_in_active_domain(node)
}

///|
/// Reconciles roving group metadata and current keyboard focus against the
/// latest node attributes and bound `@locus.SceneGraph` effective visibility.
pub fn FocusManager::reconcile_focus(self : FocusManager) -> Unit {
  self.reconcile_focus_after_attr_change()
}

///|
fn FocusManager::reconcile_focus_after_attr_change(self : FocusManager) -> Unit {
  // Maintain persistent RovingGroup metadata using intrinsic focusability so
  // transient FocusTraps never corrupt background roving groups (both managed
  // and unmanaged tab_index groups).
  self.roving_groups.each_alive((_, _, group) => {
    match group.active_item {
      Some(active) =>
        if !self.is_intrinsically_focusable(active) {
          let idx = index_of_focus_id(group.items, active)
          if idx >= 0 {
            group.active_item = self.find_roving_neighbor(group, idx)
          } else {
            group.active_item = self.pick_initial_roving_active(group)
          }
        }
      None => group.active_item = self.pick_initial_roving_active(group)
    }
    self.sync_roving_tab_indices(group)
  })
  match self.focused {
    Some(f) =>
      if !self.is_effectively_focusable(f) {
        ignore(self.set_focus_internal(None, FocusReason::Clear))
      }
    None => ()
  }
}

///|
/// Programmatically focuses `id` if it is effectively focusable in the active
/// domain. Returns `true` if `id` is now focused (including already focused).
pub fn FocusManager::focus(self : FocusManager, id : FocusId) -> Bool {
  if !self.is_effectively_focusable(id) {
    return false
  }
  if self.focused == Some(id) {
    self.on_node_became_focused(id)
    return true
  }
  self.set_focus_internal(Some(id), FocusReason::Programmatic)
}

///|
/// Clears current keyboard focus (transitions to `None`).
pub fn FocusManager::clear_focus(self : FocusManager) -> Bool {
  self.set_focus_internal(None, FocusReason::Clear)
}

///|
fn FocusManager::set_focus_internal(
  self : FocusManager,
  next : FocusId?,
  reason : FocusReason,
) -> Bool {
  match self.pending_removal_fallback {
    Some(pending) => {
      self.pending_removal_fallback = None
      let blur_cbs = self.pending_removal_blur_callbacks.copy()
      self.pending_removal_blur_callbacks.clear()
      self.pending_removal_blur_callbacks.shrink_to_fit()
      self.finish_removed_focus_transition(
        pending.prev_focused,
        blur_cbs,
        next,
        reason,
      )
      return true
    }
    None => ()
  }
  let prev = self.focused
  if prev == next {
    return false
  }
  self.focused = next
  match next {
    Some(nf) => self.on_node_became_focused(nf)
    None => ()
  }
  match prev {
    Some(pf) => {
      let blur_cbs = self.snapshot_node_focus_listeners(pf)
      for i = 0; i < blur_cbs.length(); i = i + 1 {
        let (lid, cb) = blur_cbs[i]
        if self.focus_listeners.is_alive(lid.index, lid.gen) {
          cb(FocusChangeKind::Blur)
        }
      }
    }
    None => ()
  }
  match next {
    Some(nf) => {
      let focus_cbs = self.snapshot_node_focus_listeners(nf)
      for i = 0; i < focus_cbs.length(); i = i + 1 {
        let (lid, cb) = focus_cbs[i]
        if self.focus_listeners.is_alive(lid.index, lid.gen) {
          cb(FocusChangeKind::Focus)
        }
      }
    }
    None => ()
  }
  self.emit_global_focus_change(prev, next, reason)
  true
}

///|
fn FocusManager::on_node_became_focused(
  self : FocusManager,
  node : FocusId,
) -> Unit {
  self.roving_groups.each_alive((_, _, group) => {
    if index_of_focus_id(group.items, node) >= 0 {
      group.active_item = Some(node)
      self.sync_roving_tab_indices(group)
    }
  })
}

///|
fn FocusManager::snapshot_node_focus_listeners(
  self : FocusManager,
  node : FocusId,
) -> Array[(FocusListenerId, (FocusChangeKind) -> Unit)] {
  let out : Array[(FocusListenerId, (FocusChangeKind) -> Unit)] = []
  match self.node_focus_listeners.get(node) {
    Some(bucket) =>
      for i = 0; i < bucket.length(); i = i + 1 {
        let lid = bucket[i]
        match self.focus_listeners.get(lid.index, lid.gen) {
          Some(entry) =>
            match entry.target {
              Node(_, cb) => out.push((lid, cb))
              Global(_) => ()
            }
          None => ()
        }
      }
    None => ()
  }
  out
}

///|
fn FocusManager::emit_global_focus_change(
  self : FocusManager,
  previous : FocusId?,
  current : FocusId?,
  reason : FocusReason,
) -> Unit {
  let snapshot : Array[(FocusListenerId, (FocusChangeEvent) -> Unit)] = []
  for i = 0; i < self.global_focus_listeners.length(); i = i + 1 {
    let lid = self.global_focus_listeners[i]
    match self.focus_listeners.get(lid.index, lid.gen) {
      Some(entry) =>
        match entry.target {
          Global(cb) => snapshot.push((lid, cb))
          Node(_, _) => ()
        }
      None => ()
    }
  }
  let ev : FocusChangeEvent = { previous, current, reason }
  for i = 0; i < snapshot.length(); i = i + 1 {
    let (lid, cb) = snapshot[i]
    if self.focus_listeners.is_alive(lid.index, lid.gen) {
      cb(ev)
    }
  }
}

///|
priv struct RingItem {
  id : FocusId
  tab_index : Int32
  dfs_order : Int32
}

///|
fn FocusManager::collect_dfs_ring(
  self : FocusManager,
  node : FocusId,
  counter : Ref[Int32],
  dfs_pos : Map[FocusId, Int32],
  out : Array[RingItem],
) -> Unit {
  let entry = match self.get_node(node) {
    None => return
    Some(e) => e
  }
  if !entry.enabled || !self.is_entry_self_visible(entry) {
    return
  }
  let order = counter.val
  counter.val = order + 1
  dfs_pos.set(node, order)
  if entry.focusable && entry.tab_index >= 0 {
    out.push({ id: node, tab_index: entry.tab_index, dfs_order: order })
  }
  for i = 0; i < entry.children.length(); i = i + 1 {
    self.collect_dfs_ring(entry.children[i], counter, dfs_pos, out)
  }
}

///|
fn compare_ring_items(a : RingItem, b : RingItem) -> Int32 {
  let a_pos = a.tab_index > 0
  let b_pos = b.tab_index > 0
  if a_pos && !b_pos {
    return -1
  }
  if !a_pos && b_pos {
    return 1
  }
  if a_pos && b_pos && a.tab_index != b.tab_index {
    return if a.tab_index < b.tab_index { -1 } else { 1 }
  }
  if a.dfs_order < b.dfs_order {
    -1
  } else if a.dfs_order > b.dfs_order {
    1
  } else {
    0
  }
}

///|
fn FocusManager::build_focus_ring_with_dfs(
  self : FocusManager,
) -> (Array[RingItem], Map[FocusId, Int32]) {
  let items : Array[RingItem] = []
  let dfs_pos : Map[FocusId, Int32] = Map([])
  let counter : Ref[Int32] = { val: 0 }
  match self.active_domain_root() {
    Some(container) =>
      self.collect_dfs_ring(container, counter, dfs_pos, items)
    None =>
      for i = 0; i < self.root_children.length(); i = i + 1 {
        self.collect_dfs_ring(self.root_children[i], counter, dfs_pos, items)
      }
  }
  items.sort_by(compare_ring_items)
  (items, dfs_pos)
}

///|
/// Computes the deterministic `FocusRing` for the current active domain:
/// positive `tab_index` values ascending (ties by logical pre-order DFS),
/// followed by `tab_index == 0` in logical pre-order DFS.
pub fn FocusManager::focus_ring(self : FocusManager) -> Array[FocusId] {
  let (items, _) = self.build_focus_ring_with_dfs()
  let out : Array[FocusId] = []
  for i = 0; i < items.length(); i = i + 1 {
    out.push(items[i].id)
  }
  out
}

///|
/// Advances focus forward along the current `FocusRing` (`Tab`).
pub fn FocusManager::focus_next(self : FocusManager) -> FocusId? {
  let (items, dfs_pos) = self.build_focus_ring_with_dfs()
  let len = items.length()
  if len == 0 {
    return None
  }
  let target : FocusId = match self.focused {
    Some(cur) => {
      let mut found_idx : Int32 = -1
      for i = 0; i < len; i = i + 1 {
        if items[i].id == cur {
          found_idx = i
          break
        }
      }
      if found_idx >= 0 {
        items[(found_idx + 1) % len].id
      } else {
        match dfs_pos.get(cur) {
          Some(cur_dfs) => {
            let mut picked = items[0].id
            for i = 0; i < len; i = i + 1 {
              if items[i].dfs_order > cur_dfs {
                picked = items[i].id
                break
              }
            }
            picked
          }
          None => items[0].id
        }
      }
    }
    None => items[0].id
  }
  ignore(self.set_focus_internal(Some(target), FocusReason::Tab))
  Some(target)
}

///|
/// Moves focus backward along the current `FocusRing` (`Shift+Tab`).
pub fn FocusManager::focus_prev(self : FocusManager) -> FocusId? {
  let (items, dfs_pos) = self.build_focus_ring_with_dfs()
  let len = items.length()
  if len == 0 {
    return None
  }
  let target : FocusId = match self.focused {
    Some(cur) => {
      let mut found_idx : Int32 = -1
      for i = 0; i < len; i = i + 1 {
        if items[i].id == cur {
          found_idx = i
          break
        }
      }
      if found_idx >= 0 {
        items[(found_idx - 1 + len) % len].id
      } else {
        match dfs_pos.get(cur) {
          Some(cur_dfs) => {
            let mut picked = items[len - 1].id
            for i = len - 1; i >= 0; i = i - 1 {
              if items[i].dfs_order < cur_dfs {
                picked = items[i].id
                break
              }
            }
            picked
          }
          None => items[len - 1].id
        }
      }
    }
    None => items[len - 1].id
  }
  ignore(self.set_focus_internal(Some(target), FocusReason::ShiftTab))
  Some(target)
}

///|
fn FocusManager::capture_restore_snapshot(
  self : FocusManager,
) -> TrapRestoreSnapshot {
  let restore_node = self.focused
  let ancestors : Array[FocusId] = []
  let ancestor_child_indices : Array[Int32] = []
  let mut parent_child_index : Int32 = -1
  let mut ring_index : Int32 = -1
  match restore_node {
    Some(rn) => {
      let ring = self.focus_ring()
      ring_index = index_of_focus_id(ring, rn)
      match self.get_node(rn) {
        Some(rne) => {
          parent_child_index = match rne.parent {
            Some(p) =>
              match self.get_node(p) {
                Some(pe) => index_of_focus_id(pe.children, rn)
                None => -1
              }
            None => index_of_focus_id(self.root_children, rn)
          }
          let mut cur_parent = rne.parent
          while cur_parent is Some(anc) {
            ancestors.push(anc)
            match self.get_node(anc) {
              Some(ae) => {
                let anc_idx = match ae.parent {
                  Some(gp) =>
                    match self.get_node(gp) {
                      Some(gpe) => index_of_focus_id(gpe.children, anc)
                      None => -1
                    }
                  None => index_of_focus_id(self.root_children, anc)
                }
                ancestor_child_indices.push(anc_idx)
                cur_parent = ae.parent
              }
              None => {
                ancestor_child_indices.push(-1)
                cur_parent = None
              }
            }
          }
        }
        None => ()
      }
    }
    None => ()
  }
  {
    restore_node,
    ancestors,
    parent_child_index,
    ancestor_child_indices,
    ring_index,
  }
}

///|
/// Pushes a nested `FocusTrap` scoped to `container`'s subtree, saving the
/// previous focus snapshot and moving focus into the trap.
///
/// While active:
/// - `Tab` / `Shift+Tab` and programmatic `focus()` are constrained to
///   `container`'s subtree;
/// - Background `ShortcutScope::Node` and outer `ShortcutScope::Trap`
///   shortcuts are strictly blocked;
/// - `ShortcutScope::Global` shortcuts remain lowest-specificity fallback
///   unless `block_global_shortcuts=true`.
pub fn FocusManager::push_trap(
  self : FocusManager,
  container : FocusId,
  initial_focus? : FocusId,
  restore_on_pop? : Bool = true,
  block_global_shortcuts? : Bool = false,
  scope? : @delta.OwnerScope,
) -> TrapId {
  if !self.is_alive(container) {
    return TrapId::none()
  }
  let child_scope : @delta.OwnerScope? = match self.acquire_child_scope(scope) {
    Attached(cs) => Some(cs)
    Detached => None
    Rejected => return TrapId::none()
  }
  let snapshot = self.capture_restore_snapshot()
  let scope_id = match child_scope {
    Some(cs) => Some(cs.id())
    None => None
  }
  let entry : TrapEntry = {
    container,
    restore_on_pop,
    block_global_shortcuts,
    snapshot,
    inherited_snapshots: [],
    scope_id,
  }
  let (index, gen) = self.traps.alloc(entry)
  let tid : TrapId = { index, gen }
  self.trap_stack.push(tid)
  match child_scope {
    Some(cs) => {
      self.active_child_scopes = self.active_child_scopes + 1
      cs.on_cleanup(() => ignore(self.remove_trap_internal(tid, true)))
    }
    None => ()
  }

  // Enter focus into the newly activated trap subtree.
  let entry_target : FocusId? = match initial_focus {
    Some(init) =>
      if self.is_effectively_focusable(init) {
        Some(init)
      } else {
        self.first_trap_entry_target(container)
      }
    None => self.first_trap_entry_target(container)
  }
  ignore(self.set_focus_internal(entry_target, FocusReason::TrapEnter))
  tid
}

///|
fn FocusManager::first_trap_entry_target(
  self : FocusManager,
  container : FocusId,
) -> FocusId? {
  let ring = self.focus_ring()
  if !ring.is_empty() {
    Some(ring[0])
  } else if self.is_effectively_focusable(container) {
    Some(container)
  } else {
    None
  }
}

///|
/// Idempotently removes a trap (top or nested non-top). If removing the top
/// trap with `restore_on_pop=true`, restores the saved focus or deterministically
/// falls back to the nearest valid neighbor in the newly active domain.
pub fn FocusManager::pop_trap(self : FocusManager, id : TrapId) -> Bool {
  if !id.is_valid() {
    return false
  }
  self.remove_trap_internal(id, false)
}

///|
/// Pops the currently active top trap, if any.
pub fn FocusManager::pop_top_trap(self : FocusManager) -> Bool {
  match self.active_trap() {
    Some(tid) => self.remove_trap_internal(tid, false)
    None => false
  }
}

///|
fn FocusManager::remove_trap_entry_only(
  self : FocusManager,
  tid : TrapId,
  from_scope_cleanup : Bool,
  scopes_to_dispose : Array[@delta.ScopeId],
) -> TrapEntry? {
  let stack_idx = remove_trap_id_from_array(self.trap_stack, tid)
  let entry = match self.traps.remove(tid.index, tid.gen) {
    None => return None
    Some(e) => e
  }
  // If a non-top trap was removed, append its full restore snapshot chain
  // (nearest -> farthest) onto the trap immediately above it so closing upper
  // traps preserves exact stack order across arbitrary depth and removal orders.
  if stack_idx >= 0 && stack_idx < self.trap_stack.length() {
    let upper_id = self.trap_stack[stack_idx]
    match self.traps.get(upper_id.index, upper_id.gen) {
      Some(upper) => {
        if entry.restore_on_pop {
          upper.inherited_snapshots.push(entry.snapshot)
        }
        for i = 0; i < entry.inherited_snapshots.length(); i = i + 1 {
          upper.inherited_snapshots.push(entry.inherited_snapshots[i])
        }
      }
      None => ()
    }
  }
  // Remove shortcuts scoped specifically to this trap.
  let shortcuts_to_remove : Array[ShortcutId] = []
  self.shortcuts.each_alive((idx, gen, se) => {
    match se.scope {
      Trap(t) => if t == tid { shortcuts_to_remove.push({ index: idx, gen }) }
      _ => ()
    }
  })
  for i = 0; i < shortcuts_to_remove.length(); i = i + 1 {
    ignore(self.remove_shortcut_internal(shortcuts_to_remove[i], false))
  }
  match entry.scope_id {
    Some(sid) => {
      entry.scope_id = None
      self.active_child_scopes = self.active_child_scopes - 1
      if !from_scope_cleanup {
        scopes_to_dispose.push(sid)
      }
    }
    None => ()
  }
  Some(entry)
}

///|
fn FocusManager::remove_trap_internal(
  self : FocusManager,
  tid : TrapId,
  from_scope_cleanup : Bool,
) -> Bool {
  let was_top = match self.active_trap() {
    Some(top_id) => top_id == tid
    None => false
  }
  let scopes_to_dispose : Array[@delta.ScopeId] = []
  let entry = match
    self.remove_trap_entry_only(tid, from_scope_cleanup, scopes_to_dispose) {
    None => return false
    Some(e) => e
  }
  for i = 0; i < scopes_to_dispose.length(); i = i + 1 {
    self.rt.dispose_scope(scopes_to_dispose[i])
  }
  if was_top && entry.restore_on_pop {
    let target = self.find_restore_target(entry)
    ignore(self.set_focus_internal(target, FocusReason::TrapRestore))
  }
  true
}

///|
fn FocusManager::first_focusable_in_subtree(
  self : FocusManager,
  node : FocusId,
  exclude_subtree : FocusId,
) -> FocusId? {
  if node == exclude_subtree {
    return None
  }
  let entry = match self.get_node(node) {
    None => return None
    Some(e) => e
  }
  if !entry.enabled || !self.is_entry_self_visible(entry) {
    return None
  }
  if self.is_effectively_focusable(node) && entry.tab_index >= 0 {
    return Some(node)
  }
  for i = 0; i < entry.children.length(); i = i + 1 {
    match self.first_focusable_in_subtree(entry.children[i], exclude_subtree) {
      Some(found) => return Some(found)
      None => ()
    }
  }
  if self.is_effectively_focusable(node) {
    Some(node)
  } else {
    None
  }
}

///|
fn FocusManager::find_neighbor_in_siblings(
  self : FocusManager,
  siblings : Array[FocusId],
  orig_index : Int32,
  skip_node : FocusId?,
  exclude_subtree : FocusId,
) -> FocusId? {
  let len = siblings.length()
  if len == 0 {
    return None
  }
  let start_fwd = if orig_index < 0 {
    0
  } else if orig_index > len {
    len
  } else {
    orig_index
  }
  // Successors first (orig_index .. len-1).
  for i = start_fwd; i < len; i = i + 1 {
    let sib = siblings[i]
    if skip_node == Some(sib) {
      continue
    }
    match self.first_focusable_in_subtree(sib, exclude_subtree) {
      Some(found) => return Some(found)
      None => ()
    }
  }
  // Predecessors next (min(orig_index - 1, len - 1) .. 0).
  let start_bwd = if orig_index - 1 < len { orig_index - 1 } else { len - 1 }
  for i = start_bwd; i >= 0; i = i - 1 {
    let sib = siblings[i]
    if skip_node == Some(sib) {
      continue
    }
    match self.first_focusable_in_subtree(sib, exclude_subtree) {
      Some(found) => return Some(found)
      None => ()
    }
  }
  None
}

///|
fn FocusManager::find_neighbor_fallback_from_snapshot(
  self : FocusManager,
  snap : TrapRestoreSnapshot,
  exclude_subtree : FocusId,
) -> FocusId? {
  // 2. Remaining siblings of original parent (successors -> predecessors).
  if snap.restore_node is Some(_) {
    let siblings : Array[FocusId]? = if snap.ancestors.is_empty() {
      Some(self.root_children)
    } else {
      match self.get_node(snap.ancestors[0]) {
        Some(pe) =>
          if self.is_effectively_enabled_and_visible(snap.ancestors[0]) {
            Some(pe.children)
          } else {
            None
          }
        None => None
      }
    }
    match siblings {
      Some(sibs) =>
        match
          self.find_neighbor_in_siblings(
            sibs,
            snap.parent_child_index,
            snap.restore_node,
            exclude_subtree,
          ) {
          Some(found) => return Some(found)
          None => ()
        }
      None => ()
    }
  }
  // 3. Walk ancestors upward and check each ancestor's neighbor siblings.
  let anc_len = snap.ancestors.length()
  for k = 0; k < anc_len; k = k + 1 {
    let anc = snap.ancestors[k]
    let anc_idx = snap.ancestor_child_indices[k]
    let parent_sibs : Array[FocusId]? = if k + 1 < anc_len {
      match self.get_node(snap.ancestors[k + 1]) {
        Some(gpe) =>
          if self.is_effectively_enabled_and_visible(snap.ancestors[k + 1]) {
            Some(gpe.children)
          } else {
            None
          }
        None => None
      }
    } else {
      Some(self.root_children)
    }
    match parent_sibs {
      Some(sibs) =>
        match
          self.find_neighbor_in_siblings(
            sibs,
            anc_idx,
            Some(anc),
            exclude_subtree,
          ) {
          Some(found) => return Some(found)
          None => ()
        }
      None => ()
    }
  }
  None
}

///|
fn FocusManager::find_restore_target(
  self : FocusManager,
  entry : TrapEntry,
) -> FocusId? {
  // Build full snapshot chain ordered nearest -> farthest.
  let chain : Array[TrapRestoreSnapshot] = [entry.snapshot]
  for i = 0; i < entry.inherited_snapshots.length(); i = i + 1 {
    chain.push(entry.inherited_snapshots[i])
  }
  // Pass 1: exact surviving restore_node from nearest to farthest.
  for i = 0; i < chain.length(); i = i + 1 {
    match chain[i].restore_node {
      Some(rn) =>
        if self.is_effectively_focusable(rn) {
          return Some(rn)
        }
      None => ()
    }
  }
  // Pass 2: sibling & ancestor-sibling neighbor fallback from nearest to farthest.
  for i = 0; i < chain.length(); i = i + 1 {
    match self.find_neighbor_fallback_from_snapshot(chain[i], entry.container) {
      Some(found) => return Some(found)
      None => ()
    }
  }
  // Pass 3: new active domain FocusRing nearest index -> first item -> None.
  let full_ring = self.focus_ring()
  if full_ring.is_empty() {
    return None
  }
  let outside_ring : Array[FocusId] = []
  for i = 0; i < full_ring.length(); i = i + 1 {
    if !self.is_in_subtree(full_ring[i], entry.container) {
      outside_ring.push(full_ring[i])
    }
  }
  let ring = if outside_ring.is_empty() { full_ring } else { outside_ring }
  let mut ring_idx : Int32 = -1
  for i = 0; i < chain.length(); i = i + 1 {
    if chain[i].ring_index >= 0 {
      ring_idx = chain[i].ring_index
      break
    }
  }
  if ring_idx >= 0 {
    let idx = if ring_idx < ring.length() { ring_idx } else { ring.length() - 1 }
    Some(ring[idx])
  } else {
    Some(ring[0])
  }
}

///|
/// Creates a `RovingGroup` supporting `Horizontal`, `Vertical`, or
/// `Grid(columns~)` arrow-key navigation plus `Home` / `End`.
///
/// When `manage_tab_index=true` (default), the active item carries
/// `tab_index = 0` while all other group members carry `tab_index = -1`,
/// giving toolbars and lists single-Tab entry and exit.
pub fn FocusManager::create_roving_group(
  self : FocusManager,
  orientation : RovingOrientation,
  wrap? : Bool = true,
  manage_tab_index? : Bool = true,
  items? : Array[FocusId] = [],
  scope? : @delta.OwnerScope,
) -> RovingGroupId {
  let child_scope : @delta.OwnerScope? = match self.acquire_child_scope(scope) {
    Attached(cs) => Some(cs)
    Detached => None
    Rejected => return RovingGroupId::none()
  }
  let valid_items : Array[FocusId] = []
  for i = 0; i < items.length(); i = i + 1 {
    if self.is_alive(items[i]) && index_of_focus_id(valid_items, items[i]) < 0 {
      valid_items.push(items[i])
    }
  }
  let scope_id = match child_scope {
    Some(cs) => Some(cs.id())
    None => None
  }
  let group : RovingGroupEntry = {
    orientation,
    wrap,
    manage_tab_index,
    items: valid_items,
    active_item: None,
    scope_id,
  }
  group.active_item = self.pick_initial_roving_active(group)
  self.sync_roving_tab_indices(group)
  let (index, gen) = self.roving_groups.alloc(group)
  let gid : RovingGroupId = { index, gen }
  match child_scope {
    Some(cs) => {
      self.active_child_scopes = self.active_child_scopes + 1
      cs.on_cleanup(() => ignore(self.remove_roving_group_internal(gid, true)))
    }
    None => ()
  }
  gid
}

///|
pub fn FocusManager::remove_roving_group(
  self : FocusManager,
  id : RovingGroupId,
) -> Bool {
  if !id.is_valid() {
    return false
  }
  self.remove_roving_group_internal(id, false)
}

///|
fn FocusManager::remove_roving_group_internal(
  self : FocusManager,
  id : RovingGroupId,
  from_scope_cleanup : Bool,
) -> Bool {
  let entry = match self.roving_groups.remove(id.index, id.gen) {
    None => return false
    Some(e) => e
  }
  match entry.scope_id {
    Some(sid) => {
      entry.scope_id = None
      self.active_child_scopes = self.active_child_scopes - 1
      if !from_scope_cleanup {
        self.rt.dispose_scope(sid)
      }
    }
    None => ()
  }
  true
}

///|
fn FocusManager::pick_initial_roving_active(
  self : FocusManager,
  group : RovingGroupEntry,
) -> FocusId? {
  // If current focus is already in the group, prefer it.
  match self.focused {
    Some(f) =>
      if index_of_focus_id(group.items, f) >= 0 &&
        self.is_intrinsically_focusable(f) {
        return Some(f)
      }
    None => ()
  }
  for i = 0; i < group.items.length(); i = i + 1 {
    if self.is_intrinsically_focusable(group.items[i]) {
      return Some(group.items[i])
    }
  }
  None
}

///|
fn FocusManager::find_roving_neighbor(
  self : FocusManager,
  group : RovingGroupEntry,
  removed_idx : Int32,
) -> FocusId? {
  let len = group.items.length()
  if len == 0 {
    return None
  }
  let start = if removed_idx < 0 {
    0
  } else if removed_idx >= len {
    len - 1
  } else {
    removed_idx
  }
  for i = start; i < len; i = i + 1 {
    if self.is_intrinsically_focusable(group.items[i]) {
      return Some(group.items[i])
    }
  }
  for i = start - 1; i >= 0; i = i - 1 {
    if self.is_intrinsically_focusable(group.items[i]) {
      return Some(group.items[i])
    }
  }
  None
}

///|
fn FocusManager::find_roving_neighbor_in_domain(
  self : FocusManager,
  group : RovingGroupEntry,
  removed_idx : Int32,
) -> FocusId? {
  let len = group.items.length()
  if len == 0 {
    return None
  }
  let start = if removed_idx < 0 {
    0
  } else if removed_idx >= len {
    len - 1
  } else {
    removed_idx
  }
  for i = start; i < len; i = i + 1 {
    if self.is_effectively_focusable(group.items[i]) {
      return Some(group.items[i])
    }
  }
  for i = start - 1; i >= 0; i = i - 1 {
    if self.is_effectively_focusable(group.items[i]) {
      return Some(group.items[i])
    }
  }
  None
}

///|
fn FocusManager::sync_roving_tab_indices(
  self : FocusManager,
  group : RovingGroupEntry,
) -> Unit {
  if !group.manage_tab_index {
    return
  }
  let mut active : FocusId? = match group.active_item {
    Some(a) =>
      if index_of_focus_id(group.items, a) >= 0 &&
        self.is_intrinsically_focusable(a) {
        Some(a)
      } else {
        None
      }
    None => None
  }
  if active is None {
    for i = 0; i < group.items.length(); i = i + 1 {
      if self.is_intrinsically_focusable(group.items[i]) {
        active = Some(group.items[i])
        break
      }
    }
  }
  for i = 0; i < group.items.length(); i = i + 1 {
    let item = group.items[i]
    match self.get_node(item) {
      Some(ne) =>
        ne.tab_index = if active == Some(item) { 0 } else { -1 }
      None => ()
    }
  }
}

///|
pub fn FocusManager::set_roving_items(
  self : FocusManager,
  id : RovingGroupId,
  items : Array[FocusId],
) -> Bool {
  let group = match self.roving_groups.get(id.index, id.gen) {
    None => return false
    Some(g) => g
  }
  let prev_active = group.active_item
  let prev_idx = match prev_active {
    Some(a) => index_of_focus_id(group.items, a)
    None => -1
  }
  group.items.clear()
  for i = 0; i < items.length(); i = i + 1 {
    if self.is_alive(items[i]) && index_of_focus_id(group.items, items[i]) < 0 {
      group.items.push(items[i])
    }
  }
  let still_present = match prev_active {
    Some(a) => index_of_focus_id(group.items, a) >= 0
    None => false
  }
  if !still_present {
    group.active_item = if prev_idx >= 0 {
      self.find_roving_neighbor(group, prev_idx)
    } else {
      self.pick_initial_roving_active(group)
    }
  }
  self.sync_roving_tab_indices(group)
  true
}

///|
pub fn FocusManager::add_roving_item(
  self : FocusManager,
  id : RovingGroupId,
  item : FocusId,
) -> Bool {
  if !self.is_alive(item) {
    return false
  }
  let group = match self.roving_groups.get(id.index, id.gen) {
    None => return false
    Some(g) => g
  }
  if index_of_focus_id(group.items, item) >= 0 {
    return true
  }
  group.items.push(item)
  if group.active_item is None {
    group.active_item = self.pick_initial_roving_active(group)
  }
  self.sync_roving_tab_indices(group)
  true
}

///|
pub fn FocusManager::remove_roving_item(
  self : FocusManager,
  id : RovingGroupId,
  item : FocusId,
) -> Bool {
  let group = match self.roving_groups.get(id.index, id.gen) {
    None => return false
    Some(g) => g
  }
  let idx = remove_focus_id_from_array(group.items, item)
  if idx < 0 {
    return false
  }
  if group.active_item == Some(item) {
    group.active_item = self.find_roving_neighbor(group, idx)
  }
  self.sync_roving_tab_indices(group)
  true
}

///|
pub fn FocusManager::roving_active_item(
  self : FocusManager,
  id : RovingGroupId,
) -> FocusId? {
  match self.roving_groups.get(id.index, id.gen) {
    Some(g) => g.active_item
    None => None
  }
}

///|
pub fn FocusManager::set_roving_active_item(
  self : FocusManager,
  id : RovingGroupId,
  item : FocusId,
) -> Bool {
  let group = match self.roving_groups.get(id.index, id.gen) {
    None => return false
    Some(g) => g
  }
  if index_of_focus_id(group.items, item) < 0 {
    return false
  }
  group.active_item = Some(item)
  self.sync_roving_tab_indices(group)
  true
}

///|
pub fn FocusManager::roving_items(
  self : FocusManager,
  id : RovingGroupId,
) -> Array[FocusId] {
  match self.roving_groups.get(id.index, id.gen) {
    Some(g) => g.items.copy()
    None => []
  }
}

///|
fn FocusManager::find_roving_group_for_node(
  self : FocusManager,
  node : FocusId,
) -> RovingGroupEntry? {
  let mut found : RovingGroupEntry? = None
  self.roving_groups.each_alive((_, _, group) => {
    if found is None && index_of_focus_id(group.items, node) >= 0 {
      found = Some(group)
    }
  })
  found
}

///|
fn FocusManager::step_linear_roving(
  self : FocusManager,
  group : RovingGroupEntry,
  cur_idx : Int32,
  delta : Int32,
) -> FocusId? {
  let len = group.items.length()
  if len <= 1 {
    return None
  }
  let mut idx = cur_idx
  for step = 0; step < len; step = step + 1 {
    let next = idx + delta
    if next < 0 || next >= len {
      if !group.wrap {
        return None
      }
      idx = (next % len + len) % len
    } else {
      idx = next
    }
    if idx == cur_idx {
      return None
    }
    let cand = group.items[idx]
    if self.is_effectively_focusable(cand) {
      return Some(cand)
    }
  }
  None
}

///|
fn FocusManager::step_grid_vertical_roving(
  self : FocusManager,
  group : RovingGroupEntry,
  cur_idx : Int32,
  cols : Int32,
  delta_rows : Int32,
) -> FocusId? {
  let len = group.items.length()
  if len <= 1 || cols <= 0 {
    return None
  }
  let col = cur_idx % cols
  let max_steps = (len + cols - 1) / cols + 1
  let mut idx = cur_idx
  for step = 0; step < max_steps; step = step + 1 {
    let next = idx + delta_rows * cols
    if next < 0 {
      if !group.wrap {
        return None
      }
      // Wrap to the lowest existing row in the same column.
      let last_row = (len - 1 - col) / cols
      idx = col + last_row * cols
    } else if next >= len {
      if !group.wrap {
        return None
      }
      // Wrap to the top row of the same column.
      idx = col
    } else {
      idx = next
    }
    if idx == cur_idx {
      return None
    }
    let cand = group.items[idx]
    if self.is_effectively_focusable(cand) {
      return Some(cand)
    }
  }
  None
}

///|
fn FocusManager::try_roving_navigation(
  self : FocusManager,
  cur : FocusId,
  event : KeyEvent,
) -> (Bool, Bool) {
  // Returns (recognized_axis_key, focus_moved)
  if !event.modifiers.is_empty() {
    return (false, false)
  }
  let group = match self.find_roving_group_for_node(cur) {
    None => return (false, false)
    Some(g) => g
  }
  let cur_idx = index_of_focus_id(group.items, cur)
  if cur_idx < 0 {
    return (false, false)
  }
  let target : (Bool, FocusId?) = match (group.orientation, event.key) {
    (Horizontal, ArrowRight) => (true, self.step_linear_roving(group, cur_idx, 1))
    (Horizontal, ArrowLeft) => (true, self.step_linear_roving(group, cur_idx, -1))
    (Vertical, ArrowDown) => (true, self.step_linear_roving(group, cur_idx, 1))
    (Vertical, ArrowUp) => (true, self.step_linear_roving(group, cur_idx, -1))
    (Grid(columns=_), ArrowRight) =>
      (true, self.step_linear_roving(group, cur_idx, 1))
    (Grid(columns=_), ArrowLeft) =>
      (true, self.step_linear_roving(group, cur_idx, -1))
    (Grid(columns~), ArrowDown) =>
      (true, self.step_grid_vertical_roving(group, cur_idx, columns, 1))
    (Grid(columns~), ArrowUp) =>
      (true, self.step_grid_vertical_roving(group, cur_idx, columns, -1))
    (_, Home) => {
      let mut first : FocusId? = None
      for i = 0; i < group.items.length(); i = i + 1 {
        if self.is_effectively_focusable(group.items[i]) {
          first = Some(group.items[i])
          break
        }
      }
      (true, first)
    }
    (_, End) => {
      let mut last : FocusId? = None
      for i = group.items.length() - 1; i >= 0; i = i - 1 {
        if self.is_effectively_focusable(group.items[i]) {
          last = Some(group.items[i])
          break
        }
      }
      (true, last)
    }
    _ => (false, None)
  }
  let (recognized, maybe_next) = target
  if !recognized {
    return (false, false)
  }
  match maybe_next {
    Some(next_id) =>
      if next_id != cur {
        let moved = self.set_focus_internal(Some(next_id), FocusReason::Roving)
        (true, moved)
      } else {
        (true, false)
      }
    None => (true, false)
  }
}

///|
/// Registers a global focus change listener.
pub fn FocusManager::on_focus_change(
  self : FocusManager,
  handler : (FocusChangeEvent) -> Unit,
  scope? : @delta.OwnerScope,
) -> FocusListenerId {
  let child_scope : @delta.OwnerScope? = match self.acquire_child_scope(scope) {
    Attached(cs) => Some(cs)
    Detached => None
    Rejected => return FocusListenerId::none()
  }
  let scope_id = match child_scope {
    Some(cs) => Some(cs.id())
    None => None
  }
  let (index, gen) = self.focus_listeners.alloc({
    target: FocusListenerTarget::Global(handler),
    scope_id,
  })
  let lid : FocusListenerId = { index, gen }
  self.global_focus_listeners.push(lid)
  match child_scope {
    Some(cs) => {
      self.active_child_scopes = self.active_child_scopes + 1
      cs.on_cleanup(() => {
        ignore(self.remove_focus_listener_internal(lid, true))
      })
    }
    None => ()
  }
  lid
}

///|
/// Registers a per-node `Focus` / `Blur` listener.
pub fn FocusManager::on_node_focus(
  self : FocusManager,
  node : FocusId,
  handler : (FocusChangeKind) -> Unit,
  scope? : @delta.OwnerScope,
) -> FocusListenerId {
  if !self.is_alive(node) {
    return FocusListenerId::none()
  }
  let child_scope : @delta.OwnerScope? = match self.acquire_child_scope(scope) {
    Attached(cs) => Some(cs)
    Detached => None
    Rejected => return FocusListenerId::none()
  }
  let scope_id = match child_scope {
    Some(cs) => Some(cs.id())
    None => None
  }
  let (index, gen) = self.focus_listeners.alloc({
    target: FocusListenerTarget::Node(node, handler),
    scope_id,
  })
  let lid : FocusListenerId = { index, gen }
  match self.node_focus_listeners.get(node) {
    Some(bucket) => bucket.push(lid)
    None => self.node_focus_listeners.set(node, [lid])
  }
  match child_scope {
    Some(cs) => {
      self.active_child_scopes = self.active_child_scopes + 1
      cs.on_cleanup(() => {
        ignore(self.remove_focus_listener_internal(lid, true))
      })
    }
    None => ()
  }
  lid
}

///|
pub fn FocusManager::off_focus_listener(
  self : FocusManager,
  id : FocusListenerId,
) -> Bool {
  if !id.is_valid() {
    return false
  }
  self.remove_focus_listener_internal(id, false)
}

///|
fn FocusManager::remove_focus_listener_internal(
  self : FocusManager,
  id : FocusListenerId,
  from_scope_cleanup : Bool,
) -> Bool {
  let entry = match self.focus_listeners.remove(id.index, id.gen) {
    None => return false
    Some(e) => e
  }
  match entry.target {
    Global(_) =>
      ignore(remove_focus_listener_from_array(self.global_focus_listeners, id))
    Node(nid, _) =>
      match self.node_focus_listeners.get(nid) {
        Some(bucket) => {
          ignore(remove_focus_listener_from_array(bucket, id))
          if bucket.is_empty() {
            self.node_focus_listeners.remove(nid)
          }
        }
        None => ()
      }
  }
  match entry.scope_id {
    Some(sid) => {
      entry.scope_id = None
      self.active_child_scopes = self.active_child_scopes - 1
      if !from_scope_cleanup {
        self.rt.dispose_scope(sid)
      }
    }
    None => ()
  }
  true
}

///|
/// Registers a user keyboard event listener on `node`.
/// Set `capture=true` to fire during Phase 2a (capture, domain root -> target);
/// leave `capture=false` (default) to fire during Phase 2b (target user) or
/// Phase 2d (ancestor bubble).
/// Omit `kind` to receive all `KeyEventKind` phases (`Down`, `Repeat`, `Up`).
pub fn FocusManager::on_key(
  self : FocusManager,
  node : FocusId,
  handler : (KeyEventContext) -> Unit,
  kind? : KeyEventKind,
  capture? : Bool = false,
  scope? : @delta.OwnerScope,
) -> KeyListenerId {
  if !self.is_alive(node) {
    return KeyListenerId::none()
  }
  let child_scope : @delta.OwnerScope? = match self.acquire_child_scope(scope) {
    Attached(cs) => Some(cs)
    Detached => None
    Rejected => return KeyListenerId::none()
  }
  let scope_id = match child_scope {
    Some(cs) => Some(cs.id())
    None => None
  }
  let (index, gen) = self.key_listeners.alloc({
    node,
    kind,
    capture,
    is_default: false,
    callback: handler,
    scope_id,
  })
  let lid : KeyListenerId = { index, gen }
  match self.node_key_listeners.get(node) {
    Some(bucket) => bucket.push(lid)
    None => self.node_key_listeners.set(node, [lid])
  }
  match child_scope {
    Some(cs) => {
      self.active_child_scopes = self.active_child_scopes + 1
      cs.on_cleanup(() => ignore(self.remove_key_listener_internal(lid, true)))
    }
    None => ()
  }
  lid
}

///|
/// Registers the per-node built-in widget default keyboard handler for `node`,
/// invoked during Phase 2c (after capture and target user listeners, before
/// ancestor bubbling) only when the event was not consumed, default-prevented,
/// or immediate-propagation-stopped.
///
/// Each node holds at most one default key handler slot; calling this again on
/// the same live node replaces the previous slot. Rejects dead nodes or
/// dead/foreign/`DISPOSING` scopes without allocating state or disturbing any
/// existing handler.
pub fn FocusManager::set_default_key_handler(
  self : FocusManager,
  node : FocusId,
  handler : (KeyEventContext) -> Unit,
  kind? : KeyEventKind,
  scope? : @delta.OwnerScope,
) -> KeyListenerId {
  if !self.is_alive(node) {
    return KeyListenerId::none()
  }
  let child_scope : @delta.OwnerScope? = match self.acquire_child_scope(scope) {
    Attached(cs) => Some(cs)
    Detached => None
    Rejected => return KeyListenerId::none()
  }
  match self.node_default_key_listener.get(node) {
    Some(old_id) => ignore(self.remove_key_listener_internal(old_id, false))
    None => ()
  }
  let scope_id = match child_scope {
    Some(cs) => Some(cs.id())
    None => None
  }
  let (index, gen) = self.key_listeners.alloc({
    node,
    kind,
    capture: false,
    is_default: true,
    callback: handler,
    scope_id,
  })
  let lid : KeyListenerId = { index, gen }
  self.node_default_key_listener.set(node, lid)
  match child_scope {
    Some(cs) => {
      self.active_child_scopes = self.active_child_scopes + 1
      cs.on_cleanup(() => ignore(self.remove_key_listener_internal(lid, true)))
    }
    None => ()
  }
  lid
}

///|
pub fn FocusManager::off_key(self : FocusManager, id : KeyListenerId) -> Bool {
  if !id.is_valid() {
    return false
  }
  self.remove_key_listener_internal(id, false)
}

///|
fn FocusManager::remove_key_listener_internal(
  self : FocusManager,
  id : KeyListenerId,
  from_scope_cleanup : Bool,
) -> Bool {
  let entry = match self.key_listeners.remove(id.index, id.gen) {
    None => return false
    Some(e) => e
  }
  if entry.is_default {
    if self.node_default_key_listener.get(entry.node) == Some(id) {
      self.node_default_key_listener.remove(entry.node)
    }
  } else {
    match self.node_key_listeners.get(entry.node) {
      Some(bucket) => {
        ignore(remove_key_listener_from_array(bucket, id))
        if bucket.is_empty() {
          self.node_key_listeners.remove(entry.node)
        }
      }
      None => ()
    }
  }
  match entry.scope_id {
    Some(sid) => {
      entry.scope_id = None
      self.active_child_scopes = self.active_child_scopes - 1
      if !from_scope_cleanup {
        self.rt.dispose_scope(sid)
      }
    }
    None => ()
  }
  true
}

///|
/// Registers a platform-aware keyboard shortcut with explicit scope, pipeline
/// phase (`BeforeCapture` or `AfterBubble`), priority (`priority` descending,
/// then specificity `Node(deeper)` > `Node(shallower)` > `Trap(top)` >
/// `Global`, then registration order), IME suspension flag, and editable text
/// editor input filter (`D-02`, `D-03`).
pub fn FocusManager::register_shortcut(
  self : FocusManager,
  combo : ShortcutCombo,
  handler : (ShortcutContext) -> Unit,
  target? : ShortcutScope = ShortcutScope::Global,
  phase? : ShortcutPhase = ShortcutPhase::BeforeCapture,
  priority? : Int32 = 0,
  ignore_during_ime? : Bool = true,
  editor_filter? : EditorShortcutFilter = EditorShortcutFilter::AllowAll,
  scope? : @delta.OwnerScope,
) -> ShortcutId {
  match target {
    Node(nid) => if !self.is_alive(nid) { return ShortcutId::none() }
    Trap(tid) => if !self.is_trap_alive(tid) { return ShortcutId::none() }
    Global => ()
  }
  let child_scope : @delta.OwnerScope? = match self.acquire_child_scope(scope) {
    Attached(cs) => Some(cs)
    Detached => None
    Rejected => return ShortcutId::none()
  }
  let scope_id = match child_scope {
    Some(cs) => Some(cs.id())
    None => None
  }
  let order = self.next_shortcut_order
  self.next_shortcut_order = order + 1
  let (index, gen) = self.shortcuts.alloc({
    combo: ShortcutCombo::new(combo.key, modifiers=combo.modifiers),
    scope: target,
    phase,
    priority,
    order,
    ignore_during_ime,
    editor_filter,
    callback: handler,
    scope_id,
  })
  let sid : ShortcutId = { index, gen }
  match child_scope {
    Some(cs) => {
      self.active_child_scopes = self.active_child_scopes + 1
      cs.on_cleanup(() => ignore(self.remove_shortcut_internal(sid, true)))
    }
    None => ()
  }
  sid
}

///|
pub fn FocusManager::unregister_shortcut(
  self : FocusManager,
  id : ShortcutId,
) -> Bool {
  if !id.is_valid() {
    return false
  }
  self.remove_shortcut_internal(id, false)
}

///|
fn FocusManager::remove_shortcut_internal(
  self : FocusManager,
  id : ShortcutId,
  from_scope_cleanup : Bool,
) -> Bool {
  let entry = match self.shortcuts.remove(id.index, id.gen) {
    None => return false
    Some(e) => e
  }
  match entry.scope_id {
    Some(sid) => {
      entry.scope_id = None
      self.active_child_scopes = self.active_child_scopes - 1
      if !from_scope_cleanup {
        self.rt.dispose_scope(sid)
      }
    }
    None => ()
  }
  true
}

///|
fn FocusManager::build_bubble_path(
  self : FocusManager,
  start : FocusId,
  domain_root : FocusId?,
) -> Array[FocusId] {
  let path : Array[FocusId] = []
  let mut cur : FocusId? = Some(start)
  while cur is Some(cid) {
    path.push(cid)
    if domain_root == Some(cid) {
      break
    }
    cur = match self.get_node(cid) {
      Some(e) => e.parent
      None => None
    }
  }
  path
}

///|
/// Returns `true` when `mods` represents a pure platform primary command combo:
/// - `MacOS`: `meta && !ctrl` (`Cmd+<key>`, optionally with `Shift`/`Alt`)
/// - `Windows` (and Linux): `ctrl && !alt && !meta` (explicitly excluding
///   Windows `AltGr = ctrl && alt`).
fn is_primary_command_modifiers(
  platform : PlatformKind,
  mods : @locus.KeyModifiers,
) -> Bool {
  match platform {
    MacOS => mods.meta() && !mods.ctrl()
    Windows => mods.ctrl() && !mods.alt() && !mods.meta()
  }
}

///|
priv struct MatchedShortcut {
  id : ShortcutId
  scope : ShortcutScope
  priority : Int32
  specificity : Int32
  order : Int32
  callback : (ShortcutContext) -> Unit
}

///|
fn compare_matched_shortcuts(
  a : MatchedShortcut,
  b : MatchedShortcut,
) -> Int32 {
  if a.priority != b.priority {
    return if a.priority > b.priority { -1 } else { 1 }
  }
  if a.specificity != b.specificity {
    return if a.specificity > b.specificity { -1 } else { 1 }
  }
  if a.order < b.order {
    -1
  } else if a.order > b.order {
    1
  } else {
    0
  }
}

///|
/// Evaluates all eligible shortcuts registered for `target_phase` against the
/// current active focus path, active `FocusTrap` domain, IME guard, and editor
/// shortcut filter. Returns `(handled, consumed_by_shortcut, default_prevented)`.
fn FocusManager::dispatch_shortcuts_for_phase(
  self : FocusManager,
  event : KeyEvent,
  target_phase : ShortcutPhase,
) -> (Bool, ShortcutId?, Bool) {
  if self.shortcuts.active == 0 {
    return (false, None, false)
  }
  let top_trap = self.active_trap()
  let domain_root = self.active_domain_root()
  let block_global = match top_trap {
    Some(tid) =>
      match self.traps.get(tid.index, tid.gen) {
        Some(te) => te.block_global_shortcuts
        None => false
      }
    None => false
  }
  let active_focus : FocusId? = match self.focused {
    Some(f) => if self.is_effectively_focusable(f) { Some(f) } else { None }
    None => None
  }
  let bubble_path : Array[FocusId] = match active_focus {
    Some(f) => self.build_bubble_path(f, domain_root)
    None => []
  }
  // Map nodes on active shortcut path to their specificity (closer to focused
  // leaf => higher specificity).
  let path_specificity : Map[FocusId, Int32] = Map([])
  let path_len = bubble_path.length()
  if path_len > 0 {
    for i = 0; i < path_len; i = i + 1 {
      // bubble_path[0] is leaf (specificity = 3000 + path_len), ancestors decrease.
      path_specificity.set(bubble_path[i], 3000 + (path_len - i))
    }
  } else {
    match domain_root {
      Some(dr) =>
        if self.is_effectively_enabled_and_visible(dr) {
          path_specificity.set(dr, 3000)
        }
      None => ()
    }
  }
  let ime_composing = match self.is_ime_composing_fn {
    Some(f) => f()
    None => false
  }
  let editable_editor_focused = match self.is_editable_editor_focused_fn {
    Some(f) => f()
    None => false
  }
  let is_primary_cmd = is_primary_command_modifiers(
    self.platform,
    event.modifiers,
  )
  let matches : Array[MatchedShortcut] = []
  self.shortcuts.each_alive((idx, gen, entry) => {
    if entry.phase != target_phase {
      return
    }
    if ime_composing && entry.ignore_during_ime {
      return
    }
    if editable_editor_focused {
      match entry.editor_filter {
        AllowAll => ()
        AllowPrimaryCommandOnly => if !is_primary_cmd { return }
      }
    }
    if !entry.combo.matches(self.platform, event) {
      return
    }
    let spec : Int32? = match entry.scope {
      Node(nid) => path_specificity.get(nid)
      Trap(tid) => if top_trap == Some(tid) { Some(2000) } else { None }
      Global => if block_global { None } else { Some(1000) }
    }
    match spec {
      Some(s) =>
        matches.push({
          id: { index: idx, gen },
          scope: entry.scope,
          priority: entry.priority,
          specificity: s,
          order: entry.order,
          callback: entry.callback,
        })
      None => ()
    }
  })
  matches.sort_by(compare_matched_shortcuts)
  let mut handled = false
  let mut consumed_by_shortcut : ShortcutId? = None
  let mut default_prevented = false
  for i = 0; i < matches.length(); i = i + 1 {
    let m = matches[i]
    if !self.shortcuts.is_alive(m.id.index, m.id.gen) {
      continue
    }
    let ctx = ShortcutContext::new(m.id, m.scope, event, active_focus)
    (m.callback)(ctx)
    if ctx.is_default_prevented() {
      default_prevented = true
    }
    if ctx.is_consumed() {
      handled = true
      consumed_by_shortcut = Some(m.id)
      break
    }
  }
  (handled, consumed_by_shortcut, default_prevented)
}

///|
/// Dispatches a keyboard event through the deterministic multi-phase pipeline:
/// 1. Phase 1 (`BeforeCapture` Shortcuts): Eligible `BeforeCapture` shortcut
///    resolution within the active `FocusTrap` domain ordered by
///    `(priority desc, specificity desc, registration order asc)`;
/// 2. Phase 2a (Capture): Capture listeners (`capture=true`) from active domain
///    root down to the focused target;
/// 3. Phase 2b (Target User Listeners): User listeners (`capture=false`) on the
///    focused target in FIFO order;
/// 4. Phase 2c (Target Widget Default Action): Per-node default handler
///    registered via `set_default_key_handler`, only when not consumed,
///    default-prevented, or immediate-propagation-stopped;
/// 5. Phase 2d (Ancestor Bubble): User listeners (`capture=false`) on active
///    domain ancestors from parent up to domain root if propagation was not
///    stopped;
/// 6. Phase 2e (`AfterBubble` Shortcuts): Eligible `AfterBubble` shortcuts when
///    neither Phase 1 nor Phase 2 consumed the event or called
///    `prevent_default()` (also evaluated when no node is focused so `Global`
///    and active `Trap` fallback shortcuts still fire);
/// 7. Phase 3 (Window Navigation Default): Built-in `Tab`/`Shift+Tab` FocusRing
///    and `RovingGroup` arrow/`Home`/`End` navigation unless consumed or
///    `prevent_default()` was called.
pub fn FocusManager::dispatch_key(
  self : FocusManager,
  event : KeyEvent,
) -> KeyDispatchResult {
  let focused_before = self.focused

  let mut handled_by_shortcut = false
  let mut handled = false
  let mut consumed_by_shortcut : ShortcutId? = None
  let mut default_prevented = false
  let mut propagation_stopped = false
  let mut navigation_applied = false

  // Phase 1: BeforeCapture shortcuts (Down / Repeat only).
  if event.is_down_or_repeat() {
    let (s_handled, s_id, s_default_prevented) = self.dispatch_shortcuts_for_phase(
      event,
      ShortcutPhase::BeforeCapture,
    )
    if s_default_prevented {
      default_prevented = true
    }
    if s_handled {
      handled = true
      handled_by_shortcut = true
      consumed_by_shortcut = s_id
    }
  }

  let domain_root = self.active_domain_root()
  let active_focus : FocusId? = match self.focused {
    Some(f) => if self.is_effectively_focusable(f) { Some(f) } else { None }
    None => None
  }
  let bubble_path : Array[FocusId] = match active_focus {
    Some(f) => self.build_bubble_path(f, domain_root)
    None => []
  }
  let path_len = bubble_path.length()

  // Phase 2: Capture -> Target User -> Target Default -> Ancestor Bubble.
  if !handled_by_shortcut && path_len > 0 {
    let target = bubble_path[0]
    let ctx = KeyEventContext::new(target, event)
    if default_prevented {
      ctx.prevent_default()
    }
    let mut capture_stopped = false

    // Phase 2a: Capture (domain_root -> ... -> target).
    for i = path_len - 1; i >= 0; i = i - 1 {
      let cur_node = bubble_path[i]
      ctx.current_target = cur_node
      match self.node_key_listeners.get(cur_node) {
        Some(bucket) => {
          let snapshot = bucket.copy()
          for j = 0; j < snapshot.length(); j = j + 1 {
            let lid = snapshot[j]
            match self.key_listeners.get(lid.index, lid.gen) {
              Some(entry) => {
                if !entry.capture || entry.is_default {
                  continue
                }
                let kind_ok = match entry.kind {
                  None => true
                  Some(k) => k == event.kind
                }
                if !kind_ok {
                  continue
                }
                (entry.callback)(ctx)
                if ctx.is_consumed() {
                  handled = true
                }
                if ctx.is_default_prevented() {
                  default_prevented = true
                }
                if ctx.is_immediate_propagation_stopped() {
                  propagation_stopped = true
                  capture_stopped = true
                  break
                }
              }
              None => ()
            }
          }
        }
        None => ()
      }
      if capture_stopped || ctx.is_propagation_stopped() {
        propagation_stopped = true
        capture_stopped = true
        break
      }
    }

    // Phase 2b: Target User Listeners (capture == false && !is_default).
    if !capture_stopped {
      ctx.current_target = target
      match self.node_key_listeners.get(target) {
        Some(bucket) => {
          let snapshot = bucket.copy()
          for j = 0; j < snapshot.length(); j = j + 1 {
            let lid = snapshot[j]
            match self.key_listeners.get(lid.index, lid.gen) {
              Some(entry) => {
                if entry.capture || entry.is_default {
                  continue
                }
                let kind_ok = match entry.kind {
                  None => true
                  Some(k) => k == event.kind
                }
                if !kind_ok {
                  continue
                }
                (entry.callback)(ctx)
                if ctx.is_consumed() {
                  handled = true
                }
                if ctx.is_default_prevented() {
                  default_prevented = true
                }
                if ctx.is_immediate_propagation_stopped() {
                  propagation_stopped = true
                  break
                }
              }
              None => ()
            }
          }
        }
        None => ()
      }
      if ctx.is_propagation_stopped() {
        propagation_stopped = true
      }
    }

    // Phase 2c: Target Widget Default Action.
    if !capture_stopped &&
      !ctx.is_consumed() &&
      !ctx.is_default_prevented() &&
      !ctx.is_immediate_propagation_stopped() {
      ctx.current_target = target
      match self.node_default_key_listener.get(target) {
        Some(dlid) =>
          match self.key_listeners.get(dlid.index, dlid.gen) {
            Some(entry) => {
              let kind_ok = match entry.kind {
                None => true
                Some(k) => k == event.kind
              }
              if kind_ok {
                (entry.callback)(ctx)
                if ctx.is_consumed() {
                  handled = true
                }
                if ctx.is_default_prevented() {
                  default_prevented = true
                }
                if ctx.is_propagation_stopped() ||
                  ctx.is_immediate_propagation_stopped() {
                  propagation_stopped = true
                }
              }
            }
            None => ()
          }
        None => ()
      }
    }

    // Phase 2d: Ancestor Bubble (bubble_path[1 .. path_len - 1]).
    if !capture_stopped && path_len > 1 && !ctx.is_propagation_stopped() {
      for i = 1; i < path_len; i = i + 1 {
        let cur_node = bubble_path[i]
        ctx.current_target = cur_node
        match self.node_key_listeners.get(cur_node) {
          Some(bucket) => {
            let snapshot = bucket.copy()
            for j = 0; j < snapshot.length(); j = j + 1 {
              let lid = snapshot[j]
              match self.key_listeners.get(lid.index, lid.gen) {
                Some(entry) => {
                  if entry.capture || entry.is_default {
                    continue
                  }
                  let kind_ok = match entry.kind {
                    None => true
                    Some(k) => k == event.kind
                  }
                  if !kind_ok {
                    continue
                  }
                  (entry.callback)(ctx)
                  if ctx.is_consumed() {
                    handled = true
                  }
                  if ctx.is_default_prevented() {
                    default_prevented = true
                  }
                  if ctx.is_immediate_propagation_stopped() {
                    propagation_stopped = true
                    break
                  }
                }
                None => ()
              }
            }
          }
          None => ()
        }
        if ctx.is_propagation_stopped() {
          propagation_stopped = true
          break
        }
      }
    }
  }

  // Phase 2e: AfterBubble shortcuts (Down / Repeat only, when unconsumed and
  // not default_prevented; runs even when `path_len == 0` so Global / active
  // Trap fallback shortcuts still fire).
  if event.is_down_or_repeat() && !handled && !default_prevented {
    let (s_handled, s_id, s_default_prevented) = self.dispatch_shortcuts_for_phase(
      event,
      ShortcutPhase::AfterBubble,
    )
    if s_default_prevented {
      default_prevented = true
    }
    if s_handled {
      handled = true
      consumed_by_shortcut = s_id
    }
  }

  // Phase 3: Built-in default keyboard navigation.
  if event.is_down_or_repeat() && !handled && !default_prevented {
    match event.key {
      Tab =>
        if !event.modifiers.ctrl() &&
          !event.modifiers.meta() &&
          !event.modifiers.alt() {
          let res = if event.modifiers.shift() {
            self.focus_prev()
          } else {
            self.focus_next()
          }
          if res is Some(_) {
            handled = true
            navigation_applied = true
          }
        }
      _ =>
        match active_focus {
          Some(cur) => {
            let (recognized, moved) = self.try_roving_navigation(cur, event)
            if recognized {
              handled = true
              navigation_applied = moved
            }
          }
          None => ()
        }
    }
  }

  {
    handled,
    consumed_by_shortcut,
    default_prevented,
    propagation_stopped,
    navigation_applied,
    focused_before,
    focused_after: self.focused,
  }
}

///|
/// Disposes every retained node, trap, roving group, listener, shortcut, list
/// binding, and child `@delta.ScopeId` owned by this manager. Idempotent.
pub fn FocusManager::dispose(self : FocusManager) -> Unit {
  let scopes_to_dispose : Array[@delta.ScopeId] = []
  let binding_cleanups : Array[() -> Array[FocusId]] = []

  // First clear list bindings so their subscriptions & item lists unwind cleanly.
  let removed_bindings = self.list_bindings.clear()
  for i = 0; i < removed_bindings.length(); i = i + 1 {
    let b = removed_bindings[i]
    match b.scope_id {
      Some(sid) => {
        b.scope_id = None
        self.active_child_scopes = self.active_child_scopes - 1
        scopes_to_dispose.push(sid)
      }
      None => ()
    }
    binding_cleanups.push(b.cleanup_fn)
  }

  let removed_shortcuts = self.shortcuts.clear()
  for i = 0; i < removed_shortcuts.length(); i = i + 1 {
    match removed_shortcuts[i].scope_id {
      Some(sid) => {
        removed_shortcuts[i].scope_id = None
        self.active_child_scopes = self.active_child_scopes - 1
        scopes_to_dispose.push(sid)
      }
      None => ()
    }
  }

  let removed_key_listeners = self.key_listeners.clear()
  self.node_key_listeners.clear()
  self.node_default_key_listener.clear()
  for i = 0; i < removed_key_listeners.length(); i = i + 1 {
    match removed_key_listeners[i].scope_id {
      Some(sid) => {
        removed_key_listeners[i].scope_id = None
        self.active_child_scopes = self.active_child_scopes - 1
        scopes_to_dispose.push(sid)
      }
      None => ()
    }
  }

  let removed_focus_listeners = self.focus_listeners.clear()
  self.global_focus_listeners.clear()
  self.global_focus_listeners.shrink_to_fit()
  self.node_focus_listeners.clear()
  for i = 0; i < removed_focus_listeners.length(); i = i + 1 {
    match removed_focus_listeners[i].scope_id {
      Some(sid) => {
        removed_focus_listeners[i].scope_id = None
        self.active_child_scopes = self.active_child_scopes - 1
        scopes_to_dispose.push(sid)
      }
      None => ()
    }
  }

  let removed_roving = self.roving_groups.clear()
  for i = 0; i < removed_roving.length(); i = i + 1 {
    match removed_roving[i].scope_id {
      Some(sid) => {
        removed_roving[i].scope_id = None
        self.active_child_scopes = self.active_child_scopes - 1
        scopes_to_dispose.push(sid)
      }
      None => ()
    }
  }

  let removed_traps = self.traps.clear()
  self.trap_stack.clear()
  self.trap_stack.shrink_to_fit()
  for i = 0; i < removed_traps.length(); i = i + 1 {
    match removed_traps[i].scope_id {
      Some(sid) => {
        removed_traps[i].scope_id = None
        self.active_child_scopes = self.active_child_scopes - 1
        scopes_to_dispose.push(sid)
      }
      None => ()
    }
  }

  let removed_nodes = self.nodes.clear()
  self.root_children.clear()
  self.root_children.shrink_to_fit()
  for i = 0; i < removed_nodes.length(); i = i + 1 {
    match removed_nodes[i].scope_id {
      Some(sid) => {
        removed_nodes[i].scope_id = None
        self.active_child_scopes = self.active_child_scopes - 1
        scopes_to_dispose.push(sid)
      }
      None => ()
    }
  }

  self.disarm_batch_fallback_flush()
  self.is_editable_editor_focused_fn = None
  self.is_ime_composing_fn = None
  self.pending_removal_fallback = None
  self.pending_removal_blur_callbacks.clear()
  self.pending_removal_blur_callbacks.shrink_to_fit()
  self.deferred_removal_depth = 0
  self.deferred_slot_roots.clear()
  self.deferred_slot_roots.shrink_to_fit()

  self.focused = None
  self.active_child_scopes = 0

  for i = 0; i < binding_cleanups.length(); i = i + 1 {
    ignore((binding_cleanups[i])())
  }
  for i = 0; i < scopes_to_dispose.length(); i = i + 1 {
    self.rt.dispose_scope(scopes_to_dispose[i])
  }
}
