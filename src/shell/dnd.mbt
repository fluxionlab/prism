///|
fn is_ascii_letter(cu : Int32) -> Bool {
  (cu >= 65 && cu <= 90) || (cu >= 97 && cu <= 122)
}

///|
fn hex_nibble(cu : Int32) -> Int32 {
  if cu >= 48 && cu <= 57 {
    cu - 48
  } else if cu >= 65 && cu <= 70 {
    cu - 65 + 10
  } else if cu >= 97 && cu <= 102 {
    cu - 97 + 10
  } else {
    -1
  }
}

///|
fn has_ascii_prefix_ci(s : String, prefix_lower : String) -> Bool {
  let plen = prefix_lower.length()
  if s.length() < plen {
    return false
  }
  for i = 0; i < plen; i = i + 1 {
    let mut cu = s.code_unit_at(i).to_int()
    if cu >= 65 && cu <= 90 {
      cu = cu + 32
    }
    if cu != prefix_lower.code_unit_at(i).to_int() {
      return false
    }
  }
  true
}

///|
fn slice_from_u16(s : String, start : Int32) -> String {
  let len = s.length()
  if start <= 0 {
    return s
  }
  if start >= len {
    return ""
  }
  let buf = StringBuilder()
  let mut i = start
  while i < len {
    let cu = s.code_unit_at(i).to_int()
    if cu >= 0xD800 && cu <= 0xDBFF && i + 1 < len {
      let lo = s.code_unit_at(i + 1).to_int()
      if lo >= 0xDC00 && lo <= 0xDFFF {
        let cp = 0x10000 + ((cu - 0xD800) << 10) + (lo - 0xDC00)
        buf.write_char(cp.unsafe_to_char())
        i = i + 2
        continue
      }
    }
    buf.write_char(cu.unsafe_to_char())
    i = i + 1
  }
  buf.to_string()
}

///|
fn append_decoded_utf8_bytes(buf : StringBuilder, raw_bytes : Array[Int32]) -> Unit {
  let n = raw_bytes.length()
  let mut i = 0
  while i < n {
    let b0 = raw_bytes[i]
    if b0 < 0x80 {
      buf.write_char(b0.unsafe_to_char())
      i = i + 1
    } else if (b0 & 0xE0) == 0xC0 && i + 1 < n {
      let b1 = raw_bytes[i + 1]
      if (b1 & 0xC0) == 0x80 {
        let cp = ((b0 & 0x1F) << 6) | (b1 & 0x3F)
        if cp >= 0x80 {
          buf.write_char(cp.unsafe_to_char())
          i = i + 2
          continue
        }
      }
      buf.write_char(b0.unsafe_to_char())
      i = i + 1
    } else if (b0 & 0xF0) == 0xE0 && i + 2 < n {
      let b1 = raw_bytes[i + 1]
      let b2 = raw_bytes[i + 2]
      if (b1 & 0xC0) == 0x80 && (b2 & 0xC0) == 0x80 {
        let cp = ((b0 & 0x0F) << 12) | ((b1 & 0x3F) << 6) | (b2 & 0x3F)
        if cp >= 0x800 && !(cp >= 0xD800 && cp <= 0xDFFF) {
          buf.write_char(cp.unsafe_to_char())
          i = i + 3
          continue
        }
      }
      buf.write_char(b0.unsafe_to_char())
      i = i + 1
    } else if (b0 & 0xF8) == 0xF0 && i + 3 < n {
      let b1 = raw_bytes[i + 1]
      let b2 = raw_bytes[i + 2]
      let b3 = raw_bytes[i + 3]
      if (b1 & 0xC0) == 0x80 && (b2 & 0xC0) == 0x80 && (b3 & 0xC0) == 0x80 {
        let cp = ((b0 & 0x07) << 18) |
          ((b1 & 0x3F) << 12) |
          ((b2 & 0x3F) << 6) |
          (b3 & 0x3F)
        if cp >= 0x10000 && cp <= 0x10FFFF {
          buf.write_char(cp.unsafe_to_char())
          i = i + 4
          continue
        }
      }
      buf.write_char(b0.unsafe_to_char())
      i = i + 1
    } else {
      buf.write_char(b0.unsafe_to_char())
      i = i + 1
    }
  }
}

///|
fn percent_decode_uri_path(s : String) -> String {
  let len = s.length()
  let mut has_pct = false
  for i = 0; i < len; i = i + 1 {
    if s.code_unit_at(i).to_int() == 37 {
      has_pct = true
      break
    }
  }
  if !has_pct {
    return s
  }
  let buf = StringBuilder()
  let pct_bytes : Array[Int32] = []
  let mut i = 0
  while i < len {
    let cu = s.code_unit_at(i).to_int()
    if cu == 37 && i + 2 < len {
      let hi = hex_nibble(s.code_unit_at(i + 1).to_int())
      let lo = hex_nibble(s.code_unit_at(i + 2).to_int())
      if hi >= 0 && lo >= 0 {
        pct_bytes.push((hi << 4) | lo)
        i = i + 3
        continue
      }
    }
    if !pct_bytes.is_empty() {
      append_decoded_utf8_bytes(buf, pct_bytes)
      pct_bytes.clear()
    }
    if cu >= 0xD800 && cu <= 0xDBFF && i + 1 < len {
      let lo = s.code_unit_at(i + 1).to_int()
      if lo >= 0xDC00 && lo <= 0xDFFF {
        let cp = 0x10000 + ((cu - 0xD800) << 10) + (lo - 0xDC00)
        buf.write_char(cp.unsafe_to_char())
        i = i + 2
        continue
      }
    }
    buf.write_char(cu.unsafe_to_char())
    i = i + 1
  }
  if !pct_bytes.is_empty() {
    append_decoded_utf8_bytes(buf, pct_bytes)
  }
  buf.to_string()
}

///|
fn is_path_slash(cu : Int32) -> Bool {
  cu == 47 || cu == 92
}

///|
fn has_slash_after_host(s : String) -> Bool {
  let len = s.length()
  for i = 1; i < len; i = i + 1 {
    if is_path_slash(s.code_unit_at(i).to_int()) {
      return true
    }
  }
  false
}

///|
/// Deterministically normalizes a single local filesystem path:
/// - Strips `file://` (and optional `localhost`) URI prefix and percent-decodes URI bytes,
/// - Unifies backslashes (`\`) to forward slashes (`/`),
/// - Collapses redundant consecutive slashes (preserving Windows `\\server\share`,
///   `file://server/share`, and `file:////server/share` UNC prefixes),
/// - Strips trailing non-root slashes (preserving `/` and `C:/`),
/// - Losslessly preserves Chinese characters and UTF-16 Emoji surrogate pairs.
pub fn normalize_local_path(raw : String) -> String {
  if raw.length() == 0 {
    return ""
  }
  let mut from_file_uri = false
  let mut is_uri_host_unc = false
  let mut is_uri_slash_unc = false
  let mut work = raw
  if has_ascii_prefix_ci(work, "file://") {
    from_file_uri = true
    work = slice_from_u16(work, 7)
    let mut is_localhost = false
    if has_ascii_prefix_ci(work, "localhost/") ||
      has_ascii_prefix_ci(work, "localhost\\") {
      work = slice_from_u16(work, 9)
      is_localhost = true
    }
    if !is_localhost && work.length() >= 3 {
      let c0 = work.code_unit_at(0).to_int()
      let c1 = work.code_unit_at(1).to_int()
      let c2 = work.code_unit_at(2).to_int()
      if is_path_slash(c0) && is_path_slash(c1) && !is_path_slash(c2) {
        is_uri_slash_unc = true
      } else if !is_path_slash(c0) &&
        !(is_ascii_letter(c0) && c1 == 58) &&
        has_slash_after_host(work) {
        is_uri_host_unc = true
      }
    }
    work = percent_decode_uri_path(work)
  }
  // Detect Windows UNC prefix (`\\server\...`) prior to backslash replacement.
  let is_backslash_unc = !from_file_uri &&
    work.length() >= 3 &&
    work.code_unit_at(0).to_int() == 92 &&
    work.code_unit_at(1).to_int() == 92 &&
    work.code_unit_at(2).to_int() != 92 &&
    work.code_unit_at(2).to_int() != 47
  // Replace `\` -> `/` and collapse consecutive `/` while preserving surrogate pairs.
  let buf = StringBuilder()
  let mut prev_slash = false
  let wlen = work.length()
  let mut i = 0
  if is_backslash_unc || is_uri_slash_unc {
    buf.write_char('/')
    buf.write_char('/')
    prev_slash = true
    i = 2
  } else if is_uri_host_unc {
    buf.write_char('/')
    buf.write_char('/')
    prev_slash = true
    i = 0
  }
  while i < wlen {
    let cu = work.code_unit_at(i).to_int()
    if cu == 92 || cu == 47 {
      if !prev_slash {
        buf.write_char('/')
        prev_slash = true
      }
      i = i + 1
      continue
    }
    prev_slash = false
    if cu >= 0xD800 && cu <= 0xDBFF && i + 1 < wlen {
      let lo = work.code_unit_at(i + 1).to_int()
      if lo >= 0xDC00 && lo <= 0xDFFF {
        let cp = 0x10000 + ((cu - 0xD800) << 10) + (lo - 0xDC00)
        buf.write_char(cp.unsafe_to_char())
        i = i + 2
        continue
      }
    }
    buf.write_char(cu.unsafe_to_char())
    i = i + 1
  }
  let mut collapsed = buf.to_string()
  // Strip leading `/` before Windows drive letter in `file:///C:/...`
  if from_file_uri &&
    !is_uri_slash_unc &&
    !is_uri_host_unc &&
    collapsed.length() >= 3 &&
    collapsed.code_unit_at(0).to_int() == 47 &&
    is_ascii_letter(collapsed.code_unit_at(1).to_int()) &&
    collapsed.code_unit_at(2).to_int() == 58 {
    collapsed = slice_from_u16(collapsed, 1)
  }
  // Strip trailing `/` unless path is POSIX root `/` or Windows drive root `C:/`.
  let clen = collapsed.length()
  if clen > 1 && collapsed.code_unit_at(clen - 1).to_int() == 47 {
    let is_win_drive_root = clen == 3 &&
      is_ascii_letter(collapsed.code_unit_at(0).to_int()) &&
      collapsed.code_unit_at(1).to_int() == 58
    if !is_win_drive_root {
      let trimmed = StringBuilder()
      let mut j = 0
      while j < clen - 1 {
        let cu = collapsed.code_unit_at(j).to_int()
        if cu >= 0xD800 && cu <= 0xDBFF && j + 1 < clen - 1 {
          let lo = collapsed.code_unit_at(j + 1).to_int()
          if lo >= 0xDC00 && lo <= 0xDFFF {
            let cp = 0x10000 + ((cu - 0xD800) << 10) + (lo - 0xDC00)
            trimmed.write_char(cp.unsafe_to_char())
            j = j + 2
            continue
          }
        }
        trimmed.write_char(cu.unsafe_to_char())
        j = j + 1
      }
      collapsed = trimmed.to_string()
    }
  }
  collapsed
}

///|
/// Deterministically normalizes an array of local filesystem paths.
pub fn normalize_local_paths(paths : Array[String]) -> Array[String] {
  let out : Array[String] = Array(capacity=paths.length())
  for p in paths {
    out.push(normalize_local_path(p))
  }
  out
}

///|
priv struct DropTargetEntry {
  scene_node : @locus.SceneNodeId
  accepts_data_mask : Int32
  default_effect : DropEffect
  on_enter : ((DragEvent) -> Unit)?
  on_over : ((DragEvent) -> DropEffect)?
  on_leave : ((DragEvent) -> Unit)?
  on_drop : ((DragEvent) -> DropEffect)?
  mut scope_id : @delta.ScopeId?
}

///|
priv struct ActiveTargetStep {
  target_id : DropTargetId
  scene_node : @locus.SceneNodeId
  local_pos : @locus.Vec2
}

///|
fn clamp_drop_effect(effect : DropEffect, allowed_mask : Int32) -> DropEffect {
  let clean_mask = allowed_mask & @wire.DROP_EFFECT_VALID_MASK
  if effect != DropEffect::None && effect.is_allowed(clean_mask) {
    effect
  } else {
    DropEffect::None
  }
}

///|
/// Clip- and scroll-aware OS drag-and-drop router backed directly by
/// `@locus.hit_test` with LCA `DragLeave`/`DragEnter` diffing, leaf-to-root
/// `DragOver`/`Drop` effect arbitration, modal isolation, and `@delta.OwnerScope`
/// automatic target unregistration.
pub struct DropRouter {
  priv rt : @delta.Runtime
  priv mut next_target_id : Int32
  priv targets : Map[Int32, DropTargetEntry]
  priv scene_to_target : Map[@locus.SceneNodeId, DropTargetId]
  priv mut active_chain : Array[ActiveTargetStep]
  priv mut drag_active : Bool
  priv mut current_effect : DropEffect
  priv mut active_target_id : DropTargetId
  priv mut last_drop_accepted : Bool
  priv mut last_drop_effect : DropEffect
  priv mut last_drop_target_id : DropTargetId
  priv mut last_dropped_text : String
  priv mut last_dropped_paths : Array[String]
  priv mut last_world_pos : @locus.Vec2
  priv mut last_allowed_effects : Int32
  priv mut last_payload : DragPayload
  priv mut active_child_scopes : Int32
  priv mut disposed : Bool
}

///|
/// Creates a new `DropRouter` bound to `@delta.Runtime`.
pub fn DropRouter::new(rt : @delta.Runtime) -> DropRouter {
  {
    rt,
    next_target_id: 1,
    targets: Map([]),
    scene_to_target: Map([]),
    active_chain: [],
    drag_active: false,
    current_effect: DropEffect::None,
    active_target_id: DropTargetId::none(),
    last_drop_accepted: false,
    last_drop_effect: DropEffect::None,
    last_drop_target_id: DropTargetId::none(),
    last_dropped_text: "",
    last_dropped_paths: [],
    last_world_pos: @locus.Vec2::zero(),
    last_allowed_effects: @wire.DROP_EFFECT_NONE,
    last_payload: DragPayload::empty(),
    active_child_scopes: 0,
    disposed: false,
  }
}

///|
/// Returns `true` when `dispose()` has been called.
pub fn DropRouter::is_disposed(self : DropRouter) -> Bool {
  self.disposed
}

///|
/// Returns `true` iff `id` is currently registered and alive.
pub fn DropRouter::is_alive(self : DropRouter, id : DropTargetId) -> Bool {
  !self.disposed && id.is_valid() && self.targets.contains(id.raw)
}

///|
/// Returns the number of live registered drop targets.
pub fn DropRouter::target_count(self : DropRouter) -> Int32 {
  self.targets.length()
}

///|
/// Looks up the live `DropTargetId` registered on `scene_node`, if any.
pub fn DropRouter::find_by_scene_node(
  self : DropRouter,
  scene_node : @locus.SceneNodeId,
) -> DropTargetId? {
  if self.disposed {
    None
  } else {
    self.scene_to_target.get(scene_node)
  }
}

///|
/// Returns the current ordered active drop target chain (root-to-leaf).
pub fn DropRouter::active_targets(self : DropRouter) -> Array[DropTargetId] {
  let out : Array[DropTargetId] = Array(capacity=self.active_chain.length())
  for step in self.active_chain {
    out.push(step.target_id)
  }
  out
}

///|
/// Returns a non-reentrant snapshot of current drag feedback and last completed drop.
pub fn DropRouter::query_drag_feedback(self : DropRouter) -> DragFeedback {
  {
    drag_active: self.drag_active,
    drop_effect: self.current_effect,
    active_target_id: self.active_target_id,
    last_drop_accepted: self.last_drop_accepted,
    last_drop_effect: self.last_drop_effect,
    last_drop_target_id: self.last_drop_target_id,
    last_dropped_text: self.last_dropped_text,
    last_dropped_paths: self.last_dropped_paths.copy(),
  }
}

///|
/// Registers `scene_node` as a drop target with optional lifecycle callbacks and
/// `@delta.OwnerScope` automatic cleanup. Returns `DropTargetId::none()` if
/// disposed, `scene_node` is already registered, or `scope` is dead/foreign/`DISPOSING`.
pub fn DropRouter::register_target(
  self : DropRouter,
  scene_node : @locus.SceneNodeId,
  accepts_data_mask? : Int32 = @wire.DRAG_DATA_VALID_MASK,
  default_effect? : DropEffect = DropEffect::Copy,
  on_enter? : (DragEvent) -> Unit,
  on_over? : (DragEvent) -> DropEffect,
  on_leave? : (DragEvent) -> Unit,
  on_drop? : (DragEvent) -> DropEffect,
  scope? : @delta.OwnerScope,
) -> DropTargetId {
  if self.disposed || self.scene_to_target.contains(scene_node) {
    return DropTargetId::none()
  }
  let child_scope : @delta.OwnerScope? = match scope {
    Some(owner) =>
      match self.rt.try_create_child_scope(owner~) {
        Some(cs) => Some(cs)
        None => return DropTargetId::none()
      }
    None => None
  }
  let id : DropTargetId = { raw: self.next_target_id }
  self.next_target_id = self.next_target_id + 1
  let scope_id = match child_scope {
    Some(cs) => Some(cs.id())
    None => None
  }
  let entry : DropTargetEntry = {
    scene_node,
    accepts_data_mask: accepts_data_mask & @wire.DRAG_DATA_VALID_MASK,
    default_effect,
    on_enter,
    on_over,
    on_leave,
    on_drop,
    scope_id,
  }
  self.targets[id.raw] = entry
  self.scene_to_target[scene_node] = id
  match child_scope {
    Some(cs) => {
      self.active_child_scopes = self.active_child_scopes + 1
      cs.on_cleanup(() => {
        if !self.disposed && self.active_child_scopes > 0 {
          self.active_child_scopes = self.active_child_scopes - 1
        }
        ignore(self.unregister_target_internal(id, true))
      })
    }
    None => ()
  }
  id
}

///|
fn DropRouter::unregister_target_internal(
  self : DropRouter,
  id : DropTargetId,
  from_cleanup : Bool,
) -> Bool {
  if self.disposed {
    return false
  }
  let entry = match self.targets.get(id.raw) {
    Some(e) => e
    None => return false
  }
  self.targets.remove(id.raw)
  self.scene_to_target.remove(entry.scene_node)
  let next_chain : Array[ActiveTargetStep] = []
  for step in self.active_chain {
    if step.target_id != id {
      next_chain.push(step)
    }
  }
  self.active_chain = next_chain
  if self.active_target_id == id {
    self.active_target_id = DropTargetId::none()
    self.current_effect = DropEffect::None
  }
  match entry.scope_id {
    Some(sid) => {
      entry.scope_id = None
      if !from_cleanup && self.rt.is_scope_alive(sid) {
        self.rt.dispose_scope(sid)
      }
    }
    None => ()
  }
  true
}

///|
/// Unregisters drop target `id`, removing any active hover entry and disposing
/// its attached child scope.
pub fn DropRouter::unregister_target(
  self : DropRouter,
  id : DropTargetId,
) -> Bool {
  self.unregister_target_internal(id, false)
}

///|
fn DropRouter::resolve_hit_chain(
  self : DropRouter,
  scene : @locus.SceneGraph,
  world_pos : @locus.Vec2,
  modal_active : Bool,
  modal_root : @locus.SceneNodeId?,
) -> Array[ActiveTargetStep] {
  if !world_pos.is_finite() {
    return []
  }
  let hit = match @locus.hit_test(scene, world_pos) {
    Some(h) => h
    None => return []
  }
  let path = hit.path()
  let path_len = path.length()
  let mut start_idx : Int32 = 0
  if modal_active {
    match modal_root {
      Some(mroot) => {
        let mut found_idx : Int32 = -1
        for i = 0; i < path_len; i = i + 1 {
          if path[i].node() == mroot {
            found_idx = i
            break
          }
        }
        if found_idx < 0 {
          return []
        }
        start_idx = found_idx
      }
      None => return []
    }
  }
  let chain : Array[ActiveTargetStep] = []
  for i = start_idx; i < path_len; i = i + 1 {
    let step = path[i]
    let sid = step.node()
    match self.scene_to_target.get(sid) {
      Some(tid) =>
        chain.push({
          target_id: tid,
          scene_node: sid,
          local_pos: step.local_pos(),
        })
      None => ()
    }
  }
  chain
}

///|
fn DropRouter::reconcile_chain(
  self : DropRouter,
  new_chain : Array[ActiveTargetStep],
  world_pos : @locus.Vec2,
  allowed_effects : Int32,
  modifiers : Int32,
  payload : DragPayload,
) -> Unit {
  let old_chain = self.active_chain
  let old_len = old_chain.length()
  let new_len = new_chain.length()
  let min_len = if old_len < new_len { old_len } else { new_len }
  let mut lca_len : Int32 = 0
  while lca_len < min_len &&
        old_chain[lca_len].target_id == new_chain[lca_len].target_id {
    lca_len = lca_len + 1
  }
  self.active_chain = new_chain
  // 1. Dispatch DragLeave in reverse (leaf-to-LCA) order for exited targets
  let mut i = old_len - 1
  while i >= lca_len {
    let step = old_chain[i]
    match self.targets.get(step.target_id.raw) {
      Some(entry) =>
        match entry.on_leave {
          Some(cb) =>
            cb({
              phase: DragPhase::Leave,
              target_id: step.target_id,
              scene_node: step.scene_node,
              world_pos,
              local_pos: step.local_pos,
              allowed_effects,
              modifiers,
              payload,
            })
          None => ()
        }
      None => ()
    }
    i = i - 1
  }
  // 2. Dispatch DragEnter in forward (LCA-to-leaf) order for newly entered targets
  for j = lca_len; j < new_len; j = j + 1 {
    let step = new_chain[j]
    match self.targets.get(step.target_id.raw) {
      Some(entry) =>
        match entry.on_enter {
          Some(cb) =>
            cb({
              phase: DragPhase::Enter,
              target_id: step.target_id,
              scene_node: step.scene_node,
              world_pos,
              local_pos: step.local_pos,
              allowed_effects,
              modifiers,
              payload,
            })
          None => ()
        }
      None => ()
    }
  }
}

///|
fn DropRouter::eval_target_over(
  entry : DropTargetEntry,
  ev : DragEvent,
) -> DropEffect {
  let raw_eff = match entry.on_over {
    Some(cb) => cb(ev)
    None =>
      if (ev.payload.data_kind & entry.accepts_data_mask) != 0 {
        entry.default_effect
      } else {
        DropEffect::None
      }
  }
  clamp_drop_effect(raw_eff, ev.allowed_effects)
}

///|
fn DropRouter::arbitrate_over(
  self : DropRouter,
  world_pos : @locus.Vec2,
  allowed_effects : Int32,
  modifiers : Int32,
  payload : DragPayload,
) -> (DropEffect, DropTargetId) {
  let chain = self.active_chain.copy()
  let mut i = chain.length() - 1
  while i >= 0 {
    let step = chain[i]
    match self.targets.get(step.target_id.raw) {
      Some(entry) => {
        let eff = DropRouter::eval_target_over(entry, {
          phase: DragPhase::Over,
          target_id: step.target_id,
          scene_node: step.scene_node,
          world_pos,
          local_pos: step.local_pos,
          allowed_effects,
          modifiers,
          payload,
        })
        if eff != DropEffect::None {
          return (eff, step.target_id)
        }
      }
      None => ()
    }
    i = i - 1
  }
  (DropEffect::None, DropTargetId::none())
}

///|
fn DropRouter::step_drag_motion(
  self : DropRouter,
  scene : @locus.SceneGraph,
  world_pos : @locus.Vec2,
  allowed_effects : Int32,
  modifiers : Int32,
  payload : DragPayload,
  modal_active : Bool,
  modal_root : @locus.SceneNodeId?,
) -> DropEffect {
  if self.disposed {
    return DropEffect::None
  }
  let clean_allowed = allowed_effects & @wire.DROP_EFFECT_VALID_MASK
  let clean_mods = modifiers & @wire.MODIFIERS_VALID_MASK
  let safe_pos = if world_pos.is_finite() {
    world_pos
  } else {
    @locus.Vec2::zero()
  }
  self.drag_active = true
  self.last_world_pos = safe_pos
  self.last_allowed_effects = clean_allowed
  self.last_payload = payload
  let new_chain = self.resolve_hit_chain(
    scene, world_pos, modal_active, modal_root,
  )
  self.reconcile_chain(new_chain, safe_pos, clean_allowed, clean_mods, payload)
  let (eff, winner) = self.arbitrate_over(
    safe_pos, clean_allowed, clean_mods, payload,
  )
  self.current_effect = eff
  self.active_target_id = winner
  eff
}

///|
/// Routes an OS `DragEnter` event via `@locus.hit_test` and LCA diffing,
/// returning the negotiated `DropEffect`.
pub fn DropRouter::handle_drag_enter(
  self : DropRouter,
  scene : @locus.SceneGraph,
  world_pos : @locus.Vec2,
  allowed_effects : Int32,
  modifiers : Int32,
  payload : DragPayload,
  modal_active? : Bool = false,
  modal_root? : @locus.SceneNodeId,
) -> DropEffect {
  self.step_drag_motion(
    scene, world_pos, allowed_effects, modifiers, payload, modal_active, modal_root,
  )
}

///|
/// Routes an OS `DragEnter` event using raw logical coordinates `(x, y)`,
/// rejecting non-finite coordinates (`NaN` / `±Infinity`) cleanly by clearing
/// active targets and returning `DropEffect::None`.
pub fn DropRouter::handle_drag_enter_xy(
  self : DropRouter,
  scene : @locus.SceneGraph,
  x : Double,
  y : Double,
  allowed_effects : Int32,
  modifiers : Int32,
  payload : DragPayload,
  modal_active? : Bool = false,
  modal_root? : @locus.SceneNodeId,
) -> DropEffect {
  match @locus.Vec2::try_new(x, y) {
    Some(pt) =>
      self.step_drag_motion(
        scene, pt, allowed_effects, modifiers, payload, modal_active, modal_root,
      )
    None => {
      self.handle_drag_leave(modifiers~)
      DropEffect::None
    }
  }
}

///|
/// Routes an OS `DragOver` event via `@locus.hit_test` and LCA diffing,
/// returning the negotiated `DropEffect`.
pub fn DropRouter::handle_drag_over(
  self : DropRouter,
  scene : @locus.SceneGraph,
  world_pos : @locus.Vec2,
  allowed_effects : Int32,
  modifiers : Int32,
  payload : DragPayload,
  modal_active? : Bool = false,
  modal_root? : @locus.SceneNodeId,
) -> DropEffect {
  self.step_drag_motion(
    scene, world_pos, allowed_effects, modifiers, payload, modal_active, modal_root,
  )
}

///|
/// Routes an OS `DragOver` event using raw logical coordinates `(x, y)`,
/// rejecting non-finite coordinates (`NaN` / `±Infinity`) cleanly by firing
/// reverse `DragLeave` and returning `DropEffect::None`.
pub fn DropRouter::handle_drag_over_xy(
  self : DropRouter,
  scene : @locus.SceneGraph,
  x : Double,
  y : Double,
  allowed_effects : Int32,
  modifiers : Int32,
  payload : DragPayload,
  modal_active? : Bool = false,
  modal_root? : @locus.SceneNodeId,
) -> DropEffect {
  match @locus.Vec2::try_new(x, y) {
    Some(pt) =>
      self.step_drag_motion(
        scene, pt, allowed_effects, modifiers, payload, modal_active, modal_root,
      )
    None => {
      self.handle_drag_leave(modifiers~)
      DropEffect::None
    }
  }
}

///|
/// Routes an OS `DragLeave` event, firing `on_leave` in reverse (leaf-to-root)
/// order across all currently entered targets and clearing active drag state.
pub fn DropRouter::handle_drag_leave(
  self : DropRouter,
  modifiers? : Int32 = 0,
  world_pos? : @locus.Vec2,
) -> Unit {
  if self.disposed {
    return
  }
  let pos = match world_pos {
    Some(p) if p.is_finite() => p
    _ => self.last_world_pos
  }
  let clean_mods = modifiers & @wire.MODIFIERS_VALID_MASK
  let old_chain = self.active_chain
  let leave_payload = self.last_payload
  let leave_allowed = self.last_allowed_effects
  self.active_chain = []
  self.drag_active = false
  self.current_effect = DropEffect::None
  self.active_target_id = DropTargetId::none()
  self.last_payload = DragPayload::empty()
  self.last_allowed_effects = @wire.DROP_EFFECT_NONE
  let mut i = old_chain.length() - 1
  while i >= 0 {
    let step = old_chain[i]
    match self.targets.get(step.target_id.raw) {
      Some(entry) =>
        match entry.on_leave {
          Some(cb) =>
            cb({
              phase: DragPhase::Leave,
              target_id: step.target_id,
              scene_node: step.scene_node,
              world_pos: pos,
              local_pos: step.local_pos,
              allowed_effects: leave_allowed,
              modifiers: clean_mods,
              payload: leave_payload,
            })
          None => ()
        }
      None => ()
    }
    i = i - 1
  }
}

///|
/// Routes an OS `Drop` event via `@locus.hit_test`, reconciles LCA enter/leave,
/// arbitrates leaf-to-root drop acceptance, records `DragFeedback`, and clears
/// active hover states via reverse `DragLeave`.
pub fn DropRouter::handle_drag_drop(
  self : DropRouter,
  scene : @locus.SceneGraph,
  world_pos : @locus.Vec2,
  allowed_effects : Int32,
  modifiers : Int32,
  payload : DragPayload,
  modal_active? : Bool = false,
  modal_root? : @locus.SceneNodeId,
) -> DropEffect {
  if self.disposed {
    return DropEffect::None
  }
  let clean_allowed = allowed_effects & @wire.DROP_EFFECT_VALID_MASK
  let clean_mods = modifiers & @wire.MODIFIERS_VALID_MASK
  let safe_pos = if world_pos.is_finite() {
    world_pos
  } else {
    @locus.Vec2::zero()
  }
  self.last_world_pos = safe_pos
  self.last_allowed_effects = clean_allowed
  self.last_payload = payload
  let new_chain = self.resolve_hit_chain(
    scene, world_pos, modal_active, modal_root,
  )
  self.reconcile_chain(new_chain, safe_pos, clean_allowed, clean_mods, payload)
  // Leaf-to-root Drop arbitration
  let mut accepted_eff = DropEffect::None
  let mut accepted_target = DropTargetId::none()
  let chain = self.active_chain.copy()
  let mut i = chain.length() - 1
  while i >= 0 {
    let step = chain[i]
    match self.targets.get(step.target_id.raw) {
      Some(entry) => {
        let ev : DragEvent = {
          phase: DragPhase::Drop,
          target_id: step.target_id,
          scene_node: step.scene_node,
          world_pos: safe_pos,
          local_pos: step.local_pos,
          allowed_effects: clean_allowed,
          modifiers: clean_mods,
          payload,
        }
        let raw_eff = match entry.on_drop {
          Some(cb) => cb(ev)
          None => DropRouter::eval_target_over(entry, ev)
        }
        let eff = clamp_drop_effect(raw_eff, clean_allowed)
        if eff != DropEffect::None {
          accepted_eff = eff
          accepted_target = step.target_id
          break
        }
      }
      None => ()
    }
    i = i - 1
  }
  self.last_drop_accepted = accepted_eff != DropEffect::None
  self.last_drop_effect = accepted_eff
  self.last_drop_target_id = accepted_target
  if self.last_drop_accepted {
    self.last_dropped_text = payload.text
    self.last_dropped_paths = payload.paths.copy()
  } else {
    self.last_dropped_text = ""
    self.last_dropped_paths = []
  }
  // Clear active hover states immediately after drop completes
  self.handle_drag_leave(modifiers=clean_mods, world_pos=safe_pos)
  accepted_eff
}

///|
/// Routes an OS `Drop` event using raw logical coordinates `(x, y)`, rejecting
/// non-finite coordinates cleanly without accepting the drop.
pub fn DropRouter::handle_drag_drop_xy(
  self : DropRouter,
  scene : @locus.SceneGraph,
  x : Double,
  y : Double,
  allowed_effects : Int32,
  modifiers : Int32,
  payload : DragPayload,
  modal_active? : Bool = false,
  modal_root? : @locus.SceneNodeId,
) -> DropEffect {
  match @locus.Vec2::try_new(x, y) {
    Some(pt) =>
      self.handle_drag_drop(
        scene, pt, allowed_effects, modifiers, payload, modal_active~, modal_root?,
      )
    None => {
      self.last_drop_accepted = false
      self.last_drop_effect = DropEffect::None
      self.last_drop_target_id = DropTargetId::none()
      self.last_dropped_text = ""
      self.last_dropped_paths = []
      self.handle_drag_leave(modifiers~)
      DropEffect::None
    }
  }
}

///|
/// Returns retained lifecycle diagnostics for `DropRouter`.
pub fn DropRouter::diagnostics(self : DropRouter) -> DropDiagnostics {
  {
    active_targets: self.targets.length(),
    active_child_scopes: self.active_child_scopes,
    active_chain_len: self.active_chain.length(),
    drag_active: self.drag_active,
    disposed: self.disposed,
  }
}

///|
/// Disposes `DropRouter`, cleaning up all registered targets, child scopes, and
/// active drag state so `diagnostics().is_clean() == true`.
pub fn DropRouter::dispose(self : DropRouter) -> Unit {
  if self.disposed {
    return
  }
  let scopes_to_dispose : Array[@delta.ScopeId] = []
  for _, entry in self.targets {
    match entry.scope_id {
      Some(sid) => {
        entry.scope_id = None
        scopes_to_dispose.push(sid)
      }
      None => ()
    }
  }
  self.disposed = true
  self.targets.clear()
  self.scene_to_target.clear()
  self.active_chain = []
  self.drag_active = false
  self.current_effect = DropEffect::None
  self.active_target_id = DropTargetId::none()
  self.last_drop_accepted = false
  self.last_drop_effect = DropEffect::None
  self.last_drop_target_id = DropTargetId::none()
  self.last_dropped_text = ""
  self.last_dropped_paths = []
  self.last_payload = DragPayload::empty()
  self.active_child_scopes = 0
  for sid in scopes_to_dispose {
    if self.rt.is_scope_alive(sid) {
      self.rt.dispose_scope(sid)
    }
  }
}
