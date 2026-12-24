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
  // Tag 33 (first unassigned tag above 32) remains invalid.
  assert_eq(
    @wire.decode_host_event(patch_u32_le(valid_probe, 8, 33U)),
    Err(@wire.ProtocolError::InvalidEnumTag(offset=8, tag=33)),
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
    @wire.HostEvent::WorkspaceAction(
      action=@wire.WORKSPACE_ACTION_SCROLL_DROP_DOCK,
      arg0=160,
      arg1=0,
    ),
    @wire.HostEvent::WorkspaceAction(
      action=@wire.WORKSPACE_ACTION_REBUILD_MENU,
      arg0=0,
      arg1=0,
    ),
    @wire.HostEvent::WorkspaceAction(
      action=@wire.WORKSPACE_ACTION_TOGGLE_MENU_SAVE_ENABLED,
      arg0=0,
      arg1=0,
    ),
    @wire.HostEvent::WorkspaceAction(
      action=@wire.WORKSPACE_ACTION_TOGGLE_MENU_AUTO_SAVE,
      arg0=1,
      arg1=0,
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
      @wire.HostEvent::WorkspaceAction(
        action=@wire.WORKSPACE_ACTION_MAX + 1,
        arg0=0,
        arg1=0,
      ),
    ),
    Err(
      @wire.ProtocolError::InvalidEnumTag(
        offset=16,
        tag=@wire.WORKSPACE_ACTION_MAX + 1,
      ),
    ),
  )
  // 5. CaretBlinkTick / ImeUnmarkText / ImeCancelComposition non-zero pad rejected
  let blink = @wire.encode_host_event(@wire.HostEvent::CaretBlinkTick).unwrap()
  assert_eq(
    @wire.decode_host_event(patch_u32_le(blink, 16, 1U)),
    Err(@wire.ProtocolError::NonZeroPadding(offset=16)),
  )
}

///|
test "HostEvent::A11yAction (tag 23) roundtrip across all 5 actions, embedded NUL, and surrogate pairs" {
  let events : Array[@wire.HostEvent] = [
    @wire.HostEvent::A11yAction(
      node_id=1,
      action=@wire.A11Y_ACTION_PRESS,
      text="",
    ),
    @wire.HostEvent::A11yAction(
      node_id=42,
      action=@wire.A11Y_ACTION_FOCUS,
      text="",
    ),
    @wire.HostEvent::A11yAction(
      node_id=7,
      action=@wire.A11Y_ACTION_SET_VALUE,
      text="",
    ),
    @wire.HostEvent::A11yAction(
      node_id=8,
      action=@wire.A11Y_ACTION_SET_VALUE,
      text="中", // 1 UTF-16 code unit -> 6 pad bytes
    ),
    @wire.HostEvent::A11yAction(
      node_id=9,
      action=@wire.A11Y_ACTION_SET_VALUE,
      text="你好", // 2 UTF-16 code units -> 4 pad bytes
    ),
    @wire.HostEvent::A11yAction(
      node_id=10,
      action=@wire.A11Y_ACTION_SET_VALUE,
      text="A😀", // 3 UTF-16 code units (BMP + surrogate pair) -> 2 pad bytes
    ),
    @wire.HostEvent::A11yAction(
      node_id=11,
      action=@wire.A11Y_ACTION_SET_VALUE,
      text="ab\u0000c", // 4 UTF-16 code units with embedded NUL -> 0 pad bytes
    ),
    @wire.HostEvent::A11yAction(
      node_id=12,
      action=@wire.A11Y_ACTION_SET_VALUE,
      text="Hi🚀\u0000!", // 6 UTF-16 code units
    ),
    @wire.HostEvent::A11yAction(
      node_id=13,
      action=@wire.A11Y_ACTION_EXPAND_COLLAPSE,
      text="",
    ),
    @wire.HostEvent::A11yAction(
      node_id=14,
      action=@wire.A11Y_ACTION_SCROLL_INTO_VIEW,
      text="",
    ),
  ]
  for ev in events {
    let encoded = @wire.encode_host_event(ev).unwrap()
    assert_eq(encoded.length() % @wire.WIRE_ALIGNMENT, 0)
    assert_eq(@wire.decode_host_event(encoded), Ok(ev))
  }
}

///|
test "HostEvent::A11yAction rejects invalid node_id, action tag, unexpected text, and non-zero padding" {
  // Invalid node_id <= 0
  assert_eq(
    @wire.encode_host_event(
      @wire.HostEvent::A11yAction(
        node_id=0,
        action=@wire.A11Y_ACTION_PRESS,
        text="",
      ),
    ),
    Err(@wire.ProtocolError::InvalidValue(offset=16)),
  )
  assert_eq(
    @wire.encode_host_event(
      @wire.HostEvent::A11yAction(
        node_id=-3,
        action=@wire.A11Y_ACTION_PRESS,
        text="",
      ),
    ),
    Err(@wire.ProtocolError::InvalidValue(offset=16)),
  )
  // Invalid action tags (0 and 6)
  assert_eq(
    @wire.encode_host_event(
      @wire.HostEvent::A11yAction(node_id=1, action=0, text=""),
    ),
    Err(@wire.ProtocolError::InvalidEnumTag(offset=20, tag=0)),
  )
  assert_eq(
    @wire.encode_host_event(
      @wire.HostEvent::A11yAction(node_id=1, action=6, text=""),
    ),
    Err(@wire.ProtocolError::InvalidEnumTag(offset=20, tag=6)),
  )
  // Non-SetValue action with non-empty text
  assert_eq(
    @wire.encode_host_event(
      @wire.HostEvent::A11yAction(
        node_id=1,
        action=@wire.A11Y_ACTION_PRESS,
        text="nope",
      ),
    ),
    Err(@wire.ProtocolError::InvalidValue(offset=32)),
  )

  // Decode-side validation on patched valid SetValue packet (1 UTF-16 unit -> pad at 58..63)
  let valid = @wire.encode_host_event(
    @wire.HostEvent::A11yAction(
      node_id=5,
      action=@wire.A11Y_ACTION_SET_VALUE,
      text="中",
    ),
  ).unwrap()
  assert_eq(valid.length(), 64)
  // Invalid node_id = 0
  assert_eq(
    @wire.decode_host_event(patch_u32_le(valid, 16, 0U)),
    Err(@wire.ProtocolError::InvalidValue(offset=16)),
  )
  // Invalid action tag = 9
  assert_eq(
    @wire.decode_host_event(patch_u32_le(valid, 20, 9U)),
    Err(@wire.ProtocolError::InvalidEnumTag(offset=20, tag=9)),
  )
  // Action changed to Press (1) while utf16_len == 1
  assert_eq(
    @wire.decode_host_event(patch_u32_le(valid, 20, 1U)),
    Err(@wire.ProtocolError::InvalidValue(offset=32)),
  )
  // Non-zero reserved fields at 24, 28, 36, 40, 48
  assert_eq(
    @wire.decode_host_event(patch_u32_le(valid, 24, 1U)),
    Err(@wire.ProtocolError::NonZeroPadding(offset=24)),
  )
  assert_eq(
    @wire.decode_host_event(patch_u32_le(valid, 28, 1U)),
    Err(@wire.ProtocolError::NonZeroPadding(offset=28)),
  )
  assert_eq(
    @wire.decode_host_event(patch_u32_le(valid, 36, 1U)),
    Err(@wire.ProtocolError::NonZeroPadding(offset=36)),
  )
  assert_eq(
    @wire.decode_host_event(patch_u64_le(valid, 40, 1UL)),
    Err(@wire.ProtocolError::NonZeroPadding(offset=40)),
  )
  assert_eq(
    @wire.decode_host_event(patch_u64_le(valid, 48, 1UL)),
    Err(@wire.ProtocolError::NonZeroPadding(offset=48)),
  )
  // Non-zero UTF-16 trailing pad bytes (58..63)
  for p = 58; p < 64; p = p + 1 {
    assert_eq(
      @wire.decode_host_event(patch_byte(valid, p, b'\x01')),
      Err(@wire.ProtocolError::NonZeroPadding(offset=p)),
    )
  }
  // Truncated & trailing
  assert_eq(
    @wire.decode_host_event(valid[0:56].to_owned()),
    Err(@wire.ProtocolError::TruncatedPayload(offset=56)),
  )
  assert_eq(
    @wire.decode_host_event(append_zero_bytes(valid, 8)),
    Err(@wire.ProtocolError::TrailingBytes(offset=64)),
  )
}

///|
test "A11yUpdateWire roundtrip across empty reset, odd/even removals, all 13 roles, and UTF-16 alignment" {
  // 1. Minimal empty reset packet (40 bytes)
  let empty_upd = @wire.A11yUpdateWire::new(
    seq=0,
    root_id=0,
    focused_id=0,
    active_modal_id=0,
    full_reset=true,
    focus_changed=false,
    modal_changed=false,
    removed_ids=[],
    upserts=[],
  )
  let empty_bytes = @wire.encode_a11y_update(empty_upd).unwrap()
  assert_eq(empty_bytes.length(), @wire.A11Y_UPDATE_HEADER_BYTES)
  let decoded_empty = @wire.decode_a11y_update(empty_bytes).unwrap()
  assert_eq(decoded_empty, empty_upd)
  assert_true(decoded_empty.is_full_reset())
  assert_false(decoded_empty.is_focus_changed())
  assert_false(decoded_empty.is_modal_changed())

  // 2. Odd remove_count (3 removals -> 4B zero pad) + records covering all 13 roles & padding remainders
  let records : Array[@wire.A11yNodeRecordWire] = []
  let names = [
    "", "A", "AB", "A😀", "中文\u0000!", "Row 0", "Cell", "Split", "Btn", "List",
    "Menu", "Item", "Dialog",
  ]
  for r = 1; r <= 13; r = r + 1 {
    let val = if r == @wire.A11Y_ROLE_TEXT_FIELD { "Hello😀\u0000!" } else { "" }
    let sel_start = if r == @wire.A11Y_ROLE_TEXT_FIELD { 2 } else { 0 }
    let sel_end = if r == @wire.A11Y_ROLE_TEXT_FIELD { val.length() } else { 0 }
    let kids = if r == 1 { [2, 3, 4] } else if r == 2 { [5] } else { [] }
    let rec : @wire.A11yNodeRecordWire = {
      node_id: r,
      parent_id: if r == 1 { 0 } else { 1 },
      role_tag: r,
      state_flags: if r == 13 {
        @wire.A11Y_STATE_MODAL
      } else if r == 4 {
        @wire.A11Y_STATE_FOCUSED | @wire.A11Y_STATE_CHECKED
      } else if r == 10 {
        @wire.A11Y_STATE_EXPANDABLE | @wire.A11Y_STATE_EXPANDED
      } else {
        0
      },
      action_mask: if r == 4 {
        @wire.A11Y_ACTION_MASK_PRESS | @wire.A11Y_ACTION_MASK_FOCUS
      } else if r == 5 {
        @wire.A11Y_ACTION_MASK_SET_VALUE | @wire.A11Y_ACTION_MASK_FOCUS
      } else {
        0
      },
      selection_start: sel_start,
      selection_end: sel_end,
      row_count: if r == @wire.A11Y_ROLE_TABLE { 100000 } else { 0 },
      row_index: if r == @wire.A11Y_ROLE_ROW || r == @wire.A11Y_ROLE_CELL {
        42
      } else {
        -1
      },
      col_count: if r == @wire.A11Y_ROLE_TABLE { 3 } else { 0 },
      col_index: if r == @wire.A11Y_ROLE_CELL { 1 } else { -1 },
      tree_level: if r == @wire.A11Y_ROLE_TREE_ITEM { 2 } else { -1 },
      bounds_x: r.to_double() * 10.5,
      bounds_y: r.to_double() * 4.25,
      bounds_width: 120.0,
      bounds_height: 32.0,
      children: kids,
      name: names[r - 1],
      value: val,
      identifier: if r == 4 {
        "btn.primary"
      } else if r == 5 {
        "tf-中文-🚀\u{0000}x"
      } else {
        ""
      },
    }
    records.push(rec)
  }
  let full_upd = @wire.A11yUpdateWire::new(
    seq=7,
    root_id=1,
    focused_id=4,
    active_modal_id=13,
    full_reset=false,
    focus_changed=true,
    modal_changed=true,
    removed_ids=[101, 102, 103],
    upserts=records,
  )
  assert_eq(@wire.a11y_update_upserts_offset(3), 56)
  assert_eq(@wire.a11y_update_upserts_offset(2), 48)
  let bytes = @wire.encode_a11y_update(full_upd).unwrap()
  assert_eq(bytes.length() % @wire.WIRE_ALIGNMENT, 0)
  let decoded = @wire.decode_a11y_update(bytes).unwrap()
  assert_eq(decoded, full_upd)
  assert_false(decoded.is_full_reset())
  assert_true(decoded.is_focus_changed())
  assert_true(decoded.is_modal_changed())
}

///|
test "A11yUpdateWire strictly rejects truncated, unaligned, malformed, non-zero pad, invalid role, and NaN bounds" {
  let rec : @wire.A11yNodeRecordWire = {
    node_id: 2,
    parent_id: 1,
    role_tag: @wire.A11Y_ROLE_TEXT_FIELD,
    state_flags: @wire.A11Y_STATE_FOCUSED,
    action_mask: @wire.A11Y_ACTION_MASK_SET_VALUE,
    selection_start: 0,
    selection_end: 1,
    row_count: 0,
    row_index: -1,
    col_count: 0,
    col_index: -1,
    tree_level: -1,
    bounds_x: 10.0,
    bounds_y: 20.0,
    bounds_width: 200.0,
    bounds_height: 32.0,
    children: [3],
    name: "N", // 1 UTF-16 unit = 2B
    value: "V", // 1 UTF-16 unit = 2B -> raw = 96 + 4 + 2 + 2 = 104 (0 pad), wait let's make 1 child + "N" + "" -> raw = 102 -> pad at +102, +103!
    identifier: "",
  }
  let rec_padded : @wire.A11yNodeRecordWire = { ..rec, selection_end: 0, value: "" }
  // 1 removal (odd) -> 4B pad at offset 44; upsert starts at offset 48; raw = 96+4+2 = 102 -> aligned = 104, pad at 48+102=150, 48+103=151.
  let valid_upd = @wire.A11yUpdateWire::new(
    seq=1,
    root_id=1,
    focused_id=2,
    active_modal_id=0,
    full_reset=false,
    focus_changed=true,
    modal_changed=false,
    removed_ids=[9],
    upserts=[rec_padded],
  )
  let bytes = @wire.encode_a11y_update(valid_upd).unwrap()
  assert_eq(bytes.length(), 48 + 104)
  assert_eq(@wire.decode_a11y_update(bytes), Ok(valid_upd))

  // Header errors
  assert_eq(
    @wire.decode_a11y_update(bytes[0:32].to_owned()),
    Err(@wire.ProtocolError::TruncatedHeader),
  )
  assert_eq(
    @wire.decode_a11y_update(patch_u32_le(bytes, 0, 0x12345678U)),
    Err(@wire.ProtocolError::InvalidMagic(0x12345678U)),
  )
  assert_eq(
    @wire.decode_a11y_update(patch_u32_le(bytes, 4, 2U)),
    Err(@wire.ProtocolError::UnsupportedVersion(2)),
  )
  assert_eq(
    @wire.decode_a11y_update(bytes[0:44].to_owned()),
    Err(@wire.ProtocolError::UnalignedLength(44)),
  )
  assert_eq(
    @wire.decode_a11y_update(patch_u32_le(bytes, 8, 32U)),
    Err(@wire.ProtocolError::LengthMismatch(expected=40, actual=32)),
  )
  assert_eq(
    @wire.decode_a11y_update(patch_u32_le(bytes, 8, 44U)),
    Err(@wire.ProtocolError::UnalignedLength(44)),
  )
  assert_eq(
    @wire.decode_a11y_update(bytes[0:48].to_owned()),
    Err(@wire.ProtocolError::TruncatedPayload(offset=48)),
  )
  assert_eq(
    @wire.decode_a11y_update(append_zero_bytes(bytes, 8)),
    Err(@wire.ProtocolError::TrailingBytes(offset=152)),
  )
  assert_eq(
    @wire.decode_a11y_update(patch_u32_le(bytes, 28, 0x08U)),
    Err(@wire.ProtocolError::InvalidFlags(offset=28, flags=8)),
  )
  // Invalid removed ID = 0
  assert_eq(
    @wire.decode_a11y_update(patch_u32_le(bytes, 40, 0U)),
    Err(@wire.ProtocolError::InvalidValue(offset=40)),
  )
  // Non-zero odd-remove 4-byte padding at offset 44
  assert_eq(
    @wire.decode_a11y_update(patch_u32_le(bytes, 44, 1U)),
    Err(@wire.ProtocolError::NonZeroPadding(offset=44)),
  )

  // Node record errors (rec_off = 48)
  // Invalid node_id = 0
  assert_eq(
    @wire.decode_a11y_update(patch_u32_le(bytes, 48, 0U)),
    Err(@wire.ProtocolError::InvalidValue(offset=48)),
  )
  // Invalid role_tag = 0 and 14
  assert_eq(
    @wire.decode_a11y_update(patch_u32_le(bytes, 48 + 8, 0U)),
    Err(@wire.ProtocolError::InvalidEnumTag(offset=56, tag=0)),
  )
  assert_eq(
    @wire.decode_a11y_update(patch_u32_le(bytes, 48 + 8, 14U)),
    Err(@wire.ProtocolError::InvalidEnumTag(offset=56, tag=14)),
  )
  // Valid A11Y_STATE_SECURE (128) and max valid state_flags (255) roundtrip cleanly
  let secure_bytes = patch_u32_le(bytes, 48 + 12, 0x80U)
  match @wire.decode_a11y_update(secure_bytes) {
    Ok(decoded) => {
      assert_eq(decoded.upserts.length(), 1)
      assert_eq(decoded.upserts[0].state_flags, @wire.A11Y_STATE_SECURE)
      assert_eq(@wire.encode_a11y_update(decoded), Ok(secure_bytes))
    }
    Err(_) => fail("expected A11Y_STATE_SECURE (128) to decode")
  }
  let max_flags_bytes = patch_u32_le(bytes, 48 + 12, 0xFFU)
  match @wire.decode_a11y_update(max_flags_bytes) {
    Ok(decoded) =>
      assert_eq(decoded.upserts[0].state_flags, @wire.A11Y_STATE_VALID_MASK)
    Err(_) => fail("expected A11Y_STATE_VALID_MASK (255) to decode")
  }
  // Invalid state_flags bit (256 out of bounds)
  assert_eq(
    @wire.decode_a11y_update(patch_u32_le(bytes, 48 + 12, 0x100U)),
    Err(@wire.ProtocolError::InvalidFlags(offset=60, flags=256)),
  )
  // Invalid action_mask bit
  assert_eq(
    @wire.decode_a11y_update(patch_u32_le(bytes, 48 + 16, 0x20U)),
    Err(@wire.ProtocolError::InvalidFlags(offset=64, flags=32)),
  )
  // Out-of-bounds selection_end (> value.length() == 0)
  assert_eq(
    @wire.decode_a11y_update(patch_u32_le(bytes, 48 + 24, 1U)),
    Err(@wire.ProtocolError::InvalidValue(offset=72)),
  )
  // Invalid row_index = -2
  assert_eq(
    @wire.decode_a11y_update(patch_u32_le(bytes, 48 + 32, 0xFFFFFFFEU)),
    Err(@wire.ProtocolError::InvalidValue(offset=80)),
  )
  // Negative identifier_u16 (-1) at +60 (offset 108)
  assert_eq(
    @wire.decode_a11y_update(patch_u32_le(bytes, 48 + 60, 0xFFFFFFFFU)),
    Err(@wire.ProtocolError::NegativeCount(offset=108, value=-1)),
  )
  // Over-limit identifier_u16 (> A11Y_MAX_UTF16_LEN) at +60 (offset 108)
  assert_eq(
    @wire.decode_a11y_update(
      patch_u32_le(bytes, 48 + 60, (@wire.A11Y_MAX_UTF16_LEN + 1).reinterpret_as_uint()),
    ),
    Err(@wire.ProtocolError::InvalidValue(offset=108)),
  )
  // Truncated identifier payload: claiming identifier_u16 = 4 overflows record/packet length
  assert_eq(
    @wire.decode_a11y_update(patch_u32_le(bytes, 48 + 60, 4U)),
    Err(@wire.ProtocolError::TruncatedPayload(offset=152)),
  )
  // NaN in bounds_x (+64 = 112) and +Inf in bounds_width (+80 = 128)
  assert_eq(
    @wire.decode_a11y_update(patch_u64_le(bytes, 48 + 64, 0x7FF8000000000000UL)),
    Err(@wire.ProtocolError::NonFiniteFloat(offset=112)),
  )
  assert_eq(
    @wire.decode_a11y_update(patch_u64_le(bytes, 48 + 80, 0x7FF0000000000000UL)),
    Err(@wire.ProtocolError::NonFiniteFloat(offset=128)),
  )
  // Negative bounds_height (-1.0)
  assert_eq(
    @wire.decode_a11y_update(patch_u64_le(bytes, 48 + 88, 0xBFF0000000000000UL)),
    Err(@wire.ProtocolError::InvalidValue(offset=136)),
  )
  // Invalid child ID = 0 at offset 48 + 96 = 144
  assert_eq(
    @wire.decode_a11y_update(patch_u32_le(bytes, 144, 0U)),
    Err(@wire.ProtocolError::InvalidValue(offset=144)),
  )
  // Non-zero trailing pad bytes at offsets 150 and 151
  assert_eq(
    @wire.decode_a11y_update(patch_byte(bytes, 150, b'\x01')),
    Err(@wire.ProtocolError::NonZeroPadding(offset=150)),
  )
  assert_eq(
    @wire.decode_a11y_update(patch_byte(bytes, 151, b'\xFF')),
    Err(@wire.ProtocolError::NonZeroPadding(offset=151)),
  )
  // Encode-side rejects NaN bounds and invalid role
  let nan_rec : @wire.A11yNodeRecordWire = { ..rec, bounds_y: 0.0 / 0.0 }
  assert_eq(
    @wire.encode_a11y_update(
      @wire.A11yUpdateWire::new(
        seq=1,
        root_id=1,
        focused_id=0,
        active_modal_id=0,
        full_reset=false,
        focus_changed=false,
        modal_changed=false,
        removed_ids=[],
        upserts=[nan_rec],
      ),
    ),
    Err(@wire.ProtocolError::NonFiniteFloat(offset=40 + 72)),
  )
  let bad_role_rec : @wire.A11yNodeRecordWire = { ..rec, role_tag: 99 }
  assert_eq(
    @wire.encode_a11y_update(
      @wire.A11yUpdateWire::new(
        seq=1,
        root_id=1,
        focused_id=0,
        active_modal_id=0,
        full_reset=false,
        focus_changed=false,
        modal_changed=false,
        removed_ids=[],
        upserts=[bad_role_rec],
      ),
    ),
    Err(@wire.ProtocolError::InvalidEnumTag(offset=40 + 8, tag=99)),
  )
  // Adversarial huge upsert_count (1_000_000_000) in minimal packet rejected O(1) without OOM
  let empty_pkt = @wire.encode_a11y_update(
    @wire.A11yUpdateWire::new(
      seq=0,
      root_id=1,
      focused_id=0,
      active_modal_id=0,
      full_reset=true,
      focus_changed=false,
      modal_changed=false,
      removed_ids=[],
      upserts=[],
    ),
  ).unwrap()
  assert_eq(
    @wire.decode_a11y_update(patch_u32_le(empty_pkt, 32, 1000000000U)),
    Err(@wire.ProtocolError::TruncatedPayload(offset=40)),
  )
  // Declared total_bytes larger than actual records (internal trailing slack) rejected
  let slack_pkt = patch_u32_le(append_zero_bytes(empty_pkt, 8), 8, 48U)
  assert_eq(
    @wire.decode_a11y_update(slack_pkt),
    Err(@wire.ProtocolError::TrailingBytes(offset=40)),
  )
}

///|
test "A11yUpdate PRMA v1 identifier_u16 (+60) UTF-16 roundtrip, backward compat, and padding validation" {
  // 1. Empty identifier keeps exact v1 byte layout with +60 == 0.
  let base_rec : @wire.A11yNodeRecordWire = {
    node_id: 2,
    parent_id: 1,
    role_tag: @wire.A11Y_ROLE_BUTTON,
    state_flags: 0,
    action_mask: @wire.A11Y_ACTION_MASK_PRESS,
    selection_start: 0,
    selection_end: 0,
    row_count: 0,
    row_index: -1,
    col_count: 0,
    col_index: -1,
    tree_level: -1,
    bounds_x: 12.0,
    bounds_y: 24.0,
    bounds_width: 100.0,
    bounds_height: 36.0,
    children: [],
    name: "OK",
    value: "",
    identifier: "",
  }
  let empty_id_upd = @wire.A11yUpdateWire::new(
    seq=1,
    root_id=1,
    focused_id=0,
    active_modal_id=0,
    full_reset=true,
    focus_changed=false,
    modal_changed=false,
    removed_ids=[],
    upserts=[base_rec],
  )
  let empty_bytes = @wire.encode_a11y_update(empty_id_upd).unwrap()
  assert_eq(
    @wire.a11y_node_record_aligned_bytes(0, 2, 0),
    104,
  )
  assert_eq(empty_bytes.length(), 40 + 104)
  // Header offset 40 + 60 = 100 must be 0 for empty identifier.
  assert_eq(empty_bytes[100], b'\x00')
  assert_eq(empty_bytes[101], b'\x00')
  assert_eq(empty_bytes[102], b'\x00')
  assert_eq(empty_bytes[103], b'\x00')
  assert_eq(@wire.decode_a11y_update(empty_bytes), Ok(empty_id_upd))

  // 2. Non-empty UTF-16 identifier: ASCII + CJK + Emoji surrogate pair + embedded NUL.
  let id_str = "id-中文-🚀\u{0000}!" // UTF-16 length = 3 + 2 + 1 + 2 + 1 + 1 = 10 units = 20B
  assert_eq(id_str.length(), 10)
  let rec_with_id : @wire.A11yNodeRecordWire = {
    ..base_rec,
    name: "Save", // 4 u16 = 8B
    value: "V", // 1 u16 = 2B
    identifier: id_str, // 10 u16 = 20B -> raw = 96 + 0 + 8 + 2 + 20 = 126 -> aligned = 128 (2B zero pad at 166, 167)
  }
  assert_eq(
    @wire.a11y_node_record_aligned_bytes(0, 4, 1, identifier_utf16_len=10),
    128,
  )
  let id_upd = @wire.A11yUpdateWire::new(
    seq=2,
    root_id=1,
    focused_id=2,
    active_modal_id=0,
    full_reset=false,
    focus_changed=true,
    modal_changed=false,
    removed_ids=[],
    upserts=[rec_with_id],
  )
  let id_bytes = @wire.encode_a11y_update(id_upd).unwrap()
  assert_eq(id_bytes.length(), 40 + 128)
  // +60 word (offset 100) carries identifier_u16 = 10.
  assert_eq(id_bytes[100], b'\x0A')
  assert_eq(@wire.decode_a11y_update(id_bytes), Ok(id_upd))

  // 3. Corrupting trailing zero pad after identifier payload is rejected.
  assert_eq(
    @wire.decode_a11y_update(patch_byte(id_bytes, 40 + 126, b'\x01')),
    Err(@wire.ProtocolError::NonZeroPadding(offset=166)),
  )
  assert_eq(
    @wire.decode_a11y_update(patch_byte(id_bytes, 40 + 127, b'\xFF')),
    Err(@wire.ProtocolError::NonZeroPadding(offset=167)),
  )
  // 4. Truncating packet cuts into identifier payload -> TruncatedPayload.
  assert_eq(
    @wire.decode_a11y_update(id_bytes[0:40 + 120].to_owned()),
    Err(@wire.ProtocolError::TruncatedPayload(offset=160)),
  )
}

///|
test "HostEvent::MenuCommand (24) and DragLeave (27) roundtrip and negative rejection" {
  let cmds : Array[@wire.HostEvent] = [
    @wire.HostEvent::MenuCommand(
      command_id=1,
      source=@wire.MENU_COMMAND_SOURCE_MENU,
    ),
    @wire.HostEvent::MenuCommand(
      command_id=42,
      source=@wire.MENU_COMMAND_SOURCE_ACCELERATOR,
    ),
    @wire.HostEvent::MenuCommand(
      command_id=999,
      source=@wire.MENU_COMMAND_SOURCE_PROGRAMMATIC,
    ),
    @wire.HostEvent::DragLeave,
  ]
  for ev in cmds {
    let encoded = @wire.encode_host_event(ev).unwrap()
    assert_eq(encoded.length(), @wire.HOST_EVENT_BYTES)
    assert_eq(@wire.decode_host_event(encoded), Ok(ev))
  }
  // Negative MenuCommand encode checks
  assert_eq(
    @wire.encode_host_event(
      @wire.HostEvent::MenuCommand(
        command_id=0,
        source=@wire.MENU_COMMAND_SOURCE_MENU,
      ),
    ),
    Err(@wire.ProtocolError::InvalidValue(offset=16)),
  )
  assert_eq(
    @wire.encode_host_event(@wire.HostEvent::MenuCommand(command_id=1, source=0)),
    Err(@wire.ProtocolError::InvalidEnumTag(offset=20, tag=0)),
  )
  assert_eq(
    @wire.encode_host_event(@wire.HostEvent::MenuCommand(command_id=1, source=4)),
    Err(@wire.ProtocolError::InvalidEnumTag(offset=20, tag=4)),
  )
  // Decode-side validation on MenuCommand
  let valid_cmd = @wire.encode_host_event(
    @wire.HostEvent::MenuCommand(
      command_id=7,
      source=@wire.MENU_COMMAND_SOURCE_MENU,
    ),
  ).unwrap()
  assert_eq(
    @wire.decode_host_event(patch_u32_le(valid_cmd, 16, 0U)),
    Err(@wire.ProtocolError::InvalidValue(offset=16)),
  )
  assert_eq(
    @wire.decode_host_event(patch_u32_le(valid_cmd, 20, 9U)),
    Err(@wire.ProtocolError::InvalidEnumTag(offset=20, tag=9)),
  )
  assert_eq(
    @wire.decode_host_event(patch_u32_le(valid_cmd, 24, 1U)),
    Err(@wire.ProtocolError::NonZeroPadding(offset=24)),
  )
  assert_eq(
    @wire.decode_host_event(patch_u32_le(valid_cmd, 28, 1U)),
    Err(@wire.ProtocolError::NonZeroPadding(offset=28)),
  )
  assert_eq(
    @wire.decode_host_event(patch_u64_le(valid_cmd, 32, 1UL)),
    Err(@wire.ProtocolError::NonZeroPadding(offset=32)),
  )
  assert_eq(
    @wire.decode_host_event(patch_u64_le(valid_cmd, 40, 1UL)),
    Err(@wire.ProtocolError::NonZeroPadding(offset=40)),
  )
  assert_eq(
    @wire.decode_host_event(patch_u64_le(valid_cmd, 48, 1UL)),
    Err(@wire.ProtocolError::NonZeroPadding(offset=48)),
  )
  assert_eq(
    @wire.decode_host_event(valid_cmd[0:48].to_owned()),
    Err(@wire.ProtocolError::TruncatedPayload(offset=48)),
  )
  assert_eq(
    @wire.decode_host_event(append_zero_bytes(valid_cmd, 8)),
    Err(@wire.ProtocolError::TrailingBytes(offset=56)),
  )
  // Decode-side validation on DragLeave
  let leave_pkt = @wire.encode_host_event(@wire.HostEvent::DragLeave).unwrap()
  for off in [16, 20, 24, 28] {
    assert_eq(
      @wire.decode_host_event(patch_u32_le(leave_pkt, off, 1U)),
      Err(@wire.ProtocolError::NonZeroPadding(offset=off)),
    )
  }
  for off in [32, 40, 48] {
    assert_eq(
      @wire.decode_host_event(patch_u64_le(leave_pkt, off, 1UL)),
      Err(@wire.ProtocolError::NonZeroPadding(offset=off)),
    )
  }
  assert_eq(
    @wire.decode_host_event(patch_u32_le(leave_pkt, 12, 64U)),
    Err(@wire.ProtocolError::LengthMismatch(expected=56, actual=64)),
  )
}

///|
test "HostEvent drag tags 25, 26, 28 roundtrip with empty, Chinese paths, embedded NUL, and Emoji surrogate pairs" {
  let events : Array[@wire.HostEvent] = [
    // Empty drag payload (data_kind = 0)
    @wire.HostEvent::DragEnter(
      x=0.0,
      y=0.0,
      allowed_effects=@wire.DROP_EFFECT_NONE,
      data_kind=@wire.DRAG_DATA_NONE,
      modifiers=0,
      text="",
      paths=[],
    ),
    // Empty text payload (data_kind = TEXT)
    @wire.HostEvent::DragOver(
      x=12.5,
      y=34.25,
      allowed_effects=@wire.DROP_EFFECT_COPY | @wire.DROP_EFFECT_MOVE,
      data_kind=@wire.DRAG_DATA_TEXT,
      modifiers=@wire.MODIFIER_SHIFT,
      text="",
      paths=[],
    ),
    // Empty path list (data_kind = FILES)
    @wire.HostEvent::DragOver(
      x=50.0,
      y=60.0,
      allowed_effects=@wire.DROP_EFFECT_COPY,
      data_kind=@wire.DRAG_DATA_FILES,
      modifiers=0,
      text="",
      paths=[],
    ),
    // Text with odd UTF-16 length (1 unit -> 2B 4B-pad + 4B 8B-tail-pad)
    @wire.HostEvent::DragEnter(
      x=100.0,
      y=200.0,
      allowed_effects=@wire.DROP_EFFECT_MOVE,
      data_kind=@wire.DRAG_DATA_TEXT,
      modifiers=@wire.MODIFIER_META,
      text="中",
      paths=[],
    ),
    // Text with Emoji surrogate pairs + embedded NUL
    @wire.HostEvent::DragDrop(
      x=240.5,
      y=410.75,
      allowed_effects=@wire.DROP_EFFECT_VALID_MASK,
      data_kind=@wire.DRAG_DATA_TEXT,
      modifiers=@wire.MODIFIER_CTRL | @wire.MODIFIER_ALT,
      text="你好🚀Prism\u0000😀!",
      paths=[],
    ),
    // Multiple Chinese + Emoji file paths with mixed odd/even UTF-16 lengths
    @wire.HostEvent::DragDrop(
      x=180.0,
      y=460.0,
      allowed_effects=@wire.DROP_EFFECT_COPY,
      data_kind=@wire.DRAG_DATA_FILES,
      modifiers=0,
      text="",
      paths=[
        "/tmp/测试目录/报告_😀.txt",
        "C:\\Users\\测试\\a",
        "",
        "/data/emoji_🚀_文件.md",
      ],
    ),
    // Combined text + files
    @wire.HostEvent::DragOver(
      x=88.0,
      y=420.0,
      allowed_effects=@wire.DROP_EFFECT_COPY | @wire.DROP_EFFECT_LINK,
      data_kind=@wire.DRAG_DATA_TEXT | @wire.DRAG_DATA_FILES,
      modifiers=@wire.MODIFIERS_VALID_MASK,
      text="A😀",
      paths=["/tmp/测试/文件1.txt"],
    ),
  ]
  for ev in events {
    let encoded = @wire.encode_host_event(ev).unwrap()
    assert_eq(encoded.length() % @wire.WIRE_ALIGNMENT, 0)
    assert_eq(@wire.decode_host_event(encoded), Ok(ev))
  }
  // Exact byte-length helper check
  assert_eq(@wire.host_event_drag_aligned_bytes(0, []), 64)
  assert_eq(@wire.host_event_drag_aligned_bytes(1, []), 72) // 64 + 4 + 4 tail pad
  assert_eq(@wire.host_event_drag_aligned_bytes(2, []), 72) // 64 + 4 + 4 tail pad
  assert_eq(@wire.host_event_drag_aligned_bytes(3, []), 72) // 64 + 8
  assert_eq(@wire.host_event_drag_aligned_bytes(1, [1]), 80) // 64 + 4 + (4 + 4) = 76 -> 80
}

///|
test "HostEvent drag tags 25, 26, 28 reject invalid flags, non-finite coords, non-zero pad, and truncation" {
  // Encode-side rejections
  assert_eq(
    @wire.encode_host_event(
      @wire.HostEvent::DragEnter(
        x=0.0 / 0.0,
        y=10.0,
        allowed_effects=@wire.DROP_EFFECT_COPY,
        data_kind=@wire.DRAG_DATA_TEXT,
        modifiers=0,
        text="ok",
        paths=[],
      ),
    ),
    Err(@wire.ProtocolError::NonFiniteFloat(offset=32)),
  )
  assert_eq(
    @wire.encode_host_event(
      @wire.HostEvent::DragOver(
        x=10.0,
        y=1.0 / 0.0,
        allowed_effects=@wire.DROP_EFFECT_COPY,
        data_kind=@wire.DRAG_DATA_TEXT,
        modifiers=0,
        text="ok",
        paths=[],
      ),
    ),
    Err(@wire.ProtocolError::NonFiniteFloat(offset=40)),
  )
  assert_eq(
    @wire.encode_host_event(
      @wire.HostEvent::DragDrop(
        x=1.0,
        y=2.0,
        allowed_effects=8,
        data_kind=@wire.DRAG_DATA_TEXT,
        modifiers=0,
        text="",
        paths=[],
      ),
    ),
    Err(@wire.ProtocolError::InvalidFlags(offset=16, flags=8)),
  )
  assert_eq(
    @wire.encode_host_event(
      @wire.HostEvent::DragDrop(
        x=1.0,
        y=2.0,
        allowed_effects=1,
        data_kind=4,
        modifiers=0,
        text="",
        paths=[],
      ),
    ),
    Err(@wire.ProtocolError::InvalidFlags(offset=20, flags=4)),
  )
  assert_eq(
    @wire.encode_host_event(
      @wire.HostEvent::DragDrop(
        x=1.0,
        y=2.0,
        allowed_effects=1,
        data_kind=@wire.DRAG_DATA_FILES,
        modifiers=0,
        text="unexpected",
        paths=[],
      ),
    ),
    Err(@wire.ProtocolError::InvalidValue(offset=56)),
  )
  assert_eq(
    @wire.encode_host_event(
      @wire.HostEvent::DragDrop(
        x=1.0,
        y=2.0,
        allowed_effects=1,
        data_kind=@wire.DRAG_DATA_TEXT,
        modifiers=0,
        text="ok",
        paths=["/tmp/unexpected"],
      ),
    ),
    Err(@wire.ProtocolError::InvalidValue(offset=60)),
  )

  // Decode-side rejections on valid packet:
  // text = "中" (1 u16 -> 64..65 data, 66..67 4B pad), paths = ["a"] (len=1 at 68..71, data at 72..73, 4B pad at 74..75, 8B tail pad at 76..79) -> total = 80B
  let valid = @wire.encode_host_event(
    @wire.HostEvent::DragDrop(
      x=10.0,
      y=20.0,
      allowed_effects=@wire.DROP_EFFECT_COPY,
      data_kind=@wire.DRAG_DATA_TEXT | @wire.DRAG_DATA_FILES,
      modifiers=@wire.MODIFIER_SHIFT,
      text="中",
      paths=["a"],
    ),
  ).unwrap()
  assert_eq(valid.length(), 80)
  // Non-zero header reserved slots (24, 48)
  assert_eq(
    @wire.decode_host_event(patch_u32_le(valid, 24, 1U)),
    Err(@wire.ProtocolError::NonZeroPadding(offset=24)),
  )
  assert_eq(
    @wire.decode_host_event(patch_u64_le(valid, 48, 1UL)),
    Err(@wire.ProtocolError::NonZeroPadding(offset=48)),
  )
  // Non-finite x / y in wire bytes
  assert_eq(
    @wire.decode_host_event(patch_u64_le(valid, 32, 0x7FF8000000000000UL)),
    Err(@wire.ProtocolError::NonFiniteFloat(offset=32)),
  )
  assert_eq(
    @wire.decode_host_event(patch_u64_le(valid, 40, 0xFFF0000000000000UL)),
    Err(@wire.ProtocolError::NonFiniteFloat(offset=40)),
  )
  // Non-zero 4B padding after text (offset 66, 67)
  assert_eq(
    @wire.decode_host_event(patch_byte(valid, 66, b'\x01')),
    Err(@wire.ProtocolError::NonZeroPadding(offset=66)),
  )
  assert_eq(
    @wire.decode_host_event(patch_byte(valid, 67, b'\x01')),
    Err(@wire.ProtocolError::NonZeroPadding(offset=67)),
  )
  // Non-zero 4B padding after path (offset 74, 75)
  assert_eq(
    @wire.decode_host_event(patch_byte(valid, 74, b'\x01')),
    Err(@wire.ProtocolError::NonZeroPadding(offset=74)),
  )
  assert_eq(
    @wire.decode_host_event(patch_byte(valid, 75, b'\x01')),
    Err(@wire.ProtocolError::NonZeroPadding(offset=75)),
  )
  // Non-zero 8B tail padding (offset 76..79)
  for p = 76; p < 80; p = p + 1 {
    assert_eq(
      @wire.decode_host_event(patch_byte(valid, p, b'\x01')),
      Err(@wire.ProtocolError::NonZeroPadding(offset=p)),
    )
  }
  // Truncated / trailing / unaligned declared_len / huge path_count without OOM
  assert_eq(
    @wire.decode_host_event(valid[0:72].to_owned()),
    Err(@wire.ProtocolError::TruncatedPayload(offset=72)),
  )
  assert_eq(
    @wire.decode_host_event(append_zero_bytes(valid, 8)),
    Err(@wire.ProtocolError::TrailingBytes(offset=80)),
  )
  assert_eq(
    @wire.decode_host_event(patch_u32_le(valid, 12, 76U)),
    Err(@wire.ProtocolError::UnalignedLength(76)),
  )
  assert_eq(
    @wire.decode_host_event(patch_u32_le(valid, 60, 4000U)),
    Err(@wire.ProtocolError::TruncatedPayload(offset=80)),
  )
  assert_eq(
    @wire.decode_host_event(patch_u32_le(valid, 56, 0xFFFFFFFFU)),
    Err(@wire.ProtocolError::NegativeCount(offset=56, value=-1)),
  )
  assert_eq(
    @wire.decode_host_event(patch_u32_le(valid, 60, 0xFFFFFFFFU)),
    Err(@wire.ProtocolError::NegativeCount(offset=60, value=-1)),
  )
  assert_eq(
    @wire.decode_host_event(patch_u32_le(valid, 68, 0xFFFFFFFFU)),
    Err(@wire.ProtocolError::NegativeCount(offset=68, value=-1)),
  )
  // Internal slack: declared_len inflated by 8 zero bytes past actual drag payload rejected
  let drag_slack = patch_u32_le(append_zero_bytes(valid, 8), 12, 88U)
  assert_eq(
    @wire.decode_host_event(drag_slack),
    Err(@wire.ProtocolError::LengthMismatch(expected=80, actual=88)),
  )
}

///|
test "MenuUpdateWire (PRMM v1) roundtrip across empty reset, odd/even IDs, all 4 kinds, shortcuts, and UTF-16 alignment" {
  // 1. Minimal empty reset packet (32 bytes exact)
  let empty_upd = @wire.MenuUpdateWire::new(
    seq=0,
    full_reset=true,
    modal_active=false,
    root_ids=[],
    removed_ids=[],
    upserts=[],
  )
  let empty_bytes = @wire.encode_menu_update(empty_upd).unwrap()
  assert_eq(empty_bytes.length(), @wire.MENU_UPDATE_HEADER_BYTES)
  let decoded_empty = @wire.decode_menu_update(empty_bytes).unwrap()
  assert_eq(decoded_empty, empty_upd)
  assert_true(decoded_empty.is_full_reset())
  assert_false(decoded_empty.is_modal_active())

  // 2. Helper arithmetic checks
  assert_eq(@wire.menu_update_upserts_offset(0, 0), 32)
  assert_eq(@wire.menu_update_upserts_offset(1, 0), 40) // odd -> +4B pad
  assert_eq(@wire.menu_update_upserts_offset(2, 1), 48) // 3 ids -> +4B pad
  assert_eq(@wire.menu_update_upserts_offset(2, 2), 48) // 4 ids -> 0B pad
  assert_eq(@wire.menu_node_record_aligned_bytes(0, 0, 0), 48)
  assert_eq(@wire.menu_node_record_aligned_bytes(0, 1, 0), 56)
  assert_eq(@wire.menu_node_record_aligned_bytes(1, 1, 1), 56) // 48+4+2+2=56

  // 3. Full multi-level update with odd root_count + remove_count, all 4 kinds, shortcuts, Chinese + Emoji + NUL
  let rec_root : @wire.MenuNodeRecordWire = {
    item_id: 1,
    parent_id: 0,
    kind: @wire.MENU_ITEM_KIND_SUBMENU,
    command_id: 0,
    state_flags: @wire.MENU_STATE_ENABLED | @wire.MENU_STATE_EFFECTIVE_ENABLED,
    shortcut_key_code_tag: @wire.MENU_SHORTCUT_KEY_NONE,
    shortcut_key_arg: 0,
    shortcut_modifiers: 0,
    children: [2, 3, 4],
    title: "文件",
    shortcut_text: "",
  }
  let rec_action : @wire.MenuNodeRecordWire = {
    item_id: 2,
    parent_id: 1,
    kind: @wire.MENU_ITEM_KIND_ACTION,
    command_id: 101,
    state_flags: @wire.MENU_STATE_ENABLED |
    @wire.MENU_STATE_DISABLE_IN_MODAL |
    @wire.MENU_STATE_EFFECTIVE_ENABLED,
    shortcut_key_code_tag: @wire.KEY_CODE_CHAR,
    shortcut_key_arg: 's'.to_int(),
    shortcut_modifiers: @wire.MODIFIER_META,
    children: [],
    title: "保存工作区🚀",
    shortcut_text: "Cmd+S",
  }
  let rec_sep : @wire.MenuNodeRecordWire = {
    item_id: 3,
    parent_id: 1,
    kind: @wire.MENU_ITEM_KIND_SEPARATOR,
    command_id: 0,
    state_flags: 0,
    shortcut_key_code_tag: @wire.MENU_SHORTCUT_KEY_NONE,
    shortcut_key_arg: 0,
    shortcut_modifiers: 0,
    children: [],
    title: "",
    shortcut_text: "",
  }
  let rec_check : @wire.MenuNodeRecordWire = {
    item_id: 4,
    parent_id: 1,
    kind: @wire.MENU_ITEM_KIND_CHECKBOX,
    command_id: 102,
    state_flags: @wire.MENU_STATE_ENABLED |
    @wire.MENU_STATE_CHECKED |
    @wire.MENU_STATE_EFFECTIVE_ENABLED,
    shortcut_key_code_tag: @wire.KEY_CODE_F,
    shortcut_key_arg: 12,
    shortcut_modifiers: @wire.MODIFIER_CTRL | @wire.MODIFIER_SHIFT,
    children: [],
    title: "自动保存\u0000😀",
    shortcut_text: "Ctrl+Shift+F12",
  }
  let upd = @wire.MenuUpdateWire::new(
    seq=5,
    full_reset=false,
    modal_active=true,
    root_ids=[1],
    removed_ids=[90, 91], // total_ids = 3 (odd -> 4B zero pad)
    upserts=[rec_root, rec_action, rec_sep, rec_check],
  )
  let bytes = @wire.encode_menu_update(upd).unwrap()
  assert_eq(bytes.length() % @wire.WIRE_ALIGNMENT, 0)
  let decoded = @wire.decode_menu_update(bytes).unwrap()
  assert_eq(decoded, upd)
  assert_false(decoded.is_full_reset())
  assert_true(decoded.is_modal_active())
  assert_false(decoded.upserts[0].has_shortcut())
  assert_true(decoded.upserts[1].has_shortcut())
  assert_true(decoded.upserts[1].is_enabled())
  assert_true(decoded.upserts[1].is_disable_in_modal())
  assert_true(decoded.upserts[1].is_effective_enabled())
  assert_true(decoded.upserts[3].is_checked())
}

///|
test "MenuUpdateWire rejects truncation, bad header, invalid kinds/flags/shortcuts, duplicates, and non-zero padding" {
  let valid_rec : @wire.MenuNodeRecordWire = {
    item_id: 10,
    parent_id: 0,
    kind: @wire.MENU_ITEM_KIND_ACTION,
    command_id: 201,
    state_flags: @wire.MENU_STATE_ENABLED | @wire.MENU_STATE_EFFECTIVE_ENABLED,
    shortcut_key_code_tag: @wire.MENU_SHORTCUT_KEY_NONE,
    shortcut_key_arg: 0,
    shortcut_modifiers: 0,
    children: [],
    title: "中", // 1 u16 -> 6B zero pad at record end
    shortcut_text: "",
  }
  let valid_upd = @wire.MenuUpdateWire::new(
    seq=1,
    full_reset=true,
    modal_active=false,
    root_ids=[10], // odd total_ids = 1 -> 4B zero pad at offset 36
    removed_ids=[],
    upserts=[valid_rec],
  )
  let valid_bytes = @wire.encode_menu_update(valid_upd).unwrap()
  assert_eq(valid_bytes.length(), 40 + 56)

  // Header & framing rejections
  assert_eq(
    @wire.decode_menu_update(valid_bytes[0:24].to_owned()),
    Err(@wire.ProtocolError::TruncatedHeader),
  )
  assert_eq(
    @wire.decode_menu_update(patch_u32_le(valid_bytes, 0, 0x11223344U)),
    Err(@wire.ProtocolError::InvalidMagic(0x11223344U)),
  )
  assert_eq(
    @wire.decode_menu_update(patch_u32_le(valid_bytes, 4, 2U)),
    Err(@wire.ProtocolError::UnsupportedVersion(2)),
  )
  assert_eq(
    @wire.decode_menu_update(valid_bytes[0:92].to_owned()),
    Err(@wire.ProtocolError::UnalignedLength(92)),
  )
  assert_eq(
    @wire.decode_menu_update(valid_bytes[0:88].to_owned()),
    Err(@wire.ProtocolError::TruncatedPayload(offset=88)),
  )
  assert_eq(
    @wire.decode_menu_update(append_zero_bytes(valid_bytes, 8)),
    Err(@wire.ProtocolError::TrailingBytes(offset=96)),
  )
  assert_eq(
    @wire.decode_menu_update(patch_u32_le(valid_bytes, 8, 92U)),
    Err(@wire.ProtocolError::UnalignedLength(92)),
  )
  assert_eq(
    @wire.decode_menu_update(patch_u32_le(valid_bytes, 12, 0xFFFFFFFFU)),
    Err(@wire.ProtocolError::NegativeCount(offset=12, value=-1)),
  )
  assert_eq(
    @wire.decode_menu_update(patch_u32_le(valid_bytes, 16, 4U)),
    Err(@wire.ProtocolError::InvalidFlags(offset=16, flags=4)),
  )
  // Non-zero 4B pad after odd root_ids (offset 36)
  assert_eq(
    @wire.decode_menu_update(patch_u32_le(valid_bytes, 36, 1U)),
    Err(@wire.ProtocolError::NonZeroPadding(offset=36)),
  )
  // Non-zero reserved field at record +44 (offset 40 + 44 = 84)
  assert_eq(
    @wire.decode_menu_update(patch_u32_le(valid_bytes, 84, 1U)),
    Err(@wire.ProtocolError::NonZeroPadding(offset=84)),
  )
  // Non-zero trailing record pad bytes (40 + 48 + 2 = 90..95)
  for p = 90; p < 96; p = p + 1 {
    assert_eq(
      @wire.decode_menu_update(patch_byte(valid_bytes, p, b'\x01')),
      Err(@wire.ProtocolError::NonZeroPadding(offset=p)),
    )
  }
  // Huge upsert_count rejected O(1) without OOM
  assert_eq(
    @wire.decode_menu_update(patch_u32_le(valid_bytes, 28, 1000000000U)),
    Err(@wire.ProtocolError::TruncatedPayload(offset=96)),
  )

  // N-01 shortcut sentinel checks: MENU_SHORTCUT_KEY_NONE (-1) must have arg=0, mods=0, shortcut_text=""
  assert_eq(
    @wire.encode_menu_update(
      @wire.MenuUpdateWire::new(
        seq=1,
        full_reset=false,
        modal_active=false,
        root_ids=[],
        removed_ids=[],
        upserts=[{ ..valid_rec, shortcut_key_arg: 65 }],
      ),
    ),
    Err(@wire.ProtocolError::InvalidValue(offset=32 + 24)),
  )
  assert_eq(
    @wire.encode_menu_update(
      @wire.MenuUpdateWire::new(
        seq=1,
        full_reset=false,
        modal_active=false,
        root_ids=[],
        removed_ids=[],
        upserts=[{ ..valid_rec, shortcut_modifiers: @wire.MODIFIER_CTRL }],
      ),
    ),
    Err(
      @wire.ProtocolError::InvalidFlags(
        offset=32 + 28,
        flags=@wire.MODIFIER_CTRL,
      ),
    ),
  )
  assert_eq(
    @wire.encode_menu_update(
      @wire.MenuUpdateWire::new(
        seq=1,
        full_reset=false,
        modal_active=false,
        root_ids=[],
        removed_ids=[],
        upserts=[{ ..valid_rec, shortcut_text: "Ctrl+A" }],
      ),
    ),
    Err(@wire.ProtocolError::InvalidValue(offset=32 + 40)),
  )
  // Invalid shortcut key tag (-2) and surrogate char key_arg
  assert_eq(
    @wire.encode_menu_update(
      @wire.MenuUpdateWire::new(
        seq=1,
        full_reset=false,
        modal_active=false,
        root_ids=[],
        removed_ids=[],
        upserts=[{ ..valid_rec, shortcut_key_code_tag: -2 }],
      ),
    ),
    Err(@wire.ProtocolError::InvalidEnumTag(offset=32 + 20, tag=-2)),
  )
  assert_eq(
    @wire.encode_menu_update(
      @wire.MenuUpdateWire::new(
        seq=1,
        full_reset=false,
        modal_active=false,
        root_ids=[],
        removed_ids=[],
        upserts=[
          {
            ..valid_rec,
            shortcut_key_code_tag: @wire.KEY_CODE_CHAR,
            shortcut_key_arg: 0xD800,
          },
        ],
      ),
    ),
    Err(@wire.ProtocolError::InvalidValue(offset=32 + 24)),
  )

  // Semantic & uniqueness rejections (duplicate item_id, duplicate command_id, removed/upsert overlap, bad kind/flags)
  assert_eq(
    @wire.encode_menu_update(
      @wire.MenuUpdateWire::new(
        seq=1,
        full_reset=false,
        modal_active=false,
        root_ids=[10, 10],
        removed_ids=[],
        upserts=[],
      ),
    ),
    Err(@wire.ProtocolError::InvalidValue(offset=36)),
  )
  assert_eq(
    @wire.encode_menu_update(
      @wire.MenuUpdateWire::new(
        seq=1,
        full_reset=false,
        modal_active=false,
        root_ids=[10],
        removed_ids=[10],
        upserts=[],
      ),
    ),
    Err(@wire.ProtocolError::InvalidValue(offset=36)),
  )
  assert_eq(
    @wire.encode_menu_update(
      @wire.MenuUpdateWire::new(
        seq=1,
        full_reset=false,
        modal_active=false,
        root_ids=[],
        removed_ids=[10],
        upserts=[valid_rec],
      ),
    ),
    Err(@wire.ProtocolError::InvalidValue(offset=40)),
  )
  assert_eq(
    @wire.encode_menu_update(
      @wire.MenuUpdateWire::new(
        seq=1,
        full_reset=false,
        modal_active=false,
        root_ids=[],
        removed_ids=[],
        upserts=[valid_rec, { ..valid_rec, command_id: 202 }],
      ),
    ),
    Err(@wire.ProtocolError::InvalidValue(offset=32 + 56)),
  )
  assert_eq(
    @wire.encode_menu_update(
      @wire.MenuUpdateWire::new(
        seq=1,
        full_reset=false,
        modal_active=false,
        root_ids=[],
        removed_ids=[],
        upserts=[valid_rec, { ..valid_rec, item_id: 11 }],
      ),
    ),
    Err(@wire.ProtocolError::InvalidValue(offset=32 + 56 + 12)),
  )
  // EFFECTIVE_ENABLED without ENABLED rejected
  assert_eq(
    @wire.encode_menu_update(
      @wire.MenuUpdateWire::new(
        seq=1,
        full_reset=false,
        modal_active=false,
        root_ids=[],
        removed_ids=[],
        upserts=[
          { ..valid_rec, state_flags: @wire.MENU_STATE_EFFECTIVE_ENABLED },
        ],
      ),
    ),
    Err(
      @wire.ProtocolError::InvalidFlags(
        offset=32 + 16,
        flags=@wire.MENU_STATE_EFFECTIVE_ENABLED,
      ),
    ),
  )
  // Action with checked flag rejected
  assert_eq(
    @wire.encode_menu_update(
      @wire.MenuUpdateWire::new(
        seq=1,
        full_reset=false,
        modal_active=false,
        root_ids=[],
        removed_ids=[],
        upserts=[
          {
            ..valid_rec,
            state_flags: @wire.MENU_STATE_ENABLED |
            @wire.MENU_STATE_CHECKED |
            @wire.MENU_STATE_EFFECTIVE_ENABLED,
          },
        ],
      ),
    ),
    Err(
      @wire.ProtocolError::InvalidFlags(
        offset=32 + 16,
        flags=@wire.MENU_STATE_ENABLED |
        @wire.MENU_STATE_CHECKED |
        @wire.MENU_STATE_EFFECTIVE_ENABLED,
      ),
    ),
  )
  // Separator with command_id != 0 rejected
  assert_eq(
    @wire.encode_menu_update(
      @wire.MenuUpdateWire::new(
        seq=1,
        full_reset=false,
        modal_active=false,
        root_ids=[],
        removed_ids=[],
        upserts=[
          {
            ..valid_rec,
            kind: @wire.MENU_ITEM_KIND_SEPARATOR,
            state_flags: 0,
            command_id: 5,
          },
        ],
      ),
    ),
    Err(@wire.ProtocolError::InvalidValue(offset=32 + 12)),
  )
  // Decode-side internal slack on empty MenuUpdate (declared total_bytes=40 vs 32) rejected
  let empty_menu_pkt = @wire.encode_menu_update(
    @wire.MenuUpdateWire::new(
      seq=0,
      full_reset=true,
      modal_active=false,
      root_ids=[],
      removed_ids=[],
      upserts=[],
    ),
  ).unwrap()
  let menu_slack = patch_u32_le(append_zero_bytes(empty_menu_pkt, 8), 8, 40U)
  assert_eq(
    @wire.decode_menu_update(menu_slack),
    Err(@wire.ProtocolError::TrailingBytes(offset=32)),
  )
  // Decode-side duplicate root_ids rejected
  let two_roots_pkt = @wire.encode_menu_update(
    @wire.MenuUpdateWire::new(
      seq=1,
      full_reset=false,
      modal_active=false,
      root_ids=[10, 11],
      removed_ids=[],
      upserts=[],
    ),
  ).unwrap()
  assert_eq(
    @wire.decode_menu_update(patch_u32_le(two_roots_pkt, 36, 10U)),
    Err(@wire.ProtocolError::InvalidValue(offset=36)),
  )
}

///|
test "image update wire roundtrip covers rgba8 padded stride, encoded bytes, utf16 paths, and full reset" {
  let rgba_tight = Bytes::from_array([
    b'\xEC', b'\x24', b'\xA4', b'\xFF', b'\x10', b'\x20', b'\x30', b'\x80',
  ])
  let rgba_padded = Bytes::from_array([
    // Row 0: 2 pixels (8B) + 4B padding = stride 12
    b'\xFF', b'\x00', b'\x00', b'\xFF', b'\x00', b'\xFF', b'\x00', b'\xFF', b'\xAA',
    b'\xBB', b'\xCC', b'\xDD',
    // Row 1: 2 pixels (8B) (exact min required = 1*12 + 8 = 20B, tests non-8B-aligned payload)
    b'\x00', b'\x00', b'\xFF', b'\xFF', b'\x11', b'\x22', b'\x33', b'\x44',
  ])
  let png_bytes = Bytes::from_array([
    b'\x89', b'\x50', b'\x4E', b'\x47', b'\x0D', b'\x0A', b'\x1A', b'\x0A', b'\x01',
    b'\x02', b'\x03',
  ])
  let path_str = "/assets/图标-🎨.png"
  let update = @wire.ImageUpdateWire::new(
    seq=7,
    full_reset=false,
    removed_ids=[3, 9, 42],
    upserts=[
      {
        image_id: 1001,
        source: @wire.ImageSourceWire::Rgba8(
          width=2,
          height=1,
          stride=8,
          bytes=rgba_tight,
        ),
      },
      {
        image_id: 1002,
        source: @wire.ImageSourceWire::Rgba8(
          width=2,
          height=2,
          stride=12,
          bytes=rgba_padded,
        ),
      },
      {
        image_id: 1003,
        source: @wire.ImageSourceWire::EncodedBytes(bytes=png_bytes),
      },
      {
        image_id: 1004,
        source: @wire.ImageSourceWire::FilePath(path=path_str),
      },
    ],
  )
  assert_false(update.is_full_reset())
  assert_false(update.is_empty())
  let encoded = @wire.encode_image_update(update).unwrap()
  assert_eq(encoded.length() % @wire.WIRE_ALIGNMENT, 0)
  let expected_len = @wire.image_update_upserts_offset(3) +
    @wire.image_upsert_record_aligned_bytes(rgba_tight.length()) +
    @wire.image_upsert_record_aligned_bytes(rgba_padded.length()) +
    @wire.image_upsert_record_aligned_bytes(png_bytes.length()) +
    @wire.image_upsert_record_aligned_bytes(path_str.length() * 2)
  assert_eq(encoded.length(), expected_len)
  assert_eq(@wire.decode_image_update(encoded), Ok(update))

  // Full reset teardown packet with even remove_count and zero upserts
  let reset_update = @wire.ImageUpdateWire::new(
    seq=8,
    full_reset=true,
    removed_ids=[1001, 1002],
    upserts=[],
  )
  assert_true(reset_update.is_full_reset())
  assert_false(reset_update.is_empty())
  let reset_wire = @wire.encode_image_update(reset_update).unwrap()
  assert_eq(reset_wire.length(), @wire.IMAGE_UPDATE_HEADER_BYTES + 8)
  assert_eq(@wire.decode_image_update(reset_wire), Ok(reset_update))

  // Empty packet
  let empty_update = @wire.ImageUpdateWire::new(
    seq=0,
    full_reset=false,
    removed_ids=[],
    upserts=[],
  )
  assert_true(empty_update.is_empty())
  let empty_wire = @wire.encode_image_update(empty_update).unwrap()
  assert_eq(empty_wire.length(), @wire.IMAGE_UPDATE_HEADER_BYTES)
  assert_eq(@wire.decode_image_update(empty_wire), Ok(empty_update))
}

///|
test "image update wire strictly rejects malformed headers, alignment, padding, tags, dimensions, and paths" {
  let valid_rgba = Bytes::from_array([b'\xFF', b'\x00', b'\x00', b'\xFF'])
  let valid_png = Bytes::from_array([
    b'\x89', b'\x50', b'\x4E', b'\x47', b'\x0D', b'\x0A', b'\x1A', b'\x0A', b'\x01',
  ])
  let base_update = @wire.ImageUpdateWire::new(
    seq=1,
    full_reset=false,
    removed_ids=[5],
    upserts=[
      {
        image_id: 10,
        source: @wire.ImageSourceWire::Rgba8(
          width=1,
          height=1,
          stride=4,
          bytes=valid_rgba,
        ),
      },
      {
        image_id: 11,
        source: @wire.ImageSourceWire::EncodedBytes(bytes=valid_png),
      },
      {
        image_id: 12,
        source: @wire.ImageSourceWire::FilePath(path="a.png"),
      },
    ],
  )
  let wire = @wire.encode_image_update(base_update).unwrap()
  assert_eq(@wire.decode_image_update(wire), Ok(base_update))

  // Header & framing rejections
  assert_eq(
    @wire.decode_image_update(wire[0:24].to_owned()),
    Err(@wire.ProtocolError::TruncatedHeader),
  )
  assert_eq(
    @wire.decode_image_update(patch_u32_le(wire, 0, @wire.MENU_UPDATE_MAGIC)),
    Err(@wire.ProtocolError::InvalidMagic(@wire.MENU_UPDATE_MAGIC)),
  )
  assert_eq(
    @wire.decode_image_update(patch_u32_le(wire, 4, 2U)),
    Err(@wire.ProtocolError::UnsupportedVersion(2)),
  )
  assert_eq(
    @wire.decode_image_update(append_zero_bytes(wire, 4)),
    Err(@wire.ProtocolError::UnalignedLength(wire.length() + 4)),
  )
  assert_eq(
    @wire.decode_image_update(patch_u32_le(wire, 8, 24U)),
    Err(
      @wire.ProtocolError::LengthMismatch(
        expected=@wire.IMAGE_UPDATE_HEADER_BYTES,
        actual=24,
      ),
    ),
  )
  assert_eq(
    @wire.decode_image_update(patch_u32_le(wire, 8, 36U)),
    Err(@wire.ProtocolError::UnalignedLength(36)),
  )
  assert_eq(
    @wire.decode_image_update(wire[0:wire.length() - 8].to_owned()),
    Err(@wire.ProtocolError::TruncatedPayload(offset=wire.length() - 8)),
  )
  assert_eq(
    @wire.decode_image_update(append_zero_bytes(wire, 8)),
    Err(@wire.ProtocolError::TrailingBytes(offset=wire.length())),
  )
  // Negative seq / invalid flags / negative counts / non-zero header reserved
  assert_eq(
    @wire.decode_image_update(patch_u32_le(wire, 12, 0xFFFFFFFFU)),
    Err(@wire.ProtocolError::NegativeCount(offset=12, value=-1)),
  )
  assert_eq(
    @wire.decode_image_update(patch_u32_le(wire, 16, 2U)),
    Err(@wire.ProtocolError::InvalidFlags(offset=16, flags=2)),
  )
  assert_eq(
    @wire.decode_image_update(patch_u32_le(wire, 20, 0xFFFFFFFFU)),
    Err(@wire.ProtocolError::NegativeCount(offset=20, value=-1)),
  )
  assert_eq(
    @wire.decode_image_update(patch_u32_le(wire, 24, 0xFFFFFFFFU)),
    Err(@wire.ProtocolError::NegativeCount(offset=24, value=-1)),
  )
  assert_eq(
    @wire.decode_image_update(patch_u32_le(wire, 28, 1U)),
    Err(@wire.ProtocolError::NonZeroPadding(offset=28)),
  )
  // Non-zero padding after odd remove_count (offset 36)
  assert_eq(
    @wire.decode_image_update(patch_u32_le(wire, 36, 1U)),
    Err(@wire.ProtocolError::NonZeroPadding(offset=36)),
  )
  // First upsert record starts at offset 40: bad source_kind, reserved0/1, trailing pad
  assert_eq(
    @wire.decode_image_update(patch_u32_le(wire, 40 + 4, 3U)),
    Err(@wire.ProtocolError::InvalidEnumTag(offset=44, tag=3)),
  )
  assert_eq(
    @wire.decode_image_update(patch_u32_le(wire, 40 + 24, 1U)),
    Err(@wire.ProtocolError::NonZeroPadding(offset=64)),
  )
  assert_eq(
    @wire.decode_image_update(patch_u32_le(wire, 40 + 28, 1U)),
    Err(@wire.ProtocolError::NonZeroPadding(offset=68)),
  )
  // Record 0 has 4B payload at 72..75 and 4B zero pad at 76..79
  assert_eq(
    @wire.decode_image_update(patch_byte(wire, 76, b'\x01')),
    Err(@wire.ProtocolError::NonZeroPadding(offset=76)),
  )
  // Record 1 (EncodedBytes) starts at offset 80: non-zero width rejected
  assert_eq(
    @wire.decode_image_update(patch_u32_le(wire, 80 + 8, 1U)),
    Err(@wire.ProtocolError::InvalidValue(offset=88)),
  )
  // Record 2 (FilePath) starts at offset 80 + align8(32 + 9) = 128: odd payload_len rejected
  assert_eq(
    @wire.decode_image_update(patch_u32_le(wire, 128 + 20, 3U)),
    Err(@wire.ProtocolError::InvalidValue(offset=148)),
  )
  // Record 2 (FilePath): embedded NUL UTF-16 code unit at payload offset 128 + 32 + 2 = 162 rejected
  let nul_path_wire = patch_byte(patch_byte(wire, 162, b'\x00'), 163, b'\x00')
  assert_eq(
    @wire.decode_image_update(nul_path_wire),
    Err(@wire.ProtocolError::InvalidValue(offset=162)),
  )
  // Internal slack bytes (empty packet claiming total_bytes = 40) rejected
  let empty_pkt = @wire.encode_image_update(
    @wire.ImageUpdateWire::new(
      seq=0,
      full_reset=true,
      removed_ids=[],
      upserts=[],
    ),
  ).unwrap()
  let slack_pkt = patch_u32_le(append_zero_bytes(empty_pkt, 8), 8, 40U)
  assert_eq(
    @wire.decode_image_update(slack_pkt),
    Err(@wire.ProtocolError::TrailingBytes(offset=32)),
  )

  // Encode-side rejections: non-positive IDs, duplicates, overlap, invalid dims/stride/len/path
  assert_eq(
    @wire.encode_image_update(
      @wire.ImageUpdateWire::new(
        seq=0,
        full_reset=false,
        removed_ids=[0],
        upserts=[],
      ),
    ),
    Err(@wire.ProtocolError::InvalidValue(offset=32)),
  )
  assert_eq(
    @wire.encode_image_update(
      @wire.ImageUpdateWire::new(
        seq=0,
        full_reset=false,
        removed_ids=[5, 5],
        upserts=[],
      ),
    ),
    Err(@wire.ProtocolError::InvalidValue(offset=36)),
  )
  assert_eq(
    @wire.encode_image_update(
      @wire.ImageUpdateWire::new(
        seq=0,
        full_reset=false,
        removed_ids=[10],
        upserts=[
          {
            image_id: 10,
            source: @wire.ImageSourceWire::EncodedBytes(bytes=valid_png),
          },
        ],
      ),
    ),
    Err(@wire.ProtocolError::InvalidValue(offset=40)),
  )
  assert_eq(
    @wire.encode_image_update(
      @wire.ImageUpdateWire::new(
        seq=0,
        full_reset=false,
        removed_ids=[],
        upserts=[
          {
            image_id: 10,
            source: @wire.ImageSourceWire::Rgba8(
              width=0,
              height=1,
              stride=4,
              bytes=valid_rgba,
            ),
          },
        ],
      ),
    ),
    Err(@wire.ProtocolError::InvalidValue(offset=40)),
  )
  assert_eq(
    @wire.encode_image_update(
      @wire.ImageUpdateWire::new(
        seq=0,
        full_reset=false,
        removed_ids=[],
        upserts=[
          {
            image_id: 10,
            source: @wire.ImageSourceWire::Rgba8(
              width=16384,
              height=16384,
              stride=65536,
              bytes=valid_rgba,
            ),
          },
        ],
      ),
    ),
    Err(@wire.ProtocolError::InvalidValue(offset=40)),
  )
  assert_eq(
    @wire.encode_image_update(
      @wire.ImageUpdateWire::new(
        seq=0,
        full_reset=false,
        removed_ids=[],
        upserts=[
          {
            image_id: 10,
            source: @wire.ImageSourceWire::Rgba8(
              width=2,
              height=2,
              stride=4,
              bytes=valid_rgba,
            ),
          },
        ],
      ),
    ),
    Err(@wire.ProtocolError::InvalidValue(offset=48)),
  )
  assert_eq(
    @wire.encode_image_update(
      @wire.ImageUpdateWire::new(
        seq=0,
        full_reset=false,
        removed_ids=[],
        upserts=[
          {
            image_id: 10,
            source: @wire.ImageSourceWire::Rgba8(
              width=2,
              height=1,
              stride=8,
              bytes=valid_rgba,
            ),
          },
        ],
      ),
    ),
    Err(@wire.ProtocolError::InvalidValue(offset=52)),
  )
  assert_eq(
    @wire.encode_image_update(
      @wire.ImageUpdateWire::new(
        seq=0,
        full_reset=false,
        removed_ids=[],
        upserts=[
          {
            image_id: 10,
            source: @wire.ImageSourceWire::EncodedBytes(bytes=b""),
          },
        ],
      ),
    ),
    Err(@wire.ProtocolError::InvalidValue(offset=52)),
  )
  assert_eq(
    @wire.encode_image_update(
      @wire.ImageUpdateWire::new(
        seq=0,
        full_reset=false,
        removed_ids=[],
        upserts=[
          { image_id: 10, source: @wire.ImageSourceWire::FilePath(path="") },
        ],
      ),
    ),
    Err(@wire.ProtocolError::InvalidValue(offset=52)),
  )
  assert_eq(
    @wire.encode_image_update(
      @wire.ImageUpdateWire::new(
        seq=0,
        full_reset=false,
        removed_ids=[],
        upserts=[
          {
            image_id: 10,
            source: @wire.ImageSourceWire::FilePath(path="a\u{0}b.png"),
          },
        ],
      ),
    ),
    Err(@wire.ProtocolError::InvalidValue(offset=66)),
  )
}

///|
test "FrameCommit zero-copy encode_frame_commit_view, encode_frame_commit_byte_view, and non-zero offset decode_frame_view" {
  let damage = [@locus.Rect::new(4.0, 8.0, 120.0, 36.0)]
  let ops = [
    @locus.RenderOp::draw_rect_fill(
      @locus.Rect::new(4.0, 8.0, 120.0, 36.0),
      @locus.Paint::solid(@locus.Color::from_rgb8(24, 96, 192)),
    ),
    @locus.RenderOp::draw_text_run(
      @locus.ShapedTextId::from_raw(77),
      @locus.Rect::new(12.0, 14.0, 80.0, 20.0),
      @locus.TextRunVisual::new(@locus.Color::white()),
      baseline=Some(28.0),
    ),
  ]
  let frame = @locus.DisplayFrame::from_parts(damage, ops)
  let encoder = @locus.wire_encoder()
  let legacy_display = @locus.encode_frame(frame)

  // 1. encode_frame_commit_byte_view consuming WireEncoder::encode_view directly
  //    produces byte-for-byte identical output to legacy encode_frame_commit.
  let odd_acq : Array[Int32] = [77]
  let odd_ret : Array[Int32] = [11, 22]
  let legacy_commit = @wire.FrameCommit::new(
    frame_seq=9,
    is_noop=frame.is_noop(),
    has_damage=frame.has_damage(),
    has_ops=frame.has_ops(),
    cursor=@wire.CursorKind::PointingHand,
    scene_acquired_ids=odd_acq,
    scene_retired_ids=odd_ret,
    display_frame_bytes=legacy_display,
  )
  let expected_wire = @wire.encode_frame_commit(legacy_commit).unwrap()
  let byte_view = encoder.encode_view(frame)
  let from_byte_view = @wire.encode_frame_commit_byte_view(
    frame_seq=9,
    is_noop=frame.is_noop(),
    has_damage=frame.has_damage(),
    has_ops=frame.has_ops(),
    cursor=@wire.CursorKind::PointingHand,
    scene_acquired_ids=odd_acq,
    scene_retired_ids=odd_ret,
    display_frame_view=byte_view,
  ).unwrap()
  assert_eq(from_byte_view, expected_wire)

  // 2. encode_frame_commit_view consuming a non-zero-offset BytesView sub-slice
  //    produces the exact same wire payload.
  let padded_buf = Buffer(capacity=16 + legacy_display.length() + 8)
  for _i = 0; _i < 16; _i = _i + 1 {
    padded_buf.write_byte(b'\xAA')
  }
  padded_buf.write_bytesview(legacy_display[:])
  for _i = 0; _i < 8; _i = _i + 1 {
    padded_buf.write_byte(b'\x55')
  }
  let padded = padded_buf.to_bytes()
  let sub_view = padded[16:16 + legacy_display.length()]
  let from_bytes_view = @wire.encode_frame_commit_view(
    frame_seq=9,
    is_noop=frame.is_noop(),
    has_damage=frame.has_damage(),
    has_ops=frame.has_ops(),
    cursor=@wire.CursorKind::PointingHand,
    scene_acquired_ids=odd_acq,
    scene_retired_ids=odd_ret,
    display_frame_view=sub_view,
  ).unwrap()
  assert_eq(from_bytes_view, expected_wire)

  // 3. decode_frame_commit decodes the embedded DisplayFrame at a non-zero
  //    8-byte aligned offset (40 + 3*4 + 4 pad = 56) via @locus.decode_frame_view.
  let decoded = @wire.decode_frame_commit(from_byte_view).unwrap()
  assert_eq(decoded.frame_seq, 9)
  assert_eq(decoded.cursor, @wire.CursorKind::PointingHand)
  assert_eq(decoded.scene_acquired_ids, [77])
  assert_eq(decoded.scene_retired_ids, [11, 22])
  assert_eq(decoded.display_frame_offset, 56)
  assert_eq(decoded.display_frame_bytes, legacy_display)
  assert_eq(decoded.display_frame, frame)
  assert_eq(
    @locus.decode_frame_view(
      from_byte_view[decoded.display_frame_offset:from_byte_view.length()],
    ),
    Ok(frame),
  )

  // 4. Sequential reuse of WireEncoder::encode_view across empty & damage-only frames.
  let empty_frame = @locus.DisplayFrame::empty()
  let empty_wire = @wire.encode_frame_commit_byte_view(
    frame_seq=10,
    is_noop=true,
    has_damage=false,
    has_ops=false,
    cursor=@wire.CursorKind::Arrow,
    scene_acquired_ids=[],
    scene_retired_ids=[],
    display_frame_view=encoder.encode_view(empty_frame),
  ).unwrap()
  let dec_empty = @wire.decode_frame_commit(empty_wire).unwrap()
  assert_eq(dec_empty.display_frame_offset, 40)
  assert_eq(dec_empty.display_frame, empty_frame)
  assert_true(dec_empty.display_frame.is_noop())

  // 5. Validation errors match across encode_frame_commit_view & encode_frame_commit_byte_view.
  assert_eq(
    @wire.encode_frame_commit_view(
      frame_seq=-1,
      is_noop=true,
      has_damage=false,
      has_ops=false,
      cursor=@wire.CursorKind::Arrow,
      scene_acquired_ids=[],
      scene_retired_ids=[],
      display_frame_view=sub_view,
    ),
    Err(@wire.ProtocolError::NegativeCount(offset=8, value=-1)),
  )
  assert_eq(
    @wire.encode_frame_commit_view(
      frame_seq=0,
      is_noop=true,
      has_damage=true,
      has_ops=false,
      cursor=@wire.CursorKind::Arrow,
      scene_acquired_ids=[],
      scene_retired_ids=[],
      display_frame_view=sub_view,
    ),
    Err(
      @wire.ProtocolError::InvalidFlags(
        offset=12,
        flags=@wire.FRAME_FLAG_IS_NOOP | @wire.FRAME_FLAG_HAS_DAMAGE,
      ),
    ),
  )
  assert_eq(
    @wire.encode_frame_commit_byte_view(
      frame_seq=0,
      is_noop=true,
      has_damage=false,
      has_ops=false,
      cursor=@wire.CursorKind::Arrow,
      scene_acquired_ids=[0],
      scene_retired_ids=[],
      display_frame_view=encoder.encode_view(empty_frame),
    ),
    Err(@wire.ProtocolError::InvalidShapedTextId(offset=40, raw_id=0)),
  )
  let short_bytes : Array[Byte] = [b'\x00', b'\x01', b'\x02', b'\x03']
  assert_eq(
    @wire.encode_frame_commit_byte_view(
      frame_seq=0,
      is_noop=true,
      has_damage=false,
      has_ops=false,
      cursor=@wire.CursorKind::Arrow,
      scene_acquired_ids=[],
      scene_retired_ids=[],
      display_frame_view=short_bytes[:],
    ),
    Err(@wire.ProtocolError::InvalidValue(offset=28)),
  )
}

///|
test "M-01.1: HostEvent::ExternalFocusChanged wire roundtrip and malformed rejection" {
  let ev_gain = @wire.HostEvent::ExternalFocusChanged(slot_id=7, focused=true)
  let bytes_gain = @wire.encode_host_event(ev_gain).unwrap()
  assert_eq(bytes_gain.length(), @wire.HOST_EVENT_BYTES)
  assert_eq(bytes_gain.length() % @wire.WIRE_ALIGNMENT, 0)
  assert_eq(@wire.decode_host_event(bytes_gain), Ok(ev_gain))

  let ev_loss = @wire.HostEvent::ExternalFocusChanged(slot_id=0, focused=false)
  let bytes_loss = @wire.encode_host_event(ev_loss).unwrap()
  assert_eq(bytes_loss.length(), @wire.HOST_EVENT_BYTES)
  assert_eq(@wire.decode_host_event(bytes_loss), Ok(ev_loss))

  // Encode-side rejection: negative slot_id
  assert_eq(
    @wire.encode_host_event(
      @wire.HostEvent::ExternalFocusChanged(slot_id=-1, focused=true),
    ),
    Err(@wire.ProtocolError::InvalidValue(offset=16)),
  )

  // Decode-side rejections: negative slot_id, invalid focused tag, non-zero padding, length mismatch
  assert_eq(
    @wire.decode_host_event(patch_u32_le(bytes_gain, 16, 0xFFFFFFFFU)),
    Err(@wire.ProtocolError::InvalidValue(offset=16)),
  )
  assert_eq(
    @wire.decode_host_event(patch_u32_le(bytes_gain, 20, 2U)),
    Err(@wire.ProtocolError::InvalidValue(offset=20)),
  )
  assert_eq(
    @wire.decode_host_event(patch_u32_le(bytes_gain, 24, 1U)),
    Err(@wire.ProtocolError::NonZeroPadding(offset=24)),
  )
  assert_eq(
    @wire.decode_host_event(patch_u32_le(bytes_gain, 28, 1U)),
    Err(@wire.ProtocolError::NonZeroPadding(offset=28)),
  )
  assert_eq(
    @wire.decode_host_event(patch_u32_le(bytes_gain, 32, 1U)),
    Err(@wire.ProtocolError::NonZeroPadding(offset=32)),
  )
  assert_eq(
    @wire.decode_host_event(patch_u32_le(bytes_gain, 40, 1U)),
    Err(@wire.ProtocolError::NonZeroPadding(offset=40)),
  )
  assert_eq(
    @wire.decode_host_event(patch_u32_le(bytes_gain, 48, 1U)),
    Err(@wire.ProtocolError::NonZeroPadding(offset=48)),
  )
  assert_eq(
    @wire.decode_host_event(patch_u32_le(bytes_gain, 12, 64U)),
    Err(
      @wire.ProtocolError::LengthMismatch(
        expected=@wire.HOST_EVENT_BYTES,
        actual=64,
      ),
    ),
  )
}

///|
test "M-02.1: HostEvent::CloseRequested wire roundtrip and malformed rejection" {
  let ev = @wire.HostEvent::CloseRequested
  let bytes = @wire.encode_host_event(ev).unwrap()
  assert_eq(bytes.length(), @wire.HOST_EVENT_BYTES)
  assert_eq(bytes.length() % @wire.WIRE_ALIGNMENT, 0)
  assert_eq(@wire.decode_host_event(bytes), Ok(ev))

  // Non-zero padding rejection at every reserved slot (16, 20, 24, 28, 32, 40, 48)
  assert_eq(
    @wire.decode_host_event(patch_u32_le(bytes, 16, 1U)),
    Err(@wire.ProtocolError::NonZeroPadding(offset=16)),
  )
  assert_eq(
    @wire.decode_host_event(patch_u32_le(bytes, 20, 1U)),
    Err(@wire.ProtocolError::NonZeroPadding(offset=20)),
  )
  assert_eq(
    @wire.decode_host_event(patch_u32_le(bytes, 24, 1U)),
    Err(@wire.ProtocolError::NonZeroPadding(offset=24)),
  )
  assert_eq(
    @wire.decode_host_event(patch_u32_le(bytes, 28, 1U)),
    Err(@wire.ProtocolError::NonZeroPadding(offset=28)),
  )
  assert_eq(
    @wire.decode_host_event(patch_u32_le(bytes, 32, 1U)),
    Err(@wire.ProtocolError::NonZeroPadding(offset=32)),
  )
  assert_eq(
    @wire.decode_host_event(patch_u32_le(bytes, 40, 1U)),
    Err(@wire.ProtocolError::NonZeroPadding(offset=40)),
  )
  assert_eq(
    @wire.decode_host_event(patch_u32_le(bytes, 48, 1U)),
    Err(@wire.ProtocolError::NonZeroPadding(offset=48)),
  )

  // Length mismatch, truncated payload, and trailing bytes rejections
  assert_eq(
    @wire.decode_host_event(patch_u32_le(bytes, 12, 64U)),
    Err(
      @wire.ProtocolError::LengthMismatch(
        expected=@wire.HOST_EVENT_BYTES,
        actual=64,
      ),
    ),
  )
  let truncated = bytes[:48].to_owned()
  assert_eq(
    @wire.decode_host_event(truncated),
    Err(@wire.ProtocolError::TruncatedPayload(offset=48)),
  )
  let trailing = Bytes::from_array(
    bytes.to_array() + [b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00'],
  )
  assert_eq(
    @wire.decode_host_event(trailing),
    Err(@wire.ProtocolError::TrailingBytes(offset=@wire.HOST_EVENT_BYTES)),
  )
}

///|
test "M-02.1: HostEvent::ChildPopupDismissRequested wire roundtrip and malformed rejection" {
  let ev = @wire.HostEvent::ChildPopupDismissRequested(popup_id=7)
  let bytes = @wire.encode_host_event(ev).unwrap()
  assert_eq(bytes.length(), @wire.HOST_EVENT_BYTES)
  assert_eq(bytes.length() % @wire.WIRE_ALIGNMENT, 0)
  assert_eq(@wire.decode_host_event(bytes), Ok(ev))

  // Reject popup_id <= 0 on encode
  assert_eq(
    @wire.encode_host_event(@wire.HostEvent::ChildPopupDismissRequested(popup_id=0)),
    Err(@wire.ProtocolError::InvalidValue(offset=16)),
  )
  assert_eq(
    @wire.encode_host_event(@wire.HostEvent::ChildPopupDismissRequested(popup_id=-3)),
    Err(@wire.ProtocolError::InvalidValue(offset=16)),
  )

  // Reject popup_id <= 0 on decode
  assert_eq(
    @wire.decode_host_event(patch_u32_le(bytes, 16, 0U)),
    Err(@wire.ProtocolError::InvalidValue(offset=16)),
  )
  assert_eq(
    @wire.decode_host_event(patch_u32_le(bytes, 16, 0xFFFF_FFFFU)),
    Err(@wire.ProtocolError::InvalidValue(offset=16)),
  )

  // Non-zero padding rejection at every reserved slot (20, 24, 28, 32, 40, 48)
  assert_eq(
    @wire.decode_host_event(patch_u32_le(bytes, 20, 1U)),
    Err(@wire.ProtocolError::NonZeroPadding(offset=20)),
  )
  assert_eq(
    @wire.decode_host_event(patch_u32_le(bytes, 24, 1U)),
    Err(@wire.ProtocolError::NonZeroPadding(offset=24)),
  )
  assert_eq(
    @wire.decode_host_event(patch_u32_le(bytes, 28, 1U)),
    Err(@wire.ProtocolError::NonZeroPadding(offset=28)),
  )
  assert_eq(
    @wire.decode_host_event(patch_u32_le(bytes, 32, 1U)),
    Err(@wire.ProtocolError::NonZeroPadding(offset=32)),
  )
  assert_eq(
    @wire.decode_host_event(patch_u32_le(bytes, 40, 1U)),
    Err(@wire.ProtocolError::NonZeroPadding(offset=40)),
  )
  assert_eq(
    @wire.decode_host_event(patch_u32_le(bytes, 48, 1U)),
    Err(@wire.ProtocolError::NonZeroPadding(offset=48)),
  )

  // Length mismatch, truncated payload, and trailing bytes rejections
  assert_eq(
    @wire.decode_host_event(patch_u32_le(bytes, 12, 64U)),
    Err(
      @wire.ProtocolError::LengthMismatch(
        expected=@wire.HOST_EVENT_BYTES,
        actual=64,
      ),
    ),
  )
  let truncated = bytes[:48].to_owned()
  assert_eq(
    @wire.decode_host_event(truncated),
    Err(@wire.ProtocolError::TruncatedPayload(offset=48)),
  )
  let trailing = Bytes::from_array(
    bytes.to_array() + [b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00'],
  )
  assert_eq(
    @wire.decode_host_event(trailing),
    Err(@wire.ProtocolError::TrailingBytes(offset=@wire.HOST_EVENT_BYTES)),
  )
}

///|
test "M-03.1: NativeSlotUpdate PRMS v1 roundtrip and exhaustive malformed rejection" {
  // 1. Empty full_reset packet (32B header only)
  let reset_pkt = @wire.NativeSlotUpdateWire::new(
    seq=0,
    full_reset=true,
    removed_ids=[],
    upserts=[],
  )
  assert_false(reset_pkt.is_empty())
  let reset_wire = @wire.encode_native_slot_update(reset_pkt).unwrap()
  assert_eq(reset_wire.length(), @wire.NATIVE_SLOT_UPDATE_HEADER_BYTES)
  assert_eq(reset_wire.length() % @wire.WIRE_ALIGNMENT, 0)
  assert_eq(@wire.decode_native_slot_update(reset_wire), Ok(reset_pkt))

  // 2. Odd remove_count (1 -> 4B pad) + 2 upserts (ExternalView unclipped & VideoSurface clipped)
  let rec1 = @wire.NativeSlotRecordWire::new(
    slot_id=10,
    kind=@wire.NATIVE_SLOT_KIND_EXTERNAL_VIEW,
    z_order=-3,
    visible=true,
    has_clip=false,
    x=12.5,
    y=24.25,
    width=320.0,
    height=180.0,
    corner_radius=8.0,
  )
  assert_true(rec1.is_visible())
  assert_false(rec1.has_clip())
  let rec2 = @wire.NativeSlotRecordWire::new(
    slot_id=20,
    kind=@wire.NATIVE_SLOT_KIND_VIDEO_SURFACE,
    z_order=7,
    visible=false,
    has_clip=true,
    x=40.0,
    y=80.0,
    width=640.0,
    height=360.0,
    clip_x=50.0,
    clip_y=90.0,
    clip_width=300.0,
    clip_height=150.0,
    corner_radius=12.5,
  )
  assert_false(rec2.is_visible())
  assert_true(rec2.has_clip())
  let update = @wire.NativeSlotUpdateWire::new(
    seq=5,
    full_reset=false,
    removed_ids=[3],
    upserts=[rec1, rec2],
  )
  let wire = @wire.encode_native_slot_update(update).unwrap()
  let expected_len = @wire.native_slot_update_upserts_offset(1) +
    2 * @wire.NATIVE_SLOT_RECORD_BYTES
  assert_eq(wire.length(), expected_len)
  assert_eq(wire.length() % @wire.WIRE_ALIGNMENT, 0)
  assert_eq(@wire.decode_native_slot_update(wire), Ok(update))

  // 3. Even remove_count (2 -> 0B pad)
  let even_update = @wire.NativeSlotUpdateWire::new(
    seq=6,
    full_reset=false,
    removed_ids=[4, 5],
    upserts=[rec1],
  )
  let even_wire = @wire.encode_native_slot_update(even_update).unwrap()
  assert_eq(
    even_wire.length(),
    @wire.NATIVE_SLOT_UPDATE_HEADER_BYTES + 8 + @wire.NATIVE_SLOT_RECORD_BYTES,
  )
  assert_eq(@wire.decode_native_slot_update(even_wire), Ok(even_update))

  // 4. Header & framing malformed rejections
  assert_eq(
    @wire.decode_native_slot_update(wire[0:24].to_owned()),
    Err(@wire.ProtocolError::TruncatedHeader),
  )
  assert_eq(
    @wire.decode_native_slot_update(
      patch_u32_le(wire, 0, @wire.IMAGE_UPDATE_MAGIC),
    ),
    Err(@wire.ProtocolError::InvalidMagic(@wire.IMAGE_UPDATE_MAGIC)),
  )
  assert_eq(
    @wire.decode_native_slot_update(patch_u32_le(wire, 4, 2U)),
    Err(@wire.ProtocolError::UnsupportedVersion(2)),
  )
  assert_eq(
    @wire.decode_native_slot_update(append_zero_bytes(wire, 4)),
    Err(@wire.ProtocolError::UnalignedLength(wire.length() + 4)),
  )
  assert_eq(
    @wire.decode_native_slot_update(patch_u32_le(wire, 8, 24U)),
    Err(
      @wire.ProtocolError::LengthMismatch(
        expected=@wire.NATIVE_SLOT_UPDATE_HEADER_BYTES,
        actual=24,
      ),
    ),
  )
  assert_eq(
    @wire.decode_native_slot_update(patch_u32_le(wire, 8, 36U)),
    Err(@wire.ProtocolError::UnalignedLength(36)),
  )
  assert_eq(
    @wire.decode_native_slot_update(wire[0:wire.length() - 8].to_owned()),
    Err(@wire.ProtocolError::TruncatedPayload(offset=wire.length() - 8)),
  )
  assert_eq(
    @wire.decode_native_slot_update(append_zero_bytes(wire, 8)),
    Err(@wire.ProtocolError::TrailingBytes(offset=wire.length())),
  )
  // Internal slack bytes (total_bytes claims +8 extra beyond expected records)
  let slack_pkt = patch_u32_le(append_zero_bytes(reset_wire, 8), 8, 40U)
  assert_eq(
    @wire.decode_native_slot_update(slack_pkt),
    Err(@wire.ProtocolError::TrailingBytes(offset=32)),
  )
  // Negative seq / invalid flags / negative counts / non-zero header reserved
  assert_eq(
    @wire.decode_native_slot_update(patch_u32_le(wire, 12, 0xFFFFFFFFU)),
    Err(@wire.ProtocolError::NegativeCount(offset=12, value=-1)),
  )
  assert_eq(
    @wire.decode_native_slot_update(patch_u32_le(wire, 16, 2U)),
    Err(@wire.ProtocolError::InvalidFlags(offset=16, flags=2)),
  )
  assert_eq(
    @wire.decode_native_slot_update(patch_u32_le(wire, 20, 0xFFFFFFFFU)),
    Err(@wire.ProtocolError::NegativeCount(offset=20, value=-1)),
  )
  assert_eq(
    @wire.decode_native_slot_update(patch_u32_le(wire, 24, 0xFFFFFFFFU)),
    Err(@wire.ProtocolError::NegativeCount(offset=24, value=-1)),
  )
  assert_eq(
    @wire.decode_native_slot_update(patch_u32_le(wire, 28, 1U)),
    Err(@wire.ProtocolError::NonZeroPadding(offset=28)),
  )
  // Non-zero odd-count remove padding at offset 36
  assert_eq(
    @wire.decode_native_slot_update(patch_u32_le(wire, 36, 1U)),
    Err(@wire.ProtocolError::NonZeroPadding(offset=36)),
  )

  // 5. Record-level malformed rejections (record 0 starts at offset 40)
  assert_eq(
    @wire.decode_native_slot_update(patch_u32_le(wire, 40, 0U)),
    Err(@wire.ProtocolError::InvalidValue(offset=40)),
  )
  assert_eq(
    @wire.decode_native_slot_update(patch_u32_le(wire, 40 + 4, 0U)),
    Err(@wire.ProtocolError::InvalidEnumTag(offset=44, tag=0)),
  )
  assert_eq(
    @wire.decode_native_slot_update(patch_u32_le(wire, 40 + 4, 3U)),
    Err(@wire.ProtocolError::InvalidEnumTag(offset=44, tag=3)),
  )
  assert_eq(
    @wire.decode_native_slot_update(patch_u32_le(wire, 40 + 12, 4U)),
    Err(@wire.ProtocolError::InvalidFlags(offset=52, flags=4)),
  )
  assert_eq(
    @wire.decode_native_slot_update(patch_u32_le(wire, 40 + 16, 1U)),
    Err(@wire.ProtocolError::NonZeroPadding(offset=56)),
  )
  assert_eq(
    @wire.decode_native_slot_update(patch_u32_le(wire, 40 + 20, 1U)),
    Err(@wire.ProtocolError::NonZeroPadding(offset=60)),
  )
  // Duplicate slot_id between record 0 (id=10) and record 1 (at offset 40+96=136)
  assert_eq(
    @wire.decode_native_slot_update(patch_u32_le(wire, 136, 10U)),
    Err(@wire.ProtocolError::InvalidValue(offset=136)),
  )
  // Overlap between removed_ids ([3]) and record 0
  assert_eq(
    @wire.decode_native_slot_update(patch_u32_le(wire, 40, 3U)),
    Err(@wire.ProtocolError::InvalidValue(offset=40)),
  )
  // NaN / Inf / negative dimensions / non-zero clip when !has_clip (encode & decode)
  let nan_val = 0.0 / 0.0
  let inf_val = 1.0 / 0.0
  assert_eq(
    @wire.encode_native_slot_update(
      @wire.NativeSlotUpdateWire::new(
        seq=1,
        full_reset=false,
        removed_ids=[],
        upserts=[{ ..rec1, x: nan_val }],
      ),
    ),
    Err(@wire.ProtocolError::NonFiniteFloat(offset=32 + 24)),
  )
  assert_eq(
    @wire.encode_native_slot_update(
      @wire.NativeSlotUpdateWire::new(
        seq=1,
        full_reset=false,
        removed_ids=[],
        upserts=[{ ..rec1, y: inf_val }],
      ),
    ),
    Err(@wire.ProtocolError::NonFiniteFloat(offset=32 + 32)),
  )
  assert_eq(
    @wire.encode_native_slot_update(
      @wire.NativeSlotUpdateWire::new(
        seq=1,
        full_reset=false,
        removed_ids=[],
        upserts=[{ ..rec1, width: -1.0 }],
      ),
    ),
    Err(@wire.ProtocolError::InvalidValue(offset=32 + 40)),
  )
  assert_eq(
    @wire.encode_native_slot_update(
      @wire.NativeSlotUpdateWire::new(
        seq=1,
        full_reset=false,
        removed_ids=[],
        upserts=[{ ..rec1, height: -0.5 }],
      ),
    ),
    Err(@wire.ProtocolError::InvalidValue(offset=32 + 48)),
  )
  assert_eq(
    @wire.encode_native_slot_update(
      @wire.NativeSlotUpdateWire::new(
        seq=1,
        full_reset=false,
        removed_ids=[],
        upserts=[{ ..rec2, clip_width: -2.0 }],
      ),
    ),
    Err(@wire.ProtocolError::InvalidValue(offset=32 + 72)),
  )
  assert_eq(
    @wire.encode_native_slot_update(
      @wire.NativeSlotUpdateWire::new(
        seq=1,
        full_reset=false,
        removed_ids=[],
        upserts=[{ ..rec2, clip_height: -2.0 }],
      ),
    ),
    Err(@wire.ProtocolError::InvalidValue(offset=32 + 80)),
  )
  assert_eq(
    @wire.encode_native_slot_update(
      @wire.NativeSlotUpdateWire::new(
        seq=1,
        full_reset=false,
        removed_ids=[],
        upserts=[{ ..rec1, corner_radius: -1.0 }],
      ),
    ),
    Err(@wire.ProtocolError::InvalidValue(offset=32 + 88)),
  )
  // Non-zero clip_x when has_clip == false
  assert_eq(
    @wire.encode_native_slot_update(
      @wire.NativeSlotUpdateWire::new(
        seq=1,
        full_reset=false,
        removed_ids=[],
        upserts=[{ ..rec1, clip_x: 1.0 }],
      ),
    ),
    Err(@wire.ProtocolError::InvalidValue(offset=32 + 56)),
  )
  // Patching NaN directly in wire bytes for record 0 x (offset 40 + 24 = 64)
  let nan_bits_wire = patch_u32_le(
    patch_u32_le(wire, 64, 0x00000000U),
    68,
    0x7FF80000U,
  )
  assert_eq(
    @wire.decode_native_slot_update(nan_bits_wire),
    Err(@wire.ProtocolError::NonFiniteFloat(offset=64)),
  )
  // Patching negative width (-1.0 = 0xBFF00000_00000000) in record 0 width (offset 40 + 40 = 80)
  let neg_w_wire = patch_u32_le(
    patch_u32_le(wire, 80, 0x00000000U),
    84,
    0xBFF00000U,
  )
  assert_eq(
    @wire.decode_native_slot_update(neg_w_wire),
    Err(@wire.ProtocolError::InvalidValue(offset=80)),
  )
}

///|
test "M-03.2 F-04: SystemAppearanceChanged (tag 32, 56B) positive roundtrip and strict negative validation" {
  // 1. Positive roundtrip for dark=false and dark=true.
  let light_ev = @wire.HostEvent::SystemAppearanceChanged(dark=false)
  let dark_ev = @wire.HostEvent::SystemAppearanceChanged(dark=true)
  let light_bytes = @wire.encode_host_event(light_ev).unwrap()
  let dark_bytes = @wire.encode_host_event(dark_ev).unwrap()
  assert_eq(light_bytes.length(), @wire.HOST_EVENT_BYTES)
  assert_eq(dark_bytes.length(), @wire.HOST_EVENT_BYTES)
  assert_eq(light_bytes.length() % @wire.WIRE_ALIGNMENT, 0)
  assert_eq(dark_bytes.length() % @wire.WIRE_ALIGNMENT, 0)
  assert_eq(light_bytes[8], b'\x20') // tag == 32
  assert_eq(light_bytes[16], b'\x00')
  assert_eq(dark_bytes[16], b'\x01')
  assert_eq(@wire.decode_host_event(light_bytes), Ok(light_ev))
  assert_eq(@wire.decode_host_event(dark_bytes), Ok(dark_ev))

  // 2. Reject invalid arg0 values (must be strictly 0 or 1).
  assert_eq(
    @wire.decode_host_event(patch_u32_le(dark_bytes, 16, 2U)),
    Err(@wire.ProtocolError::InvalidValue(offset=16)),
  )
  assert_eq(
    @wire.decode_host_event(patch_u32_le(dark_bytes, 16, 0xFFFFFFFFU)),
    Err(@wire.ProtocolError::InvalidValue(offset=16)),
  )
  assert_eq(
    @wire.decode_host_event(patch_u32_le(dark_bytes, 16, 255U)),
    Err(@wire.ProtocolError::InvalidValue(offset=16)),
  )

  // 3. Reject non-zero padding in all reserved header/body slots (20, 24, 28, 32, 40, 48).
  let pad_offsets : Array[Int32] = [20, 24, 28, 32, 40, 48]
  for off in pad_offsets {
    assert_eq(
      @wire.decode_host_event(patch_byte(dark_bytes, off, b'\x01')),
      Err(@wire.ProtocolError::NonZeroPadding(offset=off)),
    )
  }

  // 4. Reject declared length mismatch, truncated payload, and trailing bytes.
  assert_eq(
    @wire.decode_host_event(patch_u32_le(dark_bytes, 12, 64U)),
    Err(@wire.ProtocolError::LengthMismatch(expected=56, actual=64)),
  )
  assert_eq(
    @wire.decode_host_event(dark_bytes[:48].to_owned()),
    Err(@wire.ProtocolError::TruncatedPayload(offset=48)),
  )
  assert_eq(
    @wire.decode_host_event(append_zero_bytes(dark_bytes, 8)),
    Err(@wire.ProtocolError::TrailingBytes(offset=56)),
  )
}
