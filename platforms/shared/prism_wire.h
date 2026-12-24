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
#define PRISM_HOST_EVENT_DRAG_MIN_BYTES 64
#define PRISM_HOST_EVENT_MAX_UTF16_LEN 1048576
#define PRISM_HOST_EVENT_MAX_DRAG_PATHS 4096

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
#define PRISM_EVENT_TAG_A11Y_ACTION 23
#define PRISM_EVENT_TAG_MENU_COMMAND 24
#define PRISM_EVENT_TAG_DRAG_ENTER 25
#define PRISM_EVENT_TAG_DRAG_OVER 26
#define PRISM_EVENT_TAG_DRAG_LEAVE 27
#define PRISM_EVENT_TAG_DRAG_DROP 28
#define PRISM_EVENT_TAG_EXTERNAL_FOCUS_CHANGED 29
#define PRISM_EVENT_TAG_CLOSE_REQUESTED 30
#define PRISM_EVENT_TAG_CHILD_POPUP_DISMISS_REQUESTED 31
#define PRISM_EVENT_TAG_SYSTEM_APPEARANCE_CHANGED 32

/* Native menu & drag-and-drop wire constants matching src/wire/types.mbt (D-02) */
#define PRISM_MENU_UPDATE_MAGIC 0x4D4D5250U /* "PRMM" LE */
#define PRISM_MENU_UPDATE_HEADER_BYTES 32
#define PRISM_MENU_NODE_HEADER_BYTES 48
#define PRISM_MENU_MAX_UTF16_LEN 1048576

#define PRISM_MENU_UPDATE_FLAG_FULL_RESET 1
#define PRISM_MENU_UPDATE_FLAG_MODAL_ACTIVE 2
#define PRISM_MENU_UPDATE_FLAGS_VALID_MASK 3

#define PRISM_MENU_ITEM_KIND_ACTION 1
#define PRISM_MENU_ITEM_KIND_CHECKBOX 2
#define PRISM_MENU_ITEM_KIND_SUBMENU 3
#define PRISM_MENU_ITEM_KIND_SEPARATOR 4
#define PRISM_MENU_ITEM_KIND_MIN 1
#define PRISM_MENU_ITEM_KIND_MAX 4

#define PRISM_MENU_STATE_ENABLED 1
#define PRISM_MENU_STATE_CHECKED 2
#define PRISM_MENU_STATE_DISABLE_IN_MODAL 4
#define PRISM_MENU_STATE_EFFECTIVE_ENABLED 8
#define PRISM_MENU_STATE_VALID_MASK 15

#define PRISM_MENU_SHORTCUT_KEY_NONE (-1)

#define PRISM_MENU_COMMAND_SOURCE_MENU 1
#define PRISM_MENU_COMMAND_SOURCE_ACCELERATOR 2
#define PRISM_MENU_COMMAND_SOURCE_PROGRAMMATIC 3
#define PRISM_MENU_COMMAND_SOURCE_MIN 1
#define PRISM_MENU_COMMAND_SOURCE_MAX 3

/* ImageUpdate ("PRMI" v1) wire constants matching src/wire/types.mbt (D-01) */
#define PRISM_IMAGE_UPDATE_MAGIC 0x494D5250U /* "PRMI" LE */
#define PRISM_IMAGE_UPDATE_HEADER_BYTES 32
#define PRISM_IMAGE_UPSERT_HEADER_BYTES 32
#define PRISM_IMAGE_WIRE_ID_MIN 1
#define PRISM_IMAGE_WIRE_ID_MAX 2147483647
#define PRISM_IMAGE_MAX_DIMENSION 16384
#define PRISM_IMAGE_MAX_PAYLOAD_BYTES 268435456
#define PRISM_IMAGE_MAX_PATH_UTF16_LEN 32768

#define PRISM_IMAGE_UPDATE_FLAG_FULL_RESET 1
#define PRISM_IMAGE_UPDATE_FLAGS_VALID_MASK 1

#define PRISM_IMAGE_SOURCE_RGBA8 0
#define PRISM_IMAGE_SOURCE_ENCODED_BYTES 1
#define PRISM_IMAGE_SOURCE_FILE_PATH 2
#define PRISM_IMAGE_SOURCE_MIN 0
#define PRISM_IMAGE_SOURCE_MAX 2

/* NativeSlotUpdate ("PRMS" v1) wire constants matching src/wire/types.mbt (D-02) */
#define PRISM_NATIVE_SLOT_UPDATE_MAGIC 0x534D5250U /* "PRMS" LE */
#define PRISM_NATIVE_SLOT_UPDATE_HEADER_BYTES 32
#define PRISM_NATIVE_SLOT_RECORD_BYTES 96
#define PRISM_NATIVE_SLOT_ID_MIN 1

#define PRISM_NATIVE_SLOT_UPDATE_FLAG_FULL_RESET 1
#define PRISM_NATIVE_SLOT_UPDATE_FLAGS_VALID_MASK 1

#define PRISM_NATIVE_SLOT_KIND_EXTERNAL_VIEW 1
#define PRISM_NATIVE_SLOT_KIND_VIDEO_SURFACE 2
#define PRISM_NATIVE_SLOT_KIND_MIN 1
#define PRISM_NATIVE_SLOT_KIND_MAX 2

#define PRISM_NATIVE_SLOT_FLAG_VISIBLE 1
#define PRISM_NATIVE_SLOT_FLAG_HAS_CLIP 2
#define PRISM_NATIVE_SLOT_FLAGS_VALID_MASK 3

#define PRISM_DROP_EFFECT_NONE 0
#define PRISM_DROP_EFFECT_COPY 1
#define PRISM_DROP_EFFECT_MOVE 2
#define PRISM_DROP_EFFECT_LINK 4
#define PRISM_DROP_EFFECT_VALID_MASK 7

#define PRISM_DRAG_DATA_NONE 0
#define PRISM_DRAG_DATA_TEXT 1
#define PRISM_DRAG_DATA_FILES 2
#define PRISM_DRAG_DATA_VALID_MASK 3

/* Accessibility wire constants matching src/wire/types.mbt (D-03) */
#define PRISM_A11Y_UPDATE_MAGIC 0x414D5250U /* "PRMA" LE */
#define PRISM_A11Y_UPDATE_HEADER_BYTES 40
#define PRISM_A11Y_NODE_HEADER_BYTES 96
#define PRISM_A11Y_MAX_UTF16_LEN 1048576

#define PRISM_A11Y_UPDATE_FLAG_FULL_RESET 1
#define PRISM_A11Y_UPDATE_FLAG_FOCUS_CHANGED 2
#define PRISM_A11Y_UPDATE_FLAG_MODAL_CHANGED 4
#define PRISM_A11Y_UPDATE_FLAGS_VALID_MASK 7

#define PRISM_A11Y_ROLE_WINDOW 1
#define PRISM_A11Y_ROLE_GROUP 2
#define PRISM_A11Y_ROLE_SPLIT_GROUP 3
#define PRISM_A11Y_ROLE_BUTTON 4
#define PRISM_A11Y_ROLE_TEXT_FIELD 5
#define PRISM_A11Y_ROLE_LIST 6
#define PRISM_A11Y_ROLE_TABLE 7
#define PRISM_A11Y_ROLE_ROW 8
#define PRISM_A11Y_ROLE_CELL 9
#define PRISM_A11Y_ROLE_TREE_ITEM 10
#define PRISM_A11Y_ROLE_MENU 11
#define PRISM_A11Y_ROLE_MENU_ITEM 12
#define PRISM_A11Y_ROLE_DIALOG 13
#define PRISM_A11Y_ROLE_MIN 1
#define PRISM_A11Y_ROLE_MAX 13

#define PRISM_A11Y_STATE_FOCUSED 1
#define PRISM_A11Y_STATE_CHECKED 2
#define PRISM_A11Y_STATE_EXPANDED 4
#define PRISM_A11Y_STATE_DISABLED 8
#define PRISM_A11Y_STATE_EXPANDABLE 16
#define PRISM_A11Y_STATE_MODAL 32
#define PRISM_A11Y_STATE_HIDDEN 64
#define PRISM_A11Y_STATE_SECURE 128
#define PRISM_A11Y_STATE_VALID_MASK 255

#define PRISM_A11Y_ACTION_PRESS 1
#define PRISM_A11Y_ACTION_FOCUS 2
#define PRISM_A11Y_ACTION_SET_VALUE 3
#define PRISM_A11Y_ACTION_EXPAND_COLLAPSE 4
#define PRISM_A11Y_ACTION_SCROLL_INTO_VIEW 5
#define PRISM_A11Y_ACTION_MIN 1
#define PRISM_A11Y_ACTION_MAX 5

#define PRISM_A11Y_ACTION_MASK_PRESS 1
#define PRISM_A11Y_ACTION_MASK_FOCUS 2
#define PRISM_A11Y_ACTION_MASK_SET_VALUE 4
#define PRISM_A11Y_ACTION_MASK_EXPAND_COLLAPSE 8
#define PRISM_A11Y_ACTION_MASK_SCROLL_INTO_VIEW 16
#define PRISM_A11Y_ACTION_MASK_VALID 31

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
#define PRISM_WORKSPACE_ACTION_SCROLL_DROP_DOCK 9
#define PRISM_WORKSPACE_ACTION_REBUILD_MENU 10
#define PRISM_WORKSPACE_ACTION_TOGGLE_MENU_SAVE_ENABLED 11
#define PRISM_WORKSPACE_ACTION_TOGGLE_MENU_AUTO_SAVE 12
#define PRISM_WORKSPACE_ACTION_MIN 1
#define PRISM_WORKSPACE_ACTION_MAX 12

/* Deterministic APP_KIND_WORKSPACE menu command IDs matching src/app/workspace.mbt */
#define PRISM_WORKSPACE_CMD_NEW_ITEM 101
#define PRISM_WORKSPACE_CMD_SAVE 102
#define PRISM_WORKSPACE_CMD_EXPORT_CSV 103
#define PRISM_WORKSPACE_CMD_TOGGLE_AUTO_SAVE 104
#define PRISM_WORKSPACE_CMD_TOGGLE_SAVE_ENABLED 105
#define PRISM_WORKSPACE_CMD_RESET_SPLIT 106
#define PRISM_WORKSPACE_CMD_OPEN_MODAL 107
#define PRISM_WORKSPACE_CMD_DISMISS_MODAL 108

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

#define PRISM_LOCUS_GRADIENT_STOP_BYTES 40

#define PRISM_FILL_RULE_NON_ZERO 0
#define PRISM_FILL_RULE_EVEN_ODD 1

#define PRISM_PATH_CMD_MOVE_TO 0
#define PRISM_PATH_CMD_LINE_TO 1
#define PRISM_PATH_CMD_QUAD_TO 2
#define PRISM_PATH_CMD_CUBIC_TO 3
#define PRISM_PATH_CMD_CLOSE 4

#define PRISM_STROKE_CAP_BUTT 0
#define PRISM_STROKE_CAP_ROUND 1
#define PRISM_STROKE_CAP_SQUARE 2

#define PRISM_STROKE_JOIN_MITER 0
#define PRISM_STROKE_JOIN_ROUND 1
#define PRISM_STROKE_JOIN_BEVEL 2

#define PRISM_STROKE_ALIGN_CENTER 0
#define PRISM_STROKE_ALIGN_INSIDE 1
#define PRISM_STROKE_ALIGN_OUTSIDE 2

#define PRISM_BLEND_MODE_NORMAL 0
#define PRISM_BLEND_MODE_MULTIPLY 1
#define PRISM_BLEND_MODE_SCREEN 2
#define PRISM_BLEND_MODE_OVERLAY 3
#define PRISM_BLEND_MODE_DARKEN 4
#define PRISM_BLEND_MODE_LIGHTEN 5
#define PRISM_BLEND_MODE_PLUS_LIGHTER 6
#define PRISM_BLEND_MODE_SRC_IN 7
#define PRISM_BLEND_MODE_DST_IN 8
#define PRISM_BLEND_MODE_CLEAR 9

#define PRISM_TEXT_DECO_NONE 0
#define PRISM_TEXT_DECO_UNDERLINE 1
#define PRISM_TEXT_DECO_LINE_THROUGH 2
#define PRISM_TEXT_DECO_OVERLINE 3

#define PRISM_IMAGE_FIT_FILL 0
#define PRISM_IMAGE_FIT_CONTAIN 1
#define PRISM_IMAGE_FIT_COVER 2
#define PRISM_IMAGE_FIT_SCALE_DOWN 3
#define PRISM_IMAGE_FIT_NONE 4

typedef struct prism_vec2 {
  double x;
  double y;
} prism_vec2_t;

/* prism_rect_t is defined in spine_abi.h */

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

typedef struct prism_utf16_slice {
  const uint16_t *units;
  int32_t len;
} prism_utf16_slice_t;

typedef struct prism_host_event {
  int32_t tag;
  int32_t pointer_id;   /* also key_kind / sub_sel_start / cursor_pos / rep_start / action / command_id / allowed_effects */
  int32_t button;       /* also key_code_tag / sub_sel_len / rep_len / arg0 / source / data_kind */
  int32_t click_count;  /* also key_arg / rep_start (marked) / arg1 */
  int32_t modifiers;    /* also rep_len (marked) */
  double f0;            /* x or width */
  double f1;            /* y or height */
  double f2;            /* scale_factor or delta_x */
  double f3;            /* delta_y (PointerWheel) */
  const uint16_t *text_utf16;         /* borrowed UTF-16 input for encode */
  const uint8_t *text_utf16_le_bytes; /* borrowed UTF-16 LE view from decode */
  int32_t text_utf16_len;
  const prism_utf16_slice_t *paths_utf16; /* borrowed UTF-16 path slices for drag encode */
  const uint8_t *paths_wire_bytes;        /* borrowed wire path array from drag decode */
  int32_t paths_wire_len;
  int32_t path_count;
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
prism_host_event_t prism_event_a11y_action(int32_t node_id, int32_t action, const uint16_t *text_utf16, int32_t text_utf16_len);
prism_host_event_t prism_event_menu_command(int32_t command_id, int32_t source);
prism_host_event_t prism_event_drag_enter(double x, double y, int32_t allowed_effects, int32_t data_kind, int32_t modifiers, const uint16_t *text_utf16, int32_t text_utf16_len, const prism_utf16_slice_t *paths, int32_t path_count);
prism_host_event_t prism_event_drag_over(double x, double y, int32_t allowed_effects, int32_t data_kind, int32_t modifiers, const uint16_t *text_utf16, int32_t text_utf16_len, const prism_utf16_slice_t *paths, int32_t path_count);
prism_host_event_t prism_event_drag_leave(void);
prism_host_event_t prism_event_drag_drop(double x, double y, int32_t allowed_effects, int32_t data_kind, int32_t modifiers, const uint16_t *text_utf16, int32_t text_utf16_len, const prism_utf16_slice_t *paths, int32_t path_count);
prism_host_event_t prism_event_external_focus_changed(int32_t slot_id, int32_t focused);
prism_host_event_t prism_event_close_requested(void);
prism_host_event_t prism_event_child_popup_dismiss_requested(int32_t popup_id);
prism_host_event_t prism_event_system_appearance_changed(int32_t dark);

/* Computes aligned wire size for a variable-length UTF-16 HostEvent packet. */
int32_t prism_host_event_aligned_bytes(int32_t utf16_len);

/* Computes required encoded buffer size for any HostEvent (tags 1..28). */
int32_t prism_host_event_encoded_size(
    const prism_host_event_t *ev,
    size_t *out_size);

/* Encodes any HostEvent (fixed 56B, 64B wheel, variable UTF-16 LE, or drag text+paths). */
int32_t prism_encode_host_event_ex(
    const prism_host_event_t *ev,
    uint8_t *out_buf,
    size_t out_cap,
    size_t *out_written);

/* Encodes a fixed 56-byte HostEvent into a 56-byte little-endian buffer. */
int32_t prism_encode_host_event(
    const prism_host_event_t *ev,
    uint8_t out_buf[PRISM_HOST_EVENT_BYTES]);

/* Strictly validates and decodes any 8-byte aligned little-endian HostEvent (tags 1..28). */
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

/* Safely copies the `index`-th UTF-16 path from a decoded or constructed drag HostEvent. */
int32_t prism_host_event_read_drag_path(
    const prism_host_event_t *ev,
    int32_t index,
    uint16_t *out_units,
    int32_t cap,
    int32_t *out_len);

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
  /* Zero-copy gradient paint view (LinearGradient / RadialGradient) */
  prism_vec2_t gradient_start;
  prism_vec2_t gradient_end;
  prism_vec2_t gradient_center;
  double gradient_radius;
  int32_t gradient_stop_count;
  const uint8_t *gradient_stops_le_bytes;
  /* Zero-copy vector path view (PushClipPath / DrawPathFill / DrawPathStroke) */
  int32_t path_fill_rule;
  int32_t path_command_count;
  const uint8_t *path_commands_le_bytes;
  int32_t path_commands_wire_bytes;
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

typedef struct prism_locus_path_cmd {
  int32_t tag;     /* PRISM_PATH_CMD_MOVE_TO .. PRISM_PATH_CMD_CLOSE */
  int32_t reserved;
  prism_vec2_t p0; /* MoveTo/LineTo point, QuadTo ctrl, CubicTo c1 */
  prism_vec2_t p1; /* QuadTo to, CubicTo c2 */
  prism_vec2_t p2; /* CubicTo to */
} prism_locus_path_cmd_t;

typedef struct prism_locus_path_cursor {
  const uint8_t *commands_le_bytes;
  int32_t wire_bytes;
  int32_t command_count;
  int32_t index;
  int32_t offset;
} prism_locus_path_cursor_t;

void prism_locus_op_cursor_init(
    prism_locus_op_cursor_t *cursor,
    const prism_frame_commit_view_t *view);

/* Initializes an op cursor over a standalone validated @locus DisplayFrame buffer. */
void prism_locus_op_cursor_init_raw(
    prism_locus_op_cursor_t *cursor,
    const uint8_t *display_bytes,
    int32_t display_len,
    int32_t damage_count,
    int32_t command_count);

/*
 * Advances cursor and populates `out_op`.
 * Returns 1 if an op was decoded, 0 at end of stream, or negative PRISM_ERR_* on error.
 */
int32_t prism_locus_next_op(
    prism_locus_op_cursor_t *cursor,
    prism_locus_op_t *out_op);

/*
 * Safe little-endian accessor for the `index`-th gradient stop of a decoded
 * LinearGradient or RadialGradient op (each stop is 40 bytes: f64 offset + 4*f64 rgba).
 * Returns PRISM_OK on success, or PRISM_ERR_INVALID_ARG if out of range / non-gradient.
 */
int32_t prism_locus_op_gradient_stop(
    const prism_locus_op_t *op,
    int32_t index,
    double *out_offset,
    prism_color_t *out_color);

/* Initializes a zero-copy path command cursor over a decoded path op. */
void prism_locus_path_cursor_init(
    prism_locus_path_cursor_t *cursor,
    const prism_locus_op_t *op);

/*
 * Advances path cursor and populates `out_cmd`.
 * Returns 1 if a command was decoded, 0 at end of path, or negative PRISM_ERR_* on error.
 */
int32_t prism_locus_path_next_cmd(
    prism_locus_path_cursor_t *cursor,
    prism_locus_path_cmd_t *out_cmd);

/* ---- Downlink A11yUpdate ("PRMA" v1) wire decoder & zero-copy views (D-03) ---- */

typedef struct prism_a11y_update_view {
  const uint8_t *raw_bytes;
  size_t raw_len;
  int32_t seq;
  int32_t root_id;
  int32_t focused_id;
  int32_t active_modal_id;
  int32_t flags;
  int32_t upsert_count;
  int32_t remove_count;
  int32_t upserts_offset;
} prism_a11y_update_view_t;

static inline int prism_a11y_update_is_full_reset(const prism_a11y_update_view_t *v) {
  return (v != NULL) && ((v->flags & PRISM_A11Y_UPDATE_FLAG_FULL_RESET) != 0);
}

static inline int prism_a11y_update_is_focus_changed(const prism_a11y_update_view_t *v) {
  return (v != NULL) && ((v->flags & PRISM_A11Y_UPDATE_FLAG_FOCUS_CHANGED) != 0);
}

static inline int prism_a11y_update_is_modal_changed(const prism_a11y_update_view_t *v) {
  return (v != NULL) && ((v->flags & PRISM_A11Y_UPDATE_FLAG_MODAL_CHANGED) != 0);
}

typedef struct prism_a11y_node_record_view {
  int32_t node_id;
  int32_t parent_id;
  int32_t role_tag;
  int32_t state_flags;
  int32_t action_mask;
  int32_t selection_start;
  int32_t selection_end;
  int32_t row_count;
  int32_t row_index;
  int32_t col_count;
  int32_t col_index;
  int32_t tree_level;
  int32_t child_count;
  int32_t name_utf16_len;
  int32_t value_utf16_len;
  int32_t identifier_utf16_len;
  prism_rect_t bounds;
  const uint8_t *children_le_bytes;
  const uint8_t *name_utf16_le_bytes;
  const uint8_t *value_utf16_le_bytes;
  const uint8_t *identifier_utf16_le_bytes;
} prism_a11y_node_record_view_t;

typedef struct prism_a11y_upsert_cursor {
  const uint8_t *raw_bytes;
  int32_t total_bytes;
  int32_t upsert_count;
  int32_t index;
  int32_t offset;
} prism_a11y_upsert_cursor_t;

/* Computes 8-byte aligned offset where upsert records start for `remove_count`. */
int32_t prism_a11y_update_upserts_offset(int32_t remove_count);

/* Computes 8-byte aligned byte length of one A11yNodeRecord (empty identifier). */
int32_t prism_a11y_node_record_aligned_bytes(
    int32_t child_count,
    int32_t name_utf16_len,
    int32_t value_utf16_len);

/* Computes 8-byte aligned byte length of one A11yNodeRecord including identifier UTF-16 length. */
int32_t prism_a11y_node_record_aligned_bytes_ex(
    int32_t child_count,
    int32_t name_utf16_len,
    int32_t value_utf16_len,
    int32_t identifier_utf16_len);

/*
 * Strictly validates and decodes an 8-byte aligned little-endian A11yUpdate
 * ("PRMA" v1) wire buffer in one pass, verifying magic, version, alignment,
 * header fields, odd-count padding, all removed IDs, all 96B-header upsert
 * records, UTF-16 lengths, selection bounds, finite bounds, and zero padding.
 */
int32_t prism_decode_a11y_update(
    const uint8_t *bytes,
    size_t len,
    prism_a11y_update_view_t *out_view,
    int32_t *out_err_offset);

/* Returns the `index`-th removed node_id from a validated view, or 0 if out of range. */
int32_t prism_a11y_update_removed_id(
    const prism_a11y_update_view_t *view,
    int32_t index);

/* Initializes a cursor over upsert records in a validated A11yUpdate view. */
void prism_a11y_upsert_cursor_init(
    prism_a11y_upsert_cursor_t *cursor,
    const prism_a11y_update_view_t *view);

/*
 * Reads the next validated upsert record into `out_rec`.
 * Returns 1 if a record was yielded, 0 at end of stream, or negative PRISM_ERR_*.
 */
int32_t prism_a11y_upsert_next(
    prism_a11y_upsert_cursor_t *cursor,
    prism_a11y_node_record_view_t *out_rec);

/* Returns the `index`-th child node_id from a validated node record view, or 0. */
int32_t prism_a11y_record_child_id(
    const prism_a11y_node_record_view_t *rec,
    int32_t index);

/* Safely copies UTF-16 LE bytes from a validated wire slice into `out_units`. */
int32_t prism_a11y_read_utf16le(
    const uint8_t *le_bytes,
    int32_t utf16_len,
    uint16_t *out_units,
    int32_t out_cap);

/* ---- Downlink MenuUpdate ("PRMM" v1) wire decoder & zero-copy views (D-02) ---- */

typedef struct prism_menu_update_view {
  const uint8_t *raw_bytes;
  size_t raw_len;
  int32_t seq;
  int32_t flags;
  int32_t root_count;
  int32_t remove_count;
  int32_t upsert_count;
  int32_t upserts_offset;
} prism_menu_update_view_t;

static inline int prism_menu_update_is_full_reset(const prism_menu_update_view_t *v) {
  return (v != NULL) && ((v->flags & PRISM_MENU_UPDATE_FLAG_FULL_RESET) != 0);
}

static inline int prism_menu_update_is_modal_active(const prism_menu_update_view_t *v) {
  return (v != NULL) && ((v->flags & PRISM_MENU_UPDATE_FLAG_MODAL_ACTIVE) != 0);
}

typedef struct prism_menu_node_record_view {
  int32_t item_id;
  int32_t parent_id;
  int32_t kind;
  int32_t command_id;
  int32_t state_flags;
  int32_t shortcut_key_code_tag;
  int32_t shortcut_key_arg;
  int32_t shortcut_modifiers;
  int32_t child_count;
  int32_t title_utf16_len;
  int32_t shortcut_text_utf16_len;
  const uint8_t *children_le_bytes;
  const uint8_t *title_utf16_le_bytes;
  const uint8_t *shortcut_text_utf16_le_bytes;
} prism_menu_node_record_view_t;

typedef struct prism_menu_upsert_cursor {
  const uint8_t *raw_bytes;
  int32_t total_bytes;
  int32_t upsert_count;
  int32_t index;
  int32_t offset;
} prism_menu_upsert_cursor_t;

/* Computes 8-byte aligned offset where MenuNodeRecord upserts begin. */
int32_t prism_menu_update_upserts_offset(int32_t root_count, int32_t remove_count);

/* Computes 8-byte aligned byte length of one MenuNodeRecord. */
int32_t prism_menu_node_record_aligned_bytes(
    int32_t child_count,
    int32_t title_utf16_len,
    int32_t shortcut_text_utf16_len);

/*
 * Strictly validates and decodes an 8-byte aligned little-endian MenuUpdate
 * ("PRMM" v1) wire buffer in one pass, verifying magic, version, alignment,
 * header fields, unique root/removed/upsert/command IDs, N-01 shortcut rules,
 * 48B-header records, UTF-16 lengths, and zero padding.
 */
int32_t prism_decode_menu_update(
    const uint8_t *bytes,
    size_t len,
    prism_menu_update_view_t *out_view,
    int32_t *out_err_offset);

/* Returns the `index`-th root item_id from a validated view, or 0 if out of range. */
int32_t prism_menu_update_root_id(
    const prism_menu_update_view_t *view,
    int32_t index);

/* Returns the `index`-th removed item_id from a validated view, or 0 if out of range. */
int32_t prism_menu_update_removed_id(
    const prism_menu_update_view_t *view,
    int32_t index);

/* Initializes a cursor over upsert records in a validated MenuUpdate view. */
void prism_menu_upsert_cursor_init(
    prism_menu_upsert_cursor_t *cursor,
    const prism_menu_update_view_t *view);

/*
 * Reads the next validated upsert record into `out_rec`.
 * Returns 1 if a record was yielded, 0 at end of stream, or negative PRISM_ERR_*.
 */
int32_t prism_menu_upsert_next(
    prism_menu_upsert_cursor_t *cursor,
    prism_menu_node_record_view_t *out_rec);

/* Returns the `index`-th child item_id from a validated menu node record view, or 0. */
int32_t prism_menu_record_child_id(
    const prism_menu_node_record_view_t *rec,
    int32_t index);

/* ---- Downlink ImageUpdate ("PRMI" v1) wire decoder & zero-copy views (D-01) ---- */

typedef struct prism_image_update_view {
  const uint8_t *raw_bytes;
  size_t raw_len;
  int32_t seq;
  int32_t flags;
  int32_t remove_count;
  int32_t upsert_count;
  int32_t upserts_offset;
} prism_image_update_view_t;

static inline int prism_image_update_is_full_reset(const prism_image_update_view_t *v) {
  return (v != NULL) && ((v->flags & PRISM_IMAGE_UPDATE_FLAG_FULL_RESET) != 0);
}

typedef struct prism_image_upsert_record_view {
  int32_t image_id;
  int32_t source_kind; /* PRISM_IMAGE_SOURCE_RGBA8 / ENCODED_BYTES / FILE_PATH */
  int32_t width;
  int32_t height;
  int32_t stride;
  int32_t payload_len;
  const uint8_t *payload_bytes;
} prism_image_upsert_record_view_t;

typedef struct prism_image_upsert_cursor {
  const uint8_t *raw_bytes;
  int32_t total_bytes;
  int32_t upsert_count;
  int32_t index;
  int32_t offset;
} prism_image_upsert_cursor_t;

/* Computes 8-byte aligned offset where ImageUpsertRecord upserts begin for `remove_count`. */
int32_t prism_image_update_upserts_offset(int32_t remove_count);

/* Computes 8-byte aligned byte length of one ImageUpsertRecord given `payload_bytes`. */
int32_t prism_image_upsert_record_aligned_bytes(int32_t payload_bytes);

/*
 * Strictly validates and decodes an 8-byte aligned little-endian ImageUpdate
 * ("PRMI" v1) wire buffer in one pass, matching src/wire/codec.mbt:
 * verifies magic, version, alignment, header fields, odd-count padding, unique
 * positive removed/upsert IDs (disjoint), source tag, RGBA8 dimensions/stride/
 * payload bounds, non-empty encoded payload, non-empty NUL-free UTF-16 LE path,
 * reserved zeros, and zero alignment padding.
 */
int32_t prism_decode_image_update(
    const uint8_t *bytes,
    size_t len,
    prism_image_update_view_t *out_view,
    int32_t *out_err_offset);

/* Returns the `index`-th removed image_id from a validated view, or 0 if out of range. */
int32_t prism_image_update_removed_id(
    const prism_image_update_view_t *view,
    int32_t index);

/* Initializes a cursor over upsert records in a validated ImageUpdate view. */
void prism_image_upsert_cursor_init(
    prism_image_upsert_cursor_t *cursor,
    const prism_image_update_view_t *view);

/*
 * Reads the next validated upsert record into `out_rec`.
 * Returns 1 if a record was yielded, 0 at end of stream, or negative PRISM_ERR_*.
 */
int32_t prism_image_upsert_next(
    prism_image_upsert_cursor_t *cursor,
    prism_image_upsert_record_view_t *out_rec);

/* ---- Downlink NativeSlotUpdate ("PRMS" v1) wire decoder & zero-copy views (D-02) ---- */

typedef struct prism_native_slot_update_view {
  const uint8_t *raw_bytes;
  size_t raw_len;
  int32_t seq;
  int32_t flags;
  int32_t remove_count;
  int32_t upsert_count;
  int32_t upserts_offset;
} prism_native_slot_update_view_t;

static inline int prism_native_slot_update_is_full_reset(
    const prism_native_slot_update_view_t *v) {
  return (v != NULL) && ((v->flags & PRISM_NATIVE_SLOT_UPDATE_FLAG_FULL_RESET) != 0);
}

typedef struct prism_native_slot_record_view {
  int32_t slot_id;
  int32_t kind;    /* PRISM_NATIVE_SLOT_KIND_EXTERNAL_VIEW / VIDEO_SURFACE */
  int32_t z_order;
  int32_t flags;   /* PRISM_NATIVE_SLOT_FLAG_VISIBLE | HAS_CLIP */
  prism_rect_t bounds;
  prism_rect_t clip_rect;
  double corner_radius;
} prism_native_slot_record_view_t;

static inline int prism_native_slot_record_is_visible(
    const prism_native_slot_record_view_t *r) {
  return (r != NULL) && ((r->flags & PRISM_NATIVE_SLOT_FLAG_VISIBLE) != 0);
}

static inline int prism_native_slot_record_has_clip(
    const prism_native_slot_record_view_t *r) {
  return (r != NULL) && ((r->flags & PRISM_NATIVE_SLOT_FLAG_HAS_CLIP) != 0);
}

typedef struct prism_native_slot_upsert_cursor {
  const uint8_t *raw_bytes;
  int32_t total_bytes;
  int32_t upsert_count;
  int32_t index;
  int32_t offset;
} prism_native_slot_upsert_cursor_t;

/* Computes 8-byte aligned offset where NativeSlotRecord upserts begin for `remove_count`. */
int32_t prism_native_slot_update_upserts_offset(int32_t remove_count);

/*
 * Strictly validates and decodes an 8-byte aligned little-endian NativeSlotUpdate
 * ("PRMS" v1) wire buffer in one pass, matching src/wire/codec.mbt:
 * verifies magic, version, alignment, exact length, header/record flags,
 * reserved/padding zeros, unique positive disjoint removed/upsert slot_ids,
 * valid kind tags, finite doubles, non-negative dimensions/corner_radius,
 * and zero clip fields when `!has_clip`.
 */
int32_t prism_decode_native_slot_update(
    const uint8_t *bytes,
    size_t len,
    prism_native_slot_update_view_t *out_view,
    int32_t *out_err_offset);

/* Returns the `index`-th removed slot_id from a validated view, or 0 if out of range. */
int32_t prism_native_slot_update_removed_id(
    const prism_native_slot_update_view_t *view,
    int32_t index);

/* Initializes a cursor over upsert records in a validated NativeSlotUpdate view. */
void prism_native_slot_upsert_cursor_init(
    prism_native_slot_upsert_cursor_t *cursor,
    const prism_native_slot_update_view_t *view);

/*
 * Reads the next validated upsert record into `out_rec`.
 * Returns 1 if a record was yielded, 0 at end of stream, or negative PRISM_ERR_*.
 */
int32_t prism_native_slot_upsert_next(
    prism_native_slot_upsert_cursor_t *cursor,
    prism_native_slot_record_view_t *out_rec);

#ifdef __cplusplus
}
#endif

#endif /* PRISM_WIRE_H */
