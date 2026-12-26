///|
/// Visibility policy for a `ScrollView` scrollbar axis.
#derive(Eq, Hash, Debug)
pub(all) enum ScrollbarPolicy {
  Auto
  Always
  Never
}

///|
/// Scrollbar axis identifier.
#derive(Eq, Hash, Debug)
pub(all) enum ScrollAxis {
  Horizontal
  Vertical
}

///|
/// Pure computed geometry for one scrollbar axis.
#derive(Eq, Debug)
pub(all) struct ScrollbarMetrics {
  visible : Bool
  track_length : Double
  thumb_offset : Double
  thumb_length : Double
  max_scroll : Double
  max_thumb_offset : Double
}

///|
/// Pure deterministic scrollbar proportion and thumb placement calculator.
///
/// Guarantees:
/// - `max_scroll == max(0.0, content_len - viewport_len)`
/// - When `visible == true`, `0.0 <= thumb_length <= track_length` and
///   `0.0 <= thumb_offset <= max_thumb_offset` with
///   `thumb_offset + thumb_length <= track_length` (exact equality at
///   `scroll_offset >= max_scroll`).
/// - Never emits `NaN` or negative dimensions even on degenerate inputs.
pub fn compute_scrollbar_metrics(
  viewport_len~ : Double,
  content_len~ : Double,
  scroll_offset~ : Double,
  track_len~ : Double,
  min_thumb_len~ : Double = 24.0,
  policy~ : ScrollbarPolicy = Auto,
) -> ScrollbarMetrics {
  let vp = sanitize_non_negative(viewport_len)
  let content = sanitize_non_negative(content_len)
  let track = sanitize_non_negative(track_len)
  let min_thumb = sanitize_non_negative(min_thumb_len)
  let max_scroll = if content > vp { content - vp } else { 0.0 }
  let visible = match policy {
    Never => false
    Always => track > 0.0
    Auto => max_scroll > 0.0 && track > 0.0
  }
  if !visible || track <= 0.0 {
    return {
      visible: false,
      track_length: track,
      thumb_offset: 0.0,
      thumb_length: 0.0,
      max_scroll,
      max_thumb_offset: 0.0,
    }
  }
  if max_scroll <= 0.0 || content <= 0.0 {
    return {
      visible: true,
      track_length: track,
      thumb_offset: 0.0,
      thumb_length: track,
      max_scroll,
      max_thumb_offset: 0.0,
    }
  }
  let ratio = vp / content
  let raw_thumb = track * ratio
  let eff_min = if min_thumb > track { track } else { min_thumb }
  let thumb_length = clamp_double(raw_thumb, eff_min, track)
  let max_thumb_offset = if track > thumb_length {
    track - thumb_length
  } else {
    0.0
  }
  let clamped_scroll = clamp_double(scroll_offset, 0.0, max_scroll)
  let thumb_offset = if max_thumb_offset > 0.0 {
    clamped_scroll / max_scroll * max_thumb_offset
  } else {
    0.0
  }
  {
    visible: true,
    track_length: track,
    thumb_offset,
    thumb_length,
    max_scroll,
    max_thumb_offset,
  }
}

///|
/// Configuration for `ScrollView`. All numeric values are sanitized on
/// construction so no `NaN` or negative dimensions are stored.
#derive(Eq, Debug)
pub struct ScrollViewConfig {
  viewport_width : Double
  viewport_height : Double
  content_width : Double?
  content_height : Double?
  wheel_step_x : Double
  wheel_step_y : Double
  smooth_scroll : Bool
  smooth_factor : Double
  smooth_snap_epsilon : Double
  vertical_scrollbar : ScrollbarPolicy
  horizontal_scrollbar : ScrollbarPolicy
  scrollbar_thickness : Double
  min_thumb_length : Double
  scrollbar_z_index : Int32
  delegate_scroll_offset : Bool
  track_color : @locus.Color
  thumb_color : @locus.Color
}

///|
/// Constructs a sanitized `ScrollViewConfig`.
///
/// Set `delegate_scroll_offset=true` when wrapping a child container that owns
/// its own `SceneGraph::set_scroll_offset` viewport (such as `VirtualList`) so
/// scrolling is forwarded via `on_scroll` without double-subtracting the scroll
/// offset on `ScrollView::viewport_scene`.
pub fn ScrollViewConfig::new(
  viewport_width~ : Double,
  viewport_height~ : Double,
  content_width~ : Double? = None,
  content_height~ : Double? = None,
  wheel_step_x~ : Double = 1.0,
  wheel_step_y~ : Double = 1.0,
  smooth_scroll~ : Bool = false,
  smooth_factor~ : Double = 0.35,
  smooth_snap_epsilon~ : Double = 0.25,
  vertical_scrollbar~ : ScrollbarPolicy = Auto,
  horizontal_scrollbar~ : ScrollbarPolicy = Auto,
  scrollbar_thickness~ : Double = 10.0,
  min_thumb_length~ : Double = 24.0,
  scrollbar_z_index~ : Int32 = 10,
  delegate_scroll_offset~ : Bool = false,
  track_color~ : @locus.Color = @locus.Color::from_rgba(0.15, 0.16, 0.18, 0.18),
  thumb_color~ : @locus.Color = @locus.Color::from_rgba(0.35, 0.38, 0.42, 0.72),
) -> ScrollViewConfig {
  let vw = sanitize_non_negative(viewport_width)
  let vh = sanitize_non_negative(viewport_height)
  let cw = match content_width {
    Some(w) => Some(sanitize_non_negative(w))
    None => None
  }
  let ch = match content_height {
    Some(h) => Some(sanitize_non_negative(h))
    None => None
  }
  let wx = sanitize_positive(wheel_step_x, 1.0)
  let wy = sanitize_positive(wheel_step_y, 1.0)
  let sf = clamp_double(
    if is_finite_double(smooth_factor) && smooth_factor > 0.0 {
      smooth_factor
    } else {
      0.35
    },
    0.01,
    1.0,
  )
  let eps = sanitize_positive(smooth_snap_epsilon, 0.25)
  let thick = sanitize_non_negative(scrollbar_thickness)
  let min_t = sanitize_non_negative(min_thumb_length)
  {
    viewport_width: vw,
    viewport_height: vh,
    content_width: cw,
    content_height: ch,
    wheel_step_x: wx,
    wheel_step_y: wy,
    smooth_scroll,
    smooth_factor: sf,
    smooth_snap_epsilon: eps,
    vertical_scrollbar,
    horizontal_scrollbar,
    scrollbar_thickness: thick,
    min_thumb_length: min_t,
    scrollbar_z_index,
    delegate_scroll_offset,
    track_color,
    thumb_color,
  }
}

///|
/// Runtime theme colors for `ScrollView`.
#derive(Eq, Debug)
pub(all) struct ScrollViewThemeColors {
  track_color : @locus.Color
  thumb_color : @locus.Color
}

///|
pub fn ScrollViewThemeColors::new(
  track_color~ : @locus.Color = @locus.Color::from_rgba(0.15, 0.16, 0.18, 0.18),
  thumb_color~ : @locus.Color = @locus.Color::from_rgba(0.35, 0.38, 0.42, 0.72),
) -> ScrollViewThemeColors {
  { track_color, thumb_color }
}

///|
pub fn ScrollViewThemeColors::from_config(
  config : ScrollViewConfig,
) -> ScrollViewThemeColors {
  { track_color: config.track_color, thumb_color: config.thumb_color }
}

///|
/// Diagnostic activity counters for `ScrollView`.
#derive(Eq, Debug)
pub(all) struct ScrollViewStats {
  scroll_changes : Int32
  wheel_events : Int32
  smooth_steps : Int32
  track_pages : Int32
  thumb_drag_moves : Int32
  sync_hover_calls : Int32
  last_sync_hover_events : Int32
}

///|
/// High-density scrollable container with:
/// - Single `SceneGraph::set_scroll_offset` (`W_children`) application (never
///   double-subtracting scroll offset from content children);
/// - Immediate and deterministic smooth-interpolated wheel scrolling;
/// - Proportional horizontal/vertical scrollbar tracks and thumbs, track click
///   paging, and cross-boundary/negative-coordinate thumb drag pointer capture
///   with immediate capture cleanup on `Cancel` or `OwnerScope::dispose`;
/// - Automatic `PointerRouter::sync_hover(scene)` and hover cursor resolution
///   on every scroll offset change without calling `scene.flush_frame()`.
pub struct ScrollView {
  priv rt : @delta.Runtime
  priv layout : @layout.LayoutEngine
  priv scene : @locus.SceneGraph
  priv router : @locus.PointerRouter
  priv scope : @delta.OwnerScope
  priv mut config : ScrollViewConfig
  priv root_layout : @layout.LayoutNodeId
  priv root_scene : @locus.SceneNodeId
  priv viewport_layout : @layout.LayoutNodeId
  priv viewport_scene : @locus.SceneNodeId
  priv content_layout : @layout.LayoutNodeId
  priv content_scene : @locus.SceneNodeId
  priv v_track_scene : @locus.SceneNodeId
  priv v_thumb_scene : @locus.SceneNodeId
  priv h_track_scene : @locus.SceneNodeId
  priv h_thumb_scene : @locus.SceneNodeId
  priv scroll_x_atom : @delta.Atom[Double]
  priv scroll_y_atom : @delta.Atom[Double]
  priv cursor_atom : @delta.Atom[@wire.CursorKind]
  priv mut content_width : Double
  priv mut content_height : Double
  priv mut scroll_x : Double
  priv mut scroll_y : Double
  priv mut target_scroll_x : Double
  priv mut target_scroll_y : Double
  priv mut v_metrics : ScrollbarMetrics
  priv mut h_metrics : ScrollbarMetrics
  priv mut active_drag_pointer : Int32?
  priv mut active_drag_axis : ScrollAxis?
  priv mut drag_start_axis_pos : Double
  priv mut drag_start_scroll : Double
  priv mut current_cursor : @wire.CursorKind
  priv mut pending_cancel_leave_reset : Bool
  priv cursors : CursorRegistry?
  priv cursor_pointer_id : Int32
  priv on_scroll : @delta.ScopedCell[(Double, Double) -> Unit]
  priv on_cursor_change : @delta.ScopedCallback[@wire.CursorKind, Unit]
  priv mut scroll_changes : Int32
  priv mut wheel_events : Int32
  priv mut smooth_steps : Int32
  priv mut track_pages : Int32
  priv mut thumb_drag_moves : Int32
  priv mut sync_hover_calls : Int32
  priv mut last_sync_hover_events : Int32
  priv mut theme_effect : @delta.EffectHandle?
  priv mut viewport_size_effect : @delta.EffectHandle?
  priv mut disposed : Bool
}

///|
fn make_scroll_root_style(w : Double, h : Double) -> @layout.BoxStyle {
  @layout.flex_column()
  .with_align_items(@layout.AlignItems::FlexStart)
  .with_size(@layout.px(w), @layout.px(h))
  .with_flex_shrink(0.0)
}

///|
fn make_scroll_viewport_style(w : Double, h : Double) -> @layout.BoxStyle {
  @layout.flex_column()
  .with_align_items(@layout.AlignItems::FlexStart)
  .with_size(@layout.px(w), @layout.px(h))
  .with_overflow_x(@layout.Overflow::Scroll)
  .with_overflow_y(@layout.Overflow::Scroll)
  .with_flex_shrink(0.0)
}

///|
fn make_scroll_content_style(
  explicit_w : Double?,
  explicit_h : Double?,
  viewport_w : Double,
  delegate : Bool,
) -> @layout.BoxStyle {
  if delegate {
    return @layout.flex_column()
      .with_align_items(@layout.AlignItems::FlexStart)
      .with_width(@layout.px(viewport_w))
      .with_flex_shrink(0.0)
  }
  let w_dim = match explicit_w {
    Some(w) => @layout.px(w)
    None => @layout.px(viewport_w)
  }
  let h_dim = match explicit_h {
    Some(h) => @layout.px(h)
    None => @layout.auto_dim()
  }
  @layout.flex_column()
  .with_align_items(@layout.AlignItems::FlexStart)
  .with_size(w_dim, h_dim)
  .with_flex_shrink(0.0)
}

///|
fn make_scroll_viewport_visual(w : Double, h : Double) -> @locus.NodeVisual {
  @locus.NodeVisual::from_box(@locus.BoxVisual::new(fill=@locus.Paint::none())).with_clip(
    @locus.ClipShape::rect(@locus.Rect::new(0.0, 0.0, w, h)),
  )
}

///|
fn ScrollView::pointer_local_pos(
  self : ScrollView,
  world_pos : @locus.Vec2,
) -> @locus.Vec2 {
  match self.scene.world_to_local_point(self.root_scene, world_pos) {
    Some(p) => p
    None => world_pos
  }
}

///|
fn ScrollView::compute_both_metrics(
  self : ScrollView,
) -> (ScrollbarMetrics, ScrollbarMetrics) {
  let vw = self.config.viewport_width
  let vh = self.config.viewport_height
  let thick = self.config.scrollbar_thickness
  let max_sx = self.max_scroll_x()
  let max_sy = self.max_scroll_y()
  let v_needed = match self.config.vertical_scrollbar {
    Never => false
    Always => vh > 0.0 && thick > 0.0
    Auto => max_sy > 0.0 && vh > 0.0 && thick > 0.0
  }
  let h_needed = match self.config.horizontal_scrollbar {
    Never => false
    Always => vw > 0.0 && thick > 0.0
    Auto => max_sx > 0.0 && vw > 0.0 && thick > 0.0
  }
  let v_track_len = if h_needed {
    if vh > thick {
      vh - thick
    } else {
      0.0
    }
  } else {
    vh
  }
  let h_track_len = if v_needed {
    if vw > thick {
      vw - thick
    } else {
      0.0
    }
  } else {
    vw
  }
  let vm = compute_scrollbar_metrics(
    viewport_len=vh,
    content_len=self.content_height,
    scroll_offset=self.scroll_y,
    track_len=v_track_len,
    min_thumb_len=self.config.min_thumb_length,
    policy=self.config.vertical_scrollbar,
  )
  let hm = compute_scrollbar_metrics(
    viewport_len=vw,
    content_len=self.content_width,
    scroll_offset=self.scroll_x,
    track_len=h_track_len,
    min_thumb_len=self.config.min_thumb_length,
    policy=self.config.horizontal_scrollbar,
  )
  (vm, hm)
}

///|
fn ScrollView::thumb_scene_for_axis(
  self : ScrollView,
  axis : ScrollAxis,
) -> @locus.SceneNodeId {
  match axis {
    Vertical => self.v_thumb_scene
    Horizontal => self.h_thumb_scene
  }
}

///|
/// Verifies thumb drag capture against `PointerRouter::captured_node` as the
/// single source of truth, clearing stale local drag metadata if capture was
/// released externally, taken over by another widget, or the scrollbar hid.
fn ScrollView::verified_drag(self : ScrollView) -> (Int32, ScrollAxis)? {
  if self.disposed {
    self.active_drag_pointer = None
    self.active_drag_axis = None
    return None
  }
  match (self.active_drag_pointer, self.active_drag_axis) {
    (Some(pid), Some(axis)) => {
      let thumb = self.thumb_scene_for_axis(axis)
      let axis_visible = match axis {
        Vertical => self.v_metrics.visible
        Horizontal => self.h_metrics.visible
      }
      if axis_visible &&
        owns_pointer_capture(self.router, self.scene, pid, thumb) {
        Some((pid, axis))
      } else {
        self.active_drag_pointer = None
        self.active_drag_axis = None
        None
      }
    }
    _ => {
      self.active_drag_pointer = None
      self.active_drag_axis = None
      None
    }
  }
}

///|
/// Releases any tracked thumb drag capture ONLY when `PointerRouter::captured_node`
/// still belongs to this `ScrollView`'s active thumb scene node.
fn ScrollView::release_drag_capture(self : ScrollView) -> Bool {
  match (self.active_drag_pointer, self.active_drag_axis) {
    (Some(pid), Some(axis)) => {
      let thumb = self.thumb_scene_for_axis(axis)
      self.active_drag_pointer = None
      self.active_drag_axis = None
      release_owned_pointer_capture(self.router, pid, thumb)
    }
    _ => {
      self.active_drag_pointer = None
      self.active_drag_axis = None
      false
    }
  }
}

///|
/// Releases thumb drag capture for a specific `axis` ONLY if that axis is the
/// active drag and `PointerRouter::captured_node` still belongs to that thumb.
fn ScrollView::release_axis_capture_if_owned(
  self : ScrollView,
  axis : ScrollAxis,
) -> Bool {
  match (self.active_drag_pointer, self.active_drag_axis) {
    (Some(pid), Some(cur_axis)) if cur_axis == axis => {
      let thumb = self.thumb_scene_for_axis(axis)
      self.active_drag_pointer = None
      self.active_drag_axis = None
      release_owned_pointer_capture(self.router, pid, thumb)
    }
    _ => false
  }
}

///|
fn ScrollView::update_scrollbars(self : ScrollView) -> Unit {
  if self.disposed {
    return
  }
  let (vm, hm) = self.compute_both_metrics()
  self.v_metrics = vm
  self.h_metrics = hm
  let vw = self.config.viewport_width
  let vh = self.config.viewport_height
  let thick = self.config.scrollbar_thickness
  let vx = if vw > thick { vw - thick } else { 0.0 }
  let hy = if vh > thick { vh - thick } else { 0.0 }

  let mut released_hidden_capture = false

  ignore(self.scene.set_visible(self.v_track_scene, vm.visible))
  ignore(self.scene.set_visible(self.v_thumb_scene, vm.visible))
  if vm.visible {
    ignore(
      self.scene.set_rect(
        self.v_track_scene,
        @locus.Rect::new(vx, 0.0, thick, vm.track_length),
      ),
    )
    ignore(
      self.scene.set_rect(
        self.v_thumb_scene,
        @locus.Rect::new(0.0, vm.thumb_offset, thick, vm.thumb_length),
      ),
    )
  } else if self.release_axis_capture_if_owned(Vertical) {
    released_hidden_capture = true
  }

  ignore(self.scene.set_visible(self.h_track_scene, hm.visible))
  ignore(self.scene.set_visible(self.h_thumb_scene, hm.visible))
  if hm.visible {
    ignore(
      self.scene.set_rect(
        self.h_track_scene,
        @locus.Rect::new(0.0, hy, hm.track_length, thick),
      ),
    )
    ignore(
      self.scene.set_rect(
        self.h_thumb_scene,
        @locus.Rect::new(hm.thumb_offset, 0.0, hm.thumb_length, thick),
      ),
    )
  } else if self.release_axis_capture_if_owned(Horizontal) {
    released_hidden_capture = true
  }

  // If hiding a scrollbar released an owned thumb capture, immediately re-sync
  // hover & cursor without flushing pending scene damage.
  if released_hidden_capture && !self.disposed {
    let hover_res = self.router.sync_hover(self.scene)
    self.sync_hover_calls = self.sync_hover_calls + 1
    self.last_sync_hover_events = hover_res.events().length()
    self.refresh_cursor()
  }
}

///|
fn ScrollView::set_resolved_cursor(
  self : ScrollView,
  next : @wire.CursorKind,
) -> Unit {
  if self.disposed {
    return
  }
  if next != self.current_cursor {
    self.current_cursor = next
    self.cursor_atom.set(next)
    ignore(self.on_cursor_change.call(next))
  }
}

///|
fn ScrollView::refresh_cursor(self : ScrollView) -> Unit {
  if self.disposed {
    return
  }
  match self.cursors {
    Some(reg) => {
      let next = reg.resolve_cursor(
        self.router,
        self.scene,
        pointer_id=self.cursor_pointer_id,
      )
      self.set_resolved_cursor(next)
    }
    None => ()
  }
}

///|
/// Resolves and applies the post-release cursor at `world_pos` (used during
/// thumb `Up` right after releasing capture, before `PointerRouter::dispatch`
/// reconciles hover at `world_pos`).
fn ScrollView::refresh_cursor_at_world_pos(
  self : ScrollView,
  world_pos : @locus.Vec2,
) -> Unit {
  if self.disposed {
    return
  }
  match self.cursors {
    Some(reg) => {
      let next = match self.router.captured_node(self.cursor_pointer_id) {
        Some(cap) if self.scene.contains(cap) =>
          reg.resolve_cursor(
            self.router,
            self.scene,
            pointer_id=self.cursor_pointer_id,
          )
        _ =>
          match @locus.hit_test(self.scene, world_pos) {
            Some(hit) =>
              reg.resolve_cursor_for_path(self.scene, hit.node_path())
            None => @wire.CursorKind::Arrow
          }
      }
      self.set_resolved_cursor(next)
    }
    None => ()
  }
}

///|
fn ScrollView::mark_cancel_leave_if_hovered(self : ScrollView) -> Unit {
  let hover = self.router.hover_path(self.cursor_pointer_id)
  for i = 0; i < hover.length(); i = i + 1 {
    if hover[i] == self.root_scene {
      self.pending_cancel_leave_reset = true
      return
    }
  }
}

///|
/// Resolves and applies the cursor when `self.root_scene` receives `Leave`.
///
/// Upstream `PointerRouter::reconcile_hover` dispatches `Leave` on `root_scene`
/// right before popping `root_scene` and installing `new_path`. Explicitly
/// distinguishes `hit=None` hover teardowns from normal moves onto outside nodes:
/// - `pending_cancel_leave_reset` (from `Cancel` on thumb/root): consumes the
///   flag and resets to `@wire.CursorKind::Arrow` without emitting external cursors;
/// - `router.last_world_pos(cursor_pointer_id) is None` (`pointer_leave_viewport`):
///   resets to `@wire.CursorKind::Arrow` even if `root_scene` is hidden/moved over
///   a custom-cursor parent or sibling;
/// - Otherwise checks `hit_test(scene, world_pos)`: if outside `self.root_scene`,
///   adopts the external target's cursor; if inside `self.root_scene` or empty,
///   falls back to `@wire.CursorKind::Arrow`.
fn ScrollView::refresh_cursor_on_leave_root(
  self : ScrollView,
  world_pos : @locus.Vec2,
) -> Unit {
  if self.disposed {
    return
  }
  if self.pending_cancel_leave_reset {
    self.pending_cancel_leave_reset = false
    self.set_resolved_cursor(@wire.CursorKind::Arrow)
    return
  }
  match self.cursors {
    Some(reg) => {
      let next = match self.router.captured_node(self.cursor_pointer_id) {
        Some(cap) if self.scene.contains(cap) =>
          reg.resolve_cursor(
            self.router,
            self.scene,
            pointer_id=self.cursor_pointer_id,
          )
        _ =>
          match self.router.last_world_pos(self.cursor_pointer_id) {
            None => @wire.CursorKind::Arrow
            Some(_) =>
              match @locus.hit_test(self.scene, world_pos) {
                None => @wire.CursorKind::Arrow
                Some(hit) => {
                  let path = hit.node_path()
                  let mut inside_root = false
                  for i = 0; i < path.length(); i = i + 1 {
                    if path[i] == self.root_scene {
                      inside_root = true
                      break
                    }
                  }
                  if inside_root {
                    @wire.CursorKind::Arrow
                  } else {
                    reg.resolve_cursor_for_path(self.scene, path)
                  }
                }
              }
          }
      }
      self.set_resolved_cursor(next)
    }
    None => ()
  }
}

///|
/// Single authoritative scroll offset commit path.
///
/// Updates `(scroll_x, scroll_y)`, writes `SceneGraph::set_scroll_offset` on
/// `viewport_scene` (unless delegated to a child such as `VirtualList`),
/// refreshes scrollbar thumbs, invokes `on_scroll`, and immediately runs
/// `PointerRouter::sync_hover(self.scene)` + cursor resolution WITHOUT calling
/// `scene.flush_frame()` (preserving pending damage for the host's single
/// per-frame `render_frame`).
fn ScrollView::commit_scroll(
  self : ScrollView,
  raw_x : Double,
  raw_y : Double,
  sync_target : Bool,
) -> Bool {
  if self.disposed {
    return false
  }
  let next_x = clamp_double(raw_x, 0.0, self.max_scroll_x())
  let next_y = clamp_double(raw_y, 0.0, self.max_scroll_y())
  if sync_target {
    self.target_scroll_x = next_x
    self.target_scroll_y = next_y
  }
  if next_x == self.scroll_x && next_y == self.scroll_y {
    return false
  }
  self.scroll_x = next_x
  self.scroll_y = next_y
  self.scroll_changes = self.scroll_changes + 1
  self.rt.batch(() => {
    self.scroll_x_atom.set(next_x)
    self.scroll_y_atom.set(next_y)
  })
  if !self.config.delegate_scroll_offset {
    ignore(
      self.scene.set_scroll_offset(
        self.viewport_scene,
        @locus.Vec2::new(next_x, next_y),
      ),
    )
  }
  self.update_scrollbars()
  match self.on_scroll.get() {
    Some(cb) => cb(next_x, next_y)
    None => ()
  }
  if self.disposed {
    return true
  }
  let hover_res = self.router.sync_hover(self.scene)
  self.sync_hover_calls = self.sync_hover_calls + 1
  self.last_sync_hover_events = hover_res.events().length()
  self.refresh_cursor()
  true
}

///|
/// Creates and mounts a `ScrollView` inside a child `@delta.OwnerScope` of
/// `owner`. Rejects disposed or currently disposing `owner` scopes with
/// `Err(WidgetError::ParentScopeDisposed)` without leaking any nodes,
/// listeners, or atoms.
pub fn ScrollView::try_new(
  rt : @delta.Runtime,
  layout : @layout.LayoutEngine,
  scene : @locus.SceneGraph,
  router : @locus.PointerRouter,
  owner~ : @delta.OwnerScope,
  config~ : ScrollViewConfig,
  parent_layout? : @layout.LayoutNodeId,
  parent_scene? : @locus.SceneNodeId,
  cursors? : CursorRegistry,
  cursor_pointer_id~ : Int32 = 0,
  on_scroll~ : ((Double, Double) -> Unit)? = None,
  on_cursor_change~ : ((@wire.CursorKind) -> Unit)? = None,
) -> Result[ScrollView, WidgetError] {
  let scope = match rt.try_create_child_scope(owner~) {
    Some(s) => s
    None => return Err(ParentScopeDisposed)
  }
  let init_cw = match config.content_width {
    Some(w) => w
    None => config.viewport_width
  }
  let init_ch = match config.content_height {
    Some(h) => h
    None => config.viewport_height
  }

  let root_scene = scene.create_node(
    visual=@locus.NodeVisual::from_box(
      @locus.BoxVisual::new(fill=@locus.Paint::none()),
    ),
    rect=@locus.Rect::new(
      0.0,
      0.0,
      config.viewport_width,
      config.viewport_height,
    ),
    scope~,
  )
  let viewport_scene = scene.create_node(
    visual=make_scroll_viewport_visual(
      config.viewport_width,
      config.viewport_height,
    ),
    rect=@locus.Rect::new(
      0.0,
      0.0,
      config.viewport_width,
      config.viewport_height,
    ),
    scope~,
  )
  let content_scene = scene.create_node(
    visual=@locus.NodeVisual::from_box(
      @locus.BoxVisual::new(fill=@locus.Paint::none()),
    ),
    rect=@locus.Rect::new(0.0, 0.0, init_cw, init_ch),
    scope~,
  )
  let v_track_scene = scene.create_node(
    visual=@locus.NodeVisual::from_box(
      @locus.BoxVisual::solid(config.track_color),
    ),
    rect=@locus.Rect::empty(),
    visible=false,
    z_index=config.scrollbar_z_index,
    scope~,
  )
  let v_thumb_scene = scene.create_node(
    visual=@locus.NodeVisual::from_box(
      @locus.BoxVisual::solid(config.thumb_color),
    ),
    rect=@locus.Rect::empty(),
    visible=false,
    z_index=config.scrollbar_z_index + 1,
    scope~,
  )
  let h_track_scene = scene.create_node(
    visual=@locus.NodeVisual::from_box(
      @locus.BoxVisual::solid(config.track_color),
    ),
    rect=@locus.Rect::empty(),
    visible=false,
    z_index=config.scrollbar_z_index,
    scope~,
  )
  let h_thumb_scene = scene.create_node(
    visual=@locus.NodeVisual::from_box(
      @locus.BoxVisual::solid(config.thumb_color),
    ),
    rect=@locus.Rect::empty(),
    visible=false,
    z_index=config.scrollbar_z_index + 1,
    scope~,
  )

  let target_parent_scene = match parent_scene {
    Some(ps) => ps
    None => scene.root()
  }
  ignore(scene.append_child(target_parent_scene, root_scene))
  ignore(scene.append_child(root_scene, viewport_scene))
  ignore(scene.append_child(viewport_scene, content_scene))
  ignore(scene.append_child(root_scene, v_track_scene))
  ignore(scene.append_child(v_track_scene, v_thumb_scene))
  ignore(scene.append_child(root_scene, h_track_scene))
  ignore(scene.append_child(h_track_scene, h_thumb_scene))

  let root_layout = layout.create_node(
    style=make_scroll_root_style(config.viewport_width, config.viewport_height),
    user_tag=root_scene.to_u64(),
    owner=scope,
  )
  let viewport_layout = layout.create_node(
    style=make_scroll_viewport_style(
      config.viewport_width,
      config.viewport_height,
    ),
    user_tag=viewport_scene.to_u64(),
    owner=scope,
  )
  let content_layout = layout.create_node(
    style=make_scroll_content_style(
      config.content_width,
      config.content_height,
      config.viewport_width,
      config.delegate_scroll_offset,
    ),
    user_tag=content_scene.to_u64(),
    owner=scope,
  )
  ignore(layout.append_child(root_layout, viewport_layout))
  ignore(layout.append_child(viewport_layout, content_layout))
  match parent_layout {
    Some(pl) => ignore(layout.append_child(pl, root_layout))
    None => ()
  }

  let (scroll_x_atom, scroll_y_atom, cursor_atom) = scope.with_scope(() => {
    (
      @delta.Atom::new(rt, 0.0),
      @delta.Atom::new(rt, 0.0),
      @delta.Atom::new(rt, @wire.CursorKind::Arrow),
    )
  })

  let empty_metrics : ScrollbarMetrics = {
    visible: false,
    track_length: 0.0,
    thumb_offset: 0.0,
    thumb_length: 0.0,
    max_scroll: 0.0,
    max_thumb_offset: 0.0,
  }

  let on_scroll_slot = match on_scroll {
    Some(cb) => @delta.ScopedCell::new(rt, cb, owner=scope)
    None => @delta.ScopedCell::empty(rt, owner=scope)
  }
  let on_cursor_change_slot = match on_cursor_change {
    Some(cb) => @delta.ScopedCallback::new(rt, cb, owner=scope)
    None => @delta.ScopedCallback::empty(rt, owner=scope)
  }

  let sv : ScrollView = {
    rt,
    layout,
    scene,
    router,
    scope,
    config,
    root_layout,
    root_scene,
    viewport_layout,
    viewport_scene,
    content_layout,
    content_scene,
    v_track_scene,
    v_thumb_scene,
    h_track_scene,
    h_thumb_scene,
    scroll_x_atom,
    scroll_y_atom,
    cursor_atom,
    content_width: init_cw,
    content_height: init_ch,
    scroll_x: 0.0,
    scroll_y: 0.0,
    target_scroll_x: 0.0,
    target_scroll_y: 0.0,
    v_metrics: empty_metrics,
    h_metrics: empty_metrics,
    active_drag_pointer: None,
    active_drag_axis: None,
    drag_start_axis_pos: 0.0,
    drag_start_scroll: 0.0,
    current_cursor: @wire.CursorKind::Arrow,
    pending_cancel_leave_reset: false,
    cursors,
    cursor_pointer_id,
    on_scroll: on_scroll_slot,
    on_cursor_change: on_cursor_change_slot,
    scroll_changes: 0,
    wheel_events: 0,
    smooth_steps: 0,
    track_pages: 0,
    thumb_drag_moves: 0,
    sync_hover_calls: 0,
    last_sync_hover_events: 0,
    theme_effect: None,
    viewport_size_effect: None,
    disposed: false,
  }

  sv.update_scrollbars()

  // Keep cursor synchronized on enter, hover move, leave, and cancel of the ScrollView.
  ignore(
    router.on(
      root_scene,
      Enter,
      ctx => {
        if !sv.disposed && ctx.event().pointer_id() == sv.cursor_pointer_id {
          sv.pending_cancel_leave_reset = false
          sv.refresh_cursor()
        }
      },
      scope~,
    ),
  )
  ignore(
    router.on(
      root_scene,
      Move,
      ctx => {
        if !sv.disposed {
          if ctx.event().pointer_id() == sv.cursor_pointer_id {
            sv.pending_cancel_leave_reset = false
          }
          sv.refresh_cursor()
        }
      },
      scope~,
    ),
  )
  ignore(
    router.on(
      root_scene,
      Leave,
      ctx => {
        if !sv.disposed && ctx.event().pointer_id() == sv.cursor_pointer_id {
          sv.refresh_cursor_on_leave_root(ctx.event().world_pos())
        }
      },
      scope~,
    ),
  )
  ignore(
    router.on(
      root_scene,
      Cancel,
      ctx => {
        if !sv.disposed && ctx.event().pointer_id() == sv.cursor_pointer_id {
          sv.mark_cancel_leave_if_hovered()
          sv.set_resolved_cursor(@wire.CursorKind::Arrow)
        }
      },
      scope~,
    ),
  )

  // Wheel scrolling on root_scene (bubbles from content rows or viewport).
  ignore(
    router.on(
      root_scene,
      Wheel,
      ctx => {
        if sv.disposed {
          return
        }
        let ev = ctx.event()
        let raw_dx = ev.delta_x()
        let raw_dy = ev.delta_y()
        let dx = if is_finite_double(raw_dx) {
          raw_dx * sv.config.wheel_step_x
        } else {
          0.0
        }
        let dy = if is_finite_double(raw_dy) {
          raw_dy * sv.config.wheel_step_y
        } else {
          0.0
        }
        if dx == 0.0 && dy == 0.0 {
          return
        }
        sv.wheel_events = sv.wheel_events + 1
        if sv.config.smooth_scroll {
          let next_tx = clamp_double(
            sv.target_scroll_x + dx,
            0.0,
            sv.max_scroll_x(),
          )
          let next_ty = clamp_double(
            sv.target_scroll_y + dy,
            0.0,
            sv.max_scroll_y(),
          )
          if next_tx != sv.target_scroll_x || next_ty != sv.target_scroll_y {
            sv.target_scroll_x = next_tx
            sv.target_scroll_y = next_ty
            ctx.stop_propagation()
          }
        } else {
          let moved = sv.commit_scroll(sv.scroll_x + dx, sv.scroll_y + dy, true)
          if moved {
            ctx.stop_propagation()
          }
        }
      },
      scope~,
    ),
  )

  // Vertical scrollbar thumb pointer capture drag.
  ignore(
    router.on(
      v_thumb_scene,
      Down,
      ctx => {
        if sv.disposed || !sv.v_metrics.visible {
          return
        }
        let ev = ctx.event()
        if ev.button() != @locus.MouseButton::Left {
          return
        }
        ctx.stop_propagation()
        let pid = ev.pointer_id()
        match (sv.active_drag_pointer, sv.active_drag_axis) {
          (Some(old_pid), Some(old_axis)) if old_pid != pid ||
            old_axis != Vertical => ignore(sv.release_drag_capture())
          _ => ()
        }
        let local_pos = sv.pointer_local_pos(ev.world_pos())
        if !is_finite_double(local_pos.y()) {
          return
        }
        // Cancel any residual smooth scroll target when user grabs the thumb.
        sv.target_scroll_x = sv.scroll_x
        sv.target_scroll_y = sv.scroll_y
        sv.drag_start_axis_pos = local_pos.y()
        sv.drag_start_scroll = sv.scroll_y
        if sv.router.set_pointer_capture(pid, sv.v_thumb_scene) {
          sv.active_drag_pointer = Some(pid)
          sv.active_drag_axis = Some(Vertical)
          if pid == sv.cursor_pointer_id {
            sv.refresh_cursor()
          }
        }
      },
      scope~,
    ),
  )

  ignore(
    router.on(
      v_thumb_scene,
      Move,
      ctx => {
        if sv.disposed {
          return
        }
        let ev = ctx.event()
        if !ev.is_captured() {
          if sv.active_drag_pointer == Some(ev.pointer_id()) &&
            sv.active_drag_axis == Some(Vertical) {
            sv.active_drag_pointer = None
            sv.active_drag_axis = None
          }
          return
        }
        match sv.verified_drag() {
          Some((pid, Vertical)) if pid == ev.pointer_id() => {
            let local_pos = sv.pointer_local_pos(ev.world_pos())
            if !is_finite_double(local_pos.y()) {
              return
            }
            let delta_px = local_pos.y() - sv.drag_start_axis_pos
            if !is_finite_double(delta_px) {
              return
            }
            sv.thumb_drag_moves = sv.thumb_drag_moves + 1
            let m = sv.v_metrics
            if m.max_thumb_offset > 0.0 && m.max_scroll > 0.0 {
              let delta_scroll = delta_px / m.max_thumb_offset * m.max_scroll
              ignore(
                sv.commit_scroll(
                  sv.scroll_x,
                  sv.drag_start_scroll + delta_scroll,
                  true,
                ),
              )
            }
            ctx.stop_propagation()
          }
          _ => ()
        }
      },
      scope~,
    ),
  )

  ignore(
    router.on(
      v_thumb_scene,
      Up,
      ctx => {
        let ev = ctx.event()
        if sv.active_drag_pointer == Some(ev.pointer_id()) &&
          sv.active_drag_axis == Some(Vertical) {
          let released = sv.release_drag_capture()
          if released || ev.is_captured() {
            ctx.stop_propagation()
            if ev.pointer_id() == sv.cursor_pointer_id {
              sv.refresh_cursor_at_world_pos(ev.world_pos())
            }
          }
        }
      },
      scope~,
    ),
  )

  ignore(
    router.on(
      v_thumb_scene,
      Cancel,
      ctx => {
        let ev = ctx.event()
        if sv.active_drag_pointer == Some(ev.pointer_id()) &&
          sv.active_drag_axis == Some(Vertical) {
          let released = sv.release_drag_capture()
          if (released || ev.is_captured()) &&
            ev.pointer_id() == sv.cursor_pointer_id {
            sv.mark_cancel_leave_if_hovered()
            sv.set_resolved_cursor(@wire.CursorKind::Arrow)
          }
        }
      },
      scope~,
    ),
  )

  // Horizontal scrollbar thumb pointer capture drag.
  ignore(
    router.on(
      h_thumb_scene,
      Down,
      ctx => {
        if sv.disposed || !sv.h_metrics.visible {
          return
        }
        let ev = ctx.event()
        if ev.button() != @locus.MouseButton::Left {
          return
        }
        ctx.stop_propagation()
        let pid = ev.pointer_id()
        match (sv.active_drag_pointer, sv.active_drag_axis) {
          (Some(old_pid), Some(old_axis)) if old_pid != pid ||
            old_axis != Horizontal => ignore(sv.release_drag_capture())
          _ => ()
        }
        let local_pos = sv.pointer_local_pos(ev.world_pos())
        if !is_finite_double(local_pos.x()) {
          return
        }
        sv.target_scroll_x = sv.scroll_x
        sv.target_scroll_y = sv.scroll_y
        sv.drag_start_axis_pos = local_pos.x()
        sv.drag_start_scroll = sv.scroll_x
        if sv.router.set_pointer_capture(pid, sv.h_thumb_scene) {
          sv.active_drag_pointer = Some(pid)
          sv.active_drag_axis = Some(Horizontal)
          if pid == sv.cursor_pointer_id {
            sv.refresh_cursor()
          }
        }
      },
      scope~,
    ),
  )

  ignore(
    router.on(
      h_thumb_scene,
      Move,
      ctx => {
        if sv.disposed {
          return
        }
        let ev = ctx.event()
        if !ev.is_captured() {
          if sv.active_drag_pointer == Some(ev.pointer_id()) &&
            sv.active_drag_axis == Some(Horizontal) {
            sv.active_drag_pointer = None
            sv.active_drag_axis = None
          }
          return
        }
        match sv.verified_drag() {
          Some((pid, Horizontal)) if pid == ev.pointer_id() => {
            let local_pos = sv.pointer_local_pos(ev.world_pos())
            if !is_finite_double(local_pos.x()) {
              return
            }
            let delta_px = local_pos.x() - sv.drag_start_axis_pos
            if !is_finite_double(delta_px) {
              return
            }
            sv.thumb_drag_moves = sv.thumb_drag_moves + 1
            let m = sv.h_metrics
            if m.max_thumb_offset > 0.0 && m.max_scroll > 0.0 {
              let delta_scroll = delta_px / m.max_thumb_offset * m.max_scroll
              ignore(
                sv.commit_scroll(
                  sv.drag_start_scroll + delta_scroll,
                  sv.scroll_y,
                  true,
                ),
              )
            }
            ctx.stop_propagation()
          }
          _ => ()
        }
      },
      scope~,
    ),
  )

  ignore(
    router.on(
      h_thumb_scene,
      Up,
      ctx => {
        let ev = ctx.event()
        if sv.active_drag_pointer == Some(ev.pointer_id()) &&
          sv.active_drag_axis == Some(Horizontal) {
          let released = sv.release_drag_capture()
          if released || ev.is_captured() {
            ctx.stop_propagation()
            if ev.pointer_id() == sv.cursor_pointer_id {
              sv.refresh_cursor_at_world_pos(ev.world_pos())
            }
          }
        }
      },
      scope~,
    ),
  )

  ignore(
    router.on(
      h_thumb_scene,
      Cancel,
      ctx => {
        let ev = ctx.event()
        if sv.active_drag_pointer == Some(ev.pointer_id()) &&
          sv.active_drag_axis == Some(Horizontal) {
          let released = sv.release_drag_capture()
          if (released || ev.is_captured()) &&
            ev.pointer_id() == sv.cursor_pointer_id {
            sv.mark_cancel_leave_if_hovered()
            sv.set_resolved_cursor(@wire.CursorKind::Arrow)
          }
        }
      },
      scope~,
    ),
  )

  // Vertical track click paging (thumb clicks call stop_propagation so only
  // clicks on exposed track above/below the thumb reach here).
  ignore(
    router.on(
      v_track_scene,
      Down,
      ctx => {
        if sv.disposed {
          return
        }
        let ev = ctx.event()
        if ev.button() != @locus.MouseButton::Left {
          return
        }
        let ly = ev.local_pos().y()
        if !is_finite_double(ly) {
          return
        }
        let m = sv.v_metrics
        let page = sv.config.viewport_height
        if ly < m.thumb_offset {
          sv.track_pages = sv.track_pages + 1
          ignore(sv.commit_scroll(sv.scroll_x, sv.scroll_y - page, true))
          ctx.stop_propagation()
        } else if ly > m.thumb_offset + m.thumb_length {
          sv.track_pages = sv.track_pages + 1
          ignore(sv.commit_scroll(sv.scroll_x, sv.scroll_y + page, true))
          ctx.stop_propagation()
        }
      },
      scope~,
    ),
  )

  // Horizontal track click paging.
  ignore(
    router.on(
      h_track_scene,
      Down,
      ctx => {
        if sv.disposed {
          return
        }
        let ev = ctx.event()
        if ev.button() != @locus.MouseButton::Left {
          return
        }
        let lx = ev.local_pos().x()
        if !is_finite_double(lx) {
          return
        }
        let m = sv.h_metrics
        let page = sv.config.viewport_width
        if lx < m.thumb_offset {
          sv.track_pages = sv.track_pages + 1
          ignore(sv.commit_scroll(sv.scroll_x - page, sv.scroll_y, true))
          ctx.stop_propagation()
        } else if lx > m.thumb_offset + m.thumb_length {
          sv.track_pages = sv.track_pages + 1
          ignore(sv.commit_scroll(sv.scroll_x + page, sv.scroll_y, true))
          ctx.stop_propagation()
        }
      },
      scope~,
    ),
  )

  // Guarantee owned thumb pointer capture is released immediately on dispose
  // without ever disturbing a capture taken over by another widget.
  scope.on_cleanup(() => {
    sv.disposed = true
    match sv.theme_effect {
      Some(eff) => {
        eff.dispose()
        sv.theme_effect = None
      }
      None => ()
    }
    match sv.viewport_size_effect {
      Some(eff) => {
        eff.dispose()
        sv.viewport_size_effect = None
      }
      None => ()
    }
    ignore(sv.release_drag_capture())
  })

  Ok(sv)
}

///|
/// Advances deterministic smooth scrolling by one frame tick toward
/// `(target_scroll_x, target_scroll_y)`. Returns `true` if the scroll offset
/// changed on this step (triggering `PointerRouter::sync_hover` and cursor
/// update). Converges cleanly to the exact target within `smooth_snap_epsilon`.
pub fn ScrollView::step_smooth_scroll(
  self : ScrollView,
  factor? : Double,
) -> Bool {
  if self.disposed {
    return false
  }
  let alpha = match factor {
    Some(f) =>
      if is_finite_double(f) && f > 0.0 {
        clamp_double(f, 0.01, 1.0)
      } else {
        self.config.smooth_factor
      }
    None => self.config.smooth_factor
  }
  let eps = self.config.smooth_snap_epsilon
  let dx = self.target_scroll_x - self.scroll_x
  let dy = self.target_scroll_y - self.scroll_y
  let abs_dx = if dx < 0.0 { -dx } else { dx }
  let abs_dy = if dy < 0.0 { -dy } else { dy }
  if abs_dx == 0.0 && abs_dy == 0.0 {
    return false
  }
  let next_x = if abs_dx <= eps {
    self.target_scroll_x
  } else {
    self.scroll_x + dx * alpha
  }
  let next_y = if abs_dy <= eps {
    self.target_scroll_y
  } else {
    self.scroll_y + dy * alpha
  }
  self.smooth_steps = self.smooth_steps + 1
  self.commit_scroll(next_x, next_y, false)
}

///|
/// Returns `true` when smooth scroll still has remaining distance between
/// `(scroll_x, scroll_y)` and `(target_scroll_x, target_scroll_y)`.
pub fn ScrollView::has_pending_smooth_scroll(self : ScrollView) -> Bool {
  !self.disposed &&
  (self.target_scroll_x != self.scroll_x || self.target_scroll_y != self.scroll_y)
}

///|
/// Sets the scroll offset `(x, y)` clamped to `[0, max_scroll_x] × [0, max_scroll_y]`,
/// canceling any pending smooth-scroll target. Returns the clamped `(x, y)`.
pub fn ScrollView::set_scroll_offset(
  self : ScrollView,
  x : Double,
  y : Double,
) -> (Double, Double) {
  if self.disposed {
    return (self.scroll_x, self.scroll_y)
  }
  let rx = if is_finite_double(x) { x } else { self.scroll_x }
  let ry = if is_finite_double(y) { y } else { self.scroll_y }
  ignore(self.commit_scroll(rx, ry, true))
  (self.scroll_x, self.scroll_y)
}

///|
/// Scrolls by relative delta `(dx, dy)` immediately, returning the resulting
/// clamped `(scroll_x, scroll_y)`.
pub fn ScrollView::scroll_by(
  self : ScrollView,
  dx : Double,
  dy : Double,
) -> (Double, Double) {
  let clean_dx = if is_finite_double(dx) { dx } else { 0.0 }
  let clean_dy = if is_finite_double(dy) { dy } else { 0.0 }
  self.set_scroll_offset(self.scroll_x + clean_dx, self.scroll_y + clean_dy)
}

///|
/// Returns the current theme colors configured on this `ScrollView`.
pub fn ScrollView::theme_colors(self : ScrollView) -> ScrollViewThemeColors {
  ScrollViewThemeColors::from_config(self.config)
}

///|
/// Updates `ScrollView` scrollbar track and thumb colors in place, synchronously
/// refreshing all four scrollbar scene visuals with zero layout invalidation
/// while preserving scroll offsets and active drag state.
pub fn ScrollView::set_theme_colors(
  self : ScrollView,
  colors : ScrollViewThemeColors,
) -> Unit {
  if self.disposed {
    return
  }
  if self.config.track_color == colors.track_color &&
    self.config.thumb_color == colors.thumb_color {
    return
  }
  self.config = {
    ..self.config,
    track_color: colors.track_color,
    thumb_color: colors.thumb_color,
  }
  let track_vis = @locus.NodeVisual::from_box(
    @locus.BoxVisual::solid(colors.track_color),
  )
  let thumb_vis = @locus.NodeVisual::from_box(
    @locus.BoxVisual::solid(colors.thumb_color),
  )
  if self.scene.contains(self.v_track_scene) {
    ignore(self.scene.set_visual(self.v_track_scene, track_vis))
  }
  if self.scene.contains(self.h_track_scene) {
    ignore(self.scene.set_visual(self.h_track_scene, track_vis))
  }
  if self.scene.contains(self.v_thumb_scene) {
    ignore(self.scene.set_visual(self.v_thumb_scene, thumb_vis))
  }
  if self.scene.contains(self.h_thumb_scene) {
    ignore(self.scene.set_visual(self.h_thumb_scene, thumb_vis))
  }
}

///|
/// Reactively binds this `ScrollView`'s scrollbar theme colors inside its
/// `OwnerScope`. Calling `bind_theme_colors` again disposes the previous
/// binding effect.
pub fn ScrollView::bind_theme_colors(
  self : ScrollView,
  get_colors : () -> ScrollViewThemeColors,
  scheduler? : &@delta.Scheduler,
) -> Unit {
  if self.disposed {
    return
  }
  match self.theme_effect {
    Some(prev) => {
      prev.dispose()
      self.theme_effect = None
    }
    None => ()
  }
  let eff = self.scope.with_scope(() => {
    match scheduler {
      Some(sched) =>
        @delta.autorun_with_options(self.rt, scheduler=sched, _ctx => {
          if self.disposed {
            return
          }
          let colors = get_colors()
          self.rt.untrack(() => self.set_theme_colors(colors))
        })
      None =>
        @delta.autorun(self.rt, () => {
          if self.disposed {
            return
          }
          let colors = get_colors()
          self.rt.untrack(() => self.set_theme_colors(colors))
        })
    }
  })
  if self.disposed {
    eff.dispose()
    self.theme_effect = None
  } else {
    self.theme_effect = Some(eff)
  }
}

///|
/// Reactively binds this `ScrollView`'s viewport `(width, height)` to a closure
/// (for example `() => (split.pane_b_width(), split.pane_b_height())` when
/// hosted inside a `SplitPane`). The effect is owned by this `ScrollView`'s
/// `OwnerScope`, disposes any previous binding on rebind, and automatically
/// cleans up on disposal.
pub fn ScrollView::bind_viewport_size(
  self : ScrollView,
  get_size : () -> (Double, Double),
  scheduler? : &@delta.Scheduler,
) -> Unit {
  if self.disposed {
    return
  }
  match self.viewport_size_effect {
    Some(prev) => {
      prev.dispose()
      self.viewport_size_effect = None
    }
    None => ()
  }
  let eff = self.scope.with_scope(() => {
    match scheduler {
      Some(sched) =>
        @delta.autorun_with_options(self.rt, scheduler=sched, _ctx => {
          if self.disposed {
            return
          }
          let (w, h) = get_size()
          self.rt.untrack(() => self.set_viewport_size(w, h))
        })
      None =>
        @delta.autorun(self.rt, () => {
          if self.disposed {
            return
          }
          let (w, h) = get_size()
          self.rt.untrack(() => self.set_viewport_size(w, h))
        })
    }
  })
  if self.disposed {
    eff.dispose()
    self.viewport_size_effect = None
  } else {
    self.viewport_size_effect = Some(eff)
  }
}

///|
/// Updates viewport dimensions `(width, height)`, updates viewport clip &
/// layout styles, re-clamps scroll offsets and refreshes scrollbars.
pub fn ScrollView::set_viewport_size(
  self : ScrollView,
  width : Double,
  height : Double,
) -> Unit {
  if self.disposed {
    return
  }
  let vw = sanitize_non_negative(width)
  let vh = sanitize_non_negative(height)
  if vw == self.config.viewport_width && vh == self.config.viewport_height {
    return
  }
  self.config = { ..self.config, viewport_width: vw, viewport_height: vh, }
  ignore(
    self.layout.set_style(self.root_layout, make_scroll_root_style(vw, vh)),
  )
  ignore(
    self.layout.set_style(
      self.viewport_layout,
      make_scroll_viewport_style(vw, vh),
    ),
  )
  ignore(
    self.layout.set_style(
      self.content_layout,
      make_scroll_content_style(
        self.config.content_width,
        self.config.content_height,
        vw,
        self.config.delegate_scroll_offset,
      ),
    ),
  )
  ignore(
    self.scene.set_visual(
      self.viewport_scene,
      make_scroll_viewport_visual(vw, vh),
    ),
  )
  self.target_scroll_x = clamp_double(
    self.target_scroll_x,
    0.0,
    self.max_scroll_x(),
  )
  self.target_scroll_y = clamp_double(
    self.target_scroll_y,
    0.0,
    self.max_scroll_y(),
  )
  if !self.commit_scroll(self.scroll_x, self.scroll_y, false) {
    self.update_scrollbars()
  }
}

///|
/// Explicitly updates the scrollable content dimensions `(width, height)`,
/// re-clamping scroll offsets and refreshing scrollbars (and triggering
/// `sync_hover` if the clamped scroll offset changed).
pub fn ScrollView::set_content_size(
  self : ScrollView,
  width : Double,
  height : Double,
) -> Unit {
  if self.disposed {
    return
  }
  let cw = sanitize_non_negative(width)
  let ch = sanitize_non_negative(height)
  self.content_width = cw
  self.content_height = ch
  self.config = {
    ..self.config,
    content_width: Some(cw),
    content_height: Some(ch),
  }
  if !self.config.delegate_scroll_offset {
    ignore(
      self.layout.set_style(
        self.content_layout,
        make_scroll_content_style(
          Some(cw),
          Some(ch),
          self.config.viewport_width,
          false,
        ),
      ),
    )
  }
  self.target_scroll_x = clamp_double(
    self.target_scroll_x,
    0.0,
    self.max_scroll_x(),
  )
  self.target_scroll_y = clamp_double(
    self.target_scroll_y,
    0.0,
    self.max_scroll_y(),
  )
  if !self.commit_scroll(self.scroll_x, self.scroll_y, false) {
    self.update_scrollbars()
  }
}

///|
/// Reads committed `@layout` geometry for `content_layout` / `viewport_layout`
/// to synchronize auto-measured content dimensions when `content_width` or
/// `content_height` was not explicitly fixed.
pub fn ScrollView::sync_content_size_from_layout(self : ScrollView) -> Unit {
  if self.disposed || self.config.delegate_scroll_offset {
    return
  }
  let measured_w = match self.config.content_width {
    Some(w) => w
    None =>
      match self.layout.committed_frame(self.content_layout) {
        Some(f) => {
          let rw = f.rect().width()
          let cw = f.content_size().width()
          if cw > rw {
            cw
          } else {
            rw
          }
        }
        None => self.content_width
      }
  }
  let measured_h = match self.config.content_height {
    Some(h) => h
    None =>
      match self.layout.committed_frame(self.content_layout) {
        Some(f) => {
          let rh = f.rect().height()
          let ch = f.content_size().height()
          if ch > rh {
            ch
          } else {
            rh
          }
        }
        None => self.content_height
      }
  }
  if measured_w != self.content_width || measured_h != self.content_height {
    self.content_width = sanitize_non_negative(measured_w)
    self.content_height = sanitize_non_negative(measured_h)
    self.target_scroll_x = clamp_double(
      self.target_scroll_x,
      0.0,
      self.max_scroll_x(),
    )
    self.target_scroll_y = clamp_double(
      self.target_scroll_y,
      0.0,
      self.max_scroll_y(),
    )
    if !self.commit_scroll(self.scroll_x, self.scroll_y, false) {
      self.update_scrollbars()
    }
  }
}

///|
/// Runs `@layout.LayoutEngine::compute` rooted at `self.root_layout`, applies
/// layout patches to `self.scene`, synchronizes auto-measured content bounds,
/// and updates scrollbar geometry. Does NOT call `scene.flush_frame()`.
pub fn ScrollView::sync_layout(
  self : ScrollView,
  measurer : &@layout.TextMeasurer,
  scale_factor~ : Double = 1.0,
) -> Int32 {
  if self.disposed {
    return 0
  }
  let result = self.layout.compute(
    self.root_layout,
    self.config.viewport_width,
    self.config.viewport_height,
    measurer,
    scale_factor~,
  )
  let applied = apply_layout_patches_to_scene(
    self.layout,
    self.scene,
    result.patches,
  )
  self.sync_content_size_from_layout()
  self.update_scrollbars()
  applied
}

///|
/// Runs `@layout.LayoutEngine::compute` from an enclosing `root` layout node,
/// applies layout patches to `self.scene`, and refreshes content bounds &
/// scrollbars.
pub fn ScrollView::sync_layout_from_root(
  self : ScrollView,
  root : @layout.LayoutNodeId,
  avail_width : Double,
  avail_height : Double,
  measurer : &@layout.TextMeasurer,
  scale_factor~ : Double = 1.0,
) -> Int32 {
  if self.disposed {
    return 0
  }
  let result = self.layout.compute(
    root,
    avail_width,
    avail_height,
    measurer,
    scale_factor~,
  )
  let applied = apply_layout_patches_to_scene(
    self.layout,
    self.scene,
    result.patches,
  )
  self.sync_content_size_from_layout()
  self.update_scrollbars()
  applied
}

///|
/// Explicitly triggers `PointerRouter::sync_hover(self.scene)` and refreshes
/// the resolved hover cursor without flushing scene damage.
pub fn ScrollView::sync_hover(self : ScrollView) -> @locus.DispatchResult {
  let res = self.router.sync_hover(self.scene)
  self.sync_hover_calls = self.sync_hover_calls + 1
  self.last_sync_hover_events = res.events().length()
  self.refresh_cursor()
  res
}

///|
pub fn ScrollView::root_layout(self : ScrollView) -> @layout.LayoutNodeId {
  self.root_layout
}

///|
pub fn ScrollView::root_scene(self : ScrollView) -> @locus.SceneNodeId {
  self.root_scene
}

///|
pub fn ScrollView::viewport_layout(self : ScrollView) -> @layout.LayoutNodeId {
  self.viewport_layout
}

///|
pub fn ScrollView::viewport_scene(self : ScrollView) -> @locus.SceneNodeId {
  self.viewport_scene
}

///|
pub fn ScrollView::content_layout(self : ScrollView) -> @layout.LayoutNodeId {
  self.content_layout
}

///|
pub fn ScrollView::content_scene(self : ScrollView) -> @locus.SceneNodeId {
  self.content_scene
}

///|
pub fn ScrollView::v_track_scene(self : ScrollView) -> @locus.SceneNodeId {
  self.v_track_scene
}

///|
pub fn ScrollView::v_thumb_scene(self : ScrollView) -> @locus.SceneNodeId {
  self.v_thumb_scene
}

///|
pub fn ScrollView::h_track_scene(self : ScrollView) -> @locus.SceneNodeId {
  self.h_track_scene
}

///|
pub fn ScrollView::h_thumb_scene(self : ScrollView) -> @locus.SceneNodeId {
  self.h_thumb_scene
}

///|
pub fn ScrollView::scope(self : ScrollView) -> @delta.OwnerScope {
  self.scope
}

///|
pub fn ScrollView::viewport_width(self : ScrollView) -> Double {
  self.config.viewport_width
}

///|
pub fn ScrollView::viewport_height(self : ScrollView) -> Double {
  self.config.viewport_height
}

///|
pub fn ScrollView::content_width(self : ScrollView) -> Double {
  self.content_width
}

///|
pub fn ScrollView::content_height(self : ScrollView) -> Double {
  self.content_height
}

///|
pub fn ScrollView::max_scroll_x(self : ScrollView) -> Double {
  if self.content_width > self.config.viewport_width {
    self.content_width - self.config.viewport_width
  } else {
    0.0
  }
}

///|
pub fn ScrollView::max_scroll_y(self : ScrollView) -> Double {
  if self.content_height > self.config.viewport_height {
    self.content_height - self.config.viewport_height
  } else {
    0.0
  }
}

///|
pub fn ScrollView::scroll_x(self : ScrollView) -> Double {
  self.scroll_x_atom.get()
}

///|
pub fn ScrollView::scroll_y(self : ScrollView) -> Double {
  self.scroll_y_atom.get()
}

///|
pub fn ScrollView::target_scroll_x(self : ScrollView) -> Double {
  self.target_scroll_x
}

///|
pub fn ScrollView::target_scroll_y(self : ScrollView) -> Double {
  self.target_scroll_y
}

///|
pub fn ScrollView::vertical_metrics(self : ScrollView) -> ScrollbarMetrics {
  self.v_metrics
}

///|
pub fn ScrollView::horizontal_metrics(self : ScrollView) -> ScrollbarMetrics {
  self.h_metrics
}

///|
pub fn ScrollView::is_dragging_thumb(self : ScrollView) -> Bool {
  self.verified_drag() is Some(_)
}

///|
pub fn ScrollView::active_drag_axis(self : ScrollView) -> ScrollAxis? {
  match self.verified_drag() {
    Some((_, axis)) => Some(axis)
    None => None
  }
}

///|
pub fn ScrollView::current_cursor(self : ScrollView) -> @wire.CursorKind {
  self.cursor_atom.get()
}

///|
pub fn ScrollView::stats(self : ScrollView) -> ScrollViewStats {
  {
    scroll_changes: self.scroll_changes,
    wheel_events: self.wheel_events,
    smooth_steps: self.smooth_steps,
    track_pages: self.track_pages,
    thumb_drag_moves: self.thumb_drag_moves,
    sync_hover_calls: self.sync_hover_calls,
    last_sync_hover_events: self.last_sync_hover_events,
  }
}

///|
pub fn ScrollView::is_disposed(self : ScrollView) -> Bool {
  self.disposed
}

///|
/// Disposes this `ScrollView`, immediately releasing any active thumb pointer
/// capture and tearing down all owned layout nodes, scene nodes, listeners,
/// and reactive atoms.
pub fn ScrollView::dispose(self : ScrollView) -> Unit {
  if !self.disposed {
    self.scope.dispose()
  }
}
