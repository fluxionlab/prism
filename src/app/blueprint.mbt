///|
fn[T] scrub_removed_array_tail(arr : Array[T]) -> Unit {
  if arr.is_empty() ||
    (arr.capacity() > 16 && arr.length() * 4 <= arr.capacity()) {
    arr.shrink_to_fit()
  } else {
    arr.release_unused(placeholder=arr[0])
  }
}

///|
priv struct HookEntry {
  id : Int32
  cb : @delta.ScopedAction
}

///|
priv struct ProbeHookEntry {
  id : Int32
  cb : @delta.ScopedCallback[Int32, Unit]
}

///|
priv struct WorkspaceHookEntry {
  id : Int32
  cb : @delta.ScopedCell[(Int32, Int32, Int32) -> Unit]
}

///|
priv struct CloseInterceptorEntry {
  id : Int32
  cb : @delta.ScopedCell[() -> Bool]
}

///|
priv struct ChildPopupDismissEntry {
  id : Int32
  cb : @delta.ScopedCallback[Int32, Unit]
}

///|
/// Deferred native window lifecycle request emitted by business logic on the UI
/// thread (`D-04`). In isomorphic memory hosts (`VirtualHost` / `DesktopRuntime`
/// without a native hook), requests are recorded in a drainable queue; in native
/// hosts (`spine_native`), requests are forwarded synchronously under
/// `in_host_callback` reentrancy protection to `prism_window_lifecycle_vtable_t`.
#derive(Eq, Debug)
pub(all) enum WindowLifecycleRequest {
  OpenWindow(
    app_kind~ : Int32,
    width~ : Double,
    height~ : Double,
    title~ : String,
    flags~ : Int32,
    spawn_token~ : UInt64,
  )
  OpenChildPopup(
    popup_id~ : Int32,
    x~ : Double,
    y~ : Double,
    width~ : Double,
    height~ : Double,
    flags~ : Int32,
  )
  UpdateChildPopupFrame(
    popup_id~ : Int32,
    x~ : Double,
    y~ : Double,
    width~ : Double,
    height~ : Double,
    visible~ : Bool,
  )
  SetWindowTitle(title~ : String)
  CloseWindow(force~ : Bool)
  SetWindowAppearance(appearance~ : WindowAppearance)
  RaiseWindow(target~ : @wire.WindowHandle)
  FocusNativeSlot(slot_id~ : Int32)
}

///|
/// Delegating `@layout.TextLayoutQuery` wrapper held by `AppCore` so
/// `TextEditorView::new` can bind during `root(ctx)` construction before a
/// host-specific query provider (such as `ShapedTextPool` or native CoreText /
/// DirectWrite bridge) is attached (`N-02`).
priv struct DelegatingTextLayoutQuery {
  mut inner : &@layout.TextLayoutQuery?
}

///|
fn DelegatingTextLayoutQuery::new() -> DelegatingTextLayoutQuery {
  { inner: None, }
}

///|
impl @layout.TextLayoutQuery for DelegatingTextLayoutQuery with fn caret_rect(
  self,
  id,
  utf16_offset,
) {
  match self.inner {
    Some(q) => q.caret_rect(id, utf16_offset)
    None => None
  }
}

///|
impl @layout.TextLayoutQuery for DelegatingTextLayoutQuery with fn selection_rects(
  self,
  id,
  start_utf16,
  end_utf16,
) {
  match self.inner {
    Some(q) => q.selection_rects(id, start_utf16, end_utf16)
    None => []
  }
}

///|
impl @layout.TextLayoutQuery for DelegatingTextLayoutQuery with fn hit_test_point(
  self,
  id,
  local_point,
) {
  match self.inner {
    Some(q) => q.hit_test_point(id, local_point)
    None => None
  }
}

///|
priv struct ImeOnInputEcho {
  edit_version : Int64
  primary : String
  mut derived : String?
  mut written_bound : String?
}

///|
priv struct RegisteredEditor {
  id : Int32
  focus_node : @focus.FocusId
  view : @editor.TextEditorView
  mut a11y_node : @a11y.A11yNodeId
  on_change : @delta.ScopedCallback[String, Unit]
  on_input : @delta.ScopedCallback[String, Unit]
  on_submit : @delta.ScopedAction
  bind_value_getter : @delta.ScopedCell[() -> String]
  bind_value_effect : Ref[@delta.EffectHandle?]
  bind_secure_effect : Ref[@delta.EffectHandle?]
  bind_style_effect : Ref[@delta.EffectHandle?]
  mut seen_view_committed_seq : Int64
  mut seen_view_display_seq : Int64
  last_ime_on_input_echo : Ref[ImeOnInputEcho?]
}

///|
priv struct RegisteredOverlayLayer {
  id : Int32
  layer : @widgets.OverlayLayer
}

///|
priv struct RegisteredScrollView {
  id : Int32
  scroll_view : @widgets.ScrollView
}

///|
priv struct RegisteredTooltip {
  id : Int32
  tooltip : @widgets.Tooltip
}

///|
priv struct RegisteredVirtualSync {
  id : Int32
  max_passes : Int32
  passive_wheel_scene : @locus.SceneNodeId?
  sync_fn : @delta.ScopedCell[() -> Int32]
  clear_target_fn : @delta.ScopedAction
}

///|
priv struct AppCore {
  rt : @delta.Runtime
  scheduler : @delta.QueueScheduler
  layout : @layout.LayoutEngine
  scene : @locus.SceneGraph
  router : @locus.PointerRouter
  focus : @focus.FocusManager
  a11y : @a11y.A11yTree
  menu_bar : @shell.MenuBar
  drop_router : @shell.DropRouter
  cursors : @widgets.CursorRegistry
  images : ImageRegistry
  native_slots : NativeSlotRegistry
  text_query : DelegatingTextLayoutQuery
  viewport_w : @delta.Atom[Double]
  viewport_h : @delta.Atom[Double]
  scale_factor : @delta.Atom[Double]
  system_dark : @delta.Atom[Bool]
  window_appearance : @delta.Atom[WindowAppearance]
  text_nodes : Map[@layout.LayoutNodeId, Unit]
  layout_slot_roots : Map[@layout.LayoutNodeId, TreeSlotNode[@layout.LayoutNodeId]]
  scene_slot_roots : Map[@locus.SceneNodeId, TreeSlotNode[@locus.SceneNodeId]]
  a11y_slot_roots : Map[@a11y.A11yNodeId, TreeSlotNode[@a11y.A11yNodeId]]
  editors : Array[RegisteredEditor]
  overlay_layers : Array[RegisteredOverlayLayer]
  scroll_views : Array[RegisteredScrollView]
  tooltips : Array[RegisteredTooltip]
  virtual_containers : Array[RegisteredVirtualSync]
  clipboard_write : Ref[((String) -> Bool)?]
  clipboard_read : Ref[(() -> String?)?]
  in_memory_clipboard : Ref[String]
  clear_hooks : Array[HookEntry]
  visual_hooks : Array[HookEntry]
  probe_hooks : Array[ProbeHookEntry]
  workspace_hooks : Array[WorkspaceHookEntry]
  pre_a11y_hooks : Array[HookEntry]
  post_layout_hooks : Array[HookEntry]
  close_interceptors : Array[CloseInterceptorEntry]
  child_popup_dismiss_handlers : Array[ChildPopupDismissEntry]
  user_timers : Array[UserTimerEntry]
  user_timer_scopes : Map[@delta.ScopeId, Unit]
  request_frame_hook : Ref[(() -> Bool)?]
  lifecycle_hook : Ref[((WindowLifecycleRequest) -> Bool)?]
  lifecycle_requests : Array[WindowLifecycleRequest]
  mut draining_lifecycle : Bool
  snapshot_provider : Ref[(() -> WorkspaceSnapshot)?]
  captured_pointer_ids : Array[Int32]
  window_handle : @wire.WindowHandle
  spawn_token : UInt64
  mut split_overlay_plane : Bool
  mut frame_requested : Bool
  mut request_frame_count : Int32
  mut disposed : Bool
  mut menu_bar_owner_gen : Int32
  mut clock_ms : Int64
  mut next_user_timer_id : Int64
  mut next_user_timer_seq : Int64
  mut active_pointer_id : Int32
  mut next_hook_id : Int32
  mut next_slot_id : Int32
}

///|
fn AppCore::prune_captured_pointers(self : AppCore) -> Unit {
  if self.captured_pointer_ids.is_empty() {
    return
  }
  let mut write = 0
  let n = self.captured_pointer_ids.length()
  for read = 0; read < n; read = read + 1 {
    let pid = self.captured_pointer_ids[read]
    if self.router.captured_node(pid) is Some(_) {
      if write != read {
        self.captured_pointer_ids[write] = pid
      }
      write = write + 1
    }
  }
  let mut popped = false
  while self.captured_pointer_ids.length() > write {
    ignore(self.captured_pointer_ids.pop())
    popped = true
  }
  if popped {
    scrub_removed_array_tail(self.captured_pointer_ids)
  }
}

///|
fn AppCore::track_captured_pointer(self : AppCore, pointer_id : Int32) -> Unit {
  for pid in self.captured_pointer_ids {
    if pid == pointer_id {
      return
    }
  }
  self.captured_pointer_ids.push(pointer_id)
}

///|
fn AppCore::resolve_captured_pointer(self : AppCore) -> Int32? {
  self.prune_captured_pointers()
  if self.router.captured_node(self.active_pointer_id) is Some(_) {
    self.track_captured_pointer(self.active_pointer_id)
    return Some(self.active_pointer_id)
  }
  if !self.captured_pointer_ids.is_empty() {
    let promoted = self.captured_pointer_ids[0]
    self.active_pointer_id = promoted
    return Some(promoted)
  }
  None
}

///|
fn AppCore::sync_pointer_before_dispatch(
  self : AppCore,
  pointer_id : Int32,
) -> Unit {
  match self.resolve_captured_pointer() {
    Some(_) => ()
    None => self.active_pointer_id = pointer_id
  }
}

///|
fn AppCore::sync_pointer_after_dispatch(
  self : AppCore,
  pointer_id : Int32,
) -> Unit {
  self.prune_captured_pointers()
  if self.router.captured_node(pointer_id) is Some(_) {
    self.track_captured_pointer(pointer_id)
  }
  match self.resolve_captured_pointer() {
    Some(_) => ()
    None => self.active_pointer_id = pointer_id
  }
}

///|
/// Single authoritative cursor resolution shared across `FrameCommit`,
/// `InteractionState`, and `WorkspaceSnapshot` (`D-02`, `DEF-02`).
fn AppCore::resolve_cursor(self : AppCore) -> @wire.CursorKind {
  let pid = match self.resolve_captured_pointer() {
    Some(cap_pid) => cap_pid
    None => self.active_pointer_id
  }
  self.cursors.resolve_cursor(self.router, self.scene, pointer_id=pid)
}

///|
fn AppCore::track_text_node(
  self : AppCore,
  node : @layout.LayoutNodeId,
  scope : @delta.OwnerScope,
) -> Unit {
  if !node.is_valid() {
    return
  }
  let already_tracked = self.text_nodes.contains(node)
  self.text_nodes.set(node, ())
  if !already_tracked {
    scope.on_cleanup(() => self.text_nodes.remove(node))
  }
}

///|
fn AppCore::set_node_cursor(
  self : AppCore,
  node : @locus.SceneNodeId,
  cursor : @wire.CursorKind,
  scope : @delta.OwnerScope,
) -> Unit {
  ignore(self.cursors.set_cursor(node, cursor, scope~))
}

///|
fn AppCore::write_clipboard(self : AppCore, text : String) -> Bool {
  if self.disposed {
    return false
  }
  match self.clipboard_write.val {
    Some(cb) =>
      if cb(text) {
        self.in_memory_clipboard.val = text
        true
      } else {
        false
      }
    None => {
      self.in_memory_clipboard.val = text
      true
    }
  }
}

///|
fn AppCore::read_clipboard(self : AppCore) -> String? {
  if self.disposed {
    return None
  }
  match self.clipboard_read.val {
    Some(cb) =>
      match cb() {
        Some(s) => {
          self.in_memory_clipboard.val = s
          Some(s)
        }
        None => None
      }
    None => Some(self.in_memory_clipboard.val)
  }
}

///|
fn AppCore::find_editor(self : AppCore, id : Int32) -> RegisteredEditor? {
  if id <= 0 {
    return None
  }
  for ed in self.editors {
    if ed.id == id {
      return Some(ed)
    }
  }
  None
}

///|
fn AppCore::flush_scheduler(self : AppCore) -> Unit {
  self.scheduler.flush()
  for ed in self.editors {
    ed.last_ime_on_input_echo.val = None
  }
}

///|
fn AppCore::invoke_ime_on_input_with_echo(
  self : AppCore,
  ed : RegisteredEditor,
  after_display : String,
  has_marked : Bool,
  edit_version : Int64,
) -> Unit {
  if !has_marked {
    ed.last_ime_on_input_echo.val = None
    ignore(ed.on_input.call(after_display))
    return
  }
  let prev_written_bound : String? = match ed.last_ime_on_input_echo.val {
    Some(prev) => prev.written_bound
    None => None
  }
  let pre_bound : String? = match ed.bind_value_getter.get() {
    Some(getter) => Some(self.rt.untrack(getter))
    None => None
  }
  if self.disposed || !ed.view.is_alive() {
    ed.last_ime_on_input_echo.val = None
    return
  }
  let carried_bound : String? = match (prev_written_bound, pre_bound) {
    (Some(prev_written), Some(before_val)) if prev_written == before_val =>
      Some(prev_written)
    _ => None
  }
  let initial_derived : String? = match carried_bound {
    Some(v) if v != after_display => Some(v)
    _ => None
  }
  ed.last_ime_on_input_echo.val = Some({
    edit_version,
    primary: after_display,
    derived: initial_derived,
    written_bound: carried_bound,
  })
  ignore(ed.on_input.call(after_display))
  if self.disposed || !ed.view.is_alive() {
    ed.last_ime_on_input_echo.val = None
    return
  }
  let post_st = ed.view.state()
  if !post_st.has_marked_text() {
    ed.last_ime_on_input_echo.val = None
    return
  }
  if post_st.edit_version() != edit_version {
    return
  }
  match (pre_bound, ed.last_ime_on_input_echo.val, ed.bind_value_getter.get()) {
    (Some(before_val), Some(echo), Some(getter)) if echo.edit_version ==
      edit_version => {
      let post_val = self.rt.untrack(getter)
      if self.disposed || !ed.view.is_alive() {
        ed.last_ime_on_input_echo.val = None
        return
      }
      let check_st = ed.view.state()
      if !check_st.has_marked_text() {
        ed.last_ime_on_input_echo.val = None
        return
      }
      if check_st.edit_version() == edit_version && post_val != before_val {
        match ed.last_ime_on_input_echo.val {
          Some(cur_echo) if cur_echo.edit_version == edit_version => {
            cur_echo.written_bound = Some(post_val)
            cur_echo.derived = if post_val != after_display {
              Some(post_val)
            } else {
              None
            }
          }
          _ => ()
        }
      }
    }
    _ => ()
  }
}

///|
fn AppCore::sync_editor_internal_text_changes(
  self : AppCore,
  ed_id : Int32,
) -> Unit {
  if self.disposed {
    return
  }
  match self.find_editor(ed_id) {
    Some(ed) => {
      if !ed.view.is_alive() {
        return
      }
      let after_st = ed.view.state()
      if !after_st.has_marked_text() {
        ed.last_ime_on_input_echo.val = None
      }
      let (cseq, dseq) = ed.view.internal_text_change_seqs()
      let c_changed = cseq != ed.seen_view_committed_seq
      let d_changed = dseq != ed.seen_view_display_seq
      if !c_changed && !d_changed {
        return
      }
      ed.seen_view_committed_seq = cseq
      ed.seen_view_display_seq = dseq
      let after_display = after_st.display_text()
      let after_committed = after_st.committed_text()
      if d_changed {
        self.invoke_ime_on_input_with_echo(
          ed,
          after_display,
          after_st.has_marked_text(),
          after_st.edit_version(),
        )
      }
      if c_changed && !self.disposed && ed.view.is_alive() {
        ignore(ed.on_change.call(after_committed))
      }
    }
    None => ()
  }
}

///|
fn AppCore::sync_all_editors_internal_text_changes(self : AppCore) -> Unit {
  if self.disposed || self.editors.is_empty() {
    return
  }
  let eds = self.editors.copy()
  for ed in eds {
    self.sync_editor_internal_text_changes(ed.id)
  }
}

///|
fn[T] AppCore::with_editor_user_edit(
  self : AppCore,
  ed_id : Int32,
  is_cancel~ : Bool = false,
  check_deferred_sync~ : Bool = true,
  action : () -> T,
) -> T {
  let ed = match self.find_editor(ed_id) {
    Some(e) if e.view.is_alive() && !self.disposed => e
    _ => return action()
  }
  let st = ed.view.state()
  let before_committed = st.committed_text()
  let before_display = st.display_text()
  let had_marked = st.has_marked_text()
  let pending_ver_before = st.pending_external_sync_version()
  let ver_before = st.edit_version()
  let res = action()
  if self.disposed || !ed.view.is_alive() {
    return res
  }
  let (cseq, dseq) = ed.view.internal_text_change_seqs()
  ed.seen_view_committed_seq = cseq
  ed.seen_view_display_seq = dseq
  let after_st = ed.view.state()
  if !after_st.has_marked_text() {
    ed.last_ime_on_input_echo.val = None
  }
  let after_committed = after_st.committed_text()
  let after_display = after_st.display_text()
  let committed_changed = after_committed != before_committed
  let display_changed = after_display != before_display
  if !committed_changed && !display_changed {
    return res
  }
  let superseded_by_external = if check_deferred_sync &&
    had_marked &&
    !after_st.has_marked_text() &&
    after_st.pending_external_sync_version() is None {
    match pending_ver_before {
      Some(pv) =>
        if is_cancel {
          pv >= ver_before && committed_changed
        } else {
          pv >= ver_before + 1L
        }
      None => false
    }
  } else {
    false
  }
  if !superseded_by_external {
    if display_changed {
      self.invoke_ime_on_input_with_echo(
        ed,
        after_display,
        after_st.has_marked_text(),
        after_st.edit_version(),
      )
    }
    if committed_changed && !self.disposed && ed.view.is_alive() {
      ignore(ed.on_change.call(after_committed))
    }
  }
  res
}

///|
fn AppCore::focused_editor(self : AppCore) -> RegisteredEditor? {
  if self.disposed {
    return None
  }
  match self.focus.focused() {
    Some(fid) => {
      for ed in self.editors {
        if ed.focus_node == fid && ed.view.is_alive() {
          return Some(ed)
        }
      }
      None
    }
    None => None
  }
}

///|
fn AppCore::focused_text_editor(self : AppCore) -> @editor.TextEditorView? {
  match self.focused_editor() {
    Some(ed) => Some(ed.view)
    None => None
  }
}

///|
fn AppCore::has_focused_text_editor(self : AppCore) -> Bool {
  self.focused_editor() is Some(_)
}

///|
fn AppCore::has_focused_editable_text_editor(self : AppCore) -> Bool {
  match self.focused_editor() {
    Some(ed) => !ed.view.is_read_only()
    None => false
  }
}

///|
fn AppCore::has_focused_readonly_text_editor(self : AppCore) -> Bool {
  match self.focused_editor() {
    Some(ed) => ed.view.is_read_only()
    None => false
  }
}

///|
fn AppCore::focused_editor_can_redo(self : AppCore) -> Bool {
  match self.focused_editor() {
    Some(ed) => !ed.view.is_read_only() && ed.view.state().can_redo()
    None => false
  }
}

///|
fn AppCore::has_active_ime_composition(self : AppCore) -> Bool {
  match self.focused_editor() {
    Some(ed) => ed.view.state().has_marked_text()
    None => false
  }
}

///|
/// Returns `true` iff `text` is non-empty and contains no ASCII control
/// characters (`0x00..=0x1F` or `0x7F`), permitting international keyboard
/// compositions (`Option+<key>` on macOS, `AltGr` / `Ctrl+Alt+<key>` on
/// Windows) while continuing to reject raw control characters (`D-03`).
fn is_printable_editor_text(text : String) -> Bool {
  let len = text.length()
  if len == 0 {
    return false
  }
  for i = 0; i < len; i = i + 1 {
    let cu = text.code_unit_at(i).to_int()
    if cu <= 0x1F || cu == 0x7F {
      return false
    }
  }
  true
}

///|
fn AppCore::handle_editor_key_event(
  self : AppCore,
  ed_id : Int32,
  view : @editor.TextEditorView,
  ctx : @focus.KeyEventContext,
) -> Unit {
  if !view.is_alive() {
    return
  }
  let ev = ctx.event()
  if !ev.is_down_or_repeat() {
    return
  }
  let mods = ev.modifiers()
  let platform = self.focus.platform()
  let key = ev.key()
  let is_read_only = view.is_read_only()

  // Platform-aware shortcuts (`Cmd` on macOS, `Ctrl` on Windows)
  if @focus.ShortcutModifiers::primary().matches(platform, mods) {
    if key == @focus.KeyCode::char("z") {
      if is_read_only {
        return
      }
      self.with_editor_user_edit(ed_id, () => ignore(view.undo()))
      ctx.consume()
      ctx.stop_propagation()
      return
    } else if key == @focus.KeyCode::char("y") {
      if is_read_only {
        return
      }
      if platform == @focus.PlatformKind::MacOS && !view.state().can_redo() {
        return
      }
      self.with_editor_user_edit(ed_id, () => ignore(view.redo()))
      ctx.consume()
      ctx.stop_propagation()
      return
    } else if key == @focus.KeyCode::char("a") {
      self.with_editor_user_edit(ed_id, () => view.select_all())
      ctx.consume()
      ctx.stop_propagation()
      return
    } else if key == @focus.KeyCode::char("c") {
      match view.copy() {
        Some(copied) => ignore(self.write_clipboard(copied))
        None => ()
      }
      ctx.consume()
      ctx.stop_propagation()
      return
    } else if key == @focus.KeyCode::char("x") {
      if is_read_only {
        return
      }
      self.with_editor_user_edit(ed_id, () => {
        match view.cut() {
          Some(cut_text) => ignore(self.write_clipboard(cut_text))
          None => ()
        }
      })
      ctx.consume()
      ctx.stop_propagation()
      return
    } else if key == @focus.KeyCode::char("v") {
      if is_read_only {
        return
      }
      match self.read_clipboard() {
        Some(pasted) =>
          self.with_editor_user_edit(ed_id, () => ignore(view.paste(pasted)))
        None => ()
      }
      ctx.consume()
      ctx.stop_propagation()
      return
    }
  }
  if @focus.ShortcutModifiers::primary(shift=true).matches(platform, mods) &&
    key == @focus.KeyCode::char("z") {
    if is_read_only {
      return
    }
    self.with_editor_user_edit(ed_id, () => ignore(view.redo()))
    ctx.consume()
    ctx.stop_propagation()
    return
  }

  // macOS Cocoa line-editing shortcuts (`Ctrl+A` / `Ctrl+E` / `Ctrl+K`)
  if platform == @focus.PlatformKind::MacOS &&
    mods.ctrl() &&
    !mods.meta() &&
    !mods.alt() {
    if key == @focus.KeyCode::char("a") {
      self.with_editor_user_edit(ed_id, () => {
        ignore(view.move_line_start(extend_selection=mods.shift()))
      })
      ctx.consume()
      ctx.stop_propagation()
      return
    } else if key == @focus.KeyCode::char("e") {
      self.with_editor_user_edit(ed_id, () => {
        ignore(view.move_line_end(extend_selection=mods.shift()))
      })
      ctx.consume()
      ctx.stop_propagation()
      return
    } else if key == @focus.KeyCode::char("k") && !mods.shift() {
      if is_read_only {
        return
      }
      self.with_editor_user_edit(ed_id, () => ignore(view.delete_to_line_end()))
      ctx.consume()
      ctx.stop_propagation()
      return
    }
  }

  let is_mac_cmd = platform == @focus.PlatformKind::MacOS &&
    mods.meta() &&
    !mods.ctrl() &&
    !mods.alt()
  let is_win_ctrl = platform == @focus.PlatformKind::Windows &&
    mods.ctrl() &&
    !mods.meta() &&
    !mods.alt()
  let word_mod = match platform {
    MacOS => mods.alt()
    Windows => mods.ctrl()
  }
  let mut handled = false
  match key {
    Backspace =>
      if !is_read_only {
        self.with_editor_user_edit(ed_id, () => {
          if is_mac_cmd {
            ignore(view.delete_to_line_start())
          } else if word_mod {
            ignore(view.delete_word_backward())
          } else {
            ignore(view.delete_backward())
          }
        })
        handled = true
      }
    Delete =>
      if !is_read_only {
        self.with_editor_user_edit(ed_id, () => {
          if word_mod {
            ignore(view.delete_word_forward())
          } else {
            ignore(view.delete_forward())
          }
        })
        handled = true
      }
    ArrowLeft => {
      self.with_editor_user_edit(ed_id, () => {
        if is_mac_cmd {
          ignore(view.move_line_start(extend_selection=mods.shift()))
        } else if word_mod {
          ignore(view.move_word_left(extend_selection=mods.shift()))
        } else {
          ignore(view.move_left(extend_selection=mods.shift()))
        }
      })
      handled = true
    }
    ArrowRight => {
      self.with_editor_user_edit(ed_id, () => {
        if is_mac_cmd {
          ignore(view.move_line_end(extend_selection=mods.shift()))
        } else if word_mod {
          ignore(view.move_word_right(extend_selection=mods.shift()))
        } else {
          ignore(view.move_right(extend_selection=mods.shift()))
        }
      })
      handled = true
    }
    ArrowUp => {
      self.with_editor_user_edit(ed_id, () => {
        if is_mac_cmd {
          ignore(view.move_doc_start(extend_selection=mods.shift()))
        } else {
          ignore(view.move_up(extend_selection=mods.shift()))
        }
      })
      handled = true
    }
    ArrowDown => {
      self.with_editor_user_edit(ed_id, () => {
        if is_mac_cmd {
          ignore(view.move_doc_end(extend_selection=mods.shift()))
        } else {
          ignore(view.move_down(extend_selection=mods.shift()))
        }
      })
      handled = true
    }
    Home => {
      self.with_editor_user_edit(ed_id, () => {
        if is_win_ctrl {
          ignore(view.move_doc_start(extend_selection=mods.shift()))
        } else {
          ignore(view.move_line_start(extend_selection=mods.shift()))
        }
      })
      handled = true
    }
    End => {
      self.with_editor_user_edit(ed_id, () => {
        if is_win_ctrl {
          ignore(view.move_doc_end(extend_selection=mods.shift()))
        } else {
          ignore(view.move_line_end(extend_selection=mods.shift()))
        }
      })
      handled = true
    }
    PageUp =>
      if !mods.ctrl() && !mods.meta() && !mods.alt() {
        self.with_editor_user_edit(ed_id, () => {
          ignore(view.move_page_up(extend_selection=mods.shift()))
        })
        handled = true
      }
    PageDown =>
      if !mods.ctrl() && !mods.meta() && !mods.alt() {
        self.with_editor_user_edit(ed_id, () => {
          ignore(view.move_page_down(extend_selection=mods.shift()))
        })
        handled = true
      }
    Enter =>
      if !is_read_only {
        if !view.state().is_single_line() {
          self.with_editor_user_edit(ed_id, () => ignore(view.insert_newline()))
          handled = true
        } else if ev.kind() == @focus.KeyEventKind::Down &&
          !view.state().has_marked_text() &&
          !mods.shift() &&
          !mods.ctrl() &&
          !mods.alt() &&
          !mods.meta() {
          match self.find_editor(ed_id) {
            Some(ed) => if ed.on_submit.run() { handled = true }
            None => ()
          }
        }
      }
    Escape =>
      if !is_read_only && view.state().has_marked_text() {
        self.with_editor_user_edit(ed_id, is_cancel=true, () => {
          ignore(view.cancel_composition())
        })
        handled = true
      }
    Space =>
      if !is_read_only && !mods.meta() && (!mods.ctrl() || mods.alt()) {
        let resolved_text = if !mods.ctrl() &&
          !mods.alt() &&
          ev.text().length() == 0 {
          " "
        } else {
          ev.text()
        }
        if is_printable_editor_text(resolved_text) {
          self.with_editor_user_edit(ed_id, () => {
            ignore(view.insert_text(resolved_text))
          })
          handled = true
        }
      }
    Char(_) =>
      if !is_read_only &&
        !mods.meta() &&
        (!mods.ctrl() || mods.alt()) &&
        is_printable_editor_text(ev.text()) {
        self.with_editor_user_edit(ed_id, () => {
          ignore(view.insert_text(ev.text()))
        })
        handled = true
      }
    Tab | F(_) | Named(_) => ()
  }
  if handled {
    ctx.consume()
    ctx.stop_propagation()
  }
}

///|
fn AppCore::register_editor_with_id(
  self : AppCore,
  focus_node : @focus.FocusId,
  view : @editor.TextEditorView,
  scope : @delta.OwnerScope,
  a11y_node~ : @a11y.A11yNodeId = @a11y.A11yNodeId::none(),
) -> Int32 {
  if !scope.is_alive() || !view.is_alive() || self.disposed {
    return 0
  }
  let id = self.next_hook_id
  self.next_hook_id = id + 1
  let on_change = @delta.ScopedCallback::empty(self.rt, owner=scope)
  let on_input = @delta.ScopedCallback::empty(self.rt, owner=scope)
  let on_submit = @delta.ScopedAction::empty(self.rt, owner=scope)
  let bind_value_getter = @delta.ScopedCell::empty(self.rt, owner=scope)
  let bind_value_effect : Ref[@delta.EffectHandle?] = Ref(None)
  let bind_secure_effect : Ref[@delta.EffectHandle?] = Ref(None)
  let bind_style_effect : Ref[@delta.EffectHandle?] = Ref(None)
  let last_ime_on_input_echo : Ref[ImeOnInputEcho?] = Ref(None)
  let (init_cseq, init_dseq) = view.internal_text_change_seqs()
  self.editors.push({
    id,
    focus_node,
    view,
    a11y_node,
    on_change,
    on_input,
    on_submit,
    bind_value_getter,
    bind_value_effect,
    bind_secure_effect,
    bind_style_effect,
    seen_view_committed_seq: init_cseq,
    seen_view_display_seq: init_dseq,
    last_ime_on_input_echo,
  })
  self.track_text_node(view.layout_text(), scope)
  self.set_node_cursor(view.scene_root(), @wire.CursorKind::IBeam, scope)
  ignore(
    self.focus.set_default_key_handler(
      focus_node,
      kctx => self.handle_editor_key_event(id, view, kctx),
      scope~,
    ),
  )
  ignore(
    self.focus.on_node_focus(
      focus_node,
      kind => {
        if kind == @focus.FocusChangeKind::Blur {
          self.sync_editor_internal_text_changes(id)
        }
      },
      scope~,
    ),
  )
  scope.on_cleanup(() => {
    on_change.clear()
    on_input.clear()
    on_submit.clear()
    bind_value_getter.clear()
    last_ime_on_input_echo.val = None
    match bind_value_effect.val {
      Some(eff) => {
        eff.dispose()
        bind_value_effect.val = None
      }
      None => ()
    }
    match bind_secure_effect.val {
      Some(eff) => {
        eff.dispose()
        bind_secure_effect.val = None
      }
      None => ()
    }
    match bind_style_effect.val {
      Some(eff) => {
        eff.dispose()
        bind_style_effect.val = None
      }
      None => ()
    }
    for i = 0; i < self.editors.length(); i = i + 1 {
      if self.editors[i].id == id {
        ignore(self.editors.remove(i))
        scrub_removed_array_tail(self.editors)
        break
      }
    }
  })
  id
}

///|
fn AppCore::register_editor(
  self : AppCore,
  focus_node : @focus.FocusId,
  view : @editor.TextEditorView,
  scope : @delta.OwnerScope,
  a11y_node~ : @a11y.A11yNodeId = @a11y.A11yNodeId::none(),
) -> Unit {
  ignore(self.register_editor_with_id(focus_node, view, scope, a11y_node~))
}

///|
fn AppCore::set_editor_a11y_node(
  self : AppCore,
  focus_node : @focus.FocusId,
  a11y_node : @a11y.A11yNodeId,
) -> Unit {
  for ed in self.editors {
    if ed.focus_node == focus_node {
      ed.a11y_node = a11y_node
      return
    }
  }
}

///|
fn AppCore::register_overlay_layer(
  self : AppCore,
  layer : @widgets.OverlayLayer,
  scope : @delta.OwnerScope,
) -> Unit {
  if !scope.is_alive() || layer.is_disposed() {
    return
  }
  layer.set_clock_ms(self.clock_ms)
  if self.split_overlay_plane {
    ignore(self.scene.set_plane(layer.root_scene(), Some(OVERLAY_PLANE)))
  }
  let id = self.next_hook_id
  self.next_hook_id = id + 1
  self.overlay_layers.push({ id, layer, })
  scope.on_cleanup(() => {
    for i = 0; i < self.overlay_layers.length(); i = i + 1 {
      if self.overlay_layers[i].id == id {
        ignore(self.overlay_layers.remove(i))
        scrub_removed_array_tail(self.overlay_layers)
        break
      }
    }
  })
}

///|
fn AppCore::register_scroll_view(
  self : AppCore,
  scroll_view : @widgets.ScrollView,
  scope : @delta.OwnerScope,
) -> Unit {
  if !scope.is_alive() || scroll_view.is_disposed() {
    return
  }
  let id = self.next_hook_id
  self.next_hook_id = id + 1
  self.scroll_views.push({ id, scroll_view, })
  scope.on_cleanup(() => {
    for i = 0; i < self.scroll_views.length(); i = i + 1 {
      if self.scroll_views[i].id == id {
        ignore(self.scroll_views.remove(i))
        scrub_removed_array_tail(self.scroll_views)
        break
      }
    }
  })
}

///|
fn AppCore::is_passive_scroll_root_scene(
  self : AppCore,
  scene_node : @locus.SceneNodeId,
) -> Bool {
  for entry in self.scroll_views {
    if !entry.scroll_view.is_disposed() &&
      entry.scroll_view.root_scene() == scene_node {
      return true
    }
  }
  for entry in self.virtual_containers {
    if entry.passive_wheel_scene == Some(scene_node) {
      return true
    }
  }
  false
}

///|
fn AppCore::register_tooltip(
  self : AppCore,
  tooltip : @widgets.Tooltip,
  scope : @delta.OwnerScope,
) -> Unit {
  if !scope.is_alive() || tooltip.is_disposed() {
    return
  }
  if self.clock_ms > tooltip.now_ms() {
    tooltip.set_time_ms(self.clock_ms)
  }
  let id = self.next_hook_id
  self.next_hook_id = id + 1
  self.tooltips.push({ id, tooltip, })
  scope.on_cleanup(() => {
    for i = 0; i < self.tooltips.length(); i = i + 1 {
      if self.tooltips[i].id == id {
        ignore(self.tooltips.remove(i))
        scrub_removed_array_tail(self.tooltips)
        break
      }
    }
  })
}

///|
fn AppCore::register_virtual_container(
  self : AppCore,
  scope : @delta.OwnerScope,
  max_passes~ : Int32,
  passive_wheel_scene~ : @locus.SceneNodeId? = None,
  sync_measured_heights : () -> Int32,
  clear_pending_scroll_into_view : () -> Unit,
) -> Unit {
  if !scope.is_alive() || self.disposed {
    return
  }
  let id = self.next_hook_id
  self.next_hook_id = id + 1
  let sync_fn = @delta.ScopedCell::new(
    self.rt,
    sync_measured_heights,
    owner=scope,
  )
  let clear_target_fn = @delta.ScopedAction::new(
    self.rt,
    clear_pending_scroll_into_view,
    owner=scope,
  )
  self.virtual_containers.push({
    id,
    max_passes,
    passive_wheel_scene,
    sync_fn,
    clear_target_fn,
  })
  scope.on_cleanup(() => {
    sync_fn.clear()
    clear_target_fn.clear()
    for i = 0; i < self.virtual_containers.length(); i = i + 1 {
      if self.virtual_containers[i].id == id {
        ignore(self.virtual_containers.remove(i))
        scrub_removed_array_tail(self.virtual_containers)
        break
      }
    }
  })
}

///|
fn AppCore::has_active_timers_or_animations(self : AppCore) -> Bool {
  for entry in self.overlay_layers {
    if !entry.layer.is_disposed() && entry.layer.has_pending_timers() {
      return true
    }
  }
  for entry in self.tooltips {
    if !entry.tooltip.is_disposed() && entry.tooltip.is_pending() {
      return true
    }
  }
  for entry in self.scroll_views {
    if !entry.scroll_view.is_disposed() &&
      entry.scroll_view.has_pending_smooth_scroll() {
      return true
    }
  }
  self.has_active_user_timers()
}

///|
fn AppCore::step_timers_and_animations_at_current_clock(self : AppCore) -> Bool {
  let effective_now = self.clock_ms
  let mut changed = false
  let scroll_views = self.scroll_views.copy()
  for entry in scroll_views {
    if !entry.scroll_view.is_disposed() &&
      entry.scroll_view.has_pending_smooth_scroll() {
      if entry.scroll_view.step_smooth_scroll() {
        changed = true
      }
    }
  }
  let layers = self.overlay_layers.copy()
  for entry in layers {
    if !entry.layer.is_disposed() {
      if entry.layer.tick(effective_now) {
        changed = true
      }
    }
  }
  let tips = self.tooltips.copy()
  for entry in tips {
    if !entry.tooltip.is_disposed() {
      let prev_phase = entry.tooltip.phase()
      let prev_stats = entry.tooltip.stats()
      let next_phase = entry.tooltip.tick(effective_now)
      if next_phase != prev_phase || entry.tooltip.stats() != prev_stats {
        changed = true
      }
    }
  }
  if self.step_user_timers(effective_now) {
    changed = true
  }
  changed
}

///|
fn AppCore::advance_clock(self : AppCore, now_ms : Int64) -> Bool {
  if now_ms > self.clock_ms {
    self.clock_ms = now_ms
  }
  let mut changed = false
  self.rt.batch(() => {
    changed = self.step_timers_and_animations_at_current_clock()
  })
  changed
}

///|
fn AppCore::register_post_layout_hook(
  self : AppCore,
  scope : @delta.OwnerScope,
  cb : () -> Unit,
) -> Unit {
  if !scope.is_alive() || self.disposed {
    return
  }
  let id = self.next_hook_id
  self.next_hook_id = id + 1
  let scoped_cb = @delta.ScopedAction::new(self.rt, cb, owner=scope)
  self.post_layout_hooks.push({ id, cb: scoped_cb })
  scope.on_cleanup(() => {
    scoped_cb.clear()
    for i = 0; i < self.post_layout_hooks.length(); i = i + 1 {
      if self.post_layout_hooks[i].id == id {
        ignore(self.post_layout_hooks.remove(i))
        scrub_removed_array_tail(self.post_layout_hooks)
        break
      }
    }
  })
}

///|
fn AppCore::register_pre_a11y_hook(
  self : AppCore,
  scope : @delta.OwnerScope,
  cb : () -> Unit,
) -> Unit {
  if !scope.is_alive() || self.disposed {
    return
  }
  let id = self.next_hook_id
  self.next_hook_id = id + 1
  let scoped_cb = @delta.ScopedAction::new(self.rt, cb, owner=scope)
  self.pre_a11y_hooks.push({ id, cb: scoped_cb })
  scope.on_cleanup(() => {
    scoped_cb.clear()
    for i = 0; i < self.pre_a11y_hooks.length(); i = i + 1 {
      if self.pre_a11y_hooks[i].id == id {
        ignore(self.pre_a11y_hooks.remove(i))
        scrub_removed_array_tail(self.pre_a11y_hooks)
        break
      }
    }
  })
}

///|
fn AppCore::register_workspace_hook(
  self : AppCore,
  scope : @delta.OwnerScope,
  cb : (Int32, Int32, Int32) -> Unit,
) -> Unit {
  if !scope.is_alive() || self.disposed {
    return
  }
  let id = self.next_hook_id
  self.next_hook_id = id + 1
  let scoped_cb = @delta.ScopedCell::new(self.rt, cb, owner=scope)
  self.workspace_hooks.push({ id, cb: scoped_cb })
  scope.on_cleanup(() => {
    scoped_cb.clear()
    for i = 0; i < self.workspace_hooks.length(); i = i + 1 {
      if self.workspace_hooks[i].id == id {
        ignore(self.workspace_hooks.remove(i))
        scrub_removed_array_tail(self.workspace_hooks)
        break
      }
    }
  })
}

///|
fn AppCore::register_clear_hook(
  self : AppCore,
  scope : @delta.OwnerScope,
  cb : () -> Unit,
) -> Unit {
  if !scope.is_alive() || self.disposed {
    return
  }
  let id = self.next_hook_id
  self.next_hook_id = id + 1
  let scoped_cb = @delta.ScopedAction::new(self.rt, cb, owner=scope)
  self.clear_hooks.push({ id, cb: scoped_cb })
  scope.on_cleanup(() => {
    scoped_cb.clear()
    for i = 0; i < self.clear_hooks.length(); i = i + 1 {
      if self.clear_hooks[i].id == id {
        ignore(self.clear_hooks.remove(i))
        scrub_removed_array_tail(self.clear_hooks)
        break
      }
    }
  })
}

///|
fn AppCore::register_visual_hook(
  self : AppCore,
  scope : @delta.OwnerScope,
  cb : () -> Unit,
) -> Unit {
  if !scope.is_alive() || self.disposed {
    return
  }
  let id = self.next_hook_id
  self.next_hook_id = id + 1
  let scoped_cb = @delta.ScopedAction::new(self.rt, cb, owner=scope)
  self.visual_hooks.push({ id, cb: scoped_cb })
  scope.on_cleanup(() => {
    scoped_cb.clear()
    for i = 0; i < self.visual_hooks.length(); i = i + 1 {
      if self.visual_hooks[i].id == id {
        ignore(self.visual_hooks.remove(i))
        scrub_removed_array_tail(self.visual_hooks)
        break
      }
    }
  })
}

///|
fn is_valid_finite_coord(v : Double) -> Bool {
  !v.is_nan() && !v.is_inf()
}

///|
fn is_valid_positive_size(v : Double) -> Bool {
  !v.is_nan() && !v.is_inf() && v > 0.0
}

///|
fn AppCore::register_close_interceptor(
  self : AppCore,
  scope : @delta.OwnerScope,
  handler : () -> Bool,
) -> Unit {
  if !scope.is_alive() || self.disposed {
    return
  }
  let id = self.next_hook_id
  self.next_hook_id = id + 1
  let cb = @delta.ScopedCell::new(self.rt, handler, owner=scope)
  self.close_interceptors.push({ id, cb, })
  scope.on_cleanup(() => {
    cb.clear()
    for i = 0; i < self.close_interceptors.length(); i = i + 1 {
      if self.close_interceptors[i].id == id {
        ignore(self.close_interceptors.remove(i))
        scrub_removed_array_tail(self.close_interceptors)
        break
      }
    }
  })
}

///|
fn AppCore::register_child_popup_dismiss_handler(
  self : AppCore,
  scope : @delta.OwnerScope,
  handler : (Int32) -> Unit,
) -> Unit {
  if !scope.is_alive() || self.disposed {
    return
  }
  let id = self.next_hook_id
  self.next_hook_id = id + 1
  let cb = @delta.ScopedCallback::new(self.rt, handler, owner=scope)
  self.child_popup_dismiss_handlers.push({ id, cb, })
  scope.on_cleanup(() => {
    cb.clear()
    for i = 0; i < self.child_popup_dismiss_handlers.length(); i = i + 1 {
      if self.child_popup_dismiss_handlers[i].id == id {
        ignore(self.child_popup_dismiss_handlers.remove(i))
        scrub_removed_array_tail(self.child_popup_dismiss_handlers)
        break
      }
    }
  })
}

///|
fn AppCore::request_frame(self : AppCore) -> Bool {
  if self.disposed {
    return false
  }
  self.frame_requested = true
  self.request_frame_count = self.request_frame_count + 1
  match self.request_frame_hook.val {
    Some(cb) => cb()
    None => true
  }
}

///|
fn AppCore::emit_lifecycle_request(
  self : AppCore,
  req : WindowLifecycleRequest,
) -> Bool {
  if self.disposed {
    return false
  }
  let target_index = self.lifecycle_requests.length()
  self.lifecycle_requests.push(req)
  if self.lifecycle_hook.val is None || self.draining_lifecycle {
    return true
  }
  self.draining_lifecycle = true
  let mut drained_count = 0
  let mut target_reached = false
  let mut target_result = true
  while !self.disposed && !self.lifecycle_requests.is_empty() {
    match self.lifecycle_hook.val {
      Some(cb) => {
        let item = self.lifecycle_requests.remove(0)
        scrub_removed_array_tail(self.lifecycle_requests)
        let ok = cb(item)
        if drained_count == target_index {
          target_reached = true
          target_result = ok
        }
        drained_count = drained_count + 1
      }
      None => break
    }
  }
  if self.lifecycle_requests.is_empty() {
    self.lifecycle_requests.shrink_to_fit()
  }
  self.draining_lifecycle = false
  if !target_reached && self.disposed {
    false
  } else {
    target_result
  }
}

///|
fn AppCore::request_open_window(
  self : AppCore,
  app_kind~ : Int32,
  width~ : Double,
  height~ : Double,
  title~ : String,
  flags~ : Int32,
  spawn_token~ : UInt64 = 0UL,
) -> Bool {
  if self.disposed ||
    app_kind < 0 ||
    !is_valid_positive_size(width) ||
    !is_valid_positive_size(height) {
    return false
  }
  self.emit_lifecycle_request(
    WindowLifecycleRequest::OpenWindow(
      app_kind~,
      width~,
      height~,
      title~,
      flags~,
      spawn_token~,
    ),
  )
}

///|
fn AppCore::clear_internal_focus_for_native_slot(self : AppCore) -> Unit {
  if self.disposed {
    return
  }
  let eds = self.editors.copy()
  for ed in eds {
    if ed.view.is_alive() && ed.view.state().has_marked_text() {
      self.with_editor_user_edit(ed.id, is_cancel=true, () => {
        ignore(ed.view.cancel_composition())
      })
    }
  }
  ignore(self.focus.clear_focus())
  let eds2 = self.editors.copy()
  for ed in eds2 {
    if ed.view.is_alive() {
      ed.view.set_focused(false)
    }
  }
  self.sync_all_editors_internal_text_changes()
}

///|
fn AppCore::request_raise_window(
  self : AppCore,
  target : @wire.WindowHandle,
) -> Bool {
  if self.disposed || !target.is_valid() {
    return false
  }
  self.emit_lifecycle_request(WindowLifecycleRequest::RaiseWindow(target~))
}

///|
fn AppCore::request_focus_native_slot(
  self : AppCore,
  slot_id : Int32,
) -> Bool {
  if self.disposed || !self.native_slots.is_slot_focusable(slot_id, self.scene) {
    return false
  }
  self.clear_internal_focus_for_native_slot()
  self.emit_lifecycle_request(
    WindowLifecycleRequest::FocusNativeSlot(slot_id~),
  )
}

///|
fn AppCore::request_open_child_popup(
  self : AppCore,
  popup_id~ : Int32,
  x~ : Double,
  y~ : Double,
  width~ : Double,
  height~ : Double,
  flags~ : Int32,
) -> Bool {
  if self.disposed ||
    popup_id < 1 ||
    !is_valid_finite_coord(x) ||
    !is_valid_finite_coord(y) ||
    !is_valid_positive_size(width) ||
    !is_valid_positive_size(height) {
    return false
  }
  self.emit_lifecycle_request(
    WindowLifecycleRequest::OpenChildPopup(
      popup_id~,
      x~,
      y~,
      width~,
      height~,
      flags~,
    ),
  )
}

///|
fn AppCore::request_update_child_popup_frame(
  self : AppCore,
  popup_id~ : Int32,
  x~ : Double,
  y~ : Double,
  width~ : Double,
  height~ : Double,
  visible~ : Bool,
) -> Bool {
  if self.disposed ||
    popup_id < 1 ||
    !is_valid_finite_coord(x) ||
    !is_valid_finite_coord(y) ||
    !is_valid_positive_size(width) ||
    !is_valid_positive_size(height) {
    return false
  }
  self.emit_lifecycle_request(
    WindowLifecycleRequest::UpdateChildPopupFrame(
      popup_id~,
      x~,
      y~,
      width~,
      height~,
      visible~,
    ),
  )
}

///|
fn AppCore::request_set_window_title(self : AppCore, title : String) -> Bool {
  if self.disposed {
    return false
  }
  self.emit_lifecycle_request(WindowLifecycleRequest::SetWindowTitle(title~))
}

///|
fn AppCore::request_close_window(self : AppCore, force~ : Bool) -> Bool {
  if self.disposed {
    return false
  }
  self.emit_lifecycle_request(WindowLifecycleRequest::CloseWindow(force~))
}

///|
fn AppCore::request_set_appearance(
  self : AppCore,
  appearance : WindowAppearance,
) -> Bool {
  if self.disposed {
    return false
  }
  let ok = self.emit_lifecycle_request(
    WindowLifecycleRequest::SetWindowAppearance(appearance~),
  )
  if ok && self.window_appearance.peek() != appearance {
    self.window_appearance.set(appearance)
  }
  ok
}

///|
fn AppCore::window_appearance(self : AppCore) -> WindowAppearance {
  self.window_appearance.get()
}

///|
fn AppCore::system_is_dark(self : AppCore) -> Bool {
  self.system_dark.get()
}

///|
fn AppCore::effective_is_dark(self : AppCore) -> Bool {
  match self.window_appearance.get() {
    Light => false
    Dark => true
    System => self.system_dark.get()
  }
}

///|
fn AppCore::register_probe_hook(
  self : AppCore,
  scope : @delta.OwnerScope,
  cb : (Int32) -> Unit,
) -> Unit {
  if !scope.is_alive() || self.disposed {
    return
  }
  let id = self.next_hook_id
  self.next_hook_id = id + 1
  let scoped_cb = @delta.ScopedCallback::new(self.rt, cb, owner=scope)
  self.probe_hooks.push({ id, cb: scoped_cb })
  scope.on_cleanup(() => {
    scoped_cb.clear()
    for i = 0; i < self.probe_hooks.length(); i = i + 1 {
      if self.probe_hooks[i].id == id {
        ignore(self.probe_hooks.remove(i))
        scrub_removed_array_tail(self.probe_hooks)
        break
      }
    }
  })
}

///|
/// Build context passed into Run-Once business root components and nested builders.
pub struct ViewCtx {
  priv core : AppCore
  priv owner : @delta.OwnerScope
  priv parent_layout : @layout.LayoutNodeId
  priv parent_scene : @locus.SceneNodeId
  priv parent_a11y : @a11y.A11yNodeId
  priv parent_focus : @focus.FocusId
  priv layout_slot : TreeSlotNode[@layout.LayoutNodeId]
  priv scene_slot : TreeSlotNode[@locus.SceneNodeId]
  priv a11y_slot : TreeSlotNode[@a11y.A11yNodeId]
  priv delegated_scroll_parent : Bool
}

///|
/// Returns the reactive runtime associated with this view tree.
pub fn ViewCtx::runtime(self : ViewCtx) -> @delta.Runtime {
  self.core.rt
}

///|
/// Returns the shared frame-level queue scheduler.
pub fn ViewCtx::scheduler(self : ViewCtx) -> @delta.QueueScheduler {
  self.core.scheduler
}

///|
/// Returns the current component's owning `@delta.OwnerScope`.
pub fn ViewCtx::scope(self : ViewCtx) -> @delta.OwnerScope {
  self.owner
}

///|
/// Reactive read of current window logical width.
pub fn ViewCtx::viewport_width(self : ViewCtx) -> Double {
  self.core.viewport_w.get()
}

///|
/// Reactive read of current window logical height.
pub fn ViewCtx::viewport_height(self : ViewCtx) -> Double {
  self.core.viewport_h.get()
}

///|
/// Reactive read of current window DPI scale factor.
pub fn ViewCtx::scale_factor(self : ViewCtx) -> Double {
  self.core.scale_factor.get()
}

///|
/// Allocates an `@delta.Atom` owned by the current component scope.
pub fn[T : Eq] ViewCtx::atom(self : ViewCtx, initial : T) -> @delta.Atom[T] {
  self.owner.with_scope(() => @delta.atom(self.core.rt, initial))
}

///|
/// Allocates a derived `@delta.Computed` owned by the current component scope.
pub fn[T : Eq] ViewCtx::computed(
  self : ViewCtx,
  compute : () -> T,
) -> @delta.Computed[T] {
  self.owner.with_scope(() => @delta.computed(self.core.rt, compute))
}

///|
/// Package-internal hook invoked when `HostEvent::TriggerClearLastNode` arrives.
fn ViewCtx::on_clear_last_node(self : ViewCtx, handler : () -> Unit) -> Unit {
  self.core.register_clear_hook(self.owner, handler)
}

///|
/// Package-internal hook invoked when `HostEvent::TriggerVisualOnlyUpdate` arrives.
fn ViewCtx::on_visual_only_trigger(
  self : ViewCtx,
  handler : () -> Unit,
) -> Unit {
  self.core.register_visual_hook(self.owner, handler)
}

///|
/// Package-internal hook invoked when `HostEvent::ProbeStep(step)` arrives.
fn ViewCtx::on_probe_step(self : ViewCtx, handler : (Int32) -> Unit) -> Unit {
  self.core.register_probe_hook(self.owner, handler)
}

///|
/// Package-internal hook invoked when `HostEvent::WorkspaceAction` arrives.
fn ViewCtx::on_workspace_action(
  self : ViewCtx,
  handler : (Int32, Int32, Int32) -> Unit,
) -> Unit {
  self.core.register_workspace_hook(self.owner, handler)
}

///|
/// Requests a frame wake for this window (`D-01`). In native hosts, invokes the
/// thread-safe C `prism_request_frame` wake registry; in isomorphic hosts, records
/// the frame request and returns `true` while live.
pub fn ViewCtx::request_frame(self : ViewCtx) -> Bool {
  self.core.request_frame()
}

///|
/// Registers a scope-bound asynchronous close interceptor (`D-04`).
/// When `HostEvent::CloseRequested` arrives, returning `false` vetoes the close
/// and keeps the window alive; returning `true` allows the window to close.
/// Automatically cleared when `scope` (defaulting to `self.owner`) disposes.
pub fn ViewCtx::on_close_requested(
  self : ViewCtx,
  cb : () -> Bool,
  scope? : @delta.OwnerScope,
) -> Unit {
  let owner = match scope {
    Some(s) => s
    None => self.owner
  }
  self.core.register_close_interceptor(owner, cb)
}

///|
/// Registers a scope-bound listener invoked when the native host reports an
/// outside click requesting dismissal of an active child popup (`D-03`).
/// Automatically cleared when `scope` (defaulting to `self.owner`) disposes.
pub fn ViewCtx::on_child_popup_dismiss(
  self : ViewCtx,
  cb : (Int32) -> Unit,
  scope? : @delta.OwnerScope,
) -> Unit {
  let owner = match scope {
    Some(s) => s
    None => self.owner
  }
  self.core.register_child_popup_dismiss_handler(owner, cb)
}

///|
/// Returns the pre-allocated generational `@wire.WindowHandle` for this window.
/// Valid from the very first line of the Run-Once `root(ctx)` builder (`REQ-01`, `D-01`).
pub fn ViewCtx::window_handle(self : ViewCtx) -> @wire.WindowHandle {
  self.core.window_handle
}

///|
/// Returns the opaque `UInt64` spawn token passed when opening this window
/// (`0UL` when unspecified). Valid from the first line of `root(ctx)` (`REQ-01`, `D-01`).
pub fn ViewCtx::spawn_token(self : ViewCtx) -> UInt64 {
  self.core.spawn_token
}

///|
/// Requests the native host to asynchronously open a new top-level window (`D-04`, `D-01`).
pub fn ViewCtx::request_open_window(
  self : ViewCtx,
  app_kind~ : Int32 = APP_KIND_CUSTOM,
  width~ : Double = 800.0,
  height~ : Double = 600.0,
  title~ : String = "",
  flags~ : Int32 = 0,
  spawn_token~ : UInt64 = 0UL,
) -> Bool {
  self.core.request_open_window(
    app_kind~,
    width~,
    height~,
    title~,
    flags~,
    spawn_token~,
  )
}

///|
/// Requests the native host to asynchronously raise and bring `target` window to front (`D-01`).
pub fn ViewCtx::request_raise_window(
  self : ViewCtx,
  target : @wire.WindowHandle,
) -> Bool {
  self.core.request_raise_window(target)
}

///|
/// Clears all internal Prism focus (including any active IME composition) and
/// requests the native host to asynchronously hand keyboard focus to the live,
/// visible `NativeSurfaceSlot` identified by `slot_id` (`REQ-04`, `D-04`).
///
/// Returns `false` without mutating internal focus or emitting a lifecycle
/// request when `slot_id` is invalid, unregistered, or not currently visible.
pub fn ViewCtx::request_focus_native_slot(
  self : ViewCtx,
  slot_id : Int32,
) -> Bool {
  self.core.request_focus_native_slot(slot_id)
}

///|
/// Requests the native host to asynchronously open a child popup window (`D-04`).
pub fn ViewCtx::request_open_child_popup(
  self : ViewCtx,
  popup_id~ : Int32,
  x~ : Double,
  y~ : Double,
  width~ : Double,
  height~ : Double,
  flags~ : Int32 = 0,
) -> Bool {
  self.core.request_open_child_popup(popup_id~, x~, y~, width~, height~, flags~)
}

///|
/// Requests the native host to asynchronously update an existing child popup's
/// logical frame and visibility (`D-04`).
pub fn ViewCtx::request_update_child_popup_frame(
  self : ViewCtx,
  popup_id~ : Int32,
  x~ : Double,
  y~ : Double,
  width~ : Double,
  height~ : Double,
  visible~ : Bool = true,
) -> Bool {
  self.core.request_update_child_popup_frame(
    popup_id~,
    x~,
    y~,
    width~,
    height~,
    visible~,
  )
}

///|
/// Requests the native host to asynchronously update this window's OS title (`D-04`).
pub fn ViewCtx::request_set_window_title(self : ViewCtx, title : String) -> Bool {
  self.core.request_set_window_title(title)
}

///|
/// Requests the native host to asynchronously close this window (e.g. after
/// async drain following an intercepted `HostEvent::CloseRequested`, `D-04`).
pub fn ViewCtx::request_close_window(
  self : ViewCtx,
  force~ : Bool = false,
) -> Bool {
  self.core.request_close_window(force~)
}

///|
/// Requests the native host to switch this window's preferred chrome appearance
/// (`System`, `Light`, or `Dark`) at runtime (`F-04`, `D-04`).
/// Updates this window's reactive `window_appearance()` / `effective_is_dark()`
/// without mutating `system_is_dark()`.
pub fn ViewCtx::request_set_appearance(
  self : ViewCtx,
  appearance : WindowAppearance,
) -> Bool {
  self.core.request_set_appearance(appearance)
}

///|
/// Reactive read of this window's requested `WindowAppearance` (`System`, `Light`, or `Dark`).
pub fn ViewCtx::window_appearance(self : ViewCtx) -> WindowAppearance {
  self.core.window_appearance()
}

///|
/// Reactive read of the host operating system's effective dark-mode state,
/// updated via `HostEvent::SystemAppearanceChanged` and never polluted by
/// per-window `Light`/`Dark` overrides.
pub fn ViewCtx::system_is_dark(self : ViewCtx) -> Bool {
  self.core.system_is_dark()
}

///|
/// Reactive read of this window's effective dark-mode state:
/// `Light -> false`, `Dark -> true`, `System -> system_is_dark()`.
pub fn ViewCtx::effective_is_dark(self : ViewCtx) -> Bool {
  self.core.effective_is_dark()
}

///|
/// Returns the window's `@focus.FocusManager`.
pub fn ViewCtx::focus_manager(self : ViewCtx) -> @focus.FocusManager {
  self.core.focus
}

///|
/// Returns the window's declarative `@shell.MenuBar`.
pub fn ViewCtx::menu_bar(self : ViewCtx) -> @shell.MenuBar {
  self.core.menu_bar
}

///|
/// Returns the window's clip- and scroll-aware `@shell.DropRouter`.
pub fn ViewCtx::drop_router(self : ViewCtx) -> @shell.DropRouter {
  self.core.drop_router
}

///|
/// Returns the window's retained `@a11y.A11yTree`.
pub fn ViewCtx::a11y_tree(self : ViewCtx) -> @a11y.A11yTree {
  self.core.a11y
}

///|
/// Returns the current semantic parent accessibility node id in this build scope.
pub fn ViewCtx::parent_a11y(self : ViewCtx) -> @a11y.A11yNodeId {
  self.a11y_slot.effective_a11y_parent(self.parent_a11y)
}

///|
/// Returns the current hierarchical parent focus node id in this build scope
/// (`FocusId::none()` at the window root).
pub fn ViewCtx::parent_focus(self : ViewCtx) -> @focus.FocusId {
  self.parent_focus
}

///|
/// Returns a derived `ViewCtx` targeting `parent` as its hierarchical focus parent.
pub fn ViewCtx::with_focus_parent(
  self : ViewCtx,
  parent : @focus.FocusId,
) -> ViewCtx {
  {
    core: self.core,
    owner: self.owner,
    parent_layout: self.parent_layout,
    parent_scene: self.parent_scene,
    parent_a11y: self.parent_a11y,
    parent_focus: parent,
    layout_slot: self.layout_slot,
    scene_slot: self.scene_slot,
    a11y_slot: self.a11y_slot,
    delegated_scroll_parent: self.delegated_scroll_parent,
  }
}

///|
/// Returns a derived `ViewCtx` targeting `parent` as its semantic accessibility parent.
pub fn ViewCtx::with_a11y_parent(
  self : ViewCtx,
  parent : @a11y.A11yNodeId,
) -> ViewCtx {
  let effective_parent = self.parent_a11y()
  let next_a11y_slot = if parent == effective_parent {
    self.a11y_slot
  } else if !self.owner.is_alive() {
    TreeSlotNode::new_dead(self.core)
  } else {
    let core = self.core
    let s = core.a11y_slot_root_for(parent).append_group(core)
    self.owner.on_cleanup(() => s.detach(core))
    s
  }
  {
    core: self.core,
    owner: self.owner,
    parent_layout: self.parent_layout,
    parent_scene: self.parent_scene,
    parent_a11y: parent,
    parent_focus: self.parent_focus,
    layout_slot: self.layout_slot,
    scene_slot: self.scene_slot,
    a11y_slot: next_a11y_slot,
    delegated_scroll_parent: self.delegated_scroll_parent,
  }
}

///|
fn ViewCtx::with_delegated_scroll_parent(
  self : ViewCtx,
  delegated : Bool,
) -> ViewCtx {
  {
    core: self.core,
    owner: self.owner,
    parent_layout: self.parent_layout,
    parent_scene: self.parent_scene,
    parent_a11y: self.parent_a11y,
    parent_focus: self.parent_focus,
    layout_slot: self.layout_slot,
    scene_slot: self.scene_slot,
    a11y_slot: self.a11y_slot,
    delegated_scroll_parent: delegated,
  }
}

///|
/// Registers an accessibility node owned by `scope` (defaulting to `self.owner`)
/// under `parent` (defaulting to `self.parent_a11y`).
pub fn ViewCtx::register_a11y(
  self : ViewCtx,
  options : @a11y.A11yNodeOptions,
  parent? : @a11y.A11yNodeId,
  index? : Int32,
  on_action? : (@a11y.A11yAction) -> Bool,
  scope? : @delta.OwnerScope,
) -> @a11y.A11yNodeId {
  let effective_parent = self.a11y_slot.effective_a11y_parent(self.parent_a11y)
  let resolved_parent = match parent {
    Some(p) => p
    None => effective_parent
  }
  let resolved_scope = match scope {
    Some(s) => s
    None => self.owner
  }
  let track_in_slot = parent is None &&
    index is None &&
    resolved_parent == effective_parent &&
    resolved_scope.is_alive() &&
    self.a11y_slot.alive
  let resolved_index : Int32? = if track_in_slot {
    Some(self.a11y_slot.prefix_count() + self.a11y_slot.leaf_count)
  } else {
    index
  }
  let aid = self.core.a11y.register_node(
    options,
    parent=resolved_parent,
    index?=resolved_index,
    on_action?,
    scope=resolved_scope,
  )
  if track_in_slot && aid.is_valid() {
    let core = self.core
    let leaf = self.a11y_slot.append_leaf(core, aid)
    resolved_scope.on_cleanup(() => {
      leaf.detach(core)
      core.release_a11y_slot_root(aid)
    })
  } else if aid.is_valid() && resolved_scope.is_alive() {
    let core = self.core
    resolved_scope.on_cleanup(() => core.release_a11y_slot_root(aid))
  }
  aid
}

///|
/// Binds a reactive accessibility `name` closure on `node` owned by `scope`.
pub fn ViewCtx::bind_a11y_name(
  self : ViewCtx,
  node : @a11y.A11yNodeId,
  getter : () -> String,
  scope? : @delta.OwnerScope,
) -> Unit {
  if !node.is_valid() {
    return
  }
  let owner = match scope {
    Some(s) => s
    None => self.owner
  }
  if !owner.is_alive() {
    return
  }
  let a11y = self.core.a11y
  ignore(
    owner.with_scope(() => {
      @delta.autorun_with_options(self.core.rt, scheduler=self.core.scheduler, _ctx => {
        ignore(a11y.set_name(node, getter()))
      })
    }),
  )
}

///|
/// Binds a reactive accessibility `value` closure on `node` owned by `scope`.
pub fn ViewCtx::bind_a11y_value(
  self : ViewCtx,
  node : @a11y.A11yNodeId,
  getter : () -> String,
  scope? : @delta.OwnerScope,
) -> Unit {
  if !node.is_valid() {
    return
  }
  let owner = match scope {
    Some(s) => s
    None => self.owner
  }
  if !owner.is_alive() {
    return
  }
  let a11y = self.core.a11y
  ignore(
    owner.with_scope(() => {
      @delta.autorun_with_options(self.core.rt, scheduler=self.core.scheduler, _ctx => {
        ignore(a11y.set_value(node, getter()))
      })
    }),
  )
}

///|
/// Returns the window's single authoritative `@widgets.CursorRegistry`.
pub fn ViewCtx::cursor_registry(self : ViewCtx) -> @widgets.CursorRegistry {
  self.core.cursors
}

///|
/// Returns the window's `@layout.LayoutEngine`.
pub fn ViewCtx::layout_engine(self : ViewCtx) -> @layout.LayoutEngine {
  self.core.layout
}

///|
/// Returns the window's `@locus.SceneGraph`.
pub fn ViewCtx::scene_graph(self : ViewCtx) -> @locus.SceneGraph {
  self.core.scene
}

///|
/// Returns the window's `@locus.PointerRouter`.
pub fn ViewCtx::pointer_router(self : ViewCtx) -> @locus.PointerRouter {
  self.core.router
}

///|
/// Returns the window's delegating `@layout.TextLayoutQuery` wrapper.
pub fn ViewCtx::text_layout_query(self : ViewCtx) -> &@layout.TextLayoutQuery {
  self.core.text_query
}

///|
/// Tracks a manually created text layout node for DPI scale-factor invalidation (`N-01`).
pub fn ViewCtx::track_text_node(
  self : ViewCtx,
  node : @layout.LayoutNodeId,
  scope? : @delta.OwnerScope,
) -> Unit {
  let owner = match scope {
    Some(s) => s
    None => self.owner
  }
  self.core.track_text_node(node, owner)
}

///|
/// Registers a `TextEditorView` on the window coordinator for keyboard/IME/clipboard
/// routing, DPI invalidation, `IBeam` cursor declaration, and non-redundant visual sync.
pub fn ViewCtx::register_editor(
  self : ViewCtx,
  focus_node : @focus.FocusId,
  view : @editor.TextEditorView,
  scope? : @delta.OwnerScope,
) -> Unit {
  let owner = match scope {
    Some(s) => s
    None => self.owner
  }
  self.core.register_editor(focus_node, view, owner)
}

///|
fn ViewCtx::register_editor_with_id(
  self : ViewCtx,
  focus_node : @focus.FocusId,
  view : @editor.TextEditorView,
  scope? : @delta.OwnerScope,
) -> Int32 {
  let owner = match scope {
    Some(s) => s
    None => self.owner
  }
  self.core.register_editor_with_id(focus_node, view, owner)
}

///|
/// Writes `text` to the window's system clipboard (or the in-memory clipboard
/// buffer when running under `VirtualHost` or before a native host attaches its
/// clipboard delegate).
///
/// Timing note: during initial `root(ctx)` mount, native hosts bind their
/// `NSPasteboard` / `CF_UNICODETEXT` clipboard vtable after `AppSession::new`
/// returns, so calls inside `root(ctx)` write to the in-memory clipboard buffer;
/// calls inside interactive event callbacks (`on_click`, `on_key`, `on_submit`,
/// etc.) route directly through the active host clipboard delegate.
///
/// Returns `false` if the window session is already disposed or if the active
/// host clipboard write callback declines the write (in which case the
/// in-memory clipboard buffer is left unchanged).
pub fn ViewCtx::write_clipboard(self : ViewCtx, text : String) -> Bool {
  self.core.write_clipboard(text)
}

///|
/// Reads UTF-8 text from the window's system clipboard (or the in-memory
/// clipboard buffer when running under `VirtualHost` or before a native host
/// attaches its clipboard delegate).
///
/// Timing note: during initial `root(ctx)` mount, native hosts bind their
/// `NSPasteboard` / `CF_UNICODETEXT` clipboard vtable after `AppSession::new`
/// returns, so calls inside `root(ctx)` read from the in-memory clipboard
/// buffer; calls inside interactive event callbacks read through the active
/// host clipboard delegate.
///
/// Returns `None` if the window session is already disposed or if the host
/// clipboard currently holds no readable text.
pub fn ViewCtx::read_clipboard(self : ViewCtx) -> String? {
  self.core.read_clipboard()
}

///|
/// Returns the window's current monotonic clock timestamp (in milliseconds).
pub fn ViewCtx::clock_ms(self : ViewCtx) -> Int64 {
  self.core.clock_ms
}

///|
/// Registers a manually constructed `@widgets.OverlayLayer` with this window's
/// monotonic clock so `AppSession::advance_clock` drives its tooltips and
/// `AppSession::has_active_timers_or_animations` tracks pending hover delays.
pub fn ViewCtx::register_overlay_layer(
  self : ViewCtx,
  layer : @widgets.OverlayLayer,
  scope? : @delta.OwnerScope,
) -> Unit {
  let owner = match scope {
    Some(s) => s
    None => layer.scope()
  }
  self.core.register_overlay_layer(layer, owner)
}

///|
/// Registers a manually constructed `@widgets.ScrollView` with this window's
/// monotonic animation loop so `AppSession::advance_clock` converges
/// `smooth_scroll = true` targets and `AppSession::has_active_timers_or_animations`
/// reports active smooth scrolling.
pub fn ViewCtx::register_scroll_view(
  self : ViewCtx,
  scroll_view : @widgets.ScrollView,
  scope? : @delta.OwnerScope,
) -> Unit {
  let owner = match scope {
    Some(s) => s
    None => scroll_view.scope()
  }
  self.core.register_scroll_view(scroll_view, owner)
}

///|
/// Registers a manually constructed `@widgets.Tooltip` directly with this
/// window's monotonic clock (useful when mounted on an `OverlayLayer` that was
/// not created via `@app.overlay_layer`).
pub fn ViewCtx::register_tooltip(
  self : ViewCtx,
  tooltip : @widgets.Tooltip,
  scope? : @delta.OwnerScope,
) -> Unit {
  let owner = match scope {
    Some(s) => s
    None => tooltip.scope()
  }
  self.core.register_tooltip(tooltip, owner)
}

///|
/// Runs `build` once inside a dedicated child `@delta.OwnerScope`.
/// Silently aborts if the parent scope is already disposing or dead.
pub fn ViewCtx::component(self : ViewCtx, build : (ViewCtx) -> Unit) -> Unit {
  match self.core.rt.try_create_child_scope(owner=self.owner) {
    Some(child_scope) => {
      let comp_layout = self.layout_slot.append_group(self.core)
      let comp_scene = self.scene_slot.append_group(self.core)
      let comp_a11y = self.a11y_slot.append_group(self.core)
      let comp_focus = register_focus_group(
        self.core,
        self.parent_focus,
        child_scope,
      )
      let core = self.core
      child_scope.on_cleanup(() => {
        comp_layout.detach(core)
        comp_scene.detach(core)
        comp_a11y.detach(core)
      })
      let child_ctx : ViewCtx = {
        core: self.core,
        owner: child_scope,
        parent_layout: self.parent_layout,
        parent_scene: self.parent_scene,
        parent_a11y: self.parent_a11y(),
        parent_focus: comp_focus,
        layout_slot: comp_layout,
        scene_slot: comp_scene,
        a11y_slot: comp_a11y,
        delegated_scroll_parent: self.delegated_scroll_parent,
      }
      self.core.rt.untrack(() => child_scope.with_scope(() => build(child_ctx)))
    }
    None => ()
  }
}

///|
/// Cascade (`..`) builder for a layout + scene container or solid box element.
pub struct BoxBuilder {
  priv core : AppCore
  priv scope : @delta.OwnerScope?
  priv layout_node : @layout.LayoutNodeId
  priv scene_node : @locus.SceneNodeId
  priv parent_a11y : @a11y.A11yNodeId
  priv a11y_node_ref : Ref[@a11y.A11yNodeId]
  priv a11y_id_ref : Ref[String]
  priv a11y_explicit_focus_node : Ref[Bool]
  priv a11y_explicit_action_mask : Ref[Bool]
  priv a11y_action_mask_ref : Ref[Int32]
  priv box_focus_group : @focus.FocusId
  priv focus_pointer_listener_ref : Ref[@locus.ListenerHandle]
  priv upgraded_container_visual : Ref[Bool]
  priv box_a11y_slot : TreeSlotNode[@a11y.A11yNodeId]
  priv a11y_leaf_ref : Ref[TreeSlotNode[@a11y.A11yNodeId]?]
  priv child_a11y_groups : Array[TreeSlotNode[@a11y.A11yNodeId]]
  priv delegated_scroll_parent : Bool
}

///|
/// Creates a Run-Once box element inside its own child `@delta.OwnerScope`.
pub fn box(ctx : ViewCtx) -> BoxBuilder {
  let a11y_node_ref = Ref(@a11y.A11yNodeId::none())
  let a11y_id_ref = Ref("")
  let a11y_explicit_focus_node = Ref(false)
  let a11y_explicit_action_mask = Ref(false)
  let a11y_action_mask_ref : Ref[Int32] = Ref(0)
  let a11y_leaf_ref : Ref[TreeSlotNode[@a11y.A11yNodeId]?] = Ref(None)
  let child_a11y_groups : Array[TreeSlotNode[@a11y.A11yNodeId]] = []
  let focus_pointer_listener_ref = Ref(@locus.ListenerHandle::none())
  let upgraded_container_visual = Ref(false)
  match ctx.core.rt.try_create_child_scope(owner=ctx.owner) {
    Some(scope) => {
      let scene_node = ctx.core.scene.create_node(
        visual=@locus.NodeVisual::container(),
        scope~,
      )
      ctx.attach_scene_node(scene_node, scope)
      let layout_node = ctx.core.layout.create_node(
        style=@layout.flex_column(),
        user_tag=scene_node.to_u64(),
        owner=scope,
      )
      ctx.attach_layout_node(layout_node, scope)
      let box_a11y_slot = ctx.a11y_slot.append_group(ctx.core)
      let box_focus_group = register_focus_group(
        ctx.core,
        ctx.parent_focus,
        scope,
      )
      let core_ref = ctx.core
      scope.on_cleanup(() => {
        if focus_pointer_listener_ref.val.is_valid() {
          ignore(core_ref.router.off(focus_pointer_listener_ref.val))
          focus_pointer_listener_ref.val = @locus.ListenerHandle::none()
        }
        core_ref.release_layout_slot_root(layout_node)
        core_ref.release_scene_slot_root(scene_node)
        if a11y_node_ref.val.is_valid() {
          core_ref.release_a11y_slot_root(a11y_node_ref.val)
        }
        for g in child_a11y_groups {
          g.detach(core_ref)
        }
        child_a11y_groups.clear()
        child_a11y_groups.shrink_to_fit()
        box_a11y_slot.detach(core_ref)
        a11y_leaf_ref.val = None
      })
      {
        core: ctx.core,
        scope: Some(scope),
        layout_node,
        scene_node,
        parent_a11y: ctx.parent_a11y(),
        a11y_node_ref,
        a11y_id_ref,
        a11y_explicit_focus_node,
        a11y_explicit_action_mask,
        a11y_action_mask_ref,
        box_focus_group,
        focus_pointer_listener_ref,
        upgraded_container_visual,
        box_a11y_slot,
        a11y_leaf_ref,
        child_a11y_groups,
        delegated_scroll_parent: ctx.delegated_scroll_parent,
      }
    }
    None =>
      {
        core: ctx.core,
        scope: None,
        layout_node: @layout.LayoutNodeId::invalid(),
        scene_node: @locus.SceneNodeId::none(),
        parent_a11y: ctx.parent_a11y(),
        a11y_node_ref,
        a11y_id_ref,
        a11y_explicit_focus_node,
        a11y_explicit_action_mask,
        a11y_action_mask_ref,
        box_focus_group: @focus.FocusId::none(),
        focus_pointer_listener_ref,
        upgraded_container_visual,
        box_a11y_slot: TreeSlotNode::new_dead(ctx.core),
        a11y_leaf_ref,
        child_a11y_groups,
        delegated_scroll_parent: ctx.delegated_scroll_parent,
      }
  }
}

///|
/// Sets a static `@layout.BoxStyle` on this box (detaching any prior `bind_style`).
pub fn BoxBuilder::style(self : BoxBuilder, s : @layout.BoxStyle) -> Unit {
  if self.layout_node.is_valid() {
    ignore(self.core.layout.unbind_style(self.layout_node))
    ignore(self.core.layout.set_style(self.layout_node, s))
  }
}

///|
/// Binds a reactive `@layout.BoxStyle` closure to this box (scheduled on the frame queue).
pub fn BoxBuilder::bind_style(
  self : BoxBuilder,
  getter : () -> @layout.BoxStyle,
) -> Unit {
  if self.layout_node.is_valid() {
    ignore(
      self.core.layout.bind_style(
        self.layout_node,
        scheduler=self.core.scheduler,
        getter,
      ),
    )
  }
}

///|
/// Sets a static `@locus.NodeVisual` on this box without touching `@layout`
/// (detaching any prior `bind_visual` / `bind_background`).
pub fn BoxBuilder::visual(self : BoxBuilder, v : @locus.NodeVisual) -> Unit {
  if self.scene_node.is_valid() {
    self.upgraded_container_visual.val = false
    ignore(self.core.scene.unbind_visual(self.scene_node))
    ignore(self.core.scene.set_visual(self.scene_node, v))
  }
}

///|
/// Binds a reactive `@locus.NodeVisual` closure directly to `@locus.SceneGraph`
/// (zero layout invalidation or text remeasurement on visual-only updates).
pub fn BoxBuilder::bind_visual(
  self : BoxBuilder,
  getter : () -> @locus.NodeVisual,
) -> Unit {
  match self.scope {
    Some(scope) if self.scene_node.is_valid() => {
      self.upgraded_container_visual.val = false
      ignore(
        self.core.scene.bind_visual(
          self.scene_node,
          getter,
          scheduler=self.core.scheduler,
          scope~,
        ),
      )
    }
    _ => ()
  }
}

///|
/// Convenience method to set a solid background visual on this box.
pub fn BoxBuilder::background(
  self : BoxBuilder,
  color : @locus.Color,
  radii? : @locus.CornerRadii,
  stroke? : @locus.StrokeStyle?,
) -> Unit {
  self.visual(
    @locus.NodeVisual::from_box(@locus.BoxVisual::solid(color, radii?, stroke?)),
  )
}

///|
/// Convenience method to bind a reactive solid background color without triggering layout.
pub fn BoxBuilder::bind_background(
  self : BoxBuilder,
  getter : () -> @locus.Color,
  radii? : @locus.CornerRadii,
  stroke? : @locus.StrokeStyle?,
) -> Unit {
  self.bind_visual(() => {
    @locus.NodeVisual::from_box(
      @locus.BoxVisual::solid(getter(), radii?, stroke?),
    )
  })
}

///|
/// Declares the native OS cursor shown when the pointer hovers over this box.
pub fn BoxBuilder::cursor(self : BoxBuilder, cursor : @wire.CursorKind) -> Unit {
  match self.scope {
    Some(scope) if self.scene_node.is_valid() =>
      self.core.set_node_cursor(self.scene_node, cursor, scope)
    _ => ()
  }
}

///|
/// Attaches a scope-owned pointer listener to this box's scene node.
pub fn BoxBuilder::on_pointer(
  self : BoxBuilder,
  kind : @locus.PointerEventKind,
  handler : (@locus.PointerEventContext) -> Unit,
) -> Unit {
  match self.scope {
    Some(scope) if self.scene_node.is_valid() =>
      ignore(self.core.router.on(self.scene_node, kind, handler, scope~))
    _ => ()
  }
}

///|
/// Declares an accessibility semantics node bound to this box's scene node and scope.
/// Works equivalently whether called before or after `..children(...)`: any child
/// accessibility nodes (including dynamic slots and pass-through boxes) mounted via
/// `..children(...)` are parented under this box's accessibility node in exact order.
///
/// When `focus_node` is omitted and this box is marked `..focusable(true)` (in
/// either call order), the box's container focus group is bound automatically.
/// When `action_mask` is omitted and the resolved `focus_node` is live and
/// intrinsically focusable, `@a11y.A11Y_ACTION_MASK_FOCUS` is merged
/// automatically. Passing an explicit `focus_node` or `action_mask` (including
/// `0`) strictly overrides the automatic synchronization.
pub fn BoxBuilder::a11y(
  self : BoxBuilder,
  role~ : @a11y.A11yRole = @a11y.A11yRole::Group,
  name~ : String = "",
  value~ : String = "",
  state_flags~ : Int32 = 0,
  action_mask? : Int32,
  focus_node? : @focus.FocusId,
  is_modal~ : Bool = false,
  on_action? : (@a11y.A11yAction) -> Bool,
) -> Unit {
  match self.scope {
    Some(scope) if scope.is_alive() && self.scene_node.is_valid() => {
      let prev_aid = self.a11y_node_ref.val
      match self.a11y_leaf_ref.val {
        Some(prev_leaf) => {
          prev_leaf.detach(self.core)
          self.a11y_leaf_ref.val = None
        }
        None => ()
      }
      let resolved_parent = self.box_a11y_slot.effective_a11y_parent(
        self.parent_a11y,
      )
      let idx = if self.box_a11y_slot.alive {
        Some(self.box_a11y_slot.prefix_count())
      } else {
        None
      }
      let explicit_focus_node = focus_node is Some(_)
      let explicit_action_mask = action_mask is Some(_)
      self.a11y_explicit_focus_node.val = explicit_focus_node
      self.a11y_explicit_action_mask.val = explicit_action_mask
      let effective_focus_node : @focus.FocusId? = match focus_node {
        Some(fid) => Some(fid)
        None =>
          if self.box_focus_group.is_valid() &&
            self.core.focus.is_intrinsically_focusable(self.box_focus_group) {
            Some(self.box_focus_group)
          } else {
            None
          }
      }
      let resolved_action_mask = match action_mask {
        Some(mask) => mask
        None =>
          match effective_focus_node {
            Some(fid) if fid.is_valid() &&
              self.core.focus.is_intrinsically_focusable(fid) =>
              @a11y.A11Y_ACTION_MASK_FOCUS
            _ => 0
          }
      }
      self.a11y_action_mask_ref.val = resolved_action_mask
      let aid = self.core.a11y.register_node(
        @a11y.A11yNodeOptions::new(
          role,
          name~,
          value~,
          state_flags~,
          action_mask=resolved_action_mask,
          scene_node=self.scene_node,
          focus_node?=effective_focus_node,
          is_modal~,
          identifier=self.a11y_id_ref.val,
        ),
        parent=resolved_parent,
        index?=idx,
        on_action?,
      )
      self.a11y_node_ref.val = aid
      if aid.is_valid() {
        if self.box_a11y_slot.alive {
          let leaf = self.box_a11y_slot.append_leaf(self.core, aid)
          self.a11y_leaf_ref.val = Some(leaf)
        }
        let mut has_live_child_group = false
        for g in self.child_a11y_groups {
          if g.alive {
            has_live_child_group = true
            break
          }
        }
        if has_live_child_group {
          let new_root = self.core.a11y_slot_root_for(aid)
          let leaves : Array[@a11y.A11yNodeId] = []
          for g in self.child_a11y_groups {
            if g.alive {
              g.reparent_group(self.core, new_root)
              g.collect_leaves(leaves)
            }
          }
          for child_aid in leaves {
            if self.core.a11y.is_alive(child_aid) && child_aid != aid {
              ignore(self.core.a11y.reparent_node(child_aid, aid))
            }
          }
        }
        let a11y = self.core.a11y
        scope.on_cleanup(() => ignore(a11y.unregister_node(aid)))
      }
      if prev_aid.is_valid() && prev_aid != aid {
        self.core.release_a11y_slot_root(prev_aid)
        ignore(self.core.a11y.unregister_node(prev_aid))
      }
    }
    _ => ()
  }
}

///|
/// Sets a stable accessibility identifier (`a11y_id`) on this box's accessibility
/// node. Works whether called before or after `.a11y(...)`; if called with a
/// non-empty identifier before `.a11y(...)`, registers a default `Group` a11y node.
pub fn BoxBuilder::a11y_id(self : BoxBuilder, id : String) -> BoxBuilder {
  self.a11y_id_ref.val = id
  if self.a11y_node_ref.val.is_valid() {
    ignore(self.core.a11y.set_identifier(self.a11y_node_ref.val, id))
  } else if id.length() > 0 {
    self.a11y()
  }
  self
}

///|
/// Returns the accessibility node registered on this box, or `A11yNodeId::none()`.
pub fn BoxBuilder::a11y_node(self : BoxBuilder) -> @a11y.A11yNodeId {
  self.a11y_node_ref.val
}

///|
/// Populates child components inside this box (executed Run-Once).
pub fn BoxBuilder::children(
  self : BoxBuilder,
  build : (ViewCtx) -> Unit,
) -> Unit {
  match self.scope {
    Some(scope) if scope.is_alive() &&
      self.layout_node.is_valid() &&
      self.scene_node.is_valid() => {
      let core = self.core
      let inner_layout_group = core
        .layout_slot_root_for(self.layout_node)
        .append_group(core)
      let inner_scene_group = core
        .scene_slot_root_for(self.scene_node)
        .append_group(core)
      let (next_parent_a11y, next_a11y_slot) = if self.a11y_node_ref.val.is_valid() {
        let g = core
          .a11y_slot_root_for(self.a11y_node_ref.val)
          .append_group(core)
        (self.a11y_node_ref.val, g)
      } else {
        let live_parent = self.box_a11y_slot.effective_a11y_parent(
          self.parent_a11y,
        )
        let g = self.box_a11y_slot.append_group(core)
        (live_parent, g)
      }
      self.child_a11y_groups.push(next_a11y_slot)
      scope.on_cleanup(() => {
        inner_layout_group.detach(core)
        inner_scene_group.detach(core)
        next_a11y_slot.detach(core)
      })
      let child_ctx : ViewCtx = {
        core,
        owner: scope,
        parent_layout: self.layout_node,
        parent_scene: self.scene_node,
        parent_a11y: next_parent_a11y,
        parent_focus: self.box_focus_group,
        layout_slot: inner_layout_group,
        scene_slot: inner_scene_group,
        a11y_slot: next_a11y_slot,
        delegated_scroll_parent: self.delegated_scroll_parent,
      }
      core.rt.untrack(() => scope.with_scope(() => build(child_ctx)))
    }
    _ => ()
  }
}

///|
/// Returns this box's container `@focus.FocusId` (the focus parent for all
/// descendants mounted inside `..children(...)`).
pub fn BoxBuilder::focus_group(self : BoxBuilder) -> @focus.FocusId {
  self.box_focus_group
}

///|
/// Configures whether this box's container focus group can receive keyboard
/// focus (e.g. `..focusable(true)..tab_index(-1)` for panel containers that
/// stay out of the `Tab` ring while catching background clicks and
/// `NodeRemoved` ancestor focus fallback).
pub fn BoxBuilder::focusable(self : BoxBuilder, enabled : Bool) -> Unit {
  match self.scope {
    Some(scope) if scope.is_alive() &&
      self.box_focus_group.is_valid() &&
      self.scene_node.is_valid() => {
      ignore(self.core.focus.set_focusable(self.box_focus_group, enabled))
      if self.a11y_node_ref.val.is_valid() {
        let aid = self.a11y_node_ref.val
        if !self.a11y_explicit_focus_node.val {
          let next_focus = if enabled {
            Some(self.box_focus_group)
          } else {
            None
          }
          ignore(self.core.a11y.set_focus_node(aid, next_focus))
          if !self.a11y_explicit_action_mask.val {
            let next_mask = if enabled {
              self.a11y_action_mask_ref.val | @a11y.A11Y_ACTION_MASK_FOCUS
            } else {
              self.a11y_action_mask_ref.val &
              @a11y.A11Y_ACTION_MASK_FOCUS.lnot()
            }
            self.a11y_action_mask_ref.val = next_mask
            ignore(self.core.a11y.set_action_mask(aid, next_mask))
          }
        }
      }
      if enabled {
        match self.core.scene.visual(self.scene_node) {
          Some(vis) =>
            match vis.kind() {
              Container => {
                ignore(
                  self.core.scene.set_visual(
                    self.scene_node,
                    @locus.NodeVisual::from_box(
                      @locus.BoxVisual::solid(@locus.Color::transparent()),
                      opacity=vis.opacity(),
                      blend_mode=vis.blend_mode(),
                      clip=vis.clip(),
                      pointer_events=vis.pointer_events(),
                    ),
                  ),
                )
                self.upgraded_container_visual.val = true
              }
              _ => ()
            }
          None => ()
        }
        ignore(
          self.core.focus.set_scene_node(
            self.box_focus_group,
            Some(self.scene_node),
          ),
        )
        if !self.focus_pointer_listener_ref.val.is_valid() {
          let core = self.core
          let box_scene = self.scene_node
          let box_focus = self.box_focus_group
          let handle = core.router.on(
            box_scene,
            @locus.PointerEventKind::Down,
            ev => {
              if ev.event().button() != @locus.MouseButton::Left {
                return
              }
              let already_in_box_subtree = match core.focus.focused() {
                Some(cf) =>
                  cf != box_focus && core.focus.is_in_subtree(cf, box_focus)
                None => false
              }
              let mut skip_box_focus = false
              if already_in_box_subtree {
                let mut cur : @locus.SceneNodeId? = Some(ev.event().target())
                while cur is Some(sn) && sn != box_scene {
                  match core.focus.find_by_scene_node(sn) {
                    Some(fid) if fid != box_focus &&
                      core.focus.is_effectively_focusable(fid) => {
                      skip_box_focus = true
                      break
                    }
                    _ => ()
                  }
                  if core.router.listener_count(sn) > 0 &&
                    !core.is_passive_scroll_root_scene(sn) {
                    skip_box_focus = true
                    break
                  }
                  cur = core.scene.parent(sn)
                }
              }
              if !skip_box_focus {
                ignore(core.focus.focus(box_focus))
              }
            },
            scope~,
          )
          self.focus_pointer_listener_ref.val = handle
        }
      } else {
        if self.upgraded_container_visual.val {
          self.upgraded_container_visual.val = false
          match self.core.scene.visual(self.scene_node) {
            Some(vis) =>
              ignore(
                self.core.scene.set_visual(
                  self.scene_node,
                  @locus.NodeVisual::container(
                    opacity=vis.opacity(),
                    blend_mode=vis.blend_mode(),
                    clip=vis.clip(),
                    pointer_events=vis.pointer_events(),
                  ),
                ),
              )
            None => ()
          }
        }
        ignore(self.core.focus.set_scene_node(self.box_focus_group, None))
        if self.focus_pointer_listener_ref.val.is_valid() {
          ignore(self.core.router.off(self.focus_pointer_listener_ref.val))
          self.focus_pointer_listener_ref.val = @locus.ListenerHandle::none()
        }
      }
    }
    _ => ()
  }
}

///|
/// Sets the `tab_index` of this box's container focus group (`-1` excludes the
/// container from `Tab`/`Shift+Tab` ring navigation while preserving
/// programmatic focus, background click focus, and `NodeRemoved` fallback).
pub fn BoxBuilder::tab_index(self : BoxBuilder, index : Int32) -> Unit {
  if self.box_focus_group.is_valid() {
    ignore(self.core.focus.set_tab_index(self.box_focus_group, index))
  }
}

///|
/// Returns this box's underlying `@layout.LayoutNodeId`.
pub fn BoxBuilder::layout_node(self : BoxBuilder) -> @layout.LayoutNodeId {
  self.layout_node
}

///|
/// Returns this box's underlying `@locus.SceneNodeId`.
pub fn BoxBuilder::scene_node(self : BoxBuilder) -> @locus.SceneNodeId {
  self.scene_node
}

///|
/// Terminates a cascade (`..`) builder chain as `Unit` without `ignore(...)` warnings.
pub fn BoxBuilder::mount(self : BoxBuilder) -> Unit {
  ignore(self)
}

///|
/// Explicitly returns this `BoxBuilder` handle at the end of a cascade (`..`) chain.
pub fn BoxBuilder::handle(self : BoxBuilder) -> BoxBuilder {
  self
}

///|
priv enum TextColorSource {
  Static(@locus.Color)
  Reactive(() -> @locus.Color)
}

///|
/// Cascade (`..`) builder for a reactive or static text label element.
pub struct TextBuilder {
  priv core : AppCore
  priv scope : @delta.OwnerScope?
  priv layout_node : @layout.LayoutNodeId
  priv scene_node : @locus.SceneNodeId
  priv parent_a11y : @a11y.A11yNodeId
  priv a11y_node_ref : Ref[@a11y.A11yNodeId]
  priv a11y_id_ref : Ref[String]
  priv a11y_effect : Ref[@delta.EffectHandle?]
  priv text_a11y_slot : TreeSlotNode[@a11y.A11yNodeId]
  priv a11y_leaf_ref : Ref[TreeSlotNode[@a11y.A11yNodeId]?]
  priv content_fn : @delta.ScopedCell[() -> String]
  priv text_style_ref : Ref[@layout.TextStyle]
  priv color_source : Ref[TextColorSource]
  priv pointer_events_ref : Ref[@locus.PointerEvents]
}

///|
fn TextBuilder::sync_visual(self : TextBuilder) -> Unit {
  if !self.scene_node.is_valid() {
    return
  }
  let pe_ref = self.pointer_events_ref
  match self.color_source.val {
    Static(c) => {
      ignore(self.core.scene.unbind_visual(self.scene_node))
      ignore(
        self.core.scene.set_visual(
          self.scene_node,
          @locus.NodeVisual::from_text_run(
            @locus.TextRunVisual::new(c),
            pointer_events=pe_ref.val,
          ),
        ),
      )
    }
    Reactive(_) =>
      match self.scope {
        Some(scope) if scope.is_alive() => {
          let cs_ref = self.color_source
          ignore(
            self.core.scene.bind_visual(
              self.scene_node,
              () => {
                let c = match cs_ref.val {
                  Static(col) => col
                  Reactive(getter) => getter()
                }
                @locus.NodeVisual::from_text_run(
                  @locus.TextRunVisual::new(c),
                  pointer_events=pe_ref.val,
                )
              },
              scheduler=self.core.scheduler,
              scope~,
            ),
          )
        }
        _ => ()
      }
  }
}

///|
/// Creates a Run-Once reactive text label element inside its own child `@delta.OwnerScope`.
pub fn text(
  ctx : ViewCtx,
  content : () -> String,
  text_style? : @layout.TextStyle,
  color? : @locus.Color,
) -> TextBuilder {
  let resolved_style = match text_style {
    Some(ts) => ts
    None => @layout.TextStyle::default()
  }
  let resolved_color = match color {
    Some(c) => c
    None => @locus.Color::from_rgb8(24, 28, 36)
  }
  let text_style_ref = Ref(resolved_style)
  let color_source : Ref[TextColorSource] = Ref(
    TextColorSource::Static(resolved_color),
  )
  let pointer_events_ref = Ref(@locus.PointerEvents::Auto)
  let a11y_id_ref = Ref("")
  let a11y_effect : Ref[@delta.EffectHandle?] = Ref(None)
  let a11y_leaf_ref : Ref[TreeSlotNode[@a11y.A11yNodeId]?] = Ref(None)
  match ctx.core.rt.try_create_child_scope(owner=ctx.owner) {
    Some(scope) => {
      let content_fn = @delta.ScopedCell::new(
        ctx.core.rt,
        content,
        owner=scope,
      )
      let core_ref = ctx.core
      let text_a11y_slot = ctx.a11y_slot.append_group(core_ref)
      scope.on_cleanup(() => {
        a11y_effect.val = None
        color_source.val = TextColorSource::Static(resolved_color)
        text_a11y_slot.detach(core_ref)
        a11y_leaf_ref.val = None
      })
      let scene_node = ctx.core.scene.create_node(
        visual=@locus.NodeVisual::from_text_run(
          @locus.TextRunVisual::new(resolved_color),
        ),
        scope~,
      )
      ctx.attach_scene_node(scene_node, scope)
      let layout_node = ctx.core.layout.create_text_node(
        "",
        text_style=resolved_style,
        user_tag=scene_node.to_u64(),
        owner=scope,
      )
      ctx.core.track_text_node(layout_node, scope)
      ctx.attach_layout_node(layout_node, scope)
      ignore(
        ctx.core.layout.bind_text(layout_node, scheduler=ctx.core.scheduler, () => {
          match content_fn.get() {
            Some(f) => (f(), text_style_ref.val)
            None => ("", text_style_ref.val)
          }
        }),
      )
      {
        core: ctx.core,
        scope: Some(scope),
        layout_node,
        scene_node,
        parent_a11y: ctx.parent_a11y,
        a11y_node_ref: Ref(@a11y.A11yNodeId::none()),
        a11y_id_ref,
        a11y_effect,
        text_a11y_slot,
        a11y_leaf_ref,
        content_fn,
        text_style_ref,
        color_source,
        pointer_events_ref,
      }
    }
    None =>
      {
        core: ctx.core,
        scope: None,
        layout_node: @layout.LayoutNodeId::invalid(),
        scene_node: @locus.SceneNodeId::none(),
        parent_a11y: ctx.parent_a11y,
        a11y_node_ref: Ref(@a11y.A11yNodeId::none()),
        a11y_id_ref,
        a11y_effect: Ref(None),
        text_a11y_slot: TreeSlotNode::new_dead(ctx.core),
        a11y_leaf_ref,
        content_fn: @delta.ScopedCell::empty(ctx.core.rt, owner=ctx.owner),
        text_style_ref,
        color_source,
        pointer_events_ref,
      }
  }
}

///|
/// Creates a Run-Once static text label element.
pub fn static_text(
  ctx : ViewCtx,
  value : String,
  text_style? : @layout.TextStyle,
  color? : @locus.Color,
) -> TextBuilder {
  text(ctx, () => value, text_style?, color?)
}

///|
/// Sets the text box's `@layout.BoxStyle` (detaching any prior `bind_style`).
pub fn TextBuilder::style(self : TextBuilder, s : @layout.BoxStyle) -> Unit {
  if self.layout_node.is_valid() {
    ignore(self.core.layout.unbind_style(self.layout_node))
    ignore(self.core.layout.set_style(self.layout_node, s))
  }
}

///|
/// Binds a reactive `@layout.BoxStyle` closure on this text element.
pub fn TextBuilder::bind_style(
  self : TextBuilder,
  getter : () -> @layout.BoxStyle,
) -> Unit {
  if self.layout_node.is_valid() {
    ignore(
      self.core.layout.bind_style(
        self.layout_node,
        scheduler=self.core.scheduler,
        getter,
      ),
    )
  }
}

///|
/// Updates the `@layout.TextStyle` used to shape and measure this text element.
pub fn TextBuilder::text_style(
  self : TextBuilder,
  ts : @layout.TextStyle,
) -> Unit {
  self.text_style_ref.val = ts
  match self.scope {
    Some(scope) if scope.is_alive() && self.layout_node.is_valid() => {
      let content_ref = self.content_fn
      let ts_ref = self.text_style_ref
      ignore(
        self.core.layout.bind_text(
          self.layout_node,
          scheduler=self.core.scheduler,
          () => {
            match content_ref.get() {
              Some(f) => (f(), ts_ref.val)
              None => ("", ts_ref.val)
            }
          },
        ),
      )
    }
    _ => ()
  }
}

///|
/// Sets a static text foreground color without touching `@layout`
/// (detaching any prior `bind_color`).
pub fn TextBuilder::color(self : TextBuilder, c : @locus.Color) -> Unit {
  self.color_source.val = TextColorSource::Static(c)
  self.sync_visual()
}

///|
/// Binds a reactive text foreground color directly to `@locus.SceneGraph` without touching `@layout`.
pub fn TextBuilder::bind_color(
  self : TextBuilder,
  getter : () -> @locus.Color,
) -> Unit {
  match self.scope {
    Some(scope) if scope.is_alive() => {
      self.color_source.val = TextColorSource::Reactive(getter)
      self.sync_visual()
    }
    _ => ()
  }
}

///|
/// Configures hit-test participation for this text element (e.g. `PointerEvents::None` inside buttons)
/// while preserving whichever static or reactive color source is active.
pub fn TextBuilder::pointer_events(
  self : TextBuilder,
  pe : @locus.PointerEvents,
) -> Unit {
  self.pointer_events_ref.val = pe
  self.sync_visual()
}

///|
/// Declares an accessibility semantics node bound to this text element's scene node
/// and optionally tracks its reactive text content as `value`.
pub fn TextBuilder::a11y(
  self : TextBuilder,
  role~ : @a11y.A11yRole = @a11y.A11yRole::Group,
  name~ : String = "",
  bind_value~ : Bool = true,
) -> Unit {
  match self.scope {
    Some(scope) if scope.is_alive() && self.scene_node.is_valid() => {
      match self.a11y_effect.val {
        Some(eff) => {
          eff.dispose()
          self.a11y_effect.val = None
        }
        None => ()
      }
      match self.a11y_leaf_ref.val {
        Some(prev_leaf) => {
          prev_leaf.detach(self.core)
          self.a11y_leaf_ref.val = None
        }
        None => ()
      }
      if self.a11y_node_ref.val.is_valid() {
        self.core.release_a11y_slot_root(self.a11y_node_ref.val)
        ignore(self.core.a11y.unregister_node(self.a11y_node_ref.val))
      }
      let resolved_parent = self.text_a11y_slot.effective_a11y_parent(
        self.parent_a11y,
      )
      let idx = if self.text_a11y_slot.alive {
        Some(
          self.text_a11y_slot.prefix_count() + self.text_a11y_slot.leaf_count,
        )
      } else {
        None
      }
      let aid = self.core.a11y.register_node(
        @a11y.A11yNodeOptions::new(
          role,
          name~,
          scene_node=self.scene_node,
          identifier=self.a11y_id_ref.val,
        ),
        parent=resolved_parent,
        index?=idx,
      )
      self.a11y_node_ref.val = aid
      if aid.is_valid() {
        if self.text_a11y_slot.alive {
          let leaf = self.text_a11y_slot.append_leaf(self.core, aid)
          self.a11y_leaf_ref.val = Some(leaf)
        }
        let core_ref = self.core
        let a11y = core_ref.a11y
        scope.on_cleanup(() => {
          core_ref.release_a11y_slot_root(aid)
          ignore(a11y.unregister_node(aid))
        })
        if bind_value {
          let content_ref = self.content_fn
          let eff = scope.with_scope(() => {
            @delta.autorun_with_options(
              self.core.rt,
              scheduler=self.core.scheduler,
              _ctx => {
                match content_ref.get() {
                  Some(f) => ignore(a11y.set_value(aid, f()))
                  None => ()
                }
              },
            )
          })
          self.a11y_effect.val = Some(eff)
        }
      }
    }
    _ => ()
  }
}

///|
/// Sets a stable accessibility identifier (`a11y_id`) on this text element's
/// accessibility node. Works whether called before or after `.a11y(...)`; if
/// called with a non-empty identifier before `.a11y(...)`, registers a default
/// text accessibility node.
pub fn TextBuilder::a11y_id(self : TextBuilder, id : String) -> TextBuilder {
  self.a11y_id_ref.val = id
  if self.a11y_node_ref.val.is_valid() {
    ignore(self.core.a11y.set_identifier(self.a11y_node_ref.val, id))
  } else if id.length() > 0 {
    self.a11y()
  }
  self
}

///|
/// Returns the accessibility node registered on this text element, or `A11yNodeId::none()`.
pub fn TextBuilder::a11y_node(self : TextBuilder) -> @a11y.A11yNodeId {
  self.a11y_node_ref.val
}

///|
/// Returns this text element's underlying `@layout.LayoutNodeId`.
pub fn TextBuilder::layout_node(self : TextBuilder) -> @layout.LayoutNodeId {
  self.layout_node
}

///|
/// Returns this text element's underlying `@locus.SceneNodeId`.
pub fn TextBuilder::scene_node(self : TextBuilder) -> @locus.SceneNodeId {
  self.scene_node
}

///|
/// Terminates a cascade (`..`) builder chain as `Unit` without `ignore(...)` warnings.
pub fn TextBuilder::mount(self : TextBuilder) -> Unit {
  ignore(self)
}

///|
/// Explicitly returns this `TextBuilder` handle at the end of a cascade (`..`) chain.
pub fn TextBuilder::handle(self : TextBuilder) -> TextBuilder {
  self
}

///|
/// Cascade (`..`) builder for an interactive desktop button with hover/pressed
/// visual states, `PointingHand` cursor declaration, and zero-relayout visual updates.
pub struct ButtonBuilder {
  priv core : AppCore
  priv scope : @delta.OwnerScope?
  priv layout_node : @layout.LayoutNodeId
  priv scene_node : @locus.SceneNodeId
  priv parent_a11y : @a11y.A11yNodeId
  priv parent_focus : @focus.FocusId
  priv a11y_node_ref : Ref[@a11y.A11yNodeId]
  priv a11y_id_ref : Ref[String]
  priv a11y_effect : Ref[@delta.EffectHandle?]
  priv a11y_action_mask_ref : Ref[Int32]
  priv button_a11y_slot : TreeSlotNode[@a11y.A11yNodeId]
  priv a11y_leaf_ref : Ref[TreeSlotNode[@a11y.A11yNodeId]?]
  priv focus_node_ref : Ref[@focus.FocusId]
  priv focus_key_listener_ref : Ref[@focus.KeyListenerId]
  priv label_fn : @delta.ScopedCell[() -> String]
  priv label_builder : TextBuilder
  priv hovered : @delta.Atom[Bool]
  priv pressed : @delta.Atom[Bool]
  priv disabled_state : @delta.Atom[Bool]
  priv disabled_fn : @delta.ScopedCell[() -> Bool]
  priv disabled_effect : Ref[@delta.EffectHandle?]
  priv normal_color : Ref[@locus.Color]
  priv normal_color_fn : @delta.ScopedCell[() -> @locus.Color]
  priv hover_color : Ref[@locus.Color]
  priv hover_color_fn : @delta.ScopedCell[() -> @locus.Color]
  priv pressed_color : Ref[@locus.Color]
  priv pressed_color_fn : @delta.ScopedCell[() -> @locus.Color]
  priv disabled_color : Ref[@locus.Color]
  priv disabled_color_fn : @delta.ScopedCell[() -> @locus.Color]
  priv enabled_cursor : Ref[@wire.CursorKind]
  priv radii_ref : Ref[@locus.CornerRadii]
  priv stroke_ref : Ref[@locus.StrokeStyle?]
  priv clip_enabled_ref : Ref[Bool]
  priv post_layout_clip_registered : Ref[Bool]
  priv focus_on_click_ref : Ref[Bool]
  priv click_handler : @delta.ScopedAction
}

///|
fn desired_button_clip(
  scene : @locus.SceneGraph,
  scene_node : @locus.SceneNodeId,
  clip_enabled : Bool,
  radii : @locus.CornerRadii,
) -> @locus.ClipShape {
  if !clip_enabled || !scene_node.is_valid() {
    return @locus.ClipShape::none()
  }
  match scene.rect(scene_node) {
    Some(r) if r.width() > 0.0 &&
      r.height() > 0.0 &&
      !r.width().is_inf() &&
      !r.height().is_inf() => {
      let local_rect = @locus.Rect::new(0.0, 0.0, r.width(), r.height())
      if !radii.is_zero() {
        @locus.ClipShape::rounded_rect(
          @locus.RoundedRect::new(local_rect, radii),
        )
      } else {
        @locus.ClipShape::rect(local_rect)
      }
    }
    _ => @locus.ClipShape::none()
  }
}

///|
fn sync_button_clip(
  scene : @locus.SceneGraph,
  scene_node : @locus.SceneNodeId,
  clip_enabled : Bool,
  radii : @locus.CornerRadii,
) -> Unit {
  if !scene_node.is_valid() {
    return
  }
  match scene.visual(scene_node) {
    Some(current_visual) => {
      let desired = desired_button_clip(scene, scene_node, clip_enabled, radii)
      if current_visual.clip() != desired {
        ignore(scene.set_visual(scene_node, current_visual.with_clip(desired)))
      }
    }
    None => ()
  }
}

///|
fn ButtonBuilder::install_visual_binding(self : ButtonBuilder) -> Unit {
  match self.scope {
    Some(scope) if scope.is_alive() && self.scene_node.is_valid() => {
      let scene = self.core.scene
      let scene_node = self.scene_node
      let hovered = self.hovered
      let pressed = self.pressed
      let disabled_atom = self.disabled_state
      let normal_c = self.normal_color
      let normal_fn = self.normal_color_fn
      let hover_c = self.hover_color
      let hover_fn = self.hover_color_fn
      let pressed_c = self.pressed_color
      let pressed_fn = self.pressed_color_fn
      let disabled_c = self.disabled_color
      let disabled_fn = self.disabled_color_fn
      let radii = self.radii_ref
      let stroke = self.stroke_ref
      let clip_enabled = self.clip_enabled_ref
      ignore(
        scene.bind_visual(
          scene_node,
          () => {
            let is_disabled = disabled_atom.get()
            let is_pressed = pressed.get()
            let is_hovered = hovered.get()
            let fill_color = if is_disabled {
              match disabled_fn.get() {
                Some(f) => f()
                None => disabled_c.val
              }
            } else if is_pressed {
              match pressed_fn.get() {
                Some(f) => f()
                None => pressed_c.val
              }
            } else if is_hovered {
              match hover_fn.get() {
                Some(f) => f()
                None => hover_c.val
              }
            } else {
              match normal_fn.get() {
                Some(f) => f()
                None => normal_c.val
              }
            }
            @locus.NodeVisual::from_box(
              @locus.BoxVisual::solid(
                fill_color,
                radii=radii.val,
                stroke=stroke.val,
              ),
              clip=desired_button_clip(
                scene,
                scene_node,
                clip_enabled.val,
                radii.val,
              ),
            )
          },
          scheduler=self.core.scheduler,
          scope~,
        ),
      )
    }
    _ => ()
  }
}

///|
fn apply_button_disabled_state(
  core : AppCore,
  scene_node : @locus.SceneNodeId,
  disabled_state : @delta.Atom[Bool],
  hovered : @delta.Atom[Bool],
  pressed : @delta.Atom[Bool],
  enabled_cursor : Ref[@wire.CursorKind],
  focus_node_ref : Ref[@focus.FocusId],
  a11y_node_ref : Ref[@a11y.A11yNodeId],
  is_disabled : Bool,
) -> Unit {
  if disabled_state.peek() != is_disabled {
    disabled_state.set(is_disabled)
  }
  if is_disabled {
    if hovered.peek() {
      hovered.set(false)
    }
    if pressed.peek() {
      pressed.set(false)
    }
  } else if scene_node.is_valid() {
    let mut still_hovered = false
    for node in core.router.hover_path(core.active_pointer_id) {
      if node == scene_node {
        still_hovered = true
        break
      }
    }
    if still_hovered && !hovered.peek() {
      hovered.set(true)
    }
  }
  if scene_node.is_valid() {
    let target_cursor = if is_disabled {
      @wire.CursorKind::Arrow
    } else {
      enabled_cursor.val
    }
    if core.cursors.cursor_for_node(scene_node) != Some(target_cursor) {
      ignore(core.cursors.set_cursor(scene_node, target_cursor))
    }
  }
  if focus_node_ref.val.is_valid() {
    ignore(core.focus.set_enabled(focus_node_ref.val, !is_disabled))
  }
  if a11y_node_ref.val.is_valid() {
    ignore(core.a11y.set_disabled(a11y_node_ref.val, is_disabled))
  }
}

///|
/// Creates a Run-Once interactive button with reactive label, hover/pressed/disabled
/// visual states, optional keyboard focus activation, and default `PointingHand`
/// cursor inside an isolated `@delta.OwnerScope`.
pub fn button(
  ctx : ViewCtx,
  label : () -> String,
  text_style? : @layout.TextStyle,
) -> ButtonBuilder {
  let default_normal = @locus.Color::from_rgb8(37, 99, 235)
  let default_hover = @locus.Color::from_rgb8(59, 130, 246)
  let default_pressed = @locus.Color::from_rgb8(29, 78, 216)
  let default_disabled = @locus.Color::from_rgb8(148, 163, 184)
  let normal_color = Ref(default_normal)
  let hover_color = Ref(default_hover)
  let pressed_color = Ref(default_pressed)
  let disabled_color = Ref(default_disabled)
  let enabled_cursor = Ref(@wire.CursorKind::PointingHand)
  let radii_ref = Ref(@locus.CornerRadii::uniform(6.0))
  let stroke_ref : Ref[@locus.StrokeStyle?] = Ref(None)
  let clip_enabled_ref = Ref(false)
  let post_layout_clip_registered = Ref(false)
  let disabled_effect : Ref[@delta.EffectHandle?] = Ref(None)
  let a11y_id_ref = Ref("")
  let a11y_effect : Ref[@delta.EffectHandle?] = Ref(None)
  let a11y_leaf_ref : Ref[TreeSlotNode[@a11y.A11yNodeId]?] = Ref(None)
  let focus_node_ref = Ref(@focus.FocusId::none())
  let focus_key_listener_ref = Ref(@focus.KeyListenerId::none())
  let focus_on_click_ref = Ref(false)
  match ctx.core.rt.try_create_child_scope(owner=ctx.owner) {
    Some(scope) => {
      let label_fn = @delta.ScopedCell::new(ctx.core.rt, label, owner=scope)
      let normal_color_fn : @delta.ScopedCell[() -> @locus.Color] = @delta.ScopedCell::empty(
        ctx.core.rt,
        owner=scope,
      )
      let hover_color_fn : @delta.ScopedCell[() -> @locus.Color] = @delta.ScopedCell::empty(
        ctx.core.rt,
        owner=scope,
      )
      let pressed_color_fn : @delta.ScopedCell[() -> @locus.Color] = @delta.ScopedCell::empty(
        ctx.core.rt,
        owner=scope,
      )
      let disabled_color_fn : @delta.ScopedCell[() -> @locus.Color] = @delta.ScopedCell::empty(
        ctx.core.rt,
        owner=scope,
      )
      let click_handler = @delta.ScopedAction::empty(ctx.core.rt, owner=scope)
      let disabled_fn : @delta.ScopedCell[() -> Bool] = @delta.ScopedCell::empty(
        ctx.core.rt,
        owner=scope,
      )
      let hovered = scope.with_scope(() => @delta.atom(ctx.core.rt, false))
      let pressed = scope.with_scope(() => @delta.atom(ctx.core.rt, false))
      let disabled_state = scope.with_scope(() => {
        @delta.atom(ctx.core.rt, false)
      })
      let scene_node = ctx.core.scene.create_node(
        visual=@locus.NodeVisual::from_box(
          @locus.BoxVisual::solid(default_normal, radii=radii_ref.val),
        ),
        scope~,
      )
      let core_ref = ctx.core
      let button_a11y_slot = ctx.a11y_slot.append_group(core_ref)
      let inner_layout_slot : TreeSlotNode[@layout.LayoutNodeId] = TreeSlotNode::new_root(
        core_ref,
      )
      let inner_scene_slot : TreeSlotNode[@locus.SceneNodeId] = TreeSlotNode::new_root(
        core_ref,
      )
      let inner_a11y_slot : TreeSlotNode[@a11y.A11yNodeId] = TreeSlotNode::new_root(
        core_ref,
      )
      let cursors = core_ref.cursors
      scope.on_cleanup(() => {
        disabled_effect.val = None
        a11y_effect.val = None
        ignore(cursors.clear_cursor(scene_node))
        inner_layout_slot.detach(core_ref)
        inner_scene_slot.detach(core_ref)
        inner_a11y_slot.detach(core_ref)
        button_a11y_slot.detach(core_ref)
        a11y_leaf_ref.val = None
      })
      ctx.attach_scene_node(scene_node, scope)
      let default_style = @layout.flex_row()
        .with_align_items(@layout.AlignItems::Center)
        .with_justify_content(@layout.JustifyContent::Center)
        .with_padding(@layout.edges_xy(16.0, 8.0))
      let layout_node = ctx.core.layout.create_node(
        style=default_style,
        user_tag=scene_node.to_u64(),
        owner=scope,
      )
      ctx.attach_layout_node(layout_node, scope)
      ignore(cursors.set_cursor(scene_node, @wire.CursorKind::PointingHand))
      let inner_ctx : ViewCtx = {
        core: ctx.core,
        owner: scope,
        parent_layout: layout_node,
        parent_scene: scene_node,
        parent_a11y: ctx.parent_a11y,
        parent_focus: ctx.parent_focus,
        layout_slot: inner_layout_slot,
        scene_slot: inner_scene_slot,
        a11y_slot: inner_a11y_slot,
        delegated_scroll_parent: false,
      }
      let label_builder = text(
        inner_ctx,
        label,
        text_style?,
        color=@locus.Color::white(),
      )..pointer_events(@locus.PointerEvents::None)
      ignore(
        ctx.core.router.on(
          scene_node,
          @locus.PointerEventKind::Enter,
          _ev => if !disabled_state.peek() { hovered.set(true) },
          scope~,
        ),
      )
      ignore(
        ctx.core.router.on(
          scene_node,
          @locus.PointerEventKind::Leave,
          _ev => {
            hovered.set(false)
            pressed.set(false)
          },
          scope~,
        ),
      )
      ignore(
        ctx.core.router.on(
          scene_node,
          @locus.PointerEventKind::Down,
          ev => {
            if !disabled_state.peek() &&
              ev.event().button() == @locus.MouseButton::Left {
              hovered.set(true)
              pressed.set(true)
            }
          },
          scope~,
        ),
      )
      let parent_focus = ctx.parent_focus
      ignore(
        ctx.core.router.on(
          scene_node,
          @locus.PointerEventKind::Up,
          ev => {
            if ev.event().button() == @locus.MouseButton::Left {
              let should_click = !disabled_state.peek() &&
                pressed.peek() &&
                hovered.peek()
              pressed.set(false)
              if should_click {
                if focus_on_click_ref.val {
                  let mut did_focus = false
                  let self_focus = focus_node_ref.val
                  if self_focus.is_valid() && core_ref.focus.focus(self_focus) {
                    did_focus = true
                  }
                  if !did_focus {
                    let mut cur : @focus.FocusId? = if parent_focus.is_valid() {
                      Some(parent_focus)
                    } else {
                      None
                    }
                    while cur is Some(cid) {
                      if core_ref.focus.focus(cid) {
                        did_focus = true
                        break
                      }
                      cur = core_ref.focus.parent(cid)
                    }
                  }
                  if !did_focus {
                    ignore(core_ref.focus.clear_focus())
                  }
                }
                ignore(click_handler.run())
              }
            }
          },
          scope~,
        ),
      )
      ignore(
        ctx.core.router.on(
          scene_node,
          @locus.PointerEventKind::Cancel,
          _ev => pressed.set(false),
          scope~,
        ),
      )
      let builder : ButtonBuilder = {
        core: ctx.core,
        scope: Some(scope),
        layout_node,
        scene_node,
        parent_a11y: ctx.parent_a11y,
        parent_focus: ctx.parent_focus,
        a11y_node_ref: Ref(@a11y.A11yNodeId::none()),
        a11y_id_ref,
        a11y_effect,
        a11y_action_mask_ref: Ref(0),
        button_a11y_slot,
        a11y_leaf_ref,
        focus_node_ref,
        focus_key_listener_ref,
        label_fn,
        label_builder,
        hovered,
        pressed,
        disabled_state,
        disabled_fn,
        disabled_effect,
        normal_color,
        normal_color_fn,
        hover_color,
        hover_color_fn,
        pressed_color,
        pressed_color_fn,
        disabled_color,
        disabled_color_fn,
        enabled_cursor,
        radii_ref,
        stroke_ref,
        clip_enabled_ref,
        post_layout_clip_registered,
        focus_on_click_ref,
        click_handler,
      }
      builder.install_visual_binding()
      builder
    }
    None => {
      let dummy_hovered = @delta.fixed_atom(false)
      let dummy_pressed = @delta.fixed_atom(false)
      let dummy_disabled = @delta.fixed_atom(false)
      let dummy_label = text(ctx, label, text_style?)
      {
        core: ctx.core,
        scope: None,
        layout_node: @layout.LayoutNodeId::invalid(),
        scene_node: @locus.SceneNodeId::none(),
        parent_a11y: ctx.parent_a11y,
        parent_focus: ctx.parent_focus,
        a11y_node_ref: Ref(@a11y.A11yNodeId::none()),
        a11y_id_ref,
        a11y_effect: Ref(None),
        a11y_action_mask_ref: Ref(0),
        button_a11y_slot: TreeSlotNode::new_dead(ctx.core),
        a11y_leaf_ref,
        focus_node_ref,
        focus_key_listener_ref,
        label_fn: @delta.ScopedCell::empty(ctx.core.rt, owner=ctx.owner),
        label_builder: dummy_label,
        hovered: dummy_hovered,
        pressed: dummy_pressed,
        disabled_state: dummy_disabled,
        disabled_fn: @delta.ScopedCell::empty(ctx.core.rt, owner=ctx.owner),
        disabled_effect: Ref(None),
        normal_color,
        normal_color_fn: @delta.ScopedCell::empty(ctx.core.rt, owner=ctx.owner),
        hover_color,
        hover_color_fn: @delta.ScopedCell::empty(ctx.core.rt, owner=ctx.owner),
        pressed_color,
        pressed_color_fn: @delta.ScopedCell::empty(ctx.core.rt, owner=ctx.owner),
        disabled_color,
        disabled_color_fn: @delta.ScopedCell::empty(
          ctx.core.rt,
          owner=ctx.owner,
        ),
        enabled_cursor,
        radii_ref,
        stroke_ref,
        clip_enabled_ref,
        post_layout_clip_registered,
        focus_on_click_ref,
        click_handler: @delta.ScopedAction::empty(ctx.core.rt, owner=ctx.owner),
      }
    }
  }
}

///|
/// Sets a static `@layout.BoxStyle` on this button (detaching any prior `bind_style`).
pub fn ButtonBuilder::style(self : ButtonBuilder, s : @layout.BoxStyle) -> Unit {
  if self.layout_node.is_valid() {
    ignore(self.core.layout.unbind_style(self.layout_node))
    ignore(self.core.layout.set_style(self.layout_node, s))
  }
}

///|
/// Binds a reactive `@layout.BoxStyle` closure on this button.
pub fn ButtonBuilder::bind_style(
  self : ButtonBuilder,
  getter : () -> @layout.BoxStyle,
) -> Unit {
  if self.layout_node.is_valid() {
    ignore(
      self.core.layout.bind_style(
        self.layout_node,
        scheduler=self.core.scheduler,
        getter,
      ),
    )
  }
}

///|
/// Configures static normal, hover, and pressed fill colors for this button.
pub fn ButtonBuilder::colors(
  self : ButtonBuilder,
  normal~ : @locus.Color,
  hover~ : @locus.Color,
  pressed~ : @locus.Color,
) -> Unit {
  self.normal_color.val = normal
  self.normal_color_fn.clear()
  self.hover_color.val = hover
  self.hover_color_fn.clear()
  self.pressed_color.val = pressed
  self.pressed_color_fn.clear()
  self.install_visual_binding()
}

///|
/// Binds reactive normal, hover, pressed, and optional disabled fill colors
/// directly to `@locus.SceneGraph` without triggering `@layout` relayout or
/// text remeasurement. All closures are owned by the button's `OwnerScope`.
pub fn ButtonBuilder::bind_colors(
  self : ButtonBuilder,
  normal~ : () -> @locus.Color,
  hover~ : () -> @locus.Color,
  pressed~ : () -> @locus.Color,
  disabled? : () -> @locus.Color,
) -> Unit {
  match self.scope {
    Some(scope) if scope.is_alive() => {
      ignore(self.normal_color_fn.set(normal))
      ignore(self.hover_color_fn.set(hover))
      ignore(self.pressed_color_fn.set(pressed))
      match disabled {
        Some(f) => ignore(self.disabled_color_fn.set(f))
        None => self.disabled_color_fn.clear()
      }
      self.install_visual_binding()
    }
    _ => ()
  }
}

///|
/// Binds a reactive normal-state background color closure directly to `@locus.SceneGraph`
/// without triggering `@layout` relayout or text remeasurement.
pub fn ButtonBuilder::bind_normal_color(
  self : ButtonBuilder,
  getter : () -> @locus.Color,
) -> Unit {
  match self.scope {
    Some(scope) if scope.is_alive() => {
      ignore(self.normal_color_fn.set(getter))
      self.install_visual_binding()
    }
    _ => ()
  }
}

///|
/// Sets the button label text color without triggering `@layout`.
pub fn ButtonBuilder::text_color(
  self : ButtonBuilder,
  c : @locus.Color,
) -> Unit {
  self.label_builder.color(c)
}

///|
/// Binds a reactive button label text color directly to `@locus.SceneGraph`
/// without triggering `@layout` relayout or text remeasurement.
pub fn ButtonBuilder::bind_text_color(
  self : ButtonBuilder,
  getter : () -> @locus.Color,
) -> Unit {
  self.label_builder.bind_color(getter)
}

///|
/// Sets a static `@layout.BoxStyle` on this button's internal label element
/// (e.g. single-line shrink/truncation constraints inside a fixed-width button).
pub fn ButtonBuilder::label_style(
  self : ButtonBuilder,
  s : @layout.BoxStyle,
) -> Unit {
  self.label_builder.style(s)
}

///|
/// Sets corner radii on this button.
pub fn ButtonBuilder::radii(
  self : ButtonBuilder,
  r : @locus.CornerRadii,
) -> Unit {
  self.radii_ref.val = r
  self.install_visual_binding()
}

///|
/// Controls whether this button clips its children to its resolved layout box
/// and corner radii (default `false`).
pub fn ButtonBuilder::clip(self : ButtonBuilder, enabled : Bool) -> Unit {
  self.clip_enabled_ref.val = enabled
  match self.scope {
    Some(scope) if scope.is_alive() && self.scene_node.is_valid() => {
      if enabled && !self.post_layout_clip_registered.val {
        self.post_layout_clip_registered.val = true
        let scene = self.core.scene
        let scene_node = self.scene_node
        let clip_enabled = self.clip_enabled_ref
        let radii = self.radii_ref
        self.core.register_post_layout_hook(scope, () => {
          sync_button_clip(scene, scene_node, clip_enabled.val, radii.val)
        })
      }
      sync_button_clip(
        self.core.scene,
        self.scene_node,
        self.clip_enabled_ref.val,
        self.radii_ref.val,
      )
    }
    _ => ()
  }
}

///|
/// Overrides the cursor declared for this button when enabled.
pub fn ButtonBuilder::cursor(
  self : ButtonBuilder,
  c : @wire.CursorKind,
) -> Unit {
  self.enabled_cursor.val = c
  match self.scope {
    Some(scope) if scope.is_alive() &&
      self.scene_node.is_valid() &&
      !self.disabled_state.peek() =>
      ignore(self.core.cursors.set_cursor(self.scene_node, c))
    _ => ()
  }
}

///|
/// Configures the fill color rendered when this button is disabled.
pub fn ButtonBuilder::disabled_color(
  self : ButtonBuilder,
  c : @locus.Color,
) -> Unit {
  self.disabled_color.val = c
  self.disabled_color_fn.clear()
  self.install_visual_binding()
}

///|
/// Sets a static disabled state on this button (detaching any prior
/// `bind_disabled`), synchronizing hover/pressed reset, `Arrow` cursor,
/// `FocusManager::set_enabled`, and `A11Y_STATE_DISABLED`.
pub fn ButtonBuilder::disabled(
  self : ButtonBuilder,
  is_disabled : Bool,
) -> Unit {
  match self.scope {
    Some(scope) if scope.is_alive() => {
      match self.disabled_effect.val {
        Some(eff) => {
          eff.dispose()
          self.disabled_effect.val = None
        }
        None => ()
      }
      self.disabled_fn.clear()
      apply_button_disabled_state(
        self.core,
        self.scene_node,
        self.disabled_state,
        self.hovered,
        self.pressed,
        self.enabled_cursor,
        self.focus_node_ref,
        self.a11y_node_ref,
        is_disabled,
      )
    }
    _ => ()
  }
}

///|
/// Binds a reactive disabled predicate to this button, synchronizing visuals,
/// cursor (`Arrow` when disabled, without accumulating cleanup closures),
/// `FocusManager::set_enabled`, and `A11Y_STATE_DISABLED`.
pub fn ButtonBuilder::bind_disabled(
  self : ButtonBuilder,
  getter : () -> Bool,
) -> Unit {
  match self.scope {
    Some(scope) if scope.is_alive() => {
      match self.disabled_effect.val {
        Some(eff) => {
          eff.dispose()
          self.disabled_effect.val = None
        }
        None => ()
      }
      ignore(self.disabled_fn.set(getter))
      let core = self.core
      let scene_node = self.scene_node
      let disabled_fn_ref = self.disabled_fn
      let disabled_state = self.disabled_state
      let hovered = self.hovered
      let pressed = self.pressed
      let enabled_cursor = self.enabled_cursor
      let focus_node_ref = self.focus_node_ref
      let a11y_node_ref = self.a11y_node_ref
      let eff = scope.with_scope(() => {
        @delta.autorun_with_options(core.rt, scheduler=core.scheduler, _ctx => {
          match disabled_fn_ref.get() {
            Some(f) =>
              apply_button_disabled_state(
                core,
                scene_node,
                disabled_state,
                hovered,
                pressed,
                enabled_cursor,
                focus_node_ref,
                a11y_node_ref,
                f(),
              )
            None => ()
          }
        })
      })
      self.disabled_effect.val = Some(eff)
    }
    _ => ()
  }
}

///|
/// Registers this button in the window's `FocusManager` FocusRing and binds
/// keyboard `Enter` / `Space` activation (when enabled) owned by the button's
/// scope.
pub fn ButtonBuilder::focusable(
  self : ButtonBuilder,
  key? : String,
  parent? : @focus.FocusId,
  tab_index~ : Int32 = 0,
) -> Unit {
  match self.scope {
    Some(scope) if scope.is_alive() && self.scene_node.is_valid() => {
      if self.focus_key_listener_ref.val.is_valid() {
        ignore(self.core.focus.off_key(self.focus_key_listener_ref.val))
        self.focus_key_listener_ref.val = @focus.KeyListenerId::none()
      }
      if self.focus_node_ref.val.is_valid() {
        ignore(self.core.focus.unregister_node(self.focus_node_ref.val))
        self.focus_node_ref.val = @focus.FocusId::none()
      }
      let fid = self.core.focus.register_node(
        parent?=resolve_focus_parent(parent, self.parent_focus),
        focusable=true,
        enabled=!self.disabled_state.peek(),
        visible=true,
        tab_index~,
        key?,
        scene_node=self.scene_node,
        scope~,
      )
      self.focus_node_ref.val = fid
      if fid.is_valid() {
        let disabled_atom = self.disabled_state
        let click_ref = self.click_handler
        let klid = self.core.focus.set_default_key_handler(
          fid,
          kctx => {
            let ev = kctx.event()
            if ev.kind() != @focus.KeyEventKind::Down {
              return
            }
            if disabled_atom.peek() {
              return
            }
            let mods = ev.modifiers()
            if mods.ctrl() || mods.meta() || mods.alt() {
              return
            }
            match ev.key() {
              Enter | Space => {
                ignore(click_ref.run())
                kctx.consume()
                kctx.stop_propagation()
              }
              _ => ()
            }
          },
          scope~,
        )
        self.focus_key_listener_ref.val = klid
        if self.a11y_node_ref.val.is_valid() {
          ignore(
            self.core.a11y.set_focus_node(self.a11y_node_ref.val, Some(fid)),
          )
          let next_mask = self.a11y_action_mask_ref.val |
            @a11y.A11Y_ACTION_MASK_FOCUS
          self.a11y_action_mask_ref.val = next_mask
          ignore(
            self.core.a11y.set_action_mask(self.a11y_node_ref.val, next_mask),
          )
        }
      }
    }
    _ => ()
  }
}

///|
/// Returns the `@focus.FocusId` registered via `ButtonBuilder::focusable()`, or
/// `FocusId::none()`.
pub fn ButtonBuilder::focus_node(self : ButtonBuilder) -> @focus.FocusId {
  self.focus_node_ref.val
}

///|
/// Controls whether a valid primary click on this button updates keyboard focus
/// before invoking `on_click` (default `false`, preserving non-stealing toolbar
/// and search-bar button behavior).
///
/// When `true`, a primary click tries to focus this button's own focus node
/// first, then walks up `parent_focus` ancestors to the nearest focusable
/// container, and calls `clear_focus()` if no ancestor is focusable.
pub fn ButtonBuilder::focus_on_click(
  self : ButtonBuilder,
  enabled : Bool,
) -> Unit {
  self.focus_on_click_ref.val = enabled
}

///|
/// Registers the click callback invoked on primary button release inside the button.
pub fn ButtonBuilder::on_click(
  self : ButtonBuilder,
  handler : () -> Unit,
) -> Unit {
  match self.scope {
    Some(scope) if scope.is_alive() => ignore(self.click_handler.set(handler))
    _ => ()
  }
}

///|
/// Declares a `Button` accessibility node bound to this button's scene node, scope,
/// reactive label (unless overridden by `name`), optional `focus_node`, and `Press`/`Focus`
/// assistive actions wired to `on_click` and `FocusManager::focus`.
pub fn ButtonBuilder::a11y(
  self : ButtonBuilder,
  name? : String,
  focus_node? : @focus.FocusId,
  state_flags~ : Int32 = 0,
  extra_actions~ : Int32 = 0,
  on_action? : (@a11y.A11yAction) -> Bool,
) -> Unit {
  match self.scope {
    Some(scope) if scope.is_alive() && self.scene_node.is_valid() => {
      match self.a11y_effect.val {
        Some(eff) => {
          eff.dispose()
          self.a11y_effect.val = None
        }
        None => ()
      }
      match self.a11y_leaf_ref.val {
        Some(prev_leaf) => {
          prev_leaf.detach(self.core)
          self.a11y_leaf_ref.val = None
        }
        None => ()
      }
      if self.a11y_node_ref.val.is_valid() {
        self.core.release_a11y_slot_root(self.a11y_node_ref.val)
        ignore(self.core.a11y.unregister_node(self.a11y_node_ref.val))
      }
      let effective_focus_node : @focus.FocusId? = match focus_node {
        Some(fid) => Some(fid)
        None =>
          if self.focus_node_ref.val.is_valid() {
            Some(self.focus_node_ref.val)
          } else {
            None
          }
      }
      let focus_mask = match effective_focus_node {
        Some(_) => @a11y.A11Y_ACTION_MASK_FOCUS
        None => 0
      }
      let action_mask = @a11y.A11Y_ACTION_MASK_PRESS |
        focus_mask |
        extra_actions
      let effective_state_flags = if self.disabled_state.peek() {
        state_flags | @a11y.A11Y_STATE_DISABLED
      } else {
        state_flags
      }
      let click_ref = self.click_handler
      let disabled_atom = self.disabled_state
      let focus_mgr = self.core.focus
      let focus_node_ref = self.focus_node_ref
      let resolved_handler = match on_action {
        Some(custom) => custom
        None =>
          (act : @a11y.A11yAction) => {
            if disabled_atom.peek() {
              return false
            }
            match act {
              Press => click_ref.run()
              Focus => {
                let target_fid : @focus.FocusId? = match effective_focus_node {
                  Some(fid) => Some(fid)
                  None =>
                    if focus_node_ref.val.is_valid() {
                      Some(focus_node_ref.val)
                    } else {
                      None
                    }
                }
                match target_fid {
                  Some(fid) => focus_mgr.focus(fid)
                  None => false
                }
              }
              _ => false
            }
          }
      }
      let initial_name = match name {
        Some(s) => s
        None => ""
      }
      let resolved_parent = self.button_a11y_slot.effective_a11y_parent(
        self.parent_a11y,
      )
      let idx = if self.button_a11y_slot.alive {
        Some(
          self.button_a11y_slot.prefix_count() +
          self.button_a11y_slot.leaf_count,
        )
      } else {
        None
      }
      let aid = self.core.a11y.register_node(
        @a11y.A11yNodeOptions::new(
          @a11y.A11yRole::Button,
          name=initial_name,
          state_flags=effective_state_flags,
          action_mask~,
          scene_node=self.scene_node,
          focus_node?=effective_focus_node,
          identifier=self.a11y_id_ref.val,
        ),
        parent=resolved_parent,
        index?=idx,
        on_action=resolved_handler,
      )
      self.a11y_node_ref.val = aid
      self.a11y_action_mask_ref.val = action_mask
      if aid.is_valid() {
        if self.button_a11y_slot.alive {
          let leaf = self.button_a11y_slot.append_leaf(self.core, aid)
          self.a11y_leaf_ref.val = Some(leaf)
        }
        let core_ref = self.core
        let a11y = core_ref.a11y
        scope.on_cleanup(() => {
          core_ref.release_a11y_slot_root(aid)
          ignore(a11y.unregister_node(aid))
        })
        if name is None {
          let lbl_ref = self.label_fn
          let eff = scope.with_scope(() => {
            @delta.autorun_with_options(
              self.core.rt,
              scheduler=self.core.scheduler,
              _ctx => {
                match lbl_ref.get() {
                  Some(f) => ignore(a11y.set_name(aid, f()))
                  None => ()
                }
              },
            )
          })
          self.a11y_effect.val = Some(eff)
        }
      }
    }
    _ => ()
  }
}

///|
/// Sets a stable accessibility identifier (`a11y_id`) on this button's
/// accessibility node. Works whether called before or after `.a11y(...)`; if
/// called with a non-empty identifier before `.a11y(...)`, registers a default
/// `Button` accessibility node.
pub fn ButtonBuilder::a11y_id(
  self : ButtonBuilder,
  id : String,
) -> ButtonBuilder {
  self.a11y_id_ref.val = id
  if self.a11y_node_ref.val.is_valid() {
    ignore(self.core.a11y.set_identifier(self.a11y_node_ref.val, id))
  } else if id.length() > 0 {
    self.a11y()
  }
  self
}

///|
/// Returns the accessibility node registered on this button, or `A11yNodeId::none()`.
pub fn ButtonBuilder::a11y_node(self : ButtonBuilder) -> @a11y.A11yNodeId {
  self.a11y_node_ref.val
}

///|
/// Returns this button's underlying `@layout.LayoutNodeId`.
pub fn ButtonBuilder::layout_node(self : ButtonBuilder) -> @layout.LayoutNodeId {
  self.layout_node
}

///|
/// Returns this button's underlying `@locus.SceneNodeId`.
pub fn ButtonBuilder::scene_node(self : ButtonBuilder) -> @locus.SceneNodeId {
  self.scene_node
}

///|
/// Terminates a cascade (`..`) builder chain as `Unit` without `ignore(...)` warnings.
pub fn ButtonBuilder::mount(self : ButtonBuilder) -> Unit {
  ignore(self)
}

///|
/// Explicitly returns this `ButtonBuilder` handle at the end of a cascade (`..`) chain.
pub fn ButtonBuilder::handle(self : ButtonBuilder) -> ButtonBuilder {
  self
}
