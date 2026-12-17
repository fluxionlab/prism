///|
test "REQ-08: secondary pointer events do not clobber primary pointer capture and dual-pointer interleaved release preserves remaining capture" {
  let box_a_scene : Ref[@locus.SceneNodeId] = Ref(@locus.SceneNodeId::none())
  let box_b_scene : Ref[@locus.SceneNodeId] = Ref(@locus.SceneNodeId::none())
  let dynamic_scope_ref : Ref[@delta.OwnerScope?] = Ref(None)

  let root : (@app.ViewCtx) -> Unit = ctx => {
    let container = @app.box(ctx)
    ..style(@layout.flex_row().with_size(@layout.px(400.0), @layout.px(200.0)))
    .handle()
    let sc_a = ctx.runtime().try_create_child_scope(owner=ctx.scope()).unwrap()
    dynamic_scope_ref.val = Some(sc_a)
    let ctx_a = ctx.child_ctx(
      layout_parent=container.layout_node(),
      scene_parent=container.scene_node(),
      scope=sc_a,
    )
    let a = @app.box(ctx_a)
    ..style(@layout.flex_column().with_size(@layout.px(180.0), @layout.px(180.0)))
    ..background(@locus.Color::from_rgb8(30, 41, 59))
    ..cursor(@wire.CursorKind::ResizeEW)
    .handle()
    box_a_scene.val = a.scene_node()
    let router = ctx.pointer_router()
    ignore(
      router.on(
        a.scene_node(),
        @locus.PointerEventKind::Down,
        pctx => {
          ignore(
            router.set_pointer_capture(
              pctx.event().pointer_id(),
              a.scene_node(),
            ),
          )
        },
        scope=sc_a,
      ),
    )
    ignore(
      router.on(
        a.scene_node(),
        @locus.PointerEventKind::Up,
        pctx => {
          ignore(
            router.release_pointer_capture(pctx.event().pointer_id()),
          )
        },
        scope=sc_a,
      ),
    )

    let ctx_b = ctx.child_ctx(
      layout_parent=container.layout_node(),
      scene_parent=container.scene_node(),
    )
    let b = @app.box(ctx_b)
    ..style(@layout.flex_column().with_size(@layout.px(180.0), @layout.px(180.0)))
    ..background(@locus.Color::from_rgb8(51, 65, 85))
    ..cursor(@wire.CursorKind::PointingHand)
    .handle()
    box_b_scene.val = b.scene_node()
    ignore(
      router.on(
        b.scene_node(),
        @locus.PointerEventKind::Down,
        pctx => {
          ignore(
            router.set_pointer_capture(
              pctx.event().pointer_id(),
              b.scene_node(),
            ),
          )
        },
        scope=ctx.scope(),
      ),
    )
    ignore(
      router.on(
        b.scene_node(),
        @locus.PointerEventKind::Up,
        pctx => {
          ignore(
            router.release_pointer_capture(pctx.event().pointer_id()),
          )
        },
        scope=ctx.scope(),
      ),
    )
  }

  let host = @app.VirtualHost::new(root, width=400.0, height=200.0)
  let session = host.app_session()
  assert_true(box_a_scene.val.is_valid())
  assert_true(box_b_scene.val.is_valid())

  // 1) Primary pointer p1=1 acquires capture on box A (cursor ResizeEW).
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerDown(
        pointer_id=1,
        x=40.0,
        y=40.0,
        button=@locus.MouseButton::Left,
        click_count=1,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  let s1 = session.query_interaction_state()
  assert_true(s1.has_pointer_capture)
  assert_eq(s1.captured_pointer_id, 1)
  assert_eq(s1.cursor, @wire.CursorKind::ResizeEW)

  // 2) Secondary pointer p2=2 sends Move, Wheel, LeaveViewport -> MUST NOT clobber p1's capture or cursor!
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerMove(pointer_id=2, x=390.0, y=190.0, modifiers=0),
    )
    .unwrap(),
  )
  let s_after_move = session.query_interaction_state()
  assert_true(s_after_move.has_pointer_capture)
  assert_eq(s_after_move.captured_pointer_id, 1)
  assert_eq(s_after_move.cursor, @wire.CursorKind::ResizeEW)

  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerWheel(
        pointer_id=2,
        x=390.0,
        y=190.0,
        delta_x=0.0,
        delta_y=24.0,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  let s_after_wheel = session.query_interaction_state()
  assert_true(s_after_wheel.has_pointer_capture)
  assert_eq(s_after_wheel.captured_pointer_id, 1)
  assert_eq(s_after_wheel.cursor, @wire.CursorKind::ResizeEW)

  ignore(
    host
    .send_event(@wire.HostEvent::PointerLeaveViewport(pointer_id=2))
    .unwrap(),
  )
  let s_after_leave = session.query_interaction_state()
  assert_true(s_after_leave.has_pointer_capture)
  assert_eq(s_after_leave.captured_pointer_id, 1)
  assert_eq(s_after_leave.cursor, @wire.CursorKind::ResizeEW)

  // 3) Dual-pointer interleaved capture (N-03): p2=2 also acquires capture on box B,
  //    then primary p1=1 releases first -> query_interaction_state MUST promote & report p2=2!
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerDown(
        pointer_id=2,
        x=240.0,
        y=40.0,
        button=@locus.MouseButton::Left,
        click_count=1,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  assert_eq(session.query_interaction_state().captured_pointer_id, 1)

  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerUp(
        pointer_id=1,
        x=40.0,
        y=40.0,
        button=@locus.MouseButton::Left,
        click_count=1,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  let s_p2_promoted = session.query_interaction_state()
  assert_true(s_p2_promoted.has_pointer_capture)
  assert_eq(s_p2_promoted.captured_pointer_id, 2)
  assert_eq(s_p2_promoted.cursor, @wire.CursorKind::PointingHand)

  // Release p2=2 via PointerCancel -> capture clears cleanly.
  ignore(host.send_event(@wire.HostEvent::PointerCancel(pointer_id=2)).unwrap())
  let s_released = session.query_interaction_state()
  assert_false(s_released.has_pointer_capture)
  assert_eq(s_released.captured_pointer_id, -1)

  // 4) Unmounting captured node mid-drag prunes stale capture gracefully.
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerDown(
        pointer_id=3,
        x=40.0,
        y=40.0,
        button=@locus.MouseButton::Left,
        click_count=1,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  assert_eq(session.query_interaction_state().captured_pointer_id, 3)
  dynamic_scope_ref.val.unwrap().dispose()
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  let s_after_unmount = session.query_interaction_state()
  assert_false(s_after_unmount.has_pointer_capture)
  assert_eq(s_after_unmount.captured_pointer_id, -1)

  // 5) Closing while a pointer holds capture tears down strictly cleanly.
  //    (After sc_a disposed, box B shifted left to x=[0, 180) in the flex_row.)
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerDown(
        pointer_id=4,
        x=40.0,
        y=40.0,
        button=@locus.MouseButton::Left,
        click_count=1,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  assert_eq(session.query_interaction_state().captured_pointer_id, 4)
  ignore(host.close().unwrap())
  assert_false(session.query_interaction_state().has_pointer_capture)
  assert_eq(session.query_interaction_state().captured_pointer_id, -1)
  assert_true(host.diagnostics().is_all_strictly_clean())
}

///|
test "REQ-08: ViewCtx::set_menu_bar owner generation token prevents stale scope cleanup from clearing active menu bar" {
  let scope_a_ref : Ref[@delta.OwnerScope?] = Ref(None)
  let scope_b_ref : Ref[@delta.OwnerScope?] = Ref(None)
  let scope_c_ref : Ref[@delta.OwnerScope?] = Ref(None)
  let ctx_ref : Ref[@app.ViewCtx?] = Ref(None)
  let cmd_open = @shell.MenuCommandId::from_raw(101).unwrap()
  let cmd_cut = @shell.MenuCommandId::from_raw(102).unwrap()
  let cmd_paste = @shell.MenuCommandId::from_raw(103).unwrap()
  let cmd_zoom = @shell.MenuCommandId::from_raw(104).unwrap()

  let root : (@app.ViewCtx) -> Unit = ctx => {
    ctx_ref.val = Some(ctx)
    let sa = ctx.runtime().try_create_child_scope(owner=ctx.scope()).unwrap()
    let sb = ctx.runtime().try_create_child_scope(owner=ctx.scope()).unwrap()
    let sc = ctx.runtime().try_create_child_scope(owner=ctx.scope()).unwrap()
    scope_a_ref.val = Some(sa)
    scope_b_ref.val = Some(sb)
    scope_c_ref.val = Some(sc)

    ctx.set_menu_bar(
      (mb, sc_owner) => {
        let file = mb.add_submenu("File-A", scope=sc_owner)
        ignore(
          mb.add_item(
            @shell.MenuItemOptions::action("Open-A", cmd_open),
            parent=file,
            scope=sc_owner,
          ),
        )
      },
      scope=sa,
    )
  }

  let host = @app.VirtualHost::new(root, width=400.0, height=200.0)
  let mb = host.menu_bar()
  assert_eq(mb.root_ids().length(), 1)
  assert_eq(mb.item_count(), 2)

  // Scope B takes ownership of the menu bar before Scope A disposes.
  let ctx = ctx_ref.val.unwrap()
  let sa = scope_a_ref.val.unwrap()
  let sb = scope_b_ref.val.unwrap()
  let sc = scope_c_ref.val.unwrap()

  ctx.set_menu_bar(
    (menu, sc_owner) => {
      let edit = menu.add_submenu("Edit-B", scope=sc_owner)
      ignore(
        menu.add_item(
          @shell.MenuItemOptions::action("Cut-B", cmd_cut),
          parent=edit,
          scope=sc_owner,
        ),
      )
      ignore(
        menu.add_item(
          @shell.MenuItemOptions::action("Paste-B", cmd_paste),
          parent=edit,
          scope=sc_owner,
        ),
      )
    },
    scope=sb,
  )
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  assert_eq(mb.root_ids().length(), 1)
  assert_eq(mb.item_count(), 3)

  // Disposing stale Scope A MUST NOT clear Scope B's active menu bar!
  sa.dispose()
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  assert_eq(mb.root_ids().length(), 1)
  assert_eq(mb.item_count(), 3)
  let root_b = mb.published_snapshot(mb.root_ids()[0]).unwrap()
  assert_eq(root_b.title, "Edit-B")

  // Disposing active Scope B MUST clear the menu bar as expected!
  sb.dispose()
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  assert_eq(mb.root_ids().length(), 0)
  assert_eq(mb.item_count(), 0)

  // Same scope calling set_menu_bar twice still clears cleanly when disposed.
  ctx.set_menu_bar(
    (menu, sc_owner) => {
      ignore(menu.add_submenu("Temp-C1", scope=sc_owner))
    },
    scope=sc,
  )
  ctx.set_menu_bar(
    (menu, sc_owner) => {
      let view_m = menu.add_submenu("View-C2", scope=sc_owner)
      ignore(
        menu.add_item(
          @shell.MenuItemOptions::action("Zoom", cmd_zoom),
          parent=view_m,
          scope=sc_owner,
        ),
      )
    },
    scope=sc,
  )
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  assert_eq(mb.item_count(), 2)
  sc.dispose()
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  assert_eq(mb.item_count(), 0)

  ignore(host.close().unwrap())
  assert_true(host.diagnostics().is_all_strictly_clean())
}
