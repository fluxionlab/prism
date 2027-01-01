///|
test "wb rc-cleanup: TextBuilder and ButtonBuilder clear all closure slots on OwnerScope::dispose and reject post-dispose resurrection" {
  let show_ref : Ref[@delta.Atom[Bool]?] = Ref(None)
  let tb_ref : Ref[TextBuilder?] = Ref(None)
  let bb_ref : Ref[ButtonBuilder?] = Ref(None)
  let click_count : Ref[Int32] = Ref(0)

  let root : (ViewCtx) -> Unit = ctx => {
    let show = ctx.atom(true)
    let active = ctx.atom(false)
    show_ref.val = Some(show)
    box(ctx)
    ..style(
      @layout.flex_column()
      .with_size(@layout.px(400.0), @layout.px(240.0))
      .with_gap(@layout.lp_px(8.0), @layout.lp_px(8.0)),
    )
    ..children(parent => {
      parent.mount_dynamic(() => show.get(), dyn_ctx => {
        let tb = text(dyn_ctx, () => {
            if active.get() {
              "Live-1"
            } else {
              "Live-0"
            }
          })
          ..bind_color(() => {
            if active.get() {
              @locus.Color::from_rgb8(255, 0, 0)
            } else {
              @locus.Color::from_rgb8(0, 0, 255)
            }
          })
          ..a11y(name="Dynamic Text")
          .handle()
        tb_ref.val = Some(tb)

        let bb = button(dyn_ctx, () => {
            if active.get() {
              "Btn-1"
            } else {
              "Btn-0"
            }
          })
          ..bind_normal_color(() => {
            if active.get() {
              @locus.Color::from_rgb8(16, 185, 129)
            } else {
              @locus.Color::from_rgb8(37, 99, 235)
            }
          })
          ..on_click(() => click_count.val = click_count.val + 1)
          ..bind_disabled(() => active.get())
          ..focusable(key="dyn-btn")
          ..a11y()
          .handle()
        bb_ref.val = Some(bb)
      })
    })
    .mount()
  }

  let host = VirtualHost::new(root, width=400.0, height=240.0)
  let tb = tb_ref.val.unwrap()
  let bb = bb_ref.val.unwrap()

  // Before scope disposal: all user closure slots are populated.
  assert_true(tb.content_fn.get() is Some(_))
  assert_true(tb.color_source.val is TextColorSource::Reactive(_))
  assert_true(bb.label_fn.get() is Some(_))
  assert_true(bb.normal_color_fn.get() is Some(_))
  assert_true(bb.click_handler.is_alive())
  assert_true(bb.disabled_fn.get() is Some(_))
  assert_true(bb.label_builder.content_fn.get() is Some(_))

  // Unmount dynamic subtree -> child OwnerScope::dispose() runs on_cleanup callbacks.
  show_ref.val.unwrap().set(false)
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())

  // After OwnerScope::dispose(): EVERY closure slot on TextBuilder, ButtonBuilder,
  // and ButtonBuilder's inner label_builder must be cleared to None / Static(_).
  assert_true(tb.content_fn.get() is None)
  assert_false(tb.content_fn.is_alive())
  assert_true(tb.color_source.val is TextColorSource::Static(_))
  assert_true(bb.label_fn.get() is None)
  assert_false(bb.label_fn.is_alive())
  assert_true(bb.normal_color_fn.get() is None)
  assert_false(bb.normal_color_fn.is_alive())
  assert_false(bb.click_handler.is_alive())
  assert_false(bb.click_handler.run())
  assert_true(bb.disabled_fn.get() is None)
  assert_false(bb.disabled_fn.is_alive())
  assert_true(bb.disabled_effect.val is None)
  assert_true(bb.label_builder.content_fn.get() is None)
  assert_false(bb.label_builder.content_fn.is_alive())
  assert_true(bb.label_builder.color_source.val is TextColorSource::Static(_))

  // Post-dispose mutations must NOT resurrect user closures into dead builders.
  tb.bind_color(() => @locus.Color::white())
  tb.text_style(@layout.TextStyle::default())
  bb.bind_normal_color(() => @locus.Color::white())
  bb.on_click(() => click_count.val = 999)
  bb.bind_disabled(() => true)
  assert_true(tb.color_source.val is TextColorSource::Static(_))
  assert_true(bb.normal_color_fn.get() is None)
  assert_false(bb.click_handler.run())
  assert_eq(click_count.val, 0)
  assert_true(bb.disabled_fn.get() is None)

  // Window teardown must be strictly clean with zero active shaped texts.
  ignore(host.close().unwrap())
  let diag = host.diagnostics()
  assert_true(diag.is_all_strictly_clean())
  assert_eq(diag.pool_active_count, 0)
}

///|
test "wb rc-cleanup: dead-scope builders never retain closures and AppCore/DesktopRuntime teardown clears all slots" {
  let rt = DesktopRuntime::new()
  rt.register_root(APP_KIND_CUSTOM, ctx => static_text(ctx, "Custom").mount())
  assert_false(rt.custom_roots.is_empty())
  rt.clear_roots()
  assert_true(rt.custom_roots.is_empty())
  assert_false(rt.has_root(APP_KIND_CUSTOM))

  // Verify AppCore closure slots & hook arrays clear on AppSession::destroy_wire,
  // and verify text()/button() invoked under a disposed scope retain zero closures.
  let captured_core : Ref[AppCore?] = Ref(None)
  let captured_layout : Ref[@layout.LayoutNodeId] = Ref(
    @layout.LayoutNodeId::invalid(),
  )
  let captured_scene : Ref[@locus.SceneNodeId] = Ref(@locus.SceneNodeId::none())
  let captured_a11y : Ref[@a11y.A11yNodeId] = Ref(@a11y.A11yNodeId::none())
  let dead_scope_ref : Ref[@delta.OwnerScope?] = Ref(None)

  let dead_tb_ref : Ref[TextBuilder?] = Ref(None)
  let dead_bb_ref : Ref[ButtonBuilder?] = Ref(None)

  let host = VirtualHost::new(
    ctx => {
      captured_core.val = Some(ctx.core)
      captured_layout.val = ctx.parent_layout
      captured_scene.val = ctx.parent_scene
      captured_a11y.val = ctx.parent_a11y
      ctx.on_clear_last_node(() => ())
      ctx.on_visual_only_trigger(() => ())
      ctx.on_probe_step(_step => ())
      ctx.on_workspace_action((_a, _b, _c) => ())
      ctx.on_close_requested(() => true)
      ctx.on_child_popup_dismiss(_popup_id => ())
      ctx.core.register_pre_a11y_hook(ctx.scope(), () => ())
      let ol = overlay_layer(ctx).unwrap()
      let tip = @widgets.Tooltip::try_new(ol, owner=ctx.scope()).unwrap()
      ctx.register_tooltip(tip)
      ignore(
        scroll_view(
          ctx,
          config=@widgets.ScrollViewConfig::new(
            viewport_width=120.0,
            viewport_height=80.0,
            smooth_scroll=true,
          ),
        ).unwrap(),
      )
      let child_scope = ctx
        .runtime()
        .try_create_child_scope(owner=ctx.scope())
        .unwrap()
      dead_scope_ref.val = Some(child_scope)
      child_scope.dispose()
      let dead_ctx : ViewCtx = {
        core: ctx.core,
        owner: child_scope,
        parent_layout: ctx.parent_layout,
        parent_scene: ctx.parent_scene,
        parent_a11y: ctx.parent_a11y,
        parent_focus: ctx.parent_focus,
        layout_slot: TreeSlotNode::new_dead(ctx.core),
        scene_slot: TreeSlotNode::new_dead(ctx.core),
        a11y_slot: TreeSlotNode::new_dead(ctx.core),
        delegated_scroll_parent: false,
      }
      dead_tb_ref.val = Some(text(dead_ctx, () => "never"))
      dead_bb_ref.val = Some(button(dead_ctx, () => "never"))
    },
    width=320.0,
    height=200.0,
  )

  let dead_tb = dead_tb_ref.val.unwrap()
  let dead_bb = dead_bb_ref.val.unwrap()
  assert_true(dead_tb.content_fn.get() is None)
  assert_false(dead_tb.content_fn.is_alive())
  assert_true(dead_tb.color_source.val is TextColorSource::Static(_))
  assert_true(dead_bb.label_fn.get() is None)
  assert_false(dead_bb.label_fn.is_alive())
  assert_true(dead_bb.normal_color_fn.get() is None)
  assert_false(dead_bb.normal_color_fn.is_alive())
  assert_false(dead_bb.click_handler.is_alive())
  assert_false(dead_bb.click_handler.run())
  // Dead-scope builders must also reject subsequent closure writes (N-03).
  dead_bb.on_click(() => ())
  dead_bb.bind_normal_color(() => @locus.Color::white())
  dead_bb.bind_disabled(() => true)
  assert_false(dead_bb.click_handler.run())
  assert_true(dead_bb.normal_color_fn.get() is None)
  assert_true(dead_bb.disabled_fn.get() is None)

  host
  .app_session()
  .set_clipboard_handlers(
    write=Some((_s : String) => true),
    read=Some(() => Some("clip")),
  )
  host.app_session().set_request_frame_handler(Some(() => true))
  host.app_session().set_lifecycle_handler(Some(_req => true))
  let core = captured_core.val.unwrap()
  assert_true(core.clipboard_write.val is Some(_))
  assert_true(core.clipboard_read.val is Some(_))
  assert_true(core.request_frame_hook.val is Some(_))
  assert_true(core.lifecycle_hook.val is Some(_))
  assert_true(core.close_interceptors.length() == 1)
  assert_true(core.child_popup_dismiss_handlers.length() == 1)
  assert_true(core.clear_hooks.length() == 1)
  assert_true(core.visual_hooks.length() == 1)
  assert_true(core.probe_hooks.length() == 1)
  assert_true(core.workspace_hooks.length() == 1)
  assert_true(core.pre_a11y_hooks.length() == 1)
  assert_true(core.overlay_layers.length() == 1)
  assert_true(core.scroll_views.length() == 1)
  assert_true(core.tooltips.length() == 1)

  ignore(host.close().unwrap())

  // All AppCore closure refs & hook entry arrays must be cleared after destroy_wire.
  assert_true(core.clipboard_write.val is None)
  assert_true(core.clipboard_read.val is None)
  assert_true(core.request_frame_hook.val is None)
  assert_true(core.lifecycle_hook.val is None)
  assert_true(core.snapshot_provider.val is None)
  assert_eq(core.close_interceptors.length(), 0)
  assert_eq(core.child_popup_dismiss_handlers.length(), 0)
  assert_eq(core.lifecycle_requests.length(), 0)
  assert_eq(core.clear_hooks.length(), 0)
  assert_eq(core.visual_hooks.length(), 0)
  assert_eq(core.probe_hooks.length(), 0)
  assert_eq(core.workspace_hooks.length(), 0)
  assert_eq(core.pre_a11y_hooks.length(), 0)
  assert_eq(core.overlay_layers.length(), 0)
  assert_eq(core.scroll_views.length(), 0)
  assert_eq(core.tooltips.length(), 0)
  assert_eq(core.captured_pointer_ids.length(), 0)
  let diag = host.diagnostics()
  assert_true(diag.is_all_strictly_clean())
  assert_eq(diag.pool_active_count, 0)
  ignore(captured_layout.val)
  ignore(captured_scene.val)
  ignore(captured_a11y.val)
  ignore(dead_scope_ref.val)
}

///|
test "wb rc-cleanup: native_slot ScopedCell visible closure clears on OwnerScope::dispose and destroy_wire" {
  let show_dyn_ref : Ref[@delta.Atom[Bool]?] = Ref(None)
  let captured_core : Ref[AppCore?] = Ref(None)

  let root : (ViewCtx) -> Unit = ctx => {
    let show_dyn = ctx.atom(true)
    show_dyn_ref.val = Some(show_dyn)
    captured_core.val = Some(ctx.core)
    box(ctx)
    ..style(@layout.flex_column().with_size(@layout.px(320.0), @layout.px(200.0)))
    ..children(col => {
      native_slot(col, slot_id=1, visible=() => true)
      ..style(@layout.block_style().with_size(@layout.px(100.0), @layout.px(50.0)))
      .mount()
      col.mount_dynamic(() => show_dyn.get(), dyn_ctx => {
        native_slot(
          dyn_ctx,
          slot_id=2,
          kind=NativeSlotKind::VideoSurface,
          visible=() => true,
        )
        ..style(@layout.block_style().with_size(@layout.px(100.0), @layout.px(50.0)))
        .mount()
      })
    })
    .mount()
  }

  let host = VirtualHost::new(root, width=320.0, height=200.0)
  let core = captured_core.val.unwrap()
  assert_eq(core.native_slots.entries.length(), 2)
  let cell1 = core.native_slots.entries.get(1).unwrap().visible_fn
  let cell2 = core.native_slots.entries.get(2).unwrap().visible_fn
  assert_true(cell1.get() is Some(_))
  assert_true(cell2.get() is Some(_))

  // Unmount dynamic child scope -> slot 2 removed and its ScopedCell cleared
  show_dyn_ref.val.unwrap().set(false)
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  assert_eq(core.native_slots.entries.length(), 1)
  assert_true(cell2.get() is None)
  assert_false(cell2.is_alive())
  assert_true(cell1.get() is Some(_))

  // Close window -> destroy_wire clears slot 1 ScopedCell and empties registry
  ignore(host.close().unwrap())
  assert_eq(core.native_slots.entries.length(), 0)
  assert_true(cell1.get() is None)
  assert_false(cell1.is_alive())
  assert_true(core.native_slots.is_clean())
  let diag = host.diagnostics()
  assert_true(diag.is_all_strictly_clean())
}

///|
test "wb rc-cleanup: user timers and Debouncer ScopedAction clear on OwnerScope::dispose and destroy_wire" {
  let show_dyn_ref : Ref[@delta.Atom[Bool]?] = Ref(None)
  let captured_core : Ref[AppCore?] = Ref(None)
  let root_db_ref : Ref[Debouncer?] = Ref(None)
  let dyn_db_ref : Ref[Debouncer?] = Ref(None)

  let root : (ViewCtx) -> Unit = ctx => {
    let show_dyn = ctx.atom(true)
    show_dyn_ref.val = Some(show_dyn)
    captured_core.val = Some(ctx.core)
    ignore(ctx.set_timeout(delay_ms=500L, () => ()))
    let root_db = ctx.debouncer(delay_ms=300L, () => ())
    ignore(root_db.trigger())
    root_db_ref.val = Some(root_db)
    box(ctx)
    ..style(@layout.flex_column().with_size(@layout.px(320.0), @layout.px(200.0)))
    ..children(col => {
      col.mount_dynamic(() => show_dyn.get(), dyn_ctx => {
        ignore(dyn_ctx.set_timeout(delay_ms=200L, () => ()))
        ignore(dyn_ctx.set_interval(interval_ms=100L, () => ()))
        let dyn_db = dyn_ctx.debouncer(delay_ms=150L, () => ())
        ignore(dyn_db.trigger())
        dyn_db_ref.val = Some(dyn_db)
      })
    })
    .mount()
  }

  let host = VirtualHost::new(root, width=320.0, height=200.0)
  let core = captured_core.val.unwrap()
  assert_eq(core.user_timers.length(), 5)
  assert_eq(core.user_timer_scopes.length(), 2)
  let root_db = root_db_ref.val.unwrap()
  let dyn_db = dyn_db_ref.val.unwrap()
  assert_true(root_db.callback.is_alive())
  assert_true(dyn_db.callback.is_alive())

  // Unmount dynamic child scope -> all 3 child timers removed and dyn_db ScopedAction cleared.
  show_dyn_ref.val.unwrap().set(false)
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  assert_eq(core.user_timers.length(), 2)
  assert_eq(core.user_timer_scopes.length(), 1)
  assert_false(dyn_db.callback.is_alive())
  assert_false(dyn_db.callback.run())
  assert_true(root_db.callback.is_alive())

  // Close window -> destroy_wire clears all remaining user timers and root_db ScopedAction.
  root_db_ref.val = None
  dyn_db_ref.val = None
  ignore(host.close().unwrap())
  assert_eq(core.user_timers.length(), 0)
  assert_eq(core.user_timer_scopes.length(), 0)
  assert_false(root_db.callback.is_alive())
  assert_false(root_db.callback.run())
  assert_true(host.diagnostics().is_all_strictly_clean())
}

///|
test "wb rc-cleanup: MountedTextEditor RegisteredEditor Scoped* slots, bind_value effect, and dead-scope no-op cleanup" {
  let show_dyn_ref : Ref[@delta.Atom[Bool]?] = Ref(None)
  let model_ref : Ref[@delta.Atom[String]?] = Ref(None)
  let captured_core : Ref[AppCore?] = Ref(None)
  let dyn_mounted_ref : Ref[MountedTextEditor?] = Ref(None)
  let dead_mounted_ref : Ref[MountedTextEditor?] = Ref(None)
  let change_hits : Ref[Int32] = Ref(0)
  let input_hits : Ref[Int32] = Ref(0)
  let submit_hits : Ref[Int32] = Ref(0)

  let root : (ViewCtx) -> Unit = ctx => {
    let show_dyn = ctx.atom(true)
    let model = ctx.atom("init")
    show_dyn_ref.val = Some(show_dyn)
    model_ref.val = Some(model)
    captured_core.val = Some(ctx.core)

    box(ctx)
    ..style(@layout.flex_column().with_size(@layout.px(360.0), @layout.px(240.0)))
    ..children(col => {
      text_editor(col, initial_text="root")
      ..bind_value(() => model.get())
      ..on_change(_ => change_hits.val = change_hits.val + 1)
      ..on_input(_ => input_hits.val = input_hits.val + 1)
      ..on_submit(() => submit_hits.val = submit_hits.val + 1)
      ..on_focus(_ => ())
      ..on_key(_ => ())
      .mount()

      col.mount_dynamic(() => show_dyn.get(), dyn_ctx => {
        let dyn_ed = text_editor(dyn_ctx, initial_text="dyn")
          ..bind_value(() => model.get())
          ..on_change(_ => change_hits.val = change_hits.val + 1)
          ..on_input(_ => input_hits.val = input_hits.val + 1)
          ..on_submit(() => submit_hits.val = submit_hits.val + 1)
          ..on_focus(_ => ())
          ..on_key(_ => ())
          .handle()
        dyn_mounted_ref.val = Some(dyn_ed)
      })

      // Dead-scope text_editor + all 6 cascade methods must be safe no-ops with 0 retained closures/signals.
      let dead_scope = col
        .runtime()
        .try_create_child_scope(owner=col.scope())
        .unwrap()
      dead_scope.dispose()
      let dead_ctx : ViewCtx = {
        core: col.core,
        owner: dead_scope,
        parent_layout: col.parent_layout,
        parent_scene: col.parent_scene,
        parent_a11y: col.parent_a11y,
        parent_focus: col.parent_focus,
        layout_slot: TreeSlotNode::new_dead(col.core),
        scene_slot: TreeSlotNode::new_dead(col.core),
        a11y_slot: TreeSlotNode::new_dead(col.core),
        delegated_scroll_parent: false,
      }
      let dead_ed = text_editor(dead_ctx, initial_text="dead")
        ..bind_value(() => model.get())
        ..on_change(_ => change_hits.val = 999)
        ..on_input(_ => input_hits.val = 999)
        ..on_submit(() => submit_hits.val = 999)
        ..on_focus(_ => ())
        ..on_key(_ => ())
        .handle()
      dead_mounted_ref.val = Some(dead_ed)
    })
    .mount()
  }

  let host = VirtualHost::new(root, width=360.0, height=240.0)
  let core = captured_core.val.unwrap()
  let dyn_ed = dyn_mounted_ref.val.unwrap()
  let dead_ed = dead_mounted_ref.val.unwrap()

  // Dead-scope editor allocated zero signals and zero RegisteredEditor entries.
  assert_false(dead_ed.view.is_alive())
  assert_eq(dead_ed.editor_id, 0)
  assert_eq(core.editors.length(), 2)
  assert_eq(core.rt.diagnostics().active_custom_signals, 4)

  let root_reg = core.editors[0]
  let dyn_reg = core.editors[1]
  assert_true(root_reg.on_change.is_alive())
  assert_true(root_reg.on_input.is_alive())
  assert_true(root_reg.on_submit.is_alive())
  assert_true(root_reg.bind_value_getter.get() is Some(_))
  assert_true(root_reg.bind_value_effect.val is Some(_))
  assert_true(dyn_reg.on_change.is_alive())
  assert_true(dyn_reg.on_input.is_alive())
  assert_true(dyn_reg.on_submit.is_alive())
  assert_true(dyn_reg.bind_value_getter.get() is Some(_))
  assert_true(dyn_reg.bind_value_effect.val is Some(_))

  // Unmount dynamic child scope -> dynamic RegisteredEditor slots cleared & removed, signals disposed.
  show_dyn_ref.val.unwrap().set(false)
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  assert_eq(core.editors.length(), 1)
  assert_eq(core.rt.diagnostics().active_custom_signals, 2)
  assert_false(dyn_reg.on_change.is_alive())
  assert_false(dyn_reg.on_input.is_alive())
  assert_false(dyn_reg.on_submit.is_alive())
  assert_true(dyn_reg.bind_value_getter.get() is None)
  assert_false(dyn_reg.bind_value_getter.is_alive())
  assert_true(dyn_reg.bind_value_effect.val is None)

  // Post-dispose calls on previously live MountedTextEditor must not resurrect closures or effects.
  dyn_ed
  ..bind_value(() => "resurrected")
  ..on_change(_ => change_hits.val = 888)
  ..on_input(_ => input_hits.val = 888)
  ..on_submit(() => submit_hits.val = 888)
  ..on_focus(_ => ())
  ..on_key(_ => ())
  .mount()
  assert_false(dyn_reg.on_change.is_alive())
  assert_false(dyn_reg.on_input.is_alive())
  assert_false(dyn_reg.on_submit.is_alive())
  assert_true(dyn_reg.bind_value_getter.get() is None)
  assert_false(dyn_reg.bind_value_getter.is_alive())
  assert_true(dyn_reg.bind_value_effect.val is None)

  // Close window -> destroy_wire clears root RegisteredEditor slots & disposes all custom signals.
  // Also mount a synthetic fallback entry bound to an independent live scope to directly verify
  // AppSession::destroy_wire clears `ed.bind_value_getter` even if the entry's scope is still alive.
  let ext_scope = core.rt.create_scope()
  let fallback_getter = @delta.ScopedCell::new(
    core.rt,
    () => "fallback",
    owner=ext_scope,
  )
  let fallback_entry : RegisteredEditor = {
    id: 9999,
    focus_node: root_reg.focus_node,
    view: root_reg.view,
    a11y_node: @a11y.A11yNodeId::none(),
    on_change: @delta.ScopedCallback::new(core.rt, _ => (), owner=ext_scope),
    on_input: @delta.ScopedCallback::new(core.rt, _ => (), owner=ext_scope),
    on_submit: @delta.ScopedAction::new(core.rt, () => (), owner=ext_scope),
    bind_value_getter: fallback_getter,
    bind_value_effect: Ref(None),
    bind_secure_effect: Ref(None),
    bind_style_effect: Ref(None),
    seen_view_committed_seq: 0L,
    seen_view_display_seq: 0L,
    last_ime_on_input_echo: Ref(None),
  }
  core.editors.push(fallback_entry)
  assert_true(fallback_getter.get() is Some(_))

  dyn_mounted_ref.val = None
  dead_mounted_ref.val = None
  ignore(host.close().unwrap())
  // Even BEFORE ext_scope is disposed, destroy_wire's fallback loop must have cleared bind_value_getter.
  assert_true(fallback_getter.get() is None)
  assert_true(fallback_entry.on_change.call("x") is None)
  assert_true(fallback_entry.on_input.call("x") is None)
  assert_false(fallback_entry.on_submit.run())
  ext_scope.dispose()
  assert_eq(core.editors.length(), 0)
  assert_false(root_reg.on_change.is_alive())
  assert_false(root_reg.on_input.is_alive())
  assert_false(root_reg.on_submit.is_alive())
  assert_true(root_reg.bind_value_getter.get() is None)
  assert_false(root_reg.bind_value_getter.is_alive())
  assert_true(root_reg.bind_value_effect.val is None)
  assert_eq(core.rt.diagnostics().active_custom_signals, 0)
  assert_true(host.diagnostics().is_all_strictly_clean())
  assert_eq(change_hits.val, 0)
  assert_eq(input_hits.val, 0)
  assert_eq(submit_hits.val, 0)
}

///|
test "wb rc-cleanup: RegisteredVirtualSync ScopedCell/ScopedAction clear on early dispose, dynamic scope dispose, and destroy_wire" {
  let show_dyn_ref : Ref[@delta.Atom[Bool]?] = Ref(None)
  let captured_core : Ref[AppCore?] = Ref(None)
  let early_list_ref : Ref[@virtual.VirtualList[Int32, Int32]?] = Ref(None)

  let root : (ViewCtx) -> Unit = ctx => {
    let show_dyn = ctx.atom(true)
    show_dyn_ref.val = Some(show_dyn)
    captured_core.val = Some(ctx.core)

    box(ctx)
    ..style(@layout.flex_column().with_size(@layout.px(360.0), @layout.px(240.0)))
    ..children(col => {
      let items1 = col.scope().with_scope(() => @delta.rx_list(col.runtime(), [1, 2]))
      let vl = virtual_list(
        col,
        items1,
        config=@virtual.VirtualListConfig::new(
          viewport_width=320.0,
          viewport_height=80.0,
        ),
        key_of=x => x,
        render_row=r => {
          let n = r.layout.create_node(
            style=@layout.block_style().with_height(@layout.px(24.0)),
            owner=r.scope,
          )
          ignore(r.layout.append_child(r.row_layout, n))
        },
        viewport_size=() => (col.viewport_width(), 80.0),
      ).unwrap()
      early_list_ref.val = Some(vl)

      col.mount_dynamic(() => show_dyn.get(), dyn_ctx => {
        let items2 = dyn_ctx
          .scope()
          .with_scope(() => @delta.rx_list(dyn_ctx.runtime(), [10, 20]))
        ignore(
          virtual_table(
            dyn_ctx,
            items2,
            columns=[@virtual.TableColumn::new(id="c0", width=160.0)],
            config=@virtual.VirtualTableConfig::new(
              viewport_width=320.0,
              viewport_height=80.0,
              header_height=24.0,
            ),
            key_of=x => x,
            render_cell=c => {
              let n = c.layout.create_node(
                style=@layout.block_style().with_height(@layout.px(24.0)),
                owner=c.scope,
              )
              ignore(c.layout.append_child(c.cell_layout, n))
            },
            viewport_size=() => (dyn_ctx.viewport_width(), 80.0),
          ).unwrap(),
        )
      })

      ignore(
        virtual_tree(
          col,
          roots=[@virtual.TreeNodeInput::new(key=1, data="root")],
          config=@virtual.VirtualTreeConfig::new(
            viewport_width=320.0,
            viewport_height=60.0,
          ),
          render_row=r => {
            let n = r.layout.create_node(
              style=@layout.block_style().with_height(@layout.px(24.0)),
              owner=r.scope,
            )
            ignore(r.layout.append_child(r.content_layout, n))
          },
          viewport_size=() => (col.viewport_width(), 60.0),
        ).unwrap(),
      )
    })
    .mount()
  }

  let host = VirtualHost::new(root, width=360.0, height=240.0)
  let core = captured_core.val.unwrap()
  let early_list = early_list_ref.val.unwrap()

  assert_eq(core.virtual_containers.length(), 3)
  let hooks_with_3 = host.app_session().diagnostics().registered_hooks
  let entry_list = core.virtual_containers[0]
  let entry_table = core.virtual_containers[1]
  let entry_tree = core.virtual_containers[2]
  assert_true(entry_list.sync_fn.is_alive())
  assert_true(entry_list.clear_target_fn.is_alive())
  assert_true(entry_table.sync_fn.is_alive())
  assert_true(entry_table.clear_target_fn.is_alive())
  assert_true(entry_tree.sync_fn.is_alive())
  assert_true(entry_tree.clear_target_fn.is_alive())

  // 1. Early manual dispose() of VirtualList removes entry & clears ScopedCell/ScopedAction immediately.
  early_list.dispose()
  early_list_ref.val = None
  assert_eq(core.virtual_containers.length(), 2)
  assert_eq(host.app_session().diagnostics().registered_hooks, hooks_with_3 - 1)
  assert_false(entry_list.sync_fn.is_alive())
  assert_true(entry_list.sync_fn.get() is None)
  assert_false(entry_list.clear_target_fn.is_alive())
  assert_false(entry_list.clear_target_fn.run())

  // Frame render after early dispose runs cleanly.
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())

  // 2. Dynamic scope unmount removes VirtualTable entry & clears ScopedCell/ScopedAction.
  show_dyn_ref.val.unwrap().set(false)
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  assert_eq(core.virtual_containers.length(), 1)
  assert_eq(host.app_session().diagnostics().registered_hooks, hooks_with_3 - 2)
  assert_false(entry_table.sync_fn.is_alive())
  assert_true(entry_table.sync_fn.get() is None)
  assert_false(entry_table.clear_target_fn.is_alive())
  assert_false(entry_table.clear_target_fn.run())

  // 3. Window close clears remaining VirtualTree entry via destroy_wire and leaves strictly clean.
  ignore(host.close().unwrap())
  assert_eq(core.virtual_containers.length(), 0)
  assert_false(entry_tree.sync_fn.is_alive())
  assert_true(entry_tree.sync_fn.get() is None)
  assert_false(entry_tree.clear_target_fn.is_alive())
  assert_false(entry_tree.clear_target_fn.run())
  let diag = host.diagnostics()
  assert_true(diag.is_all_strictly_clean())
  assert_eq(diag.pool_active_count, 0)
}

///|
test "wb array-retention: HookEntry/ProbeHookEntry/WorkspaceHookEntry Scoped* guards, dynamic scrub, and destroy_wire shrink_to_fit" {
  let captured_core : Ref[AppCore?] = Ref(None)
  let show_dyn_ref : Ref[@delta.Atom[Bool]?] = Ref(None)
  let dyn_hook_fired : Ref[Int32] = Ref(0)

  let root : (ViewCtx) -> Unit = ctx => {
    let show_dyn = ctx.atom(true)
    show_dyn_ref.val = Some(show_dyn)
    captured_core.val = Some(ctx.core)

    // Dead scope registration must be rejected for all 5 hook types.
    let dead_scope = ctx
      .runtime()
      .try_create_child_scope(owner=ctx.scope())
      .unwrap()
    dead_scope.dispose()
    ctx.core.register_pre_a11y_hook(dead_scope, () => dyn_hook_fired.val += 100)
    ctx.core.register_workspace_hook(dead_scope, (_a, _b, _c) => {
      dyn_hook_fired.val += 100
    })
    ctx.core.register_clear_hook(dead_scope, () => dyn_hook_fired.val += 100)
    ctx.core.register_visual_hook(dead_scope, () => dyn_hook_fired.val += 100)
    ctx.core.register_probe_hook(dead_scope, _s => dyn_hook_fired.val += 100)

    box(ctx)
    ..style(@layout.flex_column().with_size(@layout.px(320.0), @layout.px(200.0)))
    ..children(col => {
      col.mount_dynamic(() => show_dyn.get(), dyn_ctx => {
        for _i = 0; _i < 24; _i = _i + 1 {
          dyn_ctx.core.register_pre_a11y_hook(dyn_ctx.scope(), () => {
            dyn_hook_fired.val += 1
          })
        }
        dyn_ctx.core.register_workspace_hook(dyn_ctx.scope(), (_a, _b, _c) => {
          dyn_hook_fired.val += 1
        })
        dyn_ctx.core.register_clear_hook(dyn_ctx.scope(), () => {
          dyn_hook_fired.val += 1
        })
        dyn_ctx.core.register_visual_hook(dyn_ctx.scope(), () => {
          dyn_hook_fired.val += 1
        })
        dyn_ctx.core.register_probe_hook(dyn_ctx.scope(), _s => {
          dyn_hook_fired.val += 1
        })
      })
    })
    .mount()
  }

  let host = VirtualHost::new(root, width=320.0, height=200.0)
  let core = captured_core.val.unwrap()
  assert_eq(core.pre_a11y_hooks.length(), 24)
  assert_eq(core.workspace_hooks.length(), 1)
  assert_eq(core.clear_hooks.length(), 1)
  assert_eq(core.visual_hooks.length(), 1)
  assert_eq(core.probe_hooks.length(), 1)

  let pre_entry = core.pre_a11y_hooks[0]
  let ws_entry = core.workspace_hooks[0]
  let clr_entry = core.clear_hooks[0]
  let vis_entry = core.visual_hooks[0]
  let prb_entry = core.probe_hooks[0]
  assert_true(pre_entry.cb.is_alive())
  assert_true(ws_entry.cb.is_alive())
  assert_true(clr_entry.cb.is_alive())
  assert_true(vis_entry.cb.is_alive())
  assert_true(prb_entry.cb.is_alive())

  // Unmount dynamic child scope -> every Scoped* hook clears and all 5 arrays shrink to 0 capacity.
  show_dyn_ref.val.unwrap().set(false)
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  assert_eq(core.pre_a11y_hooks.length(), 0)
  assert_eq(core.pre_a11y_hooks.capacity(), 0)
  assert_eq(core.workspace_hooks.length(), 0)
  assert_eq(core.workspace_hooks.capacity(), 0)
  assert_eq(core.clear_hooks.length(), 0)
  assert_eq(core.clear_hooks.capacity(), 0)
  assert_eq(core.visual_hooks.length(), 0)
  assert_eq(core.visual_hooks.capacity(), 0)
  assert_eq(core.probe_hooks.length(), 0)
  assert_eq(core.probe_hooks.capacity(), 0)
  assert_false(pre_entry.cb.is_alive())
  assert_false(pre_entry.cb.run())
  assert_true(ws_entry.cb.get() is None)
  assert_false(clr_entry.cb.run())
  assert_false(vis_entry.cb.run())
  assert_true(prb_entry.cb.call(1) is None)

  // Verify drain_lifecycle_requests shrinks lifecycle_requests capacity to 0.
  assert_true(
    host.app_session().request_set_window_title("Title A"),
  )
  assert_eq(host.app_session().drain_lifecycle_requests().length(), 1)
  assert_eq(core.lifecycle_requests.length(), 0)
  assert_eq(core.lifecycle_requests.capacity(), 0)

  // Register hooks bound to an independent live external scope, then close window:
  // destroy_wire must clear their Scoped* callbacks BEFORE ext_scope is disposed and shrink all arrays.
  let ext_scope = core.rt.create_scope()
  core.register_pre_a11y_hook(ext_scope, () => ())
  core.register_workspace_hook(ext_scope, (_a, _b, _c) => ())
  core.register_clear_hook(ext_scope, () => ())
  core.register_visual_hook(ext_scope, () => ())
  core.register_probe_hook(ext_scope, _s => ())
  let ext_pre = core.pre_a11y_hooks[0]
  let ext_ws = core.workspace_hooks[0]
  let ext_clr = core.clear_hooks[0]
  let ext_vis = core.visual_hooks[0]
  let ext_prb = core.probe_hooks[0]

  ignore(host.close().unwrap())
  assert_false(ext_pre.cb.run())
  assert_true(ext_ws.cb.get() is None)
  assert_false(ext_clr.cb.run())
  assert_false(ext_vis.cb.run())
  assert_true(ext_prb.cb.call(1) is None)
  assert_eq(core.pre_a11y_hooks.capacity(), 0)
  assert_eq(core.workspace_hooks.capacity(), 0)
  assert_eq(core.clear_hooks.capacity(), 0)
  assert_eq(core.visual_hooks.capacity(), 0)
  assert_eq(core.probe_hooks.capacity(), 0)
  assert_eq(core.editors.capacity(), 0)
  assert_eq(core.overlay_layers.capacity(), 0)
  assert_eq(core.scroll_views.capacity(), 0)
  assert_eq(core.tooltips.capacity(), 0)
  assert_eq(core.virtual_containers.capacity(), 0)
  assert_eq(core.close_interceptors.capacity(), 0)
  assert_eq(core.child_popup_dismiss_handlers.capacity(), 0)
  assert_eq(core.user_timers.capacity(), 0)
  assert_eq(core.lifecycle_requests.capacity(), 0)
  assert_eq(core.captured_pointer_ids.capacity(), 0)

  // Post-dispose registration on a live external scope must be rejected by `self.disposed` guard.
  core.register_pre_a11y_hook(ext_scope, () => ())
  core.register_workspace_hook(ext_scope, (_a, _b, _c) => ())
  core.register_clear_hook(ext_scope, () => ())
  core.register_visual_hook(ext_scope, () => ())
  core.register_probe_hook(ext_scope, _s => ())
  assert_eq(core.pre_a11y_hooks.length(), 0)
  assert_eq(core.workspace_hooks.length(), 0)
  assert_eq(core.clear_hooks.length(), 0)
  assert_eq(core.visual_hooks.length(), 0)
  assert_eq(core.probe_hooks.length(), 0)

  ext_scope.dispose()
  assert_true(host.diagnostics().is_all_strictly_clean())
}
