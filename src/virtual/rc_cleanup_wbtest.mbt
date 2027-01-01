///|
test "wb rc-cleanup: VirtualList and VirtualTree clear all closure slots on OwnerScope::dispose" {
  let rt = @delta.Runtime::new()
  let root_scope = rt.create_scope()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.SceneGraph::new(rt)

  let items = root_scope.with_scope(() => @delta.rx_list(rt, [1, 2, 3]))
  let vlist = VirtualList::try_new(
    rt,
    layout,
    scene,
    items,
    owner=root_scope,
    config=VirtualListConfig::new(viewport_width=320.0, viewport_height=160.0),
    key_of=x => x,
    render_row=_row => (),
    estimate_height=Some(_x => 24.0),
    on_error=Some(_err => ()),
  ).unwrap()
  let size_atom = root_scope.with_scope(() => @delta.atom(rt, (320.0, 160.0)))
  vlist.bind_viewport_size(() => size_atom.get())
  assert_true(vlist.scroll_index_into_view(1))

  let vtable = VirtualTable::try_new(
    rt,
    layout,
    scene,
    items,
    columns=[TableColumn::new(id="c0", width=160.0)],
    owner=root_scope,
    config=VirtualTableConfig::new(
      viewport_width=320.0,
      viewport_height=160.0,
      header_height=28.0,
    ),
    key_of=x => x,
    render_cell=_cell => (),
  ).unwrap()
  vtable.bind_viewport_size(() => size_atom.get())

  let vtree = VirtualTree::try_new(
    rt,
    layout,
    scene,
    roots=[
      TreeNodeInput::new(key=1, data="root", children=[
        TreeNodeInput::new(key=2, data="leaf"),
      ]),
    ],
    owner=root_scope,
    config=VirtualTreeConfig::new(viewport_width=320.0, viewport_height=160.0),
    render_row=_row => (),
    estimate_height=Some((_v, _d) => 24.0),
    on_error=Some(_err => ()),
  ).unwrap()
  vtree.bind_viewport_size(() => size_atom.get())

  // Before disposal: closure slots, viewport_size_effect, and pending_scroll_into_view_key are populated.
  assert_true(vtree.pin_key(2))
  assert_eq(vtree.inner_list.pinned_keys.length(), 0)
  assert_true(vtree.inner_list.external_pinned_keys is Some(_))
  assert_true(vlist.key_of is Some(_))
  assert_true(vlist.estimate_height is Some(_))
  assert_true(vlist.render_row is Some(_))
  assert_true(vlist.on_error is Some(_))
  assert_true(vlist.viewport_size_effect is Some(_))
  assert_true(vlist.pending_scroll_into_view_key is Some(_))
  assert_true(vtable.viewport_size_effect is Some(_))
  assert_true(vtree.inner_list.viewport_size_effect is Some(_))
  assert_true(vtree.estimate_height is Some(_))
  assert_true(vtree.on_error is Some(_))
  assert_true(vtree.collapse_all_fn is Some(_))

  // Disposing owner scope clears every closure slot, viewport_size_effect, pending key, and external pin reference.
  root_scope.dispose()

  assert_true(vlist.key_of is None)
  assert_true(vlist.estimate_height is None)
  assert_true(vlist.render_row is None)
  assert_true(vlist.on_error is None)
  assert_true(vlist.viewport_size_effect is None)
  assert_true(vlist.pending_scroll_into_view_key is None)
  assert_true(vtable.viewport_size_effect is None)
  assert_true(vtree.inner_list.viewport_size_effect is None)
  assert_true(vtree.estimate_height is None)
  assert_true(vtree.on_error is None)
  assert_true(vtree.collapse_all_fn is None)
  assert_true(vtree.projection.diagnostics().is_clean())
  assert_true(vtree.inner_list.external_pinned_keys is None)
  assert_eq(vtree.inner_list.pinned_keys.length(), 0)
  assert_eq(vtree.tree_pinned_keys.length(), 0)
  assert_eq(vtable.header_cell_layouts.capacity(), 0)
  assert_eq(vtable.header_cell_scenes.capacity(), 0)
  assert_eq(vtable.column_width_atoms.capacity(), 0)
  assert_eq(vtable.columns.capacity(), 0)

  scene.dispose()
  assert_true(layout.diagnostics().is_clean())
  assert_true(scene.diagnostics().is_strictly_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "wb array-retention: array_remove_first scrubs tail and shrinks sparse/empty arrays" {
  let arr : Array[String] = []
  for i = 0; i < 32; i = i + 1 {
    arr.push("k-" + i.to_string())
  }
  assert_true(arr.capacity() >= 32)
  for i = 0; i < 26; i = i + 1 {
    assert_true(array_remove_first(arr, "k-" + i.to_string()))
  }
  assert_eq(arr.length(), 6)
  assert_true(arr.capacity() < 32)
  assert_eq(arr[0], "k-26")
  assert_eq(arr[5], "k-31")
  for i = 26; i < 32; i = i + 1 {
    assert_true(array_remove_first(arr, "k-" + i.to_string()))
  }
  assert_eq(arr.length(), 0)
  assert_eq(arr.capacity(), 0)
  assert_false(array_remove_first(arr, "missing"))
}
