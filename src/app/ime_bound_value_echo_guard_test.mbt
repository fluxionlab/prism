///|
fn echo_guard_key_down(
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
fn echo_guard_char_down(ch : String, modifiers~ : Int32 = 0) -> @wire.HostEvent {
  let code_unit = if ch.length() > 0 { ch.code_unit_at(0).to_int() } else { 0 }
  echo_guard_key_down(@wire.KEY_CODE_CHAR, arg=code_unit, modifiers~, text=ch)
}

///|
test "REQ-01: controlled bind_value + on_input cross-frame Escape and backspace-empty IME cancel preserves committed text and Undo" {
  let model_ref : Ref[@delta.Atom[String]?] = Ref(None)
  let ed_ref : Ref[@app.MountedTextEditor?] = Ref(None)
  let changes : Array[String] = []
  let inputs : Array[String] = []

  let host = @app.VirtualHost::new(
    width=480.0,
    height=200.0,
    platform=@focus.PlatformKind::MacOS,
    ctx => {
      let model = ctx.atom("")
      model_ref.val = Some(model)
      let ed = @app.text_editor(
          ctx,
          initial_text="",
          config=@editor.EditorConfig::new(single_line=true),
          focused=true,
        )
        ..bind_value(() => model.get())
        ..on_input(v => {
          inputs.push(v)
          model.set(v)
        })
        ..on_change(v => changes.push(v))
        .handle()
      ed_ref.val = Some(ed)
    },
  )

  let model = model_ref.val.unwrap()
  let ed = ed_ref.val.unwrap()

  // Type "hello" via real keyboard events to seed Undo history.
  for ch in ["h", "e", "l", "l", "o"] {
    ignore(host.send_event(echo_guard_char_down(ch)).unwrap())
  }
  assert_eq(ed.view.state().committed_text(), "hello")
  assert_eq(model.peek(), "hello")
  assert_true(ed.view.state().can_undo())
  let changes_before_ime = changes.length()

  // Frame 1: enter active IME composition ("ni").
  // on_input writes "helloni" to shared model; Frame 1 flush runs bind_value.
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
  assert_true(ed.view.state().has_marked_text())
  assert_eq(ed.view.state().display_text(), "helloni")
  assert_eq(ed.view.state().committed_text(), "hello")
  assert_eq(model.peek(), "helloni")
  assert_eq(ed.view.state().pending_external_sync_version(), None)
  assert_eq(changes.length(), changes_before_ime)

  // Frame 2 (cross-frame): press Escape to cancel IME composition.
  ignore(
    host.send_event(echo_guard_key_down(@wire.KEY_CODE_ESCAPE)).unwrap(),
  )
  assert_false(ed.view.state().has_marked_text())
  assert_eq(ed.view.state().committed_text(), "hello")
  assert_eq(ed.view.state().display_text(), "hello")
  assert_eq(model.peek(), "hello")
  assert_eq(changes.length(), changes_before_ime)
  assert_true(ed.view.state().can_undo())

  // Cross-frame multi-step composition canceled by backspacing marked text to empty (macOS setMarkedText "").
  ignore(
    host
    .send_event(
      @wire.HostEvent::ImeSetMarkedText(
        text="z",
        sub_sel_start=1,
        sub_sel_len=0,
        rep_start=-1,
        rep_len=0,
      ),
    )
    .unwrap(),
  )
  assert_eq(model.peek(), "helloz")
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
  assert_eq(model.peek(), "hellozh")
  ignore(
    host
    .send_event(
      @wire.HostEvent::ImeSetMarkedText(
        text="z",
        sub_sel_start=1,
        sub_sel_len=0,
        rep_start=-1,
        rep_len=0,
      ),
    )
    .unwrap(),
  )
  assert_eq(model.peek(), "helloz")
  ignore(
    host
    .send_event(
      @wire.HostEvent::ImeSetMarkedText(
        text="",
        sub_sel_start=0,
        sub_sel_len=0,
        rep_start=-1,
        rep_len=0,
      ),
    )
    .unwrap(),
  )
  assert_false(ed.view.state().has_marked_text())
  assert_eq(ed.view.state().committed_text(), "hello")
  assert_eq(ed.view.state().display_text(), "hello")
  assert_eq(model.peek(), "hello")
  assert_eq(changes.length(), changes_before_ime)
  assert_true(ed.view.state().can_undo())

  // Windows IMM32 update_composition -> empty backspace cancel path.
  ignore(
    host
    .send_event(
      @wire.HostEvent::ImeUpdateComposition(text="han", cursor_pos=3),
    )
    .unwrap(),
  )
  assert_eq(model.peek(), "hellohan")
  assert_eq(ed.view.state().pending_external_sync_version(), None)
  ignore(
    host
    .send_event(@wire.HostEvent::ImeUpdateComposition(text="", cursor_pos=0))
    .unwrap(),
  )
  assert_false(ed.view.state().has_marked_text())
  assert_eq(ed.view.state().committed_text(), "hello")
  assert_eq(model.peek(), "hello")
  assert_eq(changes.length(), changes_before_ime)
  assert_true(ed.view.state().can_undo())

  // Existing Undo history remains intact and can undo "hello" back to "".
  ignore(
    host
    .send_event(echo_guard_char_down("z", modifiers=@wire.MODIFIER_META))
    .unwrap(),
  )
  assert_eq(ed.view.state().committed_text(), "")
  assert_eq(model.peek(), "")
  assert_eq(changes.length(), changes_before_ime + 1)

  ed_ref.val = None
  model_ref.val = None
  ignore(host.close().unwrap())
  assert_true(host.diagnostics().is_all_strictly_clean())
}

///|
test "REQ-01: real external override and A->B->A oscillation during active IME composition still take effect" {
  let model_ref : Ref[@delta.Atom[String]?] = Ref(None)
  let ed_ref : Ref[@app.MountedTextEditor?] = Ref(None)
  let changes : Array[String] = []

  let host = @app.VirtualHost::new(
    width=480.0,
    height=200.0,
    platform=@focus.PlatformKind::MacOS,
    ctx => {
      let model = ctx.atom("hello")
      model_ref.val = Some(model)
      let ed = @app.text_editor(
          ctx,
          initial_text="",
          config=@editor.EditorConfig::new(single_line=true),
          focused=true,
        )
        ..bind_value(() => model.get())
        ..on_input(v => model.set(v))
        ..on_change(v => changes.push(v))
        .handle()
      ed_ref.val = Some(ed)
    },
  )

  let model = model_ref.val.unwrap()
  let ed = ed_ref.val.unwrap()
  ed.view.set_caret(5)

  // 1. External write to a different string ("override") during active IME composition.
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
  assert_eq(ed.view.state().display_text(), "helloni")
  assert_eq(model.peek(), "helloni")
  assert_eq(ed.view.state().pending_external_sync_version(), None)

  model.set("override")
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  assert_true(ed.view.state().has_marked_text())
  assert_eq(ed.view.state().display_text(), "helloni")
  assert_true(ed.view.state().pending_external_sync_version() is Some(_))

  // Cancel composition -> deferred external "override" lands cleanly with 0 on_change.
  ignore(
    host.send_event(echo_guard_key_down(@wire.KEY_CODE_ESCAPE)).unwrap(),
  )
  assert_false(ed.view.state().has_marked_text())
  assert_eq(ed.view.state().committed_text(), "override")
  assert_eq(ed.view.state().display_text(), "override")
  assert_eq(model.peek(), "override")
  assert_eq(changes.length(), 0)

  // 2. External A -> B -> A oscillation returning to the original echo string ("baseni"):
  //    once B cleared the echo lock, returning to A MUST queue as an authoritative external sync.
  model.set("base")
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  assert_eq(ed.view.state().committed_text(), "base")
  ed.view.set_caret(4)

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
  assert_eq(ed.view.state().display_text(), "baseni")
  assert_eq(model.peek(), "baseni")
  assert_eq(ed.view.state().pending_external_sync_version(), None)

  // B: external model clears to "" -> clears echo lock and queues "".
  model.set("")
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  assert_true(ed.view.state().pending_external_sync_version() is Some(_))

  // A: external model writes back "baseni" -> MUST NOT be skipped as echo; replaces pending sync!
  model.set("baseni")
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  assert_true(ed.view.state().pending_external_sync_version() is Some(_))

  // Cancel composition -> lands at latest external value "baseni" (not "" or "base").
  ignore(
    host.send_event(echo_guard_key_down(@wire.KEY_CODE_ESCAPE)).unwrap(),
  )
  assert_false(ed.view.state().has_marked_text())
  assert_eq(ed.view.state().committed_text(), "baseni")
  assert_eq(model.peek(), "baseni")
  assert_eq(changes.length(), 0)

  ed_ref.val = None
  model_ref.val = None
  ignore(host.close().unwrap())
  assert_true(host.diagnostics().is_all_strictly_clean())
}

///|
test "REQ-01: unmarkText confirming identical ASCII text and bind_value rebind clear echo snapshot" {
  let model_a_ref : Ref[@delta.Atom[String]?] = Ref(None)
  let model_b_ref : Ref[@delta.Atom[String]?] = Ref(None)
  let ed_ref : Ref[@app.MountedTextEditor?] = Ref(None)
  let changes : Array[String] = []

  let host = @app.VirtualHost::new(
    width=480.0,
    height=200.0,
    platform=@focus.PlatformKind::MacOS,
    ctx => {
      let model_a = ctx.atom("hello")
      let model_b = ctx.atom("helloabc")
      model_a_ref.val = Some(model_a)
      model_b_ref.val = Some(model_b)
      let ed = @app.text_editor(
          ctx,
          initial_text="",
          config=@editor.EditorConfig::new(single_line=true),
          focused=true,
        )
        ..bind_value(() => model_a.get())
        ..on_input(v => model_a.set(v))
        ..on_change(v => changes.push(v))
        .handle()
      ed_ref.val = Some(ed)
    },
  )

  let model_a = model_a_ref.val.unwrap()
  let model_b = model_b_ref.val.unwrap()
  let ed = ed_ref.val.unwrap()
  ed.view.set_caret(5)

  // 1. unmarkText confirming identical ASCII preedit ("abc"): display_changed == false on confirm.
  ignore(
    host
    .send_event(
      @wire.HostEvent::ImeSetMarkedText(
        text="abc",
        sub_sel_start=3,
        sub_sel_len=0,
        rep_start=-1,
        rep_len=0,
      ),
    )
    .unwrap(),
  )
  assert_eq(ed.view.state().display_text(), "helloabc")
  assert_eq(model_a.peek(), "helloabc")
  assert_eq(ed.view.state().pending_external_sync_version(), None)

  ignore(host.send_event(@wire.HostEvent::ImeUnmarkText).unwrap())
  assert_false(ed.view.state().has_marked_text())
  assert_eq(ed.view.state().committed_text(), "helloabc")
  assert_eq(changes, ["helloabc"])

  // 2. Replace-selection unmarkText where committed_changed == false && display_changed == false:
  //    select "abc" (5..8), mark "abc", then unmarkText -> both committed and display stay "helloabc".
  ed.view.set_selection(5, 8)
  ignore(
    host
    .send_event(
      @wire.HostEvent::ImeSetMarkedText(
        text="abc",
        sub_sel_start=3,
        sub_sel_len=0,
        rep_start=-1,
        rep_len=0,
      ),
    )
    .unwrap(),
  )
  assert_true(ed.view.state().has_marked_text())
  assert_eq(ed.view.state().display_text(), "helloabc")
  ignore(host.send_event(@wire.HostEvent::ImeUnmarkText).unwrap())
  assert_false(ed.view.state().has_marked_text())
  assert_eq(ed.view.state().committed_text(), "helloabc")

  // 3. Rebinding bind_value during active IME composition clears prior echo snapshot
  //    so the new model's initial value (even if equal to display_text) is queued authoritatively.
  ignore(
    host
    .send_event(
      @wire.HostEvent::ImeSetMarkedText(
        text="x",
        sub_sel_start=1,
        sub_sel_len=0,
        rep_start=-1,
        rep_len=0,
      ),
    )
    .unwrap(),
  )
  assert_eq(ed.view.state().display_text(), "helloabcx")
  assert_eq(ed.view.state().pending_external_sync_version(), None)
  model_b.set("helloabcx")
  ed.bind_value(() => model_b.get())
  assert_true(ed.view.state().pending_external_sync_version() is Some(_))
  ignore(
    host.send_event(echo_guard_key_down(@wire.KEY_CODE_ESCAPE)).unwrap(),
  )
  assert_eq(ed.view.state().committed_text(), "helloabcx")

  ed_ref.val = None
  model_a_ref.val = None
  model_b_ref.val = None
  ignore(host.close().unwrap())
  assert_true(host.diagnostics().is_all_strictly_clean())
}
