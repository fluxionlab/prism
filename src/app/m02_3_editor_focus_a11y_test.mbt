///|
fn m02_3_snapshot_a11y(
  a11y : @a11y.A11yTree,
  node : @a11y.A11yNodeId,
) -> String {
  let (role_tag, name_str, id_str) = match a11y.published_snapshot(node) {
    Some(s) => (s.role.to_tag(), s.name, s.identifier)
    None => (-1, "", "")
  }
  let children = a11y.children(node)
  let parts : Array[String] = []
  for child in children {
    parts.push(m02_3_snapshot_a11y(a11y, child))
  }
  let children_str = parts.join(",")
  "R\{role_tag}(\{name_str}#\{id_str})[\{children_str}]"
}

///|
fn m02_3_a11y_name(a11y : @a11y.A11yTree, node : @a11y.A11yNodeId) -> String {
  match a11y.published_snapshot(node) {
    Some(s) => s.name
    None => ""
  }
}

///|
fn m02_3_a11y_id(a11y : @a11y.A11yTree, node : @a11y.A11yNodeId) -> String {
  match a11y.published_snapshot(node) {
    Some(s) => s.identifier
    None => ""
  }
}

///|
test "M-02.3 [2B-05]: MountedTextEditor::resync_bound_value syncs canonical value, protects active IME, and handles unbound/disposed" {
  let model_ref : Ref[@delta.Atom[String]?] = Ref(None)
  let ed_bound_ref : Ref[@app.MountedTextEditor?] = Ref(None)
  let ed_inline_ref : Ref[@app.MountedTextEditor?] = Ref(None)
  let ed_unbound_ref : Ref[@app.MountedTextEditor?] = Ref(None)
  let bound_changes : Array[String] = []
  let bound_inputs : Array[String] = []
  let inline_changes : Array[String] = []
  let getter_evals = Ref(0)
  let alt_model_ref : Ref[@delta.Atom[String]?] = Ref(None)

  let root : (@app.ViewCtx) -> Unit = ctx => {
    let model = ctx.atom("100")
    let alt_model = ctx.atom("200")
    let inline_model = ctx.atom("ok")
    model_ref.val = Some(model)
    alt_model_ref.val = Some(alt_model)

    @app.box(ctx)
    ..style(
      @layout.flex_column().with_size(@layout.px(320.0), @layout.px(240.0)),
    )
    ..children(col => {
      // Controlled editor: model rejects non-digits so atom stays "100".
      let ed1 = @app.text_editor(
          col,
          initial_text="100",
          config=@editor.EditorConfig::new(single_line=true),
          focused=true,
          a11y_name="BoundEd",
        )
        ..bind_value(() => {
          getter_evals.val = getter_evals.val + 1
          model.get()
        })
        ..on_input(s => bound_inputs.push(s))
        ..on_change(s => bound_changes.push(s))
        .handle()
      ed_bound_ref.val = Some(ed1)

      // Editor that resyncs inline inside on_change when rejecting forbidden text.
      let ed2_holder : Ref[@app.MountedTextEditor?] = Ref(None)
      let ed2 = @app.text_editor(
          col,
          initial_text="ok",
          config=@editor.EditorConfig::new(single_line=true),
          a11y_name="InlineEd",
        )
        ..bind_value(() => inline_model.get())
        ..on_change(s => {
          inline_changes.push(s)
          if s.contains("!") {
            match ed2_holder.val {
              Some(h) => ignore(h.resync_bound_value())
              None => ()
            }
          } else {
            inline_model.set(s)
          }
        })
        .handle()
      ed2_holder.val = Some(ed2)
      ed_inline_ref.val = Some(ed2)

      // Unbound editor (no bind_value).
      let ed3 = @app.text_editor(
          col,
          initial_text="free",
          config=@editor.EditorConfig::new(single_line=true),
          a11y_name="UnboundEd",
        )
        .handle()
      ed_unbound_ref.val = Some(ed3)
    })
    .mount()
  }

  let host = @app.VirtualHost::new(root, width=320.0, height=240.0)
  let session = host.app_session()
  ignore(host.render_frame().unwrap())

  let ed1 = ed_bound_ref.val.unwrap()
  let ed2 = ed_inline_ref.val.unwrap()
  let ed3 = ed_unbound_ref.val.unwrap()
  let model = model_ref.val.unwrap()
  let alt_model = alt_model_ref.val.unwrap()

  assert_eq(ed1.view.state().committed_text(), "100")
  assert_eq(ed1.view.state().display_text(), "100")

  // 1. Unbound editor returns false and leaves text intact.
  assert_false(ed3.resync_bound_value())
  assert_eq(ed3.view.state().display_text(), "free")

  // 2. User types "x" into ed1; model stays "100" so reactive autorun does NOT re-run.
  ignore(host.send_event(m02_char_down("x")).unwrap())
  ignore(host.render_frame().unwrap())
  assert_eq(ed1.view.state().display_text(), "100x")
  assert_eq(bound_changes, ["100x"])
  assert_eq(bound_inputs, ["100x"])
  model.set("100") // same canonical value -> no autorun trigger
  ignore(host.render_frame().unwrap())
  assert_eq(ed1.view.state().display_text(), "100x")

  // resync_bound_value resets display/committed text to "100" without firing on_change/on_input.
  let evals_before = getter_evals.val
  assert_true(ed1.resync_bound_value())
  assert_eq(getter_evals.val, evals_before + 1)
  assert_eq(ed1.view.state().committed_text(), "100")
  assert_eq(ed1.view.state().display_text(), "100")
  assert_eq(bound_changes, ["100x"])
  assert_eq(bound_inputs, ["100x"])
  ignore(host.render_frame().unwrap())

  // Calling resync_bound_value when already in sync still returns true and stays clean.
  assert_true(ed1.resync_bound_value())
  assert_eq(ed1.view.state().display_text(), "100")

  // 3. Active IME composition: resync_bound_value MUST return false and NOT disrupt marked text.
  ed1.view.set_marked_text("nihao", 5, 5)
  assert_true(ed1.view.state().has_marked_text())
  assert_eq(ed1.view.state().display_text(), "100nihao")
  let evals_during_ime = getter_evals.val
  assert_false(ed1.resync_bound_value())
  assert_eq(getter_evals.val, evals_during_ime)
  assert_true(ed1.view.state().has_marked_text())
  assert_eq(ed1.view.state().display_text(), "100nihao")

  // Commit IME ("100你好") -> model still "100" -> resync_bound_value now succeeds!
  ignore(ed1.view.commit_composition(text="你好"))
  assert_false(ed1.view.state().has_marked_text())
  assert_eq(ed1.view.state().display_text(), "100你好")
  assert_true(ed1.resync_bound_value())
  assert_eq(ed1.view.state().display_text(), "100")
  assert_eq(ed1.view.state().committed_text(), "100")

  // 4. Replacing bind_value updates the getter evaluated by resync_bound_value.
  ed1.bind_value(() => alt_model.get())
  ignore(host.render_frame().unwrap())
  assert_eq(ed1.view.state().display_text(), "200")
  ignore(ed1.view.insert_text("zzz"))
  assert_eq(ed1.view.state().display_text(), "200zzz")
  assert_true(ed1.resync_bound_value())
  assert_eq(ed1.view.state().display_text(), "200")

  // 5. Inline resync inside on_change cleanly rejects forbidden input without recursion.
  assert_true(session.focus_manager().focus(ed2.focus_id))
  ignore(host.send_event(m02_char_down("!")).unwrap())
  ignore(host.render_frame().unwrap())
  assert_eq(inline_changes, ["ok!"])
  assert_eq(ed2.view.state().committed_text(), "ok")
  assert_eq(ed2.view.state().display_text(), "ok")

  // 6. Disposed editor returns false safely.
  ed1.dispose()
  assert_false(ed1.resync_bound_value())

  ignore(host.close().unwrap())
  assert_true(session.diagnostics().is_strictly_clean())
}

///|
test "M-02.3 [2B-05] [R-04]: MountedTextEditor::dispose and TextEditorView::dispose are bidirectionally idempotent with zero orphans and intact sibling dynamic slot offsets" {
  let ed1_ref : Ref[@app.MountedTextEditor?] = Ref(None)
  let ed2_ref : Ref[@app.MountedTextEditor?] = Ref(None)
  let ed3_ref : Ref[@app.MountedTextEditor?] = Ref(None)
  let list_ref : Ref[@delta.RxList[String]?] = Ref(None)
  let key_ref : Ref[@delta.Atom[Int32]?] = Ref(None)
  let show_ed3_ref : Ref[@delta.Atom[Bool]?] = Ref(None)
  let container_ref : Ref[@app.BoxBuilder?] = Ref(None)
  let prefix_btn_ref : Ref[@app.ButtonBuilder?] = Ref(None)
  let suffix_btn_ref : Ref[@app.ButtonBuilder?] = Ref(None)
  let model1_ref : Ref[@delta.Atom[String]?] = Ref(None)
  let model2_ref : Ref[@delta.Atom[String]?] = Ref(None)
  let secure1_ref : Ref[@delta.Atom[Bool]?] = Ref(None)
  let ed1_focus_events : Array[Bool] = []
  let ed2_focus_events : Array[Bool] = []

  let root : (@app.ViewCtx) -> Unit = ctx => {
    let items = @delta.RxList::new(ctx.runtime(), ["A", "B"])
    let keyed = ctx.atom(1)
    let show_ed3 = ctx.atom(false)
    let m1 = ctx.atom("ed1")
    let m2 = ctx.atom("ed2")
    let sec1 = ctx.atom(false)
    list_ref.val = Some(items)
    key_ref.val = Some(keyed)
    show_ed3_ref.val = Some(show_ed3)
    model1_ref.val = Some(m1)
    model2_ref.val = Some(m2)
    secure1_ref.val = Some(sec1)

    let cont = @app.box(ctx)
      ..style(
        @layout.flex_column().with_size(@layout.px(360.0), @layout.px(300.0)),
      )
      ..a11y(role=@a11y.A11yRole::Group, name="Container")
      ..children(col => {
        let p0 = @app.button(col, () => "P0")
          ..focusable(key="p0")
          ..a11y(name="P0")
          .handle()
        prefix_btn_ref.val = Some(p0)

        let ed1 = @app.text_editor(
            col,
            initial_text="ed1",
            focused=true,
            a11y_name="Ed1",
          )
          ..bind_value(() => m1.get())
          ..bind_secure(() => sec1.get())
          ..bind_style(() => @editor.EditorViewStyle::default())
          ..on_change(_s => ())
          ..on_input(_s => ())
          ..on_submit(() => ())
          ..on_focus(f => ed1_focus_events.push(f))
          ..on_key(_k => ())
          .handle()
        ed1_ref.val = Some(ed1)

        let ed2 = @app.text_editor(col, initial_text="ed2", a11y_name="Ed2")
          ..bind_value(() => m2.get())
          ..bind_secure(() => false)
          ..bind_style(() => @editor.EditorViewStyle::default())
          ..on_change(_s => ())
          ..on_input(_s => ())
          ..on_submit(() => ())
          ..on_focus(f => ed2_focus_events.push(f))
          ..on_key(_k => ())
          .handle()
        ed2_ref.val = Some(ed2)

        col.for_each(items, key_of=k => k, render_item=(ic, item, _idx) => {
          @app.text(ic, () => item.get())..a11y(name=item.peek()).mount()
        })

        col.mount_keyed(() => keyed.get(), (kc, k) => {
          @app.text(kc, () => "K\{k}")..a11y(name="K\{k}").mount()
        })

        col.mount_dynamic(() => show_ed3.get(), dc => {
          let ed3 = @app.text_editor(dc, initial_text="ed3", a11y_name="Ed3")
            ..bind_value(() => "ed3")
            .handle()
          ed3_ref.val = Some(ed3)
        })

        let s0 = @app.button(col, () => "S0")
          ..focusable(key="s0")
          ..a11y(name="S0")
          .handle()
        suffix_btn_ref.val = Some(s0)
      })
      .handle()
    container_ref.val = Some(cont)
  }

  let host = @app.VirtualHost::new(root, width=360.0, height=300.0)
  let session = host.app_session()
  ignore(host.render_frame().unwrap())

  let cont = container_ref.val.unwrap()
  let ed1 = ed1_ref.val.unwrap()
  let ed2 = ed2_ref.val.unwrap()
  let items = list_ref.val.unwrap()
  let keyed = key_ref.val.unwrap()
  let show_ed3 = show_ed3_ref.val.unwrap()
  let p0 = prefix_btn_ref.val.unwrap()
  let s0 = suffix_btn_ref.val.unwrap()
  let focus = session.focus_manager()
  let a11y = session.a11y_tree()
  let layout = session.layout_engine()
  let scene = session.scene_graph()

  let a11y_child_names = () => {
    let names : Array[String] = []
    for cid in a11y.children(cont.a11y_node()) {
      names.push(m02_3_a11y_name(a11y, cid))
    }
    names
  }

  assert_eq(a11y_child_names(), ["P0", "Ed1", "Ed2", "A", "B", "K1", "S0"])
  assert_eq(layout.children(cont.layout_node()).length(), 7)
  assert_eq(scene.children(cont.scene_node()).length(), 7)
  assert_eq(focus.focused(), Some(ed1.focus_id))

  // Path A: Dispose via MountedTextEditor::dispose() first.
  ed1.dispose()
  // Idempotent repeated calls in both directions.
  ed1.dispose()
  ed1.view.dispose()
  assert_false(ed1.view.is_alive())
  assert_true(ed1.view.diagnostics().is_clean())
  assert_false(focus.is_alive(ed1.focus_id))
  assert_false(a11y.is_alive(ed1.a11y_id))
  assert_true(focus.focused() != Some(ed1.focus_id))
  // Mutating bound atoms after disposal must be a safe no-op.
  model1_ref.val.unwrap().set("after-dispose")
  secure1_ref.val.unwrap().set(true)

  // Mutate sibling for_each & mount_keyed -> slot offsets must be exact!
  items.unshift("Z0")
  items.push("C")
  keyed.set(2)
  ignore(host.render_frame().unwrap())
  assert_eq(a11y_child_names(), ["P0", "Ed2", "Z0", "A", "B", "C", "K2", "S0"])
  assert_eq(layout.children(cont.layout_node()).length(), 8)
  assert_eq(scene.children(cont.scene_node()).length(), 8)
  assert_eq(layout.children(cont.layout_node())[0], p0.layout_node())
  assert_eq(layout.children(cont.layout_node())[1], ed2.view.layout_box())
  assert_eq(layout.children(cont.layout_node())[7], s0.layout_node())

  // Path B: Focus ed2, then dispose via TextEditorView::dispose() directly!
  assert_true(focus.focus(ed2.focus_id))
  assert_eq(focus.focused(), Some(ed2.focus_id))
  ed2.view.dispose()
  // Idempotent repeated calls in both directions.
  ed2.view.dispose()
  ed2.dispose()
  assert_false(ed2.view.is_alive())
  assert_true(ed2.view.diagnostics().is_clean())
  assert_false(focus.is_alive(ed2.focus_id))
  assert_false(a11y.is_alive(ed2.a11y_id))
  assert_true(focus.focused() != Some(ed2.focus_id))
  model2_ref.val.unwrap().set("after-view-dispose")

  // Mutate sibling for_each & mount_keyed again -> zero offset corruption!
  ignore(items.splice(1, 1)) // removes "A"
  items.unshift("Head")
  keyed.set(3)
  ignore(host.render_frame().unwrap())
  assert_eq(a11y_child_names(), ["P0", "Head", "Z0", "B", "C", "K3", "S0"])
  assert_eq(layout.children(cont.layout_node()).length(), 7)
  assert_eq(scene.children(cont.scene_node()).length(), 7)
  assert_eq(layout.children(cont.layout_node())[0], p0.layout_node())
  assert_eq(layout.children(cont.layout_node())[6], s0.layout_node())

  // Path C: Parent scope disposal via mount_dynamic unmount returns counts to baseline.
  let base_focus_nodes = focus.diagnostics().active_nodes
  let base_a11y_nodes = a11y.diagnostics().active_nodes
  show_ed3.set(true)
  ignore(host.render_frame().unwrap())
  let ed3 = ed3_ref.val.unwrap()
  assert_true(ed3.view.is_alive())
  assert_true(focus.is_alive(ed3.focus_id))
  assert_true(a11y.is_alive(ed3.a11y_id))
  assert_eq(a11y_child_names(), [
    "P0", "Head", "Z0", "B", "C", "K3", "Ed3", "S0",
  ])

  show_ed3.set(false)
  ignore(host.render_frame().unwrap())
  assert_false(ed3.view.is_alive())
  assert_true(ed3.view.diagnostics().is_clean())
  assert_false(focus.is_alive(ed3.focus_id))
  assert_false(a11y.is_alive(ed3.a11y_id))
  assert_eq(focus.diagnostics().active_nodes, base_focus_nodes)
  assert_eq(a11y.diagnostics().active_nodes, base_a11y_nodes)
  assert_eq(a11y_child_names(), ["P0", "Head", "Z0", "B", "C", "K3", "S0"])

  ignore(host.close().unwrap())
  assert_true(session.diagnostics().is_strictly_clean())
}

///|
test "M-02.3 [2B-06]: render_frame_wire coalesces focus fallback across multiple independent dynamic and keyed slots in the same frame" {
  let tab_ref : Ref[@delta.Atom[Int32]?] = Ref(None)
  let show_pair_ref : Ref[@delta.Atom[Bool]?] = Ref(None)
  let keyed_step_ref : Ref[@delta.Atom[Int32]?] = Ref(None)
  let panel_focus_ref : Ref[@focus.FocusId] = Ref(@focus.FocusId::none())
  let ed_a_focus_ref : Ref[@focus.FocusId] = Ref(@focus.FocusId::none())
  let ed_b_focus_ref : Ref[@focus.FocusId] = Ref(@focus.FocusId::none())
  let pair_n1_ref : Ref[@focus.FocusId] = Ref(@focus.FocusId::none())
  let pair_n2_ref : Ref[@focus.FocusId] = Ref(@focus.FocusId::none())
  let keyed_a1_ref : Ref[@focus.FocusId] = Ref(@focus.FocusId::none())
  let keyed_b2_ref : Ref[@focus.FocusId] = Ref(@focus.FocusId::none())
  let transitions : Array[
    (@focus.FocusId?, @focus.FocusId?, @focus.FocusReason),
  ] = []

  let root : (@app.ViewCtx) -> Unit = ctx => {
    let tab = ctx.atom(0)
    let show_pair = ctx.atom(false)
    let keyed_step = ctx.atom(0)
    tab_ref.val = Some(tab)
    show_pair_ref.val = Some(show_pair)
    keyed_step_ref.val = Some(keyed_step)

    ignore(
      ctx
      .focus_manager()
      .on_focus_change(
        ev => transitions.push((ev.previous, ev.current, ev.reason)),
        scope=ctx.scope(),
      ),
    )

    let panel = @app.box(ctx)
      ..style(
        @layout.flex_column().with_size(@layout.px(320.0), @layout.px(240.0)),
      )
      ..focusable(true)
      ..tab_index(-1)
      ..children(col => {
        // Scenario 3A: Two independent sibling mount_dynamic slots.
        col.mount_dynamic(() => tab.get() == 0, d1 => {
          let ed_a = @app.text_editor(d1, initial_text="A", focused=true).handle()
          ed_a_focus_ref.val = ed_a.focus_id
        })
        col.mount_dynamic(() => tab.get() == 1, d2 => {
          let ed_b = @app.text_editor(d2, initial_text="B", focused=true).handle()
          ed_b_focus_ref.val = ed_b.focus_id
        })

        // Scenario 3B: Two independent sibling slots where slot 1's explicit fallback
        // lives inside slot 2 and BOTH unmount in the same frame.
        col.mount_dynamic(() => show_pair.get(), d_fb => {
          let n2 = d_fb.register_focus_node(focusable=true, key="n2")
          pair_n2_ref.val = n2
        })
        col.mount_dynamic(() => show_pair.get(), d_src => {
          let n1 = d_src.register_focus_node(
            focusable=true,
            fallback=pair_n2_ref.val,
            key="n1",
          )
          pair_n1_ref.val = n1
          ignore(d_src.focus_manager().focus(n1))
        })

        // Scenario 3C: Two independent sibling mount_keyed slots switching together.
        col.mount_keyed(() => keyed_step.get(), (k1, step) => {
          if step == 1 {
            let fid = k1.register_focus_node(focusable=true, key="ka1")
            keyed_a1_ref.val = fid
            ignore(k1.focus_manager().focus(fid))
          }
        })
        col.mount_keyed(() => keyed_step.get(), (k2, step) => {
          if step == 2 {
            let fid = k2.register_focus_node(focusable=true, key="kb2")
            keyed_b2_ref.val = fid
            ignore(k2.focus_manager().focus(fid))
          }
        })
      })
      .handle()
    panel_focus_ref.val = panel.focus_group()
  }

  let host = @app.VirtualHost::new(root, width=320.0, height=240.0)
  let session = host.app_session()
  ignore(host.render_frame().unwrap())

  let focus = session.focus_manager()
  let panel_fid = panel_focus_ref.val
  let ed_a_fid = ed_a_focus_ref.val
  assert_eq(focus.focused(), Some(ed_a_fid))

  // Scenario 3A: Switch tab 0 -> 1 in a single frame.
  // Slot 1 unmounts ed_a and Slot 2 mounts & focuses ed_b in the same flush.
  // Must transition directly ed_a -> ed_b with ZERO intermediate fallback to panel_fid or None!
  transitions.clear()
  tab_ref.val.unwrap().set(1)
  ignore(host.render_frame().unwrap())
  let ed_b_fid = ed_b_focus_ref.val
  assert_eq(focus.focused(), Some(ed_b_fid))
  assert_eq(transitions, [
    (Some(ed_a_fid), Some(ed_b_fid), @focus.FocusReason::Programmatic),
  ])

  // Scenario 3B: Mount pair (n1 with fallback=n2), then unmount BOTH slots in the same frame.
  // Must settle ONCE directly to surviving ancestor panel_fid without momentarily focusing dying n2!
  show_pair_ref.val.unwrap().set(true)
  ignore(host.render_frame().unwrap())
  let n1_fid = pair_n1_ref.val
  let n2_fid = pair_n2_ref.val
  assert_eq(focus.focused(), Some(n1_fid))
  assert_true(focus.is_alive(n2_fid))

  transitions.clear()
  show_pair_ref.val.unwrap().set(false)
  ignore(host.render_frame().unwrap())
  assert_false(focus.is_alive(n1_fid))
  assert_false(focus.is_alive(n2_fid))
  assert_eq(focus.focused(), Some(panel_fid))
  assert_eq(transitions, [
    (Some(n1_fid), Some(panel_fid), @focus.FocusReason::NodeRemoved),
  ])

  // Scenario 3C: Two independent mount_keyed slots switch step 1 -> 2 in the same frame.
  keyed_step_ref.val.unwrap().set(1)
  ignore(host.render_frame().unwrap())
  let ka1_fid = keyed_a1_ref.val
  assert_eq(focus.focused(), Some(ka1_fid))

  transitions.clear()
  keyed_step_ref.val.unwrap().set(2)
  ignore(host.render_frame().unwrap())
  let kb2_fid = keyed_b2_ref.val
  assert_eq(focus.focused(), Some(kb2_fid))
  assert_eq(transitions, [
    (Some(ka1_fid), Some(kb2_fid), @focus.FocusReason::Programmatic),
  ])

  ignore(host.close().unwrap())
  assert_true(session.diagnostics().is_strictly_clean())
}

///|
test "M-02.3 [PRISM-P2-02]: BoxBuilder::a11y before vs after children produces isomorphic a11y trees across static, pass-through, nested, and dynamic slots" {
  let build_tree = (
    reversed : Bool,
    dyn_ref : Ref[@delta.Atom[Bool]?],
    list_ref : Ref[@delta.RxList[String]?],
    keyed_ref : Ref[@delta.Atom[String]?],
    opt_ref : Ref[@delta.Atom[String?]?],
  ) => {
    let root : (@app.ViewCtx) -> Unit = ctx => {
      let show_dyn = ctx.atom(false)
      let list = @delta.RxList::new(ctx.runtime(), ["k1", "k2"])
      let keyed = ctx.atom("m1")
      let opt : @delta.Atom[String?] = ctx.atom(None)
      dyn_ref.val = Some(show_dyn)
      list_ref.val = Some(list)
      keyed_ref.val = Some(keyed)
      opt_ref.val = Some(opt)

      let populate_panel : (@app.ViewCtx) -> Unit = col => {
        @app.text(col, () => "T1")..a11y(name="T1").mount()

        // Pass-through box (NO .a11y()) containing static + all 4 dynamic slot kinds.
        @app.box(col)
        ..children(pt => {
          @app.button(pt, () => "B1")..a11y(name="B1").mount()
          pt.mount_dynamic(() => show_dyn.get(), dc => {
            @app.text(dc, () => "Dyn")..a11y(name="Dyn").mount()
          })
          pt.for_each(list, key_of=k => k, render_item=(ic, item, _idx) => {
            @app.text(ic, () => item.get())..a11y(name=item.peek()).mount()
          })
          pt.mount_keyed(() => keyed.get(), (kc, k) => {
            @app.text(kc, () => k)..a11y(name="Key:\{k}").mount()
          })
          pt.mount_when_some(() => opt.get(), (wc, v) => {
            @app.text(wc, () => v)..a11y(name="Opt:\{v}").mount()
          })
        })
        .mount()

        // Nested box WITH its own .a11y() containing a text_editor.
        if reversed {
          @app.box(col)
          ..children(inner => {
            @app.text_editor(inner, initial_text="hi", a11y_name="InnerEd").mount()
          })
          ..a11y(role=@a11y.A11yRole::Dialog, name="InnerRegion")
          .mount()
        } else {
          @app.box(col)
          ..a11y(role=@a11y.A11yRole::Dialog, name="InnerRegion")
          ..children(inner => {
            @app.text_editor(inner, initial_text="hi", a11y_name="InnerEd").mount()
          })
          .mount()
        }

        @app.text(col, () => "T_end")..a11y(name="T_end").mount()
      }

      @app.text(ctx, () => "Prefix")..a11y(name="Prefix").mount()
      if reversed {
        @app.box(ctx)
        ..style(
          @layout.flex_column().with_size(@layout.px(320.0), @layout.px(240.0)),
        )
        ..children(populate_panel)
        ..a11y(role=@a11y.A11yRole::Group, name="Panel")
        .mount()
      } else {
        @app.box(ctx)
        ..style(
          @layout.flex_column().with_size(@layout.px(320.0), @layout.px(240.0)),
        )
        ..a11y(role=@a11y.A11yRole::Group, name="Panel")
        ..children(populate_panel)
        .mount()
      }
      @app.text(ctx, () => "Suffix")..a11y(name="Suffix").mount()
    }
    @app.VirtualHost::new(root, width=320.0, height=240.0)
  }

  let dyn_a : Ref[@delta.Atom[Bool]?] = Ref(None)
  let list_a : Ref[@delta.RxList[String]?] = Ref(None)
  let keyed_a : Ref[@delta.Atom[String]?] = Ref(None)
  let opt_a : Ref[@delta.Atom[String?]?] = Ref(None)

  let dyn_b : Ref[@delta.Atom[Bool]?] = Ref(None)
  let list_b : Ref[@delta.RxList[String]?] = Ref(None)
  let keyed_b : Ref[@delta.Atom[String]?] = Ref(None)
  let opt_b : Ref[@delta.Atom[String?]?] = Ref(None)

  let host_a = build_tree(false, dyn_a, list_a, keyed_a, opt_a)
  let host_b = build_tree(true, dyn_b, list_b, keyed_b, opt_b)
  let sess_a = host_a.app_session()
  let sess_b = host_b.app_session()

  let snap = (s : @app.AppSession) => {
    let a = s.a11y_tree()
    m02_3_snapshot_a11y(a, a.root_id())
  }

  // 1. Initial render: both trees must be 100% isomorphic!
  ignore(host_a.render_frame().unwrap())
  ignore(host_b.render_frame().unwrap())
  assert_eq(snap(sess_b), snap(sess_a))
  // Verify Panel sits cleanly between Prefix and Suffix under Root,
  // and none of Panel's children escaped to Root.
  let root_children_b = sess_b.a11y_tree().children(sess_b.a11y_tree().root_id())
  assert_eq(root_children_b.length(), 3)

  // 2. Dynamic mounts, inserts, reorders, and key switches inside pass-through box.
  dyn_a.val.unwrap().set(true)
  dyn_b.val.unwrap().set(true)
  list_a.val.unwrap().unshift("k0")
  list_b.val.unwrap().unshift("k0")
  list_a.val.unwrap().reposition(2, 1) // ["k0", "k2", "k1"]
  list_b.val.unwrap().reposition(2, 1)
  keyed_a.val.unwrap().set("m2")
  keyed_b.val.unwrap().set("m2")
  opt_a.val.unwrap().set(Some("w1"))
  opt_b.val.unwrap().set(Some("w1"))
  ignore(host_a.render_frame().unwrap())
  ignore(host_b.render_frame().unwrap())
  assert_eq(snap(sess_b), snap(sess_a))

  // 3. Dynamic unmounts and removals.
  dyn_a.val.unwrap().set(false)
  dyn_b.val.unwrap().set(false)
  ignore(list_a.val.unwrap().splice(1, 1)) // ["k0", "k1"]
  ignore(list_b.val.unwrap().splice(1, 1))
  opt_a.val.unwrap().set(None)
  opt_b.val.unwrap().set(None)
  ignore(host_a.render_frame().unwrap())
  ignore(host_b.render_frame().unwrap())
  assert_eq(snap(sess_b), snap(sess_a))

  // 4. Re-declaring a11y after a11y_id + children preserves all children without losing them.
  let redecl_host = @app.VirtualHost::new(
    ctx => {
      @app.box(ctx).a11y_id("panel-id")
      ..children(c => {
        @app.text(c, () => "ChildA")..a11y(name="ChildA").mount()
        @app.text(c, () => "ChildB")..a11y(name="ChildB").mount()
      })
      ..a11y(role=@a11y.A11yRole::Group, name="RenamedPanel")
      .mount()
    },
    width=200.0,
    height=100.0,
  )
  ignore(redecl_host.render_frame().unwrap())
  let redecl_a11y = redecl_host.app_session().a11y_tree()
  let redecl_root_children = redecl_a11y.children(redecl_a11y.root_id())
  assert_eq(redecl_root_children.length(), 1)
  let panel_aid = redecl_root_children[0]
  assert_eq(m02_3_a11y_name(redecl_a11y, panel_aid), "RenamedPanel")
  assert_eq(m02_3_a11y_id(redecl_a11y, panel_aid), "panel-id")
  let panel_kids = redecl_a11y.children(panel_aid)
  assert_eq(panel_kids.length(), 2)
  assert_eq(m02_3_a11y_name(redecl_a11y, panel_kids[0]), "ChildA")
  assert_eq(m02_3_a11y_name(redecl_a11y, panel_kids[1]), "ChildB")

  ignore(redecl_host.close().unwrap())
  assert_true(redecl_host.app_session().diagnostics().is_strictly_clean())
  ignore(host_a.close().unwrap())
  assert_true(sess_a.diagnostics().is_strictly_clean())
  ignore(host_b.close().unwrap())
  assert_true(sess_b.diagnostics().is_strictly_clean())
}
