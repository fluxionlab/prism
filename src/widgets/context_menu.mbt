///|
/// Entry inside a `ContextMenu`.
#derive(Eq, Debug)
pub(all) enum ContextMenuItem {
  Action(id~ : String, label~ : String, disabled~ : Bool, height~ : Double?)
  Separator(height~ : Double?)
}

///|
/// Creates an interactive action entry for `ContextMenu`.
pub fn ContextMenuItem::action(
  id : String,
  label : String,
  disabled~ : Bool = false,
  height~ : Double? = None,
) -> ContextMenuItem {
  let clean_h = match height {
    Some(h) => {
      let ch = sanitize_non_negative(h)
      if ch > 0.0 {
        Some(ch)
      } else {
        None
      }
    }
    None => None
  }
  Action(id~, label~, disabled~, height=clean_h)
}

///|
/// Creates a non-interactive horizontal separator entry for `ContextMenu`.
pub fn ContextMenuItem::separator(height~ : Double? = None) -> ContextMenuItem {
  let clean_h = match height {
    Some(h) => {
      let ch = sanitize_non_negative(h)
      if ch > 0.0 {
        Some(ch)
      } else {
        None
      }
    }
    None => None
  }
  Separator(height=clean_h)
}

///|
/// Configuration for `ContextMenu`. All numeric values are sanitized on
/// construction so no `NaN`, infinite, or negative dimensions are stored.
#derive(Eq, Debug)
pub struct ContextMenuConfig {
  width : Double
  item_height : Double
  separator_height : Double
  padding_x : Double
  padding_y : Double
  viewport_padding : Double
  offset : Double
  placement : OverlayPlacement
  backdrop : BackdropPolicy
  close_on_select : Bool
  background_color : @locus.Color
  item_color : @locus.Color
  hover_color : @locus.Color
  disabled_color : @locus.Color
  separator_color : @locus.Color
  border_color : @locus.Color?
  corner_radius : Double
  panel_cursor : @wire.CursorKind
  item_cursor : @wire.CursorKind
  disabled_cursor : @wire.CursorKind
  scrim_cursor : @wire.CursorKind
}

///|
/// Constructs a sanitized `ContextMenuConfig`.
pub fn ContextMenuConfig::new(
  width~ : Double = 180.0,
  item_height~ : Double = 28.0,
  separator_height~ : Double = 9.0,
  padding_x~ : Double = 4.0,
  padding_y~ : Double = 4.0,
  viewport_padding~ : Double = 4.0,
  offset~ : Double = 0.0,
  placement~ : OverlayPlacement = BottomStart,
  backdrop~ : BackdropPolicy = DismissScrim,
  close_on_select~ : Bool = true,
  background_color~ : @locus.Color = @locus.Color::from_rgb8(248, 249, 251),
  item_color~ : @locus.Color = @locus.Color::transparent(),
  hover_color~ : @locus.Color = @locus.Color::from_rgb8(226, 236, 250),
  disabled_color~ : @locus.Color = @locus.Color::transparent(),
  separator_color~ : @locus.Color = @locus.Color::from_rgb8(216, 220, 228),
  border_color~ : @locus.Color? = Some(@locus.Color::from_rgb8(198, 204, 214)),
  corner_radius~ : Double = 6.0,
  panel_cursor~ : @wire.CursorKind = @wire.CursorKind::Arrow,
  item_cursor~ : @wire.CursorKind = @wire.CursorKind::PointingHand,
  disabled_cursor~ : @wire.CursorKind = @wire.CursorKind::Arrow,
  scrim_cursor~ : @wire.CursorKind = @wire.CursorKind::Arrow,
) -> ContextMenuConfig {
  {
    width: sanitize_positive(width, 180.0),
    item_height: sanitize_positive(item_height, 28.0),
    separator_height: sanitize_positive(separator_height, 9.0),
    padding_x: sanitize_non_negative(padding_x),
    padding_y: sanitize_non_negative(padding_y),
    viewport_padding: sanitize_non_negative(viewport_padding),
    offset: sanitize_non_negative(offset),
    placement,
    backdrop,
    close_on_select,
    background_color,
    item_color,
    hover_color,
    disabled_color,
    separator_color,
    border_color,
    corner_radius: sanitize_non_negative(corner_radius),
    panel_cursor,
    item_cursor,
    disabled_cursor,
    scrim_cursor,
  }
}

///|
/// Deterministic counters for `ContextMenu` lifecycle and selection events.
#derive(Eq, Debug)
pub(all) struct ContextMenuStats {
  open_count : Int32
  close_count : Int32
  select_count : Int32
  outside_dismiss_count : Int32
  disabled_click_count : Int32
}

///|
priv struct ActiveContextMenu {
  open_scope : @delta.OwnerScope
  scrim_scene : @locus.SceneNodeId
  panel_scene : @locus.SceneNodeId
  item_scenes : Array[@locus.SceneNodeId]
  item_by_id : Map[String, @locus.SceneNodeId]
  mut hovered_item_id : String?
  rect : @locus.Rect
  placement : OverlayPlacement
}

///|
/// Floating desktop context menu mounted inside an `OverlayLayer`.
///
/// Supports point/anchor positioning with automatic edge flipping & viewport
/// clamping (including bottom-right right-clicks flipping to top-left), both
/// `DismissScrim` (inkless zero-op scrim) and `PassThroughBoxNone` backdrop
/// modes, enabled/disabled action items, separators, hover highlighting, and
/// automatic cursor & scene teardown.
pub struct ContextMenu {
  priv layer : OverlayLayer
  priv scope : @delta.OwnerScope
  priv config : ContextMenuConfig
  priv mut on_select : ((String) -> Unit)?
  priv mut on_open : ((@locus.Rect, OverlayPlacement) -> Unit)?
  priv mut on_close : ((OverlayDismissReason) -> Unit)?
  priv mut active : ActiveContextMenu?
  priv binding_disposers : Map[Int32, () -> Unit]
  priv mut next_binding_id : Int32
  priv mut last_selected_id : String?
  priv mut open_count : Int32
  priv mut close_count : Int32
  priv mut select_count : Int32
  priv mut outside_dismiss_count : Int32
  priv mut disabled_click_count : Int32
  priv mut disposed : Bool
}

///|
/// Creates a `ContextMenu` bound to `layer` in a child `@delta.OwnerScope` of
/// `owner`.
///
/// Returns `Err(WidgetError::ParentScopeDisposed)` with zero leaks if `layer`
/// or `owner` is already disposed or disposing.
pub fn ContextMenu::try_new(
  layer : OverlayLayer,
  owner~ : @delta.OwnerScope,
  config~ : ContextMenuConfig = ContextMenuConfig::new(),
  on_select~ : ((String) -> Unit)? = None,
  on_open~ : ((@locus.Rect, OverlayPlacement) -> Unit)? = None,
  on_close~ : ((OverlayDismissReason) -> Unit)? = None,
) -> Result[ContextMenu, WidgetError] {
  if layer.is_disposed() {
    return Err(ParentScopeDisposed)
  }
  let menu_scope = match layer.rt.try_create_child_scope(owner~) {
    Some(s) => s
    None => return Err(ParentScopeDisposed)
  }
  let menu : ContextMenu = {
    layer,
    scope: menu_scope,
    config,
    on_select,
    on_open,
    on_close,
    active: None,
    binding_disposers: Map([]),
    next_binding_id: 1,
    last_selected_id: None,
    open_count: 0,
    close_count: 0,
    select_count: 0,
    outside_dismiss_count: 0,
    disabled_click_count: 0,
    disposed: false,
  }
  let reg_id = layer.register_child(() => menu.dispose())
  menu_scope.on_cleanup(() => {
    menu.disposed = true
    menu.on_select = None
    menu.on_open = None
    menu.on_close = None
    layer.unregister_child(reg_id)
    let bdisposers : Array[() -> Unit] = []
    menu.binding_disposers.each((_, f) => bdisposers.push(f))
    menu.binding_disposers.clear()
    for i = 0; i < bdisposers.length(); i = i + 1 {
      bdisposers[i]()
    }
    ignore(menu.close_internal(Disposed, true))
  })
  Ok(menu)
}

///|
fn ContextMenu::close_internal(
  self : ContextMenu,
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
    match self.on_close {
      Some(cb) => cb(reason)
      None => ()
    }
  }
  true
}

///|
fn ContextMenu::measure_menu_height(
  self : ContextMenu,
  items : Array[ContextMenuItem],
) -> Double {
  let cfg = self.config
  let mut total = cfg.padding_y * 2.0
  for i = 0; i < items.length(); i = i + 1 {
    let h = match items[i] {
      Action(height~, ..) =>
        match height {
          Some(custom) => sanitize_positive(custom, cfg.item_height)
          None => cfg.item_height
        }
      Separator(height~) =>
        match height {
          Some(custom) => sanitize_positive(custom, cfg.separator_height)
          None => cfg.separator_height
        }
    }
    total = total + h
  }
  total
}

///|
fn ContextMenu::open_at_coords(
  self : ContextMenu,
  ax : Double,
  ay : Double,
  aw : Double,
  ah : Double,
  items : Array[ContextMenuItem],
  placement : OverlayPlacement?,
  opening_event : @locus.PointerEvent?,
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
  let total_h = self.measure_menu_height(items)
  let pref = placement.unwrap_or(cfg.placement)
  let placed = compute_overlay_placement_coords(
    ax,
    ay,
    aw,
    ah,
    @locus.Size::new(cfg.width, total_h),
    self.layer.viewport,
    pref,
    cfg.offset,
    cfg.viewport_padding,
  )
  let (scrim_z, panel_z) = self.layer.alloc_z_pair()
  let panel_local_rect = self.layer.world_rect_to_layer_local(placed.rect)
  let clip = @locus.ClipShape::rect(
    @locus.Rect::from_origin_size(@locus.Vec2::zero(), panel_local_rect.size()),
  )
  let panel_visual = build_panel_visual(
    cfg.background_color,
    cfg.border_color,
    cfg.corner_radius,
    @locus.PointerEvents::Auto,
  ).with_clip(clip)
  let panel_scene = self.layer.scene.create_node(
    visual=panel_visual,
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
    true,
    cfg.scrim_cursor,
    opening_event,
    () => ignore(self.close_internal(OutsideClick, false)),
  )

  let item_scenes : Array[@locus.SceneNodeId] = []
  let item_by_id : Map[String, @locus.SceneNodeId] = Map([])
  let active : ActiveContextMenu = {
    open_scope,
    scrim_scene,
    panel_scene,
    item_scenes,
    item_by_id,
    hovered_item_id: None,
    rect: placed.rect,
    placement: placed.resolved_placement,
  }
  self.active = Some(active)

  let inner_w = if panel_local_rect.width() > cfg.padding_x * 2.0 {
    panel_local_rect.width() - cfg.padding_x * 2.0
  } else {
    0.0
  }
  let mut cur_y = cfg.padding_y
  for i = 0; i < items.length(); i = i + 1 {
    match items[i] {
      Action(id~, label=_, disabled~, height~) => {
        let h = match height {
          Some(custom) => sanitize_positive(custom, cfg.item_height)
          None => cfg.item_height
        }
        let base_color = if disabled {
          cfg.disabled_color
        } else {
          cfg.item_color
        }
        let item_fill = if base_color.is_transparent() {
          @locus.Paint::none()
        } else {
          @locus.Paint::solid(base_color)
        }
        let item_vis = @locus.NodeVisual::from_box(
          @locus.BoxVisual::new(fill=item_fill),
          pointer_events=@locus.PointerEvents::Auto,
        )
        let item_node = self.layer.scene.create_node(
          visual=item_vis,
          rect=@locus.Rect::new(cfg.padding_x, cur_y, inner_w, h),
          scope=open_scope,
        )
        ignore(self.layer.scene.append_child(panel_scene, item_node))
        item_scenes.push(item_node)
        item_by_id.set(id, item_node)

        match self.layer.cursors {
          Some(reg) => {
            let c = if disabled { cfg.disabled_cursor } else { cfg.item_cursor }
            ignore(reg.set_cursor(item_node, c, scope=open_scope))
          }
          None => ()
        }

        if !disabled {
          ignore(
            self.layer.router.on(
              item_node,
              @locus.PointerEventKind::Enter,
              _ => {
                active.hovered_item_id = Some(id)
                if self.layer.scene.contains(item_node) {
                  let hover_fill = if cfg.hover_color.is_transparent() {
                    @locus.Paint::none()
                  } else {
                    @locus.Paint::solid(cfg.hover_color)
                  }
                  ignore(
                    self.layer.scene.set_visual(
                      item_node,
                      @locus.NodeVisual::from_box(
                        @locus.BoxVisual::new(fill=hover_fill),
                        pointer_events=@locus.PointerEvents::Auto,
                      ),
                    ),
                  )
                }
              },
              scope=open_scope,
            ),
          )
          ignore(
            self.layer.router.on(
              item_node,
              @locus.PointerEventKind::Leave,
              _ => {
                if active.hovered_item_id == Some(id) {
                  active.hovered_item_id = None
                }
                if self.layer.scene.contains(item_node) {
                  ignore(self.layer.scene.set_visual(item_node, item_vis))
                }
              },
              scope=open_scope,
            ),
          )
        }

        ignore(
          self.layer.router.on(
            item_node,
            @locus.PointerEventKind::Down,
            ctx => {
              if ctx.event().button() != @locus.MouseButton::Left {
                return
              }
              if disabled {
                self.disabled_click_count = self.disabled_click_count + 1
                return
              }
              self.select_count = self.select_count + 1
              self.last_selected_id = Some(id)
              if cfg.close_on_select {
                ignore(self.close_internal(ItemSelected, false))
              }
              match self.on_select {
                Some(cb) => cb(id)
                None => ()
              }
            },
            scope=open_scope,
          ),
        )
        cur_y = cur_y + h
      }
      Separator(height~) => {
        let h = match height {
          Some(custom) => sanitize_positive(custom, cfg.separator_height)
          None => cfg.separator_height
        }
        let line_y = cur_y + (h - 1.0) * 0.5
        let sep_node = self.layer.scene.create_node(
          visual=@locus.NodeVisual::from_box(
            @locus.BoxVisual::solid(cfg.separator_color),
            pointer_events=@locus.PointerEvents::None,
          ),
          rect=@locus.Rect::new(cfg.padding_x, line_y, inner_w, 1.0),
          scope=open_scope,
        )
        ignore(self.layer.scene.append_child(panel_scene, sep_node))
        item_scenes.push(sep_node)
        cur_y = cur_y + h
      }
    }
  }

  self.open_count = self.open_count + 1
  if self.active is Some(_) && !self.is_disposed() && !self.layer.is_disposed() {
    ignore(self.layer.router.sync_hover(self.layer.scene))
    match self.on_open {
      Some(cb) => cb(placed.rect, placed.resolved_placement)
      None => ()
    }
  }
  Some(placed)
}

///|
/// Opens the context menu anchored to `anchor_world` with `items`, replacing
/// any currently open instance.
pub fn ContextMenu::open_at_anchor(
  self : ContextMenu,
  anchor_world : @locus.Rect,
  items : Array[ContextMenuItem],
  placement? : OverlayPlacement,
  opening_event? : @locus.PointerEvent,
) -> OverlayPlacementResult? {
  self.open_at_coords(
    anchor_world.x(),
    anchor_world.y(),
    anchor_world.width(),
    anchor_world.height(),
    items,
    placement,
    opening_event,
  )
}

///|
/// Opens the context menu at a world-space point (such as a right-click
/// position), automatically flipping/clamping against all four viewport edges.
pub fn ContextMenu::open_at_point(
  self : ContextMenu,
  world_pos : @locus.Vec2,
  items : Array[ContextMenuItem],
  placement? : OverlayPlacement,
  opening_event? : @locus.PointerEvent,
) -> OverlayPlacementResult? {
  self.open_at_coords(
    world_pos.x(),
    world_pos.y(),
    0.0,
    0.0,
    items,
    placement,
    opening_event,
  )
}

///|
/// Opens the context menu anchored to `anchor_node`'s world bounding box via
/// `SceneGraph::local_to_world_rect`.
pub fn ContextMenu::open_for_node(
  self : ContextMenu,
  anchor_node : @locus.SceneNodeId,
  items : Array[ContextMenuItem],
  local_rect? : @locus.Rect,
  placement? : OverlayPlacement,
  opening_event? : @locus.PointerEvent,
) -> OverlayPlacementResult? {
  let anchor = match
    anchor_world_rect(self.layer.scene, anchor_node, local_rect?) {
    Some(r) => r
    None => return None
  }
  self.open_at_anchor(anchor, items, placement?, opening_event?)
}

///|
/// Binds a right-click (`MouseButton::Right`) trigger on `target_node` that
/// opens this context menu at the clicked world position.
pub fn ContextMenu::bind_right_click_trigger(
  self : ContextMenu,
  target_node : @locus.SceneNodeId,
  items_provider : (@locus.PointerEvent) -> Array[ContextMenuItem],
  placement? : OverlayPlacement,
  scope? : @delta.OwnerScope,
) -> @locus.ListenerHandle {
  if self.is_disposed() || !target_node.is_valid() {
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
    target_node,
    @locus.PointerEventKind::Down,
    ctx => {
      let ev = ctx.event()
      if ev.button() != @locus.MouseButton::Right {
        return
      }
      let items = items_provider(ev)
      ignore(
        self.open_at_point(ev.world_pos(), items, placement?, opening_event=ev),
      )
    },
    scope=binding_scope,
  )
}

///|
/// Programmatically closes the context menu if open. Returns `true` if closed.
pub fn ContextMenu::close(self : ContextMenu) -> Bool {
  self.close_internal(Programmatic, false)
}

///|
pub fn ContextMenu::is_open(self : ContextMenu) -> Bool {
  self.active is Some(_)
}

///|
pub fn ContextMenu::panel_scene(self : ContextMenu) -> @locus.SceneNodeId? {
  self.active.map(a => a.panel_scene)
}

///|
pub fn ContextMenu::scrim_scene(self : ContextMenu) -> @locus.SceneNodeId? {
  self.active.map(a => a.scrim_scene)
}

///|
pub fn ContextMenu::item_scene(
  self : ContextMenu,
  id : String,
) -> @locus.SceneNodeId? {
  match self.active {
    Some(a) => a.item_by_id.get(id)
    None => None
  }
}

///|
pub fn ContextMenu::item_scenes(
  self : ContextMenu,
) -> Array[@locus.SceneNodeId] {
  match self.active {
    Some(a) => a.item_scenes.copy()
    None => []
  }
}

///|
pub fn ContextMenu::hovered_item_id(self : ContextMenu) -> String? {
  match self.active {
    Some(a) => a.hovered_item_id
    None => None
  }
}

///|
pub fn ContextMenu::last_selected_id(self : ContextMenu) -> String? {
  self.last_selected_id
}

///|
pub fn ContextMenu::current_rect(self : ContextMenu) -> @locus.Rect? {
  self.active.map(a => a.rect)
}

///|
pub fn ContextMenu::current_placement(self : ContextMenu) -> OverlayPlacement? {
  self.active.map(a => a.placement)
}

///|
pub fn ContextMenu::backdrop_policy(self : ContextMenu) -> BackdropPolicy {
  self.config.backdrop
}

///|
pub fn ContextMenu::stats(self : ContextMenu) -> ContextMenuStats {
  {
    open_count: self.open_count,
    close_count: self.close_count,
    select_count: self.select_count,
    outside_dismiss_count: self.outside_dismiss_count,
    disabled_click_count: self.disabled_click_count,
  }
}

///|
pub fn ContextMenu::scope(self : ContextMenu) -> @delta.OwnerScope {
  self.scope
}

///|
pub fn ContextMenu::is_disposed(self : ContextMenu) -> Bool {
  self.disposed || !self.scope.is_alive()
}

///|
pub fn ContextMenu::dispose(self : ContextMenu) -> Unit {
  if !self.disposed {
    self.scope.dispose()
  }
}
