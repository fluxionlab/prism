///|
fn sanitize_positive(value : Double, fallback : Double) -> Double {
  if value.is_nan() || value.is_inf() || value <= 0.0 {
    fallback
  } else {
    value
  }
}

///|
fn layout_rect_to_locus(rect : @layout.Rect) -> @locus.Rect {
  @locus.Rect::new(rect.x(), rect.y(), rect.width(), rect.height())
}

///|
/// Visual and layout styling for `TextEditorView`.
///
/// All `Double` dimensions are sanitized to strictly positive finite values
/// so `Eq` never encounters `NaN`.
#derive(Eq, Debug)
pub struct EditorViewStyle {
  box_style : @layout.BoxStyle
  text_layout_style : @layout.BoxStyle
  text_style : @layout.TextStyle
  background_color : @locus.Color
  text_color : @locus.Color
  selection_color : @locus.Color
  caret_color : @locus.Color
  caret_width : Double
  ime_underline_color : @locus.Color
  ime_sub_selection_underline_color : @locus.Color
  ime_underline_thickness : Double
  ime_sub_selection_underline_thickness : Double
  blur_policy : BlurPolicy
  caret_visible_when_unfocused : Bool
}

///|
pub fn EditorViewStyle::default() -> EditorViewStyle {
  {
    box_style: @layout.flex_column(),
    text_layout_style: @layout.block_style(),
    text_style: @layout.TextStyle::default(),
    background_color: @locus.Color::white(),
    text_color: @locus.Color::black(),
    selection_color: @locus.Color::from_rgba8(51, 122, 230, 96),
    caret_color: @locus.Color::black(),
    caret_width: 2.0,
    ime_underline_color: @locus.Color::from_rgba8(80, 80, 80, 255),
    ime_sub_selection_underline_color: @locus.Color::from_rgba8(
      26, 115, 232, 255,
    ),
    ime_underline_thickness: 1.0,
    ime_sub_selection_underline_thickness: 2.0,
    blur_policy: BlurPolicy::CommitComposition,
    caret_visible_when_unfocused: false,
  }
}

///|
pub fn EditorViewStyle::new(
  box_style~ : @layout.BoxStyle = @layout.flex_column(),
  text_layout_style~ : @layout.BoxStyle = @layout.block_style(),
  text_style~ : @layout.TextStyle = @layout.TextStyle::default(),
  background_color~ : @locus.Color = @locus.Color::white(),
  text_color~ : @locus.Color = @locus.Color::black(),
  selection_color~ : @locus.Color = @locus.Color::from_rgba8(51, 122, 230, 96),
  caret_color~ : @locus.Color = @locus.Color::black(),
  caret_width~ : Double = 2.0,
  ime_underline_color~ : @locus.Color = @locus.Color::from_rgba8(
    80, 80, 80, 255,
  ),
  ime_sub_selection_underline_color~ : @locus.Color = @locus.Color::from_rgba8(
    26, 115, 232, 255,
  ),
  ime_underline_thickness~ : Double = 1.0,
  ime_sub_selection_underline_thickness~ : Double = 2.0,
  blur_policy~ : BlurPolicy = BlurPolicy::CommitComposition,
  caret_visible_when_unfocused~ : Bool = false,
) -> EditorViewStyle {
  {
    box_style,
    text_layout_style,
    text_style,
    background_color,
    text_color,
    selection_color,
    caret_color,
    caret_width: sanitize_positive(caret_width, 2.0),
    ime_underline_color,
    ime_sub_selection_underline_color,
    ime_underline_thickness: sanitize_positive(ime_underline_thickness, 1.0),
    ime_sub_selection_underline_thickness: sanitize_positive(
      ime_sub_selection_underline_thickness, 2.0,
    ),
    blur_policy,
    caret_visible_when_unfocused,
  }
}

///|
/// Retained lifecycle diagnostics snapshot for `TextEditorView`.
#derive(Eq, Debug)
pub struct EditorViewDiagnostics {
  is_alive : Bool
  has_child_scope : Bool
  active_pointer_listeners : Int32
  has_active_capture : Bool
  has_focus_listener : Bool
  pooled_selection_nodes : Int32
  visible_selection_nodes : Int32
  pooled_ime_underline_nodes : Int32
  visible_ime_underline_nodes : Int32
  editor : EditorDiagnostics
}

///|
/// Returns `true` when all retained view resources (listeners, captures,
/// child scopes, and pooled scene overlay nodes) have been released.
pub fn EditorViewDiagnostics::is_clean(self : EditorViewDiagnostics) -> Bool {
  !self.is_alive &&
  !self.has_child_scope &&
  self.active_pointer_listeners == 0 &&
  !self.has_active_capture &&
  !self.has_focus_listener &&
  self.pooled_selection_nodes == 0 &&
  self.visible_selection_nodes == 0 &&
  self.pooled_ime_underline_nodes == 0 &&
  self.visible_ime_underline_nodes == 0
}

///|
/// Applies `@layout.LayoutPatch` items tagged with `@locus.SceneNodeId` onto
/// `scene`, bridging `@layout.LayoutEngine` frames and shared `ShapedTextId`
/// handles (`1..2147483647`) into `@locus.SceneGraph`.
///
/// Returns the number of scene nodes updated or removed.
pub fn apply_layout_patches(
  layout : @layout.LayoutEngine,
  scene : @locus.SceneGraph,
  patches : Array[@layout.LayoutPatch],
) -> Int32 {
  @seam.apply_layout_patches(layout, scene, patches)
}

///|
/// Decodes a layout wire frame and applies all tagged patches onto `scene`.
pub fn apply_layout_wire(
  layout : @layout.LayoutEngine,
  scene : @locus.SceneGraph,
  wire : Bytes,
) -> Int32 raise @layout.WireError {
  let patches = @layout.decode_patches(wire)
  apply_layout_patches(layout, scene, patches)
}

///|
priv enum ViewScopeAcquire {
  Attached(@delta.OwnerScope)
  Detached
  Rejected
}

///|
priv enum DragGranularity {
  Character
  Word
  Line
}

///|
fn effective_text_style(
  state : TextEditorState,
  style : EditorViewStyle,
) -> @layout.TextStyle {
  if state.is_single_line() &&
    style.text_style.wrap() != @layout.TextWrap::NoWrap {
    style.text_style.with_wrap(@layout.TextWrap::NoWrap)
  } else {
    style.text_style
  }
}

///|
fn effective_text_layout_style(
  state : TextEditorState,
  style : EditorViewStyle,
) -> @layout.BoxStyle {
  let eff_ts = effective_text_style(state, style)
  let mut box = style.text_layout_style
  if box.flex_shrink() != 0.0 {
    box = box.with_flex_shrink(0.0)
  }
  if eff_ts.wrap() == @layout.TextWrap::NoWrap &&
    box.align_self() == @layout.AlignSelf::Auto {
    box = box.with_align_self(@layout.AlignSelf::FlexStart)
  }
  box
}

///|
fn acquire_view_scope(
  rt : @delta.Runtime,
  scope : @delta.OwnerScope?,
) -> ViewScopeAcquire {
  match scope {
    Some(owner) =>
      match rt.try_create_child_scope(owner~) {
        Some(cs) => ViewScopeAcquire::Attached(cs)
        None => ViewScopeAcquire::Rejected
      }
    None =>
      match rt.try_create_child_scope() {
        Some(cs) => ViewScopeAcquire::Attached(cs)
        None => ViewScopeAcquire::Detached
      }
  }
}

///|
/// Retained-mode self-drawn text editor view controller backed by
/// `@layout.LayoutEngine`, `@locus.SceneGraph`, `@locus.PointerRouter`,
/// `@delta.Runtime` / `OwnerScope`, and optional `@focus.FocusManager`.
///
/// Follows the cycle-free ownership model: holds only `@delta.ScopeId?` (never
/// strong `@delta.OwnerScope` references) and rejects construction against
/// dead, foreign, or `DISPOSING` scopes without allocating any layout, scene,
/// or listener resources.
pub struct TextEditorView {
  priv rt : @delta.Runtime
  priv layout : @layout.LayoutEngine
  priv scene : @locus.SceneGraph
  priv router : @locus.PointerRouter
  priv query : &@layout.TextLayoutQuery
  priv state : TextEditorState
  priv mut style : EditorViewStyle
  priv mut alive : Bool
  priv mut scope_id : @delta.ScopeId?
  priv mut linked_dispose_scope : @delta.ScopeId?
  priv layout_box : @layout.LayoutNodeId
  priv layout_text : @layout.LayoutNodeId
  priv scene_root : @locus.SceneNodeId
  priv scene_selection_layer : @locus.SceneNodeId
  priv scene_text : @locus.SceneNodeId
  priv scene_ime_underline_layer : @locus.SceneNodeId
  priv scene_caret : @locus.SceneNodeId
  priv selection_nodes : Array[@locus.SceneNodeId]
  priv mut visible_selection_count : Int32
  priv ime_underline_nodes : Array[@locus.SceneNodeId]
  priv mut visible_ime_underline_count : Int32
  priv pointer_listeners : Array[@locus.ListenerHandle]
  priv mut dragging_pointer : Int32?
  priv mut drag_anchor : Int32
  priv mut drag_granularity : DragGranularity
  priv mut drag_anchor_range : TextRange
  priv mut drag_edit_version : Int64
  priv mut last_synced_text : String
  priv mut focused : Bool
  priv mut caret_blink_on : Bool
  priv mut focus_manager : @focus.FocusManager?
  priv mut focus_node : @focus.FocusId
  priv mut focus_listener : @focus.FocusListenerId
  priv mut scroll_to_caret_pending : Bool
  priv mut committed_text_sig : @delta.SignalId?
  priv mut display_text_sig : @delta.SignalId?
  priv mut last_notified_committed_text : String
  priv mut last_notified_display_text : String
  priv mut internal_user_committed_seq : Int64
  priv mut internal_user_display_seq : Int64
  priv mut visuals_dirty : Bool
}

///|
fn make_rejected_view(
  rt : @delta.Runtime,
  layout : @layout.LayoutEngine,
  scene : @locus.SceneGraph,
  router : @locus.PointerRouter,
  query : &@layout.TextLayoutQuery,
  state : TextEditorState,
  style : EditorViewStyle,
) -> TextEditorView {
  let initial_display = state.display_text()
  let initial_rendered = if state.is_secure() {
    mask_text_for_secure(initial_display)
  } else {
    initial_display
  }
  {
    rt,
    layout,
    scene,
    router,
    query,
    state,
    style,
    alive: false,
    scope_id: None,
    linked_dispose_scope: None,
    layout_box: @layout.LayoutNodeId::invalid(),
    layout_text: @layout.LayoutNodeId::invalid(),
    scene_root: @locus.SceneNodeId::none(),
    scene_selection_layer: @locus.SceneNodeId::none(),
    scene_text: @locus.SceneNodeId::none(),
    scene_ime_underline_layer: @locus.SceneNodeId::none(),
    scene_caret: @locus.SceneNodeId::none(),
    selection_nodes: [],
    visible_selection_count: 0,
    ime_underline_nodes: [],
    visible_ime_underline_count: 0,
    pointer_listeners: [],
    dragging_pointer: None,
    drag_anchor: 0,
    drag_granularity: DragGranularity::Character,
    drag_anchor_range: TextRange::empty(0),
    drag_edit_version: state.edit_version(),
    last_synced_text: initial_rendered,
    focused: false,
    caret_blink_on: false,
    focus_manager: None,
    focus_node: @focus.FocusId::none(),
    focus_listener: @focus.FocusListenerId::none(),
    scroll_to_caret_pending: true,
    committed_text_sig: None,
    display_text_sig: None,
    last_notified_committed_text: state.committed_text(),
    last_notified_display_text: initial_display,
    internal_user_committed_seq: 0L,
    internal_user_display_seq: 0L,
    visuals_dirty: false,
  }
}

///|
/// Creates a retained `TextEditorView` attaching its layout nodes, scene
/// layers, independent `2px` caret node, pointer handlers, and optional focus
/// binding under `scope` (or ambient scope if active).
///
/// If `scope` is dead, foreign, or `DISPOSING`, returns an invalid view
/// (`!is_valid()`) with zero allocations across `@delta`, `@layout`, `@locus`,
/// and `@focus`.
pub fn TextEditorView::new(
  rt : @delta.Runtime,
  layout : @layout.LayoutEngine,
  scene : @locus.SceneGraph,
  router : @locus.PointerRouter,
  query : &@layout.TextLayoutQuery,
  state~ : TextEditorState = TextEditorState::new(),
  style~ : EditorViewStyle = EditorViewStyle::default(),
  layout_parent? : @layout.LayoutNodeId,
  scene_parent? : @locus.SceneNodeId,
  focus_manager? : @focus.FocusManager,
  focus_node? : @focus.FocusId,
  focused~ : Bool = true,
  scope? : @delta.OwnerScope,
  dispose_owner_scope~ : Bool = false,
) -> TextEditorView {
  let acquired = acquire_view_scope(rt, scope)
  let child_scope : @delta.OwnerScope? = match acquired {
    Rejected =>
      return make_rejected_view(rt, layout, scene, router, query, state, style)
    Attached(cs) => Some(cs)
    Detached => None
  }
  let initial_text = state.display_text()
  let initial_rendered_text = if state.is_secure() {
    mask_text_for_secure(initial_text)
  } else {
    initial_text
  }
  let initial_committed_text = state.committed_text()
  let mut layout_box = @layout.LayoutNodeId::invalid()
  let mut layout_text = @layout.LayoutNodeId::invalid()
  let mut scene_root = @locus.SceneNodeId::none()
  let mut scene_selection_layer = @locus.SceneNodeId::none()
  let mut scene_text = @locus.SceneNodeId::none()
  let mut scene_ime_underline_layer = @locus.SceneNodeId::none()
  let mut scene_caret = @locus.SceneNodeId::none()
  let mut committed_text_sig : @delta.SignalId? = None
  let mut display_text_sig : @delta.SignalId? = None
  let initial_focused = match (focus_manager, focus_node) {
    (Some(fm), Some(fid)) =>
      if fm.is_alive(fid) {
        fm.focused() == Some(fid)
      } else {
        focused
      }
    _ => focused
  }
  let initial_collapsed = match state.composition() {
    Some(comp) => comp.selected_range().is_empty()
    None => state.selection().is_collapsed()
  }
  let initial_caret_visible = !state.is_read_only() &&
    (initial_focused || style.caret_visible_when_unfocused) &&
    initial_collapsed
  // Allocate all owned nodes detached from ambient scope so the single
  // `child_scope` cleanup tears down every resource in strict order.
  rt.without_owner(() => {
    scene_root = scene.create_node(
      visual=@locus.NodeVisual::from_box(
        @locus.BoxVisual::solid(style.background_color),
        pointer_events=@locus.PointerEvents::Auto,
      ),
    )
    scene_selection_layer = scene.create_node(
      visual=@locus.NodeVisual::container(
        pointer_events=@locus.PointerEvents::None,
      ),
    )
    scene_text = scene.create_node(
      visual=@locus.NodeVisual::from_text_run(
        @locus.TextRunVisual::new(style.text_color),
        pointer_events=@locus.PointerEvents::None,
      ),
    )
    scene_ime_underline_layer = scene.create_node(
      visual=@locus.NodeVisual::container(
        pointer_events=@locus.PointerEvents::None,
      ),
    )
    scene_caret = scene.create_node(
      visual=@locus.NodeVisual::from_box(
        @locus.BoxVisual::solid(style.caret_color),
        pointer_events=@locus.PointerEvents::None,
      ),
      rect=@locus.Rect::new(
        0.0,
        0.0,
        style.caret_width,
        fallback_line_height(style.text_style),
      ),
      visible=initial_caret_visible,
    )
    ignore(scene.append_child(scene_root, scene_selection_layer))
    ignore(scene.append_child(scene_root, scene_text))
    ignore(scene.append_child(scene_root, scene_ime_underline_layer))
    ignore(scene.append_child(scene_root, scene_caret))
    match scene_parent {
      Some(sp) =>
        if sp.is_valid() && scene.contains(sp) {
          ignore(scene.append_child(sp, scene_root))
        }
      None => ()
    }
    let eff_text_style = effective_text_style(state, style)
    let eff_text_layout_style = effective_text_layout_style(state, style)
    layout_box = layout.create_node(
      style=style.box_style,
      user_tag=scene_root.to_u64(),
    )
    layout_text = layout.create_text_node(
      initial_rendered_text,
      text_style=eff_text_style,
      style=eff_text_layout_style,
      user_tag=scene_text.to_u64(),
    )
    ignore(layout.append_child(layout_box, layout_text))
    match layout_parent {
      Some(lp) =>
        if lp.is_valid() && layout.is_alive(lp) {
          ignore(layout.append_child(lp, layout_box))
        }
      None => ()
    }
    committed_text_sig = Some(rt.create_custom_signal())
    display_text_sig = Some(rt.create_custom_signal())
  })
  let scope_id : @delta.ScopeId? = match child_scope {
    Some(cs) => Some(cs.id())
    None => None
  }
  let linked_dispose_scope : @delta.ScopeId? = if dispose_owner_scope {
    match scope {
      Some(owner) => Some(owner.id())
      None => None
    }
  } else {
    None
  }
  let view : TextEditorView = {
    rt,
    layout,
    scene,
    router,
    query,
    state,
    style,
    alive: true,
    scope_id,
    linked_dispose_scope,
    layout_box,
    layout_text,
    scene_root,
    scene_selection_layer,
    scene_text,
    scene_ime_underline_layer,
    scene_caret,
    selection_nodes: [],
    visible_selection_count: 0,
    ime_underline_nodes: [],
    visible_ime_underline_count: 0,
    pointer_listeners: [],
    dragging_pointer: None,
    drag_anchor: state.selection().anchor,
    drag_granularity: DragGranularity::Character,
    drag_anchor_range: TextRange::empty(state.selection().anchor),
    drag_edit_version: state.edit_version(),
    last_synced_text: initial_rendered_text,
    focused: initial_focused,
    caret_blink_on: true,
    focus_manager: None,
    focus_node: @focus.FocusId::none(),
    focus_listener: @focus.FocusListenerId::none(),
    scroll_to_caret_pending: true,
    committed_text_sig,
    display_text_sig,
    last_notified_committed_text: initial_committed_text,
    last_notified_display_text: initial_text,
    internal_user_committed_seq: 0L,
    internal_user_display_seq: 0L,
    visuals_dirty: true,
  }
  view.register_pointer_listeners()
  match (focus_manager, focus_node) {
    (Some(fm), Some(fid)) => ignore(view.bind_focus(fm, fid))
    _ => ()
  }
  match child_scope {
    Some(cs) => cs.on_cleanup(() => view.dispose_internal(true))
    None => ()
  }
  view
}

///|
fn fallback_line_height(text_style : @layout.TextStyle) -> Double {
  let fs = text_style.font_size()
  let base = if fs.is_nan() || fs.is_inf() || fs <= 0.0 { 16.0 } else { fs }
  sanitize_positive(text_style.line_height().resolve(base), base * 1.2)
}

///|
fn TextEditorView::register_pointer_listeners(self : TextEditorView) -> Unit {
  self.rt.without_owner(() => {
    let h_down = self.router.on(
      self.scene_root,
      @locus.PointerEventKind::Down,
      ctx => self.handle_pointer_down(ctx),
    )
    let h_move = self.router.on(
      self.scene_root,
      @locus.PointerEventKind::Move,
      ctx => self.handle_pointer_move(ctx),
    )
    let h_up = self.router.on(self.scene_root, @locus.PointerEventKind::Up, ctx => {
      self.handle_pointer_up(ctx)
    })
    let h_cancel = self.router.on(
      self.scene_root,
      @locus.PointerEventKind::Cancel,
      ctx => self.handle_pointer_cancel(ctx),
    )
    let h_wheel = self.router.on(
      self.scene_root,
      @locus.PointerEventKind::Wheel,
      ctx => self.handle_pointer_wheel(ctx),
    )
    if h_down.is_valid() {
      self.pointer_listeners.push(h_down)
    }
    if h_move.is_valid() {
      self.pointer_listeners.push(h_move)
    }
    if h_up.is_valid() {
      self.pointer_listeners.push(h_up)
    }
    if h_cancel.is_valid() {
      self.pointer_listeners.push(h_cancel)
    }
    if h_wheel.is_valid() {
      self.pointer_listeners.push(h_wheel)
    }
  })
}

///|
fn TextEditorView::dispose_internal(
  self : TextEditorView,
  from_scope_cleanup : Bool,
) -> Unit {
  if !self.alive {
    return
  }
  self.alive = false
  self.release_active_capture()
  for h in self.pointer_listeners {
    ignore(self.router.off(h))
  }
  self.pointer_listeners.clear()
  self.pointer_listeners.shrink_to_fit()
  self.unbind_focus_internal()
  self.selection_nodes.clear()
  self.selection_nodes.shrink_to_fit()
  self.visible_selection_count = 0
  self.ime_underline_nodes.clear()
  self.ime_underline_nodes.shrink_to_fit()
  self.visible_ime_underline_count = 0
  self.visuals_dirty = false
  match self.committed_text_sig {
    Some(sig) => {
      self.committed_text_sig = None
      self.rt.dispose_signal(sig)
    }
    None => ()
  }
  match self.display_text_sig {
    Some(sig) => {
      self.display_text_sig = None
      self.rt.dispose_signal(sig)
    }
    None => ()
  }
  if self.scene_root.is_valid() {
    ignore(self.scene.remove_node(self.scene_root))
  }
  if self.layout_box.is_valid() {
    ignore(self.layout.remove_node(self.layout_box))
  }
  match self.scope_id {
    Some(sid) => {
      self.scope_id = None
      if !from_scope_cleanup {
        self.rt.dispose_scope(sid)
      }
    }
    None => ()
  }
  match self.linked_dispose_scope {
    Some(linked) => {
      self.linked_dispose_scope = None
      if !from_scope_cleanup && self.rt.is_scope_alive(linked) {
        self.rt.dispose_scope(linked)
      }
    }
    None => ()
  }
}

///|
/// Idempotently disposes the view, releasing any active pointer capture,
/// unregistering router and focus listeners, removing layout and scene
/// subtrees, and disposing its child `@delta.OwnerScope` if attached.
pub fn TextEditorView::dispose(self : TextEditorView) -> Unit {
  self.dispose_internal(false)
}

///|
/// Returns `true` when the view is live and owns valid layout/scene handles.
pub fn TextEditorView::is_valid(self : TextEditorView) -> Bool {
  self.alive && self.layout_box.is_valid() && self.scene_root.is_valid()
}

///|
pub fn TextEditorView::is_alive(self : TextEditorView) -> Bool {
  self.alive
}

///|
/// Reactively reads the editor's committed text, tracking the view's custom
/// `@delta` signal when alive. Does not notify on IME composition previews
/// until the text is actually committed.
pub fn TextEditorView::committed_text(self : TextEditorView) -> String {
  if self.alive {
    match self.committed_text_sig {
      Some(sig) => self.rt.track_signal(sig)
      None => ()
    }
  }
  self.state.committed_text()
}

///|
/// Reactively reads the editor's display text (committed text with any active
/// IME marked composition spliced in), tracking the view's custom `@delta`
/// signal when alive.
pub fn TextEditorView::display_text(self : TextEditorView) -> String {
  if self.alive {
    match self.display_text_sig {
      Some(sig) => self.rt.track_signal(sig)
      None => ()
    }
  }
  self.state.display_text()
}

///|
/// Returns monotonic counters incremented when internal view-owned user
/// interactions (blur composition finalization or pointer-down composition
/// commit, excluding deferred external sync overrides) mutate committed or
/// display text.
pub fn TextEditorView::internal_text_change_seqs(
  self : TextEditorView,
) -> (Int64, Int64) {
  (self.internal_user_committed_seq, self.internal_user_display_seq)
}

///|
/// Returns `true` when this alive view has pending visual overlay updates
/// (caret, selection, or IME underlines) awaiting `sync_visuals()`.
pub fn TextEditorView::needs_visual_sync(self : TextEditorView) -> Bool {
  self.alive && self.visuals_dirty
}

///|
/// Marks this alive view's visual overlays dirty so the next frame synchronizes
/// caret, selection, and IME underline geometry even if layout emitted zero
/// patches.
pub fn TextEditorView::mark_visuals_dirty(self : TextEditorView) -> Unit {
  if self.alive {
    self.visuals_dirty = true
  }
}

///|
fn TextEditorView::notify_text_signals_if_changed(
  self : TextEditorView,
) -> Unit {
  if !self.alive {
    return
  }
  let cur_committed = self.state.committed_text()
  let committed_changed = cur_committed != self.last_notified_committed_text
  if committed_changed {
    self.last_notified_committed_text = cur_committed
  }
  let cur_display = self.state.display_text()
  let display_changed = cur_display != self.last_notified_display_text
  if display_changed {
    self.last_notified_display_text = cur_display
  }
  if committed_changed && display_changed {
    self.rt.batch(() => {
      match self.committed_text_sig {
        Some(sig) => self.rt.notify_signal(sig)
        None => ()
      }
      if self.alive {
        match self.display_text_sig {
          Some(sig) => self.rt.notify_signal(sig)
          None => ()
        }
      }
    })
  } else if committed_changed {
    match self.committed_text_sig {
      Some(sig) => self.rt.notify_signal(sig)
      None => ()
    }
  } else if display_changed {
    match self.display_text_sig {
      Some(sig) => self.rt.notify_signal(sig)
      None => ()
    }
  }
}

///|
/// Returns `true` when this editor is in secure (password-mask) mode.
pub fn TextEditorView::is_secure(self : TextEditorView) -> Bool {
  self.state.is_secure()
}

///|
/// Returns `true` when this editor is in read-only mode (selectable/copyable,
/// caret hidden, user editing and IME disabled).
pub fn TextEditorView::is_read_only(self : TextEditorView) -> Bool {
  self.state.is_read_only()
}

///|
/// Returns the text rendered into `@layout.LayoutEngine` and exposed to
/// accessibility/IME readback: identical to `state.display_text()` when
/// non-secure, or a 1:1 UTF-16 masked string where every non-`\n`/non-`\r`
/// code unit is mapped to `'•'` (`U+2022`) when `is_secure()` is `true`.
pub fn TextEditorView::rendered_display_text(self : TextEditorView) -> String {
  let text = self.state.display_text()
  if self.state.is_secure() {
    mask_text_for_secure(text)
  } else {
    text
  }
}

///|
/// Updates secure (password-mask) mode at runtime. When the flag changes on an
/// alive view, immediately syncs the masked/unmasked text into `layout_text`
/// and marks visual overlays dirty for single-frame layout/scene/a11y refresh.
pub fn TextEditorView::set_secure(
  self : TextEditorView,
  secure : Bool,
) -> Bool {
  if !self.alive {
    return false
  }
  if !self.state.set_secure(secure) {
    return false
  }
  ignore(self.sync_text_to_layout())
  self.scroll_to_caret_pending = true
  self.visuals_dirty = true
  self.sync_visuals_if_layout_ready()
  true
}

///|
pub fn TextEditorView::state(self : TextEditorView) -> TextEditorState {
  self.state
}

///|
pub fn TextEditorView::style(self : TextEditorView) -> EditorViewStyle {
  self.style
}

///|
pub fn TextEditorView::layout_box(
  self : TextEditorView,
) -> @layout.LayoutNodeId {
  self.layout_box
}

///|
pub fn TextEditorView::layout_text(
  self : TextEditorView,
) -> @layout.LayoutNodeId {
  self.layout_text
}

///|
pub fn TextEditorView::scene_root(self : TextEditorView) -> @locus.SceneNodeId {
  self.scene_root
}

///|
pub fn TextEditorView::scene_selection_layer(
  self : TextEditorView,
) -> @locus.SceneNodeId {
  self.scene_selection_layer
}

///|
pub fn TextEditorView::scene_text(self : TextEditorView) -> @locus.SceneNodeId {
  self.scene_text
}

///|
pub fn TextEditorView::scene_ime_underline_layer(
  self : TextEditorView,
) -> @locus.SceneNodeId {
  self.scene_ime_underline_layer
}

///|
pub fn TextEditorView::scene_caret(self : TextEditorView) -> @locus.SceneNodeId {
  self.scene_caret
}

///|
pub fn TextEditorView::is_focused(self : TextEditorView) -> Bool {
  self.focused
}

///|
pub fn TextEditorView::is_caret_blink_on(self : TextEditorView) -> Bool {
  self.caret_blink_on
}

///|
pub fn TextEditorView::is_dragging(self : TextEditorView) -> Bool {
  self.dragging_pointer is Some(_)
}

///|
pub fn TextEditorView::dragging_pointer_id(self : TextEditorView) -> Int32? {
  self.dragging_pointer
}

///|
/// Returns the internal `W_children` scroll offset currently applied to
/// `scene_root` (`(0.0, 0.0)` when unlaid out or disposed).
pub fn TextEditorView::scroll_offset(self : TextEditorView) -> @locus.Vec2 {
  if !self.alive {
    return @locus.Vec2::zero()
  }
  self.scene.scroll_offset(self.scene_root).unwrap_or(@locus.Vec2::zero())
}

///|
/// Returns the current horizontal internal scroll offset (`>= 0.0`).
pub fn TextEditorView::scroll_x(self : TextEditorView) -> Double {
  self.scroll_offset().x()
}

///|
/// Returns the current vertical internal scroll offset (`>= 0.0`).
pub fn TextEditorView::scroll_y(self : TextEditorView) -> Double {
  self.scroll_offset().y()
}

///|
pub fn TextEditorView::diagnostics(
  self : TextEditorView,
) -> EditorViewDiagnostics {
  let active_capture = match self.dragging_pointer {
    Some(pid) => self.router.captured_node(pid) == Some(self.scene_root)
    None => false
  }
  {
    is_alive: self.alive,
    has_child_scope: self.scope_id is Some(_),
    active_pointer_listeners: self.pointer_listeners.length(),
    has_active_capture: active_capture,
    has_focus_listener: self.focus_listener.is_valid(),
    pooled_selection_nodes: self.selection_nodes.length(),
    visible_selection_nodes: self.visible_selection_count,
    pooled_ime_underline_nodes: self.ime_underline_nodes.length(),
    visible_ime_underline_nodes: self.visible_ime_underline_count,
    editor: self.state.diagnostics(),
  }
}

///|
/// Releases any active pointer capture currently held by this view.
pub fn TextEditorView::release_active_capture(self : TextEditorView) -> Unit {
  self.drag_granularity = DragGranularity::Character
  self.drag_anchor_range = TextRange::empty(0)
  match self.dragging_pointer {
    Some(pid) => {
      self.dragging_pointer = None
      if self.router.captured_node(pid) == Some(self.scene_root) {
        ignore(self.router.release_pointer_capture(pid))
      }
    }
    None => ()
  }
}

///|
fn TextEditorView::unbind_focus_internal(self : TextEditorView) -> Unit {
  match self.focus_manager {
    Some(fm) =>
      if self.focus_listener.is_valid() {
        ignore(fm.off_focus_listener(self.focus_listener))
      }
    None => ()
  }
  self.focus_manager = None
  self.focus_node = @focus.FocusId::none()
  self.focus_listener = @focus.FocusListenerId::none()
}

///|
/// Unbinds any attached `FocusManager` listener without disposing the view.
pub fn TextEditorView::unbind_focus(self : TextEditorView) -> Unit {
  self.unbind_focus_internal()
}

///|
/// Binds this editor view to a live `@focus.FocusId` inside `focus_manager`.
///
/// Focus transitions toggle caret visibility with zero layout invalidation;
/// blur transitions finalize active IME composition per `style.blur_policy`
/// and hide the caret.
pub fn TextEditorView::bind_focus(
  self : TextEditorView,
  focus_manager : @focus.FocusManager,
  focus_node : @focus.FocusId,
) -> Bool {
  if !self.alive || !focus_manager.is_alive(focus_node) {
    return false
  }
  self.unbind_focus_internal()
  let mut handle = @focus.FocusListenerId::none()
  self.rt.without_owner(() => {
    handle = focus_manager.on_node_focus(focus_node, kind => {
      if !self.alive {
        return
      }
      match kind {
        Focus => self.set_focused(true)
        Blur => self.set_focused(false)
      }
    })
  })
  if !handle.is_valid() {
    return false
  }
  self.focus_manager = Some(focus_manager)
  self.focus_node = focus_node
  self.focus_listener = handle
  self.focused = focus_manager.focused() == Some(focus_node)
  ignore(self.apply_caret_scene_visibility())
  true
}

///|
fn TextEditorView::should_show_caret(self : TextEditorView) -> Bool {
  if !self.alive || self.state.is_read_only() {
    return false
  }
  if !self.focused && !self.style.caret_visible_when_unfocused {
    return false
  }
  if !self.caret_blink_on {
    return false
  }
  match self.state.composition() {
    Some(comp) => comp.selected_range().is_empty()
    None => self.state.selection().is_collapsed()
  }
}

///|
/// Updates ONLY `scene.set_visible(self.scene_caret, ...)` without touching
/// layout, text nodes, or any other scene node.
fn TextEditorView::apply_caret_scene_visibility(self : TextEditorView) -> Bool {
  if !self.alive {
    return false
  }
  let target = self.should_show_caret()
  let current = self.scene.visible(self.scene_caret).unwrap_or(false)
  if current != target {
    ignore(self.scene.set_visible(self.scene_caret, target))
  }
  target
}

///|
/// Sets the blink phase of the independent `2px` caret node.
///
/// Touches ONLY `scene.set_visible(self.scene_caret, ...)` — guaranteed zero
/// layout invalidation and zero `text_measure_calls`, producing at most a
/// single micro-damage rectangle (`< 1000 px²`) under a 4K viewport.
pub fn TextEditorView::set_caret_visible(
  self : TextEditorView,
  visible : Bool,
) -> Bool {
  if !self.alive {
    return false
  }
  self.caret_blink_on = visible
  self.apply_caret_scene_visibility()
}

///|
/// Toggles the caret blink phase. Touches ONLY `scene.set_visible(scene_caret)`
/// with zero layout invalidation and zero `text_measure_calls`.
pub fn TextEditorView::toggle_caret_blink(self : TextEditorView) -> Bool {
  if !self.alive {
    return false
  }
  self.caret_blink_on = !self.caret_blink_on
  self.apply_caret_scene_visibility()
}

///|
/// Returns the current scene visibility of the independent `scene_caret` node.
pub fn TextEditorView::is_caret_scene_visible(self : TextEditorView) -> Bool {
  if !self.alive {
    return false
  }
  self.scene.visible(self.scene_caret).unwrap_or(false)
}

///|
/// Returns the current local rect of `scene_caret` in `scene_root` coordinates.
pub fn TextEditorView::caret_scene_rect(self : TextEditorView) -> @locus.Rect? {
  if !self.alive {
    return None
  }
  self.scene.rect(self.scene_caret)
}

///|
/// Updates keyboard focus state on this view.
///
/// - When focusing: resets `caret_blink_on = true` and shows `scene_caret`
///   without touching layout or text measurement.
/// - When blurring: if an IME composition is active, finalizes it according to
///   `style.blur_policy` and syncs layout/underlines; otherwise ONLY hides
///   `scene_caret` with zero layout invalidation.
pub fn TextEditorView::set_focused(
  self : TextEditorView,
  focused : Bool,
) -> Unit {
  if !self.alive {
    return
  }
  if focused {
    self.focused = true
    self.caret_blink_on = true
    ignore(self.apply_caret_scene_visibility())
    return
  }
  let had_composition = self.state.has_marked_text()
  let before_committed = self.state.committed_text()
  let before_display = self.state.display_text()
  let pending_ver_before = self.state.pending_external_sync_version()
  let ver_before = self.state.edit_version()
  self.focused = false
  self.release_active_capture()
  if had_composition {
    ignore(self.state.on_blur(policy=self.style.blur_policy))
    let superseded_by_external = match pending_ver_before {
      Some(pv) =>
        match self.style.blur_policy {
          BlurPolicy::CommitComposition => pv >= ver_before + 1L
          BlurPolicy::CancelComposition =>
            pv >= ver_before && self.state.committed_text() != before_committed
        }
      None => false
    }
    if !superseded_by_external {
      if self.state.committed_text() != before_committed {
        self.internal_user_committed_seq = self.internal_user_committed_seq + 1L
      }
      if self.state.display_text() != before_display {
        self.internal_user_display_seq = self.internal_user_display_seq + 1L
      }
    }
    ignore(self.sync_text_to_layout())
    self.visuals_dirty = true
    self.sync_visuals_if_layout_ready()
    self.notify_text_signals_if_changed()
  } else {
    ignore(self.apply_caret_scene_visibility())
  }
}

///|
/// Updates `EditorViewStyle` on this view, dirtying layout and scrolling to the
/// caret only if layout or typography styles actually changed. Color-only theme
/// updates never invalidate layout or reset the user's scroll position while
/// synchronously refreshing root, text, caret, selection, and IME underline colors.
pub fn TextEditorView::set_style(
  self : TextEditorView,
  style : EditorViewStyle,
) -> Unit {
  if !self.alive {
    return
  }
  let prev = self.style
  self.style = style
  let mut layout_changed = false
  if prev.box_style != style.box_style {
    ignore(self.layout.set_style(self.layout_box, style.box_style))
    layout_changed = true
  }
  let prev_eff_text_layout = effective_text_layout_style(self.state, prev)
  let next_eff_text_layout = effective_text_layout_style(self.state, style)
  if prev_eff_text_layout != next_eff_text_layout {
    ignore(self.layout.set_style(self.layout_text, next_eff_text_layout))
    layout_changed = true
  }
  let prev_eff_ts = effective_text_style(self.state, prev)
  let next_eff_ts = effective_text_style(self.state, style)
  if prev_eff_ts != next_eff_ts {
    let text = self.rendered_display_text()
    self.last_synced_text = text
    ignore(self.layout.set_text(self.layout_text, text, text_style=next_eff_ts))
    layout_changed = true
  }
  if prev.background_color != style.background_color {
    self.sync_root_clip()
  }
  if prev.text_color != style.text_color {
    ignore(
      self.scene.set_visual(
        self.scene_text,
        @locus.NodeVisual::from_text_run(
          @locus.TextRunVisual::new(style.text_color),
          pointer_events=@locus.PointerEvents::None,
        ),
      ),
    )
  }
  if prev.caret_color != style.caret_color {
    ignore(
      self.scene.set_visual(
        self.scene_caret,
        @locus.NodeVisual::from_box(
          @locus.BoxVisual::solid(style.caret_color),
          pointer_events=@locus.PointerEvents::None,
        ),
      ),
    )
  }
  if layout_changed {
    self.scroll_to_caret_pending = true
  }
  let overlay_visual_changed = layout_changed ||
    prev.selection_color != style.selection_color ||
    prev.caret_width != style.caret_width ||
    prev.caret_visible_when_unfocused != style.caret_visible_when_unfocused ||
    prev.ime_underline_color != style.ime_underline_color ||
    prev.ime_sub_selection_underline_color !=
      style.ime_sub_selection_underline_color ||
    prev.ime_underline_thickness != style.ime_underline_thickness ||
    prev.ime_sub_selection_underline_thickness !=
      style.ime_sub_selection_underline_thickness
  if overlay_visual_changed {
    self.visuals_dirty = true
    self.sync_visuals_if_layout_ready()
  }
}

///|
/// Synchronizes `rendered_display_text()` into `layout_text` only when the
/// rendered text actually changed since the last sync. Returns `true` if
/// `layout.set_text(...)` was invoked.
pub fn TextEditorView::sync_text_to_layout(self : TextEditorView) -> Bool {
  if !self.alive {
    return false
  }
  let display = self.rendered_display_text()
  if display == self.last_synced_text {
    return false
  }
  self.last_synced_text = display
  ignore(
    self.layout.set_text(
      self.layout_text,
      display,
      text_style=effective_text_style(self.state, self.style),
    ),
  )
  true
}

///|
fn TextEditorView::desired_root_clip(self : TextEditorView) -> @locus.ClipShape {
  match self.scene.rect(self.scene_root) {
    Some(r) if r.width() > 0.0 && r.height() > 0.0 =>
      @locus.ClipShape::rect(@locus.Rect::new(0.0, 0.0, r.width(), r.height()))
    _ => @locus.ClipShape::none()
  }
}

///|
fn TextEditorView::sync_root_clip(self : TextEditorView) -> Unit {
  let clip = self.desired_root_clip()
  let target = @locus.NodeVisual::from_box(
    @locus.BoxVisual::solid(self.style.background_color),
    clip~,
    pointer_events=@locus.PointerEvents::Auto,
  )
  if self.scene.visual(self.scene_root) != Some(target) {
    ignore(self.scene.set_visual(self.scene_root, target))
  }
}

///|
fn TextEditorView::sync_scroll_to_caret(
  self : TextEditorView,
  caret_rect : @locus.Rect,
) -> Unit {
  if self.layout.is_dirty(self.layout_text) ||
    self.layout.is_dirty(self.layout_box) {
    return
  }
  let root_rect = match self.scene.rect(self.scene_root) {
    Some(r) if r.width() > 0.0 && r.height() > 0.0 => r
    _ => return
  }
  let root_w = root_rect.width()
  let root_h = root_rect.height()
  let (ox, oy) = self.text_origin_in_root()
  let (inset_l, inset_r, inset_t, inset_b) = match
    self.layout.committed_frame(self.layout_box) {
    Some(box_frame) => {
      let pad = box_frame.padding()
      let brd = box_frame.border()
      (
        brd.left() + pad.left(),
        brd.right() + pad.right(),
        brd.top() + pad.top(),
        brd.bottom() + pad.bottom(),
      )
    }
    None => (ox, ox, oy, oy)
  }
  let cw = caret_rect.width()
  let ch = caret_rect.height()
  let cx = caret_rect.min_x()
  let cy = caret_rect.min_y()
  let (view_left, view_right) = if root_w - inset_l - inset_r >= cw {
    (inset_l, root_w - inset_r)
  } else {
    (0.0, root_w)
  }
  let (view_top, view_bottom) = if root_h - inset_t - inset_b >= 1.0 {
    (inset_t, root_h - inset_b)
  } else {
    (0.0, root_h)
  }
  let cur = self.scene
    .scroll_offset(self.scene_root)
    .unwrap_or(@locus.Vec2::zero())
  let mut sx = cur.x()
  let mut sy = cur.y()
  let (text_w, text_h) = match self.layout.committed_frame(self.layout_text) {
    Some(tf) => {
      let w = if tf.content_size().width() > tf.rect().width() {
        tf.content_size().width()
      } else {
        tf.rect().width()
      }
      let h = if tf.content_size().height() > tf.rect().height() {
        tf.content_size().height()
      } else {
        tf.rect().height()
      }
      (w, h)
    }
    None =>
      match self.scene.rect(self.scene_text) {
        Some(tr) => (tr.width(), tr.height())
        None => (0.0, 0.0)
      }
  }
  let max_right = if ox + text_w + cw > cx + cw {
    ox + text_w + cw
  } else {
    cx + cw
  }
  let max_sx = if max_right > view_right { max_right - view_right } else { 0.0 }
  if sx > max_sx {
    sx = max_sx
  }
  if sx < 0.0 {
    sx = 0.0
  }
  if self.scroll_to_caret_pending {
    if cx + cw - sx > view_right {
      sx = cx + cw - view_right
    }
    if cx - sx < view_left {
      sx = cx - view_left
    }
    if sx < 0.0 {
      sx = 0.0
    }
  }
  if self.state.is_single_line() {
    sy = 0.0
  } else {
    let max_bottom = if oy + text_h > cy + ch { oy + text_h } else { cy + ch }
    let max_sy = if max_bottom > view_bottom {
      max_bottom - view_bottom
    } else {
      0.0
    }
    if sy > max_sy {
      sy = max_sy
    }
    if sy < 0.0 {
      sy = 0.0
    }
    if self.scroll_to_caret_pending {
      if cy + ch - sy > view_bottom {
        sy = cy + ch - view_bottom
      }
      if cy - sy < view_top {
        sy = cy - view_top
      }
      if sy < 0.0 {
        sy = 0.0
      }
    }
  }
  if (sx - cur.x()).abs() > 1.0e-6 || (sy - cur.y()).abs() > 1.0e-6 {
    ignore(
      self.scene.set_scroll_offset(self.scene_root, @locus.Vec2::new(sx, sy)),
    )
  }
}

///|
fn TextEditorView::handle_pointer_wheel(
  self : TextEditorView,
  ctx : @locus.PointerEventContext,
) -> Unit {
  if !self.alive {
    return
  }
  let ev = ctx.event()
  let raw_dx = ev.delta_x()
  let raw_dy = ev.delta_y()
  let dx = if raw_dx.is_nan() || raw_dx.is_inf() { 0.0 } else { raw_dx }
  let dy = if raw_dy.is_nan() || raw_dy.is_inf() { 0.0 } else { raw_dy }
  if dx == 0.0 && dy == 0.0 {
    return
  }
  let root_rect = match self.scene.rect(self.scene_root) {
    Some(r) if r.width() > 0.0 && r.height() > 0.0 => r
    _ => return
  }
  let root_w = root_rect.width()
  let root_h = root_rect.height()
  let (ox, oy) = self.text_origin_in_root()
  let (inset_l, inset_r, inset_t, inset_b) = match
    self.layout.committed_frame(self.layout_box) {
    Some(box_frame) => {
      let pad = box_frame.padding()
      let brd = box_frame.border()
      (
        brd.left() + pad.left(),
        brd.right() + pad.right(),
        brd.top() + pad.top(),
        brd.bottom() + pad.bottom(),
      )
    }
    None => (ox, ox, oy, oy)
  }
  let cw = self.style.caret_width
  let view_right = if root_w - inset_l - inset_r >= cw {
    root_w - inset_r
  } else {
    root_w
  }
  let view_bottom = if root_h - inset_t - inset_b >= 1.0 {
    root_h - inset_b
  } else {
    root_h
  }
  let (text_w, text_h) = match self.layout.committed_frame(self.layout_text) {
    Some(tf) => {
      let w = if tf.content_size().width() > tf.rect().width() {
        tf.content_size().width()
      } else {
        tf.rect().width()
      }
      let h = if tf.content_size().height() > tf.rect().height() {
        tf.content_size().height()
      } else {
        tf.rect().height()
      }
      (w, h)
    }
    None =>
      match self.scene.rect(self.scene_text) {
        Some(tr) => (tr.width(), tr.height())
        None => (0.0, 0.0)
      }
  }
  let max_sx = if ox + text_w + cw > view_right {
    ox + text_w + cw - view_right
  } else {
    0.0
  }
  let max_sy = if self.state.is_single_line() {
    0.0
  } else if oy + text_h > view_bottom {
    oy + text_h - view_bottom
  } else {
    0.0
  }
  let cur = self.scene
    .scroll_offset(self.scene_root)
    .unwrap_or(@locus.Vec2::zero())
  let mut next_sx = cur.x() + dx
  if next_sx < 0.0 {
    next_sx = 0.0
  }
  if next_sx > max_sx {
    next_sx = max_sx
  }
  let mut next_sy = if self.state.is_single_line() { 0.0 } else { cur.y() + dy }
  if next_sy < 0.0 {
    next_sy = 0.0
  }
  if next_sy > max_sy {
    next_sy = max_sy
  }
  if (next_sx - cur.x()).abs() > 1.0e-6 || (next_sy - cur.y()).abs() > 1.0e-6 {
    self.scroll_to_caret_pending = false
    ignore(
      self.scene.set_scroll_offset(
        self.scene_root,
        @locus.Vec2::new(next_sx, next_sy),
      ),
    )
    ctx.stop_propagation()
  }
}

///|
fn TextEditorView::text_origin_in_root(
  self : TextEditorView,
) -> (Double, Double) {
  match self.scene.rect(self.scene_text) {
    Some(r) => (r.min_x(), r.min_y())
    None => (0.0, 0.0)
  }
}

///|
fn TextEditorView::sync_rect_pool(
  self : TextEditorView,
  layer : @locus.SceneNodeId,
  pool : Array[@locus.SceneNodeId],
  specs : Array[(@locus.Rect, @locus.Color)],
) -> Int32 {
  let count = specs.length()
  while pool.length() < count {
    let (_, color) = specs[pool.length()]
    let mut node = @locus.SceneNodeId::none()
    self.rt.without_owner(() => {
      node = self.scene.create_node(
        visual=@locus.NodeVisual::from_box(
          @locus.BoxVisual::solid(color),
          pointer_events=@locus.PointerEvents::None,
        ),
        visible=false,
      )
      ignore(self.scene.append_child(layer, node))
    })
    pool.push(node)
  }
  for i = 0; i < count; i = i + 1 {
    let node = pool[i]
    let (rect, color) = specs[i]
    let target_visual = @locus.NodeVisual::from_box(
      @locus.BoxVisual::solid(color),
      pointer_events=@locus.PointerEvents::None,
    )
    if self.scene.visual(node) != Some(target_visual) {
      ignore(self.scene.set_visual(node, target_visual))
    }
    if self.scene.rect(node) != Some(rect) {
      ignore(self.scene.set_rect(node, rect))
    }
    if self.scene.visible(node) != Some(true) {
      ignore(self.scene.set_visible(node, true))
    }
  }
  for i = count; i < pool.length(); i = i + 1 {
    let node = pool[i]
    if self.scene.visible(node) != Some(false) {
      ignore(self.scene.set_visible(node, false))
    }
  }
  count
}

///|
fn TextEditorView::hide_rect_pool(
  self : TextEditorView,
  pool : Array[@locus.SceneNodeId],
) -> Unit {
  for i = 0; i < pool.length(); i = i + 1 {
    let node = pool[i]
    if self.scene.visible(node) != Some(false) {
      ignore(self.scene.set_visible(node, false))
    }
  }
}

///|
fn TextEditorView::is_layout_ready_for_visuals(self : TextEditorView) -> Bool {
  !self.layout.is_dirty(self.layout_text) &&
  !self.layout.is_dirty(self.layout_box) &&
  self.layout.committed_frame(self.layout_text) is Some(_) &&
  self.layout.committed_frame(self.layout_box) is Some(_)
}

///|
fn TextEditorView::sync_visuals_if_layout_ready(self : TextEditorView) -> Unit {
  if !self.alive {
    return
  }
  if self.is_layout_ready_for_visuals() {
    self.sync_visuals()
  } else {
    ignore(self.apply_caret_scene_visibility())
    if self.state.selected_range().is_empty() &&
      self.visible_selection_count > 0 {
      self.hide_rect_pool(self.selection_nodes)
      self.visible_selection_count = 0
    }
    if self.state.composition() is None && self.visible_ime_underline_count > 0 {
      self.hide_rect_pool(self.ime_underline_nodes)
      self.visible_ime_underline_count = 0
    }
    self.visuals_dirty = true
  }
}

///|
/// Synchronizes `scene_caret`, `scene_selection_layer`, and
/// `scene_ime_underline_layer` against the current `state` and `layout_text`'s
/// committed shaped text frame, aligning all overlay geometry to `scene_text`'s
/// origin inside `scene_root` (preserving non-zero padding and inner offsets).
///
/// Never calls `layout.set_text` or dirties layout nodes.
pub fn TextEditorView::sync_visuals(
  self : TextEditorView,
  query? : &@layout.TextLayoutQuery,
) -> Unit {
  if !self.alive {
    return
  }
  let q = match query {
    Some(override_q) => override_q
    None => self.query
  }
  let layout_ready = self.is_layout_ready_for_visuals()
  let (ox, oy) = self.text_origin_in_root()
  // 1. Sync caret rect in `scene_root` coordinates.
  let caret_offset = self.state.caret_offset()
  let caret_query_res = self.layout.caret_rect(
    self.layout_text,
    caret_offset,
    q,
  )
  let query_ready = self.state.display_text().is_empty() ||
    caret_query_res is Some(_)
  let caret_rect = match caret_query_res {
    Some(local_c) => {
      let h = if local_c.height() > 0.0 {
        local_c.height()
      } else {
        fallback_line_height(self.style.text_style)
      }
      @locus.Rect::new(
        ox + local_c.x(),
        oy + local_c.y(),
        self.style.caret_width,
        h,
      )
    }
    None =>
      @locus.Rect::new(
        ox,
        oy,
        self.style.caret_width,
        fallback_line_height(self.style.text_style),
      )
  }
  if self.scene.rect(self.scene_caret) != Some(caret_rect) {
    ignore(self.scene.set_rect(self.scene_caret, caret_rect))
  }
  self.sync_root_clip()
  self.sync_scroll_to_caret(caret_rect)
  ignore(self.apply_caret_scene_visibility())
  // 2. Sync selection highlight rectangles.
  let sel_specs : Array[(@locus.Rect, @locus.Color)] = []
  let active_sel = self.state.selected_range()
  if !active_sel.is_empty() {
    let rects = self.layout.selection_rects(
      self.layout_text,
      active_sel.start,
      active_sel.end,
      q,
    )
    for r in rects {
      if r.width() > 0.0 && r.height() > 0.0 {
        sel_specs.push(
          (
            @locus.Rect::new(ox + r.x(), oy + r.y(), r.width(), r.height()),
            self.style.selection_color,
          ),
        )
      }
    }
  }
  self.visible_selection_count = self.sync_rect_pool(
    self.scene_selection_layer,
    self.selection_nodes,
    sel_specs,
  )
  // 3. Sync IME marked-text underlines and sub-selection thick underlines.
  let ime_specs : Array[(@locus.Rect, @locus.Color)] = []
  match self.state.composition() {
    Some(comp) => {
      let mr = comp.marked_range()
      if !mr.is_empty() {
        let base_t = self.style.ime_underline_thickness
        let m_rects = self.layout.selection_rects(
          self.layout_text,
          mr.start,
          mr.end,
          q,
        )
        for r in m_rects {
          if r.width() > 0.0 {
            let y_off = if r.height() > base_t {
              r.height() - base_t
            } else {
              0.0
            }
            ime_specs.push(
              (
                @locus.Rect::new(
                  ox + r.x(),
                  oy + r.y() + y_off,
                  r.width(),
                  base_t,
                ),
                self.style.ime_underline_color,
              ),
            )
          }
        }
      }
      let sr = comp.selected_range()
      if !sr.is_empty() {
        let sub_t = self.style.ime_sub_selection_underline_thickness
        let s_rects = self.layout.selection_rects(
          self.layout_text,
          sr.start,
          sr.end,
          q,
        )
        for r in s_rects {
          if r.width() > 0.0 {
            let y_off = if r.height() > sub_t {
              r.height() - sub_t
            } else {
              0.0
            }
            ime_specs.push(
              (
                @locus.Rect::new(
                  ox + r.x(),
                  oy + r.y() + y_off,
                  r.width(),
                  sub_t,
                ),
                self.style.ime_sub_selection_underline_color,
              ),
            )
          }
        }
      }
    }
    None => ()
  }
  self.visible_ime_underline_count = self.sync_rect_pool(
    self.scene_ime_underline_layer,
    self.ime_underline_nodes,
    ime_specs,
  )
  if layout_ready && query_ready {
    self.visuals_dirty = false
  } else {
    self.visuals_dirty = true
  }
}

///|
/// Standalone convenience helper: syncs display text to `layout_text`, runs
/// incremental layout rooted at `layout_box`, applies all emitted patches to
/// `scene`, and synchronizes caret/selection/IME overlay visuals.
pub fn TextEditorView::compute_and_sync(
  self : TextEditorView,
  available_width : @layout.AvailableSpace,
  available_height : @layout.AvailableSpace,
  measurer : &@layout.TextMeasurer,
  query? : &@layout.TextLayoutQuery,
  scale_factor~ : Double = 1.0,
) -> @layout.ComputeResult {
  ignore(self.sync_text_to_layout())
  let res = self.layout.compute_incremental(
    self.layout_box,
    available_width,
    available_height,
    measurer,
    scale_factor~,
  )
  ignore(apply_layout_patches(self.layout, self.scene, res.patches))
  self.sync_visuals(query?)
  res
}

///|
/// Returns the number of currently visible selection highlight rects.
pub fn TextEditorView::visible_selection_rect_count(
  self : TextEditorView,
) -> Int32 {
  self.visible_selection_count
}

///|
/// Returns the local rects (in `scene_root` coordinates) of all currently
/// visible selection highlight nodes.
pub fn TextEditorView::visible_selection_rects(
  self : TextEditorView,
) -> Array[@locus.Rect] {
  let out : Array[@locus.Rect] = []
  for i = 0; i < self.visible_selection_count; i = i + 1 {
    if i < self.selection_nodes.length() {
      match self.scene.rect(self.selection_nodes[i]) {
        Some(r) => out.push(r)
        None => ()
      }
    }
  }
  out
}

///|
/// Returns the number of currently visible IME underline nodes (marked base
/// underlines plus sub-selection thick underlines).
pub fn TextEditorView::visible_ime_underline_count(
  self : TextEditorView,
) -> Int32 {
  self.visible_ime_underline_count
}

///|
/// Returns the local rects (in `scene_root` coordinates) of all currently
/// visible IME underline nodes.
pub fn TextEditorView::visible_ime_underline_rects(
  self : TextEditorView,
) -> Array[@locus.Rect] {
  let out : Array[@locus.Rect] = []
  for i = 0; i < self.visible_ime_underline_count; i = i + 1 {
    if i < self.ime_underline_nodes.length() {
      match self.scene.rect(self.ime_underline_nodes[i]) {
        Some(r) => out.push(r)
        None => ()
      }
    }
  }
  out
}

///|
/// Hit-tests a world-space point against `scene_text` using
/// `SceneGraph::world_to_local_point` + `LayoutEngine::hit_test_point`.
///
/// Automatically accounts for editor padding, ancestor scroll containers
/// (`W_children`), and affine transforms (`Transform2D`). Returns `None` if
/// the view is disposed, unlaid out, or has a singular transform.
pub fn TextEditorView::hit_test_world_point(
  self : TextEditorView,
  world_pos : @locus.Vec2,
  query? : &@layout.TextLayoutQuery,
) -> @layout.TextHitResult? {
  if !self.alive {
    return None
  }
  let q = match query {
    Some(override_q) => override_q
    None => self.query
  }
  match self.scene.world_to_local_point(self.scene_text, world_pos) {
    None => None
    Some(local_pt) =>
      if !local_pt.is_finite() {
        None
      } else {
        self.layout.hit_test_point(
          self.layout_text,
          @layout.Point::new(local_pt.x(), local_pt.y()),
          q,
        )
      }
  }
}

///|
fn TextEditorView::is_drag_state_stale(self : TextEditorView) -> Bool {
  self.state.edit_version() != self.drag_edit_version ||
  self.state.has_marked_text() ||
  self.rendered_display_text() != self.last_synced_text
}

///|
fn resolve_hit_cluster_offset(
  text : String,
  hit : @layout.TextHitResult,
) -> Int32 {
  let off = snap_utf16_down(text, hit.utf16_offset())
  if hit.affinity() == @layout.TextAffinity::Trailing && off > 0 {
    let prev = prev_cluster_boundary(text, off)
    if !is_hard_newline_at(text, prev) {
      return prev
    }
  }
  off
}

///|
fn TextEditorView::apply_drag_hit(
  self : TextEditorView,
  hit : @layout.TextHitResult,
) -> Unit {
  match self.drag_granularity {
    DragGranularity::Character =>
      self.state.set_selection(self.drag_anchor, hit.utf16_offset())
    DragGranularity::Word => {
      let text = self.state.committed_text()
      let word_off = resolve_hit_cluster_offset(text, hit)
      let cur = if self.state.is_secure() {
        line_range_at(text, word_off)
      } else {
        word_range_at(text, word_off)
      }
      let anchor_r = self.drag_anchor_range
      if cur.start < anchor_r.start {
        self.state.set_selection(anchor_r.end, cur.start)
      } else if cur.end > anchor_r.end {
        self.state.set_selection(anchor_r.start, cur.end)
      } else {
        self.state.set_selection(anchor_r.start, anchor_r.end)
      }
    }
    DragGranularity::Line => {
      let text = self.state.committed_text()
      let cur = line_range_at(text, hit.utf16_offset())
      let anchor_r = self.drag_anchor_range
      if cur.start < anchor_r.start {
        self.state.set_selection(anchor_r.end, cur.start)
      } else if cur.end > anchor_r.end {
        self.state.set_selection(anchor_r.start, cur.end)
      } else {
        self.state.set_selection(anchor_r.start, anchor_r.end)
      }
    }
  }
}

///|
fn TextEditorView::handle_pointer_down(
  self : TextEditorView,
  ctx : @locus.PointerEventContext,
) -> Unit {
  if !self.alive {
    return
  }
  let ev = ctx.event()
  if ev.button() != @locus.MouseButton::Left {
    return
  }
  // Release any previous pointer's capture before acquiring a new one.
  self.release_active_capture()
  // Acquire keyboard focus if bound to FocusManager. If FocusManager rejects
  // focus (e.g. disabled or blocked by an active modal FocusTrap), do not
  // mutate selection or steal pointer capture.
  match self.focus_manager {
    Some(fm) =>
      if fm.is_alive(self.focus_node) {
        if !fm.focus(self.focus_node) {
          return
        }
        if !self.alive {
          return
        }
      } else {
        self.focused = true
      }
    None => self.focused = true
  }
  let had_composition = self.state.has_marked_text()
  let before_committed = self.state.committed_text()
  let before_display = self.state.display_text()
  // Single authoritative composition-finalization gate (DEF-08 / DEF-09):
  // if a higher-version deferred external sync supersedes the buffer (whether
  // different text or high-version same text), abort before applying pre-sync
  // hit-test coordinates and do NOT acquire a stale drag capture.
  if self.state.finalize_composition_for_edit() {
    ignore(self.sync_text_to_layout())
    self.caret_blink_on = true
    self.visuals_dirty = true
    self.sync_visuals_if_layout_ready()
    self.notify_text_signals_if_changed()
    return
  }
  if had_composition {
    if self.state.committed_text() != before_committed {
      self.internal_user_committed_seq = self.internal_user_committed_seq + 1L
    }
    if self.state.display_text() != before_display {
      self.internal_user_display_seq = self.internal_user_display_seq + 1L
    }
  }
  self.drag_granularity = DragGranularity::Character
  self.drag_anchor_range = TextRange::empty(self.state.selection().anchor)
  match self.hit_test_world_point(ev.world_pos()) {
    Some(hit) => {
      let offset = hit.utf16_offset()
      let clicks = ev.click_count()
      if clicks >= 3 {
        self.drag_granularity = DragGranularity::Line
        if ev.modifiers().shift() {
          let text = self.state.committed_text()
          let anchor_r = line_range_at(text, self.state.selection().anchor)
          let target = line_range_at(text, offset)
          self.drag_anchor_range = anchor_r
          if target.start < anchor_r.start {
            self.state.set_selection(anchor_r.end, target.start)
          } else if target.end > anchor_r.end {
            self.state.set_selection(anchor_r.start, target.end)
          } else {
            self.state.set_selection(anchor_r.start, anchor_r.end)
          }
        } else {
          let range = self.state.select_line_at(offset)
          self.drag_anchor_range = range
        }
      } else if clicks == 2 {
        self.drag_granularity = DragGranularity::Word
        let text = self.state.committed_text()
        let word_off = resolve_hit_cluster_offset(text, hit)
        if ev.modifiers().shift() {
          let anchor_r = if self.state.is_secure() {
            line_range_at(text, self.state.selection().anchor)
          } else {
            word_range_at(text, self.state.selection().anchor)
          }
          let target = if self.state.is_secure() {
            line_range_at(text, word_off)
          } else {
            word_range_at(text, word_off)
          }
          self.drag_anchor_range = anchor_r
          if target.start < anchor_r.start {
            self.state.set_selection(anchor_r.end, target.start)
          } else if target.end > anchor_r.end {
            self.state.set_selection(anchor_r.start, target.end)
          } else {
            self.state.set_selection(anchor_r.start, anchor_r.end)
          }
        } else {
          let range = self.state.select_word_at(word_off)
          self.drag_anchor_range = range
        }
      } else if ev.modifiers().shift() {
        let anchor = self.state.selection().anchor
        self.state.set_selection(anchor, offset)
        self.drag_anchor_range = TextRange::empty(self.state.selection().anchor)
      } else {
        self.state.set_caret(offset)
        self.drag_anchor_range = TextRange::empty(self.state.selection().anchor)
      }
    }
    None => ()
  }
  ignore(self.sync_text_to_layout())
  self.drag_anchor = self.state.selection().anchor
  self.drag_edit_version = self.state.edit_version()
  let pid = ev.pointer_id()
  if self.router.set_pointer_capture(pid, self.scene_root) {
    self.dragging_pointer = Some(pid)
  }
  self.caret_blink_on = true
  self.scroll_to_caret_pending = true
  self.visuals_dirty = true
  self.sync_visuals_if_layout_ready()
  if had_composition {
    self.notify_text_signals_if_changed()
  }
}

///|
fn TextEditorView::handle_pointer_move(
  self : TextEditorView,
  ctx : @locus.PointerEventContext,
) -> Unit {
  if !self.alive {
    return
  }
  let ev = ctx.event()
  match self.dragging_pointer {
    None => return
    Some(pid) => {
      if pid != ev.pointer_id() {
        return
      }
      if self.router.captured_node(pid) != Some(self.scene_root) {
        self.dragging_pointer = None
        return
      }
    }
  }
  if self.is_drag_state_stale() {
    self.release_active_capture()
    ignore(self.sync_text_to_layout())
    self.visuals_dirty = true
    self.sync_visuals_if_layout_ready()
    return
  }
  match self.hit_test_world_point(ev.world_pos()) {
    Some(hit) => {
      self.apply_drag_hit(hit)
      ignore(self.sync_text_to_layout())
      self.caret_blink_on = true
      self.scroll_to_caret_pending = true
      self.visuals_dirty = true
      self.sync_visuals_if_layout_ready()
    }
    None => ()
  }
}

///|
fn TextEditorView::handle_pointer_up(
  self : TextEditorView,
  ctx : @locus.PointerEventContext,
) -> Unit {
  if !self.alive {
    return
  }
  let ev = ctx.event()
  match self.dragging_pointer {
    Some(pid) if pid == ev.pointer_id() => {
      // Upstream `@locus.PointerRouter` unconditionally clears `captured_node`
      // for `pid` on any `PointerEventKind::Up`. For non-Left buttons, never
      // hit-test or alter selection, and clear `dragging_pointer` so
      // `is_dragging()` stays synchronized with `captured_node == None`
      // (DEF-10, Scheme A).
      if ev.button() != @locus.MouseButton::Left {
        self.release_active_capture()
        return
      }
      if self.is_drag_state_stale() {
        self.release_active_capture()
        ignore(self.sync_text_to_layout())
        self.visuals_dirty = true
        self.sync_visuals_if_layout_ready()
        return
      }
      if self.router.captured_node(pid) == Some(self.scene_root) {
        match self.hit_test_world_point(ev.world_pos()) {
          Some(hit) => {
            self.apply_drag_hit(hit)
            ignore(self.sync_text_to_layout())
          }
          None => ()
        }
      }
      self.release_active_capture()
      self.scroll_to_caret_pending = true
      self.visuals_dirty = true
      self.sync_visuals_if_layout_ready()
    }
    _ => ()
  }
}

///|
fn TextEditorView::handle_pointer_cancel(
  self : TextEditorView,
  ctx : @locus.PointerEventContext,
) -> Unit {
  if !self.alive {
    return
  }
  let ev = ctx.event()
  match self.dragging_pointer {
    Some(pid) if pid == ev.pointer_id() => {
      self.release_active_capture()
      self.visuals_dirty = true
      self.sync_visuals_if_layout_ready()
    }
    _ => ()
  }
}

///|
/// Computes the IME candidate window anchor rectangle in world coordinates
/// via `LayoutEngine::caret_rect` + `SceneGraph::local_to_world_rect`.
///
/// Reflects live ancestor `W_children` scroll offsets and affine transforms
/// immediately even before `SceneGraph::flush_frame()` is called.
pub fn TextEditorView::ime_candidate_world_rect(
  self : TextEditorView,
  offset? : Int32,
  query? : &@layout.TextLayoutQuery,
) -> @locus.Rect? {
  if !self.alive {
    return None
  }
  let q = match query {
    Some(override_q) => override_q
    None => self.query
  }
  let target_offset = match offset {
    Some(off) => off
    None => self.state.caret_offset()
  }
  match self.layout.caret_rect(self.layout_text, target_offset, q) {
    None => None
    Some(local_caret) =>
      self.scene.local_to_world_rect(
        self.scene_text,
        layout_rect_to_locus(local_caret),
      )
  }
}

///|
/// Computes the world-space rectangles covering the active IME marked range
/// (`LayoutEngine::selection_rects` + `SceneGraph::local_to_world_rect`).
///
/// Returns `[]` when no IME composition is active or the view is disposed.
pub fn TextEditorView::ime_marked_world_rects(
  self : TextEditorView,
  query? : &@layout.TextLayoutQuery,
) -> Array[@locus.Rect] {
  if !self.alive {
    return []
  }
  let mr = match self.state.marked_range() {
    Some(r) if !r.is_empty() => r
    _ => return []
  }
  let q = match query {
    Some(override_q) => override_q
    None => self.query
  }
  let out : Array[@locus.Rect] = []
  for r in self.layout.selection_rects(self.layout_text, mr.start, mr.end, q) {
    match
      self.scene.local_to_world_rect(self.scene_text, layout_rect_to_locus(r)) {
      Some(wr) => out.push(wr)
      None => ()
    }
  }
  out
}

///|
/// Computes the current caret rectangle in world coordinates.
pub fn TextEditorView::caret_world_rect(
  self : TextEditorView,
  query? : &@layout.TextLayoutQuery,
) -> @locus.Rect? {
  self.ime_candidate_world_rect(query?)
}

///|
/// Computes the world-space rectangles for the active selection range.
pub fn TextEditorView::selection_world_rects(
  self : TextEditorView,
  query? : &@layout.TextLayoutQuery,
) -> Array[@locus.Rect] {
  if !self.alive {
    return []
  }
  let sr = self.state.selected_range()
  if sr.is_empty() {
    return []
  }
  let q = match query {
    Some(override_q) => override_q
    None => self.query
  }
  let out : Array[@locus.Rect] = []
  for r in self.layout.selection_rects(self.layout_text, sr.start, sr.end, q) {
    match
      self.scene.local_to_world_rect(self.scene_text, layout_rect_to_locus(r)) {
      Some(wr) => out.push(wr)
      None => ()
    }
  }
  out
}

///|
fn TextEditorView::after_state_mutation(self : TextEditorView) -> Unit {
  if !self.alive {
    return
  }
  ignore(self.sync_text_to_layout())
  self.caret_blink_on = true
  self.scroll_to_caret_pending = true
  self.visuals_dirty = true
  self.sync_visuals_if_layout_ready()
  self.notify_text_signals_if_changed()
}

///|
pub fn TextEditorView::set_text(self : TextEditorView, text : String) -> Unit {
  if !self.alive {
    return
  }
  self.release_active_capture()
  self.state.set_text(text)
  self.after_state_mutation()
}

///|
pub fn TextEditorView::insert_text(
  self : TextEditorView,
  text : String,
  replacement_range? : TextRange,
) -> Bool {
  if !self.alive || self.state.is_read_only() {
    return false
  }
  let changed = self.state.insert_text(text, replacement_range?)
  self.after_state_mutation()
  changed
}

///|
pub fn TextEditorView::insert_newline(self : TextEditorView) -> Bool {
  if !self.alive || self.state.is_read_only() {
    return false
  }
  let changed = self.state.insert_newline()
  self.after_state_mutation()
  changed
}

///|
pub fn TextEditorView::delete_backward(self : TextEditorView) -> Bool {
  if !self.alive || self.state.is_read_only() {
    return false
  }
  let changed = self.state.delete_backward()
  self.after_state_mutation()
  changed
}

///|
pub fn TextEditorView::delete_forward(self : TextEditorView) -> Bool {
  if !self.alive || self.state.is_read_only() {
    return false
  }
  let changed = self.state.delete_forward()
  self.after_state_mutation()
  changed
}

///|
pub fn TextEditorView::delete_word_backward(self : TextEditorView) -> Bool {
  if !self.alive || self.state.is_read_only() {
    return false
  }
  let changed = self.state.delete_word_backward()
  self.after_state_mutation()
  changed
}

///|
pub fn TextEditorView::delete_word_forward(self : TextEditorView) -> Bool {
  if !self.alive || self.state.is_read_only() {
    return false
  }
  let changed = self.state.delete_word_forward()
  self.after_state_mutation()
  changed
}

///|
pub fn TextEditorView::delete_to_line_start(self : TextEditorView) -> Bool {
  if !self.alive || self.state.is_read_only() {
    return false
  }
  let changed = self.state.delete_to_line_start()
  self.after_state_mutation()
  changed
}

///|
pub fn TextEditorView::delete_to_line_end(self : TextEditorView) -> Bool {
  if !self.alive || self.state.is_read_only() {
    return false
  }
  let changed = self.state.delete_to_line_end()
  self.after_state_mutation()
  changed
}

///|
pub fn TextEditorView::set_caret(self : TextEditorView, offset : Int32) -> Unit {
  if !self.alive {
    return
  }
  self.state.set_caret(offset)
  self.after_state_mutation()
}

///|
pub fn TextEditorView::set_selection(
  self : TextEditorView,
  anchor : Int32,
  focus : Int32,
) -> Unit {
  if !self.alive {
    return
  }
  self.state.set_selection(anchor, focus)
  self.after_state_mutation()
}

///|
pub fn TextEditorView::select_all(self : TextEditorView) -> Unit {
  if !self.alive {
    return
  }
  self.state.select_all()
  self.after_state_mutation()
}

///|
pub fn TextEditorView::select_word_at(
  self : TextEditorView,
  offset : Int32,
) -> TextRange {
  if !self.alive {
    return TextRange::empty(0)
  }
  let range = self.state.select_word_at(offset)
  self.after_state_mutation()
  range
}

///|
pub fn TextEditorView::select_line_at(
  self : TextEditorView,
  offset : Int32,
  include_newline~ : Bool = false,
) -> TextRange {
  if !self.alive {
    return TextRange::empty(0)
  }
  let range = self.state.select_line_at(offset, include_newline~)
  self.after_state_mutation()
  range
}

///|
pub fn TextEditorView::move_left(
  self : TextEditorView,
  extend_selection~ : Bool = false,
) -> Bool {
  if !self.alive {
    return false
  }
  let moved = self.state.move_left(extend_selection~)
  self.after_state_mutation()
  moved
}

///|
pub fn TextEditorView::move_right(
  self : TextEditorView,
  extend_selection~ : Bool = false,
) -> Bool {
  if !self.alive {
    return false
  }
  let moved = self.state.move_right(extend_selection~)
  self.after_state_mutation()
  moved
}

///|
pub fn TextEditorView::move_word_left(
  self : TextEditorView,
  extend_selection~ : Bool = false,
) -> Bool {
  if !self.alive {
    return false
  }
  let moved = self.state.move_word_left(extend_selection~)
  self.after_state_mutation()
  moved
}

///|
pub fn TextEditorView::move_word_right(
  self : TextEditorView,
  extend_selection~ : Bool = false,
) -> Bool {
  if !self.alive {
    return false
  }
  let moved = self.state.move_word_right(extend_selection~)
  self.after_state_mutation()
  moved
}

///|
pub fn TextEditorView::move_line_start(
  self : TextEditorView,
  extend_selection~ : Bool = false,
) -> Bool {
  if !self.alive {
    return false
  }
  let moved = self.state.move_line_start(extend_selection~)
  self.after_state_mutation()
  moved
}

///|
pub fn TextEditorView::move_line_end(
  self : TextEditorView,
  extend_selection~ : Bool = false,
) -> Bool {
  if !self.alive {
    return false
  }
  let moved = self.state.move_line_end(extend_selection~)
  self.after_state_mutation()
  moved
}

///|
pub fn TextEditorView::move_doc_start(
  self : TextEditorView,
  extend_selection~ : Bool = false,
) -> Bool {
  if !self.alive {
    return false
  }
  let moved = self.state.move_doc_start(extend_selection~)
  self.after_state_mutation()
  moved
}

///|
pub fn TextEditorView::move_doc_end(
  self : TextEditorView,
  extend_selection~ : Bool = false,
) -> Bool {
  if !self.alive {
    return false
  }
  let moved = self.state.move_doc_end(extend_selection~)
  self.after_state_mutation()
  moved
}

///|
/// Moves the caret up one visual line using `layout_text`'s committed
/// `ShapedTextId` and `preferred_x` when laid out, falling back to logical
/// line navigation otherwise.
pub fn TextEditorView::move_up(
  self : TextEditorView,
  extend_selection~ : Bool = false,
  query? : &@layout.TextLayoutQuery,
) -> Bool {
  if !self.alive {
    return false
  }
  let q = match query {
    Some(override_q) => override_q
    None => self.query
  }
  let layout_fresh = !self.layout.is_dirty(self.layout_text) &&
    self.rendered_display_text() == self.last_synced_text
  let moved = if layout_fresh {
    match self.layout.committed_frame(self.layout_text) {
      Some(frame) if !frame.shaped_text_id().is_none() =>
        self.state.move_up_with_layout(
          frame.shaped_text_id(),
          q,
          extend_selection~,
        )
      _ => self.state.move_up(extend_selection~)
    }
  } else {
    self.state.move_up(extend_selection~)
  }
  self.after_state_mutation()
  moved
}

///|
/// Moves the caret down one visual line using `layout_text`'s committed
/// `ShapedTextId` and `preferred_x` when laid out, falling back to logical
/// line navigation otherwise.
pub fn TextEditorView::move_down(
  self : TextEditorView,
  extend_selection~ : Bool = false,
  query? : &@layout.TextLayoutQuery,
) -> Bool {
  if !self.alive {
    return false
  }
  let q = match query {
    Some(override_q) => override_q
    None => self.query
  }
  let layout_fresh = !self.layout.is_dirty(self.layout_text) &&
    self.rendered_display_text() == self.last_synced_text
  let moved = if layout_fresh {
    match self.layout.committed_frame(self.layout_text) {
      Some(frame) if !frame.shaped_text_id().is_none() =>
        self.state.move_down_with_layout(
          frame.shaped_text_id(),
          q,
          extend_selection~,
        )
      _ => self.state.move_down(extend_selection~)
    }
  } else {
    self.state.move_down(extend_selection~)
  }
  self.after_state_mutation()
  moved
}

///|
fn TextEditorView::estimate_page_lines(
  self : TextEditorView,
  query : &@layout.TextLayoutQuery,
) -> Int32 {
  let root_h = match self.scene.rect(self.scene_root) {
    Some(r) if r.height() > 0.0 => r.height()
    _ => return 10
  }
  let (_, oy) = self.text_origin_in_root()
  let (inset_t, inset_b) = match self.layout.committed_frame(self.layout_box) {
    Some(box_frame) => {
      let pad = box_frame.padding()
      let brd = box_frame.border()
      (brd.top() + pad.top(), brd.bottom() + pad.bottom())
    }
    None => (oy, oy)
  }
  let inner_h = if root_h - inset_t - inset_b >= 1.0 {
    root_h - inset_t - inset_b
  } else {
    root_h
  }
  let line_h = if !self.layout.is_dirty(self.layout_text) {
    match
      self.layout.caret_rect(self.layout_text, self.state.caret_offset(), query) {
      Some(r) if r.height() > 0.0 => r.height()
      _ => fallback_line_height(self.style.text_style)
    }
  } else {
    fallback_line_height(self.style.text_style)
  }
  let steps = (inner_h / line_h).floor().to_int()
  if steps < 1 {
    1
  } else {
    steps
  }
}

///|
/// Moves the caret up by one viewport page (at least 1 line), preserving
/// preferred horizontal column/x and synchronizing internal scroll.
pub fn TextEditorView::move_page_up(
  self : TextEditorView,
  extend_selection~ : Bool = false,
  query? : &@layout.TextLayoutQuery,
) -> Bool {
  if !self.alive {
    return false
  }
  let q = match query {
    Some(override_q) => override_q
    None => self.query
  }
  let steps = self.estimate_page_lines(q)
  let layout_fresh = !self.layout.is_dirty(self.layout_text) &&
    self.rendered_display_text() == self.last_synced_text
  let shaped_opt : @layout.ShapedTextId? = if layout_fresh {
    match self.layout.committed_frame(self.layout_text) {
      Some(frame) if !frame.shaped_text_id().is_none() =>
        Some(frame.shaped_text_id())
      _ => None
    }
  } else {
    None
  }
  let mut moved_any = false
  for _i = 0; _i < steps; _i = _i + 1 {
    let step_moved = match shaped_opt {
      Some(sid) if self.rendered_display_text() == self.last_synced_text =>
        self.state.move_up_with_layout(sid, q, extend_selection~)
      _ => self.state.move_up(extend_selection~)
    }
    if step_moved {
      moved_any = true
    } else {
      break
    }
  }
  self.after_state_mutation()
  moved_any
}

///|
/// Moves the caret down by one viewport page (at least 1 line), preserving
/// preferred horizontal column/x and synchronizing internal scroll.
pub fn TextEditorView::move_page_down(
  self : TextEditorView,
  extend_selection~ : Bool = false,
  query? : &@layout.TextLayoutQuery,
) -> Bool {
  if !self.alive {
    return false
  }
  let q = match query {
    Some(override_q) => override_q
    None => self.query
  }
  let steps = self.estimate_page_lines(q)
  let layout_fresh = !self.layout.is_dirty(self.layout_text) &&
    self.rendered_display_text() == self.last_synced_text
  let shaped_opt : @layout.ShapedTextId? = if layout_fresh {
    match self.layout.committed_frame(self.layout_text) {
      Some(frame) if !frame.shaped_text_id().is_none() =>
        Some(frame.shaped_text_id())
      _ => None
    }
  } else {
    None
  }
  let mut moved_any = false
  for _i = 0; _i < steps; _i = _i + 1 {
    let step_moved = match shaped_opt {
      Some(sid) if self.rendered_display_text() == self.last_synced_text =>
        self.state.move_down_with_layout(sid, q, extend_selection~)
      _ => self.state.move_down(extend_selection~)
    }
    if step_moved {
      moved_any = true
    } else {
      break
    }
  }
  self.after_state_mutation()
  moved_any
}

///|
pub fn TextEditorView::undo(self : TextEditorView) -> Bool {
  if !self.alive || self.state.is_read_only() {
    return false
  }
  let changed = self.state.undo()
  self.after_state_mutation()
  changed
}

///|
pub fn TextEditorView::redo(self : TextEditorView) -> Bool {
  if !self.alive || self.state.is_read_only() {
    return false
  }
  let changed = self.state.redo()
  self.after_state_mutation()
  changed
}

///|
pub fn TextEditorView::copy(self : TextEditorView) -> String? {
  if !self.alive {
    return None
  }
  self.state.copy()
}

///|
pub fn TextEditorView::cut(self : TextEditorView) -> String? {
  if !self.alive || self.state.is_read_only() {
    return None
  }
  let res = self.state.cut()
  self.after_state_mutation()
  res
}

///|
pub fn TextEditorView::paste(self : TextEditorView, text : String) -> Bool {
  if !self.alive || self.state.is_read_only() {
    return false
  }
  let changed = self.state.paste(text)
  self.after_state_mutation()
  changed
}

///|
pub fn TextEditorView::set_marked_text(
  self : TextEditorView,
  marked : String,
  sub_sel_start : Int32,
  sub_sel_end : Int32,
  replacement_range? : TextRange,
) -> Unit {
  if !self.alive || self.state.is_read_only() {
    return
  }
  self.state.set_marked_text(
    marked,
    sub_sel_start,
    sub_sel_end,
    replacement_range?,
  )
  self.after_state_mutation()
}

///|
pub fn TextEditorView::update_composition(
  self : TextEditorView,
  marked : String,
  cursor_pos : Int32,
) -> Unit {
  if !self.alive || self.state.is_read_only() {
    return
  }
  self.state.update_composition(marked, cursor_pos)
  self.after_state_mutation()
}

///|
pub fn TextEditorView::commit_composition(
  self : TextEditorView,
  text? : String,
) -> Bool {
  if !self.alive || self.state.is_read_only() {
    return false
  }
  let committed = self.state.commit_composition(text?)
  self.after_state_mutation()
  committed
}

///|
pub fn TextEditorView::unmark_text(self : TextEditorView) -> Bool {
  if !self.alive || self.state.is_read_only() {
    return false
  }
  let committed = self.state.unmark_text()
  self.after_state_mutation()
  committed
}

///|
pub fn TextEditorView::cancel_composition(self : TextEditorView) -> Bool {
  if !self.alive || self.state.is_read_only() {
    return false
  }
  let cancelled = self.state.cancel_composition()
  self.after_state_mutation()
  cancelled
}

///|
pub fn TextEditorView::apply_external_text(
  self : TextEditorView,
  text : String,
  expected_version : Int64,
  record_undo~ : Bool = false,
) -> ExternalSyncResult {
  if !self.alive {
    return ExternalSyncResult::IgnoredStale
  }
  let res = self.state.apply_external_text(text, expected_version, record_undo~)
  if res == ExternalSyncResult::Applied {
    self.release_active_capture()
    self.after_state_mutation()
  }
  res
}
