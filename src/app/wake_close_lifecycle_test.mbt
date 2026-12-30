///|
test "M-02.1: ViewCtx/AppSession/DesktopRuntime request_frame default, hooked, and disposed behavior" {
  let rt = @app.DesktopRuntime::new()
  let pool = @app.ShapedTextPool::new()
  let wake_from_view : Ref[Int32] = Ref(0)
  let wake_ctx_ref : Ref[@app.ViewCtx?] = Ref(None)

  let h = rt
    .create_window(
      ctx => {
        wake_ctx_ref.val = Some(ctx)
        @app.box(ctx)
        ..style(@layout.flex_column().with_size(@layout.px(320.0), @layout.px(200.0)))
        ..children(c => {
          @app.button(c, () => "Wake")
          ..style(@layout.block_style().with_size(@layout.px(100.0), @layout.px(36.0)))
          ..on_click(() => {
            if c.request_frame() {
              wake_from_view.val = wake_from_view.val + 1
            }
          })
          .mount()
        })
        .mount()
      },
      width=320.0,
      height=200.0,
    )
    .unwrap()

  // Default isomorphic behavior (no native hook attached): records request and returns true.
  assert_false(rt.take_window_frame_requested(h).unwrap())
  assert_eq(rt.window_request_frame_count(h).unwrap(), 0)
  assert_true(rt.request_frame(h))
  assert_true(rt.take_window_frame_requested(h).unwrap())
  assert_false(rt.take_window_frame_requested(h).unwrap())
  assert_eq(rt.window_request_frame_count(h).unwrap(), 1)

  // Attach native-style wake delegate and verify both DesktopRuntime::request_frame and ViewCtx::request_frame invoke it.
  let hook_calls : Ref[Int32] = Ref(0)
  let hook_ret : Ref[Bool] = Ref(true)
  rt
    .set_window_request_frame_handler(
      h,
      Some(() => {
        hook_calls.val = hook_calls.val + 1
        hook_ret.val
      }),
    )
    .unwrap()

  assert_true(rt.request_frame(h))
  assert_eq(hook_calls.val, 1)
  assert_eq(rt.window_request_frame_count(h).unwrap(), 2)

  // Render frame 0, then click button at (50, 18) to invoke ViewCtx::request_frame().
  let f0_bytes = rt.render_frame_wire(h, pool).unwrap()
  let f0 = @wire.decode_frame_commit(f0_bytes).unwrap()
  pool.apply_commit(f0)
  rt.ack_frame(h, f0.frame_seq).unwrap()

  let down_bytes = rt
    .dispatch_event(
      h,
      @wire.HostEvent::PointerDown(
        pointer_id=1,
        x=50.0,
        y=18.0,
        button=@locus.MouseButton::Left,
        click_count=1,
        modifiers=0,
      ),
      pool,
    )
    .unwrap()
  let fd = @wire.decode_frame_commit(down_bytes).unwrap()
  pool.apply_commit(fd)
  rt.ack_frame(h, fd.frame_seq).unwrap()

  let up_bytes = rt
    .dispatch_event(
      h,
      @wire.HostEvent::PointerUp(
        pointer_id=1,
        x=50.0,
        y=18.0,
        button=@locus.MouseButton::Left,
        click_count=1,
        modifiers=0,
      ),
      pool,
    )
    .unwrap()
  let fu = @wire.decode_frame_commit(up_bytes).unwrap()
  pool.apply_commit(fu)
  rt.ack_frame(h, fu.frame_seq).unwrap()
  assert_eq(wake_from_view.val, 1)
  assert_eq(hook_calls.val, 2)

  // Hook returning false propagates cleanly.
  hook_ret.val = false
  assert_false(rt.request_frame(h))
  assert_eq(hook_calls.val, 3)

  // Destroy window: subsequent request_frame on stale handle & disposed ViewCtx returns false.
  let td_bytes = rt.destroy_window_wire(h, pool).unwrap()
  pool.apply_commit(@wire.decode_frame_commit(td_bytes).unwrap())
  assert_false(rt.request_frame(h))
  assert_false(wake_ctx_ref.val.unwrap().request_frame())
  assert_eq(hook_calls.val, 3)
  assert_eq(rt.active_window_count(), 0)
  assert_true(rt.query_diagnostics(h).unwrap().is_strictly_clean())
  assert_eq(pool.active_count(), 0)
  assert_eq(pool.violation_count(), 0)
}

///|
test "M-02.1: HostEvent::CloseRequested veto keeps window alive and approval delegates to DesktopRuntime::destroy_window_wire" {
  let allow_close_ref : Ref[@delta.Atom[Bool]?] = Ref(None)
  let show_veto_child_ref : Ref[@delta.Atom[Bool]?] = Ref(None)
  let close_attempts_ref : Ref[@delta.Atom[Int32]?] = Ref(None)

  let host = @app.MultiWindowVirtualHost::new()
  let h = host
    .open_window(
      ctx => {
        let allow_close = ctx.atom(false)
        let show_veto_child = ctx.atom(true)
        let close_attempts = ctx.atom(0)
        allow_close_ref.val = Some(allow_close)
        show_veto_child_ref.val = Some(show_veto_child)
        close_attempts_ref.val = Some(close_attempts)

        // Root interceptor: vetoes until allow_close is true and increments visible counter.
        ctx.on_close_requested(() => {
          close_attempts.set(close_attempts.peek() + 1)
          allow_close.peek()
        })

        @app.box(ctx)
        ..style(@layout.flex_column().with_size(@layout.px(320.0), @layout.px(180.0)))
        ..children(body => {
          @app.text(body, () => "Attempts=" + close_attempts.get().to_string()).mount()
          // Dynamic child scope with a second veto interceptor: unmounting it must clean up its closure!
          body.mount_dynamic(() => show_veto_child.get(), child => {
            child.on_close_requested(() => false)
            @app.static_text(child, "UNSAVED_DRAFT").mount()
          })
        })
        .mount()
      },
      width=320.0,
      height=180.0,
      split_overlay_plane=true,
    )
    .unwrap()

  assert_eq(host.runtime().active_window_count(), 1)
  assert_true(host.runtime().is_window_alive(h))
  assert_true(host.last_drawn_texts_of(h).contains("Attempts=0"))
  assert_true(host.last_drawn_texts_of(h).contains("UNSAVED_DRAFT"))

  // 1. Dispatch CloseRequested while both root and dynamic child veto: window stays alive and UI updates.
  ignore(host.send_event(h, @wire.HostEvent::CloseRequested).unwrap())
  assert_true(host.runtime().is_window_alive(h))
  assert_eq(host.runtime().active_window_count(), 1)
  assert_eq(close_attempts_ref.val.unwrap().peek(), 1)
  assert_true(host.last_drawn_texts_of(h).contains("Attempts=1"))

  // 2. Dispatch CloseRequested via send_event_only while vetoed: returns Ok(None), stays alive.
  let only_vetoed = host.send_event_only(h, @wire.HostEvent::CloseRequested).unwrap()
  assert_true(only_vetoed is None)
  assert_true(host.runtime().is_window_alive(h))
  assert_eq(close_attempts_ref.val.unwrap().peek(), 2)
  ignore(host.render_frame(h).unwrap())
  assert_true(host.last_drawn_texts_of(h).contains("Attempts=2"))

  // 3. Approve root interceptor, but dynamic child still vetoes -> still stays alive!
  allow_close_ref.val.unwrap().set(true)
  ignore(host.send_event(h, @wire.HostEvent::CloseRequested).unwrap())
  assert_true(host.runtime().is_window_alive(h))
  assert_eq(host.runtime().active_window_count(), 1)
  assert_eq(close_attempts_ref.val.unwrap().peek(), 3)

  // 4. Unmount dynamic child scope -> its ScopedCell close interceptor is removed & cleared.
  show_veto_child_ref.val.unwrap().set(false)
  ignore(host.send_event(h, @wire.HostEvent::IdleTick).unwrap())
  assert_false(host.last_drawn_texts_of(h).contains("UNSAVED_DRAFT"))

  // 5. Now CloseRequested is approved -> DesktopRuntime::destroy_window_wire destroys the window cleanly!
  let teardown = host.send_event(h, @wire.HostEvent::CloseRequested).unwrap()
  assert_true(teardown.is_noop())
  assert_false(host.runtime().is_window_alive(h))
  assert_eq(host.runtime().active_window_count(), 0)
  assert_true(host.runtime().query_diagnostics(h).unwrap().is_strictly_clean())
  assert_true(host.runtime().is_runtime_clean())
  let pool = host.pool_of(h).unwrap()
  assert_eq(pool.active_count(), 0)
  assert_eq(pool.violation_count(), 0)

  // Subsequent events on retired handle must fail with StaleWindowHandle.
  assert_eq(
    host.send_event(h, @wire.HostEvent::CloseRequested),
    Err(@app.WindowError::StaleWindowHandle),
  )
}

///|
test "M-02.1: CloseRequested with no interceptors via dispatch_event_only approves and destroys cleanly" {
  let host = @app.MultiWindowVirtualHost::new()
  let h = host
    .open_window(
      ctx => @app.static_text(ctx, "No Interceptor Window").mount(),
      width=300.0,
      height=200.0,
    )
    .unwrap()

  assert_eq(host.runtime().active_window_count(), 1)
  let td = host.send_event_only(h, @wire.HostEvent::CloseRequested).unwrap()
  assert_true(td is Some(_))
  assert_false(host.runtime().is_window_alive(h))
  assert_eq(host.runtime().active_window_count(), 0)
  assert_true(host.runtime().query_diagnostics(h).unwrap().is_strictly_clean())
  assert_true(host.runtime().is_runtime_clean())
  let pool = host.pool_of(h).unwrap()
  assert_eq(pool.active_count(), 0)
  assert_eq(pool.violation_count(), 0)
}

///|
test "M-02.1: WindowLifecycleRequest queue, hook forwarding, validation, and post-dispose rejection" {
  let valid_results : Array[Bool] = []
  let invalid_results : Array[Bool] = []
  let nan_val = 0.0 / 0.0
  let inf_val = 1.0 / 0.0
  let host = @app.VirtualHost::new(
    ctx => {
      valid_results.push(
        ctx.request_open_window(
          app_kind=@app.APP_KIND_CUSTOM,
          width=640.0,
          height=480.0,
          title="Secondary 窗口 🚀",
          flags=3,
        ),
      )
      valid_results.push(
        ctx.request_open_child_popup(
          popup_id=101,
          x=24.5,
          y=48.25,
          width=220.0,
          height=160.0,
          flags=1,
        ),
      )
      valid_results.push(
        ctx.request_update_child_popup_frame(
          popup_id=101,
          x=40.0,
          y=60.0,
          width=260.0,
          height=180.0,
          visible=false,
        ),
      )
      valid_results.push(ctx.request_set_window_title("Updated Title"))
      valid_results.push(ctx.request_close_window(force=true))

      // Invalid requests must return false and NOT enqueue.
      invalid_results.push(
        ctx.request_open_window(app_kind=-1, width=100.0, height=100.0),
      )
      invalid_results.push(ctx.request_open_window(width=0.0, height=100.0))
      invalid_results.push(ctx.request_open_window(width=nan_val, height=100.0))
      invalid_results.push(
        ctx.request_open_child_popup(
          popup_id=0,
          x=0.0,
          y=0.0,
          width=100.0,
          height=100.0,
        ),
      )
      invalid_results.push(
        ctx.request_open_child_popup(
          popup_id=1,
          x=inf_val,
          y=0.0,
          width=100.0,
          height=100.0,
        ),
      )
      invalid_results.push(
        ctx.request_update_child_popup_frame(
          popup_id=1,
          x=0.0,
          y=0.0,
          width=-10.0,
          height=100.0,
        ),
      )
      @app.static_text(ctx, "Lifecycle Queue Host").mount()
    },
    width=400.0,
    height=300.0,
  )

  for ok in valid_results {
    assert_true(ok)
  }
  for ok in invalid_results {
    assert_false(ok)
  }

  let reqs = host.drain_lifecycle_requests()
  assert_eq(reqs.length(), 5)
  assert_eq(
    reqs[0],
    @app.WindowLifecycleRequest::OpenWindow(
      app_kind=@app.APP_KIND_CUSTOM,
      width=640.0,
      height=480.0,
      title="Secondary 窗口 🚀",
      flags=3,
      spawn_token=0UL,
    ),
  )
  assert_eq(
    reqs[1],
    @app.WindowLifecycleRequest::OpenChildPopup(
      popup_id=101,
      x=24.5,
      y=48.25,
      width=220.0,
      height=160.0,
      flags=1,
    ),
  )
  assert_eq(
    reqs[2],
    @app.WindowLifecycleRequest::UpdateChildPopupFrame(
      popup_id=101,
      x=40.0,
      y=60.0,
      width=260.0,
      height=180.0,
      visible=false,
    ),
  )
  assert_eq(
    reqs[3],
    @app.WindowLifecycleRequest::SetWindowTitle(title="Updated Title"),
  )
  assert_eq(reqs[4], @app.WindowLifecycleRequest::CloseWindow(force=true))
  assert_eq(host.drain_lifecycle_requests().length(), 0)

  // Install a native-style lifecycle handler and verify direct forwarding without queueing.
  let forwarded : Array[@app.WindowLifecycleRequest] = []
  host
    .app_session()
    .set_lifecycle_handler(
      Some(req => {
        forwarded.push(req)
        true
      }),
    )
  assert_true(host.app_session().request_set_window_title("Hooked Title"))
  assert_eq(forwarded.length(), 1)
  assert_eq(
    forwarded[0],
    @app.WindowLifecycleRequest::SetWindowTitle(title="Hooked Title"),
  )
  assert_eq(host.drain_lifecycle_requests().length(), 0)

  // Teardown clears handler and rejects subsequent requests cleanly.
  ignore(host.close().unwrap())
  assert_false(host.app_session().request_set_window_title("After Close"))
  assert_false(host.app_session().request_close_window(force=true))
  assert_eq(forwarded.length(), 1)
  assert_true(host.diagnostics().is_all_strictly_clean())
}

///|
test "M-02.1: HostEvent::ChildPopupDismissRequested routes to ViewCtx::on_child_popup_dismiss with scope cleanup" {
  let root_dismissed : Array[Int32] = []
  let child_dismissed : Array[Int32] = []
  let show_child_ref : Ref[@delta.Atom[Bool]?] = Ref(None)
  let host = @app.VirtualHost::new(
    ctx => {
      let show_child = ctx.atom(true)
      show_child_ref.val = Some(show_child)
      ctx.on_child_popup_dismiss(popup_id => {
        root_dismissed.push(popup_id)
        ignore(
          ctx.request_update_child_popup_frame(
            popup_id~,
            x=20.0,
            y=300.0,
            width=200.0,
            height=120.0,
            visible=false,
          ),
        )
      })
      ctx.mount_dynamic(() => show_child.get(), child_ctx => {
        child_ctx.on_child_popup_dismiss(popup_id => {
          child_dismissed.push(popup_id)
        })
        @app.static_text(child_ctx, "ChildPopupListener").mount()
      })
    },
    width=400.0,
    height=300.0,
  )

  ignore(
    host.send_event(@wire.HostEvent::ChildPopupDismissRequested(popup_id=1)).unwrap(),
  )
  assert_eq(root_dismissed, [1])
  assert_eq(child_dismissed, [1])
  let reqs1 = host.drain_lifecycle_requests()
  assert_eq(reqs1.length(), 1)
  assert_eq(
    reqs1[0],
    @app.WindowLifecycleRequest::UpdateChildPopupFrame(
      popup_id=1,
      x=20.0,
      y=300.0,
      width=200.0,
      height=120.0,
      visible=false,
    ),
  )

  // Unmount dynamic child scope -> only root listener remains active.
  show_child_ref.val.unwrap().set(false)
  ignore(host.send_event(@wire.HostEvent::IdleTick).unwrap())
  ignore(
    host.send_event(@wire.HostEvent::ChildPopupDismissRequested(popup_id=2)).unwrap(),
  )
  assert_eq(root_dismissed, [1, 2])
  assert_eq(child_dismissed, [1])
  let reqs2 = host.drain_lifecycle_requests()
  assert_eq(reqs2.length(), 1)
  assert_eq(
    reqs2[0],
    @app.WindowLifecycleRequest::UpdateChildPopupFrame(
      popup_id=2,
      x=20.0,
      y=300.0,
      width=200.0,
      height=120.0,
      visible=false,
    ),
  )

  // Wire rejection of popup_id <= 0 via dispatch_event_wire_only / encode
  assert_eq(
    @wire.encode_host_event(@wire.HostEvent::ChildPopupDismissRequested(popup_id=0)),
    Err(@wire.ProtocolError::InvalidValue(offset=16)),
  )

  ignore(host.close().unwrap())
  assert_true(host.diagnostics().is_all_strictly_clean())
}

///|
test "REQ-02: emit_lifecycle_request preserves FIFO across mount handoff, reentrant callbacks, mid-drain hook clear, and exact return Bool" {
  let mount_results : Array[Bool] = []
  let host = @app.VirtualHost::new(
    ctx => {
      // Mount-time buffered requests before lifecycle_hook is attached.
      mount_results.push(ctx.request_set_window_title("mount-1"))
      mount_results.push(
        ctx.request_open_child_popup(
          popup_id=10,
          x=12.0,
          y=24.0,
          width=180.0,
          height=90.0,
          flags=1,
        ),
      )
      @app.static_text(ctx, "Lifecycle FIFO Host").mount()
    },
    width=400.0,
    height=300.0,
  )
  assert_eq(mount_results, [true, true])

  // 1. Mount handoff FIFO + exact Bool return (N-02):
  //    attach hook WITHOUT draining mount-time queue first, then emit SetWindowAppearance(Dark).
  //    Prior mount items returning false must NOT clobber SetWindowAppearance's true return.
  let seen_handoff : Array[String] = []
  host
  .app_session()
  .set_lifecycle_handler(
    Some(req => {
      match req {
        SetWindowTitle(title~) => {
          seen_handoff.push("title:" + title)
          false
        }
        OpenChildPopup(popup_id~, ..) => {
          seen_handoff.push("popup:" + popup_id.to_string())
          false
        }
        SetWindowAppearance(appearance~) => {
          seen_handoff.push(
            "appearance:" +
            (match appearance {
              @app.WindowAppearance::System => "system"
              @app.WindowAppearance::Light => "light"
              @app.WindowAppearance::Dark => "dark"
            }),
          )
          true
        }
        _ => true
      }
    }),
  )
  assert_true(
    host.app_session().request_set_appearance(@app.WindowAppearance::Dark),
  )
  assert_eq(seen_handoff, ["title:mount-1", "popup:10", "appearance:dark"])
  assert_eq(host.app_session().window_appearance(), @app.WindowAppearance::Dark)
  assert_eq(host.drain_lifecycle_requests().length(), 0)

  // Verify false return for target item is preserved even when queued prior item returns true.
  host.app_session().set_lifecycle_handler(None)
  assert_true(host.app_session().request_set_window_title("queued-ok"))
  let seen_decline : Array[String] = []
  host
  .app_session()
  .set_lifecycle_handler(
    Some(req => {
      match req {
        SetWindowTitle(title~) => {
          seen_decline.push("title:" + title)
          true
        }
        SetWindowAppearance(_) => {
          seen_decline.push("appearance:decline")
          false
        }
        _ => true
      }
    }),
  )
  assert_false(
    host.app_session().request_set_appearance(@app.WindowAppearance::Light),
  )
  assert_eq(seen_decline, ["title:queued-ok", "appearance:decline"])
  assert_eq(host.app_session().window_appearance(), @app.WindowAppearance::Dark)
  assert_eq(host.drain_lifecycle_requests().length(), 0)

  // 2. Reentrant nested emits inside lifecycle_hook stay non-recursive FIFO and keep outer Bool return.
  let trace : Array[String] = []
  let reentrant_results : Array[Bool] = []
  let sess = host.app_session()
  sess.set_lifecycle_handler(
    Some(req => {
      match req {
        SetWindowTitle(title~) => {
          trace.push("enter:" + title)
          let ret = if title == "outer-1" {
            reentrant_results.push(sess.request_set_window_title("inner-2"))
            reentrant_results.push(sess.request_set_window_title("inner-3"))
            false
          } else if title == "inner-2" {
            reentrant_results.push(sess.request_set_window_title("deep-4"))
            true
          } else {
            true
          }
          trace.push("exit:" + title)
          ret
        }
        _ => true
      }
    }),
  )
  assert_false(sess.request_set_window_title("outer-1"))
  assert_eq(reentrant_results, [true, true, true])
  assert_eq(trace, [
    "enter:outer-1", "exit:outer-1", "enter:inner-2", "exit:inner-2", "enter:inner-3",
    "exit:inner-3", "enter:deep-4", "exit:deep-4",
  ])
  assert_eq(host.drain_lifecycle_requests().length(), 0)

  // 3. Clearing lifecycle_hook mid-drain preserves remaining undispatched items in FIFO order.
  sess.set_lifecycle_handler(None)
  assert_true(sess.request_set_window_title("pre-clear-1"))
  assert_true(sess.request_set_window_title("pre-clear-2"))
  let mid_seen : Array[String] = []
  sess.set_lifecycle_handler(
    Some(req => {
      match req {
        SetWindowTitle(title~) => {
          mid_seen.push(title)
          if title == "pre-clear-1" {
            sess.set_lifecycle_handler(None)
          }
          true
        }
        _ => true
      }
    }),
  )
  assert_true(sess.request_set_window_title("post-clear-3"))
  assert_eq(mid_seen, ["pre-clear-1"])
  let remaining = host.drain_lifecycle_requests()
  assert_eq(remaining, [
    @app.WindowLifecycleRequest::SetWindowTitle(title="pre-clear-2"),
    @app.WindowLifecycleRequest::SetWindowTitle(title="post-clear-3"),
  ])

  // Re-attaching a hook after mid-drain clear continues draining cleanly (draining_lifecycle reset).
  let resumed : Array[String] = []
  sess.set_lifecycle_handler(
    Some(req => {
      match req {
        SetWindowTitle(title~) => {
          resumed.push(title)
          true
        }
        _ => true
      }
    }),
  )
  assert_true(sess.request_set_window_title("resumed-4"))
  assert_eq(resumed, ["resumed-4"])

  ignore(host.close().unwrap())
  assert_true(host.diagnostics().is_all_strictly_clean())
}

///|
test "REQ-02: disposing session mid-lifecycle drain stops cleanly and returns false for unreached target" {
  let mount_ok : Ref[Bool] = Ref(false)
  let host = @app.VirtualHost::new(
    ctx => {
      mount_ok.val = ctx.request_close_window(force=true)
      @app.static_text(ctx, "Mid-Drain Dispose Host").mount()
    },
    width=320.0,
    height=200.0,
  )
  assert_true(mount_ok.val)
  let seen : Array[String] = []
  host
  .app_session()
  .set_lifecycle_handler(
    Some(req => {
      match req {
        CloseWindow(_) => {
          seen.push("close")
          ignore(host.close().unwrap())
          true
        }
        SetWindowAppearance(_) => {
          seen.push("appearance")
          true
        }
        _ => true
      }
    }),
  )
  assert_false(
    host.app_session().request_set_appearance(@app.WindowAppearance::Dark),
  )
  assert_eq(seen, ["close"])
  assert_true(host.diagnostics().is_all_strictly_clean())
}
