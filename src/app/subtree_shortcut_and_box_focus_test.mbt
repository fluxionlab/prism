///|
test "M-02.1: full subtree Escape matrix (IME -> sub-overlay on_key + NodeRemoved fallback -> panel AfterBubble -> sibling isolation)" {
  let show_sub_overlay_ref : Ref[@delta.Atom[Bool]?] = Ref(None)
  let panel_a_focus_ref : Ref[@focus.FocusId] = Ref(@focus.FocusId::none())
  let pane_b_focus_ref : Ref[@focus.FocusId] = Ref(@focus.FocusId::none())
  let ed_a_focus_ref : Ref[@focus.FocusId] = Ref(@focus.FocusId::none())
  let ed_a_view_ref : Ref[@editor.TextEditorView?] = Ref(None)
  let sub_ed_focus_ref : Ref[@focus.FocusId] = Ref(@focus.FocusId::none())
  let sub_ed_view_ref : Ref[@editor.TextEditorView?] = Ref(None)
  let ed_b_focus_ref : Ref[@focus.FocusId] = Ref(@focus.FocusId::none())

  let sub_overlay_closed : Ref[Int32] = Ref(0)
  let panel_a_closed : Ref[Int32] = Ref(0)
  let pane_b_closed : Ref[Int32] = Ref(0)

  let host = @app.VirtualHost::new(
    width=800.0,
    height=480.0,
    platform=@focus.PlatformKind::MacOS,
    ctx => {
      let show_sub_overlay = @delta.atom(ctx.runtime(), true)
      show_sub_overlay_ref.val = Some(show_sub_overlay)

      @app.box(ctx)
      ..style(@layout.flex_row().with_size(@layout.px(800.0), @layout.px(480.0)))
      ..children(rctx => {
        // Panel A: focusable container excluded from Tab ring (`tab_index = -1`).
        let panel_a = @app.box(rctx)
          ..style(
            @layout.flex_column()
            .with_size(@layout.px(400.0), @layout.px(480.0))
            .with_padding(@layout.edges_xy(12.0, 12.0)),
          )
          ..focusable(true)
          ..tab_index(-1)
          ..children(pctx => {
            let ed_a = @app.text_editor(
              pctx,
              initial_text="panel-a",
              config=@editor.EditorConfig::new(single_line=true),
              style=@editor.EditorViewStyle::new(
                box_style=@layout.flex_column().with_size(
                  @layout.px(240.0),
                  @layout.px(32.0),
                ),
              ),
              focused=false,
              a11y_name="Panel A Editor",
            )
            ed_a_focus_ref.val = ed_a.focus_id
            ed_a_view_ref.val = Some(ed_a.view)

            // Secondary sub-overlay inside Panel A with its own Phase 2 on_key Escape handler.
            pctx.mount_dynamic(() => show_sub_overlay.get(), octx => {
              let sub_box = @app.box(octx)
                ..style(
                  @layout.flex_column().with_size(
                    @layout.px(260.0),
                    @layout.px(80.0),
                  ),
                )
                ..focusable(true)
                ..tab_index(-1)
                ..children(sctx => {
                  let sub_ed = @app.text_editor(
                    sctx,
                    initial_text="sub",
                    config=@editor.EditorConfig::new(single_line=true),
                    style=@editor.EditorViewStyle::new(
                      box_style=@layout.flex_column().with_size(
                        @layout.px(220.0),
                        @layout.px(32.0),
                      ),
                    ),
                    focused=true,
                    a11y_name="Sub Overlay Editor",
                  )
                  sub_ed_focus_ref.val = sub_ed.focus_id
                  sub_ed_view_ref.val = Some(sub_ed.view)
                })
                .handle()
              ignore(
                octx.focus_manager().on_key(
                  sub_box.focus_group(),
                  kctx => {
                    let ev = kctx.event()
                    if ev.is_down_or_repeat() &&
                      ev.key() == @focus.KeyCode::Escape {
                      sub_overlay_closed.val = sub_overlay_closed.val + 1
                      show_sub_overlay.set(false)
                      kctx.consume()
                    }
                  },
                  scope=octx.scope(),
                ),
              )
            })
          })
          .handle()
        panel_a_focus_ref.val = panel_a.focus_group()
        ignore(
          rctx.register_shortcut(
            @focus.ShortcutCombo::new(@focus.KeyCode::Escape),
            _ => panel_a_closed.val = panel_a_closed.val + 1,
            target=@focus.ShortcutScope::subtree(panel_a.focus_group()),
            phase=@focus.ShortcutPhase::AfterBubble,
          ),
        )

        // Sibling Pane B: completely independent subtree Escape shortcut.
        let pane_b = @app.box(rctx)
          ..style(
            @layout.flex_column()
            .with_size(@layout.px(400.0), @layout.px(480.0))
            .with_padding(@layout.edges_xy(12.0, 12.0)),
          )
          ..focusable(true)
          ..tab_index(-1)
          ..children(bctx => {
            let ed_b = @app.text_editor(
              bctx,
              initial_text="pane-b",
              config=@editor.EditorConfig::new(single_line=true),
              style=@editor.EditorViewStyle::new(
                box_style=@layout.flex_column().with_size(
                  @layout.px(240.0),
                  @layout.px(32.0),
                ),
              ),
              focused=false,
              a11y_name="Pane B Editor",
            )
            ed_b_focus_ref.val = ed_b.focus_id
          })
          .handle()
        pane_b_focus_ref.val = pane_b.focus_group()
        ignore(
          rctx.register_shortcut(
            @focus.ShortcutCombo::new(@focus.KeyCode::Escape),
            _ => pane_b_closed.val = pane_b_closed.val + 1,
            target=@focus.ShortcutScope::subtree(pane_b.focus_group()),
            phase=@focus.ShortcutPhase::AfterBubble,
          ),
        )
      })
      .mount()
    },
  )

  let session = host.app_session()
  let fm = session.focus_manager()
  let ed_a_view = ed_a_view_ref.val.unwrap()
  let sub_ed_view = sub_ed_view_ref.val.unwrap()
  let show_sub_overlay = show_sub_overlay_ref.val.unwrap()

  assert_eq(fm.focused(), Some(sub_ed_focus_ref.val))

  // 1. IME composing inside sub-overlay TextEditor + Escape:
  //    ONLY cancels IME preedit; does NOT close sub-overlay or Panel A.
  ignore(
    host
    .send_event(
      @wire.HostEvent::ImeSetMarkedText(
        text="nihao",
        sub_sel_start=5,
        sub_sel_len=0,
        rep_start=-1,
        rep_len=0,
      ),
    )
    .unwrap(),
  )
  assert_true(sub_ed_view.state().has_marked_text())
  assert_true(host.has_active_ime_composition())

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
  assert_false(sub_ed_view.state().has_marked_text())
  assert_false(host.has_active_ime_composition())
  assert_true(show_sub_overlay.peek())
  assert_eq(sub_overlay_closed.val, 0)
  assert_eq(panel_a_closed.val, 0)
  assert_eq(pane_b_closed.val, 0)
  assert_true(session.last_key_handled())

  // 2. Non-IME Escape inside sub-overlay:
  //    Phase 2 on_key closes sub-overlay, consumes event (Panel A NOT closed),
  //    and unmount triggers NodeRemoved fallback directly onto panel_a.focus_group().
  sub_ed_view_ref.val = None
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
  assert_false(show_sub_overlay.peek())
  assert_eq(sub_overlay_closed.val, 1)
  assert_eq(panel_a_closed.val, 0)
  assert_eq(pane_b_closed.val, 0)
  assert_eq(fm.focused(), Some(panel_a_focus_ref.val))

  // 3. Pressing Escape again while focus is on panel_a.focus_group():
  //    hits ShortcutScope::subtree(panel_a) + AfterBubble -> closes Panel A.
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
  assert_eq(panel_a_closed.val, 1)
  assert_eq(pane_b_closed.val, 0)
  assert_true(session.last_key_handled())

  // 4. Focus Panel A's TextEditor (ed_a):
  //    - During IME, Escape only cancels IME (does NOT close Panel A);
  //    - Outside IME, Escape is not consumed by editor -> hits Panel A AfterBubble.
  assert_true(fm.focus(ed_a_focus_ref.val))
  ignore(
    host
    .send_event(
      @wire.HostEvent::ImeSetMarkedText(
        text="zhong",
        sub_sel_start=5,
        sub_sel_len=0,
        rep_start=-1,
        rep_len=0,
      ),
    )
    .unwrap(),
  )
  assert_true(ed_a_view.state().has_marked_text())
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
  assert_false(ed_a_view.state().has_marked_text())
  assert_eq(panel_a_closed.val, 1)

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
  assert_eq(panel_a_closed.val, 2)
  assert_eq(pane_b_closed.val, 0)

  // 5. Sibling pane isolation: focus Pane B editor or Pane B root -> Escape
  //    triggers ONLY Pane B's shortcut, NEVER Panel A's shortcut.
  assert_true(fm.focus(ed_b_focus_ref.val))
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
  assert_eq(panel_a_closed.val, 2)
  assert_eq(pane_b_closed.val, 1)

  assert_true(fm.focus(pane_b_focus_ref.val))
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
  assert_eq(panel_a_closed.val, 2)
  assert_eq(pane_b_closed.val, 2)

  show_sub_overlay_ref.val = None
  ed_a_view_ref.val = None
  ignore(host.close().unwrap())
  assert_true(host.diagnostics().is_all_strictly_clean())
}

///|
test "M-02.1: BoxBuilder focus_group, focusable(Bool), tab_index(-1), background click focus, and non-stealing child clicks" {
  let panel_ref : Ref[@app.BoxBuilder?] = Ref(None)
  let inner_panel_ref : Ref[@app.BoxBuilder?] = Ref(None)
  let decor_text_scene_ref : Ref[@locus.SceneNodeId] = Ref(
    @locus.SceneNodeId::none(),
  )
  let btn_before_ref : Ref[@app.ButtonBuilder?] = Ref(None)
  let ed_inside_focus_ref : Ref[@focus.FocusId] = Ref(@focus.FocusId::none())
  let ed_inside_scene_ref : Ref[@locus.SceneNodeId] = Ref(
    @locus.SceneNodeId::none(),
  )
  let btn_inside_ref : Ref[@app.ButtonBuilder?] = Ref(None)
  let btn_after_ref : Ref[@app.ButtonBuilder?] = Ref(None)

  let host = @app.VirtualHost::new(
    width=640.0,
    height=480.0,
    ctx => {
      @app.box(ctx)
      ..style(
        @layout.flex_column()
        .with_size(@layout.px(640.0), @layout.px(480.0))
        .with_gap(@layout.lp_px(8.0), @layout.lp_px(8.0)),
      )
      ..children(rctx => {
        let b_before = @app.button(rctx, () => "Before")
          ..style(
            @layout.flex_row().with_size(@layout.px(120.0), @layout.px(32.0)),
          )
          ..focusable(key="btn_before")
          .handle()
        btn_before_ref.val = Some(b_before)

        // Test reverse call order (`tab_index(-1)` before `focusable(true)`).
        let panel = @app.box(rctx)
          ..style(
            @layout.flex_column()
            .with_size(@layout.px(500.0), @layout.px(320.0))
            .with_padding(@layout.edges_xy(12.0, 12.0))
            .with_gap(@layout.lp_px(8.0), @layout.lp_px(8.0)),
          )
          ..tab_index(-1)
          ..focusable(true)
          ..children(pctx => {
            let decor = @app.static_text(pctx, "Header Label")
              ..style(
                @layout.flex_row().with_size(@layout.px(200.0), @layout.px(24.0)),
              )
              .handle()
            decor_text_scene_ref.val = decor.scene_node()

            let ed = @app.text_editor(
              pctx,
              initial_text="hello",
              config=@editor.EditorConfig::new(single_line=true),
              style=@editor.EditorViewStyle::new(
                box_style=@layout.flex_column().with_size(
                  @layout.px(240.0),
                  @layout.px(32.0),
                ),
              ),
              focused=false,
              a11y_name="Inside Editor",
            )
            ed_inside_focus_ref.val = ed.focus_id
            ed_inside_scene_ref.val = ed.view.scene_root()

            let b_in = @app.button(pctx, () => "Inside")
              ..style(
                @layout.flex_row().with_size(@layout.px(120.0), @layout.px(32.0)),
              )
              ..focusable(key="btn_inside")
              .handle()
            b_in.on_click(() => {
              ignore(pctx.focus_manager().focus(b_in.focus_node()))
            })
            btn_inside_ref.val = Some(b_in)

            // Nested focusable box with explicit background inside transparent focusable panel.
            let inner_panel = @app.box(pctx)
              ..style(
                @layout.flex_column().with_size(
                  @layout.px(200.0),
                  @layout.px(80.0),
                ),
              )
              ..background(@locus.Color::from_rgb8(240, 244, 248))
              ..focusable(true)
              ..tab_index(-1)
              .handle()
            inner_panel_ref.val = Some(inner_panel)
          })
          .handle()
        panel_ref.val = Some(panel)

        let b_after = @app.button(rctx, () => "After")
          ..style(
            @layout.flex_row().with_size(@layout.px(120.0), @layout.px(32.0)),
          )
          ..focusable(key="btn_after")
          .handle()
        btn_after_ref.val = Some(b_after)
      })
      .mount()
    },
  )

  let session = host.app_session()
  let fm = session.focus_manager()
  let scene = session.scene_graph()
  let panel = panel_ref.val.unwrap()
  let inner_panel = inner_panel_ref.val.unwrap()
  let btn_before = btn_before_ref.val.unwrap()
  let btn_inside = btn_inside_ref.val.unwrap()
  let btn_after = btn_after_ref.val.unwrap()

  // 1. Focus ring excludes both `tab_index = -1` container boxes.
  let ring = fm.focus_ring()
  assert_eq(ring, [
    btn_before.focus_node(),
    ed_inside_focus_ref.val,
    btn_inside.focus_node(),
    btn_after.focus_node(),
  ])

  // Tab / Shift+Tab cycle skips panel and inner_panel completely.
  assert_true(fm.focus(btn_before.focus_node()))
  ignore(
    host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_TAB,
        key_arg=0,
        modifiers=0,
        text="",
      ),
    )
    .unwrap(),
  )
  assert_eq(fm.focused(), Some(ed_inside_focus_ref.val))
  ignore(
    host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_TAB,
        key_arg=0,
        modifiers=0,
        text="",
      ),
    )
    .unwrap(),
  )
  assert_eq(fm.focused(), Some(btn_inside.focus_node()))
  ignore(
    host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_TAB,
        key_arg=0,
        modifiers=0,
        text="",
      ),
    )
    .unwrap(),
  )
  assert_eq(fm.focused(), Some(btn_after.focus_node()))

  let panel_rect = @widgets.anchor_world_rect(scene, panel.scene_node()).unwrap()
  let decor_rect = @widgets.anchor_world_rect(scene, decor_text_scene_ref.val).unwrap()
  let ed_rect = @widgets.anchor_world_rect(scene, ed_inside_scene_ref.val).unwrap()
  let btn_in_rect = @widgets.anchor_world_rect(scene, btn_inside.scene_node()).unwrap()
  let inner_rect = @widgets.anchor_world_rect(scene, inner_panel.scene_node()).unwrap()

  // 2. Clicking TextEditor inside panel focuses TextEditor; outer panel does NOT steal focus.
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerDown(
        pointer_id=0,
        x=ed_rect.min_x() + 10.0,
        y=ed_rect.min_y() + 10.0,
        button=@locus.MouseButton::Left,
        modifiers=0,
        click_count=1,
      ),
    )
    .unwrap(),
  )
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerUp(
        pointer_id=0,
        x=ed_rect.min_x() + 10.0,
        y=ed_rect.min_y() + 10.0,
        button=@locus.MouseButton::Left,
        modifiers=0,
        click_count=0,
      ),
    )
    .unwrap(),
  )
  assert_eq(fm.focused(), Some(ed_inside_focus_ref.val))

  // 3. Clicking panel blank background (bottom-right empty area) moves focus from editor to panel.focus_group().
  let blank_x = panel_rect.max_x() - 10.0
  let blank_y = panel_rect.max_y() - 10.0
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerDown(
        pointer_id=0,
        x=blank_x,
        y=blank_y,
        button=@locus.MouseButton::Left,
        modifiers=0,
        click_count=1,
      ),
    )
    .unwrap(),
  )
  assert_eq(fm.focused(), Some(panel.focus_group()))

  // 4. Clicking focusable child button inside panel does NOT get stolen by panel.
  assert_true(fm.focus(ed_inside_focus_ref.val))
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerDown(
        pointer_id=0,
        x=btn_in_rect.min_x() + 10.0,
        y=btn_in_rect.min_y() + 10.0,
        button=@locus.MouseButton::Left,
        modifiers=0,
        click_count=1,
      ),
    )
    .unwrap(),
  )
  assert_eq(fm.focused(), Some(ed_inside_focus_ref.val))
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerUp(
        pointer_id=0,
        x=btn_in_rect.min_x() + 10.0,
        y=btn_in_rect.min_y() + 10.0,
        button=@locus.MouseButton::Left,
        modifiers=0,
        click_count=0,
      ),
    )
    .unwrap(),
  )
  assert_eq(fm.focused(), Some(btn_inside.focus_node()))

  // 5. Clicking a non-focusable decorative text inside panel focuses panel.focus_group().
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerDown(
        pointer_id=0,
        x=decor_rect.min_x() + 10.0,
        y=decor_rect.min_y() + 10.0,
        button=@locus.MouseButton::Left,
        modifiers=0,
        click_count=1,
      ),
    )
    .unwrap(),
  )
  assert_eq(fm.focused(), Some(panel.focus_group()))

  // 6. Clicking nested focusable inner_panel focuses inner_panel.focus_group()
  //    without outer panel stealing focus.
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerDown(
        pointer_id=0,
        x=inner_rect.min_x() + 10.0,
        y=inner_rect.min_y() + 10.0,
        button=@locus.MouseButton::Left,
        modifiers=0,
        click_count=1,
      ),
    )
    .unwrap(),
  )
  assert_eq(fm.focused(), Some(inner_panel.focus_group()))

  // 7. Toggling focusable(false) removes router listener and prevents background click focus;
  //    re-enabling focusable(true) restores it cleanly without duplicate listeners.
  let listeners_enabled = session.pointer_router().diagnostics().active_listeners
  panel.focusable(false)
  assert_eq(
    session.pointer_router().diagnostics().active_listeners,
    listeners_enabled - 1,
  )
  assert_eq(fm.node_scene_node(panel.focus_group()), None)
  assert_true(fm.focus(btn_before.focus_node()))
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerDown(
        pointer_id=0,
        x=blank_x,
        y=blank_y,
        button=@locus.MouseButton::Left,
        modifiers=0,
        click_count=1,
      ),
    )
    .unwrap(),
  )
  assert_eq(fm.focused(), Some(btn_before.focus_node()))

  panel.focusable(true)
  panel.focusable(true) // idempotent: no duplicate listener
  assert_eq(
    session.pointer_router().diagnostics().active_listeners,
    listeners_enabled,
  )
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerDown(
        pointer_id=0,
        x=blank_x,
        y=blank_y,
        button=@locus.MouseButton::Left,
        modifiers=0,
        click_count=1,
      ),
    )
    .unwrap(),
  )
  assert_eq(fm.focused(), Some(panel.focus_group()))

  panel_ref.val = None
  inner_panel_ref.val = None
  btn_before_ref.val = None
  btn_inside_ref.val = None
  btn_after_ref.val = None
  ignore(host.close().unwrap())
  assert_true(host.diagnostics().is_all_strictly_clean())
}

///|
test "M-02.1: ViewCtx::register_shortcut & register_command_shortcut AfterBubble with path_len==0 Global/Trap and MenuBar non-collision" {
  let global_ab_hits : Ref[Int32] = Ref(0)
  let trap_ab_hits : Ref[Int32] = Ref(0)
  let menu_hits : Ref[Int32] = Ref(0)
  let cmd_k_ab_hits : Ref[Int32] = Ref(0)
  let plain_k_ab_hits : Ref[Int32] = Ref(0)
  let cmd_y_ab_hits : Ref[Int32] = Ref(0)
  let ed_focus_ref : Ref[@focus.FocusId] = Ref(@focus.FocusId::none())
  let ed_view_ref : Ref[@editor.TextEditorView?] = Ref(None)
  let trap_box_focus_ref : Ref[@focus.FocusId] = Ref(@focus.FocusId::none())
  let register_trap_cb : Ref[(() -> @focus.TrapId)?] = Ref(None)

  let host = @app.VirtualHost::new(
    width=480.0,
    height=320.0,
    platform=@focus.PlatformKind::MacOS,
    ctx => {
      // Global AfterBubble Escape (must also fire when focused() == None and beat MenuBar).
      ignore(
        ctx.register_shortcut(
          @focus.ShortcutCombo::new(@focus.KeyCode::Escape),
          _ => global_ab_hits.val = global_ab_hits.val + 1,
          phase=@focus.ShortcutPhase::AfterBubble,
        ),
      )
      ctx.set_menu_bar((mb, scope) => {
        let edit_menu = mb.add_submenu("Edit", scope~)
        ignore(
          mb.add_item(
            @shell.MenuItemOptions::action(
              "Cancel",
              @shell.MenuCommandId::from_raw(201).unwrap(),
              shortcut=@focus.ShortcutCombo::new(@focus.KeyCode::Escape),
            ),
            parent=edit_menu,
            on_command=() => menu_hits.val = menu_hits.val + 1,
            scope~,
          ),
        )
      })

      let panel = @app.box(ctx)
        ..style(@layout.flex_column().with_size(@layout.px(320.0), @layout.px(120.0)))
        ..focusable(true)
        ..tab_index(-1)
        ..children(pctx => {
          let ed = @app.text_editor(
            pctx,
            initial_text="abc",
            config=@editor.EditorConfig::new(single_line=true),
            focused=false,
            a11y_name="Command AfterBubble Editor",
          )
          ed_focus_ref.val = ed.focus_id
          ed_view_ref.val = Some(ed.view)
        })
        .handle()
      ignore(
        ctx.register_command_shortcut(
          @focus.ShortcutCombo::new(@focus.KeyCode::char("k")),
          _ => plain_k_ab_hits.val = plain_k_ab_hits.val + 1,
          target=@focus.ShortcutScope::subtree(panel.focus_group()),
          phase=@focus.ShortcutPhase::AfterBubble,
        ),
      )
      ignore(
        ctx.register_command_shortcut(
          @focus.ShortcutCombo::primary(@focus.KeyCode::char("k")),
          _ => cmd_k_ab_hits.val = cmd_k_ab_hits.val + 1,
          target=@focus.ShortcutScope::subtree(panel.focus_group()),
          phase=@focus.ShortcutPhase::AfterBubble,
        ),
      )
      ignore(
        ctx.register_command_shortcut(
          @focus.ShortcutCombo::primary(@focus.KeyCode::char("y")),
          _ => cmd_y_ab_hits.val = cmd_y_ab_hits.val + 1,
          target=@focus.ShortcutScope::subtree(panel.focus_group()),
          phase=@focus.ShortcutPhase::AfterBubble,
        ),
      )

      let trap_box = @app.box(ctx).handle()
      trap_box_focus_ref.val = trap_box.focus_group()
      register_trap_cb.val = Some(() => {
        let tid = ctx.push_focus_trap(
          trap_box.focus_group(),
          restore_on_pop=false,
          block_global_shortcuts=true,
        )
        ignore(
          ctx.register_shortcut(
            @focus.ShortcutCombo::new(@focus.KeyCode::Escape),
            _ => trap_ab_hits.val = trap_ab_hits.val + 1,
            target=@focus.ShortcutScope::Trap(tid),
            phase=@focus.ShortcutPhase::AfterBubble,
          ),
        )
        tid
      })
    },
  )

  let session = host.app_session()
  let fm = session.focus_manager()
  let ed = ed_view_ref.val.unwrap()

  // 1. No focus (path_len == 0): Global AfterBubble Escape fires and prevents MenuBar fallback.
  assert_eq(fm.focused(), None)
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
  assert_eq(global_ab_hits.val, 1)
  assert_eq(menu_hits.val, 0)
  assert_true(session.last_key_handled())

  // 2. Active trap with block_global_shortcuts=true and path_len == 0:
  //    Global AfterBubble is blocked; Trap AfterBubble fires.
  let tid = (register_trap_cb.val.unwrap())()
  assert_eq(fm.focused(), None)
  assert_true(trap_box_focus_ref.val.is_valid())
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
  assert_eq(global_ab_hits.val, 1)
  assert_eq(trap_ab_hits.val, 1)
  assert_true(fm.pop_trap(tid))

  // 3. register_command_shortcut(phase=AfterBubble) with editable editor focused:
  //    - Plain 'k' is filtered by AllowPrimaryCommandOnly & typed into editor;
  //    - Cmd+K fires AfterBubble;
  //    - macOS Cmd+Y without redo history is NOT consumed by editor -> fires AfterBubble;
  //    - macOS Cmd+Y WITH redo history IS consumed by editor in Phase 2c -> does NOT fire AfterBubble!
  assert_true(fm.focus(ed_focus_ref.val))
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
  assert_eq(plain_k_ab_hits.val, 0)
  assert_eq(ed.state().committed_text(), "abck")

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
  assert_eq(cmd_k_ab_hits.val, 1)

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
  assert_eq(cmd_y_ab_hits.val, 1)

  // Undo 'k' so redo history exists -> Cmd+Y is now consumed by editor in Phase 2c!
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
  assert_eq(ed.state().committed_text(), "abck")
  assert_eq(cmd_y_ab_hits.val, 1)

  ed_view_ref.val = None
  register_trap_cb.val = None
  ignore(host.close().unwrap())
  assert_true(host.diagnostics().is_all_strictly_clean())
}

///|
test "REQ-02: cross-pane click on focusable button moves focus to target BoxBuilder and routes subtree Escape" {
  let pane_a_ref : Ref[@app.BoxBuilder?] = Ref(None)
  let pane_b_ref : Ref[@app.BoxBuilder?] = Ref(None)
  let inner_box_b_ref : Ref[@app.BoxBuilder?] = Ref(None)
  let ed_a_focus_ref : Ref[@focus.FocusId] = Ref(@focus.FocusId::none())
  let ed_b_focus_ref : Ref[@focus.FocusId] = Ref(@focus.FocusId::none())
  let ed_b_scene_ref : Ref[@locus.SceneNodeId] = Ref(@locus.SceneNodeId::none())
  let btn_b_focusable_ref : Ref[@app.ButtonBuilder?] = Ref(None)
  let btn_b_nonfocus_ref : Ref[@app.ButtonBuilder?] = Ref(None)

  let pane_a_esc : Ref[Int32] = Ref(0)
  let pane_b_esc : Ref[Int32] = Ref(0)
  let btn_b_focusable_clicks : Ref[Int32] = Ref(0)
  let btn_b_nonfocus_clicks : Ref[Int32] = Ref(0)

  let host = @app.VirtualHost::new(
    width=800.0,
    height=480.0,
    platform=@focus.PlatformKind::MacOS,
    ctx => {
      @app.box(ctx)
      ..style(@layout.flex_row().with_size(@layout.px(800.0), @layout.px(480.0)))
      ..children(rctx => {
        let pane_a = @app.box(rctx)
          ..style(
            @layout.flex_column()
            .with_size(@layout.px(400.0), @layout.px(480.0))
            .with_padding(@layout.edges_xy(12.0, 12.0))
            .with_gap(@layout.lp_px(8.0), @layout.lp_px(8.0)),
          )
          ..focusable(true)
          ..tab_index(-1)
          ..children(actx => {
            let ed_a = @app.text_editor(
              actx,
              initial_text="pane-a",
              config=@editor.EditorConfig::new(single_line=true),
              style=@editor.EditorViewStyle::new(
                box_style=@layout.flex_column().with_size(
                  @layout.px(240.0),
                  @layout.px(32.0),
                ),
              ),
              focused=true,
              a11y_name="Pane A Editor",
            )
            ed_a_focus_ref.val = ed_a.focus_id
          })
          .handle()
        pane_a_ref.val = Some(pane_a)
        ignore(
          rctx.register_shortcut(
            @focus.ShortcutCombo::new(@focus.KeyCode::Escape),
            _ => pane_a_esc.val = pane_a_esc.val + 1,
            target=@focus.ShortcutScope::subtree(pane_a.focus_group()),
            phase=@focus.ShortcutPhase::AfterBubble,
          ),
        )

        let pane_b = @app.box(rctx)
          ..style(
            @layout.flex_column()
            .with_size(@layout.px(400.0), @layout.px(480.0))
            .with_padding(@layout.edges_xy(12.0, 12.0))
            .with_gap(@layout.lp_px(8.0), @layout.lp_px(8.0)),
          )
          ..focusable(true)
          ..tab_index(-1)
          ..children(bctx => {
            let ed_b = @app.text_editor(
              bctx,
              initial_text="pane-b",
              config=@editor.EditorConfig::new(single_line=true),
              style=@editor.EditorViewStyle::new(
                box_style=@layout.flex_column().with_size(
                  @layout.px(240.0),
                  @layout.px(32.0),
                ),
              ),
              focused=false,
              a11y_name="Pane B Editor",
            )
            ed_b_focus_ref.val = ed_b.focus_id
            ed_b_scene_ref.val = ed_b.view.scene_root()

            // Focusable button that does NOT self-focus on PointerDown or on_click.
            let b_foc = @app.button(bctx, () => "Pane B Focusable")
              ..style(
                @layout.flex_row().with_size(@layout.px(180.0), @layout.px(32.0)),
              )
              ..focusable(key="btn_b_focusable")
              ..on_click(() => {
                btn_b_focusable_clicks.val = btn_b_focusable_clicks.val + 1
              })
              .handle()
            btn_b_focusable_ref.val = Some(b_foc)

            // Non-focusable interactive button inside Pane B.
            let b_nonfoc = @app.button(bctx, () => "Pane B NonFocus")
              ..style(
                @layout.flex_row().with_size(@layout.px(180.0), @layout.px(32.0)),
              )
              ..on_click(() => {
                btn_b_nonfocus_clicks.val = btn_b_nonfocus_clicks.val + 1
              })
              .handle()
            btn_b_nonfocus_ref.val = Some(b_nonfoc)

            // Nested focusable child box inside Pane B.
            let inner_b = @app.box(bctx)
              ..style(
                @layout.flex_column().with_size(
                  @layout.px(200.0),
                  @layout.px(60.0),
                ),
              )
              ..background(@locus.Color::from_rgb8(236, 240, 245))
              ..focusable(true)
              ..tab_index(-1)
              .handle()
            inner_box_b_ref.val = Some(inner_b)
          })
          .handle()
        pane_b_ref.val = Some(pane_b)
        ignore(
          rctx.register_shortcut(
            @focus.ShortcutCombo::new(@focus.KeyCode::Escape),
            _ => pane_b_esc.val = pane_b_esc.val + 1,
            target=@focus.ShortcutScope::subtree(pane_b.focus_group()),
            phase=@focus.ShortcutPhase::AfterBubble,
          ),
        )
      })
      .mount()
    },
  )

  ignore(host.render_frame())
  let session = host.app_session()
  let fm = session.focus_manager()
  let scene = session.scene_graph()
  let pane_a = pane_a_ref.val.unwrap()
  let pane_b = pane_b_ref.val.unwrap()
  let inner_box_b = inner_box_b_ref.val.unwrap()
  let btn_b_focusable = btn_b_focusable_ref.val.unwrap()
  let btn_b_nonfocus = btn_b_nonfocus_ref.val.unwrap()

  let btn_b_foc_rect = @widgets.anchor_world_rect(
    scene,
    btn_b_focusable.scene_node(),
  ).unwrap()
  let btn_b_nonfoc_rect = @widgets.anchor_world_rect(
    scene,
    btn_b_nonfocus.scene_node(),
  ).unwrap()
  let ed_b_rect = @widgets.anchor_world_rect(scene, ed_b_scene_ref.val).unwrap()
  let inner_b_rect = @widgets.anchor_world_rect(scene, inner_box_b.scene_node()).unwrap()

  let send_down = (x : Double, y : Double) => {
    ignore(
      host
      .send_event(
        @wire.HostEvent::PointerDown(
          pointer_id=0,
          x~,
          y~,
          button=@locus.MouseButton::Left,
          modifiers=0,
          click_count=1,
        ),
      )
      .unwrap(),
    )
  }
  let send_up = (x : Double, y : Double) => {
    ignore(
      host
      .send_event(
        @wire.HostEvent::PointerUp(
          pointer_id=0,
          x~,
          y~,
          button=@locus.MouseButton::Left,
          modifiers=0,
          click_count=0,
        ),
      )
      .unwrap(),
    )
  }
  let send_esc = () => {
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
  }

  // 1. Focus on Pane A editor -> cross-pane click on Pane B focusable button moves focus
  //    to pane_b.focus_group() immediately on PointerDown, fires click, and routes Escape to Pane B.
  assert_eq(fm.focused(), Some(ed_a_focus_ref.val))
  send_down(btn_b_foc_rect.min_x() + 10.0, btn_b_foc_rect.min_y() + 10.0)
  assert_eq(fm.focused(), Some(pane_b.focus_group()))
  send_up(btn_b_foc_rect.min_x() + 10.0, btn_b_foc_rect.min_y() + 10.0)
  assert_eq(btn_b_focusable_clicks.val, 1)
  assert_eq(fm.focused(), Some(pane_b.focus_group()))
  send_esc()
  assert_eq(pane_b_esc.val, 1)
  assert_eq(pane_a_esc.val, 0)

  // 2. Focus on pane_a.focus_group() -> cross-pane click on Pane B focusable button moves focus to Pane B.
  assert_true(fm.focus(pane_a.focus_group()))
  send_down(btn_b_foc_rect.min_x() + 10.0, btn_b_foc_rect.min_y() + 10.0)
  assert_eq(fm.focused(), Some(pane_b.focus_group()))
  send_up(btn_b_foc_rect.min_x() + 10.0, btn_b_foc_rect.min_y() + 10.0)
  assert_eq(btn_b_focusable_clicks.val, 2)

  // 3. Focus == None -> clicking Pane B focusable button moves focus into Pane B and routes Escape to Pane B.
  ignore(fm.clear_focus())
  assert_eq(fm.focused(), None)
  send_down(btn_b_foc_rect.min_x() + 10.0, btn_b_foc_rect.min_y() + 10.0)
  assert_eq(fm.focused(), Some(pane_b.focus_group()))
  send_up(btn_b_foc_rect.min_x() + 10.0, btn_b_foc_rect.min_y() + 10.0)
  assert_eq(btn_b_focusable_clicks.val, 3)
  send_esc()
  assert_eq(pane_b_esc.val, 2)
  assert_eq(pane_a_esc.val, 0)

  // 4. Existing behavior preserved: when focus is already in Pane B's TextEditor,
  //    clicking either focusable or non-focusable sibling button inside Pane B does NOT steal focus.
  assert_true(fm.focus(ed_b_focus_ref.val))
  send_down(btn_b_foc_rect.min_x() + 10.0, btn_b_foc_rect.min_y() + 10.0)
  assert_eq(fm.focused(), Some(ed_b_focus_ref.val))
  send_up(btn_b_foc_rect.min_x() + 10.0, btn_b_foc_rect.min_y() + 10.0)
  assert_eq(fm.focused(), Some(ed_b_focus_ref.val))
  assert_eq(btn_b_focusable_clicks.val, 4)

  send_down(btn_b_nonfoc_rect.min_x() + 10.0, btn_b_nonfoc_rect.min_y() + 10.0)
  assert_eq(fm.focused(), Some(ed_b_focus_ref.val))
  send_up(btn_b_nonfoc_rect.min_x() + 10.0, btn_b_nonfoc_rect.min_y() + 10.0)
  assert_eq(fm.focused(), Some(ed_b_focus_ref.val))
  assert_eq(btn_b_nonfocus_clicks.val, 1)

  // 5. Existing behavior preserved: from Pane A, clicking Pane B's TextEditor focuses ed_b (not pane_b),
  //    and clicking nested inner_box_b focuses inner_box_b (not outer pane_b).
  assert_true(fm.focus(ed_a_focus_ref.val))
  send_down(ed_b_rect.min_x() + 10.0, ed_b_rect.min_y() + 10.0)
  assert_eq(fm.focused(), Some(ed_b_focus_ref.val))
  send_up(ed_b_rect.min_x() + 10.0, ed_b_rect.min_y() + 10.0)
  assert_eq(fm.focused(), Some(ed_b_focus_ref.val))

  assert_true(fm.focus(ed_a_focus_ref.val))
  send_down(inner_b_rect.min_x() + 10.0, inner_b_rect.min_y() + 10.0)
  assert_eq(fm.focused(), Some(inner_box_b.focus_group()))
  send_up(inner_b_rect.min_x() + 10.0, inner_b_rect.min_y() + 10.0)
  assert_eq(fm.focused(), Some(inner_box_b.focus_group()))

  pane_a_ref.val = None
  pane_b_ref.val = None
  inner_box_b_ref.val = None
  btn_b_focusable_ref.val = None
  btn_b_nonfocus_ref.val = None
  ignore(host.close().unwrap())
  assert_true(host.diagnostics().is_all_strictly_clean())
}
