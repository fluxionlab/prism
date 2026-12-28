///|
test "DEF-01: VirtualList and VirtualTree scrolling via child_ctx keep slot_roots bounded and return to baseline on unmount" {
  let show_list_ref : Ref[@delta.Atom[Bool]?] = Ref(None)
  let show_tree_ref : Ref[@delta.Atom[Bool]?] = Ref(None)
  let vlist_ref : Ref[@virtual.VirtualList[Int32, Int32]?] = Ref(None)
  let vtree_ref : Ref[@virtual.VirtualTree[Int32, Int32]?] = Ref(None)

  let root : (ViewCtx) -> Unit = ctx => {
    let show_list = ctx.atom(false)
    let show_tree = ctx.atom(false)
    show_list_ref.val = Some(show_list)
    show_tree_ref.val = Some(show_tree)

    let raw_items : Array[Int32] = []
    for i = 0; i < 200; i = i + 1 {
      raw_items.push(i)
    }
    let list_items = @delta.RxList::new(ctx.runtime(), raw_items)

    let tree_children : Array[@virtual.TreeNodeInput[Int32, Int32]] = []
    for i = 1; i <= 120; i = i + 1 {
      tree_children.push(@virtual.TreeNodeInput::new(key=i, data=i))
    }
    let tree_roots : Array[@virtual.TreeNodeInput[Int32, Int32]] = [
      @virtual.TreeNodeInput::new(
        key=0,
        data=0,
        expanded=true,
        children=tree_children,
      ),
    ]

    box(ctx)
    ..style(@layout.flex_column().with_size(@layout.px(320.0), @layout.px(240.0)))
    ..children(col => {
      col.mount_dynamic(() => show_list.get(), dctx => {
        let vl = virtual_list(
          dctx,
          list_items,
          config=@virtual.VirtualListConfig::new(
            viewport_width=300.0,
            viewport_height=100.0,
            default_row_height=20.0,
            overscan=1,
          ),
          key_of=i => i,
          render_row=row => {
            let rctx = dctx.child_ctx(
              layout_parent=row.row_layout,
              scene_parent=row.row_scene,
              scope=row.scope,
            )
            text(rctx, () => row.key.to_string()).mount()
          },
        ).unwrap()
        vlist_ref.val = Some(vl)
      })
      col.mount_dynamic(() => show_tree.get(), dctx => {
        let vt = virtual_tree(
          dctx,
          roots=tree_roots,
          config=@virtual.VirtualTreeConfig::new(
            viewport_width=300.0,
            viewport_height=100.0,
            default_row_height=20.0,
            overscan=1,
          ),
          render_row=row => {
            let rctx = dctx.child_ctx(
              layout_parent=row.content_layout,
              scene_parent=row.content_scene,
              scope=row.scope,
            )
            text(rctx, () => row.key.to_string()).mount()
          },
        ).unwrap()
        vtree_ref.val = Some(vt)
      })
    })
    .mount()
  }

  let host = VirtualHost::new(root, width=320.0, height=240.0)
  let session = host.app_session()
  let core = session.core
  ignore(host.render_frame().unwrap())

  let base_layout_roots = core.layout_slot_roots.length()
  let base_scene_roots = core.scene_slot_roots.length()
  let base_a11y_roots = core.a11y_slot_roots.length()

  // 1) Mount VirtualList and scroll 35 steps (recycling ~175 rows).
  show_list_ref.val.unwrap().set(true)
  ignore(host.render_frame().unwrap())
  let vl = vlist_ref.val.unwrap()
  for step = 1; step <= 35; step = step + 1 {
    ignore(vl.set_scroll_y(step.to_double() * 100.0))
    ignore(host.render_frame().unwrap())
  }
  let live_rows = vl.mounted_count()
  assert_true(live_rows <= 12)
  assert_true(core.layout_slot_roots.length() <= base_layout_roots + live_rows + 2)
  assert_true(core.scene_slot_roots.length() <= base_scene_roots + live_rows + 2)

  // Unmount VirtualList -> slot roots must return strictly to baseline.
  show_list_ref.val.unwrap().set(false)
  ignore(host.render_frame().unwrap())
  assert_eq(core.layout_slot_roots.length(), base_layout_roots)
  assert_eq(core.scene_slot_roots.length(), base_scene_roots)
  assert_eq(core.a11y_slot_roots.length(), base_a11y_roots)

  // 2) Mount VirtualTree, scroll 20 steps, collapse/expand, then unmount.
  show_tree_ref.val.unwrap().set(true)
  ignore(host.render_frame().unwrap())
  let vt = vtree_ref.val.unwrap()
  for step = 1; step <= 20; step = step + 1 {
    ignore(vt.set_scroll_y(step.to_double() * 80.0))
    ignore(host.render_frame().unwrap())
  }
  let live_tree_rows = vt.mounted_count()
  assert_true(
    core.layout_slot_roots.length() <= base_layout_roots + live_tree_rows + 2,
  )
  assert_true(
    core.scene_slot_roots.length() <= base_scene_roots + live_tree_rows + 2,
  )
  assert_eq(vt.collapse(0), Ok(true))
  ignore(host.render_frame().unwrap())
  assert_true(core.layout_slot_roots.length() <= base_layout_roots + 3)
  assert_true(core.scene_slot_roots.length() <= base_scene_roots + 3)

  show_tree_ref.val.unwrap().set(false)
  ignore(host.render_frame().unwrap())
  assert_eq(core.layout_slot_roots.length(), base_layout_roots)
  assert_eq(core.scene_slot_roots.length(), base_scene_roots)
  assert_eq(core.a11y_slot_roots.length(), base_a11y_roots)

  ignore(host.close().unwrap())
  assert_eq(core.layout_slot_roots.length(), 0)
  assert_eq(core.scene_slot_roots.length(), 0)
  assert_eq(core.a11y_slot_roots.length(), 0)
  assert_true(session.diagnostics().is_strictly_clean())
}

///|
test "DEF-01: repeated mount_dynamic with register_a11y, with_a11y_parent, child_ctx(a11y_parent), and builder a11y returns slot_roots to baseline" {
  let show_ref : Ref[@delta.Atom[Bool]?] = Ref(None)

  let root : (ViewCtx) -> Unit = ctx => {
    let show = ctx.atom(false)
    show_ref.val = Some(show)

    box(ctx)
    ..style(@layout.flex_column().with_size(@layout.px(320.0), @layout.px(240.0)))
    ..children(col => {
      col.mount_dynamic(() => show.get(), dctx => {
        // Path A: register_a11y + with_a11y_parent
        let custom_a11y = dctx.register_a11y(
          @a11y.A11yNodeOptions::new(@a11y.A11yRole::Group, name="dyn-a11y"),
        )
        let sub_a = dctx.with_a11y_parent(custom_a11y)
        button(sub_a, () => "B1")..a11y(name="b1").mount()

        // Path B: child_ctx with explicit a11y_parent targeting a TextBuilder::a11y node
        let lbl = text(dctx, () => "lbl")..a11y(name="lbl").handle()
        let sub_b = dctx.child_ctx(
          layout_parent=dctx.parent_layout,
          scene_parent=dctx.parent_scene,
          a11y_parent=lbl.a11y_node(),
        )
        text(sub_b, () => "nested")..a11y(name="nested").mount()

        // Path C: BoxBuilder::a11y with nested child
        box(dctx)
        ..a11y(role=@a11y.A11yRole::Group, name="box-a11y")
        ..children(inner => {
          button(inner, () => "B2")..a11y(name="b2").mount()
        })
        .mount()
      })
    })
    .mount()
  }

  let host = VirtualHost::new(root, width=320.0, height=240.0)
  let session = host.app_session()
  let core = session.core
  ignore(host.render_frame().unwrap())

  let base_layout = core.layout_slot_roots.length()
  let base_scene = core.scene_slot_roots.length()
  let base_a11y = core.a11y_slot_roots.length()

  let show = show_ref.val.unwrap()
  for _round = 0; _round < 25; _round = _round + 1 {
    show.set(true)
    ignore(host.render_frame().unwrap())
    show.set(false)
    ignore(host.render_frame().unwrap())
  }

  assert_eq(core.layout_slot_roots.length(), base_layout)
  assert_eq(core.scene_slot_roots.length(), base_scene)
  assert_eq(core.a11y_slot_roots.length(), base_a11y)

  ignore(host.close().unwrap())
  assert_eq(core.layout_slot_roots.length(), 0)
  assert_eq(core.scene_slot_roots.length(), 0)
  assert_eq(core.a11y_slot_roots.length(), 0)
  assert_true(session.diagnostics().is_strictly_clean())
}

///|
test "DEF-01: shared physical parent across multiple child_ctx scopes preserves four-tree order through partial and full unmounts" {
  let container_ref : Ref[BoxBuilder?] = Ref(None)
  let root_ctx_ref : Ref[ViewCtx?] = Ref(None)

  let root : (ViewCtx) -> Unit = ctx => {
    root_ctx_ref.val = Some(ctx)
    let container = box(ctx)
      ..style(@layout.flex_row().with_size(@layout.px(400.0), @layout.px(100.0)))
      ..a11y(role=@a11y.A11yRole::Group, name="shared-parent")
      .handle()
    container_ref.val = Some(container)
  }

  let host = VirtualHost::new(root, width=400.0, height=100.0)
  let session = host.app_session()
  let core = session.core
  let root_ctx = root_ctx_ref.val.unwrap()
  let container = container_ref.val.unwrap()
  let c_layout = container.layout_node()
  let c_scene = container.scene_node()
  let c_a11y = container.a11y_node()
  ignore(host.render_frame().unwrap())

  let mount_in_shared = (label : String) => {
    let sc = core.rt.try_create_child_scope(owner=root_ctx.owner).unwrap()
    let sub_ctx = root_ctx.child_ctx(
      layout_parent=c_layout,
      scene_parent=c_scene,
      a11y_parent=c_a11y,
      scope=sc,
    )
    let btn = button(sub_ctx, () => label)
      ..focusable(key=label)
      ..a11y(name=label)
      .handle()
    (sc, btn.layout_node(), btn.scene_node(), btn.a11y_node(), btn.focus_node())
  }

  let (sc_a, la, sa, aa, fa) = mount_in_shared("A")
  let (sc_b, lb, sb, ab, fb) = mount_in_shared("B")
  let (sc_c, lc, sc_s, ac, fc) = mount_in_shared("C")
  ignore(host.render_frame().unwrap())
  assert_eq(core.layout.children(c_layout), [la, lb, lc])
  assert_eq(core.scene.children(c_scene), [sa, sb, sc_s])
  assert_eq(core.a11y.children(c_a11y), [aa, ab, ac])
  assert_eq(core.focus.focus_ring(), [fa, fb, fc])

  // Unmount middle B and first A while C survives -> root MUST stay shared!
  sc_b.dispose()
  sc_a.dispose()
  let (sc_d, ld, sd, ad, fd) = mount_in_shared("D")
  ignore(host.render_frame().unwrap())
  assert_eq(core.layout.children(c_layout), [lc, ld])
  assert_eq(core.scene.children(c_scene), [sc_s, sd])
  assert_eq(core.a11y.children(c_a11y), [ac, ad])
  assert_eq(core.focus.focus_ring(), [fc, fd])

  // Drain all children of container -> container's slot roots must auto-prune!
  sc_c.dispose()
  sc_d.dispose()
  ignore(host.render_frame().unwrap())
  assert_false(core.layout_slot_roots.contains(c_layout))
  assert_false(core.scene_slot_roots.contains(c_scene))
  assert_false(core.a11y_slot_roots.contains(c_a11y))

  // Remounting after full drain works cleanly in exact order.
  let (sc_e, le, se, ae, fe) = mount_in_shared("E")
  let (sc_f, lf, sf, af, ff) = mount_in_shared("F")
  ignore(host.render_frame().unwrap())
  assert_eq(core.layout.children(c_layout), [le, lf])
  assert_eq(core.scene.children(c_scene), [se, sf])
  assert_eq(core.a11y.children(c_a11y), [ae, af])
  assert_eq(core.focus.focus_ring(), [fe, ff])

  sc_e.dispose()
  sc_f.dispose()
  ignore(host.close().unwrap())
  assert_true(session.diagnostics().is_strictly_clean())
}

///|
test "M-02.3 [2B-05] [PRISM-P2-02] [R-04]: reversed BoxBuilder children-before-a11y and bidirectional text_editor disposal leave zero core.editors, pre_a11y_hooks, or a11y_slot_roots leaks" {
  let show_box_ref : Ref[@delta.Atom[Bool]?] = Ref(None)
  let ed_a_ref : Ref[MountedTextEditor?] = Ref(None)
  let ed_b_ref : Ref[MountedTextEditor?] = Ref(None)
  let mount_editors_ref : Ref[@delta.Atom[Bool]?] = Ref(None)

  let root : (ViewCtx) -> Unit = ctx => {
    let show_box = ctx.atom(false)
    let mount_editors = ctx.atom(false)
    show_box_ref.val = Some(show_box)
    mount_editors_ref.val = Some(mount_editors)

    box(ctx)
    ..style(@layout.flex_column().with_size(@layout.px(320.0), @layout.px(240.0)))
    ..children(col => {
      col.mount_dynamic(() => show_box.get(), dctx => {
        box(dctx)
        ..children(inner => {
          text(inner, () => "t1")..a11y(name="t1").mount()
          box(inner)
          ..children(pt => {
            button(pt, () => "b1")..a11y(name="b1").mount()
          })
          .mount()
        })
        ..a11y(role=@a11y.A11yRole::Group, name="reversed-box")
        .mount()
      })
      col.mount_dynamic(() => mount_editors.get(), dctx => {
        ed_a_ref.val = Some(
          text_editor(dctx, initial_text="a", a11y_name="EdA")
          ..bind_value(() => "a")
          .handle(),
        )
        ed_b_ref.val = Some(
          text_editor(dctx, initial_text="b", a11y_name="EdB")
          ..bind_value(() => "b")
          .handle(),
        )
      })
    })
    .mount()
  }

  let host = VirtualHost::new(root, width=320.0, height=240.0)
  let session = host.app_session()
  let core = session.core
  ignore(host.render_frame().unwrap())

  let base_layout_roots = core.layout_slot_roots.length()
  let base_scene_roots = core.scene_slot_roots.length()
  let base_a11y_roots = core.a11y_slot_roots.length()
  let base_editors = core.editors.length()
  let base_pre_a11y = core.pre_a11y_hooks.length()
  let base_text_nodes = core.text_nodes.length()

  // 1. Toggle reversed box..children..a11y 10 times -> slot_roots strictly return to baseline.
  let show_box = show_box_ref.val.unwrap()
  for _i = 0; _i < 10; _i = _i + 1 {
    show_box.set(true)
    ignore(host.render_frame().unwrap())
    show_box.set(false)
    ignore(host.render_frame().unwrap())
  }
  assert_eq(core.layout_slot_roots.length(), base_layout_roots)
  assert_eq(core.scene_slot_roots.length(), base_scene_roots)
  assert_eq(core.a11y_slot_roots.length(), base_a11y_roots)

  // 2. Mount two editors, dispose one via MountedTextEditor::dispose and the other via TextEditorView::dispose.
  mount_editors_ref.val.unwrap().set(true)
  ignore(host.render_frame().unwrap())
  assert_eq(core.editors.length(), base_editors + 2)
  assert_eq(core.pre_a11y_hooks.length(), base_pre_a11y + 2)
  assert_eq(core.text_nodes.length(), base_text_nodes + 2)

  ed_a_ref.val.unwrap().dispose()
  assert_eq(core.editors.length(), base_editors + 1)
  assert_eq(core.pre_a11y_hooks.length(), base_pre_a11y + 1)
  assert_eq(core.text_nodes.length(), base_text_nodes + 1)

  ed_b_ref.val.unwrap().view.dispose()
  assert_eq(core.editors.length(), base_editors)
  assert_eq(core.pre_a11y_hooks.length(), base_pre_a11y)
  assert_eq(core.text_nodes.length(), base_text_nodes)
  assert_eq(core.a11y_slot_roots.length(), base_a11y_roots)

  mount_editors_ref.val.unwrap().set(false)
  ignore(host.render_frame().unwrap())
  assert_eq(core.layout_slot_roots.length(), base_layout_roots)
  assert_eq(core.scene_slot_roots.length(), base_scene_roots)
  assert_eq(core.a11y_slot_roots.length(), base_a11y_roots)

  ignore(host.close().unwrap())
  assert_eq(core.editors.length(), 0)
  assert_eq(core.pre_a11y_hooks.length(), 0)
  assert_eq(core.text_nodes.length(), 0)
  assert_eq(core.a11y_slot_roots.length(), 0)
  assert_true(session.diagnostics().is_strictly_clean())
}
