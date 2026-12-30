///|
test "wb REQ-01: synchronous scheduler.flush() inside on_input filters IME echo and preserves committed text + Undo" {
  let model_ref : Ref[@delta.Atom[String]?] = Ref(None)
  let ed_ref : Ref[MountedTextEditor?] = Ref(None)
  let session_ref : Ref[AppSession?] = Ref(None)
  let changes : Array[String] = []

  let host = VirtualHost::new(
    width=480.0,
    height=200.0,
    platform=@focus.PlatformKind::MacOS,
    ctx => {
      let model = ctx.atom("")
      model_ref.val = Some(model)
      let ed = text_editor(
          ctx,
          initial_text="",
          config=@editor.EditorConfig::new(single_line=true),
          focused=true,
        )
        ..bind_value(() => model.get())
        ..on_input(v => {
          model.set(v)
          match session_ref.val {
            Some(sess) => sess.core.scheduler.flush()
            None => ()
          }
        })
        ..on_change(v => changes.push(v))
        .handle()
      ed_ref.val = Some(ed)
    },
  )

  session_ref.val = Some(host.app_session())
  let model = model_ref.val.unwrap()
  let ed = ed_ref.val.unwrap()

  // Seed "hello" via keyboard edits so Undo history exists.
  for ch in ["h", "e", "l", "l", "o"] {
    let cu = ch.code_unit_at(0).to_int()
    ignore(
      host
      .send_event(
        @wire.HostEvent::KeyEvent(
          key_kind=@wire.KEY_KIND_DOWN,
          key_code_tag=@wire.KEY_CODE_CHAR,
          key_arg=cu,
          modifiers=0,
          text=ch,
        ),
      )
      .unwrap(),
    )
  }
  assert_eq(ed.view.state().committed_text(), "hello")
  assert_eq(model.peek(), "hello")
  let changes_before = changes.length()

  // Active IME composition where on_input synchronously flushes scheduler BEFORE returning!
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
  assert_eq(model.peek(), "helloni")
  assert_eq(ed.view.state().pending_external_sync_version(), None)

  // Cancel composition via Escape: committed text & model revert to "hello", 0 on_change, Undo intact.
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
  assert_false(ed.view.state().has_marked_text())
  assert_eq(ed.view.state().committed_text(), "hello")
  assert_eq(model.peek(), "hello")
  assert_eq(changes.length(), changes_before)
  assert_true(ed.view.state().can_undo())

  session_ref.val = None
  ed_ref.val = None
  model_ref.val = None
  ignore(host.close().unwrap())
  assert_true(host.diagnostics().is_all_strictly_clean())
}

///|
test "wb REQ-01: last_ime_on_input_echo clears across unmarkText, sync_editor_internal_text_changes, rebind, and scope/session disposal" {
  let model_ref : Ref[@delta.Atom[String]?] = Ref(None)
  let show_dyn_ref : Ref[@delta.Atom[Bool]?] = Ref(None)
  let ed_ref : Ref[MountedTextEditor?] = Ref(None)
  let dyn_ed_ref : Ref[MountedTextEditor?] = Ref(None)
  let session_ref : Ref[AppSession?] = Ref(None)

  let host = VirtualHost::new(
    width=480.0,
    height=200.0,
    platform=@focus.PlatformKind::MacOS,
    ctx => {
      let model = ctx.atom("hello")
      let show_dyn = ctx.atom(true)
      model_ref.val = Some(model)
      show_dyn_ref.val = Some(show_dyn)
      let ed = text_editor(
          ctx,
          initial_text="",
          config=@editor.EditorConfig::new(single_line=true),
          focused=true,
        )
        ..bind_value(() => model.get())
        ..on_input(v => {
          model.set(v)
          match session_ref.val {
            Some(sess) => sess.core.scheduler.flush()
            None => ()
          }
        })
        .handle()
      ed_ref.val = Some(ed)

      ctx.mount_dynamic(() => show_dyn.get(), dyn_ctx => {
        let dyn_model = dyn_ctx.atom("dyn")
        let dyn_ed = text_editor(
            dyn_ctx,
            initial_text="",
            config=@editor.EditorConfig::new(single_line=true),
            focused=false,
          )
          ..bind_value(() => dyn_model.get())
          ..on_input(v => dyn_model.set(v))
          .handle()
        dyn_ed_ref.val = Some(dyn_ed)
      })
    },
  )

  let sess = host.app_session()
  session_ref.val = Some(sess)
  let ed = ed_ref.val.unwrap()
  let dyn_ed = dyn_ed_ref.val.unwrap()
  let reg = sess.core.find_editor(ed.editor_id).unwrap()
  let dyn_reg = sess.core.find_editor(dyn_ed.editor_id).unwrap()

  // 1. unmarkText identical ASCII confirm clears last_ime_on_input_echo even when display_changed == false.
  ed.view.set_caret(5)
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
  assert_true(reg.last_ime_on_input_echo.val is Some(_))
  ignore(host.send_event(@wire.HostEvent::ImeUnmarkText).unwrap())
  assert_eq(reg.last_ime_on_input_echo.val, None)

  // 2. Replace-selection identical unmarkText (committed_changed == false && display_changed == false) clears echo.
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
  // Force a stale echo entry to prove the unconditional !has_marked_text() clear runs before early return.
  reg.last_ime_on_input_echo.val = Some(
    (ed.view.state().edit_version(), "helloabc"),
  )
  ignore(host.send_event(@wire.HostEvent::ImeUnmarkText).unwrap())
  assert_eq(reg.last_ime_on_input_echo.val, None)

  // 3. sync_editor_internal_text_changes path:
  //    (a) records echo BEFORE on_input (even with sync flush) when d_changed && has_marked_text();
  //    (b) clears echo when composition exits via blur/cancel or pointer commit.
  ed.view.set_caret(8)
  ed.view.set_marked_text("xy", 2, 2)
  reg.seen_view_display_seq = reg.seen_view_display_seq - 1L
  sess.core.sync_editor_internal_text_changes(ed.editor_id)
  assert_eq(
    reg.last_ime_on_input_echo.val,
    Some((ed.view.state().edit_version(), "helloabcxy")),
  )
  assert_eq(ed.view.state().pending_external_sync_version(), None)
  ignore(ed.view.cancel_composition())
  sess.core.sync_editor_internal_text_changes(ed.editor_id)
  assert_eq(reg.last_ime_on_input_echo.val, None)

  // 4. Dynamic child scope cleanup clears echo ref, and session close clears root echo ref.
  ignore(sess.focus_manager().focus(dyn_ed.focus_id))
  dyn_ed.view.set_caret(3)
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
  assert_true(dyn_reg.last_ime_on_input_echo.val is Some(_))
  show_dyn_ref.val.unwrap().set(false)
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  assert_eq(dyn_reg.last_ime_on_input_echo.val, None)

  ignore(sess.focus_manager().focus(ed.focus_id))
  ed.view.set_caret(8)
  ignore(
    host
    .send_event(
      @wire.HostEvent::ImeSetMarkedText(
        text="q",
        sub_sel_start=1,
        sub_sel_len=0,
        rep_start=-1,
        rep_len=0,
      ),
    )
    .unwrap(),
  )
  assert_true(reg.last_ime_on_input_echo.val is Some(_))

  session_ref.val = None
  ed_ref.val = None
  dyn_ed_ref.val = None
  model_ref.val = None
  show_dyn_ref.val = None
  ignore(host.close().unwrap())
  assert_eq(reg.last_ime_on_input_echo.val, None)
  assert_true(host.diagnostics().is_all_strictly_clean())
}
