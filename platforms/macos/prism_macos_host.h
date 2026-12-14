#ifndef PRISM_MACOS_HOST_H
#define PRISM_MACOS_HOST_H

#include <stddef.h>
#include <stdint.h>

#include "prism_spine_bridge.h"
#include "prism_text_pool.h"
#include "prism_wire.h"

#ifdef __cplusplus
extern "C" {
#endif

typedef enum prism_macos_backend {
  PRISM_MACOS_BACKEND_AUTO = 0,  /* Offscreen MTLTexture when GPU available, else CGBitmapContext */
  PRISM_MACOS_BACKEND_METAL = 1, /* Offscreen MTLTexture active */
  PRISM_MACOS_BACKEND_CG = 2     /* Pure CGBitmapContext persistent backing (headless fallback) */
} prism_macos_backend_t;

typedef struct prism_macos_host_config {
  int32_t app_kind;        /* PRISM_APP_KIND_COUNTER (0) or PRISM_APP_KIND_TOGGLE_BANNER (1) */
  int32_t use_utf16_probe; /* 1 to mount `"A\0😀"` probe session instead of app_kind */
  double logical_width;
  double logical_height;
  double scale_factor;
  prism_macos_backend_t requested_backend;
  uint8_t bg_r;
  uint8_t bg_g;
  uint8_t bg_b;
  uint8_t bg_a;
} prism_macos_host_config_t;

typedef struct prism_macos_host_stats {
  int32_t commit_calls;
  int32_t backing_draw_count;
  int32_t skipped_noop_frames;
  int32_t clear_only_frames;
  int32_t decode_errors;
  int32_t raster_errors;
  int32_t metal_upload_frames;
  int32_t metal_upload_rects;
  int64_t last_metal_upload_pixels;
  int32_t cursor_change_count;
  int32_t current_cursor_kind;
  int32_t last_frame_seq;
  int32_t last_flags;
  int32_t last_damage_count;
  int32_t last_command_count;
  double last_damage_area;
  /* CoreText lifecycle counters */
  int32_t ct_measure_calls;
  int32_t ct_alloc_count;
  int32_t ct_release_count;
  int32_t ct_live_count;
  int32_t ct_draw_calls;
  /* Shared text pool counters */
  int32_t pool_active_count;
  int32_t pool_violation_count;
  /* AppKit headless verification flags */
  int32_t nswindow_created;
  int32_t nswindow_released_when_closed;
  int32_t nsview_is_flipped;
  int32_t nscursor_matches_kind;
  int32_t ns_mouse_events_handled;
  prism_macos_backend_t active_backend;
} prism_macos_host_stats_t;

typedef struct prism_macos_host prism_macos_host_t;

/* Returns sensible defaults: 400x300 @ 1x, AUTO backend, opaque white background. */
prism_macos_host_config_t prism_macos_host_default_config(int32_t app_kind);

/*
 * Creates a headless/offscreen macOS host window (`NSWindow` + flipped `NSView`
 * + CoreText shaper + persistent RGBA8 backing surface + optional `MTLTexture`),
 * registers the C11 vtable with `spine_native`, and mounts the MoonBit session.
 * Note: does not render frame 0 until `prism_macos_host_render_frame` is called.
 */
prism_macos_host_t *prism_macos_host_create(const prism_macos_host_config_t *config);

/* Renders one incremental frame. */
int32_t prism_macos_host_render_frame(prism_macos_host_t *host);

/* Dispatches an encoded HostEvent directly (Resize resizes NSWindow & backing first). */
int32_t prism_macos_host_dispatch_event(
    prism_macos_host_t *host,
    const prism_host_event_t *event);

/*
 * Constructs genuine AppKit `NSEvent` instances and routes them through
 * `[PrismHostView mouseMoved:/mouseDown:/mouseUp:/mouseExited:]` so window-space
 * bottom-left -> flipped view top-left coordinate conversion is exercised live.
 */
int32_t prism_macos_host_send_ns_mouse_move(
    prism_macos_host_t *host,
    double logical_x,
    double logical_y,
    int32_t modifiers);
int32_t prism_macos_host_send_ns_mouse_down(
    prism_macos_host_t *host,
    double logical_x,
    double logical_y,
    int32_t button,
    int32_t click_count,
    int32_t modifiers);
int32_t prism_macos_host_send_ns_mouse_up(
    prism_macos_host_t *host,
    double logical_x,
    double logical_y,
    int32_t button,
    int32_t click_count,
    int32_t modifiers);
int32_t prism_macos_host_send_ns_mouse_exit(prism_macos_host_t *host);

/* Queries MoonBit session diagnostics & last frame stats. */
int32_t prism_macos_host_get_diagnostics(
    const prism_macos_host_t *host,
    prism_session_diagnostics_t *out_diag);
int32_t prism_macos_host_get_frame_stats(
    const prism_macos_host_t *host,
    prism_frame_stats_t *out_stats);

/* Returns current host telemetry, CoreText live count, backend & AppKit state. */
prism_macos_host_stats_t prism_macos_host_get_stats(const prism_macos_host_t *host);

/* Returns physical backing pixel dimensions. */
void prism_macos_host_get_physical_size(
    const prism_macos_host_t *host,
    int32_t *out_width,
    int32_t *out_height);

/*
 * Reads back the full persistent RGBA8 backing surface (`phys_w * phys_h * 4` bytes).
 * When `active_backend == PRISM_MACOS_BACKEND_METAL`, reads directly from `MTLTexture`
 * via `getBytes:bytesPerRow:fromRegion:mipmapLevel:`; otherwise from `CGBitmapContext`.
 */
int32_t prism_macos_host_read_pixels(
    const prism_macos_host_t *host,
    uint8_t *out_rgba,
    size_t out_bytes);

/*
 * Directly rasterizes a validated `prism_frame_commit_view_t` onto the host's
 * persistent backing surface (used for synthetic adversarial tests such as
 * overlapping semi-transparent damage rects verifying single-pass union clipping).
 */
int32_t prism_macos_host_rasterize_commit_for_test(
    prism_macos_host_t *host,
    const prism_frame_commit_view_t *commit);

/*
 * Tears down the MoonBit session (if still alive, draining all retired texts),
 * closes `NSWindow` cleanly under ARC, releases Metal/CG resources, and frees
 * `host`. If `out_final_diag` / `out_final_stats` are non-NULL, populates them
 * with post-teardown state BEFORE freeing `host`. Returns leaked pool count (0 = clean).
 */
size_t prism_macos_host_destroy(
    prism_macos_host_t *host,
    prism_session_diagnostics_t *out_final_diag,
    prism_macos_host_stats_t *out_final_stats);

#ifdef __cplusplus
}
#endif

#endif /* PRISM_MACOS_HOST_H */
