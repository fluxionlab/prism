///|
test "M-01 REQ-01: root(ctx) reads pre-allocated WindowHandle and spawn_token on line 1 across multi-window reuse" {
  let seen_handles : Array[@wire.WindowHandle] = []
  let seen_tokens : Array[UInt64] = []

  let app = @app.DesktopApp::new(platform=@focus.PlatformKind::MacOS)
  app.register_custom_root(ctx => {
    let h = ctx.window_handle()
    let tok = ctx.spawn_token()
    seen_handles.push(h)
    seen_tokens.push(tok)
    @app.box(ctx)
    ..style(
      @layout.flex_column()
      .with_size(
        @layout.px(ctx.viewport_width()),
        @layout.px(ctx.viewport_height()),
      ),
    )
    ..children(body => {
      @app.static_text(
        body,
        "H=" + h.to_u64().to_string() + " T=" + tok.to_string(),
      ).mount()
    })
    .mount()
  })

  // Window 1: default spawn_token (0UL) -> (id=1, gen=1)
  let h1 = app
    .open_custom(
      config=@app.WindowConfig::new(width=320.0, height=200.0),
    )
    .unwrap()
  assert_true(h1.is_valid())
  assert_eq(h1.window_id, 1)
  assert_eq(h1.host_generation, 1)
  assert_eq(seen_handles.length(), 1)
  assert_eq(seen_handles[0], h1)
  assert_eq(seen_tokens[0], 0UL)
  assert_eq(app.window_spawn_token(h1), Ok(0UL))

  // Window 2: explicit non-zero spawn_token -> (id=2, gen=1)
  let tok2 = 0x1122334455667788UL
  let h2 = app
    .open_custom(
      config=@app.WindowConfig::new(width=320.0, height=200.0),
      spawn_token=tok2,
    )
    .unwrap()
  assert_eq(h2.window_id, 2)
  assert_eq(h2.host_generation, 1)
  assert_eq(seen_handles[1], h2)
  assert_eq(seen_tokens[1], tok2)
  assert_eq(app.window_spawn_token(h2), Ok(tok2))

  // Close Window 1 and reuse slot 1 -> generation must bump to 2 (zero ABA)
  ignore(app.close_window(h1).unwrap())
  assert_eq(app.window_spawn_token(h1), Err(@app.WindowError::StaleWindowHandle))

  let tok3 = 0xCAFEBABE98765432UL
  let h3 = app
    .open_custom(
      config=@app.WindowConfig::new(width=320.0, height=200.0),
      spawn_token=tok3,
    )
    .unwrap()
  assert_eq(h3.window_id, 1)
  assert_eq(h3.host_generation, 2)
  assert_true(h3 != h1)
  assert_eq(seen_handles[2], h3)
  assert_eq(seen_tokens[2], tok3)
  assert_eq(app.window_spawn_token(h3), Ok(tok3))

  // Close Window 3 and reuse slot 1 again -> generation bumps to 3
  ignore(app.close_window(h3).unwrap())
  let tok4 = 0x0102030405060708UL
  let h4 = app
    .open_window(
      ctx => {
        seen_handles.push(ctx.window_handle())
        seen_tokens.push(ctx.spawn_token())
      },
      config=@app.WindowConfig::new(width=320.0, height=200.0),
      spawn_token=tok4,
    )
    .unwrap()
  assert_eq(h4.window_id, 1)
  assert_eq(h4.host_generation, 3)
  assert_eq(seen_handles[3], h4)
  assert_eq(seen_tokens[3], tok4)

  // Clean up all windows and verify strict runtime cleanliness
  ignore(app.close_window(h2).unwrap())
  ignore(app.close_window(h4).unwrap())
  app.clear_roots()
  assert_eq(app.active_window_count(), 0)
  assert_true(app.is_runtime_clean())
}

///|
test "M-01 REQ-01: standalone VirtualHost defaults and request_open_window(spawn_token) / request_raise_window" {
  let captured_h : Ref[@wire.WindowHandle?] = Ref(None)
  let captured_tok : Ref[UInt64] = Ref(999UL)
  let invalid_raise_res : Ref[Bool] = Ref(true)
  let valid_raise_res : Ref[Bool] = Ref(false)

  let host = @app.VirtualHost::new(
    ctx => {
      captured_h.val = Some(ctx.window_handle())
      captured_tok.val = ctx.spawn_token()
      ignore(
        ctx.request_open_window(
          app_kind=@app.APP_KIND_CUSTOM,
          width=500.0,
          height=400.0,
          title="TokenChild",
          flags=5,
          spawn_token=0xDEADBEEFCAFEBABEUL,
        ),
      )
      invalid_raise_res.val = ctx.request_raise_window(
        @wire.WindowHandle::new(window_id=0, host_generation=0),
      )
      valid_raise_res.val = ctx.request_raise_window(
        @wire.WindowHandle::new(window_id=7, host_generation=3),
      )
    },
    width=300.0,
    height=200.0,
  )

  let expected_default = @wire.WindowHandle::new(window_id=1, host_generation=1)
  assert_eq(captured_h.val, Some(expected_default))
  assert_eq(captured_tok.val, 0UL)
  assert_false(invalid_raise_res.val)
  assert_true(valid_raise_res.val)
  assert_eq(host.window_handle(), expected_default)
  assert_eq(host.spawn_token(), 0UL)

  let reqs = host.drain_lifecycle_requests()
  assert_eq(reqs.length(), 2)
  assert_eq(
    reqs[0],
    @app.WindowLifecycleRequest::OpenWindow(
      app_kind=@app.APP_KIND_CUSTOM,
      width=500.0,
      height=400.0,
      title="TokenChild",
      flags=5,
      spawn_token=0xDEADBEEFCAFEBABEUL,
    ),
  )
  assert_eq(
    reqs[1],
    @app.WindowLifecycleRequest::RaiseWindow(
      target=@wire.WindowHandle::new(window_id=7, host_generation=3),
    ),
  )

  // Host-level request_raise_window works while live and rejects after close
  assert_true(host.request_raise_window(expected_default))
  assert_eq(host.drain_lifecycle_requests().length(), 1)

  ignore(host.close().unwrap())
  assert_false(host.request_raise_window(expected_default))
  assert_true(host.diagnostics().is_all_strictly_clean())
}

///|
test "M-01 REQ-02: AppSession readonly editor and focused_editor_can_redo state helpers" {
  let ro_fid : Ref[@focus.FocusId] = Ref(@focus.FocusId::none())
  let ed_fid : Ref[@focus.FocusId] = Ref(@focus.FocusId::none())

  let host = @app.VirtualHost::new(
    ctx => {
      @app.box(ctx)
      ..style(
        @layout.flex_column()
        .with_size(
          @layout.px(ctx.viewport_width()),
          @layout.px(ctx.viewport_height()),
        )
        .with_padding(@layout.edges_uniform(8.0))
        .with_row_gap(@layout.lp_px(8.0)),
      )
      ..children(body => {
        let ro = @app.text_editor(
            body,
            initial_text="ReadOnly Text",
            config=@editor.EditorConfig::read_only(single_line=true),
            style=@editor.EditorViewStyle::new(
              box_style=@layout.flex_column().with_size(
                @layout.px(240.0),
                @layout.px(32.0),
              ),
            ),
            focus_key="ro",
          )
          .handle()
        ro_fid.val = ro.focus_id

        let ed = @app.text_editor(
            body,
            initial_text="Hello",
            config=@editor.EditorConfig::new(single_line=true),
            style=@editor.EditorViewStyle::new(
              box_style=@layout.flex_column().with_size(
                @layout.px(240.0),
                @layout.px(32.0),
              ),
            ),
            focus_key="ed",
          )
          .handle()
        ed_fid.val = ed.focus_id
      })
      .mount()
    },
    width=320.0,
    height=200.0,
    platform=@focus.PlatformKind::MacOS,
  )

  // Unfocused baseline
  assert_false(host.has_focused_text_editor())
  assert_false(host.has_focused_editable_text_editor())
  assert_false(host.has_focused_readonly_text_editor())
  assert_false(host.focused_editor_can_redo())

  // Focus read-only editor
  assert_true(host.app_session().focus_manager().focus(ro_fid.val))
  assert_true(host.has_focused_text_editor())
  assert_false(host.has_focused_editable_text_editor())
  assert_true(host.has_focused_readonly_text_editor())
  assert_false(host.focused_editor_can_redo())
  let ro_istate = host.query_interaction_state()
  assert_false(ro_istate.has_focused_editor)

  // Focus editable editor (no undo yet -> can_redo == false)
  assert_true(host.app_session().focus_manager().focus(ed_fid.val))
  assert_true(host.has_focused_text_editor())
  assert_true(host.has_focused_editable_text_editor())
  assert_false(host.has_focused_readonly_text_editor())
  assert_false(host.focused_editor_can_redo())
  assert_true(host.query_interaction_state().has_focused_editor)

  // Insert text + Undo -> can_redo becomes true
  ignore(
    host
    .send_event(
      @wire.HostEvent::ImeInsertText(text="!", rep_start=-1, rep_len=0),
    )
    .unwrap(),
  )
  assert_false(host.focused_editor_can_redo())
  ignore(
    host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_CHAR,
        key_arg=122,
        modifiers=@wire.MODIFIER_META,
        text="z",
      ),
    )
    .unwrap(),
  )
  assert_true(host.focused_editor_can_redo())

  // Redo via Cmd+Y -> can_redo becomes false again
  ignore(
    host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_CHAR,
        key_arg=121,
        modifiers=@wire.MODIFIER_META,
        text="y",
      ),
    )
    .unwrap(),
  )
  assert_false(host.focused_editor_can_redo())

  ignore(host.close().unwrap())
  assert_true(host.diagnostics().is_all_strictly_clean())
}
