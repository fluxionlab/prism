///|
priv struct StbAppMsg {
  id : Int32
  body : String
}

///|
fn render_stb_app_row(
  ctx : @app.ViewCtx,
  rctx : @virtual.VirtualRowCtx[StbAppMsg, Int32],
) -> Unit {
  let row_view = ctx.child_ctx(
    layout_parent=rctx.row_layout,
    scene_parent=rctx.row_scene,
    scope=rctx.scope,
  )
  @app.box(row_view)
  ..style(
    @layout.flex_column()
    .with_width(@layout.percent(1.0))
    .with_padding(@layout.edges_xy(8.0, 4.0)),
  )
  ..children(inner => {
    @app.text(inner, () => rctx.item.get().body)
    ..text_style(@layout.TextStyle::new(font_size=14.0, wrap=@layout.TextWrap::Wrap))
    ..style(@layout.block_style().with_width(@layout.percent(1.0)))
    .mount()
  })
  .mount()
}

///|
test "M-04 VirtualHost: VirtualList StickToBottom converges variable-height wrapping rows on Frame 0, append, resize, and wheel detach/reattach" {
  let list_ref : Ref[@virtual.VirtualList[StbAppMsg, Int32]?] = Ref(None)
  let items_ref : Ref[@delta.RxList[StbAppMsg]?] = Ref(None)

  let initial : Array[StbAppMsg] = []
  for i = 0; i < 16; i = i + 1 {
    let body = if i % 3 == 0 {
      "Message #\{i}: long wrapping paragraph mixing English and 中文多行文本用于验证 StickToBottom 首帧同帧收敛到底部。"
    } else {
      "Short msg #\{i}"
    }
    initial.push({ id: i, body })
  }

  let host = @app.VirtualHost::new(width=320.0, height=240.0, ctx => {
    let items = ctx.scope().with_scope(() => @delta.rx_list(ctx.runtime(), initial))
    items_ref.val = Some(items)
    let vl = @app.virtual_list(
      ctx,
      items,
      config=@virtual.VirtualListConfig::new(
        viewport_width=320.0,
        viewport_height=240.0,
        default_row_height=22.0,
        overscan=2,
        anchor_policy=@virtual.VirtualAnchorPolicy::StickToBottom(
          threshold_px=24.0,
        ),
        max_height_convergence_passes=4,
      ),
      viewport_size=() => (ctx.viewport_width(), ctx.viewport_height()),
      key_of=m => m.id,
      render_row=rctx => render_stb_app_row(ctx, rctx),
    ).unwrap()
    list_ref.val = Some(vl)
  })

  let vl = list_ref.val.unwrap()
  let items = items_ref.val.unwrap()
  let scene = host.app_session().scene_graph()

  // Frame 0 converged all wrapped rows and pinned bottom row flush to viewport bottom!
  assert_true(vl.is_stuck_to_bottom())
  assert_true(vl.stats().height_writebacks > 0)
  assert_eq(vl.scroll_y(), vl.max_scroll_y())
  assert_eq(
    scene.scroll_offset(vl.viewport_scene()),
    Some(@locus.Vec2::new(0.0, vl.max_scroll_y())),
  )
  let last_info = vl.mounted_row_info(15).unwrap()
  let last_world = scene
    .local_to_world_rect(
      last_info.row_scene,
      @locus.Rect::new(0.0, 0.0, 320.0, last_info.height),
    )
    .unwrap()
  assert_true((last_world.max_y() - 240.0).abs() < 1.5)

  // Idle frame after Frame 0 must be completely no-op.
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  assert_eq(host.last_stats().layout_patches, 0)
  assert_true(host.last_stats().is_noop)

  // Append a tall multi-line message -> converges to new max_scroll_y in the SAME frame!
  items.push({
    id: 16,
    body: "Appended tall wrapping message #16 with enough words and 中文内容 so its real height exceeds 60px instead of the 22px estimate.",
  })
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  assert_true(vl.is_stuck_to_bottom())
  assert_true(vl.row_height(16).unwrap() > 50.0)
  assert_eq(vl.scroll_y(), vl.max_scroll_y())
  let appended_info = vl.mounted_row_info(16).unwrap()
  let appended_world = scene
    .local_to_world_rect(
      appended_info.row_scene,
      @locus.Rect::new(0.0, 0.0, 320.0, appended_info.height),
    )
    .unwrap()
  assert_true((appended_world.max_y() - 240.0).abs() < 1.5)

  // Next idle frame is no-op.
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  assert_eq(host.last_stats().layout_patches, 0)
  assert_true(host.last_stats().is_noop)

  // Resize window narrower & shorter -> re-wraps and stays stuck at latest max_scroll_y in same frame.
  ignore(
    host
    .send_event(
      @wire.HostEvent::Resize(width=240.0, height=180.0, scale_factor=1.0),
    )
    .unwrap(),
  )
  assert_true(vl.is_stuck_to_bottom())
  assert_eq(vl.scroll_y(), vl.max_scroll_y())

  // User wheel scrolls up past threshold_px (24.0) -> detaches and stays on history across appends.
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerWheel(
        pointer_id=0,
        x=120.0,
        y=90.0,
        delta_x=0.0,
        delta_y=-80.0,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  assert_false(vl.is_stuck_to_bottom())
  let detached_scroll = vl.scroll_y()
  items.push({ id: 17, body: "Background message while reading history" })
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  assert_false(vl.is_stuck_to_bottom())
  assert_eq(vl.scroll_y(), detached_scroll)

  // Wheel down back to bottom -> re-attaches!
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerWheel(
        pointer_id=0,
        x=120.0,
        y=90.0,
        delta_x=0.0,
        delta_y=500.0,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  assert_true(vl.is_stuck_to_bottom())
  assert_eq(vl.scroll_y(), vl.max_scroll_y())

  list_ref.val = None
  items_ref.val = None
  ignore(host.close().unwrap())
  assert_true(host.diagnostics().is_all_strictly_clean())
}

///|
test "M-04 VirtualHost: @app.split_pane container_size? + Second sizing + bind_second_visible and @app.scroll_view viewport_size?" {
  let split_ref : Ref[@widgets.SplitPane?] = Ref(None)
  let scroll_ref : Ref[@widgets.ScrollView?] = Ref(None)
  let panel_visible_ref : Ref[@delta.Atom[Bool]?] = Ref(None)

  let host = @app.VirtualHost::new(width=800.0, height=500.0, ctx => {
    let panel_visible = ctx.atom(true)
    panel_visible_ref.val = Some(panel_visible)
    let sp = @app.split_pane(
      ctx,
      config=@widgets.SplitPaneConfig::new(
        width=800.0,
        height=500.0,
        initial_size=240.0,
        min_first=200.0,
        min_second=140.0,
        divider_size=6.0,
        sized_pane=@widgets.SplitSizedPane::Second,
      ),
      container_size=() => (ctx.viewport_width(), ctx.viewport_height()),
      pane_a=left => {
        let sv = @app.scroll_view(
          left,
          config=@widgets.ScrollViewConfig::new(
            viewport_width=554.0,
            viewport_height=500.0,
            content_height=Some(1200.0),
          ),
          viewport_size=() => match split_ref.val {
            Some(s) => (s.pane_a_width(), s.pane_a_height())
            None => (554.0, 500.0)
          },
          content=inner => {
            @app.box(inner)
            ..style(@layout.block_style().with_size(@layout.percent(1.0), @layout.px(1200.0)))
            .mount()
          },
        ).unwrap()
        scroll_ref.val = Some(sv)
      },
      pane_b=right => {
        @app.box(right)
        ..style(@layout.block_style().with_size(@layout.percent(1.0), @layout.percent(1.0)))
        .mount()
      },
    ).unwrap()
    split_ref.val = Some(sp)
    sp.bind_second_visible(() => panel_visible.get(), scheduler=ctx.scheduler())
    // Rebind scroll_view now that split_ref is populated so it tracks live pane_a size.
    match scroll_ref.val {
      Some(sv) =>
        sv.bind_viewport_size(
          () => (sp.pane_a_width(), sp.pane_a_height()),
          scheduler=ctx.scheduler(),
        )
      None => ()
    }
  })

  let sp = split_ref.val.unwrap()
  let sv = scroll_ref.val.unwrap()
  let panel_visible = panel_visible_ref.val.unwrap()

  assert_eq(sp.second_size(), 240.0)
  assert_eq(sp.first_size(), 554.0)
  assert_eq(sv.viewport_width(), 554.0)
  assert_eq(sv.viewport_height(), 500.0)

  // Window resize updates SplitPane via container_size?, keeping pane_b at 240
  // and resizing ScrollView via viewport_size?.
  ignore(
    host
    .send_event(
      @wire.HostEvent::Resize(width=1000.0, height=620.0, scale_factor=1.0),
    )
    .unwrap(),
  )
  assert_eq(sp.second_size(), 240.0)
  assert_eq(sp.first_size(), 754.0)
  assert_eq(sv.viewport_width(), 754.0)
  assert_eq(sv.viewport_height(), 620.0)

  // Hide second pane reactively -> pane_a & ScrollView expand to 1000x620.
  panel_visible.set(false)
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  assert_false(sp.is_second_visible())
  assert_eq(sp.divider_size(), 0.0)
  assert_eq(sp.first_size(), 1000.0)
  assert_eq(sv.viewport_width(), 1000.0)

  // Restore second pane -> pane_b returns to 240 and ScrollView shrinks back to 754.
  panel_visible.set(true)
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  assert_true(sp.is_second_visible())
  assert_eq(sp.second_size(), 240.0)
  assert_eq(sp.first_size(), 754.0)
  assert_eq(sv.viewport_width(), 754.0)

  split_ref.val = None
  scroll_ref.val = None
  panel_visible_ref.val = None
  ignore(host.close().unwrap())
  assert_true(host.diagnostics().is_all_strictly_clean())
}

///|
test "M-04 / R-04 VirtualHost: Popover & Tooltip auto_size converge on Frame 0 with flip/clip and Frame 1 is_noop()" {
  let pop_ref : Ref[@widgets.Popover?] = Ref(None)
  let tip_ref : Ref[@widgets.Tooltip?] = Ref(None)
  let pop_text_ref : Ref[@delta.Atom[String]?] = Ref(None)

  let host = @app.VirtualHost::new(width=640.0, height=400.0, ctx => {
    let pop_text = ctx.atom(
      "Initial auto-sized popover body wrapping cleanly inside max_width=200 on Frame 0.",
    )
    pop_text_ref.val = Some(pop_text)

    let root = @app.box(ctx)
      ..style(
        @layout.flex_column()
        .with_size(
          @layout.px(ctx.viewport_width()),
          @layout.px(ctx.viewport_height()),
        ),
      )
    let tip_trigger_ref : Ref[@locus.SceneNodeId?] = Ref(None)
    root.children(body => {
      // Trigger near top-right corner to force vertical flip (TopEnd -> BottomEnd).
      let btn = @app.button(body, () => "Help")
        ..style(
          @layout.flex_row()
          .with_position(@layout.Position::Absolute)
          .with_inset(
            @layout.DimensionEdges::new(
              @layout.px(10.0),
              @layout.auto_dim(),
              @layout.auto_dim(),
              @layout.px(560.0),
            ),
          )
          .with_size(@layout.px(64.0), @layout.px(26.0)),
        )
      tip_trigger_ref.val = Some(btn.scene_node())
    })

    let ol = @app.overlay_layer(ctx).unwrap()
    let pop = @widgets.Popover::try_new(
      ol,
      owner=ctx.scope(),
      config=@widgets.PopoverConfig::new(
        placement=@widgets.OverlayPlacement::BottomStart,
        offset=6.0,
        padding=8.0,
        auto_size=true,
        max_width=Some(200.0),
        max_height=Some(160.0),
      ),
    ).unwrap()
    pop_ref.val = Some(pop)

    // Open popover anchored near bottom-right corner BEFORE Frame 0 renders!
    let anchor = @locus.Rect::new(560.0, 350.0, 64.0, 32.0)
    ignore(
      pop.open_at_anchor(
        anchor,
        mount_layout_content=(open_scope, panel_layout, panel_scene, _r) => {
          let pctx = ctx.child_ctx(
            layout_parent=panel_layout,
            scene_parent=panel_scene,
            scope=open_scope,
          )
          @app.box(pctx)
          ..style(@layout.flex_column().with_padding(@layout.edges_xy(10.0, 8.0)))
          ..children(inner => {
            @app.text(inner, () => pop_text.get())
            ..text_style(
              @layout.TextStyle::new(font_size=13.0, wrap=@layout.TextWrap::Wrap),
            )
            .mount()
          })
          .mount()
        },
      ),
    )

    let tip = @widgets.Tooltip::try_new(
      ol,
      owner=ctx.scope(),
      config=@widgets.TooltipConfig::new(
        delay_ms=0L,
        placement=@widgets.OverlayPlacement::TopEnd,
        offset=6.0,
        padding=8.0,
        auto_size=true,
        max_width=Some(180.0),
        max_height=Some(100.0),
      ),
    ).unwrap()
    match tip_trigger_ref.val {
      Some(tscene) =>
        ignore(
          tip.bind_trigger(
            tscene,
            text="Detailed tooltip measured by LayoutEngine and flipped below top-edge trigger.",
            scope=ctx.scope(),
          ),
        )
      None => ()
    }
    tip_ref.val = Some(tip)
  })

  // Frame 0 already rendered inside VirtualHost::new: Popover must be measured,
  // flipped above the bottom-right anchor, and clamped inside [8..632, 8..392]!
  let pop = pop_ref.val.unwrap()
  let pop_rect0 = pop.current_rect().unwrap()
  assert_true(pop_rect0.width() > 60.0)
  assert_true(pop_rect0.width() <= 200.0 + 1.0e-6)
  assert_true(pop_rect0.height() > 28.0)
  assert_true(pop_rect0.height() <= 160.0 + 1.0e-6)
  assert_true(pop_rect0.max_y() <= 350.0 + 1.0e-6) // flipped above anchor!
  assert_true(pop_rect0.min_x() >= 8.0 - 1.0e-6)
  assert_true(pop_rect0.max_x() <= 632.0 + 1.0e-6)
  assert_eq(
    pop.current_placement(),
    Some(@widgets.OverlayPlacement::TopEnd),
  )

  // Frame 1 (IdleTick): zero patches, zero text measures, DisplayFrame::is_noop() == true!
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  let idle1 = host.last_stats()
  assert_eq(idle1.layout_patches, 0)
  assert_eq(idle1.text_measure_calls, 0)
  assert_true(idle1.is_noop)

  // Dynamic reactive content growth inside open auto_size Popover converges in one frame!
  let pop_text = pop_text_ref.val.unwrap()
  pop_text.set(
    "Expanded dynamic content inside auto-sized popover: line one, line two, line three, line four, ensuring height grows and stays flipped above anchor in a single frame.",
  )
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  let pop_rect2 = pop.current_rect().unwrap()
  assert_true(pop_rect2.height() > pop_rect0.height())
  assert_true(pop_rect2.max_y() <= 350.0 + 1.0e-6)
  assert_true(pop_rect2.min_y() >= 8.0 - 1.0e-6)

  // Next idle frame is strictly no-op again.
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  assert_eq(host.last_stats().layout_patches, 0)
  assert_true(host.last_stats().is_noop)

  assert_true(pop.close())

  // Hover top-right Help button at (590, 22) -> auto_size Tooltip measures,
  // flips below trigger on that exact frame, and next IdleTick is_noop()!
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerMove(pointer_id=0, x=590.0, y=22.0, modifiers=0),
    )
    .unwrap(),
  )
  let tip = tip_ref.val.unwrap()
  assert_true(tip.is_open())
  let tip_rect = tip.current_rect().unwrap()
  assert_true(tip_rect.width() > 60.0)
  assert_true(tip_rect.width() <= 180.0 + 1.0e-6)
  assert_true(tip_rect.height() > 28.0) // wrapped to multiple lines
  assert_true(tip_rect.height() <= 100.0 + 1.0e-6)
  assert_true(tip_rect.min_y() >= 36.0 - 1.0e-6) // flipped below top-edge button!
  assert_true(tip_rect.max_x() <= 632.0 + 1.0e-6)
  let tip_scene = tip.popup_scene().unwrap()
  assert_eq(
    host.app_session().scene_graph().visual(tip_scene).unwrap().clip(),
    @locus.ClipShape::rect(
      @locus.Rect::from_origin_size(@locus.Vec2::zero(), tip_rect.size()),
    ),
  )

  // Verify DrawTextRun was emitted with a valid ShapedTextId on that very frame!
  let frame = host.last_frame().unwrap()
  let mut found_tip_text = false
  for op in frame.display_frame.ops() {
    match op {
      @locus.RenderOp::DrawTextRun(shaped_text~, ..) =>
        if host.text_pool().text_of(shaped_text.to_raw()) ==
          Some(
            "Detailed tooltip measured by LayoutEngine and flipped below top-edge trigger.",
          ) {
          found_tip_text = true
        }
      _ => ()
    }
  }
  assert_true(found_tip_text)

  // Next idle frame after Tooltip opens must be strictly no-op!
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  assert_eq(host.last_stats().layout_patches, 0)
  assert_eq(host.last_stats().text_measure_calls, 0)
  assert_true(host.last_stats().is_noop)

  pop_ref.val = None
  tip_ref.val = None
  pop_text_ref.val = None
  ignore(host.close().unwrap())
  let diag = host.diagnostics()
  assert_true(diag.is_all_strictly_clean())
  assert_eq(diag.pool_active_count, 0)
  assert_eq(diag.pool_violations, 0)
}

///|
fn find_drawn_text_raw_id(host : @app.VirtualHost, target : String) -> Int32? {
  match host.last_frame() {
    None => None
    Some(frame) => {
      for op in frame.display_frame.ops() {
        match op {
          @locus.RenderOp::DrawTextRun(shaped_text~, ..) => {
            let raw = shaped_text.to_raw()
            if host.text_pool().text_of(raw) == Some(target) {
              return Some(raw)
            }
          }
          _ => ()
        }
      }
      None
    }
  }
}

///|
fn pool_has_live_text(host : @app.VirtualHost, target : String) -> Bool {
  let pool = host.text_pool()
  let max_id = pool.measure_calls()
  for id = 1; id <= max_id; id = id + 1 {
    if pool.is_live(id) && pool.text_of(id) == Some(target) {
      return true
    }
  }
  false
}

///|
test "M-04 / DEF-02 VirtualHost: SplitPane second_visible=false keeps divider/pane_b hidden and omits pane_b text & shaped handles across layout and render" {
  let split_ref : Ref[@widgets.SplitPane?] = Ref(None)
  let vis_ref : Ref[@delta.Atom[Bool]?] = Ref(None)
  let secret = "HIDDEN_PANE_B_SECRET_TEXT"
  let primary = "PRIMARY_PANE_A_LABEL"

  // Start initially hidden with clip_panes=false to prove hiding relies on
  // authoritative Display::None + SceneGraph visibility rather than clipping.
  let host = @app.VirtualHost::new(width=640.0, height=360.0, ctx => {
    let vis = ctx.atom(false)
    vis_ref.val = Some(vis)
    let sp = @app.split_pane(
      ctx,
      config=@widgets.SplitPaneConfig::new(
        width=640.0,
        height=360.0,
        initial_size=220.0,
        divider_size=6.0,
        clip_panes=false,
        sized_pane=@widgets.SplitSizedPane::Second,
        second_visible=false,
      ),
      container_size=() => (ctx.viewport_width(), ctx.viewport_height()),
      pane_a=left => @app.text(left, () => primary).mount(),
      pane_b=right => @app.text(right, () => secret).mount(),
    ).unwrap()
    sp.bind_second_visible(() => vis.get(), scheduler=ctx.scheduler())
    split_ref.val = Some(sp)
  })

  let sp = split_ref.val.unwrap()
  let vis = vis_ref.val.unwrap()
  let scene = host.app_session().scene_graph()

  // 1) Frame 0 with initial second_visible=false:
  //    divider_scene & pane_b_scene remain Some(false), pane_b text is never shaped or drawn.
  assert_false(sp.is_second_visible())
  assert_eq(scene.visible(sp.divider_scene()), Some(false))
  assert_eq(scene.visible(sp.pane_b_scene()), Some(false))
  assert_true(find_drawn_text_raw_id(host, primary) is Some(_))
  assert_true(find_drawn_text_raw_id(host, secret) is None)
  assert_false(pool_has_live_text(host, secret))
  assert_eq(host.text_pool().active_count(), 1)

  // 2) Hidden-state resize & theme color change keep divider & pane_b hidden.
  sp.set_theme_colors(
    @widgets.SplitPaneThemeColors::new(
      divider_color=@locus.Color::from_rgb8(80, 90, 105),
    ),
  )
  ignore(
    host
    .send_event(
      @wire.HostEvent::Resize(width=760.0, height=400.0, scale_factor=1.0),
    )
    .unwrap(),
  )
  assert_eq(sp.first_size(), 760.0)
  assert_eq(scene.visible(sp.divider_scene()), Some(false))
  assert_eq(scene.visible(sp.pane_b_scene()), Some(false))
  assert_true(find_drawn_text_raw_id(host, secret) is None)
  assert_false(pool_has_live_text(host, secret))

  // 3) Expand via bind_second_visible -> divider & pane_b become visible,
  //    restore saved tail width (220.0), draw pane_b text, and next idle frame is_noop().
  vis.set(true)
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  assert_true(sp.is_second_visible())
  assert_eq(sp.second_size(), 220.0)
  assert_eq(sp.first_size(), 534.0)
  assert_eq(scene.visible(sp.divider_scene()), Some(true))
  assert_eq(scene.visible(sp.pane_b_scene()), Some(true))
  let secret_id = find_drawn_text_raw_id(host, secret).unwrap()
  assert_true(host.text_pool().is_live(secret_id))
  assert_true(pool_has_live_text(host, secret))

  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  assert_eq(host.last_stats().layout_patches, 0)
  assert_true(host.last_stats().is_noop)

  // 4) Runtime hide via bind_second_visible(() => false) -> divider & pane_b stay Some(false),
  //    pane_b text is omitted from DisplayFrame, and its old ShapedTextId is retired!
  vis.set(false)
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  assert_false(sp.is_second_visible())
  assert_eq(sp.first_size(), 760.0)
  assert_eq(sp.divider_size(), 0.0)
  assert_eq(sp.second_size(), 0.0)
  assert_eq(scene.visible(sp.divider_scene()), Some(false))
  assert_eq(scene.visible(sp.pane_b_scene()), Some(false))
  assert_true(find_drawn_text_raw_id(host, secret) is None)
  assert_false(host.text_pool().is_live(secret_id))
  assert_false(pool_has_live_text(host, secret))

  // Next idle frame after hiding is strictly no-op.
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  assert_eq(host.last_stats().layout_patches, 0)
  assert_true(host.last_stats().is_noop)

  // 5) Re-expand after updating saved second size while hidden (set_second_size(260.0)).
  ignore(sp.set_second_size(260.0))
  vis.set(true)
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  assert_true(sp.is_second_visible())
  assert_eq(sp.second_size(), 260.0)
  assert_eq(sp.first_size(), 494.0)
  assert_eq(scene.visible(sp.divider_scene()), Some(true))
  assert_eq(scene.visible(sp.pane_b_scene()), Some(true))
  assert_true(find_drawn_text_raw_id(host, secret) is Some(_))
  assert_true(pool_has_live_text(host, secret))

  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  assert_eq(host.last_stats().layout_patches, 0)
  assert_true(host.last_stats().is_noop)

  split_ref.val = None
  vis_ref.val = None
  ignore(host.close().unwrap())
  let diag = host.diagnostics()
  assert_true(diag.is_all_strictly_clean())
  assert_eq(diag.pool_active_count, 0)
  assert_eq(diag.pool_violations, 0)
}
