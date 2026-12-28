///|
fn assert_near(
  actual : Double,
  expected : Double,
  eps~ : Double = 0.001,
) -> Unit raise {
  let diff = (actual - expected).abs()
  assert_true(diff <= eps)
}

///|
fn cleanup_full_stack(
  rt : @delta.Runtime,
  layout : @layout.LayoutEngine,
  scene : @locus.SceneGraph,
  router : @locus.PointerRouter,
  measurer : @layout.VirtualTextMeasurer,
) -> Unit raise {
  ignore(layout.release_retired_shaped_texts(measurer))
  scene.dispose()
  ignore(scene.drain_retired_shaped_texts())
  router.dispose()
  measurer.assert_clean()
  assert_true(layout.diagnostics().is_clean())
  assert_true(scene.diagnostics().is_strictly_clean())
  assert_true(router.diagnostics().is_strictly_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "TextEditorView retained topology and pixel alignment with zero and asymmetric padding" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let scope = rt.create_scope()

  // 1. Single-line editor with zero padding.
  let single_style = @editor.EditorViewStyle::new(
    box_style=@layout.flex_column().with_size(
      @layout.px(240.0),
      @layout.px(36.0),
    ),
    caret_width=2.0,
  )
  let single = @editor.TextEditorView::new(
    rt,
    layout,
    scene,
    router,
    measurer,
    state=@editor.TextEditorState::new(
      initial_text="Alpha",
      config=@editor.EditorConfig::new(single_line=true),
    ),
    style=single_style,
    scene_parent=scene.root(),
    scope~,
  )
  assert_true(single.is_valid())
  ignore(
    single.compute_and_sync(
      @layout.AvailableSpace::definite(240.0),
      @layout.AvailableSpace::definite(36.0),
      measurer,
    ),
  )
  let single_text_rect = scene.rect(single.scene_text()).unwrap()
  assert_near(single_text_rect.min_x(), 0.0)
  assert_near(single_text_rect.min_y(), 0.0)
  let single_local_caret = layout
    .caret_rect(single.layout_text(), 5, measurer)
    .unwrap()
  let single_scene_caret = single.caret_scene_rect().unwrap()
  assert_near(single_scene_caret.min_x(), single_local_caret.x())
  assert_near(single_scene_caret.min_y(), single_local_caret.y())
  assert_near(single_scene_caret.width(), 2.0)
  assert_near(single_scene_caret.height(), single_local_caret.height())

  // 2. Multi-line editor with asymmetric non-zero padding (top=10, right=14, bottom=12, left=18).
  let pad_edges = @layout.LengthPercentageEdges::new(
    @layout.lp_px(10.0),
    @layout.lp_px(14.0),
    @layout.lp_px(12.0),
    @layout.lp_px(18.0),
  )
  let padded_style = @editor.EditorViewStyle::new(
    box_style=@layout.flex_column()
      .with_size(@layout.px(320.0), @layout.px(120.0))
      .with_padding(pad_edges),
    caret_width=2.0,
    ime_underline_thickness=1.0,
    ime_sub_selection_underline_thickness=2.0,
  )
  let padded = @editor.TextEditorView::new(
    rt,
    layout,
    scene,
    router,
    measurer,
    state=@editor.TextEditorState::new(initial_text="Line1\nLine2"),
    style=padded_style,
    scene_parent=scene.root(),
    scope~,
  )
  ignore(
    padded.compute_and_sync(
      @layout.AvailableSpace::definite(320.0),
      @layout.AvailableSpace::definite(120.0),
      measurer,
    ),
  )
  let text_rect = scene.rect(padded.scene_text()).unwrap()
  assert_near(text_rect.min_x(), 18.0)
  assert_near(text_rect.min_y(), 10.0)

  // Caret on line 2 must include padding offset (18, 10) in `scene_root` coords
  // and match `scene_text` world coordinates bit-for-bit.
  padded.set_caret(8)
  let local_caret = layout
    .caret_rect(padded.layout_text(), 8, measurer)
    .unwrap()
  let caret_in_root = padded.caret_scene_rect().unwrap()
  assert_near(caret_in_root.min_x(), 18.0 + local_caret.x())
  assert_near(caret_in_root.min_y(), 10.0 + local_caret.y())
  assert_near(caret_in_root.width(), 2.0)
  assert_near(caret_in_root.height(), local_caret.height())
  let caret_world_from_text = padded.caret_world_rect().unwrap()
  let caret_world_from_node = scene
    .local_to_world_rect(
      padded.scene_caret(),
      @locus.Rect::new(0.0, 0.0, caret_in_root.width(), caret_in_root.height()),
    )
    .unwrap()
  assert_near(caret_world_from_node.min_x(), caret_world_from_text.min_x())
  assert_near(caret_world_from_node.min_y(), caret_world_from_text.min_y())
  assert_near(caret_world_from_node.height(), caret_world_from_text.height())

  // Multi-line selection highlight rects must also include padding offset (18, 10).
  padded.set_selection(2, 9)
  assert_false(padded.is_caret_scene_visible())
  let expected_sel = layout.selection_rects(
    padded.layout_text(),
    2,
    9,
    measurer,
  )
  let rendered_sel = padded.visible_selection_rects()
  assert_eq(rendered_sel.length(), expected_sel.length())
  assert_true(rendered_sel.length() >= 2)
  for i = 0; i < expected_sel.length(); i = i + 1 {
    assert_near(rendered_sel[i].min_x(), 18.0 + expected_sel[i].x())
    assert_near(rendered_sel[i].min_y(), 10.0 + expected_sel[i].y())
    assert_near(rendered_sel[i].width(), expected_sel[i].width())
    assert_near(rendered_sel[i].height(), expected_sel[i].height())
  }

  // IME marked underline + sub-selection thick underline must also align with padding (18, 10).
  padded.set_caret(6)
  padded.set_marked_text("pinyin", 0, 3)
  ignore(
    padded.compute_and_sync(
      @layout.AvailableSpace::definite(320.0),
      @layout.AvailableSpace::definite(120.0),
      measurer,
    ),
  )
  let mr = padded.state().marked_range().unwrap()
  let sr = padded.state().selected_range()
  let expected_marked = layout.selection_rects(
    padded.layout_text(),
    mr.start,
    mr.end,
    measurer,
  )
  let expected_sub = layout.selection_rects(
    padded.layout_text(),
    sr.start,
    sr.end,
    measurer,
  )
  let underlines = padded.visible_ime_underline_rects()
  assert_eq(
    underlines.length(),
    expected_marked.length() + expected_sub.length(),
  )
  assert_near(underlines[0].min_x(), 18.0 + expected_marked[0].x())
  assert_near(
    underlines[0].min_y(),
    10.0 + expected_marked[0].y() + expected_marked[0].height() - 1.0,
  )
  assert_near(underlines[0].height(), 1.0)
  let sub_idx = expected_marked.length()
  assert_near(underlines[sub_idx].min_x(), 18.0 + expected_sub[0].x())
  assert_near(
    underlines[sub_idx].min_y(),
    10.0 + expected_sub[0].y() + expected_sub[0].height() - 2.0,
  )
  assert_near(underlines[sub_idx].height(), 2.0)

  scope.dispose()
  assert_true(single.diagnostics().is_clean())
  assert_true(padded.diagnostics().is_clean())
  cleanup_full_stack(rt, layout, scene, router, measurer)
}

///|
test "4K viewport caret blink emits single micro-damage rect (< 1000 px^2) with zero layout patches and zero text re-measurement" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let viewport_4k = @locus.Rect::new(0.0, 0.0, 3840.0, 2160.0)
  let scope = rt.create_scope()

  let style = @editor.EditorViewStyle::new(
    box_style=@layout.flex_column()
      .with_size(@layout.px(1600.0), @layout.px(600.0))
      .with_padding(@layout.edges_uniform(16.0)),
    caret_width=2.0,
  )
  let view = @editor.TextEditorView::new(
    rt,
    layout,
    scene,
    router,
    measurer,
    state=@editor.TextEditorState::new(
      initial_text="4K high-density retained editor content\nSecond line with emojis 😀🚀",
    ),
    style~,
    scene_parent=scene.root(),
    scope~,
  )
  let space_w = @layout.AvailableSpace::definite(3840.0)
  let space_h = @layout.AvailableSpace::definite(2160.0)
  let mount_res = view.compute_and_sync(space_w, space_h, measurer)
  assert_true(mount_res.stats.text_measure_calls > 0)
  let initial_frame = @locus.render_frame(scene, viewport=viewport_4k)
  assert_true(initial_frame.has_damage())
  assert_true(view.is_caret_scene_visible())

  // Redundant set_caret_visible(true) must be a strict no-op frame.
  assert_true(view.set_caret_visible(true))
  let noop_frame = @locus.render_frame(scene, viewport=viewport_4k)
  assert_true(noop_frame.is_noop())
  assert_eq(noop_frame.damage_rects().length(), 0)

  // Blink OFF -> ON -> OFF -> ON across multiple cycles.
  for cycle = 0; cycle < 4; cycle = cycle + 1 {
    let expected_visible = cycle % 2 == 1
    assert_eq(view.toggle_caret_blink(), expected_visible)
    assert_eq(view.is_caret_scene_visible(), expected_visible)

    // Incremental layout must emit 0 patches and perform 0 text measurements.
    assert_false(layout.is_dirty(view.layout_box()))
    assert_false(layout.is_dirty(view.layout_text()))
    let step_layout = layout.compute_incremental(
      view.layout_box(),
      space_w,
      space_h,
      measurer,
    )
    assert_eq(step_layout.patches.length(), 0)
    assert_eq(step_layout.stats.emitted_upserts, 0)
    assert_eq(step_layout.stats.emitted_removes, 0)
    assert_eq(step_layout.stats.text_measure_calls, 0)

    // Scene damage must contain EXACTLY 1 micro rectangle with area < 1000 px^2.
    let frame = @locus.render_frame(scene, viewport=viewport_4k)
    let rects = frame.damage_rects()
    assert_eq(rects.length(), 1)
    let area = rects[0].width() * rects[0].height()
    assert_true(area > 0.0 && area < 1000.0)
    assert_near(rects[0].width(), 2.0)
  }

  // Blur hides caret with single micro-damage rect and zero text measurement.
  assert_true(view.is_caret_scene_visible())
  view.set_focused(false)
  assert_false(view.is_caret_scene_visible())
  let blur_layout = layout.compute_incremental(
    view.layout_box(),
    space_w,
    space_h,
    measurer,
  )
  assert_eq(blur_layout.patches.length(), 0)
  assert_eq(blur_layout.stats.text_measure_calls, 0)
  let blur_frame = @locus.render_frame(scene, viewport=viewport_4k)
  assert_eq(blur_frame.damage_rects().length(), 1)
  assert_true(
    blur_frame.damage_rects()[0].width() * blur_frame.damage_rects()[0].height() <
    1000.0,
  )

  // Caret blink timer ticks while unfocused must NOT resurrect the caret or emit damage.
  assert_false(view.set_caret_visible(true))
  assert_false(view.is_caret_scene_visible())
  let still_hidden = @locus.render_frame(scene, viewport=viewport_4k)
  assert_true(still_hidden.is_noop())

  // Refocus restores caret visibility with single micro-damage rect and 0 remeasure.
  view.set_focused(true)
  assert_true(view.is_caret_scene_visible())
  let refocus_frame = @locus.render_frame(scene, viewport=viewport_4k)
  assert_eq(refocus_frame.damage_rects().length(), 1)
  assert_true(
    refocus_frame.damage_rects()[0].width() *
    refocus_frame.damage_rects()[0].height() <
    1000.0,
  )

  // Moving caret without mutating text must also trigger 0 text_measure_calls.
  assert_true(view.move_left())
  let move_layout = layout.compute_incremental(
    view.layout_box(),
    space_w,
    space_h,
    measurer,
  )
  assert_eq(move_layout.stats.text_measure_calls, 0)
  assert_eq(move_layout.patches.length(), 0)

  scope.dispose()
  assert_true(view.diagnostics().is_clean())
  cleanup_full_stack(rt, layout, scene, router, measurer)
}

///|
test "mouse click, Shift+Click, Emoji/CRLF cluster hit-testing, cross-boundary negative-coord capture drag, and Cancel" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let scope = rt.create_scope()

  let wrapper = scene.create_node(
    rect=@locus.Rect::new(40.0, 30.0, 400.0, 140.0),
  )
  assert_true(scene.append_child(scene.root(), wrapper))

  // Text: "Hi 😀\r\nWorld"
  // UTF-16 offsets: H(0) i(1) ' '(2) 😀(3..5) \r\n(5..7) W(7) o(8) r(9) l(10) d(11) end(12)
  let text = "Hi 😀\r\nWorld"
  let style = @editor.EditorViewStyle::new(
    box_style=@layout.flex_column()
      .with_size(@layout.px(320.0), @layout.px(100.0))
      .with_padding(@layout.edges_uniform(10.0)),
  )
  let view = @editor.TextEditorView::new(
    rt,
    layout,
    scene,
    router,
    measurer,
    state=@editor.TextEditorState::new(initial_text=text),
    style~,
    scene_parent=wrapper,
    scope~,
  )
  ignore(
    view.compute_and_sync(
      @layout.AvailableSpace::definite(320.0),
      @layout.AvailableSpace::definite(100.0),
      measurer,
    ),
  )
  ignore(scene.flush_frame(viewport=@locus.Rect::new(0.0, 0.0, 800.0, 600.0)))

  // Click near the middle of the Emoji cluster 😀 (world origin of text is (50, 40)).
  let emoji_start = view.ime_candidate_world_rect(offset=3).unwrap()
  let emoji_end = view.ime_candidate_world_rect(offset=5).unwrap()
  let mid_emoji = @locus.Vec2::new(
    (emoji_start.min_x() + emoji_end.min_x()) * 0.5 + 0.1,
    emoji_start.min_y() + emoji_start.height() * 0.5,
  )
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(
        mid_emoji,
        pointer_id=1,
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  // Must land on cluster boundary (3 or 5), never splitting surrogate pair at 4.
  let clicked_offset = view.state().caret_offset()
  assert_true(clicked_offset == 3 || clicked_offset == 5)
  assert_true(@editor.is_cluster_boundary(text, clicked_offset))
  assert_true(view.is_dragging())
  assert_eq(router.captured_node(1), Some(view.scene_root()))

  // Drag far beyond bottom-right boundary (out of editor box and wrapper).
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(
        @locus.Vec2::new(900.0, 500.0),
        pointer_id=1,
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  assert_eq(view.state().selection().anchor, clicked_offset)
  assert_eq(view.state().selection().focus, 12)
  assert_true(view.visible_selection_rect_count() >= 2)
  assert_false(view.is_caret_scene_visible())

  // Drag continuously into NEGATIVE world coordinates (-120, -40) while captured.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(
        @locus.Vec2::new(-120.0, -40.0),
        pointer_id=1,
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  assert_eq(view.state().selection().anchor, clicked_offset)
  assert_eq(view.state().selection().focus, 0)
  assert_true(view.state().selection().is_backward())
  assert_true(view.visible_selection_rect_count() == 1)

  // Release pointer -> capture released; subsequent Move must not alter selection.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::up(
        @locus.Vec2::new(-120.0, -40.0),
        pointer_id=1,
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  assert_false(view.is_dragging())
  assert_eq(router.captured_node(1), None)
  let sel_after_up = view.state().selection()
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(600.0, 400.0), pointer_id=1),
    ),
  )
  assert_eq(view.state().selection(), sel_after_up)

  // Right-click must not overwrite selection or grab capture.
  let line1_mid = @locus.Vec2::new(
    emoji_start.min_x(),
    emoji_start.min_y() + 4.0,
  )
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(
        line1_mid,
        pointer_id=1,
        button=@locus.MouseButton::Right,
      ),
    ),
  )
  assert_eq(view.state().selection(), sel_after_up)
  assert_eq(router.captured_node(1), None)

  // Shift+Click extends from existing anchor to line 2 ('W' at offset 7..12).
  let world_w = view.ime_candidate_world_rect(offset=10).unwrap()
  let shift_mods = @locus.KeyModifiers::new(shift=true)
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(
        @locus.Vec2::new(
          world_w.min_x() + 0.1,
          world_w.min_y() + world_w.height() * 0.5,
        ),
        pointer_id=1,
        button=@locus.MouseButton::Left,
        modifiers=shift_mods,
      ),
    ),
  )
  assert_eq(view.state().selection().anchor, sel_after_up.anchor)
  assert_true(view.state().selection().focus >= 9)
  assert_true(@editor.is_cluster_boundary(text, view.state().selection().focus))
  assert_eq(router.captured_node(1), Some(view.scene_root()))

  // System Cancel releases pointer capture cleanly.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::cancel(
        world_pos=@locus.Vec2::new(100.0, 60.0),
        pointer_id=1,
      ),
    ),
  )
  assert_false(view.is_dragging())
  assert_eq(router.captured_node(1), None)
  assert_eq(router.diagnostics().active_captures, 0)

  scope.dispose()
  assert_true(scene.remove_node(wrapper))
  assert_true(view.diagnostics().is_clean())
  cleanup_full_stack(rt, layout, scene, router, measurer)
}

///|
test "IME nested scroll containers and affine transform candidate world coordinates match both before and after flush_frame (R-02 timing check)" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let viewport = @locus.Rect::new(0.0, 0.0, 1280.0, 720.0)
  let scope = rt.create_scope()

  // Outer scroll container at (20, 30) -> affine transform wrapper -> inner scroll at (10, 15) -> editor.
  let outer_scroll = scene.create_node(
    visual=@locus.NodeVisual::container().with_clip(
      @locus.ClipShape::rect(@locus.Rect::new(0.0, 0.0, 600.0, 400.0)),
    ),
    rect=@locus.Rect::new(20.0, 30.0, 600.0, 400.0),
  )
  let transform_box = scene.create_node(
    visual=@locus.NodeVisual::container(),
    rect=@locus.Rect::new(0.0, 0.0, 500.0, 300.0),
  )
  let inner_scroll = scene.create_node(
    visual=@locus.NodeVisual::container().with_clip(
      @locus.ClipShape::rect(@locus.Rect::new(0.0, 0.0, 400.0, 200.0)),
    ),
    rect=@locus.Rect::new(10.0, 15.0, 400.0, 200.0),
  )
  assert_true(scene.append_child(scene.root(), outer_scroll))
  assert_true(scene.append_child(outer_scroll, transform_box))
  assert_true(scene.append_child(transform_box, inner_scroll))

  let view = @editor.TextEditorView::new(
    rt,
    layout,
    scene,
    router,
    measurer,
    state=@editor.TextEditorState::new(initial_text="Prefix:"),
    style=@editor.EditorViewStyle::new(
      box_style=@layout.flex_column()
        .with_size(@layout.px(300.0), @layout.px(60.0))
        .with_padding(@layout.edges_uniform(8.0)),
    ),
    scene_parent=inner_scroll,
    scope~,
  )
  view.set_marked_text("zhongwen", 0, 5)
  ignore(
    view.compute_and_sync(
      @layout.AvailableSpace::definite(300.0),
      @layout.AvailableSpace::definite(60.0),
      measurer,
    ),
  )
  ignore(scene.flush_frame(viewport~))

  let base_cand = view.ime_candidate_world_rect().unwrap()
  let base_marked = view.ime_marked_world_rects()
  assert_eq(base_marked.length(), 1)
  // Origin expected: outer(20, 30) + inner(10, 15) + padding(8, 8) = (38, 53) + local caret.
  let local_caret = layout
    .caret_rect(view.layout_text(), view.state().caret_offset(), measurer)
    .unwrap()
  assert_near(base_cand.min_x(), 38.0 + local_caret.x())
  assert_near(base_cand.min_y(), 53.0 + local_caret.y())

  // Mutate BOTH nested scroll offsets WITHOUT calling scene.flush_frame() yet.
  assert_true(
    scene.set_scroll_offset(outer_scroll, @locus.Vec2::new(12.0, 45.0)),
  )
  assert_true(
    scene.set_scroll_offset(inner_scroll, @locus.Vec2::new(5.0, 18.0)),
  )
  assert_true(scene.is_dirty())
  let unflush_cand = view.ime_candidate_world_rect().unwrap()
  let unflush_marked = view.ime_marked_world_rects()
  assert_near(unflush_cand.min_x(), base_cand.min_x() - 17.0)
  assert_near(unflush_cand.min_y(), base_cand.min_y() - 63.0)
  assert_near(unflush_marked[0].min_x(), base_marked[0].min_x() - 17.0)
  assert_near(unflush_marked[0].min_y(), base_marked[0].min_y() - 63.0)

  // Now flush_frame() and assert live pre-flush coordinates matched post-flush bit-for-bit.
  ignore(scene.flush_frame(viewport~))
  let flushed_cand = view.ime_candidate_world_rect().unwrap()
  let flushed_marked = view.ime_marked_world_rects()
  assert_eq(unflush_cand, flushed_cand)
  assert_eq(unflush_marked, flushed_marked)

  // Apply affine scale(2.0, 2.0) + translate(10.0, 20.0) on transform_box and verify before & after flush.
  let affine = @locus.Transform2D::translate(10.0, 20.0).mul(
    @locus.Transform2D::scale(2.0, 2.0),
  )
  assert_true(scene.set_local_transform(transform_box, affine))
  assert_true(scene.is_dirty())
  let affine_pre_flush = view.ime_candidate_world_rect().unwrap()
  ignore(scene.flush_frame(viewport~))
  let affine_post_flush = view.ime_candidate_world_rect().unwrap()
  assert_eq(affine_pre_flush, affine_post_flush)
  // Expected x: outer.x(20) - outer_scroll.x(12) + translate.x(10) + 2 * (inner.x(10) - inner_scroll.x(5) + pad(8) + local_caret.x)
  let expected_affine_x = 20.0 -
    12.0 +
    10.0 +
    2.0 * (10.0 - 5.0 + 8.0 + local_caret.x())
  let expected_affine_y = 30.0 -
    45.0 +
    20.0 +
    2.0 * (15.0 - 18.0 + 8.0 + local_caret.y())
  assert_near(affine_post_flush.min_x(), expected_affine_x)
  assert_near(affine_post_flush.min_y(), expected_affine_y)
  assert_near(affine_post_flush.height(), local_caret.height() * 2.0)

  scope.dispose()
  assert_true(scene.remove_node(outer_scroll))
  assert_true(view.diagnostics().is_clean())
  cleanup_full_stack(rt, layout, scene, router, measurer)
}

///|
test "R-02 composite regression: Chinese IME + RxList same-key Reorder + late external signal writes + nested scroll" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let fm = @focus.FocusManager::new(rt, platform=@focus.PlatformKind::MacOS)
  let measurer = @layout.VirtualTextMeasurer::new()
  let scheduler = @delta.SyncScheduler::new()
  let viewport = @locus.Rect::new(0.0, 0.0, 1280.0, 720.0)
  let scope = rt.create_scope()

  // Focus list container + RxList of business keys.
  let list_focus_root = fm.register_node(focusable=false, scope~)
  let rows = scope.with_scope(() => {
    @delta.rx_list(rt, ["row-editor", "row-b", "row-c"])
  })
  let binding = fm.bind_list(
    rows,
    key => key,
    parent=list_focus_root,
    scheduler~,
    scope~,
  )
  let editor_focus_id = binding.node_for_key("row-editor").unwrap()

  // Nested scroll containers hosting the reordered list layout.
  let outer_scroll_scene = scene.create_node(
    visual=@locus.NodeVisual::container().with_clip(
      @locus.ClipShape::rect(@locus.Rect::new(0.0, 0.0, 500.0, 300.0)),
    ),
    rect=@locus.Rect::new(0.0, 0.0, 500.0, 300.0),
  )
  let list_scene = scene.create_node(
    visual=@locus.NodeVisual::container(),
    rect=@locus.Rect::new(0.0, 0.0, 400.0, 240.0),
  )
  assert_true(scene.append_child(scene.root(), outer_scroll_scene))
  assert_true(scene.append_child(outer_scroll_scene, list_scene))

  let list_layout = layout.create_node(
    style=@layout.flex_column().with_size(@layout.px(400.0), @layout.px(240.0)),
    user_tag=list_scene.to_u64(),
  )

  // Create row-b and row-c placeholder rows (height 50px each) + row-editor (height 50px).
  let row_b_scene = scene.create_node(
    visual=@locus.NodeVisual::from_box(
      @locus.BoxVisual::solid(@locus.Color::white()),
    ),
  )
  let row_c_scene = scene.create_node(
    visual=@locus.NodeVisual::from_box(
      @locus.BoxVisual::solid(@locus.Color::white()),
    ),
  )
  assert_true(scene.append_child(list_scene, row_b_scene))
  assert_true(scene.append_child(list_scene, row_c_scene))
  let row_b_layout = layout.create_node(
    style=@layout.flex_column().with_size(@layout.px(400.0), @layout.px(50.0)),
    user_tag=row_b_scene.to_u64(),
  )
  let row_c_layout = layout.create_node(
    style=@layout.flex_column().with_size(@layout.px(400.0), @layout.px(50.0)),
    user_tag=row_c_scene.to_u64(),
  )

  let editor_view = @editor.TextEditorView::new(
    rt,
    layout,
    scene,
    router,
    measurer,
    state=@editor.TextEditorState::new(initial_text="你好"),
    style=@editor.EditorViewStyle::new(
      box_style=@layout.flex_column()
        .with_size(@layout.px(400.0), @layout.px(50.0))
        .with_padding(@layout.edges_uniform(6.0)),
    ),
    scene_parent=list_scene,
    focus_manager=fm,
    focus_node=editor_focus_id,
    scope~,
  )
  assert_true(
    layout.set_children(list_layout, [
      editor_view.layout_box(),
      row_b_layout,
      row_c_layout,
    ]),
  )

  // Track focus/blur events on the editor focus node.
  let focus_events : Array[@focus.FocusChangeKind] = []
  ignore(
    fm.on_node_focus(editor_focus_id, kind => focus_events.push(kind), scope~),
  )
  assert_true(fm.focus(editor_focus_id))
  assert_eq(focus_events, [@focus.FocusChangeKind::Focus])
  assert_true(editor_view.is_focused())

  // Make one committed edit so edit_version advances to 1.
  assert_true(editor_view.insert_text(" "))
  assert_eq(editor_view.state().edit_version(), 1L)

  // Start Chinese IME pinyin composition with clause sub-selection [0, 5).
  editor_view.set_marked_text("zhongwen", 0, 5)
  assert_true(editor_view.state().has_marked_text())
  assert_eq(editor_view.state().display_text(), "你好 zhongwen")

  let space_w = @layout.AvailableSpace::definite(400.0)
  let space_h = @layout.AvailableSpace::definite(240.0)
  let res0 = layout.compute_incremental(list_layout, space_w, space_h, measurer)
  ignore(@editor.apply_layout_patches(layout, scene, res0.patches))
  editor_view.sync_visuals()
  ignore(scene.flush_frame(viewport~))

  assert_eq(editor_view.visible_ime_underline_count(), 2)
  assert_eq(editor_view.visible_selection_rect_count(), 1)
  let cand_row0 = editor_view.ime_candidate_world_rect().unwrap()
  assert_near(cand_row0.min_y(), 6.0)

  // Interleave 1: RxList same-key Reorder moving "row-editor" from index 0 -> index 2!
  rows.reorder([(0, 2), (1, 0), (2, 1)])
  assert_eq(binding.ordered_nodes()[2], editor_focus_id)
  assert_eq(fm.focused(), Some(editor_focus_id))
  // Zero spurious blur/focus churn!
  assert_eq(focus_events, [@focus.FocusChangeKind::Focus])
  assert_eq(binding.node_for_key("row-editor"), Some(editor_focus_id))
  assert_true(editor_view.state().has_marked_text())
  assert_eq(editor_view.state().marked_text(), "zhongwen")

  // Reposition layout children to match the reordered list (row-editor is now at y=100).
  assert_true(
    layout.set_children(list_layout, [
      row_b_layout,
      row_c_layout,
      editor_view.layout_box(),
    ]),
  )
  let res1 = layout.compute_incremental(list_layout, space_w, space_h, measurer)
  ignore(@editor.apply_layout_patches(layout, scene, res1.patches))
  editor_view.sync_visuals()

  // Interleave 2: Late stale external reactive write (v0 < v1) -> IgnoredStale.
  assert_eq(
    editor_view.apply_external_text("stale-v0", 0L),
    @editor.ExternalSyncResult::IgnoredStale,
  )
  // Interleave 3: Concurrent current-version external reactive write (v1 == v1) -> DeferredDuringComposition!
  assert_eq(
    editor_view.apply_external_text("concurrent-v1", 1L),
    @editor.ExternalSyncResult::DeferredDuringComposition,
  )
  // Composition string MUST remain untouched!
  assert_true(editor_view.state().has_marked_text())
  assert_eq(editor_view.state().display_text(), "你好 zhongwen")
  assert_eq(editor_view.visible_ime_underline_count(), 2)

  // Interleave 4: Scroll outer container by y=35 WITHOUT flushing scene yet -> candidate world rect must be exact!
  assert_true(
    scene.set_scroll_offset(outer_scroll_scene, @locus.Vec2::new(0.0, 35.0)),
  )
  let cand_reordered_unflushed = editor_view.ime_candidate_world_rect().unwrap()
  // row index 2 => y=100 + pad(6) - scroll(35) = 71.0
  assert_near(cand_reordered_unflushed.min_y(), 71.0)
  assert_near(cand_reordered_unflushed.min_x(), cand_row0.min_x())
  ignore(scene.flush_frame(viewport~))
  let cand_reordered_flushed = editor_view.ime_candidate_world_rect().unwrap()
  assert_eq(cand_reordered_unflushed, cand_reordered_flushed)

  // Commit Chinese characters "中文": advances edit_version to 2, dropping deferred v1 external write!
  assert_true(editor_view.commit_composition(text="中文"))
  assert_false(editor_view.state().has_marked_text())
  assert_eq(editor_view.state().committed_text(), "你好 中文")
  assert_eq(editor_view.state().display_text(), "你好 中文")
  assert_eq(editor_view.state().edit_version(), 2L)
  assert_eq(editor_view.visible_ime_underline_count(), 0)
  let res2 = layout.compute_incremental(list_layout, space_w, space_h, measurer)
  ignore(@editor.apply_layout_patches(layout, scene, res2.patches))
  editor_view.sync_visuals()
  assert_true(editor_view.is_caret_scene_visible())

  // Cancel branch: start another composition, defer a v2 external update, then cancel -> deferred update applies!
  editor_view.set_marked_text("shijie", 0, 6)
  assert_eq(
    editor_view.apply_external_text("外部权威文本", 2L, record_undo=true),
    @editor.ExternalSyncResult::DeferredDuringComposition,
  )
  assert_eq(editor_view.state().display_text(), "你好 中文shijie")
  assert_true(editor_view.cancel_composition())
  assert_false(editor_view.state().has_marked_text())
  assert_eq(editor_view.state().committed_text(), "外部权威文本")
  assert_eq(editor_view.state().display_text(), "外部权威文本")
  assert_eq(editor_view.visible_ime_underline_count(), 0)
  assert_true(editor_view.state().can_undo())

  scope.dispose()
  assert_true(layout.remove_node(list_layout))
  assert_true(scene.remove_node(outer_scroll_scene))
  assert_true(editor_view.diagnostics().is_clean())
  fm.dispose()
  assert_true(fm.diagnostics().is_clean())
  cleanup_full_stack(rt, layout, scene, router, measurer)
}

///|
test "strict lifecycle cleanup across mid-IME dispose, mid-drag capture dispose, and DISPOSING parent scope rejection" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let fm = @focus.FocusManager::new(rt)
  let measurer = @layout.VirtualTextMeasurer::new()

  // Scenario A: Dispose mid-active pointer capture drag AND mid-active IME composition.
  let scope_a = rt.create_scope()
  let focus_a = fm.register_node(scope=scope_a)
  assert_true(fm.focus(focus_a))
  let view_a = @editor.TextEditorView::new(
    rt,
    layout,
    scene,
    router,
    measurer,
    state=@editor.TextEditorState::new(initial_text="Drag & IME"),
    style=@editor.EditorViewStyle::new(
      box_style=@layout.flex_column().with_size(
        @layout.px(200.0),
        @layout.px(40.0),
      ),
    ),
    scene_parent=scene.root(),
    focus_manager=fm,
    focus_node=focus_a,
    scope=scope_a,
  )
  ignore(
    view_a.compute_and_sync(
      @layout.AvailableSpace::definite(200.0),
      @layout.AvailableSpace::definite(40.0),
      measurer,
    ),
  )
  ignore(scene.flush_frame(viewport=@locus.Rect::new(0.0, 0.0, 400.0, 200.0)))

  // Start pointer capture drag.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(
        @locus.Vec2::new(10.0, 10.0),
        pointer_id=7,
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  assert_true(view_a.is_dragging())
  assert_eq(router.captured_node(7), Some(view_a.scene_root()))
  assert_eq(router.diagnostics().active_captures, 1)
  assert_eq(router.diagnostics().active_listeners, 5)

  // Also enter active IME composition while dragging.
  view_a.set_marked_text("ce", 0, 2)
  assert_true(view_a.state().has_marked_text())

  // Dispose owner scope mid-drag and mid-IME!
  scope_a.dispose()
  assert_false(view_a.is_alive())
  assert_false(view_a.is_valid())
  assert_true(view_a.diagnostics().is_clean())
  // Pointer capture and all listeners must be immediately released.
  assert_eq(router.captured_node(7), None)
  assert_eq(router.diagnostics().active_captures, 0)
  assert_eq(router.diagnostics().active_listeners, 0)
  assert_eq(router.diagnostics().active_listener_scopes, 0)
  assert_eq(fm.diagnostics().active_focus_listeners, 0)
  assert_eq(layout.node_count(), 0)
  assert_eq(scene.diagnostics().active_nodes, 0)

  // Dispatching Move after dispose must be completely harmless.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(-50.0, -50.0), pointer_id=7),
    ),
  )
  assert_eq(router.diagnostics().active_captures, 0)

  // Scenario B: Reject construction against a parent scope currently in DISPOSING state.
  let parent = rt.create_scope()
  let owner = parent.with_scope(() => rt.create_scope())
  let sibling = parent.with_scope(() => rt.create_scope())
  let rejected_valid : Array[Bool] = []
  let rejected_clean : Array[Bool] = []
  let mut scopes_before : Int32 = 0
  let mut scopes_after : Int32 = 0
  sibling.on_cleanup(() => {
    scopes_before = rt.diagnostics().created_scopes
    let v = @editor.TextEditorView::new(
      rt,
      layout,
      scene,
      router,
      measurer,
      scene_parent=scene.root(),
      scope=owner,
    )
    scopes_after = rt.diagnostics().created_scopes
    rejected_valid.push(v.is_valid())
    rejected_clean.push(v.diagnostics().is_clean())
  })
  parent.dispose()
  assert_eq(rejected_valid, [false])
  assert_eq(rejected_clean, [true])
  assert_eq(scopes_after, scopes_before)

  // Scenario C: Reject construction against an already-disposed scope.
  let dead = rt.create_scope()
  dead.dispose()
  let scopes_pre_dead = rt.diagnostics().created_scopes
  let dead_view = @editor.TextEditorView::new(
    rt,
    layout,
    scene,
    router,
    measurer,
    scope=dead,
  )
  assert_false(dead_view.is_valid())
  assert_true(dead_view.diagnostics().is_clean())
  assert_eq(rt.diagnostics().created_scopes, scopes_pre_dead)

  fm.dispose()
  assert_true(fm.diagnostics().is_clean())
  cleanup_full_stack(rt, layout, scene, router, measurer)
}

///|
test "TextEditorView focus blur policy, visual preferred_x navigation, and DEF-08 click during IME with high-version pending sync" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let fm = @focus.FocusManager::new(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let scope = rt.create_scope()

  let n_commit = fm.register_node(scope~)
  let n_cancel = fm.register_node(scope~)
  let n_other = fm.register_node(scope~)

  // 1. @editor.BlurPolicy::CommitComposition vs @editor.BlurPolicy::CancelComposition.
  let v_commit = @editor.TextEditorView::new(
    rt,
    layout,
    scene,
    router,
    measurer,
    state=@editor.TextEditorState::new(initial_text="A"),
    style=@editor.EditorViewStyle::new(
      box_style=@layout.flex_column().with_size(
        @layout.px(200.0),
        @layout.px(40.0),
      ),
      blur_policy=@editor.BlurPolicy::CommitComposition,
    ),
    scene_parent=scene.root(),
    focus_manager=fm,
    focus_node=n_commit,
    scope~,
  )
  let v_cancel = @editor.TextEditorView::new(
    rt,
    layout,
    scene,
    router,
    measurer,
    state=@editor.TextEditorState::new(initial_text="B"),
    style=@editor.EditorViewStyle::new(
      box_style=@layout.flex_column().with_size(
        @layout.px(200.0),
        @layout.px(40.0),
      ),
      blur_policy=@editor.BlurPolicy::CancelComposition,
    ),
    scene_parent=scene.root(),
    focus_manager=fm,
    focus_node=n_cancel,
    scope~,
  )
  assert_true(fm.focus(n_commit))
  v_commit.set_marked_text("xyz", 0, 3)
  assert_true(fm.focus(n_cancel))
  assert_false(v_commit.state().has_marked_text())
  assert_eq(v_commit.state().committed_text(), "Axyz")
  assert_eq(v_commit.visible_ime_underline_count(), 0)

  v_cancel.set_marked_text("tmp", 0, 3)
  assert_true(fm.focus(n_other))
  assert_false(v_cancel.state().has_marked_text())
  assert_eq(v_cancel.state().committed_text(), "B")
  assert_eq(v_cancel.visible_ime_underline_count(), 0)

  // 2. Visual move_up / move_down preserves preferred_x across short middle line.
  let v_nav = @editor.TextEditorView::new(
    rt,
    layout,
    scene,
    router,
    measurer,
    state=@editor.TextEditorState::new(
      initial_text="LongFirstLine\nX\nLongThirdLine",
    ),
    style=@editor.EditorViewStyle::new(
      box_style=@layout.flex_column().with_size(
        @layout.px(300.0),
        @layout.px(100.0),
      ),
    ),
    scene_parent=scene.root(),
    scope~,
  )
  ignore(
    v_nav.compute_and_sync(
      @layout.AvailableSpace::definite(300.0),
      @layout.AvailableSpace::definite(100.0),
      measurer,
    ),
  )
  v_nav.set_caret(10)
  assert_true(v_nav.move_down())
  assert_eq(v_nav.state().caret_offset(), 15) // end of "X"
  assert_true(v_nav.move_down())
  assert_eq(v_nav.state().caret_offset(), 26) // column 10 on line 3 (16 + 10)
  assert_true(v_nav.move_up())
  assert_eq(v_nav.state().caret_offset(), 15)
  assert_true(v_nav.move_up())
  assert_eq(v_nav.state().caret_offset(), 10)

  // 3. DEF-08 at view level: mouse click during IME with high-version pending external sync
  // must apply authoritative external text cleanly and NOT corrupt selection with stale offset.
  let v_sync = @editor.TextEditorView::new(
    rt,
    layout,
    scene,
    router,
    measurer,
    state=@editor.TextEditorState::new(initial_text="Local"),
    style=@editor.EditorViewStyle::new(
      box_style=@layout.flex_column().with_size(
        @layout.px(200.0),
        @layout.px(40.0),
      ),
    ),
    scene_parent=scene.root(),
    scope~,
  )
  v_sync.set_marked_text("ime", 0, 3)
  ignore(
    v_sync.compute_and_sync(
      @layout.AvailableSpace::definite(200.0),
      @layout.AvailableSpace::definite(40.0),
      measurer,
    ),
  )
  ignore(scene.flush_frame(viewport=@locus.Rect::new(0.0, 0.0, 400.0, 200.0)))
  assert_eq(
    v_sync.apply_external_text("ServerAuth", 99L),
    @editor.ExternalSyncResult::DeferredDuringComposition,
  )
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(
        @locus.Vec2::new(5.0, 5.0),
        pointer_id=9,
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  assert_false(v_sync.state().has_marked_text())
  assert_eq(v_sync.state().committed_text(), "ServerAuth")
  assert_eq(v_sync.state().caret_offset(), 8) // authoritative post-sync caret (len of "Localime"), not stale click offset 0/1!
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::up(
        @locus.Vec2::new(5.0, 5.0),
        pointer_id=9,
        button=@locus.MouseButton::Left,
      ),
    ),
  )

  scope.dispose()
  fm.dispose()
  assert_true(fm.diagnostics().is_clean())
  assert_true(v_commit.diagnostics().is_clean())
  assert_true(v_cancel.diagnostics().is_clean())
  assert_true(v_nav.diagnostics().is_clean())
  assert_true(v_sync.diagnostics().is_clean())
  cleanup_full_stack(rt, layout, scene, router, measurer)
}

///|
test "TextEditorView edge cases: FocusTrap blocks background click, multi-pointer handoff, dirty-layout move_up fallback, NaN style sanitization, and early manual dispose" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let fm = @focus.FocusManager::new(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let scope = rt.create_scope()

  // 1. NaN / negative style dimensions are sanitized to strictly positive finite defaults.
  let nan = 0.0 / 0.0
  let bad_style = @editor.EditorViewStyle::new(
    box_style=@layout.flex_column().with_size(
      @layout.px(240.0),
      @layout.px(60.0),
    ),
    caret_width=nan,
    ime_underline_thickness=-3.0,
    ime_sub_selection_underline_thickness=0.0,
  )
  assert_eq(bad_style.caret_width, 2.0)
  assert_eq(bad_style.ime_underline_thickness, 1.0)
  assert_eq(bad_style.ime_sub_selection_underline_thickness, 2.0)

  // 2. FocusTrap on a modal dialog prevents clicking a background editor from stealing focus/capture.
  let bg_node = fm.register_node(scope~)
  let modal_container = fm.register_node(focusable=false, scope~)
  let modal_btn = fm.register_node(parent=modal_container, scope~)
  let view = @editor.TextEditorView::new(
    rt,
    layout,
    scene,
    router,
    measurer,
    state=@editor.TextEditorState::new(initial_text="Background"),
    style=bad_style,
    scene_parent=scene.root(),
    focus_manager=fm,
    focus_node=bg_node,
    scope~,
  )
  ignore(
    view.compute_and_sync(
      @layout.AvailableSpace::definite(240.0),
      @layout.AvailableSpace::definite(60.0),
      measurer,
    ),
  )
  ignore(scene.flush_frame(viewport=@locus.Rect::new(0.0, 0.0, 400.0, 200.0)))
  assert_true(fm.focus(bg_node))
  let trap = fm.push_trap(modal_container, initial_focus=modal_btn, scope~)
  assert_eq(fm.focused(), Some(modal_btn))
  assert_false(view.is_focused())

  let caret_before = view.state().caret_offset()
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(
        @locus.Vec2::new(5.0, 5.0),
        pointer_id=1,
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  assert_eq(fm.focused(), Some(modal_btn))
  assert_eq(view.state().caret_offset(), caret_before)
  assert_false(view.is_dragging())
  assert_eq(router.captured_node(1), None)

  // Pop trap -> focus returns to bg_node, multi-pointer handoff releases pointer 1 before capturing pointer 2.
  assert_true(fm.pop_trap(trap))
  assert_eq(fm.focused(), Some(bg_node))
  assert_true(view.is_focused())
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(
        @locus.Vec2::new(5.0, 5.0),
        pointer_id=1,
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  assert_eq(router.captured_node(1), Some(view.scene_root()))
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(
        @locus.Vec2::new(25.0, 5.0),
        pointer_id=2,
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  assert_eq(router.captured_node(1), None)
  assert_eq(router.captured_node(2), Some(view.scene_root()))
  assert_eq(router.diagnostics().active_captures, 1)
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::up(
        @locus.Vec2::new(25.0, 5.0),
        pointer_id=2,
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  assert_eq(router.diagnostics().active_captures, 0)

  // 3. Dirty-layout move_up fallback: insert a newline (dirtying layout_text without recomputing)
  // and immediately call move_up() -> must navigate cleanly on live logical lines rather than stale frame!
  view.set_caret(view.state().utf16_len())
  assert_true(view.insert_text("\nSecond"))
  assert_true(layout.is_dirty(view.layout_text()))
  assert_true(view.move_up())
  assert_true(view.state().caret_offset() <= 10)

  // 4. Early manual dispose() before parent scope.dispose() is idempotent and leaves zero leaks.
  view.dispose()
  view.dispose()
  assert_true(view.diagnostics().is_clean())
  scope.dispose()
  fm.dispose()
  assert_true(fm.diagnostics().is_clean())
  cleanup_full_stack(rt, layout, scene, router, measurer)
}

///|
test "DEF-09a regression: click, Shift+Click, and Down+Move+Up during IME with high-version pending sync (different & same text) must not capture stale drag or corrupt selection" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let scope = rt.create_scope()

  // Case 1: Different-text high-version pending sync ("ServerAuth", 99L) on single click (Down + Up).
  let v1 = @editor.TextEditorView::new(
    rt,
    layout,
    scene,
    router,
    measurer,
    state=@editor.TextEditorState::new(initial_text="Local"),
    style=@editor.EditorViewStyle::new(
      box_style=@layout.flex_column().with_size(
        @layout.px(240.0),
        @layout.px(40.0),
      ),
    ),
    scene_parent=scene.root(),
    scope~,
  )
  v1.set_marked_text("ime", 0, 3)
  ignore(
    v1.compute_and_sync(
      @layout.AvailableSpace::definite(240.0),
      @layout.AvailableSpace::definite(40.0),
      measurer,
    ),
  )
  ignore(scene.flush_frame(viewport=@locus.Rect::new(0.0, 0.0, 400.0, 200.0)))
  assert_eq(
    v1.apply_external_text("ServerAuth", 99L),
    @editor.ExternalSyncResult::DeferredDuringComposition,
  )
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(
        @locus.Vec2::new(5.0, 5.0),
        pointer_id=1,
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  assert_false(v1.is_dragging())
  assert_eq(router.captured_node(1), None)
  assert_eq(v1.state().committed_text(), "ServerAuth")
  assert_eq(v1.state().selection(), @editor.TextSelection::caret(8))
  // Subsequent Move and Up at stale coordinates must NOT mutate authoritative selection.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(
        @locus.Vec2::new(12.0, 5.0),
        pointer_id=1,
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::up(
        @locus.Vec2::new(5.0, 5.0),
        pointer_id=1,
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  assert_false(v1.is_dragging())
  assert_eq(router.captured_node(1), None)
  assert_eq(v1.state().selection(), @editor.TextSelection::caret(8))

  // Case 2: High-version SAME-TEXT pending sync ("Localime", 99L) with Shift+Click + Up.
  let v2 = @editor.TextEditorView::new(
    rt,
    layout,
    scene,
    router,
    measurer,
    state=@editor.TextEditorState::new(initial_text="Local"),
    style=@editor.EditorViewStyle::new(
      box_style=@layout.flex_column().with_size(
        @layout.px(240.0),
        @layout.px(40.0),
      ),
    ),
    scene_parent=scene.root(),
    scope~,
  )
  v2.set_marked_text("ime", 0, 3)
  ignore(
    v2.compute_and_sync(
      @layout.AvailableSpace::definite(240.0),
      @layout.AvailableSpace::definite(40.0),
      measurer,
    ),
  )
  ignore(scene.flush_frame(viewport=@locus.Rect::new(0.0, 0.0, 400.0, 200.0)))
  assert_eq(
    v2.apply_external_text("Localime", 99L),
    @editor.ExternalSyncResult::DeferredDuringComposition,
  )
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(
        @locus.Vec2::new(5.0, 5.0),
        pointer_id=2,
        button=@locus.MouseButton::Left,
        modifiers=@locus.KeyModifiers::new(shift=true),
      ),
    ),
  )
  assert_false(v2.is_dragging())
  assert_eq(router.captured_node(2), None)
  assert_eq(v2.state().selection(), @editor.TextSelection::caret(8))
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::up(
        @locus.Vec2::new(5.0, 5.0),
        pointer_id=2,
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  assert_eq(v2.state().selection(), @editor.TextSelection::caret(8))

  scope.dispose()
  assert_true(v1.diagnostics().is_clean())
  assert_true(v2.diagnostics().is_clean())
  cleanup_full_stack(rt, layout, scene, router, measurer)
}

///|
test "DEF-09b regression: move_up_with_layout and move_down_with_layout (direct & view) during IME with high-version pending sync must not jump via stale shaped_id" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let scope = rt.create_scope()

  // 1. TextEditorView::move_up with 2-line IME superseded by 1-line authoritative text.
  let v_up = @editor.TextEditorView::new(
    rt,
    layout,
    scene,
    router,
    measurer,
    state=@editor.TextEditorState::new(initial_text="Line1\nLine2"),
    style=@editor.EditorViewStyle::new(
      box_style=@layout.flex_column().with_size(
        @layout.px(320.0),
        @layout.px(80.0),
      ),
    ),
    scene_parent=scene.root(),
    scope~,
  )
  v_up.set_marked_text("ime", 0, 3)
  ignore(
    v_up.compute_and_sync(
      @layout.AvailableSpace::definite(320.0),
      @layout.AvailableSpace::definite(80.0),
      measurer,
    ),
  )
  let shaped_up = layout
    .committed_frame(v_up.layout_text())
    .unwrap()
    .shaped_text_id()
  assert_eq(
    v_up.apply_external_text("OneLineOnly_0123456789", 99L),
    @editor.ExternalSyncResult::DeferredDuringComposition,
  )
  assert_false(v_up.move_up())
  assert_false(v_up.state().has_marked_text())
  assert_eq(v_up.state().committed_text(), "OneLineOnly_0123456789")
  assert_eq(v_up.state().caret_offset(), 14)

  // 2. TextEditorView::move_down with 2-line IME (on line 1) superseded by 1-line authoritative text.
  let v_down = @editor.TextEditorView::new(
    rt,
    layout,
    scene,
    router,
    measurer,
    state=@editor.TextEditorState::new(initial_text="First\nSecond"),
    style=@editor.EditorViewStyle::new(
      box_style=@layout.flex_column().with_size(
        @layout.px(320.0),
        @layout.px(80.0),
      ),
    ),
    scene_parent=scene.root(),
    scope~,
  )
  v_down.set_caret(3)
  v_down.set_marked_text("ime", 0, 3)
  ignore(
    v_down.compute_and_sync(
      @layout.AvailableSpace::definite(320.0),
      @layout.AvailableSpace::definite(80.0),
      measurer,
    ),
  )
  let shaped_down = layout
    .committed_frame(v_down.layout_text())
    .unwrap()
    .shaped_text_id()
  assert_eq(
    v_down.apply_external_text("SingleLineReplacement", 99L),
    @editor.ExternalSyncResult::DeferredDuringComposition,
  )
  assert_false(v_down.move_down())
  assert_false(v_down.state().has_marked_text())
  assert_eq(v_down.state().committed_text(), "SingleLineReplacement")
  assert_eq(v_down.state().caret_offset(), 6)

  // 3. Direct TextEditorState::move_up_with_layout / move_down_with_layout with explicit stale shaped_id.
  let direct_up = @editor.TextEditorState::new(initial_text="Line1\nLine2")
  direct_up.set_marked_text("ime", 0, 3)
  assert_eq(
    direct_up.apply_external_text("OneLineOnly_0123456789", 99L),
    @editor.ExternalSyncResult::DeferredDuringComposition,
  )
  assert_false(direct_up.move_up_with_layout(shaped_up, measurer))
  assert_eq(direct_up.caret_offset(), 14)

  let direct_down = @editor.TextEditorState::new(initial_text="First\nSecond")
  direct_down.set_caret(3)
  direct_down.set_marked_text("ime", 0, 3)
  assert_eq(
    direct_down.apply_external_text("SingleLineReplacement", 99L),
    @editor.ExternalSyncResult::DeferredDuringComposition,
  )
  assert_false(direct_down.move_down_with_layout(shaped_down, measurer))
  assert_eq(direct_down.caret_offset(), 6)

  scope.dispose()
  assert_true(v_up.diagnostics().is_clean())
  assert_true(v_down.diagnostics().is_clean())
  cleanup_full_stack(rt, layout, scene, router, measurer)
}

///|
test "DEF-09c regression: external buffer replacement during active drag releases stale capture and blocks stale Move/Up" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let scope = rt.create_scope()

  let view = @editor.TextEditorView::new(
    rt,
    layout,
    scene,
    router,
    measurer,
    state=@editor.TextEditorState::new(initial_text="Alpha Beta Gamma"),
    style=@editor.EditorViewStyle::new(
      box_style=@layout.flex_column().with_size(
        @layout.px(320.0),
        @layout.px(40.0),
      ),
    ),
    scene_parent=scene.root(),
    scope~,
  )
  ignore(
    view.compute_and_sync(
      @layout.AvailableSpace::definite(320.0),
      @layout.AvailableSpace::definite(40.0),
      measurer,
    ),
  )
  ignore(scene.flush_frame(viewport=@locus.Rect::new(0.0, 0.0, 400.0, 200.0)))

  // Branch 1: view.set_text mid-drag releases capture immediately.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(
        @locus.Vec2::new(5.0, 10.0),
        pointer_id=1,
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  assert_true(view.is_dragging())
  assert_eq(router.captured_node(1), Some(view.scene_root()))
  view.set_text("ReplacedBySetText")
  assert_false(view.is_dragging())
  assert_eq(router.captured_node(1), None)
  let sel_after_set = view.state().selection()
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(
        @locus.Vec2::new(80.0, 10.0),
        pointer_id=1,
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::up(
        @locus.Vec2::new(80.0, 10.0),
        pointer_id=1,
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  assert_eq(view.state().selection(), sel_after_set)

  // Re-layout and test Branch 2: view.apply_external_text (Applied) mid-drag releases capture immediately.
  ignore(
    view.compute_and_sync(
      @layout.AvailableSpace::definite(320.0),
      @layout.AvailableSpace::definite(40.0),
      measurer,
    ),
  )
  ignore(scene.flush_frame(viewport=@locus.Rect::new(0.0, 0.0, 400.0, 200.0)))
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(
        @locus.Vec2::new(5.0, 10.0),
        pointer_id=2,
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  assert_true(view.is_dragging())
  let ver = view.state().edit_version()
  assert_eq(
    view.apply_external_text("ExternalSyncText", ver),
    @editor.ExternalSyncResult::Applied,
  )
  assert_false(view.is_dragging())
  assert_eq(router.captured_node(2), None)
  let sel_after_ext = view.state().selection()
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(
        @locus.Vec2::new(100.0, 10.0),
        pointer_id=2,
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  assert_eq(view.state().selection(), sel_after_ext)

  // Branch 3: Direct state().set_text bypass mid-drag is caught on next Move/Up without corrupting selection.
  ignore(
    view.compute_and_sync(
      @layout.AvailableSpace::definite(320.0),
      @layout.AvailableSpace::definite(40.0),
      measurer,
    ),
  )
  ignore(scene.flush_frame(viewport=@locus.Rect::new(0.0, 0.0, 400.0, 200.0)))
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(
        @locus.Vec2::new(5.0, 10.0),
        pointer_id=3,
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  assert_true(view.is_dragging())
  view.state().set_text("DirectStateBypass")
  let sel_after_direct = view.state().selection()
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(
        @locus.Vec2::new(60.0, 10.0),
        pointer_id=3,
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  assert_false(view.is_dragging())
  assert_eq(router.captured_node(3), None)
  assert_eq(view.state().selection(), sel_after_direct)

  scope.dispose()
  assert_true(view.diagnostics().is_clean())
  cleanup_full_stack(rt, layout, scene, router, measurer)
}

///|
test "DEF-10 regression (Scheme A): non-Left Down & foreign pointer do not interrupt Left drag; same-pointer non-Left Up preserves selection and syncs capture end" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let scope = rt.create_scope()

  let view = @editor.TextEditorView::new(
    rt,
    layout,
    scene,
    router,
    measurer,
    state=@editor.TextEditorState::new(initial_text="Hello World Dragging"),
    style=@editor.EditorViewStyle::new(
      box_style=@layout.flex_column().with_size(
        @layout.px(320.0),
        @layout.px(40.0),
      ),
    ),
    scene_parent=scene.root(),
    scope~,
  )
  ignore(
    view.compute_and_sync(
      @layout.AvailableSpace::definite(320.0),
      @layout.AvailableSpace::definite(40.0),
      measurer,
    ),
  )
  ignore(scene.flush_frame(viewport=@locus.Rect::new(0.0, 0.0, 400.0, 200.0)))

  // Start Left-button drag on pointer_id=1 to build non-empty selection S.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(
        @locus.Vec2::new(1.0, 10.0),
        pointer_id=1,
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(
        @locus.Vec2::new(45.0, 10.0),
        pointer_id=1,
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  assert_true(view.is_dragging())
  assert_eq(router.captured_node(1), Some(view.scene_root()))
  let sel_s = view.state().selection()
  assert_false(sel_s.is_collapsed())

  // Branch (a): Same-pid non-Left Down (Right & Middle) must NOT interrupt capture or selection.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(
        @locus.Vec2::new(200.0, 10.0),
        pointer_id=1,
        button=@locus.MouseButton::Right,
      ),
    ),
  )
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(
        @locus.Vec2::new(-50.0, 10.0),
        pointer_id=1,
        button=@locus.MouseButton::Middle,
      ),
    ),
  )
  assert_true(view.is_dragging())
  assert_eq(router.captured_node(1), Some(view.scene_root()))
  assert_eq(view.state().selection(), sel_s)

  // Branch (b): Different pointer_id (pid2=2) non-Left Down and arbitrary Up (Left/Right/Middle)
  // must NOT interrupt pointer_id=1 capture or selection.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(
        @locus.Vec2::new(180.0, 10.0),
        pointer_id=2,
        button=@locus.MouseButton::Right,
      ),
    ),
  )
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::up(
        @locus.Vec2::new(180.0, 10.0),
        pointer_id=2,
        button=@locus.MouseButton::Right,
      ),
    ),
  )
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::up(
        @locus.Vec2::new(180.0, 10.0),
        pointer_id=2,
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  assert_true(view.is_dragging())
  assert_eq(router.captured_node(1), Some(view.scene_root()))
  assert_eq(view.state().selection(), sel_s)

  // Continue cross-boundary Left Move on pid=1 and finish with matching Left Up.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(
        @locus.Vec2::new(500.0, 10.0),
        pointer_id=1,
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  assert_eq(view.state().selection().focus, view.state().utf16_len())
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::up(
        @locus.Vec2::new(500.0, 10.0),
        pointer_id=1,
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  assert_false(view.is_dragging())
  assert_eq(router.captured_node(1), None)

  // Branch (c-1): Same-pid Right Up at a different world coord must NOT corrupt selection S,
  // and must sync is_dragging() == false with upstream router.captured_node(pid) == None.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(
        @locus.Vec2::new(1.0, 10.0),
        pointer_id=1,
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(
        @locus.Vec2::new(45.0, 10.0),
        pointer_id=1,
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  let sel_before_right_up = view.state().selection()
  assert_false(sel_before_right_up.is_collapsed())
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::up(
        @locus.Vec2::new(260.0, 10.0),
        pointer_id=1,
        button=@locus.MouseButton::Right,
      ),
    ),
  )
  assert_eq(view.state().selection(), sel_before_right_up)
  assert_false(view.is_dragging())
  assert_eq(router.captured_node(1), None)
  // Subsequent plain Move and Left Up without new Left Down must NOT alter selection.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(200.0, 10.0), pointer_id=1),
    ),
  )
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::up(
        @locus.Vec2::new(200.0, 10.0),
        pointer_id=1,
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  assert_eq(view.state().selection(), sel_before_right_up)

  // Branch (c-2): Same-pid Middle Up at negative world coord also preserves selection & syncs state.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(
        @locus.Vec2::new(1.0, 10.0),
        pointer_id=1,
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(
        @locus.Vec2::new(60.0, 10.0),
        pointer_id=1,
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  let sel_before_mid_up = view.state().selection()
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::up(
        @locus.Vec2::new(-80.0, 10.0),
        pointer_id=1,
        button=@locus.MouseButton::Middle,
      ),
    ),
  )
  assert_eq(view.state().selection(), sel_before_mid_up)
  assert_false(view.is_dragging())
  assert_eq(router.captured_node(1), None)
  assert_eq(router.diagnostics().active_captures, 0)

  scope.dispose()
  assert_true(view.diagnostics().is_clean())
  cleanup_full_stack(rt, layout, scene, router, measurer)
}

///|
test "M-03: double-click word selection, triple-click line selection, and anchor-preserving multi-click drag" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let scope = rt.create_scope()

  // Lines:
  // 0: "hello, 世界! foo_123" [0..18), \n at 18
  // 1: "second line here"    [19..35), \n at 35
  // 2: ""                    [36..36), \n at 36
  // 3: "last"                [37..41)
  let text = "hello, 世界! foo_123\nsecond line here\n\nlast"
  let view = @editor.TextEditorView::new(
    rt,
    layout,
    scene,
    router,
    measurer,
    state=@editor.TextEditorState::new(initial_text=text),
    style=@editor.EditorViewStyle::new(
      box_style=@layout.flex_column()
        .with_size(@layout.px(400.0), @layout.px(160.0))
        .with_padding(@layout.edges_uniform(10.0)),
    ),
    scene_parent=scene.root(),
    scope~,
  )
  ignore(
    view.compute_and_sync(
      @layout.AvailableSpace::definite(400.0),
      @layout.AvailableSpace::definite(160.0),
      measurer,
    ),
  )
  ignore(scene.flush_frame(viewport=@locus.Rect::new(0.0, 0.0, 800.0, 600.0)))

  // Helper to click the right-half (trailing affinity) of character at `offset`.
  let char_right_half = (off : Int32) => {
    let r0 = view.ime_candidate_world_rect(offset=off).unwrap()
    let next = @editor.next_cluster_boundary(text, off)
    let r1 = view.ime_candidate_world_rect(offset=next).unwrap()
    @locus.Vec2::new(
      r0.min_x() + (r1.min_x() - r0.min_x()) * 0.75,
      r0.min_y() + r0.height() * 0.5,
    )
  }

  // 1. Double-click right half of 'o' in "hello" (offset 4, trailing affinity -> must still select "hello", NOT ","!).
  let pos_o = char_right_half(4)
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(
        pos_o,
        pointer_id=1,
        button=@locus.MouseButton::Left,
        click_count=2,
      ),
    ),
  )
  assert_eq(view.state().selected_text(), "hello")
  // Releasing mouse at the same point must NOT collapse word selection!
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::up(
        pos_o,
        pointer_id=1,
        button=@locus.MouseButton::Left,
        click_count=2,
      ),
    ),
  )
  assert_eq(view.state().selected_text(), "hello")
  assert_false(view.is_dragging())

  // 2. Double-click on CJK word "世界" (offset 7) selects entire "世界".
  let pos_cjk = char_right_half(7)
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(
        pos_cjk,
        pointer_id=1,
        button=@locus.MouseButton::Left,
        click_count=2,
      ),
    ),
  )
  assert_eq(view.state().selected_text(), "世界")
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::up(
        pos_cjk,
        pointer_id=1,
        button=@locus.MouseButton::Left,
        click_count=2,
      ),
    ),
  )
  assert_eq(view.state().selected_text(), "世界")

  // 3. Double-click on punctuation "," (offset 5) selects ",".
  let pos_comma = char_right_half(5)
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(
        pos_comma,
        pointer_id=1,
        button=@locus.MouseButton::Left,
        click_count=2,
      ),
    ),
  )
  assert_eq(view.state().selected_text(), ",")
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::up(
        pos_comma,
        pointer_id=1,
        button=@locus.MouseButton::Left,
        click_count=2,
      ),
    ),
  )
  assert_eq(view.state().selected_text(), ",")

  // 4. Double-click on "foo_123" (offset 13) then drag backward to "世界" and forward to "second".
  let pos_foo = char_right_half(13)
  let pos_second = char_right_half(21)
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(
        pos_foo,
        pointer_id=1,
        button=@locus.MouseButton::Left,
        click_count=2,
      ),
    ),
  )
  assert_eq(view.state().selected_text(), "foo_123")
  // Drag backward onto "世界" -> anchor word "foo_123" stays intact!
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(
        pos_cjk,
        pointer_id=1,
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  assert_eq(view.state().selected_text(), "世界! foo_123")
  assert_true(view.state().selection().is_backward())
  // Drag forward past anchor word onto "second" -> anchor word "foo_123" stays intact!
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(
        pos_second,
        pointer_id=1,
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  assert_eq(view.state().selected_text(), "foo_123\nsecond")
  assert_false(view.state().selection().is_backward())
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::up(
        pos_second,
        pointer_id=1,
        button=@locus.MouseButton::Left,
        click_count=2,
      ),
    ),
  )
  assert_eq(view.state().selected_text(), "foo_123\nsecond")

  // 5. Triple-click (click_count == 3) on line 1 selects full line "second line here",
  //    and dragging up to line 0 / down to line 3 expands by whole lines without collapsing line 1.
  let pos_line1 = char_right_half(25)
  let pos_line0 = char_right_half(1)
  let pos_line3 = char_right_half(38)
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(
        pos_line1,
        pointer_id=1,
        button=@locus.MouseButton::Left,
        click_count=3,
      ),
    ),
  )
  assert_eq(view.state().selected_text(), "second line here")
  // Drag up to line 0.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(
        pos_line0,
        pointer_id=1,
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  assert_eq(
    view.state().selected_text(),
    "hello, 世界! foo_123\nsecond line here",
  )
  // Drag down to line 3 ("last").
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(
        pos_line3,
        pointer_id=1,
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  assert_eq(view.state().selected_text(), "second line here\n\nlast")
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::up(
        pos_line3,
        pointer_id=1,
        button=@locus.MouseButton::Left,
        click_count=3,
      ),
    ),
  )
  assert_eq(view.state().selected_text(), "second line here\n\nlast")

  // 6. Double-click on empty line 2 selects empty range at line 2 start (offset 36).
  let empty_line_rect = view.ime_candidate_world_rect(offset=36).unwrap()
  let pos_empty_line = @locus.Vec2::new(
    empty_line_rect.min_x() + 2.0,
    empty_line_rect.min_y() + empty_line_rect.height() * 0.5,
  )
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(
        pos_empty_line,
        pointer_id=1,
        button=@locus.MouseButton::Left,
        click_count=2,
      ),
    ),
  )
  assert_eq(view.state().selection(), @editor.TextSelection::caret(36))
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::up(
        pos_empty_line,
        pointer_id=1,
        button=@locus.MouseButton::Left,
        click_count=2,
      ),
    ),
  )

  scope.dispose()
  assert_true(view.diagnostics().is_clean())
  cleanup_full_stack(rt, layout, scene, router, measurer)
}

///|
test "M-03: single-line horizontal and multi-line vertical internal scrolling follow caret inside clip box without breaking 4K blink or hit/IME alignment" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let scope = rt.create_scope()
  let viewport_4k = @locus.Rect::new(0.0, 0.0, 3840.0, 2160.0)

  // 1. Pre-layout zero-area guard (R-03): clip remains None before first layout.
  let container = scene.create_node(
    rect=@locus.Rect::new(30.0, 20.0, 600.0, 300.0),
  )
  assert_true(scene.append_child(scene.root(), container))

  let single = @editor.TextEditorView::new(
    rt,
    layout,
    scene,
    router,
    measurer,
    state=@editor.TextEditorState::new(
      initial_text="0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ",
      config=@editor.EditorConfig::new(single_line=true),
    ),
    style=@editor.EditorViewStyle::new(
      box_style=@layout.flex_column()
        .with_size(@layout.px(140.0), @layout.px(32.0))
        .with_padding(@layout.edges_xy(6.0, 4.0)),
      text_style=@layout.TextStyle::new(font_size=16.0),
      caret_width=2.0,
    ),
    scene_parent=container,
    scope~,
  )
  single.sync_visuals()
  assert_eq(
    scene.visual(single.scene_root()).unwrap().clip(),
    @locus.ClipShape::none(),
  )
  assert_eq(single.scroll_offset(), @locus.Vec2::zero())

  // After layout: single-line must stay NoWrap (1 line), enable clip (0,0,140,32),
  // and scroll horizontally so caret at EOF sits inside [30+6, 30+134].
  ignore(
    single.compute_and_sync(
      @layout.AvailableSpace::definite(140.0),
      @layout.AvailableSpace::definite(32.0),
      measurer,
    ),
  )
  assert_eq(
    scene.visual(single.scene_root()).unwrap().clip(),
    @locus.ClipShape::rect(@locus.Rect::new(0.0, 0.0, 140.0, 32.0)),
  )
  assert_true(single.scroll_x() > 250.0)
  assert_near(single.scroll_y(), 0.0)
  let end_local_caret = layout
    .caret_rect(single.layout_text(), single.state().caret_offset(), measurer)
    .unwrap()
  assert_near(end_local_caret.y(), 0.0) // NoWrap: never wrapped to a 2nd line!
  let caret_w = single.caret_world_rect().unwrap()
  let ime_w = single.ime_candidate_world_rect().unwrap()
  assert_eq(caret_w, ime_w)
  assert_true(caret_w.min_x() >= 36.0 - 0.001)
  assert_true(caret_w.min_x() + 2.0 <= 164.0 + 0.001)

  // Render frame must emit PushClipRect + DrawTextRun (text not falsely culled when scrolled!).
  let frame_h = @locus.render_frame(scene, viewport=viewport_4k)
  let mut saw_clip = false
  let mut saw_text = false
  for op in frame_h.ops() {
    match op {
      @locus.RenderOp::PushClipRect(r) =>
        if (r.width() - 140.0).abs() < 0.5 && (r.height() - 32.0).abs() < 0.5 {
          saw_clip = true
        }
      @locus.RenderOp::DrawTextRun(shaped_text~, ..) =>
        if shaped_text.is_valid() {
          saw_text = true
        }
      _ => ()
    }
  }
  assert_true(saw_clip)
  assert_true(saw_text)

  // Hit-testing at the scrolled caret world position must resolve back to EOF (62).
  let hit_end = single
    .hit_test_world_point(
      @locus.Vec2::new(
        caret_w.min_x() - 1.0,
        caret_w.min_y() + caret_w.height() * 0.5,
      ),
    )
    .unwrap()
  assert_eq(hit_end.utf16_offset(), 62)

  // 4K caret blink while scrolled must emit 0 layout patches, 0 text measures,
  // unchanged scroll_x, and single micro-damage rect < 1000 px^2!
  let scrolled_sx = single.scroll_x()
  for cycle = 0; cycle < 4; cycle = cycle + 1 {
    let expected = cycle % 2 == 1
    assert_eq(single.toggle_caret_blink(), expected)
    let step_l = layout.compute_incremental(
      single.layout_box(),
      @layout.AvailableSpace::definite(140.0),
      @layout.AvailableSpace::definite(32.0),
      measurer,
    )
    assert_eq(step_l.patches.length(), 0)
    assert_eq(step_l.stats.text_measure_calls, 0)
    assert_near(single.scroll_x(), scrolled_sx)
    let blink_frame = @locus.render_frame(scene, viewport=viewport_4k)
    assert_eq(blink_frame.damage_rects().length(), 1)
    let r = blink_frame.damage_rects()[0]
    assert_true(r.width() * r.height() > 0.0 && r.width() * r.height() < 1000.0)
  }

  // Moving to doc start scrolls back to x=0; moving to doc end scrolls back right;
  // clearing text re-clamps scroll_x back to 0.
  assert_true(single.move_doc_start())
  assert_near(single.scroll_x(), 0.0)
  assert_near(single.caret_world_rect().unwrap().min_x(), 36.0)
  assert_true(single.move_doc_end())
  assert_near(single.scroll_x(), scrolled_sx)
  single.select_all()
  assert_true(single.delete_backward())
  ignore(
    single.compute_and_sync(
      @layout.AvailableSpace::definite(140.0),
      @layout.AvailableSpace::definite(32.0),
      measurer,
    ),
  )
  assert_near(single.scroll_x(), 0.0)

  // 2. Multi-line vertical internal scrolling following caret.
  let multi_lines = "Line 00\nLine 01\nLine 02\nLine 03\nLine 04\nLine 05\nLine 06\nLine 07\nLine 08\nLine 09\nLine 10\nLine 11"
  let multi = @editor.TextEditorView::new(
    rt,
    layout,
    scene,
    router,
    measurer,
    state=@editor.TextEditorState::new(initial_text=multi_lines),
    style=@editor.EditorViewStyle::new(
      box_style=@layout.flex_column()
        .with_size(@layout.px(200.0), @layout.px(64.0))
        .with_padding(@layout.edges_xy(8.0, 6.0)),
      text_style=@layout.TextStyle::new(font_size=16.0),
      caret_width=2.0,
    ),
    scene_parent=container,
    scope~,
  )
  ignore(
    multi.compute_and_sync(
      @layout.AvailableSpace::definite(200.0),
      @layout.AvailableSpace::definite(64.0),
      measurer,
    ),
  )
  assert_eq(
    scene.visual(multi.scene_root()).unwrap().clip(),
    @locus.ClipShape::rect(@locus.Rect::new(0.0, 0.0, 200.0, 64.0)),
  )
  assert_true(multi.scroll_y() > 100.0)
  assert_near(multi.scroll_x(), 0.0)
  let m_caret_w = multi.caret_world_rect().unwrap()
  // Visible vertical content window in world coords: [20 + 6, 20 + 58] = [26, 78].
  assert_true(m_caret_w.min_y() >= 26.0 - 0.001)
  assert_true(m_caret_w.max_y() <= 78.0 + 0.001)

  // Render frame emits DrawTextRun even when vertically scrolled to bottom line.
  let frame_v = @locus.render_frame(scene, viewport=viewport_4k)
  let mut saw_v_text = false
  for op in frame_v.ops() {
    match op {
      @locus.RenderOp::DrawTextRun(shaped_text~, ..) =>
        if shaped_text.is_valid() {
          saw_v_text = true
        }
      _ => ()
    }
  }
  assert_true(saw_v_text)

  // Hit-test at visible bottom line world coordinates hits line 11.
  let hit_last = multi
    .hit_test_world_point(
      @locus.Vec2::new(
        m_caret_w.min_x() - 2.0,
        m_caret_w.min_y() + m_caret_w.height() * 0.5,
      ),
    )
    .unwrap()
  assert_true(hit_last.utf16_offset() >= multi_lines.length() - 7)

  // Move to doc start -> scroll_y returns to 0.0; stepping down keeps caret in view.
  assert_true(multi.move_doc_start())
  assert_near(multi.scroll_y(), 0.0)
  assert_near(multi.caret_world_rect().unwrap().min_y(), 26.0)
  for _step = 0; _step < 6; _step = _step + 1 {
    assert_true(multi.move_down())
    let cw = multi.caret_world_rect().unwrap()
    assert_true(cw.min_y() >= 26.0 - 0.001)
    assert_true(cw.max_y() <= 78.0 + 0.001)
  }
  assert_true(multi.scroll_y() > 0.0)

  scope.dispose()
  assert_true(scene.remove_node(container))
  assert_true(single.diagnostics().is_clean())
  assert_true(multi.diagnostics().is_clean())
  cleanup_full_stack(rt, layout, scene, router, measurer)
}

///|
test "REQ-09: multiline TextEditorView wheel scrolling, boundary propagation, manual-scroll preservation, and single-line horizontal wheel" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let scope = rt.create_scope()

  let outer = scene.create_node(
    visual=@locus.NodeVisual::from_box(
      @locus.BoxVisual::solid(@locus.Color::white()),
    ),
    rect=@locus.Rect::new(0.0, 0.0, 300.0, 200.0),
  )
  ignore(scene.append_child(scene.root(), outer))
  let outer_wheel_count : Ref[Int32] = Ref(0)
  ignore(
    router.on(
      outer,
      @locus.PointerEventKind::Wheel,
      _ctx => outer_wheel_count.val = outer_wheel_count.val + 1,
      scope~,
    ),
  )

  let multi_lines = "Line 00\nLine 01\nLine 02\nLine 03\nLine 04\nLine 05\nLine 06\nLine 07\nLine 08\nLine 09\nLine 10\nLine 11"
  let multi = @editor.TextEditorView::new(
    rt,
    layout,
    scene,
    router,
    measurer,
    state=@editor.TextEditorState::new(initial_text=multi_lines),
    style=@editor.EditorViewStyle::new(
      box_style=@layout.flex_column()
        .with_size(@layout.px(200.0), @layout.px(64.0))
        .with_padding(@layout.edges_xy(8.0, 6.0)),
      text_style=@layout.TextStyle::new(font_size=16.0),
      caret_width=2.0,
    ),
    scene_parent=outer,
    scope~,
  )
  ignore(
    multi.compute_and_sync(
      @layout.AvailableSpace::definite(200.0),
      @layout.AvailableSpace::definite(64.0),
      measurer,
    ),
  )
  // Start at top so scroll_y == 0.0.
  assert_true(multi.move_doc_start())
  assert_near(multi.scroll_y(), 0.0)
  ignore(scene.flush_frame())

  // Wheel up at top boundary: cannot scroll further, so must bubble to outer.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::wheel(@locus.Vec2::new(40.0, 20.0), 0.0, -30.0),
    ),
  )
  assert_near(multi.scroll_y(), 0.0)
  assert_eq(outer_wheel_count.val, 1)

  // Wheel down: scrolls vertically and stops propagation.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::wheel(@locus.Vec2::new(40.0, 20.0), 0.0, 36.0),
    ),
  )
  assert_near(multi.scroll_y(), 36.0)
  assert_eq(outer_wheel_count.val, 1)

  // Unrelated sync_visuals() must preserve manual wheel scroll (not snap back to caret).
  multi.sync_visuals()
  assert_near(multi.scroll_y(), 36.0)

  // Wheel far past bottom: clamps to max_sy and consumes once.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::wheel(@locus.Vec2::new(40.0, 20.0), 0.0, 5000.0),
    ),
  )
  let max_sy = multi.scroll_y()
  assert_true(max_sy > 100.0)
  assert_eq(outer_wheel_count.val, 1)

  // Another wheel down at bottom boundary must bubble to outer without moving.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::wheel(@locus.Vec2::new(40.0, 20.0), 0.0, 40.0),
    ),
  )
  assert_near(multi.scroll_y(), max_sy)
  assert_eq(outer_wheel_count.val, 2)

  // State mutation (typing/caret move) resumes caret-follow scrolling back to top.
  assert_true(multi.move_right())
  assert_near(multi.scroll_y(), 0.0)

  // Single-line editor: vertical wheel never scrolls and always bubbles; horizontal wheel scrolls when overflowing.
  let single = @editor.TextEditorView::new(
    rt,
    layout,
    scene,
    router,
    measurer,
    state=@editor.TextEditorState::new(
      initial_text="0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz",
      config=@editor.EditorConfig::new(single_line=true),
    ),
    style=@editor.EditorViewStyle::new(
      box_style=@layout.flex_column()
        .with_size(@layout.px(100.0), @layout.px(32.0))
        .with_padding(@layout.edges_xy(4.0, 4.0)),
      text_style=@layout.TextStyle::new(font_size=16.0),
      caret_width=2.0,
    ),
    scene_parent=outer,
    scope~,
  )
  ignore(
    single.compute_and_sync(
      @layout.AvailableSpace::definite(100.0),
      @layout.AvailableSpace::definite(32.0),
      measurer,
    ),
  )
  ignore(
    scene.set_rect(
      single.scene_root(),
      @locus.Rect::new(0.0, 100.0, 100.0, 32.0),
    ),
  )
  assert_true(single.move_doc_start())
  assert_near(single.scroll_x(), 0.0)
  assert_near(single.scroll_y(), 0.0)
  ignore(scene.flush_frame())

  // Vertical wheel over single-line editor bubbles to outer.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::wheel(@locus.Vec2::new(20.0, 110.0), 0.0, 50.0),
    ),
  )
  assert_near(single.scroll_y(), 0.0)
  assert_eq(outer_wheel_count.val, 3)

  // Horizontal wheel over overflowing single-line editor scrolls horizontally and stops propagation.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::wheel(@locus.Vec2::new(20.0, 110.0), 40.0, 0.0),
    ),
  )
  assert_near(single.scroll_x(), 40.0)
  assert_eq(outer_wheel_count.val, 3)

  scope.dispose()
  assert_true(scene.remove_node(outer))
  assert_true(multi.diagnostics().is_clean())
  assert_true(single.diagnostics().is_clean())
  cleanup_full_stack(rt, layout, scene, router, measurer)
}

///|
test "REQ-09: TextEditorView delete_to_line_start and move_page_up/move_page_down with Shift selection and Undo/Redo" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let scope = rt.create_scope()

  // 1. delete_to_line_start behavior + undo/redo + selection deletion + line-start no-op.
  let ed = @editor.TextEditorView::new(
    rt,
    layout,
    scene,
    router,
    measurer,
    state=@editor.TextEditorState::new(initial_text="alpha\nbeta gamma\ndelta"),
    scope~,
  )
  // Place caret right after "beta " (offset 6 + 5 = 11).
  ed.set_caret(11)
  assert_true(ed.delete_to_line_start())
  assert_eq(ed.state().committed_text(), "alpha\ngamma\ndelta")
  assert_eq(ed.state().caret_offset(), 6)
  // Already at column 0 of line 2 -> no-op (must NOT delete preceding '\n').
  assert_false(ed.delete_to_line_start())
  assert_eq(ed.state().committed_text(), "alpha\ngamma\ndelta")
  // Undo restores exact text and caret.
  assert_true(ed.undo())
  assert_eq(ed.state().committed_text(), "alpha\nbeta gamma\ndelta")
  assert_eq(ed.state().caret_offset(), 11)
  assert_true(ed.redo())
  assert_eq(ed.state().committed_text(), "alpha\ngamma\ndelta")
  // Non-empty selection -> deletes selection atomically.
  ed.set_selection(2, 9)
  assert_true(ed.delete_to_line_start())
  assert_eq(ed.state().committed_text(), "alma\ndelta")
  assert_true(ed.undo())
  assert_eq(ed.state().committed_text(), "alpha\ngamma\ndelta")

  // 2. move_page_up / move_page_down with layout viewport height & scroll sync.
  let buf = StringBuilder()
  for i = 0; i < 24; i = i + 1 {
    if i > 0 {
      buf.write_string("\n")
    }
    buf.write_string("Row ")
    if i < 10 {
      buf.write_string("0")
    }
    buf.write_string(i.to_string())
  }
  let page_ed = @editor.TextEditorView::new(
    rt,
    layout,
    scene,
    router,
    measurer,
    state=@editor.TextEditorState::new(initial_text=buf.to_string()),
    style=@editor.EditorViewStyle::new(
      box_style=@layout.flex_column()
        .with_size(@layout.px(200.0), @layout.px(80.0))
        .with_padding(@layout.edges_xy(4.0, 4.0)),
      text_style=@layout.TextStyle::new(font_size=16.0),
      caret_width=2.0,
    ),
    scope~,
  )
  ignore(
    page_ed.compute_and_sync(
      @layout.AvailableSpace::definite(200.0),
      @layout.AvailableSpace::definite(80.0),
      measurer,
    ),
  )
  assert_true(page_ed.move_doc_start())
  assert_eq(page_ed.state().caret_offset(), 0)
  assert_false(page_ed.move_page_up())

  // PageDown steps multiple lines (more than 1 line = 7 chars) and scrolls down.
  assert_true(page_ed.move_page_down())
  let after_pd1 = page_ed.state().caret_offset()
  assert_true(after_pd1 >= 21) // at least 3 lines ("Row 00\n" = 7 chars each)
  assert_true(page_ed.scroll_y() > 0.0)

  // Shift+PageDown extends selection across another page.
  assert_true(page_ed.move_page_down(extend_selection=true))
  let sel_pd = page_ed.state().selected_range()
  assert_eq(sel_pd.start, after_pd1)
  assert_true(sel_pd.end >= after_pd1 + 21)

  // Shift+PageUp shrinks/reverses selection cleanly.
  assert_true(page_ed.move_page_up(extend_selection=true))
  assert_eq(page_ed.state().selection().anchor, after_pd1)
  assert_eq(page_ed.state().selection().focus, after_pd1)

  // PageUp returns to document top and scrolls back to 0.
  assert_true(page_ed.move_page_up())
  assert_eq(page_ed.state().caret_offset(), 0)
  assert_near(page_ed.scroll_y(), 0.0)

  // Move to doc end -> PageDown returns false.
  assert_true(page_ed.move_doc_end())
  assert_false(page_ed.move_page_down())

  scope.dispose()
  assert_true(ed.diagnostics().is_clean())
  assert_true(page_ed.diagnostics().is_clean())
  cleanup_full_stack(rt, layout, scene, router, measurer)
}

///|
test "REQ-01 (F-01): TextEditorState and TextEditorView delete_to_line_end with multiline, CRLF, UTF-16 clusters, selection, IME and atomic undo/redo" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let scope = rt.create_scope()

  // 1. State-level: empty buffer, single-line, CRLF, UTF-16 surrogate pair, IME composition + deferred external sync.
  let empty_st = @editor.TextEditorState::new(initial_text="")
  assert_false(empty_st.delete_to_line_end())
  assert_eq(empty_st.committed_text(), "")

  let crlf_st = @editor.TextEditorState::new(initial_text="hi😀!\r\nsecond\r\n")
  // Caret right after "hi" (offset 2): deletes "😀!" up to '\r', never touching "\r\n".
  crlf_st.set_caret(2)
  assert_true(crlf_st.delete_to_line_end())
  assert_eq(crlf_st.committed_text(), "hi\r\nsecond\r\n")
  assert_eq(crlf_st.caret_offset(), 2)
  // Already at logical line end before '\r\n' -> returns false (must NOT delete newline).
  assert_false(crlf_st.delete_to_line_end())
  assert_eq(crlf_st.committed_text(), "hi\r\nsecond\r\n")
  // Single-step atomic undo & redo restore exact UTF-16 text and caret.
  assert_true(crlf_st.undo())
  assert_eq(crlf_st.committed_text(), "hi😀!\r\nsecond\r\n")
  assert_eq(crlf_st.caret_offset(), 2)
  assert_true(crlf_st.redo())
  assert_eq(crlf_st.committed_text(), "hi\r\nsecond\r\n")
  assert_eq(crlf_st.caret_offset(), 2)

  // IME composition active WITHOUT deferred external sync: finalizes composition, then deletes to line end.
  let ime_st = @editor.TextEditorState::new(initial_text="abc tail")
  ime_st.set_caret(3)
  ime_st.set_marked_text("XY", 2, 2)
  assert_true(ime_st.has_marked_text())
  assert_true(ime_st.delete_to_line_end())
  assert_false(ime_st.has_marked_text())
  assert_eq(ime_st.committed_text(), "abcXY")
  assert_eq(ime_st.caret_offset(), 5)

  // IME composition active WITH deferred authoritative external sync: finalize_composition_for_edit returns true -> delete_to_line_end returns false and lands external buffer.
  let ime_sync_st = @editor.TextEditorState::new(initial_text="old tail")
  ime_sync_st.set_caret(3)
  ime_sync_st.set_marked_text("Z", 1, 1)
  assert_eq(
    ime_sync_st.apply_external_text(
      "authoritative",
      ime_sync_st.edit_version() + 1L,
    ),
    @editor.ExternalSyncResult::DeferredDuringComposition,
  )
  assert_false(ime_sync_st.delete_to_line_end())
  assert_false(ime_sync_st.has_marked_text())
  assert_eq(ime_sync_st.committed_text(), "authoritative")

  // 2. View-level: multiline delete_to_line_end, line-end no-op, selection deletion, undo/redo, and disposed view safety.
  let ed = @editor.TextEditorView::new(
    rt,
    layout,
    scene,
    router,
    measurer,
    state=@editor.TextEditorState::new(initial_text="alpha\nbeta gamma\ndelta"),
    scope~,
  )
  // Place caret right after "beta " (offset 6 + 5 = 11).
  ed.set_caret(11)
  assert_true(ed.delete_to_line_end())
  assert_eq(ed.state().committed_text(), "alpha\nbeta \ndelta")
  assert_eq(ed.state().caret_offset(), 11)
  // Collapsed at end of line 2 -> no-op, must NOT delete '\n'.
  assert_false(ed.delete_to_line_end())
  assert_eq(ed.state().committed_text(), "alpha\nbeta \ndelta")
  // Single-step atomic undo & redo.
  assert_true(ed.undo())
  assert_eq(ed.state().committed_text(), "alpha\nbeta gamma\ndelta")
  assert_eq(ed.state().caret_offset(), 11)
  assert_true(ed.redo())
  assert_eq(ed.state().committed_text(), "alpha\nbeta \ndelta")
  // Non-empty selection (including backward selection anchor > focus) -> deletes selection atomically.
  ed.set_selection(9, 2)
  assert_true(ed.delete_to_line_end())
  assert_eq(ed.state().committed_text(), "ala \ndelta")
  assert_eq(ed.state().caret_offset(), 2)
  assert_true(ed.undo())
  assert_eq(ed.state().committed_text(), "alpha\nbeta \ndelta")
  assert_eq(ed.state().selection().anchor, 9)
  assert_eq(ed.state().selection().focus, 2)

  // Move to EOF on last line -> no-op.
  ed.set_caret(ed.state().committed_text().length())
  assert_false(ed.delete_to_line_end())

  scope.dispose()
  // Disposed view safely returns false.
  assert_false(ed.delete_to_line_end())
  assert_true(ed.diagnostics().is_clean())
  cleanup_full_stack(rt, layout, scene, router, measurer)
}

///|
priv struct CountingTextQuery {
  inner : @layout.VirtualTextMeasurer
  mut caret_rect_calls : Int32
  mut selection_rects_calls : Int32
  mut hit_test_calls : Int32
}

///|
fn CountingTextQuery::new(
  inner : @layout.VirtualTextMeasurer,
) -> CountingTextQuery {
  { inner, caret_rect_calls: 0, selection_rects_calls: 0, hit_test_calls: 0 }
}

///|
fn CountingTextQuery::reset(self : CountingTextQuery) -> Unit {
  self.caret_rect_calls = 0
  self.selection_rects_calls = 0
  self.hit_test_calls = 0
}

///|
impl @layout.TextLayoutQuery for CountingTextQuery with caret_rect(
  self,
  id,
  offset,
) {
  self.caret_rect_calls = self.caret_rect_calls + 1
  @layout.TextLayoutQuery::caret_rect(self.inner, id, offset)
}

///|
impl @layout.TextLayoutQuery for CountingTextQuery with selection_rects(
  self,
  id,
  start,
  end,
) {
  self.selection_rects_calls = self.selection_rects_calls + 1
  @layout.TextLayoutQuery::selection_rects(self.inner, id, start, end)
}

///|
impl @layout.TextLayoutQuery for CountingTextQuery with hit_test_point(
  self,
  id,
  point,
) {
  self.hit_test_calls = self.hit_test_calls + 1
  @layout.TextLayoutQuery::hit_test_point(self.inner, id, point)
}

///|
priv struct UnreadyTextQuery {}

///|
impl @layout.TextLayoutQuery for UnreadyTextQuery with caret_rect(
  _self,
  _id,
  _offset,
) {
  None
}

///|
impl @layout.TextLayoutQuery for UnreadyTextQuery with selection_rects(
  _self,
  _id,
  _start,
  _end,
) {
  []
}

///|
impl @layout.TextLayoutQuery for UnreadyTextQuery with hit_test_point(
  _self,
  _id,
  _point,
) {
  None
}

///|
test "REQ-01 (R-01 / M-01.1): TextEditorView dual custom signals lifecycle across detached, scoped, rejected, and repeated dispose" {
  // 1. Detached lifecycle: allocates 2 custom signals, dispose() returns active_custom_signals to 0.
  {
    let rt = @delta.Runtime::new()
    let layout = @layout.LayoutEngine::new(rt)
    let scene = @locus.scene_graph(rt)
    let router = @locus.pointer_router(rt)
    let measurer = @layout.VirtualTextMeasurer::new()
    assert_eq(rt.diagnostics().active_custom_signals, 0)
    let ed = @editor.TextEditorView::new(
      rt,
      layout,
      scene,
      router,
      measurer,
      state=@editor.TextEditorState::new(initial_text="detached"),
      scene_parent=scene.root(),
    )
    assert_true(ed.is_valid())
    assert_eq(rt.diagnostics().active_custom_signals, 2)
    ed.dispose()
    ed.dispose() // idempotent repeated dispose
    assert_eq(rt.diagnostics().active_custom_signals, 0)
    assert_eq(ed.committed_text(), "detached")
    assert_eq(ed.display_text(), "detached")
    assert_false(ed.needs_visual_sync())
    ed.mark_visuals_dirty()
    assert_false(ed.needs_visual_sync())
    assert_true(ed.diagnostics().is_clean())
    cleanup_full_stack(rt, layout, scene, router, measurer)
  }

  // 2. Scoped lifecycle: scope.dispose() AND early ed.dispose() + scope.dispose().
  {
    let rt = @delta.Runtime::new()
    let layout = @layout.LayoutEngine::new(rt)
    let scene = @locus.scene_graph(rt)
    let router = @locus.pointer_router(rt)
    let measurer = @layout.VirtualTextMeasurer::new()
    let s1 = rt.create_scope()
    let ed1 = @editor.TextEditorView::new(
      rt,
      layout,
      scene,
      router,
      measurer,
      scene_parent=scene.root(),
      scope=s1,
    )
    assert_eq(rt.diagnostics().active_custom_signals, 2)
    s1.dispose()
    assert_eq(rt.diagnostics().active_custom_signals, 0)
    assert_true(ed1.diagnostics().is_clean())

    let s2 = rt.create_scope()
    let ed2 = @editor.TextEditorView::new(
      rt,
      layout,
      scene,
      router,
      measurer,
      scene_parent=scene.root(),
      scope=s2,
    )
    assert_eq(rt.diagnostics().active_custom_signals, 2)
    ed2.dispose()
    assert_eq(rt.diagnostics().active_custom_signals, 0)
    s2.dispose()
    assert_eq(rt.diagnostics().active_custom_signals, 0)
    assert_true(ed2.diagnostics().is_clean())
    cleanup_full_stack(rt, layout, scene, router, measurer)
  }

  // 3. Rejected lifecycle: dead scope, foreign-runtime scope, and DISPOSING scope allocate 0 signals.
  {
    let rt = @delta.Runtime::new()
    let foreign_rt = @delta.Runtime::new()
    let layout = @layout.LayoutEngine::new(rt)
    let scene = @locus.scene_graph(rt)
    let router = @locus.pointer_router(rt)
    let measurer = @layout.VirtualTextMeasurer::new()

    let dead_scope = rt.create_scope()
    dead_scope.dispose()
    let r_dead = @editor.TextEditorView::new(
      rt,
      layout,
      scene,
      router,
      measurer,
      scope=dead_scope,
    )
    assert_false(r_dead.is_valid())
    assert_false(r_dead.needs_visual_sync())
    assert_eq(rt.diagnostics().active_custom_signals, 0)

    let foreign_scope = foreign_rt.create_scope()
    let r_foreign = @editor.TextEditorView::new(
      rt,
      layout,
      scene,
      router,
      measurer,
      scope=foreign_scope,
    )
    assert_false(r_foreign.is_valid())
    assert_eq(rt.diagnostics().active_custom_signals, 0)
    foreign_scope.dispose()

    let disposing_scope = rt.create_scope()
    let mut rejected_invalid = false
    let mut rejected_zero_sigs = false
    disposing_scope.on_cleanup(() => {
      let r_disp = @editor.TextEditorView::new(
        rt,
        layout,
        scene,
        router,
        measurer,
        scope=disposing_scope,
      )
      rejected_invalid = !r_disp.is_valid()
      rejected_zero_sigs = rt.diagnostics().active_custom_signals == 0
    })
    disposing_scope.dispose()
    assert_true(rejected_invalid)
    assert_true(rejected_zero_sigs)
    assert_eq(rt.diagnostics().active_custom_signals, 0)
    assert_true(foreign_rt.diagnostics().is_clean())
    cleanup_full_stack(rt, layout, scene, router, measurer)
  }
}

///|
test "REQ-01 (M-01.1): TextEditorView committed_text/display_text reactive notifications, IME isolation, and internal_text_change_seqs" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let scope = rt.create_scope()

  let ed = @editor.TextEditorView::new(
    rt,
    layout,
    scene,
    router,
    measurer,
    state=@editor.TextEditorState::new(initial_text="hello"),
    style=@editor.EditorViewStyle::new(
      box_style=@layout.flex_column().with_size(
        @layout.px(240.0),
        @layout.px(40.0),
      ),
      blur_policy=@editor.BlurPolicy::CommitComposition,
    ),
    scene_parent=scene.root(),
    scope~,
  )
  ignore(
    ed.compute_and_sync(
      @layout.AvailableSpace::definite(240.0),
      @layout.AvailableSpace::definite(40.0),
      measurer,
    ),
  )

  let committed_log : Array[String] = []
  let display_log : Array[String] = []
  let mut both_runs : Int32 = 0
  scope.with_scope(() => {
    ignore(@delta.autorun(rt, () => committed_log.push(ed.committed_text())))
    ignore(@delta.autorun(rt, () => display_log.push(ed.display_text())))
    ignore(
      @delta.autorun(rt, () => {
        ignore(ed.committed_text())
        ignore(ed.display_text())
        both_runs = both_runs + 1
      }),
    )
  })
  assert_eq(committed_log, ["hello"])
  assert_eq(display_log, ["hello"])
  assert_eq(both_runs, 1)

  // Non-text visual/selection operations must produce ZERO notifications.
  ignore(ed.toggle_caret_blink())
  ignore(ed.set_caret_visible(true))
  ignore(ed.move_left())
  ignore(ed.move_right())
  ed.set_caret(2)
  ed.set_selection(1, 4)
  ed.select_all()
  assert_eq(committed_log.length(), 1)
  assert_eq(display_log.length(), 1)
  assert_eq(both_runs, 1)

  // Pointer drag selection without composition must produce ZERO notifications.
  ignore(scene.flush_frame(viewport=@locus.Rect::new(0.0, 0.0, 240.0, 40.0)))
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(
        @locus.Vec2::new(8.0, 10.0),
        pointer_id=1,
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(
        @locus.Vec2::new(28.0, 10.0),
        pointer_id=1,
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::up(
        @locus.Vec2::new(28.0, 10.0),
        pointer_id=1,
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  assert_eq(committed_log.length(), 1)
  assert_eq(display_log.length(), 1)
  assert_eq(ed.internal_text_change_seqs(), (0L, 0L))

  // Atomic edit notifies both signals once (effect reading both runs once via batch).
  ed.set_caret(5)
  assert_true(ed.insert_text("!"))
  assert_eq(committed_log, ["hello", "hello!"])
  assert_eq(display_log, ["hello", "hello!"])
  assert_eq(both_runs, 2)

  // IME composition: display_text notifies, committed_text MUST NOT notify until commit!
  ed.set_marked_text("ni", 0, 2)
  assert_eq(committed_log, ["hello", "hello!"])
  assert_eq(display_log, ["hello", "hello!", "hello!ni"])
  assert_eq(both_runs, 3)

  // Sub-selection move with identical marked text -> 0 notifications.
  ed.set_marked_text("ni", 0, 1)
  assert_eq(committed_log.length(), 2)
  assert_eq(display_log.length(), 3)

  // Update composition -> display_text notifies, committed_text still 0.
  ed.update_composition("nihao", 5)
  assert_eq(committed_log.length(), 2)
  assert_eq(display_log, ["hello", "hello!", "hello!ni", "hello!nihao"])

  // Cancel composition -> committed_text unchanged (0 notify), display_text reverts (1 notify).
  assert_true(ed.cancel_composition())
  assert_eq(committed_log.length(), 2)
  assert_eq(display_log, [
    "hello",
    "hello!",
    "hello!ni",
    "hello!nihao",
    "hello!",
  ])

  // Unmark composition -> committed_text notifies, display_text already equal (0 notify).
  ed.set_marked_text("ok", 0, 2)
  assert_eq(display_log.length(), 6)
  assert_eq(committed_log.length(), 2)
  assert_true(ed.unmark_text())
  assert_eq(committed_log, ["hello", "hello!", "hello!ok"])
  assert_eq(display_log.length(), 6)

  // Programmatic external writes notify signals on actual change, NEVER increment internal_text_change_seqs.
  assert_eq(
    ed.apply_external_text("hello!ok", ed.state().edit_version()),
    @editor.ExternalSyncResult::NoChange,
  )
  assert_eq(committed_log.length(), 3)
  assert_eq(
    ed.apply_external_text("ext", ed.state().edit_version()),
    @editor.ExternalSyncResult::Applied,
  )
  assert_eq(committed_log, ["hello", "hello!", "hello!ok", "ext"])
  assert_eq(display_log[display_log.length() - 1], "ext")
  assert_eq(ed.internal_text_change_seqs(), (0L, 0L))

  // Blur with CommitComposition (no deferred external sync): increments internal_user_committed_seq.
  ed.set_focused(true)
  ed.set_marked_text("X", 0, 1)
  let seq_before_blur_commit = ed.internal_text_change_seqs()
  ed.set_focused(false)
  assert_eq(ed.committed_text(), "extX")
  assert_eq(committed_log[committed_log.length() - 1], "extX")
  assert_eq(
    ed.internal_text_change_seqs(),
    (seq_before_blur_commit.0 + 1L, seq_before_blur_commit.1),
  )

  // Blur with CommitComposition + higher-version deferred external sync:
  // signals notify, internal_text_change_seqs MUST NOT increment!
  ed.set_focused(true)
  ed.set_marked_text("Y", 0, 1)
  assert_eq(
    ed.apply_external_text("auth-blur", ed.state().edit_version() + 1L),
    @editor.ExternalSyncResult::DeferredDuringComposition,
  )
  let seq_before_ext_blur = ed.internal_text_change_seqs()
  ed.set_focused(false)
  assert_eq(ed.committed_text(), "auth-blur")
  assert_eq(committed_log[committed_log.length() - 1], "auth-blur")
  assert_eq(display_log[display_log.length() - 1], "auth-blur")
  assert_eq(ed.internal_text_change_seqs(), seq_before_ext_blur)

  // Pointer-down composition finalization (normal user click commit):
  // increments internal_user_committed_seq and notifies committed_text_sig.
  ed.set_focused(true)
  ignore(ed.move_doc_end())
  ignore(
    ed.compute_and_sync(
      @layout.AvailableSpace::definite(240.0),
      @layout.AvailableSpace::definite(40.0),
      measurer,
    ),
  )
  ignore(scene.flush_frame(viewport=@locus.Rect::new(0.0, 0.0, 240.0, 40.0)))
  ed.set_marked_text("Z", 0, 1)
  let seq_before_click_commit = ed.internal_text_change_seqs()
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(
        @locus.Vec2::new(6.0, 10.0),
        pointer_id=2,
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::up(
        @locus.Vec2::new(6.0, 10.0),
        pointer_id=2,
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  assert_eq(ed.committed_text(), "auth-blurZ")
  assert_eq(committed_log[committed_log.length() - 1], "auth-blurZ")
  assert_eq(
    ed.internal_text_change_seqs(),
    (seq_before_click_commit.0 + 1L, seq_before_click_commit.1),
  )

  // Pointer-down composition finalization with higher-version deferred external sync:
  // signals notify, internal_text_change_seqs MUST NOT increment, no drag capture!
  ed.set_marked_text("W", 0, 1)
  assert_eq(
    ed.apply_external_text("auth-click", ed.state().edit_version() + 1L),
    @editor.ExternalSyncResult::DeferredDuringComposition,
  )
  let seq_before_ext_click = ed.internal_text_change_seqs()
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(
        @locus.Vec2::new(6.0, 10.0),
        pointer_id=3,
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  assert_eq(ed.committed_text(), "auth-click")
  assert_eq(committed_log[committed_log.length() - 1], "auth-click")
  assert_eq(display_log[display_log.length() - 1], "auth-click")
  assert_eq(ed.internal_text_change_seqs(), seq_before_ext_click)
  assert_false(ed.is_dragging())

  // Programmatic set_text: same text -> 0 notifications; different text -> notifies both, 0 internal seq increment.
  let c_before_set = committed_log.length()
  let d_before_set = display_log.length()
  let seq_before_set = ed.internal_text_change_seqs()
  ed.set_text("auth-click")
  assert_eq(committed_log.length(), c_before_set)
  assert_eq(display_log.length(), d_before_set)
  ed.set_text("reset-text")
  assert_eq(committed_log.length(), c_before_set + 1)
  assert_eq(display_log.length(), d_before_set + 1)
  assert_eq(ed.internal_text_change_seqs(), seq_before_set)

  // Blur with CancelComposition: display_text_seq increments; deferred external override does NOT increment.
  let ed_cancel = @editor.TextEditorView::new(
    rt,
    layout,
    scene,
    router,
    measurer,
    state=@editor.TextEditorState::new(initial_text="base"),
    style=@editor.EditorViewStyle::new(
      box_style=@layout.flex_column().with_size(
        @layout.px(240.0),
        @layout.px(40.0),
      ),
      blur_policy=@editor.BlurPolicy::CancelComposition,
    ),
    scene_parent=scene.root(),
    scope~,
  )
  ed_cancel.set_marked_text("tmp", 0, 3)
  ed_cancel.set_focused(false)
  assert_eq(ed_cancel.committed_text(), "base")
  assert_eq(ed_cancel.display_text(), "base")
  assert_eq(ed_cancel.internal_text_change_seqs(), (0L, 1L))

  ed_cancel.set_focused(true)
  ed_cancel.set_marked_text("tmp2", 0, 4)
  assert_eq(
    ed_cancel.apply_external_text("ext-cancel", ed_cancel.state().edit_version()),
    @editor.ExternalSyncResult::DeferredDuringComposition,
  )
  ed_cancel.set_focused(false)
  assert_eq(ed_cancel.committed_text(), "ext-cancel")
  assert_eq(ed_cancel.display_text(), "ext-cancel")
  assert_eq(ed_cancel.internal_text_change_seqs(), (0L, 1L))

  scope.dispose()
  assert_eq(rt.diagnostics().active_custom_signals, 0)
  assert_true(ed.diagnostics().is_clean())
  assert_true(ed_cancel.diagnostics().is_clean())
  cleanup_full_stack(rt, layout, scene, router, measurer)
}

///|
test "REQ-03 (R-02 / M-01.1): TextEditorView cohesive visuals_dirty skips premature TextLayoutQuery calls while dirty and clears on clean query" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let counting_q = CountingTextQuery::new(measurer)
  let unready_q : UnreadyTextQuery = UnreadyTextQuery::{  }
  let scope = rt.create_scope()

  let ed = @editor.TextEditorView::new(
    rt,
    layout,
    scene,
    router,
    counting_q,
    state=@editor.TextEditorState::new(initial_text="Alpha"),
    style=@editor.EditorViewStyle::new(
      box_style=@layout.flex_column().with_size(
        @layout.px(240.0),
        @layout.px(40.0),
      ),
    ),
    scene_parent=scene.root(),
    scope~,
  )

  // 1. Before initial layout compute: visuals_dirty is true and ALL mutations execute ZERO TextLayoutQuery calls.
  assert_true(ed.needs_visual_sync())
  assert_true(ed.insert_text(" Beta"))
  ed.set_selection(0, 5)
  ed.set_marked_text("ni", 0, 2)
  ed.set_style(
    @editor.EditorViewStyle::new(
      box_style=@layout.flex_column().with_size(
        @layout.px(260.0),
        @layout.px(44.0),
      ),
      caret_width=2.0,
    ),
  )
  assert_eq(counting_q.caret_rect_calls, 0)
  assert_eq(counting_q.selection_rects_calls, 0)
  assert_true(ed.needs_visual_sync())

  // 2. First compute_and_sync performs a single sync_visuals and clears visuals_dirty.
  ignore(
    ed.compute_and_sync(
      @layout.AvailableSpace::definite(260.0),
      @layout.AvailableSpace::definite(44.0),
      measurer,
    ),
  )
  assert_eq(counting_q.caret_rect_calls, 1)
  assert_false(ed.needs_visual_sync())
  assert_true(ed.visible_ime_underline_count() > 0)

  // 3. Caret blink toggles perform ZERO queries and NEVER re-dirty visuals_dirty.
  counting_q.reset()
  ignore(ed.toggle_caret_blink())
  ignore(ed.set_caret_visible(true))
  assert_eq(counting_q.caret_rect_calls, 0)
  assert_eq(counting_q.selection_rects_calls, 0)
  assert_false(ed.needs_visual_sync())

  // 4. Text mutation dirties layout_text -> ZERO premature queries, hides stale IME underlines immediately, keeps visuals_dirty=true.
  counting_q.reset()
  assert_true(ed.commit_composition(text="OK"))
  assert_eq(counting_q.caret_rect_calls, 0)
  assert_eq(counting_q.selection_rects_calls, 0)
  assert_eq(ed.visible_ime_underline_count(), 0)
  assert_eq(ed.visible_selection_rect_count(), 0)
  assert_true(ed.needs_visual_sync())

  // Layout compute + single sync_visuals updates visuals and clears visuals_dirty.
  let res1 = layout.compute_incremental(
    ed.layout_box(),
    @layout.AvailableSpace::definite(260.0),
    @layout.AvailableSpace::definite(44.0),
    measurer,
  )
  ignore(@editor.apply_layout_patches(layout, scene, res1.patches))
  ed.sync_visuals()
  assert_eq(counting_q.caret_rect_calls, 1)
  assert_false(ed.needs_visual_sync())

  // 5. Same-frame A -> B -> A edit: ZERO premature queries during edits, visuals_dirty stays true even if layout emits 0 patches.
  counting_q.reset()
  assert_true(ed.insert_text("X"))
  assert_true(ed.delete_backward())
  assert_eq(counting_q.caret_rect_calls, 0)
  assert_eq(counting_q.selection_rects_calls, 0)
  assert_true(ed.needs_visual_sync())
  let res_aba = layout.compute_incremental(
    ed.layout_box(),
    @layout.AvailableSpace::definite(260.0),
    @layout.AvailableSpace::definite(44.0),
    measurer,
  )
  ignore(@editor.apply_layout_patches(layout, scene, res_aba.patches))
  assert_true(ed.needs_visual_sync())
  ed.sync_visuals()
  assert_eq(counting_q.caret_rect_calls, 1)
  assert_false(ed.needs_visual_sync())

  // 6. Clean-layout caret/selection/color-only style mutations sync immediately and leave visuals_dirty=false.
  counting_q.reset()
  ed.set_caret(2)
  assert_eq(counting_q.caret_rect_calls, 1)
  assert_false(ed.needs_visual_sync())
  ed.select_all()
  assert_true(ed.visible_selection_rect_count() > 0)
  assert_false(ed.needs_visual_sync())
  ed.set_style(
    @editor.EditorViewStyle::new(
      box_style=@layout.flex_column().with_size(
        @layout.px(260.0),
        @layout.px(44.0),
      ),
      caret_color=@locus.Color::from_rgba8(255, 0, 0, 255),
    ),
  )
  assert_false(ed.needs_visual_sync())

  // 7. Style change that dirties text_style skips premature query and keeps visuals_dirty=true.
  counting_q.reset()
  ed.set_style(
    @editor.EditorViewStyle::new(
      box_style=@layout.flex_column().with_size(
        @layout.px(260.0),
        @layout.px(44.0),
      ),
      text_style=@layout.TextStyle::default().with_font_size(20.0),
    ),
  )
  assert_eq(counting_q.caret_rect_calls, 0)
  assert_eq(counting_q.selection_rects_calls, 0)
  assert_true(ed.needs_visual_sync())
  ignore(
    ed.compute_and_sync(
      @layout.AvailableSpace::definite(260.0),
      @layout.AvailableSpace::definite(44.0),
      measurer,
    ),
  )
  assert_false(ed.needs_visual_sync())

  // 8. mark_visuals_dirty() + UnreadyTextQuery on non-empty text keeps visuals_dirty=true until real query succeeds.
  ed.mark_visuals_dirty()
  assert_true(ed.needs_visual_sync())
  ed.sync_visuals(query=unready_q)
  assert_true(ed.needs_visual_sync())
  ed.sync_visuals(query=counting_q)
  assert_false(ed.needs_visual_sync())

  // 9. Pointer drag interrupted by dirty layout (stale drag move/up/cancel) executes ZERO premature sync_visuals queries.
  ignore(scene.flush_frame(viewport=@locus.Rect::new(0.0, 0.0, 260.0, 44.0)))
  let dbg_res = router.dispatch(
    scene,
    @locus.PointerInput::down(
      @locus.Vec2::new(8.0, 10.0),
      pointer_id=7,
      button=@locus.MouseButton::Left,
    ),
  )
  assert_eq(dbg_res.target(), Some(ed.scene_root()))
  assert_true(ed.is_dragging())
  counting_q.reset()
  ed.set_text("MutatedDuringDrag")
  assert_eq(counting_q.caret_rect_calls, 0)
  assert_eq(counting_q.selection_rects_calls, 0)
  assert_true(ed.needs_visual_sync())
  // Start another drag after clean layout, then dirty layout via external sync and dispatch Move -> stale exit has 0 queries.
  ignore(
    ed.compute_and_sync(
      @layout.AvailableSpace::definite(260.0),
      @layout.AvailableSpace::definite(44.0),
      measurer,
    ),
  )
  ignore(scene.flush_frame(viewport=@locus.Rect::new(0.0, 0.0, 260.0, 44.0)))
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(
        @locus.Vec2::new(8.0, 10.0),
        pointer_id=8,
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  assert_true(ed.is_dragging())
  counting_q.reset()
  assert_true(ed.insert_text("!"))
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(
        @locus.Vec2::new(30.0, 10.0),
        pointer_id=8,
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  assert_false(ed.is_dragging())
  assert_eq(counting_q.caret_rect_calls, 0)
  assert_eq(counting_q.selection_rects_calls, 0)
  assert_true(ed.needs_visual_sync())

  // Cancel while layout is dirty: 0 premature queries, keeps visuals_dirty=true.
  ignore(
    ed.compute_and_sync(
      @layout.AvailableSpace::definite(260.0),
      @layout.AvailableSpace::definite(44.0),
      measurer,
    ),
  )
  ignore(scene.flush_frame(viewport=@locus.Rect::new(0.0, 0.0, 260.0, 44.0)))
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(
        @locus.Vec2::new(8.0, 10.0),
        pointer_id=9,
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  assert_true(ed.is_dragging())
  counting_q.reset()
  assert_true(ed.insert_text("?"))
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::cancel(pointer_id=9),
    ),
  )
  assert_false(ed.is_dragging())
  assert_eq(counting_q.caret_rect_calls, 0)
  assert_eq(counting_q.selection_rects_calls, 0)
  assert_true(ed.needs_visual_sync())

  // 10. Empty text on clean layout clears visuals_dirty even when caret_rect query returns None.
  let ed_empty = @editor.TextEditorView::new(
    rt,
    layout,
    scene,
    router,
    unready_q,
    state=@editor.TextEditorState::new(initial_text=""),
    style=@editor.EditorViewStyle::new(
      box_style=@layout.flex_column().with_size(
        @layout.px(120.0),
        @layout.px(32.0),
      ),
    ),
    scene_parent=scene.root(),
    scope~,
  )
  ignore(
    ed_empty.compute_and_sync(
      @layout.AvailableSpace::definite(120.0),
      @layout.AvailableSpace::definite(32.0),
      measurer,
      query=unready_q,
    ),
  )
  assert_false(ed_empty.needs_visual_sync())

  scope.dispose()
  assert_true(ed.diagnostics().is_clean())
  assert_true(ed_empty.diagnostics().is_clean())
  cleanup_full_stack(rt, layout, scene, router, measurer)
}

///|
test "M-02.3: TextEditorView dispose_owner_scope enables bidirectional idempotent scope teardown" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let root_scope = rt.create_scope()

  // Case 1: dispose_owner_scope=true -> view.dispose() disposes its linked owner scope.
  let ed_scope_1 = rt.try_create_child_scope(owner=root_scope).unwrap()
  let cleanup_1 = Ref(0)
  ed_scope_1.on_cleanup(() => cleanup_1.val = cleanup_1.val + 1)
  let v1 = @editor.TextEditorView::new(
    rt,
    layout,
    scene,
    router,
    measurer,
    state=@editor.TextEditorState::new(initial_text="one"),
    scene_parent=scene.root(),
    scope=ed_scope_1,
    dispose_owner_scope=true,
  )
  assert_true(v1.is_alive())
  assert_true(ed_scope_1.is_alive())
  v1.dispose()
  assert_false(v1.is_alive())
  assert_false(ed_scope_1.is_alive())
  assert_eq(cleanup_1.val, 1)
  assert_true(v1.diagnostics().is_clean())
  // Repeated disposal in either direction is strictly idempotent.
  v1.dispose()
  ed_scope_1.dispose()
  assert_eq(cleanup_1.val, 1)

  // Case 2: dispose_owner_scope=true -> owner scope dispose tears down view cleanly.
  let ed_scope_2 = rt.try_create_child_scope(owner=root_scope).unwrap()
  let cleanup_2 = Ref(0)
  ed_scope_2.on_cleanup(() => cleanup_2.val = cleanup_2.val + 1)
  let v2 = @editor.TextEditorView::new(
    rt,
    layout,
    scene,
    router,
    measurer,
    state=@editor.TextEditorState::new(initial_text="two"),
    scene_parent=scene.root(),
    scope=ed_scope_2,
    dispose_owner_scope=true,
  )
  ed_scope_2.dispose()
  assert_false(v2.is_alive())
  assert_false(ed_scope_2.is_alive())
  assert_eq(cleanup_2.val, 1)
  assert_true(v2.diagnostics().is_clean())
  v2.dispose()
  ed_scope_2.dispose()
  assert_eq(cleanup_2.val, 1)

  // Case 3: default dispose_owner_scope=false preserves parent scope on view.dispose().
  let shared_scope = rt.try_create_child_scope(owner=root_scope).unwrap()
  let shared_cleanup = Ref(0)
  shared_scope.on_cleanup(() => shared_cleanup.val = shared_cleanup.val + 1)
  let v3 = @editor.TextEditorView::new(
    rt,
    layout,
    scene,
    router,
    measurer,
    state=@editor.TextEditorState::new(initial_text="three"),
    scene_parent=scene.root(),
    scope=shared_scope,
  )
  v3.dispose()
  assert_false(v3.is_alive())
  assert_true(shared_scope.is_alive())
  assert_eq(shared_cleanup.val, 0)
  assert_true(v3.diagnostics().is_clean())

  root_scope.dispose()
  assert_eq(shared_cleanup.val, 1)
  cleanup_full_stack(rt, layout, scene, router, measurer)
}
