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
/// authoritative tree node table.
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
priv struct TreeNode[T, K] {
  mut data : T
  parent : K?
  children : Array[K]
  mut expanded : Bool
  depth : Int32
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
  true
}

///|
/// Iteratively validates uniqueness across `inputs` (and optionally against an
/// existing `existing_nodes` map) and returns the flattened `(nodes, root_keys,
/// visible_keys)` without recursion so deeply nested trees cannot overflow the
/// call stack.
fn[T, K : Hash + Eq] parse_tree_inputs(
  inputs : Array[TreeNodeInput[T, K]],
  root_parent : K?,
  base_depth : Int32,
  root_visible : Bool,
  existing_nodes : Map[K, TreeNode[T, K]]?,
) -> Result[(Map[K, TreeNode[T, K]], Array[K], Array[K]), VirtualTreeError[K]] {
  let parsed : Map[K, TreeNode[T, K]] = Map([])
  let top_keys : Array[K] = Array(capacity=inputs.length())
  let visible_keys : Array[K] = []
  let stack : Array[(TreeNodeInput[T, K], K?, Int32, Bool)] = []

  let mut r = inputs.length() - 1
  while r >= 0 {
    stack.push((inputs[r], root_parent, base_depth, root_visible))
    r -= 1
  }

  while !stack.is_empty() {
    let (input, parent_k, depth, is_vis) = stack.pop().unwrap()
    if parsed.contains(input.key) {
      return Err(VirtualTreeError::DuplicateKey(input.key))
    }
    match existing_nodes {
      Some(existing) =>
        if existing.contains(input.key) {
          return Err(VirtualTreeError::DuplicateKey(input.key))
        }
      None => ()
    }
    let child_count = input.children.length()
    let child_keys : Array[K] = Array(capacity=child_count)
    for c = 0; c < child_count; c = c + 1 {
      child_keys.push(input.children[c].key)
    }
    parsed.set(input.key, {
      data: input.data,
      parent: parent_k,
      children: child_keys,
      expanded: input.expanded,
      depth,
    })
    if depth == base_depth {
      top_keys.push(input.key)
    }
    if is_vis {
      visible_keys.push(input.key)
    }
    let children_vis = is_vis && input.expanded
    let mut c = child_count - 1
    while c >= 0 {
      stack.push((input.children[c], Some(input.key), depth + 1, children_vis))
      c -= 1
    }
  }

  Ok((parsed, top_keys, visible_keys))
}

///|
/// Collapsible hierarchical virtual tree composing `VirtualList[K, K]` as its
/// single authoritative windowing kernel (`D-04`).
///
/// Maintains a single authoritative full-tree node table (`nodes`) rejecting
/// duplicate business keys across the entire tree (including collapsed
/// subtrees), incrementally splices only affected visible descendants into an
/// internal `@delta.RxList[K]` on expand/collapse/insert/remove, updates expand
/// indicators via fine-grained `@delta.Atom[Bool]`, preserves surviving and
/// Pinned row scopes (`total_mounts` unchanged), and bounds live resources by
/// `window + 2 * overscan + pinned` even at `100,000+` nodes.
pub struct VirtualTree[T, K] {
  priv rt : @delta.Runtime
  priv layout : @layout.LayoutEngine
  priv tree_scope : @delta.OwnerScope
  priv mut nodes : Map[K, TreeNode[T, K]]
  priv mut root_keys : Array[K]
  priv visible_list : @delta.RxList[K]
  priv inner_list : VirtualList[K, K]
  priv mut tree_pinned_keys : Map[K, Unit]
  priv mut mounted_tree_rows : Map[K, MountedTreeRow[T]]
  priv mut estimate_height : ((T, Int32) -> Double)?
  priv mut on_error : ((VirtualTreeError[K]) -> Unit)?
  priv indent_width_ref : Ref[Double]
  priv mut last_error : VirtualTreeError[K]?
  priv mut expand_ops : Int32
  priv mut collapse_ops : Int32
  priv mut rejected_ops : Int32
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
  on_error~ : ((VirtualTreeError[K]) -> Unit)? = None,
) -> Result[VirtualTree[T, K], VirtualTreeError[K]] {
  // Step 1: Validate full-tree uniqueness iteratively before any scope/node allocation.
  let (nodes, root_keys, initial_visible) = match
    parse_tree_inputs(roots, None, 0, true, None) {
    Ok(res) => res
    Err(err) => return Err(err)
  }

  // Step 2: Acquire isolated child scope under owner.
  let tree_scope = match rt.try_create_child_scope(owner~) {
    Some(s) => s
    None => return Err(VirtualTreeError::ParentScopeDisposed)
  }

  let visible_list = tree_scope.with_scope(() => {
    @delta.rx_list(rt, initial_visible)
  })
  let mounted_tree_rows : Map[K, MountedTreeRow[T]] = Map([])
  let indent_width_ref : Ref[Double] = Ref(config.indent_width)

  let list_estimate : ((K) -> Double)? = match estimate_height {
    Some(est) =>
      Some(k => {
        match nodes.get(k) {
          Some(node) => sanitize_height(est(node.data, node.depth))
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

  // Step 3: Compose VirtualList as the single windowing kernel (synchronous
  // internal RxList -> VirtualList projection so tree and flat index stay
  // strictly atomic across consecutive expand/collapse/insert/remove calls).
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
    render_row=row_ctx => {
      let node = match nodes.get(row_ctx.key) {
        Some(n) => n
        None => return
      }
      let indent_px = node.depth.to_double() * indent_width_ref.val
      let data_atom = @delta.atom_with_eq(rt, node.data, (_, _) => false)
      let depth_atom = @delta.atom(rt, node.depth)
      let expanded_atom = @delta.atom(rt, node.expanded)
      let has_children_atom = @delta.atom(rt, !node.children.is_empty())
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

  let tree : VirtualTree[T, K] = {
    rt,
    layout,
    tree_scope,
    nodes,
    root_keys,
    visible_list,
    inner_list,
    tree_pinned_keys: Map([]),
    mounted_tree_rows,
    estimate_height,
    on_error,
    indent_width_ref,
    last_error: None,
    expand_ops: 0,
    collapse_ops: 0,
    rejected_ops: 0,
    disposed: false,
  }

  tree_scope.on_cleanup(() => {
    tree.disposed = true
    tree.estimate_height = None
    tree.on_error = None
    tree.tree_pinned_keys.clear()
    tree.tree_pinned_keys = Map([])
    tree.mounted_tree_rows.clear()
    tree.mounted_tree_rows = Map([])
    tree.nodes.clear()
    tree.nodes = Map([])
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
  self.rejected_ops += 1
  match self.on_error {
    Some(cb) => cb(err)
    None => ()
  }
}

///|
/// Iteratively collects all currently visible descendants of `key` in pre-order.
/// Returns an empty array when `key` is missing or collapsed (`!node.expanded`).
fn[T, K : Hash + Eq] VirtualTree::collect_visible_descendants(
  self : VirtualTree[T, K],
  key : K,
) -> Array[K] {
  let result : Array[K] = []
  let node = match self.nodes.get(key) {
    Some(n) => n
    None => return result
  }
  if !node.expanded {
    return result
  }
  let stack : Array[K] = []
  let mut i = node.children.length() - 1
  while i >= 0 {
    stack.push(node.children[i])
    i -= 1
  }
  while !stack.is_empty() {
    let cur = stack.pop().unwrap()
    result.push(cur)
    match self.nodes.get(cur) {
      Some(cn) =>
        if cn.expanded {
          let mut j = cn.children.length() - 1
          while j >= 0 {
            stack.push(cn.children[j])
            j -= 1
          }
        }
      None => ()
    }
  }
  result
}

///|
/// Iteratively counts all currently visible descendants of `key`.
/// Returns `0` when `key` is missing or collapsed (`!node.expanded`).
fn[T, K : Hash + Eq] VirtualTree::count_visible_descendants(
  self : VirtualTree[T, K],
  key : K,
) -> Int32 {
  let node = match self.nodes.get(key) {
    Some(n) => n
    None => return 0
  }
  if !node.expanded {
    return 0
  }
  let mut count : Int32 = 0
  let stack : Array[K] = []
  for ck in node.children {
    stack.push(ck)
  }
  while !stack.is_empty() {
    let cur = stack.pop().unwrap()
    count += 1
    match self.nodes.get(cur) {
      Some(cn) =>
        if cn.expanded {
          for ck in cn.children {
            stack.push(ck)
          }
        }
      None => ()
    }
  }
  count
}

///|
/// Iteratively collects `key` and all of its descendants (visible or hidden).
fn[T, K : Hash + Eq] VirtualTree::collect_all_subtree_keys(
  self : VirtualTree[T, K],
  key : K,
) -> Array[K] {
  let result : Array[K] = []
  let stack : Array[K] = [key]
  while !stack.is_empty() {
    let cur = stack.pop().unwrap()
    result.push(cur)
    match self.nodes.get(cur) {
      Some(cn) =>
        for ck in cn.children {
          stack.push(ck)
        }
      None => ()
    }
  }
  result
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
  let node = match self.nodes.get(key) {
    Some(n) => n
    None => {
      let err = VirtualTreeError::NodeNotFound(key)
      self.record_error(err)
      return Err(err)
    }
  }
  if node.expanded == expanded {
    return Ok(false)
  }

  // When collapsing a visible node, measure its currently visible descendants
  // while `node.expanded == true`, then commit the new flag & counter BEFORE
  // splicing so any effect triggered by splice observes committed tree state.
  let vis_idx_opt = self.inner_list.index_of_key(key)
  let remove_count : Int32 = if !expanded && vis_idx_opt is Some(_) {
    self.count_visible_descendants(key)
  } else {
    0
  }

  // Commit authoritative node flag and counter before splicing visible rows.
  node.expanded = expanded
  if expanded {
    self.expand_ops += 1
  } else {
    self.collapse_ops += 1
  }

  // If this node is currently in the visible flat list, splice only its subtree.
  match vis_idx_opt {
    Some(vis_idx) =>
      if expanded {
        let descendants = self.collect_visible_descendants(key)
        if !descendants.is_empty() {
          ignore(self.visible_list.splice(vis_idx + 1, 0, inserted=descendants))
          self.sync_visible_pins()
        }
      } else if remove_count > 0 {
        ignore(self.visible_list.splice(vis_idx + 1, remove_count))
      }
    None => ()
  }

  // Post-commit reactive update of the node's expand indicator atom.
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
  match self.nodes.get(key) {
    Some(node) => {
      let next = !node.expanded
      match self.set_expanded(key, next) {
        Ok(_) => Ok(next)
        Err(err) => Err(err)
      }
    }
    None => {
      let err = VirtualTreeError::NodeNotFound(key)
      self.record_error(err)
      Err(err)
    }
  }
}

///|
/// Expands all nodes in the tree while preserving surviving mounted row scopes.
pub fn[T, K : Hash + Eq] VirtualTree::expand_all(
  self : VirtualTree[T, K],
) -> Unit {
  if !self.is_live() {
    return
  }
  for _, node in self.nodes {
    node.expanded = true
  }
  let all_visible : Array[K] = Array(capacity=self.nodes.length())
  let stack : Array[K] = []
  let mut r = self.root_keys.length() - 1
  while r >= 0 {
    stack.push(self.root_keys[r])
    r -= 1
  }
  while !stack.is_empty() {
    let cur = stack.pop().unwrap()
    all_visible.push(cur)
    match self.nodes.get(cur) {
      Some(cn) => {
        let mut j = cn.children.length() - 1
        while j >= 0 {
          stack.push(cn.children[j])
          j -= 1
        }
      }
      None => ()
    }
  }
  self.visible_list.replace_data(all_visible)
  self.sync_visible_pins()
  self.expand_ops += 1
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

///|
/// Collapses all nodes to root level while preserving surviving root row scopes.
pub fn[T, K] VirtualTree::collapse_all(self : VirtualTree[T, K]) -> Unit {
  if !self.is_live() {
    return
  }
  for _, node in self.nodes {
    node.expanded = false
  }
  self.visible_list.replace_data(self.root_keys.copy())
  self.collapse_ops += 1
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

  let (base_depth, siblings_len, parent_visible_and_expanded) = match
    parent_key {
    Some(pk) =>
      match self.nodes.get(pk) {
        Some(parent_node) => {
          let is_vis_exp = parent_node.expanded &&
            self.inner_list.index_of_key(pk) is Some(_)
          (parent_node.depth + 1, parent_node.children.length(), is_vis_exp)
        }
        None => {
          let err = VirtualTreeError::NodeNotFound(pk)
          self.record_error(err)
          return Err(err)
        }
      }
    None => (0, self.root_keys.length(), true)
  }

  if index < 0 || index > siblings_len {
    let err = VirtualTreeError::InvalidIndex(index)
    self.record_error(err)
    return Err(err)
  }

  // Atomic tree-wide uniqueness validation before mutating.
  let (parsed_nodes, _, new_visible_keys) = match
    parse_tree_inputs(
      [node_input],
      parent_key,
      base_depth,
      parent_visible_and_expanded,
      Some(self.nodes),
    ) {
    Ok(res) => res
    Err(err) => {
      self.record_error(err)
      return Err(err)
    }
  }

  // Compute exact visible splice position BEFORE mutating parent.children / root_keys.
  let vis_insert_idx : Int32? = if parent_visible_and_expanded {
    match parent_key {
      Some(pk) => {
        let parent_node = self.nodes.get(pk).unwrap()
        let p_vis = self.inner_list.index_of_key(pk).unwrap()
        if index == 0 {
          Some(p_vis + 1)
        } else if index < siblings_len {
          self.inner_list.index_of_key(parent_node.children[index])
        } else {
          let prev_sib = parent_node.children[siblings_len - 1]
          let prev_vis = self.inner_list.index_of_key(prev_sib).unwrap()
          let prev_desc = self.count_visible_descendants(prev_sib)
          Some(prev_vis + 1 + prev_desc)
        }
      }
      None =>
        if index == 0 {
          Some(0)
        } else if index < siblings_len {
          self.inner_list.index_of_key(self.root_keys[index])
        } else {
          Some(self.inner_list.item_count())
        }
    }
  } else {
    None
  }

  // Commit parsed nodes into the authoritative map.
  for k, n in parsed_nodes {
    self.nodes.set(k, n)
  }
  let mut parent_gained_first_child = false
  match parent_key {
    Some(pk) => {
      let parent_node = self.nodes.get(pk).unwrap()
      parent_gained_first_child = parent_node.children.is_empty()
      array_insert_at(parent_node.children, index, node_input.key)
    }
    None => array_insert_at(self.root_keys, index, node_input.key)
  }

  // Splice newly visible keys into VirtualList.
  match vis_insert_idx {
    Some(vidx) =>
      if !new_visible_keys.is_empty() {
        ignore(self.visible_list.splice(vidx, 0, inserted=new_visible_keys))
      }
    None => ()
  }

  // Update parent's has_children atom if it transitioned from leaf to branch.
  if parent_gained_first_child {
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
  let target = match self.nodes.get(key) {
    Some(n) => n
    None => {
      let err = VirtualTreeError::NodeNotFound(key)
      self.record_error(err)
      return Err(err)
    }
  }
  let parent_key = target.parent
  let all_removed = self.collect_all_subtree_keys(key)
  let vis_removal : (Int32, Int32)? = match self.inner_list.index_of_key(key) {
    Some(vidx) => Some((vidx, 1 + self.count_visible_descendants(key)))
    None => None
  }

  // Detach from parent or roots and erase all removed keys from self.nodes.
  let mut parent_became_leaf = false
  match parent_key {
    Some(pk) =>
      match self.nodes.get(pk) {
        Some(pnode) => {
          ignore(array_remove_first(pnode.children, key))
          parent_became_leaf = pnode.children.is_empty()
        }
        None => ()
      }
    None => ignore(array_remove_first(self.root_keys, key))
  }
  for rk in all_removed {
    self.nodes.remove(rk)
  }

  // Splice out visible range first, then release any pins held on removed keys.
  match vis_removal {
    Some((vidx, count)) => ignore(self.visible_list.splice(vidx, count))
    None => ()
  }
  if !self.tree_pinned_keys.is_empty() || self.inner_list.pinned_count() > 0 {
    for rk in all_removed {
      self.tree_pinned_keys.remove(rk)
      ignore(self.inner_list.unpin_key(rk))
    }
  }

  if parent_became_leaf {
    match parent_key {
      Some(pk) =>
        match self.mounted_tree_rows.get(pk) {
          Some(row) =>
            if self.is_live() && self.rt.is_scope_alive(row.scope_id) {
              self.rt.batch(() => row.has_children_atom.set(false))
            }
          None => ()
        }
      None => ()
    }
  }
  Ok(all_removed.length())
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
  let node = match self.nodes.get(key) {
    Some(n) => n
    None => {
      let err = VirtualTreeError::NodeNotFound(key)
      self.record_error(err)
      return Err(err)
    }
  }
  node.data = data
  match self.estimate_height {
    Some(est) =>
      match self.inner_list.index_of_key(key) {
        Some(vidx) => {
          let next_h = sanitize_height(est(data, node.depth))
          ignore(self.inner_list.update_row_height(vidx, next_h))
        }
        None => ()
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
  let (next_nodes, next_roots, next_visible) = match
    parse_tree_inputs(roots, None, 0, true, None) {
    Ok(res) => res
    Err(err) => {
      self.record_error(err)
      return Err(err)
    }
  }

  // Collect keys removed by this replacement so stale pins are released.
  let removed_keys : Array[K] = []
  for old_k, _ in self.nodes {
    if !next_nodes.contains(old_k) {
      removed_keys.push(old_k)
    }
  }

  // Snapshot pre-existing mounted rows (key -> scope_id) so post-replace sync
  // updates ONLY surviving rows and never double-notifies newly mounted rows.
  let pre_existing_mounted : Map[K, @delta.ScopeId] = Map(
    [],
    capacity=self.mounted_tree_rows.length(),
  )
  for mk, row in self.mounted_tree_rows {
    pre_existing_mounted.set(mk, row.scope_id)
  }

  // Update self.nodes IN PLACE so the closure's map reference sees new nodes.
  self.nodes.clear()
  for k, n in next_nodes {
    self.nodes.set(k, n)
  }
  self.root_keys = next_roots

  // Batch visible list replacement with surviving-row atom updates so surviving
  // rows observe index + data/depth/expanded/has_children atomically in one pass,
  // while newly mounted rows run their single initial mount read only once.
  let iw = self.indent_width_ref.val
  self.rt.batch(() => {
    self.visible_list.replace_data(next_visible)
    if !self.tree_pinned_keys.is_empty() || self.inner_list.pinned_count() > 0 {
      for rk in removed_keys {
        self.tree_pinned_keys.remove(rk)
        ignore(self.inner_list.unpin_key(rk))
      }
    }
    self.sync_visible_pins()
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
      match self.nodes.get(k) {
        Some(node) => {
          let next_indent = node.depth.to_double() * iw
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
          row.data_atom.set(node.data)
          row.depth_atom.set(node.depth)
          row.expanded_atom.set(node.expanded)
          row.has_children_atom.set(!node.children.is_empty())
        }
        None => ()
      }
    }
  })
  Ok(())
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
    match self.nodes.get(k) {
      Some(node) => {
        let next_indent = node.depth.to_double() * iw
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
fn[T, K : Hash + Eq] VirtualTree::sync_visible_pins(
  self : VirtualTree[T, K],
) -> Unit {
  if !self.is_live() || self.tree_pinned_keys.is_empty() {
    return
  }
  for pk, _ in self.tree_pinned_keys {
    if self.inner_list.index_of_key(pk) is Some(_) &&
      !self.inner_list.is_pinned(pk) {
      ignore(self.inner_list.pin_key(pk))
    }
  }
}

///|
pub fn[T, K : Hash + Eq] VirtualTree::pin_key(
  self : VirtualTree[T, K],
  key : K,
) -> Bool {
  if !self.is_live() || !self.nodes.contains(key) {
    return false
  }
  if self.tree_pinned_keys.contains(key) {
    return false
  }
  self.tree_pinned_keys.set(key, ())
  if self.inner_list.index_of_key(key) is Some(_) {
    ignore(self.inner_list.pin_key(key))
  }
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
  ignore(self.inner_list.unpin_key(key))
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
  if !self.is_live() {
    return
  }
  self.tree_pinned_keys.clear()
  self.inner_list.clear_pins()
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
/// Disposes this `VirtualTree`, its internal `RxList`, its underlying
/// `VirtualList`, and all mounted row scopes.
pub fn[T, K] VirtualTree::dispose(self : VirtualTree[T, K]) -> Unit {
  if self.disposed {
    return
  }
  self.disposed = true
  self.tree_scope.dispose()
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
  self.nodes.length()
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
  self.nodes.contains(key)
}

///|
pub fn[T, K : Hash + Eq] VirtualTree::is_expanded(
  self : VirtualTree[T, K],
  key : K,
) -> Bool? {
  match self.nodes.get(key) {
    Some(n) => Some(n.expanded)
    None => None
  }
}

///|
pub fn[T, K : Hash + Eq] VirtualTree::node_depth(
  self : VirtualTree[T, K],
  key : K,
) -> Int32? {
  match self.nodes.get(key) {
    Some(n) => Some(n.depth)
    None => None
  }
}

///|
pub fn[T, K : Hash + Eq] VirtualTree::has_children(
  self : VirtualTree[T, K],
  key : K,
) -> Bool? {
  match self.nodes.get(key) {
    Some(n) => Some(!n.children.is_empty())
    None => None
  }
}

///|
pub fn[T, K : Hash + Eq] VirtualTree::node_data(
  self : VirtualTree[T, K],
  key : K,
) -> T? {
  match self.nodes.get(key) {
    Some(n) => Some(n.data)
    None => None
  }
}

///|
pub fn[T, K : Hash + Eq] VirtualTree::child_keys(
  self : VirtualTree[T, K],
  key : K,
) -> Array[K]? {
  match self.nodes.get(key) {
    Some(n) => Some(n.children.copy())
    None => None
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
      match self.nodes.get(k) {
        Some(node) =>
          Some({
            key: k,
            data: node.data,
            visible_index,
            depth: node.depth,
            indent_px: node.depth.to_double() * self.indent_width_ref.val,
            expanded: node.expanded,
            has_children: !node.children.is_empty(),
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
      self.nodes.get(key),
    ) {
    (Some(base), Some(row), Some(node)) =>
      Some({
        scope_id: base.scope_id,
        row_layout: base.row_layout,
        row_scene: base.row_scene,
        content_layout: row.content_layout,
        content_scene: row.content_scene,
        visible_index: base.index,
        depth: node.depth,
        indent_px: node.depth.to_double() * self.indent_width_ref.val,
        expanded: node.expanded,
        has_children: !node.children.is_empty(),
        top: base.top,
        height: base.height,
      })
    _ => None
  }
}

///|
pub fn[T, K] VirtualTree::stats(self : VirtualTree[T, K]) -> VirtualTreeStats {
  let ls = self.inner_list.stats()
  {
    total_node_count: self.nodes.length(),
    visible_row_count: ls.item_count,
    mounted_count: ls.mounted_count,
    pinned_count: self.tree_pinned_keys.length(),
    total_mounts: ls.total_mounts,
    total_unmounts: ls.total_unmounts,
    expand_ops: self.expand_ops,
    collapse_ops: self.collapse_ops,
    rejected_ops: self.rejected_ops,
  }
}
