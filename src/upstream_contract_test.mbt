///|
/// Both identical rows refer to a single paragraph in the desktop host's shaped-text pool.
/// Recording a layout tree's release must leave the paragraph available to the scene graph.
priv struct SharedParagraph {
  releases : Array[UInt64]
}

///|
impl @layout.TextMeasurer for SharedParagraph with fn measure(
  _self,
  _text,
  _style,
  _width,
  _height,
) {
  @layout.TextMeasureResult::new(
    size=@layout.Size::new(12.0, 12.0),
    first_baseline=10.0,
    last_baseline=10.0,
    line_count=1,
    shaped_text_id=@layout.ShapedTextId::from_u64(42UL),
  )
}

///|
impl @layout.TextMeasurer for SharedParagraph with fn release(self, id) {
  self.releases.push(id.to_u64())
}

///|
/// Applies tagged layout patches directly onto `@locus.SceneGraph` nodes, matching
/// the unified desktop GPU retained scene pipeline.
fn apply_layout_patches_to_scene(
  tree : @layout.LayoutEngine,
  scene : @locus.SceneGraph,
  wire : Bytes,
) -> Unit raise {
  for patch in @layout.decode_patches(wire) {
    if patch.user_tag() == 0UL {
      continue
    }
    match patch {
      Upsert(user_tag~, frame~, ..) => {
        let rect = frame.rect()
        let content = frame.content_size()
        let raw = frame.shaped_text_id().to_u64()
        let target = @locus.SceneNodeId::from_u64(user_tag)
        assert_true(scene.set_visible(target, true))
        let shaped = if raw == 0UL {
          @locus.ShapedTextId::none()
        } else {
          assert_true(raw <= 2147483647UL)
          @locus.ShapedTextId::from_raw(raw.to_int())
        }
        assert_true(
          scene.apply_layout_by_user_tag(
            user_tag,
            @locus.Rect::new(rect.x(), rect.y(), rect.width(), rect.height()),
            content_size=@locus.Size::new(content.width(), content.height()),
            first_baseline=frame.first_baseline(),
            shaped_text=shaped,
          ),
        )
      }
      Remove(node_id~, user_tag~) => {
        let target = @locus.SceneNodeId::from_u64(user_tag)
        if tree.is_alive(node_id) {
          assert_true(scene.set_visible(target, false))
          assert_true(
            scene.set_shaped_text(target, @locus.ShapedTextId::none()),
          )
        } else {
          assert_true(scene.remove_node(target))
        }
      }
    }
  }
}

///|
test "wire handoff keeps a shared paragraph alive through the last scene update" {
  let rt = @delta.Runtime::new()
  let tree = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let root = tree.create_node(style=@layout.flex_column())
  let visual = @locus.NodeVisual::from_text_run(
    @locus.TextRunVisual::new(@locus.Color::black()),
  )
  let a = scene.create_node(visual~)
  let b = scene.create_node(visual~)
  assert_true(scene.append_child(scene.root(), a))
  assert_true(scene.append_child(scene.root(), b))
  let first = tree.create_text_node("x", user_tag=a.to_u64())
  let last = tree.create_text_node("x", user_tag=b.to_u64())
  assert_true(tree.set_children(root, [first, last]))
  let measurer = SharedParagraph::{ releases: [], }
  let id = @locus.ShapedTextId::from_raw(42)
  let space = @layout.AvailableSpace::definite(100.0)
  let viewport = @locus.Rect::new(0.0, 0.0, 100.0, 100.0)
  let (_, mount) = tree.compute_wire(root, space, space, measurer)
  apply_layout_patches_to_scene(tree, scene, mount)
  assert_eq(scene.shaped_text(a), Some(id))
  assert_eq(scene.shaped_text(b), Some(id))
  assert_eq(scene.diagnostics().active_shaped_texts, 1)
  ignore(@locus.render_frame_wire(scene, viewport~))

  assert_true(tree.remove_node(first))
  let (_, partial) = tree.compute_wire(root, space, space, measurer)
  apply_layout_patches_to_scene(tree, scene, partial)
  assert_eq(measurer.releases, [])
  assert_eq(scene.drain_retired_shaped_texts(), [])
  let live = @locus.decode_frame(@locus.render_frame_wire(scene, viewport~)).unwrap()
  assert_true(
    live
    .ops()
    .any(op => {
      match op {
        DrawTextRun(shaped_text~, ..) => shaped_text == id
        _ => false
      }
    }),
  )

  assert_true(tree.remove_node(last))
  let (_, finish) = tree.compute_wire(root, space, space, measurer)
  assert_eq(measurer.releases, [42UL])
  assert_eq(scene.shaped_text(b), Some(id))
  apply_layout_patches_to_scene(tree, scene, finish)
  let clear = @locus.decode_frame(@locus.render_frame_wire(scene, viewport~)).unwrap()
  assert_false(clear.has_ops())
  assert_true(clear.has_damage())
  assert_false(clear.is_noop())
  assert_eq(scene.diagnostics().active_shaped_texts, 0)
  assert_eq(scene.diagnostics().pending_retired_shaped_texts, 1)
  assert_eq(scene.drain_retired_shaped_texts(), [id])
  assert_eq(scene.drain_retired_shaped_texts(), [])
  assert_true(tree.remove_node(root))
  assert_eq(tree.release_retired_shaped_texts(measurer), 0)
  scene.dispose()
  assert_true(scene.diagnostics().is_strictly_clean())
  assert_true(tree.diagnostics().is_clean() && rt.diagnostics().is_clean())
}

///|
test "changing only the scene generation rebinds a cached layout frame" {
  let rt = @delta.Runtime::new()
  let tree = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let stale = scene.create_node()
  let root = tree.create_node(style=@layout.flex_column())
  let leaf = tree.create_text_node("x", user_tag=stale.to_u64())
  assert_true(tree.append_child(root, leaf))
  let measurer = SharedParagraph::{ releases: [], }
  let space = @layout.AvailableSpace::definite(100.0)
  let (_, mount) = tree.compute_wire(root, space, space, measurer)
  apply_layout_patches_to_scene(tree, scene, mount)
  assert_true(scene.remove_node(stale))
  let target = scene.create_node()
  assert_eq(stale.index(), target.index())
  assert_true(stale.gen() != target.gen())
  assert_false(
    scene.apply_layout_by_user_tag(stale.to_u64(), @locus.Rect::empty()),
  )
  assert_true(tree.set_user_tag(leaf, target.to_u64()))
  assert_false(tree.is_dirty(leaf))
  let (change, wire) = tree.compute_wire(root, space, space, measurer)
  assert_eq(change.stats.emitted_upserts, 1)
  assert_eq(change.stats.text_measure_calls, 0)
  apply_layout_patches_to_scene(tree, scene, wire)
  assert_eq(scene.shaped_text(target), Some(@locus.ShapedTextId::from_raw(42)))
  assert_eq(scene.drain_retired_shaped_texts(), [])
  assert_true(tree.remove_node(leaf))
  let (_, gone) = tree.compute_wire(root, space, space, measurer)
  apply_layout_patches_to_scene(tree, scene, gone)
  assert_false(scene.contains(target))
  assert_eq(scene.drain_retired_shaped_texts(), [
    @locus.ShapedTextId::from_raw(42),
  ])
  assert_eq(measurer.releases, [42UL])
  assert_true(tree.remove_node(root))
  scene.dispose()
  assert_true(scene.diagnostics().is_strictly_clean())
  assert_true(tree.diagnostics().is_clean() && rt.diagnostics().is_clean())
}

///|
test "desktop IME caret_rect maps through scrolled W_children while container frame stays in W_self" {
  let rt = @delta.Runtime::new()
  let tree = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let scroll_scene = scene.create_node(
    visual=@locus.NodeVisual::from_box(
      @locus.BoxVisual::solid(@locus.Color::white()),
    ).with_clip(@locus.ClipShape::rect(@locus.Rect::new(0.0, 0.0, 200.0, 80.0))),
  )
  let text_scene = scene.create_node(
    visual=@locus.NodeVisual::from_text_run(
      @locus.TextRunVisual::new(@locus.Color::black()),
    ),
  )
  assert_true(scene.append_child(scene.root(), scroll_scene))
  assert_true(scene.append_child(scroll_scene, text_scene))

  let scroll_layout = tree.create_node(
    style=@layout.flex_column().with_size(@layout.px(200.0), @layout.px(80.0)),
    user_tag=scroll_scene.to_u64(),
  )
  let text_layout = tree.create_text_node(
    "Hello桌面",
    user_tag=text_scene.to_u64(),
  )
  assert_true(tree.append_child(scroll_layout, text_layout))

  let space_w = @layout.AvailableSpace::definite(200.0)
  let space_h = @layout.AvailableSpace::definite(80.0)
  let (_, wire) = tree.compute_wire(scroll_layout, space_w, space_h, measurer)
  apply_layout_patches_to_scene(tree, scene, wire)
  ignore(scene.flush_frame(viewport=@locus.Rect::new(0.0, 0.0, 200.0, 80.0)))

  let local_caret = tree.caret_rect(text_layout, 5, measurer).unwrap()
  let caret_locus = @locus.Rect::new(
    local_caret.x(),
    local_caret.y(),
    local_caret.width(),
    local_caret.height(),
  )
  let unscrolled_world = scene
    .local_to_world_rect(text_scene, caret_locus)
    .unwrap()

  assert_true(
    scene.set_scroll_offset(scroll_scene, @locus.Vec2::new(0.0, 24.0)),
  )
  ignore(scene.flush_frame(viewport=@locus.Rect::new(0.0, 0.0, 200.0, 80.0)))

  let scrolled_world = scene
    .local_to_world_rect(text_scene, caret_locus)
    .unwrap()
  let container_world = scene
    .local_to_world_rect(scroll_scene, @locus.Rect::new(0.0, 0.0, 200.0, 80.0))
    .unwrap()
  assert_eq(scrolled_world.y(), unscrolled_world.y() - 24.0)
  assert_eq(container_world.y(), 0.0)

  assert_true(tree.remove_node(scroll_layout))
  ignore(tree.release_retired_shaped_texts(measurer))
  scene.dispose()
  ignore(scene.drain_retired_shaped_texts())
  measurer.assert_clean()
  assert_true(scene.diagnostics().is_strictly_clean())
  assert_true(tree.diagnostics().is_clean() && rt.diagnostics().is_clean())
}

///|
test "desktop 4K disjoint caret and status updates keep micro-damage and sync_hover tracks scroll under stationary cursor" {
  let rt = @delta.Runtime::new()
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let viewport = @locus.Rect::new(0.0, 0.0, 3840.0, 2160.0)
  let box_vis = @locus.NodeVisual::from_box(
    @locus.BoxVisual::solid(@locus.Color::black()),
  )

  let caret = scene.create_node(
    visual=box_vis,
    rect=@locus.Rect::new(16.0, 20.0, 2.0, 18.0),
  )
  let badge = scene.create_node(
    visual=box_vis,
    rect=@locus.Rect::new(3800.0, 2130.0, 16.0, 16.0),
  )
  let list_viewport = scene.create_node(
    visual=@locus.NodeVisual::from_box(
      @locus.BoxVisual::solid(@locus.Color::white()),
    ).with_clip(@locus.ClipShape::rect(@locus.Rect::new(0.0, 0.0, 200.0, 40.0))),
    rect=@locus.Rect::new(100.0, 100.0, 200.0, 40.0),
  )
  let row_a = scene.create_node(
    visual=box_vis,
    rect=@locus.Rect::new(0.0, 0.0, 200.0, 30.0),
  )
  let row_b = scene.create_node(
    visual=box_vis,
    rect=@locus.Rect::new(0.0, 30.0, 200.0, 30.0),
  )
  assert_true(scene.append_child(scene.root(), caret))
  assert_true(scene.append_child(scene.root(), badge))
  assert_true(scene.append_child(scene.root(), list_viewport))
  assert_true(scene.append_child(list_viewport, row_a))
  assert_true(scene.append_child(list_viewport, row_b))
  ignore(@locus.render_frame(scene, viewport~))

  // Simultaneous opposite-corner micro updates on a 4K desktop display must not collapse to full-screen redraw.
  assert_true(scene.set_visible(caret, false))
  assert_true(
    scene.set_visual(
      badge,
      @locus.NodeVisual::from_box(
        @locus.BoxVisual::solid(@locus.Color::white()),
      ),
    ),
  )
  let partial_frame = @locus.render_frame(scene, viewport~)
  let rects = partial_frame.damage_rects()
  assert_eq(rects.length(), 2)
  let mut total_area = 0.0
  for r in rects {
    total_area = total_area + r.width() * r.height()
  }
  assert_true(total_area < 1000.0)

  // Stationary cursor hover re-evaluation when rows scroll beneath the pointer.
  let log : Array[(String, @locus.SceneNodeId)] = []
  ignore(router.on(row_a, Enter, _ => log.push(("enter", row_a))))
  ignore(router.on(row_a, Leave, _ => log.push(("leave", row_a))))
  ignore(router.on(row_b, Enter, _ => log.push(("enter", row_b))))
  ignore(router.on(row_b, Leave, _ => log.push(("leave", row_b))))

  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(@locus.Vec2::new(150.0, 115.0)),
    ),
  )
  assert_eq(log, [("enter", row_a)])

  assert_true(
    scene.set_scroll_offset(list_viewport, @locus.Vec2::new(0.0, 30.0)),
  )
  ignore(@locus.render_frame(scene, viewport~))
  ignore(router.sync_hover(scene))
  assert_eq(log, [("enter", row_a), ("leave", row_a), ("enter", row_b)])

  ignore(router.pointer_leave_viewport(scene, 0))
  assert_true(router.remove_pointer(0))
  router.dispose()
  scene.dispose()
  assert_true(router.diagnostics().is_strictly_clean())
  assert_true(scene.diagnostics().is_strictly_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "layout, scene and input reject an owner being disposed by a common parent" {
  let rt = @delta.Runtime::new()
  let tree = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let parent = rt.create_scope()
  let owner = parent.with_scope(() => rt.create_scope())
  let sibling = parent.with_scope(() => rt.create_scope())
  let accepted : Array[Bool] = []
  sibling.on_cleanup(() => {
    accepted.push(tree.create_node(owner~).is_valid())
    accepted.push(scene.create_node(scope=owner).is_valid())
    accepted.push(scene.bind_visible(scene.root(), () => true, scope=owner))
    accepted.push(
      router.on(scene.root(), Down, _ => (), scope=owner).is_valid(),
    )
  })
  let before = rt.diagnostics().created_scopes
  parent.dispose()
  assert_eq(accepted, [false, false, false, false])
  assert_eq(rt.diagnostics().created_scopes, before)
  assert_true(rt.diagnostics().is_clean() && tree.diagnostics().is_clean())
  assert_true(
    scene.diagnostics().is_strictly_clean() &&
    router.diagnostics().is_strictly_clean(),
  )
  router.dispose()
  scene.dispose()
}

///|
test "queued list insertions attach to try_create_child_scope and A-B-A cancels pending text retirement" {
  let rt = @delta.Runtime::new()
  let tree = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let parent = rt.create_scope()
  let scheduler = @delta.QueueScheduler::new()
  let items = parent.with_scope(() => @delta.rx_list_empty(rt))
  let rows : Array[@delta.OwnerScope] = []
  parent.with_scope(() => {
    ignore(
      items.on_change(scheduler~, _ => {
        if rt.try_create_child_scope(owner=parent) is Some(row) {
          rows.push(row)
          let node = scene.create_node(scope=row)
          ignore(tree.create_node(owner=row, user_tag=node.to_u64()))
          ignore(router.on(node, Down, _ => (), scope=row))
        }
      }),
    )
  })
  for key in [1, 2] {
    items.push(key)
    scheduler.flush()
  }
  assert_eq(rows.length(), 2)
  assert_eq(tree.node_count(), 2)
  assert_eq(scene.diagnostics().active_nodes, 2)
  assert_eq(router.diagnostics().active_listeners, 2)

  // Verify A -> B -> A cancels pending retirement before drain.
  let text_holder = scene.create_node(scope=rows[1])
  let a = @locus.ShapedTextId::from_raw(1)
  let b = @locus.ShapedTextId::from_raw(2147483647)
  assert_true(scene.set_shaped_text(text_holder, a))
  assert_true(scene.set_shaped_text(text_holder, b))
  assert_eq(scene.diagnostics().pending_retired_shaped_texts, 1)
  assert_true(scene.set_shaped_text(text_holder, a))
  assert_eq(scene.drain_retired_shaped_texts(), [b])

  rows[0].dispose()
  assert_eq(tree.node_count(), 1)
  assert_eq(scene.diagnostics().active_nodes, 2)
  assert_eq(router.diagnostics().active_listeners, 1)
  items.push(3)
  parent.dispose()
  scheduler.flush()
  assert_eq(rows.length(), 2)
  assert_eq(scene.drain_retired_shaped_texts(), [a])
  assert_true(tree.diagnostics().is_clean())
  assert_true(scene.diagnostics().is_strictly_clean())
  assert_true(router.diagnostics().is_strictly_clean())
  assert_true(rt.diagnostics().is_clean())
  router.dispose()
  scene.dispose()
}

///|
test "Wave 1/2 upstream contract: ShapedTextId pool index, locus zero-copy view API, and headless integration" {
  // 1. @layout.ShapedTextId::{from_pool_index, to_pool_index, is_locus_compatible}
  //    must stay aligned with @seam.layout_shaped_text_to_locus across bounds.
  let none_id = @layout.ShapedTextId::none()
  assert_eq(none_id.to_pool_index(), None)
  assert_true(none_id.is_locus_compatible())
  assert_true(@seam.layout_shaped_text_to_locus(none_id).is_none())

  let non_pos = @layout.ShapedTextId::from_pool_index(0)
  assert_true(non_pos.is_none())
  assert_eq(
    @layout.ShapedTextId::from_pool_index(-5),
    @layout.ShapedTextId::none(),
  )

  let min_id = @layout.ShapedTextId::from_pool_index(1)
  assert_eq(min_id.to_pool_index(), Some(1))
  assert_true(min_id.is_locus_compatible())
  assert_eq(
    @seam.layout_shaped_text_to_locus(min_id),
    @locus.ShapedTextId::from_raw(1),
  )

  let max_id = @layout.ShapedTextId::from_pool_index(2147483647)
  assert_eq(max_id.to_pool_index(), Some(2147483647))
  assert_true(max_id.is_locus_compatible())
  assert_eq(
    @seam.layout_shaped_text_to_locus(max_id),
    @locus.ShapedTextId::from_raw(2147483647),
  )

  let overflow_id = @layout.ShapedTextId::from_u64(2147483648UL)
  assert_eq(overflow_id.to_pool_index(), None)
  assert_false(overflow_id.is_locus_compatible())
  assert_true(@seam.layout_shaped_text_to_locus(overflow_id).is_none())

  // 2. @locus zero-copy WireEncoder::encode_view -> FrameCommit -> decode_frame_view
  let frame = @locus.DisplayFrame::from_parts(
    [@locus.Rect::new(0.0, 0.0, 64.0, 32.0)],
    [
      @locus.RenderOp::draw_rect_fill(
        @locus.Rect::new(0.0, 0.0, 64.0, 32.0),
        @locus.Paint::solid(@locus.Color::from_rgb8(10, 20, 30)),
      ),
    ],
  )
  let encoder = @locus.wire_encoder()
  let view = encoder.encode_view(frame)
  assert_eq(view.length(), encoder.last_byte_length())
  let commit_wire = @wire.encode_frame_commit_byte_view(
    frame_seq=1,
    is_noop=frame.is_noop(),
    has_damage=frame.has_damage(),
    has_ops=frame.has_ops(),
    cursor=@wire.CursorKind::Arrow,
    scene_acquired_ids=[1],
    scene_retired_ids=[],
    display_frame_view=view,
  ).unwrap()
  let decoded = @wire.decode_frame_commit(commit_wire).unwrap()
  assert_eq(decoded.display_frame_offset, 48)
  assert_eq(decoded.display_frame, frame)
  let embedded_slice = commit_wire[decoded.display_frame_offset:commit_wire.length()]
  assert_eq(@locus.validate_frame_view(embedded_slice), Ok(frame.op_count()))
  assert_eq(@locus.decode_frame_view(embedded_slice), Ok(frame))

  // 3. @headless L2 core primitives integration smoke check.
  assert_true(@headless.version().length() > 0)
  let fenwick = @headless.FenwickHeights::from_sizes([20.0, 30.0, 50.0])
  assert_eq(fenwick.total_size(), 100.0)
  assert_eq(fenwick.index_at_offset(25.0), 1)
  let overlay_res = @headless.compute_overlay_layout(
    @headless.OverlayRect::new(10.0, 10.0, 40.0, 20.0),
    @headless.OverlaySize::new(60.0, 30.0),
    @headless.OverlayRect::new(0.0, 0.0, 200.0, 200.0),
  )
  assert_true(overlay_res.x >= 0.0 && overlay_res.y >= 0.0)
  assert_eq(@headless.word_range_at("hello world", 1), (0, 5))
}
