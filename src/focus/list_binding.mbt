///|
priv struct ListBindingState[K] {
  mut id : ListBindingId
  mut alive : Bool
  parent : FocusId?
  roving_group : RovingGroupId?
  keys : Array[K]
  key_to_node : Map[K, FocusId]
  mut detached_sub : @delta.PatchSubscription?
}

///|
/// Live binding connecting a `@delta.RxList[T]` to `FocusManager` nodes keyed
/// by stable business identity `K`.
///
/// Consumes all five `@delta.ListPatch` variants (`Reorder`, `Splice`, `SetAt`,
/// `ReplaceAll`, `Clear`) while preserving existing `FocusId`s and focus state
/// for every surviving key with zero spurious blur/focus churn.
pub struct FocusListBinding[T, K] {
  priv manager : FocusManager
  priv state : ListBindingState[K]
  priv _phantom : T?
}

///|
fn[T, K : Eq + Hash] FocusListBinding::invalid(
  manager : FocusManager,
) -> FocusListBinding[T, K] {
  {
    manager,
    state: {
      id: ListBindingId::none(),
      alive: false,
      parent: None,
      roving_group: None,
      keys: [],
      key_to_node: Map([]),
      detached_sub: None,
    },
    _phantom: None,
  }
}

///|
/// Returns `true` when this binding was successfully created.
pub fn[T, K] FocusListBinding::is_valid(self : FocusListBinding[T, K]) -> Bool {
  self.state.id.is_valid()
}

///|
/// Returns `true` while this binding is still active (not disposed).
pub fn[T, K] FocusListBinding::is_alive(self : FocusListBinding[T, K]) -> Bool {
  self.state.alive &&
  self.manager.list_bindings.is_alive(self.state.id.index, self.state.id.gen)
}

///|
pub fn[T, K] FocusListBinding::id(
  self : FocusListBinding[T, K],
) -> ListBindingId {
  self.state.id
}

///|
/// Returns the stable `FocusId` currently bound to business key `key`, if any.
pub fn[T, K : Eq + Hash] FocusListBinding::node_for_key(
  self : FocusListBinding[T, K],
  key : K,
) -> FocusId? {
  if !self.state.alive {
    return None
  }
  self.state.key_to_node.get(key)
}

///|
/// Returns the business key associated with `node`, if it belongs to this binding.
pub fn[T, K : Eq + Hash] FocusListBinding::key_for_node(
  self : FocusListBinding[T, K],
  node : FocusId,
) -> K? {
  if !self.state.alive {
    return None
  }
  let mut found : K? = None
  for i = 0; i < self.state.keys.length(); i = i + 1 {
    let k = self.state.keys[i]
    if self.state.key_to_node.get(k) == Some(node) {
      found = Some(k)
      break
    }
  }
  found
}

///|
/// Returns the current ordered `FocusId`s matching the bound `RxList` order.
pub fn[T, K : Eq + Hash] FocusListBinding::ordered_nodes(
  self : FocusListBinding[T, K],
) -> Array[FocusId] {
  if !self.state.alive {
    return []
  }
  let out : Array[FocusId] = []
  for i = 0; i < self.state.keys.length(); i = i + 1 {
    match self.state.key_to_node.get(self.state.keys[i]) {
      Some(nid) => out.push(nid)
      None => ()
    }
  }
  out
}

///|
pub fn[T, K] FocusListBinding::length(self : FocusListBinding[T, K]) -> Int32 {
  if !self.state.alive {
    0
  } else {
    self.state.keys.length()
  }
}

///|
/// Idempotently unbinds this list binding, disposes its `@delta.PatchSubscription`
/// and child scope, and unregisters all item focus nodes created by this binding.
pub fn[T, K] FocusListBinding::dispose(self : FocusListBinding[T, K]) -> Unit {
  if !self.state.id.is_valid() {
    return
  }
  ignore(self.manager.remove_list_binding_internal(self.state.id, false))
}

///|
fn FocusManager::remove_list_binding_internal(
  self : FocusManager,
  id : ListBindingId,
  from_scope_cleanup : Bool,
) -> Bool {
  let entry = match self.list_bindings.remove(id.index, id.gen) {
    None => return false
    Some(e) => e
  }
  let sid_opt = match entry.scope_id {
    Some(sid) => {
      entry.scope_id = None
      self.active_child_scopes = self.active_child_scopes - 1
      if from_scope_cleanup {
        None
      } else {
        Some(sid)
      }
    }
    None => None
  }
  let nodes_to_remove = (entry.cleanup_fn)()
  for i = 0; i < nodes_to_remove.length(); i = i + 1 {
    ignore(self.remove_node_internal(nodes_to_remove[i], false))
  }
  match sid_opt {
    Some(sid) => self.rt.dispose_scope(sid)
    None => ()
  }
  true
}

///|
fn FocusManager::sync_binding_parent_order(
  self : FocusManager,
  parent : FocusId?,
  owned_set : Map[FocusId, Bool],
  ordered : Array[FocusId],
) -> Unit {
  let target_arr = match parent {
    Some(p) =>
      match self.get_node(p) {
        Some(pe) => pe.children
        None => return
      }
    None => self.root_children
  }
  // Preserve any non-binding sibling nodes in place, splicing `ordered` at the
  // position of the first binding child (or end if none existed previously).
  let before : Array[FocusId] = []
  let after : Array[FocusId] = []
  let mut seen_owned = false
  for i = 0; i < target_arr.length(); i = i + 1 {
    let cid = target_arr[i]
    if owned_set.contains(cid) {
      seen_owned = true
    } else if !seen_owned {
      before.push(cid)
    } else {
      after.push(cid)
    }
  }
  target_arr.clear()
  target_arr.shrink_to_fit()
  for i = 0; i < before.length(); i = i + 1 {
    target_arr.push(before[i])
  }
  for i = 0; i < ordered.length(); i = i + 1 {
    target_arr.push(ordered[i])
  }
  for i = 0; i < after.length(); i = i + 1 {
    target_arr.push(after[i])
  }
}

///|
fn[T, K : Eq + Hash] apply_list_patches(
  manager : FocusManager,
  state : ListBindingState[K],
  key_of : (T) -> K,
  node_options : (T) -> FocusNodeOptions,
  patches : Array[@delta.ListPatch[T]],
) -> Unit {
  if !state.alive || patches.is_empty() {
    return
  }
  // Snapshot current focus ownership before reconciling the batch.
  let focused_before = manager.focused
  let mut focused_key : K? = None
  let mut focused_old_index : Int32 = -1
  match focused_before {
    Some(fb) =>
      for i = 0; i < state.keys.length(); i = i + 1 {
        let k = state.keys[i]
        match state.key_to_node.get(k) {
          Some(row_node) =>
            if manager.is_in_subtree(fb, row_node) {
              focused_key = Some(k)
              focused_old_index = i
              break
            }
          None => ()
        }
      }
    None => ()
  }

  // Apply all patches in the batch to the key order array first, deferring
  // node removals until batch end so temporary delete+insert of the same key
  // still preserves FocusId identity without churn.
  let item_by_key : Map[K, T] = Map([])
  for p_idx = 0; p_idx < patches.length(); p_idx = p_idx + 1 {
    match patches[p_idx] {
      Reorder(info) => info.apply_to_array(state.keys)
      Splice(start~, delete_count~, deleted~, inserted~) => {
        ignore(deleted)
        let len = state.keys.length()
        let s = if start < 0 {
          0
        } else if start > len {
          len
        } else {
          start
        }
        let max_del = len - s
        let del = if delete_count < 0 {
          0
        } else if delete_count > max_del {
          max_del
        } else {
          delete_count
        }
        let next_keys : Array[K] = []
        for i = 0; i < s; i = i + 1 {
          next_keys.push(state.keys[i])
        }
        for i = 0; i < inserted.length(); i = i + 1 {
          let item = inserted[i]
          let k = key_of(item)
          item_by_key.set(k, item)
          next_keys.push(k)
        }
        for i = s + del; i < len; i = i + 1 {
          next_keys.push(state.keys[i])
        }
        state.keys.clear()
        state.keys.shrink_to_fit()
        for i = 0; i < next_keys.length(); i = i + 1 {
          state.keys.push(next_keys[i])
        }
      }
      SetAt(index~, old_value~, new_value~) => {
        ignore(old_value)
        if index >= 0 && index < state.keys.length() {
          let k = key_of(new_value)
          item_by_key.set(k, new_value)
          state.keys[index] = k
        }
      }
      ReplaceAll(old_items~, new_items~) => {
        ignore(old_items)
        state.keys.clear()
        state.keys.shrink_to_fit()
        for i = 0; i < new_items.length(); i = i + 1 {
          let item = new_items[i]
          let k = key_of(item)
          item_by_key.set(k, item)
          state.keys.push(k)
        }
      }
      Clear(deleted~) => {
        ignore(deleted)
        state.keys.clear()
        state.keys.shrink_to_fit()
      }
    }
  }

  // Compute surviving key set.
  let surviving : Map[K, Bool] = Map([])
  for i = 0; i < state.keys.length(); i = i + 1 {
    surviving.set(state.keys[i], true)
  }

  // Identify truly removed keys & nodes.
  let removed_keys : Array[K] = []
  let removed_nodes : Array[FocusId] = []
  state.key_to_node.each((k, nid) => {
    if !surviving.contains(k) {
      removed_keys.push(k)
      removed_nodes.push(nid)
    }
  })

  let focused_was_removed = match focused_key {
    Some(fk) => !surviving.contains(fk)
    None => false
  }
  let blur_callbacks = if focused_was_removed {
    match focused_before {
      Some(fb) => manager.snapshot_node_focus_listeners(fb)
      None => []
    }
  } else {
    []
  }

  // Create FocusIds for genuinely new keys only.
  for i = 0; i < state.keys.length(); i = i + 1 {
    let k = state.keys[i]
    if !state.key_to_node.contains(k) {
      let opts = match item_by_key.get(k) {
        Some(item) => node_options(item)
        None => FocusNodeOptions::default()
      }
      let nid = manager.register_detached_node_with_options(opts, state.parent)
      if nid.is_valid() {
        state.key_to_node.set(k, nid)
      }
    }
  }

  // Unregister truly removed item nodes (suppressing per-node fallback if the
  // focused item was removed so batch-end neighbor migration runs once).
  let prev_suppress = manager.suppress_removal_fallback
  if focused_was_removed {
    manager.suppress_removal_fallback = true
  }
  for i = 0; i < removed_keys.length(); i = i + 1 {
    state.key_to_node.remove(removed_keys[i])
  }
  for i = 0; i < removed_nodes.length(); i = i + 1 {
    ignore(manager.remove_node_internal(removed_nodes[i], false))
  }
  manager.suppress_removal_fallback = prev_suppress

  // Rebuild ordered node list & synchronize parent child order + roving group.
  let ordered_nodes : Array[FocusId] = []
  let owned_set : Map[FocusId, Bool] = Map([])
  for i = 0; i < state.keys.length(); i = i + 1 {
    match state.key_to_node.get(state.keys[i]) {
      Some(nid) =>
        if !owned_set.contains(nid) {
          owned_set.set(nid, true)
          ordered_nodes.push(nid)
        }
      None => ()
    }
  }
  manager.sync_binding_parent_order(state.parent, owned_set, ordered_nodes)
  match state.roving_group {
    Some(gid) => ignore(manager.set_roving_items(gid, ordered_nodes))
    None => ()
  }

  // If the focused item's business key was genuinely deleted, migrate focus
  // once at batch end to the nearest surviving neighbor -> parent -> FocusRing.
  if focused_was_removed {
    let mut fallback : FocusId? = None
    let len = ordered_nodes.length()
    if len > 0 {
      let start = if focused_old_index < 0 {
        0
      } else if focused_old_index >= len {
        len - 1
      } else {
        focused_old_index
      }
      for i = start; i < len; i = i + 1 {
        let row_node = ordered_nodes[i]
        if manager.is_effectively_focusable(row_node) {
          fallback = Some(row_node)
          break
        }
        match manager.first_focusable_in_subtree(row_node, FocusId::none()) {
          Some(child) => {
            fallback = Some(child)
            break
          }
          None => ()
        }
      }
      if fallback is None {
        for i = start - 1; i >= 0; i = i - 1 {
          let row_node = ordered_nodes[i]
          if manager.is_effectively_focusable(row_node) {
            fallback = Some(row_node)
            break
          }
          match manager.first_focusable_in_subtree(row_node, FocusId::none()) {
            Some(child) => {
              fallback = Some(child)
              break
            }
            None => ()
          }
        }
      }
    }
    if fallback is None {
      match state.parent {
        Some(p) =>
          if manager.is_effectively_focusable(p) {
            fallback = Some(p)
          }
        None => ()
      }
    }
    if fallback is None {
      let ring = manager.focus_ring()
      if !ring.is_empty() {
        fallback = Some(ring[0])
      }
    }
    manager.finish_removed_focus_transition(
      focused_before,
      blur_callbacks,
      fallback,
      FocusReason::ListPatchFallback,
    )
  }
}

///|
/// Binds an `@delta.RxList[T]` to `FocusManager` so each unique business key `K`
/// maps to a stable `FocusId` that survives `Reorder`, `Splice`, `SetAt`, and
/// `ReplaceAll` without losing focus or emitting spurious blur/focus churn.
///
/// The internal `@delta.PatchSubscription` is created inside the binding's
/// child `OwnerScope` (or disposed explicitly when detached), guaranteeing
/// `@delta.Runtime::diagnostics().is_clean()` after local unbind or scope
/// disposal.
pub fn[T, K : Eq + Hash] FocusManager::bind_list(
  self : FocusManager,
  list : @delta.RxList[T],
  key_of : (T) -> K,
  parent? : FocusId,
  roving_group? : RovingGroupId,
  node_options? : (T) -> FocusNodeOptions = _ => FocusNodeOptions::default(),
  scheduler? : &@delta.Scheduler,
  scope? : @delta.OwnerScope,
) -> FocusListBinding[T, K] {
  if !list.is_alive() {
    return FocusListBinding::invalid(self)
  }
  match parent {
    Some(p) => if !self.is_alive(p) { return FocusListBinding::invalid(self) }
    None => ()
  }
  match roving_group {
    Some(g) =>
      if !self.is_roving_group_alive(g) {
        return FocusListBinding::invalid(self)
      }
    None => ()
  }
  let child_scope : @delta.OwnerScope? = match self.acquire_child_scope(scope) {
    Attached(cs) => Some(cs)
    Detached => None
    Rejected => return FocusListBinding::invalid(self)
  }

  let state : ListBindingState[K] = {
    id: ListBindingId::none(),
    alive: true,
    parent,
    roving_group,
    keys: [],
    key_to_node: Map([]),
    detached_sub: None,
  }

  // Populate initial items.
  let initial_items = list.peek_array()
  let ordered_nodes : Array[FocusId] = []
  for i = 0; i < initial_items.length(); i = i + 1 {
    let item = initial_items[i]
    let k = key_of(item)
    state.keys.push(k)
    if !state.key_to_node.contains(k) {
      let opts = node_options(item)
      let nid = self.register_detached_node_with_options(opts, parent)
      if nid.is_valid() {
        state.key_to_node.set(k, nid)
        ordered_nodes.push(nid)
      }
    }
  }
  match roving_group {
    Some(gid) => ignore(self.set_roving_items(gid, ordered_nodes))
    None => ()
  }

  // Subscribe to RxList patches inside child_scope (when attached) so scope
  // disposal cascades directly into PatchSubscription's internal sub_scope.
  match child_scope {
    Some(cs) =>
      cs.with_scope(() => {
        ignore(
          list.on_change(scheduler?, patches => {
            apply_list_patches(self, state, key_of, node_options, patches)
          }),
        )
      })
    None => {
      let sub = list.on_change(scheduler?, patches => {
        apply_list_patches(self, state, key_of, node_options, patches)
      })
      state.detached_sub = Some(sub)
    }
  }

  let cleanup_fn = () => {
    if !state.alive {
      return []
    }
    state.alive = false
    match state.detached_sub {
      Some(sub) => {
        state.detached_sub = None
        sub.dispose()
      }
      None => ()
    }
    let nodes_to_remove : Array[FocusId] = []
    state.key_to_node.each((_, nid) => nodes_to_remove.push(nid))
    state.key_to_node.clear()
    state.keys.clear()
    state.keys.shrink_to_fit()
    nodes_to_remove
  }

  let scope_id = match child_scope {
    Some(cs) => Some(cs.id())
    None => None
  }
  let (index, gen) = self.list_bindings.alloc({ scope_id, cleanup_fn })
  let bid : ListBindingId = { index, gen }
  state.id = bid

  match child_scope {
    Some(cs) => {
      self.active_child_scopes = self.active_child_scopes + 1
      cs.on_cleanup(() => {
        ignore(self.remove_list_binding_internal(bid, true))
      })
    }
    None => ()
  }

  { manager: self, state, _phantom: None }
}
