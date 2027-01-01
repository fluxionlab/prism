///|
/// Structured error returned or recorded by `VirtualTree` when an operation
/// encounters a disposed scope, duplicate business key across the entire tree,
/// missing node key, or out-of-bounds child index.
#derive(Eq, Debug)
pub(all) enum VirtualTreeError[K] {
  ParentScopeDisposed
  DuplicateKey(K)
  NodeNotFound(K)
  InvalidIndex(Int32)
}

///|
/// Declarative input node used to initialize or incrementally insert subtrees
/// into `VirtualTree`.
pub struct TreeNodeInput[T, K] {
  key : K
  data : T
  expanded : Bool
  children : Array[TreeNodeInput[T, K]]
}

///|
/// Constructs a `TreeNodeInput`.
pub fn[T, K] TreeNodeInput::new(
  key~ : K,
  data~ : T,
  expanded~ : Bool = false,
  children~ : Array[TreeNodeInput[T, K]] = [],
) -> TreeNodeInput[T, K] {
  { key, data, expanded, children, }
}

///|
/// Configuration for `VirtualTree`.
#derive(Eq, Debug)
pub struct VirtualTreeConfig {
  viewport_width : Double
  viewport_height : Double
  default_row_height : Double
  overscan : Int32
  indent_width : Double
  content_width : Double?
  preserve_anchor_at_top : Bool
  max_height_convergence_passes : Int32
}

///|
/// Constructs a sanitized `VirtualTreeConfig`.
pub fn VirtualTreeConfig::new(
  viewport_width~ : Double,
  viewport_height~ : Double,
  default_row_height~ : Double = 24.0,
  overscan~ : Int32 = 2,
  indent_width~ : Double = 16.0,
  content_width~ : Double? = None,
  preserve_anchor_at_top~ : Bool = false,
  max_height_convergence_passes~ : Int32 = 2,
) -> VirtualTreeConfig {
  let vw = sanitize_non_negative(viewport_width)
  let vh = sanitize_non_negative(viewport_height)
  let dh = sanitize_positive(default_row_height, 24.0)
  let ov = if overscan < 0 { 0 } else { overscan }
  let iw = sanitize_non_negative(indent_width)
  let cw = match content_width {
    Some(w) => Some(sanitize_non_negative(w))
    None => None
  }
  let passes = if max_height_convergence_passes < 0 {
    0
  } else if max_height_convergence_passes > 4 {
    4
  } else {
    max_height_convergence_passes
  }
  {
    viewport_width: vw,
    viewport_height: vh,
    default_row_height: dh,
    overscan: ov,
    indent_width: iw,
    content_width: cw,
    preserve_anchor_at_top,
    max_height_convergence_passes: passes,
  }
}

///|
/// Run-Once context passed to `render_row` when a visible tree node mounts in
/// its isolated `@delta.OwnerScope`.
///
/// `content_layout` and `content_scene` are indented by `depth * indent_width`.
pub struct TreeRowCtx[T, K] {
  key : K
  scope : @delta.OwnerScope
  data : @delta.Atom[T]
  index : @delta.Atom[Int32]
  depth : @delta.Atom[Int32]
  expanded : @delta.Atom[Bool]
  has_children : @delta.Atom[Bool]
  row_layout : @layout.LayoutNodeId
  row_scene : @locus.SceneNodeId
  content_layout : @layout.LayoutNodeId
  content_scene : @locus.SceneNodeId
  layout : @layout.LayoutEngine
  scene : @locus.SceneGraph
  runtime : @delta.Runtime
}

///|
/// Read-only snapshot of a visible flattened tree row derived from the single
/// authoritative tree projection.
#derive(Eq, Debug)
pub(all) struct VisibleTreeRowInfo[T, K] {
  key : K
  data : T
  visible_index : Int32
  depth : Int32
  indent_px : Double
  expanded : Bool
  has_children : Bool
}

///|
/// Read-only inspection snapshot of a currently mounted tree row instance.
#derive(Eq, Debug)
pub(all) struct MountedTreeRowInfo {
  scope_id : @delta.ScopeId
  row_layout : @layout.LayoutNodeId
  row_scene : @locus.SceneNodeId
  content_layout : @layout.LayoutNodeId
  content_scene : @locus.SceneNodeId
  visible_index : Int32
  depth : Int32
  indent_px : Double
  expanded : Bool
  has_children : Bool
  top : Double
  height : Double
}

///|
/// Cumulative diagnostics and activity counters for `VirtualTree`.
#derive(Eq, Debug)
pub(all) struct VirtualTreeStats {
  total_node_count : Int32
  visible_row_count : Int32
  mounted_count : Int32
  pinned_count : Int32
  total_mounts : Int32
  total_unmounts : Int32
  expand_ops : Int32
  collapse_ops : Int32
  rejected_ops : Int32
}

///|
priv struct MountedTreeRow[T] {
  scope_id : @delta.ScopeId
  data_atom : @delta.Atom[T]
  depth_atom : @delta.Atom[Int32]
  expanded_atom : @delta.Atom[Bool]
  has_children_atom : @delta.Atom[Bool]
  content_layout : @layout.LayoutNodeId
  content_scene : @locus.SceneNodeId
  mut current_indent_px : Double
}

///|
fn make_tree_content_style(indent_px : Double) -> @layout.BoxStyle {
  @layout.block_style()
  .with_margin(
    @layout.DimensionEdges::new(
      @layout.px(0.0),
      @layout.px(0.0),
      @layout.px(0.0),
      @layout.px(indent_px),
    ),
  )
  .with_flex_shrink(0.0)
}

///|
fn[K] array_insert_at(arr : Array[K], index : Int32, value : K) -> Unit {
  let n = arr.length()
  arr.push(value)
  let mut i = n
  while i > index {
    arr[i] = arr[i - 1]
    i -= 1
  }
  arr[index] = value
}

///|
fn[K : Eq] array_remove_first(arr : Array[K], target : K) -> Bool {
  let n = arr.length()
  let mut found : Int32 = -1
  for i = 0; i < n; i = i + 1 {
    if arr[i] == target {
      found = i
      break
    }
  }
  if found < 0 {
    return false
  }
  for i = found; i + 1 < n; i = i + 1 {
    arr[i] = arr[i + 1]
  }
  ignore(arr.pop())
  if arr.is_empty() ||
    (arr.capacity() > 16 && arr.length() * 4 <= arr.capacity()) {
    arr.shrink_to_fit()
  } else {
    arr.release_unused(placeholder=arr[0])
  }
  true
}

///|
/// Iteratively converts a single `@virtual.TreeNodeInput[T, K]` tree into
/// `@headless.TreeNodeInput[T, K]` using an explicit stack (zero recursion) so
/// deeply nested trees cannot overflow the call stack.
fn[T, K] convert_tree_node_input(
  input : TreeNodeInput[T, K],
) -> @headless.TreeNodeInput[T, K] {
  let root_children : Array[@headless.TreeNodeInput[T, K]] = Array(
    capacity=input.children.length(),
  )
  let root_out = @headless.TreeNodeInput::new(
    key=input.key,
    data=input.data,
    expanded=input.expanded,
    children=root_children,
  )
  if input.children.is_empty() {
    return root_out
  }
  let stack : Array[(TreeNodeInput[T, K], Array[@headless.TreeNodeInput[T, K]])] = [
    (input, root_children),
  ]
  while !stack.is_empty() {
    let (src, dst_children) = stack.pop().unwrap()
    let count = src.children.length()
    for i = 0; i < count; i = i + 1 {
      let child = src.children[i]
      let child_out_children : Array[@headless.TreeNodeInput[T, K]] = Array(
        capacity=child.children.length(),
      )
      dst_children.push(
        @headless.TreeNodeInput::new(
          key=child.key,
          data=child.data,
          expanded=child.expanded,
          children=child_out_children,
        ),
      )
      if !child.children.is_empty() {
        stack.push((child, child_out_children))
      }
    }
  }
  root_out
}

///|
/// Iteratively converts an array of `@virtual.TreeNodeInput[T, K]` roots into
/// `@headless.TreeNodeInput[T, K]`.
fn[T, K] convert_tree_node_inputs(
  inputs : Array[TreeNodeInput[T, K]],
) -> Array[@headless.TreeNodeInput[T, K]] {
  let n = inputs.length()
  let out : Array[@headless.TreeNodeInput[T, K]] = Array(capacity=n)
  for i = 0; i < n; i = i + 1 {
    out.push(convert_tree_node_input(inputs[i]))
  }
  out
}

///|
fn[K] map_reconcile_error(
  err : @headless.ReconcileError[K],
) -> VirtualTreeError[K] {
  match err {
    @headless.ReconcileError::ParentScopeDisposed =>
      VirtualTreeError::ParentScopeDisposed
    @headless.ReconcileError::DuplicateKey(k) =>
      VirtualTreeError::DuplicateKey(k)
    @headless.ReconcileError::NodeNotFound(k) =>
      VirtualTreeError::NodeNotFound(k)
    @headless.ReconcileError::InvalidIndex(i) =>
      VirtualTreeError::InvalidIndex(i)
    @headless.ReconcileError::InvalidPatch(_) =>
      VirtualTreeError::ParentScopeDisposed
  }
}

///|
/// Collapsible hierarchical virtual tree composing `@headless.TreeKeyProjection`
/// for zero-per-node-scope flattened key projection and `VirtualList[K, K]` as
/// its single authoritative windowing kernel.
///
/// Maintains full-tree key uniqueness (including collapsed subtrees),
/// incrementally splices only affected visible descendants into
/// `projection.target() : @delta.RxList[K]` on expand/collapse/insert/remove,
/// updates expand indicators via fine-grained `@delta.Atom[Bool]`, preserves
/// surviving and pinned row scopes (`total_mounts` unchanged), and bounds live
/// resources by `window + 2 * overscan + pinned` even at `100,000+` nodes.
pub struct VirtualTree[T, K] {
  priv rt : @delta.Runtime
  priv layout : @layout.LayoutEngine
  priv tree_scope : @delta.OwnerScope
  priv projection : @headless.TreeKeyProjection[T, K]
  priv mut root_keys : Array[K]
  priv inner_list : VirtualList[K, K]
  priv mut tree_pinned_keys : Map[K, Unit]
  priv mut mounted_tree_rows : Map[K, MountedTreeRow[T]]
  priv mut estimate_height : ((T, Int32) -> Double)?
  priv mut on_error : ((VirtualTreeError[K]) -> Unit)?
  priv mut collapse_all_fn : (() -> Result[Unit, @headless.ReconcileError[K]])?
  priv mut roots_effect : @delta.EffectHandle?
  priv indent_width_ref : Ref[Double]
  priv mut last_error : VirtualTreeError[K]?
  priv mut extra_expand_ops : Int32
  priv mut extra_collapse_ops : Int32
  priv mut extra_rejected_ops : Int32
  priv mut disposed : Bool
}

///|
/// Creates and mounts a `VirtualTree` attached to `owner`.
///
/// Atomically rejects tree-wide duplicate business keys (including inside
/// collapsed subtrees) or a disposed/disposing `owner` scope with zero leaks.
pub fn[T, K : Hash + Eq] VirtualTree::try_new(
  rt : @delta.Runtime,
  layout : @layout.LayoutEngine,
  scene : @locus.SceneGraph,
  roots~ : Array[TreeNodeInput[T, K]],
  owner~ : @delta.OwnerScope,
  config~ : VirtualTreeConfig,
  render_row~ : (TreeRowCtx[T, K]) -> Unit,
  estimate_height~ : ((T, Int32) -> Double)? = None,
  parent_layout? : @layout.LayoutNodeId,
  parent_scene? : @locus.SceneNodeId,
  router? : @locus.PointerRouter,
  on_error~ : ((VirtualTreeError[K]) -> Unit)? = None,
) -> Result[VirtualTree[T, K], VirtualTreeError[K]] {
  // Step 1: Iteratively convert declarative inputs before allocating scopes.
  let headless_roots = convert_tree_node_inputs(roots)

  // Step 2: Acquire isolated child scope under owner (rejects DISPOSING/disposed).
  let tree_scope = match rt.try_create_child_scope(owner~) {
    Some(s) => s
    None => return Err(VirtualTreeError::ParentScopeDisposed)
  }

  // Step 3: Delegate authoritative full-tree table and visible key projection
  // to @headless.TreeKeyProjection (no on_error closure passed here to guarantee
  // zero Perceus RC cycles between VirtualTree and TreeKeyProjection).
  let projection = match
    @headless.TreeKeyProjection::try_new(
      rt,
      owner=tree_scope,
      roots=headless_roots,
    ) {
    Ok(p) => p
    Err(err) => {
      tree_scope.dispose()
      return Err(map_reconcile_error(err))
    }
  }

  let root_keys : Array[K] = Array(capacity=roots.length())
  for r in roots {
    root_keys.push(r.key)
  }

  let visible_list = projection.target()
  let mounted_tree_rows : Map[K, MountedTreeRow[T]] = Map([])
  let indent_width_ref : Ref[Double] = Ref(config.indent_width)

  let list_estimate : ((K) -> Double)? = match estimate_height {
    Some(est) =>
      Some(k => {
        match projection.node_snapshot(k) {
          Some(snap) => sanitize_height(est(snap.data, snap.depth))
          None => config.default_row_height
        }
      })
    None => None
  }

  let list_config = VirtualListConfig::new(
    viewport_width=config.viewport_width,
    viewport_height=config.viewport_height,
    default_row_height=config.default_row_height,
    overscan=config.overscan,
    content_width=config.content_width,
    preserve_anchor_at_top=config.preserve_anchor_at_top,
    max_height_convergence_passes=config.max_height_convergence_passes,
  )

  // Step 4: Compose VirtualList as the single windowing kernel driven by
  // projection.target().
  let inner_list_res = VirtualList::try_new(
    rt,
    layout,
    scene,
    visible_list,
    owner=tree_scope,
    config=list_config,
    key_of=k => k,
    estimate_height=list_estimate,
    parent_layout?,
    parent_scene?,
    router?,
    render_row=row_ctx => {
      let snap = match projection.node_snapshot(row_ctx.key) {
        Some(s) => s
        None => return
      }
      let indent_px = snap.depth.to_double() * indent_width_ref.val
      let data_atom = @delta.atom_with_eq(rt, snap.data, (_, _) => false)
      let depth_atom = @delta.atom(rt, snap.depth)
      let expanded_atom = @delta.atom(rt, snap.expanded)
      let has_children_atom = @delta.atom(rt, snap.has_children)
      let content_scene = row_ctx.scene.create_node(
        visual=@locus.NodeVisual::container(),
        scope=row_ctx.scope,
      )
      let content_layout = row_ctx.layout.create_node(
        style=make_tree_content_style(indent_px),
        user_tag=content_scene.to_u64(),
        owner=row_ctx.scope,
      )
      if !content_scene.is_valid() || !content_layout.is_valid() {
        return
      }
      ignore(row_ctx.scene.append_child(row_ctx.row_scene, content_scene))
      ignore(row_ctx.layout.append_child(row_ctx.row_layout, content_layout))
      let row_scope_id = row_ctx.scope.id()
      mounted_tree_rows.set(row_ctx.key, {
        scope_id: row_scope_id,
        data_atom,
        depth_atom,
        expanded_atom,
        has_children_atom,
        content_layout,
        content_scene,
        current_indent_px: indent_px,
      })
      row_ctx.scope.on_cleanup(() => {
        match mounted_tree_rows.get(row_ctx.key) {
          Some(entry) =>
            if entry.scope_id == row_scope_id {
              mounted_tree_rows.remove(row_ctx.key)
            }
          None => ()
        }
      })
      render_row({
        key: row_ctx.key,
        scope: row_ctx.scope,
        data: data_atom,
        index: row_ctx.index,
        depth: depth_atom,
        expanded: expanded_atom,
        has_children: has_children_atom,
        row_layout: row_ctx.row_layout,
        row_scene: row_ctx.row_scene,
        content_layout,
        content_scene,
        layout: row_ctx.layout,
        scene: row_ctx.scene,
        runtime: row_ctx.runtime,
      })
    },
  )

  let inner_list = match inner_list_res {
    Ok(il) => il
    Err(VirtualListError::DuplicateKey(k)) => {
      tree_scope.dispose()
      return Err(VirtualTreeError::DuplicateKey(k))
    }
    Err(_) => {
      tree_scope.dispose()
      return Err(VirtualTreeError::ParentScopeDisposed)
    }
  }

  let tree_pinned_keys : Map[K, Unit] = Map([])
  inner_list.set_external_pinned_keys(Some(tree_pinned_keys))

  // Captures only `projection` (never `tree`) and is cleared in `tree_scope.on_cleanup`
  // so `VirtualTree::collapse_all` keeps its unconstrained `[T, K]` public signature.
  let collapse_all_fn : (() -> Result[Unit, @headless.ReconcileError[K]])? = Some(() => {
      projection.collapse_all()
    },
  )

  let tree : VirtualTree[T, K] = {
    rt,
    layout,
    tree_scope,
    projection,
    root_keys,
    inner_list,
    tree_pinned_keys,
    mounted_tree_rows,
    estimate_height,
    on_error,
    collapse_all_fn,
    roots_effect: None,
    indent_width_ref,
    last_error: None,
    extra_expand_ops: 0,
    extra_collapse_ops: 0,
    extra_rejected_ops: 0,
    disposed: false,
  }

  tree_scope.on_cleanup(() => {
    tree.disposed = true
    match tree.roots_effect {
      Some(eff) => {
        eff.dispose()
        tree.roots_effect = None
      }
      None => ()
    }
    tree.estimate_height = None
    tree.on_error = None
    tree.collapse_all_fn = None
    tree.inner_list.set_external_pinned_keys(None)
    tree.tree_pinned_keys.clear()
    tree.tree_pinned_keys = Map([])
    tree.mounted_tree_rows.clear()
    tree.mounted_tree_rows = Map([])
    tree.root_keys = []
  })

  Ok(tree)
}

///|
fn[T, K] VirtualTree::is_live(self : VirtualTree[T, K]) -> Bool {
  !self.disposed && self.rt.is_scope_alive(self.tree_scope.id())
}

///|
fn[T, K] VirtualTree::record_error(
  self : VirtualTree[T, K],
  err : VirtualTreeError[K],
) -> Unit {
  self.last_error = Some(err)
  self.extra_rejected_ops += 1
  match self.on_error {
    Some(cb) => cb(err)
    None => ()
  }
}

///|
fn[T, K] VirtualTree::record_projection_error(
  self : VirtualTree[T, K],
  err : VirtualTreeError[K],
) -> Unit {
  self.last_error = Some(err)
  match self.on_error {
    Some(cb) => cb(err)
    None => ()
  }
}

///|
fn[T, K : Hash + Eq] VirtualTree::prune_stale_pins(
  self : VirtualTree[T, K],
) -> Unit {
  if self.tree_pinned_keys.is_empty() {
    return
  }
  let stale_pins : Array[K] = []
  for pk, _ in self.tree_pinned_keys {
    if !self.projection.contains_key(pk) {
      stale_pins.push(pk)
    }
  }
  for pk in stale_pins {
    self.tree_pinned_keys.remove(pk)
  }
}

///|
/// Sets the expanded state of `key`, incrementally splicing only its affected
/// visible descendants into the underlying `VirtualList` and updating its
/// fine-grained `expanded` atom without rebuilding the node or any surviving
/// sibling/pinned row scope.
///
/// Returns `Ok(true)` if the state changed, `Ok(false)` if already in the
/// requested state.
pub fn[T, K : Hash + Eq] VirtualTree::set_expanded(
  self : VirtualTree[T, K],
  key : K,
  expanded : Bool,
) -> Result[Bool, VirtualTreeError[K]] {
  if !self.is_live() {
    let err = VirtualTreeError::ParentScopeDisposed
    self.record_error(err)
    return Err(err)
  }
  let changed = match self.projection.set_expanded(key, expanded) {
    Ok(c) => c
    Err(err) => {
      let mapped = map_reconcile_error(err)
      self.record_projection_error(mapped)
      return Err(mapped)
    }
  }
  if !changed {
    return Ok(false)
  }
  match self.mounted_tree_rows.get(key) {
    Some(row) =>
      if self.is_live() && self.rt.is_scope_alive(row.scope_id) {
        self.rt.batch(() => row.expanded_atom.set(expanded))
      }
    None => ()
  }
  Ok(true)
}

///|
/// Expands `key`. Returns `Ok(true)` if it transitioned from collapsed to expanded.
pub fn[T, K : Hash + Eq] VirtualTree::expand(
  self : VirtualTree[T, K],
  key : K,
) -> Result[Bool, VirtualTreeError[K]] {
  self.set_expanded(key, true)
}

///|
/// Collapses `key`. Returns `Ok(true)` if it transitioned from expanded to collapsed.
pub fn[T, K : Hash + Eq] VirtualTree::collapse(
  self : VirtualTree[T, K],
  key : K,
) -> Result[Bool, VirtualTreeError[K]] {
  self.set_expanded(key, false)
}

///|
/// Toggles the expanded state of `key` and returns the new expanded state.
pub fn[T, K : Hash + Eq] VirtualTree::toggle_expanded(
  self : VirtualTree[T, K],
  key : K,
) -> Result[Bool, VirtualTreeError[K]] {
  if !self.is_live() {
    let err = VirtualTreeError::ParentScopeDisposed
    self.record_error(err)
    return Err(err)
  }
  let next = match self.projection.toggle(key) {
    Ok(v) => v
    Err(err) => {
      let mapped = map_reconcile_error(err)
      self.record_projection_error(mapped)
      return Err(mapped)
    }
  }
  match self.mounted_tree_rows.get(key) {
    Some(row) =>
      if self.is_live() && self.rt.is_scope_alive(row.scope_id) {
        self.rt.batch(() => row.expanded_atom.set(next))
      }
    None => ()
  }
  Ok(next)
}

///|
/// Expands all nodes in the tree while preserving surviving mounted row scopes.
pub fn[T, K : Hash + Eq] VirtualTree::expand_all(
  self : VirtualTree[T, K],
) -> Unit {
  if !self.is_live() {
    return
  }
  let before_ops = self.projection.stats().expand_ops
  match self.projection.expand_all() {
    Ok(_) => {
      if self.projection.stats().expand_ops == before_ops {
        self.extra_expand_ops += 1
      }
      self.rt.batch(() => {
        for _, row in self.mounted_tree_rows {
          if !self.is_live() {
            break
          }
          if self.rt.is_scope_alive(row.scope_id) {
            row.expanded_atom.set(true)
          }
        }
      })
    }
    Err(_) => ()
  }
}

///|
/// Collapses all nodes to root level while preserving surviving root row scopes.
pub fn[T, K] VirtualTree::collapse_all(self : VirtualTree[T, K]) -> Unit {
  if !self.is_live() {
    return
  }
  let before_ops = self.projection.stats().collapse_ops
  let res = match self.collapse_all_fn {
    Some(f) => f()
    None => return
  }
  match res {
    Ok(_) => {
      if self.projection.stats().collapse_ops == before_ops {
        self.extra_collapse_ops += 1
      }
      self.rt.batch(() => {
        for _, row in self.mounted_tree_rows {
          if !self.is_live() {
            break
          }
          if self.rt.is_scope_alive(row.scope_id) {
            row.expanded_atom.set(false)
          }
        }
      })
    }
    Err(_) => ()
  }
}

///|
/// Inserts a node (and any nested children) under `parent_key` (or as a root
/// when `parent_key` is `None`) at `index`.
///
/// Atomically rejects tree-wide duplicate keys, missing parent, or out-of-bounds
/// `index` before mutating any state.
pub fn[T, K : Hash + Eq] VirtualTree::insert_node(
  self : VirtualTree[T, K],
  parent_key : K?,
  index : Int32,
  node_input : TreeNodeInput[T, K],
) -> Result[Unit, VirtualTreeError[K]] {
  if !self.is_live() {
    let err = VirtualTreeError::ParentScopeDisposed
    self.record_error(err)
    return Err(err)
  }
  let parent_was_leaf = match parent_key {
    Some(pk) =>
      self.projection.contains_key(pk) && !self.projection.has_children(pk)
    None => false
  }
  let headless_input = convert_tree_node_input(node_input)
  let res = match parent_key {
    Some(pk) =>
      self.projection.insert_subtree(parent=pk, index~, headless_input)
    None => self.projection.insert_subtree(index~, headless_input)
  }
  match res {
    Ok(_) => ()
    Err(err) => {
      let mapped = map_reconcile_error(err)
      self.record_projection_error(mapped)
      return Err(mapped)
    }
  }
  if parent_key is None {
    array_insert_at(self.root_keys, index, node_input.key)
  }
  if parent_was_leaf {
    match parent_key {
      Some(pk) =>
        match self.mounted_tree_rows.get(pk) {
          Some(row) =>
            if self.is_live() && self.rt.is_scope_alive(row.scope_id) {
              self.rt.batch(() => row.has_children_atom.set(true))
            }
          None => ()
        }
      None => ()
    }
  }
  Ok(())
}

///|
/// Removes `key` and its entire subtree from the tree, incrementally splicing
/// out any visible rows, clearing stale pins for removed keys, and returning
/// the total number of removed nodes.
pub fn[T, K : Hash + Eq] VirtualTree::remove_subtree(
  self : VirtualTree[T, K],
  key : K,
) -> Result[Int32, VirtualTreeError[K]] {
  if !self.is_live() {
    let err = VirtualTreeError::ParentScopeDisposed
    self.record_error(err)
    return Err(err)
  }
  let parent_key = self.projection.parent_key(key)
  let mut remove_res : Result[Int32, @headless.ReconcileError[K]] = Err(
    @headless.ReconcileError::NodeNotFound(key),
  )
  // Batch projection removal with stale-pin pruning so inner_list.reconcile()
  // immediately observes the authoritative pin set on batch flush.
  self.rt.batch(() => {
    remove_res = self.projection.remove_subtree(key)
    match remove_res {
      Ok(_) => {
        if parent_key is None {
          ignore(array_remove_first(self.root_keys, key))
        }
        self.prune_stale_pins()
      }
      Err(_) => ()
    }
  })
  let removed_count = match remove_res {
    Ok(c) => c
    Err(err) => {
      let mapped = map_reconcile_error(err)
      self.record_projection_error(mapped)
      return Err(mapped)
    }
  }
  match parent_key {
    Some(pk) =>
      if self.projection.contains_key(pk) && !self.projection.has_children(pk) {
        match self.mounted_tree_rows.get(pk) {
          Some(row) =>
            if self.is_live() && self.rt.is_scope_alive(row.scope_id) {
              self.rt.batch(() => row.has_children_atom.set(false))
            }
          None => ()
        }
      }
    None => ()
  }
  Ok(removed_count)
}

///|
/// Updates the payload data of `key` in place without rebuilding its row scope.
pub fn[T, K : Hash + Eq] VirtualTree::update_node_data(
  self : VirtualTree[T, K],
  key : K,
  data : T,
) -> Result[Unit, VirtualTreeError[K]] {
  if !self.is_live() {
    let err = VirtualTreeError::ParentScopeDisposed
    self.record_error(err)
    return Err(err)
  }
  match self.projection.update_data(key, data) {
    Ok(_) => ()
    Err(err) => {
      let mapped = map_reconcile_error(err)
      self.record_projection_error(mapped)
      return Err(mapped)
    }
  }
  match self.estimate_height {
    Some(est) =>
      match (self.inner_list.index_of_key(key), self.projection.depth(key)) {
        (Some(vidx), Some(depth)) => {
          let next_h = sanitize_height(est(data, depth))
          ignore(self.inner_list.update_row_height(vidx, next_h))
        }
        _ => ()
      }
    None => ()
  }
  match self.mounted_tree_rows.get(key) {
    Some(row) =>
      if self.is_live() && self.rt.is_scope_alive(row.scope_id) {
        self.rt.batch(() => row.data_atom.set(data))
      }
    None => ()
  }
  Ok(())
}

///|
/// Replaces the entire tree atomically after validating full-tree key
/// uniqueness, preserving surviving mounted row scopes and updating their
/// metadata reactively.
pub fn[T, K : Hash + Eq] VirtualTree::replace_roots(
  self : VirtualTree[T, K],
  roots : Array[TreeNodeInput[T, K]],
) -> Result[Unit, VirtualTreeError[K]] {
  if !self.is_live() {
    let err = VirtualTreeError::ParentScopeDisposed
    self.record_error(err)
    return Err(err)
  }
  let headless_roots = convert_tree_node_inputs(roots)

  // Snapshot pre-existing mounted rows (key -> scope_id) so post-replace sync
  // updates ONLY surviving rows and never double-notifies newly mounted rows.
  let pre_existing_mounted : Map[K, @delta.ScopeId] = Map(
    [],
    capacity=self.mounted_tree_rows.length(),
  )
  for mk, row in self.mounted_tree_rows {
    pre_existing_mounted.set(mk, row.scope_id)
  }

  let mut replace_res : Result[Unit, @headless.ReconcileError[K]] = Ok(())
  let iw = self.indent_width_ref.val
  self.rt.batch(() => {
    replace_res = self.projection.replace_roots(headless_roots)
    match replace_res {
      Err(_) => return
      Ok(_) => ()
    }
    let next_roots : Array[K] = Array(capacity=roots.length())
    for r in roots {
      next_roots.push(r.key)
    }
    self.root_keys = next_roots
    self.prune_stale_pins()
    if !self.is_live() {
      return
    }
    for k, row in self.mounted_tree_rows {
      if !self.is_live() {
        break
      }
      match pre_existing_mounted.get(k) {
        Some(prev_scope_id) => if prev_scope_id != row.scope_id { continue }
        None => continue
      }
      if !self.rt.is_scope_alive(row.scope_id) {
        continue
      }
      match self.projection.node_snapshot(k) {
        Some(snap) => {
          if !snap.visible {
            continue
          }
          let next_indent = snap.depth.to_double() * iw
          if row.current_indent_px != next_indent &&
            self.layout.is_alive(row.content_layout) {
            row.current_indent_px = next_indent
            ignore(
              self.layout.set_style(
                row.content_layout,
                make_tree_content_style(next_indent),
              ),
            )
          }
          row.data_atom.set(snap.data)
          row.depth_atom.set(snap.depth)
          row.expanded_atom.set(snap.expanded)
          row.has_children_atom.set(snap.has_children)
        }
        None => ()
      }
    }
  })
  match replace_res {
    Ok(_) => Ok(())
    Err(err) => {
      let mapped = map_reconcile_error(err)
      self.record_projection_error(mapped)
      Err(mapped)
    }
  }
}

///|
/// Iteratively clones `inputs` while merging existing expanded state from
/// `projection` according to the deterministic three-category key rule:
/// - Existing expanded key -> `true`
/// - Existing collapsed key -> `false`
/// - Newly introduced key -> `input.expanded`
fn[T, K : Hash + Eq] merge_tree_expanded_state(
  projection : @headless.TreeKeyProjection[T, K],
  inputs : Array[TreeNodeInput[T, K]],
) -> Array[TreeNodeInput[T, K]] {
  let out : Array[TreeNodeInput[T, K]] = Array(capacity=inputs.length())
  let stack : Array[(TreeNodeInput[T, K], Array[TreeNodeInput[T, K]])] = []
  for i = 0; i < inputs.length(); i = i + 1 {
    let node = inputs[i]
    let expanded = if projection.contains_key(node.key) {
      projection.is_expanded(node.key)
    } else {
      node.expanded
    }
    let children_out : Array[TreeNodeInput[T, K]] = Array(
      capacity=node.children.length(),
    )
    out.push(
      TreeNodeInput::new(
        key=node.key,
        data=node.data,
        expanded~,
        children=children_out,
      ),
    )
    if !node.children.is_empty() {
      stack.push((node, children_out))
    }
  }
  while !stack.is_empty() {
    let (src, dst_children) = stack.pop().unwrap()
    let count = src.children.length()
    for i = 0; i < count; i = i + 1 {
      let child = src.children[i]
      let expanded = if projection.contains_key(child.key) {
        projection.is_expanded(child.key)
      } else {
        child.expanded
      }
      let child_out_children : Array[TreeNodeInput[T, K]] = Array(
        capacity=child.children.length(),
      )
      dst_children.push(
        TreeNodeInput::new(
          key=child.key,
          data=child.data,
          expanded~,
          children=child_out_children,
        ),
      )
      if !child.children.is_empty() {
        stack.push((child, child_out_children))
      }
    }
  }
  out
}

///|
/// Reactively binds this `VirtualTree`'s root forest to `get_roots`.
///
/// Whenever reactive dependencies read inside `get_roots()` change, the tree
/// merges existing expansion states (`expanded -> true`, `collapsed -> false`,
/// new key -> `node.expanded`) before invoking `replace_roots`, preserving
/// surviving row scopes and user expand/collapse state. Calling `bind_roots`
/// again disposes the previous binding effect.
pub fn[T, K : Hash + Eq] VirtualTree::bind_roots(
  self : VirtualTree[T, K],
  get_roots : () -> Array[TreeNodeInput[T, K]],
  scheduler? : &@delta.Scheduler,
) -> Unit {
  if !self.is_live() {
    return
  }
  match self.roots_effect {
    Some(prev) => {
      prev.dispose()
      self.roots_effect = None
    }
    None => ()
  }
  let eff = self.tree_scope.with_scope(() => {
    match scheduler {
      Some(sched) =>
        @delta.autorun_with_options(self.rt, scheduler=sched, _ctx => {
          if !self.is_live() {
            return
          }
          let raw_roots = get_roots()
          self.rt.untrack(() => {
            if !self.is_live() {
              return
            }
            let merged = merge_tree_expanded_state(self.projection, raw_roots)
            ignore(self.replace_roots(merged))
          })
        })
      None =>
        @delta.autorun(self.rt, () => {
          if !self.is_live() {
            return
          }
          let raw_roots = get_roots()
          self.rt.untrack(() => {
            if !self.is_live() {
              return
            }
            let merged = merge_tree_expanded_state(self.projection, raw_roots)
            ignore(self.replace_roots(merged))
          })
        })
    }
  })
  if !self.is_live() {
    eff.dispose()
    self.roots_effect = None
  } else {
    self.roots_effect = Some(eff)
  }
}

///|
/// Updates per-depth indentation width in `O(mounted)` time without rebuilding
/// any mounted row scope.
pub fn[T, K : Hash + Eq] VirtualTree::set_indent_width(
  self : VirtualTree[T, K],
  indent_width : Double,
) -> Unit {
  if !self.is_live() {
    return
  }
  let iw = sanitize_non_negative(indent_width)
  if iw == self.indent_width_ref.val {
    return
  }
  self.indent_width_ref.val = iw
  for k, row in self.mounted_tree_rows {
    match self.projection.depth(k) {
      Some(depth) => {
        let next_indent = depth.to_double() * iw
        if row.current_indent_px != next_indent &&
          self.layout.is_alive(row.content_layout) {
          row.current_indent_px = next_indent
          ignore(
            self.layout.set_style(
              row.content_layout,
              make_tree_content_style(next_indent),
            ),
          )
        }
      }
      None => ()
    }
  }
}

///|
pub fn[T, K] VirtualTree::indent_width(self : VirtualTree[T, K]) -> Double {
  self.indent_width_ref.val
}

///|
pub fn[T, K : Hash + Eq] VirtualTree::pin_key(
  self : VirtualTree[T, K],
  key : K,
) -> Bool {
  if !self.is_live() || !self.projection.contains_key(key) {
    return false
  }
  if self.tree_pinned_keys.contains(key) {
    return false
  }
  self.tree_pinned_keys.set(key, ())
  self.inner_list.reconcile()
  true
}

///|
pub fn[T, K : Hash + Eq] VirtualTree::unpin_key(
  self : VirtualTree[T, K],
  key : K,
) -> Bool {
  if !self.is_live() || !self.tree_pinned_keys.contains(key) {
    return false
  }
  self.tree_pinned_keys.remove(key)
  self.inner_list.reconcile()
  true
}

///|
pub fn[T, K : Hash + Eq] VirtualTree::is_pinned(
  self : VirtualTree[T, K],
  key : K,
) -> Bool {
  self.tree_pinned_keys.contains(key)
}

///|
pub fn[T, K : Hash + Eq] VirtualTree::clear_pins(
  self : VirtualTree[T, K],
) -> Unit {
  if !self.is_live() || self.tree_pinned_keys.is_empty() {
    return
  }
  self.tree_pinned_keys.clear()
  self.inner_list.reconcile()
}

///|
pub fn[T, K : Hash + Eq] VirtualTree::set_scroll_y(
  self : VirtualTree[T, K],
  y : Double,
) -> Double {
  self.inner_list.set_scroll_y(y)
}

///|
pub fn[T, K : Hash + Eq] VirtualTree::set_scroll_x(
  self : VirtualTree[T, K],
  x : Double,
) -> Double {
  self.inner_list.set_scroll_x(x)
}

///|
pub fn[T, K : Hash + Eq] VirtualTree::set_scroll_offset(
  self : VirtualTree[T, K],
  x : Double,
  y : Double,
) -> (Double, Double) {
  self.inner_list.set_scroll_offset(x, y)
}

///|
pub fn[T, K : Hash + Eq] VirtualTree::scroll_by(
  self : VirtualTree[T, K],
  dy : Double,
) -> Double {
  self.inner_list.scroll_by(dy)
}

///|
/// Scrolls vertically by the minimum amount needed so that visible row
/// `visible_index` (in `0 ..< visible_count()`) is completely inside the
/// viewport.
pub fn[T, K : Hash + Eq] VirtualTree::scroll_index_into_view(
  self : VirtualTree[T, K],
  visible_index : Int32,
) -> Bool {
  if !self.is_live() {
    return false
  }
  self.inner_list.scroll_index_into_view(visible_index)
}

///|
/// Clears any pending target recorded by `scroll_index_into_view`.
pub fn[T, K] VirtualTree::clear_pending_scroll_into_view(
  self : VirtualTree[T, K],
) -> Unit {
  self.inner_list.clear_pending_scroll_into_view()
}

///|
/// Reactively binds this `VirtualTree`'s viewport `(width, height)` to a
/// closure by delegating to the underlying `VirtualList`.
pub fn[T, K : Hash + Eq] VirtualTree::bind_viewport_size(
  self : VirtualTree[T, K],
  get_size : () -> (Double, Double),
  scheduler? : &@delta.Scheduler,
) -> Unit {
  if !self.is_live() {
    return
  }
  self.inner_list.bind_viewport_size(get_size, scheduler?)
}

///|
pub fn[T, K : Hash + Eq] VirtualTree::set_viewport_size(
  self : VirtualTree[T, K],
  width : Double,
  height : Double,
) -> Unit {
  self.inner_list.set_viewport_size(width, height)
}

///|
pub fn[T, K : Hash + Eq] VirtualTree::set_content_width(
  self : VirtualTree[T, K],
  width : Double?,
) -> Unit {
  self.inner_list.set_content_width(width)
}

///|
pub fn[T, K] VirtualTree::set_preserve_anchor_at_top(
  self : VirtualTree[T, K],
  enabled : Bool,
) -> Unit {
  self.inner_list.set_preserve_anchor_at_top(enabled)
}

///|
pub fn[T, K : Hash + Eq] VirtualTree::update_row_height(
  self : VirtualTree[T, K],
  visible_index : Int32,
  new_height : Double,
) -> Bool {
  self.inner_list.update_row_height(visible_index, new_height)
}

///|
pub fn[T, K : Hash + Eq] VirtualTree::update_key_height(
  self : VirtualTree[T, K],
  key : K,
  new_height : Double,
) -> Bool {
  self.inner_list.update_key_height(key, new_height)
}

///|
pub fn[T, K : Hash + Eq] VirtualTree::reconcile(
  self : VirtualTree[T, K],
) -> Unit {
  self.inner_list.reconcile()
}

///|
pub fn[T, K : Hash + Eq] VirtualTree::sync_measured_heights(
  self : VirtualTree[T, K],
) -> Int32 {
  self.inner_list.sync_measured_heights()
}

///|
pub fn[T, K : Hash + Eq] VirtualTree::sync_layout(
  self : VirtualTree[T, K],
  measurer : &@layout.TextMeasurer,
  scale_factor~ : Double = 1.0,
) -> VirtualSyncStats {
  self.inner_list.sync_layout(measurer, scale_factor~)
}

///|
pub fn[T, K : Hash + Eq] VirtualTree::sync_layout_from_root(
  self : VirtualTree[T, K],
  layout_root : @layout.LayoutNodeId,
  root_width : Double,
  root_height : Double,
  measurer : &@layout.TextMeasurer,
  scale_factor~ : Double = 1.0,
) -> VirtualSyncStats {
  self.inner_list.sync_layout_from_root(
    layout_root,
    root_width,
    root_height,
    measurer,
    scale_factor~,
  )
}

///|
/// Disposes this `VirtualTree`, its internal `TreeKeyProjection`, its
/// underlying `VirtualList`, and all mounted row scopes.
pub fn[T, K] VirtualTree::dispose(self : VirtualTree[T, K]) -> Unit {
  if self.disposed {
    return
  }
  self.disposed = true
  self.tree_scope.dispose()
}

///|
/// Returns the owned `@delta.OwnerScope` of this `VirtualTree`.
pub fn[T, K] VirtualTree::scope(
  self : VirtualTree[T, K],
) -> @delta.OwnerScope {
  self.tree_scope
}

///|
/// Returns the configured maximum measured-height convergence passes (`0..=4`).
pub fn[T, K] VirtualTree::max_height_convergence_passes(
  self : VirtualTree[T, K],
) -> Int32 {
  self.inner_list.max_height_convergence_passes()
}

///|
pub fn[T, K] VirtualTree::is_disposed(self : VirtualTree[T, K]) -> Bool {
  self.disposed || !self.rt.is_scope_alive(self.tree_scope.id())
}

///|
pub fn[T, K] VirtualTree::last_error(
  self : VirtualTree[T, K],
) -> VirtualTreeError[K]? {
  self.last_error
}

///|
pub fn[T, K] VirtualTree::clear_error(self : VirtualTree[T, K]) -> Unit {
  self.last_error = None
}

///|
pub fn[T, K] VirtualTree::viewport_layout(
  self : VirtualTree[T, K],
) -> @layout.LayoutNodeId {
  self.inner_list.viewport_layout()
}

///|
pub fn[T, K] VirtualTree::content_layout(
  self : VirtualTree[T, K],
) -> @layout.LayoutNodeId {
  self.inner_list.content_layout()
}

///|
pub fn[T, K] VirtualTree::viewport_scene(
  self : VirtualTree[T, K],
) -> @locus.SceneNodeId {
  self.inner_list.viewport_scene()
}

///|
pub fn[T, K] VirtualTree::content_scene(
  self : VirtualTree[T, K],
) -> @locus.SceneNodeId {
  self.inner_list.content_scene()
}

///|
pub fn[T, K] VirtualTree::viewport_width(self : VirtualTree[T, K]) -> Double {
  self.inner_list.viewport_width()
}

///|
pub fn[T, K] VirtualTree::viewport_height(self : VirtualTree[T, K]) -> Double {
  self.inner_list.viewport_height()
}

///|
pub fn[T, K] VirtualTree::scroll_x(self : VirtualTree[T, K]) -> Double {
  self.inner_list.scroll_x()
}

///|
pub fn[T, K] VirtualTree::scroll_y(self : VirtualTree[T, K]) -> Double {
  self.inner_list.scroll_y()
}

///|
pub fn[T, K] VirtualTree::max_scroll_x(self : VirtualTree[T, K]) -> Double {
  self.inner_list.max_scroll_x()
}

///|
pub fn[T, K] VirtualTree::max_scroll_y(self : VirtualTree[T, K]) -> Double {
  self.inner_list.max_scroll_y()
}

///|
pub fn[T, K] VirtualTree::total_height(self : VirtualTree[T, K]) -> Double {
  self.inner_list.total_height()
}

///|
pub fn[T, K] VirtualTree::total_node_count(self : VirtualTree[T, K]) -> Int32 {
  self.projection.node_count()
}

///|
pub fn[T, K] VirtualTree::visible_count(self : VirtualTree[T, K]) -> Int32 {
  self.inner_list.item_count()
}

///|
pub fn[T, K] VirtualTree::mounted_count(self : VirtualTree[T, K]) -> Int32 {
  self.inner_list.mounted_count()
}

///|
pub fn[T, K] VirtualTree::pinned_count(self : VirtualTree[T, K]) -> Int32 {
  self.tree_pinned_keys.length()
}

///|
pub fn[T, K] VirtualTree::visible_range(
  self : VirtualTree[T, K],
) -> (Int32, Int32) {
  self.inner_list.visible_range()
}

///|
pub fn[T, K] VirtualTree::materialized_range(
  self : VirtualTree[T, K],
) -> (Int32, Int32) {
  self.inner_list.materialized_range()
}

///|
pub fn[T, K] VirtualTree::row_offset(
  self : VirtualTree[T, K],
  visible_index : Int32,
) -> Double {
  self.inner_list.row_offset(visible_index)
}

///|
pub fn[T, K] VirtualTree::row_height(
  self : VirtualTree[T, K],
  visible_index : Int32,
) -> Double? {
  self.inner_list.row_height(visible_index)
}

///|
pub fn[T, K : Hash + Eq] VirtualTree::contains_key(
  self : VirtualTree[T, K],
  key : K,
) -> Bool {
  self.projection.contains_key(key)
}

///|
pub fn[T, K : Hash + Eq] VirtualTree::is_expanded(
  self : VirtualTree[T, K],
  key : K,
) -> Bool? {
  if self.projection.contains_key(key) {
    Some(self.projection.is_expanded(key))
  } else {
    None
  }
}

///|
pub fn[T, K : Hash + Eq] VirtualTree::node_depth(
  self : VirtualTree[T, K],
  key : K,
) -> Int32? {
  self.projection.depth(key)
}

///|
pub fn[T, K : Hash + Eq] VirtualTree::has_children(
  self : VirtualTree[T, K],
  key : K,
) -> Bool? {
  if self.projection.contains_key(key) {
    Some(self.projection.has_children(key))
  } else {
    None
  }
}

///|
pub fn[T, K : Hash + Eq] VirtualTree::node_data(
  self : VirtualTree[T, K],
  key : K,
) -> T? {
  self.projection.data(key)
}

///|
pub fn[T, K : Hash + Eq] VirtualTree::child_keys(
  self : VirtualTree[T, K],
  key : K,
) -> Array[K]? {
  if self.projection.contains_key(key) {
    Some(self.projection.children_of(key))
  } else {
    None
  }
}

///|
pub fn[T, K] VirtualTree::root_keys(self : VirtualTree[T, K]) -> Array[K] {
  self.root_keys.copy()
}

///|
pub fn[T, K : Hash + Eq] VirtualTree::visible_index_of(
  self : VirtualTree[T, K],
  key : K,
) -> Int32? {
  self.inner_list.index_of_key(key)
}

///|
pub fn[T, K] VirtualTree::visible_key_at(
  self : VirtualTree[T, K],
  visible_index : Int32,
) -> K? {
  self.inner_list.key_at(visible_index)
}

///|
pub fn[T, K : Hash + Eq] VirtualTree::visible_row_at(
  self : VirtualTree[T, K],
  visible_index : Int32,
) -> VisibleTreeRowInfo[T, K]? {
  match self.inner_list.key_at(visible_index) {
    Some(k) =>
      match self.projection.node_snapshot(k) {
        Some(snap) =>
          Some({
            key: k,
            data: snap.data,
            visible_index,
            depth: snap.depth,
            indent_px: snap.depth.to_double() * self.indent_width_ref.val,
            expanded: snap.expanded,
            has_children: snap.has_children,
          })
        None => None
      }
    None => None
  }
}

///|
pub fn[T, K : Hash + Eq] VirtualTree::mounted_row_info(
  self : VirtualTree[T, K],
  key : K,
) -> MountedTreeRowInfo? {
  match
    (
      self.inner_list.mounted_row_info(key),
      self.mounted_tree_rows.get(key),
      self.projection.node_snapshot(key),
    ) {
    (Some(base), Some(row), Some(snap)) =>
      Some({
        scope_id: base.scope_id,
        row_layout: base.row_layout,
        row_scene: base.row_scene,
        content_layout: row.content_layout,
        content_scene: row.content_scene,
        visible_index: base.index,
        depth: snap.depth,
        indent_px: snap.depth.to_double() * self.indent_width_ref.val,
        expanded: snap.expanded,
        has_children: snap.has_children,
        top: base.top,
        height: base.height,
      })
    _ => None
  }
}

///|
pub fn[T, K] VirtualTree::stats(self : VirtualTree[T, K]) -> VirtualTreeStats {
  let ls = self.inner_list.stats()
  let ps = self.projection.stats()
  {
    total_node_count: ps.total_node_count,
    visible_row_count: ls.item_count,
    mounted_count: ls.mounted_count,
    pinned_count: self.tree_pinned_keys.length(),
    total_mounts: ls.total_mounts,
    total_unmounts: ls.total_unmounts,
    expand_ops: ps.expand_ops + self.extra_expand_ops,
    collapse_ops: ps.collapse_ops + self.extra_collapse_ops,
    rejected_ops: ps.rejected_ops + self.extra_rejected_ops,
  }
}
