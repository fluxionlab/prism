///|
/// State-machine phase of a deterministic-clock `Tooltip`.
#derive(Eq, Debug)
pub(all) enum TooltipPhase {
  Hidden
  PendingOpen(deadline_ms~ : Int64)
  Open
}

///|
/// Reason why a pending or open `Tooltip` was cancelled/closed.
#derive(Eq, Hash, Debug)
pub(all) enum TooltipCancelReason {
  PointerLeave
  PointerDown
  PointerCancel
  TriggerDisposed
  Programmatic
  Reentered
  Disposed
}

///|
/// Configuration for `Tooltip`. All numeric values are sanitized on
/// construction so no `NaN`, infinite, or negative dimensions/delays are stored.
#derive(Eq, Debug)
pub struct TooltipConfig {
  delay_ms : Int64
  width : Double
  height : Double
  placement : OverlayPlacement
  offset : Double
  padding : Double
  content_padding_x : Double
  content_padding_y : Double
  background_color : @locus.Color
  border_color : @locus.Color?
  corner_radius : Double
  shadows : Array[@locus.BoxShadow]
  text_style : @layout.TextStyle
  text_color : @locus.Color
  auto_size : Bool
  max_width : Double?
  max_height : Double?
}

///|
/// Constructs a sanitized `TooltipConfig`.
pub fn TooltipConfig::new(
  delay_ms~ : Int64 = 500L,
  width~ : Double = 160.0,
  height~ : Double = 28.0,
  placement~ : OverlayPlacement = TopCenter,
  offset~ : Double = 6.0,
  padding~ : Double = 4.0,
  content_padding_x~ : Double = 8.0,
  content_padding_y~ : Double = 4.0,
  background_color~ : @locus.Color = @locus.Color::from_rgb8(34, 38, 46),
  border_color~ : @locus.Color? = Some(@locus.Color::from_rgb8(64, 70, 82)),
  corner_radius~ : Double = 4.0,
  shadows~ : Array[@locus.BoxShadow] = [],
  text_style? : @layout.TextStyle,
  text_color~ : @locus.Color = @locus.Color::from_rgb8(248, 250, 252),
  auto_size~ : Bool = false,
  max_width~ : Double? = None,
  max_height~ : Double? = None,
) -> TooltipConfig {
  let resolved_text_style = match text_style {
    Some(ts) => ts
    None =>
      if auto_size {
        @layout.TextStyle::new(font_size=12.0, wrap=@layout.TextWrap::Wrap)
      } else {
        @layout.TextStyle::new(font_size=12.0, wrap=@layout.TextWrap::NoWrap)
      }
  }
  {
    delay_ms: if delay_ms < 0L {
      0L
    } else {
      delay_ms
    },
    width: sanitize_non_negative(width),
    height: sanitize_non_negative(height),
    placement,
    offset: sanitize_non_negative(offset),
    padding: sanitize_non_negative(padding),
    content_padding_x: sanitize_non_negative(content_padding_x),
    content_padding_y: sanitize_non_negative(content_padding_y),
    background_color,
    border_color,
    corner_radius: sanitize_non_negative(corner_radius),
    shadows,
    text_style: resolved_text_style,
    text_color,
    auto_size,
    max_width: sanitize_optional_positive_bound(max_width),
    max_height: sanitize_optional_positive_bound(max_height),
  }
}

///|
/// Runtime theme colors for `Tooltip`.
#derive(Eq, Debug)
pub(all) struct TooltipThemeColors {
  background_color : @locus.Color
  border_color : @locus.Color?
  text_color : @locus.Color
}

///|
pub fn TooltipThemeColors::new(
  background_color~ : @locus.Color = @locus.Color::from_rgb8(34, 38, 46),
  border_color~ : @locus.Color? = Some(@locus.Color::from_rgb8(64, 70, 82)),
  text_color~ : @locus.Color = @locus.Color::from_rgb8(248, 250, 252),
) -> TooltipThemeColors {
  { background_color, border_color, text_color }
}

///|
pub fn TooltipThemeColors::from_config(
  config : TooltipConfig,
) -> TooltipThemeColors {
  {
    background_color: config.background_color,
    border_color: config.border_color,
    text_color: config.text_color,
  }
}

///|
/// Deterministic counters for `Tooltip` transitions.
#derive(Eq, Debug)
pub(all) struct TooltipStats {
  pending_count : Int32
  open_count : Int32
  cancel_count : Int32
  close_count : Int32
}

///|
priv struct TooltipSession {
  trigger_node : @locus.SceneNodeId
  pointer_id : Int32
  text : String
  mut size : @locus.Size
  placement : OverlayPlacement
  mut open_scope : @delta.OwnerScope?
  mut popup_scene : @locus.SceneNodeId?
  mut text_scene : @locus.SceneNodeId?
  mut popup_layout : @layout.LayoutNodeId?
  mut rect : @locus.Rect?
  mut resolved_placement : OverlayPlacement?
  mut last_placement_result : OverlayPlacementResult?
  mut last_measured_size : @locus.Size?
  mut last_anchor : @locus.Rect?
  mut last_viewport : @locus.Rect?
  mut tightened_max_w : Double?
  mut tightened_max_h : Double?
  mut auto_size_constrained : Bool
  mut auto_size_dirty : Bool
}

///|
/// Deterministic-clock hover tooltip state machine (`Hidden` / `PendingOpen` /
/// `Open`) mounted inside an `OverlayLayer`.
///
/// The rendered tooltip node always uses `PointerEvents::None` so it never
/// steals hover from its trigger. Time advances exclusively via caller-injected
/// timestamps (`tick(now_ms)` / `set_time_ms(now_ms)` / optional `clock`),
/// guaranteeing 100% deterministic behavior across `native`, `js`, and
/// `wasm-gc`.
pub struct Tooltip {
  priv layer : OverlayLayer
  priv scope : @delta.OwnerScope
  priv mut config : TooltipConfig
  priv clock : @delta.ScopedCell[() -> Int64]
  priv on_open : @delta.ScopedCell[
    (String, @locus.Rect, OverlayPlacement) -> Unit,
  ]
  priv on_close : @delta.ScopedCallback[TooltipCancelReason, Unit]
  priv mut now_ms : Int64
  priv mut uses_layer_clock : Bool
  priv mut phase : TooltipPhase
  priv mut session : TooltipSession?
  priv mut theme_effect : @delta.EffectHandle?
  priv binding_disposers : Map[Int32, () -> Unit]
  priv mut next_binding_id : Int32
  priv mut pending_count : Int32
  priv mut open_count : Int32
  priv mut cancel_count : Int32
  priv mut close_count : Int32
  priv mut disposed : Bool
}

///|
/// Creates a `Tooltip` bound to `layer` in a child `@delta.OwnerScope` of
/// `owner`.
///
/// Returns `Err(WidgetError::ParentScopeDisposed)` with zero leaks if `layer`
/// or `owner` is already disposed or disposing.
pub fn Tooltip::try_new(
  layer : OverlayLayer,
  owner~ : @delta.OwnerScope,
  config~ : TooltipConfig = TooltipConfig::new(),
  initial_time_ms~ : Int64 = 0L,
  clock~ : (() -> Int64)? = None,
  on_open~ : ((String, @locus.Rect, OverlayPlacement) -> Unit)? = None,
  on_close~ : ((TooltipCancelReason) -> Unit)? = None,
) -> Result[Tooltip, WidgetError] {
  if layer.is_disposed() {
    return Err(ParentScopeDisposed)
  }
  let tip_scope = match layer.rt.try_create_child_scope(owner~) {
    Some(s) => s
    None => return Err(ParentScopeDisposed)
  }
  let uses_layer_clock = clock is None && initial_time_ms == 0L
  let start_ms = match clock {
    Some(f) => f()
    None =>
      if uses_layer_clock && layer.clock_driven {
        layer.clock_ms
      } else {
        initial_time_ms
      }
  }
  let clock_slot = match clock {
    Some(cb) => @delta.ScopedCell::new(layer.rt, cb, owner=tip_scope)
    None => @delta.ScopedCell::empty(layer.rt, owner=tip_scope)
  }
  let on_open_slot = match on_open {
    Some(cb) => @delta.ScopedCell::new(layer.rt, cb, owner=tip_scope)
    None => @delta.ScopedCell::empty(layer.rt, owner=tip_scope)
  }
  let on_close_slot = match on_close {
    Some(cb) => @delta.ScopedCallback::new(layer.rt, cb, owner=tip_scope)
    None => @delta.ScopedCallback::empty(layer.rt, owner=tip_scope)
  }
  let tip : Tooltip = {
    layer,
    scope: tip_scope,
    config,
    clock: clock_slot,
    on_open: on_open_slot,
    on_close: on_close_slot,
    now_ms: start_ms,
    uses_layer_clock,
    phase: Hidden,
    session: None,
    theme_effect: None,
    binding_disposers: Map([]),
    next_binding_id: 1,
    pending_count: 0,
    open_count: 0,
    cancel_count: 0,
    close_count: 0,
    disposed: false,
  }
  let reg_id = layer.register_child(() => tip.dispose())
  let timer_reg_id = layer.register_tooltip_timer(
    t => {
      let prev_phase = tip.phase
      let prev_open = tip.open_count
      let prev_close = tip.close_count
      let prev_cancel = tip.cancel_count
      let next_phase = tip.tick(t)
      next_phase != prev_phase ||
      tip.open_count != prev_open ||
      tip.close_count != prev_close ||
      tip.cancel_count != prev_cancel
    },
    () => tip.is_pending(),
  )
  tip_scope.on_cleanup(() => {
    tip.disposed = true
    match tip.theme_effect {
      Some(eff) => {
        eff.dispose()
        tip.theme_effect = None
      }
      None => ()
    }
    layer.unregister_child(reg_id)
    layer.unregister_tooltip_timer(timer_reg_id)
    let bdisposers : Array[() -> Unit] = []
    tip.binding_disposers.each((_, f) => bdisposers.push(f))
    tip.binding_disposers.clear()
    for i = 0; i < bdisposers.length(); i = i + 1 {
      bdisposers[i]()
    }
    ignore(tip.cancel_internal(Disposed, true))
  })
  Ok(tip)
}

///|
fn Tooltip::read_now_ms(self : Tooltip) -> Int64 {
  match self.clock.get() {
    Some(f) => {
      let t = f()
      self.now_ms = t
      t
    }
    None =>
      if self.uses_layer_clock && self.layer.clock_driven {
        let t = self.layer.clock_ms
        self.now_ms = t
        t
      } else {
        self.now_ms
      }
  }
}

///|
fn Tooltip::cancel_internal(
  self : Tooltip,
  reason : TooltipCancelReason,
  from_dispose : Bool,
) -> Bool {
  let prev_phase = self.phase
  let prev_session = self.session
  if prev_phase == Hidden && prev_session is None {
    return false
  }
  self.phase = Hidden
  self.session = None
  match prev_phase {
    PendingOpen(..) => self.cancel_count = self.cancel_count + 1
    Open => self.close_count = self.close_count + 1
    Hidden => ()
  }
  match prev_session {
    Some(s) =>
      match s.open_scope {
        Some(os) => os.dispose()
        None => ()
      }
    None => ()
  }
  if !from_dispose {
    ignore(self.on_close.call(reason))
  }
  true
}

///|
/// Single authoritative check for whether a tooltip trigger node is still live
/// in `scene` and effectively visible (attached to `root()` with every ancestor
/// visible).
fn Tooltip::is_trigger_live_and_visible(
  self : Tooltip,
  trigger_node : @locus.SceneNodeId,
) -> Bool {
  self.layer.scene.contains(trigger_node) &&
  self.layer.scene.is_effectively_visible(trigger_node)
}

///|
fn build_tooltip_popup_layout_style(
  size : @locus.Size,
  cfg : TooltipConfig,
) -> @layout.BoxStyle {
  @layout.flex_row()
  .with_position(@layout.Position::Absolute)
  .with_inset(
    @layout.DimensionEdges::new(
      @layout.px(0.0),
      @layout.auto_dim(),
      @layout.auto_dim(),
      @layout.px(0.0),
    ),
  )
  .with_size(@layout.px(size.width()), @layout.px(size.height()))
  .with_align_items(@layout.AlignItems::Center)
  .with_padding(
    @layout.edges_xy(cfg.content_padding_x, cfg.content_padding_y),
  )
}

///|
fn build_tooltip_popup_layout_style_auto(
  max_w : Double,
  max_h : Double,
  cfg : TooltipConfig,
) -> @layout.BoxStyle {
  @layout.flex_row()
  .with_position(@layout.Position::Absolute)
  .with_inset(
    @layout.DimensionEdges::new(
      @layout.px(0.0),
      @layout.auto_dim(),
      @layout.auto_dim(),
      @layout.px(0.0),
    ),
  )
  .with_width(@layout.auto_dim())
  .with_height(@layout.auto_dim())
  .with_max_width(@layout.px(max_w))
  .with_max_height(@layout.px(max_h))
  .with_align_items(@layout.AlignItems::Center)
  .with_padding(
    @layout.edges_xy(cfg.content_padding_x, cfg.content_padding_y),
  )
}

///|
fn Tooltip::relax_auto_size_bounds(
  self : Tooltip,
  sess : TooltipSession,
  viewport : @locus.Rect,
) -> Unit {
  match (self.layer.layout, sess.popup_layout) {
    (Some(eng), Some(pl)) if eng.is_alive(pl) => {
      let (mw, mh) = compute_auto_size_max_bounds(
        viewport,
        self.config.padding,
        self.config.max_width,
        self.config.max_height,
      )
      let relaxed = build_tooltip_popup_layout_style_auto(mw, mh, self.config)
      if eng.style(pl) != Some(relaxed) {
        ignore(eng.set_style(pl, relaxed))
      }
    }
    _ => ()
  }
  sess.tightened_max_w = None
  sess.tightened_max_h = None
  sess.auto_size_constrained = false
}

///|
fn Tooltip::prepare_auto_size_before_layout(self : Tooltip) -> Unit {
  if self.is_disposed() ||
    self.layer.is_disposed() ||
    !self.config.auto_size ||
    self.phase != Open {
    return
  }
  let sess = match self.session {
    Some(s) => s
    None => return
  }
  let pl = match sess.popup_layout {
    Some(n) => n
    None => return
  }
  let eng = match self.layer.layout {
    Some(e) if e.is_alive(pl) => e
    _ => return
  }
  let layout_dirty = eng.is_dirty(pl)
  if sess.auto_size_constrained && (sess.auto_size_dirty || layout_dirty) {
    self.relax_auto_size_bounds(sess, self.layer.viewport)
    sess.auto_size_dirty = true
  } else if layout_dirty {
    sess.auto_size_dirty = true
  }
}

///|
fn Tooltip::reconcile_auto_size_from_layout(self : Tooltip) -> Bool {
  if self.is_disposed() ||
    self.layer.is_disposed() ||
    !self.config.auto_size ||
    self.phase != Open {
    return false
  }
  let sess = match self.session {
    Some(s) => s
    None => return false
  }
  let pl = match sess.popup_layout {
    Some(n) => n
    None => return false
  }
  let popup_scene = match sess.popup_scene {
    Some(n) => n
    None => return false
  }
  let eng = match self.layer.layout {
    Some(e) if e.is_alive(pl) => e
    _ => return false
  }
  let frame = match eng.committed_frame(pl) {
    Some(f) => f
    None => return false
  }
  let anchor = match anchor_world_rect(self.layer.scene, sess.trigger_node) {
    Some(r) => r
    None => return false
  }
  let measured_size = @locus.Size::new(
    sanitize_non_negative(frame.rect().width()),
    sanitize_non_negative(frame.rect().height()),
  )
  let vp = self.layer.viewport
  if !sess.auto_size_dirty &&
    sess.last_measured_size == Some(measured_size) &&
    sess.last_anchor == Some(anchor) &&
    sess.last_viewport == Some(vp) {
    return false
  }
  let cfg = self.config
  let placed = solve_overlay_layout_with_headless(
    anchor.x(),
    anchor.y(),
    anchor.width(),
    anchor.height(),
    measured_size,
    vp,
    sess.placement,
    cfg.offset,
    cfg.padding,
  )
  let prev_size = sess.size
  sess.size = placed.rect.size()
  sess.rect = Some(placed.rect)
  sess.resolved_placement = Some(placed.resolved_placement)
  sess.last_placement_result = Some(placed)
  sess.last_measured_size = Some(measured_size)
  sess.last_anchor = Some(anchor)
  sess.last_viewport = Some(vp)
  sess.auto_size_dirty = false
  let local_rect = self.layer.world_rect_to_layer_local(placed.rect)
  if self.layer.scene.contains(popup_scene) {
    let cur_rect = self.layer.scene.rect(popup_scene)
    if cur_rect != Some(local_rect) {
      ignore(self.layer.scene.set_rect(popup_scene, local_rect))
    }
    if cur_rect.map(r => r.size()) != Some(local_rect.size()) ||
      prev_size != placed.rect.size() {
      let clip = @locus.ClipShape::rect(
        @locus.Rect::from_origin_size(@locus.Vec2::zero(), local_rect.size()),
      )
      ignore(
        self.layer.scene.set_visual(
          popup_scene,
          build_panel_visual(
            cfg.background_color,
            cfg.border_color,
            cfg.corner_radius,
            @locus.PointerEvents::None,
            shadows=cfg.shadows,
          ).with_clip(clip),
        ),
      )
    }
  }
  let tighten_w = placed.rect.width() + 1.0e-6 < measured_size.width()
  let tighten_h = placed.rect.height() + 1.0e-6 < measured_size.height()
  if tighten_w || tighten_h {
    let (loose_w, loose_h) = compute_auto_size_max_bounds(
      vp,
      cfg.padding,
      cfg.max_width,
      cfg.max_height,
    )
    let next_tight_w = if tighten_w {
      Some(local_rect.width())
    } else {
      sess.tightened_max_w
    }
    let next_tight_h = if tighten_h {
      Some(local_rect.height())
    } else {
      sess.tightened_max_h
    }
    let next_max_w = match next_tight_w {
      Some(w) => if w < loose_w { w } else { loose_w }
      None => loose_w
    }
    let next_max_h = match next_tight_h {
      Some(h) => if h < loose_h { h } else { loose_h }
      None => loose_h
    }
    sess.tightened_max_w = next_tight_w
    sess.tightened_max_h = next_tight_h
    sess.auto_size_constrained = next_tight_w is Some(_) ||
      next_tight_h is Some(_)
    let next_style = build_tooltip_popup_layout_style_auto(
      next_max_w, next_max_h, cfg,
    )
    if eng.style(pl) != Some(next_style) {
      ignore(eng.set_style(pl, next_style))
      true
    } else {
      eng.is_dirty(pl)
    }
  } else {
    false
  }
}

///|
fn Tooltip::mount_open_popup(self : Tooltip, sess : TooltipSession) -> Bool {
  if self.is_disposed() || self.layer.is_disposed() {
    return false
  }
  if !self.is_trigger_live_and_visible(sess.trigger_node) {
    return false
  }
  let anchor = match anchor_world_rect(self.layer.scene, sess.trigger_node) {
    Some(r) => r
    None => return false
  }
  let open_scope = match
    self.layer.rt.try_create_child_scope(owner=self.scope) {
    Some(s) => s
    None => return false
  }
  let cfg = self.config
  let placed = compute_overlay_placement(
    anchor,
    sess.size,
    self.layer.viewport,
    placement=sess.placement,
    offset=cfg.offset,
    padding=cfg.padding,
  )
  let z = self.layer.alloc_z_single()
  let popup_local_rect = self.layer.world_rect_to_layer_local(placed.rect)
  let clip = @locus.ClipShape::rect(
    @locus.Rect::from_origin_size(@locus.Vec2::zero(), popup_local_rect.size()),
  )
  let popup_scene = self.layer.scene.create_node(
    visual=build_panel_visual(
      cfg.background_color,
      cfg.border_color,
      cfg.corner_radius,
      @locus.PointerEvents::None,
      shadows=cfg.shadows,
    ).with_clip(clip),
    rect=popup_local_rect,
    z_index=z,
    scope=open_scope,
  )
  ignore(self.layer.scene.append_child(self.layer.root_scene, popup_scene))

  let mut text_scene_opt : @locus.SceneNodeId? = None
  let mut popup_layout_opt : @layout.LayoutNodeId? = None
  match (self.layer.layout, self.layer.root_layout) {
    (Some(eng), Some(rl)) if eng.is_alive(rl) => {
      let popup_style = if cfg.auto_size {
        let (mw, mh) = compute_auto_size_max_bounds(
          self.layer.viewport,
          cfg.padding,
          cfg.max_width,
          cfg.max_height,
        )
        build_tooltip_popup_layout_style_auto(mw, mh, cfg)
      } else {
        build_tooltip_popup_layout_style(popup_local_rect.size(), cfg)
      }
      let popup_layout = eng.create_node(
        style=popup_style,
        user_tag=0UL,
        owner=open_scope,
      )
      ignore(eng.append_child(rl, popup_layout))
      popup_layout_opt = Some(popup_layout)
      if !sess.text.is_empty() {
        let text_scene = self.layer.scene.create_node(
          visual=@locus.NodeVisual::from_text_run(
            @locus.TextRunVisual::new(cfg.text_color),
            pointer_events=@locus.PointerEvents::None,
          ),
          scope=open_scope,
        )
        ignore(self.layer.scene.append_child(popup_scene, text_scene))
        let text_box_style = if cfg.auto_size {
          @layout.block_style()
          .with_flex_shrink(1.0)
          .with_min_width(@layout.px(0.0))
        } else {
          @layout.block_style()
          .with_flex_grow(1.0)
          .with_flex_shrink(1.0)
          .with_min_width(@layout.px(0.0))
        }
        let text_layout = eng.create_text_node(
          sess.text,
          text_style=cfg.text_style,
          style=text_box_style,
          user_tag=text_scene.to_u64(),
          owner=open_scope,
        )
        ignore(eng.append_child(popup_layout, text_layout))
        self.layer.track_text_node(text_layout, open_scope)
        text_scene_opt = Some(text_scene)
      }
    }
    _ => ()
  }

  sess.open_scope = Some(open_scope)
  sess.popup_scene = Some(popup_scene)
  sess.text_scene = text_scene_opt
  sess.popup_layout = popup_layout_opt
  sess.rect = Some(placed.rect)
  sess.resolved_placement = Some(placed.resolved_placement)
  sess.last_placement_result = Some(placed)
  sess.last_measured_size = None
  sess.last_anchor = None
  sess.last_viewport = None
  sess.tightened_max_w = None
  sess.tightened_max_h = None
  sess.auto_size_constrained = false
  sess.auto_size_dirty = cfg.auto_size && popup_layout_opt is Some(_)
  self.phase = Open
  self.open_count = self.open_count + 1

  if cfg.auto_size && popup_layout_opt is Some(_) {
    let auto_reg_id = self.layer.register_auto_size_hook(
      () => self.prepare_auto_size_before_layout(),
      () => self.reconcile_auto_size_from_layout(),
      () =>
        match self.session {
          Some(s) if self.phase == Open =>
            if s.auto_size_dirty {
              true
            } else {
              match (self.layer.layout, s.popup_layout) {
                (Some(eng), Some(pl_id)) => eng.is_dirty(pl_id)
                _ => false
              }
            }
          _ => false
        },
    )
    let vp_reg_id = self.layer.register_viewport_listener(new_vp => {
      match self.session {
        Some(s) => {
          self.relax_auto_size_bounds(s, new_vp)
          s.auto_size_dirty = true
        }
        None => ()
      }
    })
    open_scope.on_cleanup(() => {
      self.layer.unregister_auto_size_hook(auto_reg_id)
      self.layer.unregister_viewport_listener(vp_reg_id)
    })
  }

  match self.on_open.get() {
    Some(cb) => cb(sess.text, placed.rect, placed.resolved_placement)
    None => ()
  }
  true
}

///|
fn Tooltip::begin_hover(
  self : Tooltip,
  trigger_node : @locus.SceneNodeId,
  pointer_id : Int32,
  text : String,
  size : @locus.Size,
  placement : OverlayPlacement,
  now_ms : Int64,
) -> TooltipPhase {
  self.now_ms = now_ms
  if self.is_disposed() || self.layer.is_disposed() {
    return Hidden
  }
  if !self.is_trigger_live_and_visible(trigger_node) {
    return self.phase
  }
  match self.session {
    Some(existing) =>
      if existing.trigger_node == trigger_node {
        return self.phase
      } else {
        ignore(self.cancel_internal(Reentered, false))
        if self.is_disposed() || self.layer.is_disposed() {
          return Hidden
        }
      }
    None => ()
  }
  let clean_size = @locus.Size::new(
    sanitize_non_negative(size.width()),
    sanitize_non_negative(size.height()),
  )
  let sess : TooltipSession = {
    trigger_node,
    pointer_id,
    text,
    size: clean_size,
    placement,
    open_scope: None,
    popup_scene: None,
    text_scene: None,
    popup_layout: None,
    rect: None,
    resolved_placement: None,
    last_placement_result: None,
    last_measured_size: None,
    last_anchor: None,
    last_viewport: None,
    tightened_max_w: None,
    tightened_max_h: None,
    auto_size_constrained: false,
    auto_size_dirty: false,
  }
  self.session = Some(sess)
  if self.config.delay_ms <= 0L {
    if !self.mount_open_popup(sess) {
      self.session = None
      self.phase = Hidden
    }
  } else {
    self.phase = PendingOpen(deadline_ms=now_ms + self.config.delay_ms)
    self.pending_count = self.pending_count + 1
  }
  self.phase
}

///|
/// Updates the internal deterministic clock without stepping open transitions.
pub fn Tooltip::set_time_ms(self : Tooltip, now_ms : Int64) -> Unit {
  self.uses_layer_clock = false
  self.now_ms = now_ms
}

///|
/// Advances the deterministic tooltip clock to `now_ms`.
///
/// - In `PendingOpen(deadline_ms~)`: opens once `now_ms >= deadline_ms` if the
///   trigger is still live & effectively visible, or cancels with
///   `TriggerDisposed` if the trigger disappeared.
/// - In `Open`: verifies the trigger is still live & effectively visible,
///   closing cleanly if it disappeared.
pub fn Tooltip::tick(self : Tooltip, now_ms : Int64) -> TooltipPhase {
  self.now_ms = now_ms
  if self.is_disposed() || self.layer.is_disposed() {
    return Hidden
  }
  match self.phase {
    Hidden => Hidden
    PendingOpen(deadline_ms~) =>
      match self.session {
        None => {
          self.phase = Hidden
          Hidden
        }
        Some(sess) =>
          if !self.is_trigger_live_and_visible(sess.trigger_node) {
            ignore(self.cancel_internal(TriggerDisposed, false))
            Hidden
          } else if now_ms >= deadline_ms {
            if !self.mount_open_popup(sess) {
              ignore(self.cancel_internal(TriggerDisposed, false))
              Hidden
            } else {
              self.phase
            }
          } else {
            self.phase
          }
      }
    Open =>
      match self.session {
        None => {
          self.phase = Hidden
          Hidden
        }
        Some(sess) =>
          if !self.is_trigger_live_and_visible(sess.trigger_node) {
            ignore(self.cancel_internal(TriggerDisposed, false))
            Hidden
          } else {
            Open
          }
      }
  }
}

///|
/// Manually triggers a hover-enter transition on `trigger_node` at `now_ms`.
pub fn Tooltip::notify_enter(
  self : Tooltip,
  trigger_node : @locus.SceneNodeId,
  text~ : String,
  now_ms~ : Int64,
  pointer_id~ : Int32 = 0,
  size? : @locus.Size,
  placement? : OverlayPlacement,
) -> TooltipPhase {
  let eff_size = size.unwrap_or(
    @locus.Size::new(self.config.width, self.config.height),
  )
  let eff_placement = placement.unwrap_or(self.config.placement)
  self.begin_hover(
    trigger_node, pointer_id, text, eff_size, eff_placement, now_ms,
  )
}

///|
/// Binds hover (`Enter`/`Leave`), `Down`, and `Cancel` listeners on
/// `trigger_node` to drive this tooltip state machine.
///
/// When an external `scope` (e.g. the trigger's own `OwnerScope`) is provided,
/// disposing either `scope` or `self` cleanly removes all listeners and cancels
/// any active/pending tooltip targeting `trigger_node` with zero leaks.
pub fn Tooltip::bind_trigger(
  self : Tooltip,
  trigger_node : @locus.SceneNodeId,
  text~ : String,
  size? : @locus.Size,
  placement? : OverlayPlacement,
  scope? : @delta.OwnerScope,
) -> Bool {
  if self.is_disposed() || self.layer.is_disposed() || !trigger_node.is_valid() {
    return false
  }
  let eff_size = size.unwrap_or(
    @locus.Size::new(self.config.width, self.config.height),
  )
  let eff_placement = placement.unwrap_or(self.config.placement)
  let owner = scope.unwrap_or(self.scope)
  let binding_scope = match self.layer.rt.try_create_child_scope(owner~) {
    Some(s) => s
    None => return false
  }
  let bid = self.next_binding_id
  self.next_binding_id = bid + 1
  if scope is Some(_) {
    self.binding_disposers.set(bid, () => binding_scope.dispose())
  }
  binding_scope.on_cleanup(() => {
    self.binding_disposers.remove(bid)
    if !self.disposed {
      match self.session {
        Some(sess) if sess.trigger_node == trigger_node =>
          ignore(self.cancel_internal(TriggerDisposed, false))
        _ => ()
      }
    }
  })

  ignore(
    self.layer.router.on(
      trigger_node,
      @locus.PointerEventKind::Enter,
      ctx => {
        let t = self.read_now_ms()
        ignore(
          self.begin_hover(
            trigger_node,
            ctx.event().pointer_id(),
            text,
            eff_size,
            eff_placement,
            t,
          ),
        )
      },
      scope=binding_scope,
    ),
  )
  ignore(
    self.layer.router.on(
      trigger_node,
      @locus.PointerEventKind::Leave,
      ctx => {
        match self.session {
          Some(sess) if sess.trigger_node == trigger_node &&
            sess.pointer_id == ctx.event().pointer_id() =>
            ignore(self.cancel_internal(PointerLeave, false))
          _ => ()
        }
      },
      scope=binding_scope,
    ),
  )
  ignore(
    self.layer.router.on(
      trigger_node,
      @locus.PointerEventKind::Down,
      _ => {
        match self.session {
          Some(sess) if sess.trigger_node == trigger_node =>
            ignore(self.cancel_internal(PointerDown, false))
          _ => ()
        }
      },
      scope=binding_scope,
    ),
  )
  ignore(
    self.layer.router.on(
      trigger_node,
      @locus.PointerEventKind::Cancel,
      ctx => {
        match self.session {
          Some(sess) if sess.trigger_node == trigger_node &&
            sess.pointer_id == ctx.event().pointer_id() =>
            ignore(self.cancel_internal(PointerCancel, false))
          _ => ()
        }
      },
      scope=binding_scope,
    ),
  )
  true
}

///|
/// Repositions the currently open tooltip against its trigger's live world
/// bounding box.
pub fn Tooltip::reposition(self : Tooltip) -> OverlayPlacementResult? {
  if self.is_disposed() || self.layer.is_disposed() {
    return None
  }
  let sess = match self.session {
    None => return None
    Some(s) => s
  }
  if !self.is_trigger_live_and_visible(sess.trigger_node) {
    ignore(self.cancel_internal(TriggerDisposed, false))
    return None
  }
  if self.phase != Open {
    return None
  }
  let popup_scene = match sess.popup_scene {
    None => return None
    Some(p) => p
  }
  let anchor = match anchor_world_rect(self.layer.scene, sess.trigger_node) {
    Some(r) => r
    None => {
      ignore(self.cancel_internal(TriggerDisposed, false))
      return None
    }
  }
  let placed = compute_overlay_placement(
    anchor,
    sess.size,
    self.layer.viewport,
    placement=sess.placement,
    offset=self.config.offset,
    padding=self.config.padding,
  )
  sess.rect = Some(placed.rect)
  sess.resolved_placement = Some(placed.resolved_placement)
  sess.last_placement_result = Some(placed)
  if self.config.auto_size {
    if sess.auto_size_constrained {
      self.relax_auto_size_bounds(sess, self.layer.viewport)
    }
    sess.auto_size_dirty = true
  }
  let local_rect = self.layer.world_rect_to_layer_local(placed.rect)
  if self.layer.scene.contains(popup_scene) {
    ignore(self.layer.scene.set_rect(popup_scene, local_rect))
    let clip = @locus.ClipShape::rect(
      @locus.Rect::from_origin_size(@locus.Vec2::zero(), local_rect.size()),
    )
    ignore(
      self.layer.scene.set_visual(
        popup_scene,
        build_panel_visual(
          self.config.background_color,
          self.config.border_color,
          self.config.corner_radius,
          @locus.PointerEvents::None,
          shadows=self.config.shadows,
        ).with_clip(clip),
      ),
    )
  }
  if !self.config.auto_size {
    match (self.layer.layout, sess.popup_layout) {
      (Some(eng), Some(pl)) if eng.is_alive(pl) =>
        ignore(
          eng.set_style(
            pl,
            build_tooltip_popup_layout_style(local_rect.size(), self.config),
          ),
        )
      _ => ()
    }
  }
  Some(placed)
}

///|
/// Runs `OverlayLayer::sync_layout` with `measurer` to measure this tooltip's
/// `@layout` content and apply flipped/clamped placement in a single step,
/// returning the resulting `OverlayPlacementResult` when open.
pub fn Tooltip::sync_auto_size(
  self : Tooltip,
  measurer : &@layout.TextMeasurer,
  scale_factor~ : Double = 1.0,
) -> OverlayPlacementResult? {
  if self.is_disposed() || self.layer.is_disposed() || self.phase != Open {
    return None
  }
  ignore(self.layer.sync_layout(measurer, scale_factor~))
  match self.session {
    Some(s) => s.last_placement_result
    None => None
  }
}

///|
/// Programmatically cancels a pending or open tooltip. Returns `true` if state
/// changed from `PendingOpen` or `Open` to `Hidden`.
pub fn Tooltip::cancel(self : Tooltip) -> Bool {
  self.cancel_internal(Programmatic, false)
}

///|
pub fn Tooltip::phase(self : Tooltip) -> TooltipPhase {
  self.phase
}

///|
pub fn Tooltip::is_open(self : Tooltip) -> Bool {
  self.phase == Open
}

///|
pub fn Tooltip::is_pending(self : Tooltip) -> Bool {
  match self.phase {
    PendingOpen(..) => true
    _ => false
  }
}

///|
pub fn Tooltip::active_text(self : Tooltip) -> String? {
  self.session.map(s => s.text)
}

///|
pub fn Tooltip::active_trigger(self : Tooltip) -> @locus.SceneNodeId? {
  self.session.map(s => s.trigger_node)
}

///|
pub fn Tooltip::popup_scene(self : Tooltip) -> @locus.SceneNodeId? {
  match self.session {
    Some(s) => s.popup_scene
    None => None
  }
}

///|
pub fn Tooltip::popup_layout(self : Tooltip) -> @layout.LayoutNodeId? {
  match self.session {
    Some(s) => s.popup_layout
    None => None
  }
}

///|
pub fn Tooltip::text_scene(self : Tooltip) -> @locus.SceneNodeId? {
  match self.session {
    Some(s) => s.text_scene
    None => None
  }
}

///|
pub fn Tooltip::current_rect(self : Tooltip) -> @locus.Rect? {
  match self.session {
    Some(s) => s.rect
    None => None
  }
}

///|
pub fn Tooltip::current_placement(self : Tooltip) -> OverlayPlacement? {
  match self.session {
    Some(s) => s.resolved_placement
    None => None
  }
}

///|
pub fn Tooltip::now_ms(self : Tooltip) -> Int64 {
  self.now_ms
}

///|
/// Returns the current theme colors configured on this `Tooltip`.
pub fn Tooltip::theme_colors(self : Tooltip) -> TooltipThemeColors {
  TooltipThemeColors::from_config(self.config)
}

///|
/// Updates `Tooltip` theme colors in place, synchronously refreshing the live
/// popup panel and label text visuals when open with zero subtree rebuild or
/// layout invalidation.
pub fn Tooltip::set_theme_colors(
  self : Tooltip,
  colors : TooltipThemeColors,
) -> Unit {
  if self.is_disposed() {
    return
  }
  if self.config.background_color == colors.background_color &&
    self.config.border_color == colors.border_color &&
    self.config.text_color == colors.text_color {
    return
  }
  self.config = {
    ..self.config,
    background_color: colors.background_color,
    border_color: colors.border_color,
    text_color: colors.text_color,
  }
  if self.phase != Open {
    return
  }
  match self.session {
    None => ()
    Some(sess) => {
      let cfg = self.config
      match sess.popup_scene {
        Some(popup_scene) if self.layer.scene.contains(popup_scene) => {
          let popup_size = match self.layer.scene.rect(popup_scene) {
            Some(r) => r.size()
            None => sess.size
          }
          let clip = @locus.ClipShape::rect(
            @locus.Rect::from_origin_size(@locus.Vec2::zero(), popup_size),
          )
          ignore(
            self.layer.scene.set_visual(
              popup_scene,
              build_panel_visual(
                cfg.background_color,
                cfg.border_color,
                cfg.corner_radius,
                @locus.PointerEvents::None,
                shadows=cfg.shadows,
              ).with_clip(clip),
            ),
          )
        }
        _ => ()
      }
      match sess.text_scene {
        Some(text_scene) if self.layer.scene.contains(text_scene) =>
          ignore(
            self.layer.scene.set_visual(
              text_scene,
              @locus.NodeVisual::from_text_run(
                @locus.TextRunVisual::new(cfg.text_color),
                pointer_events=@locus.PointerEvents::None,
              ),
            ),
          )
        _ => ()
      }
    }
  }
}

///|
/// Reactively binds this `Tooltip`'s theme colors inside its `OwnerScope`.
/// Calling `bind_theme_colors` again disposes the previous binding effect.
pub fn Tooltip::bind_theme_colors(
  self : Tooltip,
  get_colors : () -> TooltipThemeColors,
  scheduler? : &@delta.Scheduler,
) -> Unit {
  if self.is_disposed() {
    return
  }
  match self.theme_effect {
    Some(prev) => {
      prev.dispose()
      self.theme_effect = None
    }
    None => ()
  }
  let rt = self.layer.rt
  let eff = self.scope.with_scope(() => {
    match scheduler {
      Some(sched) =>
        @delta.autorun_with_options(rt, scheduler=sched, _ctx => {
          if self.is_disposed() {
            return
          }
          let colors = get_colors()
          rt.untrack(() => self.set_theme_colors(colors))
        })
      None =>
        @delta.autorun(rt, () => {
          if self.is_disposed() {
            return
          }
          let colors = get_colors()
          rt.untrack(() => self.set_theme_colors(colors))
        })
    }
  })
  if self.is_disposed() {
    eff.dispose()
    self.theme_effect = None
  } else {
    self.theme_effect = Some(eff)
  }
}

///|
pub fn Tooltip::stats(self : Tooltip) -> TooltipStats {
  {
    pending_count: self.pending_count,
    open_count: self.open_count,
    cancel_count: self.cancel_count,
    close_count: self.close_count,
  }
}

///|
pub fn Tooltip::scope(self : Tooltip) -> @delta.OwnerScope {
  self.scope
}

///|
pub fn Tooltip::is_disposed(self : Tooltip) -> Bool {
  self.disposed || !self.scope.is_alive()
}

///|
pub fn Tooltip::dispose(self : Tooltip) -> Unit {
  if !self.disposed {
    self.scope.dispose()
  }
}
