#ifndef PRISM_MACOS_TEXT_H
#define PRISM_MACOS_TEXT_H

#include <CoreGraphics/CoreGraphics.h>
#include <CoreText/CoreText.h>
#include <stddef.h>
#include <stdint.h>

#include "prism_text_pool.h"
#include "prism_wire.h"

#ifdef __cplusplus
extern "C" {
#endif

typedef struct prism_macos_text_stats {
  int32_t measure_calls;
  int32_t ct_alloc_count;
  int32_t ct_release_count;
  int32_t ct_live_count;
  int32_t ct_retain_anomalies;
  int32_t draw_calls;
  int32_t caret_rect_calls;
  int32_t selection_rects_calls;
  int32_t hit_test_calls;
} prism_macos_text_stats_t;

typedef struct prism_macos_shaped_text {
  CTFontRef font;
  CTFrameRef frame;
  int32_t ct_line_count;
  int32_t line_count;
  int32_t utf16_len;
  uint16_t *text_utf16;
  double *line_x;
  double *line_baseline_y;
  double *line_top;
  double *line_height;
  double *line_width;
  int32_t *line_start_utf16;
  int32_t *line_len_utf16;
  double default_line_height;
  double measured_width;
  double measured_height;
  double first_baseline;
  double last_baseline;
} prism_macos_shaped_text_t;

typedef struct prism_macos_text_engine {
  prism_text_pool_t *pool;
  prism_macos_text_stats_t stats;
} prism_macos_text_engine_t;

/* Initializes engine pointing at a shared `prism_text_pool_t`. */
void prism_macos_text_engine_init(
    prism_macos_text_engine_t *engine,
    prism_text_pool_t *pool);

/*
 * Physical destruction callback to register with `prism_text_pool_init`.
 * Releases retained `CTFrameRef` and `CTFontRef` via `CFRelease` strictly when
 * `layout_held == 0 && scene_held == 0 && candidate_held == 0 && gpu_in_flight == 0`.
 */
void prism_macos_text_destroy_callback(
    void *destroy_ctx,
    int32_t shaped_text_id,
    void *native_obj);

/* Returns 1 iff `shaped` matches the exact ASCII string, 0 otherwise. */
int prism_macos_text_equals_ascii(
    const prism_macos_shaped_text_t *shaped,
    const char *ascii);

/*
 * Measures UTF-16 text with CoreText (`CFStringCreateWithCharacters`),
 * allocates a positive 31-bit `ShapedTextId` in `engine->pool`, and populates
 * `out_result` in top-down logical coordinates.
 */
int32_t prism_macos_text_measure(
    prism_macos_text_engine_t *engine,
    const uint16_t *text_utf16,
    int32_t text_utf16_len,
    const uint16_t *font_family_utf16,
    int32_t font_family_utf16_len,
    const prism_text_measure_params_t *params,
    prism_text_measure_result_t *out_result);

/*
 * Draws a cached CoreText shaped paragraph into a top-left-origin (+Y down)
 * CGContext, cancelling the Y-flip via text matrix so glyphs render upright
 * with the exact foreground color and optional decoration from `op`.
 */
int32_t prism_macos_text_draw(
    prism_macos_text_engine_t *engine,
    CGContextRef cg,
    const prism_locus_op_t *op);

/*
 * Zero-reshape synchronous CoreText layout queries operating directly on the
 * cached `CTFrameRef` and line arrays for `shaped_text_id`.
 * All coordinates are top-left origin (+Y down), strictly UTF-16 code unit
 * indexed (with surrogate pair boundary protection).
 */
int32_t prism_macos_text_caret_rect(
    prism_macos_text_engine_t *engine,
    int32_t shaped_text_id,
    int32_t utf16_offset,
    int32_t *out_valid,
    prism_rect_t *out_rect);

int32_t prism_macos_text_selection_rects(
    prism_macos_text_engine_t *engine,
    int32_t shaped_text_id,
    int32_t start_utf16,
    int32_t end_utf16,
    prism_rect_t *out_rects,
    int32_t max_rects,
    int32_t *out_count);

int32_t prism_macos_text_hit_test_point(
    prism_macos_text_engine_t *engine,
    int32_t shaped_text_id,
    double local_x,
    double local_y,
    int32_t *out_valid,
    prism_text_hit_result_t *out_hit);

/* Returns global atomic count of currently live CoreText shaped objects across all windows. */
int32_t prism_macos_text_global_live_count(void);

/* Returns global atomic count of CoreText frames whose CFGetRetainCount != 1 before final CFRelease. */
int32_t prism_macos_text_global_retain_anomalies(void);

#ifdef __cplusplus
}
#endif

#endif /* PRISM_MACOS_TEXT_H */
