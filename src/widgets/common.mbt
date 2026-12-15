///|
/// Structured error returned by widget constructors when initialization cannot
/// proceed (for example when the parent `@delta.OwnerScope` is already disposed
/// or currently disposing).
#derive(Eq, Debug)
pub(all) enum WidgetError {
  ParentScopeDisposed
}

///|
fn is_finite_double(v : Double) -> Bool {
  !v.is_nan() && !v.is_inf()
}

///|
fn sanitize_finite(v : Double, fallback : Double) -> Double {
  if !is_finite_double(v) {
    fallback
  } else if v == 0.0 {
    0.0
  } else {
    v
  }
}

///|
fn sanitize_non_negative(v : Double) -> Double {
  if !is_finite_double(v) || v < 0.0 {
    0.0
  } else {
    v
  }
}

///|
fn sanitize_positive(v : Double, fallback : Double) -> Double {
  if !is_finite_double(v) || v <= 0.0 {
    fallback
  } else {
    v
  }
}

///|
fn clamp_double(v : Double, lo : Double, hi : Double) -> Double {
  let clean_hi = if hi < lo { lo } else { hi }
  if !is_finite_double(v) || v < lo {
    lo
  } else if v > clean_hi {
    clean_hi
  } else {
    v
  }
}

///|
/// Applies `@layout.LayoutPatch` entries to `@locus.SceneGraph` using
/// `user_tag == SceneNodeId::to_u64()`.
///
/// Tolerates scene nodes that were already removed by an `OwnerScope::dispose()`
/// before the next layout pass emitted `LayoutPatch::Remove`.
pub fn apply_layout_patches_to_scene(
  layout : @layout.LayoutEngine,
  scene : @locus.SceneGraph,
  patches : Array[@layout.LayoutPatch],
) -> Int32 {
  let mut applied : Int32 = 0
  for patch in patches {
    let tag = patch.user_tag()
    if tag == 0UL {
      continue
    }
    let target = @locus.SceneNodeId::from_u64(tag)
    match patch {
      Upsert(frame~, ..) =>
        if scene.contains(target) {
          ignore(scene.set_visible(target, true))
          let rect = frame.rect()
          let content = frame.content_size()
          let raw = frame.shaped_text_id().to_u64()
          let shaped = if raw == 0UL || raw > 2147483647UL {
            @locus.ShapedTextId::none()
          } else {
            @locus.ShapedTextId::from_raw(raw.to_int())
          }
          if scene.apply_layout_by_user_tag(
              tag,
              @locus.Rect::new(rect.x(), rect.y(), rect.width(), rect.height()),
              content_size=@locus.Size::new(content.width(), content.height()),
              first_baseline=frame.first_baseline(),
              shaped_text=shaped,
            ) {
            applied = applied + 1
          }
        }
      Remove(node_id~, ..) =>
        if scene.contains(target) {
          if layout.is_alive(node_id) {
            ignore(scene.set_visible(target, false))
            ignore(scene.set_shaped_text(target, @locus.ShapedTextId::none()))
          } else {
            ignore(scene.remove_node(target))
          }
          applied = applied + 1
        }
    }
  }
  applied
}

///|
/// Returns `true` iff `router` currently assigns pointer capture for `pid` to
/// `expected_node` and `expected_node` is still live in `scene`.
fn owns_pointer_capture(
  router : @locus.PointerRouter,
  scene : @locus.SceneGraph,
  pid : Int32,
  expected_node : @locus.SceneNodeId,
) -> Bool {
  scene.contains(expected_node) &&
  router.captured_node(pid) == Some(expected_node)
}

///|
/// Releases pointer capture for `pid` ONLY when `router.captured_node(pid)` is
/// still `Some(expected_node)`. Never steals or clears a capture taken over by
/// another node/widget. Safe to invoke during `OwnerScope::dispose()` even if
/// `expected_node` has already been removed from `scene`, because generational
/// `SceneNodeId` equality still uniquely identifies ownership.
fn release_owned_pointer_capture(
  router : @locus.PointerRouter,
  pid : Int32,
  expected_node : @locus.SceneNodeId,
) -> Bool {
  if router.captured_node(pid) == Some(expected_node) {
    router.release_pointer_capture(pid)
  } else {
    false
  }
}

///|
/// Scope-aware mapping from `@locus.SceneNodeId` to `@wire.CursorKind` used by
/// desktop widgets (`SplitPane`, `ScrollView`, overlays, and user rows) to
/// resolve the active system cursor for captured or hovered nodes without
/// leaking entries after node teardown.
pub struct CursorRegistry {
  priv cursors : Map[@locus.SceneNodeId, @wire.CursorKind]
  priv entries_gen : Map[@locus.SceneNodeId, Int32]
  priv mut next_gen : Int32
}

///|
/// Creates an empty `CursorRegistry`.
pub fn CursorRegistry::new() -> CursorRegistry {
  { cursors: Map([]), entries_gen: Map([]), next_gen: 1, }
}

///|
/// Registers `cursor` on `node`. When `scope` is provided, the entry is
/// automatically removed when `scope` disposes (and ignored if `scope` is
/// already dead or `node` is invalid).
pub fn CursorRegistry::set_cursor(
  self : CursorRegistry,
  node : @locus.SceneNodeId,
  cursor : @wire.CursorKind,
  scope? : @delta.OwnerScope,
) -> Bool {
  if !node.is_valid() {
    return false
  }
  match scope {
    Some(s) => if !s.is_alive() { return false }
    None => ()
  }
  let gen = self.next_gen
  self.next_gen = gen + 1
  self.cursors.set(node, cursor)
  self.entries_gen.set(node, gen)
  match scope {
    Some(s) =>
      s.on_cleanup(() => {
        match self.entries_gen.get(node) {
          Some(cur_gen) if cur_gen == gen => {
            self.cursors.remove(node)
            self.entries_gen.remove(node)
          }
          _ => ()
        }
      })
    None => ()
  }
  true
}

///|
/// Removes any cursor registered on `node`. Returns `true` if an entry existed.
pub fn CursorRegistry::clear_cursor(
  self : CursorRegistry,
  node : @locus.SceneNodeId,
) -> Bool {
  let existed = self.cursors.contains(node)
  if existed {
    self.cursors.remove(node)
    self.entries_gen.remove(node)
  }
  existed
}

///|
/// Looks up the cursor explicitly registered on `node`, if any.
pub fn CursorRegistry::cursor_for_node(
  self : CursorRegistry,
  node : @locus.SceneNodeId,
) -> @wire.CursorKind? {
  self.cursors.get(node)
}

///|
/// Resolves the first registered cursor walking from the innermost node in
/// `path` (end of array) toward the root (index 0), ignoring dead scene nodes
/// and falling back to `default_cursor`.
pub fn CursorRegistry::resolve_cursor_for_path(
  self : CursorRegistry,
  scene : @locus.SceneGraph,
  path : Array[@locus.SceneNodeId],
  default_cursor~ : @wire.CursorKind = @wire.CursorKind::Arrow,
) -> @wire.CursorKind {
  let mut i = path.length() - 1
  while i >= 0 {
    let node = path[i]
    if scene.contains(node) {
      if self.cursors.get(node) is Some(c) {
        return c
      }
    }
    i = i - 1
  }
  default_cursor
}

///|
/// Resolves the active cursor for `pointer_id`:
/// - While `pointer_id` holds a live capture on a node in `scene`, walks from
///   the captured node up its ancestors to lock the drag cursor (e.g.
///   `ResizeEW`/`ResizeNS`) even when the pointer leaves the node bounds.
/// - Otherwise walks `router.hover_path(pointer_id)` from innermost hovered
///   node up to the root, returning the first registered cursor.
/// - Falls back to `default_cursor` (`@wire.CursorKind::Arrow`).
pub fn CursorRegistry::resolve_cursor(
  self : CursorRegistry,
  router : @locus.PointerRouter,
  scene : @locus.SceneGraph,
  pointer_id~ : Int32 = 0,
  default_cursor~ : @wire.CursorKind = @wire.CursorKind::Arrow,
) -> @wire.CursorKind {
  match router.captured_node(pointer_id) {
    Some(cap_node) if scene.contains(cap_node) => {
      if self.cursors.get(cap_node) is Some(c) {
        return c
      }
      let ancestors = scene.ancestors(cap_node)
      for i = 0; i < ancestors.length(); i = i + 1 {
        if self.cursors.get(ancestors[i]) is Some(c) {
          return c
        }
      }
      return default_cursor
    }
    _ => ()
  }
  let hover = router.hover_path(pointer_id)
  self.resolve_cursor_for_path(scene, hover, default_cursor~)
}

///|
/// Returns the number of currently registered node cursor entries.
pub fn CursorRegistry::active_count(self : CursorRegistry) -> Int32 {
  self.cursors.length()
}

///|
/// Returns `true` when zero cursor entries remain registered.
pub fn CursorRegistry::is_clean(self : CursorRegistry) -> Bool {
  self.cursors.is_empty()
}

///|
/// Clears all cursor registrations.
pub fn CursorRegistry::clear_all(self : CursorRegistry) -> Unit {
  self.cursors.clear()
  self.entries_gen.clear()
}
