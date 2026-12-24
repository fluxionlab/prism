///|
test "REQ-09: TextEditorView desktop standard shortcuts on macOS and Windows with Shift selection, Undo/Redo, and precedence" {
  // 1. macOS: Cmd+Left/Right/Up/Down/Backspace, Shift selection, PageUp/PageDown, Option printable, and explicit shortcut precedence.
  let mac_ed_ref : Ref[@editor.TextEditorView?] = Ref(None)
  let mac_override_hits : Ref[Int32] = Ref(0)
  let mac_override_active : Ref[Bool] = Ref(false)

  let buf = StringBuilder()
  for i = 0; i < 20; i = i + 1 {
    if i > 0 {
      buf.write_string("\n")
    }
    buf.write_string("Line ")
    if i < 10 {
      buf.write_string("0")
    }
    buf.write_string(i.to_string())
    buf.write_string(" text")
  }
  let initial_doc = buf.to_string()

  let mac_host = @app.VirtualHost::new(
    width=400.0,
    height=300.0,
    platform=@focus.PlatformKind::MacOS,
    ctx => {
      let ed = @app.text_editor(
        ctx,
        initial_text=initial_doc,
        config=@editor.EditorConfig::new(single_line=false),
        style=@editor.EditorViewStyle::new(
          box_style=@layout.flex_column()
            .with_size(@layout.px(260.0), @layout.px(80.0))
            .with_padding(@layout.edges_xy(4.0, 4.0)),
          text_style=@layout.TextStyle::new(font_size=16.0),
          caret_width=2.0,
        ),
        focused=true,
        a11y_name="Mac Editor",
      )
      mac_ed_ref.val = Some(ed.view)
      ignore(
        ctx.register_shortcut(
          @focus.ShortcutCombo::primary(@focus.KeyCode::ArrowLeft),
          sctx => {
            if mac_override_active.val {
              mac_override_hits.val = mac_override_hits.val + 1
              sctx.consume()
            }
          },
          priority=10,
        ),
      )
    },
  )

  let mac_ed = mac_ed_ref.val.unwrap()
  let doc_len = mac_ed.state().utf16_len()

  // Cmd+Up -> doc start (0)
  ignore(
    mac_host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_ARROW_UP,
        key_arg=0,
        modifiers=@wire.MODIFIER_META,
        text="",
      ),
    )
    .unwrap(),
  )
  assert_eq(mac_ed.state().caret_offset(), 0)
  assert_true(mac_ed.scroll_y().abs() < 0.001)

  // Cmd+Right -> line 0 end ("Line 00 text" = 12)
  ignore(
    mac_host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_ARROW_RIGHT,
        key_arg=0,
        modifiers=@wire.MODIFIER_META,
        text="",
      ),
    )
    .unwrap(),
  )
  assert_eq(mac_ed.state().caret_offset(), 12)

  // Cmd+Shift+Left -> selects entire line 0 [0, 12)
  ignore(
    mac_host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_ARROW_LEFT,
        key_arg=0,
        modifiers=@wire.MODIFIER_META | @wire.MODIFIER_SHIFT,
        text="",
      ),
    )
    .unwrap(),
  )
  assert_eq(mac_ed.state().selected_text(), "Line 00 text")

  // Cmd+Down -> doc end (doc_len)
  ignore(
    mac_host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_ARROW_DOWN,
        key_arg=0,
        modifiers=@wire.MODIFIER_META,
        text="",
      ),
    )
    .unwrap(),
  )
  assert_eq(mac_ed.state().caret_offset(), doc_len)

  // Cmd+Backspace at end of last line ("Line 19 text") deletes only that line's text.
  ignore(
    mac_host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_BACKSPACE,
        key_arg=0,
        modifiers=@wire.MODIFIER_META,
        text="",
      ),
    )
    .unwrap(),
  )
  assert_eq(mac_ed.state().utf16_len(), doc_len - 12)

  // Cmd+Z undoes Cmd+Backspace completely.
  ignore(
    mac_host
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
  assert_eq(mac_ed.state().committed_text(), initial_doc)

  // Cmd+Shift+Up from doc end selects whole document.
  ignore(
    mac_host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_ARROW_UP,
        key_arg=0,
        modifiers=@wire.MODIFIER_META | @wire.MODIFIER_SHIFT,
        text="",
      ),
    )
    .unwrap(),
  )
  assert_eq(mac_ed.state().selected_range().start, 0)
  assert_eq(mac_ed.state().selected_range().end, doc_len)

  // Collapse at doc start, then PageDown + Shift+PageDown + PageUp.
  ignore(
    mac_host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_ARROW_UP,
        key_arg=0,
        modifiers=@wire.MODIFIER_META,
        text="",
      ),
    )
    .unwrap(),
  )
  assert_eq(mac_ed.state().caret_offset(), 0)
  ignore(
    mac_host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_PAGE_DOWN,
        key_arg=0,
        modifiers=0,
        text="",
      ),
    )
    .unwrap(),
  )
  let after_pd = mac_ed.state().caret_offset()
  assert_true(after_pd >= 39) // at least 3 lines of 13 chars each
  assert_true(mac_ed.scroll_y() > 0.0)

  ignore(
    mac_host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_PAGE_DOWN,
        key_arg=0,
        modifiers=@wire.MODIFIER_SHIFT,
        text="",
      ),
    )
    .unwrap(),
  )
  assert_eq(mac_ed.state().selected_range().start, after_pd)
  assert_true(mac_ed.state().selected_range().end >= after_pd + 39)

  ignore(
    mac_host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_PAGE_UP,
        key_arg=0,
        modifiers=0,
        text="",
      ),
    )
    .unwrap(),
  )
  assert_true(mac_ed.state().caret_offset() <= after_pd)

  // Explicit shortcut takes precedence over editor Cmd+Left when consuming.
  mac_ed.set_caret(5)
  mac_override_active.val = true
  ignore(
    mac_host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_ARROW_LEFT,
        key_arg=0,
        modifiers=@wire.MODIFIER_META,
        text="",
      ),
    )
    .unwrap(),
  )
  assert_eq(mac_override_hits.val, 1)
  assert_eq(mac_ed.state().caret_offset(), 5)

  // Option printable char still inserts cleanly.
  ignore(
    mac_host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_CHAR,
        key_arg=101,
        modifiers=@wire.MODIFIER_ALT,
        text="é",
      ),
    )
    .unwrap(),
  )
  assert_eq(mac_ed.state().caret_offset(), 6)

  mac_ed_ref.val = None
  ignore(mac_host.close().unwrap())
  assert_true(mac_host.diagnostics().is_all_strictly_clean())

  // 2. Windows: Ctrl+Home/End (with Shift), plain Home/End, PageUp/PageDown, and AltGr / pure Ctrl preservation.
  let win_ed_ref : Ref[@editor.TextEditorView?] = Ref(None)
  let win_host = @app.VirtualHost::new(
    width=400.0,
    height=300.0,
    platform=@focus.PlatformKind::Windows,
    ctx => {
      let ed = @app.text_editor(
        ctx,
        initial_text="First line\nSecond line\nThird line\nFourth line\nFifth line\nSixth line\nSeventh line\nEighth line",
        config=@editor.EditorConfig::new(single_line=false),
        style=@editor.EditorViewStyle::new(
          box_style=@layout.flex_column()
            .with_size(@layout.px(240.0), @layout.px(60.0))
            .with_padding(@layout.edges_xy(4.0, 4.0)),
          text_style=@layout.TextStyle::new(font_size=16.0),
          caret_width=2.0,
        ),
        focused=true,
        a11y_name="Win Editor",
      )
      win_ed_ref.val = Some(ed.view)
    },
  )
  let win_ed = win_ed_ref.val.unwrap()
  let win_len = win_ed.state().utf16_len()

  // Ctrl+Home -> doc start (0)
  ignore(
    win_host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_HOME,
        key_arg=0,
        modifiers=@wire.MODIFIER_CTRL,
        text="",
      ),
    )
    .unwrap(),
  )
  assert_eq(win_ed.state().caret_offset(), 0)

  // Plain End -> line 1 end ("First line" = 10)
  ignore(
    win_host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_END,
        key_arg=0,
        modifiers=0,
        text="",
      ),
    )
    .unwrap(),
  )
  assert_eq(win_ed.state().caret_offset(), 10)

  // Ctrl+Shift+End -> selects from 10 to doc end
  ignore(
    win_host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_END,
        key_arg=0,
        modifiers=@wire.MODIFIER_CTRL | @wire.MODIFIER_SHIFT,
        text="",
      ),
    )
    .unwrap(),
  )
  assert_eq(win_ed.state().selected_range().start, 10)
  assert_eq(win_ed.state().selected_range().end, win_len)

  // Ctrl+End -> collapsed at doc end; PageUp jumps up; Ctrl+Shift+Home selects to 0.
  ignore(
    win_host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_END,
        key_arg=0,
        modifiers=@wire.MODIFIER_CTRL,
        text="",
      ),
    )
    .unwrap(),
  )
  assert_eq(win_ed.state().caret_offset(), win_len)

  ignore(
    win_host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_PAGE_UP,
        key_arg=0,
        modifiers=0,
        text="",
      ),
    )
    .unwrap(),
  )
  let win_after_pu = win_ed.state().caret_offset()
  assert_true(win_after_pu < win_len - 12)

  ignore(
    win_host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_HOME,
        key_arg=0,
        modifiers=@wire.MODIFIER_CTRL | @wire.MODIFIER_SHIFT,
        text="",
      ),
    )
    .unwrap(),
  )
  assert_eq(win_ed.state().selected_range().start, 0)
  assert_eq(win_ed.state().selected_range().end, win_after_pu)

  // AltGr printable char still inserts, pure Ctrl+k stays blocked.
  win_ed.set_caret(0)
  let before_win_text = win_ed.state().committed_text()
  ignore(
    win_host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_CHAR,
        key_arg=107,
        modifiers=@wire.MODIFIER_CTRL,
        text="k",
      ),
    )
    .unwrap(),
  )
  assert_eq(win_ed.state().committed_text(), before_win_text)
  ignore(
    win_host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_CHAR,
        key_arg=50,
        modifiers=@wire.MODIFIER_CTRL | @wire.MODIFIER_ALT,
        text="@",
      ),
    )
    .unwrap(),
  )
  assert_eq(win_ed.state().committed_text(), "@" + before_win_text)

  win_ed_ref.val = None
  ignore(win_host.close().unwrap())
  assert_true(win_host.diagnostics().is_all_strictly_clean())
}

///|
test "REQ-09 / R-02: @app virtual containers default Wheel and ScrollView(delegate_scroll_offset=true) no double-scroll isolation" {
  // 1. Standalone @app.virtual_list, @app.virtual_table (with header horizontal sync), and @app.virtual_tree respond to PointerWheel.
  let vl_ref : Ref[@virtual.VirtualList[Int32, Int32]?] = Ref(None)
  let vt_ref : Ref[@virtual.VirtualTable[Int32, Int32]?] = Ref(None)
  let vtree_ref : Ref[@virtual.VirtualTree[String, Int32]?] = Ref(None)

  let host1 = @app.VirtualHost::new(width=800.0, height=400.0, ctx => {
    @app.box(ctx)
    ..style(
      @layout.flex_row()
      .with_size(@layout.px(800.0), @layout.px(400.0))
      .with_column_gap(@layout.lp_px(10.0)),
    )
    ..children(row => {
      let rt = row.runtime()
      let items_arr : Array[Int32] = []
      for i = 0; i < 40; i = i + 1 {
        items_arr.push(i)
      }
      let list_items = row
        .scope()
        .with_scope(() => @delta.rx_list(rt, items_arr))
      let vl = @app.virtual_list(
        row,
        list_items,
        config=@virtual.VirtualListConfig::new(
          viewport_width=220.0,
          viewport_height=120.0,
          default_row_height=24.0,
        ),
        key_of=x => x,
        render_row=r => {
          let n = r.layout.create_node(
            style=@layout.block_style().with_height(@layout.px(24.0)),
            owner=r.scope,
          )
          ignore(r.layout.append_child(r.row_layout, n))
        },
      ).unwrap()
      vl_ref.val = Some(vl)

      let table_items = row
        .scope()
        .with_scope(() => @delta.rx_list(rt, items_arr))
      let vt = @app.virtual_table(
        row,
        table_items,
        columns=[
          @virtual.TableColumn::new(id="a", title="A", width=260.0),
          @virtual.TableColumn::new(id="b", title="B", width=260.0),
        ],
        config=@virtual.VirtualTableConfig::new(
          viewport_width=240.0,
          viewport_height=140.0,
          header_height=28.0,
          default_row_height=24.0,
        ),
        key_of=x => x,
        render_cell=c => {
          let n = c.layout.create_node(
            style=@layout.block_style().with_height(@layout.px(24.0)),
            owner=c.scope,
          )
          ignore(c.layout.append_child(c.cell_layout, n))
        },
      ).unwrap()
      vt_ref.val = Some(vt)

      let children : Array[@virtual.TreeNodeInput[String, Int32]] = []
      for i = 1; i <= 25; i = i + 1 {
        children.push(
          @virtual.TreeNodeInput::new(key=i, data="N" + i.to_string()),
        )
      }
      let vtree = @app.virtual_tree(
        row,
        roots=[
          @virtual.TreeNodeInput::new(
            key=0,
            data="Root",
            children~,
            expanded=true,
          ),
        ],
        config=@virtual.VirtualTreeConfig::new(
          viewport_width=220.0,
          viewport_height=120.0,
          default_row_height=24.0,
        ),
        render_row=r => {
          let n = r.layout.create_node(
            style=@layout.block_style().with_height(@layout.px(24.0)),
            owner=r.scope,
          )
          ignore(r.layout.append_child(r.content_layout, n))
        },
      ).unwrap()
      vtree_ref.val = Some(vtree)
    })
    .mount()
  })

  let vl = vl_ref.val.unwrap()
  let vt = vt_ref.val.unwrap()
  let vtree = vtree_ref.val.unwrap()
  let scene1 = host1.app_session().scene_graph()

  let vl_rect = @widgets.anchor_world_rect(scene1, vl.viewport_scene()).unwrap()
  let vt_rect = @widgets.anchor_world_rect(scene1, vt.root_scene()).unwrap()
  let vtree_rect = @widgets.anchor_world_rect(scene1, vtree.viewport_scene()).unwrap()

  // Wheel VirtualList
  ignore(
    host1
    .send_event(
      @wire.HostEvent::PointerWheel(
        pointer_id=0,
        x=vl_rect.min_x() + 20.0,
        y=vl_rect.min_y() + 20.0,
        delta_x=0.0,
        delta_y=60.0,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  assert_eq(vl.scroll_y(), 60.0)

  // Wheel VirtualTable (vertical + horizontal -> header synced!)
  ignore(
    host1
    .send_event(
      @wire.HostEvent::PointerWheel(
        pointer_id=0,
        x=vt_rect.min_x() + 20.0,
        y=vt_rect.min_y() + 50.0,
        delta_x=70.0,
        delta_y=45.0,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  assert_eq(vt.scroll_x(), 70.0)
  assert_eq(vt.scroll_y(), 45.0)
  assert_eq(
    scene1.scroll_offset(vt.header_viewport_scene()),
    Some(@locus.Vec2::new(70.0, 0.0)),
  )

  // Wheel VirtualTree
  ignore(
    host1
    .send_event(
      @wire.HostEvent::PointerWheel(
        pointer_id=0,
        x=vtree_rect.min_x() + 20.0,
        y=vtree_rect.min_y() + 20.0,
        delta_x=0.0,
        delta_y=55.0,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  assert_eq(vtree.scroll_y(), 55.0)

  vl_ref.val = None
  vt_ref.val = None
  vtree_ref.val = None
  ignore(host1.close().unwrap())
  assert_true(host1.diagnostics().is_all_strictly_clean())

  // 2. ScrollView(delegate_scroll_offset=true) wrapping VirtualList & VirtualTable (including via intermediate box):
  //    MUST scroll exactly once via ScrollView on_scroll (ZERO double-scroll conflict).
  let sv_list_ref : Ref[@widgets.ScrollView?] = Ref(None)
  let del_vl_ref : Ref[@virtual.VirtualList[Int32, Int32]?] = Ref(None)
  let sv_table_ref : Ref[@widgets.ScrollView?] = Ref(None)
  let del_vt_ref : Ref[@virtual.VirtualTable[Int32, Int32]?] = Ref(None)
  let list_on_scroll_calls : Ref[Int32] = Ref(0)
  let table_on_scroll_calls : Ref[Int32] = Ref(0)

  let host2 = @app.VirtualHost::new(width=600.0, height=300.0, ctx => {
    @app.box(ctx)
    ..style(
      @layout.flex_row()
      .with_size(@layout.px(600.0), @layout.px(300.0))
      .with_column_gap(@layout.lp_px(12.0)),
    )
    ..children(row => {
      let rt = row.runtime()
      let items_arr : Array[Int32] = []
      for i = 0; i < 50; i = i + 1 {
        items_arr.push(i)
      }
      let list_items = row
        .scope()
        .with_scope(() => @delta.rx_list(rt, items_arr))
      let sv_l = @app.scroll_view(
        row,
        config=@widgets.ScrollViewConfig::new(
          viewport_width=240.0,
          viewport_height=140.0,
          content_width=Some(240.0),
          content_height=Some(1200.0),
          delegate_scroll_offset=true,
        ),
        on_scroll=Some((sx, sy) => {
          list_on_scroll_calls.val = list_on_scroll_calls.val + 1
          match del_vl_ref.val {
            Some(vl) => ignore(vl.set_scroll_offset(sx, sy))
            None => ()
          }
        }),
        content=sv_ctx => {
          // Wrap inside an intermediate box to verify delegated_scroll_parent propagation!
          @app.box(sv_ctx)
          ..style(@layout.flex_column())
          ..children(box_ctx => {
            let vl = @app.virtual_list(
              box_ctx,
              list_items,
              config=@virtual.VirtualListConfig::new(
                viewport_width=240.0,
                viewport_height=140.0,
                default_row_height=24.0,
              ),
              key_of=x => x,
              render_row=r => {
                let n = r.layout.create_node(
                  style=@layout.block_style().with_height(@layout.px(24.0)),
                  owner=r.scope,
                )
                ignore(r.layout.append_child(r.row_layout, n))
              },
            ).unwrap()
            del_vl_ref.val = Some(vl)
          })
          .mount()
        },
      ).unwrap()
      sv_list_ref.val = Some(sv_l)

      let table_items = row
        .scope()
        .with_scope(() => @delta.rx_list(rt, items_arr))
      let sv_t = @app.scroll_view(
        row,
        config=@widgets.ScrollViewConfig::new(
          viewport_width=260.0,
          viewport_height=140.0,
          content_width=Some(520.0),
          content_height=Some(1200.0),
          delegate_scroll_offset=true,
        ),
        on_scroll=Some((sx, sy) => {
          table_on_scroll_calls.val = table_on_scroll_calls.val + 1
          match del_vt_ref.val {
            Some(vt) => ignore(vt.set_scroll_offset(sx, sy))
            None => ()
          }
        }),
        content=sv_ctx => {
          let vt = @app.virtual_table(
            sv_ctx,
            table_items,
            columns=[
              @virtual.TableColumn::new(id="x", title="X", width=260.0),
              @virtual.TableColumn::new(id="y", title="Y", width=260.0),
            ],
            config=@virtual.VirtualTableConfig::new(
              viewport_width=260.0,
              viewport_height=140.0,
              header_height=28.0,
              default_row_height=24.0,
            ),
            key_of=x => x,
            render_cell=c => {
              let n = c.layout.create_node(
                style=@layout.block_style().with_height(@layout.px(24.0)),
                owner=c.scope,
              )
              ignore(c.layout.append_child(c.cell_layout, n))
            },
          ).unwrap()
          del_vt_ref.val = Some(vt)
        },
      ).unwrap()
      sv_table_ref.val = Some(sv_t)
    })
    .mount()
  })

  let sv_l = sv_list_ref.val.unwrap()
  let del_vl = del_vl_ref.val.unwrap()
  let sv_t = sv_table_ref.val.unwrap()
  let del_vt = del_vt_ref.val.unwrap()
  let scene2 = host2.app_session().scene_graph()

  let svl_rect = @widgets.anchor_world_rect(scene2, sv_l.root_scene()).unwrap()
  let svt_rect = @widgets.anchor_world_rect(scene2, sv_t.root_scene()).unwrap()

  // Single wheel delta_y=40 -> both ScrollView and VirtualList move by EXACTLY 40.0 (not 80.0!).
  ignore(
    host2
    .send_event(
      @wire.HostEvent::PointerWheel(
        pointer_id=0,
        x=svl_rect.min_x() + 20.0,
        y=svl_rect.min_y() + 20.0,
        delta_x=0.0,
        delta_y=40.0,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  assert_eq(list_on_scroll_calls.val, 1)
  assert_eq(sv_l.scroll_y(), 40.0)
  assert_eq(del_vl.scroll_y(), 40.0)

  // Single diagonal wheel on delegated ScrollView+VirtualTable -> exact single move + header synced.
  ignore(
    host2
    .send_event(
      @wire.HostEvent::PointerWheel(
        pointer_id=0,
        x=svt_rect.min_x() + 20.0,
        y=svt_rect.min_y() + 50.0,
        delta_x=35.0,
        delta_y=50.0,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  assert_eq(table_on_scroll_calls.val, 1)
  assert_eq(sv_t.scroll_x(), 35.0)
  assert_eq(sv_t.scroll_y(), 50.0)
  assert_eq(del_vt.scroll_x(), 35.0)
  assert_eq(del_vt.scroll_y(), 50.0)
  assert_eq(
    scene2.scroll_offset(del_vt.header_viewport_scene()),
    Some(@locus.Vec2::new(35.0, 0.0)),
  )

  sv_list_ref.val = None
  del_vl_ref.val = None
  sv_table_ref.val = None
  del_vt_ref.val = None
  ignore(host2.close().unwrap())
  assert_true(host2.diagnostics().is_all_strictly_clean())
}

///|
test "REQ-09 / N-05: @app.button disabled, bind_disabled, disabled_color, cursor hygiene, focusable Enter/Space activation, and A11y interception" {
  let is_disabled_atom_ref : Ref[@delta.Atom[Bool]?] = Ref(None)
  let show_dyn_atom_ref : Ref[@delta.Atom[Bool]?] = Ref(None)
  let static_btn_ref : Ref[@app.ButtonBuilder?] = Ref(None)
  let reactive_btn_ref : Ref[@app.ButtonBuilder?] = Ref(None)
  let a11y_first_btn_ref : Ref[@app.ButtonBuilder?] = Ref(None)
  let static_clicks : Ref[Int32] = Ref(0)
  let reactive_clicks : Ref[Int32] = Ref(0)
  let a11y_first_clicks : Ref[Int32] = Ref(0)

  let custom_disabled_color = @locus.Color::from_rgb8(120, 125, 130)
  let custom_normal_color = @locus.Color::from_rgb8(20, 110, 220)

  let host = @app.VirtualHost::new(width=600.0, height=320.0, ctx => {
    let is_disabled = ctx.atom(false)
    let show_dyn = ctx.atom(true)
    is_disabled_atom_ref.val = Some(is_disabled)
    show_dyn_atom_ref.val = Some(show_dyn)

    @app.box(ctx)
    ..style(
      @layout.flex_column()
      .with_size(@layout.px(600.0), @layout.px(320.0))
      .with_padding(@layout.edges_uniform(12.0))
      .with_row_gap(@layout.lp_px(12.0)),
    )
    ..children(col => {
      // Button 1: statically disabled + custom disabled_color + focusable + a11y
      let b1 = @app.button(col, () => "Static Disabled")
        ..style(
          @layout.flex_row().with_size(@layout.px(160.0), @layout.px(36.0)),
        )
        ..colors(
          normal=custom_normal_color,
          hover=@locus.Color::from_rgb8(40, 130, 240),
          pressed=@locus.Color::from_rgb8(10, 90, 200),
        )
        ..disabled_color(custom_disabled_color)
        ..disabled(true)
        ..on_click(() => static_clicks.val = static_clicks.val + 1)
        ..focusable(key="static-btn")
        ..a11y(name="Static Disabled Btn")
        .handle()
      static_btn_ref.val = Some(b1)

      // Button 2: dynamically mounted, reactive bind_disabled + custom cursor + focusable + a11y
      col.mount_dynamic(() => show_dyn.get(), dyn_ctx => {
        let b2 = @app.button(dyn_ctx, () => "Reactive Btn")
          ..style(
            @layout.flex_row().with_size(@layout.px(160.0), @layout.px(36.0)),
          )
          ..colors(
            normal=custom_normal_color,
            hover=@locus.Color::from_rgb8(40, 130, 240),
            pressed=@locus.Color::from_rgb8(10, 90, 200),
          )
          ..disabled_color(custom_disabled_color)
          ..cursor(@wire.CursorKind::ResizeEW)
          ..on_click(() => reactive_clicks.val = reactive_clicks.val + 1)
          ..focusable(key="reactive-btn")
          ..a11y(name="Reactive Btn")
          ..bind_disabled(() => is_disabled.get())
          .handle()
        reactive_btn_ref.val = Some(b2)
      })

      // Button 3: a11y() called BEFORE focusable() -> must still link focus node & A11Y_ACTION_MASK_FOCUS
      let b3 = @app.button(col, () => "Order Check")
        ..style(
          @layout.flex_row().with_size(@layout.px(160.0), @layout.px(36.0)),
        )
        ..on_click(() => a11y_first_clicks.val = a11y_first_clicks.val + 1)
        ..a11y(name="Order Check Btn")
        ..focusable(key="order-btn")
        .handle()
      a11y_first_btn_ref.val = Some(b3)
    })
    .mount()
  })

  let session = host.app_session()
  let scene = session.scene_graph()
  let fm = session.focus_manager()
  let a11y = session.a11y_tree()
  let b1 = static_btn_ref.val.unwrap()
  let b2 = reactive_btn_ref.val.unwrap()
  let b3 = a11y_first_btn_ref.val.unwrap()
  let is_disabled = is_disabled_atom_ref.val.unwrap()
  let show_dyn = show_dyn_atom_ref.val.unwrap()

  let b1_rect = @widgets.anchor_world_rect(scene, b1.scene_node()).unwrap()
  let b2_rect = @widgets.anchor_world_rect(scene, b2.scene_node()).unwrap()

  // --- 1. Static disabled button checks ---
  assert_true(b1.focus_node().is_valid())
  assert_false(fm.focus(b1.focus_node()))
  // Pointer hover + click over b1: blocked, cursor stays Arrow, visual stays disabled_color.
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerMove(
        pointer_id=0,
        x=b1_rect.min_x() + 10.0,
        y=b1_rect.min_y() + 10.0,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  assert_eq(host.query_interaction_state().cursor, @wire.CursorKind::Arrow)
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerDown(
        pointer_id=0,
        x=b1_rect.min_x() + 10.0,
        y=b1_rect.min_y() + 10.0,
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
        x=b1_rect.min_x() + 10.0,
        y=b1_rect.min_y() + 10.0,
        button=@locus.MouseButton::Left,
        modifiers=0,
        click_count=0,
      ),
    )
    .unwrap(),
  )
  assert_eq(static_clicks.val, 0)
  // Visual fill matches custom_disabled_color.
  assert_eq(
    scene.visual(b1.scene_node()),
    Some(
      @locus.NodeVisual::from_box(
        @locus.BoxVisual::solid(
          custom_disabled_color,
          radii=@locus.CornerRadii::uniform(6.0),
        ),
      ),
    ),
  )
  // A11y snapshot reports is_disabled() == true, and A11yAction::Press is rejected (N-05).
  let b1_snap = a11y.published_snapshot(b1.a11y_node()).unwrap()
  assert_true(b1_snap.is_disabled())
  assert_false(a11y.dispatch_action(b1.a11y_node(), @a11y.A11yAction::Press))
  assert_eq(static_clicks.val, 0)

  // --- 2. Reactive button while enabled: cursor, click, keyboard Enter/Space, A11y Press ---
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerMove(
        pointer_id=0,
        x=b2_rect.min_x() + 10.0,
        y=b2_rect.min_y() + 10.0,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  assert_eq(host.query_interaction_state().cursor, @wire.CursorKind::ResizeEW)
  assert_true(fm.focus(b2.focus_node()))
  assert_eq(fm.focused(), Some(b2.focus_node()))

  // Enter Down triggers click & consumes; Enter Up and Repeat do NOT trigger.
  ignore(
    host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_ENTER,
        key_arg=0,
        modifiers=0,
        text="",
      ),
    )
    .unwrap(),
  )
  assert_eq(reactive_clicks.val, 1)
  ignore(
    host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_REPEAT,
        key_code_tag=@wire.KEY_CODE_ENTER,
        key_arg=0,
        modifiers=0,
        text="",
      ),
    )
    .unwrap(),
  )
  ignore(
    host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_UP,
        key_code_tag=@wire.KEY_CODE_ENTER,
        key_arg=0,
        modifiers=0,
        text="",
      ),
    )
    .unwrap(),
  )
  assert_eq(reactive_clicks.val, 1)

  // Space Down triggers click; Cmd+Space does NOT trigger.
  ignore(
    host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_SPACE,
        key_arg=0,
        modifiers=0,
        text=" ",
      ),
    )
    .unwrap(),
  )
  assert_eq(reactive_clicks.val, 2)
  ignore(
    host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_SPACE,
        key_arg=0,
        modifiers=@wire.MODIFIER_META,
        text="",
      ),
    )
    .unwrap(),
  )
  assert_eq(reactive_clicks.val, 2)

  // A11y Press works while enabled.
  assert_true(a11y.dispatch_action(b2.a11y_node(), @a11y.A11yAction::Press))
  assert_eq(reactive_clicks.val, 3)

  // Press mouse down on b2, then toggle reactive disabled -> resets pressed/hovered, blurs focus, switches cursor to Arrow, sets A11Y_STATE_DISABLED.
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerDown(
        pointer_id=0,
        x=b2_rect.min_x() + 10.0,
        y=b2_rect.min_y() + 10.0,
        button=@locus.MouseButton::Left,
        modifiers=0,
        click_count=1,
      ),
    )
    .unwrap(),
  )
  is_disabled.set(true)
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  assert_eq(fm.focused(), None)
  assert_eq(host.query_interaction_state().cursor, @wire.CursorKind::Arrow)
  assert_true(a11y.published_snapshot(b2.a11y_node()).unwrap().is_disabled())
  // Releasing pointer after becoming disabled must NOT fire click.
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerUp(
        pointer_id=0,
        x=b2_rect.min_x() + 10.0,
        y=b2_rect.min_y() + 10.0,
        button=@locus.MouseButton::Left,
        modifiers=0,
        click_count=0,
      ),
    )
    .unwrap(),
  )
  assert_eq(reactive_clicks.val, 3)
  assert_false(a11y.dispatch_action(b2.a11y_node(), @a11y.A11yAction::Press))
  assert_eq(reactive_clicks.val, 3)

  // --- 3. Rapid toggle cursor hygiene (N-05) & dynamic unmount cursor zeroing ---
  let cursors_before_toggles = host.diagnostics().session.registered_node_cursors
  for i = 0; i < 100; i = i + 1 {
    is_disabled.set(i % 2 == 0)
    ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  }
  assert_eq(
    host.diagnostics().session.registered_node_cursors,
    cursors_before_toggles,
  )
  // After 100 iterations (i=99 -> false), button is re-enabled with ResizeEW cursor
  // and stationary-pointer click must succeed immediately without moving the mouse.
  assert_eq(host.query_interaction_state().cursor, @wire.CursorKind::ResizeEW)
  assert_false(a11y.published_snapshot(b2.a11y_node()).unwrap().is_disabled())
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerDown(
        pointer_id=0,
        x=b2_rect.min_x() + 10.0,
        y=b2_rect.min_y() + 10.0,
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
        x=b2_rect.min_x() + 10.0,
        y=b2_rect.min_y() + 10.0,
        button=@locus.MouseButton::Left,
        modifiers=0,
        click_count=0,
      ),
    )
    .unwrap(),
  )
  assert_eq(reactive_clicks.val, 4)

  // Static disabled(true) overrides prior bind_disabled.
  b2.disabled(true)
  is_disabled.set(false)
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  assert_true(a11y.published_snapshot(b2.a11y_node()).unwrap().is_disabled())
  assert_eq(host.query_interaction_state().cursor, @wire.CursorKind::Arrow)

  // Unmount dynamic button -> cursor registry entry removed (baseline - 1).
  reactive_btn_ref.val = None
  show_dyn.set(false)
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  assert_eq(
    host.diagnostics().session.registered_node_cursors,
    cursors_before_toggles - 1,
  )

  // --- 4. a11y() before focusable() ordering check ---
  assert_true(b3.focus_node().is_valid())
  assert_true(
    a11y.dispatch_action(b3.a11y_node(), @a11y.A11yAction::Focus, focus=fm),
  )
  assert_eq(fm.focused(), Some(b3.focus_node()))
  ignore(
    host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_ENTER,
        key_arg=0,
        modifiers=0,
        text="",
      ),
    )
    .unwrap(),
  )
  assert_eq(a11y_first_clicks.val, 1)

  static_btn_ref.val = None
  a11y_first_btn_ref.val = None
  ignore(host.close().unwrap())
  assert_true(host.diagnostics().is_all_strictly_clean())
}
