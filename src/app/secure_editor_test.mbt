///|
fn sec_key_down(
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
fn sec_char_down(ch : String, modifiers~ : Int32 = 0) -> @wire.HostEvent {
  let code_unit = if ch.length() > 0 { ch.code_unit_at(0).to_int() } else { 0 }
  sec_key_down(@wire.KEY_CODE_CHAR, arg=code_unit, modifiers~, text=ch)
}

///|
fn sec_repeat_bullet(n : Int32) -> String {
  let buf = StringBuilder(capacity=n)
  for _i = 0; _i < n; _i = _i + 1 {
    buf.write_char('\u{2022}')
  }
  buf.to_string()
}

///|
test "M-02.1 VirtualHost secure text_editor: zero plaintext in drawn texts/a11y/wire/IME/clipboard, bind_secure single-frame refresh, and strict teardown" {
  let show_secret_ref : Ref[@delta.Atom[Bool]?] = Ref(None)
  let alt_secure_ref : Ref[@delta.Atom[Bool]?] = Ref(None)
  let editor_ref : Ref[@app.MountedTextEditor?] = Ref(None)
  let changes : Array[String] = []
  let inputs : Array[String] = []

  let host = @app.VirtualHost::new(
    width=480.0,
    height=240.0,
    platform=@focus.PlatformKind::MacOS,
    ctx => {
      let show_secret = ctx.atom(false)
      let alt_secure = ctx.atom(true)
      show_secret_ref.val = Some(show_secret)
      alt_secure_ref.val = Some(alt_secure)
      let ed = @app.text_editor(
          ctx,
          initial_text="sk-live 1234-abcd",
          config=@editor.EditorConfig::secure(),
          style=@editor.EditorViewStyle::new(
            box_style=@layout.flex_column().with_size(
              @layout.px(320.0),
              @layout.px(36.0),
            ),
          ),
          focused=true,
          a11y_name="API Key",
          a11y_id="auth.api_key",
        )
        ..bind_secure(() => !show_secret.get())
        ..on_change(v => changes.push(v))
        ..on_input(v => inputs.push(v))
        .handle()
      editor_ref.val = Some(ed)
    },
  )
  host.set_clipboard_text("sentinel-clip")

  // Frame 0 was rendered during VirtualHost::new(...) in secure mode.
  let ed = editor_ref.val.unwrap()
  let initial_secret = "sk-live 1234-abcd"
  let initial_masked = sec_repeat_bullet(initial_secret.length())

  // Business APIs always return real plaintext.
  assert_eq(ed.view.committed_text(), initial_secret)
  assert_eq(ed.view.display_text(), initial_secret)
  assert_eq(ed.view.rendered_display_text(), initial_masked)
  assert_true(ed.view.is_secure())

  // Drawn texts in SceneGraph / ShapedTextPool must contain ONLY masked bullets, zero plaintext.
  let drawn0 = host.last_drawn_texts()
  assert_true(drawn0.contains(initial_masked))
  for s in drawn0 {
    assert_false(s.contains("sk-live"))
    assert_false(s.contains("1234"))
    assert_false(s.contains("abcd"))
  }

  // A11y snapshot & PRMA wire packet must carry masked value and A11Y_STATE_SECURE = 128, zero plaintext.
  let snap0 = host.a11y_tree().published_snapshot(ed.a11y_id).unwrap()
  assert_eq(snap0.value, initial_masked)
  assert_true(snap0.is_secure())
  assert_eq(snap0.state_flags & @a11y.A11Y_STATE_SECURE, 128)
  let wire0 = @wire.decode_a11y_update(host.last_a11y_update_wire().unwrap()).unwrap()
  let mut found_wire_node = false
  for rec in wire0.upserts {
    assert_false(rec.value.contains("sk-live"))
    assert_false(rec.value.contains("1234"))
    assert_false(rec.value.contains("abcd"))
    if rec.node_id == ed.a11y_id.raw() {
      found_wire_node = true
      assert_eq(rec.value, initial_masked)
      assert_eq(rec.state_flags & @wire.A11Y_STATE_SECURE, 128)
    }
  }
  assert_true(found_wire_node)

  // Cmd+A, Cmd+C, Cmd+X must NOT leak plaintext into clipboard or mutate buffer.
  let meta = @wire.MODIFIER_META
  ignore(host.send_event(sec_char_down("a", modifiers=meta)).unwrap())
  ignore(host.send_event(sec_char_down("c", modifiers=meta)).unwrap())
  assert_eq(host.clipboard_text(), "sentinel-clip")
  ignore(host.send_event(sec_char_down("x", modifiers=meta)).unwrap())
  assert_eq(host.clipboard_text(), "sentinel-clip")
  assert_eq(ed.view.committed_text(), initial_secret)
  assert_eq(changes.length(), 0)

  // Cmd+V pastes into secure editor, firing on_change/on_input with plaintext while a11y & drawn text stay masked.
  ignore(host.send_event(sec_char_down("v", modifiers=meta)).unwrap())
  assert_eq(ed.view.committed_text(), "sentinel-clip")
  assert_eq(changes, ["sentinel-clip"])
  assert_eq(inputs, ["sentinel-clip"])
  let snap_after_paste = host
    .a11y_tree()
    .published_snapshot(ed.a11y_id)
    .unwrap()
  assert_eq(snap_after_paste.value, sec_repeat_bullet(13))
  assert_true(snap_after_paste.is_secure())
  for s in host.last_drawn_texts() {
    assert_false(s.contains("sentinel-clip"))
  }

  // Backspace and Delete work normally in secure mode.
  ignore(host.send_event(sec_key_down(@wire.KEY_CODE_BACKSPACE)).unwrap())
  assert_eq(ed.view.committed_text(), "sentinel-cli")
  ed.view.set_caret(0)
  ignore(host.send_event(sec_key_down(@wire.KEY_CODE_DELETE)).unwrap())
  assert_eq(ed.view.committed_text(), "entinel-cli")

  // A11yAction::SetValue writes real text, callbacks receive plaintext, a11y reads back masked bullets.
  ignore(
    host.send_a11y_action(ed.a11y_id, @a11y.A11yAction::SetValue("A😀secret")).unwrap(),
  )
  assert_eq(ed.view.committed_text(), "A😀secret")
  assert_eq(changes[changes.length() - 1], "A😀secret")
  let snap_setval = host.a11y_tree().published_snapshot(ed.a11y_id).unwrap()
  assert_eq(snap_setval.value, sec_repeat_bullet(9))
  assert_true(snap_setval.is_secure())

  // IME composition + query_ime_substring returns masked substring with exact cluster-snapped UTF-16 range.
  ed.view.set_caret(3) // right after "A😀"
  ed.view.set_marked_text("ni", 0, 2)
  assert_eq(ed.view.display_text(), "A😀nisecret")
  // Query starting at mid-surrogate offset 2, len 2 -> snaps to [1, 4) = "😀n" (3 UTF-16 units) -> "•••".
  assert_eq(host.query_ime_substring(2, 2), Some(("•••", 1, 3)))
  assert_eq(
    host.query_ime_substring(0, 11),
    Some((sec_repeat_bullet(11), 0, 11)),
  )
  ignore(ed.view.cancel_composition())
  ignore(host.render_frame().unwrap())

  // Toggle "reveal eye button" via signal -> single frame updates layout, rendered text, AND a11y!
  show_secret_ref.val.unwrap().set(true)
  ignore(host.render_frame().unwrap())
  assert_true(host.last_stats().layout_patches > 0)
  assert_false(ed.view.is_secure())
  assert_eq(ed.view.rendered_display_text(), "A😀secret")
  assert_true(host.last_drawn_texts().contains("A😀secret"))
  let snap_revealed = host.a11y_tree().published_snapshot(ed.a11y_id).unwrap()
  assert_eq(snap_revealed.value, "A😀secret")
  assert_false(snap_revealed.is_secure())
  assert_eq(host.query_ime_substring(0, 9), Some(("A😀secret", 0, 9)))

  // Toggle back to masked -> single frame re-masks layout, drawn text, AND a11y!
  show_secret_ref.val.unwrap().set(false)
  ignore(host.render_frame().unwrap())
  assert_true(host.last_stats().layout_patches > 0)
  assert_true(ed.view.is_secure())
  for s in host.last_drawn_texts() {
    assert_false(s.contains("A😀secret"))
  }
  let snap_remasked = host.a11y_tree().published_snapshot(ed.a11y_id).unwrap()
  assert_eq(snap_remasked.value, sec_repeat_bullet(9))
  assert_true(snap_remasked.is_secure())

  // Re-binding bind_secure disposes previous effect cleanly; old signal no longer toggles editor.
  let alt_sig = alt_secure_ref.val.unwrap()
  ed.bind_secure(() => alt_sig.get())
  ignore(host.render_frame().unwrap())
  assert_true(ed.view.is_secure())
  show_secret_ref.val.unwrap().set(true)
  ignore(host.render_frame().unwrap())
  assert_true(ed.view.is_secure())
  alt_sig.set(false)
  ignore(host.render_frame().unwrap())
  assert_false(ed.view.is_secure())

  // Synchronous MountedTextEditor::secure(true) works and updates a11y on next frame.
  ed.secure(true)
  ignore(host.render_frame().unwrap())
  assert_true(ed.view.is_secure())
  assert_true(
    host.a11y_tree().published_snapshot(ed.a11y_id).unwrap().is_secure(),
  )

  // Strict teardown: zero leaks across runtime, layout, scene, a11y, and registered hooks.
  ignore(host.close().unwrap())
  let diag = host.diagnostics()
  assert_true(diag.is_all_strictly_clean())
  assert_eq(diag.session.registered_hooks, 0)
}

///|
test "M-02.1 VirtualHost multi-line secure editor preserves newlines in a11y, drawn texts, and query_ime_substring" {
  let editor_ref : Ref[@app.MountedTextEditor?] = Ref(None)
  let host = @app.VirtualHost::new(
    width=400.0,
    height=240.0,
    platform=@focus.PlatformKind::Windows,
    ctx => {
      let ed = @app.text_editor(
          ctx,
          initial_text="line1-pw\nline2 pw",
          config=@editor.EditorConfig::secure(single_line=false),
          focused=true,
          a11y_name="Secret Key Block",
        )
        .handle()
      editor_ref.val = Some(ed)
    },
  )
  let ed = editor_ref.val.unwrap()
  let expected = sec_repeat_bullet(8) + "\n" + sec_repeat_bullet(8)
  assert_eq(ed.view.rendered_display_text(), expected)
  assert_true(host.last_drawn_texts().contains(expected))
  let snap = host.a11y_tree().published_snapshot(ed.a11y_id).unwrap()
  assert_eq(snap.value, expected)
  assert_true(snap.is_secure())
  assert_eq(host.query_ime_substring(6, 5), Some(("••\n••", 6, 5)))

  ignore(host.close().unwrap())
  assert_true(host.diagnostics().is_all_strictly_clean())
}
