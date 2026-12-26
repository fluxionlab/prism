#ifndef PRISM_SPINE_BRIDGE_H
#define PRISM_SPINE_BRIDGE_H

#include <stddef.h>
#include <stdint.h>

#include "prism_wire.h"

#ifdef __cplusplus
extern "C" {
#endif

typedef struct prism_bridge_rc_stats {
  int64_t moonbit_init_calls;
  int64_t bytes_alloc_count;
  int64_t bytes_decref_count;
  int64_t live_bytes_count;
} prism_bridge_rc_stats_t;

typedef struct prism_window_callbacks {
  void *user_data;
  prism_window_measure_text_fn measure_text;
  prism_window_release_layout_text_fn release_layout_text;
  prism_window_on_frame_commit_fn on_frame_commit;
} prism_window_callbacks_t;

typedef struct prism_window_interaction_callbacks {
  void *user_data;
  prism_window_caret_rect_fn caret_rect;
  prism_window_selection_rects_fn selection_rects;
  prism_window_hit_test_point_fn hit_test_point;
  prism_window_clipboard_write_utf16_fn clipboard_write_utf16;
  prism_window_clipboard_read_utf16_fn clipboard_read_utf16;
} prism_window_interaction_callbacks_t;

typedef struct prism_window_a11y_callbacks {
  void *user_data;
  prism_window_on_a11y_update_fn on_a11y_update;
} prism_window_a11y_callbacks_t;

typedef struct prism_window_shell_callbacks {
  void *user_data;
  prism_window_on_menu_update_fn on_menu_update;
} prism_window_shell_callbacks_t;

typedef struct prism_window_image_callbacks {
  void *user_data;
  prism_window_on_image_update_fn on_image_update;
} prism_window_image_callbacks_t;

typedef struct prism_window_overlay_callbacks {
  void *user_data;
  prism_window_on_overlay_frame_commit_fn on_overlay_frame_commit;
} prism_window_overlay_callbacks_t;

typedef struct prism_window_lifecycle_callbacks {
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
} prism_window_lifecycle_callbacks_t;

typedef struct prism_window_native_slot_callbacks {
  void *user_data;
  prism_window_on_native_slot_update_fn on_native_slot_update;
} prism_window_native_slot_callbacks_t;

typedef struct prism_window_router_stats {
  int64_t registered_windows;
  int64_t dropped_measure_callbacks;
  int64_t dropped_release_callbacks;
  int64_t dropped_commit_callbacks;
  int64_t stale_handle_rejects;
  int64_t dropped_a11y_callbacks;
  int64_t dropped_menu_callbacks;
  int64_t dropped_image_callbacks;
  int64_t dropped_overlay_callbacks;
  int64_t dropped_lifecycle_callbacks;
  int64_t dropped_native_slot_callbacks;
} prism_window_router_stats_t;

/*
 * Initializes the MoonBit native runtime exactly once on the UI thread.
 * Safe to call multiple times (subsequent calls are no-ops).
 */
void prism_bridge_runtime_init(void);

/*
 * Returns 1 iff the UI thread is currently inside any C -> MoonBit `#export_name`
 * bridge call (tracked by a reentrant depth counter across all normal and error
 * return paths), or 0 otherwise. Thread-safe pure-C wake registry wrappers do not
 * affect this counter (`REQ-03`, `D-03`).
 */
int32_t prism_bridge_is_in_dispatch(void);

/* ---- Q-01 Single-session compatibility API ---- */

/* Registers the Q-01 host callback vtable (verifies ABI version and struct size). */
int32_t prism_bridge_set_host_vtable(const prism_host_vtable_t *vtable);
void prism_bridge_clear_host_vtable(void);

/* Creates a business-root session (`0 = counter_app_root`, `1 = toggle_banner_root`). */
int32_t prism_bridge_create_session(
    int32_t app_kind,
    double width,
    double height,
    double scale_factor);

/* Creates the UTF-16 probe session containing `"A\0😀"`. */
int32_t prism_bridge_create_utf16_probe(
    double width,
    double height,
    double scale_factor);

/* Renders one incremental frame for `session_id`. */
int32_t prism_bridge_render_frame(int32_t session_id);

/*
 * Encodes `event` to 56-byte wire format, copies into `moonbit_make_bytes_raw`,
 * calls `#borrow` `prism_spine_dispatch_event_wire`, and unconditionally pairs
 * `moonbit_decref` (including on all error branches).
 */
int32_t prism_bridge_dispatch_event(int32_t session_id, const prism_host_event_t *event);

/*
 * Wraps arbitrary raw bytes (including malformed/truncated/unaligned test payloads)
 * in a true `moonbit_make_bytes_raw` object, dispatches across `#borrow`, and
 * unconditionally calls `moonbit_decref` after return.
 */
int32_t prism_bridge_dispatch_raw_event_bytes(
    int32_t session_id,
    const uint8_t *raw_bytes,
    size_t raw_len);

/* Performs strict no-next-frame teardown and removes the session from the registry. */
int32_t prism_bridge_destroy_session(int32_t session_id);

/* Queries live or most-recently-destroyed session diagnostics / last frame stats. */
int32_t prism_bridge_get_diagnostics(
    int32_t session_id,
    prism_session_diagnostics_t *out_diag);
int32_t prism_bridge_get_last_stats(
    int32_t session_id,
    prism_frame_stats_t *out_stats);

/* Returns count of currently live Q-01 sessions in the MoonBit native registry. */
int32_t prism_bridge_active_session_count(void);

/* ---- Q-02 Multi-window generational router & bridge API (D-01, D-04, N-02) ---- */

/* Installs the global per-window dispatcher v2 vtable into spine_stub.c. */
int32_t prism_bridge_window_router_init(void);

/* Resets dropped-callback and stale-reject telemetry counters (preserves live table). */
void prism_bridge_window_router_reset_stats(void);

/* Returns current multi-window router telemetry counters. */
prism_window_router_stats_t prism_bridge_window_get_router_stats(void);

/* Low-level routing table registration/unregistration keyed by 64-bit `window_handle`. */
int32_t prism_bridge_window_register(
    uint64_t window_handle,
    const prism_window_callbacks_t *callbacks);
int32_t prism_bridge_window_unregister(uint64_t window_handle);

/*
 * Creates a generational window on the single shared `@delta.Runtime` for
 * `app_kind` (`0..4`, or `PRISM_APP_KIND_CUSTOM = 100`) and registers its
 * per-window callbacks in the router table.
 */
int32_t prism_bridge_window_create(
    int32_t app_kind,
    double width,
    double height,
    double scale_factor,
    const prism_window_callbacks_t *callbacks,
    uint64_t *out_handle);

/*
 * Creates a generational window mounting the replaceable custom business root
 * compiled into `src/spine_native/app_entry.mbt` (`prism_window_create_app`)
 * and registers its per-window callbacks in the router table.
 */
int32_t prism_bridge_window_create_app(
    double width,
    double height,
    double scale_factor,
    const prism_window_callbacks_t *callbacks,
    uint64_t *out_handle);

/* Creates a generational UTF-16 probe window (`"A\0😀"`) and registers its callbacks. */
int32_t prism_bridge_window_create_utf16_probe(
    double width,
    double height,
    double scale_factor,
    const prism_window_callbacks_t *callbacks,
    uint64_t *out_handle);

/*
 * Creates a generational window with explicit initial `platform_tag`
 * (`PRISM_PLATFORM_MACOS` or `PRISM_PLATFORM_WINDOWS`) applied BEFORE Run-Once
 * first-frame mount (D-03 / R-05). Preserves existing `prism_bridge_window_create`
 * untouched for 100% ABI compatibility.
 */
int32_t prism_bridge_window_create_with_platform(
    int32_t app_kind,
    double width,
    double height,
    double scale_factor,
    int32_t platform_tag,
    const prism_window_callbacks_t *callbacks,
    uint64_t *out_handle);

/*
 * Creates a generational window mounting `custom_app_root` with explicit initial
 * `platform_tag` (`PRISM_PLATFORM_MACOS` or `PRISM_PLATFORM_WINDOWS`) applied
 * BEFORE Run-Once first-frame mount.
 */
int32_t prism_bridge_window_create_app_with_platform(
    double width,
    double height,
    double scale_factor,
    int32_t platform_tag,
    const prism_window_callbacks_t *callbacks,
    uint64_t *out_handle);

/*
 * Creates a generational window with explicit initial `platform_tag` and opaque
 * `spawn_token` injected BEFORE Run-Once `root(ctx)` executes (`REQ-01`, `D-02`).
 */
int32_t prism_bridge_window_create_with_token(
    int32_t app_kind,
    double width,
    double height,
    double scale_factor,
    int32_t platform_tag,
    uint64_t spawn_token,
    const prism_window_callbacks_t *callbacks,
    uint64_t *out_handle);

/*
 * Creates a generational window mounting `custom_app_root` with explicit initial
 * `platform_tag` and opaque `spawn_token` injected BEFORE `root(ctx)` executes.
 */
int32_t prism_bridge_window_create_app_with_token(
    double width,
    double height,
    double scale_factor,
    int32_t platform_tag,
    uint64_t spawn_token,
    const prism_window_callbacks_t *callbacks,
    uint64_t *out_handle);

/*
 * Creates a generational first-frame platform probe window with explicit initial
 * `platform_tag` (`PRISM_PLATFORM_MACOS` or `PRISM_PLATFORM_WINDOWS`).
 */
int32_t prism_bridge_window_create_platform_probe_with_platform(
    double width,
    double height,
    double scale_factor,
    int32_t platform_tag,
    const prism_window_callbacks_t *callbacks,
    uint64_t *out_handle);

/* Creates a generational image pipeline probe window and registers its callbacks. */
int32_t prism_bridge_window_create_image_probe(
    double width,
    double height,
    double scale_factor,
    const prism_window_callbacks_t *callbacks,
    uint64_t *out_handle);

/*
 * Creates a generational clock/Tooltip/AltGr/ScrollView probe window with
 * explicit initial `platform_tag` (`PRISM_PLATFORM_MACOS` or `PRISM_PLATFORM_WINDOWS`).
 */
int32_t prism_bridge_window_create_clock_probe_with_platform(
    double width,
    double height,
    double scale_factor,
    int32_t platform_tag,
    const prism_window_callbacks_t *callbacks,
    uint64_t *out_handle);

/* Creates a generational wake/close-interception/lifecycle probe window. */
int32_t prism_bridge_window_create_wake_lifecycle_probe(
    double width,
    double height,
    double scale_factor,
    const prism_window_callbacks_t *callbacks,
    uint64_t *out_handle);

/* Creates a generational native surface slot ("PRMS" v1) probe window. */
int32_t prism_bridge_window_create_native_slot_probe(
    double width,
    double height,
    double scale_factor,
    const prism_window_callbacks_t *callbacks,
    uint64_t *out_handle);

/* Creates a generational sandwich/overlay/focus/video probe window (D-06). */
int32_t prism_bridge_window_create_sandwich_probe(
    double width,
    double height,
    double scale_factor,
    const prism_window_callbacks_t *callbacks,
    uint64_t *out_handle);

/* ---- Thread-safe cross-thread wake registry wrappers (D-01, safe from any thread) ---- */
int32_t prism_bridge_register_wake(
    uint64_t window_handle,
    prism_wake_fn fn,
    void *user_data);
int32_t prism_bridge_unregister_wake(
    uint64_t window_handle,
    void *expected_user_data);
int32_t prism_bridge_request_frame(uint64_t window_handle);

/* ---- Deferred lifecycle callbacks & window liveness query (D-04) ---- */
int32_t prism_bridge_window_set_lifecycle_callbacks(
    uint64_t window_handle,
    const prism_window_lifecycle_callbacks_t *callbacks);

/* Returns 1 iff `window_handle` is live, 0 if closed/stale/invalid, or PRISM_ERR_REENTRANCY. */
int32_t prism_bridge_window_is_alive(uint64_t window_handle);

/*
 * Renders one candidate `FrameCommit` for `window_handle`. Does NOT advance
 * `host_confirmed_ids`; caller must invoke `prism_bridge_window_ack_frame` or
 * `prism_bridge_window_reject_frame` after `on_frame_commit` returns.
 */
int32_t prism_bridge_window_render_frame(uint64_t window_handle);

/*
 * Encodes `event` (fixed 56B, 64B PointerWheel, or variable-length UTF-16 LE),
 * wraps in `moonbit_make_bytes_raw`, dispatches across `#borrow`, and
 * unconditionally calls `moonbit_decref`.
 * Unregisters `window_handle` after a successful `HostEvent::Close`.
 */
int32_t prism_bridge_window_dispatch_event(
    uint64_t window_handle,
    const prism_host_event_t *event);

/*
 * Wraps arbitrary raw bytes in `moonbit_make_bytes_raw`, dispatches across `#borrow`
 * to `prism_window_dispatch_event_wire`, and unconditionally calls `moonbit_decref`.
 */
int32_t prism_bridge_window_dispatch_raw_event_bytes(
    uint64_t window_handle,
    const uint8_t *raw_bytes,
    size_t raw_len);

/*
 * Encodes `event` and dispatches it via `prism_window_dispatch_event_only_wire`
 * WITHOUT rendering or emitting a `FrameCommit` (for VSync input coalescing).
 * `HostEvent::Close` still tears down immediately and unregisters `window_handle`.
 */
int32_t prism_bridge_window_dispatch_event_only(
    uint64_t window_handle,
    const prism_host_event_t *event);

/*
 * Wraps arbitrary raw bytes in `moonbit_make_bytes_raw`, dispatches across `#borrow`
 * to `prism_window_dispatch_event_only_wire`, and unconditionally calls `moonbit_decref`.
 */
int32_t prism_bridge_window_dispatch_raw_event_bytes_only(
    uint64_t window_handle,
    const uint8_t *raw_bytes,
    size_t raw_len);

/* Explicitly confirms candidate `frame_seq` for `window_handle`. */
int32_t prism_bridge_window_ack_frame(uint64_t window_handle, int32_t frame_seq);

/* Explicitly rejects candidate `frame_seq` for `window_handle` and marks full viewport dirty. */
int32_t prism_bridge_window_reject_frame(uint64_t window_handle, int32_t frame_seq);

/* ---- Dual-plane overlay separation callbacks, ack/reject & hit-test API (D-03) ---- */

/*
 * Attaches or clears (when `callbacks == NULL`) per-window overlay FrameCommit
 * (`OVERLAY_PLANE`) delivery for a registered `window_handle`.
 */
int32_t prism_bridge_window_set_overlay_callbacks(
    uint64_t window_handle,
    const prism_window_overlay_callbacks_t *callbacks);

/*
 * Enables (`enabled != 0`) or disables (`enabled == 0`) dual-plane overlay
 * separation (`BASE_PLANE` vs `OVERLAY_PLANE`) on `window_handle`.
 * Enabling requires a non-NULL `on_overlay_frame_commit` callback registered
 * for `window_handle` (otherwise returns `PRISM_ERR_NO_VTABLE`).
 */
int32_t prism_bridge_window_set_split_overlay_plane(
    uint64_t window_handle,
    int32_t enabled);

/* Explicitly confirms candidate `frame_seq` on the overlay plane for `window_handle`. */
int32_t prism_bridge_window_ack_overlay_frame(
    uint64_t window_handle,
    int32_t frame_seq);

/* Explicitly rejects candidate `frame_seq` on the overlay plane for `window_handle`. */
int32_t prism_bridge_window_reject_overlay_frame(
    uint64_t window_handle,
    int32_t frame_seq);

/*
 * Non-reentrant overlay hit-test at logical coordinates `(logical_x, logical_y)`.
 * Returns 1 when hitting an active overlay panel or intercepting backdrop, 0 on
 * transparent pass-through areas or non-finite coordinates, or negative `PRISM_ERR_*`.
 */
int32_t prism_bridge_window_hit_test_overlay(
    uint64_t window_handle,
    double logical_x,
    double logical_y);

/* Invokes `AppSession::on_surface_lost()` on `window_handle` without immediately emitting a frame. */
int32_t prism_bridge_window_surface_lost(uint64_t window_handle);

/* Tears down `window_handle`, routes teardown callbacks, and unregisters the handle. */
int32_t prism_bridge_window_destroy(uint64_t window_handle);

/* Queries live or most-recently-destroyed window diagnostics / last frame stats. */
int32_t prism_bridge_window_get_diagnostics(
    uint64_t window_handle,
    prism_session_diagnostics_t *out_diag);
int32_t prism_bridge_window_get_last_stats(
    uint64_t window_handle,
    prism_frame_stats_t *out_stats);

/* ---- Q-05 Per-window interaction callbacks & non-reentrant query API (D-03) ---- */

/*
 * Attaches or clears (when `callbacks == NULL`) optional synchronous TextLayoutQuery
 * and clipboard callbacks for a registered `window_handle`.
 */
int32_t prism_bridge_window_set_interaction_callbacks(
    uint64_t window_handle,
    const prism_window_interaction_callbacks_t *callbacks);

/* Configures platform kind (`PRISM_PLATFORM_MACOS` / `PRISM_PLATFORM_WINDOWS`). */
int32_t prism_bridge_window_set_platform(
    uint64_t window_handle,
    int32_t platform_tag);

/* Queries non-reentrant InteractionState (pointer capture, cursor, IME, FocusTrap). */
int32_t prism_bridge_window_query_interaction_state(
    uint64_t window_handle,
    prism_interaction_state_t *out_state);

/* Queries world-space rectangle for UTF-16 range `(start, len)` in focused editor. */
int32_t prism_bridge_window_query_ime_rect_for_range(
    uint64_t window_handle,
    int32_t start,
    int32_t len,
    prism_ime_rect_result_t *out_rect);

/*
 * Queries UTF-16 substring for range `(start, len)` in focused editor.
 * Always fills `*out_res`; returns PRISM_ERR_BUFFER_TOO_SMALL if `out_utf16` is
 * NULL or `out_cap < out_res->utf16_len` (when valid && utf16_len > 0).
 */
int32_t prism_bridge_window_query_ime_substring(
    uint64_t window_handle,
    int32_t start,
    int32_t len,
    prism_ime_substring_result_t *out_res,
    uint16_t *out_utf16,
    int32_t out_cap);

/* Queries unified WorkspaceSnapshot for a live APP_KIND_WORKSPACE window. */
int32_t prism_bridge_window_query_workspace_snapshot(
    uint64_t window_handle,
    prism_workspace_snapshot_t *out_snap);

/* ---- Q-06 Per-window accessibility update callback & full-reset API (D-04) ---- */

/*
 * Attaches or clears (when `callbacks == NULL`) optional per-window accessibility
 * update delivery for a registered `window_handle`.
 */
int32_t prism_bridge_window_set_a11y_callbacks(
    uint64_t window_handle,
    const prism_window_a11y_callbacks_t *callbacks);

/* Requests a full-reset A11yUpdate on the next rendered frame for `window_handle`. */
int32_t prism_bridge_window_request_a11y_full_reset(uint64_t window_handle);

/* ---- Q-07 Per-window shell (menu) callbacks & drag feedback API (D-03, N-02) ---- */

/*
 * Attaches or clears (when `callbacks == NULL`) optional per-window MenuUpdate
 * ("PRMM" v1) delivery for a registered `window_handle`.
 */
int32_t prism_bridge_window_set_shell_callbacks(
    uint64_t window_handle,
    const prism_window_shell_callbacks_t *callbacks);

/* Requests a full-reset MenuUpdate on the next rendered frame for `window_handle`. */
int32_t prism_bridge_window_request_menu_full_reset(uint64_t window_handle);

/* ---- Per-window ImageUpdate ("PRMI" v1) callbacks & MoonBit image registry API (D-01) ---- */

/*
 * Attaches or clears (when `callbacks == NULL`) optional per-window ImageUpdate
 * ("PRMI" v1) delivery for a registered `window_handle`.
 */
int32_t prism_bridge_window_set_image_callbacks(
    uint64_t window_handle,
    const prism_window_image_callbacks_t *callbacks);

/* Requests a full-reset ImageUpdate on the next rendered frame for `window_handle`. */
int32_t prism_bridge_window_request_image_full_reset(uint64_t window_handle);

/* ---- Per-window NativeSlotUpdate ("PRMS" v1) callbacks (D-02) ---- */

/*
 * Attaches or clears (when `callbacks == NULL`) optional per-window NativeSlotUpdate
 * ("PRMS" v1) delivery for a registered `window_handle`.
 */
int32_t prism_bridge_window_set_native_slot_callbacks(
    uint64_t window_handle,
    const prism_window_native_slot_callbacks_t *callbacks);

/* Requests a full-reset NativeSlotUpdate on the next rendered frame for `window_handle`. */
int32_t prism_bridge_window_request_native_slot_full_reset(uint64_t window_handle);

/*
 * Registers/updates/releases images in MoonBit's `DesktopRuntime` image registry
 * (emitted via `"PRMI"` on the next frame). For register functions, pass `image_id == 0`
 * to auto-allocate; returns the assigned `image_id > 0` or negative `PRISM_ERR_*`.
 */
int32_t prism_bridge_window_register_image_rgba8(
    uint64_t window_handle,
    int32_t image_id,
    int32_t width,
    int32_t height,
    int32_t stride,
    const uint8_t *pixel_bytes,
    size_t pixel_len);
int32_t prism_bridge_window_register_image_encoded(
    uint64_t window_handle,
    int32_t image_id,
    const uint8_t *encoded_bytes,
    size_t encoded_len);
int32_t prism_bridge_window_register_image_file_utf16(
    uint64_t window_handle,
    int32_t image_id,
    const uint16_t *path_utf16,
    int32_t path_utf16_len);
int32_t prism_bridge_window_update_image_rgba8(
    uint64_t window_handle,
    int32_t image_id,
    int32_t width,
    int32_t height,
    int32_t stride,
    const uint8_t *pixel_bytes,
    size_t pixel_len);
int32_t prism_bridge_window_update_image_encoded(
    uint64_t window_handle,
    int32_t image_id,
    const uint8_t *encoded_bytes,
    size_t encoded_len);
int32_t prism_bridge_window_update_image_file_utf16(
    uint64_t window_handle,
    int32_t image_id,
    const uint16_t *path_utf16,
    int32_t path_utf16_len);
int32_t prism_bridge_window_release_image(
    uint64_t window_handle,
    int32_t image_id);

/* Queries non-reentrant DragFeedback (and caches all normalized dropped paths). */
int32_t prism_bridge_window_query_drag_feedback(
    uint64_t window_handle,
    prism_drag_feedback_t *out_feedback);

/*
 * Reads the `index`-th normalized dropped path (UTF-16) cached by the most
 * recent `prism_bridge_window_query_drag_feedback` call (N-02).
 */
int32_t prism_bridge_window_read_dropped_path(
    int32_t index,
    uint16_t *out_utf16,
    int32_t out_cap,
    int32_t *out_len);

/* Returns count of currently open multi-window instances on the shared DesktopRuntime. */
int32_t prism_bridge_window_active_count(void);

/* Returns 1 iff zero windows are open and the shared `@delta.Runtime` reports `is_clean()`. */
int32_t prism_bridge_runtime_is_clean(void);

/* ---- External app window config, monotonic clock & key-handled query API (D-03, D-04) ---- */

/*
 * Queries the optional initial native `WindowConfig` registered via
 * `set_initial_window_config` before OS window creation. Returns PRISM_OK and
 * sets `out_config->has_config` to 1 (configured) or 0 (not configured).
 */
int32_t prism_bridge_query_initial_window_config(
    prism_initial_window_config_t *out_config);

/*
 * Test-probe helper configuring/clearing external root + initial WindowConfig
 * fixtures (`0 = clear`, `1 = v1+dark`, `2 = v2+light`, `3 = v1 only`).
 */
int32_t prism_bridge_probe_configure_external_app(int32_t mode);

/*
 * Monotonically advances `window_handle`'s clock to `now_ms` (`>= 0`).
 * Returns 1 iff any timer or animation produced a state change, 0 if unchanged,
 * or negative `PRISM_ERR_*` (`PRISM_ERR_STALE_WINDOW` increments stale rejects).
 */
int32_t prism_bridge_window_advance_clock(
    uint64_t window_handle,
    int64_t now_ms);

/*
 * Returns 1 iff `window_handle` has pending hover delay timers or unconverged
 * smooth-scroll animations, 0 when idle, or negative `PRISM_ERR_*`.
 */
int32_t prism_bridge_window_has_active_timers(uint64_t window_handle);

/*
 * Returns 1 iff the most recently dispatched event on `window_handle` was a
 * `KeyEvent` consumed by `FocusManager` or `MenuBar` shortcuts, 0 otherwise,
 * or negative `PRISM_ERR_*`.
 */
int32_t prism_bridge_window_last_key_handled(uint64_t window_handle);

/* Returns exact MoonBit runtime init & moonbit_make_bytes_raw/decref balance stats. */
prism_bridge_rc_stats_t prism_bridge_get_rc_stats(void);

#ifdef __cplusplus
}
#endif

#endif /* PRISM_SPINE_BRIDGE_H */
