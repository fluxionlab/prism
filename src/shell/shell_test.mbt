///|
fn make_box_visual(
  fill_rgb : UInt32,
  clip? : @locus.ClipShape = @locus.ClipShape::None,
) -> @locus.NodeVisual {
  let r = ((fill_rgb >> 16) & 0xFFU).reinterpret_as_int().to_double() / 255.0
  let g = ((fill_rgb >> 8) & 0xFFU).reinterpret_as_int().to_double() / 255.0
  let b = (fill_rgb & 0xFFU).reinterpret_as_int().to_double() / 255.0
  @locus.NodeVisual::from_box(
    @locus.BoxVisual::new(
      fill=@locus.Paint::solid(@locus.Color::from_rgb(r, g, b)),
    ),
    clip~,
  )
}

///|
test "MenuBar declarative hierarchy, O(|Delta|) reactive sync, platform shortcuts, and wire roundtrip" {
  let rt = @delta.Runtime::new()
  let scheduler = @delta.QueueScheduler::new()
  let menu = @shell.MenuBar::new(rt, scheduler~)
  let root_scope = rt.create_scope()

  let can_save = root_scope.with_scope(() => @delta.atom(rt, true))
  let auto_save = root_scope.with_scope(() => @delta.atom(rt, false))
  let save_title = root_scope.with_scope(() => @delta.atom(rt, "Save Workspace"))

  let cmd_new = @shell.MenuCommandId::from_raw(101).unwrap()
  let cmd_save = @shell.MenuCommandId::from_raw(102).unwrap()
  let cmd_export_csv = @shell.MenuCommandId::from_raw(103).unwrap()
  let cmd_auto_save = @shell.MenuCommandId::from_raw(201).unwrap()
  let cmd_open_modal = @shell.MenuCommandId::from_raw(301).unwrap()
  let cmd_dismiss_modal = @shell.MenuCommandId::from_raw(302).unwrap()

  let save_hits = Ref(0)
  let export_hits = Ref(0)
  let auto_save_hits = Ref(0)
  let open_modal_hits = Ref(0)
  let dismiss_modal_hits = Ref(0)

  let file_menu = menu.add_submenu("File", scope=root_scope)
  let new_item = menu.add_action(
    "New Item",
    cmd_new,
    parent=file_menu,
    shortcut=@focus.ShortcutCombo::primary(@focus.KeyCode::char("n")),
    on_command=() => (),
    scope=root_scope,
  )
  let save_item = menu.add_action(
    "Save Workspace",
    cmd_save,
    parent=file_menu,
    shortcut=@focus.ShortcutCombo::primary(@focus.KeyCode::char("s")),
    on_command=() => save_hits.val = save_hits.val + 1,
    scope=root_scope,
  )
  let sep_item = menu.add_separator(parent=file_menu, scope=root_scope)
  let export_menu = menu.add_submenu(
    "Export",
    parent=file_menu,
    scope=root_scope,
  )
  let export_csv_item = menu.add_action(
    "Export CSV",
    cmd_export_csv,
    parent=export_menu,
    shortcut=@focus.ShortcutCombo::primary(
      @focus.KeyCode::char("e"),
      shift=true,
    ),
    on_command=() => export_hits.val = export_hits.val + 1,
    scope=root_scope,
  )
  let view_menu = menu.add_submenu("View", scope=root_scope)
  let auto_save_item = menu.add_checkbox(
    "Toggle Auto-Save",
    cmd_auto_save,
    parent=view_menu,
    shortcut=@focus.ShortcutCombo::primary(@focus.KeyCode::char("k")),
    on_command=() => auto_save_hits.val = auto_save_hits.val + 1,
    scope=root_scope,
  )
  let window_menu = menu.add_submenu(
    "Window",
    disable_in_modal=false,
    scope=root_scope,
  )
  let open_modal_item = menu.add_action(
    "Open Confirm Dialog",
    cmd_open_modal,
    parent=window_menu,
    disable_in_modal=true,
    on_command=() => open_modal_hits.val = open_modal_hits.val + 1,
    scope=root_scope,
  )
  let dismiss_modal_item = menu.add_action(
    "Dismiss Modal",
    cmd_dismiss_modal,
    parent=window_menu,
    disable_in_modal=false,
    on_command=() => dismiss_modal_hits.val = dismiss_modal_hits.val + 1,
    scope=root_scope,
  )

  assert_true(new_item.is_valid())
  assert_true(sep_item.is_valid())
  assert_true(menu.bind_enabled(save_item, () => can_save.get(), scope=root_scope))
  assert_true(menu.bind_title(save_item, () => save_title.get(), scope=root_scope))
  assert_true(
    menu.bind_checked(auto_save_item, () => auto_save.get(), scope=root_scope),
  )
  // Separator cannot be bound or enabled
  assert_false(menu.bind_enabled(sep_item, () => true, scope=root_scope))
  assert_false(menu.bind_checked(save_item, () => true, scope=root_scope))

  // 1. Initial sync on macOS emits full_reset with all 11 items and encodes cleanly to PRMM v1
  let p1 = menu.sync(platform=@focus.PlatformKind::MacOS, modal_active=false)
  assert_true(p1.full_reset)
  assert_eq(p1.seq, 1)
  assert_eq(p1.root_ids, [file_menu, view_menu, window_menu])
  assert_eq(p1.upserts.length(), 11)
  assert_eq(p1.removed.length(), 0)
  let w1 = p1.to_wire()
  let b1 = @wire.encode_menu_update(w1).unwrap()
  assert_eq(@wire.decode_menu_update(b1), Ok(w1))
  let save_snap_mac = menu.published_snapshot(save_item).unwrap()
  assert_eq(save_snap_mac.shortcut_text, "Cmd+S")
  assert_eq(save_snap_mac.shortcut_modifiers, @wire.MODIFIER_META)
  assert_true(save_snap_mac.enabled)
  assert_true(save_snap_mac.effective_enabled)
  let export_snap_mac = menu.published_snapshot(export_csv_item).unwrap()
  assert_eq(export_snap_mac.shortcut_text, "Shift+Cmd+E")
  assert_eq(
    export_snap_mac.shortcut_modifiers,
    @wire.MODIFIER_META | @wire.MODIFIER_SHIFT,
  )

  // 2. Idle sync produces empty patch without advancing seq
  let p_idle = menu.sync(platform=@focus.PlatformKind::MacOS, modal_active=false)
  assert_true(p_idle.is_empty())
  assert_eq(p_idle.seq, 1)

  // 3. Reactive toggle of `can_save` emits O(1) patch with ONLY `save_item`
  can_save.set(false)
  scheduler.flush()
  let p2 = menu.sync(platform=@focus.PlatformKind::MacOS, modal_active=false)
  assert_false(p2.full_reset)
  assert_eq(p2.seq, 2)
  assert_eq(p2.upserts.length(), 1)
  assert_eq(p2.upserts[0].id, save_item)
  assert_false(p2.upserts[0].enabled)
  assert_false(p2.upserts[0].effective_enabled)
  let b2 = @wire.encode_menu_update(p2.to_wire()).unwrap()
  assert_eq(@wire.decode_menu_update(b2), Ok(p2.to_wire()))

  // Disabled item is reliably intercepted by both command dispatch and shortcut dispatch
  assert_false(menu.can_invoke_command(cmd_save, modal_active=false))
  assert_false(menu.dispatch_command(cmd_save, modal_active=false))
  assert_false(
    menu.dispatch_shortcut(
      @focus.PlatformKind::MacOS,
      @focus.KeyEvent::down(
        @focus.KeyCode::char("s"),
        modifiers=@locus.KeyModifiers::new(meta=true),
      ),
      modal_active=false,
    ),
  )
  assert_eq(save_hits.val, 0)

  // Re-enable `can_save` and update title + checkbox reactively
  can_save.set(true)
  save_title.set("Save Workspace*")
  auto_save.set(true)
  scheduler.flush()
  let p3 = menu.sync(platform=@focus.PlatformKind::MacOS, modal_active=false)
  assert_eq(p3.upserts.length(), 2)
  assert_true(menu.published_snapshot(save_item).unwrap().effective_enabled)
  assert_eq(
    menu.published_snapshot(save_item).unwrap().title,
    "Save Workspace*",
  )
  assert_true(menu.published_snapshot(auto_save_item).unwrap().checked)
  assert_true(menu.dispatch_command(cmd_save, modal_active=false))
  assert_true(
    menu.dispatch_shortcut(
      @focus.PlatformKind::MacOS,
      @focus.KeyEvent::down(
        @focus.KeyCode::char("s"),
        modifiers=@locus.KeyModifiers::new(meta=true),
      ),
      modal_active=false,
    ),
  )
  assert_eq(save_hits.val, 2)
  assert_true(menu.dispatch_command(cmd_auto_save, modal_active=false))
  assert_eq(auto_save_hits.val, 1)

  // 4. Platform switch MacOS -> Windows updates ONLY items with shortcuts (4 items)
  let p_win = menu.sync(
    platform=@focus.PlatformKind::Windows,
    modal_active=false,
  )
  assert_eq(p_win.upserts.length(), 4)
  let save_snap_win = menu.published_snapshot(save_item).unwrap()
  assert_eq(save_snap_win.shortcut_text, "Ctrl+S")
  assert_eq(save_snap_win.shortcut_modifiers, @wire.MODIFIER_CTRL)
  assert_eq(
    menu.published_snapshot(export_csv_item).unwrap().shortcut_text,
    "Ctrl+Shift+E",
  )
  // Windows Ctrl+Shift+E matches, while Meta+Shift+E does not
  assert_false(
    menu.dispatch_shortcut(
      @focus.PlatformKind::Windows,
      @focus.KeyEvent::down(
        @focus.KeyCode::char("e"),
        modifiers=@locus.KeyModifiers::new(meta=true, shift=true),
      ),
    ),
  )
  assert_true(
    menu.dispatch_shortcut(
      @focus.PlatformKind::Windows,
      @focus.KeyEvent::down(
        @focus.KeyCode::char("e"),
        modifiers=@locus.KeyModifiers::new(ctrl=true, shift=true),
      ),
    ),
  )
  assert_eq(export_hits.val, 1)

  // 5. Disabled ancestor submenu propagates effective_enabled=false to descendants
  assert_true(menu.set_enabled(export_menu, false))
  let p_anc = menu.sync(
    platform=@focus.PlatformKind::Windows,
    modal_active=false,
  )
  assert_eq(p_anc.upserts.length(), 2) // export_menu + export_csv_item
  assert_false(menu.published_snapshot(export_menu).unwrap().effective_enabled)
  assert_false(
    menu.published_snapshot(export_csv_item).unwrap().effective_enabled,
  )
  assert_false(menu.dispatch_command(cmd_export_csv, modal_active=false))
  assert_false(
    menu.dispatch_shortcut(
      @focus.PlatformKind::Windows,
      @focus.KeyEvent::down(
        @focus.KeyCode::char("e"),
        modifiers=@locus.KeyModifiers::new(ctrl=true, shift=true),
      ),
    ),
  )
  assert_eq(export_hits.val, 1)
  assert_true(menu.set_enabled(export_menu, true))
  ignore(menu.sync(platform=@focus.PlatformKind::Windows, modal_active=false))
  assert_true(
    menu.published_snapshot(export_csv_item).unwrap().effective_enabled,
  )

  // 6. Modal policy: disable_in_modal=true blocked, disable_in_modal=false remains active;
  // also verify a disable_in_modal=true ancestor submenu overrides disable_in_modal=false child.
  assert_true(menu.set_disable_in_modal(export_menu, true))
  assert_true(menu.set_disable_in_modal(export_csv_item, false))
  let p_modal = menu.sync(
    platform=@focus.PlatformKind::Windows,
    modal_active=true,
  )
  assert_true(p_modal.modal_active)
  assert_true(p_modal.modal_changed)
  assert_false(menu.published_snapshot(open_modal_item).unwrap().effective_enabled)
  assert_false(
    menu.published_snapshot(export_csv_item).unwrap().effective_enabled,
  )
  assert_true(
    menu.published_snapshot(dismiss_modal_item).unwrap().effective_enabled,
  )
  assert_false(menu.dispatch_command(cmd_open_modal, modal_active=true))
  assert_false(menu.dispatch_command(cmd_export_csv, modal_active=true))
  assert_false(menu.dispatch_command(cmd_save, modal_active=true))
  assert_true(menu.dispatch_command(cmd_dismiss_modal, modal_active=true))
  assert_eq(open_modal_hits.val, 0)
  assert_eq(dismiss_modal_hits.val, 1)

  // No-op roundtrip mutation (false -> true before sync) emits empty patch and keeps seq unchanged
  let seq_before_noop = menu.seq()
  assert_true(menu.set_enabled(dismiss_modal_item, false))
  assert_true(menu.set_enabled(dismiss_modal_item, true))
  let p_noop = menu.sync(
    platform=@focus.PlatformKind::Windows,
    modal_active=true,
  )
  assert_true(p_noop.is_empty())
  assert_eq(p_noop.seq, seq_before_noop)

  // Clean teardown verifies 0 leaked scopes/bindings
  root_scope.dispose()
  let p_after_scope = menu.sync(
    platform=@focus.PlatformKind::Windows,
    modal_active=false,
  )
  assert_eq(p_after_scope.removed.length(), 11)
  assert_eq(menu.item_count(), 0)
  menu.dispose()
  assert_true(menu.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "MenuBar rejects invalid registrations, handles repeated rebuilds and scope-vs-manual removal cleanly" {
  let rt = @delta.Runtime::new()
  let menu = @shell.MenuBar::new(rt)
  let scope = rt.create_scope()

  let cmd1 = @shell.MenuCommandId::from_raw(1).unwrap()
  let file_menu = menu.add_submenu("File", scope~)
  let act1 = menu.add_action("One", cmd1, parent=file_menu, scope~)
  assert_true(act1.is_valid())

  // Duplicate command_id rejected
  assert_true(
    menu.add_action("Dup", cmd1, parent=file_menu, scope~).is_none(),
  )
  // Invalid parent (action cannot be a parent) rejected
  assert_true(
    menu
      .add_action(
        "UnderAction",
        @shell.MenuCommandId::from_raw(2).unwrap(),
        parent=act1,
        scope~,
      )
      .is_none(),
  )
  // Action with invalid command_id (none) rejected
  assert_true(
    menu
      .add_action("NoCmd", @shell.MenuCommandId::none(), parent=file_menu, scope~)
      .is_none(),
  )
  // Out-of-range F key shortcut rejected
  assert_true(
    menu
      .add_action(
        "BadF",
        @shell.MenuCommandId::from_raw(3).unwrap(),
        parent=file_menu,
        shortcut=@focus.ShortcutCombo::new(@focus.KeyCode::F(25)),
        scope~,
      )
      .is_none(),
  )
  // Dead scope rejected with zero leak
  let dead_scope = rt.create_scope()
  dead_scope.dispose()
  assert_true(
    menu
      .add_action(
        "Dead",
        @shell.MenuCommandId::from_raw(4).unwrap(),
        parent=file_menu,
        scope=dead_scope,
      )
      .is_none(),
  )

  // Manual removal of a scoped item + reactive binding cleans up child scopes immediately
  let sig = scope.with_scope(() => @delta.atom(rt, true))
  assert_true(menu.bind_enabled(act1, () => sig.get(), scope~))
  ignore(menu.sync())
  assert_true(menu.remove_item(act1))
  assert_eq(menu.diagnostics().active_binding_scopes, 0)
  assert_eq(menu.diagnostics().active_child_scopes, 1) // only file_menu remains
  // Command 1 is now unregistered & dead
  assert_false(menu.dispatch_command(cmd1))

  // Repeated clear() + rebuild produces monotonic non-reused MenuItemIds
  let mut prev_id = act1.raw()
  for _round = 0; _round < 3; _round = _round + 1 {
    menu.clear()
    let sub = menu.add_submenu("Rebuilt", scope~)
    let rebuilt = menu.add_action("Rebuilt Act", cmd1, parent=sub, scope~)
    assert_true(rebuilt.raw() > prev_id)
    prev_id = rebuilt.raw()
    let patch = menu.sync()
    assert_true(patch.full_reset)
    let encoded = @wire.encode_menu_update(patch.to_wire()).unwrap()
    assert_eq(@wire.decode_menu_update(encoded), Ok(patch.to_wire()))
  }
  // Detached reactive binding (no explicit scope~) is also cleaned up on dispose()
  let detached_cmd = menu.allocate_command_id()
  let detached_item = menu.add_action("Detached", detached_cmd)
  assert_true(menu.bind_enabled(detached_item, () => sig.get()))
  assert_eq(menu.diagnostics().active_binding_scopes, 1)

  menu.dispose()
  scope.dispose()
  assert_true(menu.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "normalize_local_paths handles file:// URIs, backslashes, redundant/trailing slashes, Chinese and Emoji surrogate pairs" {
  assert_eq(@shell.normalize_local_path(""), "")
  assert_eq(@shell.normalize_local_path("/"), "/")
  assert_eq(@shell.normalize_local_path("///"), "/")
  assert_eq(@shell.normalize_local_path("C:\\"), "C:/")
  assert_eq(@shell.normalize_local_path("C:///"), "C:/")
  assert_eq(
    @shell.normalize_local_path("file:///tmp/测试目录//报告_😀.txt"),
    "/tmp/测试目录/报告_😀.txt",
  )
  assert_eq(
    @shell.normalize_local_path("FILE://localhost/tmp//dir///"),
    "/tmp/dir",
  )
  assert_eq(
    @shell.normalize_local_path(
      "file:///tmp/%E6%B5%8B%E8%AF%95%201/%F0%9F%98%80.txt",
    ),
    "/tmp/测试 1/😀.txt",
  )
  assert_eq(
    @shell.normalize_local_path("file:///C:/Users/测试//报告_🚀.txt/"),
    "C:/Users/测试/报告_🚀.txt",
  )
  assert_eq(
    @shell.normalize_local_path("C:\\Users\\测试\\\\目录\\文档_😀.md\\"),
    "C:/Users/测试/目录/文档_😀.md",
  )
  assert_eq(
    @shell.normalize_local_path("\\\\fileserver\\share\\测试\\a.txt"),
    "//fileserver/share/测试/a.txt",
  )
  // Raw local paths with literal `%` are NOT percent-decoded
  assert_eq(
    @shell.normalize_local_path("/tmp/100%_测试_🚀.txt"),
    "/tmp/100%_测试_🚀.txt",
  )
  // Malformed percent sequences in file:// URI do not panic and stay literal
  assert_eq(
    @shell.normalize_local_path("file:///tmp/100%ZZ_测试%"),
    "/tmp/100%ZZ_测试%",
  )
  assert_eq(
    @shell.normalize_local_paths([
      "file:///tmp/测试目录/报告_😀.txt",
      "C:\\Users\\测试\\报告_🚀.txt\\",
    ]),
    ["/tmp/测试目录/报告_😀.txt", "C:/Users/测试/报告_🚀.txt"],
  )
}

///|
test "REQ-07: normalize_local_path preserves Windows UNC file:// URIs with spaces, percent-encoding, and Unicode" {
  assert_eq(
    @shell.normalize_local_path("file://server/share/doc.txt"),
    "//server/share/doc.txt",
  )
  assert_eq(
    @shell.normalize_local_path("file:////server/share/doc.txt"),
    "//server/share/doc.txt",
  )
  assert_eq(
    @shell.normalize_local_path(
      "FILE://fileserver/share/%E6%B5%8B%E8%AF%95%20%F0%9F%9A%80/doc.txt/",
    ),
    "//fileserver/share/测试 🚀/doc.txt",
  )
  assert_eq(
    @shell.normalize_local_path(
      "file:////fileserver/share//%E6%96%87%E6%A1%A3%201/%F0%9F%98%80.md///",
    ),
    "//fileserver/share/文档 1/😀.md",
  )
  assert_eq(
    @shell.normalize_local_path("file://server/share/"),
    "//server/share",
  )
  // Negative controls: localhost, POSIX, drive letter, and backslash UNC stay intact.
  assert_eq(
    @shell.normalize_local_path("file://localhost//tmp/a.txt"),
    "/tmp/a.txt",
  )
  assert_eq(
    @shell.normalize_local_path("file://LOCALHOST/C:/Users/a.txt"),
    "C:/Users/a.txt",
  )
  assert_eq(@shell.normalize_local_path("file:///tmp/a.txt"), "/tmp/a.txt")
  assert_eq(
    @shell.normalize_local_path("file:///C:/Users/a.txt"),
    "C:/Users/a.txt",
  )
  assert_eq(
    @shell.normalize_local_path("\\\\server\\share\\doc.txt"),
    "//server/share/doc.txt",
  )
}

///|
test "DropRouter enforces ClipShape::RoundedRect corner clipping and scroll W_children precision via @locus.hit_test" {
  let rt = @delta.Runtime::new()
  let scene = @locus.scene_graph(rt)
  let router = @shell.DropRouter::new(rt)
  let scope = rt.create_scope()

  // Build DropDock container (0, 0, 240, 180) with 24px RoundedRect clip (NOT a DropTarget!)
  let dock = scene.create_node(
    visual=make_box_visual(
      0x20242CU,
      clip=@locus.ClipShape::rounded_rect(
        @locus.RoundedRect::uniform(@locus.Rect::new(0.0, 0.0, 240.0, 180.0), 24.0),
      ),
    ),
    rect=@locus.Rect::new(0.0, 0.0, 240.0, 180.0),
    scope~,
  )
  ignore(scene.append_child(scene.root(), dock))

  // Child cards inside DropDock:
  // 1. drop_files at (0, 0, 240, 84) -> top-left corner overlaps 24px rounded clip cutout!
  //    Also attach an unregistered child label inside drop_files to verify ancestor path hits!
  let files_node = scene.create_node(
    visual=make_box_visual(0x334455U),
    rect=@locus.Rect::new(0.0, 0.0, 240.0, 84.0),
    scope~,
  )
  let files_label = scene.create_node(
    visual=make_box_visual(0x334466U),
    rect=@locus.Rect::new(20.0, 20.0, 100.0, 40.0),
    scope~,
  )
  ignore(scene.append_child(files_node, files_label))
  // 2. drop_text at (0, 92, 240, 84)
  let text_node = scene.create_node(
    visual=make_box_visual(0x445566U),
    rect=@locus.Rect::new(0.0, 92.0, 240.0, 84.0),
    scope~,
  )
  // 3. drop_hidden at (0, 220, 240, 84) -> initially scrolled outside 180px viewport!
  let hidden_node = scene.create_node(
    visual=make_box_visual(0x556677U),
    rect=@locus.Rect::new(0.0, 220.0, 240.0, 84.0),
    scope~,
  )
  ignore(scene.append_child(dock, files_node))
  ignore(scene.append_child(dock, text_node))
  ignore(scene.append_child(dock, hidden_node))
  ignore(scene.flush_frame(viewport=@locus.Rect::new(0.0, 0.0, 400.0, 400.0)))

  let files_hl = Ref(false)
  let text_hl = Ref(false)
  let hidden_hl = Ref(false)
  let events_log : Array[String] = []

  let t_files = router.register_target(
    files_node,
    accepts_data_mask=@wire.DRAG_DATA_FILES,
    default_effect=@shell.DropEffect::Copy,
    on_enter=_ => {
      files_hl.val = true
      events_log.push("enter:files")
    },
    on_leave=_ => {
      files_hl.val = false
      events_log.push("leave:files")
    },
    scope~,
  )
  let t_text = router.register_target(
    text_node,
    accepts_data_mask=@wire.DRAG_DATA_TEXT,
    default_effect=@shell.DropEffect::Move,
    on_enter=_ => {
      text_hl.val = true
      events_log.push("enter:text")
    },
    on_leave=_ => {
      text_hl.val = false
      events_log.push("leave:text")
    },
    scope~,
  )
  let t_hidden = router.register_target(
    hidden_node,
    accepts_data_mask=@wire.DRAG_DATA_VALID_MASK,
    default_effect=@shell.DropEffect::Copy,
    on_enter=_ => {
      hidden_hl.val = true
      events_log.push("enter:hidden")
    },
    on_leave=_ => {
      hidden_hl.val = false
      events_log.push("leave:hidden")
    },
    scope~,
  )
  assert_true(t_files.is_valid())
  assert_true(t_text.is_valid())
  assert_true(t_hidden.is_valid())
  // Duplicate registration on same scene_node rejected cleanly
  assert_true(router.register_target(files_node, scope~).is_none())

  let file_payload = @shell.DragPayload::files([
    "file:///tmp/测试目录//报告_😀.txt",
    "C:\\Users\\测试\\附件_🚀.pdf",
  ])
  let text_payload = @shell.DragPayload::text("你好🚀Prism😀")

  // 1. Point (4, 4) is inside drop_files rect (0..240, 0..84) BUT outside 24px rounded corner arc!
  // Distance from corner circle center (24, 24) is sqrt(20^2 + 20^2) = 28.28 > 24 -> ZERO HIT!
  let eff_corner = router.handle_drag_enter(
    scene,
    @locus.Vec2::new(4.0, 4.0),
    @wire.DROP_EFFECT_VALID_MASK,
    0,
    file_payload,
  )
  assert_eq(eff_corner, @shell.DropEffect::None)
  assert_false(files_hl.val)
  assert_eq(router.active_targets(), [])

  // 2. Point (40, 40) hits drop_files -> Copy for files, None for unsupported text
  let eff_files = router.handle_drag_over(
    scene,
    @locus.Vec2::new(40.0, 40.0),
    @wire.DROP_EFFECT_COPY | @wire.DROP_EFFECT_MOVE,
    0,
    file_payload,
  )
  assert_eq(eff_files, @shell.DropEffect::Copy)
  assert_true(files_hl.val)
  assert_eq(router.query_drag_feedback().active_target_id, t_files)
  let eff_wrong_type = router.handle_drag_over(
    scene,
    @locus.Vec2::new(40.0, 40.0),
    @wire.DROP_EFFECT_COPY | @wire.DROP_EFFECT_MOVE,
    0,
    text_payload,
  )
  assert_eq(eff_wrong_type, @shell.DropEffect::None)

  // 3. Point (40, 250) is over drop_hidden's unclipped coords -> ZERO HIT because clipped by dock (h=180)!
  let eff_clipped = router.handle_drag_over(
    scene,
    @locus.Vec2::new(40.0, 250.0),
    @wire.DROP_EFFECT_VALID_MASK,
    0,
    file_payload,
  )
  assert_eq(eff_clipped, @shell.DropEffect::None)
  assert_false(files_hl.val)
  assert_false(hidden_hl.val)

  // 4. Scroll DropDock by +140px vertically: drop_hidden moves to y=80..164 (visible!), drop_files scrolls out!
  assert_true(scene.set_scroll_offset(dock, @locus.Vec2::new(0.0, 140.0)))
  ignore(scene.flush_frame(viewport=@locus.Rect::new(0.0, 0.0, 400.0, 400.0)))

  // Point (40, 110) now hits drop_hidden!
  let eff_hidden_now = router.handle_drag_over(
    scene,
    @locus.Vec2::new(40.0, 110.0),
    @wire.DROP_EFFECT_COPY,
    0,
    file_payload,
  )
  assert_eq(eff_hidden_now, @shell.DropEffect::Copy)
  assert_true(hidden_hl.val)
  assert_eq(router.query_drag_feedback().active_target_id, t_hidden)

  // Point (40, 20) now hits drop_text (at y=-48..36) -> Move for text payload
  let eff_text_now = router.handle_drag_over(
    scene,
    @locus.Vec2::new(40.0, 20.0),
    @wire.DROP_EFFECT_COPY | @wire.DROP_EFFECT_MOVE,
    0,
    text_payload,
  )
  assert_eq(eff_text_now, @shell.DropEffect::Move)
  assert_false(hidden_hl.val)
  assert_true(text_hl.val)

  // 5. Drop Chinese + Emoji files on drop_hidden -> accepted, normalized, highlight cleared immediately!
  let drop_eff = router.handle_drag_drop(
    scene,
    @locus.Vec2::new(40.0, 110.0),
    @wire.DROP_EFFECT_COPY,
    0,
    file_payload,
  )
  assert_eq(drop_eff, @shell.DropEffect::Copy)
  assert_false(hidden_hl.val)
  assert_false(text_hl.val)
  let fb = router.query_drag_feedback()
  assert_false(fb.drag_active)
  assert_eq(fb.drop_effect, @shell.DropEffect::None)
  assert_true(fb.last_drop_accepted)
  assert_eq(fb.last_drop_effect, @shell.DropEffect::Copy)
  assert_eq(fb.last_drop_target_id, t_hidden)
  assert_eq(fb.last_dropped_paths, [
    "/tmp/测试目录/报告_😀.txt",
    "C:/Users/测试/附件_🚀.pdf",
  ])

  // 6. Drop Emoji text on drop_text -> accepted, text lossless!
  let text_drop_eff = router.handle_drag_drop(
    scene,
    @locus.Vec2::new(40.0, 20.0),
    @wire.DROP_EFFECT_MOVE,
    0,
    text_payload,
  )
  assert_eq(text_drop_eff, @shell.DropEffect::Move)
  let fb2 = router.query_drag_feedback()
  assert_true(fb2.last_drop_accepted)
  assert_eq(fb2.last_drop_target_id, t_text)
  assert_eq(fb2.last_dropped_text, "你好🚀Prism😀")

  // Cleanup & strict diagnostics check
  scope.dispose()
  router.dispose()
  scene.dispose()
  assert_true(router.diagnostics().is_clean())
  assert_true(scene.diagnostics().is_strictly_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "DropRouter LCA reverse-leave/forward-enter, leaf-to-root arbitration, modal isolation, NaN safety, and ShellDiagnostics" {
  let rt = @delta.Runtime::new()
  let scene = @locus.scene_graph(rt)
  let menu = @shell.MenuBar::new(rt)
  let router = @shell.DropRouter::new(rt)
  let scope = rt.create_scope()

  // Nested hierarchy: outer -> (inner1, inner2), plus modal_dialog -> modal_target
  let outer = scene.create_node(
    visual=make_box_visual(0x111111U),
    rect=@locus.Rect::new(0.0, 0.0, 300.0, 200.0),
    scope~,
  )
  let inner1 = scene.create_node(
    visual=make_box_visual(0x222222U),
    rect=@locus.Rect::new(10.0, 10.0, 120.0, 120.0),
    scope~,
  )
  let inner2 = scene.create_node(
    visual=make_box_visual(0x333333U),
    rect=@locus.Rect::new(150.0, 10.0, 120.0, 120.0),
    scope~,
  )
  let modal_dialog = scene.create_node(
    visual=make_box_visual(0x444444U),
    rect=@locus.Rect::new(50.0, 50.0, 100.0, 100.0),
    z_index=10,
    visible=false,
    scope~,
  )
  ignore(scene.append_child(scene.root(), outer))
  ignore(scene.append_child(outer, inner1))
  ignore(scene.append_child(outer, inner2))
  ignore(scene.append_child(scene.root(), modal_dialog))
  ignore(scene.flush_frame(viewport=@locus.Rect::new(0.0, 0.0, 400.0, 400.0)))

  let trace : Array[String] = []
  let t_outer = router.register_target(
    outer,
    accepts_data_mask=@wire.DRAG_DATA_TEXT,
    default_effect=@shell.DropEffect::Copy,
    on_enter=_ => trace.push("enter:outer"),
    on_leave=_ => trace.push("leave:outer"),
    scope~,
  )
  let inner1_scope = rt.try_create_child_scope(owner=scope).unwrap()
  let t_inner1 = router.register_target(
    inner1,
    accepts_data_mask=@wire.DRAG_DATA_FILES,
    default_effect=@shell.DropEffect::Move,
    on_enter=_ => trace.push("enter:inner1"),
    on_leave=_ => trace.push("leave:inner1"),
    scope=inner1_scope,
  )
  let t_inner2 = router.register_target(
    inner2,
    accepts_data_mask=@wire.DRAG_DATA_TEXT,
    default_effect=@shell.DropEffect::Link,
    on_enter=_ => trace.push("enter:inner2"),
    on_leave=_ => trace.push("leave:inner2"),
    scope~,
  )
  let t_modal = router.register_target(
    modal_dialog,
    accepts_data_mask=@wire.DRAG_DATA_TEXT,
    default_effect=@shell.DropEffect::Copy,
    on_enter=_ => trace.push("enter:modal"),
    on_leave=_ => trace.push("leave:modal"),
    scope~,
  )
  assert_true(t_outer.is_valid() && t_inner1.is_valid() && t_inner2.is_valid())
  assert_true(t_modal.is_valid())

  let text_payload = @shell.DragPayload::text("hello")

  // 1. Enter inner1 with text payload:
  // Enter order is forward [outer, inner1]; Over arbitrates inner1 (None for text) -> bubbles to outer (Copy)!
  let eff1 = router.handle_drag_enter(
    scene,
    @locus.Vec2::new(30.0, 30.0),
    @wire.DROP_EFFECT_COPY | @wire.DROP_EFFECT_MOVE,
    0,
    text_payload,
  )
  assert_eq(eff1, @shell.DropEffect::Copy)
  assert_eq(trace, ["enter:outer", "enter:inner1"])
  assert_eq(router.query_drag_feedback().active_target_id, t_outer)

  // 2. Move from inner1 to inner2: LCA is [outer] -> ONLY leave:inner1, enter:inner2 (outer untouched!)
  // Because allowed_effects excludes Link, inner2's Link is clamped to None -> bubbles to outer Copy!
  trace.clear()
  let eff2 = router.handle_drag_over(
    scene,
    @locus.Vec2::new(180.0, 30.0),
    @wire.DROP_EFFECT_COPY | @wire.DROP_EFFECT_MOVE,
    0,
    text_payload,
  )
  assert_eq(eff2, @shell.DropEffect::Copy)
  assert_eq(trace, ["leave:inner1", "enter:inner2"])
  assert_eq(router.query_drag_feedback().active_target_id, t_outer)

  // Now allow Link -> inner2 wins directly!
  let eff2_link = router.handle_drag_over(
    scene,
    @locus.Vec2::new(180.0, 30.0),
    @wire.DROP_EFFECT_VALID_MASK,
    0,
    text_payload,
  )
  assert_eq(eff2_link, @shell.DropEffect::Link)
  assert_eq(router.query_drag_feedback().active_target_id, t_inner2)

  // 3. Modal occlusion: modal_active=true with no modal_root occludes background targets and fires reverse Leave!
  trace.clear()
  let eff_modal_block = router.handle_drag_over(
    scene,
    @locus.Vec2::new(180.0, 30.0),
    @wire.DROP_EFFECT_VALID_MASK,
    0,
    text_payload,
    modal_active=true,
  )
  assert_eq(eff_modal_block, @shell.DropEffect::None)
  assert_eq(trace, ["leave:inner2", "leave:outer"])

  // Show modal_dialog and pass modal_root=modal_dialog: background blocked, modal target hits!
  ignore(scene.set_visible(modal_dialog, true))
  ignore(scene.flush_frame(viewport=@locus.Rect::new(0.0, 0.0, 400.0, 400.0)))
  trace.clear()
  assert_eq(
    router.handle_drag_over(
      scene,
      @locus.Vec2::new(180.0, 30.0),
      @wire.DROP_EFFECT_VALID_MASK,
      0,
      text_payload,
      modal_active=true,
      modal_root=modal_dialog,
    ),
    @shell.DropEffect::None,
  )
  assert_eq(
    router.handle_drag_over(
      scene,
      @locus.Vec2::new(80.0, 80.0),
      @wire.DROP_EFFECT_VALID_MASK,
      0,
      text_payload,
      modal_active=true,
      modal_root=modal_dialog,
    ),
    @shell.DropEffect::Copy,
  )
  assert_eq(trace, ["enter:modal"])

  // 4. Non-finite coordinate cleanly exits active targets without panic
  trace.clear()
  assert_eq(
    router.handle_drag_over_xy(
      scene,
      0.0 / 0.0,
      10.0,
      @wire.DROP_EFFECT_VALID_MASK,
      0,
      text_payload,
    ),
    @shell.DropEffect::None,
  )
  assert_eq(trace, ["leave:modal"])
  assert_eq(
    router.handle_drag_drop_xy(
      scene,
      10.0,
      1.0 / 0.0,
      @wire.DROP_EFFECT_VALID_MASK,
      0,
      text_payload,
    ),
    @shell.DropEffect::None,
  )
  assert_false(router.query_drag_feedback().last_drop_accepted)

  // 5. Disposing inner1_scope mid-drag auto-unregisters t_inner1 cleanly
  ignore(scene.set_visible(modal_dialog, false))
  ignore(scene.flush_frame(viewport=@locus.Rect::new(0.0, 0.0, 400.0, 400.0)))
  ignore(
    router.handle_drag_enter(
      scene,
      @locus.Vec2::new(30.0, 30.0),
      @wire.DROP_EFFECT_VALID_MASK,
      0,
      @shell.DragPayload::files(["/tmp/a.txt"]),
    ),
  )
  assert_true(router.is_alive(t_inner1))
  inner1_scope.dispose()
  assert_false(router.is_alive(t_inner1))
  assert_eq(router.active_targets(), [t_outer])
  router.handle_drag_leave()

  // 6. Full teardown verifies ShellDiagnostics::is_clean() == true
  scope.dispose()
  menu.dispose()
  router.dispose()
  scene.dispose()
  let diag = @shell.ShellDiagnostics::from_parts(
    menu.diagnostics(),
    router.diagnostics(),
  )
  assert_true(diag.is_clean())
  assert_true(scene.diagnostics().is_strictly_clean())
  assert_true(rt.diagnostics().is_clean())
}
