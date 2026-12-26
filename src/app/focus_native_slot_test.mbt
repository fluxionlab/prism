///|
/// M-03 REQ-04 / D-04: Isomorphic unit tests for `ViewCtx::request_focus_native_slot`
/// (and `AppSession`/`VirtualHost`/`DesktopRuntime`/`MultiWindowVirtualHost`/`DesktopApp`
/// wrappers), verifying live+visible validation, full internal focus & IME teardown,
/// and non-destructive rejection of invalid/unregistered/hidden/unmounted slots.
test "M-03 REQ-04: ViewCtx::request_focus_native_slot clears internal focus and rejects invalid/hidden/unmounted slots" {
  let slot1_vis_ref : Ref[@delta.Atom[Bool]?] = Ref(None)
  let ancestor_vis_ref : Ref[@delta.Atom[Bool]?] = Ref(None)
  let dyn_mounted_ref : Ref[@delta.Atom[Bool]?] = Ref(None)
  let ed_fid_ref : Ref[@focus.FocusId] = Ref(@focus.FocusId::none())
  let ro_fid_ref : Ref[@focus.FocusId] = Ref(@focus.FocusId::none())
  let btn_fid_ref : Ref[@focus.FocusId] = Ref(@focus.FocusId::none())
  let last_call_ok = Ref(false)

  let root = (ctx : @app.ViewCtx) => {
    let slot1_vis = ctx.atom(true)
    let anc_vis = ctx.atom(true)
    let dyn_mounted = ctx.atom(true)
    slot1_vis_ref.val = Some(slot1_vis)
    ancestor_vis_ref.val = Some(anc_vis)
    dyn_mounted_ref.val = Some(dyn_mounted)
    ctx.scope().on_cleanup(() => {
      slot1_vis_ref.val = None
      ancestor_vis_ref.val = None
      dyn_mounted_ref.val = None
    })

    let ed = @app.text_editor(
      ctx,
      initial_text="hello",
      focus_key="editable-ed",
      focused=true,
    )
    ed_fid_ref.val = ed.focus_id
    ed.mount()

    let ro = @app.text_editor(
      ctx,
      initial_text="readonly",
      config=@editor.EditorConfig::new(read_only=true),
      focus_key="readonly-ed",
      focused=false,
    )
    ro_fid_ref.val = ro.focus_id
    ro.mount()

    let btn_fid = ctx.register_focus_node(
      focusable=true,
      enabled=true,
      visible=true,
      key="focus-btn",
    )
    btn_fid_ref.val = btn_fid

    // Slot 1: ExternalView with reactive visible predicate
    @app.native_slot(
      ctx,
      slot_id=1,
      kind=@app.NativeSlotKind::ExternalView,
      visible=() => slot1_vis.get(),
    )
    ..style(@layout.block_style().with_size(@layout.px(120.0), @layout.px(80.0)))
    .mount()

    // Slot 2: nested inside an ancestor box whose scene visibility toggles
    @app.box(ctx)
    ..bind_style(() => {
      if anc_vis.get() {
        @layout.block_style().with_size(@layout.px(100.0), @layout.px(60.0))
      } else {
        @layout.block_style()
        .with_size(@layout.px(100.0), @layout.px(60.0))
        .with_display(@layout.Display::None)
      }
    })
    ..children(parent => {
      @app.native_slot(
        parent,
        slot_id=2,
        kind=@app.NativeSlotKind::ExternalView,
      )
      ..style(@layout.block_style().with_size(@layout.px(100.0), @layout.px(60.0)))
      .mount()
    })
    .mount()

    // Slot 3: dynamically mounted/unmounted slot
    ctx.mount_dynamic(() => dyn_mounted.get(), dyn_ctx => {
      @app.native_slot(
        dyn_ctx,
        slot_id=3,
        kind=@app.NativeSlotKind::ExternalView,
      )
      ..style(@layout.block_style().with_size(@layout.px(80.0), @layout.px(40.0)))
      .mount()
    })

    // Expose ViewCtx::request_focus_native_slot through menu commands
    ctx.set_menu_bar((bar, scope) => {
      let m = bar.add_submenu("Test", scope~)
      let add_slot_cmd = (raw_id : Int32, sid : Int32) => {
        let cid = @shell.MenuCommandId::from_raw(raw_id).unwrap()
        ignore(
          bar.add_action(
            "Focus" + sid.to_string(),
            cid,
            parent=m,
            on_command=() => last_call_ok.val = ctx.request_focus_native_slot(sid),
            scope~,
          ),
        )
      }
      add_slot_cmd(201, 1)
      add_slot_cmd(202, 2)
      add_slot_cmd(203, 3)
      add_slot_cmd(204, 0)
      add_slot_cmd(205, -7)
      add_slot_cmd(206, 999)
    })
  }

  let host = @app.VirtualHost::new(root, width=400.0, height=300.0)
  let _ = host.render_frame()
  assert_eq(host.drain_lifecycle_requests().length(), 0)

  // 1. Editable editor focused + active IME marked text.
  let _ = host.send_event(
    @wire.HostEvent::ImeSetMarkedText(
      text="ni",
      sub_sel_start=2,
      sub_sel_len=0,
      rep_start=-1,
      rep_len=0,
    ),
  )
  let st0 = host.query_interaction_state()
  assert_eq(st0.focused_key, "editable-ed")
  assert_true(st0.has_focused_editor)
  assert_true(st0.has_marked_text)

  // Invalid / unregistered slot IDs must return false, preserve internal focus & IME, emit 0 requests.
  for cmd in [204, 205, 206] {
    let _ = host.send_event(
      @wire.HostEvent::MenuCommand(
        command_id=cmd,
        source=@wire.MENU_COMMAND_SOURCE_MENU,
      ),
    )
    assert_false(last_call_ok.val)
    let st_keep = host.query_interaction_state()
    assert_eq(st_keep.focused_key, "editable-ed")
    assert_true(st_keep.has_focused_editor)
    assert_true(st_keep.has_marked_text)
    assert_eq(host.drain_lifecycle_requests().length(), 0)
  }

  // 2. Valid live visible slot 1 via ViewCtx clears internal focus + IME & emits FocusNativeSlot(1).
  let _ = host.send_event(
    @wire.HostEvent::MenuCommand(
      command_id=201,
      source=@wire.MENU_COMMAND_SOURCE_MENU,
    ),
  )
  assert_true(last_call_ok.val)
  let st1 = host.query_interaction_state()
  assert_eq(st1.focused_key, "")
  assert_false(st1.has_focused_editor)
  assert_false(st1.has_marked_text)
  assert_false(host.app_session().has_focused_readonly_text_editor())
  let reqs1 = host.drain_lifecycle_requests()
  assert_eq(reqs1.length(), 1)
  assert_eq(reqs1[0], @app.WindowLifecycleRequest::FocusNativeSlot(slot_id=1))

  // 3. Hidden via visible=() => false rejects and preserves focused read_only editor.
  assert_true(host.app_session().focus_manager().focus(ro_fid_ref.val))
  let _ = host.render_frame()
  assert_eq(host.query_interaction_state().focused_key, "readonly-ed")
  assert_true(host.app_session().has_focused_readonly_text_editor())
  slot1_vis_ref.val.unwrap().set(false)
  let _ = host.render_frame()
  let _ = host.send_event(
    @wire.HostEvent::MenuCommand(
      command_id=201,
      source=@wire.MENU_COMMAND_SOURCE_MENU,
    ),
  )
  assert_false(last_call_ok.val)
  assert_eq(host.query_interaction_state().focused_key, "readonly-ed")
  assert_true(host.app_session().has_focused_readonly_text_editor())
  assert_eq(host.drain_lifecycle_requests().length(), 0)

  // Re-enabling slot 1 allows focusing slot 1 and clears read_only editor focus.
  slot1_vis_ref.val.unwrap().set(true)
  assert_true(host.request_focus_native_slot(1))
  assert_eq(host.query_interaction_state().focused_key, "")
  assert_false(host.query_interaction_state().has_focused_editor)
  assert_false(host.app_session().has_focused_readonly_text_editor())
  let reqs2 = host.drain_lifecycle_requests()
  assert_eq(reqs2.length(), 1)
  assert_eq(reqs2[0], @app.WindowLifecycleRequest::FocusNativeSlot(slot_id=1))

  // 4. Hidden via ancestor display: None rejects and preserves non-editor focused button.
  assert_true(host.app_session().focus_manager().focus(btn_fid_ref.val))
  let _ = host.render_frame()
  assert_eq(host.query_interaction_state().focused_key, "focus-btn")
  ancestor_vis_ref.val.unwrap().set(false)
  let _ = host.render_frame()
  assert_false(host.request_focus_native_slot(2))
  assert_eq(host.query_interaction_state().focused_key, "focus-btn")
  assert_eq(host.drain_lifecycle_requests().length(), 0)

  // Restoring ancestor visibility permits focusing slot 2 and clears button focus.
  ancestor_vis_ref.val.unwrap().set(true)
  let _ = host.render_frame()
  assert_true(host.request_focus_native_slot(2))
  assert_eq(host.query_interaction_state().focused_key, "")
  let reqs3 = host.drain_lifecycle_requests()
  assert_eq(reqs3.length(), 1)
  assert_eq(reqs3[0], @app.WindowLifecycleRequest::FocusNativeSlot(slot_id=2))

  // 5. Unmounted dynamic slot 3 rejects and preserves internal focus.
  assert_true(host.app_session().focus_manager().focus(ed_fid_ref.val))
  let _ = host.render_frame()
  assert_true(host.request_focus_native_slot(3))
  assert_eq(host.query_interaction_state().focused_key, "")
  let reqs4 = host.drain_lifecycle_requests()
  assert_eq(reqs4.length(), 1)
  assert_eq(reqs4[0], @app.WindowLifecycleRequest::FocusNativeSlot(slot_id=3))

  assert_true(host.app_session().focus_manager().focus(ed_fid_ref.val))
  dyn_mounted_ref.val.unwrap().set(false)
  let _ = host.render_frame()
  assert_false(host.request_focus_native_slot(3))
  assert_eq(host.query_interaction_state().focused_key, "editable-ed")
  assert_true(host.query_interaction_state().has_focused_editor)
  assert_eq(host.drain_lifecycle_requests().length(), 0)

  // 6. Teardown & disposed rejection.
  ignore(host.close().unwrap())
  assert_false(host.request_focus_native_slot(1))
  assert_true(host.diagnostics().is_all_strictly_clean())
}

///|
test "M-03 REQ-04: DesktopApp / MultiWindowVirtualHost request_focus_native_slot routing and cleanup" {
  let app = @app.DesktopApp::new()
  let win = app
    .open_window(
      ctx => {
        @app.text_editor(
          ctx,
          initial_text="mw",
          focus_key="mw-ed",
          focused=true,
        ).mount()
        @app.native_slot(ctx, slot_id=7, kind=@app.NativeSlotKind::ExternalView)
        ..style(@layout.block_style().with_size(@layout.px(100.0), @layout.px(50.0)))
        .mount()
      },
      config=@app.WindowConfig::new(width=320.0, height=200.0),
    )
    .unwrap()
  let _ = app.render_frame(win).unwrap()
  assert_eq(app.query_interaction_state(win).unwrap().focused_key, "mw-ed")
  assert_eq(app.request_focus_native_slot(win, 99), Ok(false))
  assert_eq(app.query_interaction_state(win).unwrap().focused_key, "mw-ed")
  assert_eq(app.request_focus_native_slot(win, 7), Ok(true))
  assert_eq(app.query_interaction_state(win).unwrap().focused_key, "")
  assert_false(app.query_interaction_state(win).unwrap().has_focused_editor)
  let reqs = app.host().drain_lifecycle_requests(win).unwrap()
  assert_eq(reqs.length(), 1)
  assert_eq(reqs[0], @app.WindowLifecycleRequest::FocusNativeSlot(slot_id=7))

  ignore(app.close_window(win).unwrap())
  assert_true(app.request_focus_native_slot(win, 7) is Err(_))
  assert_true(app.is_runtime_clean())
}
