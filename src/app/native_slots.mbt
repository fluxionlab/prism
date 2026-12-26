///|
/// Native OS child surface kind declared via `native_slot(...)` (`D-02`, `R-02`).
/// Encoded on the `"PRMS"` v1 wire as `1` (`ExternalView`) or `2` (`VideoSurface`).
#derive(Eq, Hash, Debug)
pub(all) enum NativeSlotKind {
  ExternalView
  VideoSurface
}

///|
/// Encodes `NativeSlotKind` into its stable `"PRMS"` wire integer tag (`1` or `2`).
pub fn NativeSlotKind::to_tag(self : NativeSlotKind) -> Int32 {
  match self {
    ExternalView => @wire.NATIVE_SLOT_KIND_EXTERNAL_VIEW
    VideoSurface => @wire.NATIVE_SLOT_KIND_VIDEO_SURFACE
  }
}

///|
/// Decodes a `"PRMS"` wire integer tag (`1` or `2`) into `NativeSlotKind`.
pub fn NativeSlotKind::from_tag(tag : Int32) -> NativeSlotKind? {
  match tag {
    1 => Some(NativeSlotKind::ExternalView)
    2 => Some(NativeSlotKind::VideoSurface)
    _ => None
  }
}

///|
priv struct RegisteredNativeSlot {
  slot_id : Int32
  owner_gen : Int32
  kind : NativeSlotKind
  z_order : Int32
  corner_radius : Double
  scene_node : @locus.SceneNodeId
  visible_fn : @delta.ScopedCell[() -> Bool]
}

///|
/// Window-owned incremental native surface slot registry (`D-02`, `R-02`) tracking
/// live `native_slot(...)` declarations, last published `"PRMS"` snapshots, and
/// pending removals. All `visible_fn` closures live inside `@delta.ScopedCell`
/// bound to the slot's child `OwnerScope` and are explicitly cleared on both
/// `OwnerScope::on_cleanup` and `AppSession::destroy_wire`.
priv struct NativeSlotRegistry {
  rt : @delta.Runtime
  entries : Map[Int32, RegisteredNativeSlot]
  published_snapshots : Map[Int32, @wire.NativeSlotRecordWire]
  pending_removed : Map[Int32, Unit]
  mut next_gen : Int32
  mut seq : Int32
  mut needs_full_reset : Bool
  mut disposed : Bool
}

///|
fn NativeSlotRegistry::new(rt : @delta.Runtime) -> NativeSlotRegistry {
  {
    rt,
    entries: Map([]),
    published_snapshots: Map([]),
    pending_removed: Map([]),
    next_gen: 1,
    seq: 0,
    needs_full_reset: false,
    disposed: false,
  }
}

///|
fn sanitize_slot_coord(v : Double) -> Double {
  if v.is_nan() || v.is_inf() || v == 0.0 {
    0.0
  } else {
    v
  }
}

///|
fn sanitize_slot_non_neg(v : Double) -> Double {
  if v.is_nan() || v.is_inf() || v <= 0.0 {
    0.0
  } else {
    v
  }
}

///|
fn sanitize_slot_rect(r : @locus.Rect) -> @locus.Rect {
  let x = sanitize_slot_coord(r.x())
  let y = sanitize_slot_coord(r.y())
  let w = sanitize_slot_non_neg(r.width())
  let h = sanitize_slot_non_neg(r.height())
  @locus.Rect::new(x, y, w, h)
}

///|
fn slot_approx_eq(a : Double, b : Double) -> Bool {
  (a - b).abs() <= 1.0e-6
}

///|
fn slot_record_approx_eq(
  a : @wire.NativeSlotRecordWire,
  b : @wire.NativeSlotRecordWire,
) -> Bool {
  a.slot_id == b.slot_id &&
  a.kind == b.kind &&
  a.z_order == b.z_order &&
  a.flags == b.flags &&
  slot_approx_eq(a.x, b.x) &&
  slot_approx_eq(a.y, b.y) &&
  slot_approx_eq(a.width, b.width) &&
  slot_approx_eq(a.height, b.height) &&
  slot_approx_eq(a.clip_x, b.clip_x) &&
  slot_approx_eq(a.clip_y, b.clip_y) &&
  slot_approx_eq(a.clip_width, b.clip_width) &&
  slot_approx_eq(a.clip_height, b.clip_height) &&
  slot_approx_eq(a.corner_radius, b.corner_radius)
}

///|
fn NativeSlotRegistry::register(
  self : NativeSlotRegistry,
  slot_id : Int32,
  kind : NativeSlotKind,
  z_order : Int32,
  corner_radius : Double,
  scene_node : @locus.SceneNodeId,
  visible : (() -> Bool)?,
  scope : @delta.OwnerScope,
) -> Unit {
  if self.disposed ||
    !scope.is_alive() ||
    slot_id < @wire.NATIVE_SLOT_ID_MIN ||
    !scene_node.is_valid() {
    return
  }
  let safe_radius = sanitize_slot_non_neg(corner_radius)
  let visible_fn : @delta.ScopedCell[() -> Bool] = match visible {
    Some(cb) => @delta.ScopedCell::new(self.rt, cb, owner=scope)
    None => @delta.ScopedCell::empty(self.rt, owner=scope)
  }
  match self.entries.get(slot_id) {
    Some(prev) => prev.visible_fn.clear()
    None => ()
  }
  let gen = self.next_gen
  self.next_gen = if gen == 2147483647 { 1 } else { gen + 1 }
  self.entries.set(slot_id, {
    slot_id,
    owner_gen: gen,
    kind,
    z_order,
    corner_radius: safe_radius,
    scene_node,
    visible_fn,
  })
  self.pending_removed.remove(slot_id)
  scope.on_cleanup(() => {
    visible_fn.clear()
    ignore(self.unregister_if_gen(slot_id, gen))
  })
}

///|
fn NativeSlotRegistry::unregister_if_gen(
  self : NativeSlotRegistry,
  slot_id : Int32,
  owner_gen : Int32,
) -> Bool {
  if self.disposed || slot_id < @wire.NATIVE_SLOT_ID_MIN {
    return false
  }
  match self.entries.get(slot_id) {
    Some(entry) if entry.owner_gen == owner_gen => {
      entry.visible_fn.clear()
      self.entries.remove(slot_id)
      if self.published_snapshots.contains(slot_id) {
        self.pending_removed.set(slot_id, ())
      }
      true
    }
    _ => false
  }
}

///|
fn NativeSlotRegistry::live_count(self : NativeSlotRegistry) -> Int32 {
  self.entries.length()
}

///|
/// Returns `true` iff `slot_id` is registered, live, effectively visible in the
/// scene graph, and its optional `visible` predicate (evaluated untracked) holds.
fn NativeSlotRegistry::is_slot_focusable(
  self : NativeSlotRegistry,
  slot_id : Int32,
  scene : @locus.SceneGraph,
) -> Bool {
  if self.disposed || slot_id < @wire.NATIVE_SLOT_ID_MIN {
    return false
  }
  match self.entries.get(slot_id) {
    None => false
    Some(entry) => {
      if !scene.contains(entry.scene_node) ||
        !scene.is_effectively_visible(entry.scene_node) {
        return false
      }
      match entry.visible_fn.get() {
        Some(f) => @delta.untrack(self.rt, () => f())
        None => true
      }
    }
  }
}

///|
fn NativeSlotRegistry::is_clean(self : NativeSlotRegistry) -> Bool {
  self.entries.is_empty() &&
  self.published_snapshots.is_empty() &&
  self.pending_removed.is_empty()
}

///|
fn NativeSlotRegistry::request_full_reset(self : NativeSlotRegistry) -> Unit {
  if !self.disposed {
    self.needs_full_reset = true
  }
}

///|
fn compute_native_slot_record(
  entry : RegisteredNativeSlot,
  scene : @locus.SceneGraph,
) -> @wire.NativeSlotRecordWire {
  let scene_vis = scene.contains(entry.scene_node) &&
    scene.is_effectively_visible(entry.scene_node)
  let world_rect = match scene.rect(entry.scene_node) {
    Some(local_r) =>
      match
        scene.local_to_world_rect(
          entry.scene_node,
          @locus.Rect::new(0.0, 0.0, local_r.width(), local_r.height()),
        ) {
        Some(wr) => sanitize_slot_rect(wr)
        None => @locus.Rect::new(0.0, 0.0, 0.0, 0.0)
      }
    None => @locus.Rect::new(0.0, 0.0, 0.0, 0.0)
  }
  let (has_clip, clip_x, clip_y, clip_w, clip_h, non_empty_area) = match
    scene.ancestor_clip_world_aabb(entry.scene_node) {
    None =>
      (
        false,
        0.0,
        0.0,
        0.0,
        0.0,
        world_rect.width() > 0.0 && world_rect.height() > 0.0,
      )
    Some(anc_raw) => {
      let anc = sanitize_slot_rect(anc_raw)
      if anc.width() <= 0.0 ||
        anc.height() <= 0.0 ||
        world_rect.width() <= 0.0 ||
        world_rect.height() <= 0.0 {
        (true, 0.0, 0.0, 0.0, 0.0, false)
      } else {
        let wx0 = world_rect.x()
        let wy0 = world_rect.y()
        let wx1 = wx0 + world_rect.width()
        let wy1 = wy0 + world_rect.height()
        let ax0 = anc.x()
        let ay0 = anc.y()
        let ax1 = ax0 + anc.width()
        let ay1 = ay0 + anc.height()
        let ix0 = if wx0 > ax0 { wx0 } else { ax0 }
        let iy0 = if wy0 > ay0 { wy0 } else { ay0 }
        let ix1 = if wx1 < ax1 { wx1 } else { ax1 }
        let iy1 = if wy1 < ay1 { wy1 } else { ay1 }
        let iw = ix1 - ix0
        let ih = iy1 - iy0
        if iw <= 0.0 || ih <= 0.0 || iw.is_nan() || ih.is_nan() {
          (true, 0.0, 0.0, 0.0, 0.0, false)
        } else {
          (
            true,
            sanitize_slot_coord(ix0),
            sanitize_slot_coord(iy0),
            sanitize_slot_non_neg(iw),
            sanitize_slot_non_neg(ih),
            true,
          )
        }
      }
    }
  }
  let user_visible = match entry.visible_fn.get() {
    Some(f) => f()
    None => true
  }
  let effective_visible = scene_vis && user_visible && non_empty_area
  @wire.NativeSlotRecordWire::new(
    slot_id=entry.slot_id,
    kind=entry.kind.to_tag(),
    z_order=entry.z_order,
    visible=effective_visible,
    has_clip~,
    x=world_rect.x(),
    y=world_rect.y(),
    width=world_rect.width(),
    height=world_rect.height(),
    clip_x~,
    clip_y~,
    clip_width=clip_w,
    clip_height=clip_h,
    corner_radius=entry.corner_radius,
  )
}

///|
fn NativeSlotRegistry::sync(
  self : NativeSlotRegistry,
  scene~ : @locus.SceneGraph,
) -> @wire.NativeSlotUpdateWire? {
  if self.disposed {
    return None
  }
  if self.needs_full_reset {
    self.needs_full_reset = false
    self.pending_removed.clear()
    self.published_snapshots.clear()
    let ids : Array[Int32] = []
    self.entries.each((id, _) => ids.push(id))
    ids.sort_by((a, b) => if a < b { -1 } else if a > b { 1 } else { 0 })
    let upserts : Array[@wire.NativeSlotRecordWire] = Array(
      capacity=ids.length(),
    )
    for id in ids {
      match self.entries.get(id) {
        Some(entry) => {
          let rec = compute_native_slot_record(entry, scene)
          self.published_snapshots.set(id, rec)
          upserts.push(rec)
        }
        None => ()
      }
    }
    self.seq = self.seq + 1
    return Some(
      @wire.NativeSlotUpdateWire::new(
        seq=self.seq,
        full_reset=true,
        removed_ids=[],
        upserts~,
      ),
    )
  }
  let removed_ids : Array[Int32] = []
  self.pending_removed.each((id, _) => {
    if !self.entries.contains(id) {
      removed_ids.push(id)
    }
  })
  removed_ids.sort_by((a, b) => if a < b { -1 } else if a > b { 1 } else { 0 })
  for id in removed_ids {
    self.published_snapshots.remove(id)
  }
  self.pending_removed.clear()

  let live_ids : Array[Int32] = []
  self.entries.each((id, _) => live_ids.push(id))
  live_ids.sort_by((a, b) => if a < b { -1 } else if a > b { 1 } else { 0 })
  let upserts : Array[@wire.NativeSlotRecordWire] = []
  for id in live_ids {
    match self.entries.get(id) {
      Some(entry) => {
        let rec = compute_native_slot_record(entry, scene)
        let changed = match self.published_snapshots.get(id) {
          None => true
          Some(prev) => !slot_record_approx_eq(prev, rec)
        }
        if changed {
          self.published_snapshots.set(id, rec)
          upserts.push(rec)
        }
      }
      None => ()
    }
  }
  if removed_ids.is_empty() && upserts.is_empty() {
    return None
  }
  self.seq = self.seq + 1
  Some(
    @wire.NativeSlotUpdateWire::new(
      seq=self.seq,
      full_reset=false,
      removed_ids~,
      upserts~,
    ),
  )
}

///|
fn NativeSlotRegistry::dispose(self : NativeSlotRegistry) -> Unit {
  self.entries.each((_, entry) => entry.visible_fn.clear())
  self.entries.clear()
  self.published_snapshots.clear()
  self.pending_removed.clear()
  self.needs_full_reset = false
  self.disposed = true
}

///|
fn NativeSlotRegistry::dispose_reset_update(
  self : NativeSlotRegistry,
) -> @wire.NativeSlotUpdateWire {
  self.dispose()
  self.seq = self.seq + 1
  @wire.NativeSlotUpdateWire::new(
    seq=self.seq,
    full_reset=true,
    removed_ids=[],
    upserts=[],
  )
}

///|
fn apply_native_slot_update_to_mirror(
  mirror : Map[Int32, @wire.NativeSlotRecordWire],
  update : @wire.NativeSlotUpdateWire,
) -> Unit {
  if update.is_full_reset() {
    mirror.clear()
  }
  for rid in update.removed_ids {
    mirror.remove(rid)
  }
  for rec in update.upserts {
    mirror.set(rec.slot_id, rec)
  }
}

///|
/// Declares a Run-Once native child surface slot (`ExternalView` or `VideoSurface`)
/// participating in standard `@layout` Flexbox/Grid layout (`D-02`, `R-02`).
///
/// Each frame after layout & `@locus.SceneGraph` flush, the coordinator computes
/// the slot's logical world rectangle via `SceneGraph::local_to_world_rect` and
/// its ancestor clip intersection via `SceneGraph::ancestor_clip_world_aabb`,
/// emitting incremental `"PRMS"` v1 updates when geometry, clipping, or effective
/// visibility changes. Disposing the returned box's `OwnerScope` clears `visible`
/// and schedules slot removal on the next `"PRMS"` sync.
pub fn native_slot(
  ctx : ViewCtx,
  slot_id~ : Int32,
  kind~ : NativeSlotKind = NativeSlotKind::ExternalView,
  z_order~ : Int32 = 0,
  corner_radius~ : Double = 0.0,
  visible? : () -> Bool,
) -> BoxBuilder {
  let builder = box(ctx)
  match builder.scope {
    Some(scope) if builder.scene_node.is_valid() =>
      ctx.core.native_slots.register(
        slot_id,
        kind,
        z_order,
        corner_radius,
        builder.scene_node,
        visible,
        scope,
      )
    _ => ()
  }
  builder
}
