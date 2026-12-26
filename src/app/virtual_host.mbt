///|
priv struct ShapedEntry {
  text : String
  font_size : Double
  line_height : Double
  char_w : Double
  line_count : Int32
  chars_per_line : Int32
  mut layout_held : Bool
  mut scene_held : Bool
  mut candidate_held : Int32
  mut gpu_in_flight : Int32
}

///|
/// Snapshot of a staged (unconfirmed) candidate frame's text references inside
/// `ShapedTextPool` (`candidate_held` party).
#derive(Eq, Debug)
pub struct StagedCandidate {
  frame_seq : Int32
  acquired_ids : Array[Int32]
  retired_ids : Array[Int32]
  held_ids : Array[Int32]
}

///|
/// Ticket tracking an active asynchronous GPU draw submission holding referenced
/// `ShapedTextId`s (`gpu_in_flight` party) until GPU completion.
#derive(Eq, Debug)
pub struct GpuFlightTicket {
  frame_seq : Int32
  drawn_ids : Array[Int32]
}

///|
/// Deterministic in-memory multi-holder `ShapedTextId` pool implementing
/// `@layout.TextMeasurer` with positive 31-bit handle allocation (`1..2147483647`)
/// and strict four-party accounting (`layout_held`, `scene_held`,
/// `candidate_held`, `gpu_in_flight`). Physical release runs iff all four are zero.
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
pub fn ShapedTextPool::new(start_id~ : Int32 = 1) -> ShapedTextPool {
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
      if !entry.layout_held &&
        !entry.scene_held &&
        entry.candidate_held == 0 &&
        entry.gpu_in_flight == 0 {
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
  let (final_w, line_count, cpl) = match available_width {
    Definite(max_w) =>
      if max_w > 0.0 &&
        raw_w > max_w &&
        style.wrap() != @layout.TextWrap::NoWrap {
        let chars_per_line = (max_w / char_w).floor().to_int()
        let safe_cpl = if chars_per_line < 1 { 1 } else { chars_per_line }
        let lines = (utf16_len + safe_cpl - 1) / safe_cpl
        let clamped_lines = match style.max_lines() {
          Some(limit) if limit > 0 && lines > limit => limit
          _ => if lines < 1 { 1 } else { lines }
        }
        (max_w, clamped_lines, safe_cpl)
      } else {
        (raw_w, 1, if utf16_len > 0 { utf16_len } else { 1 })
      }
    MinContent | MaxContent =>
      (raw_w, 1, if utf16_len > 0 { utf16_len } else { 1 })
  }
  let final_h = line_count.to_double() * line_height
  let first_baseline = font_size * 0.8
  let last_baseline = (line_count - 1).to_double() * line_height +
    first_baseline
  let id = self.alloc_id()
  self.entries.set(id, {
    text,
    font_size,
    line_height,
    char_w,
    line_count,
    chars_per_line: cpl,
    layout_held: true,
    scene_held: false,
    candidate_held: 0,
    gpu_in_flight: 0,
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
fn ShapedTextPool::resolve_entry(
  self : ShapedTextPool,
  id : @layout.ShapedTextId,
) -> ShapedEntry? {
  let raw_u64 = id.to_u64()
  if raw_u64 == 0UL || raw_u64 > 2147483647UL {
    return None
  }
  self.entries.get(raw_u64.to_int())
}

///|
fn ShapedTextPool::caret_rect_impl(
  self : ShapedTextPool,
  id : @layout.ShapedTextId,
  utf16_offset : Int32,
) -> @layout.Rect? {
  match self.resolve_entry(id) {
    None => None
    Some(entry) => {
      let off = @editor.snap_utf16_down(entry.text, utf16_offset)
      let cpl = if entry.chars_per_line < 1 { 1 } else { entry.chars_per_line }
      let line_idx = if entry.line_count <= 1 {
        0
      } else {
        let raw_line = off / cpl
        if raw_line >= entry.line_count {
          entry.line_count - 1
        } else {
          raw_line
        }
      }
      let col = off - line_idx * cpl
      let x = col.to_double() * entry.char_w
      let y = line_idx.to_double() * entry.line_height
      Some(@layout.Rect::new(x, y, 2.0, entry.line_height))
    }
  }
}

///|
fn ShapedTextPool::selection_rects_impl(
  self : ShapedTextPool,
  id : @layout.ShapedTextId,
  start_utf16 : Int32,
  end_utf16 : Int32,
) -> Array[@layout.Rect] {
  let out : Array[@layout.Rect] = []
  match self.resolve_entry(id) {
    None => out
    Some(entry) => {
      let lo = if start_utf16 <= end_utf16 { start_utf16 } else { end_utf16 }
      let hi = if start_utf16 <= end_utf16 { end_utf16 } else { start_utf16 }
      let s = @editor.snap_utf16_down(entry.text, lo)
      let e = @editor.snap_utf16_up(entry.text, hi)
      if e <= s {
        return out
      }
      let cpl = if entry.chars_per_line < 1 { 1 } else { entry.chars_per_line }
      if entry.line_count <= 1 {
        let x0 = s.to_double() * entry.char_w
        let x1 = e.to_double() * entry.char_w
        out.push(@layout.Rect::new(x0, 0.0, x1 - x0, entry.line_height))
        return out
      }
      for line = 0; line < entry.line_count; line = line + 1 {
        let line_s = line * cpl
        let line_e = if line + 1 == entry.line_count {
          entry.text.length()
        } else {
          (line + 1) * cpl
        }
        let seg_s = if s > line_s { s } else { line_s }
        let seg_e = if e < line_e { e } else { line_e }
        if seg_e > seg_s {
          let x0 = (seg_s - line_s).to_double() * entry.char_w
          let x1 = (seg_e - line_s).to_double() * entry.char_w
          out.push(
            @layout.Rect::new(
              x0,
              line.to_double() * entry.line_height,
              x1 - x0,
              entry.line_height,
            ),
          )
        }
      }
      out
    }
  }
}

///|
fn ShapedTextPool::hit_test_point_impl(
  self : ShapedTextPool,
  id : @layout.ShapedTextId,
  local_point : @layout.Point,
) -> @layout.TextHitResult? {
  match self.resolve_entry(id) {
    None => None
    Some(entry) => {
      let line_idx = if entry.line_count <= 1 || entry.line_height <= 0.0 {
        0
      } else {
        let raw = (local_point.y() / entry.line_height).floor().to_int()
        if raw < 0 {
          0
        } else if raw >= entry.line_count {
          entry.line_count - 1
        } else {
          raw
        }
      }
      let cpl = if entry.chars_per_line < 1 { 1 } else { entry.chars_per_line }
      let line_start = line_idx * cpl
      let line_end = if line_idx + 1 >= entry.line_count {
        entry.text.length()
      } else {
        let cand = (line_idx + 1) * cpl
        if cand > entry.text.length() {
          entry.text.length()
        } else {
          cand
        }
      }
      let col_f = if local_point.x() <= 0.0 || entry.char_w <= 0.0 {
        0.0
      } else {
        local_point.x() / entry.char_w
      }
      let col_idx = col_f.round().to_int()
      let raw_off = line_start + col_idx
      let clamped = if raw_off < line_start {
        line_start
      } else if raw_off > line_end {
        line_end
      } else {
        raw_off
      }
      let snapped = @editor.snap_utf16_down(entry.text, clamped)
      let affinity = if col_f - col_f.floor() >= 0.5 {
        @layout.TextAffinity::Trailing
      } else {
        @layout.TextAffinity::Leading
      }
      Some(@layout.TextHitResult::new(snapped, affinity, line_idx))
    }
  }
}

///|
pub impl @layout.TextLayoutQuery for ShapedTextPool with fn caret_rect(
  self,
  id,
  utf16_offset,
) {
  self.caret_rect_impl(id, utf16_offset)
}

///|
pub impl @layout.TextLayoutQuery for ShapedTextPool with fn selection_rects(
  self,
  id,
  start_utf16,
  end_utf16,
) {
  self.selection_rects_impl(id, start_utf16, end_utf16)
}

///|
pub impl @layout.TextLayoutQuery for ShapedTextPool with fn hit_test_point(
  self,
  id,
  local_point,
) {
  self.hit_test_point_impl(id, local_point)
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
/// Increments `candidate_held` when a candidate `FrameCommit` references `id`.
pub fn ShapedTextPool::begin_candidate(
  self : ShapedTextPool,
  id : Int32,
) -> Unit {
  match self.entries.get(id) {
    Some(entry) => entry.candidate_held = entry.candidate_held + 1
    None => self.violations = self.violations + 1
  }
}

///|
/// Decrements `candidate_held` when a candidate `FrameCommit` is confirmed or
/// cancelled, reclaiming physically iff all four holders are zero.
pub fn ShapedTextPool::end_candidate(self : ShapedTextPool, id : Int32) -> Unit {
  match self.entries.get(id) {
    Some(entry) => {
      if entry.candidate_held <= 0 {
        self.violations = self.violations + 1
        return
      }
      entry.candidate_held = entry.candidate_held - 1
      self.try_reclaim(id)
    }
    None => self.violations = self.violations + 1
  }
}

///|
/// Increments `gpu_in_flight` before submitting GPU draw work referencing `id`.
pub fn ShapedTextPool::begin_gpu_flight(
  self : ShapedTextPool,
  id : Int32,
) -> Unit {
  match self.entries.get(id) {
    Some(entry) => entry.gpu_in_flight = entry.gpu_in_flight + 1
    None => self.violations = self.violations + 1
  }
}

///|
/// Decrements `gpu_in_flight` when GPU draw work referencing `id` completes,
/// reclaiming physically iff all four holders are zero.
pub fn ShapedTextPool::end_gpu_flight(
  self : ShapedTextPool,
  id : Int32,
) -> Unit {
  match self.entries.get(id) {
    Some(entry) => {
      if entry.gpu_in_flight <= 0 {
        self.violations = self.violations + 1
        return
      }
      entry.gpu_in_flight = entry.gpu_in_flight - 1
      self.try_reclaim(id)
    }
    None => self.violations = self.violations + 1
  }
}

///|
/// Compatibility alias for `begin_gpu_flight`.
pub fn ShapedTextPool::begin_in_flight(
  self : ShapedTextPool,
  id : Int32,
) -> Unit {
  self.begin_gpu_flight(id)
}

///|
/// Compatibility alias for `end_gpu_flight`.
pub fn ShapedTextPool::end_in_flight(self : ShapedTextPool, id : Int32) -> Unit {
  self.end_gpu_flight(id)
}

///|
/// Clears `scene_held` and reclaims iff all four holders are zero.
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
/// Stages an unconfirmed candidate `DecodedFrameCommit` by holding `candidate_held`
/// on all acquired, retired, and drawn `ShapedTextId`s without modifying `scene_held`.
pub fn ShapedTextPool::stage_candidate(
  self : ShapedTextPool,
  commit : @wire.DecodedFrameCommit,
) -> StagedCandidate {
  let held_ids : Array[Int32] = []
  for id in commit.scene_acquired_ids {
    self.begin_candidate(id)
    held_ids.push(id)
  }
  for id in commit.scene_retired_ids {
    self.begin_candidate(id)
    held_ids.push(id)
  }
  if !commit.is_noop() && commit.has_ops() {
    for op in commit.display_frame.ops() {
      match op {
        @locus.RenderOp::DrawTextRun(shaped_text~, ..) => {
          let raw = shaped_text.to_raw()
          self.begin_candidate(raw)
          held_ids.push(raw)
        }
        _ => ()
      }
    }
  }
  {
    frame_seq: commit.frame_seq,
    acquired_ids: commit.scene_acquired_ids.copy(),
    retired_ids: commit.scene_retired_ids.copy(),
    held_ids,
  }
}

///|
/// Cancels a rejected or superseded `StagedCandidate`, releasing `candidate_held`
/// without altering `scene_held`.
pub fn ShapedTextPool::cancel_candidate(
  self : ShapedTextPool,
  staged : StagedCandidate,
) -> Unit {
  for id in staged.held_ids {
    self.end_candidate(id)
  }
}

///|
/// Commits a `StagedCandidate` with an asynchronous GPU flight that stays open
/// until `finish_gpu_flight(ticket)` is called:
/// `scene_acquire -> begin_gpu_flight (for DrawTextRun) -> scene_retire -> end_candidate`.
pub fn ShapedTextPool::commit_candidate_async(
  self : ShapedTextPool,
  staged : StagedCandidate,
  commit : @wire.DecodedFrameCommit,
) -> GpuFlightTicket {
  for id in staged.acquired_ids {
    self.scene_acquire(id)
  }
  let drawn_ids : Array[Int32] = []
  if !commit.is_noop() && commit.has_ops() {
    for op in commit.display_frame.ops() {
      match op {
        @locus.RenderOp::DrawTextRun(shaped_text~, ..) => {
          let raw = shaped_text.to_raw()
          self.begin_gpu_flight(raw)
          drawn_ids.push(raw)
        }
        _ => ()
      }
    }
  }
  for id in staged.retired_ids {
    self.scene_retire(id)
  }
  for id in staged.held_ids {
    self.end_candidate(id)
  }
  { frame_seq: commit.frame_seq, drawn_ids, }
}

///|
/// Completes a previously issued asynchronous `GpuFlightTicket`, decrementing
/// `gpu_in_flight` and physically reclaiming any ID whose four holders reached zero.
pub fn ShapedTextPool::finish_gpu_flight(
  self : ShapedTextPool,
  ticket : GpuFlightTicket,
) -> Unit {
  for id in ticket.drawn_ids {
    self.end_gpu_flight(id)
  }
}

///|
/// Commits a `StagedCandidate` synchronously (completes GPU flight immediately).
pub fn ShapedTextPool::commit_candidate_sync(
  self : ShapedTextPool,
  staged : StagedCandidate,
  commit : @wire.DecodedFrameCommit,
) -> Unit {
  let ticket = self.commit_candidate_async(staged, commit)
  self.finish_gpu_flight(ticket)
}

///|
/// Applies a decoded `FrameCommit` synchronously through the four-party ledger.
pub fn ShapedTextPool::apply_commit(
  self : ShapedTextPool,
  commit : @wire.DecodedFrameCommit,
) -> Unit {
  let staged = self.stage_candidate(commit)
  self.commit_candidate_sync(staged, commit)
}

///|
/// Inspects the four-party holder state `(layout_held, scene_held, candidate_held, gpu_in_flight)`
/// for a live `id`.
pub fn ShapedTextPool::holder_counts(
  self : ShapedTextPool,
  id : Int32,
) -> (Bool, Bool, Int32, Int32)? {
  self.entries
  .get(id)
  .map(e => (e.layout_held, e.scene_held, e.candidate_held, e.gpu_in_flight))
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
  host_image_count : Int32
  host_native_slot_count : Int32
}

///|
/// Returns `true` iff `@delta`, `@layout`, `@locus` (scene + router), coordinator
/// tables, host image mirror, host native slot mirror, and the host shaped-text pool
/// are all strictly clean with zero violations.
pub fn VirtualHostDiagnostics::is_all_strictly_clean(
  self : VirtualHostDiagnostics,
) -> Bool {
  self.session.is_strictly_clean() &&
  self.pool_active_count == 0 &&
  self.pool_violations == 0 &&
  self.host_image_count == 0 &&
  self.host_native_slot_count == 0
}

///|
/// Isomorphic in-memory desktop host driving real binary wire roundtrips
/// (`HostEvent` wire -> `AppSession` -> `ImageUpdate` + `FrameCommit` wire -> N-02 `ShapedTextPool`)
/// across `native`, `js`, and `wasm-gc`.
pub struct VirtualHost {
  priv session : AppSession
  priv pool : ShapedTextPool
  priv host_images : Map[Int32, @wire.ImageSourceWire]
  priv host_native_slots : Map[Int32, @wire.NativeSlotRecordWire]
  priv mut backing_draw_count : Int32
  priv mut skipped_noop_frames : Int32
  priv mut clear_only_frames : Int32
  priv mut current_cursor : @wire.CursorKind
  priv mut last_frame : @wire.DecodedFrameCommit?
  priv mut last_overlay_frame : @wire.DecodedFrameCommit?
}

///|
/// Creates a `VirtualHost` mounting an arbitrary Run-Once business root component
/// `(ViewCtx) -> Unit` and immediately renders the initial frame.
pub fn VirtualHost::new(
  root : (ViewCtx) -> Unit,
  width~ : Double = 400.0,
  height~ : Double = 300.0,
  scale_factor~ : Double = 1.0,
  platform~ : @focus.PlatformKind = @focus.PlatformKind::MacOS,
  split_overlay_plane~ : Bool = false,
  appearance~ : WindowAppearance = WindowAppearance::System,
  spawn_token~ : UInt64 = 0UL,
) -> VirtualHost {
  let session = AppSession::new(
    root,
    width~,
    height~,
    scale_factor~,
    platform~,
    split_overlay_plane~,
    appearance~,
    spawn_token~,
  )
  let pool = ShapedTextPool::new()
  session.set_text_layout_query(Some(pool))
  let host : VirtualHost = {
    session,
    pool,
    host_images: Map([]),
    host_native_slots: Map([]),
    backing_draw_count: 0,
    skipped_noop_frames: 0,
    clear_only_frames: 0,
    current_cursor: @wire.CursorKind::Arrow,
    last_frame: None,
    last_overlay_frame: None,
  }
  ignore(host.apply_commit_wire(host.session.render_frame_wire(host.pool)))
  host
}

///|
/// Creates a `VirtualHost` for a built-in business root kind (`0..4`).
pub fn VirtualHost::new_by_kind(
  app_kind : Int32,
  width~ : Double = 400.0,
  height~ : Double = 300.0,
  scale_factor~ : Double = 1.0,
  platform~ : @focus.PlatformKind = @focus.PlatformKind::MacOS,
  split_overlay_plane~ : Bool = false,
  appearance~ : WindowAppearance = WindowAppearance::System,
  spawn_token~ : UInt64 = 0UL,
) -> VirtualHost? {
  match root_by_kind(app_kind) {
    Some(root) =>
      Some(
        VirtualHost::new(
          root,
          width~,
          height~,
          scale_factor~,
          platform~,
          split_overlay_plane~,
          appearance~,
          spawn_token~,
        ),
      )
    None => None
  }
}

///|
fn VirtualHost::apply_commit_wire(
  self : VirtualHost,
  commit_bytes : Bytes,
) -> Result[@wire.DecodedFrameCommit, @wire.ProtocolError] {
  match self.session.take_pending_image_update_wire() {
    Some(img_wire) =>
      match @wire.decode_image_update(img_wire) {
        Err(e) => return Err(e)
        Ok(decoded_img) =>
          apply_image_update_to_mirror(self.host_images, decoded_img)
      }
    None => ()
  }
  match self.session.take_pending_native_slot_update_wire() {
    Some(slot_wire) =>
      match @wire.decode_native_slot_update(slot_wire) {
        Err(e) => return Err(e)
        Ok(decoded_slot) =>
          apply_native_slot_update_to_mirror(
            self.host_native_slots,
            decoded_slot,
          )
      }
    None => ()
  }
  match @wire.decode_frame_commit(commit_bytes) {
    Err(e) => Err(e)
    Ok(decoded) => {
      match self.session.take_pending_overlay_commit_wire() {
        Some(overlay_bytes) =>
          match @wire.decode_frame_commit(overlay_bytes) {
            Err(e) => return Err(e)
            Ok(decoded_ov) => {
              let staged_base = self.pool.stage_candidate(decoded)
              let staged_ov = self.pool.stage_candidate(decoded_ov)
              self.pool.commit_candidate_sync(staged_ov, decoded_ov)
              self.pool.commit_candidate_sync(staged_base, decoded)
              if !self.session.is_disposed() {
                ignore(self.session.ack_overlay_frame(decoded_ov.frame_seq))
                ignore(self.session.ack_frame(decoded.frame_seq))
              }
              self.last_overlay_frame = Some(decoded_ov)
            }
          }
        None => {
          self.pool.apply_commit(decoded)
          if !self.session.is_disposed() {
            ignore(self.session.ack_frame(decoded.frame_seq))
          }
          self.last_overlay_frame = None
        }
      }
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
/// Renders, applies, and acknowledges one incremental frame on this virtual host
/// (e.g. after `advance_clock`).
pub fn VirtualHost::render_frame(
  self : VirtualHost,
) -> Result[@wire.DecodedFrameCommit, @wire.ProtocolError] {
  self.apply_commit_wire(self.session.render_frame_wire(self.pool))
}

///|
/// Requests a frame wake for this virtual host's session (`D-01`).
pub fn VirtualHost::request_frame(self : VirtualHost) -> Bool {
  self.session.request_frame()
}

///|
/// Returns and resets whether `request_frame()` was called on this virtual host.
pub fn VirtualHost::take_frame_requested(self : VirtualHost) -> Bool {
  self.session.take_frame_requested()
}

///|
/// Returns total `request_frame()` invocations recorded on this virtual host.
pub fn VirtualHost::request_frame_count(self : VirtualHost) -> Int32 {
  self.session.request_frame_count()
}

///|
/// Returns the generational `@wire.WindowHandle` for this virtual host (`D-01`).
pub fn VirtualHost::window_handle(self : VirtualHost) -> @wire.WindowHandle {
  self.session.window_handle()
}

///|
/// Returns the opaque `UInt64` spawn token for this virtual host (`D-01`).
pub fn VirtualHost::spawn_token(self : VirtualHost) -> UInt64 {
  self.session.spawn_token()
}

///|
/// Requests the host to raise `target` window (`D-01`).
pub fn VirtualHost::request_raise_window(
  self : VirtualHost,
  target : @wire.WindowHandle,
) -> Bool {
  self.session.request_raise_window(target)
}

///|
/// Clears internal focus and requests the host to focus the live, visible
/// `NativeSurfaceSlot` identified by `slot_id` (`REQ-04`, `D-04`).
pub fn VirtualHost::request_focus_native_slot(
  self : VirtualHost,
  slot_id : Int32,
) -> Bool {
  self.session.request_focus_native_slot(slot_id)
}

///|
/// Drains queued `WindowLifecycleRequest`s recorded on this virtual host (`D-04`).
pub fn VirtualHost::drain_lifecycle_requests(
  self : VirtualHost,
) -> Array[WindowLifecycleRequest] {
  self.session.drain_lifecycle_requests()
}

///|
/// Requests a runtime appearance switch on this virtual host (`F-04`).
pub fn VirtualHost::request_set_appearance(
  self : VirtualHost,
  appearance : WindowAppearance,
) -> Bool {
  self.session.request_set_appearance(appearance)
}

///|
/// Returns this virtual host's current `WindowAppearance`.
pub fn VirtualHost::window_appearance(self : VirtualHost) -> WindowAppearance {
  self.session.window_appearance()
}

///|
/// Returns this virtual host's OS effective dark-mode state.
pub fn VirtualHost::system_is_dark(self : VirtualHost) -> Bool {
  self.session.system_is_dark()
}

///|
/// Returns this virtual host's effective dark-mode state.
pub fn VirtualHost::effective_is_dark(self : VirtualHost) -> Bool {
  self.session.effective_is_dark()
}

///|
/// Injects a deterministic `HostEvent::SystemAppearanceChanged` wire event
/// and commits the resulting frame (`F-04`).
pub fn VirtualHost::set_system_dark(
  self : VirtualHost,
  dark : Bool,
) -> Result[@wire.DecodedFrameCommit, @wire.ProtocolError] {
  self.send_event(@wire.HostEvent::SystemAppearanceChanged(dark~))
}

///|
/// Returns the window's current monotonic clock timestamp (in milliseconds).
pub fn VirtualHost::clock_ms(self : VirtualHost) -> Int64 {
  self.session.clock_ms()
}

///|
/// Monotonically advances the window clock to `now_ms`, ticking registered
/// tooltips and stepping active smooth-scroll animations.
pub fn VirtualHost::advance_clock(self : VirtualHost, now_ms : Int64) -> Bool {
  self.session.advance_clock(now_ms)
}

///|
/// Returns `true` iff any registered tooltip has a pending hover delay or any
/// registered scroll view has an unconverged smooth-scroll target.
pub fn VirtualHost::has_active_timers_or_animations(self : VirtualHost) -> Bool {
  self.session.has_active_timers_or_animations()
}

///|
/// Returns `true` iff the most recently dispatched event on this host was a
/// `HostEvent::KeyEvent` consumed by `FocusManager` or `MenuBar` shortcuts.
pub fn VirtualHost::last_key_handled(self : VirtualHost) -> Bool {
  self.session.last_key_handled()
}

///|
/// Returns the last decoded `FrameCommit`, if any.
pub fn VirtualHost::last_frame(self : VirtualHost) -> @wire.DecodedFrameCommit? {
  self.last_frame
}

///|
/// Returns the last decoded overlay `FrameCommit` (when `split_overlay_plane == true`), if any.
pub fn VirtualHost::last_overlay_frame(
  self : VirtualHost,
) -> @wire.DecodedFrameCommit? {
  self.last_overlay_frame
}

///|
/// Enables or disables dual-plane overlay separation on this host's session.
pub fn VirtualHost::set_split_overlay_plane(
  self : VirtualHost,
  enabled : Bool,
) -> Unit {
  self.session.set_split_overlay_plane(enabled)
}

///|
/// Returns `true` iff dual-plane overlay separation is currently enabled.
pub fn VirtualHost::split_overlay_plane(self : VirtualHost) -> Bool {
  self.session.split_overlay_plane()
}

///|
/// Non-reentrant overlay hit-test at logical coordinates `(x, y)`.
pub fn VirtualHost::hit_test_overlay(
  self : VirtualHost,
  x : Double,
  y : Double,
) -> Bool {
  self.session.hit_test_overlay(x, y)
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
/// Returns the window's retained `@a11y.A11yTree`.
pub fn VirtualHost::a11y_tree(self : VirtualHost) -> @a11y.A11yTree {
  self.session.a11y_tree()
}

///|
/// Returns the most recent incremental `@a11y.A11yPatch` produced by the last frame.
pub fn VirtualHost::last_a11y_patch(self : VirtualHost) -> @a11y.A11yPatch? {
  self.session.last_a11y_patch()
}

///|
/// Returns the most recently encoded non-empty `A11yUpdateWire` bytes, if any.
pub fn VirtualHost::last_a11y_update_wire(self : VirtualHost) -> Bytes? {
  self.session.last_a11y_update_wire()
}

///|
/// Sends an encoded `HostEvent::A11yAction` through the wire roundtrip path.
pub fn VirtualHost::send_a11y_action(
  self : VirtualHost,
  node_id : @a11y.A11yNodeId,
  action : @a11y.A11yAction,
) -> Result[@wire.DecodedFrameCommit, @wire.ProtocolError] {
  let text = match action {
    SetValue(s) => s
    _ => ""
  }
  self.send_event(
    @wire.HostEvent::A11yAction(
      node_id=node_id.raw(),
      action=action.kind().to_tag(),
      text~,
    ),
  )
}

///|
/// Returns the window's declarative `@shell.MenuBar`.
pub fn VirtualHost::menu_bar(self : VirtualHost) -> @shell.MenuBar {
  self.session.menu_bar()
}

///|
/// Returns the window's clip- and scroll-aware `@shell.DropRouter`.
pub fn VirtualHost::drop_router(self : VirtualHost) -> @shell.DropRouter {
  self.session.drop_router()
}

///|
/// Returns the most recent incremental `@shell.MenuPatch` produced by the last frame.
pub fn VirtualHost::last_menu_patch(self : VirtualHost) -> @shell.MenuPatch? {
  self.session.last_menu_patch()
}

///|
/// Returns the most recently encoded non-empty `MenuUpdateWire` bytes, if any.
pub fn VirtualHost::last_menu_update_wire(self : VirtualHost) -> Bytes? {
  self.session.last_menu_update_wire()
}

///|
/// Queries non-reentrant `@shell.DragFeedback` for this virtual host.
pub fn VirtualHost::query_drag_feedback(
  self : VirtualHost,
) -> @shell.DragFeedback {
  self.session.query_drag_feedback()
}

///|
/// Sends an encoded `HostEvent::MenuCommand` through the wire roundtrip path.
pub fn VirtualHost::send_menu_command(
  self : VirtualHost,
  command_id : @shell.MenuCommandId,
  source? : @shell.MenuCommandSource = @shell.MenuCommandSource::Menu,
) -> Result[@wire.DecodedFrameCommit, @wire.ProtocolError] {
  self.send_event(
    @wire.HostEvent::MenuCommand(
      command_id=command_id.raw(),
      source=source.to_tag(),
    ),
  )
}

///|
/// Sets the platform kind (`MacOS` or `Windows`) on this host's `FocusManager`.
pub fn VirtualHost::set_platform(
  self : VirtualHost,
  platform : @focus.PlatformKind,
) -> Unit {
  self.session.set_platform(platform)
}

///|
/// Returns the active platform kind on this host's `FocusManager`.
pub fn VirtualHost::platform(self : VirtualHost) -> @focus.PlatformKind {
  self.session.platform()
}

///|
/// Sets the virtual host's clipboard contents.
pub fn VirtualHost::set_clipboard_text(
  self : VirtualHost,
  text : String,
) -> Unit {
  self.session.set_clipboard_text(text)
}

///|
/// Returns the virtual host's current clipboard contents.
pub fn VirtualHost::clipboard_text(self : VirtualHost) -> String {
  self.session.clipboard_text()
}

///|
/// Returns the currently focused live `@editor.TextEditorView`, if any (`D-02`).
pub fn VirtualHost::focused_text_editor(
  self : VirtualHost,
) -> @editor.TextEditorView? {
  self.session.focused_text_editor()
}

///|
/// Returns `true` when any live text editor currently holds keyboard focus (`D-02`).
pub fn VirtualHost::has_focused_text_editor(self : VirtualHost) -> Bool {
  self.session.has_focused_text_editor()
}

///|
/// Returns `true` when a live editable text editor currently holds keyboard
/// focus (`D-02`).
pub fn VirtualHost::has_focused_editable_text_editor(
  self : VirtualHost,
) -> Bool {
  self.session.has_focused_editable_text_editor()
}

///|
/// Returns `true` when a live read-only text editor currently holds keyboard focus (`D-02`).
pub fn VirtualHost::has_focused_readonly_text_editor(
  self : VirtualHost,
) -> Bool {
  self.session.has_focused_readonly_text_editor()
}

///|
/// Returns `true` when the currently focused editable text editor can redo (`D-02`).
pub fn VirtualHost::focused_editor_can_redo(self : VirtualHost) -> Bool {
  self.session.focused_editor_can_redo()
}

///|
/// Returns `true` when the currently focused text editor has an active IME
/// pre-edit / marked text composition (`D-02`).
pub fn VirtualHost::has_active_ime_composition(self : VirtualHost) -> Bool {
  self.session.has_active_ime_composition()
}

///|
/// Queries non-reentrant interaction state (pointer capture, IME, focus, cursor).
pub fn VirtualHost::query_interaction_state(
  self : VirtualHost,
) -> InteractionState {
  self.session.query_interaction_state()
}

///|
/// Queries world-space IME range rect `(rect, actual_start, actual_len)`.
pub fn VirtualHost::query_ime_rect_for_range(
  self : VirtualHost,
  start : Int32,
  len : Int32,
) -> (@locus.Rect, Int32, Int32)? {
  self.session.query_ime_rect_for_range(start, len)
}

///|
/// Queries IME substring `(substr, actual_start, actual_len)`.
pub fn VirtualHost::query_ime_substring(
  self : VirtualHost,
  start : Int32,
  len : Int32,
) -> (String, Int32, Int32)? {
  self.session.query_ime_substring(start, len)
}

///|
/// Queries unified `WorkspaceSnapshot` when mounted with `APP_KIND_WORKSPACE`.
pub fn VirtualHost::query_workspace_snapshot(
  self : VirtualHost,
) -> WorkspaceSnapshot? {
  self.session.query_workspace_snapshot()
}

///|
/// Returns combined coordinator + host pool diagnostics.
pub fn VirtualHost::diagnostics(self : VirtualHost) -> VirtualHostDiagnostics {
  {
    session: self.session.diagnostics(),
    pool_active_count: self.pool.active_count(),
    pool_violations: self.pool.violation_count(),
    host_image_count: self.host_images.length(),
    host_native_slot_count: self.host_native_slots.length(),
  }
}

///|
/// Registers a straight non-premultiplied RGBA8 pixel buffer in this host's session.
pub fn VirtualHost::register_image_rgba8(
  self : VirtualHost,
  width~ : Int32,
  height~ : Int32,
  bytes : Bytes,
  stride~ : Int32 = 0,
  id? : @locus.ImageId,
) -> Result[@locus.ImageId, ImageError] {
  self.session.register_image_rgba8(width~, height~, bytes, stride~, id?)
}

///|
/// Registers PNG or JPEG encoded bytes in this host's session.
pub fn VirtualHost::register_image_encoded(
  self : VirtualHost,
  bytes : Bytes,
  id? : @locus.ImageId,
) -> Result[@locus.ImageId, ImageError] {
  self.session.register_image_encoded(bytes, id?)
}

///|
/// Registers a local image file path in this host's session.
pub fn VirtualHost::register_image_file(
  self : VirtualHost,
  path : String,
  id? : @locus.ImageId,
) -> Result[@locus.ImageId, ImageError] {
  self.session.register_image_file(path, id?)
}

///|
/// Updates an already registered image `id` with RGBA8 pixels.
pub fn VirtualHost::update_image_rgba8(
  self : VirtualHost,
  id : @locus.ImageId,
  width~ : Int32,
  height~ : Int32,
  bytes : Bytes,
  stride~ : Int32 = 0,
) -> Result[Unit, ImageError] {
  self.session.update_image_rgba8(id, width~, height~, bytes, stride~)
}

///|
/// Updates an already registered image `id` with PNG/JPEG encoded bytes.
pub fn VirtualHost::update_image_encoded(
  self : VirtualHost,
  id : @locus.ImageId,
  bytes : Bytes,
) -> Result[Unit, ImageError] {
  self.session.update_image_encoded(id, bytes)
}

///|
/// Updates an already registered image `id` with a local file path.
pub fn VirtualHost::update_image_file(
  self : VirtualHost,
  id : @locus.ImageId,
  path : String,
) -> Result[Unit, ImageError] {
  self.session.update_image_file(id, path)
}

///|
/// Explicitly releases a previously registered image `id`.
pub fn VirtualHost::release_image(
  self : VirtualHost,
  id : @locus.ImageId,
) -> Bool {
  self.session.release_image(id)
}

///|
/// Returns `true` iff `id` is registered in the session's image pool.
pub fn VirtualHost::has_image(self : VirtualHost, id : @locus.ImageId) -> Bool {
  self.session.has_image(id)
}

///|
/// Returns the number of live images in the session's image pool.
pub fn VirtualHost::image_count(self : VirtualHost) -> Int32 {
  self.session.image_count()
}

///|
/// Returns the most recent non-empty decoded `ImageUpdateWire` produced by the session.
pub fn VirtualHost::last_image_update(
  self : VirtualHost,
) -> @wire.ImageUpdateWire? {
  self.session.last_image_update()
}

///|
/// Returns the most recently encoded non-empty `"PRMI"` v1 wire bytes produced by the session.
pub fn VirtualHost::last_image_update_wire(self : VirtualHost) -> Bytes? {
  self.session.last_image_update_wire()
}

///|
/// Returns the count of images currently live in `VirtualHost`'s decoded `"PRMI"` mirror.
pub fn VirtualHost::host_image_count(self : VirtualHost) -> Int32 {
  self.host_images.length()
}

///|
/// Returns `true` iff `id` is live in `VirtualHost`'s decoded `"PRMI"` mirror.
pub fn VirtualHost::host_has_image(
  self : VirtualHost,
  id : @locus.ImageId,
) -> Bool {
  self.host_images.contains(id.to_raw())
}

///|
/// Returns the decoded `ImageSourceWire` currently stored in `VirtualHost`'s mirror for `id`.
pub fn VirtualHost::host_image_source(
  self : VirtualHost,
  id : @locus.ImageId,
) -> @wire.ImageSourceWire? {
  self.host_images.get(id.to_raw())
}

///|
/// Returns the number of live `native_slot` declarations registered in the session.
pub fn VirtualHost::native_slot_count(self : VirtualHost) -> Int32 {
  self.session.native_slot_count()
}

///|
/// Returns the most recent non-empty decoded `NativeSlotUpdateWire` produced by the session.
pub fn VirtualHost::last_native_slot_update(
  self : VirtualHost,
) -> @wire.NativeSlotUpdateWire? {
  self.session.last_native_slot_update()
}

///|
/// Returns the most recently encoded non-empty `"PRMS"` v1 wire bytes produced by the session.
pub fn VirtualHost::last_native_slot_update_wire(self : VirtualHost) -> Bytes? {
  self.session.last_native_slot_update_wire()
}

///|
/// Returns the count of native slots currently live in `VirtualHost`'s decoded `"PRMS"` mirror.
pub fn VirtualHost::host_native_slot_count(self : VirtualHost) -> Int32 {
  self.host_native_slots.length()
}

///|
/// Returns the decoded `NativeSlotRecordWire` currently stored in `VirtualHost`'s mirror for `slot_id`.
pub fn VirtualHost::host_native_slot(
  self : VirtualHost,
  slot_id : Int32,
) -> @wire.NativeSlotRecordWire? {
  self.host_native_slots.get(slot_id)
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
