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
  int32_t draw_calls;
} prism_macos_text_stats_t;

typedef struct prism_macos_shaped_text {
  CTFontRef font;
  CTFrameRef frame;
  int32_t line_count;
  int32_t utf16_len;
  uint16_t *text_utf16;
  double *line_x;
  double *line_baseline_y;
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

#ifdef __cplusplus
}
#endif

#endif /* PRISM_MACOS_TEXT_H */
