///|
fn is_finite_double(v : Double) -> Bool {
  !v.is_nan() && !v.is_inf()
}

///|
fn mouse_button_to_tag(button : @locus.MouseButton) -> Int32 {
  match button {
    None => 0
    Left => 1
    Right => 2
    Middle => 3
    Back => 4
    Forward => 5
  }
}

///|
fn mouse_button_from_tag(tag : Int32) -> @locus.MouseButton? {
  match tag {
    0 => Some(@locus.MouseButton::None)
    1 => Some(@locus.MouseButton::Left)
    2 => Some(@locus.MouseButton::Right)
    3 => Some(@locus.MouseButton::Middle)
    4 => Some(@locus.MouseButton::Back)
    5 => Some(@locus.MouseButton::Forward)
    _ => None
  }
}

///|
fn read_u32_le_at(bytes : Bytes, offset : Int32) -> UInt32 {
  let b0 = bytes[offset].to_uint()
  let b1 = bytes[offset + 1].to_uint()
  let b2 = bytes[offset + 2].to_uint()
  let b3 = bytes[offset + 3].to_uint()
  b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)
}

///|
fn read_i32_le_at(bytes : Bytes, offset : Int32) -> Int32 {
  read_u32_le_at(bytes, offset).reinterpret_as_int()
}

///|
fn read_u64_le_at(bytes : Bytes, offset : Int32) -> UInt64 {
  let lo = read_u32_le_at(bytes, offset).to_uint64()
  let hi = read_u32_le_at(bytes, offset + 4).to_uint64()
  lo | (hi << 32)
}

///|
fn read_finite_double_at(
  bytes : Bytes,
  offset : Int32,
) -> Result[Double, ProtocolError] {
  let v = read_u64_le_at(bytes, offset).reinterpret_as_double()
  if !is_finite_double(v) {
    Err(ProtocolError::NonFiniteFloat(offset~))
  } else {
    Ok(v)
  }
}

///|
fn check_zero_i32_at(
  bytes : Bytes,
  offset : Int32,
) -> Result[Unit, ProtocolError] {
  if read_i32_le_at(bytes, offset) != 0 {
    Err(ProtocolError::NonZeroPadding(offset~))
  } else {
    Ok(())
  }
}

///|
fn check_zero_u64_at(
  bytes : Bytes,
  offset : Int32,
) -> Result[Unit, ProtocolError] {
  if read_u64_le_at(bytes, offset) != 0UL {
    Err(ProtocolError::NonZeroPadding(offset~))
  } else {
    Ok(())
  }
}

///|
fn write_u32_le(buf : Buffer, v : UInt32) -> Unit {
  buf.write_uint_le(v)
}

///|
fn write_i32_le(buf : Buffer, v : Int32) -> Unit {
  buf.write_int_le(v)
}

///|
fn write_f64_le(buf : Buffer, v : Double) -> Unit {
  buf.write_double_le(v)
}

///|
fn check_valid_modifiers(
  modifiers : Int32,
  offset : Int32,
) -> Result[Unit, ProtocolError] {
  if (modifiers & MODIFIERS_VALID_MASK.lnot()) != 0 {
    Err(ProtocolError::InvalidFlags(offset~, flags=modifiers))
  } else {
    Ok(())
  }
}

///|
fn validate_key_code_and_arg(
  key_code_tag : Int32,
  key_arg : Int32,
  modifiers : Int32,
  tag_offset : Int32,
  arg_offset : Int32,
  mod_offset : Int32,
) -> Result[Unit, ProtocolError] {
  if key_code_tag < KEY_CODE_CHAR || key_code_tag > KEY_CODE_NAMED {
    return Err(ProtocolError::InvalidEnumTag(offset=tag_offset, tag=key_code_tag))
  }
  if key_code_tag == KEY_CODE_CHAR {
    if key_arg < 0 ||
      key_arg > 0x10FFFF ||
      (key_arg >= 0xD800 && key_arg <= 0xDFFF) {
      return Err(ProtocolError::InvalidValue(offset=arg_offset))
    }
  } else if key_code_tag == KEY_CODE_F {
    if key_arg < 1 || key_arg > 24 {
      return Err(ProtocolError::InvalidValue(offset=arg_offset))
    }
  } else if key_arg != 0 {
    return Err(ProtocolError::InvalidValue(offset=arg_offset))
  }
  check_valid_modifiers(modifiers, mod_offset)
}

///|
fn validate_key_fields(
  key_kind : Int32,
  key_code_tag : Int32,
  key_arg : Int32,
  modifiers : Int32,
) -> Result[Unit, ProtocolError] {
  if key_kind < KEY_KIND_DOWN || key_kind > KEY_KIND_UP {
    return Err(ProtocolError::InvalidEnumTag(offset=16, tag=key_kind))
  }
  validate_key_code_and_arg(key_code_tag, key_arg, modifiers, 20, 24, 28)
}

///|
fn validate_replacement_range(
  rep_start : Int32,
  rep_len : Int32,
  start_offset : Int32,
  len_offset : Int32,
) -> Result[Unit, ProtocolError] {
  if rep_start < IME_NO_REPLACEMENT {
    return Err(ProtocolError::InvalidValue(offset=start_offset))
  }
  if rep_start == IME_NO_REPLACEMENT {
    if rep_len != 0 {
      return Err(ProtocolError::InvalidValue(offset=len_offset))
    }
  } else if rep_len < 0 {
    return Err(ProtocolError::NegativeCount(offset=len_offset, value=rep_len))
  }
  Ok(())
}

///|
fn write_utf16le_raw(buf : Buffer, text : String) -> Unit {
  let utf16_len = text.length()
  for i = 0; i < utf16_len; i = i + 1 {
    let cu = text.code_unit_at(i).to_int()
    buf.write_byte((cu & 0xFF).to_byte())
    buf.write_byte(((cu >> 8) & 0xFF).to_byte())
  }
}

///|
fn read_utf16le_slice(
  bytes : Bytes,
  offset : Int32,
  utf16_len : Int32,
) -> String {
  if utf16_len == 0 {
    ""
  } else {
    bytes.to_unchecked_string(offset~, len=utf16_len * 2)
  }
}

///|
fn write_utf16le_padded(buf : Buffer, text : String, aligned_len : Int32) -> Unit {
  let utf16_len = text.length()
  write_utf16le_raw(buf, text)
  let payload_end = HOST_EVENT_BYTES + utf16_len * 2
  for _p = payload_end; _p < aligned_len; _p = _p + 1 {
    buf.write_byte(b'\x00')
  }
}

///|
fn read_utf16le_padded(
  bytes : Bytes,
  utf16_len : Int32,
  aligned_len : Int32,
) -> Result[String, ProtocolError] {
  let payload_end = HOST_EVENT_BYTES + utf16_len * 2
  for p = payload_end; p < aligned_len; p = p + 1 {
    if bytes[p] != b'\x00' {
      return Err(ProtocolError::NonZeroPadding(offset=p))
    }
  }
  if utf16_len == 0 {
    Ok("")
  } else {
    Ok(bytes.to_unchecked_string(offset=HOST_EVENT_BYTES, len=utf16_len * 2))
  }
}

///|
fn validate_drag_payload_and_measure(
  x : Double,
  y : Double,
  allowed_effects : Int32,
  data_kind : Int32,
  modifiers : Int32,
  text : String,
  paths : Array[String],
) -> Result[Int32, ProtocolError] {
  if (allowed_effects & DROP_EFFECT_VALID_MASK.lnot()) != 0 {
    return Err(ProtocolError::InvalidFlags(offset=16, flags=allowed_effects))
  }
  if (data_kind & DRAG_DATA_VALID_MASK.lnot()) != 0 {
    return Err(ProtocolError::InvalidFlags(offset=20, flags=data_kind))
  }
  if check_valid_modifiers(modifiers, 28) is Err(e) {
    return Err(e)
  }
  if !is_finite_double(x) {
    return Err(ProtocolError::NonFiniteFloat(offset=32))
  }
  if !is_finite_double(y) {
    return Err(ProtocolError::NonFiniteFloat(offset=40))
  }
  let text_u16 = text.length()
  if text_u16 > HOST_EVENT_MAX_UTF16_LEN {
    return Err(ProtocolError::InvalidValue(offset=56))
  }
  if (data_kind & DRAG_DATA_TEXT) == 0 && text_u16 != 0 {
    return Err(ProtocolError::InvalidValue(offset=56))
  }
  let path_count = paths.length()
  if path_count > HOST_EVENT_MAX_DRAG_PATHS {
    return Err(ProtocolError::InvalidValue(offset=60))
  }
  if (data_kind & DRAG_DATA_FILES) == 0 && path_count != 0 {
    return Err(ProtocolError::InvalidValue(offset=60))
  }
  let mut cursor64 = HOST_EVENT_DRAG_MIN_BYTES.to_int64() +
    ((text_u16.to_int64() + 1L) / 2L) * 4L
  for i = 0; i < path_count; i = i + 1 {
    let pl = paths[i].length()
    if pl > HOST_EVENT_MAX_UTF16_LEN {
      return Err(ProtocolError::InvalidValue(offset=cursor64.to_int()))
    }
    cursor64 = cursor64 + 4L + ((pl.to_int64() + 1L) / 2L) * 4L
    if cursor64 > 2147483647L {
      return Err(ProtocolError::InvalidValue(offset=12))
    }
  }
  let aligned64 = ((cursor64 + 7L) / 8L) * 8L
  if aligned64 > 2147483647L {
    return Err(ProtocolError::InvalidValue(offset=12))
  }
  Ok(aligned64.to_int())
}

///|
fn write_utf16le_align4(buf : Buffer, text : String) -> Unit {
  write_utf16le_raw(buf, text)
  if (text.length() & 1) == 1 {
    buf.write_byte(b'\x00')
    buf.write_byte(b'\x00')
  }
}

///|
fn write_drag_event_body(
  buf : Buffer,
  tag : Int32,
  total : Int32,
  x : Double,
  y : Double,
  allowed_effects : Int32,
  data_kind : Int32,
  modifiers : Int32,
  text : String,
  paths : Array[String],
) -> Unit {
  write_i32_le(buf, tag)
  write_i32_le(buf, total)
  write_i32_le(buf, allowed_effects)
  write_i32_le(buf, data_kind)
  write_i32_le(buf, 0)
  write_i32_le(buf, modifiers)
  write_f64_le(buf, x)
  write_f64_le(buf, y)
  write_f64_le(buf, 0.0)
  let text_u16 = text.length()
  let path_count = paths.length()
  write_i32_le(buf, text_u16)
  write_i32_le(buf, path_count)
  write_utf16le_align4(buf, text)
  let mut pos = HOST_EVENT_DRAG_MIN_BYTES + ((text_u16 + 1) / 2) * 4
  for i = 0; i < path_count; i = i + 1 {
    let p = paths[i]
    let pl = p.length()
    write_i32_le(buf, pl)
    write_utf16le_align4(buf, p)
    pos = pos + 4 + ((pl + 1) / 2) * 4
  }
  if (pos % WIRE_ALIGNMENT) != 0 {
    write_i32_le(buf, 0)
  }
}

///|
/// Encodes a `HostEvent` into an 8-byte aligned little-endian wire packet
/// (`56` bytes for base events, `64` bytes for `PointerWheel`,
/// `align8(56 + utf16_len * 2)` for variable-length UTF-16 events, or
/// 8-byte aligned text+paths payload for `DragEnter`/`DragOver`/`DragDrop`).
pub fn encode_host_event(event : HostEvent) -> Result[Bytes, ProtocolError] {
  let cap = match event {
    PointerWheel(..) => HOST_EVENT_WHEEL_BYTES
    KeyEvent(text~, ..)
    | ImeSetMarkedText(text~, ..)
    | ImeUpdateComposition(text~, ..)
    | ImeInsertText(text~, ..)
    | ClipboardPaste(text~)
    | A11yAction(text~, ..) => {
      let u16 = text.length()
      if u16 > HOST_EVENT_MAX_UTF16_LEN {
        return Err(ProtocolError::InvalidValue(offset=32))
      }
      host_event_aligned_bytes(u16)
    }
    DragEnter(x~, y~, allowed_effects~, data_kind~, modifiers~, text~, paths~)
    | DragOver(x~, y~, allowed_effects~, data_kind~, modifiers~, text~, paths~)
    | DragDrop(x~, y~, allowed_effects~, data_kind~, modifiers~, text~, paths~) =>
      match
        validate_drag_payload_and_measure(
          x, y, allowed_effects, data_kind, modifiers, text, paths,
        ) {
        Ok(total) => total
        Err(e) => return Err(e)
      }
    _ => HOST_EVENT_BYTES
  }
  let buf = Buffer(capacity=cap)
  write_u32_le(buf, HOST_EVENT_MAGIC)
  write_i32_le(buf, PROTOCOL_VERSION)
  match event {
    PointerMove(pointer_id~, x~, y~, modifiers~) => {
      if pointer_id < 0 {
        return Err(ProtocolError::InvalidValue(offset=16))
      }
      if check_valid_modifiers(modifiers, 28) is Err(e) {
        return Err(e)
      }
      if !is_finite_double(x) {
        return Err(ProtocolError::NonFiniteFloat(offset=32))
      }
      if !is_finite_double(y) {
        return Err(ProtocolError::NonFiniteFloat(offset=40))
      }
      write_i32_le(buf, EVENT_TAG_POINTER_MOVE)
      write_i32_le(buf, HOST_EVENT_BYTES)
      write_i32_le(buf, pointer_id)
      write_i32_le(buf, 0)
      write_i32_le(buf, 0)
      write_i32_le(buf, modifiers)
      write_f64_le(buf, x)
      write_f64_le(buf, y)
      write_f64_le(buf, 0.0)
    }
    PointerDown(pointer_id~, x~, y~, button~, click_count~, modifiers~) => {
      if pointer_id < 0 {
        return Err(ProtocolError::InvalidValue(offset=16))
      }
      if click_count < 0 {
        return Err(ProtocolError::NegativeCount(offset=24, value=click_count))
      }
      if check_valid_modifiers(modifiers, 28) is Err(e) {
        return Err(e)
      }
      if !is_finite_double(x) {
        return Err(ProtocolError::NonFiniteFloat(offset=32))
      }
      if !is_finite_double(y) {
        return Err(ProtocolError::NonFiniteFloat(offset=40))
      }
      write_i32_le(buf, EVENT_TAG_POINTER_DOWN)
      write_i32_le(buf, HOST_EVENT_BYTES)
      write_i32_le(buf, pointer_id)
      write_i32_le(buf, mouse_button_to_tag(button))
      write_i32_le(buf, click_count)
      write_i32_le(buf, modifiers)
      write_f64_le(buf, x)
      write_f64_le(buf, y)
      write_f64_le(buf, 0.0)
    }
    PointerUp(pointer_id~, x~, y~, button~, click_count~, modifiers~) => {
      if pointer_id < 0 {
        return Err(ProtocolError::InvalidValue(offset=16))
      }
      if click_count < 0 {
        return Err(ProtocolError::NegativeCount(offset=24, value=click_count))
      }
      if check_valid_modifiers(modifiers, 28) is Err(e) {
        return Err(e)
      }
      if !is_finite_double(x) {
        return Err(ProtocolError::NonFiniteFloat(offset=32))
      }
      if !is_finite_double(y) {
        return Err(ProtocolError::NonFiniteFloat(offset=40))
      }
      write_i32_le(buf, EVENT_TAG_POINTER_UP)
      write_i32_le(buf, HOST_EVENT_BYTES)
      write_i32_le(buf, pointer_id)
      write_i32_le(buf, mouse_button_to_tag(button))
      write_i32_le(buf, click_count)
      write_i32_le(buf, modifiers)
      write_f64_le(buf, x)
      write_f64_le(buf, y)
      write_f64_le(buf, 0.0)
    }
    PointerLeaveViewport(pointer_id~) => {
      if pointer_id < 0 {
        return Err(ProtocolError::InvalidValue(offset=16))
      }
      write_i32_le(buf, EVENT_TAG_POINTER_LEAVE_VIEWPORT)
      write_i32_le(buf, HOST_EVENT_BYTES)
      write_i32_le(buf, pointer_id)
      write_i32_le(buf, 0)
      write_i32_le(buf, 0)
      write_i32_le(buf, 0)
      write_f64_le(buf, 0.0)
      write_f64_le(buf, 0.0)
      write_f64_le(buf, 0.0)
    }
    Resize(width~, height~, scale_factor~) => {
      if !is_finite_double(width) {
        return Err(ProtocolError::NonFiniteFloat(offset=32))
      }
      if !is_finite_double(height) {
        return Err(ProtocolError::NonFiniteFloat(offset=40))
      }
      if !is_finite_double(scale_factor) {
        return Err(ProtocolError::NonFiniteFloat(offset=48))
      }
      if width <= 0.0 {
        return Err(ProtocolError::InvalidValue(offset=32))
      }
      if height <= 0.0 {
        return Err(ProtocolError::InvalidValue(offset=40))
      }
      if scale_factor <= 0.0 {
        return Err(ProtocolError::InvalidValue(offset=48))
      }
      write_i32_le(buf, EVENT_TAG_RESIZE)
      write_i32_le(buf, HOST_EVENT_BYTES)
      write_i32_le(buf, 0)
      write_i32_le(buf, 0)
      write_i32_le(buf, 0)
      write_i32_le(buf, 0)
      write_f64_le(buf, width)
      write_f64_le(buf, height)
      write_f64_le(buf, scale_factor)
    }
    Close => {
      write_i32_le(buf, EVENT_TAG_CLOSE)
      write_i32_le(buf, HOST_EVENT_BYTES)
      write_i32_le(buf, 0)
      write_i32_le(buf, 0)
      write_i32_le(buf, 0)
      write_i32_le(buf, 0)
      write_f64_le(buf, 0.0)
      write_f64_le(buf, 0.0)
      write_f64_le(buf, 0.0)
    }
    TriggerClearLastNode => {
      write_i32_le(buf, EVENT_TAG_TRIGGER_CLEAR_LAST_NODE)
      write_i32_le(buf, HOST_EVENT_BYTES)
      write_i32_le(buf, 0)
      write_i32_le(buf, 0)
      write_i32_le(buf, 0)
      write_i32_le(buf, 0)
      write_f64_le(buf, 0.0)
      write_f64_le(buf, 0.0)
      write_f64_le(buf, 0.0)
    }
    TriggerVisualOnlyUpdate => {
      write_i32_le(buf, EVENT_TAG_TRIGGER_VISUAL_ONLY_UPDATE)
      write_i32_le(buf, HOST_EVENT_BYTES)
      write_i32_le(buf, 0)
      write_i32_le(buf, 0)
      write_i32_le(buf, 0)
      write_i32_le(buf, 0)
      write_f64_le(buf, 0.0)
      write_f64_le(buf, 0.0)
      write_f64_le(buf, 0.0)
    }
    IdleTick => {
      write_i32_le(buf, EVENT_TAG_IDLE_TICK)
      write_i32_le(buf, HOST_EVENT_BYTES)
      write_i32_le(buf, 0)
      write_i32_le(buf, 0)
      write_i32_le(buf, 0)
      write_i32_le(buf, 0)
      write_f64_le(buf, 0.0)
      write_f64_le(buf, 0.0)
      write_f64_le(buf, 0.0)
    }
    SurfaceLost => {
      write_i32_le(buf, EVENT_TAG_SURFACE_LOST)
      write_i32_le(buf, HOST_EVENT_BYTES)
      write_i32_le(buf, 0)
      write_i32_le(buf, 0)
      write_i32_le(buf, 0)
      write_i32_le(buf, 0)
      write_f64_le(buf, 0.0)
      write_f64_le(buf, 0.0)
      write_f64_le(buf, 0.0)
    }
    ProbeStep(step~) => {
      if step < PROBE_STEP_MIN || step > PROBE_STEP_MAX {
        return Err(ProtocolError::InvalidValue(offset=16))
      }
      write_i32_le(buf, EVENT_TAG_PROBE_STEP)
      write_i32_le(buf, HOST_EVENT_BYTES)
      write_i32_le(buf, step)
      write_i32_le(buf, 0)
      write_i32_le(buf, 0)
      write_i32_le(buf, 0)
      write_f64_le(buf, 0.0)
      write_f64_le(buf, 0.0)
      write_f64_le(buf, 0.0)
    }
    PointerWheel(pointer_id~, x~, y~, delta_x~, delta_y~, modifiers~) => {
      if pointer_id < 0 {
        return Err(ProtocolError::InvalidValue(offset=16))
      }
      if check_valid_modifiers(modifiers, 28) is Err(e) {
        return Err(e)
      }
      if !is_finite_double(x) {
        return Err(ProtocolError::NonFiniteFloat(offset=32))
      }
      if !is_finite_double(y) {
        return Err(ProtocolError::NonFiniteFloat(offset=40))
      }
      if !is_finite_double(delta_x) {
        return Err(ProtocolError::NonFiniteFloat(offset=48))
      }
      if !is_finite_double(delta_y) {
        return Err(ProtocolError::NonFiniteFloat(offset=56))
      }
      write_i32_le(buf, EVENT_TAG_POINTER_WHEEL)
      write_i32_le(buf, HOST_EVENT_WHEEL_BYTES)
      write_i32_le(buf, pointer_id)
      write_i32_le(buf, 0)
      write_i32_le(buf, 0)
      write_i32_le(buf, modifiers)
      write_f64_le(buf, x)
      write_f64_le(buf, y)
      write_f64_le(buf, delta_x)
      write_f64_le(buf, delta_y)
    }
    PointerCancel(pointer_id~) => {
      if pointer_id < 0 {
        return Err(ProtocolError::InvalidValue(offset=16))
      }
      write_i32_le(buf, EVENT_TAG_POINTER_CANCEL)
      write_i32_le(buf, HOST_EVENT_BYTES)
      write_i32_le(buf, pointer_id)
      write_i32_le(buf, 0)
      write_i32_le(buf, 0)
      write_i32_le(buf, 0)
      write_f64_le(buf, 0.0)
      write_f64_le(buf, 0.0)
      write_f64_le(buf, 0.0)
    }
    CaretBlinkTick => {
      write_i32_le(buf, EVENT_TAG_CARET_BLINK_TICK)
      write_i32_le(buf, HOST_EVENT_BYTES)
      write_i32_le(buf, 0)
      write_i32_le(buf, 0)
      write_i32_le(buf, 0)
      write_i32_le(buf, 0)
      write_f64_le(buf, 0.0)
      write_f64_le(buf, 0.0)
      write_f64_le(buf, 0.0)
    }
    KeyEvent(key_kind~, key_code_tag~, key_arg~, modifiers~, text~) => {
      if validate_key_fields(key_kind, key_code_tag, key_arg, modifiers)
        is Err(e) {
        return Err(e)
      }
      let utf16_len = text.length()
      let total = host_event_aligned_bytes(utf16_len)
      write_i32_le(buf, EVENT_TAG_KEY_EVENT)
      write_i32_le(buf, total)
      write_i32_le(buf, key_kind)
      write_i32_le(buf, key_code_tag)
      write_i32_le(buf, key_arg)
      write_i32_le(buf, modifiers)
      write_i32_le(buf, utf16_len)
      write_i32_le(buf, 0)
      write_f64_le(buf, 0.0)
      write_f64_le(buf, 0.0)
      write_utf16le_padded(buf, text, total)
    }
    ImeSetMarkedText(text~, sub_sel_start~, sub_sel_len~, rep_start~, rep_len~) => {
      if sub_sel_start < 0 {
        return Err(ProtocolError::NegativeCount(offset=16, value=sub_sel_start))
      }
      if sub_sel_len < 0 {
        return Err(ProtocolError::NegativeCount(offset=20, value=sub_sel_len))
      }
      if validate_replacement_range(rep_start, rep_len, 24, 28) is Err(e) {
        return Err(e)
      }
      let utf16_len = text.length()
      let total = host_event_aligned_bytes(utf16_len)
      write_i32_le(buf, EVENT_TAG_IME_SET_MARKED_TEXT)
      write_i32_le(buf, total)
      write_i32_le(buf, sub_sel_start)
      write_i32_le(buf, sub_sel_len)
      write_i32_le(buf, rep_start)
      write_i32_le(buf, rep_len)
      write_i32_le(buf, utf16_len)
      write_i32_le(buf, 0)
      write_f64_le(buf, 0.0)
      write_f64_le(buf, 0.0)
      write_utf16le_padded(buf, text, total)
    }
    ImeUpdateComposition(text~, cursor_pos~) => {
      if cursor_pos < 0 {
        return Err(ProtocolError::NegativeCount(offset=16, value=cursor_pos))
      }
      let utf16_len = text.length()
      let total = host_event_aligned_bytes(utf16_len)
      write_i32_le(buf, EVENT_TAG_IME_UPDATE_COMPOSITION)
      write_i32_le(buf, total)
      write_i32_le(buf, cursor_pos)
      write_i32_le(buf, 0)
      write_i32_le(buf, 0)
      write_i32_le(buf, 0)
      write_i32_le(buf, utf16_len)
      write_i32_le(buf, 0)
      write_f64_le(buf, 0.0)
      write_f64_le(buf, 0.0)
      write_utf16le_padded(buf, text, total)
    }
    ImeUnmarkText => {
      write_i32_le(buf, EVENT_TAG_IME_UNMARK_TEXT)
      write_i32_le(buf, HOST_EVENT_BYTES)
      write_i32_le(buf, 0)
      write_i32_le(buf, 0)
      write_i32_le(buf, 0)
      write_i32_le(buf, 0)
      write_f64_le(buf, 0.0)
      write_f64_le(buf, 0.0)
      write_f64_le(buf, 0.0)
    }
    ImeCancelComposition => {
      write_i32_le(buf, EVENT_TAG_IME_CANCEL_COMPOSITION)
      write_i32_le(buf, HOST_EVENT_BYTES)
      write_i32_le(buf, 0)
      write_i32_le(buf, 0)
      write_i32_le(buf, 0)
      write_i32_le(buf, 0)
      write_f64_le(buf, 0.0)
      write_f64_le(buf, 0.0)
      write_f64_le(buf, 0.0)
    }
    ImeInsertText(text~, rep_start~, rep_len~) => {
      if validate_replacement_range(rep_start, rep_len, 16, 20) is Err(e) {
        return Err(e)
      }
      let utf16_len = text.length()
      let total = host_event_aligned_bytes(utf16_len)
      write_i32_le(buf, EVENT_TAG_IME_INSERT_TEXT)
      write_i32_le(buf, total)
      write_i32_le(buf, rep_start)
      write_i32_le(buf, rep_len)
      write_i32_le(buf, 0)
      write_i32_le(buf, 0)
      write_i32_le(buf, utf16_len)
      write_i32_le(buf, 0)
      write_f64_le(buf, 0.0)
      write_f64_le(buf, 0.0)
      write_utf16le_padded(buf, text, total)
    }
    WorkspaceAction(action~, arg0~, arg1~) => {
      if action < WORKSPACE_ACTION_MIN || action > WORKSPACE_ACTION_MAX {
        return Err(ProtocolError::InvalidEnumTag(offset=16, tag=action))
      }
      write_i32_le(buf, EVENT_TAG_WORKSPACE_ACTION)
      write_i32_le(buf, HOST_EVENT_BYTES)
      write_i32_le(buf, action)
      write_i32_le(buf, arg0)
      write_i32_le(buf, arg1)
      write_i32_le(buf, 0)
      write_f64_le(buf, 0.0)
      write_f64_le(buf, 0.0)
      write_f64_le(buf, 0.0)
    }
    ClipboardPaste(text~) => {
      let utf16_len = text.length()
      let total = host_event_aligned_bytes(utf16_len)
      write_i32_le(buf, EVENT_TAG_CLIPBOARD_PASTE)
      write_i32_le(buf, total)
      write_i32_le(buf, 0)
      write_i32_le(buf, 0)
      write_i32_le(buf, 0)
      write_i32_le(buf, 0)
      write_i32_le(buf, utf16_len)
      write_i32_le(buf, 0)
      write_f64_le(buf, 0.0)
      write_f64_le(buf, 0.0)
      write_utf16le_padded(buf, text, total)
    }
    A11yAction(node_id~, action~, text~) => {
      if node_id < 1 {
        return Err(ProtocolError::InvalidValue(offset=16))
      }
      if action < A11Y_ACTION_MIN || action > A11Y_ACTION_MAX {
        return Err(ProtocolError::InvalidEnumTag(offset=20, tag=action))
      }
      let utf16_len = text.length()
      if action != A11Y_ACTION_SET_VALUE && utf16_len != 0 {
        return Err(ProtocolError::InvalidValue(offset=32))
      }
      let total = host_event_aligned_bytes(utf16_len)
      write_i32_le(buf, EVENT_TAG_A11Y_ACTION)
      write_i32_le(buf, total)
      write_i32_le(buf, node_id)
      write_i32_le(buf, action)
      write_i32_le(buf, 0)
      write_i32_le(buf, 0)
      write_i32_le(buf, utf16_len)
      write_i32_le(buf, 0)
      write_f64_le(buf, 0.0)
      write_f64_le(buf, 0.0)
      write_utf16le_padded(buf, text, total)
    }
    MenuCommand(command_id~, source~) => {
      if command_id < 1 {
        return Err(ProtocolError::InvalidValue(offset=16))
      }
      if source < MENU_COMMAND_SOURCE_MIN || source > MENU_COMMAND_SOURCE_MAX {
        return Err(ProtocolError::InvalidEnumTag(offset=20, tag=source))
      }
      write_i32_le(buf, EVENT_TAG_MENU_COMMAND)
      write_i32_le(buf, HOST_EVENT_BYTES)
      write_i32_le(buf, command_id)
      write_i32_le(buf, source)
      write_i32_le(buf, 0)
      write_i32_le(buf, 0)
      write_f64_le(buf, 0.0)
      write_f64_le(buf, 0.0)
      write_f64_le(buf, 0.0)
    }
    DragEnter(x~, y~, allowed_effects~, data_kind~, modifiers~, text~, paths~) =>
      write_drag_event_body(
        buf, EVENT_TAG_DRAG_ENTER, cap, x, y, allowed_effects, data_kind, modifiers,
        text, paths,
      )
    DragOver(x~, y~, allowed_effects~, data_kind~, modifiers~, text~, paths~) =>
      write_drag_event_body(
        buf, EVENT_TAG_DRAG_OVER, cap, x, y, allowed_effects, data_kind, modifiers,
        text, paths,
      )
    DragLeave => {
      write_i32_le(buf, EVENT_TAG_DRAG_LEAVE)
      write_i32_le(buf, HOST_EVENT_BYTES)
      write_i32_le(buf, 0)
      write_i32_le(buf, 0)
      write_i32_le(buf, 0)
      write_i32_le(buf, 0)
      write_f64_le(buf, 0.0)
      write_f64_le(buf, 0.0)
      write_f64_le(buf, 0.0)
    }
    DragDrop(x~, y~, allowed_effects~, data_kind~, modifiers~, text~, paths~) =>
      write_drag_event_body(
        buf, EVENT_TAG_DRAG_DROP, cap, x, y, allowed_effects, data_kind, modifiers,
        text, paths,
      )
    ExternalFocusChanged(slot_id~, focused~) => {
      if slot_id < 0 {
        return Err(ProtocolError::InvalidValue(offset=16))
      }
      write_i32_le(buf, EVENT_TAG_EXTERNAL_FOCUS_CHANGED)
      write_i32_le(buf, HOST_EVENT_BYTES)
      write_i32_le(buf, slot_id)
      write_i32_le(buf, if focused { 1 } else { 0 })
      write_i32_le(buf, 0)
      write_i32_le(buf, 0)
      write_f64_le(buf, 0.0)
      write_f64_le(buf, 0.0)
      write_f64_le(buf, 0.0)
    }
    CloseRequested => {
      write_i32_le(buf, EVENT_TAG_CLOSE_REQUESTED)
      write_i32_le(buf, HOST_EVENT_BYTES)
      write_i32_le(buf, 0)
      write_i32_le(buf, 0)
      write_i32_le(buf, 0)
      write_i32_le(buf, 0)
      write_f64_le(buf, 0.0)
      write_f64_le(buf, 0.0)
      write_f64_le(buf, 0.0)
    }
    ChildPopupDismissRequested(popup_id~) => {
      if popup_id < 1 {
        return Err(ProtocolError::InvalidValue(offset=16))
      }
      write_i32_le(buf, EVENT_TAG_CHILD_POPUP_DISMISS_REQUESTED)
      write_i32_le(buf, HOST_EVENT_BYTES)
      write_i32_le(buf, popup_id)
      write_i32_le(buf, 0)
      write_i32_le(buf, 0)
      write_i32_le(buf, 0)
      write_f64_le(buf, 0.0)
      write_f64_le(buf, 0.0)
      write_f64_le(buf, 0.0)
    }
    SystemAppearanceChanged(dark~) => {
      write_i32_le(buf, EVENT_TAG_SYSTEM_APPEARANCE_CHANGED)
      write_i32_le(buf, HOST_EVENT_BYTES)
      write_i32_le(buf, if dark { 1 } else { 0 })
      write_i32_le(buf, 0)
      write_i32_le(buf, 0)
      write_i32_le(buf, 0)
      write_f64_le(buf, 0.0)
      write_f64_le(buf, 0.0)
      write_f64_le(buf, 0.0)
    }
  }
  Ok(buf.to_bytes())
}

///|
/// Decodes and strictly validates an 8-byte aligned little-endian `HostEvent` packet
/// (tags `1..28`, supporting fixed 56B, 64B `PointerWheel`, variable-length UTF-16 LE,
/// and variable-length text+paths drag payloads).
pub fn decode_host_event(bytes : Bytes) -> Result[HostEvent, ProtocolError] {
  let len = bytes.length()
  if len < 16 {
    return Err(ProtocolError::TruncatedHeader)
  }
  let magic = read_u32_le_at(bytes, 0)
  if magic != HOST_EVENT_MAGIC {
    return Err(ProtocolError::InvalidMagic(magic))
  }
  let version = read_i32_le_at(bytes, 4)
  if version != PROTOCOL_VERSION {
    return Err(ProtocolError::UnsupportedVersion(version))
  }
  let tag = read_i32_le_at(bytes, 8)
  let declared_len = read_i32_le_at(bytes, 12)
  if len % WIRE_ALIGNMENT != 0 {
    return Err(ProtocolError::UnalignedLength(len))
  }
  let is_var_utf16 = tag == EVENT_TAG_KEY_EVENT ||
    tag == EVENT_TAG_IME_SET_MARKED_TEXT ||
    tag == EVENT_TAG_IME_UPDATE_COMPOSITION ||
    tag == EVENT_TAG_IME_INSERT_TEXT ||
    tag == EVENT_TAG_CLIPBOARD_PASTE ||
    tag == EVENT_TAG_A11Y_ACTION
  let is_var_drag = tag == EVENT_TAG_DRAG_ENTER ||
    tag == EVENT_TAG_DRAG_OVER ||
    tag == EVENT_TAG_DRAG_DROP
  if tag == EVENT_TAG_POINTER_WHEEL {
    if declared_len != HOST_EVENT_WHEEL_BYTES {
      return Err(
        ProtocolError::LengthMismatch(
          expected=HOST_EVENT_WHEEL_BYTES,
          actual=declared_len,
        ),
      )
    }
    if len < HOST_EVENT_WHEEL_BYTES {
      return Err(ProtocolError::TruncatedPayload(offset=len))
    }
    if len > HOST_EVENT_WHEEL_BYTES {
      return Err(ProtocolError::TrailingBytes(offset=HOST_EVENT_WHEEL_BYTES))
    }
  } else if is_var_utf16 {
    if declared_len < HOST_EVENT_BYTES {
      return Err(
        ProtocolError::LengthMismatch(
          expected=HOST_EVENT_BYTES,
          actual=declared_len,
        ),
      )
    }
    if declared_len % WIRE_ALIGNMENT != 0 {
      return Err(ProtocolError::UnalignedLength(declared_len))
    }
    if len < HOST_EVENT_BYTES {
      return Err(ProtocolError::TruncatedPayload(offset=len))
    }
  } else if is_var_drag {
    if declared_len < HOST_EVENT_DRAG_MIN_BYTES {
      return Err(
        ProtocolError::LengthMismatch(
          expected=HOST_EVENT_DRAG_MIN_BYTES,
          actual=declared_len,
        ),
      )
    }
    if declared_len % WIRE_ALIGNMENT != 0 {
      return Err(ProtocolError::UnalignedLength(declared_len))
    }
    if len < declared_len {
      return Err(ProtocolError::TruncatedPayload(offset=len))
    }
    if len > declared_len {
      return Err(ProtocolError::TrailingBytes(offset=declared_len))
    }
  } else if (tag >= EVENT_TAG_POINTER_MOVE && tag <= EVENT_TAG_CLIPBOARD_PASTE) ||
    tag == EVENT_TAG_MENU_COMMAND ||
    tag == EVENT_TAG_DRAG_LEAVE ||
    tag == EVENT_TAG_EXTERNAL_FOCUS_CHANGED ||
    tag == EVENT_TAG_CLOSE_REQUESTED ||
    tag == EVENT_TAG_CHILD_POPUP_DISMISS_REQUESTED ||
    tag == EVENT_TAG_SYSTEM_APPEARANCE_CHANGED {
    if declared_len != HOST_EVENT_BYTES {
      return Err(
        ProtocolError::LengthMismatch(
          expected=HOST_EVENT_BYTES,
          actual=declared_len,
        ),
      )
    }
    if len < HOST_EVENT_BYTES {
      return Err(ProtocolError::TruncatedPayload(offset=len))
    }
    if len > HOST_EVENT_BYTES {
      return Err(ProtocolError::TrailingBytes(offset=HOST_EVENT_BYTES))
    }
  } else {
    return Err(ProtocolError::InvalidEnumTag(offset=8, tag~))
  }
  let pointer_id = read_i32_le_at(bytes, 16)
  let button_tag = read_i32_le_at(bytes, 20)
  let click_count = read_i32_le_at(bytes, 24)
  let modifiers = read_i32_le_at(bytes, 28)
  match tag {
    1 => {
      if pointer_id < 0 {
        return Err(ProtocolError::InvalidValue(offset=16))
      }
      if check_zero_i32_at(bytes, 20) is Err(e) {
        return Err(e)
      }
      if check_zero_i32_at(bytes, 24) is Err(e) {
        return Err(e)
      }
      if check_valid_modifiers(modifiers, 28) is Err(e) {
        return Err(e)
      }
      let x = match read_finite_double_at(bytes, 32) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let y = match read_finite_double_at(bytes, 40) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      if check_zero_u64_at(bytes, 48) is Err(e) {
        return Err(e)
      }
      Ok(HostEvent::PointerMove(pointer_id~, x~, y~, modifiers~))
    }
    2 | 3 => {
      if pointer_id < 0 {
        return Err(ProtocolError::InvalidValue(offset=16))
      }
      let button = match mouse_button_from_tag(button_tag) {
        Some(b) => b
        None =>
          return Err(ProtocolError::InvalidEnumTag(offset=20, tag=button_tag))
      }
      if click_count < 0 {
        return Err(ProtocolError::NegativeCount(offset=24, value=click_count))
      }
      if check_valid_modifiers(modifiers, 28) is Err(e) {
        return Err(e)
      }
      let x = match read_finite_double_at(bytes, 32) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let y = match read_finite_double_at(bytes, 40) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      if check_zero_u64_at(bytes, 48) is Err(e) {
        return Err(e)
      }
      if tag == 2 {
        Ok(
          HostEvent::PointerDown(
            pointer_id~,
            x~,
            y~,
            button~,
            click_count~,
            modifiers~,
          ),
        )
      } else {
        Ok(
          HostEvent::PointerUp(
            pointer_id~,
            x~,
            y~,
            button~,
            click_count~,
            modifiers~,
          ),
        )
      }
    }
    4 => {
      if pointer_id < 0 {
        return Err(ProtocolError::InvalidValue(offset=16))
      }
      if check_zero_i32_at(bytes, 20) is Err(e) {
        return Err(e)
      }
      if check_zero_i32_at(bytes, 24) is Err(e) {
        return Err(e)
      }
      if check_zero_i32_at(bytes, 28) is Err(e) {
        return Err(e)
      }
      if check_zero_u64_at(bytes, 32) is Err(e) {
        return Err(e)
      }
      if check_zero_u64_at(bytes, 40) is Err(e) {
        return Err(e)
      }
      if check_zero_u64_at(bytes, 48) is Err(e) {
        return Err(e)
      }
      Ok(HostEvent::PointerLeaveViewport(pointer_id~))
    }
    5 => {
      if check_zero_i32_at(bytes, 16) is Err(e) {
        return Err(e)
      }
      if check_zero_i32_at(bytes, 20) is Err(e) {
        return Err(e)
      }
      if check_zero_i32_at(bytes, 24) is Err(e) {
        return Err(e)
      }
      if check_zero_i32_at(bytes, 28) is Err(e) {
        return Err(e)
      }
      let width = match read_finite_double_at(bytes, 32) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let height = match read_finite_double_at(bytes, 40) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let scale_factor = match read_finite_double_at(bytes, 48) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      if width <= 0.0 {
        return Err(ProtocolError::InvalidValue(offset=32))
      }
      if height <= 0.0 {
        return Err(ProtocolError::InvalidValue(offset=40))
      }
      if scale_factor <= 0.0 {
        return Err(ProtocolError::InvalidValue(offset=48))
      }
      Ok(HostEvent::Resize(width~, height~, scale_factor~))
    }
    6 | 7 | 8 | 9 | 10 => {
      if check_zero_i32_at(bytes, 16) is Err(e) {
        return Err(e)
      }
      if check_zero_i32_at(bytes, 20) is Err(e) {
        return Err(e)
      }
      if check_zero_i32_at(bytes, 24) is Err(e) {
        return Err(e)
      }
      if check_zero_i32_at(bytes, 28) is Err(e) {
        return Err(e)
      }
      if check_zero_u64_at(bytes, 32) is Err(e) {
        return Err(e)
      }
      if check_zero_u64_at(bytes, 40) is Err(e) {
        return Err(e)
      }
      if check_zero_u64_at(bytes, 48) is Err(e) {
        return Err(e)
      }
      match tag {
        6 => Ok(HostEvent::Close)
        7 => Ok(HostEvent::TriggerClearLastNode)
        8 => Ok(HostEvent::TriggerVisualOnlyUpdate)
        9 => Ok(HostEvent::IdleTick)
        _ => Ok(HostEvent::SurfaceLost)
      }
    }
    11 => {
      if pointer_id < PROBE_STEP_MIN || pointer_id > PROBE_STEP_MAX {
        return Err(ProtocolError::InvalidValue(offset=16))
      }
      if check_zero_i32_at(bytes, 20) is Err(e) {
        return Err(e)
      }
      if check_zero_i32_at(bytes, 24) is Err(e) {
        return Err(e)
      }
      if check_zero_i32_at(bytes, 28) is Err(e) {
        return Err(e)
      }
      if check_zero_u64_at(bytes, 32) is Err(e) {
        return Err(e)
      }
      if check_zero_u64_at(bytes, 40) is Err(e) {
        return Err(e)
      }
      if check_zero_u64_at(bytes, 48) is Err(e) {
        return Err(e)
      }
      Ok(HostEvent::ProbeStep(step=pointer_id))
    }
    12 => {
      if pointer_id < 0 {
        return Err(ProtocolError::InvalidValue(offset=16))
      }
      if check_zero_i32_at(bytes, 20) is Err(e) {
        return Err(e)
      }
      if check_zero_i32_at(bytes, 24) is Err(e) {
        return Err(e)
      }
      if check_valid_modifiers(modifiers, 28) is Err(e) {
        return Err(e)
      }
      let x = match read_finite_double_at(bytes, 32) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let y = match read_finite_double_at(bytes, 40) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let delta_x = match read_finite_double_at(bytes, 48) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let delta_y = match read_finite_double_at(bytes, 56) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      Ok(
        HostEvent::PointerWheel(
          pointer_id~,
          x~,
          y~,
          delta_x~,
          delta_y~,
          modifiers~,
        ),
      )
    }
    13 => {
      if pointer_id < 0 {
        return Err(ProtocolError::InvalidValue(offset=16))
      }
      if check_zero_i32_at(bytes, 20) is Err(e) {
        return Err(e)
      }
      if check_zero_i32_at(bytes, 24) is Err(e) {
        return Err(e)
      }
      if check_zero_i32_at(bytes, 28) is Err(e) {
        return Err(e)
      }
      if check_zero_u64_at(bytes, 32) is Err(e) {
        return Err(e)
      }
      if check_zero_u64_at(bytes, 40) is Err(e) {
        return Err(e)
      }
      if check_zero_u64_at(bytes, 48) is Err(e) {
        return Err(e)
      }
      Ok(HostEvent::PointerCancel(pointer_id~))
    }
    14 | 18 | 19 => {
      if check_zero_i32_at(bytes, 16) is Err(e) {
        return Err(e)
      }
      if check_zero_i32_at(bytes, 20) is Err(e) {
        return Err(e)
      }
      if check_zero_i32_at(bytes, 24) is Err(e) {
        return Err(e)
      }
      if check_zero_i32_at(bytes, 28) is Err(e) {
        return Err(e)
      }
      if check_zero_u64_at(bytes, 32) is Err(e) {
        return Err(e)
      }
      if check_zero_u64_at(bytes, 40) is Err(e) {
        return Err(e)
      }
      if check_zero_u64_at(bytes, 48) is Err(e) {
        return Err(e)
      }
      match tag {
        14 => Ok(HostEvent::CaretBlinkTick)
        18 => Ok(HostEvent::ImeUnmarkText)
        _ => Ok(HostEvent::ImeCancelComposition)
      }
    }
    15 | 16 | 17 | 20 | 22 | 23 => {
      let utf16_len = read_i32_le_at(bytes, 32)
      if utf16_len < 0 {
        return Err(ProtocolError::NegativeCount(offset=32, value=utf16_len))
      }
      if utf16_len > HOST_EVENT_MAX_UTF16_LEN {
        return Err(ProtocolError::InvalidValue(offset=32))
      }
      let expected_len = host_event_aligned_bytes(utf16_len)
      if declared_len != expected_len {
        return Err(
          ProtocolError::LengthMismatch(
            expected=expected_len,
            actual=declared_len,
          ),
        )
      }
      if len < expected_len {
        return Err(ProtocolError::TruncatedPayload(offset=len))
      }
      if len > expected_len {
        return Err(ProtocolError::TrailingBytes(offset=expected_len))
      }
      if check_zero_i32_at(bytes, 36) is Err(e) {
        return Err(e)
      }
      if check_zero_u64_at(bytes, 40) is Err(e) {
        return Err(e)
      }
      if check_zero_u64_at(bytes, 48) is Err(e) {
        return Err(e)
      }
      match tag {
        15 => {
          if validate_key_fields(pointer_id, button_tag, click_count, modifiers)
            is Err(e) {
            return Err(e)
          }
          let text = match read_utf16le_padded(bytes, utf16_len, expected_len) {
            Ok(s) => s
            Err(e) => return Err(e)
          }
          Ok(
            HostEvent::KeyEvent(
              key_kind=pointer_id,
              key_code_tag=button_tag,
              key_arg=click_count,
              modifiers~,
              text~,
            ),
          )
        }
        16 => {
          if pointer_id < 0 {
            return Err(ProtocolError::NegativeCount(offset=16, value=pointer_id))
          }
          if button_tag < 0 {
            return Err(ProtocolError::NegativeCount(offset=20, value=button_tag))
          }
          if validate_replacement_range(click_count, modifiers, 24, 28)
            is Err(e) {
            return Err(e)
          }
          let text = match read_utf16le_padded(bytes, utf16_len, expected_len) {
            Ok(s) => s
            Err(e) => return Err(e)
          }
          Ok(
            HostEvent::ImeSetMarkedText(
              text~,
              sub_sel_start=pointer_id,
              sub_sel_len=button_tag,
              rep_start=click_count,
              rep_len=modifiers,
            ),
          )
        }
        17 => {
          if pointer_id < 0 {
            return Err(ProtocolError::NegativeCount(offset=16, value=pointer_id))
          }
          if check_zero_i32_at(bytes, 20) is Err(e) {
            return Err(e)
          }
          if check_zero_i32_at(bytes, 24) is Err(e) {
            return Err(e)
          }
          if check_zero_i32_at(bytes, 28) is Err(e) {
            return Err(e)
          }
          let text = match read_utf16le_padded(bytes, utf16_len, expected_len) {
            Ok(s) => s
            Err(e) => return Err(e)
          }
          Ok(HostEvent::ImeUpdateComposition(text~, cursor_pos=pointer_id))
        }
        20 => {
          if validate_replacement_range(pointer_id, button_tag, 16, 20)
            is Err(e) {
            return Err(e)
          }
          if check_zero_i32_at(bytes, 24) is Err(e) {
            return Err(e)
          }
          if check_zero_i32_at(bytes, 28) is Err(e) {
            return Err(e)
          }
          let text = match read_utf16le_padded(bytes, utf16_len, expected_len) {
            Ok(s) => s
            Err(e) => return Err(e)
          }
          Ok(
            HostEvent::ImeInsertText(
              text~,
              rep_start=pointer_id,
              rep_len=button_tag,
            ),
          )
        }
        22 => {
          if check_zero_i32_at(bytes, 16) is Err(e) {
            return Err(e)
          }
          if check_zero_i32_at(bytes, 20) is Err(e) {
            return Err(e)
          }
          if check_zero_i32_at(bytes, 24) is Err(e) {
            return Err(e)
          }
          if check_zero_i32_at(bytes, 28) is Err(e) {
            return Err(e)
          }
          let text = match read_utf16le_padded(bytes, utf16_len, expected_len) {
            Ok(s) => s
            Err(e) => return Err(e)
          }
          Ok(HostEvent::ClipboardPaste(text~))
        }
        _ => {
          if pointer_id < 1 {
            return Err(ProtocolError::InvalidValue(offset=16))
          }
          if button_tag < A11Y_ACTION_MIN || button_tag > A11Y_ACTION_MAX {
            return Err(ProtocolError::InvalidEnumTag(offset=20, tag=button_tag))
          }
          if check_zero_i32_at(bytes, 24) is Err(e) {
            return Err(e)
          }
          if check_zero_i32_at(bytes, 28) is Err(e) {
            return Err(e)
          }
          if button_tag != A11Y_ACTION_SET_VALUE && utf16_len != 0 {
            return Err(ProtocolError::InvalidValue(offset=32))
          }
          let text = match read_utf16le_padded(bytes, utf16_len, expected_len) {
            Ok(s) => s
            Err(e) => return Err(e)
          }
          Ok(
            HostEvent::A11yAction(
              node_id=pointer_id,
              action=button_tag,
              text~,
            ),
          )
        }
      }
    }
    21 => {
      if pointer_id < WORKSPACE_ACTION_MIN || pointer_id > WORKSPACE_ACTION_MAX {
        return Err(ProtocolError::InvalidEnumTag(offset=16, tag=pointer_id))
      }
      if check_zero_i32_at(bytes, 28) is Err(e) {
        return Err(e)
      }
      if check_zero_u64_at(bytes, 32) is Err(e) {
        return Err(e)
      }
      if check_zero_u64_at(bytes, 40) is Err(e) {
        return Err(e)
      }
      if check_zero_u64_at(bytes, 48) is Err(e) {
        return Err(e)
      }
      Ok(
        HostEvent::WorkspaceAction(
          action=pointer_id,
          arg0=button_tag,
          arg1=click_count,
        ),
      )
    }
    24 => {
      if pointer_id < 1 {
        return Err(ProtocolError::InvalidValue(offset=16))
      }
      if button_tag < MENU_COMMAND_SOURCE_MIN ||
        button_tag > MENU_COMMAND_SOURCE_MAX {
        return Err(ProtocolError::InvalidEnumTag(offset=20, tag=button_tag))
      }
      if check_zero_i32_at(bytes, 24) is Err(e) {
        return Err(e)
      }
      if check_zero_i32_at(bytes, 28) is Err(e) {
        return Err(e)
      }
      if check_zero_u64_at(bytes, 32) is Err(e) {
        return Err(e)
      }
      if check_zero_u64_at(bytes, 40) is Err(e) {
        return Err(e)
      }
      if check_zero_u64_at(bytes, 48) is Err(e) {
        return Err(e)
      }
      Ok(HostEvent::MenuCommand(command_id=pointer_id, source=button_tag))
    }
    27 => {
      if check_zero_i32_at(bytes, 16) is Err(e) {
        return Err(e)
      }
      if check_zero_i32_at(bytes, 20) is Err(e) {
        return Err(e)
      }
      if check_zero_i32_at(bytes, 24) is Err(e) {
        return Err(e)
      }
      if check_zero_i32_at(bytes, 28) is Err(e) {
        return Err(e)
      }
      if check_zero_u64_at(bytes, 32) is Err(e) {
        return Err(e)
      }
      if check_zero_u64_at(bytes, 40) is Err(e) {
        return Err(e)
      }
      if check_zero_u64_at(bytes, 48) is Err(e) {
        return Err(e)
      }
      Ok(HostEvent::DragLeave)
    }
    25 | 26 | 28 => {
      if (pointer_id & DROP_EFFECT_VALID_MASK.lnot()) != 0 {
        return Err(ProtocolError::InvalidFlags(offset=16, flags=pointer_id))
      }
      if (button_tag & DRAG_DATA_VALID_MASK.lnot()) != 0 {
        return Err(ProtocolError::InvalidFlags(offset=20, flags=button_tag))
      }
      if check_zero_i32_at(bytes, 24) is Err(e) {
        return Err(e)
      }
      if check_valid_modifiers(modifiers, 28) is Err(e) {
        return Err(e)
      }
      let x = match read_finite_double_at(bytes, 32) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let y = match read_finite_double_at(bytes, 40) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      if check_zero_u64_at(bytes, 48) is Err(e) {
        return Err(e)
      }
      let text_u16 = read_i32_le_at(bytes, 56)
      if text_u16 < 0 {
        return Err(ProtocolError::NegativeCount(offset=56, value=text_u16))
      }
      if text_u16 > HOST_EVENT_MAX_UTF16_LEN {
        return Err(ProtocolError::InvalidValue(offset=56))
      }
      if (button_tag & DRAG_DATA_TEXT) == 0 && text_u16 != 0 {
        return Err(ProtocolError::InvalidValue(offset=56))
      }
      let path_count = read_i32_le_at(bytes, 60)
      if path_count < 0 {
        return Err(ProtocolError::NegativeCount(offset=60, value=path_count))
      }
      if path_count > HOST_EVENT_MAX_DRAG_PATHS {
        return Err(ProtocolError::InvalidValue(offset=60))
      }
      if (button_tag & DRAG_DATA_FILES) == 0 && path_count != 0 {
        return Err(ProtocolError::InvalidValue(offset=60))
      }
      let text_aligned64 = ((text_u16.to_int64() + 1L) / 2L) * 4L
      let after_text64 = HOST_EVENT_DRAG_MIN_BYTES.to_int64() + text_aligned64
      if after_text64 + path_count.to_int64() * 4L > declared_len.to_int64() {
        return Err(ProtocolError::TruncatedPayload(offset=declared_len))
      }
      let text = read_utf16le_slice(bytes, HOST_EVENT_DRAG_MIN_BYTES, text_u16)
      let text_raw_end = HOST_EVENT_DRAG_MIN_BYTES + text_u16 * 2
      let mut pos = after_text64.to_int()
      for p = text_raw_end; p < pos; p = p + 1 {
        if bytes[p] != b'\x00' {
          return Err(ProtocolError::NonZeroPadding(offset=p))
        }
      }
      let paths : Array[String] = Array(capacity=path_count)
      for _i = 0; _i < path_count; _i = _i + 1 {
        if pos.to_int64() + 4L > declared_len.to_int64() {
          return Err(ProtocolError::TruncatedPayload(offset=declared_len))
        }
        let pl = read_i32_le_at(bytes, pos)
        if pl < 0 {
          return Err(ProtocolError::NegativeCount(offset=pos, value=pl))
        }
        if pl > HOST_EVENT_MAX_UTF16_LEN {
          return Err(ProtocolError::InvalidValue(offset=pos))
        }
        let p_aligned64 = ((pl.to_int64() + 1L) / 2L) * 4L
        let next_pos64 = pos.to_int64() + 4L + p_aligned64
        if next_pos64 > declared_len.to_int64() {
          return Err(ProtocolError::TruncatedPayload(offset=declared_len))
        }
        let str_off = pos + 4
        let path_str = read_utf16le_slice(bytes, str_off, pl)
        let raw_end = str_off + pl * 2
        let next_pos = next_pos64.to_int()
        for p = raw_end; p < next_pos; p = p + 1 {
          if bytes[p] != b'\x00' {
            return Err(ProtocolError::NonZeroPadding(offset=p))
          }
        }
        paths.push(path_str)
        pos = next_pos
      }
      let expected_len64 = ((pos.to_int64() + 7L) / 8L) * 8L
      let expected_len = expected_len64.to_int()
      if declared_len != expected_len {
        return Err(
          ProtocolError::LengthMismatch(
            expected=expected_len,
            actual=declared_len,
          ),
        )
      }
      for p = pos; p < expected_len; p = p + 1 {
        if bytes[p] != b'\x00' {
          return Err(ProtocolError::NonZeroPadding(offset=p))
        }
      }
      if tag == EVENT_TAG_DRAG_ENTER {
        Ok(
          HostEvent::DragEnter(
            x~,
            y~,
            allowed_effects=pointer_id,
            data_kind=button_tag,
            modifiers~,
            text~,
            paths~,
          ),
        )
      } else if tag == EVENT_TAG_DRAG_OVER {
        Ok(
          HostEvent::DragOver(
            x~,
            y~,
            allowed_effects=pointer_id,
            data_kind=button_tag,
            modifiers~,
            text~,
            paths~,
          ),
        )
      } else {
        Ok(
          HostEvent::DragDrop(
            x~,
            y~,
            allowed_effects=pointer_id,
            data_kind=button_tag,
            modifiers~,
            text~,
            paths~,
          ),
        )
      }
    }
    29 => {
      if pointer_id < 0 {
        return Err(ProtocolError::InvalidValue(offset=16))
      }
      if button_tag != 0 && button_tag != 1 {
        return Err(ProtocolError::InvalidValue(offset=20))
      }
      if check_zero_i32_at(bytes, 24) is Err(e) {
        return Err(e)
      }
      if check_zero_i32_at(bytes, 28) is Err(e) {
        return Err(e)
      }
      if check_zero_u64_at(bytes, 32) is Err(e) {
        return Err(e)
      }
      if check_zero_u64_at(bytes, 40) is Err(e) {
        return Err(e)
      }
      if check_zero_u64_at(bytes, 48) is Err(e) {
        return Err(e)
      }
      Ok(
        HostEvent::ExternalFocusChanged(
          slot_id=pointer_id,
          focused=button_tag != 0,
        ),
      )
    }
    30 => {
      if check_zero_i32_at(bytes, 16) is Err(e) {
        return Err(e)
      }
      if check_zero_i32_at(bytes, 20) is Err(e) {
        return Err(e)
      }
      if check_zero_i32_at(bytes, 24) is Err(e) {
        return Err(e)
      }
      if check_zero_i32_at(bytes, 28) is Err(e) {
        return Err(e)
      }
      if check_zero_u64_at(bytes, 32) is Err(e) {
        return Err(e)
      }
      if check_zero_u64_at(bytes, 40) is Err(e) {
        return Err(e)
      }
      if check_zero_u64_at(bytes, 48) is Err(e) {
        return Err(e)
      }
      Ok(HostEvent::CloseRequested)
    }
    31 => {
      if pointer_id < 1 {
        return Err(ProtocolError::InvalidValue(offset=16))
      }
      if check_zero_i32_at(bytes, 20) is Err(e) {
        return Err(e)
      }
      if check_zero_i32_at(bytes, 24) is Err(e) {
        return Err(e)
      }
      if check_zero_i32_at(bytes, 28) is Err(e) {
        return Err(e)
      }
      if check_zero_u64_at(bytes, 32) is Err(e) {
        return Err(e)
      }
      if check_zero_u64_at(bytes, 40) is Err(e) {
        return Err(e)
      }
      if check_zero_u64_at(bytes, 48) is Err(e) {
        return Err(e)
      }
      Ok(HostEvent::ChildPopupDismissRequested(popup_id=pointer_id))
    }
    32 => {
      if pointer_id != 0 && pointer_id != 1 {
        return Err(ProtocolError::InvalidValue(offset=16))
      }
      if check_zero_i32_at(bytes, 20) is Err(e) {
        return Err(e)
      }
      if check_zero_i32_at(bytes, 24) is Err(e) {
        return Err(e)
      }
      if check_zero_i32_at(bytes, 28) is Err(e) {
        return Err(e)
      }
      if check_zero_u64_at(bytes, 32) is Err(e) {
        return Err(e)
      }
      if check_zero_u64_at(bytes, 40) is Err(e) {
        return Err(e)
      }
      if check_zero_u64_at(bytes, 48) is Err(e) {
        return Err(e)
      }
      Ok(HostEvent::SystemAppearanceChanged(dark=pointer_id != 0))
    }
    _ => Err(ProtocolError::InvalidEnumTag(offset=8, tag~))
  }
}

///|
/// Computes the 8-byte aligned byte offset where the embedded `@locus` display
/// frame begins for the given `acquired_count` and `retired_count` (per N-01).
pub fn frame_commit_display_offset(
  acquired_count : Int32,
  retired_count : Int32,
) -> Int32 {
  let id_count = acquired_count + retired_count
  let pad_bytes = if (id_count & 1) == 1 { 4 } else { 0 }
  FRAME_COMMIT_HEADER_BYTES + id_count * 4 + pad_bytes
}

///|
fn validate_frame_commit_flags(flags : Int32) -> Result[Unit, ProtocolError] {
  if flags == FRAME_FLAG_IS_NOOP ||
    flags == FRAME_FLAG_HAS_DAMAGE ||
    flags == (FRAME_FLAG_HAS_DAMAGE | FRAME_FLAG_HAS_OPS) {
    Ok(())
  } else {
    Err(ProtocolError::InvalidFlags(offset=12, flags~))
  }
}

///|
fn build_frame_commit_flags(
  is_noop : Bool,
  has_damage : Bool,
  has_ops : Bool,
) -> Int32 {
  let mut flags : Int32 = 0
  if is_noop {
    flags = flags | FRAME_FLAG_IS_NOOP
  }
  if has_damage {
    flags = flags | FRAME_FLAG_HAS_DAMAGE
  }
  if has_ops {
    flags = flags | FRAME_FLAG_HAS_OPS
  }
  flags
}

///|
fn prepare_frame_commit_header(
  frame_seq : Int32,
  flags : Int32,
  cursor : CursorKind,
  scene_acquired_ids : Array[Int32],
  scene_retired_ids : Array[Int32],
  display_len : Int32,
) -> Result[Buffer, ProtocolError] {
  if frame_seq < 0 {
    return Err(ProtocolError::NegativeCount(offset=8, value=frame_seq))
  }
  if validate_frame_commit_flags(flags) is Err(e) {
    return Err(e)
  }
  if display_len < @locus.WIRE_HEADER_BYTES {
    return Err(ProtocolError::InvalidValue(offset=28))
  }
  if display_len % WIRE_ALIGNMENT != 0 {
    return Err(ProtocolError::UnalignedLength(display_len))
  }
  let acq_count = scene_acquired_ids.length()
  let ret_count = scene_retired_ids.length()
  for i = 0; i < acq_count; i = i + 1 {
    let raw_id = scene_acquired_ids[i]
    if raw_id < SHAPED_TEXT_ID_MIN {
      return Err(
        ProtocolError::InvalidShapedTextId(
          offset=FRAME_COMMIT_HEADER_BYTES + i * 4,
          raw_id~,
        ),
      )
    }
  }
  for i = 0; i < ret_count; i = i + 1 {
    let raw_id = scene_retired_ids[i]
    if raw_id < SHAPED_TEXT_ID_MIN {
      return Err(
        ProtocolError::InvalidShapedTextId(
          offset=FRAME_COMMIT_HEADER_BYTES + (acq_count + i) * 4,
          raw_id~,
        ),
      )
    }
  }
  let display_offset = frame_commit_display_offset(acq_count, ret_count)
  let total_bytes = display_offset + display_len
  let buf = Buffer(capacity=total_bytes)
  write_u32_le(buf, FRAME_COMMIT_MAGIC)
  write_i32_le(buf, PROTOCOL_VERSION)
  write_i32_le(buf, frame_seq)
  write_i32_le(buf, flags)
  write_i32_le(buf, cursor.to_tag())
  write_i32_le(buf, acq_count)
  write_i32_le(buf, ret_count)
  write_i32_le(buf, display_len)
  write_i32_le(buf, total_bytes)
  write_i32_le(buf, 0)
  for i = 0; i < acq_count; i = i + 1 {
    write_i32_le(buf, scene_acquired_ids[i])
  }
  for i = 0; i < ret_count; i = i + 1 {
    write_i32_le(buf, scene_retired_ids[i])
  }
  if ((acq_count + ret_count) & 1) == 1 {
    write_i32_le(buf, 0)
  }
  Ok(buf)
}

///|
/// Encodes a `FrameCommit` directly from a zero-copy `BytesView` of the
/// embedded `@locus` display frame into an 8-byte naturally aligned
/// little-endian wire buffer.
pub fn encode_frame_commit_view(
  frame_seq~ : Int32,
  is_noop~ : Bool,
  has_damage~ : Bool,
  has_ops~ : Bool,
  cursor~ : CursorKind,
  scene_acquired_ids~ : Array[Int32],
  scene_retired_ids~ : Array[Int32],
  display_frame_view~ : BytesView,
) -> Result[Bytes, ProtocolError] {
  let flags = build_frame_commit_flags(is_noop, has_damage, has_ops)
  let buf = match
    prepare_frame_commit_header(
      frame_seq,
      flags,
      cursor,
      scene_acquired_ids,
      scene_retired_ids,
      display_frame_view.length(),
    ) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  buf.write_bytesview(display_frame_view)
  Ok(buf.to_bytes())
}

///|
/// Encodes a `FrameCommit` directly from a zero-copy `ArrayView[Byte]` (such as
/// `@locus.WireEncoder::encode_view`) into an 8-byte naturally aligned
/// little-endian wire buffer without intermediate `Bytes` allocation.
pub fn encode_frame_commit_byte_view(
  frame_seq~ : Int32,
  is_noop~ : Bool,
  has_damage~ : Bool,
  has_ops~ : Bool,
  cursor~ : CursorKind,
  scene_acquired_ids~ : Array[Int32],
  scene_retired_ids~ : Array[Int32],
  display_frame_view~ : ArrayView[Byte],
) -> Result[Bytes, ProtocolError] {
  let flags = build_frame_commit_flags(is_noop, has_damage, has_ops)
  let buf = match
    prepare_frame_commit_header(
      frame_seq,
      flags,
      cursor,
      scene_acquired_ids,
      scene_retired_ids,
      display_frame_view.length(),
    ) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  for b in display_frame_view {
    buf.write_byte(b)
  }
  Ok(buf.to_bytes())
}

///|
/// Encodes a `FrameCommit` into an 8-byte naturally aligned little-endian wire buffer.
/// When `(scene_acquired_ids.length() + scene_retired_ids.length())` is odd, an
/// explicit 4-byte zero padding is emitted before the embedded `@locus` display frame.
pub fn encode_frame_commit(
  commit : FrameCommit,
) -> Result[Bytes, ProtocolError] {
  if commit.frame_seq < 0 {
    return Err(ProtocolError::NegativeCount(offset=8, value=commit.frame_seq))
  }
  if validate_frame_commit_flags(commit.flags) is Err(e) {
    return Err(e)
  }
  encode_frame_commit_view(
    frame_seq=commit.frame_seq,
    is_noop=commit.is_noop(),
    has_damage=commit.has_damage(),
    has_ops=commit.has_ops(),
    cursor=commit.cursor,
    scene_acquired_ids=commit.scene_acquired_ids,
    scene_retired_ids=commit.scene_retired_ids,
    display_frame_view=commit.display_frame_bytes[:],
  )
}

///|
/// Decodes and strictly validates a `FrameCommit` wire buffer, including N-01
/// odd-count zero padding, positive 31-bit `ShapedTextId` ranges, flag consistency,
/// and the embedded `@locus` 8-byte aligned display frame.
pub fn decode_frame_commit(
  bytes : Bytes,
) -> Result[DecodedFrameCommit, ProtocolError] {
  let len = bytes.length()
  if len < FRAME_COMMIT_HEADER_BYTES {
    return Err(ProtocolError::TruncatedHeader)
  }
  let magic = read_u32_le_at(bytes, 0)
  if magic != FRAME_COMMIT_MAGIC {
    return Err(ProtocolError::InvalidMagic(magic))
  }
  let version = read_i32_le_at(bytes, 4)
  if version != PROTOCOL_VERSION {
    return Err(ProtocolError::UnsupportedVersion(version))
  }
  if len % WIRE_ALIGNMENT != 0 {
    return Err(ProtocolError::UnalignedLength(len))
  }
  let frame_seq = read_i32_le_at(bytes, 8)
  if frame_seq < 0 {
    return Err(ProtocolError::NegativeCount(offset=8, value=frame_seq))
  }
  let flags = read_i32_le_at(bytes, 12)
  if validate_frame_commit_flags(flags) is Err(e) {
    return Err(e)
  }
  let cursor_tag = read_i32_le_at(bytes, 16)
  let cursor = match CursorKind::from_tag(cursor_tag) {
    Some(c) => c
    None => return Err(ProtocolError::InvalidEnumTag(offset=16, tag=cursor_tag))
  }
  let acq_count = read_i32_le_at(bytes, 20)
  if acq_count < 0 {
    return Err(ProtocolError::NegativeCount(offset=20, value=acq_count))
  }
  let ret_count = read_i32_le_at(bytes, 24)
  if ret_count < 0 {
    return Err(ProtocolError::NegativeCount(offset=24, value=ret_count))
  }
  let display_len = read_i32_le_at(bytes, 28)
  if display_len < @locus.WIRE_HEADER_BYTES {
    return Err(ProtocolError::InvalidValue(offset=28))
  }
  if display_len % WIRE_ALIGNMENT != 0 {
    return Err(ProtocolError::UnalignedLength(display_len))
  }
  let total_bytes = read_i32_le_at(bytes, 32)
  if check_zero_i32_at(bytes, 36) is Err(e) {
    return Err(e)
  }
  // Check lengths in Int64 to prevent overflow on adversarial counts.
  let id_count64 = acq_count.to_int64() + ret_count.to_int64()
  let pad64 : Int64 = if (id_count64 & 1L) == 1L { 4L } else { 0L }
  let display_offset64 = FRAME_COMMIT_HEADER_BYTES.to_int64() +
    id_count64 * 4L +
    pad64
  let expected_total64 = display_offset64 + display_len.to_int64()
  if expected_total64 != total_bytes.to_int64() {
    let expected_i32 = if expected_total64 > 2147483647L {
      2147483647
    } else {
      expected_total64.to_int()
    }
    return Err(
      ProtocolError::LengthMismatch(expected=expected_i32, actual=total_bytes),
    )
  }
  if len < total_bytes {
    return Err(ProtocolError::TruncatedPayload(offset=len))
  }
  if len > total_bytes {
    return Err(ProtocolError::TrailingBytes(offset=total_bytes))
  }
  let display_offset = display_offset64.to_int()
  let scene_acquired_ids : Array[Int32] = Array(capacity=acq_count)
  let mut cursor_pos = FRAME_COMMIT_HEADER_BYTES
  for i = 0; i < acq_count; i = i + 1 {
    let raw_id = read_i32_le_at(bytes, cursor_pos)
    if raw_id < SHAPED_TEXT_ID_MIN {
      return Err(ProtocolError::InvalidShapedTextId(offset=cursor_pos, raw_id~))
    }
    scene_acquired_ids.push(raw_id)
    cursor_pos = cursor_pos + 4
  }
  let scene_retired_ids : Array[Int32] = Array(capacity=ret_count)
  for i = 0; i < ret_count; i = i + 1 {
    let raw_id = read_i32_le_at(bytes, cursor_pos)
    if raw_id < SHAPED_TEXT_ID_MIN {
      return Err(ProtocolError::InvalidShapedTextId(offset=cursor_pos, raw_id~))
    }
    scene_retired_ids.push(raw_id)
    cursor_pos = cursor_pos + 4
  }
  if ((acq_count + ret_count) & 1) == 1 {
    if check_zero_i32_at(bytes, cursor_pos) is Err(e) {
      return Err(e)
    }
    cursor_pos = cursor_pos + 4
  }
  let display_view = bytes[display_offset:display_offset + display_len]
  let display_frame = match @locus.decode_frame_view(display_view) {
    Ok(f) => f
    Err(e) => return Err(ProtocolError::EmbeddedDisplayFrameError(e))
  }
  // Cross-check envelope flags against decoded @locus DisplayFrame invariants.
  let expected_flags = (if display_frame.is_noop() {
      FRAME_FLAG_IS_NOOP
    } else {
      0
    }) |
    (if display_frame.has_damage() { FRAME_FLAG_HAS_DAMAGE } else { 0 }) |
    (if display_frame.has_ops() { FRAME_FLAG_HAS_OPS } else { 0 })
  if flags != expected_flags {
    return Err(ProtocolError::InvalidFlags(offset=12, flags~))
  }
  let display_frame_bytes = display_view.to_owned()
  Ok({
    frame_seq,
    flags,
    cursor,
    scene_acquired_ids,
    scene_retired_ids,
    display_frame_offset: display_offset,
    display_frame_bytes,
    display_frame,
  })
}

///|
fn check_zero_double_bits(
  v : Double,
  offset : Int32,
) -> Result[Unit, ProtocolError] {
  if v.reinterpret_as_uint64() != 0UL {
    Err(ProtocolError::NonZeroPadding(offset~))
  } else {
    Ok(())
  }
}

///|
/// Single authoritative field validator shared by `encode_text_measure_query`
/// and `decode_text_measure_query` so encode and decode never drift (including
/// IEEE-754 `-0.0` in all 3 conditional double slots).
fn validate_text_measure_query(
  query : TextMeasureQueryWire,
) -> Result[Unit, ProtocolError] {
  if query.font_weight < 1 || query.font_weight > 1000 {
    return Err(ProtocolError::InvalidValue(offset=8))
  }
  if query.font_style_tag < 0 || query.font_style_tag > 1 {
    return Err(
      ProtocolError::InvalidEnumTag(offset=12, tag=query.font_style_tag),
    )
  }
  if query.wrap_mode_tag < 0 || query.wrap_mode_tag > 2 {
    return Err(
      ProtocolError::InvalidEnumTag(offset=16, tag=query.wrap_mode_tag),
    )
  }
  if query.line_height_kind < 0 || query.line_height_kind > 2 {
    return Err(
      ProtocolError::InvalidEnumTag(offset=20, tag=query.line_height_kind),
    )
  }
  if query.max_lines < 0 {
    return Err(ProtocolError::NegativeCount(offset=24, value=query.max_lines))
  }
  if query.avail_width_kind < 0 || query.avail_width_kind > 2 {
    return Err(
      ProtocolError::InvalidEnumTag(offset=28, tag=query.avail_width_kind),
    )
  }
  if query.avail_height_kind < 0 || query.avail_height_kind > 2 {
    return Err(
      ProtocolError::InvalidEnumTag(offset=32, tag=query.avail_height_kind),
    )
  }
  if !is_finite_double(query.font_size) {
    return Err(ProtocolError::NonFiniteFloat(offset=40))
  }
  if query.font_size <= 0.0 {
    return Err(ProtocolError::InvalidValue(offset=40))
  }
  if !is_finite_double(query.line_height_value) {
    return Err(ProtocolError::NonFiniteFloat(offset=48))
  }
  if query.line_height_kind == 0 {
    if check_zero_double_bits(query.line_height_value, 48) is Err(e) {
      return Err(e)
    }
  } else if query.line_height_value <= 0.0 {
    return Err(ProtocolError::InvalidValue(offset=48))
  }
  if !is_finite_double(query.avail_width_value) {
    return Err(ProtocolError::NonFiniteFloat(offset=56))
  }
  if query.avail_width_kind == 0 {
    if query.avail_width_value < 0.0 {
      return Err(ProtocolError::InvalidValue(offset=56))
    }
  } else if check_zero_double_bits(query.avail_width_value, 56) is Err(e) {
    return Err(e)
  }
  if !is_finite_double(query.avail_height_value) {
    return Err(ProtocolError::NonFiniteFloat(offset=64))
  }
  if query.avail_height_kind == 0 {
    if query.avail_height_value < 0.0 {
      return Err(ProtocolError::InvalidValue(offset=64))
    }
  } else if check_zero_double_bits(query.avail_height_value, 64) is Err(e) {
    return Err(e)
  }
  Ok(())
}

///|
/// Encodes synchronous text measurement query scalar parameters (`72` bytes, `% 8 == 0`).
pub fn encode_text_measure_query(
  query : TextMeasureQueryWire,
) -> Result[Bytes, ProtocolError] {
  if validate_text_measure_query(query) is Err(e) {
    return Err(e)
  }
  let buf = Buffer(capacity=TEXT_MEASURE_QUERY_BYTES)
  write_u32_le(buf, TEXT_MEASURE_QUERY_MAGIC)
  write_i32_le(buf, PROTOCOL_VERSION)
  write_i32_le(buf, query.font_weight)
  write_i32_le(buf, query.font_style_tag)
  write_i32_le(buf, query.wrap_mode_tag)
  write_i32_le(buf, query.line_height_kind)
  write_i32_le(buf, query.max_lines)
  write_i32_le(buf, query.avail_width_kind)
  write_i32_le(buf, query.avail_height_kind)
  write_i32_le(buf, 0)
  write_f64_le(buf, query.font_size)
  write_f64_le(buf, query.line_height_value)
  write_f64_le(buf, query.avail_width_value)
  write_f64_le(buf, query.avail_height_value)
  Ok(buf.to_bytes())
}

///|
/// Decodes and strictly validates a 72-byte `TextMeasureQueryWire` packet.
pub fn decode_text_measure_query(
  bytes : Bytes,
) -> Result[TextMeasureQueryWire, ProtocolError] {
  let len = bytes.length()
  if len < 8 {
    return Err(ProtocolError::TruncatedHeader)
  }
  let magic = read_u32_le_at(bytes, 0)
  if magic != TEXT_MEASURE_QUERY_MAGIC {
    return Err(ProtocolError::InvalidMagic(magic))
  }
  let version = read_i32_le_at(bytes, 4)
  if version != PROTOCOL_VERSION {
    return Err(ProtocolError::UnsupportedVersion(version))
  }
  if len % WIRE_ALIGNMENT != 0 {
    return Err(ProtocolError::UnalignedLength(len))
  }
  if len < TEXT_MEASURE_QUERY_BYTES {
    return Err(ProtocolError::TruncatedPayload(offset=len))
  }
  if len > TEXT_MEASURE_QUERY_BYTES {
    return Err(ProtocolError::TrailingBytes(offset=TEXT_MEASURE_QUERY_BYTES))
  }
  let font_weight = read_i32_le_at(bytes, 8)
  let font_style_tag = read_i32_le_at(bytes, 12)
  let wrap_mode_tag = read_i32_le_at(bytes, 16)
  let line_height_kind = read_i32_le_at(bytes, 20)
  let max_lines = read_i32_le_at(bytes, 24)
  let avail_width_kind = read_i32_le_at(bytes, 28)
  let avail_height_kind = read_i32_le_at(bytes, 32)
  if check_zero_i32_at(bytes, 36) is Err(e) {
    return Err(e)
  }
  let font_size = read_u64_le_at(bytes, 40).reinterpret_as_double()
  let line_height_value = read_u64_le_at(bytes, 48).reinterpret_as_double()
  let avail_width_value = read_u64_le_at(bytes, 56).reinterpret_as_double()
  let avail_height_value = read_u64_le_at(bytes, 64).reinterpret_as_double()
  let query : TextMeasureQueryWire = {
    font_weight,
    font_style_tag,
    wrap_mode_tag,
    line_height_kind,
    max_lines,
    avail_width_kind,
    avail_height_kind,
    font_size,
    line_height_value,
    avail_width_value,
    avail_height_value,
  }
  if validate_text_measure_query(query) is Err(e) {
    return Err(e)
  }
  Ok(query)
}

///|
/// Single authoritative field validator shared by `encode_text_measure_result`
/// and `decode_text_measure_result`.
fn validate_text_measure_result(
  res : TextMeasureResultWire,
) -> Result[Unit, ProtocolError] {
  if res.line_count < 0 {
    return Err(ProtocolError::NegativeCount(offset=8, value=res.line_count))
  }
  if res.shaped_text_id < 0 {
    return Err(
      ProtocolError::InvalidShapedTextId(offset=12, raw_id=res.shaped_text_id),
    )
  }
  if !is_finite_double(res.width) {
    return Err(ProtocolError::NonFiniteFloat(offset=16))
  }
  if res.width < 0.0 {
    return Err(ProtocolError::InvalidValue(offset=16))
  }
  if !is_finite_double(res.height) {
    return Err(ProtocolError::NonFiniteFloat(offset=24))
  }
  if res.height < 0.0 {
    return Err(ProtocolError::InvalidValue(offset=24))
  }
  if !is_finite_double(res.first_baseline) {
    return Err(ProtocolError::NonFiniteFloat(offset=32))
  }
  if res.first_baseline < 0.0 {
    return Err(ProtocolError::InvalidValue(offset=32))
  }
  if !is_finite_double(res.last_baseline) {
    return Err(ProtocolError::NonFiniteFloat(offset=40))
  }
  if res.last_baseline < 0.0 {
    return Err(ProtocolError::InvalidValue(offset=40))
  }
  Ok(())
}

///|
/// Encodes a synchronous text measurement result (`48` bytes, `% 8 == 0`).
pub fn encode_text_measure_result(
  res : TextMeasureResultWire,
) -> Result[Bytes, ProtocolError] {
  if validate_text_measure_result(res) is Err(e) {
    return Err(e)
  }
  let buf = Buffer(capacity=TEXT_MEASURE_RESULT_BYTES)
  write_u32_le(buf, TEXT_MEASURE_RESULT_MAGIC)
  write_i32_le(buf, PROTOCOL_VERSION)
  write_i32_le(buf, res.line_count)
  write_i32_le(buf, res.shaped_text_id)
  write_f64_le(buf, res.width)
  write_f64_le(buf, res.height)
  write_f64_le(buf, res.first_baseline)
  write_f64_le(buf, res.last_baseline)
  Ok(buf.to_bytes())
}

///|
/// Decodes and strictly validates a 48-byte `TextMeasureResultWire` packet.
pub fn decode_text_measure_result(
  bytes : Bytes,
) -> Result[TextMeasureResultWire, ProtocolError] {
  let len = bytes.length()
  if len < 8 {
    return Err(ProtocolError::TruncatedHeader)
  }
  let magic = read_u32_le_at(bytes, 0)
  if magic != TEXT_MEASURE_RESULT_MAGIC {
    return Err(ProtocolError::InvalidMagic(magic))
  }
  let version = read_i32_le_at(bytes, 4)
  if version != PROTOCOL_VERSION {
    return Err(ProtocolError::UnsupportedVersion(version))
  }
  if len % WIRE_ALIGNMENT != 0 {
    return Err(ProtocolError::UnalignedLength(len))
  }
  if len < TEXT_MEASURE_RESULT_BYTES {
    return Err(ProtocolError::TruncatedPayload(offset=len))
  }
  if len > TEXT_MEASURE_RESULT_BYTES {
    return Err(ProtocolError::TrailingBytes(offset=TEXT_MEASURE_RESULT_BYTES))
  }
  let res : TextMeasureResultWire = {
    line_count: read_i32_le_at(bytes, 8),
    shaped_text_id: read_i32_le_at(bytes, 12),
    width: read_u64_le_at(bytes, 16).reinterpret_as_double(),
    height: read_u64_le_at(bytes, 24).reinterpret_as_double(),
    first_baseline: read_u64_le_at(bytes, 32).reinterpret_as_double(),
    last_baseline: read_u64_le_at(bytes, 40).reinterpret_as_double(),
  }
  if validate_text_measure_result(res) is Err(e) {
    return Err(e)
  }
  Ok(res)
}

///|
/// Shared authoritative header validator for `A11yUpdateWire`.
fn validate_a11y_update_header(
  seq : Int32,
  root_id : Int32,
  focused_id : Int32,
  active_modal_id : Int32,
  flags : Int32,
) -> Result[Unit, ProtocolError] {
  if seq < 0 {
    return Err(ProtocolError::NegativeCount(offset=12, value=seq))
  }
  if root_id < 0 {
    return Err(ProtocolError::NegativeCount(offset=16, value=root_id))
  }
  if focused_id < 0 {
    return Err(ProtocolError::NegativeCount(offset=20, value=focused_id))
  }
  if active_modal_id < 0 {
    return Err(ProtocolError::NegativeCount(offset=24, value=active_modal_id))
  }
  if (flags & A11Y_UPDATE_FLAGS_VALID_MASK.lnot()) != 0 {
    return Err(ProtocolError::InvalidFlags(offset=28, flags~))
  }
  Ok(())
}

///|
/// Shared authoritative node record validator for `A11yNodeRecordWire`.
fn validate_a11y_node_record(
  rec : A11yNodeRecordWire,
  rec_off : Int32,
) -> Result[Unit, ProtocolError] {
  if rec.node_id < 1 {
    return Err(ProtocolError::InvalidValue(offset=rec_off))
  }
  if rec.parent_id < 0 {
    return Err(ProtocolError::InvalidValue(offset=rec_off + 4))
  }
  if rec.role_tag < A11Y_ROLE_MIN || rec.role_tag > A11Y_ROLE_MAX {
    return Err(
      ProtocolError::InvalidEnumTag(offset=rec_off + 8, tag=rec.role_tag),
    )
  }
  if (rec.state_flags & A11Y_STATE_VALID_MASK.lnot()) != 0 {
    return Err(
      ProtocolError::InvalidFlags(offset=rec_off + 12, flags=rec.state_flags),
    )
  }
  if (rec.action_mask & A11Y_ACTION_MASK_VALID.lnot()) != 0 {
    return Err(
      ProtocolError::InvalidFlags(offset=rec_off + 16, flags=rec.action_mask),
    )
  }
  if rec.selection_start < 0 {
    return Err(
      ProtocolError::NegativeCount(
        offset=rec_off + 20,
        value=rec.selection_start,
      ),
    )
  }
  if rec.selection_end < 0 {
    return Err(
      ProtocolError::NegativeCount(offset=rec_off + 24, value=rec.selection_end),
    )
  }
  if rec.row_count < 0 {
    return Err(
      ProtocolError::NegativeCount(offset=rec_off + 28, value=rec.row_count),
    )
  }
  if rec.row_index < -1 {
    return Err(ProtocolError::InvalidValue(offset=rec_off + 32))
  }
  if rec.col_count < 0 {
    return Err(
      ProtocolError::NegativeCount(offset=rec_off + 36, value=rec.col_count),
    )
  }
  if rec.col_index < -1 {
    return Err(ProtocolError::InvalidValue(offset=rec_off + 40))
  }
  if rec.tree_level < -1 {
    return Err(ProtocolError::InvalidValue(offset=rec_off + 44))
  }
  let name_u16 = rec.name.length()
  if name_u16 > A11Y_MAX_UTF16_LEN {
    return Err(ProtocolError::InvalidValue(offset=rec_off + 52))
  }
  let value_u16 = rec.value.length()
  if value_u16 > A11Y_MAX_UTF16_LEN {
    return Err(ProtocolError::InvalidValue(offset=rec_off + 56))
  }
  let identifier_u16 = rec.identifier.length()
  if identifier_u16 > A11Y_MAX_UTF16_LEN {
    return Err(ProtocolError::InvalidValue(offset=rec_off + 60))
  }
  if rec.selection_start > value_u16 {
    return Err(ProtocolError::InvalidValue(offset=rec_off + 20))
  }
  if rec.selection_end > value_u16 {
    return Err(ProtocolError::InvalidValue(offset=rec_off + 24))
  }
  if !is_finite_double(rec.bounds_x) {
    return Err(ProtocolError::NonFiniteFloat(offset=rec_off + 64))
  }
  if !is_finite_double(rec.bounds_y) {
    return Err(ProtocolError::NonFiniteFloat(offset=rec_off + 72))
  }
  if !is_finite_double(rec.bounds_width) {
    return Err(ProtocolError::NonFiniteFloat(offset=rec_off + 80))
  }
  if rec.bounds_width < 0.0 {
    return Err(ProtocolError::InvalidValue(offset=rec_off + 80))
  }
  if !is_finite_double(rec.bounds_height) {
    return Err(ProtocolError::NonFiniteFloat(offset=rec_off + 88))
  }
  if rec.bounds_height < 0.0 {
    return Err(ProtocolError::InvalidValue(offset=rec_off + 88))
  }
  let child_count = rec.children.length()
  for i = 0; i < child_count; i = i + 1 {
    if rec.children[i] < 1 {
      return Err(
        ProtocolError::InvalidValue(offset=rec_off + A11Y_NODE_HEADER_BYTES + i * 4),
      )
    }
  }
  Ok(())
}

///|
/// Encodes an `A11yUpdateWire` into an 8-byte aligned little-endian binary packet
/// (`"PRMA"` v1): 40B top-level header + 8B-aligned removed IDs + 8B-aligned
/// 96B-header variable-length node upsert records.
pub fn encode_a11y_update(
  update : A11yUpdateWire,
) -> Result[Bytes, ProtocolError] {
  if validate_a11y_update_header(
      update.seq,
      update.root_id,
      update.focused_id,
      update.active_modal_id,
      update.flags,
    )
    is Err(e) {
    return Err(e)
  }
  let remove_count = update.removed_ids.length()
  for i = 0; i < remove_count; i = i + 1 {
    if update.removed_ids[i] < 1 {
      return Err(
        ProtocolError::InvalidValue(offset=A11Y_UPDATE_HEADER_BYTES + i * 4),
      )
    }
  }
  let upsert_count = update.upserts.length()
  let mut cursor64 = a11y_update_upserts_offset(remove_count).to_int64()
  for i = 0; i < upsert_count; i = i + 1 {
    let rec = update.upserts[i]
    let rec_off = cursor64.to_int()
    if validate_a11y_node_record(rec, rec_off) is Err(e) {
      return Err(e)
    }
    let raw_rec64 = A11Y_NODE_HEADER_BYTES.to_int64() +
      rec.children.length().to_int64() * 4L +
      rec.name.length().to_int64() * 2L +
      rec.value.length().to_int64() * 2L +
      rec.identifier.length().to_int64() * 2L
    let aligned_rec64 = ((raw_rec64 + 7L) / 8L) * 8L
    cursor64 = cursor64 + aligned_rec64
    if cursor64 > 2147483647L {
      return Err(ProtocolError::InvalidValue(offset=8))
    }
  }
  let total_bytes = cursor64.to_int()
  let buf = Buffer(capacity=total_bytes)
  // 40-byte top-level header (`10 × i32`)
  write_u32_le(buf, A11Y_UPDATE_MAGIC)
  write_i32_le(buf, PROTOCOL_VERSION)
  write_i32_le(buf, total_bytes)
  write_i32_le(buf, update.seq)
  write_i32_le(buf, update.root_id)
  write_i32_le(buf, update.focused_id)
  write_i32_le(buf, update.active_modal_id)
  write_i32_le(buf, update.flags)
  write_i32_le(buf, upsert_count)
  write_i32_le(buf, remove_count)
  // Removed IDs section + odd-count 4-byte zero pad
  for i = 0; i < remove_count; i = i + 1 {
    write_i32_le(buf, update.removed_ids[i])
  }
  if (remove_count & 1) == 1 {
    write_i32_le(buf, 0)
  }
  // Upsert records
  for i = 0; i < upsert_count; i = i + 1 {
    let rec = update.upserts[i]
    let child_count = rec.children.length()
    let name_u16 = rec.name.length()
    let value_u16 = rec.value.length()
    let identifier_u16 = rec.identifier.length()
    // 96-byte fixed node header (`16 × i32 [0..63]` + `4 × f64 [64..95]`)
    write_i32_le(buf, rec.node_id)
    write_i32_le(buf, rec.parent_id)
    write_i32_le(buf, rec.role_tag)
    write_i32_le(buf, rec.state_flags)
    write_i32_le(buf, rec.action_mask)
    write_i32_le(buf, rec.selection_start)
    write_i32_le(buf, rec.selection_end)
    write_i32_le(buf, rec.row_count)
    write_i32_le(buf, rec.row_index)
    write_i32_le(buf, rec.col_count)
    write_i32_le(buf, rec.col_index)
    write_i32_le(buf, rec.tree_level)
    write_i32_le(buf, child_count)
    write_i32_le(buf, name_u16)
    write_i32_le(buf, value_u16)
    write_i32_le(buf, identifier_u16) // offset +60: identifier UTF-16 code units
    write_f64_le(buf, rec.bounds_x)
    write_f64_le(buf, rec.bounds_y)
    write_f64_le(buf, rec.bounds_width)
    write_f64_le(buf, rec.bounds_height)
    // Variable-length payload: child_ids, name UTF-16 LE, value UTF-16 LE, identifier UTF-16 LE, zero pad
    for c = 0; c < child_count; c = c + 1 {
      write_i32_le(buf, rec.children[c])
    }
    write_utf16le_raw(buf, rec.name)
    write_utf16le_raw(buf, rec.value)
    write_utf16le_raw(buf, rec.identifier)
    let raw_bytes = A11Y_NODE_HEADER_BYTES +
      child_count * 4 +
      name_u16 * 2 +
      value_u16 * 2 +
      identifier_u16 * 2
    let aligned_bytes = ((raw_bytes + 7) / WIRE_ALIGNMENT) * WIRE_ALIGNMENT
    for _p = raw_bytes; _p < aligned_bytes; _p = _p + 1 {
      buf.write_byte(b'\x00')
    }
  }
  Ok(buf.to_bytes())
}

///|
/// Decodes and strictly validates an 8-byte aligned little-endian `A11yUpdateWire`
/// packet (`"PRMA"` v1), rejecting truncation, misalignment, bad magic/version/flags,
/// invalid role/ID/selection/bounds, non-finite floats, and non-zero padding.
pub fn decode_a11y_update(
  bytes : Bytes,
) -> Result[A11yUpdateWire, ProtocolError] {
  let len = bytes.length()
  if len < A11Y_UPDATE_HEADER_BYTES {
    return Err(ProtocolError::TruncatedHeader)
  }
  let magic = read_u32_le_at(bytes, 0)
  if magic != A11Y_UPDATE_MAGIC {
    return Err(ProtocolError::InvalidMagic(magic))
  }
  let version = read_i32_le_at(bytes, 4)
  if version != PROTOCOL_VERSION {
    return Err(ProtocolError::UnsupportedVersion(version))
  }
  if len % WIRE_ALIGNMENT != 0 {
    return Err(ProtocolError::UnalignedLength(len))
  }
  let total_bytes = read_i32_le_at(bytes, 8)
  if total_bytes < A11Y_UPDATE_HEADER_BYTES {
    return Err(
      ProtocolError::LengthMismatch(
        expected=A11Y_UPDATE_HEADER_BYTES,
        actual=total_bytes,
      ),
    )
  }
  if total_bytes % WIRE_ALIGNMENT != 0 {
    return Err(ProtocolError::UnalignedLength(total_bytes))
  }
  if len < total_bytes {
    return Err(ProtocolError::TruncatedPayload(offset=len))
  }
  if len > total_bytes {
    return Err(ProtocolError::TrailingBytes(offset=total_bytes))
  }
  let seq = read_i32_le_at(bytes, 12)
  let root_id = read_i32_le_at(bytes, 16)
  let focused_id = read_i32_le_at(bytes, 20)
  let active_modal_id = read_i32_le_at(bytes, 24)
  let flags = read_i32_le_at(bytes, 28)
  if validate_a11y_update_header(seq, root_id, focused_id, active_modal_id, flags)
    is Err(e) {
    return Err(e)
  }
  let upsert_count = read_i32_le_at(bytes, 32)
  if upsert_count < 0 {
    return Err(ProtocolError::NegativeCount(offset=32, value=upsert_count))
  }
  let remove_count = read_i32_le_at(bytes, 36)
  if remove_count < 0 {
    return Err(ProtocolError::NegativeCount(offset=36, value=remove_count))
  }
  let remove_pad64 : Int64 = if (remove_count & 1) == 1 { 4L } else { 0L }
  let upserts_off64 = A11Y_UPDATE_HEADER_BYTES.to_int64() +
    remove_count.to_int64() * 4L +
    remove_pad64
  if upserts_off64 > total_bytes.to_int64() {
    return Err(ProtocolError::TruncatedPayload(offset=total_bytes))
  }
  let min_upserts_bytes64 = upsert_count.to_int64() *
    A11Y_NODE_HEADER_BYTES.to_int64()
  if upserts_off64 + min_upserts_bytes64 > total_bytes.to_int64() {
    return Err(ProtocolError::TruncatedPayload(offset=total_bytes))
  }
  let removed_ids : Array[Int32] = Array(capacity=remove_count)
  let mut cursor = A11Y_UPDATE_HEADER_BYTES
  for _i = 0; _i < remove_count; _i = _i + 1 {
    let rid = read_i32_le_at(bytes, cursor)
    if rid < 1 {
      return Err(ProtocolError::InvalidValue(offset=cursor))
    }
    removed_ids.push(rid)
    cursor = cursor + 4
  }
  if (remove_count & 1) == 1 {
    if check_zero_i32_at(bytes, cursor) is Err(e) {
      return Err(e)
    }
    cursor = cursor + 4
  }
  let upserts : Array[A11yNodeRecordWire] = Array(capacity=upsert_count)
  for _i = 0; _i < upsert_count; _i = _i + 1 {
    let rec_off = cursor
    if rec_off.to_int64() + A11Y_NODE_HEADER_BYTES.to_int64() >
      total_bytes.to_int64() {
      return Err(ProtocolError::TruncatedPayload(offset=total_bytes))
    }
    let node_id = read_i32_le_at(bytes, rec_off)
    let parent_id = read_i32_le_at(bytes, rec_off + 4)
    let role_tag = read_i32_le_at(bytes, rec_off + 8)
    let state_flags = read_i32_le_at(bytes, rec_off + 12)
    let action_mask = read_i32_le_at(bytes, rec_off + 16)
    let selection_start = read_i32_le_at(bytes, rec_off + 20)
    let selection_end = read_i32_le_at(bytes, rec_off + 24)
    let row_count = read_i32_le_at(bytes, rec_off + 28)
    let row_index = read_i32_le_at(bytes, rec_off + 32)
    let col_count = read_i32_le_at(bytes, rec_off + 36)
    let col_index = read_i32_le_at(bytes, rec_off + 40)
    let tree_level = read_i32_le_at(bytes, rec_off + 44)
    let child_count = read_i32_le_at(bytes, rec_off + 48)
    if child_count < 0 {
      return Err(
        ProtocolError::NegativeCount(offset=rec_off + 48, value=child_count),
      )
    }
    let name_u16 = read_i32_le_at(bytes, rec_off + 52)
    if name_u16 < 0 {
      return Err(
        ProtocolError::NegativeCount(offset=rec_off + 52, value=name_u16),
      )
    }
    if name_u16 > A11Y_MAX_UTF16_LEN {
      return Err(ProtocolError::InvalidValue(offset=rec_off + 52))
    }
    let value_u16 = read_i32_le_at(bytes, rec_off + 56)
    if value_u16 < 0 {
      return Err(
        ProtocolError::NegativeCount(offset=rec_off + 56, value=value_u16),
      )
    }
    if value_u16 > A11Y_MAX_UTF16_LEN {
      return Err(ProtocolError::InvalidValue(offset=rec_off + 56))
    }
    let identifier_u16 = read_i32_le_at(bytes, rec_off + 60)
    if identifier_u16 < 0 {
      return Err(
        ProtocolError::NegativeCount(offset=rec_off + 60, value=identifier_u16),
      )
    }
    if identifier_u16 > A11Y_MAX_UTF16_LEN {
      return Err(ProtocolError::InvalidValue(offset=rec_off + 60))
    }
    let bounds_x = read_u64_le_at(bytes, rec_off + 64).reinterpret_as_double()
    let bounds_y = read_u64_le_at(bytes, rec_off + 72).reinterpret_as_double()
    let bounds_width = read_u64_le_at(bytes, rec_off + 80).reinterpret_as_double()
    let bounds_height = read_u64_le_at(bytes, rec_off + 88).reinterpret_as_double()
    let raw_rec64 = A11Y_NODE_HEADER_BYTES.to_int64() +
      child_count.to_int64() * 4L +
      name_u16.to_int64() * 2L +
      value_u16.to_int64() * 2L +
      identifier_u16.to_int64() * 2L
    let aligned_rec64 = ((raw_rec64 + 7L) / 8L) * 8L
    if rec_off.to_int64() + aligned_rec64 > total_bytes.to_int64() {
      return Err(ProtocolError::TruncatedPayload(offset=total_bytes))
    }
    let mut payload_pos = rec_off + A11Y_NODE_HEADER_BYTES
    let children : Array[Int32] = Array(capacity=child_count)
    for _c = 0; _c < child_count; _c = _c + 1 {
      let cid = read_i32_le_at(bytes, payload_pos)
      if cid < 1 {
        return Err(ProtocolError::InvalidValue(offset=payload_pos))
      }
      children.push(cid)
      payload_pos = payload_pos + 4
    }
    let name = read_utf16le_slice(bytes, payload_pos, name_u16)
    payload_pos = payload_pos + name_u16 * 2
    let value = read_utf16le_slice(bytes, payload_pos, value_u16)
    payload_pos = payload_pos + value_u16 * 2
    let identifier = read_utf16le_slice(bytes, payload_pos, identifier_u16)
    payload_pos = payload_pos + identifier_u16 * 2
    let rec_end = rec_off + aligned_rec64.to_int()
    for p = payload_pos; p < rec_end; p = p + 1 {
      if bytes[p] != b'\x00' {
        return Err(ProtocolError::NonZeroPadding(offset=p))
      }
    }
    let rec : A11yNodeRecordWire = {
      node_id,
      parent_id,
      role_tag,
      state_flags,
      action_mask,
      selection_start,
      selection_end,
      row_count,
      row_index,
      col_count,
      col_index,
      tree_level,
      bounds_x,
      bounds_y,
      bounds_width,
      bounds_height,
      children,
      name,
      value,
      identifier,
    }
    if validate_a11y_node_record(rec, rec_off) is Err(e) {
      return Err(e)
    }
    upserts.push(rec)
    cursor = rec_end
  }
  if cursor != total_bytes {
    return Err(ProtocolError::TrailingBytes(offset=cursor))
  }
  Ok({ seq, root_id, focused_id, active_modal_id, flags, removed_ids, upserts })
}

///|
/// Shared authoritative header validator for `MenuUpdateWire`.
fn validate_menu_update_header(
  seq : Int32,
  flags : Int32,
) -> Result[Unit, ProtocolError] {
  if seq < 0 {
    return Err(ProtocolError::NegativeCount(offset=12, value=seq))
  }
  if (flags & MENU_UPDATE_FLAGS_VALID_MASK.lnot()) != 0 {
    return Err(ProtocolError::InvalidFlags(offset=16, flags~))
  }
  Ok(())
}

///|
/// Shared authoritative node record validator for `MenuNodeRecordWire`.
fn validate_menu_node_record(
  rec : MenuNodeRecordWire,
  rec_off : Int32,
) -> Result[Unit, ProtocolError] {
  if rec.item_id < 1 {
    return Err(ProtocolError::InvalidValue(offset=rec_off))
  }
  if rec.parent_id < 0 || rec.parent_id == rec.item_id {
    return Err(ProtocolError::InvalidValue(offset=rec_off + 4))
  }
  if rec.kind < MENU_ITEM_KIND_MIN || rec.kind > MENU_ITEM_KIND_MAX {
    return Err(ProtocolError::InvalidEnumTag(offset=rec_off + 8, tag=rec.kind))
  }
  if rec.kind == MENU_ITEM_KIND_ACTION || rec.kind == MENU_ITEM_KIND_CHECKBOX {
    if rec.command_id < 1 {
      return Err(ProtocolError::InvalidValue(offset=rec_off + 12))
    }
  } else if rec.command_id != 0 {
    return Err(ProtocolError::InvalidValue(offset=rec_off + 12))
  }
  if (rec.state_flags & MENU_STATE_VALID_MASK.lnot()) != 0 {
    return Err(
      ProtocolError::InvalidFlags(offset=rec_off + 16, flags=rec.state_flags),
    )
  }
  if (rec.state_flags & MENU_STATE_EFFECTIVE_ENABLED) != 0 &&
    (rec.state_flags & MENU_STATE_ENABLED) == 0 {
    return Err(
      ProtocolError::InvalidFlags(offset=rec_off + 16, flags=rec.state_flags),
    )
  }
  if rec.kind != MENU_ITEM_KIND_CHECKBOX &&
    (rec.state_flags & MENU_STATE_CHECKED) != 0 {
    return Err(
      ProtocolError::InvalidFlags(offset=rec_off + 16, flags=rec.state_flags),
    )
  }
  if rec.kind == MENU_ITEM_KIND_SEPARATOR &&
    (rec.state_flags & (MENU_STATE_ENABLED | MENU_STATE_EFFECTIVE_ENABLED)) != 0 {
    return Err(
      ProtocolError::InvalidFlags(offset=rec_off + 16, flags=rec.state_flags),
    )
  }
  // Shortcut validation (per N-01: MENU_SHORTCUT_KEY_NONE == -1 sentinel distinct from KEY_CODE_CHAR == 0)
  if rec.shortcut_key_code_tag == MENU_SHORTCUT_KEY_NONE {
    if rec.shortcut_key_arg != 0 {
      return Err(ProtocolError::InvalidValue(offset=rec_off + 24))
    }
    if rec.shortcut_modifiers != 0 {
      return Err(
        ProtocolError::InvalidFlags(
          offset=rec_off + 28,
          flags=rec.shortcut_modifiers,
        ),
      )
    }
    if rec.shortcut_text.length() != 0 {
      return Err(ProtocolError::InvalidValue(offset=rec_off + 40))
    }
  } else {
    if rec.kind != MENU_ITEM_KIND_ACTION && rec.kind != MENU_ITEM_KIND_CHECKBOX {
      return Err(
        ProtocolError::InvalidEnumTag(
          offset=rec_off + 20,
          tag=rec.shortcut_key_code_tag,
        ),
      )
    }
    if validate_key_code_and_arg(
        rec.shortcut_key_code_tag,
        rec.shortcut_key_arg,
        rec.shortcut_modifiers,
        rec_off + 20,
        rec_off + 24,
        rec_off + 28,
      )
      is Err(e) {
      return Err(e)
    }
  }
  let child_count = rec.children.length()
  if rec.kind != MENU_ITEM_KIND_SUBMENU && child_count != 0 {
    return Err(ProtocolError::InvalidValue(offset=rec_off + 32))
  }
  let title_u16 = rec.title.length()
  if title_u16 > MENU_MAX_UTF16_LEN {
    return Err(ProtocolError::InvalidValue(offset=rec_off + 36))
  }
  let shortcut_u16 = rec.shortcut_text.length()
  if shortcut_u16 > MENU_MAX_UTF16_LEN {
    return Err(ProtocolError::InvalidValue(offset=rec_off + 40))
  }
  let seen_children : Map[Int32, Unit] = Map([])
  for i = 0; i < child_count; i = i + 1 {
    let cid = rec.children[i]
    if cid < 1 || cid == rec.item_id || seen_children.contains(cid) {
      return Err(
        ProtocolError::InvalidValue(
          offset=rec_off + MENU_NODE_HEADER_BYTES + i * 4,
        ),
      )
    }
    seen_children[cid] = ()
  }
  Ok(())
}

///|
/// Encodes a `MenuUpdateWire` into an 8-byte aligned little-endian binary packet
/// (`"PRMM"` v1): 32B top-level header + 8B-aligned root/removed IDs + 8B-aligned
/// 48B-header variable-length `MenuNodeRecordWire` upserts.
pub fn encode_menu_update(
  update : MenuUpdateWire,
) -> Result[Bytes, ProtocolError] {
  if validate_menu_update_header(update.seq, update.flags) is Err(e) {
    return Err(e)
  }
  let root_count = update.root_ids.length()
  let remove_count = update.removed_ids.length()
  let upsert_count = update.upserts.length()
  let seen_roots : Map[Int32, Unit] = Map([])
  for i = 0; i < root_count; i = i + 1 {
    let rid = update.root_ids[i]
    if rid < 1 || seen_roots.contains(rid) {
      return Err(
        ProtocolError::InvalidValue(offset=MENU_UPDATE_HEADER_BYTES + i * 4),
      )
    }
    seen_roots[rid] = ()
  }
  let seen_removed : Map[Int32, Unit] = Map([])
  for i = 0; i < remove_count; i = i + 1 {
    let rid = update.removed_ids[i]
    if rid < 1 || seen_removed.contains(rid) || seen_roots.contains(rid) {
      return Err(
        ProtocolError::InvalidValue(
          offset=MENU_UPDATE_HEADER_BYTES + (root_count + i) * 4,
        ),
      )
    }
    seen_removed[rid] = ()
  }
  let seen_upserts : Map[Int32, Unit] = Map([])
  let seen_commands : Map[Int32, Unit] = Map([])
  let mut cursor64 = menu_update_upserts_offset(root_count, remove_count).to_int64()
  for i = 0; i < upsert_count; i = i + 1 {
    let rec = update.upserts[i]
    let rec_off = cursor64.to_int()
    if validate_menu_node_record(rec, rec_off) is Err(e) {
      return Err(e)
    }
    if seen_upserts.contains(rec.item_id) || seen_removed.contains(rec.item_id) {
      return Err(ProtocolError::InvalidValue(offset=rec_off))
    }
    seen_upserts[rec.item_id] = ()
    if rec.command_id > 0 {
      if seen_commands.contains(rec.command_id) {
        return Err(ProtocolError::InvalidValue(offset=rec_off + 12))
      }
      seen_commands[rec.command_id] = ()
    }
    let raw_rec64 = MENU_NODE_HEADER_BYTES.to_int64() +
      rec.children.length().to_int64() * 4L +
      rec.title.length().to_int64() * 2L +
      rec.shortcut_text.length().to_int64() * 2L
    let aligned_rec64 = ((raw_rec64 + 7L) / 8L) * 8L
    cursor64 = cursor64 + aligned_rec64
    if cursor64 > 2147483647L {
      return Err(ProtocolError::InvalidValue(offset=8))
    }
  }
  let total_bytes = cursor64.to_int()
  let buf = Buffer(capacity=total_bytes)
  // 32-byte top-level header (`8 × i32`)
  write_u32_le(buf, MENU_UPDATE_MAGIC)
  write_i32_le(buf, PROTOCOL_VERSION)
  write_i32_le(buf, total_bytes)
  write_i32_le(buf, update.seq)
  write_i32_le(buf, update.flags)
  write_i32_le(buf, root_count)
  write_i32_le(buf, remove_count)
  write_i32_le(buf, upsert_count)
  // root_ids + removed_ids + 8B alignment zero pad
  for i = 0; i < root_count; i = i + 1 {
    write_i32_le(buf, update.root_ids[i])
  }
  for i = 0; i < remove_count; i = i + 1 {
    write_i32_le(buf, update.removed_ids[i])
  }
  if ((root_count + remove_count) & 1) == 1 {
    write_i32_le(buf, 0)
  }
  // Upsert records
  for i = 0; i < upsert_count; i = i + 1 {
    let rec = update.upserts[i]
    let child_count = rec.children.length()
    let title_u16 = rec.title.length()
    let shortcut_u16 = rec.shortcut_text.length()
    // 48-byte fixed node header (`12 × i32`)
    write_i32_le(buf, rec.item_id)
    write_i32_le(buf, rec.parent_id)
    write_i32_le(buf, rec.kind)
    write_i32_le(buf, rec.command_id)
    write_i32_le(buf, rec.state_flags)
    write_i32_le(buf, rec.shortcut_key_code_tag)
    write_i32_le(buf, rec.shortcut_key_arg)
    write_i32_le(buf, rec.shortcut_modifiers)
    write_i32_le(buf, child_count)
    write_i32_le(buf, title_u16)
    write_i32_le(buf, shortcut_u16)
    write_i32_le(buf, 0) // reserved = 0 at offset +44
    for c = 0; c < child_count; c = c + 1 {
      write_i32_le(buf, rec.children[c])
    }
    write_utf16le_raw(buf, rec.title)
    write_utf16le_raw(buf, rec.shortcut_text)
    let raw_bytes = MENU_NODE_HEADER_BYTES +
      child_count * 4 +
      title_u16 * 2 +
      shortcut_u16 * 2
    let aligned_bytes = ((raw_bytes + 7) / WIRE_ALIGNMENT) * WIRE_ALIGNMENT
    for _p = raw_bytes; _p < aligned_bytes; _p = _p + 1 {
      buf.write_byte(b'\x00')
    }
  }
  Ok(buf.to_bytes())
}

///|
/// Decodes and strictly validates an 8-byte aligned little-endian `MenuUpdateWire`
/// packet (`"PRMM"` v1), rejecting truncation, misalignment, bad magic/version/flags,
/// invalid kinds/IDs/duplicates/shortcuts, non-zero reserved/padding bytes, and trailing bytes.
pub fn decode_menu_update(
  bytes : Bytes,
) -> Result[MenuUpdateWire, ProtocolError] {
  let len = bytes.length()
  if len < MENU_UPDATE_HEADER_BYTES {
    return Err(ProtocolError::TruncatedHeader)
  }
  let magic = read_u32_le_at(bytes, 0)
  if magic != MENU_UPDATE_MAGIC {
    return Err(ProtocolError::InvalidMagic(magic))
  }
  let version = read_i32_le_at(bytes, 4)
  if version != PROTOCOL_VERSION {
    return Err(ProtocolError::UnsupportedVersion(version))
  }
  if len % WIRE_ALIGNMENT != 0 {
    return Err(ProtocolError::UnalignedLength(len))
  }
  let total_bytes = read_i32_le_at(bytes, 8)
  if total_bytes < MENU_UPDATE_HEADER_BYTES {
    return Err(
      ProtocolError::LengthMismatch(
        expected=MENU_UPDATE_HEADER_BYTES,
        actual=total_bytes,
      ),
    )
  }
  if total_bytes % WIRE_ALIGNMENT != 0 {
    return Err(ProtocolError::UnalignedLength(total_bytes))
  }
  if len < total_bytes {
    return Err(ProtocolError::TruncatedPayload(offset=len))
  }
  if len > total_bytes {
    return Err(ProtocolError::TrailingBytes(offset=total_bytes))
  }
  let seq = read_i32_le_at(bytes, 12)
  let flags = read_i32_le_at(bytes, 16)
  if validate_menu_update_header(seq, flags) is Err(e) {
    return Err(e)
  }
  let root_count = read_i32_le_at(bytes, 20)
  if root_count < 0 {
    return Err(ProtocolError::NegativeCount(offset=20, value=root_count))
  }
  let remove_count = read_i32_le_at(bytes, 24)
  if remove_count < 0 {
    return Err(ProtocolError::NegativeCount(offset=24, value=remove_count))
  }
  let upsert_count = read_i32_le_at(bytes, 28)
  if upsert_count < 0 {
    return Err(ProtocolError::NegativeCount(offset=28, value=upsert_count))
  }
  let total_ids64 = root_count.to_int64() + remove_count.to_int64()
  let id_pad64 : Int64 = if (total_ids64 & 1L) == 1L { 4L } else { 0L }
  let upserts_off64 = MENU_UPDATE_HEADER_BYTES.to_int64() +
    total_ids64 * 4L +
    id_pad64
  if upserts_off64 > total_bytes.to_int64() {
    return Err(ProtocolError::TruncatedPayload(offset=total_bytes))
  }
  let min_upserts_bytes64 = upsert_count.to_int64() *
    MENU_NODE_HEADER_BYTES.to_int64()
  if upserts_off64 + min_upserts_bytes64 > total_bytes.to_int64() {
    return Err(ProtocolError::TruncatedPayload(offset=total_bytes))
  }
  let root_ids : Array[Int32] = Array(capacity=root_count)
  let seen_roots : Map[Int32, Unit] = Map([])
  let mut cursor = MENU_UPDATE_HEADER_BYTES
  for _i = 0; _i < root_count; _i = _i + 1 {
    let rid = read_i32_le_at(bytes, cursor)
    if rid < 1 || seen_roots.contains(rid) {
      return Err(ProtocolError::InvalidValue(offset=cursor))
    }
    seen_roots[rid] = ()
    root_ids.push(rid)
    cursor = cursor + 4
  }
  let removed_ids : Array[Int32] = Array(capacity=remove_count)
  let seen_removed : Map[Int32, Unit] = Map([])
  for _i = 0; _i < remove_count; _i = _i + 1 {
    let rid = read_i32_le_at(bytes, cursor)
    if rid < 1 || seen_removed.contains(rid) || seen_roots.contains(rid) {
      return Err(ProtocolError::InvalidValue(offset=cursor))
    }
    seen_removed[rid] = ()
    removed_ids.push(rid)
    cursor = cursor + 4
  }
  if ((root_count + remove_count) & 1) == 1 {
    if check_zero_i32_at(bytes, cursor) is Err(e) {
      return Err(e)
    }
    cursor = cursor + 4
  }
  let upserts : Array[MenuNodeRecordWire] = Array(capacity=upsert_count)
  let seen_upserts : Map[Int32, Unit] = Map([])
  let seen_commands : Map[Int32, Unit] = Map([])
  for _i = 0; _i < upsert_count; _i = _i + 1 {
    let rec_off = cursor
    if rec_off.to_int64() + MENU_NODE_HEADER_BYTES.to_int64() >
      total_bytes.to_int64() {
      return Err(ProtocolError::TruncatedPayload(offset=total_bytes))
    }
    let item_id = read_i32_le_at(bytes, rec_off)
    let parent_id = read_i32_le_at(bytes, rec_off + 4)
    let kind = read_i32_le_at(bytes, rec_off + 8)
    let command_id = read_i32_le_at(bytes, rec_off + 12)
    let state_flags = read_i32_le_at(bytes, rec_off + 16)
    let shortcut_key_code_tag = read_i32_le_at(bytes, rec_off + 20)
    let shortcut_key_arg = read_i32_le_at(bytes, rec_off + 24)
    let shortcut_modifiers = read_i32_le_at(bytes, rec_off + 28)
    let child_count = read_i32_le_at(bytes, rec_off + 32)
    if child_count < 0 {
      return Err(
        ProtocolError::NegativeCount(offset=rec_off + 32, value=child_count),
      )
    }
    let title_u16 = read_i32_le_at(bytes, rec_off + 36)
    if title_u16 < 0 {
      return Err(
        ProtocolError::NegativeCount(offset=rec_off + 36, value=title_u16),
      )
    }
    if title_u16 > MENU_MAX_UTF16_LEN {
      return Err(ProtocolError::InvalidValue(offset=rec_off + 36))
    }
    let shortcut_u16 = read_i32_le_at(bytes, rec_off + 40)
    if shortcut_u16 < 0 {
      return Err(
        ProtocolError::NegativeCount(offset=rec_off + 40, value=shortcut_u16),
      )
    }
    if shortcut_u16 > MENU_MAX_UTF16_LEN {
      return Err(ProtocolError::InvalidValue(offset=rec_off + 40))
    }
    if check_zero_i32_at(bytes, rec_off + 44) is Err(e) {
      return Err(e)
    }
    let raw_rec64 = MENU_NODE_HEADER_BYTES.to_int64() +
      child_count.to_int64() * 4L +
      title_u16.to_int64() * 2L +
      shortcut_u16.to_int64() * 2L
    let aligned_rec64 = ((raw_rec64 + 7L) / 8L) * 8L
    if rec_off.to_int64() + aligned_rec64 > total_bytes.to_int64() {
      return Err(ProtocolError::TruncatedPayload(offset=total_bytes))
    }
    let mut payload_pos = rec_off + MENU_NODE_HEADER_BYTES
    let children : Array[Int32] = Array(capacity=child_count)
    for _c = 0; _c < child_count; _c = _c + 1 {
      let cid = read_i32_le_at(bytes, payload_pos)
      if cid < 1 {
        return Err(ProtocolError::InvalidValue(offset=payload_pos))
      }
      children.push(cid)
      payload_pos = payload_pos + 4
    }
    let title = read_utf16le_slice(bytes, payload_pos, title_u16)
    payload_pos = payload_pos + title_u16 * 2
    let shortcut_text = read_utf16le_slice(bytes, payload_pos, shortcut_u16)
    payload_pos = payload_pos + shortcut_u16 * 2
    let rec_end = rec_off + aligned_rec64.to_int()
    for p = payload_pos; p < rec_end; p = p + 1 {
      if bytes[p] != b'\x00' {
        return Err(ProtocolError::NonZeroPadding(offset=p))
      }
    }
    let rec : MenuNodeRecordWire = {
      item_id,
      parent_id,
      kind,
      command_id,
      state_flags,
      shortcut_key_code_tag,
      shortcut_key_arg,
      shortcut_modifiers,
      children,
      title,
      shortcut_text,
    }
    if validate_menu_node_record(rec, rec_off) is Err(e) {
      return Err(e)
    }
    if seen_upserts.contains(item_id) || seen_removed.contains(item_id) {
      return Err(ProtocolError::InvalidValue(offset=rec_off))
    }
    seen_upserts[item_id] = ()
    if command_id > 0 {
      if seen_commands.contains(command_id) {
        return Err(ProtocolError::InvalidValue(offset=rec_off + 12))
      }
      seen_commands[command_id] = ()
    }
    upserts.push(rec)
    cursor = rec_end
  }
  if cursor != total_bytes {
    return Err(ProtocolError::TrailingBytes(offset=cursor))
  }
  Ok({ seq, flags, root_ids, removed_ids, upserts })
}

///|
/// Shared authoritative header validator for `ImageUpdateWire`.
fn validate_image_update_header(
  seq : Int32,
  flags : Int32,
) -> Result[Unit, ProtocolError] {
  if seq < 0 {
    return Err(ProtocolError::NegativeCount(offset=12, value=seq))
  }
  if (flags & IMAGE_UPDATE_FLAGS_VALID_MASK.lnot()) != 0 {
    return Err(ProtocolError::InvalidFlags(offset=16, flags~))
  }
  Ok(())
}

///|
/// Shared authoritative upsert record validator for `ImageUpsertRecordWire`.
fn validate_image_upsert_record(
  rec : ImageUpsertRecordWire,
  rec_off : Int32,
) -> Result[Int32, ProtocolError] {
  if rec.image_id < IMAGE_ID_MIN {
    return Err(ProtocolError::InvalidValue(offset=rec_off))
  }
  match rec.source {
    Rgba8(width~, height~, stride~, bytes~) => {
      if width < 1 || width > IMAGE_MAX_DIMENSION {
        return Err(ProtocolError::InvalidValue(offset=rec_off + 8))
      }
      if height < 1 || height > IMAGE_MAX_DIMENSION {
        return Err(ProtocolError::InvalidValue(offset=rec_off + 12))
      }
      let row_bytes64 = width.to_int64() * 4L
      let tight_total64 = row_bytes64 * height.to_int64()
      if tight_total64 <= 0L || tight_total64 > IMAGE_MAX_PAYLOAD_BYTES.to_int64() {
        return Err(ProtocolError::InvalidValue(offset=rec_off + 8))
      }
      let stride64 = stride.to_int64()
      if stride64 < row_bytes64 || stride64 > IMAGE_MAX_PAYLOAD_BYTES.to_int64() {
        return Err(ProtocolError::InvalidValue(offset=rec_off + 16))
      }
      let min_bytes64 = (height.to_int64() - 1L) * stride64 + row_bytes64
      if min_bytes64 <= 0L || min_bytes64 > IMAGE_MAX_PAYLOAD_BYTES.to_int64() {
        return Err(ProtocolError::InvalidValue(offset=rec_off + 16))
      }
      let payload_len = bytes.length()
      if payload_len > IMAGE_MAX_PAYLOAD_BYTES ||
        payload_len.to_int64() < min_bytes64 {
        return Err(ProtocolError::InvalidValue(offset=rec_off + 20))
      }
      Ok(payload_len)
    }
    EncodedBytes(bytes~) => {
      let payload_len = bytes.length()
      if payload_len < 1 || payload_len > IMAGE_MAX_PAYLOAD_BYTES {
        return Err(ProtocolError::InvalidValue(offset=rec_off + 20))
      }
      Ok(payload_len)
    }
    FilePath(path~) => {
      let u16_len = path.length()
      if u16_len < 1 || u16_len > IMAGE_MAX_PATH_UTF16_LEN {
        return Err(ProtocolError::InvalidValue(offset=rec_off + 20))
      }
      for i = 0; i < u16_len; i = i + 1 {
        if path.code_unit_at(i).to_int() == 0 {
          return Err(
            ProtocolError::InvalidValue(
              offset=rec_off + IMAGE_UPSERT_HEADER_BYTES + i * 2,
            ),
          )
        }
      }
      Ok(u16_len * 2)
    }
  }
}

///|
/// Encodes an `ImageUpdateWire` into an 8-byte aligned little-endian binary packet
/// (`"PRMI"` v1): 32B top-level header + 8B-aligned removed IDs + 8B-aligned
/// 32B-header variable-length `ImageUpsertRecordWire` records.
pub fn encode_image_update(
  update : ImageUpdateWire,
) -> Result[Bytes, ProtocolError] {
  if validate_image_update_header(update.seq, update.flags) is Err(e) {
    return Err(e)
  }
  let remove_count = update.removed_ids.length()
  let upsert_count = update.upserts.length()
  let seen_removed : Map[Int32, Unit] = Map([])
  for i = 0; i < remove_count; i = i + 1 {
    let rid = update.removed_ids[i]
    if rid < IMAGE_ID_MIN || seen_removed.contains(rid) {
      return Err(
        ProtocolError::InvalidValue(offset=IMAGE_UPDATE_HEADER_BYTES + i * 4),
      )
    }
    seen_removed[rid] = ()
  }
  let seen_upserts : Map[Int32, Unit] = Map([])
  let mut cursor64 = image_update_upserts_offset(remove_count).to_int64()
  for i = 0; i < upsert_count; i = i + 1 {
    let rec = update.upserts[i]
    let rec_off = cursor64.to_int()
    if seen_upserts.contains(rec.image_id) || seen_removed.contains(rec.image_id) {
      return Err(ProtocolError::InvalidValue(offset=rec_off))
    }
    let payload_len = match validate_image_upsert_record(rec, rec_off) {
      Ok(n) => n
      Err(e) => return Err(e)
    }
    seen_upserts[rec.image_id] = ()
    let raw_rec64 = IMAGE_UPSERT_HEADER_BYTES.to_int64() +
      payload_len.to_int64()
    let aligned_rec64 = ((raw_rec64 + 7L) / 8L) * 8L
    cursor64 = cursor64 + aligned_rec64
    if cursor64 > 2147483647L {
      return Err(ProtocolError::InvalidValue(offset=8))
    }
  }
  let total_bytes = cursor64.to_int()
  let buf = Buffer(capacity=total_bytes)
  // 32-byte top-level header (`8 × i32`)
  write_u32_le(buf, IMAGE_UPDATE_MAGIC)
  write_i32_le(buf, PROTOCOL_VERSION)
  write_i32_le(buf, total_bytes)
  write_i32_le(buf, update.seq)
  write_i32_le(buf, update.flags)
  write_i32_le(buf, remove_count)
  write_i32_le(buf, upsert_count)
  write_i32_le(buf, 0) // reserved = 0 at offset +28
  // Removed IDs section + odd-count 4-byte zero pad
  for i = 0; i < remove_count; i = i + 1 {
    write_i32_le(buf, update.removed_ids[i])
  }
  if (remove_count & 1) == 1 {
    write_i32_le(buf, 0)
  }
  // Upsert records
  for i = 0; i < upsert_count; i = i + 1 {
    let rec = update.upserts[i]
    let payload_len = match rec.source {
      Rgba8(width~, height~, stride~, bytes~) => {
        let plen = bytes.length()
        write_i32_le(buf, rec.image_id)
        write_i32_le(buf, IMAGE_SOURCE_RGBA8)
        write_i32_le(buf, width)
        write_i32_le(buf, height)
        write_i32_le(buf, stride)
        write_i32_le(buf, plen)
        write_i32_le(buf, 0)
        write_i32_le(buf, 0)
        buf.write_bytesview(bytes[:])
        plen
      }
      EncodedBytes(bytes~) => {
        let plen = bytes.length()
        write_i32_le(buf, rec.image_id)
        write_i32_le(buf, IMAGE_SOURCE_ENCODED_BYTES)
        write_i32_le(buf, 0)
        write_i32_le(buf, 0)
        write_i32_le(buf, 0)
        write_i32_le(buf, plen)
        write_i32_le(buf, 0)
        write_i32_le(buf, 0)
        buf.write_bytesview(bytes[:])
        plen
      }
      FilePath(path~) => {
        let plen = path.length() * 2
        write_i32_le(buf, rec.image_id)
        write_i32_le(buf, IMAGE_SOURCE_FILE_PATH)
        write_i32_le(buf, 0)
        write_i32_le(buf, 0)
        write_i32_le(buf, 0)
        write_i32_le(buf, plen)
        write_i32_le(buf, 0)
        write_i32_le(buf, 0)
        write_utf16le_raw(buf, path)
        plen
      }
    }
    let raw_bytes = IMAGE_UPSERT_HEADER_BYTES + payload_len
    let aligned_bytes = ((raw_bytes + 7) / WIRE_ALIGNMENT) * WIRE_ALIGNMENT
    for _p = raw_bytes; _p < aligned_bytes; _p = _p + 1 {
      buf.write_byte(b'\x00')
    }
  }
  Ok(buf.to_bytes())
}

///|
/// Decodes and strictly validates an 8-byte aligned little-endian `ImageUpdateWire`
/// packet (`"PRMI"` v1), rejecting truncation, misalignment, bad magic/version/flags,
/// invalid source tags/IDs/dimensions/stride/payloads, NUL code units in file paths,
/// non-zero reserved/padding bytes, and trailing bytes.
pub fn decode_image_update(
  bytes : Bytes,
) -> Result[ImageUpdateWire, ProtocolError] {
  let len = bytes.length()
  if len < IMAGE_UPDATE_HEADER_BYTES {
    return Err(ProtocolError::TruncatedHeader)
  }
  let magic = read_u32_le_at(bytes, 0)
  if magic != IMAGE_UPDATE_MAGIC {
    return Err(ProtocolError::InvalidMagic(magic))
  }
  let version = read_i32_le_at(bytes, 4)
  if version != PROTOCOL_VERSION {
    return Err(ProtocolError::UnsupportedVersion(version))
  }
  if len % WIRE_ALIGNMENT != 0 {
    return Err(ProtocolError::UnalignedLength(len))
  }
  let total_bytes = read_i32_le_at(bytes, 8)
  if total_bytes < IMAGE_UPDATE_HEADER_BYTES {
    return Err(
      ProtocolError::LengthMismatch(
        expected=IMAGE_UPDATE_HEADER_BYTES,
        actual=total_bytes,
      ),
    )
  }
  if total_bytes % WIRE_ALIGNMENT != 0 {
    return Err(ProtocolError::UnalignedLength(total_bytes))
  }
  if len < total_bytes {
    return Err(ProtocolError::TruncatedPayload(offset=len))
  }
  if len > total_bytes {
    return Err(ProtocolError::TrailingBytes(offset=total_bytes))
  }
  let seq = read_i32_le_at(bytes, 12)
  let flags = read_i32_le_at(bytes, 16)
  if validate_image_update_header(seq, flags) is Err(e) {
    return Err(e)
  }
  let remove_count = read_i32_le_at(bytes, 20)
  if remove_count < 0 {
    return Err(ProtocolError::NegativeCount(offset=20, value=remove_count))
  }
  let upsert_count = read_i32_le_at(bytes, 24)
  if upsert_count < 0 {
    return Err(ProtocolError::NegativeCount(offset=24, value=upsert_count))
  }
  if check_zero_i32_at(bytes, 28) is Err(e) {
    return Err(e)
  }
  let remove_pad64 : Int64 = if (remove_count & 1) == 1 { 4L } else { 0L }
  let upserts_off64 = IMAGE_UPDATE_HEADER_BYTES.to_int64() +
    remove_count.to_int64() * 4L +
    remove_pad64
  if upserts_off64 > total_bytes.to_int64() {
    return Err(ProtocolError::TruncatedPayload(offset=total_bytes))
  }
  let min_upserts_bytes64 = upsert_count.to_int64() *
    IMAGE_UPSERT_HEADER_BYTES.to_int64()
  if upserts_off64 + min_upserts_bytes64 > total_bytes.to_int64() {
    return Err(ProtocolError::TruncatedPayload(offset=total_bytes))
  }
  let removed_ids : Array[Int32] = Array(capacity=remove_count)
  let seen_removed : Map[Int32, Unit] = Map([])
  let mut cursor = IMAGE_UPDATE_HEADER_BYTES
  for _i = 0; _i < remove_count; _i = _i + 1 {
    let rid = read_i32_le_at(bytes, cursor)
    if rid < IMAGE_ID_MIN || seen_removed.contains(rid) {
      return Err(ProtocolError::InvalidValue(offset=cursor))
    }
    seen_removed[rid] = ()
    removed_ids.push(rid)
    cursor = cursor + 4
  }
  if (remove_count & 1) == 1 {
    if check_zero_i32_at(bytes, cursor) is Err(e) {
      return Err(e)
    }
    cursor = cursor + 4
  }
  let upserts : Array[ImageUpsertRecordWire] = Array(capacity=upsert_count)
  let seen_upserts : Map[Int32, Unit] = Map([])
  for _i = 0; _i < upsert_count; _i = _i + 1 {
    let rec_off = cursor
    if rec_off.to_int64() + IMAGE_UPSERT_HEADER_BYTES.to_int64() >
      total_bytes.to_int64() {
      return Err(ProtocolError::TruncatedPayload(offset=total_bytes))
    }
    let image_id = read_i32_le_at(bytes, rec_off)
    if image_id < IMAGE_ID_MIN ||
      seen_upserts.contains(image_id) ||
      seen_removed.contains(image_id) {
      return Err(ProtocolError::InvalidValue(offset=rec_off))
    }
    let source_kind = read_i32_le_at(bytes, rec_off + 4)
    if source_kind < IMAGE_SOURCE_MIN || source_kind > IMAGE_SOURCE_MAX {
      return Err(
        ProtocolError::InvalidEnumTag(offset=rec_off + 4, tag=source_kind),
      )
    }
    let width = read_i32_le_at(bytes, rec_off + 8)
    let height = read_i32_le_at(bytes, rec_off + 12)
    let stride = read_i32_le_at(bytes, rec_off + 16)
    let payload_len = read_i32_le_at(bytes, rec_off + 20)
    if payload_len < 0 {
      return Err(
        ProtocolError::NegativeCount(offset=rec_off + 20, value=payload_len),
      )
    }
    if payload_len > IMAGE_MAX_PAYLOAD_BYTES {
      return Err(ProtocolError::InvalidValue(offset=rec_off + 20))
    }
    if check_zero_i32_at(bytes, rec_off + 24) is Err(e) {
      return Err(e)
    }
    if check_zero_i32_at(bytes, rec_off + 28) is Err(e) {
      return Err(e)
    }
    let raw_rec64 = IMAGE_UPSERT_HEADER_BYTES.to_int64() +
      payload_len.to_int64()
    let aligned_rec64 = ((raw_rec64 + 7L) / 8L) * 8L
    if rec_off.to_int64() + aligned_rec64 > total_bytes.to_int64() {
      return Err(ProtocolError::TruncatedPayload(offset=total_bytes))
    }
    let payload_off = rec_off + IMAGE_UPSERT_HEADER_BYTES
    let rec_end = rec_off + aligned_rec64.to_int()
    let source : ImageSourceWire = match source_kind {
      0 => {
        let pixel_bytes = bytes[payload_off:payload_off + payload_len].to_owned()
        ImageSourceWire::Rgba8(width~, height~, stride~, bytes=pixel_bytes)
      }
      1 => {
        if width != 0 {
          return Err(ProtocolError::InvalidValue(offset=rec_off + 8))
        }
        if height != 0 {
          return Err(ProtocolError::InvalidValue(offset=rec_off + 12))
        }
        if stride != 0 {
          return Err(ProtocolError::InvalidValue(offset=rec_off + 16))
        }
        if payload_len < 1 {
          return Err(ProtocolError::InvalidValue(offset=rec_off + 20))
        }
        let encoded = bytes[payload_off:payload_off + payload_len].to_owned()
        ImageSourceWire::EncodedBytes(bytes=encoded)
      }
      _ => {
        if width != 0 {
          return Err(ProtocolError::InvalidValue(offset=rec_off + 8))
        }
        if height != 0 {
          return Err(ProtocolError::InvalidValue(offset=rec_off + 12))
        }
        if stride != 0 {
          return Err(ProtocolError::InvalidValue(offset=rec_off + 16))
        }
        if payload_len < 2 || (payload_len & 1) != 0 {
          return Err(ProtocolError::InvalidValue(offset=rec_off + 20))
        }
        let u16_len = payload_len / 2
        if u16_len > IMAGE_MAX_PATH_UTF16_LEN {
          return Err(ProtocolError::InvalidValue(offset=rec_off + 20))
        }
        let path = read_utf16le_slice(bytes, payload_off, u16_len)
        ImageSourceWire::FilePath(path~)
      }
    }
    let rec : ImageUpsertRecordWire = { image_id, source }
    if validate_image_upsert_record(rec, rec_off) is Err(e) {
      return Err(e)
    }
    for p = payload_off + payload_len; p < rec_end; p = p + 1 {
      if bytes[p] != b'\x00' {
        return Err(ProtocolError::NonZeroPadding(offset=p))
      }
    }
    seen_upserts[image_id] = ()
    upserts.push(rec)
    cursor = rec_end
  }
  if cursor != total_bytes {
    return Err(ProtocolError::TrailingBytes(offset=cursor))
  }
  Ok({ seq, flags, removed_ids, upserts })
}

///|
/// Shared authoritative header validator for `NativeSlotUpdateWire`.
fn validate_native_slot_update_header(
  seq : Int32,
  flags : Int32,
) -> Result[Unit, ProtocolError] {
  if seq < 0 {
    return Err(ProtocolError::NegativeCount(offset=12, value=seq))
  }
  if (flags & NATIVE_SLOT_UPDATE_FLAGS_VALID_MASK.lnot()) != 0 {
    return Err(ProtocolError::InvalidFlags(offset=16, flags~))
  }
  Ok(())
}

///|
/// Shared authoritative record validator for `NativeSlotRecordWire`.
fn validate_native_slot_record(
  rec : NativeSlotRecordWire,
  rec_off : Int32,
) -> Result[Unit, ProtocolError] {
  if rec.slot_id < NATIVE_SLOT_ID_MIN {
    return Err(ProtocolError::InvalidValue(offset=rec_off))
  }
  if rec.kind < NATIVE_SLOT_KIND_MIN || rec.kind > NATIVE_SLOT_KIND_MAX {
    return Err(ProtocolError::InvalidEnumTag(offset=rec_off + 4, tag=rec.kind))
  }
  if (rec.flags & NATIVE_SLOT_FLAGS_VALID_MASK.lnot()) != 0 {
    return Err(ProtocolError::InvalidFlags(offset=rec_off + 12, flags=rec.flags))
  }
  if rec.x.is_nan() || rec.x.is_inf() {
    return Err(ProtocolError::NonFiniteFloat(offset=rec_off + 24))
  }
  if rec.y.is_nan() || rec.y.is_inf() {
    return Err(ProtocolError::NonFiniteFloat(offset=rec_off + 32))
  }
  if rec.width.is_nan() || rec.width.is_inf() {
    return Err(ProtocolError::NonFiniteFloat(offset=rec_off + 40))
  }
  if rec.width < 0.0 {
    return Err(ProtocolError::InvalidValue(offset=rec_off + 40))
  }
  if rec.height.is_nan() || rec.height.is_inf() {
    return Err(ProtocolError::NonFiniteFloat(offset=rec_off + 48))
  }
  if rec.height < 0.0 {
    return Err(ProtocolError::InvalidValue(offset=rec_off + 48))
  }
  if rec.clip_x.is_nan() || rec.clip_x.is_inf() {
    return Err(ProtocolError::NonFiniteFloat(offset=rec_off + 56))
  }
  if rec.clip_y.is_nan() || rec.clip_y.is_inf() {
    return Err(ProtocolError::NonFiniteFloat(offset=rec_off + 64))
  }
  if rec.clip_width.is_nan() || rec.clip_width.is_inf() {
    return Err(ProtocolError::NonFiniteFloat(offset=rec_off + 72))
  }
  if rec.clip_width < 0.0 {
    return Err(ProtocolError::InvalidValue(offset=rec_off + 72))
  }
  if rec.clip_height.is_nan() || rec.clip_height.is_inf() {
    return Err(ProtocolError::NonFiniteFloat(offset=rec_off + 80))
  }
  if rec.clip_height < 0.0 {
    return Err(ProtocolError::InvalidValue(offset=rec_off + 80))
  }
  if rec.corner_radius.is_nan() || rec.corner_radius.is_inf() {
    return Err(ProtocolError::NonFiniteFloat(offset=rec_off + 88))
  }
  if rec.corner_radius < 0.0 {
    return Err(ProtocolError::InvalidValue(offset=rec_off + 88))
  }
  if (rec.flags & NATIVE_SLOT_FLAG_HAS_CLIP) == 0 {
    if rec.clip_x != 0.0 {
      return Err(ProtocolError::InvalidValue(offset=rec_off + 56))
    }
    if rec.clip_y != 0.0 {
      return Err(ProtocolError::InvalidValue(offset=rec_off + 64))
    }
    if rec.clip_width != 0.0 {
      return Err(ProtocolError::InvalidValue(offset=rec_off + 72))
    }
    if rec.clip_height != 0.0 {
      return Err(ProtocolError::InvalidValue(offset=rec_off + 80))
    }
  }
  Ok(())
}

///|
/// Encodes a `NativeSlotUpdateWire` into an 8-byte aligned little-endian binary packet
/// (`"PRMS"` v1): 32B header + 8B-aligned removed IDs + `upsert_count × 96B` records.
pub fn encode_native_slot_update(
  update : NativeSlotUpdateWire,
) -> Result[Bytes, ProtocolError] {
  if validate_native_slot_update_header(update.seq, update.flags) is Err(e) {
    return Err(e)
  }
  let remove_count = update.removed_ids.length()
  let upsert_count = update.upserts.length()
  let seen_removed : Map[Int32, Unit] = Map([])
  for i = 0; i < remove_count; i = i + 1 {
    let rid = update.removed_ids[i]
    if rid < NATIVE_SLOT_ID_MIN || seen_removed.contains(rid) {
      return Err(
        ProtocolError::InvalidValue(
          offset=NATIVE_SLOT_UPDATE_HEADER_BYTES + i * 4,
        ),
      )
    }
    seen_removed[rid] = ()
  }
  let seen_upserts : Map[Int32, Unit] = Map([])
  let mut cursor64 = native_slot_update_upserts_offset(remove_count).to_int64()
  for i = 0; i < upsert_count; i = i + 1 {
    let rec = update.upserts[i]
    let rec_off = cursor64.to_int()
    if seen_upserts.contains(rec.slot_id) || seen_removed.contains(rec.slot_id) {
      return Err(ProtocolError::InvalidValue(offset=rec_off))
    }
    if validate_native_slot_record(rec, rec_off) is Err(e) {
      return Err(e)
    }
    seen_upserts[rec.slot_id] = ()
    cursor64 = cursor64 + NATIVE_SLOT_RECORD_BYTES.to_int64()
    if cursor64 > 2147483647L {
      return Err(ProtocolError::InvalidValue(offset=8))
    }
  }
  let total_bytes = cursor64.to_int()
  let buf = Buffer(capacity=total_bytes)
  // 32-byte top-level header (`8 × i32`)
  write_u32_le(buf, NATIVE_SLOT_UPDATE_MAGIC)
  write_i32_le(buf, PROTOCOL_VERSION)
  write_i32_le(buf, total_bytes)
  write_i32_le(buf, update.seq)
  write_i32_le(buf, update.flags)
  write_i32_le(buf, remove_count)
  write_i32_le(buf, upsert_count)
  write_i32_le(buf, 0) // reserved = 0 at offset +28
  // Removed IDs section + odd-count 4-byte zero pad
  for i = 0; i < remove_count; i = i + 1 {
    write_i32_le(buf, update.removed_ids[i])
  }
  if (remove_count & 1) == 1 {
    write_i32_le(buf, 0)
  }
  // Fixed 96-byte upsert records (`6 × i32 + 9 × f64`)
  for i = 0; i < upsert_count; i = i + 1 {
    let rec = update.upserts[i]
    write_i32_le(buf, rec.slot_id)
    write_i32_le(buf, rec.kind)
    write_i32_le(buf, rec.z_order)
    write_i32_le(buf, rec.flags)
    write_i32_le(buf, 0) // reserved0 = 0 at +16
    write_i32_le(buf, 0) // reserved1 = 0 at +20
    write_f64_le(buf, rec.x)
    write_f64_le(buf, rec.y)
    write_f64_le(buf, rec.width)
    write_f64_le(buf, rec.height)
    write_f64_le(buf, rec.clip_x)
    write_f64_le(buf, rec.clip_y)
    write_f64_le(buf, rec.clip_width)
    write_f64_le(buf, rec.clip_height)
    write_f64_le(buf, rec.corner_radius)
  }
  Ok(buf.to_bytes())
}

///|
/// Decodes and strictly validates an 8-byte aligned little-endian `NativeSlotUpdateWire`
/// packet (`"PRMS"` v1), rejecting bad magic/version/alignment/length/flags, truncation,
/// trailing bytes, non-zero reserved/padding bytes, NaN/Inf/negative sizes, invalid kinds,
/// non-zero clip fields when `!has_clip`, and duplicate or overlapping `slot_id`s.
pub fn decode_native_slot_update(
  bytes : Bytes,
) -> Result[NativeSlotUpdateWire, ProtocolError] {
  let len = bytes.length()
  if len < NATIVE_SLOT_UPDATE_HEADER_BYTES {
    return Err(ProtocolError::TruncatedHeader)
  }
  let magic = read_u32_le_at(bytes, 0)
  if magic != NATIVE_SLOT_UPDATE_MAGIC {
    return Err(ProtocolError::InvalidMagic(magic))
  }
  let version = read_i32_le_at(bytes, 4)
  if version != PROTOCOL_VERSION {
    return Err(ProtocolError::UnsupportedVersion(version))
  }
  if len % WIRE_ALIGNMENT != 0 {
    return Err(ProtocolError::UnalignedLength(len))
  }
  let total_bytes = read_i32_le_at(bytes, 8)
  if total_bytes < NATIVE_SLOT_UPDATE_HEADER_BYTES {
    return Err(
      ProtocolError::LengthMismatch(
        expected=NATIVE_SLOT_UPDATE_HEADER_BYTES,
        actual=total_bytes,
      ),
    )
  }
  if total_bytes % WIRE_ALIGNMENT != 0 {
    return Err(ProtocolError::UnalignedLength(total_bytes))
  }
  if len < total_bytes {
    return Err(ProtocolError::TruncatedPayload(offset=len))
  }
  if len > total_bytes {
    return Err(ProtocolError::TrailingBytes(offset=total_bytes))
  }
  let seq = read_i32_le_at(bytes, 12)
  let flags = read_i32_le_at(bytes, 16)
  if validate_native_slot_update_header(seq, flags) is Err(e) {
    return Err(e)
  }
  let remove_count = read_i32_le_at(bytes, 20)
  if remove_count < 0 {
    return Err(ProtocolError::NegativeCount(offset=20, value=remove_count))
  }
  let upsert_count = read_i32_le_at(bytes, 24)
  if upsert_count < 0 {
    return Err(ProtocolError::NegativeCount(offset=24, value=upsert_count))
  }
  if check_zero_i32_at(bytes, 28) is Err(e) {
    return Err(e)
  }
  let remove_pad64 : Int64 = if (remove_count & 1) == 1 { 4L } else { 0L }
  let upserts_off64 = NATIVE_SLOT_UPDATE_HEADER_BYTES.to_int64() +
    remove_count.to_int64() * 4L +
    remove_pad64
  let expected_total64 = upserts_off64 +
    upsert_count.to_int64() * NATIVE_SLOT_RECORD_BYTES.to_int64()
  if expected_total64 > total_bytes.to_int64() {
    return Err(ProtocolError::TruncatedPayload(offset=total_bytes))
  }
  if expected_total64 < total_bytes.to_int64() {
    return Err(ProtocolError::TrailingBytes(offset=expected_total64.to_int()))
  }
  let removed_ids : Array[Int32] = Array(capacity=remove_count)
  let seen_removed : Map[Int32, Unit] = Map([])
  let mut cursor = NATIVE_SLOT_UPDATE_HEADER_BYTES
  for _i = 0; _i < remove_count; _i = _i + 1 {
    let rid = read_i32_le_at(bytes, cursor)
    if rid < NATIVE_SLOT_ID_MIN || seen_removed.contains(rid) {
      return Err(ProtocolError::InvalidValue(offset=cursor))
    }
    seen_removed[rid] = ()
    removed_ids.push(rid)
    cursor = cursor + 4
  }
  if (remove_count & 1) == 1 {
    if check_zero_i32_at(bytes, cursor) is Err(e) {
      return Err(e)
    }
    cursor = cursor + 4
  }
  let upserts : Array[NativeSlotRecordWire] = Array(capacity=upsert_count)
  let seen_upserts : Map[Int32, Unit] = Map([])
  for _i = 0; _i < upsert_count; _i = _i + 1 {
    let rec_off = cursor
    let slot_id = read_i32_le_at(bytes, rec_off)
    if slot_id < NATIVE_SLOT_ID_MIN ||
      seen_upserts.contains(slot_id) ||
      seen_removed.contains(slot_id) {
      return Err(ProtocolError::InvalidValue(offset=rec_off))
    }
    let kind = read_i32_le_at(bytes, rec_off + 4)
    if kind < NATIVE_SLOT_KIND_MIN || kind > NATIVE_SLOT_KIND_MAX {
      return Err(ProtocolError::InvalidEnumTag(offset=rec_off + 4, tag=kind))
    }
    let z_order = read_i32_le_at(bytes, rec_off + 8)
    let rec_flags = read_i32_le_at(bytes, rec_off + 12)
    if (rec_flags & NATIVE_SLOT_FLAGS_VALID_MASK.lnot()) != 0 {
      return Err(
        ProtocolError::InvalidFlags(offset=rec_off + 12, flags=rec_flags),
      )
    }
    if check_zero_i32_at(bytes, rec_off + 16) is Err(e) {
      return Err(e)
    }
    if check_zero_i32_at(bytes, rec_off + 20) is Err(e) {
      return Err(e)
    }
    let x = match read_finite_double_at(bytes, rec_off + 24) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let y = match read_finite_double_at(bytes, rec_off + 32) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let width = match read_finite_double_at(bytes, rec_off + 40) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let height = match read_finite_double_at(bytes, rec_off + 48) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let clip_x = match read_finite_double_at(bytes, rec_off + 56) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let clip_y = match read_finite_double_at(bytes, rec_off + 64) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let clip_width = match read_finite_double_at(bytes, rec_off + 72) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let clip_height = match read_finite_double_at(bytes, rec_off + 80) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let corner_radius = match read_finite_double_at(bytes, rec_off + 88) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let rec : NativeSlotRecordWire = {
      slot_id,
      kind,
      z_order,
      flags: rec_flags,
      x,
      y,
      width,
      height,
      clip_x,
      clip_y,
      clip_width,
      clip_height,
      corner_radius,
    }
    if validate_native_slot_record(rec, rec_off) is Err(e) {
      return Err(e)
    }
    seen_upserts[slot_id] = ()
    upserts.push(rec)
    cursor = rec_off + NATIVE_SLOT_RECORD_BYTES
  }
  if cursor != total_bytes {
    return Err(ProtocolError::TrailingBytes(offset=cursor))
  }
  Ok({ seq, flags, removed_ids, upserts })
}
