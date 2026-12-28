///|
/// Preferred placement of a floating overlay relative to its anchor rectangle.
#derive(Eq, Hash, Debug)
pub(all) enum OverlayPlacement {
  BottomStart
  BottomCenter
  BottomEnd
  TopStart
  TopCenter
  TopEnd
  RightStart
  RightCenter
  RightEnd
  LeftStart
  LeftCenter
  LeftEnd
}

///|
/// Returns the placement flipped across the primary (main) axis.
pub fn OverlayPlacement::flip_main(self : OverlayPlacement) -> OverlayPlacement {
  match self {
    BottomStart => TopStart
    BottomCenter => TopCenter
    BottomEnd => TopEnd
    TopStart => BottomStart
    TopCenter => BottomCenter
    TopEnd => BottomEnd
    RightStart => LeftStart
    RightCenter => LeftCenter
    RightEnd => LeftEnd
    LeftStart => RightStart
    LeftCenter => RightCenter
    LeftEnd => RightEnd
  }
}

///|
/// Returns the placement flipped across the secondary (cross) axis.
/// Centered alignments remain centered.
pub fn OverlayPlacement::flip_cross(
  self : OverlayPlacement,
) -> OverlayPlacement {
  match self {
    BottomStart => BottomEnd
    BottomCenter => BottomCenter
    BottomEnd => BottomStart
    TopStart => TopEnd
    TopCenter => TopCenter
    TopEnd => TopStart
    RightStart => RightEnd
    RightCenter => RightCenter
    RightEnd => RightStart
    LeftStart => LeftEnd
    LeftCenter => LeftCenter
    LeftEnd => LeftStart
  }
}

///|
/// Backdrop hit-testing and outside-click dismissal policy for floating
/// overlays (`ContextMenu` and `Popover`).
///
/// - `DismissScrim`: mounts a full-viewport inkless box
///   (`BoxVisual::new(fill=Paint::none())`, `local_ink_bounds == Rect::empty()`)
///   with `PointerEvents::Auto` behind the overlay panel; clicks outside the
///   panel hit the scrim, close the overlay, and do not fall through to
///   underlying controls while emitting zero draw ops and zero full-screen
///   damage.
/// - `PassThroughBoxNone`: mounts the backdrop with `PointerEvents::BoxNone`
///   so pointer events pass directly through to underlying controls while a
///   scene-root `Down` observer dismisses the overlay whenever the hit target
///   lies outside the overlay panel subtree.
#derive(Eq, Hash, Debug)
pub(all) enum BackdropPolicy {
  DismissScrim
  PassThroughBoxNone
}

///|
/// Reason why a `ContextMenu` or `Popover` closed.
#derive(Eq, Hash, Debug)
pub(all) enum OverlayDismissReason {
  OutsideClick
  ItemSelected
  Programmatic
  Reopened
  Disposed
}

///|
/// Detailed result returned by `compute_overlay_placement`.
#derive(Eq, Debug)
pub(all) struct OverlayPlacementResult {
  rect : @locus.Rect
  resolved_placement : OverlayPlacement
  flipped_main : Bool
  flipped_cross : Bool
  clamped_x : Bool
  clamped_y : Bool
}

///|
fn sanitize_optional_positive_bound(v : Double?) -> Double? {
  match v {
    Some(x) => if is_finite_double(x) && x > 0.0 { Some(x) } else { None }
    None => None
  }
}

///|
fn compute_auto_size_max_bounds(
  viewport : @locus.Rect,
  padding : Double,
  max_width : Double?,
  max_height : Double?,
) -> (Double, Double) {
  let vp_w = sanitize_non_negative(viewport.width())
  let vp_h = sanitize_non_negative(viewport.height())
  let pad = sanitize_non_negative(padding)
  let safe_w = if vp_w >= 2.0 * pad { vp_w - 2.0 * pad } else { vp_w }
  let safe_h = if vp_h >= 2.0 * pad { vp_h - 2.0 * pad } else { vp_h }
  let mw = match max_width {
    Some(v) => if v < safe_w { v } else { safe_w }
    None => safe_w
  }
  let mh = match max_height {
    Some(v) => if v < safe_h { v } else { safe_h }
    None => safe_h
  }
  (sanitize_non_negative(mw), sanitize_non_negative(mh))
}

///|
fn sanitize_rect(
  rect : @locus.Rect,
  fallback_x : Double,
  fallback_y : Double,
) -> @locus.Rect {
  let x = sanitize_finite(rect.x(), fallback_x)
  let y = sanitize_finite(rect.y(), fallback_y)
  let w = sanitize_non_negative(rect.width())
  let h = sanitize_non_negative(rect.height())
  @locus.Rect::new(x, y, w, h)
}

///|
fn to_headless_placement(
  placement : OverlayPlacement,
) -> @headless.OverlayPlacement {
  match placement {
    BottomStart => @headless.OverlayPlacement::BottomStart
    BottomCenter => @headless.OverlayPlacement::BottomCenter
    BottomEnd => @headless.OverlayPlacement::BottomEnd
    TopStart => @headless.OverlayPlacement::TopStart
    TopCenter => @headless.OverlayPlacement::TopCenter
    TopEnd => @headless.OverlayPlacement::TopEnd
    RightStart => @headless.OverlayPlacement::RightStart
    RightCenter => @headless.OverlayPlacement::RightCenter
    RightEnd => @headless.OverlayPlacement::RightEnd
    LeftStart => @headless.OverlayPlacement::LeftStart
    LeftCenter => @headless.OverlayPlacement::LeftCenter
    LeftEnd => @headless.OverlayPlacement::LeftEnd
  }
}

///|
fn from_headless_placement(
  placement : @headless.OverlayPlacement,
) -> OverlayPlacement {
  match placement {
    @headless.OverlayPlacement::BottomStart => BottomStart
    @headless.OverlayPlacement::BottomCenter => BottomCenter
    @headless.OverlayPlacement::BottomEnd => BottomEnd
    @headless.OverlayPlacement::TopStart => TopStart
    @headless.OverlayPlacement::TopCenter => TopCenter
    @headless.OverlayPlacement::TopEnd => TopEnd
    @headless.OverlayPlacement::RightStart => RightStart
    @headless.OverlayPlacement::RightCenter => RightCenter
    @headless.OverlayPlacement::RightEnd => RightEnd
    @headless.OverlayPlacement::LeftStart => LeftStart
    @headless.OverlayPlacement::LeftCenter => LeftCenter
    @headless.OverlayPlacement::LeftEnd => LeftEnd
  }
}

///|
/// Computes the world-space axis-aligned bounding rectangle of `anchor_node`
/// via `SceneGraph::local_to_world_rect`, automatically incorporating all
/// ancestor scroll offsets (`W_children`) and transforms without flushing the
/// frame.
///
/// Returns `None` when `anchor_node` is not live in `scene`.
pub fn anchor_world_rect(
  scene : @locus.SceneGraph,
  anchor_node : @locus.SceneNodeId,
  local_rect? : @locus.Rect,
) -> @locus.Rect? {
  if !scene.contains(anchor_node) {
    return None
  }
  let raw_local = match local_rect {
    Some(r) => sanitize_rect(r, 0.0, 0.0)
    None =>
      @locus.Rect::from_origin_size(
        @locus.Vec2::zero(),
        scene.size(anchor_node).unwrap_or(@locus.Size::zero()),
      )
  }
  scene.local_to_world_rect(anchor_node, raw_local)
}

///|
fn solve_overlay_layout_with_headless(
  raw_ax : Double,
  raw_ay : Double,
  raw_aw : Double,
  raw_ah : Double,
  overlay_size : @locus.Size,
  viewport : @locus.Rect,
  placement : OverlayPlacement,
  offset : Double,
  padding : Double,
) -> OverlayPlacementResult {
  let vp = sanitize_rect(viewport, 0.0, 0.0)
  let vp_x = vp.x()
  let vp_y = vp.y()
  let vp_w = vp.width()
  let vp_h = vp.height()

  let ax = @headless.sanitize_finite(raw_ax, fallback=vp_x)
  let ay = @headless.sanitize_finite(raw_ay, fallback=vp_y)
  let aw = @headless.sanitize_non_negative(raw_aw)
  let ah = @headless.sanitize_non_negative(raw_ah)

  let raw_w = @headless.sanitize_non_negative(overlay_size.width())
  let raw_h = @headless.sanitize_non_negative(overlay_size.height())
  let out_w = if raw_w > vp_w { vp_w } else { raw_w }
  let out_h = if raw_h > vp_h { vp_h } else { raw_h }

  let clean_offset = @headless.sanitize_non_negative(offset)
  let clean_pad = @headless.sanitize_non_negative(padding)

  let eff_pad_x = if vp_w >= out_w + 2.0 * clean_pad {
    clean_pad
  } else if vp_w >= out_w {
    (vp_w - out_w) * 0.5
  } else {
    0.0
  }
  let eff_pad_y = if vp_h >= out_h + 2.0 * clean_pad {
    clean_pad
  } else if vp_h >= out_h {
    (vp_h - out_h) * 0.5
  } else {
    0.0
  }

  let res = @headless.compute_overlay_layout(
    @headless.OverlayRect::new(ax, ay, aw, ah),
    @headless.OverlaySize::new(raw_w, raw_h),
    @headless.OverlayRect::new(vp_x, vp_y, vp_w, vp_h),
    placement=to_headless_placement(placement),
    main_offset=clean_offset,
    viewport_padding=@headless.OverlayEdges::symmetric(
      horizontal=eff_pad_x,
      vertical=eff_pad_y,
    ),
    flip=@headless.FlipAxisPolicy::Both,
    main_axis_fit=@headless.MainAxisFitPolicy::Shift,
  )
  let res_w = res.rect.width()
  let res_h = res.rect.height()
  {
    rect: @locus.Rect::new(res.x, res.y, res_w, res_h),
    resolved_placement: from_headless_placement(res.resolved_placement),
    flipped_main: res.flipped_main,
    flipped_cross: res.flipped_cross,
    clamped_x: res.clamped_x || res_w != raw_w,
    clamped_y: res.clamped_y || res_h != raw_h,
  }
}

///|
/// Pure deterministic overlay placement solver with automatic main-axis and
/// cross-axis flipping and strict viewport clamping.
///
/// Guarantees:
/// - All non-finite (`NaN`/`±Inf`) and negative size inputs are sanitized.
/// - Whenever `overlay_size` fits within `viewport`, the output width/height
///   matches `overlay_size` exactly and the output rectangle lies strictly
///   inside `viewport` (respecting `padding` whenever `2 * padding` fits).
/// - Oversized overlays wider/taller than `viewport` are clamped to fit flush
///   inside `viewport` with zero overflow and zero `NaN`.
pub fn compute_overlay_placement(
  anchor_world : @locus.Rect,
  overlay_size : @locus.Size,
  viewport : @locus.Rect,
  placement~ : OverlayPlacement = BottomStart,
  offset~ : Double = 0.0,
  padding~ : Double = 0.0,
) -> OverlayPlacementResult {
  solve_overlay_layout_with_headless(
    anchor_world.x(),
    anchor_world.y(),
    anchor_world.width(),
    anchor_world.height(),
    overlay_size,
    viewport,
    placement,
    offset,
    padding,
  )
}

///|
/// Point-anchored variant of `compute_overlay_placement` for zero-area pointer
/// positions (such as right-click coordinates, which `@locus.Rect::new` would
/// otherwise collapse to `Rect::empty()`).
pub fn compute_overlay_placement_for_point(
  point_world : @locus.Vec2,
  overlay_size : @locus.Size,
  viewport : @locus.Rect,
  placement~ : OverlayPlacement = BottomStart,
  offset~ : Double = 0.0,
  padding~ : Double = 0.0,
) -> OverlayPlacementResult {
  solve_overlay_layout_with_headless(
    point_world.x(),
    point_world.y(),
    0.0,
    0.0,
    overlay_size,
    viewport,
    placement,
    offset,
    padding,
  )
}

///|
/// Computes the final viewport-clamped world rectangle for a floating overlay.
///
/// Convenience wrapper around `compute_overlay_placement(...).rect`.
pub fn compute_overlay_rect(
  anchor_world : @locus.Rect,
  overlay_size : @locus.Size,
  viewport : @locus.Rect,
  placement~ : OverlayPlacement = BottomStart,
  offset~ : Double = 0.0,
  padding~ : Double = 0.0,
) -> @locus.Rect {
  compute_overlay_placement(
    anchor_world,
    overlay_size,
    viewport,
    placement~,
    offset~,
    padding~,
  ).rect
}

///|
/// Computes the final viewport-clamped world rectangle for a point-anchored
/// floating overlay (e.g., right-click context menu).
pub fn compute_overlay_rect_for_point(
  point_world : @locus.Vec2,
  overlay_size : @locus.Size,
  viewport : @locus.Rect,
  placement~ : OverlayPlacement = BottomStart,
  offset~ : Double = 0.0,
  padding~ : Double = 0.0,
) -> @locus.Rect {
  compute_overlay_placement_for_point(
    point_world,
    overlay_size,
    viewport,
    placement~,
    offset~,
    padding~,
  ).rect
}

///|
/// High `z_index` floating overlay root layer.
///
/// The layer container itself uses `PointerEvents::BoxNone` and
/// `ClipShape::None` so it never intercepts pointer hits when idle or beneath
/// non-modal overlays.
pub struct OverlayLayer {
  priv rt : @delta.Runtime
  priv scene : @locus.SceneGraph
  priv router : @locus.PointerRouter
  priv scope : @delta.OwnerScope
  priv root_scene : @locus.SceneNodeId
  priv dismiss_root_scene : @locus.SceneNodeId
  priv cursors : CursorRegistry?
  priv layout : @layout.LayoutEngine?
  priv root_layout : @layout.LayoutNodeId?
  priv on_track_text_node : @delta.ScopedCell[
    (@layout.LayoutNodeId, @delta.OwnerScope) -> Unit,
  ]
  priv tracked_text_nodes : Map[@layout.LayoutNodeId, Unit]
  priv mut last_scale_factor : Double
  priv mut viewport : @locus.Rect
  priv base_z_index : Int32
  priv mut next_z_offset : Int32
  priv child_disposers : Map[Int32, () -> Unit]
  priv viewport_listeners : Map[Int32, (@locus.Rect) -> Unit]
  priv mut clock_ms : Int64
  priv mut clock_driven : Bool
  priv tooltip_tickers : Map[Int32, (Int64) -> Bool]
  priv tooltip_pending_checks : Map[Int32, () -> Bool]
  priv auto_size_prepare_hooks : Map[Int32, () -> Unit]
  priv auto_size_hooks : Map[Int32, () -> Bool]
  priv auto_size_pending_checks : Map[Int32, () -> Bool]
  priv mut next_reg_id : Int32
  priv mut disposed : Bool
}

///|
fn build_overlay_root_layout_style(viewport : @locus.Rect) -> @layout.BoxStyle {
  @layout.flex_column()
  .with_position(@layout.Position::Absolute)
  .with_inset(
    @layout.DimensionEdges::new(
      @layout.px(0.0),
      @layout.auto_dim(),
      @layout.auto_dim(),
      @layout.px(0.0),
    ),
  )
  .with_size(@layout.px(viewport.width()), @layout.px(viewport.height()))
}

///|
/// Creates an `OverlayLayer` in a child `@delta.OwnerScope` of `owner`.
///
/// When `layout` is supplied, also mounts a `Position::Absolute` layout root
/// (attached to `parent_layout` when live, with `user_tag = 0UL`) so floating
/// overlays (`ContextMenu`, `Tooltip`, and modal dialogs) can lay out real
/// `@layout` text nodes and synchronize `TextRun` visuals via `@seam`.
///
/// Returns `Err(WidgetError::ParentScopeDisposed)` with zero allocations if
/// `owner` is already disposed or currently disposing.
pub fn OverlayLayer::try_new(
  rt : @delta.Runtime,
  scene : @locus.SceneGraph,
  router : @locus.PointerRouter,
  owner~ : @delta.OwnerScope,
  viewport~ : @locus.Rect,
  parent_scene? : @locus.SceneNodeId,
  base_z_index~ : Int32 = 10_000,
  cursors? : CursorRegistry,
  layout? : @layout.LayoutEngine,
  parent_layout? : @layout.LayoutNodeId,
  on_track_text_node? : (@layout.LayoutNodeId, @delta.OwnerScope) -> Unit,
) -> Result[OverlayLayer, WidgetError] {
  let layer_scope = match rt.try_create_child_scope(owner~) {
    Some(s) => s
    None => return Err(ParentScopeDisposed)
  }
  let clean_vp = sanitize_rect(viewport, 0.0, 0.0)
  let parent = match parent_scene {
    Some(p) => if scene.contains(p) { p } else { scene.root() }
    None => scene.root()
  }
  let root_scene = scene.create_node(
    visual=@locus.NodeVisual::container(
      pointer_events=@locus.PointerEvents::BoxNone,
    ),
    rect=@locus.Rect::new(0.0, 0.0, 0.0, 0.0),
    z_index=base_z_index,
    scope=layer_scope,
  )
  ignore(scene.append_child(parent, root_scene))

  let root_layout : @layout.LayoutNodeId? = match layout {
    Some(eng) => {
      let rl = eng.create_node(
        style=build_overlay_root_layout_style(clean_vp),
        user_tag=0UL,
        owner=layer_scope,
      )
      match parent_layout {
        Some(pl) if eng.is_alive(pl) => ignore(eng.append_child(pl, rl))
        _ => ()
      }
      Some(rl)
    }
    None => None
  }

  let on_track_text_node_slot = match on_track_text_node {
    Some(cb) => @delta.ScopedCell::new(rt, cb, owner=layer_scope)
    None => @delta.ScopedCell::empty(rt, owner=layer_scope)
  }

  let layer : OverlayLayer = {
    rt,
    scene,
    router,
    scope: layer_scope,
    root_scene,
    dismiss_root_scene: scene.root(),
    cursors,
    layout,
    root_layout,
    on_track_text_node: on_track_text_node_slot,
    tracked_text_nodes: Map([]),
    last_scale_factor: 1.0,
    viewport: clean_vp,
    base_z_index,
    next_z_offset: 0,
    child_disposers: Map([]),
    viewport_listeners: Map([]),
    clock_ms: 0L,
    clock_driven: false,
    tooltip_tickers: Map([]),
    tooltip_pending_checks: Map([]),
    auto_size_prepare_hooks: Map([]),
    auto_size_hooks: Map([]),
    auto_size_pending_checks: Map([]),
    next_reg_id: 1,
    disposed: false,
  }

  layer_scope.on_cleanup(() => {
    layer.disposed = true
    layer.tracked_text_nodes.clear()
    let disposers : Array[() -> Unit] = []
    layer.child_disposers.each((_, f) => disposers.push(f))
    layer.child_disposers.clear()
    layer.viewport_listeners.clear()
    layer.tooltip_tickers.clear()
    layer.tooltip_pending_checks.clear()
    layer.auto_size_prepare_hooks.clear()
    layer.auto_size_hooks.clear()
    layer.auto_size_pending_checks.clear()
    for i = 0; i < disposers.length(); i = i + 1 {
      disposers[i]()
    }
  })

  Ok(layer)
}

///|
pub fn OverlayLayer::scope(self : OverlayLayer) -> @delta.OwnerScope {
  self.scope
}

///|
pub fn OverlayLayer::root_scene(self : OverlayLayer) -> @locus.SceneNodeId {
  self.root_scene
}

///|
pub fn OverlayLayer::layout(self : OverlayLayer) -> @layout.LayoutEngine? {
  self.layout
}

///|
pub fn OverlayLayer::root_layout(
  self : OverlayLayer,
) -> @layout.LayoutNodeId? {
  self.root_layout
}

///|
/// Registers an overlay text layout node for DPI `scale_factor` measurement
/// invalidation, automatically unregistering when `scope` disposes.
pub fn OverlayLayer::track_text_node(
  self : OverlayLayer,
  node : @layout.LayoutNodeId,
  scope : @delta.OwnerScope,
) -> Unit {
  if self.is_disposed() || !node.is_valid() || !scope.is_alive() {
    return
  }
  let already = self.tracked_text_nodes.contains(node)
  self.tracked_text_nodes.set(node, ())
  if !already {
    scope.on_cleanup(() => self.tracked_text_nodes.remove(node))
  }
  match self.on_track_text_node.get() {
    Some(cb) => cb(node, scope)
    None => ()
  }
}

///|
/// Invalidates cached text measurements for all currently tracked overlay text
/// layout nodes (used on DPI `scale_factor` changes).
pub fn OverlayLayer::invalidate_text_measurements(self : OverlayLayer) -> Unit {
  match self.layout {
    Some(eng) =>
      self.tracked_text_nodes.each((node_id, _) => {
        if eng.is_alive(node_id) {
          ignore(eng.invalidate_text_measurement(node_id))
        }
      })
    None => ()
  }
}

///|
/// Relaxes previously tightened `auto_size` layout constraints on open overlays
/// (`Popover` / `Tooltip`) whose content layout subtree has become dirty (e.g.
/// reactive text update or measurement invalidation) or whose placement was
/// marked dirty (`reposition()`), before the next incremental layout pass runs.
///
/// Strict O(1) no-op on idle converged overlays so steady-state frames emit 0
/// layout patches and preserve `DisplayFrame::is_noop()`.
pub fn OverlayLayer::prepare_auto_sized_overlays(self : OverlayLayer) -> Unit {
  if self.is_disposed() || self.auto_size_prepare_hooks.is_empty() {
    return
  }
  let hooks : Array[() -> Unit] = []
  self.auto_size_prepare_hooks.each((_, f) => hooks.push(f))
  for i = 0; i < hooks.length(); i = i + 1 {
    hooks[i]()
  }
}

///|
/// Synchronizes all open auto-sized overlays (`Popover` / `Tooltip`) against
/// their latest committed `@layout` measurements, updating scene rects,
/// `ClipShape`s, and flipped/clamped placements via
/// `@headless.compute_overlay_layout`.
///
/// Returns `true` iff any overlay tightened its layout constraints and needs a
/// follow-up incremental layout pass in the same frame.
pub fn OverlayLayer::sync_auto_sized_overlays(self : OverlayLayer) -> Bool {
  if self.is_disposed() || self.auto_size_hooks.is_empty() {
    return false
  }
  let hooks : Array[() -> Bool] = []
  self.auto_size_hooks.each((_, f) => hooks.push(f))
  let mut needs_relayout = false
  for i = 0; i < hooks.length(); i = i + 1 {
    if hooks[i]() {
      needs_relayout = true
    }
  }
  needs_relayout
}

///|
/// Returns `true` iff any open auto-sized overlay on this layer has not yet
/// converged its layout measurement and placement.
pub fn OverlayLayer::has_pending_auto_size(self : OverlayLayer) -> Bool {
  if self.is_disposed() || self.auto_size_pending_checks.is_empty() {
    return false
  }
  let mut pending = false
  self.auto_size_pending_checks.each((_, f) => {
    if !pending && f() {
      pending = true
    }
  })
  pending
}

///|
/// Incrementally computes the overlay layout subtree and applies resulting
/// patches to `SceneGraph` via `@seam.apply_layout_patches`, driving any open
/// auto-sized overlays (`Popover` / `Tooltip`) to convergence in the same pass.
///
/// Useful for standalone `OverlayLayer` hosts/tests outside `AppSession`;
/// automatically invalidates tracked overlay text nodes when `scale_factor`
/// changes.
pub fn OverlayLayer::sync_layout(
  self : OverlayLayer,
  measurer : &@layout.TextMeasurer,
  scale_factor~ : Double = 1.0,
) -> Int32 {
  if self.is_disposed() {
    return 0
  }
  let clean_scale = sanitize_positive(scale_factor, 1.0)
  match (self.layout, self.root_layout) {
    (Some(eng), Some(rl)) if eng.is_alive(rl) => {
      if clean_scale != self.last_scale_factor {
        self.last_scale_factor = clean_scale
        self.invalidate_text_measurements()
      }
      self.prepare_auto_sized_overlays()
      // Walk up to the tree root if this layer is mounted inside a host layout
      // tree so calling `sync_layout` never switches `LayoutEngine`'s root and
      // hides sibling subtrees.
      let mut compute_root = rl
      while eng.parent(compute_root) is Some(p) && eng.is_alive(p) {
        compute_root = p
      }
      let avail_w = @layout.AvailableSpace::definite(self.viewport.width())
      let avail_h = @layout.AvailableSpace::definite(self.viewport.height())
      let res = eng.compute_incremental(
        compute_root,
        avail_w,
        avail_h,
        measurer,
        scale_factor=clean_scale,
      )
      let mut applied = if res.patches.length() > 0 {
        @seam.apply_layout_patches(eng, self.scene, res.patches)
      } else {
        0
      }
      for _pass = 0; _pass < 3; _pass = _pass + 1 {
        if !self.sync_auto_sized_overlays() {
          break
        }
        let follow = eng.compute_incremental(
          compute_root,
          avail_w,
          avail_h,
          measurer,
          scale_factor=clean_scale,
        )
        if follow.patches.length() > 0 {
          applied = applied +
            @seam.apply_layout_patches(eng, self.scene, follow.patches)
        } else {
          break
        }
      }
      applied
    }
    _ => 0
  }
}

///|
pub fn OverlayLayer::viewport(self : OverlayLayer) -> @locus.Rect {
  self.viewport
}

///|
pub fn OverlayLayer::base_z_index(self : OverlayLayer) -> Int32 {
  self.base_z_index
}

///|
/// Returns the current monotonic clock timestamp (in milliseconds) tracked by
/// this overlay layer.
pub fn OverlayLayer::clock_ms(self : OverlayLayer) -> Int64 {
  self.clock_ms
}

///|
/// Monotonically updates this overlay layer's clock source (in milliseconds)
/// without stepping pending tooltip timers. Backward timestamps never regress
/// the monotonic clock once active.
pub fn OverlayLayer::set_clock_ms(self : OverlayLayer, now_ms : Int64) -> Unit {
  if self.is_disposed() {
    return
  }
  let clean = if now_ms < 0L { 0L } else { now_ms }
  if !self.clock_driven || clean > self.clock_ms {
    self.clock_ms = clean
    self.clock_driven = true
  }
}

///|
/// Monotonically advances this overlay layer's clock to `now_ms` and ticks all
/// registered `Tooltip` state machines. Returns `true` iff any tooltip changed
/// state (e.g. opened on deadline or cancelled because its trigger vanished).
pub fn OverlayLayer::tick(self : OverlayLayer, now_ms : Int64) -> Bool {
  if self.is_disposed() {
    return false
  }
  self.set_clock_ms(now_ms)
  let effective_now = self.clock_ms
  let tickers : Array[(Int64) -> Bool] = []
  self.tooltip_tickers.each((_, f) => tickers.push(f))
  let mut changed = false
  for i = 0; i < tickers.length(); i = i + 1 {
    if tickers[i](effective_now) {
      changed = true
    }
  }
  changed
}

///|
/// Returns `true` iff any `Tooltip` mounted on this layer is currently in
/// `TooltipPhase::PendingOpen`.
pub fn OverlayLayer::has_pending_timers(self : OverlayLayer) -> Bool {
  if self.is_disposed() {
    return false
  }
  let mut pending = false
  self.tooltip_pending_checks.each((_, f) => {
    if !pending && f() {
      pending = true
    }
  })
  pending
}

///|
pub fn OverlayLayer::is_disposed(self : OverlayLayer) -> Bool {
  self.disposed || !self.scope.is_alive()
}

///|
pub fn OverlayLayer::dispose(self : OverlayLayer) -> Unit {
  if !self.disposed {
    self.scope.dispose()
  }
}

///|
/// Updates the clipping viewport used by overlays mounted in this layer and
/// resizes any active backdrop scrims to match.
pub fn OverlayLayer::set_viewport(
  self : OverlayLayer,
  viewport : @locus.Rect,
) -> Unit {
  if self.is_disposed() {
    return
  }
  let clean_vp = sanitize_rect(viewport, 0.0, 0.0)
  self.viewport = clean_vp
  match (self.layout, self.root_layout) {
    (Some(eng), Some(rl)) if eng.is_alive(rl) =>
      ignore(eng.set_style(rl, build_overlay_root_layout_style(clean_vp)))
    _ => ()
  }
  let listeners : Array[(@locus.Rect) -> Unit] = []
  self.viewport_listeners.each((_, cb) => listeners.push(cb))
  for i = 0; i < listeners.length(); i = i + 1 {
    listeners[i](clean_vp)
  }
}

///|
/// Computes the world-space rectangle of `anchor_node` in this layer's scene.
pub fn OverlayLayer::anchor_world_rect(
  self : OverlayLayer,
  anchor_node : @locus.SceneNodeId,
  local_rect? : @locus.Rect,
) -> @locus.Rect? {
  anchor_world_rect(self.scene, anchor_node, local_rect?)
}

///|
/// Converts a world-space rectangle into `self.root_scene()`'s local
/// coordinate space so overlays stay aligned even if `parent_scene` carries a
/// translation or scale transform.
pub fn OverlayLayer::world_rect_to_layer_local(
  self : OverlayLayer,
  world_rect : @locus.Rect,
) -> @locus.Rect {
  let clean = sanitize_rect(world_rect, 0.0, 0.0)
  match self.scene.world_to_local_point(self.root_scene, clean.origin()) {
    None => clean
    Some(p0) =>
      match
        self.scene.world_to_local_point(
          self.root_scene,
          @locus.Vec2::new(clean.max_x(), clean.max_y()),
        ) {
        None => clean
        Some(p1) => {
          let x0 = if p0.x() < p1.x() { p0.x() } else { p1.x() }
          let y0 = if p0.y() < p1.y() { p0.y() } else { p1.y() }
          let x1 = if p0.x() > p1.x() { p0.x() } else { p1.x() }
          let y1 = if p0.y() > p1.y() { p0.y() } else { p1.y() }
          @locus.Rect::new(
            sanitize_finite(x0, 0.0),
            sanitize_finite(y0, 0.0),
            sanitize_non_negative(x1 - x0),
            sanitize_non_negative(y1 - y0),
          )
        }
      }
  }
}

///|
fn OverlayLayer::alloc_z_pair(self : OverlayLayer) -> (Int32, Int32) {
  let scrim_z = self.base_z_index + self.next_z_offset
  self.next_z_offset = self.next_z_offset + 2
  (scrim_z, scrim_z + 1)
}

///|
fn OverlayLayer::alloc_z_single(self : OverlayLayer) -> Int32 {
  let z = self.base_z_index + self.next_z_offset
  self.next_z_offset = self.next_z_offset + 1
  z
}

///|
fn OverlayLayer::register_child(
  self : OverlayLayer,
  dispose_fn : () -> Unit,
) -> Int32 {
  let id = self.next_reg_id
  self.next_reg_id = id + 1
  self.child_disposers.set(id, dispose_fn)
  id
}

///|
fn OverlayLayer::unregister_child(self : OverlayLayer, id : Int32) -> Unit {
  self.child_disposers.remove(id)
}

///|
fn OverlayLayer::register_viewport_listener(
  self : OverlayLayer,
  cb : (@locus.Rect) -> Unit,
) -> Int32 {
  let id = self.next_reg_id
  self.next_reg_id = id + 1
  self.viewport_listeners.set(id, cb)
  id
}

///|
fn OverlayLayer::unregister_viewport_listener(
  self : OverlayLayer,
  id : Int32,
) -> Unit {
  self.viewport_listeners.remove(id)
}

///|
fn OverlayLayer::register_tooltip_timer(
  self : OverlayLayer,
  ticker : (Int64) -> Bool,
  is_pending : () -> Bool,
) -> Int32 {
  let id = self.next_reg_id
  self.next_reg_id = id + 1
  self.tooltip_tickers.set(id, ticker)
  self.tooltip_pending_checks.set(id, is_pending)
  id
}

///|
fn OverlayLayer::unregister_tooltip_timer(
  self : OverlayLayer,
  id : Int32,
) -> Unit {
  self.tooltip_tickers.remove(id)
  self.tooltip_pending_checks.remove(id)
}

///|
fn OverlayLayer::register_auto_size_hook(
  self : OverlayLayer,
  prepare_fn : () -> Unit,
  sync_fn : () -> Bool,
  is_pending : () -> Bool,
) -> Int32 {
  let id = self.next_reg_id
  self.next_reg_id = id + 1
  self.auto_size_prepare_hooks.set(id, prepare_fn)
  self.auto_size_hooks.set(id, sync_fn)
  self.auto_size_pending_checks.set(id, is_pending)
  id
}

///|
fn OverlayLayer::unregister_auto_size_hook(
  self : OverlayLayer,
  id : Int32,
) -> Unit {
  self.auto_size_prepare_hooks.remove(id)
  self.auto_size_hooks.remove(id)
  self.auto_size_pending_checks.remove(id)
}

///|
/// Returns `true` iff `candidate == subtree_root` or `subtree_root` is an
/// ancestor of `candidate` in `scene`.
fn is_node_in_subtree(
  scene : @locus.SceneGraph,
  candidate : @locus.SceneNodeId,
  subtree_root : @locus.SceneNodeId,
) -> Bool {
  if !candidate.is_valid() || !subtree_root.is_valid() {
    return false
  }
  if candidate == subtree_root {
    return true
  }
  if !scene.contains(candidate) {
    return false
  }
  let ancs = scene.ancestors(candidate)
  for i = 0; i < ancs.length(); i = i + 1 {
    if ancs[i] == subtree_root {
      return true
    }
  }
  false
}

///|
fn build_panel_visual(
  background_color : @locus.Color,
  border_color : @locus.Color?,
  corner_radius : Double,
  pointer_events : @locus.PointerEvents,
  shadows~ : Array[@locus.BoxShadow] = [],
) -> @locus.NodeVisual {
  let stroke : @locus.StrokeStyle? = match border_color {
    Some(c) => Some(@locus.StrokeStyle::solid(1.0, c))
    None => None
  }
  let radii = if corner_radius > 0.0 {
    @locus.CornerRadii::uniform(corner_radius)
  } else {
    @locus.CornerRadii::zero()
  }
  let box_vis = @locus.BoxVisual::solid(
    background_color,
    radii~,
    stroke~,
    shadows~,
  )
  @locus.NodeVisual::from_box(box_vis, pointer_events~)
}

///|
fn build_inkless_scrim_visual(policy : BackdropPolicy) -> @locus.NodeVisual {
  let pe = match policy {
    DismissScrim => @locus.PointerEvents::Auto
    PassThroughBoxNone => @locus.PointerEvents::BoxNone
  }
  @locus.NodeVisual::from_box(
    @locus.BoxVisual::new(fill=@locus.Paint::none()),
    pointer_events=pe,
  )
}

///|
/// Shared single-authority backdrop & outside-click dismissal wiring used by
/// both `Popover` and `ContextMenu`.
fn mount_overlay_backdrop(
  layer : OverlayLayer,
  open_scope : @delta.OwnerScope,
  panel_node : @locus.SceneNodeId,
  scrim_z : Int32,
  policy : BackdropPolicy,
  dismiss_on_outside_click : Bool,
  scrim_cursor : @wire.CursorKind,
  opening_event : @locus.PointerEvent?,
  on_outside_dismiss : () -> Unit,
) -> @locus.SceneNodeId {
  let scrim_rect = layer.world_rect_to_layer_local(layer.viewport)
  let scrim_node = layer.scene.create_node(
    visual=build_inkless_scrim_visual(policy),
    rect=scrim_rect,
    z_index=scrim_z,
    scope=open_scope,
  )
  ignore(layer.scene.append_child(layer.root_scene, scrim_node))

  let vp_reg_id = layer.register_viewport_listener(new_vp => {
    if layer.scene.contains(scrim_node) {
      ignore(
        layer.scene.set_rect(
          scrim_node,
          layer.world_rect_to_layer_local(new_vp),
        ),
      )
    }
  })
  open_scope.on_cleanup(() => layer.unregister_viewport_listener(vp_reg_id))

  match policy {
    DismissScrim => {
      match layer.cursors {
        Some(reg) =>
          ignore(reg.set_cursor(scrim_node, scrim_cursor, scope=open_scope))
        None => ()
      }
      if dismiss_on_outside_click {
        ignore(
          layer.router.on(
            scrim_node,
            @locus.PointerEventKind::Down,
            ctx => {
              ctx.stop_propagation()
              on_outside_dismiss()
            },
            scope=open_scope,
          ),
        )
      }
    }
    PassThroughBoxNone =>
      if dismiss_on_outside_click {
        let opening_sig : Ref[
          (Int32, @locus.SceneNodeId, @locus.Vec2, @locus.MouseButton, Int32)?,
        ] = match opening_event {
          Some(ev) =>
            Ref(
              Some(
                (
                  ev.pointer_id(),
                  ev.target(),
                  ev.world_pos(),
                  ev.button(),
                  ev.click_count(),
                ),
              ),
            )
          None => Ref(None)
        }
        let panel_down_target : Ref[@locus.SceneNodeId?] = Ref(None)

        ignore(
          layer.router.on(
            panel_node,
            @locus.PointerEventKind::Down,
            ctx => panel_down_target.val = Some(ctx.event().target()),
            scope=open_scope,
          ),
        )
        ignore(
          layer.router.on(
            layer.dismiss_root_scene,
            @locus.PointerEventKind::Up,
            _ => opening_sig.val = None,
            scope=open_scope,
          ),
        )
        ignore(
          layer.router.on(
            layer.dismiss_root_scene,
            @locus.PointerEventKind::Down,
            ctx => {
              let ev = ctx.event()
              let sig = (
                ev.pointer_id(),
                ev.target(),
                ev.world_pos(),
                ev.button(),
                ev.click_count(),
              )
              match opening_sig.val {
                Some(expected) => {
                  opening_sig.val = None
                  if expected == sig {
                    panel_down_target.val = None
                    return
                  }
                }
                None => ()
              }
              let target = ev.target()
              let inside = is_node_in_subtree(layer.scene, target, panel_node) ||
                (
                  !layer.scene.contains(target) &&
                  panel_down_target.val == Some(target)
                )
              panel_down_target.val = None
              if !inside {
                on_outside_dismiss()
              }
            },
            scope=open_scope,
          ),
        )
      }
  }
  scrim_node
}
