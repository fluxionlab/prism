///|
priv struct ShapedEntry {
  text : String
  font_size : Double
  mut layout_held : Bool
  mut scene_held : Bool
  mut in_flight_frames : Int32
}

///|
/// Deterministic in-memory multi-holder `ShapedTextId` pool implementing
/// `@layout.TextMeasurer` with positive 31-bit handle allocation (`1..2147483647`)
/// and strict D-04 / N-02 three-party accounting (`layout_held`, `scene_held`,
/// `in_flight_frames`).
pub struct ShapedTextPool {
  priv entries : Map[Int32, ShapedEntry]
  priv mut next_id : Int32
  priv mut measure_calls : Int32
  priv mut layout_release_calls : Int32
  priv mut physical_release_calls : Int32
  priv mut violations : Int32
}

///|
/// Creates a new `ShapedTextPool` starting ID allocation at `start_id`
/// (clamped to `1..2147483647`, useful for testing 31-bit wraparound).
pub fn ShapedTextPool::new(start_id? : Int32 = 1) -> ShapedTextPool {
  let clamped = if start_id < @wire.SHAPED_TEXT_ID_MIN {
    @wire.SHAPED_TEXT_ID_MIN
  } else {
    start_id
  }
  {
    entries: Map([]),
    next_id: clamped,
    measure_calls: 0,
    layout_release_calls: 0,
    physical_release_calls: 0,
    violations: 0,
  }
}

///|
fn ShapedTextPool::alloc_id(self : ShapedTextPool) -> Int32 {
  let mut candidate = self.next_id
  while self.entries.contains(candidate) {
    candidate = if candidate == @wire.SHAPED_TEXT_ID_MAX {
      @wire.SHAPED_TEXT_ID_MIN
    } else {
      candidate + 1
    }
  }
  self.next_id = if candidate == @wire.SHAPED_TEXT_ID_MAX {
    @wire.SHAPED_TEXT_ID_MIN
  } else {
    candidate + 1
  }
  candidate
}

///|
fn ShapedTextPool::try_reclaim(self : ShapedTextPool, id : Int32) -> Unit {
  match self.entries.get(id) {
    Some(entry) =>
      if !entry.layout_held && !entry.scene_held && entry.in_flight_frames == 0 {
        self.entries.remove(id)
        self.physical_release_calls = self.physical_release_calls + 1
      }
    None => ()
  }
}

///|
/// Deterministic UTF-16 text measurement returning a freshly allocated positive
/// 31-bit `ShapedTextId` marked `layout_held = true`.
pub fn ShapedTextPool::measure(
  self : ShapedTextPool,
  text : String,
  style : @layout.TextStyle,
  available_width : @layout.AvailableSpace,
  _available_height : @layout.AvailableSpace,
) -> @layout.TextMeasureResult {
  self.measure_calls = self.measure_calls + 1
  let font_size = style.font_size()
  let line_height = style.line_height().resolve(font_size)
  let char_w = font_size * 0.6
  let utf16_len = text.length()
  let raw_w = utf16_len.to_double() * char_w
  let (final_w, line_count) = match available_width {
    Definite(max_w) =>
      if max_w > 0.0 && raw_w > max_w && style.wrap() != @layout.TextWrap::NoWrap {
        let chars_per_line = (max_w / char_w).floor().to_int()
        let cpl = if chars_per_line < 1 { 1 } else { chars_per_line }
        let lines = (utf16_len + cpl - 1) / cpl
        let clamped_lines = match style.max_lines() {
          Some(limit) if limit > 0 && lines > limit => limit
          _ => if lines < 1 { 1 } else { lines }
        }
        (max_w, clamped_lines)
      } else {
        (raw_w, 1)
      }
    MinContent | MaxContent => (raw_w, 1)
  }
  let final_h = line_count.to_double() * line_height
  let first_baseline = font_size * 0.8
  let last_baseline = (line_count - 1).to_double() * line_height +
    first_baseline
  let id = self.alloc_id()
  self.entries.set(id, {
    text,
    font_size,
    layout_held: true,
    scene_held: false,
    in_flight_frames: 0,
  })
  @layout.TextMeasureResult::new(
    size=@layout.Size::new(final_w, final_h),
    first_baseline~,
    last_baseline~,
    line_count~,
    shaped_text_id=@layout.ShapedTextId::from_u64(id.to_uint64()),
  )
}

///|
/// Layout-side release (`@layout.TextMeasurer::release`): clears `layout_held`
/// and physically reclaims only if `scene_held == false && in_flight_frames == 0`.
pub fn ShapedTextPool::release(
  self : ShapedTextPool,
  id : @layout.ShapedTextId,
) -> Unit {
  self.layout_release_calls = self.layout_release_calls + 1
  let raw_u64 = id.to_u64()
  if raw_u64 == 0UL || raw_u64 > 2147483647UL {
    self.violations = self.violations + 1
    return
  }
  let raw = raw_u64.to_int()
  match self.entries.get(raw) {
    Some(entry) => {
      if !entry.layout_held {
        self.violations = self.violations + 1
        return
      }
      entry.layout_held = false
      self.try_reclaim(raw)
    }
    None => self.violations = self.violations + 1
  }
}

///|
pub impl @layout.TextMeasurer for ShapedTextPool with fn measure(
  self,
  text,
  style,
  available_width,
  available_height,
) {
  self.measure(text, style, available_width, available_height)
}

///|
pub impl @layout.TextMeasurer for ShapedTextPool with fn release(self, id) {
  self.release(id)
}

///|
/// Marks `id` as held by the scene graph (N-02 step 1).
pub fn ShapedTextPool::scene_acquire(self : ShapedTextPool, id : Int32) -> Unit {
  match self.entries.get(id) {
    Some(entry) => entry.scene_held = true
    None => self.violations = self.violations + 1
  }
}

///|
/// Increments `in_flight_frames` before rasterizing a `DrawTextRun` (N-02 step 2).
pub fn ShapedTextPool::begin_in_flight(
  self : ShapedTextPool,
  id : Int32,
) -> Unit {
  match self.entries.get(id) {
    Some(entry) => entry.in_flight_frames = entry.in_flight_frames + 1
    None => self.violations = self.violations + 1
  }
}

///|
/// Decrements `in_flight_frames` after rasterizing a `DrawTextRun` (N-02 step 4).
pub fn ShapedTextPool::end_in_flight(self : ShapedTextPool, id : Int32) -> Unit {
  match self.entries.get(id) {
    Some(entry) => {
      if entry.in_flight_frames <= 0 {
        self.violations = self.violations + 1
        return
      }
      entry.in_flight_frames = entry.in_flight_frames - 1
      self.try_reclaim(id)
    }
    None => self.violations = self.violations + 1
  }
}

///|
/// Clears `scene_held` and reclaims if all three holders are zero (N-02 step 5).
pub fn ShapedTextPool::scene_retire(self : ShapedTextPool, id : Int32) -> Unit {
  match self.entries.get(id) {
    Some(entry) => {
      if !entry.scene_held {
        self.violations = self.violations + 1
        return
      }
      entry.scene_held = false
      self.try_reclaim(id)
    }
    None => self.violations = self.violations + 1
  }
}

///|
/// Applies a decoded `FrameCommit` following N-02 ordering:
/// `scene_acquire -> begin_in_flight (for DrawTextRun) -> end_in_flight -> scene_retire`.
pub fn ShapedTextPool::apply_commit(
  self : ShapedTextPool,
  commit : @wire.DecodedFrameCommit,
) -> Unit {
  for id in commit.scene_acquired_ids {
    self.scene_acquire(id)
  }
  let drawn_ids : Array[Int32] = []
  if !commit.is_noop() && commit.has_ops() {
    for op in commit.display_frame.ops() {
      match op {
        @locus.RenderOp::DrawTextRun(shaped_text~, ..) => {
          let raw = shaped_text.to_raw()
          self.begin_in_flight(raw)
          drawn_ids.push(raw)
        }
        _ => ()
      }
    }
  }
  for id in drawn_ids {
    self.end_in_flight(id)
  }
  for id in commit.scene_retired_ids {
    self.scene_retire(id)
  }
}

///|
/// Returns the number of currently live shaped text objects in the pool.
pub fn ShapedTextPool::active_count(self : ShapedTextPool) -> Int32 {
  self.entries.length()
}

///|
/// Returns whether `id` is currently live in the pool.
pub fn ShapedTextPool::is_live(self : ShapedTextPool, id : Int32) -> Bool {
  self.entries.contains(id)
}

///|
/// Returns the original text string associated with a live `id`.
pub fn ShapedTextPool::text_of(self : ShapedTextPool, id : Int32) -> String? {
  self.entries.get(id).map(e => e.text)
}

///|
/// Returns the font size associated with a live `id`.
pub fn ShapedTextPool::font_size_of(
  self : ShapedTextPool,
  id : Int32,
) -> Double? {
  self.entries.get(id).map(e => e.font_size)
}

///|
/// Total `measure` invocations recorded by this pool.
pub fn ShapedTextPool::measure_calls(self : ShapedTextPool) -> Int32 {
  self.measure_calls
}

///|
/// Total layout `release` callbacks received by this pool.
pub fn ShapedTextPool::layout_release_calls(self : ShapedTextPool) -> Int32 {
  self.layout_release_calls
}

///|
/// Total physical object destructions (all three holders reached 0).
pub fn ShapedTextPool::physical_release_calls(self : ShapedTextPool) -> Int32 {
  self.physical_release_calls
}

///|
/// Number of protocol/lifecycle violations detected (double-release, UAF, unknown ID).
pub fn ShapedTextPool::violation_count(self : ShapedTextPool) -> Int32 {
  self.violations
}

///|
/// Combined diagnostics returned by `VirtualHost::diagnostics`.
#derive(Eq, Debug)
pub(all) struct VirtualHostDiagnostics {
  session : SessionDiagnostics
  pool_active_count : Int32
  pool_violations : Int32
}

///|
/// Returns `true` iff `@delta`, `@layout`, `@locus` (scene + router), coordinator
/// tables, and the host shaped-text pool are all strictly clean with zero violations.
pub fn VirtualHostDiagnostics::is_all_strictly_clean(
  self : VirtualHostDiagnostics,
) -> Bool {
  self.session.is_strictly_clean() &&
  self.pool_active_count == 0 &&
  self.pool_violations == 0
}

///|
/// Isomorphic in-memory desktop host driving real binary wire roundtrips
/// (`HostEvent` wire -> `AppSession` -> `FrameCommit` wire -> N-02 `ShapedTextPool`)
/// across `native`, `js`, and `wasm-gc`.
pub struct VirtualHost {
  priv session : AppSession
  priv pool : ShapedTextPool
  priv mut backing_draw_count : Int32
  priv mut skipped_noop_frames : Int32
  priv mut clear_only_frames : Int32
  priv mut current_cursor : @wire.CursorKind
  priv mut last_frame : @wire.DecodedFrameCommit?
}

///|
/// Creates a `VirtualHost` mounting an arbitrary Run-Once business root component
/// `(ViewCtx) -> Unit` and immediately renders the initial frame.
pub fn VirtualHost::new(
  root : (ViewCtx) -> Unit,
  width? : Double = 400.0,
  height? : Double = 300.0,
  scale_factor? : Double = 1.0,
) -> VirtualHost {
  let session = AppSession::new(root, width~, height~, scale_factor~)
  let pool = ShapedTextPool::new()
  let host : VirtualHost = {
    session,
    pool,
    backing_draw_count: 0,
    skipped_noop_frames: 0,
    clear_only_frames: 0,
    current_cursor: @wire.CursorKind::Arrow,
    last_frame: None,
  }
  ignore(host.apply_commit_wire(host.session.render_frame_wire(host.pool)))
  host
}

///|
/// Creates a `VirtualHost` for a built-in business root kind (`0` or `1`).
pub fn VirtualHost::new_by_kind(
  app_kind : Int32,
  width? : Double = 400.0,
  height? : Double = 300.0,
  scale_factor? : Double = 1.0,
) -> VirtualHost? {
  match root_by_kind(app_kind) {
    Some(root) => Some(VirtualHost::new(root, width~, height~, scale_factor~))
    None => None
  }
}

///|
fn VirtualHost::apply_commit_wire(
  self : VirtualHost,
  commit_bytes : Bytes,
) -> Result[@wire.DecodedFrameCommit, @wire.ProtocolError] {
  match @wire.decode_frame_commit(commit_bytes) {
    Err(e) => Err(e)
    Ok(decoded) => {
      self.pool.apply_commit(decoded)
      if decoded.is_noop() {
        self.skipped_noop_frames = self.skipped_noop_frames + 1
      } else {
        self.backing_draw_count = self.backing_draw_count + 1
        if decoded.has_damage() && !decoded.has_ops() {
          self.clear_only_frames = self.clear_only_frames + 1
        }
      }
      self.current_cursor = decoded.cursor
      self.last_frame = Some(decoded)
      Ok(decoded)
    }
  }
}

///|
/// Encodes `event` to binary wire bytes, dispatches it through `AppSession`,
/// decodes the resulting `FrameCommit`, and updates the host pool & counters.
pub fn VirtualHost::send_event(
  self : VirtualHost,
  event : @wire.HostEvent,
) -> Result[@wire.DecodedFrameCommit, @wire.ProtocolError] {
  let encoded = match @wire.encode_host_event(event) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  self.send_raw_event_wire(encoded)
}

///|
/// Dispatches raw binary `HostEvent` wire bytes directly (enabling negative
/// testing of malformed/truncated/NaN wire frames against a live session).
pub fn VirtualHost::send_raw_event_wire(
  self : VirtualHost,
  event_bytes : Bytes,
) -> Result[@wire.DecodedFrameCommit, @wire.ProtocolError] {
  match self.session.dispatch_event_wire(event_bytes, self.pool) {
    Ok(commit_bytes) => self.apply_commit_wire(commit_bytes)
    Err(e) => Err(e)
  }
}

///|
/// Sends `HostEvent::Close` to perform strict no-next-frame teardown and drain
/// all remaining shaped text resources in the pool.
pub fn VirtualHost::close(
  self : VirtualHost,
) -> Result[@wire.DecodedFrameCommit, @wire.ProtocolError] {
  self.send_event(@wire.HostEvent::Close)
}

///|
/// Returns the last decoded `FrameCommit`, if any.
pub fn VirtualHost::last_frame(self : VirtualHost) -> @wire.DecodedFrameCommit? {
  self.last_frame
}

///|
/// Returns the last committed frame's metrics.
pub fn VirtualHost::last_stats(self : VirtualHost) -> FrameStats {
  self.session.last_stats()
}

///|
/// Returns the number of non-noop frames that drew/cleared the backing surface.
pub fn VirtualHost::backing_draw_count(self : VirtualHost) -> Int32 {
  self.backing_draw_count
}

///|
/// Returns the number of `IS_NOOP` frames that skipped backing redraw.
pub fn VirtualHost::skipped_noop_frames(self : VirtualHost) -> Int32 {
  self.skipped_noop_frames
}

///|
/// Returns the number of clear-only (`has_damage && !has_ops`) frames observed.
pub fn VirtualHost::clear_only_frames(self : VirtualHost) -> Int32 {
  self.clear_only_frames
}

///|
/// Returns the current system cursor reported by the last `FrameCommit`.
pub fn VirtualHost::current_cursor(self : VirtualHost) -> @wire.CursorKind {
  self.current_cursor
}

///|
/// Returns the host shaped-text pool for telemetry and text inspection.
pub fn VirtualHost::text_pool(self : VirtualHost) -> ShapedTextPool {
  self.pool
}

///|
/// Returns the underlying `AppSession` of this `VirtualHost`.
pub fn VirtualHost::app_session(self : VirtualHost) -> AppSession {
  self.session
}

///|
/// Returns combined coordinator + host pool diagnostics.
pub fn VirtualHost::diagnostics(self : VirtualHost) -> VirtualHostDiagnostics {
  {
    session: self.session.diagnostics(),
    pool_active_count: self.pool.active_count(),
    pool_violations: self.pool.violation_count(),
  }
}

///|
/// Collects all live text strings drawn by `DrawTextRun` ops in the last frame.
pub fn VirtualHost::last_drawn_texts(self : VirtualHost) -> Array[String] {
  let out : Array[String] = []
  match self.last_frame {
    Some(frame) =>
      for op in frame.display_frame.ops() {
        match op {
          @locus.RenderOp::DrawTextRun(shaped_text~, ..) =>
            match self.pool.text_of(shaped_text.to_raw()) {
              Some(t) => out.push(t)
              None => ()
            }
          _ => ()
        }
      }
    None => ()
  }
  out
}
