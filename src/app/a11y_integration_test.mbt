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

///|
test "M-04 a11y_id end-to-end across BoxBuilder, ButtonBuilder, TextBuilder, text_editor, ordering, and PRMA wire" {
  let clicks_ref : Ref[Int32] = Ref(0)
  let box_after_ref : Ref[@a11y.A11yNodeId] = Ref(@a11y.A11yNodeId::none())
  let box_before_ref : Ref[@a11y.A11yNodeId] = Ref(@a11y.A11yNodeId::none())
  let box_only_ref : Ref[@a11y.A11yNodeId] = Ref(@a11y.A11yNodeId::none())
  let box_cleared_ref : Ref[@a11y.A11yNodeId] = Ref(@a11y.A11yNodeId::none())
  let txt_after_ref : Ref[@a11y.A11yNodeId] = Ref(@a11y.A11yNodeId::none())
  let txt_before_ref : Ref[@a11y.A11yNodeId] = Ref(@a11y.A11yNodeId::none())
  let txt_only_ref : Ref[@a11y.A11yNodeId] = Ref(@a11y.A11yNodeId::none())
  let btn_after_ref : Ref[@a11y.A11yNodeId] = Ref(@a11y.A11yNodeId::none())
  let btn_before_ref : Ref[@a11y.A11yNodeId] = Ref(@a11y.A11yNodeId::none())
  let btn_only_ref : Ref[@a11y.A11yNodeId] = Ref(@a11y.A11yNodeId::none())
  let ed_tagged_ref : Ref[@a11y.A11yNodeId] = Ref(@a11y.A11yNodeId::none())
  let ed_default_ref : Ref[@a11y.A11yNodeId] = Ref(@a11y.A11yNodeId::none())
  let count_atom_ref : Ref[@delta.Atom[Int32]?] = Ref(None)

  let unicode_editor_id = "editor-中文-🚀\u{0000}1"

  let root : (@app.ViewCtx) -> Unit = ctx => {
    let count = ctx.atom(0)
    count_atom_ref.val = Some(count)

    // 1. BoxBuilder: .a11y(...) then .a11y_id(...)
    let b_after = @app.box(ctx)
      ..a11y(role=@a11y.A11yRole::Group, name="Box After")
      .a11y_id("box.after")
      ..children(c => {
        // 2. BoxBuilder: .a11y_id(...) before .a11y(...)
        let b_before = @app.box(c)
          .a11y_id("box.before")
          ..a11y(role=@a11y.A11yRole::Group, name="Box Before")
          .handle()
        box_before_ref.val = b_before.a11y_node()

        // 3. BoxBuilder: .a11y_id(...) alone (no explicit .a11y(...)), parenting child
        let b_only = @app.box(c)
          .a11y_id("box.only")
          ..children(sub => {
            // 4. TextBuilder: .a11y(...) then .a11y_id(...)
            let t_after = @app.text(sub, () => "Val=" + count.get().to_string())
              ..a11y(name="Text After")
              .a11y_id("text.after")
              .handle()
            txt_after_ref.val = t_after.a11y_node()

            // 5. TextBuilder: .a11y_id(...) before .a11y(...)
            let t_before = @app.text(sub, () => "Before=" + count.get().to_string())
              .a11y_id("text.before")
              ..a11y(name="Text Before")
              .handle()
            txt_before_ref.val = t_before.a11y_node()

            // 6. TextBuilder: .a11y_id(...) alone
            let t_only = @app.text(sub, () => "Only=" + count.get().to_string())
              .a11y_id("text.only")
              .handle()
            txt_only_ref.val = t_only.a11y_node()
          })
          .handle()
        box_only_ref.val = b_only.a11y_node()

        // 7. BoxBuilder: .a11y_id(...) then cleared to ""
        let b_cleared = @app.box(c)
          ..a11y(name="Box Cleared")
          .a11y_id("temp.id")
          .a11y_id("")
          .handle()
        box_cleared_ref.val = b_cleared.a11y_node()

        // 8. ButtonBuilder: .a11y(...) then .a11y_id(...)
        let bt_after = @app.button(c, () => "Btn After")
          ..a11y()
          .a11y_id("btn.after")
          .handle()
        btn_after_ref.val = bt_after.a11y_node()

        // 9. ButtonBuilder: .a11y_id(...) before .a11y(...)
        let bt_before = @app.button(c, () => "Btn Before " + count.get().to_string())
          .a11y_id("btn.before")
          ..a11y()
          .handle()
        btn_before_ref.val = bt_before.a11y_node()

        // 10. ButtonBuilder: .a11y_id(...) alone with on_click
        let bt_only = @app.button(c, () => "Btn Only")
          ..on_click(() => {
            clicks_ref.val = clicks_ref.val + 1
            count.update(n => n + 1)
          })
          .a11y_id("btn.only")
          .handle()
        btn_only_ref.val = bt_only.a11y_node()

        // 11. text_editor with Unicode/surrogate/NUL a11y_id and default empty a11y_id
        let ed_tagged = @app.text_editor(
          c,
          initial_text="hello",
          a11y_name="Tagged Editor",
          a11y_id=unicode_editor_id,
        )
        ed_tagged_ref.val = ed_tagged.a11y_id
        let ed_default = @app.text_editor(c, initial_text="plain")
        ed_default_ref.val = ed_default.a11y_id
      })
      .handle()
    box_after_ref.val = b_after.a11y_node()
  }

  let host = @app.VirtualHost::new(root, width=640.0, height=480.0)
  let tree = host.a11y_tree()

  // Verify every builder registered and propagated its exact identifier.
  assert_eq(tree.published_snapshot(box_after_ref.val).unwrap().identifier, "box.after")
  assert_eq(tree.published_snapshot(box_before_ref.val).unwrap().identifier, "box.before")
  assert_eq(tree.published_snapshot(box_before_ref.val).unwrap().name, "Box Before")
  assert_eq(tree.published_snapshot(box_only_ref.val).unwrap().identifier, "box.only")
  assert_eq(tree.published_snapshot(box_cleared_ref.val).unwrap().identifier, "")
  assert_eq(tree.published_snapshot(txt_after_ref.val).unwrap().identifier, "text.after")
  assert_eq(tree.published_snapshot(txt_after_ref.val).unwrap().parent_id, box_only_ref.val)
  assert_eq(tree.published_snapshot(txt_before_ref.val).unwrap().identifier, "text.before")
  assert_eq(tree.published_snapshot(txt_before_ref.val).unwrap().name, "Text Before")
  assert_eq(tree.published_snapshot(txt_only_ref.val).unwrap().identifier, "text.only")
  assert_eq(tree.published_snapshot(txt_only_ref.val).unwrap().value, "Only=0")
  assert_eq(tree.published_snapshot(btn_after_ref.val).unwrap().identifier, "btn.after")
  assert_eq(tree.published_snapshot(btn_before_ref.val).unwrap().identifier, "btn.before")
  assert_eq(tree.published_snapshot(btn_before_ref.val).unwrap().name, "Btn Before 0")
  assert_eq(tree.published_snapshot(btn_only_ref.val).unwrap().identifier, "btn.only")
  assert_eq(tree.published_snapshot(btn_only_ref.val).unwrap().name, "Btn Only")
  assert_eq(
    tree.published_snapshot(ed_tagged_ref.val).unwrap().identifier,
    unicode_editor_id,
  )
  assert_eq(tree.published_snapshot(ed_default_ref.val).unwrap().identifier, "")

  // Verify PRMA wire packet decodes all identifiers faithfully.
  let wire0 = host.last_a11y_update_wire().unwrap()
  let dec0 = @wire.decode_a11y_update(wire0).unwrap()
  let by_id : Map[Int32, String] = Map([])
  for rec in dec0.upserts {
    by_id[rec.node_id] = rec.identifier
  }
  assert_eq(by_id.get(box_after_ref.val.raw()), Some("box.after"))
  assert_eq(by_id.get(box_before_ref.val.raw()), Some("box.before"))
  assert_eq(by_id.get(box_only_ref.val.raw()), Some("box.only"))
  assert_eq(by_id.get(box_cleared_ref.val.raw()), Some(""))
  assert_eq(by_id.get(txt_only_ref.val.raw()), Some("text.only"))
  assert_eq(by_id.get(btn_only_ref.val.raw()), Some("btn.only"))
  assert_eq(by_id.get(ed_tagged_ref.val.raw()), Some(unicode_editor_id))
  assert_eq(by_id.get(ed_default_ref.val.raw()), Some(""))

  // Pressing the a11y_id-only button works and updates reactive text & button labels!
  ignore(host.send_a11y_action(btn_only_ref.val, @a11y.A11yAction::Press).unwrap())
  assert_eq(clicks_ref.val, 1)
  assert_eq(tree.published_snapshot(txt_only_ref.val).unwrap().value, "Only=1")
  assert_eq(tree.published_snapshot(btn_before_ref.val).unwrap().name, "Btn Before 1")

  // Dynamic A11yTree::set_identifier emits O(1) incremental PRMA update.
  assert_true(tree.set_identifier(btn_after_ref.val, "btn.after.dynamic"))
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  let p_dyn = host.last_a11y_patch().unwrap()
  assert_eq(p_dyn.upserts.length(), 1)
  assert_eq(p_dyn.upserts[0].id, btn_after_ref.val)
  assert_eq(p_dyn.upserts[0].identifier, "btn.after.dynamic")
  let dec_dyn = @wire.decode_a11y_update(host.last_a11y_update_wire().unwrap()).unwrap()
  assert_eq(dec_dyn.upserts.length(), 1)
  assert_eq(dec_dyn.upserts[0].identifier, "btn.after.dynamic")

  // Identical set_identifier produces empty patch.
  assert_true(tree.set_identifier(btn_after_ref.val, "btn.after.dynamic"))
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  assert_true(host.last_a11y_patch().unwrap().is_empty())

  // Clean teardown.
  ignore(host.close().unwrap())
  assert_true(host.diagnostics().is_all_strictly_clean())

  // Also verify built-in APP_KIND_COUNTER exposes expected identifiers & empty defaults.
  let counter_host = @app.VirtualHost::new_by_kind(
    @app.APP_KIND_COUNTER,
    width=420.0,
    height=320.0,
    scale_factor=1.0,
  ).unwrap()
  assert_eq(
    counter_host
    .a11y_tree()
    .published_snapshot(counter_host.a11y_tree().root_id())
    .unwrap()
    .identifier,
    "",
  )
  assert_eq(
    find_exposed_by_role_and_name(
      counter_host,
      @a11y.A11yRole::Group,
      "Counter App",
    )
    .unwrap()
    .identifier,
    "counter.root",
  )
  assert_eq(
    find_exposed_by_role_and_name(
      counter_host,
      @a11y.A11yRole::Group,
      "Counter",
    )
    .unwrap()
    .identifier,
    "counter.value",
  )
  assert_eq(
    find_exposed_by_role_and_name(
      counter_host,
      @a11y.A11yRole::Button,
      "Increment",
    )
    .unwrap()
    .identifier,
    "counter.increment",
  )
  assert_eq(
    find_exposed_by_role_and_name(
      counter_host,
      @a11y.A11yRole::Button,
      "Theme",
    )
    .unwrap()
    .identifier,
    "",
  )
  ignore(counter_host.close().unwrap())
  assert_true(counter_host.diagnostics().is_all_strictly_clean())
}
