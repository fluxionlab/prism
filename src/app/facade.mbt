///|
/// Reserved business root kind identifier for custom application roots
/// registered via `DesktopApp::register_custom_root` / `DesktopRuntime::register_root`
/// or compiled into `src/spine_native/app_entry.mbt` (`PRISM_APP_KIND_CUSTOM`).
pub const APP_KIND_CUSTOM : Int32 = 100

///|
fn sanitize_window_dim(value : Double, fallback : Double) -> Double {
  if value.is_nan() || value.is_inf() || value <= 0.0 {
    fallback
  } else {
    value
  }
}

///|
/// Window presentation mode for native desktop shells (`Headless` offscreen CI
/// vs `Onscreen` visible interactive window).
#derive(Eq, Debug)
pub(all) enum WindowMode {
  Headless
  Onscreen
}

///|
/// Preferred window chrome appearance (`System`, `Light`, `Dark`).
#derive(Eq, Debug)
pub(all) enum WindowAppearance {
  System
  Light
  Dark
}

///|
/// Declarative window creation parameters for `DesktopApp`.
/// All floating-point fields are sanitized on construction so `WindowConfig`
/// never stores `NaN`, infinite, or non-positive values and always maintains
/// `min_width <= max_width` and `min_height <= max_height`.
#derive(Eq, Debug)
pub struct WindowConfig {
  width : Double
  height : Double
  scale_factor : Double
  platform : @focus.PlatformKind
  window_mode : WindowMode
  title : String
  min_width : Double
  min_height : Double
  max_width : Double
  max_height : Double
  appearance : WindowAppearance
  vsync_coalescing : Bool
  caret_blink_ms : Int32
  split_overlay_plane : Bool
}

///|
/// Constructs a sanitized `WindowConfig`. Default values preserve headless
/// offscreen semantics for full backward compatibility.
pub fn WindowConfig::new(
  width~ : Double = 800.0,
  height~ : Double = 600.0,
  scale_factor~ : Double = 1.0,
  platform~ : @focus.PlatformKind = @focus.PlatformKind::MacOS,
  window_mode~ : WindowMode = WindowMode::Headless,
  title~ : String = "",
  min_width~ : Double = 1.0,
  min_height~ : Double = 1.0,
  max_width~ : Double = 16384.0,
  max_height~ : Double = 16384.0,
  appearance~ : WindowAppearance = WindowAppearance::System,
  vsync_coalescing~ : Bool = false,
  caret_blink_ms~ : Int32 = 0,
  split_overlay_plane~ : Bool = false,
) -> WindowConfig {
  let clean_min_w = sanitize_window_dim(min_width, 1.0)
  let clean_min_h = sanitize_window_dim(min_height, 1.0)
  let raw_max_w = sanitize_window_dim(max_width, 16384.0)
  let raw_max_h = sanitize_window_dim(max_height, 16384.0)
  let clean_max_w = if raw_max_w < clean_min_w {
    clean_min_w
  } else {
    raw_max_w
  }
  let clean_max_h = if raw_max_h < clean_min_h {
    clean_min_h
  } else {
    raw_max_h
  }
  let clean_blink = if caret_blink_ms < 0 { 0 } else { caret_blink_ms }
  {
    width: sanitize_window_dim(width, 800.0),
    height: sanitize_window_dim(height, 600.0),
    scale_factor: sanitize_window_dim(scale_factor, 1.0),
    platform,
    window_mode,
    title,
    min_width: clean_min_w,
    min_height: clean_min_h,
    max_width: clean_max_w,
    max_height: clean_max_h,
    appearance,
    vsync_coalescing,
    caret_blink_ms: clean_blink,
    split_overlay_plane,
  }
}

///|
/// Returns an onscreen interactive `WindowConfig` preset with VSync frame
/// coalescing and standard caret blink timing enabled.
pub fn WindowConfig::onscreen(
  width~ : Double = 1024.0,
  height~ : Double = 680.0,
  scale_factor~ : Double = 1.0,
  platform~ : @focus.PlatformKind = @focus.PlatformKind::MacOS,
  title~ : String = "Prism",
  min_width~ : Double = 320.0,
  min_height~ : Double = 240.0,
  max_width~ : Double = 16384.0,
  max_height~ : Double = 16384.0,
  appearance~ : WindowAppearance = WindowAppearance::System,
  vsync_coalescing~ : Bool = true,
  caret_blink_ms~ : Int32 = 530,
  split_overlay_plane~ : Bool = false,
) -> WindowConfig {
  WindowConfig::new(
    width~,
    height~,
    scale_factor~,
    platform~,
    window_mode=WindowMode::Onscreen,
    title~,
    min_width~,
    min_height~,
    max_width~,
    max_height~,
    appearance~,
    vsync_coalescing~,
    caret_blink_ms~,
    split_overlay_plane~,
  )
}

///|
/// Returns the default `WindowConfig` (`800x600`, `1.0x`, `MacOS`, `Headless`).
pub fn WindowConfig::default() -> WindowConfig {
  WindowConfig::new()
}

///|
/// High-level orthogonal desktop application facade encapsulating a single-UI-thread
/// multi-window host (`MultiWindowVirtualHost` / `DesktopRuntime`) with custom
/// business root registration and zero wire-protocol byte exposure.
///
/// The exact same `(ViewCtx) -> Unit` root component mounted here runs identically
/// inside the native C-ABI / macOS / Windows hosts (`src/spine_native/app_entry.mbt`).
pub struct DesktopApp {
  priv host : MultiWindowVirtualHost
  priv default_platform : @focus.PlatformKind
}

///|
/// Creates a fresh `DesktopApp` using `platform` as the default keyboard/menu
/// shortcut convention when `WindowConfig` is omitted.
pub fn DesktopApp::new(
  platform~ : @focus.PlatformKind = @focus.PlatformKind::MacOS,
) -> DesktopApp {
  { host: MultiWindowVirtualHost::new(), default_platform: platform, }
}

///|
/// Registers a custom Run-Once business root component under `kind`
/// (for example `APP_KIND_CUSTOM` or any application-defined integer ID).
pub fn DesktopApp::register_root(
  self : DesktopApp,
  kind : Int32,
  root : (ViewCtx) -> Unit,
) -> Unit {
  self.host.register_root(kind, root)
}

///|
/// Registers the primary custom business root component under `APP_KIND_CUSTOM`.
pub fn DesktopApp::register_custom_root(
  self : DesktopApp,
  root : (ViewCtx) -> Unit,
) -> Unit {
  self.host.register_root(APP_KIND_CUSTOM, root)
}

///|
/// Unregisters a previously registered custom business root for `kind`.
pub fn DesktopApp::unregister_root(self : DesktopApp, kind : Int32) -> Bool {
  self.host.unregister_root(kind)
}

///|
/// Clears all registered custom business root factories on this application.
pub fn DesktopApp::clear_roots(self : DesktopApp) -> Unit {
  self.host.runtime().clear_roots()
}

///|
fn DesktopApp::resolve_config(
  self : DesktopApp,
  config : WindowConfig?,
) -> WindowConfig {
  match config {
    Some(c) => c
    None => WindowConfig::new(platform=self.default_platform)
  }
}

///|
/// Opens a new window mounting Run-Once business root `(ViewCtx) -> Unit` with
/// `config`, installing the configured platform convention BEFORE `root(ctx)`
/// mounts and BEFORE Frame 0 renders and commits.
pub fn DesktopApp::open_window(
  self : DesktopApp,
  root : (ViewCtx) -> Unit,
  config? : WindowConfig,
  spawn_token~ : UInt64 = 0UL,
) -> Result[@wire.WindowHandle, WindowError] {
  let cfg = self.resolve_config(config)
  self.host.open_window(
    root,
    width=cfg.width,
    height=cfg.height,
    scale_factor=cfg.scale_factor,
    platform=cfg.platform,
    split_overlay_plane=cfg.split_overlay_plane,
    appearance=cfg.appearance,
    spawn_token~,
  )
}

///|
/// Opens a new window mounting a registered custom root (defaulting to
/// `APP_KIND_CUSTOM`) or a built-in root kind (`0..4`), installing the
/// configured platform convention BEFORE `root(ctx)` mounts and BEFORE Frame 0
/// renders and commits.
pub fn DesktopApp::open_custom(
  self : DesktopApp,
  kind~ : Int32 = APP_KIND_CUSTOM,
  config? : WindowConfig,
  spawn_token~ : UInt64 = 0UL,
) -> Result[@wire.WindowHandle, WindowError] {
  let cfg = self.resolve_config(config)
  self.host.open_window_by_kind(
    kind,
    width=cfg.width,
    height=cfg.height,
    scale_factor=cfg.scale_factor,
    platform=cfg.platform,
    split_overlay_plane=cfg.split_overlay_plane,
    appearance=cfg.appearance,
    spawn_token~,
  )
}

///|
/// Returns the opaque `UInt64` spawn token associated with `handle` (`D-01`).
pub fn DesktopApp::window_spawn_token(
  self : DesktopApp,
  handle : @wire.WindowHandle,
) -> Result[UInt64, WindowError] {
  self.host.window_spawn_token(handle)
}

///|
/// Requests the host to asynchronously raise and bring `target` window to front (`D-01`).
pub fn DesktopApp::request_raise_window(
  self : DesktopApp,
  handle : @wire.WindowHandle,
  target : @wire.WindowHandle,
) -> Result[Bool, WindowError] {
  self.host.request_raise_window(handle, target)
}

///|
/// Clears internal focus and requests the host to focus the live, visible
/// `NativeSurfaceSlot` identified by `slot_id` on `handle` (`REQ-04`, `D-04`).
pub fn DesktopApp::request_focus_native_slot(
  self : DesktopApp,
  handle : @wire.WindowHandle,
  slot_id : Int32,
) -> Result[Bool, WindowError] {
  self.host.request_focus_native_slot(handle, slot_id)
}

///|
/// Dispatches a typed `@wire.HostEvent` to `handle` and commits the resulting frame.
pub fn DesktopApp::dispatch_event(
  self : DesktopApp,
  handle : @wire.WindowHandle,
  event : @wire.HostEvent,
) -> Result[@wire.DecodedFrameCommit, WindowError] {
  self.host.send_event(handle, event)
}

///|
/// Dispatches a typed `@wire.HostEvent` to `handle` WITHOUT rendering a frame,
/// allowing multiple high-frequency inputs to coalesce into a single subsequent
/// `DesktopApp::render_frame` call. `HostEvent::Close` still tears down
/// immediately and returns `Ok(Some(teardown_commit))`.
pub fn DesktopApp::dispatch_event_only(
  self : DesktopApp,
  handle : @wire.WindowHandle,
  event : @wire.HostEvent,
) -> Result[@wire.DecodedFrameCommit?, WindowError] {
  self.host.send_event_only(handle, event)
}

///|
/// Renders and commits one incremental frame for `handle` (typically following
/// one or more coalesced `DesktopApp::dispatch_event_only` inputs).
pub fn DesktopApp::render_frame(
  self : DesktopApp,
  handle : @wire.WindowHandle,
) -> Result[@wire.DecodedFrameCommit, WindowError] {
  self.host.render_frame(handle)
}

///|
/// Returns the current monotonic clock timestamp (in milliseconds) for `handle`.
pub fn DesktopApp::clock_ms(
  self : DesktopApp,
  handle : @wire.WindowHandle,
) -> Result[Int64, WindowError] {
  self.host.clock_ms(handle)
}

///|
/// Monotonically advances `handle`'s clock to `now_ms`, ticking registered
/// tooltips and stepping active smooth-scroll animations.
pub fn DesktopApp::advance_clock(
  self : DesktopApp,
  handle : @wire.WindowHandle,
  now_ms : Int64,
) -> Result[Bool, WindowError] {
  self.host.advance_clock(handle, now_ms)
}

///|
/// Returns `true` iff `handle` has pending tooltip hover timers or active
/// smooth-scroll animations requiring further frame/clock ticks.
pub fn DesktopApp::has_active_timers_or_animations(
  self : DesktopApp,
  handle : @wire.WindowHandle,
) -> Result[Bool, WindowError] {
  self.host.has_active_timers_or_animations(handle)
}

///|
/// Returns `true` iff the most recently dispatched event on `handle` was a
/// `HostEvent::KeyEvent` consumed by `FocusManager` or `MenuBar` shortcuts.
pub fn DesktopApp::last_key_handled(
  self : DesktopApp,
  handle : @wire.WindowHandle,
) -> Result[Bool, WindowError] {
  self.host.last_key_handled(handle)
}

///|
/// Enables or disables dual-plane overlay separation on `handle`.
pub fn DesktopApp::set_split_overlay_plane(
  self : DesktopApp,
  handle : @wire.WindowHandle,
  enabled : Bool,
) -> Result[Unit, WindowError] {
  self.host.set_split_overlay_plane(handle, enabled)
}

///|
/// Returns `true` iff dual-plane overlay separation is currently enabled on `handle`.
pub fn DesktopApp::split_overlay_plane(
  self : DesktopApp,
  handle : @wire.WindowHandle,
) -> Result[Bool, WindowError] {
  self.host.split_overlay_plane(handle)
}

///|
/// Non-reentrant overlay hit-test at logical coordinates `(x, y)` on `handle`.
pub fn DesktopApp::hit_test_overlay(
  self : DesktopApp,
  handle : @wire.WindowHandle,
  x : Double,
  y : Double,
) -> Result[Bool, WindowError] {
  self.host.hit_test_overlay(handle, x, y)
}

///|
/// Returns the last decoded overlay `FrameCommit` applied on `handle`, if any.
pub fn DesktopApp::last_overlay_frame(
  self : DesktopApp,
  handle : @wire.WindowHandle,
) -> @wire.DecodedFrameCommit? {
  self.host.last_overlay_frame_of(handle)
}

///|
/// Requests a runtime appearance switch on `handle` (`F-04`).
pub fn DesktopApp::request_set_appearance(
  self : DesktopApp,
  handle : @wire.WindowHandle,
  appearance : WindowAppearance,
) -> Result[Bool, WindowError] {
  self.host.request_set_appearance(handle, appearance)
}

///|
/// Returns `handle`'s current `WindowAppearance`.
pub fn DesktopApp::window_appearance(
  self : DesktopApp,
  handle : @wire.WindowHandle,
) -> Result[WindowAppearance, WindowError] {
  self.host.window_appearance(handle)
}

///|
/// Returns `handle`'s host OS effective dark-mode state.
pub fn DesktopApp::system_is_dark(
  self : DesktopApp,
  handle : @wire.WindowHandle,
) -> Result[Bool, WindowError] {
  self.host.system_is_dark(handle)
}

///|
/// Returns `handle`'s effective dark-mode state.
pub fn DesktopApp::effective_is_dark(
  self : DesktopApp,
  handle : @wire.WindowHandle,
) -> Result[Bool, WindowError] {
  self.host.effective_is_dark(handle)
}

///|
/// Injects a deterministic `HostEvent::SystemAppearanceChanged` wire event to `handle`.
pub fn DesktopApp::set_system_dark(
  self : DesktopApp,
  handle : @wire.WindowHandle,
  dark : Bool,
) -> Result[@wire.DecodedFrameCommit, WindowError] {
  self.host.set_system_dark(handle, dark)
}

///|
/// Dispatches a native menu bar command to `handle` and commits the resulting frame.
pub fn DesktopApp::send_menu_command(
  self : DesktopApp,
  handle : @wire.WindowHandle,
  command_id : @shell.MenuCommandId,
  source~ : @shell.MenuCommandSource = @shell.MenuCommandSource::Menu,
) -> Result[@wire.DecodedFrameCommit, WindowError] {
  self.host.send_event(
    handle,
    @wire.HostEvent::MenuCommand(
      command_id=command_id.raw(),
      source=source.to_tag(),
    ),
  )
}

///|
/// Dispatches an accessibility action to `node_id` on `handle` and commits the
/// resulting frame.
pub fn DesktopApp::send_a11y_action(
  self : DesktopApp,
  handle : @wire.WindowHandle,
  node_id : @a11y.A11yNodeId,
  action : @a11y.A11yAction,
) -> Result[@wire.DecodedFrameCommit, WindowError] {
  let text = match action {
    SetValue(s) => s
    _ => ""
  }
  self.host.send_event(
    handle,
    @wire.HostEvent::A11yAction(
      node_id=node_id.raw(),
      action=action.kind().to_tag(),
      text~,
    ),
  )
}

///|
/// Closes `handle` with strict no-next-frame teardown and drains all host-side
/// shaped-text references.
pub fn DesktopApp::close_window(
  self : DesktopApp,
  handle : @wire.WindowHandle,
) -> Result[@wire.DecodedFrameCommit, WindowError] {
  self.host.close_window(handle)
}

///|
/// Returns the number of currently open windows on this application runtime.
pub fn DesktopApp::active_window_count(self : DesktopApp) -> Int32 {
  self.host.runtime().active_window_count()
}

///|
/// Returns `true` iff zero windows are open and the shared `@delta.Runtime`
/// reports `is_clean()`.
pub fn DesktopApp::is_runtime_clean(self : DesktopApp) -> Bool {
  self.host.runtime().is_runtime_clean()
}

///|
/// Returns per-window coordinator diagnostics (works for both live windows and
/// the most recently destroyed handle on that slot).
pub fn DesktopApp::window_diagnostics(
  self : DesktopApp,
  handle : @wire.WindowHandle,
) -> Result[SessionDiagnostics, WindowError] {
  self.host.runtime().query_diagnostics(handle)
}

///|
/// Queries non-reentrant interaction state (focus, IME, cursor, capture, trap depth).
pub fn DesktopApp::query_interaction_state(
  self : DesktopApp,
  handle : @wire.WindowHandle,
) -> Result[InteractionState, WindowError] {
  self.host.runtime().query_interaction_state(handle)
}

///|
/// Queries non-reentrant drag-and-drop feedback for `handle`.
pub fn DesktopApp::query_drag_feedback(
  self : DesktopApp,
  handle : @wire.WindowHandle,
) -> Result[@shell.DragFeedback, WindowError] {
  self.host.runtime().query_drag_feedback(handle)
}

///|
/// Returns all live text strings drawn by `DrawTextRun` ops in `handle`'s last frame.
pub fn DesktopApp::last_drawn_texts(
  self : DesktopApp,
  handle : @wire.WindowHandle,
) -> Array[String] {
  self.host.last_drawn_texts_of(handle)
}

///|
/// Returns the last confirmed `DecodedFrameCommit` for `handle`.
pub fn DesktopApp::last_frame(
  self : DesktopApp,
  handle : @wire.WindowHandle,
) -> @wire.DecodedFrameCommit? {
  self.host.last_frame_of(handle)
}

///|
/// Returns the last frame's incremental performance metrics for `handle`.
pub fn DesktopApp::last_stats(
  self : DesktopApp,
  handle : @wire.WindowHandle,
) -> Result[FrameStats, WindowError] {
  self.host.runtime().query_last_stats(handle)
}

///|
/// Exposes the underlying `AppSession` for a live `handle`.
pub fn DesktopApp::window_session(
  self : DesktopApp,
  handle : @wire.WindowHandle,
) -> Result[AppSession, WindowError] {
  self.host.runtime().window_session(handle)
}

///|
/// Exposes the underlying `MultiWindowVirtualHost`.
pub fn DesktopApp::host(self : DesktopApp) -> MultiWindowVirtualHost {
  self.host
}

///|
/// Exposes the underlying single-UI-thread `DesktopRuntime`.
pub fn DesktopApp::runtime(self : DesktopApp) -> DesktopRuntime {
  self.host.runtime()
}

///|
/// Registers a straight non-premultiplied RGBA8 pixel buffer on `handle`.
pub fn DesktopApp::register_image_rgba8(
  self : DesktopApp,
  handle : @wire.WindowHandle,
  width~ : Int32,
  height~ : Int32,
  bytes : Bytes,
  stride~ : Int32 = 0,
  id? : @locus.ImageId,
) -> Result[@locus.ImageId, WindowError] {
  self.host.register_image_rgba8(handle, width~, height~, bytes, stride~, id?)
}

///|
/// Registers PNG or JPEG encoded bytes on `handle`.
pub fn DesktopApp::register_image_encoded(
  self : DesktopApp,
  handle : @wire.WindowHandle,
  bytes : Bytes,
  id? : @locus.ImageId,
) -> Result[@locus.ImageId, WindowError] {
  self.host.register_image_encoded(handle, bytes, id?)
}

///|
/// Registers a local image file path on `handle`.
pub fn DesktopApp::register_image_file(
  self : DesktopApp,
  handle : @wire.WindowHandle,
  path : String,
  id? : @locus.ImageId,
) -> Result[@locus.ImageId, WindowError] {
  self.host.register_image_file(handle, path, id?)
}

///|
/// Updates an already registered image `id` on `handle` with RGBA8 pixel data.
pub fn DesktopApp::update_image_rgba8(
  self : DesktopApp,
  handle : @wire.WindowHandle,
  id : @locus.ImageId,
  width~ : Int32,
  height~ : Int32,
  bytes : Bytes,
  stride~ : Int32 = 0,
) -> Result[Unit, WindowError] {
  self.host.update_image_rgba8(handle, id, width~, height~, bytes, stride~)
}

///|
/// Updates an already registered image `id` on `handle` with PNG/JPEG encoded bytes.
pub fn DesktopApp::update_image_encoded(
  self : DesktopApp,
  handle : @wire.WindowHandle,
  id : @locus.ImageId,
  bytes : Bytes,
) -> Result[Unit, WindowError] {
  self.host.update_image_encoded(handle, id, bytes)
}

///|
/// Updates an already registered image `id` on `handle` with a local file path.
pub fn DesktopApp::update_image_file(
  self : DesktopApp,
  handle : @wire.WindowHandle,
  id : @locus.ImageId,
  path : String,
) -> Result[Unit, WindowError] {
  self.host.update_image_file(handle, id, path)
}

///|
/// Explicitly releases a previously registered image `id` on `handle`.
pub fn DesktopApp::release_image(
  self : DesktopApp,
  handle : @wire.WindowHandle,
  id : @locus.ImageId,
) -> Result[Bool, WindowError] {
  self.host.release_image(handle, id)
}

///|
/// Returns `true` iff `id` is currently registered on `handle`.
pub fn DesktopApp::has_image(
  self : DesktopApp,
  handle : @wire.WindowHandle,
  id : @locus.ImageId,
) -> Result[Bool, WindowError] {
  self.host.has_image(handle, id)
}

///|
/// Returns the number of live images currently registered on `handle`.
pub fn DesktopApp::image_count(
  self : DesktopApp,
  handle : @wire.WindowHandle,
) -> Result[Int32, WindowError] {
  self.host.image_count(handle)
}

///|
/// Creates a derived `ViewCtx` targeting custom layout/scene/a11y containers
/// (useful when mounting declarative subtrees inside `SplitPane` panes,
/// `ScrollView` content, or `VirtualList`/`VirtualTable`/`VirtualTree` rows).
pub fn ViewCtx::child_ctx(
  self : ViewCtx,
  layout_parent~ : @layout.LayoutNodeId,
  scene_parent~ : @locus.SceneNodeId,
  a11y_parent? : @a11y.A11yNodeId,
  scope? : @delta.OwnerScope,
) -> ViewCtx {
  let core = self.core
  let resolved_scope = match scope {
    Some(s) => s
    None => self.owner
  }
  let effective_a11y_parent = self.parent_a11y()
  if !resolved_scope.is_alive() {
    let next_a11y_parent = match a11y_parent {
      Some(a) => a
      None => effective_a11y_parent
    }
    return {
      core,
      owner: resolved_scope,
      parent_layout: layout_parent,
      parent_scene: scene_parent,
      parent_a11y: next_a11y_parent,
      parent_focus: @focus.FocusId::none(),
      layout_slot: TreeSlotNode::new_dead(core),
      scene_slot: TreeSlotNode::new_dead(core),
      a11y_slot: TreeSlotNode::new_dead(core),
      delegated_scroll_parent: self.delegated_scroll_parent,
    }
  }
  let next_layout_slot = if layout_parent == self.parent_layout {
    self.layout_slot.append_group(core)
  } else {
    core.layout_slot_root_for(layout_parent).append_group(core)
  }
  let next_scene_slot = if scene_parent == self.parent_scene {
    self.scene_slot.append_group(core)
  } else {
    core.scene_slot_root_for(scene_parent).append_group(core)
  }
  let (next_a11y_parent, next_a11y_slot) = match a11y_parent {
    Some(a) if a != effective_a11y_parent =>
      (a, core.a11y_slot_root_for(a).append_group(core))
    _ => (effective_a11y_parent, self.a11y_slot.append_group(core))
  }
  let next_focus_parent = register_focus_group(
    core,
    self.parent_focus,
    resolved_scope,
  )
  if next_focus_parent.is_valid() && scene_parent.is_valid() {
    ignore(core.focus.set_scene_node(next_focus_parent, Some(scene_parent)))
  }
  resolved_scope.on_cleanup(() => {
    next_layout_slot.detach(core)
    next_scene_slot.detach(core)
    next_a11y_slot.detach(core)
  })
  {
    core,
    owner: resolved_scope,
    parent_layout: layout_parent,
    parent_scene: scene_parent,
    parent_a11y: next_a11y_parent,
    parent_focus: next_focus_parent,
    layout_slot: next_layout_slot,
    scene_slot: next_scene_slot,
    a11y_slot: next_a11y_slot,
    delegated_scroll_parent: self.delegated_scroll_parent,
  }
}

///|
/// Returns the currently focused live `@editor.TextEditorView`, if any (`D-02`).
pub fn ViewCtx::focused_text_editor(self : ViewCtx) -> @editor.TextEditorView? {
  self.core.focused_text_editor()
}

///|
/// Returns `true` when any live text editor currently holds keyboard focus (`D-02`).
pub fn ViewCtx::has_focused_text_editor(self : ViewCtx) -> Bool {
  self.core.has_focused_text_editor()
}

///|
/// Returns `true` when a live editable text editor currently holds keyboard
/// focus (`D-02`).
pub fn ViewCtx::has_focused_editable_text_editor(self : ViewCtx) -> Bool {
  self.core.has_focused_editable_text_editor()
}

///|
/// Returns `true` when the currently focused text editor has an active IME
/// pre-edit / marked text composition (`D-02`).
pub fn ViewCtx::has_active_ime_composition(self : ViewCtx) -> Bool {
  self.core.has_active_ime_composition()
}

///|
/// Registers a focusable node in the window's `FocusManager` FocusRing owned by
/// `scope` (defaulting to `self.scope()`).
pub fn ViewCtx::register_focus_node(
  self : ViewCtx,
  parent? : @focus.FocusId,
  focusable~ : Bool = true,
  enabled~ : Bool = true,
  visible~ : Bool = true,
  tab_index~ : Int32 = 0,
  key? : String,
  scene_node? : @locus.SceneNodeId,
  fallback? : @focus.FocusId,
  scope? : @delta.OwnerScope,
) -> @focus.FocusId {
  let resolved_scope = match scope {
    Some(s) => s
    None => self.owner
  }
  self.core.focus.register_node(
    parent?=resolve_focus_parent(parent, self.parent_focus),
    focusable~,
    enabled~,
    visible~,
    tab_index~,
    key?,
    scene_node?,
    fallback?,
    scope=resolved_scope,
  )
}

///|
/// Registers a scope-owned keyboard shortcut combo on the window's `FocusManager`.
pub fn ViewCtx::register_shortcut(
  self : ViewCtx,
  combo : @focus.ShortcutCombo,
  handler : (@focus.ShortcutContext) -> Unit,
  target~ : @focus.ShortcutScope = @focus.ShortcutScope::Global,
  phase~ : @focus.ShortcutPhase = @focus.ShortcutPhase::BeforeCapture,
  priority~ : Int32 = 0,
  ignore_during_ime~ : Bool = true,
  editor_filter~ : @focus.EditorShortcutFilter = @focus.EditorShortcutFilter::AllowAll,
  scope? : @delta.OwnerScope,
) -> @focus.ShortcutId {
  let resolved_scope = match scope {
    Some(s) => s
    None => self.owner
  }
  self.core.focus.register_shortcut(
    combo,
    handler,
    target~,
    phase~,
    priority~,
    ignore_during_ime~,
    editor_filter~,
    scope=resolved_scope,
  )
}

///|
/// Registers a scope-owned application command shortcut on the window's
/// `FocusManager` with `ignore_during_ime=true` and
/// `editor_filter=AllowPrimaryCommandOnly` (`D-02`).
pub fn ViewCtx::register_command_shortcut(
  self : ViewCtx,
  combo : @focus.ShortcutCombo,
  handler : (@focus.ShortcutContext) -> Unit,
  target~ : @focus.ShortcutScope = @focus.ShortcutScope::Global,
  phase~ : @focus.ShortcutPhase = @focus.ShortcutPhase::BeforeCapture,
  priority~ : Int32 = 0,
  ignore_during_ime~ : Bool = true,
  scope? : @delta.OwnerScope,
) -> @focus.ShortcutId {
  self.register_shortcut(
    combo,
    handler,
    target~,
    phase~,
    priority~,
    ignore_during_ime~,
    editor_filter=@focus.EditorShortcutFilter::AllowPrimaryCommandOnly,
    scope?,
  )
}

///|
/// Pushes a scope-owned modal/menu `FocusTrap` onto the window's `FocusManager`.
pub fn ViewCtx::push_focus_trap(
  self : ViewCtx,
  root : @focus.FocusId,
  initial_focus? : @focus.FocusId,
  restore_on_pop~ : Bool = true,
  block_global_shortcuts~ : Bool = true,
  scope? : @delta.OwnerScope,
) -> @focus.TrapId {
  let resolved_scope = match scope {
    Some(s) => s
    None => self.owner
  }
  self.core.focus.push_trap(
    root,
    initial_focus?,
    restore_on_pop~,
    block_global_shortcuts~,
    scope=resolved_scope,
  )
}

///|
/// Declaratively populates the window's native `@shell.MenuBar` inside `scope`
/// (defaulting to `self.scope()`). Existing menu items are cleared before
/// running `build`, and the menu bar is automatically cleared when `scope` disposes.
pub fn ViewCtx::set_menu_bar(
  self : ViewCtx,
  build : (@shell.MenuBar, @delta.OwnerScope) -> Unit,
  scope? : @delta.OwnerScope,
) -> Unit {
  let resolved_scope = match scope {
    Some(s) => s
    None => self.owner
  }
  if !resolved_scope.is_alive() {
    return
  }
  let core = self.core
  core.menu_bar_owner_gen = core.menu_bar_owner_gen + 1
  let owner_gen = core.menu_bar_owner_gen
  let mb = core.menu_bar
  mb.clear()
  resolved_scope.with_scope(() => build(mb, resolved_scope))
  resolved_scope.on_cleanup(() => {
    if core.menu_bar_owner_gen == owner_gen {
      mb.clear()
    }
  })
}

///|
/// Top-level helper returning the window's declarative `@shell.MenuBar`.
pub fn menu_bar(ctx : ViewCtx) -> @shell.MenuBar {
  ctx.menu_bar()
}

///|
/// Mounts a draggable `@widgets.SplitPane` under `ctx` with optional Run-Once
/// builders for `pane_a` and `pane_b`.
///
/// When `max_second` is provided (`Some(_)`), it overrides `config.max_second`
/// using the same sanitization rules as `SplitPaneConfig::new`.
pub fn split_pane(
  ctx : ViewCtx,
  config~ : @widgets.SplitPaneConfig,
  max_second~ : Double? = None,
  on_change~ : ((@widgets.SplitPaneGeometry) -> Unit)? = None,
  container_size? : () -> (Double, Double),
  pane_a? : (ViewCtx) -> Unit,
  pane_b? : (ViewCtx) -> Unit,
) -> Result[@widgets.SplitPane, @widgets.WidgetError] {
  let effective_config = match max_second {
    Some(_) =>
      @widgets.SplitPaneConfig::new(
        direction=config.direction,
        width=config.width,
        height=config.height,
        initial_size=config.initial_size,
        default_size=Some(config.default_size),
        min_first=config.min_first,
        max_first=config.max_first,
        min_second=config.min_second,
        max_second~,
        divider_size=config.divider_size,
        collapse_threshold=config.collapse_threshold,
        clip_panes=config.clip_panes,
        divider_color=config.divider_color,
        sized_pane=config.sized_pane,
        second_visible=config.second_visible,
      )
    None => config
  }
  let split = match
    @widgets.SplitPane::try_new(
      ctx.core.rt,
      ctx.core.layout,
      ctx.core.scene,
      ctx.core.router,
      owner=ctx.owner,
      config=effective_config,
      parent_layout=ctx.parent_layout,
      parent_scene=ctx.parent_scene,
      cursors=ctx.core.cursors,
      on_change~,
    ) {
    Ok(sp) => sp
    Err(e) => return Err(e)
  }
  ctx.attach_existing_layout_and_scene(
    split.root_layout(),
    split.root_scene(),
    split.scope(),
  )
  match container_size {
    Some(get_size) =>
      split.bind_container_size(get_size, scheduler=ctx.scheduler())
    None => ()
  }
  let core_ref = ctx.core
  let pa_l = split.pane_a_layout()
  let pa_s = split.pane_a_scene()
  let pb_l = split.pane_b_layout()
  let pb_s = split.pane_b_scene()
  split
  .scope()
  .on_cleanup(() => {
    core_ref.release_layout_slot_root(pa_l)
    core_ref.release_scene_slot_root(pa_s)
    core_ref.release_layout_slot_root(pb_l)
    core_ref.release_scene_slot_root(pb_s)
  })
  let mut pane_a_focus : @focus.FocusId? = None
  let mut pane_b_focus : @focus.FocusId? = None
  match pane_a {
    Some(build_a) => {
      let a_ctx = ctx
        .child_ctx(
          layout_parent=split.pane_a_layout(),
          scene_parent=split.pane_a_scene(),
          scope=split.scope(),
        )
        .with_delegated_scroll_parent(false)
      let fg = a_ctx.parent_focus
      if fg.is_valid() {
        ignore(core_ref.focus.set_scene_node(fg, Some(pa_s)))
        ignore(core_ref.focus.set_visible(fg, split.is_pane_a_visible()))
        pane_a_focus = Some(fg)
      }
      split.scope().with_scope(() => build_a(a_ctx))
    }
    None => ()
  }
  match pane_b {
    Some(build_b) => {
      let b_ctx = ctx
        .child_ctx(
          layout_parent=split.pane_b_layout(),
          scene_parent=split.pane_b_scene(),
          scope=split.scope(),
        )
        .with_delegated_scroll_parent(false)
      let fg = b_ctx.parent_focus
      if fg.is_valid() {
        ignore(core_ref.focus.set_scene_node(fg, Some(pb_s)))
        ignore(core_ref.focus.set_visible(fg, split.is_pane_b_visible()))
        pane_b_focus = Some(fg)
      }
      split.scope().with_scope(() => build_b(b_ctx))
    }
    None => ()
  }
  let pa_fg = pane_a_focus
  let pb_fg = pane_b_focus
  split.set_on_pane_visibility_change(
    Some((a_vis, b_vis) => {
      match pa_fg {
        Some(fg) => ignore(core_ref.focus.set_visible(fg, a_vis))
        None => ()
      }
      match pb_fg {
        Some(fg) => ignore(core_ref.focus.set_visible(fg, b_vis))
        None => ()
      }
      core_ref.focus.reconcile_focus()
    }),
  )
  Ok(split)
}

///|
/// Mounts a smooth-scrolling `@widgets.ScrollView` under `ctx` with an optional
/// Run-Once `content` builder.
pub fn scroll_view(
  ctx : ViewCtx,
  config~ : @widgets.ScrollViewConfig,
  on_scroll~ : ((Double, Double) -> Unit)? = None,
  on_cursor_change~ : ((@wire.CursorKind) -> Unit)? = None,
  viewport_size? : () -> (Double, Double),
  content? : (ViewCtx) -> Unit,
) -> Result[@widgets.ScrollView, @widgets.WidgetError] {
  let sv = match
    @widgets.ScrollView::try_new(
      ctx.core.rt,
      ctx.core.layout,
      ctx.core.scene,
      ctx.core.router,
      owner=ctx.owner,
      config~,
      parent_layout=ctx.parent_layout,
      parent_scene=ctx.parent_scene,
      cursors=ctx.core.cursors,
      on_scroll~,
      on_cursor_change~,
    ) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  ctx.attach_existing_layout_and_scene(
    sv.root_layout(),
    sv.root_scene(),
    sv.scope(),
  )
  let core_ref = ctx.core
  let sv_cl = sv.content_layout()
  let sv_cs = sv.content_scene()
  sv
  .scope()
  .on_cleanup(() => {
    core_ref.release_layout_slot_root(sv_cl)
    core_ref.release_scene_slot_root(sv_cs)
  })
  ctx.register_scroll_view(sv, scope=sv.scope())
  match viewport_size {
    Some(get_size) =>
      sv.bind_viewport_size(get_size, scheduler=ctx.scheduler())
    None => ()
  }
  match content {
    Some(build_content) => {
      let content_ctx = ctx
        .child_ctx(
          layout_parent=sv.content_layout(),
          scene_parent=sv.content_scene(),
          scope=sv.scope(),
        )
        .with_delegated_scroll_parent(config.delegate_scroll_offset)
      sv.scope().with_scope(() => build_content(content_ctx))
    }
    None => ()
  }
  Ok(sv)
}

///|
/// Handle returned by `text_editor(...)` grouping the mounted `TextEditorView`,
/// its `FocusManager` node ID, and its semantic `A11yNodeId`, along with
/// orthogonal `..` cascade builders for reactive binding and user interaction
/// callbacks (`bind_value`, `on_change`, `on_input`, `on_submit`, `on_focus`,
/// `on_key`).
pub struct MountedTextEditor {
  view : @editor.TextEditorView
  focus_id : @focus.FocusId
  a11y_id : @a11y.A11yNodeId
  priv core : AppCore
  priv owner : @delta.OwnerScope
  priv editor_id : Int32
}

///|
/// Binds this editor's external text source reactively via `@delta.autorun`.
///
/// Invokes `view.apply_external_text(getter(), view.state().edit_version())`
/// inside the editor's `OwnerScope`, preserving active IME compositions,
/// caret/selection, and Undo history when the value is unchanged, and never
/// triggering `on_change` or `on_input`. Calling `bind_value` again replaces
/// the previous binding effect. Safe no-op on a dead scope or disposed session.
pub fn MountedTextEditor::bind_value(
  self : MountedTextEditor,
  getter : () -> String,
) -> Unit {
  if !self.owner.is_alive() || !self.view.is_alive() || self.core.disposed {
    return
  }
  match self.core.find_editor(self.editor_id) {
    Some(ed) => {
      match ed.bind_value_effect.val {
        Some(prev) => {
          prev.dispose()
          ed.bind_value_effect.val = None
        }
        None => ()
      }
      ignore(ed.bind_value_getter.set(getter))
      ed.last_ime_on_input_echo.val = None
      let view = self.view
      let echo_ref = ed.last_ime_on_input_echo
      let eff = self.owner.with_scope(() => {
        @delta.autorun_with_options(
          self.core.rt,
          scheduler=self.core.scheduler,
          _ctx => {
            if view.is_alive() {
              let next_text = getter()
              if view.is_alive() {
                let st = view.state()
                let is_echo = match echo_ref.val {
                  Some(echo) =>
                    st.has_marked_text() &&
                    echo.edit_version == st.edit_version() &&
                    (echo.primary == next_text || echo.derived == Some(next_text))
                  None => false
                }
                echo_ref.val = None
                if !is_echo {
                  ignore(view.apply_external_text(next_text, st.edit_version()))
                }
              }
            }
          },
        )
      })
      ed.bind_value_effect.val = Some(eff)
    }
    None => ()
  }
}

///|
/// Re-evaluates the latest `bind_value` getter (untracked) and resets this
/// editor's display text to the model's canonical value without firing
/// `on_change` or `on_input`.
///
/// Returns `true` when the editor is live, has an active `bind_value` binding,
/// and is not in an active IME composition (`!has_marked_text()`); otherwise
/// returns `false` without mutating or disrupting active IME preedit state.
pub fn MountedTextEditor::resync_bound_value(self : MountedTextEditor) -> Bool {
  if !self.owner.is_alive() ||
    !self.view.is_alive() ||
    self.core.disposed ||
    self.view.state().has_marked_text() {
    return false
  }
  match self.core.find_editor(self.editor_id) {
    Some(ed) =>
      match ed.bind_value_getter.get() {
        Some(getter) => {
          let next_text = self.core.rt.untrack(getter)
          if !self.owner.is_alive() ||
            !self.view.is_alive() ||
            self.core.disposed ||
            self.view.state().has_marked_text() {
            return false
          }
          ed.last_ime_on_input_echo.val = None
          ignore(
            self.view.apply_external_text(
              next_text,
              self.view.state().edit_version(),
            ),
          )
          true
        }
        None => false
      }
    None => false
  }
}

///|
/// Idempotently disposes this mounted text editor and its dedicated child
/// `@delta.OwnerScope`, tearing down the underlying `TextEditorView`,
/// `TreeSlotNode` leaves, focus registration, accessibility node, reactive
/// bindings, and callbacks without disturbing surviving sibling slots.
pub fn MountedTextEditor::dispose(self : MountedTextEditor) -> Unit {
  if self.owner.is_alive() {
    self.owner.dispose()
  }
  if self.view.is_alive() {
    self.view.dispose()
  }
}

///|
/// Updates this editor's secure (password-mask) mode synchronously. Safe no-op
/// on a dead scope, disposed view, or disposed session.
pub fn MountedTextEditor::secure(
  self : MountedTextEditor,
  secure : Bool,
) -> Unit {
  if !self.owner.is_alive() || !self.view.is_alive() || self.core.disposed {
    return
  }
  ignore(self.view.set_secure(secure))
}

///|
/// Reactively binds this editor's secure (password-mask) mode via
/// `@delta.autorun_with_options` on the session scheduler. Calling
/// `bind_secure` again disposes the previous binding effect. Safe no-op on a
/// dead scope, disposed view, or disposed session.
pub fn MountedTextEditor::bind_secure(
  self : MountedTextEditor,
  getter : () -> Bool,
) -> Unit {
  if !self.owner.is_alive() || !self.view.is_alive() || self.core.disposed {
    return
  }
  match self.core.find_editor(self.editor_id) {
    Some(ed) => {
      match ed.bind_secure_effect.val {
        Some(prev) => {
          prev.dispose()
          ed.bind_secure_effect.val = None
        }
        None => ()
      }
      let view = self.view
      let eff = self.owner.with_scope(() => {
        @delta.autorun_with_options(
          self.core.rt,
          scheduler=self.core.scheduler,
          _ctx => {
            if view.is_alive() {
              ignore(view.set_secure(getter()))
            }
          },
        )
      })
      ed.bind_secure_effect.val = Some(eff)
    }
    None => ()
  }
}

///|
/// Reactively binds this editor's `EditorViewStyle` via
/// `@delta.autorun_with_options` on the session scheduler. Color-only theme
/// transitions preserve text, scroll offset, caret, selection, Undo/Redo
/// history, and active IME composition without dirtying layout. Calling
/// `bind_style` again disposes the previous binding effect. Safe no-op on a
/// dead scope, disposed view, or disposed session.
pub fn MountedTextEditor::bind_style(
  self : MountedTextEditor,
  getter : () -> @editor.EditorViewStyle,
) -> Unit {
  if !self.owner.is_alive() || !self.view.is_alive() || self.core.disposed {
    return
  }
  match self.core.find_editor(self.editor_id) {
    Some(ed) => {
      match ed.bind_style_effect.val {
        Some(prev) => {
          prev.dispose()
          ed.bind_style_effect.val = None
        }
        None => ()
      }
      let view = self.view
      let eff = self.owner.with_scope(() => {
        @delta.autorun_with_options(
          self.core.rt,
          scheduler=self.core.scheduler,
          _ctx => {
            if view.is_alive() {
              view.set_style(getter())
            }
          },
        )
      })
      ed.bind_style_effect.val = Some(eff)
    }
    None => ()
  }
}

///|
/// Registers a callback invoked whenever user/host interaction changes the
/// editor's `committed_text` (keyboard editing, IME commit/unmark, blur
/// composition commit, pointer-down composition commit, clipboard paste, or
/// accessibility `SetValue`). Never fires on programmatic `set_text`,
/// `apply_external_text`, `bind_value`, or deferred external sync overwrite.
pub fn MountedTextEditor::on_change(
  self : MountedTextEditor,
  handler : (String) -> Unit,
) -> Unit {
  if !self.owner.is_alive() || !self.view.is_alive() || self.core.disposed {
    return
  }
  match self.core.find_editor(self.editor_id) {
    Some(ed) => ignore(ed.on_change.set(handler))
    None => ()
  }
}

///|
/// Registers a callback invoked whenever user/host interaction changes the
/// editor's `display_text` (including intermediate IME composition updates).
/// Never fires on programmatic `set_text`, `apply_external_text`, `bind_value`,
/// or deferred external sync overwrite.
pub fn MountedTextEditor::on_input(
  self : MountedTextEditor,
  handler : (String) -> Unit,
) -> Unit {
  if !self.owner.is_alive() || !self.view.is_alive() || self.core.disposed {
    return
  }
  match self.core.find_editor(self.editor_id) {
    Some(ed) => ignore(ed.on_input.set(handler))
    None => ()
  }
}

///|
/// Registers a callback invoked when a single-line editor receives an
/// unmodified `Enter` key press (`KeyEventKind::Down`) while no IME composition
/// is active. When registered, consumes the `Enter` event and stops propagation.
pub fn MountedTextEditor::on_submit(
  self : MountedTextEditor,
  handler : () -> Unit,
) -> Unit {
  if !self.owner.is_alive() || !self.view.is_alive() || self.core.disposed {
    return
  }
  match self.core.find_editor(self.editor_id) {
    Some(ed) => ignore(ed.on_submit.set(handler))
    None => ()
  }
}

///|
/// Registers a focus-state listener receiving `true` on focus and `false` on
/// blur, owned by this editor's `OwnerScope`.
pub fn MountedTextEditor::on_focus(
  self : MountedTextEditor,
  handler : (Bool) -> Unit,
) -> Unit {
  if !self.owner.is_alive() ||
    !self.view.is_alive() ||
    !self.focus_id.is_valid() ||
    self.core.disposed {
    return
  }
  ignore(
    self.core.focus.on_node_focus(
      self.focus_id,
      kind => handler(kind == @focus.FocusChangeKind::Focus),
      scope=self.owner,
    ),
  )
}

///|
/// Registers a user keyboard listener on this editor's `FocusId` (running in
/// Phase 2b before the editor's Phase 2c default key handler, or Phase 2a when
/// `capture=true`), owned by this editor's `OwnerScope`.
pub fn MountedTextEditor::on_key(
  self : MountedTextEditor,
  handler : (@focus.KeyEventContext) -> Unit,
  kind? : @focus.KeyEventKind,
  capture? : Bool = false,
) -> Unit {
  if !self.owner.is_alive() ||
    !self.view.is_alive() ||
    !self.focus_id.is_valid() ||
    self.core.disposed {
    return
  }
  ignore(
    self.core.focus.on_key(
      self.focus_id,
      handler,
      kind?,
      capture~,
      scope=self.owner,
    ),
  )
}

///|
/// Terminates a `text_editor(...)` chain as `Unit` without `ignore(...)` warnings.
pub fn MountedTextEditor::mount(self : MountedTextEditor) -> Unit {
  ignore(self)
}

///|
/// Explicitly returns this `MountedTextEditor` handle.
pub fn MountedTextEditor::handle(self : MountedTextEditor) -> MountedTextEditor {
  self
}

///|
/// Mounts a self-drawn `@editor.TextEditorView` under `ctx`, automatically
/// wiring `FocusManager` registration, `IBeam` cursor & IME/keyboard/clipboard
/// routing via `ViewCtx::register_editor`, and an accessibility `TextField` node
/// with `Focus` and `SetValue` actions.
pub fn text_editor(
  ctx : ViewCtx,
  initial_text~ : String = "",
  config~ : @editor.EditorConfig = @editor.EditorConfig::default(),
  style~ : @editor.EditorViewStyle = @editor.EditorViewStyle::default(),
  focus_key? : String,
  focus_parent? : @focus.FocusId,
  tab_index~ : Int32 = 0,
  focused~ : Bool = false,
  a11y_name~ : String = "Text Editor",
  a11y_role~ : @a11y.A11yRole = @a11y.A11yRole::TextField,
  a11y_id~ : String = "",
) -> MountedTextEditor {
  let state = @editor.TextEditorState::new(initial_text~, config~)
  let ed_scope = match ctx.core.rt.try_create_child_scope(owner=ctx.owner) {
    Some(s) => s
    None => {
      let view = @editor.TextEditorView::new(
        ctx.core.rt,
        ctx.core.layout,
        ctx.core.scene,
        ctx.core.router,
        ctx.core.text_query,
        state~,
        style~,
        scope=ctx.owner,
      )
      return {
        view,
        focus_id: @focus.FocusId::none(),
        a11y_id: @a11y.A11yNodeId::none(),
        core: ctx.core,
        owner: ctx.owner,
        editor_id: 0,
      }
    }
  }
  let focus_id = ctx.register_focus_node(
    parent?=focus_parent,
    focusable=true,
    enabled=true,
    visible=true,
    tab_index~,
    key?=focus_key,
    scope=ed_scope,
  )
  let view = @editor.TextEditorView::new(
    ctx.core.rt,
    ctx.core.layout,
    ctx.core.scene,
    ctx.core.router,
    ctx.core.text_query,
    state~,
    style~,
    layout_parent=ctx.parent_layout,
    scene_parent=ctx.parent_scene,
    focus_manager=ctx.core.focus,
    focus_node=focus_id,
    focused~,
    scope=ed_scope,
    dispose_owner_scope=true,
  )
  ctx.attach_existing_layout_and_scene(
    view.layout_box(),
    view.scene_root(),
    ed_scope,
  )
  ignore(ctx.core.focus.set_scene_node(focus_id, Some(view.scene_root())))
  if focused {
    ignore(ctx.core.focus.focus(focus_id))
  }
  let editor_id = ctx.register_editor_with_id(focus_id, view, scope=ed_scope)
  let core = ctx.core
  let a11y_action_mask = if view.is_read_only() {
    @a11y.A11Y_ACTION_MASK_FOCUS
  } else {
    @a11y.A11Y_ACTION_MASK_FOCUS | @a11y.A11Y_ACTION_MASK_SET_VALUE
  }
  let a11y_id = ctx.register_a11y(
    @a11y.A11yNodeOptions::new(
      a11y_role,
      name=a11y_name,
      value=view.rendered_display_text(),
      action_mask=a11y_action_mask,
      selection_start=view.state().selected_range().start,
      selection_end=view.state().selected_range().end,
      scene_node=view.scene_root(),
      focus_node=focus_id,
      identifier=a11y_id,
      secure=view.is_secure(),
    ),
    on_action=act => {
      match act {
        Focus => core.focus.focus(focus_id)
        SetValue(next_text) =>
          if view.is_alive() && !view.is_read_only() {
            core.with_editor_user_edit(
              editor_id,
              check_deferred_sync=false,
              () => view.set_text(next_text),
            )
            true
          } else {
            false
          }
        _ => false
      }
    },
    scope=ed_scope,
  )
  if a11y_id.is_valid() {
    core.set_editor_a11y_node(focus_id, a11y_id)
    core.register_pre_a11y_hook(ed_scope, () => {
      if view.is_alive() && core.a11y.is_alive(a11y_id) {
        let sel = view.state().selected_range()
        ignore(core.a11y.set_value(a11y_id, view.rendered_display_text()))
        ignore(core.a11y.set_secure(a11y_id, view.is_secure()))
        ignore(core.a11y.set_selection(a11y_id, sel.start, sel.end))
      }
    })
  }
  { view, focus_id, a11y_id, core, owner: ed_scope, editor_id, }
}

///|
/// Mounts a windowed variable-height `@virtual.VirtualList` attached to `ctx`.
///
/// By default (`wheel_scroll` omitted), default wheel scrolling is enabled
/// unless mounted inside a `@widgets.ScrollView` configured with
/// `delegate_scroll_offset=true` (preventing double-scroll conflicts).
pub fn[T, K : Hash + Eq] virtual_list(
  ctx : ViewCtx,
  items : @delta.RxList[T],
  config~ : @virtual.VirtualListConfig,
  key_of~ : (T) -> K,
  render_row~ : (@virtual.VirtualRowCtx[T, K]) -> Unit,
  estimate_height~ : ((T) -> Double)? = None,
  wheel_scroll? : Bool,
  viewport_size? : () -> (Double, Double),
  on_error~ : ((@virtual.VirtualListError[K]) -> Unit)? = None,
) -> Result[@virtual.VirtualList[T, K], @virtual.VirtualListError[K]] {
  let enable_wheel = match wheel_scroll {
    Some(v) => v
    None => !ctx.delegated_scroll_parent
  }
  let router : @locus.PointerRouter? = if enable_wheel {
    Some(ctx.core.router)
  } else {
    None
  }
  match
    @virtual.VirtualList::try_new(
      ctx.core.rt,
      ctx.core.layout,
      ctx.core.scene,
      items,
      owner=ctx.owner,
      config~,
      key_of~,
      render_row~,
      estimate_height~,
      parent_layout=ctx.parent_layout,
      parent_scene=ctx.parent_scene,
      scheduler=ctx.core.scheduler,
      router?,
      on_error~,
    ) {
    Ok(list) => {
      ctx.attach_existing_layout_and_scene(
        list.viewport_layout(),
        list.viewport_scene(),
        list.scope(),
      )
      ctx.core.register_virtual_container(
        list.scope(),
        max_passes=list.max_height_convergence_passes(),
        passive_wheel_scene=if enable_wheel {
          Some(list.viewport_scene())
        } else {
          None
        },
        () => list.sync_measured_heights(),
        () => list.clear_pending_scroll_into_view(),
      )
      match viewport_size {
        Some(get_size) =>
          list.bind_viewport_size(get_size, scheduler=ctx.scheduler())
        None => ()
      }
      Ok(list)
    }
    Err(err) => Err(err)
  }
}

///|
/// Mounts a multi-column windowed `@virtual.VirtualTable` attached to `ctx`.
///
/// By default (`wheel_scroll` omitted), default wheel scrolling (including
/// synchronized horizontal header scrolling) is enabled unless mounted inside
/// a `@widgets.ScrollView` configured with `delegate_scroll_offset=true`.
pub fn[T, K : Hash + Eq] virtual_table(
  ctx : ViewCtx,
  items : @delta.RxList[T],
  columns~ : Array[@virtual.TableColumn],
  config~ : @virtual.VirtualTableConfig,
  key_of~ : (T) -> K,
  render_cell~ : (@virtual.TableCellCtx[T, K]) -> Unit,
  render_header_cell~ : ((@virtual.TableHeaderCellCtx) -> Unit)? = None,
  estimate_height~ : ((T) -> Double)? = None,
  wheel_scroll? : Bool,
  viewport_size? : () -> (Double, Double),
  on_error~ : ((@virtual.VirtualListError[K]) -> Unit)? = None,
) -> Result[@virtual.VirtualTable[T, K], @virtual.VirtualTableError[K]] {
  let enable_wheel = match wheel_scroll {
    Some(v) => v
    None => !ctx.delegated_scroll_parent
  }
  let router : @locus.PointerRouter? = if enable_wheel {
    Some(ctx.core.router)
  } else {
    None
  }
  match
    @virtual.VirtualTable::try_new(
      ctx.core.rt,
      ctx.core.layout,
      ctx.core.scene,
      items,
      columns~,
      owner=ctx.owner,
      config~,
      key_of~,
      render_cell~,
      render_header_cell~,
      estimate_height~,
      parent_layout=ctx.parent_layout,
      parent_scene=ctx.parent_scene,
      scheduler=ctx.core.scheduler,
      router?,
      on_error~,
    ) {
    Ok(table) => {
      ctx.attach_existing_layout_and_scene(
        table.root_layout(),
        table.root_scene(),
        table.scope(),
      )
      ctx.core.register_virtual_container(
        table.scope(),
        max_passes=table.max_height_convergence_passes(),
        passive_wheel_scene=if enable_wheel {
          Some(table.root_scene())
        } else {
          None
        },
        () => table.sync_measured_heights(),
        () => table.clear_pending_scroll_into_view(),
      )
      match viewport_size {
        Some(get_size) =>
          table.bind_viewport_size(get_size, scheduler=ctx.scheduler())
        None => ()
      }
      Ok(table)
    }
    Err(err) => Err(err)
  }
}

///|
/// Mounts a collapsible hierarchical `@virtual.VirtualTree` attached to `ctx`.
///
/// By default (`wheel_scroll` omitted), default wheel scrolling is enabled
/// unless mounted inside a `@widgets.ScrollView` configured with
/// `delegate_scroll_offset=true`.
pub fn[T, K : Hash + Eq] virtual_tree(
  ctx : ViewCtx,
  roots~ : Array[@virtual.TreeNodeInput[T, K]] = [],
  config~ : @virtual.VirtualTreeConfig,
  render_row~ : (@virtual.TreeRowCtx[T, K]) -> Unit,
  estimate_height~ : ((T, Int32) -> Double)? = None,
  wheel_scroll? : Bool,
  viewport_size? : () -> (Double, Double),
  bind_roots? : () -> Array[@virtual.TreeNodeInput[T, K]],
  on_error~ : ((@virtual.VirtualTreeError[K]) -> Unit)? = None,
) -> Result[@virtual.VirtualTree[T, K], @virtual.VirtualTreeError[K]] {
  let enable_wheel = match wheel_scroll {
    Some(v) => v
    None => !ctx.delegated_scroll_parent
  }
  let router : @locus.PointerRouter? = if enable_wheel {
    Some(ctx.core.router)
  } else {
    None
  }
  match
    @virtual.VirtualTree::try_new(
      ctx.core.rt,
      ctx.core.layout,
      ctx.core.scene,
      roots~,
      owner=ctx.owner,
      config~,
      render_row~,
      estimate_height~,
      parent_layout=ctx.parent_layout,
      parent_scene=ctx.parent_scene,
      router?,
      on_error~,
    ) {
    Ok(tree) => {
      ctx.attach_existing_layout_and_scene(
        tree.viewport_layout(),
        tree.viewport_scene(),
        tree.scope(),
      )
      ctx.core.register_virtual_container(
        tree.scope(),
        max_passes=tree.max_height_convergence_passes(),
        passive_wheel_scene=if enable_wheel {
          Some(tree.viewport_scene())
        } else {
          None
        },
        () => tree.sync_measured_heights(),
        () => tree.clear_pending_scroll_into_view(),
      )
      match viewport_size {
        Some(get_size) =>
          tree.bind_viewport_size(get_size, scheduler=ctx.scheduler())
        None => ()
      }
      match bind_roots {
        Some(get_roots) =>
          tree.bind_roots(get_roots, scheduler=ctx.scheduler())
        None => ()
      }
      Ok(tree)
    }
    Err(err) => Err(err)
  }
}

///|
/// Handle returned by `drop_zone(...)` pairing its `BoxBuilder` container with
/// the registered `@shell.DropTargetId`.
pub struct MountedDropZone {
  container : BoxBuilder
  target_id : @shell.DropTargetId
}

///|
/// Terminates a `drop_zone(...)` chain as `Unit` without `ignore(...)` warnings.
pub fn MountedDropZone::mount(self : MountedDropZone) -> Unit {
  ignore(self)
}

///|
/// Explicitly returns this `MountedDropZone` handle.
pub fn MountedDropZone::handle(self : MountedDropZone) -> MountedDropZone {
  self
}

///|
/// Mounts a `BoxBuilder` container under `ctx` and registers its scene node as
/// a clip- and scroll-aware `@shell.DropRouter` drop zone owned by `ctx.scope()`.
pub fn drop_zone(
  ctx : ViewCtx,
  accepts_data_mask~ : Int32 = @wire.DRAG_DATA_TEXT | @wire.DRAG_DATA_FILES,
  default_effect~ : @shell.DropEffect = @shell.DropEffect::Copy,
  on_enter? : (@shell.DragEvent) -> Unit,
  on_over? : (@shell.DragEvent) -> @shell.DropEffect,
  on_leave? : (@shell.DragEvent) -> Unit,
  on_drop? : (@shell.DragEvent) -> @shell.DropEffect,
) -> MountedDropZone {
  let container = box(ctx)
  container.background(@locus.Color::transparent())
  let target_id = ctx.core.drop_router.register_target(
    container.scene_node(),
    accepts_data_mask~,
    default_effect~,
    on_enter?,
    on_over?,
    on_leave?,
    on_drop?,
    scope=ctx.owner,
  )
  { container, target_id, }
}

///|
/// Mounts a layout- and DPI-aware `@widgets.OverlayLayer` attached to `ctx`
/// (automatically synchronized with window viewport size and `ShapedTextId`
/// DPI invalidation) so `ContextMenu`, `Tooltip`, and floating popovers render
/// real `@layout` + `@locus` visible text.
pub fn overlay_layer(
  ctx : ViewCtx,
  base_z_index~ : Int32 = 10_000,
) -> Result[@widgets.OverlayLayer, @widgets.WidgetError] {
  let core = ctx.core
  let vw = core.viewport_w.peek()
  let vh = core.viewport_h.peek()
  let layer = match
    @widgets.OverlayLayer::try_new(
      core.rt,
      core.scene,
      core.router,
      owner=ctx.owner,
      viewport=@locus.Rect::new(0.0, 0.0, vw, vh),
      parent_scene=core.scene.root(),
      base_z_index~,
      cursors=core.cursors,
      layout=core.layout,
      parent_layout=ctx.parent_layout,
      on_track_text_node=(node, scope) => core.track_text_node(node, scope),
    ) {
    Ok(ol) => ol
    Err(e) => return Err(e)
  }
  match layer.root_layout() {
    Some(rl) =>
      ctx.attach_existing_layout_and_scene(
        rl,
        layer.root_scene(),
        layer.scope(),
      )
    None =>
      ctx.attach_existing_layout_and_scene(
        @layout.LayoutNodeId::invalid(),
        layer.root_scene(),
        layer.scope(),
      )
  }
  ctx.register_overlay_layer(layer, scope=layer.scope())
  ignore(
    layer
    .scope()
    .with_scope(() => {
      @delta.autorun_with_options(core.rt, scheduler=core.scheduler, _actx => {
        let w = core.viewport_w.get()
        let h = core.viewport_h.get()
        if !layer.is_disposed() {
          layer.set_viewport(@locus.Rect::new(0.0, 0.0, w, h))
        }
      })
    }),
  )
  Ok(layer)
}
