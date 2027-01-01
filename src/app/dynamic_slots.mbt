///|
/// Ordered recursive slot node backing sibling interleaving for a single
/// physical parent container in Layout, Scene, or A11y tree (`D-01`).
///
/// Every live `Leaf(Id)` in a `TreeSlotNode[Id]` tree belongs to the exact same
/// physical parent node, allowing nested dynamic regions (`for_each`,
/// `mount_keyed`, `mount_when_some`, `mount_dynamic`) and pass-through boxes
/// without `.a11y()` to compute exact insertion indices without inserting
/// wrapper nodes.
priv enum TreeSlotKind[Id] {
  Leaf(Id)
  Group(Array[TreeSlotNode[Id]])
}

///|
priv enum SlotRootOwner {
  Unowned
  Layout(@layout.LayoutNodeId)
  Scene(@locus.SceneNodeId)
  A11y(@a11y.A11yNodeId)
}

///|
priv struct TreeSlotNode[Id] {
  id : Int32
  root_owner : SlotRootOwner
  mut parent : TreeSlotNode[Id]?
  kind : TreeSlotKind[Id]
  mut leaf_count : Int32
  mut alive : Bool
}

///|
fn AppCore::alloc_slot_id(self : AppCore) -> Int32 {
  let id = self.next_slot_id
  self.next_slot_id = id + 1
  id
}

///|
fn AppCore::layout_slot_root_for(
  self : AppCore,
  parent : @layout.LayoutNodeId,
) -> TreeSlotNode[@layout.LayoutNodeId] {
  if !parent.is_valid() {
    return TreeSlotNode::new_dead(self)
  }
  match self.layout_slot_roots.get(parent) {
    Some(existing) if existing.alive => existing
    _ => {
      let fresh : TreeSlotNode[@layout.LayoutNodeId] = TreeSlotNode::new_root(
        self,
        root_owner=SlotRootOwner::Layout(parent),
      )
      self.layout_slot_roots.set(parent, fresh)
      fresh
    }
  }
}

///|
fn AppCore::scene_slot_root_for(
  self : AppCore,
  parent : @locus.SceneNodeId,
) -> TreeSlotNode[@locus.SceneNodeId] {
  if !parent.is_valid() {
    return TreeSlotNode::new_dead(self)
  }
  match self.scene_slot_roots.get(parent) {
    Some(existing) if existing.alive => existing
    _ => {
      let fresh : TreeSlotNode[@locus.SceneNodeId] = TreeSlotNode::new_root(
        self,
        root_owner=SlotRootOwner::Scene(parent),
      )
      self.scene_slot_roots.set(parent, fresh)
      fresh
    }
  }
}

///|
fn AppCore::a11y_slot_root_for(
  self : AppCore,
  parent : @a11y.A11yNodeId,
) -> TreeSlotNode[@a11y.A11yNodeId] {
  if !parent.is_valid() {
    return TreeSlotNode::new_dead(self)
  }
  match self.a11y_slot_roots.get(parent) {
    Some(existing) if existing.alive => existing
    _ => {
      let fresh : TreeSlotNode[@a11y.A11yNodeId] = TreeSlotNode::new_root(
        self,
        root_owner=SlotRootOwner::A11y(parent),
      )
      self.a11y_slot_roots.set(parent, fresh)
      fresh
    }
  }
}

///|
fn AppCore::release_layout_slot_root(
  self : AppCore,
  parent : @layout.LayoutNodeId,
) -> Unit {
  match self.layout_slot_roots.get(parent) {
    Some(root) => {
      self.layout_slot_roots.remove(parent)
      root.detach(self)
    }
    None => ()
  }
}

///|
fn AppCore::release_layout_slot_root_if_match(
  self : AppCore,
  parent : @layout.LayoutNodeId,
  slot_id : Int32,
) -> Unit {
  match self.layout_slot_roots.get(parent) {
    Some(root) if root.id == slot_id => {
      self.layout_slot_roots.remove(parent)
      root.detach(self)
    }
    _ => ()
  }
}

///|
fn AppCore::release_scene_slot_root(
  self : AppCore,
  parent : @locus.SceneNodeId,
) -> Unit {
  match self.scene_slot_roots.get(parent) {
    Some(root) => {
      self.scene_slot_roots.remove(parent)
      root.detach(self)
    }
    None => ()
  }
}

///|
fn AppCore::release_scene_slot_root_if_match(
  self : AppCore,
  parent : @locus.SceneNodeId,
  slot_id : Int32,
) -> Unit {
  match self.scene_slot_roots.get(parent) {
    Some(root) if root.id == slot_id => {
      self.scene_slot_roots.remove(parent)
      root.detach(self)
    }
    _ => ()
  }
}

///|
fn AppCore::release_a11y_slot_root(
  self : AppCore,
  parent : @a11y.A11yNodeId,
) -> Unit {
  match self.a11y_slot_roots.get(parent) {
    Some(root) => {
      self.a11y_slot_roots.remove(parent)
      root.detach(self)
    }
    None => ()
  }
}

///|
fn AppCore::release_a11y_slot_root_if_match(
  self : AppCore,
  parent : @a11y.A11yNodeId,
  slot_id : Int32,
) -> Unit {
  match self.a11y_slot_roots.get(parent) {
    Some(root) if root.id == slot_id => {
      self.a11y_slot_roots.remove(parent)
      root.detach(self)
    }
    _ => ()
  }
}

///|
fn AppCore::clear_slot_roots(self : AppCore) -> Unit {
  let layout_roots : Array[TreeSlotNode[@layout.LayoutNodeId]] = []
  for _, root in self.layout_slot_roots {
    layout_roots.push(root)
  }
  self.layout_slot_roots.clear()
  for root in layout_roots {
    root.detach(self)
  }
  let scene_roots : Array[TreeSlotNode[@locus.SceneNodeId]] = []
  for _, root in self.scene_slot_roots {
    scene_roots.push(root)
  }
  self.scene_slot_roots.clear()
  for root in scene_roots {
    root.detach(self)
  }
  let a11y_roots : Array[TreeSlotNode[@a11y.A11yNodeId]] = []
  for _, root in self.a11y_slot_roots {
    a11y_roots.push(root)
  }
  self.a11y_slot_roots.clear()
  for root in a11y_roots {
    root.detach(self)
  }
}

///|
/// Unified structural-slot refresh wrapper (`D-01`, `D-03`).
/// Delegates to `FocusManager::with_deferred_focus_fallback` so focus removal
/// fallback settles deterministically after the dynamic slot finishes updating
/// and re-aligning its child order.
fn[T] AppCore::run_structural_slot_update(
  self : AppCore,
  slot_root : @focus.FocusId,
  f : () -> T,
) -> T {
  self.focus.with_deferred_focus_fallback(slot_root~, f)
}

///|
fn[Id] TreeSlotNode::new_root(
  core : AppCore,
  root_owner~ : SlotRootOwner = SlotRootOwner::Unowned,
) -> TreeSlotNode[Id] {
  {
    id: core.alloc_slot_id(),
    root_owner,
    parent: None,
    kind: TreeSlotKind::Group([]),
    leaf_count: 0,
    alive: true,
  }
}

///|
fn[Id] TreeSlotNode::new_dead(core : AppCore) -> TreeSlotNode[Id] {
  {
    id: core.alloc_slot_id(),
    root_owner: SlotRootOwner::Unowned,
    parent: None,
    kind: TreeSlotKind::Group([]),
    leaf_count: 0,
    alive: false,
  }
}

///|
fn[Id] TreeSlotNode::add_leaf_count_upward(
  node : TreeSlotNode[Id],
  delta : Int32,
) -> Unit {
  if delta == 0 {
    return
  }
  let mut cur : TreeSlotNode[Id]? = Some(node)
  while cur is Some(n) {
    n.leaf_count = n.leaf_count + delta
    if n.leaf_count < 0 {
      n.leaf_count = 0
    }
    cur = n.parent
  }
}

///|
fn[Id] TreeSlotNode::append_group(
  self : TreeSlotNode[Id],
  core : AppCore,
) -> TreeSlotNode[Id] {
  if !self.alive {
    return TreeSlotNode::new_dead(core)
  }
  match self.kind {
    Group(children) => {
      let group : TreeSlotNode[Id] = {
        id: core.alloc_slot_id(),
        root_owner: SlotRootOwner::Unowned,
        parent: Some(self),
        kind: TreeSlotKind::Group([]),
        leaf_count: 0,
        alive: true,
      }
      children.push(group)
      group
    }
    Leaf(_) => TreeSlotNode::new_dead(core)
  }
}

///|
fn[Id] TreeSlotNode::append_leaf(
  self : TreeSlotNode[Id],
  core : AppCore,
  value : Id,
) -> TreeSlotNode[Id] {
  if !self.alive {
    return TreeSlotNode::new_dead(core)
  }
  match self.kind {
    Group(children) => {
      let leaf : TreeSlotNode[Id] = {
        id: core.alloc_slot_id(),
        root_owner: SlotRootOwner::Unowned,
        parent: Some(self),
        kind: TreeSlotKind::Leaf(value),
        leaf_count: 1,
        alive: true,
      }
      children.push(leaf)
      TreeSlotNode::add_leaf_count_upward(self, 1)
      leaf
    }
    Leaf(_) => TreeSlotNode::new_dead(core)
  }
}

///|
fn[Id] TreeSlotNode::prefix_count(self : TreeSlotNode[Id]) -> Int32 {
  let mut count : Int32 = 0
  let mut cur = self
  while true {
    match cur.parent {
      Some(p) => {
        match p.kind {
          Group(siblings) =>
            for i = 0; i < siblings.length(); i = i + 1 {
              let s = siblings[i]
              if s.id == cur.id {
                break
              }
              if s.alive {
                count = count + s.leaf_count
              }
            }
          Leaf(_) => ()
        }
        cur = p
      }
      None => break
    }
  }
  count
}

///|
/// Walks up `parent` pointers to resolve the live physical `A11yNodeId` owning
/// this slot tree (`SlotRootOwner::A11y`), falling back to `fallback` when the
/// slot is dead or unowned.
fn TreeSlotNode::effective_a11y_parent(
  self : TreeSlotNode[@a11y.A11yNodeId],
  fallback : @a11y.A11yNodeId,
) -> @a11y.A11yNodeId {
  if !self.alive {
    return fallback
  }
  let mut cur = self
  while true {
    match cur.parent {
      Some(p) => cur = p
      None =>
        return match cur.root_owner {
          SlotRootOwner::A11y(id) => id
          _ => fallback
        }
    }
  }
  fallback
}

///|
/// Moves a live group slot (with its intact subtree and `leaf_count`) from its
/// current parent into `new_parent`, updating ancestor `leaf_count`s and
/// pruning any newly emptied root table entry in `core`.
fn[Id] TreeSlotNode::reparent_group(
  self : TreeSlotNode[Id],
  core : AppCore,
  new_parent : TreeSlotNode[Id],
) -> Unit {
  if !self.alive || !new_parent.alive || self.id == new_parent.id {
    return
  }
  match new_parent.kind {
    Leaf(_) => return
    Group(new_children) => {
      match self.parent {
        Some(p) if p.id == new_parent.id => return
        _ => ()
      }
      let mut anc : TreeSlotNode[Id]? = new_parent.parent
      while anc is Some(a) {
        if a.id == self.id {
          return
        }
        anc = a.parent
      }
      let delta = self.leaf_count
      match self.parent {
        Some(old_p) => {
          let mut old_parent_now_empty = false
          match old_p.kind {
            Group(old_children) => {
              let mut found : Int32 = -1
              for i = 0; i < old_children.length(); i = i + 1 {
                if old_children[i].id == self.id {
                  found = i
                  break
                }
              }
              if found >= 0 {
                ignore(old_children.remove(found))
                scrub_removed_array_tail(old_children)
              }
              old_parent_now_empty = old_children.is_empty()
            }
            Leaf(_) => ()
          }
          if delta != 0 {
            TreeSlotNode::add_leaf_count_upward(old_p, -delta)
          }
          if old_parent_now_empty && old_p.parent is None {
            match old_p.root_owner {
              Layout(pid) =>
                core.release_layout_slot_root_if_match(pid, old_p.id)
              Scene(pid) => core.release_scene_slot_root_if_match(pid, old_p.id)
              A11y(pid) => core.release_a11y_slot_root_if_match(pid, old_p.id)
              Unowned => ()
            }
          }
        }
        None => ()
      }
      self.parent = Some(new_parent)
      new_children.push(self)
      if delta != 0 {
        TreeSlotNode::add_leaf_count_upward(new_parent, delta)
      }
    }
  }
}

///|
/// Detaches `self` from its parent slot, automatically pruning an empty
/// root-table entry in `core` when the last child slot detaches, and
/// iteratively severs all parent and child references across the entire
/// subtree to guarantee zero Perceus RC reference cycles.
fn[Id] TreeSlotNode::detach(self : TreeSlotNode[Id], core : AppCore) -> Unit {
  if !self.alive {
    self.parent = None
    return
  }
  self.alive = false
  let delta = self.leaf_count
  match self.parent {
    Some(p) => {
      let mut parent_now_empty = false
      match p.kind {
        Group(children) => {
          let mut found : Int32 = -1
          for i = 0; i < children.length(); i = i + 1 {
            if children[i].id == self.id {
              found = i
              break
            }
          }
          if found >= 0 {
            ignore(children.remove(found))
            scrub_removed_array_tail(children)
          }
          parent_now_empty = children.is_empty()
        }
        Leaf(_) => ()
      }
      if delta != 0 {
        TreeSlotNode::add_leaf_count_upward(p, -delta)
      }
      self.parent = None
      if parent_now_empty && p.parent is None {
        match p.root_owner {
          Layout(pid) => core.release_layout_slot_root_if_match(pid, p.id)
          Scene(pid) => core.release_scene_slot_root_if_match(pid, p.id)
          A11y(pid) => core.release_a11y_slot_root_if_match(pid, p.id)
          Unowned => ()
        }
      }
    }
    None => ()
  }
  let stack : Array[TreeSlotNode[Id]] = [self]
  while !stack.is_empty() {
    let cur = stack.pop().unwrap()
    cur.alive = false
    cur.parent = None
    cur.leaf_count = 0
    match cur.kind {
      Group(children) => {
        for i = 0; i < children.length(); i = i + 1 {
          stack.push(children[i])
        }
        children.clear()
        children.shrink_to_fit()
      }
      Leaf(_) => ()
    }
  }
}

///|
fn[Id] TreeSlotNode::collect_leaves(
  self : TreeSlotNode[Id],
  out : Array[Id],
) -> Unit {
  if !self.alive {
    return
  }
  let stack : Array[TreeSlotNode[Id]] = [self]
  while !stack.is_empty() {
    let cur = stack.pop().unwrap()
    if !cur.alive {
      continue
    }
    match cur.kind {
      Leaf(v) => out.push(v)
      Group(children) => {
        let mut i = children.length() - 1
        while i >= 0 {
          stack.push(children[i])
          i = i - 1
        }
      }
    }
  }
}

///|
fn[Id] TreeSlotNode::reorder_children(
  self : TreeSlotNode[Id],
  ordered : Array[TreeSlotNode[Id]],
) -> Unit {
  if !self.alive {
    return
  }
  match self.kind {
    Group(children) => {
      if children.length() <= 1 {
        return
      }
      let existing : Map[Int32, TreeSlotNode[Id]] = Map(
        [],
        capacity=children.length(),
      )
      for i = 0; i < children.length(); i = i + 1 {
        let c = children[i]
        if c.alive {
          existing.set(c.id, c)
        }
      }
      let seen : Map[Int32, Unit] = Map([], capacity=children.length())
      let next : Array[TreeSlotNode[Id]] = Array(capacity=children.length())
      for i = 0; i < ordered.length(); i = i + 1 {
        let cand = ordered[i]
        if existing.contains(cand.id) && !seen.contains(cand.id) {
          seen.set(cand.id, ())
          next.push(cand)
        }
      }
      for i = 0; i < children.length(); i = i + 1 {
        let c = children[i]
        if c.alive && !seen.contains(c.id) {
          seen.set(c.id, ())
          next.push(c)
        }
      }
      children.clear()
      children.shrink_to_fit()
      for i = 0; i < next.length(); i = i + 1 {
        children.push(next[i])
      }
    }
    Leaf(_) => ()
  }
}

///|
fn resolve_focus_parent(
  explicit : @focus.FocusId?,
  ctx_parent : @focus.FocusId,
) -> @focus.FocusId? {
  match explicit {
    Some(p) => if p.is_valid() { Some(p) } else { None }
    None => if ctx_parent.is_valid() { Some(ctx_parent) } else { None }
  }
}

///|
fn register_focus_group(
  core : AppCore,
  parent_focus : @focus.FocusId,
  scope : @delta.OwnerScope,
) -> @focus.FocusId {
  if !scope.is_alive() {
    return @focus.FocusId::none()
  }
  core.focus.register_node(
    parent?=resolve_focus_parent(None, parent_focus),
    focusable=false,
    scope~,
  )
}

///|
fn ViewCtx::attach_layout_node(
  self : ViewCtx,
  node : @layout.LayoutNodeId,
  scope : @delta.OwnerScope,
) -> Unit {
  if !node.is_valid() || !scope.is_alive() {
    return
  }
  let core = self.core
  let leaf = self.layout_slot.append_leaf(core, node)
  let idx = leaf.prefix_count()
  ignore(core.layout.insert_child_at(self.parent_layout, idx, node))
  scope.on_cleanup(() => leaf.detach(core))
}

///|
fn ViewCtx::attach_scene_node(
  self : ViewCtx,
  node : @locus.SceneNodeId,
  scope : @delta.OwnerScope,
) -> Unit {
  if !node.is_valid() || !scope.is_alive() {
    return
  }
  let core = self.core
  let leaf = self.scene_slot.append_leaf(core, node)
  let idx = leaf.prefix_count()
  ignore(core.scene.insert_child(self.parent_scene, idx, node))
  scope.on_cleanup(() => leaf.detach(core))
}

///|
/// Relocates an already-appended composite widget root node into the exact
/// interleaved slot position in both `LayoutEngine` and `SceneGraph`.
fn ViewCtx::attach_existing_layout_and_scene(
  self : ViewCtx,
  layout_node : @layout.LayoutNodeId,
  scene_node : @locus.SceneNodeId,
  scope : @delta.OwnerScope,
) -> Unit {
  if !scope.is_alive() {
    return
  }
  if layout_node.is_valid() &&
    self.core.layout.parent(layout_node) == Some(self.parent_layout) {
    self.attach_layout_node(layout_node, scope)
  }
  if scene_node.is_valid() &&
    self.core.scene.parent(scene_node) == Some(self.parent_scene) {
    self.attach_scene_node(scene_node, scope)
  }
}

///|
fn sync_layout_region(
  layout : @layout.LayoutEngine,
  parent : @layout.LayoutNodeId,
  region_group : TreeSlotNode[@layout.LayoutNodeId],
) -> Unit {
  if !layout.is_alive(parent) || !region_group.alive {
    return
  }
  let desired : Array[@layout.LayoutNodeId] = Array(
    capacity=region_group.leaf_count,
  )
  region_group.collect_leaves(desired)
  if desired.is_empty() {
    return
  }
  let base = region_group.prefix_count()
  let cur = layout.children(parent)
  let mut aligned = base + desired.length() <= cur.length()
  if aligned {
    for i = 0; i < desired.length(); i = i + 1 {
      if cur[base + i] != desired[i] {
        aligned = false
        break
      }
    }
  }
  if aligned {
    return
  }
  for i = 0; i < desired.length(); i = i + 1 {
    let target = base + i
    let node = desired[i]
    if layout.is_alive(node) && layout.child_at(parent, target) != Some(node) {
      ignore(layout.insert_child_at(parent, target, node))
    }
  }
}

///|
fn sync_scene_region(
  scene : @locus.SceneGraph,
  parent : @locus.SceneNodeId,
  region_group : TreeSlotNode[@locus.SceneNodeId],
) -> Unit {
  if !scene.contains(parent) || !region_group.alive {
    return
  }
  let desired : Array[@locus.SceneNodeId] = Array(
    capacity=region_group.leaf_count,
  )
  region_group.collect_leaves(desired)
  if desired.is_empty() {
    return
  }
  let base = region_group.prefix_count()
  let cur = scene.children(parent)
  let mut aligned = base + desired.length() <= cur.length()
  if aligned {
    for i = 0; i < desired.length(); i = i + 1 {
      if cur[base + i] != desired[i] {
        aligned = false
        break
      }
    }
  }
  if aligned {
    return
  }
  for i = 0; i < desired.length(); i = i + 1 {
    let target = base + i
    let node = desired[i]
    if scene.contains(node) {
      let live_children = scene.children(parent)
      if target >= live_children.length() || live_children[target] != node {
        ignore(scene.insert_child(parent, target, node))
      }
    }
  }
}

///|
fn sync_a11y_region(
  a11y : @a11y.A11yTree,
  parent : @a11y.A11yNodeId,
  region_group : TreeSlotNode[@a11y.A11yNodeId],
) -> Unit {
  if !a11y.is_alive(parent) || !region_group.alive {
    return
  }
  let desired : Array[@a11y.A11yNodeId] = Array(
    capacity=region_group.leaf_count,
  )
  region_group.collect_leaves(desired)
  if desired.is_empty() {
    return
  }
  let base = region_group.prefix_count()
  let cur = a11y.children(parent)
  let mut aligned = base + desired.length() <= cur.length()
  if aligned {
    for i = 0; i < desired.length(); i = i + 1 {
      if cur[base + i] != desired[i] {
        aligned = false
        break
      }
    }
  }
  if aligned {
    return
  }
  for i = 0; i < desired.length(); i = i + 1 {
    let target = base + i
    let node = desired[i]
    if a11y.is_alive(node) {
      let live_children = a11y.children(parent)
      if target >= live_children.length() || live_children[target] != node {
        ignore(a11y.reparent_node(node, parent, index=target))
      }
    }
  }
}

///|
/// Wraps `AppCore`'s `QueueScheduler` for `@headless.KeyedReconciler` so every
/// reconciled patch batch unconditionally executes a four-tree order sync
/// inside `AppCore::run_structural_slot_update` after all mounts and unmounts
/// complete (`D-01`).
priv struct ReconcileBatchScheduler {
  core : AppCore
  region_focus_group : @focus.FocusId
  after_batch : @delta.ScopedAction
}

///|
impl @delta.Scheduler for ReconcileBatchScheduler with fn schedule(self, task) {
  let core = self.core
  let focus_group = self.region_focus_group
  let after_batch = self.after_batch
  @delta.Scheduler::schedule(core.scheduler, () => {
    core.run_structural_slot_update(focus_group, () => {
      task()
      ignore(after_batch.run())
    })
  })
}

///|
impl @delta.Scheduler for ReconcileBatchScheduler with fn epoch(self) {
  @delta.Scheduler::epoch(self.core.scheduler)
}

///|
priv struct ForEachItemSlot {
  scope_id : @delta.ScopeId
  layout_group : TreeSlotNode[@layout.LayoutNodeId]
  scene_group : TreeSlotNode[@locus.SceneNodeId]
  a11y_group : TreeSlotNode[@a11y.A11yNodeId]
  focus_group : @focus.FocusId
}

///|
/// Controller handle returned by `ViewCtx::for_each_handle` for inspecting keys,
/// reconciliation stats/errors, triggering resync, or manually disposing the
/// dynamic list region.
pub struct ForEachHandle[T, K] {
  priv core : AppCore
  priv region_scope : @delta.OwnerScope?
  priv region_focus_group : @focus.FocusId
  priv reconciler : @headless.KeyedReconciler[T, K]?
  priv sync_fn : @delta.ScopedAction
  priv init_error : @headless.ReconcileError[K]?
}

///|
fn zero_reconciler_stats() -> @headless.ReconcilerStats {
  {
    item_count: 0,
    mounted_count: 0,
    total_mounts: 0,
    total_updates: 0,
    total_moves: 0,
    total_unmounts: 0,
    applied_batches: 0,
    applied_patches: 0,
    rejected_batches: 0,
  }
}

///|
/// Returns the ordered list of currently mounted keys in this `for_each` region.
pub fn[T, K] ForEachHandle::keys(self : ForEachHandle[T, K]) -> Array[K] {
  match self.reconciler {
    Some(rec) => rec.keys()
    None => []
  }
}

///|
/// Returns the number of currently mounted items in this `for_each` region.
pub fn[T, K] ForEachHandle::length(self : ForEachHandle[T, K]) -> Int32 {
  match self.reconciler {
    Some(rec) => rec.length()
    None => 0
  }
}

///|
/// Returns cumulative reconciliation counters (`total_mounts`, `total_unmounts`,
/// `total_updates`, `total_moves`, `applied_batches`, etc.).
pub fn[T, K] ForEachHandle::stats(
  self : ForEachHandle[T, K],
) -> @headless.ReconcilerStats {
  match self.reconciler {
    Some(rec) => rec.stats()
    None => zero_reconciler_stats()
  }
}

///|
/// Returns the last reconciliation error observed by this region, if any.
pub fn[T, K] ForEachHandle::last_error(
  self : ForEachHandle[T, K],
) -> @headless.ReconcileError[K]? {
  match self.reconciler {
    Some(rec) => rec.last_error()
    None => self.init_error
  }
}

///|
/// Returns `true` iff this `for_each` region and its backing reconciler are live.
pub fn[T, K] ForEachHandle::is_alive(self : ForEachHandle[T, K]) -> Bool {
  match self.reconciler {
    Some(rec) => rec.is_alive()
    None => false
  }
}

///|
/// Re-synchronizes the reconciler from its source `RxList` and re-aligns all
/// four retained trees (Layout, Scene, A11y, Focus) within the region's slot.
pub fn[T, K : Hash + Eq] ForEachHandle::resync(
  self : ForEachHandle[T, K],
) -> Result[Unit, @headless.ReconcileError[K]] {
  match self.reconciler {
    Some(rec) =>
      self.core.run_structural_slot_update(self.region_focus_group, () => {
        let res = rec.resync()
        ignore(self.sync_fn.run())
        res
      })
    None =>
      Err(
        match self.init_error {
          Some(err) => err
          None => @headless.ReconcileError::ParentScopeDisposed
        },
      )
  }
}

///|
/// Disposes this `for_each` region, clearing its scoped sync callback and
/// unmounting all item scopes.
pub fn[T, K] ForEachHandle::dispose(self : ForEachHandle[T, K]) -> Unit {
  self.sync_fn.clear()
  match self.reconciler {
    Some(rec) => rec.dispose()
    None => ()
  }
  match self.region_scope {
    Some(scope) => scope.dispose()
    None => ()
  }
}

///|
/// Terminates a `for_each_handle(...)` chain as `Unit` without `ignore(...)` warnings.
pub fn[T, K] ForEachHandle::mount(self : ForEachHandle[T, K]) -> Unit {
  ignore(self)
}

///|
/// Explicitly returns this `ForEachHandle`.
pub fn[T, K] ForEachHandle::handle(
  self : ForEachHandle[T, K],
) -> ForEachHandle[T, K] {
  self
}

///|
/// Mounts a keyed dynamic child list backed by `@headless.KeyedReconciler`
/// directly into the parent container (zero wrapper layout/scene/a11y box) and
/// returns a `ForEachHandle[T, K]` controller.
///
/// Interleaves accurately with static prefix/suffix siblings and peer dynamic
/// regions across Layout, Scene, A11y (including pass-through boxes without
/// `.a11y()`), and Focus (`Tab` ring DFS order), performing `O(|Delta|)` mount
/// and unmount work while preserving surviving item scopes, focused editors,
/// and `NativeSurfaceSlot` instances in place.
pub fn[T, K : Hash + Eq] ViewCtx::for_each_handle(
  self : ViewCtx,
  items : @delta.RxList[T],
  key_of~ : (T) -> K,
  render_item~ : (ViewCtx, @delta.Atom[T], @delta.Atom[Int32]) -> Unit,
  item_eq? : (T, T) -> Bool,
  on_error~ : ((@headless.ReconcileError[K]) -> Unit)? = None,
) -> ForEachHandle[T, K] {
  let core = self.core
  let region_scope = match core.rt.try_create_child_scope(owner=self.owner) {
    Some(s) => s
    None => {
      let err = @headless.ReconcileError::ParentScopeDisposed
      match on_error {
        Some(cb) => cb(err)
        None => ()
      }
      return {
        core,
        region_scope: None,
        region_focus_group: @focus.FocusId::none(),
        reconciler: None,
        sync_fn: @delta.ScopedAction::empty(core.rt, owner=self.owner),
        init_error: Some(err),
      }
    }
  }

  let parent_layout = self.parent_layout
  let parent_scene = self.parent_scene
  let parent_a11y = self.parent_a11y()
  let delegated_scroll_parent = self.delegated_scroll_parent

  let region_layout_group = self.layout_slot.append_group(core)
  let region_scene_group = self.scene_slot.append_group(core)
  let region_a11y_group = self.a11y_slot.append_group(core)
  let region_focus_group = register_focus_group(
    core,
    self.parent_focus,
    region_scope,
  )

  let item_slots : Map[K, ForEachItemSlot] = Map([])
  let after_batch = @delta.ScopedAction::empty(core.rt, owner=region_scope)
  let sync_fn = @delta.ScopedAction::empty(core.rt, owner=region_scope)
  let batch_sched : ReconcileBatchScheduler = {
    core,
    region_focus_group,
    after_batch,
  }

  region_scope.on_cleanup(() => {
    batch_sched.after_batch.clear()
    sync_fn.clear()
    item_slots.clear()
    region_layout_group.detach(core)
    region_scene_group.detach(core)
    region_a11y_group.detach(core)
  })

  let reconciler_res = @headless.KeyedReconciler::try_new(
    core.rt,
    owner=region_scope,
    source=items,
    key_of~,
    item_eq?,
    on_error?,
    scheduler=batch_sched,
    mount=mctx => {
      let item_layout_group = region_layout_group.append_group(core)
      let item_scene_group = region_scene_group.append_group(core)
      let item_a11y_group = region_a11y_group.append_group(core)
      let item_focus_group = register_focus_group(
        core,
        region_focus_group,
        mctx.scope,
      )
      let item_scope_id = mctx.scope.id()
      item_slots.set(mctx.key, {
        scope_id: item_scope_id,
        layout_group: item_layout_group,
        scene_group: item_scene_group,
        a11y_group: item_a11y_group,
        focus_group: item_focus_group,
      })
      mctx.scope.on_cleanup(() => {
        match item_slots.get(mctx.key) {
          Some(slot) =>
            if slot.scope_id == item_scope_id {
              item_slots.remove(mctx.key)
            }
          None => ()
        }
        item_layout_group.detach(core)
        item_scene_group.detach(core)
        item_a11y_group.detach(core)
      })
      let item_ctx : ViewCtx = {
        core,
        owner: mctx.scope,
        parent_layout,
        parent_scene,
        parent_a11y: item_a11y_group.effective_a11y_parent(parent_a11y),
        parent_focus: item_focus_group,
        layout_slot: item_layout_group,
        scene_slot: item_scene_group,
        a11y_slot: item_a11y_group,
        delegated_scroll_parent,
      }
      core.rt.untrack(() => {
        mctx.scope.with_scope(() => render_item(item_ctx, mctx.item, mctx.index))
      })
    },
  )

  let reconciler = match reconciler_res {
    Ok(rec) => rec
    Err(err) => {
      region_scope.dispose()
      match on_error {
        Some(cb) => cb(err)
        None => ()
      }
      return {
        core,
        region_scope: None,
        region_focus_group: @focus.FocusId::none(),
        reconciler: None,
        sync_fn: @delta.ScopedAction::empty(core.rt, owner=self.owner),
        init_error: Some(err),
      }
    }
  }

  let do_sync = () => {
    if !region_scope.is_alive() || !reconciler.is_alive() {
      return
    }
    let ordered_keys = reconciler.keys()
    let n = ordered_keys.length()
    let ordered_layouts : Array[TreeSlotNode[@layout.LayoutNodeId]] = Array(
      capacity=n,
    )
    let ordered_scenes : Array[TreeSlotNode[@locus.SceneNodeId]] = Array(
      capacity=n,
    )
    let ordered_a11ys : Array[TreeSlotNode[@a11y.A11yNodeId]] = Array(
      capacity=n,
    )
    let ordered_focus : Array[@focus.FocusId] = Array(capacity=n)
    for i = 0; i < n; i = i + 1 {
      match item_slots.get(ordered_keys[i]) {
        Some(slot) => {
          ordered_layouts.push(slot.layout_group)
          ordered_scenes.push(slot.scene_group)
          ordered_a11ys.push(slot.a11y_group)
          if slot.focus_group.is_valid() {
            ordered_focus.push(slot.focus_group)
          }
        }
        None => ()
      }
    }
    region_layout_group.reorder_children(ordered_layouts)
    region_scene_group.reorder_children(ordered_scenes)
    region_a11y_group.reorder_children(ordered_a11ys)
    sync_layout_region(core.layout, parent_layout, region_layout_group)
    sync_scene_region(core.scene, parent_scene, region_scene_group)
    let live_parent_a11y = region_a11y_group.effective_a11y_parent(parent_a11y)
    sync_a11y_region(core.a11y, live_parent_a11y, region_a11y_group)
    if region_focus_group.is_valid() {
      ignore(
        core.focus.reorder_children(ordered_focus, parent=region_focus_group),
      )
    }
  }

  ignore(after_batch.set(do_sync))
  ignore(sync_fn.set(do_sync))
  core.run_structural_slot_update(region_focus_group, do_sync)

  {
    core,
    region_scope: Some(region_scope),
    region_focus_group,
    reconciler: Some(reconciler),
    sync_fn,
    init_error: None,
  }
}

///|
/// Mounts a keyed dynamic child list directly into the parent container (zero
/// wrapper box), discarding the controller handle.
pub fn[T, K : Hash + Eq] ViewCtx::for_each(
  self : ViewCtx,
  items : @delta.RxList[T],
  key_of~ : (T) -> K,
  render_item~ : (ViewCtx, @delta.Atom[T], @delta.Atom[Int32]) -> Unit,
  item_eq? : (T, T) -> Bool,
  on_error~ : ((@headless.ReconcileError[K]) -> Unit)? = None,
) -> Unit {
  ignore(self.for_each_handle(items, key_of~, render_item~, item_eq?, on_error~))
}

///|
/// Mounts a keyed dynamic branch directly into the parent container (zero
/// wrapper box) while maintaining exact four-tree sibling order.
///
/// Only disposes the previous branch and mounts a new branch when `key()`
/// changes to an unequal value; multiple state writes within the same frame
/// coalesce on the session scheduler and mount only the final stable branch.
pub fn[K : Eq] ViewCtx::mount_keyed(
  self : ViewCtx,
  key : () -> K,
  build : (ViewCtx, K) -> Unit,
) -> Unit {
  let core = self.core
  let region_scope = match core.rt.try_create_child_scope(owner=self.owner) {
    Some(s) => s
    None => return
  }
  let parent_layout = self.parent_layout
  let parent_scene = self.parent_scene
  let parent_a11y = self.parent_a11y()
  let delegated_scroll_parent = self.delegated_scroll_parent

  let region_layout_group = self.layout_slot.append_group(core)
  let region_scene_group = self.scene_slot.append_group(core)
  let region_a11y_group = self.a11y_slot.append_group(core)
  let region_focus_group = register_focus_group(
    core,
    self.parent_focus,
    region_scope,
  )

  let active_scope : Ref[@delta.OwnerScope?] = Ref(None)
  let current_key : Ref[K?] = Ref(None)

  region_scope.on_cleanup(() => {
    current_key.val = None
    match active_scope.val {
      Some(s) => {
        active_scope.val = None
        s.dispose()
      }
      None => ()
    }
    region_layout_group.detach(core)
    region_scene_group.detach(core)
    region_a11y_group.detach(core)
  })

  ignore(
    region_scope.with_scope(() => {
      @delta.autorun_with_options(core.rt, scheduler=core.scheduler, _ctx => {
        if !region_scope.is_alive() {
          return
        }
        let next_key = key()
        match current_key.val {
          Some(prev_key) if prev_key == next_key => return
          _ => ()
        }
        core.rt.untrack(() => {
          if !region_scope.is_alive() {
            return
          }
          core.run_structural_slot_update(region_focus_group, () => {
            match active_scope.val {
              Some(prev_scope) => {
                active_scope.val = None
                prev_scope.dispose()
              }
              None => ()
            }
            if !region_scope.is_alive() {
              current_key.val = None
              return
            }
            match core.rt.try_create_child_scope(owner=region_scope) {
              Some(child_scope) => {
                active_scope.val = Some(child_scope)
                current_key.val = Some(next_key)
                let branch_layout = region_layout_group.append_group(core)
                let branch_scene = region_scene_group.append_group(core)
                let branch_a11y = region_a11y_group.append_group(core)
                child_scope.on_cleanup(() => {
                  branch_layout.detach(core)
                  branch_scene.detach(core)
                  branch_a11y.detach(core)
                })
                let child_ctx : ViewCtx = {
                  core,
                  owner: child_scope,
                  parent_layout,
                  parent_scene,
                  parent_a11y: branch_a11y.effective_a11y_parent(parent_a11y),
                  parent_focus: region_focus_group,
                  layout_slot: branch_layout,
                  scene_slot: branch_scene,
                  a11y_slot: branch_a11y,
                  delegated_scroll_parent,
                }
                child_scope.with_scope(() => build(child_ctx, next_key))
              }
              None => current_key.val = None
            }
          })
        })
      })
    }),
  )
}

///|
/// Mounts a dynamic subtree directly into the parent container whenever
/// `value()` evaluates to `Some(v)`, symmetrically disposing it on `None` and
/// remounting only when `v` changes to an unequal value (`D-01`, `REQ-02`).
pub fn[T : Eq] ViewCtx::mount_when_some(
  self : ViewCtx,
  value : () -> T?,
  build : (ViewCtx, T) -> Unit,
) -> Unit {
  let core = self.core
  let region_scope = match core.rt.try_create_child_scope(owner=self.owner) {
    Some(s) => s
    None => return
  }
  let parent_layout = self.parent_layout
  let parent_scene = self.parent_scene
  let parent_a11y = self.parent_a11y()
  let delegated_scroll_parent = self.delegated_scroll_parent

  let region_layout_group = self.layout_slot.append_group(core)
  let region_scene_group = self.scene_slot.append_group(core)
  let region_a11y_group = self.a11y_slot.append_group(core)
  let region_focus_group = register_focus_group(
    core,
    self.parent_focus,
    region_scope,
  )

  let active_scope : Ref[@delta.OwnerScope?] = Ref(None)
  let current_val : Ref[T?] = Ref(None)

  region_scope.on_cleanup(() => {
    current_val.val = None
    match active_scope.val {
      Some(s) => {
        active_scope.val = None
        s.dispose()
      }
      None => ()
    }
    region_layout_group.detach(core)
    region_scene_group.detach(core)
    region_a11y_group.detach(core)
  })

  ignore(
    region_scope.with_scope(() => {
      @delta.autorun_with_options(core.rt, scheduler=core.scheduler, _ctx => {
        if !region_scope.is_alive() {
          return
        }
        let next_opt = value()
        if current_val.val == next_opt {
          return
        }
        core.rt.untrack(() => {
          if !region_scope.is_alive() {
            return
          }
          core.run_structural_slot_update(region_focus_group, () => {
            match active_scope.val {
              Some(prev_scope) => {
                active_scope.val = None
                prev_scope.dispose()
              }
              None => ()
            }
            if !region_scope.is_alive() {
              current_val.val = None
              return
            }
            match next_opt {
              Some(next_val) =>
                match core.rt.try_create_child_scope(owner=region_scope) {
                  Some(child_scope) => {
                    active_scope.val = Some(child_scope)
                    current_val.val = Some(next_val)
                    let branch_layout = region_layout_group.append_group(core)
                    let branch_scene = region_scene_group.append_group(core)
                    let branch_a11y = region_a11y_group.append_group(core)
                    child_scope.on_cleanup(() => {
                      branch_layout.detach(core)
                      branch_scene.detach(core)
                      branch_a11y.detach(core)
                    })
                    let child_ctx : ViewCtx = {
                      core,
                      owner: child_scope,
                      parent_layout,
                      parent_scene,
                      parent_a11y: branch_a11y.effective_a11y_parent(
                        parent_a11y,
                      ),
                      parent_focus: region_focus_group,
                      layout_slot: branch_layout,
                      scene_slot: branch_scene,
                      a11y_slot: branch_a11y,
                      delegated_scroll_parent,
                    }
                    child_scope.with_scope(() => build(child_ctx, next_val))
                  }
                  None => current_val.val = None
                }
              None => current_val.val = None
            }
          })
        })
      })
    }),
  )
}

///|
/// Conditionally mounts or disposes a Run-Once subtree inside an isolated child
/// `@delta.OwnerScope` whenever `visible()` toggles, preserving exact four-tree
/// sibling order among static prefix/suffix siblings and peer dynamic regions.
pub fn ViewCtx::mount_dynamic(
  self : ViewCtx,
  visible : () -> Bool,
  build : (ViewCtx) -> Unit,
) -> Unit {
  let core = self.core
  let region_scope = match core.rt.try_create_child_scope(owner=self.owner) {
    Some(s) => s
    None => return
  }
  let parent_layout = self.parent_layout
  let parent_scene = self.parent_scene
  let parent_a11y = self.parent_a11y()
  let delegated_scroll_parent = self.delegated_scroll_parent

  let region_layout_group = self.layout_slot.append_group(core)
  let region_scene_group = self.scene_slot.append_group(core)
  let region_a11y_group = self.a11y_slot.append_group(core)
  let region_focus_group = register_focus_group(
    core,
    self.parent_focus,
    region_scope,
  )

  let active_scope : Ref[@delta.OwnerScope?] = Ref(None)
  let mounted : Ref[Bool] = Ref(false)

  region_scope.on_cleanup(() => {
    mounted.val = false
    match active_scope.val {
      Some(s) => {
        active_scope.val = None
        s.dispose()
      }
      None => ()
    }
    region_layout_group.detach(core)
    region_scene_group.detach(core)
    region_a11y_group.detach(core)
  })

  ignore(
    region_scope.with_scope(() => {
      @delta.autorun_with_options(core.rt, scheduler=core.scheduler, _ctx => {
        if !region_scope.is_alive() {
          return
        }
        let should_mount = visible()
        if should_mount == mounted.val {
          return
        }
        core.rt.untrack(() => {
          if !region_scope.is_alive() {
            return
          }
          core.run_structural_slot_update(region_focus_group, () => {
            if should_mount && !mounted.val {
              match core.rt.try_create_child_scope(owner=region_scope) {
                Some(child_scope) => {
                  active_scope.val = Some(child_scope)
                  mounted.val = true
                  let branch_layout = region_layout_group.append_group(core)
                  let branch_scene = region_scene_group.append_group(core)
                  let branch_a11y = region_a11y_group.append_group(core)
                  child_scope.on_cleanup(() => {
                    branch_layout.detach(core)
                    branch_scene.detach(core)
                    branch_a11y.detach(core)
                  })
                  let child_ctx : ViewCtx = {
                    core,
                    owner: child_scope,
                    parent_layout,
                    parent_scene,
                    parent_a11y: branch_a11y.effective_a11y_parent(parent_a11y),
                    parent_focus: region_focus_group,
                    layout_slot: branch_layout,
                    scene_slot: branch_scene,
                    a11y_slot: branch_a11y,
                    delegated_scroll_parent,
                  }
                  child_scope.with_scope(() => build(child_ctx))
                }
                None => ()
              }
            } else if !should_mount && mounted.val {
              mounted.val = false
              match active_scope.val {
                Some(s) => {
                  active_scope.val = None
                  s.dispose()
                }
                None => ()
              }
            }
          })
        })
      })
    }),
  )
}
