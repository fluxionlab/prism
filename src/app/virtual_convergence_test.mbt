///|
priv struct ChatMsg {
  id : Int32
  body : String
}

///|
fn render_wrapping_chat_row(
  ctx : @app.ViewCtx,
  rctx : @virtual.VirtualRowCtx[ChatMsg, Int32],
) -> Unit {
  let row_view = ctx.child_ctx(
    layout_parent=rctx.row_layout,
    scene_parent=rctx.row_scene,
    scope=rctx.scope,
  )
  @app.box(row_view)
  ..style(
    @layout.flex_column()
    .with_width(@layout.percent(1.0))
    .with_padding(
      @layout.LengthPercentageEdges::new(
        @layout.lp_px(4.0),
        @layout.lp_px(8.0),
        @layout.lp_px(4.0),
        @layout.lp_px(8.0),
      ),
    ),
  )
  ..children(inner => {
    @app.text(inner, () => rctx.item.get().body)
    ..text_style(@layout.TextStyle::default().with_font_size(14.0))
    ..style(@layout.block_style().with_width(@layout.percent(1.0)))
    .mount()
  })
  .mount()
}

///|
fn assert_mounted_rows_contiguous_no_overlap(
  session : @app.AppSession,
  list : @virtual.VirtualList[ChatMsg, Int32],
  start_idx : Int32,
  end_idx : Int32,
) -> Unit raise {
  let layout = session.layout_engine()
  let scene = session.scene_graph()
  let mut prev_bottom : Double? = None
  for idx = start_idx; idx < end_idx; idx = idx + 1 {
    let key = list.key_at(idx).unwrap()
    let info = list.mounted_row_info(key).unwrap()
    let frame = layout.committed_frame(info.row_layout).unwrap().rect()
    let expected_h = list.row_height(idx).unwrap()
    assert_true((frame.height() - expected_h).abs() < 1.0e-3)
    assert_true((info.top - list.row_offset(idx)).abs() < 1.0e-3)
    let world = scene
      .local_to_world_rect(
        info.row_scene,
        @locus.Rect::new(0.0, 0.0, frame.width(), frame.height()),
      )
      .unwrap()
    match prev_bottom {
      Some(pb) => assert_true((world.min_y() - pb).abs() < 1.0e-3)
      None => ()
    }
    prev_bottom = Some(world.max_y())
  }
}

///|
test "REQ-02 / F-01: 360pt narrow column CJK + English wrapping converges in single frame with zero overlap and zero idle patches" {
  let list_ref : Ref[@virtual.VirtualList[ChatMsg, Int32]?] = Ref(None)
  let messages : Array[ChatMsg] = [
    { id: 1, body: "Hi!" },
    {
      id: 2,
      body: "Welcome to Prism desktop chat stream! This paragraph mixes English phrases and 中文长句排版，用来验证 360pt 窄栏在首帧单趟内完成折行高度回写且无任何视觉重叠。",
    },
    {
      id: 3,
      body: "第二条多行中文消息：当虚拟列表以 24pt 估算行高挂载时，AppSession 必须在首帧内通过有界多趟收敛把真实高度写回 FenwickHeights，确保后续消息紧贴底部无重叠、无裁切。",
    },
    { id: 4, body: "Short reply ok." },
    {
      id: 5,
      body: "Long English technical message detailing incremental layout patches, Fenwick tree prefix sums, and zero-allocation wire display list encoding across native, JS, and wasm-gc backends.",
    },
    { id: 6, body: "End of sample." },
  ]

  let host = @app.VirtualHost::new(width=360.0, height=400.0, ctx => {
    let items = ctx.scope().with_scope(() => @delta.rx_list(ctx.runtime(), messages))
    let vl = @app.virtual_list(
      ctx,
      items,
      config=@virtual.VirtualListConfig::new(
        viewport_width=360.0,
        viewport_height=400.0,
        default_row_height=24.0,
        max_height_convergence_passes=3,
      ),
      key_of=m => m.id,
      render_row=rctx => render_wrapping_chat_row(ctx, rctx),
    ).unwrap()
    list_ref.val = Some(vl)
  })

  let vl = list_ref.val.unwrap()
  // Frame 0 must have converged all wrapped rows in a single frame.
  assert_true(vl.stats().height_writebacks > 0)
  assert_true(vl.row_height(1).unwrap() > 40.0)
  assert_true(vl.row_height(2).unwrap() > 40.0)
  assert_true(vl.row_height(4).unwrap() > 40.0)
  assert_mounted_rows_contiguous_no_overlap(host.app_session(), vl, 0, 6)

  // Idle frame after convergence must emit 0 layout patches, 0 text measures, and be no-op.
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  let idle_stats = host.last_stats()
  assert_eq(idle_stats.layout_patches, 0)
  assert_eq(idle_stats.text_measure_calls, 0)
  assert_true(idle_stats.is_noop)

  list_ref.val = None
  ignore(host.close().unwrap())
  assert_true(host.diagnostics().is_all_strictly_clean())
}

///|
test "REQ-02 / F-01: SplitPane width change triggers single-frame re-wrap convergence across VirtualList, VirtualTable, and VirtualTree" {
  let split_ref : Ref[@widgets.SplitPane?] = Ref(None)
  let list_ref : Ref[@virtual.VirtualList[ChatMsg, Int32]?] = Ref(None)
  let table_ref : Ref[@virtual.VirtualTable[ChatMsg, Int32]?] = Ref(None)
  let tree_ref : Ref[@virtual.VirtualTree[String, Int32]?] = Ref(None)

  let msgs : Array[ChatMsg] = [
    {
      id: 1,
      body: "First message with enough text to wrap differently when the SplitPane divider narrows pane_b from 552pt down to 300pt.",
    },
    {
      id: 2,
      body: "第二条中英文混排消息用于测试 SplitPane 拖拽调宽后，VirtualList、VirtualTable 与 VirtualTree 在同一帧完成重排收敛。",
    },
    {
      id: 3,
      body: "Third message verifying contiguous zero-overlap layout after both narrowing and widening the split pane.",
    },
  ]

  let host = @app.VirtualHost::new(width=800.0, height=500.0, ctx => {
    let pane_b_w = ctx.atom(552.0)
    let pane_b_h = ctx.atom(500.0)
    let sp = @app.split_pane(
      ctx,
      config=@widgets.SplitPaneConfig::new(
        direction=@widgets.SplitDirection::Horizontal,
        width=800.0,
        height=500.0,
        initial_size=240.0,
        divider_size=8.0,
        min_first=120.0,
        min_second=220.0,
      ),
      on_change=Some(geom => {
        pane_b_w.set(geom.second_rect.width())
        pane_b_h.set(geom.second_rect.height())
      }),
      pane_a=left => {
        let tree = @app.virtual_tree(
          left,
          roots=[
            @virtual.TreeNodeInput::new(
              key=1,
              data="Workspace Root Node With Long Wrapping Label For Tree Convergence",
              expanded=true,
              children=[
                @virtual.TreeNodeInput::new(
                  key=2,
                  data="Nested Child Node With Wrapping Description Text",
                ),
              ],
            ),
          ],
          config=@virtual.VirtualTreeConfig::new(
            viewport_width=240.0,
            viewport_height=500.0,
            default_row_height=20.0,
            max_height_convergence_passes=3,
          ),
          viewport_size=() => (
            match split_ref.val {
              Some(s) => s.pane_a_width()
              None => 240.0
            },
            match split_ref.val {
              Some(s) => s.pane_a_height()
              None => 500.0
            },
          ),
          render_row=rctx => {
            let rv = left.child_ctx(
              layout_parent=rctx.content_layout,
              scene_parent=rctx.content_scene,
              scope=rctx.scope,
            )
            @app.text(rv, () => rctx.data.get())
            ..text_style(@layout.TextStyle::default().with_font_size(13.0))
            ..style(@layout.block_style().with_width(@layout.percent(1.0)))
            .mount()
          },
        ).unwrap()
        tree_ref.val = Some(tree)
      },
      pane_b=right => {
        @app.box(right)
        ..style(@layout.flex_column().with_size(@layout.percent(1.0), @layout.percent(1.0)))
        ..children(col => {
          let list_items = col
            .scope()
            .with_scope(() => @delta.rx_list(col.runtime(), msgs))
          let vl = @app.virtual_list(
            col,
            list_items,
            config=@virtual.VirtualListConfig::new(
              viewport_width=552.0,
              viewport_height=320.0,
              default_row_height=24.0,
              max_height_convergence_passes=3,
            ),
            key_of=m => m.id,
            render_row=rctx => render_wrapping_chat_row(col, rctx),
            viewport_size=() => (pane_b_w.get(), 320.0),
          ).unwrap()
          list_ref.val = Some(vl)

          let table_items = col
            .scope()
            .with_scope(() => @delta.rx_list(col.runtime(), msgs))
          let vt = @app.virtual_table(
            col,
            table_items,
            columns=[
              @virtual.TableColumn::new(id="id", title="ID", width=60.0),
              @virtual.TableColumn::new(id="body", title="Body", width=260.0),
            ],
            config=@virtual.VirtualTableConfig::new(
              viewport_width=552.0,
              viewport_height=180.0,
              header_height=28.0,
              default_row_height=24.0,
              max_height_convergence_passes=3,
            ),
            key_of=m => m.id,
            render_cell=cctx => {
              let cv = col.child_ctx(
                layout_parent=cctx.cell_layout,
                scene_parent=cctx.cell_scene,
                scope=cctx.scope,
              )
              @app.text(cv, () => {
                if cctx.column_index == 0 {
                  cctx.item.get().id.to_string()
                } else {
                  cctx.item.get().body
                }
              })
              ..text_style(@layout.TextStyle::default().with_font_size(13.0))
              ..style(@layout.block_style().with_width(@layout.percent(1.0)))
              .mount()
            },
            viewport_size=() => (pane_b_w.get(), pane_b_h.get() - 320.0),
          ).unwrap()
          table_ref.val = Some(vt)
        })
        .mount()
      },
    ).unwrap()
    split_ref.val = Some(sp)
    // Also bind tree viewport directly to split's reactive pane_a atoms.
    tree_ref.val
    .unwrap()
    .bind_viewport_size(
      () => (sp.pane_a_width(), sp.pane_a_height()),
      scheduler=ctx.scheduler(),
    )
  })

  let sp = split_ref.val.unwrap()
  let vl = list_ref.val.unwrap()
  let vt = table_ref.val.unwrap()
  let vtree = tree_ref.val.unwrap()

  // Initial wide pane_b (552pt) converged on frame 0.
  assert_eq(vl.viewport_width(), 552.0)
  assert_eq(vt.viewport_width(), 552.0)
  assert_eq(vt.body_viewport_height(), 152.0)
  assert_mounted_rows_contiguous_no_overlap(host.app_session(), vl, 0, 3)
  let wide_h0 = vl.row_height(0).unwrap()
  let wide_h1 = vl.row_height(1).unwrap()

  // Narrow pane_b to 260pt (first_size=532, divider=8, second=260) and render ONE frame!
  ignore(sp.set_first_size(532.0))
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  assert_eq(vl.viewport_width(), 260.0)
  assert_eq(vt.viewport_width(), 260.0)
  assert_eq(vtree.viewport_width(), 532.0)
  let narrow_h0 = vl.row_height(0).unwrap()
  let narrow_h1 = vl.row_height(1).unwrap()
  assert_true(narrow_h0 > wide_h0)
  assert_true(narrow_h1 > wide_h1)
  assert_mounted_rows_contiguous_no_overlap(host.app_session(), vl, 0, 3)
  assert_true(vt.row_height(0).unwrap() > 24.0)

  // Widen pane_b back to 580pt (first_size=212, divider=8, second=580) in ONE frame!
  ignore(sp.set_first_size(212.0))
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  assert_eq(vl.viewport_width(), 580.0)
  assert_true(vl.row_height(0).unwrap() < narrow_h0)
  assert_mounted_rows_contiguous_no_overlap(host.app_session(), vl, 0, 3)

  // Interactive pointer drag on SplitPane divider (from x=216 -> x=466, +250px -> pane_b shrinks 580 -> 330pt)
  // must converge wrapped VirtualList rows in the same PointerMove frame!
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerDown(
        pointer_id=0,
        button=@locus.MouseButton::Left,
        x=216.0,
        y=120.0,
        modifiers=0,
        click_count=1,
      ),
    )
    .unwrap(),
  )
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerMove(
        pointer_id=0,
        x=466.0,
        y=120.0,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  assert_eq(vl.viewport_width(), 330.0)
  assert_mounted_rows_contiguous_no_overlap(host.app_session(), vl, 0, 3)
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerUp(
        pointer_id=0,
        button=@locus.MouseButton::Left,
        x=466.0,
        y=120.0,
        modifiers=0,
        click_count=1,
      ),
    )
    .unwrap(),
  )

  split_ref.val = None
  list_ref.val = None
  table_ref.val = None
  tree_ref.val = None
  ignore(host.close().unwrap())
  assert_true(host.diagnostics().is_all_strictly_clean())
}

///|
test "REQ-02 / F-01: preserve_anchor_at_top=true locks visual anchor at pixel level when prepending heterogeneous messages at scroll_y=0" {
  let list_ref : Ref[@virtual.VirtualList[ChatMsg, Int32]?] = Ref(None)
  let items_ref : Ref[@delta.RxList[ChatMsg]?] = Ref(None)

  let initial : Array[ChatMsg] = [
    { id: 100, body: "Anchor message #100 at top of viewport." },
    { id: 101, body: "Message #101 below anchor." },
    { id: 102, body: "Message #102." },
    { id: 103, body: "Message #103." },
    { id: 104, body: "Message #104." },
    { id: 105, body: "Message #105." },
    { id: 106, body: "Message #106." },
    { id: 107, body: "Message #107." },
    { id: 108, body: "Message #108." },
    { id: 109, body: "Message #109." },
    { id: 110, body: "Message #110." },
    { id: 111, body: "Message #111." },
    { id: 112, body: "Message #112." },
    { id: 113, body: "Message #113." },
    { id: 114, body: "Message #114." },
    { id: 115, body: "Message #115." },
  ]

  let host = @app.VirtualHost::new(width=360.0, height=220.0, ctx => {
    let items = ctx.scope().with_scope(() => @delta.rx_list(ctx.runtime(), initial))
    items_ref.val = Some(items)
    let vl = @app.virtual_list(
      ctx,
      items,
      config=@virtual.VirtualListConfig::new(
        viewport_width=360.0,
        viewport_height=220.0,
        default_row_height=24.0,
        overscan=2,
        preserve_anchor_at_top=true,
        max_height_convergence_passes=3,
      ),
      key_of=m => m.id,
      render_row=rctx => render_wrapping_chat_row(ctx, rctx),
    ).unwrap()
    list_ref.val = Some(vl)
  })

  let vl = list_ref.val.unwrap()
  let items = items_ref.val.unwrap()
  let scene = host.app_session().scene_graph()

  assert_eq(vl.scroll_y(), 0.0)
  let anchor_before = vl.mounted_row_info(100).unwrap()
  let anchor_world_before = scene
    .local_to_world_rect(
      anchor_before.row_scene,
      @locus.Rect::new(0.0, 0.0, 360.0, anchor_before.height),
    )
    .unwrap()

  // Prepend 3 heterogeneous multi-line historical messages at index 0 while scroll_y == 0.0.
  let prepended : Array[ChatMsg] = [
    {
      id: 97,
      body: "Historical message 97: long multi-line English paragraph that wraps onto multiple lines inside the 360pt chat column.",
    },
    {
      id: 98,
      body: "历史消息 98：这是一段较长的中文历史消息记录，实测行高显著大于默认 24pt 估算行高，用于验证头插后锚点不抖动。",
    },
    { id: 99, body: "Historical message 99 (short)." },
  ]
  ignore(items.splice(0, 0, inserted=prepended))

  // Single frame must lock anchor key 100 at its exact pre-prepend screen Y!
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  let anchor_idx = vl.index_of_key(100).unwrap()
  assert_eq(anchor_idx, 3)
  let anchor_after = vl.mounted_row_info(100).unwrap()
  let anchor_world_after = scene
    .local_to_world_rect(
      anchor_after.row_scene,
      @locus.Rect::new(0.0, 0.0, 360.0, anchor_after.height),
    )
    .unwrap()

  assert_true((vl.scroll_y() - vl.row_offset(3)).abs() < 1.0e-3)
  assert_true(
    (anchor_world_after.min_y() - anchor_world_before.min_y()).abs() < 1.0e-3,
  )

  list_ref.val = None
  items_ref.val = None
  ignore(host.close().unwrap())
  assert_true(host.diagnostics().is_all_strictly_clean())
}

///|
test "REQ-02 / F-01: scroll_index_into_view to far unmeasured tall row converges with zero bottom clipping in single frame" {
  let list_ref : Ref[@virtual.VirtualList[ChatMsg, Int32]?] = Ref(None)
  let msgs : Array[ChatMsg] = []
  for i = 0; i < 60; i = i + 1 {
    let body = if i == 45 {
      "Target message #45: very long multi-line message that wraps across many lines inside a 360pt column so its actual measured height is much larger than the 24pt estimate — bottom must NEVER be clipped!"
    } else if i % 5 == 0 {
      "Periodic wrapped message #" +
      i.to_string() +
      " containing extra words to force multi-line height growth on measurement."
    } else {
      "Row " + i.to_string()
    }
    msgs.push({ id: i, body })
  }

  let host = @app.VirtualHost::new(width=360.0, height=180.0, ctx => {
    let items = ctx.scope().with_scope(() => @delta.rx_list(ctx.runtime(), msgs))
    let vl = @app.virtual_list(
      ctx,
      items,
      config=@virtual.VirtualListConfig::new(
        viewport_width=360.0,
        viewport_height=180.0,
        default_row_height=24.0,
        overscan=2,
        max_height_convergence_passes=3,
      ),
      key_of=m => m.id,
      render_row=rctx => render_wrapping_chat_row(ctx, rctx),
    ).unwrap()
    list_ref.val = Some(vl)
  })

  let vl = list_ref.val.unwrap()
  let scene = host.app_session().scene_graph()
  // Row 45 is unmeasured (estimated at 24.0) before jump.
  assert_true(vl.mounted_row_info(45) is None)
  assert_eq(vl.row_height(45), Some(24.0))

  // Jump to row 45 and render ONE frame.
  assert_true(vl.scroll_index_into_view(45))
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())

  let info45 = vl.mounted_row_info(45).unwrap()
  assert_true(info45.height > 60.0)
  let top45 = vl.row_offset(45)
  assert_true(top45 >= vl.scroll_y() - 1.0e-3)
  assert_true(top45 + info45.height <= vl.scroll_y() + vl.viewport_height() + 1.0e-3)

  // Verify scene world coordinates are fully inside viewport world rect.
  let vp_world = scene
    .local_to_world_rect(
      vl.viewport_scene(),
      @locus.Rect::new(0.0, 0.0, vl.viewport_width(), vl.viewport_height()),
    )
    .unwrap()
  let row_world = scene
    .local_to_world_rect(
      info45.row_scene,
      @locus.Rect::new(0.0, 0.0, vl.viewport_width(), info45.height),
    )
    .unwrap()
  assert_true(row_world.min_y() >= vp_world.min_y() - 1.0e-3)
  assert_true(row_world.max_y() <= vp_world.max_y() + 1.0e-3)

  list_ref.val = None
  ignore(host.close().unwrap())
  assert_true(host.diagnostics().is_all_strictly_clean())
}

///|
test "REQ-02 / F-01: max_height_convergence_passes=0 performs zero extra convergence passes, and 4K CaretBlinkTick keeps micro-damage < 1000 px^2" {
  let zero_list_ref : Ref[@virtual.VirtualList[ChatMsg, Int32]?] = Ref(None)
  let conv_list_ref : Ref[@virtual.VirtualList[ChatMsg, Int32]?] = Ref(None)

  let msgs : Array[ChatMsg] = [
    {
      id: 1,
      body: "Long wrapped message that exceeds default 24pt estimate when measured inside the 360pt column width.",
    },
    { id: 2, body: "Second row." },
  ]

  let host = @app.VirtualHost::new(width=3840.0, height=2160.0, ctx => {
    @app.box(ctx)
    ..style(
      @layout.flex_column()
      .with_size(@layout.px(3840.0), @layout.px(2160.0))
      .with_gap(@layout.lp_px(12.0), @layout.lp_px(12.0)),
    )
    ..children(col => {
      let items0 = col.scope().with_scope(() => @delta.rx_list(col.runtime(), msgs))
      let vl0 = @app.virtual_list(
        col,
        items0,
        config=@virtual.VirtualListConfig::new(
          viewport_width=360.0,
          viewport_height=200.0,
          default_row_height=24.0,
          max_height_convergence_passes=0,
        ),
        key_of=m => m.id,
        render_row=rctx => render_wrapping_chat_row(col, rctx),
      ).unwrap()
      zero_list_ref.val = Some(vl0)

      let items1 = col.scope().with_scope(() => @delta.rx_list(col.runtime(), msgs))
      let vl1 = @app.virtual_list(
        col,
        items1,
        config=@virtual.VirtualListConfig::new(
          viewport_width=360.0,
          viewport_height=200.0,
          default_row_height=24.0,
          max_height_convergence_passes=2,
        ),
        key_of=m => m.id,
        render_row=rctx => render_wrapping_chat_row(col, rctx),
      ).unwrap()
      conv_list_ref.val = Some(vl1)

      @app.text_editor(
        col,
        initial_text="4K caret blink guard",
        focus_key="guard-ed",
        focused=true,
      ).mount()
    })
    .mount()
  })

  let vl0 = zero_list_ref.val.unwrap()
  let vl1 = conv_list_ref.val.unwrap()

  // max_height_convergence_passes == 0 MUST perform ZERO height writebacks.
  assert_eq(vl0.stats().height_writebacks, 0)
  assert_eq(vl0.row_height(0), Some(24.0))
  // Sibling with max_height_convergence_passes == 2 DID converge.
  assert_true(vl1.stats().height_writebacks > 0)
  assert_true(vl1.row_height(0).unwrap() > 24.0)

  // Idle frame on 4K must produce 0 layout patches and be no-op.
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  let idle_st = host.last_stats()
  assert_eq(idle_st.layout_patches, 0)
  assert_eq(idle_st.text_measure_calls, 0)
  assert_true(idle_st.is_noop)

  // CaretBlinkTick (OFF & ON) on 4K with mounted virtual containers must keep
  // layout_patches == 0, text_measure_calls == 0, and damage_area < 1000 px^2.
  ignore(host.send_event(@wire.HostEvent::CaretBlinkTick).unwrap())
  let blink_off = host.last_stats()
  assert_eq(blink_off.layout_patches, 0)
  assert_eq(blink_off.text_measure_calls, 0)
  assert_eq(blink_off.damage_rect_count, 1)
  assert_true(blink_off.damage_area > 0.0 && blink_off.damage_area < 1000.0)

  ignore(host.send_event(@wire.HostEvent::CaretBlinkTick).unwrap())
  let blink_on = host.last_stats()
  assert_eq(blink_on.layout_patches, 0)
  assert_eq(blink_on.text_measure_calls, 0)
  assert_eq(blink_on.damage_rect_count, 1)
  assert_true(blink_on.damage_area > 0.0 && blink_on.damage_area < 1000.0)

  zero_list_ref.val = None
  conv_list_ref.val = None
  ignore(host.close().unwrap())
  assert_true(host.diagnostics().is_all_strictly_clean())
}

///|
test "@app.virtual_tree keeps imperative projection and inner_list synchronous before render_frame and converges tall rows in 1 frame" {
  let tree_ref : Ref[@virtual.VirtualTree[String, Int32]?] = Ref(None)
  let initial_roots = [
    @virtual.TreeNodeInput::new(key=1, data="Folder A", expanded=false, children=[
      @virtual.TreeNodeInput::new(key=11, data="Leaf 1"),
      @virtual.TreeNodeInput::new(key=12, data="Leaf 2"),
    ]),
    @virtual.TreeNodeInput::new(key=2, data="Folder B", expanded=true, children=[
      @virtual.TreeNodeInput::new(key=21, data="Item B1"),
      @virtual.TreeNodeInput::new(key=22, data="Item B2"),
      @virtual.TreeNodeInput::new(key=23, data="Item B3"),
      @virtual.TreeNodeInput::new(
        key=24,
        data="Tall target bookmark note that wraps across multiple lines inside a narrow 220pt sidebar viewport so measured height exceeds default 28pt",
      ),
    ]),
  ]

  let host = @app.VirtualHost::new(
    width=260.0,
    height=140.0,
    ctx => {
      let vt = @app.virtual_tree(
        ctx,
        roots=initial_roots,
        config=@virtual.VirtualTreeConfig::new(
          viewport_width=220.0,
          viewport_height=120.0,
          default_row_height=28.0,
          indent_width=14.0,
          max_height_convergence_passes=2,
        ),
        estimate_height=Some((text, _depth) => {
          if text.length() > 60 {
            28.0
          } else {
            28.0
          }
        }),
        render_row=rctx => {
          let row_view = ctx.child_ctx(
            layout_parent=rctx.content_layout,
            scene_parent=rctx.content_scene,
            scope=rctx.scope,
          )
          @app.text(row_view, () => rctx.data.get())
          ..text_style(@layout.TextStyle::default().with_font_size(14.0))
          ..style(@layout.block_style().with_width(@layout.percent(1.0)))
          .mount()
        },
      ).unwrap()
      tree_ref.val = Some(vt)
      ctx.scope().on_cleanup(() => tree_ref.val = None)
    },
  )

  let vt = tree_ref.val.unwrap()
  assert_eq(vt.visible_count(), 6)

  // Imperative expand / collapse / replace_roots / update_node_data MUST update
  // visible_count and visible_index_of synchronously BEFORE render_frame().
  assert_eq(vt.expand(1), Ok(true))
  assert_eq(vt.visible_count(), 8)
  assert_eq(vt.visible_index_of(24), Some(7))
  assert_eq(vt.update_node_data(12, "Leaf 2 updated"), Ok(()))

  // Live filter simulation: replace_roots -> immediate visible_count() without render_frame!
  let filtered_roots = [
    @virtual.TreeNodeInput::new(key=1, data="Folder A", expanded=true, children=[
      @virtual.TreeNodeInput::new(key=12, data="Leaf 2 updated"),
    ]),
  ]
  assert_eq(vt.replace_roots(filtered_roots), Ok(()))
  assert_eq(vt.visible_count(), 2)
  assert_eq(vt.visible_index_of(12), Some(1))

  // Clear filter: replace_roots back to full expanded tree -> synchronous 8 rows
  // and scroll_index_into_view on tall row 24 in the same handler!
  let full_expanded = [
    @virtual.TreeNodeInput::new(key=1, data="Folder A", expanded=true, children=[
      @virtual.TreeNodeInput::new(key=11, data="Leaf 1"),
      @virtual.TreeNodeInput::new(key=12, data="Leaf 2 updated"),
    ]),
    @virtual.TreeNodeInput::new(key=2, data="Folder B", expanded=true, children=[
      @virtual.TreeNodeInput::new(key=21, data="Item B1"),
      @virtual.TreeNodeInput::new(key=22, data="Item B2"),
      @virtual.TreeNodeInput::new(key=23, data="Item B3"),
      @virtual.TreeNodeInput::new(
        key=24,
        data="Tall target bookmark note that wraps across multiple lines inside a narrow 220pt sidebar viewport so measured height exceeds default 28pt",
      ),
    ]),
  ]
  assert_eq(vt.replace_roots(full_expanded), Ok(()))
  assert_eq(vt.visible_count(), 8)
  let target_idx = vt.visible_index_of(24).unwrap()
  assert_eq(target_idx, 7)
  assert_true(vt.scroll_index_into_view(target_idx))

  // Single render_frame() converges the tall row height and keeps target row 24 unclipped!
  ignore(host.render_frame().unwrap())
  let tall_h = vt.row_height(target_idx).unwrap()
  assert_true(tall_h > 28.0)
  let top = vt.row_offset(target_idx)
  assert_true(top >= vt.scroll_y() - 1.0e-3)
  assert_true(top + tall_h <= vt.scroll_y() + vt.viewport_height() + 1.0e-3)

  tree_ref.val = None
  ignore(host.close().unwrap())
  assert_true(host.diagnostics().is_all_strictly_clean())
}
