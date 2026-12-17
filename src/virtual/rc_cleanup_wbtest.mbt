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

  // Before disposal: closure slots are populated, and VirtualTree pins share
  // single-authority external_pinned_keys without leaving dead keys in inner_list.
  assert_true(vtree.pin_key(2))
  assert_eq(vtree.inner_list.pinned_keys.length(), 0)
  assert_true(vtree.inner_list.external_pinned_keys is Some(_))
  assert_true(vlist.key_of is Some(_))
  assert_true(vlist.estimate_height is Some(_))
  assert_true(vlist.render_row is Some(_))
  assert_true(vlist.on_error is Some(_))
  assert_true(vtree.estimate_height is Some(_))
  assert_true(vtree.on_error is Some(_))
  assert_true(vtree.collapse_all_fn is Some(_))

  // Disposing owner scope clears every closure slot and external pin reference on both VirtualList and VirtualTree.
  root_scope.dispose()

  assert_true(vlist.key_of is None)
  assert_true(vlist.estimate_height is None)
  assert_true(vlist.render_row is None)
  assert_true(vlist.on_error is None)
  assert_true(vtree.estimate_height is None)
  assert_true(vtree.on_error is None)
  assert_true(vtree.collapse_all_fn is None)
  assert_true(vtree.projection.diagnostics().is_clean())
  assert_true(vtree.inner_list.external_pinned_keys is None)
  assert_eq(vtree.inner_list.pinned_keys.length(), 0)
  assert_eq(vtree.tree_pinned_keys.length(), 0)

  scene.dispose()
  assert_true(layout.diagnostics().is_clean())
  assert_true(scene.diagnostics().is_strictly_clean())
  assert_true(rt.diagnostics().is_clean())
}
