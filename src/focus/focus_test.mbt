///|
priv struct ListRow {
  id : String
  label : String
  enabled : Bool
}

///|
fn row(id : String, label : String, enabled? : Bool = true) -> ListRow {
  { id, label, enabled }
}

///|
test "R1: handle encoding, ABA generational safety, and explicit OwnerScope cleanup" {
  let rt = @delta.Runtime::new()
  let fm = @focus.FocusManager::new(rt)

  // Invalid/none handle sentinels & u64 roundtrip.
  assert_true(@focus.FocusId::none().is_none())
  assert_false(@focus.FocusId::none().is_valid())
  assert_eq(@focus.FocusId::none().to_u64(), 0UL)
  assert_eq(@focus.FocusId::from_u64(0UL), @focus.FocusId::none())

  let scope = rt.create_scope()
  let scene_id = @locus.SceneNodeId::from_u64((1UL << 32) | 42UL)
  let n1 = fm.register_node(key="first", scene_node=scene_id, scope~)
  assert_true(n1.is_valid())
  assert_eq(@focus.FocusId::from_u64(n1.to_u64()), n1)
  assert_eq(fm.find_by_key("first"), Some(n1))
  assert_eq(fm.find_by_scene_node(scene_id), Some(n1))
  assert_true(fm.focus(n1))
  assert_eq(fm.focused(), Some(n1))

  // Unregister n1 and allocate n2 in the recycled slot -> ABA protection.
  assert_true(fm.unregister_node(n1))
  assert_false(fm.unregister_node(n1))
  assert_eq(fm.focused(), None)
  let n2 = fm.register_node(key="second", scope~)
  assert_eq(n2.index(), n1.index())
  assert_true(n2.gen() != n1.gen())
  assert_true(n1 != n2)
  assert_false(fm.is_alive(n1))
  assert_true(fm.is_alive(n2))
  // Stale handle operations must NOT affect n2.
  assert_false(fm.focus(n1))
  assert_false(fm.set_enabled(n1, false))
  assert_false(fm.unregister_node(n1))
  assert_true(fm.register_node(parent=n1, scope~).is_none())
  assert_true(fm.push_trap(n1, scope~).is_none())
  assert_true(fm.on_key(n1, _ => (), scope~).is_none())
  assert_true(
    fm.register_shortcut(
      @focus.ShortcutCombo::new(@focus.KeyCode::Escape),
      _ => (),
      target=@focus.ShortcutScope::Node(n1),
      scope~,
    ).is_none(),
  )
  assert_true(fm.is_alive(n2))
  assert_true(fm.focus(n2))

  // Scope disposal cleans everything without needing fm.dispose().
  scope.dispose()
  assert_false(fm.is_alive(n2))
  assert_true(fm.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
  fm.dispose()
  assert_true(fm.diagnostics().is_clean())
}

///|
test "R1: rejects dead, foreign, and DISPOSING parent OwnerScope with zero allocations" {
  let rt = @delta.Runtime::new()
  let foreign_rt = @delta.Runtime::new()
  let fm = @focus.FocusManager::new(rt)

  // Live anchor node in an outer scope so container/target arguments are valid.
  let anchor_scope = rt.create_scope()
  let anchor = fm.register_node(scope=anchor_scope)
  let list = anchor_scope.with_scope(() => @delta.rx_list(rt, ["a", "b"]))

  // 1. Foreign runtime scope rejected with zero scope allocation.
  let foreign_scope = foreign_rt.create_scope()
  let created_before_foreign = rt.diagnostics().created_scopes
  assert_true(fm.register_node(scope=foreign_scope).is_none())
  assert_true(fm.push_trap(anchor, scope=foreign_scope).is_none())
  assert_true(
    fm.create_roving_group(
      @focus.RovingOrientation::Horizontal,
      scope=foreign_scope,
    ).is_none(),
  )
  assert_true(fm.on_focus_change(_ => (), scope=foreign_scope).is_none())
  assert_true(fm.on_node_focus(anchor, _ => (), scope=foreign_scope).is_none())
  assert_true(fm.on_key(anchor, _ => (), scope=foreign_scope).is_none())
  assert_true(
    fm.register_shortcut(
      @focus.ShortcutCombo::new(@focus.KeyCode::Escape),
      _ => (),
      scope=foreign_scope,
    ).is_none(),
  )
  assert_false(
    fm.bind_list(list, x => x, parent=anchor, scope=foreign_scope).is_valid(),
  )
  assert_eq(rt.diagnostics().created_scopes, created_before_foreign)
  foreign_scope.dispose()

  // 2. Parent DISPOSING sibling callback rejected with zero scope allocation.
  let parent = rt.create_scope()
  let owner = parent.with_scope(() => rt.create_scope())
  let sibling = parent.with_scope(() => rt.create_scope())
  let accepted : Array[Bool] = []
  sibling.on_cleanup(() => {
    accepted.push(fm.register_node(scope=owner).is_valid())
    accepted.push(fm.push_trap(anchor, scope=owner).is_valid())
    accepted.push(
      fm.create_roving_group(
        @focus.RovingOrientation::Vertical,
        scope=owner,
      ).is_valid(),
    )
    accepted.push(fm.on_focus_change(_ => (), scope=owner).is_valid())
    accepted.push(fm.on_node_focus(anchor, _ => (), scope=owner).is_valid())
    accepted.push(fm.on_key(anchor, _ => (), scope=owner).is_valid())
    accepted.push(
      fm.register_shortcut(
        @focus.ShortcutCombo::new(@focus.KeyCode::Enter),
        _ => (),
        scope=owner,
      ).is_valid(),
    )
    accepted.push(
      fm.bind_list(list, x => x, parent=anchor, scope=owner).is_valid(),
    )
  })
  let created_before_dispose = rt.diagnostics().created_scopes
  parent.dispose()
  assert_eq(accepted, [
    false, false, false, false, false, false, false, false,
  ])
  assert_eq(rt.diagnostics().created_scopes, created_before_dispose)
  assert_eq(list.patch_channel().subscriber_count(), 0)

  // 3. Already-disposed owner rejected with zero allocation.
  assert_true(fm.register_node(scope=owner).is_none())
  assert_eq(rt.diagnostics().created_scopes, created_before_dispose)

  anchor_scope.dispose()
  assert_true(fm.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
  assert_true(foreign_rt.diagnostics().is_clean())
}

///|
test "R2: FocusRing deterministic tab_index + DFS order, pruning, and Tab/Shift+Tab cycle" {
  let rt = @delta.Runtime::new()
  let fm = @focus.FocusManager::new(rt)
  let scope = rt.create_scope()

  // Tree:
  // - a (tab=0)
  // - group_disabled (enabled=false) -> child_in_disabled (tab=1) [pruned]
  // - group_hidden (visible=false) -> child_in_hidden (tab=0) [pruned]
  // - panel (focusable=false)
  //     - b (tab=2)
  //     - c (tab=-1, programmatic only)
  //     - d (tab=1)
  //     - e (tab=2)
  // - f (tab=0)
  let a = fm.register_node(key="a", scope~)
  let group_disabled = fm.register_node(
    focusable=false,
    enabled=false,
    scope~,
  )
  let child_in_disabled = fm.register_node(
    parent=group_disabled,
    tab_index=1,
    scope~,
  )
  let group_hidden = fm.register_node(focusable=false, visible=false, scope~)
  let child_in_hidden = fm.register_node(parent=group_hidden, scope~)
  let panel = fm.register_node(focusable=false, scope~)
  let b = fm.register_node(parent=panel, tab_index=2, key="b", scope~)
  let c = fm.register_node(parent=panel, tab_index=-1, key="c", scope~)
  let d = fm.register_node(parent=panel, tab_index=1, key="d", scope~)
  let e = fm.register_node(parent=panel, tab_index=2, key="e", scope~)
  let f = fm.register_node(key="f", scope~)

  // Positive tab_index ascending (tie by DFS), then tab_index == 0 by DFS.
  assert_eq(fm.focus_ring(), [d, b, e, a, f])

  // Cannot focus nodes under disabled or hidden ancestors.
  assert_false(fm.focus(child_in_disabled))
  assert_false(fm.focus(child_in_hidden))
  assert_false(fm.focus(panel))

  // Tab from None -> first in ring (d), cycles cleanly through [d, b, e, a, f].
  let tab = @focus.KeyEvent::down(@focus.KeyCode::Tab)
  let shift_tab = @focus.KeyEvent::down(
    @focus.KeyCode::Tab,
    modifiers=@locus.KeyModifiers::new(shift=true),
  )
  let visited : Array[@focus.FocusId?] = []
  for _i = 0; _i < 6; _i = _i + 1 {
    let res = fm.dispatch_key(tab)
    assert_true(res.handled && res.navigation_applied)
    visited.push(res.focused_after)
  }
  assert_eq(visited, [Some(d), Some(b), Some(e), Some(a), Some(f), Some(d)])

  // Shift+Tab wraps backward from d -> f -> a.
  assert_eq(fm.dispatch_key(shift_tab).focused_after, Some(f))
  assert_eq(fm.dispatch_key(shift_tab).focused_after, Some(a))

  // Programmatic focus on tab_index = -1 node (c) works, and Tab advances to
  // next DFS ring item (d).
  assert_true(fm.focus(c))
  assert_eq(fm.focused(), Some(c))
  assert_eq(fm.dispatch_key(tab).focused_after, Some(d))

  // Disabling ancestor of focused node clears focus immediately.
  assert_true(fm.set_enabled(panel, false))
  assert_eq(fm.focused(), None)
  assert_eq(fm.focus_ring(), [a, f])

  scope.dispose()
  assert_true(fm.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "R2: nested FocusTrap stack, restore on pop, destroyed trigger fallback, and non-top removal" {
  let rt = @delta.Runtime::new()
  let fm = @focus.FocusManager::new(rt)
  let root_scope = rt.create_scope()

  // Background layout:
  // header, panel([btn0, trigger1, btn2]), footer
  let header = fm.register_node(key="header", scope=root_scope)
  let panel_scope = root_scope.with_scope(() => rt.create_scope())
  let panel = fm.register_node(focusable=false, scope=panel_scope)
  let btn0 = fm.register_node(parent=panel, key="btn0", scope=panel_scope)
  let trigger1_scope = panel_scope.with_scope(() => rt.create_scope())
  let trigger1 = fm.register_node(
    parent=panel,
    key="trigger1",
    scope=trigger1_scope,
  )
  let btn2_scope = panel_scope.with_scope(() => rt.create_scope())
  ignore(fm.register_node(parent=panel, key="btn2", scope=btn2_scope))
  let footer = fm.register_node(key="footer", scope=root_scope)

  // Modal 1 & nested Popup 2.
  let modal1_scope = root_scope.with_scope(() => rt.create_scope())
  let modal1 = fm.register_node(focusable=false, scope=modal1_scope)
  let m1_a = fm.register_node(parent=modal1, key="m1_a", scope=modal1_scope)
  let trigger2_scope = modal1_scope.with_scope(() => rt.create_scope())
  let trigger2 = fm.register_node(
    parent=modal1,
    key="trigger2",
    scope=trigger2_scope,
  )
  let m1_c = fm.register_node(parent=modal1, key="m1_c", scope=modal1_scope)

  let popup2_scope = root_scope.with_scope(() => rt.create_scope())
  let popup2 = fm.register_node(focusable=false, scope=popup2_scope)
  let p2_a = fm.register_node(parent=popup2, key="p2_a", scope=popup2_scope)
  let p2_b = fm.register_node(parent=popup2, key="p2_b", scope=popup2_scope)

  // Start focused on trigger1 -> push trap1 -> focuses m1_a.
  assert_true(fm.focus(trigger1))
  let t1 = fm.push_trap(modal1, scope=modal1_scope)
  assert_true(t1.is_valid())
  assert_eq(fm.trap_depth(), 1)
  assert_eq(fm.focused(), Some(m1_a))
  // Background nodes cannot be focused while trap1 is active.
  assert_false(fm.focus(header))
  assert_false(fm.focus(trigger1))

  // Move to trigger2 and push nested trap2 with explicit initial_focus=p2_b.
  assert_true(fm.focus(trigger2))
  let t2 = fm.push_trap(popup2, initial_focus=p2_b, scope=popup2_scope)
  assert_true(t2.is_valid())
  assert_eq(fm.active_trap(), Some(t2))
  assert_eq(fm.trap_depth(), 2)
  assert_eq(fm.focused(), Some(p2_b))
  assert_false(fm.focus(m1_a))
  // Tab stays trapped strictly inside popup2.
  let tab = @focus.KeyEvent::down(@focus.KeyCode::Tab)
  assert_eq(fm.dispatch_key(tab).focused_after, Some(p2_a))
  assert_eq(fm.dispatch_key(tab).focused_after, Some(p2_b))

  // Destroy trigger2 BEFORE closing popup2 -> popping t2 must fall back to
  // trigger2's remaining sibling successor (m1_c) inside modal1.
  trigger2_scope.dispose()
  popup2_scope.dispose()
  assert_eq(fm.trap_depth(), 1)
  assert_eq(fm.focused(), Some(m1_c))

  // Destroy trigger1 AND its successor btn2 BEFORE closing modal1 -> popping t1
  // must fall back to predecessor btn0 inside panel.
  trigger1_scope.dispose()
  btn2_scope.dispose()
  modal1_scope.dispose()
  assert_eq(fm.trap_depth(), 0)
  assert_eq(fm.focused(), Some(btn0))

  // Test ancestor-level fallback: focus btn0, push trap3, destroy entire panel
  // -> popping trap3 must fall back to panel's sibling successor (footer).
  let modal3_scope = root_scope.with_scope(() => rt.create_scope())
  let modal3 = fm.register_node(focusable=false, scope=modal3_scope)
  let m3_a = fm.register_node(parent=modal3, scope=modal3_scope)
  ignore(fm.push_trap(modal3, scope=modal3_scope))
  assert_eq(fm.focused(), Some(m3_a))
  panel_scope.dispose()
  modal3_scope.dispose()
  assert_eq(fm.focused(), Some(footer))

  // Test out-of-order non-top trap removal:
  // focus header -> push outer trapA -> push inner trapB -> destroy trapA while
  // trapB stays active -> closing trapB restores header via inherited snapshot!
  assert_true(fm.focus(header))
  let scope_a = root_scope.with_scope(() => rt.create_scope())
  let box_a = fm.register_node(focusable=false, scope=scope_a)
  let a1 = fm.register_node(parent=box_a, scope=scope_a)
  let ta = fm.push_trap(box_a, scope=scope_a)
  assert_eq(fm.focused(), Some(a1))

  let scope_b = root_scope.with_scope(() => rt.create_scope())
  let box_b = fm.register_node(focusable=false, scope=scope_b)
  let b1 = fm.register_node(parent=box_b, scope=scope_b)
  let tb = fm.push_trap(box_b, scope=scope_b)
  assert_eq(fm.focused(), Some(b1))
  assert_eq(fm.trap_depth(), 2)

  // Dispose outer trapA while inner trapB is on top.
  scope_a.dispose()
  assert_false(fm.is_trap_alive(ta))
  assert_true(fm.is_trap_alive(tb))
  assert_eq(fm.trap_depth(), 1)
  assert_eq(fm.focused(), Some(b1))

  // Now dispose inner trapB -> restores header (inherited from trapA).
  scope_b.dispose()
  assert_eq(fm.trap_depth(), 0)
  assert_eq(fm.focused(), Some(header))

  root_scope.dispose()
  assert_true(fm.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "R2: RovingGroup Horizontal, Vertical, Grid(columns), wrap/clamp, Home/End, single-Tab, and active unload" {
  let rt = @delta.Runtime::new()
  let fm = @focus.FocusManager::new(rt)
  let scope = rt.create_scope()

  let before = fm.register_node(key="before", scope~)
  let toolbar = fm.register_node(focusable=false, scope~)
  let h0 = fm.register_node(parent=toolbar, key="h0", scope~)
  let h1_scope = scope.with_scope(() => rt.create_scope())
  let h1 = fm.register_node(parent=toolbar, key="h1", scope=h1_scope)
  let h2 = fm.register_node(parent=toolbar, key="h2", scope~)
  let after = fm.register_node(key="after", scope~)

  let hg = fm.create_roving_group(
    @focus.RovingOrientation::Horizontal,
    wrap=true,
    items=[h0, h1, h2],
    scope~,
  )
  assert_true(hg.is_valid())
  assert_eq(fm.roving_active_item(hg), Some(h0))

  // Single-Tab entry and exit through toolbar: FocusRing has [before, h0, after].
  assert_eq(fm.focus_ring(), [before, h0, after])
  let tab = @focus.KeyEvent::down(@focus.KeyCode::Tab)
  assert_eq(fm.dispatch_key(tab).focused_after, Some(before))
  assert_eq(fm.dispatch_key(tab).focused_after, Some(h0))

  // ArrowRight wraps h0 -> h1 -> h2 -> h0; vertical arrows are ignored.
  let right = @focus.KeyEvent::down(@focus.KeyCode::ArrowRight)
  let left = @focus.KeyEvent::down(@focus.KeyCode::ArrowLeft)
  let down = @focus.KeyEvent::down(@focus.KeyCode::ArrowDown)
  let up = @focus.KeyEvent::down(@focus.KeyCode::ArrowUp)
  let home = @focus.KeyEvent::down(@focus.KeyCode::Home)
  let end = @focus.KeyEvent::down(@focus.KeyCode::End)

  assert_false(fm.dispatch_key(down).handled)
  assert_eq(fm.dispatch_key(right).focused_after, Some(h1))
  assert_eq(fm.roving_active_item(hg), Some(h1))
  // Active item moved to h1, so Tab exits toolbar directly to `after`.
  assert_eq(fm.focus_ring(), [before, h1, after])
  assert_eq(fm.dispatch_key(end).focused_after, Some(h2))
  assert_eq(fm.dispatch_key(right).focused_after, Some(h0))
  assert_eq(fm.dispatch_key(left).focused_after, Some(h2))
  assert_eq(fm.dispatch_key(home).focused_after, Some(h0))

  // Unloading the active focused item (h1) migrates roving active + focus to neighbor (h2).
  assert_true(fm.focus(h1))
  h1_scope.dispose()
  assert_eq(fm.roving_active_item(hg), Some(h2))
  assert_eq(fm.focused(), Some(h2))

  // Tab exits toolbar in one step to `after`.
  assert_eq(fm.dispatch_key(tab).focused_after, Some(after))

  // Vertical clamped roving group (wrap=false) skipping disabled item.
  let v0 = fm.register_node(scope~)
  let v1 = fm.register_node(enabled=false, scope~)
  let v2 = fm.register_node(scope~)
  let vg = fm.create_roving_group(
    @focus.RovingOrientation::Vertical,
    wrap=false,
    items=[v0, v1, v2],
    scope~,
  )
  assert_true(fm.focus(v0))
  assert_false(fm.dispatch_key(up).navigation_applied)
  assert_eq(fm.focused(), Some(v0))
  // Down skips disabled v1 -> lands on v2.
  assert_eq(fm.dispatch_key(down).focused_after, Some(v2))
  // Clamped at v2.
  assert_false(fm.dispatch_key(down).navigation_applied)
  assert_eq(fm.focused(), Some(v2))
  assert_eq(fm.roving_active_item(vg), Some(v2))

  // Grid(columns=3) with 5 items (incomplete last row) and wrap=true.
  let g : Array[@focus.FocusId] = []
  for _i = 0; _i < 5; _i = _i + 1 {
    g.push(fm.register_node(scope~))
  }
  ignore(
    fm.create_roving_group(
      @focus.RovingOrientation::Grid(columns=3),
      wrap=true,
      items=g,
      scope~,
    ),
  )
  assert_true(fm.focus(g[1]))
  assert_eq(fm.dispatch_key(down).focused_after, Some(g[4]))
  assert_eq(fm.dispatch_key(down).focused_after, Some(g[1]))
  assert_eq(fm.dispatch_key(up).focused_after, Some(g[4]))
  assert_eq(fm.dispatch_key(right).focused_after, Some(g[0]))
  // Col 2 has only g[2] -> vertical wrap stays on g[2] without panicking.
  assert_true(fm.focus(g[2]))
  assert_eq(fm.dispatch_key(down).focused_after, Some(g[2]))
  assert_eq(fm.dispatch_key(up).focused_after, Some(g[2]))

  scope.dispose()
  assert_true(fm.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "R3: platform Primary (MacOS Cmd vs Windows Ctrl), priority/specificity, trap isolation, and bubbling" {
  let rt = @delta.Runtime::new()
  let fm = @focus.FocusManager::new(rt, platform=@focus.PlatformKind::MacOS)
  let scope = rt.create_scope()

  let bg_parent = fm.register_node(focusable=false, scope~)
  let bg_leaf = fm.register_node(parent=bg_parent, scope~)
  let modal = fm.register_node(focusable=false, scope~)
  let modal_leaf = fm.register_node(parent=modal, scope~)

  let log : Array[String] = []

  // Primary+S shortcut on Global; explicit Ctrl+S on bg_leaf.
  let primary_s = @focus.ShortcutCombo::primary(@focus.KeyCode::char("S"))
  let explicit_ctrl_s = @focus.ShortcutCombo::new(
    @focus.KeyCode::char("s"),
    modifiers=@focus.ShortcutModifiers::ctrl(),
  )
  let global_s_id = fm.register_shortcut(
    primary_s,
    _ => log.push("global:primary+s"),
    target=@focus.ShortcutScope::Global,
    priority=0,
    scope~,
  )
  ignore(
    fm.register_shortcut(
      explicit_ctrl_s,
      _ => log.push("bg:ctrl+s"),
      target=@focus.ShortcutScope::Node(bg_leaf),
      priority=0,
      scope~,
    ),
  )

  assert_true(fm.focus(bg_leaf))

  let cmd_s = @focus.KeyEvent::down(
    @focus.KeyCode::Char("S"),
    modifiers=@locus.KeyModifiers::new(meta=true),
  )
  let ctrl_s = @focus.KeyEvent::down(
    @focus.KeyCode::char("s"),
    modifiers=@locus.KeyModifiers::new(ctrl=true),
  )

  // On MacOS: Cmd+S hits Primary; Ctrl+S hits explicit Ctrl shortcut, NOT Primary.
  let r_mac_cmd = fm.dispatch_key(cmd_s)
  assert_true(r_mac_cmd.handled)
  assert_eq(r_mac_cmd.consumed_by_shortcut, Some(global_s_id))
  let r_mac_ctrl = fm.dispatch_key(ctrl_s)
  assert_true(r_mac_ctrl.handled)
  assert_eq(log, ["global:primary+s", "bg:ctrl+s"])

  // Switch platform to Windows: Ctrl+S now matches Primary AND explicit Ctrl
  // (bg_leaf Node specificity > Global at equal priority), while Meta+S matches neither.
  log.clear()
  fm.set_platform(@focus.PlatformKind::Windows)
  assert_false(fm.dispatch_key(cmd_s).handled)
  assert_true(fm.dispatch_key(ctrl_s).handled)
  assert_eq(log, ["bg:ctrl+s"])

  // Higher priority Global shortcut beats lower priority Node shortcut, and
  // pass_through() lets the next shortcut run.
  log.clear()
  let hi_id = fm.register_shortcut(
    explicit_ctrl_s,
    ctx => {
      log.push("global:hi:pass")
      ctx.pass_through()
    },
    target=@focus.ShortcutScope::Global,
    priority=10,
    scope~,
  )
  assert_true(hi_id.is_valid())
  assert_true(fm.dispatch_key(ctrl_s).handled)
  assert_eq(log, ["global:hi:pass", "bg:ctrl+s"])
  assert_true(fm.unregister_shortcut(hi_id))

  // Trap isolation & Global semantics (N-03):
  // Push trap on modal (block_global_shortcuts=false):
  // - bg_leaf shortcut is strictly blocked;
  // - Trap(t) beats Global at equal priority;
  // - Node(modal_leaf) beats Trap(t) at equal priority;
  // - Non-overridden Global still fires unless block_global_shortcuts=true.
  log.clear()
  fm.set_platform(@focus.PlatformKind::MacOS)
  let trap_scope = scope.with_scope(() => rt.create_scope())
  let trap = fm.push_trap(modal, scope=trap_scope)
  let esc = @focus.ShortcutCombo::new(@focus.KeyCode::Escape)
  ignore(
    fm.register_shortcut(
      esc,
      _ => log.push("global:esc"),
      target=@focus.ShortcutScope::Global,
      priority=0,
      scope=trap_scope,
    ),
  )
  ignore(
    fm.register_shortcut(
      esc,
      _ => log.push("trap:esc"),
      target=@focus.ShortcutScope::Trap(trap),
      priority=0,
      scope=trap_scope,
    ),
  )
  // Background Ctrl+S must be strictly blocked while trap is active.
  assert_false(fm.dispatch_key(ctrl_s).handled)
  // Escape resolves to Trap(trap) over Global.
  assert_true(fm.dispatch_key(@focus.KeyEvent::down(@focus.KeyCode::Escape)).handled)
  // Unshadowed Global Primary+S still works when block_global_shortcuts=false.
  assert_true(fm.dispatch_key(cmd_s).handled)
  assert_eq(log, ["trap:esc", "global:primary+s"])

  // Node inside trap beats Trap scope at equal priority.
  log.clear()
  ignore(
    fm.register_shortcut(
      esc,
      _ => log.push("modal_leaf:esc"),
      target=@focus.ShortcutScope::Node(modal_leaf),
      priority=0,
      scope=trap_scope,
    ),
  )
  assert_true(fm.dispatch_key(@focus.KeyEvent::down(@focus.KeyCode::Escape)).handled)
  assert_eq(log, ["modal_leaf:esc"])

  // Strict modal trap with block_global_shortcuts=true blocks Global too.
  log.clear()
  let strict_scope = scope.with_scope(() => rt.create_scope())
  let strict_box = fm.register_node(focusable=false, scope=strict_scope)
  ignore(fm.register_node(parent=strict_box, scope=strict_scope))
  ignore(
    fm.push_trap(
      strict_box,
      block_global_shortcuts=true,
      scope=strict_scope,
    ),
  )
  assert_false(fm.dispatch_key(cmd_s).handled)
  assert_false(fm.dispatch_key(@focus.KeyEvent::down(@focus.KeyCode::Escape)).handled)
  strict_scope.dispose()
  trap_scope.dispose()

  // Ancestor bubbling, stop_propagation, stop_immediate_propagation, prevent_default.
  assert_true(fm.focus(bg_leaf))
  log.clear()
  let l1 = fm.on_key(
    bg_leaf,
    ctx => {
      log.push("leaf:1")
      if ctx.event().key() == @focus.KeyCode::char("i") {
        ctx.stop_immediate_propagation()
      } else if ctx.event().key() == @focus.KeyCode::char("p") {
        ctx.stop_propagation()
      } else if ctx.event().key() == @focus.KeyCode::Tab {
        ctx.prevent_default()
      }
    },
    kind=@focus.KeyEventKind::Down,
    scope~,
  )
  let l2 = fm.on_key(
    bg_leaf,
    _ => log.push("leaf:2"),
    kind=@focus.KeyEventKind::Down,
    scope~,
  )
  let l3 = fm.on_key(
    bg_parent,
    _ => log.push("parent:1"),
    kind=@focus.KeyEventKind::Down,
    scope~,
  )
  assert_true(l1.is_valid() && l2.is_valid() && l3.is_valid())

  // Normal key bubbles leaf:1 -> leaf:2 -> parent:1.
  ignore(fm.dispatch_key(@focus.KeyEvent::down(@focus.KeyCode::char("x"))))
  assert_eq(log, ["leaf:1", "leaf:2", "parent:1"])

  // stop_propagation allows sibling listener leaf:2, blocks parent:1.
  log.clear()
  let res_p = fm.dispatch_key(@focus.KeyEvent::down(@focus.KeyCode::char("p")))
  assert_true(res_p.propagation_stopped)
  assert_eq(log, ["leaf:1", "leaf:2"])

  // stop_immediate_propagation blocks both leaf:2 and parent:1.
  log.clear()
  let res_i = fm.dispatch_key(@focus.KeyEvent::down(@focus.KeyCode::char("i")))
  assert_true(res_i.propagation_stopped)
  assert_eq(log, ["leaf:1"])

  // prevent_default on Tab suppresses default FocusRing advancement.
  log.clear()
  let res_tab = fm.dispatch_key(@focus.KeyEvent::down(@focus.KeyCode::Tab))
  assert_true(res_tab.default_prevented)
  assert_false(res_tab.navigation_applied)
  assert_eq(res_tab.focused_after, Some(bg_leaf))

  // KeyUp does NOT fire Down-only listeners or shortcuts.
  log.clear()
  ignore(fm.dispatch_key(@focus.KeyEvent::up(@focus.KeyCode::char("x"))))
  assert_eq(log, [])

  scope.dispose()
  assert_true(fm.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "R4: RxList FocusListBinding preserves focus identity across all 5 ListPatch kinds with zero churn" {
  let rt = @delta.Runtime::new()
  let fm = @focus.FocusManager::new(rt)
  let root_scope = rt.create_scope()
  let panel_scope = root_scope.with_scope(() => rt.create_scope())

  let outer_btn = fm.register_node(key="outer", scope=root_scope)
  let list_parent = fm.register_node(focusable=true, scope=panel_scope)
  let roving = fm.create_roving_group(
    @focus.RovingOrientation::Vertical,
    wrap=false,
    scope=panel_scope,
  )

  let rx = root_scope.with_scope(() => {
    @delta.rx_list(rt, [
      row("k1", "Alpha"),
      row("k2", "Beta"),
      row("k3", "Gamma"),
      row("k4", "Delta"),
    ])
  })

  let binding = fm.bind_list(
    rx,
    r => r.id,
    parent=list_parent,
    roving_group=roving,
    node_options=r => @focus.FocusNodeOptions::new(enabled=r.enabled, key=r.id),
    scope=panel_scope,
  )
  assert_true(binding.is_valid())
  assert_eq(binding.length(), 4)

  let n_k1 = binding.node_for_key("k1").unwrap()
  let n_k2 = binding.node_for_key("k2").unwrap()
  let n_k3 = binding.node_for_key("k3").unwrap()
  let n_k4 = binding.node_for_key("k4").unwrap()
  assert_true(fm.focus(n_k2))
  assert_eq(fm.focused(), Some(n_k2))

  // Observe focus/blur churn strictly after initial focus.
  let changes : Array[@focus.FocusChangeEvent] = []
  let k2_events : Array[@focus.FocusChangeKind] = []
  ignore(fm.on_focus_change(ev => changes.push(ev), scope=panel_scope))
  ignore(fm.on_node_focus(n_k2, kind => k2_events.push(kind), scope=panel_scope))

  // 1. Reorder (swap + sort): k2 keeps identical FocusId with ZERO blur/focus churn.
  rx.swap(0, 3)
  rx.sort_self((a, b) => a.label.lexical_compare(b.label))
  assert_eq(binding.node_for_key("k2"), Some(n_k2))
  assert_eq(fm.focused(), Some(n_k2))
  assert_eq(fm.roving_active_item(roving), Some(n_k2))
  assert_eq(changes.length(), 0)
  assert_eq(k2_events.length(), 0)
  assert_eq(binding.ordered_nodes(), [n_k1, n_k2, n_k4, n_k3])
  assert_eq(fm.children(list_parent), [n_k1, n_k2, n_k4, n_k3])

  // 2. Splice (prefix insert + prefix delete of non-focused item): zero churn.
  rx.unshift(row("k0", "Zero"))
  ignore(rx.shift())
  assert_eq(binding.node_for_key("k2"), Some(n_k2))
  assert_eq(fm.focused(), Some(n_k2))
  assert_eq(changes.length(), 0)
  assert_eq(k2_events.length(), 0)

  // 3. SetAt with same business key (in-place update): zero churn.
  rx.set(1, row("k2", "Beta Updated"))
  assert_eq(binding.node_for_key("k2"), Some(n_k2))
  assert_eq(fm.focused(), Some(n_k2))
  assert_eq(changes.length(), 0)
  assert_eq(k2_events.length(), 0)

  // 4. ReplaceAll containing surviving key "k2" at a new index: zero churn.
  rx.replace_data([
    row("k5", "Epsilon"),
    row("k4", "Delta"),
    row("k2", "Beta Final"),
  ])
  assert_eq(binding.node_for_key("k2"), Some(n_k2))
  assert_eq(binding.node_for_key("k4"), Some(n_k4))
  assert_eq(binding.node_for_key("k1"), None)
  assert_false(fm.is_alive(n_k1))
  assert_eq(fm.focused(), Some(n_k2))
  assert_eq(changes.length(), 0)
  assert_eq(k2_events.length(), 0)

  // 5. True deletion of focused key "k2" (at last index 2) -> migrates once to
  // nearest surviving predecessor "k4" with ListPatchFallback.
  ignore(rx.pop())
  assert_false(fm.is_alive(n_k2))
  assert_eq(fm.focused(), Some(n_k4))
  assert_eq(fm.roving_active_item(roving), Some(n_k4))
  assert_eq(k2_events, [@focus.FocusChangeKind::Blur])
  assert_eq(changes.length(), 1)
  assert_eq(changes[0].previous, Some(n_k2))
  assert_eq(changes[0].current, Some(n_k4))
  assert_eq(changes[0].reason, @focus.FocusReason::ListPatchFallback)

  // 6. SetAt replacing focused key "k4" (index 1) with a new key "k6" ->
  // migrates focus cleanly to "k6" at index 1.
  rx.set(1, row("k6", "Zeta"))
  let n_k6 = binding.node_for_key("k6").unwrap()
  assert_false(fm.is_alive(n_k4))
  assert_eq(fm.focused(), Some(n_k6))

  // 7. Clear removes all remaining items -> falls back to focusable list_parent.
  rx.clear()
  assert_eq(binding.length(), 0)
  assert_eq(fm.focused(), Some(list_parent))

  // 8. Local unbind (panel_scope.dispose) while outer rx lives ->
  // subscription count returns to 0 and subsequent rx mutations do nothing.
  panel_scope.dispose()
  assert_false(binding.is_alive())
  assert_eq(rx.patch_channel().subscriber_count(), 0)
  rx.push(row("k9", "AfterUnbind"))
  assert_eq(fm.diagnostics().active_nodes, 1) // only outer_btn remains
  assert_eq(fm.diagnostics().active_list_bindings, 0)
  assert_true(fm.focus(outer_btn))

  root_scope.dispose()
  assert_true(fm.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "R4: queued RxList batch with temporary remove+reinsert of focused key preserves FocusId" {
  let rt = @delta.Runtime::new()
  let fm = @focus.FocusManager::new(rt)
  let scope = rt.create_scope()
  let sched = @delta.QueueScheduler::new()

  let rx = scope.with_scope(() => {
    @delta.rx_list(rt, [row("a", "A"), row("b", "B"), row("c", "C")])
  })
  let binding = fm.bind_list(rx, r => r.id, scheduler=sched, scope~)
  let nb = binding.node_for_key("b").unwrap()
  assert_true(fm.focus(nb))

  let churn : Array[@focus.FocusChangeEvent] = []
  ignore(fm.on_focus_change(ev => churn.push(ev), scope~))

  // Within one queued batch: remove "b" then reinsert "b" at index 0.
  ignore(rx.splice(1, 1))
  rx.unshift(row("b", "B moved"))
  sched.flush()

  assert_eq(binding.node_for_key("b"), Some(nb))
  assert_eq(fm.focused(), Some(nb))
  assert_eq(churn.length(), 0)

  scope.dispose()
  assert_true(fm.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "R1/R2: detached lifecycle, reparent cycle guard, reorder_children, and ABA across all handle kinds" {
  let rt = @delta.Runtime::new()
  let fm = @focus.FocusManager::new(rt)

  // Detached registrations (no OwnerScope) + reparent cycle prevention.
  let p = fm.register_node(focusable=false)
  let c1 = fm.register_node(parent=p)
  let c2 = fm.register_node(parent=p)
  let gc = fm.register_node(parent=c1)
  assert_false(fm.reparent_node(p, new_parent=p))
  assert_false(fm.reparent_node(p, new_parent=gc))
  assert_true(fm.reparent_node(gc, new_parent=c2))
  assert_eq(fm.parent(gc), Some(c2))
  assert_true(fm.reorder_children([c2, c1], parent=p))
  assert_eq(fm.children(p), [c2, c1])

  // ABA checks on TrapId, RovingGroupId, FocusListenerId, KeyListenerId, ShortcutId.
  let t1 = fm.push_trap(p, restore_on_pop=false)
  assert_true(fm.pop_trap(t1))
  let t2 = fm.push_trap(p, restore_on_pop=false)
  assert_eq(t1.index(), t2.index())
  assert_true(t1.gen() != t2.gen())
  assert_false(fm.pop_trap(t1))
  assert_true(fm.is_trap_alive(t2))

  let g1 = fm.create_roving_group(@focus.RovingOrientation::Horizontal)
  assert_true(fm.remove_roving_group(g1))
  let g2 = fm.create_roving_group(@focus.RovingOrientation::Vertical)
  assert_eq(g1.index(), g2.index())
  assert_true(g1.gen() != g2.gen())
  assert_false(fm.remove_roving_group(g1))
  assert_true(fm.is_roving_group_alive(g2))

  let fl1 = fm.on_focus_change(_ => ())
  assert_true(fm.off_focus_listener(fl1))
  let fl2 = fm.on_focus_change(_ => ())
  assert_false(fm.off_focus_listener(fl1))
  assert_true(fl2.is_valid())

  let kl1 = fm.on_key(c1, _ => ())
  assert_true(fm.off_key(kl1))
  let kl2 = fm.on_key(c1, _ => ())
  assert_false(fm.off_key(kl1))
  assert_true(kl2.is_valid())

  let sc1 = fm.register_shortcut(
    @focus.ShortcutCombo::new(@focus.KeyCode::F(1)),
    _ => (),
  )
  assert_true(fm.unregister_shortcut(sc1))
  let sc2 = fm.register_shortcut(
    @focus.ShortcutCombo::new(@focus.KeyCode::F(2)),
    _ => (),
  )
  assert_false(fm.unregister_shortcut(sc1))
  assert_true(sc2.is_valid())

  // Detached list binding + fm.dispose() cleans everything cleanly.
  let rx = @delta.rx_list(rt, [1, 2, 3])
  let b1 = fm.bind_list(rx, x => x, parent=p)
  assert_true(b1.is_valid())
  fm.dispose()
  fm.dispose() // idempotent
  assert_false(b1.is_alive())
  assert_eq(rx.patch_channel().subscriber_count(), 0)
  rx.dispose()
  assert_true(fm.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "R2/R3: empty traps, restore_on_pop=false, multi-modifier shortcuts, KeyEvent::repeat, and roving re-enable" {
  let rt = @delta.Runtime::new()
  let fm = @focus.FocusManager::new(rt, platform=@focus.PlatformKind::MacOS)
  let scope = rt.create_scope()

  let outside = fm.register_node(scope~)
  let empty_non_focusable = fm.register_node(focusable=false, scope~)
  let empty_focusable = fm.register_node(focusable=true, scope~)

  assert_true(fm.focus(outside))
  // Empty non-focusable trap clears focus; restore_on_pop=false keeps focus None.
  let t1 = fm.push_trap(empty_non_focusable, restore_on_pop=false, scope~)
  assert_eq(fm.focused(), None)
  assert_true(fm.pop_trap(t1))
  assert_eq(fm.focused(), None)

  // Empty focusable container trap focuses container itself; popping restores outside.
  assert_true(fm.focus(outside))
  let t2 = fm.push_trap(empty_focusable, scope~)
  assert_true(t2.is_valid())
  assert_eq(fm.active_trap(), Some(t2))
  assert_eq(fm.focused(), Some(empty_focusable))
  assert_true(fm.pop_top_trap())
  assert_eq(fm.focused(), Some(outside))

  // Multi-modifier explicit shortcuts (Cmd+Ctrl+K vs Cmd+Shift+Alt+K) and Repeat.
  let hits : Array[String] = []
  let cmd_ctrl_k = @focus.ShortcutCombo::new(
    @focus.KeyCode::char("k"),
    modifiers=@focus.ShortcutModifiers::new(primary=true, ctrl=true),
  )
  let primary_shift_alt_k = @focus.ShortcutCombo::primary(
    @focus.KeyCode::char("k"),
    shift=true,
    alt=true,
  )
  ignore(
    fm.register_shortcut(cmd_ctrl_k, _ => hits.push("cmd+ctrl+k"), scope~),
  )
  ignore(
    fm.register_shortcut(
      primary_shift_alt_k,
      _ => hits.push("primary+shift+alt+k"),
      scope~,
    ),
  )
  // On macOS, Meta+Ctrl+K matches cmd_ctrl_k, Meta+K alone does not.
  assert_false(
    fm.dispatch_key(
      @focus.KeyEvent::down(
        @focus.KeyCode::char("k"),
        modifiers=@locus.KeyModifiers::new(meta=true),
      ),
    ).handled,
  )
  assert_true(
    fm.dispatch_key(
      @focus.KeyEvent::repeat(
        @focus.KeyCode::char("K"),
        modifiers=@locus.KeyModifiers::new(meta=true, ctrl=true),
      ),
    ).handled,
  )
  // Switch to Windows: Ctrl+Shift+Alt+K matches primary+shift+alt+k.
  fm.set_platform(@focus.PlatformKind::Windows)
  assert_true(
    fm.dispatch_key(
      @focus.KeyEvent::down(
        @focus.KeyCode::char("k"),
        modifiers=@locus.KeyModifiers::new(ctrl=true, shift=true, alt=true),
      ),
    ).handled,
  )
  assert_eq(hits, ["cmd+ctrl+k", "primary+shift+alt+k"])

  // Roving group where all items are disabled then one is re-enabled.
  let r0 = fm.register_node(scope~)
  let r1 = fm.register_node(scope~)
  let rg = fm.create_roving_group(
    @focus.RovingOrientation::Horizontal,
    items=[r0, r1],
    scope~,
  )
  assert_true(fm.set_enabled(r0, false))
  assert_true(fm.set_enabled(r1, false))
  assert_eq(fm.roving_active_item(rg), None)
  assert_true(fm.set_enabled(r1, true))
  assert_eq(fm.roving_active_item(rg), Some(r1))

  scope.dispose()
  assert_true(fm.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "R4: FocusListBinding preserves static siblings, middle deletion successor fallback, and non-focusable parent Clear fallback" {
  let rt = @delta.Runtime::new()
  let fm = @focus.FocusManager::new(rt)
  let scope = rt.create_scope()

  let fallback_btn = fm.register_node(key="fallback", scope~)
  let container = fm.register_node(focusable=false, scope~)
  let header = fm.register_node(parent=container, key="header", scope~)
  let footer = fm.register_node(parent=container, key="footer", scope~)

  let rx = scope.with_scope(() => {
    @delta.rx_list(rt, [row("a", "A"), row("b", "B"), row("c", "C")])
  })
  let binding = fm.bind_list(rx, r => r.id, parent=container, scope~)
  let na = binding.node_for_key("a").unwrap()
  let nb = binding.node_for_key("b").unwrap()
  let nc = binding.node_for_key("c").unwrap()
  assert_eq(binding.key_for_node(nb), Some("b"))

  // Move footer after list items to verify static siblings wrap list items.
  assert_true(fm.reorder_children([header, na, nb, nc, footer], parent=container))
  rx.reposition(2, 0) // [c, a, b]
  assert_eq(fm.children(container), [header, nc, na, nb, footer])

  // Focus middle item "a" (index 1) and delete it -> migrates to successor "b".
  assert_true(fm.focus(na))
  ignore(rx.splice(1, 1))
  assert_eq(fm.focused(), Some(nb))

  // Clear all items under non-focusable container -> falls back to first FocusRing node (fallback_btn).
  rx.clear()
  assert_eq(fm.focused(), Some(fallback_btn))
  assert_eq(fm.children(container), [header, footer])

  scope.dispose()
  assert_true(fm.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "DEF-01: active FocusTrap does not corrupt background RovingGroup active_item or tab_index across attr, RxList, and membership mutations" {
  let rt = @delta.Runtime::new()
  let fm = @focus.FocusManager::new(rt)
  let scope = rt.create_scope()

  // Background nodes + managed RovingGroup + unmanaged RovingGroup + RxList-backed RovingGroup.
  let bg_btn = fm.register_node(key="bg_btn", scope~)
  let bar = fm.register_node(focusable=false, scope~)
  let h0 = fm.register_node(parent=bar, key="h0", scope~)
  let h1 = fm.register_node(parent=bar, key="h1", scope~)
  let h2 = fm.register_node(parent=bar, key="h2", scope~)
  let hg = fm.create_roving_group(
    @focus.RovingOrientation::Horizontal,
    items=[h0, h1, h2],
    scope~,
  )
  assert_true(fm.focus(h1))
  assert_eq(fm.roving_active_item(hg), Some(h1))

  // Unmanaged RovingGroup (manage_tab_index=false).
  let u0 = fm.register_node(scope~)
  let u1 = fm.register_node(scope~)
  let ug = fm.create_roving_group(
    @focus.RovingOrientation::Horizontal,
    manage_tab_index=false,
    items=[u0, u1],
    scope~,
  )
  assert_eq(fm.roving_active_item(ug), Some(u0))

  // Background RxList-backed RovingGroup.
  let list_box = fm.register_node(focusable=false, scope~)
  let list_rg = fm.create_roving_group(
    @focus.RovingOrientation::Vertical,
    scope~,
  )
  let rx = scope.with_scope(() => {
    @delta.rx_list(rt, [row("a", "A"), row("b", "B"), row("c", "C")])
  })
  let binding = fm.bind_list(
    rx,
    r => r.id,
    parent=list_box,
    roving_group=list_rg,
    scope~,
  )
  let n_a = binding.node_for_key("a").unwrap()
  assert_eq(fm.roving_active_item(list_rg), Some(n_a))

  // Open modal FocusTrap.
  let modal_scope = scope.with_scope(() => rt.create_scope())
  let modal = fm.register_node(focusable=false, scope=modal_scope)
  let m0 = fm.register_node(parent=modal, scope=modal_scope)
  let m1 = fm.register_node(parent=modal, scope=modal_scope)
  ignore(fm.push_trap(modal, scope=modal_scope))
  assert_eq(fm.focused(), Some(m0))

  // Trigger all 4 background mutation vectors while modal trap is active:
  // (1) Modal attribute mutation
  assert_true(fm.set_enabled(m1, false))
  assert_true(fm.set_visible(m1, false))
  // (2) Background RxList mutations (push + reorder)
  rx.push(row("d", "D"))
  rx.swap(1, 2)
  // (3) Background RovingGroup add/remove + creating a new background RovingGroup
  let h3 = fm.register_node(parent=bar, key="h3", scope~)
  assert_true(fm.add_roving_item(hg, h3))
  assert_true(fm.unregister_node(h2))
  let late_bg = fm.register_node(scope~)
  let late_rg = fm.create_roving_group(
    @focus.RovingOrientation::Horizontal,
    items=[late_bg],
    scope~,
  )
  // (4) Unmanaged RovingGroup active item disabled while trap is active -> migrates to u1
  assert_true(fm.set_enabled(u0, false))

  // Close modal trap and verify every background RovingGroup survived intact.
  modal_scope.dispose()
  assert_eq(fm.focused(), Some(h1))
  assert_eq(fm.roving_active_item(hg), Some(h1))
  assert_eq(fm.roving_active_item(list_rg), Some(n_a))
  assert_eq(fm.roving_active_item(late_rg), Some(late_bg))
  assert_eq(fm.roving_active_item(ug), Some(u1))
  assert_eq(fm.focus_ring(), [bg_btn, h1, u1, n_a, late_bg])

  scope.dispose()
  assert_true(fm.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "DEF-02: 3-layer nested FocusTrap preserves full snapshot chain across arbitrary non-top removals and subtree unload" {
  let rt = @delta.Runtime::new()
  let fm = @focus.FocusManager::new(rt)
  let root_scope = rt.create_scope()

  let other_bg = fm.register_node(key="other_bg", scope=root_scope)
  let bg_btn = fm.register_node(key="bg_btn", scope=root_scope)
  let tail_bg = fm.register_node(key="tail_bg", scope=root_scope)
  ignore(other_bg)
  ignore(tail_bg)

  // Case A: 3 independent traps removed in order t1 -> t2 -> t3.
  assert_true(fm.focus(bg_btn))
  let s1 = root_scope.with_scope(() => rt.create_scope())
  let c1 = fm.register_node(focusable=false, scope=s1)
  let n1 = fm.register_node(parent=c1, scope=s1)
  ignore(fm.push_trap(c1, scope=s1))
  assert_eq(fm.focused(), Some(n1))

  let s2 = root_scope.with_scope(() => rt.create_scope())
  let c2 = fm.register_node(focusable=false, scope=s2)
  let n2 = fm.register_node(parent=c2, scope=s2)
  ignore(fm.push_trap(c2, scope=s2))
  assert_eq(fm.focused(), Some(n2))

  let s3 = root_scope.with_scope(() => rt.create_scope())
  let c3 = fm.register_node(focusable=false, scope=s3)
  let n3 = fm.register_node(parent=c3, scope=s3)
  ignore(fm.push_trap(c3, scope=s3))
  assert_eq(fm.focused(), Some(n3))

  s1.dispose()
  s2.dispose()
  assert_eq(fm.trap_depth(), 1)
  assert_eq(fm.focused(), Some(n3))
  s3.dispose()
  assert_eq(fm.trap_depth(), 0)
  assert_eq(fm.focused(), Some(bg_btn))

  // Case B: 3 independent traps removed in reverse non-top order t2 -> t1 -> t3.
  assert_true(fm.focus(bg_btn))
  let b1 = root_scope.with_scope(() => rt.create_scope())
  let bc1 = fm.register_node(focusable=false, scope=b1)
  ignore(fm.register_node(parent=bc1, scope=b1))
  ignore(fm.push_trap(bc1, scope=b1))

  let b2 = root_scope.with_scope(() => rt.create_scope())
  let bc2 = fm.register_node(focusable=false, scope=b2)
  ignore(fm.register_node(parent=bc2, scope=b2))
  ignore(fm.push_trap(bc2, scope=b2))

  let b3 = root_scope.with_scope(() => rt.create_scope())
  let bc3 = fm.register_node(focusable=false, scope=b3)
  let bn3 = fm.register_node(parent=bc3, scope=b3)
  ignore(fm.push_trap(bc3, scope=b3))

  b2.dispose()
  b1.dispose()
  assert_eq(fm.focused(), Some(bn3))
  b3.dispose()
  assert_eq(fm.focused(), Some(bg_btn))

  // Case C: nested node hierarchy modal1 > dialog2 > menu3 unloaded in one unregister_node(modal1).
  assert_true(fm.focus(bg_btn))
  let modal1 = fm.register_node(focusable=false, scope=root_scope)
  let m1_btn = fm.register_node(parent=modal1, scope=root_scope)
  ignore(fm.push_trap(modal1, scope=root_scope))
  assert_eq(fm.focused(), Some(m1_btn))

  let dialog2 = fm.register_node(
    parent=modal1,
    focusable=false,
    scope=root_scope,
  )
  let d2_btn = fm.register_node(parent=dialog2, scope=root_scope)
  ignore(fm.push_trap(dialog2, scope=root_scope))
  assert_eq(fm.focused(), Some(d2_btn))

  let menu3 = fm.register_node(
    parent=dialog2,
    focusable=false,
    scope=root_scope,
  )
  let m3_btn = fm.register_node(parent=menu3, scope=root_scope)
  ignore(fm.push_trap(menu3, scope=root_scope))
  assert_eq(fm.focused(), Some(m3_btn))

  assert_true(fm.unregister_node(modal1))
  assert_eq(fm.trap_depth(), 0)
  assert_eq(fm.focused(), Some(bg_btn))

  // Case D: 3-layer nested traps where ALL triggers (bg_btn + m1 + m2) die
  // -> falls back through the full snapshot chain to bg_btn's sibling successor (tail_bg).
  let bg_btn_scope = root_scope.with_scope(() => rt.create_scope())
  let ephemeral_bg = fm.register_node(key="ephemeral_bg", scope=bg_btn_scope)
  let after_ephemeral = fm.register_node(
    key="after_ephemeral",
    scope=root_scope,
  )
  assert_true(fm.focus(ephemeral_bg))
  let d_s1 = root_scope.with_scope(() => rt.create_scope())
  let d_c1 = fm.register_node(focusable=false, scope=d_s1)
  ignore(fm.register_node(parent=d_c1, scope=d_s1))
  ignore(fm.push_trap(d_c1, scope=d_s1))
  let d_s2 = root_scope.with_scope(() => rt.create_scope())
  let d_c2 = fm.register_node(focusable=false, scope=d_s2)
  ignore(fm.register_node(parent=d_c2, scope=d_s2))
  ignore(fm.push_trap(d_c2, scope=d_s2))
  let d_s3 = root_scope.with_scope(() => rt.create_scope())
  let d_c3 = fm.register_node(focusable=false, scope=d_s3)
  ignore(fm.register_node(parent=d_c3, scope=d_s3))
  ignore(fm.push_trap(d_c3, scope=d_s3))
  bg_btn_scope.dispose()
  d_s1.dispose()
  d_s2.dispose()
  d_s3.dispose()
  assert_eq(fm.focused(), Some(after_ephemeral))

  root_scope.dispose()
  assert_true(fm.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "DEF-03: unloading subtree with focused non-roving node and unrelated RovingGroup active item does not hijack focus" {
  let rt = @delta.Runtime::new()
  let fm = @focus.FocusManager::new(rt)
  let scope = rt.create_scope()

  let panel = fm.register_node(focusable=false, scope~)
  let non_roving = fm.register_node(parent=panel, key="non_roving", scope~)
  let rg_a = fm.register_node(parent=panel, key="rg_a", scope~)
  let rg_b = fm.register_node(key="rg_b", scope~)
  let rg = fm.create_roving_group(
    @focus.RovingOrientation::Horizontal,
    items=[rg_a, rg_b],
    scope~,
  )
  assert_eq(fm.roving_active_item(rg), Some(rg_a))

  // Focus the non-roving node inside panel, then unload entire panel.
  assert_true(fm.focus(non_roving))
  assert_true(fm.unregister_node(panel))

  // Unrelated RovingGroup updates its active_item to rg_b, but focus MUST be None.
  assert_eq(fm.roving_active_item(rg), Some(rg_b))
  assert_eq(fm.focused(), None)

  // Contrast: unloading a focused RovingGroup member still migrates focus to neighbor.
  let rg_c = fm.register_node(key="rg_c", scope~)
  assert_true(fm.add_roving_item(rg, rg_c))
  assert_true(fm.focus(rg_b))
  assert_true(fm.unregister_node(rg_b))
  assert_eq(fm.roving_active_item(rg), Some(rg_c))
  assert_eq(fm.focused(), Some(rg_c))

  scope.dispose()
  assert_true(fm.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "DEF-04: FocusListBinding handles child and grandchild focus across survival and deletion patches" {
  let rt = @delta.Runtime::new()
  let fm = @focus.FocusManager::new(rt)
  let scope = rt.create_scope()

  let list_parent = fm.register_node(focusable=true, scope~)
  let rx = scope.with_scope(() => {
    @delta.rx_list(rt, [row("r1", "R1"), row("r2", "R2"), row("r3", "R3")])
  })
  let binding = fm.bind_list(rx, r => r.id, parent=list_parent, scope~)
  let n1 = binding.node_for_key("r1").unwrap()
  let n2 = binding.node_for_key("r2").unwrap()
  let n3 = binding.node_for_key("r3").unwrap()

  // Attach nested descendant controls inside row r2: n2 -> cell -> editor_input.
  let cell = fm.register_node(parent=n2, focusable=false, scope~)
  let editor_input = fm.register_node(parent=cell, key="r2_editor", scope~)
  assert_true(fm.focus(editor_input))

  let changes : Array[@focus.FocusChangeEvent] = []
  let editor_events : Array[@focus.FocusChangeKind] = []
  ignore(fm.on_focus_change(ev => changes.push(ev), scope~))
  ignore(
    fm.on_node_focus(editor_input, kind => editor_events.push(kind), scope~),
  )

  // Surviving patches (Reorder, prefix Splice, same-key SetAt, ReplaceAll) keep
  // grandchild focus untouched with zero blur/focus churn.
  rx.swap(0, 2)
  rx.unshift(row("r0", "R0"))
  ignore(rx.shift())
  rx.set(1, row("r2", "R2 updated"))
  rx.replace_data([row("r1", "R1"), row("r2", "R2 kept"), row("r3", "R3")])
  assert_eq(fm.focused(), Some(editor_input))
  assert_eq(changes.length(), 0)
  assert_eq(editor_events.length(), 0)

  // True deletion of row r2 via Splice triggers exactly one Blur + ListPatchFallback
  // migrating to successor row r3.
  ignore(rx.splice(1, 1))
  assert_false(fm.is_alive(n2))
  assert_false(fm.is_alive(editor_input))
  assert_eq(fm.focused(), Some(n3))
  assert_eq(editor_events, [@focus.FocusChangeKind::Blur])
  assert_eq(changes.length(), 1)
  assert_eq(changes[0].previous, Some(editor_input))
  assert_eq(changes[0].current, Some(n3))
  assert_eq(changes[0].reason, @focus.FocusReason::ListPatchFallback)

  // Now attach child button under r3 and replace r3 with r4 via SetAt -> migrates to r4.
  let r3_btn = fm.register_node(parent=n3, key="r3_btn", scope~)
  assert_true(fm.focus(r3_btn))
  rx.set(1, row("r4", "R4"))
  let n4 = binding.node_for_key("r4").unwrap()
  assert_eq(fm.focused(), Some(n4))

  // Attach child under r4 and Clear -> falls back to focusable list_parent.
  let r4_btn = fm.register_node(parent=n4, key="r4_btn", scope~)
  assert_true(fm.focus(r4_btn))
  rx.clear()
  assert_eq(fm.focused(), Some(list_parent))
  ignore(n1)

  scope.dispose()
  assert_true(fm.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "KeyCode::char preserves non-BMP surrogate pairs while folding ASCII uppercase" {
  assert_eq(@focus.KeyCode::char("A😀Z"), @focus.KeyCode::Char("a😀z"))
  assert_eq(@focus.KeyCode::char("😀"), @focus.KeyCode::Char("😀"))
}

///|
test "REQ-03: FocusManager::bind_list attached and detached unbind/drop without fm.dispose()" {
  // 1. Attached binding: early binding.dispose() without fm.dispose() cleans
  //    nodes, child scopes, and subscriptions, and survives repeated dispose.
  {
    let rt = @delta.Runtime::new()
    let fm = @focus.FocusManager::new(rt)
    let root_scope = rt.create_scope()
    let panel_scope = rt.try_create_child_scope(owner=root_scope).unwrap()
    let rx = root_scope.with_scope(() => {
      @delta.rx_list(rt, [row("a", "A"), row("b", "B"), row("c", "C")])
    })
    let fallback_btn = fm.register_node(key="fallback", scope=root_scope)
    let list_parent = fm.register_node(
      focusable=false,
      key="list",
      scope=panel_scope,
    )
    let binding = fm.bind_list(
      rx,
      r => r.id,
      parent=list_parent,
      scope=panel_scope,
    )
    let nb = binding.node_for_key("b").unwrap()
    assert_true(fm.focus(nb))
    assert_eq(fm.diagnostics().active_list_bindings, 1)

    // Explicit binding.dispose() removes all bound nodes and clears focus on removed node.
    binding.dispose()
    binding.dispose() // idempotent
    assert_false(binding.is_alive())
    assert_eq(binding.length(), 0)
    assert_false(fm.is_alive(nb))
    assert_eq(fm.focused(), None)
    assert_true(fm.focus(fallback_btn))
    assert_eq(fm.focused(), Some(fallback_btn))
    assert_eq(fm.diagnostics().active_list_bindings, 0)
    assert_eq(rx.patch_channel().subscriber_count(), 0)

    // Subsequent RxList mutations do not revive nodes.
    rx.push(row("d", "D"))
    assert_eq(fm.diagnostics().active_nodes, 2) // fallback_btn + list_parent

    // Disposing scopes without ever calling fm.dispose() leaves both fm and rt clean.
    panel_scope.dispose()
    root_scope.dispose()
    assert_true(fm.diagnostics().is_clean())
    assert_true(rt.diagnostics().is_clean())
  }

  // 2. Detached binding: binding.dispose() without fm.dispose() unsubscribes,
  //    removes all item nodes, and leaves both fm and rt strictly clean.
  {
    let rt = @delta.Runtime::new()
    let fm = @focus.FocusManager::new(rt)
    let rx = @delta.rx_list(rt, [row("x", "X"), row("y", "Y")])
    let outer = fm.register_node(key="outer")
    let binding = fm.bind_list(rx, r => r.id)
    let nx = binding.node_for_key("x").unwrap()
    assert_true(fm.focus(nx))
    assert_eq(rx.patch_channel().subscriber_count(), 1)

    binding.dispose()
    binding.dispose() // idempotent
    assert_false(binding.is_alive())
    assert_eq(binding.length(), 0)
    assert_false(fm.is_alive(nx))
    assert_eq(fm.focused(), None)
    assert_true(fm.focus(outer))
    assert_eq(fm.focused(), Some(outer))
    assert_eq(rx.patch_channel().subscriber_count(), 0)
    assert_eq(fm.diagnostics().active_list_bindings, 0)

    // Remove the outer detached node and dispose rx; fm.dispose() is never called.
    assert_true(fm.unregister_node(outer))
    rx.dispose()
    assert_true(fm.diagnostics().is_clean())
    assert_true(rt.diagnostics().is_clean())
  }

  // 3. Detached binding torn down via fm.dispose() while focused item is live.
  {
    let rt = @delta.Runtime::new()
    let fm = @focus.FocusManager::new(rt)
    let rx = @delta.rx_list(rt, [row("m", "M"), row("n", "N")])
    let binding = fm.bind_list(rx, r => r.id)
    let nm = binding.node_for_key("m").unwrap()
    assert_true(fm.focus(nm))

    fm.dispose()
    fm.dispose() // idempotent
    assert_false(binding.is_alive())
    assert_eq(binding.length(), 0)
    assert_eq(binding.node_for_key("m"), None)
    assert_eq(rx.patch_channel().subscriber_count(), 0)
    binding.dispose() // safe no-op after fm.dispose()
    rx.dispose()
    assert_true(fm.diagnostics().is_clean())
    assert_true(rt.diagnostics().is_clean())
  }

  // 4. Repeated create/bind/unbind/drop cycles without calling fm.dispose().
  {
    let rt = @delta.Runtime::new()
    for round = 0; round < 32; round = round + 1 {
      let scope = rt.create_scope()
      let fm = @focus.FocusManager::new(rt)
      let rx = scope.with_scope(() => {
        @delta.rx_list(rt, [row("k1", "One"), row("k2", "Two")])
      })
      let b_attached = fm.bind_list(rx, r => r.id, scope~)
      let b_detached = fm.bind_list(rx, r => r.id)
      assert_true(b_attached.is_alive())
      assert_true(b_detached.is_alive())
      rx.swap(0, 1)
      b_detached.dispose()
      scope.dispose()
      assert_false(b_attached.is_alive())
      assert_false(b_detached.is_alive())
      assert_true(fm.diagnostics().is_clean())
      assert_true(rt.diagnostics().is_clean())
    }
  }
}

///|
test "REQ-02 (M-01.1): FocusManager 6-phase dispatch order, FocusTrap capture boundary, and combination matrix" {
  let rt = @delta.Runtime::new()
  let fm = @focus.FocusManager::new(rt, platform=@focus.PlatformKind::MacOS)
  let scope = rt.create_scope()

  let outer_root = fm.register_node(focusable=false, key="outer_root", scope~)
  let parent = fm.register_node(
    parent=outer_root,
    focusable=false,
    key="parent",
    scope~,
  )
  let target = fm.register_node(parent~, key="target", scope~)
  let sibling = fm.register_node(parent~, key="sibling", scope~)
  assert_true(fm.focus(target))

  // 1. Full 6-phase ordering:
  //    Phase 1 (Shortcut pass_through) -> Phase 2a (Capture: outer_root -> parent -> target)
  //    -> Phase 2b (Target User FIFO) -> Phase 2c (Target Default)
  //    -> Phase 2d (Ancestor Bubble: parent -> outer_root) -> Phase 3 (Navigation Tab).
  let log : Array[String] = []
  let sid_pass = fm.register_shortcut(
    @focus.ShortcutCombo::new(@focus.KeyCode::Tab),
    ctx => {
      log.push("1:shortcut_pass")
      ctx.pass_through()
    },
    target=@focus.ShortcutScope::Global,
    scope~,
  )
  // Register an ancestor default handler to prove it NEVER fires during Phase 2d.
  let parent_def = fm.set_default_key_handler(
    parent,
    _ => log.push("BUG:parent_default"),
    scope~,
  )
  let target_checks : Array[Bool] = []
  let l_cap_root = fm.on_key(
    outer_root,
    ctx => {
      target_checks.push(
        ctx.target() == target && ctx.current_target() == outer_root,
      )
      log.push("2a:cap_root")
    },
    capture=true,
    scope~,
  )
  let l_cap_parent = fm.on_key(
    parent,
    ctx => {
      target_checks.push(
        ctx.target() == target && ctx.current_target() == parent,
      )
      log.push("2a:cap_parent")
    },
    capture=true,
    scope~,
  )
  let l_cap_target = fm.on_key(
    target,
    ctx => {
      target_checks.push(
        ctx.target() == target && ctx.current_target() == target,
      )
      log.push("2a:cap_target")
    },
    capture=true,
    scope~,
  )
  // Register default BEFORE user listeners to prove Phase 2b always runs before Phase 2c.
  let target_def = fm.set_default_key_handler(
    target,
    ctx => {
      target_checks.push(
        ctx.target() == target && ctx.current_target() == target,
      )
      log.push("2c:target_default")
    },
    scope~,
  )
  let l_user_1 = fm.on_key(
    target,
    ctx => {
      target_checks.push(
        ctx.target() == target && ctx.current_target() == target,
      )
      log.push("2b:target_user_1")
    },
    scope~,
  )
  let l_user_2 = fm.on_key(
    target,
    _ => log.push("2b:target_user_2"),
    scope~,
  )
  let l_bub_parent = fm.on_key(
    parent,
    ctx => {
      target_checks.push(
        ctx.target() == target && ctx.current_target() == parent,
      )
      log.push("2d:bub_parent")
    },
    scope~,
  )
  let l_bub_root = fm.on_key(
    outer_root,
    ctx => {
      target_checks.push(
        ctx.target() == target && ctx.current_target() == outer_root,
      )
      log.push("2d:bub_root")
    },
    scope~,
  )

  let res_full = fm.dispatch_key(@focus.KeyEvent::down(@focus.KeyCode::Tab))
  assert_eq(target_checks, [true, true, true, true, true, true, true])
  assert_eq(log, [
    "1:shortcut_pass",
    "2a:cap_root",
    "2a:cap_parent",
    "2a:cap_target",
    "2b:target_user_1",
    "2b:target_user_2",
    "2c:target_default",
    "2d:bub_parent",
    "2d:bub_root",
  ])
  assert_true(res_full.handled)
  assert_true(res_full.navigation_applied)
  assert_eq(res_full.focused_after, Some(sibling))
  assert_true(fm.focus(target))

  // 2. FocusTrap restricts Phase 2a capture start & Phase 2d bubble end to trap container.
  let trap_id = fm.push_trap(parent, initial_focus=target, scope~)
  log.clear()
  let res_trap = fm.dispatch_key(@focus.KeyEvent::down(@focus.KeyCode::Enter))
  assert_eq(log, [
    "2a:cap_parent",
    "2a:cap_target",
    "2b:target_user_1",
    "2b:target_user_2",
    "2c:target_default",
    "2d:bub_parent",
  ])
  assert_false(res_trap.handled)
  assert_true(fm.pop_trap(trap_id))
  assert_true(fm.focus(target))

  // Clean up base listeners before testing control-flag matrix.
  assert_true(fm.unregister_shortcut(sid_pass))
  assert_true(fm.off_key(parent_def))
  assert_true(fm.off_key(l_cap_root))
  assert_true(fm.off_key(l_cap_parent))
  assert_true(fm.off_key(l_cap_target))
  assert_true(fm.off_key(target_def))
  assert_true(fm.off_key(l_user_1))
  assert_true(fm.off_key(l_user_2))
  assert_true(fm.off_key(l_bub_parent))
  assert_true(fm.off_key(l_bub_root))

  // 3. Phase 2b prevent_default() skips Phase 2c & Phase 3, but allows remaining 2b & Phase 2d.
  {
    let trace : Array[String] = []
    let saw_pd : Array[Bool] = []
    let d = fm.set_default_key_handler(target, ctx => {
      trace.push("2c:def")
      ctx.consume()
      ctx.stop_propagation()
    })
    let u1 = fm.on_key(target, ctx => {
      trace.push("2b:u1_prevent")
      ctx.prevent_default()
    })
    let u2 = fm.on_key(target, ctx => {
      saw_pd.push(ctx.is_default_prevented())
      trace.push("2b:u2")
    })
    let bp = fm.on_key(parent, ctx => {
      saw_pd.push(ctx.is_default_prevented())
      trace.push("2d:parent")
    })
    let r = fm.dispatch_key(@focus.KeyEvent::down(@focus.KeyCode::Tab))
    assert_eq(trace, ["2b:u1_prevent", "2b:u2", "2d:parent"])
    assert_eq(saw_pd, [true, true])
    assert_true(r.default_prevented)
    assert_false(r.handled)
    assert_false(r.navigation_applied)
    assert_eq(r.focused_after, Some(target))
    assert_true(fm.off_key(d))
    assert_true(fm.off_key(u1))
    assert_true(fm.off_key(u2))
    assert_true(fm.off_key(bp))
  }

  // 4. Phase 2b consume() skips Phase 2c & Phase 3, still runs remaining 2b & Phase 2d.
  {
    let trace : Array[String] = []
    let saw_consumed : Array[Bool] = []
    let d = fm.set_default_key_handler(target, _ => trace.push("2c:def"))
    let u1 = fm.on_key(target, ctx => {
      trace.push("2b:u1_consume")
      ctx.consume()
    })
    let u2 = fm.on_key(target, ctx => {
      saw_consumed.push(ctx.is_consumed())
      trace.push("2b:u2")
    })
    let bp = fm.on_key(parent, ctx => {
      saw_consumed.push(ctx.is_consumed())
      trace.push("2d:parent")
    })
    let r = fm.dispatch_key(@focus.KeyEvent::down(@focus.KeyCode::Tab))
    assert_eq(trace, ["2b:u1_consume", "2b:u2", "2d:parent"])
    assert_eq(saw_consumed, [true, true])
    assert_true(r.handled)
    assert_false(r.propagation_stopped)
    assert_false(r.navigation_applied)
    assert_true(fm.off_key(d))
    assert_true(fm.off_key(u1))
    assert_true(fm.off_key(u2))
    assert_true(fm.off_key(bp))
  }

  // 5. Phase 2b stop_propagation() ONLY: Phase 2c STILL runs; Phase 2d is skipped.
  {
    let trace : Array[String] = []
    let d = fm.set_default_key_handler(target, ctx => {
      trace.push("2c:def")
      ctx.consume()
    })
    let u1 = fm.on_key(target, ctx => {
      trace.push("2b:u1_stop_prop")
      ctx.stop_propagation()
    })
    let u2 = fm.on_key(target, _ => trace.push("2b:u2"))
    let bp = fm.on_key(parent, _ => trace.push("2d:parent"))
    let r = fm.dispatch_key(@focus.KeyEvent::down(@focus.KeyCode::ArrowDown))
    assert_eq(trace, ["2b:u1_stop_prop", "2b:u2", "2c:def"])
    assert_true(r.handled)
    assert_true(r.propagation_stopped)
    assert_true(fm.off_key(d))
    assert_true(fm.off_key(u1))
    assert_true(fm.off_key(u2))
    assert_true(fm.off_key(bp))
  }

  // 6. Phase 2b stop_immediate_propagation(): skips remaining 2b, skips 2c, skips 2d.
  {
    let trace : Array[String] = []
    let d = fm.set_default_key_handler(target, _ => trace.push("2c:def"))
    let u1 = fm.on_key(target, ctx => {
      trace.push("2b:u1_stop_imm")
      ctx.stop_immediate_propagation()
    })
    let u2 = fm.on_key(target, _ => trace.push("2b:u2"))
    let bp = fm.on_key(parent, _ => trace.push("2d:parent"))
    let r = fm.dispatch_key(@focus.KeyEvent::down(@focus.KeyCode::ArrowDown))
    assert_eq(trace, ["2b:u1_stop_imm"])
    assert_true(r.propagation_stopped)
    assert_false(r.handled)
    assert_true(fm.off_key(d))
    assert_true(fm.off_key(u1))
    assert_true(fm.off_key(u2))
    assert_true(fm.off_key(bp))
  }

  // 7. Phase 2c consume() + stop_propagation(): suppresses Phase 2d ancestor bubble & Phase 3.
  {
    let trace : Array[String] = []
    let d = fm.set_default_key_handler(target, ctx => {
      trace.push("2c:def_consume_stop")
      ctx.consume()
      ctx.stop_propagation()
    })
    let u1 = fm.on_key(target, _ => trace.push("2b:u1"))
    let bp = fm.on_key(parent, _ => trace.push("2d:parent"))
    let r = fm.dispatch_key(@focus.KeyEvent::down(@focus.KeyCode::ArrowDown))
    assert_eq(trace, ["2b:u1", "2c:def_consume_stop"])
    assert_true(r.handled)
    assert_true(r.propagation_stopped)
    assert_true(fm.off_key(d))
    assert_true(fm.off_key(u1))
    assert_true(fm.off_key(bp))
  }

  // 8. Phase 2a capture control flags:
  // 8a. Capture consume() (no stop_propagation): continues 2a -> 2b, skips 2c, continues 2d, skips 3.
  {
    let trace : Array[String] = []
    let saw_consumed : Array[Bool] = []
    let c1 = fm.on_key(
      parent,
      ctx => {
        trace.push("2a:parent_consume")
        ctx.consume()
      },
      capture=true,
    )
    let c2 = fm.on_key(
      target,
      ctx => {
        saw_consumed.push(ctx.is_consumed())
        trace.push("2a:target")
      },
      capture=true,
    )
    let u = fm.on_key(target, ctx => {
      saw_consumed.push(ctx.is_consumed())
      trace.push("2b:target")
    })
    let d = fm.set_default_key_handler(target, _ => trace.push("2c:def"))
    let bp = fm.on_key(parent, _ => trace.push("2d:parent"))
    let r = fm.dispatch_key(@focus.KeyEvent::down(@focus.KeyCode::Tab))
    assert_eq(trace, ["2a:parent_consume", "2a:target", "2b:target", "2d:parent"])
    assert_eq(saw_consumed, [true, true])
    assert_true(r.handled)
    assert_false(r.navigation_applied)
    assert_true(fm.off_key(c1))
    assert_true(fm.off_key(c2))
    assert_true(fm.off_key(u))
    assert_true(fm.off_key(d))
    assert_true(fm.off_key(bp))
  }

  // 8b. Capture stop_propagation() on parent: finishes parent capture listeners, skips child capture & 2b/2c/2d.
  {
    let trace : Array[String] = []
    let c1 = fm.on_key(
      parent,
      ctx => {
        trace.push("2a:parent_1_stop")
        ctx.stop_propagation()
      },
      capture=true,
    )
    let c2 = fm.on_key(
      parent,
      _ => trace.push("2a:parent_2"),
      capture=true,
    )
    let ct = fm.on_key(target, _ => trace.push("2a:target"), capture=true)
    let u = fm.on_key(target, _ => trace.push("2b:target"))
    let d = fm.set_default_key_handler(target, _ => trace.push("2c:def"))
    let bp = fm.on_key(parent, _ => trace.push("2d:parent"))
    let r = fm.dispatch_key(@focus.KeyEvent::down(@focus.KeyCode::Enter))
    assert_eq(trace, ["2a:parent_1_stop", "2a:parent_2"])
    assert_true(r.propagation_stopped)
    assert_true(fm.off_key(c1))
    assert_true(fm.off_key(c2))
    assert_true(fm.off_key(ct))
    assert_true(fm.off_key(u))
    assert_true(fm.off_key(d))
    assert_true(fm.off_key(bp))
  }

  // 8c. Capture stop_immediate_propagation() on parent: aborts parent_2 and all later phases.
  {
    let trace : Array[String] = []
    let c1 = fm.on_key(
      parent,
      ctx => {
        trace.push("2a:parent_1_imm")
        ctx.stop_immediate_propagation()
      },
      capture=true,
    )
    let c2 = fm.on_key(
      parent,
      _ => trace.push("2a:parent_2"),
      capture=true,
    )
    let u = fm.on_key(target, _ => trace.push("2b:target"))
    let d = fm.set_default_key_handler(target, _ => trace.push("2c:def"))
    let r = fm.dispatch_key(@focus.KeyEvent::down(@focus.KeyCode::Enter))
    assert_eq(trace, ["2a:parent_1_imm"])
    assert_true(r.propagation_stopped)
    assert_true(fm.off_key(c1))
    assert_true(fm.off_key(c2))
    assert_true(fm.off_key(u))
    assert_true(fm.off_key(d))
  }

  // 9. Phase 1 shortcut consume skips 2a/2b/2c/2d/3; shortcut pass_through+prevent_default skips 2c & 3.
  {
    let trace : Array[String] = []
    let s_consume = fm.register_shortcut(
      @focus.ShortcutCombo::new(@focus.KeyCode::Escape),
      _ => trace.push("1:consume"),
    )
    let c = fm.on_key(parent, _ => trace.push("2a"), capture=true)
    let u = fm.on_key(target, _ => trace.push("2b"))
    let d = fm.set_default_key_handler(target, _ => trace.push("2c"))
    let r = fm.dispatch_key(@focus.KeyEvent::down(@focus.KeyCode::Escape))
    assert_eq(trace, ["1:consume"])
    assert_eq(r.consumed_by_shortcut, Some(s_consume))
    assert_true(fm.unregister_shortcut(s_consume))

    trace.clear()
    let s_pd = fm.register_shortcut(
      @focus.ShortcutCombo::new(@focus.KeyCode::Tab),
      ctx => {
        trace.push("1:pass_pd")
        ctx.pass_through()
        ctx.prevent_default()
      },
    )
    let r2 = fm.dispatch_key(@focus.KeyEvent::down(@focus.KeyCode::Tab))
    assert_eq(trace, ["1:pass_pd", "2a", "2b"])
    assert_true(r2.default_prevented)
    assert_false(r2.navigation_applied)
    assert_true(fm.unregister_shortcut(s_pd))
    assert_true(fm.off_key(c))
    assert_true(fm.off_key(u))
    assert_true(fm.off_key(d))
  }

  // 10. Default key handler kind filter (Down only ignores Repeat/Up).
  {
    let fired : Array[@focus.KeyEventKind] = []
    let d = fm.set_default_key_handler(
      target,
      ctx => fired.push(ctx.event().kind()),
      kind=@focus.KeyEventKind::Down,
    )
    ignore(fm.dispatch_key(@focus.KeyEvent::down(@focus.KeyCode::Enter)))
    ignore(fm.dispatch_key(@focus.KeyEvent::repeat(@focus.KeyCode::Enter)))
    ignore(fm.dispatch_key(@focus.KeyEvent::up(@focus.KeyCode::Enter)))
    assert_eq(fired, [@focus.KeyEventKind::Down])
    assert_true(fm.off_key(d))
  }

  scope.dispose()
  assert_true(fm.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}

///|
test "REQ-02 (M-01.1): set_default_key_handler replacement, stale off_key safety, scope rejection, and full cleanup" {
  let rt = @delta.Runtime::new()
  let foreign_rt = @delta.Runtime::new()
  let fm = @focus.FocusManager::new(rt)

  // 1. Dead node rejects with zero allocation.
  let dead_node = fm.register_node(key="dead")
  assert_true(fm.unregister_node(dead_node))
  assert_true(
    fm.set_default_key_handler(dead_node, _ => ()).is_none(),
  )
  assert_eq(fm.diagnostics().active_key_listeners, 0)

  // 2. Replacement: second set_default_key_handler replaces first; stale off_key(id1) does NOT remove id2.
  let n1 = fm.register_node(key="n1")
  assert_true(fm.focus(n1))
  let calls : Array[String] = []
  let id1 = fm.set_default_key_handler(n1, _ => calls.push("h1"))
  assert_true(id1.is_valid())
  assert_eq(fm.diagnostics().active_key_listeners, 1)

  let id2 = fm.set_default_key_handler(n1, _ => calls.push("h2"))
  assert_true(id2.is_valid())
  assert_true(id1 != id2)
  assert_eq(fm.diagnostics().active_key_listeners, 1)

  // Stale off_key(id1) must return false and leave id2 intact!
  assert_false(fm.off_key(id1))
  assert_eq(fm.diagnostics().active_key_listeners, 1)
  ignore(fm.dispatch_key(@focus.KeyEvent::down(@focus.KeyCode::Enter)))
  assert_eq(calls, ["h2"])

  // 3. Dead / foreign / DISPOSING scope rejection must NOT allocate or disturb existing id2!
  let dead_scope = rt.create_scope()
  dead_scope.dispose()
  assert_true(
    fm.set_default_key_handler(n1, _ => calls.push("dead"), scope=dead_scope).is_none(),
  )
  let foreign_scope = foreign_rt.create_scope()
  assert_true(
    fm.set_default_key_handler(n1, _ => calls.push("foreign"), scope=foreign_scope).is_none(),
  )
  foreign_scope.dispose()
  let disposing_scope = rt.create_scope()
  let mut rejected_during_dispose = false
  disposing_scope.on_cleanup(() => {
    rejected_during_dispose = fm
      .set_default_key_handler(n1, _ => calls.push("disposing"), scope=disposing_scope)
      .is_none()
  })
  disposing_scope.dispose()
  assert_true(rejected_during_dispose)
  // id2 is still live and active!
  assert_eq(fm.diagnostics().active_key_listeners, 1)
  calls.clear()
  ignore(fm.dispatch_key(@focus.KeyEvent::down(@focus.KeyCode::Enter)))
  assert_eq(calls, ["h2"])

  // Valid off_key(id2) removes the slot.
  assert_true(fm.off_key(id2))
  assert_eq(fm.diagnostics().active_key_listeners, 0)
  calls.clear()
  ignore(fm.dispatch_key(@focus.KeyEvent::down(@focus.KeyCode::Enter)))
  assert_eq(calls, [])

  // 4. Scoped default handler replacement cleans up old child scope; scope.dispose() cleans new one.
  let s1 = rt.create_scope()
  let s2 = rt.create_scope()
  let d_s1 = fm.set_default_key_handler(n1, _ => calls.push("s1"), scope=s1)
  assert_eq(fm.diagnostics().active_child_scopes, 1)
  let d_s2 = fm.set_default_key_handler(n1, _ => calls.push("s2"), scope=s2)
  assert_eq(fm.diagnostics().active_key_listeners, 1)
  assert_eq(fm.diagnostics().active_child_scopes, 1)
  assert_false(fm.off_key(d_s1))
  s1.dispose()
  // Disposing s1 must not disturb d_s2!
  assert_eq(fm.diagnostics().active_key_listeners, 1)
  assert_eq(fm.diagnostics().active_child_scopes, 1)
  s2.dispose()
  assert_eq(fm.diagnostics().active_key_listeners, 0)
  assert_eq(fm.diagnostics().active_child_scopes, 0)
  assert_false(fm.off_key(d_s2))

  // 5. Subtree unregister_node cleans up default key handler on descendant node.
  let parent_sub = fm.register_node(focusable=false, key="sub")
  let child_sub = fm.register_node(parent=parent_sub, key="child_sub")
  let s3 = rt.create_scope()
  let d_sub = fm.set_default_key_handler(child_sub, _ => (), scope=s3)
  assert_true(d_sub.is_valid())
  assert_eq(fm.diagnostics().active_key_listeners, 1)
  assert_eq(fm.diagnostics().active_child_scopes, 1)
  assert_true(fm.unregister_node(parent_sub))
  assert_eq(fm.diagnostics().active_key_listeners, 0)
  assert_eq(fm.diagnostics().active_child_scopes, 0)
  s3.dispose()

  // 6. FocusManager::dispose() cleans detached default handlers and capture listeners.
  let d_det = fm.set_default_key_handler(n1, _ => ())
  let c_det = fm.on_key(n1, _ => (), capture=true)
  assert_true(d_det.is_valid())
  assert_true(c_det.is_valid())
  assert_eq(fm.diagnostics().active_key_listeners, 2)
  fm.dispose()
  assert_true(fm.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
  assert_true(foreign_rt.diagnostics().is_clean())
}

///|
test "FocusManager::find_by_scene_node prefers alive focusable nodes over passive group nodes" {
  let rt = @delta.Runtime::new()
  let fm = @focus.FocusManager::new(rt)
  let scene_a = @locus.SceneNodeId::from_u64((1UL << 32) | 101UL)
  let scene_b = @locus.SceneNodeId::from_u64((1UL << 32) | 102UL)
  let scene_unlinked = @locus.SceneNodeId::from_u64((1UL << 32) | 103UL)

  // Invalid / unlinked scene nodes return None.
  assert_eq(fm.find_by_scene_node(@locus.SceneNodeId::none()), None)
  assert_eq(fm.find_by_scene_node(scene_unlinked), None)

  // Case 1: Low-slot passive group node alone returns that passive node.
  let passive_low = fm.register_node(
    focusable=false,
    scene_node=scene_a,
    key="passive_low",
  )
  assert_true(passive_low.is_valid())
  assert_eq(fm.find_by_scene_node(scene_a), Some(passive_low))

  // Case 2: High-slot focusable node bound to the SAME scene node takes priority over passive_low.
  let focusable_high = fm.register_node(
    focusable=true,
    scene_node=scene_a,
    key="focusable_high",
  )
  assert_true(focusable_high.is_valid())
  assert_true(focusable_high.index() > passive_low.index())
  assert_eq(fm.find_by_scene_node(scene_a), Some(focusable_high))

  // Case 3: A second focusable node at an even higher slot does not displace the first alive focusable match.
  let focusable_second = fm.register_node(
    focusable=true,
    scene_node=scene_a,
    key="focusable_second",
  )
  assert_eq(fm.find_by_scene_node(scene_a), Some(focusable_high))

  // Case 4: Toggling focusable_high to passive promotes focusable_second; toggling both falls back to passive_low.
  assert_true(fm.set_focusable(focusable_high, false))
  assert_eq(fm.find_by_scene_node(scene_a), Some(focusable_second))
  assert_true(fm.set_focusable(focusable_second, false))
  assert_eq(fm.find_by_scene_node(scene_a), Some(passive_low))
  assert_true(fm.set_focusable(focusable_high, true))
  assert_eq(fm.find_by_scene_node(scene_a), Some(focusable_high))

  // Case 5: Unregistering focusable nodes falls back to the surviving passive node.
  assert_true(fm.unregister_node(focusable_high))
  assert_true(fm.unregister_node(focusable_second))
  assert_eq(fm.find_by_scene_node(scene_a), Some(passive_low))
  assert_true(fm.unregister_node(passive_low))
  assert_eq(fm.find_by_scene_node(scene_a), None)

  // Case 6: Low-slot focusable + high-slot passive also returns the focusable node.
  let focusable_low = fm.register_node(
    focusable=true,
    scene_node=scene_b,
    key="focusable_low",
  )
  let passive_high = fm.register_node(
    focusable=false,
    scene_node=scene_b,
    key="passive_high",
  )
  assert_eq(fm.find_by_scene_node(scene_b), Some(focusable_low))
  assert_true(fm.unregister_node(focusable_low))
  assert_eq(fm.find_by_scene_node(scene_b), Some(passive_high))

  // Disposed manager returns None.
  fm.dispose()
  assert_eq(fm.find_by_scene_node(scene_b), None)
  assert_true(fm.diagnostics().is_clean())
  assert_true(rt.diagnostics().is_clean())
}
