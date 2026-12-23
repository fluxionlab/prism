///|
fn extract_valid_draw_text_runs(
  host : @app.VirtualHost,
) -> Array[(Int32, String)] raise {
  let out : Array[(Int32, String)] = []
  let frame = host.last_frame().unwrap()
  assert_true(frame.display_frame.is_stack_balanced())
  for op in frame.display_frame.ops() {
    match op {
      @locus.RenderOp::DrawTextRun(shaped_text~, ..) => {
        assert_true(shaped_text.is_valid())
        let raw = shaped_text.to_raw()
        assert_true(raw > 0)
        match host.text_pool().text_of(raw) {
          Some(s) => out.push((raw, s))
          None => assert_true(false)
        }
      }
      _ => ()
    }
  }
  out
}

///|
fn has_drawn_text(runs : Array[(Int32, String)], expected : String) -> Bool {
  for pair in runs {
    if pair.1 == expected {
      return true
    }
  }
  false
}

///|
fn find_drawn_text_id(
  runs : Array[(Int32, String)],
  expected : String,
) -> Int32? {
  for pair in runs {
    if pair.1 == expected {
      return Some(pair.0)
    }
  }
  None
}

///|
test "M-02.1 workspace ContextMenu & Confirm Dialog emit valid DrawTextRun ops resolvable from ShapedTextPool and teardown strictly clean" {
  let host = @app.VirtualHost::new_by_kind(
    @app.APP_KIND_WORKSPACE,
    width=1024.0,
    height=700.0,
  ).unwrap()
  let baseline_shaped = host.text_pool().active_count()
  assert_true(baseline_shaped > 0)
  assert_true(baseline_shaped < 120)

  // 1. Right-click workspace table to open ContextMenu and verify DrawTextRun immediately on that frame!
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerDown(
        pointer_id=0,
        x=400.0,
        y=118.0,
        button=@locus.MouseButton::Right,
        click_count=1,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  assert_true(host.query_workspace_snapshot().unwrap().context_menu_open)
  let menu_runs_open = extract_valid_draw_text_runs(host)
  assert_true(has_drawn_text(menu_runs_open, "Pin Active Row"))
  assert_true(has_drawn_text(menu_runs_open, "Open Confirm Dialog"))
  assert_true(has_drawn_text(menu_runs_open, "Reset Split Pane"))
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerUp(
        pointer_id=0,
        x=400.0,
        y=118.0,
        button=@locus.MouseButton::Right,
        click_count=1,
        modifiers=0,
      ),
    )
    .unwrap(),
  )

  // Trigger scale_factor=2.0 while menu is open to verify DPI re-shaping of overlay text!
  ignore(
    host
    .send_event(
      @wire.HostEvent::Resize(width=1024.0, height=700.0, scale_factor=2.0),
    )
    .unwrap(),
  )
  let menu_runs_2x = extract_valid_draw_text_runs(host)
  assert_true(has_drawn_text(menu_runs_2x, "Pin Active Row"))
  assert_true(has_drawn_text(menu_runs_2x, "Open Confirm Dialog"))
  assert_true(has_drawn_text(menu_runs_2x, "Reset Split Pane"))
  let pin_id_2x = find_drawn_text_id(menu_runs_2x, "Pin Active Row").unwrap()

  // Switch back to 1.0x DPI while menu is open -> menu text is re-shaped with a new valid ShapedTextId.
  ignore(
    host
    .send_event(
      @wire.HostEvent::Resize(width=1024.0, height=700.0, scale_factor=1.0),
    )
    .unwrap(),
  )
  let menu_runs_1x = extract_valid_draw_text_runs(host)
  assert_true(has_drawn_text(menu_runs_1x, "Pin Active Row"))
  assert_true(has_drawn_text(menu_runs_1x, "Open Confirm Dialog"))
  assert_true(has_drawn_text(menu_runs_1x, "Reset Split Pane"))
  let pin_id_1x = find_drawn_text_id(menu_runs_1x, "Pin Active Row").unwrap()
  assert_true(pin_id_1x != pin_id_2x)
  assert_false(host.text_pool().is_live(pin_id_2x))

  // Click first item ("Pin Active Row") at (416, 134): text node has PointerEvents::None so click hits item!
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerDown(
        pointer_id=0,
        x=416.0,
        y=134.0,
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
      @wire.HostEvent::PointerUp(
        pointer_id=0,
        x=416.0,
        y=134.0,
        button=@locus.MouseButton::Left,
        click_count=1,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  let after_menu = host.query_workspace_snapshot().unwrap()
  assert_false(after_menu.context_menu_open)
  assert_eq(after_menu.last_menu_action, "pin-row")
  // Menu shaped text IDs are retired immediately after close.
  assert_false(host.text_pool().is_live(pin_id_1x))
  assert_eq(host.text_pool().active_count(), baseline_shaped)

  // 2. Open Confirm Dialog -> DisplayFrame::ops() immediately emits DrawTextRun for Title, Confirm, Cancel!
  ignore(
    host
    .send_event(
      @wire.HostEvent::WorkspaceAction(
        action=@wire.WORKSPACE_ACTION_OPEN_MODAL,
        arg0=0,
        arg1=0,
      ),
    )
    .unwrap(),
  )
  assert_true(host.query_workspace_snapshot().unwrap().modal_open)
  let modal_runs = extract_valid_draw_text_runs(host)
  assert_true(has_drawn_text(modal_runs, "Confirm Dialog"))
  assert_true(has_drawn_text(modal_runs, "Confirm"))
  assert_true(has_drawn_text(modal_runs, "Cancel"))
  let confirm_txt_id = find_drawn_text_id(modal_runs, "Confirm").unwrap()
  let cancel_txt_id = find_drawn_text_id(modal_runs, "Cancel").unwrap()
  let title_txt_id = find_drawn_text_id(modal_runs, "Confirm Dialog").unwrap()

  // Click Confirm button center (dlg_x = (1024-320)/2 = 352, dlg_y = (700-150)/2 = 275; confirm_btn = (40,96,108,34))
  // World center of Confirm button = (352 + 40 + 54, 275 + 96 + 17) = (446, 388).
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerDown(
        pointer_id=0,
        x=446.0,
        y=388.0,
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
      @wire.HostEvent::PointerUp(
        pointer_id=0,
        x=446.0,
        y=388.0,
        button=@locus.MouseButton::Left,
        click_count=1,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  let after_confirm = host.query_workspace_snapshot().unwrap()
  assert_false(after_confirm.modal_open)
  assert_eq(after_confirm.modal_confirm_count, 1)
  assert_false(host.text_pool().is_live(title_txt_id))
  assert_false(host.text_pool().is_live(confirm_txt_id))
  assert_false(host.text_pool().is_live(cancel_txt_id))

  // Reopen Confirm Dialog and click Cancel button center: (352 + 172 + 54, 275 + 96 + 17) = (578, 388).
  ignore(
    host
    .send_event(
      @wire.HostEvent::WorkspaceAction(
        action=@wire.WORKSPACE_ACTION_OPEN_MODAL,
        arg0=0,
        arg1=0,
      ),
    )
    .unwrap(),
  )
  assert_true(host.query_workspace_snapshot().unwrap().modal_open)
  let modal_runs_2 = extract_valid_draw_text_runs(host)
  assert_true(has_drawn_text(modal_runs_2, "Confirm Dialog"))
  assert_true(has_drawn_text(modal_runs_2, "Confirm"))
  assert_true(has_drawn_text(modal_runs_2, "Cancel"))
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerDown(
        pointer_id=0,
        x=578.0,
        y=388.0,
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
      @wire.HostEvent::PointerUp(
        pointer_id=0,
        x=578.0,
        y=388.0,
        button=@locus.MouseButton::Left,
        click_count=1,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  let after_cancel = host.query_workspace_snapshot().unwrap()
  assert_false(after_cancel.modal_open)
  assert_eq(after_cancel.modal_confirm_count, 1)

  // 3. Strict zero-leak window close.
  ignore(host.send_event(@wire.HostEvent::Close).unwrap())
  let diag = host.diagnostics()
  assert_true(diag.is_all_strictly_clean())
  assert_eq(diag.pool_active_count, 0)
  assert_eq(diag.pool_violations, 0)
  assert_eq(host.text_pool().active_count(), 0)
}

///|
test "M-02.1 custom VirtualHost app: OverlayLayer + ContextMenu (shortcuts/checkmarks/auto-width/flip) & Tooltip emit valid DrawTextRun ops and clean up to zero" {
  let menu_ref : Ref[@widgets.ContextMenu?] = Ref(None)
  let tip_ref : Ref[@widgets.Tooltip?] = Ref(None)
  let selected : Array[String] = []
  let root = (ctx : @app.ViewCtx) => {
    let root_box = @app.box(ctx)
      ..style(
        @layout.flex_column()
        .with_size(
          @layout.px(ctx.viewport_width()),
          @layout.px(ctx.viewport_height()),
        )
        .with_padding(@layout.edges_xy(40.0, 120.0)),
      )
      ..background(@locus.Color::from_rgb8(248, 250, 252))
    let trigger_ref : Ref[@locus.SceneNodeId?] = Ref(None)
    root_box.children(body => {
      let save_btn = @app.button(body, () => "Save")
        ..style(
          @layout.flex_row()
          .with_size(@layout.px(120.0), @layout.px(32.0))
          .with_align_items(@layout.AlignItems::Center)
          .with_justify_content(@layout.JustifyContent::Center),
        )
      trigger_ref.val = Some(save_btn.scene_node())
    })
    let ol = @app.overlay_layer(ctx).unwrap()
    let menu = @widgets.ContextMenu::try_new(
      ol,
      owner=ctx.scope(),
      config=@widgets.ContextMenuConfig::new(
        width=180.0,
        max_width=420.0,
        auto_width=true,
      ),
      on_select=Some(id => selected.push(id)),
    ).unwrap()
    let menu_items = [
      @widgets.ContextMenuItem::action(
        "auto-save",
        "Auto Save",
        shortcut=Some("Cmd+S"),
        checked=true,
      ),
      @widgets.ContextMenuItem::action(
        "export-all",
        "导出工作台全部选中数据行",
        shortcut=Some("⌘⇧E"),
      ),
      @widgets.ContextMenuItem::separator(),
      @widgets.ContextMenuItem::action("archive", "Archive Selected"),
    ]
    ignore(
      menu.bind_right_click_trigger(
        root_box.scene_node(),
        _ev => menu_items,
        scope=ctx.scope(),
      ),
    )
    menu_ref.val = Some(menu)

    let tip = @widgets.Tooltip::try_new(
      ol,
      owner=ctx.scope(),
      config=@widgets.TooltipConfig::new(
        delay_ms=0L,
        width=210.0,
        height=28.0,
        placement=@widgets.OverlayPlacement::TopCenter,
      ),
    ).unwrap()
    match trigger_ref.val {
      Some(btn_scene) =>
        ignore(
          tip.bind_trigger(
            btn_scene,
            text="Save Workspace (Cmd+S)",
            scope=ctx.scope(),
          ),
        )
      None => ()
    }
    tip_ref.val = Some(tip)
  }

  let host = @app.VirtualHost::new(root, width=800.0, height=600.0)
  let base_active = host.text_pool().active_count()

  // 1. Hover the Save button at (100, 136) -> Tooltip opens & emits valid DrawTextRun!
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerMove(pointer_id=0, x=100.0, y=136.0, modifiers=0),
    )
    .unwrap(),
  )
  let tip = tip_ref.val.unwrap()
  assert_true(tip.is_open())
  let tip_runs = extract_valid_draw_text_runs(host)
  assert_true(has_drawn_text(tip_runs, "Save Workspace (Cmd+S)"))
  let tip_id = find_drawn_text_id(tip_runs, "Save Workspace (Cmd+S)").unwrap()

  // Move pointer away -> Tooltip closes & shaped text is retired.
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerMove(pointer_id=0, x=10.0, y=10.0, modifiers=0),
    )
    .unwrap(),
  )
  assert_false(tip.is_open())
  assert_false(host.text_pool().is_live(tip_id))
  assert_eq(host.text_pool().active_count(), base_active)

  // 2. Right-click near bottom-right corner (785, 585) -> ContextMenu auto-widens & flips to TopEnd!
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerDown(
        pointer_id=0,
        x=785.0,
        y=585.0,
        button=@locus.MouseButton::Right,
        click_count=1,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  let menu = menu_ref.val.unwrap()
  assert_true(menu.is_open())
  assert_eq(menu.current_placement(), Some(@widgets.OverlayPlacement::TopEnd))
  let mrect = menu.current_rect().unwrap()
  assert_true(mrect.width() > 180.0)
  assert_true(mrect.max_x() <= 800.0 && mrect.max_y() <= 600.0)
  assert_true(mrect.min_x() >= 0.0 && mrect.min_y() >= 0.0)

  let menu_runs = extract_valid_draw_text_runs(host)
  assert_true(has_drawn_text(menu_runs, "✓"))
  assert_true(has_drawn_text(menu_runs, "Auto Save"))
  assert_true(has_drawn_text(menu_runs, "Cmd+S"))
  assert_true(has_drawn_text(menu_runs, "导出工作台全部选中数据行"))
  assert_true(has_drawn_text(menu_runs, "⌘⇧E"))
  assert_true(has_drawn_text(menu_runs, "Archive Selected"))
  let cjk_id = find_drawn_text_id(menu_runs, "导出工作台全部选中数据行").unwrap()

  // Click first item ("Auto Save") inside flipped menu rect.
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerDown(
        pointer_id=0,
        x=mrect.x() + 40.0,
        y=mrect.y() + 18.0,
        button=@locus.MouseButton::Left,
        click_count=1,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  assert_false(menu.is_open())
  assert_eq(selected, ["auto-save"])
  assert_false(host.text_pool().is_live(cjk_id))
  assert_eq(host.text_pool().active_count(), base_active)

  // 3. Close window -> strictly clean with 0 active shaped texts & 0 violations.
  ignore(host.send_event(@wire.HostEvent::Close).unwrap())
  let diag = host.diagnostics()
  assert_true(diag.is_all_strictly_clean())
  assert_eq(diag.pool_active_count, 0)
  assert_eq(diag.pool_violations, 0)
  assert_eq(host.text_pool().active_count(), 0)
}

///|
test "M-03.1 E-02 VirtualHost ContextMenu keyboard navigation via HostEvent::KeyEvent and strictly clean teardown" {
  let menu_ref : Ref[@widgets.ContextMenu?] = Ref(None)
  let selected : Array[String] = []
  let close_reasons : Array[@widgets.OverlayDismissReason] = []
  let host = @app.VirtualHost::new(
    ctx => {
      let layer = @app.overlay_layer(ctx).unwrap()
      let root_focus = ctx.register_focus_node(focusable=true, key="menu-root")
      ignore(ctx.focus_manager().focus(root_focus))

      let panel = @app.box(ctx)
        ..style(
          @layout.block_style().with_size(
            @layout.px(400.0),
            @layout.px(300.0),
          ),
        )
        ..background(@locus.Color::from_rgb8(244, 246, 250))
        .handle()

      let menu = @widgets.ContextMenu::try_new(
        layer,
        owner=ctx.scope(),
        config=@widgets.ContextMenuConfig::new(
          width=180.0,
          item_height=28.0,
          close_on_select=true,
        ),
        on_select=Some(id => selected.push(id)),
        on_close=Some(reason => close_reasons.push(reason)),
      ).unwrap()
      menu_ref.val = Some(menu)

      let items = [
        @widgets.ContextMenuItem::action("rename", "Rename"),
        @widgets.ContextMenuItem::separator(),
        @widgets.ContextMenuItem::action(
          "locked",
          "Locked Action",
          disabled=true,
        ),
        @widgets.ContextMenuItem::action("delete", "Delete"),
      ]
      ignore(
        menu.bind_right_click_trigger(
          panel.scene_node(),
          _ev => items,
          scope=ctx.scope(),
        ),
      )
      ignore(
        menu.bind_key_navigation(
          ctx.focus_manager(),
          target=root_focus,
          scope=ctx.scope(),
        ),
      )
    },
    width=400.0,
    height=300.0,
  )
  ignore(host.render_frame().unwrap())
  let menu = menu_ref.val.unwrap()
  assert_false(menu.is_open())

  // Right-click opens menu, then ArrowDown -> ArrowDown (skips separator + disabled) -> Enter activates "delete".
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerDown(
        pointer_id=0,
        x=120.0,
        y=100.0,
        button=@locus.MouseButton::Right,
        click_count=1,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  assert_true(menu.is_open())
  assert_eq(menu.highlighted_item_id(), None)

  ignore(
    host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_ARROW_DOWN,
        key_arg=0,
        modifiers=0,
        text="",
      ),
    )
    .unwrap(),
  )
  assert_true(host.last_key_handled())
  assert_eq(menu.highlighted_item_id(), Some("rename"))

  ignore(
    host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_ARROW_DOWN,
        key_arg=0,
        modifiers=0,
        text="",
      ),
    )
    .unwrap(),
  )
  assert_true(host.last_key_handled())
  assert_eq(menu.highlighted_item_id(), Some("delete"))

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
  assert_true(host.last_key_handled())
  assert_false(menu.is_open())
  assert_eq(selected, ["delete"])
  assert_eq(close_reasons, [@widgets.OverlayDismissReason::ItemSelected])

  // Re-open via right-click and dismiss with Escape.
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerDown(
        pointer_id=0,
        x=120.0,
        y=100.0,
        button=@locus.MouseButton::Right,
        click_count=1,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  assert_true(menu.is_open())
  ignore(
    host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_ESCAPE,
        key_arg=0,
        modifiers=0,
        text="",
      ),
    )
    .unwrap(),
  )
  assert_true(host.last_key_handled())
  assert_false(menu.is_open())
  assert_eq(
    close_reasons,
    [
      @widgets.OverlayDismissReason::ItemSelected,
      @widgets.OverlayDismissReason::Programmatic,
    ],
  )

  ignore(host.send_event(@wire.HostEvent::Close).unwrap())
  let diag = host.diagnostics()
  assert_true(diag.is_all_strictly_clean())
  assert_eq(diag.pool_active_count, 0)
  assert_eq(diag.pool_violations, 0)
}
