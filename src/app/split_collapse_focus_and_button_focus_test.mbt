///|
test "REQ-02: @app.split_pane First-mode collapse fallback blur, Tab ring exclusion, and expand refocus inside on_change" {
  let sp_ref : Ref[@widgets.SplitPane?] = Ref(None)
  let ed_a_focus_ref : Ref[@focus.FocusId] = Ref(@focus.FocusId::none())
  let ed_b_focus_ref : Ref[@focus.FocusId] = Ref(@focus.FocusId::none())
  let fm_ref : Ref[@focus.FocusManager?] = Ref(None)
  let ed_a_blur_count : Ref[Int32] = Ref(0)
  let focused_during_collapse : Ref[@focus.FocusId?] = Ref(None)
  let resizing_during_collapse : Ref[Bool] = Ref(false)
  let refocus_succeeded_during_expand : Ref[Bool] = Ref(false)
  let resizing_during_expand : Ref[Bool] = Ref(false)

  let host = @app.VirtualHost::new(width=600.0, height=300.0, ctx => {
    fm_ref.val = Some(ctx.focus_manager())
    let sp = @app.split_pane(
      ctx,
      config=@widgets.SplitPaneConfig::new(
        direction=@widgets.SplitDirection::Horizontal,
        width=600.0,
        height=300.0,
        initial_size=200.0,
        min_first=80.0,
        min_second=120.0,
        divider_size=6.0,
        collapse_threshold=Some(40.0),
        sized_pane=@widgets.SplitSizedPane::First,
      ),
      on_change=Some(g => {
        let fm = fm_ref.val.unwrap()
        let s = sp_ref.val.unwrap()
        if g.collapsed {
          focused_during_collapse.val = fm.focused()
          resizing_during_collapse.val = s.is_user_resizing()
        } else if s.is_user_resizing() {
          resizing_during_expand.val = true
          refocus_succeeded_during_expand.val = fm.focus(ed_a_focus_ref.val)
        }
      }),
      pane_a=left => {
        let ed_a = @app.text_editor(
          left,
          initial_text="left",
          config=@editor.EditorConfig::new(single_line=true),
          style=@editor.EditorViewStyle::new(
            box_style=@layout.flex_column().with_size(
              @layout.px(160.0),
              @layout.px(32.0),
            ),
          ),
          focused=true,
          a11y_name="Left Editor",
        )
        ed_a_focus_ref.val = ed_a.focus_id
        ignore(
          left.focus_manager().on_node_focus(
            ed_a.focus_id,
            kind => if kind == @focus.FocusChangeKind::Blur {
              ed_a_blur_count.val = ed_a_blur_count.val + 1
            },
            scope=left.scope(),
          ),
        )
      },
      pane_b=right => {
        let ed_b = @app.text_editor(
          right,
          initial_text="right",
          config=@editor.EditorConfig::new(single_line=true),
          style=@editor.EditorViewStyle::new(
            box_style=@layout.flex_column().with_size(
              @layout.px(160.0),
              @layout.px(32.0),
            ),
          ),
          focused=false,
          a11y_name="Right Editor",
        )
        ed_b_focus_ref.val = ed_b.focus_id
      },
    ).unwrap()
    sp_ref.val = Some(sp)
  })

  let sp = sp_ref.val.unwrap()
  let fm = host.app_session().focus_manager()
  let ed_a = ed_a_focus_ref.val
  let ed_b = ed_b_focus_ref.val

  assert_eq(fm.focused(), Some(ed_a))
  assert_eq(fm.focus_ring(), [ed_a, ed_b])

  // Drag divider left to collapse pane_a:
  // on_change sees pre-collapse focus = Some(ed_a), does not migrate -> fallback clears focus to None, emits Blur, excludes ed_a from Tab ring.
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerDown(
        pointer_id=0,
        button=@locus.MouseButton::Left,
        x=203.0,
        y=150.0,
        modifiers=0,
        click_count=1,
      ),
    )
    .unwrap(),
  )
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerMove(pointer_id=0, x=15.0, y=150.0, modifiers=0),
    )
    .unwrap(),
  )
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerUp(
        pointer_id=0,
        button=@locus.MouseButton::Left,
        x=15.0,
        y=150.0,
        modifiers=0,
        click_count=1,
      ),
    )
    .unwrap(),
  )

  assert_true(sp.is_collapsed())
  assert_eq(focused_during_collapse.val, Some(ed_a))
  assert_true(resizing_during_collapse.val)
  assert_eq(fm.focused(), None)
  assert_eq(ed_a_blur_count.val, 1)
  assert_eq(fm.focus_ring(), [ed_b])
  assert_false(fm.focus(ed_a))

  // Double-click divider to expand pane_a:
  // Stage 1 restores pane_a visibility BEFORE on_change, so on_change can immediately focus ed_a!
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerDown(
        pointer_id=0,
        button=@locus.MouseButton::Left,
        x=3.0,
        y=150.0,
        modifiers=0,
        click_count=2,
      ),
    )
    .unwrap(),
  )
  assert_false(sp.is_collapsed())
  assert_false(sp.is_user_resizing())
  assert_true(resizing_during_expand.val)
  assert_true(refocus_succeeded_during_expand.val)
  assert_eq(fm.focused(), Some(ed_a))
  assert_eq(fm.focus_ring(), [ed_a, ed_b])

  sp_ref.val = None
  fm_ref.val = None
  ignore(host.close().unwrap())
  assert_true(host.diagnostics().is_all_strictly_clean())
}

///|
test "REQ-02: @app.split_pane Second-mode proactive focus migration in on_change, set_second_visible zero-width flip, and initial hidden mount" {
  let sp_ref : Ref[@widgets.SplitPane?] = Ref(None)
  let ed_a_focus_ref : Ref[@focus.FocusId] = Ref(@focus.FocusId::none())
  let ed_b_focus_ref : Ref[@focus.FocusId] = Ref(@focus.FocusId::none())
  let fm_ref : Ref[@focus.FocusManager?] = Ref(None)
  let migrated_count : Ref[Int32] = Ref(0)
  let resizing_flags : Array[Bool] = []

  let host = @app.VirtualHost::new(width=600.0, height=300.0, ctx => {
    fm_ref.val = Some(ctx.focus_manager())
    let sp = @app.split_pane(
      ctx,
      config=@widgets.SplitPaneConfig::new(
        direction=@widgets.SplitDirection::Horizontal,
        width=600.0,
        height=300.0,
        initial_size=200.0,
        min_first=120.0,
        min_second=80.0,
        divider_size=6.0,
        collapse_threshold=Some(40.0),
        sized_pane=@widgets.SplitSizedPane::Second,
      ),
      on_change=Some(g => {
        let fm = fm_ref.val.unwrap()
        let s = sp_ref.val.unwrap()
        resizing_flags.push(s.is_user_resizing())
        if g.collapsed && fm.focused() == Some(ed_b_focus_ref.val) {
          if fm.focus(ed_a_focus_ref.val) {
            migrated_count.val = migrated_count.val + 1
          }
        }
      }),
      pane_a=left => {
        let ed_a = @app.text_editor(
          left,
          initial_text="main",
          config=@editor.EditorConfig::new(single_line=true),
          style=@editor.EditorViewStyle::new(
            box_style=@layout.flex_column().with_size(
              @layout.px(160.0),
              @layout.px(32.0),
            ),
          ),
          focused=false,
          a11y_name="Main Editor",
        )
        ed_a_focus_ref.val = ed_a.focus_id
      },
      pane_b=right => {
        let ed_b = @app.text_editor(
          right,
          initial_text="side",
          config=@editor.EditorConfig::new(single_line=true),
          style=@editor.EditorViewStyle::new(
            box_style=@layout.flex_column().with_size(
              @layout.px(160.0),
              @layout.px(32.0),
            ),
          ),
          focused=true,
          a11y_name="Side Editor",
        )
        ed_b_focus_ref.val = ed_b.focus_id
      },
    ).unwrap()
    sp_ref.val = Some(sp)
  })

  let sp = sp_ref.val.unwrap()
  let fm = host.app_session().focus_manager()
  let ed_a = ed_a_focus_ref.val
  let ed_b = ed_b_focus_ref.val
  assert_eq(fm.focused(), Some(ed_b))

  // Programmatic collapse of pane_b -> is_user_resizing=false, on_change sees ed_b still focused and migrates to ed_a.
  ignore(sp.set_second_size(10.0, allow_collapse=true))
  assert_true(sp.is_collapsed())
  assert_eq(migrated_count.val, 1)
  assert_eq(resizing_flags, [false])
  assert_eq(fm.focused(), Some(ed_a))
  assert_eq(fm.focus_ring(), [ed_a])
  assert_false(fm.focus(ed_b))

  // Expand back, focus ed_b, shrink to 0 width (geom unchanged on set_second_visible), then hide second pane -> focus cleared.
  ignore(sp.set_second_size(180.0))
  assert_true(fm.focus(ed_b))
  sp.set_size(0.0, 300.0)
  assert_eq(fm.focused(), Some(ed_b))
  sp.set_second_visible(false)
  assert_eq(fm.focused(), None)
  assert_eq(fm.focus_ring(), [ed_a])
  sp.set_second_visible(true)
  assert_true(fm.focus(ed_b))
  assert_eq(fm.focused(), Some(ed_b))

  sp_ref.val = None
  fm_ref.val = None
  ignore(host.close().unwrap())
  assert_true(host.diagnostics().is_all_strictly_clean())

  // Initial mount with second_visible=false rejects focused=true inside pane_b immediately.
  let hidden_ed_ref : Ref[@focus.FocusId] = Ref(@focus.FocusId::none())
  let host2 = @app.VirtualHost::new(width=400.0, height=200.0, ctx => {
    ignore(
      @app.split_pane(
        ctx,
        config=@widgets.SplitPaneConfig::new(
          direction=@widgets.SplitDirection::Horizontal,
          width=400.0,
          height=200.0,
          initial_size=150.0,
          second_visible=false,
        ),
        pane_b=right => {
          let ed = @app.text_editor(
            right,
            initial_text="hidden-init",
            config=@editor.EditorConfig::new(single_line=true),
            style=@editor.EditorViewStyle::new(
              box_style=@layout.flex_column().with_size(
                @layout.px(120.0),
                @layout.px(32.0),
              ),
            ),
            focused=true,
            a11y_name="Hidden Init Editor",
          )
          hidden_ed_ref.val = ed.focus_id
        },
      ).unwrap(),
    )
  })
  assert_eq(host2.app_session().focus_manager().focused(), None)
  assert_false(
    host2.app_session().focus_manager().focus(hidden_ed_ref.val),
  )
  ignore(host2.close().unwrap())
  assert_true(host2.diagnostics().is_all_strictly_clean())
}

///|
test "REQ-03: ButtonBuilder::focus_on_click cascade (default non-stealing, self focus, ancestor traversal, clear fallback, and disabled/cancel guard)" {
  let ed_focus_ref : Ref[@focus.FocusId] = Ref(@focus.FocusId::none())
  let panel_focus_ref : Ref[@focus.FocusId] = Ref(@focus.FocusId::none())
  let btn_default_ref : Ref[@app.ButtonBuilder?] = Ref(None)
  let btn_self_ref : Ref[@app.ButtonBuilder?] = Ref(None)
  let btn_anc_ref : Ref[@app.ButtonBuilder?] = Ref(None)
  let btn_clear_ref : Ref[@app.ButtonBuilder?] = Ref(None)
  let btn_disabled_ref : Ref[@app.ButtonBuilder?] = Ref(None)
  let fm_ref : Ref[@focus.FocusManager?] = Ref(None)

  let observed_focus_in_click : Array[(String, @focus.FocusId?)] = []

  let host = @app.VirtualHost::new(width=640.0, height=400.0, ctx => {
    fm_ref.val = Some(ctx.focus_manager())
    @app.box(ctx)
    ..style(
      @layout.flex_column()
      .with_size(@layout.px(640.0), @layout.px(400.0))
      .with_gap(@layout.lp_px(8.0), @layout.lp_px(8.0))
      .with_padding(@layout.edges_xy(8.0, 8.0)),
    )
    ..children(root => {
      // Outside any focusable ancestor: focus_on_click(true) without focusable() clears focus to None.
      let btn_clear = @app.button(root, () => "Clear")
        ..style(
          @layout.flex_row().with_size(@layout.px(120.0), @layout.px(32.0)),
        )
        ..focus_on_click(true)
        ..on_click(() => {
          observed_focus_in_click.push(("clear", fm_ref.val.unwrap().focused()))
        })
        .handle()
      btn_clear_ref.val = Some(btn_clear)

      // Focusable container panel containing an editor and a nested non-focusable wrapper row of buttons.
      // Because `ed` is inside `panel`, `panel`'s PointerDown skips stealing on interactive child clicks,
      // isolating `ButtonBuilder::focus_on_click(Bool)` behavior cleanly.
      let panel = @app.box(root)
        ..style(
          @layout.flex_column()
          .with_size(@layout.px(500.0), @layout.px(200.0))
          .with_gap(@layout.lp_px(8.0), @layout.lp_px(8.0)),
        )
        ..focusable(true)
        ..tab_index(-1)
        ..children(pctx => {
          let ed = @app.text_editor(
            pctx,
            initial_text="hello",
            config=@editor.EditorConfig::new(single_line=true),
            style=@editor.EditorViewStyle::new(
              box_style=@layout.flex_column().with_size(
                @layout.px(200.0),
                @layout.px(32.0),
              ),
            ),
            focused=true,
            a11y_name="Main Editor",
          )
          ed_focus_ref.val = ed.focus_id

          @app.box(pctx)
          ..style(
            @layout.flex_row()
            .with_size(@layout.px(480.0), @layout.px(48.0))
            .with_gap(@layout.lp_px(8.0), @layout.lp_px(8.0)),
          )
          ..children(row => {
            let btn_default = @app.button(row, () => "Default")
              ..style(
                @layout.flex_row().with_size(
                  @layout.px(100.0),
                  @layout.px(32.0),
                ),
              )
              ..on_click(() => {
                observed_focus_in_click.push(
                  ("default", fm_ref.val.unwrap().focused()),
                )
              })
              .handle()
            btn_default_ref.val = Some(btn_default)

            let btn_self = @app.button(row, () => "Self")
              ..style(
                @layout.flex_row().with_size(
                  @layout.px(100.0),
                  @layout.px(32.0),
                ),
              )
              ..focusable(key="btn-self")
              ..focus_on_click(true)
              ..on_click(() => {
                observed_focus_in_click.push(
                  ("self", fm_ref.val.unwrap().focused()),
                )
              })
              .handle()
            btn_self_ref.val = Some(btn_self)

            let btn_anc = @app.button(row, () => "Ancestor")
              ..style(
                @layout.flex_row().with_size(
                  @layout.px(100.0),
                  @layout.px(32.0),
                ),
              )
              ..focus_on_click(true)
              ..on_click(() => {
                observed_focus_in_click.push(
                  ("ancestor", fm_ref.val.unwrap().focused()),
                )
              })
              .handle()
            btn_anc_ref.val = Some(btn_anc)

            let btn_dis = @app.button(row, () => "Disabled")
              ..style(
                @layout.flex_row().with_size(
                  @layout.px(100.0),
                  @layout.px(32.0),
                ),
              )
              ..disabled(true)
              ..focus_on_click(true)
              ..on_click(() => {
                observed_focus_in_click.push(
                  ("disabled", fm_ref.val.unwrap().focused()),
                )
              })
              .handle()
            btn_disabled_ref.val = Some(btn_dis)
          })
          .mount()
        })
        .handle()
      panel_focus_ref.val = panel.focus_group()
    })
    .mount()
  })

  let session = host.app_session()
  let fm = session.focus_manager()
  let scene = session.scene_graph()
  let ed = ed_focus_ref.val
  let panel_fg = panel_focus_ref.val
  let btn_default = btn_default_ref.val.unwrap()
  let btn_self = btn_self_ref.val.unwrap()
  let btn_anc = btn_anc_ref.val.unwrap()
  let btn_clear = btn_clear_ref.val.unwrap()
  let btn_dis = btn_disabled_ref.val.unwrap()

  fn click_scene(node : @locus.SceneNodeId) -> Unit {
    let r = @widgets.anchor_world_rect(scene, node).unwrap()
    let cx = r.x() + r.width() * 0.5
    let cy = r.y() + r.height() * 0.5
    ignore(
      host
      .send_event(@wire.HostEvent::PointerMove(pointer_id=0, x=cx, y=cy, modifiers=0))
      .unwrap(),
    )
    ignore(
      host
      .send_event(
        @wire.HostEvent::PointerDown(
          pointer_id=0,
          button=@locus.MouseButton::Left,
          x=cx,
          y=cy,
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
          button=@locus.MouseButton::Left,
          x=cx,
          y=cy,
          modifiers=0,
          click_count=1,
        ),
      )
      .unwrap(),
    )
  }

  // 1. Default button does NOT steal focus from editor.
  assert_eq(fm.focused(), Some(ed))
  click_scene(btn_default.scene_node())
  assert_eq(fm.focused(), Some(ed))

  // 2. focusable() + focus_on_click(true) focuses button itself BEFORE on_click runs.
  click_scene(btn_self.scene_node())
  assert_eq(fm.focused(), Some(btn_self.focus_node()))

  // 3. Non-focusable button with focus_on_click(true) inside non-focusable row inside focusable panel:
  //    walks up parent_focus chain and focuses panel BEFORE on_click runs.
  assert_true(fm.focus(ed))
  click_scene(btn_anc.scene_node())
  assert_eq(fm.focused(), Some(panel_fg))

  // 4. Non-focusable button with focus_on_click(true) and NO focusable ancestor clears focus to None BEFORE on_click runs.
  assert_true(fm.focus(ed))
  click_scene(btn_clear.scene_node())
  assert_eq(fm.focused(), None)

  // 5. Disabled button with focus_on_click(true) does NOT change focus or invoke on_click.
  assert_true(fm.focus(ed))
  click_scene(btn_dis.scene_node())
  assert_eq(fm.focused(), Some(ed))

  // 6. Press inside btn_anc and release outside (should_click == false) does NOT change focus.
  let r_anc = @widgets.anchor_world_rect(scene, btn_anc.scene_node()).unwrap()
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerMove(
        pointer_id=0,
        x=r_anc.x() + 10.0,
        y=r_anc.y() + 10.0,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerDown(
        pointer_id=0,
        button=@locus.MouseButton::Left,
        x=r_anc.x() + 10.0,
        y=r_anc.y() + 10.0,
        modifiers=0,
        click_count=1,
      ),
    )
    .unwrap(),
  )
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerMove(pointer_id=0, x=630.0, y=390.0, modifiers=0),
    )
    .unwrap(),
  )
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerUp(
        pointer_id=0,
        button=@locus.MouseButton::Left,
        x=630.0,
        y=390.0,
        modifiers=0,
        click_count=1,
      ),
    )
    .unwrap(),
  )
  assert_eq(fm.focused(), Some(ed))

  // 7. Disabling focus_on_click(false) restores non-stealing behavior.
  btn_anc.focus_on_click(false)
  click_scene(btn_anc.scene_node())
  assert_eq(fm.focused(), Some(ed))

  assert_eq(observed_focus_in_click, [
    ("default", Some(ed)),
    ("self", Some(btn_self.focus_node())),
    ("ancestor", Some(panel_fg)),
    ("clear", None),
    ("ancestor", Some(ed)),
  ])

  btn_default_ref.val = None
  btn_self_ref.val = None
  btn_anc_ref.val = None
  btn_clear_ref.val = None
  btn_disabled_ref.val = None
  fm_ref.val = None
  ignore(host.close().unwrap())
  assert_true(host.diagnostics().is_all_strictly_clean())
}
