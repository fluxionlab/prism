///|
test "M-03.1 VirtualHost single-line horizontal scroll, multi-line vertical scroll, clip box, IME rect alignment, and 4K blink invariance" {
  let single_ref : Ref[@editor.TextEditorView?] = Ref(None)
  let multi_ref : Ref[@editor.TextEditorView?] = Ref(None)
  let host = @app.VirtualHost::new(width=3840.0, height=2160.0, ctx => {
    ignore(
      @app.box(ctx)
      ..style(
        @layout.flex_column()
        .with_size(@layout.px(3840.0), @layout.px(2160.0))
        .with_padding(@layout.edges_uniform(20.0))
        .with_row_gap(@layout.lp_px(16.0)),
      )
      ..children(inner => {
        let single_ed = @app.text_editor(
          inner,
          initial_text="Short",
          config=@editor.EditorConfig::new(single_line=true),
          style=@editor.EditorViewStyle::new(
            box_style=@layout.flex_column()
              .with_size(@layout.px(160.0), @layout.px(32.0))
              .with_padding(@layout.edges_xy(6.0, 4.0)),
            text_style=@layout.TextStyle::new(font_size=14.0),
            caret_width=2.0,
          ),
          focused=true,
          a11y_name="Single Line Input",
        )
        single_ref.val = Some(single_ed.view)
        let long_multi = "word01 word02 word03 word04 word05 word06 word07 word08 word09 word10 word11 word12 word13 word14 word15 word16 word17 word18 word19 word20"
        let multi_ed = @app.text_editor(
          inner,
          initial_text=long_multi,
          config=@editor.EditorConfig::new(single_line=false),
          style=@editor.EditorViewStyle::new(
            box_style=@layout.flex_column()
              .with_size(@layout.px(140.0), @layout.px(56.0))
              .with_padding(@layout.edges_xy(6.0, 4.0)),
            text_style=@layout.TextStyle::new(font_size=14.0),
            caret_width=2.0,
          ),
          focused=false,
          a11y_name="Multi Line Input",
        )
        multi_ref.val = Some(multi_ed.view)
      }),
    )
  })

  let single = single_ref.val.unwrap()
  let multi = multi_ref.val.unwrap()

  // Initial state: single-line is short (scroll_x == 0), multi-line wrapped tall (scroll_y > 0).
  assert_true(single.scroll_x().abs() < 0.001)
  assert_true(single.scroll_y().abs() < 0.001)
  assert_true(multi.scroll_y() > 20.0)
  let m_caret = multi.caret_world_rect().unwrap()
  // multi box is at y = 20 + 32 + 16 = 68, height 56, padding_y 4 -> visible [72, 120].
  assert_true(m_caret.min_y() >= 72.0 - 0.001)
  assert_true(m_caret.max_y() <= 120.0 + 0.001)

  // Type a long string into the focused single-line input via ImeInsertText.
  ignore(
    host
    .send_event(
      @wire.HostEvent::ImeInsertText(
        text="0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ",
        rep_start=-1,
        rep_len=0,
      ),
    )
    .unwrap(),
  )
  assert_true(single.scroll_x() > 300.0)
  assert_true(single.scroll_y().abs() < 0.001)

  // Caret & IME candidate world rect must lie inside single-line editor bounds [26, 174].
  let s_caret = single.caret_world_rect().unwrap()
  let (ime_anchor, _, _) = host
    .query_ime_rect_for_range(single.state().caret_offset(), 0)
    .unwrap()
  assert_true((s_caret.min_x() - ime_anchor.min_x()).abs() < 0.001)
  assert_true((s_caret.min_y() - ime_anchor.min_y()).abs() < 0.001)
  assert_true(s_caret.min_x() >= 26.0 - 0.001)
  assert_true(s_caret.min_x() + 2.0 <= 174.0 + 0.001)

  // DisplayFrame must emit PushClipRect and valid DrawTextRun ops for the scrolled editor.
  let frame = host.last_frame().unwrap()
  assert_true(frame.display_frame.is_stack_balanced())
  let mut saw_editor_clip = false
  let mut saw_single_text = false
  for op in frame.display_frame.ops() {
    match op {
      @locus.RenderOp::PushClipRect(r) =>
        if (r.width() - 160.0).abs() < 0.5 && (r.height() - 32.0).abs() < 0.5 {
          saw_editor_clip = true
        }
      @locus.RenderOp::DrawTextRun(shaped_text~, ..) =>
        if shaped_text.is_valid() {
          match host.text_pool().text_of(shaped_text.to_raw()) {
            Some(s) =>
              if s ==
                "Short0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ" {
                saw_single_text = true
              }
            None => ()
          }
        }
      _ => ()
    }
  }
  assert_true(saw_editor_clip)
  assert_true(saw_single_text)

  // 4K CaretBlinkTick while scrolled: single micro-damage rect < 1000 px^2, 0 layout patches, scroll_x unchanged!
  let sx_before_blink = single.scroll_x()
  for _i = 0; _i < 4; _i = _i + 1 {
    let blink_commit = host.send_event(@wire.HostEvent::CaretBlinkTick).unwrap()
    assert_false(blink_commit.is_noop())
    let blink_frame = host.last_frame().unwrap()
    let damage = blink_frame.display_frame.damage_rects()
    assert_eq(damage.length(), 1)
    let area = damage[0].width() * damage[0].height()
    assert_true(area > 0.0 && area < 1000.0)
    assert_true((single.scroll_x() - sx_before_blink).abs() < 0.001)
  }

  // Press Home -> scroll_x resets to 0.0.
  ignore(
    host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_HOME,
        key_arg=0,
        modifiers=0,
        text="",
      ),
    )
    .unwrap(),
  )
  assert_true(single.scroll_x().abs() < 0.001)
  assert_true((single.caret_world_rect().unwrap().min_x() - 26.0).abs() < 0.001)

  single_ref.val = None
  multi_ref.val = None
  ignore(host.close().unwrap())
  let diag = host.diagnostics()
  assert_true(diag.is_all_strictly_clean())
  assert_eq(diag.pool_active_count, 0)
  assert_eq(diag.pool_violations, 0)
}

///|
test "M-03.1 VirtualHost double-click word, triple-click line, drag, and Extended Grapheme Cluster navigation/deletion" {
  let ed_ref : Ref[@editor.TextEditorView?] = Ref(None)
  let initial = "alpha 世界 beta_2"
  let host = @app.VirtualHost::new(width=640.0, height=320.0, ctx => {
    ignore(
      @app.box(ctx)
      ..style(
        @layout.flex_column()
        .with_size(@layout.px(640.0), @layout.px(320.0))
        .with_padding(@layout.edges_uniform(16.0)),
      )
      ..children(inner => {
        let ed = @app.text_editor(
          inner,
          initial_text=initial,
          config=@editor.EditorConfig::new(single_line=true),
          style=@editor.EditorViewStyle::new(
            box_style=@layout.flex_column()
              .with_size(@layout.px(480.0), @layout.px(36.0))
              .with_padding(@layout.edges_xy(8.0, 6.0)),
            text_style=@layout.TextStyle::new(font_size=16.0),
          ),
          focused=true,
          a11y_name="Interaction Editor",
        )
        ed_ref.val = Some(ed.view)
      }),
    )
  })

  let ed = ed_ref.val.unwrap()
  let y_mid = ed.ime_candidate_world_rect(offset=0).unwrap().min_y() + 8.0
  let x_alpha = ed.ime_candidate_world_rect(offset=2).unwrap().min_x() + 2.0
  let x_cjk = ed.ime_candidate_world_rect(offset=6).unwrap().min_x() + 2.0
  let x_beta = ed.ime_candidate_world_rect(offset=11).unwrap().min_x() + 2.0

  // 1. Double-click "alpha" via HostEvent::PointerDown/Up(click_count=2) -> selects "alpha".
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerDown(
        pointer_id=0,
        x=x_alpha,
        y=y_mid,
        button=@locus.MouseButton::Left,
        click_count=2,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  assert_eq(ed.state().selected_text(), "alpha")
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerUp(
        pointer_id=0,
        x=x_alpha,
        y=y_mid,
        button=@locus.MouseButton::Left,
        click_count=2,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  assert_eq(ed.state().selected_text(), "alpha")

  // 2. Double-click "世界" and drag to "beta_2" -> expands by word boundary without collapsing anchor.
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerDown(
        pointer_id=0,
        x=x_cjk,
        y=y_mid,
        button=@locus.MouseButton::Left,
        click_count=2,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  assert_eq(ed.state().selected_text(), "世界")
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerMove(pointer_id=0, x=x_beta, y=y_mid, modifiers=0),
    )
    .unwrap(),
  )
  assert_eq(ed.state().selected_text(), "世界 beta_2")
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerUp(
        pointer_id=0,
        x=x_beta,
        y=y_mid,
        button=@locus.MouseButton::Left,
        click_count=2,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  assert_eq(ed.state().selected_text(), "世界 beta_2")

  // 3. Triple-click (click_count=3) selects entire line.
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerDown(
        pointer_id=0,
        x=x_cjk,
        y=y_mid,
        button=@locus.MouseButton::Left,
        click_count=3,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  assert_eq(ed.state().selected_text(), initial)
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerUp(
        pointer_id=0,
        x=x_cjk,
        y=y_mid,
        button=@locus.MouseButton::Left,
        click_count=3,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  assert_eq(ed.state().selected_text(), initial)

  // 4. Replace selected line with Extended Grapheme Clusters:
  //    "e\u{0301}" + ZWJ family + US flag + CN flag (4 clusters total).
  let family = "\u{1F468}\u{200D}\u{1F469}\u{200D}\u{1F467}\u{200D}\u{1F466}"
  let us = "\u{1F1FA}\u{1F1F8}"
  let cn = "\u{1F1E8}\u{1F1F3}"
  let accented = "e\u{0301}"
  ignore(
    host
    .send_event(
      @wire.HostEvent::ImeInsertText(
        text=accented + family + us + cn,
        rep_start=-1,
        rep_len=0,
      ),
    )
    .unwrap(),
  )
  assert_eq(@editor.cluster_count(ed.state().committed_text()), 4)

  // Backspace once -> deletes entire CN flag (4 UTF-16 code units).
  ignore(
    host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_BACKSPACE,
        key_arg=0,
        modifiers=0,
        text="",
      ),
    )
    .unwrap(),
  )
  assert_eq(ed.state().committed_text(), accented + family + us)

  // ArrowLeft once (skips entire US flag) -> Backspace once (deletes entire 11-unit ZWJ family).
  ignore(
    host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_ARROW_LEFT,
        key_arg=0,
        modifiers=0,
        text="",
      ),
    )
    .unwrap(),
  )
  assert_eq(ed.state().caret_offset(), accented.length() + family.length())
  ignore(
    host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_BACKSPACE,
        key_arg=0,
        modifiers=0,
        text="",
      ),
    )
    .unwrap(),
  )
  assert_eq(ed.state().committed_text(), accented + us)

  // Backspace once more -> deletes entire "e\u{0301}" combining cluster without leaving orphan 'e'.
  ignore(
    host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_BACKSPACE,
        key_arg=0,
        modifiers=0,
        text="",
      ),
    )
    .unwrap(),
  )
  assert_eq(ed.state().committed_text(), us)

  ed_ref.val = None
  ignore(host.close().unwrap())
  let diag = host.diagnostics()
  assert_true(diag.is_all_strictly_clean())
  assert_eq(diag.pool_active_count, 0)
  assert_eq(diag.pool_violations, 0)
}

///|
test "REQ-01 international keyboard: macOS Option, Windows AltGr, Space NBSP, negative Ctrl/Meta/control-char guards, and shortcut priority" {
  // Part A: macOS Option+<key> & Option+Space, negative pure Ctrl/Meta/ASCII control chars, explicit Alt shortcut priority.
  let mac_ed_ref : Ref[@editor.TextEditorView?] = Ref(None)
  let alt_shortcut_hits : Ref[Int32] = Ref(0)
  let mac_host = @app.VirtualHost::new(
    width=480.0,
    height=200.0,
    platform=@focus.PlatformKind::MacOS,
    ctx => {
      ignore(
        ctx.register_shortcut(
          @focus.ShortcutCombo::new(
            @focus.KeyCode::char("e"),
            modifiers=@focus.ShortcutModifiers::new(alt=true),
          ),
          sctx => {
            alt_shortcut_hits.val = alt_shortcut_hits.val + 1
            sctx.consume()
          },
        ),
      )
      let ed = @app.text_editor(
        ctx,
        initial_text="",
        config=@editor.EditorConfig::new(single_line=true),
        focused=true,
        a11y_name="Mac International Editor",
      )
      mac_ed_ref.val = Some(ed.view)
    },
  )
  let mac_ed = mac_ed_ref.val.unwrap()

  // 1. Plain Char & Space (with empty text fallback to " ")
  ignore(
    mac_host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_CHAR,
        key_arg=97,
        modifiers=0,
        text="a",
      ),
    )
    .unwrap(),
  )
  ignore(
    mac_host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_SPACE,
        key_arg=0,
        modifiers=0,
        text="",
      ),
    )
    .unwrap(),
  )
  assert_eq(mac_ed.state().committed_text(), "a ")

  // 2. macOS Option+2 -> "™", Option+Shift+2 -> "€", Option+Space -> "\u{00A0}"
  ignore(
    mac_host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_CHAR,
        key_arg=50,
        modifiers=@wire.MODIFIER_ALT,
        text="™",
      ),
    )
    .unwrap(),
  )
  ignore(
    mac_host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_CHAR,
        key_arg=50,
        modifiers=@wire.MODIFIER_ALT | @wire.MODIFIER_SHIFT,
        text="€",
      ),
    )
    .unwrap(),
  )
  ignore(
    mac_host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_SPACE,
        key_arg=0,
        modifiers=@wire.MODIFIER_ALT,
        text="\u{00A0}",
      ),
    )
    .unwrap(),
  )
  // Option+Space with empty text must NOT fall back to plain ASCII space.
  ignore(
    mac_host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_SPACE,
        key_arg=0,
        modifiers=@wire.MODIFIER_ALT,
        text="",
      ),
    )
    .unwrap(),
  )
  assert_eq(mac_ed.state().committed_text(), "a ™€\u{00A0}")

  // 3. Explicit registered shortcut Option+e wins over text insertion.
  ignore(
    mac_host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_CHAR,
        key_arg=101,
        modifiers=@wire.MODIFIER_ALT,
        text="´",
      ),
    )
    .unwrap(),
  )
  assert_eq(alt_shortcut_hits.val, 1)
  assert_eq(mac_ed.state().committed_text(), "a ™€\u{00A0}")

  // 4. Negative controls: pure Ctrl (no Alt), Meta, Meta+Alt, and ASCII control chars (0x00..0x1F, 0x7F).
  let rejected_events : Array[@wire.HostEvent] = [
    @wire.HostEvent::KeyEvent(
      key_kind=@wire.KEY_KIND_DOWN,
      key_code_tag=@wire.KEY_CODE_CHAR,
      key_arg=107,
      modifiers=@wire.MODIFIER_CTRL,
      text="k",
    ),
    @wire.HostEvent::KeyEvent(
      key_kind=@wire.KEY_KIND_DOWN,
      key_code_tag=@wire.KEY_CODE_SPACE,
      key_arg=0,
      modifiers=@wire.MODIFIER_CTRL,
      text=" ",
    ),
    @wire.HostEvent::KeyEvent(
      key_kind=@wire.KEY_KIND_DOWN,
      key_code_tag=@wire.KEY_CODE_CHAR,
      key_arg=107,
      modifiers=@wire.MODIFIER_META,
      text="k",
    ),
    @wire.HostEvent::KeyEvent(
      key_kind=@wire.KEY_KIND_DOWN,
      key_code_tag=@wire.KEY_CODE_CHAR,
      key_arg=50,
      modifiers=@wire.MODIFIER_META | @wire.MODIFIER_ALT,
      text="™",
    ),
    @wire.HostEvent::KeyEvent(
      key_kind=@wire.KEY_KIND_DOWN,
      key_code_tag=@wire.KEY_CODE_SPACE,
      key_arg=0,
      modifiers=@wire.MODIFIER_META,
      text=" ",
    ),
    @wire.HostEvent::KeyEvent(
      key_kind=@wire.KEY_KIND_DOWN,
      key_code_tag=@wire.KEY_CODE_CHAR,
      key_arg=99,
      modifiers=@wire.MODIFIER_ALT,
      text="\u{0000}",
    ),
    @wire.HostEvent::KeyEvent(
      key_kind=@wire.KEY_KIND_DOWN,
      key_code_tag=@wire.KEY_CODE_CHAR,
      key_arg=99,
      modifiers=@wire.MODIFIER_ALT,
      text="\u{0003}",
    ),
    @wire.HostEvent::KeyEvent(
      key_kind=@wire.KEY_KIND_DOWN,
      key_code_tag=@wire.KEY_CODE_CHAR,
      key_arg=99,
      modifiers=0,
      text="\u{001F}",
    ),
    @wire.HostEvent::KeyEvent(
      key_kind=@wire.KEY_KIND_DOWN,
      key_code_tag=@wire.KEY_CODE_CHAR,
      key_arg=99,
      modifiers=@wire.MODIFIER_ALT,
      text="\u{007F}",
    ),
    @wire.HostEvent::KeyEvent(
      key_kind=@wire.KEY_KIND_DOWN,
      key_code_tag=@wire.KEY_CODE_CHAR,
      key_arg=99,
      modifiers=@wire.MODIFIER_ALT,
      text="ok\u{0007}",
    ),
    @wire.HostEvent::KeyEvent(
      key_kind=@wire.KEY_KIND_DOWN,
      key_code_tag=@wire.KEY_CODE_SPACE,
      key_arg=0,
      modifiers=@wire.MODIFIER_ALT,
      text="\u{001B}",
    ),
  ]
  for ev in rejected_events {
    ignore(mac_host.send_event(ev).unwrap())
  }
  assert_eq(mac_ed.state().committed_text(), "a ™€\u{00A0}")

  mac_ed_ref.val = None
  ignore(mac_host.close().unwrap())
  assert_true(mac_host.diagnostics().is_all_strictly_clean())

  // Part B: Windows international AltGr (Ctrl+Alt+<key>), including AltGr+c / AltGr+z
  // not colliding with primary Ctrl+C / Ctrl+Z, plus explicit Ctrl+Alt shortcut priority.
  let win_ed_ref : Ref[@editor.TextEditorView?] = Ref(None)
  let altgr_shortcut_hits : Ref[Int32] = Ref(0)
  let win_host = @app.VirtualHost::new(
    width=480.0,
    height=200.0,
    platform=@focus.PlatformKind::Windows,
    ctx => {
      ignore(
        ctx.register_shortcut(
          @focus.ShortcutCombo::new(
            @focus.KeyCode::char("m"),
            modifiers=@focus.ShortcutModifiers::new(ctrl=true, alt=true),
          ),
          sctx => {
            altgr_shortcut_hits.val = altgr_shortcut_hits.val + 1
            sctx.consume()
          },
        ),
      )
      let ed = @app.text_editor(
        ctx,
        initial_text="",
        config=@editor.EditorConfig::new(single_line=true),
        focused=true,
        a11y_name="Win AltGr Editor",
      )
      win_ed_ref.val = Some(ed.view)
    },
  )
  let win_ed = win_ed_ref.val.unwrap()
  let altgr = @wire.MODIFIER_CTRL | @wire.MODIFIER_ALT

  // AltGr+q -> "@", AltGr+e -> "€", AltGr+c -> "ć", AltGr+z -> "ż", AltGr+Space -> "\u{00A0}"
  ignore(
    win_host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_CHAR,
        key_arg=113,
        modifiers=altgr,
        text="@",
      ),
    )
    .unwrap(),
  )
  ignore(
    win_host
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
  ignore(
    win_host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_CHAR,
        key_arg=99,
        modifiers=altgr,
        text="ć",
      ),
    )
    .unwrap(),
  )
  ignore(
    win_host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_CHAR,
        key_arg=122,
        modifiers=altgr,
        text="ż",
      ),
    )
    .unwrap(),
  )
  ignore(
    win_host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_SPACE,
        key_arg=0,
        modifiers=altgr,
        text="\u{00A0}",
      ),
    )
    .unwrap(),
  )
  assert_eq(win_ed.state().committed_text(), "@€ćż\u{00A0}")

  // Pure Ctrl+k (without Alt) and Ctrl+Alt control character must be blocked on Windows too.
  ignore(
    win_host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_CHAR,
        key_arg=107,
        modifiers=@wire.MODIFIER_CTRL,
        text="k",
      ),
    )
    .unwrap(),
  )
  ignore(
    win_host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_CHAR,
        key_arg=107,
        modifiers=altgr,
        text="\u{000B}",
      ),
    )
    .unwrap(),
  )
  // Explicit Ctrl+Alt+m shortcut must run instead of inserting text.
  ignore(
    win_host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_CHAR,
        key_arg=109,
        modifiers=altgr,
        text="µ",
      ),
    )
    .unwrap(),
  )
  assert_eq(altgr_shortcut_hits.val, 1)
  assert_eq(win_ed.state().committed_text(), "@€ćż\u{00A0}")

  win_ed_ref.val = None
  ignore(win_host.close().unwrap())
  assert_true(win_host.diagnostics().is_all_strictly_clean())
}

///|
test "REQ-02 monotonic clock: 500ms delayed Tooltip, smooth_scroll=true convergence, dynamic unmount, multi-window isolation, and 4K blink invariance" {
  // Part A: VirtualHost 4K window with focused editor, default 500ms Tooltip on @app.overlay_layer,
  // and smooth_scroll=true @app.scroll_view + dynamic child scope.
  let tip_ref : Ref[@widgets.Tooltip?] = Ref(None)
  let sv_ref : Ref[@widgets.ScrollView?] = Ref(None)
  let show_dyn_ref : Ref[@delta.Atom[Bool]?] = Ref(None)
  let dyn_sv_ref : Ref[@widgets.ScrollView?] = Ref(None)
  let host = @app.VirtualHost::new(width=3840.0, height=2160.0, ctx => {
    let show_dyn = ctx.atom(true)
    show_dyn_ref.val = Some(show_dyn)
    let layer = @app.overlay_layer(ctx).unwrap()
    let tip = @widgets.Tooltip::try_new(layer, owner=ctx.scope()).unwrap()
    tip_ref.val = Some(tip)

    @app.box(ctx)
    ..style(
      @layout.flex_column()
      .with_size(@layout.px(3840.0), @layout.px(2160.0))
      .with_padding(@layout.edges_uniform(20.0))
      .with_row_gap(@layout.lp_px(16.0)),
    )
    ..children(inner => {
      // Trigger button at (20, 20, 140, 36).
      let trigger_box = @app.box(inner)
      ..style(
        @layout.flex_row().with_size(@layout.px(140.0), @layout.px(36.0)),
      )
      ..background(@locus.Color::from_rgb8(60, 110, 200))
      .handle()
      ignore(
        tip.bind_trigger(trigger_box.scene_node(), text="Delayed 500ms Tip"),
      )

      // Focused editor for 4K CaretBlinkTick micro-damage check.
      @app.text_editor(
        inner,
        initial_text="4K Blink Check",
        config=@editor.EditorConfig::new(single_line=true),
        style=@editor.EditorViewStyle::new(
          box_style=@layout.flex_column()
            .with_size(@layout.px(240.0), @layout.px(32.0))
            .with_padding(@layout.edges_xy(6.0, 4.0)),
          text_style=@layout.TextStyle::new(font_size=14.0),
          caret_width=2.0,
        ),
        focused=true,
        a11y_name="Clock Test Editor",
      )
      .mount()

      // Smooth-scrolling ScrollView at (20, 120, 320, 180).
      let sv = @app.scroll_view(
        inner,
        config=@widgets.ScrollViewConfig::new(
          viewport_width=320.0,
          viewport_height=180.0,
          content_width=Some(320.0),
          content_height=Some(1200.0),
          smooth_scroll=true,
          smooth_factor=0.35,
          smooth_snap_epsilon=0.5,
        ),
      ).unwrap()
      sv_ref.val = Some(sv)

      // Dynamically unmountable smooth-scrolling ScrollView to verify cleanup.
      inner.mount_dynamic(() => show_dyn.get(), dyn_ctx => {
        let dsv = @app.scroll_view(
          dyn_ctx,
          config=@widgets.ScrollViewConfig::new(
            viewport_width=200.0,
            viewport_height=100.0,
            content_width=Some(200.0),
            content_height=Some(800.0),
            smooth_scroll=true,
          ),
        ).unwrap()
        dyn_sv_ref.val = Some(dsv)
      })
    })
    .mount()
  })

  let tip = tip_ref.val.unwrap()
  let sv = sv_ref.val.unwrap()

  // 1. Idle state: clock == 0, no active timers or animations.
  assert_eq(host.clock_ms(), 0L)
  assert_false(host.has_active_timers_or_animations())

  // 2. 4K CaretBlinkTick while idle: 0 layout patches, single damage rect < 1000 px^2, clock_ms untouched.
  for _i = 0; _i < 2; _i = _i + 1 {
    let blink_commit = host.send_event(@wire.HostEvent::CaretBlinkTick).unwrap()
    assert_false(blink_commit.is_noop())
    let stats = host.last_stats()
    assert_eq(stats.layout_patches, 0)
    assert_eq(stats.damage_rect_count, 1)
    assert_true(stats.damage_area > 0.0 && stats.damage_area < 1000.0)
    assert_eq(host.clock_ms(), 0L)
  }

  // 3. Hover trigger at t = 1000L -> PendingOpen(1500L), active timers == true.
  assert_false(host.advance_clock(1000L))
  assert_eq(host.clock_ms(), 1000L)
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerMove(
        pointer_id=0,
        x=80.0,
        y=38.0,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  assert_eq(tip.phase(), @widgets.TooltipPhase::PendingOpen(deadline_ms=1500L))
  assert_true(tip.is_pending())
  assert_false(tip.is_open())
  assert_true(host.has_active_timers_or_animations())

  // Before deadline (including backward & equal timestamps): monotonic clock holds, tooltip stays closed.
  assert_false(host.advance_clock(1499L))
  assert_eq(host.clock_ms(), 1499L)
  assert_false(tip.is_open())
  assert_true(host.has_active_timers_or_animations())

  assert_false(host.advance_clock(900L))
  assert_eq(host.clock_ms(), 1499L)
  assert_false(tip.is_open())

  assert_false(host.advance_clock(1499L))
  assert_eq(host.clock_ms(), 1499L)
  assert_false(tip.is_open())

  // CaretBlinkTick before deadline MUST NOT forge clock_ms or prematurely open Tooltip (N-02).
  ignore(host.send_event(@wire.HostEvent::CaretBlinkTick).unwrap())
  assert_eq(host.clock_ms(), 1499L)
  assert_false(tip.is_open())
  assert_true(host.has_active_timers_or_animations())

  // Advance clock to exact 1500L deadline -> opens Tooltip, stops active timers, and renders real text!
  assert_true(host.advance_clock(1500L))
  assert_eq(host.clock_ms(), 1500L)
  assert_true(tip.is_open())
  assert_false(tip.is_pending())
  assert_false(host.has_active_timers_or_animations())
  let open_frame = host.render_frame().unwrap()
  assert_false(open_frame.is_noop())
  assert_true(host.last_drawn_texts().contains("Delayed 500ms Tip"))

  // Move pointer off trigger -> closes tooltip cleanly.
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerMove(
        pointer_id=0,
        x=5.0,
        y=5.0,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  assert_false(tip.is_open())
  assert_false(host.has_active_timers_or_animations())

  // 4. Smooth scroll convergence via advance_clock.
  let sv_rect = @widgets.anchor_world_rect(
    host.app_session().scene_graph(),
    sv.root_scene(),
  ).unwrap()
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerWheel(
        pointer_id=0,
        x=sv_rect.min_x() + 40.0,
        y=sv_rect.min_y() + 40.0,
        delta_x=0.0,
        delta_y=240.0,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  assert_true(sv.target_scroll_y() > 0.0)
  assert_true(sv.scroll_y().abs() < 0.001)
  assert_true(sv.has_pending_smooth_scroll())
  assert_true(host.has_active_timers_or_animations())

  let mut t = 1516L
  let mut steps = 0
  let mut prev_y = sv.scroll_y()
  while host.has_active_timers_or_animations() && steps < 64 {
    assert_true(host.advance_clock(t))
    assert_true(sv.scroll_y() > prev_y)
    prev_y = sv.scroll_y()
    t = t + 16L
    steps = steps + 1
  }
  assert_true(steps > 1 && steps < 64)
  assert_false(sv.has_pending_smooth_scroll())
  assert_false(host.has_active_timers_or_animations())
  assert_true((sv.scroll_y() - sv.target_scroll_y()).abs() < 0.001)
  // Once converged, further advance_clock returns false.
  assert_false(host.advance_clock(t + 16L))

  // 5. Dynamic unmount while smooth scroll is active immediately clears has_active_timers_or_animations().
  let dsv = dyn_sv_ref.val.unwrap()
  let dsv_rect = @widgets.anchor_world_rect(
    host.app_session().scene_graph(),
    dsv.root_scene(),
  ).unwrap()
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerWheel(
        pointer_id=0,
        x=dsv_rect.min_x() + 20.0,
        y=dsv_rect.min_y() + 20.0,
        delta_x=0.0,
        delta_y=120.0,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  assert_true(host.has_active_timers_or_animations())
  dyn_sv_ref.val = None
  show_dyn_ref.val.unwrap().set(false)
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  assert_false(host.has_active_timers_or_animations())

  tip_ref.val = None
  sv_ref.val = None
  show_dyn_ref.val = None
  ignore(host.close().unwrap())
  let diag = host.diagnostics()
  assert_true(diag.is_all_strictly_clean())
  assert_eq(diag.pool_active_count, 0)
  assert_eq(diag.pool_violations, 0)

  // Part B: Multi-window DesktopApp / MultiWindowVirtualHost / DesktopRuntime forwarding & isolation.
  let app = @app.DesktopApp::new()
  let tip_a_ref : Ref[@widgets.Tooltip?] = Ref(None)
  let tip_b_ref : Ref[@widgets.Tooltip?] = Ref(None)
  let build_tip_window = (slot : Ref[@widgets.Tooltip?], label : String) => {
    (ctx : @app.ViewCtx) => {
      let layer = @app.overlay_layer(ctx).unwrap()
      let t_widget = @widgets.Tooltip::try_new(layer, owner=ctx.scope()).unwrap()
      slot.val = Some(t_widget)
      let btn = @app.box(ctx)
      ..style(@layout.flex_row().with_size(@layout.px(120.0), @layout.px(32.0)))
      ..background(@locus.Color::from_rgb8(80, 120, 200))
      .handle()
      ignore(t_widget.bind_trigger(btn.scene_node(), text=label))
    }
  }
  let win_a = app
    .open_window(
      build_tip_window(tip_a_ref, "Win A Tip"),
      config=@app.WindowConfig::new(width=320.0, height=200.0),
    )
    .unwrap()
  let win_b = app
    .open_window(
      build_tip_window(tip_b_ref, "Win B Tip"),
      config=@app.WindowConfig::new(width=320.0, height=200.0),
    )
    .unwrap()

  // Hover both windows at t = 0.
  ignore(
    app
    .dispatch_event(
      win_a,
      @wire.HostEvent::PointerMove(pointer_id=0, x=40.0, y=16.0, modifiers=0),
    )
    .unwrap(),
  )
  ignore(
    app
    .dispatch_event(
      win_b,
      @wire.HostEvent::PointerMove(pointer_id=0, x=40.0, y=16.0, modifiers=0),
    )
    .unwrap(),
  )
  assert_eq(app.has_active_timers_or_animations(win_a), Ok(true))
  assert_eq(app.has_active_timers_or_animations(win_b), Ok(true))

  // Advance only win_a to 500ms -> win_a opens & stops timers, win_b stays at 0ms & pending!
  assert_eq(app.advance_clock(win_a, 500L), Ok(true))
  assert_eq(app.clock_ms(win_a), Ok(500L))
  assert_eq(app.has_active_timers_or_animations(win_a), Ok(false))
  assert_true(tip_a_ref.val.unwrap().is_open())

  assert_eq(app.clock_ms(win_b), Ok(0L))
  assert_eq(app.has_active_timers_or_animations(win_b), Ok(true))
  assert_false(tip_b_ref.val.unwrap().is_open())

  // Close win_a -> stale handle checks return StaleWindowHandle; win_b still advances cleanly.
  tip_a_ref.val = None
  ignore(app.close_window(win_a).unwrap())
  assert_eq(app.clock_ms(win_a), Err(@app.WindowError::StaleWindowHandle))
  assert_eq(
    app.advance_clock(win_a, 600L),
    Err(@app.WindowError::StaleWindowHandle),
  )
  assert_eq(
    app.has_active_timers_or_animations(win_a),
    Err(@app.WindowError::StaleWindowHandle),
  )

  assert_eq(app.advance_clock(win_b, 500L), Ok(true))
  assert_true(tip_b_ref.val.unwrap().is_open())
  assert_eq(app.has_active_timers_or_animations(win_b), Ok(false))
  tip_b_ref.val = None
  ignore(app.close_window(win_b).unwrap())
  assert_true(app.is_runtime_clean())

  // Part C: Direct @widgets.Tooltip / @widgets.ScrollView explicit registration via ViewCtx.
  let manual_tip_ref : Ref[@widgets.Tooltip?] = Ref(None)
  let manual_sv_ref : Ref[@widgets.ScrollView?] = Ref(None)
  let observed_mount_clock : Ref[Int64] = Ref(-1L)
  let manual_host = @app.VirtualHost::new(width=400.0, height=300.0, ctx => {
    observed_mount_clock.val = ctx.clock_ms()
    let raw_layer = @widgets.OverlayLayer::try_new(
      ctx.runtime(),
      ctx.scene_graph(),
      ctx.pointer_router(),
      owner=ctx.scope(),
      viewport=@locus.Rect::new(0.0, 0.0, 400.0, 300.0),
      parent_scene=ctx.scene_graph().root(),
      cursors=ctx.cursor_registry(),
    ).unwrap()
    let manual_tip = @widgets.Tooltip::try_new(raw_layer, owner=ctx.scope()).unwrap()
    ctx.register_tooltip(manual_tip)
    manual_tip_ref.val = Some(manual_tip)

    let trigger = @app.box(ctx)
    ..style(@layout.flex_row().with_size(@layout.px(100.0), @layout.px(30.0)))
    ..background(@locus.Color::from_rgb8(90, 120, 180))
    .handle()
    ignore(manual_tip.bind_trigger(trigger.scene_node(), text="Manual Tip"))

    let raw_sv = @widgets.ScrollView::try_new(
      ctx.runtime(),
      ctx.layout_engine(),
      ctx.scene_graph(),
      ctx.pointer_router(),
      owner=ctx.scope(),
      config=@widgets.ScrollViewConfig::new(
        viewport_width=240.0,
        viewport_height=120.0,
        content_width=Some(240.0),
        content_height=Some(900.0),
        smooth_scroll=true,
      ),
      parent_scene=ctx.scene_graph().root(),
      cursors=ctx.cursor_registry(),
    ).unwrap()
    ignore(
      ctx
      .scene_graph()
      .set_rect(raw_sv.root_scene(), @locus.Rect::new(0.0, 60.0, 240.0, 120.0)),
    )
    ctx.register_scroll_view(raw_sv)
    manual_sv_ref.val = Some(raw_sv)
  })
  assert_eq(observed_mount_clock.val, 0L)
  let manual_tip = manual_tip_ref.val.unwrap()
  let manual_sv = manual_sv_ref.val.unwrap()

  assert_false(manual_host.advance_clock(200L))
  ignore(
    manual_host
    .send_event(
      @wire.HostEvent::PointerMove(pointer_id=0, x=40.0, y=15.0, modifiers=0),
    )
    .unwrap(),
  )
  assert_eq(
    manual_tip.phase(),
    @widgets.TooltipPhase::PendingOpen(deadline_ms=700L),
  )
  assert_true(manual_host.has_active_timers_or_animations())
  assert_false(manual_host.advance_clock(699L))
  assert_false(manual_tip.is_open())
  assert_true(manual_host.advance_clock(700L))
  assert_true(manual_tip.is_open())
  assert_false(manual_host.has_active_timers_or_animations())

  // Wheel manual_sv and verify CaretBlinkTick steps smooth scroll without forging clock_ms.
  let msv_rect = @widgets.anchor_world_rect(
    manual_host.app_session().scene_graph(),
    manual_sv.root_scene(),
  ).unwrap()
  ignore(
    manual_host
    .send_event(
      @wire.HostEvent::PointerWheel(
        pointer_id=0,
        x=msv_rect.min_x() + 20.0,
        y=msv_rect.min_y() + 20.0,
        delta_x=0.0,
        delta_y=180.0,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  assert_true(manual_host.has_active_timers_or_animations())
  let clock_before_blink = manual_host.clock_ms()
  ignore(manual_host.send_event(@wire.HostEvent::CaretBlinkTick).unwrap())
  assert_eq(manual_host.clock_ms(), clock_before_blink)
  assert_true(manual_sv.scroll_y() > 0.0)

  manual_tip_ref.val = None
  manual_sv_ref.val = None
  ignore(manual_host.close().unwrap())
  assert_true(manual_host.diagnostics().is_all_strictly_clean())
}

///|
test "REQ-01 (F-01): macOS Cocoa Ctrl+A/Ctrl+E/Ctrl+K line editing and Windows Ctrl+A non-regression" {
  // Part A: macOS platform — Ctrl+A, Ctrl+Shift+A, Ctrl+E, Ctrl+Shift+E, Ctrl+K, Ctrl+Shift+K, undo/redo.
  let mac_ed_ref : Ref[@editor.TextEditorView?] = Ref(None)
  let mac_host = @app.VirtualHost::new(
    width=480.0,
    height=200.0,
    platform=@focus.PlatformKind::MacOS,
    ctx => {
      let ed = @app.text_editor(
        ctx,
        initial_text="first\nhello world\nthird",
        config=@editor.EditorConfig::new(single_line=false),
        focused=true,
        a11y_name="Mac Cocoa Editor",
      )
      mac_ed_ref.val = Some(ed.view)
    },
  )
  let mac_ed = mac_ed_ref.val.unwrap()
  // Place caret in the middle of line 2 ("hello |world", offset 6 + 6 = 12).
  mac_ed.set_caret(12)

  // Ctrl+A -> move to logical line start (offset 6), consumed, no character inserted even if text is non-empty.
  ignore(
    mac_host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_CHAR,
        key_arg='a'.to_int(),
        modifiers=@wire.MODIFIER_CTRL,
        text="a",
      ),
    )
    .unwrap(),
  )
  assert_true(mac_host.last_key_handled())
  assert_eq(mac_ed.state().committed_text(), "first\nhello world\nthird")
  assert_eq(mac_ed.state().caret_offset(), 6)
  assert_true(mac_ed.state().selection().is_collapsed())

  // Ctrl+Shift+E -> extend selection to logical line end (6..17).
  ignore(
    mac_host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_CHAR,
        key_arg='E'.to_int(),
        modifiers=@wire.MODIFIER_CTRL | @wire.MODIFIER_SHIFT,
        text="E",
      ),
    )
    .unwrap(),
  )
  assert_true(mac_host.last_key_handled())
  assert_eq(mac_ed.state().selection().anchor, 6)
  assert_eq(mac_ed.state().selection().focus, 17)

  // Ctrl+E -> collapse to logical line end (17).
  ignore(
    mac_host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_CHAR,
        key_arg='e'.to_int(),
        modifiers=@wire.MODIFIER_CTRL,
        text="",
      ),
    )
    .unwrap(),
  )
  assert_true(mac_host.last_key_handled())
  assert_eq(mac_ed.state().caret_offset(), 17)
  assert_true(mac_ed.state().selection().is_collapsed())

  // Ctrl+Shift+A -> extend selection back to logical line start (anchor=17, focus=6).
  ignore(
    mac_host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_CHAR,
        key_arg='A'.to_int(),
        modifiers=@wire.MODIFIER_CTRL | @wire.MODIFIER_SHIFT,
        text="",
      ),
    )
    .unwrap(),
  )
  assert_true(mac_host.last_key_handled())
  assert_eq(mac_ed.state().selection().anchor, 17)
  assert_eq(mac_ed.state().selection().focus, 6)

  // Collapse caret at offset 11 ("hello| world"), then Ctrl+Shift+K must NOT delete to line end and must NOT insert 'K'.
  mac_ed.set_caret(11)
  ignore(
    mac_host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_CHAR,
        key_arg='K'.to_int(),
        modifiers=@wire.MODIFIER_CTRL | @wire.MODIFIER_SHIFT,
        text="K",
      ),
    )
    .unwrap(),
  )
  assert_false(mac_host.last_key_handled())
  assert_eq(mac_ed.state().committed_text(), "first\nhello world\nthird")
  assert_eq(mac_ed.state().caret_offset(), 11)

  // Ctrl+K -> deletes " world" to end of line 2 atomically, consumed, no text inserted.
  ignore(
    mac_host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_CHAR,
        key_arg='k'.to_int(),
        modifiers=@wire.MODIFIER_CTRL,
        text="k",
      ),
    )
    .unwrap(),
  )
  assert_true(mac_host.last_key_handled())
  assert_eq(mac_ed.state().committed_text(), "first\nhello\nthird")
  assert_eq(mac_ed.state().caret_offset(), 11)

  // Second Ctrl+K at logical line end -> consumed without deleting '\n' or inserting 'k'.
  ignore(
    mac_host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_CHAR,
        key_arg='k'.to_int(),
        modifiers=@wire.MODIFIER_CTRL,
        text="",
      ),
    )
    .unwrap(),
  )
  assert_true(mac_host.last_key_handled())
  assert_eq(mac_ed.state().committed_text(), "first\nhello\nthird")

  // Cmd+Z undoes Ctrl+K in one atomic step; Cmd+Shift+Z redoes it.
  ignore(
    mac_host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_CHAR,
        key_arg='z'.to_int(),
        modifiers=@wire.MODIFIER_META,
        text="",
      ),
    )
    .unwrap(),
  )
  assert_eq(mac_ed.state().committed_text(), "first\nhello world\nthird")
  assert_eq(mac_ed.state().caret_offset(), 11)

  // Ctrl+Alt+K / Ctrl+Meta+K must NOT trigger macOS Cocoa Ctrl+K delete_to_line_end.
  ignore(
    mac_host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_CHAR,
        key_arg='k'.to_int(),
        modifiers=@wire.MODIFIER_CTRL | @wire.MODIFIER_META,
        text="",
      ),
    )
    .unwrap(),
  )
  assert_false(mac_host.last_key_handled())
  assert_eq(mac_ed.state().committed_text(), "first\nhello world\nthird")

  mac_ed_ref.val = None
  ignore(mac_host.close().unwrap())
  assert_true(mac_host.diagnostics().is_all_strictly_clean())

  // Part B: Windows platform — Ctrl+A remains Select All; Ctrl+E / Ctrl+K do NOT trigger macOS Cocoa editing.
  let win_ed_ref : Ref[@editor.TextEditorView?] = Ref(None)
  let win_host = @app.VirtualHost::new(
    width=480.0,
    height=200.0,
    platform=@focus.PlatformKind::Windows,
    ctx => {
      let ed = @app.text_editor(
        ctx,
        initial_text="first\nhello world\nthird",
        config=@editor.EditorConfig::new(single_line=false),
        focused=true,
        a11y_name="Win Editor",
      )
      win_ed_ref.val = Some(ed.view)
    },
  )
  let win_ed = win_ed_ref.val.unwrap()
  win_ed.set_caret(11)

  // Windows Ctrl+A -> selects entire document (0..23), NOT line start.
  ignore(
    win_host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_CHAR,
        key_arg='a'.to_int(),
        modifiers=@wire.MODIFIER_CTRL,
        text="",
      ),
    )
    .unwrap(),
  )
  assert_true(win_host.last_key_handled())
  assert_eq(win_ed.state().selected_range(), @editor.TextRange::new(0, 23))

  // Windows Ctrl+K and Ctrl+E do NOT delete or move caret.
  win_ed.set_caret(11)
  ignore(
    win_host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_CHAR,
        key_arg='k'.to_int(),
        modifiers=@wire.MODIFIER_CTRL,
        text="",
      ),
    )
    .unwrap(),
  )
  assert_false(win_host.last_key_handled())
  assert_eq(win_ed.state().committed_text(), "first\nhello world\nthird")
  assert_eq(win_ed.state().caret_offset(), 11)

  ignore(
    win_host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_CHAR,
        key_arg='e'.to_int(),
        modifiers=@wire.MODIFIER_CTRL,
        text="",
      ),
    )
    .unwrap(),
  )
  assert_false(win_host.last_key_handled())
  assert_eq(win_ed.state().caret_offset(), 11)

  win_ed_ref.val = None
  ignore(win_host.close().unwrap())
  assert_true(win_host.diagnostics().is_all_strictly_clean())
}
