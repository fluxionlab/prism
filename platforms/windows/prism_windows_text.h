#ifndef PRISM_WINDOWS_TEXT_H
#define PRISM_WINDOWS_TEXT_H

#include <stddef.h>
#include <stdint.h>

#include "prism_text_pool.h"
#include "prism_wire.h"

#ifdef _WIN32
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#include <d2d1_1.h>
#include <d2d1_1helper.h>
#include <dwrite.h>
#endif

#ifdef __cplusplus
extern "C" {
#endif

typedef struct prism_windows_text_stats {
  int32_t measure_calls;
  int32_t dw_alloc_count;
  int32_t dw_release_count;
  int32_t dw_live_count;
  int32_t dw_nonzero_final_release_count;
  int32_t draw_calls;
  int32_t caret_rect_calls;
  int32_t selection_rects_calls;
  int32_t hit_test_calls;
} prism_windows_text_stats_t;

/* Global atomic live count of active DirectWrite shaped text layouts across all windows. */
int32_t prism_windows_text_global_live_count(void);

#ifdef _WIN32

typedef struct prism_windows_shaped_text {
  IDWriteTextLayout *layout;
  int32_t line_count;
  int32_t utf16_len;
  uint16_t *text_utf16;
  double measured_width;
  double measured_height;
  double default_line_height;
  double clip_height; /* > 0 when max_lines truncated layout lines */
  double first_baseline;
  double last_baseline;
  double *line_widths;
  double *line_baselines;
  double *line_ascents;
  double *line_tops;
  double *line_heights;
  int32_t *line_start_utf16;
  int32_t *line_len_utf16;
} prism_windows_shaped_text_t;

typedef struct prism_windows_text_engine {
  IDWriteFactory *dw_factory;
  prism_text_pool_t *pool;
  prism_windows_text_stats_t stats;
  wchar_t locale_name[LOCALE_NAME_MAX_LENGTH];
  wchar_t last_used_locale[LOCALE_NAME_MAX_LENGTH];
  int32_t using_custom_locale;
} prism_windows_text_engine_t;

/* Initializes DirectWrite factory and binds engine to shared `prism_text_pool_t`. */
int32_t prism_windows_text_engine_init(
    prism_windows_text_engine_t *engine,
    prism_text_pool_t *pool);

/* Releases the DirectWrite factory (call only after pool has been drained). */
void prism_windows_text_engine_deinit(prism_windows_text_engine_t *engine);

/*
 * Configures the BCP-47 locale name passed to `IDWriteFactory::CreateTextFormat`
 * (e.g. `L"zh-CN"`, `L"ja-JP"`). Passing `NULL` or `L""` restores the OS default
 * resolved via `GetUserDefaultLocaleName` (fallback `L"en-US"`).
 */
int32_t prism_windows_text_set_locale(
    prism_windows_text_engine_t *engine,
    const wchar_t *locale_utf16);

/* Copies the active locale name into `out_buf` (NUL-terminated). Returns char count or < 0. */
int32_t prism_windows_text_get_locale(
    const prism_windows_text_engine_t *engine,
    wchar_t *out_buf,
    int32_t out_cap);

/* Copies the locale name actually passed to the most recent `CreateTextFormat` call. */
int32_t prism_windows_text_get_last_used_locale(
    const prism_windows_text_engine_t *engine,
    wchar_t *out_buf,
    int32_t out_cap);

/*
 * Physical destruction callback to register with `prism_text_pool_init`.
 * Calls `IUnknown::Release()` on `IDWriteTextLayout` strictly when all four
 * holders reach 0 (`layout_held == 0 && scene_held == 0 && candidate_held == 0
 * && gpu_in_flight == 0`).
 */
void prism_windows_text_destroy_callback(
    void *destroy_ctx,
    int32_t shaped_text_id,
    void *native_obj);

/* Returns 1 iff `shaped` matches the exact ASCII string, 0 otherwise. */
int prism_windows_text_equals_ascii(
    const prism_windows_shaped_text_t *shaped,
    const char *ascii);

/*
 * Measures UTF-16 text with DirectWrite (`IDWriteFactory::CreateTextLayout`
 * taking explicit UTF-16 code unit length, preserving embedded 0x0000 and
 * Emoji surrogate pairs), allocates a positive 31-bit `ShapedTextId` in
 * `engine->pool`, and populates `out_result`.
 */
int32_t prism_windows_text_measure(
    prism_windows_text_engine_t *engine,
    const uint16_t *text_utf16,
    int32_t text_utf16_len,
    const uint16_t *font_family_utf16,
    int32_t font_family_utf16_len,
    const prism_text_measure_params_t *params,
    prism_text_measure_result_t *out_result);

/*
 * Draws a cached DirectWrite `IDWriteTextLayout` into a Direct2D render target
 * using the exact foreground color, baseline alignment, and optional decoration
 * from `op` without re-measuring or re-shaping. When `reusable_brush != NULL`,
 * updates its color in place via `SetColor` instead of creating transient COM brushes.
 */
int32_t prism_windows_text_draw_with_brush(
    prism_windows_text_engine_t *engine,
    ID2D1RenderTarget *rt,
    ID2D1SolidColorBrush *reusable_brush,
    const prism_locus_op_t *op);

int32_t prism_windows_text_draw(
    prism_windows_text_engine_t *engine,
    ID2D1RenderTarget *rt,
    const prism_locus_op_t *op);

/*
 * Zero-reshape synchronous TextLayoutQuery operations on a cached
 * `IDWriteTextLayout` (strictly 1:1 UTF-16 code unit indexing, never splits
 * surrogate pairs, never increments `stats.measure_calls`).
 */
int32_t prism_windows_text_caret_rect(
    prism_windows_text_engine_t *engine,
    int32_t shaped_text_id,
    int32_t utf16_offset,
    int32_t *out_valid,
    prism_rect_t *out_rect);

int32_t prism_windows_text_selection_rects(
    prism_windows_text_engine_t *engine,
    int32_t shaped_text_id,
    int32_t start_utf16,
    int32_t end_utf16,
    prism_rect_t *out_rects,
    int32_t max_rects,
    int32_t *out_count);

int32_t prism_windows_text_hit_test_point(
    prism_windows_text_engine_t *engine,
    int32_t shaped_text_id,
    double local_x,
    double local_y,
    int32_t *out_valid,
    prism_text_hit_result_t *out_hit);

#endif /* _WIN32 */

#ifdef __cplusplus
}
#endif

#endif /* PRISM_WINDOWS_TEXT_H */
