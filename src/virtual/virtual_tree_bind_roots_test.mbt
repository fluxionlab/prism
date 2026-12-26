///|
fn bind_visible_keys(
  tree : @virtual.VirtualTree[String, String],
) -> Array[String] {
  let n = tree.visible_count()
  let out : Array[String] = Array(capacity=n)
  for i = 0; i < n; i = i + 1 {
    out.push(tree.visible_key_at(i).unwrap())
  }
  out
}

///|
test "REQ-02: VirtualTree::bind_roots preserves three-category expanded state and surviving scopes" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let owner = rt.create_scope()
  let sched = @delta.QueueScheduler::new()

  let initial_roots : Array[@virtual.TreeNodeInput[String, String]] = [
    @virtual.TreeNodeInput::new(
      key="a",
      data="A-v1",
      expanded=false,
      children=[@virtual.TreeNodeInput::new(key="a1", data="A1-v1")],
    ),
    @virtual.TreeNodeInput::new(
      key="b",
      data="B-v1",
      expanded=true,
      children=[@virtual.TreeNodeInput::new(key="b1", data="B1-v1")],
    ),
    @virtual.TreeNodeInput::new(
      key="old",
      data="Old-v1",
      expanded=true,
      children=[@virtual.TreeNodeInput::new(key="old1", data="Old1-v1")],
    ),
  ]

  let roots_atom : @delta.Atom[Array[@virtual.TreeNodeInput[String, String]]] = @delta.atom_with_eq(
    rt,
    initial_roots,
    (_, _) => false,
  )
  let get_roots_calls : Ref[Int32] = Ref(0)
  let mount_counts : Map[String, Int32] = Map([])

  let tree = @virtual.VirtualTree::try_new(
    rt,
    layout,
    scene,
    roots=[],
    owner~,
    config=@virtual.VirtualTreeConfig::new(
      viewport_width=320.0,
      viewport_height=240.0,
      default_row_height=24.0,
    ),
    render_row=row => {
      let prev = match mount_counts.get(row.key) {
        Some(c) => c
        None => 0
      }
      mount_counts.set(row.key, prev + 1)
    },
  ).unwrap()

  // Initial binding on an empty tree must respect input `expanded` flags.
  tree.bind_roots(
    () => {
      get_roots_calls.val = get_roots_calls.val + 1
      roots_atom.get()
    },
    scheduler=sched,
  )
  assert_eq(get_roots_calls.val, 1)
  assert_eq(bind_visible_keys(tree), ["a", "b", "b1", "old", "old1"])
  assert_eq(tree.is_expanded("a"), Some(false))
  assert_eq(tree.is_expanded("b"), Some(true))
  assert_eq(tree.is_expanded("old"), Some(true))

  let scope_a_before = tree.mounted_row_info("a").unwrap().scope_id
  let scope_b_before = tree.mounted_row_info("b").unwrap().scope_id

  // User interactively expands "a" and collapses "b".
  // This must NOT re-trigger `get_roots` (untracked projection update).
  assert_eq(tree.expand("a"), Ok(true))
  assert_eq(tree.collapse("b"), Ok(true))
  sched.flush()
  assert_eq(get_roots_calls.val, 1)
  assert_eq(bind_visible_keys(tree), ["a", "a1", "b", "old", "old1"])

  // Reactive root snapshot arrives:
  // - "a" passes expanded=false in new input -> must remain true (existing expanded)
  // - "b" passes expanded=true in new input -> must remain false (existing collapsed)
  // - "c" is new with expanded=true -> must use input true
  // - "d" is new with expanded=false -> must use input false
  // - "old" is removed -> must be cleaned up
  let next_roots : Array[@virtual.TreeNodeInput[String, String]] = [
    @virtual.TreeNodeInput::new(
      key="a",
      data="A-v2",
      expanded=false,
      children=[
        @virtual.TreeNodeInput::new(key="a1", data="A1-v2"),
        @virtual.TreeNodeInput::new(key="a2", data="A2-v2"),
      ],
    ),
    @virtual.TreeNodeInput::new(
      key="b",
      data="B-v2",
      expanded=true,
      children=[@virtual.TreeNodeInput::new(key="b1", data="B1-v2")],
    ),
    @virtual.TreeNodeInput::new(
      key="c",
      data="C-v2",
      expanded=true,
      children=[@virtual.TreeNodeInput::new(key="c1", data="C1-v2")],
    ),
    @virtual.TreeNodeInput::new(
      key="d",
      data="D-v2",
      expanded=false,
      children=[@virtual.TreeNodeInput::new(key="d1", data="D1-v2")],
    ),
  ]
  roots_atom.set(next_roots)
  sched.flush()

  assert_eq(get_roots_calls.val, 2)
  assert_eq(bind_visible_keys(tree), ["a", "a1", "a2", "b", "c", "c1", "d"])
  assert_eq(tree.is_expanded("a"), Some(true))
  assert_eq(tree.is_expanded("b"), Some(false))
  assert_eq(tree.is_expanded("c"), Some(true))
  assert_eq(tree.is_expanded("d"), Some(false))
  assert_false(tree.contains_key("old"))
  assert_eq(tree.node_data("a"), Some("A-v2"))
  assert_eq(tree.node_data("b"), Some("B-v2"))

  // Surviving scopes for "a" and "b" must remain intact (not remounted).
  assert_eq(tree.mounted_row_info("a").unwrap().scope_id, scope_a_before)
  assert_eq(tree.mounted_row_info("b").unwrap().scope_id, scope_b_before)
  assert_eq(mount_counts.get("a"), Some(1))
  assert_eq(mount_counts.get("b"), Some(1))

  // Re-introducing previously removed key "old" with expanded=false treats it as new.
  roots_atom.set([
    @virtual.TreeNodeInput::new(
      key="old",
      data="Old-reborn",
      expanded=false,
      children=[@virtual.TreeNodeInput::new(key="old1", data="Old1-reborn")],
    ),
  ])
  sched.flush()
  assert_eq(tree.is_expanded("old"), Some(false))
  assert_eq(bind_visible_keys(tree), ["old"])

  // Imperative replace_roots retains its authoritative override semantics.
  assert_eq(
    tree.replace_roots([
      @virtual.TreeNodeInput::new(
        key="old",
        data="Old-imperative",
        expanded=true,
        children=[@virtual.TreeNodeInput::new(key="old1", data="Old1-imp")],
      ),
    ]),
    Ok(()),
  )
  assert_eq(tree.is_expanded("old"), Some(true))
  assert_eq(bind_visible_keys(tree), ["old", "old1"])

  // Rebinding bind_roots disposes the previous binding cleanly.
  let second_atom : @delta.Atom[Array[@virtual.TreeNodeInput[String, String]]] = @delta.atom_with_eq(
    rt,
    [
      @virtual.TreeNodeInput::new(
        key="old",
        data="Old-from-second",
        expanded=false,
        children=[@virtual.TreeNodeInput::new(key="old1", data="Old1-second")],
      ),
    ],
    (_, _) => false,
  )
  tree.bind_roots(() => second_atom.get(), scheduler=sched)
  // "old" was expanded in projection -> kept true even though second_atom says false.
  assert_eq(tree.is_expanded("old"), Some(true))
  assert_eq(tree.node_data("old"), Some("Old-from-second"))

  // Updating old roots_atom must have zero effect after rebind.
  roots_atom.set([@virtual.TreeNodeInput::new(key="stale", data="Stale")])
  sched.flush()
  assert_false(tree.contains_key("stale"))
  assert_eq(tree.node_data("old"), Some("Old-from-second"))

  // Dispose and verify strict cleanliness.
  tree.dispose()
  second_atom.set([@virtual.TreeNodeInput::new(key="after", data="After")])
  sched.flush()
  owner.dispose()
  scene.dispose()
  assert_true(layout.diagnostics().is_clean())
  assert_true(scene.diagnostics().is_strictly_clean())
}

///|
test "REQ-02: VirtualTree::bind_roots preserves deep nested three-category expanded state" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let owner = rt.create_scope()
  let sched = @delta.QueueScheduler::new()

  let roots_atom : @delta.Atom[Array[@virtual.TreeNodeInput[String, String]]] = @delta.atom_with_eq(
    rt,
    [
      @virtual.TreeNodeInput::new(
        key="r",
        data="Root",
        expanded=true,
        children=[
          @virtual.TreeNodeInput::new(
            key="b1",
            data="Branch-1",
            expanded=false,
            children=[@virtual.TreeNodeInput::new(key="l1", data="Leaf-1")],
          ),
          @virtual.TreeNodeInput::new(
            key="b2",
            data="Branch-2",
            expanded=true,
            children=[@virtual.TreeNodeInput::new(key="l2", data="Leaf-2")],
          ),
        ],
      ),
    ],
    (_, _) => false,
  )

  let tree = @virtual.VirtualTree::try_new(
    rt,
    layout,
    scene,
    roots=[],
    owner~,
    config=@virtual.VirtualTreeConfig::new(
      viewport_width=300.0,
      viewport_height=240.0,
    ),
    render_row=_row => (),
  ).unwrap()

  tree.bind_roots(() => roots_atom.get(), scheduler=sched)
  assert_eq(bind_visible_keys(tree), ["r", "b1", "b2", "l2"])

  // Flip deep children: expand b1, collapse b2.
  assert_eq(tree.expand("b1"), Ok(true))
  assert_eq(tree.collapse("b2"), Ok(true))
  assert_eq(bind_visible_keys(tree), ["r", "b1", "l1", "b2"])

  // Update snapshot with opposite default flags + a new nested branch b3(expanded=true).
  roots_atom.set([
    @virtual.TreeNodeInput::new(
      key="r",
      data="Root-v2",
      expanded=false,
      children=[
        @virtual.TreeNodeInput::new(
          key="b1",
          data="Branch-1-v2",
          expanded=false,
          children=[@virtual.TreeNodeInput::new(key="l1", data="Leaf-1-v2")],
        ),
        @virtual.TreeNodeInput::new(
          key="b2",
          data="Branch-2-v2",
          expanded=true,
          children=[@virtual.TreeNodeInput::new(key="l2", data="Leaf-2-v2")],
        ),
        @virtual.TreeNodeInput::new(
          key="b3",
          data="Branch-3-new",
          expanded=true,
          children=[@virtual.TreeNodeInput::new(key="l3", data="Leaf-3-new")],
        ),
      ],
    ),
  ])
  sched.flush()

  assert_eq(tree.is_expanded("r"), Some(true))
  assert_eq(tree.is_expanded("b1"), Some(true))
  assert_eq(tree.is_expanded("b2"), Some(false))
  assert_eq(tree.is_expanded("b3"), Some(true))
  assert_eq(bind_visible_keys(tree), ["r", "b1", "l1", "b2", "b3", "l3"])

  tree.dispose()
  owner.dispose()
  scene.dispose()
  assert_true(layout.diagnostics().is_clean())
  assert_true(scene.diagnostics().is_strictly_clean())
}
