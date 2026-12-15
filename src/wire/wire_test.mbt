///|
fn patch_byte(src : Bytes, offset : Int32, value : Byte) -> Bytes {
  let arr = src.to_array()
  arr[offset] = value
  Bytes::from_array(arr)
}

///|
fn patch_u32_le(src : Bytes, offset : Int32, value : UInt32) -> Bytes {
  let arr = src.to_array()
  arr[offset] = (value & 0xFFU).to_byte()
  arr[offset + 1] = ((value >> 8) & 0xFFU).to_byte()
  arr[offset + 2] = ((value >> 16) & 0xFFU).to_byte()
  arr[offset + 3] = ((value >> 24) & 0xFFU).to_byte()
  Bytes::from_array(arr)
}

///|
fn patch_u64_le(src : Bytes, offset : Int32, value : UInt64) -> Bytes {
  let lo = (value & 0xFFFFFFFFUL).to_uint()
  let hi = ((value >> 32) & 0xFFFFFFFFUL).to_uint()
  patch_u32_le(patch_u32_le(src, offset, lo), offset + 4, hi)
}

///|
fn append_zero_bytes(src : Bytes, extra : Int32) -> Bytes {
  let arr = src.to_array()
  for _i = 0; _i < extra; _i = _i + 1 {
    arr.push(b'\x00')
  }
  Bytes::from_array(arr)
}

///|
test "HostEvent roundtrip for all variants with 8-byte alignment" {
  let events : Array[@wire.HostEvent] = [
    @wire.HostEvent::PointerMove(
      pointer_id=0,
      x=123.5,
      y=45.25,
      modifiers=@wire.MODIFIER_SHIFT | @wire.MODIFIER_META,
    ),
    @wire.HostEvent::PointerDown(
      pointer_id=1,
      x=10.0,
      y=20.0,
      button=@locus.MouseButton::Left,
      click_count=1,
      modifiers=@wire.MODIFIER_CTRL,
    ),
    @wire.HostEvent::PointerUp(
      pointer_id=1,
      x=10.0,
      y=20.0,
      button=@locus.MouseButton::Right,
      click_count=2,
      modifiers=@wire.MODIFIER_ALT,
    ),
    @wire.HostEvent::PointerLeaveViewport(pointer_id=0),
    @wire.HostEvent::Resize(width=1280.0, height=720.0, scale_factor=2.0),
    @wire.HostEvent::Close,
    @wire.HostEvent::TriggerClearLastNode,
    @wire.HostEvent::TriggerVisualOnlyUpdate,
    @wire.HostEvent::IdleTick,
    @wire.HostEvent::SurfaceLost,
    @wire.HostEvent::ProbeStep(step=1),
    @wire.HostEvent::ProbeStep(step=5),
  ]
  for ev in events {
    let encoded = @wire.encode_host_event(ev).unwrap()
    assert_eq(encoded.length(), @wire.HOST_EVENT_BYTES)
    assert_eq(encoded.length() % @wire.WIRE_ALIGNMENT, 0)
    assert_eq(@wire.decode_host_event(encoded), Ok(ev))
  }
}

///|
test "HostEvent decoder rejects truncated, malformed, unaligned, non-zero pad, and non-finite inputs" {
  let valid = @wire.encode_host_event(
    @wire.HostEvent::PointerDown(
      pointer_id=0,
      x=12.0,
      y=34.0,
      button=@locus.MouseButton::Left,
      click_count=1,
      modifiers=0,
    ),
  ).unwrap()

  // Truncated header
  assert_eq(
    @wire.decode_host_event(valid[0:12].to_owned()),
    Err(@wire.ProtocolError::TruncatedHeader),
  )
  // Bad magic
  let bad_magic = patch_u32_le(valid, 0, 0xDEADBEEFU)
  assert_eq(
    @wire.decode_host_event(bad_magic),
    Err(@wire.ProtocolError::InvalidMagic(0xDEADBEEFU)),
  )
  // Unsupported version
  let bad_ver = patch_u32_le(valid, 4, 99U)
  assert_eq(
    @wire.decode_host_event(bad_ver),
    Err(@wire.ProtocolError::UnsupportedVersion(99)),
  )
  // Unaligned length
  assert_eq(
    @wire.decode_host_event(valid[0:20].to_owned()),
    Err(@wire.ProtocolError::UnalignedLength(20)),
  )
  // Truncated payload (8-byte aligned but shorter than 56)
  assert_eq(
    @wire.decode_host_event(valid[0:48].to_owned()),
    Err(@wire.ProtocolError::TruncatedPayload(offset=48)),
  )
  // Trailing bytes (8-byte aligned but longer than 56)
  assert_eq(
    @wire.decode_host_event(append_zero_bytes(valid, 8)),
    Err(@wire.ProtocolError::TrailingBytes(offset=56)),
  )
  // Declared length mismatch
  let bad_decl = patch_u32_le(valid, 12, 48U)
  assert_eq(
    @wire.decode_host_event(bad_decl),
    Err(@wire.ProtocolError::LengthMismatch(expected=56, actual=48)),
  )
  // Unknown event tag
  let bad_tag = patch_u32_le(valid, 8, 99U)
  assert_eq(
    @wire.decode_host_event(bad_tag),
    Err(@wire.ProtocolError::InvalidEnumTag(offset=8, tag=99)),
  )
  // Invalid mouse button tag
  let bad_btn = patch_u32_le(valid, 20, 7U)
  assert_eq(
    @wire.decode_host_event(bad_btn),
    Err(@wire.ProtocolError::InvalidEnumTag(offset=20, tag=7)),
  )
  // Negative click count
  let neg_clicks = patch_u32_le(valid, 24, 0xFFFFFFFFU)
  assert_eq(
    @wire.decode_host_event(neg_clicks),
    Err(@wire.ProtocolError::NegativeCount(offset=24, value=-1)),
  )
  // Invalid modifiers bits
  let bad_mod = patch_u32_le(valid, 28, 0x10U)
  assert_eq(
    @wire.decode_host_event(bad_mod),
    Err(@wire.ProtocolError::InvalidFlags(offset=28, flags=16)),
  )
  // NaN in x coordinate (offset 32)
  let nan_x = patch_u64_le(valid, 32, 0x7FF8000000000000UL)
  assert_eq(
    @wire.decode_host_event(nan_x),
    Err(@wire.ProtocolError::NonFiniteFloat(offset=32)),
  )
  // +Inf in y coordinate (offset 40)
  let inf_y = patch_u64_le(valid, 40, 0x7FF0000000000000UL)
  assert_eq(
    @wire.decode_host_event(inf_y),
    Err(@wire.ProtocolError::NonFiniteFloat(offset=40)),
  )
  // Non-zero padding in unused f2 slot (offset 48)
  let dirty_pad = patch_byte(valid, 48, b'\x01')
  assert_eq(
    @wire.decode_host_event(dirty_pad),
    Err(@wire.ProtocolError::NonZeroPadding(offset=48)),
  )
  // Non-zero padding on Close event
  let close_ev = @wire.encode_host_event(@wire.HostEvent::Close).unwrap()
  let dirty_close = patch_u32_le(close_ev, 16, 1U)
  assert_eq(
    @wire.decode_host_event(dirty_close),
    Err(@wire.ProtocolError::NonZeroPadding(offset=16)),
  )
  // Resize with non-positive scale_factor
  let resize_ev = @wire.encode_host_event(
    @wire.HostEvent::Resize(width=400.0, height=300.0, scale_factor=1.0),
  ).unwrap()
  let zero_scale = patch_u64_le(resize_ev, 48, 0UL)
  assert_eq(
    @wire.decode_host_event(zero_scale),
    Err(@wire.ProtocolError::InvalidValue(offset=48)),
  )
}

///|
test "FrameCommit roundtrip handles even and odd ID counts (N-01 padding) and all frame states" {
  // 1. No-op frame (0 acquired, 0 retired)
  let empty_locus = @locus.encode_frame(@locus.DisplayFrame::empty())
  let noop_commit = @wire.FrameCommit::new(
    frame_seq=0,
    is_noop=true,
    has_damage=false,
    has_ops=false,
    cursor=@wire.CursorKind::Arrow,
    scene_acquired_ids=[],
    scene_retired_ids=[],
    display_frame_bytes=empty_locus,
  )
  let noop_bytes = @wire.encode_frame_commit(noop_commit).unwrap()
  assert_eq(noop_bytes.length() % @wire.WIRE_ALIGNMENT, 0)
  let decoded_noop = @wire.decode_frame_commit(noop_bytes).unwrap()
  assert_true(decoded_noop.is_noop())
  assert_false(decoded_noop.has_damage())
  assert_false(decoded_noop.has_ops())
  assert_eq(decoded_noop.cursor, @wire.CursorKind::Arrow)
  assert_eq(decoded_noop.display_frame_offset, 40)
  assert_eq(decoded_noop.display_frame_offset % 8, 0)

  // 2. Odd total ID count (1 acquired, 0 retired -> 4 bytes zero pad at offset 44, display starts at 48)
  let rect = @locus.Rect::new(16.0, 16.0, 160.0, 40.0)
  let draw_frame = @locus.DisplayFrame::from_parts(
    [rect],
    [
      @locus.RenderOp::draw_rect_fill(
        rect,
        @locus.Paint::solid(@locus.Color::from_rgb8(32, 96, 220)),
      ),
      @locus.RenderOp::draw_text_run(
        @locus.ShapedTextId::from_raw(1),
        @locus.Rect::new(24.0, 24.0, 80.0, 20.0),
        @locus.TextRunVisual::new(@locus.Color::white()),
        baseline=Some(16.0),
      ),
    ],
    pixel_snapped=true,
  )
  let draw_locus = @locus.encode_frame(draw_frame)
  let odd_commit = @wire.FrameCommit::new(
    frame_seq=1,
    is_noop=false,
    has_damage=true,
    has_ops=true,
    cursor=@wire.CursorKind::PointingHand,
    scene_acquired_ids=[1],
    scene_retired_ids=[],
    display_frame_bytes=draw_locus,
  )
  let odd_bytes = @wire.encode_frame_commit(odd_commit).unwrap()
  assert_eq(odd_bytes.length() % @wire.WIRE_ALIGNMENT, 0)
  let decoded_odd = @wire.decode_frame_commit(odd_bytes).unwrap()
  assert_eq(decoded_odd.display_frame_offset, 48)
  assert_eq(decoded_odd.display_frame_offset % 8, 0)
  assert_eq(decoded_odd.scene_acquired_ids, [1])
  assert_eq(decoded_odd.scene_retired_ids, [])
  assert_eq(decoded_odd.cursor, @wire.CursorKind::PointingHand)
  assert_eq(decoded_odd.display_frame, draw_frame)

  // Corrupting N-01 odd-count zero padding at offset 44 MUST be rejected!
  let bad_n01_pad = patch_u32_le(odd_bytes, 44, 0x00000001U)
  assert_eq(
    @wire.decode_frame_commit(bad_n01_pad),
    Err(@wire.ProtocolError::NonZeroPadding(offset=44)),
  )

  // 3. Even total ID count (1 acquired, 1 retired -> no extra pad, display starts at 48)
  let clear_frame = @locus.DisplayFrame::from_parts([rect], [])
  let clear_locus = @locus.encode_frame(clear_frame)
  let even_commit = @wire.FrameCommit::new(
    frame_seq=2,
    is_noop=false,
    has_damage=true,
    has_ops=false,
    cursor=@wire.CursorKind::Arrow,
    scene_acquired_ids=[2],
    scene_retired_ids=[1],
    display_frame_bytes=clear_locus,
  )
  let even_bytes = @wire.encode_frame_commit(even_commit).unwrap()
  let decoded_even = @wire.decode_frame_commit(even_bytes).unwrap()
  assert_eq(decoded_even.display_frame_offset, 48)
  assert_false(decoded_even.is_noop())
  assert_true(decoded_even.has_damage())
  assert_false(decoded_even.has_ops())
  assert_eq(decoded_even.scene_acquired_ids, [2])
  assert_eq(decoded_even.scene_retired_ids, [1])
}

///|
test "FrameCommit decoder rejects invalid headers, IDs, flags, lengths, and embedded frames" {
  let empty_locus = @locus.encode_frame(@locus.DisplayFrame::empty())
  let base = @wire.encode_frame_commit(
    @wire.FrameCommit::new(
      frame_seq=3,
      is_noop=true,
      has_damage=false,
      has_ops=false,
      cursor=@wire.CursorKind::Arrow,
      scene_acquired_ids=[10, 20],
      scene_retired_ids=[5],
      display_frame_bytes=empty_locus,
    ),
  ).unwrap()

  // Truncated header
  assert_eq(
    @wire.decode_frame_commit(base[0:24].to_owned()),
    Err(@wire.ProtocolError::TruncatedHeader),
  )
  // Bad magic
  assert_eq(
    @wire.decode_frame_commit(patch_u32_le(base, 0, 0x12345678U)),
    Err(@wire.ProtocolError::InvalidMagic(0x12345678U)),
  )
  // Bad version
  assert_eq(
    @wire.decode_frame_commit(patch_u32_le(base, 4, 2U)),
    Err(@wire.ProtocolError::UnsupportedVersion(2)),
  )
  // Non-zero header reserved_pad (offset 36)
  assert_eq(
    @wire.decode_frame_commit(patch_u32_le(base, 36, 1U)),
    Err(@wire.ProtocolError::NonZeroPadding(offset=36)),
  )
  // Invalid cursor tag
  assert_eq(
    @wire.decode_frame_commit(patch_u32_le(base, 16, 42U)),
    Err(@wire.ProtocolError::InvalidEnumTag(offset=16, tag=42)),
  )
  // Inconsistent flags (claiming HAS_DAMAGE on empty DisplayFrame)
  assert_eq(
    @wire.decode_frame_commit(
      patch_u32_le(base, 12, @wire.FRAME_FLAG_HAS_DAMAGE.reinterpret_as_uint()),
    ),
    Err(@wire.ProtocolError::InvalidFlags(offset=12, flags=2)),
  )
  // Invalid ShapedTextId == 0 in acquired_ids (offset 40)
  assert_eq(
    @wire.decode_frame_commit(patch_u32_le(base, 40, 0U)),
    Err(@wire.ProtocolError::InvalidShapedTextId(offset=40, raw_id=0)),
  )
  // Negative ShapedTextId in retired_ids (offset 48)
  assert_eq(
    @wire.decode_frame_commit(patch_u32_le(base, 48, 0xFFFFFFFFU)),
    Err(@wire.ProtocolError::InvalidShapedTextId(offset=48, raw_id=-1)),
  )
  // Non-zero odd-count padding (3 IDs -> pad at offset 52)
  assert_eq(
    @wire.decode_frame_commit(patch_u32_le(base, 52, 7U)),
    Err(@wire.ProtocolError::NonZeroPadding(offset=52)),
  )
  // Corrupted embedded @locus display frame magic (offset 56)
  match @wire.decode_frame_commit(patch_u32_le(base, 56, 0xBAD0BAD0U)) {
    Err(@wire.ProtocolError::EmbeddedDisplayFrameError(_)) => ()
    _ => fail("expected EmbeddedDisplayFrameError")
  }
  // Trailing bytes
  assert_eq(
    @wire.decode_frame_commit(append_zero_bytes(base, 8)),
    Err(@wire.ProtocolError::TrailingBytes(offset=base.length())),
  )
  // Encoder rejects ShapedTextId == 0
  assert_eq(
    @wire.encode_frame_commit(
      @wire.FrameCommit::new(
        frame_seq=0,
        is_noop=true,
        has_damage=false,
        has_ops=false,
        cursor=@wire.CursorKind::Arrow,
        scene_acquired_ids=[0],
        scene_retired_ids=[],
        display_frame_bytes=empty_locus,
      ),
    ),
    Err(@wire.ProtocolError::InvalidShapedTextId(offset=40, raw_id=0)),
  )
}

///|
test "TextMeasureQueryWire and TextMeasureResultWire roundtrip and defensive rejection" {
  let query : @wire.TextMeasureQueryWire = {
    font_weight: 600,
    font_style_tag: 1,
    wrap_mode_tag: 0,
    line_height_kind: 1,
    max_lines: 2,
    avail_width_kind: 0,
    avail_height_kind: 2,
    font_size: 14.0,
    line_height_value: 1.25,
    avail_width_value: 240.0,
    avail_height_value: 0.0,
  }
  let qbytes = @wire.encode_text_measure_query(query).unwrap()
  assert_eq(qbytes.length(), @wire.TEXT_MEASURE_QUERY_BYTES)
  assert_eq(qbytes.length() % @wire.WIRE_ALIGNMENT, 0)
  assert_eq(@wire.decode_text_measure_query(qbytes), Ok(query))

  // Non-zero pad at offset 36
  assert_eq(
    @wire.decode_text_measure_query(patch_u32_le(qbytes, 36, 1U)),
    Err(@wire.ProtocolError::NonZeroPadding(offset=36)),
  )
  // NaN font_size at offset 40
  assert_eq(
    @wire.decode_text_measure_query(
      patch_u64_le(qbytes, 40, 0x7FF8000000000000UL),
    ),
    Err(@wire.ProtocolError::NonFiniteFloat(offset=40)),
  )

  let res : @wire.TextMeasureResultWire = {
    line_count: 1,
    shaped_text_id: 2147483647,
    width: 88.5,
    height: 18.0,
    first_baseline: 14.0,
    last_baseline: 14.0,
  }
  let rbytes = @wire.encode_text_measure_result(res).unwrap()
  assert_eq(rbytes.length(), @wire.TEXT_MEASURE_RESULT_BYTES)
  assert_eq(rbytes.length() % @wire.WIRE_ALIGNMENT, 0)
  assert_eq(@wire.decode_text_measure_result(rbytes), Ok(res))

  // Negative shaped_text_id
  assert_eq(
    @wire.decode_text_measure_result(patch_u32_le(rbytes, 12, 0xFFFFFFFFU)),
    Err(@wire.ProtocolError::InvalidShapedTextId(offset=12, raw_id=-1)),
  )
  // +Inf width
  assert_eq(
    @wire.decode_text_measure_result(
      patch_u64_le(rbytes, 16, 0x7FF0000000000000UL),
    ),
    Err(@wire.ProtocolError::NonFiniteFloat(offset=16)),
  )
  // Negative -Inf height at offset 24
  assert_eq(
    @wire.decode_text_measure_result(
      patch_u64_le(rbytes, 24, 0xFFF0000000000000UL),
    ),
    Err(@wire.ProtocolError::NonFiniteFloat(offset=24)),
  )
}

///|
test "FrameCommit odd retired-only count (0 acquired, 1 retired) and unbalanced embedded @locus stack rejection" {
  let empty_locus = @locus.encode_frame(@locus.DisplayFrame::empty())
  let ret_only = @wire.encode_frame_commit(
    @wire.FrameCommit::new(
      frame_seq=7,
      is_noop=true,
      has_damage=false,
      has_ops=false,
      cursor=@wire.CursorKind::Arrow,
      scene_acquired_ids=[],
      scene_retired_ids=[42],
      display_frame_bytes=empty_locus,
    ),
  ).unwrap()
  let decoded = @wire.decode_frame_commit(ret_only).unwrap()
  assert_eq(decoded.display_frame_offset, 48)
  assert_eq(decoded.display_frame_offset % 8, 0)
  assert_eq(decoded.scene_acquired_ids, [])
  assert_eq(decoded.scene_retired_ids, [42])
  // Corrupting N-01 padding at offset 44 must fail
  assert_eq(
    @wire.decode_frame_commit(patch_u32_le(ret_only, 44, 0x10U)),
    Err(@wire.ProtocolError::NonZeroPadding(offset=44)),
  )

  // Unbalanced @locus DisplayFrame (PushTransform without PopTransform) inside FrameCommit must fail!
  let bad_locus = @locus.encode_frame(
    @locus.DisplayFrame::from_parts([@locus.Rect::new(0.0, 0.0, 10.0, 10.0)], [
      @locus.RenderOp::push_transform(@locus.Transform2D::identity()),
    ]),
  )
  let bad_commit = @wire.encode_frame_commit(
    @wire.FrameCommit::new(
      frame_seq=8,
      is_noop=false,
      has_damage=true,
      has_ops=true,
      cursor=@wire.CursorKind::Arrow,
      scene_acquired_ids=[],
      scene_retired_ids=[],
      display_frame_bytes=bad_locus,
    ),
  ).unwrap()
  match @wire.decode_frame_commit(bad_commit) {
    Err(
      @wire.ProtocolError::EmbeddedDisplayFrameError(
        @locus.WireError::UnbalancedStack(_),
      ),
    ) => ()
    _ => fail("expected EmbeddedDisplayFrameError(UnbalancedStack)")
  }
}

///|
test "DEF-02 regression: TextMeasureQueryWire -0.0 in all 3 conditional double slots maintains encode/decode symmetry" {
  let neg_zero = 0x8000000000000000UL.reinterpret_as_double()
  let q_line_height : @wire.TextMeasureQueryWire = {
    font_weight: 400,
    font_style_tag: 0,
    wrap_mode_tag: 0,
    line_height_kind: 0,
    max_lines: 0,
    avail_width_kind: 0,
    avail_height_kind: 0,
    font_size: 14.0,
    line_height_value: neg_zero,
    avail_width_value: 100.0,
    avail_height_value: 50.0,
  }
  assert_eq(
    @wire.encode_text_measure_query(q_line_height),
    Err(@wire.ProtocolError::NonZeroPadding(offset=48)),
  )

  let q_avail_w : @wire.TextMeasureQueryWire = {
    font_weight: 400,
    font_style_tag: 0,
    wrap_mode_tag: 0,
    line_height_kind: 0,
    max_lines: 0,
    avail_width_kind: 2,
    avail_height_kind: 0,
    font_size: 14.0,
    line_height_value: 0.0,
    avail_width_value: neg_zero,
    avail_height_value: 50.0,
  }
  assert_eq(
    @wire.encode_text_measure_query(q_avail_w),
    Err(@wire.ProtocolError::NonZeroPadding(offset=56)),
  )

  let q_avail_h : @wire.TextMeasureQueryWire = {
    font_weight: 400,
    font_style_tag: 0,
    wrap_mode_tag: 0,
    line_height_kind: 0,
    max_lines: 0,
    avail_width_kind: 0,
    avail_height_kind: 1,
    font_size: 14.0,
    line_height_value: 0.0,
    avail_width_value: 100.0,
    avail_height_value: neg_zero,
  }
  assert_eq(
    @wire.encode_text_measure_query(q_avail_h),
    Err(@wire.ProtocolError::NonZeroPadding(offset=64)),
  )

  // Verify decoder returns the exact same NonZeroPadding error for raw -0.0 bytes at offsets 48, 56, 64.
  let valid_all_unused : @wire.TextMeasureQueryWire = {
    font_weight: 400,
    font_style_tag: 0,
    wrap_mode_tag: 0,
    line_height_kind: 0,
    max_lines: 0,
    avail_width_kind: 2,
    avail_height_kind: 1,
    font_size: 14.0,
    line_height_value: 0.0,
    avail_width_value: 0.0,
    avail_height_value: 0.0,
  }
  let raw = @wire.encode_text_measure_query(valid_all_unused).unwrap()
  assert_eq(@wire.decode_text_measure_query(raw), Ok(valid_all_unused))
  assert_eq(
    @wire.decode_text_measure_query(patch_u64_le(raw, 48, 0x8000000000000000UL)),
    Err(@wire.ProtocolError::NonZeroPadding(offset=48)),
  )
  assert_eq(
    @wire.decode_text_measure_query(patch_u64_le(raw, 56, 0x8000000000000000UL)),
    Err(@wire.ProtocolError::NonZeroPadding(offset=56)),
  )
  assert_eq(
    @wire.decode_text_measure_query(patch_u64_le(raw, 64, 0x8000000000000000UL)),
    Err(@wire.ProtocolError::NonZeroPadding(offset=64)),
  )
}

///|
test "DEF-02 sibling regression: encode_frame_commit rejects all logically contradictory flag combinations" {
  let empty_locus = @locus.encode_frame(@locus.DisplayFrame::empty())
  let bad_flags : Array[Int32] = [
    0,
    @wire.FRAME_FLAG_IS_NOOP | @wire.FRAME_FLAG_HAS_DAMAGE,
    @wire.FRAME_FLAG_HAS_OPS,
    @wire.FRAME_FLAG_IS_NOOP | @wire.FRAME_FLAG_HAS_OPS,
    @wire.FRAME_FLAG_IS_NOOP |
    @wire.FRAME_FLAG_HAS_DAMAGE |
    @wire.FRAME_FLAG_HAS_OPS,
    8,
    -1,
  ]
  for flags in bad_flags {
    let commit : @wire.FrameCommit = {
      frame_seq: 0,
      flags,
      cursor: @wire.CursorKind::Arrow,
      scene_acquired_ids: [],
      scene_retired_ids: [],
      display_frame_bytes: empty_locus,
    }
    assert_eq(
      @wire.encode_frame_commit(commit),
      Err(@wire.ProtocolError::InvalidFlags(offset=12, flags~)),
    )
  }
}

///|
test "WindowHandle generational packing, unpacking, and invalid sentinel rejection" {
  let h1 = @wire.WindowHandle::new(window_id=1, host_generation=1)
  assert_true(h1.is_valid())
  assert_eq(h1.to_u64(), 0x00000001_00000001UL)
  assert_eq(@wire.WindowHandle::from_u64(h1.to_u64()), Some(h1))

  let h_max = @wire.WindowHandle::new(
    window_id=2147483647,
    host_generation=2147483647,
  )
  assert_true(h_max.is_valid())
  assert_eq(h_max.to_u64(), 0x7FFFFFFF_7FFFFFFFUL)
  assert_eq(@wire.WindowHandle::from_u64(h_max.to_u64()), Some(h_max))

  let h_diff_gen = @wire.WindowHandle::new(window_id=1, host_generation=2)
  assert_true(h1 != h_diff_gen)
  assert_true(h1.to_u64() != h_diff_gen.to_u64())

  // Invalid handles must report is_valid == false and pack to 0UL.
  let invalids : Array[@wire.WindowHandle] = [
    @wire.WindowHandle::invalid(),
    @wire.WindowHandle::new(window_id=0, host_generation=1),
    @wire.WindowHandle::new(window_id=1, host_generation=0),
    @wire.WindowHandle::new(window_id=-1, host_generation=1),
    @wire.WindowHandle::new(window_id=1, host_generation=-1),
  ]
  for inv in invalids {
    assert_false(inv.is_valid())
    assert_eq(inv.to_u64(), 0UL)
  }

  // Raw UInt64 values with zero or negative 31-bit components must unpack to None.
  assert_eq(@wire.WindowHandle::from_u64(0UL), None)
  assert_eq(@wire.WindowHandle::from_u64(0x00000001_00000000UL), None)
  assert_eq(@wire.WindowHandle::from_u64(0x00000000_00000001UL), None)
  assert_eq(@wire.WindowHandle::from_u64(0x80000000_00000001UL), None)
  assert_eq(@wire.WindowHandle::from_u64(0x00000001_80000000UL), None)
}

///|
test "EVENT_TAG_SURFACE_LOST (10) and EVENT_TAG_PROBE_STEP (11) strict positive and negative wire validation" {
  // SurfaceLost roundtrip and non-zero padding rejection (including -0.0 in f64 slots).
  let sl_bytes = @wire.encode_host_event(@wire.HostEvent::SurfaceLost).unwrap()
  assert_eq(sl_bytes.length(), @wire.HOST_EVENT_BYTES)
  assert_eq(@wire.decode_host_event(sl_bytes), Ok(@wire.HostEvent::SurfaceLost))
  for off in [16, 20, 24, 28] {
    assert_eq(
      @wire.decode_host_event(patch_u32_le(sl_bytes, off, 1U)),
      Err(@wire.ProtocolError::NonZeroPadding(offset=off)),
    )
  }
  for off in [32, 40, 48] {
    assert_eq(
      @wire.decode_host_event(patch_u64_le(sl_bytes, off, 0x8000000000000000UL)),
      Err(@wire.ProtocolError::NonZeroPadding(offset=off)),
    )
  }

  // ProbeStep valid range 1..5 roundtrip.
  for step = @wire.PROBE_STEP_MIN; step <= @wire.PROBE_STEP_MAX; step = step + 1 {
    let ev = @wire.HostEvent::ProbeStep(step~)
    let raw = @wire.encode_host_event(ev).unwrap()
    assert_eq(raw.length(), @wire.HOST_EVENT_BYTES)
    assert_eq(@wire.decode_host_event(raw), Ok(ev))
  }

  // ProbeStep out-of-range values rejected identically by encoder and decoder.
  for bad_step in [-1, 0, 6, 99] {
    assert_eq(
      @wire.encode_host_event(@wire.HostEvent::ProbeStep(step=bad_step)),
      Err(@wire.ProtocolError::InvalidValue(offset=16)),
    )
  }
  let valid_probe = @wire.encode_host_event(@wire.HostEvent::ProbeStep(step=3)).unwrap()
  assert_eq(
    @wire.decode_host_event(patch_u32_le(valid_probe, 16, 0U)),
    Err(@wire.ProtocolError::InvalidValue(offset=16)),
  )
  assert_eq(
    @wire.decode_host_event(patch_u32_le(valid_probe, 16, 6U)),
    Err(@wire.ProtocolError::InvalidValue(offset=16)),
  )
  assert_eq(
    @wire.decode_host_event(patch_u32_le(valid_probe, 16, 0xFFFFFFFFU)),
    Err(@wire.ProtocolError::InvalidValue(offset=16)),
  )
  // Non-zero padding in ProbeStep unused slots must be rejected.
  for off in [20, 24, 28] {
    assert_eq(
      @wire.decode_host_event(patch_u32_le(valid_probe, off, 1U)),
      Err(@wire.ProtocolError::NonZeroPadding(offset=off)),
    )
  }
  for off in [32, 40, 48] {
    assert_eq(
      @wire.decode_host_event(
        patch_u64_le(valid_probe, off, 0x8000000000000000UL),
      ),
      Err(@wire.ProtocolError::NonZeroPadding(offset=off)),
    )
  }
  // Tag 23 (first unassigned tag above 22) remains invalid.
  assert_eq(
    @wire.decode_host_event(patch_u32_le(valid_probe, 8, 23U)),
    Err(@wire.ProtocolError::InvalidEnumTag(offset=8, tag=23)),
  )
}

///|
test "Extended HostEvent tags 12..22 roundtrip with 8-byte alignment, CJK, and Emoji surrogate pairs" {
  let events : Array[@wire.HostEvent] = [
    @wire.HostEvent::PointerWheel(
      pointer_id=0,
      x=400.0,
      y=82.5,
      delta_x=-12.25,
      delta_y=36.0,
      modifiers=@wire.MODIFIER_SHIFT,
    ),
    @wire.HostEvent::PointerCancel(pointer_id=2),
    @wire.HostEvent::CaretBlinkTick,
    @wire.HostEvent::KeyEvent(
      key_kind=@wire.KEY_KIND_DOWN,
      key_code_tag=@wire.KEY_CODE_TAB,
      key_arg=0,
      modifiers=@wire.MODIFIER_SHIFT,
      text="",
    ),
    @wire.HostEvent::KeyEvent(
      key_kind=@wire.KEY_KIND_DOWN,
      key_code_tag=@wire.KEY_CODE_CHAR,
      key_arg=122, // 'z'
      modifiers=@wire.MODIFIER_META,
      text="z",
    ),
    @wire.HostEvent::KeyEvent(
      key_kind=@wire.KEY_KIND_REPEAT,
      key_code_tag=@wire.KEY_CODE_F,
      key_arg=12,
      modifiers=0,
      text="",
    ),
    @wire.HostEvent::KeyEvent(
      key_kind=@wire.KEY_KIND_UP,
      key_code_tag=@wire.KEY_CODE_NAMED,
      key_arg=0,
      modifiers=0,
      text="MediaPlay",
    ),
    // 0, 1, 2, 3, 4, 5 UTF-16 code units covering every 8-byte padding remainder!
    @wire.HostEvent::ImeSetMarkedText(
      text="",
      sub_sel_start=0,
      sub_sel_len=0,
      rep_start=@wire.IME_NO_REPLACEMENT,
      rep_len=0,
    ),
    @wire.HostEvent::ImeSetMarkedText(
      text="中",
      sub_sel_start=0,
      sub_sel_len=1,
      rep_start=0,
      rep_len=2,
    ),
    @wire.HostEvent::ImeSetMarkedText(
      text="你好",
      sub_sel_start=1,
      sub_sel_len=1,
      rep_start=@wire.IME_NO_REPLACEMENT,
      rep_len=0,
    ),
    @wire.HostEvent::ImeSetMarkedText(
      text="A😀", // 3 UTF-16 code units (1 BMP + 1 surrogate pair)
      sub_sel_start=1,
      sub_sel_len=2,
      rep_start=4,
      rep_len=0,
    ),
    @wire.HostEvent::ImeUpdateComposition(text="拼音输入", cursor_pos=2),
    @wire.HostEvent::ImeUpdateComposition(text="😀🎉A", cursor_pos=5),
    @wire.HostEvent::ImeUnmarkText,
    @wire.HostEvent::ImeCancelComposition,
    @wire.HostEvent::ImeInsertText(
      text="中文😀\u0000!",
      rep_start=@wire.IME_NO_REPLACEMENT,
      rep_len=0,
    ),
    @wire.HostEvent::ImeInsertText(text="词", rep_start=1, rep_len=3),
    @wire.HostEvent::WorkspaceAction(
      action=@wire.WORKSPACE_ACTION_REORDER_ROWS,
      arg0=0,
      arg1=2,
    ),
    @wire.HostEvent::WorkspaceAction(
      action=@wire.WORKSPACE_ACTION_OPEN_CONTEXT_MENU,
      arg0=400,
      arg1=120,
    ),
    @wire.HostEvent::ClipboardPaste(text="Copied 中文 🚀 text"),
    @wire.HostEvent::ClipboardPaste(text=""),
  ]
  for ev in events {
    let encoded = @wire.encode_host_event(ev).unwrap()
    assert_eq(encoded.length() % @wire.WIRE_ALIGNMENT, 0)
    assert_eq(@wire.decode_host_event(encoded), Ok(ev))
  }
  // Verify exact padded byte lengths for 0..5 UTF-16 units.
  assert_eq(@wire.host_event_aligned_bytes(0), 56)
  assert_eq(@wire.host_event_aligned_bytes(1), 64)
  assert_eq(@wire.host_event_aligned_bytes(2), 64)
  assert_eq(@wire.host_event_aligned_bytes(3), 64)
  assert_eq(@wire.host_event_aligned_bytes(4), 64)
  assert_eq(@wire.host_event_aligned_bytes(5), 72)
}

///|
test "Extended HostEvent tags 12..22 reject truncated, unaligned, out-of-range, non-zero pad, and non-finite inputs" {
  // 1. PointerWheel (64 bytes)
  let wheel = @wire.encode_host_event(
    @wire.HostEvent::PointerWheel(
      pointer_id=0,
      x=10.0,
      y=20.0,
      delta_x=1.5,
      delta_y=-3.0,
      modifiers=0,
    ),
  ).unwrap()
  assert_eq(wheel.length(), @wire.HOST_EVENT_WHEEL_BYTES)
  // Truncated wheel to 56 bytes
  assert_eq(
    @wire.decode_host_event(wheel[0:56].to_owned()),
    Err(@wire.ProtocolError::TruncatedPayload(offset=56)),
  )
  // Wheel with wrong declared_len (56 instead of 64)
  assert_eq(
    @wire.decode_host_event(patch_u32_le(wheel, 12, 56U)),
    Err(@wire.ProtocolError::LengthMismatch(expected=64, actual=56)),
  )
  // Wheel with trailing bytes
  assert_eq(
    @wire.decode_host_event(append_zero_bytes(wheel, 8)),
    Err(@wire.ProtocolError::TrailingBytes(offset=64)),
  )
  // Wheel with NaN delta_y (offset 56)
  assert_eq(
    @wire.decode_host_event(patch_u64_le(wheel, 56, 0x7FF8000000000000UL)),
    Err(@wire.ProtocolError::NonFiniteFloat(offset=56)),
  )
  // Wheel with Inf delta_x (offset 48)
  assert_eq(
    @wire.decode_host_event(patch_u64_le(wheel, 48, 0x7FF0000000000000UL)),
    Err(@wire.ProtocolError::NonFiniteFloat(offset=48)),
  )
  // Wheel encode rejects non-finite delta_y
  assert_eq(
    @wire.encode_host_event(
      @wire.HostEvent::PointerWheel(
        pointer_id=0,
        x=0.0,
        y=0.0,
        delta_x=0.0,
        delta_y=0.0 / 0.0,
        modifiers=0,
      ),
    ),
    Err(@wire.ProtocolError::NonFiniteFloat(offset=56)),
  )

  // 2. Variable-length UTF-16 events: non-zero trailing pad bytes rejected!
  let marked_1 = @wire.encode_host_event(
    @wire.HostEvent::ImeSetMarkedText(
      text="中", // 1 UTF-16 unit = 2 bytes at 56..57; pad bytes at 58..63
      sub_sel_start=0,
      sub_sel_len=1,
      rep_start=@wire.IME_NO_REPLACEMENT,
      rep_len=0,
    ),
  ).unwrap()
  assert_eq(marked_1.length(), 64)
  for pad_off = 58; pad_off < 64; pad_off = pad_off + 1 {
    assert_eq(
      @wire.decode_host_event(patch_byte(marked_1, pad_off, b'\x01')),
      Err(@wire.ProtocolError::NonZeroPadding(offset=pad_off)),
    )
  }
  // Truncated variable-length payload (declared 64, actual 56)
  assert_eq(
    @wire.decode_host_event(marked_1[0:56].to_owned()),
    Err(@wire.ProtocolError::TruncatedPayload(offset=56)),
  )
  // Trailing bytes after variable-length payload
  assert_eq(
    @wire.decode_host_event(append_zero_bytes(marked_1, 8)),
    Err(@wire.ProtocolError::TrailingBytes(offset=64)),
  )
  // Unaligned declared_len on variable-length event
  assert_eq(
    @wire.decode_host_event(patch_u32_le(marked_1, 12, 60U)),
    Err(@wire.ProtocolError::UnalignedLength(60)),
  )
  // Length mismatch between declared_len and utf16_len
  assert_eq(
    @wire.decode_host_event(patch_u32_le(marked_1, 32, 5U)),
    Err(@wire.ProtocolError::LengthMismatch(expected=72, actual=64)),
  )
  // Negative utf16_len
  assert_eq(
    @wire.decode_host_event(patch_u32_le(marked_1, 32, 0xFFFFFFFFU)),
    Err(@wire.ProtocolError::NegativeCount(offset=32, value=-1)),
  )
  // Invalid replacement range (rep_start == -1 with non-zero rep_len)
  assert_eq(
    @wire.encode_host_event(
      @wire.HostEvent::ImeSetMarkedText(
        text="a",
        sub_sel_start=0,
        sub_sel_len=1,
        rep_start=-1,
        rep_len=2,
      ),
    ),
    Err(@wire.ProtocolError::InvalidValue(offset=28)),
  )
  assert_eq(
    @wire.encode_host_event(
      @wire.HostEvent::ImeInsertText(text="a", rep_start=-2, rep_len=0),
    ),
    Err(@wire.ProtocolError::InvalidValue(offset=16)),
  )

  // 3. KeyEvent validation (surrogate key_arg, bad F key, non-zero key_arg on Tab)
  assert_eq(
    @wire.encode_host_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_CHAR,
        key_arg=0xD800,
        modifiers=0,
        text="",
      ),
    ),
    Err(@wire.ProtocolError::InvalidValue(offset=24)),
  )
  assert_eq(
    @wire.encode_host_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_F,
        key_arg=25,
        modifiers=0,
        text="",
      ),
    ),
    Err(@wire.ProtocolError::InvalidValue(offset=24)),
  )
  assert_eq(
    @wire.encode_host_event(
      @wire.HostEvent::KeyEvent(
        key_kind=@wire.KEY_KIND_DOWN,
        key_code_tag=@wire.KEY_CODE_TAB,
        key_arg=1,
        modifiers=0,
        text="",
      ),
    ),
    Err(@wire.ProtocolError::InvalidValue(offset=24)),
  )
  // 4. WorkspaceAction invalid tag
  assert_eq(
    @wire.encode_host_event(
      @wire.HostEvent::WorkspaceAction(action=0, arg0=0, arg1=0),
    ),
    Err(@wire.ProtocolError::InvalidEnumTag(offset=16, tag=0)),
  )
  assert_eq(
    @wire.encode_host_event(
      @wire.HostEvent::WorkspaceAction(action=9, arg0=0, arg1=0),
    ),
    Err(@wire.ProtocolError::InvalidEnumTag(offset=16, tag=9)),
  )
  // 5. CaretBlinkTick / ImeUnmarkText / ImeCancelComposition non-zero pad rejected
  let blink = @wire.encode_host_event(@wire.HostEvent::CaretBlinkTick).unwrap()
  assert_eq(
    @wire.decode_host_event(patch_u32_le(blink, 16, 1U)),
    Err(@wire.ProtocolError::NonZeroPadding(offset=16)),
  )
}
