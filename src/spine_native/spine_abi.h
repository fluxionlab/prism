#ifndef PRISM_SPINE_ABI_H
#define PRISM_SPINE_ABI_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

#define PRISM_SPINE_ABI_VERSION 1U
#define PRISM_WINDOW_ABI_VERSION 2U
#define PRISM_WINDOW_INTERACTION_ABI_VERSION 1U
#define PRISM_WINDOW_A11Y_ABI_VERSION 1U
#define PRISM_WINDOW_SHELL_ABI_VERSION 1U
#define PRISM_WINDOW_IMAGE_ABI_VERSION 1U
#define PRISM_WINDOW_OVERLAY_ABI_VERSION 1U
#define PRISM_WINDOW_LIFECYCLE_ABI_VERSION_V1 1U
#define PRISM_WINDOW_LIFECYCLE_ABI_VERSION_V2 2U
#define PRISM_WINDOW_LIFECYCLE_ABI_VERSION 3U
#define PRISM_WINDOW_NATIVE_SLOT_ABI_VERSION 1U

/* Child popup behavior flags for prism_window_lifecycle_vtable_t (D-04) */
#define PRISM_POPUP_FLAG_NONE 0U
#define PRISM_POPUP_FLAG_NON_ACTIVATING 1U
#define PRISM_POPUP_FLAG_BORDERLESS 2U

/* Built-in business root kinds matching src/app/roots.mbt and src/app/facade.mbt */
#define PRISM_APP_KIND_COUNTER 0
#define PRISM_APP_KIND_TOGGLE_BANNER 1
#define PRISM_APP_KIND_DPI_SEAM_TEST 2
#define PRISM_APP_KIND_LIFECYCLE_PROBE 3
#define PRISM_APP_KIND_WORKSPACE 4
#define PRISM_APP_KIND_CUSTOM 100

/* Platform kinds matching src/focus/types.mbt */
#define PRISM_PLATFORM_MACOS 0
#define PRISM_PLATFORM_WINDOWS 1

/* Window presentation mode tags matching src/app/facade.mbt WindowMode */
#define PRISM_WINDOW_MODE_HEADLESS 0
#define PRISM_WINDOW_MODE_ONSCREEN 1

/* Window appearance tags matching src/app/facade.mbt WindowAppearance */
#define PRISM_WINDOW_APPEARANCE_SYSTEM 0
#define PRISM_WINDOW_APPEARANCE_LIGHT 1
#define PRISM_WINDOW_APPEARANCE_DARK 2

/* Text hit-test affinity tags matching @layout.TextAffinity */
#define PRISM_TEXT_AFFINITY_LEADING 0
#define PRISM_TEXT_AFFINITY_TRAILING 1

/* Invalid sentinel for 64-bit generational WindowHandle ((host_generation << 32) | window_id) */
#define PRISM_INVALID_WINDOW_HANDLE 0ULL

static inline int32_t prism_window_handle_id(uint64_t handle) {
  return (int32_t)(uint32_t)(handle & 0xFFFFFFFFULL);
}

static inline int32_t prism_window_handle_generation(uint64_t handle) {
  return (int32_t)(uint32_t)((handle >> 32) & 0xFFFFFFFFULL);
}

static inline uint64_t prism_window_handle_pack(int32_t window_id, int32_t host_generation) {
  if (window_id < 1 || host_generation < 1) {
    return PRISM_INVALID_WINDOW_HANDLE;
  }
  return (((uint64_t)(uint32_t)host_generation) << 32) | ((uint64_t)(uint32_t)window_id);
}

static inline int prism_window_handle_is_valid(uint64_t handle) {
  return prism_window_handle_id(handle) >= 1 && prism_window_handle_generation(handle) >= 1;
}

/* Status and error codes returned across the C-ABI and C11 wire codecs */
#define PRISM_OK 0
#define PRISM_ERR_INVALID_ARG -1
#define PRISM_ERR_NO_VTABLE -2
#define PRISM_ERR_INVALID_SESSION -3
#define PRISM_ERR_SESSION_DISPOSED -4
#define PRISM_ERR_TRUNCATED_HEADER -10
#define PRISM_ERR_INVALID_MAGIC -11
#define PRISM_ERR_UNSUPPORTED_VERSION -12
#define PRISM_ERR_UNALIGNED_LENGTH -13
#define PRISM_ERR_LENGTH_MISMATCH -14
#define PRISM_ERR_TRUNCATED_PAYLOAD -15
#define PRISM_ERR_INVALID_ENUM_TAG -16
#define PRISM_ERR_INVALID_FLAGS -17
#define PRISM_ERR_NON_ZERO_PADDING -18
#define PRISM_ERR_NON_FINITE_FLOAT -19
#define PRISM_ERR_INVALID_VALUE -20
#define PRISM_ERR_NEGATIVE_COUNT -21
#define PRISM_ERR_INVALID_SHAPED_TEXT_ID -22
#define PRISM_ERR_EMBEDDED_DISPLAY_FRAME -23
#define PRISM_ERR_TRAILING_BYTES -24
#define PRISM_ERR_UNKNOWN_OPCODE -25
#define PRISM_ERR_UNALIGNED_RECORD -26
#define PRISM_ERR_RECORD_LENGTH_MISMATCH -27
#define PRISM_ERR_UNBALANCED_STACK -28
#define PRISM_ERR_OUT_OF_MEMORY -29
#define PRISM_ERR_REENTRANCY -30
#define PRISM_ERR_POOL_VIOLATION -31
#define PRISM_ERR_STALE_WINDOW -32
#define PRISM_ERR_NO_PENDING_COMMIT -33
#define PRISM_ERR_FRAME_SEQ_MISMATCH -34
#define PRISM_ERR_WINDOW_NOT_REGISTERED -35
#define PRISM_ERR_WINDOW_ALREADY_REGISTERED -36
#define PRISM_ERR_NOT_AVAILABLE -37
#define PRISM_ERR_BUFFER_TOO_SMALL -38

typedef struct prism_rect {
  double x;
  double y;
  double width;
  double height;
} prism_rect_t;

typedef struct prism_text_hit_result {
  int32_t utf16_offset;
  int32_t affinity; /* PRISM_TEXT_AFFINITY_LEADING / PRISM_TEXT_AFFINITY_TRAILING */
  int32_t line_index;
  int32_t reserved;
} prism_text_hit_result_t;

/* Font style tags */
#define PRISM_FONT_STYLE_NORMAL 0
#define PRISM_FONT_STYLE_ITALIC 1

/* Text wrap mode tags */
#define PRISM_TEXT_WRAP_WRAP 0
#define PRISM_TEXT_WRAP_NO_WRAP 1
#define PRISM_TEXT_WRAP_BREAK_WORD 2

/* Line height kinds */
#define PRISM_LINE_HEIGHT_NORMAL 0
#define PRISM_LINE_HEIGHT_MULTIPLE 1
#define PRISM_LINE_HEIGHT_PX 2

/* Available space kinds */
#define PRISM_AVAIL_DEFINITE 0
#define PRISM_AVAIL_MIN_CONTENT 1
#define PRISM_AVAIL_MAX_CONTENT 2

typedef struct prism_text_measure_params {
  int32_t font_weight;
  int32_t font_style_tag;
  int32_t wrap_mode_tag;
  int32_t line_height_kind;
  int32_t max_lines;
  int32_t avail_width_kind;
  int32_t avail_height_kind;
  int32_t reserved;
  double font_size;
  double line_height_value;
  double avail_width_value;
  double avail_height_value;
} prism_text_measure_params_t;

typedef struct prism_text_measure_result {
  int32_t line_count;
  int32_t shaped_text_id;
  double width;
  double height;
  double first_baseline;
  double last_baseline;
} prism_text_measure_result_t;

/*
 * Synchronous text measurement callback invoked on the UI thread during layout.
 * `text_utf16` and `font_family_utf16` are borrowed UTF-16 code unit slices
 * (may contain embedded 0x0000 and UTF-16 surrogate pairs) valid ONLY for the
 * duration of this callback. Callers must NOT hold these pointers across calls
 * and must NOT call moonbit_decref on them.
 * Returns PRISM_OK (0) on success, negative error code on failure.
 */
typedef int32_t (*prism_host_measure_text_fn)(
    void *user_data,
    int32_t session_id,
    const uint16_t *text_utf16,
    int32_t text_utf16_len,
    const uint16_t *font_family_utf16,
    int32_t font_family_utf16_len,
    const prism_text_measure_params_t *params,
    prism_text_measure_result_t *out_result);

/*
 * Layout-side release callback invoked when @layout drops all references to
 * `shaped_text_id`. Hosts must ONLY clear `layout_held` here and defer
 * physical release until `scene_held == 0 && in_flight_frames == 0`.
 */
typedef void (*prism_host_release_layout_text_fn)(
    void *user_data,
    int32_t session_id,
    int32_t shaped_text_id);

/*
 * Downlink FrameCommit delivery callback invoked synchronously during
 * create/render/dispatch/destroy. `commit_bytes` is borrowed ONLY for the
 * duration of this callback; hosts must decode or copy within the call and
 * must NOT hold the pointer across calls or call moonbit_decref.
 */
typedef void (*prism_host_on_frame_commit_fn)(
    void *user_data,
    int32_t session_id,
    const uint8_t *commit_bytes,
    int32_t commit_len);

typedef struct prism_host_vtable {
  uint32_t abi_version;
  uint32_t struct_size;
  void *user_data;
  prism_host_measure_text_fn measure_text;
  prism_host_release_layout_text_fn release_layout_text;
  prism_host_on_frame_commit_fn on_frame_commit;
} prism_host_vtable_t;

/*
 * Multi-window generational callback table (Q-02, ABI v2, N-02).
 * Carries 64-bit `window_handle` (`((host_generation << 32) | window_id)`) so
 * the shared router dispatches callbacks per window without global overwrite.
 * Note: `in_host_callback` reentrancy protection is active during all callbacks;
 * hosts must invoke `prism_window_ack_frame` / `prism_window_reject_frame`
 * AFTER `on_frame_commit` returns.
 */
typedef int32_t (*prism_window_measure_text_fn)(
    void *user_data,
    uint64_t window_handle,
    const uint16_t *text_utf16,
    int32_t text_utf16_len,
    const uint16_t *font_family_utf16,
    int32_t font_family_utf16_len,
    const prism_text_measure_params_t *params,
    prism_text_measure_result_t *out_result);

typedef void (*prism_window_release_layout_text_fn)(
    void *user_data,
    uint64_t window_handle,
    int32_t shaped_text_id);

typedef void (*prism_window_on_frame_commit_fn)(
    void *user_data,
    uint64_t window_handle,
    const uint8_t *commit_bytes,
    int32_t commit_len);

typedef struct prism_window_host_vtable {
  uint32_t abi_version;
  uint32_t struct_size;
  void *user_data;
  prism_window_measure_text_fn measure_text;
  prism_window_release_layout_text_fn release_layout_text;
  prism_window_on_frame_commit_fn on_frame_commit;
} prism_window_host_vtable_t;

/*
 * Optional per-window interaction callback table (Q-05, ABI v1, D-03).
 * Routes synchronous TextLayoutQuery (`caret_rect`/`selection_rects`/`hit_test_point`)
 * and system clipboard (`clipboard_write_utf16`/`clipboard_read_utf16`) callbacks
 * keyed by 64-bit `window_handle` without breaking ABI v2 `prism_window_host_vtable_t`.
 * All callbacks execute with `in_host_callback` reentrancy guard active.
 */
typedef int32_t (*prism_window_caret_rect_fn)(
    void *user_data,
    uint64_t window_handle,
    int32_t shaped_text_id,
    int32_t utf16_offset,
    int32_t *out_valid,
    prism_rect_t *out_rect);

typedef int32_t (*prism_window_selection_rects_fn)(
    void *user_data,
    uint64_t window_handle,
    int32_t shaped_text_id,
    int32_t start_utf16,
    int32_t end_utf16,
    prism_rect_t *out_rects,
    int32_t max_rects,
    int32_t *out_count);

typedef int32_t (*prism_window_hit_test_point_fn)(
    void *user_data,
    uint64_t window_handle,
    int32_t shaped_text_id,
    double local_x,
    double local_y,
    int32_t *out_valid,
    prism_text_hit_result_t *out_hit);

typedef int32_t (*prism_window_clipboard_write_utf16_fn)(
    void *user_data,
    uint64_t window_handle,
    const uint16_t *text_utf16,
    int32_t text_utf16_len);

typedef int32_t (*prism_window_clipboard_read_utf16_fn)(
    void *user_data,
    uint64_t window_handle,
    uint16_t *out_utf16,
    int32_t out_cap,
    int32_t *out_len);

typedef struct prism_window_interaction_vtable {
  uint32_t abi_version;
  uint32_t struct_size;
  void *user_data;
  prism_window_caret_rect_fn caret_rect;
  prism_window_selection_rects_fn selection_rects;
  prism_window_hit_test_point_fn hit_test_point;
  prism_window_clipboard_write_utf16_fn clipboard_write_utf16;
  prism_window_clipboard_read_utf16_fn clipboard_read_utf16;
} prism_window_interaction_vtable_t;

/*
 * Optional per-window accessibility update callback table (Q-06, ABI v1, D-04).
 * `update_bytes` is a borrowed 8-byte aligned little-endian A11yUpdate ("PRMA" v1)
 * buffer valid ONLY for the duration of this callback. Hosts must decode/apply
 * within the callback without retaining the pointer or calling moonbit_decref,
 * and defer OS screen-reader notifications until after render/dispatch returns
 * (since `in_host_callback` reentrancy guard is active during this callback).
 */
typedef void (*prism_window_on_a11y_update_fn)(
    void *user_data,
    uint64_t window_handle,
    const uint8_t *update_bytes,
    int32_t update_len);

typedef struct prism_window_a11y_vtable {
  uint32_t abi_version;
  uint32_t struct_size;
  void *user_data;
  prism_window_on_a11y_update_fn on_a11y_update;
} prism_window_a11y_vtable_t;

/*
 * Optional per-window shell (menu) update callback table (Q-07, ABI v1, D-03).
 * `update_bytes` is a borrowed 8-byte aligned little-endian MenuUpdate ("PRMM" v1)
 * buffer valid ONLY for the duration of this callback. Hosts must decode/apply
 * within the callback without retaining the pointer or calling moonbit_decref,
 * and defer OS menu handle mutation until after render/dispatch returns
 * (since `in_host_callback` reentrancy guard is active during this callback).
 */
typedef void (*prism_window_on_menu_update_fn)(
    void *user_data,
    uint64_t window_handle,
    const uint8_t *update_bytes,
    int32_t update_len);

typedef struct prism_window_shell_vtable {
  uint32_t abi_version;
  uint32_t struct_size;
  void *user_data;
  prism_window_on_menu_update_fn on_menu_update;
} prism_window_shell_vtable_t;

/*
 * Optional per-window image update callback table (ABI v1, D-01).
 * `update_bytes` is a borrowed 8-byte aligned little-endian ImageUpdate ("PRMI" v1)
 * buffer valid ONLY for the duration of this callback, delivered BEFORE
 * `on_frame_commit` so newly registered/updated images are ready for Frame 0
 * rasterization. Hosts must decode/apply within the callback without retaining
 * the pointer or calling moonbit_decref (`in_host_callback` guard is active).
 */
typedef void (*prism_window_on_image_update_fn)(
    void *user_data,
    uint64_t window_handle,
    const uint8_t *update_bytes,
    int32_t update_len);

typedef struct prism_window_image_vtable {
  uint32_t abi_version;
  uint32_t struct_size;
  void *user_data;
  prism_window_on_image_update_fn on_image_update;
} prism_window_image_vtable_t;

/*
 * Optional per-window dual-plane overlay FrameCommit callback table (ABI v1, D-03).
 * When `split_overlay_plane == true`, `on_overlay_frame_commit` delivers a standard
 * 8-byte aligned `"PRMF"` FrameCommit for `OVERLAY_PLANE` (with empty
 * `scene_acquired_ids` / `scene_retired_ids`, sharing the window's four-party
 * `prism_text_pool` and `prism_image_pool` with the base plane).
 * `commit_bytes` is borrowed ONLY for the duration of this callback (`in_host_callback`
 * guard is active); hosts must invoke `prism_window_ack_overlay_frame` /
 * `prism_window_reject_overlay_frame` AFTER the callback returns.
 */
typedef void (*prism_window_on_overlay_frame_commit_fn)(
    void *user_data,
    uint64_t window_handle,
    const uint8_t *commit_bytes,
    int32_t commit_len);

typedef struct prism_window_overlay_vtable {
  uint32_t abi_version;
  uint32_t struct_size;
  void *user_data;
  prism_window_on_overlay_frame_commit_fn on_overlay_frame_commit;
} prism_window_overlay_vtable_t;

/*
 * Optional per-window deferred lifecycle request callback table (ABI v1, D-04).
 * All callbacks execute on the UI thread under `in_host_callback` reentrancy
 * protection; hosts MUST NOT synchronously re-enter MoonBit inside callbacks
 * (any reentrant MoonBit call returns `PRISM_ERR_REENTRANCY`) and instead
 * enqueue/defer OS window or child popup creation/resize/close mutations.
 * Borrowed UTF-16 slices (`title_utf16`) are valid ONLY for the duration of
 * the callback.
 */
typedef int32_t (*prism_window_request_open_window_fn)(
    void *user_data,
    uint64_t window_handle,
    int32_t app_kind,
    double width,
    double height,
    const uint16_t *title_utf16,
    int32_t title_utf16_len,
    uint32_t flags);

typedef int32_t (*prism_window_request_open_child_popup_fn)(
    void *user_data,
    uint64_t parent_window_handle,
    int32_t popup_id,
    double x,
    double y,
    double width,
    double height,
    uint32_t flags);

typedef int32_t (*prism_window_request_update_child_popup_frame_fn)(
    void *user_data,
    uint64_t parent_window_handle,
    int32_t popup_id,
    double x,
    double y,
    double width,
    double height,
    int32_t visible);

typedef int32_t (*prism_window_request_set_window_title_fn)(
    void *user_data,
    uint64_t window_handle,
    const uint16_t *title_utf16,
    int32_t title_utf16_len);

typedef int32_t (*prism_window_request_close_window_fn)(
    void *user_data,
    uint64_t window_handle,
    int32_t force);

typedef int32_t (*prism_window_request_set_window_appearance_fn)(
    void *user_data,
    uint64_t window_handle,
    int32_t appearance_tag);

typedef int32_t (*prism_window_request_open_window_with_token_fn)(
    void *user_data,
    uint64_t window_handle,
    int32_t app_kind,
    double width,
    double height,
    const uint16_t *title_utf16,
    int32_t title_utf16_len,
    uint32_t flags,
    uint64_t spawn_token);

typedef int32_t (*prism_window_request_raise_window_fn)(
    void *user_data,
    uint64_t window_handle,
    uint64_t target_window_handle);

typedef int32_t (*prism_window_request_focus_native_slot_fn)(
    void *user_data,
    uint64_t window_handle,
    int32_t slot_id);

typedef struct prism_window_lifecycle_vtable {
  uint32_t abi_version;
  uint32_t struct_size;
  void *user_data;
  prism_window_request_open_window_fn request_open_window;
  prism_window_request_open_child_popup_fn request_open_child_popup;
  prism_window_request_update_child_popup_frame_fn request_update_child_popup_frame;
  prism_window_request_set_window_title_fn request_set_window_title;
  prism_window_request_close_window_fn request_close_window;
  prism_window_request_set_window_appearance_fn request_set_window_appearance;
  prism_window_request_open_window_with_token_fn request_open_window_with_token;
  prism_window_request_raise_window_fn request_raise_window;
  prism_window_request_focus_native_slot_fn request_focus_native_slot;
} prism_window_lifecycle_vtable_t;

/*
 * Optional per-window native surface slot update callback table (ABI v1, D-02).
 * `update_bytes` is a borrowed 8-byte aligned little-endian NativeSlotUpdate
 * ("PRMS" v1) buffer valid ONLY for the duration of this callback (`in_host_callback`
 * guard is active; hosts MUST NOT retain the pointer or synchronously re-enter MoonBit).
 */
typedef void (*prism_window_on_native_slot_update_fn)(
    void *user_data,
    uint64_t window_handle,
    const uint8_t *update_bytes,
    int32_t update_len);

typedef struct prism_window_native_slot_vtable {
  uint32_t abi_version;
  uint32_t struct_size;
  void *user_data;
  prism_window_on_native_slot_update_fn on_native_slot_update;
} prism_window_native_slot_vtable_t;

/*
 * Thread-safe cross-thread wake callback registered by native hosts to wake
 * the UI thread run loop (`D-01`). Invoked AFTER releasing internal wake lock
 * and NEVER touches MoonBit Perceus RC.
 * `window_handle` is a 64-bit generational handle or `0ULL` for global broadcast.
 */
typedef void (*prism_wake_fn)(void *user_data, uint64_t window_handle);

int32_t prism_register_wake(
    uint64_t window_handle,
    prism_wake_fn fn,
    void *user_data);
int32_t prism_unregister_wake(
    uint64_t window_handle,
    void *expected_user_data);
int32_t prism_request_frame(uint64_t window_handle);

typedef struct prism_session_diagnostics {
  int32_t delta_clean;
  int32_t layout_clean;
  int32_t scene_strictly_clean;
  int32_t router_strictly_clean;
  int32_t tracked_scene_shaped_texts;
  int32_t tracked_text_nodes;
  int32_t registered_node_cursors;
  int32_t registered_hooks;
  int32_t disposed;
  int32_t is_window_strictly_clean;
  int32_t is_strictly_clean;
  int32_t focus_clean;
  int32_t registered_editors;
  int32_t a11y_clean;
  int32_t shell_clean;
} prism_session_diagnostics_t;

#define PRISM_INTERACTION_KEY_MAX_UTF16 128
#define PRISM_WORKSPACE_KEY_MAX_UTF16 128
#define PRISM_WORKSPACE_TEXT_MAX_UTF16 1024
#define PRISM_DRAG_TEXT_MAX_UTF16 1024
#define PRISM_INITIAL_WINDOW_TITLE_MAX_UTF16 256
#define PRISM_INITIAL_WINDOW_TITLE_MAX_UTF8 772

typedef struct prism_initial_window_config {
  int32_t has_config;
  int32_t platform_tag;
  int32_t window_mode;
  int32_t appearance;
  int32_t vsync_coalescing;
  int32_t caret_blink_ms;
  int32_t title_utf16_len;
  int32_t title_utf8_len;
  double width;
  double height;
  double scale_factor;
  double min_width;
  double min_height;
  double max_width;
  double max_height;
  uint16_t title_utf16[PRISM_INITIAL_WINDOW_TITLE_MAX_UTF16];
  char title_utf8[PRISM_INITIAL_WINDOW_TITLE_MAX_UTF8];
} prism_initial_window_config_t;

typedef struct prism_interaction_state {
  int32_t has_pointer_capture;
  int32_t captured_pointer_id;
  int32_t cursor_kind;
  int32_t has_focused_editor;
  int32_t has_marked_text;
  int32_t marked_start;
  int32_t marked_len;
  int32_t selected_start;
  int32_t selected_len;
  int32_t ime_candidate_valid;
  int32_t trap_depth;
  int32_t focused_key_utf16_len;
  prism_rect_t ime_candidate_rect;
  uint16_t focused_key_utf16[PRISM_INTERACTION_KEY_MAX_UTF16];
  int32_t has_focused_readonly_editor;
  int32_t focused_editor_can_redo;
} prism_interaction_state_t;

typedef struct prism_ime_rect_result {
  int32_t valid;
  int32_t actual_start;
  int32_t actual_len;
  int32_t reserved;
  prism_rect_t world_rect;
} prism_ime_rect_result_t;

typedef struct prism_ime_substring_result {
  int32_t valid;
  int32_t actual_start;
  int32_t actual_len;
  int32_t utf16_len;
} prism_ime_substring_result_t;

typedef struct prism_workspace_snapshot {
  int32_t valid;
  int32_t tree_visible_count;
  int32_t tree_mounted_count;
  int32_t table_item_count;
  int32_t table_mounted_count;
  int32_t table_pinned_count;
  int32_t active_row_key;
  int32_t active_row_index;
  int32_t active_row_mount_count;
  int32_t editor_sel_start;
  int32_t editor_sel_end;
  int32_t editor_has_marked;
  int32_t editor_visible_ime_underlines;
  int32_t editor_caret_visible;
  int32_t modal_open;
  int32_t modal_confirm_count;
  int32_t context_menu_open;
  int32_t cursor_kind;
  int32_t active_scopes;
  int32_t active_layout_nodes;
  int32_t active_scene_nodes;
  int32_t active_shaped_texts;
  double split_first_size;
  double table_scroll_y;
  int32_t focused_key_utf16_len;
  int32_t editor_text_utf16_len;
  int32_t editor_committed_utf16_len;
  int32_t editor_marked_utf16_len;
  int32_t last_menu_action_utf16_len;
  int32_t reserved;
  uint16_t focused_key_utf16[PRISM_WORKSPACE_KEY_MAX_UTF16];
  uint16_t editor_text_utf16[PRISM_WORKSPACE_TEXT_MAX_UTF16];
  uint16_t editor_committed_utf16[PRISM_WORKSPACE_TEXT_MAX_UTF16];
  uint16_t editor_marked_utf16[PRISM_WORKSPACE_TEXT_MAX_UTF16];
  uint16_t last_menu_action_utf16[PRISM_WORKSPACE_KEY_MAX_UTF16];
  int32_t app_menu_command_count;
  int32_t last_app_menu_command_id;
  int32_t menu_can_save;
  int32_t menu_auto_save_checked;
  int32_t menu_rebuild_count;
  int32_t drop_count;
  double drop_dock_scroll_y;
  int32_t last_drop_zone_utf16_len;
  int32_t reserved2;
  uint16_t last_drop_zone_utf16[PRISM_WORKSPACE_KEY_MAX_UTF16];
} prism_workspace_snapshot_t;

typedef struct prism_drag_feedback {
  int32_t drag_active;
  int32_t drop_effect;
  int32_t active_target_id;
  int32_t last_drop_accepted;
  int32_t last_drop_effect;
  int32_t last_drop_target_id;
  int32_t dropped_path_count;
  int32_t dropped_text_utf16_len;
  uint16_t dropped_text_utf16[PRISM_DRAG_TEXT_MAX_UTF16];
} prism_drag_feedback_t;

typedef struct prism_frame_stats {
  int32_t frame_seq;
  int32_t layout_patches;
  int32_t layout_upserts;
  int32_t layout_removes;
  int32_t layout_visited_nodes;
  int32_t layout_cache_hits;
  int32_t text_measure_calls;
  int32_t scene_recomputed_nodes;
  int32_t damage_rect_count;
  int32_t op_count;
  int32_t is_noop;
  int32_t has_damage;
  int32_t has_ops;
  int32_t scene_acquired_count;
  int32_t scene_retired_count;
  int32_t cursor_kind;
  int32_t commit_bytes;
  int32_t reserved;
  double damage_area;
} prism_frame_stats_t;

/* C11 stub registration & out-record readback API (implemented in spine_stub.c) */
int32_t prism_spine_set_host_vtable(const prism_host_vtable_t *vtable);
void prism_spine_clear_host_vtable(void);
int32_t prism_spine_set_window_vtable(const prism_window_host_vtable_t *vtable);
void prism_spine_clear_window_vtable(void);
int32_t prism_spine_set_window_interaction_vtable(
    const prism_window_interaction_vtable_t *vtable);
void prism_spine_clear_window_interaction_vtable(void);
int32_t prism_spine_set_window_a11y_vtable(
    const prism_window_a11y_vtable_t *vtable);
void prism_spine_clear_window_a11y_vtable(void);
int32_t prism_spine_set_window_shell_vtable(
    const prism_window_shell_vtable_t *vtable);
void prism_spine_clear_window_shell_vtable(void);
int32_t prism_spine_set_window_image_vtable(
    const prism_window_image_vtable_t *vtable);
void prism_spine_clear_window_image_vtable(void);
int32_t prism_spine_set_window_overlay_vtable(
    const prism_window_overlay_vtable_t *vtable);
void prism_spine_clear_window_overlay_vtable(void);
int32_t prism_spine_set_window_lifecycle_vtable(
    const prism_window_lifecycle_vtable_t *vtable);
void prism_spine_clear_window_lifecycle_vtable(void);
int32_t prism_spine_set_window_native_slot_vtable(
    const prism_window_native_slot_vtable_t *vtable);
void prism_spine_clear_window_native_slot_vtable(void);
int32_t prism_spine_last_window_error(void);
int32_t prism_spine_read_last_diagnostics(prism_session_diagnostics_t *out_diag);
int32_t prism_spine_read_last_frame_stats(prism_frame_stats_t *out_stats);
int32_t prism_spine_read_last_interaction_state(prism_interaction_state_t *out_state);
int32_t prism_spine_read_last_ime_rect(prism_ime_rect_result_t *out_rect);
int32_t prism_spine_read_last_ime_substring(
    prism_ime_substring_result_t *out_res,
    uint16_t *out_utf16,
    int32_t out_cap);
int32_t prism_spine_read_last_workspace_snapshot(prism_workspace_snapshot_t *out_snap);
int32_t prism_spine_read_last_drag_feedback(prism_drag_feedback_t *out_feedback);
int32_t prism_spine_read_last_dropped_path(
    int32_t index,
    uint16_t *out_utf16,
    int32_t out_cap,
    int32_t *out_len);
int32_t prism_spine_read_last_initial_window_config(
    prism_initial_window_config_t *out_config);

#ifdef __cplusplus
}
#endif

#endif /* PRISM_SPINE_ABI_H */
