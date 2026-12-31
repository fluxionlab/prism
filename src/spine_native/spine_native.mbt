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
const ERR_POOL_VIOLATION : Int32 = -31

///|
const ERR_STALE_WINDOW : Int32 = -32

///|
const ERR_NO_PENDING_COMMIT : Int32 = -33

///|
const ERR_FRAME_SEQ_MISMATCH : Int32 = -34

///|
const ERR_NOT_AVAILABLE : Int32 = -37

///|
const ERR_BUFFER_TOO_SMALL : Int32 = -38

///|
const PLATFORM_TAG_MACOS : Int32 = 0

///|
const PLATFORM_TAG_WINDOWS : Int32 = 1

///|
extern "C" fn stub_has_host_vtable() -> Int32 = "prism_stub_has_host_vtable"

///|
extern "C" fn stub_has_window_vtable() -> Int32 = "prism_stub_has_window_vtable"

///|
extern "C" fn stub_has_window_overlay_vtable() -> Int32 = "prism_stub_has_window_overlay_vtable"

///|
extern "C" fn stub_request_frame(window_handle : UInt64) -> Int32 = "prism_stub_request_frame"

///|
#borrow(title)
extern "C" fn stub_window_request_open_window(
  window_handle : UInt64,
  app_kind : Int32,
  width : Double,
  height : Double,
  title : String,
  flags : Int32,
  spawn_token : UInt64,
) -> Int32 = "prism_stub_window_request_open_window"

///|
extern "C" fn stub_window_request_raise_window(
  window_handle : UInt64,
  target_window_handle : UInt64,
) -> Int32 = "prism_stub_window_request_raise_window"

///|
extern "C" fn stub_window_request_focus_native_slot(
  window_handle : UInt64,
  slot_id : Int32,
) -> Int32 = "prism_stub_window_request_focus_native_slot"

///|
extern "C" fn stub_window_request_open_child_popup(
  window_handle : UInt64,
  popup_id : Int32,
  x : Double,
  y : Double,
  width : Double,
  height : Double,
  flags : Int32,
) -> Int32 = "prism_stub_window_request_open_child_popup"

///|
extern "C" fn stub_window_request_update_child_popup_frame(
  window_handle : UInt64,
  popup_id : Int32,
  x : Double,
  y : Double,
  width : Double,
  height : Double,
  visible : Int32,
) -> Int32 = "prism_stub_window_request_update_child_popup_frame"

///|
#borrow(title)
extern "C" fn stub_window_request_set_window_title(
  window_handle : UInt64,
  title : String,
) -> Int32 = "prism_stub_window_request_set_window_title"

///|
extern "C" fn stub_window_request_close_window(
  window_handle : UInt64,
  force : Int32,
) -> Int32 = "prism_stub_window_request_close_window"

///|
extern "C" fn stub_window_request_set_window_appearance(
  window_handle : UInt64,
  appearance_tag : Int32,
) -> Int32 = "prism_stub_window_request_set_window_appearance"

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
#borrow(update_bytes)
extern "C" fn stub_window_emit_a11y_update(
  window_handle : UInt64,
  update_bytes : Bytes,
) -> Unit = "prism_stub_window_emit_a11y_update"

///|
#borrow(update_bytes)
extern "C" fn stub_window_emit_menu_update(
  window_handle : UInt64,
  update_bytes : Bytes,
) -> Unit = "prism_stub_window_emit_menu_update"

///|
#borrow(update_bytes)
extern "C" fn stub_window_emit_image_update(
  window_handle : UInt64,
  update_bytes : Bytes,
) -> Unit = "prism_stub_window_emit_image_update"

///|
#borrow(commit_bytes)
extern "C" fn stub_window_emit_overlay_frame_commit(
  window_handle : UInt64,
  commit_bytes : Bytes,
) -> Unit = "prism_stub_window_emit_overlay_frame_commit"

///|
#borrow(update_bytes)
extern "C" fn stub_window_emit_native_slot_update(
  window_handle : UInt64,
  update_bytes : Bytes,
) -> Unit = "prism_stub_window_emit_native_slot_update"

///|
#borrow(out_rect_doubles)
extern "C" fn stub_window_caret_rect(
  window_handle : UInt64,
  shaped_text_id : Int32,
  utf16_offset : Int32,
  out_rect_doubles : FixedArray[Double],
) -> Int32 = "prism_stub_window_caret_rect"

///|
#borrow(out_rects_doubles, out_count)
extern "C" fn stub_window_selection_rects(
  window_handle : UInt64,
  shaped_text_id : Int32,
  start_utf16 : Int32,
  end_utf16 : Int32,
  out_rects_doubles : FixedArray[Double],
  out_count : FixedArray[Int32],
) -> Int32 = "prism_stub_window_selection_rects"

///|
#borrow(out_ints)
extern "C" fn stub_window_hit_test_point(
  window_handle : UInt64,
  shaped_text_id : Int32,
  local_x : Double,
  local_y : Double,
  out_ints : FixedArray[Int32],
) -> Int32 = "prism_stub_window_hit_test_point"

///|
#borrow(text)
extern "C" fn stub_window_clipboard_write_utf16(
  window_handle : UInt64,
  text : String,
) -> Int32 = "prism_stub_window_clipboard_write_utf16"

///|
#borrow(out_units, out_len)
extern "C" fn stub_window_clipboard_read_utf16(
  window_handle : UInt64,
  out_units : FixedArray[Int32],
  out_len : FixedArray[Int32],
) -> Int32 = "prism_stub_window_clipboard_read_utf16"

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
  focus_clean : Int32,
  registered_editors : Int32,
  a11y_clean : Int32,
  shell_clean : Int32,
) -> Unit = "prism_stub_store_diagnostics"

///|
#borrow(focused_key)
extern "C" fn stub_store_interaction_state(
  has_pointer_capture : Int32,
  captured_pointer_id : Int32,
  cursor_kind : Int32,
  has_focused_editor : Int32,
  has_marked_text : Int32,
  marked_start : Int32,
  marked_len : Int32,
  selected_start : Int32,
  selected_len : Int32,
  ime_candidate_valid : Int32,
  trap_depth : Int32,
  rect_x : Double,
  rect_y : Double,
  rect_w : Double,
  rect_h : Double,
  focused_key : String,
  has_focused_readonly_editor : Int32,
  focused_editor_can_redo : Int32,
) -> Unit = "prism_stub_store_interaction_state"

///|
extern "C" fn stub_store_ime_rect(
  valid : Int32,
  actual_start : Int32,
  actual_len : Int32,
  rect_x : Double,
  rect_y : Double,
  rect_w : Double,
  rect_h : Double,
) -> Unit = "prism_stub_store_ime_rect"

///|
#borrow(text)
extern "C" fn stub_store_ime_substring(
  valid : Int32,
  actual_start : Int32,
  actual_len : Int32,
  text : String,
) -> Unit = "prism_stub_store_ime_substring"

///|
#borrow(ints, doubles, focused_key, editor_text, editor_committed_text, editor_marked_text, last_menu_action, last_drop_zone)
extern "C" fn stub_store_workspace_snapshot(
  ints : FixedArray[Int32],
  doubles : FixedArray[Double],
  focused_key : String,
  editor_text : String,
  editor_committed_text : String,
  editor_marked_text : String,
  last_menu_action : String,
  last_drop_zone : String,
) -> Unit = "prism_stub_store_workspace_snapshot"

///|
#borrow(dropped_text)
extern "C" fn stub_store_drag_feedback(
  drag_active : Int32,
  drop_effect : Int32,
  active_target_id : Int32,
  last_drop_accepted : Int32,
  last_drop_effect : Int32,
  last_drop_target_id : Int32,
  dropped_path_count : Int32,
  dropped_text : String,
) -> Unit = "prism_stub_store_drag_feedback"

///|
#borrow(path)
extern "C" fn stub_append_dropped_path(path : String) -> Unit = "prism_stub_append_dropped_path"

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
#borrow(title)
extern "C" fn stub_store_initial_window_config(
  has_config : Int32,
  platform_tag : Int32,
  window_mode : Int32,
  appearance : Int32,
  vsync_coalescing : Int32,
  caret_blink_ms : Int32,
  width : Double,
  height : Double,
  scale_factor : Double,
  min_width : Double,
  min_height : Double,
  max_width : Double,
  max_height : Double,
  title : String,
) -> Unit = "prism_stub_store_initial_window_config"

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
  query_rect_doubles : FixedArray[Double]
  query_sel_doubles : FixedArray[Double]
  query_out_ints : FixedArray[Int32]
}

///|
fn WindowTextMeasurer::new(window_handle : UInt64) -> WindowTextMeasurer {
  {
    window_handle,
    out_ints: FixedArray::make(2, 0),
    out_doubles: FixedArray::make(4, 0.0),
    query_rect_doubles: FixedArray::make(4, 0.0),
    query_sel_doubles: FixedArray::make(256, 0.0),
    query_out_ints: FixedArray::make(3, 0),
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
  mut initial_window_config : @app.WindowConfig?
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
  initial_window_config: None,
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
    Image(SessionDisposed) => ERR_SESSION_DISPOSED
    Image(DuplicateImageId(_))
    | Image(UnknownImageId(_))
    | Image(PoolExhausted) => ERR_POOL_VIOLATION
    Image(_) => ERR_INVALID_ARG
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
  let prev = registry.in_host_callback
  registry.in_host_callback = true
  stub_window_emit_frame_commit(window_handle, commit_bytes)
  registry.in_host_callback = prev
}

///|
fn emit_window_a11y_guarded(
  window_handle : UInt64,
  handle : @wire.WindowHandle,
) -> Unit {
  match registry.desktop.take_pending_a11y_update_wire(handle) {
    Ok(Some(a11y_bytes)) => {
      let prev = registry.in_host_callback
      registry.in_host_callback = true
      stub_window_emit_a11y_update(window_handle, a11y_bytes)
      registry.in_host_callback = prev
    }
    _ => ()
  }
}

///|
fn emit_window_menu_guarded(
  window_handle : UInt64,
  handle : @wire.WindowHandle,
) -> Unit {
  match registry.desktop.take_pending_menu_update_wire(handle) {
    Ok(Some(menu_bytes)) => {
      let prev = registry.in_host_callback
      registry.in_host_callback = true
      stub_window_emit_menu_update(window_handle, menu_bytes)
      registry.in_host_callback = prev
    }
    _ => ()
  }
}

///|
fn emit_window_image_guarded(
  window_handle : UInt64,
  handle : @wire.WindowHandle,
) -> Unit {
  match registry.desktop.take_pending_image_update_wire(handle) {
    Ok(Some(image_bytes)) => {
      let prev = registry.in_host_callback
      registry.in_host_callback = true
      stub_window_emit_image_update(window_handle, image_bytes)
      registry.in_host_callback = prev
    }
    _ => ()
  }
}

///|
fn emit_window_overlay_commit_guarded(
  window_handle : UInt64,
  handle : @wire.WindowHandle,
) -> Unit {
  match registry.desktop.take_pending_overlay_commit_wire(handle) {
    Ok(Some(overlay_bytes)) => {
      let prev = registry.in_host_callback
      registry.in_host_callback = true
      stub_window_emit_overlay_frame_commit(window_handle, overlay_bytes)
      registry.in_host_callback = prev
    }
    _ => ()
  }
}

///|
fn emit_window_native_slot_guarded(
  window_handle : UInt64,
  handle : @wire.WindowHandle,
) -> Unit {
  match registry.desktop.take_pending_native_slot_update_wire(handle) {
    Ok(Some(slot_bytes)) => {
      let prev = registry.in_host_callback
      registry.in_host_callback = true
      stub_window_emit_native_slot_update(window_handle, slot_bytes)
      registry.in_host_callback = prev
    }
    _ => ()
  }
}

///|
fn utf16_units_to_string(units : FixedArray[Int32], len : Int32) -> String {
  if len <= 0 {
    return ""
  }
  let buf = Buffer(capacity=len * 2)
  for i = 0; i < len; i = i + 1 {
    let u = units[i] & 0xFFFF
    buf.write_byte((u & 0xFF).to_byte())
    buf.write_byte(((u >> 8) & 0xFF).to_byte())
  }
  buf.to_bytes().to_unchecked_string(offset=0, len=len * 2)
}

///|
impl @layout.TextLayoutQuery for WindowTextMeasurer with fn caret_rect(
  self,
  id,
  utf16_offset,
) {
  let raw_u64 = id.to_u64()
  if raw_u64 == 0UL || raw_u64 > 2147483647UL {
    return None
  }
  let prev = registry.in_host_callback
  registry.in_host_callback = true
  let rc = stub_window_caret_rect(
    self.window_handle,
    raw_u64.to_int(),
    utf16_offset,
    self.query_rect_doubles,
  )
  registry.in_host_callback = prev
  if rc != STATUS_OK {
    return None
  }
  Some(
    @layout.Rect::new(
      self.query_rect_doubles[0],
      self.query_rect_doubles[1],
      self.query_rect_doubles[2],
      self.query_rect_doubles[3],
    ),
  )
}

///|
impl @layout.TextLayoutQuery for WindowTextMeasurer with fn selection_rects(
  self,
  id,
  start_utf16,
  end_utf16,
) {
  let out : Array[@layout.Rect] = []
  let raw_u64 = id.to_u64()
  if raw_u64 == 0UL || raw_u64 > 2147483647UL {
    return out
  }
  let raw_id = raw_u64.to_int()
  self.query_out_ints[0] = 0
  let prev = registry.in_host_callback
  registry.in_host_callback = true
  let mut rc = stub_window_selection_rects(
    self.window_handle,
    raw_id,
    start_utf16,
    end_utf16,
    self.query_sel_doubles,
    self.query_out_ints,
  )
  let mut buf = self.query_sel_doubles
  if rc == ERR_BUFFER_TOO_SMALL {
    let needed = self.query_out_ints[0]
    if needed > 0 && needed <= 16384 {
      let grown = FixedArray::make(needed * 4, 0.0)
      self.query_out_ints[0] = 0
      rc = stub_window_selection_rects(
        self.window_handle,
        raw_id,
        start_utf16,
        end_utf16,
        grown,
        self.query_out_ints,
      )
      buf = grown
    }
  }
  registry.in_host_callback = prev
  if rc != STATUS_OK {
    return out
  }
  let count = self.query_out_ints[0]
  let max_count = buf.length() / 4
  let n = if count < max_count { count } else { max_count }
  for i = 0; i < n; i = i + 1 {
    let base = i * 4
    out.push(
      @layout.Rect::new(buf[base], buf[base + 1], buf[base + 2], buf[base + 3]),
    )
  }
  out
}

///|
impl @layout.TextLayoutQuery for WindowTextMeasurer with fn hit_test_point(
  self,
  id,
  local_point,
) {
  let raw_u64 = id.to_u64()
  if raw_u64 == 0UL || raw_u64 > 2147483647UL {
    return None
  }
  let prev = registry.in_host_callback
  registry.in_host_callback = true
  let rc = stub_window_hit_test_point(
    self.window_handle,
    raw_u64.to_int(),
    local_point.x(),
    local_point.y(),
    self.query_out_ints,
  )
  registry.in_host_callback = prev
  if rc != STATUS_OK {
    return None
  }
  let affinity = if self.query_out_ints[1] == 1 {
    @layout.TextAffinity::Trailing
  } else {
    @layout.TextAffinity::Leading
  }
  Some(
    @layout.TextHitResult::new(
      self.query_out_ints[0],
      affinity,
      self.query_out_ints[2],
    ),
  )
}

///|
fn window_clipboard_write_guarded(
  window_handle : UInt64,
  text : String,
) -> Bool {
  let prev = registry.in_host_callback
  registry.in_host_callback = true
  let rc = stub_window_clipboard_write_utf16(window_handle, text)
  registry.in_host_callback = prev
  rc == STATUS_OK
}

///|
fn window_clipboard_read_guarded(
  window_handle : UInt64,
  handle : @wire.WindowHandle,
) -> String? {
  let mut buf = FixedArray::make(256, 0)
  let out_len = FixedArray::make(1, 0)
  let prev = registry.in_host_callback
  registry.in_host_callback = true
  let mut rc = stub_window_clipboard_read_utf16(window_handle, buf, out_len)
  if rc == ERR_BUFFER_TOO_SMALL {
    let needed = out_len[0]
    if needed > 0 && needed <= @wire.HOST_EVENT_MAX_UTF16_LEN {
      buf = FixedArray::make(needed, 0)
      out_len[0] = 0
      rc = stub_window_clipboard_read_utf16(window_handle, buf, out_len)
    }
  }
  registry.in_host_callback = prev
  if rc == ERR_NO_VTABLE {
    match registry.desktop.window_session(handle) {
      Ok(session) => Some(session.clipboard_text())
      Err(_) => None
    }
  } else if rc == STATUS_OK {
    let actual = out_len[0]
    if actual < 0 || actual > buf.length() {
      None
    } else {
      Some(utf16_units_to_string(buf, actual))
    }
  } else {
    None
  }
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
fn encode_platform_tag(platform : @focus.PlatformKind) -> Int32 {
  match platform {
    @focus.PlatformKind::MacOS => PLATFORM_TAG_MACOS
    @focus.PlatformKind::Windows => PLATFORM_TAG_WINDOWS
  }
}

///|
fn encode_window_mode_tag(mode : @app.WindowMode) -> Int32 {
  match mode {
    @app.WindowMode::Headless => 0
    @app.WindowMode::Onscreen => 1
  }
}

///|
fn encode_window_appearance_tag(appearance : @app.WindowAppearance) -> Int32 {
  match appearance {
    @app.WindowAppearance::System => 0
    @app.WindowAppearance::Light => 1
    @app.WindowAppearance::Dark => 2
  }
}

///|
/// Registers an external custom application root component `(ViewCtx) -> Unit`
/// under `APP_KIND_CUSTOM` (`100`) without modifying `src/spine_native/app_entry.mbt`.
/// Subsequent calls to `prism_window_create_app*` or
/// `prism_window_create*(PRISM_APP_KIND_CUSTOM, ...)` mount this root.
pub fn register_app_root(root : (@app.ViewCtx) -> Unit) -> Unit {
  registry.desktop.register_root(@app.APP_KIND_CUSTOM, root)
}

///|
/// Unregisters any root previously installed via `register_app_root`, restoring
/// fallback to `custom_app_root` in `src/spine_native/app_entry.mbt`.
pub fn clear_registered_app_root() -> Unit {
  ignore(registry.desktop.unregister_root(@app.APP_KIND_CUSTOM))
}

///|
/// Returns `true` iff a custom root has been registered via `register_app_root`.
pub fn has_registered_app_root() -> Bool {
  registry.desktop.has_root(@app.APP_KIND_CUSTOM)
}

///|
/// Registers an external custom application root component `(ViewCtx) -> Unit`
/// under a custom `app_kind >= APP_KIND_CUSTOM` (`>= 100`) without modifying
/// `src/spine_native/app_entry.mbt`. Built-in kinds (`< 100`, including `0..4`)
/// are rejected without overwriting built-in roots.
pub fn register_app_root_for_kind(
  app_kind : Int32,
  root : (@app.ViewCtx) -> Unit,
) -> Unit {
  if app_kind < @app.APP_KIND_CUSTOM {
    return
  }
  registry.desktop.register_root(app_kind, root)
}

///|
/// Unregisters any custom root previously installed under `app_kind >= 100`.
/// Built-in kinds (`< 100`) are rejected and return `false`.
pub fn unregister_app_root_for_kind(app_kind : Int32) -> Bool {
  if app_kind < @app.APP_KIND_CUSTOM {
    return false
  }
  registry.desktop.unregister_root(app_kind)
}

///|
/// Returns `true` iff a custom root has been registered under `app_kind >= 100`.
/// Built-in kinds (`< 100`, including `0..4`) always return `false`.
pub fn has_registered_app_root_for_kind(app_kind : Int32) -> Bool {
  if app_kind < @app.APP_KIND_CUSTOM {
    return false
  }
  registry.desktop.has_root(app_kind)
}

///|
fn current_initial_appearance() -> @app.WindowAppearance {
  match registry.initial_window_config {
    Some(cfg) => cfg.appearance
    None => @app.WindowAppearance::System
  }
}

///|
/// Configures the optional initial native `WindowConfig` queried by native
/// launchers via `prism_query_initial_window_config` before OS window creation.
pub fn set_initial_window_config(config : @app.WindowConfig) -> Unit {
  registry.initial_window_config = Some(config)
}

///|
/// Clears any previously configured initial native `WindowConfig`.
pub fn clear_initial_window_config() -> Unit {
  registry.initial_window_config = None
}

///|
/// Returns the currently configured initial native `WindowConfig`, if any.
pub fn initial_window_config() -> @app.WindowConfig? {
  registry.initial_window_config
}

///|
fn decode_platform_tag(platform_tag : Int32) -> @focus.PlatformKind? {
  if platform_tag == PLATFORM_TAG_MACOS {
    Some(@focus.PlatformKind::MacOS)
  } else if platform_tag == PLATFORM_TAG_WINDOWS {
    Some(@focus.PlatformKind::Windows)
  } else {
    None
  }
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
fn platform_probe_root(ctx : @app.ViewCtx) -> Unit {
  let mount_label = match ctx.focus_manager().platform() {
    @focus.PlatformKind::MacOS => "MOUNT_PLATFORM=MacOS"
    @focus.PlatformKind::Windows => "MOUNT_PLATFORM=Windows"
  }
  let shortcut_hits = ctx.atom(0)
  ignore(
    ctx.register_shortcut(
      @focus.ShortcutCombo::primary(@focus.KeyCode::char("k")),
      sc => {
        sc.consume()
        shortcut_hits.set(shortcut_hits.peek() + 1)
      },
    ),
  )
  ctx.set_menu_bar((bar, scope) => {
    let probe_menu = bar.add_submenu("Probe", scope~)
    let cmd_id = match @shell.MenuCommandId::from_raw(901) {
      Some(id) => id
      None => bar.allocate_command_id()
    }
    ignore(
      bar.add_action(
        "ProbeSave",
        cmd_id,
        parent=probe_menu,
        shortcut=@focus.ShortcutCombo::primary(@focus.KeyCode::char("s")),
        on_command=() => shortcut_hits.set(shortcut_hits.peek() + 1),
        scope~,
      ),
    )
  })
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
    ..children(body => {
      ignore(@app.static_text(body, mount_label))
      ignore(
        @app.text(body, () => {
          "PROBE_SHORTCUT_HITS=" + shortcut_hits.get().to_string()
        }),
      )
    }),
  )
}

///|
fn make_probe_padded_rgba8(
  width : Int32,
  height : Int32,
  stride : Int32,
  r : Byte,
  g : Byte,
  b : Byte,
  a : Byte,
) -> Bytes {
  let buf = Buffer(capacity=stride * height)
  for _y = 0; _y < height; _y = _y + 1 {
    for _x = 0; _x < width; _x = _x + 1 {
      buf.write_byte(r)
      buf.write_byte(g)
      buf.write_byte(b)
      buf.write_byte(a)
    }
    for _p = width * 4; _p < stride; _p = _p + 1 {
      buf.write_byte(b'\xAA')
    }
  }
  buf.to_bytes()
}

///|
/// Image pipeline probe root for native C11 / macOS ImageIO / Windows WIC tests:
/// - Slot 1 `(8, 8, 64, 64)`: `ImageId(1001)` registered with padded-stride RGBA8 (red)
/// - Slot 2 `(88, 8, 64, 64)`: dynamic `mount_dynamic` scope owning `ImageId(2002)` (green)
/// - Slot 3 `(168, 8, 64, 64)`: `ImageId(3003)` (dynamically registered/updated by host test)
/// - Toggle button `(8, 88, 160, 32)`: toggles Slot 2 scope to verify `OwnerScope::on_cleanup`
fn image_probe_root(ctx : @app.ViewCtx) -> Unit {
  let show_scoped = ctx.atom(true)
  let red_padded = make_probe_padded_rgba8(
    4,
    4,
    24,
    b'\xF0',
    b'\x14',
    b'\x28',
    b'\xFF',
  )
  ignore(
    ctx.register_image_rgba8(
      width=4,
      height=4,
      red_padded,
      stride=24,
      id=@locus.ImageId::from_raw(1001),
    ),
  )
  @app.box(ctx)
  ..style(
    @layout.flex_column()
    .with_size(
      @layout.px(ctx.viewport_width()),
      @layout.px(ctx.viewport_height()),
    )
    .with_padding(@layout.edges_uniform(8.0))
    .with_gap(@layout.lp_px(16.0), @layout.lp_px(16.0)),
  )
  ..visual(
    @locus.NodeVisual::from_box(
      @locus.BoxVisual::new(fill=@locus.Paint::solid(@locus.Color::white())),
    ),
  )
  ..children(body => {
    @app.box(body)
    ..style(
      @layout.flex_row()
      .with_size(@layout.px(240.0), @layout.px(64.0))
      .with_gap(@layout.lp_px(16.0), @layout.lp_px(16.0)),
    )
    ..children(row => {
      @app.box(row)
      ..style(@layout.block_style().with_size(@layout.px(64.0), @layout.px(64.0)))
      ..visual(
        @locus.NodeVisual::from_image(
          @locus.ImageVisual::new(
            @locus.ImageId::from_raw(1001),
            fit=@locus.ImageFit::Fill,
          ),
        ),
      )
      .mount()
      @app.box(row)
      ..style(@layout.block_style().with_size(@layout.px(64.0), @layout.px(64.0)))
      ..children(slot2 => {
        slot2.mount_dynamic(
          () => show_scoped.get(),
          sub_ctx => {
            let green_rgba = make_probe_padded_rgba8(
              4,
              4,
              16,
              b'\x14',
              b'\xD2',
              b'\x3C',
              b'\xFF',
            )
            ignore(
              sub_ctx.register_image_rgba8(
                width=4,
                height=4,
                green_rgba,
                id=@locus.ImageId::from_raw(2002),
              ),
            )
            @app.box(sub_ctx)
            ..style(
              @layout.block_style().with_size(
                @layout.px(64.0),
                @layout.px(64.0),
              ),
            )
            ..visual(
              @locus.NodeVisual::from_image(
                @locus.ImageVisual::new(
                  @locus.ImageId::from_raw(2002),
                  fit=@locus.ImageFit::Fill,
                ),
              ),
            )
            .mount()
          },
        )
      })
      .mount()
      @app.box(row)
      ..style(@layout.block_style().with_size(@layout.px(64.0), @layout.px(64.0)))
      ..visual(
        @locus.NodeVisual::from_image(
          @locus.ImageVisual::new(
            @locus.ImageId::from_raw(3003),
            fit=@locus.ImageFit::Fill,
          ),
        ),
      )
      .mount()
    })
    .mount()
    @app.button(body, () => {
      if show_scoped.get() {
        "Hide Scoped Image"
      } else {
        "Show Scoped Image"
      }
    })
    ..style(@layout.block_style().with_size(@layout.px(160.0), @layout.px(32.0)))
    ..on_click(() => show_scoped.set(!show_scoped.peek()))
    .mount()
  })
  .mount()
}

///|
fn external_probe_root_v1(ctx : @app.ViewCtx) -> Unit {
  @app.box(ctx)
  ..style(
    @layout.flex_column()
    .with_size(
      @layout.px(ctx.viewport_width()),
      @layout.px(ctx.viewport_height()),
    )
    .with_padding(@layout.edges_uniform(12.0)),
  )
  ..children(body => @app.static_text(body, "EXTERNAL_PROBE_V1").mount())
  .mount()
}

///|
fn external_probe_root_v2(ctx : @app.ViewCtx) -> Unit {
  @app.box(ctx)
  ..style(
    @layout.flex_column()
    .with_size(
      @layout.px(ctx.viewport_width()),
      @layout.px(ctx.viewport_height()),
    )
    .with_padding(@layout.edges_uniform(12.0)),
  )
  ..children(body => @app.static_text(body, "EXTERNAL_PROBE_V2").mount())
  .mount()
}

///|
priv struct F01ProbeMsg {
  id : Int32
  body : String
}

///|
/// End-to-end macOS CoreText probe for `F-01` narrow 360pt CJK + English
/// wrapping multi-pass convergence and `SplitPane` widening single-frame reflow.
fn virtual_convergence_probe_root(ctx : @app.ViewCtx) -> Unit {
  let pane_a_w = ctx.atom(360.0)
  let pane_a_h = ctx.atom(448.0)
  let stats_label = ctx.atom("F01_READY")
  let prev_wb : Ref[Int32] = Ref(0)
  let vl_ref : Ref[@virtual.VirtualList[F01ProbeMsg, Int32]?] = Ref(None)
  let sp_ref : Ref[@widgets.SplitPane?] = Ref(None)
  ctx.scope().on_cleanup(() => {
    vl_ref.val = None
    sp_ref.val = None
  })

  let messages : Array[F01ProbeMsg] = [
    { id: 1, body: "Hi!" },
    {
      id: 2,
      body: "Welcome to Prism CoreText chat! This paragraph mixes English phrases and 中文长句排版，用来验证 360pt 窄栏在首帧单帧内完成折行高度回写且无任何视觉重叠。",
    },
    {
      id: 3,
      body: "第二条多行中文消息：当虚拟列表以 24pt 估算行高挂载时，AppSession 必须在首帧内通过有界多趟收敛把真实高度写回 FenwickHeights，确保后续消息紧贴底部无重叠、无裁切。",
    },
    { id: 4, body: "Short reply ok." },
    {
      id: 5,
      body: "Long English technical message detailing incremental layout patches, Fenwick tree prefix sums, CoreText wrapping, and zero-overlap SplitPane resize convergence.",
    },
  ]

  ctx.set_menu_bar((bar, scope) => {
    let menu = bar.add_submenu("F01Probe", scope~)
    let add_cmd = (raw_id : Int32, title : String, action : () -> Unit) => {
      let cid = match @shell.MenuCommandId::from_raw(raw_id) {
        Some(id) => id
        None => bar.allocate_command_id()
      }
      ignore(bar.add_action(title, cid, parent=menu, on_command=action, scope~))
    }
    add_cmd(950, "SnapshotF01Stats", () => {
      match vl_ref.val {
        Some(vl) => {
          let wb = vl.stats().height_writebacks
          let grew = if wb > prev_wb.val { "1" } else { "0" }
          prev_wb.val = wb
          let vw = vl.viewport_width().to_int()
          let h1 = match vl.row_height(1) {
            Some(h) => h
            None => 0.0
          }
          let h2 = match vl.row_height(2) {
            Some(h) => h
            None => 0.0
          }
          let h4 = match vl.row_height(4) {
            Some(h) => h
            None => 0.0
          }
          let tall = if h1 > 32.0 && h2 > 32.0 && h4 > 32.0 { "1" } else { "0" }
          stats_label.set(
            "F01_WB_OK W=" + vw.to_string() + " GREW=" + grew + " TALL=" + tall,
          )
        }
        None => stats_label.set("F01_STATS NONE")
      }
    })
    add_cmd(951, "WidenSplit620", () => {
      match sp_ref.val {
        Some(sp) => ignore(sp.set_first_size(620.0))
        None => ()
      }
    })
  })

  @app.box(ctx)
  ..style(
    @layout.flex_column()
    .with_size(
      @layout.px(ctx.viewport_width()),
      @layout.px(ctx.viewport_height()),
    ),
  )
  ..background(@locus.Color::from_rgb8(255, 255, 255))
  ..children(root_col => {
    @app.box(root_col)
    ..style(
      @layout.flex_row()
      .with_size(@layout.px(ctx.viewport_width()), @layout.px(32.0))
      .with_padding(@layout.edges_xy(8.0, 6.0)),
    )
    ..background(@locus.Color::from_rgb8(242, 245, 250))
    ..children(bar_box => {
      @app.text(
        bar_box,
        () => stats_label.get(),
        color=@locus.Color::from_rgb8(20, 24, 32),
      )
      ..text_style(@layout.TextStyle::new(font_size=13.0))
      .mount()
    })
    .mount()

    let split_h = if ctx.viewport_height() > 32.0 {
      ctx.viewport_height() - 32.0
    } else {
      200.0
    }
    let sp = @app.split_pane(
      root_col,
      config=@widgets.SplitPaneConfig::new(
        direction=@widgets.SplitDirection::Horizontal,
        width=ctx.viewport_width(),
        height=split_h,
        initial_size=360.0,
        divider_size=8.0,
        min_first=200.0,
        min_second=120.0,
      ),
      on_change=Some(geom => {
        pane_a_w.set(geom.first_rect.width())
        pane_a_h.set(geom.first_rect.height())
      }),
      pane_a=left => {
        let items = left
          .scope()
          .with_scope(() => @delta.rx_list(left.runtime(), messages))
        let vl = @app.virtual_list(
          left,
          items,
          config=@virtual.VirtualListConfig::new(
            viewport_width=360.0,
            viewport_height=split_h,
            default_row_height=24.0,
            max_height_convergence_passes=3,
          ),
          key_of=m => m.id,
          viewport_size=() => (pane_a_w.get(), pane_a_h.get()),
          render_row=rctx => {
            let rv = left.child_ctx(
              layout_parent=rctx.row_layout,
              scene_parent=rctx.row_scene,
              scope=rctx.scope,
            )
            let bg = if rctx.key % 2 == 0 {
              @locus.Color::from_rgb8(248, 250, 252)
            } else {
              @locus.Color::from_rgb8(238, 243, 250)
            }
            @app.box(rv)
            ..style(
              @layout.flex_column()
              .with_width(@layout.percent(1.0))
              .with_padding(@layout.edges_xy(8.0, 4.0)),
            )
            ..background(bg)
            ..a11y(name="F01Row-" + rctx.key.to_string())
            ..children(inner => {
              @app.text(
                inner,
                () => rctx.item.get().body,
                color=@locus.Color::from_rgb8(16, 20, 28),
              )
              ..text_style(@layout.TextStyle::new(font_size=14.0))
              ..style(@layout.block_style().with_width(@layout.percent(1.0)))
              .mount()
            })
            .a11y_id("f01.row." + rctx.key.to_string())
            .mount()
          },
        ).unwrap()
        vl_ref.val = Some(vl)
      },
      pane_b=right => {
        @app.box(right)
        ..style(
          @layout.flex_column()
          .with_size(@layout.percent(1.0), @layout.percent(1.0))
          .with_padding(@layout.edges_uniform(8.0)),
        )
        ..background(@locus.Color::from_rgb8(250, 250, 252))
        ..children(rb => {
          @app.static_text(rb, "F01_SIDE_PANE").mount()
        })
        .mount()
      },
    ).unwrap()
    sp_ref.val = Some(sp)
  })
  .mount()
}

///|
/// End-to-end macOS probe for `F-02` real secure `@app.text_editor`:
/// zero plaintext in CoreText/SceneGraph, `NSAccessibilitySecureTextFieldSubrole`
/// + masked `accessibilityValue`, clipboard copy/cut block, and single-frame
/// runtime `bind_secure` reveal/mask toggle.
fn secure_editor_probe_root(ctx : @app.ViewCtx) -> Unit {
  let reveal = ctx.atom(false)
  let secret_match = ctx.atom(0)

  ctx.set_menu_bar((bar, scope) => {
    let menu = bar.add_submenu("F02Probe", scope~)
    let cid = match @shell.MenuCommandId::from_raw(960) {
      Some(id) => id
      None => bar.allocate_command_id()
    }
    ignore(
      bar.add_action(
        "ToggleRevealSecure",
        cid,
        parent=menu,
        on_command=() => reveal.set(!reveal.peek()),
        scope~,
      ),
    )
  })

  @app.box(ctx)
  ..style(
    @layout.flex_column()
    .with_size(
      @layout.px(ctx.viewport_width()),
      @layout.px(ctx.viewport_height()),
    )
    .with_padding(@layout.edges_uniform(16.0))
    .with_row_gap(@layout.lp_px(12.0)),
  )
  ..background(@locus.Color::from_rgb8(248, 250, 252))
  ..children(body => {
    let ed = @app.text_editor(
      body,
      initial_text="sk-live 1234-abcd",
      config=@editor.EditorConfig::secure(),
      style=@editor.EditorViewStyle::new(
        box_style=@layout.flex_column()
          .with_size(@layout.px(360.0), @layout.px(36.0))
          .with_padding(@layout.edges_xy(8.0, 6.0)),
        text_style=@layout.TextStyle::new(font_size=14.0),
        background_color=@locus.Color::from_rgb8(255, 255, 255),
        text_color=@locus.Color::from_rgb8(18, 22, 30),
        caret_width=2.0,
      ),
      focused=true,
      a11y_name="Secret API Key",
      a11y_id="f02.secure.editor",
    )
    ..bind_secure(() => !reveal.get())
    ..on_change(v => {
      if v == "sk-live 1234-abcd!" {
        secret_match.set(2)
      } else if v == "sk-live 1234-abcd" {
        secret_match.set(1)
      } else {
        secret_match.set(9)
      }
    })
    .handle()

    @app.text(
      body,
      () => {
        "SEC_META REV=" +
        (if reveal.get() { "1" } else { "0" }) +
        " LEN=" +
        ed.view.committed_text().length().to_string() +
        " MATCH=" +
        secret_match.get().to_string()
      },
      color=@locus.Color::from_rgb8(20, 24, 32),
    )
    ..style(@layout.block_style().with_height(@layout.px(24.0)))
    .mount()
  })
  .mount()
}

///|
fn render_multi_kind_probe_root(ctx : @app.ViewCtx, kind_tag : Int32) -> Unit {
  @app.box(ctx)
  ..style(
    @layout.flex_column()
    .with_size(
      @layout.px(ctx.viewport_width()),
      @layout.px(ctx.viewport_height()),
    )
    .with_padding(@layout.edges_uniform(12.0)),
  )
  ..bind_background(() => {
    if ctx.effective_is_dark() {
      @locus.Color::from_rgb8(22, 26, 36)
    } else {
      @locus.Color::from_rgb8(244, 247, 250)
    }
  })
  ..children(body => {
    @app.text(body, () => {
      let mode = match ctx.window_appearance() {
        @app.WindowAppearance::System => "SYS"
        @app.WindowAppearance::Light => "LIGHT"
        @app.WindowAppearance::Dark => "DARK"
      }
      let eff = if ctx.effective_is_dark() { "1" } else { "0" }
      "F03_KIND=" + kind_tag.to_string() + " APP=" + mode + " EFF=" + eff
    })
    ..style(@layout.block_style().with_height(@layout.px(24.0)))
    .mount()
  })
  .mount()
}

///|
fn custom_kind_100_probe_root(ctx : @app.ViewCtx) -> Unit {
  render_multi_kind_probe_root(ctx, 100)
}

///|
fn custom_kind_101_probe_root(ctx : @app.ViewCtx) -> Unit {
  render_multi_kind_probe_root(ctx, 101)
}

///|
fn custom_kind_102_probe_root(ctx : @app.ViewCtx) -> Unit {
  render_multi_kind_probe_root(ctx, 102)
}

///|
/// End-to-end macOS host probe for `MountedTextEditor` cascade builders
/// (`bind_value`/`on_change`/`on_input`/`on_submit`/`on_key`),
/// `TextEditorView::committed_text`/`display_text`, `FocusManager` Phase 2b/2c
/// default key ordering, and `ViewCtx::write_clipboard`/`read_clipboard`.
fn editor_reactivity_clipboard_probe_root(ctx : @app.ViewCtx) -> Unit {
  let external_val = ctx.atom("init")
  let change_cnt = ctx.atom(0)
  let input_cnt = ctx.atom(0)
  let submit_cnt = ctx.atom(0)
  let arrow_blocked = ctx.atom(0)
  let clip_status = ctx.atom("CLIP=none")

  ctx.set_menu_bar((bar, scope) => {
    let menu = bar.add_submenu("EditorProbe", scope~)
    let add_cmd = (raw_id : Int32, title : String, action : () -> Unit) => {
      let cid = match @shell.MenuCommandId::from_raw(raw_id) {
        Some(id) => id
        None => bar.allocate_command_id()
      }
      ignore(bar.add_action(title, cid, parent=menu, on_command=action, scope~))
    }
    add_cmd(940, "ExternalUpdate", () => external_val.set("prog"))
    add_cmd(941, "WriteClipboard", () => {
      let ok = ctx.write_clipboard("MACOS_CLIP_OK")
      clip_status.set(if ok { "CLIP=W:1" } else { "CLIP=W:0" })
    })
    add_cmd(942, "ReadClipboard", () => {
      match ctx.read_clipboard() {
        Some(v) => clip_status.set("CLIP=R:" + v)
        None => clip_status.set("CLIP=R:NONE")
      }
    })
  })

  @app.box(ctx)
  ..style(
    @layout.flex_column()
    .with_size(
      @layout.px(ctx.viewport_width()),
      @layout.px(ctx.viewport_height()),
    )
    .with_padding(@layout.edges_uniform(12.0))
    .with_row_gap(@layout.lp_px(8.0)),
  )
  ..background(@locus.Color::from_rgb8(248, 250, 252))
  ..children(body => {
    let ed = @app.text_editor(
      body,
      initial_text="init",
      config=@editor.EditorConfig::new(single_line=true),
      style=@editor.EditorViewStyle::new(
        box_style=@layout.flex_column()
          .with_size(@layout.px(360.0), @layout.px(36.0))
          .with_padding(@layout.edges_xy(8.0, 6.0)),
        text_style=@layout.TextStyle::new(font_size=14.0),
        background_color=@locus.Color::from_rgb8(255, 255, 255),
        text_color=@locus.Color::from_rgb8(18, 22, 30),
        caret_width=2.0,
      ),
      focused=true,
      a11y_name="Probe Editor",
    )
    ..bind_value(() => external_val.get())
    ..on_change(_ => change_cnt.set(change_cnt.peek() + 1))
    ..on_input(_ => input_cnt.set(input_cnt.peek() + 1))
    ..on_submit(() => submit_cnt.set(submit_cnt.peek() + 1))
    ..on_key(ev => {
      if ev.event().key() == @focus.KeyCode::ArrowLeft {
        arrow_blocked.set(arrow_blocked.peek() + 1)
        ev.prevent_default()
      }
    })
    .handle()

    @app.text(body, () => {
      "ED_STATE C=" +
      ed.view.committed_text() +
      " D=" +
      ed.view.display_text() +
      " CH=" +
      change_cnt.get().to_string() +
      " IN=" +
      input_cnt.get().to_string() +
      " SUB=" +
      submit_cnt.get().to_string() +
      " BLK=" +
      arrow_blocked.get().to_string()
    })
    ..style(@layout.block_style().with_height(@layout.px(24.0)))
    .mount()

    @app.text(body, () => clip_status.get())
    ..style(@layout.block_style().with_height(@layout.px(24.0)))
    .mount()
  })
  .mount()
}

///|
fn appearance_probe_root(ctx : @app.ViewCtx) -> Unit {
  let req_ok = ctx.atom(0)

  ctx.set_menu_bar((bar, scope) => {
    let menu = bar.add_submenu("AppearanceProbe", scope~)
    let add_cmd = (raw_id : Int32, title : String, action : () -> Unit) => {
      let cid = match @shell.MenuCommandId::from_raw(raw_id) {
        Some(id) => id
        None => bar.allocate_command_id()
      }
      ignore(bar.add_action(title, cid, parent=menu, on_command=action, scope~))
    }
    add_cmd(930, "SetAppearanceSystem", () => {
      if ctx.request_set_appearance(@app.WindowAppearance::System) {
        req_ok.set(req_ok.peek() + 1)
      }
    })
    add_cmd(931, "SetAppearanceLight", () => {
      if ctx.request_set_appearance(@app.WindowAppearance::Light) {
        req_ok.set(req_ok.peek() + 1)
      }
    })
    add_cmd(932, "SetAppearanceDark", () => {
      if ctx.request_set_appearance(@app.WindowAppearance::Dark) {
        req_ok.set(req_ok.peek() + 1)
      }
    })
    add_cmd(933, "OpenChildAppearanceWin", () => {
      ignore(
        ctx.request_open_window(
          app_kind=@app.APP_KIND_CUSTOM,
          width=320.0,
          height=200.0,
          title="ChildAppearanceWin",
          flags=0,
        ),
      )
    })
  })

  @app.box(ctx)
  ..style(
    @layout.flex_column()
    .with_size(
      @layout.px(ctx.viewport_width()),
      @layout.px(ctx.viewport_height()),
    )
    .with_padding(@layout.edges_uniform(12.0)),
  )
  ..bind_background(() => {
    if ctx.effective_is_dark() {
      @locus.Color::from_rgb8(20, 24, 32)
    } else {
      @locus.Color::from_rgb8(240, 244, 248)
    }
  })
  ..children(body => {
    @app.text(body, () => {
      let mode = match ctx.window_appearance() {
        @app.WindowAppearance::System => "SYS"
        @app.WindowAppearance::Light => "LIGHT"
        @app.WindowAppearance::Dark => "DARK"
      }
      let sys = if ctx.system_is_dark() { "1" } else { "0" }
      let eff = if ctx.effective_is_dark() { "1" } else { "0" }
      "F04_APP=" +
      mode +
      " SYS=" +
      sys +
      " EFF=" +
      eff +
      " OK=" +
      req_ok.get().to_string()
    })
    ..style(@layout.block_style().with_height(@layout.px(24.0)))
    .mount()
  })
  .mount()
}

///|
/// macOS `performKeyEquivalent:`, `Shift` punctuation base-key normalization,
/// `NSMenu` priority, 7-edit-shortcut priority, and Cocoa `Ctrl+A/E/K` probe root.
fn shortcut_probe_root(ctx : @app.ViewCtx) -> Unit {
  let shortcut_hits = ctx.atom(0)
  let menu_hits = ctx.atom(0)
  let last_shortcut = ctx.atom("none")

  let register_hit = fn(
    key : String,
    mods : @focus.ShortcutModifiers,
    label : String,
  ) -> Unit {
    ignore(
      ctx.register_shortcut(
        @focus.ShortcutCombo::new(@focus.KeyCode::char(key), modifiers=mods),
        sc => {
          shortcut_hits.set(shortcut_hits.peek() + 1)
          last_shortcut.set(label)
          sc.consume()
        },
      ),
    )
  }

  let cmd_only = @focus.ShortcutModifiers::new(meta=true)
  let cmd_shift = @focus.ShortcutModifiers::new(meta=true, shift=true)
  let ctrl_shift = @focus.ShortcutModifiers::new(ctrl=true, shift=true)

  // Non-menu Cmd+1..9 shortcuts.
  let digits = ["1", "2", "3", "4", "5", "6", "7", "8", "9"]
  for d in digits {
    register_hit(d, cmd_only, "cmd-" + d)
  }

  // Non-menu Shift-punctuation shortcuts normalized to unshifted base keys.
  register_hit("[", cmd_shift, "cmd-shift-[")
  register_hit("]", cmd_shift, "cmd-shift-]")
  register_hit("=", cmd_shift, "cmd-shift-=")
  register_hit("-", cmd_shift, "cmd-shift--")
  register_hit(";", cmd_shift, "cmd-shift-;")
  register_hit("/", cmd_shift, "cmd-shift-/")
  register_hit("[", ctrl_shift, "ctrl-shift-[")

  // Deliberately NO Cmd+H shortcut (remains unconsumed so performKeyEquivalent: returns NO).

  // Menu bar with Cmd+S (priority over non-menu) and Cmd+C (yields to focused editor).
  ctx.set_menu_bar((bar, scope) => {
    let file_menu = bar.add_submenu("File", scope~)
    let save_cmd = @shell.MenuCommandId::from_raw(941).unwrap()
    ignore(
      bar.add_action(
        "Save",
        save_cmd,
        parent=file_menu,
        shortcut=@focus.ShortcutCombo::new(
          @focus.KeyCode::char("s"),
          modifiers=cmd_only,
        ),
        on_command=() => {
          menu_hits.set(menu_hits.peek() + 1)
          last_shortcut.set("menu-save")
        },
        scope~,
      ),
    )
    let edit_menu = bar.add_submenu("Edit", scope~)
    let copy_cmd = @shell.MenuCommandId::from_raw(942).unwrap()
    ignore(
      bar.add_action(
        "Copy",
        copy_cmd,
        parent=edit_menu,
        shortcut=@focus.ShortcutCombo::new(
          @focus.KeyCode::char("c"),
          modifiers=cmd_only,
        ),
        on_command=() => {
          menu_hits.set(menu_hits.peek() + 1)
          last_shortcut.set("menu-copy")
        },
        scope~,
      ),
    )
  })

  @app.box(ctx)
  ..style(
    @layout.flex_column()
    .with_size(
      @layout.px(ctx.viewport_width()),
      @layout.px(ctx.viewport_height()),
    )
    .with_padding(@layout.edges_uniform(12.0))
    .with_row_gap(@layout.lp_px(8.0)),
  )
  ..children(body => {
    @app.text_editor(
      body,
      initial_text="hello world\nsecond line",
      config=@editor.EditorConfig::new(single_line=false),
      style=@editor.EditorViewStyle::new(
        box_style=@layout.flex_column()
          .with_size(@layout.px(320.0), @layout.px(64.0))
          .with_padding(@layout.edges_xy(6.0, 4.0)),
        text_style=@layout.TextStyle::new(font_size=14.0),
        caret_width=2.0,
      ),
      focused=true,
      a11y_name="Shortcut Probe Editor",
    )
    .mount()
    @app.button(body, () => "Other Focus Target")
    ..style(@layout.block_style().with_size(@layout.px(160.0), @layout.px(28.0)))
    .mount()
    @app.text(body, () => {
      "SHORTCUT_HITS=" +
      shortcut_hits.get().to_string() +
      " MENU_HITS=" +
      menu_hits.get().to_string() +
      " LAST=" +
      last_shortcut.get()
    })
    ..style(@layout.block_style().with_height(@layout.px(24.0)))
    .mount()
  })
  .mount()
}

///|
/// Monotonic clock, delayed Tooltip, AltGr shortcut vs editor input, and
/// auto-sized smooth ScrollView probe root for C11 / macOS / Windows regression tests.
fn clock_probe_root(ctx : @app.ViewCtx) -> Unit {
  let shortcut_hits = ctx.atom(0)
  let menu_hits = ctx.atom(0)
  let show_extra_rows = ctx.atom(false)
  let f03_status_visible = ctx.atom(false)
  let f03_child_mounted = ctx.atom(false)
  let f03_to_hits = ctx.atom(0)
  let f03_iv_hits = ctx.atom(0)
  let f03_db_hits = ctx.atom(0)
  let f03_child_hits = ctx.atom(0)
  let f03_last_timeout : Ref[@app.TimerHandle?] = Ref(None)
  let f03_last_interval : Ref[@app.TimerHandle?] = Ref(None)
  let f03_debouncer = ctx.debouncer(delay_ms=150L, () => {
    f03_db_hits.set(f03_db_hits.peek() + 1)
  })
  ctx.scope().on_cleanup(() => {
    f03_last_timeout.val = None
    f03_last_interval.val = None
  })

  // Explicit Ctrl+Alt+k shortcut (AltGr chord consumed by FocusManager).
  ignore(
    ctx.register_shortcut(
      @focus.ShortcutCombo::new(
        @focus.KeyCode::char("k"),
        modifiers=@focus.ShortcutModifiers::new(ctrl=true, alt=true),
      ),
      sc => {
        shortcut_hits.set(shortcut_hits.peek() + 1)
        sc.consume()
      },
    ),
  )

  // Explicit MenuBar shortcut Ctrl+Shift+m plus F-03 user timer probe commands (920..928).
  ctx.set_menu_bar((bar, scope) => {
    let tools = bar.add_submenu("ClockProbe", scope~)
    let cmd_id = match @shell.MenuCommandId::from_raw(910) {
      Some(id) => id
      None => bar.allocate_command_id()
    }
    ignore(
      bar.add_action(
        "ProbeMenuAction",
        cmd_id,
        parent=tools,
        shortcut=@focus.ShortcutCombo::new(
          @focus.KeyCode::char("m"),
          modifiers=@focus.ShortcutModifiers::new(ctrl=true, shift=true),
        ),
        on_command=() => menu_hits.set(menu_hits.peek() + 1),
        scope~,
      ),
    )
    fn add_probe_cmd(raw : Int32, label : String, cb : () -> Unit) -> Unit {
      let id = match @shell.MenuCommandId::from_raw(raw) {
        Some(v) => v
        None => bar.allocate_command_id()
      }
      ignore(bar.add_action(label, id, parent=tools, on_command=cb, scope~))
    }
    add_probe_cmd(920, "F03ArmTimeout200", () => {
      f03_status_visible.set(true)
      f03_last_timeout.val = Some(
        ctx.set_timeout(delay_ms=200L, () => {
          f03_to_hits.set(f03_to_hits.peek() + 1)
        }),
      )
    })
    add_probe_cmd(921, "F03CancelTimeout", () => {
      match f03_last_timeout.val {
        Some(h) => ignore(h.cancel())
        None => ()
      }
    })
    add_probe_cmd(922, "F03ArmInterval100", () => {
      f03_status_visible.set(true)
      f03_last_interval.val = Some(
        ctx.set_interval(interval_ms=100L, () => {
          f03_iv_hits.set(f03_iv_hits.peek() + 1)
        }),
      )
    })
    add_probe_cmd(923, "F03CancelInterval", () => {
      match f03_last_interval.val {
        Some(h) => ignore(h.cancel())
        None => ()
      }
    })
    add_probe_cmd(924, "F03TriggerDebouncer", () => {
      f03_status_visible.set(true)
      ignore(f03_debouncer.trigger())
    })
    add_probe_cmd(925, "F03CancelDebouncer", () => {
      ignore(f03_debouncer.cancel())
    })
    add_probe_cmd(926, "F03MountChildTimers", () => {
      f03_status_visible.set(true)
      f03_child_mounted.set(true)
    })
    add_probe_cmd(927, "F03UnmountChildTimers", () => {
      f03_child_mounted.set(false)
    })
    add_probe_cmd(928, "F03ArmLiveTimeout120", () => {
      f03_status_visible.set(true)
      f03_last_timeout.val = Some(
        ctx.set_timeout(delay_ms=120L, () => {
          f03_to_hits.set(f03_to_hits.peek() + 1)
        }),
      )
    })
  })

  let layer = @app.overlay_layer(ctx).unwrap()
  let tip = @widgets.Tooltip::try_new(layer, owner=ctx.scope()).unwrap()

  @app.box(ctx)
  ..style(
    @layout.flex_column()
    .with_size(
      @layout.px(ctx.viewport_width()),
      @layout.px(ctx.viewport_height()),
    )
    .with_padding(@layout.edges_uniform(16.0))
    .with_row_gap(@layout.lp_px(12.0)),
  )
  ..children(body => {
    // Trigger box at (16, 16, 140, 36) with default 500ms Tooltip.
    let trigger = @app.box(body)
    ..style(@layout.flex_row().with_size(@layout.px(140.0), @layout.px(36.0)))
    ..background(@locus.Color::from_rgb8(52, 108, 210))
    ..children(t => @app.static_text(t, "Hover Target").mount())
    .handle()
    ignore(
      tip.bind_trigger(trigger.scene_node(), text="CLOCK_PROBE_TOOLTIP_500MS"),
    )

    // Focused editor at (16, 64, 240, 32) for AltGr WM_CHAR verification.
    @app.text_editor(
      body,
      initial_text="",
      config=@editor.EditorConfig::new(single_line=true),
      style=@editor.EditorViewStyle::new(
        box_style=@layout.flex_column()
          .with_size(@layout.px(240.0), @layout.px(32.0))
          .with_padding(@layout.edges_xy(6.0, 4.0)),
        text_style=@layout.TextStyle::new(font_size=14.0),
        caret_width=2.0,
      ),
      focused=true,
      a11y_name="Clock Probe Editor",
    )
    .mount()

    // Auto-sized smooth ScrollView at (16, 108, 240, 80).
    ignore(
      @app.scroll_view(
        body,
        config=@widgets.ScrollViewConfig::new(
          viewport_width=240.0,
          viewport_height=80.0,
          content_width=None,
          content_height=None,
          smooth_scroll=true,
          smooth_factor=0.5,
          smooth_snap_epsilon=0.5,
          wheel_step_y=40.0,
        ),
        content=sc => {
          @app.box(sc)
          ..style(
            @layout.flex_row()
            .with_size(@layout.px(220.0), @layout.px(40.0))
            .with_flex_shrink(0.0),
          )
          ..children(rc => @app.static_text(rc, "ScrollBase").mount())
          .mount()
          sc.mount_dynamic(() => show_extra_rows.get(), extra => {
            for i = 0; i < 7; i = i + 1 {
              @app.box(extra)
              ..style(
                @layout.flex_row()
                .with_size(@layout.px(220.0), @layout.px(40.0))
                .with_flex_shrink(0.0),
              )
              ..children(rc => {
                @app.static_text(rc, "ScrollExtra-" + i.to_string()).mount()
              })
              .mount()
            }
          })
        },
      ),
    )

    @app.button(body, () => {
      if show_extra_rows.get() {
        "Shrink Scroll Rows"
      } else {
        "Grow Scroll Rows"
      }
    })
    ..style(@layout.block_style().with_size(@layout.px(160.0), @layout.px(28.0)))
    ..on_click(() => show_extra_rows.set(!show_extra_rows.peek()))
    .mount()

    @app.text(body, () => {
      "ALTGR_SHORTCUT_HITS=" +
      shortcut_hits.get().to_string() +
      " MENU_HITS=" +
      menu_hits.get().to_string()
    })
    ..style(@layout.block_style().with_height(@layout.px(24.0)))
    .mount()

    body.mount_dynamic(() => f03_status_visible.get(), status_ctx => {
      @app.text(status_ctx, () => {
        "F03_TO=" +
        f03_to_hits.get().to_string() +
        " IV=" +
        f03_iv_hits.get().to_string() +
        " DB=" +
        f03_db_hits.get().to_string() +
        " CHILD=" +
        f03_child_hits.get().to_string()
      })
      ..style(@layout.block_style().with_height(@layout.px(24.0)))
      .mount()
    })

    body.mount_dynamic(() => f03_child_mounted.get(), child_ctx => {
      ignore(
        child_ctx.set_timeout(delay_ms=120L, () => {
          f03_child_hits.set(f03_child_hits.peek() + 1)
        }),
      )
      ignore(
        child_ctx.set_interval(interval_ms=60L, () => {
          f03_child_hits.set(f03_child_hits.peek() + 10)
        }),
      )
      let child_db = child_ctx.debouncer(delay_ms=180L, () => {
        f03_child_hits.set(f03_child_hits.peek() + 100)
      })
      ignore(child_db.trigger())
    })
  })
  .mount()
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
    bool_to_i32(diag.focus_clean),
    diag.registered_editors,
    bool_to_i32(diag.a11y_clean),
    bool_to_i32(diag.shell_clean),
  )
}

///|
fn store_interaction_record(
  state : @app.InteractionState,
  has_focused_readonly_editor : Bool,
  focused_editor_can_redo : Bool,
) -> Unit {
  let r = state.ime_candidate_rect
  stub_store_interaction_state(
    bool_to_i32(state.has_pointer_capture),
    state.captured_pointer_id,
    state.cursor.to_tag(),
    bool_to_i32(state.has_focused_editor),
    bool_to_i32(state.has_marked_text),
    state.marked_start,
    state.marked_len,
    state.selected_start,
    state.selected_len,
    bool_to_i32(state.ime_candidate_valid),
    state.trap_depth,
    r.min_x(),
    r.min_y(),
    r.width(),
    r.height(),
    state.focused_key,
    bool_to_i32(has_focused_readonly_editor),
    bool_to_i32(focused_editor_can_redo),
  )
}

///|
fn store_workspace_snapshot_record(snap : @app.WorkspaceSnapshot) -> Unit {
  let ints : FixedArray[Int32] = [
    1,
    snap.tree_visible_count,
    snap.tree_mounted_count,
    snap.table_item_count,
    snap.table_mounted_count,
    snap.table_pinned_count,
    snap.active_row_key,
    snap.active_row_index,
    snap.active_row_mount_count,
    snap.editor_sel_start,
    snap.editor_sel_end,
    bool_to_i32(snap.editor_has_marked),
    snap.editor_visible_ime_underlines,
    bool_to_i32(snap.editor_caret_visible),
    bool_to_i32(snap.modal_open),
    snap.modal_confirm_count,
    bool_to_i32(snap.context_menu_open),
    snap.cursor.to_tag(),
    snap.active_scopes,
    snap.active_layout_nodes,
    snap.active_scene_nodes,
    snap.active_shaped_texts,
    snap.app_menu_command_count,
    snap.last_app_menu_command_id,
    bool_to_i32(snap.menu_can_save),
    bool_to_i32(snap.menu_auto_save_checked),
    snap.menu_rebuild_count,
    snap.drop_count,
  ]
  let doubles : FixedArray[Double] = [
    snap.split_first_size,
    snap.table_scroll_y,
    snap.drop_dock_scroll_y,
  ]
  stub_store_workspace_snapshot(
    ints,
    doubles,
    snap.focused_key,
    snap.editor_text,
    snap.editor_committed_text,
    snap.editor_marked_text,
    snap.last_menu_action,
    snap.last_drop_zone,
  )
}

///|
fn store_drag_feedback_record(fb : @shell.DragFeedback) -> Unit {
  stub_store_drag_feedback(
    bool_to_i32(fb.drag_active),
    fb.drop_effect.to_mask(),
    fb.active_target_id.raw(),
    bool_to_i32(fb.last_drop_accepted),
    fb.last_drop_effect.to_mask(),
    fb.last_drop_target_id.raw(),
    fb.last_dropped_paths.length(),
    fb.last_dropped_text,
  )
  for p in fb.last_dropped_paths {
    stub_append_dropped_path(p)
  }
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
fn window_request_frame_guarded(window_handle : UInt64) -> Bool {
  let prev = registry.in_host_callback
  registry.in_host_callback = true
  let rc = stub_request_frame(window_handle)
  registry.in_host_callback = prev
  rc > 0
}

///|
fn window_lifecycle_request_guarded(
  window_handle : UInt64,
  req : @app.WindowLifecycleRequest,
) -> Bool {
  let prev = registry.in_host_callback
  registry.in_host_callback = true
  let rc = match req {
    OpenWindow(app_kind~, width~, height~, title~, flags~, spawn_token~) =>
      stub_window_request_open_window(
        window_handle, app_kind, width, height, title, flags, spawn_token,
      )
    OpenChildPopup(popup_id~, x~, y~, width~, height~, flags~) =>
      stub_window_request_open_child_popup(
        window_handle, popup_id, x, y, width, height, flags,
      )
    UpdateChildPopupFrame(popup_id~, x~, y~, width~, height~, visible~) =>
      stub_window_request_update_child_popup_frame(
        window_handle,
        popup_id,
        x,
        y,
        width,
        height,
        bool_to_i32(visible),
      )
    SetWindowTitle(title~) =>
      stub_window_request_set_window_title(window_handle, title)
    CloseWindow(force~) =>
      stub_window_request_close_window(window_handle, bool_to_i32(force))
    SetWindowAppearance(appearance~) =>
      stub_window_request_set_window_appearance(
        window_handle,
        encode_window_appearance_tag(appearance),
      )
    RaiseWindow(target~) =>
      stub_window_request_raise_window(window_handle, target.to_u64())
    FocusNativeSlot(slot_id~) =>
      stub_window_request_focus_native_slot(window_handle, slot_id)
  }
  registry.in_host_callback = prev
  rc == STATUS_OK
}

///|
/// Drains any pending `WindowLifecycleRequest` items queued during Run-Once
/// `root(ctx)` mount (before `attach_window_handle` installed the live hook)
/// in FIFO order and forwards them to C `lcbs` strictly inside a safe frame
/// render or event dispatch entry point (PRISM-P1-01, D-01).
fn drain_window_lifecycle_guarded(
  window_handle : UInt64,
  handle : @wire.WindowHandle,
) -> Unit {
  match registry.desktop.drain_window_lifecycle_requests(handle) {
    Ok(reqs) =>
      for req in reqs {
        if !registry.desktop.is_window_alive(handle) {
          break
        }
        ignore(window_lifecycle_request_guarded(window_handle, req))
      }
    Err(_) => ()
  }
}

///|
fn attach_window_handle(handle : @wire.WindowHandle) -> UInt64 {
  let raw = handle.to_u64()
  let measurer = WindowTextMeasurer::new(raw)
  registry.window_measurers.set(raw, measurer)
  ignore(registry.desktop.set_window_text_layout_query(handle, Some(measurer)))
  ignore(
    registry.desktop.set_window_clipboard_handlers(
      handle,
      write=Some(text => window_clipboard_write_guarded(raw, text)),
      read=Some(() => window_clipboard_read_guarded(raw, handle)),
    ),
  )
  ignore(
    registry.desktop.set_window_request_frame_handler(
      handle,
      Some(() => window_request_frame_guarded(raw)),
    ),
  )
  ignore(
    registry.desktop.set_window_lifecycle_handler(
      handle,
      Some(req => window_lifecycle_request_guarded(raw, req)),
    ),
  )
  stub_store_last_window_error(STATUS_OK)
  raw
}

///|
/// Probe root exercising `ViewCtx::on_close_requested`, `ViewCtx::request_frame`,
/// and all 5 `prism_window_lifecycle_vtable_t` callbacks via MenuBar commands
/// (`950..956`) for end-to-end C11 ABI verification (`M-02.1`).
fn wake_lifecycle_probe_root(ctx : @app.ViewCtx) -> Unit {
  let allow_close = ctx.atom(false)
  let close_attempts = ctx.atom(0)
  let wake_count = ctx.atom(0)

  ctx.on_close_requested(() => {
    close_attempts.set(close_attempts.peek() + 1)
    allow_close.peek()
  })

  ctx.set_menu_bar((bar, scope) => {
    let menu = bar.add_submenu("WakeLifecycleProbe", scope~)
    let add_cmd = (raw_id : Int32, title : String, action : () -> Unit) => {
      let cid = match @shell.MenuCommandId::from_raw(raw_id) {
        Some(id) => id
        None => bar.allocate_command_id()
      }
      ignore(bar.add_action(title, cid, parent=menu, on_command=action, scope~))
    }
    add_cmd(950, "ToggleAllowClose", () => {
      allow_close.set(!allow_close.peek())
    })
    add_cmd(951, "RequestFrame", () => {
      if ctx.request_frame() {
        wake_count.set(wake_count.peek() + 1)
      }
    })
    add_cmd(952, "OpenWindow", () => {
      ignore(
        ctx.request_open_window(
          app_kind=@app.APP_KIND_CUSTOM,
          width=640.0,
          height=480.0,
          title="Child 窗口 🚀",
          flags=3,
        ),
      )
    })
    add_cmd(953, "OpenPopup", () => {
      ignore(
        ctx.request_open_child_popup(
          popup_id=77,
          x=12.5,
          y=34.25,
          width=200.0,
          height=120.0,
          flags=1,
        ),
      )
    })
    add_cmd(954, "UpdatePopup", () => {
      ignore(
        ctx.request_update_child_popup_frame(
          popup_id=77,
          x=20.0,
          y=40.0,
          width=240.0,
          height=150.0,
          visible=false,
        ),
      )
    })
    add_cmd(955, "SetTitle", () => {
      ignore(ctx.request_set_window_title("Renamed 标题 ✨"))
    })
    add_cmd(956, "RequestClose", () => {
      ignore(ctx.request_close_window(force=true))
    })
    add_cmd(957, "SetAppearanceDark", () => {
      ignore(ctx.request_set_appearance(@app.WindowAppearance::Dark))
    })
    add_cmd(958, "OpenWindowWithToken", () => {
      ignore(
        ctx.request_open_window(
          app_kind=@app.APP_KIND_CUSTOM,
          width=520.0,
          height=360.0,
          title="Tokenized 窗口",
          flags=7,
          spawn_token=0xCAFEBABE12345678UL,
        ),
      )
    })
    add_cmd(959, "RaiseSelfWindow", () => {
      ignore(ctx.request_raise_window(ctx.window_handle()))
    })
  })

  @app.box(ctx)
  ..style(
    @layout.flex_column()
    .with_size(
      @layout.px(ctx.viewport_width()),
      @layout.px(ctx.viewport_height()),
    )
    .with_padding(@layout.edges_uniform(12.0))
    .with_row_gap(@layout.lp_px(8.0)),
  )
  ..children(body => {
    @app.text(body, () => "CloseAttempts=" + close_attempts.get().to_string()).mount()
    @app.text(body, () => "WakeCount=" + wake_count.get().to_string()).mount()
  })
  .mount()
}

///|
/// Probe root exercising `native_slot(...)`, unclipped vs clipped (`ScrollView`)
/// geometry, `visible` closure, `Display::None`, `OwnerScope` dynamic unmount,
/// and 200-round dynamic add/remove stress via MenuBar commands (`960..966`)
/// for end-to-end C11 ABI verification (`M-03.1`).
fn native_slot_probe_root(ctx : @app.ViewCtx) -> Unit {
  let slot1_visible = ctx.atom(true)
  let slot1_display_none = ctx.atom(false)
  let slot1_shift = ctx.atom(0)
  let show_slot3 = ctx.atom(true)
  let stress_active = ctx.atom(false)
  let stress_gen = ctx.atom(0)
  let scroll_ref : Ref[@widgets.ScrollView?] = Ref(None)

  ctx.set_menu_bar((bar, scope) => {
    let menu = bar.add_submenu("NativeSlotProbe", scope~)
    let add_cmd = (raw_id : Int32, title : String, action : () -> Unit) => {
      let cid = match @shell.MenuCommandId::from_raw(raw_id) {
        Some(id) => id
        None => bar.allocate_command_id()
      }
      ignore(bar.add_action(title, cid, parent=menu, on_command=action, scope~))
    }
    add_cmd(960, "ToggleSlot1Visible", () => {
      slot1_visible.set(!slot1_visible.peek())
    })
    add_cmd(961, "ToggleSlot1DisplayNone", () => {
      slot1_display_none.set(!slot1_display_none.peek())
    })
    add_cmd(962, "ShiftSlot1", () => {
      slot1_shift.set(slot1_shift.peek() + 1)
    })
    add_cmd(963, "ScrollSlot2Out", () => {
      match scroll_ref.val {
        Some(sv) => ignore(sv.set_scroll_offset(0.0, 220.0))
        None => ()
      }
    })
    add_cmd(964, "ScrollSlot2In", () => {
      match scroll_ref.val {
        Some(sv) => ignore(sv.set_scroll_offset(0.0, 0.0))
        None => ()
      }
    })
    add_cmd(965, "ToggleSlot3Mount", () => {
      show_slot3.set(!show_slot3.peek())
    })
    add_cmd(966, "StepStressSlot", () => {
      if stress_active.peek() {
        stress_active.set(false)
      } else {
        stress_gen.set(stress_gen.peek() + 1)
        stress_active.set(true)
      }
    })
  })

  @app.box(ctx)
  ..style(@layout.flex_column().with_size(@layout.px(400.0), @layout.px(320.0)))
  ..children(root => {
    // 1. Unclipped ExternalView slot (slot_id = 1)
    @app.native_slot(
      root,
      slot_id=1,
      kind=@app.NativeSlotKind::ExternalView,
      z_order=1,
      corner_radius=6.0,
      visible=() => slot1_visible.get(),
    )
    ..bind_style(() => {
      let shift = slot1_shift.get().to_double() * 10.0
      let base = @layout.block_style()
        .with_size(@layout.px(180.0 + shift), @layout.px(60.0))
        .with_margin(@layout.DimensionEdges::new(
          @layout.px(10.0),
          @layout.px(0.0),
          @layout.px(0.0),
          @layout.px(20.0 + shift),
        ))
      if slot1_display_none.get() {
        base.with_display(@layout.Display::None)
      } else {
        base
      }
    })
    .mount()

    // 2. Clipped ScrollView containing VideoSurface slot (slot_id = 2)
    let sv_cfg = @widgets.ScrollViewConfig::new(
      viewport_width=200.0,
      viewport_height=100.0,
      content_width=Some(200.0),
      content_height=Some(400.0),
      smooth_scroll=false,
    )
    match
      @app.scroll_view(root, config=sv_cfg, content=sc => {
        @app.box(sc)
        ..style(@layout.block_style().with_size(@layout.px(200.0), @layout.px(40.0)))
        .mount()
        @app.native_slot(
          sc,
          slot_id=2,
          kind=@app.NativeSlotKind::VideoSurface,
          z_order=2,
          corner_radius=12.0,
        )
        ..style(@layout.block_style().with_size(@layout.px(160.0), @layout.px(100.0)))
        .mount()
        @app.box(sc)
        ..style(@layout.block_style().with_size(@layout.px(200.0), @layout.px(260.0)))
        .mount()
      }) {
      Ok(sv) => {
        scroll_ref.val = Some(sv)
        root.scope().on_cleanup(() => scroll_ref.val = None)
      }
      Err(_) => ()
    }

    // 3. Dynamic OwnerScope slot (slot_id = 3)
    root.mount_dynamic(() => show_slot3.get(), dyn_ctx => {
      @app.native_slot(
        dyn_ctx,
        slot_id=3,
        kind=@app.NativeSlotKind::ExternalView,
        z_order=3,
        corner_radius=0.0,
      )
      ..style(@layout.block_style().with_size(@layout.px(120.0), @layout.px(40.0)))
      .mount()
    })

    // 4. Stress dynamic slot (slot_id = 100 + stress_gen)
    root.mount_dynamic(() => stress_active.get(), dyn_ctx => {
      let g = stress_gen.peek()
      let kind = if (g & 1) == 0 {
        @app.NativeSlotKind::VideoSurface
      } else {
        @app.NativeSlotKind::ExternalView
      }
      @app.native_slot(
        dyn_ctx,
        slot_id=100 + g,
        kind~,
        z_order=10 + (g % 5),
        corner_radius=(g % 8).to_double(),
        visible=() => true,
      )
      ..style(@layout.block_style().with_size(@layout.px(80.0), @layout.px(30.0)))
      .mount()
    })
  })
  .mount()
}

///|
/// Probe root integrating Layer 0 focusable IME `TextEditor` & base button,
/// Layer 1 `ExternalView` (`slot_id=1`) & clipped `ScrollView` `VideoSurface`
/// (`slot_id=2`) + dynamic stress slot (`100+g`), Layer 2 `OverlayLayer`
/// red popover covering the left half of `slot_id=1`, toggleable
/// `on_close_requested` interceptor, and MenuBar control commands (`970..981`)
/// for macOS sandwich / focus / child popup / video / multi-window tests (`D-06`).
fn sandwich_probe_root(ctx : @app.ViewCtx) -> Unit {
  let slot1_visible = ctx.atom(true)
  let slot1_shift = ctx.atom(0)
  let base_clicks = ctx.atom(0)
  let overlay_clicks = ctx.atom(0)
  let allow_close = ctx.atom(false)
  let close_attempts = ctx.atom(0)
  let popup_dismiss_count = ctx.atom(0)
  let last_dismissed_popup = ctx.atom(0)
  let stress_active = ctx.atom(false)
  let stress_gen = ctx.atom(0)
  let scroll_ref : Ref[@widgets.ScrollView?] = Ref(None)
  let pop_ref : Ref[@widgets.Popover?] = Ref(None)
  let editor_focus_ref : Ref[@focus.FocusId?] = Ref(None)

  ctx.on_close_requested(() => {
    close_attempts.set(close_attempts.peek() + 1)
    allow_close.peek()
  })
  ctx.on_child_popup_dismiss(popup_id => {
    popup_dismiss_count.set(popup_dismiss_count.peek() + 1)
    last_dismissed_popup.set(popup_id)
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

  let overlay_layer = @app.overlay_layer(ctx).unwrap()
  let pop = @widgets.Popover::try_new(
    overlay_layer,
    owner=ctx.scope(),
    config=@widgets.PopoverConfig::new(
      width=100.0,
      height=100.0,
      placement=@widgets.OverlayPlacement::BottomStart,
      offset=0.0,
      padding=0.0,
      backdrop=@widgets.BackdropPolicy::PassThroughBoxNone,
      dismiss_on_outside_click=false,
      background_color=@locus.Color::from_rgb8(209, 0, 5),
      corner_radius=0.0,
    ),
  ).unwrap()
  pop_ref.val = Some(pop)
  ctx.scope().on_cleanup(() => {
    pop_ref.val = None
    scroll_ref.val = None
    editor_focus_ref.val = None
  })

  // M-03 REQ-04: Global shortcuts exercised via prism_macos_host_try_handle_key_equivalent
  // while an ExternalView slot is firstResponder (verifying deferred pullback, deferred
  // noop-frame lifecycle drain, deferred slot sync, deferred close, and UCKeyTranslate).
  ignore(
    ctx.register_shortcut(
      @focus.ShortcutCombo::new(
        @focus.KeyCode::Tab,
        modifiers=@focus.ShortcutModifiers::ctrl(),
      ),
      sc => {
        sc.consume()
        match editor_focus_ref.val {
          Some(fid) => ignore(ctx.focus_manager().focus(fid))
          None => ()
        }
      },
    ),
  )
  ignore(
    ctx.register_shortcut(
      @focus.ShortcutCombo::new(
        @focus.KeyCode::F(2),
        modifiers=@focus.ShortcutModifiers::none(),
      ),
      sc => {
        sc.consume()
        ignore(ctx.request_set_window_title("F2DeferredTitle"))
      },
    ),
  )
  ignore(
    ctx.register_shortcut(
      @focus.ShortcutCombo::new(
        @focus.KeyCode::ArrowLeft,
        modifiers=@focus.ShortcutModifiers::new(alt=true),
      ),
      sc => {
        sc.consume()
        slot1_shift.set(slot1_shift.peek() + 1)
      },
    ),
  )
  ignore(
    ctx.register_shortcut(
      @focus.ShortcutCombo::new(
        @focus.KeyCode::Escape,
        modifiers=@focus.ShortcutModifiers::none(),
      ),
      sc => {
        sc.consume()
        ignore(ctx.request_close_window(force=false))
      },
    ),
  )
  ignore(
    ctx.register_shortcut(
      @focus.ShortcutCombo::new(
        @focus.KeyCode::char("["),
        modifiers=@focus.ShortcutModifiers::meta(shift=true),
      ),
      sc => {
        sc.consume()
        ignore(ctx.request_set_window_title("CmdShiftBracketOK"))
      },
    ),
  )

  ctx.set_menu_bar((bar, scope) => {
    let menu = bar.add_submenu("SandwichProbe", scope~)
    let add_cmd = (raw_id : Int32, title : String, action : () -> Unit) => {
      let cid = match @shell.MenuCommandId::from_raw(raw_id) {
        Some(id) => id
        None => bar.allocate_command_id()
      }
      ignore(bar.add_action(title, cid, parent=menu, on_command=action, scope~))
    }
    add_cmd(970, "ToggleOverlay", () => {
      match pop_ref.val {
        Some(p) if !p.is_disposed() =>
          if p.is_open() {
            ignore(p.close())
          } else {
            ignore(
              p.open_at_anchor(
                @locus.Rect::new(20.0, 60.0, 100.0, 10.0),
                mount_content=(op_scope, panel, _rect) => {
                  ignore(
                    ctx.cursor_registry().set_cursor(
                      panel,
                      @wire.CursorKind::PointingHand,
                      scope=op_scope,
                    ),
                  )
                  ignore(
                    ctx.pointer_router().on(
                      panel,
                      @locus.PointerEventKind::Down,
                      _ev => overlay_clicks.set(overlay_clicks.peek() + 1),
                      scope=op_scope,
                    ),
                  )
                  match overlay_layer.root_layout() {
                    Some(rl) => {
                      let child_ctx = ctx.child_ctx(
                        layout_parent=rl,
                        scene_parent=panel,
                        scope=op_scope,
                      )
                      @app.static_text(
                        child_ctx,
                        "Ov",
                        color=@locus.Color::from_rgb8(255, 255, 255),
                      )
                      ..style(
                        @layout.block_style()
                        .with_size(@layout.px(40.0), @layout.px(18.0))
                        .with_margin(
                          @layout.DimensionEdges::new(
                            @layout.px(4.0),
                            @layout.px(0.0),
                            @layout.px(0.0),
                            @layout.px(4.0),
                          ),
                        ),
                      )
                      .mount()
                    }
                    None => ()
                  }
                },
              ),
            )
          }
        _ => ()
      }
    })
    add_cmd(971, "FocusEditor", () => {
      match editor_focus_ref.val {
        Some(fid) => ignore(ctx.focus_manager().focus(fid))
        None => ()
      }
    })
    add_cmd(972, "ToggleSlot1Visible", () => {
      slot1_visible.set(!slot1_visible.peek())
    })
    add_cmd(973, "ShiftSlot1", () => {
      slot1_shift.set(slot1_shift.peek() + 1)
    })
    add_cmd(974, "ScrollSlot2Partial", () => {
      match scroll_ref.val {
        Some(sv) => ignore(sv.set_scroll_offset(0.0, 0.0))
        None => ()
      }
    })
    add_cmd(975, "ScrollSlot2Full", () => {
      match scroll_ref.val {
        Some(sv) => ignore(sv.set_scroll_offset(0.0, 40.0))
        None => ()
      }
    })
    add_cmd(976, "ScrollSlot2Out", () => {
      match scroll_ref.val {
        Some(sv) => ignore(sv.set_scroll_offset(0.0, 220.0))
        None => ()
      }
    })
    add_cmd(977, "StepStressSlot", () => {
      if stress_active.peek() {
        stress_active.set(false)
      } else {
        stress_gen.set(stress_gen.peek() + 1)
        stress_active.set(true)
      }
    })
    add_cmd(978, "ToggleAllowClose", () => {
      allow_close.set(!allow_close.peek())
    })
    add_cmd(979, "OpenChildPopup", () => {
      ignore(
        ctx.request_open_child_popup(
          popup_id=1,
          x=20.0,
          y=300.0,
          width=200.0,
          height=120.0,
          flags=1,
        ),
      )
    })
    add_cmd(980, "CloseChildPopup", () => {
      ignore(
        ctx.request_update_child_popup_frame(
          popup_id=1,
          x=20.0,
          y=300.0,
          width=200.0,
          height=120.0,
          visible=false,
        ),
      )
    })
    add_cmd(981, "ClearFocus", () => {
      ignore(ctx.focus_manager().clear_focus())
    })
    add_cmd(982, "OpenChildPopup2", () => {
      ignore(
        ctx.request_open_child_popup(
          popup_id=2,
          x=240.0,
          y=310.0,
          width=180.0,
          height=100.0,
          flags=1,
        ),
      )
    })
    add_cmd(983, "UpdateChildPopup1", () => {
      ignore(
        ctx.request_update_child_popup_frame(
          popup_id=1,
          x=40.0,
          y=320.0,
          width=220.0,
          height=130.0,
          visible=true,
        ),
      )
    })
    add_cmd(984, "SetTitleProbe", () => {
      ignore(ctx.request_set_window_title("SandwichTitle 窗口"))
    })
    add_cmd(985, "OpenWindowProbe", () => {
      ignore(
        ctx.request_open_window(
          app_kind=@app.APP_KIND_COUNTER,
          width=500.0,
          height=320.0,
          title="ChildWin 🚀",
          flags=2,
        ),
      )
    })
    add_cmd(986, "CloseWindowProbe", () => {
      ignore(ctx.request_close_window(force=false))
    })
    add_cmd(987, "BatchCloseAndOpenPopup", () => {
      ignore(ctx.request_close_window(force=true))
      ignore(
        ctx.request_open_child_popup(
          popup_id=3,
          x=10.0,
          y=300.0,
          width=120.0,
          height=80.0,
          flags=1,
        ),
      )
      ignore(ctx.request_set_window_title("ShouldBeDiscarded"))
    })
    add_cmd(988, "FocusNativeSlot1", () => {
      ignore(ctx.request_focus_native_slot(1))
    })
    add_cmd(989, "FocusNativeSlot999", () => {
      ignore(ctx.request_focus_native_slot(999))
    })
  })

  @app.box(ctx)
  ..bind_style(() => {
    @layout.flex_column().with_size(
      @layout.px(ctx.viewport_width()),
      @layout.px(ctx.viewport_height()),
    )
  })
  ..background(@locus.Color::from_rgb8(25, 194, 4))
  ..children(root => {
    // Row 1 (y=0..60): Focusable IME TextEditor + Layer 0 clickable counter button.
    @app.box(root)
    ..style(
      @layout.flex_row()
      .with_size(@layout.px(480.0), @layout.px(60.0))
      .with_flex_shrink(0.0)
      .with_padding(@layout.edges_uniform(12.0))
      .with_column_gap(@layout.lp_px(12.0)),
    )
    ..children(top_bar => {
      let ed = @app.text_editor(
        top_bar,
        initial_text="hello",
        style=@editor.EditorViewStyle::new(
          box_style=@layout.flex_column()
            .with_size(@layout.px(240.0), @layout.px(36.0))
            .with_flex_shrink(0.0),
        ),
        focus_key="sandwich-editor",
        focused=true,
      )
      editor_focus_ref.val = Some(ed.focus_id)
      ed.mount()

      @app.button(top_bar, () => {
        "Base=" +
        base_clicks.get().to_string() +
        " Ov=" +
        overlay_clicks.get().to_string() +
        " Cl=" +
        close_attempts.get().to_string()
      })
      ..style(@layout.block_style().with_size(@layout.px(196.0), @layout.px(36.0)))
      ..on_click(() => base_clicks.set(base_clicks.peek() + 1))
      .mount()
    })
    .mount()

    // Row 2 (y=60..180): ExternalView slot 1 (20,70,200,100) + Clipped ScrollView VideoSurface slot 2 (250,70,200,100).
    @app.box(root)
    ..style(
      @layout.flex_row()
      .with_size(@layout.px(480.0), @layout.px(120.0))
      .with_flex_shrink(0.0),
    )
    ..children(mid_row => {
      @app.native_slot(
        mid_row,
        slot_id=1,
        kind=@app.NativeSlotKind::ExternalView,
        z_order=1,
        corner_radius=8.0,
        visible=() => slot1_visible.get(),
      )
      ..bind_style(() => {
        let shift = slot1_shift.get().to_double() * 10.0
        @layout.block_style()
        .with_size(@layout.px(200.0 + shift), @layout.px(100.0))
        .with_flex_shrink(0.0)
        .with_margin(
          @layout.DimensionEdges::new(
            @layout.px(10.0),
            @layout.px(0.0),
            @layout.px(0.0),
            @layout.px(20.0 + shift),
          ),
        )
      })
      .mount()

      @app.box(mid_row)
      ..style(
        @layout.block_style()
        .with_size(@layout.px(200.0), @layout.px(100.0))
        .with_flex_shrink(0.0)
        .with_margin(
          @layout.DimensionEdges::new(
            @layout.px(10.0),
            @layout.px(0.0),
            @layout.px(0.0),
            @layout.px(30.0),
          ),
        ),
      )
      ..children(sv_wrap => {
        let sv_cfg = @widgets.ScrollViewConfig::new(
          viewport_width=200.0,
          viewport_height=100.0,
          content_width=Some(200.0),
          content_height=Some(400.0),
          smooth_scroll=false,
        )
        match
          @app.scroll_view(sv_wrap, config=sv_cfg, content=sc => {
            @app.box(sc)
            ..style(
              @layout.block_style().with_size(@layout.px(200.0), @layout.px(40.0)),
            )
            .mount()
            @app.native_slot(
              sc,
              slot_id=2,
              kind=@app.NativeSlotKind::VideoSurface,
              z_order=2,
              corner_radius=12.0,
            )
            ..style(
              @layout.block_style().with_size(
                @layout.px(160.0),
                @layout.px(100.0),
              ),
            )
            .mount()
            @app.box(sc)
            ..style(
              @layout.block_style().with_size(
                @layout.px(200.0),
                @layout.px(260.0),
              ),
            )
            .mount()
          }) {
          Ok(sv) => scroll_ref.val = Some(sv)
          Err(_) => ()
        }
      })
      .mount()
    })
    .mount()

    // Row 3 (y=180..240): Dynamic stress slot (slot_id = 100 + stress_gen) + popup dismiss counter.
    @app.box(root)
    ..style(
      @layout.flex_row()
      .with_size(@layout.px(480.0), @layout.px(60.0))
      .with_flex_shrink(0.0)
      .with_padding(@layout.edges_uniform(12.0))
      .with_column_gap(@layout.lp_px(12.0)),
    )
    ..children(bot_row => {
      bot_row.mount_dynamic(() => stress_active.get(), dyn_ctx => {
        let g = stress_gen.peek()
        let kind = if (g & 1) == 0 {
          @app.NativeSlotKind::VideoSurface
        } else {
          @app.NativeSlotKind::ExternalView
        }
        @app.native_slot(
          dyn_ctx,
          slot_id=100 + g,
          kind~,
          z_order=10 + (g % 5),
          corner_radius=(g % 8).to_double(),
          visible=() => true,
        )
        ..style(@layout.block_style().with_size(@layout.px(80.0), @layout.px(30.0)))
        .mount()
      })
      @app.text(bot_row, () => {
        "PopD=" +
        popup_dismiss_count.get().to_string() +
        " Last=" +
        last_dismissed_popup.get().to_string()
      })
      ..style(@layout.block_style().with_size(@layout.px(180.0), @layout.px(24.0)))
      .mount()
    })
    .mount()
  })
  .mount()
}

///|
/// Creates a multi-window generational desktop window mounting the replaceable
/// custom business root defined in `src/spine_native/app_entry.mbt`
/// (`custom_app_root`). Returns packed 64-bit `WindowHandle` or `0UL`.
#export_name("prism_window_create_app")
pub fn window_create_app(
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
  let initial_appearance = current_initial_appearance()
  let create_res = if registry.desktop.has_root(@app.APP_KIND_CUSTOM) {
    registry.desktop.create_window_by_kind(
      @app.APP_KIND_CUSTOM,
      width~,
      height~,
      scale_factor~,
      appearance=initial_appearance,
    )
  } else {
    registry.desktop.create_window(
      custom_app_root,
      width~,
      height~,
      scale_factor~,
      appearance=initial_appearance,
    )
  }
  match create_res {
    Ok(handle) => attach_window_handle(handle)
    Err(err) => {
      stub_store_last_window_error(window_error_to_code(err))
      0UL
    }
  }
}

///|
/// Creates a multi-window generational desktop window on the single shared
/// `@delta.Runtime` for built-in business root `app_kind` (`0..4`) or
/// `PRISM_APP_KIND_CUSTOM` (`100`, routing to `custom_app_root`).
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
  if app_kind == @app.APP_KIND_CUSTOM {
    return window_create_app(width, height, scale_factor)
  }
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
  let initial_appearance = current_initial_appearance()
  match
    registry.desktop.create_window_by_kind(
      app_kind,
      width~,
      height~,
      scale_factor~,
      appearance=initial_appearance,
    ) {
    Ok(handle) => attach_window_handle(handle)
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
    Ok(handle) => attach_window_handle(handle)
    Err(err) => {
      stub_store_last_window_error(window_error_to_code(err))
      0UL
    }
  }
}

///|
/// Creates a wake/close-interception/lifecycle-vtable probe window (`M-02.1`).
/// Returns packed 64-bit `WindowHandle` or `0UL`.
#export_name("prism_window_create_wake_lifecycle_probe")
pub fn window_create_wake_lifecycle_probe(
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
      wake_lifecycle_probe_root,
      width~,
      height~,
      scale_factor~,
    ) {
    Ok(handle) => attach_window_handle(handle)
    Err(err) => {
      stub_store_last_window_error(window_error_to_code(err))
      0UL
    }
  }
}

///|
/// Creates a native surface slot (`"PRMS"` v1) probe window (`M-03.1`).
/// Returns packed 64-bit `WindowHandle` or `0UL`.
#export_name("prism_window_create_native_slot_probe")
pub fn window_create_native_slot_probe(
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
      native_slot_probe_root,
      width~,
      height~,
      scale_factor~,
    ) {
    Ok(handle) => attach_window_handle(handle)
    Err(err) => {
      stub_store_last_window_error(window_error_to_code(err))
      0UL
    }
  }
}

///|
/// Creates a multi-layer sandwich / focus / child popup / video probe window (`D-06`).
/// Returns packed 64-bit `WindowHandle` or `0UL`.
#export_name("prism_window_create_sandwich_probe")
pub fn window_create_sandwich_probe(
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
      sandwich_probe_root,
      width~,
      height~,
      scale_factor~,
    ) {
    Ok(handle) => attach_window_handle(handle)
    Err(err) => {
      stub_store_last_window_error(window_error_to_code(err))
      0UL
    }
  }
}

///|
/// Creates a multi-window generational desktop window mounting `custom_app_root`
/// with explicit initial `platform_tag` (`0 = MacOS`, `1 = Windows`) and opaque
/// `spawn_token` applied before Run-Once first-frame mount (`REQ-01`, `D-02`).
/// Returns packed 64-bit `WindowHandle` or `0UL`.
#export_name("prism_window_create_app_with_token")
pub fn window_create_app_with_token(
  width : Double,
  height : Double,
  scale_factor : Double,
  platform_tag : Int32,
  spawn_token : UInt64,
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
  let platform = match decode_platform_tag(platform_tag) {
    Some(p) => p
    None => {
      stub_store_last_window_error(ERR_INVALID_ARG)
      return 0UL
    }
  }
  if stub_has_window_vtable() == 0 {
    stub_store_last_window_error(ERR_NO_VTABLE)
    return 0UL
  }
  let initial_appearance = current_initial_appearance()
  let create_res = if registry.desktop.has_root(@app.APP_KIND_CUSTOM) {
    registry.desktop.create_window_by_kind(
      @app.APP_KIND_CUSTOM,
      width~,
      height~,
      scale_factor~,
      platform~,
      appearance=initial_appearance,
      spawn_token~,
    )
  } else {
    registry.desktop.create_window(
      custom_app_root,
      width~,
      height~,
      scale_factor~,
      platform~,
      appearance=initial_appearance,
      spawn_token~,
    )
  }
  match create_res {
    Ok(handle) => attach_window_handle(handle)
    Err(err) => {
      stub_store_last_window_error(window_error_to_code(err))
      0UL
    }
  }
}

///|
/// Creates a multi-window generational desktop window for built-in business
/// root `app_kind` (`0..4`) or `PRISM_APP_KIND_CUSTOM` (`100`) with explicit
/// initial `platform_tag` (`0 = MacOS`, `1 = Windows`) and opaque `spawn_token`
/// applied before Run-Once first-frame mount (`REQ-01`, `D-02`).
/// Returns packed 64-bit `WindowHandle` or `0UL`.
#export_name("prism_window_create_with_token")
pub fn window_create_with_token(
  app_kind : Int32,
  width : Double,
  height : Double,
  scale_factor : Double,
  platform_tag : Int32,
  spawn_token : UInt64,
) -> UInt64 {
  if app_kind == @app.APP_KIND_CUSTOM {
    return window_create_app_with_token(
      width, height, scale_factor, platform_tag, spawn_token,
    )
  }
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
  let platform = match decode_platform_tag(platform_tag) {
    Some(p) => p
    None => {
      stub_store_last_window_error(ERR_INVALID_ARG)
      return 0UL
    }
  }
  if stub_has_window_vtable() == 0 {
    stub_store_last_window_error(ERR_NO_VTABLE)
    return 0UL
  }
  let initial_appearance = current_initial_appearance()
  match
    registry.desktop.create_window_by_kind(
      app_kind,
      width~,
      height~,
      scale_factor~,
      platform~,
      appearance=initial_appearance,
      spawn_token~,
    ) {
    Ok(handle) => attach_window_handle(handle)
    Err(err) => {
      stub_store_last_window_error(window_error_to_code(err))
      0UL
    }
  }
}

///|
/// Creates a multi-window generational desktop window mounting `custom_app_root`
/// with explicit initial `platform_tag` (`0 = MacOS`, `1 = Windows`) applied
/// before Run-Once first-frame mount. Returns packed 64-bit `WindowHandle` or `0UL`.
#export_name("prism_window_create_app_with_platform")
pub fn window_create_app_with_platform(
  width : Double,
  height : Double,
  scale_factor : Double,
  platform_tag : Int32,
) -> UInt64 {
  window_create_app_with_token(width, height, scale_factor, platform_tag, 0UL)
}

///|
/// Creates a multi-window generational desktop window for built-in business
/// root `app_kind` (`0..4`) or `PRISM_APP_KIND_CUSTOM` (`100`) with explicit
/// initial `platform_tag` (`0 = MacOS`, `1 = Windows`) applied before Run-Once
/// first-frame mount. Returns packed 64-bit `WindowHandle` or `0UL`.
#export_name("prism_window_create_with_platform")
pub fn window_create_with_platform(
  app_kind : Int32,
  width : Double,
  height : Double,
  scale_factor : Double,
  platform_tag : Int32,
) -> UInt64 {
  window_create_with_token(
    app_kind, width, height, scale_factor, platform_tag, 0UL,
  )
}

///|
/// Creates a multi-window first-frame platform probe window mounting
/// `platform_probe_root` with explicit initial `platform_tag` (`0 = MacOS`,
/// `1 = Windows`) applied before Run-Once mount. Returns packed 64-bit
/// `WindowHandle` or `0UL`.
#export_name("prism_window_create_platform_probe_with_platform")
pub fn window_create_platform_probe_with_platform(
  width : Double,
  height : Double,
  scale_factor : Double,
  platform_tag : Int32,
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
  let platform = match decode_platform_tag(platform_tag) {
    Some(p) => p
    None => {
      stub_store_last_window_error(ERR_INVALID_ARG)
      return 0UL
    }
  }
  if stub_has_window_vtable() == 0 {
    stub_store_last_window_error(ERR_NO_VTABLE)
    return 0UL
  }
  match
    registry.desktop.create_window(
      platform_probe_root,
      width~,
      height~,
      scale_factor~,
      platform~,
    ) {
    Ok(handle) => attach_window_handle(handle)
    Err(err) => {
      stub_store_last_window_error(window_error_to_code(err))
      0UL
    }
  }
}

///|
/// Creates a multi-window image pipeline probe window mounting `image_probe_root`.
/// Returns packed 64-bit `WindowHandle` or `0UL`.
#export_name("prism_window_create_image_probe")
pub fn window_create_image_probe(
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
      image_probe_root,
      width~,
      height~,
      scale_factor~,
    ) {
    Ok(handle) => attach_window_handle(handle)
    Err(err) => {
      stub_store_last_window_error(window_error_to_code(err))
      0UL
    }
  }
}

///|
/// Creates a multi-window clock/Tooltip/AltGr/ScrollView probe window with
/// explicit initial `platform_tag` (`0 = MacOS`, `1 = Windows`).
#export_name("prism_window_create_clock_probe_with_platform")
pub fn window_create_clock_probe_with_platform(
  width : Double,
  height : Double,
  scale_factor : Double,
  platform_tag : Int32,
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
  let platform = match decode_platform_tag(platform_tag) {
    Some(p) => p
    None => {
      stub_store_last_window_error(ERR_INVALID_ARG)
      return 0UL
    }
  }
  if stub_has_window_vtable() == 0 {
    stub_store_last_window_error(ERR_NO_VTABLE)
    return 0UL
  }
  match
    registry.desktop.create_window(
      clock_probe_root,
      width~,
      height~,
      scale_factor~,
      platform~,
    ) {
    Ok(handle) => attach_window_handle(handle)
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
/// `on_frame_commit` returns). Pending `"PRMI"` image updates are delivered
/// strictly BEFORE `on_frame_commit`.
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
  match registry.desktop.split_overlay_plane(handle) {
    Ok(true) =>
      if stub_has_window_overlay_vtable() == 0 {
        return ERR_NO_VTABLE
      }
    Ok(false) => ()
    Err(err) => return window_error_to_code(err)
  }
  match registry.desktop.render_frame_wire(handle, measurer) {
    Ok(commit_bytes) => {
      emit_window_image_guarded(window_handle, handle)
      emit_window_commit_guarded(window_handle, commit_bytes)
      emit_window_overlay_commit_guarded(window_handle, handle)
      emit_window_native_slot_guarded(window_handle, handle)
      drain_window_lifecycle_guarded(window_handle, handle)
      emit_window_a11y_guarded(window_handle, handle)
      emit_window_menu_guarded(window_handle, handle)
      STATUS_OK
    }
    Err(err) => window_error_to_code(err)
  }
}

///|
/// Strictly decodes and dispatches an uplink `HostEvent` wire buffer to
/// `window_handle` (`#borrow(event_bytes)`) WITHOUT triggering layout solve,
/// `SceneGraph::flush_frame`, or `on_frame_commit` delivery (enabling VSync
/// high-frequency input coalescing). `HostEvent::Close` still immediately tears
/// down the window and emits its teardown callbacks (including `"PRMI"` full reset).
#export_name("prism_window_dispatch_event_only_wire")
#borrow(event_bytes)
pub fn window_dispatch_event_only_wire(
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
  match registry.desktop.split_overlay_plane(handle) {
    Ok(true) =>
      if stub_has_window_overlay_vtable() == 0 {
        return ERR_NO_VTABLE
      }
    Ok(false) => ()
    Err(err) => return window_error_to_code(err)
  }
  match
    registry.desktop.dispatch_event_wire_only(handle, event_bytes, measurer) {
    Ok(None) => {
      drain_window_lifecycle_guarded(window_handle, handle)
      STATUS_OK
    }
    Ok(Some(teardown_bytes)) => {
      if !registry.desktop.is_window_alive(handle) {
        registry.window_measurers.remove(window_handle)
      }
      emit_window_image_guarded(window_handle, handle)
      emit_window_commit_guarded(window_handle, teardown_bytes)
      emit_window_overlay_commit_guarded(window_handle, handle)
      emit_window_native_slot_guarded(window_handle, handle)
      drain_window_lifecycle_guarded(window_handle, handle)
      emit_window_a11y_guarded(window_handle, handle)
      emit_window_menu_guarded(window_handle, handle)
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
  match registry.desktop.split_overlay_plane(handle) {
    Ok(true) =>
      if stub_has_window_overlay_vtable() == 0 {
        return ERR_NO_VTABLE
      }
    Ok(false) => ()
    Err(err) => return window_error_to_code(err)
  }
  match registry.desktop.dispatch_event_wire(handle, event_bytes, measurer) {
    Ok(commit_bytes) => {
      if !registry.desktop.is_window_alive(handle) {
        registry.window_measurers.remove(window_handle)
      }
      emit_window_image_guarded(window_handle, handle)
      emit_window_commit_guarded(window_handle, commit_bytes)
      emit_window_overlay_commit_guarded(window_handle, handle)
      emit_window_native_slot_guarded(window_handle, handle)
      drain_window_lifecycle_guarded(window_handle, handle)
      emit_window_a11y_guarded(window_handle, handle)
      emit_window_menu_guarded(window_handle, handle)
      STATUS_OK
    }
    Err(err) => window_error_to_code(err)
  }
}

///|
/// Enables (`enabled != 0`) or disables (`enabled == 0`) dual-plane overlay
/// separation (`BASE_PLANE` vs `OVERLAY_PLANE`) for `window_handle`.
/// Enabling requires an installed global overlay vtable (`ERR_NO_VTABLE`).
#export_name("prism_window_set_split_overlay_plane")
pub fn window_set_split_overlay_plane(
  window_handle : UInt64,
  enabled : Int32,
) -> Int32 {
  if registry.in_host_callback {
    return ERR_REENTRANCY
  }
  let enable = enabled != 0
  if enable && stub_has_window_overlay_vtable() == 0 {
    return ERR_NO_VTABLE
  }
  let handle = match @wire.WindowHandle::from_u64(window_handle) {
    Some(h) => h
    None => return ERR_STALE_WINDOW
  }
  match registry.desktop.set_split_overlay_plane(handle, enable) {
    Ok(_) => STATUS_OK
    Err(err) => window_error_to_code(err)
  }
}

///|
/// Explicitly confirms candidate `frame_seq` for `window_handle` on the overlay
/// plane (`split_overlay_plane == true`).
#export_name("prism_window_ack_overlay_frame")
pub fn window_ack_overlay_frame(
  window_handle : UInt64,
  frame_seq : Int32,
) -> Int32 {
  if registry.in_host_callback {
    return ERR_REENTRANCY
  }
  let handle = match @wire.WindowHandle::from_u64(window_handle) {
    Some(h) => h
    None => return ERR_STALE_WINDOW
  }
  match registry.desktop.ack_overlay_frame(handle, frame_seq) {
    Ok(_) => STATUS_OK
    Err(err) => window_error_to_code(err)
  }
}

///|
/// Explicitly rejects candidate `frame_seq` for `window_handle` on the overlay
/// plane, discarding `pending_commit`, preserving `host_confirmed_ids`, and
/// marking both planes dirty for next-frame resynchronization.
#export_name("prism_window_reject_overlay_frame")
pub fn window_reject_overlay_frame(
  window_handle : UInt64,
  frame_seq : Int32,
) -> Int32 {
  if registry.in_host_callback {
    return ERR_REENTRANCY
  }
  let handle = match @wire.WindowHandle::from_u64(window_handle) {
    Some(h) => h
    None => return ERR_STALE_WINDOW
  }
  match registry.desktop.reject_overlay_frame(handle, frame_seq) {
    Ok(_) => STATUS_OK
    Err(err) => window_error_to_code(err)
  }
}

///|
/// Non-reentrant overlay hit-test at logical coordinates `(logical_x, logical_y)`.
/// Returns `1` when hitting an active overlay panel or intercepting backdrop,
/// `0` on transparent pass-through areas or non-finite coordinates, or negative
/// `PRISM_ERR_*` (`ERR_REENTRANCY`, `ERR_STALE_WINDOW`).
#export_name("prism_window_hit_test_overlay")
pub fn window_hit_test_overlay(
  window_handle : UInt64,
  logical_x : Double,
  logical_y : Double,
) -> Int32 {
  if registry.in_host_callback {
    return ERR_REENTRANCY
  }
  let handle = match @wire.WindowHandle::from_u64(window_handle) {
    Some(h) => h
    None => return ERR_STALE_WINDOW
  }
  match registry.desktop.hit_test_overlay(handle, logical_x, logical_y) {
    Ok(true) => 1
    Ok(false) => 0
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
      emit_window_image_guarded(window_handle, handle)
      emit_window_commit_guarded(window_handle, commit_bytes)
      emit_window_overlay_commit_guarded(window_handle, handle)
      emit_window_native_slot_guarded(window_handle, handle)
      emit_window_a11y_guarded(window_handle, handle)
      emit_window_menu_guarded(window_handle, handle)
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
/// Configures the desktop platform kind (`0 = MacOS`, `1 = Windows`) on a live window.
#export_name("prism_window_set_platform")
pub fn window_set_platform(
  window_handle : UInt64,
  platform_tag : Int32,
) -> Int32 {
  if registry.in_host_callback {
    return ERR_REENTRANCY
  }
  let platform = if platform_tag == PLATFORM_TAG_MACOS {
    @focus.PlatformKind::MacOS
  } else if platform_tag == PLATFORM_TAG_WINDOWS {
    @focus.PlatformKind::Windows
  } else {
    return ERR_INVALID_ARG
  }
  let handle = match @wire.WindowHandle::from_u64(window_handle) {
    Some(h) => h
    None => return ERR_STALE_WINDOW
  }
  match registry.desktop.set_window_platform(handle, platform) {
    Ok(_) => STATUS_OK
    Err(err) => window_error_to_code(err)
  }
}

///|
/// Queries non-reentrant `InteractionState` for a live window into the C stub
/// readback buffer (`prism_spine_read_last_interaction_state`).
#export_name("prism_window_query_interaction_state")
pub fn window_query_interaction_state(window_handle : UInt64) -> Int32 {
  if registry.in_host_callback {
    return ERR_REENTRANCY
  }
  let handle = match @wire.WindowHandle::from_u64(window_handle) {
    Some(h) => h
    None => return ERR_STALE_WINDOW
  }
  match registry.desktop.query_interaction_state(handle) {
    Ok(state) => {
      let ro = match registry.desktop.has_focused_readonly_text_editor(handle) {
        Ok(b) => b
        Err(_) => false
      }
      let can_redo = match registry.desktop.focused_editor_can_redo(handle) {
        Ok(b) => b
        Err(_) => false
      }
      store_interaction_record(state, ro, can_redo)
      STATUS_OK
    }
    Err(err) => window_error_to_code(err)
  }
}

///|
/// Queries the world-space rectangle for UTF-16 range `(start, len)` in the
/// focused editor of a live window (`prism_spine_read_last_ime_rect`).
#export_name("prism_window_query_ime_rect_for_range")
pub fn window_query_ime_rect_for_range(
  window_handle : UInt64,
  start : Int32,
  len : Int32,
) -> Int32 {
  if registry.in_host_callback {
    return ERR_REENTRANCY
  }
  let handle = match @wire.WindowHandle::from_u64(window_handle) {
    Some(h) => h
    None => return ERR_STALE_WINDOW
  }
  match registry.desktop.query_ime_rect_for_range(handle, start, len) {
    Ok(Some((rect, actual_start, actual_len))) => {
      stub_store_ime_rect(
        1,
        actual_start,
        actual_len,
        rect.min_x(),
        rect.min_y(),
        rect.width(),
        rect.height(),
      )
      STATUS_OK
    }
    Ok(None) => {
      stub_store_ime_rect(0, 0, 0, 0.0, 0.0, 0.0, 0.0)
      STATUS_OK
    }
    Err(err) => window_error_to_code(err)
  }
}

///|
/// Queries the UTF-16 substring and snapped range `(start, len)` in the focused
/// editor of a live window (`prism_spine_read_last_ime_substring`).
#export_name("prism_window_query_ime_substring")
pub fn window_query_ime_substring(
  window_handle : UInt64,
  start : Int32,
  len : Int32,
) -> Int32 {
  if registry.in_host_callback {
    return ERR_REENTRANCY
  }
  let handle = match @wire.WindowHandle::from_u64(window_handle) {
    Some(h) => h
    None => return ERR_STALE_WINDOW
  }
  match registry.desktop.query_ime_substring(handle, start, len) {
    Ok(Some((substr, actual_start, actual_len))) => {
      stub_store_ime_substring(1, actual_start, actual_len, substr)
      STATUS_OK
    }
    Ok(None) => {
      stub_store_ime_substring(0, 0, 0, "")
      STATUS_OK
    }
    Err(err) => window_error_to_code(err)
  }
}

///|
/// Queries the unified `WorkspaceSnapshot` for a live `APP_KIND_WORKSPACE`
/// window (`prism_spine_read_last_workspace_snapshot`). Returns
/// `PRISM_ERR_NOT_AVAILABLE` for live non-workspace windows.
#export_name("prism_window_query_workspace_snapshot")
pub fn window_query_workspace_snapshot(window_handle : UInt64) -> Int32 {
  if registry.in_host_callback {
    return ERR_REENTRANCY
  }
  let handle = match @wire.WindowHandle::from_u64(window_handle) {
    Some(h) => h
    None => return ERR_STALE_WINDOW
  }
  match registry.desktop.query_workspace_snapshot(handle) {
    Ok(Some(snap)) => {
      store_workspace_snapshot_record(snap)
      STATUS_OK
    }
    Ok(None) => ERR_NOT_AVAILABLE
    Err(err) => window_error_to_code(err)
  }
}

///|
/// Requests a `full_reset` accessibility update on the next rendered frame of `window_handle`.
#export_name("prism_window_request_a11y_full_reset")
pub fn window_request_a11y_full_reset(window_handle : UInt64) -> Int32 {
  if registry.in_host_callback {
    return ERR_REENTRANCY
  }
  let handle = match @wire.WindowHandle::from_u64(window_handle) {
    Some(h) => h
    None => return ERR_STALE_WINDOW
  }
  match registry.desktop.request_a11y_full_reset(handle) {
    Ok(_) => STATUS_OK
    Err(err) => window_error_to_code(err)
  }
}

///|
/// Requests a `full_reset` menu update on the next rendered frame of `window_handle`.
#export_name("prism_window_request_menu_full_reset")
pub fn window_request_menu_full_reset(window_handle : UInt64) -> Int32 {
  if registry.in_host_callback {
    return ERR_REENTRANCY
  }
  let handle = match @wire.WindowHandle::from_u64(window_handle) {
    Some(h) => h
    None => return ERR_STALE_WINDOW
  }
  match registry.desktop.request_menu_full_reset(handle) {
    Ok(_) => STATUS_OK
    Err(err) => window_error_to_code(err)
  }
}

///|
/// Requests a `full_reset` `"PRMI"` image update on the next rendered frame of `window_handle`.
#export_name("prism_window_request_image_full_reset")
pub fn window_request_image_full_reset(window_handle : UInt64) -> Int32 {
  if registry.in_host_callback {
    return ERR_REENTRANCY
  }
  let handle = match @wire.WindowHandle::from_u64(window_handle) {
    Some(h) => h
    None => return ERR_STALE_WINDOW
  }
  match registry.desktop.request_image_full_reset(handle) {
    Ok(_) => STATUS_OK
    Err(err) => window_error_to_code(err)
  }
}

///|
/// Requests a `full_reset` `"PRMS"` native slot update on the next rendered frame of `window_handle`.
#export_name("prism_window_request_native_slot_full_reset")
pub fn window_request_native_slot_full_reset(window_handle : UInt64) -> Int32 {
  if registry.in_host_callback {
    return ERR_REENTRANCY
  }
  let handle = match @wire.WindowHandle::from_u64(window_handle) {
    Some(h) => h
    None => return ERR_STALE_WINDOW
  }
  match registry.desktop.request_native_slot_full_reset(handle) {
    Ok(_) => STATUS_OK
    Err(err) => window_error_to_code(err)
  }
}

///|
fn decode_explicit_image_id_opt(
  raw_id : Int32,
) -> Result[@locus.ImageId?, Int32] {
  if raw_id == 0 {
    Ok(None)
  } else if raw_id < 0 {
    Err(ERR_INVALID_ARG)
  } else {
    Ok(Some(@locus.ImageId::from_raw(raw_id)))
  }
}

///|
fn decode_utf16_le_bytes_to_string(path_utf16_le : Bytes) -> Result[String, Int32] {
  let len = path_utf16_le.length()
  if len < 2 || (len & 1) != 0 {
    return Err(ERR_INVALID_ARG)
  }
  let owned = path_utf16_le[:].to_owned()
  Ok(owned.to_unchecked_string(offset=0, len~))
}

///|
/// Registers an RGBA8 image into MoonBit's `DesktopRuntime` image registry for
/// `window_handle` (emitted via `"PRMI"` on the next frame). Pass `image_id == 0`
/// to auto-allocate a positive 31-bit ID. Returns the assigned `image_id > 0`
/// or negative `PRISM_ERR_*`.
#export_name("prism_window_register_image_rgba8")
#borrow(pixel_bytes)
pub fn window_register_image_rgba8(
  window_handle : UInt64,
  image_id : Int32,
  width : Int32,
  height : Int32,
  stride : Int32,
  pixel_bytes : Bytes,
) -> Int32 {
  if registry.in_host_callback {
    return ERR_REENTRANCY
  }
  let handle = match @wire.WindowHandle::from_u64(window_handle) {
    Some(h) => h
    None => return ERR_STALE_WINDOW
  }
  let id_opt = match decode_explicit_image_id_opt(image_id) {
    Ok(v) => v
    Err(c) => return c
  }
  let owned = pixel_bytes[:].to_owned()
  match
    registry.desktop.register_image_rgba8(
      handle,
      width~,
      height~,
      owned,
      stride~,
      id?=id_opt,
    ) {
    Ok(assigned) => assigned.to_raw()
    Err(err) => window_error_to_code(err)
  }
}

///|
/// Registers PNG or JPEG encoded bytes into MoonBit's `DesktopRuntime` image
/// registry for `window_handle`. Pass `image_id == 0` to auto-allocate.
/// Returns the assigned `image_id > 0` or negative `PRISM_ERR_*`.
#export_name("prism_window_register_image_encoded")
#borrow(encoded_bytes)
pub fn window_register_image_encoded(
  window_handle : UInt64,
  image_id : Int32,
  encoded_bytes : Bytes,
) -> Int32 {
  if registry.in_host_callback {
    return ERR_REENTRANCY
  }
  let handle = match @wire.WindowHandle::from_u64(window_handle) {
    Some(h) => h
    None => return ERR_STALE_WINDOW
  }
  let id_opt = match decode_explicit_image_id_opt(image_id) {
    Ok(v) => v
    Err(c) => return c
  }
  let owned = encoded_bytes[:].to_owned()
  match registry.desktop.register_image_encoded(handle, owned, id?=id_opt) {
    Ok(assigned) => assigned.to_raw()
    Err(err) => window_error_to_code(err)
  }
}

///|
/// Registers a UTF-16 LE local file path into MoonBit's `DesktopRuntime` image
/// registry for `window_handle`. Pass `image_id == 0` to auto-allocate.
/// Returns the assigned `image_id > 0` or negative `PRISM_ERR_*`.
#export_name("prism_window_register_image_file")
#borrow(path_utf16_le)
pub fn window_register_image_file(
  window_handle : UInt64,
  image_id : Int32,
  path_utf16_le : Bytes,
) -> Int32 {
  if registry.in_host_callback {
    return ERR_REENTRANCY
  }
  let handle = match @wire.WindowHandle::from_u64(window_handle) {
    Some(h) => h
    None => return ERR_STALE_WINDOW
  }
  let id_opt = match decode_explicit_image_id_opt(image_id) {
    Ok(v) => v
    Err(c) => return c
  }
  let path = match decode_utf16_le_bytes_to_string(path_utf16_le) {
    Ok(p) => p
    Err(c) => return c
  }
  match registry.desktop.register_image_file(handle, path, id?=id_opt) {
    Ok(assigned) => assigned.to_raw()
    Err(err) => window_error_to_code(err)
  }
}

///|
/// Updates an already registered `image_id` on `window_handle` with RGBA8 bytes.
#export_name("prism_window_update_image_rgba8")
#borrow(pixel_bytes)
pub fn window_update_image_rgba8(
  window_handle : UInt64,
  image_id : Int32,
  width : Int32,
  height : Int32,
  stride : Int32,
  pixel_bytes : Bytes,
) -> Int32 {
  if registry.in_host_callback {
    return ERR_REENTRANCY
  }
  if image_id < 1 {
    return ERR_INVALID_ARG
  }
  let handle = match @wire.WindowHandle::from_u64(window_handle) {
    Some(h) => h
    None => return ERR_STALE_WINDOW
  }
  let owned = pixel_bytes[:].to_owned()
  match
    registry.desktop.update_image_rgba8(
      handle,
      @locus.ImageId::from_raw(image_id),
      width~,
      height~,
      owned,
      stride~,
    ) {
    Ok(_) => STATUS_OK
    Err(err) => window_error_to_code(err)
  }
}

///|
/// Updates an already registered `image_id` on `window_handle` with PNG/JPEG bytes.
#export_name("prism_window_update_image_encoded")
#borrow(encoded_bytes)
pub fn window_update_image_encoded(
  window_handle : UInt64,
  image_id : Int32,
  encoded_bytes : Bytes,
) -> Int32 {
  if registry.in_host_callback {
    return ERR_REENTRANCY
  }
  if image_id < 1 {
    return ERR_INVALID_ARG
  }
  let handle = match @wire.WindowHandle::from_u64(window_handle) {
    Some(h) => h
    None => return ERR_STALE_WINDOW
  }
  let owned = encoded_bytes[:].to_owned()
  match
    registry.desktop.update_image_encoded(
      handle,
      @locus.ImageId::from_raw(image_id),
      owned,
    ) {
    Ok(_) => STATUS_OK
    Err(err) => window_error_to_code(err)
  }
}

///|
/// Updates an already registered `image_id` on `window_handle` with a UTF-16 LE file path.
#export_name("prism_window_update_image_file")
#borrow(path_utf16_le)
pub fn window_update_image_file(
  window_handle : UInt64,
  image_id : Int32,
  path_utf16_le : Bytes,
) -> Int32 {
  if registry.in_host_callback {
    return ERR_REENTRANCY
  }
  if image_id < 1 {
    return ERR_INVALID_ARG
  }
  let handle = match @wire.WindowHandle::from_u64(window_handle) {
    Some(h) => h
    None => return ERR_STALE_WINDOW
  }
  let path = match decode_utf16_le_bytes_to_string(path_utf16_le) {
    Ok(p) => p
    Err(c) => return c
  }
  match
    registry.desktop.update_image_file(
      handle,
      @locus.ImageId::from_raw(image_id),
      path,
    ) {
    Ok(_) => STATUS_OK
    Err(err) => window_error_to_code(err)
  }
}

///|
/// Releases an image `image_id` from MoonBit's `DesktopRuntime` image registry
/// for `window_handle`. Returns `1` if released, `0` if absent, or negative `PRISM_ERR_*`.
#export_name("prism_window_release_image")
pub fn window_release_image(window_handle : UInt64, image_id : Int32) -> Int32 {
  if registry.in_host_callback {
    return ERR_REENTRANCY
  }
  if image_id < 1 {
    return ERR_INVALID_ARG
  }
  let handle = match @wire.WindowHandle::from_u64(window_handle) {
    Some(h) => h
    None => return ERR_STALE_WINDOW
  }
  match
    registry.desktop.release_image(handle, @locus.ImageId::from_raw(image_id)) {
    Ok(released) => bool_to_i32(released)
    Err(err) => window_error_to_code(err)
  }
}

///|
/// Queries non-reentrant `@shell.DragFeedback` (plus all normalized dropped
/// paths) for a live window into the C stub readback buffers.
#export_name("prism_window_query_drag_feedback")
pub fn window_query_drag_feedback(window_handle : UInt64) -> Int32 {
  if registry.in_host_callback {
    return ERR_REENTRANCY
  }
  let handle = match @wire.WindowHandle::from_u64(window_handle) {
    Some(h) => h
    None => return ERR_STALE_WINDOW
  }
  match registry.desktop.query_drag_feedback(handle) {
    Ok(fb) => {
      store_drag_feedback_record(fb)
      STATUS_OK
    }
    Err(err) => window_error_to_code(err)
  }
}

///|
/// Snapshots the optional initial native `WindowConfig` registered via
/// `set_initial_window_config` into the C stub readback buffer
/// (`prism_spine_read_last_initial_window_config`). Returns `PRISM_OK` (`0`)
/// or `PRISM_ERR_REENTRANCY`.
#export_name("prism_query_initial_window_config")
pub fn query_initial_window_config() -> Int32 {
  if registry.in_host_callback {
    return ERR_REENTRANCY
  }
  match registry.initial_window_config {
    Some(cfg) =>
      stub_store_initial_window_config(
        1,
        encode_platform_tag(cfg.platform),
        encode_window_mode_tag(cfg.window_mode),
        encode_window_appearance_tag(cfg.appearance),
        bool_to_i32(cfg.vsync_coalescing),
        cfg.caret_blink_ms,
        cfg.width,
        cfg.height,
        cfg.scale_factor,
        cfg.min_width,
        cfg.min_height,
        cfg.max_width,
        cfg.max_height,
        cfg.title,
      )
    None =>
      stub_store_initial_window_config(
        0, 0, 0, 0, 0, 0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, "",
      )
  }
  STATUS_OK
}

///|
/// Test-probe fixture helper exercising `register_app_root`,
/// `clear_registered_app_root`, `set_initial_window_config`, and
/// `clear_initial_window_config` from native C11 / macOS / Windows harnesses.
/// Modes: `0 = clear all`, `1 = v1 root + onscreen dark config`,
/// `2 = v2 root + headless light empty-title config`, `3 = v1 root + no config`,
/// `4 = shortcut/performKeyEquivalent probe root + no config`.
#export_name("prism_probe_configure_external_app")
pub fn probe_configure_external_app(mode : Int32) -> Int32 {
  if registry.in_host_callback {
    return ERR_REENTRANCY
  }
  if mode == 0 {
    clear_registered_app_root()
    ignore(unregister_app_root_for_kind(101))
    ignore(unregister_app_root_for_kind(102))
    clear_initial_window_config()
    STATUS_OK
  } else if mode == 1 {
    register_app_root(external_probe_root_v1)
    set_initial_window_config(
      @app.WindowConfig::onscreen(
        width=960.0,
        height=540.0,
        scale_factor=1.5,
        platform=@focus.PlatformKind::Windows,
        title="Prism External Probe 🚀",
        min_width=400.0,
        min_height=300.0,
        max_width=2560.0,
        max_height=1440.0,
        appearance=@app.WindowAppearance::Dark,
        vsync_coalescing=true,
        caret_blink_ms=420,
      ),
    )
    STATUS_OK
  } else if mode == 2 {
    register_app_root(external_probe_root_v2)
    set_initial_window_config(
      @app.WindowConfig::new(
        width=640.0,
        height=480.0,
        scale_factor=1.0,
        platform=@focus.PlatformKind::MacOS,
        window_mode=@app.WindowMode::Headless,
        title="",
        min_width=200.0,
        min_height=150.0,
        max_width=1920.0,
        max_height=1080.0,
        appearance=@app.WindowAppearance::Light,
        vsync_coalescing=false,
        caret_blink_ms=0,
      ),
    )
    STATUS_OK
  } else if mode == 3 {
    register_app_root(external_probe_root_v1)
    clear_initial_window_config()
    STATUS_OK
  } else if mode == 4 {
    register_app_root(shortcut_probe_root)
    clear_initial_window_config()
    STATUS_OK
  } else if mode == 5 {
    register_app_root(appearance_probe_root)
    clear_initial_window_config()
    STATUS_OK
  } else if mode == 6 {
    register_app_root(editor_reactivity_clipboard_probe_root)
    clear_initial_window_config()
    STATUS_OK
  } else if mode == 7 {
    register_app_root(virtual_convergence_probe_root)
    ignore(unregister_app_root_for_kind(101))
    ignore(unregister_app_root_for_kind(102))
    clear_initial_window_config()
    STATUS_OK
  } else if mode == 8 {
    register_app_root(secure_editor_probe_root)
    ignore(unregister_app_root_for_kind(101))
    ignore(unregister_app_root_for_kind(102))
    clear_initial_window_config()
    STATUS_OK
  } else if mode == 9 {
    register_app_root(custom_kind_100_probe_root)
    register_app_root_for_kind(101, custom_kind_101_probe_root)
    register_app_root_for_kind(102, custom_kind_102_probe_root)
    set_initial_window_config(
      @app.WindowConfig::onscreen(
        width=420.0,
        height=240.0,
        scale_factor=1.0,
        platform=@focus.PlatformKind::MacOS,
        title="F03 MultiKind Dark",
        appearance=@app.WindowAppearance::Dark,
        vsync_coalescing=false,
        caret_blink_ms=0,
      ),
    )
    STATUS_OK
  } else if mode == 10 {
    clear_registered_app_root()
    register_app_root_for_kind(101, custom_kind_101_probe_root)
    ignore(unregister_app_root_for_kind(102))
    set_initial_window_config(
      @app.WindowConfig::onscreen(
        width=420.0,
        height=240.0,
        scale_factor=1.0,
        platform=@focus.PlatformKind::MacOS,
        title="F03 MultiKind Light",
        appearance=@app.WindowAppearance::Light,
        vsync_coalescing=false,
        caret_blink_ms=0,
      ),
    )
    STATUS_OK
  } else if mode == 11 {
    register_app_root(multiwindow_token_raise_probe_root)
    ignore(unregister_app_root_for_kind(101))
    ignore(unregister_app_root_for_kind(102))
    clear_initial_window_config()
    STATUS_OK
  } else if mode == 12 {
    register_app_root(ctx => {
      readonly_editor_collab_probe_root(ctx, include_menu_y=true)
    })
    ignore(unregister_app_root_for_kind(101))
    ignore(unregister_app_root_for_kind(102))
    clear_initial_window_config()
    STATUS_OK
  } else if mode == 13 {
    register_app_root(ctx => {
      readonly_editor_collab_probe_root(ctx, include_menu_y=false)
    })
    ignore(unregister_app_root_for_kind(101))
    ignore(unregister_app_root_for_kind(102))
    clear_initial_window_config()
    STATUS_OK
  } else if mode == 14 {
    register_app_root(ctx => {
      first_frame_lifecycle_probe_root(
        ctx,
        include_popups=true,
        force_close=true,
      )
    })
    ignore(unregister_app_root_for_kind(101))
    ignore(unregister_app_root_for_kind(102))
    clear_initial_window_config()
    STATUS_OK
  } else if mode == 15 {
    register_app_root(ctx => {
      first_frame_lifecycle_probe_root(
        ctx,
        include_popups=false,
        force_close=false,
      )
    })
    ignore(unregister_app_root_for_kind(101))
    ignore(unregister_app_root_for_kind(102))
    clear_initial_window_config()
    STATUS_OK
  } else if mode == 16 {
    register_app_root(dual_keyless_editors_ime_probe_root)
    ignore(unregister_app_root_for_kind(101))
    ignore(unregister_app_root_for_kind(102))
    clear_initial_window_config()
    STATUS_OK
  } else if mode == 17 {
    register_app_root(single_editor_focusable_panel_ime_probe_root)
    ignore(unregister_app_root_for_kind(101))
    ignore(unregister_app_root_for_kind(102))
    clear_initial_window_config()
    STATUS_OK
  } else {
    ERR_INVALID_ARG
  }
}

///|
/// Probe root with a single editable `TextEditor` (x=8..328, y=8..48) inside a
/// `BoxBuilder::focusable(true)` panel with clickable blank space below (e.g.
/// y=120) to verify `1 -> 0` active-IME blur cancellation and clean `0 -> 1`
/// refocus without residual preedit (`REQ-01`).
fn single_editor_focusable_panel_ime_probe_root(ctx : @app.ViewCtx) -> Unit {
  let text = ctx.atom("alpha")
  ctx.set_menu_bar((bar, scope) => {
    let menu = bar.add_submenu("SingleEditorPanelIME", scope~)
    let add_cmd = (raw_id : Int32, title : String, action : () -> Unit) => {
      let cid = match @shell.MenuCommandId::from_raw(raw_id) {
        Some(id) => id
        None => bar.allocate_command_id()
      }
      ignore(bar.add_action(title, cid, parent=menu, on_command=action, scope~))
    }
    add_cmd(975, "BlurAll", () => {
      ignore(ctx.focus_manager().clear_focus())
    })
    add_cmd(976, "SyncTextToTitle", () => {
      ignore(ctx.request_set_window_title("T=" + text.peek()))
    })
  })
  @app.box(ctx)
  ..focusable(true)
  ..style(
    @layout.flex_column()
    .with_size(
      @layout.px(ctx.viewport_width()),
      @layout.px(ctx.viewport_height()),
    )
    .with_padding(@layout.edges_uniform(8.0))
    .with_row_gap(@layout.lp_px(12.0)),
  )
  ..children(body => {
    @app.text_editor(
      body,
      initial_text="alpha",
      config=@editor.EditorConfig::new(single_line=true),
      style=@editor.EditorViewStyle::new(
        box_style=@layout.flex_column().with_size(
          @layout.px(320.0),
          @layout.px(40.0),
        ),
        blur_policy=@editor.BlurPolicy::CancelComposition,
      ),
      focused=false,
      a11y_name="SinglePanelEditor",
    )
    ..on_input(v => text.set(v))
    .mount()
  })
  .mount()
}

///|
/// Probe root with two editable `TextEditor` widgets without explicit
/// `focus_key` stacked vertically (A at y=8..48, B at y=60..100) to verify
/// cross-editor OS IME cancellation on direct click focus switch (`REQ-05`).
fn dual_keyless_editors_ime_probe_root(ctx : @app.ViewCtx) -> Unit {
  let text_a = ctx.atom("alpha")
  let text_b = ctx.atom("beta")
  ctx.set_menu_bar((bar, scope) => {
    let menu = bar.add_submenu("DualKeylessIME", scope~)
    let add_cmd = (raw_id : Int32, title : String, action : () -> Unit) => {
      let cid = match @shell.MenuCommandId::from_raw(raw_id) {
        Some(id) => id
        None => bar.allocate_command_id()
      }
      ignore(bar.add_action(title, cid, parent=menu, on_command=action, scope~))
    }
    add_cmd(975, "BlurAll", () => {
      ignore(ctx.focus_manager().clear_focus())
    })
    add_cmd(976, "SyncTextsToTitle", () => {
      ignore(
        ctx.request_set_window_title(
          "A=" + text_a.peek() + "|B=" + text_b.peek(),
        ),
      )
    })
  })
  @app.box(ctx)
  ..style(
    @layout.flex_column()
    .with_size(
      @layout.px(ctx.viewport_width()),
      @layout.px(ctx.viewport_height()),
    )
    .with_padding(@layout.edges_uniform(8.0))
    .with_row_gap(@layout.lp_px(12.0)),
  )
  ..children(body => {
    @app.text_editor(
      body,
      initial_text="alpha",
      config=@editor.EditorConfig::new(single_line=true),
      style=@editor.EditorViewStyle::new(
        box_style=@layout.flex_column().with_size(
          @layout.px(320.0),
          @layout.px(40.0),
        ),
      ),
      focused=false,
      a11y_name="KeylessEditorA",
    )
    ..on_input(v => text_a.set(v))
    .mount()

    @app.text_editor(
      body,
      initial_text="beta",
      config=@editor.EditorConfig::new(single_line=true),
      style=@editor.EditorViewStyle::new(
        box_style=@layout.flex_column().with_size(
          @layout.px(320.0),
          @layout.px(40.0),
        ),
      ),
      focused=false,
      a11y_name="KeylessEditorB",
    )
    ..on_input(v => text_b.set(v))
    .mount()
  })
  .mount()
}

///|
/// Probe root synchronously emitting `WindowLifecycleRequest` variants inside
/// Run-Once `root(ctx)` (before `attach_window_handle` installs the live hook)
/// to verify two-phase non-reentrant first-frame drain across C11/macOS/Windows
/// (`PRISM-P1-01`, `D-01`).
fn first_frame_lifecycle_probe_root(
  ctx : @app.ViewCtx,
  include_popups~ : Bool,
  force_close~ : Bool,
) -> Unit {
  @app.box(ctx)
  ..style(
    @layout.flex_column()
    .with_size(
      @layout.px(ctx.viewport_width()),
      @layout.px(ctx.viewport_height()),
    )
    .with_padding(@layout.edges_uniform(8.0)),
  )
  ..children(body => {
    @app.static_text(body, "FirstFrameLifecycleProbe").mount()
    @app.native_slot(
      body,
      slot_id=1,
      kind=@app.NativeSlotKind::ExternalView,
      z_order=1,
    )
    ..style(@layout.block_style().with_size(@layout.px(160.0), @layout.px(64.0)))
    .mount()
  })
  .mount()

  ignore(ctx.request_set_window_title("RunOnce Title 标题 ✨"))
  ignore(ctx.request_set_appearance(@app.WindowAppearance::Dark))
  ignore(
    ctx.request_open_window(
      app_kind=@app.APP_KIND_COUNTER,
      width=480.0,
      height=320.0,
      title="RunOnce Child 窗口",
      flags=5,
      spawn_token=0xDEAD1234BEEF5678UL,
    ),
  )
  ignore(ctx.request_raise_window(ctx.window_handle()))
  ignore(ctx.request_focus_native_slot(1))
  if include_popups {
    ignore(
      ctx.request_open_child_popup(
        popup_id=42,
        x=16.0,
        y=24.0,
        width=180.0,
        height=96.0,
        flags=1,
      ),
    )
    ignore(
      ctx.request_update_child_popup_frame(
        popup_id=42,
        x=28.0,
        y=36.0,
        width=210.0,
        height=110.0,
        visible=true,
      ),
    )
  }
  ignore(ctx.request_close_window(force=force_close))
}

///|
fn multiwindow_token_raise_probe_root(ctx : @app.ViewCtx) -> Unit {
  let h = ctx.window_handle()
  let tok = ctx.spawn_token()
  let label = "MW_CTX H=" + h.to_u64().to_string() + " T=" + tok.to_string()

  ctx.set_menu_bar((bar, scope) => {
    let menu = bar.add_submenu("MWTokenProbe", scope~)
    let add_cmd = (raw_id : Int32, title : String, action : () -> Unit) => {
      let cid = match @shell.MenuCommandId::from_raw(raw_id) {
        Some(id) => id
        None => bar.allocate_command_id()
      }
      ignore(bar.add_action(title, cid, parent=menu, on_command=action, scope~))
    }
    add_cmd(961, "OpenChildWithToken", () => {
      ignore(
        ctx.request_open_window(
          app_kind=@app.APP_KIND_CUSTOM,
          width=360.0,
          height=240.0,
          title="SpawnedChild",
          flags=2,
          spawn_token=0x1122334455667788UL,
        ),
      )
    })
    add_cmd(962, "RaiseSelf", () => {
      ignore(ctx.request_raise_window(h))
    })
    add_cmd(963, "RaiseWin1Gen1", () => {
      ignore(
        ctx.request_raise_window(
          @wire.WindowHandle::new(window_id=1, host_generation=1),
        ),
      )
    })
  })

  @app.box(ctx)
  ..style(
    @layout.flex_column()
    .with_size(
      @layout.px(ctx.viewport_width()),
      @layout.px(ctx.viewport_height()),
    )
    .with_padding(@layout.edges_uniform(8.0)),
  )
  ..children(body => {
    @app.static_text(body, label)
    .a11y_id("mw.ctx.label")
    .mount()
  })
  .mount()
}

///|
fn readonly_editor_collab_probe_root(
  ctx : @app.ViewCtx,
  include_menu_y~ : Bool,
) -> Unit {
  let menu_a = ctx.atom(0)
  let menu_c = ctx.atom(0)
  let menu_x = ctx.atom(0)
  let menu_v = ctx.atom(0)
  let menu_z = ctx.atom(0)
  let menu_sz = ctx.atom(0)
  let menu_y = ctx.atom(0)
  let sc_y = ctx.atom(0)
  let sc_x = ctx.atom(0)
  let sc_v = ctx.atom(0)
  let sc_z = ctx.atom(0)
  let ed_text_atom = ctx.atom("Editable")
  let ro_fid : Ref[@focus.FocusId] = Ref(@focus.FocusId::none())
  let ed_fid : Ref[@focus.FocusId] = Ref(@focus.FocusId::none())

  if !include_menu_y {
    ignore(
      ctx.register_shortcut(
        @focus.ShortcutCombo::primary(@focus.KeyCode::char("y")),
        sc => {
          sc.consume()
          sc_y.set(sc_y.peek() + 1)
        },
      ),
    )
  }

  ctx.set_menu_bar((bar, scope) => {
    let edit_menu = bar.add_submenu("Edit", scope~)
    let add_edit = (
      raw_id : Int32,
      title : String,
      shortcut : @focus.ShortcutCombo?,
      action : () -> Unit,
    ) => {
      let cid = match @shell.MenuCommandId::from_raw(raw_id) {
        Some(id) => id
        None => bar.allocate_command_id()
      }
      ignore(
        bar.add_action(
          title,
          cid,
          parent=edit_menu,
          shortcut?,
          on_command=action,
          scope~,
        ),
      )
    }
    add_edit(
      980,
      "Select All",
      Some(@focus.ShortcutCombo::primary(@focus.KeyCode::char("a"))),
      () => menu_a.set(menu_a.peek() + 1),
    )
    add_edit(
      981,
      "Copy",
      Some(@focus.ShortcutCombo::primary(@focus.KeyCode::char("c"))),
      () => menu_c.set(menu_c.peek() + 1),
    )
    add_edit(
      982,
      "Cut",
      Some(@focus.ShortcutCombo::primary(@focus.KeyCode::char("x"))),
      () => menu_x.set(menu_x.peek() + 1),
    )
    add_edit(
      983,
      "Paste",
      Some(@focus.ShortcutCombo::primary(@focus.KeyCode::char("v"))),
      () => menu_v.set(menu_v.peek() + 1),
    )
    add_edit(
      984,
      "Undo",
      Some(@focus.ShortcutCombo::primary(@focus.KeyCode::char("z"))),
      () => menu_z.set(menu_z.peek() + 1),
    )
    add_edit(
      985,
      "RedoShiftZ",
      Some(@focus.ShortcutCombo::primary(@focus.KeyCode::char("z"), shift=true)),
      () => menu_sz.set(menu_sz.peek() + 1),
    )
    if include_menu_y {
      add_edit(
        986,
        "RedoY",
        Some(@focus.ShortcutCombo::primary(@focus.KeyCode::char("y"))),
        () => menu_y.set(menu_y.peek() + 1),
      )
    }
    let ctrl_menu = bar.add_submenu("Control", scope~)
    let add_ctrl = (raw_id : Int32, title : String, action : () -> Unit) => {
      let cid = match @shell.MenuCommandId::from_raw(raw_id) {
        Some(id) => id
        None => bar.allocate_command_id()
      }
      ignore(
        bar.add_action(title, cid, parent=ctrl_menu, on_command=action, scope~),
      )
    }
    add_ctrl(970, "FocusReadOnly", () => {
      ignore(ctx.focus_manager().focus(ro_fid.val))
    })
    add_ctrl(971, "FocusEditable", () => {
      ignore(ctx.focus_manager().focus(ed_fid.val))
    })
    add_ctrl(972, "BlurAll", () => {
      ignore(ctx.focus_manager().clear_focus())
    })
  })

  @app.box(ctx)
  ..style(
    @layout.flex_column()
    .with_size(
      @layout.px(ctx.viewport_width()),
      @layout.px(ctx.viewport_height()),
    )
    .with_padding(@layout.edges_uniform(8.0))
    .with_row_gap(@layout.lp_px(6.0)),
  )
  ..children(body => {
    let ro = @app.text_editor(
        body,
        initial_text="ReadOnly Copy Me",
        config=@editor.EditorConfig::read_only(single_line=true),
        style=@editor.EditorViewStyle::new(
          box_style=@layout.flex_column().with_size(
            @layout.px(280.0),
            @layout.px(32.0),
          ),
        ),
        focus_key="ro_editor",
        focused=true,
        a11y_name="ReadOnlyEditor",
      )
      .handle()
    ro_fid.val = ro.focus_id

    let ed = @app.text_editor(
        body,
        initial_text="Editable",
        config=@editor.EditorConfig::new(single_line=true),
        style=@editor.EditorViewStyle::new(
          box_style=@layout.flex_column().with_size(
            @layout.px(280.0),
            @layout.px(32.0),
          ),
        ),
        focus_key="ed_editor",
        focused=false,
        a11y_name="EditableEditor",
      )
      ..on_change(v => ed_text_atom.set(v))
      .handle()
    ed_fid.val = ed.focus_id

    @app.text(body, () => {
      "RO_COLLAB ma=" +
      menu_a.get().to_string() +
      " mc=" +
      menu_c.get().to_string() +
      " mx=" +
      menu_x.get().to_string() +
      " mv=" +
      menu_v.get().to_string() +
      " mz=" +
      menu_z.get().to_string() +
      " msz=" +
      menu_sz.get().to_string() +
      " my=" +
      menu_y.get().to_string() +
      " sy=" +
      sc_y.get().to_string() +
      " sx=" +
      sc_x.get().to_string() +
      " sv=" +
      sc_v.get().to_string() +
      " sz=" +
      sc_z.get().to_string() +
      " ed=" +
      ed_text_atom.get()
    })
    .a11y_id("ro.collab.status")
    .mount()
  })
  .mount()
}

///|
/// Monotonically advances `window_handle`'s clock to `now_ms` (ignoring
/// backward timestamps), ticking registered `OverlayLayer`/`Tooltip` timers
/// and stepping active smooth-scroll animations.
/// Returns `1` iff any timer or animation produced a state change, `0` if
/// unchanged, or negative `PRISM_ERR_*`.
#export_name("prism_window_advance_clock")
pub fn window_advance_clock(window_handle : UInt64, now_ms : Int64) -> Int32 {
  if registry.in_host_callback {
    return ERR_REENTRANCY
  }
  if now_ms < 0L {
    return ERR_INVALID_ARG
  }
  let handle = match @wire.WindowHandle::from_u64(window_handle) {
    Some(h) => h
    None => return ERR_STALE_WINDOW
  }
  match registry.desktop.advance_clock(handle, now_ms) {
    Ok(changed) => bool_to_i32(changed)
    Err(err) => window_error_to_code(err)
  }
}

///|
/// Returns `1` iff `window_handle` has pending `Tooltip` / `OverlayLayer`
/// hover delay timers or unconverged smooth-scroll animations, `0` when idle,
/// or negative `PRISM_ERR_*`.
#export_name("prism_window_has_active_timers")
pub fn window_has_active_timers(window_handle : UInt64) -> Int32 {
  if registry.in_host_callback {
    return ERR_REENTRANCY
  }
  let handle = match @wire.WindowHandle::from_u64(window_handle) {
    Some(h) => h
    None => return ERR_STALE_WINDOW
  }
  match registry.desktop.has_active_timers_or_animations(handle) {
    Ok(active) => bool_to_i32(active)
    Err(err) => window_error_to_code(err)
  }
}

///|
/// Returns `1` iff the most recently dispatched event on `window_handle` was
/// a `HostEvent::KeyEvent` consumed by `FocusManager` or `MenuBar` shortcuts,
/// `0` otherwise, or negative `PRISM_ERR_*`.
#export_name("prism_window_last_key_handled")
pub fn window_last_key_handled(window_handle : UInt64) -> Int32 {
  if registry.in_host_callback {
    return ERR_REENTRANCY
  }
  let handle = match @wire.WindowHandle::from_u64(window_handle) {
    Some(h) => h
    None => return ERR_STALE_WINDOW
  }
  match registry.desktop.last_key_handled(handle) {
    Ok(handled) => bool_to_i32(handled)
    Err(err) => window_error_to_code(err)
  }
}

///|
/// Returns `1` iff `window_handle` refers to a currently live window, `0` if
/// closed, stale, or invalid, or `PRISM_ERR_REENTRANCY` if called reentrantly.
#export_name("prism_window_is_alive")
pub fn window_is_alive(window_handle : UInt64) -> Int32 {
  if registry.in_host_callback {
    return ERR_REENTRANCY
  }
  match @wire.WindowHandle::from_u64(window_handle) {
    Some(h) => bool_to_i32(registry.desktop.is_window_alive(h))
    None => 0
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
