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
fn assert_no_echo(actual : ImeOnInputEcho?) -> Unit raise {
  assert_true(actual is None)
}

///|
fn assert_echo(
  actual : ImeOnInputEcho?,
  expected_ver : Int64,
  expected_primary : String,
  expected_derived : String?,
) -> Unit raise {
  match actual {
    Some(e) => {
      assert_eq(e.edit_version, expected_ver)
      assert_eq(e.primary, expected_primary)
      assert_eq(e.derived, expected_derived)
    }
    None => fail("expected Some(ImeOnInputEcho), got None")
  }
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
  let pool = host.text_pool()

  // 1. unmarkText identical ASCII confirm clears last_ime_on_input_echo even when display_changed == false.
  //    Also verify pre-flush recording vs post-flush clearing on dyn_ed (without sync flush inside on_input).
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
  // Sync flush inside ed.on_input + render_frame_wire flush_scheduler both leave echo cleared.
  assert_no_echo(reg.last_ime_on_input_echo.val)
  ignore(host.send_event(@wire.HostEvent::ImeUnmarkText).unwrap())
  assert_no_echo(reg.last_ime_on_input_echo.val)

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
  reg.last_ime_on_input_echo.val = Some({
    edit_version: ed.view.state().edit_version(),
    primary: "helloabc",
    derived: None,
    written_bound: None,
  })
  ignore(sess.dispatch_event_only(@wire.HostEvent::ImeUnmarkText, pool))
  assert_no_echo(reg.last_ime_on_input_echo.val)
  ignore(host.render_frame())

  // 3. sync_editor_internal_text_changes path:
  //    (a) with sync flush inside on_input, echo is recorded before on_input, consumed by autorun,
  //        leaving pending_external_sync == None and echo == None;
  //    (b) without sync flush (dyn_ed), echo is populated before flush and cleared on cancel / flush_scheduler.
  ed.view.set_caret(8)
  ed.view.set_marked_text("xy", 2, 2)
  reg.seen_view_display_seq = reg.seen_view_display_seq - 1L
  sess.core.sync_editor_internal_text_changes(ed.editor_id)
  assert_no_echo(reg.last_ime_on_input_echo.val)
  assert_eq(ed.view.state().pending_external_sync_version(), None)
  ignore(ed.view.cancel_composition())
  sess.core.sync_editor_internal_text_changes(ed.editor_id)
  assert_no_echo(reg.last_ime_on_input_echo.val)

  dyn_ed.view.set_caret(3)
  dyn_ed.view.set_marked_text("ab", 2, 2)
  dyn_reg.seen_view_display_seq = dyn_reg.seen_view_display_seq - 1L
  sess.core.sync_editor_internal_text_changes(dyn_ed.editor_id)
  assert_echo(
    dyn_reg.last_ime_on_input_echo.val,
    dyn_ed.view.state().edit_version(),
    "dynab",
    None,
  )
  ignore(dyn_ed.view.cancel_composition())
  sess.core.sync_editor_internal_text_changes(dyn_ed.editor_id)
  assert_no_echo(dyn_reg.last_ime_on_input_echo.val)

  // 4. Pre-flush vs post-flush dual assertion + dynamic child scope cleanup + session close cleanup.
  ignore(sess.focus_manager().focus(dyn_ed.focus_id))
  dyn_ed.view.set_caret(3)
  ignore(
    sess.dispatch_event_only(
      @wire.HostEvent::ImeSetMarkedText(
        text="z",
        sub_sel_start=1,
        sub_sel_len=0,
        rep_start=-1,
        rep_len=0,
      ),
      pool,
    ),
  )
  // Before flush: echo is present for the current edit_version.
  assert_echo(
    dyn_reg.last_ime_on_input_echo.val,
    dyn_ed.view.state().edit_version(),
    "dynz",
    None,
  )
  // After render_frame (flush_scheduler): echo is immediately consumed and cleared.
  ignore(host.render_frame())
  assert_no_echo(dyn_reg.last_ime_on_input_echo.val)

  // Unmount dynamic child while an unflushed echo is pending -> scope cleanup clears echo ref.
  ignore(
    sess.dispatch_event_only(
      @wire.HostEvent::ImeSetMarkedText(
        text="zk",
        sub_sel_start=2,
        sub_sel_len=0,
        rep_start=-1,
        rep_len=0,
      ),
      pool,
    ),
  )
  assert_true(dyn_reg.last_ime_on_input_echo.val is Some(_))
  show_dyn_ref.val.unwrap().set(false)
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  assert_no_echo(dyn_reg.last_ime_on_input_echo.val)

  // Session close clears any pending echo ref on root editor.
  ignore(sess.focus_manager().focus(ed.focus_id))
  reg.last_ime_on_input_echo.val = Some({
    edit_version: ed.view.state().edit_version(),
    primary: "pending",
    derived: Some("pend"),
    written_bound: Some("pend"),
  })
  assert_true(reg.last_ime_on_input_echo.val is Some(_))

  session_ref.val = None
  ed_ref.val = None
  dyn_ed_ref.val = None
  model_ref.val = None
  show_dyn_ref.val = None
  ignore(host.close().unwrap())
  assert_no_echo(reg.last_ime_on_input_echo.val)
  assert_true(host.diagnostics().is_all_strictly_clean())
}

///|
test "wb REQ-03: derived echo is populated before flush only when post_bound != pre_bound and cleared immediately on flush" {
  let model_ref : Ref[@delta.Atom[String]?] = Ref(None)
  let ed_ref : Ref[MountedTextEditor?] = Ref(None)

  let host = VirtualHost::new(
    width=480.0,
    height=200.0,
    platform=@focus.PlatformKind::MacOS,
    ctx => {
      let model = ctx.atom("hi")
      model_ref.val = Some(model)
      let ed = text_editor(
          ctx,
          initial_text="",
          config=@editor.EditorConfig::new(single_line=true),
          focused=true,
        )
        ..bind_value(() => model.get())
        ..on_input(v => {
          let clamped = if v.length() <= 4 {
            v
          } else {
            v.clamped_view(start=0, end=4).to_owned()
          }
          model.set(clamped)
        })
        .handle()
      ed_ref.val = Some(ed)
    },
  )

  let sess = host.app_session()
  let ed = ed_ref.val.unwrap()
  let reg = sess.core.find_editor(ed.editor_id).unwrap()
  let pool = host.text_pool()
  ed.view.set_caret(2)

  // Step 1: pre-flush captures both primary ("hinih") and derived ("hini").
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
  assert_echo(
    reg.last_ime_on_input_echo.val,
    ed.view.state().edit_version(),
    "hinih",
    Some("hini"),
  )

  // Step 2: flush consumes echo and leaves pending_external_sync == None.
  ignore(host.render_frame())
  assert_no_echo(reg.last_ime_on_input_echo.val)
  assert_eq(ed.view.state().pending_external_sync_version(), None)

  // Step 3: Next frame (after flush cleared echo) IME update whose clamped value equals
  //         pre_bound ("hini" -> "hini") must NOT record derived (post_bound == pre_bound).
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
  assert_echo(
    reg.last_ime_on_input_echo.val,
    ed.view.state().edit_version(),
    "hiniha",
    None,
  )
  ignore(host.render_frame())
  assert_no_echo(reg.last_ime_on_input_echo.val)
  assert_eq(ed.view.state().pending_external_sync_version(), None)

  // Step 4 (DEF-C1-01): Same un-flushed VSync frame multi-step carries written_bound
  //         from step 1 ("zh" -> "hizh") into step 2 ("zho" -> "hizh") as derived,
  //         and clears immediately on flush.
  ignore(
    sess.dispatch_event_only(
      @wire.HostEvent::ImeSetMarkedText(
        text="zh",
        sub_sel_start=2,
        sub_sel_len=0,
        rep_start=-1,
        rep_len=0,
      ),
      pool,
    ),
  )
  assert_echo(
    reg.last_ime_on_input_echo.val,
    ed.view.state().edit_version(),
    "hizh",
    None,
  )
  ignore(
    sess.dispatch_event_only(
      @wire.HostEvent::ImeSetMarkedText(
        text="zho",
        sub_sel_start=3,
        sub_sel_len=0,
        rep_start=-1,
        rep_len=0,
      ),
      pool,
    ),
  )
  assert_echo(
    reg.last_ime_on_input_echo.val,
    ed.view.state().edit_version(),
    "hizho",
    Some("hizh"),
  )
  ignore(host.render_frame())
  assert_no_echo(reg.last_ime_on_input_echo.val)
  assert_eq(ed.view.state().pending_external_sync_version(), None)

  ed_ref.val = None
  model_ref.val = None
  ignore(host.close().unwrap())
  assert_true(host.diagnostics().is_all_strictly_clean())
}
