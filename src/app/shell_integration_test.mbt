///|
fn decode_last_menu(host : @app.VirtualHost) -> @wire.MenuUpdateWire {
  let raw = host.last_menu_update_wire().unwrap()
  @wire.decode_menu_update(raw).unwrap()
}

///|
fn find_upsert_by_cmd(
  upserts : Array[@wire.MenuNodeRecordWire],
  cmd_id : Int32,
) -> @wire.MenuNodeRecordWire? {
  for rec in upserts {
    if rec.command_id == cmd_id {
      return Some(rec)
    }
  }
  None
}

///|
test "APP_KIND_WORKSPACE: declarative reactive menu sync, platform shortcuts, disabled/modal gating, and rebuild lifecycle" {
  let host = @app.VirtualHost::new_by_kind(
    @app.APP_KIND_WORKSPACE,
    width=1000.0,
    height=600.0,
  ).unwrap()

  // 1. Verify R-03 node budgets remain strictly within Q-05/Q-06 thresholds.
  let s0 = host.query_workspace_snapshot().unwrap()
  assert_eq(s0.tree_visible_count, 11)
  assert_true(s0.active_scopes < 900)
  assert_true(s0.active_layout_nodes < 350)
  assert_true(s0.active_scene_nodes < 400)
  assert_eq(s0.app_menu_command_count, 0)
  assert_eq(s0.last_app_menu_command_id, 0)
  assert_true(s0.menu_can_save)
  assert_false(s0.menu_auto_save_checked)
  assert_eq(s0.menu_rebuild_count, 0)

  // 2. Initial MenuUpdateWire is a full_reset with 3 root submenus & nested Export -> Export CSV.
  let init_menu = decode_last_menu(host)
  assert_true(init_menu.is_full_reset())
  assert_false(init_menu.is_modal_active())
  assert_eq(init_menu.root_ids.length(), 3)
  let save_rec0 = find_upsert_by_cmd(init_menu.upserts, @app.WORKSPACE_CMD_SAVE).unwrap()
  assert_true(save_rec0.is_enabled())
  assert_true(save_rec0.is_effective_enabled())
  assert_eq(save_rec0.shortcut_modifiers, @wire.MODIFIER_META)
  let auto_rec0 = find_upsert_by_cmd(
    init_menu.upserts,
    @app.WORKSPACE_CMD_TOGGLE_AUTO_SAVE,
  ).unwrap()
  assert_false(auto_rec0.is_checked())
  let export_rec0 = find_upsert_by_cmd(
    init_menu.upserts,
    @app.WORKSPACE_CMD_EXPORT_CSV,
  ).unwrap()
  assert_true(export_rec0.parent_id > 0)
  assert_true(export_rec0.is_effective_enabled())

  // 3. Idle tick emits empty MenuPatch (zero redundant menu traffic).
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  assert_true(host.last_menu_patch().unwrap().is_empty())

  // 4. Invoke enabled Save via MenuCommand & via macOS Cmd+S shortcut.
  let save_cmd = @shell.MenuCommandId::from_raw(@app.WORKSPACE_CMD_SAVE).unwrap()
  ignore(host.send_menu_command(save_cmd).unwrap())
  let s1 = host.query_workspace_snapshot().unwrap()
  assert_eq(s1.app_menu_command_count, 1)
  assert_eq(s1.last_app_menu_command_id, @app.WORKSPACE_CMD_SAVE)
  assert_eq(s1.last_menu_action, "app-save")

  ignore(
    host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_CHAR,
        key_arg=115, // 's'
        modifiers=@wire.MODIFIER_META,
        text="s",
      ),
    )
    .unwrap(),
  )
  assert_eq(host.query_workspace_snapshot().unwrap().app_menu_command_count, 2)

  // 5. Switch platform to Windows -> incremental MenuUpdate updates shortcuts to Ctrl.
  host.set_platform(@focus.PlatformKind::Windows)
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  let win_menu = decode_last_menu(host)
  assert_false(win_menu.is_full_reset())
  let save_win = find_upsert_by_cmd(win_menu.upserts, @app.WORKSPACE_CMD_SAVE).unwrap()
  assert_eq(save_win.shortcut_modifiers, @wire.MODIFIER_CTRL)
  ignore(
    host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_CHAR,
        key_arg=115,
        modifiers=@wire.MODIFIER_CTRL,
        text="s",
      ),
    )
    .unwrap(),
  )
  assert_eq(host.query_workspace_snapshot().unwrap().app_menu_command_count, 3)

  // 6. Reactive enabled=false emits O(1) incremental patch & blocks both MenuCommand and shortcut.
  ignore(
    host
    .send_event(
      @wire.HostEvent::WorkspaceAction(
        action=@wire.WORKSPACE_ACTION_TOGGLE_MENU_SAVE_ENABLED,
        arg0=-1,
        arg1=0,
      ),
    )
    .unwrap(),
  )
  let dis_menu = decode_last_menu(host)
  assert_false(dis_menu.is_full_reset())
  assert_eq(dis_menu.upserts.length(), 1)
  let save_dis = find_upsert_by_cmd(dis_menu.upserts, @app.WORKSPACE_CMD_SAVE).unwrap()
  assert_false(save_dis.is_enabled())
  assert_false(save_dis.is_effective_enabled())
  ignore(host.send_menu_command(save_cmd).unwrap())
  ignore(
    host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_CHAR,
        key_arg=115,
        modifiers=@wire.MODIFIER_CTRL,
        text="s",
      ),
    )
    .unwrap(),
  )
  assert_eq(host.query_workspace_snapshot().unwrap().app_menu_command_count, 3)

  // 7. Re-enable Save and toggle Auto-Save checkbox reactively.
  ignore(
    host
    .send_event(
      @wire.HostEvent::WorkspaceAction(
        action=@wire.WORKSPACE_ACTION_TOGGLE_MENU_SAVE_ENABLED,
        arg0=1,
        arg1=0,
      ),
    )
    .unwrap(),
  )
  let auto_cmd = @shell.MenuCommandId::from_raw(
    @app.WORKSPACE_CMD_TOGGLE_AUTO_SAVE,
  ).unwrap()
  ignore(host.send_menu_command(auto_cmd).unwrap())
  let chk_menu = decode_last_menu(host)
  assert_false(chk_menu.is_full_reset())
  let auto_on = find_upsert_by_cmd(
    chk_menu.upserts,
    @app.WORKSPACE_CMD_TOGGLE_AUTO_SAVE,
  ).unwrap()
  assert_true(auto_on.is_checked())
  assert_true(host.query_workspace_snapshot().unwrap().menu_auto_save_checked)

  // 8. Modal synergy: open modal via menu command -> modal-disabled items blocked, Dismiss Modal remains enabled!
  let open_modal_cmd = @shell.MenuCommandId::from_raw(
    @app.WORKSPACE_CMD_OPEN_MODAL,
  ).unwrap()
  let dismiss_modal_cmd = @shell.MenuCommandId::from_raw(
    @app.WORKSPACE_CMD_DISMISS_MODAL,
  ).unwrap()
  let new_item_cmd = @shell.MenuCommandId::from_raw(
    @app.WORKSPACE_CMD_NEW_ITEM,
  ).unwrap()
  let export_cmd = @shell.MenuCommandId::from_raw(
    @app.WORKSPACE_CMD_EXPORT_CSV,
  ).unwrap()
  ignore(host.send_menu_command(open_modal_cmd).unwrap())
  let s_modal = host.query_workspace_snapshot().unwrap()
  assert_true(s_modal.modal_open)
  let modal_menu = decode_last_menu(host)
  assert_true(modal_menu.is_modal_active())
  let count_in_modal = s_modal.app_menu_command_count

  // Blocked while modal active (direct command, nested Export submenu command, and shortcut)
  ignore(host.send_menu_command(new_item_cmd).unwrap())
  ignore(host.send_menu_command(export_cmd).unwrap())
  ignore(
    host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_CHAR,
        key_arg=110, // 'n'
        modifiers=@wire.MODIFIER_CTRL,
        text="n",
      ),
    )
    .unwrap(),
  )
  assert_eq(
    host.query_workspace_snapshot().unwrap().app_menu_command_count,
    count_in_modal,
  )

  // Exempt Dismiss Modal succeeds while modal is open and restores normal menu enablement.
  ignore(host.send_menu_command(dismiss_modal_cmd).unwrap())
  let s_after_modal = host.query_workspace_snapshot().unwrap()
  assert_false(s_after_modal.modal_open)
  assert_eq(s_after_modal.app_menu_command_count, count_in_modal + 1)
  let restored_menu = decode_last_menu(host)
  assert_false(restored_menu.is_modal_active())

  // Nested Export CSV works again once modal closes.
  ignore(host.send_menu_command(export_cmd).unwrap())
  assert_eq(
    host.query_workspace_snapshot().unwrap().last_app_menu_command_id,
    @app.WORKSPACE_CMD_EXPORT_CSV,
  )

  // 9. Repeated menu rebuild preserves reactive bindings & zero leaks.
  for _i = 0; _i < 5; _i = _i + 1 {
    ignore(
      host
      .send_event(
        @wire.HostEvent::WorkspaceAction(
          action=@wire.WORKSPACE_ACTION_REBUILD_MENU,
          arg0=0,
          arg1=0,
        ),
      )
      .unwrap(),
    )
  }
  let s_rebuilt = host.query_workspace_snapshot().unwrap()
  assert_eq(s_rebuilt.menu_rebuild_count, 5)
  assert_true(s_rebuilt.menu_auto_save_checked)
  assert_true(s_rebuilt.active_scopes < 900)
  // Toggle reactive checkbox after rebuild and confirm live binding works.
  ignore(
    host
    .send_event(
      @wire.HostEvent::WorkspaceAction(
        action=@wire.WORKSPACE_ACTION_TOGGLE_MENU_AUTO_SAVE,
        arg0=-1,
        arg1=0,
      ),
    )
    .unwrap(),
  )
  let rebuilt_patch = decode_last_menu(host)
  let auto_off = find_upsert_by_cmd(
    rebuilt_patch.upserts,
    @app.WORKSPACE_CMD_TOGGLE_AUTO_SAVE,
  ).unwrap()
  assert_false(auto_off.is_checked())

  // 10. Strict no-next-frame teardown emits empty full_reset MenuUpdate & leaves shell_clean == true.
  ignore(host.close().unwrap())
  let td_menu = decode_last_menu(host)
  assert_true(td_menu.is_full_reset())
  assert_eq(td_menu.root_ids.length(), 0)
  assert_eq(td_menu.upserts.length(), 0)
  let diag = host.diagnostics()
  assert_true(diag.session.shell_clean)
  assert_true(diag.is_all_strictly_clean())
}

///|
test "APP_KIND_WORKSPACE: rounded-rect & scroll-clipped DropDock routing, micro-damage highlight, Unicode/Emoji payloads, and modal occlusion" {
  let host = @app.VirtualHost::new_by_kind(
    @app.APP_KIND_WORKSPACE,
    width=1000.0,
    height=600.0,
  ).unwrap()

  let raw_paths = [
    "file:///tmp/测试目录/报告_😀.txt", "C:\\用户\\文档\\汇总_🎉.xlsx/",
  ]
  let expected_paths = [
    "/tmp/测试目录/报告_😀.txt", "C:/用户/文档/汇总_🎉.xlsx",
  ]
  let emoji_text = "你好🚀Prism😀中文"

  // 1. RoundedRect (r=24px) corner clip negative tests:
  //    (6, 390) and (214, 390) lie strictly inside drop-files card rect [4,216]x[388,468]
  //    but strictly outside DropDock's 24px rounded-rect clip (dist^2 = 808 > 576)!
  //    (6, 562) lies strictly inside drop-text card rect [4,216]x[480,564]
  //    but strictly outside DropDock's bottom-left 24px corner clip (dist^2 = 648 > 576)!
  for pt in [(6.0, 390.0), (214.0, 390.0), (6.0, 562.0)] {
    let (cx, cy) = pt
    ignore(
      host
      .send_event(
        @wire.HostEvent::DragEnter(
          x=cx,
          y=cy,
          allowed_effects=@wire.DROP_EFFECT_COPY | @wire.DROP_EFFECT_MOVE,
          data_kind=@wire.DRAG_DATA_FILES | @wire.DRAG_DATA_TEXT,
          modifiers=0,
          text=emoji_text,
          paths=raw_paths,
        ),
      )
      .unwrap(),
    )
    let fb = host.query_drag_feedback()
    assert_eq(fb.drop_effect, @shell.DropEffect::None)
    assert_true(fb.active_target_id.is_none())
  }
  ignore(host.send_event(@wire.HostEvent::DragLeave).unwrap())

  // 2. Enter visible drop-files at (110, 428) -> Copy + micro-damage highlight (0 layout, 0 text measure).
  ignore(
    host
    .send_event(
      @wire.HostEvent::DragEnter(
        x=110.0,
        y=428.0,
        allowed_effects=@wire.DROP_EFFECT_COPY | @wire.DROP_EFFECT_MOVE,
        data_kind=@wire.DRAG_DATA_FILES,
        modifiers=0,
        text="",
        paths=raw_paths,
      ),
    )
    .unwrap(),
  )
  let fb_files = host.query_drag_feedback()
  assert_true(fb_files.drag_active)
  assert_eq(fb_files.drop_effect, @shell.DropEffect::Copy)
  assert_true(fb_files.active_target_id.is_valid())
  let st_hl = host.last_stats()
  assert_eq(st_hl.layout_patches, 0)
  assert_eq(st_hl.text_measure_calls, 0)
  assert_eq(st_hl.damage_rect_count, 1)
  assert_true(st_hl.damage_area > 0.0 && st_hl.damage_area < 25000.0)

  // Mismatched data kind (text-only over drop-files) yields DropEffect::None.
  ignore(
    host
    .send_event(
      @wire.HostEvent::DragOver(
        x=110.0,
        y=428.0,
        allowed_effects=@wire.DROP_EFFECT_COPY | @wire.DROP_EFFECT_MOVE,
        data_kind=@wire.DRAG_DATA_TEXT,
        modifiers=0,
        text=emoji_text,
        paths=[],
      ),
    )
    .unwrap(),
  )
  assert_eq(host.query_drag_feedback().drop_effect, @shell.DropEffect::None)

  // Move to drop-text at (110, 522) with text -> Move.
  ignore(
    host
    .send_event(
      @wire.HostEvent::DragOver(
        x=110.0,
        y=522.0,
        allowed_effects=@wire.DROP_EFFECT_COPY | @wire.DROP_EFFECT_MOVE,
        data_kind=@wire.DRAG_DATA_TEXT,
        modifiers=0,
        text=emoji_text,
        paths=[],
      ),
    )
    .unwrap(),
  )
  let fb_text = host.query_drag_feedback()
  assert_eq(fb_text.drop_effect, @shell.DropEffect::Move)
  assert_true(fb_text.active_target_id.is_valid())
  assert_true(fb_text.active_target_id != fb_files.active_target_id)

  // DragLeave clears highlight with micro-damage and leaves subsequent IdleTick noop.
  ignore(host.send_event(@wire.HostEvent::DragLeave).unwrap())
  let fb_left = host.query_drag_feedback()
  assert_false(fb_left.drag_active)
  assert_eq(fb_left.drop_effect, @shell.DropEffect::None)
  assert_true(fb_left.active_target_id.is_none())
  let st_leave = host.last_stats()
  assert_eq(st_leave.layout_patches, 0)
  assert_true(st_leave.damage_area > 0.0 && st_leave.damage_area < 25000.0)
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  assert_true(host.last_stats().is_noop)

  // 3. Scroll-clipped drop-hidden negative at scroll_y=0, then positive after scroll_y=160!
  ignore(
    host
    .send_event(
      @wire.HostEvent::DragEnter(
        x=110.0,
        y=640.0,
        allowed_effects=@wire.DROP_EFFECT_COPY,
        data_kind=@wire.DRAG_DATA_FILES,
        modifiers=0,
        text="",
        paths=raw_paths,
      ),
    )
    .unwrap(),
  )
  assert_eq(host.query_drag_feedback().drop_effect, @shell.DropEffect::None)
  ignore(host.send_event(@wire.HostEvent::DragLeave).unwrap())

  ignore(
    host
    .send_event(
      @wire.HostEvent::WorkspaceAction(
        action=@wire.WORKSPACE_ACTION_SCROLL_DROP_DOCK,
        arg0=160,
        arg1=0,
      ),
    )
    .unwrap(),
  )
  assert_eq(host.query_workspace_snapshot().unwrap().drop_dock_scroll_y, 160.0)

  // Now drop-files sits at world y=[228, 308] (scrolled out of DropDock's top clip) -> ZERO hit!
  ignore(
    host
    .send_event(
      @wire.HostEvent::DragEnter(
        x=110.0,
        y=268.0,
        allowed_effects=@wire.DROP_EFFECT_COPY,
        data_kind=@wire.DRAG_DATA_FILES,
        modifiers=0,
        text="",
        paths=raw_paths,
      ),
    )
    .unwrap(),
  )
  assert_eq(host.query_drag_feedback().drop_effect, @shell.DropEffect::None)
  assert_true(host.query_drag_feedback().active_target_id.is_none())

  // Now drop-hidden sits at world y=[448, 532] (visible inside DropDock) -> hits & accepts drop!
  ignore(
    host
    .send_event(
      @wire.HostEvent::DragOver(
        x=110.0,
        y=490.0,
        allowed_effects=@wire.DROP_EFFECT_COPY,
        data_kind=@wire.DRAG_DATA_FILES,
        modifiers=0,
        text="",
        paths=raw_paths,
      ),
    )
    .unwrap(),
  )
  assert_eq(host.query_drag_feedback().drop_effect, @shell.DropEffect::Copy)
  ignore(
    host
    .send_event(
      @wire.HostEvent::DragDrop(
        x=110.0,
        y=490.0,
        allowed_effects=@wire.DROP_EFFECT_COPY,
        data_kind=@wire.DRAG_DATA_FILES,
        modifiers=0,
        text="",
        paths=raw_paths,
      ),
    )
    .unwrap(),
  )
  let fb_drop_files = host.query_drag_feedback()
  assert_false(fb_drop_files.drag_active)
  assert_true(fb_drop_files.last_drop_accepted)
  assert_eq(fb_drop_files.last_drop_effect, @shell.DropEffect::Copy)
  assert_eq(fb_drop_files.last_dropped_paths, expected_paths)
  let s_after_file_drop = host.query_workspace_snapshot().unwrap()
  assert_eq(s_after_file_drop.drop_count, 1)
  assert_eq(s_after_file_drop.last_drop_zone, "drop-hidden")

  // Scroll back to 0 and drop Emoji Unicode text onto drop-text at (110, 522).
  ignore(
    host
    .send_event(
      @wire.HostEvent::WorkspaceAction(
        action=@wire.WORKSPACE_ACTION_SCROLL_DROP_DOCK,
        arg0=0,
        arg1=0,
      ),
    )
    .unwrap(),
  )
  ignore(
    host
    .send_event(
      @wire.HostEvent::DragDrop(
        x=110.0,
        y=522.0,
        allowed_effects=@wire.DROP_EFFECT_MOVE,
        data_kind=@wire.DRAG_DATA_TEXT,
        modifiers=0,
        text=emoji_text,
        paths=[],
      ),
    )
    .unwrap(),
  )
  let fb_drop_text = host.query_drag_feedback()
  assert_true(fb_drop_text.last_drop_accepted)
  assert_eq(fb_drop_text.last_drop_effect, @shell.DropEffect::Move)
  assert_eq(fb_drop_text.last_dropped_text, emoji_text)
  assert_eq(host.query_workspace_snapshot().unwrap().drop_count, 2)
  assert_eq(host.query_workspace_snapshot().unwrap().last_drop_zone, "drop-text")

  // 4. Modal occlusion: open modal -> background drop-files zero penetration!
  ignore(
    host
    .send_event(
      @wire.HostEvent::WorkspaceAction(
        action=@wire.WORKSPACE_ACTION_OPEN_MODAL,
        arg0=0,
        arg1=0,
      ),
    )
    .unwrap(),
  )
  ignore(
    host
    .send_event(
      @wire.HostEvent::DragEnter(
        x=110.0,
        y=428.0,
        allowed_effects=@wire.DROP_EFFECT_COPY,
        data_kind=@wire.DRAG_DATA_FILES,
        modifiers=0,
        text="",
        paths=raw_paths,
      ),
    )
    .unwrap(),
  )
  assert_eq(host.query_drag_feedback().drop_effect, @shell.DropEffect::None)
  assert_true(host.query_drag_feedback().active_target_id.is_none())
  ignore(
    host
    .send_event(
      @wire.HostEvent::WorkspaceAction(
        action=@wire.WORKSPACE_ACTION_CLOSE_MODAL,
        arg0=0,
        arg1=0,
      ),
    )
    .unwrap(),
  )

  // 5. Strict teardown.
  ignore(host.close().unwrap())
  let diag = host.diagnostics()
  assert_true(diag.session.shell_clean)
  assert_true(diag.is_all_strictly_clean())
}

///|
test "MultiWindowVirtualHost: isolated menus and drag feedback across 2 workspace windows with zero-leak teardown" {
  let mw = @app.MultiWindowVirtualHost::new()
  let w1 = mw
    .open_window_by_kind(@app.APP_KIND_WORKSPACE, width=1000.0, height=600.0)
    .unwrap()
  let w2 = mw
    .open_window_by_kind(@app.APP_KIND_WORKSPACE, width=1000.0, height=600.0)
    .unwrap()

  // Toggle save disabled ONLY on w1; w2 remains enabled.
  ignore(
    mw
    .send_event(
      w1,
      @wire.HostEvent::WorkspaceAction(
        action=@wire.WORKSPACE_ACTION_TOGGLE_MENU_SAVE_ENABLED,
        arg0=-1,
        arg1=0,
      ),
    )
    .unwrap(),
  )
  assert_false(mw.runtime().query_workspace_snapshot(w1).unwrap().unwrap().menu_can_save)
  assert_true(mw.runtime().query_workspace_snapshot(w2).unwrap().unwrap().menu_can_save)

  // Drag over w2 drop-files while w1 stays idle.
  ignore(
    mw
    .send_event(
      w2,
      @wire.HostEvent::DragEnter(
        x=110.0,
        y=428.0,
        allowed_effects=@wire.DROP_EFFECT_COPY,
        data_kind=@wire.DRAG_DATA_FILES,
        modifiers=0,
        text="",
        paths=["/tmp/中文.txt"],
      ),
    )
    .unwrap(),
  )
  assert_false(mw.runtime().query_drag_feedback(w1).unwrap().drag_active)
  assert_true(mw.runtime().query_drag_feedback(w2).unwrap().drag_active)

  // Close w1 -> w1 window-clean & emits teardown MenuUpdate; w2 still active and working.
  ignore(mw.close_window(w1).unwrap())
  let d1 = mw.runtime().query_diagnostics(w1).unwrap()
  assert_true(d1.shell_clean)
  assert_true(d1.is_window_strictly_clean())
  let td1 = mw.runtime().take_pending_menu_update_wire(w1).unwrap().unwrap()
  let td1_dec = @wire.decode_menu_update(td1).unwrap()
  assert_true(td1_dec.is_full_reset())
  assert_eq(td1_dec.root_ids.length(), 0)

  // Close w2 -> entire shared runtime strictly clean!
  ignore(mw.close_window(w2).unwrap())
  let d2 = mw.runtime().query_diagnostics(w2).unwrap()
  assert_true(d2.shell_clean)
  assert_true(d2.is_strictly_clean())
  assert_true(mw.runtime().is_runtime_clean())
}
