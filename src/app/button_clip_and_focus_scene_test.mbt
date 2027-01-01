///|
fn count_clip_ops(frame : @locus.DisplayFrame) -> (Int32, Int32) {
  let mut rect_clips = 0
  let mut rrect_clips = 0
  for op in frame.ops() {
    match op {
      @locus.RenderOp::PushClipRect(_) => rect_clips = rect_clips + 1
      @locus.RenderOp::PushClipRoundedRect(_) => rrect_clips = rrect_clips + 1
      _ => ()
    }
  }
  (rect_clips, rrect_clips)
}

///|
fn button_fill_color(
  scene : @locus.SceneGraph,
  node : @locus.SceneNodeId,
) -> @locus.Color? {
  match scene.visual(node) {
    Some(vis) =>
      match vis.kind() {
        @locus.VisualKind::Box(bv) =>
          match bv.fill() {
            @locus.Paint::Solid(c) => Some(c)
            _ => None
          }
        _ => None
      }
    None => None
  }
}

///|
test "ButtonBuilder::label_style constrains narrow single-line button label while default button stays backward-compatible" {
  let default_btn_ref : Ref[@app.ButtonBuilder?] = Ref(None)
  let narrow_btn_ref : Ref[@app.ButtonBuilder?] = Ref(None)
  let long_label = "Very Long Single-Line Button Title That Must Stay Constrained"
  let single_line_ts = @layout.TextStyle::new(
    font_size=14.0,
    wrap=@layout.TextWrap::NoWrap,
    max_lines=Some(1),
  )

  let host = @app.VirtualHost::new(width=400.0, height=200.0, ctx => {
    let default_btn = @app.button(
      ctx,
      () => "Default",
      text_style=single_line_ts,
    ).handle()
    default_btn_ref.val = Some(default_btn)

    let narrow_btn = @app.button(
      ctx,
      () => long_label,
      text_style=single_line_ts,
    )
      ..style(
        @layout.flex_row()
        .with_size(@layout.px(80.0), @layout.px(28.0))
        .with_padding(@layout.edges_xy(6.0, 4.0))
        .with_align_items(@layout.AlignItems::Center)
        .with_justify_content(@layout.JustifyContent::FlexStart),
      )
      ..label_style(
        @layout.flex_row()
        .with_flex_shrink(1.0)
        .with_min_width(@layout.px(0.0))
        .with_max_width(@layout.px(68.0)),
      )
      ..clip(true)
      .handle()
    narrow_btn_ref.val = Some(narrow_btn)
  })

  let f0 = host.last_frame().unwrap()
  assert_false(f0.is_noop())
  let scene = host.app_session().scene_graph()
  let default_btn = default_btn_ref.val.unwrap()
  let narrow_btn = narrow_btn_ref.val.unwrap()

  // Default button has ClipShape::None (100% backward-compatible).
  assert_eq(
    scene.visual(default_btn.scene_node()).unwrap().clip(),
    @locus.ClipShape::none(),
  )

  // Narrow button resolves to 80x28 and its internal label child is constrained to <= 68px.
  let narrow_rect = scene.rect(narrow_btn.scene_node()).unwrap()
  assert_true((narrow_rect.width() - 80.0).abs() < 0.01)
  assert_true((narrow_rect.height() - 28.0).abs() < 0.01)
  let label_children = scene.children(narrow_btn.scene_node())
  assert_eq(label_children.length(), 1)
  let label_rect = scene.rect(label_children[0]).unwrap()
  assert_true(label_rect.width() > 0.0)
  assert_true(label_rect.width() <= 68.01)

  // Narrow clipped button carries RoundedRect clip matching resolved 80x28 box and default radii (6.0).
  assert_eq(
    scene.visual(narrow_btn.scene_node()).unwrap().clip(),
    @locus.ClipShape::rounded_rect(
      @locus.RoundedRect::new(
        @locus.Rect::new(0.0, 0.0, narrow_rect.width(), narrow_rect.height()),
        @locus.CornerRadii::uniform(6.0),
      ),
    ),
  )

  ignore(host.close().unwrap())
  assert_true(host.diagnostics().is_all_strictly_clean())
}

///|
test "ButtonBuilder::clip synchronizes Frame 0, resize, idle hover/press, radii order, runtime toggle, and dynamic unmount" {
  let rounded_ref : Ref[@app.ButtonBuilder?] = Ref(None)
  let sharp_order_a_ref : Ref[@app.ButtonBuilder?] = Ref(None)
  let sharp_order_b_ref : Ref[@app.ButtonBuilder?] = Ref(None)
  let sibling_height_ref : Ref[@delta.Atom[Double]?] = Ref(None)
  let show_dyn_ref : Ref[@delta.Atom[Bool]?] = Ref(None)
  let dyn_btn_ref : Ref[@app.ButtonBuilder?] = Ref(None)

  let c_normal = @locus.Color::from_rgb8(20, 40, 80)
  let c_hover = @locus.Color::from_rgb8(40, 90, 160)
  let c_pressed = @locus.Color::from_rgb8(10, 20, 50)
  let custom_radii = @locus.CornerRadii::uniform(8.0)

  let host = @app.VirtualHost::new(width=320.0, height=240.0, ctx => {
    let sibling_h = @delta.atom(ctx.runtime(), 20.0)
    let show_dyn = @delta.atom(ctx.runtime(), false)
    sibling_height_ref.val = Some(sibling_h)
    show_dyn_ref.val = Some(show_dyn)

    // Button 1: rounded corners + width filling viewport -> tests Frame 0, resize, hover/press, clip(false)/(true).
    let b_round = @app.button(ctx, () => "Rounded")
      ..style(
        @layout.flex_row().with_size(@layout.percent(1.0), @layout.px(32.0)),
      )
      ..colors(normal=c_normal, hover=c_hover, pressed=c_pressed)
      ..radii(custom_radii)
      ..clip(true)
      .handle()
    rounded_ref.val = Some(b_round)

    // Button 2: sharp corners, radii(zero) BEFORE clip(true).
    let b_sharp_a = @app.button(ctx, () => "SharpA")
      ..style(@layout.flex_row().with_size(@layout.px(100.0), @layout.px(28.0)))
      ..colors(normal=c_normal, hover=c_hover, pressed=c_pressed)
      ..radii(@locus.CornerRadii::zero())
      ..clip(true)
      .handle()
    sharp_order_a_ref.val = Some(b_sharp_a)

    // Button 3: sharp corners, clip(true) BEFORE radii(zero) (cascade order independence).
    let b_sharp_b = @app.button(ctx, () => "SharpB")
      ..style(@layout.flex_row().with_size(@layout.px(110.0), @layout.px(28.0)))
      ..clip(true)
      ..radii(@locus.CornerRadii::zero())
      .handle()
    sharp_order_b_ref.val = Some(b_sharp_b)

    // Unrelated sibling whose height can change without moving the buttons above.
    @app.box(ctx)
    ..bind_style(() => {
      @layout.flex_row().with_size(
        @layout.px(60.0),
        @layout.px(sibling_h.get()),
      )
    })
    .mount()

    // Dynamic clipped button for hook cleanup verification.
    ctx.mount_dynamic(() => show_dyn.get(), dctx => {
      let db = @app.button(dctx, () => "DynClip")
        ..style(
          @layout.flex_row().with_size(@layout.px(90.0), @layout.px(26.0)),
        )
        ..clip(true)
        .handle()
      dyn_btn_ref.val = Some(db)
    })
  })

  let session = host.app_session()
  let scene = session.scene_graph()
  let b_round = rounded_ref.val.unwrap()
  let b_sharp_a = sharp_order_a_ref.val.unwrap()
  let b_sharp_b = sharp_order_b_ref.val.unwrap()

  // 1. Frame 0 (unhovered, rendered during VirtualHost::new): all 3 clipped buttons carry exact ClipShapes and display list emits PushClip ops.
  let f0 = host.last_frame().unwrap()
  assert_false(f0.is_noop())
  let r_round_0 = scene.rect(b_round.scene_node()).unwrap()
  let r_sa_0 = scene.rect(b_sharp_a.scene_node()).unwrap()
  let r_sb_0 = scene.rect(b_sharp_b.scene_node()).unwrap()
  assert_true((r_round_0.width() - 320.0).abs() < 0.01)
  assert_true((r_round_0.height() - 32.0).abs() < 0.01)
  let expected_round_clip_0 = @locus.ClipShape::rounded_rect(
    @locus.RoundedRect::new(
      @locus.Rect::new(0.0, 0.0, r_round_0.width(), r_round_0.height()),
      custom_radii,
    ),
  )
  let expected_sa_clip_0 = @locus.ClipShape::rect(
    @locus.Rect::new(0.0, 0.0, r_sa_0.width(), r_sa_0.height()),
  )
  let expected_sb_clip_0 = @locus.ClipShape::rect(
    @locus.Rect::new(0.0, 0.0, r_sb_0.width(), r_sb_0.height()),
  )
  assert_eq(
    scene.visual(b_round.scene_node()).unwrap().clip(),
    expected_round_clip_0,
  )
  assert_eq(
    scene.visual(b_sharp_a.scene_node()).unwrap().clip(),
    expected_sa_clip_0,
  )
  assert_eq(
    scene.visual(b_sharp_b.scene_node()).unwrap().clip(),
    expected_sb_clip_0,
  )
  let (rect_clips_0, rrect_clips_0) = count_clip_ops(f0.display_frame)
  assert_true(rect_clips_0 >= 2)
  assert_true(rrect_clips_0 >= 1)

  // 2. Idle frame & idempotent clip(true) re-call must NOT mark scene dirty.
  let f_idle = host.render_frame().unwrap()
  assert_true(f_idle.is_noop())
  assert_false(f_idle.has_damage())
  let hooks_before_repeat = session.diagnostics().registered_hooks
  b_round.clip(true)
  assert_eq(session.diagnostics().registered_hooks, hooks_before_repeat)
  let f_idle_2 = host.render_frame().unwrap()
  assert_true(f_idle_2.is_noop())

  // 3. Idle frame Enter / Down / Up / Leave on BOTH rounded and sharp buttons:
  // 0 layout patches, fill color updates, ClipShape is NEVER dropped.
  let round_world = scene
    .local_to_world_rect(
      b_round.scene_node(),
      @locus.Rect::new(0.0, 0.0, r_round_0.width(), r_round_0.height()),
    )
    .unwrap()
  let rx = round_world.x() + round_world.width() * 0.5
  let ry = round_world.y() + round_world.height() * 0.5

  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerMove(pointer_id=1, x=rx, y=ry, modifiers=0),
    )
    .unwrap(),
  )
  assert_eq(host.last_stats().layout_patches, 0)
  assert_eq(button_fill_color(scene, b_round.scene_node()), Some(c_hover))
  assert_eq(
    scene.visual(b_round.scene_node()).unwrap().clip(),
    expected_round_clip_0,
  )

  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerDown(
        pointer_id=1,
        x=rx,
        y=ry,
        button=@locus.MouseButton::Left,
        click_count=1,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  assert_eq(host.last_stats().layout_patches, 0)
  assert_eq(button_fill_color(scene, b_round.scene_node()), Some(c_pressed))
  assert_eq(
    scene.visual(b_round.scene_node()).unwrap().clip(),
    expected_round_clip_0,
  )

  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerUp(
        pointer_id=1,
        x=rx,
        y=ry,
        button=@locus.MouseButton::Left,
        click_count=1,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  assert_eq(host.last_stats().layout_patches, 0)
  assert_eq(button_fill_color(scene, b_round.scene_node()), Some(c_hover))
  assert_eq(
    scene.visual(b_round.scene_node()).unwrap().clip(),
    expected_round_clip_0,
  )

  // Also test hover + press on zero-radius sharp button.
  let sa_world = scene
    .local_to_world_rect(
      b_sharp_a.scene_node(),
      @locus.Rect::new(0.0, 0.0, r_sa_0.width(), r_sa_0.height()),
    )
    .unwrap()
  let sx = sa_world.x() + sa_world.width() * 0.5
  let sy = sa_world.y() + sa_world.height() * 0.5
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerMove(pointer_id=1, x=sx, y=sy, modifiers=0),
    )
    .unwrap(),
  )
  assert_eq(host.last_stats().layout_patches, 0)
  assert_eq(button_fill_color(scene, b_sharp_a.scene_node()), Some(c_hover))
  assert_eq(
    scene.visual(b_sharp_a.scene_node()).unwrap().clip(),
    expected_sa_clip_0,
  )
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerDown(
        pointer_id=1,
        x=sx,
        y=sy,
        button=@locus.MouseButton::Left,
        click_count=1,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  assert_eq(host.last_stats().layout_patches, 0)
  assert_eq(button_fill_color(scene, b_sharp_a.scene_node()), Some(c_pressed))
  assert_eq(
    scene.visual(b_sharp_a.scene_node()).unwrap().clip(),
    expected_sa_clip_0,
  )
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerUp(
        pointer_id=1,
        x=sx,
        y=sy,
        button=@locus.MouseButton::Left,
        click_count=1,
        modifiers=0,
      ),
    )
    .unwrap(),
  )

  // 4. Viewport resize refreshes ClipShape width/height to the new resolved layout rect.
  ignore(
    host
    .send_event(
      @wire.HostEvent::Resize(width=480.0, height=240.0, scale_factor=1.0),
    )
    .unwrap(),
  )
  let r_round_resized = scene.rect(b_round.scene_node()).unwrap()
  assert_true((r_round_resized.width() - 480.0).abs() < 0.01)
  let expected_round_clip_resized = @locus.ClipShape::rounded_rect(
    @locus.RoundedRect::new(
      @locus.Rect::new(0.0, 0.0, 480.0, 32.0),
      custom_radii,
    ),
  )
  assert_eq(
    scene.visual(b_round.scene_node()).unwrap().clip(),
    expected_round_clip_resized,
  )

  // 5. Unrelated sibling layout change keeps unchanged button clip intact and valid.
  sibling_height_ref.val.unwrap().set(44.0)
  ignore(host.render_frame().unwrap())
  assert_eq(
    scene.visual(b_round.scene_node()).unwrap().clip(),
    expected_round_clip_resized,
  )

  // 6. Runtime radii update immediately syncs ClipShape between RoundedRect and Rect.
  b_round.radii(@locus.CornerRadii::zero())
  assert_eq(
    scene.visual(b_round.scene_node()).unwrap().clip(),
    @locus.ClipShape::rect(@locus.Rect::new(0.0, 0.0, 480.0, 32.0)),
  )
  b_round.radii(custom_radii)
  assert_eq(
    scene.visual(b_round.scene_node()).unwrap().clip(),
    expected_round_clip_resized,
  )

  // 7. Runtime clip(false) clears ClipShape to None, survives hover, and re-enabling clip(true) restores it without duplicating hooks.
  b_round.clip(false)
  let f_unclip = host.render_frame().unwrap()
  assert_false(f_unclip.is_noop())
  assert_eq(
    scene.visual(b_round.scene_node()).unwrap().clip(),
    @locus.ClipShape::none(),
  )
  // Idempotent clip(false) does not re-dirty.
  b_round.clip(false)
  assert_true(host.render_frame().unwrap().is_noop())
  // Hover while clip(false) keeps ClipShape::None.
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerMove(pointer_id=1, x=rx, y=ry, modifiers=0),
    )
    .unwrap(),
  )
  assert_eq(
    scene.visual(b_round.scene_node()).unwrap().clip(),
    @locus.ClipShape::none(),
  )
  // Re-enabling clip(true) restores clip immediately without adding another hook.
  b_round.clip(true)
  assert_eq(session.diagnostics().registered_hooks, hooks_before_repeat)
  assert_eq(
    scene.visual(b_round.scene_node()).unwrap().clip(),
    expected_round_clip_resized,
  )

  // 8. Dynamic mount/unmount cleans up post_layout_hooks and restores registered_hooks to baseline.
  show_dyn_ref.val.unwrap().set(true)
  ignore(host.render_frame().unwrap())
  assert_eq(session.diagnostics().registered_hooks, hooks_before_repeat + 1)
  let db = dyn_btn_ref.val.unwrap()
  assert_eq(
    scene.visual(db.scene_node()).unwrap().clip(),
    @locus.ClipShape::rounded_rect(
      @locus.RoundedRect::new(
        @locus.Rect::new(0.0, 0.0, 90.0, 26.0),
        @locus.CornerRadii::uniform(6.0),
      ),
    ),
  )
  show_dyn_ref.val.unwrap().set(false)
  ignore(host.render_frame().unwrap())
  assert_eq(session.diagnostics().registered_hooks, hooks_before_repeat)

  ignore(host.close().unwrap())
  assert_true(host.diagnostics().is_all_strictly_clean())
}

///|
test "ButtonBuilder::clip stays synchronized inside split_overlay_plane overlay auto-size convergence" {
  let pop_ref : Ref[@widgets.Popover?] = Ref(None)
  let overlay_btn_ref : Ref[@app.ButtonBuilder?] = Ref(None)
  let overlay_btn_width_ref : Ref[@delta.Atom[Double]?] = Ref(None)

  let host = @app.VirtualHost::new(
    width=400.0,
    height=300.0,
    split_overlay_plane=true,
    ctx => {
      let ov_w = @delta.atom(ctx.runtime(), 120.0)
      overlay_btn_width_ref.val = Some(ov_w)
      let overlay = @app.overlay_layer(ctx).unwrap()

      // Hovering this trigger opens an auto-sized popover on the split overlay plane.
      let trigger = @app.box(ctx)
        ..style(@layout.flex_row().with_size(@layout.px(80.0), @layout.px(28.0)))
        ..background(@locus.Color::from_rgb8(60, 70, 90))
        .handle()

      let pop = @widgets.Popover::try_new(
        overlay,
        owner=ctx.scope(),
        config=@widgets.PopoverConfig::new(
          placement=@widgets.OverlayPlacement::BottomStart,
          offset=6.0,
          padding=8.0,
          auto_size=true,
        ),
      ).unwrap()
      pop_ref.val = Some(pop)

      trigger.on_pointer(@locus.PointerEventKind::Enter, _ev => {
        if !pop.is_open() {
          ignore(
            pop.open_at_anchor(
              @locus.Rect::new(0.0, 0.0, 80.0, 28.0),
              mount_layout_content=(ov_scope, l_parent, s_parent, _r) => {
                let pctx = ctx.child_ctx(
                  layout_parent=l_parent,
                  scene_parent=s_parent,
                  scope=ov_scope,
                )
                let ob = @app.button(pctx, () => "OverlayClipBtn")
                  ..bind_style(() => {
                    @layout.flex_row().with_size(
                      @layout.px(ov_w.get()),
                      @layout.px(30.0),
                    )
                  })
                  ..clip(true)
                  .handle()
                overlay_btn_ref.val = Some(ob)
              },
            ),
          )
        }
      })
    },
  )

  ignore(host.render_frame().unwrap())
  let scene = host.app_session().scene_graph()

  // Move pointer onto trigger -> opens popover and runs split_overlay layout convergence.
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerMove(pointer_id=1, x=40.0, y=14.0, modifiers=0),
    )
    .unwrap(),
  )
  assert_true(pop_ref.val.unwrap().is_open())
  let ob = overlay_btn_ref.val.unwrap()
  assert_eq(
    scene.visual(ob.scene_node()).unwrap().clip(),
    @locus.ClipShape::rounded_rect(
      @locus.RoundedRect::new(
        @locus.Rect::new(0.0, 0.0, 120.0, 30.0),
        @locus.CornerRadii::uniform(6.0),
      ),
    ),
  )

  // Resizing button inside split overlay updates its ClipShape cleanly.
  overlay_btn_width_ref.val.unwrap().set(180.0)
  ignore(host.render_frame().unwrap())
  assert_eq(
    scene.visual(ob.scene_node()).unwrap().clip(),
    @locus.ClipShape::rounded_rect(
      @locus.RoundedRect::new(
        @locus.Rect::new(0.0, 0.0, 180.0, 30.0),
        @locus.CornerRadii::uniform(6.0),
      ),
    ),
  )

  ignore(host.close().unwrap())
  assert_true(host.diagnostics().is_all_strictly_clean())
}

///|
test "ViewCtx::child_ctx auto-binds scene_parent and FocusManager::find_by_scene_node prefers focusable over child_ctx passive group" {
  let child_scene_ref : Ref[@locus.SceneNodeId] = Ref(@locus.SceneNodeId::none())
  let child_focus_group_ref : Ref[@focus.FocusId] = Ref(@focus.FocusId::none())
  let focusable_override_ref : Ref[@focus.FocusId] = Ref(@focus.FocusId::none())
  let show_override_ref : Ref[@delta.Atom[Bool]?] = Ref(None)
  let btn_a11y_ref : Ref[@a11y.A11yNodeId] = Ref(@a11y.A11yNodeId::none())
  let btn_scene_ref : Ref[@locus.SceneNodeId] = Ref(@locus.SceneNodeId::none())

  let host = @app.VirtualHost::new(width=360.0, height=240.0, ctx => {
    let show_override = @delta.atom(ctx.runtime(), false)
    show_override_ref.val = Some(show_override)

    let container = @app.box(ctx)
      ..style(
        @layout.flex_column().with_size(@layout.px(200.0), @layout.px(120.0)),
      )
      .handle()
    let c_scene = container.scene_node()
    child_scene_ref.val = c_scene

    // Derived child_ctx targeting container's layout & scene must automatically bind scene_parent.
    let derived = ctx.child_ctx(
      layout_parent=container.layout_node(),
      scene_parent=c_scene,
    )
    child_focus_group_ref.val = derived.parent_focus()

    let btn = @app.button(derived, () => "ChildBtn")..a11y().handle()
    btn_a11y_ref.val = btn.a11y_node()
    btn_scene_ref.val = btn.scene_node()

    // Dynamically register a focusable node bound to the SAME scene node at a higher slot index.
    derived.mount_dynamic(() => show_override.get(), dctx => {
      let fid = dctx.register_focus_node(focusable=true, scene_node=c_scene)
      focusable_override_ref.val = fid
    })
  })

  ignore(host.render_frame().unwrap())
  let session = host.app_session()
  let fm = session.focus_manager()
  let a11y = session.a11y_tree()
  let c_scene = child_scene_ref.val
  let child_fg = child_focus_group_ref.val

  // 1. child_ctx automatically linked its passive focus group to scene_parent.
  assert_true(c_scene.is_valid())
  assert_true(child_fg.is_valid())
  assert_eq(fm.find_by_scene_node(c_scene), Some(child_fg))

  // 2. A11yTree::scene_node resolves button's linked SceneNodeId accurately.
  assert_eq(a11y.scene_node(btn_a11y_ref.val), Some(btn_scene_ref.val))

  // 3. When a focusable node shares c_scene (even at a higher slot), find_by_scene_node prefers it.
  show_override_ref.val.unwrap().set(true)
  ignore(host.render_frame().unwrap())
  let override_fid = focusable_override_ref.val
  assert_true(override_fid.is_valid())
  assert_true(override_fid.index() > child_fg.index())
  assert_eq(fm.find_by_scene_node(c_scene), Some(override_fid))

  // 4. Unmounting the focusable node falls back cleanly to child_ctx's passive group.
  show_override_ref.val.unwrap().set(false)
  ignore(host.render_frame().unwrap())
  assert_eq(fm.find_by_scene_node(c_scene), Some(child_fg))

  // 5. Real-world BoxBuilder::focusable(true) on the same scene node is also preferred over child_ctx's passive group.
  let box_focus_ref : Ref[@focus.FocusId] = Ref(@focus.FocusId::none())
  let box_child_fg_ref : Ref[@focus.FocusId] = Ref(@focus.FocusId::none())
  let box_scene_ref : Ref[@locus.SceneNodeId] = Ref(@locus.SceneNodeId::none())
  let host2 = @app.VirtualHost::new(width=300.0, height=200.0, ctx => {
    let panel = @app.box(ctx)
      ..style(
        @layout.flex_column().with_size(@layout.px(180.0), @layout.px(100.0)),
      )
      .handle()
    box_scene_ref.val = panel.scene_node()
    // Create child_ctx BEFORE enabling panel.focusable(true), and test passive group vs focusable box group.
    let sub = ctx.child_ctx(
      layout_parent=panel.layout_node(),
      scene_parent=panel.scene_node(),
    )
    box_child_fg_ref.val = sub.parent_focus()
    panel.focusable(true)
    box_focus_ref.val = panel.focus_group()
  })
  let fm2 = host2.app_session().focus_manager()
  assert_true(box_focus_ref.val.is_valid())
  assert_true(box_child_fg_ref.val.is_valid())
  assert_eq(
    fm2.find_by_scene_node(box_scene_ref.val),
    Some(box_focus_ref.val),
  )
  ignore(host2.close().unwrap())
  assert_true(host2.diagnostics().is_all_strictly_clean())

  ignore(host.close().unwrap())
  assert_eq(a11y.scene_node(btn_a11y_ref.val), None)
  assert_true(host.diagnostics().is_all_strictly_clean())
}
