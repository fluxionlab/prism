///|
/// Orientation of a `SplitPane`.
/// - `Horizontal`: side-by-side panes separated by a vertical divider bar (`ResizeEW`).
/// - `Vertical`: stacked panes separated by a horizontal divider bar (`ResizeNS`).
#derive(Eq, Hash, Debug)
pub(all) enum SplitDirection {
  Horizontal
  Vertical
}

///|
/// Selects which pane owns the target size across container resizes.
/// - `First`: `initial_size`/`default_size` control `pane_a`; `pane_b` flexes on resize.
/// - `Second`: `initial_size`/`default_size` control `pane_b` (tail pane); `pane_a` flexes on resize.
#derive(Eq, Hash, Debug)
pub(all) enum SplitSizedPane {
  First
  Second
}

///|
/// Returns the system cursor associated with dragging a divider in `self` orientation.
pub fn SplitDirection::divider_cursor(
  self : SplitDirection,
) -> @wire.CursorKind {
  match self {
    Horizontal => @wire.CursorKind::ResizeEW
    Vertical => @wire.CursorKind::ResizeNS
  }
}

///|
fn sanitize_optional_max(v : Double?, min_bound : Double) -> Double? {
  match v {
    Some(m) => {
      let cm = sanitize_non_negative(m)
      Some(if cm < min_bound { min_bound } else { cm })
    }
    None => None
  }
}

///|
/// Configuration for `SplitPane`. All numeric dimensions are sanitized on
/// construction so no `NaN`, infinite, or negative sizes are ever stored.
#derive(Eq, Debug)
pub struct SplitPaneConfig {
  direction : SplitDirection
  width : Double
  height : Double
  initial_size : Double
  default_size : Double
  min_first : Double
  max_first : Double?
  min_second : Double
  max_second : Double?
  divider_size : Double
  collapse_threshold : Double?
  clip_panes : Bool
  divider_color : @locus.Color
  sized_pane : SplitSizedPane
  second_visible : Bool
}

///|
/// Constructs a sanitized `SplitPaneConfig`.
pub fn SplitPaneConfig::new(
  direction~ : SplitDirection = Horizontal,
  width~ : Double,
  height~ : Double,
  initial_size~ : Double,
  default_size~ : Double? = None,
  min_first~ : Double = 0.0,
  max_first~ : Double? = None,
  min_second~ : Double = 0.0,
  max_second~ : Double? = None,
  divider_size~ : Double = 6.0,
  collapse_threshold~ : Double? = None,
  clip_panes~ : Bool = true,
  divider_color~ : @locus.Color = @locus.Color::from_rgb8(168, 174, 184),
  sized_pane~ : SplitSizedPane = First,
  second_visible~ : Bool = true,
) -> SplitPaneConfig {
  let clean_w = sanitize_non_negative(width)
  let clean_h = sanitize_non_negative(height)
  let clean_div = sanitize_non_negative(divider_size)
  let clean_min_first = sanitize_non_negative(min_first)
  let clean_min_second = sanitize_non_negative(min_second)
  let clean_max_first = sanitize_optional_max(max_first, clean_min_first)
  let clean_max_second = sanitize_optional_max(max_second, clean_min_second)
  let clean_initial = sanitize_non_negative(initial_size)
  let clean_default = match default_size {
    Some(d) => sanitize_non_negative(d)
    None => clean_initial
  }
  let clean_collapse = match collapse_threshold {
    Some(t) => {
      let ct = sanitize_non_negative(t)
      if ct > 0.0 {
        Some(ct)
      } else {
        None
      }
    }
    None => None
  }
  {
    direction,
    width: clean_w,
    height: clean_h,
    initial_size: clean_initial,
    default_size: clean_default,
    min_first: clean_min_first,
    max_first: clean_max_first,
    min_second: clean_min_second,
    max_second: clean_max_second,
    divider_size: clean_div,
    collapse_threshold: clean_collapse,
    clip_panes,
    divider_color,
    sized_pane,
    second_visible,
  }
}

///|
/// Runtime theme colors for `SplitPane`.
#derive(Eq, Debug)
pub(all) struct SplitPaneThemeColors {
  divider_color : @locus.Color
}

///|
pub fn SplitPaneThemeColors::new(
  divider_color~ : @locus.Color = @locus.Color::from_rgb8(168, 174, 184),
) -> SplitPaneThemeColors {
  { divider_color, }
}

///|
pub fn SplitPaneThemeColors::from_config(
  config : SplitPaneConfig,
) -> SplitPaneThemeColors {
  { divider_color: config.divider_color }
}

///|
/// Pure geometric partition computed for a `SplitPane` along its primary axis.
#derive(Eq, Debug)
pub(all) struct SplitPaneGeometry {
  first_size : Double
  divider_size : Double
  second_size : Double
  collapsed : Bool
  first_rect : @locus.Rect
  divider_rect : @locus.Rect
  second_rect : @locus.Rect
}

///|
/// Pure deterministic geometry solver for `SplitPane`.
///
/// Guarantees:
/// - `first_size >= 0.0`, `divider_size >= 0.0`, `second_size >= 0.0`
/// - `first_size + divider_size + second_size == total_primary`
/// - When `allow_collapse` is `true` and `collapse_threshold == Some(t)` and
///   `requested_size < t`, snaps `first_size` to `0.0` (`collapsed = true`).
/// - Otherwise clamps the sized pane to `[lo, hi]` respecting `min_first`,
///   `max_first`, `min_second`, and `max_second`.
pub fn compute_split_geometry(
  config : SplitPaneConfig,
  requested_size : Double,
  allow_collapse~ : Bool = true,
) -> SplitPaneGeometry {
  let (total, cross) = match config.direction {
    Horizontal => (config.width, config.height)
    Vertical => (config.height, config.width)
  }
  if !config.second_visible {
    let (first_rect, divider_rect, second_rect) = match config.direction {
      Horizontal =>
        (
          @locus.Rect::new(0.0, 0.0, total, cross),
          @locus.Rect::new(total, 0.0, 0.0, cross),
          @locus.Rect::new(total, 0.0, 0.0, cross),
        )
      Vertical =>
        (
          @locus.Rect::new(0.0, 0.0, cross, total),
          @locus.Rect::new(0.0, total, cross, 0.0),
          @locus.Rect::new(0.0, total, cross, 0.0),
        )
    }
    return {
      first_size: total,
      divider_size: 0.0,
      second_size: 0.0,
      collapsed: false,
      first_rect,
      divider_rect,
      second_rect,
    }
  }
  let eff_div = if config.divider_size > total {
    total
  } else {
    config.divider_size
  }
  let available = if total > eff_div { total - eff_div } else { 0.0 }
  let req = if is_finite_double(requested_size) {
    requested_size
  } else {
    config.default_size
  }
  let (first_size, collapsed) = match config.sized_pane {
    First => {
      let hi_by_second = if available > config.min_second {
        available - config.min_second
      } else {
        0.0
      }
      let hi = match config.max_first {
        Some(m) => if m < hi_by_second { m } else { hi_by_second }
        None => hi_by_second
      }
      let lo_from_max_second = match config.max_second {
        Some(m) => if available > m { available - m } else { 0.0 }
        None => 0.0
      }
      let raw_lo = if config.min_first > lo_from_max_second {
        config.min_first
      } else {
        lo_from_max_second
      }
      let lo = if raw_lo > hi { hi } else { raw_lo }
      match (allow_collapse, config.collapse_threshold) {
        (true, Some(thresh)) if thresh > 0.0 && req < thresh => (0.0, true)
        _ => (clamp_double(req, lo, hi), false)
      }
    }
    Second => {
      let hi_by_first = if available > config.min_first {
        available - config.min_first
      } else {
        0.0
      }
      let hi_second = match config.max_second {
        Some(m) => if m < hi_by_first { m } else { hi_by_first }
        None => hi_by_first
      }
      let lo_from_max_first = match config.max_first {
        Some(m) => if available > m { available - m } else { 0.0 }
        None => 0.0
      }
      let raw_lo_second = if config.min_second > lo_from_max_first {
        config.min_second
      } else {
        lo_from_max_first
      }
      let lo_second = if raw_lo_second > hi_second {
        hi_second
      } else {
        raw_lo_second
      }
      let (sec_size, is_collapsed) = match
        (allow_collapse, config.collapse_threshold) {
        (true, Some(thresh)) if thresh > 0.0 && req < thresh => (0.0, true)
        _ => (clamp_double(req, lo_second, hi_second), false)
      }
      let first_sz = if available > sec_size {
        available - sec_size
      } else {
        0.0
      }
      (first_sz, is_collapsed)
    }
  }
  let divider_end = first_size + eff_div
  let second_size = if total > divider_end { total - divider_end } else { 0.0 }
  let (first_rect, divider_rect, second_rect) = match config.direction {
    Horizontal =>
      (
        @locus.Rect::new(0.0, 0.0, first_size, cross),
        @locus.Rect::new(first_size, 0.0, eff_div, cross),
        @locus.Rect::new(divider_end, 0.0, second_size, cross),
      )
    Vertical =>
      (
        @locus.Rect::new(0.0, 0.0, cross, first_size),
        @locus.Rect::new(0.0, first_size, cross, eff_div),
        @locus.Rect::new(0.0, divider_end, cross, second_size),
      )
  }
  {
    first_size,
    divider_size: eff_div,
    second_size,
    collapsed,
    first_rect,
    divider_rect,
    second_rect,
  }
}

///|
/// High-density resizable split container supporting horizontal/vertical
/// nesting, cross-boundary & negative-coordinate pointer capture dragging,
/// mid-drag unmount capture cleanup, min/max clamping, collapse snap,
/// double-click reset, direction-appropriate cursor registration, and zero-seam
/// pixel-grid alignment across `1.0x`/`1.5x`/`2.0x`.
pub struct SplitPane {
  priv rt : @delta.Runtime
  priv layout : @layout.LayoutEngine
  priv scene : @locus.SceneGraph
  priv router : @locus.PointerRouter
  priv scope : @delta.OwnerScope
  priv mut config : SplitPaneConfig
  priv root_layout : @layout.LayoutNodeId
  priv root_scene : @locus.SceneNodeId
  priv pane_a_layout : @layout.LayoutNodeId
  priv pane_a_scene : @locus.SceneNodeId
  priv divider_layout : @layout.LayoutNodeId
  priv divider_scene : @locus.SceneNodeId
  priv pane_b_layout : @layout.LayoutNodeId
  priv pane_b_scene : @locus.SceneNodeId
  priv pane_a_width_atom : @delta.Atom[Double]
  priv pane_a_height_atom : @delta.Atom[Double]
  priv pane_b_width_atom : @delta.Atom[Double]
  priv pane_b_height_atom : @delta.Atom[Double]
  priv first_size_atom : @delta.Atom[Double]
  priv collapsed_atom : @delta.Atom[Bool]
  priv mut geometry : SplitPaneGeometry
  priv mut saved_second_size : Double
  priv mut active_drag_pointer : Int32?
  priv mut drag_start_axis : Double
  priv mut drag_start_size : Double
  priv mut theme_effect : @delta.EffectHandle?
  priv mut container_size_effect : @delta.EffectHandle?
  priv mut second_visible_effect : @delta.EffectHandle?
  priv mut pane_a_visible : Bool
  priv mut pane_b_visible : Bool
  priv mut user_resetting_divider : Bool
  priv mut apply_gen : Int32
  priv mut disposed : Bool
  priv on_change : @delta.ScopedCallback[SplitPaneGeometry, Unit]
  priv on_pane_visibility_change : @delta.ScopedCallback[(Bool, Bool), Unit]
}

///|
fn pane_visibilities_for(
  config : SplitPaneConfig,
  geom : SplitPaneGeometry,
) -> (Bool, Bool) {
  if !config.second_visible {
    (true, false)
  } else {
    (
      !(geom.collapsed && config.sized_pane == First),
      !(geom.collapsed && config.sized_pane == Second),
    )
  }
}

///|
fn make_pane_visual(
  clip_panes : Bool,
  w : Double,
  h : Double,
) -> @locus.NodeVisual {
  let base = @locus.NodeVisual::from_box(
    @locus.BoxVisual::new(fill=@locus.Paint::none()),
  )
  if clip_panes {
    base.with_clip(@locus.ClipShape::rect(@locus.Rect::new(0.0, 0.0, w, h)))
  } else {
    base
  }
}

///|
fn make_split_root_style(config : SplitPaneConfig) -> @layout.BoxStyle {
  let base = match config.direction {
    Horizontal => @layout.flex_row()
    Vertical => @layout.flex_column()
  }
  base
  .with_align_items(@layout.AlignItems::FlexStart)
  .with_size(@layout.px(config.width), @layout.px(config.height))
  .with_flex_shrink(0.0)
}

///|
fn make_pane_style(
  w : Double,
  h : Double,
  visible~ : Bool = true,
) -> @layout.BoxStyle {
  let base = @layout.flex_column()
    .with_align_items(@layout.AlignItems::FlexStart)
    .with_size(@layout.px(w), @layout.px(h))
    .with_flex_shrink(0.0)
  if visible {
    base
  } else {
    base.with_display(@layout.Display::None)
  }
}

///|
fn make_divider_style(
  w : Double,
  h : Double,
  visible~ : Bool = true,
) -> @layout.BoxStyle {
  let base = @layout.block_style()
    .with_size(@layout.px(w), @layout.px(h))
    .with_flex_shrink(0.0)
  if visible {
    base
  } else {
    base.with_display(@layout.Display::None)
  }
}

///|
/// Verifies drag capture against `PointerRouter::captured_node` as the single
/// source of truth, clearing stale local drag metadata if capture was released
/// externally or taken over by another widget.
fn SplitPane::verified_drag_pointer(self : SplitPane) -> Int32? {
  if self.disposed {
    self.active_drag_pointer = None
    return None
  }
  match self.active_drag_pointer {
    None => None
    Some(pid) =>
      if owns_pointer_capture(self.router, self.scene, pid, self.divider_scene) {
        Some(pid)
      } else {
        self.active_drag_pointer = None
        None
      }
  }
}

///|
/// Releases any tracked drag capture ONLY when `PointerRouter::captured_node`
/// still belongs to `self.divider_scene`.
fn SplitPane::release_drag_capture(self : SplitPane) -> Bool {
  match self.active_drag_pointer {
    None => false
    Some(pid) => {
      self.active_drag_pointer = None
      release_owned_pointer_capture(self.router, pid, self.divider_scene)
    }
  }
}

///|
fn SplitPane::pointer_axis_pos(
  self : SplitPane,
  world_pos : @locus.Vec2,
) -> Double {
  let local_pos = match
    self.scene.world_to_local_point(self.root_scene, world_pos) {
    Some(p) => p
    None => world_pos
  }
  match self.config.direction {
    Horizontal => local_pos.x()
    Vertical => local_pos.y()
  }
}

///|
fn SplitPane::apply_geometry(
  self : SplitPane,
  geom : SplitPaneGeometry,
  notify : Bool,
) -> Unit {
  if self.disposed {
    return
  }
  self.apply_gen = self.apply_gen + 1
  let my_gen = self.apply_gen
  let changed = geom != self.geometry
  let prev_a_vis = self.pane_a_visible
  let prev_b_vis = self.pane_b_visible
  let (next_a_vis, next_b_vis) = pane_visibilities_for(self.config, geom)
  let a_shown = !prev_a_vis && next_a_vis
  let b_shown = !prev_b_vis && next_b_vis
  let a_hidden = prev_a_vis && !next_a_vis
  let b_hidden = prev_b_vis && !next_b_vis
  self.geometry = geom
  ignore(
    self.layout.set_style(self.root_layout, make_split_root_style(self.config)),
  )
  ignore(
    self.layout.set_style(
      self.pane_a_layout,
      make_pane_style(geom.first_rect.width(), geom.first_rect.height()),
    ),
  )
  let show_second = self.config.second_visible
  ignore(
    self.layout.set_style(
      self.divider_layout,
      make_divider_style(
        geom.divider_rect.width(),
        geom.divider_rect.height(),
        visible=show_second,
      ),
    ),
  )
  ignore(
    self.layout.set_style(
      self.pane_b_layout,
      make_pane_style(
        geom.second_rect.width(),
        geom.second_rect.height(),
        visible=show_second,
      ),
    ),
  )
  if self.config.clip_panes {
    ignore(
      self.scene.set_visual(
        self.pane_a_scene,
        make_pane_visual(
          true,
          geom.first_rect.width(),
          geom.first_rect.height(),
        ),
      ),
    )
    ignore(
      self.scene.set_visual(
        self.pane_b_scene,
        make_pane_visual(
          true,
          geom.second_rect.width(),
          geom.second_rect.height(),
        ),
      ),
    )
  }
  self.rt.batch(() => {
    self.pane_a_width_atom.set(geom.first_rect.width())
    self.pane_a_height_atom.set(geom.first_rect.height())
    self.pane_b_width_atom.set(geom.second_rect.width())
    self.pane_b_height_atom.set(geom.second_rect.height())
    self.first_size_atom.set(geom.first_size)
    self.collapsed_atom.set(geom.collapsed)
  })
  // Stage 1 (before on_change): make newly expanded/shown panes & divider
  // visible immediately so on_change can focus into them right away, while
  // keeping any pane about to hide visible until after on_change returns.
  if a_shown && self.scene.contains(self.pane_a_scene) {
    ignore(self.scene.set_visible(self.pane_a_scene, true))
  }
  if b_shown && self.scene.contains(self.pane_b_scene) {
    ignore(self.scene.set_visible(self.pane_b_scene, true))
  }
  if show_second && self.scene.contains(self.divider_scene) {
    ignore(self.scene.set_visible(self.divider_scene, true))
  }
  if a_shown || b_shown {
    let mid_a = prev_a_vis || next_a_vis
    let mid_b = prev_b_vis || next_b_vis
    self.pane_a_visible = mid_a
    self.pane_b_visible = mid_b
    ignore(self.on_pane_visibility_change.call((mid_a, mid_b)))
    if self.disposed || self.apply_gen != my_gen {
      return
    }
  }
  // Stage 2: user geometry callback.
  if notify && changed {
    ignore(self.on_change.call(geom))
    if self.disposed || self.apply_gen != my_gen {
      return
    }
  }
  // Stage 3 (after on_change): hide newly collapsed/hidden panes & divider
  // and reconcile focus for any pane that transitioned true -> false.
  if a_hidden && self.scene.contains(self.pane_a_scene) {
    ignore(self.scene.set_visible(self.pane_a_scene, false))
  }
  if b_hidden && self.scene.contains(self.pane_b_scene) {
    ignore(self.scene.set_visible(self.pane_b_scene, false))
  }
  if !show_second && self.scene.contains(self.divider_scene) {
    ignore(self.scene.set_visible(self.divider_scene, false))
  }
  self.pane_a_visible = next_a_vis
  self.pane_b_visible = next_b_vis
  if a_hidden || b_hidden {
    ignore(self.on_pane_visibility_change.call((next_a_vis, next_b_vis)))
  }
}

///|
/// Creates and mounts a `SplitPane` inside a child `@delta.OwnerScope` of
/// `owner`. Rejects disposed or currently disposing `owner` scopes with
/// `Err(WidgetError::ParentScopeDisposed)` without leaking any nodes,
/// listeners, atoms, or cursor registrations.
pub fn SplitPane::try_new(
  rt : @delta.Runtime,
  layout : @layout.LayoutEngine,
  scene : @locus.SceneGraph,
  router : @locus.PointerRouter,
  owner~ : @delta.OwnerScope,
  config~ : SplitPaneConfig,
  parent_layout? : @layout.LayoutNodeId,
  parent_scene? : @locus.SceneNodeId,
  cursors? : CursorRegistry,
  on_change~ : ((SplitPaneGeometry) -> Unit)? = None,
) -> Result[SplitPane, WidgetError] {
  let scope = match rt.try_create_child_scope(owner~) {
    Some(s) => s
    None => return Err(ParentScopeDisposed)
  }
  let initial_geom = compute_split_geometry(
    config,
    config.initial_size,
    allow_collapse=true,
  )
  let initial_saved_second = match config.sized_pane {
    Second =>
      if config.second_visible && !initial_geom.collapsed {
        initial_geom.second_size
      } else {
        config.initial_size
      }
    First =>
      if config.second_visible {
        initial_geom.second_size
      } else {
        compute_split_geometry(
          { ..config, second_visible: true },
          config.initial_size,
          allow_collapse=true,
        ).second_size
      }
  }
  let (initial_pane_a_vis, initial_pane_b_vis) = pane_visibilities_for(
    config, initial_geom,
  )
  let root_scene = scene.create_node(
    visual=@locus.NodeVisual::from_box(
      @locus.BoxVisual::new(fill=@locus.Paint::none()),
    ),
    rect=@locus.Rect::new(0.0, 0.0, config.width, config.height),
    scope~,
  )
  let pane_a_scene = scene.create_node(
    visual=make_pane_visual(
      config.clip_panes,
      initial_geom.first_rect.width(),
      initial_geom.first_rect.height(),
    ),
    rect=initial_geom.first_rect,
    visible=initial_pane_a_vis,
    scope~,
  )
  let divider_scene = scene.create_node(
    visual=@locus.NodeVisual::from_box(
      @locus.BoxVisual::solid(config.divider_color),
    ),
    rect=initial_geom.divider_rect,
    visible=config.second_visible,
    scope~,
  )
  let pane_b_scene = scene.create_node(
    visual=make_pane_visual(
      config.clip_panes,
      initial_geom.second_rect.width(),
      initial_geom.second_rect.height(),
    ),
    rect=initial_geom.second_rect,
    visible=initial_pane_b_vis,
    scope~,
  )
  let target_parent_scene = match parent_scene {
    Some(ps) => ps
    None => scene.root()
  }
  ignore(scene.append_child(target_parent_scene, root_scene))
  ignore(scene.append_child(root_scene, pane_a_scene))
  ignore(scene.append_child(root_scene, divider_scene))
  ignore(scene.append_child(root_scene, pane_b_scene))

  let root_layout = layout.create_node(
    style=make_split_root_style(config),
    user_tag=root_scene.to_u64(),
    owner=scope,
  )
  let pane_a_layout = layout.create_node(
    style=make_pane_style(
      initial_geom.first_rect.width(),
      initial_geom.first_rect.height(),
    ),
    user_tag=pane_a_scene.to_u64(),
    owner=scope,
  )
  let divider_layout = layout.create_node(
    style=make_divider_style(
      initial_geom.divider_rect.width(),
      initial_geom.divider_rect.height(),
      visible=config.second_visible,
    ),
    user_tag=divider_scene.to_u64(),
    owner=scope,
  )
  let pane_b_layout = layout.create_node(
    style=make_pane_style(
      initial_geom.second_rect.width(),
      initial_geom.second_rect.height(),
      visible=config.second_visible,
    ),
    user_tag=pane_b_scene.to_u64(),
    owner=scope,
  )
  ignore(
    layout.set_children(root_layout, [
      pane_a_layout, divider_layout, pane_b_layout,
    ]),
  )
  match parent_layout {
    Some(pl) => ignore(layout.append_child(pl, root_layout))
    None => ()
  }

  let (
    pane_a_width_atom,
    pane_a_height_atom,
    pane_b_width_atom,
    pane_b_height_atom,
    first_size_atom,
    collapsed_atom,
  ) = scope.with_scope(() => {
    (
      @delta.Atom::new(rt, initial_geom.first_rect.width()),
      @delta.Atom::new(rt, initial_geom.first_rect.height()),
      @delta.Atom::new(rt, initial_geom.second_rect.width()),
      @delta.Atom::new(rt, initial_geom.second_rect.height()),
      @delta.Atom::new(rt, initial_geom.first_size),
      @delta.Atom::new(rt, initial_geom.collapsed),
    )
  })

  match cursors {
    Some(reg) =>
      ignore(
        reg.set_cursor(divider_scene, config.direction.divider_cursor(), scope~),
      )
    None => ()
  }

  let on_change_slot = match on_change {
    Some(cb) => @delta.ScopedCallback::new(rt, cb, owner=scope)
    None => @delta.ScopedCallback::empty(rt, owner=scope)
  }
  let on_pane_visibility_change_slot : @delta.ScopedCallback[(Bool, Bool), Unit] = @delta.ScopedCallback::empty(
    rt,
    owner=scope,
  )

  let split : SplitPane = {
    rt,
    layout,
    scene,
    router,
    scope,
    config,
    root_layout,
    root_scene,
    pane_a_layout,
    pane_a_scene,
    divider_layout,
    divider_scene,
    pane_b_layout,
    pane_b_scene,
    pane_a_width_atom,
    pane_a_height_atom,
    pane_b_width_atom,
    pane_b_height_atom,
    first_size_atom,
    collapsed_atom,
    geometry: initial_geom,
    saved_second_size: initial_saved_second,
    active_drag_pointer: None,
    drag_start_axis: 0.0,
    drag_start_size: match config.sized_pane {
      First => initial_geom.first_size
      Second => initial_geom.second_size
    },
    theme_effect: None,
    container_size_effect: None,
    second_visible_effect: None,
    pane_a_visible: initial_pane_a_vis,
    pane_b_visible: initial_pane_b_vis,
    user_resetting_divider: false,
    apply_gen: 0,
    disposed: false,
    on_change: on_change_slot,
    on_pane_visibility_change: on_pane_visibility_change_slot,
  }

  // Register pointer listeners on the divider bar.
  ignore(
    router.on(
      divider_scene,
      Down,
      ctx => {
        if split.disposed || !split.config.second_visible {
          return
        }
        let ev = ctx.event()
        if ev.button() != @locus.MouseButton::Left {
          return
        }
        ctx.stop_propagation()
        if ev.click_count() >= 2 {
          ignore(split.release_drag_capture())
          split.user_resetting_divider = true
          ignore(split.reset_to_default())
          split.user_resetting_divider = false
          return
        }
        let pid = ev.pointer_id()
        match split.active_drag_pointer {
          Some(old_pid) if old_pid != pid =>
            ignore(split.release_drag_capture())
          _ => ()
        }
        let start_axis = split.pointer_axis_pos(ev.world_pos())
        if !is_finite_double(start_axis) {
          return
        }
        split.drag_start_axis = start_axis
        split.drag_start_size = match split.config.sized_pane {
          First => split.geometry.first_size
          Second => split.geometry.second_size
        }
        if split.router.set_pointer_capture(pid, split.divider_scene) {
          split.active_drag_pointer = Some(pid)
        }
      },
      scope~,
    ),
  )

  ignore(
    router.on(
      divider_scene,
      Move,
      ctx => {
        if split.disposed || !split.config.second_visible {
          return
        }
        let ev = ctx.event()
        if !ev.is_captured() {
          if split.active_drag_pointer == Some(ev.pointer_id()) {
            split.active_drag_pointer = None
          }
          return
        }
        match split.verified_drag_pointer() {
          Some(pid) if pid == ev.pointer_id() => {
            let cur_axis = split.pointer_axis_pos(ev.world_pos())
            if !is_finite_double(cur_axis) {
              return
            }
            let delta = cur_axis - split.drag_start_axis
            if !is_finite_double(delta) {
              return
            }
            let candidate = match split.config.sized_pane {
              First => split.drag_start_size + delta
              Second => split.drag_start_size - delta
            }
            let next_geom = compute_split_geometry(
              split.config,
              candidate,
              allow_collapse=true,
            )
            if split.config.sized_pane == Second && !next_geom.collapsed {
              split.saved_second_size = next_geom.second_size
            }
            split.apply_geometry(next_geom, true)
            ctx.stop_propagation()
          }
          _ => ()
        }
      },
      scope~,
    ),
  )

  ignore(
    router.on(
      divider_scene,
      Up,
      ctx => {
        let ev = ctx.event()
        if split.active_drag_pointer == Some(ev.pointer_id()) {
          let released = split.release_drag_capture()
          if released || ev.is_captured() {
            ctx.stop_propagation()
          }
        }
      },
      scope~,
    ),
  )

  ignore(
    router.on(
      divider_scene,
      Cancel,
      ctx => {
        let ev = ctx.event()
        if split.active_drag_pointer == Some(ev.pointer_id()) {
          ignore(split.release_drag_capture())
        }
      },
      scope~,
    ),
  )

  // Guarantee owned pointer capture is released immediately on unmount/dispose
  // without ever disturbing a capture taken over by another widget.
  scope.on_cleanup(() => {
    split.disposed = true
    split.user_resetting_divider = false
    match split.theme_effect {
      Some(eff) => {
        eff.dispose()
        split.theme_effect = None
      }
      None => ()
    }
    match split.container_size_effect {
      Some(eff) => {
        eff.dispose()
        split.container_size_effect = None
      }
      None => ()
    }
    match split.second_visible_effect {
      Some(eff) => {
        eff.dispose()
        split.second_visible_effect = None
      }
      None => ()
    }
    ignore(split.release_drag_capture())
  })

  Ok(split)
}

///|
/// Returns the current theme colors configured on this `SplitPane`.
pub fn SplitPane::theme_colors(self : SplitPane) -> SplitPaneThemeColors {
  SplitPaneThemeColors::from_config(self.config)
}

///|
/// Updates `SplitPane` theme colors in place, synchronously refreshing the
/// divider scene visual with zero layout invalidation or geometry change.
pub fn SplitPane::set_theme_colors(
  self : SplitPane,
  colors : SplitPaneThemeColors,
) -> Unit {
  if self.disposed {
    return
  }
  if self.config.divider_color == colors.divider_color {
    return
  }
  self.config = { ..self.config, divider_color: colors.divider_color }
  if self.scene.contains(self.divider_scene) {
    ignore(
      self.scene.set_visual(
        self.divider_scene,
        @locus.NodeVisual::from_box(
          @locus.BoxVisual::solid(colors.divider_color),
        ),
      ),
    )
  }
}

///|
/// Reactively binds this `SplitPane`'s theme colors inside its `OwnerScope`.
/// Calling `bind_theme_colors` again disposes the previous binding effect.
pub fn SplitPane::bind_theme_colors(
  self : SplitPane,
  get_colors : () -> SplitPaneThemeColors,
  scheduler? : &@delta.Scheduler,
) -> Unit {
  if self.disposed {
    return
  }
  match self.theme_effect {
    Some(prev) => {
      prev.dispose()
      self.theme_effect = None
    }
    None => ()
  }
  let eff = self.scope.with_scope(() => {
    match scheduler {
      Some(sched) =>
        @delta.autorun_with_options(self.rt, scheduler=sched, _ctx => {
          if self.disposed {
            return
          }
          let colors = get_colors()
          self.rt.untrack(() => self.set_theme_colors(colors))
        })
      None =>
        @delta.autorun(self.rt, () => {
          if self.disposed {
            return
          }
          let colors = get_colors()
          self.rt.untrack(() => self.set_theme_colors(colors))
        })
    }
  })
  if self.disposed {
    eff.dispose()
    self.theme_effect = None
  } else {
    self.theme_effect = Some(eff)
  }
}

///|
/// Reactively binds this `SplitPane`'s container `(width, height)` to a closure
/// (for example `() => (outer.pane_b_width(), outer.pane_b_height())` when
/// nested inside another `SplitPane`). The effect is owned by this split pane's
/// `OwnerScope`, disposes any previous binding on rebind, and automatically
/// cleans up on disposal.
pub fn SplitPane::bind_container_size(
  self : SplitPane,
  get_size : () -> (Double, Double),
  scheduler? : &@delta.Scheduler,
) -> Unit {
  if self.disposed {
    return
  }
  match self.container_size_effect {
    Some(prev) => {
      prev.dispose()
      self.container_size_effect = None
    }
    None => ()
  }
  let eff = self.scope.with_scope(() => {
    match scheduler {
      Some(sched) =>
        @delta.autorun_with_options(self.rt, scheduler=sched, _ctx => {
          if self.disposed {
            return
          }
          let (w, h) = get_size()
          self.rt.untrack(() => self.set_size(w, h))
        })
      None =>
        @delta.autorun(self.rt, () => {
          if self.disposed {
            return
          }
          let (w, h) = get_size()
          self.rt.untrack(() => self.set_size(w, h))
        })
    }
  })
  if self.disposed {
    eff.dispose()
    self.container_size_effect = None
  } else {
    self.container_size_effect = Some(eff)
  }
}

///|
/// Shows or hides the second (tail) pane.
///
/// When set to `false`: releases any active divider drag capture, records the
/// pre-hide tail pane size, sets divider size to `0.0`, hides `divider_scene`
/// and `pane_b_scene`, and expands `pane_a` to 100% of the container primary
/// axis. When set back to `true`: restores the recorded tail pane size and
/// shows `divider_scene` and `pane_b_scene`.
pub fn SplitPane::set_second_visible(self : SplitPane, visible : Bool) -> Unit {
  if self.disposed || self.config.second_visible == visible {
    return
  }
  if !visible {
    ignore(self.release_drag_capture())
    if !self.geometry.collapsed &&
      (self.geometry.second_size > 0.0 || self.config.sized_pane == First) {
      self.saved_second_size = self.geometry.second_size
    }
    self.config = { ..self.config, second_visible: false }
    let next_geom = compute_split_geometry(
      self.config,
      0.0,
      allow_collapse=false,
    )
    self.apply_geometry(next_geom, true)
  } else {
    self.config = { ..self.config, second_visible: true }
    let next_geom = match self.config.sized_pane {
      Second =>
        compute_split_geometry(
          self.config,
          self.saved_second_size,
          allow_collapse=false,
        )
      First => {
        let total = match self.config.direction {
          Horizontal => self.config.width
          Vertical => self.config.height
        }
        let eff_div = if self.config.divider_size > total {
          total
        } else {
          self.config.divider_size
        }
        let available = if total > eff_div { total - eff_div } else { 0.0 }
        let first_target = if available > self.saved_second_size {
          available - self.saved_second_size
        } else {
          0.0
        }
        compute_split_geometry(self.config, first_target, allow_collapse=false)
      }
    }
    self.apply_geometry(next_geom, true)
  }
}

///|
/// Reactively binds whether the second pane is visible inside this `SplitPane`'s
/// `OwnerScope`. Calling `bind_second_visible` again disposes the previous
/// binding effect.
pub fn SplitPane::bind_second_visible(
  self : SplitPane,
  get_visible : () -> Bool,
  scheduler? : &@delta.Scheduler,
) -> Unit {
  if self.disposed {
    return
  }
  match self.second_visible_effect {
    Some(prev) => {
      prev.dispose()
      self.second_visible_effect = None
    }
    None => ()
  }
  let eff = self.scope.with_scope(() => {
    match scheduler {
      Some(sched) =>
        @delta.autorun_with_options(self.rt, scheduler=sched, _ctx => {
          if self.disposed {
            return
          }
          let vis = get_visible()
          self.rt.untrack(() => self.set_second_visible(vis))
        })
      None =>
        @delta.autorun(self.rt, () => {
          if self.disposed {
            return
          }
          let vis = get_visible()
          self.rt.untrack(() => self.set_second_visible(vis))
        })
    }
  })
  if self.disposed {
    eff.dispose()
    self.second_visible_effect = None
  } else {
    self.second_visible_effect = Some(eff)
  }
}

///|
/// Updates the container dimensions `(width, height)`, preserving collapsed
/// state if currently collapsed, keeping `pane_b` fixed when
/// `sized_pane == Second`, or clamping the first pane into the new bounds.
pub fn SplitPane::set_size(
  self : SplitPane,
  width : Double,
  height : Double,
) -> Unit {
  if self.disposed {
    return
  }
  let clean_w = sanitize_non_negative(width)
  let clean_h = sanitize_non_negative(height)
  if clean_w == self.config.width && clean_h == self.config.height {
    return
  }
  self.config = { ..self.config, width: clean_w, height: clean_h, }
  let next_geom = if !self.config.second_visible {
    compute_split_geometry(self.config, 0.0, allow_collapse=false)
  } else if self.geometry.collapsed && self.config.collapse_threshold is Some(_) {
    compute_split_geometry(self.config, 0.0, allow_collapse=true)
  } else {
    match self.config.sized_pane {
      First =>
        compute_split_geometry(
          self.config,
          self.geometry.first_size,
          allow_collapse=false,
        )
      Second =>
        compute_split_geometry(
          self.config,
          self.saved_second_size,
          allow_collapse=false,
        )
    }
  }
  self.apply_geometry(next_geom, true)
}

///|
/// Programmatically sets the first pane size (respecting clamping and optional
/// collapse threshold). Returns the resulting effective first pane size.
pub fn SplitPane::set_first_size(
  self : SplitPane,
  size : Double,
  allow_collapse~ : Bool = false,
) -> Double {
  if self.disposed || !self.config.second_visible {
    return self.geometry.first_size
  }
  if !is_finite_double(size) {
    return self.geometry.first_size
  }
  let next_geom = match self.config.sized_pane {
    First => compute_split_geometry(self.config, size, allow_collapse~)
    Second => {
      let total = match self.config.direction {
        Horizontal => self.config.width
        Vertical => self.config.height
      }
      let eff_div = if self.config.divider_size > total {
        total
      } else {
        self.config.divider_size
      }
      let available = if total > eff_div { total - eff_div } else { 0.0 }
      let sec_target = if available > size { available - size } else { 0.0 }
      let g = compute_split_geometry(self.config, sec_target, allow_collapse~)
      if !g.collapsed {
        self.saved_second_size = g.second_size
      }
      g
    }
  }
  self.apply_geometry(next_geom, true)
  self.geometry.first_size
}

///|
/// Programmatically sets the second (tail) pane size (respecting clamping and
/// optional collapse threshold). When the second pane is hidden, updates the
/// saved restore size without showing it. Returns the resulting effective
/// second pane size.
pub fn SplitPane::set_second_size(
  self : SplitPane,
  size : Double,
  allow_collapse~ : Bool = false,
) -> Double {
  if self.disposed || !is_finite_double(size) {
    return self.geometry.second_size
  }
  if !self.config.second_visible {
    self.saved_second_size = sanitize_non_negative(size)
    return 0.0
  }
  let next_geom = match self.config.sized_pane {
    Second => {
      let g = compute_split_geometry(self.config, size, allow_collapse~)
      if !g.collapsed {
        self.saved_second_size = g.second_size
      }
      g
    }
    First => {
      let total = match self.config.direction {
        Horizontal => self.config.width
        Vertical => self.config.height
      }
      let eff_div = if self.config.divider_size > total {
        total
      } else {
        self.config.divider_size
      }
      let available = if total > eff_div { total - eff_div } else { 0.0 }
      let first_target = if available > size { available - size } else { 0.0 }
      compute_split_geometry(self.config, first_target, allow_collapse=false)
    }
  }
  self.apply_geometry(next_geom, true)
  self.geometry.second_size
}

///|
/// Resets the sized pane to `config.default_size` (uncollapsing if currently
/// collapsed) and returns the resulting first pane size.
pub fn SplitPane::reset_to_default(self : SplitPane) -> Double {
  if self.disposed || !self.config.second_visible {
    return self.geometry.first_size
  }
  let next_geom = compute_split_geometry(
    self.config,
    self.config.default_size,
    allow_collapse=false,
  )
  if self.config.sized_pane == Second {
    self.saved_second_size = next_geom.second_size
  }
  self.apply_geometry(next_geom, true)
  self.geometry.first_size
}

///|
/// Synchronizes pane clip rectangles with the currently committed pixel-aligned
/// scene rectangles so clips never diverge from pixel-snapped edges at
/// fractional scale factors (`1.5x`, etc.).
pub fn SplitPane::sync_clips(self : SplitPane) -> Unit {
  if self.disposed || !self.config.clip_panes {
    return
  }
  match self.scene.rect(self.pane_a_scene) {
    Some(r) =>
      ignore(
        self.scene.set_visual(
          self.pane_a_scene,
          make_pane_visual(true, r.width(), r.height()),
        ),
      )
    None => ()
  }
  match self.scene.rect(self.pane_b_scene) {
    Some(r) =>
      ignore(
        self.scene.set_visual(
          self.pane_b_scene,
          make_pane_visual(true, r.width(), r.height()),
        ),
      )
    None => ()
  }
}

///|
/// Runs `@layout.LayoutEngine::compute` rooted at `self.root_layout`, applies
/// layout patches to `self.scene`, and aligns pane clips.
pub fn SplitPane::sync_layout(
  self : SplitPane,
  measurer : &@layout.TextMeasurer,
  scale_factor~ : Double = 1.0,
) -> Int32 {
  if self.disposed {
    return 0
  }
  let result = self.layout.compute(
    self.root_layout,
    self.config.width,
    self.config.height,
    measurer,
    scale_factor~,
  )
  let applied = apply_layout_patches_to_scene(
    self.layout,
    self.scene,
    result.patches,
  )
  self.sync_clips()
  applied
}

///|
/// Runs `@layout.LayoutEngine::compute` from an enclosing `root` layout node
/// (useful for nested split panes), applies patches to `self.scene`, and aligns
/// pane clips.
pub fn SplitPane::sync_layout_from_root(
  self : SplitPane,
  root : @layout.LayoutNodeId,
  avail_width : Double,
  avail_height : Double,
  measurer : &@layout.TextMeasurer,
  scale_factor~ : Double = 1.0,
) -> Int32 {
  if self.disposed {
    return 0
  }
  let result = self.layout.compute(
    root,
    avail_width,
    avail_height,
    measurer,
    scale_factor~,
  )
  let applied = apply_layout_patches_to_scene(
    self.layout,
    self.scene,
    result.patches,
  )
  self.sync_clips()
  applied
}

///|
pub fn SplitPane::root_layout(self : SplitPane) -> @layout.LayoutNodeId {
  self.root_layout
}

///|
pub fn SplitPane::root_scene(self : SplitPane) -> @locus.SceneNodeId {
  self.root_scene
}

///|
pub fn SplitPane::pane_a_layout(self : SplitPane) -> @layout.LayoutNodeId {
  self.pane_a_layout
}

///|
pub fn SplitPane::pane_a_scene(self : SplitPane) -> @locus.SceneNodeId {
  self.pane_a_scene
}

///|
pub fn SplitPane::divider_layout(self : SplitPane) -> @layout.LayoutNodeId {
  self.divider_layout
}

///|
pub fn SplitPane::divider_scene(self : SplitPane) -> @locus.SceneNodeId {
  self.divider_scene
}

///|
pub fn SplitPane::pane_b_layout(self : SplitPane) -> @layout.LayoutNodeId {
  self.pane_b_layout
}

///|
pub fn SplitPane::pane_b_scene(self : SplitPane) -> @locus.SceneNodeId {
  self.pane_b_scene
}

///|
pub fn SplitPane::scope(self : SplitPane) -> @delta.OwnerScope {
  self.scope
}

///|
pub fn SplitPane::direction(self : SplitPane) -> SplitDirection {
  self.config.direction
}

///|
pub fn SplitPane::sized_pane(self : SplitPane) -> SplitSizedPane {
  self.config.sized_pane
}

///|
pub fn SplitPane::is_second_visible(self : SplitPane) -> Bool {
  self.config.second_visible
}

///|
pub fn SplitPane::divider_cursor(self : SplitPane) -> @wire.CursorKind {
  self.config.direction.divider_cursor()
}

///|
pub fn SplitPane::width(self : SplitPane) -> Double {
  self.config.width
}

///|
pub fn SplitPane::height(self : SplitPane) -> Double {
  self.config.height
}

///|
pub fn SplitPane::geometry(self : SplitPane) -> SplitPaneGeometry {
  self.geometry
}

///|
pub fn SplitPane::first_size(self : SplitPane) -> Double {
  self.first_size_atom.get()
}

///|
pub fn SplitPane::second_size(self : SplitPane) -> Double {
  self.geometry.second_size
}

///|
pub fn SplitPane::divider_size(self : SplitPane) -> Double {
  self.geometry.divider_size
}

///|
pub fn SplitPane::is_collapsed(self : SplitPane) -> Bool {
  self.collapsed_atom.get()
}

///|
/// Reactive width of `pane_a` (tracks changes when called inside an effect/autorun).
pub fn SplitPane::pane_a_width(self : SplitPane) -> Double {
  self.pane_a_width_atom.get()
}

///|
/// Reactive height of `pane_a` (tracks changes when called inside an effect/autorun).
pub fn SplitPane::pane_a_height(self : SplitPane) -> Double {
  self.pane_a_height_atom.get()
}

///|
/// Reactive width of `pane_b` (tracks changes when called inside an effect/autorun).
pub fn SplitPane::pane_b_width(self : SplitPane) -> Double {
  self.pane_b_width_atom.get()
}

///|
/// Reactive height of `pane_b` (tracks changes when called inside an effect/autorun).
pub fn SplitPane::pane_b_height(self : SplitPane) -> Double {
  self.pane_b_height_atom.get()
}

///|
pub fn SplitPane::is_dragging(self : SplitPane) -> Bool {
  self.verified_drag_pointer() is Some(_)
}

///|
/// Returns `true` when geometry changes are driven by an active user pointer
/// drag on the divider or a divider double-click reset, and `false` during
/// passive container resizes (`set_size` / `bind_container_size`) or
/// programmatic sizing (`set_first_size` / `set_second_size`).
pub fn SplitPane::is_user_resizing(self : SplitPane) -> Bool {
  if self.disposed {
    return false
  }
  self.is_dragging() || self.user_resetting_divider
}

///|
/// Returns whether `pane_a`'s scene root is currently visible (not collapsed).
pub fn SplitPane::is_pane_a_visible(self : SplitPane) -> Bool {
  self.pane_a_visible
}

///|
/// Returns whether `pane_b`'s scene root is currently visible (neither hidden
/// via `second_visible = false` nor collapsed).
pub fn SplitPane::is_pane_b_visible(self : SplitPane) -> Bool {
  self.pane_b_visible
}

///|
/// Registers or clears a scope-owned callback invoked when either pane's
/// effective visibility transitions (`false -> true` before `on_change`;
/// `true -> false` after `on_change`).
pub fn SplitPane::set_on_pane_visibility_change(
  self : SplitPane,
  cb : ((Bool, Bool) -> Unit)?,
) -> Unit {
  if self.disposed {
    self.on_pane_visibility_change.clear()
    return
  }
  match cb {
    Some(f) =>
      ignore(self.on_pane_visibility_change.set(pair => f(pair.0, pair.1)))
    None => self.on_pane_visibility_change.clear()
  }
}

///|
pub fn SplitPane::active_drag_pointer(self : SplitPane) -> Int32? {
  self.verified_drag_pointer()
}

///|
pub fn SplitPane::is_disposed(self : SplitPane) -> Bool {
  self.disposed
}

///|
/// Disposes this `SplitPane`, immediately releasing any active pointer capture
/// and tearing down all owned layout nodes, scene nodes, listeners, atoms, and
/// cursor registrations.
pub fn SplitPane::dispose(self : SplitPane) -> Unit {
  if !self.disposed {
    self.scope.dispose()
  }
}
