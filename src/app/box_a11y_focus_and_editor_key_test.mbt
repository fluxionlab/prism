///|
test "M-01.2 REQ-04: BoxBuilder a11y/a11y_id/focusable bidirectional sync across call orders and explicit override protection" {
  let box_a_ref : Ref[@app.BoxBuilder?] = Ref(None)
  let box_b_ref : Ref[@app.BoxBuilder?] = Ref(None)
  let box_c_ref : Ref[@app.BoxBuilder?] = Ref(None)
  let box_d_ref : Ref[@app.BoxBuilder?] = Ref(None)
  let box_e_ref : Ref[@app.BoxBuilder?] = Ref(None)
  let box_f_ref : Ref[@app.BoxBuilder?] = Ref(None)
  let box_g_ref : Ref[@app.BoxBuilder?] = Ref(None)
  let custom_fid_ref : Ref[@focus.FocusId] = Ref(@focus.FocusId::none())

  let host = @app.VirtualHost::new(
    width=640.0,
    height=320.0,
    ctx => {
      @app.box(ctx)
      ..style(@layout.flex_column().with_size(@layout.px(640.0), @layout.px(320.0)))
      ..children(rctx => {
        // Order 1: .a11y() BEFORE .focusable(true)
        let box_a = @app.box(rctx)
          ..style(@layout.flex_row().with_size(@layout.px(120.0), @layout.px(24.0)))
          ..a11y(name="Order A")
          ..focusable(true)
          ..tab_index(-1)
          .handle()
        box_a_ref.val = Some(box_a)

        // Order 2: .a11y_id("..") BEFORE .focusable(true)
        let box_b = (@app.box(rctx)
          ..style(@layout.flex_row().with_size(@layout.px(120.0), @layout.px(24.0))))
          .a11y_id("panel-order-b")
          ..focusable(true)
          ..tab_index(-1)
          .handle()
        box_b_ref.val = Some(box_b)

        // Order 3: .focusable(true) BEFORE .a11y()
        let box_c = @app.box(rctx)
          ..style(@layout.flex_row().with_size(@layout.px(120.0), @layout.px(24.0)))
          ..focusable(true)
          ..tab_index(-1)
          ..a11y(name="Order C")
          .handle()
        box_c_ref.val = Some(box_c)

        // Order 4: .focusable(true) BEFORE .a11y_id("..")
        let box_d = (@app.box(rctx)
          ..style(@layout.flex_row().with_size(@layout.px(120.0), @layout.px(24.0)))
          ..focusable(true)
          ..tab_index(-1))
          .a11y_id("panel-order-d")
        box_d_ref.val = Some(box_d)

        // Explicit focus_node protection: subsequent focusable(true)/(false) must not override custom focus_node or its action_mask.
        let custom_fid = rctx.register_focus_node(key="custom_box_target")
        custom_fid_ref.val = custom_fid
        let box_e = @app.box(rctx)
          ..style(@layout.flex_row().with_size(@layout.px(120.0), @layout.px(24.0)))
          ..a11y(name="Explicit Focus", focus_node=custom_fid)
          ..focusable(true)
          ..tab_index(-1)
          .handle()
        box_e_ref.val = Some(box_e)

        // Explicit action_mask=0 BEFORE focusable(true): focus_node syncs, action_mask stays 0.
        let box_f = @app.box(rctx)
          ..style(@layout.flex_row().with_size(@layout.px(120.0), @layout.px(24.0)))
          ..a11y(name="Explicit Mask Zero", action_mask=0)
          ..focusable(true)
          ..tab_index(-1)
          .handle()
        box_f_ref.val = Some(box_f)

        // Explicit action_mask=PRESS AFTER focusable(true): focus_node binds, action_mask stays PRESS.
        let box_g = @app.box(rctx)
          ..style(@layout.flex_row().with_size(@layout.px(120.0), @layout.px(24.0)))
          ..focusable(true)
          ..tab_index(-1)
          ..a11y(
            name="Explicit Mask Press",
            action_mask=@a11y.A11Y_ACTION_MASK_PRESS,
          )
          .handle()
        box_g_ref.val = Some(box_g)
      })
      .mount()
    },
  )

  ignore(host.render_frame())
  let session = host.app_session()
  let a11y = session.a11y_tree()
  let fm = session.focus_manager()
  let box_a = box_a_ref.val.unwrap()
  let box_b = box_b_ref.val.unwrap()
  let box_c = box_c_ref.val.unwrap()
  let box_d = box_d_ref.val.unwrap()
  let box_e = box_e_ref.val.unwrap()
  let box_f = box_f_ref.val.unwrap()
  let box_g = box_g_ref.val.unwrap()
  let custom_fid = custom_fid_ref.val

  // 1. All 4 automatic orderings bind box_focus_group, expose A11Y_ACTION_MASK_FOCUS,
  //    sync A11Y_STATE_FOCUSED, and honor A11yAction::Focus identically.
  let auto_boxes = [box_a, box_b, box_c, box_d]
  for b in auto_boxes {
    let aid = b.a11y_node()
    assert_true(aid.is_valid())
    assert_eq(a11y.find_by_focus_node(b.focus_group()), Some(aid))
    let snap = a11y.published_snapshot(aid).unwrap()
    assert_eq(snap.action_mask, @a11y.A11Y_ACTION_MASK_FOCUS)

    ignore(
      host
      .send_event(
        @wire.HostEvent::A11yAction(
          node_id=aid.raw(),
          action=@a11y.A11Y_ACTION_TAG_FOCUS,
          text="",
        ),
      )
      .unwrap(),
    )
    assert_eq(fm.focused(), Some(b.focus_group()))
    assert_eq(a11y.focused_id(), aid)
    assert_true(a11y.published_snapshot(aid).unwrap().is_focused())
  }
  assert_eq(
    a11y.published_snapshot(box_b.a11y_node()).unwrap().identifier,
    "panel-order-b",
  )
  assert_eq(
    a11y.published_snapshot(box_d.a11y_node()).unwrap().identifier,
    "panel-order-d",
  )

  // 2. Calling focusable(false) withdraws automatic focus_node and A11Y_ACTION_MASK_FOCUS,
  //    and re-enabling focusable(true) restores them cleanly.
  box_a.focusable(false)
  box_c.focusable(false)
  ignore(host.render_frame())
  assert_eq(a11y.find_by_focus_node(box_a.focus_group()), None)
  assert_eq(a11y.find_by_focus_node(box_c.focus_group()), None)
  assert_eq(a11y.published_snapshot(box_a.a11y_node()).unwrap().action_mask, 0)
  assert_eq(a11y.published_snapshot(box_c.a11y_node()).unwrap().action_mask, 0)
  assert_true(fm.focus(box_b.focus_group()))
  ignore(
    host
    .send_event(
      @wire.HostEvent::A11yAction(
        node_id=box_a.a11y_node().raw(),
        action=@a11y.A11Y_ACTION_TAG_FOCUS,
        text="",
      ),
    )
    .unwrap(),
  )
  assert_eq(fm.focused(), Some(box_b.focus_group()))

  box_a.focusable(true)
  ignore(host.render_frame())
  assert_eq(
    a11y.find_by_focus_node(box_a.focus_group()),
    Some(box_a.a11y_node()),
  )
  assert_eq(
    a11y.published_snapshot(box_a.a11y_node()).unwrap().action_mask,
    @a11y.A11Y_ACTION_MASK_FOCUS,
  )
  ignore(
    host
    .send_event(
      @wire.HostEvent::A11yAction(
        node_id=box_a.a11y_node().raw(),
        action=@a11y.A11Y_ACTION_TAG_FOCUS,
        text="",
      ),
    )
    .unwrap(),
  )
  assert_eq(fm.focused(), Some(box_a.focus_group()))

  // 3. Explicit focus_node override protection across focusable(true) and focusable(false).
  assert_eq(a11y.find_by_focus_node(custom_fid), Some(box_e.a11y_node()))
  assert_eq(a11y.find_by_focus_node(box_e.focus_group()), None)
  assert_eq(
    a11y.published_snapshot(box_e.a11y_node()).unwrap().action_mask,
    @a11y.A11Y_ACTION_MASK_FOCUS,
  )
  ignore(
    host
    .send_event(
      @wire.HostEvent::A11yAction(
        node_id=box_e.a11y_node().raw(),
        action=@a11y.A11Y_ACTION_TAG_FOCUS,
        text="",
      ),
    )
    .unwrap(),
  )
  assert_eq(fm.focused(), Some(custom_fid))
  box_e.focusable(false)
  ignore(host.render_frame())
  assert_eq(a11y.find_by_focus_node(custom_fid), Some(box_e.a11y_node()))
  assert_eq(
    a11y.published_snapshot(box_e.a11y_node()).unwrap().action_mask,
    @a11y.A11Y_ACTION_MASK_FOCUS,
  )

  // 4. Explicit action_mask=0 protection (focus_node syncs for state, mask stays 0).
  assert_eq(
    a11y.find_by_focus_node(box_f.focus_group()),
    Some(box_f.a11y_node()),
  )
  assert_eq(a11y.published_snapshot(box_f.a11y_node()).unwrap().action_mask, 0)
  ignore(
    host
    .send_event(
      @wire.HostEvent::A11yAction(
        node_id=box_f.a11y_node().raw(),
        action=@a11y.A11Y_ACTION_TAG_FOCUS,
        text="",
      ),
    )
    .unwrap(),
  )
  assert_eq(fm.focused(), Some(custom_fid))
  assert_true(fm.focus(box_f.focus_group()))
  ignore(host.render_frame())
  assert_true(a11y.published_snapshot(box_f.a11y_node()).unwrap().is_focused())
  box_f.focusable(false)
  ignore(host.render_frame())
  assert_eq(a11y.find_by_focus_node(box_f.focus_group()), None)
  assert_eq(a11y.published_snapshot(box_f.a11y_node()).unwrap().action_mask, 0)

  // 5. Explicit action_mask=PRESS AFTER focusable(true) protection.
  assert_eq(
    a11y.find_by_focus_node(box_g.focus_group()),
    Some(box_g.a11y_node()),
  )
  assert_eq(
    a11y.published_snapshot(box_g.a11y_node()).unwrap().action_mask,
    @a11y.A11Y_ACTION_MASK_PRESS,
  )
  box_g.focusable(false)
  ignore(host.render_frame())
  assert_eq(a11y.find_by_focus_node(box_g.focus_group()), None)
  assert_eq(
    a11y.published_snapshot(box_g.a11y_node()).unwrap().action_mask,
    @a11y.A11Y_ACTION_MASK_PRESS,
  )

  box_a_ref.val = None
  box_b_ref.val = None
  box_c_ref.val = None
  box_d_ref.val = None
  box_e_ref.val = None
  box_f_ref.val = None
  box_g_ref.val = None
  ignore(host.close().unwrap())
  assert_true(host.diagnostics().is_all_strictly_clean())
}

///|
test "M-01.2 REQ-04: non-focusable button inside ScrollView preserves sibling TextEditor focus while decorative text, blank ScrollView area, and outside clicks focus box" {
  let panel_ref : Ref[@app.BoxBuilder?] = Ref(None)
  let outside_btn_ref : Ref[@app.ButtonBuilder?] = Ref(None)
  let direct_btn_ref : Ref[@app.ButtonBuilder?] = Ref(None)
  let scroll_btn_ref : Ref[@app.ButtonBuilder?] = Ref(None)
  let scroll_decor_scene_ref : Ref[@locus.SceneNodeId] = Ref(
    @locus.SceneNodeId::none(),
  )
  let scroll_blank_scene_ref : Ref[@locus.SceneNodeId] = Ref(
    @locus.SceneNodeId::none(),
  )
  let ed_focus_ref : Ref[@focus.FocusId] = Ref(@focus.FocusId::none())
  let direct_clicks : Ref[Int32] = Ref(0)
  let scroll_btn_clicks : Ref[Int32] = Ref(0)

  let host = @app.VirtualHost::new(
    width=800.0,
    height=480.0,
    ctx => {
      @app.box(ctx)
      ..style(
        @layout.flex_row()
        .with_size(@layout.px(800.0), @layout.px(480.0))
        .with_gap(@layout.lp_px(12.0), @layout.lp_px(12.0)),
      )
      ..children(rctx => {
        let b_out = @app.button(rctx, () => "Outside")
          ..style(
            @layout.flex_row().with_size(@layout.px(120.0), @layout.px(32.0)),
          )
          ..focusable(key="outside_btn")
          .handle()
        outside_btn_ref.val = Some(b_out)

        let panel = @app.box(rctx)
          ..style(
            @layout.flex_column()
            .with_size(@layout.px(600.0), @layout.px(440.0))
            .with_padding(@layout.edges_xy(12.0, 12.0))
            .with_gap(@layout.lp_px(8.0), @layout.lp_px(8.0)),
          )
          ..focusable(true)
          ..tab_index(-1)
          ..children(pctx => {
            let ed = @app.text_editor(
              pctx,
              initial_text="editing",
              config=@editor.EditorConfig::new(single_line=true),
              style=@editor.EditorViewStyle::new(
                box_style=@layout.flex_column().with_size(
                  @layout.px(260.0),
                  @layout.px(32.0),
                ),
              ),
              focused=false,
              a11y_name="Panel Editor",
            )
            ed_focus_ref.val = ed.focus_id

            // Non-focusable interactive button directly inside panel.
            let b_direct = @app.button(pctx, () => "Direct Action")
              ..style(
                @layout.flex_row().with_size(@layout.px(140.0), @layout.px(32.0)),
              )
              ..on_click(() => direct_clicks.val = direct_clicks.val + 1)
              .handle()
            direct_btn_ref.val = Some(b_direct)

            // ScrollView inside panel containing a non-focusable button, decorative text, and blank background.
            let sv_cfg = @widgets.ScrollViewConfig::new(
              viewport_width=540.0,
              viewport_height=260.0,
              content_width=Some(540.0),
              content_height=Some(400.0),
            )
            ignore(
              @app.scroll_view(pctx, config=sv_cfg, content=sctx => {
                let inner = @app.box(sctx)
                  ..style(
                    @layout.flex_column()
                    .with_size(@layout.px(540.0), @layout.px(400.0))
                    .with_padding(@layout.edges_xy(10.0, 10.0))
                    .with_gap(@layout.lp_px(10.0), @layout.lp_px(10.0)),
                  )
                  ..background(@locus.Color::from_rgb8(245, 247, 250))
                  ..children(cctx => {
                    let b_sv = @app.button(cctx, () => "Scroll Action")
                      ..style(
                        @layout.flex_row().with_size(
                          @layout.px(160.0),
                          @layout.px(32.0),
                        ),
                      )
                      ..on_click(() => {
                        scroll_btn_clicks.val = scroll_btn_clicks.val + 1
                      })
                      .handle()
                    scroll_btn_ref.val = Some(b_sv)

                    let decor = @app.static_text(cctx, "Scroll Decorative Text")
                      ..style(
                        @layout.flex_row().with_size(
                          @layout.px(240.0),
                          @layout.px(24.0),
                        ),
                      )
                      .handle()
                    scroll_decor_scene_ref.val = decor.scene_node()
                  })
                  .handle()
                scroll_blank_scene_ref.val = inner.scene_node()
              }).unwrap(),
            )
          })
          .handle()
        panel_ref.val = Some(panel)
      })
      .mount()
    },
  )

  ignore(host.render_frame())
  let session = host.app_session()
  let fm = session.focus_manager()
  let scene = session.scene_graph()
  let panel = panel_ref.val.unwrap()
  let outside_btn = outside_btn_ref.val.unwrap()
  let direct_btn = direct_btn_ref.val.unwrap()
  let scroll_btn = scroll_btn_ref.val.unwrap()

  let direct_btn_rect = @widgets.anchor_world_rect(
    scene,
    direct_btn.scene_node(),
  ).unwrap()
  let scroll_btn_rect = @widgets.anchor_world_rect(
    scene,
    scroll_btn.scene_node(),
  ).unwrap()
  let scroll_decor_rect = @widgets.anchor_world_rect(
    scene,
    scroll_decor_scene_ref.val,
  ).unwrap()
  let scroll_blank_rect = @widgets.anchor_world_rect(
    scene,
    scroll_blank_scene_ref.val,
  ).unwrap()

  let click_at = (x : Double, y : Double) => {
    ignore(
      host
      .send_event(
        @wire.HostEvent::PointerDown(
          pointer_id=0,
          x~,
          y~,
          button=@locus.MouseButton::Left,
          modifiers=0,
          click_count=1,
        ),
      )
      .unwrap(),
    )
    ignore(
      host
      .send_event(
        @wire.HostEvent::PointerUp(
          pointer_id=0,
          x~,
          y~,
          button=@locus.MouseButton::Left,
          modifiers=0,
          click_count=0,
        ),
      )
      .unwrap(),
    )
  }

  // 1. Focus inside panel on sibling TextEditor: clicking non-focusable button inside ScrollView
  //    must keep TextEditor focused and still fire on_click.
  assert_true(fm.focus(ed_focus_ref.val))
  click_at(scroll_btn_rect.min_x() + 10.0, scroll_btn_rect.min_y() + 10.0)
  assert_eq(fm.focused(), Some(ed_focus_ref.val))
  assert_eq(scroll_btn_clicks.val, 1)

  // Clicking non-focusable direct button inside panel also preserves TextEditor focus.
  click_at(direct_btn_rect.min_x() + 10.0, direct_btn_rect.min_y() + 10.0)
  assert_eq(fm.focused(), Some(ed_focus_ref.val))
  assert_eq(direct_clicks.val, 1)

  // 2. Clicking decorative static_text inside ScrollView moves focus to panel.focus_group().
  click_at(scroll_decor_rect.min_x() + 10.0, scroll_decor_rect.min_y() + 10.0)
  assert_eq(fm.focused(), Some(panel.focus_group()))

  // 3. Clicking blank background inside ScrollView (below decorative text, within visible viewport)
  //    moves focus from TextEditor to panel.focus_group().
  assert_true(fm.focus(ed_focus_ref.val))
  click_at(scroll_blank_rect.min_x() + 40.0, scroll_decor_rect.max_y() + 40.0)
  assert_eq(fm.focused(), Some(panel.focus_group()))

  // 4. Focus OUTSIDE panel: clicking non-focusable button inside ScrollView moves focus INTO panel
  //    and still invokes button click.
  assert_true(fm.focus(outside_btn.focus_node()))
  click_at(scroll_btn_rect.min_x() + 10.0, scroll_btn_rect.min_y() + 10.0)
  assert_eq(fm.focused(), Some(panel.focus_group()))
  assert_eq(scroll_btn_clicks.val, 2)

  // Focus OUTSIDE panel: clicking decorative text inside ScrollView moves focus INTO panel.
  assert_true(fm.focus(outside_btn.focus_node()))
  click_at(scroll_decor_rect.min_x() + 10.0, scroll_decor_rect.min_y() + 10.0)
  assert_eq(fm.focused(), Some(panel.focus_group()))

  // No focus (focused() == None): clicking non-focusable button inside ScrollView moves focus INTO panel.
  ignore(fm.clear_focus())
  assert_eq(fm.focused(), None)
  click_at(scroll_btn_rect.min_x() + 10.0, scroll_btn_rect.min_y() + 10.0)
  assert_eq(fm.focused(), Some(panel.focus_group()))
  assert_eq(scroll_btn_clicks.val, 3)

  panel_ref.val = None
  outside_btn_ref.val = None
  direct_btn_ref.val = None
  scroll_btn_ref.val = None
  ignore(host.close().unwrap())
  assert_true(host.diagnostics().is_all_strictly_clean())
}

///|
test "M-01.2 REQ-05 (MoonBit): query_interaction_state synthesizes stable distinct focused_key for keyless editors without mutating FocusManager::node_key" {
  let ed_a_focus : Ref[@focus.FocusId] = Ref(@focus.FocusId::none())
  let ed_a_scene : Ref[@locus.SceneNodeId] = Ref(@locus.SceneNodeId::none())
  let ed_b_focus : Ref[@focus.FocusId] = Ref(@focus.FocusId::none())
  let ed_b_scene : Ref[@locus.SceneNodeId] = Ref(@locus.SceneNodeId::none())
  let ed_explicit_focus : Ref[@focus.FocusId] = Ref(@focus.FocusId::none())
  let ed_ro_focus : Ref[@focus.FocusId] = Ref(@focus.FocusId::none())
  let btn_nokey_focus : Ref[@focus.FocusId] = Ref(@focus.FocusId::none())

  let host = @app.VirtualHost::new(
    width=480.0,
    height=320.0,
    ctx => {
      @app.box(ctx)
      ..style(
        @layout.flex_column()
        .with_size(@layout.px(480.0), @layout.px(320.0))
        .with_gap(@layout.lp_px(8.0), @layout.lp_px(8.0)),
      )
      ..children(rctx => {
        let ed_a = @app.text_editor(
          rctx,
          initial_text="alpha",
          config=@editor.EditorConfig::new(single_line=true),
          style=@editor.EditorViewStyle::new(
            box_style=@layout.flex_column().with_size(
              @layout.px(240.0),
              @layout.px(32.0),
            ),
          ),
          focused=false,
          a11y_name="Keyless Editor A",
        )
        ed_a_focus.val = ed_a.focus_id
        ed_a_scene.val = ed_a.view.scene_root()

        let ed_b = @app.text_editor(
          rctx,
          initial_text="beta",
          config=@editor.EditorConfig::new(single_line=true),
          style=@editor.EditorViewStyle::new(
            box_style=@layout.flex_column().with_size(
              @layout.px(240.0),
              @layout.px(32.0),
            ),
          ),
          focused=false,
          a11y_name="Keyless Editor B",
        )
        ed_b_focus.val = ed_b.focus_id
        ed_b_scene.val = ed_b.view.scene_root()

        let ed_exp = @app.text_editor(
          rctx,
          initial_text="gamma",
          config=@editor.EditorConfig::new(single_line=true),
          style=@editor.EditorViewStyle::new(
            box_style=@layout.flex_column().with_size(
              @layout.px(240.0),
              @layout.px(32.0),
            ),
          ),
          focus_key="explicit-ed",
          focused=false,
          a11y_name="Explicit Key Editor",
        )
        ed_explicit_focus.val = ed_exp.focus_id

        let ed_ro = @app.text_editor(
          rctx,
          initial_text="readonly",
          config=@editor.EditorConfig::new(single_line=true, read_only=true),
          style=@editor.EditorViewStyle::new(
            box_style=@layout.flex_column().with_size(
              @layout.px(240.0),
              @layout.px(32.0),
            ),
          ),
          focused=false,
          a11y_name="Keyless Readonly Editor",
        )
        ed_ro_focus.val = ed_ro.focus_id

        let btn = @app.button(rctx, () => "Keyless Button")
          ..style(
            @layout.flex_row().with_size(@layout.px(160.0), @layout.px(32.0)),
          )
          ..focusable()
          .handle()
        btn_nokey_focus.val = btn.focus_node()
      })
      .mount()
    },
  )

  ignore(host.render_frame())
  let session = host.app_session()
  let fm = session.focus_manager()
  let scene = session.scene_graph()

  // 1. Unfocused state strictly yields empty focused_key and has_focused_editor == false.
  let st_init = host.query_interaction_state()
  assert_eq(st_init.focused_key, "")
  assert_false(st_init.has_focused_editor)

  // 2. Click keyless editor A -> synthetic stable focused_key; FocusManager::node_key stays None.
  let rect_a = @widgets.anchor_world_rect(scene, ed_a_scene.val).unwrap()
  let rect_b = @widgets.anchor_world_rect(scene, ed_b_scene.val).unwrap()
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerDown(
        pointer_id=0,
        x=rect_a.min_x() + 10.0,
        y=rect_a.min_y() + 10.0,
        button=@locus.MouseButton::Left,
        modifiers=0,
        click_count=1,
      ),
    )
    .unwrap(),
  )
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerUp(
        pointer_id=0,
        x=rect_a.min_x() + 10.0,
        y=rect_a.min_y() + 10.0,
        button=@locus.MouseButton::Left,
        modifiers=0,
        click_count=0,
      ),
    )
    .unwrap(),
  )
  assert_eq(fm.focused(), Some(ed_a_focus.val))
  assert_eq(fm.node_key(ed_a_focus.val), None)
  let st_a1 = host.query_interaction_state()
  assert_true(st_a1.has_focused_editor)
  assert_true(st_a1.focused_key.length() > 0)
  assert_true(st_a1.focused_key.has_prefix("__prism_editor_"))

  // Stable across repeated queries and IME pre-edit state.
  ignore(
    host
    .send_event(
      @wire.HostEvent::ImeSetMarkedText(
        text="nihao",
        sub_sel_start=5,
        sub_sel_len=0,
        rep_start=-1,
        rep_len=0,
      ),
    )
    .unwrap(),
  )
  let st_a2 = host.query_interaction_state()
  assert_true(st_a2.has_focused_editor)
  assert_true(st_a2.has_marked_text)
  assert_eq(st_a2.focused_key, st_a1.focused_key)

  // 3. Direct click onto keyless editor B -> has_focused_editor stays true (1 -> 1),
  //    but focused_key changes to a distinct synthetic key; FocusManager::node_key stays None.
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerDown(
        pointer_id=0,
        x=rect_b.min_x() + 10.0,
        y=rect_b.min_y() + 10.0,
        button=@locus.MouseButton::Left,
        modifiers=0,
        click_count=1,
      ),
    )
    .unwrap(),
  )
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerUp(
        pointer_id=0,
        x=rect_b.min_x() + 10.0,
        y=rect_b.min_y() + 10.0,
        button=@locus.MouseButton::Left,
        modifiers=0,
        click_count=0,
      ),
    )
    .unwrap(),
  )
  assert_eq(fm.focused(), Some(ed_b_focus.val))
  assert_eq(fm.node_key(ed_b_focus.val), None)
  let st_b = host.query_interaction_state()
  assert_true(st_b.has_focused_editor)
  assert_true(st_b.focused_key.length() > 0)
  assert_true(st_b.focused_key.has_prefix("__prism_editor_"))
  assert_true(st_b.focused_key != st_a1.focused_key)

  // 4. Explicit focus_key editor preserves its explicit key verbatim.
  assert_true(fm.focus(ed_explicit_focus.val))
  assert_eq(fm.node_key(ed_explicit_focus.val), Some("explicit-ed"))
  let st_exp = host.query_interaction_state()
  assert_true(st_exp.has_focused_editor)
  assert_eq(st_exp.focused_key, "explicit-ed")

  // 5. Keyless read-only editor: has_focused_editor == false, node_key == None, synthetic key distinct.
  assert_true(fm.focus(ed_ro_focus.val))
  assert_eq(fm.node_key(ed_ro_focus.val), None)
  let st_ro = host.query_interaction_state()
  assert_false(st_ro.has_focused_editor)
  assert_true(st_ro.focused_key.has_prefix("__prism_editor_"))
  assert_true(st_ro.focused_key != st_a1.focused_key)
  assert_true(st_ro.focused_key != st_b.focused_key)

  // 6. Keyless non-editor focus node still produces empty focused_key.
  assert_true(fm.focus(btn_nokey_focus.val))
  assert_eq(fm.node_key(btn_nokey_focus.val), None)
  let st_btn = host.query_interaction_state()
  assert_false(st_btn.has_focused_editor)
  assert_eq(st_btn.focused_key, "")

  // 7. Blur -> focused_key strictly returns "".
  ignore(fm.clear_focus())
  let st_blur = host.query_interaction_state()
  assert_false(st_blur.has_focused_editor)
  assert_eq(st_blur.focused_key, "")

  ignore(host.close().unwrap())
  assert_true(host.diagnostics().is_all_strictly_clean())
}

///|
test "REQ-04: standalone VirtualList, VirtualTable, and VirtualTree passive wheel roots focus outer BoxBuilder while row buttons preserve TextEditor focus" {
  let click_host = (host : @app.VirtualHost, x : Double, y : Double) => {
    ignore(
      host
      .send_event(
        @wire.HostEvent::PointerDown(
          pointer_id=0,
          x~,
          y~,
          button=@locus.MouseButton::Left,
          modifiers=0,
          click_count=1,
        ),
      )
      .unwrap(),
    )
    ignore(
      host
      .send_event(
        @wire.HostEvent::PointerUp(
          pointer_id=0,
          x~,
          y~,
          button=@locus.MouseButton::Left,
          modifiers=0,
          click_count=0,
        ),
      )
      .unwrap(),
    )
  }

  // 1. Standalone VirtualList inside focusable(true) BoxBuilder
  {
    let panel_ref : Ref[@app.BoxBuilder?] = Ref(None)
    let ed_focus_ref : Ref[@focus.FocusId] = Ref(@focus.FocusId::none())
    let vl_scene_ref : Ref[@locus.SceneNodeId] = Ref(@locus.SceneNodeId::none())
    let row_btn_scene_ref : Ref[@locus.SceneNodeId] = Ref(
      @locus.SceneNodeId::none(),
    )
    let row_decor_scene_ref : Ref[@locus.SceneNodeId] = Ref(
      @locus.SceneNodeId::none(),
    )
    let row_btn_clicks : Ref[Int32] = Ref(0)

    let host = @app.VirtualHost::new(
      width=640.0,
      height=420.0,
      ctx => {
        let panel = @app.box(ctx)
          ..style(
            @layout.flex_column()
            .with_size(@layout.px(600.0), @layout.px(400.0))
            .with_padding(@layout.edges_xy(12.0, 12.0))
            .with_gap(@layout.lp_px(8.0), @layout.lp_px(8.0)),
          )
          ..focusable(true)
          ..tab_index(-1)
          ..children(pctx => {
            let ed = @app.text_editor(
              pctx,
              initial_text="list-ed",
              config=@editor.EditorConfig::new(single_line=true),
              style=@editor.EditorViewStyle::new(
                box_style=@layout.flex_column().with_size(
                  @layout.px(240.0),
                  @layout.px(32.0),
                ),
              ),
              focused=true,
              a11y_name="List Panel Editor",
            )
            ed_focus_ref.val = ed.focus_id

            let items = pctx
              .scope()
              .with_scope(() => @delta.rx_list(pctx.runtime(), [0]))
            let vl = @app.virtual_list(
              pctx,
              items,
              config=@virtual.VirtualListConfig::new(
                viewport_width=520.0,
                viewport_height=240.0,
                default_row_height=40.0,
              ),
              key_of=x => x,
              render_row=r => {
                let rview = pctx.child_ctx(
                  layout_parent=r.row_layout,
                  scene_parent=r.row_scene,
                  scope=r.scope,
                )
                @app.box(rview)
                ..style(
                  @layout.flex_row()
                  .with_size(@layout.px(520.0), @layout.px(40.0))
                  .with_gap(@layout.lp_px(12.0), @layout.lp_px(12.0)),
                )
                ..children(inner => {
                  let btn = @app.button(inner, () => "Row Action")
                    ..style(
                      @layout.flex_row().with_size(
                        @layout.px(120.0),
                        @layout.px(32.0),
                      ),
                    )
                    ..on_click(() => {
                      row_btn_clicks.val = row_btn_clicks.val + 1
                    })
                    .handle()
                  row_btn_scene_ref.val = btn.scene_node()
                  let decor = @app.static_text(inner, "Row Decorative")
                    ..style(
                      @layout.flex_row().with_size(
                        @layout.px(160.0),
                        @layout.px(24.0),
                      ),
                    )
                    .handle()
                  row_decor_scene_ref.val = decor.scene_node()
                })
                .mount()
              },
            ).unwrap()
            vl_scene_ref.val = vl.viewport_scene()
          })
          .handle()
        panel_ref.val = Some(panel)
      },
    )

    ignore(host.render_frame())
    let fm = host.app_session().focus_manager()
    let scene = host.app_session().scene_graph()
    let panel = panel_ref.val.unwrap()
    let btn_rect = @widgets.anchor_world_rect(scene, row_btn_scene_ref.val).unwrap()
    let decor_rect = @widgets.anchor_world_rect(scene, row_decor_scene_ref.val).unwrap()
    let vl_rect = @widgets.anchor_world_rect(scene, vl_scene_ref.val).unwrap()

    // Clicking non-focusable button inside row preserves TextEditor focus.
    assert_eq(fm.focused(), Some(ed_focus_ref.val))
    click_host(host, btn_rect.min_x() + 10.0, btn_rect.min_y() + 10.0)
    assert_eq(fm.focused(), Some(ed_focus_ref.val))
    assert_eq(row_btn_clicks.val, 1)

    // Clicking decorative text inside row moves focus to outer panel.
    click_host(host, decor_rect.min_x() + 10.0, decor_rect.min_y() + 10.0)
    assert_eq(fm.focused(), Some(panel.focus_group()))

    // Clicking blank area of VirtualList viewport moves focus from TextEditor to outer panel.
    assert_true(fm.focus(ed_focus_ref.val))
    click_host(host, vl_rect.min_x() + 40.0, vl_rect.max_y() - 20.0)
    assert_eq(fm.focused(), Some(panel.focus_group()))

    panel_ref.val = None
    ignore(host.close().unwrap())
    assert_true(host.diagnostics().is_all_strictly_clean())
  }

  // 2. Standalone VirtualTable inside focusable(true) BoxBuilder
  {
    let panel_ref : Ref[@app.BoxBuilder?] = Ref(None)
    let ed_focus_ref : Ref[@focus.FocusId] = Ref(@focus.FocusId::none())
    let vt_scene_ref : Ref[@locus.SceneNodeId] = Ref(@locus.SceneNodeId::none())
    let cell_btn_scene_ref : Ref[@locus.SceneNodeId] = Ref(
      @locus.SceneNodeId::none(),
    )
    let cell_decor_scene_ref : Ref[@locus.SceneNodeId] = Ref(
      @locus.SceneNodeId::none(),
    )
    let cell_btn_clicks : Ref[Int32] = Ref(0)

    let host = @app.VirtualHost::new(
      width=640.0,
      height=420.0,
      ctx => {
        let panel = @app.box(ctx)
          ..style(
            @layout.flex_column()
            .with_size(@layout.px(600.0), @layout.px(400.0))
            .with_padding(@layout.edges_xy(12.0, 12.0))
            .with_gap(@layout.lp_px(8.0), @layout.lp_px(8.0)),
          )
          ..focusable(true)
          ..tab_index(-1)
          ..children(pctx => {
            let ed = @app.text_editor(
              pctx,
              initial_text="table-ed",
              config=@editor.EditorConfig::new(single_line=true),
              style=@editor.EditorViewStyle::new(
                box_style=@layout.flex_column().with_size(
                  @layout.px(240.0),
                  @layout.px(32.0),
                ),
              ),
              focused=true,
              a11y_name="Table Panel Editor",
            )
            ed_focus_ref.val = ed.focus_id

            let items = pctx
              .scope()
              .with_scope(() => @delta.rx_list(pctx.runtime(), [0]))
            let vt = @app.virtual_table(
              pctx,
              items,
              columns=[
                @virtual.TableColumn::new(id="action", title="Action", width=180.0),
                @virtual.TableColumn::new(id="label", title="Label", width=220.0),
              ],
              config=@virtual.VirtualTableConfig::new(
                viewport_width=520.0,
                viewport_height=240.0,
                header_height=28.0,
                default_row_height=40.0,
              ),
              key_of=x => x,
              render_cell=c => {
                let cview = pctx.child_ctx(
                  layout_parent=c.cell_layout,
                  scene_parent=c.cell_scene,
                  scope=c.scope,
                )
                if c.column_index == 0 {
                  let btn = @app.button(cview, () => "Cell Action")
                    ..style(
                      @layout.flex_row().with_size(
                        @layout.px(120.0),
                        @layout.px(32.0),
                      ),
                    )
                    ..on_click(() => {
                      cell_btn_clicks.val = cell_btn_clicks.val + 1
                    })
                    .handle()
                  cell_btn_scene_ref.val = btn.scene_node()
                } else {
                  let decor = @app.static_text(cview, "Cell Decorative")
                    ..style(
                      @layout.flex_row().with_size(
                        @layout.px(160.0),
                        @layout.px(24.0),
                      ),
                    )
                    .handle()
                  cell_decor_scene_ref.val = decor.scene_node()
                }
              },
            ).unwrap()
            vt_scene_ref.val = vt.root_scene()
          })
          .handle()
        panel_ref.val = Some(panel)
      },
    )

    ignore(host.render_frame())
    let fm = host.app_session().focus_manager()
    let scene = host.app_session().scene_graph()
    let panel = panel_ref.val.unwrap()
    let btn_rect = @widgets.anchor_world_rect(scene, cell_btn_scene_ref.val).unwrap()
    let decor_rect = @widgets.anchor_world_rect(scene, cell_decor_scene_ref.val).unwrap()
    let vt_rect = @widgets.anchor_world_rect(scene, vt_scene_ref.val).unwrap()

    assert_eq(fm.focused(), Some(ed_focus_ref.val))
    click_host(host, btn_rect.min_x() + 10.0, btn_rect.min_y() + 10.0)
    assert_eq(fm.focused(), Some(ed_focus_ref.val))
    assert_eq(cell_btn_clicks.val, 1)

    click_host(host, decor_rect.min_x() + 10.0, decor_rect.min_y() + 10.0)
    assert_eq(fm.focused(), Some(panel.focus_group()))

    assert_true(fm.focus(ed_focus_ref.val))
    click_host(host, vt_rect.min_x() + 40.0, vt_rect.max_y() - 20.0)
    assert_eq(fm.focused(), Some(panel.focus_group()))

    panel_ref.val = None
    ignore(host.close().unwrap())
    assert_true(host.diagnostics().is_all_strictly_clean())
  }

  // 3. Standalone VirtualTree inside focusable(true) BoxBuilder
  {
    let panel_ref : Ref[@app.BoxBuilder?] = Ref(None)
    let ed_focus_ref : Ref[@focus.FocusId] = Ref(@focus.FocusId::none())
    let vtree_scene_ref : Ref[@locus.SceneNodeId] = Ref(
      @locus.SceneNodeId::none(),
    )
    let tree_btn_scene_ref : Ref[@locus.SceneNodeId] = Ref(
      @locus.SceneNodeId::none(),
    )
    let tree_decor_scene_ref : Ref[@locus.SceneNodeId] = Ref(
      @locus.SceneNodeId::none(),
    )
    let tree_btn_clicks : Ref[Int32] = Ref(0)

    let host = @app.VirtualHost::new(
      width=640.0,
      height=420.0,
      ctx => {
        let panel = @app.box(ctx)
          ..style(
            @layout.flex_column()
            .with_size(@layout.px(600.0), @layout.px(400.0))
            .with_padding(@layout.edges_xy(12.0, 12.0))
            .with_gap(@layout.lp_px(8.0), @layout.lp_px(8.0)),
          )
          ..focusable(true)
          ..tab_index(-1)
          ..children(pctx => {
            let ed = @app.text_editor(
              pctx,
              initial_text="tree-ed",
              config=@editor.EditorConfig::new(single_line=true),
              style=@editor.EditorViewStyle::new(
                box_style=@layout.flex_column().with_size(
                  @layout.px(240.0),
                  @layout.px(32.0),
                ),
              ),
              focused=true,
              a11y_name="Tree Panel Editor",
            )
            ed_focus_ref.val = ed.focus_id

            let vtree = @app.virtual_tree(
              pctx,
              roots=[@virtual.TreeNodeInput::new(key=0, data="Root")],
              config=@virtual.VirtualTreeConfig::new(
                viewport_width=520.0,
                viewport_height=240.0,
                default_row_height=40.0,
              ),
              render_row=r => {
                let rview = pctx.child_ctx(
                  layout_parent=r.content_layout,
                  scene_parent=r.content_scene,
                  scope=r.scope,
                )
                @app.box(rview)
                ..style(
                  @layout.flex_row()
                  .with_size(@layout.px(480.0), @layout.px(40.0))
                  .with_gap(@layout.lp_px(12.0), @layout.lp_px(12.0)),
                )
                ..children(inner => {
                  let btn = @app.button(inner, () => "Tree Action")
                    ..style(
                      @layout.flex_row().with_size(
                        @layout.px(120.0),
                        @layout.px(32.0),
                      ),
                    )
                    ..on_click(() => {
                      tree_btn_clicks.val = tree_btn_clicks.val + 1
                    })
                    .handle()
                  tree_btn_scene_ref.val = btn.scene_node()
                  let decor = @app.static_text(inner, "Tree Decorative")
                    ..style(
                      @layout.flex_row().with_size(
                        @layout.px(160.0),
                        @layout.px(24.0),
                      ),
                    )
                    .handle()
                  tree_decor_scene_ref.val = decor.scene_node()
                })
                .mount()
              },
            ).unwrap()
            vtree_scene_ref.val = vtree.viewport_scene()
          })
          .handle()
        panel_ref.val = Some(panel)
      },
    )

    ignore(host.render_frame())
    let fm = host.app_session().focus_manager()
    let scene = host.app_session().scene_graph()
    let panel = panel_ref.val.unwrap()
    let btn_rect = @widgets.anchor_world_rect(scene, tree_btn_scene_ref.val).unwrap()
    let decor_rect = @widgets.anchor_world_rect(scene, tree_decor_scene_ref.val).unwrap()
    let vtree_rect = @widgets.anchor_world_rect(scene, vtree_scene_ref.val).unwrap()

    assert_eq(fm.focused(), Some(ed_focus_ref.val))
    click_host(host, btn_rect.min_x() + 10.0, btn_rect.min_y() + 10.0)
    assert_eq(fm.focused(), Some(ed_focus_ref.val))
    assert_eq(tree_btn_clicks.val, 1)

    click_host(host, decor_rect.min_x() + 10.0, decor_rect.min_y() + 10.0)
    assert_eq(fm.focused(), Some(panel.focus_group()))

    assert_true(fm.focus(ed_focus_ref.val))
    click_host(host, vtree_rect.min_x() + 40.0, vtree_rect.max_y() - 20.0)
    assert_eq(fm.focused(), Some(panel.focus_group()))

    panel_ref.val = None
    ignore(host.close().unwrap())
    assert_true(host.diagnostics().is_all_strictly_clean())
  }

  // 4. Negative control: wheel_scroll=false does NOT exempt custom listener on viewport_scene
  {
    let ed_focus_ref : Ref[@focus.FocusId] = Ref(@focus.FocusId::none())
    let vl_scene_ref : Ref[@locus.SceneNodeId] = Ref(@locus.SceneNodeId::none())
    let custom_down_hits : Ref[Int32] = Ref(0)

    let host = @app.VirtualHost::new(
      width=640.0,
      height=420.0,
      ctx => {
        @app.box(ctx)
        ..style(
          @layout.flex_column()
          .with_size(@layout.px(600.0), @layout.px(400.0))
          .with_padding(@layout.edges_xy(12.0, 12.0))
          .with_gap(@layout.lp_px(8.0), @layout.lp_px(8.0)),
        )
        ..focusable(true)
        ..tab_index(-1)
        ..children(pctx => {
          let ed = @app.text_editor(
            pctx,
            initial_text="no-wheel-ed",
            config=@editor.EditorConfig::new(single_line=true),
            style=@editor.EditorViewStyle::new(
              box_style=@layout.flex_column().with_size(
                @layout.px(240.0),
                @layout.px(32.0),
              ),
            ),
            focused=true,
            a11y_name="No Wheel Editor",
          )
          ed_focus_ref.val = ed.focus_id

          let items = pctx
            .scope()
            .with_scope(() => @delta.rx_list(pctx.runtime(), [0]))
          let vl = @app.virtual_list(
            pctx,
            items,
            config=@virtual.VirtualListConfig::new(
              viewport_width=520.0,
              viewport_height=200.0,
              default_row_height=32.0,
            ),
            wheel_scroll=false,
            key_of=x => x,
            render_row=r => {
              let rview = pctx.child_ctx(
                layout_parent=r.row_layout,
                scene_parent=r.row_scene,
                scope=r.scope,
              )
              @app.static_text(rview, "Item")
              ..style(
                @layout.flex_row().with_size(@layout.px(120.0), @layout.px(24.0)),
              )
              .mount()
            },
          ).unwrap()
          vl_scene_ref.val = vl.viewport_scene()
          ignore(
            pctx
            .pointer_router()
            .on(
              vl.viewport_scene(),
              @locus.PointerEventKind::Down,
              _ => custom_down_hits.val = custom_down_hits.val + 1,
              scope=vl.scope(),
            ),
          )
        })
        .mount()
      },
    )

    ignore(host.render_frame())
    let fm = host.app_session().focus_manager()
    let scene = host.app_session().scene_graph()
    let vl_rect = @widgets.anchor_world_rect(scene, vl_scene_ref.val).unwrap()

    assert_eq(fm.focused(), Some(ed_focus_ref.val))
    click_host(host, vl_rect.min_x() + 40.0, vl_rect.min_y() + 10.0)
    assert_eq(custom_down_hits.val, 1)
    assert_eq(fm.focused(), Some(ed_focus_ref.val))

    ignore(host.close().unwrap())
    assert_true(host.diagnostics().is_all_strictly_clean())
  }
}

///|
test "REQ-05 (MoonBit): query_interaction_state falls back to synthetic editor key when focus_key is explicit empty string" {
  let ed_a_focus : Ref[@focus.FocusId] = Ref(@focus.FocusId::none())
  let ed_b_focus : Ref[@focus.FocusId] = Ref(@focus.FocusId::none())
  let ed_ro_focus : Ref[@focus.FocusId] = Ref(@focus.FocusId::none())
  let btn_empty_focus : Ref[@focus.FocusId] = Ref(@focus.FocusId::none())

  let host = @app.VirtualHost::new(
    width=480.0,
    height=280.0,
    ctx => {
      @app.box(ctx)
      ..style(
        @layout.flex_column()
        .with_size(@layout.px(480.0), @layout.px(280.0))
        .with_gap(@layout.lp_px(8.0), @layout.lp_px(8.0)),
      )
      ..children(rctx => {
        let ed_a = @app.text_editor(
          rctx,
          initial_text="a",
          config=@editor.EditorConfig::new(single_line=true),
          focus_key="",
          focused=false,
          a11y_name="Empty Key Editor A",
        )
        ed_a_focus.val = ed_a.focus_id

        let ed_b = @app.text_editor(
          rctx,
          initial_text="b",
          config=@editor.EditorConfig::new(single_line=true),
          focus_key="",
          focused=false,
          a11y_name="Empty Key Editor B",
        )
        ed_b_focus.val = ed_b.focus_id

        let ed_ro = @app.text_editor(
          rctx,
          initial_text="ro",
          config=@editor.EditorConfig::new(single_line=true, read_only=true),
          focus_key="",
          focused=false,
          a11y_name="Empty Key Readonly Editor",
        )
        ed_ro_focus.val = ed_ro.focus_id

        let btn = @app.button(rctx, () => "Empty Key Button")
          ..style(
            @layout.flex_row().with_size(@layout.px(160.0), @layout.px(32.0)),
          )
          ..focusable(key="")
          .handle()
        btn_empty_focus.val = btn.focus_node()
      })
      .mount()
    },
  )

  ignore(host.render_frame())
  let fm = host.app_session().focus_manager()

  assert_true(fm.focus(ed_a_focus.val))
  assert_eq(fm.node_key(ed_a_focus.val), Some(""))
  let st_a = host.query_interaction_state()
  assert_true(st_a.has_focused_editor)
  assert_true(st_a.focused_key.has_prefix("__prism_editor_"))

  assert_true(fm.focus(ed_b_focus.val))
  assert_eq(fm.node_key(ed_b_focus.val), Some(""))
  let st_b = host.query_interaction_state()
  assert_true(st_b.has_focused_editor)
  assert_true(st_b.focused_key.has_prefix("__prism_editor_"))
  assert_true(st_b.focused_key != st_a.focused_key)

  assert_true(fm.focus(ed_ro_focus.val))
  assert_eq(fm.node_key(ed_ro_focus.val), Some(""))
  let st_ro = host.query_interaction_state()
  assert_false(st_ro.has_focused_editor)
  assert_true(st_ro.focused_key.has_prefix("__prism_editor_"))
  assert_true(st_ro.focused_key != st_a.focused_key)
  assert_true(st_ro.focused_key != st_b.focused_key)

  assert_true(fm.focus(btn_empty_focus.val))
  assert_eq(fm.node_key(btn_empty_focus.val), Some(""))
  let st_btn = host.query_interaction_state()
  assert_false(st_btn.has_focused_editor)
  assert_eq(st_btn.focused_key, "")

  ignore(fm.clear_focus())
  let st_blur = host.query_interaction_state()
  assert_false(st_blur.has_focused_editor)
  assert_eq(st_blur.focused_key, "")

  ignore(host.close().unwrap())
  assert_true(host.diagnostics().is_all_strictly_clean())
}
