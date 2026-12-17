///|
fn a11y_assert_near(
  a : Double,
  b : Double,
  eps~ : Double = 1.0e-6,
) -> Unit raise {
  let diff = (a - b).abs()
  if diff > eps {
    fail(
      "expected " +
      a.to_string() +
      " ~= " +
      b.to_string() +
      " (diff=" +
      diff.to_string() +
      ")",
    )
  }
}

///|
fn a11y_assert_rect_near(
  a : @locus.Rect,
  b : @locus.Rect,
  eps~ : Double = 1.0e-6,
) -> Unit raise {
  a11y_assert_near(a.x(), b.x(), eps~)
  a11y_assert_near(a.y(), b.y(), eps~)
  a11y_assert_near(a.width(), b.width(), eps~)
  a11y_assert_near(a.height(), b.height(), eps~)
}

///|
fn find_exposed_by_role_and_name(
  host : @app.VirtualHost,
  role : @a11y.A11yRole,
  name : String,
) -> @a11y.A11yNodeSnapshot? {
  let tree = host.a11y_tree()
  let fm = host.app_session().focus_manager()
  for id in tree.exposed_nodes(focus=fm) {
    match tree.published_snapshot(id) {
      Some(snap) if snap.role == role && snap.name == name => return Some(snap)
      _ => ()
    }
  }
  None
}

///|
fn count_exposed_by_role(
  host : @app.VirtualHost,
  role : @a11y.A11yRole,
) -> Int32 {
  let tree = host.a11y_tree()
  let fm = host.app_session().focus_manager()
  let mut count : Int32 = 0
  for id in tree.exposed_nodes(focus=fm) {
    match tree.published_snapshot(id) {
      Some(snap) if snap.role == role => count = count + 1
      _ => ()
    }
  }
  count
}

///|
test "APP_KIND_COUNTER accessibility projection, incremental diff, actions, resize bounds, and clean teardown" {
  let host = @app.VirtualHost::new_by_kind(
    @app.APP_KIND_COUNTER,
    width=420.0,
    height=320.0,
    scale_factor=1.0,
  ).unwrap()
  let tree = host.a11y_tree()

  // Initial frame produces full_reset patch & decodable A11yUpdateWire.
  let p0 = host.last_a11y_patch().unwrap()
  assert_true(p0.full_reset)
  assert_true(p0.upserts.length() >= 5)
  let wire0 = host.last_a11y_update_wire().unwrap()
  let dec0 = @wire.decode_a11y_update(wire0).unwrap()
  assert_true(dec0.is_full_reset())
  assert_eq(dec0.upserts.length(), p0.upserts.length())
  assert_eq(dec0.root_id, tree.root_id().raw())

  let counter_lbl = find_exposed_by_role_and_name(
    host,
    @a11y.A11yRole::Group,
    "Counter",
  ).unwrap()
  assert_eq(counter_lbl.value, "Count: 0")
  let inc_btn = find_exposed_by_role_and_name(
    host,
    @a11y.A11yRole::Button,
    "Increment",
  ).unwrap()
  let theme_btn = find_exposed_by_role_and_name(
    host,
    @a11y.A11yRole::Button,
    "Theme",
  ).unwrap()
  assert_false(theme_btn.is_checked())
  // Counter Increment button is at (16, 56, 160, 40) per counter_app_root geometry.
  a11y_assert_rect_near(
    inc_btn.bounds,
    @locus.Rect::new(16.0, 56.0, 160.0, 40.0),
  )

  // Idle frame produces strictly 0 accessibility patches.
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  let p_idle = host.last_a11y_patch().unwrap()
  assert_true(p_idle.is_empty())
  assert_eq(p_idle.upserts.length(), 0)
  assert_eq(p_idle.removed.length(), 0)

  // Assistive Press on Increment updates counter label with O(1) patch.
  ignore(host.send_a11y_action(inc_btn.id, @a11y.A11yAction::Press).unwrap())
  let p_inc = host.last_a11y_patch().unwrap()
  assert_eq(p_inc.removed.length(), 0)
  assert_true(p_inc.upserts.length() >= 1 && p_inc.upserts.length() <= 2)
  assert_eq(tree.published_snapshot(counter_lbl.id).unwrap().value, "Count: 1")

  // Assistive Press on Theme toggles checked state with zero layout patches & O(1) a11y upsert.
  ignore(host.send_a11y_action(theme_btn.id, @a11y.A11yAction::Press).unwrap())
  assert_eq(host.last_stats().layout_patches, 0)
  assert_eq(host.last_stats().text_measure_calls, 0)
  let p_theme = host.last_a11y_patch().unwrap()
  assert_eq(p_theme.removed.length(), 0)
  assert_eq(p_theme.upserts.length(), 1)
  assert_true(tree.published_snapshot(theme_btn.id).unwrap().is_checked())

  // Assistive Focus transfers focus with <= 2 upserts and ordered focus notifications.
  ignore(tree.drain_focus_notifications())
  ignore(host.send_a11y_action(inc_btn.id, @a11y.A11yAction::Focus).unwrap())
  let p_f1 = host.last_a11y_patch().unwrap()
  assert_true(p_f1.focus_changed)
  assert_eq(p_f1.upserts.length(), 1)
  assert_eq(tree.focused_id(), inc_btn.id)
  ignore(host.send_a11y_action(theme_btn.id, @a11y.A11yAction::Focus).unwrap())
  let p_f2 = host.last_a11y_patch().unwrap()
  assert_true(p_f2.focus_changed)
  assert_eq(p_f2.upserts.length(), 2)
  assert_eq(tree.focused_id(), theme_btn.id)
  let notifs = tree.drain_focus_notifications()
  assert_eq(notifs.length(), 2)
  assert_eq(notifs[0].current, inc_btn.id)
  assert_eq(notifs[1].previous, inc_btn.id)
  assert_eq(notifs[1].current, theme_btn.id)

  // Window Resize updates root Window bounds cleanly.
  ignore(
    host
    .send_event(
      @wire.HostEvent::Resize(width=640.0, height=480.0, scale_factor=2.0),
    )
    .unwrap(),
  )
  a11y_assert_rect_near(
    tree.published_snapshot(tree.root_id()).unwrap().bounds,
    @locus.Rect::new(0.0, 0.0, 640.0, 480.0),
  )

  // Strict no-next-frame teardown clears A11yTree and emits empty full_reset wire.
  ignore(host.close().unwrap())
  let teardown_wire = host.last_a11y_update_wire().unwrap()
  let dec_end = @wire.decode_a11y_update(teardown_wire).unwrap()
  assert_true(dec_end.is_full_reset())
  assert_eq(dec_end.root_id, 0)
  assert_eq(dec_end.upserts.length(), 0)
  assert_eq(tree.node_count(), 0)
  assert_true(tree.diagnostics().is_clean())
  assert_true(host.diagnostics().session.a11y_clean)
  assert_true(host.diagnostics().is_all_strictly_clean())
}

///|
test "APP_KIND_WORKSPACE all 13 roles, 5 actions, R-03 100k constant bound, world bounds, and modal isolation" {
  let host = @app.VirtualHost::new_by_kind(
    @app.APP_KIND_WORKSPACE,
    width=960.0,
    height=600.0,
    scale_factor=1.0,
  ).unwrap()
  let session = host.app_session()
  let tree = host.a11y_tree()
  let fm = session.focus_manager()
  let sg = session.scene_graph()

  // R-03: 100,000-row table exposes logical row_count == 100000 while keeping
  // alive accessibility nodes strictly bounded by viewport + overscan + pinned (<= 160).
  let table_snap = find_exposed_by_role_and_name(
    host,
    @a11y.A11yRole::Table,
    "Workspace Table",
  ).unwrap()
  assert_eq(table_snap.row_count, 100000)
  assert_eq(table_snap.col_count, 3)
  assert_true(
    table_snap.bounds.width() > 300.0 && table_snap.bounds.height() > 200.0,
  )
  let row0_snap = find_exposed_by_role_and_name(
    host,
    @a11y.A11yRole::Row,
    "Row #0",
  ).unwrap()
  a11y_assert_rect_near(
    row0_snap.bounds,
    @locus.Rect::new(228.0, 64.0, 590.0, 36.0),
  )
  assert_true(tree.node_count() > 20 && tree.node_count() <= 160)
  assert_true(count_exposed_by_role(host, @a11y.A11yRole::Window) == 1)
  assert_true(count_exposed_by_role(host, @a11y.A11yRole::SplitGroup) == 1)
  assert_true(count_exposed_by_role(host, @a11y.A11yRole::List) == 1)
  assert_true(count_exposed_by_role(host, @a11y.A11yRole::TreeItem) == 11)
  assert_true(count_exposed_by_role(host, @a11y.A11yRole::Group) >= 3)
  assert_true(count_exposed_by_role(host, @a11y.A11yRole::Table) == 1)
  assert_true(count_exposed_by_role(host, @a11y.A11yRole::Row) >= 10)
  assert_true(count_exposed_by_role(host, @a11y.A11yRole::Cell) >= 30)
  assert_true(count_exposed_by_role(host, @a11y.A11yRole::TextField) >= 5)
  assert_true(count_exposed_by_role(host, @a11y.A11yRole::Button) >= 9)

  // Idle frame & caret blink produce 0 a11y patches.
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  let p_idle = host.last_a11y_patch().unwrap()
  assert_true(p_idle.is_empty())
  assert_eq(p_idle.upserts.length(), 0)
  assert_eq(p_idle.removed.length(), 0)

  // O(|Δ_a11y|) focus transfer between toolbar buttons produces <= 2 upserts & 0 removes.
  let btn_modal = find_exposed_by_role_and_name(
    host,
    @a11y.A11yRole::Button,
    "Modal",
  ).unwrap()
  let btn_reorder = find_exposed_by_role_and_name(
    host,
    @a11y.A11yRole::Button,
    "Reorder",
  ).unwrap()
  let btn_menu = find_exposed_by_role_and_name(
    host,
    @a11y.A11yRole::Button,
    "Menu",
  ).unwrap()
  ignore(host.send_a11y_action(btn_modal.id, @a11y.A11yAction::Focus).unwrap())
  let pf1 = host.last_a11y_patch().unwrap()
  assert_true(pf1.focus_changed)
  assert_eq(pf1.upserts.length(), 1)
  assert_eq(pf1.removed.length(), 0)

  ignore(
    host.send_a11y_action(btn_reorder.id, @a11y.A11yAction::Focus).unwrap(),
  )
  let pf2 = host.last_a11y_patch().unwrap()
  assert_true(pf2.focus_changed)
  assert_eq(pf2.upserts.length(), 2)
  assert_eq(pf2.removed.length(), 0)

  // Single button label update produces strictly 1 upsert, 0 removes.
  assert_true(tree.set_name(btn_reorder.id, "Reorder Rows"))
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  let plabel = host.last_a11y_patch().unwrap()
  assert_eq(plabel.upserts.length(), 1)
  assert_eq(plabel.removed.length(), 0)
  assert_eq(
    tree.published_snapshot(btn_reorder.id).unwrap().name,
    "Reorder Rows",
  )

  // Action 1 & 2: Focus + SetValue (with embedded NUL and Emoji surrogate pair) on Editor #0.
  let editor0 = find_exposed_by_role_and_name(
    host,
    @a11y.A11yRole::TextField,
    "Editor #0",
  ).unwrap()
  assert_eq(editor0.value, "Hello")
  ignore(host.send_a11y_action(editor0.id, @a11y.A11yAction::Focus).unwrap())
  assert_eq(tree.focused_id(), editor0.id)
  ignore(host.send_event(@wire.HostEvent::CaretBlinkTick).unwrap())
  assert_true(host.last_a11y_patch().unwrap().is_empty())

  let payload_utf16 = "A\u{0000}😀!"
  ignore(
    host
    .send_a11y_action(editor0.id, @a11y.A11yAction::SetValue(payload_utf16))
    .unwrap(),
  )
  let ed0_after = tree.published_snapshot(editor0.id).unwrap()
  assert_eq(ed0_after.value, payload_utf16)
  assert_eq(ed0_after.selection_start, 5)
  assert_eq(ed0_after.selection_end, 5)
  assert_eq(host.query_workspace_snapshot().unwrap().editor_text, payload_utf16)

  // Verify world bounds of Editor #0 match SceneGraph::local_to_world_rect precisely.
  let ed0_fid = fm.focused().unwrap()
  let ed0_scene = fm.node_scene_node(ed0_fid).unwrap()
  let ed0_local = sg.rect(ed0_scene).unwrap()
  let ed0_expected = sg
    .local_to_world_rect(
      ed0_scene,
      @locus.Rect::new(0.0, 0.0, ed0_local.width(), ed0_local.height()),
    )
    .unwrap()
  a11y_assert_rect_near(ed0_after.bounds, ed0_expected)

  // Action 3: Press on odd row Inspect #1 button updates status text.
  let inspect1 = find_exposed_by_role_and_name(
    host,
    @a11y.A11yRole::Button,
    "Inspect #1",
  ).unwrap()
  ignore(host.send_a11y_action(inspect1.id, @a11y.A11yAction::Press).unwrap())
  let status_lbl = find_exposed_by_role_and_name(
    host,
    @a11y.A11yRole::Group,
    "Workspace Status",
  ).unwrap()
  assert_true(status_lbl.value.contains("Inspect: 1"))

  // Action 4: ExpandCollapse on Archive TreeItem expands 11 -> 24 and collapses back -> 11.
  let archive_item = find_exposed_by_role_and_name(
    host,
    @a11y.A11yRole::TreeItem,
    "Archive",
  ).unwrap()
  assert_false(archive_item.is_expanded())
  ignore(
    host
    .send_a11y_action(archive_item.id, @a11y.A11yAction::ExpandCollapse)
    .unwrap(),
  )
  assert_true(tree.published_snapshot(archive_item.id).unwrap().is_expanded())
  assert_eq(host.query_workspace_snapshot().unwrap().tree_visible_count, 24)
  assert_eq(
    find_exposed_by_role_and_name(host, @a11y.A11yRole::List, "Navigation Tree").unwrap().row_count,
    24,
  )
  assert_true(tree.node_count() <= 160)
  ignore(
    host
    .send_a11y_action(archive_item.id, @a11y.A11yAction::ExpandCollapse)
    .unwrap(),
  )
  assert_false(tree.published_snapshot(archive_item.id).unwrap().is_expanded())
  assert_eq(host.query_workspace_snapshot().unwrap().tree_visible_count, 11)

  // Context Menu roles (Menu + MenuItem) open, expose, execute Press, and unmount cleanly.
  ignore(host.send_a11y_action(btn_menu.id, @a11y.A11yAction::Press).unwrap())
  assert_true(host.query_workspace_snapshot().unwrap().context_menu_open)
  assert_eq(count_exposed_by_role(host, @a11y.A11yRole::Menu), 1)
  assert_eq(count_exposed_by_role(host, @a11y.A11yRole::MenuItem), 3)
  let pin_item = find_exposed_by_role_and_name(
    host,
    @a11y.A11yRole::MenuItem,
    "Pin Active Row",
  ).unwrap()
  ignore(host.send_a11y_action(pin_item.id, @a11y.A11yAction::Press).unwrap())
  assert_false(host.query_workspace_snapshot().unwrap().context_menu_open)
  assert_eq(
    host.query_workspace_snapshot().unwrap().last_menu_action,
    "pin-row",
  )
  assert_eq(count_exposed_by_role(host, @a11y.A11yRole::Menu), 0)
  assert_eq(count_exposed_by_role(host, @a11y.A11yRole::MenuItem), 0)

  // Scroll 100,000-row table far down (row 50000): constant node bound <= 160 & world bounds move.
  let before_scroll_y = ed0_after.bounds.y()
  ignore(
    host
    .send_event(
      @wire.HostEvent::WorkspaceAction(
        action=@wire.WORKSPACE_ACTION_SCROLL_TABLE_TO_ROW,
        arg0=50000,
        arg1=0,
      ),
    )
    .unwrap(),
  )
  assert_true(
    host.query_workspace_snapshot().unwrap().table_scroll_y > 1700000.0,
  )
  assert_true(tree.node_count() <= 160)
  let row50000 = find_exposed_by_role_and_name(
    host,
    @a11y.A11yRole::Row,
    "Row #50000",
  ).unwrap()
  assert_eq(row50000.row_index, 50000)

  // Action 5: ScrollIntoView on pinned Editor #0 scrolls back to row 0 and restores bounds.
  ignore(
    host.send_a11y_action(editor0.id, @a11y.A11yAction::ScrollIntoView).unwrap(),
  )
  a11y_assert_near(host.query_workspace_snapshot().unwrap().table_scroll_y, 0.0)
  a11y_assert_near(
    tree.published_snapshot(editor0.id).unwrap().bounds.y(),
    before_scroll_y,
  )

  // SplitPane drag shifts right pane button world X by +40px and updates a11y bounds.
  let modal_x_before = tree.published_snapshot(btn_modal.id).unwrap().bounds.x()
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerDown(
        pointer_id=0,
        x=224.0,
        y=200.0,
        button=@locus.MouseButton::Left,
        click_count=1,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerMove(pointer_id=0, x=264.0, y=200.0, modifiers=0),
    )
    .unwrap(),
  )
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerUp(
        pointer_id=0,
        x=264.0,
        y=200.0,
        button=@locus.MouseButton::Left,
        click_count=1,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  let modal_x_after = tree.published_snapshot(btn_modal.id).unwrap().bounds.x()
  a11y_assert_near(modal_x_after - modal_x_before, 40.0)

  // Modal FocusTrap isolation & exact focus notification ordering.
  ignore(host.send_a11y_action(btn_modal.id, @a11y.A11yAction::Focus).unwrap())
  assert_eq(tree.focused_id(), btn_modal.id)
  ignore(tree.drain_focus_notifications())

  // Open modal via assistive Press on Modal button.
  ignore(host.send_a11y_action(btn_modal.id, @a11y.A11yAction::Press).unwrap())
  assert_true(host.query_workspace_snapshot().unwrap().modal_open)
  let dialog_snap = find_exposed_by_role_and_name(
    host,
    @a11y.A11yRole::Dialog,
    "Confirm Dialog",
  ).unwrap()
  assert_true(dialog_snap.is_modal())
  assert_eq(tree.active_modal_root(), Some(dialog_snap.id))
  assert_eq(tree.effective_children(tree.root_id(), focus=fm), [dialog_snap.id])
  // Background controls are hidden from exposed tree AND reject assistive actions!
  assert_false(tree.is_exposed(btn_modal.id, focus=fm))
  assert_false(tree.is_exposed(btn_reorder.id, focus=fm))
  assert_false(tree.is_exposed(inspect1.id, focus=fm))
  assert_true(
    find_exposed_by_role_and_name(host, @a11y.A11yRole::Button, "Modal") is None,
  )
  let clicks_before_blocked = host.query_workspace_snapshot().unwrap().active_row_index
  ignore(
    host.send_a11y_action(btn_reorder.id, @a11y.A11yAction::Press).unwrap(),
  )
  assert_eq(
    host.query_workspace_snapshot().unwrap().active_row_index,
    clicks_before_blocked,
  )

  let confirm_btn = find_exposed_by_role_and_name(
    host,
    @a11y.A11yRole::Button,
    "Confirm",
  ).unwrap()
  a11y_assert_rect_near(
    dialog_snap.bounds,
    @locus.Rect::new(320.0, 225.0, 320.0, 150.0),
  )
  a11y_assert_rect_near(
    confirm_btn.bounds,
    @locus.Rect::new(360.0, 321.0, 108.0, 34.0),
  )
  assert_eq(tree.focused_id(), confirm_btn.id)
  assert_true(confirm_btn.is_focused())

  // Press Confirm closes modal, restores background controls & restores focus to Modal button.
  ignore(
    host.send_a11y_action(confirm_btn.id, @a11y.A11yAction::Press).unwrap(),
  )
  assert_false(host.query_workspace_snapshot().unwrap().modal_open)
  assert_eq(host.query_workspace_snapshot().unwrap().modal_confirm_count, 1)
  assert_eq(tree.active_modal_root(), None)
  assert_true(tree.is_exposed(btn_modal.id, focus=fm))
  assert_true(tree.is_exposed(btn_reorder.id, focus=fm))
  assert_eq(tree.focused_id(), btn_modal.id)

  let modal_notifs = tree.drain_focus_notifications()
  assert_eq(modal_notifs.length(), 2)
  assert_eq(modal_notifs[0].previous, btn_modal.id)
  assert_eq(modal_notifs[0].current, confirm_btn.id)
  assert_eq(modal_notifs[1].previous, confirm_btn.id)
  assert_eq(modal_notifs[1].current, btn_modal.id)

  // Teardown strictly clean across every subsystem.
  ignore(host.close().unwrap())
  assert_eq(tree.node_count(), 0)
  assert_true(tree.diagnostics().is_clean())
  assert_true(host.diagnostics().session.a11y_clean)
  assert_true(host.diagnostics().is_all_strictly_clean())
}

///|
test "REQ-05: AppSession take_pending_a11y_update_wire drains focus notifications and long sessions stay bounded" {
  let host = @app.VirtualHost::new_by_kind(
    @app.APP_KIND_COUNTER,
    width=420.0,
    height=320.0,
    scale_factor=1.0,
  ).unwrap()
  let session = host.app_session()
  let tree = host.a11y_tree()
  let inc_btn = find_exposed_by_role_and_name(
    host,
    @a11y.A11yRole::Button,
    "Increment",
  ).unwrap()
  let theme_btn = find_exposed_by_role_and_name(
    host,
    @a11y.A11yRole::Button,
    "Theme",
  ).unwrap()

  // Initial frame update wire is present; consuming it leaves notifications empty.
  assert_true(session.take_pending_a11y_update_wire() is Some(_))
  assert_eq(tree.focus_notifications().length(), 0)

  // 100 rapid focus switches without host draining: notifications stay capped at A11Y_MAX_FOCUS_NOTIFICATIONS.
  for i = 0; i < 100; i = i + 1 {
    let target = if i % 2 == 0 { inc_btn.id } else { theme_btn.id }
    ignore(host.send_a11y_action(target, @a11y.A11yAction::Focus).unwrap())
  }
  assert_eq(
    tree.focus_notifications().length(),
    @a11y.A11Y_MAX_FOCUS_NOTIFICATIONS,
  )
  assert_eq(
    tree.diagnostics().focus_notifications,
    @a11y.A11Y_MAX_FOCUS_NOTIFICATIONS,
  )

  // Consuming pending a11y update wire drains focus notifications to zero.
  assert_true(session.take_pending_a11y_update_wire() is Some(_))
  assert_eq(tree.focus_notifications().length(), 0)
  assert_eq(tree.diagnostics().focus_notifications, 0)
  // Second call with no new delta returns None.
  assert_true(session.take_pending_a11y_update_wire() is None)

  // Queue one more notification and close without draining: teardown clears to zero.
  ignore(host.send_a11y_action(inc_btn.id, @a11y.A11yAction::Focus).unwrap())
  assert_eq(tree.focus_notifications().length(), 1)
  assert_eq(tree.diagnostics().focus_notifications, 1)
  ignore(host.close().unwrap())
  assert_eq(tree.focus_notifications().length(), 0)
  assert_eq(tree.diagnostics().focus_notifications, 0)
  assert_true(tree.diagnostics().is_clean())
  assert_true(host.diagnostics().session.a11y_clean)
  assert_true(host.diagnostics().is_all_strictly_clean())
}
