///|
test "M-04 SplitPane SplitSizedPane::Second fixed tail size on resize, drag, reset, and vertical orientation" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let owner = rt.create_scope()

  // Pure geometry check for Second mode.
  let cfg_h = @widgets.SplitPaneConfig::new(
    direction=@widgets.SplitDirection::Horizontal,
    width=800.0,
    height=400.0,
    initial_size=260.0,
    default_size=Some(240.0),
    min_first=200.0,
    min_second=140.0,
    divider_size=6.0,
    sized_pane=@widgets.SplitSizedPane::Second,
  )
  let g0 = @widgets.compute_split_geometry(cfg_h, 260.0)
  assert_eq(g0.second_size, 260.0)
  assert_eq(g0.divider_size, 6.0)
  assert_eq(g0.first_size, 534.0)

  let split = @widgets.SplitPane::try_new(
    rt,
    layout,
    scene,
    router,
    owner~,
    config=cfg_h,
  ).unwrap()
  ignore(split.sync_layout(measurer))
  assert_eq(split.sized_pane(), @widgets.SplitSizedPane::Second)
  assert_true(split.is_second_visible())
  assert_eq(split.first_size(), 534.0)
  assert_eq(split.second_size(), 260.0)

  // Window resize widens container -> pane_b stays fixed at 260, pane_a grows.
  split.set_size(1000.0, 400.0)
  assert_eq(split.second_size(), 260.0)
  assert_eq(split.first_size(), 734.0)

  // Window shrinks tightly so min_first=200 clamps pane_b to 194 -> widening restores 260!
  split.set_size(400.0, 400.0)
  assert_eq(split.first_size(), 200.0)
  assert_eq(split.second_size(), 194.0)
  split.set_size(900.0, 400.0)
  assert_eq(split.second_size(), 260.0)
  assert_eq(split.first_size(), 634.0)

  // Dragging divider left by -40 grows pane_b from 260 -> 300 and updates saved size.
  ignore(split.sync_layout(measurer))
  ignore(scene.flush_frame(viewport=@locus.Rect::new(0.0, 0.0, 900.0, 400.0)))
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(
        @locus.Vec2::new(637.0, 200.0),
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  assert_true(split.is_dragging())
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(597.0, 200.0)),
    ),
  )
  assert_eq(split.second_size(), 300.0)
  assert_eq(split.first_size(), 594.0)
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::up(
        @locus.Vec2::new(597.0, 200.0),
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  assert_false(split.is_dragging())

  // Subsequent resize preserves the dragged second pane size (300.0).
  split.set_size(1100.0, 400.0)
  assert_eq(split.second_size(), 300.0)
  assert_eq(split.first_size(), 794.0)

  // Reset returns second pane to default_size (240.0).
  ignore(split.reset_to_default())
  assert_eq(split.second_size(), 240.0)
  assert_eq(split.first_size(), 854.0)

  // Vertical Second-sized pane (e.g., fixed bottom panel).
  let split_v = @widgets.SplitPane::try_new(
    rt,
    layout,
    scene,
    router,
    owner~,
    config=@widgets.SplitPaneConfig::new(
      direction=@widgets.SplitDirection::Vertical,
      width=600.0,
      height=500.0,
      initial_size=150.0,
      min_first=100.0,
      min_second=80.0,
      divider_size=6.0,
      sized_pane=@widgets.SplitSizedPane::Second,
    ),
  ).unwrap()
  assert_eq(split_v.second_size(), 150.0)
  assert_eq(split_v.first_size(), 344.0)
  split_v.set_size(600.0, 700.0)
  assert_eq(split_v.second_size(), 150.0)
  assert_eq(split_v.first_size(), 544.0)

  owner.dispose()
  assert_eq(router.diagnostics().active_listeners, 0)
  assert_eq(router.diagnostics().active_captures, 0)
  router.dispose()
  scene.dispose()
  assert_true(rt.diagnostics().is_clean())
  assert_true(layout.diagnostics().is_clean())
  assert_true(scene.diagnostics().is_strictly_clean())
  assert_true(router.diagnostics().is_strictly_clean())
  measurer.assert_clean()
}

///|
test "M-04 SplitPane set_second_visible & bind_second_visible: hides divider/pane_b, releases drag capture, expands pane_a 100%, restores tail size" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let owner = rt.create_scope()

  let split = @widgets.SplitPane::try_new(
    rt,
    layout,
    scene,
    router,
    owner~,
    config=@widgets.SplitPaneConfig::new(
      width=800.0,
      height=400.0,
      initial_size=260.0,
      min_first=200.0,
      min_second=120.0,
      divider_size=6.0,
      sized_pane=@widgets.SplitSizedPane::Second,
    ),
  ).unwrap()
  ignore(split.sync_layout(measurer))
  ignore(scene.flush_frame(viewport=@locus.Rect::new(0.0, 0.0, 800.0, 400.0)))

  // Start dragging divider so capture is active, then hide second pane mid-drag!
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(
        @locus.Vec2::new(537.0, 200.0),
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  assert_true(split.is_dragging())
  assert_eq(router.captured_node(0), Some(split.divider_scene()))

  split.set_second_visible(false)
  assert_false(split.is_second_visible())
  assert_false(split.is_dragging())
  assert_eq(router.captured_node(0), None)
  assert_eq(split.divider_size(), 0.0)
  assert_eq(split.second_size(), 0.0)
  assert_eq(split.first_size(), 800.0)
  assert_eq(split.pane_a_width(), 800.0)
  assert_eq(split.pane_b_width(), 0.0)
  assert_eq(scene.visible(split.divider_scene()), Some(false))
  assert_eq(scene.visible(split.pane_b_scene()), Some(false))

  // Container resize while hidden keeps pane_a at 100% and preserves saved tail width.
  split.set_size(1000.0, 500.0)
  assert_eq(split.first_size(), 1000.0)
  assert_eq(split.divider_size(), 0.0)
  assert_eq(split.second_size(), 0.0)

  // Re-showing restores saved second width (260.0) and visibility!
  split.set_second_visible(true)
  assert_true(split.is_second_visible())
  assert_eq(split.divider_size(), 6.0)
  assert_eq(split.second_size(), 260.0)
  assert_eq(split.first_size(), 734.0)
  assert_eq(scene.visible(split.divider_scene()), Some(true))
  assert_eq(scene.visible(split.pane_b_scene()), Some(true))

  // Reactive bind_second_visible + rebind replaces old effect cleanly.
  let vis_a = owner.with_scope(() => @delta.Atom::new(rt, false))
  let vis_b = owner.with_scope(() => @delta.Atom::new(rt, true))
  let a_reads : Ref[Int32] = Ref(0)
  split.bind_second_visible(() => {
    a_reads.val = a_reads.val + 1
    vis_a.get()
  })
  assert_false(split.is_second_visible())
  assert_eq(split.first_size(), 1000.0)

  // Rebind to vis_b; mutating vis_a must no longer re-run or affect split.
  let reads_before_rebind = a_reads.val
  split.bind_second_visible(() => vis_b.get())
  assert_true(split.is_second_visible())
  assert_eq(split.second_size(), 260.0)
  vis_a.set(true)
  assert_eq(a_reads.val, reads_before_rebind)
  vis_b.set(false)
  assert_false(split.is_second_visible())
  assert_eq(split.first_size(), 1000.0)

  // Initially hidden First-mode SplitPane restores initial geometry on show.
  let hidden_first = @widgets.SplitPane::try_new(
    rt,
    layout,
    scene,
    router,
    owner~,
    config=@widgets.SplitPaneConfig::new(
      width=600.0,
      height=300.0,
      initial_size=360.0,
      divider_size=6.0,
      sized_pane=@widgets.SplitSizedPane::First,
      second_visible=false,
    ),
  ).unwrap()
  assert_false(hidden_first.is_second_visible())
  assert_eq(hidden_first.first_size(), 600.0)
  assert_eq(hidden_first.divider_size(), 0.0)
  assert_eq(scene.visible(hidden_first.divider_scene()), Some(false))
  assert_eq(scene.visible(hidden_first.pane_b_scene()), Some(false))
  // DEF-02: sync_layout while initially hidden must keep divider_scene & pane_b_scene invisible!
  ignore(hidden_first.sync_layout(measurer))
  assert_eq(scene.visible(hidden_first.divider_scene()), Some(false))
  assert_eq(scene.visible(hidden_first.pane_b_scene()), Some(false))
  // Hidden-state mutations (set_size, set_theme_colors, set_first_size, set_second_size, reset_to_default)
  // followed by sync_layout must preserve Display::None and scene.visible == Some(false).
  hidden_first.set_size(640.0, 320.0)
  hidden_first.set_theme_colors(
    @widgets.SplitPaneThemeColors::new(
      divider_color=@locus.Color::from_rgb8(90, 96, 110),
    ),
  )
  ignore(hidden_first.set_first_size(300.0))
  ignore(hidden_first.set_second_size(200.0))
  ignore(hidden_first.reset_to_default())
  ignore(hidden_first.sync_layout(measurer))
  assert_eq(scene.visible(hidden_first.divider_scene()), Some(false))
  assert_eq(scene.visible(hidden_first.pane_b_scene()), Some(false))
  assert_eq(hidden_first.first_size(), 640.0)
  assert_eq(hidden_first.divider_size(), 0.0)
  assert_eq(hidden_first.second_size(), 0.0)
  // Showing restores updated saved second size (200.0) and scene visibility after sync_layout.
  hidden_first.set_second_visible(true)
  ignore(hidden_first.sync_layout(measurer))
  assert_eq(scene.visible(hidden_first.divider_scene()), Some(true))
  assert_eq(scene.visible(hidden_first.pane_b_scene()), Some(true))
  assert_eq(hidden_first.second_size(), 200.0)
  assert_eq(hidden_first.divider_size(), 6.0)
  assert_eq(hidden_first.first_size(), 434.0)

  // Runtime toggle visible -> hidden -> sync_layout must also keep divider_scene & pane_b_scene invisible.
  hidden_first.set_second_visible(false)
  ignore(hidden_first.sync_layout(measurer))
  assert_eq(scene.visible(hidden_first.divider_scene()), Some(false))
  assert_eq(scene.visible(hidden_first.pane_b_scene()), Some(false))

  owner.dispose()
  assert_eq(router.diagnostics().active_listeners, 0)
  assert_eq(router.diagnostics().active_captures, 0)
  router.dispose()
  scene.dispose()
  assert_true(rt.diagnostics().is_clean())
  assert_true(layout.diagnostics().is_clean())
  assert_true(scene.diagnostics().is_strictly_clean())
  assert_true(router.diagnostics().is_strictly_clean())
  measurer.assert_clean()
}

///|
test "M-04 Popover & Tooltip auto_size: real LayoutEngine measurement, max_width/max_height clamping, viewport flip, clip sync, and zero leaks" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let owner = rt.create_scope()

  let vp = @locus.Rect::new(0.0, 0.0, 480.0, 320.0)
  let layer = @widgets.OverlayLayer::try_new(
    rt,
    scene,
    router,
    owner~,
    viewport=vp,
    layout~,
  ).unwrap()

  // 1) Popover auto_size near bottom-right corner flips BottomStart -> TopEnd
  //    using real LayoutEngine content measurement & max_width/max_height bounds.
  let pop = @widgets.Popover::try_new(
    layer,
    owner~,
    config=@widgets.PopoverConfig::new(
      placement=@widgets.OverlayPlacement::BottomStart,
      offset=6.0,
      padding=8.0,
      auto_size=true,
      max_width=Some(180.0),
      max_height=Some(120.0),
    ),
  ).unwrap()

  let anchor = @locus.Rect::new(400.0, 270.0, 60.0, 28.0)
  ignore(
    pop.open_at_anchor(
      anchor,
      mount_layout_content=(open_scope, panel_layout, panel_scene, _r) => {
        let box_s = scene.create_node(
          visual=@locus.NodeVisual::container(),
          scope=open_scope,
        )
        ignore(scene.append_child(panel_scene, box_s))
        let box_l = layout.create_node(
          style=@layout.flex_column()
            .with_padding(@layout.edges_xy(10.0, 8.0))
            .with_row_gap(@layout.lp_px(4.0)),
          user_tag=box_s.to_u64(),
          owner=open_scope,
        )
        ignore(layout.append_child(panel_layout, box_l))
        let txt_s = scene.create_node(
          visual=@locus.NodeVisual::from_text_run(
            @locus.TextRunVisual::new(@locus.Color::from_rgb8(20, 24, 32)),
          ),
          scope=open_scope,
        )
        ignore(scene.append_child(box_s, txt_s))
        let txt_l = layout.create_text_node(
          "Auto-sized popover content that wraps across multiple lines inside max_width=180 without heuristic estimation.",
          text_style=@layout.TextStyle::new(
            font_size=13.0,
            wrap=@layout.TextWrap::Wrap,
          ),
          user_tag=txt_s.to_u64(),
          owner=open_scope,
        )
        ignore(layout.append_child(box_l, txt_l))
        layer.track_text_node(txt_l, open_scope)
      },
    ),
  )

  let placed_pop = pop.sync_auto_size(measurer).unwrap()
  assert_true(placed_pop.rect.width() > 60.0)
  assert_true(placed_pop.rect.width() <= 180.0 + 1.0e-6)
  assert_true(placed_pop.rect.height() > 30.0)
  assert_true(placed_pop.rect.height() <= 120.0 + 1.0e-6)
  assert_true(placed_pop.flipped_main)
  assert_true(placed_pop.rect.max_y() <= anchor.min_y() + 1.0e-6)
  assert_true(placed_pop.rect.min_x() >= 8.0 - 1.0e-6)
  assert_true(placed_pop.rect.max_x() <= 472.0 + 1.0e-6)
  let p_scene = pop.panel_scene().unwrap()
  assert_eq(scene.rect(p_scene), Some(placed_pop.rect))
  assert_eq(
    scene.visual(p_scene).unwrap().clip(),
    @locus.ClipShape::rect(
      @locus.Rect::from_origin_size(@locus.Vec2::zero(), placed_pop.rect.size()),
    ),
  )
  // Theme update preserves auto_size ClipShape.
  pop.set_theme_colors(
    @widgets.PopoverThemeColors::new(
      background_color=@locus.Color::from_rgb8(30, 34, 42),
    ),
  )
  assert_eq(
    scene.visual(p_scene).unwrap().clip(),
    @locus.ClipShape::rect(
      @locus.Rect::from_origin_size(@locus.Vec2::zero(), placed_pop.rect.size()),
    ),
  )
  // Idle sync_layout emits 0 patches.
  assert_eq(layer.sync_layout(measurer), 0)
  assert_true(pop.close())

  // 2) Tooltip auto_size: short text shrinks tighter than default 160px,
  //    long text wraps under max_width and flips when anchored near top-right.
  let trigger = scene.create_node(
    visual=@locus.NodeVisual::container(),
    rect=@locus.Rect::new(410.0, 12.0, 54.0, 24.0),
    scope=owner,
  )
  ignore(scene.append_child(scene.root(), trigger))
  ignore(scene.flush_frame(viewport=vp))

  let tip = @widgets.Tooltip::try_new(
    layer,
    owner~,
    config=@widgets.TooltipConfig::new(
      delay_ms=0L,
      width=160.0,
      height=28.0,
      placement=@widgets.OverlayPlacement::TopEnd,
      offset=6.0,
      padding=8.0,
      auto_size=true,
      max_width=Some(150.0),
      max_height=Some(90.0),
    ),
  ).unwrap()

  // Short text shrinks well below 160px.
  assert_eq(
    tip.notify_enter(trigger, text="OK", now_ms=0L),
    @widgets.TooltipPhase::Open,
  )
  let short_placed = tip.sync_auto_size(measurer).unwrap()
  assert_true(short_placed.rect.width() > 16.0)
  assert_true(short_placed.rect.width() < 80.0)
  assert_true(short_placed.flipped_main) // near top (y=12) -> flips below trigger
  assert_true(short_placed.rect.min_y() >= 36.0)
  let short_h = short_placed.rect.height()
  assert_true(tip.cancel())

  // Long text wraps under max_width=150 and grows taller than single line!
  assert_eq(
    tip.notify_enter(
      trigger,
      text="Long explanatory tooltip message that wraps onto multiple lines under max_width=150.",
      now_ms=10L,
    ),
    @widgets.TooltipPhase::Open,
  )
  let long_placed = tip.sync_auto_size(measurer).unwrap()
  assert_true(long_placed.rect.width() <= 150.0 + 1.0e-6)
  assert_true(long_placed.rect.height() > short_h + 6.0)
  assert_true(long_placed.rect.height() <= 90.0 + 1.0e-6)
  assert_true(long_placed.flipped_main)
  assert_true(long_placed.rect.max_x() <= 472.0 + 1.0e-6)
  let t_scene = tip.popup_scene().unwrap()
  assert_eq(scene.rect(t_scene), Some(long_placed.rect))
  assert_eq(
    scene.visual(t_scene).unwrap().clip(),
    @locus.ClipShape::rect(
      @locus.Rect::from_origin_size(
        @locus.Vec2::zero(),
        long_placed.rect.size(),
      ),
    ),
  )
  assert_eq(layer.sync_layout(measurer), 0)

  owner.dispose()
  ignore(layout.release_retired_shaped_texts(measurer))
  let _ = scene.drain_retired_shaped_texts()
  assert_true(rt.diagnostics().is_clean())
  assert_true(layout.diagnostics().is_clean())
  assert_true(scene.diagnostics().is_strictly_clean())
  assert_true(router.diagnostics().is_strictly_clean())
  measurer.assert_clean()
}
