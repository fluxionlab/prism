///|
test "M-02.2 VirtualHost: @app.split_pane max_second? passthrough and config.max_second clamping across drag, resize, and setters" {
  let sp_override_ref : Ref[@widgets.SplitPane?] = Ref(None)
  let sp_config_ref : Ref[@widgets.SplitPane?] = Ref(None)
  let sp_sanitized_ref : Ref[@widgets.SplitPane?] = Ref(None)

  let host = @app.VirtualHost::new(width=800.0, height=500.0, ctx => {
    // 1) @app.split_pane explicit max_second? override on Horizontal + Second mode.
    let sp1 = @app.split_pane(
      ctx,
      config=@widgets.SplitPaneConfig::new(
        direction=@widgets.SplitDirection::Horizontal,
        width=800.0,
        height=500.0,
        initial_size=340.0,
        min_first=200.0,
        min_second=120.0,
        divider_size=6.0,
        sized_pane=@widgets.SplitSizedPane::Second,
      ),
      max_second=Some(220.0),
      container_size=() => (ctx.viewport_width(), ctx.viewport_height()),
      pane_a=left => {
        // 2) Nested Vertical + First mode preserving config.max_second when @app.split_pane omits max_second?.
        let sp2 = @app.split_pane(
          left,
          config=@widgets.SplitPaneConfig::new(
            direction=@widgets.SplitDirection::Vertical,
            width=574.0,
            height=500.0,
            initial_size=120.0,
            min_first=100.0,
            min_second=80.0,
            max_second=Some(180.0),
            divider_size=6.0,
            sized_pane=@widgets.SplitSizedPane::First,
          ),
          pane_a=top => {
            @app.box(top)
            ..style(
              @layout.block_style().with_size(
                @layout.percent(1.0),
                @layout.percent(1.0),
              ),
            )
            .mount()
          },
          pane_b=bot => {
            @app.box(bot)
            ..style(
              @layout.block_style().with_size(
                @layout.percent(1.0),
                @layout.percent(1.0),
              ),
            )
            .mount()
          },
        ).unwrap()
        sp_config_ref.val = Some(sp2)
      },
      pane_b=right => {
        // 3) Negative max_second passed to @app.split_pane sanitizes to min_second.
        let sp3 = @app.split_pane(
          right,
          config=@widgets.SplitPaneConfig::new(
            direction=@widgets.SplitDirection::Vertical,
            width=220.0,
            height=500.0,
            initial_size=200.0,
            min_first=50.0,
            min_second=90.0,
            divider_size=6.0,
            sized_pane=@widgets.SplitSizedPane::Second,
          ),
          max_second=Some(-30.0),
        ).unwrap()
        sp_sanitized_ref.val = Some(sp3)
      },
    ).unwrap()
    sp_override_ref.val = Some(sp1)
    match sp_config_ref.val {
      Some(sp2) =>
        sp2.bind_container_size(
          () => (sp1.pane_a_width(), sp1.pane_a_height()),
          scheduler=ctx.scheduler(),
        )
      None => ()
    }
  })

  let sp1 = sp_override_ref.val.unwrap()
  let sp2 = sp_config_ref.val.unwrap()
  let sp3 = sp_sanitized_ref.val.unwrap()

  // Initial clamping via both @app.split_pane max_second? and SplitPaneConfig.max_second.
  assert_eq(sp1.second_size(), 220.0)
  assert_eq(sp1.first_size(), 574.0)
  assert_eq(sp2.second_size(), 180.0)
  assert_eq(sp2.first_size(), 314.0)
  assert_eq(sp3.second_size(), 90.0)

  // Dragging outer divider left past max_second stays clamped at 220.0.
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerDown(
        pointer_id=0,
        button=@locus.MouseButton::Left,
        x=577.0,
        y=250.0,
        modifiers=0,
        click_count=1,
      ),
    )
    .unwrap(),
  )
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerMove(pointer_id=0, x=200.0, y=250.0, modifiers=0),
    )
    .unwrap(),
  )
  assert_eq(sp1.second_size(), 220.0)
  assert_eq(sp1.first_size(), 574.0)
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerUp(
        pointer_id=0,
        button=@locus.MouseButton::Left,
        x=200.0,
        y=250.0,
        modifiers=0,
        click_count=1,
      ),
    )
    .unwrap(),
  )

  // Window resize widens both axes: sp1 keeps second_size=220, sp2 grows first_size to keep second_size<=180.
  ignore(
    host
    .send_event(
      @wire.HostEvent::Resize(width=1000.0, height=700.0, scale_factor=1.0),
    )
    .unwrap(),
  )
  assert_eq(sp1.second_size(), 220.0)
  assert_eq(sp1.first_size(), 774.0)
  assert_eq(sp2.second_size(), 180.0)
  assert_eq(sp2.first_size(), 514.0)

  // Programmatic setters remain symmetrically clamped.
  assert_eq(sp1.set_second_size(500.0), 220.0)
  assert_eq(sp2.set_first_size(120.0), 514.0)
  assert_eq(sp2.second_size(), 180.0)

  sp_override_ref.val = None
  sp_config_ref.val = None
  sp_sanitized_ref.val = None
  ignore(host.close().unwrap())
  assert_true(host.diagnostics().is_all_strictly_clean())
}

///|
test "M-02.2 / R-03 VirtualHost: Popover & Tooltip auto_size wrap expansion, open-time reactive grow/shrink & reposition re-measurement, and strict idle is_noop()" {
  let pop_ref : Ref[@widgets.Popover?] = Ref(None)
  let tip_ref : Ref[@widgets.Tooltip?] = Ref(None)
  let pop_text_ref : Ref[@delta.Atom[String]?] = Ref(None)

  let long_copy = "Long reactive auto-sized overlay paragraph that must wrap smoothly across multiple lines without locking single-line height when viewport narrows."
  let medium_copy = "Medium single-line content wider than 220px when viewport expands."

  let host = @app.VirtualHost::new(width=640.0, height=360.0, ctx => {
    let pop_text = ctx.atom(long_copy)
    pop_text_ref.val = Some(pop_text)

    let root = @app.box(ctx)
      ..style(
        @layout.flex_column()
        .with_size(
          @layout.px(ctx.viewport_width()),
          @layout.px(ctx.viewport_height()),
        ),
      )
    let tip_trigger_ref : Ref[@locus.SceneNodeId?] = Ref(None)
    root.children(body => {
      let btn = @app.button(body, () => "Info")
        ..style(
          @layout.flex_row()
          .with_position(@layout.Position::Absolute)
          .with_inset(
            @layout.DimensionEdges::new(
              @layout.px(12.0),
              @layout.auto_dim(),
              @layout.auto_dim(),
              @layout.px(16.0),
            ),
          )
          .with_size(@layout.px(64.0), @layout.px(26.0)),
        )
      tip_trigger_ref.val = Some(btn.scene_node())
    })

    let ol = @app.overlay_layer(ctx).unwrap()
    let pop = @widgets.Popover::try_new(
      ol,
      owner=ctx.scope(),
      config=@widgets.PopoverConfig::new(
        placement=@widgets.OverlayPlacement::BottomStart,
        offset=6.0,
        padding=8.0,
        auto_size=true,
        max_width=None,
        max_height=Some(220.0),
      ),
    ).unwrap()
    pop_ref.val = Some(pop)

    ignore(
      pop.open_at_anchor(
        @locus.Rect::new(20.0, 50.0, 64.0, 26.0),
        mount_layout_content=(open_scope, panel_layout, panel_scene, _r) => {
          let pctx = ctx.child_ctx(
            layout_parent=panel_layout,
            scene_parent=panel_scene,
            scope=open_scope,
          )
          @app.box(pctx)
          ..style(@layout.flex_column().with_padding(@layout.edges_xy(8.0, 6.0)))
          ..children(inner => {
            @app.text(inner, () => pop_text.get())
            ..text_style(
              @layout.TextStyle::new(
                font_size=13.0,
                wrap=@layout.TextWrap::Wrap,
              ),
            )
            .mount()
          })
          .mount()
        },
      ),
    )

    let tip = @widgets.Tooltip::try_new(
      ol,
      owner=ctx.scope(),
      config=@widgets.TooltipConfig::new(
        delay_ms=0L,
        placement=@widgets.OverlayPlacement::BottomStart,
        offset=6.0,
        padding=8.0,
        auto_size=true,
        max_width=None,
        max_height=Some(180.0),
      ),
    ).unwrap()
    match tip_trigger_ref.val {
      Some(tscene) =>
        ignore(tip.bind_trigger(tscene, text=long_copy, scope=ctx.scope()))
      None => ()
    }
    tip_ref.val = Some(tip)
  })

  let pop = pop_ref.val.unwrap()
  let tip = tip_ref.val.unwrap()
  let pop_text = pop_text_ref.val.unwrap()

  // Frame 0: Popover opens wide, followed by 2 idle frames strictly no-op.
  let wide_rect = pop.current_rect().unwrap()
  assert_true(wide_rect.width() > 300.0)
  for _i = 0; _i < 2; _i = _i + 1 {
    ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
    assert_eq(host.last_stats().layout_patches, 0)
    assert_eq(host.last_stats().text_measure_calls, 0)
    assert_true(host.last_stats().is_noop)
  }

  // Narrow viewport -> Popover wraps onto multiple lines (height expands well above single line!).
  ignore(
    host
    .send_event(
      @wire.HostEvent::Resize(width=196.0, height=340.0, scale_factor=1.0),
    )
    .unwrap(),
  )
  let wrapped_rect = pop.current_rect().unwrap()
  assert_true(wrapped_rect.width() <= 180.0 + 1.0e-6)
  assert_true(wrapped_rect.height() > wide_rect.height() + 18.0)
  assert_true(wrapped_rect.height() <= 220.0 + 1.0e-6)
  for _i = 0; _i < 2; _i = _i + 1 {
    ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
    assert_eq(host.last_stats().layout_patches, 0)
    assert_eq(host.last_stats().text_measure_calls, 0)
    assert_true(host.last_stats().is_noop)
  }

  // Open-time reactive text shrink ("OK") -> shrinks width & height cleanly, then idles at is_noop().
  pop_text.set("OK")
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  let short_rect = pop.current_rect().unwrap()
  assert_true(short_rect.width() < 80.0)
  assert_true(short_rect.height() < wrapped_rect.height() - 18.0)
  for _i = 0; _i < 2; _i = _i + 1 {
    ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
    assert_eq(host.last_stats().layout_patches, 0)
    assert_eq(host.last_stats().text_measure_calls, 0)
    assert_true(host.last_stats().is_noop)
  }

  // Widen viewport + reposition + reactive grow -> expands wider than 220px without staying stuck in old narrow box.
  ignore(
    host
    .send_event(
      @wire.HostEvent::Resize(width=640.0, height=360.0, scale_factor=1.0),
    )
    .unwrap(),
  )
  ignore(pop.reposition(@locus.Rect::new(40.0, 60.0, 64.0, 26.0)))
  pop_text.set(medium_copy)
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  let medium_rect = pop.current_rect().unwrap()
  assert_true(medium_rect.width() > 220.0)
  for _i = 0; _i < 2; _i = _i + 1 {
    ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
    assert_eq(host.last_stats().layout_patches, 0)
    assert_eq(host.last_stats().text_measure_calls, 0)
    assert_true(host.last_stats().is_noop)
  }

  assert_true(pop.close())

  // Tooltip: hover trigger -> opens wide -> narrow resize wraps to multi-line -> open-time text update & reposition -> strictly idle is_noop().
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerMove(pointer_id=0, x=40.0, y=24.0, modifiers=0),
    )
    .unwrap(),
  )
  assert_true(tip.is_open())
  let tip_wide = tip.current_rect().unwrap()
  assert_true(tip_wide.width() > 300.0)
  for _i = 0; _i < 2; _i = _i + 1 {
    ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
    assert_eq(host.last_stats().layout_patches, 0)
    assert_eq(host.last_stats().text_measure_calls, 0)
    assert_true(host.last_stats().is_noop)
  }

  ignore(
    host
    .send_event(
      @wire.HostEvent::Resize(width=196.0, height=340.0, scale_factor=1.0),
    )
    .unwrap(),
  )
  let tip_wrapped = tip.current_rect().unwrap()
  assert_true(tip_wrapped.width() <= 180.0 + 1.0e-6)
  assert_true(tip_wrapped.height() > tip_wide.height() + 18.0)
  for _i = 0; _i < 2; _i = _i + 1 {
    ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
    assert_eq(host.last_stats().layout_patches, 0)
    assert_eq(host.last_stats().text_measure_calls, 0)
    assert_true(host.last_stats().is_noop)
  }

  // Open-time tooltip text shrink via LayoutEngine::set_text + reposition.
  let eng = host.app_session().layout_engine()
  let tip_txt = eng.first_child(tip.popup_layout().unwrap()).unwrap()
  assert_true(
    eng.set_text(
      tip_txt,
      "OK",
      text_style=@layout.TextStyle::new(
        font_size=12.0,
        wrap=@layout.TextWrap::Wrap,
      ),
    ),
  )
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  let tip_short = tip.current_rect().unwrap()
  assert_true(tip_short.width() < 70.0)
  assert_true(tip_short.height() < tip_wrapped.height() - 18.0)
  for _i = 0; _i < 2; _i = _i + 1 {
    ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
    assert_eq(host.last_stats().layout_patches, 0)
    assert_eq(host.last_stats().text_measure_calls, 0)
    assert_true(host.last_stats().is_noop)
  }

  assert_true(tip.cancel())
  pop_ref.val = None
  tip_ref.val = None
  pop_text_ref.val = None
  ignore(host.close().unwrap())
  let diag = host.diagnostics()
  assert_true(diag.is_all_strictly_clean())
  assert_eq(diag.pool_active_count, 0)
  assert_eq(diag.pool_violations, 0)
}
