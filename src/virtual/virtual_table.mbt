///|
/// Structured error returned by `VirtualTable::try_new` when construction fails
/// due to a disposed owner scope, duplicate column ID, duplicate initial row
/// key, or invalid patch metadata.
#derive(Eq, Debug)
pub(all) enum VirtualTableError[K] {
  ParentScopeDisposed
  DuplicateColumnId(String)
  DuplicateRowKey(K)
  InvalidPatch(String)
}

///|
/// Column descriptor for `VirtualTable`.
/// All dimensions are sanitized on construction so `TableColumn` never stores
/// `NaN`, infinite, or negative widths.
#derive(Eq, Debug)
pub struct TableColumn {
  id : String
  title : String
  width : Double
  min_width : Double
  max_width : Double?
  resizable : Bool
}

///|
/// Constructs a sanitized `TableColumn` whose initial `width` is clamped into
/// `[min_width, max_width]`.
pub fn TableColumn::new(
  id~ : String,
  title~ : String = "",
  width~ : Double,
  min_width~ : Double = 24.0,
  max_width~ : Double? = None,
  resizable~ : Bool = true,
) -> TableColumn {
  let min_w = sanitize_non_negative(min_width)
  let max_w = match max_width {
    Some(mw) => {
      let clean_mw = sanitize_non_negative(mw)
      Some(if clean_mw < min_w { min_w } else { clean_mw })
    }
    None => None
  }
  let raw_w = sanitize_non_negative(width)
  let clamped_w = clamp_column_width_bounds(raw_w, min_w, max_w)
  {
    id,
    title,
    width: clamped_w,
    min_width: min_w,
    max_width: max_w,
    resizable,
  }
}

///|
fn clamp_column_width_bounds(
  width : Double,
  min_width : Double,
  max_width : Double?,
) -> Double {
  let low = if width.is_nan() || width.is_inf() || width < min_width {
    min_width
  } else {
    width
  }
  match max_width {
    Some(hi) => if low > hi { hi } else { low }
    None => low
  }
}

///|
/// Clamps a candidate width to this column's `[min_width, max_width]` bounds.
pub fn TableColumn::clamp_width(self : TableColumn, width : Double) -> Double {
  clamp_column_width_bounds(width, self.min_width, self.max_width)
}

///|
/// Configuration for `VirtualTable`.
#derive(Eq, Debug)
pub struct VirtualTableConfig {
  viewport_width : Double
  viewport_height : Double
  header_height : Double
  default_row_height : Double
  overscan : Int32
  preserve_anchor_at_top : Bool
  max_height_convergence_passes : Int32
}

///|
/// Constructs a sanitized `VirtualTableConfig`.
pub fn VirtualTableConfig::new(
  viewport_width~ : Double,
  viewport_height~ : Double,
  header_height~ : Double = 28.0,
  default_row_height~ : Double = 24.0,
  overscan~ : Int32 = 2,
  preserve_anchor_at_top~ : Bool = false,
  max_height_convergence_passes~ : Int32 = 2,
) -> VirtualTableConfig {
  let vw = sanitize_non_negative(viewport_width)
  let vh = sanitize_non_negative(viewport_height)
  let hh = sanitize_non_negative(header_height)
  let dh = sanitize_positive(default_row_height, 24.0)
  let ov = if overscan < 0 { 0 } else { overscan }
  let passes = if max_height_convergence_passes < 0 {
    0
  } else if max_height_convergence_passes > 4 {
    4
  } else {
    max_height_convergence_passes
  }
  {
    viewport_width: vw,
    viewport_height: vh,
    header_height: hh,
    default_row_height: dh,
    overscan: ov,
    preserve_anchor_at_top,
    max_height_convergence_passes: passes,
  }
}

///|
/// Run-Once context passed to `render_header_cell` when constructing table headers.
pub struct TableHeaderCellCtx {
  scope : @delta.OwnerScope
  column_index : Int32
  column_id : String
  title : String
  column_width : @delta.Atom[Double]
  cell_layout : @layout.LayoutNodeId
  cell_scene : @locus.SceneNodeId
  layout : @layout.LayoutEngine
  scene : @locus.SceneGraph
  runtime : @delta.Runtime
}

///|
/// Run-Once context passed to `render_cell` for each column cell of a mounted row.
pub struct TableCellCtx[T, K] {
  key : K
  scope : @delta.OwnerScope
  item : @delta.Atom[T]
  index : @delta.Atom[Int32]
  column_index : Int32
  column_id : String
  column_width : @delta.Atom[Double]
  cell_layout : @layout.LayoutNodeId
  cell_scene : @locus.SceneNodeId
  layout : @layout.LayoutEngine
  scene : @locus.SceneGraph
  runtime : @delta.Runtime
}

///|
/// Read-only inspection snapshot of a mounted `VirtualTable` row and its cells.
#derive(Eq, Debug)
pub(all) struct MountedTableRowInfo {
  scope_id : @delta.ScopeId
  row_layout : @layout.LayoutNodeId
  row_scene : @locus.SceneNodeId
  cells_row_layout : @layout.LayoutNodeId
  cells_row_scene : @locus.SceneNodeId
  cell_layouts : Array[@layout.LayoutNodeId]
  cell_scenes : Array[@locus.SceneNodeId]
  index : Int32
  top : Double
  height : Double
}

///|
/// Cumulative diagnostics and activity counters for `VirtualTable`.
#derive(Eq, Debug)
pub(all) struct VirtualTableStats {
  list_stats : VirtualListStats
  column_count : Int32
  total_columns_width : Double
  column_resize_count : Int32
  column_resize_cell_updates : Int32
}

///|
priv struct MountedTableRow {
  scope_id : @delta.ScopeId
  cells_row_layout : @layout.LayoutNodeId
  cells_row_scene : @locus.SceneNodeId
  cell_layouts : Array[@layout.LayoutNodeId]
  cell_scenes : Array[@locus.SceneNodeId]
}

///|
fn make_table_root_style(width : Double, height : Double) -> @layout.BoxStyle {
  @layout.flex_column()
  .with_size(@layout.px(width), @layout.px(height))
  .with_align_items(@layout.AlignItems::FlexStart)
  .with_flex_shrink(0.0)
}

///|
fn make_header_viewport_style(
  width : Double,
  header_height : Double,
) -> @layout.BoxStyle {
  @layout.flex_column()
  .with_size(@layout.px(width), @layout.px(header_height))
  .with_overflow_x(@layout.Overflow::Scroll)
  .with_overflow_y(@layout.Overflow::Hidden)
  .with_align_items(@layout.AlignItems::FlexStart)
  .with_flex_shrink(0.0)
}

///|
fn make_header_content_style(
  total_width : Double,
  header_height : Double,
) -> @layout.BoxStyle {
  @layout.flex_row()
  .with_size(@layout.px(total_width), @layout.px(header_height))
  .with_align_items(@layout.AlignItems::Stretch)
  .with_flex_shrink(0.0)
}

///|
fn make_header_cell_style(
  width : Double,
  header_height : Double,
) -> @layout.BoxStyle {
  @layout.block_style()
  .with_size(@layout.px(width), @layout.px(header_height))
  .with_flex_shrink(0.0)
}

///|
fn make_table_cells_row_style(total_width : Double) -> @layout.BoxStyle {
  @layout.flex_row()
  .with_width(@layout.px(total_width))
  .with_align_items(@layout.AlignItems::Stretch)
  .with_flex_shrink(0.0)
}

///|
fn make_table_cell_style(width : Double) -> @layout.BoxStyle {
  @layout.block_style().with_width(@layout.px(width)).with_flex_shrink(0.0)
}

///|
fn compute_body_viewport_height(
  viewport_height : Double,
  header_height : Double,
) -> Double {
  let diff = viewport_height - header_height
  if diff > 0.0 {
    diff
  } else {
    0.0
  }
}

///|
fn sum_column_widths(columns : Array[TableColumn]) -> Double {
  let mut total = 0.0
  for col in columns {
    total += col.width
  }
  total
}

///|
/// Multi-column virtualized table composing `VirtualList[T, K]` as its single
/// authoritative vertical row windowing kernel (`D-04`).
///
/// Features an independently clipped header viewport horizontally synchronized
/// via `SceneGraph::set_scroll_offset(Vec2::new(scroll_x, 0.0))` (never scrolls
/// vertically, never double-subtracts scroll offset), incremental `O(mounted)`
/// column width updates, and pixel-grid closed column seams across `1.0x`,
/// `1.5x`, and `2.0x` scale factors.
pub struct VirtualTable[T, K] {
  priv rt : @delta.Runtime
  priv layout : @layout.LayoutEngine
  priv scene : @locus.SceneGraph
  priv table_scope : @delta.OwnerScope
  priv root_layout : @layout.LayoutNodeId
  priv root_scene : @locus.SceneNodeId
  priv header_viewport_layout : @layout.LayoutNodeId
  priv header_viewport_scene : @locus.SceneNodeId
  priv header_content_layout : @layout.LayoutNodeId
  priv header_content_scene : @locus.SceneNodeId
  priv header_cell_layouts : Array[@layout.LayoutNodeId]
  priv header_cell_scenes : Array[@locus.SceneNodeId]
  priv columns : Array[TableColumn]
  priv mut column_id_to_index : Map[String, Int32]
  priv column_width_atoms : Array[@delta.Atom[Double]]
  priv total_width_atom : @delta.Atom[Double]
  priv mut mounted_row_cells : Map[K, MountedTableRow]
  priv body_list : VirtualList[T, K]
  priv header_height : Double
  priv mut viewport_width : Double
  priv mut viewport_height : Double
  priv mut total_columns_width : Double
  priv mut column_resize_count : Int32
  priv mut column_resize_cell_updates : Int32
  priv wheel_hit_testable : Bool
  priv mut viewport_size_effect : @delta.EffectHandle?
  priv mut disposed : Bool
}

///|
/// Creates and mounts a `VirtualTable` attached to `owner`.
///
/// Rejects duplicate column IDs, duplicate initial row keys, or an already
/// disposed/disposing `owner` scope without leaking scopes or nodes.
pub fn[T, K : Hash + Eq] VirtualTable::try_new(
  rt : @delta.Runtime,
  layout : @layout.LayoutEngine,
  scene : @locus.SceneGraph,
  items : @delta.RxList[T],
  columns~ : Array[TableColumn],
  owner~ : @delta.OwnerScope,
  config~ : VirtualTableConfig,
  key_of~ : (T) -> K,
  render_cell~ : (TableCellCtx[T, K]) -> Unit,
  render_header_cell~ : ((TableHeaderCellCtx) -> Unit)? = None,
  estimate_height~ : ((T) -> Double)? = None,
  parent_layout? : @layout.LayoutNodeId,
  parent_scene? : @locus.SceneNodeId,
  scheduler? : &@delta.Scheduler,
  router? : @locus.PointerRouter,
  on_error~ : ((VirtualListError[K]) -> Unit)? = None,
) -> Result[VirtualTable[T, K], VirtualTableError[K]] {
  // Step 1: Validate column ID uniqueness before allocating any scope or node.
  let col_count = columns.length()
  let stored_columns : Array[TableColumn] = Array(capacity=col_count)
  let column_id_to_index : Map[String, Int32] = Map([], capacity=col_count)
  let mut total_columns_width = 0.0
  for c = 0; c < col_count; c = c + 1 {
    let col = columns[c]
    if column_id_to_index.contains(col.id) {
      return Err(VirtualTableError::DuplicateColumnId(col.id))
    }
    column_id_to_index.set(col.id, c)
    stored_columns.push(col)
    total_columns_width += col.width
  }

  // Step 2: Acquire isolated child scope under owner.
  let table_scope = match rt.try_create_child_scope(owner~) {
    Some(s) => s
    None => return Err(VirtualTableError::ParentScopeDisposed)
  }

  // Step 3: Allocate root, header viewport/content, column atoms, and header cells.
  let header_cell_layouts : Array[@layout.LayoutNodeId] = Array(
    capacity=col_count,
  )
  let header_cell_scenes : Array[@locus.SceneNodeId] = Array(capacity=col_count)
  let column_width_atoms : Array[@delta.Atom[Double]] = Array(
    capacity=col_count,
  )
  let wheel_hit_testable = router is Some(_)
  let (
    root_scene,
    root_layout,
    header_viewport_scene,
    header_viewport_layout,
    header_content_scene,
    header_content_layout,
    total_width_atom,
    header_alloc_ok,
  ) = table_scope.with_scope(() => {
    let rs = scene.create_node(
      visual=make_virtual_viewport_visual(
        config.viewport_width,
        config.viewport_height,
        wheel_hit_testable,
      ),
      rect=@locus.Rect::new(
        0.0,
        0.0,
        config.viewport_width,
        config.viewport_height,
      ),
      scope=table_scope,
    )
    let rl = layout.create_node(
      style=make_table_root_style(config.viewport_width, config.viewport_height),
      user_tag=rs.to_u64(),
      owner=table_scope,
    )
    let hvs = scene.create_node(
      visual=@locus.NodeVisual::container(
        clip=@locus.ClipShape::rect(
          @locus.Rect::new(
            0.0,
            0.0,
            config.viewport_width,
            config.header_height,
          ),
        ),
      ),
      rect=@locus.Rect::new(
        0.0,
        0.0,
        config.viewport_width,
        config.header_height,
      ),
      scroll_offset=@locus.Vec2::new(0.0, 0.0),
      scope=table_scope,
    )
    let hvl = layout.create_node(
      style=make_header_viewport_style(
        config.viewport_width,
        config.header_height,
      ),
      user_tag=hvs.to_u64(),
      owner=table_scope,
    )
    let hcs = scene.create_node(
      visual=@locus.NodeVisual::container(),
      rect=@locus.Rect::new(0.0, 0.0, total_columns_width, config.header_height),
      scope=table_scope,
    )
    let hcl = layout.create_node(
      style=make_header_content_style(total_columns_width, config.header_height),
      user_tag=hcs.to_u64(),
      owner=table_scope,
    )
    let twa = @delta.atom(rt, total_columns_width)
    let mut ok = rs.is_valid() &&
      rl.is_valid() &&
      hvs.is_valid() &&
      hvl.is_valid() &&
      hcs.is_valid() &&
      hcl.is_valid()
    if ok {
      for c = 0; c < col_count; c = c + 1 {
        let col = stored_columns[c]
        let wa = @delta.atom(rt, col.width)
        column_width_atoms.push(wa)
        let cs = scene.create_node(
          visual=@locus.NodeVisual::container(),
          scope=table_scope,
        )
        let cl = layout.create_node(
          style=make_header_cell_style(col.width, config.header_height),
          user_tag=cs.to_u64(),
          owner=table_scope,
        )
        if !cs.is_valid() || !cl.is_valid() {
          ok = false
          break
        }
        ignore(scene.append_child(hcs, cs))
        ignore(layout.append_child(hcl, cl))
        header_cell_scenes.push(cs)
        header_cell_layouts.push(cl)
      }
    }
    (rs, rl, hvs, hvl, hcs, hcl, twa, ok)
  })

  if !header_alloc_ok {
    table_scope.dispose()
    return Err(VirtualTableError::ParentScopeDisposed)
  }

  let target_parent_scene = match parent_scene {
    Some(ps) => ps
    None => scene.root()
  }
  ignore(scene.append_child(target_parent_scene, root_scene))
  ignore(scene.append_child(root_scene, header_viewport_scene))
  ignore(scene.append_child(header_viewport_scene, header_content_scene))
  match parent_layout {
    Some(pl) => ignore(layout.append_child(pl, root_layout))
    None => ()
  }
  ignore(layout.append_child(root_layout, header_viewport_layout))
  ignore(layout.append_child(header_viewport_layout, header_content_layout))

  // Render optional user header cells inside table_scope.
  match render_header_cell {
    Some(render_hdr) =>
      table_scope.with_scope(() => {
        for c = 0; c < col_count; c = c + 1 {
          let col = stored_columns[c]
          render_hdr({
            scope: table_scope,
            column_index: c,
            column_id: col.id,
            title: col.title,
            column_width: column_width_atoms[c],
            cell_layout: header_cell_layouts[c],
            cell_scene: header_cell_scenes[c],
            layout,
            scene,
            runtime: rt,
          })
        }
      })
    None => ()
  }

  // Step 4: Compose VirtualList as the single vertical windowing kernel.
  let mounted_row_cells : Map[K, MountedTableRow] = Map([])
  let body_height = compute_body_viewport_height(
    config.viewport_height,
    config.header_height,
  )
  let list_config = VirtualListConfig::new(
    viewport_width=config.viewport_width,
    viewport_height=body_height,
    default_row_height=config.default_row_height,
    overscan=config.overscan,
    content_width=Some(total_columns_width),
    preserve_anchor_at_top=config.preserve_anchor_at_top,
    max_height_convergence_passes=config.max_height_convergence_passes,
  )

  let body_list_res = VirtualList::try_new(
    rt,
    layout,
    scene,
    items,
    owner=table_scope,
    config=list_config,
    key_of~,
    estimate_height~,
    parent_layout=root_layout,
    parent_scene=root_scene,
    scheduler?,
    on_error~,
    render_row=row_ctx => {
      let cur_total_w = sum_column_widths(stored_columns)
      let cells_row_scene = row_ctx.scene.create_node(
        visual=@locus.NodeVisual::container(),
        scope=row_ctx.scope,
      )
      let cells_row_layout = row_ctx.layout.create_node(
        style=make_table_cells_row_style(cur_total_w),
        user_tag=cells_row_scene.to_u64(),
        owner=row_ctx.scope,
      )
      if !cells_row_scene.is_valid() || !cells_row_layout.is_valid() {
        return
      }
      ignore(row_ctx.scene.append_child(row_ctx.row_scene, cells_row_scene))
      ignore(row_ctx.layout.append_child(row_ctx.row_layout, cells_row_layout))

      let cell_layouts : Array[@layout.LayoutNodeId] = Array(capacity=col_count)
      let cell_scenes : Array[@locus.SceneNodeId] = Array(capacity=col_count)
      let mut all_ok = true
      for c = 0; c < col_count; c = c + 1 {
        let col = stored_columns[c]
        let cs = row_ctx.scene.create_node(
          visual=@locus.NodeVisual::container(),
          scope=row_ctx.scope,
        )
        let cl = row_ctx.layout.create_node(
          style=make_table_cell_style(col.width),
          user_tag=cs.to_u64(),
          owner=row_ctx.scope,
        )
        if !cs.is_valid() || !cl.is_valid() {
          all_ok = false
          break
        }
        ignore(row_ctx.scene.append_child(cells_row_scene, cs))
        ignore(row_ctx.layout.append_child(cells_row_layout, cl))
        cell_scenes.push(cs)
        cell_layouts.push(cl)
      }
      if !all_ok {
        return
      }
      let row_scope_id = row_ctx.scope.id()
      mounted_row_cells.set(row_ctx.key, {
        scope_id: row_scope_id,
        cells_row_layout,
        cells_row_scene,
        cell_layouts,
        cell_scenes,
      })
      row_ctx.scope.on_cleanup(() => {
        match mounted_row_cells.get(row_ctx.key) {
          Some(entry) =>
            if entry.scope_id == row_scope_id {
              mounted_row_cells.remove(row_ctx.key)
            }
          None => ()
        }
      })
      for c = 0; c < col_count; c = c + 1 {
        let col = stored_columns[c]
        render_cell({
          key: row_ctx.key,
          scope: row_ctx.scope,
          item: row_ctx.item,
          index: row_ctx.index,
          column_index: c,
          column_id: col.id,
          column_width: column_width_atoms[c],
          cell_layout: cell_layouts[c],
          cell_scene: cell_scenes[c],
          layout: row_ctx.layout,
          scene: row_ctx.scene,
          runtime: row_ctx.runtime,
        })
      }
    },
  )

  let body_list = match body_list_res {
    Ok(bl) => bl
    Err(VirtualListError::DuplicateKey(k)) => {
      table_scope.dispose()
      return Err(VirtualTableError::DuplicateRowKey(k))
    }
    Err(VirtualListError::ParentScopeDisposed) => {
      table_scope.dispose()
      return Err(VirtualTableError::ParentScopeDisposed)
    }
    Err(VirtualListError::InvalidPatch(msg)) => {
      table_scope.dispose()
      return Err(VirtualTableError::InvalidPatch(msg))
    }
  }

  let table : VirtualTable[T, K] = {
    rt,
    layout,
    scene,
    table_scope,
    root_layout,
    root_scene,
    header_viewport_layout,
    header_viewport_scene,
    header_content_layout,
    header_content_scene,
    header_cell_layouts,
    header_cell_scenes,
    columns: stored_columns,
    column_id_to_index,
    column_width_atoms,
    total_width_atom,
    mounted_row_cells,
    body_list,
    header_height: config.header_height,
    viewport_width: config.viewport_width,
    viewport_height: config.viewport_height,
    total_columns_width,
    column_resize_count: 0,
    column_resize_cell_updates: 0,
    wheel_hit_testable,
    viewport_size_effect: None,
    disposed: false,
  }

  table_scope.on_cleanup(() => {
    table.disposed = true
    match table.viewport_size_effect {
      Some(eff) => {
        eff.dispose()
        table.viewport_size_effect = None
      }
      None => ()
    }
    table.mounted_row_cells.clear()
    table.mounted_row_cells = Map([])
    table.header_cell_layouts.clear()
    table.header_cell_layouts.shrink_to_fit()
    table.header_cell_scenes.clear()
    table.header_cell_scenes.shrink_to_fit()
    table.column_width_atoms.clear()
    table.column_width_atoms.shrink_to_fit()
    table.columns.clear()
    table.columns.shrink_to_fit()
    table.column_id_to_index.clear()
    table.column_id_to_index = Map([])
  })

  match router {
    Some(r) =>
      ignore(
        r.on(
          root_scene,
          @locus.PointerEventKind::Wheel,
          ctx => {
            if !table.is_live() {
              return
            }
            let ev = ctx.event()
            let raw_dx = ev.delta_x()
            let raw_dy = ev.delta_y()
            let dx = if raw_dx.is_nan() || raw_dx.is_inf() {
              0.0
            } else {
              raw_dx
            }
            let dy = if raw_dy.is_nan() || raw_dy.is_inf() {
              0.0
            } else {
              raw_dy
            }
            if dx == 0.0 && dy == 0.0 {
              return
            }
            let prev_x = table.scroll_x()
            let prev_y = table.scroll_y()
            let (next_x, next_y) = table.set_scroll_offset(
              prev_x + dx,
              prev_y + dy,
            )
            if abs_double(next_x - prev_x) > 1.0e-6 ||
              abs_double(next_y - prev_y) > 1.0e-6 {
              ctx.stop_propagation()
            }
          },
          scope=table_scope,
        ),
      )
    None => ()
  }

  Ok(table)
}

///|
fn[T, K] VirtualTable::is_live(self : VirtualTable[T, K]) -> Bool {
  !self.disposed && self.rt.is_scope_alive(self.table_scope.id())
}

///|
fn[T, K] VirtualTable::sync_header_scroll_x(self : VirtualTable[T, K]) -> Unit {
  if !self.is_live() || !self.scene.contains(self.header_viewport_scene) {
    return
  }
  let desired = @locus.Vec2::new(self.body_list.scroll_x(), 0.0)
  match self.scene.scroll_offset(self.header_viewport_scene) {
    Some(cur) =>
      if cur != desired {
        ignore(
          self.scene.set_scroll_offset(self.header_viewport_scene, desired),
        )
      }
    None =>
      ignore(self.scene.set_scroll_offset(self.header_viewport_scene, desired))
  }
}

///|
/// Updates the width of column `col_index` (clamped to `[min_width, max_width]`)
/// in `O(mounted_rows)` time without rebuilding any surviving row scope.
///
/// Synchronizes the header cell, header content width, all currently mounted
/// row cells, `body_list` content width, and horizontal scroll clamping.
/// Returns `true` iff the column was resizable and its width changed.
pub fn[T, K : Hash + Eq] VirtualTable::set_column_width(
  self : VirtualTable[T, K],
  col_index : Int32,
  new_width : Double,
) -> Bool {
  if !self.is_live() ||
    col_index < 0 ||
    col_index >= self.columns.length() ||
    new_width.is_nan() ||
    new_width.is_inf() {
    return false
  }
  let col = self.columns[col_index]
  if !col.resizable {
    return false
  }
  let clamped = col.clamp_width(new_width)
  if clamped == col.width {
    return false
  }
  self.columns[col_index] = { ..col, width: clamped, }
  let next_total = sum_column_widths(self.columns)
  self.total_columns_width = next_total

  // Update header content and header cell styles.
  if self.layout.is_alive(self.header_content_layout) {
    ignore(
      self.layout.set_style(
        self.header_content_layout,
        make_header_content_style(next_total, self.header_height),
      ),
    )
  }
  if col_index < self.header_cell_layouts.length() {
    let hdr_cell = self.header_cell_layouts[col_index]
    if self.layout.is_alive(hdr_cell) {
      ignore(
        self.layout.set_style(
          hdr_cell,
          make_header_cell_style(clamped, self.header_height),
        ),
      )
    }
  }

  // Incrementally update ONLY currently mounted rows (O(window + overscan + pinned)).
  for _, row in self.mounted_row_cells {
    if self.layout.is_alive(row.cells_row_layout) {
      ignore(
        self.layout.set_style(
          row.cells_row_layout,
          make_table_cells_row_style(next_total),
        ),
      )
    }
    if col_index < row.cell_layouts.length() {
      let cell_l = row.cell_layouts[col_index]
      if self.layout.is_alive(cell_l) {
        ignore(self.layout.set_style(cell_l, make_table_cell_style(clamped)))
      }
      self.column_resize_cell_updates += 1
    }
  }

  // Propagate total width to VirtualList (clamping scroll_x if shrunk) and sync header.
  self.body_list.set_content_width(Some(next_total))
  self.sync_header_scroll_x()
  self.column_resize_count += 1

  // Post-commit reactive notification for user cell/header bindings.
  self.rt.batch(() => {
    if !self.is_live() {
      return
    }
    if col_index < self.column_width_atoms.length() {
      self.column_width_atoms[col_index].set(clamped)
    }
    self.total_width_atom.set(next_total)
  })
  true
}

///|
/// Updates the width of the column identified by `column_id`.
pub fn[T, K : Hash + Eq] VirtualTable::set_column_width_by_id(
  self : VirtualTable[T, K],
  column_id : String,
  new_width : Double,
) -> Bool {
  match self.column_id_to_index.get(column_id) {
    Some(idx) => self.set_column_width(idx, new_width)
    None => false
  }
}

///|
/// Adjusts the width of column `col_index` by `delta`.
pub fn[T, K : Hash + Eq] VirtualTable::resize_column_by(
  self : VirtualTable[T, K],
  col_index : Int32,
  delta : Double,
) -> Bool {
  if !self.is_live() ||
    col_index < 0 ||
    col_index >= self.columns.length() ||
    delta.is_nan() ||
    delta.is_inf() {
    return false
  }
  self.set_column_width(col_index, self.columns[col_index].width + delta)
}

///|
/// Sets horizontal scroll offset on both body and header viewports atomically.
pub fn[T, K : Hash + Eq] VirtualTable::set_scroll_x(
  self : VirtualTable[T, K],
  x : Double,
) -> Double {
  let actual = self.body_list.set_scroll_x(x)
  self.sync_header_scroll_x()
  actual
}

///|
/// Sets vertical scroll offset on the body viewport only (header stays pinned).
pub fn[T, K : Hash + Eq] VirtualTable::set_scroll_y(
  self : VirtualTable[T, K],
  y : Double,
) -> Double {
  self.body_list.set_scroll_y(y)
}

///|
/// Sets both horizontal and vertical scroll offsets atomically, keeping the
/// header synchronized horizontally and pinned vertically.
pub fn[T, K : Hash + Eq] VirtualTable::set_scroll_offset(
  self : VirtualTable[T, K],
  x : Double,
  y : Double,
) -> (Double, Double) {
  let res = self.body_list.set_scroll_offset(x, y)
  self.sync_header_scroll_x()
  res
}

///|
/// Adjusts vertical scroll offset by `dy`.
pub fn[T, K : Hash + Eq] VirtualTable::scroll_by(
  self : VirtualTable[T, K],
  dy : Double,
) -> Double {
  self.body_list.scroll_by(dy)
}

///|
/// Scrolls the table body vertically by the minimum amount needed so that row
/// `index` is completely visible inside `body_viewport_height()`, leaving the
/// header pinned.
pub fn[T, K : Hash + Eq] VirtualTable::scroll_index_into_view(
  self : VirtualTable[T, K],
  index : Int32,
) -> Bool {
  if !self.is_live() {
    return false
  }
  self.body_list.scroll_index_into_view(index)
}

///|
/// Clears any pending target recorded by `scroll_index_into_view`.
pub fn[T, K] VirtualTable::clear_pending_scroll_into_view(
  self : VirtualTable[T, K],
) -> Unit {
  self.body_list.clear_pending_scroll_into_view()
}

///|
/// Reactively binds this `VirtualTable`'s outer viewport `(width, height)` to a
/// closure, routing through `VirtualTable::set_viewport_size` so `header_height`
/// is deducted and header viewport/scroll offsets stay synchronized.
pub fn[T, K : Hash + Eq] VirtualTable::bind_viewport_size(
  self : VirtualTable[T, K],
  get_size : () -> (Double, Double),
  scheduler? : &@delta.Scheduler,
) -> Unit {
  if !self.is_live() {
    return
  }
  match self.viewport_size_effect {
    Some(prev) => {
      prev.dispose()
      self.viewport_size_effect = None
    }
    None => ()
  }
  let eff = self.table_scope.with_scope(() => {
    match scheduler {
      Some(sched) =>
        @delta.autorun_with_options(self.rt, scheduler=sched, _ctx => {
          if !self.is_live() {
            return
          }
          let (w, h) = get_size()
          self.set_viewport_size(w, h)
        })
      None =>
        @delta.autorun(self.rt, () => {
          if !self.is_live() {
            return
          }
          let (w, h) = get_size()
          self.set_viewport_size(w, h)
        })
    }
  })
  if !self.is_live() {
    eff.dispose()
    self.viewport_size_effect = None
  } else {
    self.viewport_size_effect = Some(eff)
  }
}

///|
/// Updates the outer table viewport dimensions and synchronizes header and body.
pub fn[T, K : Hash + Eq] VirtualTable::set_viewport_size(
  self : VirtualTable[T, K],
  width : Double,
  height : Double,
) -> Unit {
  if !self.is_live() {
    return
  }
  let vw = sanitize_non_negative(width)
  let vh = sanitize_non_negative(height)
  if vw == self.viewport_width && vh == self.viewport_height {
    return
  }
  self.viewport_width = vw
  self.viewport_height = vh
  if self.layout.is_alive(self.root_layout) {
    ignore(
      self.layout.set_style(self.root_layout, make_table_root_style(vw, vh)),
    )
  }
  if self.scene.contains(self.root_scene) {
    ignore(
      self.scene.set_visual(
        self.root_scene,
        make_virtual_viewport_visual(vw, vh, self.wheel_hit_testable),
      ),
    )
  }
  if self.layout.is_alive(self.header_viewport_layout) {
    ignore(
      self.layout.set_style(
        self.header_viewport_layout,
        make_header_viewport_style(vw, self.header_height),
      ),
    )
  }
  if self.scene.contains(self.header_viewport_scene) {
    ignore(
      self.scene.set_visual(
        self.header_viewport_scene,
        @locus.NodeVisual::container(
          clip=@locus.ClipShape::rect(
            @locus.Rect::new(0.0, 0.0, vw, self.header_height),
          ),
        ),
      ),
    )
  }
  let body_h = compute_body_viewport_height(vh, self.header_height)
  self.body_list.set_viewport_size(vw, body_h)
  self.sync_header_scroll_x()
}

///|
/// Validates and applies a `@delta.ListPatch[T]` atomically via the underlying
/// `VirtualList` kernel.
pub fn[T, K : Hash + Eq] VirtualTable::apply_patch(
  self : VirtualTable[T, K],
  patch : @delta.ListPatch[T],
) -> Result[Unit, VirtualListError[K]] {
  let res = self.body_list.apply_patch(patch)
  self.sync_header_scroll_x()
  res
}

///|
/// Reconciles the underlying `VirtualList` window.
pub fn[T, K : Hash + Eq] VirtualTable::reconcile(
  self : VirtualTable[T, K],
) -> Unit {
  self.body_list.reconcile()
  self.sync_header_scroll_x()
}

///|
/// Reads committed measured heights of mounted rows back into `FenwickHeights`
/// and keeps the table header horizontally synchronized when changes occur.
pub fn[T, K : Hash + Eq] VirtualTable::sync_measured_heights(
  self : VirtualTable[T, K],
) -> Int32 {
  let changed = self.body_list.sync_measured_heights()
  if changed > 0 {
    self.sync_header_scroll_x()
  }
  changed
}

///|
/// Runs bounded incremental layout convergence from an arbitrary outer root.
pub fn[T, K : Hash + Eq] VirtualTable::sync_layout_from_root(
  self : VirtualTable[T, K],
  layout_root : @layout.LayoutNodeId,
  root_width : Double,
  root_height : Double,
  measurer : &@layout.TextMeasurer,
  scale_factor~ : Double = 1.0,
) -> VirtualSyncStats {
  if !self.is_live() {
    return {
      passes: 0,
      applied_patches: 0,
      updated_row_heights: 0,
      visited_nodes: 0,
      layout_cache_hits: 0,
      text_measure_calls: 0,
    }
  }
  let stats = self.body_list.sync_layout_from_root(
    layout_root,
    root_width,
    root_height,
    measurer,
    scale_factor~,
  )
  self.sync_header_scroll_x()
  stats
}

///|
/// Runs bounded incremental layout convergence from `self.root_layout()`
/// (solving header and body together in one unified layout tree).
pub fn[T, K : Hash + Eq] VirtualTable::sync_layout(
  self : VirtualTable[T, K],
  measurer : &@layout.TextMeasurer,
  scale_factor~ : Double = 1.0,
) -> VirtualSyncStats {
  self.sync_layout_from_root(
    self.root_layout,
    self.viewport_width,
    self.viewport_height,
    measurer,
    scale_factor~,
  )
}

///|
pub fn[T, K : Hash + Eq] VirtualTable::pin_key(
  self : VirtualTable[T, K],
  key : K,
) -> Bool {
  self.body_list.pin_key(key)
}

///|
pub fn[T, K : Hash + Eq] VirtualTable::unpin_key(
  self : VirtualTable[T, K],
  key : K,
) -> Bool {
  self.body_list.unpin_key(key)
}

///|
pub fn[T, K : Hash + Eq] VirtualTable::is_pinned(
  self : VirtualTable[T, K],
  key : K,
) -> Bool {
  self.body_list.is_pinned(key)
}

///|
pub fn[T, K : Hash + Eq] VirtualTable::clear_pins(
  self : VirtualTable[T, K],
) -> Unit {
  self.body_list.clear_pins()
}

///|
pub fn[T, K : Hash + Eq] VirtualTable::update_row_height(
  self : VirtualTable[T, K],
  index : Int32,
  new_height : Double,
) -> Bool {
  self.body_list.update_row_height(index, new_height)
}

///|
pub fn[T, K : Hash + Eq] VirtualTable::update_key_height(
  self : VirtualTable[T, K],
  key : K,
  new_height : Double,
) -> Bool {
  self.body_list.update_key_height(key, new_height)
}

///|
pub fn[T, K] VirtualTable::set_preserve_anchor_at_top(
  self : VirtualTable[T, K],
  enabled : Bool,
) -> Unit {
  self.body_list.set_preserve_anchor_at_top(enabled)
}

///|
/// Disposes this `VirtualTable`, its header, its underlying `VirtualList`,
/// and all mounted row scopes.
pub fn[T, K] VirtualTable::dispose(self : VirtualTable[T, K]) -> Unit {
  if self.disposed {
    return
  }
  self.disposed = true
  self.table_scope.dispose()
}

///|
/// Returns the owned `@delta.OwnerScope` of this `VirtualTable`.
pub fn[T, K] VirtualTable::scope(
  self : VirtualTable[T, K],
) -> @delta.OwnerScope {
  self.table_scope
}

///|
/// Returns the configured maximum measured-height convergence passes (`0..=4`).
pub fn[T, K] VirtualTable::max_height_convergence_passes(
  self : VirtualTable[T, K],
) -> Int32 {
  self.body_list.max_height_convergence_passes()
}

///|
pub fn[T, K] VirtualTable::is_disposed(self : VirtualTable[T, K]) -> Bool {
  self.disposed || !self.rt.is_scope_alive(self.table_scope.id())
}

///|
pub fn[T, K] VirtualTable::last_error(
  self : VirtualTable[T, K],
) -> VirtualListError[K]? {
  self.body_list.last_error()
}

///|
pub fn[T, K] VirtualTable::clear_error(self : VirtualTable[T, K]) -> Unit {
  self.body_list.clear_error()
}

///|
pub fn[T, K] VirtualTable::root_layout(
  self : VirtualTable[T, K],
) -> @layout.LayoutNodeId {
  self.root_layout
}

///|
pub fn[T, K] VirtualTable::root_scene(
  self : VirtualTable[T, K],
) -> @locus.SceneNodeId {
  self.root_scene
}

///|
pub fn[T, K] VirtualTable::header_viewport_layout(
  self : VirtualTable[T, K],
) -> @layout.LayoutNodeId {
  self.header_viewport_layout
}

///|
pub fn[T, K] VirtualTable::header_viewport_scene(
  self : VirtualTable[T, K],
) -> @locus.SceneNodeId {
  self.header_viewport_scene
}

///|
pub fn[T, K] VirtualTable::header_content_layout(
  self : VirtualTable[T, K],
) -> @layout.LayoutNodeId {
  self.header_content_layout
}

///|
pub fn[T, K] VirtualTable::header_content_scene(
  self : VirtualTable[T, K],
) -> @locus.SceneNodeId {
  self.header_content_scene
}

///|
pub fn[T, K] VirtualTable::header_cell_layout(
  self : VirtualTable[T, K],
  col_index : Int32,
) -> @layout.LayoutNodeId? {
  if col_index < 0 || col_index >= self.header_cell_layouts.length() {
    None
  } else {
    Some(self.header_cell_layouts[col_index])
  }
}

///|
pub fn[T, K] VirtualTable::header_cell_scene(
  self : VirtualTable[T, K],
  col_index : Int32,
) -> @locus.SceneNodeId? {
  if col_index < 0 || col_index >= self.header_cell_scenes.length() {
    None
  } else {
    Some(self.header_cell_scenes[col_index])
  }
}

///|
pub fn[T, K] VirtualTable::viewport_layout(
  self : VirtualTable[T, K],
) -> @layout.LayoutNodeId {
  self.body_list.viewport_layout()
}

///|
pub fn[T, K] VirtualTable::viewport_scene(
  self : VirtualTable[T, K],
) -> @locus.SceneNodeId {
  self.body_list.viewport_scene()
}

///|
pub fn[T, K] VirtualTable::content_layout(
  self : VirtualTable[T, K],
) -> @layout.LayoutNodeId {
  self.body_list.content_layout()
}

///|
pub fn[T, K] VirtualTable::content_scene(
  self : VirtualTable[T, K],
) -> @locus.SceneNodeId {
  self.body_list.content_scene()
}

///|
pub fn[T, K] VirtualTable::columns(
  self : VirtualTable[T, K],
) -> Array[TableColumn] {
  self.columns.copy()
}

///|
pub fn[T, K] VirtualTable::column_count(self : VirtualTable[T, K]) -> Int32 {
  self.columns.length()
}

///|
pub fn[T, K] VirtualTable::column_at(
  self : VirtualTable[T, K],
  col_index : Int32,
) -> TableColumn? {
  if col_index < 0 || col_index >= self.columns.length() {
    None
  } else {
    Some(self.columns[col_index])
  }
}

///|
pub fn[T, K] VirtualTable::column_index_by_id(
  self : VirtualTable[T, K],
  column_id : String,
) -> Int32? {
  self.column_id_to_index.get(column_id)
}

///|
pub fn[T, K] VirtualTable::column_width(
  self : VirtualTable[T, K],
  col_index : Int32,
) -> Double? {
  if col_index < 0 || col_index >= self.columns.length() {
    None
  } else {
    Some(self.columns[col_index].width)
  }
}

///|
pub fn[T, K] VirtualTable::total_columns_width(
  self : VirtualTable[T, K],
) -> Double {
  self.total_columns_width
}

///|
pub fn[T, K] VirtualTable::header_height(self : VirtualTable[T, K]) -> Double {
  self.header_height
}

///|
pub fn[T, K] VirtualTable::viewport_width(self : VirtualTable[T, K]) -> Double {
  self.viewport_width
}

///|
pub fn[T, K] VirtualTable::viewport_height(self : VirtualTable[T, K]) -> Double {
  self.viewport_height
}

///|
pub fn[T, K] VirtualTable::body_viewport_height(
  self : VirtualTable[T, K],
) -> Double {
  self.body_list.viewport_height()
}

///|
pub fn[T, K] VirtualTable::scroll_x(self : VirtualTable[T, K]) -> Double {
  self.body_list.scroll_x()
}

///|
pub fn[T, K] VirtualTable::scroll_y(self : VirtualTable[T, K]) -> Double {
  self.body_list.scroll_y()
}

///|
pub fn[T, K] VirtualTable::max_scroll_x(self : VirtualTable[T, K]) -> Double {
  self.body_list.max_scroll_x()
}

///|
pub fn[T, K] VirtualTable::max_scroll_y(self : VirtualTable[T, K]) -> Double {
  self.body_list.max_scroll_y()
}

///|
pub fn[T, K] VirtualTable::content_width(self : VirtualTable[T, K]) -> Double {
  self.body_list.content_width()
}

///|
pub fn[T, K] VirtualTable::total_height(self : VirtualTable[T, K]) -> Double {
  self.body_list.total_height()
}

///|
pub fn[T, K] VirtualTable::item_count(self : VirtualTable[T, K]) -> Int32 {
  self.body_list.item_count()
}

///|
pub fn[T, K] VirtualTable::mounted_count(self : VirtualTable[T, K]) -> Int32 {
  self.body_list.mounted_count()
}

///|
pub fn[T, K] VirtualTable::pinned_count(self : VirtualTable[T, K]) -> Int32 {
  self.body_list.pinned_count()
}

///|
pub fn[T, K] VirtualTable::visible_range(
  self : VirtualTable[T, K],
) -> (Int32, Int32) {
  self.body_list.visible_range()
}

///|
pub fn[T, K] VirtualTable::materialized_range(
  self : VirtualTable[T, K],
) -> (Int32, Int32) {
  self.body_list.materialized_range()
}

///|
pub fn[T, K] VirtualTable::row_offset(
  self : VirtualTable[T, K],
  index : Int32,
) -> Double {
  self.body_list.row_offset(index)
}

///|
pub fn[T, K] VirtualTable::row_height(
  self : VirtualTable[T, K],
  index : Int32,
) -> Double? {
  self.body_list.row_height(index)
}

///|
pub fn[T, K : Hash + Eq] VirtualTable::index_of_key(
  self : VirtualTable[T, K],
  key : K,
) -> Int32? {
  self.body_list.index_of_key(key)
}

///|
pub fn[T, K] VirtualTable::key_at(
  self : VirtualTable[T, K],
  index : Int32,
) -> K? {
  self.body_list.key_at(index)
}

///|
pub fn[T, K : Hash + Eq] VirtualTable::mounted_row_info(
  self : VirtualTable[T, K],
  key : K,
) -> MountedRowInfo? {
  self.body_list.mounted_row_info(key)
}

///|
pub fn[T, K : Hash + Eq] VirtualTable::mounted_row_cells(
  self : VirtualTable[T, K],
  key : K,
) -> MountedTableRowInfo? {
  match
    (self.body_list.mounted_row_info(key), self.mounted_row_cells.get(key)) {
    (Some(base), Some(row)) =>
      Some({
        scope_id: base.scope_id,
        row_layout: base.row_layout,
        row_scene: base.row_scene,
        cells_row_layout: row.cells_row_layout,
        cells_row_scene: row.cells_row_scene,
        cell_layouts: row.cell_layouts.copy(),
        cell_scenes: row.cell_scenes.copy(),
        index: base.index,
        top: base.top,
        height: base.height,
      })
    _ => None
  }
}

///|
pub fn[T, K] VirtualTable::stats(
  self : VirtualTable[T, K],
) -> VirtualTableStats {
  {
    list_stats: self.body_list.stats(),
    column_count: self.columns.length(),
    total_columns_width: self.total_columns_width,
    column_resize_count: self.column_resize_count,
    column_resize_cell_updates: self.column_resize_cell_updates,
  }
}
