///|
/// Required natural byte alignment for all prism binary wire packets and
/// embedded `@locus` display frames.
pub const WIRE_ALIGNMENT : Int32 = 8

///|
/// Current prism desktop wire protocol version.
pub const PROTOCOL_VERSION : Int32 = 1

///|
/// Little-endian magic for uplink `HostEvent` packets (`"PRME"`).
pub const HOST_EVENT_MAGIC : UInt32 = 0x454D5250U

///|
/// Fixed byte length of an encoded `HostEvent` packet (`56 % 8 == 0`).
pub const HOST_EVENT_BYTES : Int32 = 56

///|
/// Little-endian magic for downlink `FrameCommit` packets (`"PRMF"`).
pub const FRAME_COMMIT_MAGIC : UInt32 = 0x464D5250U

///|
/// Fixed header byte length of an encoded `FrameCommit` packet (`40 % 8 == 0`).
pub const FRAME_COMMIT_HEADER_BYTES : Int32 = 40

///|
/// Little-endian magic for synchronous text measurement query parameters (`"PRMQ"`).
pub const TEXT_MEASURE_QUERY_MAGIC : UInt32 = 0x514D5250U

///|
/// Fixed byte length of `TextMeasureQueryWire` (`72 % 8 == 0`).
pub const TEXT_MEASURE_QUERY_BYTES : Int32 = 72

///|
/// Little-endian magic for synchronous text measurement result (`"PRMR"`).
pub const TEXT_MEASURE_RESULT_MAGIC : UInt32 = 0x524D5250U

///|
/// Fixed byte length of `TextMeasureResultWire` (`48 % 8 == 0`).
pub const TEXT_MEASURE_RESULT_BYTES : Int32 = 48

///|
/// Minimum valid shared `ShapedTextId` (positive 31-bit integer range).
pub const SHAPED_TEXT_ID_MIN : Int32 = 1

///|
/// Maximum valid shared `ShapedTextId` (positive 31-bit integer range).
pub const SHAPED_TEXT_ID_MAX : Int32 = 2147483647

///|
/// FrameCommit flag bit: neither damage nor draw ops exist; host skips backing redraw.
pub const FRAME_FLAG_IS_NOOP : Int32 = 1

///|
/// FrameCommit flag bit: non-empty damage rects exist; host must clear damage union.
pub const FRAME_FLAG_HAS_DAMAGE : Int32 = 2

///|
/// FrameCommit flag bit: non-empty draw ops exist; host must replay ops after clearing.
pub const FRAME_FLAG_HAS_OPS : Int32 = 4

///|
/// Valid bitmask for `FrameCommit` flags.
pub const FRAME_FLAGS_VALID_MASK : Int32 = 7

///|
/// Key modifier bitmask flags for pointer events.
pub const MODIFIER_SHIFT : Int32 = 1

///|
/// Key modifier bitmask flag: Control.
pub const MODIFIER_CTRL : Int32 = 2

///|
/// Key modifier bitmask flag: Alt / Option.
pub const MODIFIER_ALT : Int32 = 4

///|
/// Key modifier bitmask flag: Meta / Command / Win.
pub const MODIFIER_META : Int32 = 8

///|
/// Valid bitmask for pointer event modifiers.
pub const MODIFIERS_VALID_MASK : Int32 = 15

///|
/// Event tag constants for `HostEvent`.
pub const EVENT_TAG_POINTER_MOVE : Int32 = 1

///|
/// Event tag: pointer button pressed.
pub const EVENT_TAG_POINTER_DOWN : Int32 = 2

///|
/// Event tag: pointer button released.
pub const EVENT_TAG_POINTER_UP : Int32 = 3

///|
/// Event tag: pointer left host window viewport.
pub const EVENT_TAG_POINTER_LEAVE_VIEWPORT : Int32 = 4

///|
/// Event tag: window logical size or DPI scale factor changed.
pub const EVENT_TAG_RESIZE : Int32 = 5

///|
/// Event tag: window closing (teardown with no next frame).
pub const EVENT_TAG_CLOSE : Int32 = 6

///|
/// Event tag: trigger business root hook to delete all remaining visible nodes.
pub const EVENT_TAG_TRIGGER_CLEAR_LAST_NODE : Int32 = 7

///|
/// Event tag: trigger business root hook for a pure visual-only color update.
pub const EVENT_TAG_TRIGGER_VISUAL_ONLY_UPDATE : Int32 = 8

///|
/// Event tag: request an idle frame tick with no state mutation.
pub const EVENT_TAG_IDLE_TICK : Int32 = 9

///|
/// Event tag: host GPU backing surface lost (requires full viewport resync).
pub const EVENT_TAG_SURFACE_LOST : Int32 = 10

///|
/// Event tag: deterministic lifecycle probe step (`1..5`) for `APP_KIND_LIFECYCLE_PROBE`.
pub const EVENT_TAG_PROBE_STEP : Int32 = 11

///|
/// Minimum valid step value for `HostEvent::ProbeStep`.
pub const PROBE_STEP_MIN : Int32 = 1

///|
/// Maximum valid step value for `HostEvent::ProbeStep`.
pub const PROBE_STEP_MAX : Int32 = 5

///|
/// Generational desktop window handle (`window_id >= 1`, `host_generation >= 1`)
/// packed into a 64-bit unsigned integer `((host_generation << 32) | window_id)`
/// for ABA-safe multi-window routing across isomorphic and C-ABI boundaries.
#derive(Eq, Hash, Debug)
pub(all) struct WindowHandle {
  window_id : Int32
  host_generation : Int32
}

///|
/// Constructs a `WindowHandle` from explicit `window_id` and `host_generation`.
pub fn WindowHandle::new(
  window_id~ : Int32,
  host_generation~ : Int32,
) -> WindowHandle {
  { window_id, host_generation, }
}

///|
/// Returns the canonical invalid sentinel handle (`window_id = 0, host_generation = 0`).
pub fn WindowHandle::invalid() -> WindowHandle {
  { window_id: 0, host_generation: 0, }
}

///|
/// Returns `true` iff both `window_id >= 1` and `host_generation >= 1`.
pub fn WindowHandle::is_valid(self : WindowHandle) -> Bool {
  self.window_id >= 1 && self.host_generation >= 1
}

///|
/// Packs a valid `WindowHandle` into `((host_generation << 32) | window_id)`.
/// Returns `0UL` for invalid handles.
pub fn WindowHandle::to_u64(self : WindowHandle) -> UInt64 {
  if !self.is_valid() {
    0UL
  } else {
    (self.host_generation.to_uint64() << 32) | self.window_id.to_uint64()
  }
}

///|
/// Unpacks a 64-bit generational window handle, rejecting zero or non-positive
/// 31-bit components (`window_id < 1 || host_generation < 1`).
pub fn WindowHandle::from_u64(raw : UInt64) -> WindowHandle? {
  let wid = (raw & 0xFFFFFFFFUL).to_uint().reinterpret_as_int()
  let gen = ((raw >> 32) & 0xFFFFFFFFUL).to_uint().reinterpret_as_int()
  if wid >= 1 && gen >= 1 {
    Some({ window_id: wid, host_generation: gen, })
  } else {
    None
  }
}

///|
/// Structured error returned by all wire encoders and decoders on malformed,
/// truncated, unaligned, out-of-range, or invalid binary payloads.
#derive(Eq, Debug)
pub(all) enum ProtocolError {
  TruncatedHeader
  InvalidMagic(UInt32)
  UnsupportedVersion(Int32)
  UnalignedLength(Int32)
  LengthMismatch(expected~ : Int32, actual~ : Int32)
  TruncatedPayload(offset~ : Int32)
  InvalidEnumTag(offset~ : Int32, tag~ : Int32)
  InvalidFlags(offset~ : Int32, flags~ : Int32)
  NonZeroPadding(offset~ : Int32)
  NonFiniteFloat(offset~ : Int32)
  InvalidValue(offset~ : Int32)
  NegativeCount(offset~ : Int32, value~ : Int32)
  InvalidShapedTextId(offset~ : Int32, raw_id~ : Int32)
  EmbeddedDisplayFrameError(@locus.WireError)
  TrailingBytes(offset~ : Int32)
}

///|
/// Native OS mouse cursor semantic declared by scene nodes and delivered in `FrameCommit`.
#derive(Eq, Hash, Debug)
pub(all) enum CursorKind {
  Arrow
  PointingHand
  IBeam
  ResizeEW
  ResizeNS
}

///|
/// Encodes `CursorKind` into its stable wire integer tag (`0..4`).
pub fn CursorKind::to_tag(self : CursorKind) -> Int32 {
  match self {
    Arrow => 0
    PointingHand => 1
    IBeam => 2
    ResizeEW => 3
    ResizeNS => 4
  }
}

///|
/// Decodes a wire integer tag (`0..4`) into `CursorKind`.
pub fn CursorKind::from_tag(tag : Int32) -> CursorKind? {
  match tag {
    0 => Some(Arrow)
    1 => Some(PointingHand)
    2 => Some(IBeam)
    3 => Some(ResizeEW)
    4 => Some(ResizeNS)
    _ => None
  }
}

///|
/// Uplink host-to-coordinator event message (fixed 56-byte little-endian wire packet).
#derive(Eq, Debug)
pub(all) enum HostEvent {
  PointerMove(pointer_id~ : Int32, x~ : Double, y~ : Double, modifiers~ : Int32)
  PointerDown(
    pointer_id~ : Int32,
    x~ : Double,
    y~ : Double,
    button~ : @locus.MouseButton,
    click_count~ : Int32,
    modifiers~ : Int32,
  )
  PointerUp(
    pointer_id~ : Int32,
    x~ : Double,
    y~ : Double,
    button~ : @locus.MouseButton,
    click_count~ : Int32,
    modifiers~ : Int32,
  )
  PointerLeaveViewport(pointer_id~ : Int32)
  Resize(width~ : Double, height~ : Double, scale_factor~ : Double)
  Close
  TriggerClearLastNode
  TriggerVisualOnlyUpdate
  IdleTick
  SurfaceLost
  ProbeStep(step~ : Int32)
}

///|
/// Downlink frame commit payload produced by the coordinator for native or virtual hosts.
#derive(Eq, Debug)
pub(all) struct FrameCommit {
  frame_seq : Int32
  flags : Int32
  cursor : CursorKind
  scene_acquired_ids : Array[Int32]
  scene_retired_ids : Array[Int32]
  display_frame_bytes : Bytes
}

///|
/// Constructs a `FrameCommit` with explicit flags derived from `is_noop`/`has_damage`/`has_ops`.
pub fn FrameCommit::new(
  frame_seq~ : Int32,
  is_noop~ : Bool,
  has_damage~ : Bool,
  has_ops~ : Bool,
  cursor~ : CursorKind,
  scene_acquired_ids~ : Array[Int32],
  scene_retired_ids~ : Array[Int32],
  display_frame_bytes~ : Bytes,
) -> FrameCommit {
  let mut flags : Int32 = 0
  if is_noop {
    flags = flags | FRAME_FLAG_IS_NOOP
  }
  if has_damage {
    flags = flags | FRAME_FLAG_HAS_DAMAGE
  }
  if has_ops {
    flags = flags | FRAME_FLAG_HAS_OPS
  }
  {
    frame_seq,
    flags,
    cursor,
    scene_acquired_ids,
    scene_retired_ids,
    display_frame_bytes,
  }
}

///|
/// Returns `true` when `FRAME_FLAG_IS_NOOP` is set.
pub fn FrameCommit::is_noop(self : FrameCommit) -> Bool {
  (self.flags & FRAME_FLAG_IS_NOOP) != 0
}

///|
/// Returns `true` when `FRAME_FLAG_HAS_DAMAGE` is set.
pub fn FrameCommit::has_damage(self : FrameCommit) -> Bool {
  (self.flags & FRAME_FLAG_HAS_DAMAGE) != 0
}

///|
/// Returns `true` when `FRAME_FLAG_HAS_OPS` is set.
pub fn FrameCommit::has_ops(self : FrameCommit) -> Bool {
  (self.flags & FRAME_FLAG_HAS_OPS) != 0
}

///|
/// Validated decoded representation of a `FrameCommit` wire buffer, including
/// the decoded embedded `@locus.DisplayFrame` and its verified 8-byte aligned offset.
#derive(Eq, Debug)
pub(all) struct DecodedFrameCommit {
  frame_seq : Int32
  flags : Int32
  cursor : CursorKind
  scene_acquired_ids : Array[Int32]
  scene_retired_ids : Array[Int32]
  display_frame_offset : Int32
  display_frame_bytes : Bytes
  display_frame : @locus.DisplayFrame
}

///|
/// Returns `true` when `FRAME_FLAG_IS_NOOP` is set.
pub fn DecodedFrameCommit::is_noop(self : DecodedFrameCommit) -> Bool {
  (self.flags & FRAME_FLAG_IS_NOOP) != 0
}

///|
/// Returns `true` when `FRAME_FLAG_HAS_DAMAGE` is set.
pub fn DecodedFrameCommit::has_damage(self : DecodedFrameCommit) -> Bool {
  (self.flags & FRAME_FLAG_HAS_DAMAGE) != 0
}

///|
/// Returns `true` when `FRAME_FLAG_HAS_OPS` is set.
pub fn DecodedFrameCommit::has_ops(self : DecodedFrameCommit) -> Bool {
  (self.flags & FRAME_FLAG_HAS_OPS) != 0
}

///|
/// Wire representation of synchronous text measurement scalar style and constraints.
#derive(Eq, Debug)
pub(all) struct TextMeasureQueryWire {
  font_weight : Int32
  font_style_tag : Int32
  wrap_mode_tag : Int32
  line_height_kind : Int32
  max_lines : Int32
  avail_width_kind : Int32
  avail_height_kind : Int32
  font_size : Double
  line_height_value : Double
  avail_width_value : Double
  avail_height_value : Double
}

///|
/// Wire representation of a synchronous text measurement result returned by the host.
#derive(Eq, Debug)
pub(all) struct TextMeasureResultWire {
  line_count : Int32
  shaped_text_id : Int32
  width : Double
  height : Double
  first_baseline : Double
  last_baseline : Double
}
