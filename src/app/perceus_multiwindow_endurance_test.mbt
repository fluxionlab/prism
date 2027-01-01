///|
priv struct EnduranceRowItem {
  row_id : Int32
  row_title : String
}

///|
fn render_endurance_vlist_row(
  ctx : @app.ViewCtx,
  rctx : @virtual.VirtualRowCtx[EnduranceRowItem, Int32],
) -> Unit {
  let row_view = ctx.child_ctx(
    layout_parent=rctx.row_layout,
    scene_parent=rctx.row_scene,
    scope=rctx.scope,
  )
  @app.box(row_view)
  ..style(
    @layout.flex_row()
    .with_size(@layout.percent(1.0), @layout.px(28.0))
    .with_padding(@layout.edges_xy(6.0, 4.0)),
  )
  ..children(inner => {
    @app.text(inner, () => rctx.item.get().row_title)
    ..text_style(@layout.TextStyle::new(font_size=13.0))
    ..style(@layout.block_style().with_height(@layout.px(20.0)))
    .mount()
  })
  .mount()
}

///|
const ENDURANCE_CMD_TOGGLE_DYN : Int32 = 1101

///|
const ENDURANCE_CMD_BIND_VALUE : Int32 = 1102

///|
const ENDURANCE_CMD_TOGGLE_POPOVER : Int32 = 1103

///|
fn perceus_multiwindow_full_widget_root(
  ctx : @app.ViewCtx,
  round : Int32,
  captured_main_a11y : Ref[@a11y.A11yNodeId],
  captured_clip_btn_scene : Ref[@locus.SceneNodeId],
  captured_dyn_focus : Ref[@focus.FocusId],
  captured_blur_count : Ref[Int32],
  captured_timer_fired : Ref[Int32],
) -> Unit {
  let show_dyn = ctx.atom(true)
  let bound_val = ctx.atom("seed-" + round.to_string())
  let change_cnt = ctx.atom(0)
  let input_cnt = ctx.atom(0)
  let submit_cnt = ctx.atom(0)
  let click_cnt = ctx.atom(0)

  let initial_rows : Array[EnduranceRowItem] = []
  for i = 0; i < 24; i = i + 1 {
    initial_rows.push({
      row_id: i,
      row_title: "Row #" + i.to_string() + " (R" + round.to_string() + ")",
    })
  }
  let rows = ctx
    .scope()
    .with_scope(() => @delta.rx_list(ctx.runtime(), initial_rows))

  let overlay = @app.overlay_layer(ctx).unwrap()
  let tip = @widgets.Tooltip::try_new(
    overlay,
    owner=ctx.scope(),
    config=@widgets.TooltipConfig::new(delay_ms=0L),
  ).unwrap()
  ctx.register_tooltip(tip)
  let popover = @widgets.Popover::try_new(
    overlay,
    owner=ctx.scope(),
    config=@widgets.PopoverConfig::new(width=180.0, height=56.0),
  ).unwrap()

  ctx.on_close_requested(() => true)
  ignore(
    ctx.set_timeout(delay_ms=40L, () => {
      captured_timer_fired.val = captured_timer_fired.val + 1
    }),
  )

  ctx.set_menu_bar((bar, scope) => {
    let menu = bar.add_submenu("Endurance", scope~)
    let add_cmd = (raw_id : Int32, title : String, action : () -> Unit) => {
      let cid = match @shell.MenuCommandId::from_raw(raw_id) {
        Some(id) => id
        None => bar.allocate_command_id()
      }
      ignore(bar.add_action(title, cid, parent=menu, on_command=action, scope~))
    }
    add_cmd(ENDURANCE_CMD_TOGGLE_DYN, "ToggleDyn", () => {
      show_dyn.set(!show_dyn.peek())
    })
    add_cmd(ENDURANCE_CMD_BIND_VALUE, "SyncBoundValue", () => {
      bound_val.set("synced-" + round.to_string())
    })
    add_cmd(ENDURANCE_CMD_TOGGLE_POPOVER, "TogglePopover", () => {
      if popover.is_open() {
        ignore(popover.close())
      } else {
        ignore(
          popover.open_at_point(
            @locus.Vec2::new(220.0, 90.0),
            mount_layout_content=(pscope, playout, pscene, _prect) => {
              let pctx = ctx.child_ctx(
                layout_parent=playout,
                scene_parent=pscene,
                scope=pscope,
              )
              @app.static_text(pctx, "Overlay Popover Content")
              ..style(@layout.block_style().with_height(@layout.px(24.0)))
              .mount()
            },
          ),
        )
      }
    })
  })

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
  ..background(@locus.Color::from_rgb8(245, 247, 250))
  ..children(body => {
    @app.box(body)
    ..style(
      @layout.flex_row()
      .with_size(@layout.percent(1.0), @layout.px(44.0))
      .with_column_gap(@layout.lp_px(8.0))
      .with_align_items(@layout.AlignItems::Center),
    )
    ..children(bar_row => {
      let ed = @app.text_editor(
          bar_row,
          initial_text="seed-" + round.to_string(),
          config=@editor.EditorConfig::new(single_line=true),
          style=@editor.EditorViewStyle::new(
            box_style=@layout.flex_column()
              .with_size(@layout.px(300.0), @layout.px(36.0))
              .with_padding(@layout.edges_xy(8.0, 6.0)),
            text_style=@layout.TextStyle::new(font_size=14.0),
            background_color=@locus.Color::from_rgb8(255, 255, 255),
            text_color=@locus.Color::from_rgb8(18, 22, 30),
            caret_width=2.0,
          ),
          focus_key="main-editor",
          focused=true,
          a11y_name="Endurance Editor",
          a11y_id="endurance-editor-a11y",
        )
        ..bind_value(() => bound_val.get())
        ..on_change(_ => change_cnt.set(change_cnt.peek() + 1))
        ..on_input(_ => input_cnt.set(input_cnt.peek() + 1))
        ..on_submit(() => submit_cnt.set(submit_cnt.peek() + 1))
        ..on_key(_ => ())
        .handle()
      captured_main_a11y.val = ed.a11y_id

      let clip_btn = @app.button(bar_row, () => {
          "Clipped Action " + click_cnt.get().to_string()
        })
        ..style(
          @layout.flex_row()
          .with_size(@layout.px(110.0), @layout.px(32.0))
          .with_padding(@layout.edges_xy(6.0, 4.0)),
        )
        ..label_style(
          @layout.flex_row()
          .with_flex_shrink(1.0)
          .with_min_width(@layout.px(0.0))
          .with_max_width(@layout.px(96.0)),
        )
        ..radii(@locus.CornerRadii::uniform(6.0))
        ..clip(true)
        ..focusable(key="clip-action-btn")
        ..on_click(() => click_cnt.set(click_cnt.peek() + 1))
        .handle()
      captured_clip_btn_scene.val = clip_btn.scene_node()
      ignore(
        tip.bind_trigger(
          clip_btn.scene_node(),
          text="Endurance Clipped Tooltip",
        ),
      )

      @app.text(bar_row, () => {
        "CH=" +
        change_cnt.get().to_string() +
        " IN=" +
        input_cnt.get().to_string() +
        " SUB=" +
        submit_cnt.get().to_string()
      })
      ..style(@layout.block_style().with_height(@layout.px(24.0)))
      .mount()
    })
    .mount()

    ignore(
      @app.split_pane(
        body,
        config=@widgets.SplitPaneConfig::new(
          width=704.0,
          height=400.0,
          initial_size=340.0,
          min_first=160.0,
          min_second=160.0,
          divider_size=6.0,
        ),
        container_size=() => {
          (ctx.viewport_width() - 16.0, ctx.viewport_height() - 68.0)
        },
        pane_a=left => {
          ignore(
            @app.scroll_view(
              left,
              config=@widgets.ScrollViewConfig::new(
                viewport_width=340.0,
                viewport_height=400.0,
                content_height=Some(640.0),
                smooth_scroll=true,
              ),
              content=sc => {
                @app.box(sc)
                ..style(
                  @layout.flex_column()
                  .with_size(@layout.percent(1.0), @layout.px(640.0))
                  .with_padding(@layout.edges_uniform(6.0))
                  .with_row_gap(@layout.lp_px(6.0)),
                )
                ..children(inner => {
                  inner.mount_dynamic(() => show_dyn.get(), dctx => {
                    let dyn_ed = @app.text_editor(
                        dctx,
                        initial_text="dyn",
                        config=@editor.EditorConfig::new(single_line=true),
                        style=@editor.EditorViewStyle::new(
                          box_style=@layout.flex_column()
                            .with_size(@layout.px(260.0), @layout.px(32.0))
                            .with_padding(@layout.edges_xy(6.0, 4.0)),
                          text_style=@layout.TextStyle::new(font_size=13.0),
                        ),
                        focus_key="dyn-editor",
                        focused=false,
                        a11y_name="Dynamic Editor",
                        a11y_id="dyn-editor-a11y",
                      )
                      ..on_focus(_focused => ())
                      .handle()
                    ignore(
                      ctx
                      .focus_manager()
                      .on_node_focus(
                        dyn_ed.focus_id,
                        kind => {
                          if kind == @focus.FocusChangeKind::Blur {
                            captured_blur_count.val = captured_blur_count.val +
                              1
                          }
                        },
                        scope=ctx.scope(),
                      ),
                    )
                    captured_dyn_focus.val = dyn_ed.focus_id

                    @app.button(dctx, () => "Dynamic Clipped Button")
                    ..style(
                      @layout.flex_row().with_size(
                        @layout.px(130.0),
                        @layout.px(28.0),
                      ),
                    )
                    ..radii(@locus.CornerRadii::uniform(4.0))
                    ..clip(true)
                    .mount()
                  })
                })
                .mount()
              },
            ).unwrap(),
          )
        },
        pane_b=right => {
          ignore(
            @app.virtual_list(
              right,
              rows,
              config=@virtual.VirtualListConfig::new(
                viewport_width=358.0,
                viewport_height=400.0,
                default_row_height=28.0,
                overscan=2,
              ),
              key_of=item => item.row_id,
              render_row=rctx => render_endurance_vlist_row(right, rctx),
            ).unwrap(),
          )
        },
      ).unwrap(),
    )
  })
  .mount()
}

///|
test "M-03.1: 120-round single DesktopRuntime multi-window full-widget Perceus endurance strictly clean" {
  let host = @app.MultiWindowVirtualHost::new()
  let rt = host.runtime()
  let rounds : Int32 = 120
  let mut windows_opened : Int32 = 0
  let mut total_shaped_alloc : Int64 = 0L
  let mut total_shaped_release : Int64 = 0L
  let mut total_blurs_on_removal : Int32 = 0
  let mut total_timers_fired : Int32 = 0

  for round = 0; round < rounds; round = round + 1 {
    let use_windows = round % 2 == 1
    let platform = if use_windows {
      @focus.PlatformKind::Windows
    } else {
      @focus.PlatformKind::MacOS
    }
    let primary_mod = if use_windows {
      @wire.MODIFIER_CTRL
    } else {
      @wire.MODIFIER_META
    }

    let main_a11y_ref : Ref[@a11y.A11yNodeId] = Ref(@a11y.A11yNodeId::none())
    let clip_scene_ref : Ref[@locus.SceneNodeId] = Ref(
      @locus.SceneNodeId::none(),
    )
    let dyn_focus_ref : Ref[@focus.FocusId] = Ref(@focus.FocusId::none())
    let blur_cnt_ref : Ref[Int32] = Ref(0)
    let timer_cnt_ref : Ref[Int32] = Ref(0)

    let win = host
      .open_window(
        ctx => {
          perceus_multiwindow_full_widget_root(
            ctx, round, main_a11y_ref, clip_scene_ref, dyn_focus_ref, blur_cnt_ref,
            timer_cnt_ref,
          )
        },
        width=720.0,
        height=480.0,
        scale_factor=1.0,
        platform~,
      )
      .unwrap()
    windows_opened = windows_opened + 1

    // Every 10th round also open a concurrent second full-widget window to exercise
    // multi-window shared DesktopRuntime isolation and interleaved teardown.
    let mut companion_opt : @wire.WindowHandle? = None
    if round % 10 == 0 {
      let c_a11y : Ref[@a11y.A11yNodeId] = Ref(@a11y.A11yNodeId::none())
      let c_clip : Ref[@locus.SceneNodeId] = Ref(@locus.SceneNodeId::none())
      let c_dyn : Ref[@focus.FocusId] = Ref(@focus.FocusId::none())
      let c_blur : Ref[Int32] = Ref(0)
      let c_timer : Ref[Int32] = Ref(0)
      let comp = host
        .open_window(
          ctx => {
            perceus_multiwindow_full_widget_root(
              ctx,
              round + 1000,
              c_a11y,
              c_clip,
              c_dyn,
              c_blur,
              c_timer,
            )
          },
          width=720.0,
          height=480.0,
          scale_factor=1.0,
          platform~,
        )
        .unwrap()
      windows_opened = windows_opened + 1
      assert_eq(rt.active_window_count(), 2)
      companion_opt = Some(comp)
    } else {
      assert_eq(rt.active_window_count(), 1)
    }

    // 1. Verify Frame 0 A11y identifier + scene_node lookup and ButtonBuilder::clip(true).
    {
      let session = rt.window_session(win).unwrap()
      let a11y_id = main_a11y_ref.val
      assert_true(a11y_id.is_valid())
      let a11y_snap = session.a11y_tree().published_snapshot(a11y_id).unwrap()
      assert_eq(a11y_snap.identifier, "endurance-editor-a11y")
      assert_true(session.a11y_tree().scene_node(a11y_id) is Some(_))
      let clip_vis = session.scene_graph().visual(clip_scene_ref.val).unwrap()
      assert_true(clip_vis.clip() != @locus.ClipShape::none())
    }

    // 2. Text input + IME composition commit + IME composition cancel.
    ignore(
      host
      .send_event(
        win,
        @wire.HostEvent::KeyEvent(
          key_kind=@wire.KEY_KIND_DOWN,
          key_code_tag=@wire.KEY_CODE_CHAR,
          key_arg=97,
          modifiers=0,
          text="a",
        ),
      )
      .unwrap(),
    )
    ignore(
      host
      .send_event(
        win,
        @wire.HostEvent::ImeSetMarkedText(
          text="拼音",
          sub_sel_start=0,
          sub_sel_len=2,
          rep_start=@wire.IME_NO_REPLACEMENT,
          rep_len=0,
        ),
      )
      .unwrap(),
    )
    assert_true(rt.query_interaction_state(win).unwrap().has_marked_text)
    ignore(
      host
      .send_event(
        win,
        @wire.HostEvent::ImeInsertText(
          text="中文",
          rep_start=@wire.IME_NO_REPLACEMENT,
          rep_len=0,
        ),
      )
      .unwrap(),
    )
    assert_false(rt.query_interaction_state(win).unwrap().has_marked_text)
    ignore(
      host
      .send_event(
        win,
        @wire.HostEvent::ImeSetMarkedText(
          text="草稿",
          sub_sel_start=0,
          sub_sel_len=2,
          rep_start=@wire.IME_NO_REPLACEMENT,
          rep_len=0,
        ),
      )
      .unwrap(),
    )
    assert_true(rt.query_interaction_state(win).unwrap().has_marked_text)
    ignore(
      host.send_event(win, @wire.HostEvent::ImeCancelComposition).unwrap(),
    )
    assert_false(rt.query_interaction_state(win).unwrap().has_marked_text)

    // 3. Undo & Redo via platform primary modifier shortcuts.
    ignore(
      host
      .send_event(
        win,
        @wire.HostEvent::KeyEvent(
          key_kind=@wire.KEY_KIND_DOWN,
          key_code_tag=@wire.KEY_CODE_CHAR,
          key_arg=122,
          modifiers=primary_mod,
          text="z",
        ),
      )
      .unwrap(),
    )
    assert_true(rt.focused_editor_can_redo(win).unwrap())
    ignore(
      host
      .send_event(
        win,
        @wire.HostEvent::KeyEvent(
          key_kind=@wire.KEY_KIND_DOWN,
          key_code_tag=@wire.KEY_CODE_CHAR,
          key_arg=122,
          modifiers=primary_mod | @wire.MODIFIER_SHIFT,
          text="Z",
        ),
      )
      .unwrap(),
    )

    // 4. Hover clipped button (triggers Tooltip open + ButtonBuilder visual sync), open/close Popover, wheel scroll.
    {
      let session = rt.window_session(win).unwrap()
      let btn_rect = session.scene_graph().rect(clip_scene_ref.val).unwrap()
      let btn_world = session
        .scene_graph()
        .local_to_world_rect(
          clip_scene_ref.val,
          @locus.Rect::new(0.0, 0.0, btn_rect.width(), btn_rect.height()),
        )
        .unwrap()
      let bx = btn_world.x() + btn_world.width() * 0.5
      let by = btn_world.y() + btn_world.height() * 0.5
      ignore(
        host
        .send_event(
          win,
          @wire.HostEvent::PointerMove(pointer_id=1, x=bx, y=by, modifiers=0),
        )
        .unwrap(),
      )
      ignore(
        host
        .send_event(
          win,
          @wire.HostEvent::PointerDown(
            pointer_id=1,
            x=bx,
            y=by,
            button=@locus.MouseButton::Left,
            click_count=1,
            modifiers=0,
          ),
        )
        .unwrap(),
      )
      ignore(
        host
        .send_event(
          win,
          @wire.HostEvent::PointerUp(
            pointer_id=1,
            x=bx,
            y=by,
            button=@locus.MouseButton::Left,
            click_count=1,
            modifiers=0,
          ),
        )
        .unwrap(),
      )
      ignore(
        host
        .send_event(
          win,
          @wire.HostEvent::PointerMove(
            pointer_id=1,
            x=4.0,
            y=4.0,
            modifiers=0,
          ),
        )
        .unwrap(),
      )
    }

    ignore(
      host
      .send_event(
        win,
        @wire.HostEvent::MenuCommand(
          command_id=ENDURANCE_CMD_TOGGLE_POPOVER,
          source=@wire.MENU_COMMAND_SOURCE_MENU,
        ),
      )
      .unwrap(),
    )
    ignore(
      host
      .send_event(
        win,
        @wire.HostEvent::PointerWheel(
          pointer_id=0,
          x=120.0,
          y=200.0,
          delta_x=0.0,
          delta_y=90.0,
          modifiers=0,
        ),
      )
      .unwrap(),
    )
    ignore(
      host
      .send_event(
        win,
        @wire.HostEvent::PointerWheel(
          pointer_id=0,
          x=520.0,
          y=200.0,
          delta_x=0.0,
          delta_y=120.0,
          modifiers=0,
        ),
      )
      .unwrap(),
    )

    // 5. Focus dynamic editor inside mount_dynamic, then unmount it to force focus-removal blur callbacks & slot scrubbing.
    {
      let session = rt.window_session(win).unwrap()
      assert_true(dyn_focus_ref.val.is_valid())
      assert_true(session.focus_manager().focus(dyn_focus_ref.val))
    }
    ignore(host.render_frame(win).unwrap())
    ignore(
      host
      .send_event(
        win,
        @wire.HostEvent::MenuCommand(
          command_id=ENDURANCE_CMD_TOGGLE_DYN,
          source=@wire.MENU_COMMAND_SOURCE_MENU,
        ),
      )
      .unwrap(),
    )
    assert_true(blur_cnt_ref.val >= 1)
    total_blurs_on_removal = total_blurs_on_removal + blur_cnt_ref.val

    // Re-mount dynamic slot, sync bound_value, close popover, fire timeout, and commit frame.
    ignore(
      host
      .send_event(
        win,
        @wire.HostEvent::MenuCommand(
          command_id=ENDURANCE_CMD_TOGGLE_DYN,
          source=@wire.MENU_COMMAND_SOURCE_MENU,
        ),
      )
      .unwrap(),
    )
    ignore(
      host
      .send_event(
        win,
        @wire.HostEvent::MenuCommand(
          command_id=ENDURANCE_CMD_BIND_VALUE,
          source=@wire.MENU_COMMAND_SOURCE_PROGRAMMATIC,
        ),
      )
      .unwrap(),
    )
    ignore(
      host
      .send_event(
        win,
        @wire.HostEvent::MenuCommand(
          command_id=ENDURANCE_CMD_TOGGLE_POPOVER,
          source=@wire.MENU_COMMAND_SOURCE_MENU,
        ),
      )
      .unwrap(),
    )
    ignore(host.advance_clock(win, 50L).unwrap())
    assert_eq(timer_cnt_ref.val, 1)
    total_timers_fired = total_timers_fired + timer_cnt_ref.val
    ignore(host.render_frame(win).unwrap())

    // 6. Destroy window(s) directly and assert every subsystem is strictly zeroed.
    let win_pool = host.pool_of(win).unwrap()
    ignore(host.close_window(win).unwrap())
    let win_diag = rt.query_diagnostics(win).unwrap()
    assert_true(win_diag.is_window_strictly_clean())
    assert_true(win_diag.disposed)
    assert_eq(win_diag.registered_hooks, 0)
    assert_eq(win_diag.registered_editors, 0)
    assert_eq(win_diag.tracked_text_nodes, 0)
    assert_eq(win_pool.active_count(), 0)
    assert_eq(win_pool.violation_count(), 0)
    assert_eq(win_pool.measure_calls(), win_pool.physical_release_calls())
    total_shaped_alloc = total_shaped_alloc +
      win_pool.measure_calls().to_int64()
    total_shaped_release = total_shaped_release +
      win_pool.physical_release_calls().to_int64()

    match companion_opt {
      Some(comp) => {
        let comp_pool = host.pool_of(comp).unwrap()
        ignore(host.close_window(comp).unwrap())
        let comp_diag = rt.query_diagnostics(comp).unwrap()
        assert_true(comp_diag.is_window_strictly_clean())
        assert_true(comp_diag.disposed)
        assert_eq(comp_pool.active_count(), 0)
        assert_eq(comp_pool.violation_count(), 0)
        assert_eq(comp_pool.measure_calls(), comp_pool.physical_release_calls())
        total_shaped_alloc = total_shaped_alloc +
          comp_pool.measure_calls().to_int64()
        total_shaped_release = total_shaped_release +
          comp_pool.physical_release_calls().to_int64()
      }
      None => ()
    }

    assert_eq(rt.active_window_count(), 0)
    assert_true(rt.is_runtime_clean())
    assert_true(rt.runtime_diagnostics().is_clean())
  }

  assert_true(windows_opened >= 120)
  assert_eq(total_shaped_alloc, total_shaped_release)
  assert_true(total_shaped_alloc > 0L)
  assert_true(total_blurs_on_removal >= rounds)
  assert_eq(total_timers_fired, rounds)
  assert_eq(rt.active_window_count(), 0)
  assert_true(rt.is_runtime_clean())
  assert_true(rt.runtime_diagnostics().is_clean())
  println(
    "PERCEUS_MULTIWINDOW_120_ISO_PASS rounds=" +
    rounds.to_string() +
    " windows=" +
    windows_opened.to_string() +
    " shaped=" +
    total_shaped_alloc.to_string() +
    "/" +
    total_shaped_release.to_string() +
    " removal_blurs=" +
    total_blurs_on_removal.to_string() +
    " timers_fired=" +
    total_timers_fired.to_string() +
    " runtime_clean=true",
  )
}
