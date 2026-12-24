///|
fn make_row_height_box(
  rctx : @virtual.VirtualRowCtx[String, Int32],
  height : Double,
) -> Unit {
  let child = rctx.layout.create_node(
    style=@layout.block_style().with_height(@layout.px(height)),
    owner=rctx.scope,
  )
  ignore(rctx.layout.append_child(rctx.row_layout, child))
}

///|
fn make_wrapping_text_row(
  rctx : @virtual.VirtualRowCtx[String, Int32],
  text : String,
) -> Unit {
  let child_scene = rctx.scene.create_node(
    visual=@locus.NodeVisual::from_text_run(
      @locus.TextRunVisual::new(@locus.Color::black()),
    ),
    scope=rctx.scope,
  )
  let child_layout = rctx.layout.create_text_node(
    text,
    text_style=@layout.TextStyle::default(),
    style=@layout.block_style().with_width(@layout.percent(1.0)),
    user_tag=child_scene.to_u64(),
    owner=rctx.scope,
  )
  ignore(rctx.scene.append_child(rctx.row_scene, child_scene))
  ignore(rctx.layout.append_child(rctx.row_layout, child_layout))
}

///|
test "REQ-01: scope() and max_height_convergence_passes() on VirtualList, VirtualTable, and VirtualTree" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let owner = rt.create_scope()

  let items = owner.with_scope(() => @delta.rx_list(rt, ["a", "b"]))
  let list_zero = @virtual.VirtualList::try_new(
    rt,
    layout,
    scene,
    items,
    owner~,
    config=@virtual.VirtualListConfig::new(
      viewport_width=200.0,
      viewport_height=100.0,
      max_height_convergence_passes=0,
    ),
    key_of=s => s,
    render_row=_r => (),
  ).unwrap()
  assert_true(list_zero.scope().is_alive())
  assert_eq(list_zero.max_height_convergence_passes(), 0)

  let list_clamped = @virtual.VirtualList::try_new(
    rt,
    layout,
    scene,
    items,
    owner~,
    config=@virtual.VirtualListConfig::new(
      viewport_width=200.0,
      viewport_height=100.0,
      max_height_convergence_passes=99,
    ),
    key_of=s => s,
    render_row=_r => (),
  ).unwrap()
  assert_eq(list_clamped.max_height_convergence_passes(), 4)

  let table = @virtual.VirtualTable::try_new(
    rt,
    layout,
    scene,
    items,
    columns=[@virtual.TableColumn::new(id="c1", width=120.0)],
    owner~,
    config=@virtual.VirtualTableConfig::new(
      viewport_width=200.0,
      viewport_height=120.0,
      header_height=28.0,
      max_height_convergence_passes=3,
    ),
    key_of=s => s,
    render_cell=_c => (),
  ).unwrap()
  assert_true(table.scope().is_alive())
  assert_eq(table.max_height_convergence_passes(), 3)

  let tree = @virtual.VirtualTree::try_new(
    rt,
    layout,
    scene,
    roots=[@virtual.TreeNodeInput::new(key=1, data="root")],
    owner~,
    config=@virtual.VirtualTreeConfig::new(
      viewport_width=200.0,
      viewport_height=120.0,
      max_height_convergence_passes=1,
    ),
    render_row=_r => (),
  ).unwrap()
  assert_true(tree.scope().is_alive())
  assert_eq(tree.max_height_convergence_passes(), 1)

  owner.dispose()
  assert_false(list_zero.scope().is_alive())
  assert_false(table.scope().is_alive())
  assert_false(tree.scope().is_alive())
  scene.dispose()
  assert_true(layout.diagnostics().is_clean())
  assert_true(scene.diagnostics().is_strictly_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "REQ-01: bind_viewport_size with QueueScheduler, rebind disposal, VirtualTable header deduction, and VirtualTree scheduler passthrough" {
  let rt = @delta.Runtime::new()
  let sched = @delta.QueueScheduler::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let owner = rt.create_scope()

  let w_atom = owner.with_scope(() => @delta.atom(rt, 300.0))
  let h_atom = owner.with_scope(() => @delta.atom(rt, 200.0))
  let w2_atom = owner.with_scope(() => @delta.atom(rt, 420.0))
  let h2_atom = owner.with_scope(() => @delta.atom(rt, 260.0))

  let items = owner.with_scope(() => @delta.rx_list(rt, ["r0", "r1", "r2"]))
  let list = @virtual.VirtualList::try_new(
    rt,
    layout,
    scene,
    items,
    owner~,
    config=@virtual.VirtualListConfig::new(
      viewport_width=100.0,
      viewport_height=100.0,
    ),
    key_of=s => s,
    render_row=_r => (),
    scheduler=sched,
  ).unwrap()

  let old_getter_runs : Ref[Int32] = Ref(0)
  let effects_before_bind = rt.diagnostics().active_effects
  list.bind_viewport_size(
    () => {
      old_getter_runs.val = old_getter_runs.val + 1
      (w_atom.get(), h_atom.get())
    },
    scheduler=sched,
  )
  assert_eq(list.viewport_width(), 300.0)
  assert_eq(list.viewport_height(), 200.0)
  assert_eq(rt.diagnostics().active_effects, effects_before_bind + 1)
  assert_eq(old_getter_runs.val, 1)

  // Scheduled update defers until sched.flush().
  w_atom.set(340.0)
  assert_eq(list.viewport_width(), 300.0)
  sched.flush()
  assert_eq(list.viewport_width(), 340.0)
  assert_eq(old_getter_runs.val, 2)

  // Rebind must dispose previous effect immediately (active_effects unchanged, old getter never runs again).
  list.bind_viewport_size(() => (w2_atom.get(), h2_atom.get()), scheduler=sched)
  assert_eq(rt.diagnostics().active_effects, effects_before_bind + 1)
  assert_eq(list.viewport_width(), 420.0)
  assert_eq(list.viewport_height(), 260.0)
  w_atom.set(500.0)
  sched.flush()
  assert_eq(old_getter_runs.val, 2)
  assert_eq(list.viewport_width(), 420.0)

  // VirtualTable::bind_viewport_size must route through VirtualTable::set_viewport_size
  // (deducting header_height and syncing horizontal header scroll).
  let table = @virtual.VirtualTable::try_new(
    rt,
    layout,
    scene,
    items,
    columns=[
      @virtual.TableColumn::new(id="a", width=260.0),
      @virtual.TableColumn::new(id="b", width=260.0),
    ],
    owner~,
    config=@virtual.VirtualTableConfig::new(
      viewport_width=200.0,
      viewport_height=140.0,
      header_height=30.0,
    ),
    key_of=s => s,
    render_cell=_c => (),
    scheduler=sched,
  ).unwrap()
  ignore(table.set_scroll_x(200.0))
  assert_eq(table.scroll_x(), 200.0)
  assert_eq(
    scene.scroll_offset(table.header_viewport_scene()),
    Some(@locus.Vec2::new(200.0, 0.0)),
  )

  let table_old_runs : Ref[Int32] = Ref(0)
  let effects_before_table_bind = rt.diagnostics().active_effects
  table.bind_viewport_size(
    () => {
      table_old_runs.val = table_old_runs.val + 1
      (w_atom.get(), h_atom.get())
    },
    scheduler=sched,
  )
  // w_atom is 500.0, total_columns_width is 520.0 -> max_scroll_x clamps to 20.0 and header syncs!
  assert_eq(table.viewport_width(), 500.0)
  assert_eq(table.viewport_height(), 200.0)
  assert_eq(table.body_viewport_height(), 170.0)
  assert_eq(table.scroll_x(), 20.0)
  assert_eq(
    scene.scroll_offset(table.header_viewport_scene()),
    Some(@locus.Vec2::new(20.0, 0.0)),
  )
  // Rebind VirtualTable disposes previous effect.
  table.bind_viewport_size(
    () => (w2_atom.get(), h2_atom.get()),
    scheduler=sched,
  )
  assert_eq(rt.diagnostics().active_effects, effects_before_table_bind + 1)
  assert_eq(table.viewport_width(), 420.0)
  assert_eq(table.viewport_height(), 260.0)
  assert_eq(table.body_viewport_height(), 230.0)
  w_atom.set(280.0)
  sched.flush()
  assert_eq(table_old_runs.val, 1)

  // VirtualTree keeps its private projection <-> inner_list bridge synchronous
  // so imperative expand/replace_roots/update_node_data immediately update
  // visible_count/visible_index_of, while bind_viewport_size batches on scheduler.
  let tree = @virtual.VirtualTree::try_new(
    rt,
    layout,
    scene,
    roots=[
      @virtual.TreeNodeInput::new(key=1, data="root", expanded=false, children=[
        @virtual.TreeNodeInput::new(key=2, data="child-1"),
        @virtual.TreeNodeInput::new(key=3, data="child-2"),
      ]),
    ],
    owner~,
    config=@virtual.VirtualTreeConfig::new(
      viewport_width=180.0,
      viewport_height=120.0,
    ),
    render_row=_r => (),
  ).unwrap()
  assert_eq(tree.visible_count(), 1)
  assert_eq(tree.expand(1), Ok(true))
  assert_eq(tree.visible_count(), 3)
  assert_eq(tree.visible_index_of(3), Some(2))

  tree.bind_viewport_size(() => (w2_atom.get(), h2_atom.get()), scheduler=sched)
  assert_eq(tree.viewport_width(), 420.0)
  assert_eq(tree.viewport_height(), 260.0)
  w2_atom.set(360.0)
  h2_atom.set(220.0)
  sched.flush()
  assert_eq(tree.viewport_width(), 360.0)
  assert_eq(tree.viewport_height(), 220.0)

  // Disposing list and then calling bind_viewport_size must be a no-op with 0 leaked effects.
  list.dispose()
  let after_list_dispose = rt.diagnostics().active_effects
  list.bind_viewport_size(() => (100.0, 100.0))
  assert_eq(rt.diagnostics().active_effects, after_list_dispose)

  owner.dispose()
  scene.dispose()
  assert_true(layout.diagnostics().is_clean())
  assert_true(scene.diagnostics().is_strictly_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "REQ-01: target-aware scroll_index_into_view prevents bottom clipping on unmeasured tall rows, in-view tall rows, oversized rows, and missing-key fallback" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let owner = rt.create_scope()

  let data : Array[String] = []
  for i = 0; i < 40; i = i + 1 {
    data.push("row-" + i.to_string())
  }
  let items = owner.with_scope(() => @delta.rx_list(rt, data))
  let key_index = fn(s : String) -> Int32 {
    // Parse suffix after "row-"
    let mut acc : Int32 = 0
    for i = 4; i < s.length(); i = i + 1 {
      let c = s.code_unit_at(i).to_int()
      if c >= 48 && c <= 57 {
        acc = acc * 10 + (c - 48)
      }
    }
    acc
  }

  let list = @virtual.VirtualList::try_new(
    rt,
    layout,
    scene,
    items,
    owner~,
    config=@virtual.VirtualListConfig::new(
      viewport_width=320.0,
      viewport_height=160.0,
      default_row_height=24.0,
      overscan=1,
      max_height_convergence_passes=3,
    ),
    key_of=key_index,
    render_row=rctx => {
      let idx = rctx.key
      let h = if idx == 5 {
        96.0
      } else if idx == 25 {
        110.0
      } else if idx == 35 {
        220.0 // Taller than viewport (160.0) -> top-aligned
      } else {
        24.0
      }
      make_row_height_box(rctx, h)
    },
  ).unwrap()

  // Case 1: Row 5 is initially estimated to be inside [0, 160] (top=120, h=24, bottom=144).
  // scroll_index_into_view(5) keeps scroll_y=0.0 initially, but records pending key 5 so
  // when sync_layout measures row 5 as 96.0 (bottom=216 > 160), scroll_y advances to 56.0!
  assert_true(list.scroll_index_into_view(5))
  assert_eq(list.scroll_y(), 0.0)
  ignore(list.sync_layout(measurer))
  let top5 = list.row_offset(5)
  let h5 = list.row_height(5).unwrap()
  assert_eq(h5, 96.0)
  assert_true(top5 >= list.scroll_y())
  assert_true(top5 + h5 <= list.scroll_y() + list.viewport_height())
  assert_eq(list.scroll_y(), 56.0)

  // Case 2: Jump to far unmeasured tall row 25 (estimated 24.0, actual 110.0).
  assert_true(list.scroll_index_into_view(25))
  ignore(list.sync_layout(measurer))
  let top25 = list.row_offset(25)
  let h25 = list.row_height(25).unwrap()
  assert_eq(h25, 110.0)
  assert_true(top25 >= list.scroll_y())
  assert_true(top25 + h25 <= list.scroll_y() + list.viewport_height())

  // Case 3: Jump to oversized row 35 (actual height 220.0 > viewport_height 160.0) -> top-aligned.
  assert_true(list.scroll_index_into_view(35))
  ignore(list.sync_layout(measurer))
  let top35 = list.row_offset(35)
  let h35 = list.row_height(35).unwrap()
  assert_eq(h35, 220.0)
  assert_eq(list.scroll_y(), top35)

  // Case 4: Target key removed before sync_measured_heights -> clears pending key and falls back to anchor.
  ignore(list.set_scroll_y(0.0))
  assert_true(list.scroll_index_into_view(20))
  // Remove key 20 before layout/sync_measured_heights runs.
  let idx20 = list.index_of_key(20).unwrap()
  ignore(items.splice(idx20, 1))
  assert_true(list.index_of_key(20) is None)
  // Layout and sync_measured_heights must succeed cleanly without panicking.
  ignore(list.sync_layout(measurer))
  assert_true(list.scroll_y() >= 0.0 && list.scroll_y() <= list.max_scroll_y())

  // Case 5: Manual scroll / clear_pending_scroll_into_view cancels target lock.
  ignore(list.set_scroll_y(0.0))
  assert_true(list.scroll_index_into_view(10))
  list.clear_pending_scroll_into_view()
  ignore(list.sync_layout(measurer))

  // Case 6: ReplaceAll and Clear clear pending target key cleanly.
  assert_true(list.scroll_index_into_view(2))
  items.replace_data(["row-100", "row-101"])
  ignore(list.sync_layout(measurer))
  assert_eq(list.item_count(), 2)
  assert_true(list.scroll_index_into_view(1))
  items.clear()
  ignore(list.sync_layout(measurer))
  assert_eq(list.item_count(), 0)

  owner.dispose()
  ignore(layout.release_retired_shaped_texts(measurer))
  ignore(scene.drain_retired_shaped_texts())
  scene.dispose()
  ignore(scene.drain_retired_shaped_texts())
  measurer.assert_clean()
  assert_true(layout.diagnostics().is_clean())
  assert_true(scene.diagnostics().is_strictly_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "REQ-01: VirtualList::page_step_index handles empty, uniform, variable, oversized rows, and small viewports" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let owner = rt.create_scope()

  // Empty list -> -1
  let empty_items = owner.with_scope(() => @delta.rx_list(rt, ([] : Array[Int32])))
  let empty_list = @virtual.VirtualList::try_new(
    rt,
    layout,
    scene,
    empty_items,
    owner~,
    config=@virtual.VirtualListConfig::new(
      viewport_width=200.0,
      viewport_height=200.0,
    ),
    key_of=x => x,
    render_row=_r => (),
  ).unwrap()
  assert_eq(empty_list.page_step_index(0, 1), -1)
  assert_eq(empty_list.page_step_index(0, -1), -1)
  assert_eq(empty_list.page_step_index(0, 0), -1)

  // Uniform 20 rows of 24px, viewport_height=240px -> step = 216px = 9 rows.
  let arr : Array[Int32] = []
  for i = 0; i < 20; i = i + 1 {
    arr.push(i)
  }
  let items = owner.with_scope(() => @delta.rx_list(rt, arr))
  let list = @virtual.VirtualList::try_new(
    rt,
    layout,
    scene,
    items,
    owner~,
    config=@virtual.VirtualListConfig::new(
      viewport_width=200.0,
      viewport_height=240.0,
      default_row_height=24.0,
    ),
    key_of=x => x,
    render_row=_r => (),
  ).unwrap()
  assert_eq(list.page_step_index(0, 0), 0)
  assert_eq(list.page_step_index(-5, 0), 0)
  assert_eq(list.page_step_index(999, 0), 19)
  assert_eq(list.page_step_index(0, 1), 9)
  assert_eq(list.page_step_index(9, 1), 18)
  assert_eq(list.page_step_index(18, 1), 19)
  assert_eq(list.page_step_index(19, 1), 19)
  assert_eq(list.page_step_index(18, -1), 9)
  assert_eq(list.page_step_index(9, -1), 0)
  assert_eq(list.page_step_index(0, -1), 0)

  // Oversized row (row 3 has height 500.0 > step 216.0): must still make >= 1 row progress!
  assert_true(list.update_row_height(3, 500.0))
  assert_eq(list.page_step_index(3, 1), 4)
  assert_eq(list.page_step_index(4, -1), 3)

  // Tiny viewport where viewport_height <= default_row_height (step clamps to 1.0): still makes progress!
  list.set_viewport_size(200.0, 10.0)
  assert_eq(list.page_step_index(0, 1), 1)
  assert_eq(list.page_step_index(1, -1), 0)

  owner.dispose()
  scene.dispose()
  assert_true(layout.diagnostics().is_clean())
  assert_true(scene.diagnostics().is_strictly_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "REQ-01: VirtualTable::sync_measured_heights synchronizes header horizontal scroll when heights change" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let owner = rt.create_scope()

  let items = owner.with_scope(() => @delta.rx_list(rt, [0, 1, 2, 3, 4]))
  let table = @virtual.VirtualTable::try_new(
    rt,
    layout,
    scene,
    items,
    columns=[
      @virtual.TableColumn::new(id="c0", width=200.0),
      @virtual.TableColumn::new(id="c1", width=200.0),
    ],
    owner~,
    config=@virtual.VirtualTableConfig::new(
      viewport_width=240.0,
      viewport_height=160.0,
      header_height=28.0,
      default_row_height=24.0,
    ),
    key_of=x => x,
    render_cell=cctx => {
      let h = if cctx.key == 1 { 64.0 } else { 24.0 }
      let box = cctx.layout.create_node(
        style=@layout.block_style().with_height(@layout.px(h)),
        owner=cctx.scope,
      )
      ignore(cctx.layout.append_child(cctx.cell_layout, box))
    },
  ).unwrap()

  ignore(table.set_scroll_x(120.0))
  assert_eq(table.scroll_x(), 120.0)
  // Run one layout pass without sync_measured_heights, then call VirtualTable::sync_measured_heights directly.
  ignore(
    layout.compute_incremental(
      table.root_layout(),
      @layout.AvailableSpace::definite(240.0),
      @layout.AvailableSpace::definite(160.0),
      measurer,
    ),
  )
  // Perturb header scroll offset artificially to prove sync_measured_heights re-syncs header on changed > 0.
  ignore(
    scene.set_scroll_offset(
      table.header_viewport_scene(),
      @locus.Vec2::new(0.0, 0.0),
    ),
  )
  let changed = table.sync_measured_heights()
  assert_true(changed > 0)
  assert_eq(
    scene.scroll_offset(table.header_viewport_scene()),
    Some(@locus.Vec2::new(table.scroll_x(), 0.0)),
  )
  table.clear_pending_scroll_into_view()

  owner.dispose()
  ignore(layout.release_retired_shaped_texts(measurer))
  ignore(scene.drain_retired_shaped_texts())
  scene.dispose()
  ignore(scene.drain_retired_shaped_texts())
  measurer.assert_clean()
  assert_true(layout.diagnostics().is_clean())
  assert_true(scene.diagnostics().is_strictly_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "REQ-01: VirtualList single-call sync_layout converges wrapping text rows without overlap" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let owner = rt.create_scope()

  let msgs = [
    "Short line",
    "This is a longer English message that wraps across several lines inside a narrow virtual list viewport column.",
    "这是一段较长的中文与English混合消息内容，用于验证在窄列容器中的多行折行高度回写与无重叠收敛行为。",
    "Another short line",
  ]
  let items = owner.with_scope(() => @delta.rx_list(rt, msgs))
  let keys : Map[String, Int32] = Map([])
  for i = 0; i < msgs.length(); i = i + 1 {
    keys.set(msgs[i], i)
  }
  let list = @virtual.VirtualList::try_new(
    rt,
    layout,
    scene,
    items,
    owner~,
    config=@virtual.VirtualListConfig::new(
      viewport_width=240.0,
      viewport_height=300.0,
      default_row_height=20.0,
      max_height_convergence_passes=3,
    ),
    key_of=s => keys.get(s).unwrap(),
    render_row=rctx => make_wrapping_text_row(rctx, rctx.item.peek()),
  ).unwrap()

  let stats = list.sync_layout(measurer)
  assert_true(stats.updated_row_heights > 0)
  assert_true(list.row_height(1).unwrap() > 20.0)
  assert_true(list.row_height(2).unwrap() > 20.0)
  // Verify exact non-overlapping contiguous layout of all 4 rows.
  let mut cursor_y = 0.0
  for i = 0; i < 4; i = i + 1 {
    let info = list.mounted_row_info(i).unwrap()
    assert_eq(info.top, cursor_y)
    let committed_h = layout.committed_frame(info.row_layout).unwrap().rect().height()
    assert_true((info.height - committed_h).abs() < 1.0e-3)
    cursor_y = cursor_y + info.height
  }

  owner.dispose()
  ignore(layout.release_retired_shaped_texts(measurer))
  ignore(scene.drain_retired_shaped_texts())
  scene.dispose()
  ignore(scene.drain_retired_shaped_texts())
  measurer.assert_clean()
  assert_true(layout.diagnostics().is_clean())
  assert_true(scene.diagnostics().is_strictly_clean())
  assert_true(rt.diagnostics().is_clean())
}
