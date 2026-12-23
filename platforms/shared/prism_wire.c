#include "prism_wire.h"

#include <math.h>
#include <stdlib.h>
#include <string.h>

/* ---- Safe little-endian primitive readers & writers ---- */

static uint32_t read_u32_le(const uint8_t *p) {
  return ((uint32_t)p[0]) |
         ((uint32_t)p[1] << 8) |
         ((uint32_t)p[2] << 16) |
         ((uint32_t)p[3] << 24);
}

static int32_t read_i32_le(const uint8_t *p) {
  uint32_t u = read_u32_le(p);
  int32_t v;
  memcpy(&v, &u, sizeof(v));
  return v;
}

static uint64_t read_u64_le(const uint8_t *p) {
  uint64_t lo = (uint64_t)read_u32_le(p);
  uint64_t hi = (uint64_t)read_u32_le(p + 4);
  return lo | (hi << 32);
}

static double read_f64_le(const uint8_t *p) {
  uint64_t bits = read_u64_le(p);
  double d;
  memcpy(&d, &bits, sizeof(d));
  return d;
}

static void write_u32_le(uint8_t *p, uint32_t v) {
  p[0] = (uint8_t)(v & 0xFFU);
  p[1] = (uint8_t)((v >> 8) & 0xFFU);
  p[2] = (uint8_t)((v >> 16) & 0xFFU);
  p[3] = (uint8_t)((v >> 24) & 0xFFU);
}

static void write_i32_le(uint8_t *p, int32_t v) {
  uint32_t u;
  memcpy(&u, &v, sizeof(u));
  write_u32_le(p, u);
}

static void write_f64_le(uint8_t *p, double v) {
  uint64_t bits;
  memcpy(&bits, &v, sizeof(bits));
  write_u32_le(p, (uint32_t)(bits & 0xFFFFFFFFULL));
  write_u32_le(p + 4, (uint32_t)(bits >> 32));
}

static void set_err_off(int32_t *out_err_offset, int32_t off) {
  if (out_err_offset != NULL) {
    *out_err_offset = off;
  }
}

/* ---- HostEvent constructors & encoder ---- */

prism_host_event_t prism_event_pointer_move(
    int32_t pointer_id,
    double x,
    double y,
    int32_t modifiers) {
  prism_host_event_t ev;
  memset(&ev, 0, sizeof(ev));
  ev.tag = PRISM_EVENT_TAG_POINTER_MOVE;
  ev.pointer_id = pointer_id;
  ev.modifiers = modifiers;
  ev.f0 = x;
  ev.f1 = y;
  return ev;
}

prism_host_event_t prism_event_pointer_down(
    int32_t pointer_id,
    double x,
    double y,
    int32_t button,
    int32_t click_count,
    int32_t modifiers) {
  prism_host_event_t ev;
  memset(&ev, 0, sizeof(ev));
  ev.tag = PRISM_EVENT_TAG_POINTER_DOWN;
  ev.pointer_id = pointer_id;
  ev.button = button;
  ev.click_count = click_count;
  ev.modifiers = modifiers;
  ev.f0 = x;
  ev.f1 = y;
  return ev;
}

prism_host_event_t prism_event_pointer_up(
    int32_t pointer_id,
    double x,
    double y,
    int32_t button,
    int32_t click_count,
    int32_t modifiers) {
  prism_host_event_t ev;
  memset(&ev, 0, sizeof(ev));
  ev.tag = PRISM_EVENT_TAG_POINTER_UP;
  ev.pointer_id = pointer_id;
  ev.button = button;
  ev.click_count = click_count;
  ev.modifiers = modifiers;
  ev.f0 = x;
  ev.f1 = y;
  return ev;
}

prism_host_event_t prism_event_pointer_leave_viewport(int32_t pointer_id) {
  prism_host_event_t ev;
  memset(&ev, 0, sizeof(ev));
  ev.tag = PRISM_EVENT_TAG_POINTER_LEAVE_VIEWPORT;
  ev.pointer_id = pointer_id;
  return ev;
}

prism_host_event_t prism_event_resize(double width, double height, double scale_factor) {
  prism_host_event_t ev;
  memset(&ev, 0, sizeof(ev));
  ev.tag = PRISM_EVENT_TAG_RESIZE;
  ev.f0 = width;
  ev.f1 = height;
  ev.f2 = scale_factor;
  return ev;
}

prism_host_event_t prism_event_close(void) {
  prism_host_event_t ev;
  memset(&ev, 0, sizeof(ev));
  ev.tag = PRISM_EVENT_TAG_CLOSE;
  return ev;
}

prism_host_event_t prism_event_clear_last_node(void) {
  prism_host_event_t ev;
  memset(&ev, 0, sizeof(ev));
  ev.tag = PRISM_EVENT_TAG_TRIGGER_CLEAR_LAST_NODE;
  return ev;
}

prism_host_event_t prism_event_visual_only_update(void) {
  prism_host_event_t ev;
  memset(&ev, 0, sizeof(ev));
  ev.tag = PRISM_EVENT_TAG_TRIGGER_VISUAL_ONLY_UPDATE;
  return ev;
}

prism_host_event_t prism_event_idle_tick(void) {
  prism_host_event_t ev;
  memset(&ev, 0, sizeof(ev));
  ev.tag = PRISM_EVENT_TAG_IDLE_TICK;
  return ev;
}

prism_host_event_t prism_event_surface_lost(void) {
  prism_host_event_t ev;
  memset(&ev, 0, sizeof(ev));
  ev.tag = PRISM_EVENT_TAG_SURFACE_LOST;
  return ev;
}

prism_host_event_t prism_event_probe_step(int32_t step) {
  prism_host_event_t ev;
  memset(&ev, 0, sizeof(ev));
  ev.tag = PRISM_EVENT_TAG_PROBE_STEP;
  ev.pointer_id = step;
  return ev;
}

prism_host_event_t prism_event_pointer_wheel(
    int32_t pointer_id,
    double x,
    double y,
    double delta_x,
    double delta_y,
    int32_t modifiers) {
  prism_host_event_t ev;
  memset(&ev, 0, sizeof(ev));
  ev.tag = PRISM_EVENT_TAG_POINTER_WHEEL;
  ev.pointer_id = pointer_id;
  ev.modifiers = modifiers;
  ev.f0 = x;
  ev.f1 = y;
  ev.f2 = delta_x;
  ev.f3 = delta_y;
  return ev;
}

prism_host_event_t prism_event_pointer_cancel(int32_t pointer_id) {
  prism_host_event_t ev;
  memset(&ev, 0, sizeof(ev));
  ev.tag = PRISM_EVENT_TAG_POINTER_CANCEL;
  ev.pointer_id = pointer_id;
  return ev;
}

prism_host_event_t prism_event_caret_blink_tick(void) {
  prism_host_event_t ev;
  memset(&ev, 0, sizeof(ev));
  ev.tag = PRISM_EVENT_TAG_CARET_BLINK_TICK;
  return ev;
}

prism_host_event_t prism_event_key(
    int32_t key_kind,
    int32_t key_code_tag,
    int32_t key_arg,
    int32_t modifiers,
    const uint16_t *text_utf16,
    int32_t text_utf16_len) {
  prism_host_event_t ev;
  memset(&ev, 0, sizeof(ev));
  ev.tag = PRISM_EVENT_TAG_KEY_EVENT;
  ev.pointer_id = key_kind;
  ev.button = key_code_tag;
  ev.click_count = key_arg;
  ev.modifiers = modifiers;
  ev.text_utf16 = text_utf16;
  ev.text_utf16_len = text_utf16_len;
  return ev;
}

prism_host_event_t prism_event_ime_set_marked_text(
    const uint16_t *text_utf16,
    int32_t text_utf16_len,
    int32_t sub_sel_start,
    int32_t sub_sel_len,
    int32_t rep_start,
    int32_t rep_len) {
  prism_host_event_t ev;
  memset(&ev, 0, sizeof(ev));
  ev.tag = PRISM_EVENT_TAG_IME_SET_MARKED_TEXT;
  ev.pointer_id = sub_sel_start;
  ev.button = sub_sel_len;
  ev.click_count = rep_start;
  ev.modifiers = rep_len;
  ev.text_utf16 = text_utf16;
  ev.text_utf16_len = text_utf16_len;
  return ev;
}

prism_host_event_t prism_event_ime_update_composition(
    const uint16_t *text_utf16,
    int32_t text_utf16_len,
    int32_t cursor_pos) {
  prism_host_event_t ev;
  memset(&ev, 0, sizeof(ev));
  ev.tag = PRISM_EVENT_TAG_IME_UPDATE_COMPOSITION;
  ev.pointer_id = cursor_pos;
  ev.text_utf16 = text_utf16;
  ev.text_utf16_len = text_utf16_len;
  return ev;
}

prism_host_event_t prism_event_ime_unmark_text(void) {
  prism_host_event_t ev;
  memset(&ev, 0, sizeof(ev));
  ev.tag = PRISM_EVENT_TAG_IME_UNMARK_TEXT;
  return ev;
}

prism_host_event_t prism_event_ime_cancel_composition(void) {
  prism_host_event_t ev;
  memset(&ev, 0, sizeof(ev));
  ev.tag = PRISM_EVENT_TAG_IME_CANCEL_COMPOSITION;
  return ev;
}

prism_host_event_t prism_event_ime_insert_text(
    const uint16_t *text_utf16,
    int32_t text_utf16_len,
    int32_t rep_start,
    int32_t rep_len) {
  prism_host_event_t ev;
  memset(&ev, 0, sizeof(ev));
  ev.tag = PRISM_EVENT_TAG_IME_INSERT_TEXT;
  ev.pointer_id = rep_start;
  ev.button = rep_len;
  ev.text_utf16 = text_utf16;
  ev.text_utf16_len = text_utf16_len;
  return ev;
}

prism_host_event_t prism_event_workspace_action(
    int32_t action,
    int32_t arg0,
    int32_t arg1) {
  prism_host_event_t ev;
  memset(&ev, 0, sizeof(ev));
  ev.tag = PRISM_EVENT_TAG_WORKSPACE_ACTION;
  ev.pointer_id = action;
  ev.button = arg0;
  ev.click_count = arg1;
  return ev;
}

prism_host_event_t prism_event_clipboard_paste(
    const uint16_t *text_utf16,
    int32_t text_utf16_len) {
  prism_host_event_t ev;
  memset(&ev, 0, sizeof(ev));
  ev.tag = PRISM_EVENT_TAG_CLIPBOARD_PASTE;
  ev.text_utf16 = text_utf16;
  ev.text_utf16_len = text_utf16_len;
  return ev;
}

prism_host_event_t prism_event_a11y_action(
    int32_t node_id,
    int32_t action,
    const uint16_t *text_utf16,
    int32_t text_utf16_len) {
  prism_host_event_t ev;
  memset(&ev, 0, sizeof(ev));
  ev.tag = PRISM_EVENT_TAG_A11Y_ACTION;
  ev.pointer_id = node_id;
  ev.button = action;
  ev.text_utf16 = text_utf16;
  ev.text_utf16_len = text_utf16_len;
  return ev;
}

prism_host_event_t prism_event_menu_command(int32_t command_id, int32_t source) {
  prism_host_event_t ev;
  memset(&ev, 0, sizeof(ev));
  ev.tag = PRISM_EVENT_TAG_MENU_COMMAND;
  ev.pointer_id = command_id;
  ev.button = source;
  return ev;
}

static prism_host_event_t make_drag_event(
    int32_t tag,
    double x,
    double y,
    int32_t allowed_effects,
    int32_t data_kind,
    int32_t modifiers,
    const uint16_t *text_utf16,
    int32_t text_utf16_len,
    const prism_utf16_slice_t *paths,
    int32_t path_count) {
  prism_host_event_t ev;
  memset(&ev, 0, sizeof(ev));
  ev.tag = tag;
  ev.pointer_id = allowed_effects;
  ev.button = data_kind;
  ev.modifiers = modifiers;
  ev.f0 = x;
  ev.f1 = y;
  ev.text_utf16 = text_utf16;
  ev.text_utf16_len = text_utf16_len;
  ev.paths_utf16 = paths;
  ev.path_count = path_count;
  return ev;
}

prism_host_event_t prism_event_drag_enter(
    double x,
    double y,
    int32_t allowed_effects,
    int32_t data_kind,
    int32_t modifiers,
    const uint16_t *text_utf16,
    int32_t text_utf16_len,
    const prism_utf16_slice_t *paths,
    int32_t path_count) {
  return make_drag_event(
      PRISM_EVENT_TAG_DRAG_ENTER,
      x,
      y,
      allowed_effects,
      data_kind,
      modifiers,
      text_utf16,
      text_utf16_len,
      paths,
      path_count);
}

prism_host_event_t prism_event_drag_over(
    double x,
    double y,
    int32_t allowed_effects,
    int32_t data_kind,
    int32_t modifiers,
    const uint16_t *text_utf16,
    int32_t text_utf16_len,
    const prism_utf16_slice_t *paths,
    int32_t path_count) {
  return make_drag_event(
      PRISM_EVENT_TAG_DRAG_OVER,
      x,
      y,
      allowed_effects,
      data_kind,
      modifiers,
      text_utf16,
      text_utf16_len,
      paths,
      path_count);
}

prism_host_event_t prism_event_drag_leave(void) {
  prism_host_event_t ev;
  memset(&ev, 0, sizeof(ev));
  ev.tag = PRISM_EVENT_TAG_DRAG_LEAVE;
  return ev;
}

prism_host_event_t prism_event_drag_drop(
    double x,
    double y,
    int32_t allowed_effects,
    int32_t data_kind,
    int32_t modifiers,
    const uint16_t *text_utf16,
    int32_t text_utf16_len,
    const prism_utf16_slice_t *paths,
    int32_t path_count) {
  return make_drag_event(
      PRISM_EVENT_TAG_DRAG_DROP,
      x,
      y,
      allowed_effects,
      data_kind,
      modifiers,
      text_utf16,
      text_utf16_len,
      paths,
      path_count);
}

prism_host_event_t prism_event_external_focus_changed(
    int32_t slot_id,
    int32_t focused) {
  prism_host_event_t ev;
  memset(&ev, 0, sizeof(ev));
  ev.tag = PRISM_EVENT_TAG_EXTERNAL_FOCUS_CHANGED;
  ev.pointer_id = slot_id;
  ev.button = focused ? 1 : 0;
  return ev;
}

prism_host_event_t prism_event_close_requested(void) {
  prism_host_event_t ev;
  memset(&ev, 0, sizeof(ev));
  ev.tag = PRISM_EVENT_TAG_CLOSE_REQUESTED;
  return ev;
}

prism_host_event_t prism_event_child_popup_dismiss_requested(int32_t popup_id) {
  prism_host_event_t ev;
  memset(&ev, 0, sizeof(ev));
  ev.tag = PRISM_EVENT_TAG_CHILD_POPUP_DISMISS_REQUESTED;
  ev.pointer_id = popup_id;
  return ev;
}

prism_host_event_t prism_event_system_appearance_changed(int32_t dark) {
  prism_host_event_t ev;
  memset(&ev, 0, sizeof(ev));
  ev.tag = PRISM_EVENT_TAG_SYSTEM_APPEARANCE_CHANGED;
  ev.pointer_id = dark ? 1 : 0;
  return ev;
}

static int is_var_utf16_event_tag(int32_t tag) {
  return tag == PRISM_EVENT_TAG_KEY_EVENT ||
         tag == PRISM_EVENT_TAG_IME_SET_MARKED_TEXT ||
         tag == PRISM_EVENT_TAG_IME_UPDATE_COMPOSITION ||
         tag == PRISM_EVENT_TAG_IME_INSERT_TEXT ||
         tag == PRISM_EVENT_TAG_CLIPBOARD_PASTE ||
         tag == PRISM_EVENT_TAG_A11Y_ACTION;
}

static int is_var_drag_event_tag(int32_t tag) {
  return tag == PRISM_EVENT_TAG_DRAG_ENTER ||
         tag == PRISM_EVENT_TAG_DRAG_OVER ||
         tag == PRISM_EVENT_TAG_DRAG_DROP;
}

static int32_t validate_key_fields(
    int32_t key_kind,
    int32_t key_code_tag,
    int32_t key_arg,
    int32_t modifiers,
    int32_t *err_off) {
  if (key_kind < PRISM_KEY_KIND_DOWN || key_kind > PRISM_KEY_KIND_UP) {
    set_err_off(err_off, 16);
    return PRISM_ERR_INVALID_ENUM_TAG;
  }
  if (key_code_tag < PRISM_KEY_CODE_CHAR || key_code_tag > PRISM_KEY_CODE_NAMED) {
    set_err_off(err_off, 20);
    return PRISM_ERR_INVALID_ENUM_TAG;
  }
  if (key_code_tag == PRISM_KEY_CODE_CHAR) {
    if (key_arg < 0 || key_arg > 0x10FFFF ||
        (key_arg >= 0xD800 && key_arg <= 0xDFFF)) {
      set_err_off(err_off, 24);
      return PRISM_ERR_INVALID_VALUE;
    }
  } else if (key_code_tag == PRISM_KEY_CODE_F) {
    if (key_arg < 1 || key_arg > 24) {
      set_err_off(err_off, 24);
      return PRISM_ERR_INVALID_VALUE;
    }
  } else if (key_arg != 0) {
    set_err_off(err_off, 24);
    return PRISM_ERR_INVALID_VALUE;
  }
  if ((modifiers & ~PRISM_MODIFIERS_VALID_MASK) != 0) {
    set_err_off(err_off, 28);
    return PRISM_ERR_INVALID_FLAGS;
  }
  return PRISM_OK;
}

static int32_t validate_replacement_range(
    int32_t rep_start,
    int32_t rep_len,
    int32_t start_off,
    int32_t len_off,
    int32_t *err_off) {
  if (rep_start < PRISM_IME_NO_REPLACEMENT) {
    set_err_off(err_off, start_off);
    return PRISM_ERR_INVALID_VALUE;
  }
  if (rep_start == PRISM_IME_NO_REPLACEMENT) {
    if (rep_len != 0) {
      set_err_off(err_off, len_off);
      return PRISM_ERR_INVALID_VALUE;
    }
  } else if (rep_len < 0) {
    set_err_off(err_off, len_off);
    return PRISM_ERR_NEGATIVE_COUNT;
  }
  return PRISM_OK;
}

static void write_utf16le_units(uint8_t *dst, const uint16_t *units, int32_t count) {
  for (int32_t i = 0; i < count; i++) {
    uint16_t cu = units[i];
    dst[i * 2] = (uint8_t)(cu & 0xFFU);
    dst[i * 2 + 1] = (uint8_t)((cu >> 8) & 0xFFU);
  }
}

int32_t prism_host_event_aligned_bytes(int32_t utf16_len) {
  if (utf16_len < 0 || utf16_len > PRISM_HOST_EVENT_MAX_UTF16_LEN) {
    return -1;
  }
  if (utf16_len == 0) {
    return PRISM_HOST_EVENT_BYTES;
  }
  int64_t bytes64 = (int64_t)PRISM_HOST_EVENT_BYTES +
                    (((int64_t)utf16_len + 3) / 4) * (int64_t)PRISM_WIRE_ALIGNMENT;
  if (bytes64 > (int64_t)INT32_MAX) {
    return -1;
  }
  return (int32_t)bytes64;
}

int32_t prism_host_event_encoded_size(
    const prism_host_event_t *ev,
    size_t *out_size) {
  if (ev == NULL || out_size == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (ev->tag == PRISM_EVENT_TAG_POINTER_WHEEL) {
    *out_size = (size_t)PRISM_HOST_EVENT_WHEEL_BYTES;
    return PRISM_OK;
  }
  if (is_var_utf16_event_tag(ev->tag)) {
    if (ev->text_utf16_len < 0) {
      return PRISM_ERR_NEGATIVE_COUNT;
    }
    if (ev->text_utf16_len > PRISM_HOST_EVENT_MAX_UTF16_LEN) {
      return PRISM_ERR_INVALID_VALUE;
    }
    int32_t aligned = prism_host_event_aligned_bytes(ev->text_utf16_len);
    if (aligned < PRISM_HOST_EVENT_BYTES) {
      return PRISM_ERR_INVALID_VALUE;
    }
    *out_size = (size_t)aligned;
    return PRISM_OK;
  }
  if (is_var_drag_event_tag(ev->tag)) {
    if (ev->text_utf16_len < 0) {
      return PRISM_ERR_NEGATIVE_COUNT;
    }
    if (ev->text_utf16_len > PRISM_HOST_EVENT_MAX_UTF16_LEN) {
      return PRISM_ERR_INVALID_VALUE;
    }
    if (ev->path_count < 0) {
      return PRISM_ERR_NEGATIVE_COUNT;
    }
    if (ev->path_count > PRISM_HOST_EVENT_MAX_DRAG_PATHS) {
      return PRISM_ERR_INVALID_VALUE;
    }
    if (ev->path_count > 0 && ev->paths_utf16 == NULL) {
      return PRISM_ERR_INVALID_ARG;
    }
    int64_t total64 = (int64_t)PRISM_HOST_EVENT_DRAG_MIN_BYTES +
                      (((int64_t)ev->text_utf16_len + 1) / 2) * 4;
    for (int32_t i = 0; i < ev->path_count; i++) {
      int32_t pl = ev->paths_utf16[i].len;
      if (pl < 0) {
        return PRISM_ERR_NEGATIVE_COUNT;
      }
      if (pl > PRISM_HOST_EVENT_MAX_UTF16_LEN) {
        return PRISM_ERR_INVALID_VALUE;
      }
      total64 += 4 + (((int64_t)pl + 1) / 2) * 4;
      if (total64 > 2147483640LL) {
        return PRISM_ERR_INVALID_VALUE;
      }
    }
    total64 = ((total64 + 7) / 8) * 8;
    *out_size = (size_t)total64;
    return PRISM_OK;
  }
  if ((ev->tag >= PRISM_EVENT_TAG_POINTER_MOVE &&
       ev->tag <= PRISM_EVENT_TAG_CLIPBOARD_PASTE) ||
      ev->tag == PRISM_EVENT_TAG_MENU_COMMAND ||
      ev->tag == PRISM_EVENT_TAG_DRAG_LEAVE ||
      ev->tag == PRISM_EVENT_TAG_EXTERNAL_FOCUS_CHANGED ||
      ev->tag == PRISM_EVENT_TAG_CLOSE_REQUESTED ||
      ev->tag == PRISM_EVENT_TAG_CHILD_POPUP_DISMISS_REQUESTED ||
      ev->tag == PRISM_EVENT_TAG_SYSTEM_APPEARANCE_CHANGED) {
    *out_size = (size_t)PRISM_HOST_EVENT_BYTES;
    return PRISM_OK;
  }
  return PRISM_ERR_INVALID_ENUM_TAG;
}

int32_t prism_encode_host_event_ex(
    const prism_host_event_t *ev,
    uint8_t *out_buf,
    size_t out_cap,
    size_t *out_written) {
  if (ev == NULL || out_buf == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  size_t need = 0;
  int32_t rc = prism_host_event_encoded_size(ev, &need);
  if (rc != PRISM_OK) {
    return rc;
  }
  if (out_cap < need) {
    return PRISM_ERR_TRUNCATED_PAYLOAD;
  }
  memset(out_buf, 0, need);
  write_u32_le(out_buf + 0, PRISM_HOST_EVENT_MAGIC);
  write_i32_le(out_buf + 4, PRISM_PROTOCOL_VERSION);
  write_i32_le(out_buf + 8, ev->tag);
  write_i32_le(out_buf + 12, (int32_t)need);

  switch (ev->tag) {
    case PRISM_EVENT_TAG_POINTER_MOVE:
      if (ev->pointer_id < 0) return PRISM_ERR_INVALID_VALUE;
      if ((ev->modifiers & ~PRISM_MODIFIERS_VALID_MASK) != 0) return PRISM_ERR_INVALID_FLAGS;
      if (!isfinite(ev->f0) || !isfinite(ev->f1)) return PRISM_ERR_NON_FINITE_FLOAT;
      write_i32_le(out_buf + 16, ev->pointer_id);
      write_i32_le(out_buf + 28, ev->modifiers);
      write_f64_le(out_buf + 32, ev->f0);
      write_f64_le(out_buf + 40, ev->f1);
      break;

    case PRISM_EVENT_TAG_POINTER_DOWN:
    case PRISM_EVENT_TAG_POINTER_UP:
      if (ev->pointer_id < 0) return PRISM_ERR_INVALID_VALUE;
      if (ev->button < PRISM_MOUSE_BUTTON_NONE || ev->button > PRISM_MOUSE_BUTTON_FORWARD) {
        return PRISM_ERR_INVALID_ENUM_TAG;
      }
      if (ev->click_count < 0) return PRISM_ERR_NEGATIVE_COUNT;
      if ((ev->modifiers & ~PRISM_MODIFIERS_VALID_MASK) != 0) return PRISM_ERR_INVALID_FLAGS;
      if (!isfinite(ev->f0) || !isfinite(ev->f1)) return PRISM_ERR_NON_FINITE_FLOAT;
      write_i32_le(out_buf + 16, ev->pointer_id);
      write_i32_le(out_buf + 20, ev->button);
      write_i32_le(out_buf + 24, ev->click_count);
      write_i32_le(out_buf + 28, ev->modifiers);
      write_f64_le(out_buf + 32, ev->f0);
      write_f64_le(out_buf + 40, ev->f1);
      break;

    case PRISM_EVENT_TAG_POINTER_LEAVE_VIEWPORT:
    case PRISM_EVENT_TAG_POINTER_CANCEL:
      if (ev->pointer_id < 0) return PRISM_ERR_INVALID_VALUE;
      write_i32_le(out_buf + 16, ev->pointer_id);
      break;

    case PRISM_EVENT_TAG_RESIZE:
      if (!isfinite(ev->f0) || !isfinite(ev->f1) || !isfinite(ev->f2)) {
        return PRISM_ERR_NON_FINITE_FLOAT;
      }
      if (ev->f0 <= 0.0 || ev->f1 <= 0.0 || ev->f2 <= 0.0) {
        return PRISM_ERR_INVALID_VALUE;
      }
      write_f64_le(out_buf + 32, ev->f0);
      write_f64_le(out_buf + 40, ev->f1);
      write_f64_le(out_buf + 48, ev->f2);
      break;

    case PRISM_EVENT_TAG_CLOSE:
    case PRISM_EVENT_TAG_CLOSE_REQUESTED:
    case PRISM_EVENT_TAG_TRIGGER_CLEAR_LAST_NODE:
    case PRISM_EVENT_TAG_TRIGGER_VISUAL_ONLY_UPDATE:
    case PRISM_EVENT_TAG_IDLE_TICK:
    case PRISM_EVENT_TAG_SURFACE_LOST:
    case PRISM_EVENT_TAG_CARET_BLINK_TICK:
    case PRISM_EVENT_TAG_IME_UNMARK_TEXT:
    case PRISM_EVENT_TAG_IME_CANCEL_COMPOSITION:
      break;

    case PRISM_EVENT_TAG_PROBE_STEP:
      if (ev->pointer_id < PRISM_PROBE_STEP_MIN ||
          ev->pointer_id > PRISM_PROBE_STEP_MAX) {
        return PRISM_ERR_INVALID_VALUE;
      }
      write_i32_le(out_buf + 16, ev->pointer_id);
      break;

    case PRISM_EVENT_TAG_POINTER_WHEEL:
      if (ev->pointer_id < 0) return PRISM_ERR_INVALID_VALUE;
      if ((ev->modifiers & ~PRISM_MODIFIERS_VALID_MASK) != 0) return PRISM_ERR_INVALID_FLAGS;
      if (!isfinite(ev->f0) || !isfinite(ev->f1) ||
          !isfinite(ev->f2) || !isfinite(ev->f3)) {
        return PRISM_ERR_NON_FINITE_FLOAT;
      }
      write_i32_le(out_buf + 16, ev->pointer_id);
      write_i32_le(out_buf + 28, ev->modifiers);
      write_f64_le(out_buf + 32, ev->f0);
      write_f64_le(out_buf + 40, ev->f1);
      write_f64_le(out_buf + 48, ev->f2);
      write_f64_le(out_buf + 56, ev->f3);
      break;

    case PRISM_EVENT_TAG_KEY_EVENT:
      rc = validate_key_fields(
          ev->pointer_id, ev->button, ev->click_count, ev->modifiers, NULL);
      if (rc != PRISM_OK) return rc;
      if (ev->text_utf16_len > 0 && ev->text_utf16 == NULL) {
        return PRISM_ERR_INVALID_ARG;
      }
      write_i32_le(out_buf + 16, ev->pointer_id);
      write_i32_le(out_buf + 20, ev->button);
      write_i32_le(out_buf + 24, ev->click_count);
      write_i32_le(out_buf + 28, ev->modifiers);
      write_i32_le(out_buf + 32, ev->text_utf16_len);
      if (ev->text_utf16_len > 0) {
        write_utf16le_units(out_buf + PRISM_HOST_EVENT_BYTES, ev->text_utf16, ev->text_utf16_len);
      }
      break;

    case PRISM_EVENT_TAG_IME_SET_MARKED_TEXT:
      if (ev->pointer_id < 0) return PRISM_ERR_NEGATIVE_COUNT;
      if (ev->button < 0) return PRISM_ERR_NEGATIVE_COUNT;
      rc = validate_replacement_range(ev->click_count, ev->modifiers, 24, 28, NULL);
      if (rc != PRISM_OK) return rc;
      if (ev->text_utf16_len > 0 && ev->text_utf16 == NULL) {
        return PRISM_ERR_INVALID_ARG;
      }
      write_i32_le(out_buf + 16, ev->pointer_id);
      write_i32_le(out_buf + 20, ev->button);
      write_i32_le(out_buf + 24, ev->click_count);
      write_i32_le(out_buf + 28, ev->modifiers);
      write_i32_le(out_buf + 32, ev->text_utf16_len);
      if (ev->text_utf16_len > 0) {
        write_utf16le_units(out_buf + PRISM_HOST_EVENT_BYTES, ev->text_utf16, ev->text_utf16_len);
      }
      break;

    case PRISM_EVENT_TAG_IME_UPDATE_COMPOSITION:
      if (ev->pointer_id < 0) return PRISM_ERR_NEGATIVE_COUNT;
      if (ev->text_utf16_len > 0 && ev->text_utf16 == NULL) {
        return PRISM_ERR_INVALID_ARG;
      }
      write_i32_le(out_buf + 16, ev->pointer_id);
      write_i32_le(out_buf + 32, ev->text_utf16_len);
      if (ev->text_utf16_len > 0) {
        write_utf16le_units(out_buf + PRISM_HOST_EVENT_BYTES, ev->text_utf16, ev->text_utf16_len);
      }
      break;

    case PRISM_EVENT_TAG_IME_INSERT_TEXT:
      rc = validate_replacement_range(ev->pointer_id, ev->button, 16, 20, NULL);
      if (rc != PRISM_OK) return rc;
      if (ev->text_utf16_len > 0 && ev->text_utf16 == NULL) {
        return PRISM_ERR_INVALID_ARG;
      }
      write_i32_le(out_buf + 16, ev->pointer_id);
      write_i32_le(out_buf + 20, ev->button);
      write_i32_le(out_buf + 32, ev->text_utf16_len);
      if (ev->text_utf16_len > 0) {
        write_utf16le_units(out_buf + PRISM_HOST_EVENT_BYTES, ev->text_utf16, ev->text_utf16_len);
      }
      break;

    case PRISM_EVENT_TAG_WORKSPACE_ACTION:
      if (ev->pointer_id < PRISM_WORKSPACE_ACTION_MIN ||
          ev->pointer_id > PRISM_WORKSPACE_ACTION_MAX) {
        return PRISM_ERR_INVALID_ENUM_TAG;
      }
      write_i32_le(out_buf + 16, ev->pointer_id);
      write_i32_le(out_buf + 20, ev->button);
      write_i32_le(out_buf + 24, ev->click_count);
      break;

    case PRISM_EVENT_TAG_CLIPBOARD_PASTE:
      if (ev->text_utf16_len > 0 && ev->text_utf16 == NULL) {
        return PRISM_ERR_INVALID_ARG;
      }
      write_i32_le(out_buf + 32, ev->text_utf16_len);
      if (ev->text_utf16_len > 0) {
        write_utf16le_units(out_buf + PRISM_HOST_EVENT_BYTES, ev->text_utf16, ev->text_utf16_len);
      }
      break;

    case PRISM_EVENT_TAG_A11Y_ACTION:
      if (ev->pointer_id < 1) {
        return PRISM_ERR_INVALID_VALUE;
      }
      if (ev->button < PRISM_A11Y_ACTION_MIN || ev->button > PRISM_A11Y_ACTION_MAX) {
        return PRISM_ERR_INVALID_ENUM_TAG;
      }
      if (ev->button != PRISM_A11Y_ACTION_SET_VALUE && ev->text_utf16_len != 0) {
        return PRISM_ERR_INVALID_VALUE;
      }
      if (ev->text_utf16_len > 0 && ev->text_utf16 == NULL) {
        return PRISM_ERR_INVALID_ARG;
      }
      write_i32_le(out_buf + 16, ev->pointer_id);
      write_i32_le(out_buf + 20, ev->button);
      write_i32_le(out_buf + 32, ev->text_utf16_len);
      if (ev->text_utf16_len > 0) {
        write_utf16le_units(out_buf + PRISM_HOST_EVENT_BYTES, ev->text_utf16, ev->text_utf16_len);
      }
      break;

    case PRISM_EVENT_TAG_MENU_COMMAND:
      if (ev->pointer_id < 1) {
        return PRISM_ERR_INVALID_VALUE;
      }
      if (ev->button < PRISM_MENU_COMMAND_SOURCE_MIN ||
          ev->button > PRISM_MENU_COMMAND_SOURCE_MAX) {
        return PRISM_ERR_INVALID_ENUM_TAG;
      }
      write_i32_le(out_buf + 16, ev->pointer_id);
      write_i32_le(out_buf + 20, ev->button);
      break;

    case PRISM_EVENT_TAG_DRAG_LEAVE:
      break;

    case PRISM_EVENT_TAG_EXTERNAL_FOCUS_CHANGED:
      if (ev->pointer_id < 0) {
        return PRISM_ERR_INVALID_VALUE;
      }
      if (ev->button != 0 && ev->button != 1) {
        return PRISM_ERR_INVALID_VALUE;
      }
      write_i32_le(out_buf + 16, ev->pointer_id);
      write_i32_le(out_buf + 20, ev->button);
      break;

    case PRISM_EVENT_TAG_CHILD_POPUP_DISMISS_REQUESTED:
      if (ev->pointer_id < 1) {
        return PRISM_ERR_INVALID_VALUE;
      }
      write_i32_le(out_buf + 16, ev->pointer_id);
      break;

    case PRISM_EVENT_TAG_SYSTEM_APPEARANCE_CHANGED:
      if (ev->pointer_id != 0 && ev->pointer_id != 1) {
        return PRISM_ERR_INVALID_VALUE;
      }
      write_i32_le(out_buf + 16, ev->pointer_id);
      break;

    case PRISM_EVENT_TAG_DRAG_ENTER:
    case PRISM_EVENT_TAG_DRAG_OVER:
    case PRISM_EVENT_TAG_DRAG_DROP: {
      if ((ev->pointer_id & ~PRISM_DROP_EFFECT_VALID_MASK) != 0) {
        return PRISM_ERR_INVALID_FLAGS;
      }
      if ((ev->button & ~PRISM_DRAG_DATA_VALID_MASK) != 0) {
        return PRISM_ERR_INVALID_FLAGS;
      }
      if ((ev->modifiers & ~PRISM_MODIFIERS_VALID_MASK) != 0) {
        return PRISM_ERR_INVALID_FLAGS;
      }
      if (!isfinite(ev->f0) || !isfinite(ev->f1)) {
        return PRISM_ERR_NON_FINITE_FLOAT;
      }
      if ((ev->button & PRISM_DRAG_DATA_TEXT) == 0 && ev->text_utf16_len != 0) {
        return PRISM_ERR_INVALID_VALUE;
      }
      if ((ev->button & PRISM_DRAG_DATA_FILES) == 0 && ev->path_count != 0) {
        return PRISM_ERR_INVALID_VALUE;
      }
      if (ev->text_utf16_len > 0 && ev->text_utf16 == NULL) {
        return PRISM_ERR_INVALID_ARG;
      }
      write_i32_le(out_buf + 16, ev->pointer_id);
      write_i32_le(out_buf + 20, ev->button);
      write_i32_le(out_buf + 24, 0);
      write_i32_le(out_buf + 28, ev->modifiers);
      write_f64_le(out_buf + 32, ev->f0);
      write_f64_le(out_buf + 40, ev->f1);
      write_i32_le(out_buf + 56, ev->text_utf16_len);
      write_i32_le(out_buf + 60, ev->path_count);
      size_t pos = (size_t)PRISM_HOST_EVENT_DRAG_MIN_BYTES;
      if (ev->text_utf16_len > 0) {
        write_utf16le_units(out_buf + pos, ev->text_utf16, ev->text_utf16_len);
      }
      pos += (size_t)((((int64_t)ev->text_utf16_len + 1) / 2) * 4);
      for (int32_t i = 0; i < ev->path_count; i++) {
        int32_t pl = ev->paths_utf16[i].len;
        if (pl > 0 && ev->paths_utf16[i].units == NULL) {
          return PRISM_ERR_INVALID_ARG;
        }
        write_i32_le(out_buf + pos, pl);
        pos += 4;
        if (pl > 0) {
          write_utf16le_units(out_buf + pos, ev->paths_utf16[i].units, pl);
        }
        pos += (size_t)((((int64_t)pl + 1) / 2) * 4);
      }
      break;
    }

    default:
      return PRISM_ERR_INVALID_ENUM_TAG;
  }

  if (out_written != NULL) {
    *out_written = need;
  }
  return PRISM_OK;
}

int32_t prism_encode_host_event(
    const prism_host_event_t *ev,
    uint8_t out_buf[PRISM_HOST_EVENT_BYTES]) {
  size_t need = 0;
  int32_t rc = prism_host_event_encoded_size(ev, &need);
  if (rc != PRISM_OK) {
    return rc;
  }
  if (need != (size_t)PRISM_HOST_EVENT_BYTES) {
    return PRISM_ERR_LENGTH_MISMATCH;
  }
  return prism_encode_host_event_ex(ev, out_buf, (size_t)PRISM_HOST_EVENT_BYTES, NULL);
}

int32_t prism_host_event_read_utf16(
    const prism_host_event_t *ev,
    uint16_t *out_units,
    int32_t cap) {
  if (ev == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (ev->text_utf16_len < 0) {
    return PRISM_ERR_NEGATIVE_COUNT;
  }
  if (ev->text_utf16_len == 0) {
    return PRISM_OK;
  }
  if (out_units == NULL || cap < ev->text_utf16_len) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (ev->text_utf16_le_bytes != NULL) {
    for (int32_t i = 0; i < ev->text_utf16_len; i++) {
      uint16_t lo = (uint16_t)ev->text_utf16_le_bytes[i * 2];
      uint16_t hi = (uint16_t)ev->text_utf16_le_bytes[i * 2 + 1];
      out_units[i] = (uint16_t)(lo | (hi << 8));
    }
    return PRISM_OK;
  }
  if (ev->text_utf16 != NULL) {
    memcpy(out_units, ev->text_utf16, (size_t)ev->text_utf16_len * sizeof(uint16_t));
    return PRISM_OK;
  }
  return PRISM_ERR_INVALID_ARG;
}

int32_t prism_host_event_read_drag_path(
    const prism_host_event_t *ev,
    int32_t index,
    uint16_t *out_units,
    int32_t cap,
    int32_t *out_len) {
  if (ev == NULL || out_len == NULL || cap < 0) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (index < 0 || index >= ev->path_count) {
    *out_len = 0;
    return PRISM_ERR_INVALID_ARG;
  }
  if (ev->paths_wire_bytes != NULL) {
    int32_t pos = 0;
    for (int32_t i = 0; i < ev->path_count; i++) {
      if (pos + 4 > ev->paths_wire_len) {
        return PRISM_ERR_TRUNCATED_PAYLOAD;
      }
      int32_t pl = read_i32_le(ev->paths_wire_bytes + pos);
      int32_t aligned = (int32_t)((((int64_t)pl + 1) / 2) * 4);
      if (pl < 0 || pos + 4 + aligned > ev->paths_wire_len) {
        return PRISM_ERR_TRUNCATED_PAYLOAD;
      }
      if (i == index) {
        *out_len = pl;
        if (pl == 0) {
          return PRISM_OK;
        }
        if (out_units == NULL || cap < pl) {
          return PRISM_ERR_BUFFER_TOO_SMALL;
        }
        return prism_a11y_read_utf16le(
            ev->paths_wire_bytes + pos + 4, pl, out_units, cap);
      }
      pos += 4 + aligned;
    }
    return PRISM_ERR_INVALID_ARG;
  }
  if (ev->paths_utf16 != NULL) {
    int32_t pl = ev->paths_utf16[index].len;
    if (pl < 0) {
      return PRISM_ERR_NEGATIVE_COUNT;
    }
    *out_len = pl;
    if (pl == 0) {
      return PRISM_OK;
    }
    if (out_units == NULL || cap < pl) {
      return PRISM_ERR_BUFFER_TOO_SMALL;
    }
    if (ev->paths_utf16[index].units == NULL) {
      return PRISM_ERR_INVALID_ARG;
    }
    memcpy(out_units, ev->paths_utf16[index].units, (size_t)pl * sizeof(uint16_t));
    return PRISM_OK;
  }
  return PRISM_ERR_INVALID_ARG;
}

static int32_t check_zero_i32_field(const uint8_t *bytes, int32_t off, int32_t *err_off) {
  if (read_i32_le(bytes + off) != 0) {
    set_err_off(err_off, off);
    return PRISM_ERR_NON_ZERO_PADDING;
  }
  return PRISM_OK;
}

static int32_t check_zero_u64_field(const uint8_t *bytes, int32_t off, int32_t *err_off) {
  if (read_u64_le(bytes + off) != 0ULL) {
    set_err_off(err_off, off);
    return PRISM_ERR_NON_ZERO_PADDING;
  }
  return PRISM_OK;
}

int32_t prism_decode_host_event(
    const uint8_t *bytes,
    size_t len,
    prism_host_event_t *out_ev,
    int32_t *out_err_offset) {
  if (bytes == NULL || out_ev == NULL) {
    set_err_off(out_err_offset, 0);
    return PRISM_ERR_INVALID_ARG;
  }
  memset(out_ev, 0, sizeof(*out_ev));
  if (len < 16) {
    set_err_off(out_err_offset, 0);
    return PRISM_ERR_TRUNCATED_HEADER;
  }
  uint32_t magic = read_u32_le(bytes + 0);
  if (magic != PRISM_HOST_EVENT_MAGIC) {
    set_err_off(out_err_offset, 0);
    return PRISM_ERR_INVALID_MAGIC;
  }
  int32_t version = read_i32_le(bytes + 4);
  if (version != PRISM_PROTOCOL_VERSION) {
    set_err_off(out_err_offset, 4);
    return PRISM_ERR_UNSUPPORTED_VERSION;
  }
  int32_t tag = read_i32_le(bytes + 8);
  int32_t declared_len = read_i32_le(bytes + 12);
  if ((len % (size_t)PRISM_WIRE_ALIGNMENT) != 0) {
    set_err_off(out_err_offset, (int32_t)len);
    return PRISM_ERR_UNALIGNED_LENGTH;
  }
  if (tag == PRISM_EVENT_TAG_POINTER_WHEEL) {
    if (declared_len != PRISM_HOST_EVENT_WHEEL_BYTES) {
      set_err_off(out_err_offset, 12);
      return PRISM_ERR_LENGTH_MISMATCH;
    }
    if (len < (size_t)PRISM_HOST_EVENT_WHEEL_BYTES) {
      set_err_off(out_err_offset, (int32_t)len);
      return PRISM_ERR_TRUNCATED_PAYLOAD;
    }
    if (len > (size_t)PRISM_HOST_EVENT_WHEEL_BYTES) {
      set_err_off(out_err_offset, PRISM_HOST_EVENT_WHEEL_BYTES);
      return PRISM_ERR_TRAILING_BYTES;
    }
  } else if (is_var_utf16_event_tag(tag)) {
    if (declared_len < PRISM_HOST_EVENT_BYTES) {
      set_err_off(out_err_offset, 12);
      return PRISM_ERR_LENGTH_MISMATCH;
    }
    if ((declared_len % PRISM_WIRE_ALIGNMENT) != 0) {
      set_err_off(out_err_offset, 12);
      return PRISM_ERR_UNALIGNED_LENGTH;
    }
    if (len < (size_t)PRISM_HOST_EVENT_BYTES) {
      set_err_off(out_err_offset, (int32_t)len);
      return PRISM_ERR_TRUNCATED_PAYLOAD;
    }
  } else if (is_var_drag_event_tag(tag)) {
    if (declared_len < PRISM_HOST_EVENT_DRAG_MIN_BYTES) {
      set_err_off(out_err_offset, 12);
      return PRISM_ERR_LENGTH_MISMATCH;
    }
    if ((declared_len % PRISM_WIRE_ALIGNMENT) != 0) {
      set_err_off(out_err_offset, 12);
      return PRISM_ERR_UNALIGNED_LENGTH;
    }
    if (len < (size_t)declared_len) {
      set_err_off(out_err_offset, (int32_t)len);
      return PRISM_ERR_TRUNCATED_PAYLOAD;
    }
    if (len > (size_t)declared_len) {
      set_err_off(out_err_offset, declared_len);
      return PRISM_ERR_TRAILING_BYTES;
    }
  } else if ((tag >= PRISM_EVENT_TAG_POINTER_MOVE &&
              tag <= PRISM_EVENT_TAG_CLIPBOARD_PASTE) ||
             tag == PRISM_EVENT_TAG_MENU_COMMAND ||
             tag == PRISM_EVENT_TAG_DRAG_LEAVE ||
             tag == PRISM_EVENT_TAG_EXTERNAL_FOCUS_CHANGED ||
             tag == PRISM_EVENT_TAG_CLOSE_REQUESTED ||
             tag == PRISM_EVENT_TAG_CHILD_POPUP_DISMISS_REQUESTED ||
             tag == PRISM_EVENT_TAG_SYSTEM_APPEARANCE_CHANGED) {
    if (declared_len != PRISM_HOST_EVENT_BYTES) {
      set_err_off(out_err_offset, 12);
      return PRISM_ERR_LENGTH_MISMATCH;
    }
    if (len < (size_t)PRISM_HOST_EVENT_BYTES) {
      set_err_off(out_err_offset, (int32_t)len);
      return PRISM_ERR_TRUNCATED_PAYLOAD;
    }
    if (len > (size_t)PRISM_HOST_EVENT_BYTES) {
      set_err_off(out_err_offset, PRISM_HOST_EVENT_BYTES);
      return PRISM_ERR_TRAILING_BYTES;
    }
  } else {
    set_err_off(out_err_offset, 8);
    return PRISM_ERR_INVALID_ENUM_TAG;
  }

  int32_t pointer_id = read_i32_le(bytes + 16);
  int32_t button = read_i32_le(bytes + 20);
  int32_t click_count = read_i32_le(bytes + 24);
  int32_t modifiers = read_i32_le(bytes + 28);
  int32_t rc = PRISM_OK;

  out_ev->tag = tag;

  switch (tag) {
    case PRISM_EVENT_TAG_POINTER_MOVE: {
      if (pointer_id < 0) { set_err_off(out_err_offset, 16); return PRISM_ERR_INVALID_VALUE; }
      if ((rc = check_zero_i32_field(bytes, 20, out_err_offset)) != PRISM_OK) return rc;
      if ((rc = check_zero_i32_field(bytes, 24, out_err_offset)) != PRISM_OK) return rc;
      if ((modifiers & ~PRISM_MODIFIERS_VALID_MASK) != 0) {
        set_err_off(out_err_offset, 28);
        return PRISM_ERR_INVALID_FLAGS;
      }
      double x = read_f64_le(bytes + 32);
      if (!isfinite(x)) { set_err_off(out_err_offset, 32); return PRISM_ERR_NON_FINITE_FLOAT; }
      double y = read_f64_le(bytes + 40);
      if (!isfinite(y)) { set_err_off(out_err_offset, 40); return PRISM_ERR_NON_FINITE_FLOAT; }
      if ((rc = check_zero_u64_field(bytes, 48, out_err_offset)) != PRISM_OK) return rc;
      out_ev->pointer_id = pointer_id;
      out_ev->modifiers = modifiers;
      out_ev->f0 = x;
      out_ev->f1 = y;
      return PRISM_OK;
    }

    case PRISM_EVENT_TAG_POINTER_DOWN:
    case PRISM_EVENT_TAG_POINTER_UP: {
      if (pointer_id < 0) { set_err_off(out_err_offset, 16); return PRISM_ERR_INVALID_VALUE; }
      if (button < PRISM_MOUSE_BUTTON_NONE || button > PRISM_MOUSE_BUTTON_FORWARD) {
        set_err_off(out_err_offset, 20);
        return PRISM_ERR_INVALID_ENUM_TAG;
      }
      if (click_count < 0) { set_err_off(out_err_offset, 24); return PRISM_ERR_NEGATIVE_COUNT; }
      if ((modifiers & ~PRISM_MODIFIERS_VALID_MASK) != 0) {
        set_err_off(out_err_offset, 28);
        return PRISM_ERR_INVALID_FLAGS;
      }
      double x = read_f64_le(bytes + 32);
      if (!isfinite(x)) { set_err_off(out_err_offset, 32); return PRISM_ERR_NON_FINITE_FLOAT; }
      double y = read_f64_le(bytes + 40);
      if (!isfinite(y)) { set_err_off(out_err_offset, 40); return PRISM_ERR_NON_FINITE_FLOAT; }
      if ((rc = check_zero_u64_field(bytes, 48, out_err_offset)) != PRISM_OK) return rc;
      out_ev->pointer_id = pointer_id;
      out_ev->button = button;
      out_ev->click_count = click_count;
      out_ev->modifiers = modifiers;
      out_ev->f0 = x;
      out_ev->f1 = y;
      return PRISM_OK;
    }

    case PRISM_EVENT_TAG_POINTER_LEAVE_VIEWPORT: {
      if (pointer_id < 0) { set_err_off(out_err_offset, 16); return PRISM_ERR_INVALID_VALUE; }
      if ((rc = check_zero_i32_field(bytes, 20, out_err_offset)) != PRISM_OK) return rc;
      if ((rc = check_zero_i32_field(bytes, 24, out_err_offset)) != PRISM_OK) return rc;
      if ((rc = check_zero_i32_field(bytes, 28, out_err_offset)) != PRISM_OK) return rc;
      if ((rc = check_zero_u64_field(bytes, 32, out_err_offset)) != PRISM_OK) return rc;
      if ((rc = check_zero_u64_field(bytes, 40, out_err_offset)) != PRISM_OK) return rc;
      if ((rc = check_zero_u64_field(bytes, 48, out_err_offset)) != PRISM_OK) return rc;
      out_ev->pointer_id = pointer_id;
      return PRISM_OK;
    }

    case PRISM_EVENT_TAG_RESIZE: {
      if ((rc = check_zero_i32_field(bytes, 16, out_err_offset)) != PRISM_OK) return rc;
      if ((rc = check_zero_i32_field(bytes, 20, out_err_offset)) != PRISM_OK) return rc;
      if ((rc = check_zero_i32_field(bytes, 24, out_err_offset)) != PRISM_OK) return rc;
      if ((rc = check_zero_i32_field(bytes, 28, out_err_offset)) != PRISM_OK) return rc;
      double w = read_f64_le(bytes + 32);
      if (!isfinite(w)) { set_err_off(out_err_offset, 32); return PRISM_ERR_NON_FINITE_FLOAT; }
      double h = read_f64_le(bytes + 40);
      if (!isfinite(h)) { set_err_off(out_err_offset, 40); return PRISM_ERR_NON_FINITE_FLOAT; }
      double s = read_f64_le(bytes + 48);
      if (!isfinite(s)) { set_err_off(out_err_offset, 48); return PRISM_ERR_NON_FINITE_FLOAT; }
      if (w <= 0.0) { set_err_off(out_err_offset, 32); return PRISM_ERR_INVALID_VALUE; }
      if (h <= 0.0) { set_err_off(out_err_offset, 40); return PRISM_ERR_INVALID_VALUE; }
      if (s <= 0.0) { set_err_off(out_err_offset, 48); return PRISM_ERR_INVALID_VALUE; }
      out_ev->f0 = w;
      out_ev->f1 = h;
      out_ev->f2 = s;
      return PRISM_OK;
    }

    case PRISM_EVENT_TAG_CLOSE:
    case PRISM_EVENT_TAG_CLOSE_REQUESTED:
    case PRISM_EVENT_TAG_TRIGGER_CLEAR_LAST_NODE:
    case PRISM_EVENT_TAG_TRIGGER_VISUAL_ONLY_UPDATE:
    case PRISM_EVENT_TAG_IDLE_TICK:
    case PRISM_EVENT_TAG_SURFACE_LOST: {
      if ((rc = check_zero_i32_field(bytes, 16, out_err_offset)) != PRISM_OK) return rc;
      if ((rc = check_zero_i32_field(bytes, 20, out_err_offset)) != PRISM_OK) return rc;
      if ((rc = check_zero_i32_field(bytes, 24, out_err_offset)) != PRISM_OK) return rc;
      if ((rc = check_zero_i32_field(bytes, 28, out_err_offset)) != PRISM_OK) return rc;
      if ((rc = check_zero_u64_field(bytes, 32, out_err_offset)) != PRISM_OK) return rc;
      if ((rc = check_zero_u64_field(bytes, 40, out_err_offset)) != PRISM_OK) return rc;
      if ((rc = check_zero_u64_field(bytes, 48, out_err_offset)) != PRISM_OK) return rc;
      return PRISM_OK;
    }

    case PRISM_EVENT_TAG_PROBE_STEP: {
      if (pointer_id < PRISM_PROBE_STEP_MIN || pointer_id > PRISM_PROBE_STEP_MAX) {
        set_err_off(out_err_offset, 16);
        return PRISM_ERR_INVALID_VALUE;
      }
      if ((rc = check_zero_i32_field(bytes, 20, out_err_offset)) != PRISM_OK) return rc;
      if ((rc = check_zero_i32_field(bytes, 24, out_err_offset)) != PRISM_OK) return rc;
      if ((rc = check_zero_i32_field(bytes, 28, out_err_offset)) != PRISM_OK) return rc;
      if ((rc = check_zero_u64_field(bytes, 32, out_err_offset)) != PRISM_OK) return rc;
      if ((rc = check_zero_u64_field(bytes, 40, out_err_offset)) != PRISM_OK) return rc;
      if ((rc = check_zero_u64_field(bytes, 48, out_err_offset)) != PRISM_OK) return rc;
      out_ev->pointer_id = pointer_id;
      return PRISM_OK;
    }

    case PRISM_EVENT_TAG_POINTER_WHEEL: {
      if (pointer_id < 0) { set_err_off(out_err_offset, 16); return PRISM_ERR_INVALID_VALUE; }
      if ((rc = check_zero_i32_field(bytes, 20, out_err_offset)) != PRISM_OK) return rc;
      if ((rc = check_zero_i32_field(bytes, 24, out_err_offset)) != PRISM_OK) return rc;
      if ((modifiers & ~PRISM_MODIFIERS_VALID_MASK) != 0) {
        set_err_off(out_err_offset, 28);
        return PRISM_ERR_INVALID_FLAGS;
      }
      double x = read_f64_le(bytes + 32);
      if (!isfinite(x)) { set_err_off(out_err_offset, 32); return PRISM_ERR_NON_FINITE_FLOAT; }
      double y = read_f64_le(bytes + 40);
      if (!isfinite(y)) { set_err_off(out_err_offset, 40); return PRISM_ERR_NON_FINITE_FLOAT; }
      double dx = read_f64_le(bytes + 48);
      if (!isfinite(dx)) { set_err_off(out_err_offset, 48); return PRISM_ERR_NON_FINITE_FLOAT; }
      double dy = read_f64_le(bytes + 56);
      if (!isfinite(dy)) { set_err_off(out_err_offset, 56); return PRISM_ERR_NON_FINITE_FLOAT; }
      out_ev->pointer_id = pointer_id;
      out_ev->modifiers = modifiers;
      out_ev->f0 = x;
      out_ev->f1 = y;
      out_ev->f2 = dx;
      out_ev->f3 = dy;
      return PRISM_OK;
    }

    case PRISM_EVENT_TAG_POINTER_CANCEL: {
      if (pointer_id < 0) { set_err_off(out_err_offset, 16); return PRISM_ERR_INVALID_VALUE; }
      if ((rc = check_zero_i32_field(bytes, 20, out_err_offset)) != PRISM_OK) return rc;
      if ((rc = check_zero_i32_field(bytes, 24, out_err_offset)) != PRISM_OK) return rc;
      if ((rc = check_zero_i32_field(bytes, 28, out_err_offset)) != PRISM_OK) return rc;
      if ((rc = check_zero_u64_field(bytes, 32, out_err_offset)) != PRISM_OK) return rc;
      if ((rc = check_zero_u64_field(bytes, 40, out_err_offset)) != PRISM_OK) return rc;
      if ((rc = check_zero_u64_field(bytes, 48, out_err_offset)) != PRISM_OK) return rc;
      out_ev->pointer_id = pointer_id;
      return PRISM_OK;
    }

    case PRISM_EVENT_TAG_CARET_BLINK_TICK:
    case PRISM_EVENT_TAG_IME_UNMARK_TEXT:
    case PRISM_EVENT_TAG_IME_CANCEL_COMPOSITION: {
      if ((rc = check_zero_i32_field(bytes, 16, out_err_offset)) != PRISM_OK) return rc;
      if ((rc = check_zero_i32_field(bytes, 20, out_err_offset)) != PRISM_OK) return rc;
      if ((rc = check_zero_i32_field(bytes, 24, out_err_offset)) != PRISM_OK) return rc;
      if ((rc = check_zero_i32_field(bytes, 28, out_err_offset)) != PRISM_OK) return rc;
      if ((rc = check_zero_u64_field(bytes, 32, out_err_offset)) != PRISM_OK) return rc;
      if ((rc = check_zero_u64_field(bytes, 40, out_err_offset)) != PRISM_OK) return rc;
      if ((rc = check_zero_u64_field(bytes, 48, out_err_offset)) != PRISM_OK) return rc;
      return PRISM_OK;
    }

    case PRISM_EVENT_TAG_WORKSPACE_ACTION: {
      if (pointer_id < PRISM_WORKSPACE_ACTION_MIN || pointer_id > PRISM_WORKSPACE_ACTION_MAX) {
        set_err_off(out_err_offset, 16);
        return PRISM_ERR_INVALID_ENUM_TAG;
      }
      if ((rc = check_zero_i32_field(bytes, 28, out_err_offset)) != PRISM_OK) return rc;
      if ((rc = check_zero_u64_field(bytes, 32, out_err_offset)) != PRISM_OK) return rc;
      if ((rc = check_zero_u64_field(bytes, 40, out_err_offset)) != PRISM_OK) return rc;
      if ((rc = check_zero_u64_field(bytes, 48, out_err_offset)) != PRISM_OK) return rc;
      out_ev->pointer_id = pointer_id;
      out_ev->button = button;
      out_ev->click_count = click_count;
      return PRISM_OK;
    }

    case PRISM_EVENT_TAG_KEY_EVENT:
    case PRISM_EVENT_TAG_IME_SET_MARKED_TEXT:
    case PRISM_EVENT_TAG_IME_UPDATE_COMPOSITION:
    case PRISM_EVENT_TAG_IME_INSERT_TEXT:
    case PRISM_EVENT_TAG_CLIPBOARD_PASTE:
    case PRISM_EVENT_TAG_A11Y_ACTION: {
      int32_t utf16_len = read_i32_le(bytes + 32);
      if (utf16_len < 0) {
        set_err_off(out_err_offset, 32);
        return PRISM_ERR_NEGATIVE_COUNT;
      }
      if (utf16_len > PRISM_HOST_EVENT_MAX_UTF16_LEN) {
        set_err_off(out_err_offset, 32);
        return PRISM_ERR_INVALID_VALUE;
      }
      int32_t expected_len = prism_host_event_aligned_bytes(utf16_len);
      if (expected_len < PRISM_HOST_EVENT_BYTES) {
        set_err_off(out_err_offset, 32);
        return PRISM_ERR_INVALID_VALUE;
      }
      if (declared_len != expected_len) {
        set_err_off(out_err_offset, 12);
        return PRISM_ERR_LENGTH_MISMATCH;
      }
      if (len < (size_t)expected_len) {
        set_err_off(out_err_offset, (int32_t)len);
        return PRISM_ERR_TRUNCATED_PAYLOAD;
      }
      if (len > (size_t)expected_len) {
        set_err_off(out_err_offset, expected_len);
        return PRISM_ERR_TRAILING_BYTES;
      }
      if ((rc = check_zero_i32_field(bytes, 36, out_err_offset)) != PRISM_OK) return rc;
      if ((rc = check_zero_u64_field(bytes, 40, out_err_offset)) != PRISM_OK) return rc;
      if ((rc = check_zero_u64_field(bytes, 48, out_err_offset)) != PRISM_OK) return rc;

      if (tag == PRISM_EVENT_TAG_KEY_EVENT) {
        rc = validate_key_fields(pointer_id, button, click_count, modifiers, out_err_offset);
        if (rc != PRISM_OK) return rc;
        out_ev->pointer_id = pointer_id;
        out_ev->button = button;
        out_ev->click_count = click_count;
        out_ev->modifiers = modifiers;
      } else if (tag == PRISM_EVENT_TAG_IME_SET_MARKED_TEXT) {
        if (pointer_id < 0) { set_err_off(out_err_offset, 16); return PRISM_ERR_NEGATIVE_COUNT; }
        if (button < 0) { set_err_off(out_err_offset, 20); return PRISM_ERR_NEGATIVE_COUNT; }
        rc = validate_replacement_range(click_count, modifiers, 24, 28, out_err_offset);
        if (rc != PRISM_OK) return rc;
        out_ev->pointer_id = pointer_id;
        out_ev->button = button;
        out_ev->click_count = click_count;
        out_ev->modifiers = modifiers;
      } else if (tag == PRISM_EVENT_TAG_IME_UPDATE_COMPOSITION) {
        if (pointer_id < 0) { set_err_off(out_err_offset, 16); return PRISM_ERR_NEGATIVE_COUNT; }
        if ((rc = check_zero_i32_field(bytes, 20, out_err_offset)) != PRISM_OK) return rc;
        if ((rc = check_zero_i32_field(bytes, 24, out_err_offset)) != PRISM_OK) return rc;
        if ((rc = check_zero_i32_field(bytes, 28, out_err_offset)) != PRISM_OK) return rc;
        out_ev->pointer_id = pointer_id;
      } else if (tag == PRISM_EVENT_TAG_IME_INSERT_TEXT) {
        rc = validate_replacement_range(pointer_id, button, 16, 20, out_err_offset);
        if (rc != PRISM_OK) return rc;
        if ((rc = check_zero_i32_field(bytes, 24, out_err_offset)) != PRISM_OK) return rc;
        if ((rc = check_zero_i32_field(bytes, 28, out_err_offset)) != PRISM_OK) return rc;
        out_ev->pointer_id = pointer_id;
        out_ev->button = button;
      } else if (tag == PRISM_EVENT_TAG_CLIPBOARD_PASTE) {
        if ((rc = check_zero_i32_field(bytes, 16, out_err_offset)) != PRISM_OK) return rc;
        if ((rc = check_zero_i32_field(bytes, 20, out_err_offset)) != PRISM_OK) return rc;
        if ((rc = check_zero_i32_field(bytes, 24, out_err_offset)) != PRISM_OK) return rc;
        if ((rc = check_zero_i32_field(bytes, 28, out_err_offset)) != PRISM_OK) return rc;
      } else {
        if (pointer_id < 1) {
          set_err_off(out_err_offset, 16);
          return PRISM_ERR_INVALID_VALUE;
        }
        if (button < PRISM_A11Y_ACTION_MIN || button > PRISM_A11Y_ACTION_MAX) {
          set_err_off(out_err_offset, 20);
          return PRISM_ERR_INVALID_ENUM_TAG;
        }
        if ((rc = check_zero_i32_field(bytes, 24, out_err_offset)) != PRISM_OK) return rc;
        if ((rc = check_zero_i32_field(bytes, 28, out_err_offset)) != PRISM_OK) return rc;
        if (button != PRISM_A11Y_ACTION_SET_VALUE && utf16_len != 0) {
          set_err_off(out_err_offset, 32);
          return PRISM_ERR_INVALID_VALUE;
        }
        out_ev->pointer_id = pointer_id;
        out_ev->button = button;
      }

      int32_t payload_end = PRISM_HOST_EVENT_BYTES + utf16_len * 2;
      for (int32_t p = payload_end; p < expected_len; p++) {
        if (bytes[p] != 0) {
          set_err_off(out_err_offset, p);
          return PRISM_ERR_NON_ZERO_PADDING;
        }
      }
      out_ev->text_utf16_len = utf16_len;
      out_ev->text_utf16_le_bytes = (utf16_len > 0) ? (bytes + PRISM_HOST_EVENT_BYTES) : NULL;
      return PRISM_OK;
    }

    case PRISM_EVENT_TAG_MENU_COMMAND: {
      if (pointer_id < 1) {
        set_err_off(out_err_offset, 16);
        return PRISM_ERR_INVALID_VALUE;
      }
      if (button < PRISM_MENU_COMMAND_SOURCE_MIN ||
          button > PRISM_MENU_COMMAND_SOURCE_MAX) {
        set_err_off(out_err_offset, 20);
        return PRISM_ERR_INVALID_ENUM_TAG;
      }
      if ((rc = check_zero_i32_field(bytes, 24, out_err_offset)) != PRISM_OK) return rc;
      if ((rc = check_zero_i32_field(bytes, 28, out_err_offset)) != PRISM_OK) return rc;
      if ((rc = check_zero_u64_field(bytes, 32, out_err_offset)) != PRISM_OK) return rc;
      if ((rc = check_zero_u64_field(bytes, 40, out_err_offset)) != PRISM_OK) return rc;
      if ((rc = check_zero_u64_field(bytes, 48, out_err_offset)) != PRISM_OK) return rc;
      out_ev->pointer_id = pointer_id;
      out_ev->button = button;
      return PRISM_OK;
    }

    case PRISM_EVENT_TAG_DRAG_LEAVE: {
      if ((rc = check_zero_i32_field(bytes, 16, out_err_offset)) != PRISM_OK) return rc;
      if ((rc = check_zero_i32_field(bytes, 20, out_err_offset)) != PRISM_OK) return rc;
      if ((rc = check_zero_i32_field(bytes, 24, out_err_offset)) != PRISM_OK) return rc;
      if ((rc = check_zero_i32_field(bytes, 28, out_err_offset)) != PRISM_OK) return rc;
      if ((rc = check_zero_u64_field(bytes, 32, out_err_offset)) != PRISM_OK) return rc;
      if ((rc = check_zero_u64_field(bytes, 40, out_err_offset)) != PRISM_OK) return rc;
      if ((rc = check_zero_u64_field(bytes, 48, out_err_offset)) != PRISM_OK) return rc;
      return PRISM_OK;
    }

    case PRISM_EVENT_TAG_DRAG_ENTER:
    case PRISM_EVENT_TAG_DRAG_OVER:
    case PRISM_EVENT_TAG_DRAG_DROP: {
      if ((pointer_id & ~PRISM_DROP_EFFECT_VALID_MASK) != 0) {
        set_err_off(out_err_offset, 16);
        return PRISM_ERR_INVALID_FLAGS;
      }
      if ((button & ~PRISM_DRAG_DATA_VALID_MASK) != 0) {
        set_err_off(out_err_offset, 20);
        return PRISM_ERR_INVALID_FLAGS;
      }
      if ((rc = check_zero_i32_field(bytes, 24, out_err_offset)) != PRISM_OK) return rc;
      if ((modifiers & ~PRISM_MODIFIERS_VALID_MASK) != 0) {
        set_err_off(out_err_offset, 28);
        return PRISM_ERR_INVALID_FLAGS;
      }
      double x = read_f64_le(bytes + 32);
      double y = read_f64_le(bytes + 40);
      if (!isfinite(x)) { set_err_off(out_err_offset, 32); return PRISM_ERR_NON_FINITE_FLOAT; }
      if (!isfinite(y)) { set_err_off(out_err_offset, 40); return PRISM_ERR_NON_FINITE_FLOAT; }
      if ((rc = check_zero_u64_field(bytes, 48, out_err_offset)) != PRISM_OK) return rc;
      int32_t text_u16 = read_i32_le(bytes + 56);
      if (text_u16 < 0) { set_err_off(out_err_offset, 56); return PRISM_ERR_NEGATIVE_COUNT; }
      if (text_u16 > PRISM_HOST_EVENT_MAX_UTF16_LEN) { set_err_off(out_err_offset, 56); return PRISM_ERR_INVALID_VALUE; }
      if ((button & PRISM_DRAG_DATA_TEXT) == 0 && text_u16 != 0) {
        set_err_off(out_err_offset, 56);
        return PRISM_ERR_INVALID_VALUE;
      }
      int32_t path_count = read_i32_le(bytes + 60);
      if (path_count < 0) { set_err_off(out_err_offset, 60); return PRISM_ERR_NEGATIVE_COUNT; }
      if (path_count > PRISM_HOST_EVENT_MAX_DRAG_PATHS) { set_err_off(out_err_offset, 60); return PRISM_ERR_INVALID_VALUE; }
      if ((button & PRISM_DRAG_DATA_FILES) == 0 && path_count != 0) {
        set_err_off(out_err_offset, 60);
        return PRISM_ERR_INVALID_VALUE;
      }
      int64_t text_aligned64 = (((int64_t)text_u16 + 1) / 2) * 4;
      int64_t after_text64 = (int64_t)PRISM_HOST_EVENT_DRAG_MIN_BYTES + text_aligned64;
      if (after_text64 + (int64_t)path_count * 4 > (int64_t)declared_len) {
        set_err_off(out_err_offset, declared_len);
        return PRISM_ERR_TRUNCATED_PAYLOAD;
      }
      int32_t text_raw_end = PRISM_HOST_EVENT_DRAG_MIN_BYTES + text_u16 * 2;
      int32_t pos = (int32_t)after_text64;
      for (int32_t p = text_raw_end; p < pos; p++) {
        if (bytes[p] != 0) {
          set_err_off(out_err_offset, p);
          return PRISM_ERR_NON_ZERO_PADDING;
        }
      }
      int32_t paths_start = pos;
      for (int32_t i = 0; i < path_count; i++) {
        if ((int64_t)pos + 4 > (int64_t)declared_len) {
          set_err_off(out_err_offset, declared_len);
          return PRISM_ERR_TRUNCATED_PAYLOAD;
        }
        int32_t pl = read_i32_le(bytes + pos);
        if (pl < 0) { set_err_off(out_err_offset, pos); return PRISM_ERR_NEGATIVE_COUNT; }
        if (pl > PRISM_HOST_EVENT_MAX_UTF16_LEN) { set_err_off(out_err_offset, pos); return PRISM_ERR_INVALID_VALUE; }
        int64_t p_aligned64 = (((int64_t)pl + 1) / 2) * 4;
        int64_t next_pos64 = (int64_t)pos + 4 + p_aligned64;
        if (next_pos64 > (int64_t)declared_len) {
          set_err_off(out_err_offset, declared_len);
          return PRISM_ERR_TRUNCATED_PAYLOAD;
        }
        int32_t raw_end = pos + 4 + pl * 2;
        int32_t next_pos = (int32_t)next_pos64;
        for (int32_t p = raw_end; p < next_pos; p++) {
          if (bytes[p] != 0) {
            set_err_off(out_err_offset, p);
            return PRISM_ERR_NON_ZERO_PADDING;
          }
        }
        pos = next_pos;
      }
      int64_t expected_len64 = (((int64_t)pos + 7) / 8) * 8;
      int32_t expected_len = (int32_t)expected_len64;
      if (declared_len != expected_len) {
        set_err_off(out_err_offset, 12);
        return PRISM_ERR_LENGTH_MISMATCH;
      }
      for (int32_t p = pos; p < expected_len; p++) {
        if (bytes[p] != 0) {
          set_err_off(out_err_offset, p);
          return PRISM_ERR_NON_ZERO_PADDING;
        }
      }
      out_ev->pointer_id = pointer_id;
      out_ev->button = button;
      out_ev->modifiers = modifiers;
      out_ev->f0 = x;
      out_ev->f1 = y;
      out_ev->text_utf16_len = text_u16;
      out_ev->text_utf16_le_bytes = (text_u16 > 0) ? (bytes + PRISM_HOST_EVENT_DRAG_MIN_BYTES) : NULL;
      out_ev->path_count = path_count;
      out_ev->paths_wire_bytes = (path_count > 0) ? (bytes + paths_start) : NULL;
      out_ev->paths_wire_len = pos - paths_start;
      return PRISM_OK;
    }

    case PRISM_EVENT_TAG_EXTERNAL_FOCUS_CHANGED: {
      if (pointer_id < 0) { set_err_off(out_err_offset, 16); return PRISM_ERR_INVALID_VALUE; }
      if (button != 0 && button != 1) { set_err_off(out_err_offset, 20); return PRISM_ERR_INVALID_VALUE; }
      if ((rc = check_zero_i32_field(bytes, 24, out_err_offset)) != PRISM_OK) return rc;
      if ((rc = check_zero_i32_field(bytes, 28, out_err_offset)) != PRISM_OK) return rc;
      if ((rc = check_zero_u64_field(bytes, 32, out_err_offset)) != PRISM_OK) return rc;
      if ((rc = check_zero_u64_field(bytes, 40, out_err_offset)) != PRISM_OK) return rc;
      if ((rc = check_zero_u64_field(bytes, 48, out_err_offset)) != PRISM_OK) return rc;
      out_ev->pointer_id = pointer_id;
      out_ev->button = button;
      return PRISM_OK;
    }

    case PRISM_EVENT_TAG_CHILD_POPUP_DISMISS_REQUESTED: {
      if (pointer_id < 1) { set_err_off(out_err_offset, 16); return PRISM_ERR_INVALID_VALUE; }
      if ((rc = check_zero_i32_field(bytes, 20, out_err_offset)) != PRISM_OK) return rc;
      if ((rc = check_zero_i32_field(bytes, 24, out_err_offset)) != PRISM_OK) return rc;
      if ((rc = check_zero_i32_field(bytes, 28, out_err_offset)) != PRISM_OK) return rc;
      if ((rc = check_zero_u64_field(bytes, 32, out_err_offset)) != PRISM_OK) return rc;
      if ((rc = check_zero_u64_field(bytes, 40, out_err_offset)) != PRISM_OK) return rc;
      if ((rc = check_zero_u64_field(bytes, 48, out_err_offset)) != PRISM_OK) return rc;
      out_ev->pointer_id = pointer_id;
      return PRISM_OK;
    }

    case PRISM_EVENT_TAG_SYSTEM_APPEARANCE_CHANGED: {
      if (pointer_id != 0 && pointer_id != 1) {
        set_err_off(out_err_offset, 16);
        return PRISM_ERR_INVALID_VALUE;
      }
      if ((rc = check_zero_i32_field(bytes, 20, out_err_offset)) != PRISM_OK) return rc;
      if ((rc = check_zero_i32_field(bytes, 24, out_err_offset)) != PRISM_OK) return rc;
      if ((rc = check_zero_i32_field(bytes, 28, out_err_offset)) != PRISM_OK) return rc;
      if ((rc = check_zero_u64_field(bytes, 32, out_err_offset)) != PRISM_OK) return rc;
      if ((rc = check_zero_u64_field(bytes, 40, out_err_offset)) != PRISM_OK) return rc;
      if ((rc = check_zero_u64_field(bytes, 48, out_err_offset)) != PRISM_OK) return rc;
      out_ev->pointer_id = pointer_id;
      return PRISM_OK;
    }

    default:
      set_err_off(out_err_offset, 8);
      return PRISM_ERR_INVALID_ENUM_TAG;
  }
}

/* ---- Embedded @locus DisplayFrame validator & reader ---- */

typedef struct locus_reader {
  const uint8_t *bytes;
  int32_t pos;
  int32_t limit;
} locus_reader_t;

static int32_t lr_ensure(const locus_reader_t *r, int32_t need, int32_t *err_off) {
  if (need < 0 || (int64_t)r->pos + (int64_t)need > (int64_t)r->limit) {
    set_err_off(err_off, r->pos);
    return PRISM_ERR_TRUNCATED_PAYLOAD;
  }
  return PRISM_OK;
}

static int32_t lr_read_i32(locus_reader_t *r, int32_t *out, int32_t *err_off) {
  int32_t rc = lr_ensure(r, 4, err_off);
  if (rc != PRISM_OK) return rc;
  *out = read_i32_le(r->bytes + r->pos);
  r->pos += 4;
  return PRISM_OK;
}

static int32_t lr_read_zero_pad(locus_reader_t *r, int32_t *err_off) {
  int32_t off = r->pos;
  int32_t v = 0;
  int32_t rc = lr_read_i32(r, &v, err_off);
  if (rc != PRISM_OK) return rc;
  if (v != 0) {
    set_err_off(err_off, off);
    return PRISM_ERR_NON_ZERO_PADDING;
  }
  return PRISM_OK;
}

static int32_t lr_read_bool_i32(locus_reader_t *r, int32_t *out, int32_t *err_off) {
  int32_t off = r->pos;
  int32_t v = 0;
  int32_t rc = lr_read_i32(r, &v, err_off);
  if (rc != PRISM_OK) return rc;
  if (v != 0 && v != 1) {
    set_err_off(err_off, off);
    return PRISM_ERR_INVALID_ENUM_TAG;
  }
  *out = v;
  return PRISM_OK;
}

static int32_t lr_read_f64(locus_reader_t *r, double *out, int32_t *err_off) {
  int32_t off = r->pos;
  int32_t rc = lr_ensure(r, 8, err_off);
  if (rc != PRISM_OK) return rc;
  double v = read_f64_le(r->bytes + off);
  r->pos = off + 8;
  if (!isfinite(v)) {
    set_err_off(err_off, off);
    return PRISM_ERR_NON_FINITE_FLOAT;
  }
  *out = v;
  return PRISM_OK;
}

static int32_t lr_read_vec2(locus_reader_t *r, prism_vec2_t *out, int32_t *err_off) {
  int32_t rc = lr_read_f64(r, &out->x, err_off);
  if (rc != PRISM_OK) return rc;
  return lr_read_f64(r, &out->y, err_off);
}

static int32_t lr_read_rect(
    locus_reader_t *r,
    int require_non_empty,
    prism_rect_t *out,
    int32_t *err_off) {
  int32_t off = r->pos;
  int32_t rc;
  if ((rc = lr_read_f64(r, &out->x, err_off)) != PRISM_OK) return rc;
  if ((rc = lr_read_f64(r, &out->y, err_off)) != PRISM_OK) return rc;
  if ((rc = lr_read_f64(r, &out->width, err_off)) != PRISM_OK) return rc;
  if ((rc = lr_read_f64(r, &out->height, err_off)) != PRISM_OK) return rc;
  if (out->width < 0.0 || out->height < 0.0 ||
      !isfinite(out->x + out->width) || !isfinite(out->y + out->height)) {
    set_err_off(err_off, off);
    return PRISM_ERR_INVALID_VALUE;
  }
  if (require_non_empty) {
    if (out->width <= 0.0 || out->height <= 0.0) {
      set_err_off(err_off, off);
      return PRISM_ERR_INVALID_VALUE;
    }
  } else if (out->width == 0.0 || out->height == 0.0) {
    if (out->x != 0.0 || out->y != 0.0 || out->width != 0.0 || out->height != 0.0) {
      set_err_off(err_off, off);
      return PRISM_ERR_INVALID_VALUE;
    }
  }
  return PRISM_OK;
}

static int32_t lr_read_corner_vec2(locus_reader_t *r, prism_vec2_t *out, int32_t *err_off) {
  int32_t off = r->pos;
  int32_t rc = lr_read_vec2(r, out, err_off);
  if (rc != PRISM_OK) return rc;
  if (out->x < 0.0 || out->y < 0.0 || ((out->x == 0.0) != (out->y == 0.0))) {
    set_err_off(err_off, off);
    return PRISM_ERR_INVALID_VALUE;
  }
  return PRISM_OK;
}

static int32_t lr_read_corner_radii(
    locus_reader_t *r,
    prism_corner_radii_t *out,
    int32_t *err_off) {
  int32_t rc;
  if ((rc = lr_read_corner_vec2(r, &out->top_left, err_off)) != PRISM_OK) return rc;
  if ((rc = lr_read_corner_vec2(r, &out->top_right, err_off)) != PRISM_OK) return rc;
  if ((rc = lr_read_corner_vec2(r, &out->bottom_right, err_off)) != PRISM_OK) return rc;
  return lr_read_corner_vec2(r, &out->bottom_left, err_off);
}

static int32_t lr_read_rounded_rect(
    locus_reader_t *r,
    prism_rounded_rect_t *out,
    int32_t *err_off) {
  int32_t off = r->pos;
  int32_t rc;
  if ((rc = lr_read_rect(r, 0, &out->rect, err_off)) != PRISM_OK) return rc;
  if ((rc = lr_read_corner_radii(r, &out->radii, err_off)) != PRISM_OK) return rc;
  int rect_empty = (out->rect.width == 0.0 || out->rect.height == 0.0);
  int radii_zero =
      out->radii.top_left.x == 0.0 && out->radii.top_left.y == 0.0 &&
      out->radii.top_right.x == 0.0 && out->radii.top_right.y == 0.0 &&
      out->radii.bottom_right.x == 0.0 && out->radii.bottom_right.y == 0.0 &&
      out->radii.bottom_left.x == 0.0 && out->radii.bottom_left.y == 0.0;
  if (rect_empty && !radii_zero) {
    set_err_off(err_off, off);
    return PRISM_ERR_INVALID_VALUE;
  }
  return PRISM_OK;
}

static int32_t lr_read_transform(
    locus_reader_t *r,
    prism_transform2d_t *out,
    int32_t *err_off) {
  int32_t rc;
  if ((rc = lr_read_f64(r, &out->a, err_off)) != PRISM_OK) return rc;
  if ((rc = lr_read_f64(r, &out->b, err_off)) != PRISM_OK) return rc;
  if ((rc = lr_read_f64(r, &out->c, err_off)) != PRISM_OK) return rc;
  if ((rc = lr_read_f64(r, &out->d, err_off)) != PRISM_OK) return rc;
  if ((rc = lr_read_f64(r, &out->e, err_off)) != PRISM_OK) return rc;
  return lr_read_f64(r, &out->f, err_off);
}

static int32_t lr_read_color(locus_reader_t *r, prism_color_t *out, int32_t *err_off) {
  int32_t off = r->pos;
  int32_t rc;
  if ((rc = lr_read_f64(r, &out->r, err_off)) != PRISM_OK) return rc;
  if ((rc = lr_read_f64(r, &out->g, err_off)) != PRISM_OK) return rc;
  if ((rc = lr_read_f64(r, &out->b, err_off)) != PRISM_OK) return rc;
  if ((rc = lr_read_f64(r, &out->a, err_off)) != PRISM_OK) return rc;
  if (out->r < 0.0 || out->r > 1.0 ||
      out->g < 0.0 || out->g > 1.0 ||
      out->b < 0.0 || out->b > 1.0 ||
      out->a < 0.0 || out->a > 1.0) {
    set_err_off(err_off, off);
    return PRISM_ERR_INVALID_VALUE;
  }
  return PRISM_OK;
}

static int32_t lr_read_gradient_stops(locus_reader_t *r, int32_t count, int32_t *err_off) {
  if (count < 0) {
    set_err_off(err_off, r->pos);
    return PRISM_ERR_NEGATIVE_COUNT;
  }
  int64_t remaining = (int64_t)(r->limit - r->pos);
  if ((int64_t)count * 40LL > remaining) {
    set_err_off(err_off, r->pos);
    return PRISM_ERR_TRUNCATED_PAYLOAD;
  }
  for (int32_t i = 0; i < count; i++) {
    int32_t off = r->pos;
    double stop_offset = 0.0;
    prism_color_t col;
    int32_t rc = lr_read_f64(r, &stop_offset, err_off);
    if (rc != PRISM_OK) return rc;
    if (stop_offset < 0.0 || stop_offset > 1.0) {
      set_err_off(err_off, off);
      return PRISM_ERR_INVALID_VALUE;
    }
    if ((rc = lr_read_color(r, &col, err_off)) != PRISM_OK) return rc;
  }
  return PRISM_OK;
}

static int32_t lr_read_paint(
    locus_reader_t *r,
    prism_locus_op_t *op,
    int32_t *err_off) {
  int32_t tag_off = r->pos;
  int32_t kind = 0;
  int32_t rc = lr_read_i32(r, &kind, err_off);
  if (rc != PRISM_OK) return rc;
  int32_t aux_off = r->pos;
  int32_t aux = 0;
  if ((rc = lr_read_i32(r, &aux, err_off)) != PRISM_OK) return rc;

  memset(&op->color, 0, sizeof(op->color));
  memset(&op->gradient_start, 0, sizeof(op->gradient_start));
  memset(&op->gradient_end, 0, sizeof(op->gradient_end));
  memset(&op->gradient_center, 0, sizeof(op->gradient_center));
  op->gradient_radius = 0.0;
  op->gradient_stop_count = 0;
  op->gradient_stops_le_bytes = NULL;
  op->paint_kind = kind;

  switch (kind) {
    case PRISM_PAINT_NONE:
      if (aux != 0) {
        set_err_off(err_off, aux_off);
        return PRISM_ERR_NON_ZERO_PADDING;
      }
      return PRISM_OK;
    case PRISM_PAINT_SOLID:
      if (aux != 0) {
        set_err_off(err_off, aux_off);
        return PRISM_ERR_NON_ZERO_PADDING;
      }
      return lr_read_color(r, &op->color, err_off);
    case PRISM_PAINT_LINEAR_GRADIENT: {
      if (aux < 0) {
        set_err_off(err_off, aux_off);
        return PRISM_ERR_NEGATIVE_COUNT;
      }
      if ((rc = lr_read_vec2(r, &op->gradient_start, err_off)) != PRISM_OK) return rc;
      if ((rc = lr_read_vec2(r, &op->gradient_end, err_off)) != PRISM_OK) return rc;
      const uint8_t *stops_ptr = (aux > 0) ? (r->bytes + r->pos) : NULL;
      if ((rc = lr_read_gradient_stops(r, aux, err_off)) != PRISM_OK) return rc;
      op->gradient_stop_count = aux;
      op->gradient_stops_le_bytes = stops_ptr;
      return PRISM_OK;
    }
    case PRISM_PAINT_RADIAL_GRADIENT: {
      if (aux < 0) {
        set_err_off(err_off, aux_off);
        return PRISM_ERR_NEGATIVE_COUNT;
      }
      if ((rc = lr_read_vec2(r, &op->gradient_center, err_off)) != PRISM_OK) return rc;
      int32_t rad_off = r->pos;
      if ((rc = lr_read_f64(r, &op->gradient_radius, err_off)) != PRISM_OK) return rc;
      if (op->gradient_radius < 0.0) {
        set_err_off(err_off, rad_off);
        return PRISM_ERR_INVALID_VALUE;
      }
      const uint8_t *stops_ptr = (aux > 0) ? (r->bytes + r->pos) : NULL;
      if ((rc = lr_read_gradient_stops(r, aux, err_off)) != PRISM_OK) return rc;
      op->gradient_stop_count = aux;
      op->gradient_stops_le_bytes = stops_ptr;
      return PRISM_OK;
    }
    default:
      set_err_off(err_off, tag_off);
      return PRISM_ERR_INVALID_ENUM_TAG;
  }
}

static int32_t lr_read_stroke(
    locus_reader_t *r,
    prism_locus_op_t *op,
    int32_t *err_off) {
  int32_t w_off = r->pos;
  int32_t rc;
  if ((rc = lr_read_f64(r, &op->stroke_width, err_off)) != PRISM_OK) return rc;
  if (op->stroke_width < 0.0) {
    set_err_off(err_off, w_off);
    return PRISM_ERR_INVALID_VALUE;
  }
  int32_t m_off = r->pos;
  if ((rc = lr_read_f64(r, &op->stroke_miter_limit, err_off)) != PRISM_OK) return rc;
  if (op->stroke_miter_limit < 1.0) {
    set_err_off(err_off, m_off);
    return PRISM_ERR_INVALID_VALUE;
  }
  int32_t cap_off = r->pos;
  if ((rc = lr_read_i32(r, &op->stroke_cap, err_off)) != PRISM_OK) return rc;
  if (op->stroke_cap < PRISM_STROKE_CAP_BUTT || op->stroke_cap > PRISM_STROKE_CAP_SQUARE) {
    set_err_off(err_off, cap_off);
    return PRISM_ERR_INVALID_ENUM_TAG;
  }
  int32_t join_off = r->pos;
  if ((rc = lr_read_i32(r, &op->stroke_join, err_off)) != PRISM_OK) return rc;
  if (op->stroke_join < PRISM_STROKE_JOIN_MITER || op->stroke_join > PRISM_STROKE_JOIN_BEVEL) {
    set_err_off(err_off, join_off);
    return PRISM_ERR_INVALID_ENUM_TAG;
  }
  int32_t align_off = r->pos;
  if ((rc = lr_read_i32(r, &op->stroke_alignment, err_off)) != PRISM_OK) return rc;
  if (op->stroke_alignment < PRISM_STROKE_ALIGN_CENTER ||
      op->stroke_alignment > PRISM_STROKE_ALIGN_OUTSIDE) {
    set_err_off(err_off, align_off);
    return PRISM_ERR_INVALID_ENUM_TAG;
  }
  if ((rc = lr_read_zero_pad(r, err_off)) != PRISM_OK) return rc;
  return lr_read_paint(r, op, err_off);
}

static int32_t lr_read_vector_path(
    locus_reader_t *r,
    prism_locus_op_t *op,
    int32_t *err_off) {
  int32_t rule_off = r->pos;
  int32_t fill_rule = 0;
  int32_t rc;
  if ((rc = lr_read_i32(r, &fill_rule, err_off)) != PRISM_OK) return rc;
  if (fill_rule < PRISM_FILL_RULE_NON_ZERO || fill_rule > PRISM_FILL_RULE_EVEN_ODD) {
    set_err_off(err_off, rule_off);
    return PRISM_ERR_INVALID_ENUM_TAG;
  }
  int32_t cnt_off = r->pos;
  int32_t cmd_count = 0;
  if ((rc = lr_read_i32(r, &cmd_count, err_off)) != PRISM_OK) return rc;
  if (cmd_count < 0) {
    set_err_off(err_off, cnt_off);
    return PRISM_ERR_NEGATIVE_COUNT;
  }
  int64_t remaining = (int64_t)(r->limit - r->pos);
  if ((int64_t)cmd_count * 8LL > remaining) {
    set_err_off(err_off, r->pos);
    return PRISM_ERR_TRUNCATED_PAYLOAD;
  }
  int32_t cmds_start = r->pos;
  for (int32_t i = 0; i < cmd_count; i++) {
    int32_t tag_off = r->pos;
    int32_t cmd_tag = 0;
    if ((rc = lr_read_i32(r, &cmd_tag, err_off)) != PRISM_OK) return rc;
    if ((rc = lr_read_zero_pad(r, err_off)) != PRISM_OK) return rc;
    prism_vec2_t p;
    switch (cmd_tag) {
      case PRISM_PATH_CMD_MOVE_TO:
      case PRISM_PATH_CMD_LINE_TO:
        if ((rc = lr_read_vec2(r, &p, err_off)) != PRISM_OK) return rc;
        break;
      case PRISM_PATH_CMD_QUAD_TO:
        if ((rc = lr_read_vec2(r, &p, err_off)) != PRISM_OK) return rc;
        if ((rc = lr_read_vec2(r, &p, err_off)) != PRISM_OK) return rc;
        break;
      case PRISM_PATH_CMD_CUBIC_TO:
        if ((rc = lr_read_vec2(r, &p, err_off)) != PRISM_OK) return rc;
        if ((rc = lr_read_vec2(r, &p, err_off)) != PRISM_OK) return rc;
        if ((rc = lr_read_vec2(r, &p, err_off)) != PRISM_OK) return rc;
        break;
      case PRISM_PATH_CMD_CLOSE:
        break;
      default:
        set_err_off(err_off, tag_off);
        return PRISM_ERR_INVALID_ENUM_TAG;
    }
  }
  op->path_fill_rule = fill_rule;
  op->path_command_count = cmd_count;
  op->path_commands_wire_bytes = r->pos - cmds_start;
  op->path_commands_le_bytes = (cmd_count > 0) ? (r->bytes + cmds_start) : NULL;
  return PRISM_OK;
}

static int32_t lr_check_fixed_len(
    int32_t rec_start,
    int32_t expected,
    int32_t actual,
    int32_t *err_off) {
  if (actual != expected) {
    set_err_off(err_off, rec_start);
    return PRISM_ERR_RECORD_LENGTH_MISMATCH;
  }
  return PRISM_OK;
}

static int32_t decode_single_op(
    locus_reader_t *r,
    int32_t total_len,
    prism_locus_op_t *out_op,
    int32_t *err_off) {
  int32_t rec_start = r->pos;
  if ((rec_start % PRISM_WIRE_ALIGNMENT) != 0) {
    set_err_off(err_off, rec_start);
    return PRISM_ERR_UNALIGNED_RECORD;
  }
  if ((int64_t)rec_start + 8LL > (int64_t)total_len) {
    set_err_off(err_off, rec_start);
    return PRISM_ERR_TRUNCATED_PAYLOAD;
  }
  int32_t opcode = read_i32_le(r->bytes + rec_start);
  int32_t record_bytes = read_i32_le(r->bytes + rec_start + 4);
  if (opcode < PRISM_LOCUS_OP_PUSH_TRANSFORM || opcode > PRISM_LOCUS_OP_DRAW_IMAGE) {
    set_err_off(err_off, rec_start);
    return PRISM_ERR_UNKNOWN_OPCODE;
  }
  if (record_bytes < 8 || (record_bytes % PRISM_WIRE_ALIGNMENT) != 0) {
    set_err_off(err_off, rec_start);
    return PRISM_ERR_UNALIGNED_RECORD;
  }
  if ((int64_t)rec_start + (int64_t)record_bytes > (int64_t)total_len) {
    set_err_off(err_off, rec_start);
    return PRISM_ERR_TRUNCATED_PAYLOAD;
  }

  memset(out_op, 0, sizeof(*out_op));
  out_op->opcode = opcode;
  out_op->byte_offset = rec_start;
  out_op->record_bytes = record_bytes;

  r->pos = rec_start + 8;
  r->limit = rec_start + record_bytes;

  int32_t rc = PRISM_OK;
  switch (opcode) {
    case PRISM_LOCUS_OP_PUSH_TRANSFORM:
      if ((rc = lr_check_fixed_len(rec_start, 56, record_bytes, err_off)) != PRISM_OK) return rc;
      if ((rc = lr_read_transform(r, &out_op->transform, err_off)) != PRISM_OK) return rc;
      break;
    case PRISM_LOCUS_OP_POP_TRANSFORM:
    case PRISM_LOCUS_OP_POP_CLIP:
    case PRISM_LOCUS_OP_POP_OPACITY_LAYER:
      if ((rc = lr_check_fixed_len(rec_start, 8, record_bytes, err_off)) != PRISM_OK) return rc;
      break;
    case PRISM_LOCUS_OP_PUSH_CLIP_RECT:
      if ((rc = lr_check_fixed_len(rec_start, 40, record_bytes, err_off)) != PRISM_OK) return rc;
      if ((rc = lr_read_rect(r, 0, &out_op->rect, err_off)) != PRISM_OK) return rc;
      break;
    case PRISM_LOCUS_OP_PUSH_CLIP_ROUNDED_RECT:
      if ((rc = lr_check_fixed_len(rec_start, 104, record_bytes, err_off)) != PRISM_OK) return rc;
      if ((rc = lr_read_rounded_rect(r, &out_op->rounded_rect, err_off)) != PRISM_OK) return rc;
      break;
    case PRISM_LOCUS_OP_PUSH_CLIP_PATH:
      if ((rc = lr_read_vector_path(r, out_op, err_off)) != PRISM_OK) return rc;
      break;
    case PRISM_LOCUS_OP_PUSH_OPACITY_LAYER: {
      if ((rc = lr_check_fixed_len(rec_start, 56, record_bytes, err_off)) != PRISM_OK) return rc;
      int32_t op_off = r->pos;
      if ((rc = lr_read_f64(r, &out_op->opacity, err_off)) != PRISM_OK) return rc;
      if (out_op->opacity < 0.0 || out_op->opacity > 1.0) {
        set_err_off(err_off, op_off);
        return PRISM_ERR_INVALID_VALUE;
      }
      if ((rc = lr_read_rect(r, 0, &out_op->rect, err_off)) != PRISM_OK) return rc;
      int32_t bm_off = r->pos;
      if ((rc = lr_read_i32(r, &out_op->blend_mode, err_off)) != PRISM_OK) return rc;
      if (out_op->blend_mode < PRISM_BLEND_MODE_NORMAL ||
          out_op->blend_mode > PRISM_BLEND_MODE_CLEAR) {
        set_err_off(err_off, bm_off);
        return PRISM_ERR_INVALID_ENUM_TAG;
      }
      if ((rc = lr_read_zero_pad(r, err_off)) != PRISM_OK) return rc;
      break;
    }
    case PRISM_LOCUS_OP_DRAW_RECT_FILL:
      if ((rc = lr_read_rect(r, 0, &out_op->rect, err_off)) != PRISM_OK) return rc;
      if ((rc = lr_read_paint(r, out_op, err_off)) != PRISM_OK) return rc;
      break;
    case PRISM_LOCUS_OP_DRAW_RECT_STROKE:
      if ((rc = lr_read_rect(r, 0, &out_op->rect, err_off)) != PRISM_OK) return rc;
      if ((rc = lr_read_stroke(r, out_op, err_off)) != PRISM_OK) return rc;
      break;
    case PRISM_LOCUS_OP_DRAW_ROUNDED_RECT_FILL:
      if ((rc = lr_read_rounded_rect(r, &out_op->rounded_rect, err_off)) != PRISM_OK) return rc;
      if ((rc = lr_read_paint(r, out_op, err_off)) != PRISM_OK) return rc;
      break;
    case PRISM_LOCUS_OP_DRAW_ROUNDED_RECT_STROKE:
      if ((rc = lr_read_rounded_rect(r, &out_op->rounded_rect, err_off)) != PRISM_OK) return rc;
      if ((rc = lr_read_stroke(r, out_op, err_off)) != PRISM_OK) return rc;
      break;
    case PRISM_LOCUS_OP_DRAW_BOX_SHADOW: {
      if ((rc = lr_check_fixed_len(rec_start, 176, record_bytes, err_off)) != PRISM_OK) return rc;
      if ((rc = lr_read_rounded_rect(r, &out_op->rounded_rect, err_off)) != PRISM_OK) return rc;
      if ((rc = lr_read_vec2(r, &out_op->shadow_offset, err_off)) != PRISM_OK) return rc;
      int32_t blur_off = r->pos;
      if ((rc = lr_read_f64(r, &out_op->shadow_blur_radius, err_off)) != PRISM_OK) return rc;
      if (out_op->shadow_blur_radius < 0.0) {
        set_err_off(err_off, blur_off);
        return PRISM_ERR_INVALID_VALUE;
      }
      if ((rc = lr_read_f64(r, &out_op->shadow_spread_radius, err_off)) != PRISM_OK) return rc;
      if ((rc = lr_read_color(r, &out_op->color, err_off)) != PRISM_OK) return rc;
      if ((rc = lr_read_bool_i32(r, &out_op->shadow_inset, err_off)) != PRISM_OK) return rc;
      if ((rc = lr_read_zero_pad(r, err_off)) != PRISM_OK) return rc;
      break;
    }
    case PRISM_LOCUS_OP_DRAW_PATH_FILL:
      if ((rc = lr_read_vector_path(r, out_op, err_off)) != PRISM_OK) return rc;
      if ((rc = lr_read_paint(r, out_op, err_off)) != PRISM_OK) return rc;
      break;
    case PRISM_LOCUS_OP_DRAW_PATH_STROKE:
      if ((rc = lr_read_vector_path(r, out_op, err_off)) != PRISM_OK) return rc;
      if ((rc = lr_read_stroke(r, out_op, err_off)) != PRISM_OK) return rc;
      break;
    case PRISM_LOCUS_OP_DRAW_TEXT_RUN: {
      if ((rc = lr_check_fixed_len(rec_start, 136, record_bytes, err_off)) != PRISM_OK) return rc;
      int32_t raw_off = r->pos;
      if ((rc = lr_read_i32(r, &out_op->shaped_text_id, err_off)) != PRISM_OK) return rc;
      if (out_op->shaped_text_id < 0) {
        set_err_off(err_off, raw_off);
        return PRISM_ERR_INVALID_VALUE;
      }
      if ((rc = lr_read_bool_i32(r, &out_op->has_baseline, err_off)) != PRISM_OK) return rc;
      if ((rc = lr_read_f64(r, &out_op->baseline, err_off)) != PRISM_OK) return rc;
      if ((rc = lr_read_rect(r, 0, &out_op->rect, err_off)) != PRISM_OK) return rc;
      if ((rc = lr_read_color(r, &out_op->color, err_off)) != PRISM_OK) return rc;
      int32_t deco_off = r->pos;
      if ((rc = lr_read_i32(r, &out_op->text_decoration, err_off)) != PRISM_OK) return rc;
      if (out_op->text_decoration < 0 || out_op->text_decoration > 3) {
        set_err_off(err_off, deco_off);
        return PRISM_ERR_INVALID_ENUM_TAG;
      }
      if ((rc = lr_read_bool_i32(r, &out_op->has_decoration_color, err_off)) != PRISM_OK) return rc;
      if ((rc = lr_read_color(r, &out_op->decoration_color, err_off)) != PRISM_OK) return rc;
      int32_t thick_off = r->pos;
      if ((rc = lr_read_f64(r, &out_op->decoration_thickness, err_off)) != PRISM_OK) return rc;
      if (out_op->decoration_thickness < 0.0) {
        set_err_off(err_off, thick_off);
        return PRISM_ERR_INVALID_VALUE;
      }
      break;
    }
    case PRISM_LOCUS_OP_DRAW_IMAGE: {
      if ((rc = lr_check_fixed_len(rec_start, 152, record_bytes, err_off)) != PRISM_OK) return rc;
      int32_t raw_off = r->pos;
      if ((rc = lr_read_i32(r, &out_op->image_id, err_off)) != PRISM_OK) return rc;
      if (out_op->image_id < 0) {
        set_err_off(err_off, raw_off);
        return PRISM_ERR_INVALID_VALUE;
      }
      int32_t fit_off = r->pos;
      if ((rc = lr_read_i32(r, &out_op->image_fit, err_off)) != PRISM_OK) return rc;
      if (out_op->image_fit < 0 || out_op->image_fit > 4) {
        set_err_off(err_off, fit_off);
        return PRISM_ERR_INVALID_ENUM_TAG;
      }
      if ((rc = lr_read_bool_i32(r, &out_op->has_source_rect, err_off)) != PRISM_OK) return rc;
      if ((rc = lr_read_zero_pad(r, err_off)) != PRISM_OK) return rc;
      if ((rc = lr_read_rect(r, 0, &out_op->rect, err_off)) != PRISM_OK) return rc;
      if ((rc = lr_read_rect(r, 0, &out_op->source_rect, err_off)) != PRISM_OK) return rc;
      if ((rc = lr_read_corner_radii(r, &out_op->image_radii, err_off)) != PRISM_OK) return rc;
      break;
    }
    default:
      set_err_off(err_off, rec_start);
      return PRISM_ERR_UNKNOWN_OPCODE;
  }

  if (r->pos - rec_start != record_bytes) {
    set_err_off(err_off, rec_start);
    return PRISM_ERR_RECORD_LENGTH_MISMATCH;
  }
  r->limit = total_len;
  return PRISM_OK;
}

/* LIFO state stack kinds */
#define STACK_KIND_TRANSFORM 1
#define STACK_KIND_CLIP 2
#define STACK_KIND_OPACITY 3

typedef struct state_stack {
  uint8_t inline_buf[64];
  uint8_t *data;
  size_t len;
  size_t cap;
} state_stack_t;

static void stack_init(state_stack_t *s) {
  s->data = s->inline_buf;
  s->len = 0;
  s->cap = sizeof(s->inline_buf);
}

static void stack_free(state_stack_t *s) {
  if (s->data != s->inline_buf) {
    free(s->data);
  }
  s->data = s->inline_buf;
  s->len = 0;
  s->cap = sizeof(s->inline_buf);
}

static int32_t stack_push(state_stack_t *s, uint8_t kind) {
  if (s->len == s->cap) {
    size_t new_cap = s->cap * 2;
    uint8_t *new_data = (uint8_t *)malloc(new_cap);
    if (new_data == NULL) {
      return PRISM_ERR_OUT_OF_MEMORY;
    }
    memcpy(new_data, s->data, s->len);
    if (s->data != s->inline_buf) {
      free(s->data);
    }
    s->data = new_data;
    s->cap = new_cap;
  }
  s->data[s->len++] = kind;
  return PRISM_OK;
}

static int32_t stack_pop(state_stack_t *s, uint8_t expected) {
  if (s->len == 0) {
    return PRISM_ERR_UNBALANCED_STACK;
  }
  uint8_t top = s->data[--s->len];
  if (top != expected) {
    return PRISM_ERR_UNBALANCED_STACK;
  }
  return PRISM_OK;
}

int32_t prism_validate_locus_display_frame(
    const uint8_t *bytes,
    size_t len,
    int32_t *out_damage_count,
    int32_t *out_command_count,
    int32_t *out_flags,
    int32_t *out_err_offset) {
  set_err_off(out_err_offset, 0);
  if (bytes == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (len < PRISM_LOCUS_HEADER_BYTES) {
    return PRISM_ERR_TRUNCATED_HEADER;
  }
  if (len > (size_t)INT32_MAX) {
    return PRISM_ERR_LENGTH_MISMATCH;
  }
  int32_t actual_len = (int32_t)len;
  uint32_t magic = read_u32_le(bytes + 0);
  if (magic != PRISM_LOCUS_WIRE_MAGIC) {
    set_err_off(out_err_offset, 0);
    return PRISM_ERR_INVALID_MAGIC;
  }
  int32_t version = read_i32_le(bytes + 4);
  if (version != PRISM_LOCUS_WIRE_VERSION) {
    set_err_off(out_err_offset, 4);
    return PRISM_ERR_UNSUPPORTED_VERSION;
  }
  int32_t damage_count = read_i32_le(bytes + 8);
  if (damage_count < 0) {
    set_err_off(out_err_offset, 8);
    return PRISM_ERR_NEGATIVE_COUNT;
  }
  int32_t command_count = read_i32_le(bytes + 12);
  if (command_count < 0) {
    set_err_off(out_err_offset, 12);
    return PRISM_ERR_NEGATIVE_COUNT;
  }
  int32_t byte_length = read_i32_le(bytes + 16);
  int32_t flags = read_i32_le(bytes + 20);
  if (flags != 0 && flags != PRISM_LOCUS_FLAG_PIXEL_SNAPPED) {
    set_err_off(out_err_offset, 20);
    return PRISM_ERR_INVALID_FLAGS;
  }
  if ((byte_length % PRISM_WIRE_ALIGNMENT) != 0) {
    set_err_off(out_err_offset, 16);
    return PRISM_ERR_UNALIGNED_LENGTH;
  }
  if (byte_length < PRISM_LOCUS_HEADER_BYTES || byte_length != actual_len) {
    set_err_off(out_err_offset, 16);
    return PRISM_ERR_LENGTH_MISMATCH;
  }
  if ((actual_len % PRISM_WIRE_ALIGNMENT) != 0) {
    set_err_off(out_err_offset, actual_len);
    return PRISM_ERR_UNALIGNED_LENGTH;
  }

  int64_t damage_bytes = (int64_t)damage_count * (int64_t)PRISM_LOCUS_RECT_BYTES;
  int64_t ops_start = (int64_t)PRISM_LOCUS_HEADER_BYTES + damage_bytes;
  if (ops_start > (int64_t)byte_length) {
    set_err_off(out_err_offset, PRISM_LOCUS_HEADER_BYTES);
    return PRISM_ERR_TRUNCATED_PAYLOAD;
  }
  if (ops_start + (int64_t)command_count * 8LL > (int64_t)byte_length) {
    set_err_off(out_err_offset, (int32_t)ops_start);
    return PRISM_ERR_TRUNCATED_PAYLOAD;
  }

  locus_reader_t r;
  r.bytes = bytes;
  r.pos = PRISM_LOCUS_HEADER_BYTES;
  r.limit = byte_length;

  for (int32_t i = 0; i < damage_count; i++) {
    prism_rect_t rect;
    int32_t rc = lr_read_rect(&r, 1, &rect, out_err_offset);
    if (rc != PRISM_OK) {
      return rc;
    }
  }

  state_stack_t stack;
  stack_init(&stack);
  int32_t rc = PRISM_OK;

  for (int32_t i = 0; i < command_count; i++) {
    prism_locus_op_t op;
    rc = decode_single_op(&r, byte_length, &op, out_err_offset);
    if (rc != PRISM_OK) {
      stack_free(&stack);
      return rc;
    }
    switch (op.opcode) {
      case PRISM_LOCUS_OP_PUSH_TRANSFORM:
        rc = stack_push(&stack, STACK_KIND_TRANSFORM);
        break;
      case PRISM_LOCUS_OP_POP_TRANSFORM:
        rc = stack_pop(&stack, STACK_KIND_TRANSFORM);
        break;
      case PRISM_LOCUS_OP_PUSH_CLIP_RECT:
      case PRISM_LOCUS_OP_PUSH_CLIP_ROUNDED_RECT:
      case PRISM_LOCUS_OP_PUSH_CLIP_PATH:
        rc = stack_push(&stack, STACK_KIND_CLIP);
        break;
      case PRISM_LOCUS_OP_POP_CLIP:
        rc = stack_pop(&stack, STACK_KIND_CLIP);
        break;
      case PRISM_LOCUS_OP_PUSH_OPACITY_LAYER:
        rc = stack_push(&stack, STACK_KIND_OPACITY);
        break;
      case PRISM_LOCUS_OP_POP_OPACITY_LAYER:
        rc = stack_pop(&stack, STACK_KIND_OPACITY);
        break;
      default:
        rc = PRISM_OK;
        break;
    }
    if (rc != PRISM_OK) {
      set_err_off(out_err_offset, op.byte_offset);
      stack_free(&stack);
      return rc;
    }
  }

  if (r.pos != byte_length) {
    set_err_off(out_err_offset, r.pos);
    stack_free(&stack);
    return PRISM_ERR_TRAILING_BYTES;
  }

  if (stack.len != 0) {
    set_err_off(out_err_offset, r.pos);
    stack_free(&stack);
    return PRISM_ERR_UNBALANCED_STACK;
  }
  stack_free(&stack);

  if (out_damage_count != NULL) *out_damage_count = damage_count;
  if (out_command_count != NULL) *out_command_count = command_count;
  if (out_flags != NULL) *out_flags = flags;
  return PRISM_OK;
}

/* ---- FrameCommit decoder ---- */

static int validate_frame_commit_flags(int32_t flags) {
  return flags == PRISM_FRAME_FLAG_IS_NOOP ||
         flags == PRISM_FRAME_FLAG_HAS_DAMAGE ||
         flags == (PRISM_FRAME_FLAG_HAS_DAMAGE | PRISM_FRAME_FLAG_HAS_OPS);
}

int32_t prism_decode_frame_commit(
    const uint8_t *bytes,
    size_t len,
    prism_frame_commit_view_t *out_view,
    int32_t *out_err_offset) {
  set_err_off(out_err_offset, 0);
  if (bytes == NULL || out_view == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  memset(out_view, 0, sizeof(*out_view));

  if (len < PRISM_FRAME_COMMIT_HEADER_BYTES) {
    return PRISM_ERR_TRUNCATED_HEADER;
  }
  if (len > (size_t)INT32_MAX) {
    return PRISM_ERR_LENGTH_MISMATCH;
  }
  uint32_t magic = read_u32_le(bytes + 0);
  if (magic != PRISM_FRAME_COMMIT_MAGIC) {
    set_err_off(out_err_offset, 0);
    return PRISM_ERR_INVALID_MAGIC;
  }
  int32_t version = read_i32_le(bytes + 4);
  if (version != PRISM_PROTOCOL_VERSION) {
    set_err_off(out_err_offset, 4);
    return PRISM_ERR_UNSUPPORTED_VERSION;
  }
  int32_t actual_len = (int32_t)len;
  if ((actual_len % PRISM_WIRE_ALIGNMENT) != 0) {
    set_err_off(out_err_offset, actual_len);
    return PRISM_ERR_UNALIGNED_LENGTH;
  }

  int32_t frame_seq = read_i32_le(bytes + 8);
  if (frame_seq < 0) {
    set_err_off(out_err_offset, 8);
    return PRISM_ERR_NEGATIVE_COUNT;
  }
  int32_t flags = read_i32_le(bytes + 12);
  if (!validate_frame_commit_flags(flags)) {
    set_err_off(out_err_offset, 12);
    return PRISM_ERR_INVALID_FLAGS;
  }
  int32_t cursor_kind = read_i32_le(bytes + 16);
  if (cursor_kind < PRISM_CURSOR_ARROW || cursor_kind > PRISM_CURSOR_RESIZE_NS) {
    set_err_off(out_err_offset, 16);
    return PRISM_ERR_INVALID_ENUM_TAG;
  }
  int32_t acq_count = read_i32_le(bytes + 20);
  if (acq_count < 0) {
    set_err_off(out_err_offset, 20);
    return PRISM_ERR_NEGATIVE_COUNT;
  }
  int32_t ret_count = read_i32_le(bytes + 24);
  if (ret_count < 0) {
    set_err_off(out_err_offset, 24);
    return PRISM_ERR_NEGATIVE_COUNT;
  }
  int32_t display_len = read_i32_le(bytes + 28);
  if (display_len < PRISM_LOCUS_HEADER_BYTES) {
    set_err_off(out_err_offset, 28);
    return PRISM_ERR_INVALID_VALUE;
  }
  if ((display_len % PRISM_WIRE_ALIGNMENT) != 0) {
    set_err_off(out_err_offset, 28);
    return PRISM_ERR_UNALIGNED_LENGTH;
  }
  int32_t total_bytes = read_i32_le(bytes + 32);
  int32_t reserved = read_i32_le(bytes + 36);
  if (reserved != 0) {
    set_err_off(out_err_offset, 36);
    return PRISM_ERR_NON_ZERO_PADDING;
  }

  /* Overflow-safe offset & N-01 odd-count 4-byte zero padding check */
  int64_t id_count64 = (int64_t)acq_count + (int64_t)ret_count;
  int64_t pad64 = ((id_count64 & 1LL) == 1LL) ? 4LL : 0LL;
  int64_t display_offset64 = (int64_t)PRISM_FRAME_COMMIT_HEADER_BYTES + id_count64 * 4LL + pad64;
  int64_t expected_total64 = display_offset64 + (int64_t)display_len;

  if (expected_total64 != (int64_t)total_bytes) {
    set_err_off(out_err_offset, 32);
    return PRISM_ERR_LENGTH_MISMATCH;
  }
  if (actual_len < total_bytes) {
    set_err_off(out_err_offset, actual_len);
    return PRISM_ERR_TRUNCATED_PAYLOAD;
  }
  if (actual_len > total_bytes) {
    set_err_off(out_err_offset, total_bytes);
    return PRISM_ERR_TRAILING_BYTES;
  }

  int32_t cursor_pos = PRISM_FRAME_COMMIT_HEADER_BYTES;
  for (int32_t i = 0; i < acq_count; i++) {
    int32_t raw_id = read_i32_le(bytes + cursor_pos);
    if (raw_id < PRISM_SHAPED_TEXT_ID_MIN) {
      set_err_off(out_err_offset, cursor_pos);
      return PRISM_ERR_INVALID_SHAPED_TEXT_ID;
    }
    cursor_pos += 4;
  }
  for (int32_t i = 0; i < ret_count; i++) {
    int32_t raw_id = read_i32_le(bytes + cursor_pos);
    if (raw_id < PRISM_SHAPED_TEXT_ID_MIN) {
      set_err_off(out_err_offset, cursor_pos);
      return PRISM_ERR_INVALID_SHAPED_TEXT_ID;
    }
    cursor_pos += 4;
  }
  if (pad64 == 4LL) {
    if (read_i32_le(bytes + cursor_pos) != 0) {
      set_err_off(out_err_offset, cursor_pos);
      return PRISM_ERR_NON_ZERO_PADDING;
    }
    cursor_pos += 4;
  }

  int32_t display_offset = (int32_t)display_offset64;
  int32_t damage_count = 0;
  int32_t command_count = 0;
  int32_t display_flags = 0;
  int32_t inner_off = 0;
  int32_t rc = prism_validate_locus_display_frame(
      bytes + display_offset,
      (size_t)display_len,
      &damage_count,
      &command_count,
      &display_flags,
      &inner_off);
  if (rc != PRISM_OK) {
    set_err_off(out_err_offset, display_offset + inner_off);
    return rc;
  }

  /* Cross-check envelope flags against embedded DisplayFrame */
  int32_t expected_flags = 0;
  if (damage_count == 0 && command_count == 0) {
    expected_flags |= PRISM_FRAME_FLAG_IS_NOOP;
  }
  if (damage_count > 0) {
    expected_flags |= PRISM_FRAME_FLAG_HAS_DAMAGE;
  }
  if (command_count > 0) {
    expected_flags |= PRISM_FRAME_FLAG_HAS_OPS;
  }
  if (flags != expected_flags) {
    set_err_off(out_err_offset, 12);
    return PRISM_ERR_INVALID_FLAGS;
  }

  out_view->raw_bytes = bytes;
  out_view->raw_len = len;
  out_view->frame_seq = frame_seq;
  out_view->flags = flags;
  out_view->cursor_kind = cursor_kind;
  out_view->scene_acquired_count = acq_count;
  out_view->scene_retired_count = ret_count;
  out_view->display_frame_offset = display_offset;
  out_view->display_frame_bytes = bytes + display_offset;
  out_view->display_frame_len = display_len;
  out_view->damage_count = damage_count;
  out_view->command_count = command_count;
  out_view->display_flags = display_flags;
  return PRISM_OK;
}

/* ---- View accessors & op iterator ---- */

int32_t prism_frame_commit_acquired_id(const prism_frame_commit_view_t *view, int32_t index) {
  if (view == NULL || index < 0 || index >= view->scene_acquired_count) {
    return 0;
  }
  return read_i32_le(
      view->raw_bytes + (size_t)PRISM_FRAME_COMMIT_HEADER_BYTES + (size_t)index * 4U);
}

int32_t prism_frame_commit_retired_id(const prism_frame_commit_view_t *view, int32_t index) {
  if (view == NULL || index < 0 || index >= view->scene_retired_count) {
    return 0;
  }
  size_t base =
      (size_t)PRISM_FRAME_COMMIT_HEADER_BYTES + (size_t)view->scene_acquired_count * 4U;
  return read_i32_le(view->raw_bytes + base + (size_t)index * 4U);
}

int32_t prism_locus_damage_rect(
    const prism_frame_commit_view_t *view,
    int32_t index,
    prism_rect_t *out_rect) {
  if (view == NULL || out_rect == NULL || index < 0 || index >= view->damage_count) {
    return PRISM_ERR_INVALID_ARG;
  }
  const uint8_t *p = view->display_frame_bytes + PRISM_LOCUS_HEADER_BYTES + index * PRISM_LOCUS_RECT_BYTES;
  out_rect->x = read_f64_le(p + 0);
  out_rect->y = read_f64_le(p + 8);
  out_rect->width = read_f64_le(p + 16);
  out_rect->height = read_f64_le(p + 24);
  return PRISM_OK;
}

void prism_locus_op_cursor_init(
    prism_locus_op_cursor_t *cursor,
    const prism_frame_commit_view_t *view) {
  if (cursor == NULL) {
    return;
  }
  memset(cursor, 0, sizeof(*cursor));
  if (view == NULL) {
    return;
  }
  cursor->display_bytes = view->display_frame_bytes;
  cursor->display_len = view->display_frame_len;
  cursor->command_count = view->command_count;
  cursor->index = 0;
  cursor->offset = PRISM_LOCUS_HEADER_BYTES + view->damage_count * PRISM_LOCUS_RECT_BYTES;
}

void prism_locus_op_cursor_init_raw(
    prism_locus_op_cursor_t *cursor,
    const uint8_t *display_bytes,
    int32_t display_len,
    int32_t damage_count,
    int32_t command_count) {
  if (cursor == NULL) {
    return;
  }
  memset(cursor, 0, sizeof(*cursor));
  if (display_bytes == NULL || display_len < PRISM_LOCUS_HEADER_BYTES ||
      damage_count < 0 || command_count < 0) {
    return;
  }
  int64_t start64 =
      (int64_t)PRISM_LOCUS_HEADER_BYTES +
      (int64_t)damage_count * (int64_t)PRISM_LOCUS_RECT_BYTES;
  if (start64 > (int64_t)display_len) {
    return;
  }
  cursor->display_bytes = display_bytes;
  cursor->display_len = display_len;
  cursor->command_count = command_count;
  cursor->index = 0;
  cursor->offset = (int32_t)start64;
}

int32_t prism_locus_next_op(
    prism_locus_op_cursor_t *cursor,
    prism_locus_op_t *out_op) {
  if (cursor == NULL || out_op == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (cursor->index >= cursor->command_count) {
    return 0;
  }
  locus_reader_t r;
  r.bytes = cursor->display_bytes;
  r.pos = cursor->offset;
  r.limit = cursor->display_len;
  int32_t err_off = 0;
  int32_t rc = decode_single_op(&r, cursor->display_len, out_op, &err_off);
  if (rc != PRISM_OK) {
    return rc;
  }
  cursor->offset = r.pos;
  cursor->index += 1;
  return 1;
}

int32_t prism_locus_op_gradient_stop(
    const prism_locus_op_t *op,
    int32_t index,
    double *out_offset,
    prism_color_t *out_color) {
  if (op == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (op->paint_kind != PRISM_PAINT_LINEAR_GRADIENT &&
      op->paint_kind != PRISM_PAINT_RADIAL_GRADIENT) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (index < 0 || index >= op->gradient_stop_count ||
      op->gradient_stops_le_bytes == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  const uint8_t *p =
      op->gradient_stops_le_bytes +
      (size_t)index * (size_t)PRISM_LOCUS_GRADIENT_STOP_BYTES;
  if (out_offset != NULL) {
    *out_offset = read_f64_le(p + 0);
  }
  if (out_color != NULL) {
    out_color->r = read_f64_le(p + 8);
    out_color->g = read_f64_le(p + 16);
    out_color->b = read_f64_le(p + 24);
    out_color->a = read_f64_le(p + 32);
  }
  return PRISM_OK;
}

void prism_locus_path_cursor_init(
    prism_locus_path_cursor_t *cursor,
    const prism_locus_op_t *op) {
  if (cursor == NULL) {
    return;
  }
  memset(cursor, 0, sizeof(*cursor));
  if (op == NULL) {
    return;
  }
  if (op->opcode != PRISM_LOCUS_OP_PUSH_CLIP_PATH &&
      op->opcode != PRISM_LOCUS_OP_DRAW_PATH_FILL &&
      op->opcode != PRISM_LOCUS_OP_DRAW_PATH_STROKE) {
    return;
  }
  cursor->commands_le_bytes = op->path_commands_le_bytes;
  cursor->wire_bytes = op->path_commands_wire_bytes;
  cursor->command_count = op->path_command_count;
  cursor->index = 0;
  cursor->offset = 0;
}

int32_t prism_locus_path_next_cmd(
    prism_locus_path_cursor_t *cursor,
    prism_locus_path_cmd_t *out_cmd) {
  if (cursor == NULL || out_cmd == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (cursor->index >= cursor->command_count) {
    return 0;
  }
  if (cursor->commands_le_bytes == NULL ||
      cursor->offset < 0 ||
      cursor->wire_bytes < 0 ||
      cursor->offset > cursor->wire_bytes) {
    return PRISM_ERR_TRUNCATED_PAYLOAD;
  }
  memset(out_cmd, 0, sizeof(*out_cmd));
  locus_reader_t r;
  r.bytes = cursor->commands_le_bytes;
  r.pos = cursor->offset;
  r.limit = cursor->wire_bytes;
  int32_t err_off = 0;
  int32_t cmd_tag = 0;
  int32_t rc = lr_read_i32(&r, &cmd_tag, &err_off);
  if (rc != PRISM_OK) return rc;
  if ((rc = lr_read_zero_pad(&r, &err_off)) != PRISM_OK) return rc;
  out_cmd->tag = cmd_tag;
  switch (cmd_tag) {
    case PRISM_PATH_CMD_MOVE_TO:
    case PRISM_PATH_CMD_LINE_TO:
      if ((rc = lr_read_vec2(&r, &out_cmd->p0, &err_off)) != PRISM_OK) return rc;
      break;
    case PRISM_PATH_CMD_QUAD_TO:
      if ((rc = lr_read_vec2(&r, &out_cmd->p0, &err_off)) != PRISM_OK) return rc;
      if ((rc = lr_read_vec2(&r, &out_cmd->p1, &err_off)) != PRISM_OK) return rc;
      break;
    case PRISM_PATH_CMD_CUBIC_TO:
      if ((rc = lr_read_vec2(&r, &out_cmd->p0, &err_off)) != PRISM_OK) return rc;
      if ((rc = lr_read_vec2(&r, &out_cmd->p1, &err_off)) != PRISM_OK) return rc;
      if ((rc = lr_read_vec2(&r, &out_cmd->p2, &err_off)) != PRISM_OK) return rc;
      break;
    case PRISM_PATH_CMD_CLOSE:
      break;
    default:
      return PRISM_ERR_INVALID_ENUM_TAG;
  }
  cursor->offset = r.pos;
  cursor->index += 1;
  return 1;
}

/* ---- Downlink A11yUpdate ("PRMA" v1) wire decoder & zero-copy views ---- */

int32_t prism_a11y_update_upserts_offset(int32_t remove_count) {
  if (remove_count < 0) {
    return -1;
  }
  if (remove_count == 0) {
    return PRISM_A11Y_UPDATE_HEADER_BYTES;
  }
  int64_t pad = ((remove_count & 1) == 1) ? 4 : 0;
  int64_t off = (int64_t)PRISM_A11Y_UPDATE_HEADER_BYTES + (int64_t)remove_count * 4 + pad;
  if (off > (int64_t)INT32_MAX) {
    return -1;
  }
  return (int32_t)off;
}

int32_t prism_a11y_node_record_aligned_bytes_ex(
    int32_t child_count,
    int32_t name_utf16_len,
    int32_t value_utf16_len,
    int32_t identifier_utf16_len) {
  if (child_count < 0 || name_utf16_len < 0 || value_utf16_len < 0 ||
      identifier_utf16_len < 0) {
    return -1;
  }
  int64_t raw = (int64_t)PRISM_A11Y_NODE_HEADER_BYTES +
                (int64_t)child_count * 4 +
                (int64_t)name_utf16_len * 2 +
                (int64_t)value_utf16_len * 2 +
                (int64_t)identifier_utf16_len * 2;
  int64_t aligned = ((raw + 7) / (int64_t)PRISM_WIRE_ALIGNMENT) * (int64_t)PRISM_WIRE_ALIGNMENT;
  if (aligned > (int64_t)INT32_MAX) {
    return -1;
  }
  return (int32_t)aligned;
}

int32_t prism_a11y_node_record_aligned_bytes(
    int32_t child_count,
    int32_t name_utf16_len,
    int32_t value_utf16_len) {
  return prism_a11y_node_record_aligned_bytes_ex(
      child_count, name_utf16_len, value_utf16_len, 0);
}

int32_t prism_decode_a11y_update(
    const uint8_t *bytes,
    size_t len,
    prism_a11y_update_view_t *out_view,
    int32_t *out_err_offset) {
  if (bytes == NULL || out_view == NULL) {
    set_err_off(out_err_offset, 0);
    return PRISM_ERR_INVALID_ARG;
  }
  memset(out_view, 0, sizeof(*out_view));
  if (len < (size_t)PRISM_A11Y_UPDATE_HEADER_BYTES) {
    set_err_off(out_err_offset, 0);
    return PRISM_ERR_TRUNCATED_HEADER;
  }
  uint32_t magic = read_u32_le(bytes + 0);
  if (magic != PRISM_A11Y_UPDATE_MAGIC) {
    set_err_off(out_err_offset, 0);
    return PRISM_ERR_INVALID_MAGIC;
  }
  int32_t version = read_i32_le(bytes + 4);
  if (version != PRISM_PROTOCOL_VERSION) {
    set_err_off(out_err_offset, 4);
    return PRISM_ERR_UNSUPPORTED_VERSION;
  }
  if ((len % (size_t)PRISM_WIRE_ALIGNMENT) != 0) {
    set_err_off(out_err_offset, (int32_t)len);
    return PRISM_ERR_UNALIGNED_LENGTH;
  }
  int32_t total_bytes = read_i32_le(bytes + 8);
  if (total_bytes < PRISM_A11Y_UPDATE_HEADER_BYTES) {
    set_err_off(out_err_offset, 8);
    return PRISM_ERR_LENGTH_MISMATCH;
  }
  if ((total_bytes % PRISM_WIRE_ALIGNMENT) != 0) {
    set_err_off(out_err_offset, 8);
    return PRISM_ERR_UNALIGNED_LENGTH;
  }
  if (len < (size_t)total_bytes) {
    set_err_off(out_err_offset, (int32_t)len);
    return PRISM_ERR_TRUNCATED_PAYLOAD;
  }
  if (len > (size_t)total_bytes) {
    set_err_off(out_err_offset, total_bytes);
    return PRISM_ERR_TRAILING_BYTES;
  }

  int32_t seq = read_i32_le(bytes + 12);
  if (seq < 0) {
    set_err_off(out_err_offset, 12);
    return PRISM_ERR_NEGATIVE_COUNT;
  }
  int32_t root_id = read_i32_le(bytes + 16);
  if (root_id < 0) {
    set_err_off(out_err_offset, 16);
    return PRISM_ERR_NEGATIVE_COUNT;
  }
  int32_t focused_id = read_i32_le(bytes + 20);
  if (focused_id < 0) {
    set_err_off(out_err_offset, 20);
    return PRISM_ERR_NEGATIVE_COUNT;
  }
  int32_t active_modal_id = read_i32_le(bytes + 24);
  if (active_modal_id < 0) {
    set_err_off(out_err_offset, 24);
    return PRISM_ERR_NEGATIVE_COUNT;
  }
  int32_t flags = read_i32_le(bytes + 28);
  if ((flags & ~PRISM_A11Y_UPDATE_FLAGS_VALID_MASK) != 0) {
    set_err_off(out_err_offset, 28);
    return PRISM_ERR_INVALID_FLAGS;
  }
  int32_t upsert_count = read_i32_le(bytes + 32);
  if (upsert_count < 0) {
    set_err_off(out_err_offset, 32);
    return PRISM_ERR_NEGATIVE_COUNT;
  }
  int32_t remove_count = read_i32_le(bytes + 36);
  if (remove_count < 0) {
    set_err_off(out_err_offset, 36);
    return PRISM_ERR_NEGATIVE_COUNT;
  }

  int64_t remove_pad64 = ((remove_count & 1) == 1) ? 4 : 0;
  int64_t upserts_off64 =
      (int64_t)PRISM_A11Y_UPDATE_HEADER_BYTES + (int64_t)remove_count * 4 + remove_pad64;
  if (upserts_off64 > (int64_t)total_bytes) {
    set_err_off(out_err_offset, total_bytes);
    return PRISM_ERR_TRUNCATED_PAYLOAD;
  }
  int64_t min_upserts64 = (int64_t)upsert_count * (int64_t)PRISM_A11Y_NODE_HEADER_BYTES;
  if (upserts_off64 + min_upserts64 > (int64_t)total_bytes) {
    set_err_off(out_err_offset, total_bytes);
    return PRISM_ERR_TRUNCATED_PAYLOAD;
  }

  int32_t cursor = PRISM_A11Y_UPDATE_HEADER_BYTES;
  for (int32_t i = 0; i < remove_count; i++) {
    int32_t rid = read_i32_le(bytes + cursor);
    if (rid < 1) {
      set_err_off(out_err_offset, cursor);
      return PRISM_ERR_INVALID_VALUE;
    }
    cursor += 4;
  }
  if ((remove_count & 1) == 1) {
    int32_t rc = check_zero_i32_field(bytes, cursor, out_err_offset);
    if (rc != PRISM_OK) {
      return rc;
    }
    cursor += 4;
  }
  int32_t upserts_offset = cursor;

  for (int32_t i = 0; i < upsert_count; i++) {
    int32_t rec_off = cursor;
    if ((int64_t)rec_off + (int64_t)PRISM_A11Y_NODE_HEADER_BYTES > (int64_t)total_bytes) {
      set_err_off(out_err_offset, total_bytes);
      return PRISM_ERR_TRUNCATED_PAYLOAD;
    }
    int32_t node_id = read_i32_le(bytes + rec_off + 0);
    int32_t parent_id = read_i32_le(bytes + rec_off + 4);
    int32_t role_tag = read_i32_le(bytes + rec_off + 8);
    int32_t state_flags = read_i32_le(bytes + rec_off + 12);
    int32_t action_mask = read_i32_le(bytes + rec_off + 16);
    int32_t sel_start = read_i32_le(bytes + rec_off + 20);
    int32_t sel_end = read_i32_le(bytes + rec_off + 24);
    int32_t row_count = read_i32_le(bytes + rec_off + 28);
    int32_t row_index = read_i32_le(bytes + rec_off + 32);
    int32_t col_count = read_i32_le(bytes + rec_off + 36);
    int32_t col_index = read_i32_le(bytes + rec_off + 40);
    int32_t tree_level = read_i32_le(bytes + rec_off + 44);
    int32_t child_count = read_i32_le(bytes + rec_off + 48);
    int32_t name_u16 = read_i32_le(bytes + rec_off + 52);
    int32_t value_u16 = read_i32_le(bytes + rec_off + 56);
    int32_t identifier_u16 = read_i32_le(bytes + rec_off + 60);

    if (child_count < 0) {
      set_err_off(out_err_offset, rec_off + 48);
      return PRISM_ERR_NEGATIVE_COUNT;
    }
    if (name_u16 < 0) {
      set_err_off(out_err_offset, rec_off + 52);
      return PRISM_ERR_NEGATIVE_COUNT;
    }
    if (name_u16 > PRISM_A11Y_MAX_UTF16_LEN) {
      set_err_off(out_err_offset, rec_off + 52);
      return PRISM_ERR_INVALID_VALUE;
    }
    if (value_u16 < 0) {
      set_err_off(out_err_offset, rec_off + 56);
      return PRISM_ERR_NEGATIVE_COUNT;
    }
    if (value_u16 > PRISM_A11Y_MAX_UTF16_LEN) {
      set_err_off(out_err_offset, rec_off + 56);
      return PRISM_ERR_INVALID_VALUE;
    }
    if (identifier_u16 < 0) {
      set_err_off(out_err_offset, rec_off + 60);
      return PRISM_ERR_NEGATIVE_COUNT;
    }
    if (identifier_u16 > PRISM_A11Y_MAX_UTF16_LEN) {
      set_err_off(out_err_offset, rec_off + 60);
      return PRISM_ERR_INVALID_VALUE;
    }

    double bx = read_f64_le(bytes + rec_off + 64);
    double by = read_f64_le(bytes + rec_off + 72);
    double bw = read_f64_le(bytes + rec_off + 80);
    double bh = read_f64_le(bytes + rec_off + 88);

    int64_t raw_rec64 = (int64_t)PRISM_A11Y_NODE_HEADER_BYTES +
                        (int64_t)child_count * 4 +
                        (int64_t)name_u16 * 2 +
                        (int64_t)value_u16 * 2 +
                        (int64_t)identifier_u16 * 2;
    int64_t aligned_rec64 = ((raw_rec64 + 7) / 8) * 8;
    if ((int64_t)rec_off + aligned_rec64 > (int64_t)total_bytes) {
      set_err_off(out_err_offset, total_bytes);
      return PRISM_ERR_TRUNCATED_PAYLOAD;
    }

    int32_t payload_pos = rec_off + PRISM_A11Y_NODE_HEADER_BYTES;
    for (int32_t c = 0; c < child_count; c++) {
      int32_t cid = read_i32_le(bytes + payload_pos);
      if (cid < 1) {
        set_err_off(out_err_offset, payload_pos);
        return PRISM_ERR_INVALID_VALUE;
      }
      payload_pos += 4;
    }
    payload_pos += name_u16 * 2;
    payload_pos += value_u16 * 2;
    payload_pos += identifier_u16 * 2;
    int32_t rec_end = rec_off + (int32_t)aligned_rec64;
    for (int32_t p = payload_pos; p < rec_end; p++) {
      if (bytes[p] != 0) {
        set_err_off(out_err_offset, p);
        return PRISM_ERR_NON_ZERO_PADDING;
      }
    }

    if (node_id < 1) {
      set_err_off(out_err_offset, rec_off + 0);
      return PRISM_ERR_INVALID_VALUE;
    }
    if (parent_id < 0) {
      set_err_off(out_err_offset, rec_off + 4);
      return PRISM_ERR_INVALID_VALUE;
    }
    if (role_tag < PRISM_A11Y_ROLE_MIN || role_tag > PRISM_A11Y_ROLE_MAX) {
      set_err_off(out_err_offset, rec_off + 8);
      return PRISM_ERR_INVALID_ENUM_TAG;
    }
    if ((state_flags & ~PRISM_A11Y_STATE_VALID_MASK) != 0) {
      set_err_off(out_err_offset, rec_off + 12);
      return PRISM_ERR_INVALID_FLAGS;
    }
    if ((action_mask & ~PRISM_A11Y_ACTION_MASK_VALID) != 0) {
      set_err_off(out_err_offset, rec_off + 16);
      return PRISM_ERR_INVALID_FLAGS;
    }
    if (sel_start < 0) {
      set_err_off(out_err_offset, rec_off + 20);
      return PRISM_ERR_NEGATIVE_COUNT;
    }
    if (sel_end < 0) {
      set_err_off(out_err_offset, rec_off + 24);
      return PRISM_ERR_NEGATIVE_COUNT;
    }
    if (row_count < 0) {
      set_err_off(out_err_offset, rec_off + 28);
      return PRISM_ERR_NEGATIVE_COUNT;
    }
    if (row_index < -1) {
      set_err_off(out_err_offset, rec_off + 32);
      return PRISM_ERR_INVALID_VALUE;
    }
    if (col_count < 0) {
      set_err_off(out_err_offset, rec_off + 36);
      return PRISM_ERR_NEGATIVE_COUNT;
    }
    if (col_index < -1) {
      set_err_off(out_err_offset, rec_off + 40);
      return PRISM_ERR_INVALID_VALUE;
    }
    if (tree_level < -1) {
      set_err_off(out_err_offset, rec_off + 44);
      return PRISM_ERR_INVALID_VALUE;
    }
    if (sel_start > value_u16) {
      set_err_off(out_err_offset, rec_off + 20);
      return PRISM_ERR_INVALID_VALUE;
    }
    if (sel_end > value_u16) {
      set_err_off(out_err_offset, rec_off + 24);
      return PRISM_ERR_INVALID_VALUE;
    }
    if (!isfinite(bx)) {
      set_err_off(out_err_offset, rec_off + 64);
      return PRISM_ERR_NON_FINITE_FLOAT;
    }
    if (!isfinite(by)) {
      set_err_off(out_err_offset, rec_off + 72);
      return PRISM_ERR_NON_FINITE_FLOAT;
    }
    if (!isfinite(bw)) {
      set_err_off(out_err_offset, rec_off + 80);
      return PRISM_ERR_NON_FINITE_FLOAT;
    }
    if (bw < 0.0) {
      set_err_off(out_err_offset, rec_off + 80);
      return PRISM_ERR_INVALID_VALUE;
    }
    if (!isfinite(bh)) {
      set_err_off(out_err_offset, rec_off + 88);
      return PRISM_ERR_NON_FINITE_FLOAT;
    }
    if (bh < 0.0) {
      set_err_off(out_err_offset, rec_off + 88);
      return PRISM_ERR_INVALID_VALUE;
    }
    cursor = rec_end;
  }

  if (cursor != total_bytes) {
    set_err_off(out_err_offset, cursor);
    return PRISM_ERR_TRAILING_BYTES;
  }

  out_view->raw_bytes = bytes;
  out_view->raw_len = len;
  out_view->seq = seq;
  out_view->root_id = root_id;
  out_view->focused_id = focused_id;
  out_view->active_modal_id = active_modal_id;
  out_view->flags = flags;
  out_view->upsert_count = upsert_count;
  out_view->remove_count = remove_count;
  out_view->upserts_offset = upserts_offset;
  return PRISM_OK;
}

int32_t prism_a11y_update_removed_id(
    const prism_a11y_update_view_t *view,
    int32_t index) {
  if (view == NULL || view->raw_bytes == NULL || index < 0 || index >= view->remove_count) {
    return 0;
  }
  return read_i32_le(
      view->raw_bytes + (size_t)PRISM_A11Y_UPDATE_HEADER_BYTES + (size_t)index * 4U);
}

void prism_a11y_upsert_cursor_init(
    prism_a11y_upsert_cursor_t *cursor,
    const prism_a11y_update_view_t *view) {
  if (cursor == NULL) {
    return;
  }
  memset(cursor, 0, sizeof(*cursor));
  if (view == NULL) {
    return;
  }
  cursor->raw_bytes = view->raw_bytes;
  cursor->total_bytes = (int32_t)view->raw_len;
  cursor->upsert_count = view->upsert_count;
  cursor->index = 0;
  cursor->offset = view->upserts_offset;
}

int32_t prism_a11y_upsert_next(
    prism_a11y_upsert_cursor_t *cursor,
    prism_a11y_node_record_view_t *out_rec) {
  if (cursor == NULL || out_rec == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (cursor->index >= cursor->upsert_count) {
    return 0;
  }
  int32_t rec_off = cursor->offset;
  if (cursor->raw_bytes == NULL ||
      rec_off < 0 ||
      (int64_t)rec_off + (int64_t)PRISM_A11Y_NODE_HEADER_BYTES > (int64_t)cursor->total_bytes) {
    return PRISM_ERR_TRUNCATED_PAYLOAD;
  }
  const uint8_t *p = cursor->raw_bytes + rec_off;
  memset(out_rec, 0, sizeof(*out_rec));
  out_rec->node_id = read_i32_le(p + 0);
  out_rec->parent_id = read_i32_le(p + 4);
  out_rec->role_tag = read_i32_le(p + 8);
  out_rec->state_flags = read_i32_le(p + 12);
  out_rec->action_mask = read_i32_le(p + 16);
  out_rec->selection_start = read_i32_le(p + 20);
  out_rec->selection_end = read_i32_le(p + 24);
  out_rec->row_count = read_i32_le(p + 28);
  out_rec->row_index = read_i32_le(p + 32);
  out_rec->col_count = read_i32_le(p + 36);
  out_rec->col_index = read_i32_le(p + 40);
  out_rec->tree_level = read_i32_le(p + 44);
  out_rec->child_count = read_i32_le(p + 48);
  out_rec->name_utf16_len = read_i32_le(p + 52);
  out_rec->value_utf16_len = read_i32_le(p + 56);
  out_rec->identifier_utf16_len = read_i32_le(p + 60);
  out_rec->bounds.x = read_f64_le(p + 64);
  out_rec->bounds.y = read_f64_le(p + 72);
  out_rec->bounds.width = read_f64_le(p + 80);
  out_rec->bounds.height = read_f64_le(p + 88);

  int32_t aligned = prism_a11y_node_record_aligned_bytes_ex(
      out_rec->child_count,
      out_rec->name_utf16_len,
      out_rec->value_utf16_len,
      out_rec->identifier_utf16_len);
  if (aligned < PRISM_A11Y_NODE_HEADER_BYTES ||
      (int64_t)rec_off + (int64_t)aligned > (int64_t)cursor->total_bytes) {
    return PRISM_ERR_TRUNCATED_PAYLOAD;
  }
  const uint8_t *payload = p + PRISM_A11Y_NODE_HEADER_BYTES;
  out_rec->children_le_bytes = (out_rec->child_count > 0) ? payload : NULL;
  payload += (size_t)out_rec->child_count * 4U;
  out_rec->name_utf16_le_bytes = (out_rec->name_utf16_len > 0) ? payload : NULL;
  payload += (size_t)out_rec->name_utf16_len * 2U;
  out_rec->value_utf16_le_bytes = (out_rec->value_utf16_len > 0) ? payload : NULL;
  payload += (size_t)out_rec->value_utf16_len * 2U;
  out_rec->identifier_utf16_le_bytes = (out_rec->identifier_utf16_len > 0) ? payload : NULL;

  cursor->offset = rec_off + aligned;
  cursor->index += 1;
  return 1;
}

int32_t prism_a11y_record_child_id(
    const prism_a11y_node_record_view_t *rec,
    int32_t index) {
  if (rec == NULL || rec->children_le_bytes == NULL ||
      index < 0 || index >= rec->child_count) {
    return 0;
  }
  return read_i32_le(rec->children_le_bytes + (size_t)index * 4U);
}

int32_t prism_a11y_read_utf16le(
    const uint8_t *le_bytes,
    int32_t utf16_len,
    uint16_t *out_units,
    int32_t out_cap) {
  if (utf16_len < 0) {
    return PRISM_ERR_NEGATIVE_COUNT;
  }
  if (utf16_len == 0) {
    return PRISM_OK;
  }
  if (le_bytes == NULL || out_units == NULL || out_cap < utf16_len) {
    return PRISM_ERR_INVALID_ARG;
  }
  for (int32_t i = 0; i < utf16_len; i++) {
    uint16_t lo = (uint16_t)le_bytes[i * 2];
    uint16_t hi = (uint16_t)le_bytes[i * 2 + 1];
    out_units[i] = (uint16_t)(lo | (hi << 8));
  }
  return PRISM_OK;
}

/* ---- Downlink MenuUpdate ("PRMM" v1) strict validator & zero-copy reader (D-02) ---- */

typedef struct wire_i32_set {
  int32_t *slots;
  size_t cap;
  size_t count;
  int32_t inline_buf[64];
} wire_i32_set_t;

static void wire_i32_set_init(wire_i32_set_t *s) {
  memset(s->inline_buf, 0, sizeof(s->inline_buf));
  s->slots = s->inline_buf;
  s->cap = 64;
  s->count = 0;
}

static void wire_i32_set_destroy(wire_i32_set_t *s) {
  if (s->slots != NULL && s->slots != s->inline_buf) {
    free(s->slots);
  }
  s->slots = NULL;
  s->cap = 0;
  s->count = 0;
}

static uint32_t wire_hash_i32(int32_t v) {
  uint32_t x = (uint32_t)v;
  x ^= x >> 16;
  x *= 0x7feb352dU;
  x ^= x >> 15;
  x *= 0x846ca68bU;
  x ^= x >> 16;
  return x;
}

static int wire_i32_set_contains(const wire_i32_set_t *s, int32_t val) {
  if (val <= 0 || s->cap == 0) {
    return 0;
  }
  size_t mask = s->cap - 1;
  size_t idx = (size_t)wire_hash_i32(val) & mask;
  for (size_t step = 0; step < s->cap; step++) {
    int32_t cur = s->slots[idx];
    if (cur == 0) {
      return 0;
    }
    if (cur == val) {
      return 1;
    }
    idx = (idx + 1) & mask;
  }
  return 0;
}

/* Returns 1 if inserted, 0 if duplicate, -1 on OOM. */
static int wire_i32_set_insert(wire_i32_set_t *s, int32_t val) {
  if (val <= 0) {
    return 0;
  }
  if ((s->count + 1) * 2 >= s->cap) {
    size_t next_cap = s->cap * 2;
    int32_t *next = (int32_t *)calloc(next_cap, sizeof(int32_t));
    if (next == NULL) {
      return -1;
    }
    size_t mask = next_cap - 1;
    for (size_t i = 0; i < s->cap; i++) {
      int32_t cur = s->slots[i];
      if (cur > 0) {
        size_t idx = (size_t)wire_hash_i32(cur) & mask;
        while (next[idx] != 0) {
          idx = (idx + 1) & mask;
        }
        next[idx] = cur;
      }
    }
    if (s->slots != s->inline_buf) {
      free(s->slots);
    }
    s->slots = next;
    s->cap = next_cap;
  }
  size_t mask = s->cap - 1;
  size_t idx = (size_t)wire_hash_i32(val) & mask;
  for (;;) {
    int32_t cur = s->slots[idx];
    if (cur == 0) {
      s->slots[idx] = val;
      s->count += 1;
      return 1;
    }
    if (cur == val) {
      return 0;
    }
    idx = (idx + 1) & mask;
  }
}

static void wire_i32_set_reset(wire_i32_set_t *s) {
  if (s->slots != NULL && s->cap > 0) {
    memset(s->slots, 0, s->cap * sizeof(int32_t));
  }
  s->count = 0;
}

int32_t prism_menu_update_upserts_offset(int32_t root_count, int32_t remove_count) {
  if (root_count < 0 || remove_count < 0) {
    return -1;
  }
  int64_t total_ids = (int64_t)root_count + (int64_t)remove_count;
  int64_t pad = (total_ids & 1) ? 4 : 0;
  int64_t off = (int64_t)PRISM_MENU_UPDATE_HEADER_BYTES + total_ids * 4 + pad;
  if (off > (int64_t)INT32_MAX) {
    return -1;
  }
  return (int32_t)off;
}

int32_t prism_menu_node_record_aligned_bytes(
    int32_t child_count,
    int32_t title_utf16_len,
    int32_t shortcut_text_utf16_len) {
  if (child_count < 0 || title_utf16_len < 0 || shortcut_text_utf16_len < 0) {
    return -1;
  }
  int64_t raw = (int64_t)PRISM_MENU_NODE_HEADER_BYTES +
                (int64_t)child_count * 4 +
                (int64_t)title_utf16_len * 2 +
                (int64_t)shortcut_text_utf16_len * 2;
  int64_t aligned = ((raw + 7) / (int64_t)PRISM_WIRE_ALIGNMENT) * (int64_t)PRISM_WIRE_ALIGNMENT;
  if (aligned > (int64_t)INT32_MAX) {
    return -1;
  }
  return (int32_t)aligned;
}

int32_t prism_decode_menu_update(
    const uint8_t *bytes,
    size_t len,
    prism_menu_update_view_t *out_view,
    int32_t *out_err_offset) {
  if (bytes == NULL || out_view == NULL) {
    set_err_off(out_err_offset, 0);
    return PRISM_ERR_INVALID_ARG;
  }
  memset(out_view, 0, sizeof(*out_view));
  if (len < (size_t)PRISM_MENU_UPDATE_HEADER_BYTES) {
    set_err_off(out_err_offset, 0);
    return PRISM_ERR_TRUNCATED_HEADER;
  }
  uint32_t magic = read_u32_le(bytes + 0);
  if (magic != PRISM_MENU_UPDATE_MAGIC) {
    set_err_off(out_err_offset, 0);
    return PRISM_ERR_INVALID_MAGIC;
  }
  int32_t version = read_i32_le(bytes + 4);
  if (version != PRISM_PROTOCOL_VERSION) {
    set_err_off(out_err_offset, 4);
    return PRISM_ERR_UNSUPPORTED_VERSION;
  }
  if ((len % (size_t)PRISM_WIRE_ALIGNMENT) != 0) {
    set_err_off(out_err_offset, (int32_t)len);
    return PRISM_ERR_UNALIGNED_LENGTH;
  }
  int32_t total_bytes = read_i32_le(bytes + 8);
  if (total_bytes < PRISM_MENU_UPDATE_HEADER_BYTES) {
    set_err_off(out_err_offset, 8);
    return PRISM_ERR_LENGTH_MISMATCH;
  }
  if ((total_bytes % PRISM_WIRE_ALIGNMENT) != 0) {
    set_err_off(out_err_offset, 8);
    return PRISM_ERR_UNALIGNED_LENGTH;
  }
  if (len < (size_t)total_bytes) {
    set_err_off(out_err_offset, (int32_t)len);
    return PRISM_ERR_TRUNCATED_PAYLOAD;
  }
  if (len > (size_t)total_bytes) {
    set_err_off(out_err_offset, total_bytes);
    return PRISM_ERR_TRAILING_BYTES;
  }
  int32_t seq = read_i32_le(bytes + 12);
  if (seq < 0) {
    set_err_off(out_err_offset, 12);
    return PRISM_ERR_NEGATIVE_COUNT;
  }
  int32_t flags = read_i32_le(bytes + 16);
  if ((flags & ~PRISM_MENU_UPDATE_FLAGS_VALID_MASK) != 0) {
    set_err_off(out_err_offset, 16);
    return PRISM_ERR_INVALID_FLAGS;
  }
  int32_t root_count = read_i32_le(bytes + 20);
  if (root_count < 0) {
    set_err_off(out_err_offset, 20);
    return PRISM_ERR_NEGATIVE_COUNT;
  }
  int32_t remove_count = read_i32_le(bytes + 24);
  if (remove_count < 0) {
    set_err_off(out_err_offset, 24);
    return PRISM_ERR_NEGATIVE_COUNT;
  }
  int32_t upsert_count = read_i32_le(bytes + 28);
  if (upsert_count < 0) {
    set_err_off(out_err_offset, 28);
    return PRISM_ERR_NEGATIVE_COUNT;
  }
  int64_t total_ids64 = (int64_t)root_count + (int64_t)remove_count;
  int64_t id_pad64 = (total_ids64 & 1) ? 4 : 0;
  int64_t upserts_off64 = (int64_t)PRISM_MENU_UPDATE_HEADER_BYTES + total_ids64 * 4 + id_pad64;
  if (upserts_off64 > (int64_t)total_bytes) {
    set_err_off(out_err_offset, total_bytes);
    return PRISM_ERR_TRUNCATED_PAYLOAD;
  }
  int64_t min_upserts64 = (int64_t)upsert_count * (int64_t)PRISM_MENU_NODE_HEADER_BYTES;
  if (upserts_off64 + min_upserts64 > (int64_t)total_bytes) {
    set_err_off(out_err_offset, total_bytes);
    return PRISM_ERR_TRUNCATED_PAYLOAD;
  }

  wire_i32_set_t seen_roots;
  wire_i32_set_t seen_removed;
  wire_i32_set_t seen_upserts;
  wire_i32_set_t seen_commands;
  wire_i32_set_t seen_children;
  wire_i32_set_init(&seen_roots);
  wire_i32_set_init(&seen_removed);
  wire_i32_set_init(&seen_upserts);
  wire_i32_set_init(&seen_commands);
  wire_i32_set_init(&seen_children);

  int32_t rc = PRISM_OK;
  int32_t cursor = PRISM_MENU_UPDATE_HEADER_BYTES;
  for (int32_t i = 0; i < root_count; i++) {
    int32_t rid = read_i32_le(bytes + cursor);
    if (rid < 1) {
      set_err_off(out_err_offset, cursor);
      rc = PRISM_ERR_INVALID_VALUE;
      goto cleanup;
    }
    int ins = wire_i32_set_insert(&seen_roots, rid);
    if (ins < 0) {
      set_err_off(out_err_offset, cursor);
      rc = PRISM_ERR_OUT_OF_MEMORY;
      goto cleanup;
    }
    if (ins == 0) {
      set_err_off(out_err_offset, cursor);
      rc = PRISM_ERR_INVALID_VALUE;
      goto cleanup;
    }
    cursor += 4;
  }
  for (int32_t i = 0; i < remove_count; i++) {
    int32_t rid = read_i32_le(bytes + cursor);
    if (rid < 1 || wire_i32_set_contains(&seen_roots, rid)) {
      set_err_off(out_err_offset, cursor);
      rc = PRISM_ERR_INVALID_VALUE;
      goto cleanup;
    }
    int ins = wire_i32_set_insert(&seen_removed, rid);
    if (ins < 0) {
      set_err_off(out_err_offset, cursor);
      rc = PRISM_ERR_OUT_OF_MEMORY;
      goto cleanup;
    }
    if (ins == 0) {
      set_err_off(out_err_offset, cursor);
      rc = PRISM_ERR_INVALID_VALUE;
      goto cleanup;
    }
    cursor += 4;
  }
  if ((total_ids64 & 1) != 0) {
    if ((rc = check_zero_i32_field(bytes, cursor, out_err_offset)) != PRISM_OK) {
      goto cleanup;
    }
    cursor += 4;
  }

  for (int32_t i = 0; i < upsert_count; i++) {
    int32_t rec_off = cursor;
    if ((int64_t)rec_off + (int64_t)PRISM_MENU_NODE_HEADER_BYTES > (int64_t)total_bytes) {
      set_err_off(out_err_offset, total_bytes);
      rc = PRISM_ERR_TRUNCATED_PAYLOAD;
      goto cleanup;
    }
    int32_t item_id = read_i32_le(bytes + rec_off + 0);
    int32_t parent_id = read_i32_le(bytes + rec_off + 4);
    int32_t kind = read_i32_le(bytes + rec_off + 8);
    int32_t command_id = read_i32_le(bytes + rec_off + 12);
    int32_t state_flags = read_i32_le(bytes + rec_off + 16);
    int32_t key_tag = read_i32_le(bytes + rec_off + 20);
    int32_t key_arg = read_i32_le(bytes + rec_off + 24);
    int32_t key_mods = read_i32_le(bytes + rec_off + 28);
    int32_t child_count = read_i32_le(bytes + rec_off + 32);
    int32_t title_u16 = read_i32_le(bytes + rec_off + 36);
    int32_t shortcut_u16 = read_i32_le(bytes + rec_off + 40);

    if (item_id < 1) { set_err_off(out_err_offset, rec_off); rc = PRISM_ERR_INVALID_VALUE; goto cleanup; }
    if (parent_id < 0 || parent_id == item_id) { set_err_off(out_err_offset, rec_off + 4); rc = PRISM_ERR_INVALID_VALUE; goto cleanup; }
    if (kind < PRISM_MENU_ITEM_KIND_MIN || kind > PRISM_MENU_ITEM_KIND_MAX) {
      set_err_off(out_err_offset, rec_off + 8);
      rc = PRISM_ERR_INVALID_ENUM_TAG;
      goto cleanup;
    }
    if (kind == PRISM_MENU_ITEM_KIND_ACTION || kind == PRISM_MENU_ITEM_KIND_CHECKBOX) {
      if (command_id < 1) { set_err_off(out_err_offset, rec_off + 12); rc = PRISM_ERR_INVALID_VALUE; goto cleanup; }
    } else if (command_id != 0) {
      set_err_off(out_err_offset, rec_off + 12);
      rc = PRISM_ERR_INVALID_VALUE;
      goto cleanup;
    }
    if ((state_flags & ~PRISM_MENU_STATE_VALID_MASK) != 0) {
      set_err_off(out_err_offset, rec_off + 16);
      rc = PRISM_ERR_INVALID_FLAGS;
      goto cleanup;
    }
    if ((state_flags & PRISM_MENU_STATE_EFFECTIVE_ENABLED) != 0 &&
        (state_flags & PRISM_MENU_STATE_ENABLED) == 0) {
      set_err_off(out_err_offset, rec_off + 16);
      rc = PRISM_ERR_INVALID_FLAGS;
      goto cleanup;
    }
    if (kind != PRISM_MENU_ITEM_KIND_CHECKBOX &&
        (state_flags & PRISM_MENU_STATE_CHECKED) != 0) {
      set_err_off(out_err_offset, rec_off + 16);
      rc = PRISM_ERR_INVALID_FLAGS;
      goto cleanup;
    }
    if (kind == PRISM_MENU_ITEM_KIND_SEPARATOR &&
        (state_flags & (PRISM_MENU_STATE_ENABLED | PRISM_MENU_STATE_EFFECTIVE_ENABLED)) != 0) {
      set_err_off(out_err_offset, rec_off + 16);
      rc = PRISM_ERR_INVALID_FLAGS;
      goto cleanup;
    }
    if (child_count < 0) { set_err_off(out_err_offset, rec_off + 32); rc = PRISM_ERR_NEGATIVE_COUNT; goto cleanup; }
    if (kind != PRISM_MENU_ITEM_KIND_SUBMENU && child_count != 0) {
      set_err_off(out_err_offset, rec_off + 32);
      rc = PRISM_ERR_INVALID_VALUE;
      goto cleanup;
    }
    if (title_u16 < 0) { set_err_off(out_err_offset, rec_off + 36); rc = PRISM_ERR_NEGATIVE_COUNT; goto cleanup; }
    if (title_u16 > PRISM_MENU_MAX_UTF16_LEN) { set_err_off(out_err_offset, rec_off + 36); rc = PRISM_ERR_INVALID_VALUE; goto cleanup; }
    if (shortcut_u16 < 0) { set_err_off(out_err_offset, rec_off + 40); rc = PRISM_ERR_NEGATIVE_COUNT; goto cleanup; }
    if (shortcut_u16 > PRISM_MENU_MAX_UTF16_LEN) { set_err_off(out_err_offset, rec_off + 40); rc = PRISM_ERR_INVALID_VALUE; goto cleanup; }
    if ((rc = check_zero_i32_field(bytes, rec_off + 44, out_err_offset)) != PRISM_OK) {
      goto cleanup;
    }
    if (key_tag == PRISM_MENU_SHORTCUT_KEY_NONE) {
      if (key_arg != 0) { set_err_off(out_err_offset, rec_off + 24); rc = PRISM_ERR_INVALID_VALUE; goto cleanup; }
      if (key_mods != 0) { set_err_off(out_err_offset, rec_off + 28); rc = PRISM_ERR_INVALID_FLAGS; goto cleanup; }
      if (shortcut_u16 != 0) { set_err_off(out_err_offset, rec_off + 40); rc = PRISM_ERR_INVALID_VALUE; goto cleanup; }
    } else {
      if (kind != PRISM_MENU_ITEM_KIND_ACTION && kind != PRISM_MENU_ITEM_KIND_CHECKBOX) {
        set_err_off(out_err_offset, rec_off + 20);
        rc = PRISM_ERR_INVALID_ENUM_TAG;
        goto cleanup;
      }
      int32_t kerr = 0;
      rc = validate_key_fields(PRISM_KEY_KIND_DOWN, key_tag, key_arg, key_mods, &kerr);
      if (rc != PRISM_OK) {
        set_err_off(out_err_offset, rec_off + kerr);
        goto cleanup;
      }
    }

    int64_t raw_rec64 = (int64_t)PRISM_MENU_NODE_HEADER_BYTES +
                        (int64_t)child_count * 4 +
                        (int64_t)title_u16 * 2 +
                        (int64_t)shortcut_u16 * 2;
    int64_t aligned_rec64 = ((raw_rec64 + 7) / 8) * 8;
    if ((int64_t)rec_off + aligned_rec64 > (int64_t)total_bytes) {
      set_err_off(out_err_offset, total_bytes);
      rc = PRISM_ERR_TRUNCATED_PAYLOAD;
      goto cleanup;
    }

    if (wire_i32_set_contains(&seen_removed, item_id)) {
      set_err_off(out_err_offset, rec_off);
      rc = PRISM_ERR_INVALID_VALUE;
      goto cleanup;
    }
    int ins_u = wire_i32_set_insert(&seen_upserts, item_id);
    if (ins_u < 0) { set_err_off(out_err_offset, rec_off); rc = PRISM_ERR_OUT_OF_MEMORY; goto cleanup; }
    if (ins_u == 0) { set_err_off(out_err_offset, rec_off); rc = PRISM_ERR_INVALID_VALUE; goto cleanup; }
    if (command_id > 0) {
      int ins_c = wire_i32_set_insert(&seen_commands, command_id);
      if (ins_c < 0) { set_err_off(out_err_offset, rec_off + 12); rc = PRISM_ERR_OUT_OF_MEMORY; goto cleanup; }
      if (ins_c == 0) { set_err_off(out_err_offset, rec_off + 12); rc = PRISM_ERR_INVALID_VALUE; goto cleanup; }
    }

    int32_t payload_pos = rec_off + PRISM_MENU_NODE_HEADER_BYTES;
    wire_i32_set_reset(&seen_children);
    for (int32_t c = 0; c < child_count; c++) {
      int32_t cid = read_i32_le(bytes + payload_pos);
      if (cid < 1 || cid == item_id) {
        set_err_off(out_err_offset, payload_pos);
        rc = PRISM_ERR_INVALID_VALUE;
        goto cleanup;
      }
      int ins_ch = wire_i32_set_insert(&seen_children, cid);
      if (ins_ch < 0) { set_err_off(out_err_offset, payload_pos); rc = PRISM_ERR_OUT_OF_MEMORY; goto cleanup; }
      if (ins_ch == 0) { set_err_off(out_err_offset, payload_pos); rc = PRISM_ERR_INVALID_VALUE; goto cleanup; }
      payload_pos += 4;
    }
    payload_pos += title_u16 * 2 + shortcut_u16 * 2;
    int32_t rec_end = rec_off + (int32_t)aligned_rec64;
    for (int32_t p = payload_pos; p < rec_end; p++) {
      if (bytes[p] != 0) {
        set_err_off(out_err_offset, p);
        rc = PRISM_ERR_NON_ZERO_PADDING;
        goto cleanup;
      }
    }
    cursor = rec_end;
  }

  if (cursor != total_bytes) {
    set_err_off(out_err_offset, cursor);
    rc = PRISM_ERR_TRAILING_BYTES;
    goto cleanup;
  }

  out_view->raw_bytes = bytes;
  out_view->raw_len = len;
  out_view->seq = seq;
  out_view->flags = flags;
  out_view->root_count = root_count;
  out_view->remove_count = remove_count;
  out_view->upsert_count = upsert_count;
  out_view->upserts_offset = (int32_t)upserts_off64;

cleanup:
  wire_i32_set_destroy(&seen_roots);
  wire_i32_set_destroy(&seen_removed);
  wire_i32_set_destroy(&seen_upserts);
  wire_i32_set_destroy(&seen_commands);
  wire_i32_set_destroy(&seen_children);
  return rc;
}

int32_t prism_menu_update_root_id(
    const prism_menu_update_view_t *view,
    int32_t index) {
  if (view == NULL || view->raw_bytes == NULL ||
      index < 0 || index >= view->root_count) {
    return 0;
  }
  return read_i32_le(
      view->raw_bytes + (size_t)PRISM_MENU_UPDATE_HEADER_BYTES + (size_t)index * 4U);
}

int32_t prism_menu_update_removed_id(
    const prism_menu_update_view_t *view,
    int32_t index) {
  if (view == NULL || view->raw_bytes == NULL ||
      index < 0 || index >= view->remove_count) {
    return 0;
  }
  size_t base = (size_t)PRISM_MENU_UPDATE_HEADER_BYTES + (size_t)view->root_count * 4U;
  return read_i32_le(view->raw_bytes + base + (size_t)index * 4U);
}

void prism_menu_upsert_cursor_init(
    prism_menu_upsert_cursor_t *cursor,
    const prism_menu_update_view_t *view) {
  if (cursor == NULL) {
    return;
  }
  memset(cursor, 0, sizeof(*cursor));
  if (view == NULL || view->raw_bytes == NULL) {
    return;
  }
  cursor->raw_bytes = view->raw_bytes;
  cursor->total_bytes = (int32_t)view->raw_len;
  cursor->upsert_count = view->upsert_count;
  cursor->index = 0;
  cursor->offset = view->upserts_offset;
}

int32_t prism_menu_upsert_next(
    prism_menu_upsert_cursor_t *cursor,
    prism_menu_node_record_view_t *out_rec) {
  if (cursor == NULL || out_rec == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (cursor->raw_bytes == NULL || cursor->index >= cursor->upsert_count) {
    return 0;
  }
  int32_t off = cursor->offset;
  if (off < 0 ||
      (int64_t)off + (int64_t)PRISM_MENU_NODE_HEADER_BYTES > (int64_t)cursor->total_bytes) {
    return PRISM_ERR_TRUNCATED_PAYLOAD;
  }
  memset(out_rec, 0, sizeof(*out_rec));
  out_rec->item_id = read_i32_le(cursor->raw_bytes + off + 0);
  out_rec->parent_id = read_i32_le(cursor->raw_bytes + off + 4);
  out_rec->kind = read_i32_le(cursor->raw_bytes + off + 8);
  out_rec->command_id = read_i32_le(cursor->raw_bytes + off + 12);
  out_rec->state_flags = read_i32_le(cursor->raw_bytes + off + 16);
  out_rec->shortcut_key_code_tag = read_i32_le(cursor->raw_bytes + off + 20);
  out_rec->shortcut_key_arg = read_i32_le(cursor->raw_bytes + off + 24);
  out_rec->shortcut_modifiers = read_i32_le(cursor->raw_bytes + off + 28);
  out_rec->child_count = read_i32_le(cursor->raw_bytes + off + 32);
  out_rec->title_utf16_len = read_i32_le(cursor->raw_bytes + off + 36);
  out_rec->shortcut_text_utf16_len = read_i32_le(cursor->raw_bytes + off + 40);

  int32_t aligned = prism_menu_node_record_aligned_bytes(
      out_rec->child_count,
      out_rec->title_utf16_len,
      out_rec->shortcut_text_utf16_len);
  if (aligned < PRISM_MENU_NODE_HEADER_BYTES ||
      (int64_t)off + (int64_t)aligned > (int64_t)cursor->total_bytes) {
    return PRISM_ERR_TRUNCATED_PAYLOAD;
  }
  size_t payload = (size_t)off + (size_t)PRISM_MENU_NODE_HEADER_BYTES;
  out_rec->children_le_bytes =
      (out_rec->child_count > 0) ? (cursor->raw_bytes + payload) : NULL;
  payload += (size_t)out_rec->child_count * 4U;
  out_rec->title_utf16_le_bytes =
      (out_rec->title_utf16_len > 0) ? (cursor->raw_bytes + payload) : NULL;
  payload += (size_t)out_rec->title_utf16_len * 2U;
  out_rec->shortcut_text_utf16_le_bytes =
      (out_rec->shortcut_text_utf16_len > 0) ? (cursor->raw_bytes + payload) : NULL;

  cursor->offset = off + aligned;
  cursor->index += 1;
  return 1;
}

int32_t prism_menu_record_child_id(
    const prism_menu_node_record_view_t *rec,
    int32_t index) {
  if (rec == NULL || rec->children_le_bytes == NULL ||
      index < 0 || index >= rec->child_count) {
    return 0;
  }
  return read_i32_le(rec->children_le_bytes + (size_t)index * 4U);
}

/* ---- Downlink ImageUpdate ("PRMI" v1) wire decoder & zero-copy views ---- */

int32_t prism_image_update_upserts_offset(int32_t remove_count) {
  if (remove_count < 0) {
    return -1;
  }
  int64_t rc64 = (int64_t)remove_count;
  int64_t pad64 = (rc64 & 1LL) ? 4LL : 0LL;
  int64_t off = (int64_t)PRISM_IMAGE_UPDATE_HEADER_BYTES + rc64 * 4LL + pad64;
  if (off > (int64_t)INT32_MAX) {
    return -1;
  }
  return (int32_t)off;
}

int32_t prism_image_upsert_record_aligned_bytes(int32_t payload_bytes) {
  if (payload_bytes < 0) {
    return -1;
  }
  int64_t raw = (int64_t)PRISM_IMAGE_UPSERT_HEADER_BYTES + (int64_t)payload_bytes;
  int64_t aligned = ((raw + 7LL) / (int64_t)PRISM_WIRE_ALIGNMENT) * (int64_t)PRISM_WIRE_ALIGNMENT;
  if (aligned > (int64_t)INT32_MAX) {
    return -1;
  }
  return (int32_t)aligned;
}

int32_t prism_decode_image_update(
    const uint8_t *bytes,
    size_t len,
    prism_image_update_view_t *out_view,
    int32_t *out_err_offset) {
  if (bytes == NULL || out_view == NULL) {
    set_err_off(out_err_offset, 0);
    return PRISM_ERR_INVALID_ARG;
  }
  memset(out_view, 0, sizeof(*out_view));
  if (len < (size_t)PRISM_IMAGE_UPDATE_HEADER_BYTES) {
    set_err_off(out_err_offset, 0);
    return PRISM_ERR_TRUNCATED_HEADER;
  }
  uint32_t magic = read_u32_le(bytes + 0);
  if (magic != PRISM_IMAGE_UPDATE_MAGIC) {
    set_err_off(out_err_offset, 0);
    return PRISM_ERR_INVALID_MAGIC;
  }
  int32_t version = read_i32_le(bytes + 4);
  if (version != PRISM_PROTOCOL_VERSION) {
    set_err_off(out_err_offset, 4);
    return PRISM_ERR_UNSUPPORTED_VERSION;
  }
  if (len > (size_t)INT32_MAX) {
    set_err_off(out_err_offset, 8);
    return PRISM_ERR_INVALID_VALUE;
  }
  if ((len % (size_t)PRISM_WIRE_ALIGNMENT) != 0) {
    set_err_off(out_err_offset, (int32_t)len);
    return PRISM_ERR_UNALIGNED_LENGTH;
  }
  int32_t total_bytes = read_i32_le(bytes + 8);
  if (total_bytes < PRISM_IMAGE_UPDATE_HEADER_BYTES) {
    set_err_off(out_err_offset, 8);
    return PRISM_ERR_LENGTH_MISMATCH;
  }
  if ((total_bytes % PRISM_WIRE_ALIGNMENT) != 0) {
    set_err_off(out_err_offset, 8);
    return PRISM_ERR_UNALIGNED_LENGTH;
  }
  if (len < (size_t)total_bytes) {
    set_err_off(out_err_offset, (int32_t)len);
    return PRISM_ERR_TRUNCATED_PAYLOAD;
  }
  if (len > (size_t)total_bytes) {
    set_err_off(out_err_offset, total_bytes);
    return PRISM_ERR_TRAILING_BYTES;
  }
  int32_t seq = read_i32_le(bytes + 12);
  if (seq < 0) {
    set_err_off(out_err_offset, 12);
    return PRISM_ERR_NEGATIVE_COUNT;
  }
  int32_t flags = read_i32_le(bytes + 16);
  if ((flags & ~PRISM_IMAGE_UPDATE_FLAGS_VALID_MASK) != 0) {
    set_err_off(out_err_offset, 16);
    return PRISM_ERR_INVALID_FLAGS;
  }
  int32_t remove_count = read_i32_le(bytes + 20);
  if (remove_count < 0) {
    set_err_off(out_err_offset, 20);
    return PRISM_ERR_NEGATIVE_COUNT;
  }
  int32_t upsert_count = read_i32_le(bytes + 24);
  if (upsert_count < 0) {
    set_err_off(out_err_offset, 24);
    return PRISM_ERR_NEGATIVE_COUNT;
  }
  int32_t rc = check_zero_i32_field(bytes, 28, out_err_offset);
  if (rc != PRISM_OK) {
    return rc;
  }

  int64_t remove_pad64 = (remove_count & 1) ? 4LL : 0LL;
  int64_t upserts_off64 =
      (int64_t)PRISM_IMAGE_UPDATE_HEADER_BYTES + (int64_t)remove_count * 4LL + remove_pad64;
  if (upserts_off64 > (int64_t)total_bytes) {
    set_err_off(out_err_offset, total_bytes);
    return PRISM_ERR_TRUNCATED_PAYLOAD;
  }
  int64_t min_upserts64 = (int64_t)upsert_count * (int64_t)PRISM_IMAGE_UPSERT_HEADER_BYTES;
  if (upserts_off64 + min_upserts64 > (int64_t)total_bytes) {
    set_err_off(out_err_offset, total_bytes);
    return PRISM_ERR_TRUNCATED_PAYLOAD;
  }

  wire_i32_set_t seen_removed;
  wire_i32_set_t seen_upserts;
  wire_i32_set_init(&seen_removed);
  wire_i32_set_init(&seen_upserts);

  int32_t cursor = PRISM_IMAGE_UPDATE_HEADER_BYTES;
  for (int32_t i = 0; i < remove_count; i++) {
    int32_t rid = read_i32_le(bytes + cursor);
    if (rid < PRISM_IMAGE_WIRE_ID_MIN) {
      set_err_off(out_err_offset, cursor);
      rc = PRISM_ERR_INVALID_VALUE;
      goto cleanup;
    }
    int ins = wire_i32_set_insert(&seen_removed, rid);
    if (ins < 0) {
      set_err_off(out_err_offset, cursor);
      rc = PRISM_ERR_OUT_OF_MEMORY;
      goto cleanup;
    }
    if (ins == 0) {
      set_err_off(out_err_offset, cursor);
      rc = PRISM_ERR_INVALID_VALUE;
      goto cleanup;
    }
    cursor += 4;
  }
  if ((remove_count & 1) != 0) {
    if ((rc = check_zero_i32_field(bytes, cursor, out_err_offset)) != PRISM_OK) {
      goto cleanup;
    }
    cursor += 4;
  }

  for (int32_t i = 0; i < upsert_count; i++) {
    int32_t rec_off = cursor;
    if ((int64_t)rec_off + (int64_t)PRISM_IMAGE_UPSERT_HEADER_BYTES > (int64_t)total_bytes) {
      set_err_off(out_err_offset, total_bytes);
      rc = PRISM_ERR_TRUNCATED_PAYLOAD;
      goto cleanup;
    }
    int32_t image_id = read_i32_le(bytes + rec_off + 0);
    if (image_id < PRISM_IMAGE_WIRE_ID_MIN ||
        wire_i32_set_contains(&seen_removed, image_id)) {
      set_err_off(out_err_offset, rec_off);
      rc = PRISM_ERR_INVALID_VALUE;
      goto cleanup;
    }
    int ins_u = wire_i32_set_insert(&seen_upserts, image_id);
    if (ins_u < 0) {
      set_err_off(out_err_offset, rec_off);
      rc = PRISM_ERR_OUT_OF_MEMORY;
      goto cleanup;
    }
    if (ins_u == 0) {
      set_err_off(out_err_offset, rec_off);
      rc = PRISM_ERR_INVALID_VALUE;
      goto cleanup;
    }

    int32_t source_kind = read_i32_le(bytes + rec_off + 4);
    if (source_kind < PRISM_IMAGE_SOURCE_MIN || source_kind > PRISM_IMAGE_SOURCE_MAX) {
      set_err_off(out_err_offset, rec_off + 4);
      rc = PRISM_ERR_INVALID_ENUM_TAG;
      goto cleanup;
    }
    int32_t width = read_i32_le(bytes + rec_off + 8);
    int32_t height = read_i32_le(bytes + rec_off + 12);
    int32_t stride = read_i32_le(bytes + rec_off + 16);
    int32_t payload_len = read_i32_le(bytes + rec_off + 20);
    if (payload_len < 0) {
      set_err_off(out_err_offset, rec_off + 20);
      rc = PRISM_ERR_NEGATIVE_COUNT;
      goto cleanup;
    }
    if (payload_len > PRISM_IMAGE_MAX_PAYLOAD_BYTES) {
      set_err_off(out_err_offset, rec_off + 20);
      rc = PRISM_ERR_INVALID_VALUE;
      goto cleanup;
    }
    if ((rc = check_zero_i32_field(bytes, rec_off + 24, out_err_offset)) != PRISM_OK) {
      goto cleanup;
    }
    if ((rc = check_zero_i32_field(bytes, rec_off + 28, out_err_offset)) != PRISM_OK) {
      goto cleanup;
    }

    int64_t raw_rec64 = (int64_t)PRISM_IMAGE_UPSERT_HEADER_BYTES + (int64_t)payload_len;
    int64_t aligned_rec64 = ((raw_rec64 + 7LL) / 8LL) * 8LL;
    if ((int64_t)rec_off + aligned_rec64 > (int64_t)total_bytes) {
      set_err_off(out_err_offset, total_bytes);
      rc = PRISM_ERR_TRUNCATED_PAYLOAD;
      goto cleanup;
    }
    int32_t payload_off = rec_off + PRISM_IMAGE_UPSERT_HEADER_BYTES;
    int32_t rec_end = rec_off + (int32_t)aligned_rec64;

    if (source_kind == PRISM_IMAGE_SOURCE_RGBA8) {
      if (width < 1 || width > PRISM_IMAGE_MAX_DIMENSION) {
        set_err_off(out_err_offset, rec_off + 8);
        rc = PRISM_ERR_INVALID_VALUE;
        goto cleanup;
      }
      if (height < 1 || height > PRISM_IMAGE_MAX_DIMENSION) {
        set_err_off(out_err_offset, rec_off + 12);
        rc = PRISM_ERR_INVALID_VALUE;
        goto cleanup;
      }
      int64_t row_bytes64 = (int64_t)width * 4LL;
      int64_t tight_total64 = row_bytes64 * (int64_t)height;
      if (tight_total64 <= 0LL || tight_total64 > (int64_t)PRISM_IMAGE_MAX_PAYLOAD_BYTES) {
        set_err_off(out_err_offset, rec_off + 8);
        rc = PRISM_ERR_INVALID_VALUE;
        goto cleanup;
      }
      int64_t stride64 = (int64_t)stride;
      if (stride64 < row_bytes64 || stride64 > (int64_t)PRISM_IMAGE_MAX_PAYLOAD_BYTES) {
        set_err_off(out_err_offset, rec_off + 16);
        rc = PRISM_ERR_INVALID_VALUE;
        goto cleanup;
      }
      int64_t min_bytes64 = ((int64_t)height - 1LL) * stride64 + row_bytes64;
      if (min_bytes64 <= 0LL || min_bytes64 > (int64_t)PRISM_IMAGE_MAX_PAYLOAD_BYTES) {
        set_err_off(out_err_offset, rec_off + 16);
        rc = PRISM_ERR_INVALID_VALUE;
        goto cleanup;
      }
      if ((int64_t)payload_len < min_bytes64) {
        set_err_off(out_err_offset, rec_off + 20);
        rc = PRISM_ERR_INVALID_VALUE;
        goto cleanup;
      }
    } else if (source_kind == PRISM_IMAGE_SOURCE_ENCODED_BYTES) {
      if (width != 0) {
        set_err_off(out_err_offset, rec_off + 8);
        rc = PRISM_ERR_INVALID_VALUE;
        goto cleanup;
      }
      if (height != 0) {
        set_err_off(out_err_offset, rec_off + 12);
        rc = PRISM_ERR_INVALID_VALUE;
        goto cleanup;
      }
      if (stride != 0) {
        set_err_off(out_err_offset, rec_off + 16);
        rc = PRISM_ERR_INVALID_VALUE;
        goto cleanup;
      }
      if (payload_len < 1) {
        set_err_off(out_err_offset, rec_off + 20);
        rc = PRISM_ERR_INVALID_VALUE;
        goto cleanup;
      }
    } else {
      /* PRISM_IMAGE_SOURCE_FILE_PATH */
      if (width != 0) {
        set_err_off(out_err_offset, rec_off + 8);
        rc = PRISM_ERR_INVALID_VALUE;
        goto cleanup;
      }
      if (height != 0) {
        set_err_off(out_err_offset, rec_off + 12);
        rc = PRISM_ERR_INVALID_VALUE;
        goto cleanup;
      }
      if (stride != 0) {
        set_err_off(out_err_offset, rec_off + 16);
        rc = PRISM_ERR_INVALID_VALUE;
        goto cleanup;
      }
      if (payload_len < 2 || (payload_len & 1) != 0) {
        set_err_off(out_err_offset, rec_off + 20);
        rc = PRISM_ERR_INVALID_VALUE;
        goto cleanup;
      }
      int32_t u16_len = payload_len / 2;
      if (u16_len > PRISM_IMAGE_MAX_PATH_UTF16_LEN) {
        set_err_off(out_err_offset, rec_off + 20);
        rc = PRISM_ERR_INVALID_VALUE;
        goto cleanup;
      }
      for (int32_t u = 0; u < u16_len; u++) {
        int32_t off = payload_off + u * 2;
        if (bytes[off] == 0U && bytes[off + 1] == 0U) {
          set_err_off(out_err_offset, off);
          rc = PRISM_ERR_INVALID_VALUE;
          goto cleanup;
        }
      }
    }

    for (int32_t p = payload_off + payload_len; p < rec_end; p++) {
      if (bytes[p] != 0U) {
        set_err_off(out_err_offset, p);
        rc = PRISM_ERR_NON_ZERO_PADDING;
        goto cleanup;
      }
    }
    cursor = rec_end;
  }

  if (cursor != total_bytes) {
    set_err_off(out_err_offset, cursor);
    rc = PRISM_ERR_TRAILING_BYTES;
    goto cleanup;
  }

  out_view->raw_bytes = bytes;
  out_view->raw_len = len;
  out_view->seq = seq;
  out_view->flags = flags;
  out_view->remove_count = remove_count;
  out_view->upsert_count = upsert_count;
  out_view->upserts_offset = (int32_t)upserts_off64;

cleanup:
  wire_i32_set_destroy(&seen_removed);
  wire_i32_set_destroy(&seen_upserts);
  return rc;
}

int32_t prism_image_update_removed_id(
    const prism_image_update_view_t *view,
    int32_t index) {
  if (view == NULL || view->raw_bytes == NULL ||
      index < 0 || index >= view->remove_count) {
    return 0;
  }
  return read_i32_le(
      view->raw_bytes + (size_t)PRISM_IMAGE_UPDATE_HEADER_BYTES + (size_t)index * 4U);
}

void prism_image_upsert_cursor_init(
    prism_image_upsert_cursor_t *cursor,
    const prism_image_update_view_t *view) {
  if (cursor == NULL) {
    return;
  }
  memset(cursor, 0, sizeof(*cursor));
  if (view == NULL || view->raw_bytes == NULL) {
    return;
  }
  cursor->raw_bytes = view->raw_bytes;
  cursor->total_bytes = (int32_t)view->raw_len;
  cursor->upsert_count = view->upsert_count;
  cursor->index = 0;
  cursor->offset = view->upserts_offset;
}

int32_t prism_image_upsert_next(
    prism_image_upsert_cursor_t *cursor,
    prism_image_upsert_record_view_t *out_rec) {
  if (cursor == NULL || out_rec == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (cursor->raw_bytes == NULL || cursor->index >= cursor->upsert_count) {
    return 0;
  }
  int32_t off = cursor->offset;
  if (off < 0 ||
      (int64_t)off + (int64_t)PRISM_IMAGE_UPSERT_HEADER_BYTES > (int64_t)cursor->total_bytes) {
    return PRISM_ERR_TRUNCATED_PAYLOAD;
  }
  memset(out_rec, 0, sizeof(*out_rec));
  out_rec->image_id = read_i32_le(cursor->raw_bytes + off + 0);
  out_rec->source_kind = read_i32_le(cursor->raw_bytes + off + 4);
  out_rec->width = read_i32_le(cursor->raw_bytes + off + 8);
  out_rec->height = read_i32_le(cursor->raw_bytes + off + 12);
  out_rec->stride = read_i32_le(cursor->raw_bytes + off + 16);
  out_rec->payload_len = read_i32_le(cursor->raw_bytes + off + 20);

  int32_t aligned = prism_image_upsert_record_aligned_bytes(out_rec->payload_len);
  if (aligned < PRISM_IMAGE_UPSERT_HEADER_BYTES ||
      (int64_t)off + (int64_t)aligned > (int64_t)cursor->total_bytes) {
    return PRISM_ERR_TRUNCATED_PAYLOAD;
  }
  out_rec->payload_bytes =
      (out_rec->payload_len > 0)
          ? (cursor->raw_bytes + (size_t)off + (size_t)PRISM_IMAGE_UPSERT_HEADER_BYTES)
          : NULL;
  cursor->offset = off + aligned;
  cursor->index += 1;
  return 1;
}

/* ---- Downlink NativeSlotUpdate ("PRMS" v1) wire decoder & zero-copy views ---- */

int32_t prism_native_slot_update_upserts_offset(int32_t remove_count) {
  int64_t rc = (remove_count < 0) ? 0LL : (int64_t)remove_count;
  int64_t pad = ((rc & 1LL) != 0LL) ? 4LL : 0LL;
  int64_t off = (int64_t)PRISM_NATIVE_SLOT_UPDATE_HEADER_BYTES + rc * 4LL + pad;
  if (off > (int64_t)INT32_MAX) {
    return -1;
  }
  return (int32_t)off;
}

int32_t prism_decode_native_slot_update(
    const uint8_t *bytes,
    size_t len,
    prism_native_slot_update_view_t *out_view,
    int32_t *out_err_offset) {
  if (bytes == NULL || out_view == NULL) {
    set_err_off(out_err_offset, 0);
    return PRISM_ERR_INVALID_ARG;
  }
  memset(out_view, 0, sizeof(*out_view));
  if (len < (size_t)PRISM_NATIVE_SLOT_UPDATE_HEADER_BYTES) {
    set_err_off(out_err_offset, 0);
    return PRISM_ERR_TRUNCATED_HEADER;
  }
  uint32_t magic = read_u32_le(bytes + 0);
  if (magic != PRISM_NATIVE_SLOT_UPDATE_MAGIC) {
    set_err_off(out_err_offset, 0);
    return PRISM_ERR_INVALID_MAGIC;
  }
  int32_t version = read_i32_le(bytes + 4);
  if (version != PRISM_PROTOCOL_VERSION) {
    set_err_off(out_err_offset, 4);
    return PRISM_ERR_UNSUPPORTED_VERSION;
  }
  if (len > (size_t)INT32_MAX) {
    set_err_off(out_err_offset, 8);
    return PRISM_ERR_INVALID_VALUE;
  }
  if ((len % (size_t)PRISM_WIRE_ALIGNMENT) != 0) {
    set_err_off(out_err_offset, (int32_t)len);
    return PRISM_ERR_UNALIGNED_LENGTH;
  }
  int32_t total_bytes = read_i32_le(bytes + 8);
  if (total_bytes < PRISM_NATIVE_SLOT_UPDATE_HEADER_BYTES) {
    set_err_off(out_err_offset, 8);
    return PRISM_ERR_LENGTH_MISMATCH;
  }
  if ((total_bytes % PRISM_WIRE_ALIGNMENT) != 0) {
    set_err_off(out_err_offset, 8);
    return PRISM_ERR_UNALIGNED_LENGTH;
  }
  if (len < (size_t)total_bytes) {
    set_err_off(out_err_offset, (int32_t)len);
    return PRISM_ERR_TRUNCATED_PAYLOAD;
  }
  if (len > (size_t)total_bytes) {
    set_err_off(out_err_offset, total_bytes);
    return PRISM_ERR_TRAILING_BYTES;
  }
  int32_t seq = read_i32_le(bytes + 12);
  if (seq < 0) {
    set_err_off(out_err_offset, 12);
    return PRISM_ERR_NEGATIVE_COUNT;
  }
  int32_t flags = read_i32_le(bytes + 16);
  if ((flags & ~PRISM_NATIVE_SLOT_UPDATE_FLAGS_VALID_MASK) != 0) {
    set_err_off(out_err_offset, 16);
    return PRISM_ERR_INVALID_FLAGS;
  }
  int32_t remove_count = read_i32_le(bytes + 20);
  if (remove_count < 0) {
    set_err_off(out_err_offset, 20);
    return PRISM_ERR_NEGATIVE_COUNT;
  }
  int32_t upsert_count = read_i32_le(bytes + 24);
  if (upsert_count < 0) {
    set_err_off(out_err_offset, 24);
    return PRISM_ERR_NEGATIVE_COUNT;
  }
  int32_t rc = check_zero_i32_field(bytes, 28, out_err_offset);
  if (rc != PRISM_OK) {
    return rc;
  }

  int64_t remove_pad64 = (remove_count & 1) ? 4LL : 0LL;
  int64_t upserts_off64 =
      (int64_t)PRISM_NATIVE_SLOT_UPDATE_HEADER_BYTES + (int64_t)remove_count * 4LL + remove_pad64;
  int64_t expected_total64 =
      upserts_off64 + (int64_t)upsert_count * (int64_t)PRISM_NATIVE_SLOT_RECORD_BYTES;
  if (expected_total64 > (int64_t)total_bytes) {
    set_err_off(out_err_offset, total_bytes);
    return PRISM_ERR_TRUNCATED_PAYLOAD;
  }
  if (expected_total64 < (int64_t)total_bytes) {
    set_err_off(out_err_offset, (int32_t)expected_total64);
    return PRISM_ERR_TRAILING_BYTES;
  }

  wire_i32_set_t seen_removed;
  wire_i32_set_t seen_upserts;
  wire_i32_set_init(&seen_removed);
  wire_i32_set_init(&seen_upserts);

  int32_t cursor = PRISM_NATIVE_SLOT_UPDATE_HEADER_BYTES;
  for (int32_t i = 0; i < remove_count; i++) {
    int32_t rid = read_i32_le(bytes + cursor);
    if (rid < PRISM_NATIVE_SLOT_ID_MIN) {
      set_err_off(out_err_offset, cursor);
      rc = PRISM_ERR_INVALID_VALUE;
      goto cleanup;
    }
    int ins = wire_i32_set_insert(&seen_removed, rid);
    if (ins < 0) {
      set_err_off(out_err_offset, cursor);
      rc = PRISM_ERR_OUT_OF_MEMORY;
      goto cleanup;
    }
    if (ins == 0) {
      set_err_off(out_err_offset, cursor);
      rc = PRISM_ERR_INVALID_VALUE;
      goto cleanup;
    }
    cursor += 4;
  }
  if ((remove_count & 1) != 0) {
    if ((rc = check_zero_i32_field(bytes, cursor, out_err_offset)) != PRISM_OK) {
      goto cleanup;
    }
    cursor += 4;
  }

  for (int32_t i = 0; i < upsert_count; i++) {
    int32_t rec_off = cursor;
    int32_t slot_id = read_i32_le(bytes + rec_off + 0);
    if (slot_id < PRISM_NATIVE_SLOT_ID_MIN ||
        wire_i32_set_contains(&seen_removed, slot_id)) {
      set_err_off(out_err_offset, rec_off);
      rc = PRISM_ERR_INVALID_VALUE;
      goto cleanup;
    }
    int ins_u = wire_i32_set_insert(&seen_upserts, slot_id);
    if (ins_u < 0) {
      set_err_off(out_err_offset, rec_off);
      rc = PRISM_ERR_OUT_OF_MEMORY;
      goto cleanup;
    }
    if (ins_u == 0) {
      set_err_off(out_err_offset, rec_off);
      rc = PRISM_ERR_INVALID_VALUE;
      goto cleanup;
    }
    int32_t kind = read_i32_le(bytes + rec_off + 4);
    if (kind < PRISM_NATIVE_SLOT_KIND_MIN || kind > PRISM_NATIVE_SLOT_KIND_MAX) {
      set_err_off(out_err_offset, rec_off + 4);
      rc = PRISM_ERR_INVALID_ENUM_TAG;
      goto cleanup;
    }
    int32_t rec_flags = read_i32_le(bytes + rec_off + 12);
    if ((rec_flags & ~PRISM_NATIVE_SLOT_FLAGS_VALID_MASK) != 0) {
      set_err_off(out_err_offset, rec_off + 12);
      rc = PRISM_ERR_INVALID_FLAGS;
      goto cleanup;
    }
    if ((rc = check_zero_i32_field(bytes, rec_off + 16, out_err_offset)) != PRISM_OK ||
        (rc = check_zero_i32_field(bytes, rec_off + 20, out_err_offset)) != PRISM_OK) {
      goto cleanup;
    }
    double x = read_f64_le(bytes + rec_off + 24);
    if (!isfinite(x)) {
      set_err_off(out_err_offset, rec_off + 24);
      rc = PRISM_ERR_NON_FINITE_FLOAT;
      goto cleanup;
    }
    double y = read_f64_le(bytes + rec_off + 32);
    if (!isfinite(y)) {
      set_err_off(out_err_offset, rec_off + 32);
      rc = PRISM_ERR_NON_FINITE_FLOAT;
      goto cleanup;
    }
    double width = read_f64_le(bytes + rec_off + 40);
    if (!isfinite(width)) {
      set_err_off(out_err_offset, rec_off + 40);
      rc = PRISM_ERR_NON_FINITE_FLOAT;
      goto cleanup;
    }
    if (width < 0.0) {
      set_err_off(out_err_offset, rec_off + 40);
      rc = PRISM_ERR_INVALID_VALUE;
      goto cleanup;
    }
    double height = read_f64_le(bytes + rec_off + 48);
    if (!isfinite(height)) {
      set_err_off(out_err_offset, rec_off + 48);
      rc = PRISM_ERR_NON_FINITE_FLOAT;
      goto cleanup;
    }
    if (height < 0.0) {
      set_err_off(out_err_offset, rec_off + 48);
      rc = PRISM_ERR_INVALID_VALUE;
      goto cleanup;
    }
    double clip_x = read_f64_le(bytes + rec_off + 56);
    if (!isfinite(clip_x)) {
      set_err_off(out_err_offset, rec_off + 56);
      rc = PRISM_ERR_NON_FINITE_FLOAT;
      goto cleanup;
    }
    double clip_y = read_f64_le(bytes + rec_off + 64);
    if (!isfinite(clip_y)) {
      set_err_off(out_err_offset, rec_off + 64);
      rc = PRISM_ERR_NON_FINITE_FLOAT;
      goto cleanup;
    }
    double clip_width = read_f64_le(bytes + rec_off + 72);
    if (!isfinite(clip_width)) {
      set_err_off(out_err_offset, rec_off + 72);
      rc = PRISM_ERR_NON_FINITE_FLOAT;
      goto cleanup;
    }
    if (clip_width < 0.0) {
      set_err_off(out_err_offset, rec_off + 72);
      rc = PRISM_ERR_INVALID_VALUE;
      goto cleanup;
    }
    double clip_height = read_f64_le(bytes + rec_off + 80);
    if (!isfinite(clip_height)) {
      set_err_off(out_err_offset, rec_off + 80);
      rc = PRISM_ERR_NON_FINITE_FLOAT;
      goto cleanup;
    }
    if (clip_height < 0.0) {
      set_err_off(out_err_offset, rec_off + 80);
      rc = PRISM_ERR_INVALID_VALUE;
      goto cleanup;
    }
    double corner_radius = read_f64_le(bytes + rec_off + 88);
    if (!isfinite(corner_radius)) {
      set_err_off(out_err_offset, rec_off + 88);
      rc = PRISM_ERR_NON_FINITE_FLOAT;
      goto cleanup;
    }
    if (corner_radius < 0.0) {
      set_err_off(out_err_offset, rec_off + 88);
      rc = PRISM_ERR_INVALID_VALUE;
      goto cleanup;
    }
    if ((rec_flags & PRISM_NATIVE_SLOT_FLAG_HAS_CLIP) == 0) {
      if (clip_x != 0.0) {
        set_err_off(out_err_offset, rec_off + 56);
        rc = PRISM_ERR_INVALID_VALUE;
        goto cleanup;
      }
      if (clip_y != 0.0) {
        set_err_off(out_err_offset, rec_off + 64);
        rc = PRISM_ERR_INVALID_VALUE;
        goto cleanup;
      }
      if (clip_width != 0.0) {
        set_err_off(out_err_offset, rec_off + 72);
        rc = PRISM_ERR_INVALID_VALUE;
        goto cleanup;
      }
      if (clip_height != 0.0) {
        set_err_off(out_err_offset, rec_off + 80);
        rc = PRISM_ERR_INVALID_VALUE;
        goto cleanup;
      }
    }
    cursor = rec_off + PRISM_NATIVE_SLOT_RECORD_BYTES;
  }

  if (cursor != total_bytes) {
    set_err_off(out_err_offset, cursor);
    rc = PRISM_ERR_TRAILING_BYTES;
    goto cleanup;
  }

  out_view->raw_bytes = bytes;
  out_view->raw_len = len;
  out_view->seq = seq;
  out_view->flags = flags;
  out_view->remove_count = remove_count;
  out_view->upsert_count = upsert_count;
  out_view->upserts_offset = (int32_t)upserts_off64;

cleanup:
  wire_i32_set_destroy(&seen_removed);
  wire_i32_set_destroy(&seen_upserts);
  return rc;
}

int32_t prism_native_slot_update_removed_id(
    const prism_native_slot_update_view_t *view,
    int32_t index) {
  if (view == NULL || view->raw_bytes == NULL ||
      index < 0 || index >= view->remove_count) {
    return 0;
  }
  return read_i32_le(
      view->raw_bytes + (size_t)PRISM_NATIVE_SLOT_UPDATE_HEADER_BYTES + (size_t)index * 4U);
}

void prism_native_slot_upsert_cursor_init(
    prism_native_slot_upsert_cursor_t *cursor,
    const prism_native_slot_update_view_t *view) {
  if (cursor == NULL) {
    return;
  }
  memset(cursor, 0, sizeof(*cursor));
  if (view == NULL || view->raw_bytes == NULL) {
    return;
  }
  cursor->raw_bytes = view->raw_bytes;
  cursor->total_bytes = (int32_t)view->raw_len;
  cursor->upsert_count = view->upsert_count;
  cursor->index = 0;
  cursor->offset = view->upserts_offset;
}

int32_t prism_native_slot_upsert_next(
    prism_native_slot_upsert_cursor_t *cursor,
    prism_native_slot_record_view_t *out_rec) {
  if (cursor == NULL || out_rec == NULL) {
    return PRISM_ERR_INVALID_ARG;
  }
  if (cursor->raw_bytes == NULL || cursor->index >= cursor->upsert_count) {
    return 0;
  }
  int32_t off = cursor->offset;
  if (off < 0 ||
      (int64_t)off + (int64_t)PRISM_NATIVE_SLOT_RECORD_BYTES > (int64_t)cursor->total_bytes) {
    return PRISM_ERR_TRUNCATED_PAYLOAD;
  }
  memset(out_rec, 0, sizeof(*out_rec));
  out_rec->slot_id = read_i32_le(cursor->raw_bytes + off + 0);
  out_rec->kind = read_i32_le(cursor->raw_bytes + off + 4);
  out_rec->z_order = read_i32_le(cursor->raw_bytes + off + 8);
  out_rec->flags = read_i32_le(cursor->raw_bytes + off + 12);
  out_rec->bounds.x = read_f64_le(cursor->raw_bytes + off + 24);
  out_rec->bounds.y = read_f64_le(cursor->raw_bytes + off + 32);
  out_rec->bounds.width = read_f64_le(cursor->raw_bytes + off + 40);
  out_rec->bounds.height = read_f64_le(cursor->raw_bytes + off + 48);
  out_rec->clip_rect.x = read_f64_le(cursor->raw_bytes + off + 56);
  out_rec->clip_rect.y = read_f64_le(cursor->raw_bytes + off + 64);
  out_rec->clip_rect.width = read_f64_le(cursor->raw_bytes + off + 72);
  out_rec->clip_rect.height = read_f64_le(cursor->raw_bytes + off + 80);
  out_rec->corner_radius = read_f64_le(cursor->raw_bytes + off + 88);
  cursor->offset = off + PRISM_NATIVE_SLOT_RECORD_BYTES;
  cursor->index += 1;
  return 1;
}
