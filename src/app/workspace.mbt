///|
/// Total row count of the high-density virtualized table in `APP_KIND_WORKSPACE`.
pub const WORKSPACE_ROW_COUNT : Int32 = 100000

///|
/// Fixed geometry constants for `APP_KIND_WORKSPACE` (deterministic across all hosts).
pub const WORKSPACE_STATUS_BAR_HEIGHT : Double = 32.0

///|
pub const WORKSPACE_TOOLBAR_HEIGHT : Double = 36.0

///|
pub const WORKSPACE_TABLE_HEADER_HEIGHT : Double = 28.0

///|
pub const WORKSPACE_TABLE_ROW_HEIGHT : Double = 36.0

///|
pub const WORKSPACE_SPLIT_INITIAL_WIDTH : Double = 220.0

///|
pub const WORKSPACE_SPLIT_DIVIDER_WIDTH : Double = 8.0

///|
pub const WORKSPACE_SPLIT_MIN_FIRST : Double = 120.0

///|
pub const WORKSPACE_SPLIT_MIN_SECOND : Double = 320.0

///|
pub const WORKSPACE_TABLE_OVERSCAN : Int32 = 2

///|
/// Fixed geometry constants for the left-pane rounded-clipped scrolling `DropDock`.
pub const WORKSPACE_DROP_DOCK_HEIGHT : Double = 180.0

///|
pub const WORKSPACE_DROP_DOCK_RADIUS : Double = 24.0

///|
pub const WORKSPACE_DROP_DOCK_MAX_SCROLL : Double = 200.0

///|
pub const WORKSPACE_DROP_CARD_INSET_X : Double = 4.0

///|
/// Deterministic command IDs for `APP_KIND_WORKSPACE`'s declarative application menu bar.
pub const WORKSPACE_CMD_NEW_ITEM : Int32 = 101

///|
pub const WORKSPACE_CMD_SAVE : Int32 = 102

///|
pub const WORKSPACE_CMD_EXPORT_CSV : Int32 = 103

///|
pub const WORKSPACE_CMD_TOGGLE_AUTO_SAVE : Int32 = 104

///|
pub const WORKSPACE_CMD_TOGGLE_SAVE_ENABLED : Int32 = 105

///|
pub const WORKSPACE_CMD_RESET_SPLIT : Int32 = 106

///|
pub const WORKSPACE_CMD_OPEN_MODAL : Int32 = 107

///|
pub const WORKSPACE_CMD_DISMISS_MODAL : Int32 = 108

///|
/// Public showcase `ImageId` rendered in `APP_KIND_WORKSPACE`'s toolbar image slot.
/// Unregistered IDs are safely no-op on native hosts; registering an RGBA8 texture
/// with this ID triggers real GPU/CG/Direct2D bitmap upload and rasterization.
pub const WORKSPACE_SHOWCASE_IMAGE_ID : Int32 = 1001

///|
fn workspace_menu_items() -> Array[@widgets.ContextMenuItem] {
  [
    @widgets.ContextMenuItem::action(
      "pin-row",
      "Pin Active Row",
      shortcut=Some("Cmd+P"),
      checked=true,
    ),
    @widgets.ContextMenuItem::action(
      "open-modal",
      "Open Confirm Dialog",
      shortcut=Some("Cmd+Shift+M"),
    ),
    @widgets.ContextMenuItem::separator(),
    @widgets.ContextMenuItem::action(
      "reset-split",
      "Reset Split Pane",
      shortcut=Some("Cmd+Shift+R"),
    ),
  ]
}

///|
fn make_workspace_tree_roots() -> Array[@virtual.TreeNodeInput[String, String]] {
  let archive_children : Array[@virtual.TreeNodeInput[String, String]] = []
  for i = 0; i < 13; i = i + 1 {
    archive_children.push(
      @virtual.TreeNodeInput::new(
        key="archive-" + i.to_string(),
        data="Archive " + i.to_string(),
      ),
    )
  }
  [
    @virtual.TreeNodeInput::new(
      key="folder-workspace",
      data="Workspace",
      expanded=true,
      children=[
        @virtual.TreeNodeInput::new(key="item-inbox", data="Inbox"),
        @virtual.TreeNodeInput::new(key="item-tasks", data="Tasks"),
        @virtual.TreeNodeInput::new(key="item-docs", data="Docs"),
        @virtual.TreeNodeInput::new(key="item-notes", data="Notes"),
      ],
    ),
    @virtual.TreeNodeInput::new(
      key="folder-systems",
      data="Systems",
      expanded=true,
      children=[
        @virtual.TreeNodeInput::new(key="item-coretext", data="CoreText"),
        @virtual.TreeNodeInput::new(key="item-dwrite", data="DirectWrite"),
        @virtual.TreeNodeInput::new(key="item-imm32", data="IMM32"),
        @virtual.TreeNodeInput::new(key="item-metal", data="Metal/D2D"),
      ],
    ),
    @virtual.TreeNodeInput::new(
      key="folder-archive",
      data="Archive",
      expanded=false,
      children=archive_children,
    ),
  ]
}

///|
fn clamp_workspace_dim(v : Double, min_v : Double) -> Double {
  if v < min_v {
    min_v
  } else {
    v
  }
}

///|
fn compute_left_pane_heights(pane_a_h : Double) -> (Double, Double) {
  if pane_a_h >= WORKSPACE_DROP_DOCK_HEIGHT + 64.0 {
    (pane_a_h - WORKSPACE_DROP_DOCK_HEIGHT, WORKSPACE_DROP_DOCK_HEIGHT)
  } else {
    let dock_h = clamp_workspace_dim(pane_a_h * 0.35, 40.0)
    (clamp_workspace_dim(pane_a_h - dock_h, 40.0), dock_h)
  }
}

///|
fn clamp_drop_dock_scroll(y : Double) -> Double {
  if y.is_nan() || y.is_inf() || y <= 0.0 {
    0.0
  } else if y > WORKSPACE_DROP_DOCK_MAX_SCROLL {
    WORKSPACE_DROP_DOCK_MAX_SCROLL
  } else {
    y
  }
}

///|
fn make_drop_dock_visual(w : Double, h : Double) -> @locus.NodeVisual {
  @locus.NodeVisual::from_box(
    @locus.BoxVisual::solid(
      @locus.Color::from_rgb8(226, 232, 240),
      radii=@locus.CornerRadii::uniform(WORKSPACE_DROP_DOCK_RADIUS),
    ),
    clip=@locus.ClipShape::rounded_rect(
      @locus.RoundedRect::uniform(
        @locus.Rect::new(0.0, 0.0, w, h),
        WORKSPACE_DROP_DOCK_RADIUS,
      ),
    ),
  )
}

///|
fn make_drop_card_visual(highlighted : Bool) -> @locus.NodeVisual {
  if highlighted {
    @locus.NodeVisual::from_box(
      @locus.BoxVisual::new(
        fill=@locus.Paint::solid(@locus.Color::from_rgb8(59, 130, 246)),
        stroke=Some(
          @locus.StrokeStyle::solid(2.0, @locus.Color::from_rgb8(29, 78, 216)),
        ),
      ),
    )
  } else {
    @locus.NodeVisual::from_box(
      @locus.BoxVisual::new(
        fill=@locus.Paint::solid(@locus.Color::from_rgb8(238, 242, 247)),
        stroke=Some(
          @locus.StrokeStyle::solid(1.0, @locus.Color::from_rgb8(148, 163, 184)),
        ),
      ),
    )
  }
}

///|
fn make_toolbar_gradient_visual() -> @locus.NodeVisual {
  let grad = @locus.Paint::linear_gradient(
    @locus.Vec2::new(0.0, 0.0),
    @locus.Vec2::new(720.0, 0.0),
    [
      @locus.GradientStop::new(0.0, @locus.Color::from_rgb8(219, 234, 254)),
      @locus.GradientStop::new(0.5, @locus.Color::from_rgb8(238, 242, 255)),
      @locus.GradientStop::new(1.0, @locus.Color::from_rgb8(252, 231, 214)),
    ],
  )
  @locus.NodeVisual::from_box(@locus.BoxVisual::new(fill=grad))
}

///|
fn make_radial_badge_visual() -> @locus.NodeVisual {
  let grad = @locus.Paint::radial_gradient(@locus.Vec2::new(14.0, 14.0), 14.0, [
    @locus.GradientStop::new(0.0, @locus.Color::from_rgb8(254, 240, 138)),
    @locus.GradientStop::new(0.55, @locus.Color::from_rgb8(249, 115, 22)),
    @locus.GradientStop::new(1.0, @locus.Color::from_rgb8(154, 52, 18)),
  ])
  @locus.NodeVisual::from_box(
    @locus.BoxVisual::new(fill=grad, radii=@locus.CornerRadii::uniform(14.0)),
    pointer_events=@locus.PointerEvents::None,
  )
}

///|
fn make_bezier_icon_visual() -> @locus.NodeVisual {
  let pb = @locus.VectorPathBuilder::new()
  pb.move_to(@locus.Vec2::new(14.0, 2.0))
  pb.cubic_to(
    @locus.Vec2::new(21.0, 4.0),
    @locus.Vec2::new(25.0, 9.0),
    @locus.Vec2::new(26.0, 14.0),
  )
  pb.quad_to(@locus.Vec2::new(23.0, 23.0), @locus.Vec2::new(14.0, 26.0))
  pb.cubic_to(
    @locus.Vec2::new(7.0, 24.0),
    @locus.Vec2::new(3.0, 19.0),
    @locus.Vec2::new(2.0, 14.0),
  )
  pb.quad_to(@locus.Vec2::new(5.0, 5.0), @locus.Vec2::new(14.0, 2.0))
  pb.close()
  @locus.NodeVisual::from_path(
    @locus.PathVisual::new(
      pb.build(),
      fill=@locus.Paint::solid(@locus.Color::from_rgb8(37, 99, 235)),
      stroke=Some(
        @locus.StrokeStyle::solid(1.5, @locus.Color::from_rgb8(15, 23, 42)),
      ),
    ),
    pointer_events=@locus.PointerEvents::None,
  )
}

///|
fn make_chart_clip_path() -> @locus.VectorPath {
  let pb = @locus.VectorPathBuilder::new()
  pb.move_to(@locus.Vec2::new(0.0, 28.0))
  pb.line_to(@locus.Vec2::new(16.0, 4.0))
  pb.quad_to(@locus.Vec2::new(44.0, 0.0), @locus.Vec2::new(72.0, 4.0))
  pb.line_to(@locus.Vec2::new(88.0, 28.0))
  pb.close()
  pb.build()
}

///|
fn make_chart_card_visual() -> @locus.NodeVisual {
  @locus.NodeVisual::from_box(
    @locus.BoxVisual::solid(
      @locus.Color::from_rgb8(248, 250, 252),
      stroke=Some(
        @locus.StrokeStyle::solid(1.0, @locus.Color::from_rgb8(148, 163, 184)),
      ),
    ),
    clip=@locus.ClipShape::path(make_chart_clip_path()),
    pointer_events=@locus.PointerEvents::None,
  )
}

///|
fn make_chart_area_path_visual() -> @locus.NodeVisual {
  let full_rect_path = @locus.VectorPath::from_rect(
    @locus.Rect::new(0.0, 0.0, 88.0, 28.0),
  )
  @locus.NodeVisual::from_path(
    @locus.PathVisual::filled(
      full_rect_path,
      @locus.Paint::solid(@locus.Color::from_rgb8(16, 185, 129)),
    ),
    pointer_events=@locus.PointerEvents::None,
  )
}

///|
fn make_chart_sparkline_path_visual() -> @locus.NodeVisual {
  let pb = @locus.VectorPathBuilder::new()
  pb.move_to(@locus.Vec2::new(6.0, 23.0))
  pb.cubic_to(
    @locus.Vec2::new(22.0, 10.0),
    @locus.Vec2::new(36.0, 24.0),
    @locus.Vec2::new(50.0, 13.0),
  )
  pb.quad_to(@locus.Vec2::new(66.0, 5.0), @locus.Vec2::new(82.0, 18.0))
  @locus.NodeVisual::from_path(
    @locus.PathVisual::stroked(
      pb.build(),
      @locus.StrokeStyle::solid(
        2.0,
        @locus.Color::from_rgb8(30, 58, 138),
        cap=@locus.StrokeCap::Round,
        join=@locus.StrokeJoin::Round,
      ),
    ),
    pointer_events=@locus.PointerEvents::None,
  )
}

///|
/// Builds the 16×16 straight non-premultiplied RGBA8 Prism toolbar emblem for
/// `WORKSPACE_SHOWCASE_IMAGE_ID` (`1001`): faceted indigo/violet prism shield
/// with a vivid magenta jewel core (`rgb(236, 36, 164)`) centered over `(5..10, 5..10)`
/// so both human visual inspection in `prism_demo_app` and existing center-pixel
/// showcase regressions render crisp, non-blank pixels without manual C registration.
fn make_showcase_icon_rgba8() -> Bytes {
  let w = 16
  let h = 16
  let buf = Buffer(capacity=w * h * 4)
  for y = 0; y < h; y = y + 1 {
    for x = 0; x < w; x = x + 1 {
      let dx = {
        let v = 2 * x - 15
        if v < 0 { -v } else { v }
      }
      let dy = {
        let v = 2 * y - 15
        if v < 0 { -v } else { v }
      }
      let d = dx + dy
      let (r, g, b) : (Byte, Byte, Byte) = if d <= 10 {
        (b'\xEC', b'\x24', b'\xA4')
      } else if d <= 16 {
        if x + y < 15 {
          (b'\xA8', b'\x34', b'\xE8')
        } else {
          (b'\x7C', b'\x3A', b'\xED')
        }
      } else if d <= 22 {
        if y < 8 {
          (b'\x43', b'\x38', b'\xCA')
        } else {
          (b'\x31', b'\x2E', b'\x81')
        }
      } else {
        (b'\x1E', b'\x1B', b'\x4B')
      }
      buf.write_byte(r)
      buf.write_byte(g)
      buf.write_byte(b)
      buf.write_byte(b'\xFF')
    }
  }
  buf.to_bytes()
}

///|
fn make_showcase_image_visual() -> @locus.NodeVisual {
  @locus.NodeVisual::from_image(
    @locus.ImageVisual::new(
      @locus.ImageId::from_raw(WORKSPACE_SHOWCASE_IMAGE_ID),
      fit=@locus.ImageFit::Cover,
      radii=@locus.CornerRadii::uniform(6.0),
    ),
    pointer_events=@locus.PointerEvents::None,
  )
}

///|
fn make_overlay_shadows(
  dy : Double,
  blur : Double,
  spread : Double,
  alpha : Double,
) -> Array[@locus.BoxShadow] {
  [
    @locus.BoxShadow::new(
      @locus.Vec2::new(0.0, dy),
      blur,
      spread,
      @locus.Color::from_rgba(0.06, 0.09, 0.16, alpha),
    ),
  ]
}

///|
/// Business root #4 (`APP_KIND_WORKSPACE`):
/// High-density desktop workbench aggregating `@focus`, `@editor`, `@virtual`,
/// and `@widgets` inside `AppSession`:
/// - Horizontal `SplitPane` (`initial_size=220`, `divider_size=8`, `ResizeEW`)
///   - Left pane: collapsible `VirtualTree` navigation tree (`24` nodes, `11` initially visible)
///   - Right pane:
///     - Top toolbar (`36px`: `"Modal"`, `"Reorder"`, `"Menu"` buttons)
///     - `ScrollView(delegate_scroll_offset=true)` wrapping a `100,000`-row
///       `VirtualTable` (`header=28px`, `row_height=36px`, `overscan=2`):
///       - Even rows (`key % 2 == 0`): embedded self-drawn `TextEditorView`
///         (`IBeam` cursor, auto-pinned on focus/composition to survive reorder & offscreen scroll)
///       - Odd rows (`key % 2 == 1`): interactive `"Inspect"` action cell (`PointingHand` cursor)
/// - Right-click `ContextMenu` on the table and centered modal confirm dialog with
///   `@focus.FocusManager::push_trap` (`Tab`/`Shift+Tab` trapped, `Escape` dismisses)
/// - Bottom status bar (`32px`) with reactive summary text and `"Status"` button
/// - Unified `WorkspaceSnapshot` provider for cross-host deterministic replay verification.
pub fn workspace_app_root(ctx : ViewCtx) -> Unit {
  let core = ctx.core
  let rt = core.rt
  let scheduler = core.scheduler
  let layout = core.layout
  let scene = core.scene
  let router = core.router
  let focus = core.focus
  let a11y = core.a11y
  let menu_bar = core.menu_bar
  let drop_router = core.drop_router
  let cursors = core.cursors
  let root_owner = ctx.owner
  let row_a11y_nodes : Map[Int32, (@a11y.A11yNodeId, @delta.Atom[Int32])] = Map([],
  )
  let row_a11y_cells : Map[Int32, Array[@a11y.A11yNodeId]] = Map([])
  let tree_item_a11y_entries : Map[
    String,
    (
      @a11y.A11yNodeId,
      @delta.Atom[String],
      @delta.Atom[Int32],
      @delta.Atom[Int32],
      @delta.Atom[Bool],
      @delta.Atom[Bool],
    ),
  ] = Map([])
  let menu_a11y_scope_ref : Ref[@delta.OwnerScope?] = Ref(None)

  let init_w = core.viewport_w.peek()
  let init_h = core.viewport_h.peek()
  let init_body_h = clamp_workspace_dim(
    init_h - WORKSPACE_STATUS_BAR_HEIGHT,
    120.0,
  )

  let modal_open = ctx.atom(false)
  let modal_confirm_count = ctx.atom(0)
  let last_menu_action = ctx.atom("")
  let inspect_clicks = ctx.atom(0)
  let app_menu_command_count = ctx.atom(0)
  let last_app_menu_command_id = ctx.atom(0)
  let menu_can_save = ctx.atom(true)
  let menu_auto_save_checked = ctx.atom(false)
  let menu_rebuild_count = ctx.atom(0)
  let drop_dock_scroll_y = ctx.atom(0.0)
  let drop_count = ctx.atom(0)
  let last_drop_zone = ctx.atom("")
  let drop_files_hot = ctx.atom(false)
  let drop_text_hot = ctx.atom(false)
  let drop_hidden_hot = ctx.atom(false)
  let active_row_key : Ref[Int32] = Ref(0)
  let pinned_row_key : Ref[Int32] = Ref(0)
  let row_mount_counts : Map[Int32, Int32] = Map([])
  let row_saved_texts : Map[Int32, String] = Map([])
  let mounted_editors : Map[Int32, (@focus.FocusId, @editor.TextEditorView)] = Map([],
  )

  let row_ids : Array[Int32] = Array(capacity=WORKSPACE_ROW_COUNT)
  for i = 0; i < WORKSPACE_ROW_COUNT; i = i + 1 {
    row_ids.push(i)
  }
  let table_items = root_owner.with_scope(() => @delta.rx_list(rt, row_ids))

  // References populated during construction for cross-widget coordination.
  let split_ref : Ref[@widgets.SplitPane?] = Ref(None)
  let tree_ref : Ref[@virtual.VirtualTree[String, String]?] = Ref(None)
  let dock_layout_ref : Ref[@layout.LayoutNodeId?] = Ref(None)
  let dock_scene_ref : Ref[@locus.SceneNodeId?] = Ref(None)
  let drop_files_scene_ref : Ref[@locus.SceneNodeId?] = Ref(None)
  let drop_text_scene_ref : Ref[@locus.SceneNodeId?] = Ref(None)
  let drop_hidden_scene_ref : Ref[@locus.SceneNodeId?] = Ref(None)
  let table_scroll_ref : Ref[@widgets.ScrollView?] = Ref(None)
  let table_ref : Ref[@virtual.VirtualTable[Int32, Int32]?] = Ref(None)
  let menu_ref : Ref[@widgets.ContextMenu?] = Ref(None)
  let tooltip_ref : Ref[@widgets.Tooltip?] = Ref(None)
  let overlay_ref : Ref[@widgets.OverlayLayer?] = Ref(None)
  let btn_modal_scene_ref : Ref[@locus.SceneNodeId?] = Ref(None)
  let btn_reorder_scene_ref : Ref[@locus.SceneNodeId?] = Ref(None)
  let btn_menu_scene_ref : Ref[@locus.SceneNodeId?] = Ref(None)

  let sync_pane_sizes = (geom : @widgets.SplitPaneGeometry) => {
    let pa_w = clamp_workspace_dim(geom.first_rect.width(), 0.0)
    let pa_h = clamp_workspace_dim(geom.first_rect.height(), 0.0)
    let (tree_h, dock_h) = compute_left_pane_heights(pa_h)
    let pb_w = clamp_workspace_dim(geom.second_rect.width(), 0.0)
    let pb_h = clamp_workspace_dim(geom.second_rect.height(), 0.0)
    let table_h = clamp_workspace_dim(pb_h - WORKSPACE_TOOLBAR_HEIGHT, 64.0)
    match tree_ref.val {
      Some(t) if !t.is_disposed() => t.set_viewport_size(pa_w, tree_h)
      _ => ()
    }
    match dock_layout_ref.val {
      Some(dl) if layout.is_alive(dl) =>
        ignore(
          layout.set_style(
            dl,
            @layout.block_style()
            .with_size(@layout.px(pa_w), @layout.px(dock_h))
            .with_flex_shrink(0.0),
          ),
        )
      _ => ()
    }
    match dock_scene_ref.val {
      Some(ds) if scene.contains(ds) =>
        ignore(scene.set_visual(ds, make_drop_dock_visual(pa_w, dock_h)))
      _ => ()
    }
    let card_w = clamp_workspace_dim(
      pa_w - 2.0 * WORKSPACE_DROP_CARD_INSET_X,
      20.0,
    )
    match drop_files_scene_ref.val {
      Some(s) if scene.contains(s) =>
        ignore(
          scene.set_rect(
            s,
            @locus.Rect::new(WORKSPACE_DROP_CARD_INSET_X, 0.0, card_w, 80.0),
          ),
        )
      _ => ()
    }
    match drop_text_scene_ref.val {
      Some(s) if scene.contains(s) =>
        ignore(
          scene.set_rect(
            s,
            @locus.Rect::new(WORKSPACE_DROP_CARD_INSET_X, 92.0, card_w, 84.0),
          ),
        )
      _ => ()
    }
    match drop_hidden_scene_ref.val {
      Some(s) if scene.contains(s) =>
        ignore(
          scene.set_rect(
            s,
            @locus.Rect::new(WORKSPACE_DROP_CARD_INSET_X, 220.0, card_w, 84.0),
          ),
        )
      _ => ()
    }
    match table_scroll_ref.val {
      Some(sv) if !sv.is_disposed() => sv.set_viewport_size(pb_w, table_h)
      _ => ()
    }
    match table_ref.val {
      Some(tb) if !tb.is_disposed() => tb.set_viewport_size(pb_w, table_h)
      _ => ()
    }
    match overlay_ref.val {
      Some(ol) if !ol.is_disposed() =>
        ol.set_viewport(
          @locus.Rect::new(
            0.0,
            0.0,
            core.viewport_w.peek(),
            core.viewport_h.peek(),
          ),
        )
      _ => ()
    }
  }

  let label_style = @layout.TextStyle::new(font_size=13.0)
  let header_style = @layout.TextStyle::new(
    font_size=13.0,
    font_weight=@layout.FontWeight::bold(),
  )
  let btn_style = @layout.TextStyle::new(
    font_size=12.0,
    font_weight=@layout.FontWeight::bold(),
  )
  let text_dark = @locus.Color::from_rgb8(15, 23, 42)
  let text_muted = @locus.Color::from_rgb8(71, 85, 105)
  let surface_bg = @locus.Color::from_rgb8(248, 250, 252)
  let status_bg = @locus.Color::from_rgb8(226, 232, 240)
  let row_even_bg = @locus.Color::white()
  let row_odd_bg = @locus.Color::from_rgb8(248, 250, 252)
  let action_bg = @locus.Color::from_rgb8(219, 234, 254)
  let header_bg = @locus.Color::from_rgb8(226, 232, 240)

  // Focus ring logical order:
  // tree-root -> btn-modal -> btn-reorder -> btn-menu -> table_focus_group (editor-row-0) -> btn-status
  let tree_focus_id = focus.register_node(
    focusable=true,
    tab_index=0,
    key="tree-root",
    scope=root_owner,
  )
  let btn_modal_focus = focus.register_node(
    focusable=true,
    tab_index=0,
    key="btn-modal",
    scope=root_owner,
  )
  let btn_reorder_focus = focus.register_node(
    focusable=true,
    tab_index=0,
    key="btn-reorder",
    scope=root_owner,
  )
  let btn_menu_focus = focus.register_node(
    focusable=true,
    tab_index=0,
    key="btn-menu",
    scope=root_owner,
  )
  let table_focus_group = focus.register_node(
    focusable=false,
    key="table-group",
    scope=root_owner,
  )
  let btn_status_focus = focus.register_node(
    focusable=true,
    tab_index=0,
    key="btn-status",
    scope=root_owner,
  )

  // Root full-viewport flex column container.
  let root_box = box(ctx)
    ..bind_style(() => {
      @layout.flex_column().with_size(
        @layout.px(ctx.viewport_width()),
        @layout.px(ctx.viewport_height()),
      )
    })
    ..background(surface_bg)

  root_box.children(root_body => {
    // 1. Main body container holding horizontal SplitPane.
    let main_box = box(root_body)..bind_style(() => {
      let body_h = clamp_workspace_dim(
        ctx.viewport_height() - WORKSPACE_STATUS_BAR_HEIGHT,
        120.0,
      )
      @layout.flex_column().with_size(
        @layout.px(ctx.viewport_width()),
        @layout.px(body_h),
      )
    })
    let split = @widgets.SplitPane::try_new(
      rt,
      layout,
      scene,
      router,
      owner=root_owner,
      config=@widgets.SplitPaneConfig::new(
        direction=@widgets.SplitDirection::Horizontal,
        width=init_w,
        height=init_body_h,
        initial_size=WORKSPACE_SPLIT_INITIAL_WIDTH,
        default_size=Some(WORKSPACE_SPLIT_INITIAL_WIDTH),
        min_first=WORKSPACE_SPLIT_MIN_FIRST,
        min_second=WORKSPACE_SPLIT_MIN_SECOND,
        divider_size=WORKSPACE_SPLIT_DIVIDER_WIDTH,
        clip_panes=true,
        divider_color=@locus.Color::from_rgb8(148, 163, 184),
      ),
      parent_layout=main_box.layout_node(),
      parent_scene=main_box.scene_node(),
      cursors~,
      on_change=Some(sync_pane_sizes),
    ).unwrap()
    split_ref.val = Some(split)
    let split_a11y = a11y.register_node(
      @a11y.A11yNodeOptions::new(
        @a11y.A11yRole::SplitGroup,
        name="Workspace Split",
        scene_node=split.root_scene(),
      ),
      parent=a11y.root_id(),
    )
    let tree_list_a11y = a11y.register_node(
      @a11y.A11yNodeOptions::new(
        @a11y.A11yRole::List,
        name="Navigation Tree",
        action_mask=@a11y.A11Y_ACTION_MASK_FOCUS,
        row_count=11,
        focus_node=tree_focus_id,
      ),
      parent=split_a11y,
      on_action=act => {
        match act {
          Focus => focus.focus(tree_focus_id)
          _ => false
        }
      },
    )
    root_owner.on_cleanup(() => ignore(a11y.unregister_node(split_a11y)))
    core.register_pre_a11y_hook(root_owner, () => {
      match tree_ref.val {
        Some(t) if !t.is_disposed() =>
          ignore(
            a11y.set_table_metrics(tree_list_a11y, row_count=t.visible_count()),
          )
        _ => ()
      }
      for _, entry in tree_item_a11y_entries {
        let (aid, data_a, idx_a, depth_a, has_a, exp_a) = entry
        let d_has = has_a.peek()
        let d_exp = exp_a.peek()
        ignore(a11y.set_name(aid, data_a.peek()))
        ignore(
          a11y.set_table_metrics(
            aid,
            row_index=idx_a.peek(),
            tree_level=depth_a.peek(),
          ),
        )
        ignore(a11y.set_expandable(aid, d_has))
        ignore(a11y.set_expanded(aid, d_has && d_exp))
        let mask = @a11y.A11Y_ACTION_MASK_FOCUS |
          @a11y.A11Y_ACTION_MASK_SCROLL_INTO_VIEW |
          (if d_has { @a11y.A11Y_ACTION_MASK_EXPAND_COLLAPSE } else { 0 })
        ignore(a11y.set_action_mask(aid, mask))
      }
      for row_key, r_entry in row_a11y_nodes {
        let (row_aid, idx_a) = r_entry
        let cur_idx = idx_a.peek()
        ignore(a11y.set_table_metrics(row_aid, row_index=cur_idx))
        match row_a11y_cells.get(row_key) {
          Some(cs) =>
            for cid in cs {
              ignore(a11y.set_table_metrics(cid, row_index=cur_idx))
            }
          None => ()
        }
      }
    })
    split.bind_container_size(() => {
      (
        ctx.viewport_width(),
        clamp_workspace_dim(
          ctx.viewport_height() - WORKSPACE_STATUS_BAR_HEIGHT,
          120.0,
        ),
      )
    })

    // 1a. Left pane: collapsible VirtualTree navigation tree + bottom rounded-clipped DropDock.
    let pane_a_w = split.pane_a_width()
    let pane_a_h = split.pane_a_height()
    let (init_tree_h, init_dock_h) = compute_left_pane_heights(pane_a_h)
    let tree = @virtual.VirtualTree::try_new(
      rt,
      layout,
      scene,
      roots=make_workspace_tree_roots(),
      owner=root_owner,
      config=@virtual.VirtualTreeConfig::new(
        viewport_width=pane_a_w,
        viewport_height=init_tree_h,
        default_row_height=28.0,
        overscan=2,
        indent_width=14.0,
      ),
      parent_layout=split.pane_a_layout(),
      parent_scene=split.pane_a_scene(),
      render_row=tctx => {
        let key = tctx.key
        let row_bg = scene.create_node(
          visual=@locus.NodeVisual::from_box(
            @locus.BoxVisual::solid(@locus.Color::from_rgb8(241, 245, 249)),
          ),
          scope=tctx.scope,
        )
        ignore(scene.append_child(tctx.content_scene, row_bg))
        let row_l = layout.create_node(
          style=@layout.flex_row()
            .with_size(@layout.px(200.0), @layout.px(28.0))
            .with_align_items(@layout.AlignItems::Center)
            .with_padding(@layout.edges_xy(8.0, 2.0)),
          user_tag=row_bg.to_u64(),
          owner=tctx.scope,
        )
        ignore(layout.append_child(tctx.content_layout, row_l))
        ignore(
          cursors.set_cursor(
            row_bg,
            @wire.CursorKind::PointingHand,
            scope=tctx.scope,
          ),
        )
        let txt_s = scene.create_node(
          visual=@locus.NodeVisual::from_text_run(
            @locus.TextRunVisual::new(text_dark),
            pointer_events=@locus.PointerEvents::None,
          ),
          scope=tctx.scope,
        )
        ignore(scene.append_child(row_bg, txt_s))
        let txt_l = layout.create_text_node(
          "",
          text_style=label_style,
          style=@layout.block_style().with_height(@layout.px(20.0)),
          user_tag=txt_s.to_u64(),
          owner=tctx.scope,
        )
        core.track_text_node(txt_l, tctx.scope)
        ignore(layout.append_child(row_l, txt_l))
        ignore(
          layout.bind_text(txt_l, scheduler~, () => {
            let prefix = if tctx.has_children.get() {
              if tctx.expanded.get() {
                "[-] "
              } else {
                "[+] "
              }
            } else {
              "  - "
            }
            (prefix + tctx.data.get(), label_style)
          }),
        )
        ignore(
          router.on(
            row_bg,
            @locus.PointerEventKind::Down,
            ev => {
              if ev.event().button() == @locus.MouseButton::Left {
                ignore(focus.focus(tree_focus_id))
                if tctx.has_children.peek() {
                  match tree_ref.val {
                    Some(t) if !t.is_disposed() =>
                      ignore(t.toggle_expanded(key))
                    _ => ()
                  }
                }
              }
            },
            scope=tctx.scope,
          ),
        )
        let has_kids0 = tctx.has_children.peek()
        let exp0 = tctx.expanded.peek()
        let init_tree_state = (if has_kids0 {
            @a11y.A11Y_STATE_EXPANDABLE
          } else {
            0
          }) |
          (if has_kids0 && exp0 { @a11y.A11Y_STATE_EXPANDED } else { 0 })
        let init_tree_actions = @a11y.A11Y_ACTION_MASK_FOCUS |
          @a11y.A11Y_ACTION_MASK_SCROLL_INTO_VIEW |
          (if has_kids0 { @a11y.A11Y_ACTION_MASK_EXPAND_COLLAPSE } else { 0 })
        let tree_item_a11y = a11y.register_node(
          @a11y.A11yNodeOptions::new(
            @a11y.A11yRole::TreeItem,
            name=tctx.data.peek(),
            state_flags=init_tree_state,
            action_mask=init_tree_actions,
            row_index=tctx.index.peek(),
            tree_level=tctx.depth.peek(),
            scene_node=row_bg,
          ),
          parent=tree_list_a11y,
          on_action=act => {
            match act {
              Focus => focus.focus(tree_focus_id)
              ExpandCollapse =>
                if tctx.has_children.peek() {
                  match tree_ref.val {
                    Some(t) if !t.is_disposed() =>
                      match t.toggle_expanded(key) {
                        Ok(_) => true
                        Err(_) => false
                      }
                    _ => false
                  }
                } else {
                  false
                }
              ScrollIntoView =>
                match tree_ref.val {
                  Some(t) if !t.is_disposed() =>
                    match t.visible_index_of(key) {
                      Some(vi) => {
                        ignore(
                          t.set_scroll_offset(t.scroll_x(), t.row_offset(vi)),
                        )
                        true
                      }
                      None => false
                    }
                  _ => false
                }
              _ => false
            }
          },
        )
        if tree_item_a11y.is_valid() {
          tree_item_a11y_entries.set(
            key,
            (
              tree_item_a11y,
              tctx.data,
              tctx.index,
              tctx.depth,
              tctx.has_children,
              tctx.expanded,
            ),
          )
          tctx.scope.on_cleanup(() => {
            tree_item_a11y_entries.remove(key)
            ignore(a11y.unregister_node(tree_item_a11y))
          })
        }
      },
    ).unwrap()
    tree_ref.val = Some(tree)
    ignore(focus.set_scene_node(tree_focus_id, Some(tree.viewport_scene())))

    // 1a-ii. Bottom of left pane: rounded-clipped scrolling DropDock (not itself a DropTarget).
    let dock_scene = scene.create_node(
      visual=make_drop_dock_visual(pane_a_w, init_dock_h),
      scope=root_owner,
    )
    ignore(scene.append_child(split.pane_a_scene(), dock_scene))
    let dock_layout = layout.create_node(
      style=@layout.block_style()
        .with_size(@layout.px(pane_a_w), @layout.px(init_dock_h))
        .with_flex_shrink(0.0),
      user_tag=dock_scene.to_u64(),
      owner=root_owner,
    )
    ignore(layout.append_child(split.pane_a_layout(), dock_layout))
    dock_layout_ref.val = Some(dock_layout)
    dock_scene_ref.val = Some(dock_scene)
    let init_card_w = clamp_workspace_dim(
      pane_a_w - 2.0 * WORKSPACE_DROP_CARD_INSET_X,
      20.0,
    )
    let drop_files_scene = scene.create_node(
      visual=make_drop_card_visual(false),
      rect=@locus.Rect::new(WORKSPACE_DROP_CARD_INSET_X, 0.0, init_card_w, 80.0),
      scope=root_owner,
    )
    ignore(scene.append_child(dock_scene, drop_files_scene))
    drop_files_scene_ref.val = Some(drop_files_scene)
    let drop_text_scene = scene.create_node(
      visual=make_drop_card_visual(false),
      rect=@locus.Rect::new(
        WORKSPACE_DROP_CARD_INSET_X,
        92.0,
        init_card_w,
        84.0,
      ),
      scope=root_owner,
    )
    ignore(scene.append_child(dock_scene, drop_text_scene))
    drop_text_scene_ref.val = Some(drop_text_scene)
    let drop_hidden_scene = scene.create_node(
      visual=make_drop_card_visual(false),
      rect=@locus.Rect::new(
        WORKSPACE_DROP_CARD_INSET_X,
        220.0,
        init_card_w,
        84.0,
      ),
      scope=root_owner,
    )
    ignore(scene.append_child(dock_scene, drop_hidden_scene))
    drop_hidden_scene_ref.val = Some(drop_hidden_scene)
    ignore(
      root_owner.with_scope(() => {
        @delta.autorun_with_options(rt, scheduler~, _actx => {
          ignore(
            scene.set_visual(
              drop_files_scene,
              make_drop_card_visual(drop_files_hot.get()),
            ),
          )
        })
      }),
    )
    ignore(
      root_owner.with_scope(() => {
        @delta.autorun_with_options(rt, scheduler~, _actx => {
          ignore(
            scene.set_visual(
              drop_text_scene,
              make_drop_card_visual(drop_text_hot.get()),
            ),
          )
        })
      }),
    )
    ignore(
      root_owner.with_scope(() => {
        @delta.autorun_with_options(rt, scheduler~, _actx => {
          ignore(
            scene.set_visual(
              drop_hidden_scene,
              make_drop_card_visual(drop_hidden_hot.get()),
            ),
          )
        })
      }),
    )
    ignore(
      drop_router.register_target(
        drop_files_scene,
        accepts_data_mask=@wire.DRAG_DATA_FILES,
        default_effect=@shell.DropEffect::Copy,
        on_enter=_ev => drop_files_hot.set(true),
        on_leave=_ev => drop_files_hot.set(false),
        on_drop=_ev => {
          drop_files_hot.set(false)
          drop_count.update(n => n + 1)
          last_drop_zone.set("drop-files")
          @shell.DropEffect::Copy
        },
        scope=root_owner,
      ),
    )
    ignore(
      drop_router.register_target(
        drop_text_scene,
        accepts_data_mask=@wire.DRAG_DATA_TEXT,
        default_effect=@shell.DropEffect::Move,
        on_enter=_ev => drop_text_hot.set(true),
        on_leave=_ev => drop_text_hot.set(false),
        on_drop=_ev => {
          drop_text_hot.set(false)
          drop_count.update(n => n + 1)
          last_drop_zone.set("drop-text")
          @shell.DropEffect::Move
        },
        scope=root_owner,
      ),
    )
    ignore(
      drop_router.register_target(
        drop_hidden_scene,
        accepts_data_mask=@wire.DRAG_DATA_FILES | @wire.DRAG_DATA_TEXT,
        default_effect=@shell.DropEffect::Copy,
        on_enter=_ev => drop_hidden_hot.set(true),
        on_leave=_ev => drop_hidden_hot.set(false),
        on_drop=_ev => {
          drop_hidden_hot.set(false)
          drop_count.update(n => n + 1)
          last_drop_zone.set("drop-hidden")
          @shell.DropEffect::Copy
        },
        scope=root_owner,
      ),
    )
    ignore(
      router.on(
        dock_scene,
        @locus.PointerEventKind::Wheel,
        ev => {
          let next_y = clamp_drop_dock_scroll(
            drop_dock_scroll_y.peek() + ev.event().delta_y(),
          )
          drop_dock_scroll_y.set(next_y)
          ignore(
            scene.set_scroll_offset(dock_scene, @locus.Vec2::new(0.0, next_y)),
          )
        },
        scope=root_owner,
      ),
    )
    ignore(a11y.set_scene_node(tree_list_a11y, Some(tree.viewport_scene())))
    ignore(
      a11y.set_table_metrics(tree_list_a11y, row_count=tree.visible_count()),
    )

    // 1b. Right pane: toolbar + ScrollView(delegate_scroll_offset=true) + 100k VirtualTable.
    let pane_b_ctx : ViewCtx = {
      core,
      owner: root_owner,
      parent_layout: split.pane_b_layout(),
      parent_scene: split.pane_b_scene(),
      parent_a11y: split_a11y,
      delegated_scroll_parent: false,
    }
    let right_col = box(pane_b_ctx)..bind_style(() => {
      @layout.flex_column().with_size(
        @layout.px(split.pane_b_width()),
        @layout.px(split.pane_b_height()),
      )
    })

    // Helper for triggering same-key Reorder on top rows.
    let do_reorder_rows = (i0 : Int32, i1 : Int32) => {
      let a = if i0 == 0 && i1 == 0 { 0 } else { i0 }
      let b = if i0 == 0 && i1 == 0 { 2 } else { i1 }
      if a >= 0 &&
        b >= 0 &&
        a < table_items.length().peek() &&
        b < table_items.length().peek() &&
        a != b {
        table_items.swap(a, b)
      }
    }

    right_col.children(rc => {
      // Toolbar (height 36px): linear gradient fill, action buttons (with Tooltip bindings),
      // radial gradient badge, Bezier vector icon, PushClipPath chart card, and ImageVisual slot.
      box(rc)
      ..a11y(role=@a11y.A11yRole::Group, name="Toolbar")
      ..bind_style(() => {
        @layout.flex_row()
        .with_size(
          @layout.px(split.pane_b_width()),
          @layout.px(WORKSPACE_TOOLBAR_HEIGHT),
        )
        .with_align_items(@layout.AlignItems::Center)
        .with_padding(@layout.edges_xy(4.0, 4.0))
        .with_gap(@layout.lp_px(8.0), @layout.lp_px(8.0))
      })
      ..visual(make_toolbar_gradient_visual())
      ..children(tb => {
        let b_modal = button(tb, () => "Modal", text_style=btn_style)
          ..style(
            @layout.flex_row()
            .with_size(@layout.px(88.0), @layout.px(28.0))
            .with_flex_shrink(0.0)
            .with_align_items(@layout.AlignItems::Center)
            .with_justify_content(@layout.JustifyContent::Center),
          )
          ..on_click(() => modal_open.set(true))
          ..a11y(focus_node=btn_modal_focus)
          .handle()
        btn_modal_scene_ref.val = Some(b_modal.scene_node())
        ignore(
          focus.set_scene_node(btn_modal_focus, Some(b_modal.scene_node())),
        )
        ignore(
          focus.on_key(
            btn_modal_focus,
            kctx => {
              let ev = kctx.event()
              if ev.is_down_or_repeat() &&
                (
                  ev.key() == @focus.KeyCode::Enter ||
                  ev.key() == @focus.KeyCode::Space
                ) {
                modal_open.set(true)
                kctx.consume()
              }
            },
            scope=root_owner,
          ),
        )

        let b_reorder = button(tb, () => "Reorder", text_style=btn_style)
          ..style(
            @layout.flex_row()
            .with_size(@layout.px(88.0), @layout.px(28.0))
            .with_flex_shrink(0.0)
            .with_align_items(@layout.AlignItems::Center)
            .with_justify_content(@layout.JustifyContent::Center),
          )
          ..on_click(() => do_reorder_rows(0, 2))
          ..a11y(focus_node=btn_reorder_focus)
          .handle()
        btn_reorder_scene_ref.val = Some(b_reorder.scene_node())
        ignore(
          focus.set_scene_node(btn_reorder_focus, Some(b_reorder.scene_node())),
        )

        let b_menu = button(tb, () => "Menu", text_style=btn_style)
          ..style(
            @layout.flex_row()
            .with_size(@layout.px(88.0), @layout.px(28.0))
            .with_flex_shrink(0.0)
            .with_align_items(@layout.AlignItems::Center)
            .with_justify_content(@layout.JustifyContent::Center),
          )
          ..on_click(() => {
            match menu_ref.val {
              Some(m) if !m.is_disposed() =>
                ignore(
                  m.open_at_point(
                    @locus.Vec2::new(424.0, 40.0),
                    workspace_menu_items(),
                  ),
                )
              _ => ()
            }
          })
          ..a11y(focus_node=btn_menu_focus)
          .handle()
        btn_menu_scene_ref.val = Some(b_menu.scene_node())
        ignore(focus.set_scene_node(btn_menu_focus, Some(b_menu.scene_node())))

        // Phase 2 Showcase 1: Radial gradient badge (28x28, local x=292..320, world x=520..548)
        box(tb)
        ..style(
          @layout.block_style()
          .with_size(@layout.px(28.0), @layout.px(28.0))
          .with_flex_shrink(0.0),
        )
        ..visual(make_radial_badge_visual())
        .mount()

        // Phase 2 Showcase 2: Bezier vector prism icon (28x28, local x=328..356, world x=556..584)
        box(tb)
        ..style(
          @layout.block_style()
          .with_size(@layout.px(28.0), @layout.px(28.0))
          .with_flex_shrink(0.0),
        )
        ..visual(make_bezier_icon_visual())
        .mount()

        // Phase 2 Showcase 3: PushClipPath clipped chart card (88x28, local x=364..452, world x=592..680)
        box(tb)
        ..style(
          @layout.flex_row()
          .with_size(@layout.px(88.0), @layout.px(28.0))
          .with_flex_shrink(0.0),
        )
        ..visual(make_chart_card_visual())
        ..children(chart => {
          let overlay_pos = @layout.block_style()
            .with_position(@layout.Position::Absolute)
            .with_inset(
              @layout.DimensionEdges::new(
                @layout.px(0.0),
                @layout.auto_dim(),
                @layout.auto_dim(),
                @layout.px(0.0),
              ),
            )
            .with_size(@layout.px(88.0), @layout.px(28.0))
          box(chart)
          ..style(overlay_pos)
          ..visual(make_chart_area_path_visual())
          .mount()
          box(chart)
          ..style(overlay_pos)
          ..visual(make_chart_sparkline_path_visual())
          .mount()
        })
        .mount()

        // Phase 2 Showcase 4: ImageVisual slot (28x28, local x=460..488, world x=688..716)
        ignore(
          ctx.register_image_rgba8(
            width=16,
            height=16,
            make_showcase_icon_rgba8(),
            id=@locus.ImageId::from_raw(WORKSPACE_SHOWCASE_IMAGE_ID),
          ),
        )
        box(tb)
        ..style(
          @layout.block_style()
          .with_size(@layout.px(28.0), @layout.px(28.0))
          .with_flex_shrink(0.0),
        )
        ..visual(make_showcase_image_visual())
        .mount()
      })
      .mount()

      // Table area: ScrollView(delegate_scroll_offset=true) wrapping 100k VirtualTable (N-04).
      let init_pb_w = split.pane_b_width()
      let init_table_h = clamp_workspace_dim(
        split.pane_b_height() - WORKSPACE_TOOLBAR_HEIGHT,
        64.0,
      )
      let total_table_h = WORKSPACE_ROW_COUNT.to_double() *
        WORKSPACE_TABLE_ROW_HEIGHT +
        WORKSPACE_TABLE_HEADER_HEIGHT
      let columns = [
        @virtual.TableColumn::new(
          id="key",
          title="ID",
          width=90.0,
          min_width=60.0,
        ),
        @virtual.TableColumn::new(
          id="content",
          title="Content",
          width=360.0,
          min_width=160.0,
        ),
        @virtual.TableColumn::new(
          id="status",
          title="Status",
          width=140.0,
          min_width=80.0,
        ),
      ]
      let table_scroll = @widgets.ScrollView::try_new(
        rt,
        layout,
        scene,
        router,
        owner=root_owner,
        config=@widgets.ScrollViewConfig::new(
          viewport_width=init_pb_w,
          viewport_height=init_table_h,
          content_width=Some(590.0),
          content_height=Some(total_table_h),
          wheel_step_x=1.0,
          wheel_step_y=1.0,
          smooth_scroll=false,
          vertical_scrollbar=@widgets.ScrollbarPolicy::Auto,
          horizontal_scrollbar=@widgets.ScrollbarPolicy::Auto,
          scrollbar_thickness=10.0,
          delegate_scroll_offset=true,
        ),
        parent_layout=rc.parent_layout,
        parent_scene=rc.parent_scene,
        cursors~,
        on_scroll=Some((sx, sy) => {
          match table_ref.val {
            Some(tb) if !tb.is_disposed() =>
              ignore(tb.set_scroll_offset(sx, sy))
            _ => ()
          }
        }),
      ).unwrap()
      table_scroll_ref.val = Some(table_scroll)
      let table_a11y = a11y.register_node(
        @a11y.A11yNodeOptions::new(
          @a11y.A11yRole::Table,
          name="Workspace Table",
          row_count=WORKSPACE_ROW_COUNT,
          col_count=3,
        ),
        parent=split_a11y,
      )
      let scroll_table_key_into_view = (target_key : Int32) => {
        match (table_scroll_ref.val, table_ref.val) {
          (Some(sv), Some(tb)) if !sv.is_disposed() && !tb.is_disposed() =>
            match tb.index_of_key(target_key) {
              Some(idx) => {
                let y = tb.row_offset(idx)
                ignore(sv.set_scroll_offset(sv.scroll_x(), y))
                true
              }
              None => false
            }
          _ => false
        }
      }

      let table = @virtual.VirtualTable::try_new(
        rt,
        layout,
        scene,
        table_items,
        columns~,
        owner=root_owner,
        config=@virtual.VirtualTableConfig::new(
          viewport_width=init_pb_w,
          viewport_height=init_table_h,
          header_height=WORKSPACE_TABLE_HEADER_HEIGHT,
          default_row_height=WORKSPACE_TABLE_ROW_HEIGHT,
          overscan=WORKSPACE_TABLE_OVERSCAN,
        ),
        key_of=k => k,
        parent_layout=table_scroll.content_layout(),
        parent_scene=table_scroll.content_scene(),
        scheduler~,
        render_header_cell=Some(hctx => {
          let bg_s = scene.create_node(
            visual=@locus.NodeVisual::from_box(
              @locus.BoxVisual::solid(header_bg),
            ),
            scope=hctx.scope,
          )
          ignore(scene.append_child(hctx.cell_scene, bg_s))
          let bg_l = layout.create_node(
            style=@layout.flex_row()
              .with_size(
                @layout.px(hctx.column_width.peek()),
                @layout.px(WORKSPACE_TABLE_HEADER_HEIGHT),
              )
              .with_align_items(@layout.AlignItems::Center)
              .with_padding(@layout.edges_xy(8.0, 4.0)),
            user_tag=bg_s.to_u64(),
            owner=hctx.scope,
          )
          ignore(layout.append_child(hctx.cell_layout, bg_l))
          let t_s = scene.create_node(
            visual=@locus.NodeVisual::from_text_run(
              @locus.TextRunVisual::new(text_dark),
              pointer_events=@locus.PointerEvents::None,
            ),
            scope=hctx.scope,
          )
          ignore(scene.append_child(bg_s, t_s))
          let t_l = layout.create_text_node(
            hctx.title,
            text_style=header_style,
            style=@layout.block_style().with_height(@layout.px(18.0)),
            user_tag=t_s.to_u64(),
            owner=hctx.scope,
          )
          core.track_text_node(t_l, hctx.scope)
          ignore(layout.append_child(bg_l, t_l))
        }),
        render_cell=cctx => {
          let key = cctx.key
          let is_even = key % 2 == 0
          let bg_col = if is_even { row_even_bg } else { row_odd_bg }
          if cctx.column_index == 0 {
            let prev_mc = row_mount_counts.get(key).unwrap_or(0)
            row_mount_counts.set(key, prev_mc + 1)
            let cell_bg = scene.create_node(
              visual=@locus.NodeVisual::from_box(
                @locus.BoxVisual::solid(bg_col),
              ),
              scope=cctx.scope,
            )
            ignore(scene.append_child(cctx.cell_scene, cell_bg))
            let cell_l = layout.create_node(
              style=@layout.flex_row()
                .with_size(
                  @layout.px(90.0),
                  @layout.px(WORKSPACE_TABLE_ROW_HEIGHT),
                )
                .with_align_items(@layout.AlignItems::Center)
                .with_padding(@layout.edges_xy(8.0, 4.0)),
              user_tag=cell_bg.to_u64(),
              owner=cctx.scope,
            )
            ignore(layout.append_child(cctx.cell_layout, cell_l))
            let t_s = scene.create_node(
              visual=@locus.NodeVisual::from_text_run(
                @locus.TextRunVisual::new(text_muted),
                pointer_events=@locus.PointerEvents::None,
              ),
              scope=cctx.scope,
            )
            ignore(scene.append_child(cell_bg, t_s))
            let t_l = layout.create_text_node(
              "#" + key.to_string(),
              text_style=label_style,
              style=@layout.block_style().with_height(@layout.px(18.0)),
              user_tag=t_s.to_u64(),
              owner=cctx.scope,
            )
            core.track_text_node(t_l, cctx.scope)
            ignore(layout.append_child(cell_l, t_l))
            let init_row_idx = cctx.index.peek()
            let row_scene_opt = scene.parent(cctx.cell_scene)
            let row_a11y = a11y.register_node(
              @a11y.A11yNodeOptions::new(
                @a11y.A11yRole::Row,
                name="Row #" + key.to_string(),
                action_mask=@a11y.A11Y_ACTION_MASK_SCROLL_INTO_VIEW,
                row_index=init_row_idx,
                col_count=3,
                scene_node?=row_scene_opt,
              ),
              parent=table_a11y,
              on_action=act => {
                match act {
                  ScrollIntoView => scroll_table_key_into_view(key)
                  _ => false
                }
              },
            )
            let cell0_a11y = a11y.register_node(
              @a11y.A11yNodeOptions::new(
                @a11y.A11yRole::Cell,
                name="ID",
                value="#" + key.to_string(),
                row_index=init_row_idx,
                col_index=0,
                scene_node=cctx.cell_scene,
              ),
              parent=row_a11y,
            )
            row_a11y_nodes.set(key, (row_a11y, cctx.index))
            let cells_arr : Array[@a11y.A11yNodeId] = [cell0_a11y]
            row_a11y_cells.set(key, cells_arr)
            cctx.scope.on_cleanup(() => {
              row_a11y_nodes.remove(key)
              row_a11y_cells.remove(key)
              ignore(a11y.unregister_node(row_a11y))
            })
          } else if cctx.column_index == 1 {
            let row_parent = match row_a11y_nodes.get(key) {
              Some((rid, _)) => rid
              None => table_a11y
            }
            let init_row_idx = cctx.index.peek()
            let cell1_a11y = a11y.register_node(
              @a11y.A11yNodeOptions::new(
                @a11y.A11yRole::Cell,
                name="Content",
                row_index=init_row_idx,
                col_index=1,
                scene_node=cctx.cell_scene,
              ),
              parent=row_parent,
            )
            match row_a11y_cells.get(key) {
              Some(cs) => cs.push(cell1_a11y)
              None => ()
            }
            if is_even {
              // Editable row: self-drawn TextEditorView with IBeam cursor & auto-pinning.
              ignore(
                cursors.set_cursor(
                  cctx.cell_scene,
                  @wire.CursorKind::IBeam,
                  scope=cctx.scope,
                ),
              )
              let row_tab_idx : Int32 = if key == 0 { 0 } else { -1 }
              let row_focus = focus.register_node(
                parent=table_focus_group,
                focusable=true,
                tab_index=row_tab_idx,
                key="editor-row-" + key.to_string(),
                scope=cctx.scope,
              )
              let is_multiline = key % 4 == 2
              let initial_txt = match row_saved_texts.get(key) {
                Some(s) => s
                None =>
                  if key == 0 {
                    "Hello"
                  } else if is_multiline {
                    "Item " + key.to_string() + "\nLine 2 notes\nLine 3 notes"
                  } else {
                    "Item " + key.to_string()
                  }
              }
              let ed_style = @editor.EditorViewStyle::new(
                box_style=@layout.flex_column()
                  .with_size(@layout.px(352.0), @layout.px(32.0))
                  .with_padding(@layout.edges_xy(6.0, 4.0)),
                text_style=@layout.TextStyle::new(font_size=14.0),
                background_color=@locus.Color::white(),
                text_color=text_dark,
                selection_color=@locus.Color::from_rgba(0.23, 0.51, 0.96, 0.32),
                caret_color=@locus.Color::from_rgb8(15, 23, 42),
                caret_width=2.0,
                ime_underline_color=@locus.Color::from_rgb8(37, 99, 235),
                ime_sub_selection_underline_color=@locus.Color::from_rgb8(
                  29, 78, 216,
                ),
                ime_underline_thickness=2.0,
                ime_sub_selection_underline_thickness=3.0,
              )
              let editor = @editor.TextEditorView::new(
                rt,
                layout,
                scene,
                router,
                core.text_query,
                state=@editor.TextEditorState::new(
                  initial_text=initial_txt,
                  config=@editor.EditorConfig::new(single_line=!is_multiline),
                ),
                style=ed_style,
                layout_parent=cctx.cell_layout,
                scene_parent=cctx.cell_scene,
                focus_manager=focus,
                focus_node=row_focus,
                scope=cctx.scope,
              )
              ignore(focus.set_scene_node(row_focus, Some(editor.scene_root())))
              core.register_editor(row_focus, editor, cctx.scope)
              let init_sel = editor.state().selected_range()
              let editor_a11y = a11y.register_node(
                @a11y.A11yNodeOptions::new(
                  @a11y.A11yRole::TextField,
                  name="Editor #" + key.to_string(),
                  value=editor.state().display_text(),
                  action_mask=@a11y.A11Y_ACTION_MASK_FOCUS |
                    @a11y.A11Y_ACTION_MASK_SET_VALUE |
                    @a11y.A11Y_ACTION_MASK_SCROLL_INTO_VIEW,
                  selection_start=init_sel.start,
                  selection_end=init_sel.end,
                  row_index=init_row_idx,
                  col_index=1,
                  scene_node=editor.scene_root(),
                  focus_node=row_focus,
                ),
                parent=cell1_a11y,
                on_action=act => {
                  match act {
                    Focus => focus.focus(row_focus)
                    SetValue(new_text) =>
                      if editor.is_alive() {
                        editor.set_text(new_text)
                        core.mark_editor_visuals_dirty_by_focus(row_focus)
                        row_saved_texts.set(
                          key,
                          editor.state().committed_text(),
                        )
                        true
                      } else {
                        false
                      }
                    ScrollIntoView => scroll_table_key_into_view(key)
                    _ => false
                  }
                },
              )
              core.set_editor_a11y_node(row_focus, editor_a11y)
              match row_a11y_cells.get(key) {
                Some(cs) => cs.push(editor_a11y)
                None => ()
              }
              mounted_editors.set(key, (row_focus, editor))
              cctx.scope.on_cleanup(() => {
                row_saved_texts.set(key, editor.state().committed_text())
                mounted_editors.remove(key)
              })
              ignore(
                focus.on_node_focus(
                  row_focus,
                  kind => {
                    match kind {
                      Focus => {
                        let prev_pin = pinned_row_key.val
                        active_row_key.val = key
                        match table_ref.val {
                          Some(tb) if !tb.is_disposed() => {
                            ignore(tb.pin_key(key))
                            if prev_pin != key {
                              let prev_composing = match
                                mounted_editors.get(prev_pin) {
                                Some((_, pe)) => pe.state().has_marked_text()
                                None => false
                              }
                              if !prev_composing {
                                ignore(tb.unpin_key(prev_pin))
                              }
                            }
                            pinned_row_key.val = key
                          }
                          _ => ()
                        }
                      }
                      Blur => ()
                    }
                  },
                  scope=cctx.scope,
                ),
              )
            } else {
              // Odd row: interactive PointingHand action cell for wheel hover cursor switching.
              let act_s = scene.create_node(
                visual=@locus.NodeVisual::from_box(
                  @locus.BoxVisual::solid(
                    action_bg,
                    radii=@locus.CornerRadii::uniform(4.0),
                  ),
                ),
                scope=cctx.scope,
              )
              ignore(scene.append_child(cctx.cell_scene, act_s))
              let act_l = layout.create_node(
                style=@layout.flex_row()
                  .with_size(@layout.px(352.0), @layout.px(32.0))
                  .with_align_items(@layout.AlignItems::Center)
                  .with_padding(@layout.edges_xy(8.0, 4.0)),
                user_tag=act_s.to_u64(),
                owner=cctx.scope,
              )
              ignore(layout.append_child(cctx.cell_layout, act_l))
              ignore(
                cursors.set_cursor(
                  cctx.cell_scene,
                  @wire.CursorKind::PointingHand,
                  scope=cctx.scope,
                ),
              )
              ignore(
                cursors.set_cursor(
                  act_s,
                  @wire.CursorKind::PointingHand,
                  scope=cctx.scope,
                ),
              )
              let t_s = scene.create_node(
                visual=@locus.NodeVisual::from_text_run(
                  @locus.TextRunVisual::new(text_dark),
                  pointer_events=@locus.PointerEvents::None,
                ),
                scope=cctx.scope,
              )
              ignore(scene.append_child(act_s, t_s))
              let t_l = layout.create_text_node(
                "Inspect #" + key.to_string(),
                text_style=label_style,
                style=@layout.block_style().with_height(@layout.px(18.0)),
                user_tag=t_s.to_u64(),
                owner=cctx.scope,
              )
              core.track_text_node(t_l, cctx.scope)
              ignore(layout.append_child(act_l, t_l))
              ignore(
                router.on(
                  act_s,
                  @locus.PointerEventKind::Down,
                  ev => {
                    if ev.event().button() == @locus.MouseButton::Left {
                      inspect_clicks.update(n => n + 1)
                    }
                  },
                  scope=cctx.scope,
                ),
              )
              let inspect_a11y = a11y.register_node(
                @a11y.A11yNodeOptions::new(
                  @a11y.A11yRole::Button,
                  name="Inspect #" + key.to_string(),
                  action_mask=@a11y.A11Y_ACTION_MASK_PRESS |
                    @a11y.A11Y_ACTION_MASK_SCROLL_INTO_VIEW,
                  row_index=init_row_idx,
                  col_index=1,
                  scene_node=act_s,
                ),
                parent=cell1_a11y,
                on_action=act => {
                  match act {
                    Press => {
                      inspect_clicks.update(n => n + 1)
                      true
                    }
                    ScrollIntoView => scroll_table_key_into_view(key)
                    _ => false
                  }
                },
              )
              match row_a11y_cells.get(key) {
                Some(cs) => cs.push(inspect_a11y)
                None => ()
              }
            }
          } else {
            let st_bg = scene.create_node(
              visual=@locus.NodeVisual::from_box(
                @locus.BoxVisual::solid(bg_col),
              ),
              scope=cctx.scope,
            )
            ignore(scene.append_child(cctx.cell_scene, st_bg))
            let st_l = layout.create_node(
              style=@layout.flex_row()
                .with_size(
                  @layout.px(140.0),
                  @layout.px(WORKSPACE_TABLE_ROW_HEIGHT),
                )
                .with_align_items(@layout.AlignItems::Center)
                .with_padding(@layout.edges_xy(8.0, 4.0)),
              user_tag=st_bg.to_u64(),
              owner=cctx.scope,
            )
            ignore(layout.append_child(cctx.cell_layout, st_l))
            let t_s = scene.create_node(
              visual=@locus.NodeVisual::from_text_run(
                @locus.TextRunVisual::new(text_muted),
                pointer_events=@locus.PointerEvents::None,
              ),
              scope=cctx.scope,
            )
            ignore(scene.append_child(st_bg, t_s))
            let badge = if is_even { "Editable" } else { "Action" }
            let t_l = layout.create_text_node(
              badge,
              text_style=label_style,
              style=@layout.block_style().with_height(@layout.px(18.0)),
              user_tag=t_s.to_u64(),
              owner=cctx.scope,
            )
            core.track_text_node(t_l, cctx.scope)
            ignore(layout.append_child(st_l, t_l))
            let row_parent = match row_a11y_nodes.get(key) {
              Some((rid, _)) => rid
              None => table_a11y
            }
            let cell2_a11y = a11y.register_node(
              @a11y.A11yNodeOptions::new(
                @a11y.A11yRole::Cell,
                name="Status",
                value=badge,
                row_index=cctx.index.peek(),
                col_index=2,
                scene_node=cctx.cell_scene,
              ),
              parent=row_parent,
            )
            match row_a11y_cells.get(key) {
              Some(cs) => cs.push(cell2_a11y)
              None => ()
            }
          }
        },
      ).unwrap()
      table_ref.val = Some(table)
      ignore(a11y.set_scene_node(table_a11y, Some(table.root_scene())))
      // Pin initial active row 0 so it remains mounted & queryable from frame 0.
      ignore(table.pin_key(0))
      pinned_row_key.val = 0
    })

    // 2. Bottom status bar (height 32px)
    box(root_body)
    ..a11y(role=@a11y.A11yRole::Group, name="Status Bar")
    ..bind_style(() => {
      @layout.flex_row()
      .with_size(
        @layout.px(ctx.viewport_width()),
        @layout.px(WORKSPACE_STATUS_BAR_HEIGHT),
      )
      .with_align_items(@layout.AlignItems::Center)
      .with_padding(@layout.edges_xy(12.0, 4.0))
      .with_gap(@layout.lp_px(12.0), @layout.lp_px(12.0))
    })
    ..background(status_bg)
    ..children(sb => {
      text(
        sb,
        () => {
          let m_str = if modal_open.get() { "Open" } else { "Closed" }
          let act = last_menu_action.get()
          let act_str = if act.is_empty() { "None" } else { act }
          "Rows: 100000 | Modal: " +
          m_str +
          " (" +
          modal_confirm_count.get().to_string() +
          ") | Menu: " +
          act_str +
          " | Inspect: " +
          inspect_clicks.get().to_string()
        },
        text_style=label_style,
        color=text_dark,
      )
      ..style(@layout.block_style().with_height(@layout.px(20.0)))
      ..a11y(
        role=@a11y.A11yRole::Group,
        name="Workspace Status",
        bind_value=true,
      )
      .mount()
      let b_status = button(sb, () => "Status", text_style=btn_style)
        ..style(
          @layout.flex_row()
          .with_size(@layout.px(76.0), @layout.px(24.0))
          .with_align_items(@layout.AlignItems::Center)
          .with_justify_content(@layout.JustifyContent::Center),
        )
        ..on_click(() => ignore(focus.focus(btn_status_focus)))
        ..a11y(focus_node=btn_status_focus)
        .handle()
      ignore(
        focus.set_scene_node(btn_status_focus, Some(b_status.scene_node())),
      )
    })
    .mount()
  })

  // 3. OverlayLayer: right-click ContextMenu & modal FocusTrap dialog.
  let overlay_layer = @widgets.OverlayLayer::try_new(
    rt,
    scene,
    router,
    owner=root_owner,
    viewport=@locus.Rect::new(0.0, 0.0, init_w, init_h),
    parent_scene=scene.root(),
    base_z_index=100,
    cursors~,
    layout~,
    parent_layout=ctx.parent_layout,
    on_track_text_node=(node, scope) => core.track_text_node(node, scope),
  ).unwrap()
  ctx.register_overlay_layer(overlay_layer, scope=root_owner)
  overlay_ref.val = Some(overlay_layer)

  let handle_menu_select = (action_id : String) => {
    last_menu_action.set(action_id)
    if action_id == "open-modal" {
      modal_open.set(true)
    } else if action_id == "reset-split" {
      match split_ref.val {
        Some(sp) if !sp.is_disposed() => ignore(sp.reset_to_default())
        _ => ()
      }
    } else if action_id == "pin-row" {
      match table_ref.val {
        Some(tb) if !tb.is_disposed() => ignore(tb.pin_key(active_row_key.val))
        _ => ()
      }
    }
  }
  let dispose_menu_a11y = () => {
    match menu_a11y_scope_ref.val {
      Some(s) => {
        menu_a11y_scope_ref.val = None
        s.dispose()
      }
      None => ()
    }
  }
  let context_menu = @widgets.ContextMenu::try_new(
    overlay_layer,
    owner=root_owner,
    config=@widgets.ContextMenuConfig::new(
      width=180.0,
      item_height=28.0,
      shadows=make_overlay_shadows(8.0, 16.0, 1.0, 0.24),
    ),
    on_select=Some(handle_menu_select),
    on_open=Some((_rect, _placement) => {
      dispose_menu_a11y()
      match rt.try_create_child_scope(owner=root_owner) {
        Some(mscope) => {
          menu_a11y_scope_ref.val = Some(mscope)
          let panel_opt = match menu_ref.val {
            Some(m) => m.panel_scene()
            None => None
          }
          let menu_a11y = a11y.register_node(
            @a11y.A11yNodeOptions::new(
              @a11y.A11yRole::Menu,
              name="Context Menu",
              scene_node?=panel_opt,
            ),
            parent=a11y.root_id(),
            scope=mscope,
          )
          for item in workspace_menu_items() {
            match item {
              @widgets.ContextMenuItem::Action(id~, label~, disabled~, ..) => {
                let item_scene = match menu_ref.val {
                  Some(m) => m.item_scene(id)
                  None => None
                }
                let st = if disabled { @a11y.A11Y_STATE_DISABLED } else { 0 }
                ignore(
                  a11y.register_node(
                    @a11y.A11yNodeOptions::new(
                      @a11y.A11yRole::MenuItem,
                      name=label,
                      state_flags=st,
                      action_mask=@a11y.A11Y_ACTION_MASK_PRESS,
                      scene_node?=item_scene,
                    ),
                    parent=menu_a11y,
                    on_action=act => {
                      match act {
                        Press => {
                          handle_menu_select(id)
                          match menu_ref.val {
                            Some(m) if !m.is_disposed() => ignore(m.close())
                            _ => ()
                          }
                          true
                        }
                        _ => false
                      }
                    },
                  ),
                )
              }
              @widgets.ContextMenuItem::Separator(..) => ()
            }
          }
        }
        None => ()
      }
    }),
    on_close=Some(_reason => dispose_menu_a11y()),
  ).unwrap()
  menu_ref.val = Some(context_menu)
  match table_ref.val {
    Some(tb) =>
      ignore(
        context_menu.bind_right_click_trigger(
          tb.root_scene(),
          _ev => workspace_menu_items(),
          scope=root_owner,
        ),
      )
    None => ()
  }

  // Hover Tooltip bound to toolbar action buttons with soft blurred BoxShadow.
  let tip = @widgets.Tooltip::try_new(
    overlay_layer,
    owner=root_owner,
    config=@widgets.TooltipConfig::new(
      delay_ms=0L,
      width=236.0,
      height=28.0,
      placement=@widgets.OverlayPlacement::BottomStart,
      shadows=make_overlay_shadows(6.0, 14.0, 1.0, 0.24),
    ),
  ).unwrap()
  tooltip_ref.val = Some(tip)
  match btn_modal_scene_ref.val {
    Some(s) =>
      ignore(
        tip.bind_trigger(
          s,
          text="Open confirm dialog (Cmd+Shift+M)",
          scope=root_owner,
        ),
      )
    None => ()
  }
  match btn_reorder_scene_ref.val {
    Some(s) =>
      ignore(
        tip.bind_trigger(
          s,
          text="Swap top table rows (0 <-> 2)",
          scope=root_owner,
        ),
      )
    None => ()
  }
  match btn_menu_scene_ref.val {
    Some(s) =>
      ignore(
        tip.bind_trigger(
          s,
          text="Open workspace context menu",
          scope=root_owner,
        ),
      )
    None => ()
  }

  // Modal confirm dialog with active FocusTrap (mounted on modal_open == true).
  let modal_scope_ref : Ref[@delta.OwnerScope?] = Ref(None)
  root_owner.on_cleanup(() => {
    match modal_scope_ref.val {
      Some(s) => {
        modal_scope_ref.val = None
        s.dispose()
      }
      None => ()
    }
  })
  ignore(
    root_owner.with_scope(() => {
      @delta.autorun_with_options(rt, scheduler~, _actx => {
        let should_open = modal_open.get()
        if should_open && modal_scope_ref.val is None {
          match rt.try_create_child_scope(owner=root_owner) {
            Some(mscope) => {
              modal_scope_ref.val = Some(mscope)
              let vw = core.viewport_w.peek()
              let vh = core.viewport_h.peek()
              let scrim = scene.create_node(
                visual=@locus.NodeVisual::from_box(
                  @locus.BoxVisual::solid(
                    @locus.Color::from_rgba(0.06, 0.09, 0.16, 0.45),
                  ),
                ),
                rect=@locus.Rect::new(0.0, 0.0, vw, vh),
                z_index=200,
                scope=mscope,
              )
              ignore(scene.append_child(overlay_layer.root_scene(), scrim))
              let dlg_w = 320.0
              let dlg_h = 150.0
              let dlg_x = (vw - dlg_w) * 0.5
              let dlg_y = (vh - dlg_h) * 0.5
              let panel = scene.create_node(
                visual=@locus.NodeVisual::from_box(
                  @locus.BoxVisual::solid(
                    @locus.Color::white(),
                    radii=@locus.CornerRadii::uniform(8.0),
                    shadows=make_overlay_shadows(10.0, 18.0, 2.0, 0.30),
                  ),
                ),
                rect=@locus.Rect::new(dlg_x, dlg_y, dlg_w, dlg_h),
                z_index=201,
                scope=mscope,
              )
              ignore(scene.append_child(overlay_layer.root_scene(), panel))
              let confirm_btn = scene.create_node(
                visual=@locus.NodeVisual::from_box(
                  @locus.BoxVisual::solid(
                    @locus.Color::from_rgb8(37, 99, 235),
                    radii=@locus.CornerRadii::uniform(6.0),
                  ),
                ),
                rect=@locus.Rect::new(40.0, 96.0, 108.0, 34.0),
                scope=mscope,
              )
              ignore(scene.append_child(panel, confirm_btn))
              ignore(
                cursors.set_cursor(
                  confirm_btn,
                  @wire.CursorKind::PointingHand,
                  scope=mscope,
                ),
              )
              let cancel_btn = scene.create_node(
                visual=@locus.NodeVisual::from_box(
                  @locus.BoxVisual::solid(
                    @locus.Color::from_rgb8(100, 116, 139),
                    radii=@locus.CornerRadii::uniform(6.0),
                  ),
                ),
                rect=@locus.Rect::new(172.0, 96.0, 108.0, 34.0),
                scope=mscope,
              )
              ignore(scene.append_child(panel, cancel_btn))
              ignore(
                cursors.set_cursor(
                  cancel_btn,
                  @wire.CursorKind::PointingHand,
                  scope=mscope,
                ),
              )

              // Real @layout + @locus visible text for dialog title and Confirm / Cancel buttons.
              match overlay_layer.root_layout() {
                Some(overlay_rl) if layout.is_alive(overlay_rl) => {
                  let modal_title_style = @layout.TextStyle::new(
                    font_size=15.0,
                    font_weight=@layout.FontWeight::bold(),
                    wrap=@layout.TextWrap::NoWrap,
                  )
                  let modal_btn_text_style = @layout.TextStyle::new(
                    font_size=13.0,
                    font_weight=@layout.FontWeight::bold(),
                    wrap=@layout.TextWrap::NoWrap,
                  )
                  let modal_panel_layout = layout.create_node(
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
                      .with_size(@layout.px(dlg_w), @layout.px(dlg_h)),
                    user_tag=0UL,
                    owner=mscope,
                  )
                  ignore(layout.append_child(overlay_rl, modal_panel_layout))

                  let title_scene = scene.create_node(
                    visual=@locus.NodeVisual::from_text_run(
                      @locus.TextRunVisual::new(text_dark),
                      pointer_events=@locus.PointerEvents::None,
                    ),
                    scope=mscope,
                  )
                  ignore(scene.append_child(panel, title_scene))
                  let title_layout = layout.create_text_node(
                    "Confirm Dialog",
                    text_style=modal_title_style,
                    style=@layout.block_style()
                      .with_position(@layout.Position::Absolute)
                      .with_inset(
                        @layout.DimensionEdges::new(
                          @layout.px(24.0),
                          @layout.auto_dim(),
                          @layout.auto_dim(),
                          @layout.px(24.0),
                        ),
                      )
                      .with_size(@layout.px(dlg_w - 48.0), @layout.px(24.0)),
                    user_tag=title_scene.to_u64(),
                    owner=mscope,
                  )
                  ignore(layout.append_child(modal_panel_layout, title_layout))
                  core.track_text_node(title_layout, mscope)

                  let confirm_btn_layout = layout.create_node(
                    style=@layout.flex_row()
                      .with_position(@layout.Position::Absolute)
                      .with_inset(
                        @layout.DimensionEdges::new(
                          @layout.px(96.0),
                          @layout.auto_dim(),
                          @layout.auto_dim(),
                          @layout.px(40.0),
                        ),
                      )
                      .with_size(@layout.px(108.0), @layout.px(34.0))
                      .with_align_items(@layout.AlignItems::Center)
                      .with_justify_content(@layout.JustifyContent::Center),
                    user_tag=confirm_btn.to_u64(),
                    owner=mscope,
                  )
                  ignore(
                    layout.append_child(modal_panel_layout, confirm_btn_layout),
                  )
                  let confirm_text_scene = scene.create_node(
                    visual=@locus.NodeVisual::from_text_run(
                      @locus.TextRunVisual::new(@locus.Color::white()),
                      pointer_events=@locus.PointerEvents::None,
                    ),
                    scope=mscope,
                  )
                  ignore(scene.append_child(confirm_btn, confirm_text_scene))
                  let confirm_text_layout = layout.create_text_node(
                    "Confirm",
                    text_style=modal_btn_text_style,
                    style=@layout.block_style(),
                    user_tag=confirm_text_scene.to_u64(),
                    owner=mscope,
                  )
                  ignore(
                    layout.append_child(confirm_btn_layout, confirm_text_layout),
                  )
                  core.track_text_node(confirm_text_layout, mscope)

                  let cancel_btn_layout = layout.create_node(
                    style=@layout.flex_row()
                      .with_position(@layout.Position::Absolute)
                      .with_inset(
                        @layout.DimensionEdges::new(
                          @layout.px(96.0),
                          @layout.auto_dim(),
                          @layout.auto_dim(),
                          @layout.px(172.0),
                        ),
                      )
                      .with_size(@layout.px(108.0), @layout.px(34.0))
                      .with_align_items(@layout.AlignItems::Center)
                      .with_justify_content(@layout.JustifyContent::Center),
                    user_tag=cancel_btn.to_u64(),
                    owner=mscope,
                  )
                  ignore(
                    layout.append_child(modal_panel_layout, cancel_btn_layout),
                  )
                  let cancel_text_scene = scene.create_node(
                    visual=@locus.NodeVisual::from_text_run(
                      @locus.TextRunVisual::new(@locus.Color::white()),
                      pointer_events=@locus.PointerEvents::None,
                    ),
                    scope=mscope,
                  )
                  ignore(scene.append_child(cancel_btn, cancel_text_scene))
                  let cancel_text_layout = layout.create_text_node(
                    "Cancel",
                    text_style=modal_btn_text_style,
                    style=@layout.block_style(),
                    user_tag=cancel_text_scene.to_u64(),
                    owner=mscope,
                  )
                  ignore(
                    layout.append_child(cancel_btn_layout, cancel_text_layout),
                  )
                  core.track_text_node(cancel_text_layout, mscope)
                }
                _ => ()
              }

              let modal_root_fid = focus.register_node(
                focusable=false,
                key="modal-root",
                scene_node=panel,
                scope=mscope,
              )
              let confirm_fid = focus.register_node(
                parent=modal_root_fid,
                focusable=true,
                tab_index=0,
                key="modal-confirm",
                scene_node=confirm_btn,
                scope=mscope,
              )
              let cancel_fid = focus.register_node(
                parent=modal_root_fid,
                focusable=true,
                tab_index=0,
                key="modal-cancel",
                scene_node=cancel_btn,
                scope=mscope,
              )
              let trap_id = focus.push_trap(
                modal_root_fid,
                initial_focus=confirm_fid,
                restore_on_pop=true,
                block_global_shortcuts=true,
                scope=mscope,
              )
              let accept_modal = () => {
                modal_confirm_count.update(n => n + 1)
                modal_open.set(false)
              }
              let dismiss_modal = () => modal_open.set(false)
              let modal_dialog_a11y = a11y.register_node(
                @a11y.A11yNodeOptions::new(
                  @a11y.A11yRole::Dialog,
                  name="Confirm Dialog",
                  scene_node=panel,
                  focus_node=modal_root_fid,
                  is_modal=true,
                ),
                parent=a11y.root_id(),
                scope=mscope,
              )
              ignore(
                a11y.register_node(
                  @a11y.A11yNodeOptions::new(
                    @a11y.A11yRole::Button,
                    name="Confirm",
                    action_mask=@a11y.A11Y_ACTION_MASK_PRESS |
                      @a11y.A11Y_ACTION_MASK_FOCUS,
                    scene_node=confirm_btn,
                    focus_node=confirm_fid,
                  ),
                  parent=modal_dialog_a11y,
                  on_action=act => {
                    match act {
                      Press => {
                        accept_modal()
                        true
                      }
                      Focus => focus.focus(confirm_fid)
                      _ => false
                    }
                  },
                ),
              )
              ignore(
                a11y.register_node(
                  @a11y.A11yNodeOptions::new(
                    @a11y.A11yRole::Button,
                    name="Cancel",
                    action_mask=@a11y.A11Y_ACTION_MASK_PRESS |
                      @a11y.A11Y_ACTION_MASK_FOCUS,
                    scene_node=cancel_btn,
                    focus_node=cancel_fid,
                  ),
                  parent=modal_dialog_a11y,
                  on_action=act => {
                    match act {
                      Press => {
                        dismiss_modal()
                        true
                      }
                      Focus => focus.focus(cancel_fid)
                      _ => false
                    }
                  },
                ),
              )
              ignore(
                router.on(
                  confirm_btn,
                  @locus.PointerEventKind::Down,
                  ev => {
                    if ev.event().button() == @locus.MouseButton::Left {
                      accept_modal()
                    }
                  },
                  scope=mscope,
                ),
              )
              ignore(
                router.on(
                  cancel_btn,
                  @locus.PointerEventKind::Down,
                  ev => {
                    if ev.event().button() == @locus.MouseButton::Left {
                      dismiss_modal()
                    }
                  },
                  scope=mscope,
                ),
              )
              ignore(
                focus.on_key(
                  confirm_fid,
                  kctx => {
                    let ev = kctx.event()
                    if ev.is_down_or_repeat() &&
                      (
                        ev.key() == @focus.KeyCode::Enter ||
                        ev.key() == @focus.KeyCode::Space
                      ) {
                      accept_modal()
                      kctx.consume()
                    }
                  },
                  scope=mscope,
                ),
              )
              ignore(
                focus.on_key(
                  cancel_fid,
                  kctx => {
                    let ev = kctx.event()
                    if ev.is_down_or_repeat() &&
                      (
                        ev.key() == @focus.KeyCode::Enter ||
                        ev.key() == @focus.KeyCode::Space
                      ) {
                      dismiss_modal()
                      kctx.consume()
                    }
                  },
                  scope=mscope,
                ),
              )
              ignore(
                focus.register_shortcut(
                  @focus.ShortcutCombo::new(@focus.KeyCode::Escape),
                  _sctx => dismiss_modal(),
                  target=@focus.ShortcutScope::Trap(trap_id),
                  scope=mscope,
                ),
              )
            }
            None => ()
          }
        } else if !should_open {
          match modal_scope_ref.val {
            Some(s) => {
              modal_scope_ref.val = None
              s.dispose()
            }
            None => ()
          }
        }
      })
    }),
  )

  // 3b. Declarative reactive application menu bar (D-04, rebuildable on demand).
  let app_menu_scope_ref : Ref[@delta.OwnerScope?] = Ref(None)
  let dispose_app_menu = () => {
    match app_menu_scope_ref.val {
      Some(s) => {
        app_menu_scope_ref.val = None
        s.dispose()
      }
      None => ()
    }
  }
  let record_app_menu_cmd = (cmd_raw : Int32, action_label : String) => {
    app_menu_command_count.update(n => n + 1)
    last_app_menu_command_id.set(cmd_raw)
    last_menu_action.set(action_label)
  }
  let build_app_menu = () => {
    dispose_app_menu()
    match rt.try_create_child_scope(owner=root_owner) {
      Some(mscope) => {
        app_menu_scope_ref.val = Some(mscope)
        mscope.on_cleanup(() => menu_bar.clear())
        let file_sub = menu_bar.add_submenu("File", disable_in_modal=false)
        ignore(
          menu_bar.add_action(
            "New Item",
            @shell.MenuCommandId::from_raw(WORKSPACE_CMD_NEW_ITEM).unwrap(),
            parent=file_sub,
            shortcut=@focus.ShortcutCombo::new(
              @focus.KeyCode::char("n"),
              modifiers=@focus.ShortcutModifiers::primary(),
            ),
            disable_in_modal=true,
            on_command=() => {
              record_app_menu_cmd(WORKSPACE_CMD_NEW_ITEM, "app-new-item")
            },
          ),
        )
        let save_item = menu_bar.add_action(
          "Save Workspace",
          @shell.MenuCommandId::from_raw(WORKSPACE_CMD_SAVE).unwrap(),
          parent=file_sub,
          shortcut=@focus.ShortcutCombo::new(
            @focus.KeyCode::char("s"),
            modifiers=@focus.ShortcutModifiers::primary(),
          ),
          enabled=menu_can_save.peek(),
          disable_in_modal=true,
          on_command=() => record_app_menu_cmd(WORKSPACE_CMD_SAVE, "app-save"),
        )
        ignore(
          menu_bar.bind_enabled(
            save_item,
            () => menu_can_save.get(),
            scope=mscope,
            scheduler~,
          ),
        )
        ignore(menu_bar.add_separator(parent=file_sub))
        let export_sub = menu_bar.add_submenu(
          "Export",
          parent=file_sub,
          disable_in_modal=true,
        )
        ignore(
          menu_bar.add_action(
            "Export CSV",
            @shell.MenuCommandId::from_raw(WORKSPACE_CMD_EXPORT_CSV).unwrap(),
            parent=export_sub,
            shortcut=@focus.ShortcutCombo::new(
              @focus.KeyCode::char("e"),
              modifiers=@focus.ShortcutModifiers::primary(shift=true),
            ),
            disable_in_modal=true,
            on_command=() => {
              record_app_menu_cmd(WORKSPACE_CMD_EXPORT_CSV, "app-export-csv")
            },
          ),
        )
        let view_sub = menu_bar.add_submenu("View", disable_in_modal=false)
        let auto_save_item = menu_bar.add_checkbox(
          "Toggle Auto-Save",
          @shell.MenuCommandId::from_raw(WORKSPACE_CMD_TOGGLE_AUTO_SAVE).unwrap(),
          parent=view_sub,
          shortcut=@focus.ShortcutCombo::new(
            @focus.KeyCode::char("t"),
            modifiers=@focus.ShortcutModifiers::primary(shift=true),
          ),
          checked=menu_auto_save_checked.peek(),
          disable_in_modal=true,
          on_command=() => {
            menu_auto_save_checked.update(v => !v)
            record_app_menu_cmd(
              WORKSPACE_CMD_TOGGLE_AUTO_SAVE,
              "app-toggle-auto-save",
            )
          },
        )
        ignore(
          menu_bar.bind_checked(
            auto_save_item,
            () => menu_auto_save_checked.get(),
            scope=mscope,
            scheduler~,
          ),
        )
        ignore(
          menu_bar.add_action(
            "Toggle Save Enabled",
            @shell.MenuCommandId::from_raw(WORKSPACE_CMD_TOGGLE_SAVE_ENABLED).unwrap(),
            parent=view_sub,
            shortcut=@focus.ShortcutCombo::new(
              @focus.KeyCode::char("k"),
              modifiers=@focus.ShortcutModifiers::primary(shift=true),
            ),
            disable_in_modal=true,
            on_command=() => {
              menu_can_save.update(v => !v)
              record_app_menu_cmd(
                WORKSPACE_CMD_TOGGLE_SAVE_ENABLED,
                "app-toggle-save-enabled",
              )
            },
          ),
        )
        ignore(
          menu_bar.add_action(
            "Reset Split Pane",
            @shell.MenuCommandId::from_raw(WORKSPACE_CMD_RESET_SPLIT).unwrap(),
            parent=view_sub,
            shortcut=@focus.ShortcutCombo::new(
              @focus.KeyCode::char("r"),
              modifiers=@focus.ShortcutModifiers::primary(shift=true),
            ),
            disable_in_modal=true,
            on_command=() => {
              match split_ref.val {
                Some(sp) if !sp.is_disposed() => ignore(sp.reset_to_default())
                _ => ()
              }
              record_app_menu_cmd(WORKSPACE_CMD_RESET_SPLIT, "app-reset-split")
            },
          ),
        )
        let window_sub = menu_bar.add_submenu("Window", disable_in_modal=false)
        ignore(
          menu_bar.add_action(
            "Open Confirm Dialog",
            @shell.MenuCommandId::from_raw(WORKSPACE_CMD_OPEN_MODAL).unwrap(),
            parent=window_sub,
            shortcut=@focus.ShortcutCombo::new(
              @focus.KeyCode::char("m"),
              modifiers=@focus.ShortcutModifiers::primary(shift=true),
            ),
            disable_in_modal=true,
            on_command=() => {
              modal_open.set(true)
              record_app_menu_cmd(WORKSPACE_CMD_OPEN_MODAL, "app-open-modal")
            },
          ),
        )
        ignore(
          menu_bar.add_action(
            "Dismiss Modal",
            @shell.MenuCommandId::from_raw(WORKSPACE_CMD_DISMISS_MODAL).unwrap(),
            parent=window_sub,
            shortcut=@focus.ShortcutCombo::new(
              @focus.KeyCode::char("d"),
              modifiers=@focus.ShortcutModifiers::primary(shift=true),
            ),
            disable_in_modal=false,
            on_command=() => {
              modal_open.set(false)
              record_app_menu_cmd(
                WORKSPACE_CMD_DISMISS_MODAL,
                "app-dismiss-modal",
              )
            },
          ),
        )
      }
      None => ()
    }
  }
  build_app_menu()

  // 4. Register WorkspaceAction handlers for deterministic cross-host trajectories.
  ctx.on_workspace_action((action, arg0, arg1) => {
    match action {
      1 => {
        // WORKSPACE_ACTION_REORDER_ROWS
        let a = if arg0 == 0 && arg1 == 0 { 0 } else { arg0 }
        let b = if arg0 == 0 && arg1 == 0 { 2 } else { arg1 }
        if a >= 0 &&
          b >= 0 &&
          a < table_items.length().peek() &&
          b < table_items.length().peek() &&
          a != b {
          table_items.swap(a, b)
        }
      }
      2 => modal_open.set(true)
      3 => modal_open.set(false)
      4 => {
        let folder_key = match arg0 {
          0 => "folder-workspace"
          1 => "folder-systems"
          _ => "folder-archive"
        }
        match tree_ref.val {
          Some(t) if !t.is_disposed() => ignore(t.toggle_expanded(folder_key))
          _ => ()
        }
      }
      5 => {
        let clamped_row = if arg0 < 0 {
          0
        } else if arg0 >= WORKSPACE_ROW_COUNT {
          WORKSPACE_ROW_COUNT - 1
        } else {
          arg0
        }
        match (table_scroll_ref.val, table_ref.val) {
          (Some(sv), Some(tb)) if !sv.is_disposed() && !tb.is_disposed() => {
            let y = tb.row_offset(clamped_row)
            ignore(sv.set_scroll_offset(sv.scroll_x(), y))
          }
          _ => ()
        }
      }
      6 => {
        let target_key = if arg0 < 0 { active_row_key.val } else { arg0 }
        match mounted_editors.get(target_key) {
          Some((fid, _)) => ignore(focus.focus(fid))
          None => ()
        }
      }
      7 =>
        match split_ref.val {
          Some(sp) if !sp.is_disposed() => ignore(sp.reset_to_default())
          _ => ()
        }
      8 =>
        match menu_ref.val {
          Some(m) if !m.is_disposed() =>
            ignore(
              m.open_at_point(
                @locus.Vec2::new(arg0.to_double(), arg1.to_double()),
                workspace_menu_items(),
              ),
            )
          _ => ()
        }
      9 => {
        // WORKSPACE_ACTION_SCROLL_DROP_DOCK
        let clamped = clamp_drop_dock_scroll(arg0.to_double())
        drop_dock_scroll_y.set(clamped)
        match dock_scene_ref.val {
          Some(ds) if scene.contains(ds) =>
            ignore(scene.set_scroll_offset(ds, @locus.Vec2::new(0.0, clamped)))
          _ => ()
        }
      }
      10 => {
        // WORKSPACE_ACTION_REBUILD_MENU
        build_app_menu()
        menu_rebuild_count.update(n => n + 1)
      }
      11 =>
        // WORKSPACE_ACTION_TOGGLE_MENU_SAVE_ENABLED
        if arg0 == 0 {
          menu_can_save.update(v => !v)
        } else {
          menu_can_save.set(arg0 > 0)
        }
      12 =>
        // WORKSPACE_ACTION_TOGGLE_MENU_AUTO_SAVE
        if arg0 == 0 {
          menu_auto_save_checked.update(v => !v)
        } else {
          menu_auto_save_checked.set(arg0 > 0)
        }
      _ => ()
    }
  })

  // 5. Install unified WorkspaceSnapshot provider (cleared on root_owner dispose).
  core.snapshot_provider.val = Some(() => {
    let split_sz = match split_ref.val {
      Some(sp) if !sp.is_disposed() => sp.first_size()
      _ => 0.0
    }
    let (tree_vis, tree_mnt) = match tree_ref.val {
      Some(t) if !t.is_disposed() => (t.visible_count(), t.mounted_count())
      _ => (0, 0)
    }
    let (t_items, t_mnt, t_pin, t_sy, act_idx) = match table_ref.val {
      Some(tb) if !tb.is_disposed() =>
        (
          tb.item_count(),
          tb.mounted_count(),
          tb.pinned_count(),
          tb.scroll_y(),
          tb.index_of_key(active_row_key.val).unwrap_or(-1),
        )
      _ => (0, 0, 0, 0.0, -1)
    }
    let focused_k = match focus.focused() {
      Some(fid) => focus.node_key(fid).unwrap_or("")
      None => ""
    }
    let (ed_text, ed_comm, ed_marked, sel_s, sel_e, has_m, ime_ul, caret_vis) = match
      mounted_editors.get(active_row_key.val) {
      Some((_, ed)) if ed.is_alive() => {
        let st = ed.state()
        let sel = st.selected_range()
        (
          st.display_text(),
          st.committed_text(),
          st.marked_text(),
          sel.start,
          sel.end,
          st.has_marked_text(),
          ed.visible_ime_underline_count(),
          ed.is_caret_scene_visible(),
        )
      }
      _ => ("", "", "", 0, 0, false, 0, false)
    }
    let ctx_open = match menu_ref.val {
      Some(m) if !m.is_disposed() => m.is_open()
      _ => false
    }
    {
      split_first_size: split_sz,
      tree_visible_count: tree_vis,
      tree_mounted_count: tree_mnt,
      table_item_count: t_items,
      table_mounted_count: t_mnt,
      table_pinned_count: t_pin,
      table_scroll_y: t_sy,
      active_row_key: active_row_key.val,
      active_row_index: act_idx,
      active_row_mount_count: row_mount_counts
      .get(active_row_key.val)
      .unwrap_or(0),
      focused_key: focused_k,
      editor_text: ed_text,
      editor_committed_text: ed_comm,
      editor_marked_text: ed_marked,
      editor_sel_start: sel_s,
      editor_sel_end: sel_e,
      editor_has_marked: has_m,
      editor_visible_ime_underlines: ime_ul,
      editor_caret_visible: caret_vis,
      modal_open: modal_open.peek(),
      modal_confirm_count: modal_confirm_count.peek(),
      context_menu_open: ctx_open,
      last_menu_action: last_menu_action.peek(),
      cursor: core.resolve_cursor(),
      active_scopes: rt.diagnostics().active_scopes,
      active_layout_nodes: layout.diagnostics().active_nodes,
      active_scene_nodes: scene.diagnostics().active_nodes,
      active_shaped_texts: scene.diagnostics().active_shaped_texts,
      app_menu_command_count: app_menu_command_count.peek(),
      last_app_menu_command_id: last_app_menu_command_id.peek(),
      menu_can_save: menu_can_save.peek(),
      menu_auto_save_checked: menu_auto_save_checked.peek(),
      menu_rebuild_count: menu_rebuild_count.peek(),
      drop_dock_scroll_y: drop_dock_scroll_y.peek(),
      drop_count: drop_count.peek(),
      last_drop_zone: last_drop_zone.peek(),
    }
  })
  root_owner.on_cleanup(() => {
    core.snapshot_provider.val = None
    dispose_app_menu()
    dispose_menu_a11y()
    split_ref.val = None
    tree_ref.val = None
    dock_layout_ref.val = None
    dock_scene_ref.val = None
    drop_files_scene_ref.val = None
    drop_text_scene_ref.val = None
    drop_hidden_scene_ref.val = None
    table_scroll_ref.val = None
    table_ref.val = None
    menu_ref.val = None
    tooltip_ref.val = None
    overlay_ref.val = None
    btn_modal_scene_ref.val = None
    btn_reorder_scene_ref.val = None
    btn_menu_scene_ref.val = None
    modal_scope_ref.val = None
    app_menu_scope_ref.val = None
    menu_a11y_scope_ref.val = None
    table_items.clear()
    mounted_editors.clear()
    row_mount_counts.clear()
    row_saved_texts.clear()
    row_a11y_nodes.clear()
    row_a11y_cells.clear()
    tree_item_a11y_entries.clear()
  })
}
