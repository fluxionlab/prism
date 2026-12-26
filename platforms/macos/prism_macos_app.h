#ifndef PRISM_MACOS_APP_H
#define PRISM_MACOS_APP_H

#include <stddef.h>
#include <stdint.h>

#include "prism_macos_host.h"

#ifdef __cplusplus
extern "C" {
#endif

/*
 * Application-level macOS multi-window RunLoop controller (REQ-04, D-05).
 *
 * Manages multiple concurrent `prism_macos_host_t*` windows in a single process,
 * attaches to each host's single-authority deferred lifecycle queue via
 * `prism_macos_host_set_lifecycle_delegate` (never overwriting
 * `prism_bridge_window_set_lifecycle_callbacks`), bridges cross-thread
 * `prism_register_wake` / `prism_request_frame` signals via a main-RunLoop
 * `CFRunLoopSourceRef`, routes `windowShouldClose:` -> `HostEvent::CloseRequested`
 * async close interception, exposes `applicationShouldTerminate:` and external
 * RunLoop Pre/Post Tick hooks, and preserves full `PRISM_MACOS_WINDOW_MODE_HEADLESS`
 * offscreen compatibility and single-window `prism_macos_host_run_loop` compatibility.
 */
typedef struct prism_macos_app prism_macos_app_t;

typedef enum prism_macos_terminate_reply {
  PRISM_MACOS_TERMINATE_CANCEL = 0, /* NSTerminateCancel */
  PRISM_MACOS_TERMINATE_NOW = 1,    /* NSTerminateNow */
  PRISM_MACOS_TERMINATE_LATER = 2   /* NSTerminateLater */
} prism_macos_terminate_reply_t;

typedef struct prism_macos_app_config {
  prism_macos_window_mode_t window_mode; /* HEADLESS (0) default, ONSCREEN (1) */
  int32_t exit_on_last_window_closed;    /* 1 (default): stop RunLoop when last managed window closes */
  int32_t enable_close_interception;     /* 1 (default): route windowShouldClose: -> CloseRequested */
  int32_t install_app_delegate;          /* 1 (default): install NSApplicationDelegate for terminate hook */
  int32_t vsync_coalescing;              /* Default for windows created via request_open_window */
  int32_t enable_split_overlay_plane;    /* Default for windows created via request_open_window */
  int32_t enable_native_slots;           /* Default for windows created via request_open_window */
  prism_macos_backend_t requested_backend;
  prism_macos_appearance_t appearance;
  double default_scale_factor;           /* <= 0 -> inherit parent or 1.0 (HEADLESS) / screen (ONSCREEN) */
  int32_t caret_blink_interval_ms;       /* <= 0 -> disabled in HEADLESS, 530 in ONSCREEN */
} prism_macos_app_config_t;

typedef prism_macos_terminate_reply_t (*prism_macos_app_terminate_fn)(
    void *user_data,
    prism_macos_app_t *app);

typedef void (*prism_macos_app_tick_fn)(
    void *user_data,
    prism_macos_app_t *app);

typedef prism_macos_host_t *(*prism_macos_app_open_window_fn)(
    void *user_data,
    prism_macos_app_t *app,
    prism_macos_host_t *parent_host,
    int32_t app_kind,
    double width,
    double height,
    const char *title_utf8,
    uint32_t flags);

typedef prism_macos_host_t *(*prism_macos_app_open_window_with_token_fn)(
    void *user_data,
    prism_macos_app_t *app,
    prism_macos_host_t *parent_host,
    int32_t app_kind,
    double width,
    double height,
    const char *title_utf8,
    uint32_t flags,
    uint64_t spawn_token);

typedef struct prism_macos_app_stats {
  int32_t window_count;
  int32_t total_windows_created;
  int32_t total_windows_attached;
  int32_t total_windows_closed;
  int32_t lifecycle_open_window_calls;
  int32_t lifecycle_close_window_calls;
  int32_t wake_signals_received;
  int32_t wake_source_fires;
  int32_t wake_frames_rendered;
  int32_t pump_once_calls;
  int32_t pre_tick_calls;
  int32_t post_tick_calls;
  int32_t terminate_hook_calls;
  int32_t terminate_cancelled_count;
  int32_t terminate_allowed_count;
  int32_t close_vetoed_count;
  int32_t close_approved_count;
  int32_t run_loop_exited_on_last_window;
  int32_t run_loop_timed_out;
  int32_t display_link_ticks;
  int32_t fallback_timer_ticks;
  int32_t in_run_loop;
  int32_t lifecycle_raise_window_calls;
  uint64_t last_raised_window_handle;
  int32_t external_drains_scheduled;
  int32_t external_drains_executed;
  int32_t external_drains_discarded_on_destroy;
  int32_t external_drain_busy_deferrals;
} prism_macos_app_stats_t;

/* Default headless multi-window configuration (`HEADLESS`, close interception enabled). */
prism_macos_app_config_t prism_macos_app_default_config(void);

/* Default onscreen interactive multi-window configuration (`ONSCREEN`, VSync coalescing enabled). */
prism_macos_app_config_t prism_macos_app_onscreen_config(void);

/* Creates a multi-window controller and registers its main-RunLoop wake source & observer. */
prism_macos_app_t *prism_macos_app_create(const prism_macos_app_config_t *config);

/*
 * Unregisters all cross-thread wake callbacks (draining any in-flight background calls),
 * tears down and frees all owned managed windows, removes RunLoop source/observer and
 * restores any prior NSApplicationDelegate, and frees `app`.
 * Returns total leaked text pool entries across destroyed owned windows (0 = clean).
 */
size_t prism_macos_app_destroy(prism_macos_app_t *app);

/* Creates a new managed window owned by `app`, registers wake & host->app lifecycle delegate. */
prism_macos_host_t *prism_macos_app_create_window(
    prism_macos_app_t *app,
    const prism_macos_host_config_t *host_config);

/*
 * Attaches an existing `prism_macos_host_t*` to `app`.
 * When `take_ownership != 0`, `app` destroys `host` upon close or `prism_macos_app_destroy`.
 */
int32_t prism_macos_app_attach_window(
    prism_macos_app_t *app,
    prism_macos_host_t *host,
    int32_t take_ownership);

/* Detaches `host` from `app` without destroying it (draining/unregistering wake first). */
int32_t prism_macos_app_detach_window(
    prism_macos_app_t *app,
    prism_macos_host_t *host);

/*
 * Closes a managed window:
 * - `force == 0`: invokes `windowShouldClose:` / `CloseRequested` interception when enabled;
 *   returns 1 if closed, 0 if vetoed by MoonBit, or negative PRISM_ERR_*.
 * - `force != 0`: unconditionally closes the window and returns 1 (or negative PRISM_ERR_*).
 */
int32_t prism_macos_app_close_window(
    prism_macos_app_t *app,
    prism_macos_host_t *host,
    int32_t force);

/* Returns count of currently live (open) managed windows. */
int32_t prism_macos_app_window_count(const prism_macos_app_t *app);

/* Returns the `index`-th live managed window (`0 <= index < window_count`) or NULL. */
prism_macos_host_t *prism_macos_app_window_at(
    const prism_macos_app_t *app,
    int32_t index);

/* Finds a live managed window by generational `window_handle`, or NULL. */
prism_macos_host_t *prism_macos_app_find_window_by_handle(
    const prism_macos_app_t *app,
    uint64_t window_handle);

/* Configures the `applicationShouldTerminate:` decision hook. */
void prism_macos_app_set_terminate_hook(
    prism_macos_app_t *app,
    prism_macos_app_terminate_fn fn,
    void *user_data);

/* Configures paired Pre/Post Tick external RunLoop hooks. */
void prism_macos_app_set_pump_hooks(
    prism_macos_app_t *app,
    prism_macos_app_tick_fn pre_tick_fn,
    prism_macos_app_tick_fn post_tick_fn,
    void *user_data);

/* Configures an optional custom factory for MoonBit `request_open_window` lifecycle requests. */
void prism_macos_app_set_open_window_hook(
    prism_macos_app_t *app,
    prism_macos_app_open_window_fn fn,
    void *user_data);

/*
 * Configures an optional custom factory for MoonBit `request_open_window`
 * lifecycle requests that also receives the 64-bit `spawn_token` (`REQ-02`, `D-02`).
 * Takes precedence over `prism_macos_app_set_open_window_hook` when non-NULL.
 */
void prism_macos_app_set_open_window_with_token_hook(
    prism_macos_app_t *app,
    prism_macos_app_open_window_with_token_fn fn,
    void *user_data);

/*
 * Executes one deterministic pump cycle:
 * Pre-Tick -> drains cross-thread wakes & ticks dirty/timed windows -> waits up to `timeout_ms`
 * (waking immediately on `CFRunLoopSourceSignal`) & drains queued AppKit events -> reaps closed
 * windows -> Post-Tick. Sets `*out_frames_rendered` if non-NULL.
 */
int32_t prism_macos_app_pump_once(
    prism_macos_app_t *app,
    int32_t timeout_ms,
    int32_t *out_frames_rendered);

/*
 * Runs the multi-window AppKit RunLoop (`[NSApp run]`) until `prism_macos_app_stop`,
 * last managed window closes (when `exit_on_last_window_closed != 0`), or `timeout_ms > 0` expires.
 */
int32_t prism_macos_app_run(
    prism_macos_app_t *app,
    int32_t timeout_ms);

/* Requests the active `prism_macos_app_run` loop to exit cleanly and wakes the main RunLoop. */
int32_t prism_macos_app_stop(prism_macos_app_t *app);

/* Drives `applicationShouldTerminate:` on the installed `NSApplicationDelegate` and returns its reply. */
prism_macos_terminate_reply_t prism_macos_app_trigger_should_terminate(
    prism_macos_app_t *app);

/*
 * Returns 1 iff the Spine C -> MoonBit dispatch stack is active or any managed
 * window reports `prism_macos_host_is_busy(host) != 0`; returns 0 when idle or
 * when `app == NULL` (`REQ-03`, `D-03`).
 */
int32_t prism_macos_app_is_busy(const prism_macos_app_t *app);

/*
 * Thread-safe cross-thread safe-point external drain scheduler (`REQ-03`, `D-03`).
 * Safe to invoke from any background thread concurrently with `prism_macos_app_destroy`:
 * validated against a global mutex/condvar live-app registry with `in_flight` draining
 * (never dereferences a destroyed/freed `app`).
 * Queued callbacks execute on the main RunLoop at a non-reentrant safe point
 * (`prism_macos_app_is_busy(app) == 0`) after `pre_tick_fn` as a single bounded
 * snapshot (re-enqueued items defer to the next wakeup cycle), followed immediately
 * by dirty-window rendering in the same wakeup cycle.
 */
int32_t prism_macos_app_schedule_external_drain(
    prism_macos_app_t *app,
    prism_macos_app_tick_fn fn,
    void *user_data);

/* Returns current multi-window controller telemetry. */
prism_macos_app_stats_t prism_macos_app_get_stats(const prism_macos_app_t *app);

/* Returns global atomic count of live `prism_macos_app_t` instances (zero-leak check). */
int32_t prism_macos_app_global_live_count(void);

#ifdef __cplusplus
}
#endif

#endif /* PRISM_MACOS_APP_H */
