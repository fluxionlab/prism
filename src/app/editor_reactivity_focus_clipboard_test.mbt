///|
fn m02_key_down(
  code : Int32,
  arg~ : Int32 = 0,
  modifiers~ : Int32 = 0,
  text~ : String = "",
) -> @wire.HostEvent {
  @wire.HostEvent::KeyEvent(
    key_kind=@wire.KEY_KIND_DOWN,
    key_code_tag=code,
    key_arg=arg,
    modifiers~,
    text~,
  )
}

///|
fn m02_key_repeat(
  code : Int32,
  arg~ : Int32 = 0,
  modifiers~ : Int32 = 0,
  text~ : String = "",
) -> @wire.HostEvent {
  @wire.HostEvent::KeyEvent(
    key_kind=@wire.KEY_KIND_REPEAT,
    key_code_tag=code,
    key_arg=arg,
    modifiers~,
    text~,
  )
}

///|
fn m02_char_down(ch : String, modifiers~ : Int32 = 0) -> @wire.HostEvent {
  let code_unit = if ch.length() > 0 { ch.code_unit_at(0).to_int() } else { 0 }
  m02_key_down(@wire.KEY_CODE_CHAR, arg=code_unit, modifiers~, text=ch)
}

///|
fn m02_key_name(k : @focus.KeyCode) -> String {
  match k {
    ArrowDown => "ArrowDown"
    ArrowRight => "ArrowRight"
    Escape => "Escape"
    Enter => "Enter"
    Space => "Space"
    Char(s) => "Char(" + s + ")"
    _ => "Other"
  }
}

///|
priv struct CountingQuery {
  inner : &@layout.TextLayoutQuery
  mut caret_queries : Int32
  mut selection_queries : Int32
}

///|
impl @layout.TextLayoutQuery for CountingQuery with fn caret_rect(
  self,
  id,
  offset_utf16,
) {
  self.caret_queries = self.caret_queries + 1
  self.inner.caret_rect(id, offset_utf16)
}

///|
impl @layout.TextLayoutQuery for CountingQuery with fn selection_rects(
  self,
  id,
  start_utf16,
  end_utf16,
) {
  self.selection_queries = self.selection_queries + 1
  self.inner.selection_rects(id, start_utf16, end_utf16)
}

///|
impl @layout.TextLayoutQuery for CountingQuery with fn hit_test_point(
  self,
  id,
  local_point,
) {
  self.inner.hit_test_point(id, local_point)
}

///|
test "M-02.1 MountedTextEditor on_change/on_input full interaction matrix and programmatic write isolation" {
  let ed_commit_ref : Ref[@app.MountedTextEditor?] = Ref(None)
  let ed_cancel_ref : Ref[@app.MountedTextEditor?] = Ref(None)
  let other_focus_ref : Ref[@focus.FocusId] = Ref(@focus.FocusId::none())
  let changes : Array[String] = []
  let inputs : Array[String] = []
  let cancel_changes : Array[String] = []
  let cancel_inputs : Array[String] = []
  let reactive_committed : Ref[String] = Ref("")
  let reactive_display : Ref[String] = Ref("")
  let reactive_committed_runs : Ref[Int32] = Ref(0)
  let reactive_display_runs : Ref[Int32] = Ref(0)

  let host = @app.VirtualHost::new(
    width=640.0,
    height=320.0,
    platform=@focus.PlatformKind::MacOS,
    ctx => {
      @app.box(ctx)
      ..style(
        @layout.flex_column()
        .with_size(@layout.px(640.0), @layout.px(320.0))
        .with_padding(@layout.edges_uniform(16.0))
        .with_row_gap(@layout.lp_px(12.0)),
      )
      ..children(col => {
        let ed1 = @app.text_editor(
            col,
            initial_text="hi",
            config=@editor.EditorConfig::new(single_line=false),
            style=@editor.EditorViewStyle::new(
              box_style=@layout.flex_column()
                .with_size(@layout.px(320.0), @layout.px(64.0))
                .with_padding(@layout.edges_xy(6.0, 4.0)),
              blur_policy=@editor.BlurPolicy::CommitComposition,
            ),
            focused=true,
            a11y_name="Main Editor",
          )
          ..on_change(v => changes.push(v))
          ..on_input(v => inputs.push(v))
          .handle()
        ed_commit_ref.val = Some(ed1)

        // Reactive observation of TextEditorView::committed_text / display_text.
        @app.text(col, () => {
          reactive_committed_runs.val = reactive_committed_runs.val + 1
          let s = ed1.view.committed_text()
          reactive_committed.val = s
          s
        })
        .mount()
        @app.text(col, () => {
          reactive_display_runs.val = reactive_display_runs.val + 1
          let s = ed1.view.display_text()
          reactive_display.val = s
          s
        })
        .mount()

        let ed2 = @app.text_editor(
            col,
            initial_text="base",
            config=@editor.EditorConfig::new(single_line=true),
            style=@editor.EditorViewStyle::new(
              box_style=@layout.flex_column()
                .with_size(@layout.px(320.0), @layout.px(36.0))
                .with_padding(@layout.edges_xy(6.0, 4.0)),
              blur_policy=@editor.BlurPolicy::CancelComposition,
            ),
            focused=false,
            a11y_name="Cancel Blur Editor",
          )
          ..on_change(v => cancel_changes.push(v))
          ..on_input(v => cancel_inputs.push(v))
          .handle()
        ed_cancel_ref.val = Some(ed2)

        let btn = @app.button(col, () => "Other")
          ..style(@layout.block_style().with_size(@layout.px(80.0), @layout.px(28.0)))
          ..focusable(key="other-btn")
          .handle()
        other_focus_ref.val = btn.focus_node()
      })
      .mount()
    },
  )

  let ed1 = ed_commit_ref.val.unwrap()
  let ed2 = ed_cancel_ref.val.unwrap()
  let other_fid = other_focus_ref.val
  assert_eq(changes.length(), 0)
  assert_eq(inputs.length(), 0)
  assert_eq(reactive_committed.val, "hi")
  assert_eq(reactive_display.val, "hi")

  // 1. KeyEvent: Char, Space, Backspace, Enter (multiline), Cmd+Z, Cmd+Shift+Z, Cmd+X, Cmd+V
  ignore(host.send_event(m02_char_down("!")).unwrap())
  assert_eq(changes, ["hi!"])
  assert_eq(inputs, ["hi!"])
  assert_eq(reactive_committed.val, "hi!")
  assert_eq(reactive_display.val, "hi!")

  ignore(host.send_event(m02_key_down(@wire.KEY_CODE_SPACE, text=" ")).unwrap())
  assert_eq(changes[changes.length() - 1], "hi! ")
  assert_eq(inputs[inputs.length() - 1], "hi! ")

  ignore(host.send_event(m02_key_down(@wire.KEY_CODE_BACKSPACE)).unwrap())
  assert_eq(changes[changes.length() - 1], "hi!")

  ignore(host.send_event(m02_key_down(@wire.KEY_CODE_ENTER)).unwrap())
  assert_eq(changes[changes.length() - 1], "hi!\n")

  // Non-mutating navigation + CaretBlinkTick must emit 0 on_change / 0 on_input / 0 signal runs.
  let c_before = changes.length()
  let i_before = inputs.length()
  let rc_before = reactive_committed_runs.val
  let rd_before = reactive_display_runs.val
  ignore(host.send_event(m02_key_down(@wire.KEY_CODE_ARROW_LEFT)).unwrap())
  ignore(host.send_event(m02_key_down(@wire.KEY_CODE_HOME)).unwrap())
  ignore(host.send_event(m02_key_down(@wire.KEY_CODE_END)).unwrap())
  ignore(host.send_event(@wire.HostEvent::CaretBlinkTick).unwrap())
  assert_eq(changes.length(), c_before)
  assert_eq(inputs.length(), i_before)
  assert_eq(reactive_committed_runs.val, rc_before)
  assert_eq(reactive_display_runs.val, rd_before)

  // Cmd+Z (undo newline) & Cmd+Shift+Z (redo newline)
  ignore(
    host.send_event(m02_char_down("z", modifiers=@wire.MODIFIER_META)).unwrap(),
  )
  assert_eq(changes[changes.length() - 1], "hi!")
  ignore(
    host
    .send_event(
      m02_char_down("z", modifiers=@wire.MODIFIER_META | @wire.MODIFIER_SHIFT),
    )
    .unwrap(),
  )
  assert_eq(changes[changes.length() - 1], "hi!\n")

  // Cmd+A + Cmd+X + Cmd+V
  ignore(
    host.send_event(m02_char_down("a", modifiers=@wire.MODIFIER_META)).unwrap(),
  )
  ignore(
    host.send_event(m02_char_down("x", modifiers=@wire.MODIFIER_META)).unwrap(),
  )
  assert_eq(changes[changes.length() - 1], "")
  assert_eq(host.clipboard_text(), "hi!\n")
  ignore(
    host.send_event(m02_char_down("v", modifiers=@wire.MODIFIER_META)).unwrap(),
  )
  assert_eq(changes[changes.length() - 1], "hi!\n")

  // 2. HostEvent::ClipboardPaste
  ignore(
    host.send_event(@wire.HostEvent::ClipboardPaste(text="pasted")).unwrap(),
  )
  assert_eq(changes[changes.length() - 1], "hi!\npasted")
  assert_eq(inputs[inputs.length() - 1], "hi!\npasted")

  // 3. HostEvent::A11yAction(SetValue)
  ignore(
    host
    .send_event(
      @wire.HostEvent::A11yAction(
        node_id=ed1.a11y_id.raw(),
        action=@wire.A11Y_ACTION_SET_VALUE,
        text="abc",
      ),
    )
    .unwrap(),
  )
  assert_eq(changes[changes.length() - 1], "abc")
  assert_eq(inputs[inputs.length() - 1], "abc")

  // 4. IME composition: SetMarkedText -> UpdateComposition -> UnmarkText
  let c_pre_ime = changes.length()
  let rc_pre_ime = reactive_committed_runs.val
  ignore(
    host
    .send_event(
      @wire.HostEvent::ImeSetMarkedText(
        text="zh",
        sub_sel_start=2,
        sub_sel_len=0,
        rep_start=-1,
        rep_len=0,
      ),
    )
    .unwrap(),
  )
  assert_eq(changes.length(), c_pre_ime) // NO on_change during composition!
  assert_eq(reactive_committed_runs.val, rc_pre_ime) // NO committed_text_sig during composition!
  assert_eq(inputs[inputs.length() - 1], "abczh")
  assert_eq(reactive_display.val, "abczh")

  ignore(
    host
    .send_event(
      @wire.HostEvent::ImeUpdateComposition(text="zhong", cursor_pos=5),
    )
    .unwrap(),
  )
  assert_eq(changes.length(), c_pre_ime)
  assert_eq(inputs[inputs.length() - 1], "abczhong")

  let i_pre_unmark = inputs.length()
  ignore(host.send_event(@wire.HostEvent::ImeUnmarkText).unwrap())
  assert_eq(changes.length(), c_pre_ime + 1)
  assert_eq(changes[changes.length() - 1], "abczhong")
  assert_eq(inputs.length(), i_pre_unmark) // display_text unchanged -> no duplicate on_input

  // 5. IME SetMarkedText -> ImeInsertText (replaces marked text with final kanji)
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
  assert_eq(inputs[inputs.length() - 1], "abczhongni")
  let c_pre_insert = changes.length()
  ignore(
    host
    .send_event(
      @wire.HostEvent::ImeInsertText(text="你", rep_start=-1, rep_len=0),
    )
    .unwrap(),
  )
  assert_eq(changes.length(), c_pre_insert + 1)
  assert_eq(changes[changes.length() - 1], "abczhong你")
  assert_eq(inputs[inputs.length() - 1], "abczhong你")

  // 6. IME SetMarkedText -> ImeCancelComposition (reverts display_text, committed_text unchanged)
  let c_pre_cancel = changes.length()
  ignore(
    host
    .send_event(
      @wire.HostEvent::ImeSetMarkedText(
        text="tmp",
        sub_sel_start=3,
        sub_sel_len=0,
        rep_start=-1,
        rep_len=0,
      ),
    )
    .unwrap(),
  )
  assert_eq(inputs[inputs.length() - 1], "abczhong你tmp")
  ignore(host.send_event(@wire.HostEvent::ImeCancelComposition).unwrap())
  assert_eq(changes.length(), c_pre_cancel)
  assert_eq(inputs[inputs.length() - 1], "abczhong你")

  // 7. PointerDown inside composing editor commits composition -> fires on_change once.
  let c_pre_ptr = changes.length()
  ignore(
    host
    .send_event(
      @wire.HostEvent::ImeSetMarkedText(
        text="X",
        sub_sel_start=1,
        sub_sel_len=0,
        rep_start=-1,
        rep_len=0,
      ),
    )
    .unwrap(),
  )
  let i_pre_ptr = inputs.length()
  let caret_r = ed1.view.caret_world_rect().unwrap()
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerDown(
        pointer_id=0,
        x=caret_r.min_x() + 1.0,
        y=caret_r.min_y() + 4.0,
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
      @wire.HostEvent::PointerUp(
        pointer_id=0,
        x=caret_r.min_x() + 1.0,
        y=caret_r.min_y() + 4.0,
        button=@locus.MouseButton::Left,
        click_count=1,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  assert_eq(changes.length(), c_pre_ptr + 1)
  assert_eq(changes[changes.length() - 1], "abczhong你X")
  assert_eq(inputs.length(), i_pre_ptr)

  // 8. BlurPolicy::CommitComposition -> moving focus to ed2 commits ed1 composition & fires on_change.
  let c_pre_blur_commit = changes.length()
  ignore(
    host
    .send_event(
      @wire.HostEvent::ImeSetMarkedText(
        text="Y",
        sub_sel_start=1,
        sub_sel_len=0,
        rep_start=-1,
        rep_len=0,
      ),
    )
    .unwrap(),
  )
  let i_pre_blur_commit = inputs.length()
  ignore(host.app_session().focus_manager().focus(ed2.focus_id))
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  assert_eq(changes.length(), c_pre_blur_commit + 1)
  assert_eq(changes[changes.length() - 1], "abczhong你XY")
  assert_eq(inputs.length(), i_pre_blur_commit)

  // 9. BlurPolicy::CancelComposition on ed2 -> blurring ed2 reverts display_text (fires on_input, 0 on_change).
  ignore(
    host
    .send_event(
      @wire.HostEvent::ImeSetMarkedText(
        text="zz",
        sub_sel_start=2,
        sub_sel_len=0,
        rep_start=-1,
        rep_len=0,
      ),
    )
    .unwrap(),
  )
  assert_eq(cancel_inputs, ["basezz"])
  assert_eq(cancel_changes.length(), 0)
  ignore(host.app_session().focus_manager().focus(other_fid))
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  assert_eq(cancel_changes.length(), 0)
  assert_eq(cancel_inputs, ["basezz", "base"])

  // 10. ExternalFocusChanged(focused=true) while composing cancels composition -> fires on_input, 0 on_change.
  ignore(host.app_session().focus_manager().focus(ed2.focus_id))
  ignore(
    host
    .send_event(
      @wire.HostEvent::ImeSetMarkedText(
        text="qq",
        sub_sel_start=2,
        sub_sel_len=0,
        rep_start=-1,
        rep_len=0,
      ),
    )
    .unwrap(),
  )
  let cc_before_ext = cancel_changes.length()
  ignore(
    host
    .send_event(
      @wire.HostEvent::ExternalFocusChanged(slot_id=1, focused=true),
    )
    .unwrap(),
  )
  assert_eq(cancel_changes.length(), cc_before_ext)
  assert_eq(cancel_inputs[cancel_inputs.length() - 1], "base")

  // 11. Programmatic writes MUST NOT trigger on_change or on_input (0 triggers).
  let c_prog = changes.length()
  let i_prog = inputs.length()
  ed1.view.set_text("prog1")
  ignore(
    ed1.view.apply_external_text("prog2", ed1.view.state().edit_version()),
  )
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  assert_eq(changes.length(), c_prog)
  assert_eq(inputs.length(), i_prog)
  assert_eq(reactive_committed.val, "prog2")
  assert_eq(reactive_display.val, "prog2")

  // 12. Deferred external sync superseding during IME cancel & high-version commit -> 0 on_change/on_input.
  ignore(host.app_session().focus_manager().focus(ed1.focus_id))
  ignore(
    host
    .send_event(
      @wire.HostEvent::ImeSetMarkedText(
        text="ime",
        sub_sel_start=3,
        sub_sel_len=0,
        rep_start=-1,
        rep_len=0,
      ),
    )
    .unwrap(),
  )
  let c_before_def_cancel = changes.length()
  let i_before_def_cancel = inputs.length()
  assert_eq(
    ed1.view.apply_external_text("ext-cancel", ed1.view.state().edit_version()),
    @editor.ExternalSyncResult::DeferredDuringComposition,
  )
  ignore(host.send_event(@wire.HostEvent::ImeCancelComposition).unwrap())
  assert_eq(ed1.view.state().committed_text(), "ext-cancel")
  assert_eq(changes.length(), c_before_def_cancel)
  assert_eq(inputs.length(), i_before_def_cancel)

  // High-version deferred sync superseding on ImeUnmarkText -> 0 on_change/on_input.
  ignore(
    host
    .send_event(
      @wire.HostEvent::ImeSetMarkedText(
        text="ime2",
        sub_sel_start=4,
        sub_sel_len=0,
        rep_start=-1,
        rep_len=0,
      ),
    )
    .unwrap(),
  )
  let c_before_def_commit = changes.length()
  let i_before_def_commit = inputs.length()
  assert_eq(
    ed1.view.apply_external_text(
      "ext-commit",
      ed1.view.state().edit_version() + 10L,
    ),
    @editor.ExternalSyncResult::DeferredDuringComposition,
  )
  ignore(host.send_event(@wire.HostEvent::ImeUnmarkText).unwrap())
  assert_eq(ed1.view.state().committed_text(), "ext-commit")
  assert_eq(changes.length(), c_before_def_commit)
  assert_eq(inputs.length(), i_before_def_commit)

  // 13. Selection-replaced IME cancel (display_text reverts, committed_text unchanged) & Escape cancel with deferred sync.
  ed1.view.set_text("hello world")
  ed1.view.set_selection(6, 11) // select "world"
  let c_sel_ime = changes.length()
  ignore(
    host
    .send_event(
      @wire.HostEvent::ImeSetMarkedText(
        text="zh",
        sub_sel_start=2,
        sub_sel_len=0,
        rep_start=-1,
        rep_len=0,
      ),
    )
    .unwrap(),
  )
  assert_eq(changes.length(), c_sel_ime)
  assert_eq(inputs[inputs.length() - 1], "hello zh")
  ignore(host.send_event(@wire.HostEvent::ImeCancelComposition).unwrap())
  assert_eq(changes.length(), c_sel_ime)
  assert_eq(inputs[inputs.length() - 1], "hello world")

  // Escape cancel with deferred sync -> 0 on_change / 0 on_input.
  ignore(
    host
    .send_event(
      @wire.HostEvent::ImeSetMarkedText(
        text="esc",
        sub_sel_start=3,
        sub_sel_len=0,
        rep_start=-1,
        rep_len=0,
      ),
    )
    .unwrap(),
  )
  let c_esc_def = changes.length()
  let i_esc_def = inputs.length()
  assert_eq(
    ed1.view.apply_external_text("ext-esc", ed1.view.state().edit_version()),
    @editor.ExternalSyncResult::DeferredDuringComposition,
  )
  ignore(host.send_event(m02_key_down(@wire.KEY_CODE_ESCAPE)).unwrap())
  assert_eq(ed1.view.state().committed_text(), "ext-esc")
  assert_eq(changes.length(), c_esc_def)
  assert_eq(inputs.length(), i_esc_def)

  // PointerDown commit superseded by high-version deferred sync -> 0 on_change / 0 on_input.
  ignore(
    host
    .send_event(
      @wire.HostEvent::ImeSetMarkedText(
        text="ptr",
        sub_sel_start=3,
        sub_sel_len=0,
        rep_start=-1,
        rep_len=0,
      ),
    )
    .unwrap(),
  )
  let c_ptr_def = changes.length()
  let i_ptr_def = inputs.length()
  assert_eq(
    ed1.view.apply_external_text(
      "ext-ptr",
      ed1.view.state().edit_version() + 10L,
    ),
    @editor.ExternalSyncResult::DeferredDuringComposition,
  )
  let ptr_r = ed1.view.caret_world_rect().unwrap()
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerDown(
        pointer_id=0,
        x=ptr_r.min_x() + 1.0,
        y=ptr_r.min_y() + 4.0,
        button=@locus.MouseButton::Left,
        click_count=1,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  assert_eq(ed1.view.state().committed_text(), "ext-ptr")
  assert_eq(changes.length(), c_ptr_def)
  assert_eq(inputs.length(), i_ptr_def)

  // Blur CancelComposition on ed2 superseded by deferred sync -> 0 on_change / 0 on_input.
  ignore(host.app_session().focus_manager().focus(ed2.focus_id))
  ignore(
    host
    .send_event(
      @wire.HostEvent::ImeSetMarkedText(
        text="bc",
        sub_sel_start=2,
        sub_sel_len=0,
        rep_start=-1,
        rep_len=0,
      ),
    )
    .unwrap(),
  )
  let cc_blur_def = cancel_changes.length()
  let ci_blur_def = cancel_inputs.length()
  assert_eq(
    ed2.view.apply_external_text("ext-blur", ed2.view.state().edit_version()),
    @editor.ExternalSyncResult::DeferredDuringComposition,
  )
  ignore(host.app_session().focus_manager().focus(other_fid))
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  assert_eq(ed2.view.state().committed_text(), "ext-blur")
  assert_eq(cancel_changes.length(), cc_blur_def)
  assert_eq(cancel_inputs.length(), ci_blur_def)

  ed_commit_ref.val = None
  ed_cancel_ref.val = None
  ignore(host.close().unwrap())
  assert_true(host.diagnostics().is_all_strictly_clean())
}

///|
test "M-02.1 MountedTextEditor bind_value two-way binding without recursion, IME protection, caret/undo preservation, and re-bind replacement" {
  let model_a_ref : Ref[@delta.Atom[String]?] = Ref(None)
  let model_b_ref : Ref[@delta.Atom[String]?] = Ref(None)
  let ed_ref : Ref[@app.MountedTextEditor?] = Ref(None)
  let change_log : Array[String] = []
  let input_log : Array[String] = []

  let host = @app.VirtualHost::new(
    width=480.0,
    height=200.0,
    platform=@focus.PlatformKind::MacOS,
    ctx => {
      let model_a = ctx.atom("hello")
      let model_b = ctx.atom("second")
      model_a_ref.val = Some(model_a)
      model_b_ref.val = Some(model_b)

      let ed = @app.text_editor(
          ctx,
          initial_text="",
          config=@editor.EditorConfig::new(single_line=true),
          focused=true,
        )
        ..bind_value(() => model_a.get())
        ..on_change(v => {
          change_log.push(v)
          model_a.set(v)
        })
        ..on_input(v => input_log.push(v))
        .handle()
      ed_ref.val = Some(ed)
    },
  )

  let model_a = model_a_ref.val.unwrap()
  let model_b = model_b_ref.val.unwrap()
  let ed = ed_ref.val.unwrap()

  // Initial bind_value synced "hello" without triggering on_change/on_input.
  assert_eq(ed.view.state().committed_text(), "hello")
  assert_eq(change_log.length(), 0)
  assert_eq(input_log.length(), 0)

  // Move caret to offset 2 ("he|llo") and type "X" -> two-way binding updates model_a
  // without recursion and preserves caret offset (3) and Undo history!
  ed.view.set_caret(2)
  ignore(host.send_event(m02_char_down("X")).unwrap())
  assert_eq(ed.view.state().committed_text(), "heXllo")
  assert_eq(model_a.peek(), "heXllo")
  assert_eq(ed.view.state().caret_offset(), 3)
  assert_eq(change_log, ["heXllo"])
  assert_eq(input_log, ["heXllo"])
  assert_true(ed.view.state().can_undo())

  // Cmd+Z must still undo cleanly (Undo stack was NOT cleared by bind_value NoChange!).
  ignore(
    host.send_event(m02_char_down("z", modifiers=@wire.MODIFIER_META)).unwrap(),
  )
  assert_eq(ed.view.state().committed_text(), "hello")
  assert_eq(model_a.peek(), "hello")

  // External model_a update flows into editor with 0 on_change / 0 on_input.
  let c_before_ext = change_log.length()
  let i_before_ext = input_log.length()
  model_a.set("from-server")
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  assert_eq(ed.view.state().committed_text(), "from-server")
  assert_eq(change_log.length(), c_before_ext)
  assert_eq(input_log.length(), i_before_ext)

  // IME protection: external model_a update during composition is deferred, not destructive.
  // Caret was preserved at offset 2 ("fr|om-server"), so marked text inserts at offset 2.
  ignore(
    host
    .send_event(
      @wire.HostEvent::ImeSetMarkedText(
        text="zh",
        sub_sel_start=2,
        sub_sel_len=0,
        rep_start=-1,
        rep_len=0,
      ),
    )
    .unwrap(),
  )
  model_a.set("background-push")
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  assert_true(ed.view.state().has_marked_text())
  assert_eq(ed.view.state().display_text(), "frzhom-server")

  // Committing IME wins over stale deferred update and syncs committed text to model_a.
  ignore(host.send_event(@wire.HostEvent::ImeUnmarkText).unwrap())
  assert_eq(ed.view.state().committed_text(), "frzhom-server")
  assert_eq(model_a.peek(), "frzhom-server")

  // Calling bind_value again disposes old effect and tracks only model_b.
  ed.bind_value(() => model_b.get())
  assert_eq(ed.view.state().committed_text(), "second")
  model_a.set("ignored-old-atom")
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  assert_eq(ed.view.state().committed_text(), "second")
  model_b.set("tracked-new-atom")
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  assert_eq(ed.view.state().committed_text(), "tracked-new-atom")

  ed_ref.val = None
  ignore(host.close().unwrap())
  assert_true(host.diagnostics().is_all_strictly_clean())
}

///|
test "M-02.1 MountedTextEditor on_submit, on_focus, and Phase 2c default key handler interception (editor & ButtonBuilder)" {
  let ed_submit_ref : Ref[@app.MountedTextEditor?] = Ref(None)
  let ed_plain_ref : Ref[@app.MountedTextEditor?] = Ref(None)
  let ed_multi_ref : Ref[@app.MountedTextEditor?] = Ref(None)
  let btn_ref : Ref[@app.ButtonBuilder?] = Ref(None)
  let parent_keys : Array[String] = []
  let editor_key_log : Array[String] = []
  let focus_events : Array[Bool] = []
  let submit_count : Ref[Int32] = Ref(0)
  let submit_changes : Array[String] = []
  let btn_clicks : Ref[Int32] = Ref(0)
  let intercept_arrow_down : Ref[Bool] = Ref(true)
  let intercept_enter : Ref[Bool] = Ref(false)
  let intercept_btn_enter : Ref[Bool] = Ref(false)
  let intercept_btn_space : Ref[Bool] = Ref(false)

  let host = @app.VirtualHost::new(
    width=640.0,
    height=320.0,
    platform=@focus.PlatformKind::MacOS,
    ctx => {
      let parent_fid = ctx.register_focus_node(
        focusable=false,
        key="container",
      )
      ignore(
        ctx
        .focus_manager()
        .on_key(
          parent_fid,
          kctx => parent_keys.push("bubble:" + m02_key_name(kctx.event().key())),
          scope=ctx.scope(),
        ),
      )

      @app.box(ctx)
      ..style(@layout.flex_column().with_size(@layout.px(640.0), @layout.px(320.0)))
      ..children(col => {
        let ed1 = @app.text_editor(
            col,
            initial_text="hello",
            config=@editor.EditorConfig::new(single_line=true),
            focus_parent=parent_fid,
            focused=true,
          )
          ..on_change(v => submit_changes.push(v))
          ..on_focus(f => focus_events.push(f))
          ..on_key(
            kctx => {
              editor_key_log.push(
                "capture:" + m02_key_name(kctx.event().key()),
              )
            },
            kind=@focus.KeyEventKind::Down,
            capture=true,
          )
          ..on_key(
            kctx => {
              editor_key_log.push("target:" + m02_key_name(kctx.event().key()))
              if kctx.event().key() == @focus.KeyCode::ArrowDown &&
                intercept_arrow_down.val {
                kctx.prevent_default()
                kctx.consume()
                kctx.stop_propagation()
              } else if kctx.event().key() == @focus.KeyCode::Enter &&
                intercept_enter.val {
                kctx.consume()
              }
            },
            kind=@focus.KeyEventKind::Down,
          )
          ..on_submit(() => {
            submit_count.val = submit_count.val + 1
            // Programmatic clear inside on_submit must NOT falsely fire on_change.
            match ed_submit_ref.val {
              Some(h) => h.view.set_text("")
              None => ()
            }
          })
          .handle()
        ed_submit_ref.val = Some(ed1)

        let ed2 = @app.text_editor(
            col,
            initial_text="plain",
            config=@editor.EditorConfig::new(single_line=true),
            focus_parent=parent_fid,
            focused=false,
          )
          .handle()
        ed_plain_ref.val = Some(ed2)

        let ed3 = @app.text_editor(
            col,
            initial_text="line1",
            config=@editor.EditorConfig::new(single_line=false),
            focus_parent=parent_fid,
            focused=false,
          )
          ..on_submit(() => submit_count.val = submit_count.val + 100)
          .handle()
        ed_multi_ref.val = Some(ed3)

        let btn = @app.button(col, () => "Submit")
          ..style(@layout.block_style().with_size(@layout.px(100.0), @layout.px(32.0)))
          ..on_click(() => btn_clicks.val = btn_clicks.val + 1)
          ..focusable(key="act-btn", parent=parent_fid)
          .handle()
        ignore(
          col
          .focus_manager()
          .on_key(
            btn.focus_node(),
            kctx => {
              if kctx.event().key() == @focus.KeyCode::Enter &&
                intercept_btn_enter.val {
                kctx.prevent_default()
              } else if kctx.event().key() == @focus.KeyCode::Space &&
                intercept_btn_space.val {
                kctx.consume()
              }
            },
            kind=@focus.KeyEventKind::Down,
            scope=col.scope(),
          ),
        )
        btn_ref.val = Some(btn)
      })
      .mount()
    },
  )

  let ed1 = ed_submit_ref.val.unwrap()
  let ed2 = ed_plain_ref.val.unwrap()
  let ed3 = ed_multi_ref.val.unwrap()
  let btn = btn_ref.val.unwrap()

  // 1. Phase 2a capture runs before Phase 2b target, and Phase 2b prevent_default/consume blocks Phase 2c editor ArrowDown!
  ed1.view.set_caret(0)
  ignore(host.send_event(m02_key_down(@wire.KEY_CODE_ARROW_DOWN)).unwrap())
  assert_eq(ed1.view.state().caret_offset(), 0) // Editor did NOT jump to end!
  assert_eq(editor_key_log, ["capture:ArrowDown", "target:ArrowDown"])
  assert_eq(parent_keys.length(), 0)

  // 2. Unintercepted ArrowRight runs in Phase 2c, moves caret, and does NOT leak to parent bubble!
  ignore(host.send_event(m02_key_down(@wire.KEY_CODE_ARROW_RIGHT)).unwrap())
  assert_eq(ed1.view.state().caret_offset(), 1)
  assert_eq(parent_keys.length(), 0)

  // 3. Escape with no composition passes through Phase 2c to parent bubble!
  ignore(host.send_event(m02_key_down(@wire.KEY_CODE_ESCAPE)).unwrap())
  assert_eq(parent_keys, ["bubble:Escape"])
  parent_keys.clear()

  // 4. on_submit guards: Repeat Enter, modified Enter, IME active Enter, and user-consumed Enter must NOT fire on_submit.
  ignore(host.send_event(m02_key_repeat(@wire.KEY_CODE_ENTER)).unwrap())
  ignore(
    host
    .send_event(
      m02_key_down(@wire.KEY_CODE_ENTER, modifiers=@wire.MODIFIER_SHIFT),
    )
    .unwrap(),
  )
  ignore(
    host
    .send_event(
      m02_key_down(@wire.KEY_CODE_ENTER, modifiers=@wire.MODIFIER_META),
    )
    .unwrap(),
  )
  ignore(
    host
    .send_event(
      m02_key_down(@wire.KEY_CODE_ENTER, modifiers=@wire.MODIFIER_CTRL),
    )
    .unwrap(),
  )
  ignore(
    host
    .send_event(
      m02_key_down(@wire.KEY_CODE_ENTER, modifiers=@wire.MODIFIER_ALT),
    )
    .unwrap(),
  )
  assert_eq(submit_count.val, 0)

  // Active IME composition blocks on_submit.
  ignore(
    host
    .send_event(
      @wire.HostEvent::ImeSetMarkedText(
        text="k",
        sub_sel_start=1,
        sub_sel_len=0,
        rep_start=-1,
        rep_len=0,
      ),
    )
    .unwrap(),
  )
  ignore(host.send_event(m02_key_down(@wire.KEY_CODE_ENTER)).unwrap())
  assert_eq(submit_count.val, 0)
  ignore(host.send_event(@wire.HostEvent::ImeCancelComposition).unwrap())

  // Phase 2b consume blocks Phase 2c on_submit.
  intercept_enter.val = true
  ignore(host.send_event(m02_key_down(@wire.KEY_CODE_ENTER)).unwrap())
  assert_eq(submit_count.val, 0)
  intercept_enter.val = false

  // Valid unmodified Enter Down fires on_submit, consumes & stops propagation, and programmatic set_text("") does NOT fire on_change.
  parent_keys.clear()
  let sc_before = submit_changes.length()
  ignore(host.send_event(m02_key_down(@wire.KEY_CODE_ENTER)).unwrap())
  assert_eq(submit_count.val, 1)
  assert_eq(ed1.view.state().committed_text(), "")
  assert_eq(submit_changes.length(), sc_before)
  assert_eq(parent_keys.length(), 0)
  assert_true(host.app_session().last_key_handled())

  // 5. Single-line editor WITHOUT on_submit leaves Enter unconsumed so parent receives it.
  // Also verifies on_focus receives false when ed1 blurs and true when ed1 re-focuses.
  ignore(host.app_session().focus_manager().focus(ed2.focus_id))
  assert_eq(focus_events, [false])
  parent_keys.clear()
  ignore(host.send_event(m02_key_down(@wire.KEY_CODE_ENTER)).unwrap())
  assert_eq(parent_keys, ["bubble:Enter"])

  ignore(host.app_session().focus_manager().focus(ed1.focus_id))
  assert_eq(focus_events, [false, true])

  // 6. Multi-line editor inserts newline on Enter and does NOT fire on_submit.
  ignore(host.app_session().focus_manager().focus(ed3.focus_id))
  ignore(host.send_event(m02_key_down(@wire.KEY_CODE_ENTER)).unwrap())
  assert_eq(ed3.view.state().committed_text(), "line1\n")
  assert_eq(submit_count.val, 1)

  // 7. ButtonBuilder::focusable in Phase 2c: default activation vs user on_key interception.
  ignore(host.app_session().focus_manager().focus(btn.focus_node()))
  parent_keys.clear()
  ignore(host.send_event(m02_key_down(@wire.KEY_CODE_ENTER)).unwrap())
  assert_eq(btn_clicks.val, 1)
  assert_eq(parent_keys.length(), 0) // Default consumed & stopped propagation

  // User prevent_default on button blocks Phase 2c activation while allowing bubble to parent!
  intercept_btn_enter.val = true
  ignore(host.send_event(m02_key_down(@wire.KEY_CODE_ENTER)).unwrap())
  assert_eq(btn_clicks.val, 1)
  assert_eq(parent_keys, ["bubble:Enter"])
  intercept_btn_enter.val = false

  // User consume on button blocks Phase 2c Space activation!
  intercept_btn_space.val = true
  ignore(host.send_event(m02_key_down(@wire.KEY_CODE_SPACE, text=" ")).unwrap())
  assert_eq(btn_clicks.val, 1)
  intercept_btn_space.val = false

  ed_submit_ref.val = None
  ed_plain_ref.val = None
  ed_multi_ref.val = None
  btn_ref.val = None
  ignore(host.close().unwrap())
  assert_true(host.diagnostics().is_all_strictly_clean())
}

///|
test "M-02.1 Editor visual sync cohesion on patch_count == 0 (A->B->A, set_caret, select_all, set_style, deferred set_text_layout_query, DPI Resize) and 4K blink micro-damage" {
  let ed_ref : Ref[@app.MountedTextEditor?] = Ref(None)
  let measurer = @app.ShapedTextPool::new()
  let query : CountingQuery = {
    inner: measurer,
    caret_queries: 0,
    selection_queries: 0,
  }

  let session = @app.AppSession::new(
    ctx => {
      @app.box(ctx)
      ..style(
        @layout.flex_column()
        .with_size(@layout.px(3840.0), @layout.px(2160.0))
        .with_padding(@layout.edges_uniform(16.0)),
      )
      ..children(col => {
        let ed = @app.text_editor(
            col,
            initial_text="Hello World",
            config=@editor.EditorConfig::new(single_line=true),
            style=@editor.EditorViewStyle::new(
              box_style=@layout.flex_column()
                .with_size(@layout.px(360.0), @layout.px(36.0))
                .with_padding(@layout.edges_xy(8.0, 6.0)),
              text_style=@layout.TextStyle::new(font_size=16.0),
              caret_width=2.0,
            ),
            focused=true,
          )
          .handle()
        ed_ref.val = Some(ed)
      })
      .mount()
    },
    width=3840.0,
    height=2160.0,
  )

  let ed = ed_ref.val.unwrap()

  // Frame 1: rendered BEFORE set_text_layout_query -> caret query unavailable -> view stays needing visual sync!
  let commit1 = @wire.decode_frame_commit(session.render_frame_wire(measurer)).unwrap()
  ignore(session.ack_frame(commit1.frame_seq))
  assert_true(ed.view.needs_visual_sync())

  // Attach TextLayoutQuery AFTER root(ctx) & Frame 1 -> marks live editors dirty.
  session.set_text_layout_query(Some(query))
  assert_true(ed.view.needs_visual_sync())

  // Frame 2 (IdleTick): patch_count == 0, yet sync_visuals() runs and positions caret at end of "Hello World"!
  let commit2 = @wire.decode_frame_commit(
    session.dispatch_event(@wire.HostEvent::IdleTick, measurer),
  ).unwrap()
  ignore(session.ack_frame(commit2.frame_seq))
  assert_eq(session.last_stats().layout_patches, 0)
  assert_false(ed.view.needs_visual_sync())
  assert_true(query.caret_queries > 0)
  let end_caret_x = ed.view.caret_scene_rect().unwrap().min_x()
  assert_true(end_caret_x > 60.0)

  // Frame 3 (IdleTick): clean idle frame -> 0 layout patches, 0 TextLayoutQuery calls, is_noop() == true!
  let cq_idle = query.caret_queries
  let sq_idle = query.selection_queries
  let commit3 = @wire.decode_frame_commit(
    session.dispatch_event(@wire.HostEvent::IdleTick, measurer),
  ).unwrap()
  ignore(session.ack_frame(commit3.frame_seq))
  assert_true(commit3.is_noop())
  assert_eq(session.last_stats().layout_patches, 0)
  assert_eq(query.caret_queries, cq_idle)
  assert_eq(query.selection_queries, sq_idle)

  // External set_caret(0) with patch_count == 0 syncs caret scene rect cleanly.
  ed.view.set_caret(0)
  let commit4 = @wire.decode_frame_commit(
    session.dispatch_event(@wire.HostEvent::IdleTick, measurer),
  ).unwrap()
  ignore(session.ack_frame(commit4.frame_seq))
  assert_eq(session.last_stats().layout_patches, 0)
  assert_true(ed.view.caret_scene_rect().unwrap().min_x() < 12.0)

  // External select_all() with patch_count == 0 syncs selection rect cleanly.
  ed.view.select_all()
  let commit5 = @wire.decode_frame_commit(
    session.dispatch_event(@wire.HostEvent::IdleTick, measurer),
  ).unwrap()
  ignore(session.ack_frame(commit5.frame_seq))
  assert_eq(session.last_stats().layout_patches, 0)
  assert_true(ed.view.visible_selection_rect_count() > 0)

  // Same-frame A -> B -> A mutation + caret move marks view dirty and syncs visuals cleanly.
  ed.view.set_caret(11)
  ignore(ed.view.insert_text("X"))
  ignore(ed.view.delete_backward())
  ed.view.set_caret(5)
  assert_true(ed.view.needs_visual_sync())
  let commit6 = @wire.decode_frame_commit(
    session.dispatch_event(@wire.HostEvent::IdleTick, measurer),
  ).unwrap()
  ignore(session.ack_frame(commit6.frame_seq))
  assert_false(ed.view.needs_visual_sync())
  assert_eq(ed.view.visible_selection_rect_count(), 0)
  let mid_x = ed.view.caret_scene_rect().unwrap().min_x()
  assert_true(mid_x > 20.0 && mid_x < end_caret_x)

  // Color-only set_style() with patch_count == 0 syncs cleanly and clears needs_visual_sync().
  let next_style = @editor.EditorViewStyle::new(
    box_style=ed.view.style().box_style,
    text_style=ed.view.style().text_style,
    caret_color=@locus.Color::from_rgb8(255, 0, 0),
    caret_width=2.0,
  )
  ed.view.set_style(next_style)
  let commit7 = @wire.decode_frame_commit(
    session.dispatch_event(@wire.HostEvent::IdleTick, measurer),
  ).unwrap()
  ignore(session.ack_frame(commit7.frame_seq))
  assert_eq(session.last_stats().layout_patches, 0)
  assert_false(ed.view.needs_visual_sync())

  // 4K CaretBlinkTick: 0 layout patches, 0 TextLayoutQuery calls, micro-damage < 1000 px^2!
  let cq_blink = query.caret_queries
  let blink_commit = @wire.decode_frame_commit(
    session.dispatch_event(@wire.HostEvent::CaretBlinkTick, measurer),
  ).unwrap()
  ignore(session.ack_frame(blink_commit.frame_seq))
  assert_false(blink_commit.is_noop())
  assert_eq(session.last_stats().layout_patches, 0)
  assert_eq(query.caret_queries, cq_blink)
  assert_eq(session.last_stats().damage_rect_count, 1)
  assert_true(
    session.last_stats().damage_area > 0.0 &&
    session.last_stats().damage_area < 1000.0,
  )

  // DPI scale_changed Resize marks live editors dirty and re-syncs cleanly.
  let cq_dpi = query.caret_queries
  let dpi_commit = @wire.decode_frame_commit(
    session.dispatch_event(
      @wire.HostEvent::Resize(width=3840.0, height=2160.0, scale_factor=2.0),
      measurer,
    ),
  ).unwrap()
  ignore(session.ack_frame(dpi_commit.frame_seq))
  assert_false(ed.view.needs_visual_sync())
  assert_true(query.caret_queries > cq_dpi)

  ed_ref.val = None
  ignore(session.destroy_wire(measurer))
  assert_true(session.diagnostics().is_strictly_clean())
}

///|
test "M-02.1 ViewCtx::write_clipboard / read_clipboard public API, host write decline preservation, and disposed guards" {
  let ctx_ref : Ref[@app.ViewCtx?] = Ref(None)
  let mount_write_ok : Ref[Bool] = Ref(false)
  let mount_read : Ref[String?] = Ref(None)

  let host = @app.VirtualHost::new(width=320.0, height=200.0, ctx => {
    ctx_ref.val = Some(ctx)
    mount_write_ok.val = ctx.write_clipboard("mount-seed")
    mount_read.val = ctx.read_clipboard()
  })

  let ctx = ctx_ref.val.unwrap()
  assert_true(mount_write_ok.val)
  assert_eq(mount_read.val, Some("mount-seed"))
  assert_eq(host.clipboard_text(), "mount-seed")

  // Attach host delegates: accepted write updates host & in-memory buffer.
  let host_written : Array[String] = []
  let allow_write : Ref[Bool] = Ref(true)
  let host_read_val : Ref[String?] = Ref(Some("from-os"))
  host
  .app_session()
  .set_clipboard_handlers(
    write=Some(s => {
      if allow_write.val {
        host_written.push(s)
        true
      } else {
        false
      }
    }),
    read=Some(() => host_read_val.val),
  )

  assert_true(ctx.write_clipboard("accepted-text"))
  assert_eq(host_written, ["accepted-text"])
  assert_eq(host.clipboard_text(), "accepted-text")

  // Host declines write -> returns false AND preserves prior in_memory_clipboard!
  allow_write.val = false
  assert_false(ctx.write_clipboard("declined-text"))
  assert_eq(host_written, ["accepted-text"])
  assert_eq(host.clipboard_text(), "accepted-text")

  // Host read delegates Some and None accurately.
  assert_eq(ctx.read_clipboard(), Some("from-os"))
  assert_eq(host.clipboard_text(), "from-os")
  host_read_val.val = None
  assert_eq(ctx.read_clipboard(), None)

  // After session disposal, write_clipboard returns false (without invoking host) and read_clipboard returns None.
  allow_write.val = true
  host_read_val.val = Some("post-dispose")
  ignore(host.close().unwrap())
  assert_false(ctx.write_clipboard("after-dispose"))
  assert_eq(host_written, ["accepted-text"])
  assert_eq(ctx.read_clipboard(), None)
  ctx_ref.val = None
  assert_true(host.diagnostics().is_all_strictly_clean())
}
