#ifndef PRISM_WINDOWS_HOST_H
#define PRISM_WINDOWS_HOST_H

#include <stddef.h>
#include <stdint.h>

#include "prism_image_pool.h"
#include "prism_spine_bridge.h"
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
#include <imm.h>
#endif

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

typedef enum prism_windows_window_mode {
  PRISM_WINDOWS_WINDOW_MODE_HEADLESS = 0, /* Offscreen/headless CI mode (default) */
  PRISM_WINDOWS_WINDOW_MODE_ONSCREEN = 1  /* Visible interactive HWND + DXGI Flip-Model / GDI present */
} prism_windows_window_mode_t;

typedef enum prism_windows_appearance {
  PRISM_WINDOWS_APPEARANCE_SYSTEM = 0, /* Follow Windows system appearance */
  PRISM_WINDOWS_APPEARANCE_LIGHT = 1,  /* Light titlebar (DWMWA_USE_IMMERSIVE_DARK_MODE = FALSE) */
  PRISM_WINDOWS_APPEARANCE_DARK = 2    /* Dark titlebar (DWMWA_USE_IMMERSIVE_DARK_MODE = TRUE) */
} prism_windows_appearance_t;

typedef struct prism_windows_host_config {
  int32_t app_kind;           /* PRISM_APP_KIND_COUNTER (0) .. PRISM_APP_KIND_WORKSPACE (4), or PRISM_APP_KIND_CUSTOM (100) */
  int32_t use_utf16_probe;    /* 1 to mount `"A\0😀"` probe session instead of app_kind */
  int32_t use_platform_probe; /* 1 to mount first-frame PlatformKind probe with PRISM_PLATFORM_WINDOWS */
  int32_t use_image_probe;    /* 1 to mount image pipeline probe session instead of app_kind */
  int32_t use_clock_probe;    /* 1 to mount clock/Tooltip/AltGr/ScrollView probe session */
  double logical_width;
  double logical_height;
  double scale_factor;
  prism_windows_backend_t requested_backend;
  uint8_t bg_r;
  uint8_t bg_g;
  uint8_t bg_b;
  uint8_t bg_a;
  /* Dual-mode onscreen shell, VSync coalescing & caret blink options (D-02, D-04) */
  prism_windows_window_mode_t window_mode; /* HEADLESS (0) default, ONSCREEN (1) visible window */
  prism_windows_appearance_t appearance;   /* SYSTEM (0) default, LIGHT (1), DARK (2) */
  int32_t vsync_coalescing;                /* 0 = sync per-event render (default), 1 = VSync coalesce */
  const char *title_utf8;                  /* Optional UTF-8 window title (NULL -> "Prism") */
  double min_logical_width;                /* <= 0 -> 1.0 */
  double min_logical_height;               /* <= 0 -> 1.0 */
  double max_logical_width;                /* <= 0 -> 16384.0 */
  double max_logical_height;               /* <= 0 -> 16384.0 */
  int32_t caret_blink_interval_ms;         /* <= 0 -> disabled (default in headless); e.g. 530 onscreen */
  uint64_t spawn_token;                    /* Opaque UInt64 spawn token injected before root(ctx) (REQ-01) */
} prism_windows_host_config_t;

typedef struct prism_win_imm_candidate_record {
  int32_t valid;
  int32_t index;
  int32_t style;
  int32_t pt_x;
  int32_t pt_y;
  int32_t rc_left;
  int32_t rc_top;
  int32_t rc_right;
  int32_t rc_bottom;
} prism_win_imm_candidate_record_t;

#ifdef _WIN32
/*
 * Thin injectable IMM32 operations table (D-06).
 * Production default binds directly to Win32 `imm32.lib` APIs
 * (`ImmGetContext`, `ImmReleaseContext`, `ImmGetCompositionStringW`,
 * `ImmSetCandidateWindow`). Headless tests may inject deterministic
 * composition strings and inspect physical-DPI `CANDIDATEFORM` coordinates
 * while routing genuine `SendMessageW(hwnd, WM_IME_*, ...)` through `WndProc`.
 */
typedef struct prism_win_imm_ops {
  void *user_data;
  HIMC (*get_context)(void *user_data, HWND hwnd);
  BOOL (*release_context)(void *user_data, HWND hwnd, HIMC himc);
  LONG (*get_composition_string)(
      void *user_data,
      HIMC himc,
      DWORD index,
      LPVOID buf,
      DWORD buf_len);
  BOOL (*set_candidate_window)(
      void *user_data,
      HIMC himc,
      LPCANDIDATEFORM candidate);
  /* Optional (NULL defaults to real Win32 ImmAssociateContextEx, PRISM-P1-02 / D-02). */
  BOOL (*associate_context_ex)(
      void *user_data,
      HWND hwnd,
      HIMC himc,
      DWORD flags);
  /* Optional (NULL defaults to real Win32 ImmNotifyIME, REQ-05 / D-05). */
  BOOL (*notify_ime)(
      void *user_data,
      HIMC himc,
      DWORD action,
      DWORD index,
      DWORD value);
} prism_win_imm_ops_t;
#endif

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
  int32_t dw_caret_rect_calls;
  int32_t dw_selection_rects_calls;
  int32_t dw_hit_test_calls;
  /* Shared text pool counters */
  int32_t pool_active_count;
  int32_t pool_violation_count;
  /* Win32 headless verification flags */
  int32_t hwnd_created;
  int32_t hcursor_matches_kind;
  int32_t wm_setcursor_handled;
  int32_t win32_mouse_events_handled;
  int32_t wm_key_events_handled;
  int32_t wm_char_events_handled;
  int32_t wm_wheel_events_handled;
  int32_t wm_ime_events_handled;
  int32_t ime_candidate_updates;
  int32_t set_capture_calls;
  int32_t release_capture_calls;
  int32_t wm_capturechanged_count;
  int32_t track_mouse_event_calls;
  int32_t wm_mouseleave_count;
  int32_t clipboard_write_calls;
  int32_t clipboard_read_calls;
  int32_t win32_clipboard_os_ops;
  int32_t clipboard_fallback_ops;
  int32_t has_pointer_capture;
  int32_t captured_pointer_id;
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
  /* Q-06 Windows UIAutomation accessibility telemetry */
  int32_t a11y_update_calls;
  int32_t a11y_decode_errors;
  int32_t a11y_live_node_count;
  int32_t a11y_exposed_node_count;
  int32_t a11y_provider_live_count;
  int32_t a11y_global_provider_live_count;
  int32_t a11y_wm_getobject_count;
  int32_t a11y_focus_notifications_posted;
  int32_t a11y_actions_dispatched;
  int32_t a11y_actions_rejected;
  int32_t a11y_reentrancy_errors;
  /* Q-07 Windows native HMENU/HACCEL & COM IDropTarget telemetry */
  int32_t menu_update_calls;
  int32_t menu_decode_errors;
  int32_t menu_live_node_count;
  int32_t menu_hmenu_live_count;
  int32_t menu_global_hmenu_live_count;
  int32_t menu_haccel_live_count;
  int32_t menu_global_haccel_live_count;
  int32_t menu_hmenu_create_count;
  int32_t menu_full_rebuild_count;
  int32_t menu_incremental_sync_count;
  int32_t menu_commands_dispatched;
  int32_t menu_commands_rejected;
  int32_t menu_reentrancy_errors;
  int32_t menu_attached_to_hwnd;
  int32_t dnd_ole_init_hr;
  int32_t dnd_ole_register_hr;
  int32_t dnd_ole_revoke_hr;
  int32_t dnd_registered_with_ole;
  int32_t dnd_drag_enter_count;
  int32_t dnd_drag_over_count;
  int32_t dnd_drag_leave_count;
  int32_t dnd_drop_count;
  int32_t dnd_drop_target_live_count;
  /* Lossless @locus M-03 COM solid brush cache & shared RGBA8 image pool telemetry */
  int32_t solid_brush_create_count;
  int32_t solid_brush_release_count;
  int32_t image_live_count;
  int32_t image_bitmap_alloc_count;
  int32_t image_bitmap_release_count;
  int32_t image_draw_calls;
  int32_t image_update_calls;
  int32_t image_decode_errors;
  int32_t image_wire_upserts_applied;
  int32_t image_wire_removals_applied;
  int32_t image_wire_full_resets;
  /* Phase 2 @locus primitive rasterization telemetry */
  int32_t gradient_draw_calls;
  int32_t path_draw_calls;
  int32_t clip_path_calls;
  int32_t box_shadow_draw_calls;
  /* Dual-mode onscreen shell, DXGI Flip-Model / GDI present, VSync coalescing & timers (D-04) */
  prism_windows_window_mode_t window_mode;
  prism_windows_appearance_t active_appearance;
  int32_t hwnd_is_visible;
  int32_t dwm_dark_mode_applied;
  int32_t dwm_dark_mode_value;
  int32_t dwm_dark_mode_hr;
  int32_t wm_getminmaxinfo_count;
  int32_t wm_mbutton_events_handled;
  int32_t wm_xbutton_events_handled;
  int32_t wm_paint_count;
  int32_t dxgi_swapchain_active;
  int32_t dxgi_swapchain_live_count;
  int32_t dxgi_present_frames;
  int32_t dxgi_present_full_frames;
  int32_t dxgi_present_dirty_rect_frames;
  int32_t dxgi_last_present_dirty_rects;
  int32_t dxgi_resize_buffers_count;
  int32_t gdi_present_frames;
  int32_t vsync_coalescing_enabled;
  int32_t coalesced_input_events;
  int32_t vsync_ticks_fired;
  int32_t vsync_frames_rendered;
  int32_t vsync_timer_ticks;
  int32_t caret_blink_interval_ms;
  int32_t caret_blink_timer_active;
  int32_t caret_blink_ticks;
  int32_t live_resize_sync_frames;
  int32_t window_close_requested;
  int32_t run_loop_timed_out;
  /* M-03.1 REQ-02/REQ-04/REQ-05/REQ-06/REQ-07 telemetry */
  int32_t wm_keydown_processkey_filtered;
  int32_t wm_char_altgr_events_dispatched;
  int32_t editor_priority_shortcuts_handled;
  int32_t device_auto_recovery_attempts;
  int32_t device_auto_recovery_failures;
  int32_t device_recovery_halted;
  int32_t last_device_recovery_error;
  int32_t vsync_timer_active;
  int32_t window_has_focus;
  int32_t has_focused_editor;
  /* Monotonic clock, active timer/animation & AltGr shortcut suppression telemetry (REQ-04, D-04) */
  int32_t has_active_timers;
  int32_t clock_advance_calls;
  int32_t clock_advance_changes;
  int32_t vsync_skipped_idle_ticks;
  int64_t last_synced_clock_ms;
  int32_t wm_char_altgr_suppressed_count;
  /* System appearance & lifecycle callback telemetry (M-03.2 F-04, M-01 REQ-01/REQ-02) */
  int32_t system_appearance_is_dark;
  int32_t system_appearance_events_sent;
  int32_t wm_settingchange_count;
  int32_t lifecycle_appearance_requests;
  int32_t lifecycle_drained_count;
  int32_t has_focused_readonly_editor;
  int32_t lifecycle_open_window_requests;
  uint64_t last_open_window_spawn_token;
  int32_t lifecycle_raise_window_requests;
  int32_t raise_window_calls;
  uint64_t last_raised_window_handle;
  int32_t lifecycle_focus_native_slot_requests;
  int32_t last_focused_native_slot_id;
  /* PRISM-P1-01 & PRISM-P1-02 lifecycle title/close & HIMC dynamic disassociation telemetry */
  int32_t lifecycle_set_title_requests;
  int32_t lifecycle_set_title_applied;
  int32_t lifecycle_close_window_requests;
  int32_t lifecycle_close_window_applied;
  int32_t last_close_window_force;
  int32_t himc_disassociate_count;
  int32_t himc_restore_count;
  int32_t ime_start_blocked_count;
  /* M-02 (REQ-05, D-05): Dual-editor direct-click OS IME cancel telemetry */
  int32_t ime_editor_switch_cancel_count;
} prism_windows_host_stats_t;

typedef struct prism_windows_host prism_windows_host_t;

/* Returns sensible headless defaults: 400x300 @ 1x, AUTO backend, opaque white background. */
prism_windows_host_config_t prism_windows_host_default_config(int32_t app_kind);

/* Returns onscreen interactive defaults: 1024x680, ONSCREEN, VSync coalescing, 530ms blink. */
prism_windows_host_config_t prism_windows_host_onscreen_config(int32_t app_kind);

/* Applies registered initial WindowConfig defaults (if `init_cfg->has_config == 1`) to `cfg`. */
void prism_windows_host_apply_initial_window_config(
    prism_windows_host_config_t *cfg,
    const prism_initial_window_config_t *init_cfg);

/* Deterministic monotonic clock override (`now_ms >= 0`) for millisecond-exact timer/scroll tests. */
int32_t prism_windows_host_set_clock_override_ms(
    prism_windows_host_t *host,
    int32_t enabled,
    int64_t now_ms);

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
 * Dispatches an encoded HostEvent via `dispatch_event_only` WITHOUT rendering or
 * committing a frame, marking `needs_frame` for the next VSync tick. Keeps Win32
 * pointer capture (`SetCapture`/`ReleaseCapture`) and IME candidate coords synced
 * immediately (N-03). `HostEvent::Close` still tears down immediately.
 */
int32_t prism_windows_host_dispatch_event_only(
    prism_windows_host_t *host,
    const prism_host_event_t *event);

/* Runtime window shell controls (title, size constraints, appearance, VSync, blink timer, Win32 loop). */
int32_t prism_windows_host_set_title(prism_windows_host_t *host, const char *title_utf8);
int32_t prism_windows_host_get_title(
    const prism_windows_host_t *host,
    char *out_utf8,
    size_t out_cap);
int32_t prism_windows_host_set_size_constraints(
    prism_windows_host_t *host,
    double min_logical_width,
    double min_logical_height,
    double max_logical_width,
    double max_logical_height);
int32_t prism_windows_host_get_size_constraints(
    const prism_windows_host_t *host,
    double *out_min_w,
    double *out_min_h,
    double *out_max_w,
    double *out_max_h);
int32_t prism_windows_host_set_appearance(
    prism_windows_host_t *host,
    prism_windows_appearance_t appearance);
int32_t prism_windows_host_set_system_dark_override_for_test(
    prism_windows_host_t *host,
    int32_t enabled,
    int32_t is_dark);
int32_t prism_windows_host_send_win32_setting_change(
    prism_windows_host_t *host,
    const char *section_ascii);
int32_t prism_windows_host_set_vsync_coalescing(
    prism_windows_host_t *host,
    int32_t enabled);
int32_t prism_windows_host_set_caret_blink_interval_ms(
    prism_windows_host_t *host,
    int32_t interval_ms);

/*
 * Consumes `needs_frame` (if set) and renders+presents at most ONE frame.
 * Sets `*out_rendered = 1` if a frame was rendered, else `0`.
 */
int32_t prism_windows_host_tick_vsync(
    prism_windows_host_t *host,
    int32_t *out_rendered);

/* Requests the active `prism_windows_host_run_loop` to stop and wakes `GetMessageW`. */
int32_t prism_windows_host_request_close(prism_windows_host_t *host);

/*
 * Runs the standard Win32 `GetMessageW`/`TranslateAcceleratorW`/`TranslateMessage`/`DispatchMessageW`
 * interactive message pump with a 16ms VSync coalescing `SetTimer` and `SetTimer` caret blink driver.
 * - `smoke_exit_after_frames > 0`: exits automatically once at least N frames have been
 *   rendered/presented during the loop (and >= 1 blink tick if blink timer is active).
 * - `timeout_ms > 0`: safety upper bound stopping the loop gracefully on headless CI VMs.
 */
int32_t prism_windows_host_run_loop(
    prism_windows_host_t *host,
    int32_t smoke_exit_after_frames,
    int32_t timeout_ms);

/*
 * Presents the current backing surface via the GDI `SetDIBitsToDevice` fallback path
 * into an offscreen top-down 32bpp DIB section and reads back RGBA8 pixels to verify
 * non-inverted top-down orientation parity without leaking GDI handles.
 */
int32_t prism_windows_host_capture_gdi_fallback_dib(
    prism_windows_host_t *host,
    uint8_t *out_rgba,
    size_t out_bytes);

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
int32_t prism_windows_host_set_fail_device_recovery_for_test(
    prism_windows_host_t *host,
    int32_t fail_enabled);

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

/*
 * Sends genuine Win32 `WM_MOUSEWHEEL` / `WM_MOUSEHWHEEL` (with `ClientToScreen`
 * coordinates converted back via `ScreenToClient` in `WndProc`), keyboard
 * (`WM_KEYDOWN` / `WM_KEYUP` / `WM_CHAR`), capture loss (`WM_CAPTURECHANGED`),
 * and IMM32 (`WM_IME_STARTCOMPOSITION` / `WM_IME_COMPOSITION` / `WM_IME_ENDCOMPOSITION`)
 * messages through `SendMessageW(hwnd, ...)`.
 */
int32_t prism_windows_host_send_win32_mouse_wheel(
    prism_windows_host_t *host,
    double logical_x,
    double logical_y,
    double logical_delta_x,
    double logical_delta_y,
    int32_t modifiers);
int32_t prism_windows_host_send_win32_key_down(
    prism_windows_host_t *host,
    uint32_t vk,
    int32_t modifiers,
    int32_t is_repeat);
int32_t prism_windows_host_send_win32_key_up(
    prism_windows_host_t *host,
    uint32_t vk,
    int32_t modifiers);
int32_t prism_windows_host_send_win32_char(
    prism_windows_host_t *host,
    uint16_t utf16_unit,
    int32_t modifiers);
int32_t prism_windows_host_send_win32_capture_changed(prism_windows_host_t *host);
int32_t prism_windows_host_send_win32_ime_start(prism_windows_host_t *host);
int32_t prism_windows_host_send_win32_ime_composition(
    prism_windows_host_t *host,
    uint32_t gcs_flags);
int32_t prism_windows_host_send_win32_ime_end(prism_windows_host_t *host);
int32_t prism_windows_host_send_caret_blink_tick(prism_windows_host_t *host);
int32_t prism_windows_host_send_workspace_action(
    prism_windows_host_t *host,
    int32_t action,
    int32_t arg0,
    int32_t arg1);
int32_t prism_windows_host_send_win32_focus_change(
    prism_windows_host_t *host,
    int32_t focused);
int32_t prism_windows_is_standard_edit_shortcut(uint32_t vk, int32_t modifiers);
int32_t prism_windows_host_should_route_standard_edit_shortcut(
    const prism_windows_host_t *host,
    uint32_t vk,
    int32_t modifiers);
void prism_windows_host_note_editor_priority_shortcut(prism_windows_host_t *host);
int32_t prism_windows_host_apply_menu_update_for_test(
    prism_windows_host_t *host,
    const uint8_t *update_bytes,
    int32_t update_len);

#ifdef _WIN32
/* Installs optional injectable IMM32 ops (NULL restores default real imm32.lib ops). */
int32_t prism_windows_host_set_imm_ops(
    prism_windows_host_t *host,
    const prism_win_imm_ops_t *ops);

/*
 * Configures the DirectWrite BCP-47 locale for `host` (e.g. `L"zh-CN"`, `L"ja-JP"`).
 * Passing `NULL` or `L""` restores the OS default resolved via `GetUserDefaultLocaleName`.
 */
int32_t prism_windows_host_set_text_locale(
    prism_windows_host_t *host,
    const wchar_t *locale_utf16);
int32_t prism_windows_host_get_text_locale(
    const prism_windows_host_t *host,
    wchar_t *out_buf,
    int32_t out_cap);
int32_t prism_windows_host_get_last_used_text_locale(
    const prism_windows_host_t *host,
    wchar_t *out_buf,
    int32_t out_cap);
#endif

/* Shared RGBA8 image pool registration & global COM/image live counters (M-03). */
int32_t prism_windows_host_register_image_rgba8(
    prism_windows_host_t *host,
    int32_t width,
    int32_t height,
    const uint8_t *rgba8_pixels,
    int32_t stride_bytes,
    int32_t *out_image_id);
int32_t prism_windows_host_register_image_rgba8_with_id(
    prism_windows_host_t *host,
    int32_t image_id,
    int32_t width,
    int32_t height,
    const uint8_t *rgba8_pixels,
    int32_t stride_bytes);
int32_t prism_windows_host_release_image(
    prism_windows_host_t *host,
    int32_t image_id);
size_t prism_windows_host_image_live_count(const prism_windows_host_t *host);
int32_t prism_windows_host_global_image_live_count(void);
int32_t prism_windows_host_global_d2d_bitmap_live_count(void);
int32_t prism_windows_host_apply_image_update_for_test(
    prism_windows_host_t *host,
    const uint8_t *update_bytes,
    int32_t update_len);
int32_t prism_windows_host_get_image_pixel_for_test(
    const prism_windows_host_t *host,
    int32_t image_id,
    int32_t x,
    int32_t y,
    uint8_t out_rgba[4]);
int32_t prism_windows_host_global_solid_brush_live_count(void);
int32_t prism_windows_host_global_swapchain_live_count(void);

/* Returns the most recent physical-DPI `CANDIDATEFORM` sent to `ImmSetCandidateWindow`. */
int32_t prism_windows_host_get_last_ime_candidate(
    const prism_windows_host_t *host,
    prism_win_imm_candidate_record_t *out_rec);

/* Direct Win32 `CF_UNICODETEXT` clipboard helpers (sharing bounded retry protection). */
int32_t prism_windows_host_clipboard_write_utf16(
    prism_windows_host_t *host,
    const uint16_t *text_utf16,
    int32_t text_utf16_len);
int32_t prism_windows_host_clipboard_read_utf16(
    prism_windows_host_t *host,
    uint16_t *out_utf16,
    int32_t out_cap,
    int32_t *out_len);

/* Non-reentrant interaction, IME, and unified WorkspaceSnapshot queries (D-03, D-04). */
int32_t prism_windows_host_query_interaction_state(
    const prism_windows_host_t *host,
    prism_interaction_state_t *out_state);
int32_t prism_windows_host_query_ime_rect_for_range(
    const prism_windows_host_t *host,
    int32_t start,
    int32_t len,
    prism_ime_rect_result_t *out_rect);
int32_t prism_windows_host_query_ime_substring(
    const prism_windows_host_t *host,
    int32_t start,
    int32_t len,
    prism_ime_substring_result_t *out_res,
    uint16_t *out_utf16,
    int32_t out_cap);
int32_t prism_windows_host_query_workspace_snapshot(
    const prism_windows_host_t *host,
    prism_workspace_snapshot_t *out_snap);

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
