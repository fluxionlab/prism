///|
const STATUS_OK : Int32 = 0

///|
const ERR_INVALID_ARG : Int32 = -1

///|
const ERR_NO_VTABLE : Int32 = -2

///|
const ERR_INVALID_SESSION : Int32 = -3

///|
const ERR_SESSION_DISPOSED : Int32 = -4

///|
const ERR_TRUNCATED_HEADER : Int32 = -10

///|
const ERR_INVALID_MAGIC : Int32 = -11

///|
const ERR_UNSUPPORTED_VERSION : Int32 = -12

///|
const ERR_UNALIGNED_LENGTH : Int32 = -13

///|
const ERR_LENGTH_MISMATCH : Int32 = -14

///|
const ERR_TRUNCATED_PAYLOAD : Int32 = -15

///|
const ERR_INVALID_ENUM_TAG : Int32 = -16

///|
const ERR_INVALID_FLAGS : Int32 = -17

///|
const ERR_NON_ZERO_PADDING : Int32 = -18

///|
const ERR_NON_FINITE_FLOAT : Int32 = -19

///|
const ERR_INVALID_VALUE : Int32 = -20

///|
const ERR_NEGATIVE_COUNT : Int32 = -21

///|
const ERR_INVALID_SHAPED_TEXT_ID : Int32 = -22

///|
const ERR_EMBEDDED_DISPLAY_FRAME : Int32 = -23

///|
const ERR_TRAILING_BYTES : Int32 = -24

///|
const ERR_REENTRANCY : Int32 = -30

///|
const ERR_STALE_WINDOW : Int32 = -32

///|
const ERR_NO_PENDING_COMMIT : Int32 = -33

///|
const ERR_FRAME_SEQ_MISMATCH : Int32 = -34

///|
extern "C" fn stub_has_host_vtable() -> Int32 = "prism_stub_has_host_vtable"

///|
extern "C" fn stub_has_window_vtable() -> Int32 = "prism_stub_has_window_vtable"

///|
extern "C" fn stub_store_last_window_error(err_code : Int32) -> Unit = "prism_stub_store_last_window_error"

///|
#borrow(text, font_family, out_ints, out_doubles)
extern "C" fn stub_measure_text(
  session_id : Int32,
  text : String,
  font_family : String,
  font_weight : Int32,
  font_style_tag : Int32,
  wrap_mode_tag : Int32,
  line_height_kind : Int32,
  max_lines : Int32,
  avail_width_kind : Int32,
  avail_height_kind : Int32,
  font_size : Double,
  line_height_value : Double,
  avail_width_value : Double,
  avail_height_value : Double,
  out_ints : FixedArray[Int32],
  out_doubles : FixedArray[Double],
) -> Int32 = "prism_stub_measure_text"

///|
extern "C" fn stub_release_layout_text(
  session_id : Int32,
  shaped_text_id : Int32,
) -> Unit = "prism_stub_release_layout_text"

///|
#borrow(commit_bytes)
extern "C" fn stub_emit_frame_commit(
  session_id : Int32,
  commit_bytes : Bytes,
) -> Unit = "prism_stub_emit_frame_commit"

///|
#borrow(text, font_family, out_ints, out_doubles)
extern "C" fn stub_window_measure_text(
  window_handle : UInt64,
  text : String,
  font_family : String,
  font_weight : Int32,
  font_style_tag : Int32,
  wrap_mode_tag : Int32,
  line_height_kind : Int32,
  max_lines : Int32,
  avail_width_kind : Int32,
  avail_height_kind : Int32,
  font_size : Double,
  line_height_value : Double,
  avail_width_value : Double,
  avail_height_value : Double,
  out_ints : FixedArray[Int32],
  out_doubles : FixedArray[Double],
) -> Int32 = "prism_stub_window_measure_text"

///|
extern "C" fn stub_window_release_layout_text(
  window_handle : UInt64,
  shaped_text_id : Int32,
) -> Unit = "prism_stub_window_release_layout_text"

///|
#borrow(commit_bytes)
extern "C" fn stub_window_emit_frame_commit(
  window_handle : UInt64,
  commit_bytes : Bytes,
) -> Unit = "prism_stub_window_emit_frame_commit"

///|
extern "C" fn stub_store_diagnostics(
  delta_clean : Int32,
  layout_clean : Int32,
  scene_strictly_clean : Int32,
  router_strictly_clean : Int32,
  tracked_scene_shaped_texts : Int32,
  tracked_text_nodes : Int32,
  registered_node_cursors : Int32,
  registered_hooks : Int32,
  disposed : Int32,
  is_window_strictly_clean : Int32,
  is_strictly_clean : Int32,
) -> Unit = "prism_stub_store_diagnostics"

///|
extern "C" fn stub_store_frame_stats(
  frame_seq : Int32,
  layout_patches : Int32,
  layout_upserts : Int32,
  layout_removes : Int32,
  layout_visited_nodes : Int32,
  layout_cache_hits : Int32,
  text_measure_calls : Int32,
  scene_recomputed_nodes : Int32,
  damage_rect_count : Int32,
  op_count : Int32,
  is_noop : Int32,
  has_damage : Int32,
  has_ops : Int32,
  scene_acquired_count : Int32,
  scene_retired_count : Int32,
  cursor_kind : Int32,
  commit_bytes : Int32,
  damage_area : Double,
) -> Unit = "prism_stub_store_frame_stats"

///|
#borrow(text, out_units)
extern "C" fn stub_inspect_utf16(
  text : String,
  out_units : FixedArray[Int32],
  cap : Int32,
) -> Int32 = "prism_stub_inspect_utf16"

///|
priv struct NativeTextMeasurer {
  session_id : Int32
  out_ints : FixedArray[Int32]
  out_doubles : FixedArray[Double]
}

///|
fn NativeTextMeasurer::new(session_id : Int32) -> NativeTextMeasurer {
  {
    session_id,
    out_ints: FixedArray::make(2, 0),
    out_doubles: FixedArray::make(4, 0.0),
  }
}

///|
priv struct WindowTextMeasurer {
  window_handle : UInt64
  out_ints : FixedArray[Int32]
  out_doubles : FixedArray[Double]
}

///|
fn WindowTextMeasurer::new(window_handle : UInt64) -> WindowTextMeasurer {
  {
    window_handle,
    out_ints: FixedArray::make(2, 0),
    out_doubles: FixedArray::make(4, 0.0),
  }
}

///|
priv struct SpineRegistry {
  sessions : Map[Int32, (@app.AppSession, NativeTextMeasurer)]
  mut next_session_id : Int32
  desktop : @app.DesktopRuntime
  window_measurers : Map[UInt64, WindowTextMeasurer]
  mut in_host_callback : Bool
  mut last_destroyed_id : Int32
  mut last_destroyed_diag : @app.SessionDiagnostics?
  mut last_destroyed_stats : @app.FrameStats?
}

///|
let registry : SpineRegistry = {
  sessions: Map([]),
  next_session_id: 1,
  desktop: @app.DesktopRuntime::new(),
  window_measurers: Map([]),
  in_host_callback: false,
  last_destroyed_id: 0,
  last_destroyed_diag: None,
  last_destroyed_stats: None,
}

///|
fn bool_to_i32(b : Bool) -> Int32 {
  if b {
    1
  } else {
    0
  }
}

///|
fn is_valid_positive_double(v : Double) -> Bool {
  !v.is_nan() && !v.is_inf() && v > 0.0
}

///|
fn protocol_error_to_code(err : @wire.ProtocolError) -> Int32 {
  match err {
    TruncatedHeader => ERR_TRUNCATED_HEADER
    InvalidMagic(_) => ERR_INVALID_MAGIC
    UnsupportedVersion(_) => ERR_UNSUPPORTED_VERSION
    UnalignedLength(_) => ERR_UNALIGNED_LENGTH
    LengthMismatch(..) => ERR_LENGTH_MISMATCH
    TruncatedPayload(..) => ERR_TRUNCATED_PAYLOAD
    InvalidEnumTag(..) => ERR_INVALID_ENUM_TAG
    InvalidFlags(..) => ERR_INVALID_FLAGS
    NonZeroPadding(..) => ERR_NON_ZERO_PADDING
    NonFiniteFloat(..) => ERR_NON_FINITE_FLOAT
    InvalidValue(..) => ERR_INVALID_VALUE
    NegativeCount(..) => ERR_NEGATIVE_COUNT
    InvalidShapedTextId(..) => ERR_INVALID_SHAPED_TEXT_ID
    EmbeddedDisplayFrameError(_) => ERR_EMBEDDED_DISPLAY_FRAME
    TrailingBytes(..) => ERR_TRAILING_BYTES
  }
}

///|
fn window_error_to_code(err : @app.WindowError) -> Int32 {
  match err {
    StaleWindowHandle => ERR_STALE_WINDOW
    InvalidAppKind(_) => ERR_INVALID_ARG
    InvalidDimensions => ERR_INVALID_ARG
    Protocol(pe) => protocol_error_to_code(pe)
    FrameAck(SessionDisposed) => ERR_SESSION_DISPOSED
    FrameAck(NoPendingCommit) => ERR_NO_PENDING_COMMIT
    FrameAck(FrameSeqMismatch(..)) => ERR_FRAME_SEQ_MISMATCH
  }
}

///|
fn encode_available_space(space : @layout.AvailableSpace) -> (Int32, Double) {
  match space {
    Definite(v) => (0, v)
    MinContent => (1, 0.0)
    MaxContent => (2, 0.0)
  }
}

///|
fn encode_line_height(lh : @layout.LineHeight) -> (Int32, Double) {
  match lh {
    Normal => (0, 0.0)
    Multiple(m) => (1, m)
    Px(px) => (2, px)
  }
}

///|
fn encode_font_style(style : @layout.FontStyle) -> Int32 {
  match style {
    Normal => 0
    Italic => 1
  }
}

///|
fn encode_text_wrap(wrap : @layout.TextWrap) -> Int32 {
  match wrap {
    Wrap => 0
    NoWrap => 1
    BreakWord => 2
  }
}

///|
impl @layout.TextMeasurer for NativeTextMeasurer with fn measure(
  self,
  text,
  style,
  available_width,
  available_height,
) {
  let (lh_kind, lh_val) = encode_line_height(style.line_height())
  let (aw_kind, aw_val) = encode_available_space(available_width)
  let (ah_kind, ah_val) = encode_available_space(available_height)
  let max_lines = match style.max_lines() {
    Some(n) => if n > 0 { n } else { 0 }
    None => 0
  }
  registry.in_host_callback = true
  let rc = stub_measure_text(
    self.session_id,
    text,
    style.font_family(),
    style.font_weight().value(),
    encode_font_style(style.font_style()),
    encode_text_wrap(style.wrap()),
    lh_kind,
    max_lines,
    aw_kind,
    ah_kind,
    style.font_size(),
    lh_val,
    aw_val,
    ah_val,
    self.out_ints,
    self.out_doubles,
  )
  registry.in_host_callback = false
  if rc != STATUS_OK {
    return @layout.TextMeasureResult::empty()
  }
  let line_count = self.out_ints[0]
  let raw_id = self.out_ints[1]
  let shaped_text_id = if raw_id >= @wire.SHAPED_TEXT_ID_MIN {
    @layout.ShapedTextId::from_u64(raw_id.to_uint64())
  } else {
    @layout.ShapedTextId::none()
  }
  @layout.TextMeasureResult::new(
    size=@layout.Size::new(self.out_doubles[0], self.out_doubles[1]),
    first_baseline=self.out_doubles[2],
    last_baseline=self.out_doubles[3],
    line_count~,
    shaped_text_id~,
  )
}

///|
impl @layout.TextMeasurer for NativeTextMeasurer with fn release(self, id) {
  let raw_u64 = id.to_u64()
  if raw_u64 == 0UL || raw_u64 > 2147483647UL {
    return
  }
  registry.in_host_callback = true
  stub_release_layout_text(self.session_id, raw_u64.to_int())
  registry.in_host_callback = false
}

///|
fn emit_commit_guarded(session_id : Int32, commit_bytes : Bytes) -> Unit {
  registry.in_host_callback = true
  stub_emit_frame_commit(session_id, commit_bytes)
  registry.in_host_callback = false
}

///|
impl @layout.TextMeasurer for WindowTextMeasurer with fn measure(
  self,
  text,
  style,
  available_width,
  available_height,
) {
  let (lh_kind, lh_val) = encode_line_height(style.line_height())
  let (aw_kind, aw_val) = encode_available_space(available_width)
  let (ah_kind, ah_val) = encode_available_space(available_height)
  let max_lines = match style.max_lines() {
    Some(n) => if n > 0 { n } else { 0 }
    None => 0
  }
  registry.in_host_callback = true
  let rc = stub_window_measure_text(
    self.window_handle,
    text,
    style.font_family(),
    style.font_weight().value(),
    encode_font_style(style.font_style()),
    encode_text_wrap(style.wrap()),
    lh_kind,
    max_lines,
    aw_kind,
    ah_kind,
    style.font_size(),
    lh_val,
    aw_val,
    ah_val,
    self.out_ints,
    self.out_doubles,
  )
  registry.in_host_callback = false
  if rc != STATUS_OK {
    return @layout.TextMeasureResult::empty()
  }
  let line_count = self.out_ints[0]
  let raw_id = self.out_ints[1]
  let shaped_text_id = if raw_id >= @wire.SHAPED_TEXT_ID_MIN {
    @layout.ShapedTextId::from_u64(raw_id.to_uint64())
  } else {
    @layout.ShapedTextId::none()
  }
  @layout.TextMeasureResult::new(
    size=@layout.Size::new(self.out_doubles[0], self.out_doubles[1]),
    first_baseline=self.out_doubles[2],
    last_baseline=self.out_doubles[3],
    line_count~,
    shaped_text_id~,
  )
}

///|
impl @layout.TextMeasurer for WindowTextMeasurer with fn release(self, id) {
  let raw_u64 = id.to_u64()
  if raw_u64 == 0UL || raw_u64 > 2147483647UL {
    return
  }
  registry.in_host_callback = true
  stub_window_release_layout_text(self.window_handle, raw_u64.to_int())
  registry.in_host_callback = false
}

///|
fn emit_window_commit_guarded(
  window_handle : UInt64,
  commit_bytes : Bytes,
) -> Unit {
  registry.in_host_callback = true
  stub_window_emit_frame_commit(window_handle, commit_bytes)
  registry.in_host_callback = false
}

///|
fn alloc_session_id() -> Int32 {
  let mut id = registry.next_session_id
  while id <= 0 || registry.sessions.contains(id) {
    id = if id == 2147483647 { 1 } else { id + 1 }
  }
  registry.next_session_id = if id == 2147483647 { 1 } else { id + 1 }
  id
}

///|
fn utf16_probe_root(ctx : @app.ViewCtx) -> Unit {
  ignore(
    @app.box(ctx)
    ..style(
      @layout.flex_column()
      .with_size(
        @layout.px(ctx.viewport_width()),
        @layout.px(ctx.viewport_height()),
      )
      .with_padding(@layout.edges_uniform(8.0)),
    )
    ..children(body => ignore(@app.static_text(body, "A\u{0000}😀"))),
  )
}

///|
fn store_diag_record(diag : @app.SessionDiagnostics) -> Unit {
  stub_store_diagnostics(
    bool_to_i32(diag.delta_clean),
    bool_to_i32(diag.layout_clean),
    bool_to_i32(diag.scene_strictly_clean),
    bool_to_i32(diag.router_strictly_clean),
    diag.tracked_scene_shaped_texts,
    diag.tracked_text_nodes,
    diag.registered_node_cursors,
    diag.registered_hooks,
    bool_to_i32(diag.disposed),
    bool_to_i32(diag.is_window_strictly_clean()),
    bool_to_i32(diag.is_strictly_clean()),
  )
}

///|
fn store_stats_record(stats : @app.FrameStats) -> Unit {
  stub_store_frame_stats(
    stats.frame_seq,
    stats.layout_patches,
    stats.layout_upserts,
    stats.layout_removes,
    stats.layout_visited_nodes,
    stats.layout_cache_hits,
    stats.text_measure_calls,
    stats.scene_recomputed_nodes,
    stats.damage_rect_count,
    stats.op_count,
    bool_to_i32(stats.is_noop),
    bool_to_i32(stats.has_damage),
    bool_to_i32(stats.has_ops),
    stats.scene_acquired_count,
    stats.scene_retired_count,
    stats.cursor.to_tag(),
    stats.commit_bytes,
    stats.damage_area,
  )
}

///|
/// Creates a native desktop session for built-in business root `app_kind`
/// (`0 = counter_app_root`, `1 = toggle_banner_root`). Returns positive
/// `session_id` on success, or negative `PRISM_ERR_*` on failure.
#export_name("prism_spine_create")
pub fn spine_create(
  app_kind : Int32,
  width : Double,
  height : Double,
  scale_factor : Double,
) -> Int32 {
  if registry.in_host_callback {
    return ERR_REENTRANCY
  }
  if !is_valid_positive_double(width) ||
    !is_valid_positive_double(height) ||
    !is_valid_positive_double(scale_factor) {
    return ERR_INVALID_ARG
  }
  if stub_has_host_vtable() == 0 {
    return ERR_NO_VTABLE
  }
  if app_kind != @app.APP_KIND_COUNTER &&
    app_kind != @app.APP_KIND_TOGGLE_BANNER {
    return ERR_INVALID_ARG
  }
  match @app.AppSession::new_by_kind(app_kind, width~, height~, scale_factor~) {
    Some(session) => {
      let id = alloc_session_id()
      registry.sessions.set(id, (session, NativeTextMeasurer::new(id)))
      id
    }
    None => ERR_INVALID_ARG
  }
}

///|
/// Creates a native session mounting a UTF-16 probe root containing `"A\u{0000}😀"`
/// to verify embedded NUL and surrogate-pair pass-through across `#borrow` FFI.
#export_name("prism_spine_create_utf16_probe")
pub fn spine_create_utf16_probe(
  width : Double,
  height : Double,
  scale_factor : Double,
) -> Int32 {
  if registry.in_host_callback {
    return ERR_REENTRANCY
  }
  if !is_valid_positive_double(width) ||
    !is_valid_positive_double(height) ||
    !is_valid_positive_double(scale_factor) {
    return ERR_INVALID_ARG
  }
  if stub_has_host_vtable() == 0 {
    return ERR_NO_VTABLE
  }
  let session = @app.AppSession::new(
    utf16_probe_root,
    width~,
    height~,
    scale_factor~,
  )
  let id = alloc_session_id()
  registry.sessions.set(id, (session, NativeTextMeasurer::new(id)))
  id
}

///|
/// Renders one incremental frame for `session_id` and synchronously emits the
/// encoded `FrameCommit` buffer through the registered host vtable.
#export_name("prism_spine_render_frame")
pub fn spine_render_frame(session_id : Int32) -> Int32 {
  if registry.in_host_callback {
    return ERR_REENTRANCY
  }
  if stub_has_host_vtable() == 0 {
    return ERR_NO_VTABLE
  }
  match registry.sessions.get(session_id) {
    None => ERR_INVALID_SESSION
    Some((session, measurer)) => {
      if session.is_disposed() {
        return ERR_SESSION_DISPOSED
      }
      let commit_bytes = session.render_frame_wire(measurer)
      emit_commit_guarded(session_id, commit_bytes)
      if !session.is_disposed() {
        ignore(session.ack_frame(session.last_stats().frame_seq))
      }
      STATUS_OK
    }
  }
}

///|
/// Decodes and dispatches an uplink 56-byte `HostEvent` wire buffer for
/// `session_id`. Parameter `event_bytes` is borrowed (`#borrow`): the C caller
/// owns the `moonbit_make_bytes_raw` buffer and must call `moonbit_decref`
/// after this call returns (including on all error returns).
#export_name("prism_spine_dispatch_event_wire")
#borrow(event_bytes)
pub fn spine_dispatch_event_wire(
  session_id : Int32,
  event_bytes : Bytes,
) -> Int32 {
  if registry.in_host_callback {
    return ERR_REENTRANCY
  }
  if stub_has_host_vtable() == 0 {
    return ERR_NO_VTABLE
  }
  match registry.sessions.get(session_id) {
    None => ERR_INVALID_SESSION
    Some((session, measurer)) => {
      if session.is_disposed() {
        return ERR_SESSION_DISPOSED
      }
      match session.dispatch_event_wire(event_bytes, measurer) {
        Ok(commit_bytes) => {
          emit_commit_guarded(session_id, commit_bytes)
          if !session.is_disposed() {
            ignore(session.ack_frame(session.last_stats().frame_seq))
          }
          STATUS_OK
        }
        Err(err) => protocol_error_to_code(err)
      }
    }
  }
}

///|
/// Performs strict no-next-frame teardown for `session_id` (if not already
/// disposed via `HostEvent::Close`), emits the final retired-IDs `FrameCommit`,
/// snapshots diagnostics & stats for post-destroy inspection, and removes the
/// session from the live table so `prism_spine_active_session_count()` returns
/// to baseline.
#export_name("prism_spine_destroy")
pub fn spine_destroy(session_id : Int32) -> Int32 {
  if registry.in_host_callback {
    return ERR_REENTRANCY
  }
  match registry.sessions.get(session_id) {
    None => ERR_INVALID_SESSION
    Some((session, measurer)) => {
      if !session.is_disposed() {
        let commit_bytes = session.destroy_wire(measurer)
        emit_commit_guarded(session_id, commit_bytes)
      }
      registry.last_destroyed_id = session_id
      registry.last_destroyed_diag = Some(session.diagnostics())
      registry.last_destroyed_stats = Some(session.last_stats())
      registry.sessions.remove(session_id)
      STATUS_OK
    }
  }
}

///|
/// Snapshots `SessionDiagnostics` for `session_id` (live or most recently
/// destroyed) into the C stub readback buffer.
#export_name("prism_spine_query_diagnostics")
pub fn spine_query_diagnostics(session_id : Int32) -> Int32 {
  match registry.sessions.get(session_id) {
    Some((session, _)) => {
      store_diag_record(session.diagnostics())
      STATUS_OK
    }
    None =>
      if registry.last_destroyed_id == session_id {
        match registry.last_destroyed_diag {
          Some(diag) => {
            store_diag_record(diag)
            STATUS_OK
          }
          None => ERR_INVALID_SESSION
        }
      } else {
        ERR_INVALID_SESSION
      }
  }
}

///|
/// Snapshots `FrameStats` for `session_id` (live or most recently destroyed)
/// into the C stub readback buffer.
#export_name("prism_spine_query_last_stats")
pub fn spine_query_last_stats(session_id : Int32) -> Int32 {
  match registry.sessions.get(session_id) {
    Some((session, _)) => {
      store_stats_record(session.last_stats())
      STATUS_OK
    }
    None =>
      if registry.last_destroyed_id == session_id {
        match registry.last_destroyed_stats {
          Some(stats) => {
            store_stats_record(stats)
            STATUS_OK
          }
          None => ERR_INVALID_SESSION
        }
      } else {
        ERR_INVALID_SESSION
      }
  }
}

///|
/// Returns the number of currently active sessions in the native registry.
#export_name("prism_spine_active_session_count")
pub fn spine_active_session_count() -> Int32 {
  registry.sessions.length()
}

///|
/// Creates a multi-window generational desktop window on the single shared
/// `@delta.Runtime` for built-in business root `app_kind` (`0..3`).
/// Returns packed 64-bit `WindowHandle` (`((host_generation << 32) | window_id)`)
/// on success, or `0UL` on failure (with exact `PRISM_ERR_*` stored for
/// `prism_spine_last_window_error()`).
#export_name("prism_window_create")
pub fn window_create(
  app_kind : Int32,
  width : Double,
  height : Double,
  scale_factor : Double,
) -> UInt64 {
  if registry.in_host_callback {
    stub_store_last_window_error(ERR_REENTRANCY)
    return 0UL
  }
  if !is_valid_positive_double(width) ||
    !is_valid_positive_double(height) ||
    !is_valid_positive_double(scale_factor) {
    stub_store_last_window_error(ERR_INVALID_ARG)
    return 0UL
  }
  if stub_has_window_vtable() == 0 {
    stub_store_last_window_error(ERR_NO_VTABLE)
    return 0UL
  }
  match
    registry.desktop.create_window_by_kind(
      app_kind,
      width~,
      height~,
      scale_factor~,
    ) {
    Ok(handle) => {
      let raw = handle.to_u64()
      registry.window_measurers.set(raw, WindowTextMeasurer::new(raw))
      stub_store_last_window_error(STATUS_OK)
      raw
    }
    Err(err) => {
      stub_store_last_window_error(window_error_to_code(err))
      0UL
    }
  }
}

///|
/// Creates a multi-window UTF-16 probe window mounting `"A\u{0000}😀"` on the
/// single shared `@delta.Runtime`. Returns packed 64-bit `WindowHandle` or `0UL`.
#export_name("prism_window_create_utf16_probe")
pub fn window_create_utf16_probe(
  width : Double,
  height : Double,
  scale_factor : Double,
) -> UInt64 {
  if registry.in_host_callback {
    stub_store_last_window_error(ERR_REENTRANCY)
    return 0UL
  }
  if !is_valid_positive_double(width) ||
    !is_valid_positive_double(height) ||
    !is_valid_positive_double(scale_factor) {
    stub_store_last_window_error(ERR_INVALID_ARG)
    return 0UL
  }
  if stub_has_window_vtable() == 0 {
    stub_store_last_window_error(ERR_NO_VTABLE)
    return 0UL
  }
  match
    registry.desktop.create_window(
      utf16_probe_root,
      width~,
      height~,
      scale_factor~,
    ) {
    Ok(handle) => {
      let raw = handle.to_u64()
      registry.window_measurers.set(raw, WindowTextMeasurer::new(raw))
      stub_store_last_window_error(STATUS_OK)
      raw
    }
    Err(err) => {
      stub_store_last_window_error(window_error_to_code(err))
      0UL
    }
  }
}

///|
/// Renders one candidate `FrameCommit` for `window_handle` and delivers it via
/// the v2 window callback table WITHOUT advancing `host_confirmed_ids` (host must
/// explicitly call `prism_window_ack_frame` or `prism_window_reject_frame` after
/// `on_frame_commit` returns).
#export_name("prism_window_render_frame")
pub fn window_render_frame(window_handle : UInt64) -> Int32 {
  if registry.in_host_callback {
    return ERR_REENTRANCY
  }
  if stub_has_window_vtable() == 0 {
    return ERR_NO_VTABLE
  }
  let handle = match @wire.WindowHandle::from_u64(window_handle) {
    Some(h) => h
    None => return ERR_STALE_WINDOW
  }
  let measurer = match registry.window_measurers.get(window_handle) {
    Some(m) => m
    None => return ERR_STALE_WINDOW
  }
  match registry.desktop.render_frame_wire(handle, measurer) {
    Ok(commit_bytes) => {
      emit_window_commit_guarded(window_handle, commit_bytes)
      STATUS_OK
    }
    Err(err) => window_error_to_code(err)
  }
}

///|
/// Strictly decodes and dispatches a 56-byte uplink `HostEvent` wire buffer to
/// `window_handle` (`#borrow(event_bytes)`). Never implicitly acknowledges the
/// emitted candidate commit. `HostEvent::Close` tears down the window immediately.
#export_name("prism_window_dispatch_event_wire")
#borrow(event_bytes)
pub fn window_dispatch_event_wire(
  window_handle : UInt64,
  event_bytes : Bytes,
) -> Int32 {
  if registry.in_host_callback {
    return ERR_REENTRANCY
  }
  if stub_has_window_vtable() == 0 {
    return ERR_NO_VTABLE
  }
  let handle = match @wire.WindowHandle::from_u64(window_handle) {
    Some(h) => h
    None => return ERR_STALE_WINDOW
  }
  let measurer = match registry.window_measurers.get(window_handle) {
    Some(m) => m
    None => return ERR_STALE_WINDOW
  }
  match registry.desktop.dispatch_event_wire(handle, event_bytes, measurer) {
    Ok(commit_bytes) => {
      if !registry.desktop.is_window_alive(handle) {
        registry.window_measurers.remove(window_handle)
      }
      emit_window_commit_guarded(window_handle, commit_bytes)
      STATUS_OK
    }
    Err(err) => window_error_to_code(err)
  }
}

///|
/// Explicitly confirms candidate `frame_seq` for `window_handle`, advancing its
/// `host_confirmed_ids` baseline.
#export_name("prism_window_ack_frame")
pub fn window_ack_frame(window_handle : UInt64, frame_seq : Int32) -> Int32 {
  if registry.in_host_callback {
    return ERR_REENTRANCY
  }
  let handle = match @wire.WindowHandle::from_u64(window_handle) {
    Some(h) => h
    None => return ERR_STALE_WINDOW
  }
  match registry.desktop.ack_frame(handle, frame_seq) {
    Ok(_) => STATUS_OK
    Err(err) => window_error_to_code(err)
  }
}

///|
/// Explicitly rejects candidate `frame_seq` for `window_handle`, keeping its
/// `host_confirmed_ids` baseline unchanged and marking the full viewport dirty.
#export_name("prism_window_reject_frame")
pub fn window_reject_frame(window_handle : UInt64, frame_seq : Int32) -> Int32 {
  if registry.in_host_callback {
    return ERR_REENTRANCY
  }
  let handle = match @wire.WindowHandle::from_u64(window_handle) {
    Some(h) => h
    None => return ERR_STALE_WINDOW
  }
  match registry.desktop.reject_frame(handle, frame_seq) {
    Ok(_) => STATUS_OK
    Err(err) => window_error_to_code(err)
  }
}

///|
/// Invokes the single authoritative `AppSession::on_surface_lost()` state
/// transition on `window_handle` without immediately emitting a frame.
#export_name("prism_window_surface_lost")
pub fn window_surface_lost(window_handle : UInt64) -> Int32 {
  if registry.in_host_callback {
    return ERR_REENTRANCY
  }
  let handle = match @wire.WindowHandle::from_u64(window_handle) {
    Some(h) => h
    None => return ERR_STALE_WINDOW
  }
  match registry.desktop.on_surface_lost(handle) {
    Ok(_) => STATUS_OK
    Err(err) => window_error_to_code(err)
  }
}

///|
/// Performs immediate no-next-frame teardown for `window_handle`, bumps slot
/// generation (preventing ABA reuse), and emits the teardown `FrameCommit`.
#export_name("prism_window_destroy")
pub fn window_destroy(window_handle : UInt64) -> Int32 {
  if registry.in_host_callback {
    return ERR_REENTRANCY
  }
  let handle = match @wire.WindowHandle::from_u64(window_handle) {
    Some(h) => h
    None => return ERR_STALE_WINDOW
  }
  let measurer = match registry.window_measurers.get(window_handle) {
    Some(m) => m
    None => return ERR_STALE_WINDOW
  }
  match registry.desktop.destroy_window_wire(handle, measurer) {
    Ok(commit_bytes) => {
      registry.window_measurers.remove(window_handle)
      emit_window_commit_guarded(window_handle, commit_bytes)
      STATUS_OK
    }
    Err(err) => window_error_to_code(err)
  }
}

///|
/// Snapshots `SessionDiagnostics` for a live or most-recently-destroyed window
/// handle into the C stub readback buffer (distinguishing `is_window_strictly_clean`
/// from shared-runtime `delta_clean` / `is_strictly_clean`).
#export_name("prism_window_query_diagnostics")
pub fn window_query_diagnostics(window_handle : UInt64) -> Int32 {
  if registry.in_host_callback {
    return ERR_REENTRANCY
  }
  let handle = match @wire.WindowHandle::from_u64(window_handle) {
    Some(h) => h
    None => return ERR_STALE_WINDOW
  }
  match registry.desktop.query_diagnostics(handle) {
    Ok(diag) => {
      store_diag_record(diag)
      STATUS_OK
    }
    Err(err) => window_error_to_code(err)
  }
}

///|
/// Snapshots `FrameStats` for a live or most-recently-destroyed window handle
/// into the C stub readback buffer.
#export_name("prism_window_query_last_stats")
pub fn window_query_last_stats(window_handle : UInt64) -> Int32 {
  if registry.in_host_callback {
    return ERR_REENTRANCY
  }
  let handle = match @wire.WindowHandle::from_u64(window_handle) {
    Some(h) => h
    None => return ERR_STALE_WINDOW
  }
  match registry.desktop.query_last_stats(handle) {
    Ok(stats) => {
      store_stats_record(stats)
      STATUS_OK
    }
    Err(err) => window_error_to_code(err)
  }
}

///|
/// Returns the number of currently active windows on the shared `DesktopRuntime`.
#export_name("prism_window_active_count")
pub fn window_active_count() -> Int32 {
  registry.desktop.active_window_count()
}

///|
/// Returns `1` iff zero windows remain active and the shared `@delta.Runtime`
/// reports `is_clean() == true`; `0` otherwise.
#export_name("prism_runtime_is_clean")
pub fn runtime_is_clean() -> Int32 {
  bool_to_i32(registry.desktop.is_runtime_clean())
}

///|
/// Inspects UTF-16 code units of `text` via `#borrow` into `spine_stub.c`.
pub fn inspect_utf16_units(text : String) -> Array[Int32] {
  let len = text.length()
  let buf = FixedArray::make(len, 0)
  let actual = stub_inspect_utf16(text, buf, len)
  let out : Array[Int32] = []
  for i = 0; i < actual; i = i + 1 {
    out.push(buf[i])
  }
  out
}
