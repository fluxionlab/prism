///|
priv struct TestRow {
  id : Int32
  label : String
  height : Double
}

///|
fn make_row(id : Int32, label : String, height : Double) -> TestRow {
  { id, label, height }
}

///|
fn make_box_row_renderer(
  mount_counts : Map[Int32, Int32],
  scheduler? : &@delta.Scheduler,
) -> (@virtual.VirtualRowCtx[TestRow, Int32]) -> Unit {
  ctx => {
    let prev = mount_counts.get(ctx.key).unwrap_or(0)
    mount_counts.set(ctx.key, prev + 1)
    let box_scene = ctx.scene.create_node(
      visual=@locus.NodeVisual::from_box(
        @locus.BoxVisual::solid(@locus.Color::white()),
      ),
      scope=ctx.scope,
    )
    ignore(ctx.scene.append_child(ctx.row_scene, box_scene))
    let box_layout = ctx.layout.create_node(
      style=@layout.block_style()
      .with_height(@layout.px(ctx.item.peek().height))
      .with_flex_shrink(0.0),
      user_tag=box_scene.to_u64(),
      owner=ctx.scope,
    )
    ignore(ctx.layout.append_child(ctx.row_layout, box_layout))
    ignore(
      ctx.layout.bind_style(box_layout, scheduler?, () => {
        let cur = ctx.item.get()
        @layout.block_style()
        .with_height(@layout.px(cur.height))
        .with_flex_shrink(0.0)
      }),
    )
  }
}

///|
fn make_text_row_renderer(
  mount_counts : Map[Int32, Int32],
  text_style : @layout.TextStyle,
  fixed_height : Double?,
  scheduler? : &@delta.Scheduler,
) -> (@virtual.VirtualRowCtx[TestRow, Int32]) -> Unit {
  ctx => {
    let prev = mount_counts.get(ctx.key).unwrap_or(0)
    mount_counts.set(ctx.key, prev + 1)
    let text_scene = ctx.scene.create_node(
      visual=@locus.NodeVisual::from_text_run(
        @locus.TextRunVisual::new(@locus.Color::black()),
      ),
      scope=ctx.scope,
    )
    ignore(ctx.scene.append_child(ctx.row_scene, text_scene))
    let base_style = match fixed_height {
      Some(h) =>
        @layout.block_style().with_height(@layout.px(h)).with_flex_shrink(0.0)
      None => @layout.block_style().with_flex_shrink(0.0)
    }
    let text_layout = ctx.layout.create_text_node(
      ctx.item.peek().label,
      text_style~,
      style=base_style,
      user_tag=text_scene.to_u64(),
      owner=ctx.scope,
    )
    ignore(ctx.layout.append_child(ctx.row_layout, text_layout))
    ignore(
      ctx.layout.bind_text(text_layout, scheduler?, () => {
        (ctx.item.get().label, text_style)
      }),
    )
  }
}

///|
fn assert_all_clean(
  rt : @delta.Runtime,
  layout : @layout.LayoutEngine,
  scene : @locus.SceneGraph,
  router : @locus.PointerRouter,
  measurer : @layout.VirtualTextMeasurer,
) -> Unit raise {
  ignore(layout.release_retired_shaped_texts(measurer))
  ignore(scene.drain_retired_shaped_texts())
  router.dispose()
  scene.dispose()
  ignore(scene.drain_retired_shaped_texts())
  measurer.assert_clean()
  assert_true(layout.diagnostics().is_clean())
  assert_true(scene.diagnostics().is_strictly_clean())
  assert_true(router.diagnostics().is_strictly_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "VirtualList consumes all 5 ListPatch variants with QueueScheduler and preserves surviving scopes" {
  let rt = @delta.Runtime::new()
  let scheduler = @delta.QueueScheduler::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let owner = rt.create_scope()

  let initial : Array[TestRow] = []
  for i = 0; i < 12; i = i + 1 {
    initial.push(make_row(i, "Row-\{i}", 24.0))
  }
  let items = owner.with_scope(() => @delta.rx_list(rt, initial))
  let mount_counts : Map[Int32, Int32] = Map([])
  let config = @virtual.VirtualListConfig::new(
    viewport_width=300.0,
    viewport_height=96.0, // 4 visible rows
    default_row_height=24.0,
    overscan=1,
  )
  let list = @virtual.VirtualList::try_new(
    rt,
    layout,
    scene,
    items,
    owner~,
    config~,
    key_of=r => r.id,
    estimate_height=Some(r => r.height),
    render_row=make_box_row_renderer(mount_counts, scheduler~),
    scheduler~,
  ).unwrap()

  ignore(list.sync_layout(measurer))
  assert_eq(list.item_count(), 12)
  assert_eq(list.visible_range(), (0, 4))
  assert_eq(list.materialized_range(), (0, 5))
  assert_eq(list.mounted_count(), 5)

  // 1) SetAt with same key updates reactively without rebuilding row scope
  let row1_before = list.mounted_row_info(1).unwrap()
  items.set(1, make_row(1, "Row-1-updated", 40.0))
  scheduler.flush()
  ignore(list.sync_layout(measurer))
  let row1_after = list.mounted_row_info(1).unwrap()
  assert_eq(row1_after.scope_id, row1_before.scope_id)
  assert_eq(row1_after.row_layout, row1_before.row_layout)
  assert_eq(row1_after.row_scene, row1_before.row_scene)
  assert_eq(mount_counts.get(1), Some(1))
  assert_eq(row1_after.height, 40.0)
  assert_eq(list.row_offset(2), 64.0) // 24 + 40

  // 2) SetAt with new key unmounts old key and mounts new key cleanly
  items.set(2, make_row(200, "Row-200", 24.0))
  scheduler.flush()
  ignore(list.sync_layout(measurer))
  assert_eq(list.mounted_row_info(2), None)
  assert_true(list.mounted_row_info(200) is Some(_))
  assert_eq(list.index_of_key(200), Some(2))

  // 3) Splice (insert at head + delete interior)
  ignore(items.splice(0, 0, inserted=[make_row(100, "Head", 30.0)]))
  scheduler.flush()
  ignore(list.sync_layout(measurer))
  assert_eq(list.item_count(), 13)
  assert_eq(list.index_of_key(100), Some(0))
  assert_eq(list.index_of_key(1), Some(2))
  // Row 1 stayed mounted with the exact same scope!
  assert_eq(list.mounted_row_info(1).unwrap().scope_id, row1_before.scope_id)
  assert_eq(mount_counts.get(1), Some(1))

  // 4) Reorder (swap & reposition) preserves surviving scopes
  let head_before = list.mounted_row_info(100).unwrap()
  items.swap(0, 2)
  scheduler.flush()
  ignore(list.sync_layout(measurer))
  assert_eq(list.index_of_key(1), Some(0))
  assert_eq(list.index_of_key(100), Some(2))
  assert_eq(list.mounted_row_info(1).unwrap().scope_id, row1_before.scope_id)
  assert_eq(list.mounted_row_info(100).unwrap().scope_id, head_before.scope_id)
  assert_eq(mount_counts.get(1), Some(1))
  assert_eq(mount_counts.get(100), Some(1))

  // 5) ReplaceAll preserves surviving mounted scopes & removes dropped keys
  items.replace_data([
    make_row(1, "Row-1-replaced", 28.0),
    make_row(300, "Row-300", 24.0),
    make_row(100, "Head-replaced", 30.0),
  ])
  scheduler.flush()
  ignore(list.sync_layout(measurer))
  assert_eq(list.item_count(), 3)
  assert_eq(list.mounted_count(), 3)
  assert_eq(list.mounted_row_info(1).unwrap().scope_id, row1_before.scope_id)
  assert_eq(list.mounted_row_info(100).unwrap().scope_id, head_before.scope_id)
  assert_eq(list.mounted_row_info(200), None)
  assert_eq(list.total_height(), 82.0)

  // 6) Clear unmounts everything cleanly
  items.clear()
  scheduler.flush()
  ignore(list.sync_layout(measurer))
  assert_eq(list.item_count(), 0)
  assert_eq(list.mounted_count(), 0)
  assert_eq(list.total_height(), 0.0)

  list.dispose()
  owner.dispose()
  assert_all_clean(rt, layout, scene, router, measurer)
}

///|
test "VirtualList atomically rejects duplicate keys across all 4 entry points and invalid ReorderInfo" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let owner = rt.create_scope()
  let config = @virtual.VirtualListConfig::new(
    viewport_width=240.0,
    viewport_height=100.0,
    default_row_height=25.0,
    overscan=1,
  )

  // Entry 1: try_new rejects duplicate keys with zero leaked scopes/nodes
  let dup_items = owner.with_scope(() => {
    @delta.rx_list(rt, [
      make_row(1, "a", 25.0),
      make_row(2, "b", 25.0),
      make_row(1, "dup", 25.0),
    ])
  })
  let scopes_before = rt.diagnostics().active_scopes
  let layout_before = layout.diagnostics().active_nodes
  let scene_before = scene.diagnostics().active_nodes
  let init_res = @virtual.VirtualList::try_new(
    rt,
    layout,
    scene,
    dup_items,
    owner~,
    config~,
    key_of=r => r.id,
    render_row=_ => (),
  )
  assert_eq(
    init_res.map(_ => ()),
    Err(@virtual.VirtualListError::DuplicateKey(1)),
  )
  assert_eq(rt.diagnostics().active_scopes, scopes_before)
  assert_eq(layout.diagnostics().active_nodes, layout_before)
  assert_eq(scene.diagnostics().active_nodes, scene_before)

  // Valid list for incremental rejection tests
  let items = owner.with_scope(() => {
    @delta.rx_list(rt, [
      make_row(10, "r10", 25.0),
      make_row(20, "r20", 25.0),
      make_row(30, "r30", 25.0),
    ])
  })
  let errors : Array[@virtual.VirtualListError[Int32]] = []
  let mount_counts : Map[Int32, Int32] = Map([])
  let list = @virtual.VirtualList::try_new(
    rt,
    layout,
    scene,
    items,
    owner~,
    config~,
    key_of=r => r.id,
    estimate_height=Some(r => r.height),
    render_row=make_box_row_renderer(mount_counts),
    on_error=Some(err => errors.push(err)),
  ).unwrap()
  ignore(list.sync_layout(measurer))
  let r10_before = list.mounted_row_info(10).unwrap()

  // Entry 2a: Splice inserting an already-existing key
  let res_splice_dup = list.apply_patch(
    @delta.ListPatch::Splice(
      start=3,
      delete_count=0,
      deleted=[],
      inserted=[make_row(20, "dup-20", 25.0)],
    ),
  )
  assert_eq(res_splice_dup, Err(@virtual.VirtualListError::DuplicateKey(20)))
  assert_eq(list.item_count(), 3)
  assert_eq(list.last_error(), Some(@virtual.VirtualListError::DuplicateKey(20)))

  // Entry 2b: Splice containing internal duplicate within inserted batch
  let res_splice_internal = list.apply_patch(
    @delta.ListPatch::Splice(
      start=3,
      delete_count=0,
      deleted=[],
      inserted=[make_row(40, "a", 25.0), make_row(40, "b", 25.0)],
    ),
  )
  assert_eq(
    res_splice_internal,
    Err(@virtual.VirtualListError::DuplicateKey(40)),
  )
  assert_eq(list.item_count(), 3)
  assert_eq(list.index_of_key(40), None)

  // Valid Splice replacing a key with itself + new key MUST succeed
  let res_splice_replace_same = list.apply_patch(
    @delta.ListPatch::Splice(
      start=0,
      delete_count=1,
      deleted=[make_row(10, "r10", 25.0)],
      inserted=[make_row(10, "r10-v2", 25.0), make_row(15, "r15", 25.0)],
    ),
  )
  assert_eq(res_splice_replace_same, Ok(()))
  assert_eq(list.item_count(), 4)
  assert_eq(list.mounted_row_info(10).unwrap().scope_id, r10_before.scope_id)

  // Entry 3: SetAt changing key to another live row's key
  let res_set_dup = list.apply_patch(
    @delta.ListPatch::SetAt(
      index=1,
      old_value=make_row(15, "r15", 25.0),
      new_value=make_row(30, "dup-30", 25.0),
    ),
  )
  assert_eq(res_set_dup, Err(@virtual.VirtualListError::DuplicateKey(30)))
  assert_eq(list.key_at(1), Some(15))

  // Entry 4: ReplaceAll containing duplicate keys
  let res_replace_dup = list.apply_patch(
    @delta.ListPatch::ReplaceAll(
      old_items=[],
      new_items=[make_row(1, "x", 25.0), make_row(1, "y", 25.0)],
    ),
  )
  assert_eq(res_replace_dup, Err(@virtual.VirtualListError::DuplicateKey(1)))
  assert_eq(list.item_count(), 4)
  assert_eq(list.key_at(0), Some(10))

  // Entry 5: Out-of-bounds & non-closed ReorderInfo rejected defensively
  let res_oob_reorder = list.apply_patch(
    @delta.ListPatch::Reorder(@delta.ReorderInfo::from_swap(0, 99, 1)),
  )
  assert_true(
    match res_oob_reorder {
      Err(@virtual.VirtualListError::InvalidPatch(_)) => true
      _ => false
    },
  )
  let res_bad_moves = list.apply_patch(
    @delta.ListPatch::Reorder(
      @delta.ReorderInfo::from_moves(Reorder, [(0, 1)]),
    ),
  )
  assert_true(
    match res_bad_moves {
      Err(@virtual.VirtualListError::InvalidPatch(_)) => true
      _ => false
    },
  )
  assert_eq(list.stats().rejected_patches, 6)
  assert_eq(errors.length(), 6)

  // Also test RxList.push duplicate triggers on_error and keeps mirror clean
  list.clear_error()
  assert_eq(list.last_error(), None)
  items.push(make_row(10, "live-dup-via-rxlist", 25.0))
  assert_eq(list.last_error(), Some(@virtual.VirtualListError::DuplicateKey(10)))
  assert_eq(list.item_count(), 4)

  list.dispose()
  owner.dispose()
  assert_all_clean(rt, layout, scene, router, measurer)
}

///|
test "VirtualList rejects DISPOSING or disposed owner scopes without leaking nodes or scopes" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let config = @virtual.VirtualListConfig::new(
    viewport_width=200.0,
    viewport_height=80.0,
    default_row_height=20.0,
    overscan=1,
  )

  // Case A: Already disposed owner
  let dead_owner = rt.create_scope()
  let standalone_items = @delta.rx_list(rt, [make_row(1, "a", 20.0)])
  dead_owner.dispose()
  let dead_res = @virtual.VirtualList::try_new(
    rt,
    layout,
    scene,
    standalone_items,
    owner=dead_owner,
    config~,
    key_of=r => r.id,
    render_row=_ => (),
  )
  assert_eq(
    dead_res.map(_ => ()),
    Err(@virtual.VirtualListError::ParentScopeDisposed),
  )
  standalone_items.dispose()
  assert_true(layout.diagnostics().is_clean())
  assert_true(scene.diagnostics().is_strictly_clean())
  assert_true(rt.diagnostics().is_clean())

  // Case B: Sibling cleanup mutates RxList and triggers pin/scroll during parent DISPOSING
  let parent = rt.create_scope()
  let list_owner = parent.with_scope(() => rt.create_scope())
  let sibling = parent.with_scope(() => rt.create_scope())
  let items = parent.with_scope(() => {
    @delta.rx_list(rt, [make_row(1, "a", 20.0), make_row(2, "b", 20.0)])
  })
  let mount_counts : Map[Int32, Int32] = Map([])
  let list = @virtual.VirtualList::try_new(
    rt,
    layout,
    scene,
    items,
    owner=list_owner,
    config~,
    key_of=r => r.id,
    render_row=make_box_row_renderer(mount_counts),
  ).unwrap()
  ignore(list.sync_layout(measurer))
  let mounts_before_dispose = list.stats().total_mounts
  let mut late_try_new_rejected = false

  sibling.on_cleanup(() => {
    // Attempt mutations while parent (and list_owner) are in DISPOSING state
    items.push(make_row(3, "c", 20.0))
    ignore(list.pin_key(3))
    ignore(list.set_scroll_y(20.0))
    match
      @virtual.VirtualList::try_new(
        rt,
        layout,
        scene,
        items,
        owner=list_owner,
        config~,
        key_of=r => r.id,
        render_row=_ => (),
      ) {
      Err(@virtual.VirtualListError::ParentScopeDisposed) =>
        late_try_new_rejected = true
      _ => ()
    }
  })

  parent.dispose()
  assert_true(late_try_new_rejected)
  assert_true(list.is_disposed())
  assert_eq(list.stats().total_mounts, mounts_before_dispose)
  assert_all_clean(rt, layout, scene, router, measurer)
}

///|
test "VirtualList matches independent full-mount flex_column 100% box-by-box and content_size (known and dynamic text heights)" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let owner = rt.create_scope()

  let vw = 200.0
  let vh = 90.0
  let text_style = @layout.TextStyle::default()

  // Part A: Variable heights with exact estimates across multiple scroll offsets
  let rows_a : Array[TestRow] = []
  let heights_a = [
    18.0, 32.0, 24.0, 0.0, 44.0, 20.0, 36.0, 28.0, 50.0, 22.0, 16.0, 40.0,
  ]
  for i = 0; i < heights_a.length(); i = i + 1 {
    rows_a.push(make_row(i, "A-\{i}", heights_a[i]))
  }
  let items_a = owner.with_scope(() => @delta.rx_list(rt, rows_a))
  let mount_counts_a : Map[Int32, Int32] = Map([])
  let vlist_a = @virtual.VirtualList::try_new(
    rt,
    layout,
    scene,
    items_a,
    owner~,
    config=@virtual.VirtualListConfig::new(
      viewport_width=vw,
      viewport_height=vh,
      default_row_height=24.0,
      overscan=1,
    ),
    key_of=r => r.id,
    estimate_height=Some(r => r.height),
    render_row=make_box_row_renderer(mount_counts_a),
  ).unwrap()

  // Build independent non-virtualized full-mount flex_column reference
  let ref_layout = @layout.LayoutEngine::new(rt)
  let ref_scene = @locus.scene_graph(rt)
  let ref_measurer = @layout.VirtualTextMeasurer::new()
  let ref_scope = owner.with_scope(() => rt.create_scope())
  let ref_vp_scene = ref_scene.create_node(
    visual=@locus.NodeVisual::container(
      clip=@locus.ClipShape::rect(@locus.Rect::new(0.0, 0.0, vw, vh)),
    ),
    rect=@locus.Rect::new(0.0, 0.0, vw, vh),
    scope=ref_scope,
  )
  let ref_content_scene = ref_scene.create_node(
    visual=@locus.NodeVisual::container(),
    scope=ref_scope,
  )
  ignore(ref_scene.append_child(ref_scene.root(), ref_vp_scene))
  ignore(ref_scene.append_child(ref_vp_scene, ref_content_scene))
  let ref_vp_layout = ref_layout.create_node(
    style=@layout.flex_column()
    .with_size(@layout.px(vw), @layout.px(vh))
    .with_overflow_x(@layout.Overflow::Scroll)
    .with_overflow_y(@layout.Overflow::Scroll)
    .with_align_items(@layout.AlignItems::FlexStart)
    .with_flex_shrink(0.0),
    user_tag=ref_vp_scene.to_u64(),
    owner=ref_scope,
  )
  let ref_content_layout = ref_layout.create_node(
    style=@layout.flex_column()
    .with_width(@layout.px(vw))
    .with_align_items(@layout.AlignItems::FlexStart)
    .with_flex_shrink(0.0),
    user_tag=ref_content_scene.to_u64(),
    owner=ref_scope,
  )
  ignore(ref_layout.append_child(ref_vp_layout, ref_content_layout))
  let ref_row_layouts : Array[@layout.LayoutNodeId] = []
  let ref_row_scenes : Array[@locus.SceneNodeId] = []
  for r in rows_a {
    let rs = ref_scene.create_node(
      visual=@locus.NodeVisual::container(),
      scope=ref_scope,
    )
    let bs = ref_scene.create_node(
      visual=@locus.NodeVisual::from_box(
        @locus.BoxVisual::solid(@locus.Color::white()),
      ),
      scope=ref_scope,
    )
    ignore(ref_scene.append_child(ref_content_scene, rs))
    ignore(ref_scene.append_child(rs, bs))
    let rl = ref_layout.create_node(
      style=@layout.block_style().with_width(@layout.px(vw)).with_flex_shrink(
        0.0,
      ),
      user_tag=rs.to_u64(),
      owner=ref_scope,
    )
    let bl = ref_layout.create_node(
      style=@layout.block_style()
      .with_height(@layout.px(r.height))
      .with_flex_shrink(0.0),
      user_tag=bs.to_u64(),
      owner=ref_scope,
    )
    ignore(ref_layout.append_child(ref_content_layout, rl))
    ignore(ref_layout.append_child(rl, bl))
    ref_row_layouts.push(rl)
    ref_row_scenes.push(rs)
  }

  let ref_res = ref_layout.compute_incremental(
    ref_vp_layout,
    @layout.AvailableSpace::definite(vw),
    @layout.AvailableSpace::definite(vh),
    ref_measurer,
  )
  ignore(
    @virtual.apply_layout_patches_to_scene(
      ref_layout,
      ref_scene,
      ref_res.patches,
    ),
  )

  // Compare across top, fractional middle, and bottom scroll offsets
  for scroll_y in [0.0, 57.5, 145.0, vlist_a.max_scroll_y()] {
    ignore(vlist_a.set_scroll_y(scroll_y))
    ignore(vlist_a.sync_layout(measurer))
    ignore(
      ref_scene.set_scroll_offset(
        ref_vp_scene,
        @locus.Vec2::new(0.0, scroll_y),
      ),
    )
    ignore(scene.flush_frame(viewport=@locus.Rect::new(0.0, 0.0, vw, vh)))
    ignore(ref_scene.flush_frame(viewport=@locus.Rect::new(0.0, 0.0, vw, vh)))

    // Viewport content_size & content_layout frame match 100%
    let v_vp_frame = layout.committed_frame(vlist_a.viewport_layout()).unwrap()
    let r_vp_frame = ref_layout.committed_frame(ref_vp_layout).unwrap()
    assert_eq(v_vp_frame.content_size(), r_vp_frame.content_size())
    let v_ct_frame = layout.committed_frame(vlist_a.content_layout()).unwrap()
    let r_ct_frame = ref_layout.committed_frame(ref_content_layout).unwrap()
    assert_eq(v_ct_frame.rect(), r_ct_frame.rect())

    // Verify every visible row matches unscrolled layout rect AND scrolled world rect
    let (vis_start, vis_end) = vlist_a.visible_range()
    assert_true(vis_end > vis_start)
    for i = vis_start; i < vis_end; i = i + 1 {
      let info = vlist_a.mounted_row_info(i).unwrap()
      let v_frame = layout.committed_frame(info.row_layout).unwrap()
      let r_frame = ref_layout.committed_frame(ref_row_layouts[i]).unwrap()
      // Unscrolled local layout coordinates must NOT subtract scroll_y
      assert_eq(v_frame.rect(), r_frame.rect())
      assert_eq(v_frame.rect().y(), vlist_a.row_offset(i))

      // Scrolled world coordinates via W_children match 100%
      let v_origin = scene
        .local_to_world_point(info.row_scene, @locus.Vec2::new(0.0, 0.0))
        .unwrap()
      let r_origin = ref_scene
        .local_to_world_point(ref_row_scenes[i], @locus.Vec2::new(0.0, 0.0))
        .unwrap()
      assert_eq(v_origin, r_origin)
      if v_frame.rect().height() > 0.0 {
        assert_eq(v_origin.y(), v_frame.rect().y() - scroll_y)
        let local_box = @locus.Rect::new(
          0.0,
          0.0,
          v_frame.rect().width(),
          v_frame.rect().height(),
        )
        let v_world = scene
          .local_to_world_rect(info.row_scene, local_box)
          .unwrap()
        let r_world = ref_scene
          .local_to_world_rect(ref_row_scenes[i], local_box)
          .unwrap()
        assert_eq(v_world, r_world)
        assert_eq(v_world.y(), v_frame.rect().y() - scroll_y)
      }
    }
  }

  vlist_a.dispose()
  ref_scope.dispose()
  ignore(ref_layout.release_retired_shaped_texts(ref_measurer))
  ref_scene.dispose()
  ignore(ref_scene.drain_retired_shaped_texts())
  ref_measurer.assert_clean()
  assert_true(ref_layout.diagnostics().is_clean())
  assert_true(ref_scene.diagnostics().is_strictly_clean())

  // Part B: Dynamic wrapped multi-line text with intentionally wrong initial estimate
  let rows_b : Array[TestRow] = [
    make_row(0, "Short line 0", 0.0),
    make_row(
      1,
      "This is a much longer paragraph that wraps across multiple lines inside the 160px viewport width.",
      0.0,
    ),
    make_row(2, "Row 2 compact", 0.0),
    make_row(
      3,
      "Another wrapped multi-line entry with enough words to exceed the initial 18px guess significantly.",
      0.0,
    ),
    make_row(4, "Tail row 4", 0.0),
    make_row(5, "Final wrapped entry with extra words for convergence testing.", 0.0),
  ]
  let vw_b = 160.0
  let vh_b = 80.0
  let items_b = owner.with_scope(() => @delta.rx_list(rt, rows_b))
  let mount_counts_b : Map[Int32, Int32] = Map([])
  let vlist_b = @virtual.VirtualList::try_new(
    rt,
    layout,
    scene,
    items_b,
    owner~,
    config=@virtual.VirtualListConfig::new(
      viewport_width=vw_b,
      viewport_height=vh_b,
      default_row_height=18.0, // Intentionally wrong estimate!
      overscan=1,
    ),
    key_of=r => r.id,
    render_row=make_text_row_renderer(mount_counts_b, text_style, None),
  ).unwrap()

  // Full-mount text reference (independent LayoutEngine & SceneGraph)
  let ref_b_layout = @layout.LayoutEngine::new(rt)
  let ref_b_scene = @locus.scene_graph(rt)
  let ref_b_measurer = @layout.VirtualTextMeasurer::new()
  let ref_b_scope = owner.with_scope(() => rt.create_scope())
  let ref_b_vp_scene = ref_b_scene.create_node(
    visual=@locus.NodeVisual::container(
      clip=@locus.ClipShape::rect(@locus.Rect::new(0.0, 0.0, vw_b, vh_b)),
    ),
    rect=@locus.Rect::new(0.0, 0.0, vw_b, vh_b),
    scope=ref_b_scope,
  )
  let ref_b_ct_scene = ref_b_scene.create_node(
    visual=@locus.NodeVisual::container(),
    scope=ref_b_scope,
  )
  ignore(ref_b_scene.append_child(ref_b_scene.root(), ref_b_vp_scene))
  ignore(ref_b_scene.append_child(ref_b_vp_scene, ref_b_ct_scene))
  let ref_b_vp_layout = ref_b_layout.create_node(
    style=@layout.flex_column()
    .with_size(@layout.px(vw_b), @layout.px(vh_b))
    .with_overflow_x(@layout.Overflow::Scroll)
    .with_overflow_y(@layout.Overflow::Scroll)
    .with_align_items(@layout.AlignItems::FlexStart)
    .with_flex_shrink(0.0),
    user_tag=ref_b_vp_scene.to_u64(),
    owner=ref_b_scope,
  )
  let ref_b_ct_layout = ref_b_layout.create_node(
    style=@layout.flex_column()
    .with_width(@layout.px(vw_b))
    .with_align_items(@layout.AlignItems::FlexStart)
    .with_flex_shrink(0.0),
    user_tag=ref_b_ct_scene.to_u64(),
    owner=ref_b_scope,
  )
  ignore(ref_b_layout.append_child(ref_b_vp_layout, ref_b_ct_layout))
  let ref_b_rows : Array[@layout.LayoutNodeId] = []
  for r in rows_b {
    let rs = ref_b_scene.create_node(
      visual=@locus.NodeVisual::container(),
      scope=ref_b_scope,
    )
    let ts = ref_b_scene.create_node(
      visual=@locus.NodeVisual::from_text_run(
        @locus.TextRunVisual::new(@locus.Color::black()),
      ),
      scope=ref_b_scope,
    )
    ignore(ref_b_scene.append_child(ref_b_ct_scene, rs))
    ignore(ref_b_scene.append_child(rs, ts))
    let rl = ref_b_layout.create_node(
      style=@layout.block_style().with_width(@layout.px(vw_b)).with_flex_shrink(
        0.0,
      ),
      user_tag=rs.to_u64(),
      owner=ref_b_scope,
    )
    let tl = ref_b_layout.create_text_node(
      r.label,
      text_style~,
      style=@layout.block_style().with_flex_shrink(0.0),
      user_tag=ts.to_u64(),
      owner=ref_b_scope,
    )
    ignore(ref_b_layout.append_child(ref_b_ct_layout, rl))
    ignore(ref_b_layout.append_child(rl, tl))
    ref_b_rows.push(rl)
  }
  let ref_b_res = ref_b_layout.compute_incremental(
    ref_b_vp_layout,
    @layout.AvailableSpace::definite(vw_b),
    @layout.AvailableSpace::definite(vh_b),
    ref_b_measurer,
  )
  ignore(
    @virtual.apply_layout_patches_to_scene(
      ref_b_layout,
      ref_b_scene,
      ref_b_res.patches,
    ),
  )

  // Sweep through virtual list so every row is measured at least once
  let sync0 = vlist_b.sync_layout(measurer)
  assert_true(sync0.updated_row_heights > 0)
  assert_true(sync0.passes <= 3)
  ignore(vlist_b.set_scroll_y(vlist_b.max_scroll_y()))
  ignore(vlist_b.sync_layout(measurer))
  ignore(vlist_b.set_scroll_y(0.0))
  ignore(vlist_b.sync_layout(measurer))

  // Now total height and every visible row frame match full-mount 100%
  assert_eq(
    layout.committed_frame(vlist_b.content_layout()).unwrap().rect(),
    ref_b_layout.committed_frame(ref_b_ct_layout).unwrap().rect(),
  )
  assert_eq(
    layout.committed_frame(vlist_b.viewport_layout()).unwrap().content_size(),
    ref_b_layout.committed_frame(ref_b_vp_layout).unwrap().content_size(),
  )
  let (b_start, b_end) = vlist_b.visible_range()
  for i = b_start; i < b_end; i = i + 1 {
    let v_rect = layout
      .committed_frame(vlist_b.mounted_row_info(i).unwrap().row_layout)
      .unwrap()
      .rect()
    let r_rect = ref_b_layout.committed_frame(ref_b_rows[i]).unwrap().rect()
    assert_eq(v_rect, r_rect)
  }

  vlist_b.dispose()
  ref_b_scope.dispose()
  ignore(ref_b_layout.release_retired_shaped_texts(ref_b_measurer))
  ref_b_scene.dispose()
  ignore(ref_b_scene.drain_retired_shaped_texts())
  ref_b_measurer.assert_clean()
  assert_true(ref_b_layout.diagnostics().is_clean())
  assert_true(ref_b_scene.diagnostics().is_strictly_clean())
  owner.dispose()
  assert_all_clean(rt, layout, scene, router, measurer)
}

///|
test "VirtualList preserves visual scroll anchor on head insertion and above-viewport height growth" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let owner = rt.create_scope()

  let initial : Array[TestRow] = []
  for i = 0; i < 30; i = i + 1 {
    initial.push(make_row(i, "Item-\{i}", 24.0))
  }
  let items = owner.with_scope(() => @delta.rx_list(rt, initial))
  let mount_counts : Map[Int32, Int32] = Map([])
  let list = @virtual.VirtualList::try_new(
    rt,
    layout,
    scene,
    items,
    owner~,
    config=@virtual.VirtualListConfig::new(
      viewport_width=240.0,
      viewport_height=120.0,
      default_row_height=24.0,
      overscan=2,
    ),
    key_of=r => r.id,
    estimate_height=Some(r => r.height),
    render_row=make_box_row_renderer(mount_counts),
  ).unwrap()
  ignore(list.sync_layout(measurer))

  // Scroll to row 10 with fractional offset (+6.0px into row 10: scroll_y = 246.0)
  ignore(list.set_scroll_y(246.0))
  ignore(list.sync_layout(measurer))
  ignore(scene.flush_frame(viewport=@locus.Rect::new(0.0, 0.0, 240.0, 120.0)))
  let row10_scene = list.mounted_row_info(10).unwrap().row_scene
  let row10_world_before = scene
    .local_to_world_rect(row10_scene, @locus.Rect::new(0.0, 0.0, 240.0, 24.0))
    .unwrap()
  assert_eq(row10_world_before.y(), -6.0)

  // 1) Head insertion of 3 rows totaling 90.0px (30 + 20 + 40)
  items.unshift_all([
    make_row(1000, "Pre-0", 30.0),
    make_row(1001, "Pre-1", 20.0),
    make_row(1002, "Pre-2", 40.0),
  ])
  ignore(list.sync_layout(measurer))
  ignore(scene.flush_frame(viewport=@locus.Rect::new(0.0, 0.0, 240.0, 120.0)))
  assert_eq(list.scroll_y(), 336.0) // 246 + 90
  assert_eq(list.index_of_key(10), Some(13))
  let row10_world_after_prepend = scene
    .local_to_world_rect(row10_scene, @locus.Rect::new(0.0, 0.0, 240.0, 24.0))
    .unwrap()
  assert_eq(row10_world_after_prepend.y(), row10_world_before.y())

  // 2) First row (index 0, above viewport) grows from 30.0px to 110.0px (+80.0px)
  assert_true(list.update_row_height(0, 110.0))
  ignore(list.sync_layout(measurer))
  ignore(scene.flush_frame(viewport=@locus.Rect::new(0.0, 0.0, 240.0, 120.0)))
  assert_eq(list.scroll_y(), 416.0) // 336 + 80
  let row10_world_after_grow = scene
    .local_to_world_rect(row10_scene, @locus.Rect::new(0.0, 0.0, 240.0, 24.0))
    .unwrap()
  assert_eq(row10_world_after_grow.y(), row10_world_before.y())

  // 3) At scroll_y == 0.0: default stays at top (0.0); preserve_anchor_at_top=true anchors former top row
  ignore(list.set_scroll_y(0.0))
  items.unshift(make_row(2000, "Top-default", 50.0))
  assert_eq(list.scroll_y(), 0.0)

  list.set_preserve_anchor_at_top(true)
  items.unshift(make_row(2001, "Top-anchored", 50.0))
  assert_eq(list.scroll_y(), 50.0)
  assert_eq(list.index_of_key(2000), Some(1))

  list.dispose()
  owner.dispose()
  assert_all_clean(rt, layout, scene, router, measurer)
}

///|
fn run_scale_bound_scenario(total_rows : Int32) -> (Int32, Int32, Int32, Int32, Int32) raise {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let owner = rt.create_scope()
  let text_style = @layout.TextStyle::default()

  let initial : Array[TestRow] = Array(capacity=total_rows)
  for i = 0; i < total_rows; i = i + 1 {
    initial.push(make_row(i, "Row #\{i}", 24.0))
  }
  let items = owner.with_scope(() => @delta.rx_list(rt, initial))
  let base_scopes = rt.diagnostics().active_scopes
  let mount_counts : Map[Int32, Int32] = Map([])

  // Fixed viewport 320x240 (10 visible rows at 24px, fractional scroll up to 11),
  // overscan=2 (up to +4 rows), 1 pinned row => max mounted rows <= 16.
  // Exact upstream scope accounting:
  //   Fixed list overhead: 1 list_scope + 1 PatchSubscription + 2 layout + 2 scene cleanup scopes = 6.
  //   Per mounted text row: 1 row_scope + 2 layout + 2 scene cleanup scopes + 1 bind_text effect = 6.
  // Each mounted row owns 2 layout nodes (row_layout + text_layout), 2 scene nodes, and 1 shaped text.
  let max_mounted_bound : Int32 = 16
  let max_scope_bound : Int32 = base_scopes + 6 + 6 * max_mounted_bound
  let max_layout_bound : Int32 = 2 + 2 * max_mounted_bound
  let max_scene_bound : Int32 = 2 + 2 * max_mounted_bound
  let max_shaped_bound : Int32 = max_mounted_bound

  let list = @virtual.VirtualList::try_new(
    rt,
    layout,
    scene,
    items,
    owner~,
    config=@virtual.VirtualListConfig::new(
      viewport_width=320.0,
      viewport_height=240.0,
      default_row_height=24.0,
      overscan=2,
    ),
    key_of=r => r.id,
    estimate_height=Some(r => r.height),
    render_row=make_text_row_renderer(mount_counts, text_style, Some(24.0)),
  ).unwrap()

  let mut peak_mounted : Int32 = 0
  let mut peak_scopes : Int32 = 0
  let mut peak_layout : Int32 = 0
  let mut peak_scene : Int32 = 0
  let mut peak_shaped : Int32 = 0

  let check_frame = () => {
    ignore(list.sync_layout(measurer))
    ignore(layout.release_retired_shaped_texts(measurer))
    ignore(scene.drain_retired_shaped_texts())
    let cur_mounted = list.mounted_count()
    let cur_scopes = rt.diagnostics().active_scopes
    let cur_layout = layout.diagnostics().active_nodes
    let cur_scene = scene.diagnostics().active_nodes
    let cur_scene_shaped = scene.diagnostics().active_shaped_texts
    let cur_measurer_shaped = measurer.active_shaped_count()
    assert_true(cur_mounted <= max_mounted_bound)
    assert_eq(cur_scopes - base_scopes, 6 + 6 * cur_mounted)
    assert_true(cur_scopes <= max_scope_bound)
    assert_eq(cur_layout, 2 + 2 * cur_mounted)
    assert_true(cur_layout <= max_layout_bound)
    assert_eq(cur_scene, 2 + 2 * cur_mounted)
    assert_true(cur_scene <= max_scene_bound)
    assert_true(cur_scene_shaped <= max_shaped_bound)
    assert_true(cur_measurer_shaped <= max_shaped_bound)
    if cur_mounted > peak_mounted {
      peak_mounted = cur_mounted
    }
    if cur_scopes - base_scopes > peak_scopes {
      peak_scopes = cur_scopes - base_scopes
    }
    if cur_layout > peak_layout {
      peak_layout = cur_layout
    }
    if cur_scene > peak_scene {
      peak_scene = cur_scene
    }
    let shaped = if cur_scene_shaped > cur_measurer_shaped {
      cur_scene_shaped
    } else {
      cur_measurer_shaped
    }
    if shaped > peak_shaped {
      peak_shaped = shaped
    }
  }

  // Initial frame
  check_frame()

  // Pin row key 5 (e.g. focused / active IME editing row) and record its identity
  assert_true(list.pin_key(5))
  let pinned_before = list.mounted_row_info(5).unwrap()
  assert_eq(mount_counts.get(5), Some(1))
  check_frame()

  // Scroll deep into middle (far beyond row 5)
  let mid_y = (total_rows / 2).to_double() * 24.0 + 11.0
  ignore(list.set_scroll_y(mid_y))
  check_frame()
  // Pinned row 5 MUST still be alive with identical ScopeId, LayoutNodeId, SceneNodeId
  let pinned_offscreen = list.mounted_row_info(5).unwrap()
  assert_eq(pinned_offscreen.scope_id, pinned_before.scope_id)
  assert_eq(pinned_offscreen.row_layout, pinned_before.row_layout)
  assert_eq(pinned_offscreen.row_scene, pinned_before.row_scene)
  assert_eq(mount_counts.get(5), Some(1))

  // Head insert while scrolled in the middle -> anchor preservation
  let scroll_before_prepend = list.scroll_y()
  items.unshift(make_row(-1, "Prepended", 48.0))
  check_frame()
  assert_eq(list.scroll_y(), scroll_before_prepend + 48.0)
  assert_eq(list.index_of_key(5), Some(6))

  // First row height growth -> anchor preservation
  let scroll_before_grow = list.scroll_y()
  assert_true(list.update_row_height(0, 96.0)) // +48.0
  check_frame()
  assert_eq(list.scroll_y(), scroll_before_grow + 48.0)

  // Cross-window Reorder moving pinned row (currently at index 6) across thousands of rows
  let far_idx = total_rows - 10
  items.swap(6, far_idx)
  check_frame()
  assert_eq(list.index_of_key(5), Some(far_idx))
  let pinned_after_reorder = list.mounted_row_info(5).unwrap()
  assert_eq(pinned_after_reorder.scope_id, pinned_before.scope_id)
  assert_eq(pinned_after_reorder.row_layout, pinned_before.row_layout)
  assert_eq(pinned_after_reorder.row_scene, pinned_before.row_scene)
  assert_eq(mount_counts.get(5), Some(1))

  // Rapid reverse scrolling: bottom -> 75% -> 25% -> top -> back to pinned row at far_idx
  ignore(list.set_scroll_y(list.max_scroll_y()))
  check_frame()
  ignore(list.set_scroll_y(list.max_scroll_y() * 0.75))
  check_frame()
  ignore(list.set_scroll_y(list.max_scroll_y() * 0.25))
  check_frame()
  ignore(list.set_scroll_y(0.0))
  check_frame()
  ignore(list.set_scroll_y(list.row_offset(far_idx) - 48.0))
  check_frame()

  // Pinned row scrolled back into viewport: ZERO destroy/rebuild across the entire journey!
  let pinned_recovered = list.mounted_row_info(5).unwrap()
  assert_eq(pinned_recovered.scope_id, pinned_before.scope_id)
  assert_eq(pinned_recovered.row_layout, pinned_before.row_layout)
  assert_eq(pinned_recovered.row_scene, pinned_before.row_scene)
  assert_eq(mount_counts.get(5), Some(1))

  // Unpin and scroll back to top -> row 5 unmounts cleanly
  assert_true(list.unpin_key(5))
  ignore(list.set_scroll_y(0.0))
  check_frame()
  assert_eq(list.mounted_row_info(5), None)

  // Full teardown & strict clean assertions
  list.dispose()
  owner.dispose()
  assert_all_clean(rt, layout, scene, router, measurer)
  (peak_mounted, peak_scopes, peak_layout, peak_scene, peak_shaped)
}

///|
test "VirtualList enforces constant window+overscan+pinned bounds across 1,000 vs 100,000 rows" {
  let (m_1k, s_1k, l_1k, sc_1k, sh_1k) = run_scale_bound_scenario(1_000)
  let (m_100k, s_100k, l_100k, sc_100k, sh_100k) = run_scale_bound_scenario(
    100_000,
  )
  // Expanding source data 100x must keep live scopes, layout nodes, scene nodes, and shaped texts
  // within the exact same constant window+overscan+pinned bound (<= 16 rows).
  assert_true(m_1k <= 16 && m_100k <= 16)
  assert_true(s_1k <= 102 && s_100k <= 102)
  assert_true(l_1k <= 34 && l_100k <= 34)
  assert_true(sc_1k <= 34 && sc_100k <= 34)
  assert_true(sh_1k <= 16 && sh_100k <= 16)
  assert_eq(m_1k, m_100k)
  assert_eq(s_1k, s_100k)
  assert_eq(l_1k, l_100k)
  assert_eq(sc_1k, sc_100k)
  assert_eq(sh_1k, sh_100k)
}

///|
test "VirtualList handles viewport resize, custom content_width horizontal scroll, and empty/repopulate lifecycle" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let owner = rt.create_scope()

  let items : @delta.RxList[TestRow] = owner.with_scope(() => {
    @delta.rx_list_empty(rt)
  })
  let mount_counts : Map[Int32, Int32] = Map([])
  let list = @virtual.VirtualList::try_new(
    rt,
    layout,
    scene,
    items,
    owner~,
    config=@virtual.VirtualListConfig::new(
      viewport_width=200.0,
      viewport_height=60.0,
      default_row_height=20.0,
      overscan=1,
      content_width=Some(500.0),
    ),
    key_of=r => r.id,
    estimate_height=Some(r => r.height),
    render_row=make_box_row_renderer(mount_counts),
  ).unwrap()
  ignore(list.sync_layout(measurer))
  assert_eq(list.item_count(), 0)
  assert_eq(list.mounted_count(), 0)
  assert_eq(list.max_scroll_x(), 300.0)

  // Horizontal scroll clamps and applies to viewport_scene W_children
  assert_eq(list.set_scroll_x(120.0), 120.0)
  assert_eq(
    scene.scroll_offset(list.viewport_scene()),
    Some(@locus.Vec2::new(120.0, 0.0)),
  )
  assert_eq(list.set_scroll_x(999.0), 300.0)

  // Populate from empty
  items.push_all([
    make_row(1, "r1", 20.0),
    make_row(2, "r2", 20.0),
    make_row(3, "r3", 20.0),
    make_row(4, "r4", 20.0),
    make_row(5, "r5", 20.0),
  ])
  ignore(list.sync_layout(measurer))
  assert_eq(list.mounted_count(), 4) // 3 visible + 1 overscan
  assert_eq(
    layout.committed_frame(list.content_layout()).unwrap().rect().width(),
    500.0,
  )

  // Resize viewport larger -> mounts remaining row & clamps scroll_x if needed
  list.set_viewport_size(400.0, 120.0)
  ignore(list.sync_layout(measurer))
  assert_eq(list.mounted_count(), 5)
  assert_eq(list.scroll_x(), 100.0) // clamped from 300 to 500 - 400

  // Shrink content width back to viewport width
  list.set_content_width(None)
  ignore(list.sync_layout(measurer))
  assert_eq(list.content_width(), 400.0)
  assert_eq(list.scroll_x(), 0.0)

  list.dispose()
  owner.dispose()
  assert_all_clean(rt, layout, scene, router, measurer)
}

///|
test "VirtualList handles reposition, sort_self, dynamic text growth anchoring, deletion above/at anchor, pre-pin lifecycle, and embedded parent offset" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let owner = rt.create_scope()
  let text_style = @layout.TextStyle::default()

  // Embed VirtualList inside a parent container offset at (24.0, 40.0)
  let wrapper_scene = scene.create_node(
    visual=@locus.NodeVisual::container(),
    scope=owner,
  )
  ignore(scene.append_child(scene.root(), wrapper_scene))
  let wrapper_layout = layout.create_node(
    style=@layout.flex_column()
    .with_size(@layout.px(300.0), @layout.px(200.0))
    .with_padding(
      @layout.LengthPercentageEdges::new(
        @layout.lp_px(40.0),
        @layout.lp_px(0.0),
        @layout.lp_px(0.0),
        @layout.lp_px(24.0),
      ),
    )
    .with_align_items(@layout.AlignItems::FlexStart),
    user_tag=wrapper_scene.to_u64(),
    owner~,
  )

  let initial : Array[TestRow] = []
  for i = 0; i < 16; i = i + 1 {
    initial.push(make_row(i, "Line \{i}", 0.0))
  }
  let items = owner.with_scope(() => @delta.rx_list(rt, initial))
  let mount_counts : Map[Int32, Int32] = Map([])
  let list = @virtual.VirtualList::try_new(
    rt,
    layout,
    scene,
    items,
    owner~,
    config=@virtual.VirtualListConfig::new(
      viewport_width=180.0,
      viewport_height=80.0,
      default_row_height=20.0,
      overscan=1,
    ),
    key_of=r => r.id,
    render_row=make_text_row_renderer(mount_counts, text_style, None),
    parent_layout=wrapper_layout,
    parent_scene=wrapper_scene,
  ).unwrap()

  // Pre-pin key 999 before it exists in items
  assert_true(list.pin_key(999))
  assert_eq(list.mounted_row_info(999), None)

  // Initial sync from outer wrapper root
  ignore(list.sync_layout_from_root(wrapper_layout, 300.0, 200.0, measurer))
  ignore(scene.flush_frame(viewport=@locus.Rect::new(0.0, 0.0, 300.0, 200.0)))

  // Pin row 0, scroll down so row 5 is at the top of viewport, verify embedded world offset (24, 40)
  assert_true(list.pin_key(0))
  let row0_before = list.mounted_row_info(0).unwrap()
  let row5_top = list.row_offset(5)
  ignore(list.set_scroll_y(row5_top))
  ignore(list.sync_layout_from_root(wrapper_layout, 300.0, 200.0, measurer))
  ignore(scene.flush_frame(viewport=@locus.Rect::new(0.0, 0.0, 300.0, 200.0)))
  let row5_scene = list.mounted_row_info(5).unwrap().row_scene
  let row5_world_before = scene
    .local_to_world_point(row5_scene, @locus.Vec2::new(0.0, 0.0))
    .unwrap()
  assert_eq(row5_world_before, @locus.Vec2::new(24.0, 40.0))

  // Dynamic text growth on pinned offscreen row 0 (no estimate_height) must preserve row 5 world Y!
  let old_row0_h = list.row_height(0).unwrap()
  items.set(
    0,
    make_row(
      0,
      "Expanded multi-line text content that wraps onto several lines inside 180px width to trigger dynamic height write-back.",
      0.0,
    ),
  )
  let grow_sync = list.sync_layout_from_root(
    wrapper_layout,
    300.0,
    200.0,
    measurer,
  )
  ignore(scene.flush_frame(viewport=@locus.Rect::new(0.0, 0.0, 300.0, 200.0)))
  let new_row0_h = list.row_height(0).unwrap()
  assert_true(new_row0_h > old_row0_h)
  assert_true(grow_sync.updated_row_heights > 0)
  let row5_world_after_grow = scene
    .local_to_world_point(row5_scene, @locus.Vec2::new(0.0, 0.0))
    .unwrap()
  assert_eq(row5_world_after_grow, row5_world_before)
  assert_eq(list.mounted_row_info(0).unwrap().scope_id, row0_before.scope_id)

  // Delete 2 rows strictly above anchor row 5 (indices 1..3) -> row 5 stays at exact world Y (40.0)
  ignore(items.splice(1, 2))
  ignore(list.sync_layout_from_root(wrapper_layout, 300.0, 200.0, measurer))
  ignore(scene.flush_frame(viewport=@locus.Rect::new(0.0, 0.0, 300.0, 200.0)))
  assert_eq(list.index_of_key(5), Some(3))
  assert_eq(
    scene.local_to_world_point(row5_scene, @locus.Vec2::new(0.0, 0.0)).unwrap(),
    row5_world_before,
  )

  // Delete anchor row 5 itself -> clamps gracefully without NaN or crash
  ignore(items.splice(3, 1))
  ignore(list.sync_layout_from_root(wrapper_layout, 300.0, 200.0, measurer))
  assert_eq(list.index_of_key(5), None)
  assert_true(!list.scroll_y().is_nan() && list.scroll_y() >= 0.0)

  // Insert pre-pinned key 999 at the very end (offscreen) -> immediately mounts because pinned
  items.push(make_row(999, "Late pinned", 0.0))
  ignore(list.sync_layout_from_root(wrapper_layout, 300.0, 200.0, measurer))
  let p999_info = list.mounted_row_info(999).unwrap()

  // Reposition block [0..2) to index 6 -> pinned row 0 survives with same scope
  items.reposition(0, 6, limit=2)
  ignore(list.sync_layout_from_root(wrapper_layout, 300.0, 200.0, measurer))
  assert_eq(list.index_of_key(0), Some(6))
  assert_eq(list.mounted_row_info(0).unwrap().scope_id, row0_before.scope_id)

  // Full sort_self descending by id -> pinned rows 0 & 999 keep identical scopes and move to new indices
  items.sort_self((a, b) => b.id - a.id)
  ignore(list.sync_layout_from_root(wrapper_layout, 300.0, 200.0, measurer))
  assert_eq(list.key_at(0), Some(999))
  assert_eq(list.key_at(list.item_count() - 1), Some(0))
  assert_eq(list.mounted_row_info(999).unwrap().scope_id, p999_info.scope_id)
  assert_eq(list.mounted_row_info(0).unwrap().scope_id, row0_before.scope_id)
  assert_eq(mount_counts.get(0), Some(1))
  assert_eq(mount_counts.get(999), Some(1))

  // Removing pinned key 999 from items unmounts its scope cleanly
  ignore(items.shift())
  ignore(list.sync_layout_from_root(wrapper_layout, 300.0, 200.0, measurer))
  assert_eq(list.mounted_row_info(999), None)

  list.dispose()
  owner.dispose()
  assert_all_clean(rt, layout, scene, router, measurer)
}

///|
test "DEF-01 regression: QueueScheduler cross-patch reintroduction and delete-after-set maintain single-authority consistency" {
  let rt = @delta.Runtime::new()
  let scheduler = @delta.QueueScheduler::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let owner = rt.create_scope()
  let text_style = @layout.TextStyle::default()

  let items = owner.with_scope(() => {
    @delta.rx_list(rt, [
      make_row(0, "row-0-v1", 24.0),
      make_row(1, "row-1-v1", 24.0),
      make_row(2, "row-2-v1", 24.0),
      make_row(3, "row-3-v1", 24.0),
    ])
  })
  let mount_counts : Map[Int32, Int32] = Map([])
  let observed_labels : Map[Int32, Array[String]] = Map([])
  let row_text_nodes : Map[Int32, @layout.LayoutNodeId] = Map([])
  let list = @virtual.VirtualList::try_new(
    rt,
    layout,
    scene,
    items,
    owner~,
    config=@virtual.VirtualListConfig::new(
      viewport_width=240.0,
      viewport_height=120.0,
      default_row_height=24.0,
      overscan=1,
    ),
    key_of=r => r.id,
    estimate_height=Some(r => r.height),
    render_row=ctx => {
      let prev = mount_counts.get(ctx.key).unwrap_or(0)
      mount_counts.set(ctx.key, prev + 1)
      let log : Array[String] = []
      observed_labels.set(ctx.key, log)
      let box_scene = ctx.scene.create_node(
        visual=@locus.NodeVisual::from_box(
          @locus.BoxVisual::solid(@locus.Color::white()),
        ),
        scope=ctx.scope,
      )
      let text_scene = ctx.scene.create_node(
        visual=@locus.NodeVisual::from_text_run(
          @locus.TextRunVisual::new(@locus.Color::black()),
        ),
        scope=ctx.scope,
      )
      ignore(ctx.scene.append_child(ctx.row_scene, box_scene))
      ignore(ctx.scene.append_child(box_scene, text_scene))
      let box_layout = ctx.layout.create_node(
        style=@layout.block_style()
        .with_height(@layout.px(ctx.item.peek().height))
        .with_flex_shrink(0.0),
        user_tag=box_scene.to_u64(),
        owner=ctx.scope,
      )
      let text_layout = ctx.layout.create_text_node(
        ctx.item.peek().label,
        text_style~,
        style=@layout.block_style().with_flex_shrink(0.0),
        user_tag=text_scene.to_u64(),
        owner=ctx.scope,
      )
      ignore(ctx.layout.append_child(ctx.row_layout, box_layout))
      ignore(ctx.layout.append_child(box_layout, text_layout))
      row_text_nodes.set(ctx.key, text_layout)
      ignore(
        ctx.layout.bind_style(box_layout, scheduler~, () => {
          @layout.block_style()
          .with_height(@layout.px(ctx.item.get().height))
          .with_flex_shrink(0.0)
        }),
      )
      ignore(
        ctx.layout.bind_text(text_layout, scheduler~, () => {
          (ctx.item.get().label, text_style)
        }),
      )
      ignore(
        @delta.autorun_with_options(ctx.runtime, scheduler~, _ => {
          log.push(ctx.item.get().label)
        }),
      )
    },
    scheduler~,
  ).unwrap()
  scheduler.flush()
  ignore(list.sync_layout(measurer))

  let r0_scope = list.mounted_row_info(0).unwrap().scope_id
  let r1_scope = list.mounted_row_info(1).unwrap().scope_id
  let r2_scope = list.mounted_row_info(2).unwrap().scope_id

  // 1) Same batch: Splice removes key 0, then SetAt reintroduces key 0 with new label & height
  ignore(items.splice(0, 1))
  items.set(0, make_row(0, "row-0-v2-reintroduced", 52.0))
  scheduler.flush()
  ignore(list.sync_layout(measurer))
  assert_eq(list.mounted_row_info(0).unwrap().scope_id, r0_scope)
  assert_eq(mount_counts.get(0), Some(1))
  assert_eq(layout.text(row_text_nodes.get(0).unwrap()), Some("row-0-v2-reintroduced"))
  assert_eq(list.row_height(0), Some(52.0))
  assert_eq(
    layout.committed_frame(list.mounted_row_info(0).unwrap().row_layout).unwrap().rect().height(),
    52.0,
  )

  // 2) Same batch: SetAt replaces key 2 with temp key 99, then SetAt reintroduces key 2
  items.set(1, make_row(99, "temp-99", 24.0))
  items.set(1, make_row(2, "row-2-v2-reintroduced", 44.0))
  scheduler.flush()
  ignore(list.sync_layout(measurer))
  assert_eq(list.mounted_row_info(2).unwrap().scope_id, r2_scope)
  assert_eq(mount_counts.get(2), Some(1))
  assert_eq(layout.text(row_text_nodes.get(2).unwrap()), Some("row-2-v2-reintroduced"))
  assert_eq(list.row_height(1), Some(44.0))

  // 3) Same batch: Clear + Splice + SetAt reintroduces mounted key 0 and key 2
  items.clear()
  ignore(
    items.splice(0, 0, inserted=[
      make_row(0, "row-0-v3-after-clear", 36.0),
      make_row(88, "temp-88", 24.0),
    ]),
  )
  items.set(1, make_row(2, "row-2-v3-after-clear", 30.0))
  scheduler.flush()
  ignore(list.sync_layout(measurer))
  assert_eq(list.mounted_row_info(0).unwrap().scope_id, r0_scope)
  assert_eq(list.mounted_row_info(2).unwrap().scope_id, r2_scope)
  assert_eq(mount_counts.get(0), Some(1))
  assert_eq(mount_counts.get(2), Some(1))
  assert_eq(layout.text(row_text_nodes.get(0).unwrap()), Some("row-0-v3-after-clear"))
  assert_eq(layout.text(row_text_nodes.get(2).unwrap()), Some("row-2-v3-after-clear"))
  assert_eq(list.row_height(0), Some(36.0))
  assert_eq(list.row_height(1), Some(30.0))
  assert_eq(list.mounted_row_info(1), None)
  ignore(r1_scope)

  // 4) Same batch: SetAt mutates mounted key 2, then Splice deletes key 2 -> zero spurious update on key 2!
  let r2_updates_before_delete = observed_labels.get(2).unwrap().length()
  items.set(1, make_row(2, "row-2-should-never-notify", 99.0))
  ignore(items.splice(1, 1))
  scheduler.flush()
  ignore(list.sync_layout(measurer))
  assert_eq(list.mounted_row_info(2), None)
  assert_eq(observed_labels.get(2).unwrap().length(), r2_updates_before_delete)

  list.dispose()
  owner.dispose()
  assert_all_clean(rt, layout, scene, router, measurer)
}

///|
test "DEF-01 regression: direct apply_patch synchronous effects observe fully committed list state without tearing" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let owner = rt.create_scope()

  let items = owner.with_scope(() => {
    @delta.rx_list(rt, [
      make_row(0, "r0", 24.0),
      make_row(1, "r1", 24.0),
      make_row(2, "r2", 24.0),
      make_row(3, "r3", 24.0),
      make_row(4, "r4", 24.0),
      make_row(5, "r5", 24.0),
    ])
  })
  let list_ref : Ref[@virtual.VirtualList[TestRow, Int32]?] = { val: None }
  let seen_counts : Array[Int32] = []
  let seen_tail_indices : Array[Int32?] = []
  let seen_scrolls : Array[Double] = []
  let seen_offsets : Array[Double] = []
  let seen_key2_consistent : Array[Bool] = []
  let effect_runs : Ref[Int32] = { val: 0 }

  let list = @virtual.VirtualList::try_new(
    rt,
    layout,
    scene,
    items,
    owner~,
    config=@virtual.VirtualListConfig::new(
      viewport_width=200.0,
      viewport_height=72.0,
      default_row_height=24.0,
      overscan=1,
    ),
    key_of=r => r.id,
    estimate_height=Some(r => r.height),
    render_row=ctx => {
      let box_scene = ctx.scene.create_node(
        visual=@locus.NodeVisual::from_box(
          @locus.BoxVisual::solid(@locus.Color::white()),
        ),
        scope=ctx.scope,
      )
      ignore(ctx.scene.append_child(ctx.row_scene, box_scene))
      let box_layout = ctx.layout.create_node(
        style=@layout.block_style()
        .with_height(@layout.px(ctx.item.peek().height))
        .with_flex_shrink(0.0),
        user_tag=box_scene.to_u64(),
        owner=ctx.scope,
      )
      ignore(ctx.layout.append_child(ctx.row_layout, box_layout))
      ignore(
        ctx.layout.bind_style(box_layout, () => {
          @layout.block_style()
          .with_height(@layout.px(ctx.item.get().height))
          .with_flex_shrink(0.0)
        }),
      )
      if ctx.key == 2 {
        ignore(
          @delta.autorun(ctx.runtime, () => {
            let item = ctx.item.get()
            let idx = ctx.index.get()
            ignore(item)
            match list_ref.val {
              Some(l) => {
                effect_runs.val += 1
                seen_counts.push(l.item_count())
                seen_tail_indices.push(l.index_of_key(5))
                seen_scrolls.push(l.scroll_y())
                seen_offsets.push(l.row_offset(idx))
                let info_ok = match l.mounted_row_info(2) {
                  Some(info) =>
                    l.index_of_key(2) == Some(idx) &&
                    info.index == idx &&
                    info.top == l.row_offset(idx)
                  None => false
                }
                seen_key2_consistent.push(info_ok)
              }
              None => ()
            }
          }),
        )
      }
    },
  ).unwrap()
  list_ref.val = Some(list)
  ignore(list.set_scroll_y(48.0)) // anchored at row 2 (offset 48.0)
  ignore(list.sync_layout(measurer))

  // 1) Direct apply_patch(Splice): replace key 2 with [key 100, key 2] -> count=7, tail key 5 at idx 6, scroll anchored
  assert_eq(
    list.apply_patch(
      @delta.ListPatch::Splice(
        start=2,
        delete_count=1,
        deleted=[make_row(2, "r2", 24.0)],
        inserted=[make_row(100, "pre-2", 30.0), make_row(2, "r2-spliced", 24.0)],
      ),
    ),
    Ok(()),
  )
  assert_eq(effect_runs.val, 1) // Batched: item + index change runs effect ONCE, not twice!
  assert_eq(seen_counts, [7])
  assert_eq(seen_tail_indices, [Some(6)])
  assert_eq(seen_scrolls, [78.0]) // 48.0 + 30.0
  assert_eq(seen_offsets, [78.0])
  assert_eq(seen_key2_consistent, [true])

  // 2) Direct apply_patch(SetAt): update key 2 height & label -> consistent post-commit scroll/offset
  assert_eq(
    list.apply_patch(
      @delta.ListPatch::SetAt(
        index=3,
        old_value=make_row(2, "r2-spliced", 24.0),
        new_value=make_row(2, "r2-set", 40.0),
      ),
    ),
    Ok(()),
  )
  assert_eq(effect_runs.val, 2)
  assert_eq(seen_counts, [7, 7])
  assert_eq(seen_scrolls, [78.0, 78.0])
  assert_eq(seen_offsets, [78.0, 78.0])
  assert_eq(seen_key2_consistent, [true, true])

  // 3) Direct apply_patch(ReplaceAll): prepend a 50px row above key 2 -> consistent post-anchor scroll_y & offset
  assert_eq(
    list.apply_patch(
      @delta.ListPatch::ReplaceAll(
        old_items=[],
        new_items=[
          make_row(200, "new-head", 50.0),
          make_row(2, "r2-replaced", 40.0),
          make_row(5, "r5-tail", 120.0),
        ],
      ),
    ),
    Ok(()),
  )
  assert_eq(effect_runs.val, 3)
  assert_eq(seen_counts, [7, 7, 3])
  assert_eq(seen_tail_indices, [Some(6), Some(6), Some(2)])
  assert_eq(seen_scrolls, [78.0, 78.0, 50.0])
  assert_eq(seen_offsets, [78.0, 78.0, 50.0])
  assert_eq(seen_key2_consistent, [true, true, true])

  list.dispose()
  owner.dispose()
  assert_all_clean(rt, layout, scene, router, measurer)
}

///|
test "REQ-06: VirtualList prunes stale pinned_keys across Splice, SetAt, ReplaceAll, and Clear without ghost resurrection" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let owner = rt.create_scope()
  let text_style = @layout.TextStyle::default()

  let initial : Array[TestRow] = []
  for i = 0; i < 30; i = i + 1 {
    initial.push(make_row(i, "Row-\{i}", 24.0))
  }
  let items = owner.with_scope(() => @delta.rx_list(rt, initial))
  let mount_counts : Map[Int32, Int32] = Map([])
  let list = @virtual.VirtualList::try_new(
    rt,
    layout,
    scene,
    items,
    owner~,
    config=@virtual.VirtualListConfig::new(
      viewport_width=240.0,
      viewport_height=96.0,
      default_row_height=24.0,
      overscan=1,
    ),
    key_of=r => r.id,
    render_row=make_text_row_renderer(mount_counts, text_style, None),
  ).unwrap()
  ignore(list.sync_layout(measurer))

  // Scroll to bottom so low-index keys are offscreen unless pinned.
  ignore(list.set_scroll_y(480.0))
  ignore(list.sync_layout(measurer))

  // 1) Splice deletion prunes deleted pinned key (1), preserves surviving pin (2),
  //    and simultaneous delete+reinsert of same key (3) preserves its pin.
  assert_true(list.pin_key(1))
  assert_true(list.pin_key(2))
  assert_true(list.pin_key(3))
  assert_eq(list.pinned_count(), 3)
  ignore(items.splice(1, 1))
  assert_false(list.is_pinned(1))
  assert_true(list.is_pinned(2))
  assert_true(list.is_pinned(3))
  assert_eq(list.pinned_count(), 2)
  // Re-insert key 1 offscreen at index 0 -> must NOT resurrect as pinned!
  ignore(items.splice(0, 0, inserted=[make_row(1, "Reborn-1", 24.0)]))
  assert_false(list.is_pinned(1))
  assert_eq(list.mounted_row_info(1), None)
  // Simultaneous splice replacing key 3 with key 3 preserves pin on 3.
  let idx3 = list.index_of_key(3).unwrap()
  ignore(items.splice(idx3, 1, inserted=[make_row(3, "Replaced-SameKey-3", 24.0)]))
  assert_true(list.is_pinned(3))

  // 2) SetAt changing key prunes old pinned key (3), while same-key SetAt preserves pin (2).
  let idx2 = list.index_of_key(2).unwrap()
  items.set(idx2, make_row(2, "Updated-SameKey-2", 24.0))
  assert_true(list.is_pinned(2))
  let idx3b = list.index_of_key(3).unwrap()
  items.set(idx3b, make_row(300, "SwappedKey-300", 24.0))
  assert_false(list.is_pinned(3))
  assert_true(list.is_pinned(2))
  assert_eq(list.pinned_count(), 1)
  // Re-insert key 3 offscreen at index 0 -> must NOT resurrect as pinned!
  ignore(items.splice(0, 0, inserted=[make_row(3, "Reborn-3", 24.0)]))
  assert_false(list.is_pinned(3))
  assert_eq(list.mounted_row_info(3), None)

  // 3) ReplaceAll prunes dropped pinned key (4) while retaining surviving pinned key (2).
  assert_true(list.pin_key(4))
  assert_eq(list.pinned_count(), 2)
  let next_rows : Array[TestRow] = []
  for i = 0; i < 25; i = i + 1 {
    let k = if i == 4 { 400 } else { i }
    next_rows.push(make_row(k, "Next-\{k}", 24.0))
  }
  items.replace_data(next_rows)
  assert_false(list.is_pinned(4))
  assert_true(list.is_pinned(2))
  assert_eq(list.pinned_count(), 1)
  // Re-insert key 4 offscreen at index 0 -> must NOT resurrect as pinned!
  ignore(items.splice(0, 0, inserted=[make_row(4, "Reborn-4", 24.0)]))
  assert_false(list.is_pinned(4))
  assert_eq(list.mounted_row_info(4), None)

  // 4) Clear empties pinned_keys completely and re-inserting old key 2 offscreen does not resurrect pin.
  items.clear()
  assert_false(list.is_pinned(2))
  assert_eq(list.pinned_count(), 0)
  let rebuilt : Array[TestRow] = []
  for i = 0; i < 25; i = i + 1 {
    rebuilt.push(make_row(i, "Rebuilt-\{i}", 24.0))
  }
  items.replace_data(rebuilt)
  ignore(list.set_scroll_y(400.0))
  ignore(list.sync_layout(measurer))
  assert_false(list.is_pinned(2))
  assert_eq(list.mounted_row_info(2), None)

  list.dispose()
  owner.dispose()
  assert_all_clean(rt, layout, scene, router, measurer)
}


///|
test "M-03.1 E-01 VirtualList::scroll_index_into_view: in-view zero jitter, above/below alignment, variable heights, oversized row, bounds, zero viewport, and disposed safety" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let owner = rt.create_scope()

  // Variable heights via FenwickHeights:
  // idx 0: [0, 30)      h=30
  // idx 1: [30, 80)     h=50
  // idx 2: [80, 100)    h=20
  // idx 3: [100, 140)   h=40
  // idx 4: [140, 290)   h=150 (oversized > viewport_height 100)
  // idx 5: [290, 320)   h=30
  // idx 6: [320, 380)   h=60
  let initial : Array[TestRow] = [
    make_row(0, "r0", 30.0),
    make_row(1, "r1", 50.0),
    make_row(2, "r2", 20.0),
    make_row(3, "r3", 40.0),
    make_row(4, "r4-tall", 150.0),
    make_row(5, "r5", 30.0),
    make_row(6, "r6", 60.0),
  ]
  let items = owner.with_scope(() => @delta.rx_list(rt, initial))
  let list = @virtual.VirtualList::try_new(
    rt,
    layout,
    scene,
    items,
    owner~,
    config=@virtual.VirtualListConfig::new(
      viewport_width=200.0,
      viewport_height=100.0,
      default_row_height=24.0,
      overscan=1,
    ),
    key_of=r => r.id,
    estimate_height=Some(r => r.height),
    render_row=_ => (),
  ).unwrap()

  // 1) Out-of-bounds indices return false without touching scroll_y.
  assert_eq(list.scroll_y(), 0.0)
  assert_false(list.scroll_index_into_view(-1))
  assert_false(list.scroll_index_into_view(7))
  assert_false(list.scroll_index_into_view(100))
  assert_eq(list.scroll_y(), 0.0)

  // 2) Rows completely inside [0, 100] (exact top, middle, exact bottom) cause zero jitter.
  assert_true(list.scroll_index_into_view(0))
  assert_eq(list.scroll_y(), 0.0)
  assert_true(list.scroll_index_into_view(1))
  assert_eq(list.scroll_y(), 0.0)
  assert_true(list.scroll_index_into_view(2))
  assert_eq(list.scroll_y(), 0.0)

  // 3) Row below viewport (idx 3: [100, 140)) aligns bottom to viewport bottom -> scroll_y = 40.
  assert_true(list.scroll_index_into_view(3))
  assert_eq(list.scroll_y(), 40.0)
  // Calling again when already fully visible [40, 140] produces zero jitter.
  assert_true(list.scroll_index_into_view(3))
  assert_eq(list.scroll_y(), 40.0)
  assert_true(list.scroll_index_into_view(2))
  assert_eq(list.scroll_y(), 40.0)

  // 4) Partially clipped at top (idx 1: [30, 80) when scroll_y=40) aligns top -> scroll_y = 30.
  assert_true(list.scroll_index_into_view(1))
  assert_eq(list.scroll_y(), 30.0)

  // 5) Partially clipped at bottom (idx 3: [100, 140) when scroll_y=30 -> bottom 140 > 130) aligns bottom -> 40.
  assert_true(list.scroll_index_into_view(3))
  assert_eq(list.scroll_y(), 40.0)

  // 6) Oversized row (idx 4: [140, 290), h=150 > vh=100) aligns top -> scroll_y = 140.
  assert_true(list.scroll_index_into_view(4))
  assert_eq(list.scroll_y(), 140.0)
  // Repeated call stays pinned at top with zero jitter.
  assert_true(list.scroll_index_into_view(4))
  assert_eq(list.scroll_y(), 140.0)

  // 7) Jump below oversized row to last row (idx 6: [320, 380)) -> bottom-aligned at 280.
  assert_true(list.scroll_index_into_view(6))
  assert_eq(list.scroll_y(), 280.0)
  assert_true(list.mounted_row_info(6) is Some(_))

  // 8) Oversized row approached from below (scroll_y=280, idx 4 top=140 < 280) aligns top -> 140.
  assert_true(list.scroll_index_into_view(4))
  assert_eq(list.scroll_y(), 140.0)

  // 9) Live FenwickHeights mutation updates prefix sum before scroll_index_into_view.
  // Change idx 0 from 30 -> 50 (+20), so idx 5 shifts from [290, 320) to [310, 340).
  assert_true(list.update_row_height(0, 50.0))
  assert_eq(list.row_offset(5), 310.0)
  assert_true(list.scroll_index_into_view(5))
  assert_eq(list.scroll_y(), 240.0) // 310 + 30 - 100 = 240

  // 10) Scroll back to idx 0 (completely above viewport) -> aligns top at 0.
  assert_true(list.scroll_index_into_view(0))
  assert_eq(list.scroll_y(), 0.0)

  // 11) Zero viewport height safely returns false without altering scroll_y.
  ignore(list.set_scroll_y(45.0))
  list.set_viewport_size(200.0, 0.0)
  assert_false(list.scroll_index_into_view(0))
  assert_eq(list.scroll_y(), 45.0)
  list.set_viewport_size(200.0, 100.0)

  // 12) Empty list returns false safely.
  items.clear()
  assert_false(list.scroll_index_into_view(0))
  assert_eq(list.scroll_y(), 0.0)

  // 13) Disposed VirtualList returns false safely.
  list.dispose()
  assert_false(list.scroll_index_into_view(0))

  owner.dispose()
  assert_all_clean(rt, layout, scene, router, measurer)
}
