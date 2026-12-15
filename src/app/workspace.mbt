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
fn workspace_menu_items() -> Array[@widgets.ContextMenuItem] {
  [
    @widgets.ContextMenuItem::action("pin-row", "Pin Active Row"),
    @widgets.ContextMenuItem::action("open-modal", "Open Confirm Dialog"),
    @widgets.ContextMenuItem::separator(),
    @widgets.ContextMenuItem::action("reset-split", "Reset Split Pane"),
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
  let cursors = core.cursors
  let root_owner = ctx.owner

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
  let active_row_key : Ref[Int32] = Ref(0)
  let pinned_row_key : Ref[Int32] = Ref(0)
  let row_mount_counts : Map[Int32, Int32] = Map([])
  let row_saved_texts : Map[Int32, String] = Map([])
  let mounted_editors : Map[Int32, (@focus.FocusId, @editor.TextEditorView)] = Map(
    [],
  )

  let row_ids : Array[Int32] = Array(capacity=WORKSPACE_ROW_COUNT)
  for i = 0; i < WORKSPACE_ROW_COUNT; i = i + 1 {
    row_ids.push(i)
  }
  let table_items = root_owner.with_scope(() => @delta.rx_list(rt, row_ids))

  // References populated during construction for cross-widget coordination.
  let split_ref : Ref[@widgets.SplitPane?] = Ref(None)
  let tree_ref : Ref[@virtual.VirtualTree[String, String]?] = Ref(None)
  let table_scroll_ref : Ref[@widgets.ScrollView?] = Ref(None)
  let table_ref : Ref[@virtual.VirtualTable[Int32, Int32]?] = Ref(None)
  let menu_ref : Ref[@widgets.ContextMenu?] = Ref(None)
  let overlay_ref : Ref[@widgets.OverlayLayer?] = Ref(None)

  let sync_pane_sizes = (geom : @widgets.SplitPaneGeometry) => {
    let pa_w = clamp_workspace_dim(geom.first_rect.width(), 0.0)
    let pa_h = clamp_workspace_dim(geom.first_rect.height(), 0.0)
    let pb_w = clamp_workspace_dim(geom.second_rect.width(), 0.0)
    let pb_h = clamp_workspace_dim(geom.second_rect.height(), 0.0)
    let table_h = clamp_workspace_dim(pb_h - WORKSPACE_TOOLBAR_HEIGHT, 64.0)
    match tree_ref.val {
      Some(t) if !t.is_disposed() => t.set_viewport_size(pa_w, pa_h)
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
  let toolbar_bg = @locus.Color::from_rgb8(241, 245, 249)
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
    split.bind_container_size(() => {
      (
        ctx.viewport_width(),
        clamp_workspace_dim(
          ctx.viewport_height() - WORKSPACE_STATUS_BAR_HEIGHT,
          120.0,
        ),
      )
    })

    // 1a. Left pane: collapsible VirtualTree navigation tree.
    let pane_a_w = split.pane_a_width()
    let pane_a_h = split.pane_a_height()
    let tree = @virtual.VirtualTree::try_new(
      rt,
      layout,
      scene,
      roots=make_workspace_tree_roots(),
      owner=root_owner,
      config=@virtual.VirtualTreeConfig::new(
        viewport_width=pane_a_w,
        viewport_height=pane_a_h,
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
      },
    ).unwrap()
    tree_ref.val = Some(tree)
    ignore(focus.set_scene_node(tree_focus_id, Some(tree.viewport_scene())))

    // 1b. Right pane: toolbar + ScrollView(delegate_scroll_offset=true) + 100k VirtualTable.
    let pane_b_ctx : ViewCtx = {
      core,
      owner: root_owner,
      parent_layout: split.pane_b_layout(),
      parent_scene: split.pane_b_scene(),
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
      // Toolbar (height 36px)
      ignore(
        box(rc)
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
        ..background(toolbar_bg)
        ..children(tb => {
          let b_modal = button(tb, () => "Modal", text_style=btn_style)
            ..style(
              @layout.flex_row()
              .with_size(@layout.px(88.0), @layout.px(28.0))
              .with_align_items(@layout.AlignItems::Center)
              .with_justify_content(@layout.JustifyContent::Center),
            )
            ..on_click(() => modal_open.set(true))
          ignore(
            focus.set_scene_node(btn_modal_focus, Some(b_modal.scene_node())),
          )
          ignore(
            focus.on_key(
              btn_modal_focus,
              kctx => {
                let ev = kctx.event()
                if ev.is_down_or_repeat() &&
                  (ev.key() == @focus.KeyCode::Enter ||
                  ev.key() == @focus.KeyCode::Space) {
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
              .with_align_items(@layout.AlignItems::Center)
              .with_justify_content(@layout.JustifyContent::Center),
            )
            ..on_click(() => do_reorder_rows(0, 2))
          ignore(
            focus.set_scene_node(
              btn_reorder_focus,
              Some(b_reorder.scene_node()),
            ),
          )

          let b_menu = button(tb, () => "Menu", text_style=btn_style)
            ..style(
              @layout.flex_row()
              .with_size(@layout.px(88.0), @layout.px(28.0))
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
          ignore(
            focus.set_scene_node(btn_menu_focus, Some(b_menu.scene_node())),
          )
        }),
      )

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
            Some(tb) if !tb.is_disposed() => ignore(tb.set_scroll_offset(sx, sy))
            _ => ()
          }
        }),
      ).unwrap()
      table_scroll_ref.val = Some(table_scroll)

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
          } else if cctx.column_index == 1 {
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
              let initial_txt = match row_saved_texts.get(key) {
                Some(s) => s
                None =>
                  if key == 0 {
                    "Hello"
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
                selection_color=@locus.Color::from_rgba(
                  0.23, 0.51, 0.96, 0.32,
                ),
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
                  config=@editor.EditorConfig::new(single_line=true),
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
          }
        },
      ).unwrap()
      table_ref.val = Some(table)
      // Pin initial active row 0 so it remains mounted & queryable from frame 0.
      ignore(table.pin_key(0))
      pinned_row_key.val = 0
    })

    // 2. Bottom status bar (height 32px)
    ignore(
      box(root_body)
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
        ignore(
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
          )..style(@layout.block_style().with_height(@layout.px(20.0))),
        )
        let b_status = button(sb, () => "Status", text_style=btn_style)..style(
          @layout.flex_row()
          .with_size(@layout.px(76.0), @layout.px(24.0))
          .with_align_items(@layout.AlignItems::Center)
          .with_justify_content(@layout.JustifyContent::Center),
        )
        ignore(
          focus.set_scene_node(btn_status_focus, Some(b_status.scene_node())),
        )
      }),
    )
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
  ).unwrap()
  overlay_ref.val = Some(overlay_layer)

  let context_menu = @widgets.ContextMenu::try_new(
    overlay_layer,
    owner=root_owner,
    config=@widgets.ContextMenuConfig::new(width=180.0, item_height=28.0),
    on_select=Some(action_id => {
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
          Some(tb) if !tb.is_disposed() =>
            ignore(tb.pin_key(active_row_key.val))
          _ => ()
        }
      }
    }),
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
                      (ev.key() == @focus.KeyCode::Enter ||
                      ev.key() == @focus.KeyCode::Space) {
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
                      (ev.key() == @focus.KeyCode::Enter ||
                      ev.key() == @focus.KeyCode::Space) {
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
    let (
      ed_text,
      ed_comm,
      ed_marked,
      sel_s,
      sel_e,
      has_m,
      ime_ul,
      caret_vis,
    ) = match mounted_editors.get(active_row_key.val) {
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
      active_row_mount_count: row_mount_counts.get(active_row_key.val).unwrap_or(
        0,
      ),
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
      cursor: cursors.resolve_cursor(router, scene, pointer_id=0),
      active_scopes: rt.diagnostics().active_scopes,
      active_layout_nodes: layout.diagnostics().active_nodes,
      active_scene_nodes: scene.diagnostics().active_nodes,
      active_shaped_texts: scene.diagnostics().active_shaped_texts,
    }
  })
  root_owner.on_cleanup(() => {
    core.snapshot_provider.val = None
    mounted_editors.clear()
    row_mount_counts.clear()
    row_saved_texts.clear()
  })
}
