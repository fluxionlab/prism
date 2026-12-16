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
