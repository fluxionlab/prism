///|
fn make_solid_rgba8(
  width : Int32,
  height : Int32,
  r : Byte,
  g : Byte,
  b : Byte,
  a : Byte,
) -> Bytes {
  let buf = Buffer(capacity=width * height * 4)
  for _i = 0; _i < width * height; _i = _i + 1 {
    buf.write_byte(r)
    buf.write_byte(g)
    buf.write_byte(b)
    buf.write_byte(a)
  }
  buf.to_bytes()
}

///|
fn make_png_stub_bytes(tag : Byte) -> Bytes {
  Bytes::from_array([
    b'\x89', b'\x50', b'\x4E', b'\x47', b'\x0D', b'\x0A', b'\x1A', b'\x0A', tag,
    b'\x00', b'\x00', b'\x00',
  ])
}

///|
fn make_jpeg_stub_bytes(tag : Byte) -> Bytes {
  Bytes::from_array([b'\xFF', b'\xD8', b'\xFF', b'\xE0', tag])
}

///|
fn frame_draws_image(frame : @wire.DecodedFrameCommit, id : Int32) -> Bool {
  for op in frame.display_frame.ops() {
    match op {
      @locus.RenderOp::DrawImage(image~, ..) =>
        if image.to_raw() == id {
          return true
        }
      _ => ()
    }
  }
  false
}

///|
test "image pool supports rgba8 (tight & padded), png/jpeg encoded, file path, and strictly validates invalid inputs" {
  let ctx_ref : Ref[@app.ViewCtx?] = Ref(None)
  let auto_id_ref : Ref[@locus.ImageId?] = Ref(None)
  let png_id_ref : Ref[@locus.ImageId?] = Ref(None)
  let jpeg_id_ref : Ref[@locus.ImageId?] = Ref(None)
  let file_id_ref : Ref[@locus.ImageId?] = Ref(None)
  let explicit_id = @locus.ImageId::from_raw(77)
  let padded_rgba = Bytes::from_array([
    // Row 0: 2 pixels (8B) + 4B padding -> stride 12
    b'\xFF', b'\x00', b'\x00', b'\xFF', b'\x00', b'\xFF', b'\x00', b'\xFF', b'\xDE',
    b'\xAD', b'\xBE', b'\xEF',
    // Row 1: 2 pixels (8B) -> total 20B == (height - 1) * stride + width * 4
    b'\x00', b'\x00', b'\xFF', b'\xFF', b'\xFF', b'\xFF', b'\x00', b'\xFF',
  ])
  let png_bytes = make_png_stub_bytes(b'\x11')
  let jpeg_bytes = make_jpeg_stub_bytes(b'\x22')
  let path_str = "assets/icons/prism-徽标.png"

  let host = @app.VirtualHost::new(
    ctx => {
      ctx_ref.val = Some(ctx)
      ignore(
        ctx.register_image_rgba8(
          width=2,
          height=2,
          padded_rgba,
          stride=12,
          id=explicit_id,
        ),
      )
      auto_id_ref.val = Some(
        ctx
        .register_image_rgba8(
          width=1,
          height=1,
          make_solid_rgba8(1, 1, b'\x10', b'\x20', b'\x30', b'\xFF'),
        )
        .unwrap(),
      )
      png_id_ref.val = Some(ctx.register_image_encoded(png_bytes).unwrap())
      jpeg_id_ref.val = Some(ctx.register_image_encoded(jpeg_bytes).unwrap())
      file_id_ref.val = Some(ctx.register_image_file(path_str).unwrap())
    },
    width=200.0,
    height=120.0,
  )

  let ctx = ctx_ref.val.unwrap()
  let auto_id = auto_id_ref.val.unwrap()
  let png_id = png_id_ref.val.unwrap()
  let jpeg_id = jpeg_id_ref.val.unwrap()
  let file_id = file_id_ref.val.unwrap()
  assert_true(auto_id.to_raw() >= 1 && auto_id != explicit_id)
  assert_true(png_id != auto_id && jpeg_id != png_id && file_id != jpeg_id)
  assert_eq(ctx.image_count(), 5)
  assert_true(ctx.has_image(explicit_id))
  assert_eq(host.image_count(), 5)
  assert_eq(host.host_image_count(), 5)
  assert_eq(
    host.host_image_source(explicit_id),
    Some(
      @wire.ImageSourceWire::Rgba8(
        width=2,
        height=2,
        stride=12,
        bytes=padded_rgba,
      ),
    ),
  )
  assert_true(host.host_has_image(auto_id))
  assert_eq(
    host.host_image_source(png_id),
    Some(@wire.ImageSourceWire::EncodedBytes(bytes=png_bytes)),
  )
  assert_eq(
    host.host_image_source(jpeg_id),
    Some(@wire.ImageSourceWire::EncodedBytes(bytes=jpeg_bytes)),
  )
  assert_eq(
    host.host_image_source(file_id),
    Some(@wire.ImageSourceWire::FilePath(path=path_str)),
  )
  let update0 = host.last_image_update().unwrap()
  assert_false(update0.is_full_reset())
  assert_eq(update0.upserts.length(), 5)
  assert_eq(update0.removed_ids.length(), 0)
  // Wire bytes must decode identically
  assert_eq(
    @wire.decode_image_update(host.last_image_update_wire().unwrap()),
    Ok(update0),
  )

  // Validation errors on ViewCtx & VirtualHost
  assert_eq(
    ctx.register_image_rgba8(
      width=1,
      height=1,
      make_solid_rgba8(1, 1, b'\x00', b'\x00', b'\x00', b'\xFF'),
      id=@locus.ImageId::from_raw(0),
    ),
    Err(@app.ImageError::InvalidImageId(0)),
  )
  // `@locus.ImageId::from_raw(-3)` clamps to invalid `0` and is rejected
  assert_eq(
    ctx.register_image_rgba8(
      width=1,
      height=1,
      make_solid_rgba8(1, 1, b'\x00', b'\x00', b'\x00', b'\xFF'),
      id=@locus.ImageId::from_raw(-3),
    ),
    Err(@app.ImageError::InvalidImageId(0)),
  )
  assert_eq(
    ctx.register_image_rgba8(
      width=1,
      height=1,
      make_solid_rgba8(1, 1, b'\x00', b'\x00', b'\x00', b'\xFF'),
      id=explicit_id,
    ),
    Err(@app.ImageError::DuplicateImageId(77)),
  )
  assert_eq(
    ctx.register_image_rgba8(
      width=0,
      height=2,
      make_solid_rgba8(2, 2, b'\x00', b'\x00', b'\x00', b'\xFF'),
    ),
    Err(@app.ImageError::InvalidDimensions(width=0, height=2)),
  )
  assert_eq(
    ctx.register_image_rgba8(
      width=2,
      height=-1,
      make_solid_rgba8(2, 2, b'\x00', b'\x00', b'\x00', b'\xFF'),
    ),
    Err(@app.ImageError::InvalidDimensions(width=2, height=-1)),
  )
  assert_eq(
    ctx.register_image_rgba8(
      width=16384,
      height=16384,
      make_solid_rgba8(1, 1, b'\x00', b'\x00', b'\x00', b'\xFF'),
    ),
    Err(@app.ImageError::InvalidDimensions(width=16384, height=16384)),
  )
  assert_eq(
    ctx.register_image_rgba8(width=2, height=2, padded_rgba, stride=7),
    Err(@app.ImageError::InvalidStride(width=2, stride=7)),
  )
  assert_eq(
    ctx.register_image_rgba8(width=2, height=2, padded_rgba, stride=-4),
    Err(@app.ImageError::InvalidStride(width=2, stride=-4)),
  )
  assert_eq(
    ctx.register_image_rgba8(width=2, height=3, padded_rgba, stride=200000000),
    Err(@app.ImageError::InvalidStride(width=2, stride=200000000)),
  )
  assert_eq(
    ctx.register_image_rgba8(
      width=2,
      height=2,
      padded_rgba[0:19].to_owned(),
      stride=12,
    ),
    Err(@app.ImageError::InsufficientPixelData(required=20, actual=19)),
  )
  assert_eq(
    ctx.register_image_encoded(b""),
    Err(@app.ImageError::EmptyEncodedData),
  )
  assert_eq(
    ctx.register_image_encoded(b"GIF89a"),
    Err(@app.ImageError::UnsupportedEncodedFormat),
  )
  assert_eq(
    ctx.register_image_encoded(b"\x89PNG\r\n\x1a"),
    Err(@app.ImageError::UnsupportedEncodedFormat),
  )
  assert_eq(
    ctx.register_image_file(""),
    Err(@app.ImageError::EmptyFilePath),
  )
  assert_eq(
    ctx.register_image_file("dir/bad\u{0}name.png"),
    Err(@app.ImageError::InvalidFilePath),
  )
  assert_eq(
    ctx.update_image_file(@locus.ImageId::from_raw(9999), "ok.png"),
    Err(@app.ImageError::UnknownImageId(9999)),
  )

  // Close emits full_reset with all 5 removed IDs and cleans strictly to zero
  ignore(host.close().unwrap())
  let close_update = host.last_image_update().unwrap()
  assert_true(close_update.is_full_reset())
  assert_eq(close_update.removed_ids.length(), 5)
  assert_eq(close_update.upserts.length(), 0)
  assert_eq(host.image_count(), 0)
  assert_eq(host.host_image_count(), 0)
  assert_eq(
    host.register_image_file("after-close.png"),
    Err(@app.ImageError::SessionDisposed),
  )
  assert_false(host.release_image(explicit_id))
  assert_true(host.diagnostics().is_all_strictly_clean())
}

///|
test "updating registered image emits PRMI delta and forces non-noop scene redraw (N-01)" {
  let img_id_ref : Ref[@locus.ImageId?] = Ref(None)
  let host = @app.VirtualHost::new(
    ctx => {
      let id = ctx
        .register_image_rgba8(
          width=4,
          height=4,
          make_solid_rgba8(4, 4, b'\xFF', b'\x00', b'\x00', b'\xFF'),
        )
        .unwrap()
      img_id_ref.val = Some(id)
      @app.box(ctx)
      ..style(@layout.block_style().with_size(@layout.px(40.0), @layout.px(40.0)))
      ..visual(@locus.NodeVisual::from_image(@locus.ImageVisual::new(id)))
      .mount()
    },
    width=200.0,
    height=120.0,
  )
  let img_id = img_id_ref.val.unwrap()
  let frame0 = host.last_frame().unwrap()
  assert_false(frame0.is_noop())
  assert_true(frame_draws_image(frame0, img_id.to_raw()))
  assert_eq(host.host_image_count(), 1)

  // Frame 1: idle tick must remain noop with no pending image delta
  let frame1 = host.send_event(@wire.HostEvent::IdleTick).unwrap()
  assert_true(frame1.is_noop())
  assert_eq(host.app_session().take_pending_image_update_wire(), None)

  // Update RGBA8 pixels: scene node visual is unchanged, yet Frame 2 MUST NOT be noop!
  let green_rgba = make_solid_rgba8(4, 4, b'\x00', b'\xFF', b'\x00', b'\xFF')
  assert_eq(
    host.update_image_rgba8(img_id, width=4, height=4, green_rgba),
    Ok(()),
  )
  let frame2 = host.render_frame().unwrap()
  assert_false(frame2.is_noop())
  assert_true(frame2.has_damage())
  assert_true(frame2.has_ops())
  assert_true(frame_draws_image(frame2, img_id.to_raw()))
  assert_eq(
    host.host_image_source(img_id),
    Some(
      @wire.ImageSourceWire::Rgba8(
        width=4,
        height=4,
        stride=16,
        bytes=green_rgba,
      ),
    ),
  )

  // Update to encoded PNG bytes -> non-noop redraw + host mirror updated
  let png2 = make_png_stub_bytes(b'\x77')
  assert_eq(host.update_image_encoded(img_id, png2), Ok(()))
  let frame3 = host.render_frame().unwrap()
  assert_false(frame3.is_noop())
  assert_true(frame_draws_image(frame3, img_id.to_raw()))
  assert_eq(
    host.host_image_source(img_id),
    Some(@wire.ImageSourceWire::EncodedBytes(bytes=png2)),
  )

  // Update to file path -> non-noop redraw + host mirror updated
  assert_eq(host.update_image_file(img_id, "images/hero.jpg"), Ok(()))
  let frame4 = host.render_frame().unwrap()
  assert_false(frame4.is_noop())
  assert_true(frame_draws_image(frame4, img_id.to_raw()))
  assert_eq(
    host.host_image_source(img_id),
    Some(@wire.ImageSourceWire::FilePath(path="images/hero.jpg")),
  )

  // Next idle frame returns to noop cleanly
  let frame5 = host.send_event(@wire.HostEvent::IdleTick).unwrap()
  assert_true(frame5.is_noop())

  // request_image_full_reset re-emits full_reset + all live images and repaints
  host.app_session().request_image_full_reset()
  let frame6 = host.render_frame().unwrap()
  assert_false(frame6.is_noop())
  let reset_upd = host.last_image_update().unwrap()
  assert_true(reset_upd.is_full_reset())
  assert_eq(reset_upd.upserts.length(), 1)
  assert_eq(reset_upd.upserts[0].image_id, img_id.to_raw())

  ignore(host.close().unwrap())
  assert_true(host.diagnostics().is_all_strictly_clean())
}

///|
test "ViewCtx scope disposal and mount_dynamic automatically release images with generation-safe re-registration" {
  let child_scope_a_ref : Ref[@delta.OwnerScope?] = Ref(None)
  let child_scope_b_ref : Ref[@delta.OwnerScope?] = Ref(None)
  let ctx_ref : Ref[@app.ViewCtx?] = Ref(None)
  let scoped_id_ref : Ref[@locus.ImageId?] = Ref(None)
  let dyn_show_ref : Ref[@delta.Atom[Bool]?] = Ref(None)
  let dyn_id_ref : Ref[@locus.ImageId?] = Ref(None)
  let reused_id = @locus.ImageId::from_raw(50)
  let reg_old_ok : Ref[Bool] = Ref(false)
  let rel_old_ok : Ref[Bool] = Ref(false)
  let reg_new_ok : Ref[Bool] = Ref(false)
  let rel_transient_ok : Ref[Bool] = Ref(false)

  let host = @app.VirtualHost::new(
    ctx => {
      ctx_ref.val = Some(ctx)
      let scope_a = ctx
        .runtime()
        .try_create_child_scope(owner=ctx.scope())
        .unwrap()
      child_scope_a_ref.val = Some(scope_a)
      let sid = ctx
        .register_image_rgba8(
          width=2,
          height=2,
          make_solid_rgba8(2, 2, b'\xAA', b'\xBB', b'\xCC', b'\xFF'),
          scope=scope_a,
        )
        .unwrap()
      scoped_id_ref.val = Some(sid)

      // Register reused_id under scope_a, then explicitly release and re-register under scope_b
      reg_old_ok.val = ctx.register_image_file(
          "old.png",
          id=reused_id,
          scope=scope_a,
        ) ==
        Ok(reused_id)
      rel_old_ok.val = ctx.release_image(reused_id)
      let scope_b = ctx
        .runtime()
        .try_create_child_scope(owner=ctx.scope())
        .unwrap()
      child_scope_b_ref.val = Some(scope_b)
      reg_new_ok.val = ctx.register_image_file(
          "new.png",
          id=reused_id,
          scope=scope_b,
        ) ==
        Ok(reused_id)

      // Pre-Frame-0 register + release must cancel cleanly without leaking into Frame 0
      let transient_id = ctx.register_image_file("transient.png").unwrap()
      rel_transient_ok.val = ctx.release_image(transient_id)

      // Declarative dynamic subtree mounting/unmounting an image
      let show_dyn = ctx.atom(true)
      dyn_show_ref.val = Some(show_dyn)
      ctx.mount_dynamic(() => show_dyn.get(), sub_ctx => {
        let did = sub_ctx
          .register_image_encoded(make_png_stub_bytes(b'\x99'))
          .unwrap()
        dyn_id_ref.val = Some(did)
        @app.box(sub_ctx)
        ..style(@layout.block_style().with_size(@layout.px(16.0), @layout.px(16.0)))
        ..visual(@locus.NodeVisual::from_image(@locus.ImageVisual::new(did)))
        .mount()
      })
    },
    width=200.0,
    height=120.0,
  )

  assert_true(reg_old_ok.val)
  assert_true(rel_old_ok.val)
  assert_true(reg_new_ok.val)
  assert_true(rel_transient_ok.val)

  let scoped_id = scoped_id_ref.val.unwrap()
  let dyn_id = dyn_id_ref.val.unwrap()
  assert_eq(host.image_count(), 3)
  assert_eq(host.host_image_count(), 3)
  assert_true(host.host_has_image(scoped_id))
  assert_true(host.host_has_image(reused_id))
  assert_true(host.host_has_image(dyn_id))
  assert_eq(
    host.host_image_source(reused_id),
    Some(@wire.ImageSourceWire::FilePath(path="new.png")),
  )

  // Unmounting dynamic subtree automatically releases dyn_id
  dyn_show_ref.val.unwrap().set(false)
  ignore(host.render_frame().unwrap())
  let after_dyn = host.last_image_update().unwrap()
  assert_eq(after_dyn.removed_ids, [dyn_id.to_raw()])
  assert_false(host.has_image(dyn_id))
  assert_false(host.host_has_image(dyn_id))
  assert_eq(host.host_image_count(), 2)

  // Disposing scope_a must release scoped_id, but MUST NOT touch scope_b's reused_id!
  child_scope_a_ref.val.unwrap().dispose()
  ignore(host.render_frame().unwrap())
  let after_a = host.last_image_update().unwrap()
  assert_false(after_a.is_full_reset())
  assert_eq(after_a.removed_ids, [scoped_id.to_raw()])
  assert_eq(after_a.upserts.length(), 0)
  assert_false(host.has_image(scoped_id))
  assert_false(host.host_has_image(scoped_id))
  assert_true(host.has_image(reused_id))
  assert_true(host.host_has_image(reused_id))
  assert_eq(host.host_image_count(), 1)

  // Registering into the already-disposed scope_a must fail cleanly with SessionDisposed
  assert_eq(
    ctx_ref.val
    .unwrap()
    .register_image_file("dead.png", scope=child_scope_a_ref.val.unwrap()),
    Err(@app.ImageError::SessionDisposed),
  )

  // Disposing scope_b releases reused_id
  child_scope_b_ref.val.unwrap().dispose()
  ignore(host.render_frame().unwrap())
  let after_b = host.last_image_update().unwrap()
  assert_eq(after_b.removed_ids, [reused_id.to_raw()])
  assert_eq(host.image_count(), 0)
  assert_eq(host.host_image_count(), 0)

  ignore(host.close().unwrap())
  assert_true(host.diagnostics().is_all_strictly_clean())
}

///|
test "DesktopApp and DesktopRuntime isolate images across multiple windows and clean up on no-next-frame close" {
  let app = @app.DesktopApp::new()
  let w1 = app
    .open_window(ctx => {
      ignore(
        ctx.register_image_file("win1.png", id=@locus.ImageId::from_raw(10)),
      )
    })
    .unwrap()
  let w2 = app
    .open_window(ctx => {
      ignore(
        ctx.register_image_encoded(
          make_jpeg_stub_bytes(b'\x33'),
          id=@locus.ImageId::from_raw(10),
        ),
      )
    })
    .unwrap()

  let id10 = @locus.ImageId::from_raw(10)
  assert_eq(app.image_count(w1), Ok(1))
  assert_eq(app.image_count(w2), Ok(1))
  assert_eq(app.has_image(w1, id10), Ok(true))
  assert_eq(app.host().host_image_count_of(w1), 1)
  assert_eq(app.host().host_image_count_of(w2), 1)

  // Register an extra image via DesktopApp facade on w1, then update & release
  let extra = app
    .register_image_rgba8(
      w1,
      width=2,
      height=1,
      make_solid_rgba8(2, 1, b'\x12', b'\x34', b'\x56', b'\xFF'),
    )
    .unwrap()
  ignore(app.render_frame(w1).unwrap())
  assert_eq(app.host().host_image_count_of(w1), 2)
  assert_eq(
    app.update_image_encoded(w1, extra, make_png_stub_bytes(b'\x44')),
    Ok(()),
  )
  ignore(app.render_frame(w1).unwrap())
  assert_eq(
    app.host().host_image_source_of(w1, extra),
    Some(
      @wire.ImageSourceWire::EncodedBytes(bytes=make_png_stub_bytes(b'\x44')),
    ),
  )
  assert_eq(app.release_image(w1, extra), Ok(true))
  ignore(app.render_frame(w1).unwrap())
  assert_eq(app.host().host_image_count_of(w1), 1)

  // Close w1 -> w1 host mirror drains to 0, w1 diagnostics clean, w2 untouched
  ignore(app.close_window(w1).unwrap())
  assert_eq(app.host().host_image_count_of(w1), 0)
  let w1_close_upd = app.host().last_image_update_of(w1).unwrap()
  assert_true(w1_close_upd.is_full_reset())
  assert_eq(w1_close_upd.removed_ids, [10])
  let diag1 = app.window_diagnostics(w1).unwrap()
  assert_true(diag1.images_clean)
  assert_eq(diag1.registered_images, 0)
  assert_true(diag1.is_window_strictly_clean())
  // Stale handle rejected on DesktopApp & DesktopRuntime
  assert_eq(
    app.register_image_file(w1, "stale.png"),
    Err(@app.WindowError::StaleWindowHandle),
  )
  assert_eq(app.image_count(w1), Err(@app.WindowError::StaleWindowHandle))
  // w2 completely unaffected
  assert_eq(app.image_count(w2), Ok(1))
  assert_eq(app.host().host_image_count_of(w2), 1)
  assert_eq(
    app.host().host_image_source_of(w2, id10),
    Some(
      @wire.ImageSourceWire::EncodedBytes(bytes=make_jpeg_stub_bytes(b'\x33')),
    ),
  )

  ignore(app.close_window(w2).unwrap())
  assert_eq(app.host().host_image_count_of(w2), 0)
  assert_true(app.is_runtime_clean())

  // Direct DesktopRuntime destroy before Frame 0 ever renders -> strictly clean,
  // full_reset emitted with empty removed_ids since host never saw id=99
  let rt = @app.DesktopRuntime::new()
  let pool = @app.ShapedTextPool::new()
  let w3 = rt
    .create_window(
      ctx => {
        ignore(
          ctx.register_image_file(
            "never-rendered.png",
            id=@locus.ImageId::from_raw(99),
          ),
        )
      },
      width=120.0,
      height=80.0,
    )
    .unwrap()
  ignore(rt.destroy_window_wire(w3, pool).unwrap())
  let teardown_wire = rt.take_pending_image_update_wire(w3).unwrap().unwrap()
  let decoded = @wire.decode_image_update(teardown_wire).unwrap()
  assert_true(decoded.is_full_reset())
  assert_eq(decoded.removed_ids, [])
  // Subsequent take returns None
  assert_eq(rt.take_pending_image_update_wire(w3), Ok(None))
  assert_true(rt.query_diagnostics(w3).unwrap().is_strictly_clean())

  // Direct DesktopRuntime destroy AFTER Frame 0 renders -> teardown PRMI lists host-known ID 99
  let w4 = rt
    .create_window(
      ctx => {
        ignore(
          ctx.register_image_file(
            "rendered.png",
            id=@locus.ImageId::from_raw(99),
          ),
        )
      },
      width=120.0,
      height=80.0,
    )
    .unwrap()
  ignore(rt.render_frame_wire(w4, pool).unwrap())
  let frame0_wire = rt.take_pending_image_update_wire(w4).unwrap().unwrap()
  let frame0_upd = @wire.decode_image_update(frame0_wire).unwrap()
  assert_eq(frame0_upd.upserts.length(), 1)
  assert_eq(frame0_upd.upserts[0].image_id, 99)
  ignore(rt.destroy_window_wire(w4, pool).unwrap())
  let teardown_wire4 = rt.take_pending_image_update_wire(w4).unwrap().unwrap()
  let decoded4 = @wire.decode_image_update(teardown_wire4).unwrap()
  assert_true(decoded4.is_full_reset())
  assert_eq(decoded4.removed_ids, [99])
  assert_eq(rt.take_pending_image_update_wire(w4), Ok(None))
  assert_true(rt.query_diagnostics(w4).unwrap().is_strictly_clean())
  assert_true(rt.is_runtime_clean())
}

///|
test "workspace_app_root registers real 16x16 WORKSPACE_SHOWCASE_IMAGE_ID emblem on Frame 0 and cleans up on close" {
  let host = @app.VirtualHost::new_by_kind(
    @app.APP_KIND_WORKSPACE,
    width=1000.0,
    height=600.0,
  ).unwrap()
  let showcase_id = @locus.ImageId::from_raw(@app.WORKSPACE_SHOWCASE_IMAGE_ID)

  // Frame 0 must register 1001 via PRMI AND draw it in the display list
  assert_eq(host.image_count(), 1)
  assert_true(host.has_image(showcase_id))
  assert_eq(host.host_image_count(), 1)
  assert_true(host.host_has_image(showcase_id))
  let frame0 = host.last_frame().unwrap()
  assert_true(frame_draws_image(frame0, @app.WORKSPACE_SHOWCASE_IMAGE_ID))
  let update0 = host.last_image_update().unwrap()
  assert_false(update0.is_full_reset())
  assert_eq(update0.upserts.length(), 1)
  assert_eq(update0.upserts[0].image_id, @app.WORKSPACE_SHOWCASE_IMAGE_ID)
  match host.host_image_source(showcase_id) {
    Some(@wire.ImageSourceWire::Rgba8(width~, height~, stride~, bytes~)) => {
      assert_eq(width, 16)
      assert_eq(height, 16)
      assert_eq(stride, 64)
      assert_eq(bytes.length(), 16 * 16 * 4)
      // Center pixel (7, 7) must be vivid magenta (236, 36, 164, 255) for showcase visual compatibility
      let center_off = (7 * 16 + 7) * 4
      assert_eq(bytes[center_off], b'\xEC')
      assert_eq(bytes[center_off + 1], b'\x24')
      assert_eq(bytes[center_off + 2], b'\xA4')
      assert_eq(bytes[center_off + 3], b'\xFF')
      // Outer corner (0, 0) must be distinct deep indigo (30, 27, 75, 255)
      assert_eq(bytes[0], b'\x1E')
      assert_eq(bytes[1], b'\x1B')
      assert_eq(bytes[2], b'\x4B')
      assert_eq(bytes[3], b'\xFF')
    }
    _ => fail("expected 16x16 RGBA8 emblem for WORKSPACE_SHOWCASE_IMAGE_ID")
  }

  // Idle frame remains noop (no spurious image dirtying)
  let frame1 = host.send_event(@wire.HostEvent::IdleTick).unwrap()
  assert_true(frame1.is_noop())

  // Close must emit full_reset removing WORKSPACE_SHOWCASE_IMAGE_ID and reach strictly clean
  ignore(host.close().unwrap())
  let close_upd = host.last_image_update().unwrap()
  assert_true(close_upd.is_full_reset())
  assert_eq(close_upd.removed_ids, [@app.WORKSPACE_SHOWCASE_IMAGE_ID])
  assert_eq(host.image_count(), 0)
  assert_eq(host.host_image_count(), 0)
  assert_true(host.diagnostics().is_all_strictly_clean())
}
