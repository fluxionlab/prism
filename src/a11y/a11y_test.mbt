///|
fn assert_rect_near(
  actual : @locus.Rect,
  expected : @locus.Rect,
  eps? : Double = 1.0e-6,
) -> Unit raise {
  assert_true((actual.x() - expected.x()).abs() <= eps)
  assert_true((actual.y() - expected.y()).abs() <= eps)
  assert_true((actual.width() - expected.width()).abs() <= eps)
  assert_true((actual.height() - expected.height()).abs() <= eps)
}

///|
test "A11yRole 13 roles, A11yActionKind 5 actions, state flags, UTF-16 selection, and action dispatch" {
  let roles = @a11y.A11yRole::all()
  assert_eq(roles.length(), 13)
  for i = 0; i < roles.length(); i = i + 1 {
    let tag = roles[i].to_tag()
    assert_eq(tag, i + 1)
    assert_eq(@a11y.A11yRole::from_tag(tag), Some(roles[i]))
  }
  assert_eq(@a11y.A11yRole::from_tag(0), None)
  assert_eq(@a11y.A11yRole::from_tag(-1), None)
  assert_eq(@a11y.A11yRole::from_tag(14), None)

  let actions = @a11y.A11yActionKind::all()
  assert_eq(actions.length(), 5)
  for i = 0; i < actions.length(); i = i + 1 {
    let tag = actions[i].to_tag()
    assert_eq(tag, i + 1)
    assert_eq(@a11y.A11yActionKind::from_tag(tag), Some(actions[i]))
    assert_eq(actions[i].to_mask_bit(), 1 << i)
  }
  assert_eq(@a11y.A11yActionKind::from_tag(0), None)
  assert_eq(@a11y.A11yActionKind::from_tag(6), None)
  assert_eq(@a11y.A11yAction::from_wire_parts(1, ""), Some(@a11y.A11yAction::Press))
  assert_eq(@a11y.A11yAction::from_wire_parts(1, "bad"), None)
  assert_eq(
    @a11y.A11yAction::from_wire_parts(3, "A😀\u0000B"),
    Some(@a11y.A11yAction::SetValue("A😀\u0000B")),
  )
  assert_eq(@a11y.A11yAction::from_wire_parts(6, ""), None)
  assert_eq(@a11y.A11yNodeId::from_raw(0), None)
  assert_eq(@a11y.A11yNodeId::from_raw(-5), None)
  assert_true(@a11y.A11yNodeId::from_raw(1) is Some(_))

  let rt = @delta.Runtime::new()
  let tree = @a11y.A11yTree::new(
    rt,
    name="Prism Desktop",
    bounds=@locus.Rect::new(0.0, 0.0, 1024.0, 768.0),
  )
  assert_eq(tree.root_id().raw(), 1)

  // Register nodes covering all remaining 12 roles under Window root.
  let split_id = tree.register_node(
    @a11y.A11yNodeOptions::new(@a11y.A11yRole::SplitGroup, name="Workspace Split"),
  )
  let group_id = tree.register_node(
    @a11y.A11yNodeOptions::new(@a11y.A11yRole::Group, name="Toolbar"),
    parent=split_id,
  )
  let mut press_count = 0
  let mut focus_count = 0
  let btn_id = tree.register_node(
    @a11y.A11yNodeOptions::new(
      @a11y.A11yRole::Button,
      name="Run",
      state_flags=@a11y.A11Y_STATE_CHECKED,
      action_mask=@a11y.A11Y_ACTION_MASK_PRESS | @a11y.A11Y_ACTION_MASK_FOCUS,
    ),
    parent=group_id,
    on_action=act => {
      match act {
        Press => {
          press_count = press_count + 1
          true
        }
        Focus => {
          focus_count = focus_count + 1
          true
        }
        _ => false
      }
    },
  )
  let mut editor_val = "Hi😀!" // UTF-16 length = 2 + 2 + 1 = 5
  let tf_id = tree.register_node(
    @a11y.A11yNodeOptions::new(
      @a11y.A11yRole::TextField,
      name="Search",
      value=editor_val,
      selection_start=4,
      selection_end=99, // clamped to 5 on sync
      action_mask=@a11y.A11Y_ACTION_MASK_SET_VALUE |
        @a11y.A11Y_ACTION_MASK_FOCUS,
    ),
    parent=group_id,
  )
  ignore(
    tree.set_on_action(
      tf_id,
      Some(act => {
        match act {
          SetValue(next) => {
            editor_val = next
            ignore(tree.set_value(tf_id, next))
            ignore(tree.set_selection(tf_id, 0, next.length()))
            true
          }
          _ => false
        }
      }),
    ),
  )
  let list_id = tree.register_node(
    @a11y.A11yNodeOptions::new(
      @a11y.A11yRole::List,
      name="Tree List",
      row_count=24,
    ),
    parent=split_id,
  )
  let mut expanded = false
  let mut scrolled = false
  let tree_item_id = tree.register_node(
    @a11y.A11yNodeOptions::new(
      @a11y.A11yRole::TreeItem,
      name="Folder 0",
      state_flags=@a11y.A11Y_STATE_EXPANDABLE,
      action_mask=@a11y.A11Y_ACTION_MASK_EXPAND_COLLAPSE |
        @a11y.A11Y_ACTION_MASK_SCROLL_INTO_VIEW,
      row_index=0,
      tree_level=1,
    ),
    parent=list_id,
  )
  ignore(
    tree.set_on_action(
      tree_item_id,
      Some(act => {
        match act {
          ExpandCollapse => {
            expanded = !expanded
            ignore(tree.set_expanded(tree_item_id, expanded))
            true
          }
          ScrollIntoView => {
            scrolled = true
            true
          }
          _ => false
        }
      }),
    ),
  )
  let table_id = tree.register_node(
    @a11y.A11yNodeOptions::new(
      @a11y.A11yRole::Table,
      name="Data Grid",
      row_count=100000,
      col_count=3,
    ),
    parent=split_id,
  )
  let row_id = tree.register_node(
    @a11y.A11yNodeOptions::new(
      @a11y.A11yRole::Row,
      name="Row 0",
      row_index=0,
    ),
    parent=table_id,
  )
  let cell_id = tree.register_node(
    @a11y.A11yNodeOptions::new(
      @a11y.A11yRole::Cell,
      name="Cell 0,1",
      row_index=0,
      col_index=1,
    ),
    parent=row_id,
  )
  let menu_id = tree.register_node(
    @a11y.A11yNodeOptions::new(@a11y.A11yRole::Menu, name="Context Menu"),
  )
  let menu_item_id = tree.register_node(
    @a11y.A11yNodeOptions::new(
      @a11y.A11yRole::MenuItem,
      name="Copy",
      action_mask=@a11y.A11Y_ACTION_MASK_PRESS,
    ),
    parent=menu_id,
    on_action=_ => true,
  )
  let dialog_id = tree.register_node(
    @a11y.A11yNodeOptions::new(
      @a11y.A11yRole::Dialog,
      name="Non-Modal Info",
    ),
  )

  let p0 = tree.sync()
  assert_true(p0.full_reset)
  assert_eq(p0.upserts.length(), 13)
  let tf_snap = tree.published_snapshot(tf_id).unwrap()
  assert_eq(tf_snap.selection_start, 4)
  assert_eq(tf_snap.selection_end, 5)
  let cell_snap = tree.published_snapshot(cell_id).unwrap()
  assert_eq(cell_snap.row_index, 0)
  assert_eq(cell_snap.col_index, 1)
  assert_eq(tree.published_snapshot(dialog_id).unwrap().role, @a11y.A11yRole::Dialog)
  assert_eq(tree.published_snapshot(menu_item_id).unwrap().role, @a11y.A11yRole::MenuItem)

  // Dispatch all 5 assistive action kinds.
  assert_true(tree.dispatch_action(btn_id, @a11y.A11yAction::Press))
  assert_true(tree.dispatch_action(btn_id, @a11y.A11yAction::Focus))
  assert_false(tree.dispatch_action(btn_id, @a11y.A11yAction::SetValue("x")))
  assert_eq(press_count, 1)
  assert_eq(focus_count, 1)

  assert_true(tree.dispatch_action(tf_id, @a11y.A11yAction::SetValue("中文🚀")))
  assert_eq(editor_val, "中文🚀")
  assert_true(tree.dispatch_action(tree_item_id, @a11y.A11yAction::ExpandCollapse))
  assert_true(expanded)
  assert_true(tree.dispatch_action(tree_item_id, @a11y.A11yAction::ScrollIntoView))
  assert_true(scrolled)

  // Disabled node rejects assistive actions.
  assert_true(tree.set_disabled(btn_id, true))
  assert_false(tree.dispatch_action(btn_id, @a11y.A11yAction::Press))
  assert_eq(press_count, 1)

  let p1 = tree.sync()
  assert_false(p1.full_reset)
  assert_eq(tree.published_snapshot(tf_id).unwrap().value, "中文🚀")
  assert_eq(tree.published_snapshot(tf_id).unwrap().selection_end, 4)
  assert_true(tree.published_snapshot(tree_item_id).unwrap().is_expanded())
  assert_true(tree.published_snapshot(btn_id).unwrap().is_disabled())

  tree.dispose()
  assert_true(tree.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "A11yTree monotonic non-reused IDs, OwnerScope cleanup, DISPOSING interception, and reparent/reorder" {
  let rt = @delta.Runtime::new()
  let root_scope = rt.create_scope()
  let tree = @a11y.A11yTree::new(rt)

  let container = tree.register_node(
    @a11y.A11yNodeOptions::new(@a11y.A11yRole::Group, name="Container"),
    scope=root_scope,
  )
  let child_scope = rt.try_create_child_scope(owner=root_scope).unwrap()
  let mut clicked = 0
  let old_id = tree.register_node(
    @a11y.A11yNodeOptions::new(
      @a11y.A11yRole::Button,
      name="Row 0",
      action_mask=@a11y.A11Y_ACTION_MASK_PRESS,
    ),
    parent=container,
    on_action=_ => {
      clicked = clicked + 1
      true
    },
    scope=child_scope,
  )
  let _ = tree.sync()
  assert_true(tree.is_alive(old_id))

  // Disposing scope during cleanup must also intercept nested registrations on DISPOSING scope.
  let mut late_id = @a11y.A11yNodeId::none()
  child_scope.on_cleanup(() => {
    late_id = tree.register_node(
      @a11y.A11yNodeOptions::new(@a11y.A11yRole::Button, name="Late"),
      parent=container,
      scope=child_scope,
    )
  })
  child_scope.dispose()
  assert_true(late_id.is_none())
  assert_false(tree.is_alive(old_id))
  // Dead scope also rejects registration.
  let dead_reg = tree.register_node(
    @a11y.A11yNodeOptions::new(@a11y.A11yRole::Button, name="Dead"),
    parent=container,
    scope=child_scope,
  )
  assert_true(dead_reg.is_none())

  // Re-registering yields a strictly greater monotonic ID; stale ID cannot ABA-trigger action.
  let new_id = tree.register_node(
    @a11y.A11yNodeOptions::new(
      @a11y.A11yRole::Button,
      name="Row 0 Reborn",
      action_mask=@a11y.A11Y_ACTION_MASK_PRESS,
    ),
    parent=container,
    on_action=_ => {
      clicked = clicked + 10
      true
    },
    scope=root_scope,
  )
  assert_true(new_id.raw() > old_id.raw())
  assert_false(tree.dispatch_action(old_id, @a11y.A11yAction::Press))
  assert_eq(clicked, 0)
  assert_true(tree.dispatch_action(new_id, @a11y.A11yAction::Press))
  assert_eq(clicked, 10)

  let patch = tree.sync()
  assert_eq(patch.removed, [old_id])
  assert_true(patch.upserts.length() >= 2)

  // Reparent rejects cycles; reorder_children skips dirtying when order unchanged.
  let sub = tree.register_node(
    @a11y.A11yNodeOptions::new(@a11y.A11yRole::Group, name="Sub"),
    parent=new_id,
    scope=root_scope,
  )
  assert_false(tree.reparent_node(new_id, sub))
  assert_false(tree.reparent_node(tree.root_id(), container))
  let sibling = tree.register_node(
    @a11y.A11yNodeOptions::new(@a11y.A11yRole::Button, name="Sibling"),
    parent=container,
    scope=root_scope,
  )
  let _ = tree.sync()
  // Same order -> no-op patch.
  assert_true(tree.reorder_children(container, [new_id, sibling]))
  assert_true(tree.sync().is_empty())
  // Swapped order -> only container upserted.
  assert_true(tree.reorder_children(container, [sibling, new_id]))
  let p_reorder = tree.sync()
  assert_eq(p_reorder.upserts.length(), 1)
  assert_eq(p_reorder.upserts[0].id, container)
  assert_eq(p_reorder.upserts[0].children, [sibling, new_id])

  tree.dispose()
  root_scope.dispose()
  assert_true(tree.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "A11yTree O(|Delta|) incremental diffing and idle-frame zero patches" {
  let rt = @delta.Runtime::new()
  let fm = @focus.FocusManager::new(rt)
  let tree = @a11y.A11yTree::new(rt)
  let buttons : Array[@a11y.A11yNodeId] = []
  let focus_ids : Array[@focus.FocusId] = []
  for i = 0; i < 100; i = i + 1 {
    let fid = fm.register_node()
    let aid = tree.register_node(
      @a11y.A11yNodeOptions::new(
        @a11y.A11yRole::Button,
        name="Button \{i}",
        focus_node=fid,
        action_mask=@a11y.A11Y_ACTION_MASK_PRESS | @a11y.A11Y_ACTION_MASK_FOCUS,
      ),
    )
    focus_ids.push(fid)
    buttons.push(aid)
  }

  let p_init = tree.sync(focus=fm)
  assert_true(p_init.full_reset)
  assert_eq(p_init.upserts.length(), 101)
  let seq1 = p_init.seq

  // Idle frame produces 0 upserts, 0 removals, and does not advance seq.
  let p_idle = tree.sync(focus=fm)
  assert_true(p_idle.is_empty())
  assert_eq(p_idle.upserts.length(), 0)
  assert_eq(p_idle.removed.length(), 0)
  assert_eq(p_idle.seq, seq1)

  // Mutating 1 button label produces exactly 1 upsert (O(1)).
  assert_true(tree.set_name(buttons[42], "Updated 42"))
  let p_label = tree.sync(focus=fm)
  assert_false(p_label.full_reset)
  assert_eq(p_label.upserts.length(), 1)
  assert_eq(p_label.upserts[0].id, buttons[42])
  assert_eq(p_label.upserts[0].name, "Updated 42")
  assert_eq(p_label.removed.length(), 0)

  // Re-setting identical label is a zero-patch no-op.
  assert_true(tree.set_name(buttons[42], "Updated 42"))
  assert_true(tree.sync(focus=fm).is_empty())

  // Focus acquisition produces 1 upsert; focus move produces exactly 2 upserts (O(1)).
  assert_true(fm.focus(focus_ids[10]))
  let p_f1 = tree.sync(focus=fm)
  assert_true(p_f1.focus_changed)
  assert_eq(p_f1.focused_id, buttons[10])
  assert_eq(p_f1.upserts.length(), 1)
  assert_true(p_f1.upserts[0].is_focused())

  assert_true(fm.focus(focus_ids[77]))
  let p_f2 = tree.sync(focus=fm)
  assert_true(p_f2.focus_changed)
  assert_eq(p_f2.focused_id, buttons[77])
  assert_eq(p_f2.upserts.length(), 2)
  assert_false(tree.published_snapshot(buttons[10]).unwrap().is_focused())
  assert_true(tree.published_snapshot(buttons[77]).unwrap().is_focused())

  // Ephemeral node created and destroyed before sync emits zero removals.
  let eph = tree.register_node(
    @a11y.A11yNodeOptions::new(@a11y.A11yRole::Button, name="Ephemeral"),
  )
  assert_true(tree.unregister_node(eph))
  let p_eph = tree.sync(focus=fm)
  assert_eq(p_eph.removed.length(), 0)
  assert_eq(p_eph.upserts.length(), 0)

  tree.dispose()
  fm.dispose()
  assert_true(tree.diagnostics().is_clean())
  assert_true(fm.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "A11yTree world bounds sync via SceneGraph::local_to_world_rect under scroll and affine transforms" {
  let rt = @delta.Runtime::new()
  let sg = @locus.SceneGraph::new(rt)
  let tree = @a11y.A11yTree::new(
    rt,
    bounds=@locus.Rect::new(0.0, 0.0, 800.0, 600.0),
  )

  let scroll_container = sg.create_node(
    rect=@locus.Rect::new(40.0, 60.0, 300.0, 200.0),
  )
  ignore(sg.append_child(sg.root(), scroll_container))

  let child_btn = sg.create_node(
    rect=@locus.Rect::new(10.0, 25.0, 120.0, 32.0),
  )
  ignore(sg.append_child(scroll_container, child_btn))

  let static_btn = sg.create_node(
    rect=@locus.Rect::new(500.0, 20.0, 80.0, 30.0),
  )
  ignore(sg.append_child(sg.root(), static_btn))

  let _ = sg.flush_frame(viewport=@locus.Rect::new(0.0, 0.0, 800.0, 600.0))

  let a11y_child = tree.register_node(
    @a11y.A11yNodeOptions::new(
      @a11y.A11yRole::Button,
      name="Scrolled Btn",
      scene_node=child_btn,
    ),
  )
  let a11y_static = tree.register_node(
    @a11y.A11yNodeOptions::new(
      @a11y.A11yRole::Button,
      name="Static Btn",
      scene_node=static_btn,
    ),
  )
  let a11y_nan = tree.register_node(
    @a11y.A11yNodeOptions::new(
      @a11y.A11yRole::Group,
      name="Sanitized",
      bounds=@locus.Rect::new(0.0 / 0.0, 10.0, 50.0, 50.0),
    ),
  )

  let _ = tree.sync(scene=sg, geometry_changed=true)
  assert_rect_near(
    tree.published_snapshot(a11y_child).unwrap().bounds,
    @locus.Rect::new(50.0, 85.0, 120.0, 32.0),
  )
  assert_rect_near(
    tree.published_snapshot(a11y_static).unwrap().bounds,
    @locus.Rect::new(500.0, 20.0, 80.0, 30.0),
  )
  assert_eq(
    tree.published_snapshot(a11y_nan).unwrap().bounds,
    @locus.Rect::empty(),
  )

  // Scroll container down by 45px -> ONLY child_btn moves; static_btn is NOT upserted!
  ignore(sg.set_scroll_offset(scroll_container, @locus.Vec2::new(0.0, 45.0)))
  let _ = sg.flush_frame(viewport=@locus.Rect::new(0.0, 0.0, 800.0, 600.0))
  let p_scroll = tree.sync(scene=sg, geometry_changed=true)
  assert_eq(p_scroll.upserts.length(), 1)
  assert_eq(p_scroll.upserts[0].id, a11y_child)
  let expected_scrolled = sg
    .local_to_world_rect(child_btn, @locus.Rect::new(0.0, 0.0, 120.0, 32.0))
    .unwrap()
  assert_rect_near(p_scroll.upserts[0].bounds, expected_scrolled)
  assert_rect_near(
    p_scroll.upserts[0].bounds,
    @locus.Rect::new(50.0, 40.0, 120.0, 32.0),
  )

  // Apply affine scale transform on container -> matches local_to_world_rect within 1e-6.
  ignore(
    sg.set_local_transform(
      scroll_container,
      @locus.Transform2D::translate(15.0, 5.0).mul(
        @locus.Transform2D::scale(2.0, 1.5),
      ),
    ),
  )
  let _ = sg.flush_frame(viewport=@locus.Rect::new(0.0, 0.0, 800.0, 600.0))
  let p_affine = tree.sync(scene=sg, geometry_changed=true)
  assert_eq(p_affine.upserts.length(), 1)
  let expected_affine = sg
    .local_to_world_rect(child_btn, @locus.Rect::new(0.0, 0.0, 120.0, 32.0))
    .unwrap()
  assert_rect_near(p_affine.upserts[0].bounds, expected_affine)

  tree.dispose()
  sg.dispose()
  assert_true(tree.diagnostics().is_clean())
  assert_true(sg.diagnostics().is_strictly_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "A11yTree modal FocusTrap isolates background subtree, blocks background actions, and restores focus order" {
  let rt = @delta.Runtime::new()
  let fm = @focus.FocusManager::new(rt)
  let tree = @a11y.A11yTree::new(rt, name="Workspace")

  let bg_group = tree.register_node(
    @a11y.A11yNodeOptions::new(@a11y.A11yRole::Group, name="Background"),
  )
  let bg_fid = fm.register_node()
  let mut bg_clicks = 0
  let bg_btn = tree.register_node(
    @a11y.A11yNodeOptions::new(
      @a11y.A11yRole::Button,
      name="Background Button",
      focus_node=bg_fid,
      action_mask=@a11y.A11Y_ACTION_MASK_PRESS | @a11y.A11Y_ACTION_MASK_FOCUS,
    ),
    parent=bg_group,
    on_action=act => {
      match act {
        Press => {
          bg_clicks = bg_clicks + 1
          true
        }
        _ => false
      }
    },
  )

  assert_true(fm.focus(bg_fid))
  let p0 = tree.sync(focus=fm)
  assert_eq(p0.focused_id, bg_btn)
  assert_eq(p0.active_modal_id, @a11y.A11yNodeId::none())
  assert_true(tree.is_exposed(bg_btn, focus=fm))
  assert_true(tree.dispatch_action(bg_btn, @a11y.A11yAction::Press, focus=fm))
  assert_eq(bg_clicks, 1)

  // Open modal dialog inside its own scope and push FocusTrap with initial_focus = confirm.
  let modal_scope = rt.create_scope()
  let dialog_fid = fm.register_node(focusable=false, scope=modal_scope)
  let confirm_fid = fm.register_node(parent=dialog_fid, scope=modal_scope)
  let cancel_fid = fm.register_node(parent=dialog_fid, scope=modal_scope)
  let dialog_id = tree.register_node(
    @a11y.A11yNodeOptions::new(
      @a11y.A11yRole::Dialog,
      name="Confirm Delete",
      focus_node=dialog_fid,
      is_modal=true,
    ),
    scope=modal_scope,
  )
  let mut confirm_clicks = 0
  let confirm_btn = tree.register_node(
    @a11y.A11yNodeOptions::new(
      @a11y.A11yRole::Button,
      name="Confirm",
      focus_node=confirm_fid,
      action_mask=@a11y.A11Y_ACTION_MASK_PRESS | @a11y.A11Y_ACTION_MASK_FOCUS,
    ),
    parent=dialog_id,
    on_action=act => {
      match act {
        Press => {
          confirm_clicks = confirm_clicks + 1
          true
        }
        _ => false
      }
    },
    scope=modal_scope,
  )
  let cancel_btn = tree.register_node(
    @a11y.A11yNodeOptions::new(
      @a11y.A11yRole::Button,
      name="Cancel",
      focus_node=cancel_fid,
      action_mask=@a11y.A11Y_ACTION_MASK_PRESS | @a11y.A11Y_ACTION_MASK_FOCUS,
    ),
    parent=dialog_id,
    scope=modal_scope,
  )
  let trap_id = fm.push_trap(
    dialog_fid,
    initial_focus=confirm_fid,
    restore_on_pop=true,
    scope=modal_scope,
  )

  let p_modal = tree.sync(focus=fm)
  assert_true(p_modal.modal_changed)
  assert_eq(p_modal.active_modal_id, dialog_id)
  assert_true(p_modal.focus_changed)
  assert_eq(p_modal.focused_id, confirm_btn)
  // Root effective children narrowed strictly to [dialog_id].
  assert_eq(
    tree.published_snapshot(tree.root_id()).unwrap().children,
    [dialog_id],
  )
  assert_eq(tree.exposed_nodes(focus=fm), [
    tree.root_id(),
    dialog_id,
    confirm_btn,
    cancel_btn,
  ])
  // Negative control: background button is NOT exposed and rejects assistive actions!
  assert_false(tree.is_exposed(bg_btn, focus=fm))
  assert_false(tree.dispatch_action(bg_btn, @a11y.A11yAction::Press, focus=fm))
  assert_eq(bg_clicks, 1)
  // Foreground confirm button accepts assistive action.
  assert_true(
    tree.dispatch_action(confirm_btn, @a11y.A11yAction::Press, focus=fm),
  )
  assert_eq(confirm_clicks, 1)

  // Close modal: pop trap (restores focus to bg_fid) and dispose modal_scope.
  assert_true(fm.pop_trap(trap_id))
  modal_scope.dispose()
  let p_close = tree.sync(focus=fm)
  assert_true(p_close.modal_changed)
  assert_eq(p_close.active_modal_id, @a11y.A11yNodeId::none())
  assert_true(p_close.focus_changed)
  assert_eq(p_close.focused_id, bg_btn)
  assert_eq(
    tree.published_snapshot(tree.root_id()).unwrap().children,
    [bg_group],
  )
  assert_true(tree.is_exposed(bg_btn, focus=fm))
  assert_true(tree.dispatch_action(bg_btn, @a11y.A11yAction::Press, focus=fm))
  assert_eq(bg_clicks, 2)

  // Verify exact ordered focus notification sequence: none -> bg_btn -> confirm_btn -> bg_btn.
  let notifs = tree.focus_notifications()
  assert_eq(notifs.length(), 3)
  assert_eq(notifs[0].previous, @a11y.A11yNodeId::none())
  assert_eq(notifs[0].current, bg_btn)
  assert_eq(notifs[1].previous, bg_btn)
  assert_eq(notifs[1].current, confirm_btn)
  assert_eq(notifs[2].previous, confirm_btn)
  assert_eq(notifs[2].current, bg_btn)

  // Hidden subtree also removes itself from parent effective_children and blocks actions.
  assert_true(tree.set_hidden(bg_group, true))
  let p_hide = tree.sync(focus=fm)
  assert_eq(tree.published_snapshot(tree.root_id()).unwrap().children, [])
  assert_eq(p_hide.focused_id, @a11y.A11yNodeId::none())
  assert_false(tree.is_exposed(bg_btn, focus=fm))
  assert_false(tree.dispatch_action(bg_btn, @a11y.A11yAction::Press, focus=fm))

  tree.dispose()
  fm.dispose()
  assert_true(tree.diagnostics().is_clean())
  assert_true(fm.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "A11yTree 100,000-row virtualized table maintains constant live node upper bound" {
  let rt = @delta.Runtime::new()
  let tree = @a11y.A11yTree::new(rt, name="Big Table Window")
  let table_id = tree.register_node(
    @a11y.A11yNodeOptions::new(
      @a11y.A11yRole::Table,
      name="100k Grid",
      row_count=100000,
      col_count=3,
    ),
  )

  let mounted_scopes : Map[Int32, @delta.OwnerScope] = Map([])
  fn sync_window(first_row : Int32, window_len : Int32) -> Unit {
    let keep : Map[Int32, Unit] = Map([])
    for r = first_row; r < first_row + window_len; r = r + 1 {
      keep[r] = ()
    }
    let to_drop : Array[Int32] = []
    for r, _ in mounted_scopes {
      if !keep.contains(r) {
        to_drop.push(r)
      }
    }
    for r in to_drop {
      mounted_scopes.get(r).unwrap().dispose()
      mounted_scopes.remove(r)
    }
    for r = first_row; r < first_row + window_len; r = r + 1 {
      if !mounted_scopes.contains(r) {
        let sc = rt.create_scope()
        let row = tree.register_node(
          @a11y.A11yNodeOptions::new(
            @a11y.A11yRole::Row,
            name="Row \{r}",
            row_index=r,
          ),
          parent=table_id,
          scope=sc,
        )
        let _ = tree.register_node(
          @a11y.A11yNodeOptions::new(
            @a11y.A11yRole::Cell,
            name="Key \{r}",
            row_index=r,
            col_index=0,
          ),
          parent=row,
          scope=sc,
        )
        let _ = tree.register_node(
          @a11y.A11yNodeOptions::new(
            @a11y.A11yRole::Button,
            name="Inspect #\{r}",
            row_index=r,
            col_index=1,
            action_mask=@a11y.A11Y_ACTION_MASK_PRESS,
          ),
          parent=row,
          scope=sc,
        )
        mounted_scopes[r] = sc
      }
    }
  }

  // Mount initial 16-row window (0..15): 2 (window+table) + 16*3 = 50 nodes.
  sync_window(0, 16)
  let p0 = tree.sync()
  assert_eq(tree.node_count(), 50)
  assert_eq(tree.published_snapshot(table_id).unwrap().row_count, 100000)
  assert_eq(p0.upserts.length(), 50)

  // Scroll by 2 rows (2..17): only 2 rows removed (6 nodes) and 2 rows added (6 nodes) + table.
  sync_window(2, 16)
  let p1 = tree.sync()
  assert_eq(tree.node_count(), 50)
  assert_eq(p1.removed.length(), 6)
  assert_eq(p1.upserts.length(), 7) // table + 6 new nodes

  // Jump to row 99,984 (99984..99999): node count remains strictly 50 (constant bound!).
  sync_window(99984, 16)
  let p2 = tree.sync()
  assert_eq(tree.node_count(), 50)
  assert_eq(p2.removed.length(), 48)
  assert_eq(p2.upserts.length(), 49)

  for _, sc in mounted_scopes {
    sc.dispose()
  }
  mounted_scopes.clear()
  tree.dispose()
  assert_true(tree.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "A11yTree nested modals, non-root-child modal parent lifting, and default Focus action dispatch" {
  let rt = @delta.Runtime::new()
  let fm = @focus.FocusManager::new(rt)
  let tree = @a11y.A11yTree::new(rt, name="Modal Stack Window")

  let main_group = tree.register_node(
    @a11y.A11yNodeOptions::new(@a11y.A11yRole::Group, name="Main"),
  )
  let btn_fid = fm.register_node()
  let main_btn = tree.register_node(
    @a11y.A11yNodeOptions::new(
      @a11y.A11yRole::Button,
      name="Main Action",
      focus_node=btn_fid,
      action_mask=@a11y.A11Y_ACTION_MASK_FOCUS,
    ),
    parent=main_group,
  )
  let overlay_group = tree.register_node(
    @a11y.A11yNodeOptions::new(@a11y.A11yRole::Group, name="Overlay Host"),
  )
  let dialog1 = tree.register_node(
    @a11y.A11yNodeOptions::new(
      @a11y.A11yRole::Dialog,
      name="Dialog 1",
      is_modal=true,
    ),
    parent=overlay_group,
  )
  let d1_btn = tree.register_node(
    @a11y.A11yNodeOptions::new(
      @a11y.A11yRole::Button,
      name="D1 OK",
      action_mask=@a11y.A11Y_ACTION_MASK_PRESS,
    ),
    parent=dialog1,
    on_action=_ => true,
  )

  let _ = tree.sync(focus=fm)
  // dialog1 is mounted under overlay_group, but lifted to root_id while active modal!
  assert_eq(tree.published_snapshot(tree.root_id()).unwrap().children, [dialog1])
  assert_eq(tree.published_snapshot(dialog1).unwrap().parent_id, tree.root_id())
  assert_false(tree.is_exposed(overlay_group, focus=fm))
  assert_false(tree.is_exposed(main_btn, focus=fm))
  assert_true(tree.is_exposed(d1_btn, focus=fm))

  // Push nested modal dialog2 -> dialog1 & d1_btn become occluded until dialog2 closes.
  let dialog2 = tree.register_node(
    @a11y.A11yNodeOptions::new(
      @a11y.A11yRole::Dialog,
      name="Dialog 2",
      is_modal=true,
    ),
    parent=overlay_group,
  )
  let _ = tree.sync(focus=fm)
  assert_eq(tree.published_snapshot(tree.root_id()).unwrap().children, [dialog2])
  assert_false(tree.is_exposed(d1_btn, focus=fm))
  assert_false(tree.dispatch_action(d1_btn, @a11y.A11yAction::Press, focus=fm))

  // Close dialog2 -> restores dialog1 as active modal; main_btn still occluded.
  assert_true(tree.unregister_node(dialog2))
  let _ = tree.sync(focus=fm)
  assert_eq(tree.published_snapshot(tree.root_id()).unwrap().children, [dialog1])
  assert_true(tree.is_exposed(d1_btn, focus=fm))
  assert_false(tree.is_exposed(main_btn, focus=fm))

  // Turn off modal on dialog1 (keeping it mounted under overlay_group) -> restores parent_id!
  assert_true(tree.set_modal(dialog1, false))
  let _ = tree.sync(focus=fm)
  assert_eq(tree.published_snapshot(dialog1).unwrap().parent_id, overlay_group)
  assert_eq(tree.published_snapshot(tree.root_id()).unwrap().children, [
    main_group,
    overlay_group,
  ])
  assert_true(tree.is_exposed(main_btn, focus=fm))

  // Default Focus action (no custom on_action) focuses linked FocusManager node!
  assert_true(tree.dispatch_action(main_btn, @a11y.A11yAction::Focus, focus=fm))
  assert_eq(fm.focused(), Some(btn_fid))
  let p_focus = tree.sync(focus=fm)
  assert_eq(p_focus.focused_id, main_btn)
  assert_true(tree.published_snapshot(main_btn).unwrap().is_focused())

  tree.dispose()
  fm.dispose()
  assert_true(tree.diagnostics().is_clean())
  assert_true(fm.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "REQ-05: A11yTree focus_notifications stays bounded in long sessions and retains latest entries" {
  let rt = @delta.Runtime::new()
  let tree = @a11y.A11yTree::new(rt, name="Long Session Window")
  let btn_a = tree.register_node(
    @a11y.A11yNodeOptions::new(
      @a11y.A11yRole::Button,
      name="Btn A",
      action_mask=@a11y.A11Y_ACTION_MASK_FOCUS,
    ),
  )
  let btn_b = tree.register_node(
    @a11y.A11yNodeOptions::new(
      @a11y.A11yRole::Button,
      name="Btn B",
      action_mask=@a11y.A11Y_ACTION_MASK_FOCUS,
    ),
  )
  ignore(tree.sync())

  // 200 alternating focus switches without calling drain_focus_notifications().
  let mut last_seq : Int32 = 0
  for i = 0; i < 200; i = i + 1 {
    let target = if i % 2 == 0 { btn_a } else { btn_b }
    assert_true(tree.set_focused(Some(target)))
    let patch = tree.sync()
    assert_true(patch.focus_changed)
    last_seq = patch.seq
  }

  let notifs = tree.focus_notifications()
  assert_eq(notifs.length(), @a11y.A11Y_MAX_FOCUS_NOTIFICATIONS)
  assert_eq(
    tree.diagnostics().focus_notifications,
    @a11y.A11Y_MAX_FOCUS_NOTIFICATIONS,
  )
  assert_false(tree.diagnostics().is_clean())
  // Retains the latest 64 notifications in ascending sequence order.
  assert_eq(notifs[63].seq, last_seq)
  assert_eq(notifs[63].current, btn_b)
  assert_eq(notifs[63].previous, btn_a)
  assert_eq(notifs[0].seq, last_seq - 63)

  // Full reset path also respects the bounded cap.
  tree.request_full_reset()
  assert_true(tree.set_focused(Some(btn_a)))
  let p_reset = tree.sync()
  assert_true(p_reset.full_reset)
  assert_true(p_reset.focus_changed)
  let after_reset = tree.focus_notifications()
  assert_eq(after_reset.length(), @a11y.A11Y_MAX_FOCUS_NOTIFICATIONS)
  assert_eq(after_reset[63].seq, p_reset.seq)
  assert_eq(after_reset[63].current, btn_a)
  assert_eq(after_reset[63].previous, btn_b)

  // Draining clears notifications cleanly.
  let drained = tree.drain_focus_notifications()
  assert_eq(drained.length(), @a11y.A11Y_MAX_FOCUS_NOTIFICATIONS)
  assert_eq(tree.focus_notifications().length(), 0)
  assert_eq(tree.diagnostics().focus_notifications, 0)

  // Negative check: A11yDiagnostics::is_clean() must reject non-zero focus_notifications alone.
  let dirty_notif_diag : @a11y.A11yDiagnostics = {
    active_nodes: 0,
    active_action_handlers: 0,
    active_focus_links: 0,
    active_scene_links: 0,
    active_modals: 0,
    active_child_scopes: 0,
    published_nodes: 0,
    dirty_nodes: 0,
    pending_removed: 0,
    focus_notifications: 1,
    disposed: true,
  }
  assert_false(dirty_notif_diag.is_clean())

  // Disposing with undrained notifications clears them so diagnostics().is_clean() == true.
  assert_true(tree.set_focused(Some(btn_b)))
  ignore(tree.sync())
  assert_eq(tree.focus_notifications().length(), 1)
  assert_eq(tree.diagnostics().focus_notifications, 1)
  tree.dispose()
  assert_eq(tree.focus_notifications().length(), 0)
  assert_eq(tree.diagnostics().focus_notifications, 0)
  assert_true(tree.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "A11yTree stable identifier: defaults, Unicode/surrogate/NUL, O(1) incremental set_identifier, and teardown" {
  let rt = @delta.Runtime::new()
  let tree = @a11y.A11yTree::new(rt, name="ID Window")

  // Backward-compatible default identifier is empty string.
  let plain_btn = tree.register_node(
    @a11y.A11yNodeOptions::new(@a11y.A11yRole::Button, name="Plain"),
  )
  let tagged_btn = tree.register_node(
    @a11y.A11yNodeOptions::new(
      @a11y.A11yRole::Button,
      name="Save",
      identifier="toolbar.save",
    ),
  )
  let unicode_id = "id-中文-🚀\u{0000}tail"
  let uni_field = tree.register_node(
    @a11y.A11yNodeOptions::new(
      @a11y.A11yRole::TextField,
      name="Search",
      identifier=unicode_id,
    ),
  )

  let p0 = tree.sync()
  assert_true(p0.full_reset)
  assert_eq(tree.published_snapshot(tree.root_id()).unwrap().identifier, "")
  assert_eq(tree.published_snapshot(plain_btn).unwrap().identifier, "")
  assert_eq(
    tree.published_snapshot(tagged_btn).unwrap().identifier,
    "toolbar.save",
  )
  assert_eq(tree.published_snapshot(uni_field).unwrap().identifier, unicode_id)

  // Re-setting identical identifier produces a zero-patch no-op.
  assert_true(tree.set_identifier(tagged_btn, "toolbar.save"))
  assert_true(tree.sync().is_empty())

  // Changing identifier marks only that node dirty and emits exactly 1 upsert.
  assert_true(tree.set_identifier(tagged_btn, "toolbar.save.v2"))
  let p1 = tree.sync()
  assert_false(p1.full_reset)
  assert_eq(p1.upserts.length(), 1)
  assert_eq(p1.upserts[0].id, tagged_btn)
  assert_eq(p1.upserts[0].identifier, "toolbar.save.v2")
  assert_eq(p1.removed.length(), 0)

  // Clearing identifier back to empty string emits 1 upsert and preserves empty string.
  assert_true(tree.set_identifier(tagged_btn, ""))
  let p2 = tree.sync()
  assert_eq(p2.upserts.length(), 1)
  assert_eq(p2.upserts[0].id, tagged_btn)
  assert_eq(p2.upserts[0].identifier, "")

  // Dead / invalid node returns false.
  assert_false(tree.set_identifier(@a11y.A11yNodeId::none(), "bad"))
  assert_true(tree.unregister_node(plain_btn))
  assert_false(tree.set_identifier(plain_btn, "dead"))

  tree.dispose()
  assert_false(tree.set_identifier(tagged_btn, "disposed"))
  assert_true(tree.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "M-02.1 A11Y_STATE_SECURE bitmask (128), A11yNodeOptions secure, is_secure snapshot, and O(1) set_secure" {
  assert_eq(@a11y.A11Y_STATE_SECURE, 128)
  assert_eq(@a11y.A11Y_STATE_VALID_MASK, 255)

  let rt = @delta.Runtime::new()
  let tree = @a11y.A11yTree::new(rt, name="Secure Window")

  let sec_field = tree.register_node(
    @a11y.A11yNodeOptions::new(
      @a11y.A11yRole::TextField,
      name="Password",
      value="••••••",
      secure=true,
    ),
  )
  let plain_field = tree.register_node(
    @a11y.A11yNodeOptions::new(
      @a11y.A11yRole::TextField,
      name="Username",
      value="alice",
    ),
  )

  let p0 = tree.sync()
  assert_true(p0.full_reset)
  let sec_snap = tree.published_snapshot(sec_field).unwrap()
  assert_true(sec_snap.is_secure())
  assert_eq(sec_snap.state_flags & @a11y.A11Y_STATE_SECURE, 128)
  let plain_snap = tree.published_snapshot(plain_field).unwrap()
  assert_false(plain_snap.is_secure())
  assert_eq(plain_snap.state_flags & @a11y.A11Y_STATE_SECURE, 0)

  // Re-setting identical secure flag emits empty patch.
  assert_true(tree.set_secure(sec_field, true))
  assert_true(tree.sync().is_empty())

  // Toggling secure off emits strictly 1 upsert clearing A11Y_STATE_SECURE.
  assert_true(tree.set_secure(sec_field, false))
  let p1 = tree.sync()
  assert_eq(p1.upserts.length(), 1)
  assert_eq(p1.upserts[0].id, sec_field)
  assert_false(p1.upserts[0].is_secure())

  // Toggling secure on combined with disabled & focus preserves all bits.
  assert_true(tree.set_secure(sec_field, true))
  assert_true(tree.set_disabled(sec_field, true))
  assert_true(tree.set_focused(Some(sec_field)))
  let p2 = tree.sync()
  assert_eq(p2.upserts.length(), 1)
  assert_true(p2.upserts[0].is_secure())
  assert_true(p2.upserts[0].is_disabled())
  assert_true(p2.upserts[0].is_focused())

  // Invalid / dead node returns false.
  assert_false(tree.set_secure(@a11y.A11yNodeId::none(), true))
  assert_true(tree.unregister_node(plain_field))
  assert_false(tree.set_secure(plain_field, true))

  tree.dispose()
  assert_false(tree.set_secure(sec_field, false))
  assert_true(tree.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "A11yTree::scene_node returns valid linked SceneNodeId and None for unlinked, invalid, removed, or disposed nodes" {
  let rt = @delta.Runtime::new()
  let scene = @locus.scene_graph(rt)
  let tree = @a11y.A11yTree::new(rt, name="SceneLink Window")

  let sn1 = scene.create_node()
  let sn2 = scene.create_node()
  assert_true(sn1.is_valid())
  assert_true(sn2.is_valid())

  let linked_id = tree.register_node(
    @a11y.A11yNodeOptions::new(
      @a11y.A11yRole::Button,
      name="Linked",
      scene_node=sn1,
    ),
  )
  let unlinked_id = tree.register_node(
    @a11y.A11yNodeOptions::new(@a11y.A11yRole::Button, name="Unlinked"),
  )
  let invalid_sn_id = tree.register_node(
    @a11y.A11yNodeOptions::new(
      @a11y.A11yRole::Button,
      name="InvalidScene",
      scene_node=@locus.SceneNodeId::none(),
    ),
  )
  let child_scope = rt.create_scope()
  let scoped_id = tree.register_node(
    @a11y.A11yNodeOptions::new(
      @a11y.A11yRole::Button,
      name="Scoped",
      scene_node=sn2,
    ),
    scope=child_scope,
  )

  // Alive nodes return Some(sn) iff linked to a valid SceneNodeId.
  assert_eq(tree.scene_node(linked_id), Some(sn1))
  assert_eq(tree.scene_node(unlinked_id), None)
  assert_eq(tree.scene_node(invalid_sn_id), None)
  assert_eq(tree.scene_node(scoped_id), Some(sn2))
  assert_eq(tree.scene_node(tree.root_id()), None)

  // Invalid / unknown A11yNodeId returns None.
  assert_eq(tree.scene_node(@a11y.A11yNodeId::none()), None)
  assert_eq(tree.scene_node(@a11y.A11yNodeId::from_raw(9999).unwrap()), None)

  // set_scene_node updates and unlinks cleanly.
  assert_true(tree.set_scene_node(unlinked_id, Some(sn2)))
  assert_eq(tree.scene_node(unlinked_id), Some(sn2))
  assert_true(tree.set_scene_node(unlinked_id, Some(@locus.SceneNodeId::none())))
  assert_eq(tree.scene_node(unlinked_id), None)
  assert_true(tree.set_scene_node(linked_id, Some(sn2)))
  assert_eq(tree.scene_node(linked_id), Some(sn2))
  assert_true(tree.set_scene_node(linked_id, None))
  assert_eq(tree.scene_node(linked_id), None)
  assert_true(tree.set_scene_node(linked_id, Some(sn1)))
  assert_eq(tree.scene_node(linked_id), Some(sn1))

  // Scope disposal and explicit unregister both yield None.
  child_scope.dispose()
  assert_eq(tree.scene_node(scoped_id), None)
  assert_true(tree.unregister_node(unlinked_id))
  assert_eq(tree.scene_node(unlinked_id), None)

  // Tree disposal yields None even for previously linked live nodes.
  tree.dispose()
  assert_eq(tree.scene_node(linked_id), None)
  assert_eq(tree.scene_node(tree.root_id()), None)
  scene.dispose()
  assert_true(tree.diagnostics().is_clean())
  assert_true(scene.diagnostics().is_strictly_clean())
  assert_true(rt.diagnostics().is_clean())
}
