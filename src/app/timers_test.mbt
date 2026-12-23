///|
test "F-03: set_timeout lifecycle, cancellation, clamping, and Int64 overflow safety" {
  let fired : Ref[Int32] = Ref(0)
  let zero_fired : Ref[Int32] = Ref(0)
  let neg_fired : Ref[Int32] = Ref(0)
  let huge_fired : Ref[Int32] = Ref(0)
  let cancel_fired : Ref[Int32] = Ref(0)
  let h_main : Ref[@app.TimerHandle?] = Ref(None)
  let h_cancel : Ref[@app.TimerHandle?] = Ref(None)
  let h_huge : Ref[@app.TimerHandle?] = Ref(None)
  let root_ctx_ref : Ref[@app.ViewCtx?] = Ref(None)

  let root : (@app.ViewCtx) -> Unit = ctx => {
    root_ctx_ref.val = Some(ctx)
    @app.box(ctx)
    ..style(@layout.flex_column().with_size(@layout.px(200.0), @layout.px(100.0)))
    .mount()
  }

  let host = @app.VirtualHost::new(root, width=200.0, height=100.0)
  let wake_count : Ref[Int32] = Ref(0)
  host.app_session().set_request_frame_handler(Some(() => {
    wake_count.val = wake_count.val + 1
    true
  }))

  assert_false(host.has_active_timers_or_animations())
  assert_false(host.advance_clock(100L))
  assert_eq(host.app_session().clock_ms(), 100L)

  let ctx = root_ctx_ref.val.unwrap()
  let th1 = ctx.set_timeout(delay_ms=250L, () => fired.val = fired.val + 1)
  let th2 = ctx.set_timeout(delay_ms=150L, () => {
    cancel_fired.val = cancel_fired.val + 1
  })
  h_main.val = Some(th1)
  h_cancel.val = Some(th2)

  assert_true(th1.id() > 0L)
  assert_true(th2.id() > th1.id())
  assert_true(th1.is_active())
  assert_true(th2.is_active())
  assert_true(host.has_active_timers_or_animations())
  assert_eq(wake_count.val, 2)

  // Cancel th2 before deadline.
  assert_true(th2.cancel())
  assert_false(th2.is_active())
  assert_false(th2.cancel())
  assert_true(host.has_active_timers_or_animations())

  // Advancing to 250L (old th2 deadline) and 349L (1ms before th1) produces no firing.
  assert_false(host.advance_clock(250L))
  assert_eq(cancel_fired.val, 0)
  assert_false(host.advance_clock(349L))
  assert_eq(fired.val, 0)
  assert_true(th1.is_active())

  // Backward timestamp ignored.
  assert_false(host.advance_clock(50L))
  assert_eq(host.app_session().clock_ms(), 349L)
  assert_eq(fired.val, 0)

  // Exact deadline 350L fires th1 once and stops pump.
  assert_true(host.advance_clock(350L))
  assert_eq(fired.val, 1)
  assert_false(th1.is_active())
  assert_false(th1.cancel())
  assert_false(host.has_active_timers_or_animations())
  assert_false(host.advance_clock(1000L))
  assert_eq(fired.val, 1)

  // Zero and negative delays clamp safely to 0ms (never abort) and fire at current clock.
  let th_zero = ctx.set_timeout(delay_ms=0L, () => {
    zero_fired.val = zero_fired.val + 1
  })
  let th_neg = ctx.set_timeout(delay_ms=-500L, () => {
    neg_fired.val = neg_fired.val + 1
  })
  assert_true(th_zero.is_active())
  assert_true(th_neg.is_active())
  assert_true(host.has_active_timers_or_animations())
  assert_true(host.advance_clock(1000L))
  assert_eq(zero_fired.val, 1)
  assert_eq(neg_fired.val, 1)
  assert_false(host.has_active_timers_or_animations())

  // Overflow-safe saturating huge delay does not wrap negative or fire early.
  let th_huge = ctx.set_timeout(delay_ms=9223372036854775807L, () => {
    huge_fired.val = huge_fired.val + 1
  })
  h_huge.val = Some(th_huge)
  assert_true(th_huge.is_active())
  assert_false(host.advance_clock(1_000_000L))
  assert_eq(huge_fired.val, 0)
  assert_true(th_huge.cancel())
  assert_false(host.has_active_timers_or_animations())

  h_main.val = None
  h_cancel.val = None
  h_huge.val = None
  root_ctx_ref.val = None
  ignore(host.close().unwrap())
  assert_true(host.diagnostics().is_all_strictly_clean())
}

///|
test "F-03: set_interval cadence, non-positive clamp, reentrant self-cancel, and bounded jump" {
  let ticks : Ref[Int32] = Ref(0)
  let self_cancel_ticks : Ref[Int32] = Ref(0)
  let clamp_ticks : Ref[Int32] = Ref(0)
  let jump_ticks : Ref[Int32] = Ref(0)
  let root_ctx_ref : Ref[@app.ViewCtx?] = Ref(None)

  let root : (@app.ViewCtx) -> Unit = ctx => {
    root_ctx_ref.val = Some(ctx)
    @app.box(ctx)
    ..style(@layout.flex_column().with_size(@layout.px(200.0), @layout.px(100.0)))
    .mount()
  }

  let host = @app.VirtualHost::new(root, width=200.0, height=100.0)
  let ctx = root_ctx_ref.val.unwrap()

  // Regular interval of 100ms.
  let iv = ctx.set_interval(interval_ms=100L, () => ticks.val = ticks.val + 1)
  assert_true(iv.is_active())
  assert_true(host.has_active_timers_or_animations())

  assert_false(host.advance_clock(99L))
  assert_eq(ticks.val, 0)
  assert_true(host.advance_clock(100L))
  assert_eq(ticks.val, 1)
  assert_true(iv.is_active())

  // Jump across two periods (100 -> 350): fires for 200 and 300, next due is 400.
  assert_true(host.advance_clock(350L))
  assert_eq(ticks.val, 3)
  assert_false(host.advance_clock(399L))
  assert_true(host.advance_clock(400L))
  assert_eq(ticks.val, 4)
  assert_true(iv.cancel())
  assert_false(host.has_active_timers_or_animations())

  // Reentrant self-cancellation on 3rd tick.
  let self_handle : Ref[@app.TimerHandle?] = Ref(None)
  let h = ctx.set_interval(interval_ms=50L, () => {
    self_cancel_ticks.val = self_cancel_ticks.val + 1
    if self_cancel_ticks.val >= 3 {
      match self_handle.val {
        Some(sh) => ignore(sh.cancel())
        None => ()
      }
    }
  })
  self_handle.val = Some(h)
  assert_true(host.advance_clock(450L))
  assert_eq(self_cancel_ticks.val, 1)
  assert_true(h.is_active())
  assert_true(host.advance_clock(700L))
  assert_eq(self_cancel_ticks.val, 3)
  assert_false(h.is_active())
  assert_false(host.has_active_timers_or_animations())
  self_handle.val = None

  // Non-positive interval_ms clamps safely to 1ms (never aborts).
  let clamped = ctx.set_interval(interval_ms=0L, () => {
    clamp_ticks.val = clamp_ticks.val + 1
  })
  let neg_clamped = ctx.set_interval(interval_ms=-25L, () => {
    clamp_ticks.val = clamp_ticks.val + 10
  })
  assert_true(clamped.is_active())
  assert_true(neg_clamped.is_active())
  assert_true(host.advance_clock(701L))
  assert_eq(clamp_ticks.val, 11)
  assert_true(clamped.cancel())
  assert_true(neg_clamped.cancel())
  assert_false(host.has_active_timers_or_animations())

  // Massive clock jump is strictly bounded to 1024 executions per step and
  // fast-forwards overdue intervals so subsequent ticks at the same timestamp do not stall.
  let fast_iv = ctx.set_interval(interval_ms=10L, () => {
    jump_ticks.val = jump_ticks.val + 1
  })
  assert_true(host.advance_clock(10_000_000L))
  assert_eq(jump_ticks.val, 1024)
  assert_true(fast_iv.is_active())
  // Same timestamp does not replay another 1024 stale bursts.
  assert_false(host.advance_clock(10_000_000L))
  assert_eq(jump_ticks.val, 1024)
  // Next real period resumes cleanly.
  assert_true(host.advance_clock(10_000_010L))
  assert_eq(jump_ticks.val, 1025)
  assert_true(fast_iv.cancel())
  assert_false(host.has_active_timers_or_animations())

  // Self-spawning 0ms timeout chain is also bounded to 1024 per step.
  let chain_count : Ref[Int32] = Ref(0)
  let chain_active : Ref[Bool] = Ref(true)
  fn schedule_chain(c : @app.ViewCtx) -> Unit {
    ignore(
      c.set_timeout(delay_ms=0L, () => {
        chain_count.val = chain_count.val + 1
        if chain_active.val {
          schedule_chain(c)
        }
      }),
    )
  }
  schedule_chain(ctx)
  assert_true(host.advance_clock(10_000_010L))
  assert_eq(chain_count.val, 1024)
  chain_active.val = false
  // Drain the one remaining queued 0ms timeout cleanly.
  assert_true(host.advance_clock(10_000_010L))
  assert_eq(chain_count.val, 1025)
  assert_false(host.has_active_timers_or_animations())

  root_ctx_ref.val = None
  ignore(host.close().unwrap())
  assert_true(host.diagnostics().is_all_strictly_clean())
}

///|
test "F-03: deterministic (due_ms, seq) order, cross-cancel, reentrant spawn, and scope dispose" {
  let order : Array[String] = []
  let root_ctx_ref : Ref[@app.ViewCtx?] = Ref(None)

  let root : (@app.ViewCtx) -> Unit = ctx => {
    root_ctx_ref.val = Some(ctx)
    @app.box(ctx)
    ..style(@layout.flex_column().with_size(@layout.px(200.0), @layout.px(100.0)))
    .mount()
  }

  let host = @app.VirtualHost::new(root, width=200.0, height=100.0)
  let ctx = root_ctx_ref.val.unwrap()

  // Schedule out-of-order deadlines and tie-breaking same deadlines.
  ignore(ctx.set_timeout(delay_ms=100L, () => order.push("due100_seq1")))
  ignore(ctx.set_timeout(delay_ms=50L, () => order.push("due50_seq2")))
  ignore(ctx.set_timeout(delay_ms=100L, () => order.push("due100_seq3")))
  ignore(ctx.set_timeout(delay_ms=50L, () => order.push("due50_seq4")))

  // Callback cancelling a later timer due at the same timestamp, and spawning a 0ms + 20ms timer.
  let victim_ref : Ref[@app.TimerHandle?] = Ref(None)
  ignore(
    ctx.set_timeout(delay_ms=100L, () => {
      order.push("killer_100")
      match victim_ref.val {
        Some(v) => ignore(v.cancel())
        None => ()
      }
      ignore(ctx.set_timeout(delay_ms=0L, () => order.push("spawned_0ms")))
      ignore(ctx.set_timeout(delay_ms=20L, () => order.push("spawned_20ms")))
    }),
  )
  let victim = ctx.set_timeout(delay_ms=100L, () => order.push("victim_never"))
  victim_ref.val = Some(victim)

  // Callback disposing a child scope cancels that child scope's timer due at the same timestamp.
  let child_scope = ctx.runtime().try_create_child_scope(owner=ctx.scope()).unwrap()
  ignore(
    ctx.set_timeout(delay_ms=100L, () => {
      order.push("dispose_child_100")
      child_scope.dispose()
    }),
  )
  ignore(
    ctx.set_timeout(
      delay_ms=100L,
      () => order.push("child_never"),
      scope=child_scope,
    ),
  )

  assert_true(host.advance_clock(100L))
  assert_eq(order, [
    "due50_seq2", "due50_seq4", "due100_seq1", "due100_seq3", "killer_100", "dispose_child_100",
    "spawned_0ms",
  ])
  assert_false(victim.is_active())
  assert_true(host.has_active_timers_or_animations())

  assert_false(host.advance_clock(119L))
  assert_true(host.advance_clock(120L))
  assert_eq(order[order.length() - 1], "spawned_20ms")
  assert_false(host.has_active_timers_or_animations())

  victim_ref.val = None
  root_ctx_ref.val = None
  ignore(host.close().unwrap())
  assert_true(host.diagnostics().is_all_strictly_clean())
}

///|
test "F-03: Debouncer trigger reset, cancel, set_delay_ms, reentrant trigger, and scope cleanup" {
  let runs : Ref[Int32] = Ref(0)
  let reenter_once : Ref[Bool] = Ref(false)
  let seen_pending_in_cb : Ref[Bool] = Ref(true)
  let db_ref : Ref[@app.Debouncer?] = Ref(None)
  let root_ctx_ref : Ref[@app.ViewCtx?] = Ref(None)

  let root : (@app.ViewCtx) -> Unit = ctx => {
    root_ctx_ref.val = Some(ctx)
    let db = ctx.debouncer(delay_ms=200L, () => {
      runs.val = runs.val + 1
      match db_ref.val {
        Some(d) => {
          seen_pending_in_cb.val = d.is_pending()
          if reenter_once.val {
            reenter_once.val = false
            ignore(d.trigger())
          }
        }
        None => ()
      }
    })
    db_ref.val = Some(db)
    @app.box(ctx)
    ..style(@layout.flex_column().with_size(@layout.px(200.0), @layout.px(100.0)))
    .mount()
  }

  let host = @app.VirtualHost::new(root, width=200.0, height=100.0)
  let db = db_ref.val.unwrap()
  assert_eq(db.delay_ms(), 200L)
  assert_false(db.is_pending())
  assert_false(db.cancel())
  assert_false(host.has_active_timers_or_animations())

  // First trigger at t=100 -> due 300.
  assert_false(host.advance_clock(100L))
  assert_true(db.trigger())
  assert_true(db.is_pending())
  assert_true(host.has_active_timers_or_animations())

  // Advance to t=250 (not due yet), then re-trigger -> resets due to 450.
  assert_false(host.advance_clock(250L))
  assert_eq(runs.val, 0)
  assert_true(db.trigger())
  assert_true(db.is_pending())

  // Old deadline t=300 and t=449 do NOT fire.
  assert_false(host.advance_clock(300L))
  assert_false(host.advance_clock(449L))
  assert_eq(runs.val, 0)

  // Exact reset deadline t=450 fires once and stops pump.
  assert_true(host.advance_clock(450L))
  assert_eq(runs.val, 1)
  assert_false(seen_pending_in_cb.val)
  assert_false(db.is_pending())
  assert_false(host.has_active_timers_or_animations())

  // Cancel aborts pending invocation while keeping Debouncer reusable.
  assert_true(db.trigger())
  assert_true(db.is_pending())
  assert_true(db.cancel())
  assert_false(db.is_pending())
  assert_false(db.cancel())
  assert_false(host.has_active_timers_or_animations())
  assert_false(host.advance_clock(700L))
  assert_eq(runs.val, 1)

  // set_delay_ms updates subsequent triggers and clamps negatives safely.
  db.set_delay_ms(50L)
  assert_eq(db.delay_ms(), 50L)
  reenter_once.val = true
  assert_true(db.trigger())
  assert_true(host.advance_clock(750L))
  assert_eq(runs.val, 2)
  // Reentrant trigger inside callback left debouncer pending for t=800!
  assert_true(db.is_pending())
  assert_true(host.has_active_timers_or_animations())
  assert_true(host.advance_clock(800L))
  assert_eq(runs.val, 3)
  assert_false(db.is_pending())
  assert_false(host.has_active_timers_or_animations())

  db.set_delay_ms(-40L)
  assert_eq(db.delay_ms(), 0L)
  assert_true(db.trigger())
  assert_true(host.advance_clock(800L))
  assert_eq(runs.val, 4)
  assert_false(host.has_active_timers_or_animations())

  db_ref.val = None
  root_ctx_ref.val = None
  ignore(host.close().unwrap())
  assert_true(host.diagnostics().is_all_strictly_clean())
}

///|
test "F-03: mount_dynamic unmount, dead/foreign scope rejection, and active teardown strict cleanliness" {
  let show_child_ref : Ref[@delta.Atom[Bool]?] = Ref(None)
  let child_hits : Ref[Int32] = Ref(0)
  let child_timeout_ref : Ref[@app.TimerHandle?] = Ref(None)
  let child_interval_ref : Ref[@app.TimerHandle?] = Ref(None)
  let child_debouncer_ref : Ref[@app.Debouncer?] = Ref(None)
  let root_ctx_ref : Ref[@app.ViewCtx?] = Ref(None)

  let root : (@app.ViewCtx) -> Unit = ctx => {
    root_ctx_ref.val = Some(ctx)
    let show_child = ctx.atom(true)
    show_child_ref.val = Some(show_child)
    @app.box(ctx)
    ..style(@layout.flex_column().with_size(@layout.px(200.0), @layout.px(100.0)))
    ..children(col => {
      col.mount_dynamic(() => show_child.get(), dyn_ctx => {
        child_timeout_ref.val = Some(
          dyn_ctx.set_timeout(delay_ms=100L, () => {
            child_hits.val = child_hits.val + 1
          }),
        )
        child_interval_ref.val = Some(
          dyn_ctx.set_interval(interval_ms=60L, () => {
            child_hits.val = child_hits.val + 10
          }),
        )
        let db = dyn_ctx.debouncer(delay_ms=80L, () => {
          child_hits.val = child_hits.val + 100
        })
        ignore(db.trigger())
        child_debouncer_ref.val = Some(db)
      })
    })
    .mount()
  }

  let host = @app.VirtualHost::new(root, width=200.0, height=100.0)
  let h_to = child_timeout_ref.val.unwrap()
  let h_iv = child_interval_ref.val.unwrap()
  let db = child_debouncer_ref.val.unwrap()
  assert_true(h_to.is_active())
  assert_true(h_iv.is_active())
  assert_true(db.is_pending())
  assert_true(host.has_active_timers_or_animations())

  // Unmount dynamic child before any timer fires -> all 3 timers immediately cleaned up.
  show_child_ref.val.unwrap().set(false)
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  assert_false(h_to.is_active())
  assert_false(h_iv.is_active())
  assert_false(db.is_pending())
  assert_false(db.trigger())
  assert_false(host.has_active_timers_or_animations())

  assert_false(host.advance_clock(500L))
  assert_eq(child_hits.val, 0)

  // Dead scope and foreign-runtime scope are safely rejected.
  let ctx = root_ctx_ref.val.unwrap()
  let dead_scope = ctx.runtime().try_create_child_scope(owner=ctx.scope()).unwrap()
  dead_scope.dispose()
  let dead_to = ctx.set_timeout(delay_ms=10L, () => child_hits.val = 999, scope=dead_scope)
  let dead_iv = ctx.set_interval(interval_ms=10L, () => child_hits.val = 999, scope=dead_scope)
  let dead_db = ctx.debouncer(delay_ms=10L, () => child_hits.val = 999, scope=dead_scope)
  assert_eq(dead_to.id(), 0L)
  assert_false(dead_to.is_active())
  assert_eq(dead_iv.id(), 0L)
  assert_false(dead_iv.is_active())
  assert_false(dead_db.trigger())
  assert_false(dead_db.is_pending())
  assert_false(host.has_active_timers_or_animations())

  let foreign_rt = @delta.Runtime::new()
  let foreign_scope = foreign_rt.create_scope()
  let foreign_to = ctx.set_timeout(delay_ms=10L, () => child_hits.val = 999, scope=foreign_scope)
  let foreign_db = ctx.debouncer(delay_ms=10L, () => child_hits.val = 999, scope=foreign_scope)
  assert_eq(foreign_to.id(), 0L)
  assert_false(foreign_to.is_active())
  assert_false(foreign_db.trigger())
  assert_false(host.has_active_timers_or_animations())
  foreign_scope.dispose()

  // Arm fresh timers on root scope, then close host while still armed -> strictly clean!
  ignore(ctx.set_timeout(delay_ms=1000L, () => child_hits.val = 777))
  ignore(ctx.set_interval(interval_ms=250L, () => child_hits.val = 888))
  let root_db = ctx.debouncer(delay_ms=500L, () => child_hits.val = 999)
  assert_true(root_db.trigger())
  assert_true(host.has_active_timers_or_animations())

  child_timeout_ref.val = None
  child_interval_ref.val = None
  child_debouncer_ref.val = None
  root_ctx_ref.val = None
  ignore(host.close().unwrap())
  assert_true(host.diagnostics().is_all_strictly_clean())
  assert_false(root_db.trigger())
  assert_false(root_db.is_pending())
  assert_eq(child_hits.val, 0)
}

///|
test "F-03: MultiWindowVirtualHost timer isolation and CaretBlinkTick due-0ms step" {
  let hits_a : Ref[Int32] = Ref(0)
  let hits_b : Ref[Int32] = Ref(0)
  let zero_blink_hits : Ref[Int32] = Ref(0)
  let ctx_a_ref : Ref[@app.ViewCtx?] = Ref(None)

  let app = @app.DesktopApp::new()
  let win_a = app
    .open_window(
      ctx => {
        ctx_a_ref.val = Some(ctx)
        ignore(ctx.set_timeout(delay_ms=200L, () => hits_a.val = hits_a.val + 1))
        @app.box(ctx)
        ..style(@layout.flex_column().with_size(@layout.px(160.0), @layout.px(80.0)))
        .mount()
      },
      config=@app.WindowConfig::new(width=160.0, height=80.0),
    )
    .unwrap()
  let win_b = app
    .open_window(
      ctx => {
        ignore(ctx.set_timeout(delay_ms=500L, () => hits_b.val = hits_b.val + 1))
        @app.box(ctx)
        ..style(@layout.flex_column().with_size(@layout.px(160.0), @layout.px(80.0)))
        .mount()
      },
      config=@app.WindowConfig::new(width=160.0, height=80.0),
    )
    .unwrap()

  assert_eq(app.has_active_timers_or_animations(win_a), Ok(true))
  assert_eq(app.has_active_timers_or_animations(win_b), Ok(true))

  assert_eq(app.advance_clock(win_a, 200L), Ok(true))
  assert_eq(hits_a.val, 1)
  assert_eq(hits_b.val, 0)
  assert_eq(app.has_active_timers_or_animations(win_a), Ok(false))
  assert_eq(app.has_active_timers_or_animations(win_b), Ok(true))

  // Schedule 0ms timeout on win_a at t=200L and verify CaretBlinkTick steps it without forging clock.
  ignore(
    ctx_a_ref.val
    .unwrap()
    .set_timeout(delay_ms=0L, () => zero_blink_hits.val = zero_blink_hits.val + 1),
  )
  assert_eq(app.has_active_timers_or_animations(win_a), Ok(true))
  ignore(app.dispatch_event(win_a, @wire.HostEvent::CaretBlinkTick).unwrap())
  assert_eq(zero_blink_hits.val, 1)
  assert_eq(app.has_active_timers_or_animations(win_a), Ok(false))

  assert_eq(app.advance_clock(win_b, 500L), Ok(true))
  assert_eq(hits_b.val, 1)
  assert_eq(app.has_active_timers_or_animations(win_b), Ok(false))

  ctx_a_ref.val = None
  ignore(app.close_window(win_a).unwrap())
  ignore(app.close_window(win_b).unwrap())
  assert_true(app.is_runtime_clean())
}
