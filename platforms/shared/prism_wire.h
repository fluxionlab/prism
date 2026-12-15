#ifndef PRISM_WIRE_H
#define PRISM_WIRE_H

#include <stddef.h>
#include <stdint.h>

#include "../../src/spine_native/spine_abi.h"

#ifdef __cplusplus
extern "C" {
#endif

/* Prism wire constants matching src/wire/types.mbt */
#define PRISM_WIRE_ALIGNMENT 8
#define PRISM_PROTOCOL_VERSION 1

#define PRISM_HOST_EVENT_MAGIC 0x454D5250U
#define PRISM_HOST_EVENT_BYTES 56
#define PRISM_HOST_EVENT_WHEEL_BYTES 64
#define PRISM_HOST_EVENT_MAX_UTF16_LEN 1048576

#define PRISM_FRAME_COMMIT_MAGIC 0x464D5250U
#define PRISM_FRAME_COMMIT_HEADER_BYTES 40

#define PRISM_SHAPED_TEXT_ID_MIN 1
#define PRISM_SHAPED_TEXT_ID_MAX 2147483647

#define PRISM_FRAME_FLAG_IS_NOOP 1
#define PRISM_FRAME_FLAG_HAS_DAMAGE 2
#define PRISM_FRAME_FLAG_HAS_OPS 4

#define PRISM_MODIFIER_SHIFT 1
#define PRISM_MODIFIER_CTRL 2
#define PRISM_MODIFIER_ALT 4
#define PRISM_MODIFIER_META 8
#define PRISM_MODIFIERS_VALID_MASK 15

#define PRISM_EVENT_TAG_POINTER_MOVE 1
#define PRISM_EVENT_TAG_POINTER_DOWN 2
#define PRISM_EVENT_TAG_POINTER_UP 3
#define PRISM_EVENT_TAG_POINTER_LEAVE_VIEWPORT 4
#define PRISM_EVENT_TAG_RESIZE 5
#define PRISM_EVENT_TAG_CLOSE 6
#define PRISM_EVENT_TAG_TRIGGER_CLEAR_LAST_NODE 7
#define PRISM_EVENT_TAG_TRIGGER_VISUAL_ONLY_UPDATE 8
#define PRISM_EVENT_TAG_IDLE_TICK 9
#define PRISM_EVENT_TAG_SURFACE_LOST 10
#define PRISM_EVENT_TAG_PROBE_STEP 11
#define PRISM_EVENT_TAG_POINTER_WHEEL 12
#define PRISM_EVENT_TAG_POINTER_CANCEL 13
#define PRISM_EVENT_TAG_CARET_BLINK_TICK 14
#define PRISM_EVENT_TAG_KEY_EVENT 15
#define PRISM_EVENT_TAG_IME_SET_MARKED_TEXT 16
#define PRISM_EVENT_TAG_IME_UPDATE_COMPOSITION 17
#define PRISM_EVENT_TAG_IME_UNMARK_TEXT 18
#define PRISM_EVENT_TAG_IME_CANCEL_COMPOSITION 19
#define PRISM_EVENT_TAG_IME_INSERT_TEXT 20
#define PRISM_EVENT_TAG_WORKSPACE_ACTION 21
#define PRISM_EVENT_TAG_CLIPBOARD_PASTE 22

#define PRISM_PROBE_STEP_MIN 1
#define PRISM_PROBE_STEP_MAX 5

#define PRISM_KEY_KIND_DOWN 0
#define PRISM_KEY_KIND_REPEAT 1
#define PRISM_KEY_KIND_UP 2

#define PRISM_KEY_CODE_CHAR 0
#define PRISM_KEY_CODE_TAB 1
#define PRISM_KEY_CODE_ENTER 2
#define PRISM_KEY_CODE_ESCAPE 3
#define PRISM_KEY_CODE_SPACE 4
#define PRISM_KEY_CODE_BACKSPACE 5
#define PRISM_KEY_CODE_DELETE 6
#define PRISM_KEY_CODE_ARROW_UP 7
#define PRISM_KEY_CODE_ARROW_DOWN 8
#define PRISM_KEY_CODE_ARROW_LEFT 9
#define PRISM_KEY_CODE_ARROW_RIGHT 10
#define PRISM_KEY_CODE_HOME 11
#define PRISM_KEY_CODE_END 12
#define PRISM_KEY_CODE_PAGE_UP 13
#define PRISM_KEY_CODE_PAGE_DOWN 14
#define PRISM_KEY_CODE_F 15
#define PRISM_KEY_CODE_NAMED 16

#define PRISM_IME_NO_REPLACEMENT (-1)

#define PRISM_WORKSPACE_ACTION_REORDER_ROWS 1
#define PRISM_WORKSPACE_ACTION_OPEN_MODAL 2
#define PRISM_WORKSPACE_ACTION_CLOSE_MODAL 3
#define PRISM_WORKSPACE_ACTION_TOGGLE_TREE_NODE 4
#define PRISM_WORKSPACE_ACTION_SCROLL_TABLE_TO_ROW 5
#define PRISM_WORKSPACE_ACTION_FOCUS_EDITOR 6
#define PRISM_WORKSPACE_ACTION_RESET_SPLIT 7
#define PRISM_WORKSPACE_ACTION_OPEN_CONTEXT_MENU 8
#define PRISM_WORKSPACE_ACTION_MIN 1
#define PRISM_WORKSPACE_ACTION_MAX 8

#define PRISM_MOUSE_BUTTON_NONE 0
#define PRISM_MOUSE_BUTTON_LEFT 1
#define PRISM_MOUSE_BUTTON_RIGHT 2
#define PRISM_MOUSE_BUTTON_MIDDLE 3
#define PRISM_MOUSE_BUTTON_BACK 4
#define PRISM_MOUSE_BUTTON_FORWARD 5

#define PRISM_CURSOR_ARROW 0
#define PRISM_CURSOR_POINTING_HAND 1
#define PRISM_CURSOR_IBEAM 2
#define PRISM_CURSOR_RESIZE_EW 3
#define PRISM_CURSOR_RESIZE_NS 4

/* Embedded @locus display_list wire constants matching wire_types.mbt */
#define PRISM_LOCUS_WIRE_MAGIC 0x5344434CU
#define PRISM_LOCUS_WIRE_VERSION 1
#define PRISM_LOCUS_HEADER_BYTES 24
#define PRISM_LOCUS_RECT_BYTES 32
#define PRISM_LOCUS_FLAG_PIXEL_SNAPPED 1

#define PRISM_LOCUS_OP_PUSH_TRANSFORM 1
#define PRISM_LOCUS_OP_POP_TRANSFORM 2
#define PRISM_LOCUS_OP_PUSH_CLIP_RECT 3
#define PRISM_LOCUS_OP_PUSH_CLIP_ROUNDED_RECT 4
#define PRISM_LOCUS_OP_PUSH_CLIP_PATH 5
#define PRISM_LOCUS_OP_POP_CLIP 6
#define PRISM_LOCUS_OP_PUSH_OPACITY_LAYER 7
#define PRISM_LOCUS_OP_POP_OPACITY_LAYER 8
#define PRISM_LOCUS_OP_DRAW_RECT_FILL 9
#define PRISM_LOCUS_OP_DRAW_RECT_STROKE 10
#define PRISM_LOCUS_OP_DRAW_ROUNDED_RECT_FILL 11
#define PRISM_LOCUS_OP_DRAW_ROUNDED_RECT_STROKE 12
#define PRISM_LOCUS_OP_DRAW_BOX_SHADOW 13
#define PRISM_LOCUS_OP_DRAW_PATH_FILL 14
#define PRISM_LOCUS_OP_DRAW_PATH_STROKE 15
#define PRISM_LOCUS_OP_DRAW_TEXT_RUN 16
#define PRISM_LOCUS_OP_DRAW_IMAGE 17

#define PRISM_PAINT_NONE 0
#define PRISM_PAINT_SOLID 1
#define PRISM_PAINT_LINEAR_GRADIENT 2
#define PRISM_PAINT_RADIAL_GRADIENT 3

typedef struct prism_vec2 {
  double x;
  double y;
} prism_vec2_t;

typedef struct prism_rect {
  double x;
  double y;
  double width;
  double height;
} prism_rect_t;

typedef struct prism_corner_radii {
  prism_vec2_t top_left;
  prism_vec2_t top_right;
  prism_vec2_t bottom_right;
  prism_vec2_t bottom_left;
} prism_corner_radii_t;

typedef struct prism_rounded_rect {
  prism_rect_t rect;
  prism_corner_radii_t radii;
} prism_rounded_rect_t;

typedef struct prism_transform2d {
  double a;
  double b;
  double c;
  double d;
  double e;
  double f;
} prism_transform2d_t;

typedef struct prism_color {
  double r;
  double g;
  double b;
  double a;
} prism_color_t;

typedef struct prism_host_event {
  int32_t tag;
  int32_t pointer_id;   /* also key_kind / sub_sel_start / cursor_pos / rep_start / action */
  int32_t button;       /* also key_code_tag / sub_sel_len / rep_len / arg0 */
  int32_t click_count;  /* also key_arg / rep_start (marked) / arg1 */
  int32_t modifiers;    /* also rep_len (marked) */
  double f0;            /* x or width */
  double f1;            /* y or height */
  double f2;            /* scale_factor or delta_x */
  double f3;            /* delta_y (PointerWheel) */
  const uint16_t *text_utf16;         /* borrowed UTF-16 input for encode */
  const uint8_t *text_utf16_le_bytes; /* borrowed UTF-16 LE view from decode */
  int32_t text_utf16_len;
} prism_host_event_t;

/* Convenience HostEvent constructors */
prism_host_event_t prism_event_pointer_move(int32_t pointer_id, double x, double y, int32_t modifiers);
prism_host_event_t prism_event_pointer_down(int32_t pointer_id, double x, double y, int32_t button, int32_t click_count, int32_t modifiers);
prism_host_event_t prism_event_pointer_up(int32_t pointer_id, double x, double y, int32_t button, int32_t click_count, int32_t modifiers);
prism_host_event_t prism_event_pointer_leave_viewport(int32_t pointer_id);
prism_host_event_t prism_event_resize(double width, double height, double scale_factor);
prism_host_event_t prism_event_close(void);
prism_host_event_t prism_event_clear_last_node(void);
prism_host_event_t prism_event_visual_only_update(void);
prism_host_event_t prism_event_idle_tick(void);
prism_host_event_t prism_event_surface_lost(void);
prism_host_event_t prism_event_probe_step(int32_t step);
prism_host_event_t prism_event_pointer_wheel(int32_t pointer_id, double x, double y, double delta_x, double delta_y, int32_t modifiers);
prism_host_event_t prism_event_pointer_cancel(int32_t pointer_id);
prism_host_event_t prism_event_caret_blink_tick(void);
prism_host_event_t prism_event_key(int32_t key_kind, int32_t key_code_tag, int32_t key_arg, int32_t modifiers, const uint16_t *text_utf16, int32_t text_utf16_len);
prism_host_event_t prism_event_ime_set_marked_text(const uint16_t *text_utf16, int32_t text_utf16_len, int32_t sub_sel_start, int32_t sub_sel_len, int32_t rep_start, int32_t rep_len);
prism_host_event_t prism_event_ime_update_composition(const uint16_t *text_utf16, int32_t text_utf16_len, int32_t cursor_pos);
prism_host_event_t prism_event_ime_unmark_text(void);
prism_host_event_t prism_event_ime_cancel_composition(void);
prism_host_event_t prism_event_ime_insert_text(const uint16_t *text_utf16, int32_t text_utf16_len, int32_t rep_start, int32_t rep_len);
prism_host_event_t prism_event_workspace_action(int32_t action, int32_t arg0, int32_t arg1);
prism_host_event_t prism_event_clipboard_paste(const uint16_t *text_utf16, int32_t text_utf16_len);

/* Computes aligned wire size for a variable-length UTF-16 HostEvent packet. */
int32_t prism_host_event_aligned_bytes(int32_t utf16_len);

/* Computes required encoded buffer size for any HostEvent (tags 1..22). */
int32_t prism_host_event_encoded_size(
    const prism_host_event_t *ev,
    size_t *out_size);

/* Encodes any HostEvent (fixed 56B, 64B wheel, or variable UTF-16 LE). */
int32_t prism_encode_host_event_ex(
    const prism_host_event_t *ev,
    uint8_t *out_buf,
    size_t out_cap,
    size_t *out_written);

/* Encodes a fixed 56-byte HostEvent into a 56-byte little-endian buffer. */
int32_t prism_encode_host_event(
    const prism_host_event_t *ev,
    uint8_t out_buf[PRISM_HOST_EVENT_BYTES]);

/* Strictly validates and decodes any 8-byte aligned little-endian HostEvent (tags 1..22). */
int32_t prism_decode_host_event(
    const uint8_t *bytes,
    size_t len,
    prism_host_event_t *out_ev,
    int32_t *out_err_offset);

/* Safely copies UTF-16 code units from a decoded or constructed HostEvent. */
int32_t prism_host_event_read_utf16(
    const prism_host_event_t *ev,
    uint16_t *out_units,
    int32_t cap);

/*
 * Validated zero-copy view over a borrowed FrameCommit wire buffer.
 * Lifetime: valid ONLY while the underlying `bytes` buffer stays alive
 * (never retain across callbacks).
 */
typedef struct prism_frame_commit_view {
  const uint8_t *raw_bytes;
  size_t raw_len;
  int32_t frame_seq;
  int32_t flags;
  int32_t cursor_kind;
  int32_t scene_acquired_count;
  int32_t scene_retired_count;
  int32_t display_frame_offset;
  const uint8_t *display_frame_bytes;
  int32_t display_frame_len;
  int32_t damage_count;
  int32_t command_count;
  int32_t display_flags;
} prism_frame_commit_view_t;

static inline int prism_frame_commit_is_noop(const prism_frame_commit_view_t *v) {
  return (v != NULL) && ((v->flags & PRISM_FRAME_FLAG_IS_NOOP) != 0);
}

static inline int prism_frame_commit_has_damage(const prism_frame_commit_view_t *v) {
  return (v != NULL) && ((v->flags & PRISM_FRAME_FLAG_HAS_DAMAGE) != 0);
}

static inline int prism_frame_commit_has_ops(const prism_frame_commit_view_t *v) {
  return (v != NULL) && ((v->flags & PRISM_FRAME_FLAG_HAS_OPS) != 0);
}

/*
 * Strictly validates and decodes a FrameCommit wire buffer, including:
 * - Envelope magic/version/alignment/length/padding
 * - N-01 odd-count 4-byte zero padding before embedded @locus DisplayFrame
 * - Positive 31-bit ShapedTextId validation for all acquired & retired IDs
 * - Full embedded @locus 8-byte aligned DisplayFrame validation & LIFO stack balance
 * - Envelope flags cross-check against embedded DisplayFrame damage/ops counts
 */
int32_t prism_decode_frame_commit(
    const uint8_t *bytes,
    size_t len,
    prism_frame_commit_view_t *out_view,
    int32_t *out_err_offset);

/*
 * Validates an embedded @locus 8-byte aligned DisplayFrame wire buffer directly
 * (including all 17 opcodes, finite floats, padding, alignment, and LIFO stack balance).
 */
int32_t prism_validate_locus_display_frame(
    const uint8_t *bytes,
    size_t len,
    int32_t *out_damage_count,
    int32_t *out_command_count,
    int32_t *out_flags,
    int32_t *out_err_offset);

/* Safe little-endian accessors for validated FrameCommit views */
int32_t prism_frame_commit_acquired_id(const prism_frame_commit_view_t *view, int32_t index);
int32_t prism_frame_commit_retired_id(const prism_frame_commit_view_t *view, int32_t index);
int32_t prism_locus_damage_rect(
    const prism_frame_commit_view_t *view,
    int32_t index,
    prism_rect_t *out_rect);

/* Decoded RenderOp view yielded by prism_locus_next_op */
typedef struct prism_locus_op {
  int32_t opcode;
  int32_t byte_offset;
  int32_t record_bytes;
  /* Geometry / state fields populated according to `opcode` */
  prism_transform2d_t transform;
  prism_rect_t rect;
  prism_rounded_rect_t rounded_rect;
  double opacity;
  int32_t blend_mode;
  /* Paint / stroke summary */
  int32_t paint_kind;
  prism_color_t color;
  double stroke_width;
  double stroke_miter_limit;
  int32_t stroke_cap;
  int32_t stroke_join;
  int32_t stroke_alignment;
  /* Box shadow */
  prism_vec2_t shadow_offset;
  double shadow_blur_radius;
  double shadow_spread_radius;
  int32_t shadow_inset;
  /* Text run */
  int32_t shaped_text_id;
  int32_t has_baseline;
  double baseline;
  int32_t text_decoration;
  int32_t has_decoration_color;
  prism_color_t decoration_color;
  double decoration_thickness;
  /* Image */
  int32_t image_id;
  int32_t image_fit;
  int32_t has_source_rect;
  prism_rect_t source_rect;
  prism_corner_radii_t image_radii;
} prism_locus_op_t;

typedef struct prism_locus_op_cursor {
  const uint8_t *display_bytes;
  int32_t display_len;
  int32_t command_count;
  int32_t index;
  int32_t offset;
} prism_locus_op_cursor_t;

void prism_locus_op_cursor_init(
    prism_locus_op_cursor_t *cursor,
    const prism_frame_commit_view_t *view);

/*
 * Advances cursor and populates `out_op`.
 * Returns 1 if an op was decoded, 0 at end of stream, or negative PRISM_ERR_* on error.
 */
int32_t prism_locus_next_op(
    prism_locus_op_cursor_t *cursor,
    prism_locus_op_t *out_op);

#ifdef __cplusplus
}
#endif

#endif /* PRISM_WIRE_H */
