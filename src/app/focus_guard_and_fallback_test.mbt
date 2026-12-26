///|
test "M-02: ViewCtx / AppSession / VirtualHost editor & IME introspection stays synchronized" {
  let ctx_probe : Ref[(Bool, Bool, Bool, Bool)] = Ref(
    (false, false, false, false),
  )
  let run_ctx_probe : Ref[(() -> Unit)?] = Ref(None)
  let btn_focus_ref : Ref[@focus.FocusId] = Ref(@focus.FocusId::none())
  let ed_focus_ref : Ref[@focus.FocusId] = Ref(@focus.FocusId::none())
  let ed_view_ref : Ref[@editor.TextEditorView?] = Ref(None)

  let host = @app.VirtualHost::new(
    width=480.0,
    height=240.0,
    platform=@focus.PlatformKind::MacOS,
    ctx => {
      let btn = @app.button(ctx, () => "Btn")..focusable().handle()
      btn_focus_ref.val = btn.focus_node()
      let ed = @app.text_editor(
        ctx,
        initial_text="hello",
        config=@editor.EditorConfig::new(single_line=true),
        focused=false,
        a11y_name="Introspect Editor",
      )
      ed_focus_ref.val = ed.focus_id
      ed_view_ref.val = Some(ed.view)
      run_ctx_probe.val = Some(() => {
        ctx_probe.val = (
          ctx.focused_text_editor() is Some(_),
          ctx.has_focused_text_editor(),
          ctx.has_focused_editable_text_editor(),
          ctx.has_active_ime_composition(),
        )
      })
    },
  )

  let probe = run_ctx_probe.val.unwrap()
  let session = host.app_session()

  // 1. Initially unfocused
  probe()
  assert_eq(ctx_probe.val, (false, false, false, false))
  assert_true(session.focused_text_editor() is None)
  assert_false(session.has_focused_text_editor())
  assert_false(session.has_focused_editable_text_editor())
  assert_false(session.has_active_ime_composition())
  assert_true(host.focused_text_editor() is None)
  assert_false(host.has_focused_text_editor())
  assert_false(host.has_focused_editable_text_editor())
  assert_false(host.has_active_ime_composition())

  // 2. Focus button -> still no editor focused
  assert_true(session.focus_manager().focus(btn_focus_ref.val))
  probe()
  assert_eq(ctx_probe.val, (false, false, false, false))
  assert_false(host.has_focused_text_editor())
  assert_false(host.has_focused_editable_text_editor())

  // 3. Focus text editor -> all three surfaces report focused editable editor, IME idle
  assert_true(session.focus_manager().focus(ed_focus_ref.val))
  probe()
  assert_eq(ctx_probe.val, (true, true, true, false))
  assert_true(session.focused_text_editor() is Some(_))
  assert_true(session.has_focused_text_editor())
  assert_true(session.has_focused_editable_text_editor())
  assert_false(session.has_active_ime_composition())
  assert_true(host.focused_text_editor() is Some(_))
  assert_true(host.has_focused_text_editor())
  assert_true(host.has_focused_editable_text_editor())
  assert_false(host.has_active_ime_composition())

  // 4. Active IME marked text -> has_active_ime_composition == true
  ignore(
    host
    .send_event(
      @wire.HostEvent::ImeSetMarkedText(
        text="ni",
        sub_sel_start=2,
        sub_sel_len=0,
        rep_start=-1,
        rep_len=0,
      ),
    )
    .unwrap(),
  )
  probe()
  assert_eq(ctx_probe.val, (true, true, true, true))
  assert_true(session.has_active_ime_composition())
  assert_true(host.has_active_ime_composition())

  // 5. Commit IME -> has_active_ime_composition returns to false
  ignore(
    host
    .send_event(
      @wire.HostEvent::ImeInsertText(text="你", rep_start=-1, rep_len=0),
    )
    .unwrap(),
  )
  probe()
  assert_eq(ctx_probe.val, (true, true, true, false))
  assert_false(session.has_active_ime_composition())
  assert_false(host.has_active_ime_composition())

  // 6. Blur back to button -> all false
  assert_true(session.focus_manager().focus(btn_focus_ref.val))
  probe()
  assert_eq(ctx_probe.val, (false, false, false, false))
  assert_false(host.has_focused_text_editor())

  run_ctx_probe.val = None
  ed_view_ref.val = None
  ignore(host.close().unwrap())
  assert_true(host.focused_text_editor() is None)
  assert_false(host.has_focused_text_editor())
  assert_false(host.has_focused_editable_text_editor())
  assert_false(host.has_active_ime_composition())
  assert_true(host.diagnostics().is_all_strictly_clean())
}

///|
test "M-02: register_command_shortcut, IME suspension, Windows AltGr exclusion, and macOS Cmd+Y redo pass-through" {
  // Part A: macOS command shortcuts, IME suspension, and Cmd+Y pass-through vs redo
  {
    let btn_focus_ref : Ref[@focus.FocusId] = Ref(@focus.FocusId::none())
    let ed_focus_ref : Ref[@focus.FocusId] = Ref(@focus.FocusId::none())
    let ed_view_ref : Ref[@editor.TextEditorView?] = Ref(None)
    let plain_k_hits : Ref[Int32] = Ref(0)
    let cmd_k_hits : Ref[Int32] = Ref(0)
    let opt_e_cmd_hits : Ref[Int32] = Ref(0)
    let esc_allow_all_hits : Ref[Int32] = Ref(0)
    let f2_ime_exempt_hits : Ref[Int32] = Ref(0)
    let ancestor_cmd_y_hits : Ref[Int32] = Ref(0)
    let ancestor_consume_cmd_y : Ref[Bool] = Ref(false)
    let menu_cmd_y_hits : Ref[Int32] = Ref(0)

    let host = @app.VirtualHost::new(
      width=480.0,
      height=240.0,
      platform=@focus.PlatformKind::MacOS,
      ctx => {
        ignore(
          ctx.register_command_shortcut(
            @focus.ShortcutCombo::new(@focus.KeyCode::char("k")),
            _ => plain_k_hits.val = plain_k_hits.val + 1,
          ),
        )
        ignore(
          ctx.register_command_shortcut(
            @focus.ShortcutCombo::primary(@focus.KeyCode::char("k")),
            _ => cmd_k_hits.val = cmd_k_hits.val + 1,
          ),
        )
        ignore(
          ctx.register_command_shortcut(
            @focus.ShortcutCombo::new(
              @focus.KeyCode::char("e"),
              modifiers=@focus.ShortcutModifiers::new(alt=true),
            ),
            _ => opt_e_cmd_hits.val = opt_e_cmd_hits.val + 1,
          ),
        )
        ignore(
          ctx.register_shortcut(
            @focus.ShortcutCombo::new(@focus.KeyCode::Escape),
            _ => esc_allow_all_hits.val = esc_allow_all_hits.val + 1,
          ),
        )
        ignore(
          ctx.register_shortcut(
            @focus.ShortcutCombo::new(@focus.KeyCode::F(2)),
            _ => f2_ime_exempt_hits.val = f2_ime_exempt_hits.val + 1,
            ignore_during_ime=false,
          ),
        )
        ctx.set_menu_bar((mb, scope) => {
          let edit_menu = mb.add_submenu("Edit", scope~)
          ignore(
            mb.add_item(
              @shell.MenuItemOptions::action(
                "History",
                @shell.MenuCommandId::from_raw(101).unwrap(),
                shortcut=@focus.ShortcutCombo::primary(@focus.KeyCode::char("y")),
              ),
              parent=edit_menu,
              on_command=() => menu_cmd_y_hits.val = menu_cmd_y_hits.val + 1,
              scope~,
            ),
          )
        })
        let container_focus = ctx.register_focus_node(focusable=false)
        ignore(
          ctx.focus_manager().on_key(
            container_focus,
            kctx => {
              let ev = kctx.event()
              if ev.is_down_or_repeat() &&
                ev.key() == @focus.KeyCode::char("y") &&
                ev.modifiers().meta() {
                ancestor_cmd_y_hits.val = ancestor_cmd_y_hits.val + 1
                if ancestor_consume_cmd_y.val {
                  kctx.consume()
                }
              }
            },
            scope=ctx.scope(),
          ),
        )
        let btn = @app.button(ctx, () => "Btn")..focusable().handle()
        btn_focus_ref.val = btn.focus_node()
        let ed = @app.text_editor(
          ctx,
          initial_text="",
          config=@editor.EditorConfig::new(single_line=true),
          focused=false,
          focus_parent=container_focus,
          a11y_name="Mac CmdY Editor",
        )
        ed_focus_ref.val = ed.focus_id
        ed_view_ref.val = Some(ed.view)
      },
    )

    let ed = ed_view_ref.val.unwrap()
    let session = host.app_session()

    // 1. Button focused -> plain K command shortcut fires.
    assert_true(session.focus_manager().focus(btn_focus_ref.val))
    ignore(
      host
      .send_event(
        @wire.HostEvent::KeyEvent(
          key_kind=@wire.KEY_KIND_DOWN,
          key_code_tag=@wire.KEY_CODE_CHAR,
          key_arg=107,
          modifiers=0,
          text="k",
        ),
      )
      .unwrap(),
    )
    assert_eq(plain_k_hits.val, 1)
    assert_eq(ed.state().committed_text(), "")

    // 2. Editor focused -> plain K & Option+E command shortcuts blocked; text enters editor.
    assert_true(session.focus_manager().focus(ed_focus_ref.val))
    ignore(
      host
      .send_event(
        @wire.HostEvent::KeyEvent(
          key_kind=@wire.KEY_KIND_DOWN,
          key_code_tag=@wire.KEY_CODE_CHAR,
          key_arg=107,
          modifiers=0,
          text="k",
        ),
      )
      .unwrap(),
    )
    ignore(
      host
      .send_event(
        @wire.HostEvent::KeyEvent(
          key_kind=@wire.KEY_KIND_DOWN,
          key_code_tag=@wire.KEY_CODE_CHAR,
          key_arg=101,
          modifiers=@wire.MODIFIER_ALT,
          text="é",
        ),
      )
      .unwrap(),
    )
    assert_eq(plain_k_hits.val, 1)
    assert_eq(opt_e_cmd_hits.val, 0)
    assert_eq(ed.state().committed_text(), "ké")

    // 3. Editor focused -> Cmd+K command shortcut fires; Escape (AllowAll) fires.
    ignore(
      host
      .send_event(
        @wire.HostEvent::KeyEvent(
          key_kind=@wire.KEY_KIND_DOWN,
          key_code_tag=@wire.KEY_CODE_CHAR,
          key_arg=107,
          modifiers=@wire.MODIFIER_META,
          text="",
        ),
      )
      .unwrap(),
    )
    ignore(
      host
      .send_event(
        @wire.HostEvent::KeyEvent(
          key_kind=@wire.KEY_KIND_DOWN,
          key_code_tag=@wire.KEY_CODE_ESCAPE,
          key_arg=0,
          modifiers=0,
          text="",
        ),
      )
      .unwrap(),
    )
    assert_eq(cmd_k_hits.val, 1)
    assert_eq(esc_allow_all_hits.val, 1)

    // 4. Active IME suspends Cmd+K and Escape, while ignore_during_ime=false F2 still fires.
    ignore(
      host
      .send_event(
        @wire.HostEvent::ImeSetMarkedText(
          text="ka",
          sub_sel_start=2,
          sub_sel_len=0,
          rep_start=-1,
          rep_len=0,
        ),
      )
      .unwrap(),
    )
    ignore(
      host
      .send_event(
        @wire.HostEvent::KeyEvent(
          key_kind=@wire.KEY_KIND_DOWN,
          key_code_tag=@wire.KEY_CODE_CHAR,
          key_arg=107,
          modifiers=@wire.MODIFIER_META,
          text="",
        ),
      )
      .unwrap(),
    )
    ignore(
      host
      .send_event(
        @wire.HostEvent::KeyEvent(
          key_kind=@wire.KEY_KIND_DOWN,
          key_code_tag=@wire.KEY_CODE_ESCAPE,
          key_arg=0,
          modifiers=0,
          text="",
        ),
      )
      .unwrap(),
    )
    ignore(
      host
      .send_event(
        @wire.HostEvent::KeyEvent(
          key_kind=@wire.KEY_KIND_DOWN,
          key_code_tag=@wire.KEY_CODE_F,
          key_arg=2,
          modifiers=0,
          text="",
        ),
      )
      .unwrap(),
    )
    assert_eq(cmd_k_hits.val, 1)
    assert_eq(esc_allow_all_hits.val, 1)
    assert_eq(f2_ime_exempt_hits.val, 1)
    ignore(host.send_event(@wire.HostEvent::ImeCancelComposition).unwrap())
    assert_false(host.has_active_ime_composition())

    // 5. macOS Cmd+Y without Redo history -> NOT consumed, bubbles to ancestor and MenuBar.
    assert_false(ed.state().can_redo())
    ignore(
      host
      .send_event(
        @wire.HostEvent::KeyEvent(
          key_kind=@wire.KEY_KIND_DOWN,
          key_code_tag=@wire.KEY_CODE_CHAR,
          key_arg=121,
          modifiers=@wire.MODIFIER_META,
          text="",
        ),
      )
      .unwrap(),
    )
    assert_eq(ancestor_cmd_y_hits.val, 1)
    assert_eq(menu_cmd_y_hits.val, 1)
    assert_true(session.last_key_handled())

    // Ancestor consuming Cmd+Y stops menu fallback.
    ancestor_consume_cmd_y.val = true
    ignore(
      host
      .send_event(
        @wire.HostEvent::KeyEvent(
          key_kind=@wire.KEY_KIND_DOWN,
          key_code_tag=@wire.KEY_CODE_CHAR,
          key_arg=121,
          modifiers=@wire.MODIFIER_META,
          text="",
        ),
      )
      .unwrap(),
    )
    assert_eq(ancestor_cmd_y_hits.val, 2)
    assert_eq(menu_cmd_y_hits.val, 1)
    ancestor_consume_cmd_y.val = false

    // 6. macOS Cmd+Y WITH Redo history -> executes redo(), consumes and stops propagation.
    ignore(
      host
      .send_event(
        @wire.HostEvent::KeyEvent(
          key_kind=@wire.KEY_KIND_DOWN,
          key_code_tag=@wire.KEY_CODE_CHAR,
          key_arg=122,
          modifiers=@wire.MODIFIER_META,
          text="",
        ),
      )
      .unwrap(),
    )
    assert_true(ed.state().can_redo())
    let after_undo = ed.state().committed_text()
    ignore(
      host
      .send_event(
        @wire.HostEvent::KeyEvent(
          key_kind=@wire.KEY_KIND_DOWN,
          key_code_tag=@wire.KEY_CODE_CHAR,
          key_arg=121,
          modifiers=@wire.MODIFIER_META,
          text="",
        ),
      )
      .unwrap(),
    )
    assert_true(ed.state().committed_text() != after_undo)
    assert_eq(ed.state().committed_text(), "ké")
    assert_eq(ancestor_cmd_y_hits.val, 2)
    assert_eq(menu_cmd_y_hits.val, 1)
    assert_true(session.last_key_handled())

    ed_view_ref.val = None
    ignore(host.close().unwrap())
    assert_true(host.diagnostics().is_all_strictly_clean())
  }

  // Part B: Windows AltGr exclusion on register_command_shortcut + Ctrl+Y standard redo consumption
  {
    let ed_view_ref : Ref[@editor.TextEditorView?] = Ref(None)
    let ctrl_k_hits : Ref[Int32] = Ref(0)
    let altgr_e_cmd_hits : Ref[Int32] = Ref(0)
    let win_ancestor_y_hits : Ref[Int32] = Ref(0)

    let host = @app.VirtualHost::new(
      width=480.0,
      height=240.0,
      platform=@focus.PlatformKind::Windows,
      ctx => {
        ignore(
          ctx.register_command_shortcut(
            @focus.ShortcutCombo::primary(@focus.KeyCode::char("k")),
            _ => ctrl_k_hits.val = ctrl_k_hits.val + 1,
          ),
        )
        ignore(
          ctx.register_command_shortcut(
            @focus.ShortcutCombo::new(
              @focus.KeyCode::char("e"),
              modifiers=@focus.ShortcutModifiers::new(ctrl=true, alt=true),
            ),
            _ => altgr_e_cmd_hits.val = altgr_e_cmd_hits.val + 1,
          ),
        )
        let container_focus = ctx.register_focus_node(focusable=false)
        ignore(
          ctx.focus_manager().on_key(
            container_focus,
            kctx => {
              if kctx.event().key() == @focus.KeyCode::char("y") {
                win_ancestor_y_hits.val = win_ancestor_y_hits.val + 1
              }
            },
            scope=ctx.scope(),
          ),
        )
        let ed = @app.text_editor(
          ctx,
          initial_text="",
          config=@editor.EditorConfig::new(single_line=true),
          focused=true,
          focus_parent=container_focus,
          a11y_name="Win AltGr Command Editor",
        )
        ed_view_ref.val = Some(ed.view)
      },
    )

    let ed = ed_view_ref.val.unwrap()
    let altgr = @wire.MODIFIER_CTRL | @wire.MODIFIER_ALT

    // Ctrl+K fires command shortcut.
    ignore(
      host
      .send_event(
        @wire.HostEvent::KeyEvent(
          key_kind=@wire.KEY_KIND_DOWN,
          key_code_tag=@wire.KEY_CODE_CHAR,
          key_arg=107,
          modifiers=@wire.MODIFIER_CTRL,
          text="",
        ),
      )
      .unwrap(),
    )
    assert_eq(ctrl_k_hits.val, 1)

    // AltGr+E (Ctrl+Alt+E) is excluded by AllowPrimaryCommandOnly -> editor types "€".
    ignore(
      host
      .send_event(
        @wire.HostEvent::KeyEvent(
          key_kind=@wire.KEY_KIND_DOWN,
          key_code_tag=@wire.KEY_CODE_CHAR,
          key_arg=101,
          modifiers=altgr,
          text="€",
        ),
      )
      .unwrap(),
    )
    assert_eq(altgr_e_cmd_hits.val, 0)
    assert_eq(ed.state().committed_text(), "€")

    // Windows Ctrl+Y with no redo history still consumes as standard Windows Redo.
    assert_false(ed.state().can_redo())
    ignore(
      host
      .send_event(
        @wire.HostEvent::KeyEvent(
          key_kind=@wire.KEY_KIND_DOWN,
          key_code_tag=@wire.KEY_CODE_CHAR,
          key_arg=121,
          modifiers=@wire.MODIFIER_CTRL,
          text="",
        ),
      )
      .unwrap(),
    )
    assert_eq(win_ancestor_y_hits.val, 0)

    ed_view_ref.val = None
    ignore(host.close().unwrap())
    assert_true(host.diagnostics().is_all_strictly_clean())
  }
}

///|
test "M-02: dynamic slots (mount_keyed / mount_when_some / for_each) deterministic focus fallback priority" {
  let route_ref : Ref[@delta.Atom[String]?] = Ref(None)
  let opt_ref : Ref[@delta.Atom[Int32?]?] = Ref(None)
  let list_ref : Ref[@delta.RxList[String]?] = Ref(None)
  let panel_focus_ref : Ref[@focus.FocusId] = Ref(@focus.FocusId::none())
  let explicit_fb_ref : Ref[@focus.FocusId] = Ref(@focus.FocusId::none())
  let list_panel_focus_ref : Ref[@focus.FocusId] = Ref(@focus.FocusId::none())

  let host = @app.VirtualHost::new(
    width=640.0,
    height=400.0,
    ctx => {
      let route = @delta.atom(ctx.runtime(), "A")
      let opt : @delta.Atom[Int32?] = @delta.atom(ctx.runtime(), Some(1))
      let items = @delta.rx_list(ctx.runtime(), ["a", "b", "c"])
      route_ref.val = Some(route)
      opt_ref.val = Some(opt)
      list_ref.val = Some(items)

      let explicit_fb = ctx.register_focus_node(key="explicit_fb")
      explicit_fb_ref.val = explicit_fb

      let panel_focus = ctx.register_focus_node(key="panel_focus")
      panel_focus_ref.val = panel_focus
      let panel_ctx = ctx.with_focus_parent(panel_focus)

      panel_ctx.mount_keyed(
        () => route.get(),
        (bctx, k) => {
          if k == "A" {
            ignore(bctx.register_focus_node(key="route_a_btn"))
          } else if k == "B" {
            ignore(bctx.register_focus_node(key="route_b_1", fallback=explicit_fb))
            ignore(bctx.register_focus_node(key="route_b_2"))
          } else if k == "C" {
            ignore(bctx.register_focus_node(key="route_c_1"))
          } else {
            // "D" mounts no focusable controls -> falls back to focusable ancestor `panel_focus`
            ignore(bctx.register_focus_node(focusable=false, key="route_d_inert"))
          }
        },
      )

      panel_ctx.mount_when_some(
        () => opt.get(),
        (sctx, v) => {
          ignore(sctx.register_focus_node(key="opt_" + v.to_string()))
        },
      )

      let list_panel_focus = ctx.register_focus_node(key="list_panel_focus")
      list_panel_focus_ref.val = list_panel_focus
      let list_ctx = ctx.with_focus_parent(list_panel_focus)
      list_ctx.for_each(
        items,
        key_of=s => s,
        render_item=(ictx, item_atom, _idx) => {
          let label = item_atom.peek()
          if label == "c" {
            ignore(
              ictx.register_focus_node(
                key="item_" + label,
                fallback=explicit_fb,
              ),
            )
          } else {
            ignore(ictx.register_focus_node(key="item_" + label))
          }
        },
      )
    },
  )

  let fm = host.app_session().focus_manager()
  let route = route_ref.val.unwrap()
  let opt = opt_ref.val.unwrap()
  let items = list_ref.val.unwrap()

  // 1. mount_keyed A -> B (no explicit fallback on A): settles to B's first focusable descendant `route_b_1`.
  let a_btn = fm.find_by_key("route_a_btn").unwrap()
  assert_true(fm.focus(a_btn))
  route.set("B")
  ignore(host.render_frame())
  let b1 = fm.find_by_key("route_b_1").unwrap()
  assert_eq(fm.focused(), Some(b1))

  // 2. mount_keyed B -> C (`route_b_1` has explicit fallback): explicit fallback wins over `route_c_1`.
  route.set("C")
  ignore(host.render_frame())
  assert_eq(fm.focused(), Some(explicit_fb_ref.val))

  // 3. mount_keyed C -> D (D has no focusable controls): falls back to surviving ancestor `panel_focus`.
  let c1 = fm.find_by_key("route_c_1").unwrap()
  assert_true(fm.focus(c1))
  route.set("D")
  ignore(host.render_frame())
  assert_eq(fm.focused(), Some(panel_focus_ref.val))

  // 4. mount_when_some: Some(1) -> Some(2) lands on `opt_2`; Some(2) -> None falls back to `panel_focus`.
  let opt1 = fm.find_by_key("opt_1").unwrap()
  assert_true(fm.focus(opt1))
  opt.set(Some(2))
  ignore(host.render_frame())
  let opt2 = fm.find_by_key("opt_2").unwrap()
  assert_eq(fm.focused(), Some(opt2))
  opt.set(None)
  ignore(host.render_frame())
  assert_eq(fm.focused(), Some(panel_focus_ref.val))

  // 5. for_each: simultaneously delete focused "b" and reorder remaining items to ["c", "a"] ->
  //    after_batch sync aligns focus tree BEFORE deferred fallback settles, so focus lands on "c" (new first).
  let item_b = fm.find_by_key("item_b").unwrap()
  assert_true(fm.focus(item_b))
  items.replace_data(["c", "a"])
  ignore(host.render_frame())
  let item_c = fm.find_by_key("item_c").unwrap()
  let item_a = fm.find_by_key("item_a").unwrap()
  assert_eq(fm.focused(), Some(item_c))

  // 6. for_each: delete focused "c" (has explicit fallback) -> explicit fallback wins over surviving "a".
  ignore(items.shift())
  ignore(host.render_frame())
  assert_eq(fm.focused(), Some(explicit_fb_ref.val))

  // 7. for_each: delete last remaining focused item "a" -> falls back to focusable ancestor `list_panel_focus`.
  assert_true(fm.focus(item_a))
  items.clear()
  ignore(host.render_frame())
  assert_eq(fm.focused(), Some(list_panel_focus_ref.val))

  route_ref.val = None
  opt_ref.val = None
  list_ref.val = None
  ignore(host.close().unwrap())
  assert_true(host.diagnostics().is_all_strictly_clean())
}

///|
test "M-02: BoxBuilder::a11y merges A11Y_ACTION_MASK_FOCUS by default for focusable focus_node and respects explicit action_mask" {
  let default_focus_aid : Ref[@a11y.A11yNodeId] = Ref(@a11y.A11yNodeId::none())
  let default_focus_fid : Ref[@focus.FocusId] = Ref(@focus.FocusId::none())
  let explicit_zero_aid : Ref[@a11y.A11yNodeId] = Ref(@a11y.A11yNodeId::none())
  let explicit_zero_fid : Ref[@focus.FocusId] = Ref(@focus.FocusId::none())
  let explicit_press_aid : Ref[@a11y.A11yNodeId] = Ref(@a11y.A11yNodeId::none())
  let non_focusable_aid : Ref[@a11y.A11yNodeId] = Ref(@a11y.A11yNodeId::none())
  let no_focus_aid : Ref[@a11y.A11yNodeId] = Ref(@a11y.A11yNodeId::none())

  let host = @app.VirtualHost::new(
    width=480.0,
    height=240.0,
    ctx => {
      let f_default = ctx.register_focus_node(key="box_default")
      default_focus_fid.val = f_default
      let b_default = @app.box(ctx)
        ..a11y(name="Default Focus Box", focus_node=f_default)
        .handle()
      default_focus_aid.val = b_default.a11y_node()

      let f_zero = ctx.register_focus_node(key="box_zero")
      explicit_zero_fid.val = f_zero
      let b_zero = @app.box(ctx)
        ..a11y(name="Explicit Zero Box", action_mask=0, focus_node=f_zero)
        .handle()
      explicit_zero_aid.val = b_zero.a11y_node()

      let f_press = ctx.register_focus_node(key="box_press")
      let b_press = @app.box(ctx)
        ..a11y(
          name="Explicit Press Box",
          action_mask=@a11y.A11Y_ACTION_MASK_PRESS,
          focus_node=f_press,
        )
        .handle()
      explicit_press_aid.val = b_press.a11y_node()

      let f_inert = ctx.register_focus_node(focusable=false, key="box_inert")
      let b_inert = @app.box(ctx)
        ..a11y(name="Non-Focusable Box", focus_node=f_inert)
        .handle()
      non_focusable_aid.val = b_inert.a11y_node()

      let b_none = @app.box(ctx)..a11y(name="No Focus Box").handle()
      no_focus_aid.val = b_none.a11y_node()
    },
  )

  ignore(host.render_frame())
  let a11y = host.app_session().a11y_tree()
  let fm = host.app_session().focus_manager()

  assert_eq(
    a11y.published_snapshot(default_focus_aid.val).unwrap().action_mask,
    @a11y.A11Y_ACTION_MASK_FOCUS,
  )
  assert_eq(a11y.published_snapshot(explicit_zero_aid.val).unwrap().action_mask, 0)
  assert_eq(
    a11y.published_snapshot(explicit_press_aid.val).unwrap().action_mask,
    @a11y.A11Y_ACTION_MASK_PRESS,
  )
  assert_eq(a11y.published_snapshot(non_focusable_aid.val).unwrap().action_mask, 0)
  assert_eq(a11y.published_snapshot(no_focus_aid.val).unwrap().action_mask, 0)

  // End-to-end A11yAction::Focus succeeds on default-merged box and is rejected on explicit action_mask=0 box.
  ignore(
    host
    .send_event(
      @wire.HostEvent::A11yAction(
        node_id=default_focus_aid.val.raw(),
        action=@a11y.A11Y_ACTION_TAG_FOCUS,
        text="",
      ),
    )
    .unwrap(),
  )
  assert_eq(fm.focused(), Some(default_focus_fid.val))

  ignore(
    host
    .send_event(
      @wire.HostEvent::A11yAction(
        node_id=explicit_zero_aid.val.raw(),
        action=@a11y.A11Y_ACTION_TAG_FOCUS,
        text="",
      ),
    )
    .unwrap(),
  )
  assert_eq(fm.focused(), Some(default_focus_fid.val))
  assert_true(fm.focused() != Some(explicit_zero_fid.val))

  ignore(host.close().unwrap())
  assert_true(host.diagnostics().is_all_strictly_clean())
}
