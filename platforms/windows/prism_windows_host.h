#ifndef PRISM_WINDOWS_HOST_H
#define PRISM_WINDOWS_HOST_H

#include <stddef.h>
#include <stdint.h>

#include "prism_spine_bridge.h"
#include "prism_text_pool.h"
#include "prism_wire.h"

#ifdef __cplusplus
extern "C" {
#endif

typedef enum prism_windows_backend {
  PRISM_WINDOWS_BACKEND_AUTO = 0,       /* Try D3D11 HW -> fallback D3D11 WARP -> fallback WIC */
  PRISM_WINDOWS_BACKEND_D3D11_HW = 1,   /* D3D11 hardware device + Direct2D 1.1 DeviceContext */
  PRISM_WINDOWS_BACKEND_D3D11_WARP = 2, /* D3D11 D3D_DRIVER_TYPE_WARP + Direct2D 1.1 DeviceContext */
  PRISM_WINDOWS_BACKEND_WIC = 3         /* IWICBitmap + Direct2D software render target */
} prism_windows_backend_t;

typedef struct prism_windows_host_config {
  int32_t app_kind;        /* PRISM_APP_KIND_COUNTER (0) or PRISM_APP_KIND_TOGGLE_BANNER (1) */
  int32_t use_utf16_probe; /* 1 to mount `"A\0😀"` probe session instead of app_kind */
  double logical_width;
  double logical_height;
  double scale_factor;
  prism_windows_backend_t requested_backend;
  uint8_t bg_r;
  uint8_t bg_g;
  uint8_t bg_b;
  uint8_t bg_a;
} prism_windows_host_config_t;

typedef struct prism_windows_host_stats {
  int32_t commit_calls;
  int32_t backing_draw_count;
  int32_t skipped_noop_frames;
  int32_t clear_only_frames;
  int32_t decode_errors;
  int32_t raster_errors;
  int32_t cursor_change_count;
  int32_t current_cursor_kind;
  int32_t last_frame_seq;
  int32_t last_flags;
  int32_t last_damage_count;
  int32_t last_command_count;
  double last_damage_area;
  /* DirectWrite COM lifecycle counters */
  int32_t dw_measure_calls;
  int32_t dw_alloc_count;
  int32_t dw_release_count;
  int32_t dw_live_count;
  int32_t dw_nonzero_final_release_count;
  int32_t dw_draw_calls;
  /* Shared text pool counters */
  int32_t pool_active_count;
  int32_t pool_violation_count;
  /* Win32 headless verification flags */
  int32_t hwnd_created;
  int32_t hcursor_matches_kind;
  int32_t wm_setcursor_handled;
  int32_t win32_mouse_events_handled;
  prism_windows_backend_t active_backend;
} prism_windows_host_stats_t;

typedef struct prism_windows_host prism_windows_host_t;

/* Returns sensible defaults: 400x300 @ 1x, AUTO backend, opaque white background. */
prism_windows_host_config_t prism_windows_host_default_config(int32_t app_kind);

/*
 * Creates a headless/offscreen Windows host window (Win32 HWND + DirectWrite
 * UTF-16 shaper + Direct2D/D3D11 persistent backing surface with WARP fallback),
 * registers the C11 vtable with `spine_native`, and mounts the MoonBit session.
 * Note: does not render frame 0 until `prism_windows_host_render_frame` is called.
 */
prism_windows_host_t *prism_windows_host_create(const prism_windows_host_config_t *config);

/* Renders one incremental frame. */
int32_t prism_windows_host_render_frame(prism_windows_host_t *host);

/* Dispatches an encoded HostEvent directly (Resize resizes HWND & backing first). */
int32_t prism_windows_host_dispatch_event(
    prism_windows_host_t *host,
    const prism_host_event_t *event);

/*
 * Sends genuine Win32 window messages (`WM_MOUSEMOVE`, `WM_LBUTTONDOWN`,
 * `WM_LBUTTONUP`, `WM_RBUTTONDOWN`, `WM_RBUTTONUP`, `WM_MOUSELEAVE`) through
 * `SendMessageW(hwnd, ...)` into the host `WndProc`, exercising physical client
 * pixel -> logical coordinate scaling and modifier translation live.
 */
int32_t prism_windows_host_send_win32_mouse_move(
    prism_windows_host_t *host,
    double logical_x,
    double logical_y,
    int32_t modifiers);
int32_t prism_windows_host_send_win32_mouse_down(
    prism_windows_host_t *host,
    double logical_x,
    double logical_y,
    int32_t button,
    int32_t click_count,
    int32_t modifiers);
int32_t prism_windows_host_send_win32_mouse_up(
    prism_windows_host_t *host,
    double logical_x,
    double logical_y,
    int32_t button,
    int32_t click_count,
    int32_t modifiers);
int32_t prism_windows_host_send_win32_mouse_leave(prism_windows_host_t *host);

/* Queries MoonBit session diagnostics & last frame stats. */
int32_t prism_windows_host_get_diagnostics(
    const prism_windows_host_t *host,
    prism_session_diagnostics_t *out_diag);
int32_t prism_windows_host_get_frame_stats(
    const prism_windows_host_t *host,
    prism_frame_stats_t *out_stats);

/* Returns current host telemetry, DirectWrite live count, backend & Win32 state. */
prism_windows_host_stats_t prism_windows_host_get_stats(const prism_windows_host_t *host);

/* Returns physical backing pixel dimensions. */
void prism_windows_host_get_physical_size(
    const prism_windows_host_t *host,
    int32_t *out_width,
    int32_t *out_height);

/*
 * Reads back the full persistent backing surface as RGBA8 (`phys_w * phys_h * 4` bytes),
 * swizzling from BGRA8 staging/WIC memory to RGBA8 for cross-platform pixel parity.
 */
int32_t prism_windows_host_read_pixels(
    const prism_windows_host_t *host,
    uint8_t *out_rgba,
    size_t out_bytes);

/*
 * Directly rasterizes a validated `prism_frame_commit_view_t` onto the host's
 * persistent backing surface (used for synthetic adversarial tests such as
 * overlapping semi-transparent damage rects verifying single-pass union clipping).
 */
int32_t prism_windows_host_rasterize_commit_for_test(
    prism_windows_host_t *host,
    const prism_frame_commit_view_t *commit);

/*
 * Tears down the MoonBit session (if still alive, draining all retired texts),
 * destroys the Win32 HWND, releases Direct2D/D3D11/DirectWrite COM interfaces,
 * and frees `host`. Populates `out_final_diag` / `out_final_stats` BEFORE freeing
 * `host`. Returns leaked pool count (0 = clean).
 */
size_t prism_windows_host_destroy(
    prism_windows_host_t *host,
    prism_session_diagnostics_t *out_final_diag,
    prism_windows_host_stats_t *out_final_stats);

#ifdef __cplusplus
}
#endif

#endif /* PRISM_WINDOWS_HOST_H */
