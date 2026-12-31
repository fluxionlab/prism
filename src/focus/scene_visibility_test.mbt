///|
test "FocusManager with SceneGraph: all 5 visibility checks respect SceneGraph::is_effectively_visible and reconcile_focus" {
  let rt = @delta.Runtime::new()
  let scene = @locus.scene_graph(rt)
  let fm = @focus.FocusManager::new(rt, scene~)
  let scope = rt.create_scope()

  let group_scene = scene.create_node(
    rect=@locus.Rect::new(0.0, 0.0, 200.0, 100.0),
    scope~,
  )
  let child_a_scene = scene.create_node(
    rect=@locus.Rect::new(0.0, 0.0, 80.0, 40.0),
    scope~,
  )
  let child_b_scene = scene.create_node(
    rect=@locus.Rect::new(90.0, 0.0, 80.0, 40.0),
    scope~,
  )
  let sibling_scene = scene.create_node(
    rect=@locus.Rect::new(0.0, 110.0, 80.0, 40.0),
    scope~,
  )
  ignore(scene.append_child(scene.root(), group_scene))
  ignore(scene.append_child(group_scene, child_a_scene))
  ignore(scene.append_child(group_scene, child_b_scene))
  ignore(scene.append_child(scene.root(), sibling_scene))

  let group = fm.register_node(
    focusable=false,
    scene_node=group_scene,
    scope~,
  )
  let item_a = fm.register_node(
    parent=group,
    focusable=true,
    scene_node=child_a_scene,
    scope~,
  )
  let item_b = fm.register_node(
    parent=group,
    focusable=true,
    scene_node=child_b_scene,
    scope~,
  )
  let sibling = fm.register_node(
    focusable=true,
    scene_node=sibling_scene,
    scope~,
  )
  let unbound = fm.register_node(focusable=true, scope~)

  let roving = fm.create_roving_group(
    @focus.RovingOrientation::Horizontal,
    scope~,
  )
  ignore(fm.add_roving_item(roving, item_a))
  ignore(fm.add_roving_item(roving, sibling))

  let blur_count : Ref[Int32] = Ref(0)
  ignore(
    fm.on_node_focus(
      item_a,
      kind => if kind == @focus.FocusChangeKind::Blur {
        blur_count.val = blur_count.val + 1
      },
      scope~,
    ),
  )

  // All nodes visible initially.
  assert_true(fm.focus(item_a))
  assert_eq(fm.focused(), Some(item_a))
  assert_eq(fm.roving_active_item(roving), Some(item_a))
  assert_eq(fm.focus_ring(), [item_a, item_b, unbound])

  // Hide parent scene node WITHOUT calling fm.set_visible or scene.flush():
  // is_effectively_enabled_and_visible + collect_dfs_ring must react immediately
  // (sibling is still tab_index=-1 in the roving group until reconcile_focus shifts active_item).
  assert_true(scene.set_visible(group_scene, false))
  assert_false(fm.is_intrinsically_focusable(item_a))
  assert_false(fm.is_effectively_focusable(item_a))
  assert_false(fm.focus(item_b))
  assert_eq(fm.focus_ring(), [unbound])

  // reconcile_focus clears stale focus from hidden item_a, emits Blur, shifts roving active item to sibling,
  // and promotes sibling into the Tab focus ring.
  fm.reconcile_focus()
  assert_eq(fm.focused(), None)
  assert_eq(blur_count.val, 1)
  assert_eq(fm.roving_active_item(roving), Some(sibling))
  assert_eq(fm.focus_ring(), [sibling, unbound])

  // Show group_scene again -> item_a and item_b become focusable and re-enter ring.
  assert_true(scene.set_visible(group_scene, true))
  assert_true(fm.is_effectively_focusable(item_a))
  assert_true(fm.focus(item_a))
  assert_eq(fm.focused(), Some(item_a))

  // Deferred slot fallback (first_effectively_focusable_descendant / in_subtree):
  // hide child_a_scene, remove a temporary focused child inside slot -> fallback must skip item_a and pick item_b.
  let temp_scope = rt.try_create_child_scope(owner=scope).unwrap()
  let temp_scene = scene.create_node(
    rect=@locus.Rect::new(0.0, 50.0, 40.0, 20.0),
    scope=temp_scope,
  )
  ignore(scene.append_child(group_scene, temp_scene))
  let temp_focus = fm.register_node(
    parent=group,
    focusable=true,
    scene_node=temp_scene,
    scope=temp_scope,
  )
  assert_true(fm.focus(temp_focus))
  assert_true(scene.set_visible(child_a_scene, false))
  fm.with_deferred_focus_fallback(slot_root=group, () => {
    temp_scope.dispose()
  })
  assert_eq(fm.focused(), Some(item_b))

  // FocusTrap restore neighbor fallback (first_focusable_in_subtree):
  // hide item_b's scene before unregistering temp trap trigger so restore skips hidden item_a & item_b and lands on sibling.
  let trap_scope = rt.try_create_child_scope(owner=scope).unwrap()
  let trap_box = fm.register_node(focusable=true, scope=trap_scope)
  let _trap_id = fm.push_trap(
    trap_box,
    initial_focus=trap_box,
    restore_on_pop=true,
    scope=trap_scope,
  )
  assert_eq(fm.focused(), Some(trap_box))
  assert_true(scene.set_visible(child_b_scene, false))
  trap_scope.dispose()
  assert_eq(fm.focused(), Some(sibling))

  scope.dispose()
  fm.dispose()
  scene.dispose()
  assert_true(fm.diagnostics().is_clean())
  assert_true(scene.diagnostics().is_strictly_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "FocusManager without SceneGraph preserves legacy entry.visible-only behavior" {
  let rt = @delta.Runtime::new()
  let fm = @focus.FocusManager::new(rt)
  let scope = rt.create_scope()
  let detached_scene_id = @locus.SceneNodeId::from_u64((1UL << 32) | 99UL)
  let n = fm.register_node(
    focusable=true,
    scene_node=detached_scene_id,
    scope~,
  )
  assert_true(fm.focus(n))
  assert_eq(fm.focused(), Some(n))
  fm.reconcile_focus()
  assert_eq(fm.focused(), Some(n))
  scope.dispose()
  fm.dispose()
  assert_true(fm.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}
