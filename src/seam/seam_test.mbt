///|
test "layout_shaped_text_to_locus enforces 1..2147483647 handle bounds" {
  let zero = @seam.layout_shaped_text_to_locus(@layout.ShapedTextId::none())
  assert_true(zero.is_none())
  assert_false(zero.is_valid())

  let min_valid = @seam.layout_shaped_text_to_locus(
    @layout.ShapedTextId::from_u64(1UL),
  )
  assert_true(min_valid.is_valid())
  assert_eq(min_valid, @locus.ShapedTextId::from_raw(1))

  let mid = @seam.layout_shaped_text_to_locus(
    @layout.ShapedTextId::from_u64(42UL),
  )
  assert_eq(mid, @locus.ShapedTextId::from_raw(42))

  let max_valid = @seam.layout_shaped_text_to_locus(
    @layout.ShapedTextId::from_u64(2147483647UL),
  )
  assert_true(max_valid.is_valid())
  assert_eq(max_valid, @locus.ShapedTextId::from_raw(2147483647))

  let overflow = @seam.layout_shaped_text_to_locus(
    @layout.ShapedTextId::from_u64(2147483648UL),
  )
  assert_true(overflow.is_none())
  assert_false(overflow.is_valid())

  let max_u64 = @seam.layout_shaped_text_to_locus(
    @layout.ShapedTextId::from_u64(0xFFFF_FFFF_FFFF_FFFFUL),
  )
  assert_true(max_u64.is_none())
}

///|
test "hide_scene_node_and_clear_text hides live node, retires shaped text, and tolerates missing nodes" {
  let rt = @delta.Runtime::new()
  let scene = @locus.SceneGraph::new(rt)
  let root = scene.root()
  let node = scene.create_node(
    visual=@locus.NodeVisual::from_text_run(
      @locus.TextRunVisual::new(@locus.Color::black()),
    ),
  )
  assert_true(scene.append_child(root, node))
  assert_true(scene.set_shaped_text(node, @locus.ShapedTextId::from_raw(7)))
  assert_eq(scene.visible(node), Some(true))
  assert_eq(scene.shaped_text(node), Some(@locus.ShapedTextId::from_raw(7)))

  assert_true(@seam.hide_scene_node_and_clear_text(scene, node))
  assert_eq(scene.visible(node), Some(false))
  assert_eq(scene.shaped_text(node), Some(@locus.ShapedTextId::none()))
  assert_eq(
    scene.drain_retired_shaped_texts(),
    [@locus.ShapedTextId::from_raw(7)],
  )

  // Calling again on a removed node or invalid id returns false safely.
  assert_true(scene.remove_node(node))
  assert_false(@seam.hide_scene_node_and_clear_text(scene, node))
  assert_false(
    @seam.hide_scene_node_and_clear_text(
      scene,
      @locus.SceneNodeId::from_u64(0UL),
    ),
  )

  scene.dispose()
  ignore(scene.drain_retired_shaped_texts())
  assert_true(scene.diagnostics().is_strictly_clean())
}

///|
test "apply_layout_patches handles Upsert bounds, untagged/stale skips, and on_shaped_text_applied" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.SceneGraph::new(rt)
  let root = scene.root()

  let n_valid = scene.create_node(
    visual=@locus.NodeVisual::from_text_run(
      @locus.TextRunVisual::new(@locus.Color::black()),
    ),
    visible=false,
  )
  let n_max = scene.create_node(
    visual=@locus.NodeVisual::from_text_run(
      @locus.TextRunVisual::new(@locus.Color::black()),
    ),
  )
  let n_zero = scene.create_node(
    visual=@locus.NodeVisual::from_text_run(
      @locus.TextRunVisual::new(@locus.Color::black()),
    ),
  )
  let n_overflow = scene.create_node(
    visual=@locus.NodeVisual::from_text_run(
      @locus.TextRunVisual::new(@locus.Color::black()),
    ),
  )
  let n_stale = scene.create_node()
  assert_true(scene.append_child(root, n_valid))
  assert_true(scene.append_child(root, n_max))
  assert_true(scene.append_child(root, n_zero))
  assert_true(scene.append_child(root, n_overflow))
  assert_true(scene.append_child(root, n_stale))
  assert_true(scene.remove_node(n_stale))

  let l_dummy = layout.create_node()
  let patches : Array[@layout.LayoutPatch] = [
    // Untagged patch must be skipped.
    @layout.LayoutPatch::Upsert(
      node_id=l_dummy,
      user_tag=0UL,
      frame=@layout.LayoutFrame::new(
        rect=@layout.Rect::new(1.0, 2.0, 3.0, 4.0),
        shaped_text_id=@layout.ShapedTextId::from_u64(55UL),
      ),
    ),
    // Stale/removed scene node must be skipped without invoking callback.
    @layout.LayoutPatch::Upsert(
      node_id=l_dummy,
      user_tag=n_stale.to_u64(),
      frame=@layout.LayoutFrame::new(
        rect=@layout.Rect::new(0.0, 0.0, 10.0, 10.0),
        shaped_text_id=@layout.ShapedTextId::from_u64(66UL),
      ),
    ),
    // Valid ShapedTextId + restores visibility + applies geometry/baseline.
    @layout.LayoutPatch::Upsert(
      node_id=l_dummy,
      user_tag=n_valid.to_u64(),
      frame=@layout.LayoutFrame::new(
        rect=@layout.Rect::new(10.0, 20.0, 120.0, 32.0),
        content_size=@layout.Size::new(115.0, 28.0),
        first_baseline=Some(22.0),
        shaped_text_id=@layout.ShapedTextId::from_u64(99UL),
      ),
    ),
    // Max valid 31-bit ShapedTextId.
    @layout.LayoutPatch::Upsert(
      node_id=l_dummy,
      user_tag=n_max.to_u64(),
      frame=@layout.LayoutFrame::new(
        rect=@layout.Rect::new(0.0, 0.0, 50.0, 20.0),
        shaped_text_id=@layout.ShapedTextId::from_u64(2147483647UL),
      ),
    ),
    // Zero ShapedTextId -> none(), no callback.
    @layout.LayoutPatch::Upsert(
      node_id=l_dummy,
      user_tag=n_zero.to_u64(),
      frame=@layout.LayoutFrame::new(
        rect=@layout.Rect::new(0.0, 20.0, 50.0, 20.0),
        shaped_text_id=@layout.ShapedTextId::none(),
      ),
    ),
    // Overflow ShapedTextId (> INT32_MAX) -> none(), no callback.
    @layout.LayoutPatch::Upsert(
      node_id=l_dummy,
      user_tag=n_overflow.to_u64(),
      frame=@layout.LayoutFrame::new(
        rect=@layout.Rect::new(0.0, 40.0, 50.0, 20.0),
        shaped_text_id=@layout.ShapedTextId::from_u64(2147483648UL),
      ),
    ),
  ]

  let seen : Array[Int32] = []
  let applied = @seam.apply_layout_patches(
    layout,
    scene,
    patches,
    on_shaped_text_applied=raw_id => seen.push(raw_id),
  )
  assert_eq(applied, 4)
  assert_eq(seen, [99, 2147483647])

  assert_eq(scene.visible(n_valid), Some(true))
  assert_eq(scene.rect(n_valid), Some(@locus.Rect::new(10.0, 20.0, 120.0, 32.0)))
  assert_eq(scene.content_size(n_valid), Some(@locus.Size::new(115.0, 28.0)))
  assert_eq(scene.first_baseline(n_valid), Some(22.0))
  assert_eq(
    scene.shaped_text(n_valid),
    Some(@locus.ShapedTextId::from_raw(99)),
  )
  assert_eq(
    scene.shaped_text(n_max),
    Some(@locus.ShapedTextId::from_raw(2147483647)),
  )
  assert_eq(scene.shaped_text(n_zero), Some(@locus.ShapedTextId::none()))
  assert_eq(scene.shaped_text(n_overflow), Some(@locus.ShapedTextId::none()))

  assert_true(layout.remove_node(l_dummy))
  scene.dispose()
  ignore(scene.drain_retired_shaped_texts())
  assert_true(layout.diagnostics().is_clean())
  assert_true(scene.diagnostics().is_strictly_clean())
}

///|
test "apply_layout_patches distinguishes Display::None live Remove from destroyed node Remove and tolerates disposed scene" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.SceneGraph::new(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let s_root = scene.root()

  let s_hide = scene.create_node(
    visual=@locus.NodeVisual::from_text_run(
      @locus.TextRunVisual::new(@locus.Color::black()),
    ),
  )
  let s_destroy = scene.create_node(
    visual=@locus.NodeVisual::from_text_run(
      @locus.TextRunVisual::new(@locus.Color::black()),
    ),
  )
  assert_true(scene.append_child(s_root, s_hide))
  assert_true(scene.append_child(s_root, s_destroy))

  let l_root = layout.create_node(
    style=@layout.flex_column().with_size(@layout.px(300.0), @layout.px(200.0)),
    user_tag=s_root.to_u64(),
  )
  let l_hide = layout.create_text_node("HideMe", user_tag=s_hide.to_u64())
  let l_destroy = layout.create_text_node(
    "DestroyMe",
    user_tag=s_destroy.to_u64(),
  )
  assert_true(layout.append_child(l_root, l_hide))
  assert_true(layout.append_child(l_root, l_destroy))

  // Pass 1: mount both visible text nodes.
  let res1 = layout.compute(l_root, 300.0, 200.0, measurer)
  let applied_ids : Array[Int32] = []
  let n1 = @seam.apply_layout_patches(
    layout,
    scene,
    res1.patches,
    on_shaped_text_applied=id => applied_ids.push(id),
  )
  assert_eq(n1, 3)
  assert_eq(applied_ids.length(), 2)
  let hide_id = scene.shaped_text(s_hide).unwrap()
  let destroy_id = scene.shaped_text(s_destroy).unwrap()
  assert_true(hide_id.is_valid())
  assert_true(destroy_id.is_valid())

  // Pass 2: Display::None hides l_hide (still alive), remove_node destroys l_destroy.
  assert_true(
    layout.set_style(
      l_hide,
      @layout.block_style().with_display(@layout.Display::None),
    ),
  )
  assert_true(layout.remove_node(l_destroy))
  let res2 = layout.compute(l_root, 300.0, 200.0, measurer)
  let n2 = @seam.apply_layout_patches(layout, scene, res2.patches)
  assert_true(n2 >= 2)

  // Live Display::None node remains in scene, hidden, with cleared shaped text.
  assert_true(scene.contains(s_hide))
  assert_eq(scene.visible(s_hide), Some(false))
  assert_eq(scene.shaped_text(s_hide), Some(@locus.ShapedTextId::none()))

  // Destroyed layout node is removed from scene.
  assert_false(scene.contains(s_destroy))

  // Both previous shaped text handles were retired by scene.
  let retired = scene.drain_retired_shaped_texts()
  assert_true(retired.contains(hide_id))
  assert_true(retired.contains(destroy_id))

  // Pass 3: restore Display::Flex on l_hide -> visible again with valid shaped text.
  assert_true(layout.set_style(l_hide, @layout.block_style()))
  let res3 = layout.compute(l_root, 300.0, 200.0, measurer)
  let restored_ids : Array[Int32] = []
  let n3 = @seam.apply_layout_patches(
    layout,
    scene,
    res3.patches,
    on_shaped_text_applied=id => restored_ids.push(id),
  )
  assert_true(n3 >= 1)
  assert_eq(scene.visible(s_hide), Some(true))
  assert_true(scene.shaped_text(s_hide).unwrap().is_valid())
  assert_eq(restored_ids.length(), 1)

  // Pass 4: dispose scene before applying patches -> tolerated cleanly with 0 applied.
  scene.dispose()
  let after_dispose_ids : Array[Int32] = []
  let post_patches : Array[@layout.LayoutPatch] = [
    @layout.LayoutPatch::Upsert(
      node_id=l_hide,
      user_tag=s_hide.to_u64(),
      frame=@layout.LayoutFrame::new(
        rect=@layout.Rect::new(0.0, 0.0, 40.0, 20.0),
        shaped_text_id=@layout.ShapedTextId::from_u64(123UL),
      ),
    ),
    @layout.LayoutPatch::Remove(node_id=l_hide, user_tag=s_hide.to_u64()),
    @layout.LayoutPatch::Remove(node_id=l_destroy, user_tag=s_destroy.to_u64()),
  ]
  let n4 = @seam.apply_layout_patches(
    layout,
    scene,
    post_patches,
    on_shaped_text_applied=id => after_dispose_ids.push(id),
  )
  assert_eq(n4, 0)
  assert_eq(after_dispose_ids.length(), 0)

  // Clean up layout and verify strict zero-leak invariants.
  assert_true(layout.remove_node(l_root))
  ignore(layout.release_retired_shaped_texts(measurer))
  ignore(scene.drain_retired_shaped_texts())
  assert_true(layout.diagnostics().is_clean())
  assert_true(scene.diagnostics().is_strictly_clean())
  measurer.assert_clean()
}
