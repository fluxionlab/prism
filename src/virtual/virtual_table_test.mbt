///|
priv struct TableItem {
  id : Int32
  name : String
  size : Int32
  status : String
  height : Double
}

///|
fn make_table_item(
  id : Int32,
  name : String,
  size : Int32,
  status : String,
  height~ : Double = 24.0,
) -> TableItem {
  { id, name, size, status, height, }
}

///|
fn cell_text_for(item : TableItem, col_index : Int32) -> String {
  if col_index == 0 {
    "#\{item.id}"
  } else if col_index == 1 {
    item.name
  } else if col_index == 2 {
    "\{item.size}B"
  } else {
    item.status
  }
}

///|
fn assert_phys_edge_closed(
  left_rect : @layout.Rect,
  right_rect : @layout.Rect,
  parent_origin_x : Double,
  scale : Double,
) -> Unit raise {
  let left_right_px = ((parent_origin_x + left_rect.x() + left_rect.width()) *
  scale).round()
  let right_left_px = ((parent_origin_x + right_rect.x()) * scale).round()
  assert_eq(left_right_px, right_left_px)
}

///|
fn assert_phys_x_aligned(
  header_rect : @layout.Rect,
  body_rect : @layout.Rect,
  parent_origin_x : Double,
  scale : Double,
) -> Unit raise {
  let hdr_l = ((parent_origin_x + header_rect.x()) * scale).round()
  let hdr_r = ((parent_origin_x + header_rect.x() + header_rect.width()) * scale).round()
  let body_l = ((parent_origin_x + body_rect.x()) * scale).round()
  let body_r = ((parent_origin_x + body_rect.x() + body_rect.width()) * scale).round()
  assert_eq(hdr_l, body_l)
  assert_eq(hdr_r, body_r)
}

///|
test "VirtualTable column resize syncs header and mounted rows incrementally with horizontal scroll alignment" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let owner = rt.create_scope()

  let initial : Array[TableItem] = []
  for i = 0; i < 200; i = i + 1 {
    initial.push(make_table_item(i, "File-\{i}", i * 16, "OK"))
  }
  let items = owner.with_scope(() => @delta.rx_list(rt, initial))
  let columns = [
    @virtual.TableColumn::new(
      id="id",
      title="ID",
      width=60.0,
      min_width=40.0,
      resizable=false,
    ),
    @virtual.TableColumn::new(
      id="name",
      title="Name",
      width=140.0,
      min_width=60.0,
      max_width=Some(240.0),
    ),
    @virtual.TableColumn::new(
      id="size",
      title="Size",
      width=100.0,
      min_width=50.0,
    ),
    @virtual.TableColumn::new(
      id="status",
      title="Status",
      width=120.0,
      min_width=60.0,
    ),
  ]

  let row_mount_counts : Map[Int32, Int32] = Map([])
  let observed_name_widths : Array[Double] = []
  let config = @virtual.VirtualTableConfig::new(
    viewport_width=300.0,
    viewport_height=148.0, // header 28 + body 120 (5 visible rows)
    header_height=28.0,
    default_row_height=24.0,
    overscan=1,
  )
  let table = @virtual.VirtualTable::try_new(
    rt,
    layout,
    scene,
    items,
    columns~,
    owner~,
    config~,
    key_of=r => r.id,
    estimate_height=Some(r => r.height),
    render_header_cell=Some(ctx => {
      if ctx.column_id == "name" {
        ignore(
          @delta.autorun(ctx.runtime, () => {
            observed_name_widths.push(ctx.column_width.get())
          }),
        )
      }
      let box_s = ctx.scene.create_node(
        visual=@locus.NodeVisual::from_box(
          @locus.BoxVisual::solid(@locus.Color::white()),
        ),
        scope=ctx.scope,
      )
      ignore(ctx.scene.append_child(ctx.cell_scene, box_s))
      let box_l = ctx.layout.create_node(
        style=@layout.block_style()
          .with_height(@layout.px(28.0))
          .with_flex_shrink(0.0),
        user_tag=box_s.to_u64(),
        owner=ctx.scope,
      )
      ignore(ctx.layout.append_child(ctx.cell_layout, box_l))
    }),
    render_cell=ctx => {
      if ctx.column_index == 0 {
        let prev = row_mount_counts.get(ctx.key).unwrap_or(0)
        row_mount_counts.set(ctx.key, prev + 1)
      }
      let box_s = ctx.scene.create_node(
        visual=@locus.NodeVisual::from_box(
          @locus.BoxVisual::solid(@locus.Color::white()),
        ),
        scope=ctx.scope,
      )
      ignore(ctx.scene.append_child(ctx.cell_scene, box_s))
      let box_l = ctx.layout.create_node(
        style=@layout.block_style()
          .with_height(@layout.px(ctx.item.peek().height))
          .with_flex_shrink(0.0),
        user_tag=box_s.to_u64(),
        owner=ctx.scope,
      )
      ignore(ctx.layout.append_child(ctx.cell_layout, box_l))
    },
  ).unwrap()

  ignore(table.sync_layout(measurer))
  assert_eq(table.column_count(), 4)
  assert_eq(table.total_columns_width(), 420.0)
  assert_eq(table.content_width(), 420.0)
  assert_eq(table.body_viewport_height(), 120.0)
  assert_eq(table.max_scroll_x(), 120.0)
  assert_eq(table.total_height(), 4800.0)
  assert_eq(table.mounted_count(), 6) // rows 0..5 (5 visible + 1 bottom overscan)

  // Pin row 0, then scroll vertically to row 25 and horizontally by 80px.
  assert_true(table.pin_key(0))
  let row0_before = table.mounted_row_cells(0).unwrap()
  let (sx, sy) = table.set_scroll_offset(80.0, 600.0)
  assert_eq(sx, 80.0)
  assert_eq(sy, 600.0)
  ignore(table.sync_layout(measurer))

  // Header stays pinned vertically (y == 0) while horizontally synced via W_children (no double subtraction).
  assert_eq(
    scene.scroll_offset(table.header_viewport_scene()),
    Some(@locus.Vec2::new(80.0, 0.0)),
  )
  assert_eq(
    scene.scroll_offset(table.viewport_scene()),
    Some(@locus.Vec2::new(80.0, 600.0)),
  )
  let row25_info = table.mounted_row_cells(25).unwrap()
  assert_eq(row25_info.top, 600.0)
  for c = 0; c < 4; c = c + 1 {
    let hdr_scene = table.header_cell_scene(c).unwrap()
    let body_scene = row25_info.cell_scenes[c]
    let hdr_frame = layout
      .committed_frame(table.header_cell_layout(c).unwrap())
      .unwrap()
      .rect()
    let body_frame = layout
      .committed_frame(row25_info.cell_layouts[c])
      .unwrap()
      .rect()
    let hdr_world = scene
      .local_to_world_rect(
        hdr_scene,
        @locus.Rect::new(0.0, 0.0, hdr_frame.width(), hdr_frame.height()),
      )
      .unwrap()
    let body_world = scene
      .local_to_world_rect(
        body_scene,
        @locus.Rect::new(0.0, 0.0, body_frame.width(), body_frame.height()),
      )
      .unwrap()
    assert_eq(hdr_world.y(), 0.0)
    assert_eq(hdr_world.x(), body_world.x())
    assert_eq(hdr_world.width(), body_world.width())
    assert_eq(body_world.y(), 28.0) // header_height + 600 - 600
  }

  // Non-resizable column 0 and NaN/Inf reject resize without mutating state.
  assert_false(table.set_column_width(0, 120.0))
  assert_false(table.set_column_width(1, 0.0 / 0.0))
  assert_false(table.resize_column_by(1, 1.0 / 0.0))
  assert_eq(table.column_width(0), Some(60.0))

  // Resize column "name" (index 1) from 140 -> 280 (clamps to max_width 240).
  let mounted_before_resize = table.mounted_count() // 5 vis + 2 overscan + 1 pinned = 8
  assert_eq(mounted_before_resize, 8)
  assert_true(table.set_column_width_by_id("name", 280.0))
  assert_eq(table.column_width(1), Some(240.0))
  assert_eq(table.total_columns_width(), 520.0)
  assert_eq(table.content_width(), 520.0)
  assert_eq(table.max_scroll_x(), 220.0)
  // Only currently mounted rows were touched — never all 200 rows!
  assert_eq(table.stats().column_resize_cell_updates, mounted_before_resize)
  assert_eq(observed_name_widths[observed_name_widths.length() - 1], 240.0)
  ignore(table.sync_layout(measurer))

  // Surviving visible row 25 AND offscreen pinned row 0 keep exact scope/node IDs.
  let row25_after = table.mounted_row_cells(25).unwrap()
  assert_eq(row25_after.scope_id, row25_info.scope_id)
  assert_eq(row25_after.row_layout, row25_info.row_layout)
  assert_eq(row25_after.row_scene, row25_info.row_scene)
  assert_eq(row_mount_counts.get(25), Some(1))
  let row0_after = table.mounted_row_cells(0).unwrap()
  assert_eq(row0_after.scope_id, row0_before.scope_id)
  assert_eq(row0_after.row_layout, row0_before.row_layout)
  assert_eq(row0_after.row_scene, row0_before.row_scene)
  assert_eq(row_mount_counts.get(0), Some(1))
  // Pinned row 0 cell 1 width updated to 240.0 immediately as well.
  assert_eq(
    layout.committed_frame(row0_after.cell_layouts[1]).unwrap().rect().width(),
    240.0,
  )

  // Shrinking columns clamps scroll_x identically on body and header.
  assert_eq(table.set_scroll_x(220.0), 220.0)
  assert_true(table.set_column_width(1, 30.0)) // clamps to min_width 60.0
  assert_eq(table.column_width(1), Some(60.0))
  assert_eq(table.total_columns_width(), 340.0)
  assert_eq(table.max_scroll_x(), 40.0)
  assert_eq(table.scroll_x(), 40.0)
  assert_eq(
    scene.scroll_offset(table.header_viewport_scene()),
    Some(@locus.Vec2::new(40.0, 0.0)),
  )

  // Newly scrolled-in row mounts directly with the latest column widths (60, 60, 100, 120).
  ignore(table.set_scroll_y(2400.0)) // row 100
  ignore(table.sync_layout(measurer))
  let row100 = table.mounted_row_cells(100).unwrap()
  assert_eq(
    layout.committed_frame(row100.cell_layouts[1]).unwrap().rect().width(),
    60.0,
  )
  assert_eq(
    layout.committed_frame(row100.cells_row_layout).unwrap().rect().width(),
    340.0,
  )

  owner.dispose()
  assert_true(table.is_disposed())
  assert_all_clean(rt, layout, scene, router, measurer)
}

///|
test "VirtualTable column seams have 0px physical pixel gaps across 1.0x, 1.5x, and 2.0x scales" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let owner = rt.create_scope()

  // Nest table inside a container with fractional offset to stress cumulative parent_origin rounding.
  let outer_scene = owner.with_scope(() => {
    scene.create_node(visual=@locus.NodeVisual::container(), scope=owner)
  })
  ignore(scene.append_child(scene.root(), outer_scene))
  let outer_layout = owner.with_scope(() => {
    layout.create_node(
      style=@layout.flex_column()
        .with_size(@layout.px(500.0), @layout.px(240.0))
        .with_padding(
          @layout.LengthPercentageEdges::new(
            @layout.lp_px(7.25),
            @layout.lp_px(0.0),
            @layout.lp_px(0.0),
            @layout.lp_px(13.5),
          ),
        )
        .with_align_items(@layout.AlignItems::FlexStart)
        .with_flex_shrink(0.0),
      user_tag=outer_scene.to_u64(),
      owner~,
    )
  })

  let initial : Array[TableItem] = []
  for i = 0; i < 40; i = i + 1 {
    initial.push(make_table_item(i, "R\{i}", i * 7, "Active", height=24.0))
  }
  let items = owner.with_scope(() => @delta.rx_list(rt, initial))
  let columns = [
    @virtual.TableColumn::new(id="c0", title="C0", width=100.0 / 3.0),
    @virtual.TableColumn::new(id="c1", title="C1", width=77.0),
    @virtual.TableColumn::new(id="c2", title="C2", width=55.5),
    @virtual.TableColumn::new(id="c3", title="C3", width=100.0 / 3.0),
    @virtual.TableColumn::new(id="c4", title="C4", width=101.1),
    @virtual.TableColumn::new(id="c5", title="C5", width=61.7),
  ]
  let config = @virtual.VirtualTableConfig::new(
    viewport_width=320.0,
    viewport_height=172.0,
    header_height=28.0,
    default_row_height=24.0,
    overscan=1,
  )
  let table = @virtual.VirtualTable::try_new(
    rt,
    layout,
    scene,
    items,
    columns~,
    owner~,
    config~,
    key_of=r => r.id,
    estimate_height=Some(r => r.height),
    parent_layout=outer_layout,
    parent_scene=outer_scene,
    render_cell=ctx => {
      let box_s = ctx.scene.create_node(
        visual=@locus.NodeVisual::from_box(
          @locus.BoxVisual::solid(@locus.Color::white()),
        ),
        scope=ctx.scope,
      )
      ignore(ctx.scene.append_child(ctx.cell_scene, box_s))
      let box_l = ctx.layout.create_node(
        style=@layout.block_style()
          .with_height(@layout.px(24.0))
          .with_flex_shrink(0.0),
        user_tag=box_s.to_u64(),
        owner=ctx.scope,
      )
      ignore(ctx.layout.append_child(ctx.cell_layout, box_l))
    },
  ).unwrap()

  let scales : Array[Double] = [1.0, 1.5, 2.0]
  for phase = 0; phase < 2; phase = phase + 1 {
    if phase == 1 {
      // Dynamically resize columns to fresh fractional values and scroll both axes.
      assert_true(table.set_column_width(0, 41.333333333333336))
      assert_true(table.set_column_width(2, 89.7))
      ignore(table.set_scroll_offset(47.5, 192.0))
    }
    for sf in scales {
      ignore(
        table.sync_layout_from_root(
          outer_layout,
          500.0,
          240.0,
          measurer,
          scale_factor=sf,
        ),
      )
      // Header adjacent column seams: 0px physical gap.
      for c = 0; c + 1 < 6; c = c + 1 {
        let r0 = layout
          .committed_frame(table.header_cell_layout(c).unwrap())
          .unwrap()
          .rect()
        let r1 = layout
          .committed_frame(table.header_cell_layout(c + 1).unwrap())
          .unwrap()
          .rect()
        assert_phys_edge_closed(r0, r1, 13.5, sf)
      }
      // Every mounted body row: 0px physical gap between adjacent cells AND exact alignment with header cells.
      let (m_start, m_end) = table.materialized_range()
      for row_idx = m_start; row_idx < m_end; row_idx = row_idx + 1 {
        let key = table.key_at(row_idx).unwrap()
        let row_info = table.mounted_row_cells(key).unwrap()
        for c = 0; c + 1 < 6; c = c + 1 {
          let r0 = layout
            .committed_frame(row_info.cell_layouts[c])
            .unwrap()
            .rect()
          let r1 = layout
            .committed_frame(row_info.cell_layouts[c + 1])
            .unwrap()
            .rect()
          assert_phys_edge_closed(r0, r1, 13.5, sf)
        }
        for c = 0; c < 6; c = c + 1 {
          let hdr_r = layout
            .committed_frame(table.header_cell_layout(c).unwrap())
            .unwrap()
            .rect()
          let body_r = layout
            .committed_frame(row_info.cell_layouts[c])
            .unwrap()
            .rect()
          assert_phys_x_aligned(hdr_r, body_r, 13.5, sf)
        }
      }
    }
  }

  owner.dispose()
  assert_all_clean(rt, layout, scene, router, measurer)
}

///|
fn run_table_scale_benchmark(
  row_count : Int32,
) -> (Int32, Int32, Int32, Int32, Int32, Int32) raise {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let owner = rt.create_scope()
  let text_style = @layout.TextStyle::default()

  let initial : Array[TableItem] = Array(capacity=row_count)
  for i = 0; i < row_count; i = i + 1 {
    initial.push(make_table_item(i, "Item-\{i}", i * 4, "Ready", height=24.0))
  }
  let items = owner.with_scope(() => @delta.rx_list(rt, initial))
  let columns = [
    @virtual.TableColumn::new(id="id", title="ID", width=80.0),
    @virtual.TableColumn::new(id="name", title="Name", width=160.0),
    @virtual.TableColumn::new(id="size", title="Size", width=100.0),
  ]
  let mount_counts : Map[Int32, Int32] = Map([])
  let config = @virtual.VirtualTableConfig::new(
    viewport_width=320.0,
    viewport_height=268.0, // header 28 + body 240 (10 visible rows)
    header_height=28.0,
    default_row_height=24.0,
    overscan=2,
  )
  let table = @virtual.VirtualTable::try_new(
    rt,
    layout,
    scene,
    items,
    columns~,
    owner~,
    config~,
    key_of=r => r.id,
    estimate_height=Some(r => r.height),
    render_header_cell=Some(ctx => {
      let ts = ctx.scene.create_node(
        visual=@locus.NodeVisual::from_text_run(
          @locus.TextRunVisual::new(@locus.Color::black()),
        ),
        scope=ctx.scope,
      )
      ignore(ctx.scene.append_child(ctx.cell_scene, ts))
      let tl = ctx.layout.create_text_node(
        ctx.title,
        text_style~,
        style=@layout.block_style()
          .with_height(@layout.px(28.0))
          .with_flex_shrink(0.0),
        user_tag=ts.to_u64(),
        owner=ctx.scope,
      )
      ignore(ctx.layout.append_child(ctx.cell_layout, tl))
    }),
    render_cell=ctx => {
      if ctx.column_index == 0 {
        let prev = mount_counts.get(ctx.key).unwrap_or(0)
        mount_counts.set(ctx.key, prev + 1)
      }
      let ts = ctx.scene.create_node(
        visual=@locus.NodeVisual::from_text_run(
          @locus.TextRunVisual::new(@locus.Color::black()),
        ),
        scope=ctx.scope,
      )
      ignore(ctx.scene.append_child(ctx.cell_scene, ts))
      let tl = ctx.layout.create_text_node(
        cell_text_for(ctx.item.peek(), ctx.column_index),
        text_style~,
        style=@layout.block_style()
          .with_height(@layout.px(24.0))
          .with_flex_shrink(0.0),
        user_tag=ts.to_u64(),
        owner=ctx.scope,
      )
      ignore(ctx.layout.append_child(ctx.cell_layout, tl))
    },
  ).unwrap()

  assert_true(table.pin_key(0))
  let pinned_before = table.mounted_row_cells(0).unwrap()

  let max_mounted_bound : Int32 = 15 // 10 visible + 2*2 overscan + 1 pinned
  let mut peak_mounted : Int32 = 0
  let mut peak_scopes : Int32 = 0
  let mut peak_layout : Int32 = 0
  let mut peak_scene : Int32 = 0
  let mut peak_scene_shaped : Int32 = 0
  let mut peak_measurer_shaped : Int32 = 0

  let checkpoints : Array[Double] = [
    0.0,
    (row_count / 2).to_double() * 24.0,
    (row_count - 12).to_double() * 24.0,
    (row_count / 4).to_double() * 24.0,
    0.0,
  ]
  for step = 0; step < checkpoints.length(); step = step + 1 {
    ignore(table.set_scroll_y(checkpoints[step]))
    if step == 1 {
      // Resize a column at the midpoint of 100k rows: must touch <= 15 rows.
      assert_true(table.set_column_width(1, 210.0))
      assert_true(table.stats().column_resize_cell_updates <= max_mounted_bound)
    }
    ignore(table.sync_layout(measurer))
    // Drain retired shaped texts in dual-ledger order (N-03).
    ignore(layout.release_retired_shaped_texts(measurer))
    ignore(scene.drain_retired_shaped_texts())

    let cur_mounted = table.mounted_count()
    let cur_scopes = rt.diagnostics().active_scopes
    let cur_layout = layout.diagnostics().active_nodes
    let cur_scene = scene.diagnostics().active_nodes
    let cur_scene_shaped = scene.diagnostics().active_shaped_texts
    let cur_measurer_shaped = measurer.active_shaped_count()

    assert_true(cur_mounted <= max_mounted_bound)
    // Header has 3 shaped texts; each mounted row has 3 shaped texts -> <= 3 + 15*3 = 48.
    // Layout's per-node measure LRU can cache one prior width after a column resize
    // on surviving text nodes, still strictly bounded by a small constant independent of N.
    assert_true(cur_scene_shaped <= 3 + max_mounted_bound * 3)
    assert_true(cur_measurer_shaped <= (3 + max_mounted_bound * 3) * 2)

    if cur_mounted > peak_mounted {
      peak_mounted = cur_mounted
    }
    if cur_scopes > peak_scopes {
      peak_scopes = cur_scopes
    }
    if cur_layout > peak_layout {
      peak_layout = cur_layout
    }
    if cur_scene > peak_scene {
      peak_scene = cur_scene
    }
    if cur_scene_shaped > peak_scene_shaped {
      peak_scene_shaped = cur_scene_shaped
    }
    if cur_measurer_shaped > peak_measurer_shaped {
      peak_measurer_shaped = cur_measurer_shaped
    }
  }

  // Pinned row 0 survived the entire journey to row 99,988 and back with zero rebuilds.
  let pinned_after = table.mounted_row_cells(0).unwrap()
  assert_eq(pinned_after.scope_id, pinned_before.scope_id)
  assert_eq(pinned_after.row_layout, pinned_before.row_layout)
  assert_eq(pinned_after.row_scene, pinned_before.row_scene)
  assert_eq(mount_counts.get(0), Some(1))

  owner.dispose()
  assert_all_clean(rt, layout, scene, router, measurer)
  (
    peak_mounted, peak_scopes, peak_layout, peak_scene, peak_scene_shaped, peak_measurer_shaped,
  )
}

///|
test "VirtualTable 1,000 vs 100,000 rows maintain identical constant resource upper bounds" {
  let (m1k, s1k, l1k, sc1k, st1k, mt1k) = run_table_scale_benchmark(1000)
  let (m100k, s100k, l100k, sc100k, st100k, mt100k) = run_table_scale_benchmark(
    100000,
  )
  assert_eq(m1k, m100k)
  assert_eq(s1k, s100k)
  assert_eq(l1k, l100k)
  assert_eq(sc1k, sc100k)
  assert_eq(st1k, st100k)
  assert_eq(mt1k, mt100k)
  assert_true(m100k <= 15)
  assert_true(st100k <= 48)
  assert_true(mt100k <= 96)
}

///|
test "VirtualTable rejects duplicate column IDs, duplicate row keys, and DISPOSING owner cleanly" {
  let rt = @delta.Runtime::new()
  let scheduler = @delta.QueueScheduler::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let owner = rt.create_scope()

  let config = @virtual.VirtualTableConfig::new(
    viewport_width=240.0,
    viewport_height=120.0,
    header_height=24.0,
    default_row_height=24.0,
    overscan=1,
  )

  // 1) Duplicate column ID rejected before allocating any scope/node.
  let ok_items = owner.with_scope(() => {
    @delta.rx_list(rt, [make_table_item(1, "A", 10, "OK")])
  })
  let dup_cols = [
    @virtual.TableColumn::new(id="dup", title="One", width=80.0),
    @virtual.TableColumn::new(id="dup", title="Two", width=80.0),
  ]
  match
    @virtual.VirtualTable::try_new(
      rt,
      layout,
      scene,
      ok_items,
      columns=dup_cols,
      owner~,
      config~,
      key_of=r => r.id,
      render_cell=_ => (),
    ) {
    Err(@virtual.VirtualTableError::DuplicateColumnId(id)) =>
      assert_eq(id, "dup")
    _ => fail("expected DuplicateColumnId")
  }
  assert_eq(layout.diagnostics().active_nodes, 0)
  assert_eq(scene.diagnostics().active_nodes, 0)

  // 2) Duplicate initial row key rejected and cleans up table_scope/header nodes with zero leak.
  let dup_items = owner.with_scope(() => {
    @delta.rx_list(rt, [
      make_table_item(7, "A", 1, "OK"),
      make_table_item(7, "B", 2, "OK"),
    ])
  })
  let valid_cols = [
    @virtual.TableColumn::new(id="id", title="ID", width=100.0),
    @virtual.TableColumn::new(id="name", title="Name", width=140.0),
  ]
  match
    @virtual.VirtualTable::try_new(
      rt,
      layout,
      scene,
      dup_items,
      columns=valid_cols,
      owner~,
      config~,
      key_of=r => r.id,
      render_cell=_ => (),
    ) {
    Err(@virtual.VirtualTableError::DuplicateRowKey(k)) => assert_eq(k, 7)
    _ => fail("expected DuplicateRowKey")
  }
  assert_eq(layout.diagnostics().active_nodes, 0)
  assert_eq(scene.diagnostics().active_nodes, 0)

  // 3) Live table consumes ListPatch via QueueScheduler and rejects runtime DuplicateKey atomically.
  let recorded_errors : Array[@virtual.VirtualListError[Int32]] = []
  let table = @virtual.VirtualTable::try_new(
    rt,
    layout,
    scene,
    ok_items,
    columns=valid_cols,
    owner~,
    config~,
    key_of=r => r.id,
    render_cell=_ => (),
    scheduler~,
    on_error=Some(e => recorded_errors.push(e)),
  ).unwrap()

  ok_items.push(make_table_item(2, "B", 20, "OK"))
  ok_items.push(make_table_item(3, "C", 30, "OK"))
  scheduler.flush()
  assert_eq(table.item_count(), 3)

  // Duplicate key push rejected cleanly.
  ok_items.push(make_table_item(2, "DupB", 25, "BAD"))
  scheduler.flush()
  assert_eq(table.item_count(), 3)
  assert_eq(
    table.last_error(),
    Some(@virtual.VirtualListError::DuplicateKey(2)),
  )
  assert_eq(recorded_errors.length(), 1)
  table.clear_error()
  assert_eq(table.last_error(), None)

  // Viewport resize shrinks body height and updates clip cleanly.
  table.set_viewport_size(200.0, 96.0)
  assert_eq(table.body_viewport_height(), 72.0)
  assert_eq(table.max_scroll_x(), 40.0)
  ignore(table.sync_layout(measurer))

  // 4) DISPOSING owner guard: constructing inside owner.on_cleanup rejects with ParentScopeDisposed.
  let mut disposing_rejected = false
  let temp_scope = rt.create_scope()
  let temp_items = temp_scope.with_scope(() => {
    @delta.rx_list(rt, [make_table_item(1, "X", 1, "OK")])
  })
  temp_scope.on_cleanup(() => {
    match
      @virtual.VirtualTable::try_new(
        rt,
        layout,
        scene,
        temp_items,
        columns=valid_cols,
        owner=temp_scope,
        config~,
        key_of=r => r.id,
        render_cell=_ => (),
      ) {
      Err(@virtual.VirtualTableError::ParentScopeDisposed) =>
        disposing_rejected = true
      _ => ()
    }
  })
  temp_scope.dispose()
  assert_true(disposing_rejected)

  owner.dispose()
  assert_all_clean(rt, layout, scene, router, measurer)
}

///|
test "VirtualTable variable row height measurement writeback and cross-window Reorder preserve row scopes" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let owner = rt.create_scope()

  let initial : Array[TableItem] = []
  for i = 0; i < 30; i = i + 1 {
    let h = if i == 2 { 60.0 } else if i == 5 { 48.0 } else { 24.0 }
    initial.push(make_table_item(i, "Row-\{i}", i * 10, "OK", height=h))
  }
  let items = owner.with_scope(() => @delta.rx_list(rt, initial))
  let columns = [
    @virtual.TableColumn::new(id="id", title="ID", width=60.0),
    @virtual.TableColumn::new(id="name", title="Name", width=180.0),
  ]
  let mount_counts : Map[Int32, Int32] = Map([])
  // Omit estimate_height so VirtualTable converges via measured cell height writeback.
  let table = @virtual.VirtualTable::try_new(
    rt,
    layout,
    scene,
    items,
    columns~,
    owner~,
    config=@virtual.VirtualTableConfig::new(
      viewport_width=240.0,
      viewport_height=148.0, // header 28 + body 120
      header_height=28.0,
      default_row_height=24.0,
      overscan=1,
    ),
    key_of=r => r.id,
    render_cell=ctx => {
      if ctx.column_index == 0 {
        let prev = mount_counts.get(ctx.key).unwrap_or(0)
        mount_counts.set(ctx.key, prev + 1)
      }
      // Column 1 carries the tall cell height; column 0 stretches to match via AlignItems::Stretch.
      let h = if ctx.column_index == 1 { ctx.item.peek().height } else { 24.0 }
      let box_s = ctx.scene.create_node(
        visual=@locus.NodeVisual::from_box(
          @locus.BoxVisual::solid(@locus.Color::white()),
        ),
        scope=ctx.scope,
      )
      ignore(ctx.scene.append_child(ctx.cell_scene, box_s))
      let box_l = ctx.layout.create_node(
        style=@layout.block_style()
          .with_height(@layout.px(h))
          .with_flex_shrink(0.0),
        user_tag=box_s.to_u64(),
        owner=ctx.scope,
      )
      ignore(ctx.layout.append_child(ctx.cell_layout, box_l))
    },
  ).unwrap()

  let sync_stats = table.sync_layout(measurer)
  assert_true(sync_stats.updated_row_heights >= 1)
  assert_eq(table.row_height(2), Some(60.0))
  // Row 3 starts at 24 + 24 + 60 = 108.0.
  assert_eq(table.row_offset(3), 108.0)
  // Column 0 of row 2 stretched to 60.0 to match column 1.
  let row2_cells = table.mounted_row_cells(2).unwrap()
  assert_eq(
    layout.committed_frame(row2_cells.cell_layouts[0]).unwrap().rect().height(),
    60.0,
  )

  // Pin row 2 and swap it across the window with row 25 via RxList::swap (ListPatch::Reorder).
  assert_true(table.pin_key(2))
  let row2_before = table.mounted_row_cells(2).unwrap()
  items.swap(2, 25)
  ignore(table.sync_layout(measurer))
  let row2_after = table.mounted_row_cells(2).unwrap()
  assert_eq(row2_after.index, 25)
  assert_eq(row2_after.scope_id, row2_before.scope_id)
  assert_eq(row2_after.row_layout, row2_before.row_layout)
  assert_eq(row2_after.row_scene, row2_before.row_scene)
  assert_eq(mount_counts.get(2), Some(1))

  owner.dispose()
  assert_all_clean(rt, layout, scene, router, measurer)
}

///|
test "REQ-06: VirtualTable inherits pinned_keys dead-key pruning across Splice, SetAt, ReplaceAll, and Clear" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let owner = rt.create_scope()

  let initial : Array[TableItem] = []
  for i = 0; i < 25; i = i + 1 {
    initial.push(make_table_item(i, "Name-\{i}", 100, "Active"))
  }
  let items = owner.with_scope(() => @delta.rx_list(rt, initial))
  let cols = [
    @virtual.TableColumn::new(id="name", title="Name", width=120.0),
    @virtual.TableColumn::new(id="status", title="Status", width=100.0),
  ]
  let table = @virtual.VirtualTable::try_new(
    rt,
    layout,
    scene,
    items,
    columns=cols,
    owner~,
    config=@virtual.VirtualTableConfig::new(
      viewport_width=240.0,
      viewport_height=120.0,
      header_height=24.0,
      default_row_height=24.0,
      overscan=1,
    ),
    key_of=r => r.id,
    render_cell=cell_ctx => ignore(cell_ctx.key),
  ).unwrap()
  ignore(table.sync_layout(measurer))
  ignore(table.set_scroll_y(400.0))
  ignore(table.sync_layout(measurer))

  assert_true(table.pin_key(0))
  assert_true(table.pin_key(1))
  assert_eq(table.pinned_count(), 2)
  ignore(items.splice(0, 1))
  assert_false(table.is_pinned(0))
  assert_true(table.is_pinned(1))
  ignore(
    items.splice(0, 0, inserted=[
      make_table_item(0, "Reborn-0", 100, "Active"),
    ]),
  )
  assert_false(table.is_pinned(0))
  assert_eq(table.mounted_row_cells(0), None)

  items.set(1, make_table_item(901, "Replaced-901", 100, "Active"))
  assert_false(table.is_pinned(1))
  assert_eq(table.pinned_count(), 0)

  assert_true(table.pin_key(2))
  items.clear()
  assert_false(table.is_pinned(2))
  assert_eq(table.pinned_count(), 0)

  owner.dispose()
  assert_all_clean(rt, layout, scene, router, measurer)
}


///|
test "M-03.1 E-01 VirtualTable::scroll_index_into_view uses body_viewport_height with variable heights, oversized row, zero body viewport, bounds, and disposed safety" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let owner = rt.create_scope()

  // viewport_height = 148, header_height = 28 => body_viewport_height() = 120.
  // Row heights:
  // 0..4: 24 each -> offsets 0, 24, 48, 72, 96 (row 4 ends at 120, exact bottom of body viewport)
  // 5: [120, 144) h=24 (outside body viewport 120 even though < outer viewport 148!)
  // 6: [144, 304) h=160 (oversized > body_viewport_height 120)
  // 7: [304, 344) h=40
  let initial : Array[TableItem] = [
    make_table_item(0, "R0", 0, "OK", height=24.0),
    make_table_item(1, "R1", 1, "OK", height=24.0),
    make_table_item(2, "R2", 2, "OK", height=24.0),
    make_table_item(3, "R3", 3, "OK", height=24.0),
    make_table_item(4, "R4", 4, "OK", height=24.0),
    make_table_item(5, "R5", 5, "OK", height=24.0),
    make_table_item(6, "R6-tall", 6, "OK", height=160.0),
    make_table_item(7, "R7", 7, "OK", height=40.0),
  ]
  let items = owner.with_scope(() => @delta.rx_list(rt, initial))
  let cols = [
    @virtual.TableColumn::new(id="id", title="ID", width=80.0),
    @virtual.TableColumn::new(id="name", title="Name", width=160.0),
  ]
  let table = @virtual.VirtualTable::try_new(
    rt,
    layout,
    scene,
    items,
    columns=cols,
    owner~,
    config=@virtual.VirtualTableConfig::new(
      viewport_width=240.0,
      viewport_height=148.0,
      header_height=28.0,
      default_row_height=24.0,
      overscan=1,
    ),
    key_of=r => r.id,
    estimate_height=Some(r => r.height),
    render_cell=cell_ctx => ignore(cell_ctx.key),
  ).unwrap()
  assert_eq(table.body_viewport_height(), 120.0)

  // 1) Row 4 ([96, 120)) is completely inside body viewport [0, 120] -> zero jitter.
  assert_true(table.scroll_index_into_view(4))
  assert_eq(table.scroll_y(), 0.0)

  // 2) Row 5 ([120, 144)) MUST scroll using body_viewport_height (120), NOT outer viewport (148)!
  assert_true(table.scroll_index_into_view(5))
  assert_eq(table.scroll_y(), 24.0) // 144 - 120 = 24

  // 3) Row 1 ([24, 48)) is now exact top of [24, 144] -> zero jitter.
  assert_true(table.scroll_index_into_view(1))
  assert_eq(table.scroll_y(), 24.0)

  // 4) Row 0 ([0, 24)) is above body viewport -> top-aligned to 0.
  assert_true(table.scroll_index_into_view(0))
  assert_eq(table.scroll_y(), 0.0)

  // 5) Oversized row 6 ([144, 304), h=160 > 120) -> top-aligned to 144.
  assert_true(table.scroll_index_into_view(6))
  assert_eq(table.scroll_y(), 144.0)

  // 6) Dynamic FenwickHeights update on row 0 (+16 -> 40) shifts row 7 to [320, 360).
  assert_true(table.update_row_height(0, 40.0))
  assert_eq(table.row_offset(7), 320.0)
  assert_true(table.scroll_index_into_view(7))
  assert_eq(table.scroll_y(), 240.0) // 360 - 120 = 240
  assert_true(table.mounted_row_info(7) is Some(_))

  // 7) Out-of-bounds indices do not alter scroll_y.
  assert_false(table.scroll_index_into_view(-1))
  assert_false(table.scroll_index_into_view(8))
  assert_eq(table.scroll_y(), 240.0)

  // 8) When viewport_height <= header_height (body_viewport_height == 0), return false safely.
  table.set_viewport_size(240.0, 28.0)
  assert_eq(table.body_viewport_height(), 0.0)
  let saved_scroll = table.scroll_y()
  assert_false(table.scroll_index_into_view(0))
  assert_eq(table.scroll_y(), saved_scroll)

  // 9) Disposed table returns false without modifying scroll_y.
  table.dispose()
  assert_false(table.scroll_index_into_view(0))

  owner.dispose()
  assert_all_clean(rt, layout, scene, router, measurer)
}
