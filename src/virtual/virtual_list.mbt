///|
/// Structured error returned or recorded by `VirtualList` when initialization
/// fails or an incoming `ListPatch` violates uniqueness/bounds invariants.
#derive(Eq, Debug)
pub(all) enum VirtualListError[K] {
  ParentScopeDisposed
  DuplicateKey(K)
  InvalidPatch(String)
}

///|
/// Vertical scroll anchoring policy for `VirtualList`.
/// - `PreserveTop`: anchors the top visible row even when `scroll_y == 0.0`.
/// - `Top`: keeps `scroll_y == 0.0` at the top and anchors scrolled rows when `scroll_y > 0.0`.
/// - `StickToBottom(threshold_px~)`: initially sticks to `max_scroll_y()` and keeps
///   aligning to the latest `max_scroll_y()` across appends, viewport resizes, and
///   multi-pass measured-height convergence; detaches when the user scrolls up by
///   more than `threshold_px` from the bottom and re-attaches when scrolling back
///   within `threshold_px`.
#derive(Eq, Debug)
pub(all) enum VirtualAnchorPolicy {
  PreserveTop
  Top
  StickToBottom(threshold_px~ : Double)
}

///|
fn sanitize_anchor_policy(policy : VirtualAnchorPolicy) -> VirtualAnchorPolicy {
  match policy {
    PreserveTop => PreserveTop
    Top => Top
    StickToBottom(threshold_px~) =>
      StickToBottom(threshold_px=sanitize_non_negative(threshold_px))
  }
}

///|
/// Configuration for a `VirtualList`. All floating-point fields are sanitized
/// on construction so `VirtualListConfig` never stores `NaN` or negative sizes.
#derive(Eq, Debug)
pub struct VirtualListConfig {
  viewport_width : Double
  viewport_height : Double
  default_row_height : Double
  overscan : Int32
  content_width : Double?
  preserve_anchor_at_top : Bool
  anchor_policy : VirtualAnchorPolicy
  max_height_convergence_passes : Int32
}

///|
/// Constructs a sanitized `VirtualListConfig`.
pub fn VirtualListConfig::new(
  viewport_width~ : Double,
  viewport_height~ : Double,
  default_row_height~ : Double = 24.0,
  overscan~ : Int32 = 2,
  content_width~ : Double? = None,
  preserve_anchor_at_top~ : Bool = false,
  anchor_policy? : VirtualAnchorPolicy,
  max_height_convergence_passes~ : Int32 = 2,
) -> VirtualListConfig {
  let vw = sanitize_non_negative(viewport_width)
  let vh = sanitize_non_negative(viewport_height)
  let dh = sanitize_positive(default_row_height, 24.0)
  let ov = if overscan < 0 { 0 } else { overscan }
  let cw = match content_width {
    Some(w) => Some(sanitize_non_negative(w))
    None => None
  }
  let (resolved_policy, resolved_preserve_top) = match anchor_policy {
    Some(p) => {
      let clean_p = sanitize_anchor_policy(p)
      let p_top = match clean_p {
        PreserveTop => true
        Top => false
        StickToBottom(..) => false
      }
      (clean_p, p_top)
    }
    None =>
      if preserve_anchor_at_top {
        (VirtualAnchorPolicy::PreserveTop, true)
      } else {
        (VirtualAnchorPolicy::Top, false)
      }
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
    content_width: cw,
    preserve_anchor_at_top: resolved_preserve_top,
    anchor_policy: resolved_policy,
    max_height_convergence_passes: passes,
  }
}

///|
/// Run-Once context passed to `render_row` when a row mounts in its isolated
/// `@delta.OwnerScope`.
pub struct VirtualRowCtx[T, K] {
  key : K
  scope : @delta.OwnerScope
  item : @delta.Atom[T]
  index : @delta.Atom[Int32]
  row_layout : @layout.LayoutNodeId
  row_scene : @locus.SceneNodeId
  layout : @layout.LayoutEngine
  scene : @locus.SceneGraph
  runtime : @delta.Runtime
}

///|
/// Read-only inspection snapshot of a currently mounted row instance.
#derive(Eq, Debug)
pub(all) struct MountedRowInfo {
  scope_id : @delta.ScopeId
  row_layout : @layout.LayoutNodeId
  row_scene : @locus.SceneNodeId
  index : Int32
  top : Double
  height : Double
}

///|
/// Cumulative diagnostics and activity counters for `VirtualList`.
#derive(Eq, Debug)
pub(all) struct VirtualListStats {
  item_count : Int32
  mounted_count : Int32
  pinned_count : Int32
  total_mounts : Int32
  total_unmounts : Int32
  anchor_adjustments : Int32
  height_writebacks : Int32
  rejected_patches : Int32
}

///|
/// Per-call layout synchronization metrics returned by `VirtualList::sync_layout`.
#derive(Eq, Debug)
pub(all) struct VirtualSyncStats {
  passes : Int32
  applied_patches : Int32
  updated_row_heights : Int32
  visited_nodes : Int32
  layout_cache_hits : Int32
  text_measure_calls : Int32
}

///|
priv struct MountedRow[T] {
  scope : @delta.OwnerScope
  item_atom : @delta.Atom[T]
  index_atom : @delta.Atom[Int32]
  row_layout : @layout.LayoutNodeId
  row_scene : @locus.SceneNodeId
  mut current_index : Int32
  mut current_top : Double
  mut current_width : Double
}

///|
priv struct ScrollAnchor[K] {
  key : K
  old_offset : Double
}

///|
/// Applies `@layout.LayoutPatch` entries to `@locus.SceneGraph` using
/// `user_tag == SceneNodeId::to_u64()`.
///
/// Tolerates scene nodes that were already torn down by an `OwnerScope::dispose()`
/// before the next layout pass emitted `LayoutPatch::Remove`.
pub fn apply_layout_patches_to_scene(
  layout : @layout.LayoutEngine,
  scene : @locus.SceneGraph,
  patches : Array[@layout.LayoutPatch],
) -> Int32 {
  @seam.apply_layout_patches(layout, scene, patches)
}

///|
fn make_viewport_style(width : Double, height : Double) -> @layout.BoxStyle {
  @layout.flex_column()
  .with_size(@layout.px(width), @layout.px(height))
  .with_overflow_x(@layout.Overflow::Scroll)
  .with_overflow_y(@layout.Overflow::Scroll)
  .with_align_items(@layout.AlignItems::FlexStart)
  .with_flex_shrink(0.0)
}

///|
fn make_content_style(width : Double, height : Double) -> @layout.BoxStyle {
  @layout.flex_column()
  .with_size(@layout.px(width), @layout.px(height))
  .with_align_items(@layout.AlignItems::FlexStart)
  .with_flex_shrink(0.0)
}

///|
fn make_row_style(top : Double, width : Double) -> @layout.BoxStyle {
  @layout.block_style()
  .with_position(@layout.Position::Absolute)
  .with_inset(
    @layout.DimensionEdges::new(
      @layout.px(top),
      @layout.auto_dim(),
      @layout.auto_dim(),
      @layout.px(0.0),
    ),
  )
  .with_width(@layout.px(width))
  .with_flex_shrink(0.0)
}

///|
fn clamp_double(value : Double, lo : Double, hi : Double) -> Double {
  if value.is_nan() || value <= lo {
    lo
  } else if value >= hi {
    hi
  } else {
    value
  }
}

///|
fn abs_double(value : Double) -> Double {
  if value < 0.0 {
    -value
  } else {
    value
  }
}

///|
/// Windowed variable-height virtual list consuming all 5 `@delta.ListPatch`
/// variants (`Splice`, `SetAt`, `Reorder`, `ReplaceAll`, `Clear`) while
/// bounding live `OwnerScope`, `@layout`, `@locus`, and shaped-text resources
/// by `window + 2 * overscan + pinned`.
///
/// Row layout nodes always retain unscrolled content-local coordinates
/// (`inset.top = offset_of(index)`), while scroll translation is applied once
/// on `viewport_scene` via `SceneGraph::set_scroll_offset` (`W_children`).
pub struct VirtualList[T, K] {
  priv rt : @delta.Runtime
  priv layout : @layout.LayoutEngine
  priv scene : @locus.SceneGraph
  priv list_scope : @delta.OwnerScope
  priv viewport_layout : @layout.LayoutNodeId
  priv content_layout : @layout.LayoutNodeId
  priv viewport_scene : @locus.SceneNodeId
  priv content_scene : @locus.SceneNodeId
  priv mut key_of : ((T) -> K)?
  priv mut estimate_height : ((T) -> Double)?
  priv mut render_row : ((VirtualRowCtx[T, K]) -> Unit)?
  priv mut on_error : ((VirtualListError[K]) -> Unit)?
  priv default_row_height : Double
  priv overscan : Int32
  priv max_height_convergence_passes : Int32
  priv mut preserve_anchor_at_top : Bool
  priv mut anchor_policy : VirtualAnchorPolicy
  priv mut stuck_to_bottom : Bool
  priv mut viewport_width : Double
  priv mut viewport_height : Double
  priv mut custom_content_width : Double?
  priv mut last_content_width : Double
  priv mut last_content_height : Double
  priv mut scroll_x : Double
  priv mut scroll_y : Double
  priv mut keys : Array[K]
  priv mut items_mirror : Array[T]
  priv mut key_to_index : Map[K, Int32]
  priv heights : FenwickHeights
  priv mut mounted_rows : Map[K, MountedRow[T]]
  priv mut pinned_keys : Map[K, Unit]
  priv mut external_pinned_keys : Map[K, Unit]?
  priv mut pending_item_updates : Map[K, Unit]
  priv mut pending_replace_all_items : Bool
  priv mut subscription : @delta.PatchSubscription?
  priv mut viewport_size_effect : @delta.EffectHandle?
  priv mut pending_scroll_into_view_key : K?
  priv mut last_error : VirtualListError[K]?
  priv mut total_mounts : Int32
  priv mut total_unmounts : Int32
  priv mut anchor_adjustments : Int32
  priv mut height_writebacks : Int32
  priv mut rejected_patches : Int32
  priv wheel_hit_testable : Bool
  priv mut disposed : Bool
}

///|
fn make_virtual_viewport_visual(
  w : Double,
  h : Double,
  hit_testable : Bool,
) -> @locus.NodeVisual {
  let clip = @locus.ClipShape::rect(@locus.Rect::new(0.0, 0.0, w, h))
  if hit_testable {
    @locus.NodeVisual::from_box(
      @locus.BoxVisual::new(fill=@locus.Paint::none()),
      clip~,
    )
  } else {
    @locus.NodeVisual::container(clip~)
  }
}

///|
/// Creates and mounts a `VirtualList` attached to `owner`.
///
/// Rejects duplicate keys in the initial `items` snapshot or an already
/// disposed/disposing `owner` scope without allocating leaked scopes or nodes.
pub fn[T, K : Hash + Eq] VirtualList::try_new(
  rt : @delta.Runtime,
  layout : @layout.LayoutEngine,
  scene : @locus.SceneGraph,
  items : @delta.RxList[T],
  owner~ : @delta.OwnerScope,
  config~ : VirtualListConfig,
  key_of~ : (T) -> K,
  render_row~ : (VirtualRowCtx[T, K]) -> Unit,
  estimate_height~ : ((T) -> Double)? = None,
  parent_layout? : @layout.LayoutNodeId,
  parent_scene? : @locus.SceneNodeId,
  scheduler? : &@delta.Scheduler,
  router? : @locus.PointerRouter,
  on_error~ : ((VirtualListError[K]) -> Unit)? = None,
) -> Result[VirtualList[T, K], VirtualListError[K]] {
  // Step 1: Validate initial items uniqueness before allocating any scope/node.
  let snapshot = items.peek_array()
  let n = snapshot.length()
  let keys : Array[K] = Array(capacity=n)
  let items_mirror : Array[T] = Array(capacity=n)
  let key_to_index : Map[K, Int32] = Map([], capacity=n)
  let initial_heights : Array[Double] = Array(capacity=n)
  for i = 0; i < n; i = i + 1 {
    let item = snapshot[i]
    let k = key_of(item)
    if key_to_index.contains(k) {
      return Err(VirtualListError::DuplicateKey(k))
    }
    keys.push(k)
    items_mirror.push(item)
    key_to_index.set(k, i)
    let h = match estimate_height {
      Some(est) => sanitize_height(est(item))
      None => config.default_row_height
    }
    initial_heights.push(h)
  }

  // Step 2: Acquire isolated child scope under owner (rejects DISPOSING/disposed).
  let list_scope = match rt.try_create_child_scope(owner~) {
    Some(s) => s
    None => return Err(VirtualListError::ParentScopeDisposed)
  }

  let heights = FenwickHeights::from_heights(initial_heights)
  let total_h = heights.total_height()
  let effective_cw = match config.content_width {
    Some(w) => w
    None => config.viewport_width
  }
  let clean_policy = sanitize_anchor_policy(config.anchor_policy)
  let initial_stuck = match clean_policy {
    StickToBottom(..) => true
    _ => false
  }
  let initial_scroll_y = if initial_stuck {
    let diff = total_h - config.viewport_height
    if diff > 0.0 {
      diff
    } else {
      0.0
    }
  } else {
    0.0
  }

  // Step 3: Allocate two-layer viewport + content layout and scene nodes under list_scope.
  let wheel_hit_testable = router is Some(_)
  let (viewport_scene, content_scene, viewport_layout, content_layout) = list_scope.with_scope(() => {
      let vs = scene.create_node(
        visual=make_virtual_viewport_visual(
          config.viewport_width,
          config.viewport_height,
          wheel_hit_testable,
        ),
        rect=@locus.Rect::new(
          0.0,
          0.0,
          config.viewport_width,
          config.viewport_height,
        ),
        scroll_offset=@locus.Vec2::new(0.0, initial_scroll_y),
        scope=list_scope,
      )
      let cs = scene.create_node(
        visual=@locus.NodeVisual::container(),
        rect=@locus.Rect::new(0.0, 0.0, effective_cw, total_h),
        scope=list_scope,
      )
      let vl = layout.create_node(
        style=make_viewport_style(config.viewport_width, config.viewport_height),
        user_tag=vs.to_u64(),
        owner=list_scope,
      )
      let cl = layout.create_node(
        style=make_content_style(effective_cw, total_h),
        user_tag=cs.to_u64(),
        owner=list_scope,
      )
      (vs, cs, vl, cl)
    },
  )

  if !viewport_scene.is_valid() ||
    !content_scene.is_valid() ||
    !viewport_layout.is_valid() ||
    !content_layout.is_valid() {
    list_scope.dispose()
    return Err(VirtualListError::ParentScopeDisposed)
  }

  let target_parent_scene = match parent_scene {
    Some(ps) => ps
    None => scene.root()
  }
  ignore(scene.append_child(target_parent_scene, viewport_scene))
  ignore(scene.append_child(viewport_scene, content_scene))
  match parent_layout {
    Some(pl) => ignore(layout.append_child(pl, viewport_layout))
    None => ()
  }
  ignore(layout.append_child(viewport_layout, content_layout))

  let list : VirtualList[T, K] = {
    rt,
    layout,
    scene,
    list_scope,
    viewport_layout,
    content_layout,
    viewport_scene,
    content_scene,
    key_of: Some(key_of),
    estimate_height,
    render_row: Some(render_row),
    on_error,
    default_row_height: config.default_row_height,
    overscan: config.overscan,
    max_height_convergence_passes: config.max_height_convergence_passes,
    preserve_anchor_at_top: config.preserve_anchor_at_top,
    anchor_policy: clean_policy,
    stuck_to_bottom: initial_stuck,
    viewport_width: config.viewport_width,
    viewport_height: config.viewport_height,
    custom_content_width: config.content_width,
    last_content_width: effective_cw,
    last_content_height: total_h,
    scroll_x: 0.0,
    scroll_y: initial_scroll_y,
    keys,
    items_mirror,
    key_to_index,
    heights,
    mounted_rows: Map([]),
    pinned_keys: Map([]),
    external_pinned_keys: None,
    pending_item_updates: Map([]),
    pending_replace_all_items: false,
    subscription: None,
    viewport_size_effect: None,
    pending_scroll_into_view_key: None,
    last_error: None,
    total_mounts: 0,
    total_unmounts: 0,
    anchor_adjustments: 0,
    height_writebacks: 0,
    rejected_patches: 0,
    wheel_hit_testable,
    disposed: false,
  }

  // Step 4: Subscribe to all 5 ListPatch variants inside list_scope and wire cleanup.
  let sub = list_scope.with_scope(() => {
    items.on_change(scheduler?, patches => list.handle_incoming_patches(patches))
  })
  list.subscription = Some(sub)

  list_scope.on_cleanup(() => {
    list.disposed = true
    match list.subscription {
      Some(s) => {
        s.dispose()
        list.subscription = None
      }
      None => ()
    }
    match list.viewport_size_effect {
      Some(eff) => {
        eff.dispose()
        list.viewport_size_effect = None
      }
      None => ()
    }
    list.pending_scroll_into_view_key = None
    list.key_of = None
    list.estimate_height = None
    list.render_row = None
    list.on_error = None
    list.mounted_rows.clear()
    list.mounted_rows = Map([])
    list.pinned_keys.clear()
    list.pinned_keys = Map([])
    list.external_pinned_keys = None
    list.pending_item_updates.clear()
    list.pending_item_updates = Map([])
    list.pending_replace_all_items = false
    list.key_to_index.clear()
    list.key_to_index = Map([])
    list.keys = []
    list.items_mirror = []
    list.heights.clear()
  })

  match router {
    Some(r) =>
      ignore(
        r.on(
          viewport_scene,
          @locus.PointerEventKind::Wheel,
          ctx => {
            if !list.is_live() {
              return
            }
            let ev = ctx.event()
            let raw_dx = ev.delta_x()
            let raw_dy = ev.delta_y()
            let dx = if raw_dx.is_nan() || raw_dx.is_inf() {
              0.0
            } else {
              raw_dx
            }
            let dy = if raw_dy.is_nan() || raw_dy.is_inf() {
              0.0
            } else {
              raw_dy
            }
            if dx == 0.0 && dy == 0.0 {
              return
            }
            let prev_x = list.scroll_x
            let prev_y = list.scroll_y
            let (next_x, next_y) = list.set_scroll_offset(
              prev_x + dx,
              prev_y + dy,
            )
            if abs_double(next_x - prev_x) > 1.0e-6 ||
              abs_double(next_y - prev_y) > 1.0e-6 {
              ctx.stop_propagation()
            }
          },
          scope=list_scope,
        ),
      )
    None => ()
  }

  // Step 5: Perform initial window materialization.
  list.reconcile()
  Ok(list)
}

///|
fn[T, K] VirtualList::is_live(self : VirtualList[T, K]) -> Bool {
  !self.disposed && self.rt.is_scope_alive(self.list_scope.id())
}

///|
fn[T, K] VirtualList::estimate_for(
  self : VirtualList[T, K],
  item : T,
) -> Double {
  match self.estimate_height {
    Some(est) => sanitize_height(est(item))
    None => self.default_row_height
  }
}

///|
fn[T, K] VirtualList::record_error(
  self : VirtualList[T, K],
  err : VirtualListError[K],
) -> Unit {
  self.last_error = Some(err)
  self.rejected_patches += 1
  match self.on_error {
    Some(cb) => cb(err)
    None => ()
  }
}

///|
fn[T, K] VirtualList::capture_anchor(
  self : VirtualList[T, K],
) -> ScrollAnchor[K]? {
  if self.keys.is_empty() {
    return None
  }
  if self.scroll_y <= 0.0 && !self.preserve_anchor_at_top {
    return None
  }
  let idx = self.heights.find_index_at_offset(self.scroll_y)
  if idx < 0 || idx >= self.keys.length() {
    return None
  }
  let top = self.heights.offset_of(idx)
  Some({ key: self.keys[idx], old_offset: top, })
}

///|
fn[T, K] VirtualList::update_stick_to_bottom_after_user_scroll(
  self : VirtualList[T, K],
) -> Unit {
  match self.anchor_policy {
    StickToBottom(threshold_px~) => {
      let dist = self.max_scroll_y() - self.scroll_y
      self.stuck_to_bottom = dist <= threshold_px + 1.0e-6
    }
    _ => self.stuck_to_bottom = false
  }
}

///|
fn[T, K : Hash + Eq] VirtualList::apply_anchor(
  self : VirtualList[T, K],
  anchor : ScrollAnchor[K]?,
) -> Unit {
  let max_y = self.max_scroll_y()
  if self.is_stuck_to_bottom() {
    if self.scroll_y != max_y {
      self.scroll_y = max_y
      self.anchor_adjustments += 1
    }
    return
  }
  match anchor {
    Some(a) =>
      match self.key_to_index.get(a.key) {
        Some(new_idx) => {
          let new_top = self.heights.offset_of(new_idx)
          let target = @headless.compute_anchor_scroll_adjustment(
            current_scroll_offset=self.scroll_y,
            anchor_old_offset=a.old_offset,
            anchor_new_offset=new_top,
            max_scroll=max_y,
            preserve_at_top=self.preserve_anchor_at_top,
          )
          if target != self.scroll_y {
            self.scroll_y = target
            self.anchor_adjustments += 1
          }
        }
        None => self.scroll_y = clamp_double(self.scroll_y, 0.0, max_y)
      }
    None => self.scroll_y = clamp_double(self.scroll_y, 0.0, max_y)
  }
}

///|
fn[T, K : Hash + Eq] VirtualList::handle_incoming_patches(
  self : VirtualList[T, K],
  patches : Array[@delta.ListPatch[T]],
) -> Unit {
  if !self.is_live() {
    return
  }
  let mut any_applied = false
  for patch in patches {
    match self.apply_patch_inner(patch) {
      Ok(_) => any_applied = true
      Err(_) => break
    }
  }
  if any_applied {
    self.reconcile()
  }
}

///|
/// Validates and applies a single `@delta.ListPatch[T]` atomically.
/// On duplicate key or out-of-bounds patch metadata, returns `Err(...)`,
/// records `last_error`, and leaves internal state untouched.
pub fn[T, K : Hash + Eq] VirtualList::apply_patch(
  self : VirtualList[T, K],
  patch : @delta.ListPatch[T],
) -> Result[Unit, VirtualListError[K]] {
  if !self.is_live() {
    return Err(VirtualListError::ParentScopeDisposed)
  }
  match self.apply_patch_inner(patch) {
    Ok(_) => {
      self.reconcile()
      Ok(())
    }
    Err(err) => Err(err)
  }
}

///|
fn[T, K : Hash + Eq] VirtualList::apply_patch_inner(
  self : VirtualList[T, K],
  patch : @delta.ListPatch[T],
) -> Result[Unit, VirtualListError[K]] {
  match patch {
    Splice(start~, delete_count~, deleted~, inserted~) => {
      ignore(deleted)
      self.apply_splice(start, delete_count, inserted)
    }
    SetAt(index~, old_value~, new_value~) => {
      ignore(old_value)
      self.apply_set_at(index, new_value)
    }
    Reorder(info) => self.apply_reorder(info)
    ReplaceAll(old_items~, new_items~) => {
      ignore(old_items)
      self.apply_replace_all(new_items)
    }
    Clear(deleted~) => {
      ignore(deleted)
      self.apply_clear()
      Ok(())
    }
  }
}

///|
fn[T, K : Hash + Eq] VirtualList::apply_splice(
  self : VirtualList[T, K],
  start : Int32,
  delete_count : Int32,
  inserted : Array[T],
) -> Result[Unit, VirtualListError[K]] {
  let n = self.keys.length()
  if start < 0 || delete_count < 0 || start > n || delete_count > n - start {
    let err = VirtualListError::InvalidPatch("splice range out of bounds")
    self.record_error(err)
    return Err(err)
  }
  let ins_len = inserted.length()
  if delete_count == 0 && ins_len == 0 {
    return Ok(())
  }

  // Atomic uniqueness check BEFORE mutating any state.
  let del_end = start + delete_count
  let ins_keys : Array[K] = Array(capacity=ins_len)
  let ins_seen : Map[K, Unit] = Map([], capacity=ins_len)
  let key_of = match self.key_of {
    Some(f) => f
    None => return Err(VirtualListError::ParentScopeDisposed)
  }
  for i = 0; i < ins_len; i = i + 1 {
    let k = key_of(inserted[i])
    if ins_seen.contains(k) {
      let err = VirtualListError::DuplicateKey(k)
      self.record_error(err)
      return Err(err)
    }
    match self.key_to_index.get(k) {
      Some(existing_idx) =>
        if existing_idx < start || existing_idx >= del_end {
          let err = VirtualListError::DuplicateKey(k)
          self.record_error(err)
          return Err(err)
        }
      None => ()
    }
    ins_seen.set(k, ())
    ins_keys.push(k)
  }

  let anchor = self.capture_anchor()

  // Compute heights for inserted items, preserving existing height if a key
  // deleted in this splice is simultaneously reinserted and no estimator is given.
  let ins_heights : Array[Double] = Array(capacity=ins_len)
  for i = 0; i < ins_len; i = i + 1 {
    let k = ins_keys[i]
    let h = match self.estimate_height {
      Some(est) => sanitize_height(est(inserted[i]))
      None =>
        match self.key_to_index.get(k) {
          Some(old_idx) =>
            self.heights.height_at(old_idx).unwrap_or(self.default_row_height)
          None => self.default_row_height
        }
    }
    ins_heights.push(h)
  }

  // Remove deleted keys from key_to_index and prune dead pinned_keys not reinserted.
  for i = start; i < del_end; i = i + 1 {
    let old_k = self.keys[i]
    self.key_to_index.remove(old_k)
    if !ins_seen.contains(old_k) {
      self.pinned_keys.remove(old_k)
    }
  }

  // Build updated keys and items_mirror in O(N).
  let new_len = n - delete_count + ins_len
  let next_keys : Array[K] = Array(capacity=new_len)
  let next_items : Array[T] = Array(capacity=new_len)
  for i = 0; i < start; i = i + 1 {
    next_keys.push(self.keys[i])
    next_items.push(self.items_mirror[i])
  }
  for i = 0; i < ins_len; i = i + 1 {
    let k = ins_keys[i]
    let item = inserted[i]
    let new_idx = start + i
    next_keys.push(k)
    next_items.push(item)
    self.key_to_index.set(k, new_idx)
    if self.mounted_rows.contains(k) {
      self.pending_item_updates.set(k, ())
    }
  }
  for i = del_end; i < n; i = i + 1 {
    let k = self.keys[i]
    let new_idx = i - delete_count + ins_len
    next_keys.push(k)
    next_items.push(self.items_mirror[i])
    if ins_len != delete_count {
      self.key_to_index.set(k, new_idx)
    }
  }

  self.keys = next_keys
  self.items_mirror = next_items
  ignore(self.heights.splice(start, delete_count, ins_heights))
  self.apply_anchor(anchor)
  Ok(())
}

///|
fn[T, K : Hash + Eq] VirtualList::apply_set_at(
  self : VirtualList[T, K],
  index : Int32,
  new_value : T,
) -> Result[Unit, VirtualListError[K]] {
  let n = self.keys.length()
  if index < 0 || index >= n {
    let err = VirtualListError::InvalidPatch("set_at index out of bounds")
    self.record_error(err)
    return Err(err)
  }
  let key_of = match self.key_of {
    Some(f) => f
    None => return Err(VirtualListError::ParentScopeDisposed)
  }
  let old_key = self.keys[index]
  let new_key = key_of(new_value)
  if new_key != old_key && self.key_to_index.contains(new_key) {
    let err = VirtualListError::DuplicateKey(new_key)
    self.record_error(err)
    return Err(err)
  }

  let anchor = self.capture_anchor()
  if new_key != old_key {
    self.key_to_index.remove(old_key)
    self.pinned_keys.remove(old_key)
    self.keys[index] = new_key
    self.key_to_index.set(new_key, index)
    self.items_mirror[index] = new_value
    let h = self.estimate_for(new_value)
    ignore(self.heights.update(index, h))
  } else {
    self.items_mirror[index] = new_value
    match self.estimate_height {
      Some(est) =>
        ignore(self.heights.update(index, sanitize_height(est(new_value))))
      None => ()
    }
  }
  if self.mounted_rows.contains(new_key) {
    self.pending_item_updates.set(new_key, ())
  }
  self.apply_anchor(anchor)
  Ok(())
}

///|
fn[T, K : Hash + Eq] VirtualList::apply_reorder(
  self : VirtualList[T, K],
  info : @delta.ReorderInfo,
) -> Result[Unit, VirtualListError[K]] {
  let n = self.keys.length()
  match validate_reorder_info(info, n) {
    Err(msg) => {
      let err = VirtualListError::InvalidPatch(msg)
      self.record_error(err)
      return Err(err)
    }
    Ok(_) => ()
  }
  if info.moved_count == 0 {
    return Ok(())
  }
  info.apply_to_array(self.keys)
  info.apply_to_array(self.items_mirror)
  ignore(self.heights.apply_reorder(info))

  // Incrementally update key_to_index for affected indices only.
  if info.is_canonical_swap() {
    match (info.start, info.new_start, info.limit) {
      (Some(s), Some(ns), Some(lim)) =>
        for i = 0; i < lim; i = i + 1 {
          let a = s + i
          let b = ns + i
          self.key_to_index.set(self.keys[a], a)
          self.key_to_index.set(self.keys[b], b)
        }
      _ => ()
    }
  } else {
    match info.affected_range {
      Some((lo, hi)) =>
        for i = lo; i <= hi; i = i + 1 {
          self.key_to_index.set(self.keys[i], i)
        }
      None =>
        for i = 0; i < n; i = i + 1 {
          self.key_to_index.set(self.keys[i], i)
        }
    }
  }
  if self.is_stuck_to_bottom() {
    let max_y = self.max_scroll_y()
    if self.scroll_y != max_y {
      self.scroll_y = max_y
      self.anchor_adjustments += 1
    }
  } else {
    self.scroll_y = clamp_double(self.scroll_y, 0.0, self.max_scroll_y())
  }
  Ok(())
}

///|
fn[T, K : Hash + Eq] VirtualList::apply_replace_all(
  self : VirtualList[T, K],
  new_items : Array[T],
) -> Result[Unit, VirtualListError[K]] {
  let n = new_items.length()
  let next_keys : Array[K] = Array(capacity=n)
  let next_items : Array[T] = Array(capacity=n)
  let next_map : Map[K, Int32] = Map([], capacity=n)
  let next_heights : Array[Double] = Array(capacity=n)

  let key_of = match self.key_of {
    Some(f) => f
    None => return Err(VirtualListError::ParentScopeDisposed)
  }
  for i = 0; i < n; i = i + 1 {
    let item = new_items[i]
    let k = key_of(item)
    if next_map.contains(k) {
      let err = VirtualListError::DuplicateKey(k)
      self.record_error(err)
      return Err(err)
    }
    next_keys.push(k)
    next_items.push(item)
    next_map.set(k, i)
    let h = match self.estimate_height {
      Some(est) => sanitize_height(est(item))
      None =>
        match self.key_to_index.get(k) {
          Some(old_idx) =>
            self.heights.height_at(old_idx).unwrap_or(self.default_row_height)
          None => self.default_row_height
        }
    }
    next_heights.push(h)
  }

  let anchor = self.capture_anchor()
  self.keys = next_keys
  self.items_mirror = next_items
  self.key_to_index = next_map
  if !self.pinned_keys.is_empty() {
    let stale_pins : Array[K] = []
    for pk, _ in self.pinned_keys {
      if !next_map.contains(pk) {
        stale_pins.push(pk)
      }
    }
    for pk in stale_pins {
      self.pinned_keys.remove(pk)
    }
  }
  self.heights.replace_all(next_heights)
  self.pending_replace_all_items = true
  self.pending_scroll_into_view_key = None

  self.apply_anchor(anchor)
  Ok(())
}

///|
fn[T, K : Hash + Eq] VirtualList::apply_clear(self : VirtualList[T, K]) -> Unit {
  self.keys = []
  self.items_mirror = []
  self.key_to_index = Map([])
  self.pinned_keys.clear()
  self.heights.clear()
  self.scroll_y = 0.0
  self.pending_scroll_into_view_key = None
}

///|
/// Reconciles mounted row instances against the current visible window,
/// overscan margin, and pinned keys, updating `content_layout` dimensions,
/// `viewport_scene` scroll offset, and unscrolled row `inset.top` positions.
pub fn[T, K : Hash + Eq] VirtualList::reconcile(
  self : VirtualList[T, K],
) -> Unit {
  if !self.is_live() {
    return
  }

  // Step 1: Clamp scroll offset and push once onto viewport_scene (W_children).
  let max_x = self.max_scroll_x()
  let max_y = self.max_scroll_y()
  let clamped_x = clamp_double(self.scroll_x, 0.0, max_x)
  let clamped_y = clamp_double(self.scroll_y, 0.0, max_y)
  self.scroll_x = clamped_x
  self.scroll_y = clamped_y
  if self.scene.contains(self.viewport_scene) {
    let desired_offset = @locus.Vec2::new(self.scroll_x, self.scroll_y)
    match self.scene.scroll_offset(self.viewport_scene) {
      Some(cur) =>
        if cur != desired_offset {
          ignore(
            self.scene.set_scroll_offset(self.viewport_scene, desired_offset),
          )
        }
      None =>
        ignore(
          self.scene.set_scroll_offset(self.viewport_scene, desired_offset),
        )
    }
  }

  // Step 2: Sync content_layout total dimensions when changed.
  let cw = self.content_width()
  let total_h = self.heights.total_height()
  if (cw != self.last_content_width || total_h != self.last_content_height) &&
    self.layout.is_alive(self.content_layout) {
    self.last_content_width = cw
    self.last_content_height = total_h
    ignore(
      self.layout.set_style(
        self.content_layout,
        make_content_style(cw, total_h),
      ),
    )
  }

  // Step 3: Compute desired key set = [vis_start - overscan, vis_end + overscan) ∪ (pinned ∩ live).
  let (range_start, range_end) = self.heights.visible_range(
    self.scroll_y,
    self.viewport_height,
    overscan=self.overscan,
  )
  let ext_pinned_len = match self.external_pinned_keys {
    Some(ext) => ext.length()
    None => 0
  }
  let desired_capacity = range_end -
    range_start +
    self.pinned_keys.length() +
    ext_pinned_len
  let desired : Map[K, Int32] = Map([], capacity=desired_capacity)
  let desired_order : Array[(K, Int32)] = Array(capacity=desired_capacity)
  for i = range_start; i < range_end; i = i + 1 {
    let k = self.keys[i]
    if !desired.contains(k) {
      desired.set(k, i)
      desired_order.push((k, i))
    }
  }
  for pk, _ in self.pinned_keys {
    match self.key_to_index.get(pk) {
      Some(idx) =>
        if !desired.contains(pk) {
          desired.set(pk, idx)
          desired_order.push((pk, idx))
        }
      None => ()
    }
  }
  match self.external_pinned_keys {
    Some(ext) =>
      for pk, _ in ext {
        match self.key_to_index.get(pk) {
          Some(idx) =>
            if !desired.contains(pk) {
              desired.set(pk, idx)
              desired_order.push((pk, idx))
            }
          None => ()
        }
      }
    None => ()
  }

  // Step 4: Unmount rows no longer in desired set.
  let to_unmount : Array[K] = []
  for k, _ in self.mounted_rows {
    if !desired.contains(k) {
      to_unmount.push(k)
    }
  }
  for k in to_unmount {
    match self.mounted_rows.get(k) {
      Some(row) => {
        self.mounted_rows.remove(k)
        row.scope.dispose()
        self.total_unmounts += 1
      }
      None => ()
    }
  }

  // Snapshot and clear pending item propagation markers before mounting/notifying
  // so re-entrant updates see a clean queue.
  let pending_replace_all = self.pending_replace_all_items
  let mut pending_items : Map[K, Unit]? = None
  if !pending_replace_all && !self.pending_item_updates.is_empty() {
    let taken : Map[K, Unit] = Map(
      [],
      capacity=self.pending_item_updates.length(),
    )
    for pk, _ in self.pending_item_updates {
      taken.set(pk, ())
    }
    pending_items = Some(taken)
  }
  self.pending_item_updates.clear()
  self.pending_replace_all_items = false

  // Step 5a: Commit surviving rows' metadata and layout geometry first, collecting
  // post-commit reactive notifications for the single authoritative dispatch step.
  let pending_notifications : Array[(MountedRow[T], Bool, T, Int32)] = []
  let to_mount : Array[(K, Int32, Double)] = []
  for entry in desired_order {
    let (k, idx) = entry
    let row_top = self.heights.offset_of(idx)
    match self.mounted_rows.get(k) {
      Some(row) => {
        let needs_item = pending_replace_all ||
          (match pending_items {
            Some(m) => m.contains(k)
            None => false
          })
        let needs_index = row.current_index != idx
        row.current_index = idx
        if row.current_top != row_top || row.current_width != cw {
          row.current_top = row_top
          row.current_width = cw
          if self.layout.is_alive(row.row_layout) {
            ignore(
              self.layout.set_style(row.row_layout, make_row_style(row_top, cw)),
            )
          }
        }
        if needs_item || needs_index {
          pending_notifications.push(
            (row, needs_item, self.items_mirror[idx], idx),
          )
        }
      }
      None => to_mount.push((k, idx, row_top))
    }
  }

  // Step 5b: Mount newly entering rows with committed item/index values.
  for entry in to_mount {
    let (k, idx, row_top) = entry
    // Strictly guard row allocation against parent/list DISPOSING state.
    let row_scope = match
      self.rt.try_create_child_scope(owner=self.list_scope) {
      Some(s) => s
      None => break
    }
    let item_val = self.items_mirror[idx]
    let (item_atom, index_atom, row_scene, row_layout) = row_scope.with_scope(() => {
      let ia = @delta.atom_with_eq(self.rt, item_val, (_, _) => false)
      let idxa = @delta.atom(self.rt, idx)
      let rs = self.scene.create_node(
        visual=@locus.NodeVisual::container(),
        scope=row_scope,
      )
      let rl = self.layout.create_node(
        style=make_row_style(row_top, cw),
        user_tag=rs.to_u64(),
        owner=row_scope,
      )
      (ia, idxa, rs, rl)
    })
    if !row_scene.is_valid() || !row_layout.is_valid() {
      row_scope.dispose()
      break
    }
    ignore(self.scene.append_child(self.content_scene, row_scene))
    ignore(self.layout.append_child(self.content_layout, row_layout))
    let ctx : VirtualRowCtx[T, K] = {
      key: k,
      scope: row_scope,
      item: item_atom,
      index: index_atom,
      row_layout,
      row_scene,
      layout: self.layout,
      scene: self.scene,
      runtime: self.rt,
    }
    match self.render_row {
      Some(render) => row_scope.with_scope(() => render(ctx))
      None => ()
    }
    self.mounted_rows.set(k, {
      scope: row_scope,
      item_atom,
      index_atom,
      row_layout,
      row_scene,
      current_index: idx,
      current_top: row_top,
      current_width: cw,
    })
    self.total_mounts += 1
  }

  // Step 6: Single authoritative post-commit reactive propagation for surviving rows.
  if !pending_notifications.is_empty() {
    self.rt.batch(() => {
      for entry in pending_notifications {
        let (row, needs_item, item_val, idx) = entry
        if !self.is_live() {
          break
        }
        if !self.rt.is_scope_alive(row.scope.id()) {
          continue
        }
        if needs_item {
          row.item_atom.set(item_val)
        }
        row.index_atom.set(idx)
      }
    })
  }
}

///|
/// Reads committed layout heights of currently mounted rows back into
/// `FenwickHeights`, preserves visual scroll anchor when rows above the
/// viewport change height, and reconciles positions/membership.
///
/// Returns the number of rows whose recorded height changed.
pub fn[T, K : Hash + Eq] VirtualList::sync_measured_heights(
  self : VirtualList[T, K],
) -> Int32 {
  if !self.is_live() {
    return 0
  }
  let updates : Array[(Int32, Double)] = []
  for _, row in self.mounted_rows {
    match self.layout.committed_frame(row.row_layout) {
      Some(frame) => {
        let measured_h = sanitize_height(frame.rect().height())
        let known_h = self.heights
          .height_at(row.current_index)
          .unwrap_or(self.default_row_height)
        if abs_double(measured_h - known_h) > 1.0e-6 {
          updates.push((row.current_index, measured_h))
        }
      }
      None => ()
    }
  }
  if updates.is_empty() {
    self.pending_scroll_into_view_key = None
    return 0
  }
  let anchor = self.capture_anchor()
  let mut changed : Int32 = 0
  for pair in updates {
    let (idx, h) = pair
    if self.heights.update(idx, h) {
      changed += 1
    }
  }
  if changed > 0 {
    self.height_writebacks += changed
    let mut applied_target = false
    match self.pending_scroll_into_view_key {
      Some(target_key) =>
        match self.index_of_key(target_key) {
          Some(target_idx) => {
            let vh = self.viewport_height
            if vh > 0.0 {
              let h = self.heights
                .height_at(target_idx)
                .unwrap_or(self.default_row_height)
              let top = self.heights.offset_of(target_idx)
              let cur = self.scroll_y
              let desired = if top < cur || h > vh {
                top
              } else if top + h > cur + vh {
                top + h - vh
              } else {
                cur
              }
              let next_y = clamp_double(desired, 0.0, self.max_scroll_y())
              if next_y != self.scroll_y {
                self.scroll_y = next_y
                self.anchor_adjustments += 1
              }
              applied_target = true
            }
          }
          None => self.pending_scroll_into_view_key = None
        }
      None => ()
    }
    if !applied_target {
      self.apply_anchor(anchor)
    }
    self.reconcile()
  } else {
    self.pending_scroll_into_view_key = None
  }
  changed
}

///|
/// Runs bounded incremental layout convergence from `layout_root`, applies
/// emitted `LayoutPatch` updates to `SceneGraph`, and writes measured row
/// heights back into `FenwickHeights` with automatic anchor preservation.
pub fn[T, K : Hash + Eq] VirtualList::sync_layout_from_root(
  self : VirtualList[T, K],
  layout_root : @layout.LayoutNodeId,
  root_width : Double,
  root_height : Double,
  measurer : &@layout.TextMeasurer,
  scale_factor~ : Double = 1.0,
) -> VirtualSyncStats {
  if !self.is_live() || !self.layout.is_alive(layout_root) {
    return {
      passes: 0,
      applied_patches: 0,
      updated_row_heights: 0,
      visited_nodes: 0,
      layout_cache_hits: 0,
      text_measure_calls: 0,
    }
  }
  let space_w = @layout.AvailableSpace::definite(
    sanitize_non_negative(root_width),
  )
  let space_h = @layout.AvailableSpace::definite(
    sanitize_non_negative(root_height),
  )
  let total_budget = self.max_height_convergence_passes + 1
  let mut passes : Int32 = 0
  let mut applied_patches : Int32 = 0
  let mut updated_row_heights : Int32 = 0
  let mut visited_nodes : Int32 = 0
  let mut layout_cache_hits : Int32 = 0
  let mut text_measure_calls : Int32 = 0

  for pass = 0; pass < total_budget; pass = pass + 1 {
    let result = self.layout.compute_incremental(
      layout_root,
      space_w,
      space_h,
      measurer,
      scale_factor~,
    )
    passes += 1
    visited_nodes += result.stats.visited_nodes
    layout_cache_hits += result.stats.layout_cache_hits
    text_measure_calls += result.stats.text_measure_calls
    applied_patches += apply_layout_patches_to_scene(
      self.layout,
      self.scene,
      result.patches,
    )
    if pass + 1 >= total_budget {
      break
    }
    let changed = self.sync_measured_heights()
    if changed == 0 {
      break
    }
    updated_row_heights += changed
  }

  self.pending_scroll_into_view_key = None

  {
    passes,
    applied_patches,
    updated_row_heights,
    visited_nodes,
    layout_cache_hits,
    text_measure_calls,
  }
}

///|
/// Runs bounded incremental layout convergence using `self.viewport_layout()`
/// as the layout root.
pub fn[T, K : Hash + Eq] VirtualList::sync_layout(
  self : VirtualList[T, K],
  measurer : &@layout.TextMeasurer,
  scale_factor~ : Double = 1.0,
) -> VirtualSyncStats {
  self.sync_layout_from_root(
    self.viewport_layout,
    self.viewport_width,
    self.viewport_height,
    measurer,
    scale_factor~,
  )
}

///|
/// Explicitly updates the recorded height of row `index` in `O(log N)` time,
/// applying visual anchor preservation and reconciling the mounted window.
pub fn[T, K : Hash + Eq] VirtualList::update_row_height(
  self : VirtualList[T, K],
  index : Int32,
  new_height : Double,
) -> Bool {
  if !self.is_live() || index < 0 || index >= self.keys.length() {
    return false
  }
  let anchor = self.capture_anchor()
  if !self.heights.update(index, new_height) {
    return false
  }
  self.height_writebacks += 1
  self.apply_anchor(anchor)
  self.reconcile()
  true
}

///|
/// Explicitly updates the recorded height of the row identified by `key`.
pub fn[T, K : Hash + Eq] VirtualList::update_key_height(
  self : VirtualList[T, K],
  key : K,
  new_height : Double,
) -> Bool {
  match self.key_to_index.get(key) {
    Some(idx) => self.update_row_height(idx, new_height)
    None => false
  }
}

///|
fn[T, K] VirtualList::set_external_pinned_keys(
  self : VirtualList[T, K],
  ext : Map[K, Unit]?,
) -> Unit {
  self.external_pinned_keys = ext
}

///|
/// Pins `key` so its mounted row scope, layout node, and scene node remain
/// alive even when scrolled outside the viewport and overscan band.
pub fn[T, K : Hash + Eq] VirtualList::pin_key(
  self : VirtualList[T, K],
  key : K,
) -> Bool {
  if !self.is_live() {
    return false
  }
  if self.pinned_keys.contains(key) {
    return false
  }
  self.pinned_keys.set(key, ())
  self.reconcile()
  true
}

///|
/// Removes a pin declaration for `key`, unmounting its row immediately if it
/// is outside the current visible + overscan range.
pub fn[T, K : Hash + Eq] VirtualList::unpin_key(
  self : VirtualList[T, K],
  key : K,
) -> Bool {
  if !self.is_live() || !self.pinned_keys.contains(key) {
    return false
  }
  self.pinned_keys.remove(key)
  self.reconcile()
  true
}

///|
/// Returns `true` iff `key` is currently pinned.
pub fn[T, K : Hash + Eq] VirtualList::is_pinned(
  self : VirtualList[T, K],
  key : K,
) -> Bool {
  self.pinned_keys.contains(key)
}

///|
/// Returns the number of declared pinned keys.
pub fn[T, K] VirtualList::pinned_count(self : VirtualList[T, K]) -> Int32 {
  self.pinned_keys.length()
}

///|
/// Clears all pinned keys and reconciles the mounted set.
pub fn[T, K : Hash + Eq] VirtualList::clear_pins(
  self : VirtualList[T, K],
) -> Unit {
  if !self.is_live() || self.pinned_keys.is_empty() {
    return
  }
  self.pinned_keys.clear()
  self.reconcile()
}

///|
/// Sets vertical scroll offset (clamped to `[0.0, max_scroll_y()]`), updates
/// `viewport_scene`'s `W_children` scroll offset, and reconciles mounted rows.
pub fn[T, K : Hash + Eq] VirtualList::set_scroll_y(
  self : VirtualList[T, K],
  y : Double,
) -> Double {
  if !self.is_live() {
    return self.scroll_y
  }
  self.pending_scroll_into_view_key = None
  let target = clamp_double(y, 0.0, self.max_scroll_y())
  self.scroll_y = target
  self.update_stick_to_bottom_after_user_scroll()
  self.reconcile()
  self.scroll_y
}

///|
/// Sets horizontal scroll offset (clamped to `[0.0, max_scroll_x()]`) and
/// updates `viewport_scene`'s `W_children` scroll offset.
pub fn[T, K : Hash + Eq] VirtualList::set_scroll_x(
  self : VirtualList[T, K],
  x : Double,
) -> Double {
  if !self.is_live() {
    return self.scroll_x
  }
  let target = clamp_double(x, 0.0, self.max_scroll_x())
  self.scroll_x = target
  self.reconcile()
  self.scroll_x
}

///|
/// Sets both horizontal and vertical scroll offsets atomically.
pub fn[T, K : Hash + Eq] VirtualList::set_scroll_offset(
  self : VirtualList[T, K],
  x : Double,
  y : Double,
) -> (Double, Double) {
  if !self.is_live() {
    return (self.scroll_x, self.scroll_y)
  }
  self.pending_scroll_into_view_key = None
  self.scroll_x = clamp_double(x, 0.0, self.max_scroll_x())
  self.scroll_y = clamp_double(y, 0.0, self.max_scroll_y())
  self.update_stick_to_bottom_after_user_scroll()
  self.reconcile()
  (self.scroll_x, self.scroll_y)
}

///|
/// Adjusts vertical scroll offset by `dy` (clamped) and reconciles.
pub fn[T, K : Hash + Eq] VirtualList::scroll_by(
  self : VirtualList[T, K],
  dy : Double,
) -> Double {
  if dy.is_nan() || dy.is_inf() {
    return self.scroll_y
  }
  self.set_scroll_y(self.scroll_y + dy)
}

///|
/// Clears any pending target recorded by `scroll_index_into_view` so subsequent
/// height writebacks use default anchor preservation.
pub fn[T, K] VirtualList::clear_pending_scroll_into_view(
  self : VirtualList[T, K],
) -> Unit {
  self.pending_scroll_into_view_key = None
}

///|
/// Computes the next target row index for a page-up (`direction < 0`) or
/// page-down (`direction > 0`) navigation step from `current_index`, using
/// `FenwickHeights` offsets and a stride of
/// `max(1.0, viewport_height - default_row_height)`.
///
/// Returns `-1` when the list is empty; guarantees at least 1 row of forward
/// or backward progress (when not already at the list boundary) even when a
/// single row exceeds the page stride.
pub fn[T, K] VirtualList::page_step_index(
  self : VirtualList[T, K],
  current_index : Int32,
  direction : Int32,
) -> Int32 {
  let n = self.keys.length()
  if n <= 0 {
    return -1
  }
  let cur = if current_index < 0 {
    0
  } else if current_index >= n {
    n - 1
  } else {
    current_index
  }
  if direction == 0 {
    return cur
  }
  let raw_step = self.viewport_height - self.default_row_height
  let step = if raw_step > 1.0 { raw_step } else { 1.0 }
  let cur_offset = self.heights.offset_of(cur)
  if direction > 0 {
    if cur >= n - 1 {
      return n - 1
    }
    let raw_idx = self.heights.find_index_at_offset(cur_offset + step)
    let clamped = if raw_idx < 0 {
      0
    } else if raw_idx >= n {
      n - 1
    } else {
      raw_idx
    }
    if clamped <= cur {
      cur + 1
    } else {
      clamped
    }
  } else {
    if cur <= 0 {
      return 0
    }
    let target_offset = cur_offset - step
    let raw_idx = if target_offset <= 0.0 {
      0
    } else {
      self.heights.find_index_at_offset(target_offset)
    }
    let clamped = if raw_idx < 0 {
      0
    } else if raw_idx >= n {
      n - 1
    } else {
      raw_idx
    }
    if clamped >= cur {
      cur - 1
    } else {
      clamped
    }
  }
}

///|
/// Scrolls vertically by the minimum amount needed so that row `index` is
/// completely inside the viewport.
///
/// - Returns `false` without changing `scroll_y` when disposed, `index` is
///   out of bounds, or `viewport_height <= 0.0`.
/// - Keeps `scroll_y` unchanged (zero jitter) and returns `true` when the row
///   already lies completely within `[scroll_y, scroll_y + viewport_height]`,
///   while still recording the target key so same-frame height writebacks keep
///   the row's bottom edge unclipped.
/// - Aligns the row's top edge to the viewport top when above the viewport or
///   when the row is taller than the viewport (`row_height > viewport_height`).
/// - Aligns the row's bottom edge to the viewport bottom when below the
///   viewport.
pub fn[T, K : Hash + Eq] VirtualList::scroll_index_into_view(
  self : VirtualList[T, K],
  index : Int32,
) -> Bool {
  if !self.is_live() || index < 0 || index >= self.keys.length() {
    return false
  }
  let vh = self.viewport_height
  if !(vh > 0.0) {
    return false
  }
  let h = match self.heights.height_at(index) {
    Some(v) => v
    None => return false
  }
  let top = self.heights.offset_of(index)
  let cur = self.scroll_y
  self.pending_scroll_into_view_key = self.key_at(index)
  if top >= cur && top + h <= cur + vh {
    return true
  }
  let target = if top < cur || h > vh { top } else { top + h - vh }
  if target != cur {
    let clamped = clamp_double(target, 0.0, self.max_scroll_y())
    self.scroll_y = clamped
    self.update_stick_to_bottom_after_user_scroll()
    self.reconcile()
  }
  true
}

///|
/// Reactively binds this `VirtualList`'s viewport `(width, height)` to a
/// closure (for example `() => (split.pane_b_width(), split.pane_b_height())`).
///
/// The effect is owned by `self.scope()`, replaces and disposes any previous
/// binding on rebind, and cleans up automatically on disposal.
pub fn[T, K : Hash + Eq] VirtualList::bind_viewport_size(
  self : VirtualList[T, K],
  get_size : () -> (Double, Double),
  scheduler? : &@delta.Scheduler,
) -> Unit {
  if !self.is_live() {
    return
  }
  match self.viewport_size_effect {
    Some(prev) => {
      prev.dispose()
      self.viewport_size_effect = None
    }
    None => ()
  }
  let eff = self.list_scope.with_scope(() => {
    match scheduler {
      Some(sched) =>
        @delta.autorun_with_options(self.rt, scheduler=sched, _ctx => {
          if !self.is_live() {
            return
          }
          let (w, h) = get_size()
          self.set_viewport_size(w, h)
        })
      None =>
        @delta.autorun(self.rt, () => {
          if !self.is_live() {
            return
          }
          let (w, h) = get_size()
          self.set_viewport_size(w, h)
        })
    }
  })
  if !self.is_live() {
    eff.dispose()
    self.viewport_size_effect = None
  } else {
    self.viewport_size_effect = Some(eff)
  }
}

///|
/// Updates viewport dimensions, clip rect, and layout style, then reconciles.
pub fn[T, K : Hash + Eq] VirtualList::set_viewport_size(
  self : VirtualList[T, K],
  width : Double,
  height : Double,
) -> Unit {
  if !self.is_live() {
    return
  }
  let vw = sanitize_non_negative(width)
  let vh = sanitize_non_negative(height)
  if vw == self.viewport_width && vh == self.viewport_height {
    return
  }
  self.viewport_width = vw
  self.viewport_height = vh
  if self.layout.is_alive(self.viewport_layout) {
    ignore(
      self.layout.set_style(self.viewport_layout, make_viewport_style(vw, vh)),
    )
  }
  if self.scene.contains(self.viewport_scene) {
    ignore(
      self.scene.set_visual(
        self.viewport_scene,
        make_virtual_viewport_visual(vw, vh, self.wheel_hit_testable),
      ),
    )
  }
  if self.is_stuck_to_bottom() {
    let max_y = self.max_scroll_y()
    if self.scroll_y != max_y {
      self.scroll_y = max_y
      self.anchor_adjustments += 1
    }
  }
  self.reconcile()
}

///|
/// Sets an explicit content width (e.g. sum of column widths for `VirtualTable`)
/// or restores tracking `viewport_width` when `None`.
pub fn[T, K : Hash + Eq] VirtualList::set_content_width(
  self : VirtualList[T, K],
  width : Double?,
) -> Unit {
  if !self.is_live() {
    return
  }
  self.custom_content_width = match width {
    Some(w) => Some(sanitize_non_negative(w))
    None => None
  }
  self.reconcile()
}

///|
/// Enables or disables top-anchor preservation when `scroll_y == 0.0`.
pub fn[T, K] VirtualList::set_preserve_anchor_at_top(
  self : VirtualList[T, K],
  enabled : Bool,
) -> Unit {
  self.preserve_anchor_at_top = enabled
  match self.anchor_policy {
    StickToBottom(..) => ()
    _ =>
      self.anchor_policy = if enabled {
        VirtualAnchorPolicy::PreserveTop
      } else {
        VirtualAnchorPolicy::Top
      }
  }
}

///|
/// Returns the active vertical scroll anchoring policy.
pub fn[T, K] VirtualList::anchor_policy(
  self : VirtualList[T, K],
) -> VirtualAnchorPolicy {
  self.anchor_policy
}

///|
/// Returns `true` iff `anchor_policy` is `StickToBottom` and the list is
/// currently stuck to the bottom edge.
pub fn[T, K] VirtualList::is_stuck_to_bottom(
  self : VirtualList[T, K],
) -> Bool {
  match self.anchor_policy {
    StickToBottom(..) => self.stuck_to_bottom
    _ => false
  }
}

///|
/// Updates the vertical scroll anchoring policy at runtime.
///
/// Transitioning into `StickToBottom(threshold_px~)` from a non-bottom policy
/// immediately sticks and aligns `scroll_y` to `max_scroll_y()`. Updating
/// `threshold_px` while already in `StickToBottom` keeps sticking if already
/// stuck, or re-attaches if currently within the updated threshold.
pub fn[T, K : Hash + Eq] VirtualList::set_anchor_policy(
  self : VirtualList[T, K],
  policy : VirtualAnchorPolicy,
) -> Unit {
  let clean = sanitize_anchor_policy(policy)
  let was_stick_policy = match self.anchor_policy {
    StickToBottom(..) => true
    _ => false
  }
  self.anchor_policy = clean
  match clean {
    PreserveTop => {
      self.preserve_anchor_at_top = true
      self.stuck_to_bottom = false
    }
    Top => {
      self.preserve_anchor_at_top = false
      self.stuck_to_bottom = false
    }
    StickToBottom(threshold_px~) => {
      self.preserve_anchor_at_top = false
      if !was_stick_policy {
        self.stuck_to_bottom = true
        if self.is_live() {
          let max_y = self.max_scroll_y()
          if self.scroll_y != max_y {
            self.scroll_y = max_y
            self.anchor_adjustments += 1
          }
          self.reconcile()
        }
      } else if !self.stuck_to_bottom {
        let dist = self.max_scroll_y() - self.scroll_y
        if dist <= threshold_px + 1.0e-6 {
          self.stuck_to_bottom = true
        }
      } else if self.is_live() {
        let max_y = self.max_scroll_y()
        if self.scroll_y != max_y {
          self.scroll_y = max_y
          self.anchor_adjustments += 1
        }
        self.reconcile()
      }
    }
  }
}

///|
/// Disposes this `VirtualList`, its subscription, all mounted row scopes,
/// and its viewport/content layout and scene nodes.
pub fn[T, K] VirtualList::dispose(self : VirtualList[T, K]) -> Unit {
  if self.disposed {
    return
  }
  self.disposed = true
  self.pending_scroll_into_view_key = None
  self.list_scope.dispose()
}

///|
/// Returns the owned `@delta.OwnerScope` of this `VirtualList`.
pub fn[T, K] VirtualList::scope(
  self : VirtualList[T, K],
) -> @delta.OwnerScope {
  self.list_scope
}

///|
/// Returns the configured maximum measured-height convergence passes (`0..=4`).
pub fn[T, K] VirtualList::max_height_convergence_passes(
  self : VirtualList[T, K],
) -> Int32 {
  self.max_height_convergence_passes
}

///|
/// Returns `true` iff this `VirtualList` has been disposed.
pub fn[T, K] VirtualList::is_disposed(self : VirtualList[T, K]) -> Bool {
  self.disposed || !self.rt.is_scope_alive(self.list_scope.id())
}

///|
/// Returns the last recorded error, if any.
pub fn[T, K] VirtualList::last_error(
  self : VirtualList[T, K],
) -> VirtualListError[K]? {
  self.last_error
}

///|
/// Clears `last_error`.
pub fn[T, K] VirtualList::clear_error(self : VirtualList[T, K]) -> Unit {
  self.last_error = None
}

///|
/// Returns the viewport layout node ID.
pub fn[T, K] VirtualList::viewport_layout(
  self : VirtualList[T, K],
) -> @layout.LayoutNodeId {
  self.viewport_layout
}

///|
/// Returns the content layout node ID (direct child of `viewport_layout`).
pub fn[T, K] VirtualList::content_layout(
  self : VirtualList[T, K],
) -> @layout.LayoutNodeId {
  self.content_layout
}

///|
/// Returns the viewport scene node ID (sole owner of `W_children` scroll offset).
pub fn[T, K] VirtualList::viewport_scene(
  self : VirtualList[T, K],
) -> @locus.SceneNodeId {
  self.viewport_scene
}

///|
/// Returns the content scene node ID (direct child of `viewport_scene`).
pub fn[T, K] VirtualList::content_scene(
  self : VirtualList[T, K],
) -> @locus.SceneNodeId {
  self.content_scene
}

///|
/// Returns the current vertical scroll offset.
pub fn[T, K] VirtualList::scroll_y(self : VirtualList[T, K]) -> Double {
  self.scroll_y
}

///|
/// Returns the current horizontal scroll offset.
pub fn[T, K] VirtualList::scroll_x(self : VirtualList[T, K]) -> Double {
  self.scroll_x
}

///|
/// Returns the maximum valid vertical scroll offset `max(0.0, total_height - viewport_height)`.
pub fn[T, K] VirtualList::max_scroll_y(self : VirtualList[T, K]) -> Double {
  let diff = self.heights.total_height() - self.viewport_height
  if diff > 0.0 {
    diff
  } else {
    0.0
  }
}

///|
/// Returns the maximum valid horizontal scroll offset `max(0.0, content_width - viewport_width)`.
pub fn[T, K] VirtualList::max_scroll_x(self : VirtualList[T, K]) -> Double {
  let diff = self.content_width() - self.viewport_width
  if diff > 0.0 {
    diff
  } else {
    0.0
  }
}

///|
/// Returns the active content width (`custom_content_width` or `viewport_width`).
pub fn[T, K] VirtualList::content_width(self : VirtualList[T, K]) -> Double {
  match self.custom_content_width {
    Some(w) => w
    None => self.viewport_width
  }
}

///|
/// Returns the viewport width.
pub fn[T, K] VirtualList::viewport_width(self : VirtualList[T, K]) -> Double {
  self.viewport_width
}

///|
/// Returns the viewport height.
pub fn[T, K] VirtualList::viewport_height(self : VirtualList[T, K]) -> Double {
  self.viewport_height
}

///|
/// Returns the total scrollable content height tracked in `FenwickHeights`.
pub fn[T, K] VirtualList::total_height(self : VirtualList[T, K]) -> Double {
  self.heights.total_height()
}

///|
/// Returns the number of tracked source items.
pub fn[T, K] VirtualList::item_count(self : VirtualList[T, K]) -> Int32 {
  self.keys.length()
}

///|
/// Returns the number of currently materialized row instances.
pub fn[T, K] VirtualList::mounted_count(self : VirtualList[T, K]) -> Int32 {
  self.mounted_rows.length()
}

///|
/// Returns the half-open strictly visible index range `[start, end)` without overscan.
pub fn[T, K] VirtualList::visible_range(
  self : VirtualList[T, K],
) -> (Int32, Int32) {
  self.heights.visible_range(self.scroll_y, self.viewport_height, overscan=0)
}

///|
/// Returns the half-open materialized index range `[start, end)` including overscan.
pub fn[T, K] VirtualList::materialized_range(
  self : VirtualList[T, K],
) -> (Int32, Int32) {
  self.heights.visible_range(
    self.scroll_y,
    self.viewport_height,
    overscan=self.overscan,
  )
}

///|
/// Returns the cumulative top Y offset of row `index` in content coordinates.
pub fn[T, K] VirtualList::row_offset(
  self : VirtualList[T, K],
  index : Int32,
) -> Double {
  self.heights.offset_of(index)
}

///|
/// Returns the stored height of row `index`, if in bounds.
pub fn[T, K] VirtualList::row_height(
  self : VirtualList[T, K],
  index : Int32,
) -> Double? {
  self.heights.height_at(index)
}

///|
/// Looks up the current list index of `key`, if present.
pub fn[T, K : Hash + Eq] VirtualList::index_of_key(
  self : VirtualList[T, K],
  key : K,
) -> Int32? {
  self.key_to_index.get(key)
}

///|
/// Returns the business key at `index`, if in bounds.
pub fn[T, K] VirtualList::key_at(self : VirtualList[T, K], index : Int32) -> K? {
  if index < 0 || index >= self.keys.length() {
    None
  } else {
    Some(self.keys[index])
  }
}

///|
/// Returns an inspection snapshot for a mounted row identified by `key`.
pub fn[T, K : Hash + Eq] VirtualList::mounted_row_info(
  self : VirtualList[T, K],
  key : K,
) -> MountedRowInfo? {
  match self.mounted_rows.get(key) {
    Some(row) => {
      let h = self.heights
        .height_at(row.current_index)
        .unwrap_or(self.default_row_height)
      Some({
        scope_id: row.scope.id(),
        row_layout: row.row_layout,
        row_scene: row.row_scene,
        index: row.current_index,
        top: row.current_top,
        height: h,
      })
    }
    None => None
  }
}

///|
/// Returns cumulative diagnostics and activity counters.
pub fn[T, K] VirtualList::stats(self : VirtualList[T, K]) -> VirtualListStats {
  {
    item_count: self.keys.length(),
    mounted_count: self.mounted_rows.length(),
    pinned_count: self.pinned_keys.length(),
    total_mounts: self.total_mounts,
    total_unmounts: self.total_unmounts,
    anchor_adjustments: self.anchor_adjustments,
    height_writebacks: self.height_writebacks,
    rejected_patches: self.rejected_patches,
  }
}
