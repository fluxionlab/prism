///|
test "M-03 ButtonBuilder::bind_colors & bind_text_color hot-switch across normal/hover/pressed/disabled with zero relayout" {
  let dark_ref : Ref[@delta.Atom[Bool]?] = Ref(None)
  let disabled_ref : Ref[@delta.Atom[Bool]?] = Ref(None)
  let show_btn_ref : Ref[@delta.Atom[Bool]?] = Ref(None)
  let btn_scene_ref : Ref[@locus.SceneNodeId] = Ref(@locus.SceneNodeId::none())
  let label_scene_ref : Ref[@locus.SceneNodeId] = Ref(@locus.SceneNodeId::none())
  let btn_ref : Ref[@app.ButtonBuilder?] = Ref(None)

  let l_norm = @locus.Color::from_rgb8(240, 244, 248)
  let l_hov = @locus.Color::from_rgb8(226, 232, 240)
  let l_prs = @locus.Color::from_rgb8(203, 213, 225)
  let l_dis = @locus.Color::from_rgb8(241, 245, 249)
  let l_fg = @locus.Color::from_rgb8(15, 23, 42)

  let d_norm = @locus.Color::from_rgb8(37, 99, 235)
  let d_hov = @locus.Color::from_rgb8(59, 130, 246)
  let d_prs = @locus.Color::from_rgb8(29, 78, 216)
  let d_dis = @locus.Color::from_rgb8(71, 85, 105)
  let d_fg = @locus.Color::from_rgb8(248, 250, 252)

  let host = @app.VirtualHost::new(
    ctx => {
      let dark = ctx.atom(false)
      let disabled = ctx.atom(false)
      let show_btn = ctx.atom(true)
      dark_ref.val = Some(dark)
      disabled_ref.val = Some(disabled)
      show_btn_ref.val = Some(show_btn)

      @app.box(ctx)
      ..style(
        @layout.flex_column()
        .with_size(@layout.px(300.0), @layout.px(120.0))
        .with_padding(@layout.edges_xy(10.0, 10.0)),
      )
      ..children(c => {
        c.mount_dynamic(
          () => show_btn.get(),
          dc => {
            let b = @app.button(dc, () => "Apply")
              ..style(
                @layout.flex_row().with_size(@layout.px(120.0), @layout.px(36.0)),
              )
              ..bind_colors(
                normal=() => if dark.get() { d_norm } else { l_norm },
                hover=() => if dark.get() { d_hov } else { l_hov },
                pressed=() => if dark.get() { d_prs } else { l_prs },
                disabled=() => if dark.get() { d_dis } else { l_dis },
              )
              ..bind_text_color(() => if dark.get() { d_fg } else { l_fg })
              ..bind_disabled(() => disabled.get())
              .handle()
            btn_scene_ref.val = b.scene_node()
            let ch = dc.scene_graph().children(b.scene_node())
            if ch.length() > 0 {
              label_scene_ref.val = ch[0]
            }
            btn_ref.val = Some(b)
          },
        )
      })
      .mount()
    },
    width=300.0,
    height=120.0,
  )

  ignore(host.render_frame().unwrap())
  let dark = dark_ref.val.unwrap()
  let disabled = disabled_ref.val.unwrap()
  let show_btn = show_btn_ref.val.unwrap()
  let scene = host.app_session().scene_graph()
  let radii = @locus.CornerRadii::uniform(6.0)

  let expect_fill = (c : @locus.Color) => Some(
    @locus.NodeVisual::from_box(@locus.BoxVisual::solid(c, radii~)),
  )
  let expect_fg = (c : @locus.Color) => Some(
    @locus.NodeVisual::from_text_run(
      @locus.TextRunVisual::new(c),
      pointer_events=@locus.PointerEvents::None,
    ),
  )

  // Normal state: light -> dark with 0 layout patches & 0 text measures.
  assert_eq(scene.visual(btn_scene_ref.val), expect_fill(l_norm))
  assert_eq(scene.visual(label_scene_ref.val), expect_fg(l_fg))
  dark.set(true)
  ignore(host.render_frame().unwrap())
  assert_eq(host.last_stats().layout_patches, 0)
  assert_eq(host.last_stats().text_measure_calls, 0)
  assert_eq(scene.visual(btn_scene_ref.val), expect_fill(d_norm))
  assert_eq(scene.visual(label_scene_ref.val), expect_fg(d_fg))

  // Hover state: dark -> light live switch.
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerMove(
        pointer_id=0,
        x=40.0,
        y=24.0,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  assert_eq(scene.visual(btn_scene_ref.val), expect_fill(d_hov))
  dark.set(false)
  ignore(host.render_frame().unwrap())
  assert_eq(host.last_stats().layout_patches, 0)
  assert_eq(scene.visual(btn_scene_ref.val), expect_fill(l_hov))
  assert_eq(scene.visual(label_scene_ref.val), expect_fg(l_fg))

  // Pressed state: light -> dark live switch.
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerDown(
        pointer_id=0,
        x=40.0,
        y=24.0,
        button=@locus.MouseButton::Left,
        click_count=1,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  assert_eq(scene.visual(btn_scene_ref.val), expect_fill(l_prs))
  dark.set(true)
  ignore(host.render_frame().unwrap())
  assert_eq(host.last_stats().layout_patches, 0)
  assert_eq(scene.visual(btn_scene_ref.val), expect_fill(d_prs))

  // Disabled state: dark -> light live switch.
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerUp(
        pointer_id=0,
        x=40.0,
        y=24.0,
        button=@locus.MouseButton::Left,
        click_count=1,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  disabled.set(true)
  ignore(host.render_frame().unwrap())
  assert_eq(scene.visual(btn_scene_ref.val), expect_fill(d_dis))
  dark.set(false)
  ignore(host.render_frame().unwrap())
  assert_eq(host.last_stats().layout_patches, 0)
  assert_eq(scene.visual(btn_scene_ref.val), expect_fill(l_dis))

  // Detaching via static `colors` / `disabled_color` / `text_color` overrides reactive closures.
  let b = btn_ref.val.unwrap()
  let static_dis = @locus.Color::from_rgb8(111, 112, 113)
  let static_n = @locus.Color::from_rgb8(10, 20, 30)
  let static_fg = @locus.Color::from_rgb8(200, 201, 202)
  b.disabled_color(static_dis)
  b.colors(normal=static_n, hover=static_n, pressed=static_n)
  b.text_color(static_fg)
  dark.set(true)
  ignore(host.render_frame().unwrap())
  assert_eq(scene.visual(btn_scene_ref.val), expect_fill(static_dis))
  assert_eq(scene.visual(label_scene_ref.val), expect_fg(static_fg))

  // Dynamic unmount + window close must be strictly clean.
  btn_ref.val = None
  show_btn.set(false)
  ignore(host.render_frame().unwrap())
  ignore(host.close().unwrap())
  assert_true(host.diagnostics().is_all_strictly_clean())
}

///|
test "M-03 MountedTextEditor::bind_style hot-switches theme preserving scroll, text, selection, Undo/Redo, and IME" {
  let dark_ref : Ref[@delta.Atom[Bool]?] = Ref(None)
  let stale_ref : Ref[@delta.Atom[Bool]?] = Ref(None)
  let ed_ref : Ref[@app.MountedTextEditor?] = Ref(None)

  let mut lines = ""
  for i = 0; i < 24; i = i + 1 {
    if i > 0 {
      lines = lines + "\n"
    }
    lines = lines + "Row " + i.to_string() + " payload"
  }

  let base_box = @layout.flex_column()
    .with_size(@layout.px(260.0), @layout.px(84.0))
    .with_padding(@layout.edges_xy(6.0, 6.0))
  let light_style = @editor.EditorViewStyle::new(
    box_style=base_box,
    background_color=@locus.Color::from_rgb8(255, 255, 255),
    text_color=@locus.Color::from_rgb8(24, 28, 36),
    selection_color=@locus.Color::from_rgba8(59, 130, 246, 96),
    caret_color=@locus.Color::from_rgb8(24, 28, 36),
    ime_underline_color=@locus.Color::from_rgba8(100, 100, 100, 255),
    ime_sub_selection_underline_color=@locus.Color::from_rgba8(37, 99, 235, 255),
  )
  let dark_style = @editor.EditorViewStyle::new(
    box_style=base_box,
    background_color=@locus.Color::from_rgb8(18, 22, 30),
    text_color=@locus.Color::from_rgb8(241, 245, 249),
    selection_color=@locus.Color::from_rgba8(96, 165, 250, 128),
    caret_color=@locus.Color::from_rgb8(248, 250, 252),
    ime_underline_color=@locus.Color::from_rgba8(180, 190, 210, 255),
    ime_sub_selection_underline_color=@locus.Color::from_rgba8(129, 140, 248, 255),
  )

  let mut old_style_runs = 0
  let host = @app.VirtualHost::new(
    ctx => {
      let dark = ctx.atom(false)
      let stale = ctx.atom(false)
      dark_ref.val = Some(dark)
      stale_ref.val = Some(stale)

      let ed = @app.text_editor(
          ctx,
          initial_text=lines,
          config=@editor.EditorConfig::new(single_line=false),
          style=light_style,
          focused=true,
        )
        ..bind_style(() => {
          old_style_runs = old_style_runs + 1
          if stale.get() { dark_style } else { light_style }
        })
        ..bind_style(() => if dark.get() { dark_style } else { light_style })
        .handle()
      ed_ref.val = Some(ed)
    },
    width=320.0,
    height=140.0,
  )

  ignore(host.render_frame().unwrap())
  let dark = dark_ref.val.unwrap()
  let stale = stale_ref.val.unwrap()
  let ed = ed_ref.val.unwrap()
  let view = ed.view
  let scene = host.app_session().scene_graph()

  // Replacing bind_style disposed the prior effect.
  let runs_after_mount = old_style_runs
  stale.set(true)
  ignore(host.render_frame().unwrap())
  assert_eq(old_style_runs, runs_after_mount)

  // Build Undo/Redo history, create a selection, and scroll down via wheel.
  view.set_caret(0)
  assert_true(view.insert_text("A"))
  view.state().break_undo_group()
  assert_true(view.insert_text("B"))
  assert_true(view.undo())
  assert_true(view.state().can_undo())
  assert_true(view.state().can_redo())
  let undo_before = view.state().undo_depth()
  let redo_before = view.state().redo_depth()
  view.set_selection(0, 8)
  ignore(host.render_frame().unwrap())
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerWheel(
        pointer_id=0,
        x=30.0,
        y=30.0,
        delta_x=0.0,
        delta_y=100.0,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  let scrolled_y = view.scroll_y()
  assert_true(scrolled_y > 40.0)
  let text_before = view.state().committed_text()

  // Toggle dark theme live: zero relayout, scroll/text/selection/Undo/Redo preserved!
  dark.set(true)
  ignore(host.render_frame().unwrap())
  assert_eq(host.last_stats().layout_patches, 0)
  assert_eq(host.last_stats().text_measure_calls, 0)
  assert_eq(view.scroll_y(), scrolled_y)
  assert_eq(view.state().committed_text(), text_before)
  assert_eq(view.state().selected_range(), @editor.TextRange::new(0, 8))
  assert_eq(view.state().undo_depth(), undo_before)
  assert_eq(view.state().redo_depth(), redo_before)
  assert_eq(
    scene.visual(view.scene_text()),
    Some(
      @locus.NodeVisual::from_text_run(
        @locus.TextRunVisual::new(dark_style.text_color),
        pointer_events=@locus.PointerEvents::None,
      ),
    ),
  )

  // Also preserve active IME composition across dark -> light switch.
  ignore(
    host
    .send_event(
      @wire.HostEvent::ImeSetMarkedText(
        text="zhong",
        sub_sel_start=0,
        sub_sel_len=2,
        rep_start=-1,
        rep_len=0,
      ),
    )
    .unwrap(),
  )
  assert_true(host.has_active_ime_composition())
  dark.set(false)
  ignore(host.render_frame().unwrap())
  assert_eq(host.last_stats().layout_patches, 0)
  assert_true(host.has_active_ime_composition())
  assert_eq(view.state().marked_text(), "zhong")
  assert_eq(
    scene.visual(view.scene_text()),
    Some(
      @locus.NodeVisual::from_text_run(
        @locus.TextRunVisual::new(light_style.text_color),
        pointer_events=@locus.PointerEvents::None,
      ),
    ),
  )

  ed_ref.val = None
  ignore(host.close().unwrap())
  assert_true(host.diagnostics().is_all_strictly_clean())
}

///|
test "M-03 read_only @app.text_editor full contract: A11y mask, key bubbling, command shortcuts, has_focused_editor parity, IME/paste/blink rejection" {
  let ro_ed_ref : Ref[@app.MountedTextEditor?] = Ref(None)
  let rw_ed_ref : Ref[@app.MountedTextEditor?] = Ref(None)
  let ext_text_ref : Ref[@delta.Atom[String]?] = Ref(None)
  let bubbled_keys : Array[String] = []
  let mut cmd_space_hits = 0
  let mut cmd_paste_hits = 0
  let mut ro_on_change_hits = 0
  let mut ro_on_submit_hits = 0

  let host = @app.VirtualHost::new(
    ctx => {
      let ext_text = ctx.atom("Hello World\nSecond Line\nThird Line\nFourth Line")
      ext_text_ref.val = Some(ext_text)

      ignore(
        ctx.register_command_shortcut(
          @focus.ShortcutCombo::new(@focus.KeyCode::Space),
          _ => cmd_space_hits = cmd_space_hits + 1,
        ),
      )
      ignore(
        ctx.register_command_shortcut(
          @focus.ShortcutCombo::primary(@focus.KeyCode::char("v")),
          _ => cmd_paste_hits = cmd_paste_hits + 1,
        ),
      )

      let outer_focus = ctx.register_focus_node(focusable=false, key="outer")
      ignore(
        ctx
        .focus_manager()
        .on_key(
          outer_focus,
          kctx => {
            match kctx.event().key() {
              Backspace => bubbled_keys.push("Backspace")
              Delete => bubbled_keys.push("Delete")
              Enter => bubbled_keys.push("Enter")
              Escape => bubbled_keys.push("Escape")
              Space => bubbled_keys.push("Space")
              Char(ch) => bubbled_keys.push("Char:" + ch)
              _ => ()
            }
          },
          scope=ctx.scope(),
        ),
      )

      @app.box(ctx)
      ..style(
        @layout.flex_column().with_size(@layout.px(320.0), @layout.px(200.0)),
      )
      ..children(c => {
        let ro = @app.text_editor(
            c,
            initial_text="Hello World\nSecond Line\nThird Line\nFourth Line",
            config=@editor.EditorConfig::read_only(single_line=false),
            style=@editor.EditorViewStyle::new(
              box_style=@layout.flex_column().with_size(
                @layout.px(280.0),
                @layout.px(60.0),
              ),
            ),
            focus_parent=outer_focus,
            focus_key="ro_viewer",
            focused=true,
            a11y_name="ReadOnlyViewer",
          )
          ..bind_value(() => ext_text.get())
          ..on_change(_ => ro_on_change_hits = ro_on_change_hits + 1)
          ..on_submit(() => ro_on_submit_hits = ro_on_submit_hits + 1)
          .handle()
        ro_ed_ref.val = Some(ro)

        let rw = @app.text_editor(
            c,
            initial_text="Editable",
            config=@editor.EditorConfig::new(single_line=true),
            style=@editor.EditorViewStyle::new(
              box_style=@layout.flex_column().with_size(
                @layout.px(280.0),
                @layout.px(40.0),
              ),
            ),
            focus_parent=outer_focus,
            focus_key="rw_input",
            focused=false,
            a11y_name="EditableInput",
          )
          .handle()
        rw_ed_ref.val = Some(rw)
      })
      .mount()
    },
    width=320.0,
    height=200.0,
    platform=@focus.PlatformKind::MacOS,
  )

  ignore(host.render_frame().unwrap())
  let ro = ro_ed_ref.val.unwrap()
  let rw = rw_ed_ref.val.unwrap()
  let ext_text = ext_text_ref.val.unwrap()
  let session = host.app_session()

  // 1. Introspection & InteractionState parity for focused read-only editor.
  assert_true(host.has_focused_text_editor())
  assert_true(host.focused_text_editor() is Some(_))
  assert_false(host.has_focused_editable_text_editor())
  let st_ro = host.query_interaction_state()
  assert_eq(st_ro.focused_key, "ro_viewer")
  assert_false(st_ro.has_focused_editor)
  assert_false(ro.view.is_caret_scene_visible())

  // 2. A11y contract: omits A11Y_ACTION_MASK_SET_VALUE, retains FOCUS, SetValue returns false.
  let ro_a11y = session.a11y_tree().published_snapshot(ro.a11y_id).unwrap()
  assert_eq(ro_a11y.action_mask, @a11y.A11Y_ACTION_MASK_FOCUS)
  let rw_a11y = session.a11y_tree().published_snapshot(rw.a11y_id).unwrap()
  assert_eq(
    rw_a11y.action_mask,
    @a11y.A11Y_ACTION_MASK_FOCUS | @a11y.A11Y_ACTION_MASK_SET_VALUE,
  )
  assert_false(
    session
    .a11y_tree()
    .dispatch_action(
      ro.a11y_id,
      @a11y.A11yAction::SetValue("Hacked"),
      focus=session.focus_manager(),
    ),
  )
  assert_eq(
    ro.view.state().committed_text(),
    "Hello World\nSecond Line\nThird Line\nFourth Line",
  )

  // 3. CaretBlinkTick must skip blink & produce noop frame on focused read-only editor.
  ignore(host.send_event(@wire.HostEvent::CaretBlinkTick).unwrap())
  assert_true(host.last_stats().is_noop)
  assert_false(ro.view.is_caret_scene_visible())

  // 4. IME & ClipboardPaste host events must be rejected without modifying read-only text.
  ignore(
    host
    .send_event(
      @wire.HostEvent::ImeSetMarkedText(
        text="ime",
        sub_sel_start=0,
        sub_sel_len=3,
        rep_start=-1,
        rep_len=0,
      ),
    )
    .unwrap(),
  )
  ignore(
    host
    .send_event(
      @wire.HostEvent::ImeInsertText(text="x", rep_start=-1, rep_len=0),
    )
    .unwrap(),
  )
  ignore(
    host.send_event(@wire.HostEvent::ClipboardPaste(text="pasted")).unwrap(),
  )
  assert_false(host.has_active_ime_composition())
  assert_eq(
    ro.view.state().committed_text(),
    "Hello World\nSecond Line\nThird Line\nFourth Line",
  )

  // 5. Read/navigation keys ARE consumed (Primary+A, Primary+C, Arrow*, Home/End, PageDown/PageUp, macOS Ctrl+A/Ctrl+E).
  let send_key = (
    code_tag : Int32,
    arg : Int32,
    mods : Int32,
    text : String,
  ) => {
    ignore(
      host
      .send_event(
        @wire.HostEvent::KeyEvent(
          key_kind=@wire.KEY_KIND_DOWN,
          key_code_tag=code_tag,
          key_arg=arg,
          modifiers=mods,
          text~,
        ),
      )
      .unwrap(),
    )
  }
  // Cmd+A -> selects all, consumed
  send_key(@wire.KEY_CODE_CHAR, 'a'.to_int(), @wire.MODIFIER_META, "a")
  assert_true(host.last_key_handled())
  assert_eq(
    ro.view.state().selected_text(),
    "Hello World\nSecond Line\nThird Line\nFourth Line",
  )
  // Cmd+C -> copies to clipboard, consumed
  send_key(@wire.KEY_CODE_CHAR, 'c'.to_int(), @wire.MODIFIER_META, "c")
  assert_true(host.last_key_handled())
  assert_eq(
    session.clipboard_text(),
    "Hello World\nSecond Line\nThird Line\nFourth Line",
  )
  // ArrowLeft, macOS Ctrl+E, Ctrl+A, PageDown, PageUp -> all consumed
  send_key(@wire.KEY_CODE_ARROW_LEFT, 0, 0, "")
  assert_true(host.last_key_handled())
  send_key(@wire.KEY_CODE_CHAR, 'e'.to_int(), @wire.MODIFIER_CTRL, "e")
  assert_true(host.last_key_handled())
  assert_eq(ro.view.state().caret_offset(), 11)
  send_key(@wire.KEY_CODE_CHAR, 'a'.to_int(), @wire.MODIFIER_CTRL, "a")
  assert_true(host.last_key_handled())
  assert_eq(ro.view.state().caret_offset(), 0)
  send_key(@wire.KEY_CODE_PAGE_DOWN, 0, 0, "")
  assert_true(host.last_key_handled())
  send_key(@wire.KEY_CODE_PAGE_UP, 0, 0, "")
  assert_true(host.last_key_handled())
  assert_eq(bubbled_keys.length(), 0)

  // 6. Editing keys & plain chars MUST NOT be consumed, MUST bubble to outer_focus,
  // and AllowPrimaryCommandOnly shortcuts (even non-primary Space!) MUST fire!
  send_key(@wire.KEY_CODE_BACKSPACE, 0, 0, "")
  assert_false(host.last_key_handled())
  send_key(@wire.KEY_CODE_DELETE, 0, 0, "")
  assert_false(host.last_key_handled())
  send_key(@wire.KEY_CODE_ENTER, 0, 0, "")
  assert_false(host.last_key_handled())
  send_key(@wire.KEY_CODE_ESCAPE, 0, 0, "")
  assert_false(host.last_key_handled())
  send_key(@wire.KEY_CODE_CHAR, 'j'.to_int(), 0, "j")
  assert_false(host.last_key_handled())
  send_key(@wire.KEY_CODE_CHAR, 'x'.to_int(), @wire.MODIFIER_META, "x")
  assert_false(host.last_key_handled())
  send_key(@wire.KEY_CODE_CHAR, 'z'.to_int(), @wire.MODIFIER_META, "z")
  assert_false(host.last_key_handled())
  send_key(
    @wire.KEY_CODE_CHAR,
    'z'.to_int(),
    @wire.MODIFIER_META | @wire.MODIFIER_SHIFT,
    "z",
  )
  assert_false(host.last_key_handled())
  send_key(@wire.KEY_CODE_CHAR, 'y'.to_int(), @wire.MODIFIER_META, "y")
  assert_false(host.last_key_handled())
  send_key(@wire.KEY_CODE_CHAR, 'k'.to_int(), @wire.MODIFIER_CTRL, "k")
  assert_false(host.last_key_handled())
  assert_eq(
    bubbled_keys,
    [
      "Backspace", "Delete", "Enter", "Escape", "Char:j", "Char:x", "Char:z",
      "Char:z", "Char:y", "Char:k",
    ],
  )

  // Space triggers non-primary AllowPrimaryCommandOnly shortcut, and Cmd+V triggers primary command shortcut!
  send_key(@wire.KEY_CODE_SPACE, 0, 0, " ")
  assert_eq(cmd_space_hits, 1)
  send_key(@wire.KEY_CODE_CHAR, 'v'.to_int(), @wire.MODIFIER_META, "v")
  assert_eq(cmd_paste_hits, 1)
  assert_eq(ro_on_change_hits, 0)
  assert_eq(ro_on_submit_hits, 0)

  // 7. Programmatic reactive bind_value still updates read-only viewer text.
  ext_text.set("Programmatic Update")
  ignore(host.render_frame().unwrap())
  assert_eq(ro.view.state().committed_text(), "Programmatic Update")
  assert_eq(ro_on_change_hits, 0)

  // 8. Contrast: focusing the sibling editable editor flips has_focused_editable_text_editor & has_focused_editor to true
  // and blocks non-primary AllowPrimaryCommandOnly Space shortcut!
  assert_true(session.focus_manager().focus(rw.focus_id))
  assert_true(host.has_focused_text_editor())
  assert_true(host.has_focused_editable_text_editor())
  assert_true(host.query_interaction_state().has_focused_editor)
  send_key(@wire.KEY_CODE_SPACE, 0, 0, " ")
  assert_eq(cmd_space_hits, 1)
  assert_eq(rw.view.state().committed_text(), "Editable ")

  // 9. Windows platform parity on read-only editor: Ctrl+A/Ctrl+C/Home/End/Ctrl+End consumed,
  // while Ctrl+X/Ctrl+V/Ctrl+Z/Ctrl+Y bubble unconsumed.
  session.set_platform(@focus.PlatformKind::Windows)
  assert_true(session.focus_manager().focus(ro.focus_id))
  send_key(@wire.KEY_CODE_CHAR, 'a'.to_int(), @wire.MODIFIER_CTRL, "a")
  assert_true(host.last_key_handled())
  assert_eq(ro.view.state().selected_text(), "Programmatic Update")
  send_key(@wire.KEY_CODE_CHAR, 'c'.to_int(), @wire.MODIFIER_CTRL, "c")
  assert_true(host.last_key_handled())
  assert_eq(session.clipboard_text(), "Programmatic Update")
  send_key(@wire.KEY_CODE_HOME, 0, 0, "")
  assert_true(host.last_key_handled())
  assert_eq(ro.view.state().caret_offset(), 0)
  send_key(@wire.KEY_CODE_END, 0, @wire.MODIFIER_CTRL, "")
  assert_true(host.last_key_handled())
  assert_eq(ro.view.state().caret_offset(), 19)
  send_key(@wire.KEY_CODE_CHAR, 'x'.to_int(), @wire.MODIFIER_CTRL, "x")
  assert_false(host.last_key_handled())
  send_key(@wire.KEY_CODE_CHAR, 'z'.to_int(), @wire.MODIFIER_CTRL, "z")
  assert_false(host.last_key_handled())
  send_key(@wire.KEY_CODE_CHAR, 'y'.to_int(), @wire.MODIFIER_CTRL, "y")
  assert_false(host.last_key_handled())
  send_key(@wire.KEY_CODE_CHAR, 'v'.to_int(), @wire.MODIFIER_CTRL, "v")
  assert_eq(cmd_paste_hits, 2)
  assert_eq(ro.view.state().committed_text(), "Programmatic Update")

  ro_ed_ref.val = None
  rw_ed_ref.val = None
  ignore(host.close().unwrap())
  assert_true(host.diagnostics().is_all_strictly_clean())
}

///|
test "M-03 VirtualHost unified live dark/light theme switch across Button, TextEditor, SplitPane, ScrollView, Popover, ContextMenu, Tooltip" {
  let dark_ref : Ref[@delta.Atom[Bool]?] = Ref(None)
  let split_ref : Ref[@widgets.SplitPane?] = Ref(None)
  let sv_ref : Ref[@widgets.ScrollView?] = Ref(None)
  let pop_ref : Ref[@widgets.Popover?] = Ref(None)
  let menu_ref : Ref[@widgets.ContextMenu?] = Ref(None)
  let tip_ref : Ref[@widgets.Tooltip?] = Ref(None)

  let host = @app.VirtualHost::new(
    ctx => {
      let dark = ctx.atom(false)
      dark_ref.val = Some(dark)

      let split = @app.split_pane(
        ctx,
        config=@widgets.SplitPaneConfig::new(
          width=480.0,
          height=300.0,
          initial_size=180.0,
        ),
        pane_a=a_ctx => {
          @app.button(a_ctx, () => "Theme")
          ..bind_colors(
            normal=() =>
              if dark.get() {
                @locus.Color::from_rgb8(40, 48, 64)
              } else {
                @locus.Color::from_rgb8(230, 236, 244)
              },
            hover=() =>
              if dark.get() {
                @locus.Color::from_rgb8(56, 68, 92)
              } else {
                @locus.Color::from_rgb8(210, 222, 238)
              },
            pressed=() =>
              if dark.get() {
                @locus.Color::from_rgb8(28, 34, 48)
              } else {
                @locus.Color::from_rgb8(190, 206, 226)
              },
          )
          ..bind_text_color(() =>
            if dark.get() {
              @locus.Color::white()
            } else {
              @locus.Color::black()
            }
          )
          .mount()
        },
        pane_b=b_ctx => {
          let sv = @app.scroll_view(
            b_ctx,
            config=@widgets.ScrollViewConfig::new(
              viewport_width=294.0,
              viewport_height=300.0,
              content_height=Some(600.0),
            ),
            content=c_ctx => {
              @app.text_editor(
                c_ctx,
                initial_text="Log entry",
                config=@editor.EditorConfig::read_only(),
              )
              ..bind_style(() =>
                @editor.EditorViewStyle::new(
                  background_color=if dark.get() {
                    @locus.Color::from_rgb8(20, 24, 32)
                  } else {
                    @locus.Color::white()
                  },
                  text_color=if dark.get() {
                    @locus.Color::white()
                  } else {
                    @locus.Color::black()
                  },
                )
              )
              .mount()
            },
          ).unwrap()
          sv.bind_theme_colors(
            () =>
              if dark.get() {
                @widgets.ScrollViewThemeColors::new(
                  track_color=@locus.Color::from_rgb8(24, 28, 36),
                  thumb_color=@locus.Color::from_rgb8(90, 100, 120),
                )
              } else {
                @widgets.ScrollViewThemeColors::new(
                  track_color=@locus.Color::from_rgb8(236, 240, 246),
                  thumb_color=@locus.Color::from_rgb8(160, 170, 184),
                )
              },
            scheduler=ctx.scheduler(),
          )
          sv_ref.val = Some(sv)
        },
      ).unwrap()
      split.bind_theme_colors(
        () =>
          @widgets.SplitPaneThemeColors::new(
            divider_color=if dark.get() {
              @locus.Color::from_rgb8(64, 72, 88)
            } else {
              @locus.Color::from_rgb8(200, 206, 214)
            },
          ),
        scheduler=ctx.scheduler(),
      )
      split_ref.val = Some(split)

      let layer = @app.overlay_layer(ctx).unwrap()
      let pop = @widgets.Popover::try_new(
        layer,
        owner=ctx.scope(),
        config=@widgets.PopoverConfig::new(width=120.0, height=60.0),
      ).unwrap()
      pop.bind_theme_colors(
        () =>
          @widgets.PopoverThemeColors::new(
            background_color=if dark.get() {
              @locus.Color::from_rgb8(30, 34, 44)
            } else {
              @locus.Color::from_rgb8(250, 251, 253)
            },
            border_color=Some(@locus.Color::from_rgb8(100, 110, 125)),
          ),
        scheduler=ctx.scheduler(),
      )
      pop_ref.val = Some(pop)

      let menu = @widgets.ContextMenu::try_new(layer, owner=ctx.scope()).unwrap()
      menu.bind_theme_colors(
        () =>
          if dark.get() {
            @widgets.ContextMenuThemeColors::new(
              background_color=@locus.Color::from_rgb8(28, 32, 40),
              text_color=@locus.Color::white(),
            )
          } else {
            @widgets.ContextMenuThemeColors::new(
              background_color=@locus.Color::from_rgb8(248, 249, 251),
              text_color=@locus.Color::black(),
            )
          },
        scheduler=ctx.scheduler(),
      )
      menu_ref.val = Some(menu)

      let tip = @widgets.Tooltip::try_new(
        layer,
        owner=ctx.scope(),
        config=@widgets.TooltipConfig::new(delay_ms=0L),
      ).unwrap()
      tip.bind_theme_colors(
        () =>
          if dark.get() {
            @widgets.TooltipThemeColors::new(
              background_color=@locus.Color::from_rgb8(16, 20, 28),
              text_color=@locus.Color::white(),
            )
          } else {
            @widgets.TooltipThemeColors::new(
              background_color=@locus.Color::from_rgb8(250, 251, 253),
              text_color=@locus.Color::black(),
            )
          },
        scheduler=ctx.scheduler(),
      )
      tip_ref.val = Some(tip)
    },
    width=480.0,
    height=300.0,
  )

  ignore(host.render_frame().unwrap())
  let dark = dark_ref.val.unwrap()
  let split = split_ref.val.unwrap()
  let sv = sv_ref.val.unwrap()
  let pop = pop_ref.val.unwrap()
  let menu = menu_ref.val.unwrap()
  let tip = tip_ref.val.unwrap()

  ignore(sv.set_scroll_offset(0.0, 90.0))
  ignore(pop.open_at_point(@locus.Vec2::new(40.0, 40.0)))
  ignore(
    menu.open_at_point(@locus.Vec2::new(120.0, 60.0), [
      @widgets.ContextMenuItem::action("a", "Action A"),
    ]),
  )
  ignore(host.render_frame().unwrap())

  // Switch theme atom once and render: zero layout patches, scroll & overlays preserved, all theme colors updated!
  dark.set(true)
  ignore(host.render_frame().unwrap())
  assert_eq(host.last_stats().layout_patches, 0)
  assert_eq(host.last_stats().text_measure_calls, 0)
  assert_eq(sv.scroll_y(), 90.0)
  assert_true(pop.is_open())
  assert_true(menu.is_open())
  assert_eq(
    split.theme_colors().divider_color,
    @locus.Color::from_rgb8(64, 72, 88),
  )
  assert_eq(
    sv.theme_colors().thumb_color,
    @locus.Color::from_rgb8(90, 100, 120),
  )
  assert_eq(
    pop.theme_colors().background_color,
    @locus.Color::from_rgb8(30, 34, 44),
  )
  assert_eq(menu.theme_colors().text_color, @locus.Color::white())
  assert_eq(tip.theme_colors().text_color, @locus.Color::white())

  split_ref.val = None
  sv_ref.val = None
  pop_ref.val = None
  menu_ref.val = None
  tip_ref.val = None
  ignore(host.close().unwrap())
  assert_true(host.diagnostics().is_all_strictly_clean())
}
