///|
/// Structured error returned by MoonBit image pool registration, update, and
/// validation APIs across `ViewCtx`, `AppSession`, `DesktopRuntime`, `DesktopApp`,
/// and virtual hosts.
#derive(Eq, Debug)
pub(all) enum ImageError {
  SessionDisposed
  InvalidImageId(Int32)
  DuplicateImageId(Int32)
  UnknownImageId(Int32)
  InvalidDimensions(width~ : Int32, height~ : Int32)
  InvalidStride(width~ : Int32, stride~ : Int32)
  InsufficientPixelData(required~ : Int32, actual~ : Int32)
  PayloadTooLarge(actual~ : Int32, max~ : Int32)
  EmptyEncodedData
  UnsupportedEncodedFormat
  EmptyFilePath
  InvalidFilePath
  PoolExhausted
}

///|
priv struct RegisteredImageEntry {
  owner_gen : Int32
  mut source : @wire.ImageSourceWire
}

///|
/// Window-owned incremental image resource registry (closure-free, zero Perceus
/// RC cycle risk) tracking live MoonBit image sources, host-synced IDs, and
/// pending `"PRMI"` v1 wire deltas.
priv struct ImageRegistry {
  entries : Map[Int32, RegisteredImageEntry]
  host_known_ids : Map[Int32, Unit]
  pending_upserts : Map[Int32, @wire.ImageSourceWire]
  pending_removed : Map[Int32, Unit]
  mut next_auto_id : Int32
  mut next_gen : Int32
  mut seq : Int32
  mut needs_full_reset : Bool
  mut scene_dirty_needed : Bool
  mut disposed : Bool
}

///|
fn ImageRegistry::new() -> ImageRegistry {
  {
    entries: Map([]),
    host_known_ids: Map([]),
    pending_upserts: Map([]),
    pending_removed: Map([]),
    next_auto_id: @wire.IMAGE_ID_MIN,
    next_gen: 1,
    seq: 0,
    needs_full_reset: false,
    scene_dirty_needed: false,
    disposed: false,
  }
}

///|
fn validate_image_id(id : @locus.ImageId) -> Result[Int32, ImageError] {
  let raw = id.to_raw()
  if raw < @wire.IMAGE_ID_MIN {
    Err(ImageError::InvalidImageId(raw))
  } else {
    Ok(raw)
  }
}

///|
fn validate_rgba8_source(
  width : Int32,
  height : Int32,
  stride : Int32,
  bytes : Bytes,
) -> Result[@wire.ImageSourceWire, ImageError] {
  if width < 1 ||
    height < 1 ||
    width > @wire.IMAGE_MAX_DIMENSION ||
    height > @wire.IMAGE_MAX_DIMENSION {
    return Err(ImageError::InvalidDimensions(width~, height~))
  }
  let row_bytes64 = width.to_int64() * 4L
  let tight_total64 = row_bytes64 * height.to_int64()
  let max64 = @wire.IMAGE_MAX_PAYLOAD_BYTES.to_int64()
  if tight_total64 <= 0L || tight_total64 > max64 {
    return Err(ImageError::InvalidDimensions(width~, height~))
  }
  if stride < 0 {
    return Err(ImageError::InvalidStride(width~, stride~))
  }
  let effective_stride64 = if stride == 0 {
    row_bytes64
  } else {
    stride.to_int64()
  }
  if effective_stride64 < row_bytes64 || effective_stride64 > max64 {
    return Err(ImageError::InvalidStride(width~, stride~))
  }
  let min_bytes64 = (height.to_int64() - 1L) * effective_stride64 + row_bytes64
  if min_bytes64 <= 0L || min_bytes64 > max64 {
    return Err(ImageError::InvalidStride(width~, stride~))
  }
  let actual = bytes.length()
  if actual > @wire.IMAGE_MAX_PAYLOAD_BYTES {
    return Err(
      ImageError::PayloadTooLarge(actual~, max=@wire.IMAGE_MAX_PAYLOAD_BYTES),
    )
  }
  if actual.to_int64() < min_bytes64 {
    return Err(
      ImageError::InsufficientPixelData(required=min_bytes64.to_int(), actual~),
    )
  }
  Ok(
    @wire.ImageSourceWire::Rgba8(
      width~,
      height~,
      stride=effective_stride64.to_int(),
      bytes~,
    ),
  )
}

///|
fn is_png_magic(bytes : Bytes) -> Bool {
  bytes.length() >= 8 &&
  bytes[0] == b'\x89' &&
  bytes[1] == b'\x50' &&
  bytes[2] == b'\x4E' &&
  bytes[3] == b'\x47' &&
  bytes[4] == b'\x0D' &&
  bytes[5] == b'\x0A' &&
  bytes[6] == b'\x1A' &&
  bytes[7] == b'\x0A'
}

///|
fn is_jpeg_magic(bytes : Bytes) -> Bool {
  bytes.length() >= 3 &&
  bytes[0] == b'\xFF' &&
  bytes[1] == b'\xD8' &&
  bytes[2] == b'\xFF'
}

///|
fn validate_encoded_source(
  bytes : Bytes,
) -> Result[@wire.ImageSourceWire, ImageError] {
  let len = bytes.length()
  if len == 0 {
    return Err(ImageError::EmptyEncodedData)
  }
  if len > @wire.IMAGE_MAX_PAYLOAD_BYTES {
    return Err(
      ImageError::PayloadTooLarge(actual=len, max=@wire.IMAGE_MAX_PAYLOAD_BYTES),
    )
  }
  if !is_png_magic(bytes) && !is_jpeg_magic(bytes) {
    return Err(ImageError::UnsupportedEncodedFormat)
  }
  Ok(@wire.ImageSourceWire::EncodedBytes(bytes~))
}

///|
fn validate_file_path_source(
  path : String,
) -> Result[@wire.ImageSourceWire, ImageError] {
  let len = path.length()
  if len == 0 {
    return Err(ImageError::EmptyFilePath)
  }
  if len > @wire.IMAGE_MAX_PATH_UTF16_LEN {
    return Err(ImageError::InvalidFilePath)
  }
  for i = 0; i < len; i = i + 1 {
    if path.code_unit_at(i).to_int() == 0 {
      return Err(ImageError::InvalidFilePath)
    }
  }
  Ok(@wire.ImageSourceWire::FilePath(path~))
}

///|
fn ImageRegistry::alloc_auto_id(self : ImageRegistry) -> Result[Int32, ImageError] {
  let start = self.next_auto_id
  let mut candidate = start
  while self.entries.contains(candidate) ||
        self.host_known_ids.contains(candidate) {
    candidate = if candidate == @wire.IMAGE_ID_MAX {
      @wire.IMAGE_ID_MIN
    } else {
      candidate + 1
    }
    if candidate == start {
      return Err(ImageError::PoolExhausted)
    }
  }
  self.next_auto_id = if candidate == @wire.IMAGE_ID_MAX {
    @wire.IMAGE_ID_MIN
  } else {
    candidate + 1
  }
  Ok(candidate)
}

///|
fn ImageRegistry::register_source(
  self : ImageRegistry,
  explicit_id : @locus.ImageId?,
  source : @wire.ImageSourceWire,
) -> Result[(Int32, Int32), ImageError] {
  if self.disposed {
    return Err(ImageError::SessionDisposed)
  }
  let raw_id = match explicit_id {
    Some(id) =>
      match validate_image_id(id) {
        Err(e) => return Err(e)
        Ok(raw) =>
          if self.entries.contains(raw) {
            return Err(ImageError::DuplicateImageId(raw))
          } else {
            raw
          }
      }
    None =>
      match self.alloc_auto_id() {
        Ok(raw) => raw
        Err(e) => return Err(e)
      }
  }
  let gen = self.next_gen
  self.next_gen = if gen == 2147483647 { 1 } else { gen + 1 }
  self.entries.set(raw_id, { owner_gen: gen, source })
  self.pending_removed.remove(raw_id)
  self.pending_upserts.set(raw_id, source)
  self.scene_dirty_needed = true
  Ok((raw_id, gen))
}

///|
fn ImageRegistry::update_source(
  self : ImageRegistry,
  id : @locus.ImageId,
  source : @wire.ImageSourceWire,
) -> Result[Unit, ImageError] {
  if self.disposed {
    return Err(ImageError::SessionDisposed)
  }
  let raw_id = match validate_image_id(id) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  match self.entries.get(raw_id) {
    None => Err(ImageError::UnknownImageId(raw_id))
    Some(entry) => {
      entry.source = source
      self.pending_removed.remove(raw_id)
      self.pending_upserts.set(raw_id, source)
      self.scene_dirty_needed = true
      Ok(())
    }
  }
}

///|
fn ImageRegistry::release(self : ImageRegistry, raw_id : Int32) -> Bool {
  if self.disposed || raw_id < @wire.IMAGE_ID_MIN {
    return false
  }
  if !self.entries.contains(raw_id) {
    return false
  }
  self.entries.remove(raw_id)
  self.pending_upserts.remove(raw_id)
  if self.host_known_ids.contains(raw_id) {
    self.pending_removed.set(raw_id, ())
    self.scene_dirty_needed = true
  }
  true
}

///|
fn ImageRegistry::release_if_gen(
  self : ImageRegistry,
  raw_id : Int32,
  owner_gen : Int32,
) -> Bool {
  if self.disposed || raw_id < @wire.IMAGE_ID_MIN {
    return false
  }
  match self.entries.get(raw_id) {
    Some(entry) if entry.owner_gen == owner_gen => self.release(raw_id)
    _ => false
  }
}

///|
fn ImageRegistry::contains(self : ImageRegistry, id : @locus.ImageId) -> Bool {
  let raw_id = id.to_raw()
  raw_id >= @wire.IMAGE_ID_MIN && self.entries.contains(raw_id)
}

///|
fn ImageRegistry::live_count(self : ImageRegistry) -> Int32 {
  self.entries.length()
}

///|
fn ImageRegistry::is_clean(self : ImageRegistry) -> Bool {
  self.entries.is_empty() &&
  self.host_known_ids.is_empty() &&
  self.pending_upserts.is_empty() &&
  self.pending_removed.is_empty()
}

///|
fn ImageRegistry::request_full_reset(self : ImageRegistry) -> Unit {
  if !self.disposed {
    self.needs_full_reset = true
    self.scene_dirty_needed = true
  }
}

///|
fn ImageRegistry::take_scene_dirty_needed(self : ImageRegistry) -> Bool {
  let needed = self.scene_dirty_needed
  self.scene_dirty_needed = false
  needed
}

///|
fn ImageRegistry::sync(self : ImageRegistry) -> @wire.ImageUpdateWire? {
  if self.disposed {
    return None
  }
  if self.needs_full_reset {
    self.needs_full_reset = false
    self.pending_removed.clear()
    self.pending_upserts.clear()
    self.host_known_ids.clear()
    let ids : Array[Int32] = []
    self.entries.each((id, _) => ids.push(id))
    ids.sort_by((a, b) => if a < b { -1 } else if a > b { 1 } else { 0 })
    let upserts : Array[@wire.ImageUpsertRecordWire] = Array(
      capacity=ids.length(),
    )
    for id in ids {
      match self.entries.get(id) {
        Some(entry) => {
          self.host_known_ids.set(id, ())
          upserts.push({ image_id: id, source: entry.source })
        }
        None => ()
      }
    }
    self.seq = self.seq + 1
    return Some(
      @wire.ImageUpdateWire::new(
        seq=self.seq,
        full_reset=true,
        removed_ids=[],
        upserts~,
      ),
    )
  }
  if self.pending_removed.is_empty() && self.pending_upserts.is_empty() {
    return None
  }
  let removed_ids : Array[Int32] = []
  self.pending_removed.each((id, _) => removed_ids.push(id))
  removed_ids.sort_by((a, b) => if a < b { -1 } else if a > b { 1 } else { 0 })
  for id in removed_ids {
    self.host_known_ids.remove(id)
  }
  self.pending_removed.clear()

  let upsert_ids : Array[Int32] = []
  self.pending_upserts.each((id, _) => upsert_ids.push(id))
  upsert_ids.sort_by((a, b) => if a < b { -1 } else if a > b { 1 } else { 0 })
  let upserts : Array[@wire.ImageUpsertRecordWire] = Array(
    capacity=upsert_ids.length(),
  )
  for id in upsert_ids {
    match self.pending_upserts.get(id) {
      Some(source) => {
        self.host_known_ids.set(id, ())
        upserts.push({ image_id: id, source })
      }
      None => ()
    }
  }
  self.pending_upserts.clear()
  self.seq = self.seq + 1
  Some(
    @wire.ImageUpdateWire::new(
      seq=self.seq,
      full_reset=false,
      removed_ids~,
      upserts~,
    ),
  )
}

///|
fn ImageRegistry::dispose_reset_update(
  self : ImageRegistry,
) -> @wire.ImageUpdateWire {
  let all_ids : Map[Int32, Unit] = Map([])
  self.host_known_ids.each((id, _) => all_ids.set(id, ()))
  self.pending_removed.each((id, _) => all_ids.set(id, ()))
  self.entries.each((id, _) => all_ids.set(id, ()))
  let removed_ids : Array[Int32] = []
  all_ids.each((id, _) => removed_ids.push(id))
  removed_ids.sort_by((a, b) => if a < b { -1 } else if a > b { 1 } else { 0 })
  self.entries.clear()
  self.host_known_ids.clear()
  self.pending_upserts.clear()
  self.pending_removed.clear()
  self.needs_full_reset = false
  self.scene_dirty_needed = false
  self.disposed = true
  self.seq = self.seq + 1
  @wire.ImageUpdateWire::new(
    seq=self.seq,
    full_reset=true,
    removed_ids~,
    upserts=[],
  )
}

///|
fn apply_image_update_to_mirror(
  mirror : Map[Int32, @wire.ImageSourceWire],
  update : @wire.ImageUpdateWire,
) -> Unit {
  if update.is_full_reset() {
    mirror.clear()
  }
  for rid in update.removed_ids {
    mirror.remove(rid)
  }
  for rec in update.upserts {
    mirror.set(rec.image_id, rec.source)
  }
}

///|
fn ViewCtx::register_image_source(
  self : ViewCtx,
  source : @wire.ImageSourceWire,
  id : @locus.ImageId?,
  scope : @delta.OwnerScope?,
) -> Result[@locus.ImageId, ImageError] {
  let resolved_scope = match scope {
    Some(s) => s
    None => self.owner
  }
  if !resolved_scope.is_alive() {
    return Err(ImageError::SessionDisposed)
  }
  let images = self.core.images
  match images.register_source(id, source) {
    Err(e) => Err(e)
    Ok((raw_id, owner_gen)) => {
      resolved_scope.on_cleanup(() => {
        ignore(images.release_if_gen(raw_id, owner_gen))
      })
      Ok(@locus.ImageId::from_raw(raw_id))
    }
  }
}

///|
/// Registers a straight non-premultiplied RGBA8 pixel buffer in the window's
/// image pool, bound to `scope` (defaulting to `self.scope()`).
/// Automatically releases the image when `scope` disposes.
/// When `stride == 0`, assumes tightly packed `width * 4` bytes per row.
pub fn ViewCtx::register_image_rgba8(
  self : ViewCtx,
  width~ : Int32,
  height~ : Int32,
  bytes : Bytes,
  stride~ : Int32 = 0,
  id? : @locus.ImageId,
  scope? : @delta.OwnerScope,
) -> Result[@locus.ImageId, ImageError] {
  match validate_rgba8_source(width, height, stride, bytes) {
    Err(e) => Err(e)
    Ok(src) => self.register_image_source(src, id, scope)
  }
}

///|
/// Registers PNG or JPEG encoded image bytes in the window's image pool,
/// bound to `scope` (defaulting to `self.scope()`).
/// Automatically releases the image when `scope` disposes.
pub fn ViewCtx::register_image_encoded(
  self : ViewCtx,
  bytes : Bytes,
  id? : @locus.ImageId,
  scope? : @delta.OwnerScope,
) -> Result[@locus.ImageId, ImageError] {
  match validate_encoded_source(bytes) {
    Err(e) => Err(e)
    Ok(src) => self.register_image_source(src, id, scope)
  }
}

///|
/// Registers a local image file path (PNG/JPEG decoded by the native host)
/// in the window's image pool, bound to `scope` (defaulting to `self.scope()`).
/// Automatically releases the image when `scope` disposes.
pub fn ViewCtx::register_image_file(
  self : ViewCtx,
  path : String,
  id? : @locus.ImageId,
  scope? : @delta.OwnerScope,
) -> Result[@locus.ImageId, ImageError] {
  match validate_file_path_source(path) {
    Err(e) => Err(e)
    Ok(src) => self.register_image_source(src, id, scope)
  }
}

///|
/// Updates an already registered image `id` with new RGBA8 pixel data and marks
/// the scene dirty so the next frame repaints the updated texture.
pub fn ViewCtx::update_image_rgba8(
  self : ViewCtx,
  id : @locus.ImageId,
  width~ : Int32,
  height~ : Int32,
  bytes : Bytes,
  stride~ : Int32 = 0,
) -> Result[Unit, ImageError] {
  match validate_rgba8_source(width, height, stride, bytes) {
    Err(e) => Err(e)
    Ok(src) => self.core.images.update_source(id, src)
  }
}

///|
/// Updates an already registered image `id` with new PNG/JPEG encoded bytes and
/// marks the scene dirty so the next frame repaints the updated texture.
pub fn ViewCtx::update_image_encoded(
  self : ViewCtx,
  id : @locus.ImageId,
  bytes : Bytes,
) -> Result[Unit, ImageError] {
  match validate_encoded_source(bytes) {
    Err(e) => Err(e)
    Ok(src) => self.core.images.update_source(id, src)
  }
}

///|
/// Updates an already registered image `id` with a new local file path and marks
/// the scene dirty so the next frame repaints the updated texture.
pub fn ViewCtx::update_image_file(
  self : ViewCtx,
  id : @locus.ImageId,
  path : String,
) -> Result[Unit, ImageError] {
  match validate_file_path_source(path) {
    Err(e) => Err(e)
    Ok(src) => self.core.images.update_source(id, src)
  }
}

///|
/// Explicitly releases a previously registered image `id`. Returns `true` iff
/// the image was live and removed.
pub fn ViewCtx::release_image(self : ViewCtx, id : @locus.ImageId) -> Bool {
  self.core.images.release(id.to_raw())
}

///|
/// Returns `true` iff `id` is currently registered in this window's image pool.
pub fn ViewCtx::has_image(self : ViewCtx, id : @locus.ImageId) -> Bool {
  self.core.images.contains(id)
}

///|
/// Returns the number of currently live images registered in this window.
pub fn ViewCtx::image_count(self : ViewCtx) -> Int32 {
  self.core.images.live_count()
}
