#ifndef PRISM_SPINE_ABI_H
#define PRISM_SPINE_ABI_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

#define PRISM_SPINE_ABI_VERSION 1U

/* Built-in business root kinds matching src/app/roots.mbt */
#define PRISM_APP_KIND_COUNTER 0
#define PRISM_APP_KIND_TOGGLE_BANNER 1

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

typedef struct prism_session_diagnostics {
  int32_t delta_clean;
  int32_t layout_clean;
  int32_t scene_strictly_clean;
  int32_t router_strictly_clean;
  int32_t tracked_scene_shaped_texts;
  int32_t registered_node_cursors;
  int32_t registered_hooks;
  int32_t disposed;
  int32_t is_strictly_clean;
} prism_session_diagnostics_t;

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
int32_t prism_spine_read_last_diagnostics(prism_session_diagnostics_t *out_diag);
int32_t prism_spine_read_last_frame_stats(prism_frame_stats_t *out_stats);

#ifdef __cplusplus
}
#endif

#endif /* PRISM_SPINE_ABI_H */
