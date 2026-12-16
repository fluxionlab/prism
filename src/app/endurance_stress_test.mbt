///|
/// 200-round full-stack 8-stage endurance & zero-leak regression suite across
/// `MultiWindowVirtualHost` (executed on `native`, `js`, and `wasm-gc` backends).
///
/// Every round runs all 8 stages without external hardware:
/// 1. Multi-window concurrent creation (`APP_KIND_WORKSPACE` 100k rows + companion window)
/// 2. 100,000-row virtual table offscreen scroll & same-key reorder (bounded mount + pinned survival)
/// 3. Live Resize & DPI scale hot-switching (`1.0x -> 2.0x -> 1.25x -> 1.0x`) + periodic 4K
///    (`3840x2160`) caret blink micro-damage sampling (`< 1000 px²`, `0` text reshapes)
/// 4. Chinese IME composition (`中文拼音` -> `中文`) + clipboard copy/paste + platform primary Undo
/// 5. Right-click ContextMenu overlay + Modal `FocusTrap` open/Tab/close
/// 6. Accessibility tree query + assistive action, Native Menu command & disabled gate,
///    and External Unicode/Emoji file & text Drag-and-Drop
/// 7. Frame rejection recovery (`reject_staged` followed by clean re-render & ack)
/// 8. Direct no-next-frame window close/destroy with strict cleanliness & shaped-text parity.
test "M-02: 200-round full-stack 8-stage endurance stress, layered metrics, and strict zero-leak" {
  let host = @app.MultiWindowVirtualHost::new()
  let rt = host.runtime()
  let rounds : Int32 = 200

  let mut total_layout_visited : Int64 = 0L
  let mut total_layout_cache_hits : Int64 = 0L
  let mut total_scene_recomputed : Int64 = 0L
  let mut max_scene_recomputed : Int32 = 0
  let mut total_commit_bytes : Int64 = 0L
  let mut total_shaped_alloc : Int64 = 0L
  let mut total_shaped_release : Int64 = 0L
  let mut blink_4k_samples : Int32 = 0
  let mut max_4k_blink_damage_area : Double = 0.0
  let mut blink_4k_measure_calls : Int32 = 0
  let mut total_a11y_actions : Int32 = 0
  let mut total_menu_commands : Int32 = 0
  let mut total_drops_accepted : Int32 = 0
  let mut total_reject_recoveries : Int32 = 0
  let mut total_linear_grad_ops : Int64 = 0L
  let mut total_radial_grad_ops : Int64 = 0L
  let mut total_path_fill_ops : Int64 = 0L
  let mut total_path_stroke_ops : Int64 = 0L
  let mut total_clip_path_ops : Int64 = 0L
  let mut total_box_shadow_ops : Int64 = 0L
  let mut total_image_ops : Int64 = 0L
  let mut total_overlay_text_checks : Int32 = 0

  let record_stats = (st : @app.FrameStats) => {
    total_layout_visited = total_layout_visited +
      st.layout_visited_nodes.to_int64()
    total_layout_cache_hits = total_layout_cache_hits +
      st.layout_cache_hits.to_int64()
    total_scene_recomputed = total_scene_recomputed +
      st.scene_recomputed_nodes.to_int64()
    if st.scene_recomputed_nodes > max_scene_recomputed {
      max_scene_recomputed = st.scene_recomputed_nodes
    }
    total_commit_bytes = total_commit_bytes + st.commit_bytes.to_int64()
  }

  let sample_paths = [
    "file:///tmp/测试目录/报告_😀.txt", "C:\\用户\\文档\\汇总_🎉.xlsx/",
  ]
  let sample_emoji_text = "你好🚀Prism😀中文"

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

    // Stage 1: Multi-window concurrent creation (100k workspace + companion auxiliary window).
    let ws = host
      .open_window_by_kind(
        @app.APP_KIND_WORKSPACE,
        width=1000.0,
        height=600.0,
        scale_factor=1.0,
        platform~,
      )
      .unwrap()
    let aux_kind = if round % 2 == 0 {
      @app.APP_KIND_COUNTER
    } else {
      @app.APP_KIND_DPI_SEAM_TEST
    }
    let aux = host
      .open_window_by_kind(
        aux_kind,
        width=400.0,
        height=300.0,
        scale_factor=2.0,
        platform~,
      )
      .unwrap()
    assert_eq(rt.active_window_count(), 2)
    record_stats(rt.query_last_stats(ws).unwrap())
    record_stats(rt.query_last_stats(aux).unwrap())

    let ws_pool = host.pool_of(ws).unwrap()
    let aux_pool = host.pool_of(aux).unwrap()

    // Verify Frame 0 of flagship workspace produces all Phase 2 primitives every round.
    let f0 = host.last_frame_of(ws).unwrap()
    assert_true(f0.display_frame.is_stack_balanced())
    let mut r_lin_grad : Int32 = 0
    let mut r_rad_grad : Int32 = 0
    let mut r_path_fill : Int32 = 0
    let mut r_path_stroke : Int32 = 0
    let mut r_clip_path : Int32 = 0
    let mut r_showcase_img : Int32 = 0
    for op in f0.display_frame.ops() {
      match op {
        @locus.RenderOp::DrawRectFill(_, @locus.Paint::LinearGradient(_)) =>
          r_lin_grad = r_lin_grad + 1
        @locus.RenderOp::DrawRoundedRectFill(_, @locus.Paint::RadialGradient(_)) =>
          r_rad_grad = r_rad_grad + 1
        @locus.RenderOp::DrawPathFill(_, _) => r_path_fill = r_path_fill + 1
        @locus.RenderOp::DrawPathStroke(_, _) =>
          r_path_stroke = r_path_stroke + 1
        @locus.RenderOp::PushClipPath(_) => r_clip_path = r_clip_path + 1
        @locus.RenderOp::DrawImage(image~, ..) =>
          if image.to_raw() == @app.WORKSPACE_SHOWCASE_IMAGE_ID {
            r_showcase_img = r_showcase_img + 1
          }
        _ => ()
      }
    }
    assert_true(r_lin_grad >= 1)
    assert_true(r_rad_grad >= 1)
    assert_true(r_path_fill >= 1)
    assert_true(r_path_stroke >= 1)
    assert_true(r_clip_path >= 1)
    assert_true(r_showcase_img >= 1)
    total_linear_grad_ops = total_linear_grad_ops + r_lin_grad.to_int64()
    total_radial_grad_ops = total_radial_grad_ops + r_rad_grad.to_int64()
    total_path_fill_ops = total_path_fill_ops + r_path_fill.to_int64()
    total_path_stroke_ops = total_path_stroke_ops + r_path_stroke.to_int64()
    total_clip_path_ops = total_clip_path_ops + r_clip_path.to_int64()
    total_image_ops = total_image_ops + r_showcase_img.to_int64()

    let send_ws = (ev : @wire.HostEvent) => {
      ignore(host.send_event(ws, ev).unwrap())
      record_stats(rt.query_last_stats(ws).unwrap())
    }

    // Stage 2: 100,000-row virtual table offscreen scroll & same-key reorder.
    send_ws(
      @wire.HostEvent::WorkspaceAction(
        action=@wire.WORKSPACE_ACTION_FOCUS_EDITOR,
        arg0=0,
        arg1=0,
      ),
    )
    send_ws(
      @wire.HostEvent::WorkspaceAction(
        action=@wire.WORKSPACE_ACTION_REORDER_ROWS,
        arg0=0,
        arg1=2,
      ),
    )
    let scroll_row : Int32 = 5000 + round % 50 * 100
    send_ws(
      @wire.HostEvent::WorkspaceAction(
        action=@wire.WORKSPACE_ACTION_SCROLL_TABLE_TO_ROW,
        arg0=scroll_row,
        arg1=0,
      ),
    )
    let snap_off = rt.query_workspace_snapshot(ws).unwrap().unwrap()
    assert_eq(snap_off.table_item_count, 100000)
    assert_true(
      snap_off.table_mounted_count > 0 && snap_off.table_mounted_count <= 25,
    )
    assert_eq(snap_off.table_pinned_count, 1)
    assert_eq(snap_off.active_row_key, 0)
    assert_eq(snap_off.active_row_index, 2)
    assert_eq(snap_off.active_row_mount_count, 1)

    send_ws(
      @wire.HostEvent::WorkspaceAction(
        action=@wire.WORKSPACE_ACTION_SCROLL_TABLE_TO_ROW,
        arg0=0,
        arg1=0,
      ),
    )

    // Stage 3: Live Resize & DPI scale switching + periodic 4K (3840x2160) caret blink micro-damage.
    send_ws(
      @wire.HostEvent::Resize(width=1120.0, height=660.0, scale_factor=2.0),
    )
    send_ws(
      @wire.HostEvent::Resize(width=1000.0, height=600.0, scale_factor=1.25),
    )
    send_ws(
      @wire.HostEvent::Resize(width=1000.0, height=600.0, scale_factor=1.0),
    )

    if round == 0 || round == 49 || round == 99 || round == 149 || round == 199 {
      send_ws(
        @wire.HostEvent::Resize(width=3840.0, height=2160.0, scale_factor=1.0),
      )
      // Idle frame on 4K must be skipped as no-op.
      send_ws(@wire.HostEvent::IdleTick)
      assert_true(rt.query_last_stats(ws).unwrap().is_noop)

      // Blink OFF & ON on 4K must keep micro-damage < 1000 px^2 and 0 text reshapes.
      send_ws(@wire.HostEvent::CaretBlinkTick)
      let st_off = rt.query_last_stats(ws).unwrap()
      assert_eq(st_off.layout_patches, 0)
      assert_eq(st_off.text_measure_calls, 0)
      assert_eq(st_off.damage_rect_count, 1)
      assert_true(st_off.damage_area > 0.0 && st_off.damage_area < 1000.0)
      if st_off.damage_area > max_4k_blink_damage_area {
        max_4k_blink_damage_area = st_off.damage_area
      }
      blink_4k_measure_calls = blink_4k_measure_calls +
        st_off.text_measure_calls

      send_ws(@wire.HostEvent::CaretBlinkTick)
      let st_on = rt.query_last_stats(ws).unwrap()
      assert_eq(st_on.layout_patches, 0)
      assert_eq(st_on.text_measure_calls, 0)
      assert_eq(st_on.damage_rect_count, 1)
      assert_true(st_on.damage_area > 0.0 && st_on.damage_area < 1000.0)
      if st_on.damage_area > max_4k_blink_damage_area {
        max_4k_blink_damage_area = st_on.damage_area
      }
      blink_4k_measure_calls = blink_4k_measure_calls + st_on.text_measure_calls
      blink_4k_samples = blink_4k_samples + 1

      send_ws(
        @wire.HostEvent::Resize(width=1000.0, height=600.0, scale_factor=1.0),
      )
    }

    // Stage 4: Chinese IME composition + clipboard copy/paste + platform primary shortcut Undo.
    send_ws(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_END,
        key_arg=0,
        modifiers=0,
        text="",
      ),
    )
    send_ws(
      @wire.HostEvent::ImeSetMarkedText(
        text="中文拼音",
        sub_sel_start=0,
        sub_sel_len=2,
        rep_start=@wire.IME_NO_REPLACEMENT,
        rep_len=0,
      ),
    )
    assert_true(
      rt.query_workspace_snapshot(ws).unwrap().unwrap().editor_has_marked,
    )
    send_ws(
      @wire.HostEvent::ImeInsertText(
        text="中文",
        rep_start=@wire.IME_NO_REPLACEMENT,
        rep_len=0,
      ),
    )
    send_ws(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_CHAR,
        key_arg=97,
        modifiers=primary_mod,
        text="a",
      ),
    )
    send_ws(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_CHAR,
        key_arg=99,
        modifiers=primary_mod,
        text="c",
      ),
    )
    send_ws(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_END,
        key_arg=0,
        modifiers=0,
        text="",
      ),
    )
    send_ws(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_CHAR,
        key_arg=118,
        modifiers=primary_mod,
        text="v",
      ),
    )
    send_ws(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_CHAR,
        key_arg=122,
        modifiers=primary_mod,
        text="z",
      ),
    )
    let snap_ime = rt.query_workspace_snapshot(ws).unwrap().unwrap()
    assert_false(snap_ime.editor_has_marked)
    assert_eq(snap_ime.editor_text, "Hello中文")

    // Stage 5: Hover Tooltip + Right-click ContextMenu (blurred BoxShadow & visible DrawTextRun) + Modal FocusTrap open/Tab/close.
    let tip_base_active = ws_pool.active_count()
    send_ws(
      @wire.HostEvent::PointerMove(pointer_id=0, x=276.0, y=18.0, modifiers=0),
    )
    let f_tip = host.last_frame_of(ws).unwrap()
    assert_true(f_tip.display_frame.is_stack_balanced())
    let mut saw_tip_shadow = false
    let mut saw_tip_text = false
    let mut tip_text_id : Int32 = 0
    for op in f_tip.display_frame.ops() {
      match op {
        @locus.RenderOp::DrawBoxShadow(_, sh) =>
          if !sh.inset() && sh.blur_radius() >= 10.0 {
            saw_tip_shadow = true
            total_box_shadow_ops = total_box_shadow_ops + 1L
          }
        @locus.RenderOp::DrawTextRun(shaped_text~, ..) =>
          if shaped_text.is_valid() {
            match ws_pool.text_of(shaped_text.to_raw()) {
              Some("Open confirm dialog (Cmd+Shift+M)") => {
                saw_tip_text = true
                tip_text_id = shaped_text.to_raw()
              }
              _ => ()
            }
          }
        _ => ()
      }
    }
    assert_true(saw_tip_shadow)
    assert_true(saw_tip_text && tip_text_id > 0)
    send_ws(
      @wire.HostEvent::PointerMove(pointer_id=0, x=10.0, y=10.0, modifiers=0),
    )
    assert_false(ws_pool.is_live(tip_text_id))
    assert_eq(ws_pool.active_count(), tip_base_active)
    total_overlay_text_checks = total_overlay_text_checks + 1

    send_ws(
      @wire.HostEvent::WorkspaceAction(
        action=@wire.WORKSPACE_ACTION_OPEN_CONTEXT_MENU,
        arg0=420,
        arg1=160,
      ),
    )
    assert_true(
      rt.query_workspace_snapshot(ws).unwrap().unwrap().context_menu_open,
    )
    let f_menu = host.last_frame_of(ws).unwrap()
    assert_true(f_menu.display_frame.is_stack_balanced())
    let mut saw_menu_shadow = false
    let mut saw_menu_pin = false
    let mut saw_menu_modal = false
    let mut menu_pin_id : Int32 = 0
    for op in f_menu.display_frame.ops() {
      match op {
        @locus.RenderOp::DrawBoxShadow(_, sh) =>
          if !sh.inset() && sh.blur_radius() >= 14.0 {
            saw_menu_shadow = true
            total_box_shadow_ops = total_box_shadow_ops + 1L
          }
        @locus.RenderOp::DrawTextRun(shaped_text~, ..) =>
          if shaped_text.is_valid() {
            match ws_pool.text_of(shaped_text.to_raw()) {
              Some("Pin Active Row") => {
                saw_menu_pin = true
                menu_pin_id = shaped_text.to_raw()
              }
              Some("Open Confirm Dialog") => saw_menu_modal = true
              _ => ()
            }
          }
        _ => ()
      }
    }
    assert_true(saw_menu_shadow)
    assert_true(saw_menu_pin && saw_menu_modal && menu_pin_id > 0)
    send_ws(
      @wire.HostEvent::PointerDown(
        pointer_id=0,
        x=436.0,
        y=176.0,
        button=@locus.MouseButton::Left,
        click_count=1,
        modifiers=0,
      ),
    )
    send_ws(
      @wire.HostEvent::PointerUp(
        pointer_id=0,
        x=436.0,
        y=176.0,
        button=@locus.MouseButton::Left,
        click_count=1,
        modifiers=0,
      ),
    )
    assert_false(
      rt.query_workspace_snapshot(ws).unwrap().unwrap().context_menu_open,
    )
    assert_false(ws_pool.is_live(menu_pin_id))
    total_overlay_text_checks = total_overlay_text_checks + 1

    send_ws(
      @wire.HostEvent::WorkspaceAction(
        action=@wire.WORKSPACE_ACTION_OPEN_MODAL,
        arg0=0,
        arg1=0,
      ),
    )
    assert_true(rt.query_workspace_snapshot(ws).unwrap().unwrap().modal_open)
    assert_eq(rt.query_interaction_state(ws).unwrap().trap_depth, 1)
    let f_modal = host.last_frame_of(ws).unwrap()
    assert_true(f_modal.display_frame.is_stack_balanced())
    let mut saw_modal_shadow = false
    let mut saw_modal_title = false
    for op in f_modal.display_frame.ops() {
      match op {
        @locus.RenderOp::DrawBoxShadow(_, sh) =>
          if !sh.inset() && sh.blur_radius() >= 16.0 {
            saw_modal_shadow = true
            total_box_shadow_ops = total_box_shadow_ops + 1L
          }
        @locus.RenderOp::DrawTextRun(shaped_text~, ..) =>
          if shaped_text.is_valid() {
            match ws_pool.text_of(shaped_text.to_raw()) {
              Some("Confirm Dialog") => saw_modal_title = true
              _ => ()
            }
          }
        _ => ()
      }
    }
    assert_true(saw_modal_shadow && saw_modal_title)
    total_overlay_text_checks = total_overlay_text_checks + 1
    send_ws(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_TAB,
        key_arg=0,
        modifiers=0,
        text="",
      ),
    )
    assert_eq(rt.query_interaction_state(ws).unwrap().trap_depth, 1)
    send_ws(
      @wire.HostEvent::WorkspaceAction(
        action=@wire.WORKSPACE_ACTION_CLOSE_MODAL,
        arg0=0,
        arg1=0,
      ),
    )
    assert_false(rt.query_workspace_snapshot(ws).unwrap().unwrap().modal_open)
    assert_eq(rt.query_interaction_state(ws).unwrap().trap_depth, 0)

    // Stage 6: Accessibility tree query & action + Native Menu command/gate + External Unicode/Emoji DnD.
    let ws_session = rt.window_session(ws).unwrap()
    let a11y_tree = ws_session.a11y_tree()
    let exposed = a11y_tree.exposed_nodes(focus=ws_session.focus_manager())
    assert_true(exposed.length() > 10 && exposed.length() < 300)
    let mut tree_target_id : Int32 = 0
    for nid in exposed {
      match a11y_tree.published_snapshot(nid) {
        Some(node) if node.role == @a11y.A11yRole::TreeItem &&
          node.name == "Archive" => {
          tree_target_id = node.id.raw()
          break
        }
        _ => ()
      }
    }
    assert_true(tree_target_id > 0)
    send_ws(
      @wire.HostEvent::A11yAction(
        node_id=tree_target_id,
        action=@wire.A11Y_ACTION_EXPAND_COLLAPSE,
        text="",
      ),
    )
    assert_eq(
      rt.query_workspace_snapshot(ws).unwrap().unwrap().tree_visible_count,
      24,
    )
    total_a11y_actions = total_a11y_actions + 1

    // Native Menu command execution + reactive disabled gate.
    send_ws(
      @wire.HostEvent::MenuCommand(
        command_id=@app.WORKSPACE_CMD_SAVE,
        source=@wire.MENU_COMMAND_SOURCE_MENU,
      ),
    )
    assert_eq(
      rt.query_workspace_snapshot(ws).unwrap().unwrap().app_menu_command_count,
      1,
    )
    send_ws(
      @wire.HostEvent::WorkspaceAction(
        action=@wire.WORKSPACE_ACTION_TOGGLE_MENU_SAVE_ENABLED,
        arg0=-1,
        arg1=0,
      ),
    )
    send_ws(
      @wire.HostEvent::MenuCommand(
        command_id=@app.WORKSPACE_CMD_SAVE,
        source=@wire.MENU_COMMAND_SOURCE_ACCELERATOR,
      ),
    )
    assert_eq(
      rt.query_workspace_snapshot(ws).unwrap().unwrap().app_menu_command_count,
      1,
    )
    send_ws(
      @wire.HostEvent::WorkspaceAction(
        action=@wire.WORKSPACE_ACTION_TOGGLE_MENU_SAVE_ENABLED,
        arg0=1,
        arg1=0,
      ),
    )
    total_menu_commands = total_menu_commands + 1

    // External Drag-and-Drop (Unicode Chinese + 4-byte Emoji paths & text).
    send_ws(
      @wire.HostEvent::DragEnter(
        x=110.0,
        y=428.0,
        allowed_effects=@wire.DROP_EFFECT_COPY | @wire.DROP_EFFECT_MOVE,
        data_kind=@wire.DRAG_DATA_FILES,
        modifiers=0,
        text="",
        paths=sample_paths,
      ),
    )
    assert_eq(
      rt.query_drag_feedback(ws).unwrap().drop_effect,
      @shell.DropEffect::Copy,
    )
    send_ws(
      @wire.HostEvent::DragDrop(
        x=110.0,
        y=428.0,
        allowed_effects=@wire.DROP_EFFECT_COPY,
        data_kind=@wire.DRAG_DATA_FILES,
        modifiers=0,
        text="",
        paths=sample_paths,
      ),
    )
    let fb_files = rt.query_drag_feedback(ws).unwrap()
    assert_true(fb_files.last_drop_accepted)
    assert_eq(fb_files.last_dropped_paths.length(), 2)
    assert_eq(
      fb_files.last_dropped_paths[0],
      "/tmp/测试目录/报告_😀.txt",
    )
    assert_eq(
      fb_files.last_dropped_paths[1],
      "C:/用户/文档/汇总_🎉.xlsx",
    )

    send_ws(
      @wire.HostEvent::DragDrop(
        x=110.0,
        y=522.0,
        allowed_effects=@wire.DROP_EFFECT_MOVE,
        data_kind=@wire.DRAG_DATA_TEXT,
        modifiers=0,
        text=sample_emoji_text,
        paths=[],
      ),
    )
    let fb_text = rt.query_drag_feedback(ws).unwrap()
    assert_true(fb_text.last_drop_accepted)
    assert_eq(fb_text.last_dropped_text, sample_emoji_text)
    assert_eq(rt.query_workspace_snapshot(ws).unwrap().unwrap().drop_count, 2)
    total_drops_accepted = total_drops_accepted + 2

    // Stage 7: Frame rejection recovery on workspace + companion window isolation tick.
    ignore(
      host
      .send_event_staged(
        ws,
        @wire.HostEvent::PointerMove(
          pointer_id=0,
          x=420.0,
          y=120.0,
          modifiers=0,
        ),
      )
      .unwrap(),
    )
    assert_true(ws_session.has_pending_commit())
    host.reject_staged(ws).unwrap()
    assert_false(ws_session.has_pending_commit())
    send_ws(
      @wire.HostEvent::PointerMove(pointer_id=0, x=400.0, y=82.0, modifiers=0),
    )
    assert_false(ws_session.has_pending_commit())
    total_reject_recoveries = total_reject_recoveries + 1

    ignore(host.send_event(aux, @wire.HostEvent::IdleTick).unwrap())
    record_stats(rt.query_last_stats(aux).unwrap())

    // Stage 8: Direct no-next-frame window close/destroy & per-round strict cleanliness.
    ignore(host.close_window(ws).unwrap())
    ignore(host.close_window(aux).unwrap())

    let ws_diag = rt.query_diagnostics(ws).unwrap()
    let aux_diag = rt.query_diagnostics(aux).unwrap()
    assert_true(ws_diag.is_window_strictly_clean())
    assert_true(aux_diag.is_window_strictly_clean())
    assert_eq(ws_pool.active_count(), 0)
    assert_eq(ws_pool.violation_count(), 0)
    assert_eq(ws_pool.measure_calls(), ws_pool.physical_release_calls())
    assert_eq(aux_pool.active_count(), 0)
    assert_eq(aux_pool.violation_count(), 0)
    assert_eq(aux_pool.measure_calls(), aux_pool.physical_release_calls())
    assert_eq(rt.active_window_count(), 0)
    assert_true(rt.is_runtime_clean())

    total_shaped_alloc = total_shaped_alloc +
      ws_pool.measure_calls().to_int64() +
      aux_pool.measure_calls().to_int64()
    total_shaped_release = total_shaped_release +
      ws_pool.physical_release_calls().to_int64() +
      aux_pool.physical_release_calls().to_int64()
  }

  // Assert all 5 layered incremental metrics and zero leaks after 200 full rounds.
  assert_true(total_layout_visited > 0L)
  assert_true(total_layout_cache_hits > 0L)
  assert_true(total_scene_recomputed > 0L && max_scene_recomputed < 1200)
  assert_eq(blink_4k_samples, 5)
  assert_true(
    max_4k_blink_damage_area > 0.0 && max_4k_blink_damage_area < 1000.0,
  )
  assert_eq(blink_4k_measure_calls, 0)
  assert_true(total_commit_bytes > 0L)
  assert_true(total_shaped_alloc > 0L)
  assert_eq(total_shaped_alloc, total_shaped_release)
  assert_eq(total_a11y_actions, rounds)
  assert_eq(total_menu_commands, rounds)
  assert_eq(total_drops_accepted, rounds * 2)
  assert_eq(total_reject_recoveries, rounds)
  assert_true(total_linear_grad_ops >= rounds.to_int64())
  assert_true(total_radial_grad_ops >= rounds.to_int64())
  assert_true(total_path_fill_ops >= rounds.to_int64())
  assert_true(total_path_stroke_ops >= rounds.to_int64())
  assert_true(total_clip_path_ops >= rounds.to_int64())
  assert_true(total_box_shadow_ops >= (rounds * 3).to_int64())
  assert_true(total_image_ops >= rounds.to_int64())
  assert_eq(total_overlay_text_checks, rounds * 3)
  assert_eq(rt.active_window_count(), 0)
  assert_true(rt.is_runtime_clean())
  let hit_rate_pct = total_layout_cache_hits * 100L / total_layout_visited
  println(
    "ENDURANCE_200_ISO_PASS rounds=" +
    rounds.to_string() +
    " layout_hits=" +
    total_layout_cache_hits.to_string() +
    "/" +
    total_layout_visited.to_string() +
    " (" +
    hit_rate_pct.to_string() +
    "%) scene_recomp=" +
    total_scene_recomputed.to_string() +
    " max_scene=" +
    max_scene_recomputed.to_string() +
    " blink4k_max_area=" +
    max_4k_blink_damage_area.to_string() +
    " commit_bytes=" +
    total_commit_bytes.to_string() +
    " shaped=" +
    total_shaped_alloc.to_string() +
    "/" +
    total_shaped_release.to_string() +
    " lin_grad=" +
    total_linear_grad_ops.to_string() +
    " rad_grad=" +
    total_radial_grad_ops.to_string() +
    " path_fill=" +
    total_path_fill_ops.to_string() +
    " path_stroke=" +
    total_path_stroke_ops.to_string() +
    " clip_path=" +
    total_clip_path_ops.to_string() +
    " box_shadow=" +
    total_box_shadow_ops.to_string() +
    " image_ops=" +
    total_image_ops.to_string() +
    " overlay_text_checks=" +
    total_overlay_text_checks.to_string() +
    " runtime_clean=true",
  )
}
