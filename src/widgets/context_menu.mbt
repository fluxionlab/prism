///|
/// Entry inside a `ContextMenu`.
#derive(Eq, Debug)
pub(all) enum ContextMenuItem {
  Action(
    id~ : String,
    label~ : String,
    shortcut~ : String?,
    checked~ : Bool,
    disabled~ : Bool,
    height~ : Double?,
  )
  Separator(height~ : Double?)
}

///|
/// Creates an interactive action entry for `ContextMenu`.
pub fn ContextMenuItem::action(
  id : String,
  label : String,
  shortcut~ : String? = None,
  checked~ : Bool = false,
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
  let clean_shortcut = match shortcut {
    Some(s) if !s.is_empty() => Some(s)
    _ => None
  }
  Action(
    id~,
    label~,
    shortcut=clean_shortcut,
    checked~,
    disabled~,
    height=clean_h,
  )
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
  max_width : Double
  auto_width : Bool
  item_height : Double
  separator_height : Double
  padding_x : Double
  padding_y : Double
  item_padding_x : Double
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
  shadows : Array[@locus.BoxShadow]
  text_style : @layout.TextStyle
  shortcut_text_style : @layout.TextStyle
  text_color : @locus.Color
  disabled_text_color : @locus.Color
  shortcut_color : @locus.Color
  check_color : @locus.Color
  check_mark : String
  panel_cursor : @wire.CursorKind
  item_cursor : @wire.CursorKind
  disabled_cursor : @wire.CursorKind
  scrim_cursor : @wire.CursorKind
}

///|
/// Constructs a sanitized `ContextMenuConfig`.
/// Use `ContextMenuConfig::with_text` to customize item typography, colors, or
/// check mark glyph.
pub fn ContextMenuConfig::new(
  width~ : Double = 180.0,
  max_width~ : Double = 420.0,
  auto_width~ : Bool = true,
  item_height~ : Double = 28.0,
  separator_height~ : Double = 9.0,
  padding_x~ : Double = 4.0,
  padding_y~ : Double = 4.0,
  item_padding_x~ : Double = 10.0,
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
  shadows~ : Array[@locus.BoxShadow] = [],
  panel_cursor~ : @wire.CursorKind = @wire.CursorKind::Arrow,
  item_cursor~ : @wire.CursorKind = @wire.CursorKind::PointingHand,
  disabled_cursor~ : @wire.CursorKind = @wire.CursorKind::Arrow,
  scrim_cursor~ : @wire.CursorKind = @wire.CursorKind::Arrow,
) -> ContextMenuConfig {
  let clean_w = sanitize_positive(width, 180.0)
  let raw_max_w = sanitize_positive(max_width, 420.0)
  let clean_max_w = if raw_max_w < clean_w { clean_w } else { raw_max_w }
  {
    width: clean_w,
    max_width: clean_max_w,
    auto_width,
    item_height: sanitize_positive(item_height, 28.0),
    separator_height: sanitize_positive(separator_height, 9.0),
    padding_x: sanitize_non_negative(padding_x),
    padding_y: sanitize_non_negative(padding_y),
    item_padding_x: sanitize_non_negative(item_padding_x),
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
    shadows,
    text_style: @layout.TextStyle::new(
      font_size=13.0,
      wrap=@layout.TextWrap::NoWrap,
    ),
    shortcut_text_style: @layout.TextStyle::new(
      font_size=11.5,
      wrap=@layout.TextWrap::NoWrap,
    ),
    text_color: @locus.Color::from_rgb8(24, 30, 42),
    disabled_text_color: @locus.Color::from_rgb8(148, 158, 174),
    shortcut_color: @locus.Color::from_rgb8(100, 116, 139),
    check_color: @locus.Color::from_rgb8(37, 99, 235),
    check_mark: "✓",
    panel_cursor,
    item_cursor,
    disabled_cursor,
    scrim_cursor,
  }
}

///|
/// Returns a copy of `self` with customized text styles, text colors, or check
/// mark glyph.
pub fn ContextMenuConfig::with_text(
  self : ContextMenuConfig,
  text_style~ : @layout.TextStyle = self.text_style,
  shortcut_text_style~ : @layout.TextStyle = self.shortcut_text_style,
  text_color~ : @locus.Color = self.text_color,
  disabled_text_color~ : @locus.Color = self.disabled_text_color,
  shortcut_color~ : @locus.Color = self.shortcut_color,
  check_color~ : @locus.Color = self.check_color,
  check_mark~ : String = self.check_mark,
) -> ContextMenuConfig {
  let clean_check = if check_mark.is_empty() { "✓" } else { check_mark }
  {
    ..self,
    text_style,
    shortcut_text_style,
    text_color,
    disabled_text_color,
    shortcut_color,
    check_color,
    check_mark: clean_check,
  }
}

///|
/// Runtime theme colors for `ContextMenu`.
#derive(Eq, Debug)
pub(all) struct ContextMenuThemeColors {
  background_color : @locus.Color
  item_color : @locus.Color
  hover_color : @locus.Color
  disabled_color : @locus.Color
  separator_color : @locus.Color
  border_color : @locus.Color?
  text_color : @locus.Color
  disabled_text_color : @locus.Color
  shortcut_color : @locus.Color
  check_color : @locus.Color
}

///|
pub fn ContextMenuThemeColors::new(
  background_color~ : @locus.Color = @locus.Color::from_rgb8(248, 249, 251),
  item_color~ : @locus.Color = @locus.Color::transparent(),
  hover_color~ : @locus.Color = @locus.Color::from_rgb8(226, 236, 250),
  disabled_color~ : @locus.Color = @locus.Color::transparent(),
  separator_color~ : @locus.Color = @locus.Color::from_rgb8(216, 220, 228),
  border_color~ : @locus.Color? = Some(@locus.Color::from_rgb8(198, 204, 214)),
  text_color~ : @locus.Color = @locus.Color::from_rgb8(24, 30, 42),
  disabled_text_color~ : @locus.Color = @locus.Color::from_rgb8(148, 158, 174),
  shortcut_color~ : @locus.Color = @locus.Color::from_rgb8(100, 116, 139),
  check_color~ : @locus.Color = @locus.Color::from_rgb8(37, 99, 235),
) -> ContextMenuThemeColors {
  {
    background_color,
    item_color,
    hover_color,
    disabled_color,
    separator_color,
    border_color,
    text_color,
    disabled_text_color,
    shortcut_color,
    check_color,
  }
}

///|
pub fn ContextMenuThemeColors::from_config(
  config : ContextMenuConfig,
) -> ContextMenuThemeColors {
  {
    background_color: config.background_color,
    item_color: config.item_color,
    hover_color: config.hover_color,
    disabled_color: config.disabled_color,
    separator_color: config.separator_color,
    border_color: config.border_color,
    text_color: config.text_color,
    disabled_text_color: config.disabled_text_color,
    shortcut_color: config.shortcut_color,
    check_color: config.check_color,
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
priv struct ActiveMenuItem {
  id : String
  node : @locus.SceneNodeId
  disabled : Bool
  mut base_visual : @locus.NodeVisual
}

///|
priv struct ActiveContextMenu {
  open_scope : @delta.OwnerScope
  scrim_scene : @locus.SceneNodeId
  panel_scene : @locus.SceneNodeId
  item_scenes : Array[@locus.SceneNodeId]
  separator_scenes : Array[@locus.SceneNodeId]
  item_by_id : Map[String, @locus.SceneNodeId]
  item_label_scenes : Map[String, @locus.SceneNodeId]
  item_shortcut_scenes : Map[String, @locus.SceneNodeId]
  item_check_scenes : Map[String, @locus.SceneNodeId]
  action_items : Array[ActiveMenuItem]
  action_index_by_id : Map[String, Int32]
  mut hovered_item_id : String?
  mut highlighted_item_id : String?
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
  priv mut config : ContextMenuConfig
  priv on_select : @delta.ScopedCallback[String, Unit]
  priv on_open : @delta.ScopedCell[(@locus.Rect, OverlayPlacement) -> Unit]
  priv on_close : @delta.ScopedCallback[OverlayDismissReason, Unit]
  priv mut active : ActiveContextMenu?
  priv mut theme_effect : @delta.EffectHandle?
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
  let on_select_slot = match on_select {
    Some(cb) => @delta.ScopedCallback::new(layer.rt, cb, owner=menu_scope)
    None => @delta.ScopedCallback::empty(layer.rt, owner=menu_scope)
  }
  let on_open_slot = match on_open {
    Some(cb) => @delta.ScopedCell::new(layer.rt, cb, owner=menu_scope)
    None => @delta.ScopedCell::empty(layer.rt, owner=menu_scope)
  }
  let on_close_slot = match on_close {
    Some(cb) => @delta.ScopedCallback::new(layer.rt, cb, owner=menu_scope)
    None => @delta.ScopedCallback::empty(layer.rt, owner=menu_scope)
  }
  let menu : ContextMenu = {
    layer,
    scope: menu_scope,
    config,
    on_select: on_select_slot,
    on_open: on_open_slot,
    on_close: on_close_slot,
    active: None,
    theme_effect: None,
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
    match menu.theme_effect {
      Some(eff) => {
        eff.dispose()
        menu.theme_effect = None
      }
      None => ()
    }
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
    ignore(self.on_close.call(reason))
  }
  true
}

///|
fn is_wide_menu_char(code : Int32) -> Bool {
  (code >= 0x1100 && code <= 0x115F) ||
  (code >= 0x2318 && code <= 0x23FF) ||
  (code >= 0x2E80 && code <= 0xA4CF) ||
  (code >= 0xAC00 && code <= 0xD7A3) ||
  (code >= 0xF900 && code <= 0xFAFF) ||
  (code >= 0xFE10 && code <= 0xFE6F) ||
  (code >= 0xFF00 && code <= 0xFF60) ||
  (code >= 0xFFE0 && code <= 0xFFE6) ||
  code >= 0x1F000
}

///|
fn estimate_menu_text_width(text : String, font_size : Double) -> Double {
  let fs = sanitize_positive(font_size, 13.0)
  let mut w = 0.0
  for ch in text {
    if is_wide_menu_char(ch.to_int()) {
      w = w + fs * 1.05
    } else {
      w = w + fs * 0.6
    }
  }
  w
}

///|
fn menu_has_checked_item(items : Array[ContextMenuItem]) -> Bool {
  for i = 0; i < items.length(); i = i + 1 {
    match items[i] {
      Action(checked=true, ..) => return true
      _ => ()
    }
  }
  false
}

///|
fn ContextMenu::measure_menu_width(
  self : ContextMenu,
  items : Array[ContextMenuItem],
  has_checked : Bool,
) -> Double {
  let cfg = self.config
  if !cfg.auto_width {
    return cfg.width
  }
  let check_extra = if has_checked { 22.0 } else { 0.0 }
  let chrome_x = cfg.padding_x * 2.0 + cfg.item_padding_x * 2.0 + check_extra
  let label_fs = cfg.text_style.font_size()
  let sc_fs = cfg.shortcut_text_style.font_size()
  let mut max_w = cfg.width
  for i = 0; i < items.length(); i = i + 1 {
    match items[i] {
      Action(label~, shortcut~, ..) => {
        let label_w = estimate_menu_text_width(label, label_fs)
        let sc_w = match shortcut {
          Some(sc) if !sc.is_empty() =>
            16.0 + estimate_menu_text_width(sc, sc_fs)
          _ => 0.0
        }
        let needed = (chrome_x + label_w + sc_w + 2.0).ceil()
        if needed > max_w {
          max_w = needed
        }
      }
      Separator(..) => ()
    }
  }
  clamp_double(max_w, cfg.width, cfg.max_width)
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
  let has_checked = menu_has_checked_item(items)
  let menu_w = self.measure_menu_width(items, has_checked)
  let total_h = self.measure_menu_height(items)
  let pref = placement.unwrap_or(cfg.placement)
  let placed = solve_overlay_layout_with_headless(
    ax,
    ay,
    aw,
    ah,
    @locus.Size::new(menu_w, total_h),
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
    shadows=cfg.shadows,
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

  let layout_pair : (@layout.LayoutEngine, @layout.LayoutNodeId)? = match
    (self.layer.layout, self.layer.root_layout) {
    (Some(eng), Some(rl)) if eng.is_alive(rl) => {
      let panel_layout = eng.create_node(
        style=@layout.flex_column()
          .with_position(@layout.Position::Absolute)
          .with_inset(
            @layout.DimensionEdges::new(
              @layout.px(0.0),
              @layout.auto_dim(),
              @layout.auto_dim(),
              @layout.px(0.0),
            ),
          )
          .with_size(
            @layout.px(panel_local_rect.width()),
            @layout.px(panel_local_rect.height()),
          )
          .with_padding(@layout.edges_xy(cfg.padding_x, cfg.padding_y)),
        user_tag=0UL,
        owner=open_scope,
      )
      ignore(eng.append_child(rl, panel_layout))
      Some((eng, panel_layout))
    }
    _ => None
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
  let separator_scenes : Array[@locus.SceneNodeId] = []
  let item_by_id : Map[String, @locus.SceneNodeId] = Map([])
  let item_label_scenes : Map[String, @locus.SceneNodeId] = Map([])
  let item_shortcut_scenes : Map[String, @locus.SceneNodeId] = Map([])
  let item_check_scenes : Map[String, @locus.SceneNodeId] = Map([])
  let action_items : Array[ActiveMenuItem] = []
  let action_index_by_id : Map[String, Int32] = Map([])
  let active : ActiveContextMenu = {
    open_scope,
    scrim_scene,
    panel_scene,
    item_scenes,
    separator_scenes,
    item_by_id,
    item_label_scenes,
    item_shortcut_scenes,
    item_check_scenes,
    action_items,
    action_index_by_id,
    hovered_item_id: None,
    highlighted_item_id: None,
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
      Action(id~, label~, shortcut~, checked~, disabled~, height~) => {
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
        let action_idx = action_items.length()
        action_items.push({ id, node: item_node, disabled, base_visual: item_vis })
        action_index_by_id.set(id, action_idx)

        match layout_pair {
          Some((eng, panel_layout)) => {
            let item_layout = eng.create_node(
              style=@layout.flex_row()
                .with_size(@layout.px(inner_w), @layout.px(h))
                .with_flex_shrink(0.0)
                .with_align_items(@layout.AlignItems::Center)
                .with_padding(@layout.edges_xy(cfg.item_padding_x, 0.0))
                .with_gap(@layout.lp_px(6.0), @layout.lp_px(0.0)),
              user_tag=item_node.to_u64(),
              owner=open_scope,
            )
            ignore(eng.append_child(panel_layout, item_layout))

            if has_checked {
              if checked {
                let check_col = if disabled {
                  cfg.disabled_text_color
                } else {
                  cfg.check_color
                }
                let check_scene = self.layer.scene.create_node(
                  visual=@locus.NodeVisual::from_text_run(
                    @locus.TextRunVisual::new(check_col),
                    pointer_events=@locus.PointerEvents::None,
                  ),
                  scope=open_scope,
                )
                ignore(self.layer.scene.append_child(item_node, check_scene))
                let check_layout = eng.create_text_node(
                  cfg.check_mark,
                  text_style=cfg.text_style,
                  style=@layout.block_style()
                    .with_width(@layout.px(16.0))
                    .with_flex_shrink(0.0),
                  user_tag=check_scene.to_u64(),
                  owner=open_scope,
                )
                ignore(eng.append_child(item_layout, check_layout))
                self.layer.track_text_node(check_layout, open_scope)
                item_check_scenes.set(id, check_scene)
              } else {
                let spacer = eng.create_node(
                  style=@layout.block_style()
                    .with_size(@layout.px(16.0), @layout.px(1.0))
                    .with_flex_shrink(0.0),
                  user_tag=0UL,
                  owner=open_scope,
                )
                ignore(eng.append_child(item_layout, spacer))
              }
            }

            if !label.is_empty() {
              let label_col = if disabled {
                cfg.disabled_text_color
              } else {
                cfg.text_color
              }
              let label_scene = self.layer.scene.create_node(
                visual=@locus.NodeVisual::from_text_run(
                  @locus.TextRunVisual::new(label_col),
                  pointer_events=@locus.PointerEvents::None,
                ),
                scope=open_scope,
              )
              ignore(self.layer.scene.append_child(item_node, label_scene))
              let label_layout = eng.create_text_node(
                label,
                text_style=cfg.text_style,
                style=@layout.block_style()
                  .with_flex_grow(1.0)
                  .with_flex_shrink(1.0)
                  .with_min_width(@layout.px(0.0)),
                user_tag=label_scene.to_u64(),
                owner=open_scope,
              )
              ignore(eng.append_child(item_layout, label_layout))
              self.layer.track_text_node(label_layout, open_scope)
              item_label_scenes.set(id, label_scene)
            } else {
              let spacer = eng.create_node(
                style=@layout.block_style()
                  .with_flex_grow(1.0)
                  .with_flex_shrink(1.0)
                  .with_min_width(@layout.px(0.0)),
                user_tag=0UL,
                owner=open_scope,
              )
              ignore(eng.append_child(item_layout, spacer))
            }

            match shortcut {
              Some(sc) if !sc.is_empty() => {
                let sc_col = if disabled {
                  cfg.disabled_text_color
                } else {
                  cfg.shortcut_color
                }
                let sc_scene = self.layer.scene.create_node(
                  visual=@locus.NodeVisual::from_text_run(
                    @locus.TextRunVisual::new(sc_col),
                    pointer_events=@locus.PointerEvents::None,
                  ),
                  scope=open_scope,
                )
                ignore(self.layer.scene.append_child(item_node, sc_scene))
                let sc_layout = eng.create_text_node(
                  sc,
                  text_style=cfg.shortcut_text_style,
                  style=@layout.block_style().with_flex_shrink(0.0),
                  user_tag=sc_scene.to_u64(),
                  owner=open_scope,
                )
                ignore(eng.append_child(item_layout, sc_layout))
                self.layer.track_text_node(sc_layout, open_scope)
                item_shortcut_scenes.set(id, sc_scene)
              }
              _ => ()
            }
          }
          None => ()
        }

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
                ignore(self.set_highlighted_internal(active, Some(id)))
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
                if active.highlighted_item_id == Some(id) {
                  ignore(self.set_highlighted_internal(active, None))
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
              self.activate_item(id)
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
        separator_scenes.push(sep_node)
        match layout_pair {
          Some((eng, panel_layout)) => {
            let sep_layout = eng.create_node(
              style=@layout.block_style()
                .with_size(@layout.px(inner_w), @layout.px(h))
                .with_flex_shrink(0.0),
              user_tag=0UL,
              owner=open_scope,
            )
            ignore(eng.append_child(panel_layout, sep_layout))
          }
          None => ()
        }
        cur_y = cur_y + h
      }
    }
  }

  self.open_count = self.open_count + 1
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
pub fn ContextMenu::item_label_scene(
  self : ContextMenu,
  id : String,
) -> @locus.SceneNodeId? {
  match self.active {
    Some(a) => a.item_label_scenes.get(id)
    None => None
  }
}

///|
pub fn ContextMenu::item_shortcut_scene(
  self : ContextMenu,
  id : String,
) -> @locus.SceneNodeId? {
  match self.active {
    Some(a) => a.item_shortcut_scenes.get(id)
    None => None
  }
}

///|
pub fn ContextMenu::item_check_scene(
  self : ContextMenu,
  id : String,
) -> @locus.SceneNodeId? {
  match self.active {
    Some(a) => a.item_check_scenes.get(id)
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
fn ContextMenu::apply_item_highlight_visual(
  self : ContextMenu,
  active : ActiveContextMenu,
  id : String,
  highlighted : Bool,
) -> Unit {
  let idx = match active.action_index_by_id.get(id) {
    Some(i) => i
    None => return
  }
  if idx < 0 || idx >= active.action_items.length() {
    return
  }
  let item = active.action_items[idx]
  if !self.layer.scene.contains(item.node) {
    return
  }
  if highlighted && !item.disabled {
    let hover_fill = if self.config.hover_color.is_transparent() {
      @locus.Paint::none()
    } else {
      @locus.Paint::solid(self.config.hover_color)
    }
    ignore(
      self.layer.scene.set_visual(
        item.node,
        @locus.NodeVisual::from_box(
          @locus.BoxVisual::new(fill=hover_fill),
          pointer_events=@locus.PointerEvents::Auto,
        ),
      ),
    )
  } else {
    ignore(self.layer.scene.set_visual(item.node, item.base_visual))
  }
}

///|
fn ContextMenu::set_highlighted_internal(
  self : ContextMenu,
  active : ActiveContextMenu,
  target_id : String?,
) -> Bool {
  match target_id {
    Some(id) =>
      match active.action_index_by_id.get(id) {
        Some(idx) if idx >= 0 &&
          idx < active.action_items.length() &&
          !active.action_items[idx].disabled => ()
        _ => return false
      }
    None => ()
  }
  let prev_id = active.highlighted_item_id
  if prev_id == target_id {
    match target_id {
      Some(id) => self.apply_item_highlight_visual(active, id, true)
      None => ()
    }
    return true
  }
  match prev_id {
    Some(pid) => self.apply_item_highlight_visual(active, pid, false)
    None => ()
  }
  active.highlighted_item_id = target_id
  match target_id {
    Some(nid) => self.apply_item_highlight_visual(active, nid, true)
    None => ()
  }
  true
}

///|
fn ContextMenu::activate_item(self : ContextMenu, id : String) -> Unit {
  self.select_count = self.select_count + 1
  self.last_selected_id = Some(id)
  if self.config.close_on_select {
    ignore(self.close_internal(ItemSelected, false))
  }
  ignore(self.on_select.call(id))
}

///|
fn find_first_enabled_item_id(items : Array[ActiveMenuItem]) -> String? {
  for i = 0; i < items.length(); i = i + 1 {
    if !items[i].disabled {
      return Some(items[i].id)
    }
  }
  None
}

///|
fn find_last_enabled_item_id(items : Array[ActiveMenuItem]) -> String? {
  for i = items.length() - 1; i >= 0; i = i - 1 {
    if !items[i].disabled {
      return Some(items[i].id)
    }
  }
  None
}

///|
fn find_stepped_enabled_item_id(
  items : Array[ActiveMenuItem],
  index_by_id : Map[String, Int32],
  current : String?,
  delta : Int32,
) -> String? {
  let len = items.length()
  if len == 0 {
    return None
  }
  let cur_idx : Int32 = match current {
    Some(cid) =>
      match index_by_id.get(cid) {
        Some(idx) if idx >= 0 && idx < len => idx
        _ => -1
      }
    None => -1
  }
  if cur_idx < 0 {
    return if delta >= 0 {
      find_first_enabled_item_id(items)
    } else {
      find_last_enabled_item_id(items)
    }
  }
  let mut idx = cur_idx
  for step = 0; step < len; step = step + 1 {
    idx = (idx + delta % len + len) % len
    if !items[idx].disabled {
      return Some(items[idx].id)
    }
  }
  None
}

///|
fn resolve_focus_navigation_target(
  focus : @focus.FocusManager,
  target : @focus.FocusId?,
) -> @focus.FocusId? {
  match target {
    Some(tid) => if focus.is_alive(tid) { Some(tid) } else { None }
    None =>
      match focus.active_domain_root() {
        Some(root) if focus.is_alive(root) => Some(root)
        _ =>
          match focus.focused() {
            Some(f) if focus.is_alive(f) => {
              let mut cur = f
              while true {
                match focus.parent(cur) {
                  Some(p) if focus.is_alive(p) => cur = p
                  _ => break
                }
              }
              Some(cur)
            }
            _ => {
              let roots = focus.root_children()
              if !roots.is_empty() && focus.is_alive(roots[0]) {
                Some(roots[0])
              } else {
                None
              }
            }
          }
      }
  }
}

///|
/// Returns the currently highlighted action item ID (coordinated across
/// keyboard navigation and pointer hover), or `None` when closed or cleared.
pub fn ContextMenu::highlighted_item_id(self : ContextMenu) -> String? {
  match self.active {
    Some(a) => a.highlighted_item_id
    None => None
  }
}

///|
/// Sets or clears the currently highlighted action item on an open menu.
///
/// Returns `true` if the menu is open and `id` is either `None` (clears
/// highlight) or an enabled action item ID; returns `false` without changing
/// highlight when closed, disposed, unknown, or targeting a disabled item.
pub fn ContextMenu::set_highlighted_item(
  self : ContextMenu,
  id : String?,
) -> Bool {
  if self.is_disposed() {
    return false
  }
  match self.active {
    Some(active) => self.set_highlighted_internal(active, id)
    None => false
  }
}

///|
/// Handles keyboard navigation on an open `ContextMenu`:
/// - `ArrowDown` / `ArrowUp` (Down/Repeat): cycles highlight across enabled
///   items, skipping separators and disabled items;
/// - `Home` / `End` (Down/Repeat): jumps to the first/last enabled item;
/// - `Enter` / `Space` (Down): activates the currently highlighted item and
///   closes if `config.close_on_select` is `true`;
/// - `Escape` (Down): dismisses the menu with `OverlayDismissReason::Programmatic`.
///
/// Returns `true` iff the menu is open and handled/consumed the key event.
pub fn ContextMenu::handle_key_event(
  self : ContextMenu,
  event : @focus.KeyEvent,
) -> Bool {
  if self.is_disposed() {
    return false
  }
  let active = match self.active {
    Some(a) => a
    None => return false
  }
  if !event.modifiers().is_empty() {
    return false
  }
  match event.key() {
    @focus.KeyCode::ArrowDown => {
      if !event.is_down_or_repeat() {
        return false
      }
      match
        find_stepped_enabled_item_id(
          active.action_items,
          active.action_index_by_id,
          active.highlighted_item_id,
          1,
        ) {
        Some(next_id) =>
          ignore(self.set_highlighted_internal(active, Some(next_id)))
        None => ()
      }
      true
    }
    @focus.KeyCode::ArrowUp => {
      if !event.is_down_or_repeat() {
        return false
      }
      match
        find_stepped_enabled_item_id(
          active.action_items,
          active.action_index_by_id,
          active.highlighted_item_id,
          -1,
        ) {
        Some(prev_id) =>
          ignore(self.set_highlighted_internal(active, Some(prev_id)))
        None => ()
      }
      true
    }
    @focus.KeyCode::Home => {
      if !event.is_down_or_repeat() {
        return false
      }
      match find_first_enabled_item_id(active.action_items) {
        Some(first_id) =>
          ignore(self.set_highlighted_internal(active, Some(first_id)))
        None => ()
      }
      true
    }
    @focus.KeyCode::End => {
      if !event.is_down_or_repeat() {
        return false
      }
      match find_last_enabled_item_id(active.action_items) {
        Some(last_id) =>
          ignore(self.set_highlighted_internal(active, Some(last_id)))
        None => ()
      }
      true
    }
    @focus.KeyCode::Enter | @focus.KeyCode::Space => {
      if event.kind() != @focus.KeyEventKind::Down {
        return false
      }
      match active.highlighted_item_id {
        Some(id) =>
          match active.action_index_by_id.get(id) {
            Some(idx) if idx >= 0 &&
              idx < active.action_items.length() &&
              !active.action_items[idx].disabled => self.activate_item(id)
            _ => ()
          }
        None => ()
      }
      true
    }
    @focus.KeyCode::Escape => {
      if event.kind() != @focus.KeyEventKind::Down {
        return false
      }
      ignore(self.close_internal(Programmatic, false))
      true
    }
    _ => false
  }
}

///|
/// Handles a bubbling `@focus.KeyEventContext` for this `ContextMenu`.
/// When handled, calls `consume()`, `prevent_default()`, and
/// `stop_propagation()` on `ctx` and returns `true`.
pub fn ContextMenu::handle_key_context(
  self : ContextMenu,
  ctx : @focus.KeyEventContext,
) -> Bool {
  if self.handle_key_event(ctx.event()) {
    ctx.consume()
    ctx.prevent_default()
    ctx.stop_propagation()
    true
  } else {
    false
  }
}

///|
/// Binds keyboard navigation for this `ContextMenu` onto `focus` via
/// `FocusManager::on_key`, automatically cleaning up when either `scope` or
/// this `ContextMenu` is disposed.
///
/// When `target` is omitted, resolves the active domain root, the root ancestor
/// of the currently focused node, or the first root focus child.
pub fn ContextMenu::bind_key_navigation(
  self : ContextMenu,
  focus : @focus.FocusManager,
  target? : @focus.FocusId,
  scope? : @delta.OwnerScope,
) -> @focus.KeyListenerId {
  if self.is_disposed() {
    return @focus.KeyListenerId::none()
  }
  let target_node = match resolve_focus_navigation_target(focus, target) {
    Some(id) => id
    None => return @focus.KeyListenerId::none()
  }
  let owner = scope.unwrap_or(self.scope)
  let binding_scope = match self.layer.rt.try_create_child_scope(owner~) {
    Some(s) => s
    None => return @focus.KeyListenerId::none()
  }
  let bid = self.next_binding_id
  self.next_binding_id = bid + 1
  if scope is Some(_) {
    self.binding_disposers.set(bid, () => binding_scope.dispose())
  }
  binding_scope.on_cleanup(() => self.binding_disposers.remove(bid))
  let lid = focus.on_key(
    target_node,
    kctx => ignore(self.handle_key_context(kctx)),
    scope=binding_scope,
  )
  if !lid.is_valid() {
    binding_scope.dispose()
    return @focus.KeyListenerId::none()
  }
  lid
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
/// Returns the current theme colors configured on this `ContextMenu`.
pub fn ContextMenu::theme_colors(self : ContextMenu) -> ContextMenuThemeColors {
  ContextMenuThemeColors::from_config(self.config)
}

///|
/// Updates `ContextMenu` theme colors in place, synchronously refreshing the
/// live panel, item backgrounds (respecting active highlight state), labels,
/// shortcuts, check marks, and separators when open with zero subtree rebuild
/// or layout invalidation.
pub fn ContextMenu::set_theme_colors(
  self : ContextMenu,
  colors : ContextMenuThemeColors,
) -> Unit {
  if self.is_disposed() {
    return
  }
  if ContextMenuThemeColors::from_config(self.config) == colors {
    return
  }
  self.config = {
    ..self.config,
    background_color: colors.background_color,
    item_color: colors.item_color,
    hover_color: colors.hover_color,
    disabled_color: colors.disabled_color,
    separator_color: colors.separator_color,
    border_color: colors.border_color,
    text_color: colors.text_color,
    disabled_text_color: colors.disabled_text_color,
    shortcut_color: colors.shortcut_color,
    check_color: colors.check_color,
  }
  match self.active {
    None => ()
    Some(active) => {
      let cfg = self.config
      if self.layer.scene.contains(active.panel_scene) {
        let panel_size = match self.layer.scene.rect(active.panel_scene) {
          Some(r) => r.size()
          None => self.layer.world_rect_to_layer_local(active.rect).size()
        }
        let clip = @locus.ClipShape::rect(
          @locus.Rect::from_origin_size(@locus.Vec2::zero(), panel_size),
        )
        ignore(
          self.layer.scene.set_visual(
            active.panel_scene,
            build_panel_visual(
              cfg.background_color,
              cfg.border_color,
              cfg.corner_radius,
              @locus.PointerEvents::Auto,
              shadows=cfg.shadows,
            ).with_clip(clip),
          ),
        )
      }
      for i = 0; i < active.action_items.length(); i = i + 1 {
        let item = active.action_items[i]
        let base_color = if item.disabled {
          cfg.disabled_color
        } else {
          cfg.item_color
        }
        let item_fill = if base_color.is_transparent() {
          @locus.Paint::none()
        } else {
          @locus.Paint::solid(base_color)
        }
        item.base_visual = @locus.NodeVisual::from_box(
          @locus.BoxVisual::new(fill=item_fill),
          pointer_events=@locus.PointerEvents::Auto,
        )
        let is_highlighted = active.highlighted_item_id == Some(item.id) &&
          !item.disabled
        self.apply_item_highlight_visual(active, item.id, is_highlighted)
        match active.item_label_scenes.get(item.id) {
          Some(label_scene) if self.layer.scene.contains(label_scene) => {
            let col = if item.disabled {
              cfg.disabled_text_color
            } else {
              cfg.text_color
            }
            ignore(
              self.layer.scene.set_visual(
                label_scene,
                @locus.NodeVisual::from_text_run(
                  @locus.TextRunVisual::new(col),
                  pointer_events=@locus.PointerEvents::None,
                ),
              ),
            )
          }
          _ => ()
        }
        match active.item_shortcut_scenes.get(item.id) {
          Some(sc_scene) if self.layer.scene.contains(sc_scene) => {
            let col = if item.disabled {
              cfg.disabled_text_color
            } else {
              cfg.shortcut_color
            }
            ignore(
              self.layer.scene.set_visual(
                sc_scene,
                @locus.NodeVisual::from_text_run(
                  @locus.TextRunVisual::new(col),
                  pointer_events=@locus.PointerEvents::None,
                ),
              ),
            )
          }
          _ => ()
        }
        match active.item_check_scenes.get(item.id) {
          Some(check_scene) if self.layer.scene.contains(check_scene) => {
            let col = if item.disabled {
              cfg.disabled_text_color
            } else {
              cfg.check_color
            }
            ignore(
              self.layer.scene.set_visual(
                check_scene,
                @locus.NodeVisual::from_text_run(
                  @locus.TextRunVisual::new(col),
                  pointer_events=@locus.PointerEvents::None,
                ),
              ),
            )
          }
          _ => ()
        }
      }
      for i = 0; i < active.separator_scenes.length(); i = i + 1 {
        let sep_node = active.separator_scenes[i]
        if self.layer.scene.contains(sep_node) {
          ignore(
            self.layer.scene.set_visual(
              sep_node,
              @locus.NodeVisual::from_box(
                @locus.BoxVisual::solid(cfg.separator_color),
                pointer_events=@locus.PointerEvents::None,
              ),
            ),
          )
        }
      }
    }
  }
}

///|
/// Reactively binds this `ContextMenu`'s theme colors inside its `OwnerScope`.
/// Calling `bind_theme_colors` again disposes the previous binding effect.
pub fn ContextMenu::bind_theme_colors(
  self : ContextMenu,
  get_colors : () -> ContextMenuThemeColors,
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
