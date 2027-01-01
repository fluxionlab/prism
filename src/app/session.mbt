///|
/// Per-frame incremental metrics recorded by `AppSession` for whitebox assertions
/// and native host telemetry.
#derive(Eq, Debug)
pub(all) struct FrameStats {
  frame_seq : Int32
  layout_patches : Int32
  layout_upserts : Int32
  layout_removes : Int32
  layout_visited_nodes : Int32
  layout_cache_hits : Int32
  text_measure_calls : Int32
  scene_recomputed_nodes : Int32
  damage_rect_count : Int32
  damage_area : Double
  op_count : Int32
  is_noop : Bool
  has_damage : Bool
  has_ops : Bool
  scene_acquired_count : Int32
  scene_retired_count : Int32
  cursor : @wire.CursorKind
  commit_bytes : Int32
}

///|
/// Returns zero-initialized `FrameStats`.
pub fn FrameStats::zero() -> FrameStats {
  {
    frame_seq: 0,
    layout_patches: 0,
    layout_upserts: 0,
    layout_removes: 0,
    layout_visited_nodes: 0,
    layout_cache_hits: 0,
    text_measure_calls: 0,
    scene_recomputed_nodes: 0,
    damage_rect_count: 0,
    damage_area: 0.0,
    op_count: 0,
    is_noop: true,
    has_damage: false,
    has_ops: false,
    scene_acquired_count: 0,
    scene_retired_count: 0,
    cursor: @wire.CursorKind::Arrow,
    commit_bytes: 0,
  }
}

///|
/// Structured error returned by explicit two-phase frame acknowledgement or rejection.
#derive(Eq, Debug)
pub(all) enum FrameAckError {
  SessionDisposed
  NoPendingCommit
  FrameSeqMismatch(expected~ : Int32, actual~ : Int32)
}

///|
/// Aggregated teardown and leak diagnostics across `@delta`, `@layout`, `@locus`,
/// `@focus`, and the coordinator's own maps/hooks.
#derive(Eq, Debug)
pub(all) struct SessionDiagnostics {
  delta_clean : Bool
  layout_clean : Bool
  scene_strictly_clean : Bool
  router_strictly_clean : Bool
  focus_clean : Bool
  a11y_clean : Bool
  shell_clean : Bool
  images_clean : Bool
  native_slots_clean : Bool
  tracked_scene_shaped_texts : Int32
  tracked_text_nodes : Int32
  registered_node_cursors : Int32
  registered_hooks : Int32
  registered_editors : Int32
  registered_images : Int32
  registered_native_slots : Int32
  disposed : Bool
}

///|
/// Returns `true` iff every window-owned subsystem and coordinator table is strictly
/// clean (without requiring a shared `@delta.Runtime` to have zero other open windows).
pub fn SessionDiagnostics::is_window_strictly_clean(
  self : SessionDiagnostics,
) -> Bool {
  self.layout_clean &&
  self.scene_strictly_clean &&
  self.router_strictly_clean &&
  self.focus_clean &&
  self.a11y_clean &&
  self.shell_clean &&
  self.images_clean &&
  self.native_slots_clean &&
  self.tracked_scene_shaped_texts == 0 &&
  self.tracked_text_nodes == 0 &&
  self.registered_node_cursors == 0 &&
  self.registered_hooks == 0 &&
  self.registered_editors == 0 &&
  self.registered_images == 0 &&
  self.registered_native_slots == 0
}

///|
/// Non-reentrant interaction state snapshot queried by native hosts after event
/// dispatch to synchronize OS pointer capture (`SetCapture`/`ReleaseCapture`),
/// cursor, and IME state (`NSTextInputClient` / Win32 `IMM32`).
#derive(Eq, Debug)
pub(all) struct InteractionState {
  has_pointer_capture : Bool
  captured_pointer_id : Int32
  cursor : @wire.CursorKind
  focused_key : String
  has_focused_editor : Bool
  has_marked_text : Bool
  marked_start : Int32
  marked_len : Int32
  selected_start : Int32
  selected_len : Int32
  ime_candidate_valid : Bool
  ime_candidate_rect : @locus.Rect
  trap_depth : Int32
}

///|
/// Unified high-density workspace snapshot read back identically across
/// `VirtualHost` (`native`/`js`/`wasm-gc`), C11 ABI, macOS, and Windows hosts
/// for deterministic cross-host replay verification (`D-04`).
#derive(Eq, Debug)
pub(all) struct WorkspaceSnapshot {
  split_first_size : Double
  tree_visible_count : Int32
  tree_mounted_count : Int32
  table_item_count : Int32
  table_mounted_count : Int32
  table_pinned_count : Int32
  table_scroll_y : Double
  active_row_key : Int32
  active_row_index : Int32
  active_row_mount_count : Int32
  focused_key : String
  editor_text : String
  editor_committed_text : String
  editor_marked_text : String
  editor_sel_start : Int32
  editor_sel_end : Int32
  editor_has_marked : Bool
  editor_visible_ime_underlines : Int32
  editor_caret_visible : Bool
  modal_open : Bool
  modal_confirm_count : Int32
  context_menu_open : Bool
  last_menu_action : String
  cursor : @wire.CursorKind
  active_scopes : Int32
  active_layout_nodes : Int32
  active_scene_nodes : Int32
  active_shaped_texts : Int32
  app_menu_command_count : Int32
  last_app_menu_command_id : Int32
  menu_can_save : Bool
  menu_auto_save_checked : Bool
  menu_rebuild_count : Int32
  drop_dock_scroll_y : Double
  drop_count : Int32
  last_drop_zone : String
}

///|
/// Returns `true` iff every retained subsystem (including `@delta.Runtime`) and
/// coordinator table is strictly clean.
pub fn SessionDiagnostics::is_strictly_clean(self : SessionDiagnostics) -> Bool {
  self.delta_clean && self.is_window_strictly_clean()
}

///|
fn decode_key_modifiers(bits : Int32) -> @locus.KeyModifiers {
  @locus.KeyModifiers::new(
    shift=(bits & @wire.MODIFIER_SHIFT) != 0,
    ctrl=(bits & @wire.MODIFIER_CTRL) != 0,
    alt=(bits & @wire.MODIFIER_ALT) != 0,
    meta=(bits & @wire.MODIFIER_META) != 0,
  )
}

///|
/// Saturating `max(0, start) + max(0, len)` in `Int64`, clamped to `[0, 2147483647]`
/// so large positive lengths (e.g. `INT32_MAX` / `NSRange` spanning to EOF)
/// never wrap signed 32-bit addition to negative values (`DEF-01`).
fn saturating_range_end(start : Int32, len : Int32) -> Int32 {
  let s64 = if start < 0 { 0L } else { start.to_int64() }
  let l64 = if len < 0 { 0L } else { len.to_int64() }
  let sum = s64 + l64
  if sum > 2147483647L {
    2147483647
  } else {
    sum.to_int()
  }
}

///|
/// Returns `true` iff `cp` is a non-zero valid Unicode scalar value (`1..=0x10FFFF`
/// excluding UTF-16 surrogates `0xD800..=0xDFFF`).
fn is_valid_unicode_scalar(cp : Int32) -> Bool {
  cp >= 1 && cp <= 0x10FFFF && !(cp >= 0xD800 && cp <= 0xDFFF)
}

///|
fn decode_wire_key_event(
  key_kind : Int32,
  key_code_tag : Int32,
  key_arg : Int32,
  modifiers : Int32,
  text : String,
) -> @focus.KeyEvent {
  let kind = match key_kind {
    0 => @focus.KeyEventKind::Down
    1 => @focus.KeyEventKind::Repeat
    _ => @focus.KeyEventKind::Up
  }
  let code = match key_code_tag {
    0 =>
      if is_valid_unicode_scalar(key_arg) {
        @focus.KeyCode::char(String::from_array([key_arg.unsafe_to_char()]))
      } else {
        @focus.KeyCode::char(text)
      }
    1 => @focus.KeyCode::Tab
    2 => @focus.KeyCode::Enter
    3 => @focus.KeyCode::Escape
    4 => @focus.KeyCode::Space
    5 => @focus.KeyCode::Backspace
    6 => @focus.KeyCode::Delete
    7 => @focus.KeyCode::ArrowUp
    8 => @focus.KeyCode::ArrowDown
    9 => @focus.KeyCode::ArrowLeft
    10 => @focus.KeyCode::ArrowRight
    11 => @focus.KeyCode::Home
    12 => @focus.KeyCode::End
    13 => @focus.KeyCode::PageUp
    14 => @focus.KeyCode::PageDown
    15 => @focus.KeyCode::F(key_arg)
    _ => @focus.KeyCode::Named(text)
  }
  let ev_text = if key_code_tag == @wire.KEY_CODE_NAMED { "" } else { text }
  @focus.KeyEvent::new(
    code,
    modifiers=decode_key_modifiers(modifiers),
    kind~,
    text=ev_text,
  )
}

///|
/// Dedicated `@locus` render plane assigned to `OverlayLayer` subtrees when
/// dual-plane overlay separation (`split_overlay_plane == true`) is enabled.
/// Relative to `@locus.BASE_PLANE = 0`.
pub const OVERLAY_PLANE : Int32 = 1

///|
priv struct PendingCommit {
  frame_seq : Int32
  candidate_scene_ids : Map[Int32, Unit]
  mut base_acked : Bool
  mut overlay_acked : Bool
}

///|
fn encode_a11y_patch_to_wire(patch : @a11y.A11yPatch) -> Bytes {
  let removed_ids : Array[Int32] = Array(capacity=patch.removed.length())
  for rid in patch.removed {
    removed_ids.push(rid.raw())
  }
  let upserts : Array[@wire.A11yNodeRecordWire] = Array(
    capacity=patch.upserts.length(),
  )
  for snap in patch.upserts {
    let children : Array[Int32] = Array(capacity=snap.children.length())
    for cid in snap.children {
      children.push(cid.raw())
    }
    upserts.push({
      node_id: snap.id.raw(),
      parent_id: snap.parent_id.raw(),
      role_tag: snap.role.to_tag(),
      state_flags: snap.state_flags,
      action_mask: snap.action_mask,
      selection_start: snap.selection_start,
      selection_end: snap.selection_end,
      row_count: snap.row_count,
      row_index: snap.row_index,
      col_count: snap.col_count,
      col_index: snap.col_index,
      tree_level: snap.tree_level,
      bounds_x: snap.bounds.x(),
      bounds_y: snap.bounds.y(),
      bounds_width: snap.bounds.width(),
      bounds_height: snap.bounds.height(),
      children,
      name: snap.name,
      value: snap.value,
      identifier: snap.identifier,
    })
  }
  let wire_update = @wire.A11yUpdateWire::new(
    seq=patch.seq,
    root_id=patch.root_id.raw(),
    focused_id=patch.focused_id.raw(),
    active_modal_id=patch.active_modal_id.raw(),
    full_reset=patch.full_reset,
    focus_changed=patch.focus_changed,
    modal_changed=patch.modal_changed,
    removed_ids~,
    upserts~,
  )
  @wire.encode_a11y_update(wire_update).unwrap()
}

///|
/// Window-level coordinator owning an isolated `@layout.LayoutEngine`,
/// `@locus.SceneGraph`, `@locus.PointerRouter`, `@a11y.A11yTree`, and Run-Once
/// root `@delta.OwnerScope` bound to either a dedicated or shared single-UI-thread
/// `@delta.Runtime`.
pub struct AppSession {
  priv core : AppCore
  priv root_scope : @delta.OwnerScope
  priv root_layout : @layout.LayoutNodeId
  priv wire_encoder : @locus.WireEncoder
  priv scene_active_ids : Map[Int32, Unit]
  priv host_confirmed_ids : Map[Int32, Unit]
  priv mut pending_commit : PendingCommit?
  priv mut frame_seq : Int32
  priv mut current_cursor : @wire.CursorKind
  priv mut needs_initial_full_dirty : Bool
  priv mut last_key_handled : Bool
  priv mut disposed : Bool
  priv mut last_stats : FrameStats
  priv mut last_a11y_patch : @a11y.A11yPatch?
  priv mut last_a11y_update_wire : Bytes?
  priv mut pending_a11y_update_wire : Bytes?
  priv mut last_menu_patch : @shell.MenuPatch?
  priv mut last_menu_update_wire : Bytes?
  priv mut pending_menu_update_wire : Bytes?
  priv mut last_image_update : @wire.ImageUpdateWire?
  priv mut last_image_update_wire : Bytes?
  priv mut pending_image_update_wire : Bytes?
  priv mut last_native_slot_update : @wire.NativeSlotUpdateWire?
  priv mut last_native_slot_update_wire : Bytes?
  priv mut pending_native_slot_update_wire : Bytes?
  priv mut last_overlay_commit_wire : Bytes?
  priv mut pending_overlay_commit_wire : Bytes?
}

///|
/// Mounts a Run-Once business root component `(ViewCtx) -> Unit` on an explicit
/// shared single-UI-thread `@delta.Runtime` and `@delta.QueueScheduler`.
pub fn AppSession::new_with_runtime(
  rt : @delta.Runtime,
  scheduler : @delta.QueueScheduler,
  root : (ViewCtx) -> Unit,
  width~ : Double,
  height~ : Double,
  scale_factor~ : Double = 1.0,
  platform~ : @focus.PlatformKind = @focus.PlatformKind::MacOS,
  split_overlay_plane~ : Bool = false,
  appearance~ : WindowAppearance = WindowAppearance::System,
  window_handle~ : @wire.WindowHandle = @wire.WindowHandle::new(
    window_id=1,
    host_generation=1,
  ),
  spawn_token~ : UInt64 = 0UL,
) -> AppSession {
  let safe_w = if width > 0.0 && !width.is_nan() && !width.is_inf() {
    width
  } else {
    400.0
  }
  let safe_h = if height > 0.0 && !height.is_nan() && !height.is_inf() {
    height
  } else {
    300.0
  }
  let safe_scale = if scale_factor > 0.0 &&
    !scale_factor.is_nan() &&
    !scale_factor.is_inf() {
    scale_factor
  } else {
    1.0
  }
  let layout = @layout.LayoutEngine::new(rt)
  let scene = @locus.scene_graph(rt)
  let router = @locus.pointer_router(rt)
  let focus = @focus.FocusManager::new(rt, platform~, scene~)
  let a11y = @a11y.A11yTree::new(
    rt,
    name="Window",
    bounds=@locus.Rect::new(0.0, 0.0, safe_w, safe_h),
  )
  let menu_bar = @shell.MenuBar::new(rt, scheduler~)
  let drop_router = @shell.DropRouter::new(rt)
  let cursors = @widgets.CursorRegistry::new()
  let text_query = DelegatingTextLayoutQuery::new()
  let root_scope = rt.create_scope()
  let (
    viewport_w,
    viewport_h,
    scale_atom,
    system_dark_atom,
    window_appearance_atom,
    root_layout,
  ) = root_scope.with_scope(() => {
      let vw = @delta.atom(rt, safe_w)
      let vh = @delta.atom(rt, safe_h)
      let sf = @delta.atom(rt, safe_scale)
      let sd = @delta.atom(rt, false)
      let wa = @delta.atom(rt, appearance)
      let rl = layout.create_node(
        style=@layout.flex_column().with_size(
          @layout.px(safe_w),
          @layout.px(safe_h),
        ),
        owner=root_scope,
      )
      ignore(
        layout.bind_style(rl, scheduler~, () => {
          @layout.flex_column().with_size(
            @layout.px(vw.get()),
            @layout.px(vh.get()),
          )
        }),
      )
      (vw, vh, sf, sd, wa, rl)
    },
  )
  let core : AppCore = {
    rt,
    scheduler,
    layout,
    scene,
    router,
    focus,
    a11y,
    menu_bar,
    drop_router,
    cursors,
    images: ImageRegistry::new(),
    native_slots: NativeSlotRegistry::new(rt),
    text_query,
    viewport_w,
    viewport_h,
    scale_factor: scale_atom,
    system_dark: system_dark_atom,
    window_appearance: window_appearance_atom,
    text_nodes: Map([]),
    layout_slot_roots: Map([]),
    scene_slot_roots: Map([]),
    a11y_slot_roots: Map([]),
    editors: [],
    overlay_layers: [],
    scroll_views: [],
    tooltips: [],
    virtual_containers: [],
    clipboard_write: Ref(None),
    clipboard_read: Ref(None),
    in_memory_clipboard: Ref(""),
    clear_hooks: [],
    visual_hooks: [],
    probe_hooks: [],
    workspace_hooks: [],
    pre_a11y_hooks: [],
    post_layout_hooks: [],
    close_interceptors: [],
    child_popup_dismiss_handlers: [],
    user_timers: [],
    user_timer_scopes: Map([]),
    request_frame_hook: Ref(None),
    lifecycle_hook: Ref(None),
    lifecycle_requests: [],
    draining_lifecycle: false,
    snapshot_provider: Ref(None),
    captured_pointer_ids: [],
    window_handle,
    spawn_token,
    split_overlay_plane,
    frame_requested: false,
    request_frame_count: 0,
    disposed: false,
    menu_bar_owner_gen: 0,
    clock_ms: 0L,
    next_user_timer_id: 1L,
    next_user_timer_seq: 1L,
    active_pointer_id: 0,
    next_hook_id: 1,
    next_slot_id: 1,
  }
  core.focus.set_input_guard_provider(
    is_editable_editor_focused=Some(() => {
      core.has_focused_editable_text_editor()
    }),
    is_ime_composing=Some(() => core.has_active_ime_composition()),
  )
  let root_layout_slot = core
    .layout_slot_root_for(root_layout)
    .append_group(core)
  let root_scene_slot = core
    .scene_slot_root_for(scene.root())
    .append_group(core)
  let root_a11y_slot = core
    .a11y_slot_root_for(a11y.root_id())
    .append_group(core)
  root_scope.on_cleanup(() => {
    core.focus.set_input_guard_provider(
      is_editable_editor_focused=None,
      is_ime_composing=None,
    )
    root_layout_slot.detach(core)
    root_scene_slot.detach(core)
    root_a11y_slot.detach(core)
    core.clear_slot_roots()
  })
  let ctx : ViewCtx = {
    core,
    owner: root_scope,
    parent_layout: root_layout,
    parent_scene: scene.root(),
    parent_a11y: a11y.root_id(),
    parent_focus: @focus.FocusId::none(),
    layout_slot: root_layout_slot,
    scene_slot: root_scene_slot,
    a11y_slot: root_a11y_slot,
    delegated_scroll_parent: false,
  }
  root_scope.with_scope(() => root(ctx))
  core.focus.with_deferred_focus_fallback(() => core.flush_scheduler())
  {
    core,
    root_scope,
    root_layout,
    wire_encoder: @locus.wire_encoder(),
    scene_active_ids: Map([]),
    host_confirmed_ids: Map([]),
    pending_commit: None,
    frame_seq: 0,
    current_cursor: @wire.CursorKind::Arrow,
    needs_initial_full_dirty: true,
    last_key_handled: false,
    disposed: false,
    last_stats: FrameStats::zero(),
    last_a11y_patch: None,
    last_a11y_update_wire: None,
    pending_a11y_update_wire: None,
    last_menu_patch: None,
    last_menu_update_wire: None,
    pending_menu_update_wire: None,
    last_image_update: None,
    last_image_update_wire: None,
    pending_image_update_wire: None,
    last_native_slot_update: None,
    last_native_slot_update_wire: None,
    pending_native_slot_update_wire: None,
    last_overlay_commit_wire: None,
    pending_overlay_commit_wire: None,
  }
}

///|
/// Mounts a Run-Once business root component `(ViewCtx) -> Unit` for a standalone
/// window of logical size `(width, height)` and DPI `scale_factor`.
pub fn AppSession::new(
  root : (ViewCtx) -> Unit,
  width~ : Double,
  height~ : Double,
  scale_factor~ : Double = 1.0,
  platform~ : @focus.PlatformKind = @focus.PlatformKind::MacOS,
  split_overlay_plane~ : Bool = false,
  appearance~ : WindowAppearance = WindowAppearance::System,
  window_handle~ : @wire.WindowHandle = @wire.WindowHandle::new(
    window_id=1,
    host_generation=1,
  ),
  spawn_token~ : UInt64 = 0UL,
) -> AppSession {
  let rt = @delta.Runtime::new()
  let scheduler = @delta.QueueScheduler::new()
  AppSession::new_with_runtime(
    rt,
    scheduler,
    root,
    width~,
    height~,
    scale_factor~,
    platform~,
    split_overlay_plane~,
    appearance~,
    window_handle~,
    spawn_token~,
  )
}

///|
/// Mounts one of the built-in business roots (`0..4`).
pub fn AppSession::new_by_kind(
  app_kind : Int32,
  width~ : Double,
  height~ : Double,
  scale_factor~ : Double = 1.0,
  platform~ : @focus.PlatformKind = @focus.PlatformKind::MacOS,
  split_overlay_plane~ : Bool = false,
  appearance~ : WindowAppearance = WindowAppearance::System,
  window_handle~ : @wire.WindowHandle = @wire.WindowHandle::new(
    window_id=1,
    host_generation=1,
  ),
  spawn_token~ : UInt64 = 0UL,
) -> AppSession? {
  match root_by_kind(app_kind) {
    Some(root) =>
      Some(
        AppSession::new(
          root,
          width~,
          height~,
          scale_factor~,
          platform~,
          split_overlay_plane~,
          appearance~,
          window_handle~,
          spawn_token~,
        ),
      )
    None => None
  }
}

///|
fn AppSession::apply_layout_patches(
  self : AppSession,
  patches : Array[@layout.LayoutPatch],
) -> Unit {
  ignore(
    @seam.apply_layout_patches(self.core.layout, self.core.scene, patches, on_shaped_text_applied=raw_id => {
      self.scene_active_ids.set(raw_id, ())
    }),
  )
}

///|
fn AppSession::resolve_cursor(self : AppSession) -> @wire.CursorKind {
  self.core.resolve_cursor()
}

///|
fn AppSession::is_modal_active(self : AppSession) -> Bool {
  self.core.focus.trap_depth() > 0 ||
  self.core.a11y.active_modal_root() is Some(_)
}

///|
fn AppSession::collect_text_lifecycle_deltas(
  self : AppSession,
) -> (Array[Int32], Array[Int32]) {
  let drained = self.core.scene.drain_retired_shaped_texts()
  for st in drained {
    let raw_id = st.to_raw()
    if raw_id >= @wire.SHAPED_TEXT_ID_MIN {
      self.scene_active_ids.remove(raw_id)
    }
  }
  let acquired : Array[Int32] = []
  self.scene_active_ids.each((raw_id, _) => {
    if !self.host_confirmed_ids.contains(raw_id) {
      acquired.push(raw_id)
    }
  })
  acquired.sort_by((a, b) => if a < b { -1 } else if a > b { 1 } else { 0 })

  let retired : Array[Int32] = []
  self.host_confirmed_ids.each((raw_id, _) => {
    if !self.scene_active_ids.contains(raw_id) {
      retired.push(raw_id)
    }
  })
  retired.sort_by((a, b) => if a < b { -1 } else if a > b { 1 } else { 0 })
  (acquired, retired)
}

///|
/// Explicitly confirms that the host has applied candidate `frame_seq` on the
/// base plane. In single-plane mode (`split_overlay_plane == false`), immediately
/// advances `host_confirmed_ids` and clears `pending_commit`. In dual-plane mode,
/// `host_confirmed_ids` advances only once BOTH `ack_frame` and `ack_overlay_frame`
/// succeed for `frame_seq`.
pub fn AppSession::ack_frame(
  self : AppSession,
  frame_seq : Int32,
) -> Result[Unit, FrameAckError] {
  if self.disposed {
    return Err(FrameAckError::SessionDisposed)
  }
  match self.pending_commit {
    None => Err(FrameAckError::NoPendingCommit)
    Some(pending) =>
      if pending.base_acked {
        Err(FrameAckError::NoPendingCommit)
      } else if pending.frame_seq != frame_seq {
        Err(
          FrameAckError::FrameSeqMismatch(
            expected=pending.frame_seq,
            actual=frame_seq,
          ),
        )
      } else {
        pending.base_acked = true
        if pending.base_acked && pending.overlay_acked {
          self.host_confirmed_ids.clear()
          pending.candidate_scene_ids.each((raw_id, _) => {
            self.host_confirmed_ids.set(raw_id, ())
          })
          self.pending_commit = None
        }
        Ok(())
      }
  }
}

///|
/// Explicitly confirms that the host has applied candidate `frame_seq` on the
/// overlay plane (`split_overlay_plane == true`). Returns `Err(NoPendingCommit)`
/// in single-plane mode or on duplicate confirmation.
pub fn AppSession::ack_overlay_frame(
  self : AppSession,
  frame_seq : Int32,
) -> Result[Unit, FrameAckError] {
  if self.disposed {
    return Err(FrameAckError::SessionDisposed)
  }
  match self.pending_commit {
    None => Err(FrameAckError::NoPendingCommit)
    Some(pending) =>
      if pending.overlay_acked {
        Err(FrameAckError::NoPendingCommit)
      } else if pending.frame_seq != frame_seq {
        Err(
          FrameAckError::FrameSeqMismatch(
            expected=pending.frame_seq,
            actual=frame_seq,
          ),
        )
      } else {
        pending.overlay_acked = true
        if pending.base_acked && pending.overlay_acked {
          self.host_confirmed_ids.clear()
          pending.candidate_scene_ids.each((raw_id, _) => {
            self.host_confirmed_ids.set(raw_id, ())
          })
          self.pending_commit = None
        }
        Ok(())
      }
  }
}

///|
/// Explicitly rejects candidate `frame_seq`: keeps `host_confirmed_ids` at the
/// last confirmed baseline, discards `pending_commit`, and marks the full viewport
/// (and `OVERLAY_PLANE` when dual-plane is active) dirty so the next frame
/// produces a complete resynchronization candidate.
pub fn AppSession::reject_frame(
  self : AppSession,
  frame_seq : Int32,
) -> Result[Unit, FrameAckError] {
  if self.disposed {
    return Err(FrameAckError::SessionDisposed)
  }
  match self.pending_commit {
    None => Err(FrameAckError::NoPendingCommit)
    Some(pending) =>
      if pending.frame_seq != frame_seq {
        Err(
          FrameAckError::FrameSeqMismatch(
            expected=pending.frame_seq,
            actual=frame_seq,
          ),
        )
      } else {
        self.pending_commit = None
        self.core.scene.mark_full_viewport_dirty()
        if self.core.split_overlay_plane {
          self.core.scene.mark_plane_full_viewport_dirty(OVERLAY_PLANE)
        }
        Ok(())
      }
  }
}

///|
/// Explicitly rejects candidate `frame_seq` on the overlay plane: keeps
/// `host_confirmed_ids` at the last confirmed baseline, discards `pending_commit`,
/// and marks full viewport + `OVERLAY_PLANE` dirty for next-frame resync.
/// Returns `Err(NoPendingCommit)` in single-plane mode or when overlay is already acked.
pub fn AppSession::reject_overlay_frame(
  self : AppSession,
  frame_seq : Int32,
) -> Result[Unit, FrameAckError] {
  if self.disposed {
    return Err(FrameAckError::SessionDisposed)
  }
  match self.pending_commit {
    None => Err(FrameAckError::NoPendingCommit)
    Some(pending) =>
      if pending.overlay_acked {
        Err(FrameAckError::NoPendingCommit)
      } else if pending.frame_seq != frame_seq {
        Err(
          FrameAckError::FrameSeqMismatch(
            expected=pending.frame_seq,
            actual=frame_seq,
          ),
        )
      } else {
        self.pending_commit = None
        self.core.scene.mark_full_viewport_dirty()
        self.core.scene.mark_plane_full_viewport_dirty(OVERLAY_PLANE)
        Ok(())
      }
  }
}

///|
/// Enables or disables dual-plane overlay separation (`BASE_PLANE = 0` vs
/// `OVERLAY_PLANE = 1`), retroactively updating all live `OverlayLayer` roots
/// and marking both planes dirty for full resynchronization on the next frame.
pub fn AppSession::set_split_overlay_plane(
  self : AppSession,
  enabled : Bool,
) -> Unit {
  if self.disposed {
    return
  }
  self.core.split_overlay_plane = enabled
  let target : Int32? = if enabled { Some(OVERLAY_PLANE) } else { None }
  for entry in self.core.overlay_layers {
    if !entry.layer.is_disposed() {
      ignore(self.core.scene.set_plane(entry.layer.root_scene(), target))
    }
  }
  self.core.scene.mark_full_viewport_dirty()
  self.core.scene.mark_plane_full_viewport_dirty(OVERLAY_PLANE)
}

///|
/// Returns `true` iff dual-plane overlay separation is currently enabled.
pub fn AppSession::split_overlay_plane(self : AppSession) -> Bool {
  self.core.split_overlay_plane
}

///|
/// Non-reentrant overlay hit-test at logical coordinates `(x, y)`.
/// Returns `true` when hitting an active overlay panel or intercepting
/// `DismissScrim`/modal backdrop, and `false` on transparent pass-through areas,
/// disposed sessions, or non-finite coordinates.
pub fn AppSession::hit_test_overlay(
  self : AppSession,
  x : Double,
  y : Double,
) -> Bool {
  if self.disposed || x.is_nan() || x.is_inf() || y.is_nan() || y.is_inf() {
    return false
  }
  if self.core.split_overlay_plane {
    @locus.hit_test_plane_xy(self.core.scene, OVERLAY_PLANE, x, y) is Some(_)
  } else {
    for entry in self.core.overlay_layers {
      if !entry.layer.is_disposed() &&
        @locus.hit_test_subtree_xy(
          self.core.scene,
          entry.layer.root_scene(),
          x,
          y,
        )
        is Some(_) {
        return true
      }
    }
    false
  }
}

///|
/// Returns the most recently encoded overlay `FrameCommit` wire buffer, if any.
pub fn AppSession::last_overlay_commit_wire(self : AppSession) -> Bytes? {
  self.last_overlay_commit_wire
}

///|
/// Takes and clears the pending encoded overlay `FrameCommit` wire buffer emitted
/// by the latest frame or teardown (`None` in single-plane mode).
pub fn AppSession::take_pending_overlay_commit_wire(
  self : AppSession,
) -> Bytes? {
  let out = self.pending_overlay_commit_wire
  self.pending_overlay_commit_wire = None
  out
}

///|
/// Single authoritative surface-loss state transition (`D-04` §2): preserves
/// `host_confirmed_ids`, drops any unconfirmed `pending_commit`, and marks the
/// full viewport dirty so the next frame resynchronizes the rebuilt backing surface.
pub fn AppSession::on_surface_lost(self : AppSession) -> Unit {
  if self.disposed {
    return
  }
  self.pending_commit = None
  self.core.scene.mark_full_viewport_dirty()
  if self.core.split_overlay_plane {
    self.core.scene.mark_plane_full_viewport_dirty(OVERLAY_PLANE)
  }
}

///|
priv struct LayoutConvergenceTotals {
  mut visited : Int64
  mut cache_hits : Int64
  mut text_measures : Int64
  mut removes : Int64
  mut upserts : Int64
  mut patches : Int64
}

///|
fn LayoutConvergenceTotals::add_pass(
  self : LayoutConvergenceTotals,
  patches : Int32,
  stats : @layout.SolverStats,
) -> Unit {
  self.visited = self.visited + stats.visited_nodes.to_int64()
  self.cache_hits = self.cache_hits + stats.layout_cache_hits.to_int64()
  self.text_measures = self.text_measures + stats.text_measure_calls.to_int64()
  self.removes = self.removes + stats.emitted_removes.to_int64()
  self.upserts = self.upserts + stats.emitted_upserts.to_int64()
  self.patches = self.patches + patches.to_int64()
}

///|
fn AppSession::prepare_overlay_auto_size(self : AppSession) -> Unit {
  if self.core.overlay_layers.is_empty() {
    return
  }
  let layers = self.core.overlay_layers.copy()
  for entry in layers {
    if !entry.layer.is_disposed() {
      entry.layer.prepare_auto_sized_overlays()
    }
  }
}

///|
fn AppSession::sync_overlay_auto_size(self : AppSession) -> Bool {
  if self.core.overlay_layers.is_empty() {
    return false
  }
  let mut needs_relayout = false
  let layers = self.core.overlay_layers.copy()
  for entry in layers {
    if !entry.layer.is_disposed() {
      if entry.layer.sync_auto_sized_overlays() {
        needs_relayout = true
      }
    }
  }
  needs_relayout
}

///|
fn AppSession::has_pending_overlay_auto_size(self : AppSession) -> Bool {
  for entry in self.core.overlay_layers {
    if !entry.layer.is_disposed() && entry.layer.has_pending_auto_size() {
      return true
    }
  }
  false
}

///|
fn AppSession::compute_layout_with_convergence(
  self : AppSession,
  space_w : @layout.AvailableSpace,
  space_h : @layout.AvailableSpace,
  measurer : &@layout.TextMeasurer,
  scale : Double,
) -> LayoutConvergenceTotals {
  let totals : LayoutConvergenceTotals = {
    visited: 0L,
    cache_hits: 0L,
    text_measures: 0L,
    removes: 0L,
    upserts: 0L,
    patches: 0L,
  }
  self.prepare_overlay_auto_size()
  let pass0_result = self.core.layout.compute_incremental(
    self.root_layout,
    space_w,
    space_h,
    measurer,
    scale_factor=scale,
  )
  let pass0_patches = pass0_result.patches.length()
  if pass0_patches > 0 {
    self.apply_layout_patches(pass0_result.patches)
  }
  totals.add_pass(pass0_patches, pass0_result.stats)
  if pass0_patches > 0 && !self.core.virtual_containers.is_empty() {
    for conv_pass = 0; conv_pass < 4; conv_pass = conv_pass + 1 {
      let snapshot = self.core.virtual_containers.copy()
      let mut eligible_count = 0
      let mut total_changed = 0
      for entry in snapshot {
        if conv_pass < entry.max_passes {
          match entry.sync_fn.get() {
            Some(sync_cb) => {
              eligible_count = eligible_count + 1
              total_changed = total_changed + sync_cb()
            }
            None => ()
          }
        }
      }
      if eligible_count == 0 || total_changed <= 0 {
        break
      }
      self.core.focus.with_deferred_focus_fallback(() => {
        self.core.flush_scheduler()
      })
      self.prepare_overlay_auto_size()
      let pass_result = self.core.layout.compute_incremental(
        self.root_layout,
        space_w,
        space_h,
        measurer,
        scale_factor=scale,
      )
      let p = pass_result.patches.length()
      totals.add_pass(p, pass_result.stats)
      if p > 0 {
        self.apply_layout_patches(pass_result.patches)
      }
    }
  }
  if !self.core.overlay_layers.is_empty() {
    for _ov_pass = 0; _ov_pass < 3; _ov_pass = _ov_pass + 1 {
      if !self.sync_overlay_auto_size() {
        break
      }
      self.core.focus.with_deferred_focus_fallback(() => {
        self.core.flush_scheduler()
      })
      let pass_result = self.core.layout.compute_incremental(
        self.root_layout,
        space_w,
        space_h,
        measurer,
        scale_factor=scale,
      )
      let p = pass_result.patches.length()
      totals.add_pass(p, pass_result.stats)
      if p > 0 {
        self.apply_layout_patches(pass_result.patches)
      } else {
        break
      }
    }
  }
  if !self.core.virtual_containers.is_empty() {
    let snapshot = self.core.virtual_containers.copy()
    for entry in snapshot {
      ignore(entry.clear_target_fn.run())
    }
  }
  if totals.patches > 0L && !self.core.post_layout_hooks.is_empty() {
    let snapshot = self.core.post_layout_hooks.copy()
    for entry in snapshot {
      ignore(entry.cb.run())
    }
  }
  totals
}

///|
/// Runs one incremental frame pass (`scheduler.flush -> layout.compute ->
/// scene apply -> flush_frame -> hover sync -> display list -> FrameCommit wire`).
pub fn AppSession::render_frame_wire(
  self : AppSession,
  measurer : &@layout.TextMeasurer,
) -> Bytes {
  if self.disposed {
    let empty_display = self.wire_encoder.encode_view(
      @locus.DisplayFrame::empty(),
    )
    return @wire.encode_frame_commit_byte_view(
      frame_seq=self.frame_seq,
      is_noop=true,
      has_damage=false,
      has_ops=false,
      cursor=@wire.CursorKind::Arrow,
      scene_acquired_ids=[],
      scene_retired_ids=[],
      display_frame_view=empty_display,
    ).unwrap()
  }
  if self.pending_commit is Some(_) {
    self.pending_commit = None
    self.core.scene.mark_full_viewport_dirty()
    if self.core.split_overlay_plane {
      self.core.scene.mark_plane_full_viewport_dirty(OVERLAY_PLANE)
    }
  }
  self.core.focus.with_deferred_focus_fallback(() => {
    self.core.flush_scheduler()
  })
  let w = self.core.viewport_w.peek()
  let h = self.core.viewport_h.peek()
  let scale = self.core.scale_factor.peek()
  let space_w = @layout.AvailableSpace::definite(w)
  let space_h = @layout.AvailableSpace::definite(h)
  let layout_totals = self.compute_layout_with_convergence(
    space_w, space_h, measurer, scale,
  )
  let total_patches = layout_totals.patches.to_int()
  if total_patches > 0 {
    let scroll_views = self.core.scroll_views.copy()
    for entry in scroll_views {
      if !entry.scroll_view.is_disposed() {
        entry.scroll_view.sync_content_size_from_layout()
      }
    }
  }
  for ed in self.core.editors {
    if ed.view.is_alive() && (total_patches > 0 || ed.view.needs_visual_sync()) {
      ed.view.sync_visuals()
    }
  }
  if self.pending_commit is Some(_) {
    self.pending_commit = None
    self.core.scene.mark_full_viewport_dirty()
    if self.core.split_overlay_plane {
      self.core.scene.mark_plane_full_viewport_dirty(OVERLAY_PLANE)
    }
  }
  self.core.focus.with_deferred_focus_fallback(() => {
    self.core.flush_scheduler()
  })
  let viewport = @locus.Rect::new(0.0, 0.0, w, h)
  if self.needs_initial_full_dirty {
    self.core.scene.mark_full_viewport_dirty()
    if self.core.split_overlay_plane {
      self.core.scene.mark_plane_full_viewport_dirty(OVERLAY_PLANE)
    }
    self.needs_initial_full_dirty = false
  }
  if self.core.images.take_scene_dirty_needed() {
    self.core.scene.mark_full_viewport_dirty()
    if self.core.split_overlay_plane {
      self.core.scene.mark_plane_full_viewport_dirty(OVERLAY_PLANE)
    }
  }
  let split_overlay = self.core.split_overlay_plane
  let mut recomputed_nodes = 0
  let (display_frame, overlay_display_opt) = if !split_overlay {
    let damage = self.core.scene.flush_frame(viewport~)
    recomputed_nodes = self.core.scene.last_flush_recomputed_nodes()
    if total_patches > 0 || recomputed_nodes > 0 {
      let sync_res = self.core.rt.batch(() => {
        self.core.router.sync_hover(self.core.scene)
      })
      if sync_res.events().length() > 0 {
        if self.pending_commit is Some(_) {
          self.pending_commit = None
          self.core.scene.mark_full_viewport_dirty()
        }
        self.core.focus.with_deferred_focus_fallback(() => {
          self.core.flush_scheduler()
        })
        if self.has_pending_overlay_auto_size() {
          ignore(
            self.compute_layout_with_convergence(
              space_w, space_h, measurer, scale,
            ),
          )
        }
        if self.core.images.take_scene_dirty_needed() {
          self.core.scene.mark_full_viewport_dirty()
        }
        let extra_damage = self.core.scene.flush_frame(viewport~)
        recomputed_nodes = recomputed_nodes +
          self.core.scene.last_flush_recomputed_nodes()
        for r in extra_damage {
          damage.push(r)
        }
      }
    }
    let df = @locus.build_display_list(
      self.core.scene,
      damage,
      config=@locus.DisplayListConfig::with_pixel_snap(scale),
    )
    (df, None)
  } else {
    let plane_damages = self.core.scene.flush_frame_by_plane(viewport~)
    let base_damage = match plane_damages.get(@locus.BASE_PLANE) {
      Some(arr) => arr
      None => []
    }
    let overlay_damage = match plane_damages.get(OVERLAY_PLANE) {
      Some(arr) => arr
      None => []
    }
    recomputed_nodes = self.core.scene.last_flush_recomputed_nodes()
    if total_patches > 0 || recomputed_nodes > 0 {
      let sync_res = self.core.rt.batch(() => {
        self.core.router.sync_hover(self.core.scene)
      })
      if sync_res.events().length() > 0 {
        if self.pending_commit is Some(_) {
          self.pending_commit = None
          self.core.scene.mark_full_viewport_dirty()
          self.core.scene.mark_plane_full_viewport_dirty(OVERLAY_PLANE)
        }
        self.core.focus.with_deferred_focus_fallback(() => {
          self.core.flush_scheduler()
        })
        if self.has_pending_overlay_auto_size() {
          ignore(
            self.compute_layout_with_convergence(
              space_w, space_h, measurer, scale,
            ),
          )
        }
        if self.core.images.take_scene_dirty_needed() {
          self.core.scene.mark_full_viewport_dirty()
          self.core.scene.mark_plane_full_viewport_dirty(OVERLAY_PLANE)
        }
        let extra_planes = self.core.scene.flush_frame_by_plane(viewport~)
        recomputed_nodes = recomputed_nodes +
          self.core.scene.last_flush_recomputed_nodes()
        match extra_planes.get(@locus.BASE_PLANE) {
          Some(rects) =>
            for r in rects {
              base_damage.push(r)
            }
          None => ()
        }
        match extra_planes.get(OVERLAY_PLANE) {
          Some(rects) =>
            for r in rects {
              overlay_damage.push(r)
            }
          None => ()
        }
      }
    }
    let cfg = @locus.DisplayListConfig::with_pixel_snap(scale)
    let base_df = @locus.build_display_list_for_plane(
      self.core.scene,
      @locus.BASE_PLANE,
      base_damage,
      config=cfg,
    )
    let overlay_df = @locus.build_display_list_for_plane(
      self.core.scene,
      OVERLAY_PLANE,
      overlay_damage,
      config=cfg,
    )
    (base_df, Some(overlay_df))
  }
  // Run pre-sync accessibility hooks (e.g. virtual row indices & tree metadata)
  // and synchronize live mounted editors' text & UTF-16 selection into A11yTree.
  let pre_a11y_hooks = self.core.pre_a11y_hooks.copy()
  for h in pre_a11y_hooks {
    ignore(h.cb.run())
  }
  for ed in self.core.editors {
    if ed.a11y_node.is_valid() && ed.view.is_alive() {
      let st = ed.view.state()
      let sel = st.selected_range()
      ignore(
        self.core.a11y.set_value(ed.a11y_node, ed.view.rendered_display_text()),
      )
      ignore(self.core.a11y.set_secure(ed.a11y_node, ed.view.is_secure()))
      ignore(self.core.a11y.set_selection(ed.a11y_node, sel.start, sel.end))
    }
  }
  let geometry_changed = total_patches > 0 || recomputed_nodes > 0
  let a11y_patch = self.core.a11y.sync(
    scene=self.core.scene,
    focus=self.core.focus,
    geometry_changed~,
  )
  self.last_a11y_patch = Some(a11y_patch)
  if !a11y_patch.is_empty() {
    let a11y_wire = encode_a11y_patch_to_wire(a11y_patch)
    self.last_a11y_update_wire = Some(a11y_wire)
    self.pending_a11y_update_wire = Some(a11y_wire)
  } else {
    self.pending_a11y_update_wire = None
  }
  let menu_patch = self.core.menu_bar.sync(
    platform=self.core.focus.platform(),
    modal_active=self.is_modal_active(),
  )
  self.last_menu_patch = Some(menu_patch)
  if !menu_patch.is_empty() {
    let menu_wire = @wire.encode_menu_update(menu_patch.to_wire()).unwrap()
    self.last_menu_update_wire = Some(menu_wire)
    self.pending_menu_update_wire = Some(menu_wire)
  } else {
    self.pending_menu_update_wire = None
  }
  match self.core.images.sync() {
    Some(img_update) => {
      let img_wire = @wire.encode_image_update(img_update).unwrap()
      self.last_image_update = Some(img_update)
      self.last_image_update_wire = Some(img_wire)
      self.pending_image_update_wire = Some(img_wire)
    }
    None => self.pending_image_update_wire = None
  }
  match self.core.native_slots.sync(scene=self.core.scene) {
    Some(slot_update) => {
      let slot_wire = @wire.encode_native_slot_update(slot_update).unwrap()
      self.last_native_slot_update = Some(slot_update)
      self.last_native_slot_update_wire = Some(slot_wire)
      self.pending_native_slot_update_wire = Some(slot_wire)
    }
    None => self.pending_native_slot_update_wire = None
  }
  let (acquired, retired) = self.collect_text_lifecycle_deltas()
  let cursor = self.resolve_cursor()
  self.current_cursor = cursor
  let seq = self.frame_seq
  self.frame_seq = seq + 1
  let candidate_snapshot : Map[Int32, Unit] = Map([])
  self.scene_active_ids.each((raw_id, _) => candidate_snapshot.set(raw_id, ()))
  self.pending_commit = Some({
    frame_seq: seq,
    candidate_scene_ids: candidate_snapshot,
    base_acked: false,
    overlay_acked: !split_overlay,
  })
  let display_view = self.wire_encoder.encode_view(display_frame)
  let commit_wire = @wire.encode_frame_commit_byte_view(
    frame_seq=seq,
    is_noop=display_frame.is_noop(),
    has_damage=display_frame.has_damage(),
    has_ops=display_frame.has_ops(),
    cursor~,
    scene_acquired_ids=acquired,
    scene_retired_ids=retired,
    display_frame_view=display_view,
  ).unwrap()
  match overlay_display_opt {
    Some(overlay_df) => {
      let overlay_view = self.wire_encoder.encode_view(overlay_df)
      let overlay_wire = @wire.encode_frame_commit_byte_view(
        frame_seq=seq,
        is_noop=overlay_df.is_noop(),
        has_damage=overlay_df.has_damage(),
        has_ops=overlay_df.has_ops(),
        cursor~,
        scene_acquired_ids=[],
        scene_retired_ids=[],
        display_frame_view=overlay_view,
      ).unwrap()
      self.last_overlay_commit_wire = Some(overlay_wire)
      self.pending_overlay_commit_wire = Some(overlay_wire)
    }
    None => self.pending_overlay_commit_wire = None
  }
  let mut damage_area = 0.0
  for r in display_frame.damage_rects() {
    damage_area = damage_area + r.width() * r.height()
  }
  self.last_stats = {
    frame_seq: seq,
    layout_patches: layout_totals.patches.to_int(),
    layout_upserts: layout_totals.upserts.to_int(),
    layout_removes: layout_totals.removes.to_int(),
    layout_visited_nodes: layout_totals.visited.to_int(),
    layout_cache_hits: layout_totals.cache_hits.to_int(),
    text_measure_calls: layout_totals.text_measures.to_int(),
    scene_recomputed_nodes: recomputed_nodes,
    damage_rect_count: display_frame.damage_rect_count(),
    damage_area,
    op_count: display_frame.op_count(),
    is_noop: display_frame.is_noop(),
    has_damage: display_frame.has_damage(),
    has_ops: display_frame.has_ops(),
    scene_acquired_count: acquired.length(),
    scene_retired_count: retired.length(),
    cursor,
    commit_bytes: commit_wire.length(),
  }
  commit_wire
}

///|
/// Dispatches a decoded `HostEvent` inside `@delta.Runtime::batch` WITHOUT
/// triggering layout solve, `SceneGraph::flush_frame`, or `FrameCommit` wire
/// encoding (enabling high-frequency input coalescing onto VSync ticks).
/// Returns `None` for regular events; `HostEvent::Close` immediately performs
/// no-next-frame teardown and returns `Some(teardown_commit_bytes)`.
pub fn AppSession::dispatch_event_only(
  self : AppSession,
  event : @wire.HostEvent,
  measurer : &@layout.TextMeasurer,
) -> Bytes? {
  if self.disposed {
    return None
  }
  self.last_key_handled = false
  match event {
    Close => return Some(self.destroy_wire(measurer))
    CloseRequested =>
      if self.evaluate_close_requested() {
        return Some(self.destroy_wire(measurer))
      } else {
        return None
      }
    SurfaceLost => {
      self.on_surface_lost()
      return None
    }
    _ => ()
  }
  self.core.rt.batch(() => {
    match event {
      PointerMove(pointer_id~, x~, y~, modifiers~) => {
        self.core.sync_pointer_before_dispatch(pointer_id)
        ignore(
          self.core.router.dispatch(
            self.core.scene,
            @locus.PointerInput::move_to(
              @locus.Vec2::new(x, y),
              pointer_id~,
              modifiers=decode_key_modifiers(modifiers),
            ),
          ),
        )
        self.core.sync_pointer_after_dispatch(pointer_id)
      }
      PointerDown(pointer_id~, x~, y~, button~, click_count~, modifiers~) => {
        self.core.sync_pointer_before_dispatch(pointer_id)
        ignore(
          self.core.router.dispatch(
            self.core.scene,
            @locus.PointerInput::down(
              @locus.Vec2::new(x, y),
              pointer_id~,
              button~,
              click_count~,
              modifiers=decode_key_modifiers(modifiers),
            ),
          ),
        )
        self.core.sync_all_editors_internal_text_changes()
        self.core.sync_pointer_after_dispatch(pointer_id)
      }
      PointerUp(pointer_id~, x~, y~, button~, click_count~, modifiers~) => {
        self.core.sync_pointer_before_dispatch(pointer_id)
        ignore(
          self.core.router.dispatch(
            self.core.scene,
            @locus.PointerInput::up(
              @locus.Vec2::new(x, y),
              pointer_id~,
              button~,
              click_count~,
              modifiers=decode_key_modifiers(modifiers),
            ),
          ),
        )
        self.core.sync_pointer_after_dispatch(pointer_id)
      }
      PointerLeaveViewport(pointer_id~) => {
        self.core.sync_pointer_before_dispatch(pointer_id)
        ignore(
          self.core.router.pointer_leave_viewport(self.core.scene, pointer_id),
        )
        self.core.sync_pointer_after_dispatch(pointer_id)
      }
      Resize(width~, height~, scale_factor~) =>
        if width > 0.0 &&
          height > 0.0 &&
          scale_factor > 0.0 &&
          !width.is_nan() &&
          !height.is_nan() &&
          !scale_factor.is_nan() &&
          !width.is_inf() &&
          !height.is_inf() &&
          !scale_factor.is_inf() {
          let prev_w = self.core.viewport_w.peek()
          let prev_h = self.core.viewport_h.peek()
          let prev_scale = self.core.scale_factor.peek()
          let size_changed = width != prev_w || height != prev_h
          let scale_changed = scale_factor != prev_scale
          if scale_changed {
            self.core.text_nodes.each((node_id, _) => {
              ignore(self.core.layout.invalidate_text_measurement(node_id))
            })
            for ed in self.core.editors {
              if ed.view.is_alive() {
                ed.view.mark_visuals_dirty()
              }
            }
          }
          if size_changed {
            self.core.viewport_w.set(width)
            self.core.viewport_h.set(height)
            ignore(
              self.core.a11y.set_bounds(
                self.core.a11y.root_id(),
                @locus.Rect::new(0.0, 0.0, width, height),
              ),
            )
          }
          if scale_changed {
            self.core.scale_factor.set(scale_factor)
          }
          if size_changed || scale_changed {
            self.core.scene.mark_full_viewport_dirty()
            if self.core.split_overlay_plane {
              self.core.scene.mark_plane_full_viewport_dirty(OVERLAY_PLANE)
            }
          }
        }
      TriggerClearLastNode => {
        let hooks = self.core.clear_hooks.copy()
        for h in hooks {
          ignore(h.cb.run())
        }
      }
      TriggerVisualOnlyUpdate => {
        let hooks = self.core.visual_hooks.copy()
        for h in hooks {
          ignore(h.cb.run())
        }
      }
      ProbeStep(step~) =>
        if step >= @wire.PROBE_STEP_MIN && step <= @wire.PROBE_STEP_MAX {
          let hooks = self.core.probe_hooks.copy()
          for h in hooks {
            ignore(h.cb.call(step))
          }
        }
      PointerWheel(pointer_id~, x~, y~, delta_x~, delta_y~, modifiers~) => {
        self.core.sync_pointer_before_dispatch(pointer_id)
        ignore(
          self.core.router.dispatch(
            self.core.scene,
            @locus.PointerInput::wheel(
              @locus.Vec2::new(x, y),
              delta_x,
              delta_y,
              pointer_id~,
              modifiers=decode_key_modifiers(modifiers),
            ),
          ),
        )
        self.core.sync_pointer_after_dispatch(pointer_id)
      }
      PointerCancel(pointer_id~) => {
        self.core.sync_pointer_before_dispatch(pointer_id)
        ignore(
          self.core.router.dispatch(
            self.core.scene,
            @locus.PointerInput::cancel(pointer_id~),
          ),
        )
        self.core.sync_pointer_after_dispatch(pointer_id)
      }
      CaretBlinkTick => {
        // Touches ONLY `scene_caret` visibility when idle (zero layout/remeasure, <1000 px² in 4K).
        match self.core.focused_editor() {
          Some(ed) if !ed.view.is_read_only() =>
            ignore(ed.view.toggle_caret_blink())
          _ => ()
        }
        // Step active smooth scrolls / already-due timers at the current clock
        // without forging or advancing `clock_ms` (`D-04`, `N-02`).
        if self.core.has_active_timers_or_animations() {
          ignore(self.core.step_timers_and_animations_at_current_clock())
        }
      }
      KeyEvent(key_kind~, key_code_tag~, key_arg~, modifiers~, text~) => {
        let key_ev = decode_wire_key_event(
          key_kind, key_code_tag, key_arg, modifiers, text,
        )
        let res = self.core.focus.dispatch_key(key_ev)
        let handled = if res.handled {
          true
        } else {
          self.core.menu_bar.dispatch_shortcut(
            self.core.focus.platform(),
            key_ev,
            modal_active=self.is_modal_active(),
          )
        }
        self.last_key_handled = handled
      }
      ImeSetMarkedText(
        text~,
        sub_sel_start~,
        sub_sel_len~,
        rep_start~,
        rep_len~,
      ) =>
        match self.core.focused_editor() {
          Some(ed) if !ed.view.is_read_only() => {
            let sub_start = if sub_sel_start < 0 { 0 } else { sub_sel_start }
            let sub_end = saturating_range_end(sub_start, sub_sel_len)
            let is_cancel = match ed.view.state().composition() {
              Some(c) =>
                text.is_empty() &&
                c.original_replaced_text.is_empty() &&
                (
                  rep_start < 0 ||
                  (
                    rep_start == c.marked_range().start &&
                    saturating_range_end(rep_start, rep_len) ==
                    c.marked_range().end
                  )
                )
              None => false
            }
            self.core.with_editor_user_edit(ed.id, is_cancel~, () => {
              if rep_start < 0 {
                ed.view.set_marked_text(text, sub_start, sub_end)
              } else {
                let rep_end = saturating_range_end(rep_start, rep_len)
                ed.view.set_marked_text(
                  text,
                  sub_start,
                  sub_end,
                  replacement_range=@editor.TextRange::new(rep_start, rep_end),
                )
              }
            })
          }
          _ => ()
        }
      ImeUpdateComposition(text~, cursor_pos~) =>
        match self.core.focused_editor() {
          Some(ed) if !ed.view.is_read_only() => {
            let safe_pos = if cursor_pos < 0 { 0 } else { cursor_pos }
            let is_cancel = match ed.view.state().composition() {
              Some(c) => text.is_empty() && c.original_replaced_text.is_empty()
              None => false
            }
            self.core.with_editor_user_edit(ed.id, is_cancel~, () => {
              ed.view.update_composition(text, safe_pos)
            })
          }
          _ => ()
        }
      ImeUnmarkText =>
        match self.core.focused_editor() {
          Some(ed) if !ed.view.is_read_only() =>
            self.core.with_editor_user_edit(ed.id, () => {
              ignore(ed.view.unmark_text())
            })
          _ => ()
        }
      ImeCancelComposition =>
        match self.core.focused_editor() {
          Some(ed) if !ed.view.is_read_only() =>
            self.core.with_editor_user_edit(ed.id, is_cancel=true, () => {
              ignore(ed.view.cancel_composition())
            })
          _ => ()
        }
      ImeInsertText(text~, rep_start~, rep_len~) =>
        match self.core.focused_editor() {
          Some(ed) if !ed.view.is_read_only() =>
            self.core.with_editor_user_edit(ed.id, () => {
              if rep_start < 0 {
                ignore(ed.view.insert_text(text))
              } else {
                let rep_end = saturating_range_end(rep_start, rep_len)
                ignore(
                  ed.view.insert_text(
                    text,
                    replacement_range=@editor.TextRange::new(rep_start, rep_end),
                  ),
                )
              }
            })
          _ => ()
        }
      WorkspaceAction(action~, arg0~, arg1~) => {
        let hooks = self.core.workspace_hooks.copy()
        for h in hooks {
          match h.cb.get() {
            Some(f) => f(action, arg0, arg1)
            None => ()
          }
        }
      }
      ClipboardPaste(text~) =>
        match self.core.focused_editor() {
          Some(ed) if !ed.view.is_read_only() =>
            self.core.with_editor_user_edit(ed.id, () => {
              ignore(ed.view.paste(text))
            })
          _ => ()
        }
      A11yAction(node_id~, action~, text~) =>
        match
          (
            @a11y.A11yNodeId::from_raw(node_id),
            @a11y.A11yAction::from_wire_parts(action, text),
          ) {
          (Some(aid), Some(act)) =>
            ignore(
              self.core.a11y.dispatch_action(aid, act, focus=self.core.focus),
            )
          _ => ()
        }
      MenuCommand(command_id~, source~) =>
        match
          (
            @shell.MenuCommandId::from_raw(command_id),
            @shell.MenuCommandSource::from_tag(source),
          ) {
          (Some(cid), Some(src)) =>
            ignore(
              self.core.menu_bar.dispatch_command(
                cid,
                modal_active=self.is_modal_active(),
                source=src,
              ),
            )
          _ => ()
        }
      DragEnter(x~, y~, allowed_effects~, data_kind~, modifiers~, text~, paths~) => {
        let payload = @shell.DragPayload::new(data_kind~, text~, paths~)
        ignore(
          self.core.drop_router.handle_drag_enter_xy(
            self.core.scene,
            x,
            y,
            allowed_effects,
            modifiers,
            payload,
            modal_active=self.is_modal_active(),
          ),
        )
      }
      DragOver(x~, y~, allowed_effects~, data_kind~, modifiers~, text~, paths~) => {
        let payload = @shell.DragPayload::new(data_kind~, text~, paths~)
        ignore(
          self.core.drop_router.handle_drag_over_xy(
            self.core.scene,
            x,
            y,
            allowed_effects,
            modifiers,
            payload,
            modal_active=self.is_modal_active(),
          ),
        )
      }
      DragLeave => self.core.drop_router.handle_drag_leave()
      DragDrop(x~, y~, allowed_effects~, data_kind~, modifiers~, text~, paths~) => {
        let payload = @shell.DragPayload::new(data_kind~, text~, paths~)
        ignore(
          self.core.drop_router.handle_drag_drop_xy(
            self.core.scene,
            x,
            y,
            allowed_effects,
            modifiers,
            payload,
            modal_active=self.is_modal_active(),
          ),
        )
      }
      ExternalFocusChanged(slot_id~, focused~) => {
        ignore(slot_id)
        if focused {
          self.core.clear_internal_focus_for_native_slot()
        }
      }
      ChildPopupDismissRequested(popup_id~) =>
        if popup_id >= 1 {
          let handlers = self.core.child_popup_dismiss_handlers.copy()
          for entry in handlers {
            ignore(entry.cb.call(popup_id))
          }
        }
      SystemAppearanceChanged(dark~) =>
        if self.core.system_dark.peek() != dark {
          self.core.system_dark.set(dark)
        }
      IdleTick | Close | CloseRequested | SurfaceLost => ()
    }
  })
  None
}

///|
/// Dispatches a decoded `HostEvent` inside `@delta.Runtime::batch` and produces
/// the resulting downlink `FrameCommit` wire buffer (or performs immediate
/// no-next-frame teardown on `HostEvent::Close`).
pub fn AppSession::dispatch_event(
  self : AppSession,
  event : @wire.HostEvent,
  measurer : &@layout.TextMeasurer,
) -> Bytes {
  match self.dispatch_event_only(event, measurer) {
    Some(teardown_bytes) => teardown_bytes
    None => self.render_frame_wire(measurer)
  }
}

///|
/// Decodes raw uplink `HostEvent` wire bytes strictly before dispatching WITHOUT
/// triggering layout solve or `FrameCommit` encoding (except `HostEvent::Close`,
/// which immediately tears down and returns `Ok(Some(teardown_bytes))`).
pub fn AppSession::dispatch_event_wire_only(
  self : AppSession,
  event_bytes : Bytes,
  measurer : &@layout.TextMeasurer,
) -> Result[Bytes?, @wire.ProtocolError] {
  match @wire.decode_host_event(event_bytes) {
    Ok(ev) => Ok(self.dispatch_event_only(ev, measurer))
    Err(e) => Err(e)
  }
}

///|
/// Decodes raw uplink `HostEvent` wire bytes strictly before dispatching.
/// Malformed/truncated/NaN packets are rejected cleanly without mutating state.
pub fn AppSession::dispatch_event_wire(
  self : AppSession,
  event_bytes : Bytes,
  measurer : &@layout.TextMeasurer,
) -> Result[Bytes, @wire.ProtocolError] {
  match @wire.decode_host_event(event_bytes) {
    Ok(ev) => Ok(self.dispatch_event(ev, measurer))
    Err(e) => Err(e)
  }
}

///|
/// Performs strict window teardown with NO next frame: disposes root scope,
/// flushes scheduler, releases retired layout shaped texts, disposes router and
/// scene graph, drains all retired scene shaped texts, and emits a final no-op
/// `FrameCommit` carrying every remaining `scene_retired_ids` so the host frees
/// all native text objects to zero.
pub fn AppSession::destroy_wire(
  self : AppSession,
  measurer : &@layout.TextMeasurer,
) -> Bytes {
  if !self.disposed {
    let had_focus = self.core.a11y.focused_id().is_valid()
    let had_modal = self.core.a11y.active_modal_root() is Some(_)
    let next_a11y_seq = self.core.a11y.seq() + 1
    let next_menu_seq = self.core.menu_bar.seq() + 1
    self.disposed = true
    self.core.disposed = true
    self.last_key_handled = false
    self.root_scope.dispose()
    self.core.clear_slot_roots()
    if self.pending_commit is Some(_) {
      self.pending_commit = None
      self.core.scene.mark_full_viewport_dirty()
    }
    self.core.flush_scheduler()
    ignore(self.core.layout.release_retired_shaped_texts(measurer))
    self.core.menu_bar.dispose()
    self.core.drop_router.dispose()
    self.core.a11y.dispose()
    self.core.focus.dispose()
    self.core.router.dispose()
    self.core.scene.dispose()
    ignore(self.core.scene.drain_retired_shaped_texts())
    self.scene_active_ids.clear()
    self.pending_commit = None
    self.last_a11y_patch = None
    self.last_menu_patch = None
    let reset_wire = @wire.encode_a11y_update(
      @wire.A11yUpdateWire::new(
        seq=next_a11y_seq,
        root_id=0,
        focused_id=0,
        active_modal_id=0,
        full_reset=true,
        focus_changed=had_focus,
        modal_changed=had_modal,
        removed_ids=[],
        upserts=[],
      ),
    ).unwrap()
    self.last_a11y_update_wire = Some(reset_wire)
    self.pending_a11y_update_wire = Some(reset_wire)
    let menu_reset_wire = @wire.encode_menu_update(
      @wire.MenuUpdateWire::new(
        seq=next_menu_seq,
        full_reset=true,
        modal_active=false,
        root_ids=[],
        removed_ids=[],
        upserts=[],
      ),
    ).unwrap()
    self.last_menu_update_wire = Some(menu_reset_wire)
    self.pending_menu_update_wire = Some(menu_reset_wire)
    let image_reset = self.core.images.dispose_reset_update()
    let image_reset_wire = @wire.encode_image_update(image_reset).unwrap()
    self.last_image_update = Some(image_reset)
    self.last_image_update_wire = Some(image_reset_wire)
    self.pending_image_update_wire = Some(image_reset_wire)
    let native_slot_reset = self.core.native_slots.dispose_reset_update()
    self.core.native_slots.dispose()
    let native_slot_reset_wire = @wire.encode_native_slot_update(
      native_slot_reset,
    ).unwrap()
    self.last_native_slot_update = Some(native_slot_reset)
    self.last_native_slot_update_wire = Some(native_slot_reset_wire)
    self.pending_native_slot_update_wire = Some(native_slot_reset_wire)
    let retired : Array[Int32] = []
    self.host_confirmed_ids.each((raw_id, _) => retired.push(raw_id))
    self.host_confirmed_ids.clear()
    retired.sort_by((a, b) => if a < b { -1 } else if a > b { 1 } else { 0 })
    self.core.text_nodes.clear()
    self.core.cursors.clear_all()
    for ed in self.core.editors {
      ed.on_change.clear()
      ed.on_input.clear()
      ed.on_submit.clear()
      ed.bind_value_getter.clear()
      ed.last_ime_on_input_echo.val = None
      match ed.bind_value_effect.val {
        Some(eff) => {
          eff.dispose()
          ed.bind_value_effect.val = None
        }
        None => ()
      }
      match ed.bind_secure_effect.val {
        Some(eff) => {
          eff.dispose()
          ed.bind_secure_effect.val = None
        }
        None => ()
      }
      match ed.bind_style_effect.val {
        Some(eff) => {
          eff.dispose()
          ed.bind_style_effect.val = None
        }
        None => ()
      }
    }
    self.core.editors.clear()
    self.core.editors.shrink_to_fit()
    self.core.overlay_layers.clear()
    self.core.overlay_layers.shrink_to_fit()
    self.core.scroll_views.clear()
    self.core.scroll_views.shrink_to_fit()
    self.core.tooltips.clear()
    self.core.tooltips.shrink_to_fit()
    for entry in self.core.virtual_containers {
      entry.sync_fn.clear()
      entry.clear_target_fn.clear()
    }
    self.core.virtual_containers.clear()
    self.core.virtual_containers.shrink_to_fit()
    for entry in self.core.clear_hooks {
      entry.cb.clear()
    }
    self.core.clear_hooks.clear()
    self.core.clear_hooks.shrink_to_fit()
    for entry in self.core.visual_hooks {
      entry.cb.clear()
    }
    self.core.visual_hooks.clear()
    self.core.visual_hooks.shrink_to_fit()
    for entry in self.core.probe_hooks {
      entry.cb.clear()
    }
    self.core.probe_hooks.clear()
    self.core.probe_hooks.shrink_to_fit()
    for entry in self.core.workspace_hooks {
      entry.cb.clear()
    }
    self.core.workspace_hooks.clear()
    self.core.workspace_hooks.shrink_to_fit()
    for entry in self.core.pre_a11y_hooks {
      entry.cb.clear()
    }
    self.core.pre_a11y_hooks.clear()
    self.core.pre_a11y_hooks.shrink_to_fit()
    for entry in self.core.post_layout_hooks {
      entry.cb.clear()
    }
    self.core.post_layout_hooks.clear()
    self.core.post_layout_hooks.shrink_to_fit()
    for entry in self.core.close_interceptors {
      entry.cb.clear()
    }
    self.core.close_interceptors.clear()
    self.core.close_interceptors.shrink_to_fit()
    for entry in self.core.child_popup_dismiss_handlers {
      entry.cb.clear()
    }
    self.core.child_popup_dismiss_handlers.clear()
    self.core.child_popup_dismiss_handlers.shrink_to_fit()
    for entry in self.core.user_timers {
      entry.active = false
      entry.callback.clear()
    }
    self.core.user_timers.clear()
    self.core.user_timers.shrink_to_fit()
    self.core.user_timer_scopes.clear()
    self.core.request_frame_hook.val = None
    self.core.lifecycle_hook.val = None
    self.core.lifecycle_requests.clear()
    self.core.lifecycle_requests.shrink_to_fit()
    self.core.draining_lifecycle = false
    self.core.frame_requested = false
    self.core.captured_pointer_ids.clear()
    self.core.captured_pointer_ids.shrink_to_fit()
    self.core.active_pointer_id = 0
    self.core.menu_bar_owner_gen = 0
    self.core.snapshot_provider.val = None
    self.core.text_query.inner = None
    self.core.clipboard_write.val = None
    self.core.clipboard_read.val = None
    self.current_cursor = @wire.CursorKind::Arrow
    let empty_display = self.wire_encoder.encode_view(
      @locus.DisplayFrame::empty(),
    )
    let seq = self.frame_seq
    self.frame_seq = seq + 1
    let commit_wire = @wire.encode_frame_commit_byte_view(
      frame_seq=seq,
      is_noop=true,
      has_damage=false,
      has_ops=false,
      cursor=@wire.CursorKind::Arrow,
      scene_acquired_ids=[],
      scene_retired_ids=retired,
      display_frame_view=empty_display,
    ).unwrap()
    if self.core.split_overlay_plane {
      let overlay_teardown_wire = @wire.encode_frame_commit_byte_view(
        frame_seq=seq,
        is_noop=true,
        has_damage=false,
        has_ops=false,
        cursor=@wire.CursorKind::Arrow,
        scene_acquired_ids=[],
        scene_retired_ids=[],
        display_frame_view=empty_display,
      ).unwrap()
      self.last_overlay_commit_wire = Some(overlay_teardown_wire)
      self.pending_overlay_commit_wire = Some(overlay_teardown_wire)
    } else {
      self.pending_overlay_commit_wire = None
    }
    self.last_stats = {
      frame_seq: seq,
      layout_patches: 0,
      layout_upserts: 0,
      layout_removes: 0,
      layout_visited_nodes: 0,
      layout_cache_hits: 0,
      text_measure_calls: 0,
      scene_recomputed_nodes: 0,
      damage_rect_count: 0,
      damage_area: 0.0,
      op_count: 0,
      is_noop: true,
      has_damage: false,
      has_ops: false,
      scene_acquired_count: 0,
      scene_retired_count: retired.length(),
      cursor: @wire.CursorKind::Arrow,
      commit_bytes: commit_wire.length(),
    }
    return commit_wire
  }
  self.render_frame_wire(measurer)
}

///|
/// Requests a frame wake for this session (`D-01`).
pub fn AppSession::request_frame(self : AppSession) -> Bool {
  if self.disposed {
    return false
  }
  self.core.request_frame()
}

///|
/// Attaches or clears the native wake delegate invoked by `request_frame`.
pub fn AppSession::set_request_frame_handler(
  self : AppSession,
  handler : (() -> Bool)?,
) -> Unit {
  if !self.disposed {
    self.core.request_frame_hook.val = handler
  }
}

///|
/// Returns and resets whether `request_frame()` was called since the last check.
pub fn AppSession::take_frame_requested(self : AppSession) -> Bool {
  let prev = self.core.frame_requested
  self.core.frame_requested = false
  prev
}

///|
/// Returns total `request_frame()` invocations recorded on this session.
pub fn AppSession::request_frame_count(self : AppSession) -> Int32 {
  self.core.request_frame_count
}

///|
/// Evaluates all live `on_close_requested` interceptors inside `@delta.Runtime::batch`.
/// Returns `true` if no interceptor is registered or all live interceptors return `true`
/// (approved); returns `false` if any live interceptor returns `false` (vetoed) or the
/// session is already disposed.
pub fn AppSession::evaluate_close_requested(self : AppSession) -> Bool {
  if self.disposed {
    return false
  }
  self.last_key_handled = false
  let mut approved = true
  self.core.rt.batch(() => {
    let interceptors = self.core.close_interceptors.copy()
    for entry in interceptors {
      match entry.cb.get() {
        Some(f) => if !f() { approved = false }
        None => ()
      }
    }
  })
  approved
}

///|
/// Attaches or clears the native lifecycle delegate invoked by deferred window
/// lifecycle requests (`D-04`).
pub fn AppSession::set_lifecycle_handler(
  self : AppSession,
  handler : ((WindowLifecycleRequest) -> Bool)?,
) -> Unit {
  if !self.disposed {
    self.core.lifecycle_hook.val = handler
  }
}

///|
/// Drains and returns all queued `WindowLifecycleRequest`s recorded when no
/// native lifecycle hook is installed.
pub fn AppSession::drain_lifecycle_requests(
  self : AppSession,
) -> Array[WindowLifecycleRequest] {
  let out = self.core.lifecycle_requests.copy()
  self.core.lifecycle_requests.clear()
  self.core.lifecycle_requests.shrink_to_fit()
  out
}

///|
/// Returns the pre-allocated generational `@wire.WindowHandle` for this session (`D-01`).
pub fn AppSession::window_handle(self : AppSession) -> @wire.WindowHandle {
  self.core.window_handle
}

///|
/// Returns the opaque `UInt64` spawn token passed when opening this session (`D-01`).
pub fn AppSession::spawn_token(self : AppSession) -> UInt64 {
  self.core.spawn_token
}

///|
/// Requests the host to asynchronously open a new top-level window (`D-04`, `D-01`).
pub fn AppSession::request_open_window(
  self : AppSession,
  app_kind~ : Int32 = APP_KIND_CUSTOM,
  width~ : Double = 800.0,
  height~ : Double = 600.0,
  title~ : String = "",
  flags~ : Int32 = 0,
  spawn_token~ : UInt64 = 0UL,
) -> Bool {
  if self.disposed {
    return false
  }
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
/// Requests the host to asynchronously raise and bring `target` window to front (`D-01`).
pub fn AppSession::request_raise_window(
  self : AppSession,
  target : @wire.WindowHandle,
) -> Bool {
  if self.disposed {
    return false
  }
  self.core.request_raise_window(target)
}

///|
/// Clears internal focus and requests the host to focus the live, visible
/// `NativeSurfaceSlot` identified by `slot_id` (`REQ-04`, `D-04`).
pub fn AppSession::request_focus_native_slot(
  self : AppSession,
  slot_id : Int32,
) -> Bool {
  if self.disposed {
    return false
  }
  self.core.request_focus_native_slot(slot_id)
}

///|
/// Requests the host to asynchronously open a child popup window (`D-04`).
pub fn AppSession::request_open_child_popup(
  self : AppSession,
  popup_id~ : Int32,
  x~ : Double,
  y~ : Double,
  width~ : Double,
  height~ : Double,
  flags~ : Int32 = 0,
) -> Bool {
  if self.disposed {
    return false
  }
  self.core.request_open_child_popup(popup_id~, x~, y~, width~, height~, flags~)
}

///|
/// Requests the host to asynchronously update an existing child popup's frame (`D-04`).
pub fn AppSession::request_update_child_popup_frame(
  self : AppSession,
  popup_id~ : Int32,
  x~ : Double,
  y~ : Double,
  width~ : Double,
  height~ : Double,
  visible~ : Bool = true,
) -> Bool {
  if self.disposed {
    return false
  }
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
/// Requests the host to asynchronously update this window's OS title (`D-04`).
pub fn AppSession::request_set_window_title(
  self : AppSession,
  title : String,
) -> Bool {
  if self.disposed {
    return false
  }
  self.core.request_set_window_title(title)
}

///|
/// Requests the host to asynchronously close this window (`D-04`).
pub fn AppSession::request_close_window(
  self : AppSession,
  force~ : Bool = false,
) -> Bool {
  if self.disposed {
    return false
  }
  self.core.request_close_window(force~)
}

///|
/// Requests the host to switch this window's preferred chrome appearance at runtime (`F-04`).
pub fn AppSession::request_set_appearance(
  self : AppSession,
  appearance : WindowAppearance,
) -> Bool {
  if self.disposed {
    return false
  }
  self.core.request_set_appearance(appearance)
}

///|
/// Returns this window's current `WindowAppearance` (`System` if disposed).
pub fn AppSession::window_appearance(self : AppSession) -> WindowAppearance {
  if self.disposed {
    WindowAppearance::System
  } else {
    self.core.window_appearance()
  }
}

///|
/// Returns the host OS's effective dark-mode state (`false` if disposed).
pub fn AppSession::system_is_dark(self : AppSession) -> Bool {
  if self.disposed {
    false
  } else {
    self.core.system_is_dark()
  }
}

///|
/// Returns this window's effective dark-mode state (`false` if disposed).
pub fn AppSession::effective_is_dark(self : AppSession) -> Bool {
  if self.disposed {
    false
  } else {
    self.core.effective_is_dark()
  }
}

///|
/// Returns the window's current monotonic clock timestamp (in milliseconds).
pub fn AppSession::clock_ms(self : AppSession) -> Int64 {
  self.core.clock_ms
}

///|
/// Monotonically advances the window clock to `now_ms` (ignoring backward
/// timestamps), ticks all registered `OverlayLayer`/`Tooltip` timers,
/// steps all registered `ScrollView`s with pending smooth scrolling, and
/// executes due `ViewCtx` user timers/debouncers in `(due_ms, seq)` order.
/// Returns `true` iff any timer or animation produced a state change.
pub fn AppSession::advance_clock(self : AppSession, now_ms : Int64) -> Bool {
  if self.disposed {
    return false
  }
  self.core.advance_clock(now_ms)
}

///|
/// Returns `true` iff any registered `OverlayLayer`/`Tooltip` has a pending
/// timer, any registered `ScrollView` has an unconverged smooth-scroll target,
/// or any `ViewCtx` user timer/debouncer is currently active.
pub fn AppSession::has_active_timers_or_animations(self : AppSession) -> Bool {
  if self.disposed {
    return false
  }
  self.core.has_active_timers_or_animations()
}

///|
/// Returns `true` iff the most recently dispatched host event was a
/// `HostEvent::KeyEvent` consumed by `FocusManager` or `MenuBar` shortcuts.
/// Reset to `false` initially, after any non-key event, and on disposal.
pub fn AppSession::last_key_handled(self : AppSession) -> Bool {
  if self.disposed {
    return false
  }
  self.last_key_handled
}

///|
/// Returns `true` after `destroy_wire` or `HostEvent::Close` has run.
pub fn AppSession::is_disposed(self : AppSession) -> Bool {
  self.disposed
}

///|
/// Returns the last committed frame's metrics.
pub fn AppSession::last_stats(self : AppSession) -> FrameStats {
  self.last_stats
}

///|
/// Returns the current resolved system cursor.
pub fn AppSession::current_cursor(self : AppSession) -> @wire.CursorKind {
  self.current_cursor
}

///|
/// Returns current viewport logical width.
pub fn AppSession::viewport_width(self : AppSession) -> Double {
  self.core.viewport_w.peek()
}

///|
/// Returns current viewport logical height.
pub fn AppSession::viewport_height(self : AppSession) -> Double {
  self.core.viewport_h.peek()
}

///|
/// Returns current DPI scale factor.
pub fn AppSession::scale_factor(self : AppSession) -> Double {
  self.core.scale_factor.peek()
}

///|
/// Returns `true` when an unconfirmed candidate commit is awaiting `ack_frame`/`reject_frame`.
pub fn AppSession::has_pending_commit(self : AppSession) -> Bool {
  self.pending_commit is Some(_)
}

///|
/// Returns the `frame_seq` of the pending unconfirmed candidate commit, if any.
pub fn AppSession::pending_frame_seq(self : AppSession) -> Int32? {
  self.pending_commit.map(p => p.frame_seq)
}

///|
/// Returns the number of `ShapedTextId`s currently confirmed by the host.
pub fn AppSession::confirmed_shaped_text_count(self : AppSession) -> Int32 {
  self.host_confirmed_ids.length()
}

///|
/// Returns the number of `ShapedTextId`s currently active in `@locus.SceneGraph`.
pub fn AppSession::active_shaped_text_count(self : AppSession) -> Int32 {
  self.scene_active_ids.length()
}

///|
/// Returns aggregated cleanliness diagnostics across all retained subsystems.
pub fn AppSession::diagnostics(self : AppSession) -> SessionDiagnostics {
  let mut tracked_scene_count = self.scene_active_ids.length()
  self.host_confirmed_ids.each((raw_id, _) => {
    if !self.scene_active_ids.contains(raw_id) {
      tracked_scene_count = tracked_scene_count + 1
    }
  })
  {
    delta_clean: self.core.rt.diagnostics().is_clean(),
    layout_clean: self.core.layout.diagnostics().is_clean(),
    scene_strictly_clean: self.core.scene.diagnostics().is_strictly_clean(),
    router_strictly_clean: self.core.router.diagnostics().is_strictly_clean(),
    focus_clean: self.core.focus.diagnostics().is_clean(),
    a11y_clean: self.core.a11y.diagnostics().is_clean(),
    shell_clean: self.shell_diagnostics().is_clean(),
    images_clean: self.core.images.is_clean(),
    native_slots_clean: self.core.native_slots.is_clean(),
    tracked_scene_shaped_texts: tracked_scene_count,
    tracked_text_nodes: self.core.text_nodes.length(),
    registered_node_cursors: self.core.cursors.active_count(),
    registered_hooks: self.core.clear_hooks.length() +
    self.core.visual_hooks.length() +
    self.core.probe_hooks.length() +
    self.core.workspace_hooks.length() +
    self.core.pre_a11y_hooks.length() +
    self.core.post_layout_hooks.length() +
    self.core.close_interceptors.length() +
    self.core.child_popup_dismiss_handlers.length() +
    self.core.user_timers.length() +
    self.core.overlay_layers.length() +
    self.core.scroll_views.length() +
    self.core.tooltips.length() +
    self.core.virtual_containers.length() +
    self.core.captured_pointer_ids.length(),
    registered_editors: self.core.editors.length(),
    registered_images: self.core.images.live_count(),
    registered_native_slots: self.core.native_slots.live_count(),
    disposed: self.disposed,
  }
}

///|
/// Sets the desktop platform kind (`MacOS` -> `Cmd` primary, `Windows` -> `Ctrl` primary).
pub fn AppSession::set_platform(
  self : AppSession,
  platform : @focus.PlatformKind,
) -> Unit {
  if !self.disposed {
    self.core.focus.set_platform(platform)
  }
}

///|
/// Returns the active platform kind configured on this window's `FocusManager`.
pub fn AppSession::platform(self : AppSession) -> @focus.PlatformKind {
  self.core.focus.platform()
}

///|
/// Attaches or clears the underlying `@layout.TextLayoutQuery` delegate used by
/// all `TextEditorView` instances mounted in this window (`N-02`).
pub fn AppSession::set_text_layout_query(
  self : AppSession,
  query : &@layout.TextLayoutQuery?,
) -> Unit {
  if !self.disposed {
    self.core.text_query.inner = query
    for ed in self.core.editors {
      if ed.view.is_alive() {
        ed.view.mark_visuals_dirty()
      }
    }
  }
}

///|
/// Attaches or clears host clipboard write/read delegates (`NSPasteboard` / `CF_UNICODETEXT`).
pub fn AppSession::set_clipboard_handlers(
  self : AppSession,
  write~ : ((String) -> Bool)?,
  read~ : (() -> String?)?,
) -> Unit {
  if !self.disposed {
    self.core.clipboard_write.val = write
    self.core.clipboard_read.val = read
  }
}

///|
/// Sets the in-memory clipboard buffer (also used when no native delegate is registered).
pub fn AppSession::set_clipboard_text(self : AppSession, text : String) -> Unit {
  self.core.in_memory_clipboard.val = text
}

///|
/// Returns the latest clipboard text written or read through this session.
pub fn AppSession::clipboard_text(self : AppSession) -> String {
  self.core.in_memory_clipboard.val
}

///|
/// Returns the currently focused live `@editor.TextEditorView`, if any (`D-02`).
pub fn AppSession::focused_text_editor(
  self : AppSession,
) -> @editor.TextEditorView? {
  if self.disposed {
    None
  } else {
    self.core.focused_text_editor()
  }
}

///|
/// Returns `true` when any live text editor currently holds keyboard focus (`D-02`).
pub fn AppSession::has_focused_text_editor(self : AppSession) -> Bool {
  if self.disposed {
    false
  } else {
    self.core.has_focused_text_editor()
  }
}

///|
/// Returns `true` when a live editable text editor currently holds keyboard
/// focus (`D-02`).
pub fn AppSession::has_focused_editable_text_editor(self : AppSession) -> Bool {
  if self.disposed {
    false
  } else {
    self.core.has_focused_editable_text_editor()
  }
}

///|
/// Returns `true` when a live read-only text editor currently holds keyboard focus (`D-02`).
pub fn AppSession::has_focused_readonly_text_editor(self : AppSession) -> Bool {
  if self.disposed {
    false
  } else {
    self.core.has_focused_readonly_text_editor()
  }
}

///|
/// Returns `true` when the currently focused editable text editor has at least
/// one redoable entry in its undo/redo history (`D-02`).
pub fn AppSession::focused_editor_can_redo(self : AppSession) -> Bool {
  if self.disposed {
    false
  } else {
    self.core.focused_editor_can_redo()
  }
}

///|
/// Returns `true` when the currently focused text editor has an active IME
/// pre-edit / marked text composition (`D-02`).
pub fn AppSession::has_active_ime_composition(self : AppSession) -> Bool {
  if self.disposed {
    false
  } else {
    self.core.has_active_ime_composition()
  }
}

///|
/// Queries non-reentrant interaction state (pointer capture, cursor, focus key,
/// active IME marked/selected ranges and candidate world rectangle, trap depth).
pub fn AppSession::query_interaction_state(
  self : AppSession,
) -> InteractionState {
  if self.disposed {
    return {
      has_pointer_capture: false,
      captured_pointer_id: -1,
      cursor: @wire.CursorKind::Arrow,
      focused_key: "",
      has_focused_editor: false,
      has_marked_text: false,
      marked_start: 0,
      marked_len: 0,
      selected_start: 0,
      selected_len: 0,
      ime_candidate_valid: false,
      ime_candidate_rect: @locus.Rect::new(0.0, 0.0, 0.0, 0.0),
      trap_depth: 0,
    }
  }
  let (has_capture, cap_pid) = match self.core.resolve_captured_pointer() {
    Some(pid) => (true, pid)
    None => (false, -1)
  }
  let focused_ed = self.core.focused_editor()
  let focused_key = match self.core.focus.focused() {
    Some(fid) =>
      match self.core.focus.node_key(fid) {
        Some(k) if k.length() > 0 => k
        _ =>
          match focused_ed {
            Some(ed) => "__prism_editor_\{ed.id}"
            None => ""
          }
      }
    None => ""
  }
  let (has_ed, has_marked, m_start, m_len, s_start, s_len, cand_valid, cand_rect
  ) = match focused_ed {
    Some(ed) if !ed.view.is_read_only() => {
      let st = ed.view.state()
      let sel = st.selected_range()
      let (hm, ms, ml) = match st.marked_range() {
        Some(mr) => (true, mr.start, mr.len())
        None => (false, 0, 0)
      }
      let (cv, cr) = match ed.view.ime_candidate_world_rect() {
        Some(r) => (true, r)
        None => (false, @locus.Rect::new(0.0, 0.0, 0.0, 0.0))
      }
      (true, hm, ms, ml, sel.start, sel.len(), cv, cr)
    }
    _ =>
      (false, false, 0, 0, 0, 0, false, @locus.Rect::new(0.0, 0.0, 0.0, 0.0))
  }
  {
    has_pointer_capture: has_capture,
    captured_pointer_id: cap_pid,
    cursor: self.core.resolve_cursor(),
    focused_key,
    has_focused_editor: has_ed,
    has_marked_text: has_marked,
    marked_start: m_start,
    marked_len: m_len,
    selected_start: s_start,
    selected_len: s_len,
    ime_candidate_valid: cand_valid,
    ime_candidate_rect: cand_rect,
    trap_depth: self.core.focus.trap_depth(),
  }
}

///|
/// Queries the world-space rectangle for a UTF-16 range `(start, len)` inside the
/// focused `TextEditorView` (backing macOS `firstRectForCharacterRange:actualRange:`).
pub fn AppSession::query_ime_rect_for_range(
  self : AppSession,
  start : Int32,
  len : Int32,
) -> (@locus.Rect, Int32, Int32)? {
  if self.disposed {
    return None
  }
  match self.core.focused_editor() {
    None => None
    Some(ed) => {
      let text = ed.view.state().display_text()
      let clamped_start = @editor.snap_utf16_down(text, start)
      let clamped_end = @editor.snap_utf16_up(
        text,
        saturating_range_end(clamped_start, len),
      )
      if clamped_end > clamped_start {
        let rects = self.core.layout.selection_rects(
          ed.view.layout_text(),
          clamped_start,
          clamped_end,
          self.core.text_query,
        )
        if rects.length() > 0 {
          let r0 = rects[0]
          let local_r = @locus.Rect::new(
            r0.x(),
            r0.y(),
            r0.width(),
            r0.height(),
          )
          match
            self.core.scene.local_to_world_rect(ed.view.scene_text(), local_r) {
            Some(wr) =>
              return Some((wr, clamped_start, clamped_end - clamped_start))
            None => ()
          }
        }
      }
      match ed.view.ime_candidate_world_rect(offset=clamped_start) {
        Some(wr) => Some((wr, clamped_start, 0))
        None => None
      }
    }
  }
}

///|
/// Queries the UTF-16 substring and actual snapped range for `(start, len)` inside
/// the focused `TextEditorView` (backing macOS `attributedSubstringForProposedRange:actualRange:`).
pub fn AppSession::query_ime_substring(
  self : AppSession,
  start : Int32,
  len : Int32,
) -> (String, Int32, Int32)? {
  if self.disposed {
    return None
  }
  match self.core.focused_editor() {
    None => None
    Some(ed) => {
      let safe_start = if start < 0 { 0 } else { start }
      let end_off = saturating_range_end(safe_start, len)
      let (sub, actual) = ed.view
        .state()
        .attributed_substring(safe_start, end_off)
      let rendered_sub = if ed.view.is_secure() && !actual.is_empty() {
        ed.view
        .rendered_display_text()
        .unsafe_substring(start=actual.start, end=actual.end)
      } else {
        sub
      }
      Some((rendered_sub, actual.start, actual.len()))
    }
  }
}

///|
/// Returns the unified `WorkspaceSnapshot` when mounted with `APP_KIND_WORKSPACE`.
pub fn AppSession::query_workspace_snapshot(
  self : AppSession,
) -> WorkspaceSnapshot? {
  if self.disposed {
    return None
  }
  match self.core.snapshot_provider.val {
    Some(f) => Some(f())
    None => None
  }
}

///|
/// Exposes read/inspection access to the underlying `@focus.FocusManager`.
pub fn AppSession::focus_manager(self : AppSession) -> @focus.FocusManager {
  self.core.focus
}

///|
/// Exposes read/inspection access to the underlying retained `@a11y.A11yTree`.
pub fn AppSession::a11y_tree(self : AppSession) -> @a11y.A11yTree {
  self.core.a11y
}

///|
/// Returns the most recent `A11yPatch` produced by `render_frame_wire`, if any.
pub fn AppSession::last_a11y_patch(self : AppSession) -> @a11y.A11yPatch? {
  self.last_a11y_patch
}

///|
/// Returns the most recently encoded non-empty `A11yUpdateWire` bytes, if any.
pub fn AppSession::last_a11y_update_wire(self : AppSession) -> Bytes? {
  self.last_a11y_update_wire
}

///|
/// Takes and clears the pending encoded `A11yUpdateWire` emitted by the latest
/// frame or teardown (returns `None` when the latest frame had no a11y delta).
/// When a non-empty update is consumed, any queued accessibility focus
/// notifications on `A11yTree` are drained so long-running hosts keep memory clean.
pub fn AppSession::take_pending_a11y_update_wire(self : AppSession) -> Bytes? {
  let out = self.pending_a11y_update_wire
  self.pending_a11y_update_wire = None
  if out is Some(_) {
    ignore(self.core.a11y.drain_focus_notifications())
  }
  out
}

///|
/// Forces the next rendered frame to emit a `full_reset` accessibility update.
pub fn AppSession::request_a11y_full_reset(self : AppSession) -> Unit {
  if !self.disposed {
    self.core.a11y.request_full_reset()
  }
}

///|
/// Exposes read/inspection access to the underlying declarative `@shell.MenuBar`.
pub fn AppSession::menu_bar(self : AppSession) -> @shell.MenuBar {
  self.core.menu_bar
}

///|
/// Exposes read/inspection access to the underlying `@shell.DropRouter`.
pub fn AppSession::drop_router(self : AppSession) -> @shell.DropRouter {
  self.core.drop_router
}

///|
/// Returns the most recent `@shell.MenuPatch` produced by `render_frame_wire`, if any.
pub fn AppSession::last_menu_patch(self : AppSession) -> @shell.MenuPatch? {
  self.last_menu_patch
}

///|
/// Returns the most recently encoded non-empty `MenuUpdateWire` bytes, if any.
pub fn AppSession::last_menu_update_wire(self : AppSession) -> Bytes? {
  self.last_menu_update_wire
}

///|
/// Takes and clears the pending encoded `MenuUpdateWire` emitted by the latest
/// frame or teardown (returns `None` when the latest frame had no menu delta).
pub fn AppSession::take_pending_menu_update_wire(self : AppSession) -> Bytes? {
  let out = self.pending_menu_update_wire
  self.pending_menu_update_wire = None
  out
}

///|
/// Forces the next rendered frame to emit a `full_reset` `MenuUpdateWire`.
pub fn AppSession::request_menu_full_reset(self : AppSession) -> Unit {
  if !self.disposed {
    self.core.menu_bar.request_full_reset()
  }
}

///|
/// Queries non-reentrant drag-and-drop feedback (current effect, active target,
/// and last accepted drop text/paths).
pub fn AppSession::query_drag_feedback(
  self : AppSession,
) -> @shell.DragFeedback {
  if self.disposed {
    @shell.DragFeedback::idle()
  } else {
    self.core.drop_router.query_drag_feedback()
  }
}

///|
/// Returns combined shell diagnostics across `MenuBar` and `DropRouter`.
pub fn AppSession::shell_diagnostics(
  self : AppSession,
) -> @shell.ShellDiagnostics {
  @shell.ShellDiagnostics::from_parts(
    self.core.menu_bar.diagnostics(),
    self.core.drop_router.diagnostics(),
  )
}

///|
/// Exposes read/inspection access to the underlying `@widgets.CursorRegistry`.
pub fn AppSession::cursor_registry(
  self : AppSession,
) -> @widgets.CursorRegistry {
  self.core.cursors
}

///|
/// Exposes read/inspection access to the underlying `@layout.LayoutEngine`.
pub fn AppSession::layout_engine(self : AppSession) -> @layout.LayoutEngine {
  self.core.layout
}

///|
/// Exposes read/inspection access to the underlying `@locus.SceneGraph`.
pub fn AppSession::scene_graph(self : AppSession) -> @locus.SceneGraph {
  self.core.scene
}

///|
/// Exposes read/inspection access to the underlying `@locus.PointerRouter`.
pub fn AppSession::pointer_router(self : AppSession) -> @locus.PointerRouter {
  self.core.router
}

///|
/// Registers a straight non-premultiplied RGBA8 pixel buffer in this window's
/// image pool. When `stride == 0`, assumes tightly packed `width * 4` bytes.
pub fn AppSession::register_image_rgba8(
  self : AppSession,
  width~ : Int32,
  height~ : Int32,
  bytes : Bytes,
  stride~ : Int32 = 0,
  id? : @locus.ImageId,
) -> Result[@locus.ImageId, ImageError] {
  if self.disposed {
    return Err(ImageError::SessionDisposed)
  }
  match validate_rgba8_source(width, height, stride, bytes) {
    Err(e) => Err(e)
    Ok(src) =>
      match self.core.images.register_source(id, src) {
        Ok((raw_id, _)) => Ok(@locus.ImageId::from_raw(raw_id))
        Err(e) => Err(e)
      }
  }
}

///|
/// Registers PNG or JPEG encoded bytes in this window's image pool.
pub fn AppSession::register_image_encoded(
  self : AppSession,
  bytes : Bytes,
  id? : @locus.ImageId,
) -> Result[@locus.ImageId, ImageError] {
  if self.disposed {
    return Err(ImageError::SessionDisposed)
  }
  match validate_encoded_source(bytes) {
    Err(e) => Err(e)
    Ok(src) =>
      match self.core.images.register_source(id, src) {
        Ok((raw_id, _)) => Ok(@locus.ImageId::from_raw(raw_id))
        Err(e) => Err(e)
      }
  }
}

///|
/// Registers a local image file path in this window's image pool.
pub fn AppSession::register_image_file(
  self : AppSession,
  path : String,
  id? : @locus.ImageId,
) -> Result[@locus.ImageId, ImageError] {
  if self.disposed {
    return Err(ImageError::SessionDisposed)
  }
  match validate_file_path_source(path) {
    Err(e) => Err(e)
    Ok(src) =>
      match self.core.images.register_source(id, src) {
        Ok((raw_id, _)) => Ok(@locus.ImageId::from_raw(raw_id))
        Err(e) => Err(e)
      }
  }
}

///|
/// Updates an already registered image `id` with new RGBA8 pixel data and marks
/// the scene dirty so the next frame repaints the updated texture.
pub fn AppSession::update_image_rgba8(
  self : AppSession,
  id : @locus.ImageId,
  width~ : Int32,
  height~ : Int32,
  bytes : Bytes,
  stride~ : Int32 = 0,
) -> Result[Unit, ImageError] {
  if self.disposed {
    return Err(ImageError::SessionDisposed)
  }
  match validate_rgba8_source(width, height, stride, bytes) {
    Err(e) => Err(e)
    Ok(src) => self.core.images.update_source(id, src)
  }
}

///|
/// Updates an already registered image `id` with new PNG/JPEG encoded bytes and
/// marks the scene dirty so the next frame repaints the updated texture.
pub fn AppSession::update_image_encoded(
  self : AppSession,
  id : @locus.ImageId,
  bytes : Bytes,
) -> Result[Unit, ImageError] {
  if self.disposed {
    return Err(ImageError::SessionDisposed)
  }
  match validate_encoded_source(bytes) {
    Err(e) => Err(e)
    Ok(src) => self.core.images.update_source(id, src)
  }
}

///|
/// Updates an already registered image `id` with a new local file path and marks
/// the scene dirty so the next frame repaints the updated texture.
pub fn AppSession::update_image_file(
  self : AppSession,
  id : @locus.ImageId,
  path : String,
) -> Result[Unit, ImageError] {
  if self.disposed {
    return Err(ImageError::SessionDisposed)
  }
  match validate_file_path_source(path) {
    Err(e) => Err(e)
    Ok(src) => self.core.images.update_source(id, src)
  }
}

///|
/// Explicitly releases a previously registered image `id`.
pub fn AppSession::release_image(
  self : AppSession,
  id : @locus.ImageId,
) -> Bool {
  if self.disposed {
    return false
  }
  self.core.images.release(id.to_raw())
}

///|
/// Returns `true` iff `id` is currently registered in this window's image pool.
pub fn AppSession::has_image(self : AppSession, id : @locus.ImageId) -> Bool {
  self.core.images.contains(id)
}

///|
/// Returns the number of currently live images registered in this window.
pub fn AppSession::image_count(self : AppSession) -> Int32 {
  self.core.images.live_count()
}

///|
/// Returns the most recent non-empty `ImageUpdateWire` produced by `render_frame_wire`
/// or teardown, if any.
pub fn AppSession::last_image_update(
  self : AppSession,
) -> @wire.ImageUpdateWire? {
  self.last_image_update
}

///|
/// Returns the most recently encoded non-empty `"PRMI"` v1 `ImageUpdateWire` bytes, if any.
pub fn AppSession::last_image_update_wire(self : AppSession) -> Bytes? {
  self.last_image_update_wire
}

///|
/// Takes and clears the pending encoded `"PRMI"` v1 `ImageUpdateWire` emitted by
/// the latest frame or teardown (returns `None` when no image delta occurred).
pub fn AppSession::take_pending_image_update_wire(self : AppSession) -> Bytes? {
  let out = self.pending_image_update_wire
  self.pending_image_update_wire = None
  out
}

///|
/// Forces the next rendered frame to emit a `full_reset` `"PRMI"` image update
/// re-syncing all currently live images.
pub fn AppSession::request_image_full_reset(self : AppSession) -> Unit {
  if !self.disposed {
    self.core.images.request_full_reset()
  }
}

///|
/// Returns the number of currently live `native_slot` declarations registered in this window.
pub fn AppSession::native_slot_count(self : AppSession) -> Int32 {
  self.core.native_slots.live_count()
}

///|
/// Returns the most recent non-empty `NativeSlotUpdateWire` produced by `render_frame_wire`
/// or teardown, if any.
pub fn AppSession::last_native_slot_update(
  self : AppSession,
) -> @wire.NativeSlotUpdateWire? {
  self.last_native_slot_update
}

///|
/// Returns the most recently encoded non-empty `"PRMS"` v1 `NativeSlotUpdateWire` bytes, if any.
pub fn AppSession::last_native_slot_update_wire(self : AppSession) -> Bytes? {
  self.last_native_slot_update_wire
}

///|
/// Takes and clears the pending encoded `"PRMS"` v1 `NativeSlotUpdateWire` emitted by
/// the latest frame or teardown (returns `None` when no native slot delta occurred).
pub fn AppSession::take_pending_native_slot_update_wire(
  self : AppSession,
) -> Bytes? {
  let out = self.pending_native_slot_update_wire
  self.pending_native_slot_update_wire = None
  out
}

///|
/// Forces the next rendered frame to emit a `full_reset` `"PRMS"` native slot update
/// re-syncing all currently live native surface slots.
pub fn AppSession::request_native_slot_full_reset(self : AppSession) -> Unit {
  if !self.disposed {
    self.core.native_slots.request_full_reset()
  }
}
