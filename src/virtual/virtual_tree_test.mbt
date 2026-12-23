///|
priv struct TreeItem {
  label : String
  height : Double
}

///|
fn make_tree_item(label : String, height~ : Double = 24.0) -> TreeItem {
  { label, height, }
}

///|
fn visible_keys_of(
  tree : @virtual.VirtualTree[TreeItem, Int32],
) -> Array[Int32] {
  let n = tree.visible_count()
  let out : Array[Int32] = Array(capacity=n)
  for i = 0; i < n; i = i + 1 {
    out.push(tree.visible_key_at(i).unwrap())
  }
  out
}

///|
test "VirtualTree expand/collapse maintains incremental flat projection, indentation, and preserves surviving/pinned scopes" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let owner = rt.create_scope()

  // Tree topology:
  // 1 (expanded)
  //   10 (expanded)
  //     100
  //     101
  //   11 (collapsed)
  //     110
  //     111
  // 2 (expanded)
  //   20
  //   21
  // 3..25 (extra roots so node 25 is offscreen and can be pinned)
  let roots : Array[@virtual.TreeNodeInput[TreeItem, Int32]] = [
    @virtual.TreeNodeInput::new(
      key=1,
      data=make_tree_item("Root-1"),
      expanded=true,
      children=[
        @virtual.TreeNodeInput::new(
          key=10,
          data=make_tree_item("Branch-10"),
          expanded=true,
          children=[
            @virtual.TreeNodeInput::new(
              key=100,
              data=make_tree_item("Leaf-100"),
            ),
            @virtual.TreeNodeInput::new(
              key=101,
              data=make_tree_item("Leaf-101"),
            ),
          ],
        ),
        @virtual.TreeNodeInput::new(
          key=11,
          data=make_tree_item("Branch-11"),
          expanded=false,
          children=[
            @virtual.TreeNodeInput::new(
              key=110,
              data=make_tree_item("Leaf-110"),
            ),
            @virtual.TreeNodeInput::new(
              key=111,
              data=make_tree_item("Leaf-111"),
            ),
          ],
        ),
      ],
    ),
    @virtual.TreeNodeInput::new(
      key=2,
      data=make_tree_item("Root-2"),
      expanded=true,
      children=[
        @virtual.TreeNodeInput::new(key=20, data=make_tree_item("Leaf-20")),
        @virtual.TreeNodeInput::new(key=21, data=make_tree_item("Leaf-21")),
      ],
    ),
  ]
  for r = 30; r <= 52; r = r + 1 {
    roots.push(
      @virtual.TreeNodeInput::new(key=r, data=make_tree_item("Root-\{r}")),
    )
  }

  let mount_counts : Map[Int32, Int32] = Map([])
  let expanded_log_root1 : Array[Bool] = []
  let config = @virtual.VirtualTreeConfig::new(
    viewport_width=320.0,
    viewport_height=192.0, // 8 visible rows
    default_row_height=24.0,
    overscan=1,
    indent_width=16.0,
  )
  let tree = @virtual.VirtualTree::try_new(
    rt,
    layout,
    scene,
    roots~,
    owner~,
    config~,
    estimate_height=Some((item, _depth) => item.height),
    render_row=ctx => {
      let prev = mount_counts.get(ctx.key).unwrap_or(0)
      mount_counts.set(ctx.key, prev + 1)
      if ctx.key == 1 {
        ignore(
          @delta.autorun(ctx.runtime, () => {
            expanded_log_root1.push(ctx.expanded.get())
          }),
        )
      }
      let box_s = ctx.scene.create_node(
        visual=@locus.NodeVisual::from_box(
          @locus.BoxVisual::solid(@locus.Color::white()),
        ),
        scope=ctx.scope,
      )
      ignore(ctx.scene.append_child(ctx.content_scene, box_s))
      let box_l = ctx.layout.create_node(
        style=@layout.block_style()
          .with_height(@layout.px(ctx.data.peek().height))
          .with_flex_shrink(0.0),
        user_tag=box_s.to_u64(),
        owner=ctx.scope,
      )
      ignore(ctx.layout.append_child(ctx.content_layout, box_l))
    },
  ).unwrap()

  ignore(tree.sync_layout(measurer))
  assert_eq(tree.total_node_count(), 33)
  assert_eq(tree.visible_count(), 31) // 110 and 111 hidden under collapsed 11
  assert_eq(tree.visible_key_at(0), Some(1))
  assert_eq(tree.visible_key_at(1), Some(10))
  assert_eq(tree.visible_key_at(2), Some(100))
  assert_eq(tree.visible_key_at(3), Some(101))
  assert_eq(tree.visible_key_at(4), Some(11))
  assert_eq(tree.visible_key_at(5), Some(2))
  assert_eq(tree.visible_key_at(6), Some(20))
  assert_eq(tree.visible_key_at(7), Some(21))

  // Verify layout indentation matches depth * indent_width (0, 16, 32).
  let r1 = tree.mounted_row_info(1).unwrap()
  let r10 = tree.mounted_row_info(10).unwrap()
  let r100 = tree.mounted_row_info(100).unwrap()
  assert_eq(r1.depth, 0)
  assert_eq(r10.depth, 1)
  assert_eq(r100.depth, 2)
  assert_eq(layout.committed_frame(r1.content_layout).unwrap().rect().x(), 0.0)
  assert_eq(
    layout.committed_frame(r10.content_layout).unwrap().rect().x(),
    16.0,
  )
  assert_eq(
    layout.committed_frame(r100.content_layout).unwrap().rect().x(),
    32.0,
  )

  // Pin offscreen node 52 and capture surviving sibling root 2 and root 1 info.
  assert_true(tree.pin_key(52))
  let r2_before = tree.mounted_row_info(2).unwrap()
  let r52_before = tree.mounted_row_info(52).unwrap()

  // Collapse Root 1: removes [10, 100, 101, 11] (4 rows).
  assert_eq(tree.collapse(1), Ok(true))
  assert_eq(tree.collapse(1), Ok(false)) // idempotent no-op
  assert_eq(tree.visible_count(), 27)
  assert_eq(tree.visible_key_at(0), Some(1))
  assert_eq(tree.visible_key_at(1), Some(2))
  assert_eq(tree.visible_key_at(2), Some(20))
  assert_eq(expanded_log_root1, [true, false])

  // Root 1, surviving sibling Root 2, and offscreen Pinned node 52 kept exact scopes!
  let r1_after_collapse = tree.mounted_row_info(1).unwrap()
  let r2_after_collapse = tree.mounted_row_info(2).unwrap()
  let r52_after_collapse = tree.mounted_row_info(52).unwrap()
  assert_eq(r1_after_collapse.scope_id, r1.scope_id)
  assert_eq(r1_after_collapse.row_layout, r1.row_layout)
  assert_eq(r1_after_collapse.row_scene, r1.row_scene)
  assert_eq(r2_after_collapse.scope_id, r2_before.scope_id)
  assert_eq(r2_after_collapse.row_layout, r2_before.row_layout)
  assert_eq(r2_after_collapse.row_scene, r2_before.row_scene)
  assert_eq(r52_after_collapse.scope_id, r52_before.scope_id)
  assert_eq(r52_after_collapse.row_layout, r52_before.row_layout)
  assert_eq(r52_after_collapse.row_scene, r52_before.row_scene)
  assert_eq(mount_counts.get(1), Some(1))
  assert_eq(mount_counts.get(2), Some(1))
  assert_eq(mount_counts.get(52), Some(1))

  // Toggle hidden child 11 to expanded while Root 1 is collapsed -> no visible splice yet!
  assert_eq(tree.expand(11), Ok(true))
  assert_eq(tree.visible_count(), 27)

  // Re-expand Root 1: restores 10 (still expanded: 100, 101) AND 11 (now expanded: 110, 111)!
  assert_eq(tree.expand(1), Ok(true))
  assert_eq(tree.visible_count(), 33)
  assert_eq(tree.visible_key_at(0), Some(1))
  assert_eq(tree.visible_key_at(1), Some(10))
  assert_eq(tree.visible_key_at(2), Some(100))
  assert_eq(tree.visible_key_at(3), Some(101))
  assert_eq(tree.visible_key_at(4), Some(11))
  assert_eq(tree.visible_key_at(5), Some(110))
  assert_eq(tree.visible_key_at(6), Some(111))
  assert_eq(tree.visible_key_at(7), Some(2))
  assert_eq(expanded_log_root1, [true, false, true])
  // Root 1, Root 2, and Pinned 52 STILL never rebuilt!
  assert_eq(mount_counts.get(1), Some(1))
  assert_eq(mount_counts.get(2), Some(1))
  assert_eq(mount_counts.get(52), Some(1))

  // Updating indent width repositions mounted rows without rebuilding scopes.
  tree.set_indent_width(24.0)
  ignore(tree.sync_layout(measurer))
  let r100_indented = tree.mounted_row_info(100).unwrap()
  assert_eq(
    layout.committed_frame(r100_indented.content_layout).unwrap().rect().x(),
    48.0,
  )
  assert_eq(mount_counts.get(1), Some(1))

  owner.dispose()
  assert_true(tree.is_disposed())
  assert_all_clean(rt, layout, scene, router, measurer)
}

///|
test "VirtualTree rejects tree-wide duplicate keys (including collapsed subtrees) and DISPOSING owner" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let owner = rt.create_scope()

  let config = @virtual.VirtualTreeConfig::new(
    viewport_width=300.0,
    viewport_height=120.0,
    default_row_height=24.0,
    overscan=1,
  )

  // 1) Duplicate between visible root and hidden collapsed descendant rejected before allocations.
  let dup_roots = [
    @virtual.TreeNodeInput::new(
      key=1,
      data=make_tree_item("R1"),
      expanded=false,
      children=[
        @virtual.TreeNodeInput::new(key=2, data=make_tree_item("HiddenDup")),
      ],
    ),
    @virtual.TreeNodeInput::new(key=2, data=make_tree_item("R2")),
  ]
  match
    @virtual.VirtualTree::try_new(
      rt,
      layout,
      scene,
      roots=dup_roots,
      owner~,
      config~,
      render_row=_ => (),
    ) {
    Err(@virtual.VirtualTreeError::DuplicateKey(k)) => assert_eq(k, 2)
    _ => fail("expected DuplicateKey(2)")
  }
  assert_eq(layout.diagnostics().active_nodes, 0)
  assert_eq(scene.diagnostics().active_nodes, 0)

  // 2) Valid tree rejects duplicate keys on insert_node (both visible & hidden) and replace_roots.
  let errors : Array[@virtual.VirtualTreeError[Int32]] = []
  let valid_roots = [
    @virtual.TreeNodeInput::new(
      key=1,
      data=make_tree_item("R1"),
      expanded=false,
      children=[
        @virtual.TreeNodeInput::new(key=10, data=make_tree_item("Hidden-10")),
      ],
    ),
    @virtual.TreeNodeInput::new(key=2, data=make_tree_item("R2")),
  ]
  let tree = @virtual.VirtualTree::try_new(
    rt,
    layout,
    scene,
    roots=valid_roots,
    owner~,
    config~,
    render_row=_ => (),
    on_error=Some(e => errors.push(e)),
  ).unwrap()
  assert_eq(tree.total_node_count(), 3)
  assert_eq(tree.visible_count(), 2)

  // Duplicate against hidden collapsed descendant key 10!
  assert_eq(
    tree.insert_node(
      None,
      2,
      @virtual.TreeNodeInput::new(key=10, data=make_tree_item("DupHidden")),
    ),
    Err(@virtual.VirtualTreeError::DuplicateKey(10)),
  )
  // Duplicate inside inserted subtree itself!
  assert_eq(
    tree.insert_node(
      Some(2),
      0,
      @virtual.TreeNodeInput::new(
        key=20,
        data=make_tree_item("New20"),
        expanded=true,
        children=[
          @virtual.TreeNodeInput::new(key=20, data=make_tree_item("SelfDup")),
        ],
      ),
    ),
    Err(@virtual.VirtualTreeError::DuplicateKey(20)),
  )
  // Missing parent & invalid index rejected atomically.
  assert_eq(
    tree.insert_node(
      Some(999),
      0,
      @virtual.TreeNodeInput::new(key=30, data=make_tree_item("X")),
    ),
    Err(@virtual.VirtualTreeError::NodeNotFound(999)),
  )
  assert_eq(
    tree.insert_node(
      None,
      9,
      @virtual.TreeNodeInput::new(key=30, data=make_tree_item("X")),
    ),
    Err(@virtual.VirtualTreeError::InvalidIndex(9)),
  )
  // replace_roots with duplicate rejected atomically leaving tree intact.
  assert_eq(
    tree.replace_roots(dup_roots),
    Err(@virtual.VirtualTreeError::DuplicateKey(2)),
  )
  assert_eq(tree.total_node_count(), 3)
  assert_eq(tree.visible_count(), 2)
  assert_eq(errors.length(), 5)
  assert_eq(tree.stats().rejected_ops, 5)

  // 3) DISPOSING owner guard.
  let mut disposing_rejected = false
  let temp_scope = rt.create_scope()
  temp_scope.on_cleanup(() => {
    match
      @virtual.VirtualTree::try_new(
        rt,
        layout,
        scene,
        roots=valid_roots,
        owner=temp_scope,
        config~,
        render_row=_ => (),
      ) {
      Err(@virtual.VirtualTreeError::ParentScopeDisposed) =>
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
test "VirtualTree pinned subtree collapse/re-expand, incremental mutations, expand_all/collapse_all, and strict cleanup" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let owner = rt.create_scope()
  let text_style = @layout.TextStyle::default()

  let roots : Array[@virtual.TreeNodeInput[TreeItem, Int32]] = [
    @virtual.TreeNodeInput::new(
      key=1,
      data=make_tree_item("Folder-1"),
      expanded=true,
      children=[
        @virtual.TreeNodeInput::new(key=10, data=make_tree_item("Child-10")),
        @virtual.TreeNodeInput::new(key=11, data=make_tree_item("Child-11")),
      ],
    ),
    @virtual.TreeNodeInput::new(key=2, data=make_tree_item("Leaf-2")),
  ]
  for r = 30; r <= 57; r = r + 1 {
    roots.push(
      @virtual.TreeNodeInput::new(key=r, data=make_tree_item("Root-\{r}")),
    )
  }

  let mount_counts : Map[Int32, Int32] = Map([])
  let has_children_leaf2 : Array[Bool] = []
  let data_updates_leaf2 : Array[String] = []
  let config = @virtual.VirtualTreeConfig::new(
    viewport_width=320.0,
    viewport_height=120.0, // 5 visible rows
    default_row_height=24.0,
    overscan=1,
  )
  let tree = @virtual.VirtualTree::try_new(
    rt,
    layout,
    scene,
    roots~,
    owner~,
    config~,
    estimate_height=Some((item, _d) => item.height),
    render_row=ctx => {
      let prev = mount_counts.get(ctx.key).unwrap_or(0)
      mount_counts.set(ctx.key, prev + 1)
      if ctx.key == 2 {
        ignore(
          @delta.autorun(ctx.runtime, () => {
            has_children_leaf2.push(ctx.has_children.get())
          }),
        )
        ignore(
          @delta.autorun(ctx.runtime, () => {
            data_updates_leaf2.push(ctx.data.get().label)
          }),
        )
      }
      let ts = ctx.scene.create_node(
        visual=@locus.NodeVisual::from_text_run(
          @locus.TextRunVisual::new(@locus.Color::black()),
        ),
        scope=ctx.scope,
      )
      ignore(ctx.scene.append_child(ctx.content_scene, ts))
      let tl = ctx.layout.create_text_node(
        ctx.data.peek().label,
        text_style~,
        style=@layout.block_style()
          .with_height(@layout.px(ctx.data.peek().height))
          .with_flex_shrink(0.0),
        user_tag=ts.to_u64(),
        owner=ctx.scope,
      )
      ignore(ctx.layout.append_child(ctx.content_layout, tl))
    },
  ).unwrap()

  ignore(tree.sync_layout(measurer))

  // Pin descendant 10, scroll far away so 10 is offscreen -> remains mounted.
  assert_true(tree.pin_key(10))
  let c10_before = tree.mounted_row_info(10).unwrap()
  ignore(tree.set_scroll_y(480.0)) // around row 20
  ignore(tree.sync_layout(measurer))
  ignore(layout.release_retired_shaped_texts(measurer))
  ignore(scene.drain_retired_shaped_texts())
  assert_eq(tree.mounted_row_info(10).unwrap().scope_id, c10_before.scope_id)

  // Collapse Folder-1 while scrolled away: pinned child 10 leaves visible list and unmounts cleanly!
  let scopes_before_collapse = rt.diagnostics().active_scopes
  assert_eq(tree.collapse(1), Ok(true))
  ignore(tree.sync_layout(measurer))
  ignore(layout.release_retired_shaped_texts(measurer))
  ignore(scene.drain_retired_shaped_texts())
  assert_eq(tree.mounted_row_info(10), None)
  assert_true(rt.diagnostics().active_scopes < scopes_before_collapse)

  // Re-expand Folder-1 while still scrolled away: pinned child 10 automatically re-mounts!
  assert_eq(tree.expand(1), Ok(true))
  ignore(tree.sync_layout(measurer))
  assert_true(tree.mounted_row_info(10) is Some(_))

  // Scroll back to top (Leaf-2 remounts once since it was unpinned) and test insert_node, update_node_data, remove_subtree.
  ignore(tree.set_scroll_y(0.0))
  ignore(tree.sync_layout(measurer))
  let leaf2_before = tree.mounted_row_info(2).unwrap()
  assert_eq(has_children_leaf2, [false, false])
  assert_eq(tree.expand(2), Ok(true))
  assert_eq(
    tree.insert_node(
      Some(2),
      0,
      @virtual.TreeNodeInput::new(key=200, data=make_tree_item("New-200")),
    ),
    Ok(()),
  )
  assert_eq(has_children_leaf2, [false, false, true])
  assert_eq(tree.visible_key_at(4), Some(200))
  // Insert at middle & end of Folder-1.
  assert_eq(
    tree.insert_node(
      Some(1),
      1,
      @virtual.TreeNodeInput::new(key=105, data=make_tree_item("Mid-105")),
    ),
    Ok(()),
  )
  assert_eq(
    tree.insert_node(
      Some(1),
      3,
      @virtual.TreeNodeInput::new(key=12, data=make_tree_item("End-12")),
    ),
    Ok(()),
  )
  let first_eight = visible_keys_of(tree)
  assert_eq(first_eight[0], 1)
  assert_eq(first_eight[1], 10)
  assert_eq(first_eight[2], 105)
  assert_eq(first_eight[3], 11)
  assert_eq(first_eight[4], 12)
  assert_eq(first_eight[5], 2)
  assert_eq(first_eight[6], 200)

  // update_node_data updates reactive data atom & height without rebuilding Leaf-2 scope.
  assert_eq(
    tree.update_node_data(2, make_tree_item("Leaf-2-renamed", height=40.0)),
    Ok(()),
  )
  let leaf2_after = tree.mounted_row_info(2).unwrap()
  assert_eq(leaf2_after.scope_id, leaf2_before.scope_id)
  assert_eq(leaf2_after.height, 40.0)
  assert_eq(data_updates_leaf2, ["Leaf-2", "Leaf-2", "Leaf-2-renamed"])

  // remove_subtree removes child 200 (returning Leaf-2 to leaf) and removes pinned child 10 (clearing pin!).
  assert_eq(tree.remove_subtree(200), Ok(1))
  assert_eq(has_children_leaf2, [false, false, true, false])
  assert_true(tree.is_pinned(10))
  assert_eq(tree.remove_subtree(10), Ok(1))
  assert_false(tree.is_pinned(10))
  assert_eq(tree.pinned_count(), 0)

  // collapse_all & expand_all preserve surviving root row scopes.
  let r1_id = tree.mounted_row_info(1).unwrap().scope_id
  let r1_mounts = mount_counts.get(1).unwrap()
  tree.collapse_all()
  assert_eq(tree.visible_count(), 30)
  assert_eq(tree.mounted_row_info(1).unwrap().scope_id, r1_id)
  assert_eq(mount_counts.get(1), Some(r1_mounts))
  tree.expand_all()
  assert_eq(tree.visible_count(), 33) // 30 roots + 105, 11, 12
  assert_eq(tree.mounted_row_info(1).unwrap().scope_id, r1_id)
  assert_eq(mount_counts.get(1), Some(r1_mounts))

  // replace_roots preserves surviving key 1's scope while updating its depth/data.
  assert_eq(
    tree.replace_roots([
      @virtual.TreeNodeInput::new(
        key=500,
        data=make_tree_item("NewRoot"),
        expanded=true,
        children=[
          @virtual.TreeNodeInput::new(key=1, data=make_tree_item("Moved-1")),
        ],
      ),
    ]),
    Ok(()),
  )
  let r1_moved = tree.mounted_row_info(1).unwrap()
  assert_eq(r1_moved.scope_id, r1_id)
  assert_eq(r1_moved.depth, 1)
  assert_eq(tree.total_node_count(), 2)
  assert_eq(tree.visible_count(), 2)

  owner.dispose()
  assert_all_clean(rt, layout, scene, router, measurer)
}

///|
fn build_scaled_tree(
  root_count : Int32,
  groups_per_root : Int32,
  leaves_per_group : Int32,
  deep_chain_len : Int32,
) -> (Array[@virtual.TreeNodeInput[TreeItem, Int32]], Int32, Int32) {
  let mut next_id : Int32 = 1
  let roots : Array[@virtual.TreeNodeInput[TreeItem, Int32]] = Array(
    capacity=root_count + 1,
  )
  let mut pinned_target : Int32 = -1
  for r = 0; r < root_count; r = r + 1 {
    let r_id = next_id
    next_id += 1
    let groups : Array[@virtual.TreeNodeInput[TreeItem, Int32]] = Array(
      capacity=groups_per_root,
    )
    for g = 0; g < groups_per_root; g = g + 1 {
      let g_id = next_id
      next_id += 1
      let leaves : Array[@virtual.TreeNodeInput[TreeItem, Int32]] = Array(
        capacity=leaves_per_group,
      )
      for l = 0; l < leaves_per_group; l = l + 1 {
        let l_id = next_id
        next_id += 1
        if r == 0 && g == 0 && l == 0 {
          pinned_target = l_id
        }
        leaves.push(
          @virtual.TreeNodeInput::new(
            key=l_id,
            data=make_tree_item("L-\{l_id}"),
          ),
        )
      }
      groups.push(
        @virtual.TreeNodeInput::new(
          key=g_id,
          data=make_tree_item("G-\{g_id}"),
          expanded=true,
          children=leaves,
        ),
      )
    }
    roots.push(
      @virtual.TreeNodeInput::new(
        key=r_id,
        data=make_tree_item("R-\{r_id}"),
        expanded=true,
        children=groups,
      ),
    )
  }

  // Append a deep nested chain to prove iterative traversal handles deep nesting safely.
  if deep_chain_len > 0 {
    let mut chain = @virtual.TreeNodeInput::new(
      key=next_id,
      data=make_tree_item("DeepLeaf-\{next_id}"),
    )
    next_id += 1
    for _d = 1; _d < deep_chain_len; _d = _d + 1 {
      let cur_id = next_id
      next_id += 1
      chain = @virtual.TreeNodeInput::new(
        key=cur_id,
        data=make_tree_item("Deep-\{cur_id}"),
        expanded=true,
        children=[chain],
      )
    }
    roots.push(chain)
  }

  (roots, next_id - 1, pinned_target)
}

///|
fn run_tree_scale_benchmark(
  root_count : Int32,
  groups_per_root : Int32,
  leaves_per_group : Int32,
  deep_chain_len : Int32,
) -> (Int32, Int32, Int32, Int32, Int32, Int32) raise {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let owner = rt.create_scope()
  let text_style = @layout.TextStyle::default()

  let (roots, total_nodes, pinned_key) = build_scaled_tree(
    root_count, groups_per_root, leaves_per_group, deep_chain_len,
  )
  let second_root_key = roots[1].key
  let mount_counts : Map[Int32, Int32] = Map([])
  let config = @virtual.VirtualTreeConfig::new(
    viewport_width=360.0,
    viewport_height=240.0, // 10 visible rows
    default_row_height=24.0,
    overscan=2,
    indent_width=12.0,
  )
  let tree = @virtual.VirtualTree::try_new(
    rt,
    layout,
    scene,
    roots~,
    owner~,
    config~,
    estimate_height=Some((item, _d) => item.height),
    render_row=ctx => {
      let prev = mount_counts.get(ctx.key).unwrap_or(0)
      mount_counts.set(ctx.key, prev + 1)
      let ts = ctx.scene.create_node(
        visual=@locus.NodeVisual::from_text_run(
          @locus.TextRunVisual::new(@locus.Color::black()),
        ),
        scope=ctx.scope,
      )
      ignore(ctx.scene.append_child(ctx.content_scene, ts))
      let tl = ctx.layout.create_text_node(
        ctx.data.peek().label,
        text_style~,
        style=@layout.block_style()
          .with_height(@layout.px(24.0))
          .with_flex_shrink(0.0),
        user_tag=ts.to_u64(),
        owner=ctx.scope,
      )
      ignore(ctx.layout.append_child(ctx.content_layout, tl))
    },
  ).unwrap()

  assert_eq(tree.total_node_count(), total_nodes)
  assert_eq(tree.visible_count(), total_nodes)
  assert_true(tree.pin_key(pinned_key))
  let pinned_before = tree.mounted_row_info(pinned_key).unwrap()

  let max_mounted_bound : Int32 = 15 // 10 visible + 2*2 overscan + 1 pinned
  let mut peak_mounted : Int32 = 0
  let mut peak_scopes : Int32 = 0
  let mut peak_layout : Int32 = 0
  let mut peak_scene : Int32 = 0
  let mut peak_scene_shaped : Int32 = 0
  let mut peak_measurer_shaped : Int32 = 0

  let checkpoints : Array[Double] = [
    0.0,
    (total_nodes / 2).to_double() * 24.0,
    (total_nodes - 12).to_double() * 24.0,
    0.0,
  ]
  for step = 0; step < checkpoints.length(); step = step + 1 {
    ignore(tree.set_scroll_y(checkpoints[step]))
    if step == 1 {
      // Collapse and re-expand an entire root subtree at midpoint.
      let before_vis = tree.visible_count()
      assert_eq(tree.collapse(second_root_key), Ok(true))
      assert_true(tree.visible_count() < before_vis)
      assert_eq(tree.expand(second_root_key), Ok(true))
      assert_eq(tree.visible_count(), before_vis)
    }
    ignore(tree.sync_layout(measurer))
    ignore(layout.release_retired_shaped_texts(measurer))
    ignore(scene.drain_retired_shaped_texts())

    let cur_mounted = tree.mounted_count()
    let cur_scopes = rt.diagnostics().active_scopes
    let cur_layout = layout.diagnostics().active_nodes
    let cur_scene = scene.diagnostics().active_nodes
    let cur_scene_shaped = scene.diagnostics().active_shaped_texts
    let cur_measurer_shaped = measurer.active_shaped_count()

    assert_true(cur_mounted <= max_mounted_bound)
    assert_true(cur_scene_shaped <= max_mounted_bound)
    assert_true(cur_measurer_shaped <= max_mounted_bound)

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

  // Pinned leaf under root 0 survived scrolling to the bottom and collapsing/expanding root 1 with zero rebuilds!
  let pinned_after = tree.mounted_row_info(pinned_key).unwrap()
  assert_eq(pinned_after.scope_id, pinned_before.scope_id)
  assert_eq(pinned_after.row_layout, pinned_before.row_layout)
  assert_eq(pinned_after.row_scene, pinned_before.row_scene)
  assert_eq(mount_counts.get(pinned_key), Some(1))

  owner.dispose()
  assert_all_clean(rt, layout, scene, router, measurer)
  (
    peak_mounted, peak_scopes, peak_layout, peak_scene, peak_scene_shaped, peak_measurer_shaped,
  )
}

///|
test "VirtualTree 1,000 vs 100,000 nodes (including deep chain) maintain identical constant resource upper bounds" {
  // 10 * (1 + 5 * (1 + 19)) + 50 = 1,060 nodes
  let (m1k, s1k, l1k, sc1k, st1k, mt1k) = run_tree_scale_benchmark(
    10, 5, 19, 50,
  )
  // 100 * (1 + 10 * (1 + 99)) + 200 = 100,300 nodes (with 200-level deep chain)
  let (m100k, s100k, l100k, sc100k, st100k, mt100k) = run_tree_scale_benchmark(
    100, 10, 99, 200,
  )
  assert_eq(m1k, m100k)
  assert_eq(s1k, s100k)
  assert_eq(l1k, l100k)
  assert_eq(sc1k, sc100k)
  assert_eq(st1k, st100k)
  assert_eq(mt1k, mt100k)
  assert_true(m100k <= 15)
  assert_true(st100k <= 15)
  assert_true(mt100k <= 15)
}

///|
test "VirtualTree preserves visual scroll anchor when expanding above viewport and defers hidden inserts until expand" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let owner = rt.create_scope()

  let roots : Array[@virtual.TreeNodeInput[TreeItem, Int32]] = [
    @virtual.TreeNodeInput::new(
      key=1,
      data=make_tree_item("TopFolder"),
      expanded=false,
      children=[
        @virtual.TreeNodeInput::new(key=101, data=make_tree_item("HiddenA")),
        @virtual.TreeNodeInput::new(key=102, data=make_tree_item("HiddenB")),
      ],
    ),
  ]
  for i = 2; i <= 40; i = i + 1 {
    roots.push(
      @virtual.TreeNodeInput::new(key=i, data=make_tree_item("Row-\{i}")),
    )
  }

  let tree = @virtual.VirtualTree::try_new(
    rt,
    layout,
    scene,
    roots~,
    owner~,
    config=@virtual.VirtualTreeConfig::new(
      viewport_width=300.0,
      viewport_height=120.0, // 5 visible rows
      default_row_height=24.0,
      overscan=1,
      indent_width=16.0,
    ),
    render_row=_ => (),
  ).unwrap()

  // Insert child into collapsed TopFolder -> hidden until TopFolder expands.
  assert_eq(tree.visible_count(), 40)
  assert_eq(
    tree.insert_node(
      Some(1),
      1,
      @virtual.TreeNodeInput::new(key=103, data=make_tree_item("HiddenMid")),
    ),
    Ok(()),
  )
  assert_eq(tree.total_node_count(), 43)
  assert_eq(tree.visible_count(), 40)
  assert_eq(tree.visible_index_of(103), None)

  // Scroll down so Row-20 (index 19, y = 456.0) is anchored at top of viewport (+6px sub-row offset).
  assert_eq(tree.set_scroll_y(462.0), 462.0)
  let anchor_before = tree.mounted_row_info(20).unwrap()
  assert_eq(anchor_before.visible_index, 19)

  // Expand TopFolder above viewport (+3 rows = +72px): anchor preservation keeps Row-20 at the same visual offset!
  assert_eq(tree.expand(1), Ok(true))
  assert_eq(tree.visible_count(), 43)
  assert_eq(tree.scroll_y(), 534.0) // 462 + 72
  let anchor_after = tree.mounted_row_info(20).unwrap()
  assert_eq(anchor_after.visible_index, 22)
  assert_eq(anchor_after.scope_id, anchor_before.scope_id)

  // Verify visible_row_at snapshot reflects exact pre-order including deferred insert 103.
  let mid_info = tree.visible_row_at(2).unwrap()
  assert_eq(mid_info.key, 103)
  assert_eq(mid_info.depth, 1)
  assert_eq(mid_info.indent_px, 16.0)

  owner.dispose()
  assert_all_clean(rt, layout, scene, router, measurer)
}

///|
test "DEF-02 regression: insert_node appending after collapsed sibling with single/nested hidden descendants preserves exact pre-order" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let owner = rt.create_scope()

  // Case 1: Single-level collapsed sibling 10 -> [100, 101] followed by roots 2, 3, 4.
  let tree1 = @virtual.VirtualTree::try_new(
    rt,
    layout,
    scene,
    roots=[
      @virtual.TreeNodeInput::new(
        key=1,
        data=make_tree_item("R1"),
        expanded=true,
        children=[
          @virtual.TreeNodeInput::new(
            key=10,
            data=make_tree_item("C10"),
            expanded=false,
            children=[
              @virtual.TreeNodeInput::new(key=100, data=make_tree_item("G100")),
              @virtual.TreeNodeInput::new(key=101, data=make_tree_item("G101")),
            ],
          ),
        ],
      ),
      @virtual.TreeNodeInput::new(key=2, data=make_tree_item("R2")),
      @virtual.TreeNodeInput::new(key=3, data=make_tree_item("R3")),
      @virtual.TreeNodeInput::new(key=4, data=make_tree_item("R4")),
    ],
    owner~,
    config=@virtual.VirtualTreeConfig::new(
      viewport_width=300.0,
      viewport_height=240.0,
      default_row_height=24.0,
      overscan=1,
    ),
    render_row=_ => (),
  ).unwrap()

  assert_eq(visible_keys_of(tree1), [1, 10, 2, 3, 4])
  assert_eq(
    tree1.insert_node(
      Some(1),
      1,
      @virtual.TreeNodeInput::new(key=11, data=make_tree_item("C11")),
    ),
    Ok(()),
  )
  assert_eq(visible_keys_of(tree1), [1, 10, 11, 2, 3, 4])
  // Subsequent collapse/expand of parent 1 must leave roots 2, 3, 4 untouched.
  assert_eq(tree1.collapse(1), Ok(true))
  assert_eq(visible_keys_of(tree1), [1, 2, 3, 4])
  assert_eq(tree1.expand(1), Ok(true))
  assert_eq(visible_keys_of(tree1), [1, 10, 11, 2, 3, 4])
  assert_eq(tree1.expand(10), Ok(true))
  assert_eq(visible_keys_of(tree1), [1, 10, 100, 101, 11, 2, 3, 4])
  // Appending after an expanded sibling 11 (leaf) and after expanded 10 works too.
  assert_eq(
    tree1.insert_node(
      Some(1),
      2,
      @virtual.TreeNodeInput::new(
        key=12,
        data=make_tree_item("C12"),
        expanded=true,
        children=[
          @virtual.TreeNodeInput::new(key=120, data=make_tree_item("G120")),
        ],
      ),
    ),
    Ok(()),
  )
  assert_eq(visible_keys_of(tree1), [1, 10, 100, 101, 11, 12, 120, 2, 3, 4])
  tree1.dispose()

  // Case 2: Multi-level nested expanded descendants inside collapsed sibling 10,
  // appending an expanded multi-node subtree 11 -> [110] followed by remove_subtree(1).
  let tree2 = @virtual.VirtualTree::try_new(
    rt,
    layout,
    scene,
    roots=[
      @virtual.TreeNodeInput::new(
        key=1,
        data=make_tree_item("R1"),
        expanded=true,
        children=[
          @virtual.TreeNodeInput::new(
            key=10,
            data=make_tree_item("C10"),
            expanded=false,
            children=[
              @virtual.TreeNodeInput::new(
                key=100,
                data=make_tree_item("G100"),
                expanded=true,
                children=[
                  @virtual.TreeNodeInput::new(
                    key=1000,
                    data=make_tree_item("GG1000"),
                  ),
                  @virtual.TreeNodeInput::new(
                    key=1001,
                    data=make_tree_item("GG1001"),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
      @virtual.TreeNodeInput::new(key=2, data=make_tree_item("R2")),
      @virtual.TreeNodeInput::new(key=3, data=make_tree_item("R3")),
      @virtual.TreeNodeInput::new(key=4, data=make_tree_item("R4")),
      @virtual.TreeNodeInput::new(key=5, data=make_tree_item("R5")),
    ],
    owner~,
    config=@virtual.VirtualTreeConfig::new(
      viewport_width=300.0,
      viewport_height=240.0,
      default_row_height=24.0,
      overscan=1,
    ),
    render_row=_ => (),
  ).unwrap()

  assert_eq(visible_keys_of(tree2), [1, 10, 2, 3, 4, 5])
  assert_eq(
    tree2.insert_node(
      Some(1),
      1,
      @virtual.TreeNodeInput::new(
        key=11,
        data=make_tree_item("C11"),
        expanded=true,
        children=[
          @virtual.TreeNodeInput::new(key=110, data=make_tree_item("G110")),
        ],
      ),
    ),
    Ok(()),
  )
  assert_eq(visible_keys_of(tree2), [1, 10, 11, 110, 2, 3, 4, 5])
  assert_eq(tree2.remove_subtree(1), Ok(7))
  assert_eq(visible_keys_of(tree2), [2, 3, 4, 5])

  owner.dispose()
  assert_all_clean(rt, layout, scene, router, measurer)
}

///|
test "DEF-03 regression: replace_roots notifies surviving rows once atomically and never double-notifies newly mounted rows" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let owner = rt.create_scope()

  let mount_counts : Map[Int32, Int32] = Map([])
  let data_logs : Map[Int32, Array[String]] = Map([])
  let combined_log_k1 : Array[(String, Int32, Int32, Bool, Bool)] = []

  let tree = @virtual.VirtualTree::try_new(
    rt,
    layout,
    scene,
    roots=[
      @virtual.TreeNodeInput::new(
        key=1,
        data=make_tree_item("Old-1"),
        expanded=true,
        children=[
          @virtual.TreeNodeInput::new(key=10, data=make_tree_item("Old-10")),
        ],
      ),
      @virtual.TreeNodeInput::new(key=3, data=make_tree_item("Removed-3")),
    ],
    owner~,
    config=@virtual.VirtualTreeConfig::new(
      viewport_width=300.0,
      viewport_height=240.0,
      default_row_height=24.0,
      overscan=1,
      indent_width=16.0,
    ),
    render_row=ctx => {
      let prev = mount_counts.get(ctx.key).unwrap_or(0)
      mount_counts.set(ctx.key, prev + 1)
      let log : Array[String] = match data_logs.get(ctx.key) {
        Some(existing) => existing
        None => {
          let fresh : Array[String] = []
          data_logs.set(ctx.key, fresh)
          fresh
        }
      }
      ignore(@delta.autorun(ctx.runtime, () => log.push(ctx.data.get().label)))
      if ctx.key == 1 {
        ignore(
          @delta.autorun(ctx.runtime, () => {
            combined_log_k1.push(
              (
                ctx.data.get().label,
                ctx.index.get(),
                ctx.depth.get(),
                ctx.expanded.get(),
                ctx.has_children.get(),
              ),
            )
          }),
        )
      }
    },
  ).unwrap()

  let row1_before = tree.mounted_row_info(1).unwrap()
  assert_eq(data_logs.get(1), Some(["Old-1"]))
  assert_eq(combined_log_k1, [("Old-1", 0, 0, true, true)])

  // Replace roots: key 2 is newly mounted; surviving key 1 moves to index=1, depth=1, leaf, collapsed.
  assert_eq(
    tree.replace_roots([
      @virtual.TreeNodeInput::new(
        key=2,
        data=make_tree_item("BrandNew-2"),
        expanded=true,
        children=[
          @virtual.TreeNodeInput::new(
            key=1,
            data=make_tree_item("Updated-1"),
            expanded=false,
          ),
        ],
      ),
    ]),
    Ok(()),
  )

  // Newly mounted row 2 must see ONLY its single initial mount read — never a duplicate write!
  assert_eq(mount_counts.get(2), Some(1))
  assert_eq(data_logs.get(2), Some(["BrandNew-2"]))

  // Surviving row 1 keeps exact scope/layout/scene and receives exactly one atomic combined update!
  let row1_after = tree.mounted_row_info(1).unwrap()
  assert_eq(row1_after.scope_id, row1_before.scope_id)
  assert_eq(row1_after.row_layout, row1_before.row_layout)
  assert_eq(row1_after.row_scene, row1_before.row_scene)
  assert_eq(mount_counts.get(1), Some(1))
  assert_eq(data_logs.get(1), Some(["Old-1", "Updated-1"]))
  assert_eq(combined_log_k1, [
    ("Old-1", 0, 0, true, true),
    ("Updated-1", 1, 1, false, false),
  ])
  assert_eq(tree.mounted_row_info(3), None)
  assert_eq(tree.mounted_row_info(10), None)

  ignore(tree.sync_layout(measurer))
  assert_eq(
    layout.committed_frame(row1_after.content_layout).unwrap().rect().x(),
    16.0,
  )

  owner.dispose()
  assert_all_clean(rt, layout, scene, router, measurer)
}

///|
test "REQ-06: VirtualTree preserves collapse/expand pins while pruning removed pins without ghost resurrection" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let owner = rt.create_scope()

  let roots : Array[@virtual.TreeNodeInput[TreeItem, Int32]] = [
    @virtual.TreeNodeInput::new(
      key=1,
      data=make_tree_item("Folder-1"),
      expanded=true,
      children=[
        @virtual.TreeNodeInput::new(key=10, data=make_tree_item("Child-10")),
        @virtual.TreeNodeInput::new(key=11, data=make_tree_item("Child-11")),
      ],
    ),
  ]
  for i = 0; i < 25; i = i + 1 {
    roots.push(
      @virtual.TreeNodeInput::new(
        key=100 + i,
        data=make_tree_item("R-\{100 + i}"),
      ),
    )
  }
  let tree = @virtual.VirtualTree::try_new(
    rt,
    layout,
    scene,
    roots~,
    owner~,
    config=@virtual.VirtualTreeConfig::new(
      viewport_width=240.0,
      viewport_height=96.0,
      default_row_height=24.0,
      overscan=1,
      indent_width=16.0,
    ),
    render_row=row_ctx => {
      let cell = row_ctx.layout.create_node(
        style=@layout.block_style()
          .with_height(@layout.px(24.0))
          .with_flex_shrink(0.0),
        owner=row_ctx.scope,
      )
      ignore(row_ctx.layout.append_child(row_ctx.content_layout, cell))
    },
  ).unwrap()
  ignore(tree.sync_layout(measurer))
  ignore(tree.set_scroll_y(400.0))
  ignore(tree.sync_layout(measurer))
  assert_eq(tree.mounted_row_info(1), None)

  // Pin 10 & 11; collapse Folder-1 unmounts them cleanly while tree still tracks their pins;
  // re-expand Folder-1 remounts both offscreen pinned children.
  assert_true(tree.pin_key(10))
  assert_true(tree.pin_key(11))
  assert_eq(tree.pinned_count(), 2)
  assert_eq(tree.collapse(1), Ok(true))
  assert_eq(tree.mounted_row_info(10), None)
  assert_eq(tree.mounted_row_info(11), None)
  assert_true(tree.is_pinned(10))
  assert_eq(tree.expand(1), Ok(true))
  assert_true(tree.mounted_row_info(10) is Some(_))
  assert_true(tree.mounted_row_info(11) is Some(_))

  // remove_subtree(10) prunes pin 10; re-inserting 10 offscreen must NOT resurrect pin!
  assert_eq(tree.remove_subtree(10), Ok(1))
  assert_false(tree.is_pinned(10))
  assert_true(tree.is_pinned(11))
  assert_eq(tree.pinned_count(), 1)
  assert_eq(
    tree.insert_node(
      Some(1),
      0,
      @virtual.TreeNodeInput::new(key=10, data=make_tree_item("Reborn-10")),
    ),
    Ok(()),
  )
  assert_false(tree.is_pinned(10))
  assert_eq(tree.mounted_row_info(10), None)

  // replace_roots dropping key 11 prunes pin 11; re-inserting 11 offscreen must NOT resurrect pin!
  let next_roots : Array[@virtual.TreeNodeInput[TreeItem, Int32]] = [
    @virtual.TreeNodeInput::new(
      key=1,
      data=make_tree_item("Folder-1"),
      expanded=true,
    ),
  ]
  for i = 0; i < 25; i = i + 1 {
    next_roots.push(
      @virtual.TreeNodeInput::new(
        key=100 + i,
        data=make_tree_item("R-\{100 + i}"),
      ),
    )
  }
  assert_eq(tree.replace_roots(next_roots), Ok(()))
  assert_false(tree.is_pinned(11))
  assert_eq(tree.pinned_count(), 0)
  assert_eq(
    tree.insert_node(
      Some(1),
      0,
      @virtual.TreeNodeInput::new(key=11, data=make_tree_item("Reborn-11")),
    ),
    Ok(()),
  )
  assert_false(tree.is_pinned(11))
  assert_eq(tree.mounted_row_info(11), None)

  owner.dispose()
  assert_all_clean(rt, layout, scene, router, measurer)
}

///|
test "DEF-01 regression (REQ-06): VirtualTree keeps offscreen pinned rows mounted across replace_roots and rt.batch transactions" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let owner = rt.create_scope()

  fn build_roots(
    folder_expanded : Bool,
  ) -> Array[@virtual.TreeNodeInput[TreeItem, Int32]] {
    let roots : Array[@virtual.TreeNodeInput[TreeItem, Int32]] = [
      @virtual.TreeNodeInput::new(
        key=1,
        data=make_tree_item("Folder-1"),
        expanded=folder_expanded,
        children=[
          @virtual.TreeNodeInput::new(key=10, data=make_tree_item("Child-10")),
          @virtual.TreeNodeInput::new(key=11, data=make_tree_item("Child-11")),
        ],
      ),
    ]
    for i = 0; i < 25; i = i + 1 {
      roots.push(
        @virtual.TreeNodeInput::new(
          key=100 + i,
          data=make_tree_item("R-\{100 + i}"),
        ),
      )
    }
    roots
  }

  // Start with Folder-1 collapsed so children 10 & 11 are not in visible_list,
  // and scroll to bottom so Folder-1 and its children are strictly offscreen.
  let tree = @virtual.VirtualTree::try_new(
    rt,
    layout,
    scene,
    roots=build_roots(false),
    owner~,
    config=@virtual.VirtualTreeConfig::new(
      viewport_width=240.0,
      viewport_height=96.0,
      default_row_height=24.0,
      overscan=1,
      indent_width=16.0,
    ),
    render_row=row_ctx => {
      let cell = row_ctx.layout.create_node(
        style=@layout.block_style()
          .with_height(@layout.px(24.0))
          .with_flex_shrink(0.0),
        owner=row_ctx.scope,
      )
      ignore(row_ctx.layout.append_child(row_ctx.content_layout, cell))
    },
  ).unwrap()
  ignore(tree.sync_layout(measurer))
  ignore(tree.set_scroll_y(480.0))
  ignore(tree.sync_layout(measurer))
  // Confirm Folder-1 is strictly offscreen throughout the test.
  assert_eq(tree.mounted_row_info(1), None)

  // CASE_A: Pin collapsed child 10, then replace_roots with Folder-1 expanded.
  assert_true(tree.pin_key(10))
  assert_true(tree.is_pinned(10))
  assert_eq(tree.mounted_row_info(10), None)
  assert_eq(tree.replace_roots(build_roots(true)), Ok(()))
  ignore(tree.sync_layout(measurer))
  assert_eq(tree.mounted_row_info(1), None)
  assert_true(tree.is_pinned(10))
  assert_true(tree.mounted_row_info(10) is Some(_))

  // CASE_B: Collapse Folder-1 (unmounts pinned child 10), then expand inside external rt.batch.
  assert_eq(tree.collapse(1), Ok(true))
  assert_eq(tree.mounted_row_info(10), None)
  assert_true(tree.is_pinned(10))
  rt.batch(() => ignore(tree.expand(1)))
  ignore(tree.sync_layout(measurer))
  assert_true(tree.is_pinned(10))
  assert_true(tree.mounted_row_info(10) is Some(_))

  // CASE_C: Collapse Folder-1, then expand_all inside external rt.batch.
  assert_eq(tree.collapse(1), Ok(true))
  assert_eq(tree.mounted_row_info(10), None)
  rt.batch(() => tree.expand_all())
  ignore(tree.sync_layout(measurer))
  assert_true(tree.is_pinned(10))
  assert_true(tree.mounted_row_info(10) is Some(_))

  // CASE_D: Inside external rt.batch, insert offscreen child 12 under expanded Folder-1 and immediately pin it.
  rt.batch(() => {
    ignore(
      tree.insert_node(
        Some(1),
        0,
        @virtual.TreeNodeInput::new(key=12, data=make_tree_item("Child-12")),
      ),
    )
    ignore(tree.pin_key(12))
  })
  ignore(tree.sync_layout(measurer))
  assert_true(tree.is_pinned(12))
  assert_true(tree.mounted_row_info(12) is Some(_))

  // CASE_E: Batched collapse + re-expand keeps pinned child 10 mounted.
  rt.batch(() => {
    ignore(tree.collapse(1))
    ignore(tree.expand(1))
  })
  ignore(tree.sync_layout(measurer))
  assert_true(tree.is_pinned(10))
  assert_true(tree.mounted_row_info(10) is Some(_))
  assert_true(tree.is_pinned(12))
  assert_true(tree.mounted_row_info(12) is Some(_))

  // CASE_F: Batched remove_subtree prunes dead pins cleanly and re-inserting offscreen does NOT resurrect pin.
  rt.batch(() => ignore(tree.remove_subtree(12)))
  assert_false(tree.is_pinned(12))
  assert_eq(tree.mounted_row_info(12), None)
  rt.batch(() => {
    ignore(
      tree.insert_node(
        Some(1),
        0,
        @virtual.TreeNodeInput::new(key=12, data=make_tree_item("Reborn-12")),
      ),
    )
  })
  assert_false(tree.is_pinned(12))
  assert_eq(tree.mounted_row_info(12), None)

  // Clean up pinned child 10 via replace_roots dropping it -> no ghost resurrection.
  let no_children : Array[@virtual.TreeNodeInput[TreeItem, Int32]] = [
    @virtual.TreeNodeInput::new(
      key=1,
      data=make_tree_item("Folder-1"),
      expanded=true,
    ),
  ]
  for i = 0; i < 25; i = i + 1 {
    no_children.push(
      @virtual.TreeNodeInput::new(
        key=100 + i,
        data=make_tree_item("R-\{100 + i}"),
      ),
    )
  }
  assert_eq(tree.replace_roots(no_children), Ok(()))
  assert_false(tree.is_pinned(10))
  assert_eq(tree.pinned_count(), 0)
  assert_eq(
    tree.insert_node(
      Some(1),
      0,
      @virtual.TreeNodeInput::new(key=10, data=make_tree_item("Reborn-10")),
    ),
    Ok(()),
  )
  assert_false(tree.is_pinned(10))
  assert_eq(tree.mounted_row_info(10), None)

  owner.dispose()
  assert_all_clean(rt, layout, scene, router, measurer)
}

///|
test "R-02 regression: TreeKeyProjection delegation preserves Option queries, root_keys, stats, deep iterative conversion, and disposed error parity" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let owner = rt.create_scope()

  let recorded_errors : Array[@virtual.VirtualTreeError[Int32]] = []
  let tree = @virtual.VirtualTree::try_new(
    rt,
    layout,
    scene,
    roots=[
      @virtual.TreeNodeInput::new(
        key=1,
        data=make_tree_item("R1"),
        expanded=false,
        children=[
          @virtual.TreeNodeInput::new(key=10, data=make_tree_item("Leaf-10")),
        ],
      ),
      @virtual.TreeNodeInput::new(key=2, data=make_tree_item("Leaf-2")),
    ],
    owner~,
    config=@virtual.VirtualTreeConfig::new(
      viewport_width=240.0,
      viewport_height=120.0,
      default_row_height=24.0,
    ),
    render_row=_ => (),
    on_error=Some(e => recorded_errors.push(e)),
  ).unwrap()

  // Option queries distinguish existing false/empty values from absent keys.
  assert_eq(tree.is_expanded(1), Some(false))
  assert_eq(tree.has_children(1), Some(true))
  assert_eq(tree.child_keys(1), Some([10]))
  assert_eq(tree.is_expanded(2), Some(false))
  assert_eq(tree.has_children(2), Some(false))
  assert_eq(tree.child_keys(2), Some([]))
  assert_eq(tree.is_expanded(999), None)
  assert_eq(tree.has_children(999), None)
  assert_eq(tree.child_keys(999), None)
  assert_eq(tree.node_depth(999), None)
  assert_true(tree.node_data(999) is None)
  assert_eq(tree.node_data(1).unwrap().label, "R1")

  // root_keys stays exact across root/child insert, remove, and replace_roots.
  assert_eq(tree.root_keys(), [1, 2])
  let rk_copy = tree.root_keys()
  rk_copy.push(9999)
  assert_eq(tree.root_keys(), [1, 2])
  assert_eq(
    tree.insert_node(
      None,
      1,
      @virtual.TreeNodeInput::new(key=15, data=make_tree_item("MidRoot")),
    ),
    Ok(()),
  )
  assert_eq(tree.root_keys(), [1, 15, 2])
  assert_eq(
    tree.insert_node(
      Some(1),
      0,
      @virtual.TreeNodeInput::new(key=11, data=make_tree_item("Child-11")),
    ),
    Ok(()),
  )
  assert_eq(tree.root_keys(), [1, 15, 2])
  assert_eq(tree.child_keys(1), Some([11, 10]))
  assert_eq(tree.remove_subtree(11), Ok(1))
  assert_eq(tree.root_keys(), [1, 15, 2])
  assert_eq(tree.remove_subtree(15), Ok(1))
  assert_eq(tree.root_keys(), [1, 2])

  // Stats parity across toggle, idempotent ops, expand_all, collapse_all, and errors.
  assert_eq(tree.toggle_expanded(1), Ok(true))
  assert_eq(tree.expand(1), Ok(false))
  assert_eq(tree.toggle_expanded(1), Ok(false))
  assert_eq(tree.collapse(1), Ok(false))
  assert_eq(tree.stats().expand_ops, 1)
  assert_eq(tree.stats().collapse_ops, 1)
  tree.expand_all()
  tree.expand_all() // already expanded still counts expand_all op
  tree.collapse_all()
  tree.collapse_all() // already collapsed still counts collapse_all op
  assert_eq(tree.stats().expand_ops, 3)
  assert_eq(tree.stats().collapse_ops, 3)

  // Deep 2,000-level chain converted iteratively without stack overflow.
  let mut deep = @virtual.TreeNodeInput::new(
    key=2000,
    data=make_tree_item("Deep-2000"),
  )
  for d = 1999; d >= 1; d = d - 1 {
    deep = @virtual.TreeNodeInput::new(
      key=d,
      data=make_tree_item("Deep-\{d}"),
      expanded=true,
      children=[deep],
    )
  }
  assert_eq(tree.replace_roots([deep]), Ok(()))
  assert_eq(tree.root_keys(), [1])
  assert_eq(tree.total_node_count(), 2000)
  assert_eq(tree.visible_count(), 2000)
  assert_eq(tree.node_depth(2000), Some(1999))

  // Missing-key error and post-dispose errors update rejected_ops and last_error.
  assert_eq(
    tree.toggle_expanded(99999),
    Err(@virtual.VirtualTreeError::NodeNotFound(99999)),
  )
  assert_eq(tree.stats().rejected_ops, 1)
  assert_eq(
    tree.last_error(),
    Some(@virtual.VirtualTreeError::NodeNotFound(99999)),
  )
  tree.dispose()
  assert_eq(tree.root_keys(), [])
  assert_eq(tree.expand(1), Err(@virtual.VirtualTreeError::ParentScopeDisposed))
  assert_eq(tree.stats().rejected_ops, 2)
  assert_eq(recorded_errors.length(), 1) // on_error cleared on dispose

  owner.dispose()
  assert_all_clean(rt, layout, scene, router, measurer)
}


///|
test "M-03.1 E-01 VirtualTree::scroll_index_into_view: visible_count bounds across expand/collapse, variable heights, oversized row, zero jitter, and disposed safety" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let owner = rt.create_scope()

  let roots : Array[@virtual.TreeNodeInput[TreeItem, Int32]] = [
    @virtual.TreeNodeInput::new(
      key=1,
      data=make_tree_item("Folder-A", height=25.0),
      expanded=false,
      children=[
        @virtual.TreeNodeInput::new(
          key=10,
          data=make_tree_item("Child-10", height=35.0),
        ),
        @virtual.TreeNodeInput::new(
          key=11,
          data=make_tree_item("Child-11-Tall", height=130.0),
        ),
        @virtual.TreeNodeInput::new(
          key=12,
          data=make_tree_item("Child-12", height=30.0),
        ),
      ],
    ),
    @virtual.TreeNodeInput::new(
      key=2,
      data=make_tree_item("Root-2", height=25.0),
    ),
    @virtual.TreeNodeInput::new(
      key=3,
      data=make_tree_item("Root-3", height=25.0),
    ),
    @virtual.TreeNodeInput::new(
      key=4,
      data=make_tree_item("Root-4", height=25.0),
    ),
    @virtual.TreeNodeInput::new(
      key=5,
      data=make_tree_item("Root-5", height=40.0),
    ),
  ]

  // Viewport height = 100.
  let tree = @virtual.VirtualTree::try_new(
    rt,
    layout,
    scene,
    roots~,
    owner~,
    config=@virtual.VirtualTreeConfig::new(
      viewport_width=240.0,
      viewport_height=100.0,
      default_row_height=25.0,
      overscan=1,
      indent_width=16.0,
    ),
    estimate_height=Some((item, _depth) => item.height),
    render_row=_ => (),
  ).unwrap()

  // Collapsed: visible_count = 5 (keys 1,2,3,4,5), total_node_count = 8.
  assert_eq(tree.total_node_count(), 8)
  assert_eq(tree.visible_count(), 5)
  // Index 5..7 are out of bounds of visible_count even though total_node_count == 8.
  assert_false(tree.scroll_index_into_view(-1))
  assert_false(tree.scroll_index_into_view(5))
  assert_false(tree.scroll_index_into_view(7))
  assert_eq(tree.scroll_y(), 0.0)

  // Rows 0..3 ([0, 100)) are fully visible -> zero jitter.
  assert_true(tree.scroll_index_into_view(0))
  assert_true(tree.scroll_index_into_view(3))
  assert_eq(tree.scroll_y(), 0.0)

  // Row 4 (key 5, [100, 140)) below viewport -> aligns bottom to 40.
  assert_true(tree.scroll_index_into_view(4))
  assert_eq(tree.scroll_y(), 40.0)

  // Expand Folder-A -> visible_count becomes 8:
  // 0: key 1  [0, 25)     h=25
  // 1: key 10 [25, 60)    h=35
  // 2: key 11 [60, 190)   h=130 (oversized > 100)
  // 3: key 12 [190, 220)  h=30
  // 4: key 2  [220, 245)  h=25
  // 5: key 3  [245, 270)  h=25
  // 6: key 4  [270, 295)  h=25
  // 7: key 5  [295, 335)  h=40
  assert_eq(tree.expand(1), Ok(true))
  assert_eq(tree.visible_count(), 8)
  let idx_c11 = tree.visible_index_of(11).unwrap()
  let idx_c12 = tree.visible_index_of(12).unwrap()
  let idx_r5 = tree.visible_index_of(5).unwrap()
  assert_eq(idx_c11, 2)
  assert_eq(idx_c12, 3)
  assert_eq(idx_r5, 7)

  // Scroll to oversized child 11 -> top-aligned at 60.
  assert_true(tree.scroll_index_into_view(idx_c11))
  assert_eq(tree.scroll_y(), 60.0)

  // Scroll to bottom-most key 5 ([295, 335)) -> bottom-aligned at 235.
  assert_true(tree.scroll_index_into_view(idx_r5))
  assert_eq(tree.scroll_y(), 235.0)
  assert_true(tree.mounted_row_info(5) is Some(_))

  // Scroll back up to child 12 ([190, 220)) -> top-aligned at 190.
  assert_true(tree.scroll_index_into_view(idx_c12))
  assert_eq(tree.scroll_y(), 190.0)
  // Zero jitter when already visible.
  assert_true(tree.scroll_index_into_view(idx_c12))
  assert_eq(tree.scroll_y(), 190.0)

  // Update height dynamically via FenwickHeights and scroll to key 5 again.
  assert_true(tree.update_row_height(0, 45.0)) // +20 -> key 5 is [315, 355)
  assert_true(tree.scroll_index_into_view(idx_r5))
  assert_eq(tree.scroll_y(), 255.0)

  // Collapse Folder-A -> visible_count shrinks back to 5; old index 7 is now out of bounds!
  assert_eq(tree.collapse(1), Ok(true))
  assert_eq(tree.visible_count(), 5)
  let scroll_after_collapse = tree.scroll_y()
  assert_false(tree.scroll_index_into_view(7))
  assert_false(tree.scroll_index_into_view(5))
  assert_eq(tree.scroll_y(), scroll_after_collapse)

  // Zero viewport height returns false safely.
  tree.set_viewport_size(240.0, 0.0)
  assert_false(tree.scroll_index_into_view(0))
  assert_eq(tree.scroll_y(), scroll_after_collapse)

  // Disposed tree returns false safely.
  tree.dispose()
  assert_false(tree.scroll_index_into_view(0))

  owner.dispose()
  assert_all_clean(rt, layout, scene, router, measurer)
}
