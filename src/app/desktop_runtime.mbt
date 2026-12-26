///|
/// Structured error returned by generational multi-window operations on `DesktopRuntime`
/// and `MultiWindowVirtualHost`.
#derive(Eq, Debug)
pub(all) enum WindowError {
  StaleWindowHandle
  InvalidAppKind(Int32)
  InvalidDimensions
  Protocol(@wire.ProtocolError)
  FrameAck(FrameAckError)
  Image(ImageError)
}

///|
priv struct WindowSlot {
  mut generation : Int32
  mut session : AppSession?
  mut last_destroyed_handle : @wire.WindowHandle?
  mut last_destroyed_diag : SessionDiagnostics?
  mut last_destroyed_stats : FrameStats?
  mut pending_teardown_a11y_wire : Bytes?
  mut pending_teardown_menu_wire : Bytes?
  mut pending_teardown_image_wire : Bytes?
  mut pending_teardown_native_slot_wire : Bytes?
  mut pending_teardown_overlay_wire : Bytes?
}

///|
fn is_valid_positive_dim(v : Double) -> Bool {
  !v.is_nan() && !v.is_inf() && v > 0.0
}

///|
fn bump_generation(gen : Int32) -> Int32 {
  if gen >= 2147483647 || gen < 1 {
    1
  } else {
    gen + 1
  }
}

///|
/// Single-UI-thread multi-window coordinator owning one shared `@delta.Runtime`
/// and `@delta.QueueScheduler`, isolating each window behind a generational
/// `@wire.WindowHandle` (`window_id` + `host_generation`) with independent
/// `@layout.LayoutEngine`, `@locus.SceneGraph`, `@locus.PointerRouter`, viewport,
/// `scale_factor`, frame sequence, and two-phase commit state (`D-01`).
pub struct DesktopRuntime {
  priv rt : @delta.Runtime
  priv scheduler : @delta.QueueScheduler
  priv slots : Array[WindowSlot]
  priv free_slots : Array[Int32]
  priv custom_roots : Map[Int32, (ViewCtx) -> Unit]
  priv mut active_count : Int32
}

///|
/// Creates a fresh single-UI-thread `DesktopRuntime`.
pub fn DesktopRuntime::new() -> DesktopRuntime {
  {
    rt: @delta.Runtime::new(),
    scheduler: @delta.QueueScheduler::new(),
    slots: [],
    free_slots: [],
    custom_roots: Map([]),
    active_count: 0,
  }
}

///|
/// Registers a custom business root component under `kind` (e.g. `APP_KIND_CUSTOM`)
/// so `create_window_by_kind` and `MultiWindowVirtualHost::open_window_by_kind`
/// can mount it without hardcoding internal built-in kinds.
pub fn DesktopRuntime::register_root(
  self : DesktopRuntime,
  kind : Int32,
  root : (ViewCtx) -> Unit,
) -> Unit {
  self.custom_roots.set(kind, root)
}

///|
/// Removes a previously registered custom business root for `kind`.
/// Returns `true` if an entry existed.
pub fn DesktopRuntime::unregister_root(
  self : DesktopRuntime,
  kind : Int32,
) -> Bool {
  if self.custom_roots.contains(kind) {
    self.custom_roots.remove(kind)
    true
  } else {
    false
  }
}

///|
/// Clears all registered custom business root factories on this runtime,
/// releasing any closures captured by registered root builders.
pub fn DesktopRuntime::clear_roots(self : DesktopRuntime) -> Unit {
  self.custom_roots.clear()
}

///|
/// Returns `true` if `kind` resolves to either a registered custom root or a
/// built-in root (`0..4`).
pub fn DesktopRuntime::has_root(self : DesktopRuntime, kind : Int32) -> Bool {
  self.resolve_root(kind) is Some(_)
}

///|
fn DesktopRuntime::resolve_root(
  self : DesktopRuntime,
  kind : Int32,
) -> ((ViewCtx) -> Unit)? {
  match self.custom_roots.get(kind) {
    Some(root) => Some(root)
    None => root_by_kind(kind)
  }
}

///|
fn DesktopRuntime::resolve_live(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
) -> Result[(Int32, AppSession), WindowError] {
  if !handle.is_valid() {
    return Err(WindowError::StaleWindowHandle)
  }
  let idx = handle.window_id - 1
  if idx < 0 || idx >= self.slots.length() {
    return Err(WindowError::StaleWindowHandle)
  }
  let slot = self.slots[idx]
  if slot.generation != handle.host_generation {
    return Err(WindowError::StaleWindowHandle)
  }
  match slot.session {
    Some(session) if !session.is_disposed() => Ok((idx, session))
    _ => Err(WindowError::StaleWindowHandle)
  }
}

///|
/// Opens a new window mounting Run-Once root `(ViewCtx) -> Unit` on this shared
/// runtime, returning its unique generational `@wire.WindowHandle`.
pub fn DesktopRuntime::create_window(
  self : DesktopRuntime,
  root : (ViewCtx) -> Unit,
  width~ : Double,
  height~ : Double,
  scale_factor~ : Double = 1.0,
  platform~ : @focus.PlatformKind = @focus.PlatformKind::MacOS,
  split_overlay_plane~ : Bool = false,
  appearance~ : WindowAppearance = WindowAppearance::System,
  spawn_token~ : UInt64 = 0UL,
) -> Result[@wire.WindowHandle, WindowError] {
  if !is_valid_positive_dim(width) ||
    !is_valid_positive_dim(height) ||
    !is_valid_positive_dim(scale_factor) {
    return Err(WindowError::InvalidDimensions)
  }
  let (idx, generation) = if self.free_slots.length() > 0 {
    let idx = self.free_slots.pop().unwrap()
    let slot = self.slots[idx]
    slot.session = None
    slot.pending_teardown_a11y_wire = None
    slot.pending_teardown_menu_wire = None
    slot.pending_teardown_image_wire = None
    slot.pending_teardown_native_slot_wire = None
    slot.pending_teardown_overlay_wire = None
    (idx, slot.generation)
  } else {
    let idx = self.slots.length()
    self.slots.push({
      generation: 1,
      session: None,
      last_destroyed_handle: None,
      last_destroyed_diag: None,
      last_destroyed_stats: None,
      pending_teardown_a11y_wire: None,
      pending_teardown_menu_wire: None,
      pending_teardown_image_wire: None,
      pending_teardown_native_slot_wire: None,
      pending_teardown_overlay_wire: None,
    })
    (idx, 1)
  }
  let handle = @wire.WindowHandle::new(
    window_id=idx + 1,
    host_generation=generation,
  )
  let session = AppSession::new_with_runtime(
    self.rt,
    self.scheduler,
    root,
    width~,
    height~,
    scale_factor~,
    platform~,
    split_overlay_plane~,
    appearance~,
    window_handle=handle,
    spawn_token~,
  )
  self.slots[idx].session = Some(session)
  self.active_count = self.active_count + 1
  Ok(handle)
}

///|
/// Opens a new window mounting a registered custom root or built-in root (`0..4`).
pub fn DesktopRuntime::create_window_by_kind(
  self : DesktopRuntime,
  app_kind : Int32,
  width~ : Double,
  height~ : Double,
  scale_factor~ : Double = 1.0,
  platform~ : @focus.PlatformKind = @focus.PlatformKind::MacOS,
  split_overlay_plane~ : Bool = false,
  appearance~ : WindowAppearance = WindowAppearance::System,
  spawn_token~ : UInt64 = 0UL,
) -> Result[@wire.WindowHandle, WindowError] {
  match self.resolve_root(app_kind) {
    Some(root) =>
      self.create_window(
        root,
        width~,
        height~,
        scale_factor~,
        platform~,
        split_overlay_plane~,
        appearance~,
        spawn_token~,
      )
    None => Err(WindowError::InvalidAppKind(app_kind))
  }
}

///|
/// Renders one candidate `FrameCommit` wire buffer for `handle`.
/// Rejects stale/closed handles with `WindowError::StaleWindowHandle` without
/// mutating any live window.
pub fn DesktopRuntime::render_frame_wire(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
  measurer : &@layout.TextMeasurer,
) -> Result[Bytes, WindowError] {
  match self.resolve_live(handle) {
    Err(e) => Err(e)
    Ok((_, session)) => Ok(session.render_frame_wire(measurer))
  }
}

///|
/// Returns the current monotonic clock timestamp (in milliseconds) for `handle`.
pub fn DesktopRuntime::clock_ms(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
) -> Result[Int64, WindowError] {
  match self.resolve_live(handle) {
    Err(e) => Err(e)
    Ok((_, session)) => Ok(session.clock_ms())
  }
}

///|
/// Monotonically advances `handle`'s clock to `now_ms`, ticking registered
/// tooltips and stepping active smooth-scroll animations.
pub fn DesktopRuntime::advance_clock(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
  now_ms : Int64,
) -> Result[Bool, WindowError] {
  match self.resolve_live(handle) {
    Err(e) => Err(e)
    Ok((_, session)) => Ok(session.advance_clock(now_ms))
  }
}

///|
/// Returns `true` iff `handle` has pending tooltip hover timers or active
/// smooth-scroll animations.
pub fn DesktopRuntime::has_active_timers_or_animations(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
) -> Result[Bool, WindowError] {
  match self.resolve_live(handle) {
    Err(e) => Err(e)
    Ok((_, session)) => Ok(session.has_active_timers_or_animations())
  }
}

///|
/// Returns `true` iff the most recently dispatched event on `handle` was a
/// `HostEvent::KeyEvent` consumed by `FocusManager` or `MenuBar` shortcuts.
pub fn DesktopRuntime::last_key_handled(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
) -> Result[Bool, WindowError] {
  match self.resolve_live(handle) {
    Err(e) => Err(e)
    Ok((_, session)) => Ok(session.last_key_handled())
  }
}

///|
/// Dispatches a decoded `HostEvent` to `handle` WITHOUT triggering layout solve,
/// `SceneGraph::flush_frame`, or `FrameCommit` encoding (enabling high-frequency
/// input coalescing onto VSync ticks). Returns `Ok(None)` for regular events.
/// `HostEvent::Close` immediately tears down and retires `handle`, returning
/// `Ok(Some(teardown_commit_bytes))`.
pub fn DesktopRuntime::dispatch_event_only(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
  event : @wire.HostEvent,
  measurer : &@layout.TextMeasurer,
) -> Result[Bytes?, WindowError] {
  match self.resolve_live(handle) {
    Err(e) => Err(e)
    Ok((_, session)) =>
      match event {
        Close =>
          match self.destroy_window_wire(handle, measurer) {
            Ok(b) => Ok(Some(b))
            Err(e) => Err(e)
          }
        CloseRequested =>
          if session.evaluate_close_requested() {
            match self.destroy_window_wire(handle, measurer) {
              Ok(b) => Ok(Some(b))
              Err(e) => Err(e)
            }
          } else {
            Ok(None)
          }
        _ => Ok(session.dispatch_event_only(event, measurer))
      }
  }
}

///|
/// Strictly decodes and dispatches an uplink `HostEvent` wire buffer to `handle`
/// WITHOUT triggering layout or `FrameCommit` emission (except `HostEvent::Close`,
/// which immediately tears down and returns `Ok(Some(teardown_commit_bytes))`).
/// Stale handles are rejected before decoding/mutation.
pub fn DesktopRuntime::dispatch_event_wire_only(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
  event_bytes : Bytes,
  measurer : &@layout.TextMeasurer,
) -> Result[Bytes?, WindowError] {
  match self.resolve_live(handle) {
    Err(e) => Err(e)
    Ok(_) =>
      match @wire.decode_host_event(event_bytes) {
        Err(e) => Err(WindowError::Protocol(e))
        Ok(ev) => self.dispatch_event_only(handle, ev, measurer)
      }
  }
}

///|
/// Dispatches a decoded `HostEvent` to `handle`. `HostEvent::Close` immediately
/// tears down and retires the handle so any subsequent call returns `StaleWindowHandle`.
pub fn DesktopRuntime::dispatch_event(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
  event : @wire.HostEvent,
  measurer : &@layout.TextMeasurer,
) -> Result[Bytes, WindowError] {
  match self.resolve_live(handle) {
    Err(e) => Err(e)
    Ok((_, session)) =>
      match event {
        Close => self.destroy_window_wire(handle, measurer)
        CloseRequested =>
          if session.evaluate_close_requested() {
            self.destroy_window_wire(handle, measurer)
          } else {
            Ok(session.render_frame_wire(measurer))
          }
        _ => Ok(session.dispatch_event(event, measurer))
      }
  }
}

///|
/// Strictly decodes and dispatches a 56-byte uplink `HostEvent` wire buffer to `handle`.
/// Stale handles are rejected before decoding/mutation.
pub fn DesktopRuntime::dispatch_event_wire(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
  event_bytes : Bytes,
  measurer : &@layout.TextMeasurer,
) -> Result[Bytes, WindowError] {
  match self.resolve_live(handle) {
    Err(e) => Err(e)
    Ok(_) =>
      match @wire.decode_host_event(event_bytes) {
        Err(e) => Err(WindowError::Protocol(e))
        Ok(ev) => self.dispatch_event(handle, ev, measurer)
      }
  }
}

///|
/// Explicitly confirms candidate `frame_seq` for `handle`, advancing its
/// `host_confirmed_ids` baseline.
pub fn DesktopRuntime::ack_frame(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
  frame_seq : Int32,
) -> Result[Unit, WindowError] {
  match self.resolve_live(handle) {
    Err(e) => Err(e)
    Ok((_, session)) =>
      match session.ack_frame(frame_seq) {
        Ok(_) => Ok(())
        Err(e) => Err(WindowError::FrameAck(e))
      }
  }
}

///|
/// Explicitly rejects candidate `frame_seq` for `handle`, keeping its
/// `host_confirmed_ids` baseline unchanged and marking the full viewport dirty.
pub fn DesktopRuntime::reject_frame(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
  frame_seq : Int32,
) -> Result[Unit, WindowError] {
  match self.resolve_live(handle) {
    Err(e) => Err(e)
    Ok((_, session)) =>
      match session.reject_frame(frame_seq) {
        Ok(_) => Ok(())
        Err(e) => Err(WindowError::FrameAck(e))
      }
  }
}

///|
/// Enables or disables dual-plane overlay separation (`BASE_PLANE` vs
/// `OVERLAY_PLANE`) for `handle`.
pub fn DesktopRuntime::set_split_overlay_plane(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
  enabled : Bool,
) -> Result[Unit, WindowError] {
  match self.resolve_live(handle) {
    Err(e) => Err(e)
    Ok((_, session)) => {
      session.set_split_overlay_plane(enabled)
      Ok(())
    }
  }
}

///|
/// Returns `true` iff dual-plane overlay separation is currently enabled on `handle`.
pub fn DesktopRuntime::split_overlay_plane(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
) -> Result[Bool, WindowError] {
  match self.resolve_live(handle) {
    Err(e) => Err(e)
    Ok((_, session)) => Ok(session.split_overlay_plane())
  }
}

///|
/// Explicitly confirms candidate `frame_seq` on the overlay plane for `handle`.
pub fn DesktopRuntime::ack_overlay_frame(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
  frame_seq : Int32,
) -> Result[Unit, WindowError] {
  match self.resolve_live(handle) {
    Err(e) => Err(e)
    Ok((_, session)) =>
      match session.ack_overlay_frame(frame_seq) {
        Ok(_) => Ok(())
        Err(e) => Err(WindowError::FrameAck(e))
      }
  }
}

///|
/// Explicitly rejects candidate `frame_seq` on the overlay plane for `handle`.
pub fn DesktopRuntime::reject_overlay_frame(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
  frame_seq : Int32,
) -> Result[Unit, WindowError] {
  match self.resolve_live(handle) {
    Err(e) => Err(e)
    Ok((_, session)) =>
      match session.reject_overlay_frame(frame_seq) {
        Ok(_) => Ok(())
        Err(e) => Err(WindowError::FrameAck(e))
      }
  }
}

///|
/// Non-reentrant overlay hit-test at logical coordinates `(x, y)` for `handle`.
pub fn DesktopRuntime::hit_test_overlay(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
  x : Double,
  y : Double,
) -> Result[Bool, WindowError] {
  match self.resolve_live(handle) {
    Err(e) => Err(e)
    Ok((_, session)) => Ok(session.hit_test_overlay(x, y))
  }
}

///|
/// Takes and clears the pending encoded overlay `FrameCommit` wire bytes emitted
/// by the latest frame or teardown for `handle`.
pub fn DesktopRuntime::take_pending_overlay_commit_wire(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
) -> Result[Bytes?, WindowError] {
  if !handle.is_valid() {
    return Err(WindowError::StaleWindowHandle)
  }
  let idx = handle.window_id - 1
  if idx < 0 || idx >= self.slots.length() {
    return Err(WindowError::StaleWindowHandle)
  }
  let slot = self.slots[idx]
  if slot.generation == handle.host_generation {
    match slot.session {
      Some(session) if !session.is_disposed() =>
        return Ok(session.take_pending_overlay_commit_wire())
      _ => ()
    }
  }
  match slot.last_destroyed_handle {
    Some(dh) if dh == handle => {
      let out = slot.pending_teardown_overlay_wire
      slot.pending_teardown_overlay_wire = None
      Ok(out)
    }
    _ => Err(WindowError::StaleWindowHandle)
  }
}

///|
/// Invokes the single authoritative `AppSession::on_surface_lost()` state
/// transition on `handle` (without immediately emitting a frame).
pub fn DesktopRuntime::on_surface_lost(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
) -> Result[Unit, WindowError] {
  match self.resolve_live(handle) {
    Err(e) => Err(e)
    Ok((_, session)) => {
      session.on_surface_lost()
      Ok(())
    }
  }
}

///|
/// Performs immediate no-next-frame teardown of `handle`, snapshots its final
/// diagnostics and stats, frees and bumps the slot generation (preventing ABA
/// reuse of `handle`), and returns the final teardown `FrameCommit` wire bytes.
pub fn DesktopRuntime::destroy_window_wire(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
  measurer : &@layout.TextMeasurer,
) -> Result[Bytes, WindowError] {
  match self.resolve_live(handle) {
    Err(e) => Err(e)
    Ok((idx, session)) => {
      let commit_bytes = session.destroy_wire(measurer)
      let teardown_a11y = session.take_pending_a11y_update_wire()
      let teardown_menu = session.take_pending_menu_update_wire()
      let teardown_image = session.take_pending_image_update_wire()
      let teardown_native_slot = session.take_pending_native_slot_update_wire()
      let teardown_overlay = session.take_pending_overlay_commit_wire()
      let diag = session.diagnostics()
      let stats = session.last_stats()
      let slot = self.slots[idx]
      slot.session = None
      slot.last_destroyed_handle = Some(handle)
      slot.last_destroyed_diag = Some(diag)
      slot.last_destroyed_stats = Some(stats)
      slot.pending_teardown_a11y_wire = teardown_a11y
      slot.pending_teardown_menu_wire = teardown_menu
      slot.pending_teardown_image_wire = teardown_image
      slot.pending_teardown_native_slot_wire = teardown_native_slot
      slot.pending_teardown_overlay_wire = teardown_overlay
      slot.generation = bump_generation(slot.generation)
      self.free_slots.push(idx)
      self.active_count = self.active_count - 1
      Ok(commit_bytes)
    }
  }
}

///|
/// Returns `true` iff `handle` refers to a currently live window.
pub fn DesktopRuntime::is_window_alive(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
) -> Bool {
  self.resolve_live(handle) is Ok(_)
}

///|
/// Returns the number of currently open windows on this runtime.
pub fn DesktopRuntime::active_window_count(self : DesktopRuntime) -> Int32 {
  self.active_count
}

///|
/// Returns live `SessionDiagnostics` for an open window; returns `StaleWindowHandle`
/// for closed or mismatched handles.
pub fn DesktopRuntime::window_diagnostics(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
) -> Result[SessionDiagnostics, WindowError] {
  match self.resolve_live(handle) {
    Err(e) => Err(e)
    Ok((_, session)) => Ok(session.diagnostics())
  }
}

///|
/// Returns `SessionDiagnostics` for a live window OR the cached teardown snapshot
/// of the most recently destroyed handle occupying that slot.
pub fn DesktopRuntime::query_diagnostics(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
) -> Result[SessionDiagnostics, WindowError] {
  if !handle.is_valid() {
    return Err(WindowError::StaleWindowHandle)
  }
  let idx = handle.window_id - 1
  if idx < 0 || idx >= self.slots.length() {
    return Err(WindowError::StaleWindowHandle)
  }
  let slot = self.slots[idx]
  if slot.generation == handle.host_generation {
    match slot.session {
      Some(session) => return Ok(session.diagnostics())
      None => ()
    }
  }
  match (slot.last_destroyed_handle, slot.last_destroyed_diag) {
    (Some(dh), Some(diag)) if dh == handle =>
      // Refresh `delta_clean` from live shared runtime so post-all-close checks see true.
      Ok({ ..diag, delta_clean: self.rt.diagnostics().is_clean(), })
    _ => Err(WindowError::StaleWindowHandle)
  }
}

///|
/// Returns `FrameStats` for a live window OR the cached teardown stats of the
/// most recently destroyed handle occupying that slot.
pub fn DesktopRuntime::query_last_stats(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
) -> Result[FrameStats, WindowError] {
  if !handle.is_valid() {
    return Err(WindowError::StaleWindowHandle)
  }
  let idx = handle.window_id - 1
  if idx < 0 || idx >= self.slots.length() {
    return Err(WindowError::StaleWindowHandle)
  }
  let slot = self.slots[idx]
  if slot.generation == handle.host_generation {
    match slot.session {
      Some(session) => return Ok(session.last_stats())
      None => ()
    }
  }
  match (slot.last_destroyed_handle, slot.last_destroyed_stats) {
    (Some(dh), Some(stats)) if dh == handle => Ok(stats)
    _ => Err(WindowError::StaleWindowHandle)
  }
}

///|
/// Exposes the underlying `AppSession` of a live window for whitebox inspection.
pub fn DesktopRuntime::window_session(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
) -> Result[AppSession, WindowError] {
  match self.resolve_live(handle) {
    Err(e) => Err(e)
    Ok((_, session)) => Ok(session)
  }
}

///|
/// Configures the platform kind (`MacOS` or `Windows`) on `handle`.
pub fn DesktopRuntime::set_window_platform(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
  platform : @focus.PlatformKind,
) -> Result[Unit, WindowError] {
  match self.resolve_live(handle) {
    Err(e) => Err(e)
    Ok((_, session)) => {
      session.set_platform(platform)
      Ok(())
    }
  }
}

///|
/// Attaches or clears the `@layout.TextLayoutQuery` delegate on `handle` (`N-02`).
pub fn DesktopRuntime::set_window_text_layout_query(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
  query : &@layout.TextLayoutQuery?,
) -> Result[Unit, WindowError] {
  match self.resolve_live(handle) {
    Err(e) => Err(e)
    Ok((_, session)) => {
      session.set_text_layout_query(query)
      Ok(())
    }
  }
}

///|
/// Requests a frame wake for `handle` (`D-01`). Returns `false` if `handle` is
/// stale/closed or if the attached native wake hook reported zero matching slots.
pub fn DesktopRuntime::request_frame(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
) -> Bool {
  match self.resolve_live(handle) {
    Ok((_, session)) => session.request_frame()
    Err(_) => false
  }
}

///|
/// Attaches or clears the native wake delegate for `handle`.
pub fn DesktopRuntime::set_window_request_frame_handler(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
  handler : (() -> Bool)?,
) -> Result[Unit, WindowError] {
  match self.resolve_live(handle) {
    Err(e) => Err(e)
    Ok((_, session)) => {
      session.set_request_frame_handler(handler)
      Ok(())
    }
  }
}

///|
/// Returns and resets whether `request_frame()` was called on `handle`.
pub fn DesktopRuntime::take_window_frame_requested(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
) -> Result[Bool, WindowError] {
  match self.resolve_live(handle) {
    Err(e) => Err(e)
    Ok((_, session)) => Ok(session.take_frame_requested())
  }
}

///|
/// Returns total `request_frame()` invocations recorded on `handle`.
pub fn DesktopRuntime::window_request_frame_count(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
) -> Result[Int32, WindowError] {
  match self.resolve_live(handle) {
    Err(e) => Err(e)
    Ok((_, session)) => Ok(session.request_frame_count())
  }
}

///|
/// Attaches or clears the native lifecycle delegate for `handle` (`D-04`).
pub fn DesktopRuntime::set_window_lifecycle_handler(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
  handler : ((WindowLifecycleRequest) -> Bool)?,
) -> Result[Unit, WindowError] {
  match self.resolve_live(handle) {
    Err(e) => Err(e)
    Ok((_, session)) => {
      session.set_lifecycle_handler(handler)
      Ok(())
    }
  }
}

///|
/// Drains queued `WindowLifecycleRequest`s recorded for `handle`.
pub fn DesktopRuntime::drain_window_lifecycle_requests(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
) -> Result[Array[WindowLifecycleRequest], WindowError] {
  match self.resolve_live(handle) {
    Err(e) => Err(e)
    Ok((_, session)) => Ok(session.drain_lifecycle_requests())
  }
}

///|
/// Returns the opaque `UInt64` spawn token associated with `handle` (`D-01`).
pub fn DesktopRuntime::window_spawn_token(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
) -> Result[UInt64, WindowError] {
  match self.resolve_live(handle) {
    Err(e) => Err(e)
    Ok((_, session)) => Ok(session.spawn_token())
  }
}

///|
/// Requests the host to asynchronously open a new top-level window from `handle` (`D-04`, `D-01`).
pub fn DesktopRuntime::request_open_window(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
  app_kind~ : Int32 = APP_KIND_CUSTOM,
  width~ : Double = 800.0,
  height~ : Double = 600.0,
  title~ : String = "",
  flags~ : Int32 = 0,
  spawn_token~ : UInt64 = 0UL,
) -> Result[Bool, WindowError] {
  match self.resolve_live(handle) {
    Err(e) => Err(e)
    Ok((_, session)) =>
      Ok(
        session.request_open_window(
          app_kind~,
          width~,
          height~,
          title~,
          flags~,
          spawn_token~,
        ),
      )
  }
}

///|
/// Requests the host to asynchronously raise and bring `target` window to front (`D-01`).
pub fn DesktopRuntime::request_raise_window(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
  target : @wire.WindowHandle,
) -> Result[Bool, WindowError] {
  match self.resolve_live(handle) {
    Err(e) => Err(e)
    Ok((_, session)) => Ok(session.request_raise_window(target))
  }
}

///|
/// Clears internal focus and requests the host to focus the live, visible
/// `NativeSurfaceSlot` identified by `slot_id` on `handle` (`REQ-04`, `D-04`).
pub fn DesktopRuntime::request_focus_native_slot(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
  slot_id : Int32,
) -> Result[Bool, WindowError] {
  match self.resolve_live(handle) {
    Err(e) => Err(e)
    Ok((_, session)) => Ok(session.request_focus_native_slot(slot_id))
  }
}

///|
/// Requests the host to asynchronously open a child popup anchored to `handle` (`D-04`).
pub fn DesktopRuntime::request_open_child_popup(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
  popup_id~ : Int32,
  x~ : Double,
  y~ : Double,
  width~ : Double,
  height~ : Double,
  flags~ : Int32 = 0,
) -> Result[Bool, WindowError] {
  match self.resolve_live(handle) {
    Err(e) => Err(e)
    Ok((_, session)) =>
      Ok(
        session.request_open_child_popup(
          popup_id~,
          x~,
          y~,
          width~,
          height~,
          flags~,
        ),
      )
  }
}

///|
/// Requests the host to asynchronously update a child popup's frame on `handle` (`D-04`).
pub fn DesktopRuntime::request_update_child_popup_frame(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
  popup_id~ : Int32,
  x~ : Double,
  y~ : Double,
  width~ : Double,
  height~ : Double,
  visible~ : Bool = true,
) -> Result[Bool, WindowError] {
  match self.resolve_live(handle) {
    Err(e) => Err(e)
    Ok((_, session)) =>
      Ok(
        session.request_update_child_popup_frame(
          popup_id~,
          x~,
          y~,
          width~,
          height~,
          visible~,
        ),
      )
  }
}

///|
/// Requests the host to asynchronously update `handle`'s OS window title (`D-04`).
pub fn DesktopRuntime::request_set_window_title(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
  title : String,
) -> Result[Bool, WindowError] {
  match self.resolve_live(handle) {
    Err(e) => Err(e)
    Ok((_, session)) => Ok(session.request_set_window_title(title))
  }
}

///|
/// Requests the host to asynchronously close `handle` (`D-04`).
pub fn DesktopRuntime::request_close_window(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
  force~ : Bool = false,
) -> Result[Bool, WindowError] {
  match self.resolve_live(handle) {
    Err(e) => Err(e)
    Ok((_, session)) => Ok(session.request_close_window(force~))
  }
}

///|
/// Requests the host to switch `handle`'s preferred chrome appearance at runtime (`F-04`).
pub fn DesktopRuntime::request_set_appearance(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
  appearance : WindowAppearance,
) -> Result[Bool, WindowError] {
  match self.resolve_live(handle) {
    Err(e) => Err(e)
    Ok((_, session)) => Ok(session.request_set_appearance(appearance))
  }
}

///|
/// Returns `handle`'s current `WindowAppearance`.
pub fn DesktopRuntime::window_appearance(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
) -> Result[WindowAppearance, WindowError] {
  match self.resolve_live(handle) {
    Err(e) => Err(e)
    Ok((_, session)) => Ok(session.window_appearance())
  }
}

///|
/// Returns `handle`'s host OS effective dark-mode state.
pub fn DesktopRuntime::system_is_dark(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
) -> Result[Bool, WindowError] {
  match self.resolve_live(handle) {
    Err(e) => Err(e)
    Ok((_, session)) => Ok(session.system_is_dark())
  }
}

///|
/// Returns `handle`'s effective dark-mode state (`Light -> false`, `Dark -> true`, `System -> system_is_dark`).
pub fn DesktopRuntime::effective_is_dark(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
) -> Result[Bool, WindowError] {
  match self.resolve_live(handle) {
    Err(e) => Err(e)
    Ok((_, session)) => Ok(session.effective_is_dark())
  }
}

///|
/// Attaches or clears clipboard write/read delegates on `handle`.
pub fn DesktopRuntime::set_window_clipboard_handlers(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
  write~ : ((String) -> Bool)?,
  read~ : (() -> String?)?,
) -> Result[Unit, WindowError] {
  match self.resolve_live(handle) {
    Err(e) => Err(e)
    Ok((_, session)) => {
      session.set_clipboard_handlers(write~, read~)
      Ok(())
    }
  }
}

///|
/// Queries non-reentrant `InteractionState` for a live window.
pub fn DesktopRuntime::query_interaction_state(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
) -> Result[InteractionState, WindowError] {
  match self.resolve_live(handle) {
    Err(e) => Err(e)
    Ok((_, session)) => Ok(session.query_interaction_state())
  }
}

///|
/// Returns `true` when `handle` currently focuses a live read-only text editor (`D-02`).
pub fn DesktopRuntime::has_focused_readonly_text_editor(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
) -> Result[Bool, WindowError] {
  match self.resolve_live(handle) {
    Err(e) => Err(e)
    Ok((_, session)) => Ok(session.has_focused_readonly_text_editor())
  }
}

///|
/// Returns `true` when `handle`'s currently focused editable text editor can redo (`D-02`).
pub fn DesktopRuntime::focused_editor_can_redo(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
) -> Result[Bool, WindowError] {
  match self.resolve_live(handle) {
    Err(e) => Err(e)
    Ok((_, session)) => Ok(session.focused_editor_can_redo())
  }
}

///|
/// Queries world-space IME range rect `(rect, actual_start, actual_len)` for `handle`.
pub fn DesktopRuntime::query_ime_rect_for_range(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
  start : Int32,
  len : Int32,
) -> Result[(@locus.Rect, Int32, Int32)?, WindowError] {
  match self.resolve_live(handle) {
    Err(e) => Err(e)
    Ok((_, session)) => Ok(session.query_ime_rect_for_range(start, len))
  }
}

///|
/// Queries IME substring `(substr, actual_start, actual_len)` for `handle`.
pub fn DesktopRuntime::query_ime_substring(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
  start : Int32,
  len : Int32,
) -> Result[(String, Int32, Int32)?, WindowError] {
  match self.resolve_live(handle) {
    Err(e) => Err(e)
    Ok((_, session)) => Ok(session.query_ime_substring(start, len))
  }
}

///|
/// Queries unified `WorkspaceSnapshot` for a live `APP_KIND_WORKSPACE` window.
pub fn DesktopRuntime::query_workspace_snapshot(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
) -> Result[WorkspaceSnapshot?, WindowError] {
  match self.resolve_live(handle) {
    Err(e) => Err(e)
    Ok((_, session)) => Ok(session.query_workspace_snapshot())
  }
}

///|
/// Takes and clears the pending encoded `A11yUpdateWire` emitted by the latest
/// frame or teardown for `handle` (returns `Ok(None)` when the latest frame had
/// no accessibility changes).
pub fn DesktopRuntime::take_pending_a11y_update_wire(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
) -> Result[Bytes?, WindowError] {
  if !handle.is_valid() {
    return Err(WindowError::StaleWindowHandle)
  }
  let idx = handle.window_id - 1
  if idx < 0 || idx >= self.slots.length() {
    return Err(WindowError::StaleWindowHandle)
  }
  let slot = self.slots[idx]
  if slot.generation == handle.host_generation {
    match slot.session {
      Some(session) if !session.is_disposed() =>
        return Ok(session.take_pending_a11y_update_wire())
      _ => ()
    }
  }
  match slot.last_destroyed_handle {
    Some(dh) if dh == handle => {
      let out = slot.pending_teardown_a11y_wire
      slot.pending_teardown_a11y_wire = None
      Ok(out)
    }
    _ => Err(WindowError::StaleWindowHandle)
  }
}

///|
/// Forces the next rendered frame on `handle` to emit a `full_reset` `A11yUpdateWire`.
pub fn DesktopRuntime::request_a11y_full_reset(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
) -> Result[Unit, WindowError] {
  match self.resolve_live(handle) {
    Err(e) => Err(e)
    Ok((_, session)) => {
      session.request_a11y_full_reset()
      Ok(())
    }
  }
}

///|
/// Takes and clears the pending encoded `MenuUpdateWire` emitted by the latest
/// frame or teardown for `handle` (returns `Ok(None)` when the latest frame had
/// no menu changes).
pub fn DesktopRuntime::take_pending_menu_update_wire(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
) -> Result[Bytes?, WindowError] {
  if !handle.is_valid() {
    return Err(WindowError::StaleWindowHandle)
  }
  let idx = handle.window_id - 1
  if idx < 0 || idx >= self.slots.length() {
    return Err(WindowError::StaleWindowHandle)
  }
  let slot = self.slots[idx]
  if slot.generation == handle.host_generation {
    match slot.session {
      Some(session) if !session.is_disposed() =>
        return Ok(session.take_pending_menu_update_wire())
      _ => ()
    }
  }
  match slot.last_destroyed_handle {
    Some(dh) if dh == handle => {
      let out = slot.pending_teardown_menu_wire
      slot.pending_teardown_menu_wire = None
      Ok(out)
    }
    _ => Err(WindowError::StaleWindowHandle)
  }
}

///|
/// Forces the next rendered frame on `handle` to emit a `full_reset` `MenuUpdateWire`.
pub fn DesktopRuntime::request_menu_full_reset(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
) -> Result[Unit, WindowError] {
  match self.resolve_live(handle) {
    Err(e) => Err(e)
    Ok((_, session)) => {
      session.request_menu_full_reset()
      Ok(())
    }
  }
}

///|
/// Registers a straight non-premultiplied RGBA8 pixel buffer on `handle`.
pub fn DesktopRuntime::register_image_rgba8(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
  width~ : Int32,
  height~ : Int32,
  bytes : Bytes,
  stride~ : Int32 = 0,
  id? : @locus.ImageId,
) -> Result[@locus.ImageId, WindowError] {
  match self.resolve_live(handle) {
    Err(e) => Err(e)
    Ok((_, session)) =>
      match session.register_image_rgba8(width~, height~, bytes, stride~, id?) {
        Ok(img_id) => Ok(img_id)
        Err(e) => Err(WindowError::Image(e))
      }
  }
}

///|
/// Registers PNG or JPEG encoded bytes on `handle`.
pub fn DesktopRuntime::register_image_encoded(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
  bytes : Bytes,
  id? : @locus.ImageId,
) -> Result[@locus.ImageId, WindowError] {
  match self.resolve_live(handle) {
    Err(e) => Err(e)
    Ok((_, session)) =>
      match session.register_image_encoded(bytes, id?) {
        Ok(img_id) => Ok(img_id)
        Err(e) => Err(WindowError::Image(e))
      }
  }
}

///|
/// Registers a local image file path on `handle`.
pub fn DesktopRuntime::register_image_file(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
  path : String,
  id? : @locus.ImageId,
) -> Result[@locus.ImageId, WindowError] {
  match self.resolve_live(handle) {
    Err(e) => Err(e)
    Ok((_, session)) =>
      match session.register_image_file(path, id?) {
        Ok(img_id) => Ok(img_id)
        Err(e) => Err(WindowError::Image(e))
      }
  }
}

///|
/// Updates an already registered image `id` on `handle` with RGBA8 pixels.
pub fn DesktopRuntime::update_image_rgba8(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
  id : @locus.ImageId,
  width~ : Int32,
  height~ : Int32,
  bytes : Bytes,
  stride~ : Int32 = 0,
) -> Result[Unit, WindowError] {
  match self.resolve_live(handle) {
    Err(e) => Err(e)
    Ok((_, session)) =>
      match session.update_image_rgba8(id, width~, height~, bytes, stride~) {
        Ok(_) => Ok(())
        Err(e) => Err(WindowError::Image(e))
      }
  }
}

///|
/// Updates an already registered image `id` on `handle` with PNG/JPEG bytes.
pub fn DesktopRuntime::update_image_encoded(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
  id : @locus.ImageId,
  bytes : Bytes,
) -> Result[Unit, WindowError] {
  match self.resolve_live(handle) {
    Err(e) => Err(e)
    Ok((_, session)) =>
      match session.update_image_encoded(id, bytes) {
        Ok(_) => Ok(())
        Err(e) => Err(WindowError::Image(e))
      }
  }
}

///|
/// Updates an already registered image `id` on `handle` with a local file path.
pub fn DesktopRuntime::update_image_file(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
  id : @locus.ImageId,
  path : String,
) -> Result[Unit, WindowError] {
  match self.resolve_live(handle) {
    Err(e) => Err(e)
    Ok((_, session)) =>
      match session.update_image_file(id, path) {
        Ok(_) => Ok(())
        Err(e) => Err(WindowError::Image(e))
      }
  }
}

///|
/// Explicitly releases an image `id` on `handle`.
pub fn DesktopRuntime::release_image(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
  id : @locus.ImageId,
) -> Result[Bool, WindowError] {
  match self.resolve_live(handle) {
    Err(e) => Err(e)
    Ok((_, session)) => Ok(session.release_image(id))
  }
}

///|
/// Returns `true` iff `id` is currently registered on `handle`.
pub fn DesktopRuntime::has_image(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
  id : @locus.ImageId,
) -> Result[Bool, WindowError] {
  match self.resolve_live(handle) {
    Err(e) => Err(e)
    Ok((_, session)) => Ok(session.has_image(id))
  }
}

///|
/// Returns the number of currently live images registered on `handle`.
pub fn DesktopRuntime::image_count(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
) -> Result[Int32, WindowError] {
  match self.resolve_live(handle) {
    Err(e) => Err(e)
    Ok((_, session)) => Ok(session.image_count())
  }
}

///|
/// Takes and clears the pending encoded `"PRMI"` v1 `ImageUpdateWire` emitted
/// by the latest frame or teardown for `handle`.
pub fn DesktopRuntime::take_pending_image_update_wire(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
) -> Result[Bytes?, WindowError] {
  if !handle.is_valid() {
    return Err(WindowError::StaleWindowHandle)
  }
  let idx = handle.window_id - 1
  if idx < 0 || idx >= self.slots.length() {
    return Err(WindowError::StaleWindowHandle)
  }
  let slot = self.slots[idx]
  if slot.generation == handle.host_generation {
    match slot.session {
      Some(session) if !session.is_disposed() =>
        return Ok(session.take_pending_image_update_wire())
      _ => ()
    }
  }
  match slot.last_destroyed_handle {
    Some(dh) if dh == handle => {
      let out = slot.pending_teardown_image_wire
      slot.pending_teardown_image_wire = None
      Ok(out)
    }
    _ => Err(WindowError::StaleWindowHandle)
  }
}

///|
/// Takes and clears the pending encoded `"PRMS"` v1 `NativeSlotUpdateWire` emitted
/// by the latest frame or teardown for `handle`.
pub fn DesktopRuntime::take_pending_native_slot_update_wire(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
) -> Result[Bytes?, WindowError] {
  if !handle.is_valid() {
    return Err(WindowError::StaleWindowHandle)
  }
  let idx = handle.window_id - 1
  if idx < 0 || idx >= self.slots.length() {
    return Err(WindowError::StaleWindowHandle)
  }
  let slot = self.slots[idx]
  if slot.generation == handle.host_generation {
    match slot.session {
      Some(session) if !session.is_disposed() =>
        return Ok(session.take_pending_native_slot_update_wire())
      _ => ()
    }
  }
  match slot.last_destroyed_handle {
    Some(dh) if dh == handle => {
      let out = slot.pending_teardown_native_slot_wire
      slot.pending_teardown_native_slot_wire = None
      Ok(out)
    }
    _ => Err(WindowError::StaleWindowHandle)
  }
}

///|
/// Forces the next rendered frame on `handle` to emit a `full_reset` `"PRMS"` native slot update.
pub fn DesktopRuntime::request_native_slot_full_reset(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
) -> Result[Unit, WindowError] {
  match self.resolve_live(handle) {
    Err(e) => Err(e)
    Ok((_, session)) => {
      session.request_native_slot_full_reset()
      Ok(())
    }
  }
}

///|
/// Forces the next rendered frame on `handle` to emit a `full_reset` `ImageUpdateWire`.
pub fn DesktopRuntime::request_image_full_reset(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
) -> Result[Unit, WindowError] {
  match self.resolve_live(handle) {
    Err(e) => Err(e)
    Ok((_, session)) => {
      session.request_image_full_reset()
      Ok(())
    }
  }
}

///|
/// Queries non-reentrant `@shell.DragFeedback` for a live window.
pub fn DesktopRuntime::query_drag_feedback(
  self : DesktopRuntime,
  handle : @wire.WindowHandle,
) -> Result[@shell.DragFeedback, WindowError] {
  match self.resolve_live(handle) {
    Err(e) => Err(e)
    Ok((_, session)) => Ok(session.query_drag_feedback())
  }
}

///|
/// Returns `true` iff zero windows remain active and the shared `@delta.Runtime`
/// reports `is_clean() == true`.
pub fn DesktopRuntime::is_runtime_clean(self : DesktopRuntime) -> Bool {
  self.active_count == 0 && self.rt.diagnostics().is_clean()
}

///|
/// Returns diagnostics of the shared single-UI-thread `@delta.Runtime`.
pub fn DesktopRuntime::runtime_diagnostics(
  self : DesktopRuntime,
) -> @delta.RetainedDiagnostics {
  self.rt.diagnostics()
}

///|
priv struct VirtualWindowRecord {
  pool : ShapedTextPool
  host_images : Map[Int32, @wire.ImageSourceWire]
  mut last_image_update : @wire.ImageUpdateWire?
  mut staged : (StagedCandidate, @wire.DecodedFrameCommit)?
  mut staged_overlay : (StagedCandidate, @wire.DecodedFrameCommit)?
  mut backing_draw_count : Int32
  mut skipped_noop_frames : Int32
  mut clear_only_frames : Int32
  mut current_cursor : @wire.CursorKind
  mut last_frame : @wire.DecodedFrameCommit?
  mut last_overlay_frame : @wire.DecodedFrameCommit?
}

///|
/// Multi-window isomorphic desktop test host backed by a single `DesktopRuntime`
/// and per-window four-party `ShapedTextPool`s, supporting concurrent multi-window
/// interaction, explicit two-phase ack/reject, surface-loss recovery, and
/// asynchronous GPU flights outliving early window close.
pub struct MultiWindowVirtualHost {
  priv runtime : DesktopRuntime
  priv windows : Map[UInt64, VirtualWindowRecord]
  priv fallback_pool : ShapedTextPool
}

///|
/// Creates a new `MultiWindowVirtualHost` with a fresh shared `DesktopRuntime`.
pub fn MultiWindowVirtualHost::new() -> MultiWindowVirtualHost {
  {
    runtime: DesktopRuntime::new(),
    windows: Map([]),
    fallback_pool: ShapedTextPool::new(),
  }
}

///|
/// Returns the underlying shared `DesktopRuntime`.
pub fn MultiWindowVirtualHost::runtime(
  self : MultiWindowVirtualHost,
) -> DesktopRuntime {
  self.runtime
}

///|
fn MultiWindowVirtualHost::pool_for(
  self : MultiWindowVirtualHost,
  handle : @wire.WindowHandle,
) -> ShapedTextPool {
  match self.windows.get(handle.to_u64()) {
    Some(rec) => rec.pool
    None => self.fallback_pool
  }
}

///|
fn MultiWindowVirtualHost::sync_pending_images(
  self : MultiWindowVirtualHost,
  handle : @wire.WindowHandle,
  rec : VirtualWindowRecord,
) -> Result[Unit, WindowError] {
  match self.runtime.take_pending_image_update_wire(handle) {
    Ok(Some(img_wire)) =>
      match @wire.decode_image_update(img_wire) {
        Ok(decoded_img) => {
          apply_image_update_to_mirror(rec.host_images, decoded_img)
          rec.last_image_update = Some(decoded_img)
          Ok(())
        }
        Err(e) => Err(WindowError::Protocol(e))
      }
    Ok(None) => Ok(())
    Err(_) => Ok(())
  }
}

///|
fn MultiWindowVirtualHost::stage_wire(
  self : MultiWindowVirtualHost,
  handle : @wire.WindowHandle,
  commit_bytes : Bytes,
) -> Result[@wire.DecodedFrameCommit, WindowError] {
  match self.windows.get(handle.to_u64()) {
    Some(rec) => {
      if self.sync_pending_images(handle, rec) is Err(e) {
        return Err(e)
      }
      let decoded = match @wire.decode_frame_commit(commit_bytes) {
        Ok(d) => d
        Err(e) => return Err(WindowError::Protocol(e))
      }
      match rec.staged_overlay {
        Some((prev_ov_staged, _)) => {
          rec.pool.cancel_candidate(prev_ov_staged)
          rec.staged_overlay = None
        }
        None => ()
      }
      match rec.staged {
        Some((prev_staged, _)) => {
          rec.pool.cancel_candidate(prev_staged)
          rec.staged = None
        }
        None => ()
      }
      let staged = rec.pool.stage_candidate(decoded)
      rec.staged = Some((staged, decoded))
      match self.runtime.take_pending_overlay_commit_wire(handle) {
        Ok(Some(ov_bytes)) =>
          match @wire.decode_frame_commit(ov_bytes) {
            Ok(decoded_ov) => {
              let staged_ov = rec.pool.stage_candidate(decoded_ov)
              rec.staged_overlay = Some((staged_ov, decoded_ov))
            }
            Err(e) => return Err(WindowError::Protocol(e))
          }
        Ok(None) => rec.staged_overlay = None
        Err(_) => rec.staged_overlay = None
      }
      Ok(decoded)
    }
    None => Err(WindowError::StaleWindowHandle)
  }
}

///|
/// Opens a new window mounting `root`, renders its initial frame, and explicitly
/// acknowledges it (`ack_frame`).
pub fn MultiWindowVirtualHost::open_window(
  self : MultiWindowVirtualHost,
  root : (ViewCtx) -> Unit,
  width~ : Double = 400.0,
  height~ : Double = 300.0,
  scale_factor~ : Double = 1.0,
  platform~ : @focus.PlatformKind = @focus.PlatformKind::MacOS,
  split_overlay_plane~ : Bool = false,
  appearance~ : WindowAppearance = WindowAppearance::System,
  spawn_token~ : UInt64 = 0UL,
) -> Result[@wire.WindowHandle, WindowError] {
  let handle = match
    self.runtime.create_window(
      root,
      width~,
      height~,
      scale_factor~,
      platform~,
      split_overlay_plane~,
      appearance~,
      spawn_token~,
    ) {
    Ok(h) => h
    Err(e) => return Err(e)
  }
  let rec : VirtualWindowRecord = {
    pool: ShapedTextPool::new(),
    host_images: Map([]),
    last_image_update: None,
    staged: None,
    staged_overlay: None,
    backing_draw_count: 0,
    skipped_noop_frames: 0,
    clear_only_frames: 0,
    current_cursor: @wire.CursorKind::Arrow,
    last_frame: None,
    last_overlay_frame: None,
  }
  self.windows.set(handle.to_u64(), rec)
  ignore(self.runtime.set_window_text_layout_query(handle, Some(rec.pool)))
  match self.render_frame_staged(handle) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match self.ack_staged(handle) {
    Err(e) => Err(e)
    Ok(_) => Ok(handle)
  }
}

///|
/// Registers a custom business root component under `kind` on the underlying
/// `DesktopRuntime`.
pub fn MultiWindowVirtualHost::register_root(
  self : MultiWindowVirtualHost,
  kind : Int32,
  root : (ViewCtx) -> Unit,
) -> Unit {
  self.runtime.register_root(kind, root)
}

///|
/// Unregisters a previously registered custom business root for `kind`.
pub fn MultiWindowVirtualHost::unregister_root(
  self : MultiWindowVirtualHost,
  kind : Int32,
) -> Bool {
  self.runtime.unregister_root(kind)
}

///|
/// Opens a new window mounting a registered custom root or built-in root (`0..4`)
/// and renders + acks frame 0.
pub fn MultiWindowVirtualHost::open_window_by_kind(
  self : MultiWindowVirtualHost,
  app_kind : Int32,
  width~ : Double = 400.0,
  height~ : Double = 300.0,
  scale_factor~ : Double = 1.0,
  platform~ : @focus.PlatformKind = @focus.PlatformKind::MacOS,
  split_overlay_plane~ : Bool = false,
  appearance~ : WindowAppearance = WindowAppearance::System,
  spawn_token~ : UInt64 = 0UL,
) -> Result[@wire.WindowHandle, WindowError] {
  match self.runtime.resolve_root(app_kind) {
    Some(root) =>
      self.open_window(
        root,
        width~,
        height~,
        scale_factor~,
        platform~,
        split_overlay_plane~,
        appearance~,
        spawn_token~,
      )
    None => Err(WindowError::InvalidAppKind(app_kind))
  }
}

///|
/// Renders a candidate frame for `handle` and stages it in the window's four-party
/// `ShapedTextPool` WITHOUT confirming (`ack_frame`) it yet.
pub fn MultiWindowVirtualHost::render_frame_staged(
  self : MultiWindowVirtualHost,
  handle : @wire.WindowHandle,
) -> Result[@wire.DecodedFrameCommit, WindowError] {
  let pool = self.pool_for(handle)
  match self.runtime.render_frame_wire(handle, pool) {
    Err(e) => Err(e)
    Ok(commit_bytes) => self.stage_wire(handle, commit_bytes)
  }
}

///|
/// Encodes and dispatches `event` to `handle`, staging the resulting candidate
/// frame WITHOUT confirming (`ack_frame`) it yet. If `event` is `HostEvent::Close`,
/// routes through `close_window`.
pub fn MultiWindowVirtualHost::send_event_staged(
  self : MultiWindowVirtualHost,
  handle : @wire.WindowHandle,
  event : @wire.HostEvent,
) -> Result[@wire.DecodedFrameCommit, WindowError] {
  match event {
    Close => return self.close_window(handle)
    _ => ()
  }
  let encoded = match @wire.encode_host_event(event) {
    Ok(b) => b
    Err(e) => return Err(WindowError::Protocol(e))
  }
  let pool = self.pool_for(handle)
  match self.runtime.dispatch_event_wire(handle, encoded, pool) {
    Err(e) => Err(e)
    Ok(commit_bytes) =>
      if !self.runtime.is_window_alive(handle) {
        self.apply_teardown_wire(handle, commit_bytes)
      } else {
        self.stage_wire(handle, commit_bytes)
      }
  }
}

///|
/// Commits the staged candidate for `handle` in its `ShapedTextPool` and explicitly
/// calls `DesktopRuntime::ack_frame(handle, frame_seq)`. When `async_gpu` is `true`,
/// returns `Some(GpuFlightTicket)` whose `gpu_in_flight` refs remain held until
/// `finish_gpu_flight(handle, ticket)` is called.
pub fn MultiWindowVirtualHost::ack_staged(
  self : MultiWindowVirtualHost,
  handle : @wire.WindowHandle,
  async_gpu~ : Bool = false,
) -> Result[GpuFlightTicket?, WindowError] {
  if !self.runtime.is_window_alive(handle) {
    return Err(WindowError::StaleWindowHandle)
  }
  match self.windows.get(handle.to_u64()) {
    None => Err(WindowError::StaleWindowHandle)
    Some(rec) =>
      match rec.staged {
        None => Err(WindowError::FrameAck(FrameAckError::NoPendingCommit))
        Some((staged, decoded)) => {
          rec.staged = None
          let ov_opt = rec.staged_overlay
          rec.staged_overlay = None
          let mut ov_drawn_ids : Array[Int32] = []
          match ov_opt {
            Some((staged_ov, decoded_ov)) => {
              if async_gpu {
                let ov_ticket = rec.pool.commit_candidate_async(
                  staged_ov, decoded_ov,
                )
                ov_drawn_ids = ov_ticket.drawn_ids
              } else {
                rec.pool.commit_candidate_sync(staged_ov, decoded_ov)
              }
              match self.runtime.ack_overlay_frame(handle, decoded_ov.frame_seq) {
                Err(e) => return Err(e)
                Ok(_) => ()
              }
              rec.last_overlay_frame = Some(decoded_ov)
            }
            None => ()
          }
          let ticket_opt = if async_gpu {
            let base_ticket = rec.pool.commit_candidate_async(staged, decoded)
            for id in ov_drawn_ids {
              base_ticket.drawn_ids.push(id)
            }
            Some(base_ticket)
          } else {
            rec.pool.commit_candidate_sync(staged, decoded)
            None
          }
          match self.runtime.ack_frame(handle, decoded.frame_seq) {
            Err(e) => return Err(e)
            Ok(_) => ()
          }
          if decoded.is_noop() {
            rec.skipped_noop_frames = rec.skipped_noop_frames + 1
          } else {
            rec.backing_draw_count = rec.backing_draw_count + 1
            if decoded.has_damage() && !decoded.has_ops() {
              rec.clear_only_frames = rec.clear_only_frames + 1
            }
          }
          rec.current_cursor = decoded.cursor
          rec.last_frame = Some(decoded)
          Ok(ticket_opt)
        }
      }
  }
}

///|
/// Rejects the staged candidate for `handle`, releasing `candidate_held` without
/// altering `scene_held` and calling `DesktopRuntime::reject_frame`.
pub fn MultiWindowVirtualHost::reject_staged(
  self : MultiWindowVirtualHost,
  handle : @wire.WindowHandle,
) -> Result[Unit, WindowError] {
  if !self.runtime.is_window_alive(handle) {
    return Err(WindowError::StaleWindowHandle)
  }
  match self.windows.get(handle.to_u64()) {
    None => Err(WindowError::StaleWindowHandle)
    Some(rec) =>
      match rec.staged {
        None => Err(WindowError::FrameAck(FrameAckError::NoPendingCommit))
        Some((staged, decoded)) => {
          rec.staged = None
          match rec.staged_overlay {
            Some((staged_ov, _)) => {
              rec.staged_overlay = None
              rec.pool.cancel_candidate(staged_ov)
            }
            None => ()
          }
          rec.pool.cancel_candidate(staged)
          self.runtime.reject_frame(handle, decoded.frame_seq)
        }
      }
  }
}

///|
/// Encodes and dispatches `event` to `handle` WITHOUT rendering or committing a
/// frame (`dispatch_event_wire_only`). Returns `Ok(None)` for regular events.
/// `HostEvent::Close` tears down immediately via `close_window` and returns
/// `Ok(Some(teardown_commit))`.
pub fn MultiWindowVirtualHost::send_event_only(
  self : MultiWindowVirtualHost,
  handle : @wire.WindowHandle,
  event : @wire.HostEvent,
) -> Result[@wire.DecodedFrameCommit?, WindowError] {
  match event {
    Close =>
      match self.close_window(handle) {
        Ok(d) => Ok(Some(d))
        Err(e) => Err(e)
      }
    _ => {
      let encoded = match @wire.encode_host_event(event) {
        Ok(b) => b
        Err(e) => return Err(WindowError::Protocol(e))
      }
      let pool = self.pool_for(handle)
      match self.runtime.dispatch_event_wire_only(handle, encoded, pool) {
        Err(e) => Err(e)
        Ok(None) => Ok(None)
        Ok(Some(commit_bytes)) =>
          if !self.runtime.is_window_alive(handle) {
            match self.apply_teardown_wire(handle, commit_bytes) {
              Ok(d) => Ok(Some(d))
              Err(e) => Err(e)
            }
          } else {
            match @wire.decode_frame_commit(commit_bytes) {
              Ok(d) => Ok(Some(d))
              Err(e) => Err(WindowError::Protocol(e))
            }
          }
      }
    }
  }
}

///|
/// Renders, synchronously commits, and acknowledges a single frame for `handle`
/// (typically after one or more coalesced `send_event_only` inputs).
pub fn MultiWindowVirtualHost::render_frame(
  self : MultiWindowVirtualHost,
  handle : @wire.WindowHandle,
) -> Result[@wire.DecodedFrameCommit, WindowError] {
  let decoded = match self.render_frame_staged(handle) {
    Ok(d) => d
    Err(e) => return Err(e)
  }
  match self.ack_staged(handle, async_gpu=false) {
    Ok(_) => Ok(decoded)
    Err(e) => Err(e)
  }
}

///|
/// Returns the current monotonic clock timestamp (in milliseconds) for `handle`.
pub fn MultiWindowVirtualHost::clock_ms(
  self : MultiWindowVirtualHost,
  handle : @wire.WindowHandle,
) -> Result[Int64, WindowError] {
  self.runtime.clock_ms(handle)
}

///|
/// Monotonically advances `handle`'s clock to `now_ms`, ticking registered
/// tooltips and stepping active smooth-scroll animations.
pub fn MultiWindowVirtualHost::advance_clock(
  self : MultiWindowVirtualHost,
  handle : @wire.WindowHandle,
  now_ms : Int64,
) -> Result[Bool, WindowError] {
  self.runtime.advance_clock(handle, now_ms)
}

///|
/// Returns `true` iff `handle` has pending tooltip hover timers or active
/// smooth-scroll animations.
pub fn MultiWindowVirtualHost::has_active_timers_or_animations(
  self : MultiWindowVirtualHost,
  handle : @wire.WindowHandle,
) -> Result[Bool, WindowError] {
  self.runtime.has_active_timers_or_animations(handle)
}

///|
/// Returns `true` iff the most recently dispatched event on `handle` was a
/// `HostEvent::KeyEvent` consumed by `FocusManager` or `MenuBar` shortcuts.
pub fn MultiWindowVirtualHost::last_key_handled(
  self : MultiWindowVirtualHost,
  handle : @wire.WindowHandle,
) -> Result[Bool, WindowError] {
  self.runtime.last_key_handled(handle)
}

///|
/// Convenience single-step event dispatch that stages, synchronously applies,
/// and explicitly acknowledges the resulting `FrameCommit`.
pub fn MultiWindowVirtualHost::send_event(
  self : MultiWindowVirtualHost,
  handle : @wire.WindowHandle,
  event : @wire.HostEvent,
) -> Result[@wire.DecodedFrameCommit, WindowError] {
  match event {
    Close => return self.close_window(handle)
    _ => ()
  }
  let decoded = match self.send_event_staged(handle, event) {
    Ok(d) => d
    Err(e) => return Err(e)
  }
  if !self.runtime.is_window_alive(handle) {
    return Ok(decoded)
  }
  match self.ack_staged(handle, async_gpu=false) {
    Ok(_) => Ok(decoded)
    Err(e) => Err(e)
  }
}

///|
/// Injects GPU backing surface loss on `handle`: cancels any staged candidate
/// and invokes `DesktopRuntime::on_surface_lost(handle)` so the next rendered
/// frame performs full-viewport resynchronization.
pub fn MultiWindowVirtualHost::trigger_surface_lost(
  self : MultiWindowVirtualHost,
  handle : @wire.WindowHandle,
) -> Result[Unit, WindowError] {
  if !self.runtime.is_window_alive(handle) {
    return Err(WindowError::StaleWindowHandle)
  }
  match self.windows.get(handle.to_u64()) {
    Some(rec) => {
      match rec.staged_overlay {
        Some((staged_ov, _)) => {
          rec.staged_overlay = None
          rec.pool.cancel_candidate(staged_ov)
        }
        None => ()
      }
      match rec.staged {
        Some((staged, _)) => {
          rec.staged = None
          rec.pool.cancel_candidate(staged)
        }
        None => ()
      }
    }
    None => ()
  }
  self.runtime.on_surface_lost(handle)
}

fn MultiWindowVirtualHost::apply_teardown_wire(
  self : MultiWindowVirtualHost,
  handle : @wire.WindowHandle,
  commit_bytes : Bytes,
) -> Result[@wire.DecodedFrameCommit, WindowError] {
  let decoded = match @wire.decode_frame_commit(commit_bytes) {
    Ok(d) => d
    Err(e) => return Err(WindowError::Protocol(e))
  }
  match self.windows.get(handle.to_u64()) {
    Some(rec) => {
      if self.sync_pending_images(handle, rec) is Err(e) {
        return Err(e)
      }
      match rec.staged_overlay {
        Some((staged_ov, _)) => {
          rec.staged_overlay = None
          rec.pool.cancel_candidate(staged_ov)
        }
        None => ()
      }
      match rec.staged {
        Some((staged, _)) => {
          rec.staged = None
          rec.pool.cancel_candidate(staged)
        }
        None => ()
      }
      match self.runtime.take_pending_overlay_commit_wire(handle) {
        Ok(Some(ov_bytes)) =>
          match @wire.decode_frame_commit(ov_bytes) {
            Ok(decoded_ov) => {
              rec.pool.apply_commit(decoded_ov)
              rec.last_overlay_frame = Some(decoded_ov)
            }
            Err(e) => return Err(WindowError::Protocol(e))
          }
        _ => ()
      }
      rec.pool.apply_commit(decoded)
      rec.current_cursor = decoded.cursor
      rec.last_frame = Some(decoded)
    }
    None => ()
  }
  Ok(decoded)
}

///|
/// Closes `handle`: cancels any unconfirmed staged candidate, tears down the
/// window in `DesktopRuntime`, applies teardown `scene_retired_ids` to its pool,
/// while preserving any active asynchronous `GpuFlightTicket`s until GPU completion.
pub fn MultiWindowVirtualHost::close_window(
  self : MultiWindowVirtualHost,
  handle : @wire.WindowHandle,
) -> Result[@wire.DecodedFrameCommit, WindowError] {
  let pool = self.pool_for(handle)
  let commit_bytes = match self.runtime.destroy_window_wire(handle, pool) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  self.apply_teardown_wire(handle, commit_bytes)
}

///|
/// Completes an asynchronous `GpuFlightTicket` for `handle` (valid even after
/// `close_window` to model delayed GPU completion & deferred physical release).
pub fn MultiWindowVirtualHost::finish_gpu_flight(
  self : MultiWindowVirtualHost,
  handle : @wire.WindowHandle,
  ticket : GpuFlightTicket,
) -> Bool {
  match self.windows.get(handle.to_u64()) {
    Some(rec) => {
      rec.pool.finish_gpu_flight(ticket)
      true
    }
    None => false
  }
}

///|
/// Returns the per-window `ShapedTextPool` (remains inspectable after close to
/// verify deferred GPU release reaches zero).
pub fn MultiWindowVirtualHost::pool_of(
  self : MultiWindowVirtualHost,
  handle : @wire.WindowHandle,
) -> ShapedTextPool? {
  self.windows.get(handle.to_u64()).map(r => r.pool)
}

///|
/// Returns the last confirmed `DecodedFrameCommit` for `handle`.
pub fn MultiWindowVirtualHost::last_frame_of(
  self : MultiWindowVirtualHost,
  handle : @wire.WindowHandle,
) -> @wire.DecodedFrameCommit? {
  match self.windows.get(handle.to_u64()) {
    Some(rec) => rec.last_frame
    None => None
  }
}

///|
/// Returns the current cursor reported for `handle`.
pub fn MultiWindowVirtualHost::cursor_of(
  self : MultiWindowVirtualHost,
  handle : @wire.WindowHandle,
) -> @wire.CursorKind? {
  self.windows.get(handle.to_u64()).map(r => r.current_cursor)
}

///|
/// Collects all live text strings drawn by `DrawTextRun` ops in `handle`'s last frame.
pub fn MultiWindowVirtualHost::last_drawn_texts_of(
  self : MultiWindowVirtualHost,
  handle : @wire.WindowHandle,
) -> Array[String] {
  let out : Array[String] = []
  match self.windows.get(handle.to_u64()) {
    Some(rec) =>
      match rec.last_frame {
        Some(frame) =>
          for op in frame.display_frame.ops() {
            match op {
              @locus.RenderOp::DrawTextRun(shaped_text~, ..) =>
                match rec.pool.text_of(shaped_text.to_raw()) {
                  Some(t) => out.push(t)
                  None => ()
                }
              _ => ()
            }
          }
        None => ()
      }
    None => ()
  }
  out
}

///|
/// Registers a straight non-premultiplied RGBA8 pixel buffer on `handle`.
pub fn MultiWindowVirtualHost::register_image_rgba8(
  self : MultiWindowVirtualHost,
  handle : @wire.WindowHandle,
  width~ : Int32,
  height~ : Int32,
  bytes : Bytes,
  stride~ : Int32 = 0,
  id? : @locus.ImageId,
) -> Result[@locus.ImageId, WindowError] {
  self.runtime.register_image_rgba8(handle, width~, height~, bytes, stride~, id?)
}

///|
/// Registers PNG or JPEG encoded bytes on `handle`.
pub fn MultiWindowVirtualHost::register_image_encoded(
  self : MultiWindowVirtualHost,
  handle : @wire.WindowHandle,
  bytes : Bytes,
  id? : @locus.ImageId,
) -> Result[@locus.ImageId, WindowError] {
  self.runtime.register_image_encoded(handle, bytes, id?)
}

///|
/// Registers a local image file path on `handle`.
pub fn MultiWindowVirtualHost::register_image_file(
  self : MultiWindowVirtualHost,
  handle : @wire.WindowHandle,
  path : String,
  id? : @locus.ImageId,
) -> Result[@locus.ImageId, WindowError] {
  self.runtime.register_image_file(handle, path, id?)
}

///|
/// Updates an already registered image `id` on `handle` with RGBA8 pixels.
pub fn MultiWindowVirtualHost::update_image_rgba8(
  self : MultiWindowVirtualHost,
  handle : @wire.WindowHandle,
  id : @locus.ImageId,
  width~ : Int32,
  height~ : Int32,
  bytes : Bytes,
  stride~ : Int32 = 0,
) -> Result[Unit, WindowError] {
  self.runtime.update_image_rgba8(handle, id, width~, height~, bytes, stride~)
}

///|
/// Updates an already registered image `id` on `handle` with PNG/JPEG bytes.
pub fn MultiWindowVirtualHost::update_image_encoded(
  self : MultiWindowVirtualHost,
  handle : @wire.WindowHandle,
  id : @locus.ImageId,
  bytes : Bytes,
) -> Result[Unit, WindowError] {
  self.runtime.update_image_encoded(handle, id, bytes)
}

///|
/// Updates an already registered image `id` on `handle` with a local file path.
pub fn MultiWindowVirtualHost::update_image_file(
  self : MultiWindowVirtualHost,
  handle : @wire.WindowHandle,
  id : @locus.ImageId,
  path : String,
) -> Result[Unit, WindowError] {
  self.runtime.update_image_file(handle, id, path)
}

///|
/// Explicitly releases an image `id` on `handle`.
pub fn MultiWindowVirtualHost::release_image(
  self : MultiWindowVirtualHost,
  handle : @wire.WindowHandle,
  id : @locus.ImageId,
) -> Result[Bool, WindowError] {
  self.runtime.release_image(handle, id)
}

///|
/// Returns `true` iff `id` is currently registered in `handle`'s session image pool.
pub fn MultiWindowVirtualHost::has_image(
  self : MultiWindowVirtualHost,
  handle : @wire.WindowHandle,
  id : @locus.ImageId,
) -> Result[Bool, WindowError] {
  self.runtime.has_image(handle, id)
}

///|
/// Returns the count of currently live images in `handle`'s session image pool.
pub fn MultiWindowVirtualHost::image_count(
  self : MultiWindowVirtualHost,
  handle : @wire.WindowHandle,
) -> Result[Int32, WindowError] {
  self.runtime.image_count(handle)
}

///|
/// Returns the count of images currently live in `handle`'s decoded `"PRMI"` host mirror.
pub fn MultiWindowVirtualHost::host_image_count_of(
  self : MultiWindowVirtualHost,
  handle : @wire.WindowHandle,
) -> Int32 {
  match self.windows.get(handle.to_u64()) {
    Some(rec) => rec.host_images.length()
    None => 0
  }
}

///|
/// Returns `true` iff `id` is present in `handle`'s decoded `"PRMI"` host mirror.
pub fn MultiWindowVirtualHost::host_has_image_of(
  self : MultiWindowVirtualHost,
  handle : @wire.WindowHandle,
  id : @locus.ImageId,
) -> Bool {
  match self.windows.get(handle.to_u64()) {
    Some(rec) => rec.host_images.contains(id.to_raw())
    None => false
  }
}

///|
/// Returns the decoded `ImageSourceWire` stored in `handle`'s host mirror for `id`.
pub fn MultiWindowVirtualHost::host_image_source_of(
  self : MultiWindowVirtualHost,
  handle : @wire.WindowHandle,
  id : @locus.ImageId,
) -> @wire.ImageSourceWire? {
  match self.windows.get(handle.to_u64()) {
    Some(rec) => rec.host_images.get(id.to_raw())
    None => None
  }
}

///|
/// Returns the last decoded `"PRMI"` `ImageUpdateWire` applied on `handle`.
pub fn MultiWindowVirtualHost::last_image_update_of(
  self : MultiWindowVirtualHost,
  handle : @wire.WindowHandle,
) -> @wire.ImageUpdateWire? {
  match self.windows.get(handle.to_u64()) {
    Some(rec) => rec.last_image_update
    None => None
  }
}

///|
/// Enables or disables dual-plane overlay separation on `handle`.
pub fn MultiWindowVirtualHost::set_split_overlay_plane(
  self : MultiWindowVirtualHost,
  handle : @wire.WindowHandle,
  enabled : Bool,
) -> Result[Unit, WindowError] {
  self.runtime.set_split_overlay_plane(handle, enabled)
}

///|
/// Returns `true` iff dual-plane overlay separation is currently enabled on `handle`.
pub fn MultiWindowVirtualHost::split_overlay_plane(
  self : MultiWindowVirtualHost,
  handle : @wire.WindowHandle,
) -> Result[Bool, WindowError] {
  self.runtime.split_overlay_plane(handle)
}

///|
/// Non-reentrant overlay hit-test at logical coordinates `(x, y)` on `handle`.
pub fn MultiWindowVirtualHost::hit_test_overlay(
  self : MultiWindowVirtualHost,
  handle : @wire.WindowHandle,
  x : Double,
  y : Double,
) -> Result[Bool, WindowError] {
  self.runtime.hit_test_overlay(handle, x, y)
}

///|
/// Returns the last decoded overlay `FrameCommit` applied on `handle`, if any.
pub fn MultiWindowVirtualHost::last_overlay_frame_of(
  self : MultiWindowVirtualHost,
  handle : @wire.WindowHandle,
) -> @wire.DecodedFrameCommit? {
  match self.windows.get(handle.to_u64()) {
    Some(rec) => rec.last_overlay_frame
    None => None
  }
}

///|
/// Requests a frame wake for `handle` (`D-01`).
pub fn MultiWindowVirtualHost::request_frame(
  self : MultiWindowVirtualHost,
  handle : @wire.WindowHandle,
) -> Bool {
  self.runtime.request_frame(handle)
}

///|
/// Returns the opaque `UInt64` spawn token associated with `handle` (`D-01`).
pub fn MultiWindowVirtualHost::window_spawn_token(
  self : MultiWindowVirtualHost,
  handle : @wire.WindowHandle,
) -> Result[UInt64, WindowError] {
  self.runtime.window_spawn_token(handle)
}

///|
/// Requests the host to asynchronously raise and bring `target` window to front (`D-01`).
pub fn MultiWindowVirtualHost::request_raise_window(
  self : MultiWindowVirtualHost,
  handle : @wire.WindowHandle,
  target : @wire.WindowHandle,
) -> Result[Bool, WindowError] {
  self.runtime.request_raise_window(handle, target)
}

///|
/// Clears internal focus and requests the host to focus the live, visible
/// `NativeSurfaceSlot` identified by `slot_id` on `handle` (`REQ-04`, `D-04`).
pub fn MultiWindowVirtualHost::request_focus_native_slot(
  self : MultiWindowVirtualHost,
  handle : @wire.WindowHandle,
  slot_id : Int32,
) -> Result[Bool, WindowError] {
  self.runtime.request_focus_native_slot(handle, slot_id)
}

///|
/// Drains queued `WindowLifecycleRequest`s recorded for `handle` (`D-04`).
pub fn MultiWindowVirtualHost::drain_lifecycle_requests(
  self : MultiWindowVirtualHost,
  handle : @wire.WindowHandle,
) -> Result[Array[WindowLifecycleRequest], WindowError] {
  self.runtime.drain_window_lifecycle_requests(handle)
}

///|
/// Requests a runtime appearance switch for `handle` (`F-04`).
pub fn MultiWindowVirtualHost::request_set_appearance(
  self : MultiWindowVirtualHost,
  handle : @wire.WindowHandle,
  appearance : WindowAppearance,
) -> Result[Bool, WindowError] {
  self.runtime.request_set_appearance(handle, appearance)
}

///|
/// Returns `handle`'s current `WindowAppearance`.
pub fn MultiWindowVirtualHost::window_appearance(
  self : MultiWindowVirtualHost,
  handle : @wire.WindowHandle,
) -> Result[WindowAppearance, WindowError] {
  self.runtime.window_appearance(handle)
}

///|
/// Returns `handle`'s host OS effective dark-mode state.
pub fn MultiWindowVirtualHost::system_is_dark(
  self : MultiWindowVirtualHost,
  handle : @wire.WindowHandle,
) -> Result[Bool, WindowError] {
  self.runtime.system_is_dark(handle)
}

///|
/// Returns `handle`'s effective dark-mode state.
pub fn MultiWindowVirtualHost::effective_is_dark(
  self : MultiWindowVirtualHost,
  handle : @wire.WindowHandle,
) -> Result[Bool, WindowError] {
  self.runtime.effective_is_dark(handle)
}

///|
/// Injects a deterministic `HostEvent::SystemAppearanceChanged` wire event to `handle`
/// and commits the resulting frame (`F-04`).
pub fn MultiWindowVirtualHost::set_system_dark(
  self : MultiWindowVirtualHost,
  handle : @wire.WindowHandle,
  dark : Bool,
) -> Result[@wire.DecodedFrameCommit, WindowError] {
  self.send_event(handle, @wire.HostEvent::SystemAppearanceChanged(dark~))
}
