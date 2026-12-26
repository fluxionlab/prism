///|
test "M-02: EditorShortcutFilter, ignore_during_ime, macOS/Windows/AltGr guards, and dispose cleanup" {
  // Part A: macOS platform
  {
    let rt = @delta.Runtime::new()
    let fm = @focus.FocusManager::new(rt, platform=@focus.PlatformKind::MacOS)
    let scope = rt.create_scope()

    let editable_focused : Ref[Bool] = Ref(false)
    let ime_composing : Ref[Bool] = Ref(false)
    fm.set_input_guard_provider(
      is_editable_editor_focused=Some(() => editable_focused.val),
      is_ime_composing=Some(() => ime_composing.val),
    )

    let plain_cmd_hits : Ref[Int32] = Ref(0)
    let shift_cmd_hits : Ref[Int32] = Ref(0)
    let opt_cmd_hits : Ref[Int32] = Ref(0)
    let ctrl_cmd_hits : Ref[Int32] = Ref(0)
    let ctrl_meta_cmd_hits : Ref[Int32] = Ref(0)
    let primary_cmd_hits : Ref[Int32] = Ref(0)
    let primary_shift_hits : Ref[Int32] = Ref(0)
    let primary_opt_hits : Ref[Int32] = Ref(0)
    let allow_all_esc_hits : Ref[Int32] = Ref(0)
    let ime_exempt_f2_hits : Ref[Int32] = Ref(0)

    ignore(
      fm.register_shortcut(
        @focus.ShortcutCombo::new(@focus.KeyCode::char("k")),
        _ => plain_cmd_hits.val = plain_cmd_hits.val + 1,
        editor_filter=@focus.EditorShortcutFilter::AllowPrimaryCommandOnly,
        scope~,
      ),
    )
    ignore(
      fm.register_shortcut(
        @focus.ShortcutCombo::new(
          @focus.KeyCode::char("k"),
          modifiers=@focus.ShortcutModifiers::new(shift=true),
        ),
        _ => shift_cmd_hits.val = shift_cmd_hits.val + 1,
        editor_filter=@focus.EditorShortcutFilter::AllowPrimaryCommandOnly,
        scope~,
      ),
    )
    ignore(
      fm.register_shortcut(
        @focus.ShortcutCombo::new(
          @focus.KeyCode::char("e"),
          modifiers=@focus.ShortcutModifiers::new(alt=true),
        ),
        _ => opt_cmd_hits.val = opt_cmd_hits.val + 1,
        editor_filter=@focus.EditorShortcutFilter::AllowPrimaryCommandOnly,
        scope~,
      ),
    )
    ignore(
      fm.register_shortcut(
        @focus.ShortcutCombo::new(
          @focus.KeyCode::char("a"),
          modifiers=@focus.ShortcutModifiers::ctrl(),
        ),
        _ => ctrl_cmd_hits.val = ctrl_cmd_hits.val + 1,
        editor_filter=@focus.EditorShortcutFilter::AllowPrimaryCommandOnly,
        scope~,
      ),
    )
    ignore(
      fm.register_shortcut(
        @focus.ShortcutCombo::new(
          @focus.KeyCode::char("f"),
          modifiers=@focus.ShortcutModifiers::new(ctrl=true, meta=true),
        ),
        _ => ctrl_meta_cmd_hits.val = ctrl_meta_cmd_hits.val + 1,
        editor_filter=@focus.EditorShortcutFilter::AllowPrimaryCommandOnly,
        scope~,
      ),
    )
    ignore(
      fm.register_shortcut(
        @focus.ShortcutCombo::primary(@focus.KeyCode::char("k")),
        _ => primary_cmd_hits.val = primary_cmd_hits.val + 1,
        editor_filter=@focus.EditorShortcutFilter::AllowPrimaryCommandOnly,
        scope~,
      ),
    )
    ignore(
      fm.register_shortcut(
        @focus.ShortcutCombo::primary(@focus.KeyCode::char("p"), shift=true),
        _ => primary_shift_hits.val = primary_shift_hits.val + 1,
        editor_filter=@focus.EditorShortcutFilter::AllowPrimaryCommandOnly,
        scope~,
      ),
    )
    ignore(
      fm.register_shortcut(
        @focus.ShortcutCombo::primary(@focus.KeyCode::char("i"), alt=true),
        _ => primary_opt_hits.val = primary_opt_hits.val + 1,
        editor_filter=@focus.EditorShortcutFilter::AllowPrimaryCommandOnly,
        scope~,
      ),
    )
    ignore(
      fm.register_shortcut(
        @focus.ShortcutCombo::new(@focus.KeyCode::Escape),
        _ => allow_all_esc_hits.val = allow_all_esc_hits.val + 1,
        scope~,
      ),
    )
    ignore(
      fm.register_shortcut(
        @focus.ShortcutCombo::new(@focus.KeyCode::F(2)),
        _ => ime_exempt_f2_hits.val = ime_exempt_f2_hits.val + 1,
        ignore_during_ime=false,
        scope~,
      ),
    )

    // 1. No editable editor focused -> plain K and Option+E fire normally.
    assert_true(fm.dispatch_key(@focus.KeyEvent::down(@focus.KeyCode::char("k"))).handled)
    assert_true(
      fm.dispatch_key(
        @focus.KeyEvent::down(
          @focus.KeyCode::char("e"),
          modifiers=@locus.KeyModifiers::new(alt=true),
        ),
      ).handled,
    )
    assert_eq(plain_cmd_hits.val, 1)
    assert_eq(opt_cmd_hits.val, 1)

    // 2. Editable editor focused -> AllowPrimaryCommandOnly blocks non-primary combos,
    //    allows pure macOS Cmd (meta && !ctrl) combos, and AllowAll still fires.
    editable_focused.val = true
    assert_false(fm.dispatch_key(@focus.KeyEvent::down(@focus.KeyCode::char("k"))).handled)
    assert_false(
      fm.dispatch_key(
        @focus.KeyEvent::down(
          @focus.KeyCode::char("k"),
          modifiers=@locus.KeyModifiers::new(shift=true),
        ),
      ).handled,
    )
    assert_false(
      fm.dispatch_key(
        @focus.KeyEvent::down(
          @focus.KeyCode::char("e"),
          modifiers=@locus.KeyModifiers::new(alt=true),
        ),
      ).handled,
    )
    assert_false(
      fm.dispatch_key(
        @focus.KeyEvent::down(
          @focus.KeyCode::char("a"),
          modifiers=@locus.KeyModifiers::new(ctrl=true),
        ),
      ).handled,
    )
    assert_false(
      fm.dispatch_key(
        @focus.KeyEvent::down(
          @focus.KeyCode::char("f"),
          modifiers=@locus.KeyModifiers::new(ctrl=true, meta=true),
        ),
      ).handled,
    )
    assert_eq(plain_cmd_hits.val, 1)
    assert_eq(shift_cmd_hits.val, 0)
    assert_eq(opt_cmd_hits.val, 1)
    assert_eq(ctrl_cmd_hits.val, 0)
    assert_eq(ctrl_meta_cmd_hits.val, 0)

    assert_true(
      fm.dispatch_key(
        @focus.KeyEvent::down(
          @focus.KeyCode::char("k"),
          modifiers=@locus.KeyModifiers::new(meta=true),
        ),
      ).handled,
    )
    assert_true(
      fm.dispatch_key(
        @focus.KeyEvent::down(
          @focus.KeyCode::char("p"),
          modifiers=@locus.KeyModifiers::new(meta=true, shift=true),
        ),
      ).handled,
    )
    assert_true(
      fm.dispatch_key(
        @focus.KeyEvent::down(
          @focus.KeyCode::char("i"),
          modifiers=@locus.KeyModifiers::new(meta=true, alt=true),
        ),
      ).handled,
    )
    assert_true(fm.dispatch_key(@focus.KeyEvent::down(@focus.KeyCode::Escape)).handled)
    assert_eq(primary_cmd_hits.val, 1)
    assert_eq(primary_shift_hits.val, 1)
    assert_eq(primary_opt_hits.val, 1)
    assert_eq(allow_all_esc_hits.val, 1)

    // 3. Active IME composition suspends ignore_during_ime=true shortcuts (including Cmd+K and Escape),
    //    while ignore_during_ime=false shortcuts still fire.
    ime_composing.val = true
    assert_false(
      fm.dispatch_key(
        @focus.KeyEvent::down(
          @focus.KeyCode::char("k"),
          modifiers=@locus.KeyModifiers::new(meta=true),
        ),
      ).handled,
    )
    assert_false(fm.dispatch_key(@focus.KeyEvent::down(@focus.KeyCode::Escape)).handled)
    assert_true(fm.dispatch_key(@focus.KeyEvent::down(@focus.KeyCode::F(2))).handled)
    assert_eq(primary_cmd_hits.val, 1)
    assert_eq(allow_all_esc_hits.val, 1)
    assert_eq(ime_exempt_f2_hits.val, 1)

    // Ending IME composition restores shortcut delivery.
    ime_composing.val = false
    assert_true(
      fm.dispatch_key(
        @focus.KeyEvent::down(
          @focus.KeyCode::char("k"),
          modifiers=@locus.KeyModifiers::new(meta=true),
        ),
      ).handled,
    )
    assert_eq(primary_cmd_hits.val, 2)

    scope.dispose()
    fm.dispose()
    assert_true(fm.diagnostics().is_clean())
    assert_true(rt.diagnostics().is_clean())
  }

  // Part B: Windows platform (explicitly excludes AltGr = ctrl && alt, meta, ctrl+meta)
  {
    let rt = @delta.Runtime::new()
    let fm = @focus.FocusManager::new(rt, platform=@focus.PlatformKind::Windows)
    let scope = rt.create_scope()

    fm.set_input_guard_provider(
      is_editable_editor_focused=Some(() => true),
      is_ime_composing=Some(() => false),
    )

    let ctrl_k_hits : Ref[Int32] = Ref(0)
    let ctrl_shift_p_hits : Ref[Int32] = Ref(0)
    let altgr_cmd_hits : Ref[Int32] = Ref(0)
    let altgr_allow_all_hits : Ref[Int32] = Ref(0)
    let meta_k_hits : Ref[Int32] = Ref(0)
    let ctrl_meta_k_hits : Ref[Int32] = Ref(0)

    ignore(
      fm.register_shortcut(
        @focus.ShortcutCombo::primary(@focus.KeyCode::char("k")),
        _ => ctrl_k_hits.val = ctrl_k_hits.val + 1,
        editor_filter=@focus.EditorShortcutFilter::AllowPrimaryCommandOnly,
        scope~,
      ),
    )
    ignore(
      fm.register_shortcut(
        @focus.ShortcutCombo::primary(@focus.KeyCode::char("p"), shift=true),
        _ => ctrl_shift_p_hits.val = ctrl_shift_p_hits.val + 1,
        editor_filter=@focus.EditorShortcutFilter::AllowPrimaryCommandOnly,
        scope~,
      ),
    )
    ignore(
      fm.register_shortcut(
        @focus.ShortcutCombo::new(
          @focus.KeyCode::char("e"),
          modifiers=@focus.ShortcutModifiers::new(ctrl=true, alt=true),
        ),
        _ => altgr_cmd_hits.val = altgr_cmd_hits.val + 1,
        editor_filter=@focus.EditorShortcutFilter::AllowPrimaryCommandOnly,
        scope~,
      ),
    )
    ignore(
      fm.register_shortcut(
        @focus.ShortcutCombo::new(
          @focus.KeyCode::char("m"),
          modifiers=@focus.ShortcutModifiers::new(ctrl=true, alt=true),
        ),
        _ => altgr_allow_all_hits.val = altgr_allow_all_hits.val + 1,
        editor_filter=@focus.EditorShortcutFilter::AllowAll,
        scope~,
      ),
    )
    ignore(
      fm.register_shortcut(
        @focus.ShortcutCombo::new(
          @focus.KeyCode::char("k"),
          modifiers=@focus.ShortcutModifiers::meta(),
        ),
        _ => meta_k_hits.val = meta_k_hits.val + 1,
        editor_filter=@focus.EditorShortcutFilter::AllowPrimaryCommandOnly,
        scope~,
      ),
    )
    ignore(
      fm.register_shortcut(
        @focus.ShortcutCombo::new(
          @focus.KeyCode::char("k"),
          modifiers=@focus.ShortcutModifiers::new(ctrl=true, meta=true),
        ),
        _ => ctrl_meta_k_hits.val = ctrl_meta_k_hits.val + 1,
        editor_filter=@focus.EditorShortcutFilter::AllowPrimaryCommandOnly,
        scope~,
      ),
    )

    assert_true(
      fm.dispatch_key(
        @focus.KeyEvent::down(
          @focus.KeyCode::char("k"),
          modifiers=@locus.KeyModifiers::new(ctrl=true),
        ),
      ).handled,
    )
    assert_true(
      fm.dispatch_key(
        @focus.KeyEvent::down(
          @focus.KeyCode::char("p"),
          modifiers=@locus.KeyModifiers::new(ctrl=true, shift=true),
        ),
      ).handled,
    )
    // AltGr (ctrl && alt) MUST be blocked for AllowPrimaryCommandOnly, allowed for AllowAll.
    assert_false(
      fm.dispatch_key(
        @focus.KeyEvent::down(
          @focus.KeyCode::char("e"),
          modifiers=@locus.KeyModifiers::new(ctrl=true, alt=true),
        ),
      ).handled,
    )
    assert_true(
      fm.dispatch_key(
        @focus.KeyEvent::down(
          @focus.KeyCode::char("m"),
          modifiers=@locus.KeyModifiers::new(ctrl=true, alt=true),
        ),
      ).handled,
    )
    assert_false(
      fm.dispatch_key(
        @focus.KeyEvent::down(
          @focus.KeyCode::char("k"),
          modifiers=@locus.KeyModifiers::new(meta=true),
        ),
      ).handled,
    )
    assert_false(
      fm.dispatch_key(
        @focus.KeyEvent::down(
          @focus.KeyCode::char("k"),
          modifiers=@locus.KeyModifiers::new(ctrl=true, meta=true),
        ),
      ).handled,
    )
    assert_eq(ctrl_k_hits.val, 1)
    assert_eq(ctrl_shift_p_hits.val, 1)
    assert_eq(altgr_cmd_hits.val, 0)
    assert_eq(altgr_allow_all_hits.val, 1)
    assert_eq(meta_k_hits.val, 0)
    assert_eq(ctrl_meta_k_hits.val, 0)

    scope.dispose()
    fm.dispose()
    assert_true(fm.diagnostics().is_clean())
    assert_true(rt.diagnostics().is_clean())
  }
}

///|
test "M-02: deterministic batch-end & deferred focus fallback priority, same-batch focus+remove, and rt cleanliness" {
  let rt = @delta.Runtime::new()
  let fm = @focus.FocusManager::new(rt)
  let scope = rt.create_scope()

  let panel = fm.register_node(focusable=true, key="panel", scope~)
  let slot_root = fm.register_node(
    parent=panel,
    focusable=false,
    key="slot_root",
    scope~,
  )
  let explicit_fb = fm.register_node(
    parent=panel,
    focusable=true,
    key="explicit_fb",
    scope~,
  )

  let global_events : Array[@focus.FocusChangeEvent] = []
  ignore(fm.on_focus_change(ev => global_events.push(ev), scope~))

  // 1. Explicit fallback beats slot_root descendant, roving neighbor, and ancestor.
  let item1 = fm.register_node(
    parent=slot_root,
    key="item1",
    fallback=explicit_fb,
    scope~,
  )
  let item2 = fm.register_node(parent=slot_root, key="item2", scope~)
  let rg = fm.create_roving_group(
    @focus.RovingOrientation::Vertical,
    items=[item1, item2],
    scope~,
  )
  assert_true(fm.focus(item1))
  global_events.clear()
  let mid_focused_1 : Ref[@focus.FocusId?] = Ref(Some(item1))
  fm.with_deferred_focus_fallback(slot_root~, () => {
    ignore(fm.unregister_node(item1))
    // Mid-deferred update focus is cleared; settlement waits until exit.
    mid_focused_1.val = fm.focused()
  })
  assert_eq(mid_focused_1.val, None)
  assert_eq(fm.focused(), Some(explicit_fb))
  assert_eq(global_events.length(), 1)
  assert_eq(global_events[0].previous, Some(item1))
  assert_eq(global_events[0].current, Some(explicit_fb))
  assert_eq(global_events[0].reason, @focus.FocusReason::NodeRemoved)
  ignore(fm.remove_roving_group(rg))

  // 2. Dead/disabled explicit fallback falls through to slot_root DFS first effectively focusable descendant.
  assert_true(fm.set_enabled(explicit_fb, false))
  let item3 = fm.register_node(
    parent=slot_root,
    key="item3",
    fallback=explicit_fb,
    scope~,
  )
  assert_true(fm.focus(item3))
  let mid_focused_2 : Ref[@focus.FocusId?] = Ref(Some(item3))
  fm.with_deferred_focus_fallback(slot_root~, () => {
    ignore(fm.unregister_node(item3))
    ignore(fm.unregister_node(item2))
    let disabled_child = fm.register_node(
      parent=slot_root,
      enabled=false,
      key="disabled_child",
      scope~,
    )
    let wrapper = fm.register_node(
      parent=slot_root,
      focusable=false,
      key="wrapper",
      scope~,
    )
    let first_live = fm.register_node(
      parent=wrapper,
      key="first_live",
      scope~,
    )
    let second_live = fm.register_node(
      parent=wrapper,
      key="second_live",
      scope~,
    )
    ignore(disabled_child)
    ignore(second_live)
    mid_focused_2.val = fm.focused()
    ignore(first_live)
  })
  assert_eq(mid_focused_2.val, None)
  let first_live_id = fm.find_by_key("first_live").unwrap()
  assert_eq(fm.focused(), Some(first_live_id))

  // 3. Empty slot_root falls through to nearest surviving focusable ancestor (`panel`).
  let wrapper_id = fm.find_by_key("wrapper").unwrap()
  fm.with_deferred_focus_fallback(slot_root~, () => {
    ignore(fm.unregister_node(wrapper_id))
    let dis_id = fm.find_by_key("disabled_child").unwrap()
    ignore(fm.unregister_node(dis_id))
  })
  assert_eq(fm.focused(), Some(panel))
  assert_true(fm.set_enabled(explicit_fb, true))

  // 4. Direct rt.batch: same-batch focus-then-unregister settles at batch exit,
  //    and rt.diagnostics() has zero leaked manual signals/effects.
  let batch_node = fm.register_node(
    parent=panel,
    key="batch_node",
    fallback=explicit_fb,
    scope~,
  )
  let base_signals = rt.diagnostics().active_custom_signals
  let base_effects = rt.diagnostics().active_effects
  rt.batch(() => {
    assert_true(fm.focus(batch_node))
    assert_true(fm.unregister_node(batch_node))
    assert_eq(fm.focused(), None)
  })
  assert_eq(fm.focused(), Some(explicit_fb))
  assert_eq(rt.diagnostics().active_custom_signals, base_signals)
  assert_eq(rt.diagnostics().active_effects, base_effects)

  // 5. Direct rt.batch: unregister-then-focus preserves new focus with Blur-before-Focus ordering.
  let n_old = fm.register_node(
    parent=panel,
    key="n_old",
    fallback=explicit_fb,
    scope~,
  )
  let n_new = fm.register_node(parent=panel, key="n_new", scope~)
  let order_log : Array[String] = []
  ignore(
    fm.on_node_focus(
      n_old,
      k => order_log.push(if k == @focus.FocusChangeKind::Blur { "old:blur" } else { "old:focus" }),
      scope~,
    ),
  )
  ignore(
    fm.on_node_focus(
      n_new,
      k => order_log.push(if k == @focus.FocusChangeKind::Blur { "new:blur" } else { "new:focus" }),
      scope~,
    ),
  )
  assert_true(fm.focus(n_old))
  order_log.clear()
  global_events.clear()
  rt.batch(() => {
    assert_true(fm.unregister_node(n_old))
    assert_true(fm.focus(n_new))
  })
  assert_eq(fm.focused(), Some(n_new))
  assert_eq(order_log, ["old:blur", "new:focus"])
  assert_eq(global_events.length(), 1)
  assert_eq(global_events[0].previous, Some(n_old))
  assert_eq(global_events[0].current, Some(n_new))
  assert_eq(global_events[0].reason, @focus.FocusReason::Programmatic)
  assert_eq(rt.diagnostics().active_custom_signals, base_signals)
  assert_eq(rt.diagnostics().active_effects, base_effects)

  // 6. Direct rt.batch: unregister-then-clear_focus respects explicit clear_focus().
  rt.batch(() => {
    assert_true(fm.unregister_node(n_new))
    assert_true(fm.clear_focus())
  })
  assert_eq(fm.focused(), None)
  assert_eq(rt.diagnostics().active_custom_signals, base_signals)
  assert_eq(rt.diagnostics().active_effects, base_effects)

  // 7. Synchronous standalone unregister_node (not in batch): explicit fallback -> ancestor -> None.
  let sync_child = fm.register_node(
    parent=panel,
    key="sync_child",
    fallback=explicit_fb,
    scope~,
  )
  assert_true(fm.focus(sync_child))
  assert_true(fm.unregister_node(sync_child))
  assert_eq(fm.focused(), Some(explicit_fb))

  let sync_child2 = fm.register_node(parent=panel, key="sync_child2", scope~)
  assert_true(fm.focus(sync_child2))
  assert_true(fm.unregister_node(sync_child2))
  assert_eq(fm.focused(), Some(panel))

  // 8. FocusTrap domain isolation: explicit fallback outside active trap is skipped
  //    in favor of an in-domain ancestor/descendant candidate.
  let trap_container = fm.register_node(
    focusable=true,
    key="trap_container",
    scope~,
  )
  let trap_child = fm.register_node(
    parent=trap_container,
    key="trap_child",
    fallback=explicit_fb,
    scope~,
  )
  let tid = fm.push_trap(trap_container, initial_focus=trap_child, scope~)
  assert_eq(fm.focused(), Some(trap_child))
  rt.batch(() => {
    assert_true(fm.unregister_node(trap_child))
  })
  // `explicit_fb` is outside the active trap domain -> falls back to `trap_container`.
  assert_eq(fm.focused(), Some(trap_container))
  assert_true(fm.pop_trap(tid))

  // 9. Dispose mid-batch while batch flush signal/effect is armed leaves rt strictly clean.
  let mid_node = fm.register_node(parent=panel, key="mid_node", scope~)
  assert_true(fm.focus(mid_node))
  rt.batch(() => {
    assert_true(fm.unregister_node(mid_node))
    scope.dispose()
    fm.dispose()
  })
  assert_true(fm.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}
