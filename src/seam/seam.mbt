///|
/// Maximum valid shared `ShapedTextId` raw handle (`1..2147483647`).
const MAX_SHAPED_TEXT_ID : UInt64 = 2147483647UL

///|
/// Converts a `@layout.ShapedTextId` (`UInt64`) into the shared
/// `@locus.ShapedTextId` handle space (`1..2147483647`). Values of `0` or
/// above `2147483647` map to `@locus.ShapedTextId::none()`.
pub fn layout_shaped_text_to_locus(
  id : @layout.ShapedTextId,
) -> @locus.ShapedTextId {
  let raw = id.to_u64()
  if raw == 0UL || raw > MAX_SHAPED_TEXT_ID {
    @locus.ShapedTextId::none()
  } else {
    @locus.ShapedTextId::from_raw(raw.to_int())
  }
}

///|
/// Hides a live scene node (for `Display::None` transitions) and clears its
/// attached `ShapedTextId` to `@locus.ShapedTextId::none()` so the previous
/// handle is retired promptly instead of retaining native text resources.
///
/// Returns `true` if `target` exists in `scene` and was updated, or `false`
/// when `target` is absent or invalid.
pub fn hide_scene_node_and_clear_text(
  scene : @locus.SceneGraph,
  target : @locus.SceneNodeId,
) -> Bool {
  if !scene.contains(target) {
    return false
  }
  ignore(scene.set_visible(target, false))
  ignore(scene.set_shaped_text(target, @locus.ShapedTextId::none()))
  true
}

///|
/// Applies `@layout.LayoutPatch` entries to `@locus.SceneGraph` using
/// `user_tag == SceneNodeId::to_u64()`.
///
/// - Skips untagged patches (`user_tag == 0UL`) and tolerates scene nodes
///   already torn down by `OwnerScope::dispose()` before the next layout pass.
/// - For `Upsert`, ensures the scene node is visible, converts `ShapedTextId`
///   via `layout_shaped_text_to_locus`, applies layout frame geometry and
///   optional baseline/shaped text, and calls `on_shaped_text_applied` with
///   the positive `Int32` raw handle whenever a valid `ShapedTextId` is
///   applied.
/// - For `Remove`, distinguishes a still-alive layout node (`Display::None`,
///   delegated to `hide_scene_node_and_clear_text`) from a destroyed layout
///   node (`scene.remove_node(target)`).
///
/// Returns the number of scene nodes updated, hidden, or removed.
pub fn apply_layout_patches(
  layout : @layout.LayoutEngine,
  scene : @locus.SceneGraph,
  patches : Array[@layout.LayoutPatch],
  on_shaped_text_applied? : (Int32) -> Unit,
) -> Int32 {
  let mut applied : Int32 = 0
  for patch in patches {
    let tag = patch.user_tag()
    if tag == 0UL {
      continue
    }
    let target = @locus.SceneNodeId::from_u64(tag)
    match patch {
      Upsert(user_tag~, frame~, ..) =>
        if scene.contains(target) {
          ignore(scene.set_visible(target, true))
          let rect = frame.rect()
          let content = frame.content_size()
          let shaped = layout_shaped_text_to_locus(frame.shaped_text_id())
          if scene.apply_layout_by_user_tag(
              user_tag,
              @locus.Rect::new(rect.x(), rect.y(), rect.width(), rect.height()),
              content_size=@locus.Size::new(content.width(), content.height()),
              first_baseline=frame.first_baseline(),
              shaped_text=shaped,
            ) {
            applied += 1
            if shaped.is_valid() {
              if on_shaped_text_applied is Some(cb) {
                cb(shaped.to_raw())
              }
            }
          }
        }
      Remove(node_id~, ..) =>
        if scene.contains(target) {
          if layout.is_alive(node_id) {
            if hide_scene_node_and_clear_text(scene, target) {
              applied += 1
            }
          } else if scene.remove_node(target) {
            applied += 1
          }
        }
    }
  }
  applied
}
