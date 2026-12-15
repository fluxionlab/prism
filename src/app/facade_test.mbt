///|
test "facade: WindowConfig sanitizes non-finite and non-positive values" {
  let bad = @app.WindowConfig::new(
    width=0.0 / 0.0,
    height=-50.0,
    scale_factor=0.0,
    platform=@focus.PlatformKind::Windows,
  )
  assert_eq(bad.width, 800.0)
  assert_eq(bad.height, 600.0)
  assert_eq(bad.scale_factor, 1.0)
  assert_eq(bad.platform, @focus.PlatformKind::Windows)
  assert_eq(
    @app.WindowConfig::default(),
    @app.WindowConfig::new(
      width=800.0,
      height=600.0,
      scale_factor=1.0,
      platform=@focus.PlatformKind::MacOS,
    ),
  )
}

///|
test "facade: DesktopApp custom business root registration, interaction, and strict teardown" {
  let app = @app.DesktopApp::new(platform=@focus.PlatformKind::MacOS)

  // Unregistered APP_KIND_CUSTOM must be rejected deterministically.
  match app.open_custom() {
    Err(@app.WindowError::InvalidAppKind(k)) =>
      assert_eq(k, @app.APP_KIND_CUSTOM)
    _ => fail("expected InvalidAppKind before registration")
  }

  let custom_root : (@app.ViewCtx) -> Unit = ctx => {
    let clicks = ctx.atom(0)
    ignore(
      @app.box(ctx)
      ..style(
        @layout.flex_column()
        .with_size(@layout.px(400.0), @layout.px(240.0))
        .with_padding(@layout.edges_uniform(12.0))
        .with_gap(@layout.lp_px(8.0), @layout.lp_px(8.0)),
      )
      ..children(c => {
        ignore(
          @app.text(c, () => "Custom Count: " + clicks.get().to_string())..style(
            @layout.block_style().with_height(@layout.px(24.0)),
          ),
        )
        ignore(
          @app.button(c, () => "Increment")
          ..style(
            @layout.block_style().with_size(
              @layout.px(120.0),
              @layout.px(32.0),
            ),
          )
          ..on_click(() => clicks.set(clicks.peek() + 1)),
        )
      }),
    )
  }

  app.register_custom_root(custom_root)
  assert_true(app.runtime().has_root(@app.APP_KIND_CUSTOM))

  let handle = match
    app.open_custom(
      config=@app.WindowConfig::new(
        width=400.0,
        height=240.0,
        scale_factor=2.0,
        platform=@focus.PlatformKind::MacOS,
      ),
    ) {
    Ok(h) => h
    Err(_) => fail("open_custom failed")
  }

  assert_eq(app.active_window_count(), 1)
  assert_true(app.last_drawn_texts(handle).contains("Custom Count: 0"))

  // Click inside button (x=12..132, y=12+24+8=44..76).
  ignore(
    app
    .dispatch_event(
      handle,
      @wire.HostEvent::PointerDown(
        pointer_id=1,
        x=40.0,
        y=56.0,
        button=@locus.MouseButton::Left,
        click_count=1,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  ignore(
    app
    .dispatch_event(
      handle,
      @wire.HostEvent::PointerUp(
        pointer_id=1,
        x=40.0,
        y=56.0,
        button=@locus.MouseButton::Left,
        click_count=1,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  assert_true(app.last_drawn_texts(handle).contains("Custom Count: 1"))

  ignore(app.close_window(handle).unwrap())
  assert_eq(app.active_window_count(), 0)
  assert_true(app.window_diagnostics(handle).unwrap().is_window_strictly_clean())
  assert_true(app.is_runtime_clean())
  assert_eq(app.host().pool_of(handle).unwrap().active_count(), 0)
  assert_eq(app.host().pool_of(handle).unwrap().violation_count(), 0)

  assert_true(app.unregister_root(@app.APP_KIND_CUSTOM))
  assert_false(app.unregister_root(@app.APP_KIND_CUSTOM))
}

///|
test "facade: cross-subsystem builders (split_pane, scroll_view, text_editor, virtual_list/table/tree, drop_zone, focus/shortcut/trap, menu_bar)" {
  let app = @app.DesktopApp::new(platform=@focus.PlatformKind::MacOS)

  let shortcut_hits : Ref[Int32] = Ref(0)
  let menu_hits : Ref[Int32] = Ref(0)
  let drop_hits : Ref[Int32] = Ref(0)
  let menu_item_count_ref : Ref[Int32] = Ref(0)
  let trap_depth_during_ref : Ref[Int32] = Ref(0)
  let trap_popped_ref : Ref[Bool] = Ref(false)
  let trap_depth_after_ref : Ref[Int32] = Ref(-1)
  let editor_a11y_ref : Ref[@a11y.A11yNodeId] = Ref(@a11y.A11yNodeId::none())
  let menu_cmd_ref : Ref[@shell.MenuCommandId] = Ref(
    @shell.MenuCommandId::none(),
  )
  let focus_ids_ref : Ref[Array[@focus.FocusId]] = Ref([])
  let list_mounted_ref : Ref[Int32] = Ref(0)
  let table_mounted_ref : Ref[Int32] = Ref(0)
  let tree_mounted_ref : Ref[Int32] = Ref(0)

  let full_root : (@app.ViewCtx) -> Unit = ctx => {
    let rt = ctx.runtime()

    // 1. Declarative native MenuBar helper.
    ctx.set_menu_bar((mb, scope) => {
      let file_menu = mb.add_submenu("File", scope~)
      let cmd = mb.allocate_command_id()
      menu_cmd_ref.val = cmd
      ignore(
        mb.add_action(
          "Save",
          cmd,
          parent=file_menu,
          shortcut=@focus.ShortcutCombo::primary(@focus.KeyCode::char("s")),
          on_command=() => menu_hits.val = menu_hits.val + 1,
          scope~,
        ),
      )
    })
    menu_item_count_ref.val = @app.menu_bar(ctx).item_count()

    // 2. FocusRing registration + Shortcut + FocusTrap helpers.
    let f1 = ctx.register_focus_node(key="field-a", tab_index=0)
    let f2 = ctx.register_focus_node(key="field-b", tab_index=1)
    let modal_root = ctx.register_focus_node(
      key="modal-root",
      focusable=false,
    )
    let modal_btn = ctx.register_focus_node(
      parent=modal_root,
      key="modal-ok",
      tab_index=0,
    )
    focus_ids_ref.val = [f1, f2, modal_btn]
    ignore(
      ctx.register_shortcut(
        @focus.ShortcutCombo::primary(@focus.KeyCode::char("k")),
        sc => {
          shortcut_hits.val = shortcut_hits.val + 1
          sc.consume()
        },
      ),
    )

    // 3. SplitPane + ScrollView + TextEditor + DropZone + VirtualList/Table/Tree.
    ignore(
      @app.split_pane(
        ctx,
        config=@widgets.SplitPaneConfig::new(
          direction=@widgets.SplitDirection::Horizontal,
          width=800.0,
          height=500.0,
          initial_size=260.0,
          divider_size=8.0,
          min_first=100.0,
          min_second=200.0,
        ),
        pane_a=left => {
          // VirtualTree inside pane_a.
          let tree_res = @app.virtual_tree(
            left,
            roots=[
              @virtual.TreeNodeInput::new(
                key="root-1",
                data="Workspace",
                expanded=true,
                children=[
                  @virtual.TreeNodeInput::new(key="child-1", data="Main.mbt"),
                  @virtual.TreeNodeInput::new(key="child-2", data="Facade.mbt"),
                ],
              ),
            ],
            config=@virtual.VirtualTreeConfig::new(
              viewport_width=260.0,
              viewport_height=180.0,
              default_row_height=24.0,
            ),
            render_row=rctx => {
              let row_view = left.child_ctx(
                layout_parent=rctx.content_layout,
                scene_parent=rctx.content_scene,
                scope=rctx.scope,
              )
              ignore(@app.static_text(row_view, rctx.data.peek()))
            },
          )
          match tree_res {
            Ok(tree) => tree_mounted_ref.val = tree.mounted_count()
            Err(_) => ()
          }

          // DropZone inside pane_a.
          let dz = @app.drop_zone(left, on_drop=_ev => {
            drop_hits.val = drop_hits.val + 1
            @shell.DropEffect::Copy
          })
          ignore(
            dz.container..style(
              @layout.block_style().with_size(
                @layout.px(240.0),
                @layout.px(80.0),
              ),
            ),
          )
        },
        pane_b=right => {
          // Self-drawn TextEditor with auto Focus + IBeam + A11y wiring.
          let mounted_ed = @app.text_editor(
            right,
            initial_text="hello",
            focus_key="main-editor",
            focused=true,
            a11y_name="Main Editor",
          )
          editor_a11y_ref.val = mounted_ed.a11y_id

          // ScrollView + VirtualList.
          ignore(
            @app.scroll_view(
              right,
              config=@widgets.ScrollViewConfig::new(
                viewport_width=520.0,
                viewport_height=140.0,
                content_width=Some(520.0),
                content_height=Some(280.0),
              ),
              content=sv_ctx => {
                let items = sv_ctx.scope().with_scope(() => {
                  @delta.rx_list(rt, [1, 2, 3, 4, 5])
                })
                match
                  @app.virtual_list(
                    sv_ctx,
                    items,
                    config=@virtual.VirtualListConfig::new(
                      viewport_width=500.0,
                      viewport_height=120.0,
                      default_row_height=24.0,
                    ),
                    key_of=x => x,
                    render_row=rctx => {
                      let rview = sv_ctx.child_ctx(
                        layout_parent=rctx.row_layout,
                        scene_parent=rctx.row_scene,
                        scope=rctx.scope,
                      )
                      ignore(
                        @app.static_text(
                          rview,
                          "Item " + rctx.item.peek().to_string(),
                        ),
                      )
                    },
                  ) {
                  Ok(vl) => list_mounted_ref.val = vl.mounted_count()
                  Err(_) => ()
                }
              },
            ),
          )

          // VirtualTable.
          let table_items = right.scope().with_scope(() => {
            @delta.rx_list(rt, [10, 20, 30])
          })
          match
            @app.virtual_table(
              right,
              table_items,
              columns=[
                @virtual.TableColumn::new(id="id", title="ID", width=100.0),
                @virtual.TableColumn::new(
                  id="label",
                  title="Label",
                  width=200.0,
                ),
              ],
              config=@virtual.VirtualTableConfig::new(
                viewport_width=520.0,
                viewport_height=140.0,
              ),
              key_of=x => x,
              render_cell=cctx => {
                let cview = right.child_ctx(
                  layout_parent=cctx.cell_layout,
                  scene_parent=cctx.cell_scene,
                  scope=cctx.scope,
                )
                ignore(@app.static_text(cview, cctx.item.peek().to_string()))
              },
            ) {
            Ok(vt) => table_mounted_ref.val = vt.mounted_count()
            Err(_) => ()
          }
        },
      ),
    )

    // Push and pop a FocusTrap cleanly to verify FocusTrap helper.
    let trap_id = ctx.push_focus_trap(modal_root, initial_focus=modal_btn)
    trap_depth_during_ref.val = ctx.focus_manager().trap_depth()
    trap_popped_ref.val = ctx.focus_manager().pop_trap(trap_id)
    trap_depth_after_ref.val = ctx.focus_manager().trap_depth()
  }

  let handle = app
    .open_window(
      full_root,
      config=@app.WindowConfig::new(
        width=800.0,
        height=500.0,
        scale_factor=1.0,
        platform=@focus.PlatformKind::MacOS,
      ),
    )
    .unwrap()

  assert_eq(menu_item_count_ref.val, 2)
  assert_eq(trap_depth_during_ref.val, 1)
  assert_true(trap_popped_ref.val)
  assert_eq(trap_depth_after_ref.val, 0)
  assert_true(tree_mounted_ref.val >= 3)
  assert_true(list_mounted_ref.val >= 5)
  assert_true(table_mounted_ref.val >= 3)
  assert_eq(focus_ids_ref.val.length(), 3)

  // Trigger global shortcut Cmd+K (`MODIFIER_META`).
  ignore(
    app
    .dispatch_event(
      handle,
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_CHAR,
        key_arg=107, // 'k'
        modifiers=@wire.MODIFIER_META,
        text="k",
      ),
    )
    .unwrap(),
  )
  assert_eq(shortcut_hits.val, 1)

  // Trigger MenuCommand via DesktopApp helper.
  ignore(app.send_menu_command(handle, menu_cmd_ref.val).unwrap())
  assert_eq(menu_hits.val, 1)

  // Trigger A11y SetValue on the mounted TextEditor via DesktopApp helper.
  assert_true(editor_a11y_ref.val.is_valid())
  ignore(
    app
    .send_a11y_action(
      handle,
      editor_a11y_ref.val,
      @a11y.A11yAction::SetValue("updated-via-a11y"),
    )
    .unwrap(),
  )
  let sess = app.window_session(handle).unwrap()
  let a11y_snap = sess.a11y_tree().published_snapshot(editor_a11y_ref.val)
  assert_eq(a11y_snap.map(s => s.value), Some("updated-via-a11y"))

  // Trigger drag-and-drop into the DropZone (pane_a, below the 180px tree: x=80, y=210).
  ignore(
    app
    .dispatch_event(
      handle,
      @wire.HostEvent::DragEnter(
        x=80.0,
        y=210.0,
        allowed_effects=1,
        data_kind=@wire.DRAG_DATA_TEXT,
        modifiers=0,
        text="hello-drop",
        paths=[],
      ),
    )
    .unwrap(),
  )
  ignore(
    app
    .dispatch_event(
      handle,
      @wire.HostEvent::DragDrop(
        x=80.0,
        y=210.0,
        allowed_effects=1,
        data_kind=@wire.DRAG_DATA_TEXT,
        modifiers=0,
        text="hello-drop",
        paths=[],
      ),
    )
    .unwrap(),
  )
  assert_eq(drop_hits.val, 1)
  assert_eq(
    app.query_drag_feedback(handle).unwrap().last_dropped_text,
    "hello-drop",
  )

  // Strict no-next-frame teardown and zero-leak check across all subsystems.
  ignore(app.close_window(handle).unwrap())
  assert_eq(app.active_window_count(), 0)
  assert_true(app.window_diagnostics(handle).unwrap().is_window_strictly_clean())
  assert_true(app.is_runtime_clean())
  assert_eq(app.host().pool_of(handle).unwrap().active_count(), 0)
  assert_eq(app.host().pool_of(handle).unwrap().violation_count(), 0)
}

///|
fn assert_frame0_menu_primary_modifier(
  sess : @app.AppSession,
  expected_mod : Int32,
) -> Unit raise {
  let patch = match sess.last_menu_patch() {
    Some(p) => p
    None => fail("expected non-empty Frame 0 MenuPatch")
  }
  let mut found = false
  for item in patch.upserts {
    if item.title == "Save" {
      assert_eq(item.shortcut_modifiers, expected_mod)
      found = true
    }
  }
  assert_true(found)
  let wire_bytes = match sess.last_menu_update_wire() {
    Some(b) => b
    None => fail("expected non-empty Frame 0 MenuUpdateWire")
  }
  let decoded = @wire.decode_menu_update(wire_bytes).unwrap()
  let mut wire_found = false
  for rec in decoded.upserts {
    if rec.title == "Save" {
      assert_eq(rec.shortcut_modifiers, expected_mod)
      wire_found = true
    }
  }
  assert_true(wire_found)
}

///|
test "facade DEF-01: platform applies during mount, Frame 0 MenuPatch, and shortcut dispatch across open_window and open_custom" {
  let verify_case = (
    app_default : @focus.PlatformKind,
    override_cfg : @app.WindowConfig?,
    use_custom : Bool,
    expected_platform : @focus.PlatformKind,
  ) => {
    let expected_mod = match expected_platform {
      @focus.PlatformKind::MacOS => @wire.MODIFIER_META
      @focus.PlatformKind::Windows => @wire.MODIFIER_CTRL
    }
    let wrong_mod = match expected_platform {
      @focus.PlatformKind::MacOS => @wire.MODIFIER_CTRL
      @focus.PlatformKind::Windows => @wire.MODIFIER_META
    }
    let mount_platform : Ref[@focus.PlatformKind?] = Ref(None)
    let shortcut_hits : Ref[Int32] = Ref(0)

    let root : (@app.ViewCtx) -> Unit = ctx => {
      mount_platform.val = Some(ctx.focus_manager().platform())
      ctx.set_menu_bar((mb, scope) => {
        let file = mb.add_submenu("File", scope~)
        let cmd = mb.allocate_command_id()
        ignore(
          mb.add_action(
            "Save",
            cmd,
            parent=file,
            shortcut=@focus.ShortcutCombo::primary(@focus.KeyCode::char("s")),
            scope~,
          ),
        )
      })
      ignore(
        ctx.register_shortcut(
          @focus.ShortcutCombo::primary(@focus.KeyCode::char("k")),
          sc => {
            shortcut_hits.val = shortcut_hits.val + 1
            sc.consume()
          },
        ),
      )
      ignore(@app.static_text(ctx, "Platform Probe"))
    }

    let app = @app.DesktopApp::new(platform=app_default)
    let handle = if use_custom {
      app.register_custom_root(root)
      match override_cfg {
        Some(cfg) => app.open_custom(config=cfg).unwrap()
        None => app.open_custom().unwrap()
      }
    } else {
      match override_cfg {
        Some(cfg) => app.open_window(root, config=cfg).unwrap()
        None => app.open_window(root).unwrap()
      }
    }

    // 1. Platform must already be active during Run-Once root(ctx) mount.
    assert_eq(mount_platform.val, Some(expected_platform))

    // 2. Session query and Frame 0 MenuPatch / MenuUpdateWire must match expected_platform.
    let sess = app.window_session(handle).unwrap()
    assert_eq(sess.platform(), expected_platform)
    assert_frame0_menu_primary_modifier(sess, expected_mod)

    // 3. Wrong platform modifier must NOT trigger primary shortcut; expected modifier MUST.
    ignore(
      app
      .dispatch_event(
        handle,
        @wire.HostEvent::KeyEvent(
          key_kind=@wire.KEY_KIND_DOWN,
          key_code_tag=@wire.KEY_CODE_CHAR,
          key_arg=107, // 'k'
          modifiers=wrong_mod,
          text="k",
        ),
      )
      .unwrap(),
    )
    assert_eq(shortcut_hits.val, 0)
    ignore(
      app
      .dispatch_event(
        handle,
        @wire.HostEvent::KeyEvent(
          key_kind=@wire.KEY_KIND_DOWN,
          key_code_tag=@wire.KEY_CODE_CHAR,
          key_arg=107, // 'k'
          modifiers=expected_mod,
          text="k",
        ),
      )
      .unwrap(),
    )
    assert_eq(shortcut_hits.val, 1)

    // 4. Strict teardown & zero leaks.
    ignore(app.close_window(handle).unwrap())
    assert_eq(app.active_window_count(), 0)
    assert_true(
      app.window_diagnostics(handle).unwrap().is_window_strictly_clean(),
    )
    assert_true(app.is_runtime_clean())
  }

  // Case 1: DesktopApp::new(Windows) + open_window (default inheritance -> Windows)
  verify_case(
    @focus.PlatformKind::Windows,
    None,
    false,
    @focus.PlatformKind::Windows,
  )
  // Case 2: DesktopApp::new(MacOS) + open_window(config=Windows) (explicit override -> Windows)
  verify_case(
    @focus.PlatformKind::MacOS,
    Some(@app.WindowConfig::new(platform=@focus.PlatformKind::Windows)),
    false,
    @focus.PlatformKind::Windows,
  )
  // Case 3: DesktopApp::new(Windows) + open_custom (default inheritance -> Windows)
  verify_case(
    @focus.PlatformKind::Windows,
    None,
    true,
    @focus.PlatformKind::Windows,
  )
  // Case 4: DesktopApp::new(Windows) + open_custom(config=MacOS) (explicit override -> MacOS)
  verify_case(
    @focus.PlatformKind::Windows,
    Some(@app.WindowConfig::new(platform=@focus.PlatformKind::MacOS)),
    true,
    @focus.PlatformKind::MacOS,
  )
}

///|
test "facade DEF-01: VirtualHost and DesktopRuntime direct platform parameter propagates before mount and Frame 0" {
  let vh_mount_plat : Ref[@focus.PlatformKind?] = Ref(None)
  let vh = @app.VirtualHost::new(
    ctx => {
      vh_mount_plat.val = Some(ctx.focus_manager().platform())
      ctx.set_menu_bar((mb, scope) => {
        let file = mb.add_submenu("File", scope~)
        let cmd = mb.allocate_command_id()
        ignore(
          mb.add_action(
            "Save",
            cmd,
            parent=file,
            shortcut=@focus.ShortcutCombo::primary(@focus.KeyCode::char("s")),
            scope~,
          ),
        )
      })
      ignore(@app.static_text(ctx, "VH Windows"))
    },
    platform=@focus.PlatformKind::Windows,
  )
  assert_eq(vh_mount_plat.val, Some(@focus.PlatformKind::Windows))
  assert_eq(vh.platform(), @focus.PlatformKind::Windows)
  assert_frame0_menu_primary_modifier(vh.app_session(), @wire.MODIFIER_CTRL)
  ignore(vh.close().unwrap())
  assert_true(vh.diagnostics().is_all_strictly_clean())

  let rt_mount_plat : Ref[@focus.PlatformKind?] = Ref(None)
  let mw = @app.MultiWindowVirtualHost::new()
  let h = mw
    .open_window(
      ctx => {
        rt_mount_plat.val = Some(ctx.focus_manager().platform())
        ctx.set_menu_bar((mb, scope) => {
          let file = mb.add_submenu("File", scope~)
          let cmd = mb.allocate_command_id()
          ignore(
            mb.add_action(
              "Save",
              cmd,
              parent=file,
              shortcut=@focus.ShortcutCombo::primary(@focus.KeyCode::char("s")),
              scope~,
            ),
          )
        })
      },
      platform=@focus.PlatformKind::Windows,
    )
    .unwrap()
  assert_eq(rt_mount_plat.val, Some(@focus.PlatformKind::Windows))
  assert_frame0_menu_primary_modifier(
    mw.runtime().window_session(h).unwrap(),
    @wire.MODIFIER_CTRL,
  )
  ignore(mw.close_window(h).unwrap())
  assert_true(mw.runtime().is_runtime_clean())
}
