///|
test "wb array-retention: FocusManager blur callbacks, dispose arrays, and SlotPool shrink_to_fit" {
  let rt = @delta.Runtime::new()
  let fm = FocusManager::new(rt)
  let root_scope = rt.create_scope()
  let n1_scope = rt.try_create_child_scope(owner=root_scope).unwrap()
  let n2_scope = rt.try_create_child_scope(owner=root_scope).unwrap()

  let n1 = fm.register_node(scope=n1_scope)
  let n2 = fm.register_node(scope=n2_scope)
  let n3 = fm.register_node(scope=root_scope)
  let blur_count : Ref[Int32] = Ref(0)
  ignore(
    fm.on_node_focus(
      n1,
      kind => if kind == FocusChangeKind::Blur { blur_count.val += 1 },
      scope=root_scope,
    ),
  )
  ignore(
    fm.on_node_focus(
      n2,
      kind => if kind == FocusChangeKind::Blur { blur_count.val += 1 },
      scope=root_scope,
    ),
  )
  ignore(fm.on_focus_change(_ => (), scope=root_scope))

  // Deferred removal settles pending_removal_blur_callbacks and shrinks capacity to 0.
  assert_true(fm.focus(n1))
  let mut queued_len_1 = 0
  fm.with_deferred_focus_fallback(() => {
    n1_scope.dispose()
    queued_len_1 = fm.pending_removal_blur_callbacks.length()
  })
  assert_true(queued_len_1 > 0)
  assert_eq(fm.pending_removal_blur_callbacks.length(), 0)
  assert_eq(fm.pending_removal_blur_callbacks.capacity(), 0)
  assert_eq(blur_count.val, 1)

  // Programmatic focus during deferred removal also clears & shrinks pending_removal_blur_callbacks.
  assert_true(fm.focus(n2))
  let mut queued_len_2 = 0
  let mut focused_n3 = false
  let mut mid_len = -1
  let mut mid_cap = -1
  fm.with_deferred_focus_fallback(() => {
    n2_scope.dispose()
    queued_len_2 = fm.pending_removal_blur_callbacks.length()
    focused_n3 = fm.focus(n3)
    mid_len = fm.pending_removal_blur_callbacks.length()
    mid_cap = fm.pending_removal_blur_callbacks.capacity()
  })
  assert_true(queued_len_2 > 0)
  assert_true(focused_n3)
  assert_eq(mid_len, 0)
  assert_eq(mid_cap, 0)
  assert_eq(blur_count.val, 2)

  // Dispose shrinks all FocusManager arrays and SlotPool backing arrays while keeping ABA safety.
  ignore(fm.push_trap(n3, scope=root_scope))
  let old_n3 = n3
  fm.dispose()
  assert_eq(fm.root_children.length(), 0)
  assert_eq(fm.root_children.capacity(), 0)
  assert_eq(fm.trap_stack.length(), 0)
  assert_eq(fm.trap_stack.capacity(), 0)
  assert_eq(fm.global_focus_listeners.length(), 0)
  assert_eq(fm.global_focus_listeners.capacity(), 0)
  assert_eq(fm.pending_removal_blur_callbacks.length(), 0)
  assert_eq(fm.pending_removal_blur_callbacks.capacity(), 0)
  assert_eq(fm.deferred_slot_roots.length(), 0)
  assert_eq(fm.deferred_slot_roots.capacity(), 0)
  assert_eq(fm.nodes.slots.length(), 0)
  assert_eq(fm.nodes.slots.capacity(), 0)
  assert_eq(fm.nodes.free_list.length(), 0)
  assert_eq(fm.nodes.free_list.capacity(), 0)
  assert_false(fm.is_alive(old_n3))

  // SlotPool::clear advances base_gen so even hypothetical post-clear reuse rejects old handles.
  let pool : SlotPool[Int32] = SlotPool::new()
  let (idx1, gen1) = pool.alloc(42)
  assert_eq(pool.get(idx1, gen1), Some(42))
  ignore(pool.clear())
  assert_eq(pool.slots.length(), 0)
  assert_eq(pool.slots.capacity(), 0)
  assert_eq(pool.free_list.length(), 0)
  assert_eq(pool.free_list.capacity(), 0)
  let (idx2, gen2) = pool.alloc(99)
  assert_eq(idx2, 0)
  assert_true(gen2 != gen1)
  assert_eq(pool.get(idx1, gen1), None)
  assert_eq(pool.get(idx2, gen2), Some(99))

  root_scope.dispose()
  assert_true(fm.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "wb array-retention: ListBindingState shrinks keys on Splice/SetAt/ReplaceAll/Clear/dispose" {
  let rt = @delta.Runtime::new()
  let fm = FocusManager::new(rt)
  let scope = rt.create_scope()
  let init_keys : Array[String] = []
  for i = 0; i < 32; i = i + 1 {
    init_keys.push("item-" + i.to_string())
  }
  let rx = scope.with_scope(() => @delta.rx_list(rt, init_keys))
  let binding = fm.bind_list(rx, k => k, scope~)
  assert_eq(binding.length(), 32)
  assert_true(binding.state.keys.capacity() >= 32)

  // Splice removing 30 items shrinks state.keys backing capacity.
  ignore(rx.splice(2, 30))
  assert_eq(binding.length(), 2)
  assert_true(binding.state.keys.capacity() < 32)

  // SetAt(0) overwrites slot 0 cleanly without corrupting remaining keys.
  rx.set(0, "replaced-0")
  assert_eq(binding.state.keys[0], "replaced-0")
  assert_eq(binding.state.keys[1], "item-1")
  assert_true(binding.node_for_key("replaced-0") is Some(_))
  assert_true(binding.node_for_key("item-0") is None)

  // ReplaceAll shrinking to 1 item shrinks backing capacity.
  rx.replace_data(["only-one"])
  assert_eq(binding.length(), 1)
  assert_eq(binding.state.keys[0], "only-one")

  // Clear shrinks backing capacity to 0.
  rx.clear()
  assert_eq(binding.state.keys.length(), 0)
  assert_eq(binding.state.keys.capacity(), 0)

  // Repopulate then dispose shrinks backing capacity to 0.
  rx.replace_data(["a", "b", "c", "d"])
  assert_eq(binding.length(), 4)
  binding.dispose()
  assert_eq(binding.state.keys.length(), 0)
  assert_eq(binding.state.keys.capacity(), 0)

  scope.dispose()
  fm.dispose()
  assert_true(fm.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}
