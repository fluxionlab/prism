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

///|
fn clamp_utf16_prefix(s : String, max_len : Int) -> String {
  if s.length() <= max_len {
    s
  } else {
    s.clamped_view(start=0, end=max_len).to_owned()
  }
}

///|
test "REQ-03: controlled bind_value with max_len synchronous clamping in on_input preserves committed text and Undo across multi-step IME cancel" {
  let model_ref : Ref[@delta.Atom[String]?] = Ref(None)
  let ed_ref : Ref[@app.MountedTextEditor?] = Ref(None)
  let changes : Array[String] = []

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
        ..on_input(v => model.set(clamp_utf16_prefix(v, 4)))
        ..on_change(v => changes.push(v))
        .handle()
      ed_ref.val = Some(ed)
    },
  )

  let model = model_ref.val.unwrap()
  let ed = ed_ref.val.unwrap()

  // Seed "hi" via real keyboard events so Undo history exists.
  for ch in ["h", "i"] {
    ignore(host.send_event(echo_guard_char_down(ch)).unwrap())
  }
  assert_eq(ed.view.state().committed_text(), "hi")
  assert_eq(model.peek(), "hi")
  assert_true(ed.view.state().can_undo())
  let changes_before_ime = changes.length()

  // Step 1: IME marked text "nih" -> after_display = "hinih" (len 5),
  // on_input synchronously clamps model to "hini" (len 4 != pre_bound "hi", != "hinih").
  ignore(
    host
    .send_event(
      @wire.HostEvent::ImeSetMarkedText(
        text="nih",
        sub_sel_start=3,
        sub_sel_len=0,
        rep_start=-1,
        rep_len=0,
      ),
    )
    .unwrap(),
  )
  assert_true(ed.view.state().has_marked_text())
  assert_eq(ed.view.state().display_text(), "hinih")
  assert_eq(model.peek(), "hini")
  assert_eq(ed.view.state().pending_external_sync_version(), None)

  // Step 2: Multi-step update changing derived clamped value ("hi" + "zhong" -> "hizh",
  // pre_bound "hini" != post_bound "hizh" != display "hizhong").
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
  assert_true(ed.view.state().has_marked_text())
  assert_eq(ed.view.state().display_text(), "hizhong")
  assert_eq(model.peek(), "hizh")
  assert_eq(ed.view.state().pending_external_sync_version(), None)

  // Step 3: Escape cancels IME composition -> original committed_text "hi" and Undo stack stay intact.
  ignore(
    host.send_event(echo_guard_key_down(@wire.KEY_CODE_ESCAPE)).unwrap(),
  )
  assert_false(ed.view.state().has_marked_text())
  assert_eq(ed.view.state().committed_text(), "hi")
  assert_eq(ed.view.state().display_text(), "hi")
  assert_eq(model.peek(), "hi")
  assert_eq(changes.length(), changes_before_ime)
  assert_true(ed.view.state().can_undo())

  // Verify Undo still cleanly rolls back "hi" -> "".
  ignore(
    host
    .send_event(echo_guard_char_down("z", modifiers=@wire.MODIFIER_META))
    .unwrap(),
  )
  assert_eq(ed.view.state().committed_text(), "")
  assert_eq(model.peek(), "")

  ed_ref.val = None
  model_ref.val = None
  ignore(host.close().unwrap())
  assert_true(host.diagnostics().is_all_strictly_clean())
}

///|
test "REQ-03: one-way controlled on_input and cross-frame external reset during IME still enqueue pending_external_sync" {
  let model_ref : Ref[@delta.Atom[String]?] = Ref(None)
  let rev_ref : Ref[@delta.Atom[Int32]?] = Ref(None)
  let ed_ref : Ref[@app.MountedTextEditor?] = Ref(None)
  let changes : Array[String] = []

  // Part A: One-way controlled editor where on_input does NOT write back to model.
  let host_a = @app.VirtualHost::new(
    width=480.0,
    height=200.0,
    platform=@focus.PlatformKind::MacOS,
    ctx => {
      let model = ctx.atom("hello")
      let rev = ctx.atom(0)
      model_ref.val = Some(model)
      rev_ref.val = Some(rev)
      let ed = @app.text_editor(
          ctx,
          initial_text="",
          config=@editor.EditorConfig::new(single_line=true),
          focused=true,
        )
        ..bind_value(() => {
          ignore(rev.get())
          model.get()
        })
        ..on_input(_ => ())
        ..on_change(v => changes.push(v))
        .handle()
      ed_ref.val = Some(ed)
    },
  )

  let model = model_ref.val.unwrap()
  let rev = rev_ref.val.unwrap()
  let ed = ed_ref.val.unwrap()
  ed.view.set_caret(5)

  // Frame 1: IME "ni" -> on_input does NOT write model (model stays "hello").
  // Frame 1 flush MUST clear unconsumed primary echo ("helloni").
  ignore(
    host_a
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
  assert_eq(model.peek(), "hello")
  assert_eq(ed.view.state().pending_external_sync_version(), None)

  // Frame 2: While still composing at the SAME edit_version, external code explicitly sets
  // model to "helloni". Because Frame 1 flush cleared the transient echo, this real external
  // write MUST enqueue pending_external_sync and land upon Escape cancel!
  model.set("helloni")
  ignore(host_a.send_event(@wire.HostEvent::IdleTick).unwrap())
  assert_true(ed.view.state().pending_external_sync_version() is Some(_))
  ignore(
    host_a.send_event(echo_guard_key_down(@wire.KEY_CODE_ESCAPE)).unwrap(),
  )
  assert_false(ed.view.state().has_marked_text())
  assert_eq(ed.view.state().committed_text(), "helloni")
  assert_eq(changes.length(), 0)

  // Next: one-way controlled editor where user types "!" locally (model still "helloni", editor "helloni!"),
  // then starts IME "x" (pre_bound == post_bound == "helloni"), and SAME-FRAME external signal forces
  // reset back to bound value "helloni" before flush -> MUST NOT be swallowed as derived echo!
  ed.view.set_caret(7)
  ignore(host_a.send_event(echo_guard_char_down("!")).unwrap())
  assert_eq(ed.view.state().committed_text(), "helloni!")
  assert_eq(model.peek(), "helloni")
  ignore(
    host_a
    .app_session()
    .dispatch_event_only(
      @wire.HostEvent::ImeSetMarkedText(
        text="x",
        sub_sel_start=1,
        sub_sel_len=0,
        rep_start=-1,
        rep_len=0,
      ),
      host_a.text_pool(),
    ),
  )
  rev.set(1)
  ignore(host_a.render_frame())
  assert_true(ed.view.state().pending_external_sync_version() is Some(_))
  ignore(
    host_a.send_event(echo_guard_key_down(@wire.KEY_CODE_ESCAPE)).unwrap(),
  )
  assert_false(ed.view.state().has_marked_text())
  assert_eq(ed.view.state().committed_text(), "helloni")

  ed_ref.val = None
  model_ref.val = None
  rev_ref.val = None
  ignore(host_a.close().unwrap())
  assert_true(host_a.diagnostics().is_all_strictly_clean())

  // Part B: Two-way controlled editor where Frame 1 consumes echo once, then Frame 2 external
  // re-emit of the exact same string (same edit_version) MUST enqueue pending_external_sync.
  let model_b_ref : Ref[@delta.Atom[String]?] = Ref(None)
  let rev_b_ref : Ref[@delta.Atom[Int32]?] = Ref(None)
  let ed_b_ref : Ref[@app.MountedTextEditor?] = Ref(None)
  let host_b = @app.VirtualHost::new(
    width=480.0,
    height=200.0,
    platform=@focus.PlatformKind::MacOS,
    ctx => {
      let model_b = ctx.atom("base")
      let rev_b = ctx.atom(0)
      model_b_ref.val = Some(model_b)
      rev_b_ref.val = Some(rev_b)
      let ed_b = @app.text_editor(
          ctx,
          initial_text="",
          config=@editor.EditorConfig::new(single_line=true),
          focused=true,
        )
        ..bind_value(() => {
          ignore(rev_b.get())
          model_b.get()
        })
        ..on_input(v => model_b.set(v))
        .handle()
      ed_b_ref.val = Some(ed_b)
    },
  )
  let model_b = model_b_ref.val.unwrap()
  let rev_b = rev_b_ref.val.unwrap()
  let ed_b = ed_b_ref.val.unwrap()
  ed_b.view.set_caret(4)

  ignore(
    host_b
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
  assert_eq(model_b.peek(), "baseni")
  assert_eq(ed_b.view.state().pending_external_sync_version(), None)

  // Frame 2: authoritative re-sync of "baseni" via external signal while still composing.
  rev_b.set(1)
  ignore(host_b.send_event(@wire.HostEvent::IdleTick).unwrap())
  assert_true(ed_b.view.state().pending_external_sync_version() is Some(_))
  ignore(
    host_b.send_event(echo_guard_key_down(@wire.KEY_CODE_ESCAPE)).unwrap(),
  )
  assert_eq(ed_b.view.state().committed_text(), "baseni")

  ed_b_ref.val = None
  model_b_ref.val = None
  rev_b_ref.val = None
  ignore(host_b.close().unwrap())
  assert_true(host_b.diagnostics().is_all_strictly_clean())
}

///|
test "REQ-03 (DEF-C1-01): VSync coalesced multi-step IME with max_len clamp preserves echo across same-frame updates" {
  // Case A: first step writes derived clamped value ("nih" -> "hini"),
  //         second same-frame step before flush clamps to the same bound value ("niha" -> "hini").
  {
    let model_ref : Ref[@delta.Atom[String]?] = Ref(None)
    let ed_ref : Ref[@app.MountedTextEditor?] = Ref(None)
    let changes : Array[String] = []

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
          ..on_input(v => model.set(clamp_utf16_prefix(v, 4)))
          ..on_change(v => changes.push(v))
          .handle()
        ed_ref.val = Some(ed)
      },
    )

    let model = model_ref.val.unwrap()
    let ed = ed_ref.val.unwrap()
    let sess = host.app_session()
    let pool = host.text_pool()

    for ch in ["h", "i"] {
      ignore(host.send_event(echo_guard_char_down(ch)).unwrap())
    }
    assert_eq(ed.view.state().committed_text(), "hi")
    assert_eq(model.peek(), "hi")
    assert_true(ed.view.state().can_undo())
    let changes_before = changes.length()

    // Same VSync frame (no flush_scheduler between step 1 and step 2):
    ignore(
      sess.dispatch_event_only(
        @wire.HostEvent::ImeSetMarkedText(
          text="nih",
          sub_sel_start=3,
          sub_sel_len=0,
          rep_start=-1,
          rep_len=0,
        ),
        pool,
      ),
    )
    assert_eq(model.peek(), "hini")
    ignore(
      sess.dispatch_event_only(
        @wire.HostEvent::ImeSetMarkedText(
          text="niha",
          sub_sel_start=4,
          sub_sel_len=0,
          rep_start=-1,
          rep_len=0,
        ),
        pool,
      ),
    )
    assert_eq(model.peek(), "hini")

    ignore(host.render_frame())
    assert_true(ed.view.state().has_marked_text())
    assert_eq(ed.view.state().display_text(), "hiniha")
    assert_eq(ed.view.state().pending_external_sync_version(), None)

    ignore(
      host.send_event(echo_guard_key_down(@wire.KEY_CODE_ESCAPE)).unwrap(),
    )
    assert_false(ed.view.state().has_marked_text())
    assert_eq(ed.view.state().committed_text(), "hi")
    assert_eq(ed.view.state().display_text(), "hi")
    assert_eq(model.peek(), "hi")
    assert_eq(changes.length(), changes_before)
    assert_true(ed.view.state().can_undo())

    ignore(
      host
      .send_event(echo_guard_char_down("z", modifiers=@wire.MODIFIER_META))
      .unwrap(),
    )
    assert_eq(ed.view.state().committed_text(), "")
    assert_eq(model.peek(), "")

    ed_ref.val = None
    model_ref.val = None
    ignore(host.close().unwrap())
    assert_true(host.diagnostics().is_all_strictly_clean())
  }

  // Case B: first step writes primary (unclamped) value ("ni" -> "hini"),
  //         second same-frame step before flush clamps to the same bound value ("nih" -> "hini").
  {
    let model_ref : Ref[@delta.Atom[String]?] = Ref(None)
    let ed_ref : Ref[@app.MountedTextEditor?] = Ref(None)
    let changes : Array[String] = []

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
          ..on_input(v => model.set(clamp_utf16_prefix(v, 4)))
          ..on_change(v => changes.push(v))
          .handle()
        ed_ref.val = Some(ed)
      },
    )

    let model = model_ref.val.unwrap()
    let ed = ed_ref.val.unwrap()
    let sess = host.app_session()
    let pool = host.text_pool()

    for ch in ["h", "i"] {
      ignore(host.send_event(echo_guard_char_down(ch)).unwrap())
    }
    assert_eq(ed.view.state().committed_text(), "hi")
    assert_true(ed.view.state().can_undo())
    let changes_before = changes.length()

    ignore(
      sess.dispatch_event_only(
        @wire.HostEvent::ImeSetMarkedText(
          text="ni",
          sub_sel_start=2,
          sub_sel_len=0,
          rep_start=-1,
          rep_len=0,
        ),
        pool,
      ),
    )
    assert_eq(model.peek(), "hini")
    ignore(
      sess.dispatch_event_only(
        @wire.HostEvent::ImeSetMarkedText(
          text="nih",
          sub_sel_start=3,
          sub_sel_len=0,
          rep_start=-1,
          rep_len=0,
        ),
        pool,
      ),
    )
    assert_eq(model.peek(), "hini")

    ignore(host.render_frame())
    assert_true(ed.view.state().has_marked_text())
    assert_eq(ed.view.state().display_text(), "hinih")
    assert_eq(ed.view.state().pending_external_sync_version(), None)

    ignore(
      host.send_event(echo_guard_key_down(@wire.KEY_CODE_ESCAPE)).unwrap(),
    )
    assert_false(ed.view.state().has_marked_text())
    assert_eq(ed.view.state().committed_text(), "hi")
    assert_eq(ed.view.state().display_text(), "hi")
    assert_eq(model.peek(), "hi")
    assert_eq(changes.length(), changes_before)
    assert_true(ed.view.state().can_undo())

    ed_ref.val = None
    model_ref.val = None
    ignore(host.close().unwrap())
    assert_true(host.diagnostics().is_all_strictly_clean())
  }
}

///|
test "REQ-03 (DEF-C1-01 negative): VSync coalesced same-frame external writes still enqueue pending_external_sync" {
  // Negative A: One-way controlled editor (on_input never writes model).
  // Between step 1 ("n" -> display "hellon") and step 2 ("ni" -> display "helloni")
  // in the same VSync frame, external code writes "hellon" (equal to step 1's after_display) ->
  // MUST enqueue pending_external_sync and take effect on Escape cancel.
  {
    let model_ref : Ref[@delta.Atom[String]?] = Ref(None)
    let rev_ref : Ref[@delta.Atom[Int32]?] = Ref(None)
    let ed_ref : Ref[@app.MountedTextEditor?] = Ref(None)

    let host = @app.VirtualHost::new(
      width=480.0,
      height=200.0,
      platform=@focus.PlatformKind::MacOS,
      ctx => {
        let model = ctx.atom("hello")
        let rev = ctx.atom(0)
        model_ref.val = Some(model)
        rev_ref.val = Some(rev)
        let ed = @app.text_editor(
            ctx,
            initial_text="",
            config=@editor.EditorConfig::new(single_line=true),
            focused=true,
          )
          ..bind_value(() => {
            ignore(rev.get())
            model.get()
          })
          ..on_input(_ => ())
          .handle()
        ed_ref.val = Some(ed)
      },
    )

    let model = model_ref.val.unwrap()
    let rev = rev_ref.val.unwrap()
    let ed = ed_ref.val.unwrap()
    let sess = host.app_session()
    let pool = host.text_pool()
    ed.view.set_caret(5)

    // Sub-case A1: external write equals step 1's after_display ("hellon").
    ignore(
      sess.dispatch_event_only(
        @wire.HostEvent::ImeSetMarkedText(
          text="n",
          sub_sel_start=1,
          sub_sel_len=0,
          rep_start=-1,
          rep_len=0,
        ),
        pool,
      ),
    )
    model.set("hellon")
    ignore(
      sess.dispatch_event_only(
        @wire.HostEvent::ImeSetMarkedText(
          text="ni",
          sub_sel_start=2,
          sub_sel_len=0,
          rep_start=-1,
          rep_len=0,
        ),
        pool,
      ),
    )
    ignore(host.render_frame())
    assert_true(ed.view.state().pending_external_sync_version() is Some(_))
    ignore(
      host.send_event(echo_guard_key_down(@wire.KEY_CODE_ESCAPE)).unwrap(),
    )
    assert_eq(ed.view.state().committed_text(), "hellon")

    // Sub-case A2: external auxiliary signal re-emits original bound value ("hellon")
    // during same-frame multi-step IME on one-way controlled editor.
    ed.view.set_caret(6)
    ignore(host.send_event(echo_guard_char_down("!")).unwrap())
    assert_eq(ed.view.state().committed_text(), "hellon!")
    assert_eq(model.peek(), "hellon")
    ignore(
      sess.dispatch_event_only(
        @wire.HostEvent::ImeSetMarkedText(
          text="a",
          sub_sel_start=1,
          sub_sel_len=0,
          rep_start=-1,
          rep_len=0,
        ),
        pool,
      ),
    )
    rev.set(1)
    ignore(
      sess.dispatch_event_only(
        @wire.HostEvent::ImeSetMarkedText(
          text="ab",
          sub_sel_start=2,
          sub_sel_len=0,
          rep_start=-1,
          rep_len=0,
        ),
        pool,
      ),
    )
    ignore(host.render_frame())
    assert_true(ed.view.state().pending_external_sync_version() is Some(_))
    ignore(
      host.send_event(echo_guard_key_down(@wire.KEY_CODE_ESCAPE)).unwrap(),
    )
    assert_eq(ed.view.state().committed_text(), "hellon")

    ed_ref.val = None
    model_ref.val = None
    rev_ref.val = None
    ignore(host.close().unwrap())
    assert_true(host.diagnostics().is_all_strictly_clean())
  }

  // Negative B: Same VSync frame where step 1 writes X ("hini"), external code overwrites
  // model to Y ("ext!" != X), and step 2 on_input leaves model at Y -> flush MUST enqueue Y!
  // Also verifies next-frame external re-emit of X after flush still enqueues pending_external_sync.
  {
    let model_ref : Ref[@delta.Atom[String]?] = Ref(None)
    let rev_ref : Ref[@delta.Atom[Int32]?] = Ref(None)
    let allow_write_ref : Ref[Bool] = Ref(true)
    let ed_ref : Ref[@app.MountedTextEditor?] = Ref(None)

    let host = @app.VirtualHost::new(
      width=480.0,
      height=200.0,
      platform=@focus.PlatformKind::MacOS,
      ctx => {
        let model = ctx.atom("hi")
        let rev = ctx.atom(0)
        model_ref.val = Some(model)
        rev_ref.val = Some(rev)
        let ed = @app.text_editor(
            ctx,
            initial_text="",
            config=@editor.EditorConfig::new(single_line=true),
            focused=true,
          )
          ..bind_value(() => {
            ignore(rev.get())
            model.get()
          })
          ..on_input(v => {
            if allow_write_ref.val {
              model.set(clamp_utf16_prefix(v, 4))
            }
          })
          .handle()
        ed_ref.val = Some(ed)
      },
    )

    let model = model_ref.val.unwrap()
    let rev = rev_ref.val.unwrap()
    let ed = ed_ref.val.unwrap()
    let sess = host.app_session()
    let pool = host.text_pool()
    ed.view.set_caret(2)

    // Step 1 writes X = "hini".
    allow_write_ref.val = true
    ignore(
      sess.dispatch_event_only(
        @wire.HostEvent::ImeSetMarkedText(
          text="nih",
          sub_sel_start=3,
          sub_sel_len=0,
          rep_start=-1,
          rep_len=0,
        ),
        pool,
      ),
    )
    assert_eq(model.peek(), "hini")

    // External code overwrites model to Y = "ext!" before step 2.
    model.set("ext!")
    allow_write_ref.val = false
    ignore(
      sess.dispatch_event_only(
        @wire.HostEvent::ImeSetMarkedText(
          text="niha",
          sub_sel_start=4,
          sub_sel_len=0,
          rep_start=-1,
          rep_len=0,
        ),
        pool,
      ),
    )
    assert_eq(model.peek(), "ext!")

    // Frame flush reads Y = "ext!" -> MUST NOT be swallowed; Escape lands on "ext!".
    ignore(host.render_frame())
    assert_true(ed.view.state().pending_external_sync_version() is Some(_))
    ignore(
      host.send_event(echo_guard_key_down(@wire.KEY_CODE_ESCAPE)).unwrap(),
    )
    assert_eq(ed.view.state().committed_text(), "ext!")

    // Next-frame check: Frame 1 writes derived "ext!", flush clears echo;
    // Frame 2 same-value clamp + external rev bump MUST NOT carry stale echo across frames.
    model.set("hi")
    ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
    ed.view.set_caret(2)
    allow_write_ref.val = true
    ignore(
      host
      .send_event(
        @wire.HostEvent::ImeSetMarkedText(
          text="nih",
          sub_sel_start=3,
          sub_sel_len=0,
          rep_start=-1,
          rep_len=0,
        ),
      )
      .unwrap(),
    )
    assert_eq(model.peek(), "hini")
    assert_eq(ed.view.state().pending_external_sync_version(), None)

    // Frame 2 (after Frame 1 flush cleared all echoes): same-value clamp + external rev signal.
    ignore(
      sess.dispatch_event_only(
        @wire.HostEvent::ImeSetMarkedText(
          text="niha",
          sub_sel_start=4,
          sub_sel_len=0,
          rep_start=-1,
          rep_len=0,
        ),
        pool,
      ),
    )
    rev.set(1)
    ignore(host.render_frame())
    assert_true(ed.view.state().pending_external_sync_version() is Some(_))
    ignore(
      host.send_event(echo_guard_key_down(@wire.KEY_CODE_ESCAPE)).unwrap(),
    )
    assert_eq(ed.view.state().committed_text(), "hini")

    ed_ref.val = None
    model_ref.val = None
    rev_ref.val = None
    ignore(host.close().unwrap())
    assert_true(host.diagnostics().is_all_strictly_clean())
  }
}
