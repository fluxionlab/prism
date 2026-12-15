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
  assert_eq(router.diagnostics().active_listeners, 4)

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
      @locus.PointerInput::move_to(
        @locus.Vec2::new(200.0, 10.0),
        pointer_id=1,
      ),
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
