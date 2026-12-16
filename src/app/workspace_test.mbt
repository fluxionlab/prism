///|
fn assert_near_ws(
  actual : Double,
  expected : Double,
  eps~ : Double = 0.01,
) -> Unit raise {
  let diff = (actual - expected).abs()
  if diff > eps {
    assert_eq(actual, expected)
  }
}

///|
/// Shared deterministic workspace replay trajectory used to verify state parity
/// across isomorphic hosts (`VirtualHost` / `MultiWindowVirtualHost`) and
/// native hosts (`C11` / `macOS` / `Windows`).
fn workspace_core_trajectory() -> Array[@wire.HostEvent] {
  [
    // 1. SplitPane drag off-window (negative X) then wider, then reset.
    @wire.HostEvent::PointerMove(pointer_id=0, x=224.0, y=200.0, modifiers=0),
    @wire.HostEvent::PointerDown(
      pointer_id=0,
      x=224.0,
      y=200.0,
      button=@locus.MouseButton::Left,
      click_count=1,
      modifiers=0,
    ),
    @wire.HostEvent::PointerMove(pointer_id=0, x=-40.0, y=200.0, modifiers=0),
    @wire.HostEvent::PointerMove(pointer_id=0, x=320.0, y=200.0, modifiers=0),
    @wire.HostEvent::PointerUp(
      pointer_id=0,
      x=320.0,
      y=200.0,
      button=@locus.MouseButton::Left,
      click_count=1,
      modifiers=0,
    ),
    @wire.HostEvent::WorkspaceAction(
      action=@wire.WORKSPACE_ACTION_RESET_SPLIT,
      arg0=0,
      arg1=0,
    ),
    // 2. Tree folder expand then collapse.
    @wire.HostEvent::WorkspaceAction(
      action=@wire.WORKSPACE_ACTION_TOGGLE_TREE_NODE,
      arg0=2,
      arg1=0,
    ),
    // 3. Focus active editor row 0 and compose Chinese text.
    @wire.HostEvent::WorkspaceAction(
      action=@wire.WORKSPACE_ACTION_FOCUS_EDITOR,
      arg0=0,
      arg1=0,
    ),
    @wire.HostEvent::KeyEvent(
      key_kind=@wire.KEY_KIND_DOWN,
      key_code_tag=@wire.KEY_CODE_END,
      key_arg=0,
      modifiers=0,
      text="",
    ),
    @wire.HostEvent::ImeSetMarkedText(
      text="中文拼音",
      sub_sel_start=0,
      sub_sel_len=2,
      rep_start=@wire.IME_NO_REPLACEMENT,
      rep_len=0,
    ),
    // 4. Same-key Reorder while composing (row 0 moves from index 0 -> 2).
    @wire.HostEvent::WorkspaceAction(
      action=@wire.WORKSPACE_ACTION_REORDER_ROWS,
      arg0=0,
      arg1=2,
    ),
    // 5. Scroll active composing row completely offscreen (row 5000) then back to 0.
    @wire.HostEvent::WorkspaceAction(
      action=@wire.WORKSPACE_ACTION_SCROLL_TABLE_TO_ROW,
      arg0=5000,
      arg1=0,
    ),
    @wire.HostEvent::WorkspaceAction(
      action=@wire.WORKSPACE_ACTION_SCROLL_TABLE_TO_ROW,
      arg0=0,
      arg1=0,
    ),
    // 6. Commit Chinese candidate + insert 4-byte Emoji surrogate pair.
    @wire.HostEvent::ImeInsertText(
      text="世界",
      rep_start=@wire.IME_NO_REPLACEMENT,
      rep_len=0,
    ),
    @wire.HostEvent::ImeInsertText(
      text="🚀",
      rep_start=@wire.IME_NO_REPLACEMENT,
      rep_len=0,
    ),
    // 7. Select All -> Cmd+C -> End -> Cmd+V -> Cmd+Z Undo.
    @wire.HostEvent::KeyEvent(
      key_kind=@wire.KEY_KIND_DOWN,
      key_code_tag=@wire.KEY_CODE_CHAR,
      key_arg=97,
      modifiers=@wire.MODIFIER_META,
      text="a", // 'a'
    ),
    @wire.HostEvent::KeyEvent(
      key_kind=@wire.KEY_KIND_DOWN,
      key_code_tag=@wire.KEY_CODE_CHAR,
      key_arg=99,
      modifiers=@wire.MODIFIER_META,
      text="c", // 'c'
    ),
    @wire.HostEvent::KeyEvent(
      key_kind=@wire.KEY_KIND_DOWN,
      key_code_tag=@wire.KEY_CODE_END,
      key_arg=0,
      modifiers=0,
      text="",
    ),
    @wire.HostEvent::KeyEvent(
      key_kind=@wire.KEY_KIND_DOWN,
      key_code_tag=@wire.KEY_CODE_CHAR,
      key_arg=118,
      modifiers=@wire.MODIFIER_META,
      text="v", // 'v'
    ),
    @wire.HostEvent::KeyEvent(
      key_kind=@wire.KEY_KIND_DOWN,
      key_code_tag=@wire.KEY_CODE_CHAR,
      key_arg=122,
      modifiers=@wire.MODIFIER_META,
      text="z", // 'z'
    ),
    // 8. Open modal FocusTrap, Tab twice (must remain trapped), Enter confirms.
    @wire.HostEvent::WorkspaceAction(
      action=@wire.WORKSPACE_ACTION_OPEN_MODAL,
      arg0=0,
      arg1=0,
    ),
    @wire.HostEvent::KeyEvent(
      key_kind=@wire.KEY_KIND_DOWN,
      key_code_tag=@wire.KEY_CODE_TAB,
      key_arg=0,
      modifiers=0,
      text="",
    ),
    @wire.HostEvent::KeyEvent(
      key_kind=@wire.KEY_KIND_DOWN,
      key_code_tag=@wire.KEY_CODE_TAB,
      key_arg=0,
      modifiers=0,
      text="",
    ),
    @wire.HostEvent::KeyEvent(
      key_kind=@wire.KEY_KIND_DOWN,
      key_code_tag=@wire.KEY_CODE_ENTER,
      key_arg=0,
      modifiers=0,
      text="",
    ),
  ]
}

///|
test "APP_KIND_WORKSPACE 100k windowing bounds, split drag, wheel cursor switch, FocusTrap, IME, and 4K caret blink" {
  let host = @app.VirtualHost::new_by_kind(
    @app.APP_KIND_WORKSPACE,
    width=960.0,
    height=600.0,
    scale_factor=1.0,
  ).unwrap()

  // Initial snapshot & 100k constant windowing bounds.
  let s0 = host.query_workspace_snapshot().unwrap()
  assert_near_ws(s0.split_first_size, 220.0)
  assert_eq(s0.tree_visible_count, 11)
  assert_eq(s0.table_item_count, 100000)
  assert_true(s0.table_mounted_count > 0 && s0.table_mounted_count <= 25)
  assert_eq(s0.table_pinned_count, 1)
  assert_eq(s0.active_row_key, 0)
  assert_eq(s0.active_row_index, 0)
  assert_eq(s0.active_row_mount_count, 1)
  assert_eq(s0.editor_text, "Hello")
  assert_true(s0.active_scopes < 900)
  assert_true(s0.active_layout_nodes < 350)
  assert_true(s0.active_scene_nodes < 400)
  assert_true(s0.active_shaped_texts < 120)

  // 1. SplitPane hover ResizeEW + off-window negative X drag + PointerCancel safety.
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerMove(pointer_id=0, x=224.0, y=200.0, modifiers=0),
    )
    .unwrap(),
  )
  assert_eq(host.current_cursor(), @wire.CursorKind::ResizeEW)
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerDown(
        pointer_id=0,
        x=224.0,
        y=200.0,
        button=@locus.MouseButton::Left,
        click_count=1,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  assert_true(host.query_interaction_state().has_pointer_capture)
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerMove(pointer_id=0, x=-50.0, y=200.0, modifiers=0),
    )
    .unwrap(),
  )
  assert_near_ws(
    host.query_workspace_snapshot().unwrap().split_first_size,
    120.0,
  )
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerMove(pointer_id=0, x=310.0, y=200.0, modifiers=0),
    )
    .unwrap(),
  )
  assert_near_ws(
    host.query_workspace_snapshot().unwrap().split_first_size,
    306.0,
  )
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerUp(
        pointer_id=0,
        x=310.0,
        y=200.0,
        button=@locus.MouseButton::Left,
        click_count=1,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  assert_false(host.query_interaction_state().has_pointer_capture)

  // Verify PointerCancel also releases SplitPane capture cleanly.
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerDown(
        pointer_id=0,
        x=310.0,
        y=200.0,
        button=@locus.MouseButton::Left,
        click_count=1,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  assert_true(host.query_interaction_state().has_pointer_capture)
  ignore(host.send_event(@wire.HostEvent::PointerCancel(pointer_id=0)).unwrap())
  assert_false(host.query_interaction_state().has_pointer_capture)

  ignore(
    host
    .send_event(
      @wire.HostEvent::WorkspaceAction(
        action=@wire.WORKSPACE_ACTION_RESET_SPLIT,
        arg0=0,
        arg1=0,
      ),
    )
    .unwrap(),
  )
  assert_near_ws(
    host.query_workspace_snapshot().unwrap().split_first_size,
    220.0,
  )

  // 2. Stationary pointer wheel scroll switches cursor IBeam <-> PointingHand.
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerMove(pointer_id=0, x=400.0, y=82.0, modifiers=0),
    )
    .unwrap(),
  )
  assert_eq(host.current_cursor(), @wire.CursorKind::IBeam)
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerWheel(
        pointer_id=0,
        x=400.0,
        y=82.0,
        delta_x=0.0,
        delta_y=36.0,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  assert_near_ws(host.query_workspace_snapshot().unwrap().table_scroll_y, 36.0)
  assert_eq(host.current_cursor(), @wire.CursorKind::PointingHand)
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerWheel(
        pointer_id=0,
        x=400.0,
        y=82.0,
        delta_x=0.0,
        delta_y=-36.0,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  assert_near_ws(host.query_workspace_snapshot().unwrap().table_scroll_y, 0.0)
  assert_eq(host.current_cursor(), @wire.CursorKind::IBeam)

  // 3. Tab ring traversal + Modal FocusTrap + Escape restore.
  let expected_ring = [
    "tree-root", "btn-modal", "btn-reorder", "btn-menu", "editor-row-0", "btn-status",
    "tree-root",
  ]
  for key in expected_ring {
    ignore(
      host
      .send_event(
        @wire.HostEvent::KeyEvent(
          key_kind=@wire.KEY_KIND_DOWN,
          key_code_tag=@wire.KEY_CODE_TAB,
          key_arg=0,
          modifiers=0,
          text="",
        ),
      )
      .unwrap(),
    )
    assert_eq(host.query_workspace_snapshot().unwrap().focused_key, key)
  }

  // Focus editor row 0, open modal, verify FocusTrap keeps Tab inside modal, Escape restores.
  ignore(
    host
    .send_event(
      @wire.HostEvent::WorkspaceAction(
        action=@wire.WORKSPACE_ACTION_FOCUS_EDITOR,
        arg0=0,
        arg1=0,
      ),
    )
    .unwrap(),
  )
  assert_eq(
    host.query_workspace_snapshot().unwrap().focused_key,
    "editor-row-0",
  )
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
  assert_eq(host.query_interaction_state().trap_depth, 1)
  assert_eq(
    host.query_workspace_snapshot().unwrap().focused_key,
    "modal-confirm",
  )
  ignore(
    host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_TAB,
        key_arg=0,
        modifiers=0,
        text="",
      ),
    )
    .unwrap(),
  )
  assert_eq(
    host.query_workspace_snapshot().unwrap().focused_key,
    "modal-cancel",
  )
  ignore(
    host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_TAB,
        key_arg=0,
        modifiers=0,
        text="",
      ),
    )
    .unwrap(),
  )
  assert_eq(
    host.query_workspace_snapshot().unwrap().focused_key,
    "modal-confirm",
  )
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
  assert_false(host.query_workspace_snapshot().unwrap().modal_open)
  assert_eq(host.query_interaction_state().trap_depth, 0)
  assert_eq(
    host.query_workspace_snapshot().unwrap().focused_key,
    "editor-row-0",
  )

  // 4. Right-click ContextMenu open & select item.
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
  assert_true(host.query_workspace_snapshot().unwrap().context_menu_open)
  // Click first item ("pin-row") inside opened menu at (416, 134).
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
  let s_menu = host.query_workspace_snapshot().unwrap()
  assert_false(s_menu.context_menu_open)
  assert_eq(s_menu.last_menu_action, "pin-row")

  // 5. Nested scroll IME composition + candidate world rect tracking + reorder + offscreen scroll-back.
  ignore(
    host
    .send_event(
      @wire.HostEvent::WorkspaceAction(
        action=@wire.WORKSPACE_ACTION_FOCUS_EDITOR,
        arg0=0,
        arg1=0,
      ),
    )
    .unwrap(),
  )
  ignore(
    host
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
  ignore(
    host
    .send_event(
      @wire.HostEvent::ImeSetMarkedText(
        text="中文拼音",
        sub_sel_start=0,
        sub_sel_len=2,
        rep_start=@wire.IME_NO_REPLACEMENT,
        rep_len=0,
      ),
    )
    .unwrap(),
  )
  let s_ime = host.query_workspace_snapshot().unwrap()
  assert_true(s_ime.editor_has_marked)
  assert_eq(s_ime.editor_marked_text, "中文拼音")
  assert_eq(s_ime.editor_text, "Hello中文拼音")
  assert_eq(s_ime.editor_committed_text, "Hello")
  assert_true(s_ime.editor_visible_ime_underlines >= 2)
  assert_eq(host.query_ime_substring(5, 4), Some(("中文拼音", 5, 4)))

  let ist_before_scroll = host.query_interaction_state()
  assert_true(ist_before_scroll.ime_candidate_valid)
  let (range_rect_before, r_start, r_len) = host
    .query_ime_rect_for_range(5, 4)
    .unwrap()
  assert_eq(r_start, 5)
  assert_eq(r_len, 4)

  // Scroll outer table by +20px -> candidate & firstRect shift by exactly -20px.
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerWheel(
        pointer_id=0,
        x=400.0,
        y=82.0,
        delta_x=0.0,
        delta_y=20.0,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  let ist_after_scroll = host.query_interaction_state()
  let (range_rect_after, _, _) = host.query_ime_rect_for_range(5, 4).unwrap()
  assert_near_ws(
    ist_before_scroll.ime_candidate_rect.min_y() -
    ist_after_scroll.ime_candidate_rect.min_y(),
    20.0,
  )
  assert_near_ws(range_rect_before.min_y() - range_rect_after.min_y(), 20.0)
  // Scroll back to 0.
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerWheel(
        pointer_id=0,
        x=400.0,
        y=82.0,
        delta_x=0.0,
        delta_y=-20.0,
        modifiers=0,
      ),
    )
    .unwrap(),
  )

  // Same-key Reorder during active composition: row 0 moves 0 -> 2 with ZERO unmount/loss.
  ignore(
    host
    .send_event(
      @wire.HostEvent::WorkspaceAction(
        action=@wire.WORKSPACE_ACTION_REORDER_ROWS,
        arg0=0,
        arg1=2,
      ),
    )
    .unwrap(),
  )
  let s_reordered = host.query_workspace_snapshot().unwrap()
  assert_eq(s_reordered.active_row_key, 0)
  assert_eq(s_reordered.active_row_index, 2)
  assert_eq(s_reordered.active_row_mount_count, 1)
  assert_eq(s_reordered.focused_key, "editor-row-0")
  assert_true(s_reordered.editor_has_marked)
  assert_eq(s_reordered.editor_marked_text, "中文拼音")
  let ist_reordered = host.query_interaction_state()
  assert_near_ws(
    ist_reordered.ime_candidate_rect.min_y() -
    ist_before_scroll.ime_candidate_rect.min_y(),
    72.0,
  )

  // Scroll focused composing row far offscreen (row 5000) and back to 0: zero loss & constant bounds!
  ignore(
    host
    .send_event(
      @wire.HostEvent::WorkspaceAction(
        action=@wire.WORKSPACE_ACTION_SCROLL_TABLE_TO_ROW,
        arg0=5000,
        arg1=0,
      ),
    )
    .unwrap(),
  )
  let s_offscreen = host.query_workspace_snapshot().unwrap()
  assert_true(s_offscreen.table_scroll_y >= 179000.0)
  assert_true(s_offscreen.table_mounted_count <= 25)
  assert_true(s_offscreen.active_scopes < 950)
  assert_true(s_offscreen.active_layout_nodes < 380)
  assert_true(s_offscreen.active_scene_nodes < 430)
  assert_true(s_offscreen.active_shaped_texts < 130)
  assert_eq(s_offscreen.table_pinned_count, 1)
  assert_eq(s_offscreen.active_row_mount_count, 1)
  assert_true(s_offscreen.editor_has_marked)
  assert_eq(s_offscreen.editor_marked_text, "中文拼音")
  assert_eq(s_offscreen.focused_key, "editor-row-0")

  ignore(
    host
    .send_event(
      @wire.HostEvent::WorkspaceAction(
        action=@wire.WORKSPACE_ACTION_SCROLL_TABLE_TO_ROW,
        arg0=0,
        arg1=0,
      ),
    )
    .unwrap(),
  )
  let s_returned = host.query_workspace_snapshot().unwrap()
  assert_near_ws(s_returned.table_scroll_y, 0.0)
  assert_eq(s_returned.active_row_mount_count, 1)
  assert_true(s_returned.editor_has_marked)
  assert_eq(s_returned.editor_marked_text, "中文拼音")

  // Commit Chinese candidate + Emoji surrogate pair + Copy/Paste + Cmd+Z / Ctrl+Z parity.
  ignore(
    host
    .send_event(
      @wire.HostEvent::ImeInsertText(
        text="世界",
        rep_start=@wire.IME_NO_REPLACEMENT,
        rep_len=0,
      ),
    )
    .unwrap(),
  )
  ignore(
    host
    .send_event(
      @wire.HostEvent::ImeInsertText(
        text="🚀",
        rep_start=@wire.IME_NO_REPLACEMENT,
        rep_len=0,
      ),
    )
    .unwrap(),
  )
  let s_emoji = host.query_workspace_snapshot().unwrap()
  assert_false(s_emoji.editor_has_marked)
  assert_eq(s_emoji.editor_text, "Hello世界🚀")
  assert_eq(s_emoji.editor_sel_start, 9) // 5 + 2 + 2 UTF-16 code units
  assert_eq(s_emoji.editor_sel_end, 9)

  // Select All + Cmd+C + End + Cmd+V + Cmd+Z
  ignore(
    host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_CHAR,
        key_arg=97,
        modifiers=@wire.MODIFIER_META,
        text="a",
      ),
    )
    .unwrap(),
  )
  ignore(
    host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_CHAR,
        key_arg=99,
        modifiers=@wire.MODIFIER_META,
        text="c",
      ),
    )
    .unwrap(),
  )
  assert_eq(host.clipboard_text(), "Hello世界🚀")
  ignore(
    host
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
  ignore(
    host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_CHAR,
        key_arg=118,
        modifiers=@wire.MODIFIER_META,
        text="v",
      ),
    )
    .unwrap(),
  )
  assert_eq(
    host.query_workspace_snapshot().unwrap().editor_text,
    "Hello世界🚀Hello世界🚀",
  )
  ignore(
    host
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
  assert_eq(
    host.query_workspace_snapshot().unwrap().editor_text,
    "Hello世界🚀",
  )

  // Switch platform to Windows -> Ctrl+Z undoes, Meta+Z does not undo.
  host.set_platform(@focus.PlatformKind::Windows)
  ignore(
    host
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
  assert_eq(
    host.query_workspace_snapshot().unwrap().editor_text,
    "Hello世界🚀",
  )
  ignore(
    host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_CHAR,
        key_arg=122,
        modifiers=@wire.MODIFIER_CTRL,
        text="z",
      ),
    )
    .unwrap(),
  )
  assert_eq(host.query_workspace_snapshot().unwrap().editor_text, "Hello世界")

  // 6. 4K (3840x2160 @ 2.0x) Resize + CaretBlinkTick micro-damage < 1000 px² & text_measure_calls == 0.
  ignore(
    host
    .send_event(
      @wire.HostEvent::Resize(width=3840.0, height=2160.0, scale_factor=2.0),
    )
    .unwrap(),
  )
  // Scale change must remeasure text nodes (N-01).
  assert_true(host.last_stats().text_measure_calls > 0)
  // Idle frame after resize is strictly no-op.
  let idle_frame = host.send_event(@wire.HostEvent::IdleTick).unwrap()
  assert_true(idle_frame.is_noop())
  assert_eq(host.last_stats().text_measure_calls, 0)

  // Caret blink OFF under 4K viewport.
  let blink_off = host.send_event(@wire.HostEvent::CaretBlinkTick).unwrap()
  let st_off = host.last_stats()
  assert_false(blink_off.is_noop())
  assert_eq(st_off.layout_patches, 0)
  assert_eq(st_off.text_measure_calls, 0)
  assert_eq(st_off.damage_rect_count, 1)
  assert_true(st_off.damage_area > 0.0 && st_off.damage_area < 1000.0)
  assert_false(host.query_workspace_snapshot().unwrap().editor_caret_visible)

  // Caret blink ON under 4K viewport.
  let blink_on = host.send_event(@wire.HostEvent::CaretBlinkTick).unwrap()
  let st_on = host.last_stats()
  assert_false(blink_on.is_noop())
  assert_eq(st_on.layout_patches, 0)
  assert_eq(st_on.text_measure_calls, 0)
  assert_eq(st_on.damage_rect_count, 1)
  assert_true(st_on.damage_area > 0.0 && st_on.damage_area < 1000.0)
  assert_true(host.query_workspace_snapshot().unwrap().editor_caret_visible)

  // 7. PointerLeaveViewport clears hover -> Arrow cursor.
  ignore(
    host
    .send_event(@wire.HostEvent::PointerLeaveViewport(pointer_id=0))
    .unwrap(),
  )
  assert_eq(host.current_cursor(), @wire.CursorKind::Arrow)

  // 8. Strict zero-leak teardown (including focus_clean & registered_editors == 0).
  ignore(host.close().unwrap())
  let diag = host.diagnostics()
  assert_true(diag.session.focus_clean)
  assert_eq(diag.session.registered_editors, 0)
  assert_eq(diag.session.registered_node_cursors, 0)
  assert_true(diag.is_all_strictly_clean())
}

///|
test "APP_KIND_WORKSPACE identical replay parity across VirtualHost and MultiWindowVirtualHost" {
  let traj = workspace_core_trajectory()

  // Run on VirtualHost.
  let vh = @app.VirtualHost::new_by_kind(
    @app.APP_KIND_WORKSPACE,
    width=960.0,
    height=600.0,
    scale_factor=1.0,
  ).unwrap()
  for ev in traj {
    ignore(vh.send_event(ev).unwrap())
  }
  let snap_vh = vh.query_workspace_snapshot().unwrap()
  let ist_vh = vh.query_interaction_state()

  // Run exact same trajectory on MultiWindowVirtualHost.
  let mw = @app.MultiWindowVirtualHost::new()
  let win = mw
    .open_window_by_kind(
      @app.APP_KIND_WORKSPACE,
      width=960.0,
      height=600.0,
      scale_factor=1.0,
    )
    .unwrap()
  for ev in traj {
    ignore(mw.send_event(win, ev).unwrap())
  }
  let snap_mw = mw.runtime().query_workspace_snapshot(win).unwrap().unwrap()
  let ist_mw = mw.runtime().query_interaction_state(win).unwrap()

  // Exact bit-for-bit parity across all snapshot & interaction fields.
  assert_eq(snap_vh, snap_mw)
  assert_eq(ist_vh, ist_mw)
  assert_eq(snap_vh.editor_text, "Hello世界🚀")
  assert_eq(snap_vh.active_row_index, 2)
  assert_eq(snap_vh.active_row_mount_count, 1)
  assert_eq(snap_vh.modal_confirm_count, 1)
  assert_false(snap_vh.modal_open)
  assert_eq(snap_vh.focused_key, "editor-row-0")
  assert_eq(snap_vh.tree_visible_count, 24)
  assert_eq(snap_vh.table_item_count, 100000)

  // Both tear down strictly clean.
  ignore(vh.close().unwrap())
  assert_true(vh.diagnostics().is_all_strictly_clean())
  ignore(mw.close_window(win).unwrap())
  assert_true(mw.runtime().query_diagnostics(win).unwrap().is_strictly_clean())
  assert_true(mw.runtime().is_runtime_clean())
  assert_eq(mw.pool_of(win).unwrap().active_count(), 0)
  assert_eq(mw.pool_of(win).unwrap().violation_count(), 0)
}

///|
test "APP_KIND_WORKSPACE IMM32 update_composition, cancel, unmarkText, and ClipboardPaste wire paths" {
  let host = @app.VirtualHost::new_by_kind(
    @app.APP_KIND_WORKSPACE,
    width=960.0,
    height=600.0,
    scale_factor=1.0,
  ).unwrap()
  ignore(
    host
    .send_event(
      @wire.HostEvent::WorkspaceAction(
        action=@wire.WORKSPACE_ACTION_FOCUS_EDITOR,
        arg0=0,
        arg1=0,
      ),
    )
    .unwrap(),
  )
  ignore(
    host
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
  // Windows IMM32 style update composition -> cancel restores original text.
  ignore(
    host
    .send_event(
      @wire.HostEvent::ImeUpdateComposition(text="测试", cursor_pos=2),
    )
    .unwrap(),
  )
  let s1 = host.query_workspace_snapshot().unwrap()
  assert_true(s1.editor_has_marked)
  assert_eq(s1.editor_text, "Hello测试")
  assert_true(s1.editor_visible_ime_underlines >= 1)

  ignore(host.send_event(@wire.HostEvent::ImeCancelComposition).unwrap())
  let s2 = host.query_workspace_snapshot().unwrap()
  assert_false(s2.editor_has_marked)
  assert_eq(s2.editor_text, "Hello")
  assert_eq(s2.editor_visible_ime_underlines, 0)

  // Re-compose and commit via ImeUnmarkText.
  ignore(
    host
    .send_event(
      @wire.HostEvent::ImeUpdateComposition(text="提交", cursor_pos=2),
    )
    .unwrap(),
  )
  ignore(host.send_event(@wire.HostEvent::ImeUnmarkText).unwrap())
  let s3 = host.query_workspace_snapshot().unwrap()
  assert_false(s3.editor_has_marked)
  assert_eq(s3.editor_text, "Hello提交")
  assert_eq(s3.editor_committed_text, "Hello提交")

  // Direct ClipboardPaste wire event.
  ignore(host.send_event(@wire.HostEvent::ClipboardPaste(text="🎉")).unwrap())
  assert_eq(
    host.query_workspace_snapshot().unwrap().editor_text,
    "Hello提交🎉",
  )

  ignore(host.close().unwrap())
  assert_true(host.diagnostics().is_all_strictly_clean())
}

///|
test "DEF-01 regression: IME (start, len=INT32_MAX) saturates without overflow and invalid key_arg scalar is guarded" {
  let host = @app.VirtualHost::new_by_kind(
    @app.APP_KIND_WORKSPACE,
    width=960.0,
    height=600.0,
    scale_factor=1.0,
  ).unwrap()
  ignore(
    host
    .send_event(
      @wire.HostEvent::WorkspaceAction(
        action=@wire.WORKSPACE_ACTION_FOCUS_EDITOR,
        arg0=0,
        arg1=0,
      ),
    )
    .unwrap(),
  )

  // 1. query_ime_substring & query_ime_rect_for_range with len = INT32_MAX (2147483647) on "Hello"
  assert_eq(host.query_ime_substring(2, 2147483647), Some(("llo", 2, 3)))
  let (r_rect, r_start, r_len) = host
    .query_ime_rect_for_range(2, 2147483647)
    .unwrap()
  assert_eq(r_start, 2)
  assert_eq(r_len, 3)
  assert_true(r_rect.width() > 0.0)

  // 2. ImeSetMarkedText with both sub_sel_len=INT32_MAX and rep_len=INT32_MAX
  ignore(
    host
    .send_event(
      @wire.HostEvent::ImeSetMarkedText(
        text="中文",
        sub_sel_start=1,
        sub_sel_len=2147483647,
        rep_start=1,
        rep_len=2147483647,
      ),
    )
    .unwrap(),
  )
  let s_marked = host.query_workspace_snapshot().unwrap()
  assert_true(s_marked.editor_has_marked)
  assert_eq(s_marked.editor_text, "H中文")
  assert_eq(s_marked.editor_marked_text, "中文")
  assert_eq(s_marked.editor_sel_start, 2)
  assert_eq(s_marked.editor_sel_end, 3)
  // Cancel restores "Hello" untouched.
  ignore(host.send_event(@wire.HostEvent::ImeCancelComposition).unwrap())
  assert_eq(host.query_workspace_snapshot().unwrap().editor_text, "Hello")

  // 3. ImeInsertText with rep_start=1, rep_len=INT32_MAX on "Hello" -> "HX" (never "Xello")
  ignore(
    host
    .send_event(
      @wire.HostEvent::ImeInsertText(text="X", rep_start=1, rep_len=2147483647),
    )
    .unwrap(),
  )
  assert_eq(host.query_workspace_snapshot().unwrap().editor_text, "HX")

  // 4. Emoji surrogate pair boundary with len=INT32_MAX
  ignore(
    host
    .send_event(
      @wire.HostEvent::ImeInsertText(
        text="🚀",
        rep_start=@wire.IME_NO_REPLACEMENT,
        rep_len=0,
      ),
    )
    .unwrap(),
  )
  assert_eq(host.query_ime_substring(2, 2147483647), Some(("🚀", 2, 2)))

  // 5. Direct AppSession::dispatch_event with invalid surrogate/out-of-range key_arg
  let sess = host.app_session()
  let pool = host.text_pool()
  ignore(
    sess.dispatch_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_CHAR,
        key_arg=0xD800,
        modifiers=0,
        text="",
      ),
      pool,
    ),
  )
  ignore(
    sess.dispatch_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_CHAR,
        key_arg=0x110000,
        modifiers=0,
        text="",
      ),
      pool,
    ),
  )
  assert_eq(host.query_workspace_snapshot().unwrap().editor_text, "HX🚀")

  ignore(host.close().unwrap())
  assert_true(host.diagnostics().is_all_strictly_clean())
}

///|
test "DEF-02 regression: FrameCommit, InteractionState, and WorkspaceSnapshot share single cursor authority for non-zero pointer_id" {
  let host = @app.VirtualHost::new_by_kind(
    @app.APP_KIND_WORKSPACE,
    width=960.0,
    height=600.0,
    scale_factor=1.0,
  ).unwrap()

  // Hover SplitPane divider with pointer_id=1 -> all three cursor views must be ResizeEW.
  let f1 = host
    .send_event(
      @wire.HostEvent::PointerMove(pointer_id=1, x=224.0, y=200.0, modifiers=0),
    )
    .unwrap()
  let ist1 = host.query_interaction_state()
  let snap1 = host.query_workspace_snapshot().unwrap()
  assert_eq(f1.cursor, @wire.CursorKind::ResizeEW)
  assert_eq(ist1.cursor, @wire.CursorKind::ResizeEW)
  assert_eq(snap1.cursor, @wire.CursorKind::ResizeEW)

  // Move pointer_id=1 over Row 0 editor -> all three IBeam.
  let f2 = host
    .send_event(
      @wire.HostEvent::PointerMove(pointer_id=1, x=400.0, y=82.0, modifiers=0),
    )
    .unwrap()
  let ist2 = host.query_interaction_state()
  let snap2 = host.query_workspace_snapshot().unwrap()
  assert_eq(f2.cursor, @wire.CursorKind::IBeam)
  assert_eq(ist2.cursor, @wire.CursorKind::IBeam)
  assert_eq(snap2.cursor, @wire.CursorKind::IBeam)

  // Stationary pointer_id=1 wheel scroll -> all three switch to PointingHand.
  let f3 = host
    .send_event(
      @wire.HostEvent::PointerWheel(
        pointer_id=1,
        x=400.0,
        y=82.0,
        delta_x=0.0,
        delta_y=36.0,
        modifiers=0,
      ),
    )
    .unwrap()
  let ist3 = host.query_interaction_state()
  let snap3 = host.query_workspace_snapshot().unwrap()
  assert_eq(f3.cursor, @wire.CursorKind::PointingHand)
  assert_eq(ist3.cursor, @wire.CursorKind::PointingHand)
  assert_eq(snap3.cursor, @wire.CursorKind::PointingHand)

  // Leave viewport with pointer_id=1 -> all three return to Arrow.
  let f4 = host
    .send_event(@wire.HostEvent::PointerLeaveViewport(pointer_id=1))
    .unwrap()
  let ist4 = host.query_interaction_state()
  let snap4 = host.query_workspace_snapshot().unwrap()
  assert_eq(f4.cursor, @wire.CursorKind::Arrow)
  assert_eq(ist4.cursor, @wire.CursorKind::Arrow)
  assert_eq(snap4.cursor, @wire.CursorKind::Arrow)

  ignore(host.close().unwrap())
  assert_true(host.diagnostics().is_all_strictly_clean())
}

///|
test "M-01.1 APP_KIND_WORKSPACE Phase 2 showcase: gradients, Bezier icon, PushClipPath chart, ImageVisual, blurred shadow overlays, Tooltip/ContextMenu DrawTextRun, and editor h/v scroll + double-click + Chinese IME" {
  let host = @app.VirtualHost::new_by_kind(
    @app.APP_KIND_WORKSPACE,
    width=1000.0,
    height=600.0,
    scale_factor=1.0,
  ).unwrap()

  // 1. Inspect Frame 0 DisplayFrame ops for all Phase 2 showcase primitives.
  let f0 = host.last_frame().unwrap()
  assert_true(f0.display_frame.is_stack_balanced())
  let mut has_linear_grad = false
  let mut has_radial_grad = false
  let mut has_path_fill = false
  let mut has_path_stroke = false
  let mut has_clip_path = false
  let mut has_showcase_image = false
  let mut drawn_text_count = 0
  for op in f0.display_frame.ops() {
    match op {
      @locus.RenderOp::DrawRectFill(_, @locus.Paint::LinearGradient(_)) =>
        has_linear_grad = true
      @locus.RenderOp::DrawRoundedRectFill(_, @locus.Paint::RadialGradient(_)) =>
        has_radial_grad = true
      @locus.RenderOp::DrawPathFill(_, _) => has_path_fill = true
      @locus.RenderOp::DrawPathStroke(_, _) => has_path_stroke = true
      @locus.RenderOp::PushClipPath(_) => has_clip_path = true
      @locus.RenderOp::DrawImage(image~, ..) =>
        if image.to_raw() == @app.WORKSPACE_SHOWCASE_IMAGE_ID {
          has_showcase_image = true
        }
      @locus.RenderOp::DrawTextRun(shaped_text~, ..) => {
        assert_true(shaped_text.is_valid())
        drawn_text_count = drawn_text_count + 1
      }
      _ => ()
    }
  }
  assert_true(has_linear_grad)
  assert_true(has_radial_grad)
  assert_true(has_path_fill)
  assert_true(has_path_stroke)
  assert_true(has_clip_path)
  assert_true(has_showcase_image)
  assert_true(drawn_text_count > 10)
  let base_shaped = host.text_pool().active_count()

  // 2. Hover toolbar "Modal" button (world x=232..320, y=4..32) -> Tooltip with BoxShadow + valid DrawTextRun!
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerMove(pointer_id=0, x=276.0, y=18.0, modifiers=0),
    )
    .unwrap(),
  )
  let f_tip = host.last_frame().unwrap()
  assert_true(f_tip.display_frame.is_stack_balanced())
  let mut saw_tip_shadow = false
  let mut saw_tip_text = false
  let mut tip_text_id = 0
  for op in f_tip.display_frame.ops() {
    match op {
      @locus.RenderOp::DrawBoxShadow(_, sh) =>
        if !sh.inset() && sh.blur_radius() >= 10.0 {
          saw_tip_shadow = true
        }
      @locus.RenderOp::DrawTextRun(shaped_text~, ..) =>
        if shaped_text.is_valid() {
          match host.text_pool().text_of(shaped_text.to_raw()) {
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
  assert_true(saw_tip_text)
  assert_true(tip_text_id > 0)

  // Move pointer away -> Tooltip closes and its shaped text ID is retired back to baseline.
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerMove(pointer_id=0, x=10.0, y=10.0, modifiers=0),
    )
    .unwrap(),
  )
  assert_false(host.text_pool().is_live(tip_text_id))
  assert_eq(host.text_pool().active_count(), base_shaped)

  // 3. Right-click workspace table -> ContextMenu with BoxShadow + checkmark/label/shortcut DrawTextRun!
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerDown(
        pointer_id=0,
        x=400.0,
        y=140.0,
        button=@locus.MouseButton::Right,
        click_count=1,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  assert_true(host.query_workspace_snapshot().unwrap().context_menu_open)
  let f_menu = host.last_frame().unwrap()
  assert_true(f_menu.display_frame.is_stack_balanced())
  let mut saw_menu_shadow = false
  let menu_texts : Array[String] = []
  let mut menu_pin_id = 0
  for op in f_menu.display_frame.ops() {
    match op {
      @locus.RenderOp::DrawBoxShadow(_, sh) =>
        if !sh.inset() && sh.blur_radius() >= 14.0 {
          saw_menu_shadow = true
        }
      @locus.RenderOp::DrawTextRun(shaped_text~, ..) =>
        if shaped_text.is_valid() {
          match host.text_pool().text_of(shaped_text.to_raw()) {
            Some(s) => {
              menu_texts.push(s)
              if s == "Pin Active Row" {
                menu_pin_id = shaped_text.to_raw()
              }
            }
            None => ()
          }
        }
      _ => ()
    }
  }
  assert_true(saw_menu_shadow)
  assert_true(menu_texts.contains("✓"))
  assert_true(menu_texts.contains("Pin Active Row"))
  assert_true(menu_texts.contains("Cmd+P"))
  assert_true(menu_texts.contains("Open Confirm Dialog"))
  assert_true(menu_texts.contains("Cmd+Shift+M"))
  assert_true(menu_texts.contains("Reset Split Pane"))
  assert_true(menu_texts.contains("Cmd+Shift+R"))
  assert_true(menu_pin_id > 0)
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerUp(
        pointer_id=0,
        x=400.0,
        y=140.0,
        button=@locus.MouseButton::Right,
        click_count=1,
        modifiers=0,
      ),
    )
    .unwrap(),
  )

  // Click first item ("Pin Active Row") to close menu and retire all menu shaped texts.
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerDown(
        pointer_id=0,
        x=420.0,
        y=156.0,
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
        x=420.0,
        y=156.0,
        button=@locus.MouseButton::Left,
        click_count=1,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  assert_false(host.query_workspace_snapshot().unwrap().context_menu_open)
  assert_eq(
    host.query_workspace_snapshot().unwrap().last_menu_action,
    "pin-row",
  )
  assert_false(host.text_pool().is_live(menu_pin_id))

  // 4. Open Modal Confirm Dialog -> verify blurred BoxShadow + visible text DrawTextRun, then Escape close.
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
  let f_modal = host.last_frame().unwrap()
  let mut saw_modal_shadow = false
  let modal_texts : Array[String] = []
  for op in f_modal.display_frame.ops() {
    match op {
      @locus.RenderOp::DrawBoxShadow(_, sh) =>
        if !sh.inset() && sh.blur_radius() >= 16.0 {
          saw_modal_shadow = true
        }
      @locus.RenderOp::DrawTextRun(shaped_text~, ..) =>
        if shaped_text.is_valid() {
          match host.text_pool().text_of(shaped_text.to_raw()) {
            Some(s) => modal_texts.push(s)
            None => ()
          }
        }
      _ => ()
    }
  }
  assert_true(saw_modal_shadow)
  assert_true(modal_texts.contains("Confirm Dialog"))
  assert_true(modal_texts.contains("Confirm"))
  assert_true(modal_texts.contains("Cancel"))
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
  assert_false(host.query_workspace_snapshot().unwrap().modal_open)

  // 5. Single-line editor row 0: horizontal internal scroll + double-click word select + Chinese IME.
  ignore(
    host
    .send_event(
      @wire.HostEvent::WorkspaceAction(
        action=@wire.WORKSPACE_ACTION_FOCUS_EDITOR,
        arg0=0,
        arg1=0,
      ),
    )
    .unwrap(),
  )
  ignore(
    host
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
  ignore(
    host
    .send_event(
      @wire.HostEvent::ImeInsertText(
        text=" alpha_word 0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ",
        rep_start=@wire.IME_NO_REPLACEMENT,
        rep_len=0,
      ),
    )
    .unwrap(),
  )
  let s_hscroll = host.query_workspace_snapshot().unwrap()
  let (ime_h, _, _) = host
    .query_ime_rect_for_range(s_hscroll.editor_sel_end, 0)
    .unwrap()
  // Editor row 0 sits in Content column (world x = 228 + 90 = 318 .. 318 + 352 = 670).
  assert_true(ime_h.min_x() >= 318.0 && ime_h.max_x() <= 670.0)

  // Home scrolls back to x=0; double-click "Hello" selects range [0, 5].
  ignore(
    host
    .send_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_HOME,
        key_arg=0,
        modifiers=0,
        text="",
      ),
    )
    .unwrap(),
  )
  let (ime_start, _, _) = host.query_ime_rect_for_range(2, 0).unwrap()
  let dbl_x = ime_start.min_x() + 2.0
  let dbl_y = ime_start.min_y() + 6.0
  ignore(
    host
    .send_event(
      @wire.HostEvent::PointerDown(
        pointer_id=0,
        x=dbl_x,
        y=dbl_y,
        button=@locus.MouseButton::Left,
        click_count=2,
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
        x=dbl_x,
        y=dbl_y,
        button=@locus.MouseButton::Left,
        click_count=2,
        modifiers=0,
      ),
    )
    .unwrap(),
  )
  let s_dbl = host.query_workspace_snapshot().unwrap()
  assert_eq(s_dbl.editor_sel_start, 0)
  assert_eq(s_dbl.editor_sel_end, 5)

  // Replace selected word via Chinese IME composition + commit.
  ignore(
    host
    .send_event(
      @wire.HostEvent::ImeSetMarkedText(
        text="nihao",
        sub_sel_start=0,
        sub_sel_len=5,
        rep_start=@wire.IME_NO_REPLACEMENT,
        rep_len=0,
      ),
    )
    .unwrap(),
  )
  assert_true(host.query_workspace_snapshot().unwrap().editor_has_marked)
  ignore(
    host
    .send_event(
      @wire.HostEvent::ImeInsertText(
        text="你好",
        rep_start=@wire.IME_NO_REPLACEMENT,
        rep_len=0,
      ),
    )
    .unwrap(),
  )
  let s_ime = host.query_workspace_snapshot().unwrap()
  assert_false(s_ime.editor_has_marked)
  assert_true(s_ime.editor_committed_text.has_prefix("你好 alpha_word"))

  // 6. Multi-line editor row 2 (key % 4 == 2): vertical internal scroll + Enter newline + triple-click.
  ignore(
    host
    .send_event(
      @wire.HostEvent::WorkspaceAction(
        action=@wire.WORKSPACE_ACTION_FOCUS_EDITOR,
        arg0=2,
        arg1=0,
      ),
    )
    .unwrap(),
  )
  let s_row2 = host.query_workspace_snapshot().unwrap()
  assert_eq(s_row2.active_row_key, 2)
  assert_true(s_row2.editor_text.contains("\n"))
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
  ignore(
    host
    .send_event(
      @wire.HostEvent::ImeInsertText(
        text="Line 4 vertical scroll",
        rep_start=@wire.IME_NO_REPLACEMENT,
        rep_len=0,
      ),
    )
    .unwrap(),
  )
  let s_row2_after = host.query_workspace_snapshot().unwrap()
  assert_true(s_row2_after.editor_text.contains("Line 4 vertical scroll"))
  let (ime_v, _, _) = host
    .query_ime_rect_for_range(s_row2_after.editor_sel_end, 0)
    .unwrap()
  // Row 2 is at y = 36 (toolbar) + 28 (header) + 2 * 36 = 136 .. 168 (editor height 32).
  assert_true(ime_v.min_y() >= 136.0 && ime_v.max_y() <= 172.0)

  // 7. Strict zero-leak teardown.
  ignore(host.close().unwrap())
  let diag = host.diagnostics()
  assert_true(diag.is_all_strictly_clean())
  assert_eq(diag.pool_active_count, 0)
  assert_eq(diag.pool_violations, 0)
  assert_eq(host.text_pool().active_count(), 0)
}
