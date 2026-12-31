///|
test "SplitPane collapse visibility, divider invariant, asymmetric hook ordering, and is_user_resizing across First and Second modes" {
  let rt = @delta.Runtime::new()
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let measurer = @layout.VirtualTextMeasurer::new()
  let owner = rt.create_scope()

  let events : Array[String] = []
  let resizing_in_change : Array[Bool] = []
  let pane_a_vis_in_change : Array[Bool] = []
  let sp_ref : Ref[@widgets.SplitPane?] = Ref(None)

  let cfg = @widgets.SplitPaneConfig::new(
    direction=Horizontal,
    width=400.0,
    height=200.0,
    initial_size=150.0,
    min_first=80.0,
    min_second=100.0,
    divider_size=6.0,
    collapse_threshold=Some(40.0),
    sized_pane=First,
  )
  let sp = @widgets.SplitPane::try_new(
    rt,
    layout,
    scene,
    router,
    owner~,
    config=cfg,
    on_change=Some(g => {
      let s = sp_ref.val.unwrap()
      events.push("change:collapsed=\{g.collapsed}")
      resizing_in_change.push(s.is_user_resizing())
      pane_a_vis_in_change.push(scene.is_effectively_visible(s.pane_a_scene()))
    }),
  ).unwrap()
  sp_ref.val = Some(sp)
  sp.set_on_pane_visibility_change(
    Some((a_vis, b_vis) => events.push("vis:\{a_vis},\{b_vis}")),
  )

  ignore(sp.sync_layout(measurer))
  assert_true(scene.is_effectively_visible(sp.pane_a_scene()))
  assert_true(scene.is_effectively_visible(sp.divider_scene()))
  assert_true(scene.is_effectively_visible(sp.pane_b_scene()))
  assert_true(sp.is_pane_a_visible())
  assert_true(sp.is_pane_b_visible())
  assert_false(sp.is_user_resizing())

  // 1. Drag divider left past collapse_threshold -> First collapses:
  //    on_change sees is_user_resizing=true AND pane_a_scene STILL visible;
  //    visibility hook fires AFTER on_change and hides pane_a_scene while divider stays visible.
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(
        @locus.Vec2::new(153.0, 100.0),
        pointer_id=1,
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  assert_true(sp.is_user_resizing())
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::move_to(
        @locus.Vec2::new(20.0, 100.0),
        pointer_id=1,
      ),
    ),
  )
  assert_true(sp.is_collapsed())
  assert_false(scene.is_effectively_visible(sp.pane_a_scene()))
  assert_true(scene.is_effectively_visible(sp.divider_scene()))
  assert_true(scene.is_effectively_visible(sp.pane_b_scene()))
  assert_false(sp.is_pane_a_visible())
  assert_true(sp.is_pane_b_visible())
  assert_eq(events, ["change:collapsed=true", "vis:false,true"])
  assert_eq(resizing_in_change, [true])
  assert_eq(pane_a_vis_in_change, [true])

  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::up(
        @locus.Vec2::new(20.0, 100.0),
        pointer_id=1,
        button=@locus.MouseButton::Left,
      ),
    ),
  )
  assert_false(sp.is_user_resizing())

  // 2. Double-click divider while collapsed -> expands pane_a:
  //    visibility hook fires BEFORE on_change (pane_a_scene already visible inside on_change)
  //    AND is_user_resizing() is true during double-click reset, false after.
  events.clear()
  resizing_in_change.clear()
  pane_a_vis_in_change.clear()
  ignore(sp.sync_layout(measurer))
  ignore(
    router.dispatch(
      scene,
      @locus.PointerInput::down(
        @locus.Vec2::new(3.0, 100.0),
        pointer_id=1,
        button=@locus.MouseButton::Left,
        click_count=2,
      ),
    ),
  )
  assert_false(sp.is_user_resizing())
  assert_false(sp.is_collapsed())
  assert_true(scene.is_effectively_visible(sp.pane_a_scene()))
  assert_true(scene.is_effectively_visible(sp.divider_scene()))
  assert_true(scene.is_effectively_visible(sp.pane_b_scene()))
  assert_eq(events, ["vis:true,true", "change:collapsed=false"])
  assert_eq(resizing_in_change, [true])
  assert_eq(pane_a_vis_in_change, [true])

  // 3. Programmatic set_size / set_first_size / set_second_size -> is_user_resizing() is false.
  resizing_in_change.clear()
  sp.set_size(500.0, 200.0)
  ignore(sp.set_first_size(120.0))
  ignore(sp.set_second_size(200.0))
  assert_eq(resizing_in_change, [false, false, false])

  // 4. First collapsed + set_second_visible(false) simultaneous transition:
  //    Stage 1 shows pane_a (vis:true,true) before on_change; Stage 3 hides pane_b & divider (vis:true,false) after on_change.
  ignore(sp.set_first_size(10.0, allow_collapse=true))
  assert_false(sp.is_pane_a_visible())
  assert_true(sp.is_pane_b_visible())
  events.clear()
  pane_a_vis_in_change.clear()
  sp.set_second_visible(false)
  assert_true(scene.is_effectively_visible(sp.pane_a_scene()))
  assert_false(scene.is_effectively_visible(sp.divider_scene()))
  assert_false(scene.is_effectively_visible(sp.pane_b_scene()))
  assert_true(sp.is_pane_a_visible())
  assert_false(sp.is_pane_b_visible())
  assert_eq(events, ["vis:true,true", "change:collapsed=false", "vis:true,false"])
  assert_eq(pane_a_vis_in_change, [true])

  // 5. Second-mode collapse & zero-width set_second_visible flip (geom unchanged).
  let vis_log_2 : Array[(Bool, Bool)] = []
  let sp2 = @widgets.SplitPane::try_new(
    rt,
    layout,
    scene,
    router,
    owner~,
    config=@widgets.SplitPaneConfig::new(
      direction=Horizontal,
      width=400.0,
      height=200.0,
      initial_size=10.0,
      min_first=80.0,
      min_second=80.0,
      divider_size=6.0,
      collapse_threshold=Some(40.0),
      sized_pane=Second,
    ),
  ).unwrap()
  sp2.set_on_pane_visibility_change(Some((a, b) => vis_log_2.push((a, b))))
  // Initially collapsed in Second mode -> pane_b_scene starts hidden, divider visible.
  assert_true(sp2.is_collapsed())
  assert_true(scene.is_effectively_visible(sp2.pane_a_scene()))
  assert_true(scene.is_effectively_visible(sp2.divider_scene()))
  assert_false(scene.is_effectively_visible(sp2.pane_b_scene()))
  assert_true(sp2.is_pane_a_visible())
  assert_false(sp2.is_pane_b_visible())

  // Expand via set_second_size -> pane_b_scene becomes visible.
  ignore(sp2.set_second_size(140.0))
  assert_false(sp2.is_collapsed())
  assert_true(scene.is_effectively_visible(sp2.pane_b_scene()))
  assert_eq(vis_log_2, [(true, true)])

  // Shrink container to 0.0 width so geom stays identical across set_second_visible toggles.
  vis_log_2.clear()
  sp2.set_size(0.0, 200.0)
  sp2.set_second_visible(false)
  assert_false(scene.is_effectively_visible(sp2.pane_b_scene()))
  assert_false(scene.is_effectively_visible(sp2.divider_scene()))
  assert_eq(vis_log_2, [(true, false)])
  sp2.set_second_visible(true)
  assert_true(scene.is_effectively_visible(sp2.pane_b_scene()))
  assert_true(scene.is_effectively_visible(sp2.divider_scene()))
  assert_eq(vis_log_2, [(true, false), (true, true)])

  sp_ref.val = None
  owner.dispose()
  assert_false(sp.is_user_resizing())
  router.dispose()
  scene.dispose()
  assert_true(layout.diagnostics().is_clean())
  assert_true(scene.diagnostics().is_strictly_clean())
  assert_true(router.diagnostics().is_strictly_clean())
  assert_true(rt.diagnostics().is_clean())
}
