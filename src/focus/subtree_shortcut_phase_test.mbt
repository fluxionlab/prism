///|
test "M-02.1: ShortcutScope::subtree backward compatibility, ShortcutPhase derives, and 7-phase dispatch ordering" {
  let rt = @delta.Runtime::new()
  let fm = @focus.FocusManager::new(rt, platform=@focus.PlatformKind::MacOS)
  let scope = rt.create_scope()

  let outer = fm.register_node(focusable=false, key="outer", scope~)
  let panel = fm.register_node(parent=outer, focusable=true, tab_index=-1, key="panel", scope~)
  let child = fm.register_node(parent=panel, key="child", scope~)
  let sibling = fm.register_node(parent=outer, key="sibling", scope~)

  // 1. ShortcutScope::subtree returns ShortcutScope::Node(root) and preserves
  //    existing 3-variant exhaustive match without wildcard.
  let sub_scope = @focus.ShortcutScope::subtree(panel)
  assert_eq(sub_scope, @focus.ShortcutScope::Node(panel))
  let matched_id = match sub_scope {
    Node(id) => Some(id)
    Trap(_) => None
    Global => None
  }
  assert_eq(matched_id, Some(panel))

  // ShortcutPhase Eq / Hash / Debug consistency.
  let phase_map : Map[@focus.ShortcutPhase, Int32] = Map([])
  phase_map.set(@focus.ShortcutPhase::BeforeCapture, 1)
  phase_map.set(@focus.ShortcutPhase::AfterBubble, 2)
  assert_eq(phase_map.get(@focus.ShortcutPhase::BeforeCapture), Some(1))
  assert_eq(phase_map.get(@focus.ShortcutPhase::AfterBubble), Some(2))
  assert_true(
    @focus.ShortcutPhase::BeforeCapture != @focus.ShortcutPhase::AfterBubble,
  )

  // 2. Full 7-phase ordering on Tab when both BeforeCapture and AfterBubble
  //    pass_through without prevent_default:
  //    1:BeforeCapture -> 2a:Capture -> 2b:TargetUser -> 2c:TargetDefault
  //    -> 2d:AncestorBubble -> 2e:AfterBubble -> 3:TabNavigation.
  assert_true(fm.focus(child))
  let log : Array[String] = []
  let consume_after_bubble : Ref[Bool] = Ref(false)
  let prevent_after_bubble : Ref[Bool] = Ref(false)
  let prevent_before_capture : Ref[Bool] = Ref(false)
  let consume_in_bubble : Ref[Bool] = Ref(false)
  let prevent_in_bubble : Ref[Bool] = Ref(false)

  ignore(
    fm.register_shortcut(
      @focus.ShortcutCombo::new(@focus.KeyCode::Tab),
      sctx => {
        log.push("1:before_capture")
        if prevent_before_capture.val {
          sctx.prevent_default()
        }
        sctx.pass_through()
      },
      target=@focus.ShortcutScope::Global,
      phase=@focus.ShortcutPhase::BeforeCapture,
      scope~,
    ),
  )
  ignore(
    fm.on_key(
      panel,
      _ => log.push("2a:capture_panel"),
      capture=true,
      scope~,
    ),
  )
  ignore(
    fm.on_key(
      child,
      _ => log.push("2b:target_user"),
      scope~,
    ),
  )
  ignore(
    fm.set_default_key_handler(
      child,
      _ => log.push("2c:target_default"),
      scope~,
    ),
  )
  ignore(
    fm.on_key(
      panel,
      kctx => {
        log.push("2d:bubble_panel")
        if consume_in_bubble.val {
          kctx.consume()
        }
        if prevent_in_bubble.val {
          kctx.prevent_default()
        }
      },
      scope~,
    ),
  )
  let sid_ab = fm.register_shortcut(
    @focus.ShortcutCombo::new(@focus.KeyCode::Tab),
    sctx => {
      log.push("2e:after_bubble")
      if !consume_after_bubble.val {
        sctx.pass_through()
      }
      if prevent_after_bubble.val {
        sctx.prevent_default()
      }
    },
    target=@focus.ShortcutScope::subtree(panel),
    phase=@focus.ShortcutPhase::AfterBubble,
    scope~,
  )

  let res_full = fm.dispatch_key(@focus.KeyEvent::down(@focus.KeyCode::Tab))
  assert_eq(log, [
    "1:before_capture", "2a:capture_panel", "2b:target_user", "2c:target_default",
    "2d:bubble_panel", "2e:after_bubble",
  ])
  assert_true(res_full.handled)
  assert_true(res_full.navigation_applied)
  assert_eq(res_full.consumed_by_shortcut, None)
  assert_eq(fm.focused(), Some(sibling))

  // 3. AfterBubble consuming Tab intercepts BEFORE Phase 3 navigation.
  assert_true(fm.focus(child))
  log.clear()
  consume_after_bubble.val = true
  let res_ab_consume = fm.dispatch_key(@focus.KeyEvent::down(@focus.KeyCode::Tab))
  assert_eq(log, [
    "1:before_capture", "2a:capture_panel", "2b:target_user", "2c:target_default",
    "2d:bubble_panel", "2e:after_bubble",
  ])
  assert_true(res_ab_consume.handled)
  assert_false(res_ab_consume.navigation_applied)
  assert_eq(res_ab_consume.consumed_by_shortcut, Some(sid_ab))
  assert_eq(fm.focused(), Some(child))

  // 4. KeyEventKind::Up NEVER triggers BeforeCapture or AfterBubble.
  log.clear()
  let res_up = fm.dispatch_key(@focus.KeyEvent::up(@focus.KeyCode::Tab))
  assert_eq(log, [
    "2a:capture_panel", "2b:target_user", "2c:target_default", "2d:bubble_panel",
  ])
  assert_false(res_up.handled)
  assert_eq(res_up.consumed_by_shortcut, None)

  // 5. KeyEventKind::Repeat DOES trigger AfterBubble.
  log.clear()
  let res_rep = fm.dispatch_key(@focus.KeyEvent::repeat(@focus.KeyCode::Tab))
  assert_true(res_rep.handled)
  assert_eq(res_rep.consumed_by_shortcut, Some(sid_ab))

  // 6. AfterBubble pass_through + prevent_default suppresses Phase 3 navigation.
  log.clear()
  consume_after_bubble.val = false
  prevent_after_bubble.val = true
  let res_ab_pd = fm.dispatch_key(@focus.KeyEvent::down(@focus.KeyCode::Tab))
  assert_false(res_ab_pd.handled)
  assert_true(res_ab_pd.default_prevented)
  assert_false(res_ab_pd.navigation_applied)
  assert_eq(res_ab_pd.consumed_by_shortcut, None)
  assert_eq(fm.focused(), Some(child))
  prevent_after_bubble.val = false

  // 7. Phase 2 consume skips AfterBubble and Phase 3.
  log.clear()
  consume_after_bubble.val = true
  consume_in_bubble.val = true
  let res_bub_consume = fm.dispatch_key(
    @focus.KeyEvent::down(@focus.KeyCode::Tab),
  )
  assert_eq(log, [
    "1:before_capture", "2a:capture_panel", "2b:target_user", "2c:target_default",
    "2d:bubble_panel",
  ])
  assert_true(res_bub_consume.handled)
  assert_eq(res_bub_consume.consumed_by_shortcut, None)
  consume_in_bubble.val = false

  // 8. Phase 2 prevent_default (even without consume) skips AfterBubble and Phase 3.
  log.clear()
  prevent_in_bubble.val = true
  let res_bub_pd = fm.dispatch_key(@focus.KeyEvent::down(@focus.KeyCode::Tab))
  assert_eq(log, [
    "1:before_capture", "2a:capture_panel", "2b:target_user", "2c:target_default",
    "2d:bubble_panel",
  ])
  assert_false(res_bub_pd.handled)
  assert_true(res_bub_pd.default_prevented)
  assert_eq(res_bub_pd.consumed_by_shortcut, None)
  prevent_in_bubble.val = false

  // 9. Phase 1 pass_through + prevent_default skips Phase 2c, AfterBubble, and Phase 3.
  log.clear()
  prevent_before_capture.val = true
  let res_p1_pd = fm.dispatch_key(@focus.KeyEvent::down(@focus.KeyCode::Tab))
  assert_eq(log, [
    "1:before_capture", "2a:capture_panel", "2b:target_user", "2d:bubble_panel",
  ])
  assert_false(res_p1_pd.handled)
  assert_true(res_p1_pd.default_prevented)
  assert_eq(res_p1_pd.consumed_by_shortcut, None)

  scope.dispose()
  assert_true(fm.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "M-02.1: AfterBubble specificity, sibling isolation, path_len==0 Global/Trap, IME/editor_filter guards, and node cleanup" {
  // Part A: specificity, sibling isolation, no-focus Global/Trap, IME & macOS editor_filter
  {
    let rt = @delta.Runtime::new()
    let fm = @focus.FocusManager::new(rt, platform=@focus.PlatformKind::MacOS)
    let ime_active : Ref[Bool] = Ref(false)
    let editable_focused : Ref[Bool] = Ref(false)
    fm.set_input_guard_provider(
      is_editable_editor_focused=Some(() => editable_focused.val),
      is_ime_composing=Some(() => ime_active.val),
    )
    let scope = rt.create_scope()

    let root = fm.register_node(focusable=false, key="root", scope~)
    let outer_panel = fm.register_node(
      parent=root,
      focusable=true,
      tab_index=-1,
      key="outer_panel",
      scope~,
    )
    let inner_panel_scope = rt.try_create_child_scope(owner=scope).unwrap()
    let inner_panel = fm.register_node(
      parent=outer_panel,
      focusable=true,
      tab_index=-1,
      key="inner_panel",
      scope=inner_panel_scope,
    )
    let inner_leaf = fm.register_node(
      parent=inner_panel,
      key="inner_leaf",
      scope=inner_panel_scope,
    )
    let sibling_pane = fm.register_node(
      parent=root,
      focusable=true,
      tab_index=-1,
      key="sibling_pane",
      scope~,
    )
    let sibling_leaf = fm.register_node(
      parent=sibling_pane,
      key="sibling_leaf",
      scope~,
    )

    let hits : Array[String] = []
    let inner_pass : Ref[Bool] = Ref(false)
    ignore(
      fm.register_shortcut(
        @focus.ShortcutCombo::new(@focus.KeyCode::Escape),
        sctx => {
          hits.push("inner")
          if inner_pass.val {
            sctx.pass_through()
          }
        },
        target=@focus.ShortcutScope::subtree(inner_panel),
        phase=@focus.ShortcutPhase::AfterBubble,
        scope=inner_panel_scope,
      ),
    )
    ignore(
      fm.register_shortcut(
        @focus.ShortcutCombo::new(@focus.KeyCode::Escape),
        _ => hits.push("outer"),
        target=@focus.ShortcutScope::subtree(outer_panel),
        phase=@focus.ShortcutPhase::AfterBubble,
        scope~,
      ),
    )
    ignore(
      fm.register_shortcut(
        @focus.ShortcutCombo::new(@focus.KeyCode::Escape),
        _ => hits.push("global"),
        target=@focus.ShortcutScope::Global,
        phase=@focus.ShortcutPhase::AfterBubble,
        scope~,
      ),
    )
    ignore(
      fm.register_shortcut(
        @focus.ShortcutCombo::new(@focus.KeyCode::F(4)),
        _ => hits.push("f4_ime_exempt"),
        target=@focus.ShortcutScope::Global,
        phase=@focus.ShortcutPhase::AfterBubble,
        ignore_during_ime=false,
        scope~,
      ),
    )
    ignore(
      fm.register_shortcut(
        @focus.ShortcutCombo::new(@focus.KeyCode::char("k")),
        _ => hits.push("plain_k_cmd_only"),
        target=@focus.ShortcutScope::Global,
        phase=@focus.ShortcutPhase::AfterBubble,
        editor_filter=@focus.EditorShortcutFilter::AllowPrimaryCommandOnly,
        scope~,
      ),
    )
    ignore(
      fm.register_shortcut(
        @focus.ShortcutCombo::primary(@focus.KeyCode::char("k")),
        _ => hits.push("cmd_k_cmd_only"),
        target=@focus.ShortcutScope::Global,
        phase=@focus.ShortcutPhase::AfterBubble,
        editor_filter=@focus.EditorShortcutFilter::AllowPrimaryCommandOnly,
        scope~,
      ),
    )

    // 1. Specificity: inner_leaf -> inner_panel wins over outer_panel & Global.
    assert_true(fm.focus(inner_leaf))
    ignore(fm.dispatch_key(@focus.KeyEvent::down(@focus.KeyCode::Escape)))
    assert_eq(hits, ["inner"])

    // 2. pass_through chains to outer_panel (still beats Global).
    hits.clear()
    inner_pass.val = true
    ignore(fm.dispatch_key(@focus.KeyEvent::down(@focus.KeyCode::Escape)))
    assert_eq(hits, ["inner", "outer"])
    inner_pass.val = false

    // 3. Sibling isolation: sibling_leaf hits Global, NEVER inner or outer.
    hits.clear()
    assert_true(fm.focus(sibling_leaf))
    ignore(fm.dispatch_key(@focus.KeyEvent::down(@focus.KeyCode::Escape)))
    assert_eq(hits, ["global"])

    // 4. path_len == 0 (no focus): Global AfterBubble fires.
    hits.clear()
    assert_true(fm.clear_focus())
    assert_eq(fm.focused(), None)
    let res_no_focus = fm.dispatch_key(
      @focus.KeyEvent::down(@focus.KeyCode::Escape),
    )
    assert_true(res_no_focus.handled)
    assert_eq(hits, ["global"])

    // 5. path_len == 0 with active FocusTrap(block_global_shortcuts=true):
    //    Global AfterBubble is blocked, while Trap AfterBubble fires!
    let trap_container = fm.register_node(
      parent=root,
      focusable=false,
      key="trap_container",
      scope~,
    )
    let tid = fm.push_trap(
      trap_container,
      restore_on_pop=false,
      block_global_shortcuts=true,
      scope~,
    )
    assert_eq(fm.focused(), None)
    hits.clear()
    let res_blocked = fm.dispatch_key(
      @focus.KeyEvent::down(@focus.KeyCode::Escape),
    )
    assert_false(res_blocked.handled)
    assert_eq(hits, [])

    let trap_ab = fm.register_shortcut(
      @focus.ShortcutCombo::new(@focus.KeyCode::Escape),
      _ => hits.push("trap_ab"),
      target=@focus.ShortcutScope::Trap(tid),
      phase=@focus.ShortcutPhase::AfterBubble,
      scope~,
    )
    let res_trap = fm.dispatch_key(
      @focus.KeyEvent::down(@focus.KeyCode::Escape),
    )
    assert_true(res_trap.handled)
    assert_eq(res_trap.consumed_by_shortcut, Some(trap_ab))
    assert_eq(hits, ["trap_ab"])
    assert_true(fm.pop_trap(tid))

    // 6. IME guard on AfterBubble: Escape (ignore_during_ime=true) blocked, F4 allowed.
    assert_true(fm.focus(inner_leaf))
    ime_active.val = true
    hits.clear()
    let res_ime_esc = fm.dispatch_key(
      @focus.KeyEvent::down(@focus.KeyCode::Escape),
    )
    assert_false(res_ime_esc.handled)
    let res_ime_f4 = fm.dispatch_key(
      @focus.KeyEvent::down(@focus.KeyCode::F(4)),
    )
    assert_true(res_ime_f4.handled)
    assert_eq(hits, ["f4_ime_exempt"])
    ime_active.val = false

    // 7. editor_filter=AllowPrimaryCommandOnly on AfterBubble:
    //    blocks plain 'k' while editable editor focused, allows Cmd+K;
    //    allows plain 'k' when editable_focused == false.
    editable_focused.val = true
    hits.clear()
    let res_plain_blocked = fm.dispatch_key(
      @focus.KeyEvent::down(@focus.KeyCode::char("k")),
    )
    assert_false(res_plain_blocked.handled)
    let res_cmd_ok = fm.dispatch_key(
      @focus.KeyEvent::down(
        @focus.KeyCode::char("k"),
        modifiers=@locus.KeyModifiers::new(meta=true),
      ),
    )
    assert_true(res_cmd_ok.handled)
    assert_eq(hits, ["cmd_k_cmd_only"])

    editable_focused.val = false
    hits.clear()
    let res_plain_ok = fm.dispatch_key(
      @focus.KeyEvent::down(@focus.KeyCode::char("k")),
    )
    assert_true(res_plain_ok.handled)
    assert_eq(hits, ["plain_k_cmd_only"])

    // 8. Disposing inner_panel_scope automatically unregisters subtree AfterBubble
    //    shortcut and falls focus back to outer_panel (tab_index=-1).
    let active_before = fm.diagnostics().active_shortcuts
    inner_panel_scope.dispose()
    assert_eq(fm.diagnostics().active_shortcuts, active_before - 1)
    assert_eq(fm.focused(), Some(outer_panel))
    hits.clear()
    ignore(fm.dispatch_key(@focus.KeyEvent::down(@focus.KeyCode::Escape)))
    assert_eq(hits, ["outer"])

    fm.set_input_guard_provider(
      is_editable_editor_focused=None,
      is_ime_composing=None,
    )
    scope.dispose()
    assert_true(fm.diagnostics().is_clean())
    assert_true(rt.diagnostics().is_clean())
  }

  // Part B: Windows AltGr exclusion on AfterBubble AllowPrimaryCommandOnly
  {
    let rt = @delta.Runtime::new()
    let fm = @focus.FocusManager::new(rt, platform=@focus.PlatformKind::Windows)
    fm.set_input_guard_provider(
      is_editable_editor_focused=Some(() => true),
      is_ime_composing=None,
    )
    let scope = rt.create_scope()
    let hits : Array[String] = []
    ignore(
      fm.register_shortcut(
        @focus.ShortcutCombo::new(
          @focus.KeyCode::char("e"),
          modifiers=@focus.ShortcutModifiers::new(ctrl=true, alt=true),
        ),
        _ => hits.push("altgr_e"),
        phase=@focus.ShortcutPhase::AfterBubble,
        editor_filter=@focus.EditorShortcutFilter::AllowPrimaryCommandOnly,
        scope~,
      ),
    )
    ignore(
      fm.register_shortcut(
        @focus.ShortcutCombo::primary(@focus.KeyCode::char("e")),
        _ => hits.push("ctrl_e"),
        phase=@focus.ShortcutPhase::AfterBubble,
        editor_filter=@focus.EditorShortcutFilter::AllowPrimaryCommandOnly,
        scope~,
      ),
    )

    let res_altgr = fm.dispatch_key(
      @focus.KeyEvent::down(
        @focus.KeyCode::char("e"),
        modifiers=@locus.KeyModifiers::new(ctrl=true, alt=true),
      ),
    )
    assert_false(res_altgr.handled)
    let res_ctrl = fm.dispatch_key(
      @focus.KeyEvent::down(
        @focus.KeyCode::char("e"),
        modifiers=@locus.KeyModifiers::new(ctrl=true),
      ),
    )
    assert_true(res_ctrl.handled)
    assert_eq(hits, ["ctrl_e"])

    fm.set_input_guard_provider(
      is_editable_editor_focused=None,
      is_ime_composing=None,
    )
    scope.dispose()
    assert_true(fm.diagnostics().is_clean())
    assert_true(rt.diagnostics().is_clean())
  }
}
