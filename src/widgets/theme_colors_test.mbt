///|
test "M-03 Popover, ContextMenu, Tooltip set_theme_colors & bind_theme_colors live visual updates without rebuild" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.SceneGraph::new(rt)
  let router = @locus.PointerRouter::new(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let scope = rt.create_scope()

  let dark = scope.with_scope(() => @delta.Atom::new(rt, false))
  let alt = scope.with_scope(() => @delta.Atom::new(rt, false))

  let root_layout = layout.create_node(
    style=@layout.flex_column().with_size(
      @layout.px(600.0),
      @layout.px(400.0),
    ),
    owner=scope,
  )
  let layer = @widgets.OverlayLayer::try_new(
    rt,
    scene,
    router,
    owner=scope,
    viewport=@locus.Rect::new(0.0, 0.0, 600.0, 400.0),
    layout~,
    parent_layout=root_layout,
  ).unwrap()

  // --- 1. Popover ---
  let pop_light = @widgets.PopoverThemeColors::new(
    background_color=@locus.Color::from_rgb8(250, 251, 253),
    border_color=Some(@locus.Color::from_rgb8(204, 210, 220)),
  )
  let pop_dark = @widgets.PopoverThemeColors::new(
    background_color=@locus.Color::from_rgb8(28, 32, 40),
    border_color=Some(@locus.Color::from_rgb8(70, 80, 96)),
  )
  let pop = @widgets.Popover::try_new(
    layer,
    owner=scope,
    config=@widgets.PopoverConfig::new(
      width=180.0,
      height=90.0,
      background_color=pop_light.background_color,
      border_color=pop_light.border_color,
    ),
  ).unwrap()

  // First bind to alt, then re-bind to dark (verifying previous effect is disposed).
  let mut pop_old_runs = 0
  pop.bind_theme_colors(() => {
    pop_old_runs = pop_old_runs + 1
    if alt.get() { pop_dark } else { pop_light }
  })
  assert_eq(pop_old_runs, 1)
  pop.bind_theme_colors(() => if dark.get() { pop_dark } else { pop_light })
  alt.set(true)
  assert_eq(pop_old_runs, 1)

  ignore(pop.open_at_point(@locus.Vec2::new(60.0, 60.0)))
  let pop_panel_before = pop.panel_scene().unwrap()
  let pop_opens_before = pop.stats().open_count

  // --- 2. ContextMenu ---
  let menu_light = @widgets.ContextMenuThemeColors::new(
    background_color=@locus.Color::from_rgb8(248, 249, 251),
    item_color=@locus.Color::from_rgb8(240, 242, 246),
    hover_color=@locus.Color::from_rgb8(220, 234, 252),
    disabled_color=@locus.Color::from_rgb8(232, 234, 238),
    separator_color=@locus.Color::from_rgb8(210, 214, 222),
    border_color=Some(@locus.Color::from_rgb8(190, 198, 210)),
    text_color=@locus.Color::from_rgb8(24, 30, 42),
    disabled_text_color=@locus.Color::from_rgb8(140, 150, 166),
    shortcut_color=@locus.Color::from_rgb8(100, 116, 139),
    check_color=@locus.Color::from_rgb8(37, 99, 235),
  )
  let menu_dark = @widgets.ContextMenuThemeColors::new(
    background_color=@locus.Color::from_rgb8(30, 34, 42),
    item_color=@locus.Color::from_rgb8(36, 40, 50),
    hover_color=@locus.Color::from_rgb8(59, 130, 246),
    disabled_color=@locus.Color::from_rgb8(28, 30, 38),
    separator_color=@locus.Color::from_rgb8(68, 76, 92),
    border_color=Some(@locus.Color::from_rgb8(82, 92, 110)),
    text_color=@locus.Color::from_rgb8(241, 245, 249),
    disabled_text_color=@locus.Color::from_rgb8(110, 120, 136),
    shortcut_color=@locus.Color::from_rgb8(168, 178, 196),
    check_color=@locus.Color::from_rgb8(96, 165, 250),
  )
  let menu = @widgets.ContextMenu::try_new(
    layer,
    owner=scope,
    config=@widgets.ContextMenuConfig::new(),
  ).unwrap()
  menu.bind_theme_colors(() => if dark.get() { menu_dark } else { menu_light })

  let items = [
    @widgets.ContextMenuItem::action(
      "copy",
      "Copy",
      shortcut=Some("Cmd+C"),
      checked=true,
    ),
    @widgets.ContextMenuItem::separator(),
    @widgets.ContextMenuItem::action("paste", "Paste", disabled=true),
  ]
  ignore(menu.open_at_point(@locus.Vec2::new(100.0, 100.0), items))
  assert_true(menu.set_highlighted_item(Some("copy")))
  let menu_panel_before = menu.panel_scene().unwrap()
  let copy_scene = menu.item_scene("copy").unwrap()
  let paste_scene = menu.item_scene("paste").unwrap()
  let copy_label = menu.item_label_scene("copy").unwrap()
  let copy_sc = menu.item_shortcut_scene("copy").unwrap()
  let copy_check = menu.item_check_scene("copy").unwrap()
  let paste_label = menu.item_label_scene("paste").unwrap()
  let sep_scene = menu.item_scenes()[1]
  let menu_opens_before = menu.stats().open_count

  // --- 3. Tooltip ---
  let tip_light = @widgets.TooltipThemeColors::new(
    background_color=@locus.Color::from_rgb8(252, 252, 254),
    border_color=Some(@locus.Color::from_rgb8(180, 190, 204)),
    text_color=@locus.Color::from_rgb8(20, 24, 32),
  )
  let tip_dark = @widgets.TooltipThemeColors::new(
    background_color=@locus.Color::from_rgb8(18, 22, 30),
    border_color=Some(@locus.Color::from_rgb8(76, 86, 104)),
    text_color=@locus.Color::from_rgb8(248, 250, 252),
  )
  let tip = @widgets.Tooltip::try_new(
    layer,
    owner=scope,
    config=@widgets.TooltipConfig::new(delay_ms=0L),
  ).unwrap()
  tip.bind_theme_colors(() => if dark.get() { tip_dark } else { tip_light })

  let trigger = scene.create_node(
    rect=@locus.Rect::new(200.0, 200.0, 80.0, 28.0),
    scope~,
  )
  ignore(scene.append_child(scene.root(), trigger))
  assert_eq(
    tip.notify_enter(trigger, text="Inspect", now_ms=0L),
    @widgets.TooltipPhase::Open,
  )
  let tip_popup_before = tip.popup_scene().unwrap()
  let tip_text_before = tip.text_scene().unwrap()
  let tip_opens_before = tip.stats().open_count

  ignore(layer.sync_layout(measurer))

  // Toggle dark theme live while all three overlays are open!
  dark.set(true)

  // Verify ZERO subtree rebuild (same scene node IDs, same open_count, highlight preserved)
  // and zero overlay layout patches needed!
  assert_eq(pop.panel_scene(), Some(pop_panel_before))
  assert_eq(pop.stats().open_count, pop_opens_before)
  assert_eq(pop.theme_colors(), pop_dark)
  assert_eq(
    scene.visual(pop_panel_before),
    Some(
      @locus.NodeVisual::from_box(
        @locus.BoxVisual::solid(
          pop_dark.background_color,
          radii=@locus.CornerRadii::uniform(6.0),
          stroke=Some(
            @locus.StrokeStyle::solid(1.0, pop_dark.border_color.unwrap()),
          ),
        ),
        pointer_events=@locus.PointerEvents::Auto,
      ),
    ),
  )

  assert_eq(menu.panel_scene(), Some(menu_panel_before))
  assert_eq(menu.stats().open_count, menu_opens_before)
  assert_eq(menu.highlighted_item_id(), Some("copy"))
  assert_eq(menu.theme_colors(), menu_dark)
  assert_eq(
    scene.visual(copy_scene),
    Some(
      @locus.NodeVisual::from_box(
        @locus.BoxVisual::new(fill=@locus.Paint::solid(menu_dark.hover_color)),
        pointer_events=@locus.PointerEvents::Auto,
      ),
    ),
  )
  assert_eq(
    scene.visual(paste_scene),
    Some(
      @locus.NodeVisual::from_box(
        @locus.BoxVisual::new(
          fill=@locus.Paint::solid(menu_dark.disabled_color),
        ),
        pointer_events=@locus.PointerEvents::Auto,
      ),
    ),
  )
  assert_eq(
    scene.visual(sep_scene),
    Some(
      @locus.NodeVisual::from_box(
        @locus.BoxVisual::solid(menu_dark.separator_color),
        pointer_events=@locus.PointerEvents::None,
      ),
    ),
  )
  assert_eq(
    scene.visual(copy_label),
    Some(
      @locus.NodeVisual::from_text_run(
        @locus.TextRunVisual::new(menu_dark.text_color),
        pointer_events=@locus.PointerEvents::None,
      ),
    ),
  )
  assert_eq(
    scene.visual(copy_sc),
    Some(
      @locus.NodeVisual::from_text_run(
        @locus.TextRunVisual::new(menu_dark.shortcut_color),
        pointer_events=@locus.PointerEvents::None,
      ),
    ),
  )
  assert_eq(
    scene.visual(copy_check),
    Some(
      @locus.NodeVisual::from_text_run(
        @locus.TextRunVisual::new(menu_dark.check_color),
        pointer_events=@locus.PointerEvents::None,
      ),
    ),
  )
  assert_eq(
    scene.visual(paste_label),
    Some(
      @locus.NodeVisual::from_text_run(
        @locus.TextRunVisual::new(menu_dark.disabled_text_color),
        pointer_events=@locus.PointerEvents::None,
      ),
    ),
  )
  // Clearing highlight must restore the NEW dark base item_color (not stale light base_visual).
  assert_true(menu.set_highlighted_item(None))
  assert_eq(
    scene.visual(copy_scene),
    Some(
      @locus.NodeVisual::from_box(
        @locus.BoxVisual::new(fill=@locus.Paint::solid(menu_dark.item_color)),
        pointer_events=@locus.PointerEvents::Auto,
      ),
    ),
  )

  assert_eq(tip.popup_scene(), Some(tip_popup_before))
  assert_eq(tip.text_scene(), Some(tip_text_before))
  assert_eq(tip.stats().open_count, tip_opens_before)
  assert_eq(tip.theme_colors(), tip_dark)
  assert_eq(
    scene.visual(tip_text_before),
    Some(
      @locus.NodeVisual::from_text_run(
        @locus.TextRunVisual::new(tip_dark.text_color),
        pointer_events=@locus.PointerEvents::None,
      ),
    ),
  )
  assert_eq(layer.sync_layout(measurer), 0)

  scope.dispose()
  ignore(layout.release_retired_shaped_texts(measurer))
  router.dispose()
  scene.dispose()
  ignore(scene.drain_retired_shaped_texts())
  assert_true(rt.diagnostics().is_clean())
  assert_true(layout.diagnostics().is_clean())
  assert_true(scene.diagnostics().is_strictly_clean())
  assert_true(router.diagnostics().is_strictly_clean())
}

///|
test "M-03 SplitPane & ScrollView set_theme_colors & bind_theme_colors preserve geometry, scroll offset, and zero layout dirty" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.SceneGraph::new(rt)
  let router = @locus.PointerRouter::new(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let scope = rt.create_scope()

  let dark = scope.with_scope(() => @delta.Atom::new(rt, false))
  let stale = scope.with_scope(() => @delta.Atom::new(rt, false))

  let div_light = @widgets.SplitPaneThemeColors::new(
    divider_color=@locus.Color::from_rgb8(200, 204, 212),
  )
  let div_dark = @widgets.SplitPaneThemeColors::new(
    divider_color=@locus.Color::from_rgb8(54, 62, 76),
  )
  let split = @widgets.SplitPane::try_new(
    rt,
    layout,
    scene,
    router,
    owner=scope,
    config=@widgets.SplitPaneConfig::new(
      width=500.0,
      height=300.0,
      initial_size=180.0,
      divider_color=div_light.divider_color,
    ),
  ).unwrap()
  ignore(split.set_first_size(220.0))
  ignore(split.sync_layout(measurer))

  let mut split_stale_runs = 0
  split.bind_theme_colors(() => {
    split_stale_runs = split_stale_runs + 1
    if stale.get() { div_dark } else { div_light }
  })
  split.bind_theme_colors(() => if dark.get() { div_dark } else { div_light })
  stale.set(true)
  assert_eq(split_stale_runs, 1)

  let sv_light = @widgets.ScrollViewThemeColors::new(
    track_color=@locus.Color::from_rgba8(230, 234, 240, 200),
    thumb_color=@locus.Color::from_rgba8(148, 163, 184, 220),
  )
  let sv_dark = @widgets.ScrollViewThemeColors::new(
    track_color=@locus.Color::from_rgba8(26, 30, 38, 220),
    thumb_color=@locus.Color::from_rgba8(94, 108, 132, 235),
  )
  let sv = @widgets.ScrollView::try_new(
    rt,
    layout,
    scene,
    router,
    owner=scope,
    config=@widgets.ScrollViewConfig::new(
      viewport_width=240.0,
      viewport_height=180.0,
      content_width=Some(480.0),
      content_height=Some(600.0),
      track_color=sv_light.track_color,
      thumb_color=sv_light.thumb_color,
    ),
    parent_layout=split.pane_b_layout(),
    parent_scene=split.pane_b_scene(),
  ).unwrap()
  ignore(sv.sync_layout(measurer))
  ignore(sv.set_scroll_offset(42.0, 135.0))

  let mut sv_stale_runs = 0
  sv.bind_theme_colors(() => {
    sv_stale_runs = sv_stale_runs + 1
    if stale.get() { sv_dark } else { sv_light }
  })
  sv.bind_theme_colors(() => if dark.get() { sv_dark } else { sv_light })
  stale.set(false)
  assert_eq(sv_stale_runs, 1)

  // Switch theme live!
  dark.set(true)

  // SplitPane: divider color updated, geometry preserved, zero layout dirty.
  assert_eq(split.theme_colors(), div_dark)
  assert_eq(split.first_size(), 220.0)
  assert_false(layout.is_dirty(split.root_layout()))
  assert_false(layout.is_dirty(split.divider_layout()))
  assert_eq(
    scene.visual(split.divider_scene()),
    Some(
      @locus.NodeVisual::from_box(
        @locus.BoxVisual::solid(div_dark.divider_color),
      ),
    ),
  )

  // ScrollView: all 4 scrollbar scene nodes updated, scroll offsets preserved, zero layout dirty.
  assert_eq(sv.theme_colors(), sv_dark)
  assert_eq(sv.scroll_x(), 42.0)
  assert_eq(sv.scroll_y(), 135.0)
  assert_false(layout.is_dirty(sv.root_layout()))
  assert_false(layout.is_dirty(sv.viewport_layout()))
  let expect_track = Some(
    @locus.NodeVisual::from_box(@locus.BoxVisual::solid(sv_dark.track_color)),
  )
  let expect_thumb = Some(
    @locus.NodeVisual::from_box(@locus.BoxVisual::solid(sv_dark.thumb_color)),
  )
  assert_eq(scene.visual(sv.v_track_scene()), expect_track)
  assert_eq(scene.visual(sv.h_track_scene()), expect_track)
  assert_eq(scene.visual(sv.v_thumb_scene()), expect_thumb)
  assert_eq(scene.visual(sv.h_thumb_scene()), expect_thumb)

  scope.dispose()
  ignore(layout.release_retired_shaped_texts(measurer))
  router.dispose()
  scene.dispose()
  ignore(scene.drain_retired_shaped_texts())
  assert_true(rt.diagnostics().is_clean())
  assert_true(layout.diagnostics().is_clean())
  assert_true(scene.diagnostics().is_strictly_clean())
  assert_true(router.diagnostics().is_strictly_clean())
}
