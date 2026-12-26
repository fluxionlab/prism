///|
/// Configuration for `Popover`. All numeric values are sanitized on
/// construction so no `NaN`, infinite, or negative dimensions are stored.
#derive(Eq, Debug)
pub struct PopoverConfig {
  width : Double
  height : Double
  placement : OverlayPlacement
  offset : Double
  padding : Double
  backdrop : BackdropPolicy
  dismiss_on_outside_click : Bool
  background_color : @locus.Color
  border_color : @locus.Color?
  corner_radius : Double
  panel_cursor : @wire.CursorKind
  scrim_cursor : @wire.CursorKind
}

///|
/// Constructs a sanitized `PopoverConfig`.
pub fn PopoverConfig::new(
  width~ : Double,
  height~ : Double,
  placement~ : OverlayPlacement = BottomStart,
  offset~ : Double = 4.0,
  padding~ : Double = 4.0,
  backdrop~ : BackdropPolicy = DismissScrim,
  dismiss_on_outside_click~ : Bool = true,
  background_color~ : @locus.Color = @locus.Color::from_rgb8(250, 251, 253),
  border_color~ : @locus.Color? = Some(@locus.Color::from_rgb8(204, 210, 220)),
  corner_radius~ : Double = 6.0,
  panel_cursor~ : @wire.CursorKind = @wire.CursorKind::Arrow,
  scrim_cursor~ : @wire.CursorKind = @wire.CursorKind::Arrow,
) -> PopoverConfig {
  {
    width: sanitize_non_negative(width),
    height: sanitize_non_negative(height),
    placement,
    offset: sanitize_non_negative(offset),
    padding: sanitize_non_negative(padding),
    backdrop,
    dismiss_on_outside_click,
    background_color,
    border_color,
    corner_radius: sanitize_non_negative(corner_radius),
    panel_cursor,
    scrim_cursor,
  }
}

///|
/// Runtime theme colors for `Popover`.
#derive(Eq, Debug)
pub(all) struct PopoverThemeColors {
  background_color : @locus.Color
  border_color : @locus.Color?
}

///|
pub fn PopoverThemeColors::new(
  background_color~ : @locus.Color = @locus.Color::from_rgb8(250, 251, 253),
  border_color~ : @locus.Color? = Some(@locus.Color::from_rgb8(204, 210, 220)),
) -> PopoverThemeColors {
  { background_color, border_color }
}

///|
pub fn PopoverThemeColors::from_config(
  config : PopoverConfig,
) -> PopoverThemeColors {
  {
    background_color: config.background_color,
    border_color: config.border_color,
  }
}

///|
/// Deterministic counters for `Popover` lifecycle events.
#derive(Eq, Debug)
pub(all) struct PopoverStats {
  open_count : Int32
  close_count : Int32
  outside_dismiss_count : Int32
}

///|
priv struct ActivePopover {
  open_scope : @delta.OwnerScope
  scrim_scene : @locus.SceneNodeId
  panel_scene : @locus.SceneNodeId
  mut rect : @locus.Rect
  mut placement : OverlayPlacement
}

///|
/// Floating popover container mounted inside an `OverlayLayer`.
///
/// Supports both `BackdropPolicy::DismissScrim` (full-viewport inkless scrim
/// that consumes outside clicks with zero draw ops / zero damage) and
/// `BackdropPolicy::PassThroughBoxNone` (`PointerEvents::BoxNone` backdrop
/// allowing clicks to pass through to underlying widgets while automatically
/// dismissing the popover on outside click).
pub struct Popover {
  priv layer : OverlayLayer
  priv scope : @delta.OwnerScope
  priv mut config : PopoverConfig
  priv on_open : @delta.ScopedCell[(@locus.Rect, OverlayPlacement) -> Unit]
  priv on_close : @delta.ScopedCallback[OverlayDismissReason, Unit]
  priv mut active : ActivePopover?
  priv mut theme_effect : @delta.EffectHandle?
  priv binding_disposers : Map[Int32, () -> Unit]
  priv mut next_binding_id : Int32
  priv mut open_count : Int32
  priv mut close_count : Int32
  priv mut outside_dismiss_count : Int32
  priv mut disposed : Bool
}

///|
/// Creates a `Popover` bound to `layer` in a child `@delta.OwnerScope` of
/// `owner`.
///
/// Returns `Err(WidgetError::ParentScopeDisposed)` with zero leaks if `layer`
/// or `owner` is already disposed or disposing.
pub fn Popover::try_new(
  layer : OverlayLayer,
  owner~ : @delta.OwnerScope,
  config~ : PopoverConfig,
  on_open~ : ((@locus.Rect, OverlayPlacement) -> Unit)? = None,
  on_close~ : ((OverlayDismissReason) -> Unit)? = None,
) -> Result[Popover, WidgetError] {
  if layer.is_disposed() {
    return Err(ParentScopeDisposed)
  }
  let pop_scope = match layer.rt.try_create_child_scope(owner~) {
    Some(s) => s
    None => return Err(ParentScopeDisposed)
  }
  let on_open_slot = match on_open {
    Some(cb) => @delta.ScopedCell::new(layer.rt, cb, owner=pop_scope)
    None => @delta.ScopedCell::empty(layer.rt, owner=pop_scope)
  }
  let on_close_slot = match on_close {
    Some(cb) => @delta.ScopedCallback::new(layer.rt, cb, owner=pop_scope)
    None => @delta.ScopedCallback::empty(layer.rt, owner=pop_scope)
  }
  let pop : Popover = {
    layer,
    scope: pop_scope,
    config,
    on_open: on_open_slot,
    on_close: on_close_slot,
    active: None,
    theme_effect: None,
    binding_disposers: Map([]),
    next_binding_id: 1,
    open_count: 0,
    close_count: 0,
    outside_dismiss_count: 0,
    disposed: false,
  }
  let reg_id = layer.register_child(() => pop.dispose())
  pop_scope.on_cleanup(() => {
    pop.disposed = true
    match pop.theme_effect {
      Some(eff) => {
        eff.dispose()
        pop.theme_effect = None
      }
      None => ()
    }
    layer.unregister_child(reg_id)
    let bdisposers : Array[() -> Unit] = []
    pop.binding_disposers.each((_, f) => bdisposers.push(f))
    pop.binding_disposers.clear()
    for i = 0; i < bdisposers.length(); i = i + 1 {
      bdisposers[i]()
    }
    ignore(pop.close_internal(Disposed, true))
  })
  Ok(pop)
}

///|
fn Popover::close_internal(
  self : Popover,
  reason : OverlayDismissReason,
  from_dispose : Bool,
) -> Bool {
  let active = match self.active {
    None => return false
    Some(a) => a
  }
  self.active = None
  self.close_count = self.close_count + 1
  if reason == OutsideClick {
    self.outside_dismiss_count = self.outside_dismiss_count + 1
  }
  active.open_scope.dispose()
  if !from_dispose && !self.is_disposed() && !self.layer.is_disposed() {
    ignore(self.layer.router.sync_hover(self.layer.scene))
  }
  if !from_dispose {
    ignore(self.on_close.call(reason))
  }
  true
}

///|
fn Popover::open_at_coords(
  self : Popover,
  ax : Double,
  ay : Double,
  aw : Double,
  ah : Double,
  placement : OverlayPlacement?,
  opening_event : @locus.PointerEvent?,
  mount_content : ((@delta.OwnerScope, @locus.SceneNodeId, @locus.Rect) -> Unit)?,
) -> OverlayPlacementResult? {
  if self.is_disposed() || self.layer.is_disposed() {
    return None
  }
  if self.active is Some(_) {
    ignore(self.close_internal(Reopened, false))
    if self.is_disposed() || self.layer.is_disposed() {
      return None
    }
  }
  let open_scope = match
    self.layer.rt.try_create_child_scope(owner=self.scope) {
    Some(s) => s
    None => return None
  }
  let cfg = self.config
  let pref = placement.unwrap_or(cfg.placement)
  let placed = solve_overlay_layout_with_headless(
    ax,
    ay,
    aw,
    ah,
    @locus.Size::new(cfg.width, cfg.height),
    self.layer.viewport,
    pref,
    cfg.offset,
    cfg.padding,
  )
  let (scrim_z, panel_z) = self.layer.alloc_z_pair()
  let panel_local_rect = self.layer.world_rect_to_layer_local(placed.rect)
  let panel_scene = self.layer.scene.create_node(
    visual=build_panel_visual(
      cfg.background_color,
      cfg.border_color,
      cfg.corner_radius,
      @locus.PointerEvents::Auto,
    ),
    rect=panel_local_rect,
    z_index=panel_z,
    scope=open_scope,
  )
  ignore(self.layer.scene.append_child(self.layer.root_scene, panel_scene))
  match self.layer.cursors {
    Some(reg) =>
      ignore(reg.set_cursor(panel_scene, cfg.panel_cursor, scope=open_scope))
    None => ()
  }

  let scrim_scene = mount_overlay_backdrop(
    self.layer,
    open_scope,
    panel_scene,
    scrim_z,
    cfg.backdrop,
    cfg.dismiss_on_outside_click,
    cfg.scrim_cursor,
    opening_event,
    () => ignore(self.close_internal(OutsideClick, false)),
  )

  let active : ActivePopover = {
    open_scope,
    scrim_scene,
    panel_scene,
    rect: placed.rect,
    placement: placed.resolved_placement,
  }
  self.active = Some(active)
  self.open_count = self.open_count + 1

  match mount_content {
    Some(f) => f(open_scope, panel_scene, placed.rect)
    None => ()
  }
  if self.active is Some(_) && !self.is_disposed() && !self.layer.is_disposed() {
    ignore(self.layer.router.sync_hover(self.layer.scene))
    match self.on_open.get() {
      Some(cb) => cb(placed.rect, placed.resolved_placement)
      None => ()
    }
  }
  Some(placed)
}

///|
/// Opens the popover positioned relative to `anchor_world`, replacing any
/// previously open instance.
pub fn Popover::open_at_anchor(
  self : Popover,
  anchor_world : @locus.Rect,
  placement? : OverlayPlacement,
  opening_event? : @locus.PointerEvent,
  mount_content? : (@delta.OwnerScope, @locus.SceneNodeId, @locus.Rect) -> Unit,
) -> OverlayPlacementResult? {
  self.open_at_coords(
    anchor_world.x(),
    anchor_world.y(),
    anchor_world.width(),
    anchor_world.height(),
    placement,
    opening_event,
    mount_content,
  )
}

///|
/// Opens the popover at a zero-area world point (preserving exact coordinates).
pub fn Popover::open_at_point(
  self : Popover,
  world_pos : @locus.Vec2,
  placement? : OverlayPlacement,
  opening_event? : @locus.PointerEvent,
  mount_content? : (@delta.OwnerScope, @locus.SceneNodeId, @locus.Rect) -> Unit,
) -> OverlayPlacementResult? {
  self.open_at_coords(
    world_pos.x(),
    world_pos.y(),
    0.0,
    0.0,
    placement,
    opening_event,
    mount_content,
  )
}

///|
/// Opens the popover anchored to `anchor_node`'s world bounding box via
/// `SceneGraph::local_to_world_rect` (incorporating ancestor scroll offsets
/// and transforms).
pub fn Popover::open_for_node(
  self : Popover,
  anchor_node : @locus.SceneNodeId,
  local_rect? : @locus.Rect,
  placement? : OverlayPlacement,
  opening_event? : @locus.PointerEvent,
  mount_content? : (@delta.OwnerScope, @locus.SceneNodeId, @locus.Rect) -> Unit,
) -> OverlayPlacementResult? {
  let anchor = match
    anchor_world_rect(self.layer.scene, anchor_node, local_rect?) {
    Some(r) => r
    None => return None
  }
  self.open_at_anchor(anchor, placement?, opening_event?, mount_content?)
}

///|
/// Repositions the currently open popover against a new `anchor_world` rect
/// without tearing down mounted content.
pub fn Popover::reposition(
  self : Popover,
  anchor_world : @locus.Rect,
  placement? : OverlayPlacement,
) -> OverlayPlacementResult? {
  let active = match self.active {
    None => return None
    Some(a) => a
  }
  if self.is_disposed() || self.layer.is_disposed() {
    return None
  }
  let cfg = self.config
  let pref = placement.unwrap_or(cfg.placement)
  let placed = compute_overlay_placement(
    anchor_world,
    @locus.Size::new(cfg.width, cfg.height),
    self.layer.viewport,
    placement=pref,
    offset=cfg.offset,
    padding=cfg.padding,
  )
  active.rect = placed.rect
  active.placement = placed.resolved_placement
  if self.layer.scene.contains(active.panel_scene) {
    ignore(
      self.layer.scene.set_rect(
        active.panel_scene,
        self.layer.world_rect_to_layer_local(placed.rect),
      ),
    )
  }
  Some(placed)
}

///|
/// Binds a click trigger on `trigger_node` that opens (or toggles) this
/// popover anchored to `trigger_node`.
pub fn Popover::bind_trigger(
  self : Popover,
  trigger_node : @locus.SceneNodeId,
  button~ : @locus.MouseButton = @locus.MouseButton::Left,
  placement? : OverlayPlacement,
  toggle~ : Bool = true,
  scope? : @delta.OwnerScope,
  mount_content? : (@delta.OwnerScope, @locus.SceneNodeId, @locus.Rect) -> Unit,
) -> @locus.ListenerHandle {
  if self.is_disposed() || !trigger_node.is_valid() {
    return @locus.ListenerHandle::none()
  }
  let owner = scope.unwrap_or(self.scope)
  let binding_scope = match self.layer.rt.try_create_child_scope(owner~) {
    Some(s) => s
    None => return @locus.ListenerHandle::none()
  }
  let bid = self.next_binding_id
  self.next_binding_id = bid + 1
  if scope is Some(_) {
    self.binding_disposers.set(bid, () => binding_scope.dispose())
  }
  binding_scope.on_cleanup(() => self.binding_disposers.remove(bid))
  self.layer.router.on(
    trigger_node,
    @locus.PointerEventKind::Down,
    ctx => {
      let ev = ctx.event()
      if ev.button() != button {
        return
      }
      if toggle && self.is_open() {
        ignore(self.close())
      } else {
        ignore(
          self.open_for_node(
            trigger_node,
            placement?,
            opening_event=ev,
            mount_content?,
          ),
        )
      }
    },
    scope=binding_scope,
  )
}

///|
/// Programmatically closes the popover if open. Returns `true` if closed.
pub fn Popover::close(self : Popover) -> Bool {
  self.close_internal(Programmatic, false)
}

///|
pub fn Popover::is_open(self : Popover) -> Bool {
  self.active is Some(_)
}

///|
pub fn Popover::panel_scene(self : Popover) -> @locus.SceneNodeId? {
  self.active.map(a => a.panel_scene)
}

///|
pub fn Popover::scrim_scene(self : Popover) -> @locus.SceneNodeId? {
  self.active.map(a => a.scrim_scene)
}

///|
pub fn Popover::open_scope(self : Popover) -> @delta.OwnerScope? {
  self.active.map(a => a.open_scope)
}

///|
pub fn Popover::current_rect(self : Popover) -> @locus.Rect? {
  self.active.map(a => a.rect)
}

///|
pub fn Popover::current_placement(self : Popover) -> OverlayPlacement? {
  self.active.map(a => a.placement)
}

///|
pub fn Popover::backdrop_policy(self : Popover) -> BackdropPolicy {
  self.config.backdrop
}

///|
/// Returns the current theme colors configured on this `Popover`.
pub fn Popover::theme_colors(self : Popover) -> PopoverThemeColors {
  PopoverThemeColors::from_config(self.config)
}

///|
/// Updates `Popover` theme colors in place, synchronously refreshing the live
/// panel visual when open with zero subtree rebuild or layout invalidation.
pub fn Popover::set_theme_colors(
  self : Popover,
  colors : PopoverThemeColors,
) -> Unit {
  if self.is_disposed() {
    return
  }
  if self.config.background_color == colors.background_color &&
    self.config.border_color == colors.border_color {
    return
  }
  self.config = {
    ..self.config,
    background_color: colors.background_color,
    border_color: colors.border_color,
  }
  match self.active {
    Some(active) if self.layer.scene.contains(active.panel_scene) =>
      ignore(
        self.layer.scene.set_visual(
          active.panel_scene,
          build_panel_visual(
            self.config.background_color,
            self.config.border_color,
            self.config.corner_radius,
            @locus.PointerEvents::Auto,
          ),
        ),
      )
    _ => ()
  }
}

///|
/// Reactively binds this `Popover`'s theme colors inside its `OwnerScope`.
/// Calling `bind_theme_colors` again disposes the previous binding effect.
pub fn Popover::bind_theme_colors(
  self : Popover,
  get_colors : () -> PopoverThemeColors,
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
pub fn Popover::stats(self : Popover) -> PopoverStats {
  {
    open_count: self.open_count,
    close_count: self.close_count,
    outside_dismiss_count: self.outside_dismiss_count,
  }
}

///|
pub fn Popover::scope(self : Popover) -> @delta.OwnerScope {
  self.scope
}

///|
pub fn Popover::is_disposed(self : Popover) -> Bool {
  self.disposed || !self.scope.is_alive()
}

///|
pub fn Popover::dispose(self : Popover) -> Unit {
  if !self.disposed {
    self.scope.dispose()
  }
}
