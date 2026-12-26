///|
#derive(Eq)
priv struct ListRowItem {
  id : String
  label : String
}

///|
fn find_a11y_names(
  a11y : @a11y.A11yTree,
  parent : @a11y.A11yNodeId,
) -> Array[String] {
  let children = a11y.children(parent)
  let out : Array[String] = []
  for cid in children {
    match a11y.published_snapshot(cid) {
      Some(snap) => out.push(snap.name)
      None => out.push("<unpublished>")
    }
  }
  out
}

///|
fn focus_ring_keys(focus : @focus.FocusManager) -> Array[String] {
  let ring = focus.focus_ring()
  let out : Array[String] = []
  for fid in ring {
    match focus.node_key(fid) {
      Some(k) => out.push(k)
      None => out.push("<unnamed>")
    }
  }
  out
}

///|
test "REQ-01/REQ-02: zero wrapper boxes and exact four-tree interleaving across static siblings, for_each, mount_keyed, mount_when_some, mount_dynamic, and pass-through a11y boxes" {
  let list_ref : Ref[@delta.RxList[ListRowItem]?] = Ref(None)
  let route_ref : Ref[@delta.Atom[String]?] = Ref(None)
  let opt_ref : Ref[@delta.Atom[String?]?] = Ref(None)
  let dyn_ref : Ref[@delta.Atom[Bool]?] = Ref(None)
  let container_layout_ref : Ref[@layout.LayoutNodeId] = Ref(
    @layout.LayoutNodeId::invalid(),
  )
  let container_scene_ref : Ref[@locus.SceneNodeId] = Ref(
    @locus.SceneNodeId::none(),
  )
  let container_a11y_ref : Ref[@a11y.A11yNodeId] = Ref(
    @a11y.A11yNodeId::none(),
  )
  let handle_ref : Ref[@app.ForEachHandle[ListRowItem, String]?] = Ref(None)
  let node_layouts : Map[String, @layout.LayoutNodeId] = Map([])
  let node_scenes : Map[String, @locus.SceneNodeId] = Map([])

  let root : (@app.ViewCtx) -> Unit = ctx => {
    let items : @delta.RxList[ListRowItem] = @delta.RxList::new(ctx.runtime(), [
      { id: "a", label: "A" },
      { id: "b", label: "B" },
    ])
    let route = ctx.atom("r1")
    let opt : @delta.Atom[String?] = ctx.atom(Some("opt-1"))
    let show_dyn = ctx.atom(false)
    list_ref.val = Some(items)
    route_ref.val = Some(route)
    opt_ref.val = Some(opt)
    dyn_ref.val = Some(show_dyn)

    let container = @app.box(ctx)
      ..style(@layout.flex_column().with_size(@layout.px(400.0), @layout.px(400.0)))
      ..a11y(role=@a11y.A11yRole::Group, name="root-group")
      ..children(col => {
        // 1. Static prefix
        let pre = @app.button(col, () => "Pre")
          ..focusable(key="pre")
          ..a11y(name="pre")
          .handle()
        node_layouts.set("pre", pre.layout_node())
        node_scenes.set("pre", pre.scene_node())

        // 2. for_each with pass-through box (NO .a11y() on intermediate box!)
        let fh = col.for_each_handle(
          items,
          key_of=item => item.id,
          item_eq=(x, y) => x == y,
          render_item=(ictx, item_atom, _idx_atom) => {
            let key = item_atom.peek().id
            let wrapper = @app.box(ictx)
              ..style(@layout.flex_row())
              ..children(inner => {
                @app.button(inner, () => item_atom.get().label)
                ..focusable(key="item:" + key)
                ..a11y(name="item:" + key)
                .mount()
              })
              .handle()
            node_layouts.set("item:" + key, wrapper.layout_node())
            node_scenes.set("item:" + key, wrapper.scene_node())
          },
        )
        handle_ref.val = Some(fh)

        // 3. Static middle
        let mid = @app.box(col)
          ..style(@layout.block_style().with_size(@layout.px(100.0), @layout.px(20.0)))
          ..a11y(role=@a11y.A11yRole::Group, name="mid")
          .handle()
        node_layouts.set("mid", mid.layout_node())
        node_scenes.set("mid", mid.scene_node())

        // 4. mount_keyed (including empty branch & multi-child branch with pass-through box)
        col.mount_keyed(() => route.get(), (kctx, k) => {
          if k == "empty" {
            return
          }
          if k == "r2" {
            let b1 = @app.button(kctx, () => "R2-1")
              ..focusable(key="route:r2-1")
              ..a11y(name="route:r2-1")
              .handle()
            let b2 = @app.box(kctx)
              ..children(inner => {
                @app.button(inner, () => "R2-2")
                ..focusable(key="route:r2-2")
                ..a11y(name="route:r2-2")
                .mount()
              })
              .handle()
            node_layouts.set("route:r2-1", b1.layout_node())
            node_scenes.set("route:r2-1", b1.scene_node())
            node_layouts.set("route:r2-2", b2.layout_node())
            node_scenes.set("route:r2-2", b2.scene_node())
          } else {
            let b = @app.button(kctx, () => "Route-" + k)
              ..focusable(key="route:" + k)
              ..a11y(name="route:" + k)
              .handle()
            node_layouts.set("route:" + k, b.layout_node())
            node_scenes.set("route:" + k, b.scene_node())
          }
        })

        // 5. mount_when_some
        col.mount_when_some(() => opt.get(), (octx, val) => {
          let b = @app.button(octx, () => val)
            ..focusable(key="opt:" + val)
            ..a11y(name="opt:" + val)
            .handle()
          node_layouts.set("opt:" + val, b.layout_node())
          node_scenes.set("opt:" + val, b.scene_node())
        })

        // 6. mount_dynamic
        col.mount_dynamic(() => show_dyn.get(), dctx => {
          let b = @app.button(dctx, () => "Dyn")
            ..focusable(key="dyn")
            ..a11y(name="dyn")
            .handle()
          node_layouts.set("dyn", b.layout_node())
          node_scenes.set("dyn", b.scene_node())
        })

        // 7. Static suffix
        let post = @app.button(col, () => "Post")
          ..focusable(key="post")
          ..a11y(name="post")
          .handle()
        node_layouts.set("post", post.layout_node())
        node_scenes.set("post", post.scene_node())
      })
      .handle()

    container_layout_ref.val = container.layout_node()
    container_scene_ref.val = container.scene_node()
    container_a11y_ref.val = container.a11y_node()
  }

  let host = @app.VirtualHost::new(root, width=400.0, height=400.0)
  let session = host.app_session()
  let items = list_ref.val.unwrap()
  let route = route_ref.val.unwrap()
  let opt = opt_ref.val.unwrap()
  let show_dyn = dyn_ref.val.unwrap()
  let c_layout = container_layout_ref.val
  let c_scene = container_scene_ref.val
  let c_a11y = container_a11y_ref.val

  let assert_four_trees = (
    expected_layout_keys : Array[String],
    expected_a11y_names : Array[String],
    expected_focus_keys : Array[String],
  ) => {
    ignore(host.render_frame().unwrap())
    let exp_layouts : Array[@layout.LayoutNodeId] = []
    let exp_scenes : Array[@locus.SceneNodeId] = []
    for k in expected_layout_keys {
      exp_layouts.push(node_layouts.get(k).unwrap())
      exp_scenes.push(node_scenes.get(k).unwrap())
    }
    assert_eq(session.layout_engine().children(c_layout), exp_layouts)
    assert_eq(session.scene_graph().children(c_scene), exp_scenes)
    assert_eq(find_a11y_names(session.a11y_tree(), c_a11y), expected_a11y_names)
    assert_eq(focus_ring_keys(session.focus_manager()), expected_focus_keys)
  }

  // Initial state: zero wrapper boxes, all 4 trees aligned!
  assert_four_trees(
    ["pre", "item:a", "item:b", "mid", "route:r1", "opt:opt-1", "post"],
    ["pre", "item:a", "item:b", "mid", "route:r1", "opt:opt-1", "post"],
    ["pre", "item:a", "item:b", "route:r1", "opt:opt-1", "post"],
  )

  // Step 1: toggle mount_dynamic ON -> inserts strictly before "post"
  show_dyn.set(true)
  assert_four_trees(
    ["pre", "item:a", "item:b", "mid", "route:r1", "opt:opt-1", "dyn", "post"],
    ["pre", "item:a", "item:b", "mid", "route:r1", "opt:opt-1", "dyn", "post"],
    ["pre", "item:a", "item:b", "route:r1", "opt:opt-1", "dyn", "post"],
  )

  // Step 2: for_each prepend "z", swap, and SetAt key replacement ("a" -> "x")
  items.unshift({ id: "z", label: "Z" })
  assert_four_trees(
    [
      "pre", "item:z", "item:a", "item:b", "mid", "route:r1", "opt:opt-1", "dyn",
      "post",
    ],
    [
      "pre", "item:z", "item:a", "item:b", "mid", "route:r1", "opt:opt-1", "dyn",
      "post",
    ],
    ["pre", "item:z", "item:a", "item:b", "route:r1", "opt:opt-1", "dyn", "post"],
  )

  // SetAt key replacement at index 1 ("a" -> "x") exercises mount-before-dispose transient ordering.
  items.set(1, { id: "x", label: "X" })
  assert_four_trees(
    [
      "pre", "item:z", "item:x", "item:b", "mid", "route:r1", "opt:opt-1", "dyn",
      "post",
    ],
    [
      "pre", "item:z", "item:x", "item:b", "mid", "route:r1", "opt:opt-1", "dyn",
      "post",
    ],
    ["pre", "item:z", "item:x", "item:b", "route:r1", "opt:opt-1", "dyn", "post"],
  )

  // Reorder (swap index 0 and index 2 -> ["b", "x", "z"])
  items.swap(0, 2)
  assert_four_trees(
    [
      "pre", "item:b", "item:x", "item:z", "mid", "route:r1", "opt:opt-1", "dyn",
      "post",
    ],
    [
      "pre", "item:b", "item:x", "item:z", "mid", "route:r1", "opt:opt-1", "dyn",
      "post",
    ],
    ["pre", "item:b", "item:x", "item:z", "route:r1", "opt:opt-1", "dyn", "post"],
  )

  // Step 3: switch mount_keyed to multi-child branch "r2" (with pass-through box)
  // and switch mount_when_some to None
  route.set("r2")
  opt.set(None)
  assert_four_trees(
    [
      "pre", "item:b", "item:x", "item:z", "mid", "route:r2-1", "route:r2-2", "dyn",
      "post",
    ],
    [
      "pre", "item:b", "item:x", "item:z", "mid", "route:r2-1", "route:r2-2", "dyn",
      "post",
    ],
    [
      "pre", "item:b", "item:x", "item:z", "route:r2-1", "route:r2-2", "dyn",
      "post",
    ],
  )

  // Verify actual Tab key traversal matches focus_ring order end-to-end.
  let visited_by_tab : Array[String] = []
  let expected_tab = [
    "pre", "item:b", "item:x", "item:z", "route:r2-1", "route:r2-2", "dyn",
    "post",
  ]
  for _i = 0; _i < expected_tab.length(); _i = _i + 1 {
    ignore(session.focus_manager().focus_next())
    let cur = session.focus_manager().focused().unwrap()
    visited_by_tab.push(session.focus_manager().node_key(cur).unwrap())
  }
  assert_eq(visited_by_tab, expected_tab)

  // Step 4: switch mount_keyed to empty, mount_dynamic OFF then ON, mount_when_some to Some("opt-2"), items Clear -> ReplaceAll
  route.set("empty")
  show_dyn.set(false)
  items.clear()
  assert_four_trees(["pre", "mid", "post"], ["pre", "mid", "post"], ["pre", "post"])

  opt.set(Some("opt-2"))
  show_dyn.set(true)
  items.replace_data([{ id: "k1", label: "K1" }])
  assert_four_trees(
    ["pre", "item:k1", "mid", "opt:opt-2", "dyn", "post"],
    ["pre", "item:k1", "mid", "opt:opt-2", "dyn", "post"],
    ["pre", "item:k1", "opt:opt-2", "dyn", "post"],
  )

  let fh = handle_ref.val.unwrap()
  assert_eq(fh.keys(), ["k1"])
  assert_eq(fh.length(), 1)
  assert_true(fh.is_alive())

  ignore(host.close().unwrap())
  assert_true(session.diagnostics().is_strictly_clean())
}

///|
test "REQ-01: O(|Delta|) mount/unmount counts and in-place preservation of surviving MountedTextEditor (focus/caret/selection/Undo/IME) and NativeSurfaceSlot" {
  let list_ref : Ref[@delta.RxList[ListRowItem]?] = Ref(None)
  let handle_ref : Ref[@app.ForEachHandle[ListRowItem, String]?] = Ref(None)
  let editor_ref : Ref[@app.MountedTextEditor?] = Ref(None)
  let editor_scope_id_ref : Ref[@delta.ScopeId?] = Ref(None)
  let slot_scene_ref : Ref[@locus.SceneNodeId] = Ref(@locus.SceneNodeId::none())
  let item_mounts : Map[String, Int32] = Map([])
  let item_disposes : Map[String, Int32] = Map([])
  let static_pre_scene : Ref[@locus.SceneNodeId] = Ref(
    @locus.SceneNodeId::none(),
  )
  let static_post_scene : Ref[@locus.SceneNodeId] = Ref(
    @locus.SceneNodeId::none(),
  )

  let root : (@app.ViewCtx) -> Unit = ctx => {
    let items : @delta.RxList[ListRowItem] = @delta.RxList::new(ctx.runtime(), [
      { id: "keep", label: "Keep-v1" },
      { id: "r1", label: "R1" },
      { id: "r2", label: "R2" },
      { id: "r3", label: "R3" },
    ])
    list_ref.val = Some(items)

    @app.box(ctx)
    ..style(@layout.flex_column().with_size(@layout.px(480.0), @layout.px(400.0)))
    ..children(col => {
      let pre = @app.box(col)
        ..style(@layout.block_style().with_size(@layout.px(100.0), @layout.px(20.0)))
        .handle()
      static_pre_scene.val = pre.scene_node()

      let fh = col.for_each_handle(
        items,
        key_of=item => item.id,
        item_eq=(a, b) => a == b,
        render_item=(ictx, item_atom, _idx_atom) => {
          let key = item_atom.peek().id
          item_mounts.set(key, item_mounts.get(key).unwrap_or(0) + 1)
          ictx
          .scope()
          .on_cleanup(() => {
            item_disposes.set(key, item_disposes.get(key).unwrap_or(0) + 1)
          })
          if key == "keep" {
            editor_scope_id_ref.val = Some(ictx.scope().id())
            @app.box(ictx)
            ..style(@layout.flex_column().with_size(@layout.px(320.0), @layout.px(100.0)))
            ..children(inner => {
              let ed = @app.text_editor(
                  inner,
                  initial_text="hello",
                  focus_key="keep-editor",
                  focused=true,
                )
                .handle()
              editor_ref.val = Some(ed)
              let ns = @app.native_slot(
                  inner,
                  slot_id=42,
                  kind=@app.NativeSlotKind::VideoSurface,
                )
                ..style(@layout.block_style().with_size(@layout.px(160.0), @layout.px(40.0)))
                .handle()
              slot_scene_ref.val = ns.scene_node()
            })
            .mount()
          } else {
            @app.text(ictx, () => item_atom.get().label).mount()
          }
        },
      )
      handle_ref.val = Some(fh)

      let post = @app.box(col)
        ..style(@layout.block_style().with_size(@layout.px(100.0), @layout.px(20.0)))
        .handle()
      static_post_scene.val = post.scene_node()
    })
    .mount()
  }

  let host = @app.VirtualHost::new(root, width=480.0, height=400.0)
  let session = host.app_session()
  let items = list_ref.val.unwrap()
  let fh = handle_ref.val.unwrap()
  ignore(host.render_frame().unwrap())

  let ed = editor_ref.val.unwrap()
  let orig_scope_id = editor_scope_id_ref.val.unwrap()
  let orig_focus_id = ed.focus_id
  let orig_ed_scene = ed.view.scene_root()
  let orig_slot_scene = slot_scene_ref.val

  // Build rich editor state: edit for Undo history, set selection, and start IME composition.
  assert_true(ed.view.is_focused())
  assert_eq(session.focus_manager().focused(), Some(orig_focus_id))
  ignore(ed.view.insert_text(" world"))
  assert_true(ed.view.state().can_undo())
  ed.view.set_selection(2, 5)
  ed.view.set_marked_text("ni", 0, 2)
  assert_true(ed.view.state().has_marked_text())
  let display_before = ed.view.display_text()
  let committed_before = ed.view.committed_text()
  let sel_before = ed.view.state().selected_range()

  let stats0 = fh.stats()
  assert_eq(stats0.total_mounts, 4)
  assert_eq(stats0.total_unmounts, 0)

  // 1) Prepend 1 new item -> O(1) mount (+1 mount, +0 unmount).
  items.unshift({ id: "head", label: "Head" })
  ignore(host.render_frame().unwrap())
  let stats1 = fh.stats()
  assert_eq(stats1.total_mounts, 5)
  assert_eq(stats1.total_unmounts, 0)

  // 2) Remove 1 sibling ("r2") -> O(1) unmount (+0 mount, +1 unmount).
  ignore(items.splice(3, 1))
  ignore(host.render_frame().unwrap())
  let stats2 = fh.stats()
  assert_eq(stats2.total_mounts, 5)
  assert_eq(stats2.total_unmounts, 1)
  assert_eq(item_disposes.get("r2"), Some(1))

  // 3) In-place data update of "keep" (same key!) -> +0 mount, +0 unmount.
  items.set(1, { id: "keep", label: "Keep-v2" })
  ignore(host.render_frame().unwrap())
  let stats3 = fh.stats()
  assert_eq(stats3.total_mounts, 5)
  assert_eq(stats3.total_unmounts, 1)

  // 4) Reorder: swap "keep" (index 1) to tail (index 3) -> +0 mount, +0 unmount.
  items.swap(1, 3)
  ignore(host.render_frame().unwrap())
  let stats4 = fh.stats()
  assert_eq(stats4.total_mounts, 5)
  assert_eq(stats4.total_unmounts, 1)
  assert_eq(fh.keys(), ["head", "r3", "r1", "keep"])

  // Verify surviving "keep" item was mounted ONCE and never disposed.
  assert_eq(item_mounts.get("keep"), Some(1))
  assert_eq(item_disposes.get("keep"), None)
  assert_eq(editor_scope_id_ref.val, Some(orig_scope_id))
  assert_true(ed.view.is_alive())
  assert_true(ed.view.is_focused())
  assert_eq(session.focus_manager().focused(), Some(orig_focus_id))
  assert_eq(ed.view.scene_root(), orig_ed_scene)
  assert_eq(ed.view.committed_text(), committed_before)
  assert_eq(ed.view.display_text(), display_before)
  assert_eq(ed.view.state().selected_range(), sel_before)
  assert_true(ed.view.state().can_undo())
  assert_true(ed.view.state().has_marked_text())

  // Verify surviving NativeSurfaceSlot scene identity & non-removal.
  assert_eq(slot_scene_ref.val, orig_slot_scene)
  assert_true(session.scene_graph().contains(orig_slot_scene))
  match session.last_native_slot_update() {
    Some(upd) => assert_false(upd.removed_ids.contains(42))
    None => ()
  }
  assert_true(session.scene_graph().contains(static_pre_scene.val))
  assert_true(session.scene_graph().contains(static_post_scene.val))

  ignore(host.close().unwrap())
  assert_true(session.diagnostics().is_strictly_clean())
}

///|
test "REQ-02: mount_keyed and mount_when_some skip equal-key rebuilds and coalesce multiple same-frame writes to final stable branch" {
  let route_ref : Ref[@delta.Atom[String]?] = Ref(None)
  let opt_ref : Ref[@delta.Atom[Int32?]?] = Ref(None)
  let route_mounts : Array[String] = []
  let route_disposes : Array[String] = []
  let opt_mounts : Array[Int32] = []
  let opt_disposes : Array[Int32] = []

  let root : (@app.ViewCtx) -> Unit = ctx => {
    let route = ctx.atom("home")
    let opt : @delta.Atom[Int32?] = ctx.atom(None)
    route_ref.val = Some(route)
    opt_ref.val = Some(opt)

    @app.box(ctx)
    ..style(@layout.flex_column())
    ..children(col => {
      col.mount_keyed(() => route.get(), (kctx, k) => {
        route_mounts.push(k)
        kctx.scope().on_cleanup(() => route_disposes.push(k))
        @app.static_text(kctx, k).mount()
      })
      col.mount_when_some(() => opt.get(), (octx, v) => {
        opt_mounts.push(v)
        octx.scope().on_cleanup(() => opt_disposes.push(v))
        @app.static_text(octx, v.to_string()).mount()
      })
    })
    .mount()
  }

  let host = @app.VirtualHost::new(root, width=320.0, height=200.0)
  let session = host.app_session()
  let route = route_ref.val.unwrap()
  let opt = opt_ref.val.unwrap()
  ignore(host.render_frame().unwrap())

  assert_eq(route_mounts, ["home"])
  assert_eq(route_disposes, [])
  assert_eq(opt_mounts, [])

  // Equal key write must NOT rebuild.
  route.set("home")
  ignore(host.render_frame().unwrap())
  assert_eq(route_mounts, ["home"])
  assert_eq(route_disposes, [])

  // Multiple writes in the same frame must coalesce and mount ONLY the final stable branch.
  route.set("tab-a")
  route.set("tab-b")
  route.set("tab-final")
  opt.set(Some(1))
  opt.set(Some(2))
  opt.set(Some(3))
  ignore(host.render_frame().unwrap())
  assert_eq(route_mounts, ["home", "tab-final"])
  assert_eq(route_disposes, ["home"])
  assert_eq(opt_mounts, [3])
  assert_eq(opt_disposes, [])

  // Equal Some(3) must NOT rebuild.
  opt.set(Some(3))
  ignore(host.render_frame().unwrap())
  assert_eq(opt_mounts, [3])
  assert_eq(opt_disposes, [])

  // Transition to None disposes symmetrically.
  opt.set(None)
  ignore(host.render_frame().unwrap())
  assert_eq(opt_disposes, [3])

  ignore(host.close().unwrap())
  assert_true(session.diagnostics().is_strictly_clean())
}

///|
test "REQ-01: nested dynamic slots (for_each inside for_each without wrapper box) and duplicate-key error + resync recovery" {
  let groups_ref : Ref[@delta.RxList[String]?] = Ref(None)
  let sub_lists : Map[String, @delta.RxList[String]] = Map([])
  let errors : Array[@headless.ReconcileError[String]] = []
  let handle_ref : Ref[@app.ForEachHandle[String, String]?] = Ref(None)
  let container_layout_ref : Ref[@layout.LayoutNodeId] = Ref(
    @layout.LayoutNodeId::invalid(),
  )
  let container_a11y_ref : Ref[@a11y.A11yNodeId] = Ref(
    @a11y.A11yNodeId::none(),
  )
  let item_layouts : Map[String, @layout.LayoutNodeId] = Map([])

  let root : (@app.ViewCtx) -> Unit = ctx => {
    let groups = @delta.RxList::new(ctx.runtime(), ["g1", "g2"])
    groups_ref.val = Some(groups)
    let g1_items = @delta.RxList::new(ctx.runtime(), ["g1-a", "g1-b"])
    let g2_items = @delta.RxList::new(ctx.runtime(), ["g2-a"])
    sub_lists.set("g1", g1_items)
    sub_lists.set("g2", g2_items)

    let container = @app.box(ctx)
      ..style(@layout.flex_column().with_size(@layout.px(320.0), @layout.px(320.0)))
      ..a11y(role=@a11y.A11yRole::Group, name="nested-root")
      ..children(col => {
        let pre = @app.button(col, () => "PRE")
          ..focusable(key="PRE")
          ..a11y(name="PRE")
          .handle()
        item_layouts.set("PRE", pre.layout_node())

        let fh = col.for_each_handle(
          groups,
          key_of=g => g,
          on_error=Some(err => errors.push(err)),
          render_item=(gctx, g_atom, _g_idx) => {
            let g_key = g_atom.peek()
            let sub = sub_lists.get(g_key).unwrap()
            gctx.for_each(sub, key_of=s => s, render_item=(sctx, s_atom, _s_idx) => {
              let sk = s_atom.peek()
              let btn = @app.button(sctx, () => sk)
                ..focusable(key=sk)
                ..a11y(name=sk)
                .handle()
              item_layouts.set(sk, btn.layout_node())
            })
          },
        )
        handle_ref.val = Some(fh)

        let post = @app.button(col, () => "POST")
          ..focusable(key="POST")
          ..a11y(name="POST")
          .handle()
        item_layouts.set("POST", post.layout_node())
      })
      .handle()

    container_layout_ref.val = container.layout_node()
    container_a11y_ref.val = container.a11y_node()
  }

  let host = @app.VirtualHost::new(root, width=320.0, height=320.0)
  let session = host.app_session()
  let groups = groups_ref.val.unwrap()
  let g1_items = sub_lists.get("g1").unwrap()
  let fh = handle_ref.val.unwrap()
  let c_layout = container_layout_ref.val
  let c_a11y = container_a11y_ref.val

  let assert_order = (expected : Array[String]) => {
    ignore(host.render_frame().unwrap())
    let exp_layouts : Array[@layout.LayoutNodeId] = []
    for k in expected {
      exp_layouts.push(item_layouts.get(k).unwrap())
    }
    assert_eq(session.layout_engine().children(c_layout), exp_layouts)
    assert_eq(find_a11y_names(session.a11y_tree(), c_a11y), expected)
    assert_eq(focus_ring_keys(session.focus_manager()), expected)
  }

  assert_order(["PRE", "g1-a", "g1-b", "g2-a", "POST"])

  // Mutate inner list inside outer group 1
  g1_items.unshift("g1-0")
  assert_order(["PRE", "g1-0", "g1-a", "g1-b", "g2-a", "POST"])

  // Swap outer groups ["g2", "g1"] -> all nested inner leaves move together accurately!
  groups.swap(0, 1)
  assert_order(["PRE", "g2-a", "g1-0", "g1-a", "g1-b", "POST"])

  // Duplicate key error callback + resync recovery
  groups.push("g1")
  ignore(host.render_frame().unwrap())
  assert_eq(errors.length(), 1)
  assert_eq(fh.last_error(), Some(@headless.ReconcileError::DuplicateKey("g1")))
  ignore(groups.pop())
  assert_eq(fh.resync(), Ok(()))
  assert_order(["PRE", "g2-a", "g1-0", "g1-a", "g1-b", "POST"])

  ignore(host.close().unwrap())
  assert_true(session.diagnostics().is_strictly_clean())
}

///|
test "REQ-01: composite widgets relocate accurately in-place between static siblings inside dynamic slots" {
  let kind_ref : Ref[@delta.Atom[String]?] = Ref(None)
  let container_layout_ref : Ref[@layout.LayoutNodeId] = Ref(
    @layout.LayoutNodeId::invalid(),
  )
  let container_scene_ref : Ref[@locus.SceneNodeId] = Ref(
    @locus.SceneNodeId::none(),
  )
  let pre_layout : Ref[@layout.LayoutNodeId] = Ref(
    @layout.LayoutNodeId::invalid(),
  )
  let pre_scene : Ref[@locus.SceneNodeId] = Ref(@locus.SceneNodeId::none())
  let post_layout : Ref[@layout.LayoutNodeId] = Ref(
    @layout.LayoutNodeId::invalid(),
  )
  let post_scene : Ref[@locus.SceneNodeId] = Ref(@locus.SceneNodeId::none())
  let cur_widget_layout : Ref[@layout.LayoutNodeId] = Ref(
    @layout.LayoutNodeId::invalid(),
  )
  let cur_widget_scene : Ref[@locus.SceneNodeId] = Ref(
    @locus.SceneNodeId::none(),
  )

  let root : (@app.ViewCtx) -> Unit = ctx => {
    let kind = ctx.atom("editor")
    kind_ref.val = Some(kind)
    let vlist_items = @delta.RxList::new(ctx.runtime(), ["x", "y"])

    let container = @app.box(ctx)
      ..style(@layout.flex_column().with_size(@layout.px(400.0), @layout.px(400.0)))
      ..children(col => {
        let pre = @app.box(col)
          ..style(@layout.block_style().with_size(@layout.px(40.0), @layout.px(20.0)))
          .handle()
        pre_layout.val = pre.layout_node()
        pre_scene.val = pre.scene_node()

        col.mount_keyed(() => kind.get(), (kctx, k) => {
          if k == "editor" {
            let ed = @app.text_editor(kctx, initial_text="e").handle()
            cur_widget_layout.val = ed.view.layout_box()
            cur_widget_scene.val = ed.view.scene_root()
          } else if k == "split" {
            let sp = @app.split_pane(
              kctx,
              config=@widgets.SplitPaneConfig::new(
                width=200.0,
                height=100.0,
                initial_size=80.0,
              ),
            ).unwrap()
            cur_widget_layout.val = sp.root_layout()
            cur_widget_scene.val = sp.root_scene()
          } else if k == "scroll" {
            let sv = @app.scroll_view(
              kctx,
              config=@widgets.ScrollViewConfig::new(
                viewport_width=200.0,
                viewport_height=100.0,
              ),
            ).unwrap()
            cur_widget_layout.val = sv.root_layout()
            cur_widget_scene.val = sv.root_scene()
          } else if k == "vlist" {
            let vl = @app.virtual_list(
              kctx,
              vlist_items,
              config=@virtual.VirtualListConfig::new(
                viewport_width=200.0,
                viewport_height=100.0,
              ),
              key_of=s => s,
              render_row=_r => (),
            ).unwrap()
            cur_widget_layout.val = vl.viewport_layout()
            cur_widget_scene.val = vl.viewport_scene()
          } else if k == "vtable" {
            let vt = @app.virtual_table(
              kctx,
              vlist_items,
              columns=[@virtual.TableColumn::new(id="c0", width=100.0)],
              config=@virtual.VirtualTableConfig::new(
                viewport_width=200.0,
                viewport_height=100.0,
              ),
              key_of=s => s,
              render_cell=_c => (),
            ).unwrap()
            cur_widget_layout.val = vt.root_layout()
            cur_widget_scene.val = vt.root_scene()
          } else if k == "vtree" {
            let vtr = @app.virtual_tree(
              kctx,
              roots=[@virtual.TreeNodeInput::new(key="n1", data="N1")],
              config=@virtual.VirtualTreeConfig::new(
                viewport_width=200.0,
                viewport_height=100.0,
              ),
              render_row=_r => (),
            ).unwrap()
            cur_widget_layout.val = vtr.viewport_layout()
            cur_widget_scene.val = vtr.viewport_scene()
          } else if k == "drop" {
            let dz = @app.drop_zone(kctx).handle()
            cur_widget_layout.val = dz.container.layout_node()
            cur_widget_scene.val = dz.container.scene_node()
          } else if k == "native" {
            let ns = @app.native_slot(kctx, slot_id=77).handle()
            cur_widget_layout.val = ns.layout_node()
            cur_widget_scene.val = ns.scene_node()
          }
        })

        let post = @app.box(col)
          ..style(@layout.block_style().with_size(@layout.px(40.0), @layout.px(20.0)))
          .handle()
        post_layout.val = post.layout_node()
        post_scene.val = post.scene_node()
      })
      .handle()

    container_layout_ref.val = container.layout_node()
    container_scene_ref.val = container.scene_node()
  }

  let host = @app.VirtualHost::new(root, width=400.0, height=400.0)
  let session = host.app_session()
  let kind = kind_ref.val.unwrap()
  let c_layout = container_layout_ref.val
  let c_scene = container_scene_ref.val

  let variants = [
    "editor", "split", "scroll", "vlist", "vtable", "vtree", "drop", "native",
  ]
  for v in variants {
    kind.set(v)
    ignore(host.render_frame().unwrap())
    assert_eq(
      session.layout_engine().children(c_layout),
      [pre_layout.val, cur_widget_layout.val, post_layout.val],
    )
    assert_eq(
      session.scene_graph().children(c_scene),
      [pre_scene.val, cur_widget_scene.val, post_scene.val],
    )
  }

  ignore(host.close().unwrap())
  assert_true(session.diagnostics().is_strictly_clean())
}

///|
test "REQ-02: @app.virtual_tree(bind_roots?) end-to-end reactive binding preserves expanded keys and cleans up strictly" {
  let roots_ref : Ref[@delta.Atom[Array[@virtual.TreeNodeInput[String, String]]]?] = Ref(
    None,
  )
  let tree_ref : Ref[@virtual.VirtualTree[String, String]?] = Ref(None)

  let root : (@app.ViewCtx) -> Unit = ctx => {
    let roots_atom : @delta.Atom[Array[@virtual.TreeNodeInput[String, String]]] = @delta.atom_with_eq(
      ctx.runtime(),
      [
        @virtual.TreeNodeInput::new(
          key="dir",
          data="Dir",
          expanded=false,
          children=[@virtual.TreeNodeInput::new(key="f1", data="File1")],
        ),
      ],
      (_, _) => false,
    )
    roots_ref.val = Some(roots_atom)
    let tree = @app.virtual_tree(
      ctx,
      config=@virtual.VirtualTreeConfig::new(
        viewport_width=300.0,
        viewport_height=200.0,
      ),
      render_row=row => {
        let row_ctx = ctx.child_ctx(
          layout_parent=row.content_layout,
          scene_parent=row.content_scene,
          scope=row.scope,
        )
        @app.text(row_ctx, () => row.data.get()).mount()
      },
      bind_roots=() => roots_atom.get(),
    ).unwrap()
    tree_ref.val = Some(tree)
  }

  let host = @app.VirtualHost::new(root, width=300.0, height=200.0)
  let session = host.app_session()
  let roots_atom = roots_ref.val.unwrap()
  let tree = tree_ref.val.unwrap()
  ignore(host.render_frame().unwrap())

  assert_eq(tree.visible_count(), 1)
  assert_eq(tree.expand("dir"), Ok(true))
  ignore(host.render_frame().unwrap())
  assert_eq(tree.visible_count(), 2)

  // Push updated tree snapshot with expanded=false on "dir" -> must stay expanded!
  roots_atom.set([
    @virtual.TreeNodeInput::new(
      key="dir",
      data="Dir-Renamed",
      expanded=false,
      children=[
        @virtual.TreeNodeInput::new(key="f1", data="File1"),
        @virtual.TreeNodeInput::new(key="f2", data="File2"),
      ],
    ),
    @virtual.TreeNodeInput::new(key="readme", data="README"),
  ])
  ignore(host.render_frame().unwrap())
  assert_eq(tree.is_expanded("dir"), Some(true))
  assert_eq(tree.visible_count(), 4)
  assert_eq(tree.node_data("dir"), Some("Dir-Renamed"))

  ignore(host.close().unwrap())
  assert_true(session.diagnostics().is_strictly_clean())
}

///|
test "REQ-01: compound rt.batch list mutations and initial DuplicateKey error stay clean and aligned" {
  let list_ref : Ref[@delta.RxList[ListRowItem]?] = Ref(None)
  let dup_handle_ref : Ref[@app.ForEachHandle[ListRowItem, String]?] = Ref(None)
  let dup_errors : Array[@headless.ReconcileError[String]] = []
  let container_layout_ref : Ref[@layout.LayoutNodeId] = Ref(
    @layout.LayoutNodeId::invalid(),
  )
  let container_scene_ref : Ref[@locus.SceneNodeId] = Ref(
    @locus.SceneNodeId::none(),
  )
  let container_a11y_ref : Ref[@a11y.A11yNodeId] = Ref(
    @a11y.A11yNodeId::none(),
  )
  let layouts : Map[String, @layout.LayoutNodeId] = Map([])
  let scenes : Map[String, @locus.SceneNodeId] = Map([])

  let root : (@app.ViewCtx) -> Unit = ctx => {
    let items = @delta.RxList::new(ctx.runtime(), [
      { id: "a", label: "A" },
      { id: "b", label: "B" },
      { id: "c", label: "C" },
      { id: "d", label: "D" },
    ])
    list_ref.val = Some(items)
    let dup_items = @delta.RxList::new(ctx.runtime(), [
      { id: "dup", label: "1" },
      { id: "dup", label: "2" },
    ])

    let container = @app.box(ctx)
      ..style(@layout.flex_column().with_size(@layout.px(320.0), @layout.px(320.0)))
      ..a11y(role=@a11y.A11yRole::Group, name="batch-root")
      ..children(col => {
        let pre = @app.button(col, () => "PRE")
          ..focusable(key="PRE")
          ..a11y(name="PRE")
          .handle()
        layouts.set("PRE", pre.layout_node())
        scenes.set("PRE", pre.scene_node())

        col.for_each(items, key_of=it => it.id, render_item=(ictx, item, _idx) => {
          let k = item.peek().id
          let btn = @app.button(ictx, () => item.get().label)
            ..focusable(key=k)
            ..a11y(name=k)
            .handle()
          layouts.set(k, btn.layout_node())
          scenes.set(k, btn.scene_node())
        })

        // Initial DuplicateKey must fail cleanly without leaking any slot or node.
        let bad = col.for_each_handle(
          dup_items,
          key_of=it => it.id,
          on_error=Some(err => dup_errors.push(err)),
          render_item=(_ictx, _item, _idx) => (),
        )
        dup_handle_ref.val = Some(bad)

        let post = @app.button(col, () => "POST")
          ..focusable(key="POST")
          ..a11y(name="POST")
          .handle()
        layouts.set("POST", post.layout_node())
        scenes.set("POST", post.scene_node())
      })
      .handle()

    container_layout_ref.val = container.layout_node()
    container_scene_ref.val = container.scene_node()
    container_a11y_ref.val = container.a11y_node()
  }

  let host = @app.VirtualHost::new(root, width=320.0, height=320.0)
  let session = host.app_session()
  let items = list_ref.val.unwrap()
  let dup_handle = dup_handle_ref.val.unwrap()

  assert_false(dup_handle.is_alive())
  assert_eq(
    dup_handle.last_error(),
    Some(@headless.ReconcileError::DuplicateKey("dup")),
  )
  assert_eq(dup_errors, [@headless.ReconcileError::DuplicateKey("dup")])

  // Compound single-batch mutation: unshift + remove + replace key + update + swap.
  items
  .runtime()
  .batch(() => {
    items.unshift({ id: "z", label: "Z" }) // [z, a, b, c, d]
    ignore(items.splice(2, 1)) // [z, a, c, d]
    items.set(1, { id: "a", label: "A-updated" }) // same-key update
    items.set(2, { id: "x", label: "X" }) // key swap c -> x: [z, a, x, d]
    items.swap(0, 3) // [d, a, x, z]
  })
  ignore(host.render_frame().unwrap())

  let expected = ["PRE", "d", "a", "x", "z", "POST"]
  let exp_layouts : Array[@layout.LayoutNodeId] = []
  let exp_scenes : Array[@locus.SceneNodeId] = []
  for k in expected {
    exp_layouts.push(layouts.get(k).unwrap())
    exp_scenes.push(scenes.get(k).unwrap())
  }
  assert_eq(
    session.layout_engine().children(container_layout_ref.val),
    exp_layouts,
  )
  assert_eq(
    session.scene_graph().children(container_scene_ref.val),
    exp_scenes,
  )
  assert_eq(
    find_a11y_names(session.a11y_tree(), container_a11y_ref.val),
    expected,
  )
  assert_eq(focus_ring_keys(session.focus_manager()), expected)

  ignore(host.close().unwrap())
  assert_true(session.diagnostics().is_strictly_clean())
}
