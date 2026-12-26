///|
test "M-03 repro: TextEditorView::set_style color-only change preserves manual wheel scroll and updates overlay colors with zero layout invalidation" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.SceneGraph::new(rt)
  let router = @locus.PointerRouter::new(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let scope = rt.create_scope()

  let mut long_text = ""
  for i = 0; i < 30; i = i + 1 {
    if i > 0 {
      long_text = long_text + "\n"
    }
    long_text = long_text + "Line " + i.to_string() + " editable content"
  }

  let base_box = @layout.flex_column()
    .with_size(@layout.px(260.0), @layout.px(90.0))
    .with_padding(@layout.edges_xy(6.0, 6.0))
  let light_style = @editor.EditorViewStyle::new(
    box_style=base_box,
    background_color=@locus.Color::from_rgb8(255, 255, 255),
    text_color=@locus.Color::from_rgb8(20, 24, 32),
    selection_color=@locus.Color::from_rgba8(51, 122, 230, 96),
    caret_color=@locus.Color::from_rgb8(20, 24, 32),
    ime_underline_color=@locus.Color::from_rgba8(80, 80, 80, 255),
    ime_sub_selection_underline_color=@locus.Color::from_rgba8(26, 115, 232, 255),
  )

  let ed = @editor.TextEditorView::new(
    rt,
    layout,
    scene,
    router,
    measurer,
    state=@editor.TextEditorState::new(initial_text=long_text),
    style=light_style,
    scene_parent=scene.root(),
    scope~,
  )

  // Place caret at top (offset 0) so scroll_y starts at 0.0, select a range, and compute layout.
  ed.set_selection(0, 10)
  ignore(
    ed.compute_and_sync(
      @layout.AvailableSpace::definite(260.0),
      @layout.AvailableSpace::definite(90.0),
      measurer,
    ),
  )
  ignore(scene.flush_frame(viewport=@locus.Rect::new(0.0, 0.0, 260.0, 90.0)))
  assert_true(ed.scroll_y() == 0.0)
  assert_true(ed.visible_selection_rect_count() > 0)

  // Manually wheel-scroll down away from the caret at offset 0.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::wheel(@locus.Vec2::new(40.0, 40.0), 0.0, 120.0),
    ),
  )
  let scrolled_y = ed.scroll_y()
  assert_true(scrolled_y > 50.0)

  // Switch to dark theme colors ONLY (identical box_style/text_layout_style/text_style).
  let dark_bg = @locus.Color::from_rgb8(24, 28, 36)
  let dark_fg = @locus.Color::from_rgb8(236, 240, 248)
  let dark_sel = @locus.Color::from_rgba8(96, 165, 250, 110)
  let dark_caret = @locus.Color::from_rgb8(248, 250, 252)
  let dark_ime = @locus.Color::from_rgba8(180, 190, 205, 255)
  let dark_ime_sub = @locus.Color::from_rgba8(96, 165, 250, 255)
  let dark_style = @editor.EditorViewStyle::new(
    box_style=base_box,
    background_color=dark_bg,
    text_color=dark_fg,
    selection_color=dark_sel,
    caret_color=dark_caret,
    ime_underline_color=dark_ime,
    ime_sub_selection_underline_color=dark_ime_sub,
  )
  ed.set_style(dark_style)

  // Must preserve manual wheel scroll offset (NOT snap back to caret at y=0)
  // and must NOT dirty layout!
  assert_eq(ed.scroll_y(), scrolled_y)
  assert_false(layout.is_dirty(ed.layout_box()))
  assert_false(layout.is_dirty(ed.layout_text()))

  // Verify root, text, caret, and visible selection scene visuals updated to dark theme.
  assert_eq(
    scene.visual(ed.scene_text()),
    Some(
      @locus.NodeVisual::from_text_run(
        @locus.TextRunVisual::new(dark_fg),
        pointer_events=@locus.PointerEvents::None,
      ),
    ),
  )
  assert_eq(
    scene.visual(ed.scene_caret()),
    Some(
      @locus.NodeVisual::from_box(
        @locus.BoxVisual::solid(dark_caret),
        pointer_events=@locus.PointerEvents::None,
      ),
    ),
  )
  let sel_children = scene.children(ed.scene_selection_layer())
  assert_true(sel_children.length() > 0)
  assert_eq(
    scene.visual(sel_children[0]),
    Some(
      @locus.NodeVisual::from_box(
        @locus.BoxVisual::solid(dark_sel),
        pointer_events=@locus.PointerEvents::None,
      ),
    ),
  )

  // Also verify IME marked-text + sub-selection underline colors update on color-only set_style
  // while preserving active IME composition and manual scroll offset.
  ed.set_caret(0)
  ed.set_marked_text("nihao", 0, 2)
  ignore(
    ed.compute_and_sync(
      @layout.AvailableSpace::definite(260.0),
      @layout.AvailableSpace::definite(90.0),
      measurer,
    ),
  )
  assert_true(ed.visible_ime_underline_count() >= 2)
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::wheel(@locus.Vec2::new(40.0, 40.0), 0.0, 96.0),
    ),
  )
  let ime_scroll_y = ed.scroll_y()
  assert_true(ime_scroll_y > 40.0)

  let alt_ime = @locus.Color::from_rgba8(245, 158, 11, 255)
  let alt_ime_sub = @locus.Color::from_rgba8(16, 185, 129, 255)
  ed.set_style(
    @editor.EditorViewStyle::new(
      box_style=base_box,
      background_color=dark_bg,
      text_color=dark_fg,
      selection_color=dark_sel,
      caret_color=dark_caret,
      ime_underline_color=alt_ime,
      ime_sub_selection_underline_color=alt_ime_sub,
    ),
  )
  assert_eq(ed.scroll_y(), ime_scroll_y)
  assert_true(ed.state().has_marked_text())
  assert_eq(ed.state().marked_text(), "nihao")
  assert_false(layout.is_dirty(ed.layout_box()))
  assert_false(layout.is_dirty(ed.layout_text()))
  let ime_children = scene.children(ed.scene_ime_underline_layer())
  assert_true(ime_children.length() >= 2)
  assert_eq(
    scene.visual(ime_children[0]),
    Some(
      @locus.NodeVisual::from_box(
        @locus.BoxVisual::solid(alt_ime),
        pointer_events=@locus.PointerEvents::None,
      ),
    ),
  )
  assert_eq(
    scene.visual(ime_children[1]),
    Some(
      @locus.NodeVisual::from_box(
        @locus.BoxVisual::solid(alt_ime_sub),
        pointer_events=@locus.PointerEvents::None,
      ),
    ),
  )

  // Conversely, a layout/typography change DOES dirty layout and re-enables scroll_to_caret.
  ed.set_style(
    @editor.EditorViewStyle::new(
      box_style=base_box,
      text_style=@layout.TextStyle::default().with_font_size(20.0),
      background_color=dark_bg,
      text_color=dark_fg,
    ),
  )
  assert_true(layout.is_dirty(ed.layout_text()))
  ignore(
    ed.compute_and_sync(
      @layout.AvailableSpace::definite(260.0),
      @layout.AvailableSpace::definite(90.0),
      measurer,
    ),
  )
  assert_true(ed.scroll_y() == 0.0)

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
test "M-03 EditorConfig::read_only state & view contract: selection, copy, multi-click, navigation, hidden caret, rejected edits & IME" {
  // 1. Config constructors and defaults.
  let cfg_default = @editor.EditorConfig::default()
  assert_false(cfg_default.is_read_only())
  assert_false(cfg_default.read_only)

  let cfg_ro = @editor.EditorConfig::read_only()
  assert_true(cfg_ro.is_read_only())
  assert_false(cfg_ro.single_line)
  assert_false(cfg_ro.is_secure())

  let cfg_ro_single = @editor.EditorConfig::read_only(single_line=true)
  assert_true(cfg_ro_single.is_read_only())
  assert_true(cfg_ro_single.single_line)

  let cfg_new = @editor.EditorConfig::new(single_line=false, read_only=true)
  assert_eq(cfg_new, cfg_ro)

  // 2. TextEditorState read-only contract.
  let st = @editor.TextEditorState::new(
    initial_text="Alpha Beta\nGamma Delta",
    config=cfg_ro,
  )
  assert_true(st.is_read_only())
  let ver0 = st.edit_version()

  // All user editing and IME mutations must be rejected without modifying text or edit_version.
  assert_false(st.insert_text("XYZ"))
  assert_false(st.insert_newline())
  assert_false(st.delete_backward())
  assert_false(st.delete_forward())
  assert_false(st.delete_word_backward())
  assert_false(st.delete_word_forward())
  assert_false(st.delete_to_line_start())
  assert_false(st.delete_to_line_end())
  assert_false(st.paste("CLIP"))
  assert_false(st.undo())
  assert_false(st.redo())
  assert_false(st.can_undo())
  assert_false(st.can_redo())
  st.set_marked_text("ni", 0, 2)
  assert_false(st.has_marked_text())
  st.update_composition("hao", 3)
  assert_false(st.has_marked_text())
  assert_false(st.commit_composition(text="ok"))
  assert_false(st.unmark_text())
  assert_false(st.cancel_composition())
  assert_eq(st.committed_text(), "Alpha Beta\nGamma Delta")
  assert_eq(st.edit_version(), ver0)

  // Selection, word/line selection, navigation, and copy MUST work; cut must return None without mutating.
  st.select_all()
  assert_eq(st.copy(), Some("Alpha Beta\nGamma Delta"))
  assert_eq(st.cut(), None)
  assert_eq(st.committed_text(), "Alpha Beta\nGamma Delta")

  ignore(st.select_word_at(2))
  assert_eq(st.selected_text(), "Alpha")
  assert_eq(st.copy(), Some("Alpha"))

  ignore(st.select_line_at(14))
  assert_eq(st.selected_text(), "Gamma Delta")

  st.set_caret(0)
  assert_true(st.move_right(extend_selection=true))
  assert_true(st.move_word_right(extend_selection=true))
  assert_eq(st.selected_text(), "Alpha")
  assert_true(st.move_down())
  assert_true(st.move_line_end())
  assert_eq(st.caret_offset(), 22)

  // Programmatic external updates (`set_text` and `apply_external_text`) MUST still work.
  let sync_res = st.apply_external_text(
    "Updated Line 1\nUpdated Line 2",
    st.edit_version(),
  )
  assert_eq(sync_res, @editor.ExternalSyncResult::Applied)
  assert_eq(st.committed_text(), "Updated Line 1\nUpdated Line 2")
  st.set_text("Line Zero\nLine One\nLine Two\nLine Three\nLine Four\nLine Five")
  assert_eq(
    st.committed_text(),
    "Line Zero\nLine One\nLine Two\nLine Three\nLine Four\nLine Five",
  )
  st.set_caret(0)

  // 3. TextEditorView read-only contract: caret hidden, pointer selection/multi-click/wheel work, edits no-op.
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.SceneGraph::new(rt)
  let router = @locus.PointerRouter::new(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let scope = rt.create_scope()

  let view = @editor.TextEditorView::new(
    rt,
    layout,
    scene,
    router,
    measurer,
    state=st,
    style=@editor.EditorViewStyle::new(
      box_style=@layout.flex_column()
        .with_size(@layout.px(220.0), @layout.px(48.0))
        .with_padding(@layout.edges_xy(4.0, 4.0)),
      caret_visible_when_unfocused=true,
    ),
    scene_parent=scene.root(),
    focused=true,
    scope~,
  )
  assert_true(view.is_read_only())
  assert_false(view.is_caret_scene_visible())

  ignore(
    view.compute_and_sync(
      @layout.AvailableSpace::definite(220.0),
      @layout.AvailableSpace::definite(48.0),
      measurer,
    ),
  )
  ignore(scene.flush_frame(viewport=@locus.Rect::new(0.0, 0.0, 220.0, 48.0)))

  // Caret remains hidden across focus & blink calls even with caret_visible_when_unfocused=true.
  view.set_focused(true)
  assert_false(view.is_caret_scene_visible())
  assert_false(view.toggle_caret_blink())
  assert_false(view.set_caret_visible(true))
  assert_false(view.is_caret_scene_visible())

  // Double-click word select and triple-click line select work via pointer dispatch.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(@locus.Vec2::new(14.0, 10.0), click_count=2),
    ),
  )
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::up(@locus.Vec2::new(14.0, 10.0), click_count=2),
    ),
  )
  assert_eq(view.state().selected_text(), "Line")
  assert_true(view.visible_selection_rect_count() > 0)
  assert_false(view.is_caret_scene_visible())

  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(@locus.Vec2::new(14.0, 10.0), click_count=3),
    ),
  )
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::up(@locus.Vec2::new(14.0, 10.0), click_count=3),
    ),
  )
  assert_eq(view.state().selected_text(), "Line Zero")
  assert_false(view.is_caret_scene_visible())

  // Wheel scroll works and rejected view edits do not disturb scroll offset or text.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::wheel(@locus.Vec2::new(20.0, 20.0), 0.0, 24.0),
    ),
  )
  let scrolled_y = view.scroll_y()
  assert_true(scrolled_y > 0.0)
  assert_false(view.insert_text("nope"))
  assert_false(view.paste("nope"))
  assert_eq(view.cut(), None)
  view.set_marked_text("ime", 0, 3)
  assert_false(view.state().has_marked_text())
  assert_eq(view.scroll_y(), scrolled_y)
  assert_false(view.is_caret_scene_visible())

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
