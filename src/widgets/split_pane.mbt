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
  divider_size : Double
  collapse_threshold : Double?
  clip_panes : Bool
  divider_color : @locus.Color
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
  divider_size~ : Double = 6.0,
  collapse_threshold~ : Double? = None,
  clip_panes~ : Bool = true,
  divider_color~ : @locus.Color = @locus.Color::from_rgb8(168, 174, 184),
) -> SplitPaneConfig {
  let clean_w = sanitize_non_negative(width)
  let clean_h = sanitize_non_negative(height)
  let clean_div = sanitize_non_negative(divider_size)
  let clean_min_first = sanitize_non_negative(min_first)
  let clean_min_second = sanitize_non_negative(min_second)
  let clean_max_first = match max_first {
    Some(m) => {
      let cm = sanitize_non_negative(m)
      Some(if cm < clean_min_first { clean_min_first } else { cm })
    }
    None => None
  }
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
    divider_size: clean_div,
    collapse_threshold: clean_collapse,
    clip_panes,
    divider_color,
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
/// - Otherwise clamps `first_size` to `[lo, hi]` respecting `min_first`,
///   `max_first`, and `min_second`.
pub fn compute_split_geometry(
  config : SplitPaneConfig,
  requested_size : Double,
  allow_collapse~ : Bool = true,
) -> SplitPaneGeometry {
  let (total, cross) = match config.direction {
    Horizontal => (config.width, config.height)
    Vertical => (config.height, config.width)
  }
  let eff_div = if config.divider_size > total {
    total
  } else {
    config.divider_size
  }
  let available = if total > eff_div { total - eff_div } else { 0.0 }
  let hi_by_second = if available > config.min_second {
    available - config.min_second
  } else {
    0.0
  }
  let hi = match config.max_first {
    Some(m) => if m < hi_by_second { m } else { hi_by_second }
    None => hi_by_second
  }
  let lo = if config.min_first > hi { hi } else { config.min_first }
  let req = if is_finite_double(requested_size) {
    requested_size
  } else {
    config.default_size
  }
  let (first_size, collapsed) = match
    (allow_collapse, config.collapse_threshold) {
    (true, Some(thresh)) if thresh > 0.0 && req < thresh => (0.0, true)
    _ => (clamp_double(req, lo, hi), false)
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
  priv mut active_drag_pointer : Int32?
  priv mut drag_start_axis : Double
  priv mut drag_start_size : Double
  priv mut theme_effect : @delta.EffectHandle?
  priv mut disposed : Bool
  priv on_change : @delta.ScopedCallback[SplitPaneGeometry, Unit]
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
fn make_pane_style(w : Double, h : Double) -> @layout.BoxStyle {
  @layout.flex_column()
  .with_align_items(@layout.AlignItems::FlexStart)
  .with_size(@layout.px(w), @layout.px(h))
  .with_flex_shrink(0.0)
}

///|
fn make_divider_style(w : Double, h : Double) -> @layout.BoxStyle {
  @layout.block_style()
  .with_size(@layout.px(w), @layout.px(h))
  .with_flex_shrink(0.0)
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
  let changed = geom != self.geometry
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
  ignore(
    self.layout.set_style(
      self.divider_layout,
      make_divider_style(geom.divider_rect.width(), geom.divider_rect.height()),
    ),
  )
  ignore(
    self.layout.set_style(
      self.pane_b_layout,
      make_pane_style(geom.second_rect.width(), geom.second_rect.height()),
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
  if notify && changed {
    ignore(self.on_change.call(geom))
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
    scope~,
  )
  let divider_scene = scene.create_node(
    visual=@locus.NodeVisual::from_box(
      @locus.BoxVisual::solid(config.divider_color),
    ),
    rect=initial_geom.divider_rect,
    scope~,
  )
  let pane_b_scene = scene.create_node(
    visual=make_pane_visual(
      config.clip_panes,
      initial_geom.second_rect.width(),
      initial_geom.second_rect.height(),
    ),
    rect=initial_geom.second_rect,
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
    ),
    user_tag=divider_scene.to_u64(),
    owner=scope,
  )
  let pane_b_layout = layout.create_node(
    style=make_pane_style(
      initial_geom.second_rect.width(),
      initial_geom.second_rect.height(),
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
    active_drag_pointer: None,
    drag_start_axis: 0.0,
    drag_start_size: initial_geom.first_size,
    theme_effect: None,
    disposed: false,
    on_change: on_change_slot,
  }

  // Register pointer listeners on the divider bar.
  ignore(
    router.on(
      divider_scene,
      Down,
      ctx => {
        if split.disposed {
          return
        }
        let ev = ctx.event()
        if ev.button() != @locus.MouseButton::Left {
          return
        }
        ctx.stop_propagation()
        if ev.click_count() >= 2 {
          ignore(split.release_drag_capture())
          ignore(split.reset_to_default())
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
        split.drag_start_size = split.geometry.first_size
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
        if split.disposed {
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
            let candidate = split.drag_start_size + delta
            let next_geom = compute_split_geometry(
              split.config,
              candidate,
              allow_collapse=true,
            )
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
    match split.theme_effect {
      Some(eff) => {
        eff.dispose()
        split.theme_effect = None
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
/// `OwnerScope` and automatically cleans up on disposal.
pub fn SplitPane::bind_container_size(
  self : SplitPane,
  get_size : () -> (Double, Double),
) -> Unit {
  if self.disposed {
    return
  }
  self.scope.with_scope(() => {
    ignore(
      @delta.autorun(self.rt, () => {
        let (w, h) = get_size()
        self.set_size(w, h)
      }),
    )
  })
}

///|
/// Updates the container dimensions `(width, height)`, preserving collapsed
/// state if currently collapsed or clamping the first pane into the new bounds.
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
  let next_geom = if self.geometry.collapsed &&
    self.config.collapse_threshold is Some(_) {
    compute_split_geometry(self.config, 0.0, allow_collapse=true)
  } else {
    compute_split_geometry(
      self.config,
      self.geometry.first_size,
      allow_collapse=false,
    )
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
  if self.disposed {
    return self.geometry.first_size
  }
  if !is_finite_double(size) {
    return self.geometry.first_size
  }
  let next_geom = compute_split_geometry(self.config, size, allow_collapse~)
  self.apply_geometry(next_geom, true)
  self.geometry.first_size
}

///|
/// Resets the first pane to `config.default_size` (uncollapsing if currently
/// collapsed) and returns the resulting size.
pub fn SplitPane::reset_to_default(self : SplitPane) -> Double {
  if self.disposed {
    return self.geometry.first_size
  }
  let next_geom = compute_split_geometry(
    self.config,
    self.config.default_size,
    allow_collapse=false,
  )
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
