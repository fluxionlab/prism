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

/* Host-specific status code returned when rasterization fails due to lost GPU/D2D device or backing surface. */
#define PRISM_ERR_WINDOWS_DEVICE_LOST (-100)

typedef enum prism_windows_backend {
  PRISM_WINDOWS_BACKEND_AUTO = 0,       /* Try D3D11 HW -> fallback D3D11 WARP -> fallback WIC */
  PRISM_WINDOWS_BACKEND_D3D11_HW = 1,   /* D3D11 hardware device + Direct2D 1.1 DeviceContext */
  PRISM_WINDOWS_BACKEND_D3D11_WARP = 2, /* D3D11 D3D_DRIVER_TYPE_WARP + Direct2D 1.1 DeviceContext */
  PRISM_WINDOWS_BACKEND_WIC = 3         /* IWICBitmap + Direct2D software render target */
} prism_windows_backend_t;

typedef struct prism_windows_host_config {
  int32_t app_kind;        /* PRISM_APP_KIND_COUNTER (0) .. PRISM_APP_KIND_LIFECYCLE_PROBE (3) */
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
  /* Q-02 Multi-window, Per-Monitor DPI v2, Live Resize, two-phase ack/reject & recovery telemetry */
  int32_t dpi_awareness_v2_attempted;
  int32_t dpi_awareness_v2_enabled;
  int32_t wrong_handle_callbacks;
  int32_t rejected_frames;
  int32_t device_loss_count;
  int32_t device_loss_rejects;
  int32_t device_recovery_count;
  int32_t wm_entersizemove_count;
  int32_t wm_exitsizemove_count;
  int32_t wm_sizing_count;
  int32_t wm_size_count;
  int32_t wm_dpichanged_count;
  int32_t active_gpu_flights;
  int32_t has_staged_commit;
  int32_t last_acquired_count;
  int32_t last_retired_count;
} prism_windows_host_stats_t;

typedef struct prism_windows_host prism_windows_host_t;

/* Returns sensible defaults: 400x300 @ 1x, AUTO backend, opaque white background. */
prism_windows_host_config_t prism_windows_host_default_config(int32_t app_kind);

/*
 * Creates a headless/offscreen Windows host window (Per-Monitor DPI v2 +
 * Win32 HWND + DirectWrite UTF-16 shaper + Direct2D/D3D11 persistent backing
 * surface with WARP/WIC fallback), registers its per-window generational handle
 * in `prism_spine_bridge` (no global overwrite), and mounts the MoonBit window
 * on the single shared DesktopRuntime.
 * Note: does not render frame 0 until `prism_windows_host_render_frame` is called.
 */
prism_windows_host_t *prism_windows_host_create(const prism_windows_host_config_t *config);

/* Returns the 64-bit generational `WindowHandle` (`(gen << 32) | id`). */
uint64_t prism_windows_host_get_window_handle(const prism_windows_host_t *host);

/* Returns the current active logical-to-physical scale factor of `host`. */
double prism_windows_host_get_scale_factor(const prism_windows_host_t *host);

/*
 * Controls whether `render_frame` / `dispatch_event` automatically rasterizes
 * and acknowledges staged candidates (`defer == 0`, default) or leaves them
 * staged in `candidate_held` for explicit `commit_pending_frame` / `reject_pending_frame`.
 */
void prism_windows_host_set_defer_commit(prism_windows_host_t *host, int32_t defer);

/*
 * Controls whether committing a frame keeps `gpu_in_flight > 0` in an async
 * GPU flight queue until `prism_windows_host_finish_gpu_flights` is called.
 */
void prism_windows_host_set_async_gpu_flight(prism_windows_host_t *host, int32_t enabled);

/* Renders one incremental candidate frame (auto-commits unless `defer_commit == 1`). */
int32_t prism_windows_host_render_frame(prism_windows_host_t *host);

/* Dispatches an encoded HostEvent directly (Resize resizes HWND & backing first with N-03 guard). */
int32_t prism_windows_host_dispatch_event(
    prism_windows_host_t *host,
    const prism_host_event_t *event);

/*
 * Rasterizes the currently staged candidate commit onto the persistent backing,
 * advances `scene_held`, releases `candidate_held`, and explicitly acknowledges
 * the frame with `prism_bridge_window_ack_frame`. If rasterization fails (e.g.
 * `DXGI_ERROR_DEVICE_REMOVED`), rolls back without mutating `scene_held` and
 * rejects the frame.
 */
int32_t prism_windows_host_commit_pending_frame(prism_windows_host_t *host);

/*
 * Explicitly rejects the currently staged candidate frame without altering
 * `scene_held` or backing pixels, and calls `prism_bridge_window_reject_frame`.
 */
int32_t prism_windows_host_reject_pending_frame(prism_windows_host_t *host);

/* Completes all queued async GPU flights, triggering deferred `IUnknown::Release` for retired texts. */
int32_t prism_windows_host_finish_gpu_flights(prism_windows_host_t *host);

/*
 * Injects `DXGI_ERROR_DEVICE_REMOVED` / `D2DERR_RECREATE_TARGET` by tearing down
 * all D3D11/Direct2D/WIC device & backing COM surfaces (`device_valid = 0`).
 * Subsequent mid-flight commits fail with `PRISM_ERR_WINDOWS_DEVICE_LOST` and
 * reject cleanly without corrupting `scene_held`.
 */
int32_t prism_windows_host_inject_device_removed(prism_windows_host_t *host);

/*
 * Recovers from device/surface removal: invokes `prism_bridge_window_surface_lost`,
 * recreates the D3D11/Direct2D device and persistent backing surface, pulls a
 * full-viewport recovery frame via `prism_bridge_window_render_frame`, rasterizes, and acks it.
 */
int32_t prism_windows_host_recover_device(prism_windows_host_t *host);

/*
 * Genuine Win32 modal Live Resize (`WM_ENTERSIZEMOVE`, `WM_SIZING`, `WM_SIZE`,
 * `WM_EXITSIZEMOVE`) and Per-Monitor DPI v2 (`WM_DPICHANGED`) drivers (`D-06`, `N-03`).
 */
int32_t prism_windows_host_begin_live_resize(prism_windows_host_t *host);
int32_t prism_windows_host_live_resize_to(
    prism_windows_host_t *host,
    double logical_width,
    double logical_height);
int32_t prism_windows_host_end_live_resize(prism_windows_host_t *host);

/*
 * Sends genuine `WM_DPICHANGED` with `HIWORD(wparam) = round(new_scale * 96)`
 * and suggested `LPRECT` so `prism_win_wndproc` updates the `HWND` via
 * `SetWindowPos` (with `N-03` guard), rebuilds the persistent backing, invalidates
 * text measurements, and synchronously renders a full frame at `new_scale_factor`.
 */
int32_t prism_windows_host_trigger_dpi_changed(
    prism_windows_host_t *host,
    double new_scale_factor);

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

/* Queries MoonBit window diagnostics & last frame stats. */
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

/* Inspection helpers for verifying four-party text pool & DirectWrite lifecycle in tests. */
int32_t prism_windows_host_find_drawn_text_id_ascii(
    const prism_windows_host_t *host,
    const char *ascii);
int prism_windows_host_last_retired_contains(
    const prism_windows_host_t *host,
    int32_t shaped_text_id);
int prism_windows_host_last_acquired_contains(
    const prism_windows_host_t *host,
    int32_t shaped_text_id);
int prism_windows_host_get_text_holders(
    const prism_windows_host_t *host,
    int32_t shaped_text_id,
    prism_text_holder_counts_t *out_counts);

/*
 * Closes the MoonBit window, Win32 HWND, and D3D11/Direct2D backing surface
 * immediately while keeping `host`'s `text_pool` and `text_engine` alive so
 * queued async GPU flights can finish later via `prism_windows_host_finish_gpu_flights`
 * before `prism_windows_host_destroy`.
 */
int32_t prism_windows_host_close_window(
    prism_windows_host_t *host,
    prism_session_diagnostics_t *out_diag);

/*
 * Tears down the MoonBit window (if still alive, draining all retired texts),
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
