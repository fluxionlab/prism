///|
test "M-03.2 F-04: VirtualHost appearance hot-switch, system_is_dark isolation, reactive effective_is_dark, and clean teardown" {
  let effective_runs : Ref[Int32] = Ref(0)
  let observed_effective : Array[Bool] = []
  let observed_system : Array[Bool] = []
  let observed_app : Array[@app.WindowAppearance] = []
  let host = @app.VirtualHost::new(
    width=320.0,
    height=200.0,
    ctx => {
      let scope = ctx.scope()
      ignore(
        scope.with_scope(() => {
          @delta.autorun_with_options(
            ctx.runtime(),
            scheduler=ctx.scheduler(),
            _c => {
              effective_runs.val = effective_runs.val + 1
              observed_effective.push(ctx.effective_is_dark())
            },
          )
        }),
      )
      ignore(
        scope.with_scope(() => {
          @delta.autorun_with_options(
            ctx.runtime(),
            scheduler=ctx.scheduler(),
            _c => {
              observed_system.push(ctx.system_is_dark())
              observed_app.push(ctx.window_appearance())
            },
          )
        }),
      )
      @app.box(ctx)
      ..style(@layout.flex_column().with_size(@layout.px(320.0), @layout.px(200.0)))
      ..bind_background(() => {
        if ctx.effective_is_dark() {
          @locus.Color::from_rgb8(24, 24, 28)
        } else {
          @locus.Color::from_rgb8(245, 245, 248)
        }
      })
      ..children(body => {
        @app.text(body, () => {
          let mode = match ctx.window_appearance() {
            @app.WindowAppearance::System => "SYS"
            @app.WindowAppearance::Light => "LIGHT"
            @app.WindowAppearance::Dark => "DARK"
          }
          "APP=" +
          mode +
          " SYS=" +
          ctx.system_is_dark().to_string() +
          " EFF=" +
          ctx.effective_is_dark().to_string()
        }).mount()
      })
      .mount()
    },
  )

  // Initial state: System, system_is_dark = false, effective_is_dark = false.
  assert_eq(host.window_appearance(), @app.WindowAppearance::System)
  assert_false(host.system_is_dark())
  assert_false(host.effective_is_dark())
  assert_eq(observed_effective, [false])
  assert_eq(observed_system, [false])
  assert_eq(observed_app, [@app.WindowAppearance::System])

  // 1. Host OS switches to Dark via real wire event -> effective flips to true.
  let f1 = host.set_system_dark(true).unwrap()
  assert_false(f1.is_noop())
  assert_true(host.system_is_dark())
  assert_true(host.effective_is_dark())
  assert_eq(host.window_appearance(), @app.WindowAppearance::System)
  assert_eq(observed_effective, [false, true])

  // Redundant identical system_dark=true produces no-op frame and zero extra autoruns.
  let runs_before_noop = effective_runs.val
  let f_noop = host.set_system_dark(true).unwrap()
  assert_true(f_noop.is_noop())
  assert_eq(effective_runs.val, runs_before_noop)

  // 2. Per-window override to Light MUST NOT pollute system_is_dark().
  assert_true(host.request_set_appearance(@app.WindowAppearance::Light))
  let reqs1 = host.drain_lifecycle_requests()
  assert_eq(reqs1, [
    @app.WindowLifecycleRequest::SetWindowAppearance(
      appearance=@app.WindowAppearance::Light,
    ),
  ])
  assert_eq(host.window_appearance(), @app.WindowAppearance::Light)
  assert_true(host.system_is_dark())
  assert_false(host.effective_is_dark())
  let f2 = host.render_frame().unwrap()
  assert_false(f2.is_noop())
  assert_eq(observed_effective, [false, true, false])

  // 3. While overridden to Light, OS switches to Light then back to Dark:
  //    system_is_dark tracks OS accurately, effective_is_dark stays false (no redundant effective autorun!).
  let runs_locked_light = effective_runs.val
  ignore(host.set_system_dark(false).unwrap())
  assert_false(host.system_is_dark())
  assert_false(host.effective_is_dark())
  assert_eq(effective_runs.val, runs_locked_light)

  ignore(host.set_system_dark(true).unwrap())
  assert_true(host.system_is_dark())
  assert_false(host.effective_is_dark())
  assert_eq(effective_runs.val, runs_locked_light)

  // 4. Override to Dark while OS is Dark, then OS goes Light: effective stays true, system becomes false.
  assert_true(host.request_set_appearance(@app.WindowAppearance::Dark))
  ignore(host.drain_lifecycle_requests())
  ignore(host.render_frame().unwrap())
  assert_eq(host.window_appearance(), @app.WindowAppearance::Dark)
  assert_true(host.effective_is_dark())
  assert_true(host.system_is_dark())

  let runs_locked_dark = effective_runs.val
  ignore(host.set_system_dark(false).unwrap())
  assert_false(host.system_is_dark())
  assert_true(host.effective_is_dark())
  assert_eq(effective_runs.val, runs_locked_dark)

  // 5. Switch back to System -> immediately reflects latest system_is_dark (false)!
  assert_true(host.request_set_appearance(@app.WindowAppearance::System))
  let reqs2 = host.drain_lifecycle_requests()
  assert_eq(reqs2, [
    @app.WindowLifecycleRequest::SetWindowAppearance(
      appearance=@app.WindowAppearance::System,
    ),
  ])
  ignore(host.render_frame().unwrap())
  assert_eq(host.window_appearance(), @app.WindowAppearance::System)
  assert_false(host.system_is_dark())
  assert_false(host.effective_is_dark())

  // And subsequent OS Dark immediately flips effective_is_dark back to true.
  ignore(host.set_system_dark(true).unwrap())
  assert_true(host.system_is_dark())
  assert_true(host.effective_is_dark())

  // 6. Lifecycle hook forwarding & rejection semantics.
  let forwarded : Array[@app.WindowLifecycleRequest] = []
  host
  .app_session()
  .set_lifecycle_handler(
    Some(req => {
      forwarded.push(req)
      false
    }),
  )
  assert_false(host.request_set_appearance(@app.WindowAppearance::Light))
  assert_eq(forwarded, [
    @app.WindowLifecycleRequest::SetWindowAppearance(
      appearance=@app.WindowAppearance::Light,
    ),
  ])
  // Rejected request must NOT mutate window_appearance.
  assert_eq(host.window_appearance(), @app.WindowAppearance::System)
  assert_true(host.effective_is_dark())

  host
  .app_session()
  .set_lifecycle_handler(
    Some(req => {
      forwarded.push(req)
      true
    }),
  )
  assert_true(host.request_set_appearance(@app.WindowAppearance::Light))
  assert_eq(host.window_appearance(), @app.WindowAppearance::Light)
  assert_false(host.effective_is_dark())

  // 7. Strict teardown & post-dispose safety.
  ignore(host.close().unwrap())
  assert_false(host.request_set_appearance(@app.WindowAppearance::Dark))
  assert_eq(host.window_appearance(), @app.WindowAppearance::System)
  assert_false(host.system_is_dark())
  assert_false(host.effective_is_dark())
  let diag = host.diagnostics()
  assert_true(diag.is_all_strictly_clean())
  assert_true(diag.session.is_strictly_clean())
  assert_eq(diag.pool_active_count, 0)
  assert_eq(diag.pool_violations, 0)
}

///|
test "M-03.2 F-04: DesktopApp & MultiWindowVirtualHost initial WindowConfig::appearance and multi-window hot-switch isolation" {
  let app = @app.DesktopApp::new(platform=@focus.PlatformKind::MacOS)
  let win_a_init : Ref[(Bool, @app.WindowAppearance)] = Ref(
    (false, @app.WindowAppearance::System),
  )
  let win_b_init : Ref[(Bool, @app.WindowAppearance)] = Ref(
    (false, @app.WindowAppearance::System),
  )

  let h_dark = app
    .open_window(
      config=@app.WindowConfig::new(
        width=300.0,
        height=200.0,
        appearance=@app.WindowAppearance::Dark,
      ),
      ctx => {
        win_a_init.val = (ctx.effective_is_dark(), ctx.window_appearance())
        @app.box(ctx)
        ..style(@layout.flex_column().with_size(@layout.px(300.0), @layout.px(200.0)))
        ..children(b => {
          @app.text(b, () => "A=" + ctx.effective_is_dark().to_string()).mount()
        })
        .mount()
      },
    )
    .unwrap()

  let h_sys = app
    .open_window(
      config=@app.WindowConfig::new(
        width=300.0,
        height=200.0,
        appearance=@app.WindowAppearance::System,
      ),
      ctx => {
        win_b_init.val = (ctx.effective_is_dark(), ctx.window_appearance())
        @app.box(ctx)
        ..style(@layout.flex_column().with_size(@layout.px(300.0), @layout.px(200.0)))
        ..children(b => {
          @app.text(b, () => "B=" + ctx.effective_is_dark().to_string()).mount()
        })
        .mount()
      },
    )
    .unwrap()

  // Frame 0 initial WindowConfig::appearance consistency.
  assert_eq(win_a_init.val, (true, @app.WindowAppearance::Dark))
  assert_eq(win_b_init.val, (false, @app.WindowAppearance::System))
  assert_eq(app.window_appearance(h_dark), Ok(@app.WindowAppearance::Dark))
  assert_eq(app.effective_is_dark(h_dark), Ok(true))
  assert_eq(app.system_is_dark(h_dark), Ok(false))
  assert_eq(app.window_appearance(h_sys), Ok(@app.WindowAppearance::System))
  assert_eq(app.effective_is_dark(h_sys), Ok(false))
  assert_eq(app.system_is_dark(h_sys), Ok(false))

  // Broadcast system dark=true to both windows:
  // h_dark keeps effective=true, h_sys flips effective=true.
  ignore(app.set_system_dark(h_dark, true).unwrap())
  ignore(app.set_system_dark(h_sys, true).unwrap())
  assert_eq(app.system_is_dark(h_dark), Ok(true))
  assert_eq(app.effective_is_dark(h_dark), Ok(true))
  assert_eq(app.system_is_dark(h_sys), Ok(true))
  assert_eq(app.effective_is_dark(h_sys), Ok(true))

  // Hot-switch h_dark to Light: h_dark becomes effective=false, h_sys unaffected (true).
  assert_eq(
    app.request_set_appearance(h_dark, @app.WindowAppearance::Light),
    Ok(true),
  )
  ignore(app.render_frame(h_dark).unwrap())
  assert_eq(app.effective_is_dark(h_dark), Ok(false))
  assert_eq(app.system_is_dark(h_dark), Ok(true))
  assert_eq(app.effective_is_dark(h_sys), Ok(true))

  // Hot-switch h_dark back to System: immediately inherits system_is_dark (true).
  assert_eq(
    app.request_set_appearance(h_dark, @app.WindowAppearance::System),
    Ok(true),
  )
  ignore(app.render_frame(h_dark).unwrap())
  assert_eq(app.effective_is_dark(h_dark), Ok(true))

  // Close windows and verify stale handle rejection + runtime cleanliness.
  ignore(app.close_window(h_dark).unwrap())
  assert_eq(
    app.request_set_appearance(h_dark, @app.WindowAppearance::Dark),
    Err(@app.WindowError::StaleWindowHandle),
  )
  assert_eq(
    app.effective_is_dark(h_dark),
    Err(@app.WindowError::StaleWindowHandle),
  )
  assert_eq(
    app.system_is_dark(h_dark),
    Err(@app.WindowError::StaleWindowHandle),
  )
  assert_eq(
    app.window_appearance(h_dark),
    Err(@app.WindowError::StaleWindowHandle),
  )
  ignore(app.close_window(h_sys).unwrap())
  assert_true(app.is_runtime_clean())
}
