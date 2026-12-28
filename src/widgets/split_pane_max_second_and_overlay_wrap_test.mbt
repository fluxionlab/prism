///|
test "M-02.2 SplitPane max_second symmetric clamping across Horizontal/Vertical, First/Second, drag, setters, resize, visibility, and sanitization" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let owner = rt.create_scope()

  // 1) Sanitization symmetry with max_first: negative / NaN / +Inf / -Inf / < min_second clamp to min_second.
  let nan = 0.0 / 0.0
  let pos_inf = 1.0 / 0.0
  let neg_inf = -1.0 / 0.0
  let cfg_neg = @widgets.SplitPaneConfig::new(
    width=600.0,
    height=300.0,
    initial_size=200.0,
    min_first=80.0,
    max_first=Some(-25.0),
    min_second=120.0,
    max_second=Some(-40.0),
  )
  assert_eq(cfg_neg.max_first, Some(80.0))
  assert_eq(cfg_neg.max_second, Some(120.0))

  let cfg_nan = @widgets.SplitPaneConfig::new(
    width=600.0,
    height=300.0,
    initial_size=200.0,
    min_second=90.0,
    max_second=Some(nan),
  )
  assert_eq(cfg_nan.max_second, Some(90.0))

  let cfg_inf = @widgets.SplitPaneConfig::new(
    width=600.0,
    height=300.0,
    initial_size=200.0,
    min_second=0.0,
    max_second=Some(pos_inf),
  )
  assert_eq(cfg_inf.max_second, Some(0.0))

  let cfg_ninf = @widgets.SplitPaneConfig::new(
    width=600.0,
    height=300.0,
    initial_size=200.0,
    min_second=60.0,
    max_second=Some(neg_inf),
  )
  assert_eq(cfg_ninf.max_second, Some(60.0))

  let cfg_below_min = @widgets.SplitPaneConfig::new(
    width=600.0,
    height=300.0,
    initial_size=200.0,
    min_second=110.0,
    max_second=Some(45.0),
  )
  assert_eq(cfg_below_min.max_second, Some(110.0))

  // 2) Pure geometry: Horizontal + First mode with max_second=Some(240.0).
  //    width=800, divider=6 => available=794 => first_size >= 794 - 240 = 554.
  let cfg_h_first = @widgets.SplitPaneConfig::new(
    direction=@widgets.SplitDirection::Horizontal,
    width=800.0,
    height=400.0,
    initial_size=300.0,
    default_size=Some(200.0),
    min_first=100.0,
    min_second=120.0,
    max_second=Some(240.0),
    divider_size=6.0,
    sized_pane=@widgets.SplitSizedPane::First,
  )
  let ghf0 = @widgets.compute_split_geometry(cfg_h_first, 300.0)
  assert_eq(ghf0.first_size, 554.0)
  assert_eq(ghf0.second_size, 240.0)
  assert_eq(ghf0.first_size + ghf0.divider_size + ghf0.second_size, 800.0)
  let ghf1 = @widgets.compute_split_geometry(cfg_h_first, 620.0)
  assert_eq(ghf1.first_size, 620.0)
  assert_eq(ghf1.second_size, 174.0)
  let ghf2 = @widgets.compute_split_geometry(cfg_h_first, 750.0)
  assert_eq(ghf2.first_size, 674.0)
  assert_eq(ghf2.second_size, 120.0)

  // 3) Pure geometry: Horizontal + Second mode with max_second=Some(240.0).
  let cfg_h_second = @widgets.SplitPaneConfig::new(
    direction=@widgets.SplitDirection::Horizontal,
    width=800.0,
    height=400.0,
    initial_size=360.0,
    default_size=Some(320.0),
    min_first=200.0,
    min_second=120.0,
    max_second=Some(240.0),
    divider_size=6.0,
    sized_pane=@widgets.SplitSizedPane::Second,
  )
  let ghs0 = @widgets.compute_split_geometry(cfg_h_second, 360.0)
  assert_eq(ghs0.second_size, 240.0)
  assert_eq(ghs0.first_size, 554.0)
  assert_eq(ghs0.first_size + ghs0.divider_size + ghs0.second_size, 800.0)
  let ghs_lo = @widgets.compute_split_geometry(cfg_h_second, 60.0)
  assert_eq(ghs_lo.second_size, 120.0)
  assert_eq(ghs_lo.first_size, 674.0)

  // 4) Pure geometry: Over-constrained max_first + max_second < available.
  //    Primary sized pane's max wins symmetrically while preserving partition sum.
  let cfg_over_first = @widgets.SplitPaneConfig::new(
    width=1006.0,
    height=300.0,
    initial_size=300.0,
    max_first=Some(400.0),
    max_second=Some(300.0),
    divider_size=6.0,
    sized_pane=@widgets.SplitSizedPane::First,
  )
  let gof = @widgets.compute_split_geometry(cfg_over_first, 300.0)
  assert_eq(gof.first_size, 400.0)
  assert_eq(gof.second_size, 600.0)
  assert_eq(gof.first_size + gof.divider_size + gof.second_size, 1006.0)

  let cfg_over_second = @widgets.SplitPaneConfig::new(
    width=1006.0,
    height=300.0,
    initial_size=500.0,
    max_first=Some(400.0),
    max_second=Some(300.0),
    divider_size=6.0,
    sized_pane=@widgets.SplitSizedPane::Second,
  )
  let gos = @widgets.compute_split_geometry(cfg_over_second, 500.0)
  assert_eq(gos.second_size, 300.0)
  assert_eq(gos.first_size, 700.0)
  assert_eq(gos.first_size + gos.divider_size + gos.second_size, 1006.0)

  // 5) Live SplitPane (Horizontal + First mode): initial clamp, drag, setters, resize, reset.
  let split_first = @widgets.SplitPane::try_new(
    rt,
    layout,
    scene,
    router,
    owner~,
    config=cfg_h_first,
  ).unwrap()
  ignore(split_first.sync_layout(measurer))
  ignore(scene.flush_frame(viewport=@locus.Rect::new(0.0, 0.0, 800.0, 400.0)))
  assert_eq(split_first.first_size(), 554.0)
  assert_eq(split_first.second_size(), 240.0)

  // Drag divider far left -> pane_b stays clamped at max_second=240.0.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(
        @locus.Vec2::new(557.0, 200.0),
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  assert_true(split_first.is_dragging())
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(150.0, 200.0)),
    ),
  )
  assert_eq(split_first.second_size(), 240.0)
  assert_eq(split_first.first_size(), 554.0)
  // Drag right by +60 -> pane_b shrinks to 180.0.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(617.0, 200.0)),
    ),
  )
  assert_eq(split_first.first_size(), 614.0)
  assert_eq(split_first.second_size(), 180.0)
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::up(
        @locus.Vec2::new(617.0, 200.0),
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  assert_false(split_first.is_dragging())

  // Programmatic setters & reset enforce max_second.
  assert_eq(split_first.set_first_size(120.0), 554.0)
  assert_eq(split_first.second_size(), 240.0)
  assert_eq(split_first.set_second_size(500.0), 240.0)
  assert_eq(split_first.first_size(), 554.0)
  assert_eq(split_first.reset_to_default(), 554.0)
  assert_eq(split_first.second_size(), 240.0)

  // Container widening in First mode increases first_size so second_size never exceeds max_second.
  split_first.set_size(1100.0, 400.0)
  assert_eq(split_first.second_size(), 240.0)
  assert_eq(split_first.first_size(), 854.0)

  // 6) Live SplitPane (Vertical + Second mode): initial clamp, drag, setters, resize, hide/show restore.
  let split_vert_second = @widgets.SplitPane::try_new(
    rt,
    layout,
    scene,
    router,
    owner~,
    config=@widgets.SplitPaneConfig::new(
      direction=@widgets.SplitDirection::Vertical,
      width=500.0,
      height=600.0,
      initial_size=300.0,
      default_size=Some(260.0),
      min_first=150.0,
      min_second=80.0,
      max_second=Some(180.0),
      divider_size=6.0,
      sized_pane=@widgets.SplitSizedPane::Second,
    ),
  ).unwrap()
  ignore(split_vert_second.sync_layout(measurer))
  ignore(scene.flush_frame(viewport=@locus.Rect::new(0.0, 0.0, 500.0, 600.0)))
  assert_eq(split_vert_second.second_size(), 180.0)
  assert_eq(split_vert_second.first_size(), 414.0)

  // Drag vertical divider upward -> bottom pane cannot exceed max_second=180.0.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(
        @locus.Vec2::new(250.0, 417.0),
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  assert_true(split_vert_second.is_dragging())
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(250.0, 120.0)),
    ),
  )
  assert_eq(split_vert_second.second_size(), 180.0)
  assert_eq(split_vert_second.first_size(), 414.0)
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::up(
        @locus.Vec2::new(250.0, 120.0),
        button=@locus.MouseButton::Left,
      ),
    ),
  )

  // Shrink container tightly below min_first + max_second, then widen back:
  // clamps to min_first when tight, restores to max_second when wide.
  split_vert_second.set_size(500.0, 260.0)
  assert_eq(split_vert_second.first_size(), 150.0)
  assert_eq(split_vert_second.second_size(), 104.0)
  split_vert_second.set_size(500.0, 700.0)
  assert_eq(split_vert_second.second_size(), 180.0)
  assert_eq(split_vert_second.first_size(), 514.0)

  // Programmatic setters and hidden->set_second_size->show restore respect max_second.
  assert_eq(split_vert_second.set_second_size(400.0), 180.0)
  assert_eq(split_vert_second.set_first_size(180.0), 514.0)
  assert_eq(split_vert_second.second_size(), 180.0)
  split_vert_second.set_second_visible(false)
  assert_eq(split_vert_second.set_second_size(450.0), 0.0)
  split_vert_second.set_second_visible(true)
  assert_eq(split_vert_second.second_size(), 180.0)
  assert_eq(split_vert_second.first_size(), 514.0)

  owner.dispose()
  router.dispose()
  scene.dispose()
  assert_true(rt.diagnostics().is_clean())
  assert_true(layout.diagnostics().is_clean())
  assert_true(scene.diagnostics().is_strictly_clean())
  assert_true(router.diagnostics().is_strictly_clean())
  measurer.assert_clean()
}

///|
test "M-02.2 / R-03 Popover & Tooltip auto_size width tightening preserves cross-axis max_height for multi-line wrap, relaxes on open-time content update & reposition, and idles at 0 patches" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let owner = rt.create_scope()

  let wide_vp = @locus.Rect::new(0.0, 0.0, 520.0, 320.0)
  let narrow_vp = @locus.Rect::new(0.0, 0.0, 176.0, 320.0)
  let layer = @widgets.OverlayLayer::try_new(
    rt,
    scene,
    router,
    owner~,
    viewport=wide_vp,
    layout~,
  ).unwrap()

  // 1) Popover: open in wide viewport so Pass 0 measures a single unwrapped line.
  let long_text = "This long popover message must wrap across multiple lines when width is tightened without locking height to one line."
  let medium_text = "Medium popover text wider than 180px on one line."
  let pop = @widgets.Popover::try_new(
    layer,
    owner~,
    config=@widgets.PopoverConfig::new(
      placement=@widgets.OverlayPlacement::BottomStart,
      offset=6.0,
      padding=8.0,
      auto_size=true,
      max_width=None,
      max_height=Some(180.0),
    ),
  ).unwrap()

  let pop_text_layout_ref : Ref[@layout.LayoutNodeId?] = Ref(None)
  let wrap_style = @layout.TextStyle::new(
    font_size=13.0,
    wrap=@layout.TextWrap::Wrap,
  )
  let anchor = @locus.Rect::new(20.0, 20.0, 60.0, 24.0)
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
          style=@layout.flex_column().with_padding(@layout.edges_xy(8.0, 6.0)),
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
          long_text,
          text_style=wrap_style,
          user_tag=txt_s.to_u64(),
          owner=open_scope,
        )
        ignore(layout.append_child(box_l, txt_l))
        layer.track_text_node(txt_l, open_scope)
        pop_text_layout_ref.val = Some(txt_l)
      },
    ),
  )

  let pop_wide = pop.sync_auto_size(measurer).unwrap()
  let pop_single_h = pop_wide.rect.height()
  assert_true(pop_wide.rect.width() > 260.0)
  assert_eq(layer.sync_layout(measurer), 0)

  // Force Pass-0 width tightening directly using only public APIs:
  // shrink viewport to 176px and invoke sync_auto_sized_overlays() while
  // committed_frame still holds the unwrapped single-line (width > 260,
  // height == pop_single_h) measurement.
  // Previously, reconcile_auto_size_from_layout wrote pop_single_h into
  // max_height, truncating the multi-line wrapped height on the follow-up pass.
  let pl = pop.panel_layout().unwrap()
  layer.set_viewport(narrow_vp)
  assert_true(layer.sync_auto_sized_overlays())
  // Immediately after width tightening, max_height MUST remain config/viewport
  // max_h (180.0), NEVER locked to the unwrapped single-line height!
  assert_eq(
    layout.style(pl).unwrap().max_height(),
    @layout.Dimension::px(180.0),
  )
  let pop_wrapped = pop.sync_auto_size(measurer).unwrap()
  assert_true(pop_wrapped.rect.width() <= 160.0 + 1.0e-6)
  // Cross-axis height MUST expand to multiple lines (not stay locked at pop_single_h)!
  assert_true(pop_wrapped.rect.height() > pop_single_h + 12.0)
  assert_true(pop_wrapped.rect.height() <= 180.0 + 1.0e-6)
  assert_eq(
    layout.style(pl).unwrap().max_height(),
    @layout.Dimension::px(180.0),
  )
  // Settled idle layout emits 0 patches.
  assert_eq(layer.sync_layout(measurer), 0)

  // Open-time text shrink triggers measurement invalidation -> shrinks cleanly & idles at 0 patches.
  let pop_txt = pop_text_layout_ref.val.unwrap()
  assert_true(layout.set_text(pop_txt, "OK", text_style=wrap_style))
  let pop_short = pop.sync_auto_size(measurer).unwrap()
  assert_true(pop_short.rect.width() < 80.0)
  assert_true(pop_short.rect.height() <= pop_single_h + 2.0)
  assert_eq(layer.sync_layout(measurer), 0)

  // Open-time invalidate_text_measurement on still-open popover re-measures cleanly and idles at 0 patches.
  assert_true(layout.invalidate_text_measurement(pop_txt))
  assert_true(layer.has_pending_auto_size())
  let pop_reinvalidated = pop.sync_auto_size(measurer).unwrap()
  assert_eq(pop_reinvalidated.rect.size(), pop_short.rect.size())
  assert_false(layer.has_pending_auto_size())
  assert_eq(layer.sync_layout(measurer), 0)

  // Widen viewport, reposition, and grow text -> must NOT stay stuck at old 160px tightened width!
  layer.set_viewport(wide_vp)
  ignore(pop.reposition(@locus.Rect::new(40.0, 40.0, 60.0, 24.0)))
  assert_true(layout.set_text(pop_txt, medium_text, text_style=wrap_style))
  let pop_medium = pop.sync_auto_size(measurer).unwrap()
  assert_true(pop_medium.rect.width() > 180.0)
  assert_eq(layer.sync_layout(measurer), 0)
  assert_true(pop.close())

  // 1b) Height-only tightening (!tighten_w && tighten_h) must preserve cross-axis max_width (loose_w)
  //     and never lock max_width to a narrow single-column width!
  let tall_narrow_vp = @locus.Rect::new(0.0, 0.0, 480.0, 120.0)
  let short_vp = @locus.Rect::new(0.0, 0.0, 480.0, 56.0)
  layer.set_viewport(tall_narrow_vp)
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
          style=@layout.block_style()
            .with_width(@layout.px(90.0))
            .with_height(@layout.px(96.0)),
          user_tag=box_s.to_u64(),
          owner=open_scope,
        )
        ignore(layout.append_child(panel_layout, box_l))
      },
    ),
  )
  let pop_tall = pop.sync_auto_size(measurer).unwrap()
  assert_eq(pop_tall.rect.width(), 90.0)
  assert_eq(pop_tall.rect.height(), 96.0)
  layer.set_viewport(short_vp)
  assert_true(layer.sync_auto_sized_overlays())
  // Height tightened to <= 40.0 (56 - 2*8), while max_width stays at loose_w = 464.0 (NOT locked to 90.0)!
  let pl_tall = pop.panel_layout().unwrap()
  assert_eq(
    layout.style(pl_tall).unwrap().max_width(),
    @layout.Dimension::px(464.0),
  )
  assert_eq(
    layout.style(pl_tall).unwrap().max_height(),
    @layout.Dimension::px(40.0),
  )
  let pop_clamped_h = pop.sync_auto_size(measurer).unwrap()
  assert_true(pop_clamped_h.rect.height() <= 56.0 + 1.0e-6)
  assert_eq(layer.sync_layout(measurer), 0)
  assert_true(pop.close())

  // 1c) Unbreakable wide child (min_width > viewport) must still converge and idle at 0 patches without oscillation.
  layer.set_viewport(narrow_vp)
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
          style=@layout.block_style()
            .with_min_width(@layout.px(240.0))
            .with_height(@layout.px(32.0)),
          user_tag=box_s.to_u64(),
          owner=open_scope,
        )
        ignore(layout.append_child(panel_layout, box_l))
      },
    ),
  )
  let pop_rigid = pop.sync_auto_size(measurer).unwrap()
  assert_true(pop_rigid.rect.width() <= 176.0 + 1.0e-6)
  assert_false(layer.has_pending_auto_size())
  assert_eq(layer.sync_layout(measurer), 0)
  assert_eq(layer.sync_layout(measurer), 0)
  assert_true(pop.close())
  layer.set_viewport(wide_vp)

  // 2) Tooltip: identical Pass-0 width tightening multi-line wrap & open-time text update regression.
  let trigger = scene.create_node(
    visual=@locus.NodeVisual::container(),
    rect=@locus.Rect::new(24.0, 24.0, 56.0, 24.0),
    scope=owner,
  )
  ignore(scene.append_child(scene.root(), trigger))
  ignore(scene.flush_frame(viewport=wide_vp))

  let tip = @widgets.Tooltip::try_new(
    layer,
    owner~,
    config=@widgets.TooltipConfig::new(
      delay_ms=0L,
      placement=@widgets.OverlayPlacement::BottomStart,
      offset=6.0,
      padding=8.0,
      auto_size=true,
      max_width=None,
      max_height=Some(160.0),
    ),
  ).unwrap()

  assert_eq(
    tip.notify_enter(trigger, text=long_text, now_ms=0L),
    @widgets.TooltipPhase::Open,
  )
  let tip_wide = tip.sync_auto_size(measurer).unwrap()
  let tip_single_h = tip_wide.rect.height()
  assert_true(tip_wide.rect.width() > 260.0)
  assert_eq(layer.sync_layout(measurer), 0)

  // Shrink viewport and trigger reconcile_auto_size_from_layout width tightening while
  // committed_frame still holds the unwrapped single-line measurement.
  let tpl = tip.popup_layout().unwrap()
  layer.set_viewport(narrow_vp)
  assert_true(layer.sync_auto_sized_overlays())
  assert_eq(
    layout.style(tpl).unwrap().max_height(),
    @layout.Dimension::px(160.0),
  )
  let tip_wrapped = tip.sync_auto_size(measurer).unwrap()
  assert_true(tip_wrapped.rect.width() <= 160.0 + 1.0e-6)
  assert_true(tip_wrapped.rect.height() > tip_single_h + 12.0)
  assert_true(tip_wrapped.rect.height() <= 160.0 + 1.0e-6)
  assert_eq(
    layout.style(tpl).unwrap().max_height(),
    @layout.Dimension::px(160.0),
  )
  assert_eq(layer.sync_layout(measurer), 0)

  // Open-time text shrink & grow via LayoutEngine::set_text + reposition relax cleanly.
  let tip_txt = layout.first_child(tpl).unwrap()
  let tip_ts = @layout.TextStyle::new(
    font_size=12.0,
    wrap=@layout.TextWrap::Wrap,
  )
  assert_true(layout.set_text(tip_txt, "Hi", text_style=tip_ts))
  let tip_short = tip.sync_auto_size(measurer).unwrap()
  assert_true(tip_short.rect.width() < 70.0)
  assert_true(tip_short.rect.height() <= tip_single_h + 2.0)
  assert_eq(layer.sync_layout(measurer), 0)

  layer.set_viewport(wide_vp)
  ignore(tip.reposition())
  assert_true(layout.set_text(tip_txt, medium_text, text_style=tip_ts))
  let tip_medium = tip.sync_auto_size(measurer).unwrap()
  assert_true(tip_medium.rect.width() > 170.0)
  assert_eq(layer.sync_layout(measurer), 0)

  assert_true(tip.cancel())
  owner.dispose()
  ignore(layout.release_retired_shaped_texts(measurer))
  let _ = scene.drain_retired_shaped_texts()
  router.dispose()
  scene.dispose()
  assert_true(rt.diagnostics().is_clean())
  assert_true(layout.diagnostics().is_clean())
  assert_true(scene.diagnostics().is_strictly_clean())
  assert_true(router.diagnostics().is_strictly_clean())
  measurer.assert_clean()
}
