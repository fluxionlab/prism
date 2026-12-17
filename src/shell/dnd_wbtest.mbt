///|
test "REQ-07 wb: DropRouter releases last_payload immediately after DragLeave and DragDrop" {
  let rt = @delta.Runtime::new()
  let scene = @locus.scene_graph(rt)
  let router = DropRouter::new(rt)
  let scope = rt.create_scope()

  let target_node = scene.create_node(
    visual=@locus.NodeVisual::from_box(
      @locus.BoxVisual::new(
        fill=@locus.Paint::solid(@locus.Color::from_rgb8(30, 41, 59)),
      ),
    ),
    rect=@locus.Rect::new(0.0, 0.0, 200.0, 120.0),
    scope~,
  )
  ignore(scene.append_child(scene.root(), target_node))
  ignore(scene.flush_frame(viewport=@locus.Rect::new(0.0, 0.0, 200.0, 120.0)))

  let leave_seen : Array[DragPayload] = []
  let drop_seen : Array[DragPayload] = []
  let tid = router.register_target(
    target_node,
    on_leave=ev => leave_seen.push(ev.payload),
    on_drop=ev => {
      drop_seen.push(ev.payload)
      DropEffect::Copy
    },
    scope~,
  )
  assert_true(tid.is_valid())

  // 1) DragEnter populates last_payload; DragLeave delivers it to on_leave and clears last_payload.
  let p1 = DragPayload::files(["/tmp/secret.txt"])
  assert_eq(p1.paths, ["/tmp/secret.txt"])
  let eff1 = router.handle_drag_enter(
    scene,
    @locus.Vec2::new(50.0, 50.0),
    @wire.DROP_EFFECT_VALID_MASK,
    0,
    p1,
  )
  assert_eq(eff1, DropEffect::Copy)
  assert_eq(router.last_payload, p1)

  router.handle_drag_leave()
  assert_eq(leave_seen.length(), 1)
  assert_eq(leave_seen[0], p1)
  assert_eq(router.last_payload, DragPayload::empty())

  // 2) DragOver + DragDrop delivers payload to on_drop/on_leave and clears last_payload.
  let p2 = DragPayload::text("sensitive-drop-payload")
  ignore(
    router.handle_drag_over(
      scene,
      @locus.Vec2::new(60.0, 60.0),
      @wire.DROP_EFFECT_VALID_MASK,
      0,
      p2,
    ),
  )
  assert_eq(router.last_payload, p2)

  let drop_eff = router.handle_drag_drop(
    scene,
    @locus.Vec2::new(60.0, 60.0),
    @wire.DROP_EFFECT_VALID_MASK,
    0,
    p2,
  )
  assert_eq(drop_eff, DropEffect::Copy)
  assert_eq(drop_seen.length(), 1)
  assert_eq(drop_seen[0], p2)
  assert_eq(leave_seen.length(), 2)
  assert_eq(leave_seen[1], p2)
  assert_eq(router.last_payload, DragPayload::empty())
  // DragFeedback still retains the completed drop summary as expected.
  assert_true(router.query_drag_feedback().last_drop_accepted)
  assert_eq(router.query_drag_feedback().last_dropped_text, "sensitive-drop-payload")

  // 3) Rejected / empty-area Drop also clears last_payload.
  let p3 = DragPayload::text("missed-drop")
  let miss_eff = router.handle_drag_drop(
    scene,
    @locus.Vec2::new(500.0, 500.0),
    @wire.DROP_EFFECT_VALID_MASK,
    0,
    p3,
  )
  assert_eq(miss_eff, DropEffect::None)
  assert_eq(router.last_payload, DragPayload::empty())

  scope.dispose()
  router.dispose()
  scene.dispose()
  assert_true(router.diagnostics().is_clean())
  assert_true(scene.diagnostics().is_strictly_clean())
  assert_true(rt.diagnostics().is_clean())
}
