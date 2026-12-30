#ifndef PRISM_MACOS_HOST_H
#define PRISM_MACOS_HOST_H

#include <stddef.h>
#include <stdint.h>

#include "prism_image_pool.h"
#include "prism_native_slot_tree.h"
#include "prism_spine_bridge.h"
#include "prism_text_pool.h"
#include "prism_wire.h"

#ifdef __OBJC__
@class NSEvent;
@class NSPanel;
@class NSView;
#endif

#ifdef __cplusplus
extern "C" {
#endif

/* Host-specific status code returned when rasterization fails due to lost GPU/backing surface. */
#define PRISM_ERR_MACOS_SURFACE_LOST (-100)

typedef enum prism_macos_backend {
  PRISM_MACOS_BACKEND_AUTO = 0,  /* Offscreen/Onscreen Metal when GPU available, else CGBitmapContext */
  PRISM_MACOS_BACKEND_METAL = 1, /* Metal backing (and CAMetalLayer in Onscreen mode) active */
  PRISM_MACOS_BACKEND_CG = 2     /* Pure CGBitmapContext backing (and CALayer/drawRect: fallback) */
} prism_macos_backend_t;

typedef enum prism_macos_window_mode {
  PRISM_MACOS_WINDOW_MODE_HEADLESS = 0, /* Offscreen/headless CI mode (default) */
  PRISM_MACOS_WINDOW_MODE_ONSCREEN = 1  /* Visible interactive NSWindow + swapchain */
} prism_macos_window_mode_t;

typedef enum prism_macos_appearance {
  PRISM_MACOS_APPEARANCE_SYSTEM = 0, /* Follow macOS system appearance (nil) */
  PRISM_MACOS_APPEARANCE_LIGHT = 1,  /* NSAppearanceNameAqua */
  PRISM_MACOS_APPEARANCE_DARK = 2    /* NSAppearanceNameDarkAqua */
} prism_macos_appearance_t;

typedef struct prism_macos_host_config {
  int32_t app_kind;        /* PRISM_APP_KIND_COUNTER (0) .. PRISM_APP_KIND_WORKSPACE (4), or PRISM_APP_KIND_CUSTOM (100) */
  int32_t use_utf16_probe;    /* 1 to mount `"A\0😀"` probe session instead of app_kind */
  int32_t use_image_probe;    /* 1 to mount image pipeline probe session instead of app_kind */
  int32_t use_clock_probe;    /* 1 to mount clock/Tooltip/AltGr/ScrollView probe session */
  int32_t use_sandwich_probe; /* 1 to mount sandwich/overlay/focus/video probe session */
  int32_t enable_split_overlay_plane; /* 0 = single-plane default; 1 = Layer 0/1/2 dual-plane sandwich */
  int32_t enable_native_slots;        /* 0 = disabled default; 1 = mount Layer 1 PRMS slot containers */
  double logical_width;
  double logical_height;
  double scale_factor;
  prism_macos_backend_t requested_backend;
  uint8_t bg_r;
  uint8_t bg_g;
  uint8_t bg_b;
  uint8_t bg_a;
  int32_t use_isolated_pasteboard; /* 1 to use unique real NSPasteboard released on teardown */
  /* Dual-mode onscreen shell, VSync coalescing & caret blink options (D-02, D-03) */
  prism_macos_window_mode_t window_mode; /* HEADLESS (0) default, ONSCREEN (1) visible window */
  prism_macos_appearance_t appearance;   /* SYSTEM (0) default, LIGHT (1), DARK (2) */
  int32_t vsync_coalescing;              /* 0 = sync per-event render (default), 1 = VSync coalesce */
  const char *title_utf8;                /* Optional UTF-8 window title (NULL -> "Prism") */
  double min_logical_width;              /* <= 0 -> 1.0 */
  double min_logical_height;             /* <= 0 -> 1.0 */
  double max_logical_width;              /* <= 0 -> 16384.0 */
  double max_logical_height;             /* <= 0 -> 16384.0 */
  int32_t caret_blink_interval_ms;       /* <= 0 -> disabled (default in headless); e.g. 530 onscreen */
  int32_t enable_close_interception;     /* 0 = legacy immediate close; 1 = windowShouldClose: -> CloseRequested */
  uint64_t spawn_token;                  /* Opaque UInt64 spawn token injected before root(ctx) (REQ-01) */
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
  int32_t ct_retain_anomalies;
  int32_t ct_draw_calls;
  int32_t ct_caret_rect_calls;
  int32_t ct_selection_rects_calls;
  int32_t ct_hit_test_calls;
  /* Shared text pool counters */
  int32_t pool_active_count;
  int32_t pool_violation_count;
  /* AppKit headless verification flags */
  int32_t nswindow_created;
  int32_t nswindow_released_when_closed;
  int32_t nsview_is_flipped;
  int32_t nsview_conforms_text_input_client;
  int32_t nsview_conforms_dragging_destination;
  int32_t nsview_registered_drag_types_count;
  int32_t nscursor_matches_kind;
  int32_t ns_mouse_events_handled;
  int32_t ns_key_events_handled;
  int32_t ns_scroll_events_handled;
  int32_t ns_ime_events_handled;
  int32_t ns_drag_events_handled;
  int32_t clipboard_write_calls;
  int32_t clipboard_read_calls;
  int32_t has_pointer_capture;
  int32_t captured_pointer_id;
  prism_macos_backend_t active_backend;
  /* Q-02 Multi-window, Live Resize, DPI, two-phase ack/reject & recovery telemetry */
  int32_t wrong_handle_callbacks;
  int32_t rejected_frames;
  int32_t surface_loss_count;
  int32_t surface_loss_rejects;
  int32_t surface_recovery_count;
  int32_t live_resize_start_count;
  int32_t live_resize_end_count;
  int32_t delegate_did_resize_count;
  int32_t view_set_frame_size_count;
  int32_t backing_properties_change_count;
  int32_t active_gpu_flights;
  int32_t has_staged_commit;
  int32_t last_acquired_count;
  int32_t last_retired_count;
  /* Q-06 macOS NSAccessibility incremental mirror & action telemetry */
  int32_t a11y_update_calls;
  int32_t a11y_decode_errors;
  int32_t a11y_live_node_count;
  int32_t a11y_exposed_node_count;
  int32_t a11y_element_live_count;
  int32_t a11y_global_element_live_count;
  int32_t a11y_focus_notifications_posted;
  int32_t a11y_actions_dispatched;
  int32_t a11y_actions_rejected;
  int32_t a11y_reentrancy_errors;
  /* Q-07 macOS native NSMenu incremental sync & command telemetry */
  int32_t menu_update_calls;
  int32_t menu_decode_errors;
  int32_t menu_live_node_count;
  int32_t menu_tracked_item_count;
  int32_t menu_tracked_submenu_count;
  int32_t menu_full_rebuild_count;
  int32_t menu_incremental_sync_count;
  int32_t menu_item_create_count;
  int32_t menu_commands_dispatched;
  int32_t menu_commands_rejected;
  int32_t menu_reentrancy_errors;
  int32_t menu_is_attached_to_nsapp;
  int32_t menu_global_live_count;
  int32_t menu_last_command_source;
  int32_t menu_commands_via_menu;
  int32_t menu_commands_via_accelerator;
  int32_t editor_priority_shortcuts_handled;
  /* Shared RGBA8 image pool & CoreGraphics CGImageRef cache telemetry */
  int32_t image_live_count;
  int32_t image_global_live_count;
  int32_t image_cg_alloc_count;
  int32_t image_cg_release_count;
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
  /* Dual-mode onscreen shell, swapchain, VSync coalescing & blink timer telemetry (D-03) */
  prism_macos_window_mode_t window_mode;
  prism_macos_appearance_t active_appearance;
  int32_t nsapp_activation_policy; /* NSApplicationActivationPolicy (0=Regular, 2=Prohibited) */
  int32_t nswindow_style_has_miniaturizable;
  int32_t nswindow_allows_fullscreen;
  int32_t nswindow_is_visible;
  int32_t metal_layer_attached;
  int32_t metal_present_frames;
  int32_t metal_present_sync_tx_frames; /* Frames presented with presentsWithTransaction = YES */
  int32_t cg_draw_rect_frames;          /* Frames drawn via CALayer/drawRect: CG fallback */
  int32_t vsync_coalescing_enabled;
  int32_t coalesced_input_events;       /* Input events routed via dispatch_event_only */
  int32_t vsync_ticks_fired;
  int32_t vsync_frames_rendered;
  int32_t display_link_available;
  int32_t display_link_ticks;
  int32_t fallback_timer_ticks;
  int32_t caret_blink_interval_ms;
  int32_t caret_blink_timer_active;
  int32_t caret_blink_ticks;
  int32_t live_resize_sync_frames;
  int32_t window_close_requested;
  int32_t run_loop_timed_out;
  /* Auxiliary/side mouse button & pointer dispatch telemetry (P2-1) */
  int32_t last_mouse_button;
  int32_t last_mouse_click_count;
  int32_t last_mouse_modifiers;
  double last_mouse_logical_x;
  double last_mouse_logical_y;
  int32_t ns_middle_button_events_handled;
  int32_t ns_back_button_events_handled;
  int32_t ns_forward_button_events_handled;
  int32_t ns_other_mouse_drag_events_handled;
  /* IME keyDown routing, Option character & VSync candidate rect sync telemetry */
  int32_t ns_ime_keydown_routed_count;
  int32_t last_key_event_kind;
  int32_t last_key_event_tag;
  int32_t last_key_event_arg;
  int32_t last_key_event_mods;
  int32_t last_key_event_text_len;
  uint16_t last_key_event_first_utf16;
  int32_t key_equiv_dedup_suppressed_count;
  int32_t ime_first_rect_sync_flushes;
  /* RunLoop SURFACE_LOST auto-recovery & idle/focus timer telemetry (REQ-05, REQ-07) */
  int32_t surface_auto_recovery_attempts;
  int32_t surface_auto_recovery_failures;
  int32_t surface_recovery_halted;
  int32_t last_surface_recovery_error;
  int32_t display_link_active;
  int32_t vsync_fallback_timer_active;
  int32_t window_has_focus;
  int32_t has_focused_editor;
  /* Monotonic clock & active timer/animation telemetry (REQ-04, D-04) */
  int32_t has_active_timers;
  int32_t clock_advance_calls;
  int32_t clock_advance_changes;
  int32_t vsync_skipped_idle_ticks;
  int64_t last_synced_clock_ms;
  /* Dual-plane overlay, Layer 1 PRMS slot container & focus coordination telemetry (D-02) */
  int32_t split_overlay_plane_enabled;
  int32_t overlay_commit_calls;
  int32_t overlay_backing_draw_count;
  int32_t overlay_skipped_noop_frames;
  int32_t overlay_clear_only_frames;
  int32_t overlay_rejected_frames;
  int32_t overlay_decode_errors;
  int32_t overlay_raster_errors;
  int32_t overlay_metal_layer_attached;
  int32_t overlay_metal_present_frames;
  int32_t overlay_cg_draw_rect_frames;
  int32_t has_staged_overlay_commit;
  int32_t native_slots_enabled;
  int32_t native_slot_update_calls;
  int32_t native_slot_decode_errors;
  int32_t native_slot_sync_calls;
  int32_t native_slot_live_count;
  int32_t native_slot_visible_count;
  int32_t slot_clip_views_live;
  int32_t slot_clip_views_global_live;
  int32_t reentrancy_errors;
  int32_t active_external_slot_id;
  int32_t external_focus_enter_count;
  int32_t external_focus_leave_count;
  int32_t focus_pullback_count;
  /* Deferred lifecycle queue & non-activating child NSPanel telemetry (D-03) */
  int32_t lifecycle_enqueued_count;
  int32_t lifecycle_drained_count;
  int32_t lifecycle_discarded_on_teardown;
  int32_t lifecycle_pending_count;
  int32_t child_popups_live;
  int32_t child_popups_global_live;
  int32_t child_popups_visible;
  int32_t child_popup_open_count;
  int32_t child_popup_update_count;
  int32_t child_popup_dismiss_dispatched;
  int32_t child_popup_outside_monitor_active;
  int32_t child_popup_parent_sync_count;
  /* Hardware video surface slot telemetry (REQ-03, D-04) */
  int32_t video_slots_live;
  int32_t video_slots_global_live;
  int32_t video_pools_live;
  int32_t video_pools_global_live;
  int32_t video_buffers_live;
  int32_t video_buffers_global_live;
  int32_t video_layers_live;
  int32_t video_layers_global_live;
  int32_t video_frames_submitted;
  int32_t video_metal_frames_rendered;
  int32_t video_iosurface_fallback_frames;
  int32_t video_pool_recreates;
  /* Close interception telemetry (REQ-04, D-05) */
  int32_t close_interception_enabled;
  int32_t close_requested_events_sent;
  int32_t close_requested_vetoed_count;
  int32_t close_requested_approved_count;
  /* System appearance bidirectional sync telemetry (M-03.2 F-04) */
  int32_t system_appearance_is_dark;
  int32_t system_appearance_events_sent;
  int32_t effective_appearance_change_count;
  /* Multi-window raise, spawn_token & readonly editor telemetry (M-01 REQ-01/REQ-02) */
  int32_t has_focused_readonly_editor;
  int32_t focused_editor_can_redo;
  int32_t lifecycle_raise_window_count;
  int32_t raise_window_calls;
  uint64_t last_raised_window_handle;
  /* M-03 REQ-04: Native slot focus, pre-key try_handle_key_equivalent & overlay cursor shield */
  int32_t lifecycle_focus_native_slot_count;
  int32_t focus_native_slot_succeeded_count;
  int32_t try_key_equiv_calls;
  int32_t try_key_equiv_handled_count;
  int32_t try_key_equiv_dedup_hits;
  int32_t try_key_equiv_busy_rejects;
  int32_t deferred_key_equiv_sync_drained_count;
  int32_t overlay_mouse_moved_intercepted_count;
  int32_t overlay_cursor_update_intercepted_count;
  int32_t overlay_cursor_update_passthrough_count;
  /* M-03 (PRISM-P2-04, D-07): Sandwich mouseMoved dedup & uncovered NativeSurfaceSlot cursor preservation */
  int32_t mouse_moved_dedup_suppressed_count;
  int32_t native_slot_cursor_preserved_count;
  /* M-02 (REQ-03/REQ-05, D-03/D-05): Overlay close cursor refresh & dual-editor IME discard */
  int32_t native_slot_cursor_refresh_count;
  int32_t ime_editor_switch_discard_count;
} prism_macos_host_stats_t;

typedef struct prism_macos_host prism_macos_host_t;

typedef struct prism_macos_slot_change {
  int32_t slot_id;
  int32_t kind;
  int32_t z_order;
  int32_t visible;
  int32_t has_clip;
  int32_t removed;
  prism_rect_t bounds;
  prism_rect_t clip_rect;
  double corner_radius;
} prism_macos_slot_change_t;

typedef void (*prism_macos_slot_observer_fn)(
    void *user_data,
    prism_macos_host_t *host,
    const prism_macos_slot_change_t *change);

typedef struct prism_macos_host_lifecycle_delegate {
  void *user_data;
  int32_t (*on_open_window)(
      void *user_data,
      prism_macos_host_t *parent_host,
      int32_t app_kind,
      double width,
      double height,
      const char *title_utf8,
      uint32_t flags);
  int32_t (*on_close_window)(
      void *user_data,
      prism_macos_host_t *host,
      int32_t force);
} prism_macos_host_lifecycle_delegate_t;

typedef int32_t (*prism_macos_host_open_window_with_token_fn)(
    void *user_data,
    prism_macos_host_t *parent_host,
    int32_t app_kind,
    double width,
    double height,
    const char *title_utf8,
    uint32_t flags,
    uint64_t spawn_token);

typedef int32_t (*prism_macos_host_raise_window_fn)(
    void *user_data,
    prism_macos_host_t *host,
    uint64_t target_window_handle);

typedef struct prism_macos_host_app_callbacks {
  void *user_data;
  void (*on_window_session_closed)(void *user_data, prism_macos_host_t *host);
  void (*on_window_will_destroy)(void *user_data, prism_macos_host_t *host);
  void (*on_window_close_vetoed)(void *user_data, prism_macos_host_t *host);
  void (*on_window_close_approved)(void *user_data, prism_macos_host_t *host);
  void (*on_window_became_key)(void *user_data, prism_macos_host_t *host);
  void (*on_window_did_vsync_tick)(
      void *user_data,
      prism_macos_host_t *host,
      int32_t from_display_link);
} prism_macos_host_app_callbacks_t;

typedef void (*prism_macos_child_popup_dismiss_observer_fn)(
    void *user_data,
    prism_macos_host_t *host,
    int32_t popup_id);

/* Returns sensible headless defaults: 400x300 @ 1x, AUTO backend, opaque white background. */
prism_macos_host_config_t prism_macos_host_default_config(int32_t app_kind);

/* Returns onscreen interactive defaults: 1024x680, ONSCREEN, VSync coalescing, 530ms blink. */
prism_macos_host_config_t prism_macos_host_onscreen_config(int32_t app_kind);

/* Applies registered initial WindowConfig defaults (if `init_cfg->has_config == 1`) to `cfg`. */
void prism_macos_host_apply_initial_window_config(
    prism_macos_host_config_t *cfg,
    const prism_initial_window_config_t *init_cfg);

/* Deterministic monotonic clock override (`now_ms >= 0`) for millisecond-exact timer/scroll tests. */
int32_t prism_macos_host_set_clock_override_ms(
    prism_macos_host_t *host,
    int32_t enabled,
    int64_t now_ms);

/*
 * Creates a headless/offscreen macOS host window (`PrismHostWindow` +
 * `PrismWindowDelegate` + flipped `PrismHostView` + CoreText shaper +
 * persistent RGBA8 backing surface + optional `MTLTexture`), registers its
 * per-window generational handle in `prism_spine_bridge` (no global overwrite),
 * and mounts the MoonBit window on the single shared DesktopRuntime.
 * Note: does not render frame 0 until `prism_macos_host_render_frame` is called.
 */
prism_macos_host_t *prism_macos_host_create(const prism_macos_host_config_t *config);

/* Returns the 64-bit generational `WindowHandle` (`(gen << 32) | id`). */
uint64_t prism_macos_host_get_window_handle(const prism_macos_host_t *host);

/* Returns the current active logical-to-physical scale factor of `host`. */
double prism_macos_host_get_scale_factor(const prism_macos_host_t *host);

/*
 * Controls whether `render_frame` / `dispatch_event` automatically rasterizes
 * and acknowledges staged candidates (`defer == 0`, default) or leaves them
 * staged in `candidate_held` for explicit `commit_pending_frame` / `reject_pending_frame`.
 */
void prism_macos_host_set_defer_commit(prism_macos_host_t *host, int32_t defer);

/*
 * Controls whether committing a frame keeps `gpu_in_flight > 0` in an async
 * GPU flight queue until `prism_macos_host_finish_gpu_flights` is called.
 */
void prism_macos_host_set_async_gpu_flight(prism_macos_host_t *host, int32_t enabled);

/* Renders one incremental candidate frame (auto-commits unless `defer_commit == 1`). */
int32_t prism_macos_host_render_frame(prism_macos_host_t *host);

/* Dispatches an encoded HostEvent directly (Resize resizes NSWindow & backing first with N-03 guard). */
int32_t prism_macos_host_dispatch_event(
    prism_macos_host_t *host,
    const prism_host_event_t *event);

/*
 * Dispatches an encoded HostEvent via `dispatch_event_only` WITHOUT rendering or
 * committing a frame, marking `needs_frame` for the next VSync tick. `HostEvent::Close`
 * still tears down immediately.
 */
int32_t prism_macos_host_dispatch_event_only(
    prism_macos_host_t *host,
    const prism_host_event_t *event);

/* Runtime window shell controls (title, size constraints, appearance, raise, VSync, blink timer, RunLoop). */
int32_t prism_macos_host_raise_window(prism_macos_host_t *host);
void prism_macos_host_set_lifecycle_ext_callbacks(
    prism_macos_host_t *host,
    void *user_data,
    prism_macos_host_open_window_with_token_fn on_open_window_with_token,
    prism_macos_host_raise_window_fn on_raise_window);
int32_t prism_macos_host_set_title(prism_macos_host_t *host, const char *title_utf8);
int32_t prism_macos_host_get_title(
    const prism_macos_host_t *host,
    char *out_utf8,
    size_t out_cap);
int32_t prism_macos_host_set_size_constraints(
    prism_macos_host_t *host,
    double min_logical_width,
    double min_logical_height,
    double max_logical_width,
    double max_logical_height);
int32_t prism_macos_host_get_size_constraints(
    const prism_macos_host_t *host,
    double *out_min_w,
    double *out_min_h,
    double *out_max_w,
    double *out_max_h);
int32_t prism_macos_host_set_appearance(
    prism_macos_host_t *host,
    prism_macos_appearance_t appearance);
int32_t prism_macos_host_trigger_effective_appearance_change_for_test(
    prism_macos_host_t *host);
int32_t prism_macos_host_set_vsync_coalescing(
    prism_macos_host_t *host,
    int32_t enabled);
int32_t prism_macos_host_set_caret_blink_interval_ms(
    prism_macos_host_t *host,
    int32_t interval_ms);

/*
 * Consumes `needs_frame` (if set) and renders+presents at most ONE frame.
 * Sets `*out_rendered = 1` if a frame was rendered, else `0`.
 */
int32_t prism_macos_host_tick_vsync(
    prism_macos_host_t *host,
    int32_t *out_rendered);

/* Requests the active `prism_macos_host_run_loop` to stop and wakes AppKit RunLoop. */
int32_t prism_macos_host_request_close(prism_macos_host_t *host);

/*
 * Runs the native AppKit interactive RunLoop with `CADisplayLink` (@available macOS 14+)
 * + main RunLoop 16ms VSync fallback timer + `NSTimer` caret blink driver.
 * - `smoke_exit_after_frames > 0`: stops automatically once at least N frames have been
 *   rendered/presented during the loop (and >= 1 blink tick if blink timer is active).
 * - `timeout_ms > 0`: safety upper bound stopping the loop gracefully on headless VMs.
 */
int32_t prism_macos_host_run_loop(
    prism_macos_host_t *host,
    int32_t smoke_exit_after_frames,
    int32_t timeout_ms);

/*
 * Renders `PrismHostView::drawRect:` CG fallback into an RGBA8 snapshot buffer using
 * a flipped AppKit-matching `NSGraphicsContext` to verify non-inverted top-down orientation.
 */
int32_t prism_macos_host_capture_cg_fallback_draw_rect(
    prism_macos_host_t *host,
    uint8_t *out_rgba,
    size_t out_bytes);

/*
 * Rasterizes the currently staged candidate commit onto the persistent backing,
 * advances `scene_held`, releases `candidate_held`, and explicitly acknowledges
 * the frame with `prism_bridge_window_ack_frame`. If rasterization fails (e.g.
 * surface lost), rolls back without mutating `scene_held` and rejects the frame.
 */
int32_t prism_macos_host_commit_pending_frame(prism_macos_host_t *host);

/*
 * Explicitly rejects the currently staged candidate frame without altering
 * `scene_held` or backing pixels, and calls `prism_bridge_window_reject_frame`.
 */
int32_t prism_macos_host_reject_pending_frame(prism_macos_host_t *host);

/* Completes all queued async GPU flights, triggering deferred `CFRelease` for retired texts. */
int32_t prism_macos_host_finish_gpu_flights(prism_macos_host_t *host);

/*
 * Injects GPU/backing surface loss by tearing down the active `MTLTexture` and
 * `CGBitmapContext` backing surface (`surface_valid = 0`). Subsequent mid-flight
 * commits fail with `PRISM_ERR_MACOS_SURFACE_LOST` and reject without corrupting `scene_held`.
 */
int32_t prism_macos_host_inject_surface_loss(prism_macos_host_t *host);

/*
 * Recovers from surface loss: invokes `prism_bridge_window_surface_lost`,
 * rebuilds the persistent backing (`MTLTexture` + `CGBitmapContext`), pulls a
 * full-viewport recovery frame via `prism_bridge_window_render_frame`, rasterizes, and acks it.
 */
int32_t prism_macos_host_recover_surface(prism_macos_host_t *host);
int32_t prism_macos_host_set_fail_surface_recovery_for_test(
    prism_macos_host_t *host,
    int32_t fail_enabled);
int32_t prism_macos_host_set_disable_display_link_for_test(
    prism_macos_host_t *host,
    int32_t disabled);
int32_t prism_macos_host_set_disable_keyboard_layout_for_test(
    prism_macos_host_t *host,
    int32_t disabled);
int32_t prism_macos_host_set_fail_next_overlay_raster_for_test(
    prism_macos_host_t *host,
    int32_t fail_enabled);
void prism_macos_host_set_in_host_callback_for_test(
    prism_macos_host_t *host,
    int32_t depth);

/*
 * Genuine AppKit Live Resize & `windowDidChangeBackingProperties:` drivers (`D-05`, `N-03`).
 * `live_resize_to` updates `NSWindow` content size WITHOUT setting the programmatic
 * resize guard so `PrismHostView::setFrameSize:` and `PrismWindowDelegate::windowDidResize:`
 * synchronously rebuild the backing surface and render a border-free frame.
 */
int32_t prism_macos_host_begin_live_resize(prism_macos_host_t *host);
int32_t prism_macos_host_live_resize_to(
    prism_macos_host_t *host,
    double logical_width,
    double logical_height);
int32_t prism_macos_host_end_live_resize(prism_macos_host_t *host);

/*
 * Updates `PrismHostWindow.backingScaleFactor` and posts the genuine AppKit
 * `NSWindowDidChangeBackingPropertiesNotification` so `PrismWindowDelegate`
 * synchronously handles `windowDidChangeBackingProperties:`, rebuilds the
 * backing surface, invalidates text measurement, and renders at `new_scale_factor`.
 */
int32_t prism_macos_host_trigger_backing_scale_change(
    prism_macos_host_t *host,
    double new_scale_factor);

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
int32_t prism_macos_host_send_ns_mouse_drag(
    prism_macos_host_t *host,
    double logical_x,
    double logical_y,
    int32_t button,
    int32_t modifiers);
int32_t prism_macos_host_send_ns_scroll_wheel(
    prism_macos_host_t *host,
    double logical_x,
    double logical_y,
    double delta_x,
    double delta_y,
    int32_t precise,
    int32_t modifiers);
int32_t prism_macos_host_send_ns_key_down(
    prism_macos_host_t *host,
    uint16_t key_code,
    const uint16_t *chars_utf16,
    int32_t chars_len,
    const uint16_t *chars_ignoring_mods_utf16,
    int32_t chars_ignoring_mods_len,
    int32_t modifiers,
    int32_t is_repeat);
int32_t prism_macos_host_send_ns_key_up(
    prism_macos_host_t *host,
    uint16_t key_code,
    const uint16_t *chars_utf16,
    int32_t chars_len,
    const uint16_t *chars_ignoring_mods_utf16,
    int32_t chars_ignoring_mods_len,
    int32_t modifiers);
int32_t prism_macos_host_send_caret_blink_tick(prism_macos_host_t *host);
int32_t prism_macos_host_send_workspace_action(
    prism_macos_host_t *host,
    int32_t action,
    int32_t arg0,
    int32_t arg1);
int32_t prism_macos_host_trigger_resign_key(prism_macos_host_t *host);
int32_t prism_macos_host_trigger_become_key(prism_macos_host_t *host);

/*
 * Genuine AppKit `NSTextInputClient` protocol drivers routing directly through
 * `[PrismHostView ...]` so macOS IME marked-text, insertion, substring query,
 * and bottom-left global screen rectangle conversion are exercised end-to-end.
 */
int32_t prism_macos_host_ime_set_marked_text(
    prism_macos_host_t *host,
    const uint16_t *text_utf16,
    int32_t text_len,
    int32_t sub_sel_start,
    int32_t sub_sel_len,
    int32_t rep_start,
    int32_t rep_len);
int32_t prism_macos_host_ime_insert_text(
    prism_macos_host_t *host,
    const uint16_t *text_utf16,
    int32_t text_len,
    int32_t rep_start,
    int32_t rep_len);
int32_t prism_macos_host_ime_unmark_text(prism_macos_host_t *host);
int32_t prism_macos_host_ime_has_marked_text(const prism_macos_host_t *host);
int32_t prism_macos_host_ime_marked_range(
    const prism_macos_host_t *host,
    int32_t *out_location,
    int32_t *out_length);
int32_t prism_macos_host_ime_selected_range(
    const prism_macos_host_t *host,
    int32_t *out_location,
    int32_t *out_length);
int32_t prism_macos_host_ime_attributed_substring(
    const prism_macos_host_t *host,
    int32_t start,
    int32_t len,
    int32_t *out_actual_start,
    int32_t *out_actual_len,
    uint16_t *out_utf16,
    int32_t out_cap,
    int32_t *out_utf16_len);
int32_t prism_macos_host_ime_first_rect_for_range(
    const prism_macos_host_t *host,
    int32_t start,
    int32_t len,
    int32_t *out_actual_start,
    int32_t *out_actual_len,
    prism_rect_t *out_screen_rect);
int32_t prism_macos_host_ime_character_index_for_screen_point(
    const prism_macos_host_t *host,
    double screen_x,
    double screen_y,
    int32_t *out_index);

/* Window screen positioning & real NSPasteboard test helpers */
int32_t prism_macos_host_set_window_origin(
    prism_macos_host_t *host,
    double screen_x,
    double screen_y);
int32_t prism_macos_host_get_window_content_screen_rect(
    const prism_macos_host_t *host,
    prism_rect_t *out_rect);
int32_t prism_macos_host_pasteboard_write_utf16(
    prism_macos_host_t *host,
    const uint16_t *text_utf16,
    int32_t text_len);
int32_t prism_macos_host_pasteboard_read_utf16(
    const prism_macos_host_t *host,
    uint16_t *out_utf16,
    int32_t out_cap,
    int32_t *out_len);

/* Non-reentrant interaction state, IME world rect & workspace snapshot queries */
int32_t prism_macos_host_query_interaction_state(
    const prism_macos_host_t *host,
    prism_interaction_state_t *out_state);
int32_t prism_macos_host_query_ime_rect_for_range(
    const prism_macos_host_t *host,
    int32_t start,
    int32_t len,
    prism_ime_rect_result_t *out_rect);
int32_t prism_macos_host_query_workspace_snapshot(
    const prism_macos_host_t *host,
    prism_workspace_snapshot_t *out_snap);

/*
 * Genuine AppKit `NSDraggingDestination` protocol drivers routing through
 * `[PrismHostView draggingEntered:/draggingUpdated:/draggingExited:/performDragOperation:]`
 * using isolated real `NSPasteboard` instances and window bottom-left -> flipped view
 * top-left coordinate conversion (D-05, R4).
 */
int32_t prism_macos_host_drag_enter(
    prism_macos_host_t *host,
    double logical_x,
    double logical_y,
    int32_t allowed_effects,
    const uint16_t *text_utf16,
    int32_t text_len,
    const prism_utf16_slice_t *paths,
    int32_t path_count,
    uint64_t *out_ns_drag_op);
int32_t prism_macos_host_drag_over(
    prism_macos_host_t *host,
    double logical_x,
    double logical_y,
    int32_t allowed_effects,
    const uint16_t *text_utf16,
    int32_t text_len,
    const prism_utf16_slice_t *paths,
    int32_t path_count,
    uint64_t *out_ns_drag_op);
int32_t prism_macos_host_drag_leave(prism_macos_host_t *host);
int32_t prism_macos_host_drag_drop(
    prism_macos_host_t *host,
    double logical_x,
    double logical_y,
    int32_t allowed_effects,
    const uint16_t *text_utf16,
    int32_t text_len,
    const prism_utf16_slice_t *paths,
    int32_t path_count,
    int32_t *out_accepted);
int32_t prism_macos_host_query_drag_feedback(
    const prism_macos_host_t *host,
    prism_drag_feedback_t *out_feedback);
int32_t prism_macos_host_read_dropped_path(
    int32_t index,
    uint16_t *out_utf16,
    int32_t out_cap,
    int32_t *out_len);
int32_t prism_macos_host_get_last_drawn_count(const prism_macos_host_t *host);
int32_t prism_macos_host_apply_cursor_for_test(
    prism_macos_host_t *host,
    int32_t cursor_kind);

/* Queries MoonBit window diagnostics & last frame stats. */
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

/* ---- Three-layer flipped NSView sandwich, PRMS slots & focus coordination (D-02) ---- */

/* Enables (`enabled != 0`) or disables (`enabled == 0`) dual-plane overlay separation. */
int32_t prism_macos_host_set_split_overlay_plane(
    prism_macos_host_t *host,
    int32_t enabled);

/* Registers an optional post-frame C observer for slot visibility/geometry/removal changes. */
void prism_macos_host_set_slot_observer(
    prism_macos_host_t *host,
    prism_macos_slot_observer_fn observer,
    void *user_data);

/* Pulls NSWindow firstResponder back to Layer 0 PrismHostView with anti-oscillation guard. */
int32_t prism_macos_host_focus_base_view(prism_macos_host_t *host);

/* Reads back Layer 2 transparent overlay backing RGBA8 pixels (`phys_w * phys_h * 4` bytes). */
int32_t prism_macos_host_read_overlay_pixels(
    const prism_macos_host_t *host,
    uint8_t *out_rgba,
    size_t out_bytes);

/*
 * Composites Layer 0 PrismHostView + Layer 1 PrismNativeSlotContainerView external views +
 * Layer 2 PrismOverlayHostView via real AppKit `[baseView cacheDisplayInRect:toBitmapImageRep:]`
 * into an sRGB RGBA8 buffer (`phys_w * phys_h * 4` bytes) without altering headless draw stats.
 */
int32_t prism_macos_host_capture_composited_sandwich_pixels(
    prism_macos_host_t *host,
    uint8_t *out_rgba,
    size_t out_bytes);

/* Returns read-only pointer to the window's decoded `"PRMS"` native slot mirror tree. */
const prism_native_slot_tree_t *prism_macos_host_get_native_slot_tree(
    const prism_macos_host_t *host);

/* Returns global atomic live count of allocated Layer 1 per-slot clip container views. */
int32_t prism_macos_host_global_slot_clip_view_live_count(void);

/* ---- Single-authority deferred lifecycle delegate & non-activating child NSPanel API (D-03) ---- */

/* Attaches or clears (`delegate == NULL`) the host->app delegate for open_window / close_window. */
void prism_macos_host_set_lifecycle_delegate(
    prism_macos_host_t *host,
    const prism_macos_host_lifecycle_delegate_t *delegate);

/* Controls windowShouldClose: -> HostEvent::CloseRequested interception (REQ-04, D-05). */
int32_t prism_macos_host_set_close_interception(
    prism_macos_host_t *host,
    int32_t enabled);

/*
 * Invokes `[delegate windowShouldClose:window]` on `host`.
 * Returns 1 if close was approved, 0 if vetoed by MoonBit, or negative PRISM_ERR_*.
 */
int32_t prism_macos_host_trigger_window_should_close(prism_macos_host_t *host);

/* Internal host <-> prism_macos_app integration entrypoints (REQ-04, D-05). */
void prism_macos_host_ensure_ns_app(int32_t is_onscreen);
void prism_macos_host_set_app_callbacks(
    prism_macos_host_t *host,
    const prism_macos_host_app_callbacks_t *callbacks);
void prism_macos_host_attach_app_run_loop(prism_macos_host_t *host);
void prism_macos_host_detach_app_run_loop(prism_macos_host_t *host);
void prism_macos_host_mark_needs_frame(prism_macos_host_t *host);
int32_t prism_macos_host_tick_vsync_with_recovery(
    prism_macos_host_t *host,
    int32_t *out_rendered);
int32_t prism_macos_host_is_closed_or_destroyed(const prism_macos_host_t *host);
int32_t prism_macos_host_is_in_callback(const prism_macos_host_t *host);
int32_t prism_macos_host_is_in_lifecycle_drain(const prism_macos_host_t *host);
int32_t prism_macos_host_is_in_window_close_delegate(const prism_macos_host_t *host);
/*
 * Returns 1 iff `host` or the C -> MoonBit Spine dispatch stack is busy across
 * any of the four guarded dimensions:
 *   1. `prism_bridge_is_in_dispatch() != 0`
 *   2. `in_host_callback > 0`
 *   3. `in_lifecycle_drain > 0`
 *   4. `in_window_close_delegate > 0`
 * Returns 0 when idle or when `host == NULL` (`REQ-03`, `D-03`).
 */
int32_t prism_macos_host_is_busy(const prism_macos_host_t *host);
int32_t prism_macos_host_needs_frame_or_timers(const prism_macos_host_t *host);

/* Attaches or clears an optional C observer invoked on outside clicks requesting popup dismiss. */
void prism_macos_host_set_child_popup_dismiss_observer(
    prism_macos_host_t *host,
    prism_macos_child_popup_dismiss_observer_fn observer,
    void *user_data);

/* Drains queued deferred lifecycle requests (no-op if called inside `in_host_callback`). */
int32_t prism_macos_host_drain_deferred_lifecycle(prism_macos_host_t *host);

/*
 * Registers or clears (`width <= 0 || height <= 0`) a parent-window flipped logical anchor rect
 * for `popup_id`. Clicks inside the anchor rect or inside any visible child popup are exempt
 * from outside-click dismissal.
 */
int32_t prism_macos_host_set_child_popup_anchor_rect(
    prism_macos_host_t *host,
    int32_t popup_id,
    double x,
    double y,
    double width,
    double height);

/* Queries the macOS global bottom-left screen rectangle of child popup `popup_id`. */
int32_t prism_macos_host_get_child_popup_screen_rect(
    const prism_macos_host_t *host,
    int32_t popup_id,
    prism_rect_t *out_rect);

/* Returns 1 iff child popup `popup_id` is currently open & logically visible, else 0. */
int32_t prism_macos_host_child_popup_is_visible(
    const prism_macos_host_t *host,
    int32_t popup_id);

/* Explicitly detaches, closes, and removes child popup `popup_id` from `host`. */
int32_t prism_macos_host_destroy_child_popup(
    prism_macos_host_t *host,
    int32_t popup_id);

/* Returns global atomic live count of allocated `PrismChildPopupPanel` instances. */
int32_t prism_macos_host_global_child_popup_live_count(void);

/*
 * Constructs a genuine AppKit `NSEvent` at global bottom-left screen coordinates `(screen_x, screen_y)`
 * and routes it through `[NSApp sendEvent:]` so the production local mouse event monitor executes.
 */
int32_t prism_macos_host_send_screen_mouse_down(
    prism_macos_host_t *host,
    double screen_x,
    double screen_y,
    int32_t button,
    int32_t click_count,
    int32_t modifiers);

#ifdef __OBJC__
/* Returns the flipped transparent content NSView of child popup `popup_id` (or nil). */
NSView *prism_macos_host_get_child_popup_content_view(
    const prism_macos_host_t *host,
    int32_t popup_id);

/* Returns the non-activating borderless child NSPanel for `popup_id` (or nil). */
NSPanel *prism_macos_host_get_child_popup_panel(
    const prism_macos_host_t *host,
    int32_t popup_id);

/* Ensures the Layer 1 flipped clip container NSView for `slot_id` exists and returns it. */
NSView *prism_macos_host_ensure_slot_view(
    prism_macos_host_t *host,
    int32_t slot_id);

/* Attaches an external NSView into `slot_id`'s Layer 1 clip container (never mutating `view.layer`). */
int32_t prism_macos_host_attach_external_view(
    prism_macos_host_t *host,
    int32_t slot_id,
    NSView *view);

/* Detaches any external NSView from `slot_id`'s Layer 1 clip container. */
int32_t prism_macos_host_detach_external_view(
    prism_macos_host_t *host,
    int32_t slot_id);

/*
 * Pre-key shortcut query for embedded external subviews (`REQ-04`, `D-04`, `N-03`).
 * Deduplicates against `key_equiv_dedup` without clearing it for follow-up `keyDown:`
 * bubbling, rejects while `prism_macos_host_is_busy(host) != 0`, dispatches via
 * `dispatch_event_only` (zero synchronous render / focus pullback / slot sync /
 * lifecycle drain on this call stack), and schedules async wakeup when consumed.
 * Returns 1 if Prism consumed the key event, 0 otherwise.
 */
int32_t prism_macos_host_try_handle_key_equivalent(
    prism_macos_host_t *host,
    NSEvent *event);

/* Inspection & real sandwich hit-test / mouse routing helpers for tests & host extensions. */
NSView *prism_macos_host_get_slot_container_view(const prism_macos_host_t *host);
NSView *prism_macos_host_get_overlay_view(const prism_macos_host_t *host);
NSView *prism_macos_host_get_slot_clip_view(
    const prism_macos_host_t *host,
    int32_t slot_id);
NSView *prism_macos_host_hit_test_logical(
    const prism_macos_host_t *host,
    double logical_x,
    double logical_y);
int32_t prism_macos_host_send_window_mouse_down(
    prism_macos_host_t *host,
    double logical_x,
    double logical_y,
    int32_t button,
    int32_t click_count,
    int32_t modifiers);
int32_t prism_macos_host_send_window_mouse_up(
    prism_macos_host_t *host,
    double logical_x,
    double logical_y,
    int32_t button,
    int32_t click_count,
    int32_t modifiers);
#else
void *prism_macos_host_get_child_popup_content_view(
    const prism_macos_host_t *host,
    int32_t popup_id);
void *prism_macos_host_get_child_popup_panel(
    const prism_macos_host_t *host,
    int32_t popup_id);
void *prism_macos_host_ensure_slot_view(
    prism_macos_host_t *host,
    int32_t slot_id);
int32_t prism_macos_host_attach_external_view(
    prism_macos_host_t *host,
    int32_t slot_id,
    void *view);
int32_t prism_macos_host_detach_external_view(
    prism_macos_host_t *host,
    int32_t slot_id);
int32_t prism_macos_host_try_handle_key_equivalent(
    prism_macos_host_t *host,
    void *ns_event);
#endif

/*
 * Directly rasterizes a validated `prism_frame_commit_view_t` onto the host's
 * persistent backing surface (used for synthetic adversarial tests such as
 * overlapping semi-transparent damage rects verifying single-pass union clipping).
 */
int32_t prism_macos_host_rasterize_commit_for_test(
    prism_macos_host_t *host,
    const prism_frame_commit_view_t *commit);

/* Shared RGBA8 image registry APIs backing @locus.ImageId / DrawImage. */
int32_t prism_macos_host_register_image_rgba8(
    prism_macos_host_t *host,
    int32_t width,
    int32_t height,
    const uint8_t *rgba8_pixels,
    int32_t stride_bytes,
    int32_t *out_image_id);
int32_t prism_macos_host_register_image_rgba8_with_id(
    prism_macos_host_t *host,
    int32_t image_id,
    int32_t width,
    int32_t height,
    const uint8_t *rgba8_pixels,
    int32_t stride_bytes);
int32_t prism_macos_host_release_image(
    prism_macos_host_t *host,
    int32_t image_id);
size_t prism_macos_host_image_live_count(const prism_macos_host_t *host);
int32_t prism_macos_host_global_image_live_count(void);
int32_t prism_macos_host_global_cg_image_live_count(void);
int32_t prism_macos_host_apply_image_update_for_test(
    prism_macos_host_t *host,
    const uint8_t *update_bytes,
    int32_t update_len);
int32_t prism_macos_host_get_image_pixel_for_test(
    const prism_macos_host_t *host,
    int32_t image_id,
    int32_t x,
    int32_t y,
    uint8_t out_rgba[4]);

/* Inspection helpers for verifying four-party text pool & CoreText lifecycle in tests. */
int32_t prism_macos_host_find_drawn_text_id_ascii(
    const prism_macos_host_t *host,
    const char *ascii);
int prism_macos_host_last_retired_contains(
    const prism_macos_host_t *host,
    int32_t shaped_text_id);
int prism_macos_host_last_acquired_contains(
    const prism_macos_host_t *host,
    int32_t shaped_text_id);
int prism_macos_host_get_text_holders(
    const prism_macos_host_t *host,
    int32_t shaped_text_id,
    prism_text_holder_counts_t *out_counts);

/*
 * Closes the MoonBit window and AppKit `NSWindow` + backing surface immediately
 * while keeping `host`'s `text_pool` and `text_engine` alive so queued async GPU
 * flights can finish later via `prism_macos_host_finish_gpu_flights` before
 * `prism_macos_host_destroy`.
 */
int32_t prism_macos_host_close_window(
    prism_macos_host_t *host,
    prism_session_diagnostics_t *out_diag);

/*
 * Tears down the MoonBit window (if still alive, draining all retired texts),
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
